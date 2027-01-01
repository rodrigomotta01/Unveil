extends Node

## Central visual feedback, camera trauma, safe hitstop, particle bursts,
## floating combat text, cached radial light textures, and fade transitions.
##
## Single-thread-only (Godot main scene tree thread).
## Usage examples:
##   EffectsManager.shake(0.45, 0.25)
##   EffectsManager.hitstop(0.045, 0.08)
##   EffectsManager.flash_screen(Color(1.0, 0.9, 0.7, 0.35), 0.16)
##   EffectsManager.spawn_floating_text(global_position, "-2", Color.GOLD)
##   EffectsManager.spawn_burst_particles(global_position, Color.CYAN, 14)
##   var tex: Texture2D = EffectsManager.get_radial_light_texture(128)
##   EffectsManager.fade_transition(func() -> void: get_tree().change_scene_to_file(path))

const OVERLAY_LAYER: int = 100
const MAX_SHAKE_OFFSET_X: float = 14.0
const MAX_SHAKE_OFFSET_Y: float = 12.0
const DEFAULT_TRAUMA_DECAY: float = 2.6
const SHAKE_FREQUENCY: float = 42.0
const FONT_PIXEL_PATH: String = "res://assets/fonts/BradleyGratis.ttf"
const VFX_SHIELD_BREAK_PATH: String = "res://assets/sprites/ui/gothic/vfx_shield_break.png"
const VFX_HEAL_EMBLEM_PATH: String = "res://assets/sprites/ui/gothic/vfx_heal_emblem.png"

var _overlay_layer: CanvasLayer = null
var _fade_rect: ColorRect = null
var _flash_rect: ColorRect = null
var _flash_tween: Tween = null

var _trauma: float = 0.0
var _trauma_decay: float = DEFAULT_TRAUMA_DECAY
var _shake_time: float = 0.0
var _applied_shake_offset: Vector2 = Vector2.ZERO
var _shaken_camera: Camera2D = null

var _hitstop_generation: int = 0
var _hitstop_active: bool = false
var _is_transitioning: bool = false
var _last_scene_instance_id: int = 0

var _radial_light_cache: Dictionary = {}
var _particle_fade_gradient: Gradient = null
var _floating_text_font: Font = null
var _shield_break_texture: Texture2D = null
var _heal_emblem_texture: Texture2D = null
var _slash_arc_texture: Texture2D = null
var _shockwave_ring_texture: Texture2D = null
var _parry_star_texture: Texture2D = null
var _additive_material: CanvasItemMaterial = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_overlay()
	_setup_shared_resources()
	_connect_accessibility()


func _exit_tree() -> void:
	cancel_hitstop()
	reset_shake()
	_radial_light_cache.clear()
	_particle_fade_gradient = null
	_floating_text_font = null
	_shield_break_texture = null
	_heal_emblem_texture = null
	_slash_arc_texture = null
	_shockwave_ring_texture = null
	_parry_star_texture = null
	_additive_material = null
	_safe_clear_static_cache("res://scripts/core/contact_shadow.gd", "clear_cache")
	_safe_clear_static_cache("res://scripts/core/pixel_normal_helper.gd", "clear_caches")
	_safe_clear_static_cache("res://scripts/player/flashlight_dummy.gd", "clear_caches")
	_safe_clear_static_cache("res://scripts/ui/theme_factory.gd", "clear_caches")
	_safe_clear_static_cache("res://scripts/world/level_decorator.gd", "clear_caches")
	_safe_clear_static_cache("res://scripts/world/fase2_decor.gd", "clear_caches")
	_safe_clear_static_cache("res://scripts/world/fase3_decor.gd", "clear_caches")


func _process(delta: float) -> void:
	_check_scene_change_safety()
	_update_camera_shake(delta)


## Adds trauma to the active Camera2D using squared trauma (GDC "Juicing Your Cameras With Math").
## Respects GameState.screen_shake_enabled and preserves any base camera offset (such as look-ahead).
func shake(intensity: float, duration: float = 0.22) -> void:
	if not GameState.screen_shake_enabled:
		return
	var clamped_intensity: float = maxf(intensity, 0.0)
	if clamped_intensity <= 0.0001:
		return

	_trauma = clampf(_trauma + clamped_intensity, 0.0, 1.0)
	var safe_duration: float = maxf(duration, 0.05)
	_trauma_decay = clampf(_trauma / safe_duration, 0.5, 10.0)


