extends LevelBase


func _init() -> void:
	save_section = "fase_2"
	level_title = "Fase II — Ruínas das Colunas"
	ambience_track = "night"
	ambient_tint = Color(0.84, 0.80, 0.96, 1.0)
	camera_limit_left = 0
	camera_limit_right = 6080
	camera_limit_top = -100
	camera_limit_bottom = 660


func _ready() -> void:
	super._ready()
	Fase2Decor.decorate(self)
