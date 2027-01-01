extends CharacterBody2D

signal died

@onready var ray: RayCast2D = $RayCast2D
@onready var shadow: Sprite2D = $Shadow
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var gpu_particles_2d: GPUParticles2D = $GPUParticles2D
@onready var point_light_2d: PointLight2D = $GPUParticles2D/PointLight2D
@onready var collision_ataque: CollisionShape2D = $AreaAtaque/CollisionAtaque
@onready var area_ataque: Area2D = $AreaAtaque
@onready var camera: Camera2D = $Camera2D
@onready var flashlight: Node2D = $FlashlightDummy

# --- MOVIMENTO & FISICA DE PLATAFORMA ---
const SPEED: float = 400.0
const GROUND_ACCEL: float = 2600.0
const AIR_ACCEL: float = 1900.0
const GROUND_DECEL: float = 2800.0
const AIR_DECEL: float = 900.0

const JUMP_VELOCITY: float = -400.0
const VARIABLE_JUMP_CUT_THRESHOLD: float = -120.0
const VARIABLE_JUMP_CUT_MULT: float = 0.55
const APEX_VELOCITY_THRESHOLD: float = 75.0
const APEX_GRAVITY_MULT: float = 0.78
const APEX_AIR_CONTROL_MULT: float = 1.12
const FALL_GRAVITY_MULT: float = 1.18
const MAX_FALL_SPEED: float = 760.0

const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.12

# --- DASH ---
const DASH_SPEED: float = 720.0
const DASH_DURATION: float = 0.14
const DASH_COOLDOWN: float = 0.65
const DASH_AFTERIMAGE_INTERVAL: float = 0.032
const ENEMY_COLLISION_MASK: int = 24 # Layer 4 (8: Skeleton/Bat) + Layer 5 (16: Boss/BossSoul)

# --- COMBATE ---
const ATTACK_BUFFER_TIME: float = 0.14
const BASE_ATTACK_SPEED_SCALE: float = 1.35
const ATTACK_DASH_CANCEL_FRAME: int = 7
const RIPOSTE_WINDOW_DURATION: float = 2.8
const RIPOSTE_DAMAGE_MULT: float = 1.5

# --- KNOCKBACK ---
const KNOCKBACK_H: float = 300.0
const KNOCKBACK_V: float = -400.0
const KNOCKBACK_V_SIDE: float = -200.0
const KNOCKBACK_DURATION: float = 0.22
const KNOCKBACK_FRICTION: float = 800.0
const SHIELD_RECOIL_SPEED: float = 170.0

# --- CAMERA & GAME FEEL ---
const CAMERA_LOOK_AHEAD_X: float = 95.0
const CAMERA_MOUSE_BIAS_MAX: float = 42.0
const CAMERA_BASE_Y: float = -115.0
const CAMERA_LOOK_SMOOTH: float = 4.5
const FLASHLIGHT_OFFSET_X: float = 25.0
const FLASHLIGHT_BASE_Y: float = -4.0
const SWORD_TIP_OFFSET: Vector2 = Vector2(28.0, -2.0)
const SWORD_LIGHT_WALK_SPEED: float = SPEED * 0.35
const SWORD_LIGHT_HOLD_RELEASE_THRESHOLD: float = 0.25
const SWORD_LIGHT_MAX_AIM_RAD: float = 0.7330382858 # 42 degrees
const SWORD_LIGHT_MOUSE_FLIP_DEADZONE: float = 24.0
const SWORD_LIGHT_TRANSITION_SPEED: float = 1.25
const INVULN_DURATION: float = 1.1
const FOOTSTEP_INTERVAL: float = 0.26
const FEET_PARTICLE_OFFSET: Vector2 = Vector2(0.0, 44.0)

const MAX_HEALTH: int = 3

enum SwordLightState { NONE, DRAW, HOLD, SHEATHE }

var hearts_list: Array[Node] = []
var lifebar: AnimatedSprite2D = null

var max_health: int = MAX_HEALTH
var health: int = MAX_HEALTH
var dash_cooldown: float = DASH_COOLDOWN

var is_attacking: bool = false
var is_dead: bool = false
var was_on_floor: bool = true
var is_praying: bool = false
var cutscene_locked: bool = false
var invencivel: bool = false
var moedas: int = 0

var _sword_light_state: SwordLightState = SwordLightState.NONE
var _sword_light_hold_elapsed: float = 0.0
var _sword_light_release_queued: bool = false
var _sword_light_from_mouse: bool = false
var _sword_light_buffer_timer: float = 0.0
var _sword_light_buffer_mouse: bool = false

var _sprite_base_scale: Vector2 = Vector2(1.75, 1.75)
var _shadow_base_scale: Vector2 = Vector2(0.06, 0.066)
var _squash_tween: Tween = null
var _invuln_blink_tween: Tween = null
var _was_grounded_physics: bool = true
var _prev_velocity_y: float = 0.0

var _knockback_timer: float = 0.0
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _attack_buffer_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_afterimage_timer: float = 0.0
var _dash_direction: float = 1.0
var _facing_direction: float = 1.0
var _footstep_timer: float = 0.0
var _parry_grace_timer: float = 0.0
var _riposte_timer: float = 0.0
var _riposte_particle_timer: float = 0.0
var _attack_is_riposte: bool = false

var _base_collision_mask: int = 13
var _is_dash_phasing: bool = false
var _dash_ignored_bodies: Array[PhysicsBody2D] = []

var _damage_seq: int = 0
var _hit_this_swing: Dictionary = {}
var _slash_arc_spawned: bool = false

# Cache para throttle do HUD sem gerar spam de sinal
var _last_hud_health: int = -1
var _last_hud_max_health: int = -1
var _last_hud_dash_ratio: float = -1.0
var _last_hud_battery_ratio: float = -1.0
var _last_hud_overheated: bool = false


