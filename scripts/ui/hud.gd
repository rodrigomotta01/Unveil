extends CanvasLayer

## Ornate Dark-Fantasy Gameplay HUD attached to LifebarCanvasLayer.
## Maintains 100% compatibility with the "hearts" and "lifebar" groups used by
## player.gd (keeping legacy nodes hidden in-tree) while rendering an antique-gold
## pixel-art vital cluster (portrait medallion, crimson HP bar with delayed trail,
## hanging ruby life gems, lantern energy bar — NO dash bar), filigree top-right
## counters, ceremonial gold-ruled area banners, and an ornate boss health bar.

const FONT_PIRATA_PATH: String = "res://assets/fonts/Chomsky.otf"
const FONT_PIXEL_PATH: String = "res://assets/fonts/BradleyGratis.ttf"

const TEX_LANTERN_FRAME_PATH: String = "res://assets/sprites/ui/gothic/hud_bar_lantern_frame.png"
const TEX_BOSS_FRAME_PATH: String = "res://assets/sprites/ui/gothic/boss_bar_ornate_frame.png"
const TEX_PANEL_FILIGREE_PATH: String = "res://assets/sprites/ui/gothic/panel_dark_filigree.png"
const TEX_ICON_LANTERN_PATH: String = "res://assets/sprites/ui/gothic/icon_lantern.png"
const TEX_ICON_LANTERN_OVERHEAT_PATH: String = "res://assets/sprites/ui/gothic/icon_lantern_overheat.png"
const TEX_ICON_LORE_PATH: String = "res://assets/sprites/ui/gothic/icon_lore.png"
const TEX_COIN_PATH: String = "res://assets/sprites/environment/coin-lua.png"

const COLOR_GOLD := Color("#F2D27A")
const COLOR_GOLD_RULE := Color("#C9A24B")
const COLOR_IVORY := Color("#EFE3C6")
const COLOR_MUTED := Color("#C4B79C")
const COLOR_CRIMSON := Color("#B81D2B")
const COLOR_CRIMSON_BRIGHT := Color("#E03A44")
const COLOR_TRAIL := Color("#F2D27A")
const COLOR_LANTERN_AMBER := Color("#E8B245")
const COLOR_LANTERN_OVERHEAT := Color("#D63838")
const COLOR_VEIL_AZURE := Color("#7FA8D9")
const COLOR_SHADOW := Color(0.02, 0.015, 0.03, 0.92)

const ONBOARDING_DURATION: float = 7.5

# Existing lifebar scene nodes (preserved for original gilded lifebar & skull hearts)
@onready var _legacy_hbox: Control = get_node_or_null("HBoxContainer") as Control
@onready var _lifebar_sprite: AnimatedSprite2D = get_node_or_null("HBoxContainer/Lifebar") as AnimatedSprite2D
@onready var _hearts_root: Node2D = get_node_or_null("Hearts") as Node2D

# Loaded assets
var _font_pirata: Font = null
var _font_pixel: Font = null

# Clean un-offset CanvasLayer for responsive Control anchoring
var _hud_layer: CanvasLayer = null
var _hud_root: Control = null

# Top-left Lantern energy bar (tucked below original gilded lifebar & skulls)
var _battery_bar: ProgressBar = null
var _battery_fill_sb: StyleBoxFlat = null
var _battery_overheat_icon: TextureRect = null

# Top-right level name, filigree counter box (coins + optional lore), frameless combo
var _level_label: Label = null
var _counter_box: PanelContainer = null
var _coin_label: Label = null
var _lore_sep: ColorRect = null
var _lore_group: HBoxContainer = null
var _lore_label: Label = null
var _combo_box: VBoxContainer = null
var _combo_label: Label = null
var _combo_mult_label: Label = null
var _combo_timer_bar: ProgressBar = null
var _combo_timer_fill: StyleBoxFlat = null

# Bottom-center ornate Boss Health Bar
var _boss_container: VBoxContainer = null
var _boss_title: Label = null
var _boss_hp_trail_bar: ProgressBar = null
var _boss_hp_bar: ProgressBar = null
var _boss_armor_frame: PanelContainer = null
var _boss_armor_bar: ProgressBar = null
var _boss_broken_label: Label = null
var _boss_trail_tween: Tween = null
var _boss_ref: Node = null
var _boss_in_phase_two: bool = false
var _boss_shield_broken: bool = false
var _boss_is_staggered: bool = false

# Bottom-center Fase 1 Onboarding ribbon
var _onboarding_root: Control = null
var _onboarding_timer: float = 0.0
var _onboarding_dismissed: bool = false

# Live state tracking
var _upgrade_badge: PanelContainer = null
var _pulse_time: float = 0.0
var _current_health: int = 3
var _current_max_health: int = 3
var _battery_ratio: float = 1.0
var _battery_overheated: bool = false
var _last_coins: int = -1
var _last_lore_count: int = -1
var _has_received_player_hud: bool = false


func _ready() -> void:
	_load_assets()
	_hide_legacy_nodes()

	_build_overlay_layer()
	_build_top_left_vitals()
	_build_top_right_status()
	_build_boss_hud()
	_build_onboarding_ribbon()

	_connect_signals()
	_initialize_state()


func _exit_tree() -> void:
	_disconnect_signals()
	_disconnect_boss()


