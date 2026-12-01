extends Node
## Test automático de la v6: La Ciudad (nivel 1), sus peligros, el reloj y la entrega.
## Uso:  godot --headless res://tools/tests/test_city.tscn
##
## Incluye un "bot" que recorre el nivel entero andando (de la salida al Punto de Relevo),
## para comprobar que el camino existe: rampas, giros, el edificio caído y la plataforma.

var failures: int = 0
var level: Node3D
var player: Player
var package: Package
var cart: Cart
var hazards: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	level = (load(NetworkManager.LEVEL_SCENE) as PackedScene).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await _frames(20)
	player = level.get_node("Players/1") as Player
	package = level.get_node("Package") as Package
	cart = level.get_node("Cart") as Cart
	hazards = level.get_node("Hazards") as Node3D

	await _test_start()
	await _test_hazards()
	await _test_collapse_crushes()
	await _test_cart_climbs_hill()
	await _test_bot_route()
	await _test_delivery()

	print("")
	print("RESULTADO: ", "TODO OK" if failures == 0 else "%d FALLOS" % failures)
	_release_all()
	get_tree().paused = false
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
	for a: StringName in [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint", &"grab"]:
		Input.action_release(a)


func _place_player(pos: Vector3) -> void:
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()


func _place_body(body: RigidBody3D, pos: Vector3, yaw_deg: float = 0.0) -> void:
	body.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), pos)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.reset_physics_interpolation()


func _restart() -> void:
	_release_all()
	GameManager.restart()
	await _frames(30)


## Altura del suelo bajo (x, z), o -INF si no hay nada.
func _ground_y(x: float, z: float, from_y: float = 40.0) -> float:
	var space := level.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -40, z), 1)
	var hit: Dictionary = space.intersect_ray(q)
	return (hit.position as Vector3).y if hit else -INF


## Para el recorrido del bot: peligros "dormidos" (salvo los que el bot debe usar).
func _calm_hazards() -> void:
	for h in hazards.get_children():
		if h is FallingDebris:
			(h as FallingDebris).enabled = false
		elif h is RunawayCar:
			h.set_physics_process(false)
			(h.get_node(^"Car") as Node3D).global_position = Vector3(0, -200, 0)
		elif h is StreetCrack or h is SinkingFloor:
			# (Sin desactivar el nodo: eso quitaría también sus suelos de la física.)
			(h as Hazard).reset_hazard() # cerrada / losas en su sitio
			h.set_physics_process(false)


func _wake_hazards() -> void:
	for h in hazards.get_children():
		h.set_physics_process(true)
		if h is FallingDebris:
			(h as FallingDebris).enabled = true

#endregion


func _test_start() -> void:
	print("Salida")
	_check("Carga La Ciudad con el repartidor", player != null and package != null and cart != null, "")
	_check("Título del tramo", str(level.get(&"level_title")) == "La Ciudad", str(level.get(&"level_title")))
	_check("En solitario, el paquete sale en la carretilla", cart.is_carrying(package), "")
	var kinds: Dictionary = {}
	for h in get_tree().get_nodes_in_group(&"hazards"):
		kinds[(h.get_script() as Script).get_global_name()] = true
	_check("Todos los peligros en el nivel", kinds.size() == 6, str(kinds.keys()))
	var t0: float = level.get(&"elapsed")
	await _frames(120)
	var t1: float = level.get(&"elapsed")
	_check("El reloj del tramo corre", absf((t1 - t0) - 2.0) < 0.2, "%.2f s en 120 frames" % (t1 - t0))
	var hud: Node = level.get_node("HUD")
	var timer_label: Label = hud.get_node("%TimerLabel")
	_check("El HUD muestra el reloj", timer_label.visible and timer_label.text.begins_with("⏱ 0:0"), timer_label.text)
	_check("Cartel con el nombre del tramo", (hud.get_node("%TitleLabel") as Label).text == "LA CIUDAD", (hud.get_node("%TitleLabel") as Label).text)
	_check("No se puede volver atrás (barricada)", _ground_y(0, 13) == -INF or _ground_y(0, 9.9, 3.9) > 3.0, "")


