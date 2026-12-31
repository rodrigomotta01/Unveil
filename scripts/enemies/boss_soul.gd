extends CharacterBody2D

## Summoned wisp from the Boss. Uses curved steering and can be destroyed either
## by melee strikes or by brief flashlight exposure (0.6s), rewarding lantern play.

@export var speed: float = 105.0
@export var turn_rate: float = 3.2
@export var weave_amplitude: float = 28.0
@export var weave_frequency: float = 4.2
@export var damage_amount: int = 1
@export var light_purify_time: float = 0.6

var health: int = 1
var player: CharacterBody2D = null
var is_dead: bool = false

var _is_appearing: bool = false
var _heading: Vector2 = Vector2.RIGHT
var _weave_phase: float = 0.0
var _is_lit: bool = false
var _light_exposure: float = 0.0
var _flashlight: Node = null
var _sprite_base_pos: Vector2 = Vector2.ZERO
var _drain_sfx_timer: float = 0.0

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hit_zone: Area2D = $Area2D


func _ready() -> void:
	add_to_group("boss_souls")
	add_to_group("light_target")
	_weave_phase = randf() * TAU

	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		player = players[0] as CharacterBody2D
		if is_instance_valid(player):
			var init_dir := player.global_position - global_position
			if init_dir.length_squared() > 1.0:
				_heading = init_dir.normalized().rotated(randf_range(-0.65, 0.65))

	hit_zone.body_entered.connect(_on_body_entered)

	if is_instance_valid(anim_sprite):
		_sprite_base_pos = anim_sprite.position
		if anim_sprite.sprite_frames:
			anim_sprite.animation_finished.connect(_on_animation_finished)
			if anim_sprite.sprite_frames.has_animation("SummonAppear"):
				_is_appearing = true
				anim_sprite.play("SummonAppear")
			elif anim_sprite.sprite_frames.has_animation("SummonIdle"):
				anim_sprite.play("SummonIdle")

	_connect_to_flashlight()


func _exit_tree() -> void:
	_disconnect_flashlight()


func _physics_process(delta: float) -> void:
	if is_dead:
		velocity = Vector2.ZERO
		return

	if _is_appearing:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	# Brief flashlight exposure purifies/disintegrates the soul
	if _is_lit:
		var mult: float = GameState.get_lantern_drain_multiplier()
		_light_exposure += delta * mult
		var ratio: float = clampf(_light_exposure / maxf(light_purify_time, 0.05), 0.0, 1.0)
		if is_instance_valid(anim_sprite):
			anim_sprite.modulate = Color(1.0 + ratio * 1.4, 1.2 + ratio * 1.3, 1.5 + ratio * 1.2, 1.0)
			anim_sprite.position = _sprite_base_pos + Vector2(
				sin(_light_exposure * 60.0) * (1.5 + ratio * 2.5),
				cos(_light_exposure * 52.0) * (1.2 + ratio * 2.0)
			)
		_drain_sfx_timer -= delta
		if _drain_sfx_timer <= 0.0:
			_drain_sfx_timer = 0.24
			AudioManager.play_sfx("shield_drain", -10.0, 0.14)
		if _light_exposure >= light_purify_time:
			_purify_by_light()
			return
	else:
		if _light_exposure > 0.0:
			_light_exposure = maxf(0.0, _light_exposure - delta * 0.4)
		if is_instance_valid(anim_sprite):
			anim_sprite.modulate = Color.WHITE
			anim_sprite.position = _sprite_base_pos

	if not is_instance_valid(player):
		var players := get_tree().get_nodes_in_group("player")
		if not players.is_empty():
			player = players[0] as CharacterBody2D

	if is_instance_valid(player) and player.get("is_dead") != true:
		_weave_phase += delta * weave_frequency
		var to_player: Vector2 = player.global_position - global_position
		if to_player.length_squared() > 1.0:
			var desired_dir: Vector2 = to_player.normalized()
			var angle_diff: float = _heading.angle_to(desired_dir)
			var max_turn: float = turn_rate * delta
			_heading = _heading.rotated(clampf(angle_diff, -max_turn, max_turn)).normalized()

		var perp := Vector2(-_heading.y, _heading.x)
		var speed_scale: float = 0.55 if _is_lit else 1.0
		velocity = _heading * (speed * speed_scale) + perp * (sin(_weave_phase) * weave_amplitude * speed_scale)
		if is_instance_valid(anim_sprite) and absf(velocity.x) > 4.0:
			anim_sprite.flip_h = velocity.x < 0.0
	else:
		velocity = velocity.move_toward(Vector2.ZERO, 240.0 * delta)

	move_and_slide()