## Convenience alias for shake() used by combat and boss encounter controllers.
func shake_camera(intensity: float, duration: float = 0.22) -> void:
	shake(intensity, duration)


## Immediately clears camera trauma and restores the active camera's base offset.
func reset_shake() -> void:
	_restore_camera_offset()
	_trauma = 0.0
	_trauma_decay = DEFAULT_TRAUMA_DECAY


## Temporarily slows Engine.time_scale using a generation counter so overlapping hits
## or scene changes can never leave time_scale stuck below 1.0.
func hitstop(duration: float = 0.045, time_scale: float = 0.08) -> void:
	if duration <= 0.0:
		return
	var tree: SceneTree = get_tree()
	if tree == null or tree.paused:
		return

	_hitstop_generation += 1
	var my_generation: int = _hitstop_generation
	_hitstop_active = true
	Engine.time_scale = clampf(time_scale, 0.01, 1.0)

	await tree.create_timer(duration, true, false, true).timeout
	if not is_instance_valid(self):
		Engine.time_scale = 1.0
		return
	if my_generation == _hitstop_generation:
		_hitstop_active = false
		Engine.time_scale = 1.0


## Immediately cancels any active hitstop and restores normal time scale.
func cancel_hitstop() -> void:
	_hitstop_generation += 1
	_hitstop_active = false
	Engine.time_scale = 1.0


## Flashes the screen with a tinted ColorRect overlay.
## Respects GameState.reduced_flashes (suppresses bright white flashes or cuts alpha by 75%).
func flash_screen(color: Color, duration: float = 0.18) -> void:
	if not is_instance_valid(_flash_rect) or duration <= 0.0:
		return

	var effective_color: Color = color
	if GameState.reduced_flashes:
		var luminance: float = color.r * 0.299 + color.g * 0.587 + color.b * 0.114
		if luminance > 0.78 and color.a >= 0.35:
			return
		effective_color.a *= 0.25

	if effective_color.a <= 0.005:
		return

	if _flash_tween != null and _flash_tween.is_running():
		_flash_tween.kill()

	_flash_rect.color = effective_color
	_flash_rect.visible = true

	_flash_tween = create_tween()
	_flash_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_flash_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, duration)
	_flash_tween.tween_callback(func() -> void:
		if is_instance_valid(_flash_rect):
			_flash_rect.visible = false
	)


## Spawns stylized floating combat/reward text that rises with cubic ease-out and fades away.
func spawn_floating_text(world_pos: Vector2, text: String, color: Color = Color.WHITE, scale_mult: float = 1.0) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if not is_instance_valid(parent_node):
		return

	var safe_scale: float = clampf(scale_mult, 0.5, 2.5)
	var holder := Node2D.new()
	holder.name = "FloatingText"
	holder.global_position = world_pos + Vector2(randf_range(-8.0, 8.0), -6.0)
	holder.z_index = 120
	holder.scale = Vector2.ONE * safe_scale

	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _floating_text_font != null:
		label.add_theme_font_override("font", _floating_text_font)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.04, 0.96))
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.02, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 2)
	label.size = Vector2(220.0, 28.0)
	label.position = Vector2(-110.0, -14.0)

	holder.add_child(label)
	parent_node.add_child(holder)

	var rise_distance: float = 34.0 * safe_scale
	var tw: Tween = holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "global_position:y", holder.global_position.y - rise_distance, 0.72) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector2.ONE * safe_scale, 0.18) \
		.from(Vector2.ONE * (safe_scale * 1.24)) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 0.0, 0.34).set_delay(0.38) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(holder.queue_free)


## Spawns a one-shot CPUParticles2D burst that cleans itself up automatically.
func spawn_burst_particles(
	world_pos: Vector2,
	color: Color,
	count: int = 12,
	speed: float = 130.0,
	gravity: float = 280.0,
	size: float = 3.0,
	direction: Vector2 = Vector2.ZERO,
	spread: float = 180.0
) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if not is_instance_valid(parent_node):
		return

	var particles := CPUParticles2D.new()
	particles.name = "BurstParticles"
	particles.global_position = world_pos
	particles.z_index = 95
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.amount = maxi(1, count)
	particles.lifetime = 0.42
	particles.direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	particles.spread = clampf(spread, 0.0, 180.0)
	particles.gravity = Vector2(0.0, gravity)
	particles.initial_velocity_min = speed * 0.45
	particles.initial_velocity_max = speed
	particles.scale_amount_min = maxf(0.8, size * 0.65)
	particles.scale_amount_max = maxf(1.2, size * 1.25)
	particles.color = color
	particles.color_ramp = _particle_fade_gradient

	parent_node.add_child(particles)
	particles.emitting = true

	particles.finished.connect(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free()
	, CONNECT_ONE_SHOT)

	var safety_tween: Tween = particles.create_tween()
	safety_tween.tween_interval(particles.lifetime + 0.35)
	safety_tween.tween_callback(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free()
	)