func _test_hazards() -> void:
	print("Peligros")
	# Escombros: un cascote cae sobre el repartidor y lo empuja; sobre el paquete, lo daña.
	var debris := hazards.get_node("DebrisStreet") as FallingDebris
	debris.enabled = false
	_place_player(Vector3(-1.0, 0.1, -15.0))
	await _frames(10)
	debris.drop_at(player.global_position)
	var shadow_seen: bool = false
	for i in 30:
		await get_tree().physics_frame
		shadow_seen = shadow_seen or debris.find_children("*", "MeshInstance3D", true, false).size() > 0
	_check("Antes de caer, se ve la sombra de aviso", shadow_seen, "")
	var pushed: bool = false
	for i in 200:
		await get_tree().physics_frame
		if Vector3(player.velocity.x, 0, player.velocity.z).length() > 3.0:
			pushed = true
	_check("El cascote tumba al repartidor (empujón)", pushed, "")
	_place_body(package, Vector3(1.5, 0.7, -21.0))
	await _frames(10)
	var integrity_before: float = package.integrity
	debris.drop_at(package.global_position)
	await _frames(240)
	_check("El cascote daña el paquete", package.integrity < integrity_before - 5.0, "%.0f → %.0f" % [integrity_before, package.integrity])
	await _restart()

	# Acera que se hunde.
	var sinking := hazards.get_node("SinkingSidewalk") as SinkingFloor
	_place_player(Vector3(4.0, 0.3, -41.0))
	var fell: bool = false
	for i in 150:
		await get_tree().physics_frame
		fell = fell or player.global_position.y < -1.0
	_check("La acera se hunde si te paras encima", fell, "y = %.1f" % player.global_position.y)
	await _restart()
	var tile := sinking.get_node("Tiles").get_child(0) as Node3D
	_check("Al reiniciar, las losas vuelven", absf(tile.position.y) < 0.01, "y = %.2f" % tile.position.y)

	# Grieta: se abre y se cierra con el tiempo.
	var crack := hazards.get_node("Crack1") as StreetCrack
	var max_angle: float = 0.0
	var closed_floor: float = _ground_y(crack.global_position.x, crack.global_position.z, crack.global_position.y + 5.0)
	var lowest_floor: float = INF
	for i in 60 * 11:
		await get_tree().physics_frame
		max_angle = maxf(max_angle, rad_to_deg(absf((crack.get_node(^"HingeA") as Node3D).rotation.x)))
		if i % 10 == 0:
			lowest_floor = minf(lowest_floor, _ground_y(crack.global_position.x, crack.global_position.z, crack.global_position.y + 5.0))
	_check("La grieta se abre", max_angle > 50.0, "%.0f°" % max_angle)
	_check("Cerrada se pisa; abierta, al foso", absf(closed_floor - crack.global_position.y) < 0.2 and lowest_floor < crack.global_position.y - 4.0,
		"suelo %.1f → %.1f" % [closed_floor, lowest_floor])
	await _restart()

	# Coche sin frenos: baja la cuesta y atropella.
	var car := hazards.get_node("RunawayCar1") as RunawayCar
	var car_body := car.get_node(^"Car") as Node3D
	var lowest_x: float = INF
	for i in 60 * 8:
		await get_tree().physics_frame
		lowest_x = minf(lowest_x, car_body.global_position.x)
	_check("El coche baja la cuesta hasta el cruce", lowest_x < 12.0, "x mínima %.1f" % lowest_x)

	# Plataforma colgante: va y viene.
	var swing := hazards.get_node("SwingingPlatform") as SwingingPlatform
	var plat := swing.get_node(^"Platform") as Node3D
	var min_x: float = INF
	var max_x: float = -INF
	for i in 60 * 8:
		await get_tree().physics_frame
		min_x = minf(min_x, plat.global_position.x)
		max_x = maxf(max_x, plat.global_position.x)
	_check("La plataforma llega a los dos lados del hueco", max_x > 45.5 and min_x < 38.5, "x de %.1f a %.1f" % [min_x, max_x])
	await _restart()


