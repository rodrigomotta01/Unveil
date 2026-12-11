extends Area2D

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D

var _collected: bool = false


func _ready() -> void:
	animated_sprite_2d.frame_changed.connect(_on_frame_changed)


func _on_body_entered(body: Node2D) -> void:
	if _collected or not body.is_in_group("player"):
		return
	_collected = true
	set_deferred("monitoring", false)
	body.moedas += 1
	GameState.add_coins(1)
	AudioManager.play_sfx("coin")
	animated_sprite_2d.play("collect")
	await get_tree().create_timer(0.2).timeout
	queue_free()


func _on_frame_changed() -> void:
	if animated_sprite_2d.frame >= 5 and animated_sprite_2d.frame <= 8:
		animated_sprite_2d.modulate = Color(2.5, 2.5, 2.5, 1.0)
	else:
		animated_sprite_2d.modulate = Color.WHITE