func _process(delta: float) -> void:
	_pulse_time += delta
	var tree_paused: bool = get_tree().paused

	_update_battery_visuals()
	_update_combo_timer_visuals()
	_update_boss_pulsing()
	_update_upgrade_badge_pulse()

	if not tree_paused and not _onboarding_dismissed and is_instance_valid(_onboarding_root) and _onboarding_root.visible:
		_onboarding_timer += delta
		if _onboarding_timer >= ONBOARDING_DURATION:
			_dismiss_onboarding()


func _input(event: InputEvent) -> void:
	if _onboarding_dismissed or get_tree().paused:
		return
	if event.is_action_pressed("Flashlight") or event.is_action_pressed("Attack"):
		_dismiss_onboarding()


# --- ASSET LOADING & HELPERS ---

func _load_assets() -> void:
	_font_pirata = load(FONT_PIRATA_PATH) as Font
	_font_pixel = load(FONT_PIXEL_PATH) as Font


func _hide_legacy_nodes() -> void:
	layer = 12
	if is_instance_valid(_legacy_hbox):
		_legacy_hbox.visible = true
	if is_instance_valid(_lifebar_sprite):
		_lifebar_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if is_instance_valid(_hearts_root):
		_hearts_root.visible = true
		_hearts_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _style_label(lbl: Label, font: Font, size: int, color: Color, shadow_offset: int = 2, outline_size: int = 2) -> void:
	if font != null:
		lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_shadow_color", COLOR_SHADOW)
	lbl.add_theme_constant_override("shadow_offset_x", shadow_offset)
	lbl.add_theme_constant_override("shadow_offset_y", shadow_offset)
	if outline_size > 0:
		lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.05, 0.94))
		lbl.add_theme_constant_override("outline_size", outline_size)


func _animate_pop(node: Control, peak_scale: float = 1.10, duration: float = 0.22) -> void:
	if not is_instance_valid(node):
		return
	var target_scale: float = lerpf(1.0, peak_scale, 0.45) if GameState.reduced_flashes else peak_scale
	node.pivot_offset = node.size * 0.5
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(node, "scale", Vector2(target_scale, target_scale), duration * 0.35) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector2.ONE, duration * 0.65) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# --- SETUP & SIGNAL WIRING ---

func _connect_signals() -> void:
	GameState.coins_changed.connect(_on_coins_changed)
	GameState.boss_battle_started.connect(_on_boss_battle_started)
	GameState.boss_battle_ended.connect(_on_boss_battle_ended)
	GameState.upgrades_changed.connect(_on_upgrades_changed)
	GameState.combo_changed.connect(_on_combo_changed)
	GameState.toast_requested.connect(_on_toast_requested)
	GameState.player_hud_updated.connect(_on_player_hud_updated)
	GameState.lore_updated.connect(_on_lore_updated)


func _disconnect_signals() -> void:
	if GameState.coins_changed.is_connected(_on_coins_changed):
		GameState.coins_changed.disconnect(_on_coins_changed)
	if GameState.boss_battle_started.is_connected(_on_boss_battle_started):
		GameState.boss_battle_started.disconnect(_on_boss_battle_started)
	if GameState.boss_battle_ended.is_connected(_on_boss_battle_ended):
		GameState.boss_battle_ended.disconnect(_on_boss_battle_ended)
	if GameState.upgrades_changed.is_connected(_on_upgrades_changed):
		GameState.upgrades_changed.disconnect(_on_upgrades_changed)
	if GameState.combo_changed.is_connected(_on_combo_changed):
		GameState.combo_changed.disconnect(_on_combo_changed)
	if GameState.toast_requested.is_connected(_on_toast_requested):
		GameState.toast_requested.disconnect(_on_toast_requested)
	if GameState.player_hud_updated.is_connected(_on_player_hud_updated):
		GameState.player_hud_updated.disconnect(_on_player_hud_updated)
	if GameState.lore_updated.is_connected(_on_lore_updated):
		GameState.lore_updated.disconnect(_on_lore_updated)


func _initialize_state() -> void:
	_current_max_health = GameState.get_player_max_health()
	_current_health = _current_max_health
	_sync_health_visuals(_current_health, _current_max_health, false)

	_last_coins = GameState.coins
	_on_coins_changed(GameState.coins)
	_on_lore_updated(GameState.get_discovered_lore_count(), GameState.TOTAL_LORE_ENTRIES)
	_on_combo_changed(GameState.combo_count, GameState.get_combo_multiplier())

	if is_instance_valid(_level_label):
		_level_label.text = GameState.get_level_display_name()


func _build_overlay_layer() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "HudOverlayLayer"
	_hud_layer.layer = 12
	_hud_layer.offset = Vector2.ZERO
	_hud_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_hud_layer)

	_hud_root = Control.new()
	_hud_root.name = "HudRoot"
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_hud_root)


# --- TOP-LEFT: ORNATE DARK-FANTASY VITAL CLUSTER (NO DASH BAR) ---

