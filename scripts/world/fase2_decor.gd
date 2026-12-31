class_name Fase2Decor
extends Node

## Dedicated monumental architectural, lighting, atmospheric, and narrative
## decorator for Fase II — Ruínas das Colunas.
##
## Every structural prop is either raycast-snapped onto solid stone or stacked
## continuously from floor to vaulted ceiling (zero floating props, zero foreground
## obstructions). All decorative nodes live behind gameplay (z_index = -1).

const TEX_TORCH_FLAME_PATH: String = "res://assets/sprites/environment/TX FX Torch Flame.png"
const TEX_VILLAGE_PROPS_PATH: String = "res://assets/sprites/environment/Village Props.png"
const TEX_DUNGEON_CASTLE_PATH: String = "res://assets/sprites/environment/DungeonCastle.png"
const FOG_SHADER_PATH: String = "res://shaders/fog.gdshader"
const VIGNETTE_SHADER_PATH: String = "res://shaders/vignette_atmosphere.gdshader"
const TEX_MID_ARCHES_PATH: String = "res://assets/backgrounds/Background-fase3/sanctuary_mid_arches.png"
const TEX_NEAR_PILLARS_PATH: String = "res://assets/backgrounds/Background-fase3/sanctuary_near_pillars.png"
const FONT_ONBOARDING_PATH: String = "res://assets/fonts/BradleyGratis.ttf"
const COLOR_ONBOARDING_IVORY := Color(0.92, 0.88, 0.80, 0.94)

# Measured regions in Village Props.png (1024x1024)
const VP_SIGNPOST_DOUBLE := Rect2(416, 11, 31, 53)
const VP_BRAZIER := Rect2(797, 33, 39, 31)
const VP_STATUE_HOODED := Rect2(703, 115, 35, 77)
const VP_BANNER := Rect2(642, 226, 28, 59)
const VP_STONE_WALL := Rect2(733, 629, 136, 43)

# Measured regions in DungeonCastle.png (272x832)
const DC_STATUE := Rect2(220, 8, 27, 56)
const DC_SLENDER_PILLAR := Rect2(156, 44, 36, 56)
const DC_THICK_COLUMN := Rect2(80, 44, 32, 56)
const DC_OBELISK := Rect2(194, 162, 27, 50)
const DC_GRAVE_LARGE := Rect2(231, 165, 36, 43)
const DC_GOTHIC_ARCH := Rect2(176, 384, 64, 66)
const DC_KNIGHT_STATUE := Rect2(0, 412, 32, 36)

static var _cached_torch_frames: SpriteFrames = null
static var _cached_onboarding_font: Font = null
static var _cached_pixel_tex: Texture2D = null


static func clear_caches() -> void:
	_cached_torch_frames = null
	_cached_onboarding_font = null
	_cached_pixel_tex = null


