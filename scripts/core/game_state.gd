extends Node

signal coins_changed(total: int)
signal boss_battle_started(boss: Node)
signal boss_battle_ended(victory: bool)

const SAVE_PATH := "user://savegame.cfg"
const FIRST_LEVEL_PATH := "res://scenes/levels/Fase1.tscn"
const MAIN_MENU_PATH := "res://scenes/ui/main_menu.tscn"

var coins: int = 0
var current_level_path: String = FIRST_LEVEL_PATH
var _intro_played_sections: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings_and_progress()


func add_coins(amount: int = 1) -> void:
	coins = maxi(0, coins + amount)
	coins_changed.emit(coins)
	_save_progress()


func set_current_level(level_path: String) -> void:
	if level_path == "":
		return
	current_level_path = level_path
	_save_progress()


func has_save() -> bool:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return false
	return config.has_section("progress") or config.has_section("fase_1") or config.has_section("fase_2") or config.has_section("fase_3")


func start_new_game() -> void:
	get_tree().paused = false
	coins = 0
	current_level_path = FIRST_LEVEL_PATH
	_intro_played_sections.clear()
	_clear_gameplay_save()
	coins_changed.emit(coins)
	get_tree().change_scene_to_file(FIRST_LEVEL_PATH)


func continue_game() -> void:
	get_tree().paused = false
	load_settings_and_progress()
	var target := current_level_path if ResourceLoader.exists(current_level_path) else FIRST_LEVEL_PATH
	get_tree().change_scene_to_file(target)


func load_level(level_path: String) -> void:
	get_tree().paused = false
	set_current_level(level_path)
	get_tree().change_scene_to_file(level_path)


func return_to_menu() -> void:
	get_tree().paused = false
	boss_battle_ended.emit(false)
	if ResourceLoader.exists(MAIN_MENU_PATH):
		get_tree().change_scene_to_file(MAIN_MENU_PATH)


func save_checkpoint(section: String, pos: Vector2) -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value(section, "respawn_x", pos.x)
	config.set_value(section, "respawn_y", pos.y)
	config.set_value("progress", "coins", coins)
	config.set_value("progress", "current_level", current_level_path)
	config.save(SAVE_PATH)


func load_checkpoint(section: String) -> Variant:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return null
	if not config.has_section_key(section, "respawn_x"):
		return null
	var x := float(config.get_value(section, "respawn_x", 0.0))
	var y := float(config.get_value(section, "respawn_y", 0.0))
	return Vector2(x, y)


func has_intro_played(section: String) -> bool:
	return bool(_intro_played_sections.get(section, false))


func mark_intro_played(section: String) -> void:
	_intro_played_sections[section] = true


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
	coins = int(config.get_value("progress", "coins", 0))
	current_level_path = String(config.get_value("progress", "current_level", FIRST_LEVEL_PATH))
	AudioManager.music_volume = float(config.get_value("settings", "music_volume", AudioManager.music_volume))
	AudioManager.sfx_volume = float(config.get_value("settings", "sfx_volume", AudioManager.sfx_volume))
	coins_changed.emit(coins)


func _save_progress() -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value("progress", "coins", coins)
	config.set_value("progress", "current_level", current_level_path)
	config.save(SAVE_PATH)


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value("settings", "music_volume", AudioManager.music_volume)
	config.set_value("settings", "sfx_volume", AudioManager.sfx_volume)
	config.save(SAVE_PATH)


func _clear_gameplay_save() -> void:
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	for sec in ["progress", "fase_1", "fase_2", "fase_3"]:
		if config.has_section(sec):
			config.erase_section(sec)
	config.set_value("progress", "coins", 0)
	config.set_value("progress", "current_level", FIRST_LEVEL_PATH)
	config.save(SAVE_PATH)