func _test_collapse_crushes() -> void:
	print("Edificio que se derrumba")
	var building := hazards.get_node("CollapsingBuilding") as CollapsingBuilding
	_check("Al principio está de pie (el barranco no se puede cruzar)", _ground_y(76, -76) < 0.0, "suelo en %.1f" % _ground_y(76, -76))
	_place_player(Vector3(76, 8.2, -68.5))
	await _frames(5)
	building.force_collapse()
	for i in 60 * 7:
		await get_tree().physics_frame
		if building.fallen:
			break
	_check("Al acercarse, se cae", building.fallen, "")
	_check("Aplasta a quien está debajo", player.is_dead, "")
	await _frames(90)
	_check("Sin nadie vivo: derrota", GameManager.state == GameManager.State.DEFEAT, str(GameManager.state))
	var top: float = _ground_y(76, -76)
	_check("Queda tumbado como puente, a ras de la plaza", absf(top - 8.0) < 0.3, "suelo en %.2f" % top)
	await _restart()
	_check("Al reiniciar, vuelve a estar de pie", not building.fallen and _ground_y(76, -76) < 0.0, "")


func _test_cart_climbs_hill() -> void:
	print("Carretilla cuesta arriba")
	_calm_hazards()
	_place_body(cart, Vector3(16, 0.4, -57.5), 90.0)
	await _frames(5)
	_place_body(package, cart.global_position + Vector3.UP * (cart.platform_height + 0.62), 90.0)
	var handle: Vector3 = cart.get_grab_point_global(0)
	_place_player(Vector3(handle.x - 0.45, handle.y, handle.z))
	player.camera_rig.yaw = deg_to_rad(-90.0)
	await _frames(40)
	player.try_grab()
	await _frames(2)
	_check("Agarra la carretilla", player.held_package == cart, str(player.held_package))
	Input.action_press(&"move_forward")
	for i in 60 * 5:
		player.camera_rig.yaw = deg_to_rad(-90.0)
		await get_tree().physics_frame
	_release_all()
	await _frames(30)
	_check("Sube la cuesta empujándola", cart.global_position.x > 26.0 and cart.global_position.y > 1.8,
		"x %.1f, y %.1f" % [cart.global_position.x, cart.global_position.y])
	_check("El paquete sigue encima", cart.is_carrying(package), "")
	player.release_package()
	await _restart()