func _build_top_left_vitals() -> void:
	var cluster := Control.new()
	cluster.name = "TopLeftVitalCluster"
	cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cluster.anchor_left = 0.0
	cluster.anchor_top = 0.0
	cluster.anchor_right = 0.0
	cluster.anchor_bottom = 0.0
	cluster.offset_left = 20.0
	cluster.offset_top = 18.0
	cluster.offset_right = 340.0
	cluster.offset_bottom = 108.0
	_hud_root.add_child(cluster)

	# Right of original gilded portrait, below skull sockets: Lantern Energy Bar
	var base_off: Vector2 = self.offset
	var lantern_row := HBoxContainer.new()
	lantern_row.name = "LanternRow"
	lantern_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lantern_row.position = Vector2(base_off.x + 96.0 - 20.0, base_off.y + 88.0 - 18.0)
	lantern_row.add_theme_constant_override("separation", 5)
	cluster.add_child(lantern_row)

	var lantern_icon := TextureRect.new()
	lantern_icon.name = "LanternIcon"
	lantern_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lantern_icon.texture = load(TEX_ICON_LANTERN_PATH) as Texture2D
	lantern_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	lantern_icon.custom_minimum_size = Vector2(16.0, 16.0)
	lantern_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lantern_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lantern_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lantern_row.add_child(lantern_icon)

	var lantern_holder := Control.new()
	lantern_holder.name = "LanternBarHolder"
	lantern_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lantern_holder.custom_minimum_size = Vector2(156.0, 16.0)
	lantern_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lantern_row.add_child(lantern_holder)

	var lantern_frame := TextureRect.new()
	lantern_frame.name = "LanternBarFrame"
	lantern_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lantern_frame.texture = load(TEX_LANTERN_FRAME_PATH) as Texture2D
	lantern_frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	lantern_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lantern_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lantern_frame.stretch_mode = TextureRect.STRETCH_SCALE
	lantern_holder.add_child(lantern_frame)

	# Inner lantern cavity (exact pixel bounds inside hud_bar_lantern_frame.png: x=4..143, y=4..11)
	_battery_fill_sb = StyleBoxFlat.new()
	_battery_fill_sb.bg_color = COLOR_LANTERN_AMBER
	_battery_fill_sb.border_width_top = 1
	_battery_fill_sb.border_color = Color("#FFE394")

	_battery_bar = ProgressBar.new()
	_battery_bar.name = "LanternFillBar"
	_battery_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battery_bar.show_percentage = false
	_battery_bar.max_value = 100.0
	_battery_bar.value = 100.0
	_battery_bar.position = Vector2(4.0, 4.0)
	_battery_bar.size = Vector2(140.0, 8.0)
	_battery_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_battery_bar.add_theme_stylebox_override("fill", _battery_fill_sb)
	lantern_holder.add_child(_battery_bar)

	_battery_overheat_icon = TextureRect.new()
	_battery_overheat_icon.name = "LanternOverheatIcon"
	_battery_overheat_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_battery_overheat_icon.texture = load(TEX_ICON_LANTERN_OVERHEAT_PATH) as Texture2D
	_battery_overheat_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_battery_overheat_icon.custom_minimum_size = Vector2(20.0, 20.0)
	_battery_overheat_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_battery_overheat_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_battery_overheat_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_battery_overheat_icon.visible = false
	lantern_row.add_child(_battery_overheat_icon)


# --- TOP-RIGHT: LEVEL NAME, FILIGREE COUNTER BOX & COMBO ---

