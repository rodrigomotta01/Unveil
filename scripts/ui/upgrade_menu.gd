extends CanvasLayer

## Altar do Véu — Tarot-Parchment Skill & Ascension Screen.
## Auto-mounted by LevelBase. Listens to GameState.upgrade_menu_requested,
## pauses gameplay while open, maintains full mouse/keyboard/gamepad navigation,
## and presents 3 hand-inked cream parchment tarot cards with woodcut illustrations.

const FONT_PIRATA_PATH: String = "res://assets/fonts/Chomsky.otf"
const FONT_PIXEL_PATH: String = "res://assets/fonts/BradleyGratis.ttf"

const TEX_CARD_TAROT_PATH: String = "res://assets/sprites/ui/gothic/card_dark_pixel.png"
const TEX_PANEL_FILIGREE_PATH: String = "res://assets/sprites/ui/gothic/panel_dark_filigree.png"
const TEX_BTN_PARCHMENT_NORMAL_PATH: String = "res://assets/sprites/ui/gothic/btn_gk_normal.png"
const TEX_BTN_PARCHMENT_HOVER_PATH: String = "res://assets/sprites/ui/gothic/btn_gk_hover.png"

const COLOR_BACKDROP := Color(0.03, 0.03, 0.06, 0.92)
const COLOR_GOLD := Color("#E8C468")
const COLOR_GOLD_RULE := Color("#B89444")
const COLOR_IVORY := Color("#EFE6D2")
const COLOR_INK_DARK := Color("#F0E6CE")
const COLOR_INK_WARM := Color("#CFC5B0")
const COLOR_INK_CRIMSON := Color("#E8B858")
const COLOR_INK_MUTED := Color("#7C7886")
const COLOR_SHADOW := Color(0.01, 0.01, 0.02, 0.95)

const UPGRADE_CATALOG: Array[Dictionary] = [
	{
		"key": "blade",
		"title": "Lâmina",
		"art": "res://assets/sprites/ui/gothic/art_skill_blade_dark.png",
		"desc": "+1 Dano · +14% Velocidade",
	},
	{
		"key": "lantern",
		"title": "Lanterna",
		"art": "res://assets/sprites/ui/gothic/art_skill_lantern_dark.png",
		"desc": "+35 Bateria · +32% Dreno",
	},
	{
		"key": "vigor",
		"title": "Vigor",
		"art": "res://assets/sprites/ui/gothic/art_skill_vigor_dark.png",
		"desc": "+1 Vida · Dash mais rápido",
	},
]

var _font_pirata: Font = null
var _font_pixel: Font = null
var _tex_card_tarot: Texture2D = null

var _root: Control = null
var _content_box: VBoxContainer = null
var _points_plate: PanelContainer = null
var _points_label: Label = null
var _forge_button: Button = null
var _close_button: Button = null
var _card_refs: Dictionary = {} # key -> Dictionary of card UI nodes
var _card_tweens: Dictionary = {} # key -> Tween
var _is_open: bool = false


func _ready() -> void:
	layer = 35
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_font_pirata = load(FONT_PIRATA_PATH) as Font
	_font_pixel = load(FONT_PIXEL_PATH) as Font
	_tex_card_tarot = load(TEX_CARD_TAROT_PATH) as Texture2D

	_build_ui()

	GameState.upgrade_menu_requested.connect(_on_upgrade_menu_requested)
	GameState.coins_changed.connect(_on_coins_changed)
	GameState.upgrades_changed.connect(_on_upgrades_changed)


func _exit_tree() -> void:
	if GameState.upgrade_menu_requested.is_connected(_on_upgrade_menu_requested):
		GameState.upgrade_menu_requested.disconnect(_on_upgrade_menu_requested)
	if GameState.coins_changed.is_connected(_on_coins_changed):
		GameState.coins_changed.disconnect(_on_coins_changed)
	if GameState.upgrades_changed.is_connected(_on_upgrades_changed):
		GameState.upgrades_changed.disconnect(_on_upgrades_changed)


func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event.is_action_pressed("Pause") or event.is_action_pressed("Upgrade") or event.is_action_pressed("ui_cancel"):
		close_menu()
		get_viewport().set_input_as_handled()


