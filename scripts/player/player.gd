class_name Player
extends CharacterBody3D
## Repartidor de Envíos Rayo S.L.
##
## v1: andar, correr con stamina, saltar (con coyote time, buffer y salto variable),
## subir escalones, empujar objetos físicos y "animación" placeholder (giro, inclinación,
## squash & stretch).
## v2: agarrar el paquete por un punto de agarre, llevarlo (sujeción por fuerzas, la hace
## el propio Package), soltarlo y lanzarlo suave.
## v3: muere al caer al vacío (DeathZone) y lo empujan las explosiones.
##
## v4 (red): cada jugador es la autoridad de su repartidor (nombre del nodo = id del peer).
## Solo la autoridad lee el input y simula el movimiento; su estado (net_*) se replica con un
## MultiplayerSynchronizer y los demás lo ven interpolado. Agarrar/soltar se pide al host
## (dueño del paquete), que valida y responde con RPC. Sonidos y efectos viajan por RPC.
## v5: lleva cualquier Carryable (paquete o carretilla); entre varios, cada uno su asa.
## Gritos: mantén "shout" (Q / Y), elige con la dirección y suelta → bocadillo para todos.

signal stamina_changed(current: float, maximum: float)
signal exhausted_changed(is_exhausted: bool)
signal jumped
signal landed(fall_speed: float)
signal package_grabbed(carryable: Carryable)
signal package_released(carryable: Carryable, reason: StringName)
signal shouted(text: String)
signal died(player: Player, cause: StringName)


## Entrada de un frame. En multijugador, esto es lo que viajará por la red.
class PlayerInput:
	var move: Vector2 = Vector2.ZERO
	var jump_pressed: bool = false
	var jump_held: bool = false
	var sprint_held: bool = false
	var grab_pressed: bool = false
	var interact_pressed: bool = false
	var shout_held: bool = false


@export_group("Movimiento")
@export var walk_speed: float = 4.5
@export var sprint_speed: float = 7.5
## Aceleración en suelo (m/s²). Más alto = más directo, más bajo = más "patinoso".
@export var ground_acceleration: float = 22.0
@export var ground_deceleration: float = 32.0
## Multiplica la aceleración al cambiar de sentido bruscamente (giros más ágiles).
@export var turnaround_boost: float = 1.8
@export var air_acceleration: float = 9.0
@export var air_deceleration: float = 1.5
## Velocidad a la que el muñeco gira hacia donde se mueve.
@export var turn_speed: float = 12.0

@export_group("Salto")
@export var jump_height: float = 1.25
@export var jump_time_to_peak: float = 0.36
@export var jump_time_to_descent: float = 0.3
## Al soltar el botón subiendo, la velocidad vertical se multiplica por esto (salto corto).
@export_range(0.0, 1.0) var jump_cut: float = 0.45
## Margen para saltar justo después de salir de un borde.
@export var coyote_time: float = 0.12
## Margen para pulsar salto un poco antes de tocar el suelo.
@export var jump_buffer_time: float = 0.12
@export var max_fall_speed: float = 35.0

@export_group("Stamina")
@export var max_stamina: float = 100.0
## Stamina por segundo corriendo.
@export var sprint_stamina_cost: float = 22.0
## Stamina recuperada por segundo.
@export var stamina_regen_rate: float = 30.0
## Segundos sin correr antes de empezar a recuperar.
@export var stamina_regen_delay: float = 0.75
## Si llegas a 0 quedas agotado hasta recuperar esta cantidad.
@export var exhausted_recover_threshold: float = 35.0
@export_range(0.1, 1.0) var exhausted_speed_multiplier: float = 0.8

@export_group("Escalones")
## Altura máxima que se sube andando sin saltar.
@export var max_step_height: float = 0.42
## Cuánto se adelanta la comprobación de escalón (la base de la cápsula es redonda:
## si es muy corto, el canto del escalón parece una pared).
@export var step_probe_distance: float = 0.2

@export_group("Empujar objetos")
## Fuerza (N por m/s de velocidad) que se aplica a los RigidBody3D al chocar con ellos.
@export var push_force: float = 60.0

@export_group("Cargar")
## Distancia máxima (desde las manos) a un punto de agarre para poder cogerlo.
@export var grab_range: float = 1.4
## Altura de las manos al cargar.
@export var carry_height: float = 1.05
## Cuánto por delante del cuerpo van las manos.
@export var carry_distance: float = 0.45
@export_range(0.1, 1.0) var carry_speed_multiplier: float = 0.7
@export_range(0.1, 1.0) var carry_jump_multiplier: float = 0.7
## Giro del muñeco cargando (más lento = el paquete pesa).
@export var carry_turn_speed: float = 6.0
## Cargando no se frena en seco (lo que llevas tiene inercia): multiplica la frenada.
@export_range(0.1, 1.0) var carry_deceleration_multiplier: float = 0.4
## Fuerza máxima con la que sujeta (N). Si el paquete tira más, se va estirando hasta soltarse.
@export var carry_strength: float = 1400.0
## Peso máximo que levanta (N). Si el paquete pesa más, arrastra por el suelo.
@export var lift_strength: float = 550.0
## Masa del repartidor a efectos del tirón del paquete (kg).
@export var body_mass: float = 75.0
@export var throw_speed: float = 4.0
@export var throw_up_speed: float = 2.5