func _ready() -> void:
	_base_collision_mask = collision_mask
	if is_instance_valid(animated_sprite_2d):
		_sprite_base_scale = animated_sprite_2d.scale
		PixelNormalHelper.apply_to_sprite_frames(animated_sprite_2d, {
			"res://assets/sprites/character/idle.png": "res://assets/sprites/character/idle_n.png",
			"res://assets/sprites/character/running.png": "res://assets/sprites/character/running_n.png",
			"res://assets/sprites/character/jump.png": "res://assets/sprites/character/jump_n.png",
			"res://assets/sprites/character/sword_light_sheet.png": "res://assets/sprites/character/sword_light_sheet_n.png",
		})
	if is_instance_valid(shadow):
		_shadow_base_scale = shadow.scale
		shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	moedas = GameState.coins
	max_health = GameState.get_player_max_health()
	health = max_health
	dash_cooldown = GameState.get_dash_cooldown()

	var hearts_node := get_tree().get_first_node_in_group("hearts")
	if is_instance_valid(hearts_node):
		hearts_list = hearts_node.get_children()
	lifebar = get_tree().get_first_node_in_group("lifebar") as AnimatedSprite2D

	if GameState.has_signal("upgrades_changed") and not GameState.upgrades_changed.is_connected(_on_upgrades_changed):
		GameState.upgrades_changed.connect(_on_upgrades_changed)
	if GameState.has_signal("coins_changed") and not GameState.coins_changed.is_connected(_on_coins_changed):
		GameState.coins_changed.connect(_on_coins_changed)

	_update_health_ui_full()
	_emit_hud_if_needed(true)


func _exit_tree() -> void:
	if AudioManager.has_method("set_beam_hum"):
		AudioManager.call("set_beam_hum", false, 0.0)
	if GameState.has_signal("upgrades_changed") and GameState.upgrades_changed.is_connected(_on_upgrades_changed):
		GameState.upgrades_changed.disconnect(_on_upgrades_changed)
	if GameState.has_signal("coins_changed") and GameState.coins_changed.is_connected(_on_coins_changed):
		GameState.coins_changed.disconnect(_on_coins_changed)


func _on_coins_changed(total: int) -> void:
	moedas = total


func _on_upgrades_changed() -> void:
	var new_max: int = GameState.get_player_max_health()
	if new_max > max_health:
		var gained: int = new_max - max_health
		max_health = new_max
		if not is_dead:
			health = mini(max_health, health + gained)
	else:
		max_health = new_max
		health = mini(health, max_health)

	dash_cooldown = GameState.get_dash_cooldown()
	_sync_legacy_lifebar()
	_emit_hud_if_needed(true)


