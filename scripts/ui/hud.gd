extends CanvasLayer
## HUD mínimo (v3): barra de integridad del paquete arriba en el centro.
## Baja con animación, cambia de color (verde → amarillo → rojo) y tiembla con cada golpe.

@export var color_ok: Color = Color(0.35, 0.8, 0.35)
@export var color_warning: Color = Color(1.0, 0.75, 0.15)
@export var color_danger: Color = Color(0.95, 0.25, 0.15)
@export_range(0.0, 1.0) var warning_ratio: float = 0.6
@export_range(0.0, 1.0) var danger_ratio: float = 0.3

var _target: float = 100.0
var _displayed: float = 100.0
var _shake: float = 0.0
var _base_position: Vector2
var _fill_style: StyleBoxFlat
var _pulse: float = 0.0

@onready var panel: Control = %PackagePanel
@onready var bar: ProgressBar = %IntegrityBar
@onready var value_label: Label = %IntegrityValue


func _ready() -> void:
	_fill_style = (bar.get_theme_stylebox(&"fill") as StyleBoxFlat).duplicate()
	bar.add_theme_stylebox_override(&"fill", _fill_style)
	_base_position = panel.position
	panel.visible = false
	GameManager.package_registered.connect(_connect_package)
	if is_instance_valid(GameManager.package):
		_connect_package(GameManager.package)


func _connect_package(package: Package) -> void:
	if not package.integrity_changed.is_connected(_on_integrity_changed):
		package.integrity_changed.connect(_on_integrity_changed)
		package.damaged.connect(_on_damaged)
	_target = package.integrity / package.max_integrity * 100.0
	_displayed = _target
	panel.visible = true


func _on_integrity_changed(current: float, maximum: float) -> void:
	_target = current / maximum * 100.0


func _on_damaged(amount: float) -> void:
	_shake = clampf(amount / 20.0, 0.35, 1.0)


func _process(delta: float) -> void:
	_displayed = move_toward(_displayed, _target, delta * 90.0)
	bar.value = _displayed
	value_label.text = "%d %%" % ceili(_target)

	var ratio: float = _target / 100.0
	var color: Color = color_ok
	if ratio <= danger_ratio:
		color = color_danger
		_pulse += delta * 8.0
		color = color.lerp(Color.WHITE, (sin(_pulse) * 0.5 + 0.5) * 0.35)
	elif ratio <= warning_ratio:
		color = color_warning
	_fill_style.bg_color = color

	_shake = move_toward(_shake, 0.0, delta * 2.5)
	panel.position = _base_position + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * 10.0
