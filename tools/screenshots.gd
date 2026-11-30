extends SceneTree
## Saca capturas del TestLevel desde varios ángulos (para revisar el aspecto).
## Uso: godot -s tools/screenshots.gd -- <carpeta_salida>

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	root.size = Vector2i(1600, 900)
	var level: Node3D = (load("res://scenes/levels/test_level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	var player := level.get_node("Player") as Player
	for i in 30: await physics_frame

	# 1) Vista de juego por defecto.
	await _shot(out + "/01_juego.png", 20)

	# 2) Corriendo hacia las escaleras (barra de stamina visible).
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for i in 50: await physics_frame
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	player.camera_rig.yaw = deg_to_rad(-35)
	await _shot(out + "/02_corriendo.png", 12)

	# 3) Primer plano del repartidor.
	player.global_position = Vector3(-30, 0, 30)
	player.model.rotation.y = deg_to_rad(200)
	player.camera_rig.yaw = deg_to_rad(20)
	player.camera_rig.pitch = deg_to_rad(-8)
	player.camera_rig.spring_arm.spring_length = 2.6
	player.reset_physics_interpolation()
	await _shot(out + "/03_repartidor.png", 40)

	# 4) Vista general desde arriba.
	var cam := Camera3D.new()
	level.add_child(cam)
	cam.global_position = Vector3(30, 26, 36)
	cam.look_at(Vector3(-2, 0, -4))
	cam.fov = 60
	cam.current = true
	await _shot(out + "/04_vista_general.png", 10)
	quit()


func _shot(path: String, wait_frames: int) -> void:
	for i in wait_frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("captura: ", path)
