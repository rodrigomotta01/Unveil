extends Node2D
class_name FlashlightDummy

signal target_entered(target: Node2D)
signal target_exited(target: Node2D)
signal flashlight_toggled(is_on: bool)
signal battery_changed(current: float, max_val: float, overheated: bool)

const CONE_TEX_SIZE: int = 128

const BATTERY_DRAIN_RATE: float = 18.0
const BATTERY_RECHARGE_RATE: float = 34.0
const BATTERY_RECHARGE_DELAY: float = 0.35
const OVERHEAT_RECOVERY_RATIO: float = 0.30
const LOW_BATTERY_THRESHOLD: float = 0.25
const LOS_SAMPLE_OFFSETS: Array[Vector2] = [
	Vector2.ZERO,
	Vector2(0.0, -14.0),
	Vector2(0.0, 10.0),
]

static var _cone_texture_cache: Dictionary = {}

@export var enabled: bool = false:
	set(value):
		if value and _overheated:
			return
		if enabled == value:
			return
		enabled = value
		if not enabled:
			_recharge_delay_timer = BATTERY_RECHARGE_DELAY
		else:
			_recharge_delay_timer = 0.0
		_update_enabled()
		flashlight_toggled.emit(enabled)

@export_range(0.5, 10.0, 0.1) var light_energy: float = 4.2:
	set(value):
		light_energy = value
		if is_instance_valid(_light) and not _is_low_battery_flickering():
			_light.energy = light_energy

@export_range(50.0, 2500.0, 10.0) var beam_length: float = 320.0:
	set(value):
		beam_length = value
		_update_beam_geometry()
		_update_light_texture_scale()

@export_range(1.0, 179.0, 1.0) var beam_angle_deg: float = 34.0:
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

# Camada 1 = paredes/tiles solidos que bloqueiam o feixe de luz.
@export var occluder_collision_mask: int = 1

@export var target_group: StringName = &"light_target"

@export var debug_draw: bool = false:
	set(value):
		debug_draw = value
		queue_redraw()

@onready var _light: PointLight2D = $Light
@onready var _beam_area: Area2D = $BeamArea
@onready var _beam_collision: CollisionPolygon2D = $BeamArea/BeamCollision

# Propriedades de compatibilidade e leitura
var is_active: bool:
	get:
		return enabled

var is_on: bool:
	get:
		return enabled

var battery: float = 100.0
var overheated: bool:
	get:
		return _overheated

var _battery_max: float = 100.0
var _overheated: bool = false
var _recharge_delay_timer: float = 0.0
var _flicker_time: float = 0.0
var _pulse_time: float = 0.0
var _prev_overlapping: Dictionary = {}

var _use_fixed_direction: bool = false
var _fixed_direction: Vector2 = Vector2.RIGHT

var _beam_visuals: Node2D = null
var _outer_cone: Sprite2D = null
var _inner_cone: Sprite2D = null
var _tip_halo: Sprite2D = null
var _tip_star: Sprite2D = null
var _beam_particles: CPUParticles2D = null

static var _tip_star_texture: Texture2D = null
static var _tip_halo_texture: Texture2D = null
static var _volumetric_cone_texture: Texture2D = null


static func clear_caches() -> void:
	_cone_texture_cache.clear()
	_tip_star_texture = null
	_tip_halo_texture = null
	_volumetric_cone_texture = null


func _ready() -> void:
	_battery_max = GameState.get_lantern_battery_max()
	battery = _battery_max

	if GameState.has_signal("upgrades_changed") and not GameState.upgrades_changed.is_connected(_on_upgrades_changed):
		GameState.upgrades_changed.connect(_on_upgrades_changed)

	_beam_area.monitoring = enabled
	_beam_area.monitorable = false
	_beam_area.collision_layer = 0
	_beam_area.collision_mask = target_collision_mask

	if is_instance_valid(_light):
		_light.color = Color(0.96, 0.99, 1.0, 1.0)
		_light.energy = light_energy

	_setup_moonlight_visuals()
	_update_light_texture()
	_update_light_texture_scale()
	_update_beam_geometry()
	_update_enabled()
	set_process(true)
	battery_changed.emit(battery, _battery_max, _overheated)


func _exit_tree() -> void:
	if GameState.has_signal("upgrades_changed") and GameState.upgrades_changed.is_connected(_on_upgrades_changed):
		GameState.upgrades_changed.disconnect(_on_upgrades_changed)


