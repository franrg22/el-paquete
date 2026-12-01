extends SceneTree
## Constructor del nivel 1, "La Ciudad · Tramo 1" (v6), y de los peligros reutilizables
## (scenes/hazards/). Usa los modelos de assets/models/city/ (tools/blender/build_city.py).
##
## Uso (desde la carpeta del proyecto, después de tools/build_scenes.gd):
##   godot --headless -s tools/build_city.gd
##
## RECORRIDO (y = altura). Delante = -Z al empezar.
##   A. Calle de la Estación (y 0, hacia -Z): coches abandonados en zigzag, escombros que
##      caen de las fachadas y un autobús volcado que obliga a ir por la acera hundida.
##   B. Giro a la derecha: Cuesta del Mercado (sube de 0 a 8 m hacia +X): coches desbocados
##      cuesta abajo y dos grietas que se abren de lado a lado.
##   C. Plaza Alta (y 8) con fuente; al fondo un barranco. Al cruzar la plaza, un edificio se
##      derrumba y queda tumbado como puente (a ras de la plaza).
##   D. Terraza y Puente de Hierro (y 8, hacia -X): el tramo central se ha caído; se cruza
##      en una plataforma que cuelga de una grúa y se balancea.
##   E. Callejones (bajan de 8 a 0 m en zigzag): más escombros y una rejilla que se hunde.
##   F. Punto de Relevo (y 0): el muelle de Envíos Rayo y la zona de entrega.
## Todo el camino es de rampas (sin escalones): se puede hacer también con la carretilla.

const CITY: String = "res://assets/models/city/"
const GRID_SHADER: String = "res://assets/shaders/prototype_grid.gdshader"
const LEVEL_SCENE: String = "res://scenes/levels/city_01.tscn"
const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_PROPS: int = 4
const LAYER_PACKAGE: int = 8
const ACTORS: int = LAYER_PLAYER | LAYER_PROPS | LAYER_PACKAGE
const ALWAYS := SceneReplicationConfig.REPLICATION_MODE_ALWAYS
const ON_CHANGE := SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE

## Tamaño de cada edificio: ancho (fachada), fondo y alto del cuerpo (sin tejado).
const BUILDINGS: Dictionary = {
	"edificio_ladrillo": Vector3(10, 15.6, 9), "edificio_crema": Vector3(12, 21.6, 10),
	"edificio_azul": Vector3(9, 18.6, 9), "edificio_ocre": Vector3(11, 24.6, 10),
	"edificio_oficinas": Vector3(12, 30.6, 11), "edificio_rosa": Vector3(8, 12.6, 8),
	"edificio_verde": Vector3(10, 18.6, 9), "edificio_esquina": Vector3(10, 21.6, 10),
}
const ROW_MODELS: Array[String] = ["edificio_ladrillo", "edificio_crema", "edificio_azul", "edificio_ocre",
	"edificio_verde", "edificio_rosa", "edificio_oficinas", "edificio_azul", "edificio_ladrillo", "edificio_verde"]
const CAR_COLORS: Array[Color] = [Color("8E939A"), Color("C23B30"), Color("3E6B48"), Color("E9E4D8"),
	Color("C9A23E"), Color("24324A"), Color("7A4A6A")]

var _owner: Node
var _mats: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _row_index: int = 0


func _initialize() -> void:
	_rng.seed = 2026
	_build_materials()
	_build_hazard_scenes()
	_build_victory_screen()
	_build_city()
	print("build_city: OK")
	quit()


#region Utilidades

func _add(parent: Node, child: Node, child_name: String = "") -> Node:
	if child_name != "":
		child.name = child_name
	parent.add_child(child)
	child.owner = _owner
	return child


func _save(scene_root: Node, path: String) -> void:
	var packed := PackedScene.new()
	var err: Error = packed.pack(scene_root)
	assert(err == OK, "No se pudo empaquetar " + path)
	err = ResourceSaver.save(packed, path)
	assert(err == OK, "No se pudo guardar " + path)
	print("  guardado ", path)
	scene_root.free()


func _model(parent: Node, model_name: String, pos: Vector3, yaw_deg: float = 0.0, node_name: String = "") -> Node3D:
	var m: Node3D = (load(CITY + model_name + ".glb") as PackedScene).instantiate()
	m.position = pos
	m.rotation_degrees = Vector3(0, yaw_deg, 0)
	return _add(parent, m, node_name if node_name != "" else model_name.capitalize().replace(" ", ""))


func _grid_mat(file_name: String, base: Color, line: Color, grid: float, sub: float = 0.3, checker: float = 0.06) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(GRID_SHADER)
	mat.set_shader_parameter("base_color", base)
	mat.set_shader_parameter("line_color", line)
	mat.set_shader_parameter("grid_size", grid)
	mat.set_shader_parameter("sub_grid_strength", sub)
	mat.set_shader_parameter("checker_strength", checker)
	var path: String = "res://assets/materials/city/%s.tres" % file_name
	ResourceSaver.save(mat, path)
	return load(path)


