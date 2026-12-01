class_name Carryable
extends NetRigidBody
## Algo que se agarra y se lleva con FUERZAS (no reparentando): el paquete, la carretilla…
##
## Cada portador sujeta un punto de agarre (Marker3D en GrabPoints): un muelle amortiguado
## lleva ese punto hacia sus manos, otro muelle suave lo orienta hacia él y una fuerza
## compensa el peso. Las fuerzas de todos los portadores se SUMAN: si tiran hacia lados
## opuestos, la caja gira y se tambalea; si uno salta, deja de levantar y desequilibra.
##
## Red: lo simula solo el host (NetRigidBody). Agarrar/soltar se pide al host, que valida y
## avisa al jugador. El número de portadores se replica (los clientes lo usan para su velocidad).

signal grabbed(player: Player, point_index: int)
## reason: "released", "thrown", "stretched", "destroyed".
signal released(player: Player, point_index: int, reason: StringName)

@export_group("Sujeción")
## Rigidez del muelle que lleva el agarre hacia las manos (por kg).
@export var hold_stiffness: float = 140.0
## Amortiguación de ese muelle (más alto = menos rebote).
@export var hold_damping: float = 16.0
## Rigidez del muelle que orienta la cara agarrada hacia el portador.
@export var rotation_stiffness: float = 14.0
## Amortiguación del giro (más bajo = se balancea más).
@export var rotation_damping: float = 3.2
## Si el agarre se separa más que esto de las manos…
@export var break_distance: float = 0.9
## …durante este tiempo, se suelta solo.
@export var break_time: float = 0.45
## 1 = los portadores lo levantan; 0 = no (va sobre ruedas, como la carretilla).
@export_range(0.0, 1.0) var lift_factor: float = 1.0
## Fracción de lo que levanta un portador que está en el aire (saltar desequilibra).
@export_range(0.0, 1.0) var airborne_lift: float = 0.2
## Solo gira en horizontal hacia el portador, sin enderezarse (la carretilla puede volcar).
@export var yaw_only_orientation: bool = false
## Multiplica la velocidad del portador (además del "cargando" del propio jugador).
@export var carry_speed_factor: float = 1.0
@export var prompt_text: String = "Agarrar  [E / RB]"

## Portadores actuales (solo en el host): índice de punto de agarre -> Player.
var holders: Dictionary = {}
var grab_points: Array[Marker3D] = []
## Número de portadores. Replicado: los clientes lo usan para saber lo rápido que van.
var carrier_count: int = 0

var _stretch_timers: Dictionary = {}
var _pending_exceptions: Array[Player] = []
var _highlighted_point: int = -1
var _inertia_factor: float = 0.2
var _half_extent: float = 0.6
## Fuerza que aplicamos nosotros en el último frame (para no confundirla con un golpe).
var _applied_force: Vector3 = Vector3.ZERO

@onready var prompt: Label3D = $GrabPrompt
@onready var grab_audio: AudioStreamPlayer3D = get_node_or_null(^"Audio/Grab")
@onready var throw_audio: AudioStreamPlayer3D = get_node_or_null(^"Audio/Throw")


func _ready() -> void:
	super._ready()
	add_to_group(&"carryables")
	for child in $GrabPoints.get_children():
		if child is Marker3D:
			grab_points.append(child as Marker3D)
	for child in get_children():
		var shape_node := child as CollisionShape3D
		if shape_node and shape_node.shape is BoxShape3D:
			var size: Vector3 = (shape_node.shape as BoxShape3D).size
			# Momento de inercia aproximado girando en vertical, por kg.
			_inertia_factor = (size.x * size.x + size.z * size.z) / 12.0
			_half_extent = maxf(size.x, size.z) * 0.5
			break
	contact_monitor = true
	max_contacts_reported = 6
	prompt.text = prompt_text
	set_highlight(-1)


func _physics_process(delta: float) -> void:
	_net_update(delta)
	_carry_process(delta)


