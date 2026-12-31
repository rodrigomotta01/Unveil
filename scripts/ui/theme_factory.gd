class_name UnveilTheme
extends RefCounted

## Handcrafted dark-fantasy vintage UI factory for Unveil.
## Aesthetic synthesis of Dark Souls 3 / Elden Ring (minimal metal HUD & ceremonial
## banners), Graveyard Keeper (aged parchment ledgers & crimson wax seals), and
## Castlevania: Belmont's Curse (forged iron, tarnished brass, dried blood crimson,
## and chiseled serif typography). Zero neon accents, zero SaaS rounded cards.

const FONT_TITLE_PATH: String = "res://assets/fonts/Chomsky.otf"
const FONT_BODY_PATH: String = "res://assets/fonts/BradleyGratis.ttf"
const FONT_ITALIC_PATH: String = "res://assets/fonts/BradleyGratis.ttf"
const FONT_DISPLAY_PATH: String = "res://assets/fonts/Chomsky.otf"
const FONT_PIXEL_PATH: String = "res://assets/fonts/BradleyGratis.ttf"
const FONT_MEDIEVAL_PATH: String = "res://assets/fonts/Chomsky.otf"
const GOTHIC_UI_DIR: String = "res://assets/sprites/ui/gothic/"

# --- Primary Dark-Fantasy Vintage Palette ---
const IRON_DEEP: Color = Color("#120f10")
const IRON_MID: Color = Color("#1d1818")
const IRON_EDGE: Color = Color("#2e2625")
const IRON_ALPHA: Color = Color(0.071, 0.059, 0.063, 0.94)

const BRASS_DARK: Color = Color("#624d2d")
const BRASS_MID: Color = Color("#8f7242")
const BRASS_HI: Color = Color("#b08e56")
const BRASS_PEAK: Color = Color("#d9be86")

const GK_GOLD_HOVER: Color = Color("#F2D27A")
const GK_IVORY: Color = Color("#E8E2D4")

const IVORY: Color = Color("#e3d7be")
const PARCHMENT_MUTED: Color = Color("#a99a80")
const BLOOD: Color = Color("#8c1d24")
const BLOOD_BRIGHT: Color = Color("#c2363a")
const TALLOW: Color = Color("#cca354")
const VEIL_SILVER: Color = Color("#8ea8ba")
const STEEL: Color = Color("#a2a8b2")
const DISABLED_ASH: Color = Color("#6b6258")

# --- Backward-Compatible Vintage Aliases (Zero Neon) ---
const OBSIDIAN: Color = IRON_DEEP
const OBSIDIAN_ALPHA: Color = IRON_ALPHA
const SLATE: Color = IRON_MID
const SLATE_HOVER: Color = IRON_EDGE
const SLATE_PRESSED: Color = IRON_DEEP
const SLATE_DISABLED: Color = Color(0.09, 0.08, 0.08, 0.72)

const GOLD: Color = BRASS_HI
const GOLD_BRIGHT: Color = BRASS_PEAK
const GOLD_DIM: Color = Color(0.690, 0.557, 0.337, 0.48)

const LUNAR_CYAN: Color = VEIL_SILVER
const LUNAR_CYAN_SOFT: Color = Color(0.557, 0.659, 0.729, 0.24)
const CRIMSON: Color = BLOOD
const CRIMSON_BRIGHT: Color = BLOOD_BRIGHT
const AMBER: Color = TALLOW
const PARCHMENT: Color = IVORY
const MUTED_SILVER: Color = PARCHMENT_MUTED
const DISABLED_TEXT: Color = DISABLED_ASH

static var _font_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _slider_grabber_normal: Texture2D = null
static var _slider_grabber_highlight: Texture2D = null
static var _slider_grabber_disabled: Texture2D = null


# --- RESOURCE LOADERS & CACHES ---

static func _load_font_cached(path: String) -> Font:
	if _font_cache.has(path):
		return _font_cache[path] as Font
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Font:
			_font_cache[path] = res
			return res as Font
	return null


