extends Node

## Global progression, economy, combo, lore, accessibility, and save-state autoload.
## Maintains 100% backward compatibility with all existing signals and methods.
##
## Single-thread-only (Godot main scene tree thread).
## Usage examples:
##   GameState.purchase_upgrade("blade")
##   GameState.collect_coin("fase_1_coin_01", 1)
##   GameState.discover_lore("veil_01", "O Véu", "Texto...")
##   GameState.register_combat_hit(1)
##   GameState.emit_toast("Fogueira Acesa", "Progresso salvo")
##   GameState.transition_to_level("res://scenes/levels/Fase2.tscn")

signal coins_changed(total: int)
signal boss_battle_started(boss: Node)
signal boss_battle_ended(victory: bool)
signal upgrades_changed()
signal combo_changed(combo: int, multiplier: float)
signal toast_requested(title: String, subtitle: String, accent: Color)
signal accessibility_changed()
signal player_hud_updated(health: int, max_health: int, dash_ratio: float, battery_ratio: float, battery_overheated: bool)
signal lore_updated(discovered_count: int, total_count: int)
signal upgrade_menu_requested()

const SAVE_PATH: String = "user://savegame.cfg"
const FIRST_LEVEL_PATH: String = "res://scenes/levels/Fase1.tscn"
const MAIN_MENU_PATH: String = "res://scenes/ui/main_menu.tscn"
const TOTAL_LORE_ENTRIES: int = 3
const COMBO_TIMEOUT: float = 4.5
const MAX_UPGRADE_LEVEL: int = 2
const COIN_FORGE_COST: int = 12

const UPGRADE_COSTS: Dictionary = {
	"blade": [4, 8],
	"lantern": [4, 8],
	"vigor": [5, 9],
}

# Economy & level progress
var coins: int = 0
var current_level_path: String = FIRST_LEVEL_PATH

# Upgrades (each 0..2) & 1-point-per-stage Altar progression
var blade_level: int = 0
var lantern_level: int = 0
var vigor_level: int = 0
var upgrade_points: int = 0
var stage_upgrade_claimed: Dictionary = {}
var stage_points_granted: Dictionary = {}

# Persistent world state
var collected_coin_ids: Dictionary = {}
var activated_checkpoints: Dictionary = {}
var discovered_lore: Dictionary = {}

# Combo & run telemetry
var combo_count: int = 0
var max_combo: int = 0
var combo_timer: float = 0.0
var enemies_defeated: int = 0
var deaths_count: int = 0
var run_time_seconds: float = 0.0
var is_in_gameplay: bool = false

# Accessibility settings (preserved across new games)
var screen_shake_enabled: bool = true:
	set(value):
		if screen_shake_enabled == value:
			return
		screen_shake_enabled = value
		if not _is_loading_config:
			_save_settings()
			accessibility_changed.emit()

var reduced_flashes: bool = false:
	set(value):
		if reduced_flashes == value:
			return
		reduced_flashes = value
		if not _is_loading_config:
			_save_settings()
			accessibility_changed.emit()

var _intro_played_sections: Dictionary = {}
var _is_loading_config: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings_and_progress()


func _process(delta: float) -> void:
	if not is_in_gameplay or get_tree().paused:
		return

	run_time_seconds += delta

	if combo_count > 0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			reset_combo()


# --- ECONOMY & COLLECTIBLES ---

func add_coins(amount: int = 1) -> void:
	coins = maxi(0, coins + amount)
	coins_changed.emit(coins)
	_save_progress()


func is_coin_collected(id: String) -> bool:
	if id == "":
		return false
	return bool(collected_coin_ids.get(id, false))


func collect_coin(id: String, value: int = 1) -> bool:
	if id != "" and is_coin_collected(id):
		return false
	if id != "":
		collected_coin_ids[id] = true
	add_coins(value)
	return true


# --- UPGRADES & SCALING FORMULAS ---

func get_player_damage() -> int:
	return 1 + blade_level


func get_attack_speed_scale() -> float:
	return 1.0 + float(blade_level) * 0.14


func get_lantern_drain_multiplier() -> float:
	return 1.0 + float(lantern_level) * 0.32


func get_lantern_battery_max() -> float:
	return 100.0 + float(lantern_level) * 35.0


func get_player_max_health() -> int:
	return 3 + vigor_level


