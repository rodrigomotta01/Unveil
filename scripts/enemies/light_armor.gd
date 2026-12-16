extends Node
class_name LightArmor

signal armor_broken
signal lit_changed(is_lit: bool)
signal armor_changed(current: float, max_val: float)

@export_range(0.1, 999.0, 0.1) var max_armor: float = 3.0
@export_range(0.0, 999.0, 0.1) var drain_per_second: float = 1.0

@export var break_flash: bool = true
@export_range(0.01, 2.0, 0.01) var break_flash_duration: float = 0.18

@export var add_break_light: bool = true
@export_range(0.0, 20.0, 0.1) var break_light_energy: float = 6.0
@export_range(0.01, 3.0, 0.01) var break_light_duration: float = 0.22

@export var show_visual_bar: bool = true
@export var bar_offset: Vector2 = Vector2(0, -34)
@export var bar_width: float = 36.0
@export var enable_light_tremor: bool = true
@export var enable_drain_particles: bool = true

@export var player_group: StringName = &"player"
@export var flashlight_node_name: StringName = &"FlashlightDummy"

@export_group("Debug")
@export var debug_log: bool = false
@export_range(0.05, 10.0, 0.05) var debug_log_interval: float = 0.5

var shield_broken_effect: AnimatedSprite2D = null

var armor: float = 0.0
var is_broken: bool = false

var _is_lit: bool = false
var _flashlight: Node = null
var _target: CanvasItem = null
var _sprite_node: AnimatedSprite2D = null
var _sprite_base_pos: Vector2 = Vector2.ZERO
var _original_modulate: Color = Color.WHITE
var _debug_accum: float = 0.0
var _pulse_time: float = 0.0
var _drain_sfx_timer: float = 0.0
var _visual_bar: _LightArmorBar = null
var _drain_particles: CPUParticles2D = null
var _break_flash_tween: Tween = null


class _LightArmorBar extends Node2D:
	var ratio: float = 1.0
	var width: float = 36.0
	var height: float = 5.0
	var is_draining: bool = false
	var pulse: float = 0.0

	func _draw() -> void:
		var shake := Vector2.ZERO
		if is_draining and ratio < 0.35:
			shake = Vector2(sin(pulse * 45.0) * 1.4, cos(pulse * 37.0) * 0.8)
		var half_w := width * 0.5
		var bg_rect := Rect2(-half_w - 1.0 + shake.x, -height * 0.5 - 1.0 + shake.y, width + 2.0, height + 2.0)
		draw_rect(bg_rect, Color(0.05, 0.06, 0.12, 0.88), true)
		var fill_w := width * clampf(ratio, 0.0, 1.0)
		if fill_w > 0.0:
			var glow := 0.5 + 0.5 * sin(pulse * 14.0)
			var drain_col := Color(0.55 + 0.35 * glow, 0.92 + 0.08 * glow, 1.0, 0.98)
			var idle_col := Color(0.88, 0.82, 0.48, 0.9)
			draw_rect(Rect2(-half_w + shake.x, -height * 0.5 + shake.y, fill_w, height), drain_col if is_draining else idle_col, true)
		var border_col := Color(0.75, 0.96, 1.0, 0.95) if is_draining else Color(0.7, 0.85, 0.95, 0.55)
		draw_rect(bg_rect, border_col, false, 1.0)


func _ready() -> void:
	armor = max_armor
	_target = _resolve_target()
	if _target:
		_target.add_to_group("light_target")
		_original_modulate = _target.modulate
		shield_broken_effect = _target.get_node_or_null("ShieldBrokenEffect") as AnimatedSprite2D
		_sprite_node = _target.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
		if is_instance_valid(_sprite_node):
			_sprite_base_pos = _sprite_node.position
		if show_visual_bar:
			_setup_visual_bar()
		if enable_drain_particles:
			_setup_drain_particles()
	_connect_to_flashlight()
	set_process(true)
	armor_changed.emit(armor, max_armor)


func _setup_visual_bar() -> void:
	if _target == null:
		return
	_visual_bar = _LightArmorBar.new()
	_visual_bar.name = "LightArmorBar"
	_visual_bar.width = bar_width
	_visual_bar.position = bar_offset
	_visual_bar.z_index = 20
	_visual_bar.visible = false
	_target.add_child(_visual_bar)


