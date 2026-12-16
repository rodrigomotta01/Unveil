extends CharacterBody2D

@export_group("Light Armor")
@export var has_light_armor: bool = true
@export_range(0.1, 999.0, 0.1) var light_armor_max: float = 1.6
@export_range(0.0, 999.0, 0.1) var light_armor_drain_per_second: float = 1.35
@export var light_armor_debug_log: bool = false
@export_range(0.05, 10.0, 0.05) var light_armor_debug_interval: float = 0.5
@onready var gpu_particles_2d: GPUParticles2D = $GPUParticles2D

# Vibração na Câmera
var camera2D: Camera2D = null
var cameraShakeNoise: FastNoiseLite = null

# Configurações do Inimigo
@export var speed: float = 50.0
@export var max_health: int = 2
var current_health: int = 2

# Variáveis de Controle
var direction: int = 1 # 1 para direita, -1 para esquerda
var is_attacking: bool = false
var is_dead: bool = false
var is_hurt: bool = false

# Gravidade (pega a configuração padrão do projeto)
var gravity: float = float(ProjectSettings.get_setting("physics/2d/default_gravity"))

# Referências aos Nós
@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var wall_raycast: RayCast2D = $WallRayCast2D
@onready var player_raycast: RayCast2D = $PlayerRayCast2D
@onready var cliff_raycast: RayCast2D = $CliffRayCast2D
@onready var area_dano_espada: Area2D = $AreaDanoEspada
@onready var hitbox_espada_shape: CollisionShape2D = $AreaDanoEspada/CollisionShape2D
@onready var espinho_raycast: RayCast2D = $EspinhoRayCast2D

var _light_armor: LightArmor = null
var _stunned_by_light: bool = false

# --- KNOCKBACK / TIMERS ---
const KNOCKBACK_H: float = 400.0
const KNOCKBACK_V_SIDE: float = -250.0
const KNOCKBACK_DURATION: float = 0.18
const KNOCKBACK_FRICTION: float = 600.0
const HURT_DURATION: float = 0.35
const ATTACK_COOLDOWN_DURATION: float = 0.7

var _knockback_timer: float = 0.0
var _hurt_timer: float = 0.0
var _attack_cooldown: float = 0.0


func _ready() -> void:
	var player_node: Node = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player_node):
		camera2D = player_node.get_node_or_null("Camera2D") as Camera2D
	cameraShakeNoise = FastNoiseLite.new()
	current_health = max_health
	_setup_light_armor()
	if not area_dano_espada.body_entered.is_connected(_on_area_dano_espada_body_entered):
		area_dano_espada.body_entered.connect(_on_area_dano_espada_body_entered)


func _setup_light_armor() -> void:
	if not has_light_armor:
		return

	var armor: LightArmor = LightArmor.new()
	armor.max_armor = light_armor_max
	armor.drain_per_second = light_armor_drain_per_second
	armor.debug_log = light_armor_debug_log
	armor.debug_log_interval = light_armor_debug_interval
	armor.lit_changed.connect(_on_light_armor_lit_changed)
	armor.armor_broken.connect(_on_light_armor_broken)
	add_child(armor)
	_light_armor = armor


func _on_light_armor_lit_changed(is_lit: bool) -> void:
	if is_dead:
		return
	# Enquanto estiver iluminado, o esqueleto para e assume pose de recuo sob a luz.
	_stunned_by_light = is_lit
	if _stunned_by_light:
		if is_attacking:
			is_attacking = false
			_attack_cooldown = maxf(_attack_cooldown, 0.25)
		hitbox_espada_shape.set_deferred("disabled", true)
		if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("Hurt"):
			anim_sprite.play("Hurt")
			anim_sprite.speed_scale = 0.4
		elif anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("Idle"):
			anim_sprite.play("Idle")
	else:
		anim_sprite.speed_scale = 1.0


func _on_light_armor_broken() -> void:
	if is_dead:
		return
	anim_sprite.speed_scale = 1.0
	gpu_particles_2d.restart()
	gpu_particles_2d.emitting = true
	UseCameraTween()


