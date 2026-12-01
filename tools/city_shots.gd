extends Node
## Capturas de La Ciudad desde cámaras libres (para revisar el diseño del nivel).
## Uso: godot res://tools/city_shots.tscn -- <carpeta_salida> [vista ...]
## Vistas: planta, y las de VIEWS (posición, punto al que mira).

const VIEWS: Dictionary = {
	"salida": [Vector3(3, 4.5, 11), Vector3(0, 1.5, -20)],
	"calle": [Vector3(-3, 9, -14), Vector3(3, 0, -40)],
	"cruce": [Vector3(-4, 10, -44), Vector3(20, 2, -58)],
	"cuesta": [Vector3(6, 6, -58), Vector3(40, 5, -57)],
	"cuesta_arriba": [Vector3(60, 14, -58), Vector3(30, 3, -58)],
	"plaza": [Vector3(66, 15, -40), Vector3(78, 6, -80)],
	"edificio": [Vector3(90, 16, -58), Vector3(76, 6, -84)],
	"edificio_cerca": [Vector3(70, 14, -62), Vector3(76, 12, -88)],
	"puente": [Vector3(66, 14, -86), Vector3(35, 8, -93)],
	"plataforma": [Vector3(42, 13, -78), Vector3(42, 7, -96)],
	"callejon": [Vector3(15, 13, -94), Vector3(20, 3, -126)],
	"callejon2": [Vector3(15, 9, -122), Vector3(32, 2, -136)],
	"relevo": [Vector3(32, 9, -146), Vector3(33, 0, -172)],
}

var level: Node3D
var cam: Camera3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://"
	var views: Array = Array(args.slice(1)) if args.size() > 1 else ["planta"] + VIEWS.keys()
	get_tree().root.size = Vector2i(1600, 900)
	level = (load("res://scenes/levels/city_01.tscn") as PackedScene).instantiate()
	get_tree().root.add_child(level)
	get_tree().current_scene = level
	for i in 20:
		await get_tree().physics_frame
	level.get_node("HUD").visible = false
	cam = Camera3D.new()
	cam.far = 900.0
	level.add_child(cam)
	cam.current = true
	for v: String in views:
		if v.begins_with("juego_"):
			await _game_shot(out, v)
			continue
		if v == "planta":
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = 200.0
			cam.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN, Vector3.FORWARD), Vector3(45, 120, -88))
		elif v == "caido":
			(level.get_node("Hazards/CollapsingBuilding") as CollapsingBuilding).force_collapse()
			for i in 400:
				await get_tree().physics_frame
			_look(VIEWS["edificio"])
		else:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 70.0
			_look(VIEWS[v])
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png("%s/%s.png" % [out, v])
		print("captura: ", v)
	get_tree().quit()


func _look(view: Array) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.global_position = view[0]
	cam.look_at(view[1])


## Capturas con la cámara del jugador y el HUD (como se ve jugando).
func _game_shot(out: String, v: String) -> void:
	var player := level.get_node("Players/1") as Player
	cam.current = false
	player.camera_rig.camera.current = true
	level.get_node("HUD").visible = true
	match v:
		"juego_inicio":
			GameManager.restart()
			for i in 20:
				await get_tree().physics_frame
			player.camera_rig.yaw = deg_to_rad(10)
			player.camera_rig.pitch = deg_to_rad(-12)
		"juego_derrumbe":
			player.global_position = Vector3(77, 8.1, -58)
			player.reset_physics_interpolation()
			player.camera_rig.yaw = deg_to_rad(0)
			player.camera_rig.pitch = deg_to_rad(4)
			for i in 150:
				await get_tree().physics_frame
		"juego_cascote":
			player.global_position = Vector3(-1, 0.1, -14)
			player.reset_physics_interpolation()
			player.camera_rig.yaw = deg_to_rad(180)
			player.camera_rig.pitch = deg_to_rad(-25)
			for i in 10:
				await get_tree().physics_frame
			(level.get_node("Hazards/DebrisStreet") as FallingDebris).drop_at(Vector3(-0.5, 0, -17))
			for i in 40:
				await get_tree().physics_frame
		"juego_plataforma":
			player.global_position = Vector3(50.5, 8.1, -94)
			player.reset_physics_interpolation()
			player.camera_rig.yaw = deg_to_rad(-90)
			player.camera_rig.pitch = deg_to_rad(-10)
			for i in 30:
				await get_tree().physics_frame
		"juego_victoria":
			var zone := level.get_node("DeliveryZone") as Node3D
			player.global_position = zone.global_position + Vector3(0, 0.1, 5)
			player.reset_physics_interpolation()
			var package := level.get_node("Package") as Package
			package.global_transform = Transform3D(Basis.IDENTITY, zone.global_position + Vector3.UP * 1.0)
			package.linear_velocity = Vector3.ZERO
			for i in 200:
				await get_tree().process_frame
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("%s/%s.png" % [out, v])
	print("captura: ", v)
	player.camera_rig.camera.current = false
	cam.current = true