static func font_display() -> Font:
	var f: Font = _load_font_cached(FONT_DISPLAY_PATH)
	if f != null:
		return f
	return _load_font_cached(FONT_TITLE_PATH)


static func font_body() -> Font:
	var f: Font = _load_font_cached(FONT_PIXEL_PATH)
	if f != null:
		return f
	return _load_font_cached(FONT_BODY_PATH)


static func font_medieval() -> Font:
	var f: Font = _load_font_cached(FONT_MEDIEVAL_PATH)
	if f != null:
		return f
	return _load_font_cached(FONT_TITLE_PATH)


static func get_title_font() -> Font:
	return font_display()


static func get_body_font() -> Font:
	return font_body()


static func get_italic_font() -> Font:
	return _load_font_cached(FONT_ITALIC_PATH)


static func get_medieval_font() -> Font:
	return font_medieval()


static func get_gothic_texture(tex_name_or_path: String) -> Texture2D:
	var path: String = tex_name_or_path
	if not path.begins_with("res://"):
		path = GOTHIC_UI_DIR + path
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			_tex_cache[path] = res
			return res as Texture2D
	return null


static func clear_caches() -> void:
	_font_cache.clear()
	_tex_cache.clear()
	_slider_grabber_normal = null
	_slider_grabber_highlight = null
	_slider_grabber_disabled = null


# --- 9-SLICE STYLEBOX TEXTURE FACTORIES ---

static func _make_nine_slice(
	tex_name_or_path: String,
	margin_l: float,
	margin_t: float,
	margin_r: float,
	margin_b: float,
	pad_l: float,
	pad_t: float,
	pad_r: float,
	pad_b: float,
	modulate: Color = Color.WHITE
) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = get_gothic_texture(tex_name_or_path)
	sb.texture_margin_left = margin_l
	sb.texture_margin_top = margin_t
	sb.texture_margin_right = margin_r
	sb.texture_margin_bottom = margin_b
	sb.content_margin_left = pad_l
	sb.content_margin_top = pad_t
	sb.content_margin_right = pad_r
	sb.content_margin_bottom = pad_b
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.modulate_color = modulate
	return sb


static func make_gk_pause_panel(pad_h: float = 20.0, pad_v: float = 18.0) -> StyleBoxTexture:
	return _make_nine_slice(
		"panel_gk_pause.png",
		18.0, 18.0, 18.0, 18.0,
		pad_h, pad_v, pad_h, pad_v
	)


static func make_dark_filigree_panel(pad_h: float = 24.0, pad_v: float = 20.0) -> StyleBoxTexture:
	return _make_nine_slice(
		"panel_dark_filigree.png",
		18.0, 18.0, 18.0, 18.0,
		pad_h, pad_v, pad_h, pad_v
	)


static func create_iron_panel(pad_h: float = 18.0, pad_v: float = 14.0) -> StyleBoxTexture:
	return _make_nine_slice(
		"panel_iron_frame.png",
		12.0, 12.0, 12.0, 12.0,
		pad_h, pad_v, pad_h, pad_v
	)


static func create_parchment_panel(pad_h: float = 22.0, pad_v: float = 18.0) -> StyleBoxTexture:
	return _make_nine_slice(
		"panel_parchment_ledger.png",
		14.0, 14.0, 14.0, 14.0,
		pad_h, pad_v, pad_h, pad_v
	)


static func create_recessed_card(pad_h: float = 14.0, pad_v: float = 12.0) -> StyleBoxTexture:
	return _make_nine_slice(
		"panel_card_recessed.png",
		8.0, 8.0, 8.0, 8.0,
		pad_h, pad_v, pad_h, pad_v
	)


static func make_button_style(
	tex_path: String = "btn_gk_normal.png",
	pad_h: float = 16.0,
	pad_v: float = 7.0,
	modulate: Color = Color.WHITE
) -> StyleBoxTexture:
	return _make_nine_slice(
		tex_path,
		8.0, 8.0, 8.0, 8.0,
		pad_h, pad_v, pad_h, pad_v,
		modulate
	)