func damage(amount: int = 1, _source_pos: Vector2 = Vector2.ZERO) -> void:
	if is_dead:
		return

	health -= amount
	if health <= 0:
		GameState.register_combat_hit(1)
		AudioManager.play_sfx("enemy_death", -5.0, 0.12)
		EffectsManager.spawn_burst_particles(global_position, Color(0.75, 0.42, 0.92, 0.95), 12, 130.0, 140.0, 2.6)
		die()


func _purify_by_light() -> void:
	if is_dead:
		return
	GameState.register_combat_hit(1)
	AudioManager.play_sfx("shield_break", -6.0, 0.14)
	EffectsManager.spawn_burst_particles(global_position, Color(0.55, 0.95, 1.0, 1.0), 16, 155.0, 110.0, 2.8)
	EffectsManager.spawn_floating_text(global_position + Vector2(0, -18), "PURIFICADA!", Color(0.60, 0.95, 1.0), 0.85)
	die()


func die() -> void:
	if is_dead:
		return
	is_dead = true
	_is_lit = false
	velocity = Vector2.ZERO
	hit_zone.set_deferred("monitoring", false)
	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)

	if is_instance_valid(anim_sprite) and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("SummonDeath"):
		anim_sprite.modulate = Color.WHITE
		anim_sprite.position = _sprite_base_pos
		anim_sprite.play("SummonDeath")
	else:
		queue_free()


func _connect_to_flashlight() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree() or is_dead:
		return
	if not is_instance_valid(player):
		var players := get_tree().get_nodes_in_group("player")
		if players.is_empty():
			return
		player = players[0] as CharacterBody2D
	var fl := player.get_node_or_null("FlashlightDummy")
	if fl == null:
		return
	_flashlight = fl
	if _flashlight.has_signal("target_entered") and not _flashlight.target_entered.is_connected(_on_light_entered):
		_flashlight.target_entered.connect(_on_light_entered)
	if _flashlight.has_signal("target_exited") and not _flashlight.target_exited.is_connected(_on_light_exited):
		_flashlight.target_exited.connect(_on_light_exited)
	if _flashlight.has_signal("flashlight_toggled") and not _flashlight.flashlight_toggled.is_connected(_on_flashlight_toggled):
		_flashlight.flashlight_toggled.connect(_on_flashlight_toggled)


func _disconnect_flashlight() -> void:
	if not is_instance_valid(_flashlight):
		return
	if _flashlight.has_signal("target_entered") and _flashlight.target_entered.is_connected(_on_light_entered):
		_flashlight.target_entered.disconnect(_on_light_entered)
	if _flashlight.has_signal("target_exited") and _flashlight.target_exited.is_connected(_on_light_exited):
		_flashlight.target_exited.disconnect(_on_light_exited)
	if _flashlight.has_signal("flashlight_toggled") and _flashlight.flashlight_toggled.is_connected(_on_flashlight_toggled):
		_flashlight.flashlight_toggled.disconnect(_on_flashlight_toggled)
	_flashlight = null


func _on_light_entered(body: Node2D) -> void:
	if body == self:
		_is_lit = true


func _on_light_exited(body: Node2D) -> void:
	if body == self:
		_is_lit = false


func _on_flashlight_toggled(is_on: bool) -> void:
	if not is_on:
		_is_lit = false


func _on_animation_finished() -> void:
	if not is_instance_valid(anim_sprite):
		return
	if anim_sprite.animation == "SummonAppear":
		_is_appearing = false
		if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("SummonIdle"):
			anim_sprite.play("SummonIdle")
		if is_instance_valid(hit_zone):
			for body in hit_zone.get_overlapping_bodies():
				if body is Node2D:
					_on_body_entered(body as Node2D)
					if is_dead:
						break
	elif anim_sprite.animation == "SummonDeath":
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if is_dead or _is_appearing:
		return

	if body.is_in_group("player"):
		if body.get("is_dead") == true or body.get("invencivel") == true:
			return
		if body.get("_dash_timer") != null and float(body.get("_dash_timer")) > 0.0:
			return
		if body.has_method("damage"):
			body.damage(global_position, self)
			die()
