class_name LoreShrine
extends Area2D

## Interactive environmental storytelling obelisk that reveals the lore of Unveil.
## Glows arcane cyan before discovery and transitions to warm gold once read,
## rewarding +2 Lunar Fragments on first interaction via GameState.discover_lore().

const PLAQUE_LAYER_NAME: String = "ActiveLorePlaque"
const PLAQUE_DURATION: float = 6.8

const TEX_ALTAR_PIXEL_PATH: String = "res://assets/sprites/environment/altar_lore_pixel.png"
const FONT_PIRATA_PATH: String = "res://assets/fonts/Chomsky.otf"
const FONT_PIXEL_PATH: String = "res://assets/fonts/BradleyGratis.ttf"
const TEX_DARK_FILIGREE_PATH: String = "res://assets/sprites/ui/gothic/panel_dark_filigree.png"
const TEX_DIVIDER_FILIGREE_PATH: String = "res://assets/sprites/ui/gothic/divider_filigree.png"
const TEX_ICON_LORE_PATH: String = "res://assets/sprites/ui/gothic/icon_lore.png"

const COLOR_PROMPT_IVORY := Color(0.90, 0.85, 0.74, 1.0)
const COLOR_PROMPT_DISCOVERED := Color(0.85, 0.76, 0.57, 1.0)
const COLOR_OUTLINE_DARK := Color(0.05, 0.04, 0.04, 0.94)
const COLOR_SHADOW_SOFT := Color(0.02, 0.01, 0.02, 0.72)
const COLOR_PLAQUE_TITLE_GOLD := Color("#E8C468")
const COLOR_PLAQUE_BODY_IVORY := Color("#E4DAC6")

static var _cached_altar_tex: Texture2D = null
static var _cached_pirata_font: Font = null
static var _cached_pixel_font: Font = null
static var _cached_filigree_tex: Texture2D = null
static var _cached_divider_tex: Texture2D = null
static var _cached_lore_icon_tex: Texture2D = null
static var _assets_loaded: bool = false

@export var lore_id: String = ""
@export var lore_title: String = "Inscrição Antiga"
@export_multiline var lore_text: String = ""
@export var undiscovered_color: Color = Color(0.55, 0.84, 1.0, 1.0)
@export var discovered_color: Color = Color(1.0, 0.82, 0.42, 1.0)

var _player_in_range: bool = false
var _is_discovered: bool = false
var _time: float = 0.0
var _interact_cooldown: float = 0.0
var _active_plaque: CanvasLayer = null
var _plaque_age: float = 0.0

var _altar_sprite: Sprite2D = null
var _halo_light: PointLight2D = null
var _particles: CPUParticles2D = null
var _prompt_holder: Node2D = null
var _prompt_label: Label = null
var _prompt_tween: Tween = null


static func _ensure_ui_assets() -> void:
	if _assets_loaded:
		return
	_assets_loaded = true
	if ResourceLoader.exists(TEX_ALTAR_PIXEL_PATH):
		_cached_altar_tex = load(TEX_ALTAR_PIXEL_PATH) as Texture2D
	if ResourceLoader.exists(FONT_PIRATA_PATH):
		_cached_pirata_font = load(FONT_PIRATA_PATH) as Font
	if ResourceLoader.exists(FONT_PIXEL_PATH):
		_cached_pixel_font = load(FONT_PIXEL_PATH) as Font
	if ResourceLoader.exists(TEX_DARK_FILIGREE_PATH):
		_cached_filigree_tex = load(TEX_DARK_FILIGREE_PATH) as Texture2D
	if ResourceLoader.exists(TEX_DIVIDER_FILIGREE_PATH):
		_cached_divider_tex = load(TEX_DIVIDER_FILIGREE_PATH) as Texture2D
	if ResourceLoader.exists(TEX_ICON_LORE_PATH):
		_cached_lore_icon_tex = load(TEX_ICON_LORE_PATH) as Texture2D


