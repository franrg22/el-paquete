class_name Cart
extends Carryable
## La carretilla (modo solitario, v5): el paquete va encima y un jugador la empuja del asa.
##
## Es un RigidBody3D sin rozamiento con "ruedas" hechas a mano:
## - no derrapa de lado (agarre lateral fuerte) y rueda con poco rozamiento hacia delante;
## - ese agarre se aplica a ras de suelo: si giras rápido, vuelca;
## - lo que lleva encima va "pegado" por rozamiento, pero con un límite: frenazos y
##   volantazos lo tiran.
## Es lenta y torpe (va algo más lenta que andando) y la simula el host, como todo.

@export_group("Ruedas")
## Lo rápido que se anula el derrape lateral (1/s). Más alto = más agarre.
@export var lateral_grip: float = 10.0
## Rozamiento al rodar hacia delante/atrás (1/s).
@export var rolling_resistance: float = 0.8
## Altura (sobre el centro) a la que se aplica el agarre lateral: cuanto más baja, más vuelca.
@export var grip_height: float = -0.2

@export_group("Carga")
## Aceleración máxima con la que la carga sigue a la carretilla (m/s²). Si te pasas, se cae.
@export var cargo_grip_acceleration: float = 14.0
## Muelle que devuelve la carga al centro de la plataforma (1/s²): como si tuviera topes.
## (v6: en un nivel largo, sin esto el paquete acababa resbalando de lado.)
@export var cargo_centering: float = 60.0
## Altura de la plataforma sobre el origen (para saber qué va encima).
@export var platform_height: float = 0.26


func _ready() -> void:
	super._ready()
	add_to_group(&"carts")


func _physics_process(delta: float) -> void:
	_net_update(delta)
	_carry_process(delta)
	if multiplayer.is_server():
		_wheel_forces()
		_carry_cargo(delta)


func _wheel_forces() -> void:
	if get_contact_count() == 0:
		return # En el aire (o volcada del todo): sin ruedas que valgan.
	var right: Vector3 = global_basis.x
	var forward: Vector3 = global_basis.z
	var lateral_speed: float = linear_velocity.dot(right)
	var forward_speed: float = linear_velocity.dot(forward)
	# Agarre lateral a ras de suelo (si giras rápido, hace palanca y vuelca).
	apply_force(-right * lateral_speed * mass * lateral_grip, global_basis.y * grip_height)
	apply_central_force(-forward * forward_speed * mass * rolling_resistance)


## Lo que va encima de la plataforma acompaña a la carretilla (con un límite).
func _carry_cargo(delta: float) -> void:
	for body in get_colliding_bodies():
		var cargo := body as RigidBody3D
		if cargo == null or cargo.freeze:
			continue
		var local: Vector3 = global_transform.affine_inverse() * cargo.global_position
		if local.y < platform_height:
			continue # No está encima (está al lado o debajo).
		var relative: Vector3 = linear_velocity - cargo.linear_velocity
		relative -= global_basis.y * relative.dot(global_basis.y)
		var offset: Vector3 = cargo.global_position - global_position
		offset -= global_basis.y * offset.dot(global_basis.y)
		var accel: Vector3 = (relative / maxf(delta, 0.001) - offset * cargo_centering).limit_length(cargo_grip_acceleration)
		cargo.apply_central_force(accel * cargo.mass)
		apply_central_force(-accel * cargo.mass * 0.5)


## ¿Lleva [param body] encima?
func is_carrying(body: Node3D) -> bool:
	return get_colliding_bodies().has(body) and (global_transform.affine_inverse() * body.global_position).y >= platform_height