func _on_upgrades_changed() -> void:
	var new_max: float = GameState.get_lantern_battery_max()
	if new_max > _battery_max:
		battery = minf(new_max, battery + (new_max - _battery_max))
	_battery_max = new_max
	battery = clampf(battery, 0.0, _battery_max)
	battery_changed.emit(battery, _battery_max, _overheated)


func set_fixed_direction(dir: Vector2) -> void:
	if dir.length_squared() <= 0.0001:
		return
	_use_fixed_direction = true
	_fixed_direction = dir.normalized()
	global_rotation = _fixed_direction.angle()


func set_aim_angle(angle_rad: float) -> void:
	_use_fixed_direction = true
	_fixed_direction = Vector2.from_angle(angle_rad)
	global_rotation = angle_rad


func clear_fixed_direction() -> void:
	_use_fixed_direction = false


func _process(delta: float) -> void:
	_update_battery(delta)

	if not enabled:
		return

	if _use_fixed_direction:
		global_rotation = _fixed_direction.angle()
	else:
		_aim_to_mouse()

	_emit_overlap_signals()
	_update_low_battery_flicker(delta)
	_update_beam_pulse(delta)


func _update_battery(delta: float) -> void:
	var prev_battery: float = battery
	var prev_overheated: bool = _overheated

	if enabled:
		battery = maxf(0.0, battery - BATTERY_DRAIN_RATE * delta)
		if battery <= 0.0:
			_trigger_overheat()
	else:
		if _recharge_delay_timer > 0.0:
			_recharge_delay_timer = maxf(0.0, _recharge_delay_timer - delta)
		elif battery < _battery_max:
			battery = minf(_battery_max, battery + BATTERY_RECHARGE_RATE * delta)

		if _overheated and get_battery_ratio() >= OVERHEAT_RECOVERY_RATIO:
			_overheated = false

	if absf(battery - prev_battery) >= 0.01 or _overheated != prev_overheated:
		battery_changed.emit(battery, _battery_max, _overheated)


func _trigger_overheat() -> void:
	battery = 0.0
	_overheated = true
	enabled = false
	AudioManager.play_sfx("overheat")
	EffectsManager.shake(0.18, 0.16)
	if EffectsManager.has_method("spawn_overheat_vfx"):
		EffectsManager.call("spawn_overheat_vfx", global_position)
	else:
		EffectsManager.spawn_burst_particles(
			global_position,
			Color(1.0, 0.55, 0.28),
			12,
			115.0,
			90.0,
			2.6
		)


func _is_low_battery_flickering() -> bool:
	return enabled and get_battery_ratio() < LOW_BATTERY_THRESHOLD


func _update_low_battery_flicker(delta: float) -> void:
	if not is_instance_valid(_light):
		return
	var ratio: float = get_battery_ratio()
	if ratio < LOW_BATTERY_THRESHOLD:
		_flicker_time += delta
		var urgency: float = 1.0 - (ratio / LOW_BATTERY_THRESHOLD)
		var wave: float = 0.5 + 0.5 * sin(_flicker_time * 38.0) * cos(_flicker_time * 23.0)
		var min_factor: float = lerpf(0.74, 0.35, urgency)
		var factor: float = lerpf(min_factor, 1.05, wave)
		_light.energy = light_energy * factor
		if is_instance_valid(_beam_visuals):
			_beam_visuals.modulate.a = clampf(factor, 0.35, 1.0)
	else:
		_flicker_time = 0.0
		_light.energy = light_energy
		if is_instance_valid(_beam_visuals):
			_beam_visuals.modulate.a = 1.0


func _update_beam_pulse(delta: float) -> void:
	_pulse_time += delta
	if is_instance_valid(_tip_star):
		var s: float = 1.0 + 0.16 * sin(_pulse_time * 14.0)
		_tip_star.scale = Vector2(s, s)


func get_battery_ratio() -> float:
	return clampf(battery / maxf(_battery_max, 0.001), 0.0, 1.0)


func is_overheated() -> bool:
	return _overheated


func get_drain_multiplier() -> float:
	return GameState.get_lantern_drain_multiplier()


func reset_battery() -> void:
	_battery_max = GameState.get_lantern_battery_max()
	battery = _battery_max
	_overheated = false
	_recharge_delay_timer = 0.0
	_flicker_time = 0.0
	if is_instance_valid(_light):
		_light.energy = light_energy
	battery_changed.emit(battery, _battery_max, _overheated)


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


