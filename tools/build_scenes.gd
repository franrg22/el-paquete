extends SceneTree
## Constructor de escenas: Input Map, materiales, Player, Package y TestLevel.
##
## Uso (desde la carpeta del proyecto):
##   godot --headless --import
##   godot --headless -s tools/build_scenes.gd
##
## OJO: sobrescribe player.tscn, package.tscn y test_level.tscn. Si ya los has retocado
## en el editor, no lo vuelvas a ejecutar (o haz copia antes).

const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_PROPS: int = 4
const LAYER_PACKAGE: int = 8

const GRID_SHADER: String = "res://assets/shaders/prototype_grid.gdshader"
const STAMINA_SHADER: String = "res://assets/shaders/stamina_bar.gdshader"
const PLAYER_SCRIPT: String = "res://scripts/player/player.gd"
const CAMERA_SCRIPT: String = "res://scripts/player/camera_rig.gd"
const PLAYER_SCENE: String = "res://scenes/player/player.tscn"
const LEVEL_SCENE: String = "res://scenes/levels/test_level.tscn"
const PACKAGE_SCRIPT: String = "res://scripts/package/package.gd"
const PACKAGE_SCENE: String = "res://scenes/package/package.tscn"

var _owner: Node
var _materials: Dictionary = {}


func _initialize() -> void:
	_setup_input_map()
	_build_materials()
	_build_player()
	_build_package()
	_build_test_level()
	print("build_scenes: OK")
	quit()


#region Input Map

func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


