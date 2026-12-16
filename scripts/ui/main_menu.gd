extends Control

const COL_GOLD: Color = Color(0.651, 0.541, 0.357, 1.0)
const COL_GOLD_BRIGHT: Color = Color(0.831, 0.706, 0.459, 1.0)
const COL_BONE: Color = Color(0.910, 0.875, 0.808, 1.0)
const COL_SILVER: Color = Color(0.773, 0.847, 0.910, 1.0)
const COL_OBSIDIAN: Color = Color(0.035, 0.031, 0.055, 1.0)

@onready var layer4: TextureRect = $BackdropLayers/Layer4
@onready var layer3: TextureRect = $BackdropLayers/Layer3
@onready var layer2: TextureRect = $BackdropLayers/Layer2
@onready var layer1: TextureRect = $BackdropLayers/Layer1
@onready var layer0: TextureRect = $BackdropLayers/Layer0

@onready var vignette: Control = $AtmosphericVignette
@onready var crest_ornament: Control = $CenterContainer/MenuColumn/CrestOrnament
@onready var title_divider: Control = $CenterContainer/MenuColumn/TitleDivider
@onready var audio_divider: Control = $CenterContainer/MenuColumn/AudioDivider

@onready var continue_button: Button = $CenterContainer/MenuColumn/ContinueButton
@onready var new_game_button: Button = $CenterContainer/MenuColumn/NewGameButton
@onready var controls_button: Button = $CenterContainer/MenuColumn/ControlsButton
@onready var quit_button: Button = $CenterContainer/MenuColumn/QuitButton

@onready var music_slider: HSlider = $CenterContainer/MenuColumn/AudioMargin/AudioBox/MusicRow/MusicSlider
@onready var sfx_slider: HSlider = $CenterContainer/MenuColumn/AudioMargin/AudioBox/SfxRow/SfxSlider

@onready var controls_overlay: Control = $ControlsOverlay
@onready var frame_ornament: Control = $ControlsOverlay/Center/Frame/FrameOrnament
@onready var modal_divider: Control = $ControlsOverlay/Center/Frame/MarginContainer/VBoxContainer/ModalDivider
@onready var close_controls_button: Button = $ControlsOverlay/Center/Frame/MarginContainer/VBoxContainer/CloseControlsButton

var _elapsed: float = 0.0
var _btn_glow: Dictionary = {}


