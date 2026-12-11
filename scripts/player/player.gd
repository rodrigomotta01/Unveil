extends CharacterBody2D

signal died

@onready var ray: RayCast2D = $RayCast2D
@onready var shadow: Sprite2D = $Shadow
@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D
@onready var gpu_particles_2d: GPUParticles2D = $GPUParticles2D
@onready var point_light_2d: PointLight2D = $GPUParticles2D/PointLight2D
@onready var collision_ataque: CollisionShape2D = $AreaAtaque/CollisionAtaque

var hearts_list: Array[Node] = []
var lifebar: AnimatedSprite2D = null

var is_attacking: bool = false
const MAX_HEALTH: int = 3
var health: int = MAX_HEALTH
var is_dead: bool = false
const SPEED: float = 400.0
const JUMP_VELOCITY: float = -400.0
const JUMP_CUT_MULTIPLIER: float = 0.5
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.12

# --- DASH ---
const DASH_SPEED: float = 720.0
const DASH_DURATION: float = 0.14
const DASH_COOLDOWN: float = 0.65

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
var _dash_cooldown_timer: float = 0.0
var _dash_direction: float = 1.0
var _facing_direction: float = 1.0
var _is_hitstopping: bool = false


func _ready() -> void:
	moedas = GameState.coins
	var hearts_node := get_tree().get_first_node_in_group("hearts")
	if is_instance_valid(hearts_node):
		hearts_list = hearts_node.get_children()
	lifebar = get_tree().get_first_node_in_group("lifebar") as AnimatedSprite2D


func _physics_process(delta: float) -> void:
	if is_dead:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if _dash_cooldown_timer > 0.0:
		_dash_cooldown_timer = maxf(0.0, _dash_cooldown_timer - delta)

	# --- CONTROLE DE FRAMES DE COLISÃO EM SEGUNDO PLANO ---
	if is_attacking and animated_sprite_2d.animation == "Attack":
		collision_ataque.disabled = not (animated_sprite_2d.frame in [5, 6, 7])
	elif collision_ataque:
		collision_ataque.disabled = true

	if is_praying:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	# --- COYOTE TIME & JUMP BUFFER ---
	if is_on_floor():
		if not was_on_floor and velocity.y >= 0.0:
			AudioManager.play_sfx("land", -6.0)
		_coyote_timer = COYOTE_TIME
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)

	if Input.is_action_just_pressed("ui_accept"):
		_jump_buffer_timer = JUMP_BUFFER_TIME
	else:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)

	# --- DASH ---
	if _dash_timer > 0.0:
		_dash_timer -= delta
		velocity.x = _dash_direction * DASH_SPEED
		velocity.y = 0.0
		move_and_slide()
		_update_animations()
		_handle_platform_collisions()
		return

	# --- GRAVIDADE ---
	if not is_on_floor():
		velocity += get_gravity() * delta

	# --- TIMERS / KNOCKBACK & MOVIMENTAÇÃO ---
	if _knockback_timer > 0.0:
		_knockback_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, KNOCKBACK_FRICTION * delta)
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

		# Altura de pulo variável ao soltar o botão cedo
		if Input.is_action_just_released("ui_accept") and velocity.y < 0.0:
			velocity.y *= JUMP_CUT_MULTIPLIER

		# Movimentação Horizontal (Livre para andar e virar enquanto ataca!)
		var direction := Input.get_axis("Left", "Right")
		if direction != 0.0:
			_facing_direction = signf(direction)
			velocity.x = direction * SPEED
			animated_sprite_2d.flip_h = direction < 0.0
			$AreaAtaque.scale.x = -1 if direction < 0.0 else 1
		else:
			velocity.x = move_toward(velocity.x, 0.0, SPEED)

		# Ativação de Dash (Shift)
		if Input.is_action_just_pressed("Dash") and _dash_cooldown_timer <= 0.0:
			_start_dash(direction)

	move_and_slide()
	_update_animations()
	_handle_platform_collisions()


