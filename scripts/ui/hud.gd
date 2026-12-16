extends CanvasLayer

const COIN_ICON_TEX: Texture2D = preload("res://assets/sprites/environment/coin-lua.png")

const COL_OBSIDIAN: Color = Color(0.035, 0.031, 0.055, 0.88)
const COL_GOLD: Color = Color(0.651, 0.541, 0.357, 1.0)
const COL_GOLD_BRIGHT: Color = Color(0.831, 0.706, 0.459, 1.0)
const COL_BONE: Color = Color(0.910, 0.875, 0.808, 1.0)
const COL_CRIMSON: Color = Color(0.549, 0.114, 0.141, 1.0)
const COL_SILVER: Color = Color(0.773, 0.847, 0.910, 1.0)

var _serif_font: SystemFont = null
var _hud_layer: CanvasLayer = null

var _coin_crest: Control = null
var _coin_label: Label = null
var _last_coins: int = 0
var _coin_initialized: bool = false
var _coin_tween: Tween = null

var _boss_root: Control = null
var _boss_trail_bar: ProgressBar = null
var _boss_hp_bar: ProgressBar = null
var _boss_armor_bar: ProgressBar = null
var _boss_frame: Control = null
var _boss_ref: Node = null
var _trail_tween: Tween = null
var _armor_tween: Tween = null
var _last_armor: float = -1.0


func _ready() -> void:
	_serif_font = SystemFont.new()
	_serif_font.font_names = PackedStringArray(["Cinzel", "Cormorant Garamond", "Palatino Linotype", "Georgia", "Times New Roman"])
	_serif_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED

	# CanvasLayer próprio sem offset: LifebarCanvasLayer recebe offset=(50, 30) nas fases.
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "HudOverlayLayer"
	_hud_layer.layer = 12
	add_child(_hud_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(root)

	_build_coin_hud(root)
	_build_boss_hud(root)

	GameState.coins_changed.connect(_on_coins_changed)
	GameState.boss_battle_started.connect(_on_boss_battle_started)
	GameState.boss_battle_ended.connect(_on_boss_battle_ended)

	_on_coins_changed(GameState.coins)
	_coin_initialized = true


func _exit_tree() -> void:
	if GameState.coins_changed.is_connected(_on_coins_changed):
		GameState.coins_changed.disconnect(_on_coins_changed)
	if GameState.boss_battle_started.is_connected(_on_boss_battle_started):
		GameState.boss_battle_started.disconnect(_on_boss_battle_started)
	if GameState.boss_battle_ended.is_connected(_on_boss_battle_ended):
		GameState.boss_battle_ended.disconnect(_on_boss_battle_ended)
	_disconnect_boss()


func _build_coin_hud(parent_root: Control) -> void:
	_coin_crest = Control.new()
	_coin_crest.name = "CoinCrest"
	_coin_crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coin_crest.anchor_left = 1.0
	_coin_crest.anchor_right = 1.0
	_coin_crest.anchor_top = 0.0
	_coin_crest.anchor_bottom = 0.0
	_coin_crest.offset_left = -158.0
	_coin_crest.offset_right = -24.0
	_coin_crest.offset_top = 20.0
	_coin_crest.offset_bottom = 58.0
	_coin_crest.pivot_offset = Vector2(67.0, 19.0)
	_coin_crest.draw.connect(_draw_coin_crest)
	parent_root.add_child(_coin_crest)

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 16.0
	row.offset_right = -14.0
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coin_crest.add_child(row)

	var icon := TextureRect.new()
	icon.texture = COIN_ICON_TEX
	icon.custom_minimum_size = Vector2(22, 22)
	icon.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)

	_coin_label = Label.new()
	_coin_label.text = "0"
	_coin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_coin_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coin_label.add_theme_font_override("font", _serif_font)
	_coin_label.add_theme_font_size_override("font_size", 21)
	_coin_label.add_theme_color_override("font_color", COL_GOLD_BRIGHT)
	_coin_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.015, 0.04, 0.9))
	_coin_label.add_theme_constant_override("shadow_offset_y", 2)
	row.add_child(_coin_label)


