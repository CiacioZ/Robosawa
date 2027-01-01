# section_view.gd - Vista in sezione della base (GDD §2)
# Mostra il terreno del Bioma, le stanze con le macchine e le persone al lavoro, porte, corridoi,
# scale e ascensori, un piano di disegno sopra l'altro (SectionLayer): cosa si vede lo disegna
# SectionArt, dove sono le persone lo dice SectionPeople, qui stanno zoom, clic, nomi e segnali.
# Un clic su una stanza la seleziona;
# in modalità costruzione mostra la sagoma della nuova stanza (verde se si può costruire,
# rossa se no) con il costo, e un clic sulla casella la costruisce.
# Corridoi, scale e ascensori si disegnano: si preme su una casella e si trascina fino a un'altra
# (un clic solo fa una casella); mentre si trascina si vedono le caselle e il costo.
# La seconda vista (electric) scurisce la base e mostra l'impianto elettrico (PowerArt): canaline e
# scatole si posano seguendo il puntatore, casella per casella; tornando indietro si accorcia.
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
## Una linea elettrica disegnata (kind: Wiring.CANALINA, DORSALE, BOX o REMOVE_WIRE)
signal wire_drawn(kind: String, path: Array[Vector2i])
## Clic su una scatola di derivazione, nella vista dell'impianto
signal box_clicked(cell: Vector2i)
## Clic su un intruso
signal raider_clicked(unit: Dictionary)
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
	RoomData.RoomType.HANGAR_NAVICELLA: "Navicella",
	RoomData.RoomType.HANGAR_SUPPORTO: "Supporto",
	RoomData.RoomType.GIARDINO_ZEN: "Zen",
	RoomData.RoomType.ADDESTRAMENTO: "Addestr.",
	RoomData.RoomType.SALA_TRASMISSIONI: "Diretta",
}
## Cosa dicono i segnali appesi sotto la trave (disegni in art.json, "signs")
const SIGN_NAMES := {
	"aria": "perde aria",
	"acqua": "allagata",
	"parassiti": "infestata dai parassiti",
	"spento": "spenta dal pannello",
	"fusibile": "fusibile del ramo saltato",
	"senza_cavo": "non collegata a un Generatore",
	"buio": "al buio",
	"batteria": "va a batteria",
	"fame": "il nucleo ha fame",
	"senza_personale": "manca il personale",
	"fuori_turno": "ferma: a quest'ora non c'è nessuno di turno",
	"pozzo": "il pozzo di lancio è crollato: di qui non si parte finché un Manutentore non lo sgombera",
	"interferenza": "interferenza magnetica",
	"polo_n": "polo Nord",
	"polo_s": "polo Sud",
	"danno": "rovinata",
}
## Segnali che lampeggiano: chiedono di fare qualcosa subito
## Quanto resta sulla stanza colpita la scritta con gli HP persi e la causa
const HIT_SECONDS := 6.0
const HIT_FLASH := 0.45
const HIT_FONT_SIZE := 17
const HIT_COLOR := Color(1.0, 0.36, 0.28)
const URGENT_SIGNS := ["aria", "pozzo", "acqua", "parassiti", "fusibile", "fame", "danno"]

## Un attimo di silenzio prima che si aprano i portelli
const LAUNCH_PAUSE := 0.3

## Stanza selezionata (bordo giallo)
var selected_id := -1
## Tipo di stanza da costruire (RoomData.RoomType), -1 fuori dalla modalità costruzione
var placing_type := -1
## Che cosa si sta disegnando: BaseGraph.CORRIDOIO, SCALA, ASCENSORE, REMOVE per togliere, "" se niente
var drawing := ""
const REMOVE := "togli"
const BOX := "scatola"
const REMOVE_WIRE := "togli_canalina"
const WIRE_TOOLS := [Wiring.CANALINA, Wiring.DORSALE, BOX, REMOVE_WIRE]
## La vista dell'impianto elettrico
var electric := false
## Il riepilogo della rete (PowerManager.update_grid) e quello che ne serve al disegno
var power_report := {}
var _power := { "live": {}, "labels": [] }
var selected_box := BaseLayout.NO_CELL
var box_rooms := {}              # le stanze oltre la scatola scelta
## Le caselle della linea che si sta disegnando
var _path: Array[Vector2i] = []
## Casella da cui si trascina (NO_CELL se non si sta trascinando)
var _from := BaseLayout.NO_CELL
## Caselle della rete con la corrente
var _lit := {}
var _room_cells := {}             # casella → stanza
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
## Colpi da mostrare: { room, amount, cause, start }
var _hits: Array[Dictionary] = []
var _seen := {}                  # stanza → { hp }: com'era l'ultima volta
var _seen_graph: BaseGraph
## Dice se qualcosa copre la mappa (scontro, planisfero): finché è così i colpi aspettano
var is_covered := Callable()
var _anim_tick := -1
## Persone disegnate: [riquadro in punti, frase del suggerimento], per _get_tooltip
var _people_hits: Array = []
## Persone di ogni stanza all'ultimo disegno (id → SectionPeople.places)
var _places := {}

## Incursioni: il disegno, la strada degli intrusi e i riquadri su cui si clicca
var raid_art := RaidArt.new()
## Chi va a piedi da una stanza all'altra (lo dà la vista della base; senza, si ricompare di là)
var walks: WalkManager
var raid_routes: Array = []            # una per trivella, vedi RaidManager.routes
var _gate_looked := 0
var _raider_boxes: Array = []

