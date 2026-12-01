extends SceneTree
## Constructor de escenas: Input Map, autoloads, materiales, Player, Package, explosión,
## DeathZone, HUD, pantalla de derrota y TestLevel.
##
## Uso (desde la carpeta del proyecto):
##   godot --headless --import
##   godot --headless -s tools/build_scenes.gd
##
## OJO: sobrescribe todas esas escenas. Si ya las has retocado en el editor, no lo vuelvas
## a ejecutar (o haz copia antes).

const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_PROPS: int = 4
const LAYER_PACKAGE: int = 8

const GRID_SHADER: String = "res://assets/shaders/prototype_grid.gdshader"
const STAMINA_SHADER: String = "res://assets/shaders/stamina_bar.gdshader"
const PLAYER_SCRIPT: String = "res://scripts/player/player.gd"
const CAMERA_SCRIPT: String = "res://scripts/player/camera_rig.gd"
const PLAYER_SCENE: String = "res://scenes/player/player.tscn"
const PLAYER_MODEL: String = "res://assets/models/repartidor.glb"
const PACKAGE_MODEL: String = "res://assets/models/paquete.glb"
const CART_MODEL: String = "res://assets/models/carretilla.glb"
const CART_SCRIPT: String = "res://scripts/package/cart.gd"
const CART_SCENE: String = "res://scenes/package/cart.tscn"
const LEVEL_SCENE: String = "res://scenes/levels/test_level.tscn"
const PACKAGE_SCRIPT: String = "res://scripts/package/package.gd"
const PACKAGE_SCENE: String = "res://scenes/package/package.tscn"
const EXPLOSION_SCRIPT: String = "res://scripts/package/package_explosion.gd"
const EXPLOSION_SCENE: String = "res://scenes/package/package_explosion.tscn"
const DEATH_ZONE_SCRIPT: String = "res://scripts/hazards/death_zone.gd"
const DEATH_ZONE_SCENE: String = "res://scenes/hazards/death_zone.tscn"
const HUD_SCRIPT: String = "res://scripts/ui/hud.gd"
const HUD_SCENE: String = "res://scenes/ui/hud.tscn"
const DEFEAT_SCRIPT: String = "res://scripts/ui/defeat_screen.gd"
const DEFEAT_SCENE: String = "res://scenes/ui/defeat_screen.tscn"
const NET_BODY_SCRIPT: String = "res://scripts/net/net_rigid_body.gd"
const LEVEL_SCRIPT: String = "res://scripts/levels/level.gd"
const MENU_SCRIPT: String = "res://scripts/ui/main_menu.gd"
const MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const ALWAYS := SceneReplicationConfig.REPLICATION_MODE_ALWAYS
const ON_CHANGE := SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE

var _owner: Node
var _materials: Dictionary = {}


