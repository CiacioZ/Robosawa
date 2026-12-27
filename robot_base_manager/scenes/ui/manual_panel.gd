# manual_panel.gd - Il manuale della base: a sinistra gli argomenti, a destra la pagina
# In cima alla pagina ci sono i numeri della base di adesso (ManualPages.live).
class_name ManualPanel
extends ColorRect

signal closed

var resources: ResourceManager
var grid := {}                     # ultimo rapporto della rete (PowerManager)
var current := "inizio"
var _index: VBoxContainer
var _title: Label
var _live: Label
var _live_box: PanelContainer
var _text: Label
var _scroll: ScrollContainer
var _group := ButtonGroup.new()


func _init() -> void:
	name = "ManualOverlay"
	color = Color(UiPalette.INK, 0.7)
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.theme_type_variation = RobosawaTheme.WINDOW_PANEL
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 110
	panel.offset_top = 46
	panel.offset_right = -110
	panel.offset_bottom = -40
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var title := Label.new()
	title.text = "📖 Manuale della base"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	title.add_theme_font_size_override("font_size", 22)
	header.add_child(title)
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "Chiudi"
	close.pressed.connect(func(): closed.emit())
	header.add_child(close)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var left := ScrollContainer.new()
	left.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.custom_minimum_size = Vector2(230, 0)
	row.add_child(left)
	_index = VBoxContainer.new()
	_index.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_index)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(_scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 12)
	_scroll.add_child(page)
	_title = Label.new()
	_title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	_title.add_theme_font_size_override("font_size", 20)
	page.add_child(_title)
	_live_box = PanelContainer.new()
	page.add_child(_live_box)
	_live = Label.new()
	_live.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_live.add_theme_color_override("font_color", UiPalette.HIGHLIGHT)
	_live_box.add_child(_live)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(_text)


## Mostra una pagina (l'elenco si rifà ogni volta: Tesi e luogo cambiano con la partita).
func show_page(id: String) -> void:
	var page := ManualPages.page(id)
	if page.is_empty():
		return
	current = id
	for child in _index.get_children():
		_index.remove_child(child)
		child.queue_free()
	for p in ManualPages.all():
		var b := Button.new()
		b.text = p["title"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = _group
		b.set_pressed_no_signal(p["id"] == id)
		b.pressed.connect(show_page.bind(p["id"]))
		_index.add_child(b)
	_title.text = page["title"]
	_text.text = page["text"]
	refresh()
	_scroll.scroll_vertical = 0
	visible = true


## I numeri in cima alla pagina seguono la base.
func refresh() -> void:
	var live := ManualPages.live(current, resources, grid) if resources != null else ""
	_live.text = live
	_live_box.visible = live != ""