## I piani del disegno, dal più lontano al più vicino
var _ground: SectionLayer
var _rooms: SectionLayer
var _people: SectionLayer
var _front: SectionLayer
var _lights: SectionLayer
var _wires: SectionLayer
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
	_wires = _layer(_paint_wires)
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
		if not is_covered.is_valid() or not is_covered.call():
			_watch_damage()
		raid_art.tick(_anim_time)
		_redraw_moving()


## Confronta gli HP con quelli di prima: ogni stanza che ne ha persi mostra quanti e perché.
func _watch_damage() -> void:
	var graph: BaseGraph = GameState.base_graph
	for hit in _hits.duplicate():
		if _anim_time - hit["start"] > HIT_SECONDS:
			_hits.erase(hit)
	if _seen_graph != graph:
		_seen_graph = graph      # un'altra partita: niente da confrontare
		_seen = {}
		_hits = []
	for id: int in graph.nodes:
		var room: RoomData = graph.nodes[id]
		var before: Dictionary = _seen.get(id, {})
		if not before.is_empty() and room.hp < before["hp"]:
			_hits.append({ "room": id, "amount": before["hp"] - room.hp, "cause": room.last_cause, "start": _anim_time })
		_seen[id] = { "hp": room.hp }


## Quanti secondi fa la stanza è stata colpita (INF se da troppo tempo).
func seconds_since_hit(id: int) -> float:
	var result := INF
	for hit in _hits:
		if hit["room"] == id:
			result = minf(result, _anim_time - hit["start"])
	return result


## Ridisegna quello che si muove (tutto tranne il terreno).
func _redraw_moving() -> void:
	if _rooms == null:
		return
	for layer: SectionLayer in [_rooms, _people, _front, _lights, _wires, _notes]:
		layer.queue_redraw()


## Ridisegna con i segnali e la selezione dati.
func refresh(room_signs: Dictionary = signs, selected: int = selected_id) -> void:
	signs = room_signs
	selected_id = selected
	if GameState.base_graph != null:
		_lit = SectionArt.lit_cells(GameState.base_graph)
		_room_cells = BaseLayout.room_cells()
		if electric:
			_power = PowerArt.prepare(GameState.base_graph, power_report)
	_arrange()


## Mette a posto i piani di disegno per lo zoom e lo spazio di adesso.
func _arrange() -> void:
	if GameState.base_graph == null or _ground == null:
		return
	_origin = _origin_for(zoom)
	custom_minimum_size = grid_pixels()
	for layer: SectionLayer in [_ground, _rooms, _people, _front, _lights, _wires]:
		layer.position = _origin
		layer.scale = Vector2(zoom, zoom)
	# Un piano senza dimensioni non si disegnerebbe più appena la mappa scorre
	for layer: SectionLayer in [_ground, _rooms, _people, _front, _lights, _wires, _notes]:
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


## Dove guardare durante un'incursione: gli intrusi, o il punto dove sbucheranno. Nell'assedio una
## volta da una parte e una dall'altra.
func raid_spot() -> Vector2:
	var gates := RaidManager.gates()
	if gates.is_empty():
		return Vector2.ZERO
	var gate := _gate_looked % gates.size()
	_gate_looked += 1
	var here := RaidManager.alive().filter(func(u): return u.get("gate", 0) == gate)
	var units: Array = here if not here.is_empty() else RaidManager.alive()
	return RaidManager.place_of(units[0]) if not units.is_empty() else Vector2(gates[gate]["entry"]) + Vector2(0.5, 0)


## Porta al centro della vista un punto della base (in caselle).
func center_on(spot: Vector2) -> void:
	var scroll := get_parent() as ScrollContainer
	if scroll == null:
		return
	var target := _origin + (spot + Vector2(0, 0.5)) * _cell - scroll.size / 2.0
	scroll.scroll_horizontal = int(target.x)
	scroll.scroll_vertical = int(target.y)


## Il lancio: porta in vista gli hangar che partono (bays: vedi LaunchArt.play) e il loro portello.
## Ritorna quanti secondi dura.
func play_launch(bays: Dictionary) -> float:
	show_electric(false)
	LaunchArt.play(bays, _anim_time + LAUNCH_PAUSE)
	var area := Rect2()
	for id: int in bays:
		var room: RoomData = GameState.base_graph.nodes.get(id)
		if room == null:
			continue
		var box := Rect2(Vector2(room.position), Vector2(room.get_width(), room.get_height())).expand(
			(LaunchArt.mouth(room) + Vector2(room.shaft["dir"]) * 30.0) / BASE_CELL)
		area = area.merge(box) if area.has_area() else box
	_frame(area)
	return LAUNCH_PAUSE + LaunchArt.seconds(GameState.base_graph)


## Inquadra una zona della base (in caselle), rimpicciolendo la mappa se non ci sta.
func _frame(area: Rect2) -> void:
	var scroll := get_parent() as ScrollContainer
	if scroll == null:
		return
	var level := zoom
	for candidate: float in ZOOM_LEVELS:
		if candidate <= zoom + 0.001 and area.size.x * BASE_CELL.x * candidate <= scroll.size.x and area.size.y * BASE_CELL.y * candidate <= scroll.size.y:
			level = candidate
	if not is_equal_approx(level, zoom):
		await set_zoom(level)
	center_on(area.get_center() - Vector2(0, 0.5))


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