func _initialize() -> void:
	_setup_input_map()
	_build_materials()
	_build_player()
	_build_package()
	_build_cart()
	_build_explosion()
	_build_death_zone()
	_build_hud()
	_build_defeat_screen()
	_build_main_menu()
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
	_action("shout", [_key(KEY_Q), _joy_button(JOY_BUTTON_Y)])
	ProjectSettings.set_setting("autoload/NetworkManager", "*res://scripts/autoload/network_manager.gd")
	ProjectSettings.set_setting("autoload/GameManager", "*res://scripts/autoload/game_manager.gd")
	ProjectSettings.set_setting("application/run/main_scene", MENU_SCENE)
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
	l.outline_size = int(font_size / 5.0)
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.modulate = Color(1, 0.96, 0.85)
	l.outline_modulate = Color(0.08, 0.08, 0.1)
	return _add(parent, l, node_name)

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
	var scene_root := CharacterBody3D.new()
	scene_root.name = "Player"
	scene_root.set_script(load(PLAYER_SCRIPT))
	scene_root.collision_layer = LAYER_PLAYER
	scene_root.collision_mask = LAYER_WORLD | LAYER_PROPS | LAYER_PACKAGE
	scene_root.floor_max_angle = deg_to_rad(45.0)
	scene_root.floor_constant_speed = true
	scene_root.floor_block_on_wall = false
	_owner = scene_root

	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	col.shape = capsule
	col.position = Vector3(0, 0.9, 0)
	_add(scene_root, col, "CollisionShape3D")

	# --- Modelo del repartidor (Blender, assets/models/repartidor.glb) ---
	# El .glb mira a +Z; el jugador mira a -Z, así que va girado 180°.
	# Brazos y piernas son piezas aparte (pivote en hombro/cadera) que el script mueve.
	var model: Node3D = _add(scene_root, Node3D.new(), "Model")
	var visual: Node3D = _add(model, Node3D.new(), "Visual")
	var mesh: Node3D = (load(PLAYER_MODEL) as PackedScene).instantiate()
	mesh.rotation_degrees = Vector3(0, 180, 0)
	_add(visual, mesh, "Repartidor")

	# Barra de stamina (aparece solo cuando no está llena).
	var bar := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.12)
	bar.mesh = quad
	bar.material_override = _materials.stamina
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.position = Vector3(0, 2.3, 0)
	_add(scene_root, bar, "StaminaBar")

	# Cámara.
	var rig := Node3D.new()
	rig.set_script(load(CAMERA_SCRIPT))
	rig.position = Vector3(0, 1.55, 0)
	_add(scene_root, rig, "CameraRig")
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
	var audio: Node3D = _add(scene_root, Node3D.new(), "Audio")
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

	# Nombre sobre la cabeza (solo se ve en los repartidores de los demás).
	var name_label := Label3D.new()
	name_label.text = "Repartidor"
	name_label.position = Vector3(0, 2.5, 0)
	name_label.font_size = 40
	name_label.outline_size = 10
	name_label.pixel_size = 0.005
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.no_depth_test = true
	name_label.outline_modulate = Color(0.05, 0.05, 0.08)
	_add(scene_root, name_label, "NameLabel")

	# Bocadillo de los gritos (v5).
	var bubble := Label3D.new()
	bubble.text = "¡AQUÍ!"
	bubble.position = Vector3(0, 2.85, 0)
	bubble.font_size = 72
	bubble.outline_size = 30
	bubble.pixel_size = 0.005
	bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bubble.no_depth_test = true
	bubble.modulate = Color(0.08, 0.08, 0.1)
	bubble.outline_modulate = Color(1, 0.98, 0.9)
	bubble.visible = false
	_add(scene_root, bubble, "ShoutBubble")

	# Red: el dueño de cada repartidor replica su estado a los demás.
	_synchronizer(scene_root, [
		[".:net_position", ALWAYS], [".:net_yaw", ALWAYS], [".:net_velocity", ALWAYS],
		[".:stamina", ALWAYS], [".:net_on_floor", ON_CHANGE], [".:is_sprinting", ON_CHANGE],
		[".:is_exhausted", ON_CHANGE], [".:carry_target", ON_CHANGE], [".:carry_point", ON_CHANGE],
		[".:is_dead", ON_CHANGE],
	])
	var scream := _audio(audio, "Scream", load("res://assets/audio/sfx/fall_scream.wav"), 0.0)
	scream.unit_size = 30.0
	var shout_player := _audio(audio, "Shout", load("res://assets/audio/sfx/shout.wav"), 0.0)
	shout_player.unit_size = 25.0
	shout_player.position = Vector3(0, 1.6, 0)

	_save(scene_root, PLAYER_SCENE)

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
	var size := Vector3(1.2, 1.2, 1.2)
	var scene_root := RigidBody3D.new()
	scene_root.name = "Package"
	scene_root.set_script(load(PACKAGE_SCRIPT))
	scene_root.mass = 40.0
	scene_root.collision_layer = LAYER_PACKAGE
	scene_root.collision_mask = LAYER_WORLD | LAYER_PLAYER | LAYER_PROPS | LAYER_PACKAGE
	scene_root.continuous_cd = true
	scene_root.angular_damp = 0.5
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.08
	scene_root.physics_material_override = pm
	_owner = scene_root

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	_add(scene_root, col, "CollisionShape3D")

	# Modelo de Blender (assets/models/paquete.glb): origen en la base, así que baja medio lado.
	var visual: Node3D = _add(scene_root, Node3D.new(), "Visual")
	var model: Node3D = (load(PACKAGE_MODEL) as PackedScene).instantiate()
	model.position = Vector3(0, -size.y * 0.5, 0)
	_add(visual, model, "Paquete")

	# Puntos de agarre: las asas recortadas de los lados (a 0,85 m del suelo) y el centro de
	# las caras delantera y trasera. El anillo amarillo marca el que tienes a mano.
	var handle_y: float = 0.85 - size.y * 0.5
	var points: Node3D = _add(scene_root, Node3D.new(), "GrabPoints")
	var defs: Array = [["Left", Vector3(-size.x * 0.5, handle_y, 0), Vector3(0, 0, 90)], ["Right", Vector3(size.x * 0.5, handle_y, 0), Vector3(0, 0, 90)],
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
	_add(scene_root, prompt, "GrabPrompt")

	var audio: Node3D = _add(scene_root, Node3D.new(), "Audio")
	_audio(audio, "Grab", load("res://assets/audio/sfx/grab.wav"), -4.0)
	_audio(audio, "Throw", load("res://assets/audio/sfx/throw.wav"), -6.0)
	var hits := AudioStreamRandomizer.new()
	for i in 3:
		hits.add_stream(-1, load("res://assets/audio/sfx/package_hit_%02d.wav" % (i + 1)))
	hits.random_pitch = 1.1
	ResourceSaver.save(hits, "res://assets/audio/sfx/package_hits.tres")
	_audio(audio, "Impact", load("res://assets/audio/sfx/package_hits.tres"), -2.0)
	_audio(audio, "ImpactHeavy", load("res://assets/audio/sfx/package_hit_heavy.wav"), 0.0)
	_audio(audio, "Crunch", load("res://assets/audio/sfx/package_crunch.wav"), -2.0)

	# Red: lo simula el host; los clientes reciben posición, rotación e integridad.
	_synchronizer(scene_root, [[".:net_position", ALWAYS], [".:net_rotation", ALWAYS], [".:integrity", ON_CHANGE], [".:carrier_count", ON_CHANGE]])

	_save(scene_root, PACKAGE_SCENE)

#endregion


#region Carretilla (v5)

func _cart_shape(parent: Node, node_name: String, shape: Shape3D, pos: Vector3) -> void:
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = pos
	_add(parent, col, node_name)


func _build_cart() -> void:
	var scene_root := RigidBody3D.new()
	scene_root.name = "Cart"
	scene_root.set_script(load(CART_SCRIPT))
	scene_root.mass = 20.0
	scene_root.collision_layer = LAYER_PROPS
	scene_root.collision_mask = LAYER_WORLD | LAYER_PLAYER | LAYER_PROPS | LAYER_PACKAGE
	scene_root.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	scene_root.center_of_mass = Vector3(0, 0.14, 0)
	scene_root.angular_damp = 0.4
	# Sin rozamiento: las "ruedas" (agarre lateral y rodadura) las hace el script.
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0
	pm.bounce = 0.0
	scene_root.physics_material_override = pm
	_owner = scene_root
	# Sujeción: sin levantar (va sobre ruedas), solo gira en horizontal (puede volcar).
	scene_root.set("lift_factor", 0.0)
	scene_root.set("yaw_only_orientation", true)
	scene_root.set("hold_stiffness", 90.0)
	scene_root.set("rotation_stiffness", 6.0)
	scene_root.set("rotation_damping", 3.0)
	scene_root.set("break_distance", 1.2)
	scene_root.set("carry_speed_factor", 1.15)
	scene_root.set("prompt_text", "Empujar  [E / RB]")

	# La plataforma va primero (de ella sale la inercia). Delante = +Z, asa detrás (-Z).
	var platform := BoxShape3D.new()
	platform.size = Vector3(0.64, 0.06, 1.2)
	_cart_shape(scene_root, "Platform", platform, Vector3(0, 0.23, 0))
	for x in [-0.25, 0.25]:
		for z in [-0.47, 0.47]:
			var wheel := SphereShape3D.new()
			wheel.radius = 0.09
			_cart_shape(scene_root, "Wheel%s%s" % ["L" if x < 0 else "R", "B" if z < 0 else "F"], wheel, Vector3(x, 0.09, z))
	for x in [-0.28, 0.28]:
		var post := BoxShape3D.new()
		post.size = Vector3(0.05, 0.86, 0.05)
		_cart_shape(scene_root, "Post%s" % ("L" if x < 0 else "R"), post, Vector3(x, 0.66, -0.57))
	var bar := BoxShape3D.new()
	bar.size = Vector3(0.64, 0.07, 0.07)
	_cart_shape(scene_root, "Bar", bar, Vector3(0, 1.09, -0.57))

	var visual: Node3D = _add(scene_root, Node3D.new(), "Visual")
	_add(visual, (load(CART_MODEL) as PackedScene).instantiate(), "Carretilla")

	var points: Node3D = _add(scene_root, Node3D.new(), "GrabPoints")
	var handle := Marker3D.new()
	handle.position = Vector3(0, 1.09, -0.6)
	_add(points, handle, "Handle")
	var ring := TorusMesh.new()
	ring.inner_radius = 0.13
	ring.outer_radius = 0.18
	var ring_mesh := _mesh(handle, "Highlight", ring, Vector3.ZERO, _materials.highlight, Vector3(90, 0, 0))
	ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_mesh.visible = false

	var prompt := Label3D.new()
	prompt.text = "Empujar  [E / RB]"
	prompt.font_size = 40
	prompt.outline_size = 10
	prompt.pixel_size = 0.005
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.no_depth_test = true
	prompt.modulate = Color(1, 0.9, 0.3)
	prompt.outline_modulate = Color(0.08, 0.08, 0.1)
	prompt.visible = false
	_add(scene_root, prompt, "GrabPrompt")

	var audio: Node3D = _add(scene_root, Node3D.new(), "Audio")
	_audio(audio, "Grab", load("res://assets/audio/sfx/grab.wav"), -6.0)
	_synchronizer(scene_root, [[".:net_position", ALWAYS], [".:net_rotation", ALWAYS], [".:carrier_count", ON_CHANGE]], 1.0 / 30.0)

	_save(scene_root, CART_SCENE)

#endregion


#region Explosión y DeathZone

func _gradient(colors: Array, offsets: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for pt: Vector2 in points:
		c.add_point(pt)
	var tex := CurveTexture.new()
	tex.curve = c
	return tex


func _particle_material(color_alpha: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	if color_alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _particles(parent: Node, node_name: String, amount: int, lifetime: float, process: ParticleProcessMaterial, mesh: Mesh) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.amount = amount
	gp.lifetime = lifetime
	gp.one_shot = true
	gp.explosiveness = 0.95
	gp.emitting = true
	gp.process_material = process
	gp.draw_pass_1 = mesh
	gp.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 14, 16))
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return _add(parent, gp, node_name)


func _build_explosion() -> void:
	var scene_root := Node3D.new()
	scene_root.name = "PackageExplosion"
	scene_root.set_script(load(EXPLOSION_SCRIPT))
	_owner = scene_root

	# Trozos de cartón.
	var debris := ParticleProcessMaterial.new()
	debris.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	debris.emission_sphere_radius = 0.5
	debris.direction = Vector3.UP
	debris.spread = 70.0
	debris.initial_velocity_min = 4.0
	debris.initial_velocity_max = 10.0
	debris.gravity = Vector3(0, -12, 0)
	debris.angular_velocity_min = -540.0
	debris.angular_velocity_max = 540.0
	debris.scale_min = 0.5
	debris.scale_max = 1.6
	var bit := _box_mesh(Vector3(0.24, 0.03, 0.18))
	bit.material = _materials.cardboard
	var debris_node := _particles(scene_root, "Debris", 40, 2.6, debris, bit)
	debris_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# Fogonazo de fuego.
	var fire := ParticleProcessMaterial.new()
	fire.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.4
	fire.spread = 180.0
	fire.initial_velocity_min = 1.5
	fire.initial_velocity_max = 5.0
	fire.gravity = Vector3(0, 3, 0)
	fire.damping_min = 3.0
	fire.damping_max = 5.0
	fire.scale_min = 0.8
	fire.scale_max = 1.6
	fire.scale_curve = _curve([Vector2(0, 0.6), Vector2(0.2, 1.0), Vector2(1, 0.0)])
	fire.color_ramp = _gradient([Color(0.95, 0.55, 0.08, 1), Color(0.85, 0.24, 0.02, 1), Color(0.45, 0.08, 0.02, 0.9), Color(0.15, 0.05, 0.02, 0)], [0.0, 0.25, 0.6, 1.0])
	var fire_ball := _sphere_mesh(0.36)
	fire_ball.material = _particle_material(true)
	_particles(scene_root, "Fire", 40, 0.8, fire, fire_ball)

	# Humo.
	var smoke := ParticleProcessMaterial.new()
	smoke.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.6
	smoke.spread = 180.0
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 2.5
	smoke.gravity = Vector3(0, 1.4, 0)
	smoke.damping_min = 1.0
	smoke.damping_max = 2.0
	smoke.scale_min = 1.0
	smoke.scale_max = 2.0
	smoke.scale_curve = _curve([Vector2(0, 0.4), Vector2(1, 1.0)])
	smoke.color_ramp = _gradient([Color(0.3, 0.28, 0.27, 0.0), Color(0.3, 0.28, 0.27, 0.75), Color(0.55, 0.53, 0.5, 0.0)], [0.0, 0.1, 1.0])
	var puff := _sphere_mesh(0.6)
	puff.material = _particle_material(true)
	var smoke_node := _particles(scene_root, "Smoke", 18, 2.8, smoke, puff)
	smoke_node.explosiveness = 0.8

	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.6, 0.25)
	flash.omni_range = 10.0
	flash.light_energy = 0.0
	flash.position = Vector3(0, 0.6, 0)
	_add(scene_root, flash, "Flash")

	var sound := AudioStreamPlayer3D.new()
	sound.stream = load("res://assets/audio/sfx/explosion.wav")
	sound.unit_size = 20.0
	_add(scene_root, sound, "Sound")

	_save(scene_root, EXPLOSION_SCENE)