func _start_dash(input_direction: float) -> void:
	_dash_direction = signf(input_direction) if input_direction != 0.0 else _facing_direction
	_dash_timer = DASH_DURATION
	_dash_cooldown_timer = DASH_COOLDOWN
	velocity = Vector2(_dash_direction * DASH_SPEED, 0.0)
	AudioManager.play_sfx("dash", -2.0)
	_spawn_dash_afterimage()


func _spawn_dash_afterimage() -> void:
	if not is_instance_valid(animated_sprite_2d) or animated_sprite_2d.sprite_frames == null:
		return
	var tex := animated_sprite_2d.sprite_frames.get_frame_texture(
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
	ghost.modulate = Color(0.7, 0.9, 1.0, 0.65)
	get_tree().current_scene.add_child(ghost)
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.22)
	tween.tween_callback(ghost.queue_free)


func _update_animations() -> void:
	if is_attacking:
		return
	if not is_on_floor():
		if was_on_floor:
			animated_sprite_2d.play("Jumping")
			animated_sprite_2d.offset.y = 0
		was_on_floor = false
	else:
		was_on_floor = true
		var direction := Input.get_axis("Left", "Right")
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


func _process(_delta: float) -> void:
	if ray.is_colliding():
		var hit := ray.get_collision_point()
		var normal := ray.get_collision_normal()

		if normal.angle_to(Vector2.UP) < deg_to_rad(45):
			shadow.global_position = Vector2(global_position.x, hit.y)
			shadow.rotation = normal.angle() + PI / 2
			shadow.visible = true
		else:
			shadow.visible = false
	else:
		shadow.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("Attack") and not is_attacking and not is_dead and not is_praying:
		ataque_player()


func ataque_player() -> void:
	is_attacking = true
	AudioManager.play_sfx("attack", -2.0)
	animated_sprite_2d.play("Attack")
	animated_sprite_2d.offset.y = 0


func damage(damage_source_position: Vector2 = Vector2.ZERO) -> void:
	if is_dead or health <= 0 or invencivel or _dash_timer > 0.0:
		return

	invencivel = true
	health -= 1
	AudioManager.play_sfx("player_hurt")

	# --- Knockback ---
	if damage_source_position != Vector2.ZERO:
		var dir := global_position - damage_source_position
		if abs(dir.y) > abs(dir.x):
			velocity.x = 0.0
			velocity.y = KNOCKBACK_V
		else:
			velocity.x = sign(dir.x) * KNOCKBACK_H
			velocity.y = KNOCKBACK_V_SIDE
		_knockback_timer = KNOCKBACK_DURATION

	# Efeito piscar
	var tween := get_tree().create_tween()
	tween.tween_method(SetShader_BlinkIntensity, 1.0, 0.0, 0.4)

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

	# Efeito luz final
	await get_tree().create_timer(gpu_particles_2d.lifetime).timeout
	point_light_2d.enabled = false

	await get_tree().create_timer(0.3).timeout
	invencivel = false


func respawn_at(new_global_position: Vector2) -> void:
	global_position = new_global_position
	velocity = Vector2.ZERO
	_knockback_timer = 0.0
	_dash_timer = 0.0
	_dash_cooldown_timer = 0.0
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	invencivel = false
	is_attacking = false
	is_praying = false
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


func _on_area_ataque_body_entered(body: Node2D) -> void:
	if body == self or not body.has_method("damage"):
		return
	var armor = body.get("_light_armor")
	var shielded: bool = armor != null and armor.has_method("is_intact") and armor.is_intact()
	body.damage(1, global_position)
	if not shielded:
		AudioManager.play_sfx("hit")
		_trigger_hitstop()


func _trigger_hitstop() -> void:
	if _is_hitstopping:
		return
	_is_hitstopping = true
	Engine.time_scale = HITSTOP_TIME_SCALE
	await get_tree().create_timer(HITSTOP_DURATION, true, false, true).timeout
	Engine.time_scale = 1.0
	_is_hitstopping = false