## Passa alla vista dell'impianto elettrico, o torna a quella normale.
func show_electric(on: bool) -> void:
	electric = on
	selected_box = BaseLayout.NO_CELL
	refresh()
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
			if _from != BaseLayout.NO_CELL and drawing in WIRE_TOOLS:
				_follow(_clamped(cell))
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
			var last := _clamped(cell_at(event.position))
			if drawing in WIRE_TOOLS:
				_follow(last)
			_from = BaseLayout.NO_CELL
			_redraw_moving()
			if drawing in WIRE_TOOLS:
				var path := _path
				_path = []
				wire_drawn.emit(drawing, path)
			else:
				line_drawn.emit(drawing, from, last)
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
				_path = [cell]
				_redraw_moving()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT and assigning != null:
			assign_cancelled.emit()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and BaseLayout.in_grid(cell):
			if placing_type != -1:
				cell_clicked.emit(cell)
			elif electric and GameState.base_graph.boxes.has(cell):
				box_clicked.emit(cell)
			elif not _raider_at(event.position).is_empty():
				raider_clicked.emit(_raider_at(event.position))
			else:
				var id: int = BaseLayout.room_cells().get(cell, -1)
				if id == -1 and not GameState.base_graph.passages.has(cell):
					id = LaunchBays.shaft_cells().get(cell, -1)      # un pozzo di lancio (o l'antenna) porta alla sua stanza
				if id != -1:
					room_clicked.emit(id)
				else:
					empty_clicked.emit()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and placing_type == -1:
			empty_clicked.emit()


## L'intruso sotto il puntatore, {} se non ce n'è.
func _raider_at(pos: Vector2) -> Dictionary:
	if electric:
		return {}
	for i in range(_raider_boxes.size() - 1, -1, -1):
		if _raider_boxes[i][0].has_point(pos) and _raider_boxes[i][1]["hp"] > 0.0:
			return _raider_boxes[i][1]
	return {}


## Uno sparo visto dalla simulazione (RaidManager.fired).
func show_shot(who: String, from: Vector2, to: Vector2) -> void:
	raid_art.add_shot(who, from, to, _anim_time)


func show_fall(unit: Dictionary) -> void:
	raid_art.add_fall(unit, _anim_time)


func show_break(cell: Vector2i) -> void:
	raid_art.add_break(cell, _anim_time)


## La linea segue il puntatore: arriva fino alla casella, e se ci era già passata si accorcia.
func _follow(cell: Vector2i) -> void:
	if drawing == BOX:
		_path = [cell]
		return
	for step in Wiring.steps(_path.back(), cell):
		var again := _path.find(step)
		if again != -1:
			_path.resize(again + 1)
		else:
			_path.append(step)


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
	if electric:
		return _electric_tooltip(cell)
	var raider := _raider_at(at_position)
	if not raider.is_empty():
		return "%s — HP %d/%d%s\n%s" % [RaidManager.KINDS[raider["kind"]]["name"], ceili(raider["hp"]), ceili(raider["max_hp"]),
			" · porta via %d%s" % [raider["loot"], RaidManager.resource_icon(GameState.raid["res"])] if raider["loot"] > 0 else "",
			"⛓ Va preso vivo: nessuno gli spara" if raider["id"] == GameState.raid.get("capture", -1)
				else "Guardie e torrette mirano a lui" if raider["id"] == GameState.raid["focus"]
				else "Clicca: guardie e torrette mireranno prima a lui" + (", o lo prenderanno vivo" if Prison.room() != null else "")]
	for i in range(_people_hits.size() - 1, -1, -1):
		if _people_hits[i][0].has_point(at_position):
			return _people_hits[i][1]
	var id: int = BaseLayout.room_cells().get(cell, -1)
	if id != -1:
		return _room_tooltip(GameState.base_graph.nodes[id])
	var graph: BaseGraph = GameState.base_graph
	var well: int = LaunchBays.shaft_cells().get(cell, -1)
	if graph.passages.has(cell):
		return _passage_tooltip(graph.passages[cell], cell) + ("" if well == -1 else "\nCi passa in mezzo %s" % (
			"l'antenna della Sala Trasmissioni" if LaunchBays.is_antenna(graph.nodes[well]) else "un pozzo di lancio"))
	if well != -1:
		return _shaft_tooltip(graph.nodes[well])
	var passage: String = BaseLayout.passage_cells().get(cell, "")
	if passage != "":
		return BaseLayout.PASSAGE_NAMES[passage]
	if graph.rubble.has(cell):
		return "Macerie: tra %d s ci si può costruire una stanza. Un corridoio può passarci subito (+%d⚙️)" % [
			BaseLayout.rubble_seconds([cell] as Array[Vector2i]), BaseLayout.RUBBLE_PASSAGE_COST]
	if BaseLayout.is_excavated(cell):
		return "Zona scavata (piano %d)" % -cell.y
	return "Roccia: scavare costa %d⚙️ (piano %d)" % [BaseLayout.dig_cost([cell] as Array[Vector2i]), -cell.y]


func _shaft_tooltip(room: RoomData) -> String:
	if LaunchBays.is_antenna(room):
		return "Antenna della Sala Trasmissioni · HP %d/%d%s" % [room.shaft["hp"], room.shaft["max_hp"],
			"\nCROLLATA: niente dirette finché un Manutentore non la rimette su" + _part_tip(room) if room.shaft["hp"] <= 0 else "\nLa si può attraversare solo con un corridoio"]
	var pilot := LaunchBays.pilot_of(room.id)
	var text := "Pozzo di lancio %s · HP %d/%d" % ["dell'Hangar" if room.type == RoomData.RoomType.HANGAR else
		"della navicella di supporto" if room.type == RoomData.RoomType.HANGAR_SUPPORTO else
		"di %s" % pilot.name if pilot != null else "di un hangar", room.shaft["hp"], room.shaft["max_hp"]]
	if room.shaft["hp"] <= 0:
		return text + "\nCROLLATO: di qui non si parte finché un Manutentore non lo sgombera" + _part_tip(room)
	if LaunchBays.delay(room) > 0.0:
		text += "\nRovinato: si parte con %d s di ritardo" % int(LaunchBays.delay(room))
	return text + "\nLo si può attraversare solo con un corridoio"


