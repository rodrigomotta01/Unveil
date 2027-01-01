extends CharacterBody2D

## Guardião do Véu — Multi-phase Boss with deterministic FSM, telegraphed attacks
## (Corte do Véu, Investida Sombria, interruptible Recarga de Véu, Soul Summons),
## anti-infinite-stun LightArmor stagger (1.5x damage), and arena-clamped combat.

signal health_changed(current: int, max_val: int)
signal armor_changed(current: float, max_val: float)
signal phase_changed(new_phase: int)
signal stagger_changed(staggered: bool)
signal defeated

enum State {
	IDLE,
	CHASE,
	MELEE_TELEGRAPH,
	MELEE_ATTACK,
	DASH_TELEGRAPH,
	DASH_CHARGE,
	RECHARGE_CHANNEL,
	PHASE_TRANSITION,
	SUMMON_CAST,
	STAGGER,
	RECOVER,
	DEAD,
}

const VICTORY_SCREEN_PATH: String = "res://scenes/ui/victory_screen.tscn"
const PHASE_2_HP_RATIO: float = 0.55
const PHASE_2_SPEED_MULT: float = 1.22
const PHASE_2_COOLDOWN_MULT: float = 0.78
const STAGGER_DAMAGE_MULT: float = 1.5

const KNOCKBACK_H: float = 115.0
const KNOCKBACK_V: float = -45.0
const KNOCKBACK_DURATION: float = 0.14
const HURT_INVULN_DURATION: float = 0.14

@export_group("Core Stats")
@export var max_health: int = 20
@export var speed: float = 128.0
@export var soul_scene: PackedScene = preload("res://scenes/entities/boss_soul.tscn")

@export_group("Attack Pacing")
@export var melee_range: float = 152.0
@export var melee_telegraph_time: float = 0.42
@export var attack_cooldown_time: float = 1.85
@export var dash_min_range: float = 195.0
@export var dash_max_range: float = 560.0
@export var dash_telegraph_time: float = 0.55
@export var dash_speed: float = 460.0
@export var dash_duration: float = 0.65
@export var dash_cooldown_time: float = 5.4
@export var veil_recharge_cooldown: float = 22.0
@export var skill_cooldown_time: float = 22.0 # Kept for scene compatibility
@export var soul_reinforce_cooldown: float = 24.0
@export var max_active_souls: int = 2

@export_group("Light Armor")
@export_range(0.1, 999.0, 0.1) var light_armor_max: float = 5.0
@export_range(0.0, 999.0, 0.1) var light_armor_drain_per_second: float = 1.0
@export_range(0.0, 1.0, 0.01) var light_slow_factor: float = 0.58
@export_range(0.5, 5.0, 0.1) var stagger_duration: float = 2.0
@export var light_armor_debug_log: bool = false

@export_group("Debug")
@export var debug_ai: bool = false

var current_health: int = 20
var health: int:
	get:
		return current_health
	set(value):
		current_health = clampi(value, 0, max_health)

var phase: int = 1
var state: State = State.IDLE
var player: CharacterBody2D = null

# Public compatibility flags
var is_dead: bool = false
var is_hurt: bool = false
var is_attacking: bool = false
var is_casting: bool = false
var souls_summoned: bool = false

var _light_armor: LightArmor = null
var _spawn_position: Vector2 = Vector2.ZERO
var _arena_bounds: Rect2 = Rect2()
var _has_arena_bounds: bool = false

var _state_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _dash_cooldown_timer: float = 2.4
var _recharge_timer: float = 18.0
var _soul_reinforce_timer: float = 24.0
var _knockback_timer: float = 0.0
var _hurt_invuln_timer: float = 0.0
var _stagger_wobble: float = 0.0
var _afterimage_timer: float = 0.0
var _phase_2_pending: bool = false

var _dash_direction: Vector2 = Vector2.RIGHT
var _dash_target_pos: Vector2 = Vector2.ZERO
var _dash_hit_dealt: bool = false
var _melee_first_hit_dealt: bool = false
var _melee_second_hit_dealt: bool = false
var _channel_disruption: float = 0.0
var _channel_sfx_timer: float = 0.0
var _hurt_flash_tween: Tween = null
var _base_sprite_pos: Vector2 = Vector2.ZERO

var _aim_line: Line2D = null
var _phase2_aura_light: PointLight2D = null
var _phase2_aura_particles: CPUParticles2D = null
var _contact_shadow: ContactShadow = null

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hitbox_ataque_shape: CollisionShape2D = $HitboxAtaque/CollisionShape2D
@onready var area_ataque_detect: Area2D = $AreaAtaqueDetect
@onready var hitbox_ataque: Area2D = $HitboxAtaque


func _ready() -> void:
	add_to_group("Enemies")
	add_to_group("boss")
	_spawn_position = global_position
	_base_sprite_pos = anim_sprite.position
	current_health = max_health
	phase = 1
	_recharge_timer = veil_recharge_cooldown * 0.75
	_dash_cooldown_timer = 2.6
	_soul_reinforce_timer = soul_reinforce_cooldown

	_setup_boss_armor()
	_setup_visual_helpers()
	_contact_shadow = ContactShadow.attach_dynamic(self, 78.0, 16.0, 38.0, 0.62, 320.0)
	_resolve_arena_bounds()

	area_ataque_detect.body_entered.connect(_on_area_ataque_detect_body_entered)
	hitbox_ataque.body_entered.connect(_on_hitbox_ataque_body_entered)
	anim_sprite.animation_finished.connect(_on_animation_finished)

	hitbox_ataque_shape.disabled = true
	_play_anim("Idle")
	health_changed.emit(current_health, max_health)
	phase_changed.emit(phase)
	stagger_changed.emit(false)