static func create_button_texture_style(
	tex_path: String,
	pad_h: float = 18.0,
	pad_v: float = 9.0,
	modulate: Color = Color.WHITE
) -> StyleBoxTexture:
	return _make_nine_slice(
		tex_path,
		8.0, 8.0, 8.0, 8.0,
		pad_h, pad_v, pad_h, pad_v,
		modulate
	)


static func create_bar_bg_texture(is_boss: bool = false) -> StyleBoxTexture:
	if is_boss:
		return _make_nine_slice(
			"bar_frame_boss.png",
			12.0, 3.0, 12.0, 3.0,
			9.0, 3.0, 9.0, 3.0
		)
	return _make_nine_slice(
		"bar_frame_hud.png",
		10.0, 2.0, 10.0, 2.0,
		7.0, 2.0, 7.0, 2.0
	)


static func create_bar_fill_texture(fill_name: String) -> StyleBoxTexture:
	var file_name: String = fill_name
	if not file_name.ends_with(".png"):
		file_name = "bar_fill_%s.png" % fill_name
	var sb := StyleBoxTexture.new()
	sb.texture = get_gothic_texture(file_name)
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return sb


static func build_theme() -> Theme:
	var theme := Theme.new()
	var pixel_font: Font = font_body()
	if pixel_font != null:
		theme.default_font = pixel_font
	theme.default_font_size = 17
	theme.set_stylebox("normal", "Button", make_button_style("btn_gk_normal.png"))
	theme.set_stylebox("hover", "Button", make_button_style("btn_gk_hover.png"))
	theme.set_stylebox("focus", "Button", make_button_style("btn_gk_hover.png"))
	theme.set_stylebox("pressed", "Button", make_button_style("btn_gk_pressed.png"))
	theme.set_stylebox("disabled", "Button", make_button_style("btn_gk_normal.png", 16.0, 7.0, Color(0.62, 0.60, 0.60, 0.72)))
	theme.set_color("font_color", "Button", GK_IVORY)
	theme.set_color("font_hover_color", "Button", GK_GOLD_HOVER)
	theme.set_color("font_focus_color", "Button", GK_GOLD_HOVER)
	theme.set_color("font_pressed_color", "Button", PARCHMENT_MUTED)
	theme.set_color("font_disabled_color", "Button", DISABLED_ASH)
	theme.set_stylebox("panel", "PanelContainer", make_gk_pause_panel())
	return theme


# --- WIDGET STYLERS ---

static func apply_iron_button(btn: Button, primary: bool = false) -> void:
	if not is_instance_valid(btn):
		return

	var ui_font: Font = font_body()
	if ui_font != null:
		btn.add_theme_font_override("font", ui_font)
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.06, 0.95))
	btn.add_theme_constant_override("outline_size", 2)

	var normal_mod: Color = Color(1.06, 1.03, 0.96, 1.0) if primary else Color.WHITE
	var normal_sb: StyleBoxTexture = make_button_style("btn_gk_normal.png", 16.0, 7.0, normal_mod)
	var hover_sb: StyleBoxTexture = make_button_style("btn_gk_hover.png", 16.0, 7.0)
	var focus_sb: StyleBoxTexture = make_button_style("btn_gk_hover.png", 16.0, 7.0, Color(1.06, 1.04, 0.98, 1.0))
	var pressed_sb: StyleBoxTexture = make_button_style("btn_gk_pressed.png", 16.0, 7.0)
	var disabled_sb: StyleBoxTexture = make_button_style("btn_gk_normal.png", 16.0, 7.0, Color(0.62, 0.60, 0.60, 0.70))

	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("focus", focus_sb)
	btn.add_theme_stylebox_override("pressed", pressed_sb)
	btn.add_theme_stylebox_override("disabled", disabled_sb)

	btn.add_theme_color_override("font_color", GK_GOLD_HOVER if primary else GK_IVORY)
	btn.add_theme_color_override("font_hover_color", GK_GOLD_HOVER)
	btn.add_theme_color_override("font_focus_color", GK_GOLD_HOVER)
	btn.add_theme_color_override("font_pressed_color", PARCHMENT_MUTED)
	btn.add_theme_color_override("font_disabled_color", DISABLED_ASH)
	btn.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.95))
	btn.add_theme_constant_override("outline_size", 2)
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.focus_mode = Control.FOCUS_ALL