func _passage_tooltip(p: Dictionary, cell: Vector2i) -> String:
	var text: String = BaseLayout.PASSAGE_NAMES[p["kind"]]
	if p["hp"] <= 0:
		return "%s crollato: non ci si passa finché un Manutentore non lo riapre (%d%%). Se hai fretta, toglilo e rifallo" % [text, 100 * p.get("mend", 0) / p["max_hp"]]
	if p["hp"] < p["max_hp"]:
		text += " · danneggiato (HP %d/%d)" % [p["hp"], p["max_hp"]]
	if not _lit.has(cell):
		text += " · senza corrente"
	var d: Dictionary = GameState.base_graph.defenses.get(cell, {})
	if not d.is_empty():
		text = "%s · HP %d/%d" % [Defenses.NAMES[d["kind"]], d["hp"], d["max_hp"]]
		if d["hp"] <= 0:
			text += "\nFuori uso: la ripara un Manutentore che non ha altro da fare"
		elif d["kind"] == Defenses.DOOR:
			text += "\nFerma danni, acqua, parassiti e intrusi. Il personale passa, e dalle feritoie spara al riparo"
		elif not _lit.has(cell):
			text += "\nSenza corrente: spara solo se il corridoio è illuminato"
		else:
			text += "\nSpara agli intrusi su questo piano, fino a 3 caselle, anche oltre le porte blindate"
	return text


## Cosa c'è nella casella, dal punto di vista della corrente.
func _electric_tooltip(cell: Vector2i) -> String:
	var graph: BaseGraph = GameState.base_graph
	if graph.boxes.has(cell):
		var box: Dictionary = graph.boxes[cell]
		var parts: Array[String] = ["Scatola di derivazione",
			"fusibile saltato" if box["blown"] else "accesa" if box["on"] else "spenta"]
		if box["fuse"] and not box["blown"]:
			parts.append("col fusibile")
		if box["priority"] != Wiring.Priority.NORMALE:
			parts.append("priorità %s" % Wiring.PRIORITY_NAMES[box["priority"]])
		return " · ".join(parts) + "\nClicca per aprirla"
	var lines: Array[String] = []
	var id: int = BaseLayout.room_cells().get(cell, -1)
	if id != -1:
		lines.append(_electric_room(graph.nodes[id]))
	for wire in Wiring.arms(graph, cell):
		var w: Dictionary = graph.wires[wire]
		var text := "%s %s: " % [Wiring.NAMES[w["kind"]], "orizzontale" if wire.z == 0 else "verticale"]
		if w["hp"] <= 0:
			text += "bruciata, la ripara un Manutentore"
		elif not _power["live"].has(wire):
			text += "non arriva a nessun Generatore"
		else:
			text += "%s kW su %d%s" % [PowerArt.kw(absf(power_report.get("flows", {}).get(wire, 0.0))), Wiring.KW[w["kind"]],
				" — non basta per tutti" if power_report.get("tight", {}).has(wire) else ""]
			if w["hp"] < w["max_hp"]:
				text += " · danneggiata"
		if text not in lines:
			lines.append(text)
	if lines.is_empty():
		return "Roccia: una canalina qui costa %d⚙️ in più a tratto" % Wiring.ROCK_COST if not BaseLayout.is_excavated(cell) else "Spazio libero"
	return "\n".join(lines)


## «Officina Lv2», o solo il nome se la stanza non si potenzia.
static func _name_and_level(room: RoomData) -> String:
	return "%s Lv%d" % [_room_name(room.type), room.level] if room.max_level > 1 else _room_name(room.type)


func _electric_room(room: RoomData) -> String:
	var title := _name_and_level(room)
	if room.type == RoomData.RoomType.GENERATORE:
		var source: Array = power_report.get("sources", {}).get(room.id, [0.0, 0.0])
		if source[1] <= 0.0:
			return "%s: fermo%s" % [title, "" if StaffRules.is_staffed(room) else ", gli serve un Manutentore"]
		return "%s: dà %s kW su %s" % [title, PowerArt.kw(source[0]), PowerArt.kw(source[1])]
	if room.get_load_kw() <= 0.0:
		return title
	var why := ""
	if not room.is_active:
		why = "spenta"
	elif room.on_battery:
		why = "staccata dai Generatori, la tiene accesa un Accumulatore"
	elif room.powered:
		why = "accesa"
	else:
		why = { "staccata": "non è collegata", "linea": "la linea non regge", "kw": "mancano kW",
			"fusibile": "fusibile del ramo saltato", "interruttore": "ramo spento dalla scatola" }.get(power_report.get("why", {}).get(room.id, ""), "al buio")
	return "%s: chiede %s kW · %s" % [title, PowerArt.kw(room.get_load_kw()), why]


## Con un ricambio in Magazzino non c'è da aspettare.
static func _part_tip(room: RoomData) -> String:
	return "\n📦 Clicca: con un ricambio torna a posto subito" if SpareParts.fix_error(room) == "" else ""


