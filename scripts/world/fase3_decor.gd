class_name Fase3Decor
extends Node

## Dedicated monumental architectural, lighting, atmospheric, and narrative
## decorator for Fase III — Santuário do Véu.
##
## Every structural prop is either raycast-snapped onto solid cathedral stone
## or stacked continuously from floor to vaulted ceiling (zero floating props).
## All decorative nodes live behind gameplay (z_index = -1) with zero colliders
## so platform readability and combat hitboxes remain 100% unobstructed.

const TEX_TORCH_FLAME_PATH: String = "res://assets/sprites/environment/TX FX Torch Flame.png"
const TEX_VILLAGE_PROPS_PATH: String = "res://assets/sprites/environment/Village Props.png"
const TEX_DUNGEON_CASTLE_PATH: String = "res://assets/sprites/environment/DungeonCastle.png"
const FOG_SHADER_PATH: String = "res://shaders/fog.gdshader"
const VIGNETTE_SHADER_PATH: String = "res://shaders/vignette_atmosphere.gdshader"
const TEX_BG_SKY_PATH: String = "res://assets/backgrounds/Background-fase3/sanctuary_sky.png"
const TEX_BG_CATHEDRAL_PATH: String = "res://assets/backgrounds/Background-fase3/sanctuary_cathedral.png"
const TEX_BG_MID_ARCHES_PATH: String = "res://assets/backgrounds/Background-fase3/sanctuary_mid_arches.png"
const TEX_BG_NEAR_PILLARS_PATH: String = "res://assets/backgrounds/Background-fase3/sanctuary_near_pillars.png"
const FONT_ONBOARDING_PATH: String = "res://assets/fonts/BradleyGratis.ttf"
const COLOR_ONBOARDING_IVORY := Color(0.92, 0.86, 0.76, 0.94)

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
const DC_DEAD_TREE_A := Rect2(200, 88, 68, 77)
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


## Lightweight runtime controller for torch flicker, proximity onboarding hints,
## camera-following sanctuary embers, low-health vignette pulse, and floor snapping.
class SanctuaryAtmosphereRuntime extends Node:
	var grounded_entries: Array[Dictionary] = []
	var torch_lights: Array[Dictionary] = []
	var hint_entries: Array[Dictionary] = []
	var ambient_emitter: CPUParticles2D = null
	var ash_emitter: CPUParticles2D = null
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
				var flick: float = (sin(_time * 7.1 + phase) * 0.08 + sin(_time * 13.3 + phase * 1.6) * 0.05) * amp
				light.energy = maxf(0.28, base_e + flick)

		var focus: Vector2 = _get_focus_position() + Vector2(0.0, -24.0)
		if is_instance_valid(ambient_emitter):
			ambient_emitter.global_position = focus
		if is_instance_valid(ash_emitter):
			ash_emitter.global_position = focus

		if not hint_entries.is_empty() and is_instance_valid(player_ref):
			for h: Dictionary in hint_entries:
				var holder: CanvasItem = h.get("node") as CanvasItem
				if not is_instance_valid(holder):
					continue
				var anchor: Vector2 = h.get("anchor", Vector2.ZERO) as Vector2
				var dist: float = player_ref.global_position.distance_to(anchor)
				var target_alpha: float = clampf(1.0 - (dist - 190.0) / 180.0, 0.0, 1.0)
				holder.modulate.a = lerpf(holder.modulate.a, target_alpha, minf(1.0, delta * 6.0))

		if is_instance_valid(vignette_material):
			if is_instance_valid(player_ref) and "health" in player_ref:
				var hp: int = int(player_ref.get("health"))
				_low_health_target = 1.0 if hp == 1 else 0.0
			_low_health_current = lerpf(_low_health_current, _low_health_target, minf(1.0, delta * 5.0))
			vignette_material.set_shader_parameter("low_health_pulse", _low_health_current)

	func _on_player_hud_updated(health: int, _max_health: int, _dash: float, _bat: float, _over: bool) -> void:
		_low_health_target = 1.0 if health == 1 else 0.0

	func _sync_accessibility() -> void:
		if is_instance_valid(vignette_material):
			vignette_material.set_shader_parameter(
				"reduced_motion",
				1.0 if _is_reduced_flashes() else 0.0
			)

	func _is_reduced_flashes() -> bool:
		if is_instance_valid(_game_state) and "reduced_flashes" in _game_state:
			return bool(_game_state.get("reduced_flashes"))
		return false

	func _get_focus_position() -> Vector2:
		var vp: Viewport = get_viewport()
		if vp != null:
			var cam: Camera2D = vp.get_camera_2d()
			if is_instance_valid(cam):
				return cam.get_screen_center_position()
		if is_instance_valid(player_ref):
			return player_ref.global_position
		return Vector2.ZERO