func _setup_boss_armor() -> void:
	var armor := LightArmor.new()
	armor.max_armor = light_armor_max
	armor.drain_per_second = light_armor_drain_per_second
	# Boss is NEVER infinitely stunned by the flashlight; light slows & drains veil, then triggers STAGGER!
	armor.full_stun_under_light = false
	armor.light_slow_factor = light_slow_factor
	armor.break_stagger_duration = stagger_duration
	armor.debug_log = light_armor_debug_log
	armor.show_visual_bar = false
	armor.lit_changed.connect(_on_light_armor_lit_changed)
	armor.armor_broken.connect(_on_boss_armor_broken)
	armor.armor_changed.connect(_on_light_armor_changed)
	add_child(armor)
	_light_armor = armor
	armor_changed.emit(armor.armor, armor.max_armor)


func _setup_visual_helpers() -> void:
	_aim_line = Line2D.new()
	_aim_line.name = "DashAimLine"
	_aim_line.width = 1.4
	_aim_line.default_color = Color(0.96, 0.24, 0.35, 0.65)
	_aim_line.visible = false
	_aim_line.z_index = -1
	add_child(_aim_line)

	_phase2_aura_light = PointLight2D.new()
	_phase2_aura_light.name = "Phase2CrimsonAura"
	_phase2_aura_light.texture = EffectsManager.get_radial_light_texture(128)
	_phase2_aura_light.texture_scale = 1.65
	_phase2_aura_light.color = Color(0.84, 0.72, 0.96, 1.0)
	_phase2_aura_light.energy = 0.95
	_phase2_aura_light.enabled = true
	add_child(_phase2_aura_light)

	_phase2_aura_particles = CPUParticles2D.new()
	_phase2_aura_particles.name = "Phase2AuraParticles"
	_phase2_aura_particles.emitting = false
	_phase2_aura_particles.amount = 14
	_phase2_aura_particles.lifetime = 0.65
	_phase2_aura_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_phase2_aura_particles.emission_rect_extents = Vector2(28.0, 30.0)
	_phase2_aura_particles.direction = Vector2(0.0, -1.0)
	_phase2_aura_particles.spread = 45.0
	_phase2_aura_particles.gravity = Vector2(0.0, -60.0)
	_phase2_aura_particles.initial_velocity_min = 25.0
	_phase2_aura_particles.initial_velocity_max = 55.0
	_phase2_aura_particles.scale_amount_min = 1.8
	_phase2_aura_particles.scale_amount_max = 3.2
	_phase2_aura_particles.color = Color(0.92, 0.20, 0.34, 0.78)
	_phase2_aura_particles.z_index = -1
	add_child(_phase2_aura_particles)


func set_arena_bounds(bounds: Rect2) -> void:
	_arena_bounds = bounds
	_has_arena_bounds = bounds.size.x > 32.0 and bounds.size.y > 32.0


func _resolve_arena_bounds() -> void:
	if _has_arena_bounds:
		return
	var arena := get_tree().get_first_node_in_group("boss_arena")
	if is_instance_valid(arena) and arena.has_method("get_arena_bounds"):
		set_arena_bounds(arena.call("get_arena_bounds") as Rect2)


func get_armor_value() -> float:
	return _light_armor.armor if is_instance_valid(_light_armor) else 0.0


func get_armor_max() -> float:
	return _light_armor.max_armor if is_instance_valid(_light_armor) else light_armor_max


func is_staggered() -> bool:
	return state == State.STAGGER


func reset_boss() -> void:
	if is_dead:
		return
	if _hurt_flash_tween != null and _hurt_flash_tween.is_running():
		_hurt_flash_tween.kill()

	global_position = _spawn_position
	velocity = Vector2.ZERO
	current_health = max_health
	phase = 1
	player = null
	is_hurt = false
	is_attacking = false
	is_casting = false
	souls_summoned = false

	_state_timer = 0.0
	_knockback_timer = 0.0
	_hurt_invuln_timer = 0.0
	_attack_cooldown_timer = 0.0
	_dash_cooldown_timer = 2.6
	_recharge_timer = veil_recharge_cooldown * 0.75
	_soul_reinforce_timer = soul_reinforce_cooldown
	_channel_disruption = 0.0
	_stagger_wobble = 0.0
	_phase_2_pending = false

	if is_instance_valid(_aim_line):
		_aim_line.visible = false
	if is_instance_valid(_phase2_aura_light):
		_phase2_aura_light.color = Color(0.84, 0.72, 0.96, 1.0)
		_phase2_aura_light.energy = 0.95
		_phase2_aura_light.texture_scale = 1.65
		_phase2_aura_light.enabled = true
	if is_instance_valid(_phase2_aura_particles):
		_phase2_aura_particles.emitting = false
	if AudioManager.has_method("set_music_pitch"):
		AudioManager.call("set_music_pitch", 1.0)
	if is_instance_valid(hitbox_ataque_shape):
		hitbox_ataque_shape.set_deferred("disabled", true)
	if is_instance_valid(_light_armor):
		_light_armor.set_base_modulate(Color.WHITE)
		_light_armor.reset_armor()
	_clear_active_souls()

	anim_sprite.position = _base_sprite_pos
	anim_sprite.rotation = 0.0
	anim_sprite.modulate = Color.WHITE
	anim_sprite.speed_scale = 1.0
	state = State.IDLE
	_play_anim("Idle")

	health_changed.emit(current_health, max_health)
	phase_changed.emit(phase)
	stagger_changed.emit(false)


