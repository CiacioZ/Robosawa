# section_view.gd - Vista in sezione della base (GDD §2)
# Mostra il terreno del Bioma, le stanze con le macchine e le persone al lavoro, porte, corridoi,
# scale e ascensori, un piano di disegno sopra l'altro (SectionLayer): cosa si vede lo disegna
# SectionArt, dove sono le persone lo dice SectionPeople, qui stanno zoom, clic, nomi e segnali.
# Un clic su una stanza la seleziona;
# in modalità costruzione mostra la sagoma della nuova stanza (verde se si può costruire,
# rossa se no) con il costo, e un clic sulla casella la costruisce.
# Corridoi, scale e ascensori si disegnano: si preme su una casella e si trascina fino a un'altra
# (un clic solo fa una casella); mentre si trascina si vedono le caselle e il costo.
# Quando si sceglie la stanza per una persona, quelle dove può andare hanno il bordo
# verde e le altre sono scurite.
# La rotella del mouse ingrandisce e rimpicciolisce attorno al puntatore
# (con Maiusc scorre in orizzontale, come nel contenitore).
class_name SectionView
extends Control

signal room_clicked(room_id: int)
signal cell_clicked(cell: Vector2i)
## Clic su una casella vuota (o fuori dalla griglia) senza costruire: chiude il riquadro
signal empty_clicked
signal placing_cancelled
## Un tratto di rete disegnato da una casella all'altra (kind: BaseGraph.CORRIDOIO… oppure REMOVE)
signal line_drawn(kind: String, from: Vector2i, to: Vector2i)
## Clic destro mentre si sceglie la stanza per una persona
signal assign_cancelled

## Dimensione di una casella con lo zoom al 100% (un pixel d'arte = un punto)
const BASE_CELL := SectionArt.CELL
const ZOOM_LEVELS: Array[float] = [0.5, 0.75, 1.0, 1.25, 1.5]
const MIN_ZOOM := 0.5
const MAX_ZOOM := 1.5
## Ridisegni al secondo per le animazioni di stanze e personale
const ANIM_RATE := 12.0
## Spazio a sinistra per i numeri dei piani, e sopra la base
const MARGIN := Vector2(28, 4)
## Bordo a destra e sotto la griglia
const PADDING := 4.0
## Altezza della trave in cima a ogni stanza (dove sta il nome) e del bordo del pavimento
const BEAM := 10.0
const SKIRTING := 3.0
const FONT_SIZE := 9
const MIN_FONT_SIZE := 9
const NOTE_FONT_SIZE := 13

const HP_COLORS := [Color(0.95, 0.25, 0.2), Color(0.98, 0.65, 0.15), Color(0.42, 0.88, 0.36)]
const HP_BACK := Color(0.07, 0.08, 0.12)
const NAME_COLOR := Color("#fff4d6")
const LEVEL_COLOR := Color("#ffd75e")
## Bordo delle stanze dove può andare la persona da assegnare
const ASSIGN_COLOR := Color(0.45, 0.95, 0.45)
## Nomi corti, per le stanze troppo strette
const SHORT_NAMES := {
	RoomData.RoomType.GENERATORE: "Gen.",
	RoomData.RoomType.LABORATORIO: "Lab.",
	RoomData.RoomType.INFERMERIA: "Medici",
	RoomData.RoomType.BIBLIOTECA: "Libri",
	RoomData.RoomType.ACCUMULATORE: "Batt.",
	RoomData.RoomType.DEPOSITO_SCORIE: "Scorie",
	RoomData.RoomType.STABILIZZATORE: "Stabil.",
	RoomData.RoomType.SALA_GIOCHI: "Giochi",
	RoomData.RoomType.GIARDINO_ZEN: "Zen",
}
## Cosa dicono i segnali appesi sotto la trave (disegni in art.json, "signs")
const SIGN_NAMES := {
	"aria": "perde aria",
	"acqua": "allagata",
	"parassiti": "infestata dai parassiti",
	"spento": "spenta dal pannello",
	"fusibile": "fusibile saltato",
	"senza_cavo": "senza cavo verso un Generatore",
	"buio": "al buio",
	"batteria": "va a batteria",
	"fame": "il nucleo ha fame",
	"senza_personale": "manca il personale",
	"interferenza": "interferenza magnetica",
	"polo_n": "polo Nord",
	"polo_s": "polo Sud",
	"danno": "sta per cedere",
}
## Segnali che lampeggiano: chiedono di fare qualcosa subito
const URGENT_SIGNS := ["aria", "acqua", "parassiti", "fusibile", "fame", "danno"]