func _physics_process(delta: float) -> void:
	if is_dead:
		_disable_dash_phase()
		_cancel_sword_light()
		velocity = Vector2.ZERO
		move_and_slide()
		_emit_hud_if_needed(false)
		return

	if _dash_cooldown_timer > 0.0:
		_dash_cooldown_timer = maxf(0.0, _dash_cooldown_timer - delta)
	if _attack_buffer_timer > 0.0:
		_attack_buffer_timer = maxf(0.0, _attack_buffer_timer - delta)
	if _parry_grace_timer > 0.0:
		_parry_grace_timer = maxf(0.0, _parry_grace_timer - delta)
	_update_riposte_aura(delta)

	# --- CONTROLE DE FRAMES DE COLISAO EM SEGUNDO PLANO ---
	if is_attacking and animated_sprite_2d.animation == "Attack":
		if not _slash_arc_spawned and animated_sprite_2d.frame >= 4:
			_slash_arc_spawned = true
			if EffectsManager.has_method("spawn_sword_slash_arc"):
				var slash_pos: Vector2 = global_position + Vector2(36.0 * _facing_direction, -4.0)
				EffectsManager.call("spawn_sword_slash_arc", slash_pos, _facing_direction, _attack_is_riposte)
		var attack_active: bool = animated_sprite_2d.frame in [5, 6, 7]
		collision_ataque.disabled = not attack_active
		if attack_active:
			_check_attack_overlapping_bodies()
	elif collision_ataque:
		collision_ataque.disabled = true

	if cutscene_locked:
		_disable_dash_phase()
		_cancel_sword_light()
		_attack_buffer_timer = 0.0
		_jump_buffer_timer = 0.0
		if is_attacking:
			_cancel_attack()
		velocity.x = 0.0
		if not is_on_floor():
			velocity += get_gravity() * delta
			velocity.y = minf(velocity.y, MAX_FALL_SPEED)
		move_and_slide()
		if is_instance_valid(animated_sprite_2d):
			animated_sprite_2d.speed_scale = 1.0
			animated_sprite_2d.offset.y = 0
			if is_on_floor():
				animated_sprite_2d.play("Idle")
		_emit_hud_if_needed(false)
		return

	if is_praying:
		_disable_dash_phase()
		_cancel_sword_light()
		_attack_buffer_timer = 0.0
		_jump_buffer_timer = 0.0
		if is_attacking:
			_cancel_attack()
		velocity = Vector2.ZERO
		move_and_slide()
		_emit_hud_if_needed(false)
		return

	# --- DETECCAO DE ATERRISSAGEM & COYOTE TIME ---
	var on_floor_now: bool = is_on_floor()
	if on_floor_now:
		if not _was_grounded_physics and _prev_velocity_y >= 0.0:
			_on_landed(_prev_velocity_y)
		_coyote_timer = COYOTE_TIME
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
	_was_grounded_physics = on_floor_now

	# --- JUMP BUFFER ---
	if Input.is_action_just_pressed("ui_accept"):
		if _sword_light_state == SwordLightState.SHEATHE:
			_cancel_sword_light()
		if _sword_light_state == SwordLightState.NONE:
			_jump_buffer_timer = JUMP_BUFFER_TIME
	else:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)

	# --- VARIABLE JUMP HEIGHT ---
	if Input.is_action_just_released("ui_accept") and velocity.y < VARIABLE_JUMP_CUT_THRESHOLD and _dash_timer <= 0.0 and _knockback_timer <= 0.0:
		velocity.y *= VARIABLE_JUMP_CUT_MULT

	# --- DASH ---
	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		_dash_afterimage_timer -= delta
		if _dash_afterimage_timer <= 0.0:
			_dash_afterimage_timer = DASH_AFTERIMAGE_INTERVAL
			_spawn_dash_afterimage()
		velocity.x = _dash_direction * DASH_SPEED
		velocity.y = 0.0
		_prev_velocity_y = 0.0
		move_and_slide()
		if _dash_timer <= 0.0:
			_disable_dash_phase()
		_update_animations()
		_handle_platform_collisions()
		_emit_hud_if_needed(false)
		return

	if _sword_light_buffer_timer > 0.0:
		_sword_light_buffer_timer = maxf(0.0, _sword_light_buffer_timer - delta)
		if _sword_light_state == SwordLightState.NONE and on_floor_now and not is_attacking and _knockback_timer <= 0.0 and is_instance_valid(flashlight):
			_sword_light_buffer_timer = 0.0
			if flashlight.overheated:
				AudioManager.play_sfx("overheat", -7.0, 0.06)
			else:
				_start_sword_light_draw(_sword_light_buffer_mouse)

	# --- GRAVIDADE COM APEX HANG-TIME E QUEDA AGIL ---
	var in_apex: bool = not on_floor_now and absf(velocity.y) < APEX_VELOCITY_THRESHOLD
	if not on_floor_now:
		var grav_mult: float = 1.0
		if in_apex:
			grav_mult = APEX_GRAVITY_MULT
		elif velocity.y > 0.0:
			grav_mult = FALL_GRAVITY_MULT
		velocity += get_gravity() * grav_mult * delta
		velocity.y = minf(velocity.y, MAX_FALL_SPEED)

	# --- KNOCKBACK & MOVIMENTACAO ---
	if _knockback_timer > 0.0:
		_knockback_timer = maxf(0.0, _knockback_timer - delta)
		velocity.x = move_toward(velocity.x, 0.0, KNOCKBACK_FRICTION * delta)
	elif _sword_light_state != SwordLightState.NONE:
		_sword_light_hold_elapsed += delta
		_jump_buffer_timer = 0.0
		_attack_buffer_timer = 0.0

		if _sword_light_state == SwordLightState.HOLD:
			var h_input: float = Input.get_axis("Left", "Right")
			if absf(h_input) > 0.1:
				velocity.x = move_toward(velocity.x, signf(h_input) * SWORD_LIGHT_WALK_SPEED, GROUND_ACCEL * 0.65 * delta)
				if not _sword_light_from_mouse:
					_facing_direction = signf(h_input)
			else:
				velocity.x = move_toward(velocity.x, 0.0, GROUND_DECEL * delta)

			if _sword_light_from_mouse:
				var aim_dx: float = get_global_mouse_position().x - global_position.x
				if absf(aim_dx) > SWORD_LIGHT_MOUSE_FLIP_DEADZONE:
					_facing_direction = 1.0 if aim_dx > 0.0 else -1.0

			if on_floor_now and absf(velocity.x) > 45.0:
				_footstep_timer -= delta
				if _footstep_timer <= 0.0:
					_footstep_timer = FOOTSTEP_INTERVAL * 1.45
					AudioManager.play_sfx("footstep", -14.0, 0.10)
					_spawn_foot_dust(2, 28.0, 1.4)
		else:
			velocity.x = move_toward(velocity.x, 0.0, GROUND_DECEL * delta)

		animated_sprite_2d.flip_h = (_facing_direction < 0.0)
		area_ataque.scale.x = -1.0 if _facing_direction < 0.0 else 1.0

		if _sword_light_state == SwordLightState.HOLD:
			if not is_instance_valid(flashlight) or flashlight.overheated or not flashlight.enabled:
				_start_sword_light_sheathe()
			else:
				flashlight.position = Vector2(SWORD_TIP_OFFSET.x * _facing_direction, SWORD_TIP_OFFSET.y)
				var aim_angle: float = _compute_sword_light_aim_angle()
				if flashlight.has_method("set_aim_angle"):
					flashlight.set_aim_angle(aim_angle)
				elif flashlight.has_method("set_fixed_direction"):
					flashlight.set_fixed_direction(Vector2.from_angle(aim_angle))
				if AudioManager.has_method("set_beam_hum"):
					AudioManager.call("set_beam_hum", true, flashlight.get_battery_ratio())

		if not on_floor_now and velocity.y > 40.0:
			_cancel_sword_light()
		elif Input.is_action_just_pressed("Dash") and _dash_cooldown_timer <= 0.0:
			_cancel_sword_light()
			_start_dash(Input.get_axis("Left", "Right"))
	else:
		# Consumo de Attack Buffer (permite encadear golpes suavemente ao pousar ou terminar o golpe)
		if _attack_buffer_timer > 0.0 and not is_attacking:
			_attack_buffer_timer = 0.0
			ataque_player()

		# Pulo com Coyote Time + Jump Buffering + Drop de plataforma one-way
		if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
			if on_floor_now and Input.is_action_pressed("Down") and _is_standing_on_one_way_platform():
				position.y += 1.0
			else:
				velocity.y = JUMP_VELOCITY
				AudioManager.play_sfx("jump", -2.0)
				_play_squash_stretch(Vector2(0.84, 1.18), 0.18)
				_spawn_foot_dust(6, 75.0, 2.4)

		# Movimentacao Horizontal com aceleracao/desaceleracao suave por delta
		var direction: float = Input.get_axis("Left", "Right")
		if direction != 0.0:
			if not is_attacking:
				_facing_direction = signf(direction)
				animated_sprite_2d.flip_h = direction < 0.0
				area_ataque.scale.x = -1.0 if direction < 0.0 else 1.0
			var accel: float = GROUND_ACCEL if on_floor_now else (AIR_ACCEL * (APEX_AIR_CONTROL_MULT if in_apex else 1.0))
			velocity.x = move_toward(velocity.x, direction * SPEED, accel * delta)
		else:
			var decel: float = GROUND_DECEL if on_floor_now else AIR_DECEL
			velocity.x = move_toward(velocity.x, 0.0, decel * delta)

		# Passos e poeira sutil ao correr no chao
		if on_floor_now and direction != 0.0 and absf(velocity.x) > 100.0:
			_footstep_timer -= delta
			if _footstep_timer <= 0.0:
				_footstep_timer = FOOTSTEP_INTERVAL
				AudioManager.play_sfx("footstep", -11.0, 0.12)
				_spawn_foot_dust(3, 45.0, 1.8)
		else:
			_footstep_timer = minf(_footstep_timer, 0.07)

		# Ativacao de Dash (Shift) — suporta dash-cancel suave nos frames de recuperacao do ataque
		var can_dash_cancel: bool = not is_attacking or animated_sprite_2d.frame >= ATTACK_DASH_CANCEL_FRAME
		if Input.is_action_just_pressed("Dash") and _dash_cooldown_timer <= 0.0 and can_dash_cancel:
			_start_dash(direction)

	_prev_velocity_y = velocity.y
	move_and_slide()
	_update_animations()
	_handle_platform_collisions()
	_emit_hud_if_needed(false)