func get_dash_cooldown() -> float:
	return maxf(0.32, 0.65 - float(vigor_level) * 0.15)


func get_upgrade_level(key: String) -> int:
	match key:
		"blade":
			return blade_level
		"lantern":
			return lantern_level
		"vigor":
			return vigor_level
		_:
			return 0


func get_upgrade_cost(key: String) -> int:
	if not UPGRADE_COSTS.has(key):
		return -1
	var costs: Array = UPGRADE_COSTS[key] as Array
	var current_lvl: int = get_upgrade_level(key)
	if current_lvl < 0 or current_lvl >= costs.size():
		return -1
	return int(costs[current_lvl])


func _get_stage_key(path: String = "") -> String:
	var target: String = path if path != "" else current_level_path
	if target.contains("Fase1") or target.contains("fase_1"):
		return "Fase1"
	if target.contains("Fase2") or target.contains("fase_2"):
		return "Fase2"
	if target.contains("Fase3") or target.contains("fase_3"):
		return "Fase3"
	var base: String = target.get_file().get_basename()
	return base if base != "" else "Fase1"


func _grant_stage_point_if_needed(level_path: String) -> void:
	var stage_key: String = _get_stage_key(level_path)
	if bool(stage_points_granted.get(stage_key, false)):
		return
	stage_points_granted[stage_key] = true
	upgrade_points += 1
	upgrades_changed.emit()


func get_upgrade_points() -> int:
	return upgrade_points


func has_claimed_stage_upgrade(level_path: String = "") -> bool:
	var stage_key: String = _get_stage_key(level_path)
	return bool(stage_upgrade_claimed.get(stage_key, false))


func can_purchase_upgrade(upgrade_id: String) -> bool:
	if not UPGRADE_COSTS.has(upgrade_id):
		return false
	if upgrade_points <= 0:
		return false
	return get_upgrade_level(upgrade_id) < MAX_UPGRADE_LEVEL


func can_forge_upgrade_point() -> bool:
	var remaining_upgrades: int = (MAX_UPGRADE_LEVEL * 3) - (blade_level + lantern_level + vigor_level)
	return coins >= COIN_FORGE_COST and upgrade_points < remaining_upgrades


func forge_upgrade_point_from_coins() -> bool:
	if not can_forge_upgrade_point():
		return false
	coins = maxi(0, coins - COIN_FORGE_COST)
	upgrade_points += 1
	AudioManager.play_sfx("upgrade", -1.5, 0.04)
	coins_changed.emit(coins)
	upgrades_changed.emit()
	_save_progress()
	return true


func purchase_upgrade(upgrade_id: String) -> bool:
	if not can_purchase_upgrade(upgrade_id):
		return false

	match upgrade_id:
		"blade":
			blade_level = mini(blade_level + 1, MAX_UPGRADE_LEVEL)
		"lantern":
			lantern_level = mini(lantern_level + 1, MAX_UPGRADE_LEVEL)
		"vigor":
			vigor_level = mini(vigor_level + 1, MAX_UPGRADE_LEVEL)
		_:
			return false

	upgrade_points = maxi(0, upgrade_points - 1)
	stage_upgrade_claimed[_get_stage_key()] = true

	AudioManager.play_sfx("upgrade", 0.0, 0.03)
	upgrades_changed.emit()
	_save_progress()
	return true


# --- CHECKPOINTS & LORE ---

func mark_checkpoint_activated(id: String) -> void:
	if id == "":
		return
	if activated_checkpoints.get(id, false):
		return
	activated_checkpoints[id] = true
	_save_progress()


func is_checkpoint_activated(id: String) -> bool:
	if id == "":
		return false
	return bool(activated_checkpoints.get(id, false))


func is_lore_discovered(id: String) -> bool:
	if id == "":
		return false
	return discovered_lore.has(id)


func get_discovered_lore_count() -> int:
	return discovered_lore.size()


func discover_lore(id: String, title: String, text: String) -> bool:
	if id == "" or discovered_lore.has(id):
		return false

	discovered_lore[id] = {
		"title": title,
		"text": text,
	}
	AudioManager.play_sfx("lore", 0.0, 0.03)
	add_coins(2)
	lore_updated.emit(discovered_lore.size(), TOTAL_LORE_ENTRIES)
	emit_toast(
		"Relíquia Descoberta (%d/%d)" % [discovered_lore.size(), TOTAL_LORE_ENTRIES],
		"%s • +2 Fragmentos Lunares" % title,
		Color(0.64, 0.85, 1.0)
	)
	return true


