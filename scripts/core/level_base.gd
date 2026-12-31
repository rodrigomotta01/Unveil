class_name LevelBase
extends Node2D

## Base controller for all gameplay levels in Unveil.
## Manages music/ambience, camera limits, ambient tinting, PauseMenu & UpgradeMenu
## mounting, checkpoints, and clean death/respawn flow.

const DEATH_SCREEN_SCENE: PackedScene = preload("res://scenes/ui/deathscreen.tscn")
const PAUSE_MENU_PATH: String = "res://scenes/ui/pause_menu.tscn"
const UPGRADE_MENU_SCRIPT_PATH: String = "res://scripts/ui/upgrade_menu.gd"
const FONT_CHOMSKY_PATH: String = "res://assets/fonts/Chomsky.otf"
const ACT_TITLE_GOLD := Color("#F2D27A")

static var _cached_chomsky_font: Font = null

@export var save_section: String = "fase_1"
@export var music_track: String = "level"
@export var level_title: String = ""
@export var ambience_track: String = "night"

@export_group("Camera Limits")
@export var camera_limit_left: int = -100000
@export var camera_limit_right: int = 100000
@export var camera_limit_top: int = 0
@export var camera_limit_bottom: int = 100000

@export_group("Atmosphere")
@export var ambient_tint: Color = Color(1.0, 1.0, 1.0, 1.0)

@onready var player: CharacterBody2D = $Player

var respawn_position: Vector2 = Vector2.ZERO
var is_player_dying: bool = false


func _enter_tree() -> void:
	add_to_group("game")
	if scene_file_path != "":
		GameState.set_current_level(scene_file_path)


func _ready() -> void:
	GameState.is_in_gameplay = true

	if scene_file_path != "":
		GameState.set_current_level(scene_file_path)

	if music_track != "":
		AudioManager.play_music(music_track)

	if ambience_track != "":
		AudioManager.play_ambience(ambience_track)

	_apply_ambient_tint()

	if is_instance_valid(player):
		respawn_position = player.global_position
		_load_checkpoint_if_any()
		_configure_player_camera()
		if player.has_signal("died"):
			player.died.connect(_on_player_died)

	_mount_pause_menu()
	_mount_upgrade_menu()
	_show_act_title_card()


func _exit_tree() -> void:
	GameState.is_in_gameplay = false
	is_player_dying = false


func _input(event: InputEvent) -> void:
	if is_player_dying and event.is_action_pressed("Pause"):
		get_viewport().set_input_as_handled()


func get_last_checkpoint() -> Vector2:
	return respawn_position


func set_checkpoint(new_respawn_position: Vector2) -> void:
	respawn_position = new_respawn_position
	GameState.save_checkpoint(save_section, respawn_position)
	if is_instance_valid(player) and player.has_method("reset_health"):
		var prev_hp: int = int(player.get("health")) if "health" in player else 0
		var max_hp: int = GameState.get_player_max_health()
		player.reset_health()
		if prev_hp < max_hp:
			AudioManager.play_sfx("heal", -2.0)
			if is_instance_valid(EffectsManager) and EffectsManager.has_method("spawn_heal_emblem_vfx"):
				EffectsManager.call("spawn_heal_emblem_vfx", player.global_position + Vector2(0.0, -48.0))
	GameState.emit_toast(
		"Fogueira Acesa",
		"Progresso salvo • [U] Altar de Melhorias",
		Color(1.0, 0.78, 0.35)
	)


func respawn_from_checkpoint() -> void:
	if is_instance_valid(player):
		if player.has_method("respawn_at"):
			player.respawn_at(respawn_position)
		else:
			player.global_position = respawn_position
		_on_after_respawn()


func _on_player_died() -> void:
	if is_player_dying:
		return

	is_player_dying = true
	_set_pause_menu_enabled(false)
	GameState.register_death()

	var death_screen: CanvasLayer = _instantiate_death_screen()
	get_tree().paused = true

	await death_screen.finished
	if not is_instance_valid(self):
		if get_tree() != null:
			get_tree().paused = false
		return

	get_tree().paused = false
	respawn_from_checkpoint()

	is_player_dying = false
	_set_pause_menu_enabled(true)


func _on_after_respawn() -> void:
	pass


func _mount_pause_menu() -> void:
	if not ResourceLoader.exists(PAUSE_MENU_PATH):
		return
	if get_node_or_null("PauseMenu") != null:
		return
	var packed: PackedScene = load(PAUSE_MENU_PATH) as PackedScene
	if packed != null:
		var menu: Node = packed.instantiate()
		menu.name = "PauseMenu"
		add_child(menu)


