class_name LevelBase
extends Node2D

const SAVE_PATH := "user://savegame.cfg"
const DEATH_SCREEN_SCENE: PackedScene = preload("res://scenes/ui/deathscreen.tscn")

@export var save_section: String = "fase_1"

@onready var player: CharacterBody2D = $Player

var respawn_position: Vector2 = Vector2.ZERO


func _enter_tree() -> void:
	add_to_group("game")


func _ready() -> void:
	if is_instance_valid(player):
		respawn_position = player.global_position
		_load_checkpoint_if_any()
		if player.has_signal("died"):
			player.died.connect(_on_player_died)


func get_last_checkpoint() -> Vector2:
	return respawn_position


func set_checkpoint(new_respawn_position: Vector2) -> void:
	respawn_position = new_respawn_position
	_save_checkpoint()
	if is_instance_valid(player) and player.has_method("reset_health"):
		player.reset_health()


func _on_player_died() -> void:
	var death_screen := _instantiate_death_screen()
	await death_screen.finished

	if is_instance_valid(player):
		if player.has_method("respawn_at"):
			player.respawn_at(respawn_position)
		else:
			player.global_position = respawn_position
		_on_after_respawn()


func _on_after_respawn() -> void:
	pass


func _instantiate_death_screen() -> CanvasLayer:
	var death_screen := DEATH_SCREEN_SCENE.instantiate() as CanvasLayer
	get_tree().root.add_child(death_screen)
	return death_screen


func _load_checkpoint_if_any() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	if not config.has_section_key(save_section, "respawn_x"):
		return

	var x := float(config.get_value(save_section, "respawn_x", respawn_position.x))
	var y := float(config.get_value(save_section, "respawn_y", respawn_position.y))
	respawn_position = Vector2(x, y)
	if is_instance_valid(player):
		player.global_position = respawn_position


func _save_checkpoint() -> void:
	var config := ConfigFile.new()
	# Preserva checkpoints salvos em outras fases antes de atualizar a seção atual.
	config.load(SAVE_PATH)
	config.set_value(save_section, "respawn_x", respawn_position.x)
	config.set_value(save_section, "respawn_y", respawn_position.y)
	config.save(SAVE_PATH)