func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if _attack_cooldown > 0.0 and not is_attacking:
		_attack_cooldown = maxf(0.0, _attack_cooldown - delta)

	if is_hurt:
		_hurt_timer = maxf(0.0, _hurt_timer - delta)
		if _hurt_timer <= 0.0:
			is_hurt = false

	if _stunned_by_light:
		# Ainda aplica gravidade, mas fica paralisado em tensão sob o feixe de luz.
		if not is_on_floor():
			velocity.y += gravity * delta
		velocity.x = 0.0
		if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("Hurt"):
			if anim_sprite.animation != "Hurt":
				anim_sprite.play("Hurt")
			elif not anim_sprite.is_playing():
				anim_sprite.frame = 1
		move_and_slide()
		return

	if is_hurt:
		if not is_on_floor():
			velocity.y += gravity * delta
		if _knockback_timer > 0.0:
			_knockback_timer = maxf(0.0, _knockback_timer - delta)
			velocity.x = move_toward(velocity.x, 0.0, KNOCKBACK_FRICTION * delta)
		else:
			velocity.x = 0.0
		move_and_slide()
		return

	# Aplicar gravidade
	if not is_on_floor():
		velocity.y += gravity * delta

	if is_attacking:
		velocity.x = 0.0

		# Só ativa a colisão na animação "Attack" exatamente no frame 5
		if anim_sprite.animation == "Attack" and anim_sprite.frame == 5:
			hitbox_espada_shape.disabled = false
		else:
			hitbox_espada_shape.disabled = true

		if not anim_sprite.is_playing() or anim_sprite.animation != "Attack":
			is_attacking = false
			hitbox_espada_shape.disabled = true
			_attack_cooldown = ATTACK_COOLDOWN_DURATION
	else:
		hitbox_espada_shape.disabled = true
		if _attack_cooldown <= 0.0 and _is_player_in_range():
			is_attacking = true
			velocity.x = 0.0
			anim_sprite.play("Attack")
		elif _attack_cooldown > 0.0 and _is_player_in_range():
			velocity.x = 0.0
			if anim_sprite.animation != "Idle":
				anim_sprite.play("Idle")
		else:
			_patrol_state()

	if is_attacking:
		velocity.x = 0.0

	move_and_slide()


func _on_area_entered(area: Area2D) -> void:
	if "espinho" in area.name.to_lower():
		die()


func _patrol_state() -> void:
	if wall_raycast.is_colliding():
		var collider: Object = wall_raycast.get_collider()
		if collider is Node and not (collider as Node).is_in_group("player"):
			_flip_direction()

	if not cliff_raycast.is_colliding():
		_flip_direction()

	velocity.x = direction * speed
	if anim_sprite.animation != "Walk":
		anim_sprite.play("Walk")


func _flip_direction() -> void:
	direction *= -1
	anim_sprite.flip_h = direction < 0
	wall_raycast.target_position.x *= -1
	player_raycast.target_position.x *= -1
	cliff_raycast.position.x *= -1
	hitbox_espada_shape.position.x *= -1


func _on_area_dano_espada_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and not is_dead:
		if body.has_method("damage"):
			body.damage(global_position)


func _is_player_in_range() -> bool:
	if player_raycast.is_colliding():
		var collider: Object = player_raycast.get_collider()
		if collider is Node and (collider as Node).is_in_group("player"):
			return true
	return false


func damage(amount: int = 1, damage_source_position: Vector2 = Vector2.ZERO) -> void:
	if is_dead or is_hurt:
		return
	if _light_armor != null and _light_armor.is_intact():
		return

	current_health -= amount

	if current_health <= 0:
		die()
		return

	is_hurt = true
	_hurt_timer = HURT_DURATION
	is_attacking = false
	hitbox_espada_shape.set_deferred("disabled", true)

	if damage_source_position != Vector2.ZERO:
		var dir: Vector2 = global_position - damage_source_position
		velocity.x = signf(dir.x) * KNOCKBACK_H
		velocity.y = KNOCKBACK_V_SIDE
		_knockback_timer = KNOCKBACK_DURATION

	if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("Hurt"):
		anim_sprite.play("Hurt")
	gpu_particles_2d.restart()
	gpu_particles_2d.emitting = true
	UseCameraTween()


func die() -> void:
	if is_dead:
		return
	is_dead = true
	is_hurt = false
	is_attacking = false
	_hurt_timer = 0.0
	velocity = Vector2.ZERO

	if is_instance_valid(area_dano_espada):
		area_dano_espada.set_deferred("monitoring", false)
	if is_instance_valid(hitbox_espada_shape):
		hitbox_espada_shape.set_deferred("disabled", true)
	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)
	if is_instance_valid(_light_armor):
		_light_armor.queue_free()
		_light_armor = null

	anim_sprite.speed_scale = 1.0
	if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("Die"):
		anim_sprite.play("Die")
		gpu_particles_2d.restart()
		gpu_particles_2d.emitting = true
		UseCameraTween()
		await anim_sprite.animation_finished

	if is_inside_tree():
		queue_free()


func StartCameraShake(intensity: float) -> void:
	if not is_instance_valid(camera2D):
		return
	var cameraOffset: float = cameraShakeNoise.get_noise_1d(Time.get_ticks_msec()) * intensity
	camera2D.offset.x = cameraOffset
	camera2D.offset.y = cameraOffset


func UseCameraTween() -> void:
	if not is_instance_valid(camera2D):
		return
	var camera_tween: Tween = get_tree().create_tween()
	camera_tween.tween_method(StartCameraShake, 5.0, 0.0, 0.5)
