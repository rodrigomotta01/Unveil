extends AnimatableBody2D

@onready var anim: AnimationPlayer = $anim
@onready var respawn_timer: Timer = $respawn_timer
@onready var respawn_position: Vector2 = global_position

@export var reset_timer: float = 3.0

var velocity: Vector2 = Vector2.ZERO
var gravity: float = float(ProjectSettings.get_setting("physics/2d/default_gravity"))
var is_triggered: bool = false


func _ready() -> void:
	set_physics_process(false)
	if is_instance_valid(respawn_timer):
		respawn_timer.one_shot = true


func _physics_process(delta: float) -> void:
	velocity.y += gravity * delta
	position += velocity * delta


func has_collided_with(_collision: KinematicCollision2D, _collider: CharacterBody2D) -> void:
	if not is_triggered:
		is_triggered = true
		velocity = Vector2.ZERO
		if is_instance_valid(anim) and anim.has_animation(&"shake"):
			anim.play(&"shake")
		else:
			_on_anim_animation_finished(&"shake")


func _on_anim_animation_finished(anim_name: StringName) -> void:
	if anim_name != &"shake":
		return
	set_physics_process(true)
	if is_instance_valid(respawn_timer):
		respawn_timer.stop()
		respawn_timer.start(maxf(reset_timer, 0.1))


func _on_respawn_timer_timeout() -> void:
	set_physics_process(false)
	velocity = Vector2.ZERO
	global_position = respawn_position
	if is_triggered and is_instance_valid($texture):
		var spawn_tween: Tween = create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_IN_OUT)
		spawn_tween.tween_property($texture, "scale", Vector2.ONE, 0.2).from(Vector2.ZERO)
	is_triggered = false
