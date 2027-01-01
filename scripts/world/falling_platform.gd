extends AnimatableBody2D

@onready var anim: AnimationPlayer = $anim
@onready var respawn_timer: Timer = $respawn_timer
@onready var texture: Sprite2D = $texture
@onready var respawn_position: Vector2 = global_position

@export var reset_timer: float = 3.0

const SHAKE_DURATION_ESTIMATE: float = 0.4
const DEBRIS_INTERVAL: float = 0.09

var velocity: Vector2 = Vector2.ZERO
var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
var is_triggered: bool = false

var _is_shaking: bool = false
var _shake_elapsed: float = 0.0
var _debris_timer: float = 0.0
var _base_texture_scale: Vector2 = Vector2.ONE
var _respawn_tween: Tween = null


func _ready() -> void:
	add_to_group("falling_platforms")
	set_physics_process(false)
	set_process(false)
	if is_instance_valid(respawn_timer):
		respawn_timer.one_shot = true
	if is_instance_valid(texture):
		_base_texture_scale = texture.scale


func reset_platform() -> void:
	if is_instance_valid(respawn_timer):
		respawn_timer.stop()
	if is_instance_valid(anim) and anim.is_playing():
		anim.stop()
	if _respawn_tween != null and _respawn_tween.is_running():
		_respawn_tween.kill()
	set_physics_process(false)
	set_process(false)
	_is_shaking = false
	_shake_elapsed = 0.0
	is_triggered = false
	velocity = Vector2.ZERO
	global_position = respawn_position
	if is_instance_valid(texture):
		texture.offset = Vector2.ZERO
		texture.rotation = 0.0
		texture.modulate.a = 1.0
		texture.scale = _base_texture_scale


func _process(delta: float) -> void:
	if not _is_shaking or not is_instance_valid(texture):
		return

	_shake_elapsed += delta
	var progress: float = clampf(_shake_elapsed / SHAKE_DURATION_ESTIMATE, 0.0, 1.0)
	var amp: float = lerpf(1.2, 4.6, progress * progress)
	texture.offset = Vector2(
		sin(_shake_elapsed * 68.0) * amp,
		cos(_shake_elapsed * 54.0) * amp * 0.45
	)
	texture.rotation = sin(_shake_elapsed * 52.0) * lerpf(0.015, 0.055, progress)

	_debris_timer -= delta
	if _debris_timer <= 0.0:
		_debris_timer = DEBRIS_INTERVAL
		EffectsManager.spawn_burst_particles(
			global_position + Vector2(randf_range(-28.0, 28.0), 10.0),
			Color(0.64, 0.60, 0.54, 0.85),
			3,
			50.0,
			260.0,
			2.2
		)


func _physics_process(delta: float) -> void:
	velocity.y += gravity * delta
	position += velocity * delta


func has_collided_with(_collision: KinematicCollision2D, _collider: CharacterBody2D) -> void:
	if not is_triggered:
		is_triggered = true
		_is_shaking = true
		_shake_elapsed = 0.0
		_debris_timer = 0.02
		set_process(true)
		velocity = Vector2.ZERO
		if is_instance_valid(anim):
			anim.play("shake")


func _on_anim_animation_finished(_anim_name: StringName) -> void:
	_is_shaking = false
	set_process(false)
	if is_instance_valid(texture):
		texture.offset = Vector2.ZERO
		texture.rotation = 0.0

	AudioManager.play_sfx("platform_fall", -4.0)
	EffectsManager.spawn_burst_particles(
		global_position + Vector2(0.0, 8.0),
		Color(0.66, 0.62, 0.56, 0.9),
		10,
		95.0,
		320.0,
		2.8
	)

	set_physics_process(true)
	if is_instance_valid(respawn_timer):
		respawn_timer.start(reset_timer)


func _on_respawn_timer_timeout() -> void:
	set_physics_process(false)
	set_process(false)
	_is_shaking = false
	velocity = Vector2.ZERO
	global_position = respawn_position

	if is_triggered and is_instance_valid(texture):
		texture.offset = Vector2.ZERO
		texture.rotation = 0.0
		texture.modulate.a = 0.0
		texture.scale = _base_texture_scale * 0.72
		if _respawn_tween != null and _respawn_tween.is_running():
			_respawn_tween.kill()
		_respawn_tween = create_tween()
		_respawn_tween.set_parallel(true)
		_respawn_tween.tween_property(texture, "modulate:a", 1.0, 0.34) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_respawn_tween.tween_property(texture, "scale", _base_texture_scale, 0.34) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	is_triggered = false
