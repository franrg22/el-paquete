class_name Package
extends NetRigidBody
## El paquete de Envíos Rayo S.L.: grande, frágil y con física de verdad.
##
## v2: se agarra por sus puntos de agarre (Marker3D) y se sujeta con FUERZAS, no
## reparentando el nodo: un muelle amortiguado lleva el punto agarrado hacia las manos,
## otro muelle suave mantiene la caja derecha y otra fuerza compensa su peso. Así se
## balancea, choca y se puede caer de forma natural.
##
## v3: integridad (0-100). Los golpes fuertes la bajan según el cambio brusco de velocidad;
## caer al vacío lo hace explotar directamente. A 0, explota.
##
## v4 (red): lo simula SOLO el host (ver NetRigidBody); los clientes lo ven interpolado.
## Agarrar/soltar se pide al host ([method request_grab_from], [method request_release_from]),
## que valida y avisa al jugador. Daño, explosión y reinicio los decide el host y los
## comunica a todos por RPC; la integridad se replica.

signal grabbed(player: Player, point_index: int)
## reason: "released" (soltado), "thrown" (lanzado), "stretched" (enganchado y estirado).
signal released(player: Player, point_index: int, reason: StringName)
signal integrity_changed(current: float, maximum: float)
signal damaged(amount: float)
## cause: "impacts" (a golpes) o "void" (caída al vacío).
signal package_destroyed(cause: StringName)

const EXPLOSION_SCENE: String = "res://scenes/package/package_explosion.tscn"

@export_group("Sujeción")
## Rigidez del muelle que lleva el agarre hacia las manos (por kg).
@export var hold_stiffness: float = 140.0
## Amortiguación de ese muelle (más alto = menos rebote).
@export var hold_damping: float = 16.0
## Rigidez del muelle que mantiene la caja derecha y mirando al portador.
@export var rotation_stiffness: float = 14.0
## Amortiguación del giro (más bajo = se balancea más).
@export var rotation_damping: float = 3.2
## Si el agarre se separa más que esto de las manos…
@export var break_distance: float = 0.9
## …durante este tiempo, el paquete se suelta solo.
@export var break_time: float = 0.45

@export_group("Integridad")
@export var max_integrity: float = 100.0
## Cambio brusco de velocidad (m/s) a partir del cual un golpe hace daño. Por debajo, son roces.
@export var damage_threshold: float = 3.5
## Daño por cada m/s por encima del umbral.
@export var damage_per_speed: float = 7.0
## Abolladura visual máxima (la caja se aplasta un poco según el daño).
@export_range(0.0, 0.3) var max_dent: float = 0.12

@export_group("Impactos")
## Cambio de velocidad mínimo (m/s) para que un golpe suene.
@export var impact_sound_threshold: float = 1.2
@export var heavy_impact_threshold: float = 5.0

## Replicada a los clientes (MultiplayerSynchronizer); al cambiar avisa al HUD.
var integrity: float = 100.0:
	set(value):
		if is_equal_approx(integrity, value):
			return
		integrity = value
		integrity_changed.emit(integrity, max_integrity)
var is_destroyed: bool = false
## Portadores actuales: índice de punto de agarre -> Player.
var holders: Dictionary = {}
var grab_points: Array[Marker3D] = []

var _stretch_timers: Dictionary = {}
var _pending_exceptions: Array[Player] = []
var _last_velocity: Vector3 = Vector3.ZERO
var _impact_cooldown: float = 0.0
var _highlighted_point: int = -1
var _inertia_factor: float = 0.2
var _half_extent: float = 0.6
## Fuerza que aplicamos nosotros en el último frame (para no confundirla con un golpe).
var _applied_force: Vector3 = Vector3.ZERO
var _skip_impact_frames: int = 0
var _punch: float = 0.0
var _saved_layer: int = 0
var _saved_mask: int = 0

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var prompt: Label3D = $GrabPrompt
@onready var grab_audio: AudioStreamPlayer3D = $Audio/Grab
@onready var throw_audio: AudioStreamPlayer3D = $Audio/Throw
@onready var impact_audio: AudioStreamPlayer3D = $Audio/Impact
@onready var impact_heavy_audio: AudioStreamPlayer3D = $Audio/ImpactHeavy
@onready var crunch_audio: AudioStreamPlayer3D = $Audio/Crunch
@onready var visual: Node3D = $Visual


func _ready() -> void:
	super._ready()
	add_to_group(&"packages")
	for child in $GrabPoints.get_children():
		if child is Marker3D:
			grab_points.append(child as Marker3D)
	var box := collision_shape.shape as BoxShape3D
	if box:
		# Momento de inercia aproximado de una caja girando en vertical, por kg.
		_inertia_factor = (box.size.x * box.size.x + box.size.z * box.size.z) / 12.0
		_half_extent = maxf(box.size.x, box.size.z) * 0.5
	contact_monitor = true
	max_contacts_reported = 4
	_saved_layer = collision_layer
	_saved_mask = collision_mask
	integrity = max_integrity
	set_highlight(-1)
	GameManager.register_package(self)