func _clear_active_souls() -> void:
	for soul in get_tree().get_nodes_in_group("boss_souls"):
		if is_instance_valid(soul):
			soul.queue_free()


func _count_active_souls() -> int:
	var count: int = 0
	for soul in get_tree().get_nodes_in_group("boss_souls"):
		if is_instance_valid(soul) and soul.get("is_dead") != true:
			count += 1
	return count


func _on_light_armor_changed(current: float, max_val: float) -> void:
	armor_changed.emit(current, max_val)


func _on_light_armor_lit_changed(_is_lit: bool) -> void:
	# Light slows the Boss via LightArmor.get_movement_speed_scale() without freezing attacks.
	pass


func _on_boss_armor_broken() -> void:
	if is_dead:
		return
	EffectsManager.spawn_burst_particles(global_position, Color(1.0, 0.86, 0.34, 1.0), 26, 210.0, 140.0, 4.0)
	var duration: float = _light_armor.break_stagger_duration if is_instance_valid(_light_armor) else stagger_duration
	_enter_state(State.STAGGER, duration)


func _physics_process(delta: float) -> void:
	if is_dead or state == State.DEAD:
		return

	_resolve_arena_bounds()

	if _hurt_invuln_timer > 0.0:
		_hurt_invuln_timer = maxf(0.0, _hurt_invuln_timer - delta)
		is_hurt = _hurt_invuln_timer > 0.0

	if _attack_cooldown_timer > 0.0:
		_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)
	if _dash_cooldown_timer > 0.0:
		_dash_cooldown_timer = maxf(0.0, _dash_cooldown_timer - delta)

	var fight_active: bool = is_instance_valid(player) and player.get("is_dead") != true
	if fight_active:
		if _recharge_timer > 0.0:
			_recharge_timer = maxf(0.0, _recharge_timer - delta)
		if phase >= 2 and _soul_reinforce_timer > 0.0:
			_soul_reinforce_timer = maxf(0.0, _soul_reinforce_timer - delta)

	if phase >= 2:
		_update_phase2_ambient_fx(delta)

	if _knockback_timer > 0.0:
		_knockback_timer = maxf(0.0, _knockback_timer - delta)
		velocity = velocity.move_toward(Vector2.ZERO, 640.0 * delta)
		move_and_slide()
		_clamp_to_arena_bounds()
		return

	var light_speed_scale: float = _light_armor.get_movement_speed_scale() if is_instance_valid(_light_armor) else 1.0
	var phase_speed_mult: float = PHASE_2_SPEED_MULT if phase >= 2 else 1.0

	match state:
		State.IDLE:
			velocity = Vector2.ZERO
			_play_anim("Idle")
			if fight_active:
				_enter_state(State.CHASE)
		State.CHASE:
			_process_chase(delta, light_speed_scale, phase_speed_mult)
		State.MELEE_TELEGRAPH:
			_process_melee_telegraph(delta)
		State.MELEE_ATTACK:
			_process_melee_attack(delta)
		State.DASH_TELEGRAPH:
			_process_dash_telegraph(delta)
		State.DASH_CHARGE:
			_process_dash_charge(delta)
		State.RECHARGE_CHANNEL:
			_process_recharge_channel(delta)
		State.PHASE_TRANSITION:
			_process_phase_transition(delta)
		State.SUMMON_CAST:
			velocity = Vector2.ZERO
			if not anim_sprite.is_playing() or anim_sprite.animation != "Summon":
				var cd_mult: float = PHASE_2_COOLDOWN_MULT if phase >= 2 else 1.0
				_enter_state(State.RECOVER, 0.45 * cd_mult)
		State.STAGGER:
			_process_stagger(delta)
		State.RECOVER:
			_process_recover(delta)

	move_and_slide()
	_clamp_to_arena_bounds()