@export_group("Animación placeholder")
@export var lean_amount: float = 0.12
@export var squash_stiffness: float = 260.0
@export var squash_damping: float = 14.0
@export var stride_walk: float = 1.45
@export var stride_sprint: float = 2.1
@export var hard_landing_speed: float = 9.0
## Balanceo de brazos y piernas al correr (radianes).
@export var arm_swing: float = 0.6
@export var leg_swing: float = 0.65

@export_group("Cámara")
## Si es true, este jugador usa su cámara y lee el input (en red: solo el local).
@export var is_local: bool = true

@export_group("Red")
## Colores del uniforme por jugador (azul, verde, rojo, morado: hoja de modelos).
const UNIFORM_COLORS: Array[Color] = [Color("3F5E8C"), Color("3F8C5E"), Color("A8433C"), Color("6E4E9C")]
@export var player_name: String = "Repartidor"
@export var color_index: int = 0:
	set(value):
		color_index = value
		if is_node_ready():
			_apply_uniform_color()
## Suavizado de los repartidores de los demás (más alto = más pegado, más tirones con lag).
@export var remote_smoothing: float = 16.0

## Estado replicado (lo escribe la autoridad, lo leen los demás).
var net_position: Vector3 = Vector3.ZERO
var net_yaw: float = 0.0
var net_velocity: Vector3 = Vector3.ZERO
var net_on_floor: bool = true
## Gritos (v5): mantener "shout" y elegir con la dirección.
const SHOUTS: Dictionary = {
	&"up": "¡SALTA!", &"left": "¡IZQUIERDA!", &"right": "¡DERECHA!", &"down": "¡ESPERA!", &"none": "¡AQUÍ!",
}
## Punto de agarre que sujeta (-1 = nada) y de qué (ruta al Carryable). Replicados: sirven
## para los brazos y la velocidad de los demás.
var carry_point: int = -1:
	set(value):
		carry_point = value
		_resolve_held()
var carry_target: NodePath = NodePath():
	set(value):
		carry_target = value
		_resolve_held()
## (Local) Eligiendo grito: mientras, no se anda. shout_choice = clave de SHOUTS.
var shout_selecting: bool = false
var shout_choice: StringName = &"none"

var stamina: float = 100.0
var is_exhausted: bool = false
var is_sprinting: bool = false

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _regen_delay_timer: float = 0.0
var _is_jumping: bool = false
var _was_on_floor: bool = true
var _air_speed_cap: float = 0.0
var _step_distance: float = 0.0
var _squash: float = 0.0
var _squash_velocity: float = 0.0
var _lean: float = 0.0
var _step_visual_offset: float = 0.0
var _stamina_bar_opacity: float = 0.0
## Velocidad horizontal que el jugador intenta llevar (aunque una caja lo frene).
var _desired_velocity: Vector3 = Vector3.ZERO

## Replicado: al cambiar, esconde/muestra el muñeco y avisa (died) en todos los peers.
var is_dead: bool = false:
	set(value):
		if is_dead == value:
			return
		is_dead = value
		if is_node_ready():
			_on_dead_changed()
var _walk_phase: float = 0.0
## Dirección hombro → mano de cada brazo en reposo (pose en A del modelo).
var _arm_rest_dir: Dictionary = {}
var _screamed: bool = false

## Lo que lleva ahora mismo (paquete, carretilla… o null).
var held_package: Carryable = null
var _carry_reaction: Vector3 = Vector3.ZERO
var _highlighted_package: Carryable = null
## Lo que acabamos de soltar: aún no chocamos con ello hasta separarnos.
var _pending_exception: Carryable = null
var _bubble_tween: Tween
var _death_cause: StringName = &"void"
## Tras reaparecer, un momento sin poder morir (la zona de muerte aún "ve" la posición vieja).
var _respawn_grace: float = 0.0

