extends Node2D

@export var respawn_offset: Vector2 = Vector2.ZERO

@onready var area: Area2D = $Area2D


var _player_in_range: bool = false
var _interacting: bool = false
var _key_tween: Tween = null

func _ready() -> void:
	$AnimatedSprite2D.visible = false
	$Key.visible = false
	if not area.body_entered.is_connected(_on_body_entered):
		area.body_entered.connect(_on_body_entered)
	if not area.body_exited.is_connected(_on_body_exited):
		area.body_exited.connect(_on_body_exited)


func _process(_delta: float) -> void:
	if not _player_in_range:
		return
	if _interacting:
		return
	if Input.is_action_just_pressed("Interact"):
		_interacting = true
		AudioManager.play_sfx("checkpoint")
		var player: Node = get_tree().get_first_node_in_group("player")
		if is_instance_valid(player):
			player.is_praying = true

		$AnimatedSprite2D.modulate.a = 0.0
		$AnimatedSprite2D/PointLight2D.energy = 0.0
		$AnimatedSprite2D.visible = true

		var tween: Tween = create_tween()
		tween.set_parallel(true)
		tween.tween_property($AnimatedSprite2D, "modulate:a", 1.0, 0.4)
		tween.tween_property($AnimatedSprite2D/PointLight2D, "energy", 10.0, 0.4)

		if is_instance_valid(player):
			var anim_sprite: AnimatedSprite2D = player.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
			if anim_sprite and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation(&"Pray"):
				anim_sprite.play(&"Pray")
				await anim_sprite.animation_finished
				if not is_inside_tree():
					return
			if is_instance_valid(player):
				player.is_praying = false

		var game: Node = get_tree().get_first_node_in_group("game")
		if game and game.has_method("set_checkpoint"):
			game.set_checkpoint(global_position + respawn_offset)

		_interacting = false


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		_player_in_range = true
		if is_instance_valid(_key_tween):
			_key_tween.kill()
		$Key.visible = true
		_key_tween = create_tween()
		_key_tween.tween_property($Key, "modulate:a", 1.0, 0.3).from(0.0)


func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		_player_in_range = false
		if is_instance_valid(_key_tween):
			_key_tween.kill()
		_key_tween = create_tween()
		_key_tween.tween_property($Key, "modulate:a", 0.0, 0.3).from(1.0)
		await _key_tween.finished
		if is_inside_tree() and not _player_in_range and is_instance_valid($Key):
			$Key.visible = false
