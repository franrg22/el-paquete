extends CanvasLayer
## Pantalla de derrota: "¡DESPEDIDOS!" con carta de Recursos Humanos y trombón triste.
## Funciona con el juego en pausa (process_mode = ALWAYS).

const REASONS: Dictionary = {
	&"package_destroyed": "El paquete ha explotado. Y con él, tu contrato.",
	&"package_void": "El paquete se ha caído al vacío. El Sr. Gómez sigue esperando.",
	&"players_dead": "Te has caído al vacío. Has dejado el paquete solo, y eso no se hace.",
}

## Segundos antes de aceptar la tecla de reinicio (para no saltárselo sin querer).
@export var input_delay: float = 0.8

var _elapsed: float = 0.0
var _restarting: bool = false

@onready var overlay: ColorRect = $Overlay
@onready var card: Control = %Card
@onready var title: Label = %Title
@onready var reason_label: Label = %Reason
@onready var button: Button = %RestartButton
@onready var exit_button: Button = %ExitButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	button.pressed.connect(_restart)
	exit_button.pressed.connect(func() -> void: NetworkManager.leave())
	overlay.modulate.a = 0.0
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.4, 0.4)
	card.modulate.a = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(overlay, ^"modulate:a", 1.0, 0.35)
	tween.tween_property(card, ^"scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, ^"modulate:a", 1.0, 0.25)
	$Trombone.play()
	button.grab_focus.call_deferred()


func setup(reason: StringName) -> void:
	if not is_node_ready():
		await ready
	reason_label.text = REASONS.get(reason, "Algo ha salido muy mal.")


func _process(delta: float) -> void:
	_elapsed += delta
	# El sello del título "late" un poco.
	title.pivot_offset = title.size * 0.5
	title.scale = Vector2.ONE * (1.0 + sin(_elapsed * 3.0) * 0.02)


func _unhandled_input(event: InputEvent) -> void:
	if _elapsed < input_delay:
		return
	if event.is_action_pressed(&"jump") or event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		_restart()


func _restart() -> void:
	if _restarting or _elapsed < input_delay:
		return
	_restarting = true
	# En red lo hace el host para todos (si lo pulsa un cliente, se lo pide al host).
	GameManager.request_restart()