func is_menu_open() -> bool:
	return _is_open


func is_open() -> bool:
	return _is_open


func open_menu() -> void:
	if _is_open:
		return
	if not _can_open_now():
		return

	_is_open = true
	visible = true
	if is_instance_valid(_root):
		_root.visible = true

	get_tree().paused = true
	AudioManager.play_sfx("ui_click", 0.0, 0.02)
	_refresh_ui()
	call_deferred("_focus_first_interactive")
	call_deferred("_animate_open")


func close_menu() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	if is_instance_valid(_root):
		_root.visible = false
	get_tree().paused = false
	AudioManager.play_sfx("ui_click", -2.0, 0.02)


func _can_open_now() -> bool:
	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	if tree.root.get_node_or_null("VictoryScreen") != null:
		return false

	var player: Node = tree.get_first_node_in_group("player")
	if is_instance_valid(player):
		if player.get("is_dead") == true or player.get("is_praying") == true:
			return false
		if player is CharacterBody2D:
			var body := player as CharacterBody2D
			if not body.is_on_floor() or body.velocity.y < -1.0:
				return false

	var game: Node = tree.get_first_node_in_group("game")
	if is_instance_valid(game):
		if bool(game.get("is_player_dying")):
			return false
		var pause_menu: Node = game.get_node_or_null("PauseMenu")
		if is_instance_valid(pause_menu) and bool(pause_menu.get("_is_open")):
			return false
	return true


