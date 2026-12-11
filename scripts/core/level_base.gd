class_name LevelBase
extends Node2D

const DEATH_SCREEN_SCENE: PackedScene = preload("res://scenes/ui/deathscreen.tscn")
const PAUSE_MENU_PATH := "res://scenes/ui/pause_menu.tscn"

@export var save_section: String = "fase_1"
@export var music_track: String = "level"

@onready var player: CharacterBody2D = $Player

var respawn_position: Vector2 = Vector2.ZERO


func _enter_tree() -> void:
	add_to_group("game")


func _ready() -> void:
	if scene_file_path != "":
		GameState.set_current_level(scene_file_path)

	if music_track != "":
		AudioManager.play_music(music_track)

	if is_instance_valid(player):
		respawn_position = player.global_position
		_load_checkpoint_if_any()
		if player.has_signal("died"):
			player.died.connect(_on_player_died)

	_mount_pause_menu()


func _mount_pause_menu() -> void:
	if not ResourceLoader.exists(PAUSE_MENU_PATH):
		return
	if get_node_or_null("PauseMenu") != null:
		return
	var packed := load(PAUSE_MENU_PATH) as PackedScene
	if packed:
		var menu := packed.instantiate()
		menu.name = "PauseMenu"
		add_child(menu)


func get_last_checkpoint() -> Vector2:
	return respawn_position


func set_checkpoint(new_respawn_position: Vector2) -> void:
	respawn_position = new_respawn_position
	GameState.save_checkpoint(save_section, respawn_position)
	if is_instance_valid(player) and player.has_method("reset_health"):
		player.reset_health()


func respawn_from_checkpoint() -> void:
	if is_instance_valid(player):
		if player.has_method("respawn_at"):
			player.respawn_at(respawn_position)
		else:
			player.global_position = respawn_position
		_on_after_respawn()


func _on_player_died() -> void:
	var death_screen := _instantiate_death_screen()
	await death_screen.finished
	respawn_from_checkpoint()


func _on_after_respawn() -> void:
	pass


func _instantiate_death_screen() -> CanvasLayer:
	var death_screen := DEATH_SCREEN_SCENE.instantiate() as CanvasLayer
	get_tree().root.add_child(death_screen)
	return death_screen


func _load_checkpoint_if_any() -> void:
	var saved: Variant = GameState.load_checkpoint(save_section)
	if saved is Vector2:
		respawn_position = saved as Vector2
		if is_instance_valid(player):
			player.global_position = respawn_position
