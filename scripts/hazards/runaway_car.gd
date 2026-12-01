class_name RunawayCar
extends Hazard
## Coche desbocado (v6): aparece arriba de la cuesta, pita y da las largas (aviso) y baja
## acelerando por su carril. Al final se estrella y desaparece hasta la siguiente bajada.
## Empuja fuerte a los jugadores que pilla y, si pilla el paquete, lo daña.

## Recorrido en coordenadas locales (del primer al último punto).
@export var points: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3(0, 0, -40)])
@export var warn_time: float = 1.8
@export var travel_time: float = 4.5
## Segundos entre bajadas (desde que empieza el aviso).
@export var interval: float = 10.0
@export var knockback_speed: float = 11.0
@export var package_damage: float = 18.0
@export var body_color: Color = Color("C23B30")

var _length: float = 0.0
var _cumulative: PackedFloat32Array = PackedFloat32Array()
var _phase: int = -1
var _hit_this_pass: Array[Node] = []

@onready var car: AnimatableBody3D = $Car
@onready var hit_area: Area3D = $Car/HitArea
@onready var lights: Node3D = $Car/Lights
@onready var horn_audio: AudioStreamPlayer3D = $Car/Horn
@onready var engine_audio: AudioStreamPlayer3D = $Car/Engine
@onready var crash_audio: AudioStreamPlayer3D = $Crash


func _ready() -> void:
	super._ready()
	_cumulative.append(0.0)
	for i in range(1, points.size()):
		_length += points[i].distance_to(points[i - 1])
		_cumulative.append(_length)
	for node in $Car/Model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if m and m.resource_name == "Carroceria":
				var tinted := m.duplicate() as StandardMaterial3D
				tinted.albedo_color = body_color
				mi.set_surface_override_material(s, tinted)
	_place(0.0)


func _hazard_process(_delta: float) -> void:
	var t: float = fposmod(time, interval)
	var phase: int = 0
	if t < warn_time:
		phase = 0
		_place(0.0)
		lights.visible = fmod(t, 0.3) < 0.15
	elif t < warn_time + travel_time:
		phase = 1
		var p: float = (t - warn_time) / travel_time
		_place(pow(p, 1.5)) # acelerando cuesta abajo
		lights.visible = true
		engine_audio.pitch_scale = 0.8 + p * 0.9
		_check_hits()
	else:
		phase = 2
	if phase != _phase:
		_on_phase(phase)
		_phase = phase


func _on_phase(phase: int) -> void:
	match phase:
		0:
			car.visible = true
			(car.get_node(^"Collision") as CollisionShape3D).set_deferred(&"disabled", false)
			_hit_this_pass.clear()
			horn_audio.play()
		1:
			engine_audio.play()
		2:
			engine_audio.stop()
			if _phase == 1:
				crash_audio.global_position = car.global_position
				crash_audio.play()
				shake_near(car.global_position, 0.4, 14.0)
			car.visible = false
			(car.get_node(^"Collision") as CollisionShape3D).set_deferred(&"disabled", true)


## Coloca el coche a la fracción [param f] (0-1) del recorrido, mirando hacia donde va.
func _place(f: float) -> void:
	var dist: float = clampf(f, 0.0, 1.0) * _length
	var i: int = 1
	while i < points.size() - 1 and _cumulative[i] < dist:
		i += 1
	var a: Vector3 = points[i - 1]
	var b: Vector3 = points[i]
	var seg: float = maxf(_cumulative[i] - _cumulative[i - 1], 0.001)
	var pos: Vector3 = a.lerp(b, clampf((dist - _cumulative[i - 1]) / seg, 0.0, 1.0))
	var forward: Vector3 = (b - a).normalized()
	car.position = pos
	# El modelo mira a +Z: el coche "mira" hacia donde avanza.
	car.basis = Basis.looking_at(-forward, Vector3.UP)


func _check_hits() -> void:
	for body in hit_area.get_overlapping_bodies():
		if _hit_this_pass.has(body):
			continue
		var push: Vector3 = (body.global_position - car.global_position)
		push.y = 0.0
		var along: Vector3 = (car.global_basis.z).normalized()
		var side: Vector3 = push - along * push.dot(along)
		var dir: Vector3 = (along * 0.7 + side.normalized() * 0.7).normalized()
		if body is Player and (body as Player).is_local:
			_hit_this_pass.append(body)
			(body as Player).apply_knockback(dir * knockback_speed + Vector3.UP * 5.0)
			horn_audio.play()
		elif body is Package and multiplayer.is_server():
			_hit_this_pass.append(body)
			(body as Package).apply_damage(package_damage)


func _on_reset() -> void:
	_phase = -1
