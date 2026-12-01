extends Node
## Saca capturas del TestLevel (para revisar el aspecto).
## Uso: godot res://tools/screenshots.tscn -- <carpeta_salida>

var level: Node3D
var player: Player
var package: Package


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	get_tree().root.size = Vector2i(1600, 900)
	level = (load("res://scenes/levels/test_level.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	player = level.get_node("Players/1") as Player
	package = level.get_node("Package") as Package
	for i in 30: await get_tree().physics_frame

	# 1) Corriendo (balanceo de brazos y piernas).
	player.global_position = Vector3(-30, 0, 30)
	player.reset_physics_interpolation()
	Input.action_press(&"move_right")
	Input.action_press(&"sprint")
	for i in 40: await get_tree().physics_frame
	player.camera_rig.yaw = deg_to_rad(20)
	player.camera_rig.pitch = deg_to_rad(-8)
	player.camera_rig.spring_arm.spring_length = 3.5
	await _shot(out + "/01_corriendo.png", 6)
	Input.action_release(&"move_right")
	Input.action_release(&"sprint")

	# 2) Llevando el paquete por un asa.
	package.global_position = Vector3(0, 0.6, 0.5)
	package.reset_physics_interpolation()
	player.global_position = Vector3(-1.6, 0, 0.5)
	player.model.rotation.y = deg_to_rad(-90)
	player.reset_physics_interpolation()
	for i in 20: await get_tree().physics_frame
	player.try_grab()
	player.camera_rig.yaw = deg_to_rad(-90)
	Input.action_press(&"move_right")
	for i in 50: await get_tree().physics_frame
	Input.action_release(&"move_right")
	player.camera_rig.yaw = deg_to_rad(-30)
	player.camera_rig.pitch = deg_to_rad(-14)
	player.camera_rig.spring_arm.spring_length = 4.2
	await _shot(out + "/02_cargando.png", 40)

	# 3) Primer plano de frente.
	player.release_package()
	player.global_position = Vector3(-30, 0, 20)
	player.model.rotation.y = 0.0
	player.reset_physics_interpolation()
	player.camera_rig.yaw = PI
	player.camera_rig.pitch = deg_to_rad(-5)
	player.camera_rig.spring_arm.spring_length = 2.6
	await _shot(out + "/03_primer_plano.png", 40)
	get_tree().quit()


func _shot(path: String, wait_frames: int) -> void:
	for i in wait_frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("captura: ", path)
