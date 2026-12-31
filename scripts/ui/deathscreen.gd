extends CanvasLayer

## Dark Souls 3-inspired ceremonial Death Screen running safely while paused.
## Renders a centered horizontal crimson banner ("V O C Ê   T O M B O U") with
## filigree ornament, a frameless italic tip at the bottom, and clean skip unlock
## after 0.55s before emitting the finished signal.

signal finished

const DEATH_VIDEO: VideoStream = preload("res://assets/sprites/ui/death.ogv")
const SKIP_UNLOCK_DELAY: float = 0.55

const TACTICAL_TIPS: Array[String] = [
	"Quebre o escudo das sombras com a lanterna [Botão Direito] antes de golpear.",
	"Use [U] junto às fogueiras para consagrar melhorias no Relicário.",
	"A esquiva [Shift] concede breve invulnerabilidade para atravessar golpes.",
	"Apague a lanterna antes de extingui-la por completo para recarregar mais depressa.",
	"Explore caminhos elevados em busca de Relíquias de Lore e Fragmentos Lunares.",
	"Pressione [S + Espaço] para descer rapidamente por plataformas suspensas.",
]

@onready var backdrop: ColorRect = $Backdrop
@onready var video: VideoStreamPlayer = $VideoStreamPlayer
@onready var overlay: Control = $Overlay
@onready var tip_panel: PanelContainer = $Overlay/BottomMargin/VBoxContainer/TipPanel
@onready var tip_label: Label = $Overlay/BottomMargin/VBoxContainer/TipPanel/TipLabel
@onready var skip_label: Label = $Overlay/BottomMargin/VBoxContainer/SkipLabel

var _banner_root: Control = null
var _banner_title: Label = null
var _elapsed: float = 0.0
var _can_skip: bool = false
var _is_finishing: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 60

	_build_death_banner()
	_style_overlay()
	_pick_random_tip()

	backdrop.color = Color(0.024, 0.012, 0.015, 1.0)
	backdrop.modulate.a = 0.0
	video.modulate = Color(0.76, 0.66, 0.66, 0.0)
	tip_panel.modulate.a = 0.0
	skip_label.modulate.a = 0.0
	if is_instance_valid(_banner_root):
		_banner_root.modulate.a = 0.0

	video.stream = DEATH_VIDEO
	video.finished.connect(_on_video_finished)
	video.play()

	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(backdrop, "modulate:a", 1.0, 0.36) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(video, "modulate:a", 0.56, 0.55) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if is_instance_valid(_banner_root):
		tw.tween_property(_banner_root, "modulate:a", 1.0, 0.72).set_delay(0.12) \
			.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	if is_instance_valid(_banner_title) and not GameState.reduced_flashes:
		_banner_title.pivot_offset = Vector2(410.0, 34.0)
		_banner_title.scale = Vector2(0.95, 0.95)
		tw.tween_property(_banner_title, "scale", Vector2(1.03, 1.03), 2.4).set_delay(0.12) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	tw.tween_property(tip_panel, "modulate:a", 1.0, 0.52).set_delay(0.32) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if _is_finishing:
		return

	_elapsed += delta
	if not _can_skip and _elapsed >= SKIP_UNLOCK_DELAY:
		_can_skip = true
		_reveal_skip_prompt()

	if _can_skip and _elapsed > SKIP_UNLOCK_DELAY + 0.38 and is_instance_valid(skip_label):
		var pulse_speed: float = 1.8 if GameState.reduced_flashes else 3.4
		var pulse: float = 0.64 + 0.36 * (0.5 + 0.5 * sin((_elapsed - SKIP_UNLOCK_DELAY) * pulse_speed))
		skip_label.modulate.a = pulse


func _input(event: InputEvent) -> void:
	if _is_finishing or not _can_skip:
		return

	var should_skip: bool = false
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("Interact"):
		should_skip = true
	elif event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			if key_ev.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E]:
				should_skip = true
	elif event is InputEventMouseButton:
		var mouse_ev := event as InputEventMouseButton
		if mouse_ev.pressed and mouse_ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			should_skip = true

	if should_skip:
		get_viewport().set_input_as_handled()
		AudioManager.play_sfx("ui_click", -3.0, 0.0)
		_finish_and_close(0.28)