func _build_top_right_status() -> void:
	var margin := MarginContainer.new()
	margin.name = "TopRightMargin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.anchor_left = 1.0
	margin.anchor_top = 0.0
	margin.anchor_right = 1.0
	margin.anchor_bottom = 0.0
	margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	margin.grow_vertical = Control.GROW_DIRECTION_END
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_right", 24)
	_hud_root.add_child(margin)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	# Level Name hidden to keep top-right minimalist
	_level_label = Label.new()
	_level_label.name = "LevelNameLabel"
	_level_label.text = GameState.get_level_display_name()
	_level_label.visible = false
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_level_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_style_label(_level_label, _font_pirata, 19, COLOR_IVORY, 2, 2)
	col.add_child(_level_label)

	# Compact Filigree Dark Counter Box — Moon Coins only
	_counter_box = PanelContainer.new()
	_counter_box.name = "FiligreeCounterBox"
	_counter_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_counter_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	_counter_box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var filigree_tex: Texture2D = load(TEX_PANEL_FILIGREE_PATH) as Texture2D
	if filigree_tex != null:
		var box_sb := StyleBoxTexture.new()
		box_sb.texture = filigree_tex
		box_sb.texture_margin_left = 12.0
		box_sb.texture_margin_right = 12.0
		box_sb.texture_margin_top = 10.0
		box_sb.texture_margin_bottom = 10.0
		box_sb.content_margin_left = 10.0
		box_sb.content_margin_right = 12.0
		box_sb.content_margin_top = 5.0
		box_sb.content_margin_bottom = 5.0
		_counter_box.add_theme_stylebox_override("panel", box_sb)
	else:
		var fallback_sb := StyleBoxFlat.new()
		fallback_sb.bg_color = Color(0.08, 0.07, 0.10, 0.90)
		fallback_sb.border_color = COLOR_GOLD_RULE
		fallback_sb.set_border_width_all(1)
		fallback_sb.content_margin_left = 10.0
		fallback_sb.content_margin_right = 12.0
		fallback_sb.content_margin_top = 5.0
		fallback_sb.content_margin_bottom = 5.0
		_counter_box.add_theme_stylebox_override("panel", fallback_sb)
	col.add_child(_counter_box)

	var counter_row := HBoxContainer.new()
	counter_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counter_row.add_theme_constant_override("separation", 7)
	_counter_box.add_child(counter_row)

	var coin_icon := TextureRect.new()
	coin_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_icon.texture = load(TEX_COIN_PATH) as Texture2D
	coin_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coin_icon.custom_minimum_size = Vector2(18.0, 18.0)
	coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	counter_row.add_child(coin_icon)

	_coin_label = Label.new()
	_coin_label.name = "CoinCountLabel"
	_coin_label.text = "0"
	_coin_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_coin_label.custom_minimum_size = Vector2(20.0, 0.0)
	_style_label(_coin_label, _font_pixel, 18, Color("#DCEAF8"), 1, 2)
	counter_row.add_child(_coin_label)

	# Lore counter kept hidden to avoid top-right HUD clutter
	_lore_sep = ColorRect.new()
	_lore_sep.name = "LoreSeparator"
	_lore_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lore_sep.visible = false
	_lore_sep.custom_minimum_size = Vector2(1.0, 16.0)
	_lore_sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lore_sep.color = Color(COLOR_GOLD_RULE.r, COLOR_GOLD_RULE.g, COLOR_GOLD_RULE.b, 0.55)
	counter_row.add_child(_lore_sep)

	_lore_group = HBoxContainer.new()
	_lore_group.name = "LoreCountGroup"
	_lore_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lore_group.visible = false
	_lore_group.add_theme_constant_override("separation", 5)
	counter_row.add_child(_lore_group)

	var lore_icon := TextureRect.new()
	lore_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lore_icon.texture = load(TEX_ICON_LORE_PATH) as Texture2D
	lore_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	lore_icon.custom_minimum_size = Vector2(16.0, 16.0)
	lore_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lore_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lore_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lore_group.add_child(lore_icon)

	_lore_label = Label.new()
	_lore_label.name = "LoreCountLabel"
	_lore_label.text = "0/%d" % GameState.TOTAL_LORE_ENTRIES
	_style_label(_lore_label, _font_pixel, 15, COLOR_MUTED, 1, 2)
	_lore_group.add_child(_lore_label)

	# Discreet Golden Ascension Point Indicator (visible only while current stage upgrade is unclaimed)
	_upgrade_badge = PanelContainer.new()
	_upgrade_badge.name = "AscensionPointBadge"
	_upgrade_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_upgrade_badge.size_flags_horizontal = Control.SIZE_SHRINK_END
	_upgrade_badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Color(0.08, 0.06, 0.11, 0.88)
	badge_sb.border_color = COLOR_GOLD
	badge_sb.set_border_width_all(1)
	badge_sb.set_corner_radius_all(3)
	badge_sb.content_margin_left = 8.0
	badge_sb.content_margin_right = 8.0
	badge_sb.content_margin_top = 3.0
	badge_sb.content_margin_bottom = 3.0
	_upgrade_badge.add_theme_stylebox_override("panel", badge_sb)
	var badge_lbl := Label.new()
	badge_lbl.name = "AscensionBadgeLabel"
	badge_lbl.text = "✦ [U]"
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_label(badge_lbl, _font_pixel, 14, COLOR_GOLD, 1, 2)
	_upgrade_badge.add_child(badge_lbl)
	_upgrade_badge.visible = GameState.has_available_stage_upgrade()
	col.add_child(_upgrade_badge)

	# Ultra-clean frameless Combo Counter (only visible when combo >= 2: "x2", "x3", ...)
	_combo_box = VBoxContainer.new()
	_combo_box.name = "ComboReadout"
	_combo_box.visible = false
	_combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	_combo_box.add_theme_constant_override("separation", 0)
	col.add_child(_combo_box)

	var combo_top := HBoxContainer.new()
	combo_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combo_top.size_flags_horizontal = Control.SIZE_SHRINK_END
	combo_top.add_theme_constant_override("separation", 0)
	_combo_box.add_child(combo_top)

	_combo_label = Label.new()
	_combo_label.text = "x2"
	_style_label(_combo_label, _font_pirata, 24, COLOR_GOLD, 2, 2)
	combo_top.add_child(_combo_label)

	_combo_mult_label = Label.new()
	_combo_mult_label.text = ""
	_combo_mult_label.visible = false
	_combo_mult_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_style_label(_combo_mult_label, _font_pixel, 15, COLOR_MUTED, 1, 2)
	combo_top.add_child(_combo_mult_label)

	_combo_timer_bar = ProgressBar.new()
	_combo_timer_bar.visible = false
	_combo_timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_timer_bar.show_percentage = false
	_combo_timer_bar.max_value = 100.0
	_combo_timer_bar.value = 100.0
	_combo_timer_bar.custom_minimum_size = Vector2(92.0, 3.0)
	_combo_timer_bar.size_flags_horizontal = Control.SIZE_SHRINK_END

	var combo_bg := StyleBoxFlat.new()
	combo_bg.bg_color = Color(0.07, 0.055, 0.08, 0.85)
	_combo_timer_bar.add_theme_stylebox_override("background", combo_bg)

	_combo_timer_fill = StyleBoxFlat.new()
	_combo_timer_fill.bg_color = COLOR_GOLD
	_combo_timer_bar.add_theme_stylebox_override("fill", _combo_timer_fill)
	_combo_box.add_child(_combo_timer_bar)


# --- BOTTOM-CENTER: ORNATE BOSS HEALTH BAR ---

