class_name FallingDebris
extends Hazard
## Escombros que caen del cielo (v6): primero una sombra de aviso que crece y parpadea,
## luego cae un pedrusco. Al caer empuja a los jugadores cercanos y daña el paquete.
## El host decide dónde y cuándo (RPC); cada peer anima lo mismo.

const CHUNK_SCENES: Array[String] = [
	"res://assets/models/city/escombro_a.glb",
	"res://assets/models/city/escombro_b.glb",
	"res://assets/models/city/escombro_c.glb",
]
const CHUNK_RADIUS: Array[float] = [0.75, 1.0, 0.6]

## Zona (en local, centrada en el nodo) donde pueden caer: ancho X × largo Z.
@export var area_size: Vector2 = Vector2(10, 20)
@export var interval_min: float = 2.2
@export var interval_max: float = 4.5
@export var warning_time: float = 1.5
@export var fall_height: float = 18.0
@export var hit_radius: float = 1.9
@export var package_damage: float = 14.0
## Empujón a los jugadores alcanzados (m/s).
@export var knockback: float = 7.0
## Segundos que se queda el pedrusco en el suelo antes de hundirse.
@export var linger_time: float = 5.0
@export var enabled: bool = true

var _next: float = 1.5
var _rng := RandomNumberGenerator.new()
var _drops: Array[Dictionary] = []
var _shadow_material: StandardMaterial3D
var _dust_material: ParticleProcessMaterial
var _dust_mesh: SphereMesh

@onready var impact_audio: AudioStreamPlayer3D = $Audio/Impact
@onready var whistle_audio: AudioStreamPlayer3D = $Audio/Whistle


func _ready() -> void:
	super._ready()
	_rng.seed = hash(get_path())
	_next = _rng.randf_range(0.5, interval_max) + time_offset
	_shadow_material = StandardMaterial3D.new()
	_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_material.albedo_color = Color(0.05, 0.0, 0.0, 0.55)
	_shadow_material.no_depth_test = false
	_shadow_material.render_priority = 2
	_dust_material = ParticleProcessMaterial.new()
	_dust_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_dust_material.emission_sphere_radius = 0.6
	_dust_material.direction = Vector3.UP
	_dust_material.spread = 80.0
	_dust_material.initial_velocity_min = 1.5
	_dust_material.initial_velocity_max = 4.0
	_dust_material.gravity = Vector3(0, -1.5, 0)
	_dust_material.damping_min = 2.0
	_dust_material.damping_max = 3.0
	_dust_material.scale_min = 0.6
	_dust_material.scale_max = 1.4
	_dust_material.color = Color(0.62, 0.58, 0.52, 0.6)
	_dust_mesh = SphereMesh.new()
	_dust_mesh.radius = 0.45
	_dust_mesh.height = 0.9
	_dust_mesh.radial_segments = 8
	_dust_mesh.rings = 4
	var dust_mat := StandardMaterial3D.new()
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.vertex_color_use_as_albedo = true
	_dust_mesh.material = dust_mat


func _hazard_process(delta: float) -> void:
	if multiplayer.is_server() and enabled and GameManager.is_playing():
		_next -= delta
		if _next <= 0.0:
			_next = _rng.randf_range(interval_min, interval_max)
			_spawn_random()
	for i in range(_drops.size() - 1, -1, -1):
		if _update_drop(_drops[i], delta):
			_drops.remove_at(i)


## (Host) Elige un punto de la zona, busca el suelo y avisa a todos.
func _spawn_random() -> void:
	var local := Vector3(_rng.randf_range(-0.5, 0.5) * area_size.x, 0.0, _rng.randf_range(-0.5, 0.5) * area_size.y)
	drop_at(to_global(local), _rng.randi_range(0, CHUNK_SCENES.size() - 1))


## (Host) Hace caer un escombro sobre [param point] (busca el suelo debajo).
func drop_at(point: Vector3, kind: int = 0) -> void:
	if not multiplayer.is_server():
		return
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 30.0, point + Vector3.DOWN * 30.0, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	var ground: Vector3 = hit.position if not hit.is_empty() else point
	_rpc_drop.rpc(ground, kind, _rng.randf() * TAU)