class RuinsAtmosphereRuntime extends Node:
	var grounded_entries: Array[Dictionary] = []
	var torch_lights: Array[Dictionary] = []
	var hint_entries: Array[Dictionary] = []
	var ambient_emitter: CPUParticles2D = null
	var vignette_material: ShaderMaterial = null
	var player_ref: Node2D = null

	var _game_state: Node = null
	var _time: float = 0.0
	var _low_health_target: float = 0.0
	var _low_health_current: float = 0.0
	var _snapped: bool = false

	func _ready() -> void:
		_game_state = get_node_or_null("/root/GameState")
		if is_instance_valid(_game_state):
			if _game_state.has_signal("player_hud_updated"):
				_game_state.connect("player_hud_updated", _on_player_hud_updated)
			if _game_state.has_signal("accessibility_changed"):
				_game_state.connect("accessibility_changed", _sync_accessibility)
		_sync_accessibility()
		call_deferred("_snap_grounded_deferred")

	func _snap_to_floor(space_state: PhysicsDirectSpaceState2D, world_pos: Vector2) -> Variant:
		var origin: Vector2 = world_pos + Vector2(0.0, -48.0)
		var target: Vector2 = world_pos + Vector2(0.0, 180.0)
		var query := PhysicsRayQueryParameters2D.create(origin, target, 1)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit: Dictionary = space_state.intersect_ray(query)
		if hit.is_empty():
			return null
		var hit_pos: Vector2 = hit["position"] as Vector2
		return Vector2(world_pos.x, hit_pos.y)

	func _snap_grounded_deferred() -> void:
		if _snapped:
			return
		var tree: SceneTree = get_tree()
		if tree == null:
			return
		await tree.physics_frame
		if not is_instance_valid(self):
			return
		_snapped = true
		var parent_2d: Node2D = get_parent() as Node2D
		if not is_instance_valid(parent_2d):
			return
		var space_state: PhysicsDirectSpaceState2D = parent_2d.get_world_2d().direct_space_state
		if space_state == null:
			return

		for entry: Dictionary in grounded_entries:
			var node: Node2D = entry.get("node") as Node2D
			if not is_instance_valid(node):
				continue
			var y_offset: float = float(entry.get("y_offset", 0.0))
			var free_if_ungrounded: bool = bool(entry.get("free_if_ungrounded", true))
			var snapped: Variant = _snap_to_floor(space_state, node.global_position)
			if snapped is Vector2:
				var snapped_pos: Vector2 = snapped as Vector2
				node.global_position.y = snapped_pos.y + y_offset
			elif free_if_ungrounded:
				node.queue_free()

	func _process(delta: float) -> void:
		_time += delta
		var calm: bool = _is_reduced_flashes()

		for item: Dictionary in torch_lights:
			var light: PointLight2D = item.get("light") as PointLight2D
			if not is_instance_valid(light):
				continue
			var base_e: float = float(item.get("energy", 1.0))
			var phase: float = float(item.get("phase", 0.0))
			var amp: float = float(item.get("amp", 1.0))
			if calm:
				light.energy = base_e
			else:
				var flick: float = (sin(_time * 6.8 + phase) * 0.08 + sin(_time * 12.9 + phase * 1.5) * 0.05) * amp
				light.energy = maxf(0.28, base_e + flick)

		if is_instance_valid(ambient_emitter):
			ambient_emitter.global_position = _get_focus_position() + Vector2(0.0, -24.0)

		if is_instance_valid(vignette_material):
			if is_instance_valid(player_ref) and "health" in player_ref:
				var hp: int = int(player_ref.get("health"))
				_low_health_target = 1.0 if hp == 1 else 0.0
			_low_health_current = lerpf(_low_health_current, _low_health_target, minf(1.0, delta * 5.0))
			vignette_material.set_shader_parameter("low_health_pulse", _low_health_current)

		if is_instance_valid(player_ref):
			var ppos: Vector2 = player_ref.global_position
			for h: Dictionary in hint_entries:
				var lbl: Control = h.get("label") as Control
				if not is_instance_valid(lbl):
					continue
				var anchor: Vector2 = h.get("pos", Vector2.ZERO) as Vector2
				var dist: float = ppos.distance_to(anchor)
				var target_alpha: float = clampf(1.0 - (dist - 140.0) / 150.0, 0.0, 1.0)
				lbl.modulate.a = lerpf(lbl.modulate.a, target_alpha, minf(1.0, delta * 7.0))

	func _on_player_hud_updated(health: int, _max_health: int, _dash: float, _bat: float, _over: bool) -> void:
		_low_health_target = 1.0 if (health > 0 and health <= 1) else 0.0

	func _sync_accessibility() -> void:
		if is_instance_valid(vignette_material):
			vignette_material.set_shader_parameter(
				"reduced_motion",
				1.0 if _is_reduced_flashes() else 0.0
			)
			if is_instance_valid(_game_state) and "high_contrast_mode" in _game_state:
				var hc: bool = bool(_game_state.get("high_contrast_mode"))
				vignette_material.set_shader_parameter("vignette_strength", 0.18 if hc else 0.28)

	func _is_reduced_flashes() -> bool:
		return is_instance_valid(_game_state) and bool(_game_state.get("reduced_flashes"))

	func _get_focus_position() -> Vector2:
		var vp: Viewport = get_viewport()
		if vp != null:
			var cam: Camera2D = vp.get_camera_2d()
			if is_instance_valid(cam):
				return cam.get_screen_center_position()
		if is_instance_valid(player_ref):
			return player_ref.global_position
		return Vector2.ZERO