func _build_boss_hud() -> void:
	_boss_container = VBoxContainer.new()
	_boss_container.name = "BossHudContainer"
	_boss_container.visible = false
	_boss_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_container.anchor_left = 0.5
	_boss_container.anchor_right = 0.5
	_boss_container.anchor_top = 1.0
	_boss_container.anchor_bottom = 1.0
	_boss_container.offset_left = -250.0
	_boss_container.offset_right = 250.0
	_boss_container.offset_top = -102.0
	_boss_container.offset_bottom = -18.0
	_boss_container.add_theme_constant_override("separation", 2)
	_hud_root.add_child(_boss_container)

	# Boss Name in PirataOne-Regular (24px, antique gold #F2D27A)
	_boss_title = Label.new()
	_boss_title.name = "BossTitle"
	_boss_title.text = "Guardião do Véu"
	_boss_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_boss_title, _font_pirata, 24, COLOR_GOLD, 2, 3)
	_boss_container.add_child(_boss_title)

	# Ornate 480x36 Boss Bar centered
	var bar_center := CenterContainer.new()
	bar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_container.add_child(bar_center)

	var boss_bar_holder := Control.new()
	boss_bar_holder.name = "BossBarOrnateHolder"
	boss_bar_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar_holder.custom_minimum_size = Vector2(480.0, 36.0)
	bar_center.add_child(boss_bar_holder)

	var boss_frame_tex: Texture2D = load(TEX_BOSS_FRAME_PATH) as Texture2D
	var boss_frame := TextureRect.new()
	boss_frame.name = "BossBarOrnateFrame"
	boss_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_frame.texture = boss_frame_tex
	boss_frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	boss_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boss_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	boss_frame.stretch_mode = TextureRect.STRETCH_SCALE
	boss_bar_holder.add_child(boss_frame)

	# Inner HP cavity (exact pixel bounds inside boss_bar_ornate_frame.png: x=30..449, y=12..23)
	var boss_cavity := Control.new()
	boss_cavity.name = "BossHpCavity"
	boss_cavity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_cavity.position = Vector2(30.0, 12.0)
	boss_cavity.size = Vector2(420.0, 12.0)
	boss_bar_holder.add_child(boss_cavity)

	var boss_trail_sb := StyleBoxFlat.new()
	boss_trail_sb.bg_color = COLOR_TRAIL

	_boss_hp_trail_bar = ProgressBar.new()
	_boss_hp_trail_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_trail_bar.show_percentage = false
	_boss_hp_trail_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_hp_trail_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_boss_hp_trail_bar.add_theme_stylebox_override("fill", boss_trail_sb)
	boss_cavity.add_child(_boss_hp_trail_bar)

	var boss_fill_sb := StyleBoxFlat.new()
	boss_fill_sb.bg_color = COLOR_CRIMSON
	boss_fill_sb.border_width_top = 2
	boss_fill_sb.border_color = COLOR_CRIMSON_BRIGHT

	_boss_hp_bar = ProgressBar.new()
	_boss_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_hp_bar.show_percentage = false
	_boss_hp_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_boss_hp_bar.add_theme_stylebox_override("fill", boss_fill_sb)
	boss_cavity.add_child(_boss_hp_bar)

	# Overlay central ruby crest & quarter ticks on top of fill so HP flows cleanly behind the jewel
	if boss_frame_tex != null:
		var crest_atlas := AtlasTexture.new()
		crest_atlas.atlas = boss_frame_tex
		crest_atlas.region = Rect2(224.0, 0.0, 32.0, 36.0)
		var crest_overlay := TextureRect.new()
		crest_overlay.name = "BossBarRubyCrest"
		crest_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crest_overlay.texture = crest_atlas
		crest_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		crest_overlay.position = Vector2(224.0, 0.0)
		crest_overlay.size = Vector2(32.0, 36.0)
		crest_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crest_overlay.stretch_mode = TextureRect.STRETCH_SCALE
		boss_bar_holder.add_child(crest_overlay)

		for tick_x: float in [134.0, 344.0]:
			var tick := ColorRect.new()
			tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tick.position = Vector2(tick_x, 12.0)
			tick.size = Vector2(2.0, 12.0)
			tick.color = Color("#C9A24B")
			boss_bar_holder.add_child(tick)

	# Sleek thin Veil Armor bar tucked right underneath + Stagger/Broken banner
	var armor_slot := Control.new()
	armor_slot.name = "BossArmorSlot"
	armor_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	armor_slot.custom_minimum_size = Vector2(420.0, 18.0)
	armor_slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_container.add_child(armor_slot)

	var armor_frame_sb := StyleBoxFlat.new()
	armor_frame_sb.bg_color = Color(0.06, 0.05, 0.09, 0.90)
	armor_frame_sb.border_color = COLOR_GOLD_RULE
	armor_frame_sb.set_border_width_all(1)
	armor_frame_sb.content_margin_left = 1.0
	armor_frame_sb.content_margin_right = 1.0
	armor_frame_sb.content_margin_top = 1.0
	armor_frame_sb.content_margin_bottom = 1.0

	_boss_armor_frame = PanelContainer.new()
	_boss_armor_frame.name = "BossArmorFrame"
	_boss_armor_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_armor_frame.anchor_left = 0.0
	_boss_armor_frame.anchor_right = 1.0
	_boss_armor_frame.anchor_top = 0.0
	_boss_armor_frame.anchor_bottom = 0.0
	_boss_armor_frame.offset_top = 1.0
	_boss_armor_frame.offset_bottom = 8.0
	_boss_armor_frame.add_theme_stylebox_override("panel", armor_frame_sb)
	armor_slot.add_child(_boss_armor_frame)

	var armor_fill_sb := StyleBoxFlat.new()
	armor_fill_sb.bg_color = COLOR_VEIL_AZURE

	_boss_armor_bar = ProgressBar.new()
	_boss_armor_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_armor_bar.show_percentage = false
	_boss_armor_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_armor_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_boss_armor_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_boss_armor_bar.add_theme_stylebox_override("fill", armor_fill_sb)
	_boss_armor_frame.add_child(_boss_armor_bar)

	_boss_broken_label = Label.new()
	_boss_broken_label.name = "BossBrokenLabel"
	_boss_broken_label.visible = false
	_boss_broken_label.text = "VÉU ROMPIDO"
	_boss_broken_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_broken_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_broken_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(_boss_broken_label, _font_pixel, 15, COLOR_GOLD, 1, 2)
	armor_slot.add_child(_boss_broken_label)