func _room_tooltip(room: RoomData) -> String:
	var parts: Array[String] = [_name_and_level(room)]
	for key: String in signs.get(room.id, []):
		parts.append(SIGN_NAMES.get(key, key))
	parts.append("HP %d/%d" % [room.hp, room.max_hp])
	var text := " · ".join(parts)
	if room.hp < room.max_hp:
		text += "\nRovinata%s.\nLa ripara un Manutentore libero, piano; uno assegnato qui fa prima" % (
			" da: %s" % room.damage_text() if not room.damage_by.is_empty() else "") + _part_tip(room)
	if room.type == FinalProject.SITE_TYPE:
		text += "\n☄ " + ProjectText.summary()
	if room.type == RoomData.RoomType.CELLA and Prison.is_held():
		text += "\n⛓ Dentro: %s" % ", ".join(Prison.held().map(func(p): return Prison.name_of(p)))
	return text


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
	LaunchArt.draw_shafts(layer, graph, _anim_time)
	SectionArt.draw_network(layer, graph, _lit)
	LaunchArt.draw_crossings(layer, graph)
	raid_art.draw_drill(layer, _anim_time)
	SectionArt.draw_lifts(layer, graph, _anim_time, WalkManager.riders())
	for id in graph.nodes:
		SectionArt.draw_room(layer, graph.nodes[id], _anim_time)
		LaunchArt.draw_parked(layer, graph.nodes[id], _anim_time)
	raid_art.draw_prisoners(layer, _anim_time)
	SectionArt.draw_shafts(layer, graph, _anim_time)
	SectionArt.draw_doors(layer, graph, _anim_time)
	SectionArt.draw_network_doors(layer, graph)
	raid_art.draw_defenses(layer, graph, _lit, _anim_time)
	SectionArt.draw_tubes(layer, graph, _anim_time)


func _paint_people(layer: SectionLayer) -> void:
	_people_hits.clear()
	_places.clear()
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return
	if walks != null:
		walks.sync()
	var by_room := {}
	for s in GameState.staff:
		if graph.nodes.has(s.assigned_room_id) and not WalkManager.is_guard(s.id) and not LaunchArt.is_aboard(s.id):
			by_room.get_or_add(s.assigned_room_id, []).append(s)
	for id in by_room:
		var room: RoomData = graph.nodes[id]
		var corner := Vector2(room.position) * BASE_CELL
		var tint := Color.WHITE if SectionArt.is_working(room) else SectionArt.DARK.lightened(0.5)
		var there := walks.places(room, by_room[id], _anim_time) if walks != null else SectionPeople.places(room, by_room[id], _anim_time)
		_places[id] = there
		for p: Dictionary in there["people"]:
			var pos: Vector2 = corner + p["pos"]
			# Chi è ancora per strada si disegna dopo, dov'è adesso
			if GameState.walks.has(p["staff"].id) or (walks != null and walks.saw(p["staff"], pos, p["pose"] in StaffVisuals.LYING)):
				p["icon"] = ""
				continue
			StaffVisuals.draw_person(layer, p["staff"], p["pose"], p["frame"], pos, p["face"], tint)
			var box := Rect2(pos + Vector2(-11, -13), Vector2(33, 14)) if p["pose"] in StaffVisuals.LYING \
				else Rect2(pos + Vector2(-8, -32), Vector2(16, 33))
			_people_hits.append([Rect2(_origin + box.position * zoom, box.size * zoom),
				"%s (%s) — %s" % [p["staff"].name, StaffRules.ROLE_NAMES[p["staff"].role], StaffVisuals.describe(p["staff"], room)]])
	_paint_walkers(layer)
	for found: Array in raid_art.draw_guards(layer, _anim_time):
		if walks != null:
			walks.saw(found[1], found[0].position + Vector2(8, 32))
		_people_hits.append([_on_screen(found[0]), "%s (%s) — %s · Salute %d" % [found[1].name, StaffRules.ROLE_NAMES[found[1].role],
			_guard_task(found[1].id), found[1].salute]])
	for found: Array in raid_art.draw_soldiers(layer, _anim_time):
		_people_hits.append([_on_screen(found[0]), "Soldato delle nazioni — presidia il Cantiere · Salute %d" % found[1]])
	_raider_boxes = raid_art.draw_units(layer, _anim_time).map(func(found): return [_on_screen(found[0]), found[1]])


## Chi sta andando a piedi in un'altra stanza. In ascensore non si vede: si muove la cabina.
func _paint_walkers(layer: SectionLayer) -> void:
	for s: StaffData in GameState.staff:
		if not GameState.walks.has(s.id) or LaunchArt.is_aboard(s.id):
			continue
		var walk: Dictionary = GameState.walks[s.id]
		var by := WalkManager.moving_by(walk)
		var standing: bool = walk["wait"] > 0.0
		if by == WalkManager.LIFT and not standing:
			continue
		var pose := "attesa" if standing else "folle" if s.mad else "cammina"
		var frame := int(_anim_time * (5.0 if standing else clampf(walk["speed"] / 9.0, 7.0, 12.0)) + s.id * 1.7)
		var pos: Vector2 = walk["at"].round()
		StaffVisuals.draw_person(layer, s, pose, frame, pos, walk["face"], _light_at(WalkManager.cell_of(pos)))
		var room: RoomData = GameState.base_graph.nodes.get(s.assigned_room_id)
		_people_hits.append([_on_screen(Rect2(pos + Vector2(-8, -32), Vector2(16, 33))), "%s (%s) — va in %s" % [
			s.name, StaffRules.ROLE_NAMES[s.role], StaffRules.room_name(room.type) if room != null else "un'altra stanza"]])


## La tinta di chi si trova in una casella: più scura dove manca la luce.
func _light_at(cell: Vector2i) -> Color:
	var room: RoomData = GameState.base_graph.nodes.get(_room_cells.get(cell, -1))
	var bright: bool = SectionArt.is_working(room) if room != null else _lit.has(cell)
	return Color.WHITE if bright else SectionArt.DARK.lightened(0.5)