func _ready() -> void:
	get_tree().paused = false
	AudioManager.play_music("menu")

	continue_button.visible = GameState.has_save()
	controls_overlay.visible = false

	music_slider.value = AudioManager.music_volume
	sfx_slider.value = AudioManager.sfx_volume

	continue_button.pressed.connect(_on_continue_pressed)
	new_game_button.pressed.connect(_on_new_game_pressed)
	controls_button.pressed.connect(_on_controls_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	close_controls_button.pressed.connect(_on_close_controls_pressed)
	music_slider.value_changed.connect(_on_music_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)

	_setup_ornaments()
	_setup_menu_button(continue_button)
	_setup_menu_button(new_game_button)
	_setup_menu_button(controls_button)
	_setup_menu_button(quit_button)
	_setup_menu_button(close_controls_button)

	if continue_button.visible:
		continue_button.grab_focus()
	else:
		new_game_button.grab_focus()

	modulate.a = 0.0
	var fade_tw: Tween = create_tween()
	fade_tw.tween_property(self, "modulate:a", 1.0, 0.65)


func _process(delta: float) -> void:
	_elapsed += delta
	_animate_backdrop_layers()


func _unhandled_input(event: InputEvent) -> void:
	if controls_overlay.visible and event.is_action_pressed("Pause"):
		_on_close_controls_pressed()
		get_viewport().set_input_as_handled()


func _animate_backdrop_layers() -> void:
	var sway_x: float = sin(_elapsed * 0.14)
	var sway_y: float = cos(_elapsed * 0.11)
	var layers: Array[TextureRect] = [layer4, layer3, layer2, layer1, layer0]
	var weights: Array[float] = [2.5, 5.0, 8.5, 13.0, 18.0]
	for i: int in range(layers.size()):
		var tex: TextureRect = layers[i]
		if is_instance_valid(tex):
			var w: float = weights[i]
			tex.position = Vector2(sway_x * w, sway_y * (w * 0.35))


func _setup_ornaments() -> void:
	vignette.draw.connect(_draw_vignette)
	crest_ornament.draw.connect(_draw_crest_ornament)
	title_divider.draw.connect(_draw_title_divider)
	audio_divider.draw.connect(_draw_hairline_divider.bind(audio_divider, 0.55))
	modal_divider.draw.connect(_draw_hairline_divider.bind(modal_divider, 0.85))
	frame_ornament.draw.connect(_draw_frame_ornament)


func _setup_menu_button(btn: Button) -> void:
	_btn_glow[btn] = 0.0
	btn.mouse_entered.connect(_set_button_active.bind(btn, true))
	btn.mouse_exited.connect(_set_button_active.bind(btn, false))
	btn.focus_entered.connect(_set_button_active.bind(btn, true))
	btn.focus_exited.connect(_set_button_active.bind(btn, false))
	btn.draw.connect(_draw_menu_button_ornament.bind(btn))


func _set_button_active(btn: Button, active: bool) -> void:
	var target: float = 1.0 if (active or btn.has_focus() or btn.is_hovered()) else 0.0
	var tw: Tween = create_tween()
	tw.tween_method(func(val: float) -> void:
		_btn_glow[btn] = val
		if is_instance_valid(btn):
			btn.queue_redraw()
	, float(_btn_glow.get(btn, 0.0)), target, 0.16)


func _draw_vignette() -> void:
	var sz: Vector2 = vignette.size
	if sz.x <= 0.0 or sz.y <= 0.0:
		return

	# Subtle dark veil column behind the centered menu for contrast without a SaaS box
	var col_w: float = minf(680.0, sz.x * 0.6)
	var col_x: float = (sz.x - col_w) * 0.5
	var steps: int = 16
	for i: int in range(steps):
		var t: float = float(i) / float(steps - 1)
		var alpha: float = (1.0 - absf(t * 2.0 - 1.0)) * 0.52
		var slice_w: float = col_w / float(steps)
		vignette.draw_rect(Rect2(col_x + float(i) * slice_w, 0.0, slice_w + 1.0, sz.y), Color(COL_OBSIDIAN.r, COL_OBSIDIAN.g, COL_OBSIDIAN.b, alpha))

	# Outer edge darkening (top, bottom, left, right)
	var edge_h: float = sz.y * 0.24
	var edge_w: float = sz.x * 0.22
	var bands: int = 12
	for i: int in range(bands):
		var frac: float = 1.0 - float(i) / float(bands)
		var a: float = frac * frac * 0.72
		var c: Color = Color(COL_OBSIDIAN.r, COL_OBSIDIAN.g, COL_OBSIDIAN.b, a)
		var y_band: float = edge_h / float(bands)
		var x_band: float = edge_w / float(bands)
		vignette.draw_rect(Rect2(0.0, float(i) * y_band, sz.x, y_band + 1.0), c)
		vignette.draw_rect(Rect2(0.0, sz.y - float(i + 1) * y_band, sz.x, y_band + 1.0), c)
		vignette.draw_rect(Rect2(float(i) * x_band, 0.0, x_band + 1.0, sz.y), c)
		vignette.draw_rect(Rect2(sz.x - float(i + 1) * x_band, 0.0, x_band + 1.0, sz.y), c)


func _draw_crest_ornament() -> void:
	var sz: Vector2 = crest_ornament.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.56
	var gold_soft: Color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.8)
	var silver_soft: Color = Color(COL_SILVER.r, COL_SILVER.g, COL_SILVER.b, 0.85)

	# Crescent arc
	crest_ornament.draw_arc(Vector2(cx, cy), 12.0, deg_to_rad(25.0), deg_to_rad(335.0), 28, silver_soft, 1.5, true)
	crest_ornament.draw_arc(Vector2(cx + 3.0, cy), 9.0, deg_to_rad(45.0), deg_to_rad(315.0), 22, Color(COL_OBSIDIAN.r, COL_OBSIDIAN.g, COL_OBSIDIAN.b, 0.9), 2.5, true)
	# Vertical spire needle through crescent
	crest_ornament.draw_line(Vector2(cx, cy - 17.0), Vector2(cx, cy + 17.0), gold_soft, 1.2, true)
	_draw_diamond(crest_ornament, Vector2(cx, cy - 17.0), 3.0, COL_BONE)
	# Flanking small diamonds
	crest_ornament.draw_line(Vector2(cx - 56.0, cy), Vector2(cx - 18.0, cy), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.5), 1.0)
	crest_ornament.draw_line(Vector2(cx + 18.0, cy), Vector2(cx + 56.0, cy), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.5), 1.0)
	_draw_diamond(crest_ornament, Vector2(cx - 60.0, cy), 2.5, gold_soft)
	_draw_diamond(crest_ornament, Vector2(cx + 60.0, cy), 2.5, gold_soft)


func _draw_title_divider() -> void:
	var sz: Vector2 = title_divider.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.5
	var half_w: float = minf(240.0, sz.x * 0.44)

	var gold_line: Color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.88)
	var gold_dim: Color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.42)

	# Outer tapering lines
	title_divider.draw_line(Vector2(cx - half_w, cy), Vector2(cx - 18.0, cy), gold_line, 1.3, true)
	title_divider.draw_line(Vector2(cx + 18.0, cy), Vector2(cx + half_w, cy), gold_line, 1.3, true)
	# Inner double hairline
	title_divider.draw_line(Vector2(cx - half_w * 0.62, cy + 4.0), Vector2(cx - 24.0, cy + 4.0), gold_dim, 1.0)
	title_divider.draw_line(Vector2(cx + 24.0, cy + 4.0), Vector2(cx + half_w * 0.62, cy + 4.0), gold_dim, 1.0)
	# End finials
	_draw_diamond(title_divider, Vector2(cx - half_w, cy), 3.5, gold_line)
	_draw_diamond(title_divider, Vector2(cx + half_w, cy), 3.5, gold_line)
	# Center gothic diamond & cross-blade
	_draw_diamond(title_divider, Vector2(cx, cy), 7.5, COL_GOLD_BRIGHT)
	_draw_diamond(title_divider, Vector2(cx, cy), 4.0, COL_BONE)
	title_divider.draw_line(Vector2(cx, cy - 11.0), Vector2(cx, cy + 11.0), COL_BONE, 1.2)


