extends Control

## Graveyard Keeper-inspired Splash Screen for Unveil.
## Full-screen pixel-art night panorama (title_panorama.png), chiseled stone
## UNVEIL logo plaque (title_logo_unveil.png) with breathing glow, v2.0 tag,
## centered stack of crisp slate-gold buttons with focus diamond indicator,
## twinkling stars & drifting moon-mist, and panel_gk_pause modals.

@onready var backdrop_rect: TextureRect = $Backdrop
@onready var dark_overlay: ColorRect = $DarkOverlay
@onready var lunar_dust: Control = $LunarDust
@onready var main_panel: PanelContainer = $CenterContainer/Panel
@onready var main_margin: MarginContainer = $CenterContainer/Panel/MarginContainer
@onready var main_vbox: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer
@onready var title_label: Label = $CenterContainer/Panel/MarginContainer/VBoxContainer/Title
@onready var subtitle_label: Label = $CenterContainer/Panel/MarginContainer/VBoxContainer/Subtitle
@onready var spacer_node: Control = $CenterContainer/Panel/MarginContainer/VBoxContainer/Spacer
@onready var continue_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/ContinueButton
@onready var save_summary_label: Label = $CenterContainer/Panel/MarginContainer/VBoxContainer/SaveSummaryLabel
@onready var new_game_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/NewGameButton
@onready var controls_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/ControlsButton
@onready var quit_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/QuitButton
@onready var audio_divider: HSeparator = $CenterContainer/Panel/MarginContainer/VBoxContainer/AudioDivider
@onready var audio_box: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox
@onready var acc_divider: HSeparator = $CenterContainer/Panel/MarginContainer/VBoxContainer/AccessibilityDivider
@onready var acc_box: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/AccessibilityBox
@onready var music_label: Label = $CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/MusicRow/Label
@onready var music_slider: HSlider = $CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/MusicRow/MusicSlider
@onready var music_value_label: Label = $CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/MusicRow/MusicValue
@onready var sfx_label: Label = $CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/SfxRow/Label
@onready var sfx_slider: HSlider = $CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/SfxRow/SfxSlider
@onready var sfx_value_label: Label = $CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/SfxRow/SfxValue
@onready var shake_check: CheckButton = $CenterContainer/Panel/MarginContainer/VBoxContainer/AccessibilityBox/ShakeCheck
@onready var flashes_check: CheckButton = $CenterContainer/Panel/MarginContainer/VBoxContainer/AccessibilityBox/FlashesCheck
@onready var controls_dim: ColorRect = $ControlsDim
@onready var controls_panel: PanelContainer = $ControlsOverlay
@onready var controls_vbox: VBoxContainer = $ControlsOverlay/MarginContainer/VBoxContainer
@onready var controls_header: Label = $ControlsOverlay/MarginContainer/VBoxContainer/Header
@onready var controls_text: Label = $ControlsOverlay/MarginContainer/VBoxContainer/ControlsText
@onready var close_controls_button: Button = $ControlsOverlay/MarginContainer/VBoxContainer/CloseControlsButton

const STAR_COUNT: int = 38
const TEX_MENU_CLOUD_A_PATH: String = "res://assets/sprites/ui/gothic/menu_cloud_a.png"
const TEX_MENU_CLOUD_B_PATH: String = "res://assets/sprites/ui/gothic/menu_cloud_b.png"

var _title_logo: TextureRect = null
var _version_label: Label = null
var _options_button: Button = null
var _options_panel: PanelContainer = null
var _close_options_button: Button = null
var _clouds_root: Control = null
var _cloud_layers: Array[Dictionary] = []
var _cloud_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _button_base_labels: Dictionary = {}
var _stars: Array[Dictionary] = []
var _anim_time: float = 0.0
var _syncing_controls: bool = false


