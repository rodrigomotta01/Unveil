class_name LevelDecorator
extends Node

## Deterministic architectural, lighting, atmospheric, lore, and onboarding decorator
## for Unveil's three biomes (Fase 1: Floresta Noturna, Fase 2: Ruínas das Colunas,
## Fase 3: Santuário do Véu).
##
## All decorative props live behind gameplay tiles (z_index = -1) with zero colliders
## and automatically snap onto solid floor tiles (layer 1) via vertical physics raycast.

const TEX_TORCH_FLAME_PATH: String = "res://assets/sprites/environment/TX FX Torch Flame.png"
const TEX_VILLAGE_PROPS_PATH: String = "res://assets/sprites/environment/Village Props.png"
const TEX_TX_VILLAGE_PATH: String = "res://assets/sprites/environment/TX Village Props.png"
const TEX_DUNGEON_CASTLE_PATH: String = "res://assets/sprites/environment/DungeonCastle.png"
const COIN_SCENE_PATH: String = "res://scenes/collectibles/coin.tscn"
const FOG_SHADER_PATH: String = "res://shaders/fog.gdshader"
const VIGNETTE_SHADER_PATH: String = "res://shaders/vignette_atmosphere.gdshader"
const FONT_ONBOARDING_PATH: String = "res://assets/fonts/Jersey20-Regular.ttf"
const COLOR_ONBOARDING_IVORY := Color(0.91, 0.86, 0.75, 0.92)

# Exact pixel-measured regions in Village Props.png (1024x1024)
const VP_CRATE_LG := Rect2(42, 19, 45, 45)
const VP_CRATE_SM := Rect2(127, 29, 35, 35)
const VP_BARREL := Rect2(195, 29, 27, 35)
const VP_SIGNPOST := Rect2(388, 23, 27, 41)
const VP_SIGNPOST_DOUBLE := Rect2(416, 11, 31, 53)
const VP_BRAZIER := Rect2(797, 33, 39, 31)
const VP_FENCE := Rect2(254, 95, 68, 33)
const VP_BENCH := Rect2(453, 89, 85, 39)
const VP_STATUE_HOODED := Rect2(703, 115, 35, 77)
const VP_GRAVE_RIP := Rect2(511, 145, 35, 47)
const VP_GRAVE_CROSS := Rect2(579, 147, 27, 45)
const VP_GRAVE_CELTIC := Rect2(643, 149, 27, 43)
const VP_WELL := Rect2(32, 165, 87, 91)
const VP_BANNER := Rect2(642, 226, 28, 59)
const VP_RUNESTONE := Rect2(161, 574, 31, 34)
const VP_BUSH_A := Rect2(452, 573, 89, 36)
const VP_BUSH_B := Rect2(576, 572, 95, 37)
const VP_STONE_WALL := Rect2(733, 629, 136, 43)
const VP_TORCH_POLE := Rect2(941, 32, 16, 97)

# Exact pixel-measured regions in DungeonCastle.png (272x832)
const DC_STATUE := Rect2(220, 8, 27, 56)
const DC_GOTHIC_WINDOW := Rect2(196, 56, 24, 30)
const DC_SLENDER_PILLAR := Rect2(156, 44, 36, 56)
const DC_THICK_COLUMN := Rect2(80, 44, 32, 56)
const DC_DEAD_TREE_A := Rect2(200, 88, 68, 77)
const DC_DEAD_TREE_B := Rect2(162, 764, 58, 68)
const DC_OBELISK := Rect2(194, 162, 27, 50)
const DC_GRAVE_LARGE := Rect2(231, 165, 36, 43)
const DC_GOTHIC_ARCH := Rect2(176, 384, 64, 66)
const DC_KNIGHT_STATUE := Rect2(0, 412, 32, 36)
const DC_DARK_DOOR := Rect2(2, 502, 29, 46)

static var _cached_torch_frames: SpriteFrames = null
static var _cached_onboarding_font: Font = null


