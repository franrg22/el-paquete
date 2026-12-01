extends Node
## Test de red (v4): dos procesos de Godot, un host y un cliente, conectados por ENet.
##
## Uso (dos terminales, o dos procesos en segundo plano):
##   godot --headless res://tools/tests/test_network.tscn -- --role=host --port=7790
##   godot --headless res://tools/tests/test_network.tscn -- --role=client --port=7790
## Con --city se juega en La Ciudad (nivel 1) en vez del nivel de pruebas.
## Con --expect=4 en el host y dos procesos más con --role=extra, prueba la partida llena
## (4 jugadores) y que el host quite bien a los que se van.
##
## El host dirige las fases por RPC; cada lado comprueba lo que ve. Cubre el "Hecho cuando"
## de la v4: moverse, llevar el paquete, romperlo, que ambos vean lo mismo y reiniciar juntos.

var role: String = "host"
var port: int = 7790
var expected_players: int = 2
var failures: int = 0
var _inbox: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
		elif arg.begins_with("--port="):
			port = arg.trim_prefix("--port=").to_int()
		elif arg.begins_with("--expect="):
			expected_players = arg.trim_prefix("--expect=").to_int()
	if not has_meta(&"harness"):
		# Esta escena se descarga al cargar el nivel: el test sigue en un nodo fijo en la raíz.
		var harness := Node.new()
		harness.name = "NetHarness"
		harness.set_script(get_script())
		harness.set_meta(&"harness", true)
		get_tree().root.add_child.call_deferred(harness)
		return
	_run.call_deferred()


func _run() -> void:
	get_tree().create_timer(90.0, true).timeout.connect(func() -> void: _finish("TIEMPO AGOTADO"))
	NetworkManager.level_scene = NetworkManager.LEVEL_SCENE if "--city" in OS.get_cmdline_user_args() else NetworkManager.TEST_LEVEL_SCENE
	if role == "host":
		await _run_host()
	elif role == "extra":
		await _run_extra()
	else:
		await _run_client()


#region Utilidades

func _check(label: String, ok: bool, detail: String = "") -> void:
	print("  [%s] (%s) %s — %s" % ["OK" if ok else "FALLO", role, label, detail])
	if not ok:
		failures += 1


