extends CanvasLayer

const COIN_ICON_TEX: Texture2D = preload("res://assets/sprites/environment/coin-lua.png")

var _coin_label: Label = null
var _boss_layer: CanvasLayer = null
var _boss_panel: PanelContainer = null
var _boss_hp_bar: ProgressBar = null
var _boss_armor_bar: ProgressBar = null
var _boss_ref: Node = null


func _ready() -> void:
	_build_coin_hud()
	_build_boss_hud()

	GameState.coins_changed.connect(_on_coins_changed)
	GameState.boss_battle_started.connect(_on_boss_battle_started)
	GameState.boss_battle_ended.connect(_on_boss_battle_ended)
	_on_coins_changed(GameState.coins)


func _exit_tree() -> void:
	if GameState.coins_changed.is_connected(_on_coins_changed):
		GameState.coins_changed.disconnect(_on_coins_changed)
	if GameState.boss_battle_started.is_connected(_on_boss_battle_started):
		GameState.boss_battle_started.disconnect(_on_boss_battle_started)
	if GameState.boss_battle_ended.is_connected(_on_boss_battle_ended):
		GameState.boss_battle_ended.disconnect(_on_boss_battle_ended)


func _build_coin_hud() -> void:
	var panel := PanelContainer.new()
	panel.name = "CoinHudPanel"
	panel.position = Vector2(18, 108)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.11, 0.72)
	style.border_color = Color(0.65, 0.72, 0.9, 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 14
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)

	var icon := TextureRect.new()
	icon.texture = COIN_ICON_TEX
	icon.custom_minimum_size = Vector2(24, 24)
	icon.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)

	_coin_label = Label.new()
	_coin_label.text = "0"
	_coin_label.add_theme_font_size_override("font_size", 20)
	_coin_label.add_theme_color_override("font_color", Color(0.96, 0.92, 0.75, 1.0))
	row.add_child(_coin_label)

	add_child(panel)


func _build_boss_hud() -> void:
	# CanvasLayer próprio sem offset para centralizar perfeitamente na parte inferior da tela.
	_boss_layer = CanvasLayer.new()
	_boss_layer.name = "BossHudLayer"
	_boss_layer.layer = 12
	add_child(_boss_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_layer.add_child(root)

	_boss_panel = PanelContainer.new()
	_boss_panel.visible = false
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.anchor_top = 1.0
	_boss_panel.anchor_bottom = 1.0
	_boss_panel.offset_left = -300.0
	_boss_panel.offset_right = 300.0
	_boss_panel.offset_top = -112.0
	_boss_panel.offset_bottom = -28.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.1, 0.84)
	style.border_color = Color(0.68, 0.55, 0.85, 0.65)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	_boss_panel.add_theme_stylebox_override("panel", style)
	root.add_child(_boss_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	_boss_panel.add_child(vbox)

	var title := Label.new()
	title.text = "GUARDIÃO DO VÉU"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.92, 0.88, 1.0, 1.0))
	vbox.add_child(title)

	_boss_hp_bar = _create_styled_bar(16.0, Color(0.78, 0.16, 0.24, 1.0), Color(0.16, 0.06, 0.09, 0.95))
	vbox.add_child(_boss_hp_bar)

	_boss_armor_bar = _create_styled_bar(8.0, Color(0.42, 0.88, 1.0, 1.0), Color(0.07, 0.12, 0.18, 0.95))
	vbox.add_child(_boss_armor_bar)


func _create_styled_bar(min_h: float, fill_col: Color, bg_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, min_h)

	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_col
	bg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _on_coins_changed(total: int) -> void:
	if is_instance_valid(_coin_label):
		_coin_label.text = str(total)


func _on_boss_battle_started(boss: Node) -> void:
	_disconnect_boss()
	_boss_ref = boss
	if not is_instance_valid(_boss_ref):
		return

	if _boss_ref.has_signal("health_changed"):
		_boss_ref.health_changed.connect(_on_boss_health_changed)
	if _boss_ref.has_signal("armor_changed"):
		_boss_ref.armor_changed.connect(_on_boss_armor_changed)

	var max_hp := int(_boss_ref.get("max_health"))
	var cur_hp := int(_boss_ref.get("current_health"))
	_on_boss_health_changed(cur_hp, max_hp)

	if _boss_ref.has_method("get_armor_value") and _boss_ref.has_method("get_armor_max"):
		_on_boss_armor_changed(float(_boss_ref.get_armor_value()), float(_boss_ref.get_armor_max()))

	_boss_panel.visible = true
	_boss_panel.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_boss_panel, "modulate:a", 1.0, 0.4)


func _on_boss_battle_ended(_victory: bool) -> void:
	_disconnect_boss()
	if is_instance_valid(_boss_panel) and _boss_panel.visible:
		var tween := create_tween()
		tween.tween_property(_boss_panel, "modulate:a", 0.0, 0.35)
		tween.tween_callback(func() -> void:
			if is_instance_valid(_boss_panel):
				_boss_panel.visible = false
		)


func _disconnect_boss() -> void:
	if is_instance_valid(_boss_ref):
		if _boss_ref.has_signal("health_changed") and _boss_ref.health_changed.is_connected(_on_boss_health_changed):
			_boss_ref.health_changed.disconnect(_on_boss_health_changed)
		if _boss_ref.has_signal("armor_changed") and _boss_ref.armor_changed.is_connected(_on_boss_armor_changed):
			_boss_ref.armor_changed.disconnect(_on_boss_armor_changed)
	_boss_ref = null


func _on_boss_health_changed(current: int, max_val: int) -> void:
	if is_instance_valid(_boss_hp_bar):
		_boss_hp_bar.max_value = maxf(1.0, float(max_val))
		_boss_hp_bar.value = clampf(float(current), 0.0, float(max_val))


func _on_boss_armor_changed(current: float, max_val: float) -> void:
	if is_instance_valid(_boss_armor_bar):
		_boss_armor_bar.max_value = maxf(0.1, max_val)
		_boss_armor_bar.value = clampf(current, 0.0, max_val)
