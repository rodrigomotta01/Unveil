extends LevelBase


func _init() -> void:
	save_section = "fase_3"
	level_title = "Fase III — Santuário do Véu"
	ambience_track = "night"
	ambient_tint = Color(0.90, 0.78, 0.82, 1.0)
	camera_limit_left = 0
	camera_limit_right = 3968
	camera_limit_top = -80
	camera_limit_bottom = 680


func _ready() -> void:
	super._ready()
	Fase3Decor.decorate(self)


func reset_boss_arena() -> void:
	var arena := get_node_or_null("ArenaBoss")
	if arena and arena.has_method("resetar_arena"):
		arena.resetar_arena()


func _on_after_respawn() -> void:
	reset_boss_arena()