func _enter_state(new_state: State, duration: float = 0.0) -> void:
	if state == State.DEAD and new_state != State.DEAD:
		return
	var was_staggered: bool = (state == State.STAGGER)
	if debug_ai and state != new_state:
		print("[Boss] %s -> %s (phase=%d)" % [State.keys()[state], State.keys()[new_state], phase])

	# Cleanup previous state visuals & hitboxes
	hitbox_ataque_shape.disabled = true
	is_attacking = false
	is_casting = false
	if is_instance_valid(_aim_line):
		_aim_line.visible = false
	anim_sprite.position = _base_sprite_pos
	anim_sprite.rotation = 0.0
	anim_sprite.speed_scale = 1.0
	if _hurt_invuln_timer <= 0.0:
		anim_sprite.modulate = _get_phase_sprite_tint()

	state = new_state
	_state_timer = duration

	var now_staggered: bool = (state == State.STAGGER)
	if was_staggered != now_staggered:
		stagger_changed.emit(now_staggered)

	var cd_mult: float = PHASE_2_COOLDOWN_MULT if phase >= 2 else 1.0

	match state:
		State.IDLE:
			velocity = Vector2.ZERO
			_play_anim("Idle")
		State.CHASE:
			_play_anim("Idle", 1.15 if phase >= 2 else 1.0)
		State.MELEE_TELEGRAPH:
			velocity = Vector2.ZERO
			_state_timer = melee_telegraph_time * (0.82 if phase >= 2 else 1.0)
			_face_player()
			AudioManager.play_sfx("enemy_attack", -1.0, 0.07)
			EffectsManager.spawn_burst_particles(global_position, Color(1.0, 0.45, 0.32, 0.9), 8, 120.0, 80.0, 3.0)
			_play_anim("Idle", 0.5)
		State.MELEE_ATTACK:
			is_attacking = true
			_melee_first_hit_dealt = false
			_melee_second_hit_dealt = false
			velocity = Vector2.ZERO
			_face_player()
			_play_anim("Attack", 1.18 if phase >= 2 else 1.0)
		State.DASH_TELEGRAPH:
			velocity = Vector2.ZERO
			_state_timer = dash_telegraph_time * (0.82 if phase >= 2 else 1.0)
			_dash_hit_dealt = false
			_lock_dash_target()
			AudioManager.play_sfx("enemy_attack", 0.5, 0.04)
			EffectsManager.spawn_burst_particles(global_position, Color(0.95, 0.22, 0.36, 0.95), 14, 150.0, 60.0, 3.4)
			_play_anim("Idle", 0.45)
		State.DASH_CHARGE:
			is_attacking = true
			_state_timer = dash_duration
			_afterimage_timer = 0.0
			_dash_hit_dealt = false
			var spd: float = dash_speed * (1.16 if phase >= 2 else 1.0)
			velocity = _dash_direction * spd
			AudioManager.play_sfx("boss_slam", -2.0, 0.06)
			EffectsManager.shake(0.35, 0.20)
			_play_anim("Idle", 1.5)
		State.RECHARGE_CHANNEL:
			is_casting = true
			velocity = Vector2.ZERO
			_channel_disruption = 0.0
			_channel_sfx_timer = 0.0
			AudioManager.play_sfx("boss_summon", -2.0)
			EffectsManager.spawn_shockwave_ring(global_position, Color(0.55, 0.88, 1.0, 0.85), 165.0, 0.42)
			EffectsManager.spawn_shield_break_vfx(global_position + Vector2(0, -24), false)
			_play_anim("Skill1", 0.92)
		State.PHASE_TRANSITION:
			is_casting = true
			velocity = Vector2.ZERO
			_state_timer = 1.15
			_play_anim("Summon", 0.85)
		State.SUMMON_CAST:
			is_casting = true
			velocity = Vector2.ZERO
			_soul_reinforce_timer = soul_reinforce_cooldown * cd_mult
			AudioManager.play_sfx("boss_summon", 0.0)
			EffectsManager.spawn_shockwave_ring(global_position, Color(0.84, 0.36, 0.96, 0.88), 185.0, 0.38)
			EffectsManager.spawn_burst_particles(global_position, Color(0.88, 0.42, 0.95, 0.95), 18, 165.0, 60.0, 3.2)
			_play_anim("Summon", 1.0)
			_spawn_souls(2)
		State.STAGGER:
			velocity = Vector2.ZERO
			_stagger_wobble = 0.0
			_play_anim("Idle", 0.28)
		State.RECOVER:
			velocity = Vector2.ZERO
			_play_anim("Idle", 0.85)
		State.DEAD:
			is_dead = true
			velocity = Vector2.ZERO


func _process_chase(_delta: float, light_speed_scale: float, phase_speed_mult: float) -> void:
	if not is_instance_valid(player) or player.get("is_dead") == true:
		_enter_state(State.IDLE)
		return

	var cd_mult: float = PHASE_2_COOLDOWN_MULT if phase >= 2 else 1.0
	var to_player: Vector2 = player.global_position - global_position
	var dist: float = to_player.length()
	_face_player()

	# Priority 1: Periodic veil armor recharge when broken or below 50%
	var needs_recharge: bool = is_instance_valid(_light_armor) and (
		_light_armor.is_broken or _light_armor.armor < _light_armor.max_armor * 0.5
	)
	if _recharge_timer <= 0.0 and needs_recharge:
		_recharge_timer = veil_recharge_cooldown * cd_mult
		_enter_state(State.RECHARGE_CHANNEL)
		return

	# Priority 2: Phase 2 soul reinforcement when fewer than max_active_souls are alive
	if phase >= 2 and _soul_reinforce_timer <= 0.0 and _count_active_souls() < max_active_souls:
		_enter_state(State.SUMMON_CAST)
		return

	# Priority 3: Continuous melee check (fixes original body_entered-only bug!)
	if _attack_cooldown_timer <= 0.0 and (dist <= melee_range or _is_player_in_detect_area()):
		_enter_state(State.MELEE_TELEGRAPH)
		return

	# Priority 4: Mid-range Dash Charge ("Investida Sombria")
	if _dash_cooldown_timer <= 0.0 and dist >= dash_min_range and dist <= dash_max_range:
		_enter_state(State.DASH_TELEGRAPH)
		return

	# Move toward player while respecting flashlight slow
	if dist > 68.0:
		velocity = to_player.normalized() * (speed * phase_speed_mult * light_speed_scale)
	else:
		velocity = Vector2.ZERO

	_play_anim("Idle", (1.18 if phase >= 2 else 1.0) * lerpf(0.75, 1.0, light_speed_scale))


