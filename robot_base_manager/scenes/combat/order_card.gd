# order_card.gd - L'ordine di uno scontro rapido (2026-12-26)
# Una scheda sopra la fase con tre ordini tra cui scegliere (FightPlan.ORDERS): la fase è
# ferma finché è aperta. Tasti 1-3, Spazio per quello consigliato. Un pulsante permette di
# giocare lo scontro per intero.
class_name OrderCard
extends Control

signal chosen(order_id: String)
signal full_requested

var suggested := ""
var _title: Label
var _text: Label
var _options: HBoxContainer
var _full_button: Button


static func create(parent: Control) -> OrderCard:
	var card := OrderCard.new()
	card.name = "OrderCard"
	parent.add_child(card)
	return card


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(UiPalette.INK, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiPalette.PANEL, 0.98)
	style.border_color = UiPalette.YELLOW
	style.set_border_width_all(2)
	style.set_corner_radius_all(RobosawaTheme.RADIUS)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(860, 0)
	panel.add_child(box)
	_title = Label.new()
	_title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	_title.add_theme_font_size_override("font_size", 26)
	box.add_child(_title)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 17)
	box.add_child(_text)
	_options = HBoxContainer.new()
	_options.add_theme_constant_override("separation", 12)
	box.add_child(_options)
	_full_button = Button.new()
	_full_button.name = "FullButton"
	_full_button.text = "🎮  Gioca questo scontro per intero"
	_full_button.focus_mode = Control.FOCUS_NONE
	_full_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_full_button.pressed.connect(func():
		visible = false
		full_requested.emit())
	box.add_child(_full_button)


func is_open() -> bool:
	return visible


## Chiede l'ordine. suggested_id: quello consigliato (Spazio). allow_full: si può ancora
## scegliere di giocare tutto.
func ask(title: String, text: String, suggested_id: String, allow_full: bool) -> void:
	suggested = suggested_id
	_title.text = title
	_text.text = text
	_full_button.visible = allow_full
	for child in _options.get_children():
		_options.remove_child(child)
		child.queue_free()
	var ids := FightPlan.ORDERS.keys()
	for i in ids.size():
		var id: String = ids[i]
		var order: Dictionary = FightPlan.ORDERS[id]
		var btn := Button.new()
		btn.name = id
		btn.text = "%d   %s%s\n%s" % [i + 1, order["name"], "   (Spazio)" if id == suggested else "", order["desc"]]
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.custom_minimum_size = Vector2(0, 104)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		if id == suggested:
			btn.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON
		btn.pressed.connect(choose.bind(id))
		_options.add_child(btn)
	visible = true
	move_to_front()


func choose(order_id: String) -> void:
	if visible and FightPlan.ORDERS.has(order_id):
		visible = false
		chosen.emit(order_id)


## L'ordine consigliato: prudenza con un Robot malconcio, assalto se è in forma smagliante.
static func suggestion(robot_ratio: float) -> String:
	if robot_ratio < 0.5:
		return "prudenza"
	return "metodo"


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.pressed and not event.echo:
		var ids := FightPlan.ORDERS.keys()
		if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			choose(suggested)
		elif event.keycode >= KEY_1 and event.keycode < KEY_1 + ids.size():
			choose(ids[event.keycode - KEY_1])
	get_viewport().set_input_as_handled()