func _on_landed(impact_speed_y: float) -> void:
	var vol_offset: float = -8.0 if impact_speed_y < 240.0 else -5.0
	AudioManager.play_sfx("land", vol_offset)
	var heavy_factor: float = clampf((impact_speed_y - 200.0) / 500.0, 0.0, 1.0)
	var land_squash := Vector2(
		lerpf(1.16, 1.26, heavy_factor),
		lerpf(0.86, 0.76, heavy_factor)
	)
	_play_squash_stretch(land_squash, 0.16)
	var dust_count: int = 6 + int(round(heavy_factor * 5.0))
	_spawn_foot_dust(dust_count, lerpf(65.0, 110.0, heavy_factor), 2.5)


func _play_squash_stretch(mult: Vector2, duration: float = 0.16) -> void:
	if not is_instance_valid(animated_sprite_2d):
		return
	if _squash_tween != null and _squash_tween.is_running():
		_squash_tween.kill()
	animated_sprite_2d.scale = Vector2(
		_sprite_base_scale.x * mult.x,
		_sprite_base_scale.y * mult.y
	)
	_squash_tween = create_tween()
	_squash_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_squash_tween.tween_property(animated_sprite_2d, "scale", _sprite_base_scale, duration)


func _spawn_foot_dust(count: int, speed: float, size: float) -> void:
	EffectsManager.spawn_burst_particles(
		global_position + FEET_PARTICLE_OFFSET,
		Color(0.76, 0.80, 0.88, 0.65),
		count,
		speed,
		90.0,
		size
	)


func _start_dash(input_direction: float) -> void:
	if is_attacking:
		_cancel_attack()

	_dash_direction = signf(input_direction) if input_direction != 0.0 else _facing_direction
	_facing_direction = _dash_direction
	animated_sprite_2d.flip_h = _facing_direction < 0.0
	area_ataque.scale.x = -1.0 if _facing_direction < 0.0 else 1.0

	_dash_timer = DASH_DURATION
	_dash_cooldown_timer = dash_cooldown
	_dash_afterimage_timer = DASH_AFTERIMAGE_INTERVAL
	_enable_dash_phase()
	velocity = Vector2(_dash_direction * DASH_SPEED, 0.0)
	AudioManager.play_sfx("dash", -2.0)
	_play_squash_stretch(Vector2(1.26, 0.78), 0.16)
	_spawn_dash_afterimage()
	EffectsManager.spawn_burst_particles(
		global_position + Vector2(-_dash_direction * 14.0, 20.0),
		Color(0.62, 0.88, 1.0, 0.85),
		8,
		110.0,
		40.0,
		2.6
	)
	_emit_hud_if_needed(true)


func _enable_dash_phase() -> void:
	_is_dash_phasing = true
	collision_mask = _base_collision_mask & ~ENEMY_COLLISION_MASK
	var tree := get_tree()
	if tree == null:
		return
	for group_name: String in ["Enemies", "boss_souls"]:
		for node in tree.get_nodes_in_group(group_name):
			if node is PhysicsBody2D and is_instance_valid(node):
				var body := node as PhysicsBody2D
				if not _dash_ignored_bodies.has(body):
					add_collision_exception_with(body)
					_dash_ignored_bodies.append(body)


func _disable_dash_phase() -> void:
	if not _is_dash_phasing and _dash_ignored_bodies.is_empty():
		return
	_is_dash_phasing = false
	collision_mask = _base_collision_mask
	for body in _dash_ignored_bodies:
		if is_instance_valid(body):
			remove_collision_exception_with(body)
	_dash_ignored_bodies.clear()


func _cancel_attack() -> void:
	is_attacking = false
	_attack_is_riposte = false
	_hit_this_swing.clear()
	if is_instance_valid(animated_sprite_2d) and animated_sprite_2d.speed_scale != 1.0:
		animated_sprite_2d.speed_scale = 1.0
	if is_instance_valid(collision_ataque):
		collision_ataque.disabled = true


func _start_sword_light_draw(from_mouse: bool = false) -> void:
	_sword_light_state = SwordLightState.DRAW
	_sword_light_hold_elapsed = 0.0
	_sword_light_from_mouse = from_mouse
	velocity.x = 0.0
	_jump_buffer_timer = 0.0
	_attack_buffer_timer = 0.0

	if from_mouse:
		var aim_dx: float = get_global_mouse_position().x - global_position.x
		if absf(aim_dx) > 4.0:
			_facing_direction = 1.0 if aim_dx > 0.0 else -1.0
	else:
		var input_dir: float = Input.get_axis("Left", "Right")
		if input_dir != 0.0:
			_facing_direction = signf(input_dir)

	animated_sprite_2d.flip_h = (_facing_direction < 0.0)
	area_ataque.scale.x = -1.0 if _facing_direction < 0.0 else 1.0
	animated_sprite_2d.speed_scale = 1.25
	animated_sprite_2d.offset.y = 0
	animated_sprite_2d.play("SwordLightDraw")

	if is_instance_valid(flashlight):
		flashlight.enabled = false
		flashlight.position = Vector2(SWORD_TIP_OFFSET.x * _facing_direction, SWORD_TIP_OFFSET.y)
		if flashlight.has_method("set_fixed_direction"):
			flashlight.set_fixed_direction(Vector2(_facing_direction, 0.0))

	AudioManager.play_sfx("sword_unsheathe", -4.0)


