extends CanvasLayer

signal finished

const COL_CRIMSON: Color = Color(0.549, 0.114, 0.141, 1.0)
const COL_SILVER: Color = Color(0.773, 0.847, 0.910, 1.0)
const COL_GOLD: Color = Color(0.651, 0.541, 0.357, 1.0)
const COL_BONE_CRIMSON: Color = Color(0.86, 0.72, 0.70, 1.0)

@onready var root_control: Control = $Root
@onready var veil_emblem: Control = $Root/CenterContainer/VBoxContainer/VeilEmblem
@onready var expanding_rule: Control = $Root/CenterContainer/VBoxContainer/ExpandingRule
@onready var headline: Label = $Root/CenterContainer/VBoxContainer/Headline
@onready var subtitle: Label = $Root/CenterContainer/VBoxContainer/Subtitle

var _rule_progress: float = 0.0
var _emblem_fracture: float = 0.0


func _ready() -> void:
	veil_emblem.draw.connect(_draw_veil_emblem)
	expanding_rule.draw.connect(_draw_expanding_rule)

	root_control.modulate.a = 0.0
	subtitle.modulate.a = 0.0
	headline.modulate.a = 0.0

	_play_sequence()


func _play_sequence() -> void:
	# 0.55s atmospheric fade-in + expanding rule + fractured crescent
	var fade_in: Tween = create_tween()
	fade_in.set_parallel(true)
	fade_in.tween_property(root_control, "modulate:a", 1.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	fade_in.tween_property(headline, "modulate:a", 1.0, 0.55)
	fade_in.tween_method(_set_rule_progress, 0.0, 1.0, 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	fade_in.tween_method(_set_emblem_fracture, 0.0, 1.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade_in.tween_property(subtitle, "modulate:a", 1.0, 0.45).set_delay(0.35)

	# ~1.8s total hold from start (0.55s fade-in + 1.25s linger) then 0.5s fade-out = ~2.3s
	await get_tree().create_timer(1.80).timeout

	var fade_out: Tween = create_tween()
	fade_out.tween_property(root_control, "modulate:a", 0.0, 0.50).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await fade_out.finished

	finished.emit()
	queue_free()


func _set_rule_progress(val: float) -> void:
	_rule_progress = val
	if is_instance_valid(expanding_rule):
		expanding_rule.queue_redraw()


func _set_emblem_fracture(val: float) -> void:
	_emblem_fracture = val
	if is_instance_valid(veil_emblem):
		veil_emblem.queue_redraw()


func _draw_veil_emblem() -> void:
	var sz: Vector2 = veil_emblem.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.52
	var split: float = 4.0 * _emblem_fracture

	var silver_col: Color = Color(COL_SILVER.r, COL_SILVER.g, COL_SILVER.b, 0.78)
	var crimson_col: Color = Color(COL_CRIMSON.r, COL_CRIMSON.g, COL_CRIMSON.b, 0.92)

	# Fractured crescent halves drifting slightly apart
	veil_emblem.draw_arc(Vector2(cx - split, cy), 19.0, deg_to_rad(115.0), deg_to_rad(250.0), 22, silver_col, 1.8, true)
	veil_emblem.draw_arc(Vector2(cx + split, cy), 19.0, deg_to_rad(-70.0), deg_to_rad(65.0), 22, crimson_col, 1.8, true)

	# Diagonal veil-slash cutting through the emblem
	var slash_len: float = 24.0 * _emblem_fracture
	veil_emblem.draw_line(
		Vector2(cx - slash_len * 0.65, cy + slash_len * 0.85),
		Vector2(cx + slash_len * 0.65, cy - slash_len * 0.85),
		COL_BONE_CRIMSON, 1.4, true
	)
	_draw_diamond(veil_emblem, Vector2(cx, cy), 3.5, crimson_col)


func _draw_expanding_rule() -> void:
	var sz: Vector2 = expanding_rule.size
	var cx: float = sz.x * 0.5
	var cy: float = sz.y * 0.5
	var half_w: float = 310.0 * _rule_progress
	if half_w <= 2.0:
		return

	var silver_line: Color = Color(COL_SILVER.r, COL_SILVER.g, COL_SILVER.b, 0.55)
	var crimson_line: Color = Color(COL_CRIMSON.r, COL_CRIMSON.g, COL_CRIMSON.b, 0.88)

	expanding_rule.draw_line(Vector2(cx - half_w, cy), Vector2(cx - 10.0, cy), crimson_line, 1.4, true)
	expanding_rule.draw_line(Vector2(cx + 10.0, cy), Vector2(cx + half_w, cy), crimson_line, 1.4, true)
	expanding_rule.draw_line(Vector2(cx - half_w * 0.65, cy + 4.0), Vector2(cx - 18.0, cy + 4.0), silver_line, 1.0)
	expanding_rule.draw_line(Vector2(cx + 18.0, cy + 4.0), Vector2(cx + half_w * 0.65, cy + 4.0), silver_line, 1.0)

	_draw_diamond(expanding_rule, Vector2(cx - half_w, cy), 3.0, silver_line)
	_draw_diamond(expanding_rule, Vector2(cx + half_w, cy), 3.0, silver_line)
	_draw_diamond(expanding_rule, Vector2(cx, cy), 5.0, crimson_line)
	_draw_diamond(expanding_rule, Vector2(cx, cy), 2.4, COL_GOLD)


func _draw_diamond(canvas: CanvasItem, center: Vector2, radius: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
	])
	canvas.draw_colored_polygon(pts, col)