func _build_death_zone() -> void:
	var scene_root := Area3D.new()
	scene_root.name = "DeathZone"
	scene_root.set_script(load(DEATH_ZONE_SCRIPT))
	scene_root.collision_layer = 0
	scene_root.collision_mask = LAYER_PLAYER | LAYER_PROPS | LAYER_PACKAGE
	scene_root.monitorable = false
	_owner = scene_root
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(200, 4, 200)
	col.shape = shape
	_add(scene_root, col, "CollisionShape3D")
	_save(scene_root, DEATH_ZONE_SCENE)

#endregion


#region UI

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


func _build_hud() -> void:
	var scene_root := CanvasLayer.new()
	scene_root.name = "HUD"
	scene_root.set_script(load(HUD_SCRIPT))
	_owner = scene_root

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -210
	panel.offset_right = 210
	panel.offset_top = 18
	panel.offset_bottom = 86
	panel.unique_name_in_owner = true
	var panel_style := _style(Color(0.07, 0.08, 0.12, 0.78), 10)
	panel_style.set_content_margin_all(12)
	panel.add_theme_stylebox_override(&"panel", panel_style)
	_add(scene_root, panel, "PackagePanel")

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 6)
	_add(panel, vbox, "VBox")
	var row := HBoxContainer.new()
	_add(vbox, row, "Row")
	var name_label := _ui_label(row, "Name", "📦  PAQUETE · FRÁGIL", 18, Color(1, 0.92, 0.75), 4)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value := _ui_label(row, "IntegrityValue", "100 %", 18, Color.WHITE, 4)
	value.unique_name_in_owner = true

	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 20)
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false
	bar.add_theme_stylebox_override(&"background", _style(Color(0.2, 0.2, 0.25), 6))
	bar.add_theme_stylebox_override(&"fill", _style(Color(0.35, 0.8, 0.35), 6))
	bar.unique_name_in_owner = true
	_add(vbox, bar, "IntegrityBar")

	# v4: jugadores conectados (arriba a la izquierda) y aviso mientras conecta.
	var net := RichTextLabel.new()
	net.bbcode_enabled = true
	net.fit_content = true
	net.scroll_active = false
	net.position = Vector2(16, 16)
	net.custom_minimum_size = Vector2(460, 0)
	net.size = Vector2(460, 40)
	net.add_theme_font_size_override(&"normal_font_size", 16)
	net.add_theme_font_size_override(&"bold_font_size", 16)
	var net_style := _style(Color(0.07, 0.08, 0.12, 0.7), 8)
	net_style.set_content_margin_all(10)
	net.add_theme_stylebox_override(&"normal", net_style)
	net.unique_name_in_owner = true
	net.visible = false
	_add(scene_root, net, "NetInfo")
	var connecting := _ui_label(scene_root, "Connecting", "Conectando con el host…", 36, Color(1, 0.9, 0.5), 8)
	connecting.set_anchors_preset(Control.PRESET_CENTER)
	connecting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	connecting.grow_horizontal = Control.GROW_DIRECTION_BOTH
	connecting.grow_vertical = Control.GROW_DIRECTION_BOTH
	connecting.unique_name_in_owner = true
	connecting.visible = false

	# v5: aviso si faltan portadores (bajo la barra del paquete).
	var hint := _ui_label(scene_root, "CarryHint", "¡Pesa demasiado!", 18, Color(1.0, 0.7, 0.4), 6)
	hint.anchor_left = 0.5
	hint.anchor_right = 0.5
	hint.offset_left = -360
	hint.offset_right = 360
	hint.offset_top = 92
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.unique_name_in_owner = true
	hint.visible = false

	# v6: cronómetro del tramo (arriba a la derecha).
	var timer := _ui_label(scene_root, "TimerLabel", "⏱ 0:00", 26, Color(1, 0.95, 0.85), 8)
	timer.anchor_left = 1.0
	timer.anchor_right = 1.0
	timer.offset_left = -200
	timer.offset_right = -24
	timer.offset_top = 20
	timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	timer.unique_name_in_owner = true

	# v6: cartel con el título del tramo al empezar.
	var banner := VBoxContainer.new()
	banner.anchor_left = 0.5
	banner.anchor_right = 0.5
	banner.anchor_top = 0.28
	banner.anchor_bottom = 0.28
	banner.offset_left = -500
	banner.offset_right = 500
	banner.alignment = BoxContainer.ALIGNMENT_CENTER
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.unique_name_in_owner = true
	banner.visible = false
	_add(scene_root, banner, "TitleBanner")
	var banner_title := _ui_label(banner, "TitleLabel", "LA CIUDAD", 64, Color(1.0, 0.85, 0.3), 14)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_title.unique_name_in_owner = true
	var banner_sub := _ui_label(banner, "SubtitleLabel", "Tramo 1", 26, Color(1, 0.95, 0.88), 8)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.unique_name_in_owner = true

	# v5: selector de gritos (mantén Q / Y y elige con la dirección).
	var wheel := Control.new()
	wheel.set_anchors_preset(Control.PRESET_CENTER)
	wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel.unique_name_in_owner = true
	wheel.visible = false
	_add(scene_root, wheel, "ShoutWheel")
	var wheel_items: Array = [["Up", "¡SALTA!", Vector2(0, -150)], ["Left", "¡IZQUIERDA!", Vector2(-230, 0)],
		["Right", "¡DERECHA!", Vector2(230, 0)], ["Down", "¡ESPERA!", Vector2(0, 150)], ["None", "¡AQUÍ!", Vector2.ZERO]]
	for item: Array in wheel_items:
		var l := _ui_label(wheel, item[0], item[1], 34, Color.WHITE, 10)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size = Vector2(260, 50)
		l.pivot_offset = l.size * 0.5
		l.position = (item[2] as Vector2) - l.size * 0.5

	_save(scene_root, HUD_SCENE)


