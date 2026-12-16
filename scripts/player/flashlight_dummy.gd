extends Node2D
class_name FlashlightDummy

signal target_entered(target: Node2D)
signal target_exited(target: Node2D)
signal flashlight_toggled(is_on: bool)

const CONE_TEX_SIZE: int = 128

static var _cone_texture_cache: Dictionary = {}
static var _tip_glow_texture: Texture2D = null

@export var enabled: bool = false:
	set(value):
		if enabled == value:
			return
		enabled = value
		_update_enabled()
		flashlight_toggled.emit(value)

@export_range(50.0, 2500.0, 10.0) var beam_length: float = 250.0:
	set(value):
		beam_length = value
		_update_beam_geometry()
		_update_light_texture_scale()

@export_range(1.0, 179.0, 1.0) var beam_angle_deg: float = 25.0:
	set(value):
		beam_angle_deg = value
		_update_beam_geometry()
		_update_light_texture()

@export_range(0.0, 1.0, 0.01) var edge_softness: float = 0.12:
	set(value):
		edge_softness = value
		_update_light_texture()

@export_range(0.0, 1.0, 0.01) var radial_falloff: float = 0.9:
	set(value):
		radial_falloff = value
		_update_light_texture()

@export var target_collision_mask: int = 25:
	set(value):
		target_collision_mask = value
		if is_instance_valid(_beam_area):
			_beam_area.collision_mask = target_collision_mask

# Camada 1 = paredes/tiles sólidos que bloqueiam o feixe de luz.
@export var occluder_collision_mask: int = 1

@export var target_group: StringName = &"light_target"

@export var debug_draw: bool = false:
	set(value):
		debug_draw = value
		queue_redraw()

@onready var _light: PointLight2D = $Light
@onready var _tip_glow: PointLight2D = get_node_or_null("TipGlow") as PointLight2D
@onready var _beam_area: Area2D = $BeamArea
@onready var _beam_collision: CollisionPolygon2D = $BeamArea/BeamCollision

var _prev_overlapping: Dictionary = {}
var _tip_pulse_time: float = 0.0


func _ready() -> void:
	_beam_area.monitoring = true
	_beam_area.monitorable = false
	_beam_area.collision_layer = 0
	_beam_area.collision_mask = target_collision_mask

	_update_light_texture()
	_update_light_texture_scale()
	_setup_tip_glow()
	_update_beam_geometry()
	_update_enabled()


func _process(delta: float) -> void:
	_aim_to_mouse()
	_emit_overlap_signals()
	if is_instance_valid(_tip_glow) and enabled:
		_tip_pulse_time += delta
		_tip_glow.energy = 2.1 + 0.35 * sin(_tip_pulse_time * 12.0)


func _draw() -> void:
	if not debug_draw:
		return

	draw_circle(Vector2.ZERO, 8.0, Color(1, 1, 1, 0.9))

	var half_angle := deg_to_rad(beam_angle_deg) * 0.5
	var left := Vector2(beam_length, 0).rotated(-half_angle)
	var right := Vector2(beam_length, 0).rotated(half_angle)
	var col := Color(1, 1, 0.4, 0.7)
	draw_line(Vector2.ZERO, left, col, 2.0)
	draw_line(Vector2.ZERO, right, col, 2.0)
	draw_arc(Vector2.ZERO, beam_length, -half_angle, half_angle, 32, col, 2.0)


func _aim_to_mouse() -> void:
	var dir := get_global_mouse_position() - global_position
	if dir.length_squared() <= 0.0001:
		return
	global_rotation = dir.angle()


func _update_enabled() -> void:
	if not is_inside_tree():
		return
	_light.visible = enabled
	if is_instance_valid(_tip_glow):
		_tip_glow.visible = enabled
		_tip_glow.enabled = enabled
	_beam_area.monitoring = enabled
	set_process(enabled)
	if not enabled and not _prev_overlapping.is_empty():
		for body in _prev_overlapping.keys():
			if is_instance_valid(body):
				target_exited.emit(body)
		_prev_overlapping.clear()
	queue_redraw()


func _update_beam_geometry() -> void:
	if not is_inside_tree():
		return

	var half_angle := deg_to_rad(beam_angle_deg) * 0.5
	var base_half_width := 10.0
	var left := Vector2(beam_length, 0).rotated(-half_angle)
	var right := Vector2(beam_length, 0).rotated(half_angle)

	_beam_collision.polygon = PackedVector2Array([
		Vector2(0, -base_half_width),
		left,
		right,
		Vector2(0, base_half_width),
	])

	queue_redraw()


