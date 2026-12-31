extends Node2D
class_name CameraIntroPan

const FONT_PIXEL_PATH: String = "res://assets/fonts/Jersey20-Regular.ttf"
static var _cached_skip_font: Font = null

@export var enabled: bool = true
@export var auto_start: bool = true
@export var skippable: bool = true
@export_range(0.0, 30.0, 0.1) var start_delay: float = 0.3
@export_range(0.1, 30.0, 0.1) var duration: float = 5.0
@export_range(0.0, 30.0, 0.1) var hold_end: float = 0.25

@export var override_start_y: bool = false
@export var start_y: float = 0.0
@export var override_end_y: bool = false
@export var end_y: float = 0.0

@export var player_group: StringName = &"player"
@export var player_camera_path: NodePath = NodePath("Camera2D")
@export var player_animated_sprite_path: NodePath = NodePath("AnimatedSprite2D")
@export var idle_animation_name: StringName = &"Idle"

@export var block_player_while_playing: bool = true
@export var block_player_idle_process: bool = true
@export var block_player_input: bool = true
@export var force_player_idle_animation: bool = true

@export var tiles_root_path: NodePath = NodePath("Tiles")

@onready var _intro_camera: Camera2D = $Camera2D
@onready var _start_marker: Marker2D = $Start
@onready var _end_marker: Marker2D = $End

var _playing: bool = false
var _skip_requested: bool = false
var _blocked_player: Node = null
var _blocked_player_prev: Dictionary = {}
var _return_camera: Camera2D = null
var _active_tween: Tween = null
var _skip_layer: CanvasLayer = null


func _ready() -> void:
	if is_instance_valid(_intro_camera):
		_intro_camera.enabled = false
	if auto_start and enabled:
		var section: String = _resolve_level_section()
		if section != "" and (GameState.has_intro_played(section) or GameState.load_checkpoint(section) != null):
			call_deferred("_ensure_player_camera_current")
			return
		if section != "":
			GameState.mark_intro_played(section)
		call_deferred("play")


func _ensure_player_camera_current() -> void:
	if is_instance_valid(_intro_camera):
		_intro_camera.enabled = false
	var player: Node = get_tree().get_first_node_in_group(player_group)
	if is_instance_valid(player):
		var cam: Node = player.get_node_or_null(player_camera_path)
		if cam is Camera2D:
			(cam as Camera2D).enabled = true
			(cam as Camera2D).make_current()


func _exit_tree() -> void:
	if _active_tween != null and _active_tween.is_running():
		_active_tween.kill()
	_active_tween = null
	_unblock_player()
	_hide_skip_prompt(true)
	_playing = false
	_skip_requested = false


func _input(event: InputEvent) -> void:
	if not _playing or not skippable or _skip_requested:
		return
	if _is_skip_event(event):
		get_viewport().set_input_as_handled()
		skip()


func _resolve_level_section() -> String:
	var parent_node: Node = get_parent()
	if parent_node != null and "save_section" in parent_node:
		return String(parent_node.save_section)
	return ""


func play() -> void:
	if _playing or not enabled:
		return
	_playing = true
	_skip_requested = false

	# Espera 1 frame pra garantir que o resto da cena já entrou na árvore.
	await get_tree().process_frame
	if not is_instance_valid(self):
		return

	_return_camera = get_viewport().get_camera_2d()
	var player: Node = get_tree().get_first_node_in_group(player_group)
	if is_instance_valid(player):
		if block_player_while_playing:
			_block_player(player)

		var maybe_cam: Node = player.get_node_or_null(player_camera_path)
		if maybe_cam is Camera2D:
			_return_camera = maybe_cam as Camera2D

	if is_instance_valid(_return_camera):
		_intro_camera.zoom = _return_camera.zoom
		_intro_camera.limit_left = _return_camera.limit_left
		_intro_camera.limit_right = _return_camera.limit_right
		_intro_camera.limit_top = _return_camera.limit_top
		_intro_camera.limit_bottom = _return_camera.limit_bottom

	_intro_camera.global_position = _compute_end_position(_return_camera)
	_intro_camera.enabled = true
	_intro_camera.make_current()

	if _skip_requested:
		_finish_intro()
		return

	if skippable:
		_show_skip_prompt()

	var end_pos: Vector2 = _return_camera.global_position if is_instance_valid(_return_camera) else _compute_start_position(_return_camera)
	_active_tween = create_tween()
	if start_delay > 0.0:
		_active_tween.tween_interval(start_delay)
	_active_tween.tween_property(_intro_camera, "global_position", end_pos, duration) \
		.set_trans(Tween.TRANS_SINE) \
		.set_ease(Tween.EASE_IN_OUT)
	if hold_end > 0.0:
		_active_tween.tween_interval(hold_end)
	_active_tween.finished.connect(_finish_intro, CONNECT_ONE_SHOT)


