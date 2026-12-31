extends CanvasLayer

## Ornate Dark-Fantasy Victory Ledger for Unveil.
## Uses panel_dark_filigree.png with PirataOne-Regular "O VÉU FOI ROMPIDO" header,
## clean 2-column RPG stats table (Tempo, Fragmentos, Lore, Abates, Combo, Mortes,
## Rank Final) in PixelifySans, btn_gk_* action buttons, and slow golden embers.

@onready var root_control: Control = $Root
@onready var dim_rect: ColorRect = $Root/Dim
@onready var celebration_dust: Control = $Root/CelebrationDust
@onready var center_container: CenterContainer = $Root/CenterContainer
@onready var main_panel: PanelContainer = $Root/CenterContainer/Panel
@onready var panel_vbox: VBoxContainer = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer
@onready var eyebrow_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderRow/TitleCol/Eyebrow
@onready var title_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderRow/TitleCol/Title
@onready var subtitle_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderRow/TitleCol/Subtitle
@onready var rank_panel: PanelContainer = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderRow/RankPanel
@onready var rank_vbox: VBoxContainer = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderRow/RankPanel/RankVBox
@onready var rank_caption_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderRow/RankPanel/RankVBox/RankCaption
@onready var rank_letter_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderRow/RankPanel/RankVBox/RankLetter
@onready var rank_title_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderRow/RankPanel/RankVBox/RankTitle
@onready var score_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderRow/RankPanel/RankVBox/ScoreLabel
@onready var divider_top: HSeparator = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/DividerTop
@onready var divider_bottom: HSeparator = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/DividerBottom
@onready var results_card: PanelContainer = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ResultsCard
@onready var card_header_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ResultsCard/ResultsVBox/CardHeader
@onready var stats_grid: GridContainer = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ResultsCard/ResultsVBox/StatsGrid
@onready var upgrades_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ResultsCard/ResultsVBox/UpgradesValue
@onready var replay_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ButtonsRow/ReplayButton
@onready var menu_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ButtonsRow/MenuButton

const EMBER_COUNT: int = 38

var _ceremonial_banner: Control = null
var _sparks: Array[Dictionary] = []
var _spark_time: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 60
	get_tree().paused = true
	GameState.is_in_gameplay = false
	GameState.mark_run_completed()
	root_control.theme = UnveilTheme.build_theme()

	_build_ceremonial_wrapper()
	_apply_theme_and_data()
	_init_sparks()
	_wire_signals_and_focus()
	_play_fanfare()

	root_control.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(root_control, "modulate:a", 1.0, 0.55) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)

	call_deferred("_animate_ceremony")


func _process(delta: float) -> void:
	_spark_time += delta
	var speed_mult: float = 0.40 if GameState.reduced_flashes else 1.0
	for s: Dictionary in _sparks:
		var y: float = float(s["y"]) - float(s["vy"]) * delta * speed_mult
		if y < -0.05:
			y = 1.05
			s["x"] = randf()
		s["y"] = y
	if is_instance_valid(celebration_dust):
		celebration_dust.queue_redraw()


