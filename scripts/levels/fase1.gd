extends LevelBase


func _init() -> void:
	save_section = "fase_1"
	level_title = "Fase I — Floresta do Véu"
	ambience_track = "night"
	ambient_tint = Color(0.78, 0.84, 0.93, 1.0)
	camera_limit_left = 0
	camera_limit_right = 14400
	camera_limit_top = -120
	camera_limit_bottom = 680


func _ready() -> void:
	super._ready()
	LevelDecorator.decorate_fase_1(self)