## Stanza selezionata (bordo giallo)
var selected_id := -1
## Tipo di stanza da costruire (RoomData.RoomType), -1 fuori dalla modalità costruzione
var placing_type := -1
## Che cosa si sta disegnando: BaseGraph.CORRIDOIO, SCALA, ASCENSORE, REMOVE per togliere, "" se niente
var drawing := ""
const REMOVE := "togli"
## Casella da cui si trascina (NO_CELL se non si sta trascinando)
var _from := BaseLayout.NO_CELL
## Caselle della rete con la corrente
var _lit := {}
## Persona di cui si sceglie la stanza (null fuori da questa modalità)
var assigning: StaffData = null
## Per ogni stanza (id → motivo) perché la persona non può andarci; "" se può
var assign_errors := {}
var _hover_room := -1
## Segnali da appendere in ogni stanza (id → nomi in SIGN_NAMES), dal più importante,
## preparati dalla vista della base
var signs := {}
var _hover := BaseLayout.NO_CELL
var zoom := 1.0
var _cell := BASE_CELL
var _font_size := FONT_SIZE
## Angolo in alto a sinistra della griglia, in punti
var _origin := MARGIN
var _anim_time := 0.0
var _anim_tick := -1
## Persone disegnate: [riquadro in punti, frase del suggerimento], per _get_tooltip
var _people_hits: Array = []
## Persone di ogni stanza all'ultimo disegno (id → SectionPeople.places)
var _places := {}

## I piani del disegno, dal più lontano al più vicino
var _ground: SectionLayer
var _rooms: SectionLayer
var _people: SectionLayer
var _front: SectionLayer
var _lights: SectionLayer
var _notes: SectionLayer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	# Il terreno riempie tutta la mappa anche se la base è più piccola
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Serve un testo non vuoto perché il motore chieda _get_tooltip
	tooltip_text = " "
	_ground = _layer(_paint_ground)
	_rooms = _layer(_paint_rooms)
	_people = _layer(_paint_people)
	_front = _layer(_paint_front)
	_lights = _layer(_paint_lights, true, true)
	_notes = _layer(_paint_notes, false)
	resized.connect(_arrange)
	var scroll := get_parent() as ScrollContainer
	if scroll != null:
		scroll.resized.connect(_arrange)
	refresh()


func _layer(painter: Callable, art := true, additive := false) -> SectionLayer:
	var layer := SectionLayer.new(painter, art, additive)
	add_child(layer)
	return layer


func _process(delta: float) -> void:
	if not is_visible_in_tree() or GameState.base_graph == null:
		return
	_anim_time += delta
	var tick := int(_anim_time * ANIM_RATE)
	if tick != _anim_tick:
		_anim_tick = tick
		_redraw_moving()


## Ridisegna quello che si muove (tutto tranne il terreno).
func _redraw_moving() -> void:
	if _rooms == null:
		return
	for layer: SectionLayer in [_rooms, _people, _front, _lights, _notes]:
		layer.queue_redraw()


## Ridisegna con i segnali e la selezione dati.
func refresh(room_signs: Dictionary = signs, selected: int = selected_id) -> void:
	signs = room_signs
	selected_id = selected
	if GameState.base_graph != null:
		_lit = SectionArt.lit_cells(GameState.base_graph)
	_arrange()


## Mette a posto i piani di disegno per lo zoom e lo spazio di adesso.
func _arrange() -> void:
	if GameState.base_graph == null or _ground == null:
		return
	_origin = _origin_for(zoom)
	custom_minimum_size = grid_pixels()
	for layer: SectionLayer in [_ground, _rooms, _people, _front, _lights]:
		layer.position = _origin
		layer.scale = Vector2(zoom, zoom)
	# Un piano senza dimensioni non si disegnerebbe più appena la mappa scorre
	for layer: SectionLayer in [_ground, _rooms, _people, _front, _lights, _notes]:
		layer.size = size.max(custom_minimum_size)
	_ground.queue_redraw()
	_redraw_moving()