## Spawns a crisp additive pixel-art crescent sword slash arc that flashes and fades in 0.14s.
func spawn_sword_slash_arc(world_pos: Vector2, facing_dir: float, empowered: bool = false) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if not is_instance_valid(parent_node):
		return

	var dir_sign: float = -1.0 if facing_dir < 0.0 else 1.0
	var sprite := Sprite2D.new()
	sprite.name = "SwordSlashArc"
	sprite.texture = _get_slash_arc_texture()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.material = _get_additive_material()
	sprite.flip_h = dir_sign < 0.0
	sprite.global_position = world_pos
	sprite.z_index = 115
	sprite.scale = Vector2(0.95, 0.95) if empowered else Vector2(0.78, 0.78)
	sprite.modulate = Color(1.6, 1.38, 0.78, 1.0) if empowered else Color(1.25, 1.32, 1.45, 0.96)
	parent_node.add_child(sprite)

	var end_scale: Vector2 = Vector2(1.58, 1.42) if empowered else Vector2(1.28, 1.16)
	var tw: Tween = sprite.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sprite, "scale", end_scale, 0.16 if empowered else 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "global_position:x", world_pos.x + dir_sign * (16.0 if empowered else 10.0), 0.14) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "modulate:a", 0.0, 0.11).set_delay(0.05 if empowered else 0.04) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(sprite.queue_free)

	if empowered:
		spawn_burst_particles(world_pos, Color(1.0, 0.88, 0.48, 1.0), 10, 185.0, 110.0, 2.8, Vector2(dir_sign, -0.15), 55.0)


## Spawns a pure pixel-art ember burst + heat shockwave ring on lantern overheat (zero floating text).
func spawn_overheat_vfx(world_pos: Vector2) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if not is_instance_valid(parent_node):
		return

	spawn_shockwave_ring(world_pos, Color(1.0, 0.42, 0.24, 0.88), 92.0, 0.26)
	_spawn_pixel_shards(parent_node, world_pos, Color(1.0, 0.48, 0.24, 0.96), 10, 130.0, 190.0, 2.6)
	_spawn_pixel_shards(parent_node, world_pos, Color(1.0, 0.82, 0.44, 0.92), 6, 95.0, 120.0, 2.0)
	spawn_burst_particles(world_pos, Color(0.55, 0.48, 0.52, 0.72), 8, 65.0, -75.0, 2.8)


## Spawns an expanding additive pixel-art shockwave ring for Boss Phase II & arena seals.
func spawn_shockwave_ring(
	world_pos: Vector2,
	color: Color = Color(0.95, 0.25, 0.35, 0.85),
	max_radius: float = 230.0,
	duration: float = 0.38
) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if not is_instance_valid(parent_node):
		return

	var target_scale: float = clampf(max_radius / 64.0, 1.2, 8.0)
	var safe_duration: float = maxf(duration, 0.12)
	var sprite := Sprite2D.new()
	sprite.name = "ShockwaveRing"
	sprite.texture = _get_shockwave_ring_texture()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.material = _get_additive_material()
	sprite.global_position = world_pos
	sprite.z_index = 118
	sprite.scale = Vector2(0.35, 0.35)
	sprite.modulate = color
	parent_node.add_child(sprite)

	var tw: Tween = sprite.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sprite, "scale", Vector2(target_scale, target_scale), safe_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "modulate:a", 0.0, safe_duration * 0.78).set_delay(safe_duration * 0.22) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(sprite.queue_free)


