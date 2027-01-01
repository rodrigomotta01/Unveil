extends CharacterBody2D

## Ground melee guardian with deterministic FSM, fair LOS perception,
## cliff-safe pursuit, telegraphed normal/heavy strikes, and LightArmor break stagger.

enum State {
	PATROL,
	ALERT,
	CHASE,
	WINDUP,
	ATTACK,
	RECOVER,
	STAGGER,
	HURT,
	DEAD,
}

@export_group("Movement & Combat")
@export var speed: float = 52.0
@export var chase_speed: float = 92.0
@export var max_health: int = 2
@export var detection_range: float = 220.0
@export var lose_interest_range: float = 340.0
@export var attack_range: float = 78.0
@export var windup_duration: float = 0.32
@export var heavy_windup_duration: float = 0.48
@export var recover_duration: float = 0.42
@export var attack_cooldown: float = 0.85
@export var alert_duration: float = 0.28
@export_range(0.0, 1.0, 0.05) var heavy_attack_chance: float = 0.35

@export_group("Light Armor")
@export var has_light_armor: bool = true
@export_range(0.1, 999.0, 0.1) var light_armor_max: float = 2.4
@export_range(0.0, 999.0, 0.1) var light_armor_drain_per_second: float = 1.2
@export var light_armor_full_stun: bool = false
@export_range(0.0, 1.0, 0.01) var light_armor_slow_factor: float = 0.25
@export_range(0.0, 5.0, 0.05) var break_stagger_duration: float = 1.1
@export var light_armor_debug_log: bool = false
@export_range(0.05, 10.0, 0.05) var light_armor_debug_interval: float = 0.5

@export_group("Debug")
@export var debug_ai: bool = false

const KNOCKBACK_H: float = 340.0
const KNOCKBACK_V_SIDE: float = -210.0
const KNOCKBACK_DURATION: float = 0.18
const KNOCKBACK_FRICTION: float = 680.0
const TERRAIN_LAYER_MASK: int = 1

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var wall_raycast: RayCast2D = $WallRayCast2D
@onready var player_raycast: RayCast2D = $PlayerRayCast2D
@onready var cliff_raycast: RayCast2D = $CliffRayCast2D
@onready var sword_area: Area2D = $AreaDanoEspada
@onready var hitbox_espada_shape: CollisionShape2D = $AreaDanoEspada/CollisionShape2D
@onready var gpu_particles_2d: GPUParticles2D = $GPUParticles2D

var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
var current_health: int = 2
var direction: int = 1
var state: State = State.PATROL

# Public compatibility flags
var is_dead: bool = false
var is_hurt: bool = false
var is_attacking: bool = false

var _player: CharacterBody2D = null
var _light_armor: LightArmor = null
var _contact_shadow: ContactShadow = null
var _stunned_by_light: bool = false
var _state_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _knockback_timer: float = 0.0
var _hurt_failsafe_timer: float = 0.0
var _stagger_wobble: float = 0.0
var _is_heavy_attack: bool = false
var _attack_hit_dealt: bool = false
var _strike_counter: int = 0
var _alerted_once: bool = false

var _wall_ray_base_target_x: float = 61.0
var _player_ray_base_target_x: float = 86.0
var _body_center_x: float = -6.0
var _cliff_ray_base_pos_x: float = 23.0
var _hitbox_base_pos_x: float = 45.0
var _sprite_base_rotation: float = 0.0
var _hit_flash_tween: Tween = null


func _ready() -> void:
	add_to_group("Enemies")
	current_health = max_health

	if has_node("CollisionShape2D"):
		_body_center_x = $CollisionShape2D.position.x
	_wall_ray_base_target_x = absf(wall_raycast.target_position.x)
	_player_ray_base_target_x = absf(player_raycast.target_position.x)
	_cliff_ray_base_pos_x = absf(cliff_raycast.position.x - _body_center_x)
	_hitbox_base_pos_x = absf(hitbox_espada_shape.position.x)
	_sprite_base_rotation = anim_sprite.rotation

	_setup_light_armor()
	_contact_shadow = ContactShadow.attach_dynamic(self, 34.0, 9.0, 49.0, 0.58, 160.0)
	sword_area.body_entered.connect(_on_area_dano_espada_body_entered)
	anim_sprite.animation_finished.connect(_on_animation_finished)
	hitbox_espada_shape.disabled = true
	_play_anim("Walk")


