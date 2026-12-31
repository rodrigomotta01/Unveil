class_name Portal
extends Node2D

const FONT_PIXEL_PATH: String = "res://assets/fonts/Jersey20-Regular.ttf"

static var _cached_prompt_font: Font = null

@export_file("*.tscn") var next_scene_path: String = "res://scenes/levels/Fase2.tscn"

@onready var portal_animation: AnimatedSprite2D = $PortalAnimation
@onready var key_prompt: Sprite2D = $Key

var _player_in_range: bool = false
var _is_transitioning: bool = false
var _prompt_tween: Tween = null
var _prompt_label: Label = null


func _ready() -> void:
	if is_instance_valid(key_prompt):
		key_prompt.visible = false
		key_prompt.modulate.a = 0.0
	_build_prompt_label()


func _build_prompt_label() -> void:
	if _cached_prompt_font == null and ResourceLoader.exists(FONT_PIXEL_PATH):
		_cached_prompt_font = load(FONT_PIXEL_PATH) as Font

	_prompt_label = Label.new()
	_prompt_label.name = "InteractPrompt"
	_prompt_label.text = "[E]"
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _cached_prompt_font != null:
		_prompt_label.add_theme_font_override("font", _cached_prompt_font)
	_prompt_label.add_theme_font_size_override("font_size", 14)
	_prompt_label.add_theme_color_override("font_color", Color(0.92, 0.85, 0.70, 0.96))
	_prompt_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.04, 0.95))
	_prompt_label.add_theme_constant_override("outline_size", 3)
	_prompt_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.02, 0.78))
	_prompt_label.add_theme_constant_override("shadow_offset_x", 1)
	_prompt_label.add_theme_constant_override("shadow_offset_y", 2)
	_prompt_label.size = Vector2(96.0, 24.0)
	_prompt_label.position = Vector2(-48.0, -78.0)
	_prompt_label.z_index = 25
	_prompt_label.visible = false
	_prompt_label.modulate.a = 0.0
	add_child(_prompt_label)


func _process(_delta: float) -> void:
	if not _player_in_range or _is_transitioning:
		return

	if Input.is_action_just_pressed("Interact"):
		_start_transition()


func _start_transition() -> void:
	if _is_transitioning or EffectsManager.is_transitioning():
		return

	var tree := get_tree()
	if tree == null:
		return

	var player := tree.get_first_node_in_group("player")
	if is_instance_valid(player) and player.get("is_dead") == true:
		return

	_is_transitioning = true
	_set_prompt_visible(false)
	AudioManager.play_sfx("portal")
	EffectsManager.spawn_burst_particles(
		global_position,
		Color(0.75, 0.48, 1.0),
		18,
		130.0,
		-35.0,
		3.0
	)
	EffectsManager.shake(0.22, 0.25)

	if is_instance_valid(portal_animation):
		portal_animation.play("default")

	if is_instance_valid(player):
		player.set_physics_process(false)
		if "invencivel" in player:
			player.invencivel = true

	await tree.create_timer(0.7).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return

	if is_instance_valid(player):
		player.visible = false

	tree = get_tree()
	if tree == null:
		return
	await tree.create_timer(0.55).timeout
	if not is_inside_tree() or not is_instance_valid(self):
		return

	var fade_self := create_tween()
	fade_self.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fade_self.tween_property(self, "modulate:a", 0.0, 0.25)
	await fade_self.finished
	if not is_inside_tree() or not is_instance_valid(self):
		return

	if next_scene_path != "" and ResourceLoader.exists(next_scene_path):
		var target_path: String = next_scene_path
		GameState.set_current_level(target_path)
		GameState.reset_combo()
		EffectsManager.fade_transition(func() -> void:
			var active_tree := get_tree()
			if active_tree != null:
				active_tree.change_scene_to_file(target_path)
		, 0.42)
	else:
		_is_transitioning = false


func _set_prompt_visible(show_prompt: bool) -> void:
	if is_instance_valid(key_prompt):
		key_prompt.visible = false
		key_prompt.modulate.a = 0.0
	if not is_instance_valid(_prompt_label):
		return
	if _prompt_tween != null and _prompt_tween.is_running():
		_prompt_tween.kill()

	if show_prompt:
		_prompt_label.visible = true

	_prompt_tween = create_tween()
	_prompt_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_prompt_tween.tween_property(_prompt_label, "modulate:a", 1.0 if show_prompt else 0.0, 0.25)
	if not show_prompt:
		_prompt_tween.tween_callback(func() -> void:
			if is_instance_valid(_prompt_label):
				_prompt_label.visible = false
		)


func _on_area_2d_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and not _is_transitioning:
		_player_in_range = true
		_set_prompt_visible(true)


func _on_area_2d_body_exited(body: Node2D) -> void:
	if body.is_in_group("player"):
		_player_in_range = false
		_set_prompt_visible(false)