func _setup_drain_particles() -> void:
	if _target == null:
		return
	_drain_particles = CPUParticles2D.new()
	_drain_particles.name = "LightDrainParticles"
	_drain_particles.emitting = false
	_drain_particles.amount = 18
	_drain_particles.lifetime = 0.45
	_drain_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_drain_particles.emission_sphere_radius = 18.0
	_drain_particles.direction = Vector2(0, -1)
	_drain_particles.spread = 110.0
	_drain_particles.gravity = Vector2(0, -90)
	_drain_particles.initial_velocity_min = 24.0
	_drain_particles.initial_velocity_max = 68.0
	_drain_particles.scale_amount_min = 2.0
	_drain_particles.scale_amount_max = 4.2
	_drain_particles.color = Color(0.75, 0.96, 1.0, 0.95)
	_drain_particles.z_index = 15
	_target.add_child(_drain_particles)


func _process(delta: float) -> void:
	if is_broken:
		return
	if not _is_lit:
		_debug_accum = 0.0
		_drain_sfx_timer = 0.0
		_reset_sprite_tremor()
		return
	if drain_per_second <= 0.0:
		return

	_pulse_time += delta
	armor = maxf(0.0, armor - (drain_per_second * delta))
	armor_changed.emit(armor, max_armor)
	_update_visual_feedback()
	_apply_light_tremor()

	# Pulso sonoro sutil enquanto a luz queima a armadura de sombra
	_drain_sfx_timer -= delta
	if _drain_sfx_timer <= 0.0:
		_drain_sfx_timer = 0.28
		AudioManager.play_sfx("shield_drain", -8.0, 0.1)

	if debug_log:
		_debug_accum += delta
		if _debug_accum >= debug_log_interval:
			_debug_accum = 0.0
			var target_name: String = String(_target.name) if _target != null else "<no target>"
			print("[LightArmor] target=", target_name, " armor=", snappedf(armor, 0.01), "/", max_armor)

	if armor <= 0.0:
		_break_armor()


func reset_armor() -> void:
	if _break_flash_tween and _break_flash_tween.is_valid():
		_break_flash_tween.kill()
		_break_flash_tween = null
	is_broken = false
	armor = max_armor
	_pulse_time = 0.0
	_drain_sfx_timer = 0.0
	_set_lit(false)
	_reset_sprite_tremor()
	if is_instance_valid(_drain_particles):
		_drain_particles.emitting = false
	if is_instance_valid(_target):
		_target.modulate = _original_modulate
	armor_changed.emit(armor, max_armor)
	_update_visual_feedback()
	if is_instance_valid(_target) and is_instance_valid(_flashlight) and _flashlight.has_method("get_lit_targets"):
		var lit_targets: Array[Node2D] = _flashlight.get_lit_targets()
		if _target in lit_targets:
			_set_lit(true)


func is_intact() -> bool:
	return not is_broken and armor > 0.0


func is_lit() -> bool:
	return _is_lit


func _apply_light_tremor() -> void:
	if not enable_light_tremor or not is_instance_valid(_sprite_node):
		return
	var ratio := armor / maxf(max_armor, 0.001)
	var intensity := lerpf(1.0, 3.6, 1.0 - ratio)
	_sprite_node.position = _sprite_base_pos + Vector2(
		sin(_pulse_time * 52.0) * intensity,
		cos(_pulse_time * 43.0) * intensity * 0.45
	)


func _reset_sprite_tremor() -> void:
	if is_instance_valid(_sprite_node):
		_sprite_node.position = _sprite_base_pos


func _resolve_target() -> CanvasItem:
	var parent := get_parent()
	if parent is CanvasItem:
		return parent as CanvasItem
	return null


func _connect_to_flashlight() -> void:
	await get_tree().process_frame

	var players := get_tree().get_nodes_in_group(player_group)
	if players.is_empty():
		push_warning("LightArmor: nenhum player no grupo '%s'" % player_group)
		return

	var player := players[0] as Node
	var flashlight := player.get_node_or_null(String(flashlight_node_name))
	if flashlight == null:
		push_warning("LightArmor: nó '%s' não encontrado no player" % flashlight_node_name)
		return

	_flashlight = flashlight

	if _flashlight.has_signal("target_entered"):
		_flashlight.target_entered.connect(_on_light_entered)
	if _flashlight.has_signal("target_exited"):
		_flashlight.target_exited.connect(_on_light_exited)
	if _flashlight.has_signal("flashlight_toggled"):
		_flashlight.flashlight_toggled.connect(_on_flashlight_toggled)