func _setup_light_armor() -> void:
	if not has_light_armor:
		return

	var armor := LightArmor.new()
	armor.max_armor = light_armor_max
	armor.drain_per_second = light_armor_drain_per_second
	armor.full_stun_under_light = light_armor_full_stun
	armor.light_slow_factor = light_armor_slow_factor
	armor.break_stagger_duration = break_stagger_duration
	armor.debug_log = light_armor_debug_log
	armor.debug_log_interval = light_armor_debug_interval
	armor.lit_changed.connect(_on_light_armor_lit_changed)
	armor.armor_broken.connect(_on_light_armor_broken)
	add_child(armor)
	_light_armor = armor


func _on_light_armor_lit_changed(is_lit: bool) -> void:
	if is_dead:
		return

	_stunned_by_light = _light_armor != null and _light_armor.is_fully_stunned()
	if is_lit:
		_acquire_player_ref()
		if state == State.PATROL:
			_alert_towards_player(true)
		if _stunned_by_light:
			is_attacking = false
			hitbox_espada_shape.disabled = true
			_reset_telegraph_visuals()
			_play_anim("Hurt", 0.4)
	else:
		anim_sprite.speed_scale = 1.0


func _on_light_armor_broken() -> void:
	if is_dead:
		return
	_stunned_by_light = false
	anim_sprite.speed_scale = 1.0
	if is_instance_valid(gpu_particles_2d):
		gpu_particles_2d.restart()
		gpu_particles_2d.emitting = true
	var stagger_time: float = _light_armor.break_stagger_duration if is_instance_valid(_light_armor) else break_stagger_duration
	_enter_state(State.STAGGER, stagger_time)


func _physics_process(delta: float) -> void:
	if state == State.DEAD or is_dead:
		return

	_acquire_player_ref()

	if _attack_cooldown_timer > 0.0:
		_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)

	if not is_on_floor():
		velocity.y += gravity * delta

	# Full-stun reaction under flashlight (when LightArmor is configured with full_stun_under_light)
	if _stunned_by_light:
		velocity.x = 0.0
		hitbox_espada_shape.disabled = true
		if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("Hurt"):
			if anim_sprite.animation != "Hurt":
				anim_sprite.play("Hurt")
			elif not anim_sprite.is_playing():
				anim_sprite.frame = 1
		move_and_slide()
		return

	var light_speed_scale: float = _light_armor.get_movement_speed_scale() if is_instance_valid(_light_armor) else 1.0

	match state:
		State.PATROL:
			_process_patrol(delta, light_speed_scale)
		State.ALERT:
			_process_alert(delta)
		State.CHASE:
			_process_chase(delta, light_speed_scale)
		State.WINDUP:
			_process_windup(delta)
		State.ATTACK:
			_process_attack()
		State.RECOVER:
			_process_recover(delta)
		State.STAGGER:
			_process_stagger(delta)
		State.HURT:
			_process_hurt(delta)

	move_and_slide()


func _enter_state(new_state: State, duration: float = 0.0) -> void:
	if state == State.DEAD and new_state != State.DEAD:
		return
	if debug_ai and state != new_state:
		print("[Skeleton:%s] %s -> %s" % [name, State.keys()[state], State.keys()[new_state]])

	# Exit cleanup
	hitbox_espada_shape.disabled = true
	is_attacking = false
	is_hurt = false
	anim_sprite.rotation = _sprite_base_rotation
	anim_sprite.speed_scale = 1.0
	_reset_telegraph_visuals()

	state = new_state
	_state_timer = duration

	match state:
		State.PATROL:
			_alerted_once = false
			_play_anim("Walk")
		State.ALERT:
			velocity.x = 0.0
			_play_anim("Idle")
		State.CHASE:
			_play_anim("Walk", 1.25)
		State.WINDUP:
			velocity.x = 0.0
			_strike_counter += 1
			var has_heavy: bool = anim_sprite.sprite_frames != null and anim_sprite.sprite_frames.has_animation("Attack2")
			_is_heavy_attack = has_heavy and (_strike_counter % 3 == 0 or randf() < heavy_attack_chance)
			_state_timer = heavy_windup_duration if _is_heavy_attack else windup_duration
			_play_anim("Idle", 0.5)
			AudioManager.play_sfx("enemy_attack", -4.0, 0.08 if not _is_heavy_attack else 0.04)
		State.ATTACK:
			velocity.x = 0.0
			is_attacking = true
			_attack_hit_dealt = false
			var atk_anim: String = "Attack2" if (_is_heavy_attack and _has_anim("Attack2")) else "Attack"
			_play_anim(atk_anim, 0.95 if _is_heavy_attack else 1.05)
		State.RECOVER:
			velocity.x = 0.0
			_attack_cooldown_timer = attack_cooldown
			_play_anim("Idle")
		State.STAGGER:
			velocity.x = 0.0
			_stagger_wobble = 0.0
			_play_anim("Hurt", 0.35)
		State.HURT:
			is_hurt = true
			_hurt_failsafe_timer = 0.55
			_play_anim("Hurt")
		State.DEAD:
			is_dead = true
			velocity.x = 0.0