func _flat_mat(file_name: String, color: Color, roughness: float = 0.85, emission: float = 0.0, alpha: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	if alpha:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var path: String = "res://assets/materials/city/%s.tres" % file_name
	ResourceSaver.save(mat, path)
	return load(path)


func _build_materials() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/materials/city")
	_mats.asphalt = _grid_mat("asfalto", Color(0.24, 0.24, 0.27), Color(0.2, 0.2, 0.23), 2.0, 0.12, 0.03)
	_mats.sidewalk = _grid_mat("acera", Color(0.64, 0.62, 0.58), Color(0.5, 0.48, 0.45), 1.0, 0.0, 0.05)
	_mats.plaza = _grid_mat("plaza", Color(0.72, 0.66, 0.57), Color(0.58, 0.52, 0.44), 1.5, 0.25, 0.08)
	_mats.cobble = _grid_mat("adoquin", Color(0.45, 0.42, 0.38), Color(0.34, 0.31, 0.28), 0.5, 0.0, 0.1)
	_mats.cliff = _grid_mat("barranco", Color(0.33, 0.3, 0.28), Color(0.25, 0.22, 0.2), 2.5, 0.3, 0.1)
	_mats.deck = _grid_mat("tablero_puente", Color(0.36, 0.38, 0.42), Color(0.27, 0.29, 0.32), 2.0, 0.3, 0.05)
	_mats.concrete = _grid_mat("hormigon", Color(0.55, 0.53, 0.5), Color(0.45, 0.43, 0.4), 2.0, 0.2, 0.05)
	_mats.yard = _grid_mat("patio", Color(0.5, 0.5, 0.48), Color(0.4, 0.4, 0.38), 3.0, 0.2, 0.04)
	_mats.dark = _flat_mat("oscuridad", Color(0.07, 0.06, 0.06), 1.0)
	_mats.line_white = _flat_mat("linea_blanca", Color(0.88, 0.86, 0.8), 0.8)
	_mats.line_yellow = _flat_mat("linea_amarilla", Color(0.9, 0.72, 0.2), 0.8)
	_mats.curb = _flat_mat("bordillo", Color(0.78, 0.76, 0.71), 0.85)
	_mats.warning = _flat_mat("aviso_peligro", Color(0.95, 0.75, 0.1, 0.55), 0.5, 0.6, true)
	_mats.warning_red = _flat_mat("aviso_rojo", Color(0.9, 0.15, 0.08, 0.5), 0.5, 0.8, true)
	_mats.delivery = _flat_mat("zona_entrega", Color(1.0, 0.8, 0.2, 0.35), 0.5, 1.2, true)
	_mats.chain = _flat_mat("cadena", Color(0.25, 0.26, 0.28), 0.4)
	_mats.ember = _flat_mat("brasa", Color(1.0, 0.45, 0.1), 0.6, 3.0)


func _box_mesh(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _mesh(parent: Node, node_name: String, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	return _add(parent, mi, node_name)


## Bloque de terreno (con colisión) dado por sus esquinas mínimas y máximas.
func _ground(parent: Node, node_name: String, from: Vector3, to: Vector3, mat: Material) -> StaticBody3D:
	var size: Vector3 = (to - from).abs()
	var center: Vector3 = (from + to) * 0.5
	var body := StaticBody3D.new()
	body.position = center
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	_add(parent, body, node_name)
	_mesh(body, "Mesh", _box_mesh(size), Vector3.ZERO, mat)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	_add(body, col, "Collision")
	return body


## Base (Basis) de una superficie inclinada que va de [param start] a [param end].
func _slope_basis(start: Vector3, end: Vector3) -> Basis:
	var dir: Vector3 = (end - start).normalized()
	var side: Vector3 = Vector3(dir.x, 0, dir.z).normalized().cross(Vector3.UP).normalized()
	var up: Vector3 = side.cross(dir).normalized()
	return Basis(side, up, dir)


## Rampa (con colisión): su cara de arriba va de [param start] a [param end] (centro de la cara).
func _ramp(parent: Node, node_name: String, start: Vector3, end: Vector3, width: float, thickness: float, mat: Material) -> StaticBody3D:
	var basis: Basis = _slope_basis(start, end)
	var length: float = start.distance_to(end)
	var body := StaticBody3D.new()
	body.transform = Transform3D(basis, (start + end) * 0.5 - basis.y * thickness * 0.5)
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	_add(parent, body, node_name)
	_mesh(body, "Mesh", _box_mesh(Vector3(width, thickness, length)), Vector3.ZERO, mat)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, thickness, length)
	col.shape = shape
	_add(body, col, "Collision")
	return body


## Pared invisible (para no salirse del recorrido por donde no se debe).
func _wall(parent: Node, node_name: String, from: Vector3, to: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = (from + to) * 0.5
	body.collision_layer = LAYER_WORLD
	_add(parent, body, node_name)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = (to - from).abs()
	col.shape = shape
	_add(body, col, "Collision")


## Modelo con una caja de colisión (coches, quioscos…). [param size] = caja (ancho, alto, largo).
func _solid(parent: Node, model_name: String, pos: Vector3, yaw_deg: float, size: Vector3, node_name: String = "", color: Variant = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = Vector3(0, yaw_deg, 0)
	body.collision_layer = LAYER_WORLD
	_add(parent, body, node_name if node_name != "" else model_name.capitalize().replace(" ", ""))
	var m: Node3D = (load(CITY + model_name + ".glb") as PackedScene).instantiate()
	_add(body, m, "Model")
	if color != null:
		_tint(m, "Carroceria", color)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = Vector3(0, size.y * 0.5, 0)
	_add(body, col, "Collision")
	return body


## Pinta un material concreto de un modelo importado (p. ej. la carrocería de un coche).
func _tint(model: Node, material_name: String, color: Color) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat and mat.resource_name == material_name:
				var tinted := mat.duplicate() as StandardMaterial3D
				tinted.albedo_color = color
				mi.set_surface_override_material(s, tinted)


func _car(parent: Node, model: String, pos: Vector3, yaw: float, node_name: String) -> void:
	var size := Vector3(1.9, 1.5, 4.4) if model.begins_with("coche_berlina") else Vector3(1.8, 1.5, 3.8)
	_solid(parent, model, pos, yaw, size, node_name, CAR_COLORS[_rng.randi_range(0, CAR_COLORS.size() - 1)])


## Edificio con colisión. [param front] = punto del borde de la calle (centro de la fachada)
## y [param facing] = hacia dónde mira la fachada.
func _building(parent: Node, model_name: String, front: Vector3, facing: Vector3, node_name: String, width_scale: float = 1.0) -> Vector3:
	var dims: Vector3 = BUILDINGS[model_name]
	dims.x *= width_scale
	var yaw: float = rad_to_deg(atan2(facing.x, facing.z))
	var center: Vector3 = front - facing * dims.z * 0.5
	var body := StaticBody3D.new()
	body.position = center
	body.rotation_degrees = Vector3(0, yaw, 0)
	body.collision_layer = LAYER_WORLD
	_add(parent, body, node_name)
	var m: Node3D = (load(CITY + model_name + ".glb") as PackedScene).instantiate()
	m.scale = Vector3(width_scale, 1.0, 1.0)
	_add(body, m, "Model")
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(dims.x, dims.y, dims.z)
	col.shape = shape
	col.position = Vector3(0, dims.y * 0.5, 0)
	_add(body, col, "Collision")
	return dims


## Fila de edificios con la fachada a lo largo de [param from] → [param to] (a ras de calle),
## mirando hacia [param facing]. La base de cada uno está en [param base_y] (o la función).
func _row(parent: Node, prefix: String, from: Vector3, to: Vector3, facing: Vector3, base_y: Callable = Callable()) -> void:
	var dir: Vector3 = (to - from)
	var total: float = dir.length()
	dir = dir.normalized()
	var pos: float = 0.0
	var n: int = 0
	while pos < total - 1.0:
		var model: String = ROW_MODELS[_row_index % ROW_MODELS.size()]
		_row_index += 1
		var width: float = (BUILDINGS[model] as Vector3).x
		# El último se estrecha para no pasarse del final de la fila (no invade calles ni plazas).
		var width_scale: float = minf(1.0, (total - pos) / width)
		width *= width_scale
		var front: Vector3 = from + dir * (pos + width * 0.5)
		if base_y.is_valid():
			front.y = base_y.call(front)
		_building(parent, model, front, facing, "%s%02d" % [prefix, n], width_scale)
		pos += width
		n += 1


## MultiplayerSynchronizer hijo que replica las propiedades [ruta, modo] de su padre.
func _synchronizer(parent: Node, properties: Array, interval: float = 0.0) -> MultiplayerSynchronizer:
	var sync := MultiplayerSynchronizer.new()
	var config := SceneReplicationConfig.new()
	for item: Array in properties:
		var path := NodePath(item[0])
		config.add_property(path)
		config.property_set_spawn(path, false)
		config.property_set_replication_mode(path, item[1])
	sync.replication_config = config
	sync.root_path = NodePath("..")
	sync.replication_interval = interval
	return _add(parent, sync, "Sync")


func _audio(parent: Node, node_name: String, file: String, volume_db: float = 0.0, unit_size: float = 12.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = load("res://assets/audio/sfx/" + file)
	p.volume_db = volume_db
	p.unit_size = unit_size
	p.max_polyphony = 3
	return _add(parent, p, node_name)


func _area(parent: Node, node_name: String, size: Vector3, pos: Vector3, mask: int) -> Area3D:
	var area := Area3D.new()
	area.position = pos
	area.collision_layer = 0
	area.collision_mask = mask
	area.monitorable = false
	_add(parent, area, node_name)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	_add(area, col, "Shape")
	return area


func _label(parent: Node, node_name: String, text: String, pos: Vector3, size: int = 56, color: Color = Color(1, 0.95, 0.85)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.font_size = size
	l.outline_size = int(size * 0.2)
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.modulate = color
	l.outline_modulate = Color(0.06, 0.05, 0.05)
	return _add(parent, l, node_name)


func _dust_particles(parent: Node, node_name: String, pos: Vector3, extents: Vector3, amount: int, one_shot: bool) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extents
	pm.direction = Vector3.UP
	pm.spread = 60.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 3.0
	pm.gravity = Vector3(0, -0.8, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.scale_min = 0.8
	pm.scale_max = 2.0
	pm.color = Color(0.62, 0.57, 0.5, 0.55)
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 8
	puff.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	puff.material = mat
	var gp := GPUParticles3D.new()
	gp.amount = amount
	gp.lifetime = 1.8
	gp.one_shot = one_shot
	gp.explosiveness = 0.9 if one_shot else 0.0
	gp.emitting = false
	gp.process_material = pm
	gp.draw_pass_1 = puff
	gp.position = pos
	gp.visibility_aabb = AABB(-extents - Vector3(4, 2, 4), extents * 2.0 + Vector3(8, 10, 8))
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return _add(parent, gp, node_name)

#endregion


#region Peligros reutilizables (scenes/hazards/)

func _build_hazard_scenes() -> void:
	_build_sinking_floor(2, 6, "res://scenes/hazards/sinking_floor_2x6.tscn")
	_build_sinking_floor(3, 2, "res://scenes/hazards/sinking_floor_3x2.tscn")
	_build_falling_debris()
	_build_crack(12.0, 3.0)
	_build_swinging_platform()
	_build_runaway_car()
	_build_collapsing_building()
	_build_delivery_zone()


## Losas de 2 × 2 m: [param cols] a lo ancho (X) y [param rows] a lo largo (Z), centradas.
## Debajo no hay nada (el sótano): se pone un foso de paredes oscuras.
func _build_sinking_floor(cols: int, rows: int, path: String) -> void:
	var scene_root := Node3D.new()
	scene_root.name = "SinkingFloor"
	scene_root.set_script(load("res://scripts/hazards/sinking_floor.gd"))
	_owner = scene_root
	var tiles: Node3D = _add(scene_root, Node3D.new(), "Tiles")
	var w: float = cols * 2.0
	var l: float = rows * 2.0
	for i in cols:
		for j in rows:
			var tile := AnimatableBody3D.new()
			tile.sync_to_physics = true
			tile.collision_layer = LAYER_WORLD
			tile.position = Vector3(-w * 0.5 + 1.0 + i * 2.0, 0, -l * 0.5 + 1.0 + j * 2.0)
			_add(tiles, tile, "Tile%d_%d" % [i, j])
			var col := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(1.98, 0.3, 1.98)
			col.shape = shape
			col.position = Vector3(0, -0.15, 0)
			_add(tile, col, "Collision")
			var m: Node3D = (load(CITY + "losa.glb") as PackedScene).instantiate()
			_add(tile, m, "Model")
			var sensor := _area(tile, "Sensor", Vector3(1.9, 1.2, 1.9), Vector3(0, 0.6, 0), ACTORS)
			sensor.monitoring = true
	# Foso oscuro debajo (6 m) para que se vea el agujero.
	var pit: Node3D = _add(scene_root, Node3D.new(), "Pit")
	_mesh(pit, "WallL", _box_mesh(Vector3(0.3, 6, l)), Vector3(-w * 0.5 - 0.15, -3.3, 0), _mats.cliff)
	_mesh(pit, "WallR", _box_mesh(Vector3(0.3, 6, l)), Vector3(w * 0.5 + 0.15, -3.3, 0), _mats.cliff)
	_mesh(pit, "WallF", _box_mesh(Vector3(w, 6, 0.3)), Vector3(0, -3.3, -l * 0.5 - 0.15), _mats.cliff)
	_mesh(pit, "WallB", _box_mesh(Vector3(w, 6, 0.3)), Vector3(0, -3.3, l * 0.5 + 0.15), _mats.cliff)
	var audio: Node3D = _add(scene_root, Node3D.new(), "Audio")
	_audio(audio, "Crack", "tile_crack.wav", 0.0)
	_audio(audio, "Fall", "tile_fall.wav", 0.0)
	_synchronizer(scene_root, [[".:net_time", ALWAYS]], 0.25)
	_save(scene_root, path)


func _build_falling_debris() -> void:
	var scene_root := Node3D.new()
	scene_root.name = "FallingDebris"
	scene_root.set_script(load("res://scripts/hazards/falling_debris.gd"))
	_owner = scene_root
	var audio: Node3D = _add(scene_root, Node3D.new(), "Audio")
	_audio(audio, "Impact", "debris_impact.wav", 2.0, 18.0)
	_audio(audio, "Whistle", "debris_whistle.wav", -4.0, 14.0)
	_synchronizer(scene_root, [[".:net_time", ALWAYS]], 0.5)
	_save(scene_root, "res://scenes/hazards/falling_debris.tscn")


## Grieta: dos losas de calle ([param width] × [param length]/2) con bisagra en sus bordes
## exteriores (eje X local). Debajo, un foso con zona de muerte.
func _build_crack(width: float, length: float) -> void:
	var scene_root := Node3D.new()
	scene_root.name = "StreetCrack"
	scene_root.set_script(load("res://scripts/hazards/street_crack.gd"))
	_owner = scene_root
	var half: float = length * 0.5
	for side: int in [-1, 1]:
		# La bisagra ES el cuerpo físico: un AnimatableBody3D solo arrastra su colisión
		# cuando se mueve él mismo, no cuando gira su padre.
		var slab := AnimatableBody3D.new()
		slab.sync_to_physics = true
		slab.collision_layer = LAYER_WORLD
		slab.position = Vector3(0, 0, side * half)
		_add(scene_root, slab, "HingeA" if side < 0 else "HingeB")
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(width, 0.6, half - 0.02)
		col.shape = shape
		col.position = Vector3(0, -0.3, -side * (half * 0.5 + 0.01))
		_add(slab, col, "Collision")
		_mesh(slab, "Mesh", _box_mesh(Vector3(width, 0.6, half - 0.02)), col.position, _mats.asphalt)
		# Línea discontinua del centro de la calzada sobre la losa.
		_mesh(slab, "Line", _box_mesh(Vector3(0.18, 0.02, half - 0.3)), Vector3(0, 0.005, col.position.z), _mats.line_white)
		# Borde roto (grieta) visible.
		_mesh(slab, "Edge", _box_mesh(Vector3(width, 0.62, 0.08)), Vector3(0, -0.3, -side * (half - 0.05)), _mats.dark)
	var pit: Node3D = _add(scene_root, Node3D.new(), "Pit")
	_mesh(pit, "WallL", _box_mesh(Vector3(0.4, 7, length)), Vector3(-width * 0.5 - 0.2, -3.8, 0), _mats.cliff)
	_mesh(pit, "WallR", _box_mesh(Vector3(0.4, 7, length)), Vector3(width * 0.5 + 0.2, -3.8, 0), _mats.cliff)
	_mesh(pit, "Floor", _box_mesh(Vector3(width, 0.3, length)), Vector3(0, -7.0, 0), _mats.dark)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.4, 0.12)
	light.light_energy = 2.5
	light.omni_range = 7.0
	light.position = Vector3(0, -5.5, 0)
	_add(pit, light, "Glow")
	var death := _area(scene_root, "Death", Vector3(width, 2.0, length), Vector3(0, -5.5, 0), ACTORS)
	death.set_script(load("res://scripts/hazards/death_zone.gd"))
	_dust_particles(scene_root, "Dust", Vector3(0, 0.1, 0), Vector3(width * 0.5, 0.1, 0.4), 30, false)
	var audio: Node3D = _add(scene_root, Node3D.new(), "Audio")
	_audio(audio, "Warn", "crack_warn.wav", 0.0, 16.0)
	_audio(audio, "Open", "crack_open.wav", 2.0, 18.0)
	_synchronizer(scene_root, [[".:net_time", ALWAYS]], 0.25)
	_save(scene_root, "res://scenes/hazards/street_crack.tscn")


## Plataforma colgante: el origen es el gancho; la plataforma (4 × 5 m) cuelga y se balancea en X.
func _build_swinging_platform() -> void:
	var scene_root := Node3D.new()
	scene_root.name = "SwingingPlatform"
	scene_root.set_script(load("res://scripts/hazards/swinging_platform.gd"))
	_owner = scene_root
	var platform := AnimatableBody3D.new()
	platform.sync_to_physics = true
	platform.collision_layer = LAYER_WORLD
	platform.position = Vector3(0, -9, 0)
	_add(scene_root, platform, "Platform")
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.0, 0.3, 5.0)
	col.shape = shape
	col.position = Vector3(0, -0.15, 0)
	_add(platform, col, "Collision")
	for side: int in [-1, 1]:  # barandillas bajas a los lados (no a la entrada/salida)
		var rail := CollisionShape3D.new()
		var rail_shape := BoxShape3D.new()
		rail_shape.size = Vector3(4.0, 0.6, 0.15)
		rail.shape = rail_shape
		rail.position = Vector3(0, 0.3, side * 2.43)
		_add(platform, rail, "Rail%s" % ("A" if side < 0 else "B"))
		_mesh(platform, "RailMesh%s" % ("A" if side < 0 else "B"), _box_mesh(Vector3(4.0, 0.08, 0.08)), Vector3(0, 0.6, side * 2.43), _mats.line_yellow)
		for k in 5:
			_mesh(platform, "Post%s%d" % ["A" if side < 0 else "B", k], _box_mesh(Vector3(0.06, 0.6, 0.06)), Vector3(-1.9 + k * 0.95, 0.3, side * 2.43), _mats.chain)
	var model: Node3D = (load(CITY + "plataforma.glb") as PackedScene).instantiate()
	model.scale = Vector3(1.0, 1.0, 1.25)
	_add(platform, model, "Model")
	_audio(platform, "Creak", "chain_creak.wav", -4.0, 14.0)
	var chains: Node3D = _add(scene_root, Node3D.new(), "Chains")
	var chain_mesh := CylinderMesh.new()
	chain_mesh.top_radius = 0.04
	chain_mesh.bottom_radius = 0.04
	chain_mesh.height = 1.0
	chain_mesh.radial_segments = 6
	for x in [-1.8, 1.8]:
		for z in [-2.3, 2.3]:
			var chain := MeshInstance3D.new()
			chain.mesh = chain_mesh
			chain.material_override = _mats.chain
			chain.set_meta(&"corner", Vector3(x, 0.3, z))
			_add(chains, chain, "Chain%d%d" % [int(x > 0), int(z > 0)])
	var hook := MeshInstance3D.new()
	var hook_mesh := SphereMesh.new()
	hook_mesh.radius = 0.35
	hook_mesh.height = 0.7
	hook.mesh = hook_mesh
	hook.material_override = _mats.chain
	_add(scene_root, hook, "Hook")
	_synchronizer(scene_root, [[".:net_time", ALWAYS]], 0.25)
	_save(scene_root, "res://scenes/hazards/swinging_platform.tscn")


func _build_runaway_car() -> void:
	var scene_root := Node3D.new()
	scene_root.name = "RunawayCar"
	scene_root.set_script(load("res://scripts/hazards/runaway_car.gd"))
	_owner = scene_root
	var car := AnimatableBody3D.new()
	car.sync_to_physics = true
	car.collision_layer = LAYER_WORLD
	_add(scene_root, car, "Car")
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.9, 1.4, 4.4)
	col.shape = shape
	col.position = Vector3(0, 0.75, 0)
	_add(car, col, "Collision")
	var model: Node3D = (load(CITY + "coche_berlina_roto.glb") as PackedScene).instantiate()
	_add(car, model, "Model")
	_area(car, "HitArea", Vector3(2.6, 1.8, 5.2), Vector3(0, 0.9, 0), LAYER_PLAYER | LAYER_PACKAGE).monitoring = true
	var lights: Node3D = _add(car, Node3D.new(), "Lights")
	for x in [-0.6, 0.6]:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.92, 0.7)
		l.light_energy = 6.0
		l.spot_range = 18.0
		l.spot_angle = 28.0
		l.position = Vector3(x, 0.75, 2.3)
		l.rotation_degrees = Vector3(-8, 180, 0)
		_add(lights, l, "Light%d" % int(x > 0))
	_audio(car, "Horn", "car_horn.wav", 2.0, 24.0)
	_audio(car, "Engine", "car_engine.wav", -2.0, 16.0)
	_audio(scene_root, "Crash", "car_crash.wav", 2.0, 20.0)
	_synchronizer(scene_root, [[".:net_time", ALWAYS]], 0.25)
	_save(scene_root, "res://scenes/hazards/runaway_car.tscn")


## Edificio que cae. Origen = bisagra (borde delantero de la base). De pie ocupa
## x ±2.5, z -5..0, y 0..21; al caer (hacia +Z) queda tumbado en z 0..21, y 0..5.
## La zona de aviso/aplastamiento y el disparador están colocados para La Ciudad.
func _build_collapsing_building() -> void:
	var scene_root := Node3D.new()
	scene_root.name = "CollapsingBuilding"
	scene_root.set_script(load("res://scripts/hazards/collapsing_building.gd"))
	_owner = scene_root
	# El pivote ES el cuerpo físico (ver _build_crack): gira sobre la base del edificio.
	var body := AnimatableBody3D.new()
	body.sync_to_physics = true
	body.collision_layer = LAYER_WORLD
	_add(scene_root, body, "Pivot")
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(5.0, 21.0, 5.0)
	col.shape = shape
	col.position = Vector3(0, 10.5, -2.5)
	_add(body, col, "Collision")
	var model: Node3D = (load(CITY + "edificio_cae.glb") as PackedScene).instantiate()
	model.position = Vector3(0, 0, -2.5)
	_add(body, model, "Model")
	# Cartel en la fachada (cae con el edificio): para que se distinga de los de detrás.
	var sign := Label3D.new()
	sign.text = "⚠ PELIGRO\nDE DERRUMBE"
	sign.font_size = 120
	sign.outline_size = 22
	sign.pixel_size = 0.01
	sign.modulate = Color(1.0, 0.82, 0.15)
	sign.outline_modulate = Color(0.45, 0.05, 0.02)
	sign.position = Vector3(0, 7.5, 0.08)
	_add(body, sign, "DangerSign")
	for k in 2:
		var tape := MeshInstance3D.new()
		tape.mesh = _box_mesh(Vector3(5.3, 0.35, 0.05))
		tape.material_override = _mats.warning
		tape.position = Vector3(0, 4.2 + k * 6.2, 0.06)
		tape.rotation_degrees = Vector3(0, 0, 7.0 if k == 0 else -6.0)
		_add(body, tape, "Tape%d" % k)
	# Escombros que rellenan el hueco de la base cuando cae (a ras: y 0..5 local).
	var rubble := StaticBody3D.new()
	rubble.collision_layer = LAYER_WORLD
	rubble.position = Vector3(0, 2.5, -2.5)
	_add(scene_root, rubble, "RubbleFill")
	var rcol := CollisionShape3D.new()
	var rshape := BoxShape3D.new()
	rshape.size = Vector3(5.0, 5.0, 5.0)
	rcol.shape = rshape
	_add(rubble, rcol, "Collision")
	_mesh(rubble, "Fill", _box_mesh(Vector3(5.0, 5.0, 5.0)), Vector3.ZERO, _mats.concrete)
	var pile: Node3D = (load(CITY + "pila_escombros.glb") as PackedScene).instantiate()
	pile.position = Vector3(0, 2.4, 0)
	pile.scale = Vector3(1.1, 0.35, 1.4)
	_add(rubble, pile, "Pile")
	# Aviso en el suelo de la plaza (donde cae la parte alta): franjas rojas y amarillas.
	var marks: Node3D = _add(scene_root, Node3D.new(), "WarningMarks")
	for k in 8:
		_mesh(marks, "Stripe%d" % k, _box_mesh(Vector3(6.0, 0.04, 0.45)), Vector3(0, 5.03, 14.5 + k * 0.9), _mats.warning_red if k % 2 == 0 else _mats.warning)
	var warn := _label(marks, "Warn", "¡CUIDADO! ¡SE CAE!", Vector3(0, 8.0, 17.0), 96, Color(1.0, 0.35, 0.2))
	warn.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_area(scene_root, "CrushZone", Vector3(6.5, 4.0, 9.0), Vector3(0, 7.0, 17.5), ACTORS).monitoring = true
	_area(scene_root, "Trigger", Vector3(24.0, 4.0, 16.0), Vector3(2.0, 7.0, 33.0), LAYER_PLAYER).monitoring = true
	_dust_particles(scene_root, "Dust", Vector3(0, 5.5, 11.0), Vector3(3.5, 0.5, 11.0), 60, true)
	var audio: Node3D = _add(scene_root, Node3D.new(), "Audio")
	var creak := _audio(audio, "Creak", "building_creak.wav", 4.0, 40.0)
	creak.position = Vector3(0, 12, -2.5)
	var crash := _audio(audio, "Crash", "building_crash.wav", 6.0, 50.0)
	crash.position = Vector3(0, 3, 12)
	_synchronizer(scene_root, [[".:net_time", ALWAYS], [".:fallen", ON_CHANGE]], 0.5)
	_save(scene_root, "res://scenes/hazards/collapsing_building.tscn")


func _build_delivery_zone() -> void:
	var scene_root := Area3D.new()
	scene_root.name = "DeliveryZone"
	scene_root.set_script(load("res://scripts/levels/delivery_zone.gd"))
	scene_root.collision_layer = 0
	scene_root.collision_mask = LAYER_PACKAGE
	scene_root.monitorable = false
	_owner = scene_root
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(7.0, 3.0, 6.0)
	col.shape = shape
	col.position = Vector3(0, 1.5, 0)
	_add(scene_root, col, "Shape")
	_mesh(scene_root, "Floor", _box_mesh(Vector3(7.0, 0.04, 6.0)), Vector3(0, 0.03, 0), _mats.delivery)
	for k in 6:
		_mesh(scene_root, "Stripe%d" % k, _box_mesh(Vector3(0.25, 0.05, 6.0)), Vector3(-3.2 + k * 1.28, 0.04, 0), _mats.line_yellow)
	var beacon: Node3D = _add(scene_root, Node3D.new(), "Beacon")
	beacon.position = Vector3(0, 2.6, 0)
	var box_icon := _mesh(beacon, "Icon", _box_mesh(Vector3(0.8, 0.8, 0.8)), Vector3.ZERO, _mats.delivery)
	box_icon.rotation_degrees = Vector3(35, 0, 35)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.3)
	light.light_energy = 3.0
	light.omni_range = 8.0
	light.position = Vector3(0, 1.5, 0)
	_add(scene_root, light, "Glow")
	_label(scene_root, "Label", "ENTREGA AQUÍ", Vector3(0, 4.0, 0), 72, Color(1.0, 0.85, 0.3))
	_save(scene_root, "res://scenes/levels/delivery_zone.tscn")

#endregion


#region Pantalla de tramo completado

func _style(color: Color, radius: int, border: Color = Color.TRANSPARENT, border_width: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	if border_width > 0:
		sb.border_color = border
		sb.set_border_width_all(border_width)
	return sb


func _ui_label(parent: Node, node_name: String, text: String, size: int, color: Color, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	if outline > 0:
		l.add_theme_constant_override(&"outline_size", outline)
		l.add_theme_color_override(&"font_outline_color", Color(0.06, 0.06, 0.08))
	return _add(parent, l, node_name)


func _build_victory_screen() -> void:
	var scene_root := CanvasLayer.new()
	scene_root.name = "VictoryScreen"
	scene_root.layer = 10
	scene_root.set_script(load("res://scripts/ui/victory_screen.gd"))
	_owner = scene_root
	var overlay := ColorRect.new()
	overlay.color = Color(0.03, 0.05, 0.03, 0.65)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_add(scene_root, overlay, "Overlay")
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_add(scene_root, center, "Center")
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(640, 0)
	var paper := _style(Color(0.96, 0.93, 0.85), 6, Color(0.55, 0.45, 0.3), 2)
	paper.set_content_margin_all(34)
	paper.shadow_color = Color(0, 0, 0, 0.5)
	paper.shadow_size = 18
	card.add_theme_stylebox_override(&"panel", paper)
	card.unique_name_in_owner = true
	_add(center, card, "Card")
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 12)
	_add(card, vbox, "VBox")
	var header := _ui_label(vbox, "Header", "ENVÍOS RAYO S.L. · Albarán de entrega", 16, Color(0.35, 0.3, 0.25))
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title := _ui_label(vbox, "Title", "¡TRAMO COMPLETADO!", 64, Color(0.16, 0.5, 0.25), 8)
	title.add_theme_color_override(&"font_outline_color", Color(0.06, 0.2, 0.1))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var level_name := _ui_label(vbox, "LevelName", "La Ciudad · Tramo 1", 22, Color(0.2, 0.18, 0.16))
	level_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_name.unique_name_in_owner = true
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 30)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_add(vbox, grid, "Stats")
	_ui_label(grid, "TimeCaption", "Tiempo", 24, Color(0.35, 0.3, 0.25))
	_ui_label(grid, "TimeValue", "0:00", 24, Color(0.1, 0.1, 0.1)).unique_name_in_owner = true
	_ui_label(grid, "IntegrityCaption", "Estado del paquete", 24, Color(0.35, 0.3, 0.25))
	_ui_label(grid, "IntegrityValue", "100 %", 24, Color(0.1, 0.1, 0.1)).unique_name_in_owner = true
	var verdict := _ui_label(vbox, "Verdict", "", 19, Color(0.3, 0.27, 0.24))
	verdict.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	verdict.autowrap_mode = TextServer.AUTOWRAP_WORD
	verdict.unique_name_in_owner = true
	var stamp := _ui_label(vbox, "Stamp", "✔ ENTREGADO", 40, Color(0.75, 0.12, 0.08), 6)
	stamp.add_theme_color_override(&"font_outline_color", Color(0.4, 0.05, 0.03))
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stamp.rotation_degrees = -6.0
	stamp.unique_name_in_owner = true
	var button := Button.new()
	button.text = "Repetir tramo   [Espacio / A]"
	button.add_theme_font_size_override(&"font_size", 22)
	button.custom_minimum_size = Vector2(0, 54)
	button.add_theme_stylebox_override(&"normal", _style(Color(0.13, 0.17, 0.32), 8))
	button.add_theme_stylebox_override(&"hover", _style(Color(0.2, 0.26, 0.46), 8))
	button.add_theme_stylebox_override(&"pressed", _style(Color(0.08, 0.1, 0.2), 8))
	button.add_theme_stylebox_override(&"focus", _style(Color(0, 0, 0, 0), 8, Color(1.0, 0.78, 0.14), 3))
	button.add_theme_color_override(&"font_color", Color(1.0, 0.85, 0.3))
	button.add_theme_color_override(&"font_hover_color", Color(1.0, 0.92, 0.5))
	button.unique_name_in_owner = true
	_add(vbox, button, "RestartButton")
	var exit := Button.new()
	exit.text = "Salir al menú"
	exit.flat = true
	exit.add_theme_font_size_override(&"font_size", 17)
	exit.add_theme_color_override(&"font_color", Color(0.35, 0.3, 0.25))
	exit.unique_name_in_owner = true
	_add(vbox, exit, "ExitButton")
	var fanfare := AudioStreamPlayer.new()
	fanfare.stream = load("res://assets/audio/sfx/fanfare.wav")
	_add(scene_root, fanfare, "Fanfare")
	_save(scene_root, "res://scenes/ui/victory_screen.tscn")

#endregion


#region La Ciudad · Tramo 1

## Altura de la Cuesta del Mercado en función de x (sube de 0 a 8 m entre x 14 y 62).
func _hill_y(x: float) -> float:
	return clampf((x - 14.0) / 48.0, 0.0, 1.0) * 8.0


func _build_city() -> void:
	var scene_root := Node3D.new()
	scene_root.name = "City01"
	scene_root.set_script(load("res://scripts/levels/level.gd"))
	scene_root.set("level_title", "La Ciudad")
	scene_root.set("level_subtitle", "Tramo 1 · De la estación al Punto de Relevo")
	scene_root.set("tremor_interval_min", 14.0)
	scene_root.set("tremor_interval_max", 26.0)
	_owner = scene_root

	_build_environment(scene_root)
	var geo: Node3D = _add(scene_root, Node3D.new(), "Geometry")
	var bld: Node3D = _add(scene_root, Node3D.new(), "Buildings")
	var props: Node3D = _add(scene_root, Node3D.new(), "Props")
	var hazards: Node3D = _add(scene_root, Node3D.new(), "Hazards")
	var labels: Node3D = _add(scene_root, Node3D.new(), "Signs")

	_section_a(geo, bld, props, hazards, labels)
	_section_b(geo, bld, props, hazards, labels)
	_section_c(geo, bld, props, hazards, labels)
	_section_d(geo, bld, props, hazards, labels)
	_section_e(geo, bld, props, hazards, labels)
	_section_f(scene_root, geo, bld, props, labels)
	_skyline(scene_root)
	_level_skeleton(scene_root)
	_save(scene_root, LEVEL_SCENE)


## Lo que lleva todo nivel: salida, jugadores, paquete, carretilla, vacío, HUD, reloj.
func _level_skeleton(scene_root: Node3D) -> void:
	var spawns: Node3D = _add(scene_root, Node3D.new(), "SpawnPoints")
	var positions: Array = [Vector3(1.6, 0, 3.0), Vector3(3.6, 0, 3.4), Vector3(0.8, 0, 5.2), Vector3(3.0, 0, 5.8)]
	for i in positions.size():
		var m := Marker3D.new()
		m.position = positions[i]
		_add(spawns, m, "Spawn%d" % (i + 1))
	_add(scene_root, Node3D.new(), "Players")
	var spawner := MultiplayerSpawner.new()
	spawner.spawn_path = NodePath("../Players")
	spawner.spawn_limit = 4
	_add(scene_root, spawner, "PlayerSpawner")
	var package: Node3D = (load("res://scenes/package/package.tscn") as PackedScene).instantiate()
	package.position = Vector3(2.4, 0.62, -0.6)
	_add(scene_root, package, "Package")
	var cart: Node3D = (load("res://scenes/package/cart.tscn") as PackedScene).instantiate()
	cart.position = Vector3(5.3, 0.05, 2.0)
	cart.rotation_degrees = Vector3(0, 180, 0)
	_add(scene_root, cart, "Cart")
	var death: Node3D = (load("res://scenes/hazards/death_zone.tscn") as PackedScene).instantiate()
	death.position = Vector3(40, -26, -80)
	death.scale = Vector3(1.6, 1.0, 1.6)
	_add(scene_root, death, "DeathZone")
	_add(scene_root, (load("res://scenes/ui/hud.tscn") as PackedScene).instantiate(), "HUD")
	_synchronizer(scene_root, [[".:net_elapsed", ALWAYS]], 0.5)
	var ambience: Node3D = _add(scene_root, Node3D.new(), "Ambience")
	var wind := AudioStreamPlayer.new()
	wind.stream = load("res://assets/audio/sfx/ambience_city.wav")
	wind.volume_db = -6.0
	wind.autoplay = true
	_add(ambience, wind, "Wind")
	var rumble := AudioStreamPlayer.new()
	rumble.stream = load("res://assets/audio/sfx/rumble.wav")
	rumble.volume_db = -2.0
	_add(ambience, rumble, "Rumble")


func _build_environment(scene_root: Node3D) -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.17, 0.24)
	sky_mat.sky_horizon_color = Color(0.92, 0.48, 0.24)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.92, 0.48, 0.24)
	sky_mat.ground_bottom_color = Color(0.12, 0.08, 0.07)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.46, 0.3)
	env.fog_density = 0.0065
	env.fog_sky_affect = 0.5
	env.fog_height = -8.0
	env.fog_height_density = 0.04
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_add(scene_root, world_env, "WorldEnvironment")
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24, 135, 0)
	sun.light_color = Color(1.0, 0.72, 0.5)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	_add(scene_root, sun, "Sun")