## Lo spazio della mappa (quello del contenitore, se c'è).
func _view_size() -> Vector2:
	var scroll := get_parent() as ScrollContainer
	return scroll.size if scroll != null else size


## Dove comincia la griglia: al centro se la mappa è più larga della base; sopra ci sta il
## paesaggio, intero se c'è da scorrere, altrimenti quanto ne entra.
func _origin_for(at_zoom: float) -> Vector2:
	var grid := Vector2(BaseLayout.grid_size()) * BASE_CELL * at_zoom
	var view := _view_size()
	var sky := float(PixelArt.spec().get("terrain", {}).get("surface_height", 0)) * at_zoom
	var spare := view.y - grid.y - PADDING
	if spare >= 0.0:
		sky = minf(sky, spare)
	return Vector2(maxf(MARGIN.x, (view.x - grid.x) / 2.0), maxf(MARGIN.y, sky)).floor()


## Dimensione in pixel della sezione intera allo zoom corrente.
func grid_pixels() -> Vector2:
	return Vector2(MARGIN.x, _origin.y) + Vector2(BaseLayout.grid_size()) * _cell + Vector2(PADDING, PADDING)


## Cambia lo zoom. anchor: punto della sezione (coordinate locali) che deve restare
## fermo sotto il puntatore; senza anchor resta fermo il centro della vista.
func set_zoom(value: float, anchor: Vector2 = Vector2(-1, -1)) -> void:
	var old := zoom
	var old_origin := _origin
	zoom = snap_zoom(value)
	_cell = BASE_CELL * zoom
	_font_size = maxi(MIN_FONT_SIZE, roundi(FONT_SIZE * zoom))
	var scroll := get_parent() as ScrollContainer
	var view_pos := Vector2.ZERO
	if scroll != null:
		var offset := Vector2(scroll.scroll_horizontal, scroll.scroll_vertical)
		if anchor.x < 0:
			anchor = offset + scroll.size / 2.0
		view_pos = anchor - offset
	refresh()
	if scroll != null and old != zoom:
		# Il contenitore aggiorna i limiti di scorrimento solo dopo il nuovo layout
		var target := _origin + (anchor - old_origin) * zoom / old - view_pos
		await get_tree().process_frame
		scroll.scroll_horizontal = int(target.x)
		scroll.scroll_vertical = int(target.y)


## Lo scatto di zoom più vicino a value.
static func snap_zoom(value: float) -> float:
	var best: float = ZOOM_LEVELS[0]
	for level in ZOOM_LEVELS:
		if absf(level - value) < absf(best - value) - 0.0001:
			best = level
	return best


func zoom_in(anchor: Vector2 = Vector2(-1, -1)) -> void:
	for level in ZOOM_LEVELS:
		if level > zoom + 0.001:
			set_zoom(level, anchor)
			return


func zoom_out(anchor: Vector2 = Vector2(-1, -1)) -> void:
	for i in range(ZOOM_LEVELS.size() - 1, -1, -1):
		if ZOOM_LEVELS[i] < zoom - 0.001:
			set_zoom(ZOOM_LEVELS[i], anchor)
			return


## Lo zoom più grande con cui tutta la base entra in view_size.
func fitted_zoom(view_size: Vector2) -> float:
	var full := Vector2(BaseLayout.grid_size()) * BASE_CELL
	var space := view_size - MARGIN - Vector2(8, 8)
	var fitted := minf(space.x / full.x, space.y / full.y)
	var best: float = ZOOM_LEVELS[0]
	for level in ZOOM_LEVELS:
		if level <= fitted + 0.001:
			best = level
	return best


func fit_to(view_size: Vector2) -> void:
	set_zoom(fitted_zoom(view_size))


func start_placing(type: RoomData.RoomType) -> void:
	drawing = ""
	placing_type = type
	_redraw_all()


## Smette di costruire: stanze e rete.
func stop_placing() -> void:
	placing_type = -1
	drawing = ""
	_from = BaseLayout.NO_CELL
	_redraw_all()