func _ready() -> void:
	get_tree().paused = false
	GameState.is_in_gameplay = false
	AudioManager.play_music("menu")
	theme = UnveilTheme.build_theme()

	_setup_hdr_bloom()
	_setup_pixel_clouds()
	_restructure_layout()
	_apply_theme()
	_populate_save_summary()
	_sync_settings_ui()
	_init_atmosphere()
	_wire_signals()
	_wire_focus_neighbors()

	controls_panel.visible = false
	if is_instance_valid(_options_panel):
		_options_panel.visible = false
	controls_dim.visible = false

	call_deferred("_focus_primary_button")
	call_deferred("_animate_entry")


func _exit_tree() -> void:
	if GameState.accessibility_changed.is_connected(_sync_settings_ui):
		GameState.accessibility_changed.disconnect(_sync_settings_ui)


func _process(delta: float) -> void:
	_anim_time += delta
	var speed_scale: float = 0.40 if GameState.reduced_flashes else 1.0
	var view_w: float = maxf(size.x, 1280.0)

	for layer_data: Dictionary in _cloud_layers:
		var speed: float = float(layer_data["speed"])
		var gap_min: float = float(layer_data["gap_min"])
		var gap_max: float = float(layer_data["gap_max"])
		var clouds: Array = layer_data["clouds"] as Array
		for idx: int in range(clouds.size()):
			var c: Dictionary = clouds[idx] as Dictionary
			var cx: float = float(c["x"]) + speed * delta * speed_scale
			var cw: float = float(c["w"])
			if cx > view_w + 80.0:
				var other: Dictionary = clouds[(idx + 1) % clouds.size()] as Dictionary
				var other_x: float = float(other["x"])
				var next_gap: float = _cloud_rng.randf_range(gap_min, gap_max)
				cx = minf(other_x - cw - next_gap, -cw - next_gap * 0.45)
			c["x"] = cx
			var rect: TextureRect = c["rect"] as TextureRect
			if is_instance_valid(rect):
				rect.position = Vector2(cx, float(c["y"]))

	if is_instance_valid(_title_logo):
		if GameState.reduced_flashes:
			_title_logo.modulate = Color.WHITE
		else:
			var glow: float = 1.0 + 0.045 * sin(_anim_time * 1.85)
			_title_logo.modulate = Color(glow, glow * 0.99, glow * 0.97, 1.0)

	if is_instance_valid(lunar_dust):
		lunar_dust.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("Pause") or event.is_action_pressed("ui_cancel")):
		return
	if controls_panel.visible:
		_on_close_controls_pressed()
		get_viewport().set_input_as_handled()
	elif is_instance_valid(_options_panel) and _options_panel.visible:
		_on_close_options_pressed()
		get_viewport().set_input_as_handled()


# --- GRAVEYARD KEEPER SPLASH LAYOUT & MODALS ---

func _restructure_layout() -> void:
	# Frameless splash column positioned cleanly in upper-center above the horizon.
	main_panel.custom_minimum_size = Vector2(540.0, 0.0)
	main_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	main_margin.add_theme_constant_override("margin_left", 12)
	main_margin.add_theme_constant_override("margin_right", 12)
	main_margin.add_theme_constant_override("margin_top", 0)
	main_margin.add_theme_constant_override("margin_bottom", 46)
	main_vbox.add_theme_constant_override("separation", 6)

	# Replace text title/subtitle with chiseled stone UNVEIL pixel-art logo plaque.
	title_label.visible = false
	subtitle_label.visible = false

	_title_logo = TextureRect.new()
	_title_logo.name = "TitleLogo"
	_title_logo.texture = UnveilTheme.get_gothic_texture("title_logo_unveil.png")
	_title_logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_title_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_title_logo.custom_minimum_size = Vector2(520.0, 174.0)
	_title_logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(_title_logo)
	main_vbox.move_child(_title_logo, 0)

	# Subtle version tag right underneath the logo (like Graveyard Keeper's "ver 1.124").
	_version_label = Label.new()
	_version_label.name = "VersionLabel"
	_version_label.text = "v2.0"
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_version_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(_version_label)
	main_vbox.move_child(_version_label, 1)

	spacer_node.custom_minimum_size = Vector2(0.0, 16.0)

	# Add dedicated "Opções" button right before "Controles" (Continuar, Novo Jogo, Opções, Controles, Sair).
	_options_button = Button.new()
	_options_button.name = "OptionsButton"
	_options_button.text = "Opções"
	main_vbox.add_child(_options_button)
	main_vbox.move_child(_options_button, controls_button.get_index())

	# Hide inline dividers on the splash column and build Graveyard Keeper Options/Controls modals.
	audio_divider.visible = false
	acc_divider.visible = false
	_build_options_overlay()
	_decorate_controls_overlay()