## Spawns a pure-pixel gothic heal emblem (zero text) that rises 28px and fades over 0.65s.
func spawn_heal_emblem_vfx(world_pos: Vector2) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if not is_instance_valid(parent_node):
		return

	if _heal_emblem_texture == null and ResourceLoader.exists(VFX_HEAL_EMBLEM_PATH):
		_heal_emblem_texture = load(VFX_HEAL_EMBLEM_PATH) as Texture2D
	if _heal_emblem_texture == null:
		return

	var sprite := Sprite2D.new()
	sprite.name = "HealEmblemVFX"
	sprite.texture = _heal_emblem_texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.global_position = world_pos
	sprite.z_index = 122
	sprite.scale = Vector2(0.85, 0.85)
	sprite.modulate = Color(1.15, 1.15, 1.15, 1.0)
	parent_node.add_child(sprite)

	var tw: Tween = sprite.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sprite, "global_position:y", world_pos.y - 28.0, 0.65) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "scale", Vector2(1.15, 1.15), 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "modulate:a", 0.0, 0.28).set_delay(0.37) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(sprite.queue_free)


## Spawns a crisp pure-white lunar shockwave + star burst for katana parry / deflection.
func spawn_parry_flash_vfx(world_pos: Vector2) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if not is_instance_valid(parent_node):
		return

	# Crisp expanding pure-white lunar shockwave ring
	spawn_shockwave_ring(world_pos, Color(1.0, 1.0, 1.0, 0.96), 118.0, 0.22)

	# Sharp 8-point lunar star flash
	var star := Sprite2D.new()
	star.name = "ParryStarVFX"
	star.texture = _get_parry_star_texture()
	star.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	star.material = _get_additive_material()
	star.global_position = world_pos
	star.z_index = 124
	star.scale = Vector2(0.45, 0.45)
	star.modulate = Color(1.5, 1.55, 1.65, 1.0)
	parent_node.add_child(star)

	var tw: Tween = star.create_tween()
	tw.set_parallel(true)
	tw.tween_property(star, "scale", Vector2(1.45, 1.45), 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(star, "rotation", deg_to_rad(28.0), 0.22) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(star, "modulate:a", 0.0, 0.14).set_delay(0.08) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(star.queue_free)

	# Crisp white/silver steel sparks
	spawn_burst_particles(world_pos, Color(0.96, 0.98, 1.0, 1.0), 12, 195.0, 140.0, 2.6)
	spawn_burst_particles(world_pos, Color(0.75, 0.90, 1.0, 0.95), 8, 145.0, 90.0, 2.2)


## Spawns pixel-art shield-break / shield-hit VFX using vfx_shield_break.png (4 frames, 48x48 each)
## plus crisp square pixel shards in ice-blue (#C8E4FF) and pale gold (#E8C468).
func spawn_shield_break_vfx(world_pos: Vector2, is_break: bool = true) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var parent_node: Node = tree.current_scene
	if not is_instance_valid(parent_node):
		return

	if _shield_break_texture == null and ResourceLoader.exists(VFX_SHIELD_BREAK_PATH):
		_shield_break_texture = load(VFX_SHIELD_BREAK_PATH) as Texture2D

	if _shield_break_texture != null:
		var sprite := Sprite2D.new()
		sprite.name = "ShieldBreakVFX"
		sprite.texture = _shield_break_texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.hframes = 4
		sprite.vframes = 1
		sprite.frame = 0
		sprite.global_position = world_pos
		sprite.z_index = 120
		parent_node.add_child(sprite)

		if is_break:
			sprite.scale = Vector2(1.1, 1.1)
			var tw: Tween = sprite.create_tween()
			tw.set_parallel(true)
			tw.tween_property(sprite, "global_position:y", world_pos.y - 22.0, 0.42) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(sprite, "scale", Vector2(1.35, 1.35), 0.14) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(sprite, "modulate:a", 0.0, 0.18).set_delay(0.24) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

			var frame_tw: Tween = sprite.create_tween()
			frame_tw.tween_interval(0.105)
			frame_tw.tween_callback(func() -> void:
				if is_instance_valid(sprite):
					sprite.frame = 1
			)
			frame_tw.tween_interval(0.105)
			frame_tw.tween_callback(func() -> void:
				if is_instance_valid(sprite):
					sprite.frame = 2
			)
			frame_tw.tween_interval(0.105)
			frame_tw.tween_callback(func() -> void:
				if is_instance_valid(sprite):
					sprite.frame = 3
			)
			frame_tw.tween_interval(0.105)
			frame_tw.tween_callback(sprite.queue_free)
		else:
			sprite.scale = Vector2(0.85, 0.85)
			sprite.modulate = Color(1.25, 1.3, 1.4, 0.95)
			var tw: Tween = sprite.create_tween()
			tw.set_parallel(true)
			tw.tween_property(sprite, "global_position:y", world_pos.y - 10.0, 0.22) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(sprite, "scale", Vector2(1.05, 1.05), 0.10) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(sprite, "modulate:a", 0.0, 0.12).set_delay(0.10) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.chain().tween_callback(sprite.queue_free)

	# Crisp square pixel shards (#C8E4FF ice-blue & #E8C468 pale gold)
	var ice_count: int = 10 if is_break else 5
	var gold_count: int = 8 if is_break else 3
	var shard_speed: float = 155.0 if is_break else 105.0
	var shard_size: float = 3.0 if is_break else 2.2
	_spawn_pixel_shards(parent_node, world_pos, Color("#C8E4FF"), ice_count, shard_speed, 260.0, shard_size)
	_spawn_pixel_shards(parent_node, world_pos, Color("#E8C468"), gold_count, shard_speed * 0.85, 290.0, shard_size * 0.9)


func _spawn_pixel_shards(
	parent_node: Node,
	world_pos: Vector2,
	color: Color,
	count: int,
	speed: float,
	gravity: float,
	size: float
) -> void:
	var shards := CPUParticles2D.new()
	shards.name = "ShieldPixelShards"
	shards.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shards.global_position = world_pos
	shards.z_index = 121
	shards.one_shot = true
	shards.explosiveness = 0.96
	shards.amount = maxi(1, count)
	shards.lifetime = 0.36
	shards.direction = Vector2(0.0, -1.0)
	shards.spread = 180.0
	shards.gravity = Vector2(0.0, gravity)
	shards.initial_velocity_min = speed * 0.45
	shards.initial_velocity_max = speed
	shards.scale_amount_min = maxf(1.5, size * 0.75)
	shards.scale_amount_max = maxf(2.0, size * 1.15)
	shards.color = color
	shards.color_ramp = _particle_fade_gradient

	parent_node.add_child(shards)
	shards.emitting = true

	shards.finished.connect(func() -> void:
		if is_instance_valid(shards):
			shards.queue_free()
	, CONNECT_ONE_SHOT)

	var safety_tween: Tween = shards.create_tween()
	safety_tween.tween_interval(shards.lifetime + 0.3)
	safety_tween.tween_callback(func() -> void:
		if is_instance_valid(shards):
			shards.queue_free()
	)


## Returns a cached smooth radial GradientTexture2D for dynamic PointLight2D nodes.
func get_radial_light_texture(size: int = 128) -> Texture2D:
	var clamped_size: int = clampi(size, 16, 1024)
	if _radial_light_cache.has(clamped_size):
		return _radial_light_cache[clamped_size] as Texture2D

	var grad := Gradient.new()
	grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	grad.offsets = PackedFloat32Array([0.0, 0.4, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.65),
		Color(1.0, 1.0, 1.0, 0.16),
		Color(1.0, 1.0, 1.0, 0.0),
	])

	var tex := GradientTexture2D.new()
	tex.width = clamped_size
	tex.height = clamped_size
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = grad

	_radial_light_cache[clamped_size] = tex
	return tex


