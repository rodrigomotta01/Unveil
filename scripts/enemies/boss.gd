extends CharacterBody2D

signal health_changed(current: int, max_val: int)
signal armor_changed(current: float, max_val: float)
signal defeated

enum State {
	IDLE,
	CHASE,
	WINDUP,
	ATTACK,
	REPOSITION,
	CAST_RECHARGE,
	CAST_SUMMON,
	DEAD,
}

const VICTORY_SCREEN_PATH: String = "res://scenes/ui/victory_screen.tscn"

const ATTACK_TRIGGER_RANGE: float = 105.0
const CHASE_STOP_DISTANCE: float = 65.0
const WINDUP_DURATION: float = 0.38
const ATTACK_MAX_DURATION: float = 2.15
const REPOSITION_DURATION: float = 0.34
const REPOSITION_SPEED: float = 520.0
const REPOSITION_COOLDOWN: float = 7.5
const REPOSITION_MIN_RANGE: float = 210.0
const CAST_RECHARGE_MAX_DURATION: float = 1.85
const CAST_SUMMON_MAX_DURATION: float = 1.25
const DEATH_MAX_DURATION: float = 2.4

const PHASE2_SPEED: float = 140.0
const PHASE2_ATTACK_COOLDOWN: float = 1.65

@export var max_health: int = 12
@export var speed: float = 115.0
@export var skill_cooldown_time: float = 16.0
@export var soul_scene: PackedScene = preload("res://scenes/entities/boss_soul.tscn")
@export var attack_cooldown_time: float = 2.2

@export_group("Light Armor")
@export_range(0.1, 999.0, 0.1) var light_armor_max: float = 3.0
@export_range(0.0, 999.0, 0.1) var light_armor_drain_per_second: float = 1.3
@export var light_armor_debug_log: bool = false

var current_health: int = 12
var player: CharacterBody2D = null
var state: State = State.IDLE
var is_dead: bool = false
var souls_summoned: bool = false

var _spawn_position: Vector2 = Vector2.ZERO
var _skill_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _reposition_cooldown_timer: float = 0.0
var _state_timer: float = 0.0
var _dealt_swing_damage: bool = false
var _reposition_dir: Vector2 = Vector2.RIGHT

var _light_armor: LightArmor = null
var _stunned_by_light: bool = false
var _hurt_flash_tween: Tween = null
var _victory_shown: bool = false

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hitbox_ataque_shape: CollisionShape2D = $HitboxAtaque/CollisionShape2D
@onready var area_ataque_detect: Area2D = $AreaAtaqueDetect
@onready var hitbox_ataque: Area2D = $HitboxAtaque


func _ready() -> void:
	add_to_group("Enemies")
	_spawn_position = global_position
	current_health = max_health
	_skill_timer = skill_cooldown_time
	_setup_boss_armor()

	player = null

	if not area_ataque_detect.body_entered.is_connected(_on_area_ataque_detect_body_entered):
		area_ataque_detect.body_entered.connect(_on_area_ataque_detect_body_entered)
	if not hitbox_ataque.body_entered.is_connected(_on_hitbox_ataque_body_entered):
		hitbox_ataque.body_entered.connect(_on_hitbox_ataque_body_entered)
	if not anim_sprite.animation_finished.is_connected(_on_animation_finished):
		anim_sprite.animation_finished.connect(_on_animation_finished)

	hitbox_ataque_shape.set_deferred("disabled", true)
	anim_sprite.play("Idle")
	health_changed.emit(current_health, max_health)


func _setup_boss_armor() -> void:
	var armor: LightArmor = LightArmor.new()
	armor.max_armor = light_armor_max
	armor.drain_per_second = light_armor_drain_per_second
	armor.debug_log = light_armor_debug_log
	# O Boss exibe sua barra de escudo na HUD principal da arena.
	armor.show_visual_bar = false
	armor.lit_changed.connect(_on_light_armor_lit_changed)
	armor.armor_broken.connect(_on_boss_armor_broken)
	armor.armor_changed.connect(_on_light_armor_changed)

	add_child(armor)
	_light_armor = armor
	armor_changed.emit(armor.armor, armor.max_armor)


func get_armor_value() -> float:
	return _light_armor.armor if is_instance_valid(_light_armor) else 0.0


func get_armor_max() -> float:
	return _light_armor.max_armor if is_instance_valid(_light_armor) else light_armor_max