@onready var model: Node3D = $Model
@onready var visual: Node3D = $Model/Visual
@onready var camera_rig: CameraRig = $CameraRig
@onready var stamina_bar: GeometryInstance3D = $StaminaBar
@onready var footstep_audio: AudioStreamPlayer3D = $Audio/Footstep
@onready var jump_audio: AudioStreamPlayer3D = $Audio/Jump
@onready var land_audio: AudioStreamPlayer3D = $Audio/Land
@onready var land_heavy_audio: AudioStreamPlayer3D = $Audio/LandHeavy
@onready var arm_left: Node3D = $Model/Visual/Repartidor/BrazoIzq
@onready var arm_right: Node3D = $Model/Visual/Repartidor/BrazoDer
@onready var leg_left: Node3D = $Model/Visual/Repartidor/PiernaIzq
@onready var leg_right: Node3D = $Model/Visual/Repartidor/PiernaDer
@onready var scream_audio: AudioStreamPlayer3D = $Audio/Scream
@onready var name_label: Label3D = $NameLabel
@onready var shout_bubble: Label3D = $ShoutBubble
@onready var shout_audio: AudioStreamPlayer3D = $Audio/Shout


func _enter_tree() -> void:
	# El nombre del nodo es el id del peer que lo controla ("1" = host o en solitario).
	var peer_id: int = str(name).to_int() if str(name).is_valid_int() else 1
	set_multiplayer_authority(peer_id)


func _ready() -> void:
	is_local = is_multiplayer_authority()
	stamina = max_stamina
	floor_snap_length = max_step_height + 0.05
	camera_rig.set_active(is_local)
	camera_rig.set_process(is_local)
	if is_local:
		net_position = global_position
	elif net_position != Vector3.ZERO:
		global_position = net_position
	_apply_uniform_color()
	name_label.text = player_name
	name_label.modulate = UNIFORM_COLORS[color_index % UNIFORM_COLORS.size()].lightened(0.45)
	name_label.visible = not is_local
	_update_stamina_bar(0.0)
	var a: float = deg_to_rad(25.0)
	_arm_rest_dir[arm_left] = Vector3(sin(a), -cos(a), 0.0)
	_arm_rest_dir[arm_right] = Vector3(-sin(a), -cos(a), 0.0)
	GameManager.register_player(self)


func _exit_tree() -> void:
	GameManager.unregister_player(self)


func _physics_process(delta: float) -> void:
	if not is_local:
		_remote_process(delta)
		return
	if is_dead:
		return
	_respawn_grace = maxf(_respawn_grace - delta, 0.0)
	var input: PlayerInput = _gather_input()

	_handle_shout(input)
	_update_timers(delta, input)
	_handle_carry_input(input)
	_apply_gravity(delta, input)
	_handle_jump(input)
	_update_stamina(delta, input)
	_apply_horizontal_movement(delta, input)
	_try_step_up(delta)

	var velocity_before_move: Vector3 = velocity
	move_and_slide()

	_push_rigid_bodies(delta)
	_check_landing(velocity_before_move)
	_update_visuals(delta, input)
	_update_footsteps(delta)
	_update_stamina_bar(delta)
	_update_limbs(delta)
	_update_grab_highlight()
	_update_pending_exception()
	_check_falling()

	net_position = global_position
	net_yaw = model.rotation.y
	net_velocity = velocity
	net_on_floor = is_on_floor()


## Repartidor de otro jugador: sigue el estado replicado y anima con él.
func _remote_process(delta: float) -> void:
	var t: float = 1.0 - exp(-remote_smoothing * delta)
	if global_position.distance_squared_to(net_position) > 16.0:
		t = 1.0 # Teletransporte (reaparición): sin interpolar.
	global_position = global_position.lerp(net_position, t)
	model.rotation.y = lerp_angle(model.rotation.y, net_yaw, t)
	velocity = net_velocity
	if is_dead:
		return
	_update_visuals(delta, null)
	_update_footsteps(delta)
	_update_stamina_bar(delta)
	_update_limbs(delta)


## En el suelo: el propio lo sabe por la física; los demás, por lo que llega por red.
func _grounded() -> bool:
	return is_on_floor() if is_local else net_on_floor


## Público: lo usa lo que cargamos (desde el aire no se levanta igual).
func is_grounded() -> bool:
	return _grounded()


func _resolve_held() -> void:
	if carry_point < 0 or carry_target.is_empty() or not is_inside_tree():
		held_package = null
		return
	held_package = get_node_or_null(carry_target) as Carryable


#region Entrada

func _gather_input() -> PlayerInput:
	var input := PlayerInput.new()
	if not is_local:
		return input
	input.move = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	input.jump_pressed = Input.is_action_just_pressed(&"jump")
	input.jump_held = Input.is_action_pressed(&"jump")
	input.sprint_held = Input.is_action_pressed(&"sprint")
	# El clic que recaptura el ratón no cuenta como "agarrar".
	input.grab_pressed = Input.is_action_just_pressed(&"grab") and not camera_rig.just_captured_mouse()
	input.interact_pressed = Input.is_action_just_pressed(&"interact")
	input.shout_held = Input.is_action_pressed(&"shout")
	return input

