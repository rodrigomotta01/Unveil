extends CharacterBody2D

signal died

@onready var ray: RayCast2D = $RayCast2D
@onready var shadow: Sprite2D = $Shadow
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var gpu_particles_2d: GPUParticles2D = $GPUParticles2D
@onready var point_light_2d: PointLight2D = $GPUParticles2D/PointLight2D
@onready var collision_ataque: CollisionShape2D = $AreaAtaque/CollisionAtaque
@onready var flashlight_dummy: FlashlightDummy = $FlashlightDummy

var hearts_list: Array[Node] = []
var lifebar: AnimatedSprite2D = null

var is_attacking: bool = false
const MAX_HEALTH: int = 3
var health: int = MAX_HEALTH
var is_dead: bool = false
const SPEED: float = 400.0
const JUMP_VELOCITY: float = -400.0
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.12

# --- DASH ---
const DASH_SPEED: float = 720.0
const DASH_DURATION: float = 0.14
const DASH_COOLDOWN: float = 0.65
const DASH_INVULN_GRACE: float = 0.08

# --- HIT / COMBAT ---
const HIT_INVULN_DURATION: float = 0.75
const FLASHLIGHT_TIP_OFFSET := Vector2(36.0, -6.0)
const SHADOW_BASE_SCALE := Vector2(0.75, 0.45)
const SHADOW_MAX_HEIGHT: float = 140.0
const SHADOW_FOOT_OFFSET_Y: float = 50.0

# --- HITSTOP ---
const HITSTOP_TIME_SCALE: float = 0.08
const HITSTOP_DURATION: float = 0.04

# --- KNOCKBACK ---
const KNOCKBACK_H: float = 300.0
const KNOCKBACK_V: float = -400.0
const KNOCKBACK_V_SIDE: float = -200.0
const KNOCKBACK_DURATION: float = 0.22
const KNOCKBACK_FRICTION: float = 800.0

var was_on_floor: bool = true
var is_praying: bool = false
var invencivel: bool = false
var moedas: int = 0

var _knockback_timer: float = 0.0
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_invuln_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_elapsed: float = 0.0
var _dash_afterimages_spawned: int = 0
var _dash_direction: float = 1.0
var _facing_direction: float = 1.0
var _hit_invuln_timer: float = 0.0
var _is_hitstopping: bool = false
var _is_channeling_light: bool = false
var _light_activation_pending: bool = false


func _ready() -> void:
	moedas = GameState.coins
	var hearts_node := get_tree().get_first_node_in_group("hearts")
	if is_instance_valid(hearts_node):
		hearts_list = hearts_node.get_children()
	lifebar = get_tree().get_first_node_in_group("lifebar") as AnimatedSprite2D
	_setup_foot_shadow()
	_set_enemy_pass_through(false)
	_update_flashlight_offset()


func _setup_foot_shadow() -> void:
	if not is_instance_valid(shadow):
		return
	var img := Image.create(64, 24, false, Image.FORMAT_RGBA8)
	for y in range(24):
		for x in range(64):
			var nx: float = (float(x) + 0.5 - 32.0) / 30.0
			var ny: float = (float(y) + 0.5 - 12.0) / 10.0
			var d: float = sqrt(nx * nx + ny * ny)
			if d < 1.0:
				var alpha: float = pow(1.0 - d, 1.8) * 0.85
				img.set_pixel(x, y, Color(0.02, 0.02, 0.06, alpha))
			else:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
	shadow.texture = ImageTexture.create_from_image(img)
	shadow.z_index = -1
	shadow.scale = SHADOW_BASE_SCALE


func _set_enemy_pass_through(enabled: bool) -> void:
	# Bit 4 (layer 8) = Enemies, Bit 5 (layer 16) = Boss / Boss Souls
	set_collision_mask_value(4, not enabled)
	set_collision_mask_value(5, not enabled)