## Marcas viales de una calle recta en el plano (líneas discontinuas centrales).
func _lane_marks(parent: Node, from: Vector3, to: Vector3, prefix: String) -> void:
	var dir: Vector3 = (to - from)
	var length: float = dir.length()
	dir = dir.normalized()
	var basis: Basis = _slope_basis(from, to)
	var k: int = 0
	var d: float = 1.5
	while d < length - 1.0:
		var mi := MeshInstance3D.new()
		mi.mesh = _box_mesh(Vector3(0.18, 0.02, 2.0))
		mi.material_override = _mats.line_white
		mi.transform = Transform3D(basis, from + dir * d + basis.y * 0.012)
		_add(parent, mi, "%s%02d" % [prefix, k])
		d += 4.0
		k += 1


func _crosswalk(parent: Node, center: Vector3, along_x: bool, width: float, prefix: String) -> void:
	for k in int(width / 1.0):
		var offset: float = -width * 0.5 + 0.5 + k * 1.0
		var pos: Vector3 = center + (Vector3(0, 0, offset) if along_x else Vector3(offset, 0, 0)) + Vector3.UP * 0.012
		var size: Vector3 = Vector3(3.0, 0.02, 0.5) if along_x else Vector3(0.5, 0.02, 3.0)
		_mesh(parent, "%s%d" % [prefix, k], _box_mesh(size), pos, _mats.line_white)