## Runtime helper attached to each decorated level to drive organic torch flicker,
## proximity-fading onboarding hints, camera-following ambient particles,
## low-health vignette pulsing, and one-shot physics-frame floor snapping.
class AtmosphereRuntime extends Node:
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

		# Organic multi-sine torch & campfire light flicker.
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
				var flick: float = (sin(_time * 6.8 + phase) * 0.08 + sin(_time * 12.9 + phase * 1.7) * 0.05) * amp
				light.energy = maxf(0.25, base_e + flick)

		# Keep biome ambient particles centered around active player/camera.
		if is_instance_valid(ambient_emitter):
			var focus: Vector2 = _get_focus_position()
			ambient_emitter.global_position = focus + Vector2(0.0, -30.0)

		# Proximity fade for world onboarding signs.
		if not hint_entries.is_empty() and is_instance_valid(player_ref):
			for h: Dictionary in hint_entries:
				var holder: CanvasItem = h.get("node") as CanvasItem
				if not is_instance_valid(holder):
					continue
				var anchor: Vector2 = h.get("anchor", Vector2.ZERO) as Vector2
				var dist: float = player_ref.global_position.distance_to(anchor)
				var target_alpha: float = clampf(1.0 - (dist - 190.0) / 180.0, 0.0, 1.0)
				holder.modulate.a = lerpf(holder.modulate.a, target_alpha, minf(1.0, delta * 6.0))

		# Fallback HP check so low-health vignette stays synchronized across all levels.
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
# PUBLIC BIOME DECORATION ENTRY POINTS
# ==============================================================================

