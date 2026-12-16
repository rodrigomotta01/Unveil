extends Area2D

@export var camera_zoom_arena: Vector2 = Vector2(0.7, 0.7)
@export var boss_node: CharacterBody2D = null

const PLAYER_COLLISION_LAYER: int = 2
const LEVEL_MUSIC_TRACK: String = "fase_3"

var _camera: Camera2D = null
var _arena_camera: Camera2D = null
var _camera_tween: Tween = null
var _player: CharacterBody2D = null
var _arena_ativa: bool = false


func _ready() -> void:
	collision_mask |= PLAYER_COLLISION_LAYER
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_alternar_paredes(false)


func _on_body_entered(body: Node2D) -> void:
	if _arena_ativa:
		return

	if not (body.is_in_group("player") or body.name.to_lower() == "player"):
		return
	if body.get("is_dead") == true:
		return

	if boss_node == null and get_tree().current_scene != null:
		boss_node = get_tree().current_scene.find_child("Boss", true, false) as CharacterBody2D
	if not is_instance_valid(boss_node) or boss_node.get("is_dead") == true:
		return

	_player = body as CharacterBody2D
	_arena_ativa = true

	_alternar_paredes(true)

	_camera = _player.get_node_or_null("Camera2D") as Camera2D
	if _camera:
		_preparar_camera_arena()
		_kill_camera_tween()
		_camera_tween = create_tween().set_parallel(true)
		_camera_tween.tween_property(_arena_camera, "zoom", camera_zoom_arena, 1.0)
		_camera_tween.tween_property(_arena_camera, "global_position", _obter_centro_arena(), 1.0)

	boss_node.set("player", _player)
	AudioManager.play_music("boss")
	GameState.boss_battle_started.emit(boss_node)


func _preparar_camera_arena() -> void:
	if _arena_camera == null or not is_instance_valid(_arena_camera):
		_arena_camera = Camera2D.new()
		_arena_camera.name = "CameraArenaBoss"
		add_child(_arena_camera)

	_arena_camera.global_position = _camera.global_position
	_arena_camera.zoom = _camera.zoom
	_arena_camera.make_current()


func _kill_camera_tween() -> void:
	if is_instance_valid(_camera_tween):
		_camera_tween.kill()
		_camera_tween = null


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


func _clear_souls() -> void:
	if not is_inside_tree():
		return
	for soul in get_tree().get_nodes_in_group("boss_souls"):
		if is_instance_valid(soul):
			soul.queue_free()


func _restore_level_music() -> void:
	if AudioManager.MUSIC_TRACKS.has(LEVEL_MUSIC_TRACK):
		AudioManager.play_music(LEVEL_MUSIC_TRACK)
	else:
		AudioManager.play_music("level")


func encerrar_arena() -> void:
	_alternar_paredes(false)
	_arena_ativa = false
	_player = null
	if is_instance_valid(boss_node):
		boss_node.set("player", null)
	_clear_souls()
	GameState.boss_battle_ended.emit(true)
	_restore_level_music()
	if _arena_camera and is_instance_valid(_arena_camera) and _camera and is_instance_valid(_camera):
		_kill_camera_tween()
		_camera_tween = create_tween().set_parallel(true)
		_camera_tween.tween_property(_arena_camera, "zoom", _camera.zoom, 1.0)
		_camera_tween.tween_property(_arena_camera, "global_position", _camera.global_position, 1.0)
		await _camera_tween.finished
		if is_inside_tree() and is_instance_valid(_camera) and not _arena_ativa:
			_camera.make_current()


func resetar_arena() -> void:
	_alternar_paredes(false)
	_arena_ativa = false
	_player = null
	_kill_camera_tween()
	_clear_souls()
	if is_instance_valid(boss_node):
		if boss_node.has_method("reset_boss"):
			boss_node.reset_boss()
		else:
			boss_node.set("player", null)
	GameState.boss_battle_ended.emit(false)
	_restore_level_music()
	if is_instance_valid(_camera):
		_camera.make_current()
