class_name ContactShadow
extends Sprite2D

## Technique 08 — "Shadows Ground It":
## Projects a soft dark contact ellipse onto the floor directly beneath any
## character, flying enemy, collectible, or grounded world prop.
## - Scales wider and fades lighter with altitude (height above floor).
## - Uses ONE consistent moonlight direction (top-right moon -> subtle -3px X offset).

const LIGHT_OFFSET_X: float = -3.0
const MAX_RAY_DIST: float = 340.0
const FLOOR_MASK: int = 1

static var _cached_ellipse_tex: Texture2D = null

var _is_dynamic: bool = true
var _base_width: float = 36.0
var _base_height: float = 10.0
var _base_alpha: float = 0.56
var _foot_offset_y: float = 0.0
var _max_fade_height: float = 220.0
var _ray_start_offset_y: float = -8.0


static func clear_cache() -> void:
	_cached_ellipse_tex = null


static func get_ellipse_texture() -> Texture2D:
	if _cached_ellipse_tex != null:
		return _cached_ellipse_tex
	var w: int = 32
	var h: int = 12
	var cx: float = float(w) * 0.5
	var cy: float = float(h) * 0.5
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var ny: float = (float(y) + 0.5 - cy) / (cy - 0.5)
		for x in range(w):
			var nx: float = (float(x) + 0.5 - cx) / (cx - 0.5)
			var r2: float = nx * nx + ny * ny
			if r2 >= 1.0:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
			else:
				# Crisp dark core with soft feathered rim in midnight-indigo shadow tint
				var a: float = pow(1.0 - r2, 1.35)
				img.set_pixel(x, y, Color(0.04, 0.03, 0.07, clampf(a, 0.0, 1.0)))
	_cached_ellipse_tex = ImageTexture.create_from_image(img)
	return _cached_ellipse_tex


static func attach_dynamic(
	parent: Node2D,
	width_px: float = 36.0,
	height_px: float = 10.0,
	foot_offset_y: float = 24.0,
	base_alpha: float = 0.56,
	max_fade_height: float = 220.0
) -> ContactShadow:
	if not is_instance_valid(parent):
		return null
	var existing := parent.get_node_or_null("ContactShadow") as ContactShadow
	if existing != null:
		return existing
	var cs := ContactShadow.new()
	cs.name = "ContactShadow"
	cs._is_dynamic = true
	cs._base_width = width_px
	cs._base_height = height_px
	cs._base_alpha = base_alpha
	cs._foot_offset_y = foot_offset_y
	cs._max_fade_height = maxf(40.0, max_fade_height)
	cs.top_level = true
	parent.add_child(cs)
	return cs


static func attach_static(
	parent: Node2D,
	width_px: float = 48.0,
	height_px: float = 11.0,
	local_offset: Vector2 = Vector2.ZERO,
	base_alpha: float = 0.54
) -> ContactShadow:
	if not is_instance_valid(parent):
		return null
	var existing := parent.get_node_or_null("ContactShadow") as ContactShadow
	if existing != null:
		return existing
	var cs := ContactShadow.new()
	cs.name = "ContactShadow"
	cs._is_dynamic = false
	cs._base_width = width_px
	cs._base_height = height_px
	cs._base_alpha = base_alpha
	cs.position = local_offset + Vector2(LIGHT_OFFSET_X, 1.0)
	parent.add_child(cs)
	return cs


func _ready() -> void:
	texture = get_ellipse_texture()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	centered = true
	z_as_relative = true
	z_index = -1
	scale = Vector2(_base_width / 32.0, _base_height / 12.0)
	modulate = Color(1.0, 1.0, 1.0, _base_alpha)
	if not _is_dynamic:
		set_physics_process(false)
		set_process(false)


func _physics_process(_delta: float) -> void:
	if not _is_dynamic:
		return
	var parent := get_parent() as Node2D
	if not is_instance_valid(parent) or not parent.visible:
		visible = false
		return

	var space := get_world_2d().direct_space_state
	if space == null:
		return

	var origin: Vector2 = parent.global_position + Vector2(0.0, _ray_start_offset_y)
	var query := PhysicsRayQueryParameters2D.create(
		origin,
		origin + Vector2(0.0, MAX_RAY_DIST),
		FLOOR_MASK
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	if parent is CollisionObject2D:
		query.exclude = [(parent as CollisionObject2D).get_rid()]

	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		visible = false
		return

	var floor_pos: Vector2 = hit["position"]
	var feet_y: float = parent.global_position.y + _foot_offset_y
	var altitude: float = maxf(0.0, floor_pos.y - feet_y)
	if altitude >= _max_fade_height:
		visible = false
		return

	visible = true
	var t: float = clampf(altitude / _max_fade_height, 0.0, 1.0)
	# Higher altitude -> wider, softer, lighter shadow (Technique 08b)
	# Subtle consistent -3px X offset (top-right moon -> bottom-left shadow, Technique 08c)
	global_position = Vector2(floor_pos.x + LIGHT_OFFSET_X * (1.0 + t * 1.4), floor_pos.y + 1.0)
	var width_mult: float = lerpf(1.0, 1.42, t)
	var height_mult: float = lerpf(1.0, 1.18, t)
	scale = Vector2((_base_width * width_mult) / 32.0, (_base_height * height_mult) / 12.0)
	modulate = Color(1.0, 1.0, 1.0, _base_alpha * pow(1.0 - t, 1.25))