func _physics_process(delta: float) -> void:
	if is_dead:
		if _is_channeling_light:
			_stop_channeling_light(false)
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if _dash_cooldown_timer > 0.0:
		_dash_cooldown_timer = maxf(0.0, _dash_cooldown_timer - delta)

	if _hit_invuln_timer > 0.0:
		_hit_invuln_timer = maxf(0.0, _hit_invuln_timer - delta)
		if _hit_invuln_timer <= 0.0:
			invencivel = false

	# --- CONTROLE DE FRAMES DE COLISÃO EM SEGUNDO PLANO ---
	if is_attacking and animated_sprite_2d.animation == "Attack":
		collision_ataque.disabled = not (animated_sprite_2d.frame in [4, 5, 6, 7])
	elif collision_ataque:
		collision_ataque.disabled = true

	if is_praying:
		if _is_channeling_light:
			_stop_channeling_light(false)
		velocity = Vector2.ZERO
		move_and_slide()
		_update_status_tint()
		return

	# --- COYOTE TIME & JUMP BUFFER ---
	if is_on_floor():
		if not was_on_floor and velocity.y >= 0.0:
			AudioManager.play_sfx("land", -6.0)
		_coyote_timer = COYOTE_TIME
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	if not _is_channeling_light and Input.is_action_just_pressed("ui_accept"):
		_jump_buffer_timer = JUMP_BUFFER_TIME
	else:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)

	# --- DASH ---
	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		_dash_elapsed += delta
		if _dash_afterimages_spawned == 1 and _dash_elapsed >= DASH_DURATION * 0.33:
			_dash_afterimages_spawned = 2
			_spawn_dash_afterimage()
		elif _dash_afterimages_spawned == 2 and _dash_elapsed >= DASH_DURATION * 0.66:
			_dash_afterimages_spawned = 3
			_spawn_dash_afterimage()

		if _dash_timer <= 0.0:
			_dash_invuln_timer = DASH_INVULN_GRACE

		velocity.x = _dash_direction * DASH_SPEED
		velocity.y = 0.0
		move_and_slide()
		_update_animations()
		_handle_platform_collisions()
		_update_status_tint()
		return

	if _dash_invuln_timer > 0.0:
		_dash_invuln_timer = maxf(0.0, _dash_invuln_timer - delta)
		if _dash_invuln_timer <= 0.0:
			_set_enemy_pass_through(false)

	# --- GRAVIDADE ---
	if not is_on_floor():
		velocity += get_gravity() * delta

	# --- TIMERS / KNOCKBACK & MOVIMENTAÇÃO ---
	if _knockback_timer > 0.0:
		_knockback_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, KNOCKBACK_FRICTION * delta)
	elif _is_channeling_light:
		_face_toward_mouse()
		if _light_activation_pending and animated_sprite_2d.animation == "CastLight" and animated_sprite_2d.frame >= 2:
			_light_activation_pending = false
			if is_instance_valid(flashlight_dummy):
				flashlight_dummy.enabled = true

		if Input.is_action_just_pressed("Dash") and _dash_cooldown_timer <= 0.0:
			var dash_input: float = Input.get_axis("Left", "Right")
			_stop_channeling_light(false)
			_start_dash(dash_input)
		else:
			velocity.x = 0.0
	else:
		# Pulo com Coyote Time + Jump Buffering + Drop de plataforma one-way
		if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
			if is_on_floor() and Input.is_action_pressed("Down"):
				position.y += 1
			else:
				velocity.y = JUMP_VELOCITY
				AudioManager.play_sfx("jump", -2.0)

		# Movimentação Horizontal (Livre para andar e virar enquanto ataca!)
		var direction: float = Input.get_axis("Left", "Right")
		if direction != 0.0:
			_set_facing(signf(direction))
			velocity.x = direction * SPEED
		else:
			velocity.x = move_toward(velocity.x, 0.0, SPEED)

		# Ativação de Dash (Shift)
		if Input.is_action_just_pressed("Dash") and _dash_cooldown_timer <= 0.0:
			_start_dash(direction)

	move_and_slide()
	_update_animations()
	_handle_platform_collisions()
	_update_status_tint()