# ==============================================================================
# PUBLIC ENTRY POINT
# ==============================================================================

static func decorate(level: Node2D) -> void:
	if not is_instance_valid(level) or level.get_node_or_null("LevelDecorations") != null:
		return

	_mount_sanctuary_parallax_bg(level)
	PixelNormalHelper.apply_to_tilemaps(
		level,
		"res://assets/sprites/environment/Tiles_Fase3_Sanctuary.png",
		"res://assets/sprites/environment/Tiles_Fase3_Sanctuary_n.png"
	)

	var root := Node2D.new()
	root.name = "LevelDecorations"
	level.add_child(root)

	var runtime := SanctuaryAtmosphereRuntime.new()
	runtime.name = "SanctuaryAtmosphereRuntime"
	runtime.player_ref = level.get_node_or_null("Player") as Node2D
	root.add_child(runtime)

	var vp_tex: Texture2D = load(TEX_VILLAGE_PROPS_PATH) as Texture2D
	var dc_tex: Texture2D = load(TEX_DUNGEON_CASTLE_PATH) as Texture2D

	# Cohesive Crimson-Obsidian Sanctuary Palette
	var stone_tint := Color(0.80, 0.64, 0.72, 0.94)
	var pillar_tint := Color(0.60, 0.46, 0.56, 0.88)
	var arena_monument_tint := Color(0.56, 0.40, 0.50, 0.82)
	var crimson_flame := Color(1.62, 0.50, 0.32, 1.0)
	var crimson_light := Color(1.0, 0.46, 0.32, 1.0)
	var chapel_gold_flame := Color(1.58, 1.12, 0.44, 1.0)
	var chapel_gold_light := Color(1.0, 0.80, 0.40, 1.0)

	# ==========================================================================
	# 1. FLOOR-TO-CEILING CONTINUOUS CATHEDRAL PILLARS (CLEAN, SPACED FRAMING)
	# ==========================================================================
	if dc_tex != null:
		# Act 2 — Nave do Santuário (2 spaced columns framing the elevated gallery)
		for px: float in [1360.0, 1824.0]:
			_add_continuous_column(root, runtime, dc_tex, DC_SLENDER_PILLAR, px, 512.0, 64.0, 1.85, pillar_tint)

		# Act 2 — Capela Pré-Boss (2 columns framing the chapel)
		for cx: float in [1956.0, 2248.0]:
			_add_continuous_column(root, runtime, dc_tex, DC_THICK_COLUMN, cx, 512.0, 64.0, 1.95, Color(0.68, 0.56, 0.64, 0.84))

		# Act 3 — Catedral do Guardião (2 outer columns only, keeping center open for Boss + Blood Moon)
		for ax: float in [2496.0, 3712.0]:
			_add_continuous_column(root, runtime, dc_tex, DC_THICK_COLUMN, ax, 480.0, 64.0, 2.1, Color(0.56, 0.42, 0.52, 0.72))

		# ======================================================================
		# 2. KEY MONUMENTAL LANDMARKS (HIGH NEGATIVE SPACE, ZERO CLUTTER)
		# ======================================================================
		var grounded_castle_props: Array[Dictionary] = [
			# Act 1 — Ponte dos Peregrinos (spawn arch + pier obelisk + balcony statue)
			{"pos": Vector2(108, 448), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.3, 2.3), "tint": stone_tint},
			{"pos": Vector2(656, 448), "region": DC_OBELISK, "scale": Vector2(1.85, 1.85), "tint": stone_tint},
			{"pos": Vector2(720, 320), "region": DC_STATUE, "scale": Vector2(1.75, 1.75), "tint": stone_tint},

			# Act 2 — Nave Entry Arch & Monumental Boss Threshold Arch
			{"pos": Vector2(1184, 448), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.4, 2.4), "tint": stone_tint},
			{"pos": Vector2(2320, 480), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.75, 2.85), "tint": Color(0.86, 0.68, 0.74, 0.94)},

			# Act 3 — Boss Cathedral Single Subtle Central Altar Arch
			{"pos": Vector2(3104, 480), "region": DC_GOTHIC_ARCH, "scale": Vector2(3.0, 3.0), "tint": Color(0.56, 0.40, 0.50, 0.62)},
		]
		for p: Dictionary in grounded_castle_props:
			_add_atlas_prop(
				root,
				runtime,
				dc_tex,
				p["region"] as Rect2,
				p["pos"] as Vector2,
				p["scale"] as Vector2,
				p["tint"] as Color
			)

	if vp_tex != null:
		# Capela Pré-Boss hooded statues framing PreBossCheckpoint (x = 2048)
		var village_sanctuary_props: Array[Dictionary] = [
			{"pos": Vector2(2004, 512), "region": VP_STATUE_HOODED, "scale": Vector2(1.45, 1.45), "tint": Color(0.86, 0.76, 0.78, 0.92)},
			{"pos": Vector2(2092, 512), "region": VP_STATUE_HOODED, "scale": Vector2(1.45, 1.45), "tint": Color(0.86, 0.76, 0.78, 0.92)},
		]
		for v: Dictionary in village_sanctuary_props:
			_add_atlas_prop(
				root,
				runtime,
				vp_tex,
				v["region"] as Rect2,
				v["pos"] as Vector2,
				v["scale"] as Vector2,
				v["tint"] as Color
			)

		# Subtle diegetic hint before the Lantern Bridge chasm
		_add_onboarding_sign(
			root,
			runtime,
			vp_tex,
			Vector2(864, 448),
			"Ilumine a ponte rúnica [RMB] para atravessar",
			COLOR_ONBOARDING_IVORY
		)

	# ==========================================================================
	# 3. SPACED ANIMATED BRAZIERS (CRIMSON + GOLD CHAPEL) + MOONLIGHT SHAFTS
	# ==========================================================================
	var crimson_braziers: Array[Dictionary] = [
		# Act 1 — Ponte dos Peregrinos (2 braziers)
		{"pos": Vector2(140, 448), "energy": 1.12, "scale": 2.8},
		{"pos": Vector2(568, 448), "energy": 1.10, "scale": 2.8},
		# Act 2 — Nave do Santuário (3 braziers)
		{"pos": Vector2(1408, 512), "energy": 1.12, "scale": 2.9},
		{"pos": Vector2(1496, 352), "energy": 1.10, "scale": 2.7},
		{"pos": Vector2(1792, 512), "energy": 1.12, "scale": 2.9},
		# Act 3 — Catedral do Guardião (4 spaced grand braziers on firm floor)
		{"pos": Vector2(2528, 480), "energy": 1.25, "scale": 3.5},
		{"pos": Vector2(2928, 480), "energy": 1.22, "scale": 3.6},
		{"pos": Vector2(3280, 480), "energy": 1.22, "scale": 3.6},
		{"pos": Vector2(3680, 480), "energy": 1.25, "scale": 3.5},
	]
	for i: int in range(crimson_braziers.size()):
		var b: Dictionary = crimson_braziers[i]
		_add_torch(
			root,
			runtime,
			vp_tex,
			b["pos"] as Vector2,
			crimson_flame,
			crimson_light,
			float(b["energy"]),
			float(b["scale"]),
			float(i) * 1.17
		)

	# Capela Pré-Boss: 2 Sacred Golden Braziers framing PreBossCheckpoint (x = 2048)
	var chapel_braziers: Array[Vector2] = [
		Vector2(1976, 512),
		Vector2(2120, 512),
	]
	for j: int in range(chapel_braziers.size()):
		_add_torch(
			root,
			runtime,
			vp_tex,
			chapel_braziers[j],
			chapel_gold_flame,
			chapel_gold_light,
			1.24,
			3.2,
			float(j) * 2.13
		)

	# Intentional flickering warm crimson-amber braziers, altar candle glows & stained-glass moonlight pools
	var sanctuary_accent_lights: Array[Dictionary] = [
		{"pos": Vector2(316, 412), "color": Color(1.0, 0.76, 0.42, 1.0), "energy": 1.08, "scale": 2.8, "amp": 1.1},
		{"pos": Vector2(720, 276), "color": Color(1.0, 0.56, 0.34, 1.0), "energy": 1.06, "scale": 2.9, "amp": 1.15},
		{"pos": Vector2(1184, 340), "color": Color(1.0, 0.62, 0.72, 1.0), "energy": 0.86, "scale": 3.2, "amp": 0.75},
		{"pos": Vector2(1600, 252), "color": Color(1.0, 0.78, 0.44, 1.0), "energy": 1.12, "scale": 3.0, "amp": 1.1},
		{"pos": Vector2(2048, 456), "color": Color(1.0, 0.84, 0.48, 1.0), "energy": 1.22, "scale": 3.4, "amp": 0.95},
		{"pos": Vector2(2320, 392), "color": Color(1.0, 0.54, 0.32, 1.0), "energy": 1.18, "scale": 3.4, "amp": 1.2},
		{"pos": Vector2(2760, 290), "color": Color(1.0, 0.66, 0.76, 1.0), "energy": 0.82, "scale": 3.3, "amp": 0.75},
		{"pos": Vector2(3104, 416), "color": Color(1.0, 0.60, 0.36, 1.0), "energy": 1.24, "scale": 3.8, "amp": 1.15},
		{"pos": Vector2(3460, 290), "color": Color(1.0, 0.66, 0.76, 1.0), "energy": 0.82, "scale": 3.3, "amp": 0.75},
	]
	for k: int in range(sanctuary_accent_lights.size()):
		var al: Dictionary = sanctuary_accent_lights[k]
		_add_accent_light(
			root,
			runtime,
			al["pos"] as Vector2,
			al["color"] as Color,
			float(al["energy"]),
			float(al["scale"]),
			float(k) * 1.37 + 0.5,
			float(al["amp"])
		)

	var sanctuary_moonbeam := Color(1.0, 0.70, 0.78, 1.0)
	for mb: Dictionary in [
		{"pos": Vector2(316, 290), "energy": 0.52, "scale": Vector2(1.7, 3.4), "rot": 0.16},
		{"pos": Vector2(1584, 200), "energy": 0.56, "scale": Vector2(1.8, 3.5), "rot": 0.16},
		{"pos": Vector2(2048, 345), "energy": 0.58, "scale": Vector2(1.9, 3.6), "rot": 0.14},
		{"pos": Vector2(3104, 300), "energy": 0.62, "scale": Vector2(2.4, 4.0), "rot": 0.12},
	]:
		_add_moonbeam_light(root, mb["pos"] as Vector2, sanctuary_moonbeam, float(mb["energy"]), mb["scale"] as Vector2, float(mb["rot"]))

	# ==========================================================================
	# 4. LUNAR FRAGMENT GLOW HALOS (ENHANCE READABILITY OF COLLECTIBLES)
	# ==========================================================================
	_attach_coin_halos(level)

	# ==========================================================================
	# 5. LORE SHRINE (3/3 — STRICTLY 1 GROUNDED ALTAR PER STAGE)
	# ==========================================================================
	_add_lore_shrine(
		root,
		runtime,
		Vector2(316, 448),
		"lore_03",
		"O Pacto do Guardião",
		"O Primeiro Ceifador selou seu juramento com sangue de eclipse: manter a noite eterna até que uma luz digna rompesse o Véu."
	)

	# ==========================================================================
	# 6. VOLUMETRIC CRIMSON SANCTUARY FOG BANDS (shaders/fog.gdshader)
	# ==========================================================================
	_add_fog_band(root, Vector2(320, 468), Vector2(880, 170), Color(0.76, 0.24, 0.36, 0.24), 0.017, 2.2)
	_add_fog_band(root, Vector2(1160, 412), Vector2(1210, 165), Color(0.72, 0.26, 0.40, 0.20), -0.015, 2.4)
	_add_fog_band(root, Vector2(2368, 388), Vector2(1472, 160), Color(0.80, 0.24, 0.38, 0.24), 0.020, 2.6)

	# ==========================================================================
	# 7. RISING CRIMSON-GOLD EMBERS (ADDITIVE) + DARK ASH MOTES & VIGNETTE
	# ==========================================================================
	runtime.ambient_emitter = _create_ambient_particles(
		root,
		"SanctuaryEmbers",
		36,
		Color(1.0, 0.62, 0.26, 0.78),
		Color(0.92, 0.24, 0.20, 0.56),
		Vector2(10.0, -24.0),
		12.0,
		28.0,
		1.5,
		true
	)
	runtime.ash_emitter = _create_ambient_particles(
		root,
		"SanctuaryAshMotes",
		28,
		Color(0.32, 0.22, 0.28, 0.46),
		Color(0.18, 0.12, 0.16, 0.34),
		Vector2(14.0, -8.0),
		6.0,
		16.0,
		1.5,
		false
	)
	runtime.vignette_material = _mount_vignette(level, Color(0.14, 0.03, 0.06, 1.0), 0.28)


