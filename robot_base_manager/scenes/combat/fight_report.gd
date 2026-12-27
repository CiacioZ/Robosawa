# fight_report.gd - Il resoconto di fine scontro (2026-12-26)
# Prima l'esito passava in un messaggio di tre secondi. Ora, dopo l'ultimo colpo, una scheda
# dice com'è andata: ricompense, stato del Robot, città, missioni, feriti. Il gioco è in
# pausa finché non la si chiude (Spazio o «Continua»).
class_name FightReport
extends Control

signal closed

## Si vede l'ultimo colpo prima della scheda
const DELAY := 1.1

var _title: Label
var _subtitle: Label
var _lines: VBoxContainer
var _center: CenterContainer
var _shade: ColorRect
var _wait := 0.0


static func create(parent: Control) -> FightReport:
	var report := FightReport.new()
	report.name = "FightReport"
	parent.add_child(report)
	return report


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade = ColorRect.new()
	_shade.color = Color(UiPalette.INK, 0.65)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)
	_center = CenterContainer.new()
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiPalette.PANEL, 0.98)
	style.border_color = UiPalette.YELLOW
	style.set_border_width_all(2)
	style.set_corner_radius_all(RobosawaTheme.RADIUS)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	_center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(720, 0)
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 34)
	box.add_child(_title)
	_subtitle = Label.new()
	_subtitle.add_theme_font_size_override("font_size", 18)
	box.add_child(_subtitle)
	box.add_child(HSeparator.new())
	_lines = VBoxContainer.new()
	_lines.add_theme_constant_override("separation", 8)
	box.add_child(_lines)
	var button := Button.new()
	button.name = "ContinueButton"
	button.text = "▶  Continua  (Spazio)"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(240, 46)
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(close)
	box.add_child(button)


func show_report(victory: bool, subtitle: String, lines: Array, delay := DELAY) -> void:
	_title.text = "VITTORIA!" if victory else "SCONFITTA"
	_title.add_theme_color_override("font_color", UiPalette.YELLOW if victory else UiPalette.DANGER)
	_subtitle.text = subtitle
	for child in _lines.get_children():
		_lines.remove_child(child)
		child.queue_free()
	for line in lines:
		var label := Label.new()
		label.text = line
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(720, 0)
		label.add_theme_font_size_override("font_size", 16)
		_lines.add_child(label)
	_wait = delay
	_center.visible = false
	_shade.visible = false
	visible = true
	move_to_front()


func is_open() -> bool:
	return visible


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _process(delta: float) -> void:
	if visible and _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_center.visible = true
			_shade.visible = true


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		# Chi ha fretta salta il finale della scena, poi chiude
		if _wait > 0.0:
			_wait = 0.001
		else:
			close()
	get_viewport().set_input_as_handled()
