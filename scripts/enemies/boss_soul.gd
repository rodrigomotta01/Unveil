extends CharacterBody2D

@export var speed: float = 110.0
@export var turn_speed: float = 2.6
@export var damage_amount: int = 1
@export var max_lifetime: float = 10.0
@export var light_kill_duration: float = 0.35

const APPEAR_MAX_DURATION: float = 1.0
const DEATH_MAX_DURATION: float = 1.0

var health: int = 1
var player: CharacterBody2D = null
var is_dead: bool = false

var _is_appearing: bool = false
var _appear_timer: float = 0.0
var _death_timer: float = 0.0
var _lifetime: float = 0.0
var _move_dir: Vector2 = Vector2.ZERO
var _is_lit: bool = false
var _light_exposure: float = 0.0
var _flashlight: Node = null

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hit_zone: Area2D = $Area2D


func _ready() -> void:
	add_to_group("boss_souls")
	add_to_group("light_target")

	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		player = players[0] as CharacterBody2D
		if is_instance_valid(player):
			var to_player: Vector2 = player.global_position - global_position
			if to_player.length_squared() > 1.0:
				_move_dir = to_player.normalized()

	if not hit_zone.body_entered.is_connected(_on_body_entered):
		hit_zone.body_entered.connect(_on_body_entered)

	_connect_to_flashlight()

	if is_instance_valid(anim_sprite) and anim_sprite.sprite_frames:
		if not anim_sprite.animation_finished.is_connected(_on_animation_finished):
			anim_sprite.animation_finished.connect(_on_animation_finished)
		if anim_sprite.sprite_frames.has_animation("SummonAppear"):
			_is_appearing = true
			_appear_timer = APPEAR_MAX_DURATION
			anim_sprite.play("SummonAppear")
		elif anim_sprite.sprite_frames.has_animation("SummonIdle"):
			anim_sprite.play("SummonIdle")


func _connect_to_flashlight() -> void:
	if not is_instance_valid(player):
		return
	var flashlight: Node = player.get_node_or_null("FlashlightDummy")
	if flashlight == null:
		return
	_flashlight = flashlight
	if _flashlight.has_signal("target_entered") and not _flashlight.target_entered.is_connected(_on_light_entered):
		_flashlight.target_entered.connect(_on_light_entered)
	if _flashlight.has_signal("target_exited") and not _flashlight.target_exited.is_connected(_on_light_exited):
		_flashlight.target_exited.connect(_on_light_exited)
	if _flashlight.has_signal("flashlight_toggled") and not _flashlight.flashlight_toggled.is_connected(_on_flashlight_toggled):
		_flashlight.flashlight_toggled.connect(_on_flashlight_toggled)


func _on_light_entered(target: Node2D) -> void:
	if target == self:
		_is_lit = true


func _on_light_exited(target: Node2D) -> void:
	if target == self:
		_is_lit = false


func _on_flashlight_toggled(is_on: bool) -> void:
	if not is_on:
		_is_lit = false


func _physics_process(delta: float) -> void:
	if is_dead:
		_death_timer -= delta
		if _death_timer <= 0.0:
			queue_free()
		return

	_lifetime += delta
	if _lifetime >= max_lifetime:
		die()
		return

	if _is_lit:
		_light_exposure += delta
		var ratio: float = clampf(_light_exposure / maxf(light_kill_duration, 0.01), 0.0, 1.0)
		if is_instance_valid(anim_sprite):
			anim_sprite.modulate = Color(1.0 + ratio * 0.5, 1.0 + ratio * 1.1, 1.0 + ratio * 1.5, 1.0)
		if _light_exposure >= light_kill_duration:
			AudioManager.play_sfx("shield_break", -5.0)
			die()
			return
	else:
		_light_exposure = maxf(0.0, _light_exposure - delta * 0.5)
		if is_instance_valid(anim_sprite):
			anim_sprite.modulate = Color.WHITE

	if _is_appearing:
		_appear_timer -= delta
		if _appear_timer <= 0.0:
			_finish_appear()
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if is_instance_valid(player) and not (player.get("is_dead") == true):
		var to_player: Vector2 = player.global_position - global_position
		if to_player.length_squared() > 1.0:
			var desired_dir: Vector2 = to_player.normalized()
			if _move_dir == Vector2.ZERO:
				_move_dir = desired_dir
			else:
				var angle_diff: float = _move_dir.angle_to(desired_dir)
				var max_step: float = turn_speed * delta
				_move_dir = _move_dir.rotated(clampf(angle_diff, -max_step, max_step)).normalized()
		velocity = _move_dir * speed
		if is_instance_valid(anim_sprite) and absf(_move_dir.x) > 0.05:
			anim_sprite.flip_h = _move_dir.x < 0.0
	else:
		velocity = Vector2.ZERO

	move_and_slide()


func _finish_appear() -> void:
	_is_appearing = false
	if is_instance_valid(anim_sprite) and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("SummonIdle"):
		anim_sprite.play("SummonIdle")


func damage(amount: int = 1, _source_pos: Vector2 = Vector2.ZERO) -> void:
	if is_dead:
		return

	health -= amount
	if health <= 0:
		die()


func die() -> void:
	if is_dead:
		return
	is_dead = true
	_is_lit = false
	_death_timer = DEATH_MAX_DURATION
	velocity = Vector2.ZERO

	if is_instance_valid(anim_sprite):
		anim_sprite.modulate = Color.WHITE
	if is_instance_valid(hit_zone):
		hit_zone.set_deferred("monitoring", false)
	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)

	if is_instance_valid(anim_sprite) and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("SummonDeath"):
		anim_sprite.play("SummonDeath")
	else:
		queue_free()


func _on_animation_finished() -> void:
	if not is_instance_valid(anim_sprite):
		return
	if anim_sprite.animation == "SummonAppear" and _is_appearing:
		_finish_appear()
	elif anim_sprite.animation == "SummonDeath":
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if is_dead or _is_appearing:
		return

	if body.is_in_group("player"):
		if body.has_method("damage"):
			body.damage(global_position)
			die()