func reset_boss() -> void:
	if is_dead:
		return
	global_position = _spawn_position
	velocity = Vector2.ZERO
	current_health = max_health
	player = null
	state = State.IDLE
	souls_summoned = false
	_stunned_by_light = false
	_attack_cooldown_timer = 0.0
	_reposition_cooldown_timer = 0.0
	_skill_timer = skill_cooldown_time
	_state_timer = 0.0
	_dealt_swing_damage = false

	if is_instance_valid(_hurt_flash_tween):
		_hurt_flash_tween.kill()
	anim_sprite.modulate = Color.WHITE
	anim_sprite.speed_scale = 1.0

	if is_instance_valid(hitbox_ataque_shape):
		hitbox_ataque_shape.set_deferred("disabled", true)
	if is_instance_valid(_light_armor):
		_light_armor.reset_armor()
	_clear_active_souls()

	anim_sprite.play("Idle")
	health_changed.emit(current_health, max_health)


func _clear_active_souls() -> void:
	for soul in get_tree().get_nodes_in_group("boss_souls"):
		if is_instance_valid(soul):
			soul.queue_free()


func _is_phase_2() -> bool:
	return current_health <= int(max_health / 2.0)


func _current_speed() -> float:
	return PHASE2_SPEED if _is_phase_2() else speed


func _current_attack_cooldown() -> float:
	return PHASE2_ATTACK_COOLDOWN if _is_phase_2() else attack_cooldown_time


func _is_player_alive() -> bool:
	return is_instance_valid(player) and not (player.get("is_dead") == true)


func _on_light_armor_changed(current: float, max_val: float) -> void:
	armor_changed.emit(current, max_val)


func _on_boss_armor_broken() -> void:
	if state == State.DEAD:
		return
	anim_sprite.speed_scale = 1.0
	var tween: Tween = create_tween()
	tween.tween_property(anim_sprite, "modulate", Color(0.0, 2.0, 2.0, 1.0), 0.1)
	tween.tween_property(anim_sprite, "modulate", Color.WHITE, 0.15)


func _on_light_armor_lit_changed(is_lit: bool) -> void:
	if state == State.DEAD:
		return
	_stunned_by_light = is_lit
	if _stunned_by_light:
		hitbox_ataque_shape.set_deferred("disabled", true)
		anim_sprite.speed_scale = 0.35
		if state == State.WINDUP or state == State.ATTACK or state == State.REPOSITION:
			anim_sprite.modulate = Color.WHITE
			state = State.CHASE
			_state_timer = 0.0
			anim_sprite.play("Idle")
	else:
		anim_sprite.speed_scale = 1.0


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		_state_timer -= delta
		if _state_timer <= 0.0:
			_finish_death()
		return

	if _attack_cooldown_timer > 0.0:
		_attack_cooldown_timer = maxf(0.0, _attack_cooldown_timer - delta)

	if _reposition_cooldown_timer > 0.0:
		_reposition_cooldown_timer = maxf(0.0, _reposition_cooldown_timer - delta)

	if _is_player_alive() and _skill_timer > 0.0:
		_skill_timer = maxf(0.0, _skill_timer - delta)

	# Estados de conjuração sempre progridem por timer de segurança para nunca travarem
	if state == State.CAST_RECHARGE:
		velocity = Vector2.ZERO
		hitbox_ataque_shape.disabled = true
		_state_timer -= delta
		if _state_timer <= 0.0:
			_exit_cast_to_chase()
		move_and_slide()
		return

	if state == State.CAST_SUMMON:
		velocity = Vector2.ZERO
		hitbox_ataque_shape.disabled = true
		_state_timer -= delta
		if _state_timer <= 0.0:
			_exit_cast_to_chase()
		move_and_slide()
		return

	if _stunned_by_light:
		velocity = Vector2.ZERO
		hitbox_ataque_shape.disabled = true
		if anim_sprite.animation != "Idle":
			anim_sprite.play("Idle")
		move_and_slide()
		return

	match state:
		State.IDLE:
			velocity = Vector2.ZERO
			hitbox_ataque_shape.disabled = true
			if anim_sprite.animation != "Idle":
				anim_sprite.play("Idle")
			if _is_player_alive():
				state = State.CHASE

		State.CHASE:
			hitbox_ataque_shape.disabled = true
			if not _is_player_alive():
				state = State.IDLE
				velocity = Vector2.ZERO
				move_and_slide()
				return

			if _is_phase_2() and not souls_summoned:
				_enter_cast_summon()
				move_and_slide()
				return

			if _light_armor != null and not _light_armor.is_intact() and _skill_timer <= 0.0:
				_enter_cast_recharge()
				move_and_slide()
				return

			var to_player: Vector2 = player.global_position - global_position
			var distance_to_player: float = to_player.length()
			var direction: Vector2 = to_player.normalized() if distance_to_player > 0.001 else Vector2.RIGHT
			_face_direction(direction.x)

			if distance_to_player <= ATTACK_TRIGGER_RANGE and _attack_cooldown_timer <= 0.0:
				_enter_windup()
			elif _is_phase_2() and _reposition_cooldown_timer <= 0.0 and distance_to_player > REPOSITION_MIN_RANGE:
				_enter_reposition()
			else:
				if distance_to_player > CHASE_STOP_DISTANCE:
					velocity = direction * _current_speed()
				else:
					velocity = Vector2.ZERO
				if anim_sprite.animation != "Idle":
					anim_sprite.play("Idle")

		State.WINDUP:
			velocity = Vector2.ZERO
			hitbox_ataque_shape.disabled = true
			_state_timer -= delta
			if _is_player_alive():
				_face_direction(player.global_position.x - global_position.x)
			if _state_timer <= 0.0:
				_enter_attack()

		State.ATTACK:
			velocity = Vector2.ZERO
			_state_timer -= delta
			var f: int = anim_sprite.frame
			var is_active_swing: bool = anim_sprite.animation == "Attack" and (f == 2 or f == 3 or f == 9 or f == 10)
			hitbox_ataque_shape.disabled = not is_active_swing
			if is_active_swing and not _dealt_swing_damage:
				_try_damage_overlapping_player()
			if _state_timer <= 0.0:
				_finish_attack()

		State.REPOSITION:
			_state_timer -= delta
			hitbox_ataque_shape.disabled = true
			velocity = _reposition_dir * REPOSITION_SPEED
			if _state_timer <= 0.0:
				anim_sprite.modulate = Color.WHITE
				state = State.CHASE

	move_and_slide()