static func _guard_task(id: int) -> String:
	if GameState.patrols.has(id):
		return "è di ronda" if GameState.patrols[id]["state"] == "ronda" else "torna in Guardiola"
	if GameState.raid["guards"][id].has("captive"):
		return "porta il prigioniero nella Cella"
	if GameState.raid["guards"][id]["doing"] == "afferra":
		return "lo tiene fermo"
	return { "torna": "si ritira", "apposta": "si apposta" }.get(GameState.raid["guards"][id]["state"], "accorre")


## Da pixel d'arte a punti di questo riquadro.
func _on_screen(box: Rect2) -> Rect2:
	return Rect2(_origin + box.position * zoom, box.size * zoom)


func _paint_front(layer: SectionLayer) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return
	for id in graph.nodes:
		SectionArt.draw_front(layer, graph.nodes[id])
		SectionArt.draw_flood(layer, graph.nodes[id], _anim_time)
	raid_art.draw_falls(layer, _anim_time)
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
	LaunchArt.draw_lights(layer, graph, _anim_time)
	raid_art.draw_shots(layer, _anim_time)


func _paint_wires(layer: SectionLayer) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not electric:
		return
	PowerArt.draw_rooms(layer, graph, Rect2(-_origin / zoom, size.max(custom_minimum_size) / zoom), box_rooms)
	PowerArt.draw_wires(layer, graph, power_report, _power["live"], _anim_time)
	PowerArt.draw_boxes(layer, graph, selected_box, _anim_time)
	_paint_wire_ghost(layer, graph)


## La linea che si sta disegnando: verde quella nuova, gialla dove c'è già, con le scatole che
## servono. Togliendo, in arancione quello che se ne va.
func _paint_wire_ghost(layer: SectionLayer, graph: BaseGraph) -> void:
	if drawing not in WIRE_TOOLS or not (BaseLayout.in_grid(_hover) or _from != BaseLayout.NO_CELL):
		return
	var path := _shown_path()
	var color := Color(0.3, 0.95, 0.45)
	if drawing == BOX:
		var ok := Wiring.box_error(path[0]) == ""
		_ghost_box(layer, path[0], color if ok else Color(0.95, 0.25, 0.25))
		return
	if drawing == REMOVE_WIRE:
		var gone := Wiring.plan_removal(path)
		for wire: Vector3i in gone["wires"]:
			_ghost_wire(layer, wire, 4.0, Color(1.0, 0.55, 0.2))
		for cell: Vector2i in gone["boxes"]:
			_ghost_box(layer, cell, Color(1.0, 0.55, 0.2))
		if gone["wires"].is_empty() and gone["boxes"].is_empty():
			layer.draw_rect(Rect2(PowerArt.center(path[-1]) - Vector2(5, 5), Vector2(10, 10)), Color(0.95, 0.25, 0.25), false, 2.0)
		return
	var plan := Wiring.plan_wire(drawing, path)
	for i in range(1, path.size()):
		var wire := Wiring.between(path[i - 1], path[i])
		_ghost_wire(layer, wire, 4.0 if drawing == Wiring.DORSALE else 2.0, color if wire in plan["wires"] else UiPalette.YELLOW)
	for cell: Vector2i in plan["boxes"]:
		_ghost_box(layer, cell, color)
	if path.size() == 1:
		layer.draw_rect(Rect2(PowerArt.center(path[0]) - Vector2(5, 5), Vector2(10, 10)), color, false, 2.0)
	if not graph.wires.is_empty() and path.size() == 1 and graph.boxes.has(path[0]):
		_ghost_box(layer, path[0], UiPalette.YELLOW)


## Le caselle della linea, o solo quella sotto il puntatore prima di premere.
func _shown_path() -> Array[Vector2i]:
	return _path if _from != BaseLayout.NO_CELL and not _path.is_empty() else ([_clamped(_hover)] as Array[Vector2i])


func _ghost_wire(layer: SectionLayer, wire: Vector3i, half: float, color: Color) -> void:
	var ends := Wiring.ends(wire)
	var box := Rect2(PowerArt.center(ends[0]), Vector2.ZERO).expand(PowerArt.center(ends[1]))
	layer.draw_rect(box.grow(half + 1.0), SectionArt.EDGE)
	layer.draw_rect(box.grow(half), color)


func _ghost_box(layer: SectionLayer, cell: Vector2i, color: Color) -> void:
	var box := Rect2(PowerArt.center(cell) - Vector2(11, 12), Vector2(22, 24))
	layer.draw_rect(box, Color(SectionArt.EDGE, 0.8))
	layer.draw_rect(box.grow(-1.0), color, false, 2.0)
	layer.draw_rect(Rect2(PowerArt.center(cell) - Vector2(1, 5), Vector2(2, 10)), color)
	layer.draw_rect(Rect2(PowerArt.center(cell) - Vector2(5, 1), Vector2(10, 2)), color)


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
	if electric:
		_note_power(layer, font, graph)
	else:
		_note_raid(layer, font, graph)
	_draw_hits(layer, graph)
	_draw_assign_targets(layer, graph)
	_draw_ghost(layer, font)
	_draw_line_ghost(layer, font)


