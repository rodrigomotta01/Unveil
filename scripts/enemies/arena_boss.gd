extends Area2D

## Boss encounter arena controller for Fase III — Santuário do Véu.
## Seals arena walls once the player crosses into the cathedral combat floor,
## smoothly frames CameraArena, exposes exact world-space arena bounds and
## safe central cathedral floor respawn coordinates, and coordinates Boss start/reset/victory.

@export var camera_zoom_arena: Vector2 = Vector2(0.84, 0.84)
@export var camera_target_position: Vector2 = Vector2(3104.0, 330.0)
@export var arena_bounds_rect: Rect2 = Rect2(2368.0, 96.0, 1472.0, 364.0)
@export var trigger_min_x: float = 2460.0
@export var safe_respawn_point: Vector2 = Vector2(3104.0, 428.0)
@export var boss_node: CharacterBody2D = null

const PLAYER_COLLISION_LAYER: int = 2
const TERRAIN_COLLISION_MASK: int = 1
const PLAYER_FEET_OFFSET: float = 52.0

var is_active: bool = false
var _arena_ativa: bool = false
var _camera: Camera2D = null
var _arena_camera: Camera2D = null
var _player: CharacterBody2D = null
var _pending_player: CharacterBody2D = null
var _camera_tween: Tween = null


func _ready() -> void:
	add_to_group("boss_arena")
	collision_mask |= PLAYER_COLLISION_LAYER
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_alternar_paredes(false)


func _physics_process(_delta: float) -> void:
	if is_active:
		return
	if is_instance_valid(_pending_player) and _pending_player.get("is_dead") != true:
		if _pending_player.global_position.x >= trigger_min_x:
			_ativar_arena(_pending_player)


func _on_body_entered(body: Node2D) -> void:
	if is_active:
		return

	if body.is_in_group("player") or body.name.to_lower() == "player":
		var player_body := body as CharacterBody2D
		if not is_instance_valid(player_body) or player_body.get("is_dead") == true:
			return
		_pending_player = player_body
		if player_body.global_position.x >= trigger_min_x:
			_ativar_arena(player_body)


func _on_body_exited(body: Node2D) -> void:
	if body == _pending_player:
		_pending_player = null


func _ativar_arena(player_body: CharacterBody2D) -> void:
	if is_active or not is_instance_valid(player_body):
		return

	_player = player_body
	_pending_player = null
	is_active = true
	_arena_ativa = true

	_alternar_paredes(true)
	AudioManager.stop_ambience()
	AudioManager.play_sfx("arena_seal", -1.0)
	if EffectsManager.has_method("shake_camera"):
		EffectsManager.call("shake_camera", 0.25, 0.2)
	else:
		EffectsManager.shake(0.25, 0.2)

	_camera = _player.get_node_or_null("Camera2D") as Camera2D
	if is_instance_valid(_camera):
		_preparar_camera_arena()
		if _camera_tween != null and _camera_tween.is_running():
			_camera_tween.kill()
		_camera_tween = create_tween().set_parallel(true)
		_camera_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_camera_tween.tween_property(_arena_camera, "zoom", camera_zoom_arena, 1.0)
		_camera_tween.tween_property(_arena_camera, "global_position", _obter_centro_arena(), 1.0)

	if not is_instance_valid(boss_node):
		boss_node = get_tree().current_scene.find_child("Boss", true, false) as CharacterBody2D

	if is_instance_valid(boss_node):
		if boss_node.has_method("set_arena_bounds"):
			boss_node.call("set_arena_bounds", get_arena_bounds())
		boss_node.set("player", _player)
		AudioManager.play_music("boss")
		GameState.boss_battle_started.emit(boss_node)


## Returns the exact world-space Rect2 enclosing the Boss arena (2368..3840, y = 96..460).
func get_arena_bounds() -> Rect2:
	if arena_bounds_rect.size.x > 32.0 and arena_bounds_rect.size.y > 32.0:
		return arena_bounds_rect

	for child in get_children():
		if child is CollisionShape2D:
			var col := child as CollisionShape2D
			if col.shape is RectangleShape2D:
				var rect_shape := col.shape as RectangleShape2D
				var world_size: Vector2 = rect_shape.size * col.global_scale.abs()
				return Rect2(col.global_position - world_size * 0.5, world_size)
	return Rect2(Vector2(2368.0, 96.0), Vector2(1472.0, 364.0))


