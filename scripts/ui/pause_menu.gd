extends CanvasLayer

## Compact Graveyard Keeper-style Pause Modal (panel_gk_pause.png, ~360px wide).
## Features PirataOne-Regular header, stacked btn_gk_* commands (Continuar, Opções,
## Reiniciar Fase, Menu Principal), and a clean toggleable inline Options view
## preserving all audio sliders, accessibility toggles, and screen overlap guards.

@onready var root_control: Control = $Root
@onready var dim_rect: ColorRect = $Root/Dim
@onready var panel: PanelContainer = $Root/CenterContainer/Panel
@onready var panel_margin: MarginContainer = $Root/CenterContainer/Panel/MarginContainer
@onready var vbox: VBoxContainer = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer
@onready var title_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/Title
@onready var level_sub_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/LevelSubLabel
@onready var upgrades_panel: PanelContainer = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/UpgradesSummaryPanel
@onready var upgrades_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/UpgradesSummaryPanel/UpgradesSummaryLabel
@onready var resume_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ResumeButton
@onready var checkpoint_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/CheckpointButton
@onready var menu_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/MenuButton
@onready var divider: HSeparator = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/HSeparator
@onready var audio_box: VBoxContainer = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox
@onready var acc_box: VBoxContainer = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AccessibilityBox
@onready var music_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/MusicRow/Label
@onready var music_slider: HSlider = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/MusicRow/MusicSlider
@onready var music_value_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/MusicRow/MusicValue
@onready var sfx_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/SfxRow/Label
@onready var sfx_slider: HSlider = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/SfxRow/SfxSlider
@onready var sfx_value_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/SfxRow/SfxValue
@onready var shake_check: CheckButton = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AccessibilityBox/ShakeCheck
@onready var flashes_check: CheckButton = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AccessibilityBox/FlashesCheck
@onready var hint_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/Hint

var _options_button: Button = null
var _back_button: Button = null
var _options_section: VBoxContainer = null
var _is_open: bool = false
var _options_open: bool = false
var _syncing_controls: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	root_control.visible = false
	root_control.theme = UnveilTheme.build_theme()

	_restructure_layout()
	_apply_theme()
	_sync_controls_from_state()
	_refresh_summary()
	_set_options_view(false)
	_wire_focus_neighbors()

	resume_button.pressed.connect(_on_resume_pressed)
	if is_instance_valid(_options_button):
		_options_button.pressed.connect(_on_options_pressed)
	if is_instance_valid(_back_button):
		_back_button.pressed.connect(_on_back_from_options_pressed)
	checkpoint_button.pressed.connect(_on_checkpoint_pressed)
	menu_button.pressed.connect(_on_menu_pressed)
	music_slider.value_changed.connect(_on_music_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)
	shake_check.toggled.connect(_on_shake_toggled)
	flashes_check.toggled.connect(_on_flashes_toggled)

	GameState.accessibility_changed.connect(_sync_controls_from_state)
	GameState.upgrades_changed.connect(_refresh_summary)


func _exit_tree() -> void:
	if GameState.accessibility_changed.is_connected(_sync_controls_from_state):
		GameState.accessibility_changed.disconnect(_sync_controls_from_state)
	if GameState.upgrades_changed.is_connected(_refresh_summary):
		GameState.upgrades_changed.disconnect(_refresh_summary)


func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("Pause") or (_is_open and event.is_action_pressed("ui_cancel"))):
		return
	if _is_open and _options_open:
		_on_back_from_options_pressed()
		get_viewport().set_input_as_handled()
		return
	if _is_blocked_by_other_screen():
		return
	toggle_pause()
	get_viewport().set_input_as_handled()


func _is_blocked_by_other_screen() -> bool:
	var tree: SceneTree = get_tree()
	if tree == null:
		return true

	if tree.root.get_node_or_null("VictoryScreen") != null:
		return true

	var game: Node = tree.get_first_node_in_group("game")
	if is_instance_valid(game):
		if bool(game.get("is_player_dying")):
			return true
		var upgrade_menu: Node = game.get_node_or_null("UpgradeMenu")
		if is_instance_valid(upgrade_menu):
			if upgrade_menu is CanvasLayer and (upgrade_menu as CanvasLayer).visible:
				return true
			if upgrade_menu.has_method("is_menu_open") and bool(upgrade_menu.call("is_menu_open")):
				return true

	return false


func toggle_pause() -> void:
	if not _is_open and _is_blocked_by_other_screen():
		return

	_is_open = not _is_open
	root_control.visible = _is_open
	get_tree().paused = _is_open
	AudioManager.play_sfx("ui_click", 0.0, 0.0)

	if _is_open:
		_set_options_view(false)
		_sync_controls_from_state()
		_refresh_summary()
		call_deferred("_focus_and_animate")


func _focus_and_animate() -> void:
	if not _is_open:
		return
	UnveilTheme.animate_panel_in(panel, 0.20)
	if _options_open:
		music_slider.grab_focus()
	else:
		resume_button.grab_focus()