func _build_boss_hud(parent_root: Control) -> void:
	_boss_root = Control.new()
	_boss_root.name = "BossHudRoot"
	_boss_root.visible = false
	_boss_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_root.anchor_left = 0.5
	_boss_root.anchor_right = 0.5
	_boss_root.anchor_top = 1.0
	_boss_root.anchor_bottom = 1.0
	_boss_root.offset_left = -320.0
	_boss_root.offset_right = 320.0
	_boss_root.offset_top = -106.0
	_boss_root.offset_bottom = -24.0
	parent_root.add_child(_boss_root)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 8)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_root.add_child(vbox)

	var title := Label.new()
	title.text = "M A L A K O R ,   G U A R D I Ã O   D O   V É U"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", _serif_font)
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", COL_BONE)
	title.add_theme_color_override("font_shadow_color", Color(0.02, 0.015, 0.04, 0.95))
	title.add_theme_constant_override("shadow_offset_y", 2)
	vbox.add_child(title)

	var bar_stack := Control.new()
	bar_stack.custom_minimum_size = Vector2(640, 26)
	bar_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar_stack)

	# HP background + delayed pale-gold drain trail + deep crimson HP fill
	_boss_trail_bar = _create_sharp_bar(Color(0.055, 0.025, 0.04, 0.92), Color(0.84, 0.72, 0.45, 0.88))
	_boss_trail_bar.position = Vector2(0.0, 2.0)
	_boss_trail_bar.size = Vector2(640.0, 14.0)
	bar_stack.add_child(_boss_trail_bar)

	_boss_hp_bar = _create_sharp_bar(Color(0.0, 0.0, 0.0, 0.0), COL_CRIMSON)
	_boss_hp_bar.position = Vector2(0.0, 2.0)
	_boss_hp_bar.size = Vector2(640.0, 14.0)
	bar_stack.add_child(_boss_hp_bar)

	# Slim crystalline moonlight-silver Veil-Armor bar directly below HP
	_boss_armor_bar = _create_sharp_bar(Color(0.04, 0.05, 0.09, 0.90), COL_SILVER)
	_boss_armor_bar.position = Vector2(0.0, 20.0)
	_boss_armor_bar.size = Vector2(640.0, 5.0)
	bar_stack.add_child(_boss_armor_bar)

	# Forged-iron double hairline + diamond finials drawn cleanly over bar edges
	_boss_frame = Control.new()
	_boss_frame.position = Vector2(0.0, 0.0)
	_boss_frame.size = Vector2(640.0, 27.0)
	_boss_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_frame.draw.connect(_draw_boss_frame)
	bar_stack.add_child(_boss_frame)


func _create_sharp_bar(bg_col: Color, fill_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.step = 0.001
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_col
	bar.add_theme_stylebox_override("background", bg)

	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _draw_coin_crest() -> void:
	if not is_instance_valid(_coin_crest):
		return
	var sz: Vector2 = _coin_crest.size
	var bevel: float = 10.0
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(bevel, 0.0),
		Vector2(sz.x, 0.0),
		Vector2(sz.x, sz.y),
		Vector2(bevel, sz.y),
		Vector2(0.0, sz.y * 0.5),
	])
	_coin_crest.draw_colored_polygon(pts, COL_OBSIDIAN)

	var border_pts: PackedVector2Array = PackedVector2Array([
		Vector2(bevel, 0.0),
		Vector2(sz.x, 0.0),
		Vector2(sz.x, sz.y),
		Vector2(bevel, sz.y),
		Vector2(0.0, sz.y * 0.5),
		Vector2(bevel, 0.0),
	])
	_coin_crest.draw_polyline(border_pts, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.78), 1.2, true)
	_draw_diamond(_coin_crest, Vector2(0.0, sz.y * 0.5), 3.6, COL_GOLD_BRIGHT)


func _draw_boss_frame() -> void:
	if not is_instance_valid(_boss_frame):
		return
	var w: float = _boss_frame.size.x
	var hp_rect := Rect2(0.0, 2.0, w, 14.0)
	var armor_rect := Rect2(0.0, 20.0, w, 5.0)

	# Outer tarnished-gold hairline around HP bar
	_boss_frame.draw_rect(hp_rect, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.85), false, 1.2)
	# Subtle forged-iron inner highlight line
	_boss_frame.draw_line(Vector2(1.0, 3.0), Vector2(w - 1.0, 3.0), Color(COL_BONE.r, COL_BONE.g, COL_BONE.b, 0.16), 1.0)
	# Quarter-notch ticks
	for i: int in range(1, 4):
		var tx: float = w * (float(i) * 0.25)
		_boss_frame.draw_line(Vector2(tx, 2.0), Vector2(tx, 6.0), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.55), 1.0)
		_boss_frame.draw_line(Vector2(tx, 12.0), Vector2(tx, 16.0), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.55), 1.0)

	# Slim moonlight-silver frame around Veil-Armor bar
	_boss_frame.draw_rect(armor_rect, Color(COL_SILVER.r, COL_SILVER.g, COL_SILVER.b, 0.45), false, 1.0)

	# Diamond finials at both ends of the bar
	_draw_diamond(_boss_frame, Vector2(-2.0, 9.0), 6.0, COL_GOLD_BRIGHT)
	_draw_diamond(_boss_frame, Vector2(-2.0, 9.0), 2.8, COL_BONE)
	_draw_diamond(_boss_frame, Vector2(w + 2.0, 9.0), 6.0, COL_GOLD_BRIGHT)
	_draw_diamond(_boss_frame, Vector2(w + 2.0, 9.0), 2.8, COL_BONE)


