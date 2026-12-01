class_name Package
extends RigidBody3D
## El paquete de Envíos Rayo S.L.: grande, frágil y con física de verdad.
##
## v2: se agarra por sus puntos de agarre (Marker3D) y se sujeta con FUERZAS, no
## reparentando el nodo: un muelle amortiguado lleva el punto agarrado hacia las manos,
## otro muelle suave mantiene la caja derecha y otra fuerza compensa su peso. Así se
## balancea, choca y se puede caer de forma natural.
##
## Pensado para red (v4): agarrar/soltar entra por [method request_grab] y
## [method request_release], que validan. En red, solo el host los ejecutará.

signal grabbed(player: Player, point_index: int)
## reason: "released" (soltado), "thrown" (lanzado), "stretched" (enganchado y estirado).
signal released(player: Player, point_index: int, reason: StringName)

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

@export_group("Impactos")
## Cambio de velocidad mínimo (m/s) para que un golpe suene.
@export var impact_sound_threshold: float = 1.2
@export var heavy_impact_threshold: float = 5.0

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

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var prompt: Label3D = $GrabPrompt
@onready var grab_audio: AudioStreamPlayer3D = $Audio/Grab
@onready var throw_audio: AudioStreamPlayer3D = $Audio/Throw
@onready var impact_audio: AudioStreamPlayer3D = $Audio/Impact
@onready var impact_heavy_audio: AudioStreamPlayer3D = $Audio/ImpactHeavy


func _ready() -> void:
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
	body_entered.connect(_on_body_entered)
	set_highlight(-1)


func _physics_process(delta: float) -> void:
	_impact_cooldown -= delta
	_clear_pending_exceptions()
	if _highlighted_point >= 0:
		prompt.global_position = get_grab_point_global(_highlighted_point) + Vector3.UP * 0.55
	if not holders.is_empty():
		_apply_hold_forces(delta)
	_last_velocity = linear_velocity


#region API de agarre (en red: solo el host)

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


func request_grab(player: Player, index: int, max_distance: float) -> bool:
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
	set_highlight(-1)
	grab_audio.play()
	grabbed.emit(player, index)
	return true


## Suelta el paquete. Con [param throw_velocity] distinto de cero, además lo lanza.
func request_release(player: Player, throw_velocity: Vector3 = Vector3.ZERO) -> void:
	for index: int in holders.keys():
		if holders[index] == player:
			var reason: StringName = &"released"
			if throw_velocity != Vector3.ZERO:
				reason = &"thrown"
				apply_central_impulse(throw_velocity * mass)
				throw_audio.play()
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
		# Acción-reacción: si el paquete se queda atrás o se engancha, tira del jugador.
		player.apply_carry_reaction(-spring)

		# 2) Compensar el peso (hasta lo que el jugador pueda levantar).
		apply_central_force(Vector3.UP * minf(share_mass * gravity, player.lift_strength))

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
	var inertia: float = mass * _inertia_factor
	return (axis * angle * rotation_stiffness - angular_velocity * rotation_damping) * inertia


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


#region Golpes

func _on_body_entered(_body: Node) -> void:
	if _impact_cooldown > 0.0:
		return
	var impact: float = (_last_velocity - linear_velocity).length()
	if impact < impact_sound_threshold:
		return
	_impact_cooldown = 0.08
	if impact >= heavy_impact_threshold:
		impact_heavy_audio.play()
	else:
		impact_audio.volume_db = linear_to_db(clampf(impact / heavy_impact_threshold, 0.25, 1.0))
		impact_audio.play()

#endregion