func _carry_process(delta: float) -> void:
	if _highlighted_point >= 0:
		prompt.global_position = get_grab_point_global(_highlighted_point) + Vector3.UP * 0.55
	if not multiplayer.is_server():
		return
	_clear_pending_exceptions()
	_applied_force = Vector3.ZERO
	if not holders.is_empty():
		_apply_hold_forces(delta)


#region Para las clases hijas

## ¿Se puede agarrar ahora? (el paquete explotado, no).
func can_be_grabbed() -> bool:
	return true


## Lo que multiplica la velocidad de quien lo lleva.
func get_speed_factor() -> float:
	return carry_speed_factor


## Qué parte del peso levantan los portadores (0-1).
func _lift_scale() -> float:
	return lift_factor

#endregion


#region API de agarre (el host valida)

## Índice del punto más cercano a [param from] dentro de [param max_distance], o -1.
## En el host ignora los ocupados; los clientes no lo saben (el host valida igualmente).
func get_free_point_near(from: Vector3, max_distance: float) -> int:
	var best: int = -1
	var best_distance: float = max_distance
	for i in grab_points.size():
		if holders.has(i):
			continue
		var d: float = from.distance_to(get_grab_point_global(i))
		if d <= best_distance:
			best_distance = d
			best = i
	return best


func get_grab_point_global(index: int) -> Vector3:
	return grab_points[index].global_position


## Normal hacia fuera de la cara donde está el punto de agarre, en coordenadas de mundo.
func get_grab_normal_global(index: int) -> Vector3:
	return (global_basis * _get_grab_normal_local(index)).normalized()


func is_held_by(player: Player) -> bool:
	return holders.values().has(player)


## El jugador local pide agarrar el punto [param index]. En un cliente viaja al host.
func request_grab_from(player: Player, index: int) -> void:
	if multiplayer.is_server():
		server_grab(player, index)
	else:
		_rpc_request_grab.rpc_id(1, index)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_grab(index: int) -> void:
	if not multiplayer.is_server():
		return
	var player: Player = GameManager.get_player(multiplayer.get_remote_sender_id())
	if player:
		server_grab(player, index)


## (Host) Valida y aplica el agarre. Devuelve si se ha concedido.
func server_grab(player: Player, index: int, max_distance: float = -1.0) -> bool:
	if not multiplayer.is_server() or not can_be_grabbed() or player.is_dead:
		return false
	if player.held_package != null and player.held_package != self:
		return false # Ya lleva otra cosa.
	if max_distance < 0.0:
		max_distance = player.grab_range
	if index < 0 or index >= grab_points.size() or holders.has(index) or is_held_by(player):
		return false
	var hand: Vector3 = player.get_hand_position()
	if hand.distance_to(get_grab_point_global(index)) > max_distance + 0.5:
		return false
	holders[index] = player
	carrier_count = holders.size()
	_stretch_timers[index] = 0.0
	_pending_exceptions.erase(player)
	add_collision_exception_with(player)
	player.add_collision_exception_with(self)
	sleeping = false
	_rpc_sfx.rpc(&"grab", 0.0)
	player.confirm_grab(self, index)
	grabbed.emit(player, index)
	return true


## Compatibilidad con la v2/v3 (tests): agarre directo en el host.
func request_grab(player: Player, index: int, max_distance: float) -> bool:
	return server_grab(player, index, max_distance)