func _ready() -> void:
	var tree: SceneTree = get_tree()
	if tree != null:
		for existing_node: Node in tree.get_nodes_in_group("lore_shrine"):
			if existing_node != self and is_instance_valid(existing_node) and not existing_node.is_queued_for_deletion():
				visible = false
				monitoring = false
				monitorable = false
				set_process(false)
				queue_free()
				return
	add_to_group("lore_shrine")

	z_index = 0
	collision_layer = 0
	collision_mask = 2
	monitoring = true
	monitorable = false

	_is_discovered = GameState.is_lore_discovered(lore_id)
	_build_collision()
	_build_visuals()
	_build_prompt()
	_apply_discovery_visuals(false)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	call_deferred("_snap_to_floor_deferred")


func _snap_to_floor_deferred() -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	await tree.physics_frame
	if not is_instance_valid(self):
		return
	tree = get_tree()
	if tree == null:
		return
	await tree.physics_frame
	if not is_instance_valid(self):
		return
	var snapped: Variant = _snap_to_floor(global_position)
	if snapped is Vector2:
		global_position = snapped as Vector2


func _snap_to_floor(world_pos: Vector2) -> Variant:
	var world_2d: World2D = get_world_2d()
	if world_2d == null:
		return null
	var space_state: PhysicsDirectSpaceState2D = world_2d.direct_space_state
	if space_state == null:
		return null
	var origin: Vector2 = world_pos + Vector2(0.0, -64.0)
	var target: Vector2 = origin + Vector2(0.0, 400.0)
	var query := PhysicsRayQueryParameters2D.create(origin, target, 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var hit_pos: Vector2 = hit["position"] as Vector2
	return Vector2(world_pos.x, hit_pos.y)


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_active_plaque) or _plaque_age < 0.25:
		return
	if event.is_action_pressed("Interact") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("Pause"):
		_dismiss_lore_plaque()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_time += delta
	if _interact_cooldown > 0.0:
		_interact_cooldown = maxf(0.0, _interact_cooldown - delta)

	if is_instance_valid(_active_plaque):
		_plaque_age += delta

	var calm_motion: bool = GameState.reduced_flashes
	var pulse: float = 0.5 if calm_motion else (0.5 + 0.5 * sin(_time * 2.6))

	if is_instance_valid(_halo_light):
		var base_energy: float = 0.92 if _is_discovered else 1.18
		_halo_light.energy = base_energy + (0.0 if calm_motion else pulse * 0.22)

	if is_instance_valid(_prompt_holder) and _prompt_holder.visible:
		var prompt_bob: float = 0.0 if calm_motion else sin(_time * 3.4) * 2.0
		_prompt_holder.position.y = -90.0 + prompt_bob

	if not is_instance_valid(_active_plaque) and _player_in_range and _interact_cooldown <= 0.0 and Input.is_action_just_pressed("Interact"):
		var tree: SceneTree = get_tree()
		var player: Node = tree.get_first_node_in_group("player") if tree != null else null
		if is_instance_valid(player) and player.get("is_dead") != true and _is_player_grounded(player):
			_trigger_interaction()


func _is_player_grounded(player: Node) -> bool:
	if player is CharacterBody2D:
		var body := player as CharacterBody2D
		return body.is_on_floor() and body.velocity.y >= -1.0
	return true


func _dismiss_lore_plaque() -> void:
	if not is_instance_valid(_active_plaque):
		return
	var plaque: CanvasLayer = _active_plaque
	_active_plaque = null
	_interact_cooldown = 0.45
	plaque.queue_free()


func _build_collision() -> void:
	var shape_node := CollisionShape2D.new()
	shape_node.name = "InteractShape"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(78.0, 88.0)
	shape_node.shape = rect
	shape_node.position = Vector2(0.0, -34.0)
	add_child(shape_node)