## Returns true if a fade_transition is currently executing.
func is_transitioning() -> bool:
	return _is_transitioning


## Fades the screen to black, executes on_midpoint, waits one frame, and fades back in.
## Protected against reentrancy so double-triggered portals or buttons cannot overlap.
func fade_transition(on_midpoint: Callable, duration: float = 0.3) -> void:
	if _is_transitioning:
		return
	if not is_instance_valid(_fade_rect):
		if on_midpoint.is_valid():
			on_midpoint.call()
		return

	_is_transitioning = true
	cancel_hitstop()
	reset_shake()

	var half_duration: float = maxf(duration * 0.5, 0.05)
	_fade_rect.color = Color(0.02, 0.02, 0.04, 0.0)
	_fade_rect.visible = true

	var tw_in: Tween = create_tween()
	tw_in.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_in.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw_in.tween_property(_fade_rect, "color:a", 1.0, half_duration)
	await tw_in.finished

	if not is_instance_valid(self):
		return

	if on_midpoint.is_valid():
		on_midpoint.call()

	var tree: SceneTree = get_tree()
	if tree != null:
		await tree.process_frame
	if not is_instance_valid(self):
		return

	var tw_out: Tween = create_tween()
	tw_out.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_out.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw_out.tween_property(_fade_rect, "color:a", 0.0, half_duration)
	await tw_out.finished

	if is_instance_valid(_fade_rect):
		_fade_rect.visible = false
	_is_transitioning = false