func _physics_process(delta: float) -> void:
	if is_destroyed:
		return
	_net_update(delta)
	_update_visual(delta)
	if _highlighted_point >= 0:
		prompt.global_position = get_grab_point_global(_highlighted_point) + Vector3.UP * 0.55
	if not multiplayer.is_server():
		return
	_impact_cooldown -= delta
	_detect_impact(delta)
	_clear_pending_exceptions()
	_applied_force = Vector3.ZERO
	if not holders.is_empty():
		_apply_hold_forces(delta)
	_last_velocity = linear_velocity


#region API de agarre (el host valida)

## Índice del punto libre más cercano a [param from] dentro de [param max_distance], o -1.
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
	if not multiplayer.is_server() or is_destroyed or player.is_dead:
		return false
	if max_distance < 0.0:
		max_distance = player.grab_range
	if index < 0 or index >= grab_points.size() or holders.has(index) or is_held_by(player):
		return false
	var hand: Vector3 = player.get_hand_position()
	if hand.distance_to(get_grab_point_global(index)) > max_distance + 0.5:
		return false
	holders[index] = player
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


## (Host) Suelta el paquete. Con [param throw_velocity] distinto de cero, además lo lanza.
func request_release(player: Player, throw_velocity: Vector3 = Vector3.ZERO) -> void:
	if not multiplayer.is_server():
		return
	for index: int in holders.keys():
		if holders[index] == player:
			var reason: StringName = &"released"
			if throw_velocity != Vector3.ZERO:
				reason = &"thrown"
				apply_central_impulse(throw_velocity * mass)
				_skip_impact_frames = 2 # El lanzamiento no es un golpe.
				_rpc_sfx.rpc(&"throw", 0.0)
			_release_point(index, reason)
			return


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

#endregion


#region Fuerzas de sujeción

func _apply_hold_forces(delta: float) -> void:
	sleeping = false
	var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity")) * gravity_scale
	var carriers: int = holders.size()
	var share_mass: float = mass / carriers
	var torque := Vector3.ZERO

	for index: int in holders.keys():
		var player: Player = holders[index]
		if not is_instance_valid(player):
			_release_point(index, &"released")
			continue

		# 1) Muelle: el punto de agarre persigue las manos.
		var point: Vector3 = get_grab_point_global(index)
		var r: Vector3 = point - global_position
		var point_velocity: Vector3 = linear_velocity + angular_velocity.cross(r)
		var error: Vector3 = player.get_hand_position() - point
		var spring: Vector3 = (error * hold_stiffness + (player.velocity - point_velocity) * hold_damping) * share_mass
		spring = spring.limit_length(player.carry_strength)
		apply_force(spring, r)
		_applied_force += spring
		# Acción-reacción: si el paquete se queda atrás o se engancha, tira del jugador.
		# (Solo al jugador del host; los clientes la estiman ellos mismos con estimate_hold_force.)
		if player.is_local:
			player.apply_carry_reaction(-spring)

		# 2) Compensar el peso (hasta lo que el jugador pueda levantar).
		var lift: Vector3 = Vector3.UP * minf(share_mass * gravity, player.lift_strength)
		apply_central_force(lift)
		_applied_force += lift

		# 3) Orientación: caja derecha y con la cara agarrada mirando al portador.
		torque += _orientation_torque(player, index) / carriers

		# 4) Si se estira demasiado (enganchado), se suelta solo.
		if error.length() > break_distance:
			_stretch_timers[index] += delta
			if _stretch_timers[index] >= break_time:
				_release_point(index, &"stretched")
		else:
			_stretch_timers[index] = 0.0

	apply_torque(torque)


func _orientation_torque(player: Player, index: int) -> Vector3:
	var to_player: Vector3 = -player.get_facing_direction()
	to_player.y = 0.0
	if to_player.length_squared() < 0.0001:
		return Vector3.ZERO
	var normal_local: Vector3 = _get_grab_normal_local(index)
	var yaw: float = atan2(to_player.x, to_player.z) - atan2(normal_local.x, normal_local.z)
	var desired := Basis(Vector3.UP, yaw)
	var error := Quaternion(desired * global_basis.orthonormalized().inverse()).normalized()
	if error.w < 0.0:
		error = -error # Camino corto.
	var angle: float = error.get_angle()
	var axis: Vector3 = error.get_axis() if angle > 0.0001 else Vector3.ZERO
	var box_inertia: float = mass * _inertia_factor
	return (axis * angle * rotation_stiffness - angular_velocity * rotation_damping) * box_inertia


func _get_grab_normal_local(index: int) -> Vector3:
	var p: Vector3 = grab_points[index].position
	p.y = 0.0
	return p.normalized() if p.length_squared() > 0.0001 else Vector3.BACK


func _release_point(index: int, reason: StringName) -> void:
	var player: Player = holders.get(index)
	holders.erase(index)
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

#endregion


#region Golpes, daño y explosión