func _lamp(parent: Node, pos: Vector3, yaw: float, node_name: String) -> void:
	_solid(parent, "farola", pos, yaw, Vector3(0.3, 5.0, 0.3), node_name)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.82, 0.55)
	light.light_energy = 1.6
	light.omni_range = 9.0
	light.position = pos + Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(0, 5.0, 1.25)
	_add(parent, light, node_name + "Light")


## --- A. Calle de la Estación -------------------------------------------------------------
func _section_a(geo: Node, bld: Node, props: Node, hazards: Node, labels: Node) -> void:
	var a: Node3D = _add(geo, Node3D.new(), "A_CalleEstacion")
	# Calzada y aceras (todo a ras: la carretilla no sube bordillos).
	_ground(a, "Road1", Vector3(-4, -1, 10), Vector3(4, 0, -34), _mats.asphalt)
	_ground(a, "Road2", Vector3(-4, -1, -34), Vector3(3, 0, -46), _mats.asphalt)
	_ground(a, "Road3", Vector3(-4, -1, -46), Vector3(4, 0, -48), _mats.asphalt)
	_ground(a, "WalkL", Vector3(-7, -1, 10), Vector3(-4, 0, -48), _mats.sidewalk)
	_ground(a, "WalkR1", Vector3(4, -1, 10), Vector3(7, 0, -34), _mats.sidewalk)
	_ground(a, "WalkR2", Vector3(4, -1, -46), Vector3(7, 0, -48), _mats.sidewalk)
	for side: int in [-1, 1]:  # bordillo pintado (a ras)
		_mesh(a, "Curb%d" % side, _box_mesh(Vector3(0.25, 0.02, 44.0)), Vector3(side * 4.0, 0.012, -12.0), _mats.curb)
	_lane_marks(a, Vector3(0, 0, 8), Vector3(0, 0, -33), "Lane")
	# Atrás: barricada de escombros (no se puede volver a la estación).
	_wall(a, "BackWall", Vector3(-7, 0, 9.5), Vector3(7, 4, 10.5))
	for x in [-5.0, -0.5, 4.0]:
		_model(props, "pila_escombros", Vector3(x, 0, 9.4), _rng.randf_range(-30, 30), "BackRubble%d" % int(x))
	for x in [-2.5, 2.0]:
		_model(props, "valla", Vector3(x, 0, 8.2), 0.0, "BackFence%d" % int(x))
	_label(labels, "StationSign", "ESTACIÓN CENTRAL · CERRADA", Vector3(0, 5.5, 12.0), 64)
	# Salida: la furgoneta de Envíos Rayo.
	_solid(props, "furgoneta_rayo", Vector3(-2.6, 0, 4.5), 180.0, Vector3(2.1, 2.5, 5.4), "VanStart")
	# Edificios.
	_row(bld, "A_L", Vector3(-7, 0, 22), Vector3(-7, 0, -66), Vector3.RIGHT)
	_row(bld, "A_R", Vector3(7, 0, 22), Vector3(7, 0, -42), Vector3.LEFT)
	_building(bld, "edificio_oficinas", Vector3(0, 0, 22), Vector3.BACK * -1.0, "A_Back")
	_building(bld, "edificio_esquina", Vector3(7, 0, -47), Vector3.LEFT, "A_Corner")
	# Coches abandonados en zigzag (y uno empotrado en una farola).
	_car(props, "coche_berlina_roto", Vector3(2.6, 0, -7), 172.0, "CarA1")
	_car(props, "coche_utilitario", Vector3(-2.4, 0, -13), 14.0, "CarA2")
	_car(props, "coche_berlina", Vector3(2.4, 0, -20), -160.0, "CarA3")
	_car(props, "coche_utilitario_roto", Vector3(-2.0, 0, -26), 195.0, "CarA4")
	_car(props, "coche_berlina_roto", Vector3(-5.4, 0, -30.5), 80.0, "CarA5")
	# El autobús volcado y los escombros cortan la calle: solo queda la acera hundida (x 3..7).
	var bus := _solid(props, "autobus", Vector3(-2.4, 0.15, -40.0), 72.0, Vector3(2.6, 3.0, 11.0), "CrashedBus")
	bus.rotation_degrees.z = 5.0
	_wall(a, "BusBlock", Vector3(-7, 0, -35.5), Vector3(2.9, 3.5, -44.5))
	for p: Vector3 in [Vector3(-5.6, 0, -35.2), Vector3(-5.2, 0, -44.6), Vector3(0.8, 0, -44.8), Vector3(1.4, 0, -35.0)]:
		_model(props, "pila_escombros", p, _rng.randf_range(0, 360), "BusRubble%d" % int(p.x * 10))
	for z in [-33.2, -46.8]:
		_model(props, "valla", Vector3(-1.5, 0, z), 0.0, "BusFence%d" % int(-z))
		_model(props, "cono", Vector3(2.0, 0, z), 0.0, "BusCone%d" % int(-z))
	# Acera hundida sobre el sótano (6 losas × 2).
	var sinking: Node3D = (load("res://scenes/hazards/sinking_floor_2x6.tscn") as PackedScene).instantiate()
	sinking.position = Vector3(5.0, 0, -40.0)
	_add(hazards, sinking, "SinkingSidewalk")
	_label(labels, "SinkSign", "⚠ ACERA INESTABLE\nno os paréis", Vector3(5.2, 3.0, -32.0), 44, Color(1.0, 0.75, 0.3))
	# Escombros que caen de las fachadas.
	var debris: Node3D = (load("res://scenes/hazards/falling_debris.tscn") as PackedScene).instantiate()
	debris.position = Vector3(0, 0, -19)
	debris.set("area_size", Vector2(12, 26))
	_add(hazards, debris, "DebrisStreet")
	# Mobiliario.
	for z in [6.0, -8.0, -22.0]:
		_lamp(props, Vector3(-6.3, 0, z), 90.0, "LampAL%d" % int(-z))
		_lamp(props, Vector3(6.3, 0, z - 7.0), -90.0, "LampAR%d" % int(-z))
	_solid(props, "parada_bus", Vector3(-6.1, 0, -16.0), 90.0, Vector3(3.4, 2.6, 1.3), "BusStop")
	for z in [-3.0, -18.0, -27.0]:
		_solid(props, "banco", Vector3(6.2, 0, z), -90.0, Vector3(1.8, 0.9, 0.5), "BenchA%d" % int(-z))
	_solid(props, "boca_incendios", Vector3(-6.4, 0, -4.0), 0.0, Vector3(0.4, 0.9, 0.4), "HydrantA")
	_solid(props, "papelera", Vector3(6.4, 0, -11.0), 0.0, Vector3(0.6, 1.0, 0.6), "BinA1")
	_solid(props, "contenedor", Vector3(-6.0, 0, -22.5), 90.0, Vector3(1.8, 1.4, 1.1), "DumpsterA")
	_solid(props, "senal_stop", Vector3(-6.3, 0, -47.0), 90.0, Vector3(0.2, 2.6, 0.2), "StopA")