# --- BOTTOM-CENTER: SUBTLE ONBOARDING RIBBON (FASE 1 ONLY) ---

func _build_onboarding_ribbon() -> void:
	# Disabled to eliminate onboarding wall-of-text clutter in gameplay.
	_onboarding_dismissed = true
	return


func _dismiss_onboarding() -> void:
	if _onboarding_dismissed:
		return
	_onboarding_dismissed = true
	if not is_instance_valid(_onboarding_root):
		return
	var tw: Tween = create_tween()
	tw.tween_property(_onboarding_root, "modulate:a", 0.0, 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_onboarding_root):
			_onboarding_root.visible = false
	)


# --- ORIGINAL GILDED LIFEBAR SYNC ---

func _sync_health_visuals(health: int, max_health: int, _animate_damage: bool) -> void:
	var clamped_max: int = clampi(max_health, 1, 5)
	var clamped_hp: int = clampi(health, 0, clamped_max)

	if is_instance_valid(_lifebar_sprite):
		var ratio_lost: float = float(clamped_max - clamped_hp) / float(maxi(1, clamped_max))
		_lifebar_sprite.frame = clampi(int(round(ratio_lost * 3.0)), 0, 3)


# --- LIVE STATE HANDLERS ---

func _on_player_hud_updated(
	health: int,
	max_health: int,
	_dash_ratio: float,
	battery_ratio: float,
	battery_overheated: bool
) -> void:
	# Note: _dash_ratio is intentionally ignored (dash bar & icon removed per user request).
	var prev_hp: int = _current_health
	var prev_max: int = _current_max_health
	_has_received_player_hud = true

	if health != prev_hp or max_health != prev_max:
		_sync_health_visuals(health, max_health, health < prev_hp)

	_current_health = health
	_current_max_health = max_health
	_battery_ratio = clampf(battery_ratio, 0.0, 1.0)
	_battery_overheated = battery_overheated

	if is_instance_valid(_battery_bar):
		_battery_bar.value = _battery_ratio * 100.0


func _on_upgrades_changed() -> void:
	var new_max: int = GameState.get_player_max_health()
	if not _has_received_player_hud:
		_current_health = new_max
	else:
		_current_health = mini(_current_health + maxi(0, new_max - _current_max_health), new_max)
	_current_max_health = new_max
	_sync_health_visuals(_current_health, _current_max_health, false)
	if is_instance_valid(_upgrade_badge):
		_upgrade_badge.visible = GameState.has_available_stage_upgrade()


func _on_coins_changed(total: int) -> void:
	if is_instance_valid(_coin_label):
		_coin_label.text = str(total)
	if _last_coins >= 0 and total != _last_coins and is_instance_valid(_counter_box):
		_animate_pop(_counter_box, 1.09, 0.22)
	_last_coins = total


func _on_lore_updated(discovered_count: int, total_count: int) -> void:
	if is_instance_valid(_lore_sep):
		_lore_sep.visible = false
	if is_instance_valid(_lore_group):
		_lore_group.visible = false
	if is_instance_valid(_lore_label):
		_lore_label.text = "%d/%d" % [discovered_count, total_count]
	_last_lore_count = discovered_count


func _on_combo_changed(combo: int, _multiplier: float) -> void:
	if not is_instance_valid(_combo_box):
		return
	if combo < 2:
		if _combo_box.visible:
			var tw: Tween = create_tween()
			tw.tween_property(_combo_box, "modulate:a", 0.0, 0.24)
			tw.tween_callback(func() -> void:
				if is_instance_valid(_combo_box) and GameState.combo_count < 2:
					_combo_box.visible = false
					_combo_box.modulate.a = 1.0
			)
		return

	_combo_box.visible = true
	_combo_box.modulate.a = 1.0

	var tier_color: Color = _get_combo_color(combo)
	_combo_label.text = "x%d" % combo
	_combo_label.add_theme_color_override("font_color", tier_color)
	if is_instance_valid(_combo_mult_label):
		_combo_mult_label.visible = false
	if is_instance_valid(_combo_timer_bar):
		_combo_timer_bar.visible = false

	var pop_scale: float = clampf(1.09 + float(mini(combo, 10)) * 0.014, 1.09, 1.24)
	_animate_pop(_combo_box, pop_scale, 0.22)