func _set_facing(dir: float) -> void:
	if dir == 0.0:
		return
	_facing_direction = signf(dir)
	animated_sprite_2d.flip_h = _facing_direction < 0.0
	$AreaAtaque.scale.x = -1 if _facing_direction < 0.0 else 1
	_update_flashlight_offset()


func _face_toward_mouse() -> void:
	var dx: float = get_global_mouse_position().x - global_position.x
	if absf(dx) > 4.0:
		_set_facing(signf(dx))


func _update_flashlight_offset() -> void:
	if is_instance_valid(flashlight_dummy):
		flashlight_dummy.position = Vector2(FLASHLIGHT_TIP_OFFSET.x * _facing_direction, FLASHLIGHT_TIP_OFFSET.y)


func _start_channeling_light() -> void:
	if is_attacking:
		is_attacking = false
		if is_instance_valid(collision_ataque):
			collision_ataque.disabled = true
	_is_channeling_light = true
	_light_activation_pending = true
	_jump_buffer_timer = 0.0
	velocity.x = 0.0
	_face_toward_mouse()
	if is_instance_valid(flashlight_dummy):
		flashlight_dummy.enabled = false
	animated_sprite_2d.play("CastLight")
	animated_sprite_2d.offset.y = 0
	AudioManager.play_sfx("flashlight_toggle", -4.0)


func _stop_channeling_light(play_sfx: bool = true) -> void:
	if not _is_channeling_light and not _light_activation_pending:
		if is_instance_valid(flashlight_dummy) and flashlight_dummy.enabled:
			flashlight_dummy.enabled = false
		return
	_is_channeling_light = false
	_light_activation_pending = false
	if is_instance_valid(flashlight_dummy):
		flashlight_dummy.enabled = false
	if play_sfx:
		AudioManager.play_sfx("flashlight_toggle", -4.0)


func _update_status_tint() -> void:
	if not is_instance_valid(animated_sprite_2d):
		return
	if _dash_timer > 0.0 or _dash_invuln_timer > 0.0:
		animated_sprite_2d.modulate = Color(0.75, 0.92, 1.08, 0.72)
	elif _hit_invuln_timer > 0.0:
		var pulse: float = 0.5 + 0.5 * cos(_hit_invuln_timer * 28.0)
		animated_sprite_2d.modulate = Color(1.0, 1.0, 1.0, lerpf(0.4, 1.0, pulse))
	else:
		animated_sprite_2d.modulate = Color.WHITE


func _start_dash(input_direction: float) -> void:
	_dash_direction = signf(input_direction) if input_direction != 0.0 else _facing_direction
	_set_facing(_dash_direction)
	_dash_timer = DASH_DURATION
	_dash_invuln_timer = 0.0
	_dash_elapsed = 0.0
	_dash_afterimages_spawned = 1
	_dash_cooldown_timer = DASH_COOLDOWN
	_set_enemy_pass_through(true)
	velocity = Vector2(_dash_direction * DASH_SPEED, 0.0)
	AudioManager.play_sfx("dash", -2.0)
	_spawn_dash_afterimage()


func _spawn_dash_afterimage() -> void:
	if not is_instance_valid(animated_sprite_2d) or animated_sprite_2d.sprite_frames == null:
		return
	var tex: Texture2D = animated_sprite_2d.sprite_frames.get_frame_texture(
		animated_sprite_2d.animation,
		animated_sprite_2d.frame
	)
	if tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.flip_h = animated_sprite_2d.flip_h
	ghost.global_position = animated_sprite_2d.global_position
	ghost.scale = animated_sprite_2d.global_scale
	ghost.modulate = Color(0.62, 0.72, 1.0, 0.68)
	get_tree().current_scene.add_child(ghost)
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.24)
	tween.tween_callback(ghost.queue_free)


func _update_animations() -> void:
	if is_attacking or _is_channeling_light:
		return
	if not is_on_floor():
		if was_on_floor or animated_sprite_2d.animation != "Jumping":
			animated_sprite_2d.play("Jumping")
			animated_sprite_2d.offset.y = 0
		was_on_floor = false
	else:
		was_on_floor = true
		var direction: float = Input.get_axis("Left", "Right")
		if direction != 0.0:
			animated_sprite_2d.play("Running")
			animated_sprite_2d.offset.y = 2
		else:
			animated_sprite_2d.play("Idle")
			animated_sprite_2d.offset.y = 0


