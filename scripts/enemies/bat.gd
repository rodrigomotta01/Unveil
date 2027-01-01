extends CharacterBody2D

## Aerial ambusher with deterministic FSM, LOS wake perception,
## 3-ray obstacle-avoidance steering, predictive telegraphed swoops,
## and LightArmor break stagger windows.

enum State {
	SLEEP,
	WAKING,
	CHASE,
	TELEGRAPH,
	SWOOP,
	RECOVER,
	STAGGER,
	HURT,
	DEAD,
}

@export_group("Combat & Movement")
@export var max_health: int = 1
@export var speed: float = 106.0
@export var steering_accel: float = 400.0
@export var detection_range: float = 215.0
@export var swoop_trigger_range: float = 105.0
@export var swoop_speed: float = 235.0
@export var swoop_duration: float = 0.36
@export var telegraph_duration: float = 0.35
@export var recover_duration: float = 0.72
@export var attack_cooldown: float = 1.35

@export_group("Light Armor")
@export var has_light_armor: bool = true
@export_range(0.1, 999.0, 0.1) var light_armor_max: float = 1.0
@export_range(0.0, 999.0, 0.1) var light_armor_drain_per_second: float = 1.2
@export var light_armor_full_stun: bool = false
@export_range(0.0, 1.0, 0.01) var light_armor_slow_factor: float = 0.25
@export_range(0.0, 5.0, 0.05) var break_stagger_duration: float = 1.1

@export_group("Debug")
@export var debug_ai: bool = false

const KNOCKBACK_SPEED: float = 280.0
const KNOCKBACK_DURATION: float = 0.18
const TERRAIN_LAYER_MASK: int = 1

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hit_area: Area2D = $HitArea

var current_health: int = 1
var state: State = State.SLEEP
var is_dead: bool = false
var is_hurt: bool = false

var _player: CharacterBody2D = null
var _light_armor: LightArmor = null
var _contact_shadow: ContactShadow = null
var _stunned_by_light: bool = false
var _state_timer: float = 0.0
var _attack_timer: float = 0.0
var _knockback_timer: float = 0.0
var _hurt_failsafe_timer: float = 0.0
var _bob_time: float = 0.0
var _stagger_wobble: float = 0.0
var _dealt_swoop_damage: bool = false
var _swoop_direction: Vector2 = Vector2.RIGHT
var _swoop_trail_timer: float = 0.0
var _perch_position: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group("Enemies")
	_perch_position = global_position
	current_health = max_health
	_bob_time = randf() * TAU
	_setup_light_armor()
	_contact_shadow = ContactShadow.attach_dynamic(self, 28.0, 8.0, 10.0, 0.48, 280.0)

	anim_sprite.animation_finished.connect(_on_animation_finished)
	if is_instance_valid(hit_area):
		hit_area.body_entered.connect(_on_hit_area_body_entered)

	_play_anim("Sleep")


func _setup_light_armor() -> void:
	if not has_light_armor:
		return
	var armor := LightArmor.new()
	armor.max_armor = light_armor_max
	armor.drain_per_second = light_armor_drain_per_second
	armor.full_stun_under_light = light_armor_full_stun
	armor.light_slow_factor = light_armor_slow_factor
	armor.break_stagger_duration = break_stagger_duration
	armor.bar_offset = Vector2(0, -28)
	armor.lit_changed.connect(_on_light_armor_lit_changed)
	armor.armor_broken.connect(_on_light_armor_broken)
	add_child(armor)
	_light_armor = armor


func _on_light_armor_lit_changed(is_lit: bool) -> void:
	if state == State.DEAD:
		return
	_stunned_by_light = _light_armor != null and _light_armor.is_fully_stunned()
	if is_lit and state == State.SLEEP:
		_wake_up()
	if _stunned_by_light and state in [State.TELEGRAPH, State.SWOOP]:
		_reset_visuals()
		_enter_state(State.CHASE)
	anim_sprite.speed_scale = 1.85 if _stunned_by_light else 1.0


