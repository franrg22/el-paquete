extends Node
## Captura de una partida en red (para revisar el aspecto): un host que lleva el paquete y
## un cliente que lo mira. Uso:
##   godot --headless res://tools/net_screenshot.tscn -- --role=host
##   godot res://tools/net_screenshot.tscn -- --role=client --out=/ruta/captura.png

var role: String = "host"
var out: String = "user://red.png"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if not has_meta(&"harness"):
		var harness := Node.new()
		harness.name = "ShotHarness"
		harness.set_script(get_script())
		harness.set_meta(&"harness", true)
		get_tree().root.add_child.call_deferred(harness)
		return
	_run.call_deferred()


func _wait_until(condition: Callable, timeout: float) -> void:
	var t: float = 0.0
	while not condition.call() and t < timeout:
		await get_tree().process_frame
		t += get_process_delta_time()


func _run() -> void:
	if role == "host":
		NetworkManager.start_host("Fran", 7795)
		await _wait_until(func() -> bool: return GameManager.players.size() == 2, 30.0)
		var me: Player = GameManager.get_local_player()
		var package: Package = GameManager.package
		package.global_transform = Transform3D(Basis.IDENTITY, me.global_position + me.get_facing_direction() * 1.2 + Vector3.UP * 0.6)
		await get_tree().create_timer(0.3).timeout
		me.try_grab()
		me.camera_rig.yaw = deg_to_rad(90)
		Input.action_press(&"move_forward")
		await get_tree().create_timer(40.0).timeout
		get_tree().quit()
	else:
		get_tree().root.size = Vector2i(1600, 900)
		await get_tree().create_timer(1.0).timeout
		NetworkManager.start_join("Amigo", "127.0.0.1", 7795)
		await _wait_until(func() -> bool: return GameManager.players.size() == 2, 30.0)
		var me: Player = GameManager.get_local_player()
		me.camera_rig.yaw = deg_to_rad(80)
		me.camera_rig.pitch = deg_to_rad(-12)
		Input.action_press(&"move_left")
		await get_tree().create_timer(0.5).timeout
		Input.action_release(&"move_left")
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png(out)
		print("captura: ", out)
		get_tree().quit()