func _process_melee_telegraph(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_timer -= delta
	_face_player()

	var total: float = melee_telegraph_time * (0.82 if phase >= 2 else 1.0)
	var progress: float = 1.0 - clampf(_state_timer / maxf(total, 0.01), 0.0, 1.0)
	var pulse: float = 0.5 + 0.5 * sin(progress * PI * 3.0)
	anim_sprite.modulate = Color(1.55 + 0.45 * pulse, 0.65, 0.42, 1.0)
	anim_sprite.rotation = (1.0 if anim_sprite.flip_h else -1.0) * deg_to_rad(8.0 * progress)

	if _state_timer <= 0.0:
		_enter_state(State.MELEE_ATTACK)


func _process_melee_attack(_delta: float) -> void:
	var f: int = anim_sprite.frame
	var in_first_swing: bool = (anim_sprite.animation == "Attack" and (f == 2 or f == 3))
	var in_second_swing: bool = (anim_sprite.animation == "Attack" and (f == 9 or f == 10))
	var active: bool = in_first_swing or in_second_swing

	hitbox_ataque_shape.disabled = not active
	if active:
		# Subtle forward drift during slash frames
		var face_dir: float = -1.0 if anim_sprite.flip_h else 1.0
		velocity = Vector2(face_dir * 75.0, 0.0)
		_check_overlapping_melee_hit(in_first_swing)
	else:
		velocity = Vector2.ZERO

	if not anim_sprite.is_playing() or anim_sprite.animation != "Attack":
		var cd_mult: float = PHASE_2_COOLDOWN_MULT if phase >= 2 else 1.0
		_attack_cooldown_timer = attack_cooldown_time * cd_mult
		_enter_state(State.RECOVER, 0.55 * cd_mult)


func _process_dash_telegraph(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_timer -= delta

	var total: float = dash_telegraph_time * (0.82 if phase >= 2 else 1.0)
	var progress: float = 1.0 - clampf(_state_timer / maxf(total, 0.01), 0.0, 1.0)
	var pulse: float = 0.5 + 0.5 * sin(progress * PI * 4.0)

	# Keep tracking during first half of telegraph, then lock cleanly so player can dodge!
	if _state_timer > total * 0.42:
		_lock_dash_target()

	anim_sprite.modulate = Color(1.75 + 0.45 * pulse, 0.35, 0.45, 1.0)
	anim_sprite.position = _base_sprite_pos + Vector2(sin(progress * 42.0) * 1.4, cos(progress * 38.0) * 0.8)

	if is_instance_valid(_aim_line):
		_aim_line.visible = true
		_aim_line.clear_points()
		_aim_line.add_point(Vector2.ZERO)
		_aim_line.add_point(to_local(_dash_target_pos))
		_aim_line.default_color = Color(1.0, 0.22, 0.34, 0.35 + 0.5 * pulse)

	if _state_timer <= 0.0:
		_enter_state(State.DASH_CHARGE)


func _process_dash_charge(delta: float) -> void:
	_state_timer -= delta
	var spd: float = dash_speed * (1.16 if phase >= 2 else 1.0)
	velocity = _dash_direction * spd
	anim_sprite.modulate = Color(1.5, 0.42, 0.52, 1.0)

	_afterimage_timer -= delta
	if _afterimage_timer <= 0.0:
		_afterimage_timer = 0.055
		_spawn_dash_afterimage()
		EffectsManager.spawn_burst_particles(global_position, Color(0.65, 0.14, 0.32, 0.85), 4, 90.0, 40.0, 3.0)

	# Contact hit check during charge
	if not _dash_hit_dealt and is_instance_valid(player) and player.get("is_dead") != true:
		if global_position.distance_to(player.global_position) <= 68.0:
			if player.has_method("damage"):
				player.damage(global_position, self)
				_dash_hit_dealt = true
				EffectsManager.shake(0.35, 0.22)

	var reached_edge: bool = false
	if _has_arena_bounds:
		var margin_rect := _get_clamped_bounds()
		if (
			(global_position.x <= margin_rect.position.x + 8.0 and _dash_direction.x < 0.0)
			or (global_position.x >= margin_rect.end.x - 8.0 and _dash_direction.x > 0.0)
			or (global_position.y <= margin_rect.position.y + 8.0 and _dash_direction.y < 0.0)
			or (global_position.y >= margin_rect.end.y - 8.0 and _dash_direction.y > 0.0)
		):
			reached_edge = true

	if _state_timer <= 0.0 or reached_edge or global_position.distance_to(_dash_target_pos) <= 32.0:
		var cd_mult: float = PHASE_2_COOLDOWN_MULT if phase >= 2 else 1.0
		_dash_cooldown_timer = dash_cooldown_time * cd_mult
		AudioManager.play_sfx("boss_slam", -1.0, 0.08)
		EffectsManager.shake(0.35, 0.20)
		EffectsManager.spawn_burst_particles(global_position, Color(0.85, 0.25, 0.42, 0.9), 14, 165.0, 120.0, 3.5)
		_enter_state(State.RECOVER, 0.72 * cd_mult)


func _process_recharge_channel(delta: float) -> void:
	velocity = Vector2.ZERO
	var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.018)
	anim_sprite.modulate = Color(0.7 + 0.3 * pulse, 1.35 + 0.45 * pulse, 1.85 + 0.35 * pulse, 1.0)

	# Counterplay: shining the flashlight during channel disrupts recharge!
	if is_instance_valid(_light_armor) and _light_armor.is_lit():
		_channel_disruption = minf(0.80, _channel_disruption + delta * 0.55 * GameState.get_lantern_drain_multiplier())
		_channel_sfx_timer -= delta
		if _channel_sfx_timer <= 0.0:
			_channel_sfx_timer = 0.25
			EffectsManager.spawn_burst_particles(global_position, Color(0.55, 0.95, 1.0, 0.9), 6, 130.0, 80.0, 2.8)

	if not anim_sprite.is_playing() or anim_sprite.animation != "Skill1":
		_finish_recharge_channel()


func _finish_recharge_channel() -> void:
	var recharge_fraction: float = clampf(1.0 - _channel_disruption, 0.25, 1.0)
	if is_instance_valid(_light_armor):
		_light_armor.recharge_armor(recharge_fraction)

	EffectsManager.spawn_shield_break_vfx(global_position + Vector2(0, -24), false)
	EffectsManager.spawn_burst_particles(global_position, Color(0.50, 0.92, 1.0, 0.95), 20, 170.0, 110.0, 3.6)
	var cd_mult: float = PHASE_2_COOLDOWN_MULT if phase >= 2 else 1.0
	_enter_state(State.RECOVER, 0.45 * cd_mult)


func _process_phase_transition(delta: float) -> void:
	velocity = Vector2.ZERO
	_state_timer -= delta
	var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.025)
	anim_sprite.modulate = Color(1.65 + 0.5 * pulse, 0.45, 0.55, 1.0)
	if _state_timer <= 0.0:
		_enter_state(State.CHASE)