static func decorate(level: Node2D) -> void:
	if not is_instance_valid(level) or level.get_node_or_null("LevelDecorations") != null:
		return

	_mount_ruins_parallax_layers(level)
	PixelNormalHelper.apply_to_tilemaps(
		level,
		"res://assets/sprites/environment/Tiles_Fase2_Ruins.png",
		"res://assets/sprites/environment/Tiles_Fase2_Ruins_n.png"
	)

	var root := Node2D.new()
	root.name = "LevelDecorations"
	level.add_child(root)

	var runtime := RuinsAtmosphereRuntime.new()
	runtime.name = "RuinsAtmosphereRuntime"
	runtime.player_ref = level.get_node_or_null("Player") as Node2D
	root.add_child(runtime)

	var vp_tex: Texture2D = load(TEX_VILLAGE_PROPS_PATH) as Texture2D
	var dc_tex: Texture2D = load(TEX_DUNGEON_CASTLE_PATH) as Texture2D

	var ruin_tint := Color(0.76, 0.72, 0.94, 0.94)
	var pillar_tint := Color(0.58, 0.54, 0.80, 0.88)
	var arcane_flame := Color(0.78, 0.62, 1.55, 1.0)
	var arcane_light := Color(0.68, 0.56, 1.0, 1.0)
	var checkpoint_flame := Color(1.48, 1.16, 0.52, 1.0)
	var checkpoint_light := Color(1.0, 0.84, 0.46, 1.0)

	# 1. Floor-to-ceiling continuous columns in Act 3 — Salão dos Guardiões (2 clean framing pillars)
	if dc_tex != null:
		for px: float in [3424.0, 4048.0]:
			_add_continuous_column(root, runtime, dc_tex, DC_SLENDER_PILLAR, px, 384.0, 32.0, 1.85, pillar_tint)

		# 2. Spaced monumental landmarks (high negative space, zero clutter behind combat)
		var castle_props: Array[Dictionary] = [
			# Act 1 — Pórtico da Vigília
			{"pos": Vector2(112, 480), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.3, 2.3), "tint": ruin_tint},
			{"pos": Vector2(448, 416), "region": DC_STATUE, "scale": Vector2(1.8, 1.8), "tint": ruin_tint},
			{"pos": Vector2(1500, 448), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.2, 2.2), "tint": ruin_tint},

			# Act 2 — Colunata Quebrada
			{"pos": Vector2(2020, 416), "region": DC_OBELISK, "scale": Vector2(1.85, 1.85), "tint": ruin_tint},
			{"pos": Vector2(2576, 320), "region": DC_STATUE, "scale": Vector2(1.8, 1.8), "tint": ruin_tint},
			{"pos": Vector2(3120, 384), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.25, 2.25), "tint": ruin_tint},

			# Act 3 — Salão dos Guardiões (single central arch, zero duplicate knight clutter)
			{"pos": Vector2(3744, 384), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.45, 2.45), "tint": Color(0.68, 0.64, 0.86, 0.78)},
			{"pos": Vector2(4336, 384), "region": DC_OBELISK, "scale": Vector2(1.8, 1.8), "tint": ruin_tint},

			# Act 4 — Ascensão ao Portal
			{"pos": Vector2(4688, 384), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.2, 2.2), "tint": ruin_tint},
			{"pos": Vector2(5824, 352), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.65, 2.65), "tint": Color(0.84, 0.78, 1.0, 0.96)},
		]
		for p: Dictionary in castle_props:
			_add_atlas_prop(root, runtime, dc_tex, p["region"] as Rect2, p["pos"] as Vector2, p["scale"] as Vector2, p["tint"] as Color)

	if vp_tex != null:
		var village_props: Array[Dictionary] = [
			{"pos": Vector2(1632, 448), "region": VP_STATUE_HOODED, "scale": Vector2(1.45, 1.45), "tint": ruin_tint},
			{"pos": Vector2(3264, 384), "region": VP_STATUE_HOODED, "scale": Vector2(1.45, 1.45), "tint": ruin_tint},
		]
		for v: Dictionary in village_props:
			_add_atlas_prop(root, runtime, vp_tex, v["region"] as Rect2, v["pos"] as Vector2, v["scale"] as Vector2, v["tint"] as Color)

		# Diegetic hint before the first Lantern-activated bridge
		_add_onboarding_sign(
			root,
			runtime,
			vp_tex,
			Vector2(1120, 480),
			"A Lanterna [RMB] desperta plataformas adormecidas",
			COLOR_ONBOARDING_IVORY
		)

	# 3. Arcane Violet Ruin Braziers + Warm Gold Checkpoint Braziers + Wall Sconces + Moonlight Shafts
	var arcane_braziers: Array[Vector2] = [
		Vector2(160, 480),
		Vector2(552, 480),
		Vector2(960, 480),
		Vector2(1840, 416),
		Vector2(2020, 416),
		Vector2(2432, 384),
		Vector2(3424, 384),
		Vector2(3640, 256),
		Vector2(4048, 384),
		Vector2(4656, 384),
		Vector2(4960, 352),
		Vector2(5584, 352),
		Vector2(5904, 352),
	]
	for i: int in range(arcane_braziers.size()):
		_add_torch(root, runtime, vp_tex, arcane_braziers[i], arcane_flame, arcane_light, 1.12, 3.0, float(i) * 1.19)

	for j: int in range(2):
		var cpos: Vector2 = Vector2(1520, 448) if j == 0 else Vector2(3152, 384)
		_add_torch(root, runtime, vp_tex, cpos, checkpoint_flame, checkpoint_light, 1.20, 3.1, float(j) * 2.11)

	# Intentional flickering wall sconces & moonlit archway light pools at key platforms, combat halls & checkpoints
	var ruins_accent_lights: Array[Dictionary] = [
		{"pos": Vector2(112, 392), "color": Color(1.0, 0.78, 0.42, 1.0), "energy": 1.05, "scale": 2.9, "amp": 1.1},
		{"pos": Vector2(300, 444), "color": Color(0.76, 0.66, 1.0, 1.0), "energy": 0.96, "scale": 2.7, "amp": 0.85},
		{"pos": Vector2(1120, 430), "color": Color(1.0, 0.74, 0.38, 1.0), "energy": 1.06, "scale": 2.8, "amp": 1.15},
		{"pos": Vector2(1520, 388), "color": Color(1.0, 0.82, 0.46, 1.0), "energy": 0.92, "scale": 3.2, "amp": 0.9},
		{"pos": Vector2(2576, 280), "color": Color(0.74, 0.62, 1.0, 1.0), "energy": 1.10, "scale": 3.1, "amp": 1.0},
		{"pos": Vector2(3152, 326), "color": Color(1.0, 0.82, 0.46, 1.0), "energy": 0.94, "scale": 3.2, "amp": 0.9},
		{"pos": Vector2(3744, 310), "color": Color(0.95, 0.72, 0.52, 1.0), "energy": 1.14, "scale": 3.4, "amp": 1.05},
		{"pos": Vector2(4336, 336), "color": Color(0.72, 0.60, 1.0, 1.0), "energy": 1.04, "scale": 3.0, "amp": 0.95},
		{"pos": Vector2(5824, 290), "color": Color(0.92, 0.82, 1.0, 1.0), "energy": 1.18, "scale": 3.5, "amp": 0.85},
	]
	for k: int in range(ruins_accent_lights.size()):
		var al: Dictionary = ruins_accent_lights[k]
		_add_accent_light(
			root,
			runtime,
			al["pos"] as Vector2,
			al["color"] as Color,
			float(al["energy"]),
			float(al["scale"]),
			float(k) * 1.43 + 0.7,
			float(al["amp"])
		)

	var ruins_moonbeam := Color(0.72, 0.68, 1.0, 1.0)
	for mb: Dictionary in [
		{"pos": Vector2(380, 320), "energy": 0.52, "scale": Vector2(1.7, 3.4), "rot": 0.18},
		{"pos": Vector2(2576, 175), "energy": 0.48, "scale": Vector2(1.7, 3.4), "rot": 0.18},
		{"pos": Vector2(3744, 115), "energy": 0.56, "scale": Vector2(1.9, 3.6), "rot": 0.16},
		{"pos": Vector2(5824, 200), "energy": 0.58, "scale": Vector2(2.0, 3.8), "rot": 0.16},
	]:
		_add_moonbeam_light(root, mb["pos"] as Vector2, ruins_moonbeam, float(mb["energy"]), mb["scale"] as Vector2, float(mb["rot"]))

	# 4. Lunar Fragment Glow Halos
	_attach_coin_halos(level)

	# 5. Lore Shrine (2/3 — strictly 1 grounded altar per stage)
	_add_lore_shrine(
		root,
		runtime,
		Vector2(300, 480),
		"lore_02",
		"As Colunas Caídas",
		"Aqui erguia-se o Pórtico da Vigília. Quando a pedra esqueceu a luz, as plataformas adormeceram à espera de um feixe que as despertasse."
	)

	# 6. Volumetric Indigo-Violet Fog Bands
	_add_fog_band(root, Vector2(0, 420), Vector2(1700, 170), Color(0.56, 0.50, 0.92, 0.22), 0.016, 2.2)
	_add_fog_band(root, Vector2(1750, 350), Vector2(1600, 180), Color(0.54, 0.48, 0.90, 0.24), -0.014, 2.4)
	_add_fog_band(root, Vector2(3400, 300), Vector2(1400, 175), Color(0.58, 0.52, 0.94, 0.22), 0.018, 2.3)
	_add_fog_band(root, Vector2(4800, 290), Vector2(1300, 170), Color(0.60, 0.54, 0.95, 0.22), -0.015, 2.3)

	# 7. Pale-Violet / Lunar Arcane Dust Motes (2px pixel squares, low alpha, peaceful drift) & Vignette
	runtime.ambient_emitter = _create_ambient_particles(
		root,
		42,
		Color(0.84, 0.78, 1.0, 0.48),
		Vector2(4.0, -6.0),
		6.0,
		16.0,
		1.5
	)
	runtime.vignette_material = _mount_vignette(level, Color(0.06, 0.04, 0.14, 1.0), 0.28)