func _on_light_armor_broken() -> void:
	if state == State.DEAD:
		return
	_stunned_by_light = false
	anim_sprite.speed_scale = 1.0
	var stagger_time: float = _light_armor.break_stagger_duration if is_instance_valid(_light_armor) else break_stagger_duration
	_enter_state(State.STAGGER, stagger_time)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)

	_acquire_player_ref()

	if _knockback_timer > 0.0:
		_knockback_timer -= delta
		velocity = velocity.move_toward(Vector2.ZERO, 920.0 * delta)
		move_and_slide()
		return

	if _stunned_by_light and state != State.SLEEP and state != State.WAKING:
		velocity = velocity.move_toward(Vector2.ZERO, 650.0 * delta)
		_play_anim("Idle", 1.85)
		move_and_slide()
		return

	var light_speed_scale: float = _light_armor.get_movement_speed_scale() if is_instance_valid(_light_armor) else 1.0

	match state:
		State.SLEEP:
			_process_sleep()
			return
		State.WAKING:
			velocity = Vector2.ZERO
		State.CHASE:
			_process_chase(delta, light_speed_scale)
		State.TELEGRAPH:
			_process_telegraph(delta)
		State.SWOOP:
			_process_swoop(delta)
		State.RECOVER:
			_process_recover(delta)
		State.STAGGER:
			_process_stagger(delta)
		State.HURT:
			velocity = velocity.move_toward(Vector2.ZERO, 620.0 * delta)
			_hurt_failsafe_timer -= delta
			if _hurt_failsafe_timer <= 0.0:
				_enter_state(State.CHASE)

	move_and_slide()


func _enter_state(new_state: State, duration: float = 0.0) -> void:
	if state == State.DEAD and new_state != State.DEAD:
		return
	if debug_ai and state != new_state:
		print("[Bat:%s] %s -> %s" % [name, State.keys()[state], State.keys()[new_state]])

	_reset_visuals()
	is_hurt = false
	state = new_state
	_state_timer = duration

	match state:
		State.SLEEP:
			velocity = Vector2.ZERO
			_play_anim("Sleep")
		State.WAKING:
			velocity = Vector2.ZERO
			_play_anim("Wake up")
			EffectsManager.spawn_floating_text(global_position + Vector2(0, -30), "!", Color(1.0, 0.72, 0.32), 1.0)
		State.CHASE:
			_play_anim("Idle")
		State.TELEGRAPH:
			_dealt_swoop_damage = false
			_lock_swoop_direction()
			AudioManager.play_sfx("enemy_attack", -3.0, 0.12)
			_play_anim("Idle", 1.6)
		State.SWOOP:
			_dealt_swoop_damage = false
			_swoop_trail_timer = 0.0
			velocity = _swoop_direction * swoop_speed
			anim_sprite.flip_h = _swoop_direction.x < 0.0
			_play_anim("Attack", 1.25)
		State.RECOVER:
			_attack_timer = attack_cooldown
			_play_anim("Idle", 0.9)
		State.STAGGER:
			_stagger_wobble = 0.0
			_play_anim("Hurt", 0.35)
		State.HURT:
			is_hurt = true
			_hurt_failsafe_timer = 0.55
			_play_anim("Hurt")
		State.DEAD:
			is_dead = true
			velocity = Vector2.ZERO


func _process_sleep() -> void:
	velocity = Vector2.ZERO
	global_position = _perch_position
	if not _is_player_valid():
		return
	if global_position.distance_to(_player.global_position) <= detection_range:
		if _has_line_of_sight_to_player():
			_wake_up()


func _process_chase(delta: float, speed_scale: float) -> void:
	_bob_time += delta * 5.8
	if not _is_player_valid():
		velocity = velocity.move_toward(Vector2(0.0, sin(_bob_time) * 18.0), steering_accel * delta)
		_play_anim("Idle")
		return

	var to_player: Vector2 = _player.global_position - global_position
	var dist: float = to_player.length()

	if dist <= swoop_trigger_range and _attack_timer <= 0.0 and _has_line_of_sight_to_player():
		_enter_state(State.TELEGRAPH, telegraph_duration)
		return

	# Aim slightly above player while approaching, with smooth obstacle avoidance steering
	var aim_pos: Vector2 = _player.global_position + Vector2(0.0, -24.0)
	var desired_dir: Vector2 = (aim_pos - global_position).normalized()
	var steered_dir: Vector2 = _apply_obstacle_avoidance(desired_dir)
	var desired_vel: Vector2 = steered_dir * (speed * speed_scale) + Vector2(0.0, sin(_bob_time) * 26.0)
	velocity = velocity.move_toward(desired_vel, steering_accel * delta)

	if absf(to_player.x) > 4.0:
		anim_sprite.flip_h = to_player.x < 0.0
	_play_anim("Idle", maxf(0.6, speed_scale))


