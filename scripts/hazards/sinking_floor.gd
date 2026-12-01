class_name SinkingFloor
extends Hazard
## Suelo que se hunde (v6): losas que tiemblan al pisarlas y, al rato, caen al vacío.
## Vuelven a su sitio pasado un tiempo. Las pisadas las detecta el host (jugadores, paquete,
## carretilla) y avisa a todos; cada peer anima la losa igual.

enum TileState { IDLE, SHAKING, FALLING, GONE }

## Segundos temblando antes de caer.
@export var sink_delay: float = 0.9
@export var fall_depth: float = 16.0
@export var fall_time: float = 1.2
## Segundos hasta que la losa vuelve.
@export var respawn_time: float = 7.0

var _tiles: Array[AnimatableBody3D] = []
var _rest: Array[Vector3] = []
var _states: Array[int] = []
var _timers: Array[float] = []

@onready var crack_audio: AudioStreamPlayer3D = $Audio/Crack
@onready var fall_audio: AudioStreamPlayer3D = $Audio/Fall


func _ready() -> void:
	super._ready()
	for child in $Tiles.get_children():
		var tile := child as AnimatableBody3D
		if tile:
			_tiles.append(tile)
			_rest.append(tile.position)
			_states.append(TileState.IDLE)
			_timers.append(0.0)


func _hazard_process(delta: float) -> void:
	for i in _tiles.size():
		var tile: AnimatableBody3D = _tiles[i]
		_timers[i] += delta
		match _states[i]:
			TileState.IDLE:
				if multiplayer.is_server() and _occupied(i):
					_rpc_state.rpc(i, TileState.SHAKING)
			TileState.SHAKING:
				var jitter: float = 0.03 + 0.05 * (_timers[i] / sink_delay)
				tile.position = _rest[i] + Vector3(randf_range(-jitter, jitter), -0.04 * _timers[i], randf_range(-jitter, jitter))
				if multiplayer.is_server() and _timers[i] >= sink_delay:
					_rpc_state.rpc(i, TileState.FALLING)
			TileState.FALLING:
				var p: float = clampf(_timers[i] / fall_time, 0.0, 1.0)
				tile.position = _rest[i] + Vector3.DOWN * fall_depth * p * p
				tile.rotation = Vector3(0.6 * p, 0.0, 0.35 * p) * (1.0 if i % 2 == 0 else -1.0)
				if p >= 1.0:
					_states[i] = TileState.GONE
					_timers[i] = 0.0
					tile.visible = false
			TileState.GONE:
				if multiplayer.is_server() and _timers[i] >= respawn_time and not _occupied(i):
					_rpc_state.rpc(i, TileState.IDLE)


## (Host) ¿Hay alguien (jugador, paquete, carretilla) encima de la losa i?
func _occupied(i: int) -> bool:
	var sensor := _tiles[i].get_node(^"Sensor") as Area3D
	for body in sensor.get_overlapping_bodies():
		if Hazard.is_actor(body):
			return true
	return false


@rpc("authority", "call_local", "reliable")
func _rpc_state(i: int, state: int) -> void:
	_states[i] = state
	_timers[i] = 0.0
	var tile: AnimatableBody3D = _tiles[i]
	var collision := tile.get_node(^"Collision") as CollisionShape3D
	match state:
		TileState.IDLE:
			tile.position = _rest[i]
			tile.rotation = Vector3.ZERO
			tile.visible = true
			collision.set_deferred(&"disabled", false)
		TileState.SHAKING:
			crack_audio.global_position = tile.global_position
			crack_audio.play()
		TileState.FALLING:
			fall_audio.global_position = tile.global_position
			fall_audio.play()
			shake_near(tile.global_position, 0.25, 10.0)
			# Se quita el suelo al instante: lo que hubiera encima cae con la losa.
			collision.set_deferred(&"disabled", true)


func _on_reset() -> void:
	for i in _tiles.size():
		_rpc_state(i, TileState.IDLE)