func _get_combo_color(combo: int) -> Color:
	if combo >= 8:
		return COLOR_CRIMSON_BRIGHT
	if combo >= 5:
		return COLOR_GOLD
	return COLOR_LANTERN_AMBER


# --- PER-FRAME VISUAL UPDATES ---

func _update_battery_visuals() -> void:
	if not is_instance_valid(_battery_bar):
		return

	if is_instance_valid(_battery_overheat_icon):
		_battery_overheat_icon.visible = _battery_overheated

	if _battery_overheated:
		var pulse_speed: float = 2.4 if GameState.reduced_flashes else 5.2
		var wave: float = 0.5 + 0.5 * sin(_pulse_time * pulse_speed)
		var pulse: float = 0.72 + 0.28 * wave
		if _battery_fill_sb != null:
			_battery_fill_sb.bg_color = COLOR_LANTERN_OVERHEAT
			_battery_fill_sb.border_color = Color("#FF7575")
		_battery_bar.modulate = Color(1.0, 0.85, 0.85, pulse)
		if is_instance_valid(_battery_overheat_icon):
			_battery_overheat_icon.modulate = Color(
				1.0,
				lerpf(0.32, 0.76, wave),
				lerpf(0.22, 0.28, wave),
				pulse
			)
	elif _battery_ratio < 0.22:
		var flicker_speed: float = 3.0 if GameState.reduced_flashes else 7.2
		var alpha: float = lerpf(0.66, 1.0, 0.5 + 0.5 * sin(_pulse_time * flicker_speed))
		if _battery_fill_sb != null:
			_battery_fill_sb.bg_color = COLOR_LANTERN_AMBER
			_battery_fill_sb.border_color = Color("#FFE394")
		_battery_bar.modulate = Color(1.0, 0.90, 0.75, alpha)
	else:
		if _battery_fill_sb != null:
			_battery_fill_sb.bg_color = COLOR_LANTERN_AMBER
			_battery_fill_sb.border_color = Color("#FFE394")
		_battery_bar.modulate = Color.WHITE


func _update_combo_timer_visuals() -> void:
	if not is_instance_valid(_combo_box) or not _combo_box.visible:
		return
	if is_instance_valid(_combo_timer_bar) and GameState.COMBO_TIMEOUT > 0.0:
		var ratio: float = clampf(GameState.combo_timer / GameState.COMBO_TIMEOUT, 0.0, 1.0)
		_combo_timer_bar.value = ratio * 100.0


func _update_boss_pulsing() -> void:
	if not is_instance_valid(_boss_container) or not _boss_container.visible:
		return
	if _boss_shield_broken and is_instance_valid(_boss_broken_label):
		var pulse_speed: float = 2.0 if GameState.reduced_flashes else 4.0
		var pulse: float = 0.74 + 0.26 * (0.5 + 0.5 * sin(_pulse_time * pulse_speed))
		_boss_broken_label.modulate.a = pulse


func _update_upgrade_badge_pulse() -> void:
	if not is_instance_valid(_upgrade_badge):
		return
	var should_show: bool = GameState.has_available_stage_upgrade()
	if _upgrade_badge.visible != should_show:
		_upgrade_badge.visible = should_show
	if not should_show:
		return
	var speed: float = 1.6 if GameState.reduced_flashes else 3.2
	var wave: float = 0.5 + 0.5 * sin(_pulse_time * speed)
	_upgrade_badge.modulate = Color(1.0, 0.96 + 0.04 * wave, 0.86 + 0.14 * wave, 0.78 + 0.22 * wave)


# --- CEREMONIAL BANNER QUEUE ---

func _on_toast_requested(_title: String, _subtitle: String, _accent: Color) -> void:
	# Disabled to keep gameplay HUD clean and free of noisy text banners.
	return


# --- BOSS HUD ---

func _on_boss_battle_started(boss: Node) -> void:
	_dismiss_onboarding()
	_disconnect_boss()
	_boss_ref = boss
	_boss_in_phase_two = false
	_boss_shield_broken = false
	_boss_is_staggered = false

	if not is_instance_valid(_boss_ref):
		return

	if _boss_ref.has_signal("health_changed"):
		_boss_ref.health_changed.connect(_on_boss_health_changed)
	if _boss_ref.has_signal("armor_changed"):
		_boss_ref.armor_changed.connect(_on_boss_armor_changed)
	if _boss_ref.has_signal("phase_changed"):
		_boss_ref.phase_changed.connect(_on_boss_phase_changed)
	if _boss_ref.has_signal("stagger_changed"):
		_boss_ref.stagger_changed.connect(_on_boss_stagger_changed)

	var max_hp: int = maxi(1, int(_boss_ref.get("max_health")))
	var cur_hp: int = clampi(int(_boss_ref.get("current_health")), 0, max_hp)

	if is_instance_valid(_boss_hp_trail_bar):
		_boss_hp_trail_bar.max_value = float(max_hp)
		_boss_hp_trail_bar.value = float(cur_hp)
	_on_boss_health_changed(cur_hp, max_hp)

	if _boss_ref.has_method("get_armor_value") and _boss_ref.has_method("get_armor_max"):
		_on_boss_armor_changed(float(_boss_ref.get_armor_value()), float(_boss_ref.get_armor_max()))
	if _boss_ref.has_method("is_staggered"):
		_on_boss_stagger_changed(bool(_boss_ref.call("is_staggered")))

	_update_boss_title(false)

	_boss_container.visible = true
	_boss_container.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(_boss_container, "modulate:a", 1.0, 0.55) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)


