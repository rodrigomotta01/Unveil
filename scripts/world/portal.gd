class_name Portal
extends Node2D

@export_file("*.tscn") var next_scene_path: String = "res://scenes/levels/Fase2.tscn"

var _player_in_range: bool = false
var _is_transitioning: bool = false
var _key_tween: Tween = null


func _process(_delta: float) -> void:
	if not _player_in_range or _is_transitioning:
		return

	if Input.is_action_just_pressed("Interact"):
		_start_transition()


func _start_transition() -> void:
	_is_transitioning = true
	AudioManager.play_sfx("portal")

	var player: Node = get_tree().get_first_node_in_group("player")
	$PortalAnimation.play("default")

	if is_instance_valid(player):
		player.set_physics_process(false)

	await get_tree().create_timer(0.8).timeout
	if not is_inside_tree():
		return

	if is_instance_valid(player):
		player.visible = false

	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree():
		return

	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	await tween.finished
	if not is_inside_tree():
		return

	if next_scene_path != "":
		GameState.load_level(next_scene_path)


func _on_area_2d_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_in_range = true
		if is_instance_valid(_key_tween):
			_key_tween.kill()
		$Key.visible = true
		_key_tween = create_tween()
		_key_tween.tween_property($Key, "modulate:a", 1.0, 0.3).from(0.0)


func _on_area_2d_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_in_range = false
		if is_instance_valid(_key_tween):
			_key_tween.kill()
		_key_tween = create_tween()
		_key_tween.tween_property($Key, "modulate:a", 0.0, 0.3).from(1.0)
		await _key_tween.finished
		if is_inside_tree() and not _player_in_range and is_instance_valid($Key):
			$Key.visible = false