func _start_sword_light_sheathe() -> void:
	if _sword_light_state == SwordLightState.NONE or _sword_light_state == SwordLightState.SHEATHE:
		return
	if is_instance_valid(flashlight):
		flashlight.enabled = false
	_sword_light_state = SwordLightState.SHEATHE
	velocity.x = 0.0
	animated_sprite_2d.flip_h = (_facing_direction < 0.0)
	animated_sprite_2d.speed_scale = 1.25
	animated_sprite_2d.offset.y = 0
	animated_sprite_2d.play("SwordLightSheathe")
	AudioManager.play_sfx("sword_sheathe", -4.0)
	if AudioManager.has_method("set_beam_hum"):
		AudioManager.set_beam_hum(false, 1.0)


func _cancel_sword_light() -> void:
	if _sword_light_state == SwordLightState.NONE:
		if is_instance_valid(flashlight) and flashlight.enabled:
			flashlight.enabled = false
		if AudioManager.has_method("set_beam_hum"):
			AudioManager.set_beam_hum(false, 1.0)
		return
	_sword_light_state = SwordLightState.NONE
	_sword_light_hold_elapsed = 0.0
	if is_instance_valid(flashlight):
		flashlight.enabled = false
		if flashlight.has_method("clear_fixed_direction"):
			flashlight.clear_fixed_direction()
	if AudioManager.has_method("set_beam_hum"):
		AudioManager.set_beam_hum(false, 1.0)


func _compute_sword_light_aim_angle() -> float:
	var base_angle: float = 0.0 if _facing_direction >= 0.0 else PI
	var vertical_axis: float = 0.0
	if InputMap.has_action("Up") and Input.is_action_pressed("Up"):
		vertical_axis -= 1.0
	elif Input.is_action_pressed("ui_up"):
		vertical_axis -= 1.0
	if InputMap.has_action("Down") and Input.is_action_pressed("Down"):
		vertical_axis += 1.0
	elif Input.is_action_pressed("ui_down"):
		vertical_axis += 1.0
	if vertical_axis != 0.0:
		# Steep tilt: -58 deg upward, +68 deg downward so players illuminate platforms/enemies below cleanly
		var tilt_deg: float = 68.0 if vertical_axis > 0.0 else 58.0
		var tilt_sign: float = vertical_axis * (1.0 if _facing_direction >= 0.0 else -1.0)
		return base_angle + tilt_sign * deg_to_rad(tilt_deg)

	if is_instance_valid(flashlight):
		var to_mouse: Vector2 = get_global_mouse_position() - flashlight.global_position
		if to_mouse.length_squared() > 144.0:
			# Full 360-degree mouse aiming (including straight down and straight up!)
			return to_mouse.angle()
	return base_angle


func _is_standing_on_one_way_platform() -> bool:
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		if col == null or col.get_normal().y >= -0.5:
			continue
		var collider := col.get_collider()
		if collider is Node:
			var shape_owner_id: int = col.get_collider_shape_index()
			if collider is CollisionObject2D:
				var co := collider as CollisionObject2D
				var owner_id: int = co.shape_find_owner(shape_owner_id)
				if owner_id != -1 and co.is_shape_owner_one_way_collision_enabled(owner_id):
					return true
			if collider.is_in_group("one_way_platform"):
				return true
	return false


func _spawn_dash_afterimage() -> void:
	if not is_instance_valid(animated_sprite_2d) or animated_sprite_2d.sprite_frames == null:
		return
	var tree := get_tree()
	if tree == null or not is_instance_valid(tree.current_scene):
		return
	var tex := animated_sprite_2d.sprite_frames.get_frame_texture(
		animated_sprite_2d.animation,
		animated_sprite_2d.frame
	)
	if tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.flip_h = animated_sprite_2d.flip_h
	ghost.global_position = animated_sprite_2d.global_position
	ghost.scale = animated_sprite_2d.global_scale
	ghost.z_index = z_index - 1
	ghost.modulate = Color(0.65, 0.88, 1.0, 0.62)
	tree.current_scene.add_child(ghost)
	var tween := ghost.create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tween.tween_callback(ghost.queue_free)


func _update_animations() -> void:
	if is_attacking or is_dead or is_praying or _sword_light_state != SwordLightState.NONE:
		return
	if animated_sprite_2d.speed_scale != 1.0:
		animated_sprite_2d.speed_scale = 1.0
	if not is_on_floor():
		if was_on_floor:
			animated_sprite_2d.play("Jumping")
			animated_sprite_2d.offset.y = 0
		was_on_floor = false
	else:
		was_on_floor = true
		var direction := Input.get_axis("Left", "Right")
		if direction != 0.0 and absf(velocity.x) > 15.0:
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
	# Sombra projetada no chao (Technique 08: escala mais larga e mais leve com a altura do pulo)
	if is_instance_valid(shadow) and is_instance_valid(ray) and ray.is_colliding() and not is_dead:
		var hit := ray.get_collision_point()
		var normal := ray.get_collision_normal()

		if normal.angle_to(Vector2.UP) < deg_to_rad(45):
			var altitude: float = maxf(0.0, hit.y - (global_position.y + 44.0))
			var t: float = clampf(altitude / 210.0, 0.0, 1.0)
			shadow.global_position = Vector2(
				global_position.x + ContactShadow.LIGHT_OFFSET_X * (1.0 + t * 1.4),
				hit.y + 1.0
			)
			shadow.rotation = normal.angle() + PI / 2
			shadow.scale = Vector2(
				_shadow_base_scale.x * lerpf(1.0, 1.42, t),
				_shadow_base_scale.y * lerpf(1.0, 1.18, t)
			)
			shadow.modulate = Color(0.42, 0.38, 0.62, 0.62 * pow(1.0 - t, 1.25))
			shadow.visible = t < 0.99
		else:
			shadow.visible = false
	elif is_instance_valid(shadow):
		shadow.visible = false

	# Posicionamento da luz na ponta da katana durante o canal ou flip suave em repouso
	if is_instance_valid(flashlight):
		if _sword_light_state != SwordLightState.NONE:
			flashlight.position = Vector2(SWORD_TIP_OFFSET.x * _facing_direction, SWORD_TIP_OFFSET.y)
		else:
			var target_lantern_x: float = FLASHLIGHT_OFFSET_X * _facing_direction
			var t_pos: float = clampf(16.0 * delta, 0.0, 1.0)
			flashlight.position.x = lerpf(flashlight.position.x, target_lantern_x, t_pos)
			flashlight.position.y = lerpf(flashlight.position.y, FLASHLIGHT_BASE_Y, t_pos)

	# Camera com Look-Ahead suave (preserva camera.offset usado pelo EffectsManager.shake)
	if is_instance_valid(camera):
		var mouse_dx: float = get_global_mouse_position().x - global_position.x
		var mouse_look_offset: float = clampf(mouse_dx * 0.12, -CAMERA_MOUSE_BIAS_MAX, CAMERA_MOUSE_BIAS_MAX)
		var target_cam_x: float = _facing_direction * CAMERA_LOOK_AHEAD_X + mouse_look_offset
		var smooth_t: float = clampf(CAMERA_LOOK_SMOOTH * delta, 0.0, 1.0)
		camera.position.x = lerpf(camera.position.x, target_cam_x, smooth_t)
		camera.position.y = lerpf(camera.position.y, CAMERA_BASE_Y, smooth_t)