## Returns a guaranteed safe standing position on the firm cathedral floor
## (default center (3104, 428) well clear of both corner spike pits).
## If the Boss is hovering directly over the center, picks the safest side floor spot.
func get_safe_respawn_position() -> Vector2:
	var bounds := get_arena_bounds()
	var center_x: float = safe_respawn_point.x
	var candidate_xs: Array[float] = [
		center_x,
		clampf(bounds.position.x + 336.0, bounds.position.x + 160.0, bounds.end.x - 160.0),
		clampf(bounds.end.x - 336.0, bounds.position.x + 160.0, bounds.end.x - 160.0),
	]

	var safe_points: Array[Vector2] = []
	if is_inside_tree():
		var space := get_world_2d().direct_space_state
		# Raycast from below the mid-tier platforms (y = 432) down to the main cathedral floor (y = 480)
		var ray_top_y: float = bounds.end.y - 24.0
		var ray_bot_y: float = bounds.end.y + 72.0
		for cx: float in candidate_xs:
			var params := PhysicsRayQueryParameters2D.create(
				Vector2(cx, ray_top_y),
				Vector2(cx, ray_bot_y),
				TERRAIN_COLLISION_MASK
			)
			params.exclude = [get_rid()]
			var hit: Dictionary = space.intersect_ray(params)
			if not hit.is_empty():
				var hit_pos: Vector2 = hit["position"] as Vector2
				safe_points.append(Vector2(cx, hit_pos.y - PLAYER_FEET_OFFSET))

	if not safe_points.is_empty():
		# Prefer the central cathedral floor if the Boss is not directly on top of it.
		var center_pt: Vector2 = safe_points[0]
		if not is_instance_valid(boss_node) or center_pt.distance_to(boss_node.global_position) >= 130.0:
			return center_pt

		var best_point: Vector2 = center_pt
		var best_dist: float = -1.0
		for pt: Vector2 in safe_points:
			var d: float = pt.distance_to(boss_node.global_position)
			if d > best_dist:
				best_dist = d
				best_point = pt
		return best_point

	return safe_respawn_point


func _preparar_camera_arena() -> void:
	if not is_instance_valid(_arena_camera):
		var existing := get_node_or_null("CameraArena") as Camera2D
		if is_instance_valid(existing):
			_arena_camera = existing
		else:
			_arena_camera = Camera2D.new()
			_arena_camera.name = "CameraArena"
			add_child(_arena_camera)

	_arena_camera.limit_left = -100000
	_arena_camera.limit_right = 100000
	_arena_camera.limit_top = -100000
	_arena_camera.limit_bottom = 100000
	_arena_camera.position_smoothing_enabled = false
	_arena_camera.global_position = _camera.get_screen_center_position()
	_arena_camera.zoom = _camera.zoom
	_arena_camera.make_current()


func _alternar_paredes(ativar: bool) -> void:
	for child in get_children():
		if child is StaticBody2D:
			var lower_name: String = child.name.to_lower()
			var disable_wall: bool = true if lower_name == "chao" else not ativar
			for shape in child.get_children():
				if shape is CollisionShape2D:
					shape.set_deferred("disabled", disable_wall)


func _obter_centro_arena() -> Vector2:
	if camera_target_position != Vector2.ZERO:
		return camera_target_position
	return get_arena_bounds().get_center()


func encerrar_arena() -> void:
	_alternar_paredes(false)
	is_active = false
	_arena_ativa = false
	_pending_player = null
	if is_instance_valid(boss_node):
		boss_node.set("player", null)
	GameState.boss_battle_ended.emit(true)
	AudioManager.play_music("level")
	if is_inside_tree() and is_instance_valid(_arena_camera) and is_instance_valid(_camera):
		if _camera_tween != null and _camera_tween.is_running():
			_camera_tween.kill()
		_camera_tween = create_tween().set_parallel(true)
		_camera_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_camera_tween.tween_property(_arena_camera, "zoom", _camera.zoom, 1.0)
		_camera_tween.tween_property(_arena_camera, "global_position", _camera.global_position, 1.0)
		_camera_tween.chain().tween_callback(func() -> void:
			if is_instance_valid(_camera):
				_camera.make_current()
		)


func resetar_arena() -> void:
	_alternar_paredes(false)
	is_active = false
	_arena_ativa = false
	_pending_player = null
	if _camera_tween != null and _camera_tween.is_running():
		_camera_tween.kill()
	if is_instance_valid(boss_node):
		if boss_node.has_method("reset_boss"):
			boss_node.reset_boss()
		else:
			boss_node.set("player", null)
	GameState.boss_battle_ended.emit(false)
	AudioManager.play_music("level")
	if is_instance_valid(_camera):
		_camera.make_current()