## Da adesso trascinare sulla mappa disegna un tratto di rete (finché non si smette).
func start_drawing(kind: String) -> void:
	placing_type = -1
	drawing = kind
	_from = BaseLayout.NO_CELL
	_redraw_all()


func is_building() -> bool:
	return placing_type != -1 or drawing != ""


## Scelta della stanza per una persona: errors dice per ogni stanza perché non può andarci.
func start_assigning(staff: StaffData, errors: Dictionary) -> void:
	assigning = staff
	assign_errors = errors
	_redraw_all()


func stop_assigning() -> void:
	assigning = null
	assign_errors = {}
	_hover_room = -1
	_redraw_all()


## Anche il terreno: costruendo si vede la griglia delle caselle.
func _redraw_all() -> void:
	if _ground != null:
		_ground.queue_redraw()
	_redraw_moving()


func cell_at(pos: Vector2) -> Vector2i:
	var c := ((pos - _origin) / _cell).floor()
	return Vector2i(int(c.x), int(c.y))


func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(_origin + Vector2(cell) * _cell, _cell)


func room_rect(room: RoomData) -> Rect2:
	return Rect2(_origin + Vector2(room.position) * _cell, Vector2(room.get_width(), room.get_height()) * _cell)


# --- Input ---

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var cell := cell_at(event.position)
		if cell != _hover:
			_hover = cell
			if is_building():
				_redraw_moving()
			if assigning != null:
				var room_id: int = BaseLayout.room_cells().get(cell, -1)
				if room_id != _hover_room:
					_hover_room = room_id
					_redraw_moving()
	elif event is InputEventMouseButton and event.pressed and not event.shift_pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_in(event.position)
		else:
			zoom_out(event.position)
		accept_event()
	elif event is InputEventMouseButton and not event.pressed:
		# Lasciato il tasto, il tratto è finito
		if event.button_index == MOUSE_BUTTON_LEFT and _from != BaseLayout.NO_CELL:
			var from := _from
			_from = BaseLayout.NO_CELL
			_redraw_moving()
			line_drawn.emit(drawing, from, _clamped(cell_at(event.position)))
			accept_event()
	elif event is InputEventMouseButton and event.pressed:
		var cell := cell_at(event.position)
		if event.button_index == MOUSE_BUTTON_RIGHT and _from != BaseLayout.NO_CELL:
			_from = BaseLayout.NO_CELL       # si annulla solo il tratto
			_redraw_moving()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT and is_building():
			stop_placing()
			placing_cancelled.emit()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and drawing != "":
			if BaseLayout.in_grid(cell):
				_from = cell
				_hover = cell
				_redraw_moving()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT and assigning != null:
			assign_cancelled.emit()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and BaseLayout.in_grid(cell):
			if placing_type != -1:
				cell_clicked.emit(cell)
			else:
				var id: int = BaseLayout.room_cells().get(cell, -1)
				if id != -1:
					room_clicked.emit(id)
				else:
					empty_clicked.emit()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and placing_type == -1:
			empty_clicked.emit()