func _joy_button(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	return e


func _joy_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e


func _action(action_name: String, events: Array, deadzone: float = 0.2) -> void:
	ProjectSettings.set_setting("input/" + action_name, {"deadzone": deadzone, "events": events})


func _setup_input_map() -> void:
	_action("move_forward", [_key(KEY_W), _key(KEY_UP), _joy_axis(JOY_AXIS_LEFT_Y, -1.0), _joy_button(JOY_BUTTON_DPAD_UP)])
	_action("move_back", [_key(KEY_S), _key(KEY_DOWN), _joy_axis(JOY_AXIS_LEFT_Y, 1.0), _joy_button(JOY_BUTTON_DPAD_DOWN)])
	_action("move_left", [_key(KEY_A), _key(KEY_LEFT), _joy_axis(JOY_AXIS_LEFT_X, -1.0), _joy_button(JOY_BUTTON_DPAD_LEFT)])
	_action("move_right", [_key(KEY_D), _key(KEY_RIGHT), _joy_axis(JOY_AXIS_LEFT_X, 1.0), _joy_button(JOY_BUTTON_DPAD_RIGHT)])
	_action("look_left", [_joy_axis(JOY_AXIS_RIGHT_X, -1.0)], 0.15)
	_action("look_right", [_joy_axis(JOY_AXIS_RIGHT_X, 1.0)], 0.15)
	_action("look_up", [_joy_axis(JOY_AXIS_RIGHT_Y, -1.0)], 0.15)
	_action("look_down", [_joy_axis(JOY_AXIS_RIGHT_Y, 1.0)], 0.15)
	_action("jump", [_key(KEY_SPACE), _joy_button(JOY_BUTTON_A)])
	_action("sprint", [_key(KEY_SHIFT), _joy_button(JOY_BUTTON_LEFT_STICK), _joy_button(JOY_BUTTON_LEFT_SHOULDER)])
	_action("grab", [_key(KEY_E), _mouse(MOUSE_BUTTON_LEFT), _joy_button(JOY_BUTTON_RIGHT_SHOULDER)])
	_action("interact", [_key(KEY_F), _mouse(MOUSE_BUTTON_RIGHT), _joy_button(JOY_BUTTON_X)])
	var err: Error = ProjectSettings.save()
	assert(err == OK, "No se pudo guardar project.godot")

#endregion


#region Materiales

func _grid_material(file_name: String, base: Color, line: Color, grid_size: float = 1.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(GRID_SHADER)
	mat.set_shader_parameter("base_color", base)
	mat.set_shader_parameter("line_color", line)
	mat.set_shader_parameter("grid_size", grid_size)
	var path: String = "res://assets/materials/%s.tres" % file_name
	ResourceSaver.save(mat, path)
	return load(path)


func _flat_material(file_name: String, color: Color, roughness: float = 0.8) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	var path: String = "res://assets/materials/%s.tres" % file_name
	ResourceSaver.save(mat, path)
	return load(path)


func _build_materials() -> void:
	_materials.floor = _grid_material("proto_floor", Color(0.52, 0.53, 0.55), Color(0.3, 0.31, 0.33))
	_materials.wall = _grid_material("proto_wall", Color(0.3, 0.32, 0.36), Color(0.18, 0.19, 0.22))
	_materials.ramp = _grid_material("proto_ramp", Color(0.85, 0.5, 0.22), Color(0.55, 0.3, 0.12))
	_materials.stairs = _grid_material("proto_stairs", Color(0.25, 0.5, 0.8), Color(0.13, 0.28, 0.5))
	_materials.jump = _grid_material("proto_jump", Color(0.35, 0.68, 0.4), Color(0.18, 0.4, 0.22))
	_materials.tunnel = _grid_material("proto_tunnel", Color(0.55, 0.38, 0.7), Color(0.32, 0.2, 0.42))
	_materials.crate = _grid_material("prop_cardboard", Color(0.74, 0.55, 0.33), Color(0.55, 0.38, 0.2), 0.5)
	_materials.crate_heavy = _grid_material("prop_crate_heavy", Color(0.45, 0.3, 0.2), Color(0.3, 0.19, 0.12), 0.5)
	_materials.barrel = _flat_material("prop_barrel", Color(0.75, 0.18, 0.14), 0.5)
	_materials.ball = _flat_material("prop_ball", Color(0.95, 0.85, 0.2), 0.4)
	_materials.uniform = _flat_material("player_uniform", Color(1.0, 0.76, 0.14), 0.7)
	_materials.navy = _flat_material("player_navy", Color(0.1, 0.15, 0.32), 0.6)
	_materials.eye_white = _flat_material("player_eye_white", Color(0.97, 0.97, 0.95), 0.3)
	_materials.eye_pupil = _flat_material("player_eye_pupil", Color(0.05, 0.05, 0.06), 0.2)

	var cardboard := StandardMaterial3D.new()
	cardboard.albedo_texture = load("res://assets/textures/cardboard.png")
	cardboard.uv1_triplanar = true
	cardboard.uv1_scale = Vector3(0.8, 0.8, 0.8)
	cardboard.roughness = 0.95
	ResourceSaver.save(cardboard, "res://assets/materials/package_cardboard.tres")
	_materials.cardboard = load("res://assets/materials/package_cardboard.tres")
	_materials.tape = _flat_material("package_tape", Color(0.85, 0.72, 0.5), 0.35)
	_materials.paper = _flat_material("package_label", Color(0.96, 0.95, 0.9), 0.9)
	var highlight := StandardMaterial3D.new()
	highlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	highlight.albedo_color = Color(1.0, 0.85, 0.15)
	highlight.no_depth_test = true
	highlight.render_priority = 5
	ResourceSaver.save(highlight, "res://assets/materials/grab_highlight.tres")
	_materials.highlight = load("res://assets/materials/grab_highlight.tres")

	var stamina := ShaderMaterial.new()
	stamina.shader = load(STAMINA_SHADER)
	stamina.render_priority = 10
	ResourceSaver.save(stamina, "res://assets/materials/stamina_bar.tres")
	_materials.stamina = load("res://assets/materials/stamina_bar.tres")

#endregion


#region Helpers de escena

func _add(parent: Node, child: Node, child_name: String = "") -> Node:
	if child_name != "":
		child.name = child_name
	parent.add_child(child)
	child.owner = _owner
	return child


func _mesh(parent: Node, node_name: String, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	return _add(parent, mi, node_name)


func _box_mesh(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _sphere_mesh(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m


func _block(parent: Node, node_name: String, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = rot_deg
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


func _label(parent: Node, node_name: String, text: String, pos: Vector3, font_size: int = 72) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.font_size = font_size
	l.outline_size = font_size / 5
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.modulate = Color(1, 0.96, 0.85)
	l.outline_modulate = Color(0.08, 0.08, 0.1)
	return _add(parent, l, node_name)

#endregion


#region Player

func _audio(parent: Node, node_name: String, stream: AudioStream, volume_db: float = 0.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = volume_db
	p.unit_size = 6.0
	p.max_polyphony = 2
	p.position = Vector3(0, 0.3, 0)
	return _add(parent, p, node_name)


func _build_player() -> void:
	var root := CharacterBody3D.new()
	root.name = "Player"
	root.set_script(load(PLAYER_SCRIPT))
	root.collision_layer = LAYER_PLAYER
	root.collision_mask = LAYER_WORLD | LAYER_PROPS | LAYER_PACKAGE
	root.floor_max_angle = deg_to_rad(45.0)
	root.floor_constant_speed = true
	root.floor_block_on_wall = false
	_owner = root

	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	col.shape = capsule
	col.position = Vector3(0, 0.9, 0)
	_add(root, col, "CollisionShape3D")

	# --- Muñeco placeholder (mira hacia -Z) ---
	var model: Node3D = _add(root, Node3D.new(), "Model")
	var visual: Node3D = _add(model, Node3D.new(), "Visual")

	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.35
	body_mesh.height = 1.8
	_mesh(visual, "Body", body_mesh, Vector3(0, 0.9, 0), _materials.uniform)

	# Gorra de Envíos Rayo: la visera marca hacia dónde mira.
	var cap: Node3D = _add(visual, Node3D.new(), "Cap")
	cap.position = Vector3(0, 1.66, 0)
	var crown := CylinderMesh.new()
	crown.top_radius = 0.3
	crown.bottom_radius = 0.37
	crown.height = 0.2
	_mesh(cap, "Crown", crown, Vector3(0, 0.06, 0), _materials.navy)
	var top := SphereMesh.new()
	top.radius = 0.3
	top.height = 0.3
	top.is_hemisphere = true
	_mesh(cap, "Top", top, Vector3(0, 0.16, 0), _materials.navy)
	_mesh(cap, "Brim", _box_mesh(Vector3(0.5, 0.04, 0.34)), Vector3(0, -0.02, -0.4), _materials.navy, Vector3(-6, 0, 0))
	_mesh(cap, "Logo", _box_mesh(Vector3(0.14, 0.12, 0.04)), Vector3(0, 0.07, -0.33), _materials.uniform, Vector3(0, 0, 20))

	# Ojos (también ayudan a ver la orientación).
	for side: int in [-1, 1]:
		var eye := _mesh(visual, "Eye" + ("L" if side < 0 else "R"), _sphere_mesh(0.075), Vector3(0.12 * side, 1.43, -0.3), _materials.eye_white)
		_mesh(eye, "Pupil", _sphere_mesh(0.04), Vector3(0, 0, -0.055), _materials.eye_pupil)

	# Mochila de reparto a la espalda.
	_mesh(visual, "Backpack", _box_mesh(Vector3(0.5, 0.55, 0.28)), Vector3(0, 1.05, 0.38), _materials.navy)
	# Manos flotantes placeholder (se agarran al paquete al cargar).
	_mesh(visual, "HandL", _sphere_mesh(0.11), Vector3(-0.45, 0.85, -0.05), _materials.uniform)
	_mesh(visual, "HandR", _sphere_mesh(0.11), Vector3(0.45, 0.85, -0.05), _materials.uniform)
	_mesh(visual, "BackpackStripe", _box_mesh(Vector3(0.52, 0.08, 0.29)), Vector3(0, 1.12, 0.38), _materials.uniform)

	# Barra de stamina (aparece solo cuando no está llena).
	var bar := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.12)
	bar.mesh = quad
	bar.material_override = _materials.stamina
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.position = Vector3(0, 2.3, 0)
	_add(root, bar, "StaminaBar")

	# Cámara.
	var rig := Node3D.new()
	rig.set_script(load(CAMERA_SCRIPT))
	rig.position = Vector3(0, 1.55, 0)
	_add(root, rig, "CameraRig")
	var arm := SpringArm3D.new()
	var arm_shape := SphereShape3D.new()
	arm_shape.radius = 0.25
	arm.shape = arm_shape
	arm.spring_length = 4.5
	arm.collision_mask = LAYER_WORLD
	arm.margin = 0.05
	_add(rig, arm, "SpringArm3D")
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.current = true
	_add(arm, cam, "Camera3D")

	# Sonido.
	var audio: Node3D = _add(root, Node3D.new(), "Audio")
	var steps := AudioStreamRandomizer.new()
	for i in 4:
		steps.add_stream(-1, load("res://assets/audio/sfx/footstep_%02d.wav" % (i + 1)))
	steps.random_pitch = 1.12
	steps.random_volume_offset_db = 2.0
	ResourceSaver.save(steps, "res://assets/audio/sfx/footsteps.tres")
	_audio(audio, "Footstep", load("res://assets/audio/sfx/footsteps.tres"), -4.0)
	var jump_stream := AudioStreamRandomizer.new()
	jump_stream.add_stream(-1, load("res://assets/audio/sfx/jump.wav"))
	jump_stream.random_pitch = 1.08
	_audio(audio, "Jump", jump_stream, -6.0)
	_audio(audio, "Land", load("res://assets/audio/sfx/land.wav"), -2.0)
	_audio(audio, "LandHeavy", load("res://assets/audio/sfx/land_heavy.wav"), 0.0)

	_save(root, PLAYER_SCENE)

#endregion


#region Package

func _flat_label(parent: Node, node_name: String, text: String, pos: Vector3, rot_deg: Vector3, font_size: int, color: Color, width: float = 0.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.rotation_degrees = rot_deg
	l.font_size = font_size
	l.pixel_size = 0.004
	l.modulate = color
	l.outline_size = 0
	l.double_sided = false
	l.shaded = true
	if width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.width = width
	return _add(parent, l, node_name)


func _build_package() -> void:
	var size := Vector3(1.2, 1.0, 1.0)
	var root := RigidBody3D.new()
	root.name = "Package"
	root.set_script(load(PACKAGE_SCRIPT))
	root.mass = 25.0
	root.collision_layer = LAYER_PACKAGE
	root.collision_mask = LAYER_WORLD | LAYER_PLAYER | LAYER_PROPS | LAYER_PACKAGE
	root.continuous_cd = true
	root.angular_damp = 0.5
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.08
	root.physics_material_override = pm
	_owner = root

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	_add(root, col, "CollisionShape3D")

	var visual: Node3D = _add(root, Node3D.new(), "Visual")
	_mesh(visual, "Box", _box_mesh(size), Vector3.ZERO, _materials.cardboard)
	# Cinta de embalar: por arriba y bajando por los lados cortos.
	_mesh(visual, "TapeTop", _box_mesh(Vector3(size.x + 0.01, 0.012, 0.22)), Vector3(0, size.y * 0.5, 0), _materials.tape)
	_mesh(visual, "TapeLeft", _box_mesh(Vector3(0.012, size.y * 0.45, 0.22)), Vector3(-size.x * 0.5, size.y * 0.27, 0), _materials.tape)
	_mesh(visual, "TapeRight", _box_mesh(Vector3(0.012, size.y * 0.45, 0.22)), Vector3(size.x * 0.5, size.y * 0.27, 0), _materials.tape)
	# Etiqueta de envío en la tapa.
	_mesh(visual, "ShippingLabel", _box_mesh(Vector3(0.46, 0.006, 0.3)), Vector3(0.3, size.y * 0.5 + 0.004, 0.28), _materials.paper)
	_flat_label(visual, "ShippingText", "ENVÍOS RAYO S.L.\nPara: Sr. Gómez\nÚltimo Refugio\nFin del Mapa", Vector3(0.3, size.y * 0.5 + 0.009, 0.28), Vector3(-90, 0, 0), 22, Color(0.1, 0.1, 0.12))
	# "FRÁGIL" en las dos caras grandes.
	var red := Color(0.78, 0.1, 0.08)
	_flat_label(visual, "FragileFront", "FRÁGIL", Vector3(0, 0.27, -size.z * 0.5 - 0.003), Vector3(0, 180, -6), 64, red)
	_flat_label(visual, "FragileBack", "FRÁGIL", Vector3(0, 0.27, size.z * 0.5 + 0.003), Vector3(0, 0, 5), 64, red)
	_flat_label(visual, "UpFront", "↑ ESTE LADO ARRIBA ↑", Vector3(0, -0.3, -size.z * 0.5 - 0.003), Vector3(0, 180, 0), 26, Color(0.15, 0.12, 0.1))
	_flat_label(visual, "UpBack", "↑ ESTE LADO ARRIBA ↑", Vector3(0, -0.3, size.z * 0.5 + 0.003), Vector3.ZERO, 26, Color(0.15, 0.12, 0.1))
	# Pegatina del rayo en los lados cortos.
	for side: int in [-1, 1]:
		_mesh(visual, "Sticker" + ("L" if side < 0 else "R"), _box_mesh(Vector3(0.01, 0.2, 0.14)), Vector3(side * (size.x * 0.5 + 0.004), -0.18, 0), _materials.uniform, Vector3(25, 0, 0))

	# Puntos de agarre: centro de cada cara lateral. El anillo amarillo marca el que tienes a mano.
	var points: Node3D = _add(root, Node3D.new(), "GrabPoints")
	var defs: Array = [["Left", Vector3(-size.x * 0.5, 0, 0), Vector3(0, 0, 90)], ["Right", Vector3(size.x * 0.5, 0, 0), Vector3(0, 0, 90)],
		["Front", Vector3(0, 0, -size.z * 0.5), Vector3(90, 0, 0)], ["Back", Vector3(0, 0, size.z * 0.5), Vector3(90, 0, 0)]]
	for def: Array in defs:
		var marker := Marker3D.new()
		marker.position = def[1]
		marker.gizmo_extents = 0.2
		_add(points, marker, def[0])
		var ring := TorusMesh.new()
		ring.inner_radius = 0.13
		ring.outer_radius = 0.18
		var ring_mesh := _mesh(marker, "Highlight", ring, Vector3.ZERO, _materials.highlight, def[2])
		ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_mesh.visible = false

	var prompt := Label3D.new()
	prompt.text = "Agarrar  [E / RB]"
	prompt.font_size = 40
	prompt.outline_size = 10
	prompt.pixel_size = 0.005
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.no_depth_test = true
	prompt.modulate = Color(1, 0.9, 0.3)
	prompt.outline_modulate = Color(0.08, 0.08, 0.1)
	prompt.visible = false
	_add(root, prompt, "GrabPrompt")

	var audio: Node3D = _add(root, Node3D.new(), "Audio")
	_audio(audio, "Grab", load("res://assets/audio/sfx/grab.wav"), -4.0)
	_audio(audio, "Throw", load("res://assets/audio/sfx/throw.wav"), -6.0)
	var hits := AudioStreamRandomizer.new()
	for i in 3:
		hits.add_stream(-1, load("res://assets/audio/sfx/package_hit_%02d.wav" % (i + 1)))
	hits.random_pitch = 1.1
	ResourceSaver.save(hits, "res://assets/audio/sfx/package_hits.tres")
	_audio(audio, "Impact", load("res://assets/audio/sfx/package_hits.tres"), -2.0)
	_audio(audio, "ImpactHeavy", load("res://assets/audio/sfx/package_hit_heavy.wav"), 0.0)

	_save(root, PACKAGE_SCENE)

#endregion


#region TestLevel

func _ramp(parent: Node, node_name: String, angle_deg: float, height: float, width: float, x: float, z_start: float, mat: Material) -> void:
	var a: float = deg_to_rad(angle_deg)
	var run: float = height / tan(a)
	var thickness: float = 0.4
	var slope_len: float = sqrt(run * run + height * height)
	var mid := Vector3(x, height * 0.5, z_start - run * 0.5)
	var normal := Vector3(0, cos(a), sin(a))
	_block(parent, node_name, Vector3(width, thickness, slope_len), mid - normal * thickness * 0.5, mat, Vector3(angle_deg, 0, 0))
	_block(parent, node_name + "Top", Vector3(width, height, 3.0), Vector3(x, height * 0.5, z_start - run - 1.5), mat)


func _stairs(parent: Node, node_name: String, step_height: float, steps: int, x: float, z_start: float, mat: Material) -> void:
	var depth: float = 0.45
	var width: float = 3.0
	var group: Node3D = _add(parent, Node3D.new(), node_name)
	for i in steps:
		var h: float = step_height * (i + 1)
		_block(group, "Step%02d" % (i + 1), Vector3(width, h, depth), Vector3(x, h * 0.5, z_start - depth * (i + 0.5)), mat)
	var top_h: float = step_height * steps
	_block(group, "Top", Vector3(width, top_h, 3.0), Vector3(x, top_h * 0.5, z_start - depth * steps - 1.5), mat)


func _prop_box(parent: Node, node_name: String, size: float, pos: Vector3, mass: float, mat: Material, yaw_deg: float = 0.0, friction: float = 0.7) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = mass
	body.position = pos
	body.rotation_degrees = Vector3(0, yaw_deg, 0)
	body.collision_layer = LAYER_PROPS
	body.collision_mask = LAYER_WORLD | LAYER_PLAYER | LAYER_PROPS | LAYER_PACKAGE
	var pm := PhysicsMaterial.new()
	pm.friction = friction
	body.physics_material_override = pm
	_add(parent, body, node_name)
	_mesh(body, "Mesh", _box_mesh(Vector3.ONE * size), Vector3.ZERO, mat)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * size
	col.shape = shape
	_add(body, col, "Collision")
	return body


func _prop_barrel(parent: Node, node_name: String, pos: Vector3, lying: bool) -> void:
	var body := RigidBody3D.new()
	body.mass = 12.0
	body.position = pos
	body.rotation_degrees = Vector3(0, 0, 90) if lying else Vector3.ZERO
	body.collision_layer = LAYER_PROPS
	body.collision_mask = LAYER_WORLD | LAYER_PLAYER | LAYER_PROPS | LAYER_PACKAGE
	_add(parent, body, node_name)
	var m := CylinderMesh.new()
	m.top_radius = 0.35
	m.bottom_radius = 0.35
	m.height = 1.0
	_mesh(body, "Mesh", m, Vector3.ZERO, _materials.barrel)
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.35
	shape.height = 1.0
	col.shape = shape
	_add(body, col, "Collision")


func _prop_ball(parent: Node, node_name: String, pos: Vector3) -> void:
	var body := RigidBody3D.new()
	body.mass = 3.0
	body.position = pos
	body.collision_layer = LAYER_PROPS
	body.collision_mask = LAYER_WORLD | LAYER_PLAYER | LAYER_PROPS | LAYER_PACKAGE
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.5
	pm.friction = 0.5
	body.physics_material_override = pm
	body.angular_damp = 0.6
	_add(parent, body, node_name)
	_mesh(body, "Mesh", _sphere_mesh(0.4), Vector3.ZERO, _materials.ball)
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.4
	col.shape = shape
	_add(body, col, "Collision")


func _build_test_level() -> void:
	var root := Node3D.new()
	root.name = "TestLevel"
	_owner = root

	# --- Ambiente: cielo de apocalipsis suave ---
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.3, 0.4, 0.6)
	sky_mat.sky_horizon_color = Color(0.92, 0.66, 0.48)
	sky_mat.ground_horizon_color = Color(0.92, 0.66, 0.48)
	sky_mat.ground_bottom_color = Color(0.22, 0.18, 0.16)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.1
	env.ssao_enabled = true
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.86, 0.68, 0.52)
	env.fog_density = 0.0028
	env.fog_sky_affect = 0.4
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_add(root, world_env, "WorldEnvironment")

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	_add(root, sun, "Sun")

	# --- Suelo y bordes ---
	var geo: Node3D = _add(root, Node3D.new(), "Geometry")
	_block(geo, "Floor", Vector3(90, 1, 90), Vector3(0, -0.5, 0), _materials.floor)
	# Muros de 3 m: aún no hay muerte por caída (v3), así que mejor no poder salir.
	_block(geo, "WallNorth", Vector3(92, 3, 1), Vector3(0, 1.5, -45.5), _materials.wall)
	_block(geo, "WallSouth", Vector3(92, 3, 1), Vector3(0, 1.5, 45.5), _materials.wall)
	_block(geo, "WallWest", Vector3(1, 3, 90), Vector3(-45.5, 1.5, 0), _materials.wall)
	_block(geo, "WallEast", Vector3(1, 3, 90), Vector3(45.5, 1.5, 0), _materials.wall)

	var labels: Node3D = _add(root, Node3D.new(), "Labels")
	_label(labels, "Title", "EL PAQUETE\nZona de pruebas · v2", Vector3(2.5, 6.5, -16), 128)

	# --- Rampas (oeste) ---
	var ramps: Node3D = _add(geo, Node3D.new(), "Ramps")
	var ramp_defs: Array = [[15.0, -22.0, "15°"], [30.0, -18.0, "30°"], [44.0, -14.0, "44°\n(límite)"], [55.0, -10.0, "55°\n(demasiado)"]]
	for def: Array in ramp_defs:
		var angle: float = def[0]
		var x: float = def[1]
		_ramp(ramps, "Ramp%d" % int(angle), angle, 2.5, 3.0, x, -4.0, _materials.ramp)
		_label(labels, "RampLabel%d" % int(angle), "Rampa " + str(def[2]), Vector3(x, 1.6, -2.2), 56)

	# --- Escaleras (centro) ---
	var stairs: Node3D = _add(geo, Node3D.new(), "Stairs")
	var stair_defs: Array = [[0.2, 10, -2.0, "Escalón 20 cm"], [0.35, 6, 2.5, "Escalón 35 cm"], [0.5, 4, 7.0, "Escalón 50 cm\n(salta)"]]
	for def: Array in stair_defs:
		var sh: float = def[0]
		var x: float = def[2]
		_stairs(stairs, "Stairs%d" % int(sh * 100), sh, def[1], x, -6.0, _materials.stairs)
		_label(labels, "StairsLabel%d" % int(sh * 100), def[3], Vector3(x, 1.6, -4.4), 56)

	# --- Parkour de saltos (este) ---
	var jumps: Node3D = _add(geo, Node3D.new(), "Jumps")
	# [altura, largo, hueco antes]
	var jump_defs: Array = [[0.6, 2.0, 0.0], [1.2, 2.0, 1.5], [1.8, 2.0, 2.0], [1.8, 2.0, 3.0], [1.8, 2.5, 4.2], [2.6, 3.0, 2.0]]
	var z: float = -2.0
	var index: int = 1
	for def: Array in jump_defs:
		var h: float = def[0]
		var length: float = def[1]
		z -= def[2]
		_block(jumps, "Platform%d" % index, Vector3(2.5, h, length), Vector3(18.0, h * 0.5, z - length * 0.5), _materials.jump)
		if def[2] >= 4.0:
			_label(labels, "SprintJumpLabel", "Hueco 4,2 m\n¡Salta corriendo!", Vector3(18.0, h + 1.4, z + def[2] * 0.5), 48)
		z -= length
		index += 1
	_label(labels, "JumpsLabel", "Saltos", Vector3(18.0, 1.8, -0.5), 56)

	# --- Cámara: túnel y bosque de columnas (suroeste) ---
	var cam_test: Node3D = _add(geo, Node3D.new(), "CameraTest")
	_block(cam_test, "TunnelWallL", Vector3(0.5, 2.4, 12), Vector3(-20.25, 1.2, 14), _materials.tunnel)
	_block(cam_test, "TunnelWallR", Vector3(0.5, 2.4, 12), Vector3(-15.75, 1.2, 14), _materials.tunnel)
	_block(cam_test, "TunnelRoof", Vector3(5.0, 0.5, 12), Vector3(-18.0, 2.65, 14), _materials.tunnel)
	_label(labels, "TunnelLabel", "Túnel\n(prueba de cámara)", Vector3(-18.0, 4.0, 7.2), 56)
	for ix in 3:
		for iz in 3:
			var px: float = -10.0 + ix * 2.6 + (0.6 if iz % 2 == 1 else 0.0)
			var pz: float = 10.0 + iz * 2.8
			_block(cam_test, "Pillar%d%d" % [ix, iz], Vector3(0.8, 4.0, 0.8), Vector3(px, 2.0, pz), _materials.wall)
	_label(labels, "PillarsLabel", "Columnas", Vector3(-7.4, 5.0, 9.0), 56)

	# --- Cajas físicas (sureste) ---
	var props: Node3D = _add(root, Node3D.new(), "Props")
	var small_positions: Array = [Vector3(4, 0.25, 9), Vector3(5, 0.25, 9.6), Vector3(4.6, 0.75, 9.3), Vector3(6.2, 0.25, 10.4), Vector3(3.4, 0.25, 11), Vector3(5.5, 0.25, 11.5)]
	for i in small_positions.size():
		_prop_box(props, "SmallBox%d" % (i + 1), 0.5, small_positions[i], 4.0, _materials.crate, i * 23.0)
	var medium_positions: Array = [Vector3(9, 0.5, 9), Vector3(10.5, 0.5, 11), Vector3(8.5, 0.5, 13)]
	for i in medium_positions.size():
		_prop_box(props, "MediumBox%d" % (i + 1), 1.0, medium_positions[i], 15.0, _materials.crate, i * 17.0)
	# 60 kg: andando no se mueve, esprintando cede despacio.
	_prop_box(props, "HeavyBox1", 1.5, Vector3(14, 0.75, 10), 60.0, _materials.crate_heavy, 0.0, 0.5)
	_prop_box(props, "HeavyBox2", 1.5, Vector3(14.5, 0.75, 13.5), 60.0, _materials.crate_heavy, 30.0, 0.5)
	_label(labels, "HeavyLabel", "60 kg\n(esprinta)", Vector3(14.2, 2.4, 11.8), 48)
	# Pirámide para derribar.
	var stack_x: float = 6.0
	var stack_z: float = 17.0
	var row_counts: Array = [3, 2, 1]
	for row in row_counts.size():
		var count: int = row_counts[row]
		for i in count:
			var px: float = stack_x + (i - (count - 1) * 0.5) * 1.02
			_prop_box(props, "Stack%d_%d" % [row, i], 1.0, Vector3(px, 0.5 + row * 1.0, stack_z), 8.0, _materials.crate)
	_prop_barrel(props, "Barrel1", Vector3(1.0, 0.5, 13.0), false)
	_prop_barrel(props, "Barrel2", Vector3(2.0, 0.5, 14.0), false)
	_prop_barrel(props, "Barrel3", Vector3(0.5, 0.35, 16.0), true)
	_prop_ball(props, "Ball1", Vector3(-2.0, 0.4, 12.0))
	_prop_ball(props, "Ball2", Vector3(-3.0, 0.4, 14.0))
	_prop_ball(props, "Ball3", Vector3(-1.5, 0.4, 16.0))
	_label(labels, "PropsLabel", "Cajas físicas\n(empújalas)", Vector3(8.0, 3.2, 8.0), 56)

	# --- v2: zona de carga (puerta estrecha y viga baja para engancharse) ---
	var carry: Node3D = _add(geo, Node3D.new(), "CarryCourse")
	_block(carry, "DoorWallL", Vector3(4.0, 2.6, 0.5), Vector3(-3.0, 1.3, 26.0), _materials.wall)
	_block(carry, "DoorWallR", Vector3(4.0, 2.6, 0.5), Vector3(2.6, 1.3, 26.0), _materials.wall)
	_label(labels, "DoorLabel", "Puerta estrecha\n(1,6 m)", Vector3(-0.2, 3.6, 25.6), 48)
	_block(carry, "GapPostL", Vector3(1.6, 2.6, 0.5), Vector3(9.25, 1.3, 26.0), _materials.ramp)
	_block(carry, "GapPostR", Vector3(1.6, 2.6, 0.5), Vector3(11.75, 1.3, 26.0), _materials.ramp)
	_label(labels, "GapLabel", "Hueco 0,9 m\n(tú cabes, el paquete no)", Vector3(10.5, 3.6, 25.6), 44)

	# --- El paquete ---
	var package: Node3D = (load(PACKAGE_SCENE) as PackedScene).instantiate()
	package.position = Vector3(0, 0.5, 0.5)
	_add(root, package, "Package")

	# --- Jugador ---
	var spawn := Marker3D.new()
	spawn.position = Vector3(0, 0, 4)
	_add(root, spawn, "PlayerSpawn")
	var player: Node3D = (load(PLAYER_SCENE) as PackedScene).instantiate()
	player.position = spawn.position
	_add(root, player, "Player")

	_save(root, LEVEL_SCENE)

#endregion


func _save(root: Node, path: String) -> void:
	var packed := PackedScene.new()
	var err: Error = packed.pack(root)
	assert(err == OK, "No se pudo empaquetar " + path)
	err = ResourceSaver.save(packed, path)
	assert(err == OK, "No se pudo guardar " + path)
	print("  guardado ", path)
	root.free()