# ==============================================================================
# INTERNAL HELPERS
# ==============================================================================

static func _mount_sanctuary_parallax_bg(level: Node2D) -> void:
	if level.get_node_or_null("SanctuaryParallaxBG") != null:
		return

	# Hide legacy single-layer Node2D ParallaxBackground in Fase3.tscn so the new 4-layer BG shines cleanly
	var legacy_bg: Node2D = level.get_node_or_null("ParallaxBackground") as Node2D
	if is_instance_valid(legacy_bg):
		legacy_bg.visible = false

	var pbg := ParallaxBackground.new()
	pbg.name = "SanctuaryParallaxBG"
	pbg.layer = -10
	pbg.scroll_ignore_camera_zoom = true

	var layer_specs: Array[Dictionary] = [
		{
			"name": "Layer1_Sky",
			"path": TEX_BG_SKY_PATH,
			"motion_scale": Vector2(0.05, 0.02),
			"tint": Color(0.96, 0.92, 0.94, 1.0),
		},
		{
			"name": "Layer2_Cathedral",
			"path": TEX_BG_CATHEDRAL_PATH,
			"motion_scale": Vector2(0.18, 0.05),
			"tint": Color(0.94, 0.84, 0.90, 0.45),
		},
		{
			"name": "Layer3_MidArches",
			"path": TEX_BG_MID_ARCHES_PATH,
			"motion_scale": Vector2(0.36, 0.08),
			"tint": Color(0.96, 0.90, 0.94, 0.88),
		},
		{
			"name": "Layer4_NearPillars",
			"path": TEX_BG_NEAR_PILLARS_PATH,
			"motion_scale": Vector2(0.60, 0.12),
			"tint": Color(0.94, 0.88, 0.92, 0.92),
		},
	]

	for spec: Dictionary in layer_specs:
		var tex: Texture2D = load(String(spec["path"])) as Texture2D
		if tex == null:
			continue
		var layer := ParallaxLayer.new()
		layer.name = String(spec["name"])
		layer.motion_scale = spec["motion_scale"] as Vector2
		layer.motion_mirroring = Vector2(1280.0, 0.0)

		var spr := Sprite2D.new()
		spr.name = "LayerSprite"
		spr.texture = tex
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.centered = false
		spr.position = Vector2(0.0, -36.0)
		spr.scale = Vector2(2.0, 2.0)
		spr.modulate = spec["tint"] as Color
		layer.add_child(spr)
		pbg.add_child(layer)

	level.add_child(pbg)