static func _clamped(cell: Vector2i) -> Vector2i:
	return cell.clamp(Vector2i.ZERO, BaseLayout.grid_size() - Vector2i.ONE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != BaseLayout.NO_CELL and _from == BaseLayout.NO_CELL:
		_hover = BaseLayout.NO_CELL
		_hover_room = -1
		_redraw_moving()


func _get_tooltip(at_position: Vector2) -> String:
	if GameState.base_graph == null:
		return ""
	var cell := cell_at(at_position)
	if not BaseLayout.in_grid(cell):
		return ""
	if assigning != null:
		var target: int = BaseLayout.room_cells().get(cell, -1)
		if target != -1:
			var error: String = assign_errors.get(target, "")
			return "%s — %s" % [_room_name(GameState.base_graph.nodes[target].type),
				error if error != "" else "clic per mandare qui %s" % assigning.name]
	for i in range(_people_hits.size() - 1, -1, -1):
		if _people_hits[i][0].has_point(at_position):
			return _people_hits[i][1]
	var id: int = BaseLayout.room_cells().get(cell, -1)
	if id != -1:
		return _room_tooltip(GameState.base_graph.nodes[id])
	var graph: BaseGraph = GameState.base_graph
	if graph.passages.has(cell):
		return _passage_tooltip(graph.passages[cell], cell)
	var passage: String = BaseLayout.passage_cells().get(cell, "")
	if passage != "":
		return BaseLayout.PASSAGE_NAMES[passage]
	if graph.rubble.has(cell):
		return "Macerie: tra %d s ci si può costruire una stanza. Un corridoio può passarci subito (+%d⚙️)" % [
			BaseLayout.rubble_seconds([cell] as Array[Vector2i]), BaseLayout.RUBBLE_PASSAGE_COST]
	if BaseLayout.is_excavated(cell):
		return "Zona scavata (piano %d)" % -cell.y
	return "Roccia: scavare costa %d⚙️ (piano %d)" % [BaseLayout.dig_cost([cell] as Array[Vector2i]), -cell.y]


func _passage_tooltip(p: Dictionary, cell: Vector2i) -> String:
	var text: String = BaseLayout.PASSAGE_NAMES[p["kind"]]
	if p["hp"] <= 0:
		return "%s crollato: non ci si passa finché un Manutentore non lo riapre (%d%%). Se hai fretta, toglilo e rifallo" % [text, 100 * p.get("mend", 0) / p["max_hp"]]
	if p["hp"] < p["max_hp"]:
		text += " · danneggiato (HP %d/%d)" % [p["hp"], p["max_hp"]]
	if not _lit.has(cell):
		text += " · senza corrente"
	return text


func _room_tooltip(room: RoomData) -> String:
	var parts: Array[String] = ["%s Lv%d" % [_room_name(room.type), room.level]]
	for key: String in signs.get(room.id, []):
		parts.append(SIGN_NAMES.get(key, key))
	parts.append("HP %d/%d" % [room.hp, room.max_hp])
	return " · ".join(parts)


# --- Piani del disegno (in pixel d'arte, dall'angolo della griglia) ---

func _paint_ground(layer: SectionLayer) -> void:
	SectionArt.draw_ground(layer, Rect2(-_origin / zoom, size.max(custom_minimum_size) / zoom))
	if not is_building():
		return
	# Le caselle, solo mentre si sceglie dove costruire
	var grid := BaseLayout.grid_size()
	var full := Vector2(grid) * BASE_CELL
	for x in range(grid.x + 1):
		layer.draw_rect(Rect2(x * BASE_CELL.x - 0.5, 0, 1, full.y), Color(1, 1, 1, 0.16))
	for y in range(grid.y + 1):
		layer.draw_rect(Rect2(0, y * BASE_CELL.y - 0.5, full.x, 1), Color(1, 1, 1, 0.16))


func _paint_rooms(layer: SectionLayer) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return
	SectionArt.draw_network(layer, graph, _lit)
	SectionArt.draw_lifts(layer, graph, _anim_time)
	for id in graph.nodes:
		SectionArt.draw_room(layer, graph.nodes[id], _anim_time)
	SectionArt.draw_shafts(layer, graph, _anim_time)
	SectionArt.draw_doors(layer, graph, _anim_time)
	SectionArt.draw_network_doors(layer, graph)
	SectionArt.draw_tubes(layer, graph, _anim_time)


func _paint_people(layer: SectionLayer) -> void:
	_people_hits.clear()
	_places.clear()
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return
	var by_room := {}
	for s in GameState.staff:
		if graph.nodes.has(s.assigned_room_id):
			by_room.get_or_add(s.assigned_room_id, []).append(s)
	for id in by_room:
		var room: RoomData = graph.nodes[id]
		var corner := Vector2(room.position) * BASE_CELL
		var tint := Color.WHITE if SectionArt.is_working(room) else SectionArt.DARK.lightened(0.5)
		var there := SectionPeople.places(room, by_room[id], _anim_time)
		_places[id] = there
		for p: Dictionary in there["people"]:
			var pos: Vector2 = corner + p["pos"]
			StaffVisuals.draw_person(layer, p["staff"], p["pose"], p["frame"], pos, p["face"], tint)
			var box := Rect2(pos + Vector2(-11, -13), Vector2(33, 14)) if p["pose"] in StaffVisuals.LYING \
				else Rect2(pos + Vector2(-8, -32), Vector2(16, 33))
			_people_hits.append([Rect2(_origin + box.position * zoom, box.size * zoom),
				"%s (%s) — %s" % [p["staff"].name, StaffRules.ROLE_NAMES[p["staff"].role], StaffVisuals.describe(p["staff"], room)]])


func _paint_front(layer: SectionLayer) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return
	for id in graph.nodes:
		SectionArt.draw_flood(layer, graph.nodes[id], _anim_time)
	for id in _places:
		if not graph.nodes.has(id):
			continue
		for p: Dictionary in _places[id]["people"]:
			if _bubble_now(p):
				_draw_bubble(layer, graph.nodes[id], p)


## I fumetti di chi sta male restano sempre; quelli di chi dorme, si cura o si rilassa vanno e
## vengono, così una stanza piena non è coperta di nuvolette.
func _bubble_now(p: Dictionary) -> bool:
	if p["icon"] in ["z", "cuore", "nota"]:
		return fposmod(_anim_time + p["staff"].id * 2.3, 7.0) < 2.6
	return p["icon"] != ""


## Fumetto accanto alla testa (z, cuore, nota…), dentro la stanza; ondeggia piano.
func _draw_bubble(layer: SectionLayer, room: RoomData, p: Dictionary) -> void:
	var icons: Dictionary = PixelArt.spec().get("icons", {})
	var tex := PixelArt.texture(icons.get("image", ""))
	var k := PixelArt.icon_index(p["icon"])
	if tex == null or k < 0:
		return
	var icon_size := PixelArt.vec(icons["size"])
	var box := Rect2(Vector2(room.position) * BASE_CELL, Vector2(room.get_width(), room.get_height()) * BASE_CELL)
	var pos: Vector2 = box.position + p["pos"] + StaffVisuals.neck(p["staff"], p["pose"], p["frame"], p["face"])
	pos += Vector2(4 if p["pose"] not in StaffVisuals.LYING else -4, -icon_size.y - 6)
	pos.y -= float(int(_anim_time * 1.5 + p["staff"].id) % 2)
	pos.x = clampf(pos.x, box.position.x + 2, box.end.x - icon_size.x - 2)
	pos.y = maxf(pos.y, box.position.y + BEAM)
	layer.draw_texture_rect_region(tex, Rect2(pos.round(), icon_size), Rect2(Vector2(k * icon_size.x, 0), icon_size))


func _paint_lights(layer: SectionLayer) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return
	SectionArt.draw_network_lights(layer, graph, _lit)
	for id in graph.nodes:
		SectionArt.draw_lights(layer, graph.nodes[id], _anim_time)


# --- Nomi, segnali e selezione (in punti, sopra a tutto) ---

func _paint_notes(layer: SectionLayer) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return
	var font := get_theme_default_font()
	for y in BaseLayout.grid_size().y:
		var text := str(-y)
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_FONT_SIZE).x
		_text(layer, font, Vector2(_origin.x - width - 7, _origin.y + (y + 0.5) * _cell.y + 5), text, Color(1, 1, 1, 0.85), NOTE_FONT_SIZE)
	for id in graph.nodes:
		_note_room(layer, font, graph.nodes[id])
	_draw_assign_targets(layer, graph)
	_draw_ghost(layer, font)
	_draw_line_ghost(layer, font)