## El jugador local pide soltar (o lanzar, con [param throw_velocity]). En un cliente viaja al host.
func request_release_from(player: Player, throw_velocity: Vector3 = Vector3.ZERO) -> void:
	if multiplayer.is_server():
		request_release(player, throw_velocity)
	else:
		_rpc_request_release.rpc_id(1, throw_velocity)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_release(throw_velocity: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var player: Player = GameManager.get_player(multiplayer.get_remote_sender_id())
	if player:
		# El host no se fía: limita la velocidad de lanzamiento.
		request_release(player, throw_velocity.limit_length(player.throw_speed + player.throw_up_speed + 1.0))


## (Host) Suelta. Con [param throw_velocity] distinto de cero, además lo lanza (si lo
## llevaba solo él; entre varios no se puede lanzar).
func request_release(player: Player, throw_velocity: Vector3 = Vector3.ZERO) -> void:
	if not multiplayer.is_server():
		return
	for index: int in holders.keys():
		if holders[index] == player:
			var reason: StringName = &"released"
			if throw_velocity != Vector3.ZERO and holders.size() == 1:
				reason = &"thrown"
				apply_central_impulse(throw_velocity * mass * _lift_scale())
				_on_thrown()
				_rpc_sfx.rpc(&"throw", 0.0)
			_release_point(index, reason)
			return


## (Host) Suelta a todos (reinicio, explosión…).
func release_all(reason: StringName = &"released") -> void:
	if not multiplayer.is_server():
		return
	for index: int in holders.keys():
		_release_point(index, reason)


func _on_thrown() -> void:
	pass


func set_highlight(index: int) -> void:
	if _highlighted_point == index and is_node_ready():
		return
	_highlighted_point = index
	for i in grab_points.size():
		var ring := grab_points[i].get_node_or_null(^"Highlight") as Node3D
		if ring:
			ring.visible = i == index
	prompt.visible = index >= 0
	if index >= 0:
		prompt.global_position = get_grab_point_global(index) + Vector3.UP * 0.55


func reset_state() -> void:
	release_all()
	super.reset_state()

#endregion


#region Fuerzas de sujeción

func _apply_hold_forces(delta: float) -> void:
	sleeping = false
	var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity")) * gravity_scale
	var carriers: int = holders.size()
	var share_mass: float = mass / carriers
	var lift_scale: float = _lift_scale()
	var torque := Vector3.ZERO

	for index: int in holders.keys():
		var player: Player = holders[index]
		if not is_instance_valid(player) or player.is_dead:
			_release_point(index, &"released")
			continue

		# 1) Muelle: el punto de agarre persigue las manos. Las fuerzas de todos se suman.
		var point: Vector3 = get_grab_point_global(index)
		var r: Vector3 = point - global_position
		var point_velocity: Vector3 = linear_velocity + angular_velocity.cross(r)
		var error: Vector3 = player.get_hand_position() - point
		var spring: Vector3 = (error * hold_stiffness + (player.velocity - point_velocity) * hold_damping) * share_mass
		spring = spring.limit_length(player.carry_strength)
		var apply_at: Vector3 = r
		if lift_factor <= 0.0:
			# Sobre ruedas (carretilla): solo se empuja/tira en horizontal y a ras de la
			# plataforma (si no, el asa alta la haría cabecear).
			spring.y = 0.0
			apply_at.y = 0.0
		elif lift_scale < 1.0:
			# Si no podéis con él (faltan portadores), los brazos tiran hacia los lados o
			# hacia abajo, pero no lo levantan: arrastra.
			spring.y = minf(spring.y, 0.0)
		apply_force(spring, apply_at)
		_applied_force += spring
		# Acción-reacción: si se queda atrás o se engancha, tira del jugador.
		# (Solo al jugador del host; los clientes la estiman ellos con estimate_hold_force.)
		if player.is_local:
			player.apply_carry_reaction(-spring)

		# 2) Levantar su parte del peso. Desde el aire casi no se levanta: desequilibra.
		var lift_amount: float = share_mass * gravity * lift_scale
		if not player.is_grounded():
			lift_amount *= airborne_lift
		var lift: Vector3 = Vector3.UP * minf(lift_amount, player.lift_strength)
		apply_central_force(lift)
		_applied_force += lift

		# 3) Orientación: la cara agarrada mira hacia el portador.
		torque += _orientation_torque(player, index, point) / carriers

		# 4) Si se estira demasiado (enganchado), se suelta solo.
		if error.length() > break_distance:
			_stretch_timers[index] += delta
			if _stretch_timers[index] >= break_time:
				_release_point(index, &"stretched")
		else:
			_stretch_timers[index] = 0.0

	apply_torque(torque)


func _orientation_torque(player: Player, index: int, point: Vector3) -> Vector3:
	# Hacia dónde está el portador (no hacia dónde mira): así varios portadores alrededor
	# no se pelean, cada uno "tira" de su cara.
	var to_player: Vector3 = player.global_position - point
	to_player.y = 0.0
	if to_player.length_squared() < 0.0001:
		return Vector3.ZERO
	var normal_local: Vector3 = _get_grab_normal_local(index)
	var box_inertia: float = mass * _inertia_factor
	if yaw_only_orientation:
		var current: Vector3 = global_basis * normal_local
		current.y = 0.0
		if current.length_squared() < 0.0001:
			return Vector3.ZERO
		var yaw_error: float = current.normalized().signed_angle_to(to_player.normalized(), Vector3.UP)
		return Vector3.UP * (yaw_error * rotation_stiffness - angular_velocity.y * rotation_damping) * box_inertia
	var yaw: float = atan2(to_player.x, to_player.z) - atan2(normal_local.x, normal_local.z)
	var desired := Basis(Vector3.UP, yaw)
	var error := Quaternion(desired * global_basis.orthonormalized().inverse()).normalized()
	if error.w < 0.0:
		error = -error # Camino corto.
	var angle: float = error.get_angle()
	var axis: Vector3 = error.get_axis() if angle > 0.0001 else Vector3.ZERO
	return (axis * angle * rotation_stiffness - angular_velocity * rotation_damping) * box_inertia


func _get_grab_normal_local(index: int) -> Vector3:
	var p: Vector3 = grab_points[index].position
	p.y = 0.0
	return p.normalized() if p.length_squared() > 0.0001 else Vector3.BACK


func _release_point(index: int, reason: StringName) -> void:
	var player: Player = holders.get(index)
	holders.erase(index)
	carrier_count = holders.size()
	_stretch_timers.erase(index)
	if is_instance_valid(player):
		# La excepción de colisión se quita cuando ya no se solapan (si no, saltaría).
		_pending_exceptions.append(player)
		player.notify_package_released(self, reason)
	released.emit(player, index, reason)


func _clear_pending_exceptions() -> void:
	for i in range(_pending_exceptions.size() - 1, -1, -1):
		var player: Player = _pending_exceptions[i]
		if not is_instance_valid(player):
			_pending_exceptions.remove_at(i)
			continue
		var offset: Vector3 = player.global_position - global_position
		offset.y = 0.0
		if offset.length() > _half_extent + 0.6:
			remove_collision_exception_with(player)
			player.remove_collision_exception_with(self)
			_pending_exceptions.remove_at(i)


## Lo que tira esto del jugador [param player] (lo estima cada cliente para su propio
## repartidor, a partir de la posición replicada). Solo cuenta si se estira de verdad.
func estimate_hold_force(player: Player, point_index: int) -> Vector3:
	if point_index < 0 or point_index >= grab_points.size():
		return Vector3.ZERO
	var error: Vector3 = player.get_hand_position() - get_grab_point_global(point_index)
	# Con lag, la copia del cliente va un poco por detrás: los primeros 40 cm no tiran.
	var stretch: float = maxf(error.length() - 0.4, 0.0)
	if stretch <= 0.0:
		return Vector3.ZERO
	var spring: Vector3 = error.normalized() * stretch * hold_stiffness * mass / maxf(carrier_count, 1)
	return spring.limit_length(player.carry_strength)

#endregion


## Sonidos que decide el host y se oyen en todos.
@rpc("authority", "call_local", "unreliable")
func _rpc_sfx(sound: StringName, strength: float) -> void:
	_play_sfx(sound, strength)


func _play_sfx(sound: StringName, _strength: float) -> void:
	match sound:
		&"grab":
			if grab_audio:
				grab_audio.play()
		&"throw":
			if throw_audio:
				throw_audio.play()