func _build_visuals() -> void:
	_ensure_ui_assets()

	# Crisp pixel-art Lore Altar (64x80, stone base flush at y = 79 -> offset -40 sits flush at y = 0).
	_altar_sprite = Sprite2D.new()
	_altar_sprite.name = "AltarSprite"
	if _cached_altar_tex != null:
		_altar_sprite.texture = _cached_altar_tex
	else:
		_altar_sprite.texture = load(TEX_ALTAR_PIXEL_PATH) as Texture2D
	_altar_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var lit_altar := PixelNormalHelper.make_lit_texture(TEX_ALTAR_PIXEL_PATH, "res://assets/sprites/environment/altar_lore_pixel_n.png")
	if lit_altar != null:
		_altar_sprite.texture = lit_altar
	_altar_sprite.centered = true
	_altar_sprite.offset = Vector2(0.0, -40.0)
	add_child(_altar_sprite)

	# Technique 08: Static contact shadow grounded at the flat stone base (y = 0).
	ContactShadow.attach_static(self, 58.0, 12.0, Vector2(0.0, 0.0), 0.60)

	# Soft radial PointLight2D moonlit glow.
	_halo_light = PointLight2D.new()
	_halo_light.name = "ShrineLight"
	_halo_light.position = Vector2(0.0, -42.0)
	_halo_light.texture = EffectsManager.get_radial_light_texture(128)
	_halo_light.texture_scale = 2.8
	_halo_light.energy = 1.18
	_halo_light.range_z_min = -4
	_halo_light.range_z_max = 4
	add_child(_halo_light)

	# Tiny crisp square pixel sparks ascending around the altar.
	_particles = CPUParticles2D.new()
	_particles.name = "PixelSparks"
	_particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_particles.position = Vector2(0.0, -34.0)
	_particles.amount = 10
	_particles.lifetime = 1.8
	_particles.preprocess = 0.8
	_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_particles.emission_rect_extents = Vector2(18.0, 22.0)
	_particles.direction = Vector2(0.0, -1.0)
	_particles.spread = 18.0
	_particles.gravity = Vector2(0.0, -10.0)
	_particles.initial_velocity_min = 10.0
	_particles.initial_velocity_max = 22.0
	_particles.scale_amount_min = 1.2
	_particles.scale_amount_max = 2.2

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.9),
		Color(1.0, 1.0, 1.0, 0.65),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_particles.color_ramp = grad
	add_child(_particles)


func _build_prompt() -> void:
	_ensure_ui_assets()
	_prompt_holder = Node2D.new()
	_prompt_holder.name = "PromptHolder"
	_prompt_holder.position = Vector2(0.0, -90.0)
	_prompt_holder.z_index = 60
	_prompt_holder.visible = false
	_prompt_holder.modulate.a = 0.0

	_prompt_label = Label.new()
	_prompt_label.text = "[E]"
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _cached_pixel_font != null:
		_prompt_label.add_theme_font_override("font", _cached_pixel_font)
	_prompt_label.add_theme_font_size_override("font_size", 14)
	_prompt_label.add_theme_color_override("font_color", COLOR_PROMPT_IVORY)
	_prompt_label.add_theme_color_override("font_outline_color", COLOR_OUTLINE_DARK)
	_prompt_label.add_theme_constant_override("outline_size", 3)
	_prompt_label.add_theme_color_override("font_shadow_color", COLOR_SHADOW_SOFT)
	_prompt_label.add_theme_constant_override("shadow_offset_x", 1)
	_prompt_label.add_theme_constant_override("shadow_offset_y", 2)
	_prompt_label.size = Vector2(80.0, 26.0)
	_prompt_label.position = Vector2(-40.0, -13.0)

	_prompt_holder.add_child(_prompt_label)
	add_child(_prompt_holder)


func _apply_discovery_visuals(animate: bool) -> void:
	var base_col: Color = discovered_color if _is_discovered else undiscovered_color

	if is_instance_valid(_prompt_label):
		_prompt_label.text = "[E]"
		_prompt_label.add_theme_color_override(
			"font_color",
			COLOR_PROMPT_DISCOVERED if _is_discovered else COLOR_PROMPT_IVORY
		)

	if animate:
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		if is_instance_valid(_halo_light):
			tw.tween_property(_halo_light, "color", base_col, 0.45)
		if is_instance_valid(_particles):
			_particles.color = base_col
	else:
		if is_instance_valid(_halo_light):
			_halo_light.color = base_col
		if is_instance_valid(_particles):
			_particles.color = base_col