func _restructure_layout() -> void:
	# Compact centered Graveyard Keeper modal (~360px wide).
	panel.custom_minimum_size = Vector2(360.0, 0.0)
	panel_margin.add_theme_constant_override("margin_left", 26)
	panel_margin.add_theme_constant_override("margin_right", 26)
	panel_margin.add_theme_constant_override("margin_top", 22)
	panel_margin.add_theme_constant_override("margin_bottom", 22)
	vbox.add_theme_constant_override("separation", 8)

	# Insert "Opções" right after "Continuar".
	_options_button = Button.new()
	_options_button.name = "OptionsButton"
	_options_button.text = "Opções"
	vbox.add_child(_options_button)
	vbox.move_child(_options_button, resume_button.get_index() + 1)

	# Build clean toggleable inline Options container.
	_options_section = VBoxContainer.new()
	_options_section.name = "OptionsSection"
	_options_section.visible = false
	_options_section.add_theme_constant_override("separation", 10)
	vbox.add_child(_options_section)
	vbox.move_child(_options_section, divider.get_index())

	var audio_hdr := Label.new()
	audio_hdr.text = "ÁUDIO"
	UnveilTheme.apply_body_font(audio_hdr, 12, UnveilTheme.BRASS_HI)
	_options_section.add_child(audio_hdr)

	audio_box.reparent(_options_section)
	audio_box.add_theme_constant_override("separation", 8)

	_options_section.add_child(UnveilTheme.create_divider(240.0, 8.0))

	var acc_hdr := Label.new()
	acc_hdr.text = "ACESSIBILIDADE"
	UnveilTheme.apply_body_font(acc_hdr, 12, UnveilTheme.BRASS_HI)
	_options_section.add_child(acc_hdr)

	acc_box.reparent(_options_section)
	acc_box.add_theme_constant_override("separation", 6)

	var opt_spacer := Control.new()
	opt_spacer.custom_minimum_size = Vector2(0.0, 4.0)
	_options_section.add_child(opt_spacer)

	_back_button = Button.new()
	_back_button.name = "BackFromOptionsButton"
	_back_button.text = "Voltar"
	_back_button.custom_minimum_size = Vector2(240.0, 38.0)
	_back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back_button.add_theme_font_size_override("font_size", 15)
	_options_section.add_child(_back_button)


func _apply_theme() -> void:
	if is_instance_valid(dim_rect):
		dim_rect.color = Color(0.016, 0.018, 0.036, 0.78)

	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.add_theme_stylebox_override("panel", UnveilTheme.make_gk_pause_panel(0.0, 0.0))
	upgrades_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	upgrades_panel.add_theme_stylebox_override("panel", UnveilTheme.create_recessed_card(12.0, 8.0))

	title_label.text = "Pausa"
	UnveilTheme.apply_title_font(title_label, 34, UnveilTheme.GK_GOLD_HOVER)
	UnveilTheme.apply_text_shadow(title_label, 0.94, 2)

	# Filigree divider under header; hide generic HSeparator.
	var top_div: TextureRect = UnveilTheme.create_divider(250.0, 10.0)
	vbox.add_child(top_div)
	vbox.move_child(top_div, title_label.get_index() + 1)
	divider.visible = false

	UnveilTheme.apply_body_font(level_sub_label, 13, UnveilTheme.PARCHMENT_MUTED)
	UnveilTheme.apply_text_shadow(level_sub_label, 0.80, 1)

	UnveilTheme.apply_body_font(upgrades_label, 12, UnveilTheme.GK_IVORY)
	UnveilTheme.apply_text_shadow(upgrades_label, 0.76, 1)

	resume_button.text = "Continuar"
	if is_instance_valid(_options_button):
		_options_button.text = "Opções"
	checkpoint_button.text = "Voltar ao Checkpoint"
	menu_button.text = "Menu Principal"

	var action_buttons: Array[Button] = [
		resume_button,
		_options_button,
		checkpoint_button,
		menu_button,
		_back_button,
	]
	for btn: Button in action_buttons:
		if not is_instance_valid(btn):
			continue
		btn.custom_minimum_size = Vector2(260.0, 38.0)
		btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		btn.add_theme_font_size_override("font_size", 16)
		UnveilTheme.apply_iron_button(btn, btn == resume_button)

	UnveilTheme.apply_body_font(music_label, 14, UnveilTheme.GK_IVORY)
	UnveilTheme.apply_body_font(sfx_label, 14, UnveilTheme.GK_IVORY)
	UnveilTheme.apply_body_font(music_value_label, 13, UnveilTheme.PARCHMENT_MUTED)
	UnveilTheme.apply_body_font(sfx_value_label, 13, UnveilTheme.PARCHMENT_MUTED)
	UnveilTheme.style_slider(music_slider)
	UnveilTheme.style_slider(sfx_slider)

	shake_check.add_theme_font_size_override("font_size", 13)
	flashes_check.add_theme_font_size_override("font_size", 13)
	UnveilTheme.style_checkbox(shake_check)
	UnveilTheme.style_checkbox(flashes_check)

	if is_instance_valid(hint_label):
		hint_label.text = "[Esc] Continuar · [Shift] Esquivar · [RMB] Luz · [U] Altar"
		UnveilTheme.apply_body_font(hint_label, 11, UnveilTheme.PARCHMENT_MUTED)