func _mount_upgrade_menu() -> void:
	if not ResourceLoader.exists(UPGRADE_MENU_SCRIPT_PATH):
		return
	if get_node_or_null("UpgradeMenu") != null:
		return
	var script_res: GDScript = load(UPGRADE_MENU_SCRIPT_PATH) as GDScript
	if script_res != null and script_res.can_instantiate():
		var menu_instance: Variant = script_res.new()
		if menu_instance is Node:
			var menu_node: Node = menu_instance as Node
			menu_node.name = "UpgradeMenu"
			add_child(menu_node)


func _set_pause_menu_enabled(enabled: bool) -> void:
	var pause_menu: Node = get_node_or_null("PauseMenu")
	if not is_instance_valid(pause_menu):
		return
	if not enabled and "_is_open" in pause_menu and bool(pause_menu.get("_is_open")):
		if pause_menu.has_method("toggle_pause"):
			pause_menu.call("toggle_pause")
	pause_menu.set_process_unhandled_input(enabled)


func _configure_player_camera() -> void:
	if not is_instance_valid(player):
		return
	var cam: Camera2D = player.get_node_or_null("Camera2D") as Camera2D
	if cam == null:
		for child: Node in player.get_children():
			if child is Camera2D:
				cam = child as Camera2D
				break
	if not is_instance_valid(cam):
		return

	cam.limit_left = camera_limit_left
	cam.limit_right = camera_limit_right
	cam.limit_top = camera_limit_top
	cam.limit_bottom = camera_limit_bottom
	cam.limit_smoothed = true


func _apply_ambient_tint() -> void:
	if ambient_tint.is_equal_approx(Color(1.0, 1.0, 1.0, 1.0)):
		return

	var existing: CanvasModulate = null
	for child: Node in get_children():
		if child is CanvasModulate:
			existing = child as CanvasModulate
			break

	if is_instance_valid(existing):
		existing.color = ambient_tint
	else:
		var modulate_node := CanvasModulate.new()
		modulate_node.name = "AmbientModulate"
		modulate_node.color = ambient_tint
		add_child(modulate_node)


func _instantiate_death_screen() -> CanvasLayer:
	var death_screen: CanvasLayer = DEATH_SCREEN_SCENE.instantiate() as CanvasLayer
	death_screen.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(death_screen)
	return death_screen


func _load_checkpoint_if_any() -> void:
	var saved: Variant = GameState.load_checkpoint(save_section)
	if saved is Vector2:
		respawn_position = saved as Vector2
		if is_instance_valid(player):
			player.global_position = respawn_position


func _resolve_act_title() -> String:
	var path: String = scene_file_path
	if path.contains("Fase1") or save_section == "fase_1":
		return "Ato I — Floresta do Véu"
	if path.contains("Fase2") or save_section == "fase_2":
		return "Ato II — Ruínas das Colunas"
	if path.contains("Fase3") or save_section == "fase_3":
		return "Ato III — Santuário do Véu"
	if level_title != "":
		return level_title
	return ""


func _show_act_title_card() -> void:
	var title_text: String = _resolve_act_title()
	if title_text == "":
		return

	if _cached_chomsky_font == null and ResourceLoader.exists(FONT_CHOMSKY_PATH):
		_cached_chomsky_font = load(FONT_CHOMSKY_PATH) as Font

	var layer := CanvasLayer.new()
	layer.name = "ActTitleCard"
	layer.layer = 35

	var root_box := CenterContainer.new()
	root_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	root_box.offset_top = 86.0
	root_box.offset_bottom = 176.0
	root_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.modulate.a = 0.0

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 6)

	var title_lbl := Label.new()
	title_lbl.text = title_text
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _cached_chomsky_font != null:
		title_lbl.add_theme_font_override("font", _cached_chomsky_font)
	title_lbl.add_theme_font_size_override("font_size", 36)
	title_lbl.add_theme_color_override("font_color", ACT_TITLE_GOLD)
	title_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.035, 0.05, 0.94))
	title_lbl.add_theme_constant_override("outline_size", 3)
	title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.80))
	title_lbl.add_theme_constant_override("shadow_offset_x", 1)
	title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	vbox.add_child(title_lbl)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(260.0, 2.0)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.color = Color(ACT_TITLE_GOLD.r, ACT_TITLE_GOLD.g, ACT_TITLE_GOLD.b, 0.72)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(rule)

	root_box.add_child(vbox)
	layer.add_child(root_box)
	add_child(layer)

	var tw: Tween = layer.create_tween()
	tw.tween_property(root_box, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.6)
	tw.tween_property(root_box, "modulate:a", 0.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(layer.queue_free)

