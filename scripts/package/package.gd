class_name Package
extends Carryable
## El paquete de Envíos Rayo S.L.: grande, frágil y con física de verdad.
##
## v2: se agarra y se lleva con fuerzas (ver Carryable).
## v3: integridad (0-100). Los golpes fuertes la bajan según el cambio brusco de velocidad;
## caer al vacío lo hace explotar directamente. A 0, explota.
## v4 (red): lo simula solo el host; daño, explosión y reinicio se comunican por RPC.
## v5: necesita [member required_carriers] portadores. Con menos, solo se levanta en
## proporción: ARRASTRA por el suelo, se va muy lento y se daña poco a poco. Solo no se
## puede lanzar (pesa demasiado); para el modo solitario está la carretilla.

signal integrity_changed(current: float, maximum: float)
signal damaged(amount: float)
## cause: "impacts" (a golpes) o "void" (caída al vacío).
signal package_destroyed(cause: StringName)

const EXPLOSION_SCENE: String = "res://scenes/package/package_explosion.tscn"

@export_group("Portadores")
## Cuántos hacen falta para llevarlo en brazos. Con menos, se arrastra.
@export_range(1, 4) var required_carriers: int = 2
## Velocidad de quien lo lleva si faltan portadores (encima del "cargando" del jugador).
@export_range(0.05, 1.0) var underpowered_speed_factor: float = 0.4
## Daño por segundo al arrastrarlo por el suelo.
@export var drag_damage_per_second: float = 2.5

@export_group("Integridad")
@export var max_integrity: float = 100.0
## Cambio brusco de velocidad (m/s) a partir del cual un golpe hace daño. Por debajo, son roces.
@export var damage_threshold: float = 3.5
## Daño por cada m/s por encima del umbral.
@export var damage_per_speed: float = 7.0
## Abolladura visual máxima (la caja se aplasta un poco según el daño).
@export_range(0.0, 0.3) var max_dent: float = 0.12

@export_group("Impactos")
## Cambio de velocidad mínimo (m/s) para que un golpe suene.
@export var impact_sound_threshold: float = 1.2
@export var heavy_impact_threshold: float = 5.0

## Replicada a los clientes (MultiplayerSynchronizer); al cambiar avisa al HUD.
var integrity: float = 100.0:
	set(value):
		if is_equal_approx(integrity, value):
			return
		integrity = value
		integrity_changed.emit(integrity, max_integrity)
var is_destroyed: bool = false

var _last_velocity: Vector3 = Vector3.ZERO
var _impact_cooldown: float = 0.0
var _skip_impact_frames: int = 0
var _punch: float = 0.0
var _saved_layer: int = 0
var _saved_mask: int = 0
var _drag_damage: float = 0.0

@onready var impact_audio: AudioStreamPlayer3D = $Audio/Impact
@onready var impact_heavy_audio: AudioStreamPlayer3D = $Audio/ImpactHeavy
@onready var crunch_audio: AudioStreamPlayer3D = $Audio/Crunch
@onready var visual: Node3D = $Visual


func _ready() -> void:
	super._ready()
	add_to_group(&"packages")
	_saved_layer = collision_layer
	_saved_mask = collision_mask
	integrity = max_integrity
	GameManager.register_package(self)


func _physics_process(delta: float) -> void:
	if is_destroyed:
		return
	_net_update(delta)
	_update_visual(delta)
	if multiplayer.is_server():
		_impact_cooldown -= delta
		_detect_impact(delta)
	_carry_process(delta)
	if multiplayer.is_server():
		_drag_wear(delta)
		_last_velocity = linear_velocity


#region Portadores (v5)

func can_be_grabbed() -> bool:
	return not is_destroyed


## ¿Faltan portadores? (vale en host y clientes: carrier_count se replica).
func is_underpowered() -> bool:
	return carrier_count > 0 and carrier_count < required_carriers


func get_speed_factor() -> float:
	return carry_speed_factor * (underpowered_speed_factor if is_underpowered() else 1.0)


func _lift_scale() -> float:
	return lift_factor * minf(float(holders.size()) / float(required_carriers), 1.0)


func _on_thrown() -> void:
	_skip_impact_frames = 2 # El lanzamiento no es un golpe.


## Arrastrarlo por el suelo lo va rompiendo poco a poco.
func _drag_wear(delta: float) -> void:
	if not is_underpowered() or get_contact_count() == 0:
		return
	if Vector3(linear_velocity.x, 0.0, linear_velocity.z).length() < 0.3:
		return
	_drag_damage += drag_damage_per_second * delta
	if _drag_damage >= 2.0:
		apply_damage(_drag_damage)
		_drag_damage = 0.0