func _animate_open() -> void:
	if not is_instance_valid(_content_box):
		return
	_content_box.modulate.a = 0.0
	_content_box.pivot_offset = _content_box.size * 0.5
	_content_box.scale = Vector2(0.985, 0.985) if GameState.reduced_flashes else Vector2(0.95, 0.95)
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(_content_box, "modulate:a", 1.0, 0.24) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_content_box, "scale", Vector2.ONE, 0.26) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "UpgradeRoot"
	_root.visible = false
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	# Full-screen dark ritual table backdrop
	var dim := ColorRect.new()
	dim.name = "RitualTableBackdrop"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = COLOR_BACKDROP
	_root.add_child(dim)

	# Subtle antique-gold ritual table inset border
	var table_border := Panel.new()
	table_border.name = "RitualTableBorder"
	table_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	table_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	table_border.offset_left = 18.0
	table_border.offset_top = 18.0
	table_border.offset_right = -18.0
	table_border.offset_bottom = -18.0
	var border_sb := StyleBoxFlat.new()
	border_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	border_sb.border_color = Color(COLOR_GOLD_RULE.r, COLOR_GOLD_RULE.g, COLOR_GOLD_RULE.b, 0.34)
	border_sb.set_border_width_all(2)
	table_border.add_theme_stylebox_override("panel", border_sb)
	_root.add_child(table_border)

	# Centered ritual layout
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	_content_box = VBoxContainer.new()
	_content_box.name = "AltarContent"
	_content_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_content_box.add_theme_constant_override("separation", 18)
	center.add_child(_content_box)

	# --- Top Header: Title + Upgrade Points Badge ---
	var header_col := VBoxContainer.new()
	header_col.alignment = BoxContainer.ALIGNMENT_CENTER
	header_col.add_theme_constant_override("separation", 8)
	_content_box.add_child(header_col)

	var title := Label.new()
	title.name = "AltarTitle"
	title.text = "Altar de Melhorias"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font_pirata != null:
		title.add_theme_font_override("font", _font_pirata)
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", COLOR_GOLD)
	title.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.95))
	title.add_theme_constant_override("outline_size", 3)
	title.add_theme_color_override("font_shadow_color", COLOR_SHADOW)
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 3)
	header_col.add_child(title)

	# Crisp Golden Upgrade Points Badge + Coin Forge Button
	var badge_center := CenterContainer.new()
	header_col.add_child(badge_center)

	var badge_row := HBoxContainer.new()
	badge_row.name = "PointsAndForgeRow"
	badge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	badge_row.add_theme_constant_override("separation", 14)
	badge_center.add_child(badge_row)

	_points_plate = PanelContainer.new()
	_points_plate.name = "UpgradePointsBadge"
	_points_plate.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var filigree_tex: Texture2D = load(TEX_PANEL_FILIGREE_PATH) as Texture2D
	if filigree_tex != null:
		var plate_sb := StyleBoxTexture.new()
		plate_sb.texture = filigree_tex
		plate_sb.texture_margin_left = 14.0
		plate_sb.texture_margin_right = 14.0
		plate_sb.texture_margin_top = 10.0
		plate_sb.texture_margin_bottom = 10.0
		plate_sb.content_margin_left = 22.0
		plate_sb.content_margin_right = 22.0
		plate_sb.content_margin_top = 8.0
		plate_sb.content_margin_bottom = 8.0
		_points_plate.add_theme_stylebox_override("panel", plate_sb)
	else:
		var fallback_sb := StyleBoxFlat.new()
		fallback_sb.bg_color = Color(0.10, 0.08, 0.13, 0.94)
		fallback_sb.border_color = COLOR_GOLD_RULE
		fallback_sb.set_border_width_all(1)
		fallback_sb.content_margin_left = 18.0
		fallback_sb.content_margin_right = 18.0
		fallback_sb.content_margin_top = 6.0
		fallback_sb.content_margin_bottom = 6.0
		_points_plate.add_theme_stylebox_override("panel", fallback_sb)
	badge_row.add_child(_points_plate)

	_points_label = Label.new()
	_points_label.name = "UpgradePointsLabel"
	_points_label.text = "Pontos de Melhoria: 1"
	_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _font_pixel != null:
		_points_label.add_theme_font_override("font", _font_pixel)
	_points_label.add_theme_font_size_override("font_size", 18)
	_points_label.add_theme_color_override("font_color", COLOR_GOLD)
	_points_label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.94))
	_points_label.add_theme_constant_override("outline_size", 2)
	_points_plate.add_child(_points_label)

	_forge_button = Button.new()
	_forge_button.name = "ForgePointButton"
	_forge_button.text = "Forjar +1 Ponto (%d Fragmentos)" % GameState.COIN_FORGE_COST
	_forge_button.custom_minimum_size = Vector2(248.0, 38.0)
	_forge_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_forge_button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_forge_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_parchment_button(_forge_button, 17)
	_forge_button.pressed.connect(_on_forge_pressed)
	badge_row.add_child(_forge_button)

	# --- 3 Perfectly Aligned Equal-Size Dark Pixel-Art Cards (236x336 each) ---
	var cards_row := HBoxContainer.new()
	cards_row.name = "TarotCardsRow"
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 24)
	_content_box.add_child(cards_row)

	for entry: Dictionary in UPGRADE_CATALOG:
		var card: Control = _create_tarot_card(entry)
		cards_row.add_child(card)

	# --- Bottom Bar: Close Button ---
	var footer_center := CenterContainer.new()
	_content_box.add_child(footer_center)

	_close_button = Button.new()
	_close_button.name = "CloseAltarButton"
	_close_button.text = "Fechar [Esc]"
	_close_button.custom_minimum_size = Vector2(210.0, 42.0)
	_close_button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_parchment_button(_close_button, 18)
	_close_button.pressed.connect(close_menu)
	footer_center.add_child(_close_button)

	_wire_focus_neighbors()