func _on_boss_battle_ended(_victory: bool) -> void:
	_disconnect_boss()
	_boss_is_staggered = false
	if is_instance_valid(_boss_container) and _boss_container.visible:
		var tw: Tween = create_tween()
		tw.tween_property(_boss_container, "modulate:a", 0.0, 0.42)
		tw.tween_callback(func() -> void:
			if is_instance_valid(_boss_container):
				_boss_container.visible = false
		)


func _disconnect_boss() -> void:
	if is_instance_valid(_boss_ref):
		if _boss_ref.has_signal("health_changed") and _boss_ref.health_changed.is_connected(_on_boss_health_changed):
			_boss_ref.health_changed.disconnect(_on_boss_health_changed)
		if _boss_ref.has_signal("armor_changed") and _boss_ref.armor_changed.is_connected(_on_boss_armor_changed):
			_boss_ref.armor_changed.disconnect(_on_boss_armor_changed)
		if _boss_ref.has_signal("phase_changed") and _boss_ref.phase_changed.is_connected(_on_boss_phase_changed):
			_boss_ref.phase_changed.disconnect(_on_boss_phase_changed)
		if _boss_ref.has_signal("stagger_changed") and _boss_ref.stagger_changed.is_connected(_on_boss_stagger_changed):
			_boss_ref.stagger_changed.disconnect(_on_boss_stagger_changed)
	_boss_ref = null


func _on_boss_health_changed(current: int, max_val: int) -> void:
	var safe_max: float = maxf(1.0, float(max_val))
	var safe_cur: float = clampf(float(current), 0.0, safe_max)

	if is_instance_valid(_boss_hp_bar):
		_boss_hp_bar.max_value = safe_max
		_boss_hp_bar.value = safe_cur

	if is_instance_valid(_boss_hp_trail_bar):
		_boss_hp_trail_bar.max_value = safe_max
		if _boss_trail_tween != null and _boss_trail_tween.is_running():
			_boss_trail_tween.kill()
		if safe_cur >= _boss_hp_trail_bar.value:
			_boss_hp_trail_bar.value = safe_cur
		else:
			_boss_trail_tween = create_tween()
			_boss_trail_tween.tween_interval(0.22)
			_boss_trail_tween.tween_property(_boss_hp_trail_bar, "value", safe_cur, 0.58) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_check_boss_phase(current, max_val)


func _on_boss_phase_changed(new_phase: int) -> void:
	if new_phase >= 2 and not _boss_in_phase_two:
		_boss_in_phase_two = true
		_update_boss_title(true)


func _on_boss_stagger_changed(staggered: bool) -> void:
	_boss_is_staggered = staggered
	_refresh_boss_broken_text()
	if _boss_is_staggered and is_instance_valid(_boss_broken_label) and _boss_broken_label.visible:
		_animate_pop(_boss_broken_label, 1.08, 0.25)


func _check_boss_phase(current: int, max_val: int) -> void:
	if _boss_in_phase_two:
		return
	var entered_p2: bool = false
	if is_instance_valid(_boss_ref):
		var p_val: Variant = _boss_ref.get("phase")
		if p_val != null and int(p_val) >= 2:
			entered_p2 = true
		elif bool(_boss_ref.get("souls_summoned")):
			entered_p2 = true
	if not entered_p2 and max_val > 0 and current > 0 and current <= int(float(max_val) * 0.5):
		entered_p2 = true

	if entered_p2:
		_boss_in_phase_two = true
		_update_boss_title(true)


func _update_boss_title(animate: bool) -> void:
	if not is_instance_valid(_boss_title):
		return
	if _boss_in_phase_two:
		_boss_title.text = "Guardião do Véu — Fúria do Véu"
		_boss_title.add_theme_color_override("font_color", COLOR_CRIMSON_BRIGHT)
		if animate:
			_animate_pop(_boss_title, 1.06, 0.30)
	else:
		_boss_title.text = "Guardião do Véu"
		_boss_title.add_theme_color_override("font_color", COLOR_GOLD)


func _refresh_boss_broken_text() -> void:
	if not is_instance_valid(_boss_broken_label):
		return
	if _boss_is_staggered:
		_boss_broken_label.text = "VÉU ROMPIDO — ATORDOADO (1.5× DANO)"
		_boss_broken_label.add_theme_color_override("font_color", COLOR_GOLD)
	else:
		_boss_broken_label.text = "VÉU ROMPIDO"
		_boss_broken_label.add_theme_color_override("font_color", COLOR_LANTERN_AMBER)


func _on_boss_armor_changed(current: float, max_val: float) -> void:
	var safe_max: float = maxf(0.1, max_val)
	var safe_cur: float = clampf(current, 0.0, safe_max)
	var is_broken: bool = safe_cur <= 0.01

	if is_instance_valid(_boss_armor_bar):
		_boss_armor_bar.max_value = safe_max
		_boss_armor_bar.value = safe_cur
	if is_instance_valid(_boss_armor_frame):
		_boss_armor_frame.visible = not is_broken

	_refresh_boss_broken_text()
	if is_instance_valid(_boss_broken_label):
		_boss_broken_label.visible = is_broken
		if is_broken and not _boss_shield_broken:
			_animate_pop(_boss_broken_label, 1.08, 0.25)

	_boss_shield_broken = is_broken
