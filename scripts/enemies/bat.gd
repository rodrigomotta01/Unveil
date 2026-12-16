extends CharacterBody2D

enum State {
	SLEEP,
	WAKING,
	CHASE,
	TELEGRAPH,
	ATTACK,
	RETREAT,
	HURT,
	DEAD,
}

@export_group("Combat")
@export var max_health: int = 2
@export var speed: float = 115.0
@export var detection_range: float = 280.0
@export var attack_range: float = 95.0
@export var attack_cooldown: float = 1.35

@export_group("Light Armor")
@export var has_light_armor: bool = true
@export_range(0.1, 999.0, 0.1) var light_armor_max: float = 1.0
@export_range(0.0, 999.0, 0.1) var light_armor_drain_per_second: float = 1.25

const KNOCKBACK_SPEED: float = 240.0
const KNOCKBACK_DURATION: float = 0.18

const WAKING_MAX_DURATION: float = 0.7
const TELEGRAPH_DURATION: float = 0.30
const ATTACK_MAX_DURATION: float = 0.55
const RETREAT_DURATION: float = 0.65
const HURT_DURATION: float = 0.32
const DEAD_MAX_DURATION: float = 1.5

const TELEGRAPH_GLOW: Color = Color(1.5, 0.65, 0.75, 1.0)

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hit_area: Area2D = $HitArea

var current_health: int = 2
var state: State = State.SLEEP
var _player: CharacterBody2D = null
var _light_armor: LightArmor = null
var _stunned_by_light: bool = false
var _attack_timer: float = 0.0
var _state_timer: float = 0.0
var _knockback_timer: float = 0.0
var _bob_time: float = 0.0
var _lunge_dir: Vector2 = Vector2.RIGHT
var _dealt_attack_damage: bool = false
var _avoidance_bias: Vector2 = Vector2.ZERO
var _avoidance_timer: float = 0.0


func _ready() -> void:
	add_to_group("Enemies")
	current_health = max_health
	_setup_light_armor()

	if not anim_sprite.animation_finished.is_connected(_on_animation_finished):
		anim_sprite.animation_finished.connect(_on_animation_finished)
	if is_instance_valid(hit_area) and not hit_area.body_entered.is_connected(_on_hit_area_body_entered):
		hit_area.body_entered.connect(_on_hit_area_body_entered)

	anim_sprite.play("Sleep")


func _setup_light_armor() -> void:
	if not has_light_armor:
		return
	var armor: LightArmor = LightArmor.new()
	armor.max_armor = light_armor_max
	armor.drain_per_second = light_armor_drain_per_second
	armor.bar_offset = Vector2(0, -28)
	armor.lit_changed.connect(_on_light_armor_lit_changed)
	armor.armor_broken.connect(_on_armor_broken)
	add_child(armor)
	_light_armor = armor


func _on_armor_broken() -> void:
	if state == State.DEAD:
		return
	anim_sprite.speed_scale = 1.0