# ==============================================================================
# INTERNAL HELPERS
# ==============================================================================

static func _mount_ruins_parallax_layers(level: Node2D) -> void:
	var bg_container: Node = level.get_node_or_null("ParallaxBackground")
	if not is_instance_valid(bg_container):
		bg_container = level
	if bg_container.get_node_or_null("ParallaxRuinsMidArches") != null:
		return

	# Keep existing approved Fase 2 sky intact (z_index = -12) and add 2 intermediate architectural layers
	var layer_specs: Array[Dictionary] = [
		{
			"name": "ParallaxRuinsMidArches",
			"path": TEX_MID_ARCHES_PATH,
			"z": -10,
			"scroll": Vector2(0.34, 0.08),
			"tint": Color(0.55, 0.58, 0.85, 0.42),
		},
		{
			"name": "ParallaxRuinsNearPillars",
			"path": TEX_NEAR_PILLARS_PATH,
			"z": -8,
			"scroll": Vector2(0.58, 0.12),
			"tint": Color(0.40, 0.42, 0.68, 0.50),
		},
	]
	for spec: Dictionary in layer_specs:
		var tex: Texture2D = load(String(spec["path"])) as Texture2D
		if tex == null:
			continue
		var layer := Parallax2D.new()
		layer.name = String(spec["name"])
		layer.z_index = int(spec["z"])
		layer.scroll_scale = spec["scroll"] as Vector2
		layer.repeat_size = Vector2(1344.0, 0.0)
		layer.repeat_times = 4

		var spr := Sprite2D.new()
		spr.name = "LayerSprite"
		spr.texture = tex
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.centered = false
		spr.position = Vector2(-200.0, -40.0)
		spr.scale = Vector2(2.1, 2.1)
		spr.modulate = spec["tint"] as Color
		layer.add_child(spr)
		bg_container.add_child(layer)


