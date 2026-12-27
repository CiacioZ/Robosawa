# log_panel.gd - Registro degli eventi: tutto ciò che è successo nella base, dal più recente
# Si costruisce da GameState.event_log; ogni riga porta l'ora di gioco (minuti:secondi).
class_name LogPanel
extends ColorRect

signal closed

var list: VBoxContainer
var _scroll: ScrollContainer


func _init() -> void:
	name = "LogOverlay"
	color = Color(UiPalette.INK, 0.7)
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.theme_type_variation = RobosawaTheme.WINDOW_PANEL
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 220
	panel.offset_top = 60
	panel.offset_right = -220
	panel.offset_bottom = -50
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var title := Label.new()
	title.text = "📜 Registro degli eventi"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	title.add_theme_font_size_override("font_size", 22)
	header.add_child(title)
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "Chiudi"
	close.pressed.connect(func(): closed.emit())
	header.add_child(close)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	_scroll.add_child(list)


## Ora di gioco di un ciclo, es. "12:35".
static func time_text(cycle: int) -> String:
	var seconds := int(cycle * ResourceManager.BASE_PRODUCTION_INTERVAL)
	return "%d:%02d" % [seconds / 60, seconds % 60]


## Ricostruisce l'elenco, dal più recente; le prime `fresh` righe (non ancora lette) sono evidenziate.
func refresh(fresh: int = 0) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if GameState.event_log.is_empty():
		var empty := Label.new()
		empty.text = "Ancora nessun evento."
		list.add_child(empty)
		return
	for i in range(GameState.event_log.size() - 1, -1, -1):
		var entry: Dictionary = GameState.event_log[i]
		var row := Label.new()
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.text = "%s  %s" % [time_text(entry["cycle"]), entry["text"]]
		if GameState.event_log.size() - 1 - i < fresh:
			row.add_theme_color_override("font_color", UiPalette.HIGHLIGHT)
		list.add_child(row)
	_scroll.scroll_vertical = 0
