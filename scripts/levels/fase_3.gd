extends LevelBase


func _init() -> void:
	save_section = "fase_3"
	music_track = "fase_3"


func reset_boss_arena() -> void:
	var arena := get_node_or_null("ArenaBoss")
	if arena and arena.has_method("resetar_arena"):
		arena.resetar_arena()


func _on_after_respawn() -> void:
	reset_boss_arena()
