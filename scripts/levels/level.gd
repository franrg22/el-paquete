class_name Level
extends Node3D
## Nivel jugable (v4): crea un repartidor por jugador conectado y se reinicia sin recargar.
##
## El host crea los jugadores con el MultiplayerSpawner (que los replica en los clientes) y,
## al reiniciar, recoloca jugadores, paquete y objetos físicos. Reiniciar así (en vez de
## recargar la escena) evita que host y clientes se desincronicen.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")

@onready var players_root: Node3D = $Players
@onready var spawner: MultiplayerSpawner = $PlayerSpawner
@onready var spawn_points: Node3D = $SpawnPoints


func _ready() -> void:
	GameManager.level = self
	spawner.spawn_function = _create_player
	if not multiplayer.is_server():
		return
	NetworkManager.player_registered.connect(_spawn_player)
	NetworkManager.player_left.connect(_remove_player)
	# El host (o el jugador en solitario) y quien ya se hubiera registrado.
	if NetworkManager.players_info.is_empty():
		NetworkManager.players_info[multiplayer.get_unique_id()] = {"name": NetworkManager.local_player_name, "color": 0}
	for peer_id: int in NetworkManager.players_info.keys():
		_spawn_player(peer_id)


func _exit_tree() -> void:
	if GameManager.level == self:
		GameManager.reset_session()


## (Host) Crea el repartidor de un jugador en un punto de salida libre.
func _spawn_player(peer_id: int) -> void:
	if players_root.has_node(str(peer_id)):
		return
	var index: int = NetworkManager.get_color_index(peer_id)
	spawner.spawn({
		"id": peer_id,
		"name": NetworkManager.get_player_name(peer_id),
		"color": index,
		"position": get_spawn_position(index),
	})


## Se ejecuta en TODOS los peers (lo llama el MultiplayerSpawner) con los mismos datos.
func _create_player(data: Variant) -> Node:
	var info: Dictionary = data
	var player: Player = PLAYER_SCENE.instantiate()
	player.name = str(info.id)
	player.player_name = info.name
	player.color_index = info.color
	player.position = info.position
	player.net_position = info.position
	return player


func _remove_player(peer_id: int) -> void:
	var player := players_root.get_node_or_null(str(peer_id)) as Player
	if player:
		player.release_package()
		player.queue_free()


func get_spawn_position(index: int) -> Vector3:
	var markers: Array[Node] = spawn_points.get_children()
	if markers.is_empty():
		return Vector3.ZERO
	return (markers[index % markers.size()] as Node3D).global_position


## (Host) Vuelta a empezar: jugadores a su sitio y vivos, paquete nuevo y objetos colocados.
func reset_level() -> void:
	if not multiplayer.is_server():
		return
	for node in players_root.get_children():
		var player := node as Player
		if player:
			player.server_respawn(get_spawn_position(player.color_index))
	if is_instance_valid(GameManager.package):
		GameManager.package.server_reset()
	for body in get_tree().get_nodes_in_group(&"net_bodies"):
		if body is NetRigidBody and not body is Package:
			(body as NetRigidBody).reset_state()
