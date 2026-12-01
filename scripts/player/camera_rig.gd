class_name CameraRig
extends Node3D
## Cámara en tercera persona: sigue al jugador con suavizado, se orienta con ratón o
## stick derecho y usa un SpringArm3D para no atravesar paredes.
##
## Es hija del jugador pero con top_level = true, así se mueve por su cuenta
## (el jugador no la arrastra al girar).

@export_group("Seguimiento")
## Altura del punto al que mira la cámara (hombros del repartidor).
@export var follow_height: float = 1.55
## Suavizado horizontal (más alto = más pegada).
@export var follow_smoothing: float = 18.0
## Suavizado vertical: más bajo para que los saltos no den tirones.
@export var vertical_smoothing: float = 8.0
@export var arm_length: float = 4.5
## Desplazamiento lateral (cámara "al hombro"). 0 = centrada.
@export var shoulder_offset: float = 0.0

@export_group("Control")
@export var mouse_sensitivity: float = 0.0025
## Radianes por segundo con el stick al máximo.
@export var gamepad_sensitivity: float = 3.2
@export var invert_y: bool = false
@export_range(-89.0, 0.0) var min_pitch_degrees: float = -70.0
@export_range(0.0, 89.0) var max_pitch_degrees: float = 40.0
@export var capture_mouse_on_start: bool = true

@export_group("Temblores")
## Desplazamiento máximo de la cámara con un temblor a tope (m).
@export var shake_offset: float = 0.35
## Giro máximo (grados) con un temblor a tope.
@export var shake_roll: float = 3.0
## Cuánto trauma se pierde por segundo.
@export var shake_decay: float = 1.4

@export_group("Campo de visión")
@export var base_fov: float = 70.0
@export var sprint_fov_boost: float = 7.0
@export var fov_smoothing: float = 6.0

## Giro horizontal de la cámara (lo usa el jugador para moverse relativo a ella).
var yaw: float = 0.0
## Giro vertical de la cámara.
var pitch: float = deg_to_rad(-15.0)
var active: bool = true
## 0-1: cuánto tiembla ahora (se suma con add_trauma y se va solo).
var trauma: float = 0.0
var _shake_time: float = 0.0
var _capture_click_msec: int = -1000

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D
@onready var target: Node3D = get_parent() as Node3D


func _ready() -> void:
	top_level = true
	# Se mueve en _process, así que no debe interpolarse como si fuera física.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	spring_arm.spring_length = arm_length
	spring_arm.position.x = shoulder_offset
	if target is CollisionObject3D:
		spring_arm.add_excluded_object((target as CollisionObject3D).get_rid())
	camera.fov = base_fov
	if target:
		yaw = target.global_rotation.y
		global_position = target.global_position + Vector3.UP * follow_height
	_apply_rotation()


## Temblor de cámara (v6): suma [param amount] (0-1).
func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func set_active(value: bool) -> void:
	active = value
	if not is_node_ready():
		await ready
	camera.current = active
	set_process_unhandled_input(active)
	if active and capture_mouse_on_start and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# El primer clic solo recaptura el ratón (no cuenta como "agarrar").
		if event is InputEventMouseButton and event.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_capture_click_msec = Time.get_ticks_msec()
			get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var y_sign: float = -1.0 if invert_y else 1.0
		yaw -= motion.relative.x * mouse_sensitivity
		pitch -= motion.relative.y * mouse_sensitivity * y_sign
		_clamp_pitch()


func _process(delta: float) -> void:
	if target == null:
		return

	if active:
		var look: Vector2 = Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
		if look != Vector2.ZERO:
			var y_sign: float = -1.0 if invert_y else 1.0
			yaw -= look.x * gamepad_sensitivity * delta
			pitch -= look.y * gamepad_sensitivity * delta * y_sign
			_clamp_pitch()

	# Si el repartidor ha muerto (caído al vacío), la cámara se queda mirando el hueco.
	if target is Player and (target as Player).is_dead:
		return

	# Seguimiento suavizado (sobre la posición interpolada para que no tiemble).
	var goal: Vector3 = target.get_global_transform_interpolated().origin + Vector3.UP * follow_height
	var pos: Vector3 = global_position
	var h: float = 1.0 - exp(-follow_smoothing * delta)
	var v: float = 1.0 - exp(-vertical_smoothing * delta)
	pos.x = lerpf(pos.x, goal.x, h)
	pos.z = lerpf(pos.z, goal.z, h)
	pos.y = lerpf(pos.y, goal.y, v)
	global_position = pos
	_apply_rotation()

	# El FOV se abre un poco al correr: sensación de velocidad.
	var sprinting: bool = target is Player and (target as Player).is_sprinting
	var fov_goal: float = base_fov + (sprint_fov_boost if sprinting else 0.0)
	camera.fov = lerpf(camera.fov, fov_goal, 1.0 - exp(-fov_smoothing * delta))
	_update_shake(delta)


func _update_shake(delta: float) -> void:
	trauma = maxf(trauma - shake_decay * delta, 0.0)
	_shake_time += delta * 30.0
	var amount: float = trauma * trauma
	camera.h_offset = sin(_shake_time * 1.1) * cos(_shake_time * 0.37) * shake_offset * amount
	camera.v_offset = sin(_shake_time * 0.9 + 1.7) * shake_offset * amount
	camera.rotation.z = deg_to_rad(sin(_shake_time * 0.73 + 0.4) * shake_roll * amount)


## true justo después de un clic que solo servía para recapturar el ratón.
func just_captured_mouse() -> bool:
	return Time.get_ticks_msec() - _capture_click_msec < 150


func _clamp_pitch() -> void:
	pitch = clampf(pitch, deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))


func _apply_rotation() -> void:
	global_rotation = Vector3(pitch, yaw, 0.0)