func _process_patrol(_delta: float, speed_scale: float) -> void:
	if _has_wall_ahead() or not _has_ground_ahead():
		_set_facing(-direction)

	velocity.x = float(direction) * speed * speed_scale
	if absf(velocity.x) > 1.0:
		_play_anim("Walk", maxf(0.5, speed_scale))
	else:
		_play_anim("Idle")

	if _can_see_player():
		_alert_towards_player(false)


func _process_alert(delta: float) -> void:
	velocity.x = 0.0
	_state_timer -= delta
	if _state_timer <= 0.0:
		if _is_player_valid():
			_enter_state(State.CHASE)
		else:
			_enter_state(State.PATROL)


func _process_chase(_delta: float, speed_scale: float) -> void:
	if not _is_player_valid():
		_enter_state(State.PATROL)
		return

	var to_player: Vector2 = _player.global_position - global_position
	var abs_dx: float = absf(to_player.x)
	var abs_dy: float = absf(to_player.y)

	if to_player.length() > lose_interest_range:
		_enter_state(State.PATROL)
		return

	if abs_dx > 8.0:
		_set_facing(1 if to_player.x > 0.0 else -1)

	# Attack trigger (range or raycast)
	var in_attack_zone: bool = (abs_dx <= attack_range and abs_dy <= 64.0) or _player_ray_sees_player()
	if in_attack_zone and _attack_cooldown_timer <= 0.0:
		_enter_state(State.WINDUP)
		return

	# Respect walls and ledges so the skeleton never suicides into pits!
	if _has_wall_ahead() or not _has_ground_ahead():
		velocity.x = 0.0
		_play_anim("Idle")
		return

	if abs_dx > attack_range * 0.72:
		velocity.x = float(direction) * chase_speed * speed_scale
		_play_anim("Walk", 1.25 * maxf(0.45, speed_scale))
	else:
		velocity.x = 0.0
		_play_anim("Idle")


func _process_windup(delta: float) -> void:
	velocity.x = 0.0
	_state_timer -= delta
	var total: float = heavy_windup_duration if _is_heavy_attack else windup_duration
	var progress: float = 1.0 - clampf(_state_timer / maxf(total, 0.01), 0.0, 1.0)

	# Subtle physical lean-back telegraph (keeps clean bone-white sprite color)
	anim_sprite.rotation = _sprite_base_rotation - float(direction) * deg_to_rad(10.0 * progress)

	if _state_timer <= 0.0:
		_enter_state(State.ATTACK)


func _process_attack() -> void:
	velocity.x = 0.0
	var active_frames: bool = false
	if anim_sprite.animation == "Attack":
		active_frames = anim_sprite.frame in [5, 6]
	elif anim_sprite.animation == "Attack2":
		active_frames = anim_sprite.frame in [4, 5]

	hitbox_espada_shape.disabled = not active_frames
	if active_frames and not _attack_hit_dealt:
		_check_overlapping_sword_hit()

	if not anim_sprite.is_playing() or (anim_sprite.animation != "Attack" and anim_sprite.animation != "Attack2"):
		_enter_state(State.RECOVER, recover_duration)


func _process_recover(delta: float) -> void:
	velocity.x = 0.0
	_state_timer -= delta
	if _state_timer <= 0.0:
		if _is_player_valid() and global_position.distance_to(_player.global_position) <= lose_interest_range:
			_enter_state(State.CHASE)
		else:
			_enter_state(State.PATROL)


func _process_stagger(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, KNOCKBACK_FRICTION * delta)
	_state_timer -= delta
	_stagger_wobble += delta
	anim_sprite.rotation = _sprite_base_rotation + sin(_stagger_wobble * 22.0) * deg_to_rad(7.0)

	if _state_timer <= 0.0:
		if _is_player_valid():
			_enter_state(State.CHASE)
		else:
			_enter_state(State.PATROL)


func _process_hurt(delta: float) -> void:
	if _knockback_timer > 0.0:
		_knockback_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, KNOCKBACK_FRICTION * delta)
	else:
		velocity.x = 0.0
	_hurt_failsafe_timer -= delta
	if _hurt_failsafe_timer <= 0.0:
		if _is_player_valid():
			_enter_state(State.CHASE)
		else:
			_enter_state(State.PATROL)