func _style_parchment_button(btn: Button, font_size: int = 17) -> void:
	if _font_pixel != null:
		btn.add_theme_font_override("font", _font_pixel)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", COLOR_IVORY)
	btn.add_theme_color_override("font_hover_color", COLOR_GOLD)
	btn.add_theme_color_override("font_focus_color", COLOR_GOLD)
	btn.add_theme_color_override("font_pressed_color", COLOR_GOLD)
	btn.add_theme_color_override("font_disabled_color", COLOR_INK_MUTED)
	btn.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.94))
	btn.add_theme_constant_override("outline_size", 2)

	var tex_normal: Texture2D = load(TEX_BTN_PARCHMENT_NORMAL_PATH) as Texture2D
	var tex_hover: Texture2D = load(TEX_BTN_PARCHMENT_HOVER_PATH) as Texture2D

	if tex_normal != null:
		var sb_norm := StyleBoxTexture.new()
		sb_norm.texture = tex_normal
		sb_norm.texture_margin_left = 8.0
		sb_norm.texture_margin_right = 8.0
		sb_norm.texture_margin_top = 8.0
		sb_norm.texture_margin_bottom = 8.0
		btn.add_theme_stylebox_override("normal", sb_norm)

		var sb_hov := StyleBoxTexture.new()
		sb_hov.texture = tex_hover if tex_hover != null else tex_normal
		sb_hov.texture_margin_left = 8.0
		sb_hov.texture_margin_right = 8.0
		sb_hov.texture_margin_top = 8.0
		sb_hov.texture_margin_bottom = 8.0
		btn.add_theme_stylebox_override("hover", sb_hov)
		btn.add_theme_stylebox_override("focus", sb_hov)

		var sb_press := StyleBoxTexture.new()
		sb_press.texture = tex_hover if tex_hover != null else tex_normal
		sb_press.texture_margin_left = 8.0
		sb_press.texture_margin_right = 8.0
		sb_press.texture_margin_top = 8.0
		sb_press.texture_margin_bottom = 8.0
		sb_press.modulate_color = Color(0.85, 0.82, 0.78, 1.0)
		btn.add_theme_stylebox_override("pressed", sb_press)

		var sb_dis := StyleBoxTexture.new()
		sb_dis.texture = tex_normal
		sb_dis.texture_margin_left = 8.0
		sb_dis.texture_margin_right = 8.0
		sb_dis.texture_margin_top = 8.0
		sb_dis.texture_margin_bottom = 8.0
		sb_dis.modulate_color = Color(0.55, 0.54, 0.60, 0.75)
		btn.add_theme_stylebox_override("disabled", sb_dis)


func _create_tarot_card(entry: Dictionary) -> Control:
	var key: String = String(entry["key"])
	var art_path: String = String(entry["art"])

	var card := Control.new()
	card.name = "TarotCard_%s" % key
	card.custom_minimum_size = Vector2(236.0, 336.0)
	card.pivot_offset = Vector2(118.0, 168.0)

	# Dark Pixel-Art Card Backing (236x336, NEAREST)
	var bg := TextureRect.new()
	bg.name = "CardParchmentBg"
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.texture = _tex_card_tarot
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	card.add_child(bg)

	# Subtle golden hover/focus glow frame (hidden by default)
	var glow_border := Panel.new()
	glow_border.name = "CardHoverGlow"
	glow_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow_border.visible = false
	glow_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow_border.offset_left = -3.0
	glow_border.offset_top = -3.0
	glow_border.offset_right = 3.0
	glow_border.offset_bottom = 3.0
	var glow_sb := StyleBoxFlat.new()
	glow_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	glow_sb.border_color = COLOR_GOLD
	glow_sb.set_border_width_all(2)
	glow_sb.set_corner_radius_all(6)
	glow_border.add_theme_stylebox_override("panel", glow_sb)
	card.add_child(glow_border)

	# Uniformly aligned vertical layout inside the card
	var inner_margin := MarginContainer.new()
	inner_margin.name = "CardInnerMargin"
	inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner_margin.add_theme_constant_override("margin_left", 18)
	inner_margin.add_theme_constant_override("margin_right", 18)
	inner_margin.add_theme_constant_override("margin_top", 16)
	inner_margin.add_theme_constant_override("margin_bottom", 18)
	card.add_child(inner_margin)

	var card_col := VBoxContainer.new()
	card_col.name = "CardColumn"
	card_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_col.alignment = BoxContainer.ALIGNMENT_BEGIN
	card_col.add_theme_constant_override("separation", 8)
	inner_margin.add_child(card_col)

	# 1. Card Title (centered)
	var title_lbl := Label.new()
	title_lbl.name = "CardTitle"
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.text = String(entry["title"])
	title_lbl.custom_minimum_size = Vector2(0.0, 28.0)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_pirata != null:
		title_lbl.add_theme_font_override("font", _font_pirata)
	title_lbl.add_theme_font_size_override("font_size", 24)
	title_lbl.add_theme_color_override("font_color", COLOR_GOLD)
	card_col.add_child(title_lbl)

	# 2. Dark Pixel-Art Illustration (centered, fixed height for perfect alignment)
	var art_rect := TextureRect.new()
	art_rect.name = "CardIllustration"
	art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_rect.texture = load(art_path) as Texture2D
	art_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art_rect.custom_minimum_size = Vector2(156.0, 112.0)
	art_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card_col.add_child(art_rect)

	# 3. Level Pips (○ ○ / ● ○ / ● ●)
	var level_lbl := Label.new()
	level_lbl.name = "LevelPipsLabel"
	level_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_lbl.text = "○  ○"
	level_lbl.custom_minimum_size = Vector2(0.0, 22.0)
	level_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_pixel != null:
		level_lbl.add_theme_font_override("font", _font_pixel)
	level_lbl.add_theme_font_size_override("font_size", 18)
	level_lbl.add_theme_color_override("font_color", COLOR_GOLD)
	level_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.94))
	level_lbl.add_theme_constant_override("outline_size", 2)
	card_col.add_child(level_lbl)

	# 4. Concise 1-line description
	var desc_lbl := Label.new()
	desc_lbl.name = "DescLabel"
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_lbl.text = String(entry["desc"])
	desc_lbl.custom_minimum_size = Vector2(0.0, 24.0)
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _font_pixel != null:
		desc_lbl.add_theme_font_override("font", _font_pixel)
	desc_lbl.add_theme_font_size_override("font_size", 16)
	desc_lbl.add_theme_color_override("font_color", COLOR_INK_WARM)
	desc_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.94))
	desc_lbl.add_theme_constant_override("outline_size", 2)
	card_col.add_child(desc_lbl)

	# Expanding spacer pushes action buttons to the exact same bottom Y on all 3 cards
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_col.add_child(spacer)

	# 5. Aligned Action Button at bottom of card
	var action_btn := Button.new()
	action_btn.name = "CardButton_%s" % key
	action_btn.text = "Consagrar (1 Pt)"
	action_btn.custom_minimum_size = Vector2(188.0, 38.0)
	action_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	action_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	action_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_parchment_button(action_btn, 17)
	action_btn.pressed.connect(_on_upgrade_pressed.bind(key))
	action_btn.mouse_entered.connect(_on_card_highlight.bind(key, true))
	action_btn.mouse_exited.connect(_on_card_highlight.bind(key, false))
	action_btn.focus_entered.connect(_on_card_highlight.bind(key, true))
	action_btn.focus_exited.connect(_on_card_highlight.bind(key, false))
	card_col.add_child(action_btn)

	_card_refs[key] = {
		"card": card,
		"glow": glow_border,
		"level_label": level_lbl,
		"button": action_btn,
		"affordable": false,
	}
	return card