func _draw_diamond(canvas: CanvasItem, center: Vector2, radius: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
	])
	canvas.draw_colored_polygon(pts, col)


func _on_coins_changed(total: int) -> void:
	if not is_instance_valid(_coin_label):
		return
	_coin_label.text = str(total)
	if _coin_initialized and total > _last_coins and is_instance_valid(_coin_crest):
		if _coin_tween and _coin_tween.is_valid():
			_coin_tween.kill()
		_coin_crest.scale = Vector2(1.12, 1.12)
		_coin_crest.modulate = Color(1.25, 1.18, 0.95, 1.0)
		_coin_tween = create_tween()
		_coin_tween.set_parallel(true)
		_coin_tween.tween_property(_coin_crest, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_coin_tween.tween_property(_coin_crest, "modulate", Color.WHITE, 0.28)
	_last_coins = total


func _on_boss_battle_started(boss: Node) -> void:
	_disconnect_boss()
	_boss_ref = boss
	if not is_instance_valid(_boss_ref):
		return

	if _boss_ref.has_signal("health_changed"):
		_boss_ref.health_changed.connect(_on_boss_health_changed)
	if _boss_ref.has_signal("armor_changed"):
		_boss_ref.armor_changed.connect(_on_boss_armor_changed)

	var max_hp: int = int(_boss_ref.get("max_health"))
	var cur_hp: int = int(_boss_ref.get("current_health"))
	_boss_trail_bar.max_value = maxf(1.0, float(max_hp))
	_boss_trail_bar.value = clampf(float(cur_hp), 0.0, float(max_hp))
	_on_boss_health_changed(cur_hp, max_hp)

	_last_armor = -1.0
	if _boss_ref.has_method("get_armor_value") and _boss_ref.has_method("get_armor_max"):
		_on_boss_armor_changed(float(_boss_ref.get_armor_value()), float(_boss_ref.get_armor_max()))

	_boss_root.visible = true
	_boss_root.modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(_boss_root, "modulate:a", 1.0, 0.45)


func _on_boss_battle_ended(_victory: bool) -> void:
	_disconnect_boss()
	if is_instance_valid(_boss_root) and _boss_root.visible:
		var tween: Tween = create_tween()
		tween.tween_property(_boss_root, "modulate:a", 0.0, 0.35)
		tween.tween_callback(func() -> void:
			if is_instance_valid(_boss_root):
				_boss_root.visible = false
		)


func _disconnect_boss() -> void:
	if is_instance_valid(_boss_ref):
		if _boss_ref.has_signal("health_changed") and _boss_ref.health_changed.is_connected(_on_boss_health_changed):
			_boss_ref.health_changed.disconnect(_on_boss_health_changed)
		if _boss_ref.has_signal("armor_changed") and _boss_ref.armor_changed.is_connected(_on_boss_armor_changed):
			_boss_ref.armor_changed.disconnect(_on_boss_armor_changed)
	_boss_ref = null


func _on_boss_health_changed(current: int, max_val: int) -> void:
	var max_f: float = maxf(1.0, float(max_val))
	var target_f: float = clampf(float(current), 0.0, max_f)
	if is_instance_valid(_boss_hp_bar):
		_boss_hp_bar.max_value = max_f
		_boss_hp_bar.value = target_f

	if is_instance_valid(_boss_trail_bar):
		_boss_trail_bar.max_value = max_f
		if _trail_tween and _trail_tween.is_valid():
			_trail_tween.kill()
		if target_f < _boss_trail_bar.value:
			_trail_tween = create_tween()
			_trail_tween.tween_interval(0.18)
			_trail_tween.tween_property(_boss_trail_bar, "value", target_f, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			_boss_trail_bar.value = target_f


func _on_boss_armor_changed(current: float, max_val: float) -> void:
	if not is_instance_valid(_boss_armor_bar):
		return
	var max_f: float = maxf(0.1, max_val)
	var cur_f: float = clampf(current, 0.0, max_f)
	_boss_armor_bar.max_value = max_f
	_boss_armor_bar.value = cur_f

	# Flash & dim cleanly when Veil-Armor breaks, brighten back when restored
	if cur_f <= 0.01 and (_last_armor < 0.0 or _last_armor > 0.01):
		if _armor_tween and _armor_tween.is_valid():
			_armor_tween.kill()
		_boss_armor_bar.modulate = Color(1.6, 1.7, 1.9, 1.0)
		_armor_tween = create_tween()
		_armor_tween.tween_property(_boss_armor_bar, "modulate", Color(0.55, 0.60, 0.70, 0.45), 0.35)
	elif cur_f > 0.01 and _last_armor <= 0.01:
		if _armor_tween and _armor_tween.is_valid():
			_armor_tween.kill()
		_armor_tween = create_tween()
		_armor_tween.tween_property(_boss_armor_bar, "modulate", Color.WHITE, 0.25)
	_last_armor = cur_f
