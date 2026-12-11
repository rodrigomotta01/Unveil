extends CanvasLayer

@onready var root_control: Control = $Root
@onready var resume_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ResumeButton
@onready var checkpoint_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/CheckpointButton
@onready var menu_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/MenuButton
@onready var music_slider: HSlider = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/MusicRow/MusicSlider
@onready var sfx_slider: HSlider = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/AudioBox/SfxRow/SfxSlider

var _is_open: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	root_control.visible = false

	music_slider.value = AudioManager.music_volume
	sfx_slider.value = AudioManager.sfx_volume

	resume_button.pressed.connect(_on_resume_pressed)
	checkpoint_button.pressed.connect(_on_checkpoint_pressed)
	menu_button.pressed.connect(_on_menu_pressed)
	music_slider.value_changed.connect(func(v: float) -> void: GameState.set_music_volume(v))
	sfx_slider.value_changed.connect(func(v: float) -> void: GameState.set_sfx_volume(v))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("Pause"):
		# Não abre pausa sobre a tela de vitória
		if get_tree().root.get_node_or_null("VictoryScreen") != null:
			return
		toggle_pause()
		get_viewport().set_input_as_handled()


func toggle_pause() -> void:
	_is_open = not _is_open
	root_control.visible = _is_open
	get_tree().paused = _is_open
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	if _is_open:
		music_slider.value = AudioManager.music_volume
		sfx_slider.value = AudioManager.sfx_volume


func _on_resume_pressed() -> void:
	if _is_open:
		toggle_pause()


func _on_checkpoint_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	_is_open = false
	root_control.visible = false
	get_tree().paused = false
	var game := get_tree().get_first_node_in_group("game")
	if is_instance_valid(game) and game.has_method("respawn_from_checkpoint"):
		game.respawn_from_checkpoint()


func _on_menu_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	_is_open = false
	root_control.visible = false
	GameState.return_to_menu()