func _build_defeat_screen() -> void:
	var scene_root := CanvasLayer.new()
	scene_root.name = "DefeatScreen"
	scene_root.layer = 10
	scene_root.set_script(load(DEFEAT_SCRIPT))
	_owner = scene_root

	var overlay := ColorRect.new()
	overlay.color = Color(0.05, 0.02, 0.02, 0.72)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_add(scene_root, overlay, "Overlay")

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_add(scene_root, center, "Center")

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(640, 0)
	var paper := _style(Color(0.96, 0.93, 0.85), 6, Color(0.55, 0.45, 0.3), 2)
	paper.set_content_margin_all(36)
	paper.shadow_color = Color(0, 0, 0, 0.5)
	paper.shadow_size = 18
	card.add_theme_stylebox_override(&"panel", paper)
	card.unique_name_in_owner = true
	_add(center, card, "Card")

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 14)
	_add(card, vbox, "VBox")
	var header := _ui_label(vbox, "Header", "ENVÍOS RAYO S.L. · Departamento de Recursos Humanos", 16, Color(0.35, 0.3, 0.25))
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title := _ui_label(vbox, "Title", "¡DESPEDIDOS!", 92, Color(0.82, 0.1, 0.08), 10)
	title.add_theme_color_override(&"font_outline_color", Color(0.4, 0.03, 0.02))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.unique_name_in_owner = true
	var reason := _ui_label(vbox, "Reason", "Motivo", 24, Color(0.12, 0.1, 0.1))
	reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD
	reason.unique_name_in_owner = true
	var memo := _ui_label(vbox, "Memo", "Lamentamos comunicarle que prescindimos de sus servicios con efecto inmediato.\nRecoja sus cosas. Bueno, no: vuelva al almacén, que hay otro paquete.\n\nFdo.: El Jefe", 17, Color(0.3, 0.27, 0.24))
	memo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	memo.autowrap_mode = TextServer.AUTOWRAP_WORD

	var button := Button.new()
	button.text = "Volver al almacén   [Espacio / A]"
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
	exit.add_theme_color_override(&"font_hover_color", Color(0.6, 0.15, 0.1))
	exit.unique_name_in_owner = true
	_add(vbox, exit, "ExitButton")

	var trombone := AudioStreamPlayer.new()
	trombone.stream = load("res://assets/audio/sfx/sad_trombone.wav")
	trombone.volume_db = -3.0
	_add(scene_root, trombone, "Trombone")

	_save(scene_root, DEFEAT_SCENE)