func _seconds(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _wait_until(condition: Callable, timeout: float = 15.0) -> bool:
	var elapsed: float = 0.0
	while not condition.call():
		await get_tree().process_frame
		elapsed += get_process_delta_time()
		if elapsed > timeout:
			return false
	return true


## Espera un mensaje del otro lado (lo mandan con _rpc_msg).
func _wait_msg(key: String, timeout: float = 15.0) -> Variant:
	var ok: bool = await _wait_until(func() -> bool: return _inbox.has(key), timeout)
	if not ok:
		_check("Mensaje '%s' recibido" % key, false, "no ha llegado")
		return null
	return _inbox[key]


func _send(key: String, value: Variant = true) -> void:
	_rpc_msg.rpc(key, value)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_msg(key: String, value: Variant) -> void:
	_inbox[key] = value


func _local() -> Player:
	return GameManager.get_local_player()


func _finish(result: String = "") -> void:
	if result == "":
		result = "TODO OK" if failures == 0 else "%d FALLOS" % failures
	print("RESULTADO (%s): %s" % [role, result])
	get_tree().paused = false
	get_tree().quit(0 if result == "TODO OK" else 1)

#endregion


#region Host

func _run_host() -> void:
	var err: Error = NetworkManager.start_host("Host", port)
	_check("Crea la partida", err == OK, error_string(err))
	var joined: bool = await _wait_until(func() -> bool: return GameManager.players.size() == expected_players, 25.0)
	_check("Se unen todos y aparece su repartidor", joined, "%d/%d jugadores" % [GameManager.players.size(), expected_players])
	if not joined:
		_finish()
		return
	var remote: Player = null
	for p: Player in GameManager.players:
		if p.player_name == "Cliente":
			remote = p
	var colors: Array = GameManager.players.map(func(p: Player) -> int: return p.color_index)
	_check("Cada jugador con su color", colors.size() == expected_players and colors.all(func(c: int) -> bool: return colors.count(c) == 1), str(colors))
	_check("Colores distintos", remote.color_index != _local().color_index, "host %d, cliente %d" % [_local().color_index, remote.color_index])
	_check("Nombre del cliente", remote.player_name == "Cliente", remote.player_name)

	# 1) El cliente se mueve y el host lo ve.
	_send("move")
	var client_pos: Vector3 = await _wait_msg("moved")
	await _seconds(0.4)
	_check("El host ve moverse al cliente", remote.global_position.distance_to(client_pos) < 0.5,
		"cliente dice %s, host ve %s" % [client_pos.snapped(Vector3.ONE * 0.01), remote.global_position.snapped(Vector3.ONE * 0.01)])

	# 2) Ponemos el paquete delante del cliente y lo agarra (petición al host).
	var package: Package = GameManager.package
	var facing: Vector3 = remote.get_facing_direction()
	package.global_transform = Transform3D(Basis.IDENTITY, remote.global_position + facing * 1.2 + Vector3.UP * 0.6)
	package.linear_velocity = Vector3.ZERO
	package.angular_velocity = Vector3.ZERO
	await _seconds(0.5)
	_send("grab")
	await _wait_msg("grabbed")
	_check("El host concede el agarre al cliente", package.is_held_by(remote), "portadores: %d" % package.holders.size())

	# 2b) v5: el host coge la otra asa → lo llevan entre los dos.
	var me: Player = _local()
	var free_index: int = 1 if package.holders.has(0) else 0
	var handle: Vector3 = package.get_grab_point_global(free_index)
	var outward: Vector3 = package.get_grab_normal_global(free_index)
	outward.y = 0.0
	outward = outward.normalized()
	me.global_position = Vector3(handle.x, 0.0, handle.z) + outward * 0.45
	me.model.rotation.y = atan2(outward.x, outward.z) # mirando hacia el paquete
	me.velocity = Vector3.ZERO
	me.reset_physics_interpolation()
	await _seconds(0.3)
	var both: bool = package.server_grab(me, free_index)
	await _seconds(1.2)
	_check("Lo agarran los dos a la vez", both and package.carrier_count == 2, "%d portadores" % package.carrier_count)
	_check("Entre los dos lo levantan", package.global_position.y > 0.72, "centro a %.2f m (apoyado 0,60)" % package.global_position.y)
	_send("report_carriers")
	var client_carriers: Dictionary = await _wait_msg("carriers")
	_check("El cliente ve 2 portadores y al host cargando", client_carriers.count == 2 and client_carriers.host_carrying, str(client_carriers))
	package.request_release(me)
	await _seconds(0.5)

	# 3) El cliente lo lleva: el host lo simula y ambos lo ven en el mismo sitio.
	_send("carry")
	var client_view: Dictionary = await _wait_msg("carried")
	var gap: float = package.global_position.distance_to(remote.global_position)
	_check("El paquete va con el cliente (simulado en el host)", gap < 1.8, "separación %.2f m" % gap)
	_check("Host y cliente ven el paquete en el mismo sitio", package.global_position.distance_to(client_view.package) < 0.6,
		"diferencia %.2f m" % package.global_position.distance_to(client_view.package))

	# 4) Daño: lo decide el host y el cliente lo ve.
	package.apply_damage(40.0)
	await _seconds(0.5)
	_send("report_integrity")
	var client_integrity: float = await _wait_msg("integrity")
	_check("El cliente ve el daño", is_equal_approx(client_integrity, package.integrity), "host %.0f, cliente %.0f" % [package.integrity, client_integrity])

	# 5) Romperlo: explosión y "¡DESPEDIDOS!" en los dos.
	package.apply_damage(100.0)
	await _seconds(2.6)
	_check("Derrota en el host", GameManager.state == GameManager.State.DEFEAT and get_tree().root.has_node("DefeatScreen"), str(GameManager.defeat_reason))
	_send("report_defeat")
	var client_defeat: Dictionary = await _wait_msg("defeat")
	_check("Derrota en el cliente", client_defeat.state and client_defeat.screen and client_defeat.destroyed, str(client_defeat))

	# 6) El cliente pide reiniciar; el host reinicia a todos.
	_send("restart")
	await _wait_msg("restart_sent")
	await _seconds(1.5)
	_check("El host reinicia", GameManager.is_playing() and not get_tree().paused and not package.is_destroyed and is_equal_approx(package.integrity, 100.0),
		"jugando=%s integridad=%.0f" % [GameManager.is_playing(), package.integrity])
	_send("report_restart")
	var client_restart: Dictionary = await _wait_msg("restarted")
	_check("El cliente reinicia con el host", client_restart.playing and not client_restart.paused and client_restart.integrity == 100.0 and not client_restart.destroyed,
		str(client_restart))
	_check("El cliente reaparece en su sitio", client_restart.alive and client_restart.position.distance_to(GameManager.level.get_spawn_position(remote.color_index)) < 0.6,
		str(client_restart.position))

	# 7) Los extra se van: el host quita sus repartidores y la partida sigue.
	if expected_players > 2:
		_send("extra_leave")
		var left: bool = await _wait_until(func() -> bool: return GameManager.players.size() == 2, 8.0)
		_check("El host quita a los que se van", left, "%d jugadores" % GameManager.players.size())
		_check("La partida sigue", GameManager.is_playing() and not GameManager.package.is_destroyed, "")

	_send("finish")
	await _seconds(0.5)
	_finish()

#endregion


#region Extra (relleno para probar la partida llena)

func _run_extra() -> void:
	await _seconds(1.0)
	NetworkManager.start_join("Extra%d" % (randi() % 100), "127.0.0.1", port)
	await _wait_msg("extra_leave", 80.0)
	var me: Player = _local()
	_check("Estaba dentro", me != null, "")
	NetworkManager.leave()
	await _seconds(1.0)
	_finish()

#endregion


#region Cliente

func _run_client() -> void:
	await _seconds(0.5)
	var err: Error = NetworkManager.start_join("Cliente", "127.0.0.1", port)
	_check("Se conecta", err == OK, error_string(err))
	var all_there: bool = await _wait_until(func() -> bool: return _local() != null and GameManager.players.size() == 2 and GameManager.package != null, 20.0)
	_check("Ve su repartidor, el del host y el paquete", all_there, "%d jugadores" % GameManager.players.size())
	if not all_there:
		_finish()
		return
	var player: Player = _local()
	_check("Controla solo el suyo", player.is_local and player.get_multiplayer_authority() == multiplayer.get_unique_id(), "")
	_check("El paquete lo simula el host (aquí está congelado)", GameManager.package.freeze, "")

	await _wait_msg("move")
	if "--city" in OS.get_cmdline_user_args():
		# En La Ciudad la salida es estrecha: nos vamos al cruce, que está despejado.
		player.global_position = Vector3(-3.0, 0.0, -57.0)
		player.reset_physics_interpolation()
		await _seconds(0.3)
	Input.action_press(&"move_right")
	await _seconds(1.5)
	Input.action_release(&"move_right")
	await _seconds(0.5)
	_send("moved", player.global_position)

	await _wait_msg("grab")
	await _seconds(0.3)
	var asked: bool = player.try_grab()
	await _wait_until(func() -> bool: return player.held_package != null, 3.0)
	_check("Pide agarrar y el host se lo concede", asked and player.held_package != null and player.carry_point >= 0, "punto %d" % player.carry_point)
	_send("grabbed")

	await _wait_msg("report_carriers")
	var host_player: Player = GameManager.get_player(1)
	_send("carriers", {"count": GameManager.package.carrier_count, "host_carrying": host_player != null and host_player.carry_point >= 0})

	await _wait_msg("carry")
	Input.action_press(&"move_right")
	await _seconds(1.0)
	Input.action_release(&"move_right")
	await _seconds(0.6)
	_check("Sigue cargándolo", player.held_package != null, "")
	_send("carried", {"package": GameManager.package.global_position, "player": player.global_position})

	await _wait_msg("report_integrity")
	_send("integrity", GameManager.package.integrity)

	await _wait_msg("report_defeat")
	_send("defeat", {
		"state": GameManager.state == GameManager.State.DEFEAT,
		"screen": get_tree().root.has_node("DefeatScreen"),
		"destroyed": GameManager.package.is_destroyed,
	})

	await _wait_msg("restart")
	GameManager.request_restart()
	_send("restart_sent")

	await _wait_msg("report_restart")
	_send("restarted", {
		"playing": GameManager.is_playing(),
		"paused": get_tree().paused,
		"integrity": GameManager.package.integrity,
		"destroyed": GameManager.package.is_destroyed,
		"alive": not player.is_dead,
		"position": player.global_position,
	})
	await _wait_msg("finish")
	_finish()

#endregion