static func _add_accent_light(
	root: Node2D,
	runtime: RuinsAtmosphereRuntime,
	pos: Vector2,
	light_color: Color,
	light_energy: float,
	light_scale: float,
	phase: float,
	flicker_amp: float = 1.0
) -> PointLight2D:
	var light := PointLight2D.new()
	light.name = "RuinsAccentLight"
	light.position = pos
	light.texture = _get_radial_light_texture(root, 128)
	light.color = light_color
	light.energy = light_energy
	light.texture_scale = light_scale
	light.range_z_min = -4
	light.range_z_max = 6
	light.shadow_enabled = false
	root.add_child(light)
	runtime.torch_lights.append({
		"light": light,
		"energy": light_energy,
		"phase": phase,
		"amp": flicker_amp,
	})
	return light


static func _get_pixel_square_texture(size: int = 2) -> Texture2D:
	if _cached_pixel_tex != null:
		return _cached_pixel_tex
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_cached_pixel_tex = ImageTexture.create_from_image(img)
	return _cached_pixel_tex


static func _get_radial_light_texture(context_node: Node, size: int = 128) -> Texture2D:
	var fx: Node = context_node.get_node_or_null("/root/EffectsManager")
	if is_instance_valid(fx) and fx.has_method("get_radial_light_texture"):
		var tex: Texture2D = fx.call("get_radial_light_texture", size) as Texture2D
		if tex != null:
			return tex
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	grad.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	var fallback := GradientTexture2D.new()
	fallback.gradient = grad
	fallback.width = size
	fallback.height = size
	fallback.fill = GradientTexture2D.FILL_RADIAL
	fallback.fill_from = Vector2(0.5, 0.5)
	fallback.fill_to = Vector2(0.5, 0.0)
	return fallback