#endregion


#region Menú principal

func _menu_button(parent: Node, node_name: String, text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 54)
	b.add_theme_font_size_override(&"font_size", 22)
	var base := Color(1.0, 0.78, 0.24) if primary else Color(0.16, 0.17, 0.22)
	var text_color := Color(0.1, 0.08, 0.05) if primary else Color(0.95, 0.92, 0.85)
	b.add_theme_stylebox_override(&"normal", _style(base, 8))
	b.add_theme_stylebox_override(&"hover", _style(base.lightened(0.12), 8))
	b.add_theme_stylebox_override(&"pressed", _style(base.darkened(0.15), 8))
	b.add_theme_stylebox_override(&"focus", _style(Color(0, 0, 0, 0), 8, Color(1.0, 0.85, 0.35), 3))
	for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		b.add_theme_color_override(state, text_color)
	b.unique_name_in_owner = true
	return _add(parent, b, node_name)


func _menu_edit(parent: Node, node_name: String, text: String, placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(0, 48)
	e.add_theme_font_size_override(&"font_size", 20)
	var sb := _style(Color(0.1, 0.1, 0.13), 8, Color(0.3, 0.3, 0.36), 2)
	sb.set_content_margin_all(10)
	e.add_theme_stylebox_override(&"normal", sb)
	var focus := _style(Color(0.1, 0.1, 0.13), 8, Color(1.0, 0.78, 0.24), 2)
	focus.set_content_margin_all(10)
	e.add_theme_stylebox_override(&"focus", focus)
	e.unique_name_in_owner = true
	return _add(parent, e, node_name)


func _build_main_menu() -> void:
	var scene_root := Control.new()
	scene_root.name = "MainMenu"
	scene_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	scene_root.set_script(load(MENU_SCRIPT))
	_owner = scene_root

	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.09, 0.106)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_add(scene_root, bg, "Background")
	# Franja amarilla de Envíos Rayo, inclinada, detrás del título.
	var band := ColorRect.new()
	band.color = Color(1.0, 0.78, 0.24, 0.12)
	band.position = Vector2(-200, 120)
	band.size = Vector2(2400, 120)
	band.rotation = deg_to_rad(-6)
	_add(scene_root, band, "Band")

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_add(scene_root, center, "Center")
	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(520, 0)
	vbox.add_theme_constant_override(&"separation", 12)
	_add(center, vbox, "VBox")

	var over := _ui_label(vbox, "Overline", "ENVÍOS RAYO S.L. PRESENTA", 16, Color(1.0, 0.78, 0.24))
	over.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title := _ui_label(vbox, "Title", "EL PAQUETE", 96, Color(0.96, 0.93, 0.86), 12)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tagline := _ui_label(vbox, "Tagline", "El mundo se acaba. Tu turno, no.", 20, Color(0.7, 0.68, 0.63))
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	_add(vbox, gap, "Gap")

	_ui_label(vbox, "NameCaption", "Tu nombre de repartidor", 16, Color(0.7, 0.68, 0.63))
	_menu_edit(vbox, "NameEdit", "Repartidor", "Repartidor")
	_menu_button(vbox, "SoloButton", "Jugar solo", true)
	_menu_button(vbox, "HostButton", "Crear partida (hasta 4)")
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override(&"separation", 10)
	_add(vbox, join_row, "JoinRow")
	var ip := _menu_edit(join_row, "IpEdit", "", "IP del host (p. ej. 192.168.1.20)")
	ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var join := _menu_button(join_row, "JoinButton", "Unirse")
	join.custom_minimum_size = Vector2(140, 48)
	var test_level := _menu_button(vbox, "TestLevelButton", "Nivel de pruebas (solo)")
	test_level.flat = true
	test_level.custom_minimum_size = Vector2(0, 34)
	test_level.add_theme_font_size_override(&"font_size", 16)
	_menu_button(vbox, "QuitButton", "Salir")
	var status := _ui_label(vbox, "Status", "", 17, Color(1.0, 0.6, 0.45))
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD
	status.unique_name_in_owner = true
	var hint := _ui_label(vbox, "Hint", "Para jugar con amigos: uno crea la partida y los demás se unen con su IP (misma red o VPN).", 14, Color(0.5, 0.49, 0.47))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD

	_save(scene_root, MENU_SCENE)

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
	body.set_script(load(NET_BODY_SCRIPT))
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
	_net_prop_sync(body)
	return body