static func decorate_fase_1(level: Node2D) -> void:
	if not is_instance_valid(level) or level.get_node_or_null("LevelDecorations") != null:
		return

	var root := _create_decoration_root(level)
	var runtime := _attach_runtime(root, level)

	var vp_tex: Texture2D = load(TEX_VILLAGE_PROPS_PATH) as Texture2D
	var dc_tex: Texture2D = load(TEX_DUNGEON_CASTLE_PATH) as Texture2D

	var forest_tint := Color(0.78, 0.84, 0.95, 0.94)
	var torch_flame_tint := Color(1.52, 0.86, 0.34, 1.0)
	var torch_light_color := Color(1.0, 0.62, 0.27, 1.0) # Warm amber #FF9E44
	var moonbeam_color := Color(0.62, 0.80, 1.0, 1.0)

	# --- Register Fase 1 Campfires (Fogueira1 & Fogueira2) for gentle warm flicker ---
	for idx: int in range(2):
		var fog_name: String = "Fogueira%d" % (idx + 1)
		var fog_light: PointLight2D = level.get_node_or_null("Background Elements/%s/LuzFogueira" % fog_name) as PointLight2D
		if is_instance_valid(fog_light):
			runtime.torch_lights.append({
				"light": fog_light,
				"energy": fog_light.energy,
				"phase": float(idx) * 2.31,
				"amp": 1.35,
			})

	# --- Curated, clean landmark props (z_index = -1, zero clutter around campfires) ---
	var village_props: Array[Dictionary] = [
		{"pos": Vector2(280, 512), "region": VP_STONE_WALL, "scale": Vector2(1.35, 1.35)},
		{"pos": Vector2(2460, 448), "region": VP_STATUE_HOODED, "scale": Vector2(1.45, 1.45)},
		{"pos": Vector2(4490, 384), "region": VP_RUNESTONE, "scale": Vector2(1.4, 1.4)},
		{"pos": Vector2(6510, 160), "region": VP_GRAVE_CELTIC, "scale": Vector2(1.35, 1.35)},
		{"pos": Vector2(10420, 288), "region": VP_FENCE, "scale": Vector2(1.25, 1.25)},
		{"pos": Vector2(13755, 352), "region": VP_STATUE_HOODED, "scale": Vector2(1.5, 1.5)},
	]
	for p: Dictionary in village_props:
		_add_atlas_prop(root, runtime, vp_tex, p["region"] as Rect2, p["pos"] as Vector2, p["scale"] as Vector2, forest_tint)

	if dc_tex != null:
		_add_atlas_prop(root, runtime, dc_tex, DC_DEAD_TREE_A, Vector2(1910, 352), Vector2(1.85, 1.85), Color(0.64, 0.72, 0.88, 0.90))
		_add_atlas_prop(root, runtime, dc_tex, DC_GOTHIC_ARCH, Vector2(13876, 352), Vector2(2.2, 2.2), Color(0.70, 0.78, 0.94, 0.94))

	# --- Warm amber guiding braziers along the nocturnal forest trail ---
	var fase1_torches: Array[Vector2] = [
		Vector2(440, 512),
		Vector2(1360, 448),
		Vector2(4020, 288),
		Vector2(6540, 160),
		Vector2(10455, 288),
		Vector2(13720, 352),
	]
	for i: int in range(fase1_torches.size()):
		_add_torch(root, runtime, vp_tex, fase1_torches[i], torch_flame_tint, torch_light_color, 1.25, 3.2, float(i) * 1.37)

	# --- Subtle downward directional moonlight beams at key landmarks & Lore Altars ---
	var moonbeams: Array[Dictionary] = [
		{"pos": Vector2(390, 340), "energy": 0.48, "scale": Vector2(1.8, 3.6), "rot": 0.22},
		{"pos": Vector2(960, 290), "energy": 0.56, "scale": Vector2(1.6, 3.4), "rot": 0.20},
		{"pos": Vector2(4555, 230), "energy": 0.52, "scale": Vector2(1.7, 3.4), "rot": 0.22},
		{"pos": Vector2(8470, 50), "energy": 0.56, "scale": Vector2(1.6, 3.4), "rot": 0.20},
		{"pos": Vector2(13860, 195), "energy": 0.60, "scale": Vector2(2.0, 3.8), "rot": 0.18},
	]
	for mb: Dictionary in moonbeams:
		_add_moonbeam_light(
			root,
			mb["pos"] as Vector2,
			moonbeam_color,
			float(mb["energy"]),
			mb["scale"] as Vector2,
			float(mb["rot"])
		)

	# --- Visual Onboarding Signs (subtle, proximity-faded, diegetic) ---
	_add_onboarding_sign(
		root, runtime, vp_tex,
		Vector2(535, 480),
		"Lâmina [LMB]   ·   Dash [Shift]   ·   Interagir [E]",
		COLOR_ONBOARDING_IVORY
	)
	_add_onboarding_sign(
		root, runtime, vp_tex,
		Vector2(1455, 416),
		"Aponte a Lanterna [RMB] para romper o Véu",
		COLOR_ONBOARDING_IVORY
	)
	_add_onboarding_sign(
		root, runtime, vp_tex,
		Vector2(4555, 384),
		"Ilumine a plataforma rúnica [RMB] para despertar",
		COLOR_ONBOARDING_IVORY
	)

	# --- Lore Shrines (2/6) ---
	_add_lore_shrine(
		root, runtime,
		Vector2(960, 448),
		"lore_01_eclipse",
		"O Eclipse do Véu",
		"Quando a Lua de Prata se partiu, o Véu desceu sobre a floresta — devorando nomes, formas e memórias sob uma carapaça de sombra."
	)
	_add_lore_shrine(
		root, runtime,
		Vector2(8470, 192),
		"lore_02_lantern",
		"A Forja da Lanterna",
		"Os últimos artífices destilaram luar líquido em cristal negro. Apenas seu feixe expõe a carne verdadeira oculta atrás do Véu."
	)

	# --- Nocturnal Forest Fireflies (emerald-gold) ---
	runtime.ambient_emitter = _create_ambient_particles(
		root,
		26,
		Color(0.78, 1.0, 0.56, 0.88),
		Vector2(0.0, -14.0),
		12.0,
		26.0,
		2.6
	)

	# --- Cinematic Vignette (Nocturnal Midnight Blue, lifted for readability) ---
	runtime.vignette_material = _mount_vignette(level, Color(0.03, 0.06, 0.13, 1.0), 0.26)


