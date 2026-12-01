extends CanvasLayer
## Pantalla de tramo completado (v6): albarán firmado con el tiempo y cómo llegó el paquete.
## Funciona con el juego en pausa (process_mode = ALWAYS).

@export var input_delay: float = 1.0

var _elapsed: float = 0.0
var _busy: bool = false

@onready var overlay: ColorRect = $Overlay
@onready var card: Control = %Card
@onready var stamp: Label = %Stamp
@onready var level_label: Label = %LevelName
@onready var time_label: Label = %TimeValue
@onready var integrity_label: Label = %IntegrityValue
@onready var verdict_label: Label = %Verdict
@onready var button: Button = %RestartButton
@onready var exit_button: Button = %ExitButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	button.pressed.connect(_restart)
	exit_button.pressed.connect(func() -> void: NetworkManager.leave())
	overlay.modulate.a = 0.0
	card.pivot_offset = card.size * 0.5
	card.scale = Vector2(0.5, 0.5)
	card.modulate.a = 0.0
	stamp.scale = Vector2(2.5, 2.5)
	stamp.modulate.a = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(overlay, ^"modulate:a", 1.0, 0.35)
	tween.tween_property(card, ^"scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, ^"modulate:a", 1.0, 0.25)
	tween.chain().tween_property(stamp, ^"scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(stamp, ^"modulate:a", 1.0, 0.15)
	$Fanfare.play()
	button.grab_focus.call_deferred()


func setup(time: float, integrity: float) -> void:
	if not is_node_ready():
		await ready
	var level: Node = GameManager.level
	level_label.text = "%s · %s" % [level.get(&"level_title"), level.get(&"level_subtitle")] if is_instance_valid(level) else ""
	time_label.text = "%d:%02d" % [floori(time / 60.0), int(time) % 60]
	integrity_label.text = "%d %%" % ceili(integrity)
	if integrity >= 90.0:
		verdict_label.text = "Impecable. El Sr. Gómez ni se lo va a creer."
	elif integrity >= 60.0:
		verdict_label.text = "Algo abollado, pero entregado. Firmamos."
	elif integrity >= 25.0:
		verdict_label.text = "Eso suena raro por dentro… Mejor no agitar."
	else:
		verdict_label.text = "Ha llegado de milagro. Literalmente de milagro."


func _process(delta: float) -> void:
	_elapsed += delta
	stamp.pivot_offset = stamp.size * 0.5


func _unhandled_input(event: InputEvent) -> void:
	if _elapsed < input_delay:
		return
	if event.is_action_pressed(&"jump") or event.is_action_pressed(&"ui_accept"):
		get_viewport().set_input_as_handled()
		_restart()


func _restart() -> void:
	if _busy or _elapsed < input_delay:
		return
	_busy = true
	GameManager.request_restart()