static func style_button(
	btn: Button,
	primary: bool = false,
	menu_text_only: bool = false
) -> void:
	if not is_instance_valid(btn):
		return

	if menu_text_only:
		var ui_font: Font = font_body()
		if ui_font != null:
			btn.add_theme_font_override("font", ui_font)

		var empty_normal := StyleBoxEmpty.new()
		empty_normal.content_margin_left = 26.0
		empty_normal.content_margin_right = 26.0
		empty_normal.content_margin_top = 8.0
		empty_normal.content_margin_bottom = 8.0

		var hover_strip := StyleBoxFlat.new()
		hover_strip.bg_color = Color(0.11, 0.09, 0.13, 0.66)
		hover_strip.border_color = GK_GOLD_HOVER
		hover_strip.border_width_top = 1
		hover_strip.border_width_bottom = 1
		hover_strip.border_width_left = 0
		hover_strip.border_width_right = 0
		hover_strip.content_margin_left = 26.0
		hover_strip.content_margin_right = 26.0
		hover_strip.content_margin_top = 8.0
		hover_strip.content_margin_bottom = 8.0

		var focus_strip := StyleBoxFlat.new()
		focus_strip.bg_color = Color(0.14, 0.11, 0.16, 0.76)
		focus_strip.border_color = GK_GOLD_HOVER
		focus_strip.border_width_top = 1
		focus_strip.border_width_bottom = 1
		focus_strip.border_width_left = 2
		focus_strip.border_width_right = 2
		focus_strip.content_margin_left = 24.0
		focus_strip.content_margin_right = 24.0
		focus_strip.content_margin_top = 8.0
		focus_strip.content_margin_bottom = 8.0

		var pressed_strip := StyleBoxFlat.new()
		pressed_strip.bg_color = Color(0.20, 0.08, 0.10, 0.80)
		pressed_strip.border_color = GK_GOLD_HOVER
		pressed_strip.border_width_top = 1
		pressed_strip.border_width_bottom = 1
		pressed_strip.content_margin_left = 26.0
		pressed_strip.content_margin_right = 26.0
		pressed_strip.content_margin_top = 8.0
		pressed_strip.content_margin_bottom = 8.0

		btn.add_theme_stylebox_override("normal", empty_normal)
		btn.add_theme_stylebox_override("hover", hover_strip)
		btn.add_theme_stylebox_override("focus", focus_strip)
		btn.add_theme_stylebox_override("pressed", pressed_strip)
		btn.add_theme_stylebox_override("disabled", empty_normal)

		btn.add_theme_color_override("font_color", GK_GOLD_HOVER if primary else GK_IVORY)
		btn.add_theme_color_override("font_hover_color", GK_GOLD_HOVER)
		btn.add_theme_color_override("font_focus_color", GK_GOLD_HOVER)
		btn.add_theme_color_override("font_pressed_color", BRASS_HI)
		btn.add_theme_color_override("font_disabled_color", DISABLED_ASH)
		btn.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.04, 0.92))
		btn.add_theme_constant_override("outline_size", 2)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.focus_mode = Control.FOCUS_ALL
	else:
		apply_iron_button(btn, primary)


