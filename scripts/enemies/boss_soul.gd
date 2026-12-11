extends CharacterBody2D

@export var speed: float = 90.0
@export var damage_amount: int = 1

var health: int = 1
var player: CharacterBody2D = null
var is_dead: bool = false
var _is_appearing: bool = false

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hit_zone: Area2D = $Area2D


func _ready() -> void:
	add_to_group("boss_souls")
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		player = players[0] as CharacterBody2D

	hit_zone.body_entered.connect(_on_body_entered)

	if is_instance_valid(anim_sprite) and anim_sprite.sprite_frames:
		anim_sprite.animation_finished.connect(_on_animation_finished)
		if anim_sprite.sprite_frames.has_animation("SummonAppear"):
			_is_appearing = true
			anim_sprite.play("SummonAppear")
		elif anim_sprite.sprite_frames.has_animation("SummonIdle"):
			anim_sprite.play("SummonIdle")


func _physics_process(_delta: float) -> void:
	if is_dead or _is_appearing:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if is_instance_valid(player) and not player.is_dead:
		var direction := (player.global_position - global_position).normalized()
		velocity = direction * speed
		if is_instance_valid(anim_sprite):
			anim_sprite.flip_h = direction.x < 0.0
	else:
		velocity = Vector2.ZERO

	move_and_slide()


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
	velocity = Vector2.ZERO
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
	if anim_sprite.animation == "SummonAppear":
		_is_appearing = false
		if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("SummonIdle"):
			anim_sprite.play("SummonIdle")
	elif anim_sprite.animation == "SummonDeath":
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if is_dead or _is_appearing:
		return

	if body.is_in_group("player"):
		if body.has_method("damage"):
			body.damage(global_position)
			die()