func _unhandled_input(event: InputEvent) -> void:
	if cutscene_locked:
		return

	if event.is_action_pressed("Flashlight") and not event.is_echo():
		if is_dead or is_praying:
			return
		if _sword_light_state == SwordLightState.NONE:
			if is_on_floor() and not is_attacking and _dash_timer <= 0.0 and _knockback_timer <= 0.0 and is_instance_valid(flashlight):
				_sword_light_buffer_timer = 0.0
				if flashlight.overheated:
					AudioManager.play_sfx("overheat", -7.0, 0.06)
					return
				_start_sword_light_draw(event is InputEventMouseButton)
			else:
				_sword_light_buffer_timer = 0.18
				_sword_light_buffer_mouse = (event is InputEventMouseButton)
		elif _sword_light_state == SwordLightState.HOLD or _sword_light_state == SwordLightState.DRAW:
			_start_sword_light_sheathe()
		return

	if event.is_action_released("Flashlight"):
		if _sword_light_state == SwordLightState.HOLD and _sword_light_hold_elapsed >= SWORD_LIGHT_HOLD_RELEASE_THRESHOLD:
			_start_sword_light_sheathe()
		return

	if event.is_action_pressed("Attack") and not is_dead and not is_praying:
		if _sword_light_state != SwordLightState.NONE:
			_cancel_sword_light()
		if not is_attacking and _dash_timer <= 0.0 and _knockback_timer <= 0.0:
			_attack_buffer_timer = 0.0
			ataque_player()
		else:
			_attack_buffer_timer = ATTACK_BUFFER_TIME


func set_cutscene_locked(locked: bool) -> void:
	cutscene_locked = locked
	if locked:
		_disable_dash_phase()
		_cancel_sword_light()
		_attack_buffer_timer = 0.0
		_jump_buffer_timer = 0.0
		if is_attacking:
			_cancel_attack()
		velocity.x = 0.0


func is_parry_window() -> bool:
	return (
		is_attacking
		and is_instance_valid(animated_sprite_2d)
		and animated_sprite_2d.animation == "Attack"
		and animated_sprite_2d.frame >= 2
		and animated_sprite_2d.frame <= 6
	)


func _update_riposte_aura(delta: float) -> void:
	if _riposte_timer <= 0.0:
		if is_instance_valid(animated_sprite_2d) and animated_sprite_2d.modulate != Color.WHITE:
			animated_sprite_2d.modulate = Color.WHITE
		return

	_riposte_timer = maxf(0.0, _riposte_timer - delta)
	if is_instance_valid(animated_sprite_2d):
		if _riposte_timer > 0.0:
			var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.022)
			animated_sprite_2d.modulate = Color(1.0 + 0.24 * pulse, 1.0 + 0.18 * pulse, 0.92 + 0.08 * pulse, 1.0)
		else:
			animated_sprite_2d.modulate = Color.WHITE

	_riposte_particle_timer -= delta
	if _riposte_particle_timer <= 0.0 and _riposte_timer > 0.0:
		_riposte_particle_timer = 0.11
		EffectsManager.spawn_burst_particles(
			global_position + Vector2(_facing_direction * 18.0 + randf_range(-8.0, 8.0), randf_range(-16.0, 8.0)),
			Color(1.0, 0.90, 0.55, 0.92),
			2,
			42.0,
			-35.0,
			2.0
		)


func _trigger_parry(attacker: Node = null) -> void:
	_parry_grace_timer = 0.24
	_riposte_timer = RIPOSTE_WINDOW_DURATION
	_riposte_particle_timer = 0.0
	GameState.register_combat_hit(1)
	AudioManager.play_sfx("parry_clang", 0.5, 0.03)
	EffectsManager.hitstop(0.085, 0.05)
	EffectsManager.shake_camera(0.28, 0.20)
	EffectsManager.flash_screen(Color(0.92, 0.96, 1.0, 0.14), 0.12)
	EffectsManager.spawn_parry_flash_vfx(global_position + Vector2(_facing_direction * 24.0, -4.0))
	_play_squash_stretch(Vector2(1.18, 0.88), 0.14)

	if is_instance_valid(flashlight):
		var bat_max: float = float(flashlight.get("_battery_max")) if flashlight.get("_battery_max") != null else 100.0
		var bat_cur: float = float(flashlight.get("battery")) if flashlight.get("battery") != null else bat_max
		var new_bat: float = minf(bat_max, bat_cur + 25.0)
		flashlight.set("battery", new_bat)
		if flashlight.get("_overheated") == true and new_bat >= bat_max * 0.30:
			flashlight.set("_overheated", false)
		_emit_hud_if_needed(true)

	if is_instance_valid(attacker):
		if attacker.is_in_group("boss_souls"):
			if attacker.has_method("die"):
				attacker.call("die")
		elif attacker.has_method("on_parried"):
			attacker.call("on_parried", global_position)