func _setup_moonlight_visuals() -> void:
	if is_instance_valid(_beam_visuals):
		return

	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	add_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED

	_beam_visuals = Node2D.new()
	_beam_visuals.name = "MoonlightBeamVisuals"
	_beam_visuals.z_index = 2
	_beam_visuals.visible = enabled
	add_child(_beam_visuals)

	var vol_tex: Texture2D = _get_volumetric_cone_texture()

	_outer_cone = Sprite2D.new()
	_outer_cone.name = "OuterMoonlightCone"
	_outer_cone.texture = vol_tex
	_outer_cone.centered = false
	_outer_cone.offset = Vector2(0.0, -64.0)
	_outer_cone.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_outer_cone.modulate = Color(0.84, 0.93, 1.0, 0.42)
	_outer_cone.material = add_mat
	_beam_visuals.add_child(_outer_cone)

	_inner_cone = Sprite2D.new()
	_inner_cone.name = "InnerMoonlightCore"
	_inner_cone.texture = vol_tex
	_inner_cone.centered = false
	_inner_cone.offset = Vector2(0.0, -64.0)
	_inner_cone.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_inner_cone.modulate = Color(1.0, 1.0, 1.0, 0.62)
	_inner_cone.material = add_mat
	_beam_visuals.add_child(_inner_cone)

	_tip_halo = Sprite2D.new()
	_tip_halo.name = "SwordTipHalo"
	_tip_halo.position = Vector2.ZERO
	_tip_halo.texture = _get_tip_halo_texture()
	_tip_halo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_tip_halo.modulate = Color(0.92, 0.97, 1.0, 0.75)
	_tip_halo.material = add_mat
	_beam_visuals.add_child(_tip_halo)

	_tip_star = Sprite2D.new()
	_tip_star.name = "SwordTipStar"
	_tip_star.position = Vector2.ZERO
	_tip_star.texture = _get_tip_star_texture()
	_tip_star.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tip_star.material = add_mat
	_beam_visuals.add_child(_tip_star)

	_beam_particles = CPUParticles2D.new()
	_beam_particles.name = "MoonlightParticles"
	_beam_particles.position = Vector2.ZERO
	_beam_particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_beam_particles.material = add_mat
	_beam_particles.local_coords = true
	_beam_particles.amount = 42
	_beam_particles.lifetime = clampf(beam_length / 220.0, 0.45, 1.4)
	_beam_particles.direction = Vector2(1.0, 0.0)
	_beam_particles.spread = 15.0
	_beam_particles.gravity = Vector2.ZERO
	_beam_particles.initial_velocity_min = 120.0
	_beam_particles.initial_velocity_max = 280.0
	_beam_particles.scale_amount_min = 1.5
	_beam_particles.scale_amount_max = 2.8
	_beam_particles.emitting = enabled
	_beam_particles.visible = enabled

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.95),
		Color(0.88, 0.95, 1.0, 0.72),
		Color(0.86, 0.93, 1.0, 0.0),
	])
	_beam_particles.color_ramp = grad
	_beam_visuals.add_child(_beam_particles)


func _get_volumetric_cone_texture() -> Texture2D:
	if _volumetric_cone_texture != null:
		return _volumetric_cone_texture
	var w: int = 256
	var h: int = 128
	var cy: float = float(h) * 0.5
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var dy: float = float(y) - cy
		for x in range(w):
			var u: float = float(x) / float(w - 1)
			# Cone half-width expands smoothly from 3.5px at sword tip to 60px at far end
			var half_w: float = lerpf(3.5, cy - 3.0, pow(u, 0.88))
			var v_norm: float = absf(dy) / maxf(half_w, 0.001)
			if v_norm >= 1.0:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
				continue
			# Smooth Gaussian angular falloff (zero hard triangle edges!)
			var ang_falloff: float = exp(-3.4 * v_norm * v_norm) * smoothstep(1.0, 0.72, v_norm)
			# Smooth radial fade-in at tip and quadratic dissolve to 0.0 well before right border
			var dist_fade: float = smoothstep(0.0, 0.04, u) * pow(clampf(1.0 - u, 0.0, 1.0), 1.85)
			var alpha: float = clampf(ang_falloff * dist_fade, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	_volumetric_cone_texture = ImageTexture.create_from_image(img)
	return _volumetric_cone_texture


func _get_tip_halo_texture() -> Texture2D:
	if _tip_halo_texture != null:
		return _tip_halo_texture
	var sz: int = 48
	var c: float = float(sz) * 0.5
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var d: float = Vector2(float(x) - c, float(y) - c).length() / c
			var a: float = exp(-4.8 * d * d) * smoothstep(1.0, 0.75, d)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(a, 0.0, 1.0)))
	_tip_halo_texture = ImageTexture.create_from_image(img)
	return _tip_halo_texture


