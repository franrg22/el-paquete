extends Node
## NetworkManager (autoload): crear partida (host), unirse por IP o jugar solo.
##
## Usa ENetMultiplayerPeer. El host es el servidor (peer 1) y decide todo lo importante:
## paquete, daño, derrota y reinicio. Cada cliente manda su nombre al conectarse y el host
## le asigna un color.

## (Solo host) Un jugador se ha registrado y hay que crearle su repartidor.
signal player_registered(peer_id: int)
## (Solo host) Un jugador se ha ido.
signal player_left(peer_id: int)

enum Mode { SOLO, HOST, JOIN }

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 4
## Primer nivel real (v6). La zona de pruebas se puede elegir desde el menú.
const LEVEL_SCENE: String = "res://scenes/levels/city_01.tscn"
const TEST_LEVEL_SCENE: String = "res://scenes/levels/test_level.tscn"
const MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"

var mode: Mode = Mode.SOLO
var local_player_name: String = "Repartidor"
var port: int = DEFAULT_PORT
## Nivel que se carga al jugar (lo comparten host y clientes: el mismo para todos).
var level_scene: String = LEVEL_SCENE
## (Host) peer_id -> {"name": String, "color": int}
var players_info: Dictionary = {}
## Mensaje para el menú al volver (p. ej. "El host ha cerrado la partida").
var last_message: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_online() -> bool:
	return mode != Mode.SOLO


func start_solo(player_name: String = "") -> void:
	_close_peer()
	mode = Mode.SOLO
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_register_host(player_name)
	_go_to_level()


func start_host(player_name: String = "", host_port: int = DEFAULT_PORT) -> Error:
	_close_peer()
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(host_port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	port = host_port
	_register_host(player_name)
	_go_to_level()
	return OK


func start_join(player_name: String, address: String, host_port: int = DEFAULT_PORT) -> Error:
	_close_peer()
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(address, host_port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.JOIN
	port = host_port
	local_player_name = _clean_name(player_name)
	players_info.clear()
	# El nivel se carga ya; el host creará nuestro repartidor cuando nos registremos.
	_go_to_level()
	return OK


## Sale de la partida y vuelve al menú.
func leave(message: String = "") -> void:
	last_message = message
	_close_peer()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.SOLO
	players_info.clear()
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)


func get_player_name(peer_id: int) -> String:
	return players_info.get(peer_id, {}).get("name", "Repartidor %d" % peer_id)


func get_color_index(peer_id: int) -> int:
	return players_info.get(peer_id, {}).get("color", 0)


## IPs de esta máquina en la red local (para decírsela a los amigos).
func get_local_ips() -> PackedStringArray:
	var result := PackedStringArray()
	for ip: String in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			result.append(ip)
	return result


func _register_host(player_name: String) -> void:
	local_player_name = _clean_name(player_name)
	players_info.clear()
	players_info[1] = {"name": local_player_name, "color": 0}


func _go_to_level() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(level_scene)


func _close_peer() -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null:
		return
	if mode == Mode.JOIN and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		# Despedida ordenada: el host se entera antes de que cerremos (si no, aún nos manda datos).
		peer.get_peer(1).peer_disconnect_later()
		peer.host.flush()
	peer.close()


func _clean_name(player_name: String) -> String:
	var cleaned: String = player_name.strip_edges().substr(0, 16)
	return cleaned if cleaned != "" else "Repartidor"


func _free_color() -> int:
	var used: Array = players_info.values().map(func(info: Dictionary) -> int: return info.color)
	for c in MAX_PLAYERS:
		if not used.has(c):
			return c
	return 0


func _on_connected_to_server() -> void:
	_rpc_register.rpc_id(1, local_player_name)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_register(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	if players_info.size() >= MAX_PLAYERS:
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(peer_id)
		return
	players_info[peer_id] = {"name": _clean_name(player_name), "color": _free_color()}
	player_registered.emit(peer_id)


func _on_peer_disconnected(peer_id: int) -> void:
	if multiplayer.is_server() and players_info.has(peer_id):
		players_info.erase(peer_id)
		player_left.emit(peer_id)


func _on_connection_failed() -> void:
	leave("No se ha podido conectar. ¿La IP es correcta y el host ha creado la partida?")


func _on_server_disconnected() -> void:
	leave("El host ha cerrado la partida.")
