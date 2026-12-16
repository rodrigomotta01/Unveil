extends Area2D

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D

static var _flash_texture: GradientTexture2D = null

var _collected: bool = false


func _ready() -> void:
	animated_sprite_2d.frame_changed.connect(_on_frame_changed)


func _on_body_entered(body: Node2D) -> void:
	if _collected or not body.is_in_group("player"):
		return
	_collected = true
	set_deferred("monitoring", false)
	if "moedas" in body:
		body.moedas += 1
	GameState.add_coins(1)
	AudioManager.play_sfx("coin")
	animated_sprite_2d.play("collect")

	_spawn_collect_light_and_sparkles()

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(animated_sprite_2d, "position:y", animated_sprite_2d.position.y - 18.0, 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(animated_sprite_2d, "scale", Vector2(1.45, 1.45), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_property(animated_sprite_2d, "modulate", Color(2.4, 2.2, 1.4, 1.0), 0.08).set_ease(Tween.EASE_OUT)
	tween.tween_property(animated_sprite_2d, "modulate:a", 0.0, 0.20).set_delay(0.08).set_ease(Tween.EASE_IN)
	await tween.finished
	queue_free()


func _spawn_collect_light_and_sparkles() -> void:
	var host: Node = get_parent()
	if host == null:
		host = get_tree().current_scene
	if host == null:
		return

	var flash := PointLight2D.new()
	flash.global_position = global_position
	flash.texture = _get_flash_texture()
	flash.texture_scale = 1.6
	flash.color = Color(1.0, 0.92, 0.68, 1.0)
	flash.energy = 2.4
	flash.shadow_enabled = false
	host.add_child(flash)

	var light_tween: Tween = flash.create_tween()
	light_tween.tween_property(flash, "energy", 0.0, 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	light_tween.tween_callback(flash.queue_free)

	var sparkles := CPUParticles2D.new()
	sparkles.global_position = global_position
	sparkles.one_shot = true
	sparkles.explosiveness = 0.9
	sparkles.amount = 12
	sparkles.lifetime = 0.42
	sparkles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	sparkles.emission_sphere_radius = 10.0
	sparkles.direction = Vector2(0.0, -1.0)
	sparkles.spread = 65.0
	sparkles.gravity = Vector2(0.0, -70.0)
	sparkles.initial_velocity_min = 28.0
	sparkles.initial_velocity_max = 68.0
	sparkles.scale_amount_min = 1.6
	sparkles.scale_amount_max = 3.2
	sparkles.color = Color(1.4, 1.25, 0.78, 0.95)
	sparkles.z_index = 15
	host.add_child(sparkles)
	sparkles.emitting = true

	var cleanup_timer: SceneTreeTimer = get_tree().create_timer(0.55)
	cleanup_timer.timeout.connect(func() -> void:
		if is_instance_valid(sparkles):
			sparkles.queue_free()
	)


static func _get_flash_texture() -> GradientTexture2D:
	if _flash_texture != null:
		return _flash_texture
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 0.95, 0.8, 0.45),
		Color(1.0, 0.9, 0.7, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	var tex := GradientTexture2D.new()
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = grad
	_flash_texture = tex
	return _flash_texture


func _on_frame_changed() -> void:
	if _collected:
		return
	if animated_sprite_2d.frame >= 5 and animated_sprite_2d.frame <= 8:
		animated_sprite_2d.modulate = Color(2.5, 2.5, 2.5, 1.0)
	else:
		animated_sprite_2d.modulate = Color.WHITE
