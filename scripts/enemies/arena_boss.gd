extends Area2D

@export var camera_zoom_arena: Vector2 = Vector2(0.7, 0.7)
@export var boss_node: CharacterBody2D = null

const PLAYER_COLLISION_LAYER := 2

var _camera: Camera2D = null
var _arena_camera: Camera2D = null
var _player: CharacterBody2D = null
var _arena_ativa: bool = false


func _ready() -> void:
	collision_mask |= PLAYER_COLLISION_LAYER
	body_entered.connect(_on_body_entered)
	_alternar_paredes(false)


func _on_body_entered(body: Node2D) -> void:
	if _arena_ativa:
		return

	if body.is_in_group("player") or body.name.to_lower() == "player":
		_player = body as CharacterBody2D
		_arena_ativa = true

		_alternar_paredes(true)

		_camera = _player.get_node_or_null("Camera2D") as Camera2D
		if _camera:
			_preparar_camera_arena()
			var tween := create_tween().set_parallel(true)
			tween.tween_property(_arena_camera, "zoom", camera_zoom_arena, 1.0)
			tween.tween_property(_arena_camera, "global_position", _obter_centro_arena(), 1.0)

		if boss_node == null:
			boss_node = get_tree().current_scene.find_child("Boss", true, false) as CharacterBody2D

		if is_instance_valid(boss_node):
			boss_node.set("player", _player)
			AudioManager.play_music("boss")
			GameState.boss_battle_started.emit(boss_node)


func _preparar_camera_arena() -> void:
	if _arena_camera == null:
		_arena_camera = Camera2D.new()
		_arena_camera.name = "CameraArenaBoss"
		add_child(_arena_camera)

	_arena_camera.global_position = _camera.global_position
	_arena_camera.zoom = _camera.zoom
	_arena_camera.make_current()


func _alternar_paredes(ativar: bool) -> void:
	for child in get_children():
		if child is StaticBody2D:
			for shape in child.get_children():
				if shape is CollisionShape2D:
					shape.set_deferred("disabled", true if child.name.to_lower() == "chao" else not ativar)


func _obter_centro_arena() -> Vector2:
	for child in get_children():
		if child is CollisionShape2D:
			return child.global_position
	return global_position


func encerrar_arena() -> void:
	_alternar_paredes(false)
	_arena_ativa = false
	if is_instance_valid(boss_node):
		boss_node.set("player", null)
	GameState.boss_battle_ended.emit(true)
	AudioManager.play_music("level")
	if _arena_camera and is_instance_valid(_arena_camera) and _camera and is_instance_valid(_camera):
		var tween := create_tween().set_parallel(true)
		tween.tween_property(_arena_camera, "zoom", _camera.zoom, 1.0)
		tween.tween_property(_arena_camera, "global_position", _camera.global_position, 1.0)
		await tween.finished
		_camera.make_current()


func resetar_arena() -> void:
	_alternar_paredes(false)
	_arena_ativa = false
	if is_instance_valid(boss_node):
		if boss_node.has_method("reset_boss"):
			boss_node.reset_boss()
		else:
			boss_node.set("player", null)
	GameState.boss_battle_ended.emit(false)
	AudioManager.play_music("level")
	if _camera and is_instance_valid(_camera):
		_camera.make_current()