func _alert_towards_player(force_turn: bool) -> void:
	if _is_player_valid():
		var dx: float = _player.global_position.x - global_position.x
		if force_turn or absf(dx) > 4.0:
			_set_facing(1 if dx >= 0.0 else -1)
	if not _alerted_once:
		_alerted_once = true
		EffectsManager.spawn_floating_text(global_position + Vector2(0, -44), "!", Color(1.0, 0.78, 0.28), 1.1)
	_enter_state(State.ALERT, alert_duration)


func _set_facing(new_dir: int) -> void:
	var clamped_dir: int = 1 if new_dir >= 0 else -1
	if direction == clamped_dir:
		return
	direction = clamped_dir
	anim_sprite.flip_h = direction < 0
	wall_raycast.target_position.x = _wall_ray_base_target_x * float(direction)
	player_raycast.target_position.x = _player_ray_base_target_x * float(direction)
	cliff_raycast.position.x = _body_center_x + _cliff_ray_base_pos_x * float(direction)
	hitbox_espada_shape.position.x = _hitbox_base_pos_x * float(direction)
	wall_raycast.force_raycast_update()
	cliff_raycast.force_raycast_update()


func _has_wall_ahead() -> bool:
	if not wall_raycast.is_colliding():
		return false
	var collider: Object = wall_raycast.get_collider()
	return collider != null and not (collider is Node and (collider as Node).is_in_group("player"))


func _has_ground_ahead() -> bool:
	return cliff_raycast.is_colliding()


func _player_ray_sees_player() -> bool:
	if not player_raycast.is_colliding():
		return false
	var collider: Object = player_raycast.get_collider()
	return collider is Node and (collider as Node).is_in_group("player")


func _can_see_player() -> bool:
	if not _is_player_valid():
		return false
	var to_player: Vector2 = _player.global_position - global_position
	if to_player.length() > detection_range or absf(to_player.y) > 96.0:
		return false
	# Front cone check (facing the player)
	if signf(to_player.x) != float(direction) and absf(to_player.x) > 26.0:
		return false
	return _has_line_of_sight_to_player()


func _has_line_of_sight_to_player() -> bool:
	if not _is_player_valid():
		return false
	var space := get_world_2d().direct_space_state
	var origin: Vector2 = global_position + Vector2(0.0, -8.0)
	var target: Vector2 = _player.global_position + Vector2(0.0, -8.0)
	var params := PhysicsRayQueryParameters2D.create(origin, target, TERRAIN_LAYER_MASK)
	params.exclude = [get_rid(), _player.get_rid()]
	return space.intersect_ray(params).is_empty()


func _acquire_player_ref() -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody2D


func _is_player_valid() -> bool:
	return is_instance_valid(_player) and _player.get("is_dead") != true


func _check_overlapping_sword_hit() -> void:
	for body in sword_area.get_overlapping_bodies():
		if body.is_in_group("player") and body.has_method("damage"):
			_apply_sword_hit(body)
			return


func _on_area_dano_espada_body_entered(body: Node2D) -> void:
	if state == State.ATTACK and not _attack_hit_dealt and not is_dead:
		if body.is_in_group("player") and body.has_method("damage"):
			_apply_sword_hit(body)


func _apply_sword_hit(body: Node2D) -> void:
	_attack_hit_dealt = true
	body.damage(global_position, self)
	if _is_heavy_attack and state == State.ATTACK:
		EffectsManager.shake(0.28, 0.18)


func on_parried(parry_source_pos: Vector2) -> void:
	if is_dead or state == State.DEAD:
		return
	hitbox_espada_shape.set_deferred("disabled", true)
	is_attacking = false
	_attack_hit_dealt = true
	var push_dir: float = signf(global_position.x - parry_source_pos.x)
	if push_dir == 0.0:
		push_dir = float(-direction)
	velocity.x = push_dir * (KNOCKBACK_H * 0.95)
	velocity.y = KNOCKBACK_V_SIDE * 0.65
	_enter_state(State.STAGGER, 0.95)