func _process_stagger(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 420.0 * delta)
	_state_timer -= delta
	_stagger_wobble += delta
	anim_sprite.rotation = sin(_stagger_wobble * 20.0) * deg_to_rad(8.0)
	anim_sprite.position = _base_sprite_pos + Vector2(sin(_stagger_wobble * 32.0) * 1.4, 0.0)
	if _hurt_invuln_timer <= 0.0:
		anim_sprite.modulate = Color(1.28, 1.15, 0.72, 1.0)

	if _state_timer <= 0.0:
		if _phase_2_pending and phase == 1:
			_phase_2_pending = false
			_trigger_phase_2()
		else:
			_enter_state(State.CHASE)


func _process_recover(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, 520.0 * delta)
	_state_timer -= delta
	if _state_timer <= 0.0:
		_enter_state(State.CHASE)


func _trigger_phase_2() -> void:
	if phase >= 2:
		return
	phase = 2
	_phase_2_pending = false
	souls_summoned = true
	phase_changed.emit(2)

	AudioManager.play_sfx("boss_roar", 2.0, 0.03)
	if AudioManager.has_method("set_music_pitch"):
		AudioManager.call("set_music_pitch", 1.05)
	EffectsManager.hitstop(0.075, 0.08)
	EffectsManager.shake(0.65, 0.45)
	EffectsManager.flash_screen(Color(0.55, 0.08, 0.2, 0.35), 0.35)
	if EffectsManager.has_method("spawn_shockwave_ring"):
		EffectsManager.call("spawn_shockwave_ring", global_position, Color(0.95, 0.22, 0.38, 0.9), 220.0, 0.45)
	GameState.emit_toast("GUARDIÃO DO VÉU", "Fase II — Fúria do Véu Despertada!", Color(0.95, 0.32, 0.42))
	EffectsManager.spawn_burst_particles(global_position, Color(0.95, 0.18, 0.34, 1.0), 36, 240.0, 120.0, 4.4)

	if is_instance_valid(_phase2_aura_light):
		_phase2_aura_light.color = Color(1.0, 0.22, 0.34, 1.0)
		_phase2_aura_light.texture_scale = 2.1
		_phase2_aura_light.energy = 1.55
		_phase2_aura_light.enabled = true
	if is_instance_valid(_phase2_aura_particles):
		_phase2_aura_particles.emitting = true
	if is_instance_valid(_light_armor):
		_light_armor.set_base_modulate(_get_phase_sprite_tint())

	_soul_reinforce_timer = soul_reinforce_cooldown * PHASE_2_COOLDOWN_MULT
	_enter_state(State.PHASE_TRANSITION)
	_spawn_souls(2)


func _spawn_souls(count: int) -> void:
	if soul_scene == null or not is_inside_tree():
		return
	var offsets: Array[Vector2] = [Vector2(-95.0, -55.0), Vector2(95.0, -55.0), Vector2(0.0, -90.0)]
	var spawned: int = 0
	for offset: Vector2 in offsets:
		if spawned >= count:
			break
		if _count_active_souls() >= max_active_souls:
			break
		var soul := soul_scene.instantiate() as Node2D
		var spawn_pos: Vector2 = global_position + offset
		if _has_arena_bounds:
			var clamped := _get_clamped_bounds()
			spawn_pos.x = clampf(spawn_pos.x, clamped.position.x, clamped.end.x)
			spawn_pos.y = clampf(spawn_pos.y, clamped.position.y, clamped.end.y)
		soul.global_position = spawn_pos
		get_tree().current_scene.add_child(soul)
		spawned += 1


func _update_phase2_ambient_fx(_delta: float) -> void:
	if is_instance_valid(_phase2_aura_light) and _phase2_aura_light.enabled:
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		_phase2_aura_light.energy = 0.95 + pulse * 0.45


func _lock_dash_target() -> void:
	if not is_instance_valid(player):
		return
	var to_player: Vector2 = player.global_position - global_position
	if to_player.length_squared() < 1.0:
		return
	_dash_direction = to_player.normalized()
	_face_direction_x(_dash_direction.x)
	var overshoot_dist: float = clampf(to_player.length() + 120.0, 220.0, 480.0)
	_dash_target_pos = global_position + _dash_direction * overshoot_dist
	if _has_arena_bounds:
		var clamped := _get_clamped_bounds()
		_dash_target_pos.x = clampf(_dash_target_pos.x, clamped.position.x, clamped.end.x)
		_dash_target_pos.y = clampf(_dash_target_pos.y, clamped.position.y, clamped.end.y)