static func decorate_fase_2(level: Node2D) -> void:
	if not is_instance_valid(level) or level.get_node_or_null("LevelDecorations") != null:
		return

	var root := _create_decoration_root(level)
	var runtime := _attach_runtime(root, level)

	var vp_tex: Texture2D = load(TEX_VILLAGE_PROPS_PATH) as Texture2D
	var dc_tex: Texture2D = load(TEX_DUNGEON_CASTLE_PATH) as Texture2D

	var ruin_tint := Color(0.76, 0.72, 0.94, 0.94)
	var torch_flame_tint := Color(0.78, 0.62, 1.55, 1.0)
	var torch_light_color := Color(0.68, 0.56, 1.0, 1.0)

	# --- Rich Gothic Ruins Architecture from DungeonCastle.png (z_index = -1) ---
	if dc_tex != null:
		var castle_props: Array[Dictionary] = [
			{"pos": Vector2(180, 528), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.15, 2.15)},
			{"pos": Vector2(360, 528), "region": DC_SLENDER_PILLAR, "scale": Vector2(2.1, 2.3)},
			{"pos": Vector2(580, 528), "region": DC_THICK_COLUMN, "scale": Vector2(2.0, 2.2)},
			{"pos": Vector2(695, 528), "region": DC_KNIGHT_STATUE, "scale": Vector2(1.9, 1.9)},
			{"pos": Vector2(960, 528), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.1, 2.1)},
			{"pos": Vector2(1175, 448), "region": DC_OBELISK, "scale": Vector2(1.85, 1.85)},
			{"pos": Vector2(1775, 400), "region": DC_STATUE, "scale": Vector2(1.9, 1.9)},
			{"pos": Vector2(1960, 512), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.2, 2.2)},
			{"pos": Vector2(2170, 512), "region": DC_SLENDER_PILLAR, "scale": Vector2(2.1, 2.3)},
			{"pos": Vector2(2540, 128), "region": DC_KNIGHT_STATUE, "scale": Vector2(1.85, 1.85)},
			{"pos": Vector2(3620, 368), "region": DC_THICK_COLUMN, "scale": Vector2(2.0, 2.25)},
			{"pos": Vector2(3770, 320), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.1, 2.1)},
			{"pos": Vector2(3940, 320), "region": DC_STATUE, "scale": Vector2(1.85, 1.85)},
			{"pos": Vector2(4660, 384), "region": DC_SLENDER_PILLAR, "scale": Vector2(2.1, 2.3)},
			{"pos": Vector2(4870, 384), "region": DC_GRAVE_LARGE, "scale": Vector2(1.7, 1.7)},
			{"pos": Vector2(5060, 384), "region": DC_KNIGHT_STATUE, "scale": Vector2(1.9, 1.9)},
			{"pos": Vector2(5155, 384), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.35, 2.35)},
		]
		for p: Dictionary in castle_props:
			_add_atlas_prop(root, runtime, dc_tex, p["region"] as Rect2, p["pos"] as Vector2, p["scale"] as Vector2, ruin_tint)

	if vp_tex != null:
		for spos: Vector2 in [Vector2(300, 528), Vector2(1030, 528), Vector2(4790, 384)]:
			_add_atlas_prop(root, runtime, vp_tex, VP_STONE_WALL, spos, Vector2(1.3, 1.3), Color(0.68, 0.65, 0.85, 0.85))

	# --- Arcane Violet-Blue Ruin Torches ---
	var fase2_torches: Array[Vector2] = [
		Vector2(240, 528),
		Vector2(520, 528),
		Vector2(905, 528),
		Vector2(1810, 400),
		Vector2(2020, 512),
		Vector2(2145, 512),
		Vector2(3695, 368),
		Vector2(3910, 320),
		Vector2(4730, 384),
		Vector2(5090, 384),
	]
	for i: int in range(fase2_torches.size()):
		_add_torch(root, runtime, vp_tex, fase2_torches[i], torch_flame_tint, torch_light_color, 1.05, 2.9, float(i) * 1.13)

	# --- Volumetric Low Indigo-Violet Fog Bands ---
	_add_fog_band(root, Vector2(-100, 410), Vector2(1450, 175), Color(0.58, 0.52, 0.92, 0.24), 0.016, 2.2)
	_add_fog_band(root, Vector2(1800, 390), Vector2(1700, 190), Color(0.54, 0.48, 0.90, 0.26), -0.014, 2.5)
	_add_fog_band(root, Vector2(3600, 265), Vector2(1750, 195), Color(0.60, 0.54, 0.94, 0.22), 0.018, 2.3)

	# --- Lore Shrines (4/6) ---
	_add_lore_shrine(
		root, runtime,
		Vector2(460, 528),
		"lore_03_columns",
		"As Colunas Caídas",
		"Aqui erguia-se o Pórtico da Vigília. Quando a pedra esqueceu a luz, as plataformas adormeceram à espera de um feixe que as despertasse."
	)
	_add_lore_shrine(
		root, runtime,
		Vector2(3860, 320),
		"lore_04_guardians",
		"Os Guardiões Corrompidos",
		"Cavaleiros jurados a proteger o Santuário vestiram o Véu como armadura eterna. Sem a Lanterna, nenhuma lâmina atravessa seu juramento."
	)

	# --- Arcane Violet Dust Particles ---
	runtime.ambient_emitter = _create_ambient_particles(
		root,
		32,
		Color(0.76, 0.62, 1.0, 0.85),
		Vector2(0.0, -18.0),
		10.0,
		22.0,
		2.6
	)

	# --- Cinematic Vignette (Deep Ruins Violet) ---
	runtime.vignette_material = _mount_vignette(level, Color(0.06, 0.04, 0.14, 1.0), 0.28)