@rpc("authority", "call_local", "reliable")
func _rpc_drop(ground: Vector3, kind: int, spin: float) -> void:
	var shadow := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 24
	shadow.mesh = disc
	shadow.material_override = _shadow_material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	shadow.global_position = ground + Vector3.UP * 0.04
	shadow.scale = Vector3.ONE * 0.2
	whistle_audio.global_position = ground + Vector3.UP * 8.0
	whistle_audio.play()
	_drops.append({"phase": 0, "t": 0.0, "ground": ground, "kind": kind, "spin": spin, "shadow": shadow, "body": null})


func _update_drop(drop: Dictionary, delta: float) -> bool:
	drop.t += delta
	var ground: Vector3 = drop.ground
	match drop.phase:
		0: # Aviso: la sombra crece y parpadea.
			var p: float = clampf(drop.t / warning_time, 0.0, 1.0)
			var shadow: MeshInstance3D = drop.shadow
			shadow.scale = Vector3(hit_radius, 1.0, hit_radius) * lerpf(0.2, 1.0, p)
			shadow.transparency = 0.15 + 0.35 * (0.5 + 0.5 * sin(drop.t * (8.0 + 20.0 * p)))
			if p >= 1.0:
				drop.phase = 1
				drop.t = 0.0
				drop.body = _make_chunk(drop.kind)
				(drop.body as Node3D).global_position = ground + Vector3.UP * fall_height
		1: # Cayendo (aceleración de la gravedad).
			var gravity: float = 9.8 * 1.6
			var fall: float = 0.5 * gravity * drop.t * drop.t
			var body: AnimatableBody3D = drop.body
			var radius: float = CHUNK_RADIUS[drop.kind]
			body.global_position = ground + Vector3.UP * maxf(fall_height - fall, radius * 0.55)
			body.rotation = Vector3(drop.spin * drop.t, drop.spin, drop.spin * 0.5 * drop.t)
			if fall >= fall_height - radius * 0.55:
				drop.phase = 2
				drop.t = 0.0
				(drop.shadow as Node).queue_free()
				_impact(ground, radius)
		2: # En el suelo un rato, luego se hunde y desaparece.
			if drop.t > linger_time:
				var body: AnimatableBody3D = drop.body
				body.global_position += Vector3.DOWN * delta * 0.8
				if drop.t > linger_time + 2.0:
					body.queue_free()
					return true
	return false


func _make_chunk(kind: int) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = CHUNK_RADIUS[kind] * 0.8
	shape.shape = sphere
	shape.position = Vector3.UP * CHUNK_RADIUS[kind] * 0.2
	body.add_child(shape)
	var model: Node3D = (load(CHUNK_SCENES[kind]) as PackedScene).instantiate()
	model.position = Vector3.DOWN * CHUNK_RADIUS[kind] * 0.55
	body.add_child(model)
	add_child(body)
	return body


func _impact(ground: Vector3, radius: float) -> void:
	impact_audio.global_position = ground
	impact_audio.play()
	shake_near(ground, 0.45, 14.0)
	var dust := GPUParticles3D.new()
	dust.amount = 16
	dust.lifetime = 1.4
	dust.one_shot = true
	dust.explosiveness = 0.95
	dust.process_material = _dust_material
	dust.draw_pass_1 = _dust_mesh
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)
	dust.global_position = ground + Vector3.UP * 0.4
	dust.emitting = true
	get_tree().create_timer(2.0, false).timeout.connect(dust.queue_free)
	# Jugador local alcanzado: empujón. Paquete (host): daño.
	var player: Player = GameManager.get_local_player()
	if player and not player.is_dead:
		var offset: Vector3 = player.global_position - ground
		offset.y = 0.0
		if offset.length() < hit_radius + radius * 0.5:
			var away: Vector3 = offset.normalized() if offset.length() > 0.05 else Vector3.FORWARD
			player.apply_knockback(away * knockback + Vector3.UP * 4.0)
	if multiplayer.is_server():
		for node in get_tree().get_nodes_in_group(&"packages"):
			var package := node as Package
			if package and not package.is_destroyed and package.global_position.distance_to(ground) < hit_radius + 0.6:
				package.apply_damage(package_damage)


func _on_reset() -> void:
	for drop in _drops:
		if is_instance_valid(drop.shadow):
			(drop.shadow as Node).queue_free()
		if drop.body and is_instance_valid(drop.body):
			(drop.body as Node).queue_free()
	_drops.clear()
	_next = 2.0
