extends Node2D

const TILE_SIZE := 32
const WAIT_DURATION := 0.5


@onready var platform: AnimatableBody2D = $platform


# =========================
# Configuracoes
# =========================

@export_group("Movimento")

@export var move_speed: float = 3.0
@export var distance_multiplier: int = 3

## true = horizontal | false = vertical
@export var move_horizontal: bool = true


enum HorizontalDirection {
	DIREITA = 1,
	ESQUERDA = -1
}

enum VerticalDirection {
	BAIXO = 1,
	CIMA = -1
}

@export var horizontal_direction: HorizontalDirection = HorizontalDirection.DIREITA
@export var vertical_direction: VerticalDirection = VerticalDirection.BAIXO


@export_group("Lanterna")

## Marcado = plataforma so se move iluminada
## Desmarcado = plataforma sempre se move
@export var require_flashlight: bool = false


# =========================
# Indicador Runico Dinamico
# =========================

class _RuneIndicator extends Node2D:
	var active: bool = false
	var pulse_time: float = 0.0

	func _draw() -> void:
		var breath: float = 0.5 + 0.5 * sin(pulse_time * (7.5 if active else 2.6))
		var alpha: float = lerpf(0.38, 0.72, breath) if not active else lerpf(0.75, 1.0, breath)
		var core_col := Color(0.55, 0.94, 1.0, alpha) if active else Color(0.32, 0.72, 0.92, alpha)
		var halo_col := Color(0.40, 0.88, 1.0, alpha * (0.45 if active else 0.22))
		var radius: float = (9.5 + breath * 3.0) if active else (6.5 + breath * 1.6)

		# Halo suave + losango runico no centro da plataforma
		draw_circle(Vector2.ZERO, radius, halo_col)
		var s: float = (6.5 + breath * 1.2) if active else 4.8
		var diamond := PackedVector2Array([
			Vector2(0.0, -s * 1.25),
			Vector2(s, 0.0),
			Vector2(0.0, s * 1.25),
			Vector2(-s, 0.0),
		])
		draw_colored_polygon(diamond, core_col)
		draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(0.88, 0.98, 1.0, alpha), 1.2)


# =========================
# Estado interno
# =========================

var follow: Vector2 = Vector2.ZERO

var _distance: float
var _platform_center: float = TILE_SIZE

var _tween: Tween = null
var _is_lit: bool = false
var _is_moving_by_light: bool = false
var _pulse_time: float = 0.0

var _platform_sprite: Sprite2D = null
var _base_sprite_modulate: Color = Color.WHITE
var _rune_indicator: _RuneIndicator = null
var _rune_light: PointLight2D = null


# =========================
# Ciclo de vida
# =========================

func _ready() -> void:
	_distance = TILE_SIZE * distance_multiplier

	platform.add_to_group("light_target")
	_platform_sprite = platform.get_node_or_null("Sprite2D") as Sprite2D
	if is_instance_valid(_platform_sprite):
		_base_sprite_modulate = _platform_sprite.modulate

	if require_flashlight:
		_setup_rune_visuals()
		_connect_to_flashlight()
	else:
		_start_movement()


func _process(delta: float) -> void:
	if not require_flashlight:
		return
	_pulse_time += delta
	_update_rune_visuals()


func _physics_process(_delta: float) -> void:
	platform.position = platform.position.lerp(follow, 0.5)


func _setup_rune_visuals() -> void:
	_rune_indicator = _RuneIndicator.new()
	_rune_indicator.name = "RuneIndicator"
	_rune_indicator.position = Vector2(0.0, -2.0)
	_rune_indicator.z_index = 4
	platform.add_child(_rune_indicator)

	_rune_light = PointLight2D.new()
	_rune_light.name = "RuneLight"
	_rune_light.position = Vector2(0.0, -2.0)
	_rune_light.color = Color(0.38, 0.88, 1.0, 1.0)
	_rune_light.energy = 0.4
	_rune_light.texture = EffectsManager.get_radial_light_texture(128)
	_rune_light.texture_scale = 1.45
	_rune_light.shadow_enabled = false
	platform.add_child(_rune_light)

	_update_rune_visuals()