func _build_ceremonial_wrapper() -> void:
	var outer_vbox := VBoxContainer.new()
	outer_vbox.name = "VictoryStack"
	outer_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	outer_vbox.add_theme_constant_override("separation", 14)
	center_container.add_child(outer_vbox)

	_ceremonial_banner = Control.new()
	_ceremonial_banner.name = "VictoryBanner"
	_ceremonial_banner.custom_minimum_size = Vector2(720.0, 92.0)
	_ceremonial_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ceremonial_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_vbox.add_child(_ceremonial_banner)

	var banner_bg := TextureRect.new()
	banner_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_bg.texture = UnveilTheme.get_gothic_texture("banner_gradient.png")
	banner_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_ceremonial_banner.add_child(banner_bg)

	var banner_col := VBoxContainer.new()
	banner_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_col.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_col.add_theme_constant_override("separation", 4)
	_ceremonial_banner.add_child(banner_col)

	var banner_lbl := Label.new()
	banner_lbl.text = "O Véu Foi Rompido"
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UnveilTheme.apply_title_font(banner_lbl, 46, UnveilTheme.GK_GOLD_HOVER)
	banner_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.96))
	banner_lbl.add_theme_constant_override("shadow_offset_x", 0)
	banner_lbl.add_theme_constant_override("shadow_offset_y", 4)
	banner_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.98))
	banner_lbl.add_theme_constant_override("outline_size", 4)
	banner_col.add_child(banner_lbl)

	banner_col.add_child(UnveilTheme.create_divider(360.0, 12.0))

	main_panel.reparent(outer_vbox)
	main_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _apply_theme_and_data() -> void:
	if is_instance_valid(dim_rect):
		dim_rect.color = Color(0.018, 0.016, 0.024, 0.86)

	var rank_data: Dictionary = GameState.calculate_run_rank()
	var rank_str: String = String(rank_data.get("rank", "B"))
	var score_val: int = int(rank_data.get("score", 0))
	var rank_info: Dictionary = _get_rank_style(rank_str)
	var rank_color: Color = rank_info["color"] as Color

	# Ornate dark-fantasy obsidian & antique-gold filigree ledger.
	main_panel.custom_minimum_size = Vector2(650.0, 0.0)
	main_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	main_panel.add_theme_stylebox_override("panel", UnveilTheme.make_dark_filigree_panel(0.0, 0.0))

	# Header copy
	eyebrow_label.text = "CRÔNICA DA TRAVESSIA"
	UnveilTheme.apply_body_font(eyebrow_label, 12, UnveilTheme.BRASS_HI)
	UnveilTheme.apply_text_shadow(eyebrow_label, 0.80, 1)

	title_label.text = "A Chama Perseverou"
	UnveilTheme.apply_title_font(title_label, 30, UnveilTheme.GK_IVORY)
	UnveilTheme.apply_text_shadow(title_label, 0.92, 2)

	subtitle_label.text = "As sombras recuaram diante da luz que atravessou o véu."
	UnveilTheme.apply_body_font(subtitle_label, 16, UnveilTheme.PARCHMENT_MUTED)
	UnveilTheme.apply_text_shadow(subtitle_label, 0.78, 1)

	# Wax Seal + Rank Final Plaque
	rank_panel.custom_minimum_size = Vector2(174.0, 0.0)
	rank_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rank_panel.add_theme_stylebox_override("panel", UnveilTheme.create_recessed_card(14.0, 10.0))

	var wax_seal: TextureRect = UnveilTheme.create_pixel_icon("wax_seal", 32.0)
	wax_seal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rank_vbox.add_child(wax_seal)
	rank_vbox.move_child(wax_seal, 0)

	rank_caption_label.text = "RANK FINAL"
	UnveilTheme.apply_body_font(rank_caption_label, 11, UnveilTheme.PARCHMENT_MUTED)

	rank_letter_label.text = rank_str
	UnveilTheme.apply_title_font(rank_letter_label, 48, rank_color)
	UnveilTheme.apply_text_shadow(rank_letter_label, 0.94, 3)

	rank_title_label.text = String(rank_info["title"])
	UnveilTheme.apply_body_font(rank_title_label, 11, rank_color)

	score_label.text = "Pontuação: %d" % score_val
	UnveilTheme.apply_body_font(score_label, 12, UnveilTheme.PARCHMENT_MUTED)

	# Replace generic HSeparators with filigree ornaments
	divider_top.visible = false
	var fil_top: TextureRect = UnveilTheme.create_divider(520.0, 12.0)
	panel_vbox.add_child(fil_top)
	panel_vbox.move_child(fil_top, divider_top.get_index())

	divider_bottom.visible = false
	var fil_bot: TextureRect = UnveilTheme.create_divider(520.0, 12.0)
	panel_vbox.add_child(fil_bot)
	panel_vbox.move_child(fil_bot, divider_bottom.get_index())

	# 2-Column RPG Chronicle Stats Table
	results_card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	results_card.add_theme_stylebox_override("panel", UnveilTheme.create_recessed_card(18.0, 14.0))
	card_header_label.text = "REGISTRO DA JORNADA"
	UnveilTheme.apply_body_font(card_header_label, 13, UnveilTheme.GK_GOLD_HOVER)
	UnveilTheme.apply_text_shadow(card_header_label, 0.82, 1)

	_populate_stats_grid()

	var total_upgrades: int = GameState.blade_level + GameState.lantern_level + GameState.vigor_level
	var max_total_upgrades: int = GameState.MAX_UPGRADE_LEVEL * 3
	upgrades_label.text = "Consagrações: %d/%d   (Lâmina %d  ·  Lanterna %d  ·  Vigor %d)" % [
		total_upgrades,
		max_total_upgrades,
		GameState.blade_level,
		GameState.lantern_level,
		GameState.vigor_level,
	]
	UnveilTheme.apply_body_font(upgrades_label, 13, UnveilTheme.BRASS_HI)
	UnveilTheme.apply_text_shadow(upgrades_label, 0.78, 1)

	replay_button.custom_minimum_size = Vector2(220.0, 42.0)
	menu_button.custom_minimum_size = Vector2(220.0, 42.0)
	replay_button.add_theme_font_size_override("font_size", 16)
	menu_button.add_theme_font_size_override("font_size", 16)
	UnveilTheme.apply_iron_button(replay_button, true)
	UnveilTheme.apply_iron_button(menu_button, false)


