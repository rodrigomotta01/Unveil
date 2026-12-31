extends GPUParticles2D


func _process(_delta: float) -> void:
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return
	var cam: Camera2D = viewport.get_camera_2d()
	if is_instance_valid(cam):
		global_position = cam.global_position