func _face_direction(dx: float) -> void:
	if dx < -0.01:
		anim_sprite.flip_h = true
		area_ataque_detect.scale.x = -1.0
		hitbox_ataque.scale.x = -1.0
	elif dx > 0.01:
		anim_sprite.flip_h = false
		area_ataque_detect.scale.x = 1.0
		hitbox_ataque.scale.x = 1.0


func _enter_windup() -> void:
	state = State.WINDUP
	_state_timer = WINDUP_DURATION
	velocity = Vector2.ZERO
	hitbox_ataque_shape.disabled = true
	anim_sprite.modulate = Color(1.65, 0.5, 0.95, 1.0)
	anim_sprite.play("Idle")
	AudioManager.play_sfx("attack", -4.0, 0.12)


func _enter_attack() -> void:
	state = State.ATTACK
	_state_timer = ATTACK_MAX_DURATION
	_dealt_swing_damage = false
	velocity = Vector2.ZERO
	anim_sprite.modulate = Color.WHITE
	anim_sprite.play("Attack")


func _finish_attack() -> void:
	hitbox_ataque_shape.set_deferred("disabled", true)
	_attack_cooldown_timer = _current_attack_cooldown()
	anim_sprite.modulate = Color.WHITE
	state = State.CHASE
	if anim_sprite.animation != "Idle":
		anim_sprite.play("Idle")


func _enter_reposition() -> void:
	if not _is_player_alive():
		return
	state = State.REPOSITION
	_state_timer = REPOSITION_DURATION
	_reposition_cooldown_timer = REPOSITION_COOLDOWN
	var side: float = 1.0 if player.global_position.x >= global_position.x else -1.0
	var target_pos: Vector2 = player.global_position + Vector2(side * 95.0, -24.0)
	var delta_pos: Vector2 = target_pos - global_position
	_reposition_dir = delta_pos.normalized() if delta_pos.length_squared() > 1.0 else Vector2(side, 0.0)
	_face_direction(-side)
	anim_sprite.modulate = Color(0.55, 0.35, 0.95, 0.78)
	anim_sprite.play("Idle")
	AudioManager.play_sfx("dash", -4.0)


func _enter_cast_recharge() -> void:
	state = State.CAST_RECHARGE
	_state_timer = CAST_RECHARGE_MAX_DURATION
	velocity = Vector2.ZERO
	hitbox_ataque_shape.set_deferred("disabled", true)
	anim_sprite.modulate = Color(0.7, 1.4, 1.85, 1.0)
	AudioManager.play_sfx("boss_summon", -2.0)
	anim_sprite.play("Skill1")

	if is_instance_valid(_light_armor):
		_light_armor.reset_armor()

	_skill_timer = skill_cooldown_time