static func _add_accent_light(
	parent: Node2D,
	runtime: SanctuaryAtmosphereRuntime,
	pos: Vector2,
	light_color: Color,
	light_energy: float,
	light_scale: float,
	phase: float,
	flicker_amp: float = 1.0
) -> PointLight2D:
	var light := PointLight2D.new()
	light.name = "SanctuaryAccentLight"
	light.position = pos
	light.texture = _get_radial_light_texture(parent, 128)
	light.color = light_color
	light.energy = light_energy
	light.texture_scale = light_scale
	light.range_z_min = -4
	light.range_z_max = 6
	light.shadow_enabled = false
	parent.add_child(light)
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


static func _get_autoload(context_node: Node, autoload_name: String) -> Node:
	if not is_instance_valid(context_node):
		return null
	return context_node.get_node_or_null("/root/" + autoload_name)


static func _get_radial_light_texture(context_node: Node, size: int = 128) -> Texture2D:
	var fx: Node = _get_autoload(context_node, "EffectsManager")
	if is_instance_valid(fx) and fx.has_method("get_radial_light_texture"):
		return fx.call("get_radial_light_texture", size) as Texture2D

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.width = size
	tex.height = size
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.gradient = grad
	return tex


static func _add_continuous_column(
	parent: Node2D,
	runtime: SanctuaryAtmosphereRuntime,
	atlas_tex: Texture2D,
	region: Rect2,
	x_pos: float,
	bottom_y: float,
	top_y: float,
	col_scale: float,
	tint: Color
) -> void:
	var seg_height: float = region.size.y * col_scale
	if seg_height <= 1.0:
		return
	var holder := Node2D.new()
	holder.name = "GroundedColumn"
	holder.position = Vector2(x_pos, bottom_y)
	holder.z_index = -2
	parent.add_child(holder)

	var local_y: float = 0.0
	var max_height: float = maxf(seg_height, bottom_y - top_y)
	var guard: int = 0
	while -local_y < max_height and guard < 16:
		guard += 1
		var spr := Sprite2D.new()
		spr.texture = atlas_tex
		spr.region_enabled = true
		spr.region_rect = region
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.centered = true
		spr.offset = Vector2(0.0, -region.size.y * 0.5)
		spr.position = Vector2(0.0, local_y)
		spr.scale = Vector2(col_scale, col_scale)
		spr.modulate = tint
		holder.add_child(spr)
		local_y -= seg_height - 4.0

	ContactShadow.attach_static(holder, clampf(region.size.x * col_scale * 0.9, 32.0, 96.0), 10.0, Vector2(0.0, 0.0), 0.52)

	runtime.grounded_entries.append({
		"node": holder,
		"y_offset": 1.0,
		"free_if_ungrounded": true,
	})