## Los objetos sueltos también los simula el host y se replican.
func _net_prop_sync(body: Node) -> void:
	_synchronizer(body, [[".:net_position", ALWAYS], [".:net_rotation", ALWAYS]], 1.0 / 30.0)


func _prop_barrel(parent: Node, node_name: String, pos: Vector3, lying: bool) -> void:
	var body := RigidBody3D.new()
	body.set_script(load(NET_BODY_SCRIPT))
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
	_net_prop_sync(body)


func _prop_ball(parent: Node, node_name: String, pos: Vector3) -> void:
	var body := RigidBody3D.new()
	body.set_script(load(NET_BODY_SCRIPT))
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
	_net_prop_sync(body)


func _build_test_level() -> void:
	var scene_root := Node3D.new()
	scene_root.name = "TestLevel"
	scene_root.set_script(load(LEVEL_SCRIPT))
	_owner = scene_root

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
	_add(scene_root, world_env, "WorldEnvironment")

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	_add(scene_root, sun, "Sun")

	# --- Suelo y bordes ---
	var geo: Node3D = _add(scene_root, Node3D.new(), "Geometry")
	# Suelo en 4 trozos dejando un agujero al vacío de 8 × 8 m (x -38..-30, z -38..-30).
	_block(geo, "FloorWest", Vector3(7, 1, 90), Vector3(-41.5, -0.5, 0), _materials.floor)
	_block(geo, "FloorEast", Vector3(75, 1, 90), Vector3(7.5, -0.5, 0), _materials.floor)
	_block(geo, "FloorNorth", Vector3(8, 1, 7), Vector3(-34, -0.5, -41.5), _materials.floor)
	_block(geo, "FloorSouth", Vector3(8, 1, 75), Vector3(-34, -0.5, 7.5), _materials.floor)
	_block(geo, "PitBridge", Vector3(1.4, 0.25, 8.6), Vector3(-34, -0.125, -34), _materials.ramp)
	# Muros de 3 m: aún no hay muerte por caída (v3), así que mejor no poder salir.
	_block(geo, "WallNorth", Vector3(92, 3, 1), Vector3(0, 1.5, -45.5), _materials.wall)
	_block(geo, "WallSouth", Vector3(92, 3, 1), Vector3(0, 1.5, 45.5), _materials.wall)
	_block(geo, "WallWest", Vector3(1, 3, 90), Vector3(-45.5, 1.5, 0), _materials.wall)
	_block(geo, "WallEast", Vector3(1, 3, 90), Vector3(45.5, 1.5, 0), _materials.wall)

	var labels: Node3D = _add(scene_root, Node3D.new(), "Labels")
	_label(labels, "Title", "EL PAQUETE\nZona de pruebas · v5", Vector3(2.5, 6.5, -16), 128)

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
	var props: Node3D = _add(scene_root, Node3D.new(), "Props")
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

	# --- v5: la carretilla (modo solitario), con el asa hacia el punto de salida ---
	var cart: Node3D = (load(CART_SCENE) as PackedScene).instantiate()
	cart.position = Vector3(4.5, 0.05, 1.5)
	cart.rotation_degrees = Vector3(0, 180, 0)
	_add(scene_root, cart, "Cart")
	_label(labels, "CartLabel", "Carretilla\n(para ir solo)", Vector3(4.5, 2.4, 1.5), 44)

	# --- El paquete ---
	var package: Node3D = (load(PACKAGE_SCENE) as PackedScene).instantiate()
	package.position = Vector3(0, 0.6, 0.5)
	_add(scene_root, package, "Package")

	_label(labels, "PitLabel", "¡VACÍO!\n(paquete que cae, paquete que explota)", Vector3(-34, 3.2, -29.5), 52)
	_label(labels, "DropLabel", "Tíralo desde aquí arriba\npara probar los golpes", Vector3(18, 4.4, -30.0), 44)

	# --- v3: el vacío, el HUD ---
	var death_zone: Node3D = (load(DEATH_ZONE_SCENE) as PackedScene).instantiate()
	death_zone.position = Vector3(0, -8, 0)
	_add(scene_root, death_zone, "DeathZone")
	_add(scene_root, (load(HUD_SCENE) as PackedScene).instantiate(), "HUD")

	# --- Jugadores (v4): el host los crea con el spawner, uno por jugador conectado ---
	var spawns: Node3D = _add(scene_root, Node3D.new(), "SpawnPoints")
	var spawn_positions: Array = [Vector3(0, 0, 4), Vector3(2.2, 0, 4.4), Vector3(-2.2, 0, 4.4), Vector3(0, 0, 6.5)]
	for i in spawn_positions.size():
		var spawn := Marker3D.new()
		spawn.position = spawn_positions[i]
		_add(spawns, spawn, "Spawn%d" % (i + 1))
	_add(scene_root, Node3D.new(), "Players")
	var spawner := MultiplayerSpawner.new()
	spawner.spawn_path = NodePath("../Players")
	spawner.spawn_limit = 4
	_add(scene_root, spawner, "PlayerSpawner")
	_synchronizer(scene_root, [[".:net_elapsed", ALWAYS]], 0.5)

	_save(scene_root, LEVEL_SCENE)

#endregion


func _save(scene_root: Node, path: String) -> void:
	var packed := PackedScene.new()
	var err: Error = packed.pack(scene_root)
	assert(err == OK, "No se pudo empaquetar " + path)
	err = ResourceSaver.save(packed, path)
	assert(err == OK, "No se pudo guardar " + path)
	print("  guardado ", path)
	scene_root.free()
