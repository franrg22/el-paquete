class_name StreetCrack
extends Hazard
## Grieta que se abre (v6): un tramo de calle partido en dos losas con bisagra en sus bordes
## exteriores. Cada cierto tiempo tiembla, suelta polvo y se abre hacia abajo dejando un
## agujero al vacío (con zona de muerte); luego se vuelve a cerrar.
## Todo depende del reloj compartido: en todas las pantallas se abre a la vez.

## Cerrada (s), avisando (s), abriéndose (s), abierta (s), cerrándose (s).
@export var closed_time: float = 4.5
@export var warn_time: float = 1.5
@export var open_time: float = 0.5
@export var stay_open_time: float = 3.0
@export var close_time: float = 1.2
@export var open_angle: float = 68.0

var _phase: int = -1

@onready var hinge_a: Node3D = $HingeA
@onready var hinge_b: Node3D = $HingeB
@onready var dust: GPUParticles3D = $Dust
@onready var warn_audio: AudioStreamPlayer3D = $Audio/Warn
@onready var open_audio: AudioStreamPlayer3D = $Audio/Open


func _period() -> float:
	return closed_time + warn_time + open_time + stay_open_time + close_time


func _hazard_process(_delta: float) -> void:
	var t: float = fposmod(time, _period())
	var angle: float = 0.0
	var phase: int = 0
	var jitter: float = 0.0
	if t < closed_time:
		phase = 0
	elif t < closed_time + warn_time:
		phase = 1
		jitter = 1.2 * sin(t * 47.0)
	elif t < closed_time + warn_time + open_time:
		phase = 2
		var p: float = (t - closed_time - warn_time) / open_time
		angle = open_angle * ease(p, 0.4)
	elif t < closed_time + warn_time + open_time + stay_open_time:
		phase = 3
		angle = open_angle
	else:
		phase = 4
		var p: float = (t - closed_time - warn_time - open_time - stay_open_time) / close_time
		angle = open_angle * (1.0 - ease(p, 2.0))
	hinge_a.rotation.x = deg_to_rad(angle + jitter)
	hinge_b.rotation.x = -deg_to_rad(angle + jitter)
	if phase != _phase:
		_on_phase(phase)
		_phase = phase


func _on_phase(phase: int) -> void:
	dust.emitting = phase == 1 or phase == 2
	match phase:
		1:
			warn_audio.play()
			shake_near(global_position, 0.25, 16.0)
		2:
			open_audio.play()
			shake_near(global_position, 0.45, 16.0)


func _on_reset() -> void:
	_phase = -1
	_hazard_process(0.0) # Cerrada ya (sin esperar al siguiente frame).