## Smoothly cancels the intro pan and returns control and camera focus to the player.
func skip() -> void:
	if not _playing or _skip_requested:
		return
	_skip_requested = true

	if _active_tween != null and _active_tween.is_running():
		_active_tween.kill()
		_active_tween = null

	_hide_skip_prompt(false)

	var target_pos: Vector2 = _return_camera.global_position if is_instance_valid(_return_camera) else _compute_start_position(_return_camera)
	_active_tween = create_tween()
	_active_tween.set_trans(Tween.TRANS_CUBIC)
	_active_tween.set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(_intro_camera, "global_position", target_pos, 0.22)
	_active_tween.finished.connect(_finish_intro, CONNECT_ONE_SHOT)


func _finish_intro() -> void:
	if not _playing:
		return
	if is_instance_valid(_return_camera):
		_return_camera.make_current()

	_unblock_player()
	_hide_skip_prompt(false)
	_active_tween = null
	_return_camera = null
	_playing = false
	_skip_requested = false


func _is_skip_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return false
		var code: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
		if code in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E, KEY_ESCAPE]:
			return true
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("Interact") or event.is_action_pressed("Pause"):
			return true
	elif event is InputEventMouseButton:
		var mb_event: InputEventMouseButton = event as InputEventMouseButton
		if mb_event.pressed and mb_event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			return true
	return false


func _show_skip_prompt() -> void:
	_hide_skip_prompt(true)
	if _cached_skip_font == null and ResourceLoader.exists(FONT_PIXEL_PATH):
		_cached_skip_font = load(FONT_PIXEL_PATH) as Font

	_skip_layer = CanvasLayer.new()
	_skip_layer.name = "IntroSkipPrompt"
	_skip_layer.layer = 40

	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skip_layer.add_child(root)

	var label := Label.new()
	label.text = "[Espaço] Pular"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	label.offset_left = -220.0
	label.offset_top = -52.0
	label.offset_right = -24.0
	label.offset_bottom = -18.0
	if _cached_skip_font != null:
		label.add_theme_font_override("font", _cached_skip_font)
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(0.90, 0.85, 0.74, 0.88))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.04, 0.90))
	label.add_theme_constant_override("outline_size", 2)
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.02, 0.78))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.modulate.a = 0.0
	root.add_child(label)

	add_child(_skip_layer)

	var fade_in: Tween = label.create_tween()
	fade_in.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	fade_in.tween_property(label, "modulate:a", 1.0, 0.35)


func _hide_skip_prompt(immediate: bool) -> void:
	if not is_instance_valid(_skip_layer):
		_skip_layer = null
		return
	var layer_ref: CanvasLayer = _skip_layer
	_skip_layer = null
	if immediate:
		layer_ref.queue_free()
		return
	var root: Control = layer_ref.get_child(0) as Control if layer_ref.get_child_count() > 0 else null
	if is_instance_valid(root):
		var fade_out: Tween = layer_ref.create_tween()
		fade_out.tween_property(root, "modulate:a", 0.0, 0.18)
		fade_out.tween_callback(layer_ref.queue_free)
	else:
		layer_ref.queue_free()


func _block_player(player: Node) -> void:
	if not is_instance_valid(player):
		return
	if is_instance_valid(_blocked_player):
		return

	_blocked_player = player
	_blocked_player_prev.clear()
	_blocked_player_prev["physics"] = player.is_physics_processing()
	_blocked_player_prev["idle"] = player.is_processing()

	if block_player_input:
		if player.has_method("is_processing_input"):
			_blocked_player_prev["input"] = player.is_processing_input()
		if player.has_method("is_processing_unhandled_input"):
			_blocked_player_prev["unhandled_input"] = player.is_processing_unhandled_input()
		if player.has_method("is_processing_unhandled_key_input"):
			_blocked_player_prev["unhandled_key_input"] = player.is_processing_unhandled_key_input()

	# Para CharacterBody2D, zera velocidade pra não “carregar” movimento.
	if player is CharacterBody2D:
		(player as CharacterBody2D).velocity = Vector2.ZERO

	if force_player_idle_animation:
		_force_player_idle(player)

	player.set_physics_process(false)
	if block_player_idle_process:
		player.set_process(false)
	if block_player_input:
		if player.has_method("set_process_input"):
			player.set_process_input(false)
		if player.has_method("set_process_unhandled_input"):
			player.set_process_unhandled_input(false)
		if player.has_method("set_process_unhandled_key_input"):
			player.set_process_unhandled_key_input(false)


func _force_player_idle(player: Node) -> void:
	if not is_instance_valid(player):
		return
	var sprite: Node = player.get_node_or_null(player_animated_sprite_path)
	if sprite is AnimatedSprite2D:
		var anim_sprite: AnimatedSprite2D = sprite as AnimatedSprite2D
		if idle_animation_name != &"":
			anim_sprite.play(idle_animation_name)
		# Offset padrão do seu Idle é 0; evita ficar com offset de corrida/pulo.
		anim_sprite.offset.y = 0