func _on_card_highlight(key: String, active: bool) -> void:
	if not _card_refs.has(key):
		return
	var ref: Dictionary = _card_refs[key] as Dictionary
	var card: Control = ref["card"] as Control
	var glow: Control = ref["glow"] as Control
	var affordable: bool = bool(ref.get("affordable", false))
	if not is_instance_valid(card):
		return

	if is_instance_valid(glow):
		glow.visible = active and affordable

	var target_scale: Vector2 = Vector2(1.04, 1.04) if (active and affordable) else Vector2.ONE
	if _card_tweens.has(key):
		var old_tw: Tween = _card_tweens[key] as Tween
		if old_tw != null and old_tw.is_running():
			old_tw.kill()

	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(card, "scale", target_scale, 0.14) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_card_tweens[key] = tw


func _wire_focus_neighbors() -> void:
	var buttons: Array[Button] = []
	for entry: Dictionary in UPGRADE_CATALOG:
		var key: String = String(entry["key"])
		var ref: Dictionary = _card_refs[key] as Dictionary
		buttons.append(ref["button"] as Button)

	for idx: int in range(buttons.size()):
		var btn: Button = buttons[idx]
		var left_btn: Button = buttons[(idx - 1 + buttons.size()) % buttons.size()]
		var right_btn: Button = buttons[(idx + 1) % buttons.size()]
		btn.focus_neighbor_left = btn.get_path_to(left_btn)
		btn.focus_neighbor_right = btn.get_path_to(right_btn)
		btn.focus_neighbor_bottom = btn.get_path_to(_close_button)
		if is_instance_valid(_forge_button):
			btn.focus_neighbor_top = btn.get_path_to(_forge_button)
		else:
			btn.focus_neighbor_top = btn.get_path_to(_close_button)

	if buttons.size() > 0 and is_instance_valid(_forge_button):
		_forge_button.focus_neighbor_bottom = _forge_button.get_path_to(buttons[0])
		_forge_button.focus_neighbor_top = _forge_button.get_path_to(_close_button)

	if buttons.size() > 0 and is_instance_valid(_close_button):
		_close_button.focus_neighbor_top = _close_button.get_path_to(buttons[0])
		if is_instance_valid(_forge_button):
			_close_button.focus_neighbor_bottom = _close_button.get_path_to(_forge_button)
		else:
			_close_button.focus_neighbor_bottom = _close_button.get_path_to(buttons[0])