func _on_light_armor_lit_changed(is_lit: bool) -> void:
	if state == State.DEAD:
		return
	_stunned_by_light = is_lit
	if is_lit:
		if state == State.SLEEP:
			_enter_waking()
		elif state == State.TELEGRAPH or state == State.ATTACK:
			_enter_chase()
		anim_sprite.modulate = Color.WHITE
		anim_sprite.speed_scale = 1.9
	else:
		anim_sprite.speed_scale = 1.0


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		_state_timer -= delta
		if _state_timer <= 0.0:
			queue_free()
		return

	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)

	if _avoidance_timer > 0.0:
		_avoidance_timer = maxf(0.0, _avoidance_timer - delta)
		if _avoidance_timer <= 0.0:
			_avoidance_bias = Vector2.ZERO

	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody2D

	if state == State.HURT:
		_state_timer -= delta
		if _knockback_timer > 0.0:
			_knockback_timer = maxf(0.0, _knockback_timer - delta)
			velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
		else:
			velocity = velocity.move_toward(Vector2.ZERO, 600.0 * delta)
		move_and_slide()
		if _state_timer <= 0.0:
			_enter_chase()
		return

	if _stunned_by_light and state != State.SLEEP and state != State.WAKING:
		velocity = Vector2.ZERO
		if anim_sprite.animation != "Idle":
			anim_sprite.play("Idle")
		move_and_slide()
		return

	match state:
		State.SLEEP:
			velocity = Vector2.ZERO
			if _is_player_alive() and global_position.distance_to(_player.global_position) <= detection_range:
				_enter_waking()

		State.WAKING:
			velocity = Vector2.ZERO
			_state_timer -= delta
			if _state_timer <= 0.0:
				_enter_chase()

		State.CHASE:
			_bob_time += delta * 6.0
			if _is_player_alive():
				var to_player: Vector2 = _player.global_position - global_position
				var dist: float = to_player.length()
				if dist <= attack_range and _attack_timer <= 0.0:
					_enter_telegraph(to_player)
				else:
					var dir: Vector2 = to_player.normalized() if dist > 0.001 else Vector2.RIGHT
					var desired_vel: Vector2 = dir * speed + Vector2(0.0, sin(_bob_time) * 22.0)
					velocity = _apply_wall_ceiling_avoidance(desired_vel, dir)
					anim_sprite.flip_h = dir.x < 0.0
					if anim_sprite.animation != "Idle":
						anim_sprite.play("Idle")
			else:
				velocity = Vector2.ZERO

		State.TELEGRAPH:
			_state_timer -= delta
			velocity = -_lunge_dir * (speed * 0.45)
			if anim_sprite.animation != "Idle":
				anim_sprite.play("Idle")
			if _state_timer <= 0.0:
				_enter_attack()

		State.ATTACK:
			_state_timer -= delta
			velocity = _lunge_dir * (speed * 2.1)
			if not _dealt_attack_damage and anim_sprite.animation == "Attack" and anim_sprite.frame in [2, 3, 4, 5]:
				_try_damage_overlapping_player()
			if _state_timer <= 0.0:
				_enter_retreat()

		State.RETREAT:
			_state_timer -= delta
			_bob_time += delta * 7.0
			var away_dir: Vector2 = -_lunge_dir
			if _is_player_alive():
				var away_vec: Vector2 = global_position - _player.global_position
				if away_vec.length_squared() > 1.0:
					away_dir = away_vec.normalized()
				anim_sprite.flip_h = (_player.global_position.x - global_position.x) < 0.0
			var desired_retreat: Vector2 = away_dir * (speed * 0.9) + Vector2(0.0, sin(_bob_time) * 18.0)
			velocity = _apply_wall_ceiling_avoidance(desired_retreat, away_dir)
			if anim_sprite.animation != "Idle":
				anim_sprite.play("Idle")
			if _state_timer <= 0.0:
				_enter_chase()

	move_and_slide()
	_record_collision_avoidance()


func _is_player_alive() -> bool:
	return is_instance_valid(_player) and not (_player.get("is_dead") == true)


func _apply_wall_ceiling_avoidance(base_vel: Vector2, fallback_dir: Vector2) -> Vector2:
	var steered: Vector2 = base_vel
	if _avoidance_timer > 0.0 and _avoidance_bias != Vector2.ZERO:
		steered += _avoidance_bias * (speed * 0.75)

	if is_on_wall() or is_on_ceiling():
		var normal: Vector2 = Vector2.ZERO
		var slide_count: int = get_slide_collision_count()
		for i in range(slide_count):
			var col: KinematicCollision2D = get_slide_collision(i)
			if col:
				normal += col.get_normal()
		if normal == Vector2.ZERO and is_on_wall():
			normal = get_wall_normal()
		if normal != Vector2.ZERO:
			normal = normal.normalized()
			# Desvia perpendicularmente e para longe da parede/teto em direção ao espaço aberto
			var tangent: Vector2 = Vector2(-normal.y, normal.x)
			if tangent.dot(fallback_dir) < 0.0:
				tangent = -tangent
			var steer_dir: Vector2 = (normal * 0.65 + tangent * 0.75).normalized()
			_avoidance_bias = steer_dir
			_avoidance_timer = 0.25
			steered = steer_dir * maxf(base_vel.length(), speed)
	return steered


