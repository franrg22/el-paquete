extends CanvasLayer
## HUD mínimo (v3): barra de integridad del paquete arriba en el centro.
## Baja con animación, cambia de color (verde → amarillo → rojo) y tiembla con cada golpe.
## v4: arriba a la izquierda, los jugadores conectados (con su color) y, si eres host, tu IP.
## v5: selector de gritos (mientras se mantiene "shout") y aviso si faltan portadores.
## v6: cronómetro del tramo (arriba a la derecha) y cartel con el título al empezar.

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
@onready var net_info: RichTextLabel = %NetInfo
@onready var connecting: Label = %Connecting
@onready var shout_wheel: Control = %ShoutWheel
@onready var carry_hint: Label = %CarryHint
@onready var timer_label: Label = %TimerLabel
@onready var title_banner: Control = %TitleBanner
@onready var title_label: Label = %TitleLabel
@onready var subtitle_label: Label = %SubtitleLabel

var _banner_time: float = 0.0
var _banner_shown_for: Node = null

var _net_timer: float = 0.0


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

	_update_shout_wheel()
	_update_carry_hint()
	_update_timer_and_banner(delta)
	_net_timer -= delta
	if _net_timer <= 0.0:
		_net_timer = 0.5
		_update_net_info()

	_shake = move_toward(_shake, 0.0, delta * 2.5)
	panel.position = _base_position + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * 10.0


func _update_net_info() -> void:
	var online: bool = NetworkManager.is_online()
	net_info.visible = online
	connecting.visible = online and not multiplayer.is_server() and GameManager.get_local_player() == null
	if not online:
		return
	var lines := PackedStringArray()
	if multiplayer.is_server():
		var ips: PackedStringArray = NetworkManager.get_local_ips()
		var ip_text: String = ", ".join(ips) if not ips.is_empty() else "127.0.0.1"
		lines.append("[b]Eres el host[/b] · IP: %s · puerto %d" % [ip_text, NetworkManager.port])
	else:
		lines.append("[b]Conectado[/b] al host")
	var players: Array[Player] = GameManager.players.duplicate()
	players.sort_custom(func(a: Player, b: Player) -> bool: return a.color_index < b.color_index)
	for p: Player in players:
		if not is_instance_valid(p):
			continue
		var color: Color = Player.UNIFORM_COLORS[p.color_index % Player.UNIFORM_COLORS.size()].lightened(0.35)
		var tag: String = " (tú)" if p.is_local else ""
		var state: String = " · 💀" if p.is_dead else (" · 📦" if p.carry_point >= 0 else "")
		lines.append("[color=#%s]●[/color] %s%s%s" % [color.to_html(false), p.player_name, tag, state])
	lines.append("%d/%d jugadores" % [players.size(), NetworkManager.MAX_PLAYERS])
	net_info.text = "\n".join(lines)


func _update_shout_wheel() -> void:
	var player: Player = GameManager.get_local_player()
	var selecting: bool = player != null and player.shout_selecting
	shout_wheel.visible = selecting
	if not selecting:
		return
	for child in shout_wheel.get_children():
		var label := child as Label
		if label == null:
			continue
		var chosen: bool = StringName(label.name.to_lower()) == player.shout_choice
		label.modulate = Color(1.0, 0.85, 0.25) if chosen else Color(1, 1, 1, 0.55)
		label.scale = Vector2.ONE * (1.15 if chosen else 1.0)


## "Hace falta ayuda" si llevas el paquete con menos portadores de los necesarios.
func _update_carry_hint() -> void:
	var player: Player = GameManager.get_local_player()
	var package := player.held_package as Package if player else null
	var show_hint: bool = package != null and package.is_underpowered()
	carry_hint.visible = show_hint
	if show_hint:
		carry_hint.text = "¡Pesa demasiado! Hacen falta %d (sois %d) · se arrastra y se estropea" % [package.required_carriers, package.carrier_count]


func _update_timer_and_banner(delta: float) -> void:
	var level: Node = GameManager.level
	var has_level: bool = is_instance_valid(level) and &"elapsed" in level
	timer_label.visible = has_level
	if not has_level:
		title_banner.visible = false
		return
	var t: float = level.get(&"elapsed")
	timer_label.text = "⏱ %d:%02d" % [floori(t / 60.0), int(t) % 60]
	# Cartel del título: al empezar (y tras cada reinicio, cuando el reloj vuelve a cero).
	if _banner_shown_for != level or t < 0.2:
		_banner_shown_for = level
		_banner_time = 0.0
		title_label.text = str(level.get(&"level_title")).to_upper()
		subtitle_label.text = str(level.get(&"level_subtitle"))
	_banner_time += delta
	var alpha: float = clampf(minf(_banner_time / 0.5, (5.0 - _banner_time) / 0.8), 0.0, 1.0)
	title_banner.visible = alpha > 0.01
	title_banner.modulate.a = alpha