func _draw_hairline_divider(ctrl: Control, width_ratio: float) -> void:
	var sz: Vector2 = ctrl.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.5
	var half_w: float = sz.x * 0.5 * width_ratio
	var col: Color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.55)
	ctrl.draw_line(Vector2(cx - half_w, cy), Vector2(cx - 10.0, cy), col, 1.0)
	ctrl.draw_line(Vector2(cx + 10.0, cy), Vector2(cx + half_w, cy), col, 1.0)
	_draw_diamond(ctrl, Vector2(cx, cy), 4.0, Color(COL_GOLD_BRIGHT.r, COL_GOLD_BRIGHT.g, COL_GOLD_BRIGHT.b, 0.85))


func _draw_frame_ornament() -> void:
	var sz: Vector2 = frame_ornament.size
	if sz.x <= 12.0 or sz.y <= 12.0:
		return
	var inset: float = 6.0
	var inner: Rect2 = Rect2(inset, inset, sz.x - inset * 2.0, sz.y - inset * 2.0)
	frame_ornament.draw_rect(inner, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.35), false, 1.0)

	# Forged corner brackets
	var b: float = 16.0
	var c: Color = COL_GOLD_BRIGHT
	# Top-left
	frame_ornament.draw_line(Vector2(0.0, b), Vector2(0.0, 0.0), c, 2.0)
	frame_ornament.draw_line(Vector2(0.0, 0.0), Vector2(b, 0.0), c, 2.0)
	# Top-right
	frame_ornament.draw_line(Vector2(sz.x - b, 0.0), Vector2(sz.x, 0.0), c, 2.0)
	frame_ornament.draw_line(Vector2(sz.x, 0.0), Vector2(sz.x, b), c, 2.0)
	# Bottom-left
	frame_ornament.draw_line(Vector2(0.0, sz.y - b), Vector2(0.0, sz.y), c, 2.0)
	frame_ornament.draw_line(Vector2(0.0, sz.y), Vector2(b, sz.y), c, 2.0)
	# Bottom-right
	frame_ornament.draw_line(Vector2(sz.x - b, sz.y), Vector2(sz.x, sz.y), c, 2.0)
	frame_ornament.draw_line(Vector2(sz.x, sz.y), Vector2(sz.x, sz.y - b), c, 2.0)


func _draw_menu_button_ornament(btn: Button) -> void:
	var g: float = float(_btn_glow.get(btn, 0.0))
	if g <= 0.01:
		return
	var sz: Vector2 = btn.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.5
	var text_half: float = clampf(float(btn.text.length()) * 7.5 + 26.0, 72.0, sz.x * 0.34)
	var span: float = text_half + 34.0 * g
	var col: Color = Color(COL_GOLD_BRIGHT.r, COL_GOLD_BRIGHT.g, COL_GOLD_BRIGHT.b, 0.92 * g)
	var line_col: Color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.55 * g)

	# Symmetrical diamond-blade selectors flanking the label
	_draw_diamond(btn, Vector2(cx - span, cy), 4.2 * g + 1.0, col)
	_draw_diamond(btn, Vector2(cx + span, cy), 4.2 * g + 1.0, col)
	btn.draw_line(Vector2(cx - span - 22.0 * g, cy), Vector2(cx - span - 6.0, cy), line_col, 1.0)
	btn.draw_line(Vector2(cx + span + 6.0, cy), Vector2(cx + span + 22.0 * g, cy), line_col, 1.0)

	# Razor-thin hairline beneath active item
	var under_w: float = (text_half - 10.0) * g
	btn.draw_line(Vector2(cx - under_w, sz.y - 4.0), Vector2(cx + under_w, sz.y - 4.0), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.5 * g), 1.0)


func _draw_diamond(canvas: CanvasItem, center: Vector2, radius: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
	])
	canvas.draw_colored_polygon(pts, col)


func _on_continue_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	GameState.continue_game()


func _on_new_game_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	GameState.start_new_game()


func _on_controls_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	controls_overlay.visible = true
	controls_overlay.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(controls_overlay, "modulate:a", 1.0, 0.18)
	close_controls_button.grab_focus()


func _on_close_controls_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	controls_overlay.visible = false
	controls_button.grab_focus()


func _on_quit_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	get_tree().quit()


func _on_music_changed(val: float) -> void:
	GameState.set_music_volume(val)


func _on_sfx_changed(val: float) -> void:
	GameState.set_sfx_volume(val)
