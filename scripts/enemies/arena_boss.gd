extends Area2D

## Boss encounter arena controller for Fase III — Santuário do Véu.
## Seals arena walls once the player crosses into the cathedral combat floor,
## smoothly frames CameraArena, exposes exact world-space arena bounds and
## safe central cathedral floor respawn coordinates, and coordinates Boss start/reset/victory.

@export var camera_zoom_arena: Vector2 = Vector2(0.84, 0.84)
@export var camera_target_position: Vector2 = Vector2(3104.0, 330.0)
@export var arena_bounds_rect: Rect2 = Rect2(2368.0, 96.0, 1472.0, 364.0)
@export var trigger_min_x: float = 2460.0
@export var safe_respawn_point: Vector2 = Vector2(3104.0, 428.0)
@export var boss_node: CharacterBody2D = null

const PLAYER_COLLISION_LAYER: int = 2
const TERRAIN_COLLISION_MASK: int = 1
const PLAYER_FEET_OFFSET: float = 52.0
const BOSS_GATE_TEXTURE_PATH: String = "res://assets/sprites/environment/boss_gate_pixel.png"
const CHOMSKY_FONT_PATH: String = "res://assets/fonts/Chomsky.otf"
const BOSS_TITLE_TEXT: String = "Guardião do Véu"
const BOSS_TITLE_GOLD: Color = Color("#F2D27A")

var is_active: bool = false
var _arena_ativa: bool = false
var _camera: Camera2D = null
var _arena_camera: Camera2D = null
var _player: CharacterBody2D = null
var _pending_player: CharacterBody2D = null
var _camera_tween: Tween = null
var _gate_tween: Tween = null
var _boss_gate: Sprite2D = null
var _gate_raised_pos: Vector2 = Vector2.ZERO
var _gate_closed_pos: Vector2 = Vector2.ZERO
var _title_layer: CanvasLayer = null
var _intro_seq: int = 0


func _ready() -> void:
	add_to_group("boss_arena")
	collision_mask |= PLAYER_COLLISION_LAYER
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_alternar_paredes(false)
	_setup_boss_gate()


func _exit_tree() -> void:
	_intro_seq += 1
	_cleanup_title_overlay()
	if is_instance_valid(_player) and _player.has_method("set_cutscene_locked"):
		_player.set_cutscene_locked(false)


func _setup_boss_gate() -> void:
	var tex: Texture2D = PixelNormalHelper.make_lit_texture(BOSS_GATE_TEXTURE_PATH, "res://assets/sprites/environment/boss_gate_pixel_n.png")
	if tex == null:
		return

	var bounds: Rect2 = get_arena_bounds()
	var gate_scale := Vector2(1.0, 2.35)
	var gate_h: float = float(tex.get_height()) * gate_scale.y

	_gate_closed_pos = Vector2(bounds.position.x + 12.0, bounds.end.y + 20.0 - gate_h * 0.5)
	_gate_raised_pos = Vector2(_gate_closed_pos.x, _gate_closed_pos.y - gate_h - 32.0)

	_boss_gate = Sprite2D.new()
	_boss_gate.name = "GothicBossGate"
	_boss_gate.texture = tex
	_boss_gate.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_boss_gate.scale = gate_scale
	_boss_gate.z_index = 4
	_boss_gate.global_position = _gate_raised_pos
	_boss_gate.modulate = Color(1.0, 1.0, 1.0, 0.0)
	add_child(_boss_gate)


func _physics_process(_delta: float) -> void:
	if is_active:
		return
	if is_instance_valid(_pending_player) and _pending_player.get("is_dead") != true:
		if _pending_player.global_position.x >= trigger_min_x:
			_ativar_arena(_pending_player)


func _on_body_entered(body: Node2D) -> void:
	if is_active:
		return

	if body.is_in_group("player") or body.name.to_lower() == "player":
		var player_body := body as CharacterBody2D
		if not is_instance_valid(player_body) or player_body.get("is_dead") == true:
			return
		_pending_player = player_body
		if player_body.global_position.x >= trigger_min_x:
			_ativar_arena(player_body)


func _on_body_exited(body: Node2D) -> void:
	if body == _pending_player:
		_pending_player = null