func ataque_player() -> void:
	is_attacking = true
	_attack_is_riposte = _riposte_timer > 0.0
	if _attack_is_riposte:
		_riposte_timer = 0.0
		if is_instance_valid(animated_sprite_2d):
			animated_sprite_2d.modulate = Color.WHITE
	_slash_arc_spawned = false
	_hit_this_swing.clear()
	AudioManager.play_sfx("attack", 0.5 if _attack_is_riposte else -2.0)
	animated_sprite_2d.speed_scale = BASE_ATTACK_SPEED_SCALE * GameState.get_attack_speed_scale()
	animated_sprite_2d.play("Attack")
	animated_sprite_2d.offset.y = 0
	_play_squash_stretch(Vector2(1.22, 0.86) if _attack_is_riposte else Vector2(1.14, 0.90), 0.13)


func damage(damage_source_position: Vector2 = Vector2.ZERO, attacker: Node = null) -> void:
	if is_dead or health <= 0 or invencivel or is_praying or cutscene_locked or _dash_timer > 0.0 or _parry_grace_timer > 0.0:
		return

	if is_parry_window() and is_instance_valid(attacker):
		if attacker.is_in_group("Enemies") or attacker.is_in_group("boss_souls") or attacker.is_in_group("boss"):
			_trigger_parry(attacker)
			return

	_cancel_sword_light()
	invencivel = true
	health = maxi(0, health - 1)
	_damage_seq += 1
	var my_seq: int = _damage_seq

	GameState.reset_combo()
	AudioManager.play_sfx("player_hurt")
	EffectsManager.shake(0.42, 0.25)
	EffectsManager.flash_screen(Color(0.85, 0.1, 0.12, 0.32), 0.22)
	EffectsManager.hitstop(0.055, 0.06)
	_play_squash_stretch(Vector2(0.86, 1.16), 0.16)

	# --- Knockback ---
	if damage_source_position != Vector2.ZERO:
		var dir := global_position - damage_source_position
		if absf(dir.y) > absf(dir.x):
			velocity.x = 0.0
			velocity.y = KNOCKBACK_V
		else:
			var push_x: float = signf(dir.x)
			if push_x == 0.0:
				push_x = -_facing_direction
			velocity.x = push_x * KNOCKBACK_H
			velocity.y = KNOCKBACK_V_SIDE
		_knockback_timer = KNOCKBACK_DURATION

	# Efeito piscar (vinculado a este no para nao vazar na troca de cena)
	var tween := create_tween()
	tween.tween_method(SetShader_BlinkIntensity, 1.0, 0.0, 0.4)

	# Efeito particulas
	if is_instance_valid(gpu_particles_2d):
		gpu_particles_2d.restart()
		gpu_particles_2d.emitting = true
	if is_instance_valid(point_light_2d):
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
	_sync_legacy_lifebar()
	_emit_hud_if_needed(true)

	if health <= 0 and not is_dead:
		is_dead = true
		_attack_buffer_timer = 0.0
		_disable_dash_phase()
		_cancel_attack()
		collision_ataque.set_deferred("disabled", true)
		emit_signal("died")

	# Efeito luz final protegido contra troca de cena, respawn ou morte
	var tree := get_tree()
	if tree == null:
		return
	var light_wait: float = gpu_particles_2d.lifetime if is_instance_valid(gpu_particles_2d) else 0.5
	await tree.create_timer(light_wait).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return
	if my_seq == _damage_seq and is_instance_valid(point_light_2d):
		point_light_2d.enabled = false

	tree = get_tree()
	if tree == null:
		return
	await tree.create_timer(0.3).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return
	if my_seq == _damage_seq and not is_dead:
		invencivel = false


func respawn_at(new_global_position: Vector2, restore_health: bool = true) -> void:
	global_position = new_global_position
	velocity = Vector2.ZERO
	_prev_velocity_y = 0.0
	_knockback_timer = 0.0
	_dash_timer = 0.0
	_dash_cooldown_timer = 0.0
	_dash_afterimage_timer = 0.0
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_attack_buffer_timer = 0.0
	_disable_dash_phase()
	_cancel_sword_light()
	is_attacking = false
	is_praying = false
	cutscene_locked = false
	_parry_grace_timer = 0.0
	_riposte_timer = 0.0
	_riposte_particle_timer = 0.0
	_attack_is_riposte = false
	_hit_this_swing.clear()
	if is_instance_valid(animated_sprite_2d):
		animated_sprite_2d.speed_scale = 1.0
		animated_sprite_2d.scale = _sprite_base_scale
		animated_sprite_2d.modulate = Color.WHITE
	if is_instance_valid(collision_ataque):
		collision_ataque.set_deferred("disabled", true)

	if restore_health:
		_damage_seq += 1
		invencivel = false
		if is_instance_valid(point_light_2d):
			point_light_2d.enabled = false
		if is_instance_valid(flashlight) and flashlight.has_method("reset_battery"):
			flashlight.reset_battery()
		reset_health()
	else:
		_emit_hud_if_needed(true)


func reset_health() -> void:
	max_health = GameState.get_player_max_health()
	health = max_health
	is_dead = false
	_update_health_ui_full()
	_emit_hud_if_needed(true)


func _sync_legacy_lifebar() -> void:
	if not is_instance_valid(lifebar):
		return
	var safe_max: int = maxi(1, max_health)
	var ratio_lost: float = 1.0 - (float(health) / float(safe_max))
	lifebar.frame = clampi(int(round(ratio_lost * 3.0)), 0, 3)


func _update_health_ui_full() -> void:
	_sync_legacy_lifebar()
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