func _on_light_entered(body: Node2D) -> void:
	if _target == null or body != _target:
		return
	_set_lit(true)


func _on_light_exited(body: Node2D) -> void:
	if _target == null or body != _target:
		return
	_set_lit(false)


func _on_flashlight_toggled(is_on: bool) -> void:
	if not is_on:
		_set_lit(false)


func _set_lit(value: bool) -> void:
	if _is_lit == value:
		return
	_is_lit = value
	if not _is_lit:
		_reset_sprite_tremor()
	if is_instance_valid(_drain_particles):
		_drain_particles.emitting = _is_lit and is_intact()
	_update_visual_feedback()
	lit_changed.emit(_is_lit)


func _update_visual_feedback() -> void:
	var ratio := armor / maxf(max_armor, 0.001)
	if is_instance_valid(_visual_bar):
		_visual_bar.ratio = ratio
		_visual_bar.is_draining = _is_lit
		_visual_bar.pulse = _pulse_time
		_visual_bar.visible = is_intact() and (_is_lit or armor < max_armor)
		_visual_bar.queue_redraw()

	if is_instance_valid(_target):
		if _is_lit and is_intact():
			# Pulso luminoso progressivo (dourado → ciano brilhante) enquanto o escudo derrete
			var osc := 0.5 + 0.5 * sin(_pulse_time * 18.0)
			var base_glow := lerpf(1.25, 2.05, 1.0 - ratio) + osc * 0.25
			_target.modulate = Color(base_glow * 0.92, base_glow, minf(base_glow * 1.2, 2.4), _original_modulate.a)
		elif not is_broken:
			_target.modulate = _original_modulate


func _break_armor() -> void:
	if is_broken:
		return

	is_broken = true
	_set_lit(false)
	armor = 0.0
	_reset_sprite_tremor()
	armor_changed.emit(0.0, max_armor)

	if is_instance_valid(_visual_bar):
		_visual_bar.visible = false
	if is_instance_valid(_drain_particles):
		_drain_particles.emitting = false
	if is_instance_valid(_target):
		_target.modulate = _original_modulate

	AudioManager.play_sfx("shield_break")
	_spawn_shatter_burst()

	if is_instance_valid(shield_broken_effect):
		shield_broken_effect.play("default")

	if break_flash:
		_play_break_flash()
	if add_break_light:
		_spawn_break_light()

	armor_broken.emit()


func _spawn_shatter_burst() -> void:
	if _target == null:
		return
	var burst := CPUParticles2D.new()
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.amount = 28
	burst.lifetime = 0.45
	burst.spread = 180.0
	burst.gravity = Vector2(0, 140)
	burst.initial_velocity_min = 70.0
	burst.initial_velocity_max = 175.0
	burst.scale_amount_min = 2.5
	burst.scale_amount_max = 5.0
	burst.color = Color(0.68, 0.96, 1.0, 1.0)
	burst.z_index = 20
	_target.add_child(burst)
	burst.emitting = true
	await get_tree().create_timer(0.6).timeout
	if is_instance_valid(burst):
		burst.queue_free()


func _play_break_flash() -> void:
	if _target == null:
		return

	if _break_flash_tween and _break_flash_tween.is_valid():
		_break_flash_tween.kill()
	_break_flash_tween = create_tween()
	_break_flash_tween.set_trans(Tween.TRANS_SINE)
	_break_flash_tween.set_ease(Tween.EASE_OUT)
	_target.modulate = _original_modulate
	_break_flash_tween.tween_property(_target, "modulate", Color(2.2, 2.4, 2.6, 1), break_flash_duration * 0.5)
	_break_flash_tween.tween_property(_target, "modulate", _original_modulate, break_flash_duration * 0.5)


func _spawn_break_light() -> void:
	if _target == null:
		return

	var light := PointLight2D.new()
	light.energy = break_light_energy
	light.color = Color(0.85, 0.97, 1.0, 1)
	light.shadow_enabled = false
	light.texture = null
	light.visible = true
	_target.add_child(light)

	var t := create_tween()
	t.tween_property(light, "energy", 0.0, break_light_duration)
	await t.finished
	if is_instance_valid(light):
		light.queue_free()