static func style_checkbox(cb: BaseButton) -> void:
	if not is_instance_valid(cb):
		return

	var body_font: Font = get_body_font()
	if body_font != null:
		cb.add_theme_font_override("font", body_font)

	var tex_off: Texture2D = get_gothic_texture("check_iron_off.png")
	var tex_on: Texture2D = get_gothic_texture("check_iron_on.png")
	if tex_off != null:
		cb.add_theme_icon_override("unchecked", tex_off)
		cb.add_theme_icon_override("unchecked_disabled", tex_off)
		cb.add_theme_icon_override("unchecked_mirrored", tex_off)
		cb.add_theme_icon_override("unchecked_disabled_mirrored", tex_off)
	if tex_on != null:
		cb.add_theme_icon_override("checked", tex_on)
		cb.add_theme_icon_override("checked_disabled", tex_on)
		cb.add_theme_icon_override("checked_mirrored", tex_on)
		cb.add_theme_icon_override("checked_disabled_mirrored", tex_on)

	cb.add_theme_color_override("font_color", IVORY)
	cb.add_theme_color_override("font_hover_color", BRASS_PEAK)
	cb.add_theme_color_override("font_pressed_color", BRASS_PEAK)
	cb.add_theme_color_override("font_hover_pressed_color", BRASS_PEAK)
	cb.add_theme_color_override("font_focus_color", BRASS_PEAK)
	cb.add_theme_color_override("font_disabled_color", DISABLED_ASH)
	cb.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.94))
	cb.add_theme_constant_override("outline_size", 2)
	cb.add_theme_constant_override("h_separation", 10)

	var focus_box := StyleBoxFlat.new()
	focus_box.bg_color = Color(0.14, 0.10, 0.08, 0.50)
	focus_box.border_color = BRASS_HI
	focus_box.set_border_width_all(1)
	focus_box.content_margin_left = 6.0
	focus_box.content_margin_right = 6.0
	focus_box.content_margin_top = 3.0
	focus_box.content_margin_bottom = 3.0
	cb.add_theme_stylebox_override("focus", focus_box)

	var flat_empty := StyleBoxEmpty.new()
	cb.add_theme_stylebox_override("normal", flat_empty)
	cb.add_theme_stylebox_override("hover", flat_empty)
	cb.add_theme_stylebox_override("pressed", flat_empty)
	cb.add_theme_stylebox_override("hover_pressed", flat_empty)
	cb.add_theme_stylebox_override("disabled", flat_empty)
	cb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cb.focus_mode = Control.FOCUS_ALL


static func _ensure_slider_grabbers() -> void:
	if _slider_grabber_normal != null:
		return
	_slider_grabber_normal = _build_chamfered_brass_grabber(BRASS_HI, BRASS_PEAK, IRON_DEEP)
	_slider_grabber_highlight = _build_chamfered_brass_grabber(BRASS_PEAK, IVORY, BLOOD)
	_slider_grabber_disabled = _build_chamfered_brass_grabber(DISABLED_ASH, PARCHMENT_MUTED, IRON_DEEP)


static func _build_chamfered_brass_grabber(body: Color, edge: Color, core: Color) -> ImageTexture:
	var w: int = 10
	var h: int = 16
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	for y: int in range(h):
		for x: int in range(w):
			# Chamfered 1px corners for a forged gothic rivet / slider stud
			var is_corner: bool = (x == 0 or x == w - 1) and (y == 0 or y == h - 1)
			if is_corner:
				continue
			var is_outer: bool = x == 0 or x == w - 1 or y == 0 or y == h - 1
			var is_bevel: bool = x == 1 or x == w - 2 or y == 1 or y == h - 2
			var is_center: bool = x >= 4 and x <= 5 and y >= 6 and y <= 9
			if is_outer:
				img.set_pixel(x, y, Color("#0a0808"))
			elif is_bevel:
				img.set_pixel(x, y, edge if (y <= 2 or x == 1) else BRASS_DARK)
			elif is_center:
				img.set_pixel(x, y, core)
			else:
				img.set_pixel(x, y, body)

	return ImageTexture.create_from_image(img)


