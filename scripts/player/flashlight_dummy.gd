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

@export_range(0.5, 10.0, 0.1) var light_energy: float = 3.0:
	set(value):
		light_energy = value
		if is_instance_valid(_light) and not _is_low_battery_flickering():
			_light.energy = light_energy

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
var _prev_overlapping: Dictionary = {}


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
		_light.energy = light_energy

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


func _process(delta: float) -> void:
	_update_battery(delta)

	if not enabled:
		return

	_aim_to_mouse()
	_emit_overlap_signals()
	_update_low_battery_flicker(delta)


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
	EffectsManager.spawn_floating_text(
		global_position + Vector2(0.0, -34.0),
		"SOBREAQUECEU!",
		Color(1.0, 0.5, 0.3),
		0.95
	)
	EffectsManager.spawn_burst_particles(
		global_position,
		Color(1.0, 0.55, 0.28),
		9,
		95.0,
		70.0,
		2.5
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
		_light.energy = light_energy * lerpf(min_factor, 1.05, wave)
	else:
		_flicker_time = 0.0
		_light.energy = light_energy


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


func _update_enabled() -> void:
	if not is_inside_tree():
		return
	_light.visible = enabled
	if enabled:
		_light.energy = light_energy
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
	if event.is_action_pressed("Flashlight"):
		var parent_node := get_parent()
		if parent_node and (parent_node.get("is_dead") == true or parent_node.get("is_praying") == true):
			return
		if not enabled and _overheated:
			AudioManager.play_sfx("overheat", -7.0, 0.06)
			return
		enabled = not enabled
		AudioManager.play_sfx("flashlight_toggle", -4.0)