static func _add_continuous_column(
	root: Node2D,
	runtime: RuinsAtmosphereRuntime,
	tex: Texture2D,
	region: Rect2,
	x_pos: float,
	floor_y: float,
	ceiling_y: float,
	col_scale: float,
	tint: Color
) -> void:
	var seg_h: float = region.size.y * col_scale
	if seg_h <= 1.0:
		return
	var holder := Node2D.new()
	holder.name = "GroundedColumn"
	holder.position = Vector2(x_pos, floor_y)
	holder.z_index = -1
	root.add_child(holder)

	var local_y: float = 0.0
	var max_height: float = maxf(seg_h, floor_y - ceiling_y)
	var guard: int = 0
	while -local_y < max_height and guard < 16:
		guard += 1
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.region_enabled = true
		spr.region_rect = region
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.offset = Vector2(0.0, -region.size.y * 0.5)
		spr.position = Vector2(0.0, local_y)
		spr.scale = Vector2(col_scale, col_scale)
		spr.modulate = tint
		holder.add_child(spr)
		local_y -= seg_h - 4.0

	ContactShadow.attach_static(holder, clampf(region.size.x * col_scale * 0.9, 32.0, 96.0), 10.0, Vector2(0.0, 0.0), 0.52)

	runtime.grounded_entries.append({
		"node": holder,
		"y_offset": 1.0,
		"free_if_ungrounded": true,
	})


static func _add_moonbeam_light(
	root: Node2D,
	pos: Vector2,
	beam_color: Color,
	beam_energy: float,
	beam_scale: Vector2,
	beam_rotation: float = 0.18
) -> PointLight2D:
	var beam := PointLight2D.new()
	beam.name = "MoonbeamLight"
	beam.position = pos
	beam.rotation = beam_rotation
	beam.scale = beam_scale
	beam.texture = _get_radial_light_texture(root, 128)
	beam.color = beam_color
	beam.energy = beam_energy
	beam.range_z_min = -4
	beam.range_z_max = 6
	beam.shadow_enabled = false
	root.add_child(beam)
	return beam


static func _add_atlas_prop(
	root: Node2D,
	runtime: RuinsAtmosphereRuntime,
	tex: Texture2D,
	region: Rect2,
	pos: Vector2,
	scale_vec: Vector2,
	tint: Color
) -> Sprite2D:
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.region_enabled = true
	spr.region_rect = region
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.offset = Vector2(0.0, -region.size.y * 0.5)
	spr.position = pos
	spr.scale = scale_vec
	spr.modulate = tint
	spr.z_index = -1
	root.add_child(spr)

	var shadow_w: float = clampf(region.size.x * 0.85, 22.0, 110.0)
	var shadow_h: float = 10.0 / maxf(scale_vec.y, 0.5)
	ContactShadow.attach_static(spr, shadow_w, shadow_h, Vector2(0.0, 0.0), 0.52)

	runtime.grounded_entries.append({
		"node": spr,
		"y_offset": 1.0,
		"free_if_ungrounded": true,
	})
	return spr


static func _get_torch_sprite_frames() -> SpriteFrames:
	if _cached_torch_frames != null:
		return _cached_torch_frames
	var frames := SpriteFrames.new()
	frames.add_animation("burn")
	frames.set_animation_loop("burn", true)
	frames.set_animation_speed("burn", 14.0)
	var sheet: Texture2D = load(TEX_TORCH_FLAME_PATH) as Texture2D
	if sheet != null:
		# TX FX Torch Flame.png is 128x128 arranged in a 6x6 cell grid (21x21 cells).
		# Rows 1..4 contain the continuous lively burning loop (24 frames).
		for row: int in range(1, 5):
			for col: int in range(6):
				var atlas := AtlasTexture.new()
				atlas.atlas = sheet
				atlas.region = Rect2(float(col * 21), float(row * 21 + 2), 21.0, 21.0)
				frames.add_frame("burn", atlas)
	_cached_torch_frames = frames
	return frames