func _enter_cast_summon() -> void:
	souls_summoned = true
	state = State.CAST_SUMMON
	_state_timer = CAST_SUMMON_MAX_DURATION
	velocity = Vector2.ZERO
	hitbox_ataque_shape.set_deferred("disabled", true)
	anim_sprite.modulate = Color(1.35, 0.65, 1.65, 1.0)
	AudioManager.play_sfx("boss_summon")
	anim_sprite.play("Summon")

	if soul_scene:
		var spawn_parent: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
		if spawn_parent != null:
			var offsets: Array[Vector2] = [Vector2(-90.0, -50.0), Vector2(0.0, -85.0), Vector2(90.0, -50.0)]
			for offset in offsets:
				var soul: Node2D = soul_scene.instantiate() as Node2D
				soul.global_position = global_position + offset
				spawn_parent.add_child(soul)


func _exit_cast_to_chase() -> void:
	anim_sprite.modulate = Color.WHITE
	state = State.CHASE if _is_player_alive() else State.IDLE
	anim_sprite.play("Idle")


func damage(amount: int = 1, _damage_source_position: Vector2 = Vector2.ZERO) -> void:
	if state == State.DEAD or is_dead:
		return

	if _light_armor != null and _light_armor.is_intact():
		return

	current_health = maxi(0, current_health - amount)
	health_changed.emit(current_health, max_health)
	_play_hurt_flash()

	if current_health <= 0:
		die()
		return

	if _is_phase_2() and not souls_summoned and state != State.CAST_SUMMON:
		_enter_cast_summon()


func _play_hurt_flash() -> void:
	if not is_instance_valid(anim_sprite):
		return
	if is_instance_valid(_hurt_flash_tween):
		_hurt_flash_tween.kill()
	var restore_color: Color = Color.WHITE
	if state == State.WINDUP:
		restore_color = Color(1.65, 0.5, 0.95, 1.0)
	anim_sprite.modulate = Color(2.0, 0.45, 0.55, 1.0)
	_hurt_flash_tween = create_tween()
	_hurt_flash_tween.tween_property(anim_sprite, "modulate", restore_color, 0.16)


func die() -> void:
	if is_dead or state == State.DEAD:
		return
	is_dead = true
	state = State.DEAD
	_state_timer = DEATH_MAX_DURATION
	velocity = Vector2.ZERO

	if is_instance_valid(_hurt_flash_tween):
		_hurt_flash_tween.kill()
	anim_sprite.modulate = Color.WHITE
	anim_sprite.speed_scale = 1.0

	AudioManager.play_sfx("boss_death")
	_clear_active_souls()

	hitbox_ataque_shape.set_deferred("disabled", true)
	if has_node("CollisionShape2D"):
		$CollisionShape2D.set_deferred("disabled", true)

	if is_instance_valid(_light_armor):
		_light_armor.queue_free()
		_light_armor = null

	if get_tree().current_scene != null:
		var arena: Node = get_tree().current_scene.find_child("ArenaBoss", true, false)
		if arena and arena.has_method("encerrar_arena"):
			arena.encerrar_arena()

	defeated.emit()
	if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("Death"):
		anim_sprite.play("Death")
	else:
		_finish_death()


func _finish_death() -> void:
	if _victory_shown:
		return
	_victory_shown = true
	_show_victory_screen()
	call_deferred("queue_free")


func _show_victory_screen() -> void:
	if not ResourceLoader.exists(VICTORY_SCREEN_PATH):
		return
	var packed: PackedScene = load(VICTORY_SCREEN_PATH) as PackedScene
	if packed and get_tree().root.get_node_or_null("VictoryScreen") == null:
		var screen: Node = packed.instantiate()
		screen.name = "VictoryScreen"
		get_tree().root.add_child(screen)


func _try_damage_overlapping_player() -> void:
	if _dealt_swing_damage or not is_instance_valid(hitbox_ataque):
		return
	for body in hitbox_ataque.get_overlapping_bodies():
		if body.is_in_group("player") and body.has_method("damage"):
			body.damage(global_position)
			_dealt_swing_damage = true
			return


func _on_area_ataque_detect_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and player == null:
		player = body as CharacterBody2D


func _on_hitbox_ataque_body_entered(body: Node2D) -> void:
	if state == State.ATTACK and not _dealt_swing_damage and not is_dead:
		if body.is_in_group("player") and body.has_method("damage"):
			body.damage(global_position)
			_dealt_swing_damage = true


func _on_animation_finished() -> void:
	if anim_sprite.animation == "Attack" and state == State.ATTACK:
		_finish_attack()
	elif anim_sprite.animation == "Skill1" and state == State.CAST_RECHARGE:
		_exit_cast_to_chase()
	elif anim_sprite.animation == "Summon" and state == State.CAST_SUMMON:
		_exit_cast_to_chase()
	elif anim_sprite.animation == "Death":
		_finish_death()