func _process_telegraph(delta: float) -> void:
	_state_timer -= delta
	var progress: float = 1.0 - clampf(_state_timer / maxf(telegraph_duration, 0.01), 0.0, 1.0)

	# Brief pull-back/up coil before diving
	var retreat_dir: Vector2 = (-_swoop_direction + Vector2(0.0, -0.45)).normalized()
	velocity = velocity.move_toward(retreat_dir * 68.0, 520.0 * delta)

	# Crimson telegraph glow + slight lean
	var pulse: float = 0.5 + 0.5 * sin(progress * PI * 3.0)
	anim_sprite.modulate = Color(1.55 + 0.45 * pulse, 0.42, 0.48, 1.0)
	anim_sprite.rotation = (-1.0 if _swoop_direction.x >= 0.0 else 1.0) * deg_to_rad(14.0 * progress)

	if _is_player_valid() and _state_timer > telegraph_duration * 0.35:
		_lock_swoop_direction()

	if _state_timer <= 0.0:
		_enter_state(State.SWOOP, swoop_duration)


func _process_swoop(delta: float) -> void:
	_state_timer -= delta
	velocity = _swoop_direction * swoop_speed
	anim_sprite.modulate = Color(1.35, 0.65, 0.72, 1.0)

	_swoop_trail_timer -= delta
	if _swoop_trail_timer <= 0.0:
		_swoop_trail_timer = 0.06
		EffectsManager.spawn_burst_particles(global_position, Color(0.62, 0.25, 0.52, 0.8), 3, 45.0, 20.0, 2.2)

	if not _dealt_swoop_damage:
		_try_damage_overlapping_player()

	# End swoop if timer expires or if bat hits solid terrain
	if _state_timer <= 0.0 or is_on_wall() or is_on_floor() or is_on_ceiling():
		_enter_state(State.RECOVER, recover_duration)


func _process_recover(delta: float) -> void:
	_state_timer -= delta
	# Gentle upward recovery drift so player gets a fair punish window
	var recover_target := Vector2(velocity.x * 0.35, -32.0)
	velocity = velocity.move_toward(recover_target, 420.0 * delta)
	if _state_timer <= 0.0:
		_enter_state(State.CHASE)


func _process_stagger(delta: float) -> void:
	_state_timer -= delta
	_stagger_wobble += delta
	velocity = velocity.move_toward(Vector2(sin(_stagger_wobble * 16.0) * 28.0, 18.0), 340.0 * delta)
	anim_sprite.rotation = sin(_stagger_wobble * 24.0) * deg_to_rad(14.0)
	anim_sprite.modulate = Color(1.18, 1.12, 0.78, 1.0)
	if _state_timer <= 0.0:
		_enter_state(State.CHASE)


func _apply_obstacle_avoidance(desired_dir: Vector2) -> Vector2:
	if desired_dir.length_squared() < 0.001:
		return desired_dir

	var space := get_world_2d().direct_space_state
	var avoid_force := Vector2.ZERO
	var feelers: Array[Dictionary] = [
		{"angle": 0.0, "dist": 46.0, "weight": 1.35},
		{"angle": deg_to_rad(36.0), "dist": 36.0, "weight": 0.9},
		{"angle": deg_to_rad(-36.0), "dist": 36.0, "weight": 0.9},
	]

	for feeler in feelers:
		var ray_dir: Vector2 = desired_dir.rotated(float(feeler["angle"]))
		var ray_dist: float = float(feeler["dist"])
		var params := PhysicsRayQueryParameters2D.create(
			global_position,
			global_position + ray_dir * ray_dist,
			TERRAIN_LAYER_MASK
		)
		params.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(params)
		if not hit.is_empty():
			var hit_pos: Vector2 = hit["position"]
			var normal: Vector2 = hit["normal"]
			var proximity: float = 1.0 - clampf(global_position.distance_to(hit_pos) / ray_dist, 0.0, 1.0)
			# Slide along tangent + push away from wall normal
			var tangent: Vector2 = Vector2(-normal.y, normal.x)
			if tangent.dot(desired_dir) < 0.0:
				tangent = -tangent
			avoid_force += (normal * 1.15 + tangent * 0.85) * (proximity * float(feeler["weight"]))

	var combined: Vector2 = desired_dir + avoid_force
	return combined.normalized() if combined.length_squared() > 0.001 else desired_dir


func _lock_swoop_direction() -> void:
	if not _is_player_valid():
		return
	var lead_offset: Vector2 = _player.velocity * 0.16
	var predicted_pos: Vector2 = _player.global_position + lead_offset.limit_length(56.0)
	var delta_vec: Vector2 = predicted_pos - global_position
	if delta_vec.length_squared() > 1.0:
		_swoop_direction = delta_vec.normalized()
		anim_sprite.flip_h = _swoop_direction.x < 0.0


func _wake_up() -> void:
	if state != State.SLEEP:
		return
	_enter_state(State.WAKING)