## L'incursione: dove sbucano e tra quanto, dove vanno, a che punto è il sabotaggio.
func _note_raid(layer: SectionLayer, font: Font, graph: BaseGraph) -> void:
	var raid: Dictionary = GameState.raid
	if raid.is_empty() or raid["phase"] == "rientro":
		return
	if raid["phase"] == "scavo":
		for route: Array[Vector2i] in raid_routes:
			raid_art.draw_route(layer, route, _origin, zoom, _anim_time)
	if raid["goal"] == "fuga":       # un prigioniero che scappa: conta solo da dove esce
		_tag(layer, font, cell_rect(raid["entry"]), "👾 vuole uscire da qui", RaidArt.DANGER)
		return
	var target: RoomData = graph.nodes.get(raid["target"])
	if target != null and (raid["known"] or raid["job"] > 0.0) and not raid["done"]:
		var rect := room_rect(target)
		raid_art.draw_target(layer, rect, _anim_time)
		if raid["job"] > 0.0:
			var bar := Rect2(rect.position.x + rect.size.x * 0.12, rect.position.y + BEAM * zoom + 5.0, rect.size.x * 0.76, 9.0)
			layer.draw_rect(bar.grow(2), UiPalette.INK)
			layer.draw_rect(Rect2(bar.position, Vector2(bar.size.x * raid["job"], bar.size.y)), RaidArt.DANGER)
	if raid["phase"] == "scavo":
		for gate: Dictionary in RaidManager.gates():
			var rect := cell_rect(gate["entry"])
			rect.position.y -= _cell.y * 0.62
			_tag(layer, font, rect, "👾 %d s" % ceili(raid["left"]), RaidArt.DANGER)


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


## Vista dell'impianto: i kW di ogni stanza in basso, quelli di ogni linea accanto alla linea, e
## il cartellino di quello che si sta disegnando.
func _note_power(layer: SectionLayer, font: Font, graph: BaseGraph) -> void:
	for id: int in graph.nodes:
		var room: RoomData = graph.nodes[id]
		var text := ""
		var color := PowerArt.FLOWING if room.powered else PowerArt.FULL
		if room.type == RoomData.RoomType.GENERATORE:
			var source: Array = power_report.get("sources", {}).get(id, [0.0, 0.0])
			text = "%s/%s kW" % [PowerArt.kw(source[0]), PowerArt.kw(source[1])]
			color = PowerArt.NEARLY
		elif room.get_load_kw() > 0.0:
			text = "%s kW" % PowerArt.kw(room.get_load_kw())
			if not room.is_active:
				color = PowerArt.DEAD
		if text != "":
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_FONT_SIZE).x
			var rect := room_rect(room)
			_text(layer, font, Vector2(rect.get_center().x - width / 2.0, rect.end.y - 5.0 * zoom), text, color, NOTE_FONT_SIZE)
	for label: Dictionary in _power["labels"]:
		var at: Vector2 = _origin + label["at"] * zoom
		var width := font.get_string_size(label["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_FONT_SIZE).x
		at += Vector2(8 * zoom, 4) if label["vertical"] else Vector2(-width / 2.0, -7 * zoom)
		_text(layer, font, at, label["text"], label["color"], NOTE_FONT_SIZE)
	if drawing not in WIRE_TOOLS or not (BaseLayout.in_grid(_hover) or _from != BaseLayout.NO_CELL):
		return
	var path := _shown_path()
	var good := Color(0.3, 0.9, 0.4)
	var text := ""
	if drawing == BOX:
		var error := Wiring.box_error(path[0])
		text = error if error != "" else "Scatola: %d⚙️" % Wiring.BOX_COST
		good = good if error == "" else Color(0.95, 0.25, 0.25)
	elif drawing == REMOVE_WIRE:
		var gone := Wiring.plan_removal(path)
		good = Color(1.0, 0.55, 0.2)
		text = "Togli: +%d⚙️" % gone["refund"] if not (gone["wires"].is_empty() and gone["boxes"].is_empty()) else ""
	elif path.size() > 1:
		var plan := Wiring.plan_wire(drawing, path)
		text = plan["error"] if plan["error"] != "" else "%s: %d⚙️" % [Wiring.NAMES[drawing], plan["cost"]]
		if plan["error"] != "":
			good = Color(0.95, 0.25, 0.25)
		elif not plan["boxes"].is_empty():
			text += " (con %s)" % ("la scatola" if plan["boxes"].size() == 1 else "%d scatole" % plan["boxes"].size())
	if text != "":
		var rect := cell_rect(path[-1])
		rect.position.y -= _cell.y * 0.55
		_tag(layer, font, rect, text, good)


## I colpi appena presi: un lampo e le schegge, poi gli HP persi e la causa, col bordo che pulsa.
func _draw_hits(layer: SectionLayer, graph: BaseGraph) -> void:
	var font := get_theme_default_font()
	var row := {}
	for hit in _hits:
		if not graph.nodes.has(hit["room"]):
			continue
		var age: float = _anim_time - hit["start"]
		var rect := room_rect(graph.nodes[hit["room"]])
		if String(hit["cause"]).ends_with(DamageManager.ECHO):
			_draw_echo(layer, font, rect, hit["amount"], age)
			continue
		var fade := clampf((HIT_SECONDS - age) / 0.8, 0.0, 1.0)
		if age < HIT_FLASH:
			layer.draw_rect(rect, Color(1.0, 0.92, 0.75, 0.75 * (1.0 - age / HIT_FLASH)))
		layer.draw_rect(rect.grow(-1), Color(HIT_COLOR, fade * (0.55 + 0.45 * sin(age * 9.0))), false, 3.0)
		if age < 1.1:
			# Schegge che saltano dal pavimento e ricadono, sempre le stesse per lo stesso colpo
			for i in 14:
				var speed := Vector2(-70.0 + (i * 53) % 140, -95.0 - (i * 37) % 70)
				var at := rect.get_center() + Vector2(0, rect.size.y * 0.2) + speed * age * zoom + Vector2(0, 170.0 * age * age * zoom)
				var side := (2.0 + i % 3) * zoom
				layer.draw_rect(Rect2(at.round(), Vector2(side, side)), [Color("#ffe08a"), Color("#ff8a2e"), Color("#8a8f9c")][i % 3])
		# Due colpi insieme sulla stessa stanza vanno uno sopra l'altro
		var line: int = row.get(hit["room"], 0)
		row[hit["room"]] = line + 1
		var amount := "−%d HP" % hit["amount"]
		var cause: String = hit["cause"]
		var width := maxf(font.get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, HIT_FONT_SIZE).x,
			font.get_string_size(cause, HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_FONT_SIZE).x) + 14.0
		var height := HIT_FONT_SIZE + NOTE_FONT_SIZE + 12.0
		var box := Rect2(rect.get_center() - Vector2(width / 2.0, height / 2.0) - Vector2(0, line * (height + 2.0) + minf(age, 0.4) * 20.0), Vector2(width, height))
		box.position.x = clampf(box.position.x, 2.0, maxf(size.x - width - 2.0, 2.0))
		layer.draw_rect(box, Color(UiPalette.INK, 0.88 * fade))
		layer.draw_rect(box, Color(HIT_COLOR, fade), false, 2.0)
		var top := box.position.y + 4.0
		layer.draw_string(font, Vector2(box.position.x, top + font.get_ascent(HIT_FONT_SIZE)), amount, HORIZONTAL_ALIGNMENT_CENTER, width, HIT_FONT_SIZE, Color(HIT_COLOR, fade))
		layer.draw_string(font, Vector2(box.position.x, box.end.y - 5.0), cause, HORIZONTAL_ALIGNMENT_CENTER, width, NOTE_FONT_SIZE, Color(1, 1, 1, fade))


## Il colpo arrivato di riflesso: solo quanti HP, in piccolo, perché si noti quello vero.
func _draw_echo(layer: SectionLayer, font: Font, rect: Rect2, amount: int, age: float) -> void:
	var fade := clampf((HIT_SECONDS * 0.6 - age) / 0.8, 0.0, 1.0)
	var text := "−%d" % amount
	var box := Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_FONT_SIZE).x + 10.0, NOTE_FONT_SIZE + 6.0)
	var back := Rect2(rect.get_center() - box / 2.0 - Vector2(0, minf(age, 0.4) * 20.0), box)
	layer.draw_rect(back, Color(UiPalette.INK, 0.8 * fade))
	layer.draw_string(font, back.position + Vector2(5.0, 2.0 + font.get_ascent(NOTE_FONT_SIZE)), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_FONT_SIZE, Color(HIT_COLOR, fade))