# --- COMBO & RUN STATS ---

func register_combat_hit(points: int = 1) -> void:
	var prev_combo: int = combo_count
	combo_count += maxi(1, points)
	max_combo = maxi(max_combo, combo_count)
	combo_timer = COMBO_TIMEOUT
	combo_changed.emit(combo_count, get_combo_multiplier())

	if combo_count >= 2 and combo_count != prev_combo:
		var pitch: float = clampf(0.92 + float(mini(combo_count, 12)) * 0.065, 0.92, 1.75)
		AudioManager.play_sfx_pitched("combo_up", pitch, -6.0)


func register_enemy_defeated(reward_coins: int = 1) -> void:
	enemies_defeated += 1
	register_combat_hit(1)
	if reward_coins > 0:
		add_coins(reward_coins)
	else:
		_save_progress()


func reset_combo() -> void:
	var had_combo: bool = combo_count > 0
	combo_count = 0
	combo_timer = 0.0
	if had_combo:
		combo_changed.emit(0, 1.0)


func register_death() -> void:
	deaths_count += 1
	reset_combo()
	_save_progress()


func get_combo_multiplier() -> float:
	return 1.0 + minf(float(combo_count), 10.0) * 0.1


func calculate_run_rank() -> Dictionary:
	var total_upgrades: int = blade_level + lantern_level + vigor_level
	var time_bonus: int = maxi(0, 600 - int(run_time_seconds))
	var raw_score: int = (
		1000
		+ enemies_defeated * 80
		+ max_combo * 55
		+ discovered_lore.size() * 140
		+ coins * 25
		+ total_upgrades * 90
		+ time_bonus
		- deaths_count * 180
	)
	var score: int = maxi(0, raw_score)

	var rank: String = "C"
	if score >= 2200 and deaths_count <= 2:
		rank = "S"
	elif score >= 1500:
		rank = "A"
	elif score >= 900:
		rank = "B"

	var mins: int = int(floor(run_time_seconds / 60.0))
	var secs: int = int(run_time_seconds) % 60
	var summary: String = "Tempo %02d:%02d • Inimigos %d • Combo Máx %dx • Mortes %d • Lore %d/%d" % [
		mins,
		secs,
		enemies_defeated,
		max_combo,
		deaths_count,
		discovered_lore.size(),
		TOTAL_LORE_ENTRIES,
	]
	return {
		"rank": rank,
		"score": score,
		"summary": summary,
	}


# --- UI / HUD / ACCESSIBILITY HELPERS ---

func emit_toast(title: String, subtitle: String = "", accent: Color = Color(0.88, 0.78, 0.45)) -> void:
	toast_requested.emit(title, subtitle, accent)


func request_upgrade_menu() -> void:
	upgrade_menu_requested.emit()


func update_player_hud(
	health: int,
	max_health: int,
	dash_ratio: float,
	battery_ratio: float,
	battery_overheated: bool
) -> void:
	player_hud_updated.emit(
		health,
		max_health,
		clampf(dash_ratio, 0.0, 1.0),
		clampf(battery_ratio, 0.0, 1.0),
		battery_overheated
	)


func set_screen_shake_enabled(enabled: bool) -> void:
	screen_shake_enabled = enabled


func set_reduced_flashes(enabled: bool) -> void:
	reduced_flashes = enabled


func get_level_display_name(path: String = "") -> String:
	var target: String = path if path != "" else current_level_path
	if target.contains("Fase1") or target.contains("fase_1"):
		return "Fase I — Floresta do Véu"
	if target.contains("Fase2") or target.contains("fase_2"):
		return "Fase II — Ruínas das Colunas"
	if target.contains("Fase3") or target.contains("fase_3"):
		return "Fase III — Santuário do Véu"
	var base: String = target.get_file().get_basename()
	return base if base != "" else "Fase I — Floresta do Véu"


func get_save_summary() -> Dictionary:
	return {
		"has_save": has_save(),
		"level_name": get_level_display_name(current_level_path),
		"coins": coins,
		"upgrades_total": blade_level + lantern_level + vigor_level,
		"lore_count": discovered_lore.size(),
	}