static func decorate_fase_3(level: Node2D) -> void:
	if not is_instance_valid(level) or level.get_node_or_null("LevelDecorations") != null:
		return

	var root := _create_decoration_root(level)
	var runtime := _attach_runtime(root, level)

	var vp_tex: Texture2D = load(TEX_VILLAGE_PROPS_PATH) as Texture2D
	var dc_tex: Texture2D = load(TEX_DUNGEON_CASTLE_PATH) as Texture2D

	var sanctuary_tint := Color(0.84, 0.66, 0.72, 0.94)
	var arena_bg_tint := Color(0.68, 0.46, 0.56, 0.82)
	var torch_flame_tint := Color(1.58, 0.48, 0.34, 1.0)
	var torch_light_color := Color(1.0, 0.46, 0.34, 1.0)

	# --- Cathedral Sanctuary Architecture along Approach & Boss Arena Backdrop ---
	if dc_tex != null:
		var approach_props: Array[Dictionary] = [
			{"pos": Vector2(-50, 512), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.2, 2.2)},
			{"pos": Vector2(140, 480), "region": DC_SLENDER_PILLAR, "scale": Vector2(2.0, 2.2)},
			{"pos": Vector2(256, 448), "region": DC_KNIGHT_STATUE, "scale": Vector2(1.9, 1.9)},
			{"pos": Vector2(395, 384), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.3, 2.3)},
			{"pos": Vector2(490, 384), "region": DC_STATUE, "scale": Vector2(1.9, 1.9)},
			{"pos": Vector2(610, 448), "region": DC_OBELISK, "scale": Vector2(1.85, 1.85)},
			{"pos": Vector2(825, 544), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.4, 2.4)},
		]
		for p: Dictionary in approach_props:
			_add_atlas_prop(root, runtime, dc_tex, p["region"] as Rect2, p["pos"] as Vector2, p["scale"] as Vector2, sanctuary_tint)

		# Boss Arena monumental cathedral columns & arches (ground-snapped at z_index = -1).
		var arena_backdrop: Array[Dictionary] = [
			{"pos": Vector2(1140, 560), "region": DC_THICK_COLUMN, "scale": Vector2(2.3, 3.0)},
			{"pos": Vector2(1500, 560), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.7, 2.7)},
			{"pos": Vector2(1936, 560), "region": DC_GOTHIC_ARCH, "scale": Vector2(3.1, 3.1)},
			{"pos": Vector2(2370, 560), "region": DC_GOTHIC_ARCH, "scale": Vector2(2.7, 2.7)},
			{"pos": Vector2(2730, 560), "region": DC_THICK_COLUMN, "scale": Vector2(2.3, 3.0)},
		]
		for a: Dictionary in arena_backdrop:
			_add_atlas_prop(root, runtime, dc_tex, a["region"] as Rect2, a["pos"] as Vector2, a["scale"] as Vector2, arena_bg_tint)

	if vp_tex != null:
		for bpos: Vector2 in [Vector2(-15, 512), Vector2(340, 416), Vector2(545, 416)]:
			_add_atlas_prop(root, runtime, vp_tex, VP_BANNER, bpos, Vector2(1.4, 1.4), sanctuary_tint)

	# --- Crimson-Amber Sanctuary Torches ---
	var fase3_torches: Array[Vector2] = [
		Vector2(-80, 512),
		Vector2(85, 512),
		Vector2(215, 448),
		Vector2(365, 384),
		Vector2(515, 416),
		Vector2(675, 480),
		Vector2(775, 512),
	]
	for i: int in range(fase3_torches.size()):
		_add_torch(root, runtime, vp_tex, fase3_torches[i], torch_flame_tint, torch_light_color, 1.12, 2.8, float(i) * 0.95)

	# Arena perimeter ceremonial braziers (backdrop lights framing the boss arena).
	for j: int in range(3):
		var bx: float = 1140.0 + float(j) * 795.0
		_add_torch(root, runtime, vp_tex, Vector2(bx, 548), torch_flame_tint, torch_light_color, 1.22, 3.4, float(j) * 1.9, false)

	# --- Volumetric Crimson-Plum Sanctuary Fog ---
	_add_fog_band(root, Vector2(-240, 390), Vector2(1150, 185), Color(0.76, 0.34, 0.48, 0.24), 0.018, 2.2)
	_add_fog_band(root, Vector2(900, 425), Vector2(2120, 190), Color(0.78, 0.30, 0.44, 0.26), -0.020, 2.6)

	# --- 3 Strategic Lunar Fragments (Coins) in the Pre-Boss Corridor ---
	_spawn_fase3_coins(root)

	# --- Lore Shrines (6/6) ---
	_add_lore_shrine(
		root, runtime,
		Vector2(20, 512),
		"lore_05_sanctuary",
		"O Limiar do Santuário",
		"Todo fragmento lunar conduz a este altar. Além das brasas repousa o coração do eclipse, onde o Primeiro Ceifador mantém a noite presa."
	)
	_add_lore_shrine(
		root, runtime,
		Vector2(440, 384),
		"lore_06_veil_heart",
		"O Propósito do Desvelar",
		"Romper o Véu não apaga a escuridão — devolve ao mundo o direito de ver. Empunhe sua luz e liberte a alvorada."
	)

	# --- Rising Crimson Sanctuary Embers ---
	runtime.ambient_emitter = _create_ambient_particles(
		root,
		36,
		Color(1.0, 0.46, 0.28, 0.92),
		Vector2(14.0, -34.0),
		18.0,
		42.0,
		3.0
	)

	# --- Cinematic Vignette (Sanctuary Crimson-Violet) ---
	runtime.vignette_material = _mount_vignette(level, Color(0.14, 0.03, 0.06, 1.0), 0.46)