static func _add_moonbeam_light(
	parent: Node2D,
	pos: Vector2,
	beam_color: Color,
	beam_energy: float,
	beam_scale: Vector2,
	beam_rotation: float = 0.16
) -> PointLight2D:
	var beam := PointLight2D.new()
	beam.name = "MoonbeamLight"
	beam.position = pos
	beam.rotation = beam_rotation
	beam.scale = beam_scale
	beam.texture = _get_radial_light_texture(parent, 128)
	beam.color = beam_color
	beam.energy = beam_energy
	beam.range_z_min = -4
	beam.range_z_max = 6
	beam.shadow_enabled = false
	parent.add_child(beam)
	return beam


static func _add_atlas_prop(
	parent: Node2D,
	runtime: SanctuaryAtmosphereRuntime,
	atlas_tex: Texture2D,
	region: Rect2,
	pos: Vector2,
	prop_scale: Vector2,
	tint: Color
) -> Sprite2D:
	if atlas_tex == null:
		return null
	var spr := Sprite2D.new()
	spr.texture = atlas_tex
	spr.region_enabled = true
	spr.region_rect = region
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.centered = true
	spr.offset = Vector2(0.0, -region.size.y * 0.5)
	spr.position = pos
	spr.scale = prop_scale
	spr.modulate = tint
	spr.z_index = -1
	parent.add_child(spr)

	var shadow_w: float = clampf(region.size.x * 0.85, 22.0, 110.0)
	var shadow_h: float = 10.0 / maxf(prop_scale.y, 0.5)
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

	var tex: Texture2D = load(TEX_TORCH_FLAME_PATH) as Texture2D
	var sf := SpriteFrames.new()
	sf.add_animation("burn")
	sf.set_animation_loop("burn", true)
	sf.set_animation_speed("burn", 14.0)

	if tex != null:
		for row: int in range(1, 5):
			for col: int in range(6):
				var atlas := AtlasTexture.new()
				atlas.atlas = tex
				atlas.region = Rect2(float(col * 21), float(row * 21 + 2), 21.0, 21.0)
				sf.add_frame("burn", atlas)

	_cached_torch_frames = sf
	return sf