#endregion


#region Salto y gravedad

func _update_timers(delta: float, input: PlayerInput) -> void:
	if is_on_floor():
		_coyote_timer = coyote_time
	else:
		_coyote_timer -= delta

	if input.jump_pressed:
		_jump_buffer_timer = jump_buffer_time
	else:
		_jump_buffer_timer -= delta


func _apply_gravity(delta: float, input: PlayerInput) -> void:
	if is_on_floor():
		return
	# Salto variable: soltar el botón mientras subes corta el salto.
	if _is_jumping and not input.jump_held and velocity.y > 0.0:
		velocity.y *= jump_cut
		_is_jumping = false
	var gravity: float = _get_jump_gravity() if velocity.y > 0.0 else _get_fall_gravity()
	velocity.y = maxf(velocity.y - gravity * delta, -max_fall_speed)


func _handle_jump(_input: PlayerInput) -> void:
	if _jump_buffer_timer > 0.0 and _coyote_timer > 0.0:
		velocity.y = _get_jump_velocity()
		_jump_buffer_timer = 0.0
		_coyote_timer = 0.0
		_is_jumping = true
		_play_fx(&"jump", 0.0)
		jumped.emit()


func _get_jump_velocity() -> float:
	var velocity_up: float = 2.0 * jump_height / jump_time_to_peak
	if held_package:
		# La altura escala con v², así que la velocidad va con la raíz.
		velocity_up *= sqrt(carry_jump_multiplier)
	return velocity_up


func _get_jump_gravity() -> float:
	return 2.0 * jump_height / (jump_time_to_peak * jump_time_to_peak)


func _get_fall_gravity() -> float:
	return 2.0 * jump_height / (jump_time_to_descent * jump_time_to_descent)

#endregion


#region Stamina

func _update_stamina(delta: float, input: PlayerInput) -> void:
	var previous: float = stamina
	var moving: bool = input.move.length() > 0.2
	var wants_sprint: bool = input.sprint_held and moving and not is_exhausted

	if is_on_floor():
		is_sprinting = wants_sprint and stamina > 0.0
	elif not wants_sprint:
		# En el aire se conserva el sprint del despegue, salvo que lo sueltes.
		is_sprinting = false

	if is_sprinting and is_on_floor():
		stamina = maxf(stamina - sprint_stamina_cost * delta, 0.0)
		_regen_delay_timer = stamina_regen_delay
		if stamina <= 0.0:
			is_sprinting = false
			_set_exhausted(true)
	elif not is_sprinting:
		if _regen_delay_timer > 0.0:
			_regen_delay_timer -= delta
		else:
			stamina = minf(stamina + stamina_regen_rate * delta, max_stamina)
		if is_exhausted and stamina >= exhausted_recover_threshold:
			_set_exhausted(false)

	if not is_equal_approx(previous, stamina):
		stamina_changed.emit(stamina, max_stamina)


func _set_exhausted(value: bool) -> void:
	if is_exhausted == value:
		return
	is_exhausted = value
	exhausted_changed.emit(is_exhausted)

#endregion


#region Movimiento horizontal

func _get_max_speed() -> float:
	var speed: float = sprint_speed if is_sprinting else walk_speed
	if is_exhausted:
		speed *= exhausted_speed_multiplier
	if held_package:
		speed *= carry_speed_multiplier * held_package.get_speed_factor()
	if not is_on_floor():
		# Conserva la inercia del despegue (saltar corriendo llega más lejos).
		speed = maxf(speed, _air_speed_cap)
	return speed


func _apply_horizontal_movement(delta: float, input: PlayerInput) -> void:
	var direction := Vector3(input.move.x, 0.0, input.move.y).rotated(Vector3.UP, camera_rig.yaw)
	var target: Vector3 = direction * _get_max_speed()
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var has_input: bool = direction.length_squared() > 0.0001

	var accel: float
	if is_on_floor():
		accel = ground_acceleration if has_input else ground_deceleration
		if held_package and not has_input:
			accel *= carry_deceleration_multiplier
		if has_input and horizontal.dot(direction) < 0.0:
			accel *= turnaround_boost
	else:
		accel = air_acceleration if has_input else air_deceleration

	_desired_velocity = target
	horizontal = horizontal.move_toward(target, accel * delta)
	# En un cliente, el tirón del paquete lo estimamos nosotros (el host no nos lo puede aplicar).
	if held_package and not multiplayer.is_server() and is_instance_valid(held_package):
		_carry_reaction -= held_package.estimate_hold_force(self, carry_point)
	# Tirón del paquete (acción-reacción de la sujeción).
	horizontal += _carry_reaction / body_mass * delta
	_carry_reaction = Vector3.ZERO
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if has_input:
		var target_yaw: float = atan2(-direction.x, -direction.z)
		var turn: float = carry_turn_speed if held_package else turn_speed
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, 1.0 - exp(-turn * delta))


