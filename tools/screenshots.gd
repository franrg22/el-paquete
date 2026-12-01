extends SceneTree
## Saca capturas del TestLevel (para revisar el aspecto).
## Uso: godot -s tools/screenshots.gd -- <carpeta_salida>

var level: Node3D
var player: Player
var package: Package


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	root.size = Vector2i(1600, 900)
	level = (load("res://scenes/levels/test_level.tscn") as PackedScene).instantiate()
	root.add_child(level)
	player = level.get_node("Player") as Player
	package = level.get_node("Package") as Package
	for i in 30: await physics_frame

	# 1) Inicio: el paquete esperando.
	await _shot(out + "/01_inicio.png", 20)

	# 2) Cerca del paquete: anillo de agarre + aviso.
	player.global_position = Vector3(0.3, 0, 2.3)
	player.camera_rig.yaw = deg_to_rad(-25)
	player.camera_rig.pitch = deg_to_rad(-20)
	player.camera_rig.spring_arm.spring_length = 3.2
	player.reset_physics_interpolation()
	await _shot(out + "/02_agarrar.png", 30)

	# 3) Llevándolo.
	player.global_position = Vector3(0, 0, 1.6)
	for i in 10: await physics_frame
	player.try_grab()
	Input.action_press(&"move_forward")
	for i in 40: await physics_frame
	Input.action_release(&"move_forward")
	player.camera_rig.yaw = deg_to_rad(-60)
	player.camera_rig.pitch = deg_to_rad(-12)
	await _shot(out + "/03_cargando.png", 12)

	# 4) Lanzado (en el aire).
	player.throw_package()
	for i in 14: await physics_frame
	player.camera_rig.yaw = deg_to_rad(-80)
	await _shot(out + "/04_lanzado.png", 1)
	quit()


func _shot(path: String, wait_frames: int) -> void:
	for i in wait_frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("captura: ", path)