static func _add_torch(
	parent: Node2D,
	runtime: SanctuaryAtmosphereRuntime,
	vp_tex: Texture2D,
	pos: Vector2,
	flame_tint: Color,
	light_color: Color,
	light_energy: float,
	light_scale: float,
	phase_seed: float
) -> Node2D:
	var holder := Node2D.new()
	holder.name = "SanctuaryBrazier"
	holder.position = pos
	holder.z_index = -1

	if vp_tex != null:
		var brazier := Sprite2D.new()
		brazier.name = "Brazier"
		brazier.texture = vp_tex
		brazier.region_enabled = true
		brazier.region_rect = VP_BRAZIER
		brazier.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		brazier.centered = true
		brazier.offset = Vector2(0.0, -VP_BRAZIER.size.y * 0.5)
		brazier.scale = Vector2(1.18, 1.18)
		brazier.modulate = Color(0.84, 0.78, 0.86, 1.0)
		holder.add_child(brazier)

	var flame := AnimatedSprite2D.new()
	flame.name = "Flame"
	flame.sprite_frames = _get_torch_sprite_frames()
	flame.animation = &"burn"
	flame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	flame.position = Vector2(0.0, -35.0)
	flame.scale = Vector2(1.8, 2.0)
	flame.modulate = flame_tint
	flame.play("burn")
	var frame_count: int = flame.sprite_frames.get_frame_count("burn")
	if frame_count > 0:
		flame.frame = int(abs(phase_seed * 7.0)) % frame_count
	holder.add_child(flame)

	var light := PointLight2D.new()
	light.name = "TorchLight"
	light.position = Vector2(0.0, -40.0)
	light.texture = _get_radial_light_texture(parent, 128)
	light.color = light_color
	light.energy = light_energy
	light.texture_scale = light_scale
	light.range_z_min = -4
	light.range_z_max = 4
	holder.add_child(light)

	parent.add_child(holder)

	ContactShadow.attach_static(holder, 46.0, 10.0, Vector2(0.0, 0.0), 0.52)

	runtime.torch_lights.append({
		"light": light,
		"energy": light_energy,
		"phase": phase_seed,
	})
	runtime.grounded_entries.append({
		"node": holder,
		"y_offset": 1.0,
		"free_if_ungrounded": true,
	})
	return holder