static func style_slider(slider: HSlider) -> void:
	if not is_instance_valid(slider):
		return
	_ensure_slider_grabbers()

	var track := StyleBoxFlat.new()
	track.bg_color = IRON_DEEP
	track.border_color = BRASS_DARK
	track.set_border_width_all(1)
	track.content_margin_top = 2.0
	track.content_margin_bottom = 2.0
	slider.add_theme_stylebox_override("slider", track)

	var fill := StyleBoxFlat.new()
	fill.bg_color = BRASS_MID
	fill.border_width_top = 1
	fill.border_color = BRASS_HI
	slider.add_theme_stylebox_override("grabber_area", fill)

	var fill_hl := StyleBoxFlat.new()
	fill_hl.bg_color = BRASS_HI
	fill_hl.border_width_top = 1
	fill_hl.border_color = BRASS_PEAK
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_hl)

	if _slider_grabber_normal != null:
		slider.add_theme_icon_override("grabber", _slider_grabber_normal)
	if _slider_grabber_highlight != null:
		slider.add_theme_icon_override("grabber_highlight", _slider_grabber_highlight)
	if _slider_grabber_disabled != null:
		slider.add_theme_icon_override("grabber_disabled", _slider_grabber_disabled)

	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slider.focus_mode = Control.FOCUS_ALL


static func style_separator(sep: HSeparator, color: Color = BRASS_DARK) -> void:
	if not is_instance_valid(sep):
		return
	var line := StyleBoxFlat.new()
	line.bg_color = color
	line.content_margin_top = 1.0
	line.content_margin_bottom = 0.0
	sep.add_theme_stylebox_override("separator", line)


# --- ORNAMENT & PIXEL ICON CONSTRUCTORS ---

static func create_divider(width: float = 280.0, height: float = 14.0) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = get_gothic_texture("divider_filigree.png")
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(width, height)
	rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func create_pixel_icon(icon_name: String, size: float = 22.0) -> TextureRect:
	var file_name: String = icon_name
	if not file_name.ends_with(".png"):
		file_name = "icon_%s.png" % icon_name
	var rect := TextureRect.new()
	rect.texture = get_gothic_texture(file_name)
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(size, size)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


# --- TYPOGRAPHY HELPERS ---

static func apply_title_font(ctrl: Control, size: int = 22, color: Color = IVORY) -> void:
	if not is_instance_valid(ctrl):
		return
	var font: Font = get_title_font()
	if font != null:
		ctrl.add_theme_font_override("font", font)
	ctrl.add_theme_font_size_override("font_size", size)
	ctrl.add_theme_color_override("font_color", color)


static func apply_body_font(ctrl: Control, size: int = 17, color: Color = IVORY) -> void:
	if not is_instance_valid(ctrl):
		return
	var font: Font = get_body_font()
	if font != null:
		ctrl.add_theme_font_override("font", font)
	ctrl.add_theme_font_size_override("font_size", maxi(size, 15))
	ctrl.add_theme_color_override("font_color", color)
	ctrl.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.94))
	ctrl.add_theme_constant_override("outline_size", 2)


static func apply_italic_font(ctrl: Control, size: int = 16, color: Color = PARCHMENT_MUTED) -> void:
	if not is_instance_valid(ctrl):
		return
	var font: Font = get_italic_font()
	if font != null:
		ctrl.add_theme_font_override("font", font)
	ctrl.add_theme_font_size_override("font_size", maxi(size, 15))
	ctrl.add_theme_color_override("font_color", color)
	ctrl.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.94))
	ctrl.add_theme_constant_override("outline_size", 2)


static func apply_medieval_font(ctrl: Control, size: int = 18, color: Color = IVORY) -> void:
	if not is_instance_valid(ctrl):
		return
	var font: Font = font_medieval()
	if font != null:
		ctrl.add_theme_font_override("font", font)
	ctrl.add_theme_font_size_override("font_size", size)
	ctrl.add_theme_color_override("font_color", color)