func _get_tip_star_texture() -> Texture2D:
	if _tip_star_texture != null:
		return _tip_star_texture
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var white := Color(1.0, 1.0, 1.0, 1.0)
	var silver := Color(0.863, 0.933, 1.0, 0.85)
	# Crisp 2px pixel-art 4-point star centered at (5..6, 5..6)
	for x in range(12):
		var dist: int = mini(absi(x - 5), absi(x - 6))
		var col: Color = white if dist <= 2 else silver
		img.set_pixel(x, 5, col)
		img.set_pixel(x, 6, col)
	for y in range(12):
		var dist: int = mini(absi(y - 5), absi(y - 6))
		var col: Color = white if dist <= 2 else silver
		img.set_pixel(5, y, col)
		img.set_pixel(6, y, col)
	# Bright 4x4 core
	for y in range(4, 8):
		for x in range(4, 8):
			img.set_pixel(x, y, white)
	_tip_star_texture = ImageTexture.create_from_image(img)
	return _tip_star_texture


func _update_enabled() -> void:
	if not is_inside_tree():
		return
	if enabled and _use_fixed_direction:
		global_rotation = _fixed_direction.angle()
	_light.visible = enabled
	if enabled:
		_light.energy = light_energy
	if is_instance_valid(_beam_visuals):
		_beam_visuals.visible = enabled
		if enabled:
			_beam_visuals.modulate.a = 1.0
	if is_instance_valid(_beam_particles):
		_beam_particles.emitting = enabled
		_beam_particles.visible = enabled
	_beam_area.set_deferred("monitoring", enabled)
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

	if is_instance_valid(_outer_cone):
		var outer_scale_x: float = beam_length / 256.0
		var outer_half_y: float = maxf(24.0, beam_length * tan(half_angle) * 1.25)
		_outer_cone.scale = Vector2(outer_scale_x, outer_half_y / 60.0)
	if is_instance_valid(_inner_cone):
		var inner_scale_x: float = (beam_length * 0.92) / 256.0
		var inner_half_y: float = maxf(12.0, beam_length * tan(half_angle * 0.42))
		_inner_cone.scale = Vector2(inner_scale_x, inner_half_y / 60.0)
	if is_instance_valid(_beam_particles):
		_beam_particles.lifetime = clampf(beam_length / 220.0, 0.45, 1.4)

	queue_redraw()


func _update_light_texture_scale() -> void:
	if not is_inside_tree():
		return

	# A textura e CONE_TEX_SIZE x CONE_TEX_SIZE com origem no centro (raio util = metade).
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
	var excluded: Array[RID] = []
	if is_instance_valid(_beam_area):
		excluded.append(_beam_area.get_rid())
	if target is CollisionObject2D:
		excluded.append((target as CollisionObject2D).get_rid())
	var parent_node := get_parent()
	if parent_node is CollisionObject2D:
		excluded.append((parent_node as CollisionObject2D).get_rid())

	for offset: Vector2 in LOS_SAMPLE_OFFSETS:
		var params := PhysicsRayQueryParameters2D.create(global_position, target.global_position + offset)
		params.exclude = excluded
		params.collision_mask = occluder_collision_mask
		var hit := space.intersect_ray(params)
		if hit.is_empty():
			return true

	return false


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


func _unhandled_input(event: InputEvent) -> void:
	var parent_node := get_parent()
	if parent_node != null and (parent_node.is_in_group("player") or parent_node.has_method("_start_sword_light_draw")):
		return
	if event.is_action_pressed("Flashlight"):
		if parent_node and (parent_node.get("is_dead") == true or parent_node.get("is_praying") == true):
			return
		if not enabled and _overheated:
			AudioManager.play_sfx("overheat", -7.0, 0.06)
			return
		enabled = not enabled
		AudioManager.play_sfx("flashlight_toggle", -4.0)