## --- B. Cruce y Cuesta del Mercado -------------------------------------------------------
func _section_b(geo: Node, bld: Node, props: Node, hazards: Node, labels: Node) -> void:
	var b: Node3D = _add(geo, Node3D.new(), "B_Cuesta")
	# Cruce (y 0).
	_ground(b, "Junction", Vector3(-7, -1, -48), Vector3(14, 0, -66), _mats.asphalt)
	_crosswalk(b, Vector3(0, 0, -50), false, 8.0, "CrossA")
	_crosswalk(b, Vector3(11.5, 0, -58), true, 12.0, "CrossB")
	_wall(b, "WestClosed", Vector3(-8, 0, -48), Vector3(-7, 4, -66))
	_row(bld, "J_N", Vector3(-12, 0, -66), Vector3(14, 0, -66), Vector3.BACK)
	_model(props, "pila_escombros", Vector3(-4.5, 0, -57.0), 30.0, "JunctionRubble")
	_model(props, "valla", Vector3(-6.0, 0, -61.0), 90.0, "JunctionFence")
	_label(labels, "TurnSign", "PUNTO DE RELEVO →", Vector3(-4.0, 3.6, -62.0), 52, Color(1.0, 0.85, 0.3))
	_solid(props, "semaforo", Vector3(6.6, 0, -48.6), -90.0, Vector3(0.3, 4.0, 0.3), "TrafficLight1")
	_solid(props, "semaforo", Vector3(-6.6, 0, -65.4), 90.0, Vector3(0.3, 4.0, 0.3), "TrafficLight2")
	# La cuesta: tramos inclinados con dos huecos para las grietas.
	var cracks: Array = [[26.0, 29.0], [44.0, 47.0]]
	var x0: float = 14.0
	var k: int = 0
	for c: Array in cracks + [[62.0, 62.0]]:
		_ramp(b, "Hill%d" % k, Vector3(x0, _hill_y(x0), -58), Vector3(c[0], _hill_y(c[0]), -58), 12.0, 7.0, _mats.asphalt)
		_lane_marks(b, Vector3(x0, _hill_y(x0), -58), Vector3(c[0], _hill_y(c[0]), -58), "HillLane%d_" % k)
		x0 = c[1]
		k += 1
	for i in cracks.size():
		var c: Array = cracks[i]
		var start := Vector3(c[0], _hill_y(c[0]), -58)
		var end := Vector3(c[1], _hill_y(c[1]), -58)
		var crack: Node3D = (load("res://scenes/hazards/street_crack.tscn") as PackedScene).instantiate()
		var basis: Basis = _slope_basis(start, end)
		crack.transform = Transform3D(basis, (start + end) * 0.5)
		crack.set("time_offset", 3.5 * i)
		_add(hazards, crack, "Crack%d" % (i + 1))
	_label(labels, "CrackSign", "⚠ GRIETAS · esperad a que se cierren", Vector3(21.0, _hill_y(21) + 3.4, -63.0), 44, Color(1.0, 0.75, 0.3))
	# Edificios a ambos lados, siguiendo la cuesta.
	var base := func(p: Vector3) -> float: return _hill_y(p.x - 5.0) - 0.6
	_row(bld, "B_S", Vector3(17.5, 0, -52), Vector3(62, 0, -52), Vector3.FORWARD, base)
	_row(bld, "B_N", Vector3(14, 0, -64), Vector3(62, 0, -64), Vector3.BACK, base)
	# Coche atravesado en el carril norte: obliga a pasar por el carril de los coches.
	var blocker_y: float = _hill_y(35.0)
	_car(props, "coche_berlina_roto", Vector3(35.0, blocker_y, -60.6), 96.0, "BlockerCar")
	_model(props, "valla", Vector3(38.5, _hill_y(38.5), -61.5), 90.0, "BlockerFence")
	# Coches desbocados por el carril sur (bajan desde la plaza hasta el cruce).
	for i in 2:
		var runner: Node3D = (load("res://scenes/hazards/runaway_car.tscn") as PackedScene).instantiate()
		runner.set("points", PackedVector3Array([Vector3(68, 8.0, -54.8), Vector3(62, 8.0, -54.8), Vector3(14, 0.0, -54.8), Vector3(9, 0.0, -55.5), Vector3(-1.5, 0.0, -57.0)]))
		runner.set("time_offset", 6.5 * i)
		runner.set("interval", 13.0)
		runner.set("body_color", [Color("C23B30"), Color("3F5E8C")][i])
		_add(hazards, runner, "RunawayCar%d" % (i + 1))
	_label(labels, "CarSign", "⚠ COCHES SIN FRENOS", Vector3(56.0, _hill_y(56) + 3.6, -53.0), 44, Color(1.0, 0.75, 0.3))
	for x in [20.0, 34.0, 50.0]:
		_lamp(props, Vector3(x, _hill_y(x), -63.3), 0.0, "LampBN%d" % int(x))
		_lamp(props, Vector3(x + 6.0, _hill_y(x + 6.0), -52.7), 180.0, "LampBS%d" % int(x))


