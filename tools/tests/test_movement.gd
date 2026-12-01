extends Node
## Test automático del movimiento del repartidor sobre TestLevel.
## Uso:  godot --headless res://tools/tests/test_movement.tscn
## Simula input real (Input.action_press) y comprueba los números clave.

var level: Node3D
var player: Player
var failures: int = 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	level = (load("res://scenes/levels/test_level.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(level)
	player = level.get_node("Players/1") as Player
	await _frames(10)

	await _test_walk_and_sprint()
	await _test_jump()
	await _test_stairs("Escalón 20 cm", -2.0, 2.0, true)
	await _test_stairs("Escalón 35 cm", 2.5, 2.1, true)
	await _test_stairs("Escalón 50 cm (sin saltar)", 7.0, 2.0, false)
	await _test_ramp("Rampa 30°", -18.0, true)
	await _test_ramp("Rampa 44°", -14.0, true)
	await _test_ramp("Rampa 55°", -10.0, false)
	await _test_push_box()
	await _test_stamina()

	print("")
	print("RESULTADO: ", "TODO OK" if failures == 0 else "%d FALLOS" % failures)
	_release_all()
	level.free()
	get_tree().quit(1 if failures > 0 else 0)


func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %s — %s" % ["OK" if ok else "FALLO", label, detail])
	if not ok:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _release_all() -> void:
	for a: StringName in [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint"]:
		Input.action_release(a)


func _place(pos: Vector3) -> void:
	_release_all()
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.stamina = player.max_stamina
	player.is_exhausted = false
	player.camera_rig.yaw = 0.0
	player.reset_physics_interpolation()
	await _frames(20)


func _horizontal_speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()


func _test_walk_and_sprint() -> void:
	print("Andar y correr")
	await _place(Vector3(-30, 0, 30))
	Input.action_press(&"move_forward")
	await _frames(6)
	var early: float = _horizontal_speed()
	await _frames(46)
	var walk: float = _horizontal_speed()
	_check("Inercia al arrancar", early > 1.0 and early < walk, "a 0,2 s: %.2f m/s, luego %.2f m/s" % [early, walk])
	_check("Velocidad andando", absf(walk - player.walk_speed) < 0.1, "%.2f m/s" % walk)
	Input.action_press(&"sprint")
	await _frames(40)
	var sprint: float = _horizontal_speed()
	_check("Velocidad corriendo", absf(sprint - player.sprint_speed) < 0.1, "%.2f m/s, stamina %.0f" % [sprint, player.stamina])
	_release_all()
	var frames_to_stop: int = 0
	while _horizontal_speed() > 0.05 and frames_to_stop < 120:
		await get_tree().physics_frame
		frames_to_stop += 1
	_check("Frena con inercia (no en seco)", frames_to_stop > 5 and frames_to_stop < 30, "%d frames (%.2f s)" % [frames_to_stop, frames_to_stop / 60.0])


func _test_jump() -> void:
	print("Salto")
	await _place(Vector3(-30, 0, 30))
	var base_y: float = player.global_position.y
	Input.action_press(&"jump")
	var max_y: float = base_y
	var airtime: int = 0
	await _frames(2)
	while not player.is_on_floor() and airtime < 200:
		max_y = maxf(max_y, player.global_position.y)
		await get_tree().physics_frame
		airtime += 1
	_release_all()
	_check("Salto completo", absf((max_y - base_y) - player.jump_height) < 0.12, "%.2f m de altura, %.2f s en el aire" % [max_y - base_y, airtime / 60.0])

	await _place(Vector3(-30, 0, 30))
	Input.action_press(&"jump")
	await _frames(4)
	Input.action_release(&"jump")
	max_y = base_y
	await _frames(1)
	while not player.is_on_floor():
		max_y = maxf(max_y, player.global_position.y)
		await get_tree().physics_frame
	_check("Salto corto (soltar pronto)", (max_y - base_y) < player.jump_height * 0.75, "%.2f m" % (max_y - base_y))


func _test_stairs(label: String, x: float, top: float, should_climb: bool) -> void:
	print(label)
	await _place(Vector3(x, 0, -3.5))
	Input.action_press(&"move_forward")
	var max_y: float = 0.0
	for i in 150:
		await get_tree().physics_frame
		max_y = maxf(max_y, player.global_position.y)
	_release_all()
	if should_climb:
		_check("Sube andando", max_y > top - 0.1, "altura máx. %.2f m (arriba = %.2f)" % [max_y, top])
	else:
		_check("No sube sin saltar", max_y < 0.3, "altura máx. %.2f m" % max_y)


func _test_ramp(label: String, x: float, should_climb: bool) -> void:
	print(label)
	await _place(Vector3(x, 0, -1.5))
	Input.action_press(&"move_forward")
	var max_y: float = 0.0
	for i in 150:
		await get_tree().physics_frame
		max_y = maxf(max_y, player.global_position.y)
	_release_all()
	if should_climb:
		_check("Sube la rampa", max_y > 2.4, "altura máx. %.2f m" % max_y)
	else:
		_check("Resbala / no sube", max_y < 1.5, "altura máx. %.2f m" % max_y)


func _test_push_box() -> void:
	print("Empujar cajas")
	var box := level.get_node("Props/MediumBox1") as RigidBody3D
	var start: Vector3 = box.global_position
	await _place(Vector3(start.x, 0, start.z - 3.0))
	Input.action_press(&"move_back") # hacia +Z
	await _frames(120)
	_release_all()
	var moved: float = box.global_position.z - start.z
	_check("Caja de 15 kg se mueve", moved > 1.0, "desplazada %.2f m" % moved)

	var heavy := level.get_node("Props/HeavyBox1") as RigidBody3D
	var heavy_start: Vector3 = heavy.global_position
	await _place(Vector3(heavy_start.x, 0, heavy_start.z - 3.0))
	Input.action_press(&"move_back")
	await _frames(120)
	_release_all()
	var heavy_moved: float = heavy.global_position.distance_to(heavy_start)
	_check("Caja de 60 kg andando: no se mueve", heavy_moved < 0.3, "desplazada %.2f m" % heavy_moved)
	heavy_start = heavy.global_position
	await _place(Vector3(heavy_start.x, 0, heavy_start.z - 3.0))
	Input.action_press(&"move_back")
	Input.action_press(&"sprint")
	await _frames(150)
	_release_all()
	var sprint_moved: float = heavy.global_position.distance_to(heavy_start)
	_check("Caja de 60 kg esprintando: cede", sprint_moved > 0.5 and sprint_moved < moved, "desplazada %.2f m" % sprint_moved)


func _test_stamina() -> void:
	print("Stamina")
	await _place(Vector3(-30, 0, 40))
	Input.action_press(&"move_right")
	Input.action_press(&"sprint")
	var frames: int = 0
	while not player.is_exhausted and frames < 600:
		await get_tree().physics_frame
		frames += 1
	_check("Se agota corriendo", player.is_exhausted, "a los %.1f s" % (frames / 60.0))
	await _frames(30)
	_check("Agotado no puede esprintar", not player.is_sprinting and _horizontal_speed() < player.walk_speed, "%.2f m/s" % _horizontal_speed())
	_release_all()
	frames = 0
	while player.is_exhausted and frames < 600:
		await get_tree().physics_frame
		frames += 1
	_check("Se recupera", not player.is_exhausted, "a los %.1f s, stamina %.0f" % [frames / 60.0, player.stamina])