func _build_death_banner() -> void:
	# Subtle layered dark vignette framing the viewport edges.
	var vignette := Control.new()
	vignette.name = "DarkVignette"
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.draw.connect(func() -> void:
		var vs: Vector2 = vignette.size
		if vs.x <= 1.0 or vs.y <= 1.0:
			return
		for step: int in range(4):
			var t: float = float(step + 1) / 4.0
			var a: float = 0.24 * (1.0 - t * 0.68)
			var c := Color(0.015, 0.006, 0.008, a)
			var hb: float = vs.y * 0.24 * t
			var wb: float = vs.x * 0.16 * t
			vignette.draw_rect(Rect2(0.0, 0.0, vs.x, hb), c)
			vignette.draw_rect(Rect2(0.0, vs.y - hb, vs.x, hb), c)
			vignette.draw_rect(Rect2(0.0, 0.0, wb, vs.y), c)
			vignette.draw_rect(Rect2(vs.x - wb, 0.0, wb, vs.y), c)
	)
	overlay.add_child(vignette)
	overlay.move_child(vignette, 0)

	_banner_root = Control.new()
	_banner_root.name = "DeathBanner"
	_banner_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_root.anchor_left = 0.5
	_banner_root.anchor_right = 0.5
	_banner_root.anchor_top = 0.5
	_banner_root.anchor_bottom = 0.5
	_banner_root.offset_left = -430.0
	_banner_root.offset_right = 430.0
	_banner_root.offset_top = -86.0
	_banner_root.offset_bottom = 86.0
	overlay.add_child(_banner_root)

	var bg := TextureRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.texture = UnveilTheme.get_gothic_texture("banner_gradient.png")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	_banner_root.add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 8)
	_banner_root.add_child(vbox)

	var top_div: TextureRect = UnveilTheme.create_divider(380.0, 12.0)
	top_div.modulate = Color(0.95, 0.82, 0.48, 0.88)
	vbox.add_child(top_div)

	_banner_title = Label.new()
	_banner_title.text = "A Luz Se Extinguiu"
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UnveilTheme.apply_title_font(_banner_title, 56, UnveilTheme.BLOOD_BRIGHT)
	_banner_title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.98))
	_banner_title.add_theme_constant_override("shadow_offset_x", 0)
	_banner_title.add_theme_constant_override("shadow_offset_y", 4)
	_banner_title.add_theme_color_override("font_outline_color", Color(0.06, 0.01, 0.015, 0.98))
	_banner_title.add_theme_constant_override("outline_size", 4)
	vbox.add_child(_banner_title)

	var bot_div: TextureRect = UnveilTheme.create_divider(380.0, 12.0)
	bot_div.modulate = Color(0.95, 0.82, 0.48, 0.88)
	vbox.add_child(bot_div)


func _style_overlay() -> void:
	overlay.theme = UnveilTheme.build_theme()

	# Frameless bottom tip.
	tip_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	UnveilTheme.apply_body_font(tip_label, 14, UnveilTheme.PARCHMENT_MUTED)
	UnveilTheme.apply_text_shadow(tip_label, 0.94, 2)

	skip_label.text = "[ESPAÇO] Erguer-se na Fogueira"
	UnveilTheme.apply_body_font(skip_label, 15, UnveilTheme.GK_GOLD_HOVER)
	UnveilTheme.apply_text_shadow(skip_label, 0.94, 2)


func _pick_random_tip() -> void:
	if TACTICAL_TIPS.is_empty():
		return
	var idx: int = randi() % TACTICAL_TIPS.size()
	tip_label.text = TACTICAL_TIPS[idx]


func _reveal_skip_prompt() -> void:
	if not is_instance_valid(skip_label):
		return
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(skip_label, "modulate:a", 1.0, 0.36) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)


func _on_video_finished() -> void:
	_finish_and_close(0.45)


func _finish_and_close(fade_duration: float) -> void:
	if _is_finishing:
		return
	_is_finishing = true

	if is_instance_valid(video) and video.is_playing():
		video.stop()

	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(video, "modulate:a", 0.0, fade_duration)
	tw.tween_property(overlay, "modulate:a", 0.0, fade_duration * 0.8)
	tw.tween_property(backdrop, "modulate:a", 0.0, fade_duration)
	await tw.finished

	finished.emit()
	queue_free()
