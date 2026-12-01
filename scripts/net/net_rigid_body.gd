class_name NetRigidBody
extends RigidBody3D
## Cuerpo físico sincronizado en red: lo simula SOLO el host (servidor).
##
## En el host: física normal; publica posición y rotación (net_position / net_rotation) que
## replica un MultiplayerSynchronizer hijo.
## En los clientes: congelado (cinemático) y sigue la posición del host interpolando.
## Si un cliente lo empuja, se lo pide al host con [method request_push].

## Estado replicado (lo escribe el host, lo leen los clientes).
var net_position: Vector3 = Vector3.ZERO
var net_rotation: Quaternion = Quaternion.IDENTITY

## Suavizado de los clientes (más alto = más pegado al host, más tirones si hay lag).
@export var net_smoothing: float = 18.0

var _initial_transform: Transform3D


func _ready() -> void:
	add_to_group(&"net_bodies")
	_initial_transform = global_transform
	net_position = global_position
	net_rotation = global_basis.get_rotation_quaternion()
	if not multiplayer.is_server():
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true


func _physics_process(delta: float) -> void:
	_net_update(delta)


func _net_update(delta: float) -> void:
	if multiplayer.is_server():
		net_position = global_position
		net_rotation = global_basis.get_rotation_quaternion()
		return
	var t: float = 1.0 - exp(-net_smoothing * delta)
	if global_position.distance_squared_to(net_position) > 25.0:
		t = 1.0 # Muy lejos (acaba de aparecer o se ha reiniciado): sin interpolar.
	global_position = global_position.lerp(net_position, t)
	var current: Quaternion = global_basis.get_rotation_quaternion()
	global_basis = Basis(current.slerp(net_rotation.normalized(), t))


## Empuja el cuerpo. En un cliente se lo pide al host (que es quien lo simula).
func request_push(impulse: Vector3, offset: Vector3, max_speed: float) -> void:
	if multiplayer.is_server():
		_apply_push(impulse, offset, max_speed)
	else:
		_rpc_push.rpc_id(1, impulse, offset, max_speed)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_push(impulse: Vector3, offset: Vector3, max_speed: float) -> void:
	if multiplayer.is_server():
		_apply_push(impulse, offset, max_speed)


func _apply_push(impulse: Vector3, offset: Vector3, max_speed: float) -> void:
	# El host valida: nunca empuja más rápido que quien empuja.
	if impulse.length() > mass * max_speed or linear_velocity.dot(impulse.normalized()) >= max_speed:
		return
	apply_impulse(impulse, offset)


## Vuelve a su sitio de inicio (lo usa el reinicio del nivel; solo el host).
func reset_state() -> void:
	if not multiplayer.is_server():
		return
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = _initial_transform
	net_position = global_position
	net_rotation = global_basis.get_rotation_quaternion()
	reset_physics_interpolation()