func _ativar_arena(player_body: CharacterBody2D) -> void:
	if is_active or not is_instance_valid(player_body):
		return

	_player = player_body
	_pending_player = null
	is_active = true
	_arena_ativa = true
	_intro_seq += 1
	var my_seq: int = _intro_seq

	_alternar_paredes(true)
	AudioManager.stop_ambience()

	if _player.has_method("set_cutscene_locked"):
		_player.set_cutscene_locked(true)
	else:
		_player.set("cutscene_locked", true)

	if not is_instance_valid(boss_node):
		boss_node = get_tree().current_scene.find_child("Boss", true, false) as CharacterBody2D
	if is_instance_valid(boss_node) and boss_node.has_method("set_arena_bounds"):
		boss_node.call("set_arena_bounds", get_arena_bounds())

	_camera = _player.get_node_or_null("Camera2D") as Camera2D
	if is_instance_valid(_camera):
		_preparar_camera_arena()

	# 1) Gothic Iron Boss Gate slams down from above (0.22s)
	if is_instance_valid(_boss_gate):
		if _gate_tween != null and _gate_tween.is_running():
			_gate_tween.kill()
		_boss_gate.global_position = _gate_raised_pos
		_boss_gate.modulate = Color.WHITE
		_gate_tween = create_tween()
		_gate_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_gate_tween.tween_property(_boss_gate, "global_position", _gate_closed_pos, 0.22)
		await _gate_tween.finished
		if my_seq != _intro_seq or not is_inside_tree() or not is_active:
			return

	AudioManager.play_sfx("arena_seal", -1.0)
	EffectsManager.shake_camera(0.32, 0.25)
	var bounds: Rect2 = get_arena_bounds()
	EffectsManager.spawn_burst_particles(
		Vector2(_gate_closed_pos.x if is_instance_valid(_boss_gate) else bounds.position.x + 12.0, bounds.end.y + 16.0),
		Color(0.76, 0.72, 0.68, 0.88),
		18,
		160.0,
		260.0,
		3.2
	)

	# 2) Hollow Knight-style cinematic pan to Boss (0.55s) + Roar + Giant Chomsky.otf Title
	if is_instance_valid(_arena_camera) and is_instance_valid(boss_node):
		if _camera_tween != null and _camera_tween.is_running():
			_camera_tween.kill()
		_camera_tween = create_tween().set_parallel(true)
		_camera_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_camera_tween.tween_property(_arena_camera, "global_position", boss_node.global_position, 0.55)
		_camera_tween.tween_property(_arena_camera, "zoom", Vector2(1.04, 1.04), 0.55)
		await _camera_tween.finished
		if my_seq != _intro_seq or not is_inside_tree() or not is_active:
			return

	AudioManager.play_sfx("boss_roar", 1.5, 0.02)
	EffectsManager.shake_camera(0.42, 0.32)
	if is_instance_valid(boss_node):
		EffectsManager.spawn_shockwave_ring(boss_node.global_position, Color(0.95, 0.22, 0.34, 0.9))
		if boss_node.has_method("play_intro_roar"):
			boss_node.call("play_intro_roar")

	await _show_boss_title_overlay(my_seq)
	if my_seq != _intro_seq or not is_inside_tree() or not is_active:
		return

	# 3) Smoothly return camera to frame Player & Arena (0.45s), unlock player, wake Boss & start boss_theme.ogg
	if is_instance_valid(_arena_camera):
		if _camera_tween != null and _camera_tween.is_running():
			_camera_tween.kill()
		_camera_tween = create_tween().set_parallel(true)
		_camera_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		_camera_tween.tween_property(_arena_camera, "global_position", _obter_centro_arena(), 0.45)
		_camera_tween.tween_property(_arena_camera, "zoom", camera_zoom_arena, 0.45)
		await _camera_tween.finished
		if my_seq != _intro_seq or not is_inside_tree() or not is_active:
			return

	if is_instance_valid(_player):
		if _player.has_method("set_cutscene_locked"):
			_player.set_cutscene_locked(false)
		else:
			_player.set("cutscene_locked", false)

	if is_instance_valid(boss_node):
		boss_node.set("player", _player)
		AudioManager.play_music("boss")
		GameState.boss_battle_started.emit(boss_node)


