extends Node
## GameManager (autoload): estado de la partida.
##
## Registra jugadores y paquete, decide la derrota ("¡DESPEDIDOS!") y reinicia.
## En red (v4) solo el host decide; los clientes recibirán la derrota y el reinicio.

signal package_registered(package: Package)
## reason: "package_destroyed", "package_void" o "players_dead".
signal defeat(reason: StringName)
signal restarted

enum State { PLAYING, DEFEAT }

const DEFEAT_SCREEN: String = "res://scenes/ui/defeat_screen.tscn"

## Segundos entre la derrota y la pantalla de despido (para ver la explosión).
@export var defeat_screen_delay: float = 1.8

var state: State = State.PLAYING
var package: Package = null
var players: Array[Player] = []
var defeat_reason: StringName = &""

var _defeat_screen: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func register_player(player: Player) -> void:
	_cleanup()
	if players.has(player):
		return
	players.append(player)
	player.died.connect(_on_player_died)


func register_package(new_package: Package) -> void:
	package = new_package
	new_package.package_destroyed.connect(_on_package_destroyed)
	package_registered.emit(new_package)


func is_playing() -> bool:
	return state == State.PLAYING


func trigger_defeat(reason: StringName) -> void:
	if state != State.PLAYING or not multiplayer.is_server():
		return
	state = State.DEFEAT
	defeat_reason = reason
	defeat.emit(reason)
	await get_tree().create_timer(defeat_screen_delay).timeout
	if state == State.DEFEAT and _defeat_screen == null:
		_show_defeat_screen(reason)


## Vuelve a empezar (en v7 será "volver al almacén"). En red lo pedirá el host para todos.
func restart() -> void:
	if _defeat_screen:
		_defeat_screen.queue_free()
		_defeat_screen = null
	state = State.PLAYING
	defeat_reason = &""
	players.clear()
	package = null
	get_tree().paused = false
	get_tree().reload_current_scene()
	restarted.emit()


func _show_defeat_screen(reason: StringName) -> void:
	_defeat_screen = (load(DEFEAT_SCREEN) as PackedScene).instantiate()
	get_tree().root.add_child(_defeat_screen)
	_defeat_screen.call(&"setup", reason)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true


func _on_package_destroyed(cause: StringName) -> void:
	trigger_defeat(&"package_void" if cause == &"void" else &"package_destroyed")


func _on_player_died(_player: Player, _cause: StringName) -> void:
	_cleanup()
	for p: Player in players:
		if not p.is_dead:
			return
	trigger_defeat(&"players_dead")


func _cleanup() -> void:
	for i in range(players.size() - 1, -1, -1):
		if not is_instance_valid(players[i]):
			players.remove_at(i)
