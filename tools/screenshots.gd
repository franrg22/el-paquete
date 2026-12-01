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
	player = level.get_node("Player") as Player
	package = level.get_node("Package") as Package
	for i in 30: await get_tree().physics_frame

	# 1) Cargando un paquete ya tocado: HUD en amarillo y caja abollada.
	package.apply_damage(48.0)
	player.global_position = Vector3(0, 0, 1.6)
	for i in 10: await get_tree().physics_frame
	player.try_grab()
	Input.action_press(&"move_forward")
	for i in 40: await get_tree().physics_frame
	Input.action_release(&"move_forward")
	player.camera_rig.yaw = deg_to_rad(-55)
	player.camera_rig.pitch = deg_to_rad(-14)
	await _shot(out + "/01_hud.png", 70)

	# 2) Explosión.
	player.release_package()
	player.camera_rig.spring_arm.spring_length = 7.0
	player.camera_rig.pitch = deg_to_rad(-10)
	package.apply_damage(60.0)
	for i in 5: await get_tree().physics_frame
	await _shot(out + "/02_explosion.png", 3)

	# 3) Pantalla de despido.
	await get_tree().create_timer(2.4, true).timeout
	await _shot(out + "/03_despedidos.png", 30)
	get_tree().paused = false
	get_tree().quit()


func _shot(path: String, wait_frames: int) -> void:
	for i in wait_frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("captura: ", path)
