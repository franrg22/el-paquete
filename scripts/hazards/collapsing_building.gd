class_name CollapsingBuilding
extends Hazard
## Edificio que se derrumba (v6): cuando un jugador entra en la zona de aviso, cruje,
## tiembla y marca en el suelo dónde va a caer; luego se desploma girando sobre su base y
## queda tumbado como PUENTE sobre el barranco (sus escombros rellenan el hueco de la base).
## Aplasta a quien esté debajo (y el paquete revienta). Lo decide el host; se replica.

enum Phase { STANDING, WARNING, FALLING, FALLEN }

@export var warning_time: float = 3.2
@export var fall_time: float = 2.4
## Fracción de la caída a partir de la cual aplasta lo que haya en la zona marcada.
@export_range(0.0, 1.0) var crush_from: float = 0.55

var phase: Phase = Phase.STANDING
## Replicado: para quien llega tarde a la partida.
var fallen: bool = false:
	set(value):
		fallen = value
		if fallen and phase != Phase.FALLEN and is_node_ready():
			_set_fallen_pose()
var _phase_t: float = 0.0

@onready var pivot: Node3D = $Pivot
@onready var trigger: Area3D = $Trigger
@onready var crush_zone: Area3D = $CrushZone
@onready var warning_marks: Node3D = $WarningMarks
@onready var rubble_fill: StaticBody3D = $RubbleFill
@onready var dust: GPUParticles3D = $Dust
@onready var creak_audio: AudioStreamPlayer3D = $Audio/Creak
@onready var crash_audio: AudioStreamPlayer3D = $Audio/Crash


func _ready() -> void:
	super._ready()
	_set_standing_pose()


func _hazard_process(delta: float) -> void:
	match phase:
		Phase.STANDING:
			if multiplayer.is_server() and GameManager.is_playing():
				for body in trigger.get_overlapping_bodies():
					if body is Player and not (body as Player).is_dead:
						_rpc_start.rpc()
						break
		Phase.WARNING:
			_phase_t += delta
			var p: float = _phase_t / warning_time
			pivot.rotation.x = deg_to_rad(sin(_phase_t * 23.0) * (0.3 + 1.2 * p))
			warning_marks.visible = fmod(_phase_t, 0.5) < 0.32
			if _phase_t >= warning_time:
				phase = Phase.FALLING
				_phase_t = 0.0
				warning_marks.visible = true
				shake_near(global_position, 0.6, 40.0)
		Phase.FALLING:
			_phase_t += delta
			var p: float = clampf(_phase_t / fall_time, 0.0, 1.0)
			pivot.rotation.x = deg_to_rad(90.0 * p * p)
			if p >= crush_from:
				_crush()
			if p >= 1.0:
				_land()


@rpc("authority", "call_local", "reliable")
func _rpc_start() -> void:
	if phase != Phase.STANDING:
		return
	phase = Phase.WARNING
	_phase_t = 0.0
	warning_marks.visible = true
	creak_audio.play()
	shake_near(global_position, 0.35, 50.0)


func _crush() -> void:
	for body in crush_zone.get_overlapping_bodies():
		if body is Player and (body as Player).is_local:
			(body as Player).die(&"crushed")
		elif body is Package and multiplayer.is_server():
			(body as Package).destroy(&"impacts")


func _land() -> void:
	_set_fallen_pose()
	crash_audio.play()
	dust.restart()
	dust.emitting = true
	shake_near(global_position, 1.0, 60.0)
	if multiplayer.is_server():
		fallen = true


func _set_fallen_pose() -> void:
	phase = Phase.FALLEN
	pivot.rotation.x = deg_to_rad(90.0)
	warning_marks.visible = false
	rubble_fill.visible = true
	(rubble_fill.get_node(^"Collision") as CollisionShape3D).set_deferred(&"disabled", false)


func _set_standing_pose() -> void:
	phase = Phase.STANDING
	_phase_t = 0.0
	pivot.rotation.x = 0.0
	warning_marks.visible = false
	rubble_fill.visible = false
	(rubble_fill.get_node(^"Collision") as CollisionShape3D).set_deferred(&"disabled", true)


## (Host) Para los tests: lo tira ya (salta el aviso).
func force_collapse() -> void:
	if multiplayer.is_server() and phase == Phase.STANDING:
		_rpc_start.rpc()


func _on_reset() -> void:
	if multiplayer.is_server():
		fallen = false
	_set_standing_pose()