static func apply_text_shadow(ctrl: Control, shadow_alpha: float = 0.85, offset_y: int = 2) -> void:
	if not is_instance_valid(ctrl):
		return
	if ctrl is Label:
		ctrl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, shadow_alpha))
		ctrl.add_theme_constant_override("shadow_offset_x", 1)
		ctrl.add_theme_constant_override("shadow_offset_y", offset_y)
		ctrl.add_theme_color_override("font_outline_color", Color(0.04, 0.025, 0.025, shadow_alpha * 0.9))
		ctrl.add_theme_constant_override("outline_size", 2)
	else:
		ctrl.add_theme_color_override("font_outline_color", Color(0.04, 0.025, 0.025, shadow_alpha * 0.9))
		ctrl.add_theme_constant_override("outline_size", 2)


static func spaced_caps(text: String) -> String:
	var upper: String = text.strip_edges().to_upper()
	if upper.is_empty():
		return ""
	var words: PackedStringArray = upper.split(" ", false)
	var spaced_words: PackedStringArray = PackedStringArray()
	for word: String in words:
		var chars: PackedStringArray = PackedStringArray()
		for i: int in range(word.length()):
			chars.append(word[i])
		spaced_words.append(" ".join(chars))
	return "   ".join(spaced_words)


## Maps any legacy/external accent color (such as bright cyan) onto our vintage palette
## so ceremonial banners and alerts remain visually cohesive.
static func harmonize_vintage_accent(accent: Color) -> Color:
	if accent.r > 0.72 and accent.g < 0.45 and accent.b < 0.55:
		return BLOOD_BRIGHT
	if accent.b > 0.72 and accent.g > 0.72 and accent.r < 0.72:
		return VEIL_SILVER
	if accent.r > 0.75 and accent.g > 0.58:
		return BRASS_PEAK
	return IVORY


# --- MICRO-ANIMATIONS (RESPECTING REDUCED FLASHES) ---

static func _is_reduced_flashes(node: Node) -> bool:
	if not is_instance_valid(node):
		return false
	var gs: Node = node.get_node_or_null("/root/GameState")
	return is_instance_valid(gs) and bool(gs.get("reduced_flashes"))


static func animate_pop(control: Control, peak_scale: float = 1.10, duration: float = 0.24) -> Tween:
	if not is_instance_valid(control):
		return null

	if control.has_meta("_unveil_pop_tween"):
		var prev: Variant = control.get_meta("_unveil_pop_tween")
		if prev is Tween and (prev as Tween).is_running():
			(prev as Tween).kill()

	var effective_peak: float = peak_scale
	if _is_reduced_flashes(control):
		effective_peak = lerpf(1.0, peak_scale, 0.40)

	control.pivot_offset = control.size * 0.5
	control.scale = Vector2.ONE * effective_peak

	var tw: Tween = control.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(control, "scale", Vector2.ONE, duration)
	control.set_meta("_unveil_pop_tween", tw)
	return tw


static func animate_panel_in(control: Control, duration: float = 0.26) -> Tween:
	if not is_instance_valid(control):
		return null

	if control.has_meta("_unveil_in_tween"):
		var prev: Variant = control.get_meta("_unveil_in_tween")
		if prev is Tween and (prev as Tween).is_running():
			(prev as Tween).kill()

	control.pivot_offset = control.size * 0.5
	control.modulate.a = 0.0
	var start_scale: float = 0.985 if _is_reduced_flashes(control) else 0.96
	control.scale = Vector2.ONE * start_scale

	var tw: Tween = control.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(control, "modulate:a", 1.0, duration) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(control, "scale", Vector2.ONE, duration + 0.04) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	control.set_meta("_unveil_in_tween", tw)
	return tw


static func format_time_mmss(total_seconds: float) -> String:
	var clamped: int = maxi(0, int(floor(total_seconds)))
	var mins: int = clamped / 60
	var secs: int = clamped % 60
	return "%02d:%02d" % [mins, secs]