func _note_room(layer: SectionLayer, font: Font, room: RoomData) -> void:
	var rect := room_rect(room)
	if room.hp < room.max_hp:
		_draw_health(layer, rect, clampf(float(room.hp) / room.max_hp, 0.0, 1.0))
	_draw_name(layer, font, room, rect)
	_draw_signs(layer, room.id, rect)
	var hidden: int = _places.get(room.id, {}).get("hidden", 0)
	if hidden > 0:
		var more := "+%d" % hidden
		var width := font.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_FONT_SIZE).x
		_text(layer, font, rect.end - Vector2(width + 5, 5 * zoom), more, Color.WHITE, NOTE_FONT_SIZE)
	if room.id == selected_id:
		layer.draw_rect(rect.grow(-0.5), UiPalette.INK, false, 5.0)
		layer.draw_rect(rect.grow(-0.5), UiPalette.YELLOW, false, 2.5)


## Il nome sulla trave col livello a destra: se lo spazio non basta il livello diventa un
## numero, poi il nome si abbrevia, poi il livello sparisce (resta nel suggerimento).
func _draw_name(layer: SectionLayer, font: Font, room: RoomData, rect: Rect2) -> void:
	var full := _room_name(room.type).to_upper()
	var short := String(SHORT_NAMES.get(room.type, full)).to_upper()
	var side := 9.0 * zoom
	var space := rect.size.x - side - 7.0 * zoom
	var baseline := rect.position.y + BEAM * zoom / 2.0 + _font_size * 0.36
	for text: Array in [[full, "Lv%d" % room.level], [full, str(room.level)], [short, str(room.level)], [short, ""]]:
		var level_width := font.get_string_size(text[1], HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
		var left := space - level_width - (3.0 if text[1] != "" else 0.0)
		if text[1] != "" and font.get_string_size(text[0], HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x > left:
			continue
		_text(layer, font, Vector2(rect.position.x + side, baseline), text[0], NAME_COLOR, _font_size, left)
		_text(layer, font, Vector2(rect.end.x - 7.0 * zoom - level_width, baseline), text[1], LEVEL_COLOR, _font_size)
		return


## Quanto è malridotta la stanza: una barra lungo il pavimento, solo se è danneggiata.
func _draw_health(layer: SectionLayer, rect: Rect2, ratio: float) -> void:
	var height := maxf(3.0, SKIRTING * zoom)
	var bar := Rect2(rect.position.x + 2 * zoom, rect.end.y - height - 0.5, rect.size.x - 4 * zoom, height)
	layer.draw_rect(bar.grow(1), HP_BACK)
	var color: Color = HP_COLORS[2] if ratio >= 0.66 else (HP_COLORS[1] if ratio >= 0.33 else HP_COLORS[0])
	layer.draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), color)