# ==============================================================================
# INTERNAL HELPERS & BUILDERS
# ==============================================================================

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


static func _create_decoration_root(level: Node2D) -> Node2D:
	var root := Node2D.new()
	root.name = "LevelDecorations"
	level.add_child(root)
	return root


static func _attach_runtime(root: Node2D, level: Node2D) -> AtmosphereRuntime:
	var runtime := AtmosphereRuntime.new()
	runtime.name = "AtmosphereRuntime"
	runtime.player_ref = level.get_node_or_null("Player") as Node2D
	root.add_child(runtime)
	return runtime


static func _add_atlas_prop(
	parent: Node2D,
	runtime: AtmosphereRuntime,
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
	# Shift sprite upward by half its height so position (0, 0) sits on the ground.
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


static func _add_full_prop(
	parent: Node2D,
	runtime: AtmosphereRuntime,
	tex: Texture2D,
	pos: Vector2,
	prop_scale: Vector2,
	tint: Color
) -> Sprite2D:
	if tex == null:
		return null
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.centered = true
	spr.offset = Vector2(0.0, -tex.get_size().y * 0.5)
	spr.position = pos
	spr.scale = prop_scale
	spr.modulate = tint
	spr.z_index = -1
	parent.add_child(spr)

	var shadow_w: float = clampf(tex.get_size().x * 0.85, 22.0, 110.0)
	var shadow_h: float = 10.0 / maxf(prop_scale.y, 0.5)
	ContactShadow.attach_static(spr, shadow_w, shadow_h, Vector2(0.0, 0.0), 0.52)

	runtime.grounded_entries.append({
		"node": spr,
		"y_offset": 1.0,
		"free_if_ungrounded": true,
	})
	return spr


static func _add_moonbeam_light(
	parent: Node2D,
	pos: Vector2,
	beam_color: Color,
	beam_energy: float,
	beam_scale: Vector2,
	beam_rotation: float = 0.20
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
	beam.range_z_max = 4
	beam.shadow_enabled = false
	parent.add_child(beam)
	return beam


static func _get_torch_sprite_frames() -> SpriteFrames:
	if _cached_torch_frames != null:
		return _cached_torch_frames

	var tex: Texture2D = load(TEX_TORCH_FLAME_PATH) as Texture2D
	var sf := SpriteFrames.new()
	sf.add_animation("burn")
	sf.set_animation_loop("burn", true)
	sf.set_animation_speed("burn", 14.0)

	if tex != null:
		# TX FX Torch Flame.png is 128x128 arranged in a 6x6 cell grid (21x21 cells).
		# Rows 1..4 contain the continuous lively burning loop (24 frames).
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
	runtime: AtmosphereRuntime,
	vp_tex: Texture2D,
	pos: Vector2,
	flame_tint: Color,
	light_color: Color,
	light_energy: float,
	light_scale: float,
	phase_seed: float,
	snap_to_floor: bool = true
) -> Node2D:
	var holder := Node2D.new()
	holder.name = "Torch"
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
		brazier.scale = Vector2(1.15, 1.15)
		brazier.modulate = Color(0.84, 0.80, 0.88, 1.0)
		holder.add_child(brazier)

	var flame := AnimatedSprite2D.new()
	flame.name = "Flame"
	flame.sprite_frames = _get_torch_sprite_frames()
	flame.animation = &"burn"
	flame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	flame.position = Vector2(0.0, -34.0)
	flame.scale = Vector2(1.75, 1.95)
	flame.modulate = flame_tint
	flame.play("burn")
	var frame_count: int = flame.sprite_frames.get_frame_count("burn")
	if frame_count > 0:
		flame.frame = int(abs(phase_seed * 7.0)) % frame_count
	holder.add_child(flame)

	var light := PointLight2D.new()
	light.name = "TorchLight"
	light.position = Vector2(0.0, -38.0)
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
	if snap_to_floor:
		runtime.grounded_entries.append({
			"node": holder,
			"y_offset": 1.0,
			"free_if_ungrounded": true,
		})
	return holder


static func _add_lore_shrine(
	parent: Node2D,
	runtime: AtmosphereRuntime,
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
	runtime: AtmosphereRuntime,
	vp_tex: Texture2D,
	pos: Vector2,
	hint_text: String,
	accent: Color = COLOR_ONBOARDING_IVORY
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
		post.modulate = Color(0.84, 0.82, 0.80, 0.95)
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
		"search_up": 48.0,
		"search_down": 120.0,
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
	amount: int,
	particle_color: Color,
	gravity_vec: Vector2,
	vel_min: float,
	vel_max: float,
	max_size: float
) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	particles.name = "BiomeAmbientParticles"
	particles.z_index = 2
	particles.amount = amount
	particles.lifetime = 3.4
	particles.preprocess = 1.6
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = Vector2(680.0, 320.0)
	particles.direction = Vector2(0.25, -1.0).normalized()
	particles.spread = 85.0
	particles.gravity = gravity_vec
	particles.initial_velocity_min = vel_min
	particles.initial_velocity_max = vel_max
	particles.scale_amount_min = maxf(1.2, max_size * 0.5)
	particles.scale_amount_max = max_size
	particles.color = particle_color

	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.22, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 0.92),
		Color(1.0, 1.0, 1.0, 0.75),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	particles.color_ramp = grad

	parent.add_child(particles)
	return particles


