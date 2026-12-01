class_name DeathZone
extends Area3D
## Zona de muerte (el vacío).
## - Jugador: muere (lo decide su propio peer, que es quien lo controla).
## - Paquete: explota (lo decide el host).
## - Otros objetos de red: vuelven a su sitio (el host).


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		var player := body as Player
		if player.is_local:
			player.die(&"void")
	elif not multiplayer.is_server():
		return
	elif body is Package:
		(body as Package).fall_into_void()
	elif body is NetRigidBody:
		(body as NetRigidBody).reset_state()
	elif body is RigidBody3D:
		body.queue_free()