func _handle_platform_collisions() -> void:
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var collider := collision.get_collider()
		if collider and collider.has_method("has_collided_with"):
			collider.has_collided_with(collision, self)


func _process(delta: float) -> void:
	if is_dead:
		shadow.visible = false
		return

	if ray.is_colliding():
		var hit: Vector2 = ray.get_collision_point()
		var normal: Vector2 = ray.get_collision_normal()

		if normal.angle_to(Vector2.UP) < deg_to_rad(45.0):
			var dist: float = maxf(0.0, hit.y - (global_position.y + SHADOW_FOOT_OFFSET_Y))
			if dist >= SHADOW_MAX_HEIGHT:
				shadow.visible = false
			else:
				var t: float = clampf(dist / SHADOW_MAX_HEIGHT, 0.0, 1.0)
				shadow.visible = true
				shadow.global_position = Vector2(global_position.x, hit.y - 1.0)
				shadow.scale = SHADOW_BASE_SCALE * lerpf(1.0, 0.35, t)
				shadow.modulate = Color(1.0, 1.0, 1.0, lerpf(0.52, 0.0, t))
				var target_rot: float = normal.angle() + PI * 0.5
				shadow.rotation = lerp_angle(shadow.rotation, target_rot, clampf(delta * 18.0, 0.0, 1.0))
		else:
			shadow.visible = false
	else:
		shadow.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if is_dead or is_praying:
		return

	if event.is_action_pressed("Flashlight"):
		if _is_channeling_light:
			_stop_channeling_light(true)
		elif _dash_timer <= 0.0:
			_start_channeling_light()
		return

	if event.is_action_pressed("Attack") and not is_attacking:
		if _is_channeling_light:
			_stop_channeling_light(false)
		ataque_player()


func ataque_player() -> void:
	is_attacking = true
	AudioManager.play_sfx("attack", -2.0)
	animated_sprite_2d.play("Attack")
	animated_sprite_2d.offset.y = 0


func damage(damage_source_position: Vector2 = Vector2.ZERO) -> void:
	if is_dead or health <= 0 or invencivel or _dash_timer > 0.0 or _dash_invuln_timer > 0.0:
		return

	if _is_channeling_light:
		_stop_channeling_light(false)

	invencivel = true
	_hit_invuln_timer = HIT_INVULN_DURATION
	health -= 1
	AudioManager.play_sfx("player_hurt")

	# --- Knockback ---
	if damage_source_position != Vector2.ZERO:
		var dir: Vector2 = global_position - damage_source_position
		if absf(dir.y) > absf(dir.x):
			velocity.x = 0.0
			velocity.y = KNOCKBACK_V
		else:
			velocity.x = signf(dir.x) * KNOCKBACK_H
			velocity.y = KNOCKBACK_V_SIDE
		_knockback_timer = KNOCKBACK_DURATION

	# Efeito piscar
	var tween := create_tween()
	tween.tween_method(SetShader_BlinkIntensity, 1.0, 0.0, 0.3)

	# Efeito partículas
	gpu_particles_2d.restart()
	gpu_particles_2d.emitting = true
	point_light_2d.enabled = true

	if health >= 0 and health < hearts_list.size():
		var life := hearts_list[health]
		if is_instance_valid(life):
			var skull := life.get_node_or_null("Skull")
			if skull and skull is AnimatedSprite2D:
				skull.play("damage")
			var damage_anim := life.get_node_or_null("DamageAnimation")
			if damage_anim and damage_anim is AnimatedSprite2D:
				damage_anim.play("default")
	if is_instance_valid(lifebar):
		lifebar.frame = MAX_HEALTH - health

	if health <= 0 and not is_dead:
		is_dead = true
		emit_signal("died")

	var light_timer := get_tree().create_timer(gpu_particles_2d.lifetime)
	light_timer.timeout.connect(func() -> void:
		if is_instance_valid(point_light_2d):
			point_light_2d.enabled = false
	)