func _update_light_texture_scale() -> void:
	if not is_inside_tree():
		return

	# A textura é CONE_TEX_SIZE x CONE_TEX_SIZE com origem no centro (raio útil = metade).
	_light.texture_scale = beam_length / (float(CONE_TEX_SIZE) * 0.5)


func _update_light_texture() -> void:
	if not is_inside_tree():
		return

	var cache_key := "%d_%.2f_%.2f" % [int(round(beam_angle_deg)), edge_softness, radial_falloff]
	var tex: Texture2D = _cone_texture_cache.get(cache_key, null)
	if tex == null:
		tex = _generate_cone_texture(CONE_TEX_SIZE, CONE_TEX_SIZE)
		_cone_texture_cache[cache_key] = tex
	_light.texture = tex
	_light.rotation = 0.0


func _emit_overlap_signals() -> void:
	if not enabled:
		return

	var overlapping := _beam_area.get_overlapping_bodies()
	var now: Dictionary = {}
	for body in overlapping:
		if body is Node2D and _has_line_of_sight(body as Node2D):
			now[body] = true

	for body in now.keys():
		if not _prev_overlapping.has(body):
			target_entered.emit(body)

	for body in _prev_overlapping.keys():
		if not now.has(body):
			if is_instance_valid(body):
				target_exited.emit(body)

	_prev_overlapping = now


func get_lit_targets() -> Array[Node2D]:
	var result: Array[Node2D] = []
	if not enabled:
		return result

	var overlapping := _beam_area.get_overlapping_bodies()
	for body in overlapping:
		if not (body is Node2D):
			continue
		var target := body as Node2D
		if target_group != &"" and not target.is_in_group(target_group):
			continue
		if _has_line_of_sight(target):
			result.append(target)

	return result


func _has_line_of_sight(target: Node2D) -> bool:
	if occluder_collision_mask == 0:
		return true

	var space := get_world_2d().direct_space_state
	var params := PhysicsRayQueryParameters2D.create(global_position, target.global_position)
	var excluded: Array[RID] = []
	if _beam_area:
		excluded.append(_beam_area.get_rid())
	if target is CollisionObject2D:
		excluded.append((target as CollisionObject2D).get_rid())
	var parent_node := get_parent()
	if parent_node is CollisionObject2D:
		excluded.append((parent_node as CollisionObject2D).get_rid())
	params.exclude = excluded
	params.collision_mask = occluder_collision_mask

	var hit := space.intersect_ray(params)
	return hit.is_empty()


func _generate_cone_texture(w: int, h: int) -> Texture2D:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var center := Vector2(w * 0.5, h * 0.5)
	var max_r := float(w) * 0.5
	var half_angle := deg_to_rad(beam_angle_deg) * 0.5
	var softness := maxf(edge_softness, 0.0001)
	var falloff_exp := lerpf(0.2, 3.0, radial_falloff)

	for y in range(h):
		for x in range(w):
			var vx := float(x) - center.x
			if vx < 0.0:
				continue
			var vy := float(y) - center.y
			var r := sqrt(vx * vx + vy * vy)
			if r <= 0.0001 or r > max_r:
				continue
			var a := absf(atan2(vy, vx))
			if a > (half_angle + softness):
				continue

			var edge_t := 1.0
			if a > half_angle:
				edge_t = 1.0 - ((a - half_angle) / softness)

			var radial_t := pow(1.0 - clampf(r / max_r, 0.0, 1.0), falloff_exp)
			var alpha := clampf(edge_t * radial_t, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, alpha))

	return ImageTexture.create_from_image(img)


func _setup_tip_glow() -> void:
	if not is_instance_valid(_tip_glow):
		return
	if _tip_glow_texture == null:
		var grad: Gradient = Gradient.new()
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.8, 0.92, 1.0, 0.45),
			Color(0.6, 0.82, 1.0, 0.0),
		])
		grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		var radial: GradientTexture2D = GradientTexture2D.new()
		radial.width = 64
		radial.height = 64
		radial.fill = GradientTexture2D.FILL_RADIAL
		radial.fill_from = Vector2(0.5, 0.5)
		radial.fill_to = Vector2(0.5, 0.0)
		radial.gradient = grad
		_tip_glow_texture = radial
	_tip_glow.texture = _tip_glow_texture
	_tip_glow.visible = enabled
	_tip_glow.enabled = enabled
