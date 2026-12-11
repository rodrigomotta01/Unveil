extends CharacterBody2D

enum State {
	SLEEP,
	WAKING,
	CHASE,
	ATTACK,
	HURT,
	DEAD,
}

@export_group("Combat")
@export var max_health: int = 2
@export var speed: float = 115.0
@export var detection_range: float = 280.0
@export var attack_range: float = 54.0
@export var attack_cooldown: float = 1.35

@export_group("Light Armor")
@export var has_light_armor: bool = true
@export_range(0.1, 999.0, 0.1) var light_armor_max: float = 1.6
@export_range(0.0, 999.0, 0.1) var light_armor_drain_per_second: float = 1.2

const KNOCKBACK_SPEED: float = 240.0
const KNOCKBACK_DURATION: float = 0.18

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hit_area: Area2D = $HitArea

var current_health: int = 2
var state: State = State.SLEEP
var _player: CharacterBody2D = null
var _light_armor: LightArmor = null
var _stunned_by_light: bool = false
var _attack_timer: float = 0.0
var _knockback_timer: float = 0.0
var _bob_time: float = 0.0
var _dealt_attack_damage: bool = false


func _ready() -> void:
	add_to_group("Enemies")
	current_health = max_health
	_setup_light_armor()

	anim_sprite.animation_finished.connect(_on_animation_finished)
	if is_instance_valid(hit_area):
		hit_area.body_entered.connect(_on_hit_area_body_entered)

	anim_sprite.play("Sleep")


func _setup_light_armor() -> void:
	if not has_light_armor:
		return
	var armor := LightArmor.new()
	armor.max_armor = light_armor_max
	armor.drain_per_second = light_armor_drain_per_second
	armor.bar_offset = Vector2(0, -28)
	armor.lit_changed.connect(_on_light_armor_lit_changed)
	armor.armor_broken.connect(func() -> void: anim_sprite.speed_scale = 1.0)
	add_child(armor)
	_light_armor = armor


func _on_light_armor_lit_changed(is_lit: bool) -> void:
	_stunned_by_light = is_lit
	if is_lit and state == State.SLEEP:
		_wake_up()
	anim_sprite.speed_scale = 1.9 if is_lit else 1.0


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)

	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody2D

	if _knockback_timer > 0.0:
		_knockback_timer -= delta
		velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
		move_and_slide()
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
			if is_instance_valid(_player) and not _player.is_dead:
				if global_position.distance_to(_player.global_position) <= detection_range:
					_wake_up()
		State.WAKING:
			velocity = Vector2.ZERO
		State.HURT:
			velocity = velocity.move_toward(Vector2.ZERO, 600.0 * delta)
		State.ATTACK:
			velocity = velocity.move_toward(Vector2.ZERO, 500.0 * delta)
			if not _dealt_attack_damage and anim_sprite.animation == "Attack" and anim_sprite.frame in [3, 4, 5]:
				_try_damage_overlapping_player()
		State.CHASE:
			_bob_time += delta * 6.0
			if is_instance_valid(_player) and not _player.is_dead:
				var to_player := _player.global_position - global_position
				var dist := to_player.length()
				if dist <= attack_range and _attack_timer <= 0.0:
					_start_attack()
				else:
					var dir := to_player.normalized()
					velocity = dir * speed + Vector2(0.0, sin(_bob_time) * 24.0)
					anim_sprite.flip_h = dir.x < 0.0
					if anim_sprite.animation != "Idle":
						anim_sprite.play("Idle")
			else:
				velocity = Vector2.ZERO

	move_and_slide()


func _wake_up() -> void:
	if state != State.SLEEP:
		return
	state = State.WAKING
	anim_sprite.play("Wake up")


func _start_attack() -> void:
	state = State.ATTACK
	_dealt_attack_damage = false
	_attack_timer = attack_cooldown
	anim_sprite.play("Attack")


func _try_damage_overlapping_player() -> void:
	if not is_instance_valid(hit_area):
		return
	for body in hit_area.get_overlapping_bodies():
		if body.is_in_group("player") and body.has_method("damage"):
			body.damage(global_position)
			_dealt_attack_damage = true
			return


func _on_hit_area_body_entered(body: Node2D) -> void:
	if state == State.ATTACK and not _dealt_attack_damage:
		if body.is_in_group("player") and body.has_method("damage"):
			body.damage(global_position)
			_dealt_attack_damage = true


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
	if damage_source_position != Vector2.ZERO:
		velocity = (global_position - damage_source_position).normalized() * KNOCKBACK_SPEED
		_knockback_timer = KNOCKBACK_DURATION
	anim_sprite.play("Hurt")


func die() -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	velocity = Vector2.ZERO
	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)
	if is_instance_valid(hit_area):
		hit_area.set_deferred("monitoring", false)
	if is_instance_valid(_light_armor):
		_light_armor.queue_free()
	anim_sprite.play("Die")


func _on_animation_finished() -> void:
	match anim_sprite.animation:
		"Wake up":
			if state == State.WAKING:
				state = State.CHASE
				anim_sprite.play("Idle")
		"Attack":
			if state == State.ATTACK:
				state = State.CHASE
				anim_sprite.play("Idle")
		"Hurt":
			if state == State.HURT:
				state = State.CHASE
				anim_sprite.play("Idle")
		"Die":
			queue_free()