func _setup_overlay() -> void:
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "EffectsOverlay"
	_overlay_layer.layer = OVERLAY_LAYER
	_overlay_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_overlay_layer)

	_flash_rect = ColorRect.new()
	_flash_rect.name = "FlashRect"
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.visible = false
	_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(_flash_rect)

	_fade_rect = ColorRect.new()
	_fade_rect.name = "FadeRect"
	_fade_rect.color = Color(0.02, 0.02, 0.04, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.visible = false
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(_fade_rect)


func _setup_shared_resources() -> void:
	_particle_fade_gradient = Gradient.new()
	_particle_fade_gradient.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	_particle_fade_gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.85),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	if ResourceLoader.exists(FONT_PIXEL_PATH):
		_floating_text_font = load(FONT_PIXEL_PATH) as Font
	if ResourceLoader.exists(VFX_SHIELD_BREAK_PATH):
		_shield_break_texture = load(VFX_SHIELD_BREAK_PATH) as Texture2D
	if ResourceLoader.exists(VFX_HEAL_EMBLEM_PATH):
		_heal_emblem_texture = load(VFX_HEAL_EMBLEM_PATH) as Texture2D


func _connect_accessibility() -> void:
	if GameState.has_signal("accessibility_changed"):
		GameState.accessibility_changed.connect(_on_accessibility_changed)


func _on_accessibility_changed() -> void:
	if not GameState.screen_shake_enabled:
		reset_shake()


func _check_scene_change_safety() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var current: Node = tree.current_scene
	var current_id: int = current.get_instance_id() if is_instance_valid(current) else 0
	if current_id != _last_scene_instance_id:
		_last_scene_instance_id = current_id
		if _hitstop_active:
			cancel_hitstop()
		if _trauma > 0.0 or _applied_shake_offset != Vector2.ZERO:
			reset_shake()


func _update_camera_shake(delta: float) -> void:
	if _trauma <= 0.0 and _applied_shake_offset == Vector2.ZERO:
		return

	_restore_camera_offset()

	if _trauma <= 0.0 or not GameState.screen_shake_enabled:
		_trauma = 0.0
		return

	var viewport: Viewport = get_viewport()
	if viewport == null:
		return
	var cam: Camera2D = viewport.get_camera_2d()
	if not is_instance_valid(cam):
		_trauma = 0.0
		return

	# Use unscaled delta so camera shake stays responsive during hitstop.
	var unscaled_delta: float = minf(delta / maxf(Engine.time_scale, 0.01), 0.05)
	_shake_time += unscaled_delta * SHAKE_FREQUENCY

	var shake_power: float = _trauma * _trauma
	var noise_x: float = sin(_shake_time * 1.13 + 0.7) * 0.65 + cos(_shake_time * 2.71 + 1.9) * 0.35
	var noise_y: float = cos(_shake_time * 1.47 + 2.3) * 0.65 + sin(_shake_time * 3.17 + 0.4) * 0.35

	var offset_delta := Vector2(
		noise_x * MAX_SHAKE_OFFSET_X * shake_power,
		noise_y * MAX_SHAKE_OFFSET_Y * shake_power
	)

	cam.offset += offset_delta
	_applied_shake_offset = offset_delta
	_shaken_camera = cam

	_trauma = maxf(0.0, _trauma - _trauma_decay * unscaled_delta)


func _restore_camera_offset() -> void:
	if is_instance_valid(_shaken_camera) and _applied_shake_offset != Vector2.ZERO:
		_shaken_camera.offset -= _applied_shake_offset
	_applied_shake_offset = Vector2.ZERO
	_shaken_camera = null


func _get_additive_material() -> CanvasItemMaterial:
	if _additive_material == null:
		_additive_material = CanvasItemMaterial.new()
		_additive_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _additive_material