func _trigger_interaction() -> void:
	_interact_cooldown = 0.65
	var newly_discovered: bool = GameState.discover_lore(lore_id, lore_title, lore_text)

	if newly_discovered:
		_is_discovered = true
		_apply_discovery_visuals(true)
		EffectsManager.spawn_burst_particles(
			global_position + Vector2(0.0, -38.0),
			discovered_color,
			18,
			125.0,
			-35.0,
			3.0
		)
		EffectsManager.spawn_floating_text(
			global_position + Vector2(0.0, -68.0),
			"+2 Fragmentos",
			discovered_color,
			1.05
		)
		if is_instance_valid(_halo_light) and not GameState.reduced_flashes:
			var flash_tw: Tween = create_tween()
			flash_tw.tween_property(_halo_light, "energy", 2.4, 0.14)
			flash_tw.tween_property(_halo_light, "energy", 0.92, 0.55)
	else:
		AudioManager.play_sfx("lore", -7.0, 0.02)
		EffectsManager.spawn_burst_particles(
			global_position + Vector2(0.0, -38.0),
			discovered_color,
			8,
			80.0,
			-20.0,
			2.2
		)

	_show_lore_plaque()


func _show_lore_plaque() -> void:
	_ensure_ui_assets()
	var tree: SceneTree = get_tree()
	if tree == null or tree.current_scene == null:
		return

	var host: Node = tree.current_scene
	var existing: Node = host.get_node_or_null(PLAQUE_LAYER_NAME)
	if is_instance_valid(existing):
		existing.queue_free()

	var layer := CanvasLayer.new()
	layer.name = PLAQUE_LAYER_NAME
	layer.layer = 42

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	margin.offset_top = -270.0
	margin.offset_bottom = -24.0
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 150)
	margin.add_theme_constant_override("margin_right", 150)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_END
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _cached_filigree_tex != null:
		var style := StyleBoxTexture.new()
		style.texture = _cached_filigree_tex
		style.texture_margin_left = 18.0
		style.texture_margin_right = 18.0
		style.texture_margin_top = 18.0
		style.texture_margin_bottom = 18.0
		style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		style.content_margin_left = 16.0
		style.content_margin_right = 16.0
		style.content_margin_top = 14.0
		style.content_margin_bottom = 12.0
		panel.add_theme_stylebox_override("panel", style)
	else:
		var fallback := StyleBoxFlat.new()
		fallback.bg_color = Color(0.08, 0.065, 0.10, 0.95)
		fallback.border_color = COLOR_PLAQUE_TITLE_GOLD
		fallback.set_border_width_all(2)
		fallback.content_margin_left = 16.0
		fallback.content_margin_right = 16.0
		fallback.content_margin_top = 14.0
		fallback.content_margin_bottom = 12.0
		panel.add_theme_stylebox_override("panel", fallback)

	var inner_margin := MarginContainer.new()
	inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner_margin.add_theme_constant_override("margin_left", 28)
	inner_margin.add_theme_constant_override("margin_right", 28)
	inner_margin.add_theme_constant_override("margin_top", 8)
	inner_margin.add_theme_constant_override("margin_bottom", 8)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)

	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 10)

	if _cached_lore_icon_tex != null:
		var lore_icon := TextureRect.new()
		lore_icon.texture = _cached_lore_icon_tex
		lore_icon.custom_minimum_size = Vector2(22.0, 22.0)
		lore_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lore_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lore_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		lore_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		header.add_child(lore_icon)

	var title_lbl := Label.new()
	title_lbl.text = "%s  (%d/%d)" % [lore_title, GameState.get_discovered_lore_count(), GameState.TOTAL_LORE_ENTRIES]
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _cached_pirata_font != null:
		title_lbl.add_theme_font_override("font", _cached_pirata_font)
	title_lbl.add_theme_font_size_override("font_size", 24)
	title_lbl.add_theme_color_override("font_color", COLOR_PLAQUE_TITLE_GOLD)
	title_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.035, 0.05, 0.94))
	title_lbl.add_theme_constant_override("outline_size", 2)
	title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	title_lbl.add_theme_constant_override("shadow_offset_x", 1)
	title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	header.add_child(title_lbl)

	vbox.add_child(header)

	if _cached_divider_tex != null:
		var divider := TextureRect.new()
		divider.texture = _cached_divider_tex
		divider.custom_minimum_size = Vector2(300.0, 12.0)
		divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		divider.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		divider.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(divider)

	var body_lbl := Label.new()
	body_lbl.text = "“%s”" % lore_text
	body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_lbl.custom_minimum_size = Vector2(280.0, 0.0)
	body_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _cached_pixel_font != null:
		body_lbl.add_theme_font_override("font", _cached_pixel_font)
	body_lbl.add_theme_font_size_override("font_size", 14)
	body_lbl.add_theme_color_override("font_color", COLOR_PLAQUE_BODY_IVORY)
	body_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.05, 0.85))
	body_lbl.add_theme_constant_override("outline_size", 2)
	body_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.02, 0.78))
	body_lbl.add_theme_constant_override("shadow_offset_x", 1)
	body_lbl.add_theme_constant_override("shadow_offset_y", 1)
	vbox.add_child(body_lbl)

	var close_prompt := Label.new()
	close_prompt.name = "ClosePromptLabel"
	close_prompt.text = "▼ [E / ESC] Fechar"
	close_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_prompt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _cached_pixel_font != null:
		close_prompt.add_theme_font_override("font", _cached_pixel_font)
	close_prompt.add_theme_font_size_override("font_size", 12)
	close_prompt.add_theme_color_override("font_color", COLOR_PLAQUE_TITLE_GOLD)
	close_prompt.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.80))
	close_prompt.add_theme_constant_override("shadow_offset_x", 1)
	close_prompt.add_theme_constant_override("shadow_offset_y", 1)
	vbox.add_child(close_prompt)

	inner_margin.add_child(vbox)
	panel.add_child(inner_margin)
	margin.add_child(panel)
	layer.add_child(margin)
	host.add_child(layer)

	_active_plaque = layer
	_plaque_age = 0.0

	if not GameState.reduced_flashes:
		var blink_tw: Tween = close_prompt.create_tween()
		blink_tw.set_loops()
		blink_tw.tween_property(close_prompt, "modulate:a", 0.35, 0.65) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		blink_tw.tween_property(close_prompt, "modulate:a", 1.0, 0.65) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	panel.modulate.a = 0.0
	var tw: Tween = layer.create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(PLAQUE_DURATION)
	tw.tween_property(panel, "modulate:a", 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if _active_plaque == layer:
			_active_plaque = null
		if is_instance_valid(layer):
			layer.queue_free()
	)


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	_player_in_range = true
	if not is_instance_valid(_prompt_holder):
		return
	if _prompt_tween != null and _prompt_tween.is_running():
		_prompt_tween.kill()
	_prompt_holder.visible = true
	_prompt_tween = create_tween()
	_prompt_tween.tween_property(_prompt_holder, "modulate:a", 1.0, 0.22)


func _on_body_exited(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	_player_in_range = false
	if not is_instance_valid(_prompt_holder):
		return
	if _prompt_tween != null and _prompt_tween.is_running():
		_prompt_tween.kill()
	_prompt_tween = create_tween()
	_prompt_tween.tween_property(_prompt_holder, "modulate:a", 0.0, 0.22)
	_prompt_tween.tween_callback(func() -> void:
		if is_instance_valid(_prompt_holder) and not _player_in_range:
			_prompt_holder.visible = false
	)