func _show_boss_title_overlay(expected_seq: int) -> void:
	_cleanup_title_overlay()

	_title_layer = CanvasLayer.new()
	_title_layer.name = "BossTitleOverlay"
	_title_layer.layer = 95
	add_child(_title_layer)

	var center_box := CenterContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_layer.add_child(center_box)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 6)
	vbox.modulate = Color(1.0, 1.0, 1.0, 0.0)
	center_box.add_child(vbox)

	var title_label := Label.new()
	title_label.text = BOSS_TITLE_TEXT
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(CHOMSKY_FONT_PATH):
		var chomsky: Font = load(CHOMSKY_FONT_PATH) as Font
		if chomsky != null:
			title_label.add_theme_font_override("font", chomsky)
	title_label.add_theme_font_size_override("font_size", 58)
	title_label.add_theme_color_override("font_color", BOSS_TITLE_GOLD)
	title_label.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.07, 0.96))
	title_label.add_theme_constant_override("outline_size", 6)
	title_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.04, 0.85))
	title_label.add_theme_constant_override("shadow_offset_x", 2)
	title_label.add_theme_constant_override("shadow_offset_y", 3)
	vbox.add_child(title_label)

	var rule_holder := CenterContainer.new()
	rule_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(rule_holder)

	var gold_rule := ColorRect.new()
	gold_rule.color = Color(BOSS_TITLE_GOLD.r, BOSS_TITLE_GOLD.g, BOSS_TITLE_GOLD.b, 0.92)
	gold_rule.custom_minimum_size = Vector2(360.0, 2.0)
	gold_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_holder.add_child(gold_rule)

	var tw: Tween = create_tween()
	tw.tween_property(vbox, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.50)
	tw.tween_property(vbox, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished

	if expected_seq == _intro_seq:
		_cleanup_title_overlay()


func _cleanup_title_overlay() -> void:
	if is_instance_valid(_title_layer):
		_title_layer.queue_free()
	_title_layer = null


## Returns the exact world-space Rect2 enclosing the Boss arena (2368..3840, y = 96..460).
func get_arena_bounds() -> Rect2:
	if arena_bounds_rect.size.x > 32.0 and arena_bounds_rect.size.y > 32.0:
		return arena_bounds_rect

	for child in get_children():
		if child is CollisionShape2D:
			var col := child as CollisionShape2D
			if col.shape is RectangleShape2D:
				var rect_shape := col.shape as RectangleShape2D
				var world_size: Vector2 = rect_shape.size * col.global_scale.abs()
				return Rect2(col.global_position - world_size * 0.5, world_size)
	return Rect2(Vector2(2368.0, 96.0), Vector2(1472.0, 364.0))


## Returns a guaranteed safe standing position on the firm cathedral floor
## (default center (3104, 428) well clear of both corner spike pits).
## If the Boss is hovering directly over the center, picks the safest side floor spot.
func get_safe_respawn_position() -> Vector2:
	var bounds := get_arena_bounds()
	var center_x: float = safe_respawn_point.x
	var candidate_xs: Array[float] = [
		center_x,
		clampf(bounds.position.x + 336.0, bounds.position.x + 160.0, bounds.end.x - 160.0),
		clampf(bounds.end.x - 336.0, bounds.position.x + 160.0, bounds.end.x - 160.0),
	]

	var safe_points: Array[Vector2] = []
	if is_inside_tree():
		var space := get_world_2d().direct_space_state
		# Raycast from below the mid-tier platforms (y = 432) down to the main cathedral floor (y = 480)
		var ray_top_y: float = bounds.end.y - 24.0
		var ray_bot_y: float = bounds.end.y + 72.0
		for cx: float in candidate_xs:
			var params := PhysicsRayQueryParameters2D.create(
				Vector2(cx, ray_top_y),
				Vector2(cx, ray_bot_y),
				TERRAIN_COLLISION_MASK
			)
			params.exclude = [get_rid()]
			var hit: Dictionary = space.intersect_ray(params)
			if not hit.is_empty():
				var hit_pos: Vector2 = hit["position"] as Vector2
				safe_points.append(Vector2(cx, hit_pos.y - PLAYER_FEET_OFFSET))

	if not safe_points.is_empty():
		# Prefer the central cathedral floor if the Boss is not directly on top of it.
		var center_pt: Vector2 = safe_points[0]
		if not is_instance_valid(boss_node) or center_pt.distance_to(boss_node.global_position) >= 130.0:
			return center_pt

		var best_point: Vector2 = center_pt
		var best_dist: float = -1.0
		for pt: Vector2 in safe_points:
			var d: float = pt.distance_to(boss_node.global_position)
			if d > best_dist:
				best_dist = d
				best_point = pt
		return best_point

	return safe_respawn_point


func _preparar_camera_arena() -> void:
	if not is_instance_valid(_arena_camera):
		var existing := get_node_or_null("CameraArena") as Camera2D
		if is_instance_valid(existing):
			_arena_camera = existing
		else:
			_arena_camera = Camera2D.new()
			_arena_camera.name = "CameraArena"
			add_child(_arena_camera)

	_arena_camera.limit_left = -100000
	_arena_camera.limit_right = 100000
	_arena_camera.limit_top = -100000
	_arena_camera.limit_bottom = 100000
	_arena_camera.position_smoothing_enabled = false
	_arena_camera.global_position = _camera.get_screen_center_position()
	_arena_camera.zoom = _camera.zoom
	_arena_camera.make_current()


func _alternar_paredes(ativar: bool) -> void:
	for child in get_children():
		if child is StaticBody2D:
			var lower_name: String = child.name.to_lower()
			var disable_wall: bool = true if lower_name == "chao" else not ativar
			for shape in child.get_children():
				if shape is CollisionShape2D:
					shape.set_deferred("disabled", disable_wall)


func _obter_centro_arena() -> Vector2:
	if camera_target_position != Vector2.ZERO:
		return camera_target_position
	return get_arena_bounds().get_center()


func encerrar_arena() -> void:
	_intro_seq += 1
	_cleanup_title_overlay()
	_alternar_paredes(false)
	is_active = false
	_arena_ativa = false
	_pending_player = null
	if is_instance_valid(_player) and _player.has_method("set_cutscene_locked"):
		_player.set_cutscene_locked(false)
	if is_instance_valid(_boss_gate):
		if _gate_tween != null and _gate_tween.is_running():
			_gate_tween.kill()
		_gate_tween = create_tween().set_parallel(true)
		_gate_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_gate_tween.tween_property(_boss_gate, "global_position", _gate_raised_pos, 0.45)
		_gate_tween.tween_property(_boss_gate, "modulate:a", 0.0, 0.35).set_delay(0.10)
	if is_instance_valid(boss_node):
		boss_node.set("player", null)
	_purge_arena_souls()
	if AudioManager.has_method("set_music_pitch"):
		AudioManager.call("set_music_pitch", 1.0)
	GameState.boss_battle_ended.emit(true)
	AudioManager.play_music("level")
	AudioManager.play_ambience("night")
	if is_inside_tree() and is_instance_valid(_arena_camera) and is_instance_valid(_camera):
		if _camera_tween != null and _camera_tween.is_running():
			_camera_tween.kill()
		_camera_tween = create_tween().set_parallel(true)
		_camera_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_camera_tween.tween_property(_arena_camera, "zoom", _camera.zoom, 1.0)
		_camera_tween.tween_property(_arena_camera, "global_position", _camera.global_position, 1.0)
		_camera_tween.chain().tween_callback(func() -> void:
			if is_instance_valid(_camera):
				_camera.make_current()
		)


func resetar_arena() -> void:
	_intro_seq += 1
	_cleanup_title_overlay()
	_alternar_paredes(false)
	is_active = false
	_arena_ativa = false
	_pending_player = null
	if is_instance_valid(_player) and _player.has_method("set_cutscene_locked"):
		_player.set_cutscene_locked(false)
	if _gate_tween != null and _gate_tween.is_running():
		_gate_tween.kill()
	if is_instance_valid(_boss_gate):
		_boss_gate.global_position = _gate_raised_pos
		_boss_gate.modulate = Color(1.0, 1.0, 1.0, 0.0)
	if _camera_tween != null and _camera_tween.is_running():
		_camera_tween.kill()
	if is_instance_valid(boss_node):
		if boss_node.has_method("reset_boss"):
			boss_node.reset_boss()
		else:
			boss_node.set("player", null)
	_purge_arena_souls()
	if AudioManager.has_method("set_music_pitch"):
		AudioManager.call("set_music_pitch", 1.0)
	GameState.boss_battle_ended.emit(false)
	AudioManager.play_music("level")
	AudioManager.play_ambience("night")
	if is_instance_valid(_camera):
		_camera.make_current()


func _purge_arena_souls() -> void:
	var tree := get_tree()
	if tree == null:
		return
	for soul: Node in tree.get_nodes_in_group("boss_souls"):
		if is_instance_valid(soul):
			soul.queue_free()
