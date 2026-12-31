class_name PixelNormalHelper
extends RefCounted

## Wet-Pixels inspired 2D Dynamic Pixel Lighting Helper for Godot 4.
## Pairs crisp pixel-art diffuse textures with tangent-space pixel normal maps
## via Godot's native CanvasTexture so PointLight2D / DirectionalLight2D cast
## real-time directional highlights and shadows across every pixel without
## altering the underlying 2D art or gameplay.

static var _canvas_tex_cache: Dictionary = {}


static func clear_caches() -> void:
	_canvas_tex_cache.clear()


static func make_lit_texture(diffuse_path: String, normal_path: String) -> Texture2D:
	var key: String = diffuse_path + "|" + normal_path
	if _canvas_tex_cache.has(key):
		return _canvas_tex_cache[key] as Texture2D

	if not ResourceLoader.exists(diffuse_path):
		return null
	var diff_tex := load(diffuse_path) as Texture2D
	if diff_tex == null:
		return null
	if not ResourceLoader.exists(normal_path):
		return diff_tex
	var norm_tex := load(normal_path) as Texture2D
	if norm_tex == null:
		return diff_tex

	var ct := CanvasTexture.new()
	ct.diffuse_texture = diff_tex
	ct.normal_texture = norm_tex
	ct.specular_color = Color(0.92, 0.96, 1.0, 0.28)
	ct.specular_shininess = 0.35
	ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas_tex_cache[key] = ct
	return ct


static func apply_to_sprite_frames(sprite: AnimatedSprite2D, normal_by_diffuse: Dictionary) -> void:
	if not is_instance_valid(sprite) or sprite.sprite_frames == null:
		return
	var sf: SpriteFrames = sprite.sprite_frames
	for anim_name in sf.get_animation_names():
		var count: int = sf.get_frame_count(anim_name)
		for i in range(count):
			var tex: Texture2D = sf.get_frame_texture(anim_name, i)
			if tex is AtlasTexture:
				var atlas := tex as AtlasTexture
				if atlas.atlas != null and normal_by_diffuse.has(atlas.atlas.resource_path):
					var norm_path: String = String(normal_by_diffuse[atlas.atlas.resource_path])
					var lit := make_lit_texture(atlas.atlas.resource_path, norm_path)
					if lit != null:
						atlas.atlas = lit


static func apply_to_tilemaps(root: Node, diffuse_path: String, normal_path: String) -> void:
	if not is_instance_valid(root):
		return
	var lit := make_lit_texture(diffuse_path, normal_path)
	if lit == null:
		return
	for child in root.get_children():
		if child is TileMapLayer:
			var tml := child as TileMapLayer
			if tml.tile_set != null:
				for idx in range(tml.tile_set.get_source_count()):
					var src_id: int = tml.tile_set.get_source_id(idx)
					var src := tml.tile_set.get_source(src_id)
					if src is TileSetAtlasSource:
						var atlas_src := src as TileSetAtlasSource
						if atlas_src.texture != null and atlas_src.texture.resource_path == diffuse_path:
							atlas_src.texture = lit
		apply_to_tilemaps(child, diffuse_path, normal_path)