## Sube escalones bajos sin saltar: si algo bloquea el paso y encima hay suelo a una
## altura <= max_step_height, eleva al jugador hasta ese suelo.
func _try_step_up(delta: float) -> void:
	if not is_on_floor() or max_step_height <= 0.0:
		return
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length_squared() < 0.000001:
		return

	var from: Transform3D = global_transform
	var hit := KinematicCollision3D.new()
	if not test_move(from, motion, hit):
		return
	# Las rampas caminables las resuelve move_and_slide.
	if hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
		return

	var lift := Vector3.UP * max_step_height
	if test_move(from, lift):
		return # Hay techo encima.
	var raised: Transform3D = from.translated(lift)
	var forward: Vector3 = motion.normalized() * maxf(motion.length(), step_probe_distance)
	if test_move(raised, forward):
		return # Es una pared, no un escalón.

	var down_hit := KinematicCollision3D.new()
	if not test_move(raised.translated(forward), -lift, down_hit):
		return
	if down_hit.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		return
	var rise: float = max_step_height + down_hit.get_travel().y
	if rise <= 0.01:
		return
	global_position.y += rise
	_step_visual_offset -= rise

#endregion


#region Física con el entorno

func _push_rigid_bodies(delta: float) -> void:
	for i in get_slide_collision_count():
		var collision: KinematicCollision3D = get_slide_collision(i)
		var body := collision.get_collider() as RigidBody3D
		if body == null:
			continue
		# Los cuerpos de red los simula el host: desde un cliente se le pide el empujón.
		var net_body := body as NetRigidBody
		if body.freeze and (net_body == null or multiplayer.is_server()):
			continue
		var push_dir: Vector3 = -collision.get_normal()
		push_dir.y = 0.0
		if push_dir.length_squared() < 0.01:
			continue # Estamos encima, no empujando.
		push_dir = push_dir.normalized()
		# Se usa la velocidad deseada: al chocar, move_and_slide frena al jugador en seco.
		var speed_into: float = _desired_velocity.dot(push_dir)
		var body_speed: float = body.linear_velocity.dot(push_dir)
		if speed_into <= 0.0 or body_speed >= speed_into:
			continue
		# Nunca empuja más rápido de lo que va el jugador.
		var impulse: float = minf(push_force * speed_into * delta, body.mass * (speed_into - body_speed))
		# Empuja a la altura del centro de la caja (si no, vuelca en vez de deslizar);
		# conserva el desplazamiento lateral para que gire un poco si la empujas de lado.
		var offset: Vector3 = collision.get_position() - body.global_position
		offset.y = 0.0
		if net_body:
			net_body.request_push(push_dir * impulse, offset, speed_into)
		else:
			body.apply_impulse(push_dir * impulse, offset)
		# El jugador acompaña a la caja en vez de frenar en seco (si no, empuja a tirones).
		var body_new_speed: float = minf(body_speed + impulse / body.mass, speed_into)
		var own_speed: float = velocity.dot(push_dir)
		if own_speed < body_new_speed:
			velocity += push_dir * (body_new_speed - own_speed)


func _check_landing(velocity_before_move: Vector3) -> void:
	var on_floor: bool = is_on_floor()
	if on_floor and not _was_on_floor:
		var fall_speed: float = -velocity_before_move.y
		if fall_speed > 1.5:
			_play_fx(&"land", fall_speed)
			_step_distance = 0.0
		_is_jumping = false
		landed.emit(fall_speed)
	elif not on_floor and _was_on_floor:
		_air_speed_cap = Vector3(velocity.x, 0.0, velocity.z).length()
	_was_on_floor = on_floor

#endregion


#region Cargar el paquete

func _handle_carry_input(input: PlayerInput) -> void:
	if held_package and (not is_instance_valid(held_package) or not held_package.can_be_grabbed()):
		carry_point = -1
	if held_package:
		if input.interact_pressed:
			throw_package()
		elif input.grab_pressed:
			release_package()
	elif input.grab_pressed:
		try_grab()


## Pide coger el punto de agarre libre más cercano. Lo concede el host (en solitario o
## siendo host, al instante). Devuelve true si había algo a mano y se ha concedido/pedido.
func try_grab() -> bool:
	var target: Array = _find_grab_target()
	if target.is_empty():
		return false
	(target[0] as Carryable).request_grab_from(self, target[1])
	return held_package != null or not multiplayer.is_server()