## Il nome sulla trave col livello a destra: se lo spazio non basta il livello diventa un
## numero, poi il nome si abbrevia, poi il livello sparisce (resta nel suggerimento). Il Cantiere non
## ha livelli: a destra c'è a che punto è la macchina.
func _draw_name(layer: SectionLayer, font: Font, room: RoomData, rect: Rect2) -> void:
	var full := _room_name(room.type).to_upper()
	var short := String(SHORT_NAMES.get(room.type, full)).to_upper()
	var side := 9.0 * zoom
	var space := rect.size.x - side - 7.0 * zoom
	var baseline := rect.position.y + BEAM * zoom / 2.0 + _font_size * 0.36
	var tries := [[full, "Lv%d" % room.level], [full, str(room.level)], [short, str(room.level)], [short, ""]]
	if room.type == FinalProject.SITE_TYPE:
		tries = [[full, "%d%%" % FinalProject.percent()], [short, ""]]
	for text: Array in tries:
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
		var glow := 1.0 + (0.45 * maxf(0.0, sin(_anim_time * 6.0)) if key in URGENT_SIGNS and (key != "danno" or _is_failing(id)) else 0.0)
		layer.draw_texture_rect_region(tex, Rect2(pos, shown), Rect2(Vector2(k * sign_size.x, 0), sign_size), Color(glow, glow, glow))


func _is_failing(id: int) -> bool:
	var room: RoomData = GameState.base_graph.nodes.get(id)
	return room != null and room.hp < room.max_hp * 0.33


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
	# Un hangar si porta dietro il suo pozzo di lancio, la Sala trasmissioni l'antenna: si vede dove passerebbero
	if LaunchBays.has_shaft(placing_type) and (ok or BaseLayout.space_error(placing_type, _hover) == ""):
		var shaft := LaunchBays.plan_shaft(placing_type, _hover, true)
		for c: Vector2i in shaft["cells"]:
			_mark(layer, c, color)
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
	if drawing == "" or drawing in WIRE_TOOLS or not (BaseLayout.in_grid(_hover) or _from != BaseLayout.NO_CELL):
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
		var guarded := cells.filter(func(c): return GameState.base_graph.defenses.has(c))
		if not guarded.is_empty():
			cells = guarded       # prima le difese, poi il corridoio
			text = "Togli %s: +%d⚙️" % ["la difesa" if guarded.size() == 1 else "le difese", guarded.reduce(func(sum, c): return sum + Defenses.refund(c), 0)]
		for c in cells:
			_mark(layer, c, tint)
		if cells.is_empty():
			tint = bad
			_mark(layer, to, bad)
	elif drawing in Defenses.NAMES:
		var error := Defenses.error(drawing, to)
		tint = good if error == "" else bad
		text = "%s: %s" % [Defenses.NAMES[drawing], Defenses.cost_text(drawing)] if error == "" else error
		_mark(layer, to, tint)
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