static func _attach_coin_halos(level: Node2D) -> void:
	var collectibles := level.get_node_or_null("Coin")
	if not is_instance_valid(collectibles):
		collectibles = level.get_node_or_null("Collectibles")
	if not is_instance_valid(collectibles):
		return
	var halo_tex: Texture2D = _get_radial_light_texture(level, 64)
	for child: Node in collectibles.get_children():
		if child is Node2D and child.get_node_or_null("LunarHalo") == null:
			var halo := PointLight2D.new()
			halo.name = "LunarHalo"
			halo.texture = halo_tex
			halo.color = Color(0.75, 0.90, 1.0, 1.0)
			halo.energy = 0.58
			halo.texture_scale = 1.45
			child.add_child(halo)


static func _add_lore_shrine(
	parent: Node2D,
	runtime: SanctuaryAtmosphereRuntime,
	pos: Vector2,
	id: String,
	title: String,
	text: String
) -> LoreShrine:
	var shrine := LoreShrine.new()
	shrine.name = "LoreShrine_%s" % id
	shrine.position = pos
	shrine.lore_id = id
	shrine.lore_title = title
	shrine.lore_text = text
	parent.add_child(shrine)

	runtime.grounded_entries.append({
		"node": shrine,
		"y_offset": 0.0,
		"free_if_ungrounded": false,
	})
	return shrine


static func _get_onboarding_font() -> Font:
	if _cached_onboarding_font == null and ResourceLoader.exists(FONT_ONBOARDING_PATH):
		_cached_onboarding_font = load(FONT_ONBOARDING_PATH) as Font
	return _cached_onboarding_font


static func _add_onboarding_sign(
	parent: Node2D,
	runtime: SanctuaryAtmosphereRuntime,
	vp_tex: Texture2D,
	pos: Vector2,
	hint_text: String,
	accent: Color
) -> Node2D:
	var holder := Node2D.new()
	holder.name = "OnboardingSign"
	holder.position = pos
	holder.z_index = -1

	if vp_tex != null:
		var post := Sprite2D.new()
		post.texture = vp_tex
		post.region_enabled = true
		post.region_rect = VP_SIGNPOST_DOUBLE
		post.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		post.centered = true
		post.offset = Vector2(0.0, -VP_SIGNPOST_DOUBLE.size.y * 0.5)
		post.scale = Vector2(1.1, 1.1)
		post.modulate = Color(0.84, 0.78, 0.80, 0.95)
		holder.add_child(post)

	ContactShadow.attach_static(holder, 34.0, 10.0, Vector2(0.0, 0.0), 0.52)

	var text_holder := Node2D.new()
	text_holder.position = Vector2(0.0, -82.0)
	text_holder.z_index = 40
	text_holder.modulate.a = 0.0

	var label := Label.new()
	label.text = hint_text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var onboarding_font: Font = _get_onboarding_font()
	if onboarding_font != null:
		label.add_theme_font_override("font", onboarding_font)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", accent)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.04, 0.95))
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.02, 0.86))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 2)
	label.size = Vector2(420.0, 28.0)
	label.position = Vector2(-210.0, -14.0)
	text_holder.add_child(label)
	holder.add_child(text_holder)

	parent.add_child(holder)

	runtime.grounded_entries.append({
		"node": holder,
		"y_offset": 2.0,
		"search_up": 40.0,
		"search_down": 96.0,
	})
	runtime.hint_entries.append({
		"node": text_holder,
		"anchor": pos,
	})
	return holder


