class_name SwingingPlatform
extends Hazard
## Plataforma que se balancea (v6): cuelga de una grúa y va y viene como un péndulo,
## siempre horizontal. Lleva encima jugadores, paquete y carretilla (AnimatableBody3D con
## sync_to_physics). En los extremos va despacio: es cuando hay que subir o bajar.

## Largo de las cadenas (m), amplitud (grados) y periodo de una ida y vuelta (s).
@export var length: float = 9.0
@export var amplitude_deg: float = 24.0
@export var period: float = 7.0

var _last_side: int = 0

@onready var platform: AnimatableBody3D = $Platform
@onready var chains: Node3D = $Chains
@onready var creak_audio: AudioStreamPlayer3D = $Platform/Creak


func _ready() -> void:
	super._ready()
	_hazard_process(0.0)


## Posición de la plataforma (local) para un instante dado.
func platform_offset_at(t: float) -> Vector3:
	var a: float = deg_to_rad(amplitude_deg) * sin(TAU * t / period)
	return Vector3(length * sin(a), -length * cos(a), 0.0)


func _hazard_process(_delta: float) -> void:
	platform.position = platform_offset_at(time)
	# Cadenas: de la plataforma (esquinas) al gancho (origen).
	for chain in chains.get_children():
		var mesh := chain as MeshInstance3D
		var corner: Vector3 = platform.position + (mesh.get_meta(&"corner") as Vector3)
		var mid: Vector3 = corner * 0.5
		var dir: Vector3 = -corner
		var chain_length: float = dir.length()
		mesh.position = mid
		mesh.basis = Basis(Quaternion(Vector3.UP, dir.normalized())) * Basis.from_scale(Vector3(1.0, chain_length, 1.0))
	# Cruje al llegar a cada extremo.
	var side: int = 1 if cos(TAU * time / period) >= 0.0 else -1
	if side != _last_side:
		_last_side = side
		creak_audio.play()
