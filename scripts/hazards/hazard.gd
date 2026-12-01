class_name Hazard
extends Node3D
## Base de los peligros (v6): un reloj compartido por red y el reinicio.
##
## El host lleva el reloj (time) y lo publica en net_time (MultiplayerSynchronizer hijo).
## Los clientes avanzan el suyo y lo van corrigiendo hacia el del host, así los peligros
## periódicos (grietas, plataformas, coches…) se mueven igual en todas las pantallas.
## Los eventos sueltos (un escombro, una losa) los decide el host y los avisa por RPC.

## Desfase inicial del ciclo (para que peligros iguales no vayan sincronizados).
@export var time_offset: float = 0.0

## Reloj replicado (lo escribe el host).
var net_time: float = 0.0
var time: float = 0.0


func _ready() -> void:
	add_to_group(&"hazards")
	time = time_offset
	net_time = time


func _physics_process(delta: float) -> void:
	_advance_clock(delta)
	_hazard_process(delta)


func _advance_clock(delta: float) -> void:
	time += delta
	if multiplayer.is_server():
		net_time = time
		return
	var error: float = net_time - time
	if absf(error) > 0.5:
		time = net_time
	else:
		time += error * 0.1


## Lo que hace cada peligro cada frame (en todos los peers).
func _hazard_process(_delta: float) -> void:
	pass


## (Host) Vuelta al estado inicial (reinicio del nivel).
func reset_hazard() -> void:
	if multiplayer.is_server():
		_rpc_reset.rpc()


@rpc("authority", "call_local", "reliable")
func _rpc_reset() -> void:
	time = time_offset
	net_time = time
	_on_reset()


func _on_reset() -> void:
	pass


## Temblor de cámara para el jugador local si está cerca de [param at].
func shake_near(at: Vector3, strength: float, radius: float) -> void:
	var player: Player = GameManager.get_local_player()
	if player == null:
		return
	var d: float = player.global_position.distance_to(at)
	if d < radius:
		player.camera_rig.add_trauma(strength * (1.0 - d / radius))


## (Host) ¿Es [param body] algo que los peligros deben "sentir"? (jugador, paquete, carretilla)
static func is_actor(body: Node) -> bool:
	return body is Player or body is Carryable