# --- LEVEL FLOW & TRANSITIONS ---

func set_current_level(level_path: String) -> void:
	if level_path == "":
		return
	current_level_path = level_path
	_grant_stage_point_if_needed(level_path)
	_save_progress()


func advance_to_next_level(next_level_path: String) -> void:
	if next_level_path == "":
		return
	transition_to_level(next_level_path)


func has_save() -> bool:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return false
	return (
		config.has_section("progress")
		or config.has_section("fase_1")
		or config.has_section("fase_2")
		or config.has_section("fase_3")
	)


func transition_to_level(level_path: String) -> void:
	if level_path == "" or not ResourceLoader.exists(level_path):
		return
	get_tree().paused = false
	reset_combo()
	if level_path != MAIN_MENU_PATH:
		set_current_level(level_path)

	var fx: Node = get_node_or_null("/root/EffectsManager")
	if is_instance_valid(fx) and fx.has_method("fade_transition"):
		var busy: bool = fx.has_method("is_transitioning") and bool(fx.call("is_transitioning"))
		if not busy:
			fx.call("fade_transition", func() -> void:
				get_tree().change_scene_to_file(level_path)
			, 0.32)
			return
	get_tree().change_scene_to_file(level_path)


func reset_run() -> void:
	get_tree().paused = false
	coins = 0
	blade_level = 0
	lantern_level = 0
	vigor_level = 0
	upgrade_points = 0
	stage_upgrade_claimed.clear()
	stage_points_granted.clear()
	collected_coin_ids.clear()
	activated_checkpoints.clear()
	discovered_lore.clear()
	combo_count = 0
	max_combo = 0
	combo_timer = 0.0
	enemies_defeated = 0
	deaths_count = 0
	run_time_seconds = 0.0
	current_level_path = FIRST_LEVEL_PATH
	_intro_played_sections.clear()
	_clear_gameplay_save()

	coins_changed.emit(coins)
	upgrades_changed.emit()
	combo_changed.emit(0, 1.0)
	lore_updated.emit(0, TOTAL_LORE_ENTRIES)


func start_new_game() -> void:
	reset_run()
	transition_to_level(FIRST_LEVEL_PATH)


func continue_game() -> void:
	get_tree().paused = false
	load_settings_and_progress()
	var target: String = current_level_path if ResourceLoader.exists(current_level_path) else FIRST_LEVEL_PATH
	transition_to_level(target)


func load_level(level_path: String) -> void:
	transition_to_level(level_path)


func return_to_menu() -> void:
	get_tree().paused = false
	is_in_gameplay = false
	reset_combo()
	boss_battle_ended.emit(false)
	AudioManager.stop_ambience()
	if ResourceLoader.exists(MAIN_MENU_PATH):
		transition_to_level(MAIN_MENU_PATH)


func mark_run_completed() -> void:
	_clear_gameplay_save()


func save_progress() -> void:
	_save_progress()


# --- CHECKPOINT & INTRO TRACKING ---

func save_checkpoint(section: String, pos: Vector2) -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value(section, "respawn_x", pos.x)
	config.set_value(section, "respawn_y", pos.y)
	_write_progress_to_config(config)
	config.save(SAVE_PATH)


func load_checkpoint(section: String) -> Variant:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return null
	if not config.has_section_key(section, "respawn_x"):
		return null
	var x: float = float(config.get_value(section, "respawn_x", 0.0))
	var y: float = float(config.get_value(section, "respawn_y", 0.0))
	return Vector2(x, y)


func has_intro_played(section: String) -> bool:
	return bool(_intro_played_sections.get(section, false))


func mark_intro_played(section: String) -> void:
	_intro_played_sections[section] = true


# --- SETTINGS & PERSISTENCE ---

func set_music_volume(value: float) -> void:
	AudioManager.music_volume = value
	_save_settings()


func set_sfx_volume(value: float) -> void:
	AudioManager.sfx_volume = value
	_save_settings()


