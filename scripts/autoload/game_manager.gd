extends Node
## GameManager (autoload): estado de la partida.
##
## Registra jugadores y paquete, decide la derrota ("¡DESPEDIDOS!") y reinicia.
## En red, SOLO el host decide derrota y reinicio, y se lo comunica a todos por RPC.

signal package_registered(package: Package)
signal players_changed
## reason: "package_destroyed", "package_void" o "players_dead".
signal defeat(reason: StringName)
## v6: el paquete ha llegado al punto de entrega.
signal victory(time: float, integrity: float)
signal restarted

enum State { PLAYING, DEFEAT, VICTORY }

const DEFEAT_SCREEN: String = "res://scenes/ui/defeat_screen.tscn"
const VICTORY_SCREEN: String = "res://scenes/ui/victory_screen.tscn"

## Segundos entre la derrota y la pantalla de despido (para ver la explosión).
@export var defeat_screen_delay: float = 1.8

var state: State = State.PLAYING
var package: Package = null
var players: Array[Player] = []
var defeat_reason: StringName = &""
## Nivel actual (lo pone el propio nivel); el host le pide que se reinicie.
var level: Node = null

var _defeat_screen: Node = null
## Resultado del último tramo completado (para la pantalla y, en la v8, las propinas).
var last_time: float = 0.0
var last_integrity: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func register_player(player: Player) -> void:
	_cleanup()
	if players.has(player):
		return
	players.append(player)
	player.died.connect(_on_player_died)
	players_changed.emit()


func unregister_player(player: Player) -> void:
	players.erase(player)
	players_changed.emit()
	# Si se va alguien y los que quedan están todos muertos, también es derrota.
	if multiplayer.is_server() and not players.is_empty():
		_check_all_dead()


func register_package(new_package: Package) -> void:
	package = new_package
	if not new_package.package_destroyed.is_connected(_on_package_destroyed):
		new_package.package_destroyed.connect(_on_package_destroyed)
	package_registered.emit(new_package)


func get_player(peer_id: int) -> Player:
	_cleanup()
	for p: Player in players:
		if p.get_multiplayer_authority() == peer_id:
			return p
	return null


func get_local_player() -> Player:
	_cleanup()
	for p: Player in players:
		if p.is_local:
			return p
	return null


func is_playing() -> bool:
	return state == State.PLAYING


## Solo el host decide la derrota; se comunica a todos.
func trigger_defeat(reason: StringName) -> void:
	if state != State.PLAYING or not multiplayer.is_server():
		return
	_rpc_defeat.rpc(reason)


@rpc("authority", "call_local", "reliable")
func _rpc_defeat(reason: StringName) -> void:
	if state != State.PLAYING:
		return
	state = State.DEFEAT
	defeat_reason = reason
	defeat.emit(reason)
	await get_tree().create_timer(defeat_screen_delay).timeout
	if state == State.DEFEAT and _defeat_screen == null:
		_show_defeat_screen(reason)


## (Host) El paquete ha llegado: tramo completado para todos.
func trigger_victory() -> void:
	if state != State.PLAYING or not multiplayer.is_server():
		return
	var elapsed: float = level.get(&"elapsed") if is_instance_valid(level) and &"elapsed" in level else 0.0
	var integrity: float = package.integrity if is_instance_valid(package) else 0.0
	_rpc_victory.rpc(elapsed, integrity)


@rpc("authority", "call_local", "reliable")
func _rpc_victory(time: float, integrity: float) -> void:
	if state != State.PLAYING:
		return
	state = State.VICTORY
	last_time = time
	last_integrity = integrity
	victory.emit(time, integrity)
	await get_tree().create_timer(1.2).timeout
	if state == State.VICTORY and _defeat_screen == null:
		_defeat_screen = (load(VICTORY_SCREEN) as PackedScene).instantiate()
		get_tree().root.add_child(_defeat_screen)
		_defeat_screen.call(&"setup", time, integrity)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().paused = true


## Cualquiera puede pedir reiniciar; lo hace el host para todos (en v7: volver al almacén).
func request_restart() -> void:
	if multiplayer.is_server():
		_server_restart()
	else:
		_rpc_request_restart.rpc_id(1)


## Alias de la v3 (lo usan los tests).
func restart() -> void:
	request_restart()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_restart() -> void:
	if multiplayer.is_server():
		_server_restart()


func _server_restart() -> void:
	_rpc_restart.rpc()
	if is_instance_valid(level) and level.has_method(&"reset_level"):
		level.call(&"reset_level")


@rpc("authority", "call_local", "reliable")
func _rpc_restart() -> void:
	if _defeat_screen:
		_defeat_screen.queue_free()
		_defeat_screen = null
	state = State.PLAYING
	defeat_reason = &""
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	restarted.emit()


func _show_defeat_screen(reason: StringName) -> void:
	_defeat_screen = (load(DEFEAT_SCREEN) as PackedScene).instantiate()
	get_tree().root.add_child(_defeat_screen)
	_defeat_screen.call(&"setup", reason)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true


## Al salir de la partida (volver al menú) se limpia todo.
func reset_session() -> void:
	if _defeat_screen:
		_defeat_screen.queue_free()
		_defeat_screen = null
	state = State.PLAYING
	defeat_reason = &""
	players.clear()
	package = null
	level = null


func _on_package_destroyed(cause: StringName) -> void:
	trigger_defeat(&"package_void" if cause == &"void" else &"package_destroyed")


func _on_player_died(_player: Player, _cause: StringName) -> void:
	_check_all_dead()


func _check_all_dead() -> void:
	_cleanup()
	for p: Player in players:
		if not p.is_dead:
			return
	trigger_defeat(&"players_dead")


func _cleanup() -> void:
	for i in range(players.size() - 1, -1, -1):
		if not is_instance_valid(players[i]):
			players.remove_at(i)