func _spawn_dash_afterimage() -> void:
	if not is_inside_tree() or not is_instance_valid(anim_sprite) or anim_sprite.sprite_frames == null:
		return
	var tex := anim_sprite.sprite_frames.get_frame_texture(anim_sprite.animation, anim_sprite.frame)
	if tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.flip_h = anim_sprite.flip_h
	ghost.global_position = anim_sprite.global_position
	ghost.global_scale = anim_sprite.global_scale
	ghost.modulate = Color(0.85, 0.18, 0.32, 0.55)
	get_tree().current_scene.add_child(ghost)
	var tw := ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.24)
	tw.tween_callback(ghost.queue_free)


func _face_player() -> void:
	if not is_instance_valid(player):
		return
	var dx: float = player.global_position.x - global_position.x
	if absf(dx) > 6.0:
		_face_direction_x(dx)


func _face_direction_x(dx: float) -> void:
	if dx < 0.0:
		anim_sprite.flip_h = true
		area_ataque_detect.scale.x = -1.0
		hitbox_ataque.scale.x = -1.0
	elif dx > 0.0:
		anim_sprite.flip_h = false
		area_ataque_detect.scale.x = 1.0
		hitbox_ataque.scale.x = 1.0


func _is_player_in_detect_area() -> bool:
	if not is_instance_valid(area_ataque_detect):
		return false
	for body in area_ataque_detect.get_overlapping_bodies():
		if body.is_in_group("player"):
			return true
	return false


func _check_overlapping_melee_hit(is_first_swing: bool) -> void:
	if is_first_swing and _melee_first_hit_dealt:
		return
	if not is_first_swing and _melee_second_hit_dealt:
		return
	for body in hitbox_ataque.get_overlapping_bodies():
		if body.is_in_group("player") and body.has_method("damage"):
			body.damage(global_position, self)
			if is_first_swing:
				_melee_first_hit_dealt = true
			else:
				_melee_second_hit_dealt = true
			return


func on_parried(parry_source_pos: Vector2) -> void:
	if is_dead or state == State.DEAD:
		return
	var push_dir: float = signf(global_position.x - parry_source_pos.x)
	if push_dir == 0.0:
		push_dir = 1.0 if anim_sprite.flip_h else -1.0
	velocity.x = push_dir * (KNOCKBACK_H * 1.15)
	velocity.y = KNOCKBACK_V * 0.5
	_knockback_timer = KNOCKBACK_DURATION * 1.25
	EffectsManager.spawn_burst_particles(global_position, Color(0.92, 0.96, 1.0, 0.95), 14, 175.0, 120.0, 3.0)
	if is_instance_valid(_light_armor) and _light_armor.is_intact():
		_light_armor.armor = maxf(0.0, _light_armor.armor - 0.85)
		armor_changed.emit(_light_armor.armor, _light_armor.max_armor)
		if _light_armor.armor <= 0.0:
			_light_armor.call("_break_armor")


func play_intro_roar() -> void:
	if is_dead or state == State.DEAD:
		return
	_face_direction_x(-1.0)
	if _has_anim("Summon"):
		_play_anim("Summon", 0.9)
	EffectsManager.spawn_burst_particles(global_position, Color(0.95, 0.22, 0.34, 0.95), 24, 200.0, 90.0, 3.6)


func _get_clamped_bounds() -> Rect2:
	# Keep Boss safely inside walls and above the spike pit floor
	var left: float = _arena_bounds.position.x + 64.0
	var right: float = _arena_bounds.end.x - 64.0
	var top: float = _arena_bounds.position.y + 52.0
	var bottom: float = _arena_bounds.end.y - 76.0
	return Rect2(Vector2(left, top), Vector2(maxf(16.0, right - left), maxf(16.0, bottom - top)))


func _clamp_to_arena_bounds() -> void:
	if not _has_arena_bounds:
		return
	var clamped := _get_clamped_bounds()
	global_position.x = clampf(global_position.x, clamped.position.x, clamped.end.x)
	global_position.y = clampf(global_position.y, clamped.position.y, clamped.end.y)


func _get_phase_sprite_tint() -> Color:
	return Color(1.16, 0.84, 0.88, 1.0) if phase >= 2 else Color.WHITE


func damage(amount: int = 1, damage_source_position: Vector2 = Vector2.ZERO) -> void:
	if is_dead or state == State.DEAD or _hurt_invuln_timer > 0.0:
		return

	if _light_armor != null and _light_armor.is_intact():
		_light_armor.on_blocked_attack()
		return

	var staggered_bonus: bool = is_staggered()
	var final_damage: int = int(ceil(float(amount) * STAGGER_DAMAGE_MULT)) if staggered_bonus else amount
	current_health = maxi(0, current_health - final_damage)
	health_changed.emit(current_health, max_health)

	_hurt_invuln_timer = HURT_INVULN_DURATION
	is_hurt = true

	GameState.register_combat_hit(1)

	var dmg_col := Color(1.0, 0.88, 0.32) if staggered_bonus else Color(1.0, 0.78, 0.72)
	var dmg_text := "-%d!" % final_damage if staggered_bonus else "-%d" % final_damage
	EffectsManager.spawn_floating_text(global_position + Vector2(0, -56), dmg_text, dmg_col, 1.25 if staggered_bonus else 1.08)
	EffectsManager.spawn_burst_particles(
		global_position,
		Color(1.0, 0.86, 0.32, 0.95) if staggered_bonus else Color(0.95, 0.35, 0.45, 0.95),
		16 if staggered_bonus else 10,
		170.0,
		150.0,
		3.2
	)
	_play_hurt_flash()

	# Disrupt recharge channel when damaged during Skill1
	if state == State.RECHARGE_CHANNEL:
		_channel_disruption = minf(0.80, _channel_disruption + 0.35)
		EffectsManager.spawn_shield_break_vfx(global_position + Vector2(0, -24), false)

	if current_health <= 0:
		die()
		return

	# Trigger Phase 2 at <= 55% HP (defer while staggered so player keeps their punish window)
	if phase == 1 and current_health <= int(ceil(float(max_health) * PHASE_2_HP_RATIO)):
		if state == State.STAGGER:
			_phase_2_pending = true
		else:
			_trigger_phase_2()
			return

	# Light arena-clamped knockback when not mid-charge/transition
	if damage_source_position != Vector2.ZERO and state not in [State.DASH_CHARGE, State.PHASE_TRANSITION, State.RECHARGE_CHANNEL]:
		var dir: Vector2 = global_position - damage_source_position
		velocity.x = signf(dir.x if absf(dir.x) > 0.1 else 1.0) * KNOCKBACK_H
		velocity.y = KNOCKBACK_V
		_knockback_timer = KNOCKBACK_DURATION


