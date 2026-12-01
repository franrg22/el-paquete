class_name DeliveryZone
extends Area3D
## Punto de entrega (v6): cuando el paquete (entero) entra aquí, el tramo está completado.
## Lo comprueba el host y se lo dice al GameManager, que avisa a todos.

signal package_delivered

@onready var beacon: Node3D = get_node_or_null(^"Beacon")

var _time: float = 0.0
## Tras reiniciar, un momento sin comprobar (el paquete aún está viajando a la salida).
var _cooldown: float = 0.0


func _ready() -> void:
	GameManager.restarted.connect(func() -> void: _cooldown = 0.5)


func _physics_process(delta: float) -> void:
	_time += delta
	if beacon:
		beacon.position.y = 2.6 + sin(_time * 2.0) * 0.15
		beacon.rotation.y = _time * 0.8
	_cooldown -= delta
	if not multiplayer.is_server() or not GameManager.is_playing() or _cooldown > 0.0:
		return
	for body in get_overlapping_bodies():
		var package := body as Package
		if package and not package.is_destroyed:
			package_delivered.emit()
			GameManager.trigger_victory()
			return