func _populate_stats_grid() -> void:
	for child: Node in stats_grid.get_children():
		child.queue_free()

	stats_grid.columns = 2
	stats_grid.add_theme_constant_override("h_separation", 22)
	stats_grid.add_theme_constant_override("v_separation", 8)

	var rows: Array[Array] = [
		["Tempo", UnveilTheme.format_time_mmss(GameState.run_time_seconds), UnveilTheme.GK_IVORY],
		["Fragmentos", str(GameState.coins), UnveilTheme.GK_GOLD_HOVER],
		["Lore", "%d / %d" % [GameState.get_discovered_lore_count(), GameState.TOTAL_LORE_ENTRIES], UnveilTheme.VEIL_SILVER],
		["Abates", str(GameState.enemies_defeated), UnveilTheme.GK_IVORY],
		["Combo Máximo", "x%d" % GameState.max_combo, UnveilTheme.TALLOW],
		["Mortes", str(GameState.deaths_count), UnveilTheme.GK_IVORY],
	]

	for entry: Array in rows:
		var row_panel := PanelContainer.new()
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row_sb := StyleBoxFlat.new()
		row_sb.bg_color = Color(0.08, 0.075, 0.10, 0.55)
		row_sb.border_color = Color(0.56, 0.45, 0.26, 0.35)
		row_sb.border_width_bottom = 1
		row_sb.content_margin_left = 10.0
		row_sb.content_margin_right = 10.0
		row_sb.content_margin_top = 5.0
		row_sb.content_margin_bottom = 5.0
		row_panel.add_theme_stylebox_override("panel", row_sb)

		var cell := HBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 8)
		row_panel.add_child(cell)

		var k_lbl := Label.new()
		k_lbl.text = String(entry[0])
		k_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UnveilTheme.apply_body_font(k_lbl, 14, UnveilTheme.PARCHMENT_MUTED)
		cell.add_child(k_lbl)

		var v_lbl := Label.new()
		v_lbl.text = String(entry[1])
		v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		UnveilTheme.apply_body_font(v_lbl, 15, entry[2] as Color)
		UnveilTheme.apply_text_shadow(v_lbl, 0.88, 1)
		cell.add_child(v_lbl)

		stats_grid.add_child(row_panel)


func _get_rank_style(rank: String) -> Dictionary:
	match rank:
		"S":
			return {"color": UnveilTheme.GK_GOLD_HOVER, "title": "LENDA DO VÉU"}
		"A":
			return {"color": UnveilTheme.GK_IVORY, "title": "PORTADOR DA CHAMA"}
		"B":
			return {"color": UnveilTheme.BRASS_HI, "title": "CAÇADOR DA NOITE"}
		_:
			return {"color": UnveilTheme.PARCHMENT_MUTED, "title": "SOBREVIVENTE"}


func _wire_signals_and_focus() -> void:
	replay_button.pressed.connect(_on_replay_pressed)
	menu_button.pressed.connect(_on_menu_pressed)
	celebration_dust.draw.connect(_on_draw_sparks)

	replay_button.focus_neighbor_right = replay_button.get_path_to(menu_button)
	replay_button.focus_neighbor_left = replay_button.get_path_to(menu_button)
	menu_button.focus_neighbor_left = menu_button.get_path_to(replay_button)
	menu_button.focus_neighbor_right = menu_button.get_path_to(replay_button)


func _play_fanfare() -> void:
	AudioManager.play_sfx("upgrade", 1.0, 0.0)
	AudioManager.play_sfx("lore", -2.5, 0.0)


func _animate_ceremony() -> void:
	if is_instance_valid(_ceremonial_banner):
		UnveilTheme.animate_panel_in(_ceremonial_banner, 0.42)
	UnveilTheme.animate_panel_in(main_panel, 0.36)
	replay_button.grab_focus()

	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_interval(0.28)
	tw.tween_callback(func() -> void:
		if is_instance_valid(rank_panel):
			UnveilTheme.animate_pop(rank_panel, 1.12, 0.34)
	)


func _init_sparks() -> void:
	_sparks.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for _i: int in range(EMBER_COUNT):
		var roll: float = rng.randf()
		var col: Color = UnveilTheme.GK_GOLD_HOVER if roll < 0.65 else UnveilTheme.TALLOW
		if roll >= 0.85:
			col = UnveilTheme.GK_IVORY
		_sparks.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"vy": rng.randf_range(0.014, 0.038),
			"sway": rng.randf_range(8.0, 24.0),
			"phase": rng.randf_range(0.0, TAU),
			"size": rng.randf_range(1.6, 3.2),
			"alpha": rng.randf_range(0.18, 0.50),
			"color": col,
		})


func _on_draw_sparks() -> void:
	var sz: Vector2 = celebration_dust.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	var dim_factor: float = 0.48 if GameState.reduced_flashes else 1.0
	for s: Dictionary in _sparks:
		var pos := Vector2(
			float(s["x"]) * sz.x + sin(_spark_time * 1.0 + float(s["phase"])) * float(s["sway"]),
			float(s["y"]) * sz.y
		)
		var col: Color = s["color"] as Color
		col.a = float(s["alpha"]) * (0.68 + 0.32 * sin(_spark_time * 2.0 + float(s["phase"]))) * dim_factor
		var r: float = float(s["size"])
		celebration_dust.draw_rect(Rect2(pos - Vector2(r, r), Vector2(r * 2.0, r * 2.0)), Color(col.r, col.g, col.b, col.a * 0.22))
		celebration_dust.draw_rect(Rect2(pos - Vector2(r * 0.5, r * 0.5), Vector2(r, r)), col)


func _on_replay_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	queue_free()
	GameState.start_new_game()


func _on_menu_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	queue_free()
	GameState.return_to_menu()