## I segnali appesi sotto la trave, da destra; quelli urgenti lampeggiano.
func _draw_signs(layer: SectionLayer, id: int, rect: Rect2) -> void:
	var info: Dictionary = PixelArt.spec().get("signs", {})
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var sign_size := PixelArt.vec(info["size"])
	var shown := sign_size * maxf(zoom, 0.8)
	var pos := Vector2(rect.end.x - 3 * zoom, rect.position.y + (BEAM + 2) * zoom)
	for key: String in signs.get(id, []):
		var k := PixelArt.sign_index(key)
		pos.x -= shown.x + 1
		if k < 0 or pos.x < rect.position.x:
			continue
		var glow := 1.0 + (0.45 * maxf(0.0, sin(_anim_time * 6.0)) if key in URGENT_SIGNS else 0.0)
		layer.draw_texture_rect_region(tex, Rect2(pos, shown), Rect2(Vector2(k * sign_size.x, 0), sign_size), Color(glow, glow, glow))


## Scelta della stanza per una persona: bordo verde pulsante dove può andare (riempito
## sotto il puntatore), stanze scurite dove non può.
func _draw_assign_targets(layer: SectionLayer, graph: BaseGraph) -> void:
	if assigning == null:
		return
	var pulse := 0.65 + 0.35 * sin(_anim_time * 5.0)
	for id in graph.nodes:
		var rect := room_rect(graph.nodes[id]).grow(-2)
		if assign_errors.get(id, "") != "":
			layer.draw_rect(rect, Color(0, 0, 0, 0.55))
			continue
		if id == _hover_room:
			layer.draw_rect(rect, Color(ASSIGN_COLOR, 0.25))
		layer.draw_rect(rect, Color(ASSIGN_COLOR, pulse), false, 3.0)