static func _add_torch(
	root: Node2D,
	runtime: RuinsAtmosphereRuntime,
	vp_tex: Texture2D,
	pos: Vector2,
	flame_tint: Color,
	light_color: Color,
	light_energy: float,
	light_scale: float,
	phase: float
) -> void:
	var holder := Node2D.new()
	holder.position = pos
	holder.z_index = -1
	root.add_child(holder)

	if vp_tex != null:
		var brazier := Sprite2D.new()
		brazier.texture = vp_tex
		brazier.region_enabled = true
		brazier.region_rect = VP_BRAZIER
		brazier.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		brazier.offset = Vector2(0.0, -VP_BRAZIER.size.y * 0.5)
		brazier.scale = Vector2(1.18, 1.18)
		brazier.modulate = Color(0.84, 0.80, 0.96, 1.0)
		holder.add_child(brazier)

	ContactShadow.attach_static(holder, 46.0, 10.0, Vector2(0.0, 0.0), 0.52)

	var flame := AnimatedSprite2D.new()
	flame.sprite_frames = _get_torch_sprite_frames()
	flame.animation = "burn"
	flame.frame = int(phase * 5.0) % 24
	flame.play("burn")
	flame.position = Vector2(0.0, -35.0)
	flame.scale = Vector2(1.8, 2.0)
	flame.modulate = flame_tint
	flame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	holder.add_child(flame)

	var light := PointLight2D.new()
	light.color = light_color
	light.energy = light_energy
	light.texture = _get_radial_light_texture(root, 128)
	light.texture_scale = light_scale
	light.position = Vector2(0.0, -40.0)
	light.range_z_min = -4
	light.range_z_max = 6
	light.shadow_enabled = false
	holder.add_child(light)

	runtime.torch_lights.append({
		"light": light,
		"energy": light_energy,
		"phase": phase,
	})
	runtime.grounded_entries.append({
		"node": holder,
		"y_offset": 2.0,
		"search_up": 48.0,
		"search_down": 120.0,
	})


static func _attach_coin_halos(level: Node2D) -> void:
	var coin_group: Node = level.get_node_or_null("Coin")
	if coin_group == null:
		return
	var light_tex: Texture2D = _get_radial_light_texture(level, 64)
	for child: Node in coin_group.get_children():
		if not (child is Node2D):
			continue
		if child.get_node_or_null("LunarHalo") != null:
			continue
		var halo := PointLight2D.new()
		halo.name = "LunarHalo"
		halo.color = Color(0.76, 0.72, 1.0, 1.0)
		halo.energy = 0.62
		halo.texture = light_tex
		halo.texture_scale = 0.85
		halo.range_z_min = -2
		halo.range_z_max = 4
		halo.shadow_enabled = false
		child.add_child(halo)


static func _add_lore_shrine(
	root: Node2D,
	runtime: RuinsAtmosphereRuntime,
	pos: Vector2,
	id: String,
	title: String,
	body: String
) -> void:
	var shrine := LoreShrine.new()
	shrine.name = "LoreShrine_%s" % id
	shrine.position = pos
	shrine.z_index = 0
	shrine.lore_id = id
	shrine.lore_title = title
	shrine.lore_text = body
	root.add_child(shrine)
	runtime.grounded_entries.append({
		"node": shrine,
		"y_offset": 0.0,
		"free_if_ungrounded": false,
	})


static func _get_onboarding_font() -> Font:
	if _cached_onboarding_font == null and ResourceLoader.exists(FONT_ONBOARDING_PATH):
		_cached_onboarding_font = load(FONT_ONBOARDING_PATH) as Font
	return _cached_onboarding_font