func release_package() -> void:
	if held_package and is_instance_valid(held_package):
		held_package.request_release_from(self)


func throw_package() -> void:
	if held_package and is_instance_valid(held_package):
		var throw_velocity: Vector3 = get_facing_direction() * throw_speed + Vector3.UP * throw_up_speed
		held_package.request_release_from(self, throw_velocity)


## (Host) Se ha concedido el agarre de [param carryable]: se lo dice al dueño del repartidor.
func confirm_grab(carryable: Carryable, index: int) -> void:
	var path: NodePath = get_path_to(carryable)
	if is_local:
		_on_grab_confirmed(path, index)
	elif _owner_connected():
		_rpc_grab_confirmed.rpc_id(get_multiplayer_authority(), path, index)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_grab_confirmed(path: NodePath, index: int) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		_on_grab_confirmed(path, index)


## ¿Sigue conectado el dueño de este repartidor? (para no mandar RPCs al vacío)
func _owner_connected() -> bool:
	return multiplayer.get_peers().has(get_multiplayer_authority())


func _on_grab_confirmed(path: NodePath, index: int) -> void:
	carry_target = path
	carry_point = index
	if held_package:
		_pending_exception = null
		add_collision_exception_with(held_package)
		_squash_velocity -= 1.5
		package_grabbed.emit(held_package)


## (Host) Se ha soltado (a mano, lanzado, estirado o destruido): avisa al dueño.
func notify_package_released(_carryable: Carryable, reason: StringName) -> void:
	if is_local:
		_on_released(reason)
	elif _owner_connected():
		_rpc_released.rpc_id(get_multiplayer_authority(), reason)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_released(reason: StringName) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		_on_released(reason)


func _on_released(reason: StringName) -> void:
	var package: Carryable = held_package
	carry_point = -1
	if package:
		# No chocamos con él hasta separarnos (si no, saldríamos disparados).
		_pending_exception = package
		package_released.emit(package, reason)


func _update_pending_exception() -> void:
	if _pending_exception == null:
		return
	if not is_instance_valid(_pending_exception):
		_pending_exception = null
		return
	var offset: Vector3 = global_position - _pending_exception.global_position
	offset.y = 0.0
	if offset.length() > 1.25:
		remove_collision_exception_with(_pending_exception)
		_pending_exception = null


## Dónde quieren estar las manos al cargar (el Package tira del agarre hacia aquí).
func get_hand_position() -> Vector3:
	return global_position + Vector3.UP * carry_height + get_facing_direction() * carry_distance


## Fuerza que el paquete ejerce sobre el jugador (solo cuenta la horizontal).
func apply_carry_reaction(force: Vector3) -> void:
	_carry_reaction += Vector3(force.x, 0.0, force.z)


## Devuelve [Package, índice de punto] o [] si no hay nada a mano.
func _find_grab_target() -> Array:
	var hand: Vector3 = get_hand_position()
	var best: Array = []
	var best_distance: float = INF
	for node in get_tree().get_nodes_in_group(&"carryables"):
		var package := node as Carryable
		if package == null or not package.can_be_grabbed():
			continue
		var index: int = package.get_free_point_near(hand, grab_range)
		if index < 0:
			continue
		var d: float = hand.distance_to(package.get_grab_point_global(index))
		if d < best_distance:
			best_distance = d
			best = [package, index]
	return best


func _update_grab_highlight() -> void:
	if not is_local:
		return
	var target: Array = [] if held_package else _find_grab_target()
	var package: Carryable = target[0] if not target.is_empty() else null
	if _highlighted_package and _highlighted_package != package and is_instance_valid(_highlighted_package):
		_highlighted_package.set_highlight(-1)
	_highlighted_package = package
	if package:
		package.set_highlight(target[1])

#endregion


#region Muerte y empujones

## ¡Aaaah! al caer por debajo del suelo. La muerte la decide la DeathZone.
func _check_falling() -> void:
	if not _screamed and global_position.y < -1.5 and velocity.y < -4.0:
		_screamed = true
		_play_fx(&"scream", 0.0)


## Muere (caída al vacío). Lo decide el propio jugador; se replica a todos.
func die(cause: StringName) -> void:
	if is_dead or not is_local or _respawn_grace > 0.0:
		return
	if cause == &"void" and global_position.y > -1.0:
		return # Aviso tardío de la zona de muerte: ya no estamos en el vacío.
	_death_cause = cause
	release_package()
	velocity = Vector3.ZERO
	is_dead = true


func _on_dead_changed() -> void:
	model.visible = not is_dead
	stamina_bar.visible = false
	name_label.visible = not is_dead and not is_local
	collision_layer = 0 if is_dead else 2
	if is_dead:
		if _highlighted_package and is_instance_valid(_highlighted_package):
			_highlighted_package.set_highlight(-1)
		died.emit(self, _death_cause)


