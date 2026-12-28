class_name PowerBoard
extends Node
## La vista dell'impianto elettrico: gli attrezzi al posto dei pulsanti sopra la mappa (canaline,
## dorsali, scatole, togli) e il riquadro della scatola di derivazione su cui si clicca. Le regole
## stanno in Wiring, a posare e pagare ci pensa BaseManager.

const HINTS := {
	"": "Impianto elettrico: scegli un attrezzo, oppure clicca una scatola o una stanza",
	Wiring.CANALINA: "Canalina: premi e trascina da un Generatore (o da un'altra linea) alle stanze · clic destro o Esc per posare l'attrezzo",
	Wiring.DORSALE: "Dorsale: come la canalina, ma regge il triplo. Tirata sopra una canalina la rinforza",
	SectionView.BOX: "Scatola: clicca su una linea. Unisce due linee che si incrociano e spegne da sola tutto quello che ha oltre",
	SectionView.REMOVE_WIRE: "Togli: trascina lungo le canaline, o clicca su una scatola",
}

## Gli attrezzi, da mettere nella barra
var bar := HBoxContainer.new()
var box_panel := PanelContainer.new()
var tools := {}                  # attrezzo → pulsante
var _view: Control               # la vista della base (base_view.gd)
var _map: SectionView
var _cell := BaseLayout.NO_CELL
var _title := Label.new()
var _text := Label.new()
var _switch := Button.new()
var _fuse := Button.new()
var _fuse_text := Label.new()
var _remove := Button.new()
var _priorities := {}


func setup(view: Control, map: SectionView) -> void:
	_view = view
	_map = map
	bar.visible = false
	for tool: Array in [
			[Wiring.CANALINA, "🔌 Canalina %d⚙️" % Wiring.COST[Wiring.CANALINA],
				"Regge %d kW. %d⚙️ a tratto, %d in più nella roccia. Alimenta tutte le stanze che attraversa" % [
				Wiring.KW[Wiring.CANALINA], Wiring.COST[Wiring.CANALINA], Wiring.ROCK_COST]],
			[Wiring.DORSALE, "⚡ Dorsale %d⚙️" % Wiring.COST[Wiring.DORSALE],
				"La linea principale: regge %d kW. %d⚙️ a tratto" % [Wiring.KW[Wiring.DORSALE], Wiring.COST[Wiring.DORSALE]]],
			[SectionView.BOX, "🔗 Scatola %d⚙️" % Wiring.BOX_COST,
				"Scatola di derivazione: serve per far partire un ramo (si aggiunge da sola quando ci attacchi una linea). Fa da interruttore, e può avere un fusibile e una priorità"],
			[SectionView.REMOVE_WIRE, "🧨 Togli", "Toglie canaline e scatole: recuperi tre quarti delle Leghe"]]:
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.text = tool[1]
		button.tooltip_text = tool[2]
		button.pressed.connect(func(): use("" if _map.drawing == tool[0] else tool[0]))
		bar.add_child(button)
		tools[tool[0]] = button
	var done := Button.new()
	done.text = "Fatto"
	done.tooltip_text = "Torna alla vista normale (E)"
	done.focus_mode = Control.FOCUS_NONE
	done.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON
	done.pressed.connect(func(): _view.show_power_view(false))
	bar.add_child(done)
	_make_box_panel()
	_map.wire_drawn.connect(_on_wire_drawn)
	_map.box_clicked.connect(show_box)


## Sceglie l'attrezzo ("" per nessuno: si clicca su scatole e stanze).
func use(tool: String) -> void:
	close_box()
	if tool == "":
		_map.stop_placing()
	else:
		_view.close_room_box()
		_map.start_drawing(tool)
	for key: String in tools:
		tools[key].set_pressed_no_signal(key == tool)
	_view._show_error(HINTS[tool])


func _on_wire_drawn(kind: String, path: Array[Vector2i]) -> void:
	var manager: BaseManager = _view.base_manager
	if kind == SectionView.REMOVE_WIRE:
		var refund := manager.remove_wire(path)
		if refund < 0:
			_view._refuse("Qui non c'è niente da togliere")
			return
		Audio.play("demolisci", -4.0)
		_view._show_error("Tolto: +%d⚙️" % refund)
		return
	if kind == SectionView.BOX:
		var error := Wiring.box_error(path[0])
		if error != "":
			_view._refuse(error)
		elif _view.error_handler.check_build_resources(Wiring.BOX_COST) and manager.build_box(path[0]) == "":
			Audio.play("ripara")
			_view._show_error("Scatola: −%d⚙️" % Wiring.BOX_COST)
		return
	lay(kind, path)


## Posa una linea e la paga, o dice perché no. La usa anche il pulsante «Collega».
func lay(kind: String, path: Array[Vector2i]) -> bool:
	var plan := Wiring.plan_wire(kind, path)
	if plan["error"] != "":
		_view._refuse(plan["error"])
		return false
	if not _view.error_handler.check_build_resources(plan["cost"]):
		return false
	if _view.base_manager.build_wire(kind, path) != "":
		return false
	Audio.play("ripara")
	_view._show_error("%s: −%d⚙️" % [Wiring.NAMES[kind], plan["cost"]])
	return true


# --- Il riquadro della scatola ---