static func _add_onboarding_sign(
	root: Node2D,
	runtime: RuinsAtmosphereRuntime,
	vp_tex: Texture2D,
	pos: Vector2,
	text: String,
	accent: Color
) -> void:
	var holder := Node2D.new()
	holder.position = pos
	holder.z_index = -1
	root.add_child(holder)

	if vp_tex != null:
		var post := Sprite2D.new()
		post.texture = vp_tex
		post.region_enabled = true
		post.region_rect = VP_SIGNPOST_DOUBLE
		post.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		post.offset = Vector2(0.0, -VP_SIGNPOST_DOUBLE.size.y * 0.5)
		post.scale = Vector2(1.2, 1.2)
		post.modulate = Color(0.84, 0.80, 0.94, 0.95)
		holder.add_child(post)

	ContactShadow.attach_static(holder, 34.0, 10.0, Vector2(0.0, 0.0), 0.52)

	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.position = Vector2(-175.0, -96.0)
	lbl.size = Vector2(350.0, 28.0)
	lbl.z_index = 2
	var font: Font = _get_onboarding_font()
	if font != null:
		lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", accent)
	lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.02, 0.05, 0.94))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.modulate.a = 0.0
	holder.add_child(lbl)

	runtime.hint_entries.append({
		"label": lbl,
		"pos": pos,
	})
	runtime.grounded_entries.append({
		"node": holder,
		"y_offset": 2.0,
		"search_up": 48.0,
		"search_down": 120.0,
	})


static func _add_fog_band(
	root: Node2D,
	pos: Vector2,
	size: Vector2,
	tint: Color,
	speed: float,
	scale_val: float
) -> void:
	var fog_shader: Shader = load(FOG_SHADER_PATH) as Shader
	if fog_shader == null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = fog_shader
	mat.set_shader_parameter("fog_color", tint)
	mat.set_shader_parameter("speed", speed)
	mat.set_shader_parameter("scale", scale_val)
	mat.set_shader_parameter("density", 1.0)
	mat.set_shader_parameter("softness", 0.50)

	var rect := ColorRect.new()
	rect.position = pos
	rect.size = size
	rect.color = Color(1, 1, 1, 1)
	rect.material = mat
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.z_index = -1
	root.add_child(rect)


static func _create_ambient_particles(
	root: Node2D,
	amount: int,
	color: Color,
	gravity: Vector2,
	vel_min: float,
	vel_max: float,
	scale_max: float
) -> CPUParticles2D:
	var emitter := CPUParticles2D.new()
	emitter.name = "LunarArcaneDustMotes"
	emitter.z_index = 2
	emitter.texture = _get_pixel_square_texture(2)
	emitter.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	emitter.amount = amount
	emitter.lifetime = 6.0
	emitter.preprocess = 2.5
	emitter.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	emitter.emission_rect_extents = Vector2(620.0, 310.0)
	emitter.direction = Vector2(0.2, -1.0).normalized()
	emitter.spread = 110.0
	emitter.gravity = gravity
	emitter.initial_velocity_min = vel_min
	emitter.initial_velocity_max = vel_max
	emitter.scale_amount_min = 1.0
	emitter.scale_amount_max = scale_max
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(color.r, color.g, color.b, 0.0),
		Color(color.r, color.g, color.b, color.a),
		Color(color.r, color.g, color.b, color.a * 0.72),
		Color(color.r, color.g, color.b, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.28, 0.72, 1.0])
	emitter.color_ramp = grad
	root.add_child(emitter)
	return emitter


static func _mount_vignette(level: Node2D, tint: Color, strength: float) -> ShaderMaterial:
	var shader: Shader = load(VIGNETTE_SHADER_PATH) as Shader
	if shader == null:
		return null

	var gs: Node = level.get_node_or_null("/root/GameState")
	var reduced: bool = is_instance_valid(gs) and "reduced_flashes" in gs and bool(gs.get("reduced_flashes"))

	var canvas := CanvasLayer.new()
	canvas.name = "AtmosphericVignetteLayer"
	canvas.layer = 5
	level.add_child(canvas)

	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("biome_tint", tint)
	mat.set_shader_parameter("vignette_strength", strength)
	mat.set_shader_parameter("vignette_radius", 0.78)
	mat.set_shader_parameter("vignette_softness", 0.52)
	mat.set_shader_parameter("low_health_pulse", 0.0)
	mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)

	var rect := ColorRect.new()
	rect.name = "VignetteRect"
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.color = Color.WHITE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = mat
	canvas.add_child(rect)
	return mat