## (Host) Reaparece vivo en [param at] (reinicio del nivel).
func server_respawn(at: Vector3) -> void:
	if is_local:
		_respawn(at)
	elif _owner_connected():
		_rpc_respawn.rpc_id(get_multiplayer_authority(), at)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_respawn(at: Vector3) -> void:
	if multiplayer.get_remote_sender_id() == 1:
		_respawn(at)


func _respawn(at: Vector3) -> void:
	carry_point = -1
	global_position = at
	velocity = Vector3.ZERO
	stamina = max_stamina
	is_exhausted = false
	_screamed = false
	_respawn_grace = 0.5
	reset_physics_interpolation()
	net_position = at
	is_dead = false


## Empujón de una explosión u otro golpe externo (m/s).
func apply_knockback(impulse_velocity: Vector3) -> void:
	velocity += impulse_velocity


## Efecto con sonido: se reproduce aquí y en los demás peers.
func _play_fx(fx: StringName, strength: float) -> void:
	_do_fx(fx, strength)
	if is_local and NetworkManager.is_online():
		_rpc_fx.rpc(fx, strength)


@rpc("authority", "call_remote", "unreliable")
func _rpc_fx(fx: StringName, strength: float) -> void:
	_do_fx(fx, strength)


func _do_fx(fx: StringName, strength: float) -> void:
	match fx:
		&"jump":
			_squash_velocity += 3.2
			jump_audio.play()
		&"land":
			_squash_velocity -= clampf(strength * 0.45, 0.0, 6.0)
			if strength >= hard_landing_speed:
				land_heavy_audio.play()
			else:
				land_audio.volume_db = linear_to_db(clampf(strength / hard_landing_speed, 0.35, 1.0))
				land_audio.play()
		&"scream":
			scream_audio.play()


#region Gritos (v5)

## Mientras se mantiene "shout", la dirección elige el grito (y no se anda); al soltar, se grita.
func _handle_shout(input: PlayerInput) -> void:
	if input.shout_held:
		shout_selecting = true
		shout_choice = _shout_from_direction(input.move)
		input.move = Vector2.ZERO
		input.jump_pressed = false
	elif shout_selecting:
		shout_selecting = false
		shout(SHOUTS[shout_choice])


func _shout_from_direction(move: Vector2) -> StringName:
	if move.length() < 0.4:
		return &"none"
	if absf(move.x) > absf(move.y):
		return &"right" if move.x > 0.0 else &"left"
	return &"up" if move.y < 0.0 else &"down"


## Grita: bocadillo sobre la cabeza y voz, en todos los peers.
func shout(text: String) -> void:
	_show_shout(text)
	if is_local and NetworkManager.is_online():
		_rpc_shout.rpc(text)


@rpc("authority", "call_remote", "reliable")
func _rpc_shout(text: String) -> void:
	_show_shout(text.substr(0, 24))