func _set_options_view(show_options: bool) -> void:
	_options_open = show_options
	title_label.text = "Opções" if show_options else "Pausa"

	level_sub_label.visible = not show_options
	upgrades_panel.visible = not show_options
	resume_button.visible = not show_options
	if is_instance_valid(_options_button):
		_options_button.visible = not show_options
	checkpoint_button.visible = not show_options
	menu_button.visible = not show_options
	if is_instance_valid(hint_label):
		hint_label.visible = not show_options

	if is_instance_valid(_options_section):
		_options_section.visible = show_options


func _wire_focus_neighbors() -> void:
	var main_chain: Array[Control] = [
		resume_button,
		_options_button,
		checkpoint_button,
		menu_button,
	]
	for i: int in range(main_chain.size()):
		var cur: Control = main_chain[i]
		if not is_instance_valid(cur):
			continue
		var prev: Control = main_chain[(i - 1 + main_chain.size()) % main_chain.size()]
		var next: Control = main_chain[(i + 1) % main_chain.size()]
		cur.focus_neighbor_top = cur.get_path_to(prev)
		cur.focus_neighbor_bottom = cur.get_path_to(next)

	var opt_chain: Array[Control] = [
		music_slider,
		sfx_slider,
		shake_check,
		flashes_check,
		_back_button,
	]
	for i: int in range(opt_chain.size()):
		var cur: Control = opt_chain[i]
		if not is_instance_valid(cur):
			continue
		var prev: Control = opt_chain[(i - 1 + opt_chain.size()) % opt_chain.size()]
		var next: Control = opt_chain[(i + 1) % opt_chain.size()]
		cur.focus_neighbor_top = cur.get_path_to(prev)
		cur.focus_neighbor_bottom = cur.get_path_to(next)


func _sync_controls_from_state() -> void:
	_syncing_controls = true
	music_slider.value = AudioManager.music_volume
	sfx_slider.value = AudioManager.sfx_volume
	_update_volume_labels()
	shake_check.button_pressed = GameState.screen_shake_enabled
	flashes_check.button_pressed = GameState.reduced_flashes
	_syncing_controls = false


func _update_volume_labels() -> void:
	if is_instance_valid(music_value_label):
		music_value_label.text = "%d%%" % int(round(music_slider.value * 100.0))
	if is_instance_valid(sfx_value_label):
		sfx_value_label.text = "%d%%" % int(round(sfx_slider.value * 100.0))


func _refresh_summary() -> void:
	if is_instance_valid(level_sub_label):
		level_sub_label.text = GameState.get_level_display_name()
	if is_instance_valid(upgrades_label):
		upgrades_label.text = "Lâmina %d/%d · Lanterna %d/%d · Vigor %d/%d\nFragmentos: %d  ·  Lore: %d/%d" % [
			GameState.blade_level,
			GameState.MAX_UPGRADE_LEVEL,
			GameState.lantern_level,
			GameState.MAX_UPGRADE_LEVEL,
			GameState.vigor_level,
			GameState.MAX_UPGRADE_LEVEL,
			GameState.coins,
			GameState.get_discovered_lore_count(),
			GameState.TOTAL_LORE_ENTRIES,
		]


func _on_resume_pressed() -> void:
	if _is_open:
		toggle_pause()


func _on_options_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	_set_options_view(true)
	call_deferred("_focus_options_first")


func _focus_options_first() -> void:
	if is_instance_valid(music_slider):
		music_slider.grab_focus()


func _on_back_from_options_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	_set_options_view(false)
	call_deferred("_focus_options_button")


func _focus_options_button() -> void:
	if is_instance_valid(_options_button):
		_options_button.grab_focus()


func _on_checkpoint_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	_is_open = false
	_options_open = false
	root_control.visible = false
	get_tree().paused = false
	var game: Node = get_tree().get_first_node_in_group("game")
	if is_instance_valid(game) and game.has_method("respawn_from_checkpoint"):
		game.respawn_from_checkpoint()


func _on_menu_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	_is_open = false
	_options_open = false
	root_control.visible = false
	GameState.save_progress()
	GameState.return_to_menu()


func _on_music_changed(val: float) -> void:
	_update_volume_labels()
	if not _syncing_controls:
		GameState.set_music_volume(val)


func _on_sfx_changed(val: float) -> void:
	_update_volume_labels()
	if not _syncing_controls:
		GameState.set_sfx_volume(val)


func _on_shake_toggled(toggled_on: bool) -> void:
	if _syncing_controls:
		return
	AudioManager.play_sfx("ui_click", -3.0, 0.02)
	GameState.set_screen_shake_enabled(toggled_on)


func _on_flashes_toggled(toggled_on: bool) -> void:
	if _syncing_controls:
		return
	AudioManager.play_sfx("ui_click", -3.0, 0.02)
	GameState.set_reduced_flashes(toggled_on)