func load_settings_and_progress() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return

	_is_loading_config = true

	if config.has_section("progress"):
		coins = maxi(0, int(config.get_value("progress", "coins", 0)))
		current_level_path = String(config.get_value("progress", "current_level", FIRST_LEVEL_PATH))
		blade_level = clampi(int(config.get_value("progress", "blade_level", 0)), 0, MAX_UPGRADE_LEVEL)
		lantern_level = clampi(int(config.get_value("progress", "lantern_level", 0)), 0, MAX_UPGRADE_LEVEL)
		vigor_level = clampi(int(config.get_value("progress", "vigor_level", 0)), 0, MAX_UPGRADE_LEVEL)

		var loaded_claimed: Variant = config.get_value("progress", "stage_upgrade_claimed", {})
		stage_upgrade_claimed = (loaded_claimed as Dictionary).duplicate(true) if loaded_claimed is Dictionary else {}

		var loaded_granted: Variant = config.get_value("progress", "stage_points_granted", null)
		if loaded_granted is Dictionary:
			stage_points_granted = (loaded_granted as Dictionary).duplicate(true)
		else:
			stage_points_granted = {"Fase1": true, _get_stage_key(current_level_path): true}

		var default_pts: int = 0 if has_claimed_stage_upgrade(current_level_path) else 1
		upgrade_points = maxi(0, int(config.get_value("progress", "upgrade_points", default_pts)))

		var loaded_coins: Variant = config.get_value("progress", "collected_coin_ids", {})
		collected_coin_ids = (loaded_coins as Dictionary).duplicate(true) if loaded_coins is Dictionary else {}

		var loaded_checkpoints: Variant = config.get_value("progress", "activated_checkpoints", {})
		activated_checkpoints = (loaded_checkpoints as Dictionary).duplicate(true) if loaded_checkpoints is Dictionary else {}

		var loaded_lore: Variant = config.get_value("progress", "discovered_lore", {})
		discovered_lore = (loaded_lore as Dictionary).duplicate(true) if loaded_lore is Dictionary else {}

		enemies_defeated = maxi(0, int(config.get_value("progress", "enemies_defeated", 0)))
		deaths_count = maxi(0, int(config.get_value("progress", "deaths_count", 0)))
		max_combo = maxi(0, int(config.get_value("progress", "max_combo", 0)))
		run_time_seconds = maxf(0.0, float(config.get_value("progress", "run_time_seconds", 0.0)))

	AudioManager.music_volume = float(config.get_value("settings", "music_volume", AudioManager.music_volume))
	AudioManager.sfx_volume = float(config.get_value("settings", "sfx_volume", AudioManager.sfx_volume))
	screen_shake_enabled = bool(config.get_value("settings", "screen_shake_enabled", true))
	reduced_flashes = bool(config.get_value("settings", "reduced_flashes", false))

	_is_loading_config = false

	coins_changed.emit(coins)
	upgrades_changed.emit()
	lore_updated.emit(discovered_lore.size(), TOTAL_LORE_ENTRIES)
	accessibility_changed.emit()


func _write_progress_to_config(config: ConfigFile) -> void:
	config.set_value("progress", "coins", coins)
	config.set_value("progress", "current_level", current_level_path)
	config.set_value("progress", "blade_level", blade_level)
	config.set_value("progress", "lantern_level", lantern_level)
	config.set_value("progress", "vigor_level", vigor_level)
	config.set_value("progress", "upgrade_points", upgrade_points)
	config.set_value("progress", "stage_upgrade_claimed", stage_upgrade_claimed)
	config.set_value("progress", "stage_points_granted", stage_points_granted)
	config.set_value("progress", "collected_coin_ids", collected_coin_ids)
	config.set_value("progress", "activated_checkpoints", activated_checkpoints)
	config.set_value("progress", "discovered_lore", discovered_lore)
	config.set_value("progress", "enemies_defeated", enemies_defeated)
	config.set_value("progress", "deaths_count", deaths_count)
	config.set_value("progress", "max_combo", max_combo)
	config.set_value("progress", "run_time_seconds", run_time_seconds)


func _save_progress() -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	_write_progress_to_config(config)
	config.save(SAVE_PATH)


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value("settings", "music_volume", AudioManager.music_volume)
	config.set_value("settings", "sfx_volume", AudioManager.sfx_volume)
	config.set_value("settings", "screen_shake_enabled", screen_shake_enabled)
	config.set_value("settings", "reduced_flashes", reduced_flashes)
	config.save(SAVE_PATH)


func _clear_gameplay_save() -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	for sec: String in ["progress", "fase_1", "fase_2", "fase_3"]:
		if config.has_section(sec):
			config.erase_section(sec)
	config.save(SAVE_PATH)