func _show_shout(text: String) -> void:
	shout_bubble.text = text
	shout_bubble.visible = true
	shout_bubble.scale = Vector3.ONE * 0.3
	shout_audio.pitch_scale = 0.9 + 0.12 * color_index + randf_range(-0.04, 0.04)
	shout_audio.play()
	if _bubble_tween:
		_bubble_tween.kill()
	_bubble_tween = create_tween()
	_bubble_tween.tween_property(shout_bubble, ^"scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_bubble_tween.tween_interval(1.8)
	_bubble_tween.tween_property(shout_bubble, ^"scale", Vector3.ONE * 0.01, 0.15)
	_bubble_tween.tween_callback(func() -> void: shout_bubble.visible = false)
	shouted.emit(text)

#endregion


## Pinta el uniforme del color de este jugador (material "Uniforme" del modelo).
func _apply_uniform_color() -> void:
	var color: Color = UNIFORM_COLORS[color_index % UNIFORM_COLORS.size()]
	for node in $Model/Visual/Repartidor.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		for i in mesh_instance.mesh.get_surface_count():
			var mat := mesh_instance.mesh.surface_get_material(i) as StandardMaterial3D
			if mat and mat.resource_name == "Uniforme":
				var tinted := mat.duplicate() as StandardMaterial3D
				tinted.albedo_color = color
				mesh_instance.set_surface_override_material(i, tinted)

#endregion


#region Visuales y sonido

func _update_visuals(delta: float, _input: PlayerInput) -> void:
	# Squash & stretch con un muelle amortiguado.
	_squash_velocity += (-_squash * squash_stiffness - _squash_velocity * squash_damping) * delta
	_squash = clampf(_squash + _squash_velocity * delta, -0.45, 0.45)
	var stretch: float = 1.0 + _squash
	var side: float = 1.0 / sqrt(stretch)
	visual.scale = Vector3(side, stretch, side)

	# Inclinación hacia delante según la velocidad.
	var speed_ratio: float = Vector3(velocity.x, 0.0, velocity.z).length() / sprint_speed
	var target_lean: float = speed_ratio * lean_amount if _grounded() else speed_ratio * lean_amount * 0.4
	_lean = lerpf(_lean, target_lean, 1.0 - exp(-10.0 * delta))
	visual.rotation.x = -_lean

	# Suaviza el "salto" visual al subir un escalón.
	_step_visual_offset = lerpf(_step_visual_offset, 0.0, 1.0 - exp(-18.0 * delta))
	visual.position.y = _step_visual_offset


## "Animación" por código (el modelo no tiene rig): balanceo de brazos y piernas al andar y,
## cargando, los brazos apuntan a las asas del paquete.
func _update_limbs(delta: float) -> void:
	var t: float = 1.0 - exp(-14.0 * delta)
	var speed: float = Vector3(velocity.x, 0.0, velocity.z).length()
	var amount: float = clampf(speed / sprint_speed, 0.0, 1.0)
	if _grounded():
		_walk_phase = fmod(_walk_phase + speed * delta * PI / stride_walk, TAU)
	var swing: float = sin(_walk_phase) * amount

	# Piernas: alternas en el suelo; recogidas en el aire.
	var leg_angle: float = swing * leg_swing if _grounded() else 0.0
	var tuck: float = 0.0 if _grounded() else -0.35
	_pose_limb(leg_left, Basis(Vector3.RIGHT, leg_angle + tuck), t)
	_pose_limb(leg_right, Basis(Vector3.RIGHT, -leg_angle + tuck), t)

	# Brazos: hacia las asas si carga; si no, balanceo contrario a las piernas.
	if held_package and is_instance_valid(held_package) and carry_point >= 0:
		var index: int = carry_point
		var point: Vector3 = held_package.get_grab_point_global(index)
		var normal: Vector3 = held_package.get_grab_normal_global(index)
		var tangent: Vector3 = normal.cross(Vector3.UP).normalized()
		if tangent.dot(model.global_basis.x) < 0.0:
			tangent = -tangent
		_aim_arm(arm_right, point + tangent * 0.28 + normal * 0.05, t)
		_aim_arm(arm_left, point - tangent * 0.28 + normal * 0.05, t)
		return
	_pose_limb(arm_left, Basis(Vector3.RIGHT, -swing * arm_swing), t)
	_pose_limb(arm_right, Basis(Vector3.RIGHT, swing * arm_swing), t)


func _pose_limb(limb: Node3D, target: Basis, t: float) -> void:
	limb.basis = limb.basis.orthonormalized().slerp(target, t)


## Gira el brazo (pivote en el hombro) para que la mano apunte a [param target].
func _aim_arm(arm: Node3D, target: Vector3, t: float) -> void:
	var parent_basis: Basis = (arm.get_parent() as Node3D).global_basis.orthonormalized()
	var to_target: Vector3 = parent_basis.inverse() * (target - arm.global_position)
	if to_target.length_squared() < 0.0001:
		return
	var rest_dir: Vector3 = _arm_rest_dir[arm]
	var aim := Basis(Quaternion(rest_dir.normalized(), to_target.normalized()))
	_pose_limb(arm, aim, t)


func _update_footsteps(delta: float) -> void:
	if not _grounded():
		return
	var speed: float = Vector3(velocity.x, 0.0, velocity.z).length()
	if speed < 0.6:
		_step_distance = stride_walk * 0.7
		return
	var t: float = clampf(inverse_lerp(walk_speed, sprint_speed, speed), 0.0, 1.0)
	var stride: float = lerpf(stride_walk, stride_sprint, t)
	_step_distance += speed * delta
	if _step_distance >= stride:
		_step_distance -= stride
		footstep_audio.volume_db = lerpf(-6.0, 0.0, t)
		footstep_audio.play()


func _update_stamina_bar(delta: float) -> void:
	var visible_target: float = 0.0 if stamina >= max_stamina else 1.0
	_stamina_bar_opacity = move_toward(_stamina_bar_opacity, visible_target, delta * 3.0)
	stamina_bar.visible = _stamina_bar_opacity > 0.01
	stamina_bar.set_instance_shader_parameter(&"fill", stamina / max_stamina)
	stamina_bar.set_instance_shader_parameter(&"opacity", _stamina_bar_opacity)
	stamina_bar.set_instance_shader_parameter(&"exhausted", 1.0 if is_exhausted else 0.0)

#endregion


## Dirección horizontal hacia la que mira el repartidor.
func get_facing_direction() -> Vector3:
	return -model.global_basis.z
