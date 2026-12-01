extends Node
## Test automático de la v5: cargar entre varios, arrastrar, desequilibrio, carretilla y gritos.
## Uso:  godot --headless res://tools/tests/test_carry.tscn
##
## El segundo portador es un repartidor "remoto" (peer 2) que movemos a mano escribiendo su
## estado de red, como si llegara de otro jugador.

var failures: int = 0
var level: Node3D
var player: Player
var helper: Player
var package: Package
var cart: Cart


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	level = (load("res://scenes/levels/test_level.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await _frames(10)
	player = level.get_node("Players/1") as Player
	package = level.get_node("Package") as Package
	cart = level.get_node("Cart") as Cart
	helper = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	helper.name = "2"
	helper.player_name = "Ayudante"
	helper.color_index = 1
	helper.net_position = Vector3(-20, 0, 40)
	helper.position = helper.net_position
	level.get_node("Players").add_child(helper)
	await _frames(5)

	await _test_alone_drags()
	await _test_two_carry()
	await _test_opposite_pull()
	await _test_jump_unbalances()
	await _test_carrier_dies()
	await _test_cart()
	await _test_shout()

	print("")
	print("RESULTADO: ", "TODO OK" if failures == 0 else "%d FALLOS" % failures)
	_release_all()
	level.free()
	get_tree().quit(1 if failures > 0 else 0)


#region Utilidades

func _check(label: String, ok: bool, detail: String = "") -> void:
	print("  [%s] %s — %s" % ["OK" if ok else "FALLO", label, detail])
	if not ok:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _release_all() -> void:
	for a: StringName in [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint", &"grab", &"interact", &"shout"]:
		Input.action_release(a)


func _reset() -> void:
	_release_all()
	package.release_all()
	cart.release_all()
	helper.is_dead = false
	package.required_carriers = 2
	package.integrity = package.max_integrity
	await _frames(3)


func _place_body(body: RigidBody3D, pos: Vector3, yaw_deg: float = 0.0) -> void:
	body.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), pos)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.reset_physics_interpolation()


func _place_player(p: Player, pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.model.rotation.y = 0.0
	if p == player:
		p.camera_rig.yaw = 0.0
	else:
		p.net_position = pos
		p.net_yaw = 0.0
		p.net_velocity = Vector3.ZERO
		p.net_on_floor = true
	p.reset_physics_interpolation()


## Mueve al ayudante (remoto) como si llegara por red, a la velocidad [param v], [param n] frames.
func _drive_helper(v: Vector3, n: int, with_player: bool = false) -> void:
	for i in n:
		if with_player:
			v = Vector3(player.velocity.x, 0.0, player.velocity.z)
		helper.net_velocity = v
		helper.net_position += v / Engine.physics_ticks_per_second
		await get_tree().physics_frame


func _yaw(body: Node3D) -> float:
	return body.global_basis.get_euler().y


func _tilt_degrees(body: Node3D) -> float:
	return rad_to_deg(body.global_basis.y.angle_to(Vector3.UP))


## Prepara al jugador y al ayudante en las asas laterales de un paquete en [param at].
func _two_carriers_at(at: Vector3) -> void:
	await _reset()
	_place_body(package, at + Vector3.UP * 0.6)
	_place_player(player, at + Vector3(-0.75, 0, 0.45))
	_place_player(helper, at + Vector3(0.75, 0, 0.45))
	await _frames(20)
	player.try_grab()
	helper.try_grab()
	await _frames(5)

#endregion


func _test_alone_drags() -> void:
	print("Uno solo (hacen falta 2)")
	await _reset()
	_place_body(package, Vector3(-30, 0.6, 30))
	_place_player(player, Vector3(-30, 0, 31.4))
	await _frames(20)
	player.try_grab()
	await _frames(2)
	_check("Lo agarra", player.held_package == package and package.carrier_count == 1, "")
	_check("Faltan portadores", package.is_underpowered(), "%d de %d" % [package.carrier_count, package.required_carriers])
	var start: Vector3 = package.global_position
	Input.action_press(&"move_forward")
	var max_height: float = 0.0
	for i in 150:
		await get_tree().physics_frame
		if i > 60:
			max_height = maxf(max_height, package.global_position.y)
	var speed: float = Vector3(player.velocity.x, 0, player.velocity.z).length()
	_release_all()
	var expected: float = player.walk_speed * player.carry_speed_multiplier * package.underpowered_speed_factor
	_check("Arrastra por el suelo (no se levanta)", max_height < 0.8, "altura máx. del centro %.2f m (apoyado = 0,60)" % max_height)
	_check("Se mueve, pero muy lento", absf(speed - expected) < 0.3 and package.global_position.distance_to(start) > 1.0,
		"%.2f m/s (cargando normal %.2f)" % [speed, player.walk_speed * player.carry_speed_multiplier])
	_check("Se va estropeando", package.integrity < 100.0 and package.integrity > 85.0, "integridad %.1f" % package.integrity)


func _test_two_carry() -> void:
	print("Entre dos")
	await _two_carriers_at(Vector3(-30, 0, 20))
	_check("Cada uno en su asa", package.carrier_count == 2 and package.is_held_by(player) and package.is_held_by(helper), "%d portadores" % package.carrier_count)
	_check("Ya no faltan portadores", not package.is_underpowered(), "")
	var start: Vector3 = package.global_position
	var integrity_before: float = package.integrity
	Input.action_press(&"move_forward")
	var min_height: float = INF
	for i in 120:
		await _drive_helper(Vector3.ZERO, 1, true)
		if i > 50:
			min_height = minf(min_height, package.global_position.y)
	var speed: float = Vector3(player.velocity.x, 0, player.velocity.z).length()
	_release_all()
	await _drive_helper(Vector3.ZERO, 30)
	# Por las asas (25 cm sobre el centro) a la altura de las manos: centro a ~0,80 m (apoyado: 0,60).
	_check("Lo llevan en brazos", min_height > 0.72, "altura mín. del centro %.2f m (apoyado = 0,60)" % min_height)
	_check("A velocidad de cargar normal", absf(speed - player.walk_speed * player.carry_speed_multiplier) < 0.35, "%.2f m/s" % speed)
	_check("Avanza con ellos", package.global_position.distance_to(start) > 3.5, "%.2f m" % package.global_position.distance_to(start))
	_check("Sin arrastrar no se estropea", is_equal_approx(package.integrity, integrity_before), "integridad %.1f" % package.integrity)


func _test_opposite_pull() -> void:
	print("Tirando hacia lados opuestos")
	await _two_carriers_at(Vector3(-30, 0, 10))
	var yaw_before: float = _yaw(package)
	var max_change: float = 0.0
	Input.action_press(&"move_forward") # el jugador hacia -Z…
	for i in 50:
		await _drive_helper(Vector3(0, 0, 3.0), 1) # …y el ayudante hacia +Z
		max_change = maxf(max_change, absf(rad_to_deg(angle_difference(yaw_before, _yaw(package)))))
	_release_all()
	_check("El paquete gira y se tambalea", max_change > 15.0, "giro máx. %.0f°" % max_change)


func _test_jump_unbalances() -> void:
	print("Uno salta")
	await _two_carriers_at(Vector3(-30, 0, 0))
	await _frames(30)
	var tilt_before: float = _tilt_degrees(package)
	var max_tilt: float = 0.0
	helper.net_on_floor = false
	for i in 25:
		helper.net_position.y = sin(float(i) / 24.0 * PI) * 0.9
		await get_tree().physics_frame
		max_tilt = maxf(max_tilt, _tilt_degrees(package))
	helper.net_position.y = 0.0
	helper.net_on_floor = true
	_check("Se desequilibra", max_tilt > tilt_before + 8.0, "inclinación %.0f° (antes %.0f°)" % [max_tilt, tilt_before])


func _test_carrier_dies() -> void:
	print("Uno se cae")
	await _two_carriers_at(Vector3(-30, 0, -8))
	await _frames(30)
	var height_before: float = package.global_position.y
	helper.is_dead = true
	await _frames(60)
	_check("Lo suelta al morir", not package.is_held_by(helper) and package.carrier_count == 1, "%d portadores" % package.carrier_count)
	_check("El otro solo no puede: se le cae", package.global_position.y < height_before - 0.2, "centro de %.2f a %.2f m" % [height_before, package.global_position.y])


func _test_cart() -> void:
	print("Carretilla (modo solitario)")
	await _reset()
	# Carretilla en campo abierto, asa hacia +Z; el paquete encima.
	_place_body(cart, Vector3(-30, 0.05, 25), 180.0)
	await _frames(5)
	_place_body(package, cart.global_position + Vector3.UP * (cart.platform_height + 0.62))
	var handle: Vector3 = cart.get_grab_point_global(0)
	_place_player(player, Vector3(handle.x, 0, handle.z + 0.45))
	await _frames(40)
	_check("El paquete va encima", cart.is_carrying(package), "")
	player.try_grab()
	await _frames(2)
	_check("Agarra el asa (no el paquete)", player.held_package == cart, str(player.held_package))
	var start: Vector3 = cart.global_position
	var integrity_before: float = package.integrity
	Input.action_press(&"move_forward")
	await _frames(180)
	var speed: float = Vector3(player.velocity.x, 0, player.velocity.z).length()
	_release_all()
	await _frames(60)
	var moved: float = cart.global_position.distance_to(start)
	_check("La empuja un buen trecho", moved > 6.0, "%.1f m a %.2f m/s" % [moved, speed])
	var offset: Vector3 = cart.global_transform.affine_inverse() * package.global_position
	_check("Al pararse, el paquete sigue encima, derecho y centrado", cart.is_carrying(package) and _tilt_degrees(package) < 12.0 and Vector2(offset.x, offset.z).length() < 0.45,
		"inclinación %.0f°, desplazado %.2f m" % [_tilt_degrees(package), Vector2(offset.x, offset.z).length()])
	_check("Sin estropearlo", package.integrity >= integrity_before - 3.0, "integridad %.1f" % package.integrity)
	_check("Va derecha (no ha volcado)", _tilt_degrees(cart) < 15.0, "%.0f°" % _tilt_degrees(cart))

	# En solitario, al empezar (y al reiniciar), el paquete sale ya encima de la carretilla.
	await _reset()
	level.call(&"reset_level")
	await _frames(60)
	_check("Al reiniciar en solitario, el paquete sale en la carretilla", cart.is_carrying(package), "")


func _test_shout() -> void:
	print("Gritos")
	await _reset()
	player.shout("¡ESPERA!")
	await _frames(5)
	_check("Bocadillo con el grito", player.shout_bubble.visible and player.shout_bubble.text == "¡ESPERA!", player.shout_bubble.text)
	Input.action_press(&"shout")
	Input.action_press(&"move_left")
	await _frames(5)
	_check("Mantener Q abre el selector y no anda", player.shout_selecting and player.shout_choice == &"left" and Vector3(player.velocity.x, 0, player.velocity.z).length() < 0.5,
		"elige %s" % player.shout_choice)
	Input.action_release(&"shout")
	await _frames(3)
	Input.action_release(&"move_left")
	_check("Al soltar, grita lo elegido", player.shout_bubble.text == "¡IZQUIERDA!" and not player.shout_selecting, player.shout_bubble.text)
	await _frames(150)
	_check("El bocadillo se va solo", not player.shout_bubble.visible, "")