func _has_line_of_sight_to_player() -> bool:
	if not _is_player_valid():
		return false
	var space := get_world_2d().direct_space_state
	var params := PhysicsRayQueryParameters2D.create(global_position, _player.global_position, TERRAIN_LAYER_MASK)
	params.exclude = [get_rid(), _player.get_rid()]
	return space.intersect_ray(params).is_empty()


func _acquire_player_ref() -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody2D


func _is_player_valid() -> bool:
	return is_instance_valid(_player) and _player.get("is_dead") != true


func _try_damage_overlapping_player() -> void:
	if not is_instance_valid(hit_area):
		return
	for body in hit_area.get_overlapping_bodies():
		if body.is_in_group("player") and body.has_method("damage"):
			body.damage(global_position, self)
			_dealt_swoop_damage = true
			return


func _on_hit_area_body_entered(body: Node2D) -> void:
	if state == State.SWOOP and not _dealt_swoop_damage:
		if body.is_in_group("player") and body.has_method("damage"):
			body.damage(global_position, self)
			_dealt_swoop_damage = true


func on_parried(parry_source_pos: Vector2) -> void:
	if state == State.DEAD:
		return
	_dealt_swoop_damage = true
	var push_dir: Vector2 = (global_position - parry_source_pos).normalized()
	if push_dir.length_squared() < 0.01:
		push_dir = Vector2(0.0, -1.0)
	velocity = push_dir * (KNOCKBACK_SPEED * 1.15)
	_knockback_timer = KNOCKBACK_DURATION
	_enter_state(State.STAGGER, 0.85)


func damage(amount: int = 1, damage_source_position: Vector2 = Vector2.ZERO) -> void:
	if state == State.DEAD or state == State.HURT:
		return

	if _light_armor != null and _light_armor.is_intact():
		_light_armor.on_blocked_attack()
		if state == State.SLEEP:
			_wake_up()
		return

	current_health -= amount
	GameState.register_combat_hit(1)
	EffectsManager.spawn_floating_text(global_position + Vector2(0, -28), "-%d" % amount, Color(1.0, 0.85, 0.55), 0.92)
	EffectsManager.spawn_burst_particles(global_position, Color(0.75, 0.45, 0.88, 0.95), 10, 120.0, 180.0, 2.6)

	if current_health <= 0:
		die()
		return

	if damage_source_position != Vector2.ZERO:
		velocity = (global_position - damage_source_position).normalized() * KNOCKBACK_SPEED
		_knockback_timer = KNOCKBACK_DURATION
	_enter_state(State.HURT)


func die() -> void:
	if state == State.DEAD:
		return
	_enter_state(State.DEAD)

	GameState.register_enemy_defeated(1)
	AudioManager.play_sfx("enemy_death", -2.0)
	EffectsManager.shake(0.18, 0.12)
	EffectsManager.spawn_burst_particles(global_position, Color(0.55, 0.30, 0.72, 0.95), 16, 145.0, 220.0, 3.0)
	EffectsManager.spawn_floating_text(global_position + Vector2(0, -30), "+1 FRAGMENTO", Color(0.65, 0.92, 1.0), 0.9)

	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)
	if is_instance_valid(hit_area):
		hit_area.set_deferred("monitoring", false)
	if is_instance_valid(_light_armor):
		_light_armor.queue_free()
	if is_instance_valid(_contact_shadow):
		_contact_shadow.set_physics_process(false)
		_contact_shadow.visible = false

	if _has_anim("Die"):
		anim_sprite.play("Die")
	else:
		queue_free()


func _on_animation_finished() -> void:
	match anim_sprite.animation:
		"Wake up":
			if state == State.WAKING:
				_enter_state(State.CHASE)
		"Hurt":
			if state == State.HURT:
				_enter_state(State.CHASE)
		"Die":
			queue_free()


func _reset_visuals() -> void:
	if is_instance_valid(anim_sprite):
		anim_sprite.rotation = 0.0
		anim_sprite.modulate = Color.WHITE
		anim_sprite.speed_scale = 1.0


func _has_anim(anim_name: String) -> bool:
	return is_instance_valid(anim_sprite) and anim_sprite.sprite_frames != null and anim_sprite.sprite_frames.has_animation(anim_name)


func _play_anim(anim_name: String, speed_scale_val: float = 1.0) -> void:
	if not _has_anim(anim_name):
		return
	anim_sprite.speed_scale = speed_scale_val
	if anim_sprite.animation != anim_name or not anim_sprite.is_playing():
		anim_sprite.play(anim_name)