func respawn_at(new_global_position: Vector2) -> void:
	global_position = new_global_position
	velocity = Vector2.ZERO
	_knockback_timer = 0.0
	_dash_timer = 0.0
	_dash_invuln_timer = 0.0
	_dash_cooldown_timer = 0.0
	_dash_elapsed = 0.0
	_dash_afterimages_spawned = 0
	_hit_invuln_timer = 0.0
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	invencivel = false
	is_attacking = false
	is_praying = false
	_stop_channeling_light(false)
	_set_enemy_pass_through(false)
	SetShader_BlinkIntensity(0.0)
	_update_status_tint()
	reset_health()


func reset_health() -> void:
	health = MAX_HEALTH
	is_dead = false
	_update_health_ui_full()


func _update_health_ui_full() -> void:
	if is_instance_valid(lifebar):
		lifebar.frame = 0
	for life in hearts_list:
		if not is_instance_valid(life):
			continue
		var skull := life.get_node_or_null("Skull")
		if skull and skull is AnimatedSprite2D:
			if skull.sprite_frames and skull.sprite_frames.has_animation("idle"):
				skull.play("idle")
			else:
				skull.stop()
		var damage_anim := life.get_node_or_null("DamageAnimation")
		if damage_anim and damage_anim is AnimatedSprite2D:
			damage_anim.stop()
			damage_anim.frame = 0


func SetShader_BlinkIntensity(newValue: float) -> void:
	if animated_sprite_2d.material:
		animated_sprite_2d.material.set_shader_parameter("blink_intensity", newValue)


func _on_animated_sprite_2d_animation_finished() -> void:
	if animated_sprite_2d.animation == "Attack":
		is_attacking = false
		collision_ataque.disabled = true
	elif animated_sprite_2d.animation == "CastLight" and _is_channeling_light:
		_light_activation_pending = false
		if is_instance_valid(flashlight_dummy):
			flashlight_dummy.enabled = true
		animated_sprite_2d.play("CastLightHold")
		animated_sprite_2d.offset.y = 0


func _on_area_ataque_body_entered(body: Node2D) -> void:
	if body == self or not body.has_method("damage"):
		return
	var armor: LightArmor = body.get("_light_armor") as LightArmor
	var shielded: bool = armor != null and armor.has_method("is_intact") and armor.is_intact()
	body.damage(1, global_position)
	if shielded:
		AudioManager.play_sfx("shield_drain", -3.0, 0.25)
		_spawn_shield_deflect_spark((global_position + body.global_position) * 0.5)
		if _dash_timer <= 0.0 and _knockback_timer <= 0.0:
			velocity.x = -_facing_direction * 140.0
	else:
		AudioManager.play_sfx("hit")
		_trigger_hitstop()


func _spawn_shield_deflect_spark(spark_pos: Vector2) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	var spark := CPUParticles2D.new()
	spark.global_position = spark_pos
	spark.one_shot = true
	spark.explosiveness = 1.0
	spark.amount = 10
	spark.lifetime = 0.22
	spark.spread = 180.0
	spark.gravity = Vector2(0.0, 120.0)
	spark.initial_velocity_min = 45.0
	spark.initial_velocity_max = 110.0
	spark.scale_amount_min = 2.0
	spark.scale_amount_max = 3.5
	spark.color = Color(0.82, 0.96, 1.0, 0.95)
	spark.z_index = 20
	scene_root.add_child(spark)
	spark.emitting = true
	var timer := get_tree().create_timer(0.35)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(spark):
			spark.queue_free()
	)


func _trigger_hitstop() -> void:
	if _is_hitstopping:
		return
	_is_hitstopping = true
	Engine.time_scale = HITSTOP_TIME_SCALE
	await get_tree().create_timer(HITSTOP_DURATION, true, false, true).timeout
	Engine.time_scale = 1.0
	_is_hitstopping = false