static func _add_fog_band(
	parent: Node2D,
	top_left: Vector2,
	rect_size: Vector2,
	fog_color: Color,
	speed: float,
	scale_val: float
) -> ColorRect:
	var fog_shader: Shader = load(FOG_SHADER_PATH) as Shader
	if fog_shader == null:
		return null

	var mat := ShaderMaterial.new()
	mat.shader = fog_shader
	mat.set_shader_parameter("fog_color", fog_color)
	mat.set_shader_parameter("speed", speed)
	mat.set_shader_parameter("scale", scale_val)
	mat.set_shader_parameter("density", 1.0)
	mat.set_shader_parameter("softness", 0.50)

	var rect := ColorRect.new()
	rect.name = "VolumetricFogBand"
	rect.position = top_left
	rect.size = rect_size
	rect.color = Color.WHITE
	rect.material = mat
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.z_index = 0
	parent.add_child(rect)
	return rect


static func _create_ambient_particles(
	parent: Node2D,
	emitter_name: String,
	amount: int,
	start_color: Color,
	end_color: Color,
	gravity_vec: Vector2,
	vel_min: float,
	vel_max: float,
	max_size: float,
	additive: bool = false
) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	particles.name = emitter_name
	particles.z_index = 2
	particles.texture = _get_pixel_square_texture(2)
	particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if additive:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		particles.material = mat
	particles.amount = amount
	particles.lifetime = 4.4 if additive else 5.8
	particles.preprocess = 2.0
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = Vector2(700.0, 340.0)
	particles.direction = Vector2(0.25, -1.0).normalized()
	particles.spread = 75.0 if additive else 105.0
	particles.gravity = gravity_vec
	particles.initial_velocity_min = vel_min
	particles.initial_velocity_max = vel_max
	particles.scale_amount_min = 1.0
	particles.scale_amount_max = max_size

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.22, 0.76, 1.0])
	grad.colors = PackedColorArray([
		Color(start_color.r, start_color.g, start_color.b, 0.0),
		start_color,
		end_color,
		Color(end_color.r, end_color.g, end_color.b, 0.0),
	])
	particles.color_ramp = grad

	parent.add_child(particles)
	return particles


static func _mount_vignette(level: Node2D, biome_tint: Color, strength: float) -> ShaderMaterial:
	var vig_shader: Shader = load(VIGNETTE_SHADER_PATH) as Shader
	if vig_shader == null:
		return null

	var gs: Node = _get_autoload(level, "GameState")
	var reduced: bool = is_instance_valid(gs) and "reduced_flashes" in gs and bool(gs.get("reduced_flashes"))

	var layer := CanvasLayer.new()
	layer.name = "AtmosphericVignetteLayer"
	layer.layer = 5

	var mat := ShaderMaterial.new()
	mat.shader = vig_shader
	mat.set_shader_parameter("biome_tint", biome_tint)
	mat.set_shader_parameter("vignette_strength", strength)
	mat.set_shader_parameter("vignette_radius", 0.78)
	mat.set_shader_parameter("vignette_softness", 0.52)
	mat.set_shader_parameter("low_health_pulse", 0.0)
	mat.set_shader_parameter("reduced_motion", 1.0 if reduced else 0.0)

	var rect := ColorRect.new()
	rect.name = "VignetteRect"
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.color = Color.WHITE
	rect.material = mat
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	layer.add_child(rect)
	level.add_child(layer)
	return mat