func _record_collision_avoidance() -> void:
	if state != State.CHASE and state != State.RETREAT:
		return
	if is_on_wall() or is_on_ceiling():
		var normal: Vector2 = Vector2.ZERO
		for i in range(get_slide_collision_count()):
			var col: KinematicCollision2D = get_slide_collision(i)
			if col:
				normal += col.get_normal()
		if normal != Vector2.ZERO:
			_avoidance_bias = normal.normalized()
			_avoidance_timer = 0.2


func _enter_waking() -> void:
	if state != State.SLEEP:
		return
	state = State.WAKING
	_state_timer = WAKING_MAX_DURATION
	anim_sprite.modulate = Color.WHITE
	anim_sprite.play("Wake up")


func _enter_chase() -> void:
	if state == State.DEAD:
		return
	state = State.CHASE
	_state_timer = 0.0
	anim_sprite.modulate = Color.WHITE
	anim_sprite.speed_scale = 1.9 if _stunned_by_light else 1.0
	anim_sprite.play("Idle")


func _enter_telegraph(to_player: Vector2) -> void:
	state = State.TELEGRAPH
	_state_timer = TELEGRAPH_DURATION
	_lunge_dir = to_player.normalized() if to_player.length_squared() > 0.001 else Vector2.RIGHT
	anim_sprite.flip_h = _lunge_dir.x < 0.0
	anim_sprite.modulate = TELEGRAPH_GLOW
	anim_sprite.speed_scale = 1.3
	anim_sprite.play("Idle")


func _enter_attack() -> void:
	if state == State.DEAD:
		return
	state = State.ATTACK
	_state_timer = ATTACK_MAX_DURATION
	_dealt_attack_damage = false
	_attack_timer = attack_cooldown
	anim_sprite.modulate = Color.WHITE
	anim_sprite.speed_scale = 1.25
	anim_sprite.play("Attack")


func _enter_retreat() -> void:
	if state == State.DEAD:
		return
	state = State.RETREAT
	_state_timer = RETREAT_DURATION
	anim_sprite.modulate = Color.WHITE
	anim_sprite.speed_scale = 1.0
	anim_sprite.play("Idle")


func _try_damage_overlapping_player() -> void:
	if not is_instance_valid(hit_area):
		return
	for body in hit_area.get_overlapping_bodies():
		if body.is_in_group("player") and body.has_method("damage"):
			body.damage(global_position)
			_dealt_attack_damage = true
			_enter_retreat()
			return


func _on_hit_area_body_entered(body: Node2D) -> void:
	if state == State.ATTACK and not _dealt_attack_damage:
		if body.is_in_group("player") and body.has_method("damage"):
			body.damage(global_position)
			_dealt_attack_damage = true
			_enter_retreat()


func damage(amount: int = 1, damage_source_position: Vector2 = Vector2.ZERO) -> void:
	if state == State.DEAD or state == State.HURT:
		return
	if _light_armor != null and _light_armor.is_intact():
		return

	current_health -= amount
	if current_health <= 0:
		die()
		return

	state = State.HURT
	_state_timer = HURT_DURATION
	anim_sprite.modulate = Color.WHITE
	anim_sprite.speed_scale = 1.0
	if damage_source_position != Vector2.ZERO:
		var push: Vector2 = global_position - damage_source_position
		var push_dir: Vector2 = push.normalized() if push.length_squared() > 0.001 else Vector2.UP
		velocity = push_dir * KNOCKBACK_SPEED
		_knockback_timer = KNOCKBACK_DURATION
	anim_sprite.play("Hurt")


func die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_state_timer = DEAD_MAX_DURATION
	velocity = Vector2.ZERO
	anim_sprite.modulate = Color.WHITE
	anim_sprite.speed_scale = 1.0

	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)
	if is_instance_valid(hit_area):
		hit_area.set_deferred("monitoring", false)
	if is_instance_valid(_light_armor):
		_light_armor.queue_free()
		_light_armor = null
	if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("Die"):
		anim_sprite.play("Die")
	else:
		queue_free()


func _on_animation_finished() -> void:
	match anim_sprite.animation:
		"Wake up":
			if state == State.WAKING:
				_enter_chase()
		"Attack":
			if state == State.ATTACK:
				_enter_retreat()
		"Hurt":
			if state == State.HURT:
				_enter_chase()
		"Die":
			queue_free()
