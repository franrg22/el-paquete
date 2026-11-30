class_name Player
extends CharacterBody3D
## Repartidor de Envíos Rayo S.L.
##
## v1: andar, correr con stamina, saltar (con coyote time, buffer y salto variable),
## subir escalones, empujar objetos físicos y "animación" placeholder (giro, inclinación,
## squash & stretch).
##
## Preparado para red (v4): toda la entrada pasa por [method _gather_input] y solo la
## autoridad de este nodo la lee. El resto de la lógica no toca Input directamente.

signal stamina_changed(current: float, maximum: float)
signal exhausted_changed(is_exhausted: bool)
signal jumped
signal landed(fall_speed: float)


## Entrada de un frame. En multijugador, esto es lo que viajará por la red.
class PlayerInput:
	var move: Vector2 = Vector2.ZERO
	var jump_pressed: bool = false
	var jump_held: bool = false
	var sprint_held: bool = false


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

@export_group("Animación placeholder")
@export var lean_amount: float = 0.12
@export var squash_stiffness: float = 260.0
@export var squash_damping: float = 14.0
@export var stride_walk: float = 1.45
@export var stride_sprint: float = 2.1
@export var hard_landing_speed: float = 9.0

@export_group("Cámara")
## Si es true, este jugador usa su cámara y lee el input (en red: solo el local).
@export var is_local: bool = true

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

@onready var model: Node3D = $Model
@onready var visual: Node3D = $Model/Visual
@onready var camera_rig: CameraRig = $CameraRig
@onready var stamina_bar: GeometryInstance3D = $StaminaBar
@onready var footstep_audio: AudioStreamPlayer3D = $Audio/Footstep
@onready var jump_audio: AudioStreamPlayer3D = $Audio/Jump
@onready var land_audio: AudioStreamPlayer3D = $Audio/Land
@onready var land_heavy_audio: AudioStreamPlayer3D = $Audio/LandHeavy


func _ready() -> void:
	stamina = max_stamina
	floor_snap_length = max_step_height + 0.05
	camera_rig.set_active(is_local)
	_update_stamina_bar(0.0)


func _physics_process(delta: float) -> void:
	var input: PlayerInput = _gather_input()

	_update_timers(delta, input)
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


#region Entrada

func _gather_input() -> PlayerInput:
	var input := PlayerInput.new()
	if not is_local:
		return input
	input.move = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	input.jump_pressed = Input.is_action_just_pressed(&"jump")
	input.jump_held = Input.is_action_pressed(&"jump")
	input.sprint_held = Input.is_action_pressed(&"sprint")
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
		_squash_velocity += 3.2
		jump_audio.play()
		jumped.emit()


func _get_jump_velocity() -> float:
	return 2.0 * jump_height / jump_time_to_peak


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
		if has_input and horizontal.dot(direction) < 0.0:
			accel *= turnaround_boost
	else:
		accel = air_acceleration if has_input else air_deceleration

	_desired_velocity = target
	horizontal = horizontal.move_toward(target, accel * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if has_input:
		var target_yaw: float = atan2(-direction.x, -direction.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, 1.0 - exp(-turn_speed * delta))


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
		if body == null or body.freeze:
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
			_squash_velocity -= clampf(fall_speed * 0.45, 0.0, 6.0)
			if fall_speed >= hard_landing_speed:
				land_heavy_audio.play()
			else:
				land_audio.volume_db = linear_to_db(clampf(fall_speed / hard_landing_speed, 0.35, 1.0))
				land_audio.play()
			_step_distance = 0.0
		_is_jumping = false
		landed.emit(fall_speed)
	elif not on_floor and _was_on_floor:
		_air_speed_cap = Vector3(velocity.x, 0.0, velocity.z).length()
	_was_on_floor = on_floor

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
	var target_lean: float = speed_ratio * lean_amount if is_on_floor() else speed_ratio * lean_amount * 0.4
	_lean = lerpf(_lean, target_lean, 1.0 - exp(-10.0 * delta))
	visual.rotation.x = -_lean

	# Suaviza el "salto" visual al subir un escalón.
	_step_visual_offset = lerpf(_step_visual_offset, 0.0, 1.0 - exp(-18.0 * delta))
	visual.position.y = _step_visual_offset


func _update_footsteps(delta: float) -> void:
	if not is_on_floor():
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


## Dirección horizontal hacia la que mira el repartidor (útil para agarrar el paquete en v2).
func get_facing_direction() -> Vector3:
	return -model.global_basis.z
