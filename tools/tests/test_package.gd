extends Node
## Test automático del paquete (v2): agarrar, llevar, soltar, lanzar y engancharse.
## Uso:  godot --headless res://tools/tests/test_package.tscn

var level: Node3D
var player: Player
var package: Package
var failures: int = 0
var last_release_reason: StringName = &""


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	level = (load("res://scenes/levels/test_level.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(level)
	player = level.get_node("Players/1") as Player
	package = level.get_node("Package") as Package
	package.required_carriers = 1 # Este test prueba cargar uno solo (v2); entre varios: test_carry.
	package.released.connect(func(_p: Player, _i: int, reason: StringName) -> void: last_release_reason = reason)
	await _frames(10)

	await _test_grab_range()
	await _test_carry()
	await _test_release()
	await _test_throw()
	await _test_snag()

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
	for a: StringName in [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint", &"grab", &"interact"]:
		Input.action_release(a)


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)
	await _frames(1)


## Coloca paquete y jugador. El jugador mira hacia [param facing_yaw] (0 = -Z).
func _setup(package_pos: Vector3, player_pos: Vector3, facing_yaw: float = 0.0) -> void:
	_release_all()
	if player.held_package:
		player.release_package()
		await _frames(2)
	package.global_transform = Transform3D(Basis.IDENTITY, package_pos)
	package.linear_velocity = Vector3.ZERO
	package.angular_velocity = Vector3.ZERO
	package.reset_physics_interpolation()
	player.global_position = player_pos
	player.velocity = Vector3.ZERO
	player.model.rotation.y = facing_yaw
	player.camera_rig.yaw = facing_yaw
	player.reset_physics_interpolation()
	await _frames(30)


func _horizontal(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _test_grab_range() -> void:
	print("Agarrar")
	await _setup(Vector3(-30, 0.5, 30), Vector3(-30, 0, 34))
	await _tap(&"grab")
	_check("Lejos no agarra", player.held_package == null, "a %.1f m del paquete" % 3.5)

	await _setup(Vector3(-30, 0.5, 30), Vector3(-30, 0, 31.4))
	await _tap(&"grab")
	_check("Cerca agarra", player.held_package == package, "punto: %s" % str(package.holders.keys()))
	_check("Sin reparentar", package.get_parent() == level, "padre: %s" % package.get_parent().name)


func _test_carry() -> void:
	print("Llevar")
	Input.action_press(&"move_forward")
	var min_height: float = INF
	var max_gap: float = 0.0
	for i in 150:
		await get_tree().physics_frame
		if i > 60:
			min_height = minf(min_height, package.global_position.y)
			max_gap = maxf(max_gap, _horizontal(package.global_position - player.global_position).length())
	var speed: float = _horizontal(player.velocity).length()
	_release_all()
	_check("Lo lleva en brazos (levantado)", min_height > 0.75, "altura mín. del centro %.2f m (en el suelo = 0,60)" % min_height)
	_check("Va delante, sin separarse", max_gap < 1.6, "distancia máx. %.2f m" % max_gap)
	var expected: float = player.walk_speed * player.carry_speed_multiplier
	_check("Más lento cargando", absf(speed - expected) < 0.35, "%.2f m/s (sin carga %.2f)" % [speed, player.walk_speed])
	_check("Sigue en la mano", player.held_package == package, "")


func _test_release() -> void:
	print("Soltar")
	await _tap(&"grab")
	_check("Se suelta con grab", player.held_package == null and package.holders.is_empty(), "motivo: %s" % last_release_reason)
	await _frames(90)
	_check("Cae al suelo por física", package.global_position.y < 0.7 and package.linear_velocity.length() < 0.3, "altura %.2f m" % package.global_position.y)
	Input.action_press(&"move_back")
	await _frames(60)
	_release_all()
	_check("Vuelve a chocar con el jugador al alejarse", package.get_collision_exceptions().is_empty(), "excepciones: %d" % package.get_collision_exceptions().size())


func _test_throw() -> void:
	print("Lanzar")
	await _setup(Vector3(-30, 0.5, 30), Vector3(-30, 0, 31.4))
	await _tap(&"grab")
	await _frames(40)
	var start: Vector3 = package.global_position
	await _tap(&"interact")
	var thrown_velocity: Vector3 = package.linear_velocity
	_check("Se lanza con interact", player.held_package == null and last_release_reason == &"thrown", "velocidad %.2f m/s hacia delante, %.2f hacia arriba" % [-thrown_velocity.z, thrown_velocity.y])
	await _frames(120)
	var distance: float = _horizontal(package.global_position - start).length()
	_check("Vuela un poco (suave)", distance > 1.0 and distance < 5.0, "recorre %.2f m" % distance)


func _test_snag() -> void:
	print("Engancharse")
	# Hueco de 0,9 m en x = 10,5, z = 26. Vamos hacia +Z.
	await _setup(Vector3(10.5, 0.5, 22.0), Vector3(10.5, 0, 20.6), PI)
	await _tap(&"grab")
	_check("Agarrado antes del hueco", player.held_package == package, "")
	last_release_reason = &""
	Input.action_press(&"move_forward") # Cámara girada 180°: "adelante" es +Z.
	for i in 240:
		await get_tree().physics_frame
		if player.held_package == null:
			break
	await _frames(60)
	_release_all()
	_check("Se suelta solo al engancharse", last_release_reason == &"stretched", "motivo: %s" % last_release_reason)
	_check("El paquete se queda atascado", package.global_position.z < 26.0, "paquete en z = %.2f" % package.global_position.z)
	_check("El repartidor sí pasa", player.global_position.z > 26.0, "jugador en z = %.2f" % player.global_position.z)
