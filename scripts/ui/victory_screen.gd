extends CanvasLayer

@onready var root_control: Control = $Root
@onready var coins_label: Label = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/CoinsLabel
@onready var replay_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/ReplayButton
@onready var menu_button: Button = $Root/CenterContainer/Panel/MarginContainer/VBoxContainer/MenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 60
	get_tree().paused = true

	coins_label.text = "Moedas coletadas: %d" % GameState.coins
	replay_button.pressed.connect(_on_replay_pressed)
	menu_button.pressed.connect(_on_menu_pressed)

	root_control.modulate.a = 0.0
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(root_control, "modulate:a", 1.0, 0.6)


func _on_replay_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	queue_free()
	GameState.start_new_game()


func _on_menu_pressed() -> void:
	AudioManager.play_sfx("ui_click", 0.0, 0.0)
	queue_free()
	GameState.return_to_menu()