func damage(amount: int = 1, damage_source_position: Vector2 = Vector2.ZERO) -> void:
	if is_dead or state == State.DEAD or state == State.HURT:
		return

	if _light_armor != null and _light_armor.is_intact():
		_light_armor.on_blocked_attack()
		# Turn immediately toward attacker if struck from behind
		if damage_source_position != Vector2.ZERO:
			var dx: float = damage_source_position.x - global_position.x
			if absf(dx) > 2.0:
				_set_facing(1 if dx >= 0.0 else -1)
		if state == State.PATROL:
			_alert_towards_player(true)
		return

	current_health -= amount
	GameState.register_combat_hit(1)
	EffectsManager.spawn_floating_text(global_position + Vector2(0, -36), "-%d" % amount, Color(1.0, 0.85, 0.55), 0.95)

	if is_instance_valid(gpu_particles_2d):
		gpu_particles_2d.restart()
		gpu_particles_2d.emitting = true

	if current_health <= 0:
		_play_white_hit_flash()
		die()
		return

	# Turn toward damage source
	if damage_source_position != Vector2.ZERO:
		var dir: Vector2 = global_position - damage_source_position
		if absf(dir.x) > 2.0:
			_set_facing(-1 if dir.x > 0.0 else 1)
		velocity.x = signf(dir.x if absf(dir.x) > 0.1 else float(-direction)) * KNOCKBACK_H
		velocity.y = KNOCKBACK_V_SIDE
		_knockback_timer = KNOCKBACK_DURATION

	_enter_state(State.HURT)
	_play_white_hit_flash()


func _play_white_hit_flash() -> void:
	if not is_inside_tree() or not is_instance_valid(anim_sprite):
		return
	if anim_sprite.material is ShaderMaterial:
		var mat := anim_sprite.material as ShaderMaterial
		mat.set_shader_parameter("blink_intensity", 1.0)
		if _hit_flash_tween != null and _hit_flash_tween.is_running():
			_hit_flash_tween.kill()
		_hit_flash_tween = create_tween()
		_hit_flash_tween.tween_method(func(v: float) -> void:
			if is_instance_valid(anim_sprite) and anim_sprite.material is ShaderMaterial:
				(anim_sprite.material as ShaderMaterial).set_shader_parameter("blink_intensity", v)
		, 1.0, 0.0, 0.12)
		return

	if _hit_flash_tween != null and _hit_flash_tween.is_running():
		_hit_flash_tween.kill()
	anim_sprite.modulate = Color(2.35, 2.35, 2.35, 1.0)
	_hit_flash_tween = create_tween()
	_hit_flash_tween.tween_property(anim_sprite, "modulate", Color.WHITE, 0.12)


func die() -> void:
	if is_dead or state == State.DEAD:
		return
	_enter_state(State.DEAD)

	GameState.register_enemy_defeated(1)
	AudioManager.play_sfx("enemy_death", -2.0)
	EffectsManager.shake(0.22, 0.15)
	EffectsManager.spawn_burst_particles(global_position, Color(0.76, 0.84, 0.95, 0.95), 18, 155.0, 320.0, 3.2)
	EffectsManager.spawn_floating_text(global_position + Vector2(0, -40), "+1 FRAGMENTO", Color(0.65, 0.92, 1.0), 0.9)

	if is_instance_valid(gpu_particles_2d):
		gpu_particles_2d.restart()
		gpu_particles_2d.emitting = true

	hitbox_espada_shape.set_deferred("disabled", true)
	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)
	if is_instance_valid(_light_armor):
		_light_armor.queue_free()
	if is_instance_valid(_contact_shadow):
		_contact_shadow.set_physics_process(false)
		var shadow_tween := create_tween()
		shadow_tween.tween_property(_contact_shadow, "modulate:a", 0.0, 0.25)
		shadow_tween.tween_callback(func() -> void:
			if is_instance_valid(_contact_shadow):
				_contact_shadow.visible = false
		)

	if _has_anim("Die"):
		anim_sprite.play("Die")
	else:
		queue_free()


func _on_animation_finished() -> void:
	match anim_sprite.animation:
		"Attack", "Attack2":
			if state == State.ATTACK:
				_enter_state(State.RECOVER, recover_duration)
		"Hurt":
			if state == State.HURT:
				if _is_player_valid():
					_enter_state(State.CHASE)
				else:
					_enter_state(State.PATROL)
		"Die":
			queue_free()


func _reset_telegraph_visuals() -> void:
	if is_instance_valid(anim_sprite):
		anim_sprite.modulate = Color.WHITE


func _has_anim(anim_name: String) -> bool:
	return is_instance_valid(anim_sprite) and anim_sprite.sprite_frames != null and anim_sprite.sprite_frames.has_animation(anim_name)


func _play_anim(anim_name: String, speed_scale_val: float = 1.0) -> void:
	if not _has_anim(anim_name):
		return
	anim_sprite.speed_scale = speed_scale_val
	if anim_sprite.animation != anim_name or not anim_sprite.is_playing():
		anim_sprite.play(anim_name)