static func _spawn_fase3_coins(parent: Node2D) -> void:
	if not ResourceLoader.exists(COIN_SCENE_PATH):
		return
	var packed: PackedScene = load(COIN_SCENE_PATH) as PackedScene
	if packed == null:
		return

	var gs: Node = _get_autoload(parent, "GameState")
	var coin_positions: Array[Vector2] = [
		Vector2(224.0, 408.0),
		Vector2(400.0, 342.0),
		Vector2(576.0, 408.0),
	]

	var container := Node2D.new()
	container.name = "SanctuaryCoins"
	parent.add_child(container)

	for i: int in range(coin_positions.size()):
		var coin_id: String = "fase_3_sanctuary_coin_%d" % (i + 1)
		if is_instance_valid(gs) and gs.has_method("is_coin_collected") and bool(gs.call("is_coin_collected", coin_id)):
			continue
		var coin: Node = packed.instantiate()
		if coin is Node2D:
			var c2d: Node2D = coin as Node2D
			c2d.name = "SanctuaryCoin%d" % (i + 1)
			c2d.position = coin_positions[i]
			c2d.z_index = 1
			if "coin_id" in c2d:
				c2d.set("coin_id", coin_id)
			var halo := PointLight2D.new()
			halo.texture = _get_radial_light_texture(parent, 64)
			halo.color = Color(0.75, 0.88, 1.0, 1.0)
			halo.energy = 0.55
			halo.texture_scale = 1.4
			c2d.add_child(halo)
			container.add_child(c2d)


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