## El bot va de la salida a la entrega andando por los puntos de paso.
func _test_bot_route() -> void:
	print("Recorrido completo (bot)")
	_calm_hazards()
	var building := hazards.get_node("CollapsingBuilding") as CollapsingBuilding
	var swing := hazards.get_node("SwingingPlatform") as SwingingPlatform
	var plat := swing.get_node(^"Platform") as Node3D
	_place_player(level.call(&"get_spawn_position", 0))
	await _frames(10)
	var legs: Array = [
		["Calle de la Estación", [Vector3(0.5, 0, -4), Vector3(0, 0, -10), Vector3(0, 0, -17), Vector3(0, 0, -23), Vector3(0.8, 0, -29), Vector3(5, 0, -33), Vector3(5, 0, -47)]],
		["Cruce", [Vector3(6, 0, -56), Vector3(13, 0, -56.5)]],
		["Cuesta del Mercado", [Vector3(30, 0, -56.5), Vector3(48, 0, -56.5), Vector3(63, 0, -57)]],
		["Plaza Alta", [Vector3(72, 0, -59), Vector3(76, 0, -60)]],
	]
	if not await _walk_legs(legs):
		return
	# Al llegar a la plaza el edificio se cae; esperamos a que se quede quieto.
	for i in 60 * 8:
		await get_tree().physics_frame
		if building.fallen:
			break
	_check("El edificio se ha caído al llegar", building.fallen, "")
	if not await _walk_legs([
			["Edificio caído (puente)", [Vector3(76, 0, -66), Vector3(76, 0, -76), Vector3(76, 0, -85), Vector3(76, 0, -93.5)]],
			["Terraza y puente", [Vector3(62, 0, -94), Vector3(50.5, 0, -94)]],
		]):
		return
	# La plataforma: subir cuando está en el lado este y bajar cuando llega al oeste.
	var waited: bool = false
	for i in 60 * 12:
		await get_tree().physics_frame
		if plat.global_position.x > 45.4:
			waited = true
			break
	_check("La plataforma llega a nuestro lado", waited, "x %.1f" % plat.global_position.x)
	if not await _walk_legs([["Subir a la plataforma", [Vector3(46.0, 0, -93.5)]]]):
		return
	var on_board: bool = false
	for i in 60 * 6:
		await get_tree().physics_frame
		on_board = player.global_position.y > 7.5
		if plat.global_position.x < 38.4:
			break
	_check("Cruza el hueco en la plataforma", on_board and player.global_position.x < 41.0, "jugador en %s" % player.global_position.snapped(Vector3.ONE * 0.1))
	if not await _walk_legs([
			["Bajar de la plataforma", [Vector3(33, 0, -93.5)]],
			["Terraza oeste", [Vector3(15, 0, -94), Vector3(15, 0, -101)]],
			["Callejón 1 (baja)", [Vector3(15, 0, -112), Vector3(15, 0, -126.5)]],
			["Callejón 2 (rejilla)", [Vector3(25, 0, -126.5), Vector3(32, 0, -127)]],
			["Callejón 3 (baja)", [Vector3(32, 0, -140), Vector3(32, 0, -154)]],
			["Punto de Relevo", [Vector3(33, 0, -168)]],
		]):
		return
	var zone := level.get_node("DeliveryZone") as Node3D
	_check("El bot llega a la zona de entrega", Vector2(player.global_position.x - zone.global_position.x, player.global_position.z - zone.global_position.z).length() < 4.0 and absf(player.global_position.y) < 0.5,
		"en %s, tiempo %.0f s" % [player.global_position.snapped(Vector3.ONE * 0.1), level.get(&"elapsed")])


## Anda por los tramos; false (y un fallo) si se atasca o se muere.
func _walk_legs(legs: Array) -> bool:
	for leg: Array in legs:
		for target: Vector3 in leg[1]:
			if not await _walk_to(target):
				_check("Tramo: " + str(leg[0]), false, "atascado en %s camino de %s" % [player.global_position.snapped(Vector3.ONE * 0.1), target])
				_release_all()
				return false
		_check("Tramo: " + str(leg[0]), true, "y = %.1f" % player.global_position.y)
	return true


func _walk_to(target: Vector3) -> bool:
	var timeout: int = 60 * 14
	Input.action_press(&"move_forward")
	for i in timeout:
		var d := Vector3(target.x - player.global_position.x, 0, target.z - player.global_position.z)
		if d.length() < 0.7:
			_release_all()
			return true
		if player.is_dead:
			break
		player.camera_rig.yaw = atan2(-d.x, -d.z)
		await get_tree().physics_frame
	_release_all()
	return false


func _test_delivery() -> void:
	print("Entrega")
	_wake_hazards()
	var zone := level.get_node("DeliveryZone") as Node3D
	package.release_all()
	_place_body(package, zone.global_position + Vector3(0, 1.2, 0))
	for i in 60:
		await get_tree().physics_frame
		if GameManager.state == GameManager.State.VICTORY:
			break
	_check("El paquete en la zona: ¡tramo completado!", GameManager.state == GameManager.State.VICTORY, str(GameManager.state))
	await get_tree().create_timer(1.5).timeout
	var screen: Node = get_tree().root.get_node_or_null("VictoryScreen")
	_check("Pantalla de tramo completado con el tiempo", screen != null and (screen.get_node("%TimeValue") as Label).text != "0:00",
		(screen.get_node("%TimeValue") as Label).text if screen else "no aparece")
	_check("El juego se pausa", get_tree().paused, "")
	GameManager.restart()
	await _frames(30)
	_check("Repetir tramo: vuelta a la salida con el reloj a cero", GameManager.is_playing() and float(level.get(&"elapsed")) < 1.0 and player.global_position.z > -2.0,
		"reloj %.1f, jugador en %s" % [level.get(&"elapsed"), player.global_position.snapped(Vector3.ONE * 0.1)])
