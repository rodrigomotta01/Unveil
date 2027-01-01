extends Node2D

const LIT_LIGHT_ENERGY: float = 2.2
const FONT_PIXEL_PATH: String = "res://assets/fonts/BradleyGratis.ttf"

static var _cached_hint_font: Font = null

@export var respawn_offset: Vector2 = Vector2.ZERO

@onready var area: Area2D = $Area2D
@onready var flame_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var flame_light: PointLight2D = $AnimatedSprite2D/PointLight2D
@onready var key_prompt: Sprite2D = $Key

var _checkpoint_id: String = ""
var _is_activated: bool = false
var _player_in_range: bool = false
var _interacting: bool = false
var _prompt_tween: Tween = null
var _hint_label: Label = null


func _ready() -> void:
	_checkpoint_id = _build_checkpoint_id()
	_is_activated = GameState.is_checkpoint_activated(_checkpoint_id)

	if is_instance_valid(key_prompt):
		key_prompt.visible = false
		key_prompt.modulate.a = 0.0

	ContactShadow.attach_static(self, 56.0, 12.0, Vector2(0.0, 68.0), 0.56)
	_build_contextual_hint()

	if _is_activated:
		if is_instance_valid(flame_sprite):
			flame_sprite.visible = true
			flame_sprite.modulate.a = 1.0
		if is_instance_valid(flame_light):
			flame_light.energy = LIT_LIGHT_ENERGY
	else:
		if is_instance_valid(flame_sprite):
			flame_sprite.visible = false
			flame_sprite.modulate.a = 0.0
		if is_instance_valid(flame_light):
			flame_light.energy = 0.0

	if is_instance_valid(area):
		if not area.body_entered.is_connected(_on_body_entered):
			area.body_entered.connect(_on_body_entered)
		if not area.body_exited.is_connected(_on_body_exited):
			area.body_exited.connect(_on_body_exited)


func _build_checkpoint_id() -> String:
	var scene_path: String = ""
	var tree := get_tree()
	if tree != null and is_instance_valid(tree.current_scene):
		scene_path = tree.current_scene.scene_file_path
	var rx: int = int(round(global_position.x))
	var ry: int = int(round(global_position.y))
	return "%s::%s::%d_%d" % [scene_path, name, rx, ry]


func _build_contextual_hint() -> void:
	if _cached_hint_font == null and ResourceLoader.exists(FONT_PIXEL_PATH):
		_cached_hint_font = load(FONT_PIXEL_PATH) as Font

	_hint_label = Label.new()
	_hint_label.name = "ContextualHint"
	_hint_label.text = "[E] · [U] Altar"
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _cached_hint_font != null:
		_hint_label.add_theme_font_override("font", _cached_hint_font)
	_hint_label.add_theme_font_size_override("font_size", 16)
	_hint_label.add_theme_color_override("font_color", Color(0.92, 0.85, 0.70, 0.96))
	_hint_label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.04, 0.95))
	_hint_label.add_theme_constant_override("outline_size", 3)
	_hint_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.02, 0.78))
	_hint_label.add_theme_constant_override("shadow_offset_x", 1)
	_hint_label.add_theme_constant_override("shadow_offset_y", 2)
	_hint_label.size = Vector2(160.0, 24.0)
	_hint_label.position = Vector2(-80.0, -118.0)
	_hint_label.z_index = 25
	_hint_label.visible = false
	_hint_label.modulate.a = 0.0
	add_child(_hint_label)


func _is_player_grounded(player: Node) -> bool:
	if player is CharacterBody2D:
		var body := player as CharacterBody2D
		return body.is_on_floor() and body.velocity.y >= -1.0
	return true


func _process(_delta: float) -> void:
	if not _player_in_range or _interacting:
		return

	if Input.is_action_just_pressed("Upgrade"):
		var tree := get_tree()
		if tree != null:
			var player := tree.get_first_node_in_group("player")
			if is_instance_valid(player) and player.get("is_dead") != true and _is_player_grounded(player):
				GameState.request_upgrade_menu()
		return

	if Input.is_action_just_pressed("Interact"):
		_activate_checkpoint()


func _activate_checkpoint() -> void:
	var tree := get_tree()
	if tree == null:
		return

	var player := tree.get_first_node_in_group("player")
	if not is_instance_valid(player) or player.get("is_dead") == true or not _is_player_grounded(player):
		return

	_interacting = true
	AudioManager.play_sfx("checkpoint")
	player.is_praying = true

	if not _is_activated:
		_is_activated = true
		GameState.mark_checkpoint_activated(_checkpoint_id)
		if is_instance_valid(flame_sprite):
			flame_sprite.modulate.a = 0.0
			flame_sprite.visible = true
		if is_instance_valid(flame_light):
			flame_light.energy = 0.0

		var lit_tween := create_tween()
		lit_tween.set_parallel(true)
		lit_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if is_instance_valid(flame_sprite):
			lit_tween.tween_property(flame_sprite, "modulate:a", 1.0, 0.45)
		if is_instance_valid(flame_light):
			lit_tween.tween_property(flame_light, "energy", LIT_LIGHT_ENERGY, 0.45)

	EffectsManager.spawn_burst_particles(
		global_position + Vector2(0.0, -40.0),
		Color(1.0, 0.72, 0.35),
		14,
		95.0,
		-55.0,
		2.6
	)

	var player_sprite := player.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if is_instance_valid(player_sprite):
		player_sprite.speed_scale = 1.0
		player_sprite.play("Pray")
		await player_sprite.animation_finished

	if not is_inside_tree() or not is_instance_valid(self):
		if is_instance_valid(player):
			player.is_praying = false
		return

	if not is_instance_valid(player) or not bool(player.get("is_praying")) or player.get("is_dead") == true:
		if is_instance_valid(player):
			player.is_praying = false
		_interacting = false
		return

	player.is_praying = false

	var current_tree := get_tree()
	if current_tree != null:
		var game := current_tree.get_first_node_in_group("game")
		if is_instance_valid(game) and game.has_method("set_checkpoint"):
			game.set_checkpoint(global_position + respawn_offset)

	_interacting = false


func _refresh_hint_style() -> void:
	if not is_instance_valid(_hint_label):
		return
	if GameState.has_available_stage_upgrade():
		_hint_label.text = "[E] · [U] Altar ✦"
		_hint_label.add_theme_color_override("font_color", Color("#F2D27A"))
	else:
		_hint_label.text = "[E] · [U] Altar"
		_hint_label.add_theme_color_override("font_color", Color(0.92, 0.85, 0.70, 0.96))


func _set_prompt_visible(show_prompt: bool) -> void:
	if _prompt_tween != null and _prompt_tween.is_running():
		_prompt_tween.kill()

	if show_prompt and is_instance_valid(_hint_label):
		_refresh_hint_style()
		_hint_label.visible = true

	_prompt_tween = create_tween()
	_prompt_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var target_alpha: float = 1.0 if show_prompt else 0.0
	if is_instance_valid(_hint_label):
		_prompt_tween.tween_property(_hint_label, "modulate:a", target_alpha, 0.25)

	if not show_prompt:
		_prompt_tween.chain().tween_callback(func() -> void:
			if is_instance_valid(_hint_label):
				_hint_label.visible = false
		)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		_player_in_range = true
		_set_prompt_visible(true)


func _on_body_exited(body: Node) -> void:
	if body.is_in_group("player"):
		_player_in_range = false
		_set_prompt_visible(false)