## Detecta golpes comparando el cambio de velocidad real con el que esperábamos
## (gravedad + nuestras fuerzas). Lo que sobra es lo que ha hecho un choque.
func _detect_impact(delta: float) -> void:
	if _skip_impact_frames > 0:
		_skip_impact_frames -= 1
		return
	if get_contact_count() == 0:
		return
	var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity")) * gravity_scale
	var expected: Vector3 = (Vector3.DOWN * gravity + _applied_force / mass) * delta
	var impact: float = ((linear_velocity - _last_velocity) - expected).length()
	if impact < impact_sound_threshold or _impact_cooldown > 0.0:
		return
	_impact_cooldown = 0.1
	_rpc_sfx.rpc(&"impact", impact)
	if impact > damage_threshold:
		apply_damage((impact - damage_threshold) * damage_per_speed)


func _play_impact_sound(impact: float) -> void:
	if impact >= heavy_impact_threshold:
		impact_heavy_audio.play()
	else:
		impact_audio.volume_db = linear_to_db(clampf(impact / heavy_impact_threshold, 0.25, 1.0))
		impact_audio.play()


## Resta integridad. Solo el host; la integridad se replica y el efecto se avisa por RPC.
func apply_damage(amount: float) -> void:
	if is_destroyed or amount <= 0.0 or not multiplayer.is_server():
		return
	integrity = maxf(integrity - amount, 0.0)
	_rpc_damage_fx.rpc(amount, integrity)
	if integrity <= 0.0:
		destroy.call_deferred(&"impacts")


@rpc("authority", "call_local", "reliable")
func _rpc_damage_fx(amount: float, new_integrity: float) -> void:
	integrity = new_integrity
	_punch = clampf(amount / 25.0, 0.15, 0.6)
	crunch_audio.play()
	damaged.emit(amount)


## Caer al vacío = explosión directa.
func fall_into_void() -> void:
	if not is_destroyed and multiplayer.is_server():
		integrity = 0.0
		destroy(&"void")


## (Host) Explota. No se borra: se esconde, y [method server_reset] lo devuelve a la vida.
func destroy(cause: StringName) -> void:
	if is_destroyed or not multiplayer.is_server():
		return
	for index: int in holders.keys():
		_release_point(index, &"destroyed")
	_rpc_destroy.rpc(cause, global_position)


@rpc("authority", "call_local", "reliable")
func _rpc_destroy(cause: StringName, at: Vector3) -> void:
	if is_destroyed:
		return
	is_destroyed = true
	integrity = 0.0
	visible = false
	set_highlight(-1)
	_saved_layer = collision_layer
	collision_layer = 0
	collision_mask = 0
	freeze = true
	var explosion: Node3D = (load(EXPLOSION_SCENE) as PackedScene).instantiate()
	get_parent().add_child(explosion)
	explosion.global_position = at
	package_destroyed.emit(cause)


## (Host) Paquete nuevo en su sitio de salida, al 100 %.
func server_reset() -> void:
	if not multiplayer.is_server():
		return
	for index: int in holders.keys():
		_release_point(index, &"released")
	_rpc_reset.rpc()
	reset_state()


@rpc("authority", "call_local", "reliable")
func _rpc_reset() -> void:
	is_destroyed = false
	integrity = max_integrity
	_punch = 0.0
	visible = true
	if _saved_layer != 0:
		collision_layer = _saved_layer
	collision_mask = _saved_mask
	freeze = not multiplayer.is_server()
	_skip_impact_frames = 5
	_last_velocity = Vector3.ZERO


## Sonidos que decide el host y se oyen en todos.
@rpc("authority", "call_local", "unreliable")
func _rpc_sfx(sound: StringName, strength: float) -> void:
	match sound:
		&"grab":
			grab_audio.play()
		&"throw":
			throw_audio.play()
		&"impact":
			_play_impact_sound(strength)


## Lo que tira el paquete del jugador [param player] (lo estima cada cliente para su propio
## repartidor, a partir de la posición replicada). Solo cuenta si se estira de verdad.
func estimate_hold_force(player: Player, point_index: int) -> Vector3:
	if point_index < 0 or point_index >= grab_points.size():
		return Vector3.ZERO
	var error: Vector3 = player.get_hand_position() - get_grab_point_global(point_index)
	# Con lag, la copia del cliente va un poco por detrás: los primeros 40 cm no tiran.
	var stretch: float = maxf(error.length() - 0.4, 0.0)
	if stretch <= 0.0:
		return Vector3.ZERO
	var spring: Vector3 = error.normalized() * stretch * hold_stiffness * mass
	return spring.limit_length(player.carry_strength)


## Abolladura según el daño + "golpe" elástico al recibir un impacto.
func _update_visual(delta: float) -> void:
	_punch = move_toward(_punch, 0.0, delta * 2.5)
	var damage_ratio: float = 1.0 - integrity / max_integrity
	var squash: float = damage_ratio * max_dent + sin(_punch * 40.0) * _punch * 0.15
	visual.scale = Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5)
	visual.position.y = -squash * 0.5 # La base sigue apoyada.

#endregion