## --- C. Plaza Alta y barranco con el edificio que cae --------------------------------------
func _section_c(geo: Node, bld: Node, props: Node, hazards: Node, labels: Node) -> void:
	var c: Node3D = _add(geo, Node3D.new(), "C_Plaza")
	_ground(c, "Plaza", Vector3(62, -20, -34), Vector3(92, 8, -72), _mats.plaza)
	_ground(c, "HillTop", Vector3(60, -20, -52), Vector3(62, 8, -64), _mats.asphalt)
	# Barranco: la tierra se abrió entre la plaza y la terraza norte (z -72..-86).
	var gap: Node3D = _add(geo, Node3D.new(), "C_Barranco")
	_mesh(gap, "Bottom", _box_mesh(Vector3(40, 1, 14)), Vector3(77, -21, -79), _mats.dark)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.35, 0.1)
	glow.light_energy = 4.0
	glow.omni_range = 26.0
	glow.position = Vector3(77, -12, -79)
	_add(gap, glow, "Glow")
	for x in [64.0, 70.0, 84.0, 90.0]:
		_model(props, "escombro_b", Vector3(x, 7.6, -71.6), _rng.randf_range(0, 360), "EdgeRubble%d" % int(x))
	_label(labels, "GapSign", "⚠ BARRANCO", Vector3(66.0, 10.6, -70.0), 44, Color(1.0, 0.75, 0.3))
	# Edificios alrededor de la plaza.
	_row(bld, "C_S", Vector3(62, 8, -34), Vector3(92, 8, -34), Vector3.FORWARD)
	_row(bld, "C_E", Vector3(92, 8, -34), Vector3(92, 8, -72), Vector3.LEFT)
	_row(bld, "C_W", Vector3(62, 8, -43), Vector3(62, 8, -34), Vector3.RIGHT)
	_wall(c, "EastLip", Vector3(92, 8, -72), Vector3(93, 14, -86))
	_wall(c, "WestLip", Vector3(58, 8, -64), Vector3(62, 14, -86))
	# Mobiliario de la plaza.
	_solid(props, "fuente", Vector3(78, 8, -55), 0.0, Vector3(5.2, 1.2, 5.2), "Fountain")
	for p: Vector3 in [Vector3(67, 8, -38), Vector3(88, 8, -38), Vector3(67, 8, -48), Vector3(89, 8, -64)]:
		_solid(props, "arbol", p, _rng.randf_range(0, 360), Vector3(0.5, 3.0, 0.5), "Tree%d%d" % [int(p.x), int(-p.z)])
	_solid(props, "quiosco", Vector3(88.0, 8, -50.0), -90.0, Vector3(2.4, 2.4, 1.8), "Kiosk")
	for p: Vector3 in [Vector3(72, 8, -46.5), Vector3(84, 8, -46.5)]:
		_solid(props, "banco", p, 0.0, Vector3(1.8, 0.9, 0.5), "BenchC%d" % int(p.x))
	_lamp(props, Vector3(70, 8, -60), 90.0, "LampC1")
	_lamp(props, Vector3(86, 8, -60), -90.0, "LampC2")
	_label(labels, "PlazaSign", "PLAZA ALTA", Vector3(78, 13.5, -40.0), 72)
	# El edificio que cae (bisagra en x 76, y 3, z -86; cae hacia +Z sobre el barranco).
	var building: Node3D = (load("res://scenes/hazards/collapsing_building.tscn") as PackedScene).instantiate()
	building.position = Vector3(76, 3, -86)
	_add(hazards, building, "CollapsingBuilding")


