extends Node
## Renderiza cada modelo de assets/models/*.glb desde 5 ángulos (frente, espalda, izquierda,
## derecha y 3/4) para revisarlos. Guarda <salida>/<modelo>_<vista>.png.
## Uso: godot res://tools/render_models.tscn -- <carpeta_salida> [modelo1,modelo2] [--dir=res://assets/models/city]

const VIEWS: Array = [
	["frente", Vector3(0, 0, 1)], ["espalda", Vector3(0, 0, -1)],
	["izquierda", Vector3(1, 0, 0)], ["derecha", Vector3(-1, 0, 0)],
	["tres_cuartos", Vector3(0.75, 0.45, 1.0)],
]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://"
	var only: PackedStringArray = args[1].split(",") if args.size() > 1 and not args[1].begins_with("--") else PackedStringArray()
	var folder: String = "res://assets/models"
	var views_only := PackedStringArray()
	for arg: String in args:
		if arg.begins_with("--dir="):
			folder = arg.trim_prefix("--dir=")
		elif arg.begins_with("--views="):
			views_only = arg.trim_prefix("--views=").split(",")
	get_tree().root.size = Vector2i(720, 900)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.16, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ssao_enabled = true
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 210, 0)
	fill.light_energy = 0.4
	add_child(fill)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.22, 0.22, 0.26)
	floor_mesh.material_override = floor_mat
	add_child(floor_mesh)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true

	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".glb"):
			continue
		var model_name: String = file.get_basename()
		if not only.is_empty() and not only.has(model_name):
			continue
		var model: Node3D = (load(folder.path_join(file)) as PackedScene).instantiate()
		add_child(model)
		var box: AABB = _bounds(model)
		var center: Vector3 = box.get_center()
		var aspect: float = 720.0 / 900.0
		var size: float = maxf(box.size.y, maxf(box.size.x, box.size.z) / aspect) * 1.12
		for view: Array in VIEWS:
			if not views_only.is_empty() and not views_only.has(view[0]):
				continue
			var dir: Vector3 = (view[1] as Vector3).normalized()
			var ortho: bool = view[0] != "tres_cuartos"
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL if ortho else Camera3D.PROJECTION_PERSPECTIVE
			cam.size = size
			cam.fov = 35.0
			var dist: float = maxf(6.0, size * 2.0) if ortho else size / (2.0 * tan(deg_to_rad(17.5))) * 1.05
			cam.global_position = center + dir * dist
			cam.look_at(center, Vector3.UP)
			for i in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_tree().root.get_texture().get_image().save_png("%s/%s_%s.png" % [out, model_name, view[0]])
		print("render: ", model_name, " ", box.size)
		model.queue_free()
		await get_tree().process_frame
	get_tree().quit()


func _bounds(root: Node3D) -> AABB:
	var result := AABB()
	var first: bool = true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var b: AABB = mi.global_transform * mi.get_aabb()
		result = b if first else result.merge(b)
		first = false
	return result
