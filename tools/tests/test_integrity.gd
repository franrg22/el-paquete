extends Node
## Test automático de la v3: integridad, explosión, vacío, derrota y reinicio.
## Uso:  godot --headless res://tools/tests/test_integrity.tscn

var failures: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	await _load_level()
	await _test_gentle_handling()
	await _test_fall_damage()
	await _test_destroy_by_impacts()
	await _test_restart()
	await _test_package_into_void()
	await _test_player_into_void()

	print("")
	print("RESULTADO: ", "TODO OK" if failures == 0 else "%d FALLOS" % failures)
	get_tree().paused = false
	get_tree().quit(1 if failures > 0 else 0)


#region Utilidades

func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %s — %s" % ["OK" if ok else "FALLO", label, detail])
	if not ok:
		failures += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _seconds(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _load_level() -> void:
	var level: Node = (load("res://scenes/levels/test_level.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	await _frames(10)
	_package().required_carriers = 1 # Aquí se prueba la integridad (v3); entre varios: test_carry.


func _level() -> Node:
	return get_tree().current_scene


func _player() -> Player:
	return _level().get_node("Players/1") as Player


func _package() -> Package:
	return _level().get_node_or_null("Package") as Package


func _drop_package(height: float, pos: Vector3 = Vector3(-30, 0, 30)) -> void:
	var package := _package()
	package.global_transform = Transform3D(Basis.IDENTITY, pos + Vector3.UP * height)
	package.linear_velocity = Vector3.ZERO
	package.angular_velocity = Vector3.ZERO
	package.reset_physics_interpolation()
	await _frames(1)


func _restart_and_wait() -> void:
	GameManager.restart()
	await _frames(15)

#endregion


func _test_gentle_handling() -> void:
	print("Manejo suave")
	var player := _player()
	var package := _package()
	_check("Empieza al 100 %", is_equal_approx(package.integrity, 100.0), "%.0f" % package.integrity)
	_check("El HUD está conectado", _level().get_node("HUD/PackagePanel").visible, "")
	await _drop_package(0.0, Vector3(-30, 0.6, 30))
	await _frames(30)
	player.global_position = package.global_position + Vector3(0, -0.5, 1.4)
	player.reset_physics_interpolation()
	await _frames(10)
	player.try_grab()
	Input.action_press(&"move_forward")
	await _frames(120)
	Input.action_release(&"move_forward")
	player.release_package()
	await _frames(90)
	_check("Llevar y soltar no lo rompe", package.integrity >= 98.0, "integridad %.1f" % package.integrity)


func _test_fall_damage() -> void:
	print("Golpes")
	var package := _package()
	var before: float = package.integrity
	await _drop_package(3.5)
	await _frames(120)
	var damage: float = before - package.integrity
	_check("Caída de 3,5 m hace daño", damage > 10.0 and damage < 60.0, "daño %.1f (integridad %.1f)" % [damage, package.integrity])
	await _seconds(1.0)
	var bar := _level().get_node("HUD/PackagePanel/VBox/IntegrityBar") as ProgressBar
	_check("La barra del HUD baja", absf(bar.value - package.integrity) < 1.0, "barra %.1f" % bar.value)


func _test_destroy_by_impacts() -> void:
	print("Romperlo a golpes")
	var destroyed_cause: Array[StringName] = []
	_package().package_destroyed.connect(func(cause: StringName) -> void: destroyed_cause.append(cause))
	var player := _player()
	var drops: int = 0
	while not _package().is_destroyed and drops < 10:
		await _drop_package(6.0)
		drops += 1
		# Antes del golpe final, ponemos al jugador al lado para ver la onda expansiva.
		player.global_position = Vector3(-28.0, 0, 30)
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		await _frames(90)
	_check("Explota al llegar a 0", destroyed_cause == [&"impacts"], "tras %d caídas de 6 m" % drops)
	_check("Aparece la explosión", _level().get_node_or_null("PackageExplosion") != null, "")
	_check("La onda empuja al jugador", player.global_position.distance_to(Vector3(-28.0, 0, 30)) > 0.5, "desplazado %.2f m" % player.global_position.distance_to(Vector3(-28.0, 0, 30)))
	_check("GameManager: derrota", GameManager.state == GameManager.State.DEFEAT and GameManager.defeat_reason == &"package_destroyed", str(GameManager.defeat_reason))
	await _seconds(2.2)
	var screen := get_tree().root.get_node_or_null("DefeatScreen")
	_check("Sale «¡DESPEDIDOS!»", screen != null and get_tree().paused, "pausa: %s" % get_tree().paused)
	if screen:
		var reason := screen.get_node("%Reason") as Label
		_check("Con el motivo", reason.text.contains("explotado"), reason.text)


func _test_restart() -> void:
	print("Reiniciar")
	await _restart_and_wait()
	_check("Se reinicia el nivel", not _package().is_destroyed and _package().visible and is_equal_approx(_package().integrity, 100.0), "integridad %.0f" % _package().integrity)
	_check("Vuelve a jugar", GameManager.is_playing() and not get_tree().paused, "")
	_check("Sin pantalla de despido", get_tree().root.get_node_or_null("DefeatScreen") == null, "")


func _test_package_into_void() -> void:
	print("Paquete al vacío")
	await _drop_package(1.0, Vector3(-36.2, 0, -34)) # Al lado del puente.
	await _frames(120)
	_check("Explota al caer al vacío", _package().is_destroyed, "")
	_check("Derrota por vacío", GameManager.defeat_reason == &"package_void", str(GameManager.defeat_reason))
	await _restart_and_wait()


func _test_player_into_void() -> void:
	print("Jugador al vacío")
	var player := _player()
	player.global_position = Vector3(-35.5, 1.0, -36.5)
	player.reset_physics_interpolation()
	await _frames(120)
	_check("Muere al caer al vacío", player.is_dead, "")
	_check("Grita al caer", player.scream_audio.playing or player._screamed, "")
	_check("Derrota: todos muertos", GameManager.defeat_reason == &"players_dead", str(GameManager.defeat_reason))
	await _restart_and_wait()
	_check("Reaparece vivo tras reiniciar", not _player().is_dead and GameManager.is_playing(), "muerto=%s jugando=%s pos=%s" % [_player().is_dead, GameManager.is_playing(), _player().global_position])
