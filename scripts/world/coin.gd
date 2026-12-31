extends Area2D

const BOB_AMPLITUDE: float = 4.5
const BOB_SPEED: float = 3.6
const MAGNET_RADIUS: float = 56.0
const MAGNET_MIN_SPEED: float = 130.0
const MAGNET_MAX_SPEED: float = 300.0

@export var coin_id: String = ""

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D

var _coin_id: String = ""
var _collected: bool = false
var _bob_time: float = 0.0
var _bob_phase: float = 0.0
var _base_sprite_y: float = 0.0
var _player_ref: Node2D = null
var _contact_shadow: ContactShadow = null


func _ready() -> void:
	_coin_id = coin_id if coin_id != "" else _build_coin_id()
	if GameState.is_coin_collected(_coin_id):
		queue_free()
		return

	_bob_phase = randf() * TAU
	if is_instance_valid(animated_sprite_2d):
		animated_sprite_2d.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_base_sprite_y = animated_sprite_2d.position.y
		if not animated_sprite_2d.frame_changed.is_connected(_on_frame_changed):
			animated_sprite_2d.frame_changed.connect(_on_frame_changed)
	var coin_light := get_node_or_null("PointLight2D") as PointLight2D
	if not is_instance_valid(coin_light) and is_instance_valid(animated_sprite_2d):
		coin_light = animated_sprite_2d.get_node_or_null("PointLight2D") as PointLight2D
	if is_instance_valid(coin_light):
		coin_light.color = Color("#DCEAF8")
	_contact_shadow = ContactShadow.attach_dynamic(self, 22.0, 7.0, 14.0, 0.44, 140.0)


func _build_coin_id() -> String:
	var scene_path: String = ""
	var tree := get_tree()
	if tree != null and is_instance_valid(tree.current_scene):
		scene_path = tree.current_scene.scene_file_path
	var rx: int = int(round(global_position.x))
	var ry: int = int(round(global_position.y))
	return "%s::%s::%d_%d" % [scene_path, name, rx, ry]


func _process(delta: float) -> void:
	if _collected:
		return

	_bob_time += delta
	if is_instance_valid(animated_sprite_2d):
		animated_sprite_2d.position.y = _base_sprite_y + sin(_bob_time * BOB_SPEED + _bob_phase) * BOB_AMPLITUDE

	if not is_instance_valid(_player_ref):
		var tree := get_tree()
		if tree != null:
			_player_ref = tree.get_first_node_in_group("player") as Node2D

	if is_instance_valid(_player_ref) and _player_ref.get("is_dead") != true:
		var dist: float = global_position.distance_to(_player_ref.global_position)
		if dist < MAGNET_RADIUS and dist > 2.0:
			var t: float = 1.0 - (dist / MAGNET_RADIUS)
			var pull_speed: float = lerpf(MAGNET_MIN_SPEED, MAGNET_MAX_SPEED, t)
			global_position = global_position.move_toward(_player_ref.global_position, pull_speed * delta)


func _on_body_entered(body: Node2D) -> void:
	if _collected or not body.is_in_group("player"):
		return
	if body.get("is_dead") == true:
		return

	_collected = true
	set_deferred("monitoring", false)
	set_process(false)
	if is_instance_valid(_contact_shadow):
		_contact_shadow.set_physics_process(false)
		_contact_shadow.visible = false

	var collected_now: bool = GameState.collect_coin(_coin_id, 1)
	if "moedas" in body:
		body.moedas = GameState.coins

	if collected_now:
		AudioManager.play_sfx("coin", -2.0, 0.14)
		EffectsManager.spawn_burst_particles(
			global_position,
			Color("#DCEAF8"),
			10,
			120.0,
			110.0,
			2.6
		)
		EffectsManager.spawn_floating_text(
			global_position + Vector2(0.0, -18.0),
			"+1",
			Color("#DCEAF8"),
			0.9
		)

	if is_instance_valid(animated_sprite_2d):
		animated_sprite_2d.play("collect")

	var tree := get_tree()
	if tree != null:
		await tree.create_timer(0.2).timeout
	if is_inside_tree() and is_instance_valid(self):
		queue_free()


func _on_frame_changed() -> void:
	if not is_instance_valid(animated_sprite_2d):
		return
	if animated_sprite_2d.frame >= 5 and animated_sprite_2d.frame <= 8:
		animated_sprite_2d.modulate = Color(1.45, 1.52, 1.62, 1.0)
	else:
		animated_sprite_2d.modulate = Color.WHITE


func _on_animated_sprite_2d_animation_finished() -> void:
	pass