func _focus_first_interactive() -> void:
	for entry: Dictionary in UPGRADE_CATALOG:
		var key: String = String(entry["key"])
		var ref: Dictionary = _card_refs[key] as Dictionary
		var btn: Button = ref["button"] as Button
		if is_instance_valid(btn) and not btn.disabled:
			btn.grab_focus()
			return
	if is_instance_valid(_forge_button) and not _forge_button.disabled:
		_forge_button.grab_focus()
		return
	if is_instance_valid(_close_button):
		_close_button.grab_focus()


func _format_level_pips(level: int, max_level: int) -> String:
	var parts: PackedStringArray = []
	for i: int in range(max_level):
		parts.append("●" if i < level else "○")
	return "  ".join(parts)


func _refresh_ui() -> void:
	var pts: int = GameState.get_upgrade_points()
	var can_forge: bool = GameState.can_forge_upgrade_point()
	var all_maxed: bool = (
		GameState.blade_level + GameState.lantern_level + GameState.vigor_level
		>= GameState.MAX_UPGRADE_LEVEL * 3
	)

	if is_instance_valid(_points_label):
		_points_label.text = "Pontos de Melhoria: %d" % pts
		_points_label.add_theme_color_override("font_color", COLOR_GOLD if pts > 0 else COLOR_INK_MUTED)

	if is_instance_valid(_forge_button):
		if all_maxed:
			_forge_button.text = "Consagrações Completas"
			_forge_button.disabled = true
			_forge_button.mouse_default_cursor_shape = Control.CURSOR_ARROW
		else:
			_forge_button.text = "Forjar +1 Ponto (%d Fragmentos)" % GameState.COIN_FORGE_COST
			_forge_button.disabled = not can_forge
			_forge_button.mouse_default_cursor_shape = (
				Control.CURSOR_POINTING_HAND if can_forge else Control.CURSOR_ARROW
			)

	for entry: Dictionary in UPGRADE_CATALOG:
		var key: String = String(entry["key"])
		var ref: Dictionary = _card_refs[key] as Dictionary
		var card: Control = ref["card"] as Control
		var glow: Control = ref["glow"] as Control
		var level_lbl: Label = ref["level_label"] as Label
		var buy_btn: Button = ref["button"] as Button

		var lvl: int = GameState.get_upgrade_level(key)
		var is_max: bool = lvl >= GameState.MAX_UPGRADE_LEVEL
		var can_buy: bool = not is_max and GameState.can_purchase_upgrade(key)

		ref["affordable"] = can_buy
		level_lbl.text = _format_level_pips(lvl, GameState.MAX_UPGRADE_LEVEL)

		if is_max:
			level_lbl.add_theme_color_override("font_color", COLOR_GOLD)
			buy_btn.text = "Consagrado"
			buy_btn.disabled = true
			buy_btn.mouse_default_cursor_shape = Control.CURSOR_ARROW
			card.modulate = Color(0.84, 0.82, 0.78, 0.96)
			card.scale = Vector2.ONE
			if is_instance_valid(glow):
				glow.visible = false
		elif can_buy:
			level_lbl.add_theme_color_override("font_color", COLOR_GOLD)
			buy_btn.text = "Consagrar (1 Pt)"
			buy_btn.disabled = false
			buy_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			card.modulate = Color.WHITE
		else:
			level_lbl.add_theme_color_override("font_color", COLOR_INK_MUTED)
			buy_btn.text = "Sem Pontos"
			buy_btn.disabled = true
			buy_btn.mouse_default_cursor_shape = Control.CURSOR_ARROW
			card.modulate = Color(0.74, 0.72, 0.70, 0.92)
			card.scale = Vector2.ONE
			if is_instance_valid(glow):
				glow.visible = false


