class_name DeathZone
extends Area3D
## Zona de muerte (el vacío). Jugador que entra, muere. Paquete que entra, explota.
## Los objetos sueltos se borran para que no caigan para siempre.
## En red (v4) solo el host aplica sus efectos.


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not multiplayer.is_server():
		return
	if body is Player:
		(body as Player).die(&"void")
	elif body is Package:
		(body as Package).fall_into_void()
	elif body is RigidBody3D:
		body.queue_free()