func _get_slash_arc_texture() -> Texture2D:
	if _slash_arc_texture != null:
		return _slash_arc_texture

	const TEX_W: int = 44
	const TEX_H: int = 44
	var img := Image.create(TEX_W, TEX_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	# Crisp right-facing pixel-art crescent blade arc.
	var outer_center := Vector2(15.0, 22.0)
	var inner_center := Vector2(10.5, 22.0)
	var outer_radius: float = 20.5
	var inner_radius: float = 17.0

	for y: int in range(TEX_H):
		for x: int in range(TEX_W):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)
			var rel: Vector2 = p - outer_center
			if rel.x < -3.0:
				continue
			var d_outer: float = p.distance_to(outer_center)
			var d_inner: float = p.distance_to(inner_center)
			if d_outer <= outer_radius and d_inner >= inner_radius:
				var angle: float = absf(atan2(rel.y, maxf(rel.x, 0.001)))
				var tip_fade: float = clampf(1.0 - maxf(0.0, angle - 0.85) / 0.55, 0.0, 1.0)
				if tip_fade <= 0.05:
					continue
				var edge_t: float = clampf((outer_radius - d_outer) / 4.2, 0.0, 1.0)
				var pixel_color: Color
				if edge_t < 0.42:
					pixel_color = Color(0.96, 0.99, 1.0, tip_fade)
				elif edge_t < 0.78:
					pixel_color = Color(0.74, 0.90, 1.0, tip_fade * 0.85)
				else:
					pixel_color = Color(0.45, 0.72, 0.96, tip_fade * 0.45)
				img.set_pixel(x, y, pixel_color)

	_slash_arc_texture = ImageTexture.create_from_image(img)
	return _slash_arc_texture


func _get_shockwave_ring_texture() -> Texture2D:
	if _shockwave_ring_texture != null:
		return _shockwave_ring_texture

	const TEX_SIZE: int = 64
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var center := Vector2(float(TEX_SIZE) * 0.5, float(TEX_SIZE) * 0.5)
	var ring_radius: float = 26.0

	for y: int in range(TEX_SIZE):
		for x: int in range(TEX_SIZE):
			var d: float = Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(center)
			var delta: float = absf(d - ring_radius)
			if delta <= 1.0:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0))
			elif delta <= 2.2:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.62))
			elif delta <= 3.4:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.24))

	_shockwave_ring_texture = ImageTexture.create_from_image(img)
	return _shockwave_ring_texture


func _get_parry_star_texture() -> Texture2D:
	if _parry_star_texture != null:
		return _parry_star_texture

	const TEX_SIZE: int = 48
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var center := Vector2(float(TEX_SIZE) * 0.5, float(TEX_SIZE) * 0.5)
	for y: int in range(TEX_SIZE):
		for x: int in range(TEX_SIZE):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5) - center
			var ax: float = absf(p.x)
			var ay: float = absf(p.y)
			var d: float = p.length()

			# Core pure-white lunar diamond
			var core: float = clampf(1.0 - d / 5.5, 0.0, 1.0)
			# Primary horizontal & vertical sharp rays
			var cross_ray: float = maxf(
				clampf(1.0 - ay / 2.2, 0.0, 1.0) * clampf(1.0 - ax / 22.0, 0.0, 1.0),
				clampf(1.0 - ax / 2.2, 0.0, 1.0) * clampf(1.0 - ay / 22.0, 0.0, 1.0)
			)
			# Secondary diagonal rays
			var diag_u: float = absf(p.x + p.y) * 0.7071
			var diag_v: float = absf(p.x - p.y) * 0.7071
			var diag_ray: float = maxf(
				clampf(1.0 - diag_u / 1.8, 0.0, 1.0) * clampf(1.0 - diag_v / 14.0, 0.0, 1.0),
				clampf(1.0 - diag_v / 1.8, 0.0, 1.0) * clampf(1.0 - diag_u / 14.0, 0.0, 1.0)
			) * 0.75

			var alpha: float = clampf(maxf(core, maxf(cross_ray, diag_ray)), 0.0, 1.0)
			if alpha > 0.06:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))

	_parry_star_texture = ImageTexture.create_from_image(img)
	return _parry_star_texture


func _safe_clear_static_cache(script_path: String, method_name: String) -> void:
	if not ResourceLoader.has_cached(script_path):
		return
	var script_res: Script = ResourceLoader.load(script_path) as Script
	if script_res == null:
		return
	for method_info: Dictionary in script_res.get_script_method_list():
		if String(method_info.get("name", "")) == method_name:
			script_res.call(method_name)
			return