func _on_forge_pressed() -> void:
	if not GameState.can_forge_upgrade_point():
		AudioManager.play_sfx("shield_ricochet", -6.0, 0.04)
		return

	if not GameState.forge_upgrade_point_from_coins():
		return

	_refresh_ui()
	if is_instance_valid(_points_plate):
		_points_plate.pivot_offset = _points_plate.size * 0.5
		var ctw: Tween = create_tween()
		ctw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		ctw.tween_property(_points_plate, "scale", Vector2(1.08, 1.08), 0.08)
		ctw.tween_property(_points_plate, "scale", Vector2.ONE, 0.16)
	if is_instance_valid(_forge_button):
		_spawn_ember_burst(_forge_button.get_global_rect().get_center())
	call_deferred("_focus_first_interactive")


func _on_upgrade_pressed(key: String) -> void:
	if not GameState.can_purchase_upgrade(key):
		AudioManager.play_sfx("shield_ricochet", -6.0, 0.04)
		return

	var purchased: bool = GameState.purchase_upgrade(key)
	if not purchased:
		return

	_refresh_ui()
	_play_purchase_feedback(key)

	var ref: Dictionary = _card_refs.get(key, {}) as Dictionary
	var btn: Button = ref.get("button", null) as Button
	if not is_instance_valid(btn) or btn.disabled:
		call_deferred("_focus_first_interactive")


func _play_purchase_feedback(key: String) -> void:
	if is_instance_valid(_points_plate):
		_points_plate.pivot_offset = _points_plate.size * 0.5
		var ctw: Tween = create_tween()
		ctw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		ctw.tween_property(_points_plate, "scale", Vector2(1.08, 1.08), 0.08)
		ctw.tween_property(_points_plate, "scale", Vector2.ONE, 0.16)

	if not _card_refs.has(key):
		return
	var ref: Dictionary = _card_refs[key] as Dictionary
	var card: Control = ref["card"] as Control
	if not is_instance_valid(card):
		return

	# Brief golden flash + pop
	var orig_mod: Color = card.modulate
	if not GameState.reduced_flashes:
		card.modulate = Color(1.35, 1.24, 0.96, 1.0)
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2(1.08, 1.08), 0.09) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate", orig_mod, 0.28) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(card, "scale", Vector2.ONE, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_spawn_ember_burst(card.get_global_rect().get_center())


func _spawn_ember_burst(screen_pos: Vector2) -> void:
	if not is_instance_valid(_root):
		return
	var particles := CPUParticles2D.new()
	particles.process_mode = Node.PROCESS_MODE_ALWAYS
	particles.position = screen_pos
	particles.z_index = 20
	particles.one_shot = true
	particles.explosiveness = 0.90
	particles.amount = 8 if GameState.reduced_flashes else 18
	particles.lifetime = 0.52
	particles.direction = Vector2(0.0, -1.0)
	particles.spread = 180.0
	particles.gravity = Vector2(0.0, 120.0)
	particles.initial_velocity_min = 50.0
	particles.initial_velocity_max = 155.0
	particles.scale_amount_min = 2.0
	particles.scale_amount_max = 4.0
	particles.color = COLOR_GOLD

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([
		COLOR_IVORY,
		COLOR_GOLD,
		Color(0.72, 0.18, 0.22, 0.0),
	])
	particles.color_ramp = grad

	_root.add_child(particles)
	particles.emitting = true

	var tw: Tween = particles.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_interval(particles.lifetime + 0.25)
	tw.tween_callback(func() -> void:
		if is_instance_valid(particles):
			particles.queue_free()
	)


func _on_upgrade_menu_requested() -> void:
	if _is_open:
		close_menu()
	else:
		open_menu()


func _on_coins_changed(_total: int) -> void:
	if _is_open:
		_refresh_ui()


func _on_upgrades_changed() -> void:
	if _is_open:
		_refresh_ui()