func _emit_hud_if_needed(force: bool) -> void:
	var dash_ratio: float = 1.0
	if dash_cooldown > 0.001:
		dash_ratio = clampf(1.0 - (_dash_cooldown_timer / dash_cooldown), 0.0, 1.0)

	var battery_ratio: float = 1.0
	var battery_overheated: bool = false
	if is_instance_valid(flashlight):
		if flashlight.has_method("get_battery_ratio"):
			battery_ratio = float(flashlight.get_battery_ratio())
		if flashlight.has_method("is_overheated"):
			battery_overheated = bool(flashlight.is_overheated())

	var changed: bool = (
		force
		or health != _last_hud_health
		or max_health != _last_hud_max_health
		or battery_overheated != _last_hud_overheated
		or absf(dash_ratio - _last_hud_dash_ratio) >= 0.01
		or absf(battery_ratio - _last_hud_battery_ratio) >= 0.008
		or (dash_ratio == 1.0 and _last_hud_dash_ratio < 1.0)
		or (battery_ratio == 1.0 and _last_hud_battery_ratio < 1.0)
	)
	if not changed:
		return

	_last_hud_health = health
	_last_hud_max_health = max_health
	_last_hud_dash_ratio = dash_ratio
	_last_hud_battery_ratio = battery_ratio
	_last_hud_overheated = battery_overheated
	GameState.update_player_hud(health, max_health, dash_ratio, battery_ratio, battery_overheated)


func SetShader_BlinkIntensity(newValue: float) -> void:
	if is_instance_valid(animated_sprite_2d) and animated_sprite_2d.material:
		animated_sprite_2d.material.set_shader_parameter("blink_intensity", newValue)


func _on_animated_sprite_2d_animation_finished() -> void:
	if animated_sprite_2d.animation == "Attack":
		is_attacking = false
		_attack_is_riposte = false
		animated_sprite_2d.speed_scale = 1.0
		collision_ataque.disabled = true
		_hit_this_swing.clear()
		if _attack_buffer_timer > 0.0 and not is_dead and not is_praying and _dash_timer <= 0.0 and _knockback_timer <= 0.0 and _sword_light_state == SwordLightState.NONE:
			_attack_buffer_timer = 0.0
			ataque_player()
	elif animated_sprite_2d.animation == "SwordLightDraw" and _sword_light_state == SwordLightState.DRAW:
		if is_dead or is_praying or not is_instance_valid(flashlight) or flashlight.overheated:
			_cancel_sword_light()
			return
		_sword_light_state = SwordLightState.HOLD
		animated_sprite_2d.flip_h = (_facing_direction < 0.0)
		animated_sprite_2d.speed_scale = 1.0
		animated_sprite_2d.offset.y = 0
		animated_sprite_2d.play("SwordLightHold")
		flashlight.position = Vector2(SWORD_TIP_OFFSET.x * _facing_direction, SWORD_TIP_OFFSET.y)
		if flashlight.has_method("set_fixed_direction"):
			flashlight.set_fixed_direction(Vector2(_facing_direction, 0.0))
		flashlight.enabled = true
	elif animated_sprite_2d.animation == "SwordLightSheathe" and _sword_light_state == SwordLightState.SHEATHE:
		_sword_light_state = SwordLightState.NONE
		_sword_light_hold_elapsed = 0.0
		if is_instance_valid(flashlight) and flashlight.has_method("clear_fixed_direction"):
			flashlight.clear_fixed_direction()


func _check_attack_overlapping_bodies() -> void:
	if not is_instance_valid(area_ataque):
		return
	for body in area_ataque.get_overlapping_bodies():
		if body is Node2D:
			_process_attack_hit(body as Node2D)


func _on_area_ataque_body_entered(body: Node2D) -> void:
	_process_attack_hit(body)


func _process_attack_hit(body: Node2D) -> void:
	if body == self or not body.has_method("damage"):
		return
	if body.get("is_dead") == true:
		return

	var body_id: int = body.get_instance_id()
	if _hit_this_swing.has(body_id):
		return
	_hit_this_swing[body_id] = true

	if body.is_in_group("boss_souls"):
		_trigger_parry(body)
		return

	var armor: Variant = body.get("_light_armor")
	var shielded: bool = armor != null and armor.has_method("is_intact") and bool(armor.is_intact())
	var hit_pos: Vector2 = body.global_position.lerp(global_position, 0.25)

	if shielded:
		# Notify enemy so LightArmor flashes its shield bar/particles and AI reacts (turn/wake).
		body.damage(0, global_position)
		AudioManager.play_sfx("shield_ricochet", -1.5, 0.08)
		EffectsManager.shake(0.16, 0.12)
		EffectsManager.spawn_shield_break_vfx(hit_pos + Vector2(0, -14), false)
		var recoil_dir: float = signf(global_position.x - body.global_position.x)
		if recoil_dir == 0.0:
			recoil_dir = -_facing_direction
		velocity.x = recoil_dir * SHIELD_RECOIL_SPEED
	else:
		if body.get("is_hurt") == true:
			return
		var dmg: int = GameState.get_player_damage()
		var is_riposte_hit: bool = _attack_is_riposte
		if is_riposte_hit:
			dmg = maxi(dmg + 1, int(ceil(float(dmg) * RIPOSTE_DAMAGE_MULT)))
		var target_staggered: bool = body.has_method("is_staggered") and bool(body.call("is_staggered"))
		body.damage(dmg, global_position)
		if is_riposte_hit:
			AudioManager.play_sfx("hit", 2.0, 0.04)
			EffectsManager.hitstop(0.065, 0.06)
			EffectsManager.shake(0.36, 0.22)
			EffectsManager.spawn_shockwave_ring(hit_pos, Color(1.0, 0.90, 0.52, 0.92), 110.0, 0.22)
			EffectsManager.spawn_burst_particles(hit_pos, Color(1.0, 0.92, 0.56, 1.0), 16, 200.0, 140.0, 3.0)
		else:
			AudioManager.play_sfx("hit", 1.0 if target_staggered else 0.0, 0.06)
			EffectsManager.hitstop(0.045, 0.08)
			EffectsManager.shake(0.28 if target_staggered else 0.22, 0.16 if target_staggered else 0.14)
			EffectsManager.spawn_burst_particles(hit_pos, Color(1.0, 0.85, 0.5), 10, 155.0)
