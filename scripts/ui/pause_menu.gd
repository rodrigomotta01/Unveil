extends CanvasLayer

const COL_GOLD: Color = Color(0.651, 0.541, 0.357, 1.0)
const COL_GOLD_BRIGHT: Color = Color(0.831, 0.706, 0.459, 1.0)
const COL_BONE: Color = Color(0.910, 0.875, 0.808, 1.0)

@onready var root_control: Control = $Root
@onready var frame_ornament: Control = $Root/CenterContainer/Panel/FrameOrnament
@onready var title_divider: Control = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/TitleDivider
@onready var audio_divider: Control = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioDivider
@onready var resume_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ResumeButton
@onready var checkpoint_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/CheckpointButton
@onready var menu_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/MenuButton
@onready var music_slider: HSlider = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/MusicRow/MusicSlider
@onready var sfx_slider: HSlider = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/SfxRow/SfxSlider

var _is_open: bool = false
var _btn_glow: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	root_control.visible = false

	music_slider.value = AudioManager.music_volume
	sfx_slider.value = AudioManager.sfx_volume

	resume_button.pressed.connect(_on_resume_pressed)
	checkpoint_button.pressed.connect(_on_checkpoint_pressed)
	menu_button.pressed.connect(_on_menu_pressed)
	music_slider.value_changed.connect(func(v: float) -> void: GameState.set_music_volume(v))
	sfx_slider.value_changed.connect(func(v: float) -> void: GameState.set_sfx_volume(v))

	frame_ornament.draw.connect(_draw_frame_ornament)
	title_divider.draw.connect(_draw_ornamental_divider.bind(title_divider, true))
	audio_divider.draw.connect(_draw_ornamental_divider.bind(audio_divider, false))

	_setup_menu_button(resume_button)
	_setup_menu_button(checkpoint_button)
	_setup_menu_button(menu_button)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("Pause"):
		# Não abre pausa sobre a tela de vitória
		if get_tree().root.get_node_or_null("VictoryScreen") != null:
			return
		toggle_pause()
		get_viewport().set_input_as_handled()


func toggle_pause() -> void:
	_is_open = not _is_open
	root_control.visible = _is_open
	get_tree().paused = _is_open
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	if _is_open:
		music_slider.value = AudioManager.music_volume
		sfx_slider.value = AudioManager.sfx_volume
		root_control.modulate.a = 0.0
		var tw: Tween = create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(root_control, "modulate:a", 1.0, 0.16)
		resume_button.grab_focus()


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
	frame_ornament.draw_rect(Rect2(6.0, 6.0, sz.x - 12.0, sz.y - 12.0), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.35), false, 1.0)
	var b: float = 14.0
	frame_ornament.draw_line(Vector2(0.0, b), Vector2.ZERO, COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2.ZERO, Vector2(b, 0.0), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(sz.x - b, 0.0), Vector2(sz.x, 0.0), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(sz.x, 0.0), Vector2(sz.x, b), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(0.0, sz.y - b), Vector2(0.0, sz.y), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(0.0, sz.y), Vector2(b, sz.y), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(sz.x - b, sz.y), Vector2(sz.x, sz.y), COL_GOLD_BRIGHT, 2.0)
	frame_ornament.draw_line(Vector2(sz.x, sz.y), Vector2(sz.x, sz.y - b), COL_GOLD_BRIGHT, 2.0)


func _draw_ornamental_divider(ctrl: Control, heavy: bool) -> void:
	var sz: Vector2 = ctrl.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.5
	var half_w: float = sz.x * (0.44 if heavy else 0.38)
	var col: Color = Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.85 if heavy else 0.5)
	ctrl.draw_line(Vector2(cx - half_w, cy), Vector2(cx - 12.0, cy), col, 1.2 if heavy else 1.0)
	ctrl.draw_line(Vector2(cx + 12.0, cy), Vector2(cx + half_w, cy), col, 1.2 if heavy else 1.0)
	if heavy:
		_draw_diamond(ctrl, Vector2(cx - half_w, cy), 3.0, col)
		_draw_diamond(ctrl, Vector2(cx + half_w, cy), 3.0, col)
		_draw_diamond(ctrl, Vector2(cx, cy), 6.0, COL_GOLD_BRIGHT)
		_draw_diamond(ctrl, Vector2(cx, cy), 3.2, COL_BONE)
	else:
		_draw_diamond(ctrl, Vector2(cx, cy), 3.5, col)


func _draw_menu_button_ornament(btn: Button) -> void:
	var g: float = float(_btn_glow.get(btn, 0.0))
	if g <= 0.01:
		return
	var sz: Vector2 = btn.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.5
	var text_half: float = clampf(float(btn.text.length()) * 6.5 + 22.0, 68.0, sz.x * 0.40)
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


func _on_resume_pressed() -> void:
	if _is_open:
		toggle_pause()


func _on_checkpoint_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	_is_open = false
	root_control.visible = false
	get_tree().paused = false
	var game: Node = get_tree().get_first_node_in_group("game")
	if is_instance_valid(game) and game.has_method("respawn_from_checkpoint"):
		game.respawn_from_checkpoint()


func _on_menu_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	_is_open = false
	root_control.visible = false
	GameState.return_to_menu()
