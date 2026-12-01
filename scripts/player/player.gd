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
## Preparado para red (v4): toda la entrada pasa por [method _gather_input] y solo la
## autoridad de este nodo la lee. El resto de la lógica no toca Input directamente.

signal stamina_changed(current: float, maximum: float)
signal exhausted_changed(is_exhausted: bool)
signal jumped
signal landed(fall_speed: float)
signal package_grabbed(package: Package)
signal package_released(package: Package, reason: StringName)
signal died(player: Player, cause: StringName)


## Entrada de un frame. En multijugador, esto es lo que viajará por la red.
class PlayerInput:
	var move: Vector2 = Vector2.ZERO
	var jump_pressed: bool = false
	var jump_held: bool = false
	var sprint_held: bool = false
	var grab_pressed: bool = false
	var interact_pressed: bool = false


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

var is_dead: bool = false
var _walk_phase: float = 0.0
## Dirección hombro → mano de cada brazo en reposo (pose en A del modelo).
var _arm_rest_dir: Dictionary = {}
var _screamed: bool = false

## Paquete que lleva ahora mismo (o null).
var held_package: Package = null
var _carry_reaction: Vector3 = Vector3.ZERO
var _highlighted_package: Package = null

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


func _ready() -> void:
	stamina = max_stamina
	floor_snap_length = max_step_height + 0.05
	camera_rig.set_active(is_local)
	_update_stamina_bar(0.0)
	var a: float = deg_to_rad(25.0)
	_arm_rest_dir[arm_left] = Vector3(sin(a), -cos(a), 0.0)
	_arm_rest_dir[arm_right] = Vector3(-sin(a), -cos(a), 0.0)
	GameManager.register_player(self)


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	var input: PlayerInput = _gather_input()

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
	_check_falling()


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
		speed *= carry_speed_multiplier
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


#region Cargar el paquete

func _handle_carry_input(input: PlayerInput) -> void:
	if held_package and not is_instance_valid(held_package):
		held_package = null
	if held_package:
		if input.interact_pressed:
			throw_package()
		elif input.grab_pressed:
			release_package()
	elif input.grab_pressed:
		try_grab()


## Intenta coger el punto de agarre libre más cercano. En red (v4) será una petición al host.
func try_grab() -> bool:
	var target: Array = _find_grab_target()
	if target.is_empty():
		return false
	var package: Package = target[0]
	if package.request_grab(self, target[1], grab_range):
		held_package = package
		_squash_velocity -= 1.5
		package_grabbed.emit(package)
		return true
	return false


func release_package() -> void:
	if held_package:
		held_package.request_release(self)


func throw_package() -> void:
	if held_package:
		var throw_velocity: Vector3 = get_facing_direction() * throw_speed + Vector3.UP * throw_up_speed
		held_package.request_release(self, throw_velocity)


## Lo llama el Package al soltarse (a mano, lanzado o porque se ha estirado demasiado).
func notify_package_released(package: Package, reason: StringName) -> void:
	if held_package == package:
		held_package = null
		package_released.emit(package, reason)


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
	for node in get_tree().get_nodes_in_group(&"packages"):
		var package := node as Package
		if package == null:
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
	var package: Package = target[0] if not target.is_empty() else null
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
		scream_audio.play()


## Muere (caída al vacío). En red lo decidirá el host.
func die(cause: StringName) -> void:
	if is_dead:
		return
	is_dead = true
	release_package()
	velocity = Vector3.ZERO
	model.visible = false
	stamina_bar.visible = false
	if _highlighted_package and is_instance_valid(_highlighted_package):
		_highlighted_package.set_highlight(-1)
	died.emit(self, cause)


## Empujón de una explosión u otro golpe externo (m/s).
func apply_knockback(impulse_velocity: Vector3) -> void:
	velocity += impulse_velocity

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


## "Animación" por código (el modelo no tiene rig): balanceo de brazos y piernas al andar y,
## cargando, los brazos apuntan a las asas del paquete.
func _update_limbs(delta: float) -> void:
	var t: float = 1.0 - exp(-14.0 * delta)
	var speed: float = Vector3(velocity.x, 0.0, velocity.z).length()
	var amount: float = clampf(speed / sprint_speed, 0.0, 1.0)
	if is_on_floor():
		_walk_phase = fmod(_walk_phase + speed * delta * PI / stride_walk, TAU)
	var swing: float = sin(_walk_phase) * amount

	# Piernas: alternas en el suelo; recogidas en el aire.
	var leg_angle: float = swing * leg_swing if is_on_floor() else 0.0
	var tuck: float = 0.0 if is_on_floor() else -0.35
	_pose_limb(leg_left, Basis(Vector3.RIGHT, leg_angle + tuck), t)
	_pose_limb(leg_right, Basis(Vector3.RIGHT, -leg_angle + tuck), t)

	# Brazos: hacia las asas si carga; si no, balanceo contrario a las piernas.
	if held_package and is_instance_valid(held_package):
		var key: Variant = held_package.holders.find_key(self)
		if key != null:
			var index: int = key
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


## Dirección horizontal hacia la que mira el repartidor.
func get_facing_direction() -> Vector3:
	return -model.global_basis.z
