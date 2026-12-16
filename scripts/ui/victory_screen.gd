extends CanvasLayer

const COL_GOLD: Color = Color(0.651, 0.541, 0.357, 1.0)
const COL_GOLD_BRIGHT: Color = Color(0.831, 0.706, 0.459, 1.0)
const COL_BONE: Color = Color(0.910, 0.875, 0.808, 1.0)
const COL_SILVER: Color = Color(0.773, 0.847, 0.910, 1.0)
const COL_OBSIDIAN: Color = Color(0.035, 0.031, 0.055, 1.0)

@onready var root_control: Control = $Root
@onready var frame_ornament: Control = $Root/CenterContainer/Panel/FrameOrnament
@onready var crest_ornament: Control = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/CrestOrnament
@onready var title_divider: Control = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/TitleDivider
@onready var coins_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/CoinsLabel
@onready var replay_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ReplayButton
@onready var menu_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/MenuButton

var _btn_glow: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 60
	get_tree().paused = true

	coins_label.text = "Moedas Lunares Coletadas: %d" % GameState.coins
	replay_button.pressed.connect(_on_replay_pressed)
	menu_button.pressed.connect(_on_menu_pressed)

	frame_ornament.draw.connect(_draw_frame_ornament)
	crest_ornament.draw.connect(_draw_crest_ornament)
	title_divider.draw.connect(_draw_title_divider)

	_setup_menu_button(replay_button)
	_setup_menu_button(menu_button)
	replay_button.grab_focus()

	root_control.modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(root_control, "modulate:a", 1.0, 0.6)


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
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_method(func(val: float) -> void:
		_btn_glow[btn] = val
		if is_instance_valid(btn):
			btn.queue_redraw()
	, float(_btn_glow.get(btn, 0.0)), target, 0.14)


func _draw_frame_ornament() -> void:
	var sz: Vector2 = frame_ornament.size
	if sz.x <= 12.0 or sz.y <= 12.0:
		return
	frame_ornament.draw_rect(Rect2(6.0, 6.0, sz.x - 12.0, sz.y - 12.0), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.4), false, 1.0)
	var b: float = 16.0
	frame_ornament.draw_line(Vector2(0.0, b), Vector2.ZERO, COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2.ZERO, Vector2(b, 0.0), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(sz.x - b, 0.0), Vector2(sz.x, 0.0), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(sz.x, 0.0), Vector2(sz.x, b), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(0.0, sz.y - b), Vector2(0.0, sz.y), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(0.0, sz.y), Vector2(b, sz.y), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(sz.x - b, sz.y), Vector2(sz.x, sz.y), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(sz.x, sz.y), Vector2(sz.x, sz.y - b), COL_GOLD_BRIGHT, 2.0)


func _draw_crest_ornament() -> void:
	var sz: Vector2 = crest_ornament.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.55
	crest_ornament.draw_arc(Vector2(cx, cy), 12.0, 0.0, TAU, 32, Color(COL_GOLD_BRIGHT.r, COL_GOLD_BRIGHT.g, COL_GOLD_BRIGHT.b, 0.85), 1.4, true)
	crest_ornament.draw_line(Vector2(cx, cy - 18.0), Vector2(cx, cy + 18.0), COL_BONE, 1.3, true)
	crest_ornament.draw_line(Vector2(cx - 22.0, cy), Vector2(cx + 22.0, cy), COL_GOLD_BRIGHT, 1.2, true)
	_draw_diamond(crest_ornament, Vector2(cx, cy), 5.0, COL_GOLD_BRIGHT)
	_draw_diamond(crest_ornament, Vector2(cx, cy - 18.0), 2.8, COL_SILVER)


func _draw_title_divider() -> void:
	var sz: Vector2 = title_divider.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.5
	var half_w: float = sz.x * 0.45
	title_divider.draw_line(Vector2(cx - half_w, cy), Vector2(cx - 14.0, cy), COL_GOLD_BRIGHT, 1.3)
	title_divider.draw_line(Vector2(cx + 14.0, cy), Vector2(cx + half_w, cy), COL_GOLD_BRIGHT, 1.3)
	_draw_diamond(title_divider, Vector2(cx - half_w, cy), 3.2, COL_GOLD)
	_draw_diamond(title_divider, Vector2(cx + half_w, cy), 3.2, COL_GOLD)
	_draw_diamond(title_divider, Vector2(cx, cy), 6.5, COL_GOLD_BRIGHT)
	_draw_diamond(title_divider, Vector2(cx, cy), 3.2, COL_BONE)


func _draw_menu_button_ornament(btn: Button) -> void:
	var g: float = float(_btn_glow.get(btn, 0.0))
	if g <= 0.01:
		return
	var sz: Vector2 = btn.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.5
	var text_half: float = clampf(float(btn.text.length()) * 6.5 + 22.0, 72.0, sz.x * 0.40)
	var span: float = text_half + 16.0 * g
	var col: Color = Color(COL_GOLD_BRIGHT.r, COL_GOLD_BRIGHT.g, COL_GOLD_BRIGHT.b, 0.92 * g)
	var line_col: Color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.5 * g)

	_draw_diamond(btn, Vector2(cx - span, cy), 3.8 * g + 0.8, col)
	_draw_diamond(btn, Vector2(cx + span, cy), 3.8 * g + 0.8, col)
	btn.draw_line(Vector2(cx - span - 16.0 * g, cy), Vector2(cx - span - 5.0, cy), line_col, 1.0)
	btn.draw_line(Vector2(cx + span + 5.0, cy), Vector2(cx + span + 16.0 * g, cy), line_col, 1.0)
	var under_w: float = (text_half - 10.0) * g
	btn.draw_line(Vector2(cx - under_w, sz.y - 4.0), Vector2(cx + under_w, sz.y - 4.0), line_col, 1.0)


func _draw_diamond(canvas: CanvasItem, center: Vector2, radius: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
	])
	canvas.draw_colored_polygon(pts, col)


func _on_replay_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	queue_free()
	GameState.start_new_game()


func _on_menu_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	queue_free()
	GameState.return_to_menu()