func _draw_ghost(layer: SectionLayer, font: Font) -> void:
	if placing_type == -1 or not BaseLayout.in_grid(_hover):
		return
	var error := BaseLayout.placement_error(placing_type, _hover)
	var rect := Rect2(_origin + Vector2(_hover) * _cell,
		Vector2(RoomData.width_of(placing_type), RoomData.height_of(placing_type)) * _cell)
	var ok := error == ""
	var color := Color(0.3, 0.9, 0.4) if ok else Color(0.95, 0.25, 0.25)
	# L'anteprima della stanza, colorata di verde o di rosso
	var info := PixelArt.room_info(placing_type)
	var tex := PixelArt.texture(info.get("image", ""))
	if tex != null:
		var art := Vector2(RoomData.width_of(placing_type), RoomData.height_of(placing_type)) * BASE_CELL
		layer.draw_texture_rect_region(tex, rect, Rect2(Vector2.ZERO, art), Color(color.lightened(0.5), 0.75))
	layer.draw_rect(rect, Color(color, 0.22))
	layer.draw_rect(rect, color, false, 2.0)
	var text := "%s: %s" % [_room_name(placing_type), RoomData.cost_text(placing_type,
		BaseLayout.placement_cost(placing_type, _hover) - RoomData.BASE_COSTS[placing_type])] if ok else error
	_tag(layer, font, rect, text, color)


## Il tratto che si sta disegnando: verdi le caselle da costruire, gialle quelle che ci sono già,
## rosse se non si può. Prima di premere, solo la casella sotto il puntatore.
func _draw_line_ghost(layer: SectionLayer, font: Font) -> void:
	if drawing == "" or not (BaseLayout.in_grid(_hover) or _from != BaseLayout.NO_CELL):
		return
	var to := _clamped(_hover)
	var from := _from if _from != BaseLayout.NO_CELL else to
	var good := Color(0.3, 0.9, 0.4)
	var bad := Color(0.95, 0.25, 0.25)
	var cells: Array[Vector2i] = []
	var text := ""
	var tint := Color(1.0, 0.55, 0.2)
	if drawing == REMOVE:
		cells = BaseLayout.removable(from, to)
		text = "Togli: +%d⚙️" % BaseLayout.passage_refund(cells) if not cells.is_empty() else "Niente da togliere"
		for c in cells:
			_mark(layer, c, tint)
		if cells.is_empty():
			tint = bad
			_mark(layer, to, bad)
	else:
		var plan := BaseLayout.plan_line(drawing, from, to)
		cells = plan["line"]
		var ok: bool = plan["error"] == ""
		for c in cells:
			_mark(layer, c, bad if not ok else good if c in plan["cells"] else UiPalette.YELLOW)
		if cells.is_empty():
			_mark(layer, to, bad)
		text = "%s: %d⚙️" % [BaseLayout.PASSAGE_NAMES[drawing], plan["cost"]] if ok else plan["error"]
		tint = good if ok else bad
	_tag(layer, font, cell_rect(to), text, tint)


## Il cartellino con costo o motivo, in mezzo a quello che si sta per costruire.
func _tag(layer: SectionLayer, font: Font, rect: Rect2, text: String, color: Color) -> void:
	var box := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_FONT_SIZE) + Vector2(16, 6)
	var pos := rect.get_center() - box / 2.0
	pos.x = clampf(pos.x, 4.0, maxf(size.x - box.x - 4.0, 4.0))
	var back := Rect2(pos.round(), box.round())
	layer.draw_rect(back, Color(UiPalette.INK, 0.92))
	layer.draw_rect(back, color, false, 2.0)
	layer.draw_string(font, back.position + Vector2(8, 3 + font.get_ascent(NOTE_FONT_SIZE)), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_FONT_SIZE, Color.WHITE)


func _mark(layer: SectionLayer, cell: Vector2i, color: Color) -> void:
	layer.draw_rect(cell_rect(cell), Color(color, 0.28))
	layer.draw_rect(cell_rect(cell).grow(-1), color, false, 2.0)


# --- Utilità ---

static func _room_name(type: int) -> String:
	return RoomData.RoomType.keys()[type].capitalize()


## Testo con il contorno scuro, accorciato con "…" se non entra in max_width.
func _text(layer: SectionLayer, font: Font, pos: Vector2, text: String, color: Color, font_size: int, max_width: float = -1.0) -> void:
	if max_width > 0 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
		while text.length() > 1 and font.get_string_size(text + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_width:
			text = text.left(-1)
		text += "…"
	layer.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color(0.04, 0.05, 0.08, 0.85))
	layer.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