## --- D. Terraza norte y Puente de Hierro -------------------------------------------------
func _section_d(geo: Node, bld: Node, props: Node, hazards: Node, labels: Node) -> void:
	var d: Node3D = _add(geo, Node3D.new(), "D_Puente")
	# Terraza (y 8) alrededor del hueco del edificio (x 73.5..78.5, z -91..-86, fondo en y 3).
	_ground(d, "TerraceW", Vector3(56, -20, -86), Vector3(73.5, 8, -91), _mats.sidewalk)
	_ground(d, "TerraceE", Vector3(78.5, -20, -86), Vector3(94, 8, -91), _mats.sidewalk)
	_ground(d, "Terrace", Vector3(56, -20, -91), Vector3(94, 8, -100), _mats.sidewalk)
	_ground(d, "PitFloor", Vector3(73.5, -20, -86), Vector3(78.5, 3, -91), _mats.concrete)
	_row(bld, "D_N", Vector3(56, 8, -100), Vector3(96, 8, -100), Vector3.BACK)
	_wall(d, "TerraceEast", Vector3(94, 8, -86), Vector3(95, 14, -100))
	_wall(d, "TerraceCanyonEdgeW", Vector3(56, 8, -85.7), Vector3(73.3, 9.2, -86.0))
	_wall(d, "TerraceCanyonEdgeE", Vector3(78.7, 8, -85.7), Vector3(94, 9.2, -86.0))
	for x in [58.0, 62.0, 66.0, 70.0, 82.0, 86.0, 90.0]:
		_model(props, "barandilla", Vector3(x, 8, -85.85), 0.0, "TerraceRail%d" % int(x))
	_label(labels, "BridgeSign", "PUENTE DE HIERRO ←", Vector3(62.0, 12.0, -99.0), 56)
	# Puente (y 8, hacia -X, z -89..-97) con el tramo central caído (x 36..48).
	_ground(d, "DeckE", Vector3(48, 7.2, -89), Vector3(56, 8, -97), _mats.deck)
	_ground(d, "DeckW", Vector3(20, 7.2, -89), Vector3(36, 8, -97), _mats.deck)
	for seg: Array in [[48.0, 56.0], [20.0, 36.0]]:
		var length: float = seg[1] - seg[0]
		var count: int = int(ceil(length / 10.0))
		for i in count:
			var x: float = seg[0] + (i + 0.5) * length / count
			for z: float in [-89.0, -97.0]:
				var truss := StaticBody3D.new()
				truss.position = Vector3(x, 8, z)
				truss.rotation_degrees = Vector3(0, 90, 0)
				truss.scale = Vector3(1, 1, length / count / 10.0)
				truss.collision_layer = LAYER_WORLD
				_add(props, truss, "Truss%d_%d" % [int(x), int(-z)])
				_add(truss, (load(CITY + "viga_puente.glb") as PackedScene).instantiate(), "Model")
				var col := CollisionShape3D.new()
				var shape := BoxShape3D.new()
				shape.size = Vector3(0.4, 3.2, 10.0)
				col.shape = shape
				col.position = Vector3(0, 1.6, 0)
				_add(truss, col, "Collision")
	# Pilares y bordes rotos colgando.
	for x in [24.0, 32.0, 52.0]:
		_mesh(d, "Pier%d" % int(x), _box_mesh(Vector3(2.5, 36, 4.5)), Vector3(x, -11, -93), _mats.concrete)
	var stub_e := _mesh(d, "BrokenE", _box_mesh(Vector3(2.4, 0.8, 7.6)), Vector3(49.0, 6.9, -93), _mats.deck)
	stub_e.rotation_degrees = Vector3(0, 0, -38)
	var stub_w := _mesh(d, "BrokenW", _box_mesh(Vector3(2.2, 0.8, 7.6)), Vector3(35.0, 6.95, -93), _mats.deck)
	stub_w.rotation_degrees = Vector3(0, 0, 42)
	# Chapa doblada en los bordes del hueco: una rampita para subir y bajar de la plataforma
	# aunque esta ya haya empezado a bajar (sin escalón que atasque).
	_ramp(d, "LipE", Vector3(47.3, 7.72, -93), Vector3(48.0, 8.0, -93), 6.0, 0.3, _mats.deck)
	_ramp(d, "LipW", Vector3(36.7, 7.72, -93), Vector3(36.0, 8.0, -93), 6.0, 0.3, _mats.deck)
	_model(props, "escombro_a", Vector3(48.6, 8.0, -90.2), 40.0, "GapRubbleE")
	_model(props, "escombro_c", Vector3(35.4, 8.0, -96.0), 10.0, "GapRubbleW")
	# Camión abandonado en el tramo este (deja paso por el lado sur).
	_solid(props, "camion", Vector3(53.0, 8, -90.8), 90.0, Vector3(2.6, 3.4, 8.6), "Truck")
	# La grúa y la plataforma que se balancea sobre el hueco.
	var crane: Node3D = _model(props, "grua", Vector3(42, -8.5, -111), 0.0, "Crane")
	crane.name = "Crane"
	_mesh(d, "CranePier", _box_mesh(Vector3(4, 22, 4)), Vector3(42, -19.5, -111), _mats.concrete)
	var swing: Node3D = (load("res://scenes/hazards/swinging_platform.tscn") as PackedScene).instantiate()
	swing.position = Vector3(42, 16.2, -93)
	swing.set("length", 8.2 / cos(deg_to_rad(24.3)))
	swing.set("amplitude_deg", 24.3)
	swing.set("period", 7.5)
	_add(hazards, swing, "SwingingPlatform")
	_label(labels, "SwingSign", "Subid cuando llegue al borde", Vector3(50.5, 10.6, -95.5), 40, Color(1.0, 0.85, 0.3))
	# Terraza oeste (y 8).
	_ground(d, "TerraceWest", Vector3(10, -20, -86), Vector3(20, 8, -100), _mats.sidewalk)
	_wall(d, "TerraceWestEdge", Vector3(9, 8, -86), Vector3(10, 14, -100))
	_wall(d, "TerraceWestNorth", Vector3(10, 8, -85), Vector3(20, 14, -86))
	_lamp(props, Vector3(11, 8, -91), 90.0, "LampD1")