func _update_rune_visuals() -> void:
	var active: bool = _is_lit and _is_moving_by_light
	var breath: float = 0.5 + 0.5 * sin(_pulse_time * (8.0 if active else 2.6))

	if is_instance_valid(_rune_indicator):
		_rune_indicator.active = active
		_rune_indicator.pulse_time = _pulse_time
		_rune_indicator.queue_redraw()

	if is_instance_valid(_rune_light):
		if active:
			_rune_light.energy = lerpf(1.25, 1.75, breath)
			_rune_light.texture_scale = lerpf(1.6, 1.9, breath)
		else:
			_rune_light.energy = lerpf(0.32, 0.55, breath)
			_rune_light.texture_scale = 1.35

	if is_instance_valid(_platform_sprite):
		if active:
			var glow: float = lerpf(1.18, 1.42, breath)
			_platform_sprite.modulate = Color(
				_base_sprite_modulate.r * (0.85 * glow),
				_base_sprite_modulate.g * (1.02 * glow),
				_base_sprite_modulate.b * (1.18 * glow),
				_base_sprite_modulate.a
			)
		else:
			_platform_sprite.modulate = Color(
				_base_sprite_modulate.r * 0.78,
				_base_sprite_modulate.g * 0.88,
				_base_sprite_modulate.b * 1.02,
				_base_sprite_modulate.a
			)


# =========================
# Movimento
# =========================

func _start_movement() -> void:
	var move_direction := _get_move_direction()

	var duration := move_direction.length() / maxf(move_speed * _platform_center, 0.001)

	_tween = create_tween()
	_tween.set_loops()
	_tween.set_trans(Tween.TRANS_LINEAR)
	_tween.set_ease(Tween.EASE_IN_OUT)

	_tween.tween_property(
		self,
		"follow",
		move_direction,
		duration
	).set_delay(WAIT_DURATION)

	_tween.tween_property(
		self,
		"follow",
		Vector2.ZERO,
		duration
	).set_delay(WAIT_DURATION)


func _get_move_direction() -> Vector2:
	if move_horizontal:
		return Vector2.RIGHT * _distance * horizontal_direction

	return Vector2.DOWN * _distance * vertical_direction


# =========================
# Lanterna
# =========================

func _connect_to_flashlight() -> void:
	var tree := get_tree()
	if tree == null:
		return
	await tree.process_frame
	if not is_inside_tree() or not is_instance_valid(self):
		return

	var players := get_tree().get_nodes_in_group("player")
	if players.is_empty():
		push_warning("Nenhum player encontrado no grupo 'player'")
		return

	var flashlight := players[0].get_node_or_null("FlashlightDummy")
	if flashlight == null:
		push_warning("FlashlightDummy nao encontrado no player")
		return

	if not flashlight.target_entered.is_connected(_on_light_entered):
		flashlight.target_entered.connect(_on_light_entered)
	if not flashlight.target_exited.is_connected(_on_light_exited):
		flashlight.target_exited.connect(_on_light_exited)
	if not flashlight.flashlight_toggled.is_connected(_on_flashlight_toggled):
		flashlight.flashlight_toggled.connect(_on_flashlight_toggled)


func _on_light_entered(body: Node2D) -> void:
	if body != platform:
		return

	if _is_lit:
		return

	_is_lit = true
	var was_moving: bool = _is_moving_by_light
	_is_moving_by_light = true

	if _tween:
		_tween.play()
	else:
		_start_movement()

	if not was_moving:
		AudioManager.play_sfx("platform_light", -8.0)


func _on_light_exited(body: Node2D) -> void:
	if body != platform:
		return

	_is_lit = false
	_is_moving_by_light = false

	if _tween:
		_tween.pause()


func _on_flashlight_toggled(is_on: bool) -> void:
	if not is_on:
		_is_lit = false
		_is_moving_by_light = false
		if _tween:
			_tween.pause()
	elif _is_lit:
		if not _is_moving_by_light:
			AudioManager.play_sfx("platform_light", -8.0)
		_is_moving_by_light = true
		if _tween:
			_tween.play()
		else:
			_start_movement()