func _build_options_overlay() -> void:
	_options_panel = PanelContainer.new()
	_options_panel.name = "OptionsOverlay"
	_options_panel.visible = false
	_options_panel.anchor_left = 0.5
	_options_panel.anchor_top = 0.5
	_options_panel.anchor_right = 0.5
	_options_panel.anchor_bottom = 0.5
	_options_panel.offset_left = -245.0
	_options_panel.offset_top = -195.0
	_options_panel.offset_right = 245.0
	_options_panel.offset_bottom = 195.0
	_options_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_options_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_options_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_options_panel.add_theme_stylebox_override("panel", UnveilTheme.make_gk_pause_panel(28.0, 22.0))
	add_child(_options_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_options_panel.add_child(vbox)

	var opt_title := Label.new()
	opt_title.text = "OPÇÕES"
	opt_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UnveilTheme.apply_title_font(opt_title, 30, UnveilTheme.GK_GOLD_HOVER)
	UnveilTheme.apply_text_shadow(opt_title, 0.92, 2)
	vbox.add_child(opt_title)

	vbox.add_child(UnveilTheme.create_divider(260.0, 10.0))

	var audio_hdr := Label.new()
	audio_hdr.text = "ÁUDIO"
	UnveilTheme.apply_body_font(audio_hdr, 16, UnveilTheme.BRASS_HI)
	vbox.add_child(audio_hdr)

	audio_box.reparent(vbox)
	audio_box.add_theme_constant_override("separation", 8)

	vbox.add_child(UnveilTheme.create_divider(220.0, 8.0))

	var acc_hdr := Label.new()
	acc_hdr.text = "ACESSIBILIDADE"
	UnveilTheme.apply_body_font(acc_hdr, 16, UnveilTheme.BRASS_HI)
	vbox.add_child(acc_hdr)

	acc_box.reparent(vbox)
	acc_box.add_theme_constant_override("separation", 6)

	var bottom_spacer := Control.new()
	bottom_spacer.custom_minimum_size = Vector2(0.0, 6.0)
	vbox.add_child(bottom_spacer)

	_close_options_button = Button.new()
	_close_options_button.name = "CloseOptionsButton"
	_close_options_button.text = "Fechar [Esc]"
	_close_options_button.custom_minimum_size = Vector2(220.0, 38.0)
	_close_options_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UnveilTheme.apply_iron_button(_close_options_button, false)
	vbox.add_child(_close_options_button)


func _decorate_controls_overlay() -> void:
	controls_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	controls_panel.add_theme_stylebox_override("panel", UnveilTheme.make_gk_pause_panel(0.0, 0.0))

	controls_header.text = "CONTROLES"
	UnveilTheme.apply_title_font(controls_header, 32, UnveilTheme.GK_GOLD_HOVER)
	UnveilTheme.apply_text_shadow(controls_header, 0.92, 2)

	var div_ctrl: TextureRect = UnveilTheme.create_divider(280.0, 10.0)
	controls_vbox.add_child(div_ctrl)
	controls_vbox.move_child(div_ctrl, controls_header.get_index() + 1)

	UnveilTheme.apply_body_font(controls_text, 17, UnveilTheme.GK_IVORY)
	UnveilTheme.apply_text_shadow(controls_text, 0.80, 1)


func _apply_theme() -> void:
	# Crisp full-screen pixel-art Graveyard Keeper night panorama.
	if is_instance_valid(backdrop_rect):
		var panorama: Texture2D = UnveilTheme.get_gothic_texture("title_panorama.png")
		if panorama != null:
			backdrop_rect.texture = panorama
		backdrop_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		backdrop_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		backdrop_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		backdrop_rect.modulate = Color.WHITE
	if is_instance_valid(dark_overlay):
		dark_overlay.color = Color(0.015, 0.02, 0.055, 0.16)
	controls_dim.color = Color(0.015, 0.018, 0.04, 0.78)

	if is_instance_valid(_version_label):
		UnveilTheme.apply_body_font(_version_label, 15, Color("#d6c9a8"))
		UnveilTheme.apply_text_shadow(_version_label, 0.92, 1)

	UnveilTheme.apply_body_font(save_summary_label, 15, UnveilTheme.GK_GOLD_HOVER)
	UnveilTheme.apply_text_shadow(save_summary_label, 0.90, 1)

	# Compact Graveyard Keeper stacked slate buttons (240x38) with golden diamond indicator on hover/focus.
	var menu_buttons: Array[Array] = [
		[continue_button, "Continuar"],
		[new_game_button, "Novo Jogo"],
		[_options_button, "Opções"],
		[controls_button, "Controles"],
		[quit_button, "Sair"],
	]
	_button_base_labels.clear()
	for entry: Array in menu_buttons:
		var btn: Button = entry[0] as Button
		if not is_instance_valid(btn):
			continue
		var label_text: String = String(entry[1])
		_button_base_labels[btn] = label_text
		btn.text = label_text
		btn.custom_minimum_size = Vector2(240.0, 38.0)
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		UnveilTheme.apply_iron_button(btn, false)

	close_controls_button.custom_minimum_size = Vector2(220.0, 38.0)
	close_controls_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UnveilTheme.apply_iron_button(close_controls_button, false)

	# Style Options modal controls
	UnveilTheme.apply_body_font(music_label, 17, UnveilTheme.GK_IVORY)
	UnveilTheme.apply_body_font(sfx_label, 17, UnveilTheme.GK_IVORY)
	UnveilTheme.apply_body_font(music_value_label, 16, UnveilTheme.PARCHMENT_MUTED)
	UnveilTheme.apply_body_font(sfx_value_label, 16, UnveilTheme.PARCHMENT_MUTED)
	UnveilTheme.style_slider(music_slider)
	UnveilTheme.style_slider(sfx_slider)

	shake_check.add_theme_font_size_override("font_size", 16)
	flashes_check.add_theme_font_size_override("font_size", 16)
	UnveilTheme.style_checkbox(shake_check)
	UnveilTheme.style_checkbox(flashes_check)


func _update_button_indicator(btn: Button, active: bool) -> void:
	if not is_instance_valid(btn) or not _button_base_labels.has(btn):
		return
	var base_text: String = String(_button_base_labels[btn])
	if active:
		btn.text = "◆  %s  ◆" % base_text
	else:
		btn.text = base_text


func _populate_save_summary() -> void:
	var summary: Dictionary = GameState.get_save_summary()
	var has_save: bool = bool(summary.get("has_save", false))

	continue_button.visible = has_save
	save_summary_label.visible = has_save
	if not has_save:
		return

	var path: String = GameState.current_level_path
	if path.contains("Fase3") or path.contains("fase_3"):
		save_summary_label.text = "Fase III"
	elif path.contains("Fase2") or path.contains("fase_2"):
		save_summary_label.text = "Fase II"
	else:
		save_summary_label.text = "Fase I"


func _sync_settings_ui() -> void:
	_syncing_controls = true
	music_slider.value = AudioManager.music_volume
	sfx_slider.value = AudioManager.sfx_volume
	_update_volume_labels()
	shake_check.button_pressed = GameState.screen_shake_enabled
	flashes_check.button_pressed = GameState.reduced_flashes
	_syncing_controls = false


func _update_volume_labels() -> void:
	if is_instance_valid(music_value_label):
		music_value_label.text = "%d%%" % int(round(music_slider.value * 100.0))
	if is_instance_valid(sfx_value_label):
		sfx_value_label.text = "%d%%" % int(round(sfx_slider.value * 100.0))


func _wire_signals() -> void:
	continue_button.pressed.connect(_on_continue_pressed)
	new_game_button.pressed.connect(_on_new_game_pressed)
	if is_instance_valid(_options_button):
		_options_button.pressed.connect(_on_options_pressed)
	controls_button.pressed.connect(_on_controls_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	close_controls_button.pressed.connect(_on_close_controls_pressed)
	if is_instance_valid(_close_options_button):
		_close_options_button.pressed.connect(_on_close_options_pressed)

	for btn_key: Variant in _button_base_labels.keys():
		var btn: Button = btn_key as Button
		if not is_instance_valid(btn):
			continue
		btn.focus_entered.connect(func() -> void: _update_button_indicator(btn, true))
		btn.focus_exited.connect(func() -> void: _update_button_indicator(btn, btn.is_hovered()))
		btn.mouse_entered.connect(func() -> void: _update_button_indicator(btn, true))
		btn.mouse_exited.connect(func() -> void: _update_button_indicator(btn, btn.has_focus()))

	music_slider.value_changed.connect(_on_music_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)
	shake_check.toggled.connect(_on_shake_toggled)
	flashes_check.toggled.connect(_on_flashes_toggled)

	GameState.accessibility_changed.connect(_sync_settings_ui)
	lunar_dust.draw.connect(_on_draw_atmosphere)


func _wire_focus_neighbors() -> void:
	var main_chain: Array[Control] = []
	if continue_button.visible:
		main_chain.append(continue_button)
	main_chain.append(new_game_button)
	if is_instance_valid(_options_button):
		main_chain.append(_options_button)
	main_chain.append(controls_button)
	main_chain.append(quit_button)

	for i: int in range(main_chain.size()):
		var cur: Control = main_chain[i]
		var prev: Control = main_chain[(i - 1 + main_chain.size()) % main_chain.size()]
		var next: Control = main_chain[(i + 1) % main_chain.size()]
		cur.focus_neighbor_top = cur.get_path_to(prev)
		cur.focus_neighbor_bottom = cur.get_path_to(next)

	var opt_chain: Array[Control] = [
		music_slider,
		sfx_slider,
		shake_check,
		flashes_check,
		_close_options_button,
	]
	for i: int in range(opt_chain.size()):
		var cur: Control = opt_chain[i]
		if not is_instance_valid(cur):
			continue
		var prev: Control = opt_chain[(i - 1 + opt_chain.size()) % opt_chain.size()]
		var next: Control = opt_chain[(i + 1) % opt_chain.size()]
		cur.focus_neighbor_top = cur.get_path_to(prev)
		cur.focus_neighbor_bottom = cur.get_path_to(next)


func _focus_primary_button() -> void:
	if continue_button.visible:
		continue_button.grab_focus()
	else:
		new_game_button.grab_focus()


func _animate_entry() -> void:
	UnveilTheme.animate_panel_in(main_panel, 0.42)


# --- TWINKLING PIXEL STARS & RENAISSANCE CHIAROSCURO PIXEL-ART CLOUDS ---

func _setup_pixel_clouds() -> void:
	_cloud_layers.clear()
	_cloud_rng.randomize()

	var tex_a: Texture2D = load(TEX_MENU_CLOUD_A_PATH) as Texture2D
	var tex_b: Texture2D = load(TEX_MENU_CLOUD_B_PATH) as Texture2D
	if tex_a == null and tex_b == null:
		return
	if tex_a == null:
		tex_a = tex_b
	if tex_b == null:
		tex_b = tex_a

	_clouds_root = Control.new()
	_clouds_root.name = "PixelCloudsLayer"
	_clouds_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clouds_root.clip_contents = true
	_clouds_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clouds_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_clouds_root)
	# Place above DarkOverlay and LunarDust (stars), right behind CenterContainer (logo/buttons)
	if is_instance_valid(lunar_dust):
		move_child(_clouds_root, lunar_dust.get_index() + 1)
	elif is_instance_valid(backdrop_rect):
		move_child(_clouds_root, backdrop_rect.get_index() + 1)

	# 4 full-screen parallax depth layers, ONLY 2 clouds per layer, staggered with variable horizontal gaps
	# so they never crowd the screen all at once.
	var configs: Array[Dictionary] = [
		{
			"name": "UpperSky",
			"y": -8.0,
			"y_jitter": 18.0,
			"speed": 14.0,
			"gap_min": 880.0,
			"gap_max": 1480.0,
			"start_x": 120.0,
			"flip_first": false,
			"modulate": Color(0.95, 0.97, 1.0, 0.80),
		},
		{
			"name": "MidUpper",
			"y": 152.0,
			"y_jitter": 22.0,
			"speed": 21.0,
			"gap_min": 1080.0,
			"gap_max": 1760.0,
			"start_x": 860.0,
			"flip_first": true,
			"modulate": Color(0.84, 0.90, 1.0, 0.48),
		},
		{
			"name": "MidLower",
			"y": 325.0,
			"y_jitter": 20.0,
			"speed": 28.0,
			"gap_min": 1260.0,
			"gap_max": 2060.0,
			"start_x": -340.0,
			"flip_first": false,
			"modulate": Color(0.76, 0.84, 0.98, 0.38),
		},
		{
			"name": "LowerMist",
			"y": 490.0,
			"y_jitter": 16.0,
			"speed": 36.0,
			"gap_min": 1420.0,
			"gap_max": 2280.0,
			"start_x": 420.0,
			"flip_first": true,
			"modulate": Color(0.72, 0.80, 0.96, 0.32),
		},
	]

	for cfg: Dictionary in configs:
		var base_y: float = float(cfg["y"])
		var y_jit: float = float(cfg["y_jitter"])
		var gap_min: float = float(cfg["gap_min"])
		var gap_max: float = float(cfg["gap_max"])
		var mod_col: Color = cfg["modulate"] as Color
		var flip_first: bool = bool(cfg["flip_first"])

		var c1_tex: Texture2D = tex_a if not flip_first else tex_b
		var c2_tex: Texture2D = tex_b if not flip_first else tex_a
		var c1_size: Vector2 = Vector2(512.0, 224.0) if c1_tex == tex_a else Vector2(448.0, 192.0)
		var c2_size: Vector2 = Vector2(512.0, 224.0) if c2_tex == tex_a else Vector2(448.0, 192.0)

		var x1: float = float(cfg["start_x"])
		var initial_gap: float = _cloud_rng.randf_range(gap_min, gap_max)
		var x2: float = x1 - c2_size.x - initial_gap

		var specs: Array[Dictionary] = [
			{"tex": c1_tex, "size": c1_size, "x": x1, "y": base_y, "flip": flip_first},
			{"tex": c2_tex, "size": c2_size, "x": x2, "y": base_y + y_jit, "flip": not flip_first},
		]

		var layer_clouds: Array[Dictionary] = []
		for i: int in range(specs.size()):
			var sp: Dictionary = specs[i]
			var rect := TextureRect.new()
			rect.name = "%sCloud_%d" % [String(cfg["name"]), i]
			rect.texture = sp["tex"] as Texture2D
			rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rect.stretch_mode = TextureRect.STRETCH_SCALE
			rect.flip_h = bool(sp["flip"])
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sz: Vector2 = sp["size"] as Vector2
			rect.size = sz
			rect.position = Vector2(float(sp["x"]), float(sp["y"]))
			rect.modulate = mod_col
			_clouds_root.add_child(rect)

			layer_clouds.append({
				"rect": rect,
				"x": float(sp["x"]),
				"y": float(sp["y"]),
				"w": sz.x,
			})

		_cloud_layers.append({
			"speed": float(cfg["speed"]),
			"gap_min": gap_min,
			"gap_max": gap_max,
			"clouds": layer_clouds,
		})


func _init_atmosphere() -> void:
	_stars.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	for _i: int in range(STAR_COUNT):
		var col: Color = Color("#e8f0ff") if rng.randf() < 0.72 else Color("#f2d27a")
		_stars.append({
			"x": rng.randf(),
			"y": rng.randf_range(0.03, 0.42),
			"speed": rng.randf_range(1.1, 3.2),
			"phase": rng.randf_range(0.0, TAU),
			"size": 2.0 if rng.randf() < 0.7 else 3.0,
			"alpha": rng.randf_range(0.22, 0.68),
			"color": col,
		})


func _on_draw_atmosphere() -> void:
	var view_size: Vector2 = lunar_dust.size
	if view_size.x <= 1.0 or view_size.y <= 1.0:
		return

	var dim_factor: float = 0.50 if GameState.reduced_flashes else 1.0

	# Subtle twinkling pixel stars in the night sky
	for star: Dictionary in _stars:
		var sx: float = floor(float(star["x"]) * view_size.x / 4.0) * 4.0
		var sy: float = floor(float(star["y"]) * view_size.y / 4.0) * 4.0
		var twinkle: float = 0.35 + 0.65 * (0.5 + 0.5 * sin(_anim_time * float(star["speed"]) + float(star["phase"])))
		var col: Color = star["color"] as Color
		col.a = float(star["alpha"]) * twinkle * dim_factor
		var sz: float = float(star["size"])
		lunar_dust.draw_rect(Rect2(sx, sy, sz, sz), col)


# --- BUTTON & OVERLAY HANDLERS ---

func _on_continue_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	GameState.continue_game()


func _on_new_game_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	GameState.start_new_game()


func _on_controls_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	if is_instance_valid(_options_panel):
		_options_panel.visible = false
	controls_dim.visible = true
	controls_panel.visible = true
	call_deferred("_focus_controls_overlay")


func _focus_controls_overlay() -> void:
	UnveilTheme.animate_panel_in(controls_panel, 0.22)
	close_controls_button.grab_focus()


func _on_close_controls_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	controls_panel.visible = false
	controls_dim.visible = false
	controls_button.grab_focus()


func _on_options_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	controls_panel.visible = false
	controls_dim.visible = true
	if is_instance_valid(_options_panel):
		_options_panel.visible = true
	call_deferred("_focus_options_overlay")


func _focus_options_overlay() -> void:
	if is_instance_valid(_options_panel):
		UnveilTheme.animate_panel_in(_options_panel, 0.22)
	music_slider.grab_focus()


func _on_close_options_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	if is_instance_valid(_options_panel):
		_options_panel.visible = false
	controls_dim.visible = false
	if is_instance_valid(_options_button):
		_options_button.grab_focus()


func _on_quit_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	get_tree().quit()


func _on_music_changed(val: float) -> void:
	_update_volume_labels()
	if not _syncing_controls:
		GameState.set_music_volume(val)


func _on_sfx_changed(val: float) -> void:
	_update_volume_labels()
	if not _syncing_controls:
		GameState.set_sfx_volume(val)


func _on_shake_toggled(toggled_on: bool) -> void:
	if _syncing_controls:
		return
	AudioManager.play_sfx("ui_click", -3.0, 0.02)
	GameState.set_screen_shake_enabled(toggled_on)


func _on_flashes_toggled(toggled_on: bool) -> void:
	if _syncing_controls:
		return
	AudioManager.play_sfx("ui_click", -3.0, 0.02)
	GameState.set_reduced_flashes(toggled_on)


func _setup_hdr_bloom() -> void:
	if get_node_or_null("MenuWorldEnvironment") != null:
		return
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.72
	env.glow_strength = 0.92
	env.glow_bloom = 0.18
	env.glow_hdr_threshold = 0.80
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE

	var we := WorldEnvironment.new()
	we.name = "MenuWorldEnvironment"
	we.environment = env
	add_child(we)