func _play_hurt_flash() -> void:
	if not is_inside_tree() or not is_instance_valid(anim_sprite):
		return
	if _hurt_flash_tween != null and _hurt_flash_tween.is_running():
		_hurt_flash_tween.kill()
	anim_sprite.modulate = Color(2.2, 0.85, 0.85, 1.0)
	_hurt_flash_tween = create_tween()
	_hurt_flash_tween.tween_property(anim_sprite, "modulate", _get_phase_sprite_tint(), 0.16)


func die() -> void:
	if is_dead:
		return
	_enter_state(State.DEAD)

	GameState.register_enemy_defeated(10)
	AudioManager.play_sfx("boss_death")
	if AudioManager.has_method("set_music_pitch"):
		AudioManager.call("set_music_pitch", 1.0)
	EffectsManager.hitstop(0.08, 0.06)
	EffectsManager.shake(0.70, 0.55)
	EffectsManager.flash_screen(Color(0.85, 0.92, 1.0, 0.35), 0.35)
	EffectsManager.spawn_burst_particles(global_position, Color(0.65, 0.95, 1.0, 1.0), 34, 240.0, 140.0, 4.5)
	EffectsManager.spawn_burst_particles(global_position, Color(0.95, 0.25, 0.42, 0.95), 24, 190.0, 100.0, 3.8)
	_clear_active_souls()

	if is_instance_valid(_phase2_aura_light):
		_phase2_aura_light.enabled = false
	if is_instance_valid(_phase2_aura_particles):
		_phase2_aura_particles.emitting = false
	if is_instance_valid(_aim_line):
		_aim_line.visible = false
	hitbox_ataque_shape.set_deferred("disabled", true)
	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)
	if is_instance_valid(_light_armor):
		_light_armor.queue_free()
	if is_instance_valid(_contact_shadow):
		_contact_shadow.set_physics_process(false)
		_contact_shadow.visible = false

	var arena := get_tree().get_first_node_in_group("boss_arena")
	if not is_instance_valid(arena):
		arena = get_tree().current_scene.find_child("ArenaBoss", true, false)
	if is_instance_valid(arena) and arena.has_method("encerrar_arena"):
		arena.encerrar_arena()

	defeated.emit()
	if _has_anim("Death"):
		anim_sprite.play("Death")
	else:
		_show_victory_screen()
		call_deferred("queue_free")


func _show_victory_screen() -> void:
	if not ResourceLoader.exists(VICTORY_SCREEN_PATH):
		return
	var packed := load(VICTORY_SCREEN_PATH) as PackedScene
	if packed and get_tree().root.get_node_or_null("VictoryScreen") == null:
		var screen := packed.instantiate()
		screen.name = "VictoryScreen"
		get_tree().root.add_child(screen)


func _on_area_ataque_detect_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		player = body as CharacterBody2D
		if state == State.CHASE and _attack_cooldown_timer <= 0.0:
			_enter_state(State.MELEE_TELEGRAPH)


func _on_hitbox_ataque_body_entered(body: Node2D) -> void:
	if is_dead or state != State.MELEE_ATTACK:
		return
	if body.is_in_group("player") and body.has_method("damage"):
		var f: int = anim_sprite.frame
		var in_first: bool = (f == 2 or f == 3)
		var in_second: bool = (f == 9 or f == 10)
		if in_first and not _melee_first_hit_dealt:
			_melee_first_hit_dealt = true
			body.damage(global_position, self)
		elif in_second and not _melee_second_hit_dealt:
			_melee_second_hit_dealt = true
			body.damage(global_position, self)


func _on_animation_finished() -> void:
	var cd_mult: float = PHASE_2_COOLDOWN_MULT if phase >= 2 else 1.0
	match anim_sprite.animation:
		"Attack":
			if state == State.MELEE_ATTACK:
				_attack_cooldown_timer = attack_cooldown_time * cd_mult
				_enter_state(State.RECOVER, 0.55 * cd_mult)
		"Skill1":
			if state == State.RECHARGE_CHANNEL:
				_finish_recharge_channel()
		"Summon":
			if state == State.SUMMON_CAST:
				_enter_state(State.RECOVER, 0.45 * cd_mult)
		"Death":
			_show_victory_screen()
			call_deferred("queue_free")


func _has_anim(anim_name: String) -> bool:
	return is_instance_valid(anim_sprite) and anim_sprite.sprite_frames != null and anim_sprite.sprite_frames.has_animation(anim_name)


func _play_anim(anim_name: String, speed_scale_val: float = 1.0) -> void:
	if not _has_anim(anim_name):
		return
	anim_sprite.speed_scale = speed_scale_val
	if anim_sprite.animation != anim_name or not anim_sprite.is_playing():
		anim_sprite.play(anim_name)
