extends Control
## Menú principal (v4): nombre, jugar solo, crear partida o unirse por IP.
##
## Para probar rápido, acepta argumentos tras "--" (también en Debug → Customize Run Instances):
##   --solo | --host | --join=IP   y opcionalmente --name=Nombre --port=7777

@onready var name_edit: LineEdit = %NameEdit
@onready var ip_edit: LineEdit = %IpEdit
@onready var status_label: Label = %Status
@onready var solo_button: Button = %SoloButton
@onready var host_button: Button = %HostButton
@onready var join_button: Button = %JoinButton
@onready var quit_button: Button = %QuitButton
@onready var test_button: Button = %TestLevelButton


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	name_edit.text = NetworkManager.local_player_name
	status_label.text = NetworkManager.last_message
	NetworkManager.last_message = ""
	solo_button.pressed.connect(_on_solo)
	host_button.pressed.connect(_on_host)
	join_button.pressed.connect(_on_join)
	ip_edit.text_submitted.connect(func(_t: String) -> void: _on_join())
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	test_button.pressed.connect(func() -> void:
		NetworkManager.level_scene = NetworkManager.TEST_LEVEL_SCENE
		_on_solo())
	NetworkManager.level_scene = NetworkManager.LEVEL_SCENE
	solo_button.grab_focus.call_deferred()
	_handle_command_line.call_deferred()


func _player_name() -> String:
	return name_edit.text


func _on_solo() -> void:
	NetworkManager.start_solo(_player_name())


func _on_host(port: int = NetworkManager.DEFAULT_PORT) -> void:
	var err: Error = NetworkManager.start_host(_player_name(), port)
	if err != OK:
		status_label.text = "No se ha podido crear la partida (¿el puerto %d está ocupado?)." % port


func _on_join(port: int = NetworkManager.DEFAULT_PORT) -> void:
	var address: String = ip_edit.text.strip_edges()
	if address == "":
		address = "127.0.0.1"
	status_label.text = "Conectando con %s…" % address
	var err: Error = NetworkManager.start_join(_player_name(), address, port)
	if err != OK:
		status_label.text = "No se ha podido conectar con %s." % address


func _handle_command_line() -> void:
	var port: int = NetworkManager.DEFAULT_PORT
	var action: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--name="):
			name_edit.text = arg.trim_prefix("--name=")
		elif arg.begins_with("--port="):
			port = arg.trim_prefix("--port=").to_int()
		elif arg.begins_with("--join="):
			ip_edit.text = arg.trim_prefix("--join=")
			action = "join"
		elif arg in ["--host", "--solo"]:
			action = arg.trim_prefix("--")
		elif arg == "--test-level":
			NetworkManager.level_scene = NetworkManager.TEST_LEVEL_SCENE
	match action:
		"solo":
			_on_solo()
		"host":
			_on_host(port)
		"join":
			_on_join(port)
