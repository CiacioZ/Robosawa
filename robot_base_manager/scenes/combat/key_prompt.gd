# key_prompt.gd - Il suggerimento grande sullo schermo: il tasto da premere e cosa fa
# (2026-12-26: le istruzioni arrivano quando servono, non solo prima della fase).
# Lo usano tutte le fasi del combattimento; «urgente» lo fa pulsare. Cliccarlo vale come
# premere il tasto.
class_name KeyPrompt
extends PanelContainer

signal pressed

const TEXT_SIZE := 20

var _cap: PanelContainer
var _key: Label
var _text: Label
var _urgent := false
var _clock := 0.0


func _init() -> void:
	name = "KeyPrompt"
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiPalette.INK, 0.85)
	style.border_color = UiPalette.YELLOW
	style.set_border_width_all(2)
	style.set_corner_radius_all(RobosawaTheme.RADIUS)
	style.content_margin_left = 14
	style.content_margin_right = 18
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_cap = PanelContainer.new()
	_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap_style := StyleBoxFlat.new()
	cap_style.bg_color = UiPalette.CREAM
	cap_style.border_color = UiPalette.YELLOW
	cap_style.border_width_bottom = 4
	cap_style.set_corner_radius_all(5)
	cap_style.content_margin_left = 14
	cap_style.content_margin_right = 14
	cap_style.content_margin_top = 3
	cap_style.content_margin_bottom = 3
	_cap.add_theme_stylebox_override("panel", cap_style)
	row.add_child(_cap)
	_key = Label.new()
	_key.add_theme_font_size_override("font_size", TEXT_SIZE)
	_key.add_theme_color_override("font_color", UiPalette.INK)
	_cap.add_child(_key)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", TEXT_SIZE)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_text)


## Mostra il tasto e cosa fa. Senza tasto resta solo il testo.
func show_prompt(key: String, text: String, urgent: bool = false) -> void:
	_cap.visible = key != ""
	_key.text = key
	_text.text = text
	_urgent = urgent
	if not urgent:
		_cap.modulate = Color.WHITE
	visible = true


func text() -> String:
	return _text.text


## Il tasto mostrato ("" se non c'è niente da premere).
func key() -> String:
	return _key.text


func _process(delta: float) -> void:
	if _urgent and visible:
		_clock += delta
		_cap.modulate = Color.WHITE.lerp(Color(1.0, 0.85, 0.3), 0.5 + 0.5 * sin(_clock * 8.0))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()
