extends Node
## Saca capturas del TestLevel (para revisar el aspecto).
## Uso: godot res://tools/screenshots.tscn -- <carpeta_salida>

var level: Node3D
var player: Player
var helper: Player
var package: Package
var cart: Cart


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	get_tree().root.size = Vector2i(1600, 900)
	level = (load("res://scenes/levels/test_level.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await _frames(20)
	player = level.get_node("Players/1") as Player
	package = level.get_node("Package") as Package
	cart = level.get_node("Cart") as Cart

	# 1) Modo solitario: empujando la carretilla con el paquete encima.
	var handle: Vector3 = cart.get_grab_point_global(0)
	player.global_position = Vector3(handle.x, 0, handle.z + 0.45)
	player.reset_physics_interpolation()
	await _frames(20)
	player.try_grab()
	Input.action_press(&"move_forward")
	await _frames(70)
	Input.action_release(&"move_forward") # (soltar antes de girar la cámara: si no, es un volantazo)
	player.camera_rig.yaw = deg_to_rad(-140)
	player.camera_rig.pitch = deg_to_rad(-16)
	player.camera_rig.spring_arm.spring_length = 4.6
	await _shot(out + "/01_carretilla.png", 25)
	player.release_package()
	await _frames(10)

	# 2) Entre dos: el jugador (azul) y un ayudante (verde) por las asas.
	helper = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	helper.name = "2"
	helper.player_name = "Amigo"
	helper.color_index = 1
	level.get_node("Players").add_child(helper)
	var at := Vector3(-30, 0, 20)
	package.global_transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.6)
	package.linear_velocity = Vector3.ZERO
	package.reset_physics_interpolation()
	_place(player, at + Vector3(-0.75, 0, 0.45))
	_place(helper, at + Vector3(0.75, 0, 0.45))
	await _frames(20)
	player.try_grab()
	helper.try_grab()
	helper.carry_target = helper.get_path_to(package)
	helper.carry_point = 1
	Input.action_press(&"move_forward")
	for i in 70:
		helper.net_velocity = Vector3(player.velocity.x, 0, player.velocity.z)
		helper.net_position += helper.net_velocity / 60.0
		await get_tree().physics_frame
	Input.action_release(&"move_forward")
	player.camera_rig.yaw = deg_to_rad(150)
	player.camera_rig.pitch = deg_to_rad(-12)
	player.camera_rig.spring_arm.spring_length = 4.4
	for i in 20:
		await get_tree().process_frame
	helper.shout("¡ESPERA!")
	await _shot(out + "/02_entre_dos.png", 3)

	# 3) Solo con el paquete: se arrastra (aviso en el HUD) y selector de gritos.
	package.release_all()
	helper.queue_free()
	await _frames(5)
	package.global_transform = Transform3D(Basis.IDENTITY, Vector3(-30, 0.6, 10))
	package.reset_physics_interpolation()
	_place(player, Vector3(-30, 0, 11.4))
	await _frames(20)
	player.try_grab()
	Input.action_press(&"move_forward")
	await _frames(60)
	Input.action_press(&"shout")
	Input.action_press(&"move_left")
	player.camera_rig.yaw = deg_to_rad(35)
	player.camera_rig.pitch = deg_to_rad(-14)
	await _shot(out + "/03_arrastrando_y_gritos.png", 12)
	get_tree().quit()


func _place(p: Player, pos: Vector3) -> void:
	p.global_position = pos
	p.net_position = pos
	p.velocity = Vector3.ZERO
	p.model.rotation.y = 0.0
	p.net_yaw = 0.0
	if p.is_local:
		p.camera_rig.yaw = 0.0
	p.reset_physics_interpolation()


func _shot(path: String, wait_frames: int) -> void:
	for i in wait_frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("captura: ", path)
