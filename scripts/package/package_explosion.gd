extends Node3D
## Explosión del paquete (placeholder): trozos de cartón, fuego, humo, fogonazo, sonido
## y una onda expansiva que empuja objetos y jugadores cercanos.

@export var lifetime: float = 4.0
@export var blast_radius: float = 5.0
## Velocidad (m/s) que da la onda en el centro; se reduce con la distancia.
@export var blast_speed: float = 9.0
@export var flash_energy: float = 10.0

@onready var flash: OmniLight3D = $Flash


func _ready() -> void:
	for child in get_children():
		if child is GPUParticles3D:
			(child as GPUParticles3D).restart()
	$Sound.play()
	flash.light_energy = flash_energy
	var tween := create_tween()
	tween.tween_property(flash, ^"light_energy", 0.0, 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	_blast.call_deferred()
	get_tree().create_timer(lifetime, false).timeout.connect(queue_free)


func _blast() -> void:
	var shape := SphereShape3D.new()
	shape.radius = blast_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collision_mask = 2 | 4 | 8 # player, props, package
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 32):
		var body: Node3D = hit.collider
		var offset: Vector3 = body.global_position - global_position
		var falloff: float = clampf(1.0 - offset.length() / blast_radius, 0.0, 1.0)
		var direction: Vector3 = (offset.normalized() + Vector3.UP * 0.6).normalized()
		var push: Vector3 = direction * blast_speed * falloff
		# Los objetos los mueve el host; a cada jugador lo empuja su propio peer.
		if body is RigidBody3D and multiplayer.is_server():
			var rb := body as RigidBody3D
			rb.apply_central_impulse(push * rb.mass)
			rb.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * rb.mass * falloff)
		elif body is Player and (body as Player).is_local:
			(body as Player).apply_knockback(push)