## --- E. Callejones (de 8 a 0 m) ------------------------------------------------------------
func _section_e(geo: Node, bld: Node, props: Node, hazards: Node, labels: Node) -> void:
	var e: Node3D = _add(geo, Node3D.new(), "E_Callejones")
	# E1: rampa hacia -Z (x 12.5..17.5), de y 8 a y 4.
	_ramp(e, "Alley1", Vector3(15, 8, -100), Vector3(15, 4, -124), 5.0, 9.0, _mats.cobble)
	_row(bld, "E1_W", Vector3(12.5, 0, -100), Vector3(12.5, 0, -129), Vector3.RIGHT)
	_row(bld, "E1_E", Vector3(17.5, 0, -100), Vector3(17.5, 0, -124), Vector3.LEFT)
	var debris1: Node3D = (load("res://scenes/hazards/falling_debris.tscn") as PackedScene).instantiate()
	debris1.position = Vector3(15, 6, -112)
	debris1.set("area_size", Vector2(4.5, 22))
	debris1.set("interval_min", 2.8)
	debris1.set("interval_max", 5.0)
	_add(hazards, debris1, "DebrisAlley1")
	# E2: giro a la derecha, callejón plano hacia +X (z -124..-129, y 4) con rejilla que se hunde.
	_ground(e, "Alley2a", Vector3(12.5, -4, -124), Vector3(22, 4, -129), _mats.cobble)
	_ground(e, "Alley2b", Vector3(28, -4, -124), Vector3(35, 4, -129), _mats.cobble)
	_ground(e, "Alley2EdgeN", Vector3(22, -4, -124), Vector3(28, 4, -124.5), _mats.cobble)
	_ground(e, "Alley2EdgeS", Vector3(22, -4, -128.5), Vector3(28, 4, -129), _mats.cobble)
	var grate: Node3D = (load("res://scenes/hazards/sinking_floor_3x2.tscn") as PackedScene).instantiate()
	grate.position = Vector3(25, 4, -126.5)
	_add(hazards, grate, "SinkingGrate")
	_row(bld, "E2_S", Vector3(12.5, 0, -129), Vector3(29.5, 0, -129), Vector3.BACK)
	_building(bld, "edificio_rosa", Vector3(31, 0, -124), Vector3.FORWARD, "E2_N")
	_label(labels, "GrateSign", "⚠ SUELO HUECO", Vector3(21.0, 7.0, -126.5), 40, Color(1.0, 0.75, 0.3))
	# E3: giro a la izquierda, rampa hacia -Z (x 29.5..34.5) de y 4 a y 0.
	_ground(e, "Corner3", Vector3(29.5, -4, -124), Vector3(35, 4, -129), _mats.cobble)
	_ramp(e, "Alley3", Vector3(32, 4, -129), Vector3(32, 0, -153), 5.0, 9.0, _mats.cobble)
	_row(bld, "E3_E", Vector3(34.5, 0, -110), Vector3(34.5, 0, -153), Vector3.LEFT)
	_row(bld, "E3_W", Vector3(29.5, 0, -139), Vector3(29.5, 0, -153), Vector3.RIGHT)
	var debris3: Node3D = (load("res://scenes/hazards/falling_debris.tscn") as PackedScene).instantiate()
	debris3.position = Vector3(32, 2, -141)
	debris3.set("area_size", Vector2(4.5, 22))
	debris3.set("time_offset", 1.5)
	_add(hazards, debris3, "DebrisAlley3")
	for p: Vector3 in [Vector3(13.2, 0, -108), Vector3(33.8, 0, -145)]:
		_solid(props, "contenedor", p, 0.0, Vector3(1.8, 1.4, 1.1), "DumpsterE%d" % int(-p.z))
	_lamp(props, Vector3(17.0, 6.0, -112), -90.0, "LampE1")
	_lamp(props, Vector3(30.0, 2.0, -140), 90.0, "LampE3")


## --- F. Punto de Relevo -------------------------------------------------------------------
func _section_f(scene_root: Node3D, geo: Node, bld: Node, props: Node, labels: Node) -> void:
	var f: Node3D = _add(geo, Node3D.new(), "F_Relevo")
	_ground(f, "Yard", Vector3(18, -2, -153), Vector3(48, 0, -178), _mats.yard)
	_model(props, "muelle", Vector3(33, 0, -177.2), 0.0, "Dock")
	_wall(f, "DockWall", Vector3(26, 0, -178), Vector3(40, 6, -186))
	_row(bld, "F_W", Vector3(18, 0, -153), Vector3(18, 0, -180), Vector3.RIGHT)
	_row(bld, "F_E", Vector3(48, 0, -153), Vector3(48, 0, -180), Vector3.LEFT)
	_row(bld, "F_N", Vector3(16, 0, -153), Vector3(29.5, 0, -153), Vector3.FORWARD)
	_row(bld, "F_N2", Vector3(34.5, 0, -153), Vector3(50, 0, -153), Vector3.FORWARD)
	_solid(props, "furgoneta_rayo", Vector3(42.5, 0, -170), 90.0, Vector3(2.1, 2.5, 5.4), "VanEnd")
	for p: Vector3 in [Vector3(27, 0, -166), Vector3(27, 0, -170), Vector3(39, 0, -166)]:
		_model(props, "cono", p, 0.0, "ConeF%d%d" % [int(p.x), int(-p.z)])
	var zone: Node3D = (load("res://scenes/levels/delivery_zone.tscn") as PackedScene).instantiate()
	zone.position = Vector3(33, 0, -171.0)
	_add(scene_root, zone, "DeliveryZone")
	_label(labels, "FinalSign", "PUNTO DE RELEVO · ENVÍOS RAYO", Vector3(33, 9.0, -175.0), 64, Color(1.0, 0.85, 0.3))
	_lamp(props, Vector3(20.5, 0, -165), 90.0, "LampF1")
	_lamp(props, Vector3(45.5, 0, -160), -90.0, "LampF2")


## Horizonte: torres lejanas (algunas inclinadas, a medio caer) y columnas de humo.
func _skyline(scene_root: Node3D) -> void:
	var sky: Node3D = _add(scene_root, Node3D.new(), "Skyline")
	var models: Array = BUILDINGS.keys()
	var spots: Array = []
	for i in 26:
		var angle: float = TAU * i / 26.0
		var center := Vector3(38, 0, -85)
		var r: float = _rng.randf_range(120, 150)
		spots.append(center + Vector3(cos(angle) * r, _rng.randf_range(-6, 0), sin(angle) * r))
	for i in spots.size():
		var m: Node3D = (load(CITY + models[i % models.size()] + ".glb") as PackedScene).instantiate()
		m.position = spots[i]
		var s: float = _rng.randf_range(1.6, 2.6)
		m.scale = Vector3(s, s * _rng.randf_range(1.0, 1.6), s)
		m.rotation_degrees = Vector3(_rng.randf_range(-6, 6) if i % 4 == 0 else 0.0, _rng.randf_range(0, 360), _rng.randf_range(-8, 8) if i % 5 == 0 else 0.0)
		_add(sky, m, "Tower%02d" % i)
	for i in 5:
		var angle: float = TAU * (i + 0.3) / 5.0
		var pos: Vector3 = Vector3(38, 0, -85) + Vector3(cos(angle), 0, sin(angle)) * _rng.randf_range(80, 140)
		_smoke_column(sky, "Smoke%d" % i, pos)


func _smoke_column(parent: Node, node_name: String, pos: Vector3) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 4.0
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 6.0
	pm.gravity = Vector3(1.2, 0.6, 0)
	pm.scale_min = 6.0
	pm.scale_max = 11.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.0))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	g.colors = PackedColorArray([Color(0.2, 0.15, 0.12, 0.0), Color(0.18, 0.15, 0.14, 0.7), Color(0.35, 0.32, 0.3, 0.0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	var puff := SphereMesh.new()
	puff.radius = 1.0
	puff.height = 2.0
	puff.radial_segments = 8
	puff.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	puff.material = mat
	var gp := GPUParticles3D.new()
	gp.amount = 26
	gp.lifetime = 14.0
	gp.preprocess = 14.0
	gp.process_material = pm
	gp.draw_pass_1 = puff
	gp.position = pos + Vector3.UP * 20.0
	gp.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 120, 80))
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(parent, gp, node_name)
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.45, 0.12)
	fire.light_energy = 6.0
	fire.omni_range = 40.0
	fire.position = pos + Vector3.UP * 18.0
	_add(parent, fire, node_name + "Fire")

#endregion