func _make_box_panel() -> void:
	box_panel.theme_type_variation = RobosawaTheme.DRAWER_PANEL
	box_panel.visible = false
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	box_panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title.text = "Scatola di derivazione"
	_title.theme_type_variation = &"HeaderLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close := Button.new()
	close.text = "✕"
	close.tooltip_text = "Chiudi"
	close.pressed.connect(close_box)
	header.add_child(close)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(330, 0)
	column.add_child(_text)
	_switch.pressed.connect(func():
		var on: bool = GameState.base_graph.boxes[_cell]["on"]
		Audio.play("corrente_giu" if on else "corrente_su", -4.0)
		_view.base_manager.set_box(_cell, "on", not on))
	column.add_child(_switch)
	_fuse.pressed.connect(func():
		var blown: bool = GameState.base_graph.boxes[_cell]["blown"]
		if _view.error_handler.check_build_resources(Wiring.BOX_FUSE_RESET_COST if blown else Wiring.BOX_FUSE_COST) \
				and _view.base_manager.fix_box_fuse(_cell):
			Audio.play("corrente_su" if blown else "ripara", -4.0))
	column.add_child(HSeparator.new())
	column.add_child(_fuse)
	_fuse_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fuse_text.custom_minimum_size = Vector2(330, 0)
	_fuse_text.add_theme_font_size_override("font_size", 14)
	column.add_child(_fuse_text)
	column.add_child(HSeparator.new())
	var levels := HBoxContainer.new()
	levels.add_theme_constant_override("separation", 6)
	column.add_child(levels)
	var name_label := Label.new()
	name_label.text = "Priorità:"
	name_label.tooltip_text = "Quando i kW non bastano per tutti, prima si servono le stanze oltre le scatole con priorità alta, per ultime quelle con priorità bassa"
	name_label.mouse_filter = Control.MOUSE_FILTER_STOP
	levels.add_child(name_label)
	for value: int in [Wiring.Priority.ALTA, Wiring.Priority.NORMALE, Wiring.Priority.BASSA]:
		var button := Button.new()
		button.toggle_mode = true
		button.text = String(Wiring.PRIORITY_NAMES[value]).capitalize()
		button.pressed.connect(func(): _view.base_manager.set_box(_cell, "priority", value))
		levels.add_child(button)
		_priorities[value] = button
	_remove.pressed.connect(func():
		var cell := _cell
		close_box()
		_on_wire_drawn(SectionView.REMOVE_WIRE, [cell] as Array[Vector2i]))
	column.add_child(_remove)


func show_box(cell: Vector2i) -> void:
	_view.close_room_box()
	_cell = cell
	Audio.play("seleziona")
	refresh()


func close_box() -> void:
	_cell = BaseLayout.NO_CELL
	_map.selected_box = BaseLayout.NO_CELL
	_map.box_rooms = {}
	box_panel.visible = false


## Aggiorna il riquadro (la scatola può essere sparita, o saltata).
func refresh() -> void:
	var graph: BaseGraph = GameState.base_graph
	if _cell == BaseLayout.NO_CELL or not graph.boxes.has(_cell) or not _map.electric:
		close_box()
		return
	_map.selected_box = _cell
	var box: Dictionary = graph.boxes[_cell]
	var closed := Wiring.is_closed(box)
	var state := "Fusibile saltato: il ramo è staccato finché non lo ripristini." if box["blown"] \
		else "" if box["on"] else "Spenta: di qui non passa corrente."
	_text.text = (state + "\n" if state != "" else "") + _beyond_text(graph, closed)
	_switch.text = "⏻ Spegni il ramo" if box["on"] else "⏻ Accendi il ramo"
	_switch.disabled = box["blown"]
	_fuse.disabled = box["fuse"] and not box["blown"]
	_fuse.text = "🔁 Ripristina il fusibile (%d⚙️)" % Wiring.BOX_FUSE_RESET_COST if box["blown"] else "🧯 Fusibile montato" if box["fuse"] \
		else "🧯 Monta un fusibile (%d⚙️)" % Wiring.BOX_FUSE_COST
	_fuse_text.text = "Quando i kW non bastano salta lui: il ramo si spegne tutto finché non lo ripristini, ma nessuna stanza si danneggia."
	for value: int in _priorities:
		_priorities[value].set_pressed_no_signal(value == box["priority"])
	_remove.text = "🧨 Togli la scatola (+%d⚙️)" % int(Wiring.box_refund(box))
	box_panel.visible = true
	box_panel.reset_size()
	# Accanto alla scatola, senza uscire dalla mappa
	var stage: Control = box_panel.get_parent()
	var spot := _map.cell_rect(_cell)
	var corner := _map.global_position - stage.global_position + spot.position
	var at := corner + Vector2(spot.size.x + 6, 0)
	if at.x + box_panel.size.x > stage.size.x - 8:
		at.x = corner.x - box_panel.size.x - 6
	box_panel.position = at.clamp(Vector2(8, 8), (stage.size - box_panel.size - Vector2(8, 8)).max(Vector2(8, 8)))


func _beyond_text(graph: BaseGraph, closed: bool) -> String:
	var beyond := {}
	if closed:
		beyond = graph.power_net().branch(_cell)
	else:
		# Aperta: si guarda che cosa riaccenderebbe
		beyond = PowerNet.new(graph, { _cell: true }).beyond(_cell)
	_map.box_rooms = beyond
	if beyond.is_empty():
		return "Oltre questa scatola nessuna stanza dipende solo da lei."
	var names: Array[String] = []
	var kw := 0.0
	for id: int in beyond:
		var room: RoomData = graph.nodes[id]
		names.append(SectionView._room_name(room.type))
		kw += room.get_load_kw()
	var cut_off := closed and not graph.power_net().reach(graph.power_net().generators()).has(graph.power_net().cell_nodes[_cell][0])
	var text := ("La linea prima di qui è interrotta. Restano attaccate: %s (%s kW)." if cut_off else "Oltre: %s (%s kW).") % [", ".join(names), PowerArt.kw(kw)]
	if cut_off and beyond.keys().any(func(id): return graph.nodes[id].on_battery):
		text += " Per ora le tiene accese un Accumulatore."
	return text