#endregion


#region Golpes, daño y explosión

## Detecta golpes comparando el cambio de velocidad real con el que esperábamos
## (gravedad + nuestras fuerzas). Lo que sobra es lo que ha hecho un choque.
func _detect_impact(delta: float) -> void:
	if _skip_impact_frames > 0:
		_skip_impact_frames -= 1
		return
	if get_contact_count() == 0:
		return
	var gravity: float = float(ProjectSettings.get_setting("physics/3d/default_gravity")) * gravity_scale
	var expected: Vector3 = (Vector3.DOWN * gravity + _applied_force / mass) * delta
	var impact: float = ((linear_velocity - _last_velocity) - expected).length()
	if impact < impact_sound_threshold or _impact_cooldown > 0.0:
		return
	_impact_cooldown = 0.1
	_rpc_sfx.rpc(&"impact", impact)
	if impact > damage_threshold:
		apply_damage((impact - damage_threshold) * damage_per_speed)


func _play_impact_sound(impact: float) -> void:
	if impact >= heavy_impact_threshold:
		impact_heavy_audio.play()
	else:
		impact_audio.volume_db = linear_to_db(clampf(impact / heavy_impact_threshold, 0.25, 1.0))
		impact_audio.play()


func _play_sfx(sound: StringName, strength: float) -> void:
	if sound == &"impact":
		_play_impact_sound(strength)
	else:
		super._play_sfx(sound, strength)


## Resta integridad. Solo el host; la integridad se replica y el efecto se avisa por RPC.
func apply_damage(amount: float) -> void:
	if is_destroyed or amount <= 0.0 or not multiplayer.is_server():
		return
	integrity = maxf(integrity - amount, 0.0)
	_rpc_damage_fx.rpc(amount, integrity)
	if integrity <= 0.0:
		destroy.call_deferred(&"impacts")


@rpc("authority", "call_local", "reliable")
func _rpc_damage_fx(amount: float, new_integrity: float) -> void:
	integrity = new_integrity
	_punch = clampf(amount / 25.0, 0.15, 0.6)
	crunch_audio.play()
	damaged.emit(amount)


## Caer al vacío = explosión directa.
func fall_into_void() -> void:
	if not is_destroyed and multiplayer.is_server():
		integrity = 0.0
		destroy(&"void")


## (Host) Explota. No se borra: se esconde, y [method server_reset] lo devuelve a la vida.
func destroy(cause: StringName) -> void:
	if is_destroyed or not multiplayer.is_server():
		return
	release_all(&"destroyed")
	_rpc_destroy.rpc(cause, global_position)


@rpc("authority", "call_local", "reliable")
func _rpc_destroy(cause: StringName, at: Vector3) -> void:
	if is_destroyed:
		return
	is_destroyed = true
	integrity = 0.0
	visible = false
	set_highlight(-1)
	_saved_layer = collision_layer
	collision_layer = 0
	collision_mask = 0
	freeze = true
	var explosion: Node3D = (load(EXPLOSION_SCENE) as PackedScene).instantiate()
	get_parent().add_child(explosion)
	explosion.global_position = at
	package_destroyed.emit(cause)


## (Host) Paquete nuevo en su sitio de salida, al 100 %.
func server_reset() -> void:
	if not multiplayer.is_server():
		return
	release_all()
	_rpc_reset.rpc()
	reset_state()


@rpc("authority", "call_local", "reliable")
func _rpc_reset() -> void:
	is_destroyed = false
	integrity = max_integrity
	_punch = 0.0
	_drag_damage = 0.0
	visible = true
	if _saved_layer != 0:
		collision_layer = _saved_layer
	collision_mask = _saved_mask
	freeze = not multiplayer.is_server()
	_skip_impact_frames = 5
	_last_velocity = Vector3.ZERO


## Abolladura según el daño + "golpe" elástico al recibir un impacto.
func _update_visual(delta: float) -> void:
	_punch = move_toward(_punch, 0.0, delta * 2.5)
	var damage_ratio: float = 1.0 - integrity / max_integrity
	var squash: float = damage_ratio * max_dent + sin(_punch * 40.0) * _punch * 0.15
	visual.scale = Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5)
	visual.position.y = -squash * 0.5 # La base sigue apoyada.

#endregion