func _unblock_player() -> void:
	if not is_instance_valid(_blocked_player):
		_blocked_player = null
		_blocked_player_prev.clear()
		return

	_blocked_player.set_physics_process(bool(_blocked_player_prev.get("physics", true)))
	_blocked_player.set_process(bool(_blocked_player_prev.get("idle", true)))

	if block_player_input:
		if _blocked_player.has_method("set_process_input"):
			_blocked_player.set_process_input(bool(_blocked_player_prev.get("input", true)))
		if _blocked_player.has_method("set_process_unhandled_input"):
			_blocked_player.set_process_unhandled_input(bool(_blocked_player_prev.get("unhandled_input", true)))
		if _blocked_player.has_method("set_process_unhandled_key_input"):
			_blocked_player.set_process_unhandled_key_input(bool(_blocked_player_prev.get("unhandled_key_input", true)))

	_blocked_player = null
	_blocked_player_prev.clear()


func _markers_configured() -> bool:
	return _start_marker.global_position.distance_to(_end_marker.global_position) > 1.0


func _compute_start_position(return_camera: Camera2D) -> Vector2:
	if _markers_configured():
		return _start_marker.global_position

	var bounds: Array[float] = _try_get_level_bounds_x()
	if bounds.is_empty():
		return _start_marker.global_position

	var cam_y: float
	if override_start_y:
		cam_y = start_y
	else:
		cam_y = return_camera.global_position.y if is_instance_valid(return_camera) else _start_marker.global_position.y
	return Vector2(_fit_camera_center_x(bounds[0], bounds[1], return_camera), cam_y)


func _compute_end_position(return_camera: Camera2D) -> Vector2:
	if _markers_configured():
		return _end_marker.global_position

	var bounds: Array[float] = _try_get_level_bounds_x()
	if bounds.is_empty():
		return _end_marker.global_position

	var cam_y: float
	if override_end_y:
		cam_y = end_y
	else:
		cam_y = return_camera.global_position.y if is_instance_valid(return_camera) else _end_marker.global_position.y
	return Vector2(_fit_camera_center_x(bounds[1], bounds[0], return_camera), cam_y)


func _fit_camera_center_x(target_edge_x: float, other_edge_x: float, return_camera: Camera2D) -> float:
	# Ajusta para a câmera não mostrar “fora do mapa” (aproximação baseada no viewport).
	var zoom_x: float = _intro_camera.zoom.x
	if is_instance_valid(return_camera):
		zoom_x = return_camera.zoom.x

	var half_view_w: float = get_viewport_rect().size.x * 0.5
	var half_world_w: float = half_view_w / maxf(zoom_x, 0.0001)

	var min_x: float = minf(target_edge_x, other_edge_x) + half_world_w
	var max_x: float = maxf(target_edge_x, other_edge_x) - half_world_w
	if max_x < min_x:
		return (minf(target_edge_x, other_edge_x) + maxf(target_edge_x, other_edge_x)) * 0.5
	return clampf(target_edge_x, min_x, max_x)


func _try_get_level_bounds_x() -> Array[float]:
	# Retorna [min_x, max_x] em coordenadas globais, baseado no TileMap.
	var tiles_root: Node = get_parent().get_node_or_null(tiles_root_path)
	var layers: Array[TileMapLayer] = []

	if is_instance_valid(tiles_root):
		layers = _collect_tile_layers(tiles_root)
	else:
		layers = _collect_tile_layers(get_tree().current_scene)

	var has_any: bool = false
	var min_x: float = INF
	var max_x: float = -INF

	for layer: TileMapLayer in layers:
		if not is_instance_valid(layer):
			continue
		if not layer.has_method("get_used_rect"):
			continue

		var rect: Rect2i = layer.get_used_rect()
		if rect.size.x <= 0 or rect.size.y <= 0:
			continue

		var tile_size := Vector2(16, 16)
		if layer.tile_set:
			tile_size = Vector2(layer.tile_set.tile_size)

		var left_cell: Vector2i = rect.position
		var right_cell: Vector2i = rect.position + Vector2i(rect.size.x - 1, 0)

		var left_center: Vector2 = layer.to_global(layer.map_to_local(left_cell))
		var right_center: Vector2 = layer.to_global(layer.map_to_local(right_cell))

		var left_edge: float = left_center.x - tile_size.x * 0.5
		var right_edge: float = right_center.x + tile_size.x * 0.5

		min_x = minf(min_x, left_edge)
		max_x = maxf(max_x, right_edge)
		has_any = true

	if not has_any:
		return []

	return [min_x, max_x]


func _collect_tile_layers(root: Node) -> Array[TileMapLayer]:
	var result: Array[TileMapLayer] = []
	if not is_instance_valid(root):
		return result

	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is TileMapLayer:
			result.append(n as TileMapLayer)
		for child: Node in n.get_children():
			if child is Node:
				stack.append(child)

	return result
