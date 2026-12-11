extends Control

@onready var continue_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/ContinueButton
@onready var new_game_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/NewGameButton
@onready var controls_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/ControlsButton
@onready var quit_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/QuitButton
@onready var music_slider: HSlider = $CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/MusicRow/MusicSlider
@onready var sfx_slider: HSlider = $CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/SfxRow/SfxSlider
@onready var controls_panel: PanelContainer = $ControlsOverlay
@onready var close_controls_button: Button = $ControlsOverlay/MarginContainer/VBoxContainer/CloseControlsButton


func _ready() -> void:
	get_tree().paused = false
	AudioManager.play_music("menu")

	continue_button.visible = GameState.has_save()
	controls_panel.visible = false

	music_slider.value = AudioManager.music_volume
	sfx_slider.value = AudioManager.sfx_volume

	continue_button.pressed.connect(_on_continue_pressed)
	new_game_button.pressed.connect(_on_new_game_pressed)
	controls_button.pressed.connect(_on_controls_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	close_controls_button.pressed.connect(_on_close_controls_pressed)
	music_slider.value_changed.connect(_on_music_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)


func _on_continue_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	GameState.continue_game()


func _on_new_game_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	GameState.start_new_game()


func _on_controls_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	controls_panel.visible = true


func _on_close_controls_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	controls_panel.visible = false


func _on_quit_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	get_tree().quit()


func _on_music_changed(val: float) -> void:
	GameState.set_music_volume(val)


func _on_sfx_changed(val: float) -> void:
	GameState.set_sfx_volume(val)
