# section_view.gd - Vista in sezione della base (GDD §2)
# Disegna la griglia dei piani (roccia e zone scavate), le stanze, le porte tra stanze
# affiancate, i corridoi, le scale e gli ascensori. Un clic su una stanza la seleziona;
# in modalità costruzione mostra la sagoma della nuova stanza (verde se si può costruire,
# rossa se no) con il costo, e un clic sulla casella la costruisce.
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
## Clic destro mentre si sceglie la stanza per una persona
signal assign_cancelled

## Dimensione di una casella con lo zoom al 100%
const BASE_CELL := Vector2(56, 52)
## Lo zoom va a scatti: solo così i pixel dei disegni (PixelArt) restano tutti uguali e netti
const ZOOM_LEVELS: Array[float] = [0.5, 0.75, 1.0, 1.25, 1.5]
const MIN_ZOOM := 0.5
const MAX_ZOOM := 1.5
## Ridisegni al secondo per le animazioni di stanze e personale
const ANIM_RATE := 6.0
## Sotto questo zoom le stanze mostrano solo la prima riga (nome e livello)
const DETAIL_ZOOM := 0.75
## Spazio a sinistra per i numeri dei piani
const MARGIN := Vector2(28, 4)
const FONT_SIZE := 13
const MIN_FONT_SIZE := 10

const ROOM_COLORS := {
	RoomData.RoomType.GENERATORE: Color(0.78, 0.58, 0.14),
	RoomData.RoomType.LABORATORIO: Color(0.22, 0.48, 0.78),
	RoomData.RoomType.HANGAR: Color(0.42, 0.45, 0.52),
	RoomData.RoomType.ALLOGGI: Color(0.5, 0.36, 0.66),
	RoomData.RoomType.OFFICINA: Color(0.68, 0.36, 0.18),
	RoomData.RoomType.BAR: Color(0.74, 0.27, 0.42),
	RoomData.RoomType.INFERMERIA: Color(0.24, 0.62, 0.56),
	RoomData.RoomType.ACCUMULATORE: Color(0.78, 0.72, 0.22),
	RoomData.RoomType.DEPOSITO_SCORIE: Color(0.42, 0.6, 0.16),
	RoomData.RoomType.SERRA: Color(0.25, 0.55, 0.22),
	RoomData.RoomType.STABILIZZATORE: Color(0.46, 0.28, 0.78),
	RoomData.RoomType.BIBLIOTECA: Color(0.5, 0.36, 0.22),
	RoomData.RoomType.SALA_GIOCHI: Color(0.82, 0.46, 0.2),
	RoomData.RoomType.GIARDINO_ZEN: Color(0.36, 0.64, 0.42),
	RoomData.RoomType.RADAR: Color(0.18, 0.6, 0.72),
	RoomData.RoomType.FONDERIA: Color(0.8, 0.3, 0.12)
}
## Colore della roccia non scavata, per Bioma
const ROCK_COLORS := {
	GameData.BaseType.MONTAGNA: Color(0.27, 0.25, 0.23),
	GameData.BaseType.SOTTOMARINO: Color(0.1, 0.17, 0.26),
	GameData.BaseType.GEOFRONT: Color(0.25, 0.18, 0.12),
	GameData.BaseType.STAZIONE_SPAZIALE: Color(0.04, 0.04, 0.08),
	GameData.BaseType.FORTEZZA_ITINERANTE: Color(0.2, 0.21, 0.23)
}
const DUG_COLOR := Color(0.08, 0.13, 0.18)
const PASSAGE_COLOR := UiPalette.CREAM
const DAMAGED_COLOR := Color(0.95, 0.55, 0.15)
const BROKEN_COLOR := Color(0.95, 0.2, 0.2)
const CABLE_COLOR := UiPalette.YELLOW
const TUBE_COLOR := Color(0.35, 0.85, 0.95)
## Bordo delle stanze dove può andare la persona da assegnare
const ASSIGN_COLOR := Color(0.45, 0.95, 0.45)

## Stanza selezionata (bordo bianco)
var selected_id := -1
## Tipo di stanza da costruire (RoomData.RoomType), -1 fuori dalla modalità costruzione
var placing_type := -1
## Persona di cui si sceglie la stanza (null fuori da questa modalità)
var assigning: StaffData = null
## Per ogni stanza (id → motivo) perché la persona non può andarci; "" se può
var assign_errors := {}
var _hover_room := -1
## Testo da scrivere in ogni stanza (id → righe), preparato dalla vista della base
var labels := {}
var _hover := BaseLayout.NO_CELL
var zoom := 1.0
var _cell := BASE_CELL
var _font_size := FONT_SIZE
var _anim_time := 0.0
var _anim_tick := -1
## Persone disegnate: [riquadro, frase del suggerimento], per _get_tooltip
var _people_hits: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # pixel art senza sfumature
	# Serve un testo non vuoto perché il motore chieda _get_tooltip
	tooltip_text = " "
	refresh()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not PixelArt.available():
		return
	_anim_time += delta
	var tick := int(_anim_time * ANIM_RATE)
	if tick != _anim_tick:
		_anim_tick = tick
		queue_redraw()


## Ridisegna con le etichette e la selezione date.
func refresh(room_labels: Dictionary = labels, selected: int = selected_id) -> void:
	labels = room_labels
	selected_id = selected
	if GameState.base_graph != null:
		custom_minimum_size = grid_pixels()
	queue_redraw()


## Dimensione in pixel della sezione intera allo zoom corrente.
func grid_pixels() -> Vector2:
	return MARGIN + Vector2(BaseLayout.grid_size()) * _cell + Vector2(4, 4)


## Cambia lo zoom. anchor: punto della sezione (coordinate locali) che deve restare
## fermo sotto il puntatore; senza anchor resta fermo il centro della vista.
func set_zoom(value: float, anchor: Vector2 = Vector2(-1, -1)) -> void:
	var old := zoom
	zoom = snap_zoom(value)
	_cell = BASE_CELL * zoom
	# Il testo cresce con lo zoom fino a 1,3 (la mappa ingrandita resta leggibile e proporzionata)
	_font_size = maxi(MIN_FONT_SIZE, roundi(FONT_SIZE * minf(zoom, 1.3)))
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
		var target := MARGIN + (anchor - MARGIN) * zoom / old - view_pos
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
	var full := (grid_pixels() - MARGIN - Vector2(4, 4)) / zoom
	var room := view_size - MARGIN - Vector2(8, 8)
	var fitted := minf(room.x / full.x, room.y / full.y)
	var best: float = ZOOM_LEVELS[0]
	for level in ZOOM_LEVELS:
		if level <= fitted + 0.001:
			best = level
	return best


func fit_to(view_size: Vector2) -> void:
	set_zoom(fitted_zoom(view_size))


func start_placing(type: RoomData.RoomType) -> void:
	placing_type = type
	queue_redraw()


func stop_placing() -> void:
	placing_type = -1
	queue_redraw()


## Scelta della stanza per una persona: errors dice per ogni stanza perché non può andarci.
func start_assigning(staff: StaffData, errors: Dictionary) -> void:
	assigning = staff
	assign_errors = errors
	queue_redraw()


func stop_assigning() -> void:
	assigning = null
	assign_errors = {}
	_hover_room = -1
	queue_redraw()


func cell_at(pos: Vector2) -> Vector2i:
	var c := ((pos - MARGIN) / _cell).floor()
	return Vector2i(int(c.x), int(c.y))


func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(MARGIN + Vector2(cell) * _cell, _cell)


func room_rect(room: RoomData) -> Rect2:
	return Rect2(MARGIN + Vector2(room.position) * _cell, Vector2(room.get_width(), room.get_height()) * _cell)


# --- Input ---

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var cell := cell_at(event.position)
		if cell != _hover:
			_hover = cell
			if placing_type != -1:
				queue_redraw()
			if assigning != null:
				var room_id: int = BaseLayout.room_cells().get(cell, -1)
				if room_id != _hover_room:
					_hover_room = room_id
					queue_redraw()
	elif event is InputEventMouseButton and event.pressed and not event.shift_pressed \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_in(event.position)
		else:
			zoom_out(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.pressed:
		var cell := cell_at(event.position)
		if event.button_index == MOUSE_BUTTON_RIGHT and placing_type != -1:
			stop_placing()
			placing_cancelled.emit()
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


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != BaseLayout.NO_CELL:
		_hover = BaseLayout.NO_CELL
		_hover_room = -1
		queue_redraw()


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
		var room: RoomData = GameState.base_graph.nodes[id]
		var text: String = labels.get(id, "").replace("\n", " · ")
		if not text.contains("HP"):
			text += " · HP %d/%d" % [room.hp, room.max_hp]
		return "%s — %s" % [_room_name(room.type), text]
	var passage: String = BaseLayout.passage_cells().get(cell, "")
	if passage != "":
		return BaseLayout.PASSAGE_NAMES[passage]
	if BaseLayout.is_excavated(cell):
		return "Zona scavata (piano %d)" % -cell.y
	return "Roccia: scavare costa %d⚙️ (piano %d)" % [BaseLayout.dig_cost([cell] as Array[Vector2i]), -cell.y]


# --- Disegno ---

func _draw() -> void:
	_people_hits.clear()
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return
	var font := get_theme_default_font()
	var grid := BaseLayout.grid_size()
	var rock: Color = ROCK_COLORS.get(GameState.base_type, ROCK_COLORS[GameData.BaseType.GEOFRONT])
	# Le fughe tra le caselle restano scure anche se lo sfondo della schermata è chiaro
	draw_rect(cell_rect(Vector2i.ZERO).merge(cell_rect(grid - Vector2i.ONE)), UiPalette.INK)

	for y in grid.y:
		_text(font, Vector2(2, MARGIN.y + (y + 0.5) * _cell.y + 4), str(-y), Color(0.75, 0.75, 0.75))
		for x in grid.x:
			var cell := Vector2i(x, y)
			draw_rect(cell_rect(cell).grow(-0.5), DUG_COLOR if BaseLayout.is_excavated(cell) else rock)

	_draw_corridors(graph)
	for id in graph.nodes:
		_draw_room(font, graph.nodes[id], id)
	_draw_doors(graph)
	_draw_shafts(graph)
	_draw_tubes(graph)
	_draw_assign_targets(graph)
	_draw_ghost(font)


func _draw_room(font: Font, room: RoomData, id: int) -> void:
	var full := room_rect(room)
	var rect := full.grow(-2)
	var color: Color = ROOM_COLORS[room.type]
	var art := _draw_room_art(room, full)
	if not art:
		if not room.is_active or not room.powered:
			color = color.darkened(0.55)
		draw_rect(rect, color)
	else:
		_draw_people(font, room, full)
	if room.hp < room.max_hp:
		# Barra degli HP lungo il bordo inferiore
		var hp_ratio := clampf(float(room.hp) / room.max_hp, 0.0, 1.0)
		var bar := maxf(2.0, 4 * zoom)
		draw_rect(Rect2(rect.position.x, rect.end.y - bar, rect.size.x, bar), BROKEN_COLOR.darkened(0.3))
		draw_rect(Rect2(rect.position.x, rect.end.y - bar, rect.size.x * hp_ratio, bar), Color(0.3, 0.85, 0.3))
	if id == selected_id:
		draw_rect(rect, UiPalette.YELLOW, false, 3.0)
	elif art:
		draw_rect(full.grow(-1), UiPalette.INK, false, 2.0)
	else:
		draw_rect(rect, color.darkened(0.4), false, 1.0)
	var lines: PackedStringArray = labels.get(id, _room_name(room.type)).split("\n")
	var shown := lines.size() if zoom >= DETAIL_ZOOM else 1
	for i in shown:
		_text(font, rect.position + Vector2(3, _font_size + 3 + i * (_font_size + 2)), lines[i], Color.WHITE, rect.size.x - 6)


## Porte tra stanze affiancate: chiare se integre, arancioni se danneggiate,
## una croce rossa se distrutte; la linea gialla in alto è il cavo.
func _draw_doors(graph: BaseGraph) -> void:
	var ids: Array = graph.nodes.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: RoomData = graph.nodes[ids[i]]
			var b: RoomData = graph.nodes[ids[j]]
			if not BaseLayout.are_adjacent(a, b):
				continue
			var left := a if a.position.x < b.position.x else b
			var floor_y := mini(a.position.y + a.get_height(), b.position.y + b.get_height()) - 1
			var x := MARGIN.x + (left.position.x + left.get_width()) * _cell.x
			var bottom := MARGIN.y + (floor_y + 1) * _cell.y - 3 * zoom
			var door := _link(a.id, b.id, "corridoio")
			if door.is_empty():
				var c := Vector2(x, bottom - 14 * zoom)
				var d := 5 * zoom
				draw_line(c + Vector2(-d, -d), c + Vector2(d, d), BROKEN_COLOR, 2.0)
				draw_line(c + Vector2(-d, d), c + Vector2(d, -d), BROKEN_COLOR, 2.0)
			else:
				var door_color := PASSAGE_COLOR if door["hp"] >= door["max_hp"] else DAMAGED_COLOR
				draw_rect(Rect2(x - 3 * zoom, bottom - 26 * zoom, 6 * zoom, 26 * zoom), door_color)
			if not _link(a.id, b.id, "cavo_energia").is_empty():
				draw_line(Vector2(x - 6 * zoom, bottom - 32 * zoom), Vector2(x + 6 * zoom, bottom - 32 * zoom), CABLE_COLOR, 2.0)


func _draw_corridors(graph: BaseGraph) -> void:
	for edge in graph.edges:
		if edge["type"] != "corridoio" or edge.get("kind", BaseGraph.PORTA) != BaseGraph.CORRIDOIO:
			continue
		var color := PASSAGE_COLOR if edge["hp"] >= edge["max_hp"] else DAMAGED_COLOR
		var cabled := not _link(edge["from"], edge["to"], "cavo_energia").is_empty()
		for c in edge["cells"]:
			var r := cell_rect(c)
			var floor_y := r.end.y - 20 * zoom
			draw_rect(Rect2(r.position.x, floor_y, r.size.x, 16 * zoom), color.darkened(0.35))
			draw_line(Vector2(r.position.x, floor_y), Vector2(r.end.x, floor_y), color, 2.0)
			if cabled:
				draw_line(Vector2(r.position.x, floor_y - 4 * zoom), Vector2(r.end.x, floor_y - 4 * zoom), CABLE_COLOR, 1.5)


## Scale (gradini a zig-zag) e ascensori (binari con la cabina), disegnati sopra le
## stanze che collegano, dal pavimento della stanza di sopra al soffitto di quella di sotto.
func _draw_shafts(graph: BaseGraph) -> void:
	for edge in graph.edges:
		var kind: String = edge.get("kind", BaseGraph.PORTA)
		if edge["type"] != "corridoio" or kind not in [BaseGraph.SCALA, BaseGraph.ASCENSORE]:
			continue
		var a: RoomData = graph.nodes[edge["from"]]
		var b: RoomData = graph.nodes[edge["to"]]
		var upper := a if a.position.y < b.position.y else b
		var lower := b if upper == a else a
		var column: int = edge["column"]
		var x0 := MARGIN.x + column * _cell.x + _cell.x * 0.3
		var x1 := x0 + _cell.x * 0.4
		var top := MARGIN.y + (upper.position.y + upper.get_height()) * _cell.y - 12 * zoom
		var bottom := MARGIN.y + lower.position.y * _cell.y + 12 * zoom
		var color := PASSAGE_COLOR if edge["hp"] >= edge["max_hp"] else DAMAGED_COLOR
		draw_rect(Rect2(x0, top, x1 - x0, bottom - top), Color(0, 0, 0, 0.45))
		draw_line(Vector2(x0, top), Vector2(x0, bottom), color, 2.0)
		draw_line(Vector2(x1, top), Vector2(x1, bottom), color, 2.0)
		if kind == BaseGraph.SCALA:
			var y := top
			var step := 8.0 * zoom
			var right := true
			while y + step <= bottom:
				draw_line(Vector2(x0 if right else x1, y), Vector2(x1 if right else x0, y + step), color, 1.5)
				right = not right
				y += step
		else:
			var mid := (top + bottom) / 2.0
			draw_rect(Rect2(x0 + 3 * zoom, mid - 8 * zoom, x1 - x0 - 6 * zoom, 16 * zoom), color)
		if not _link(a.id, b.id, "cavo_energia").is_empty():
			draw_line(Vector2(x1 + 3, top), Vector2(x1 + 3, bottom), CABLE_COLOR, 1.5)


## Tubi pneumatici: una linea azzurra da bocca a bocca, sopra tutto il resto.
func _draw_tubes(graph: BaseGraph) -> void:
	for edge in graph.edges:
		if edge["type"] != "corridoio" or edge.get("kind", BaseGraph.PORTA) != BaseGraph.TUBO:
			continue
		var from := _tube_mouth(graph.nodes[edge["from"]])
		var to := _tube_mouth(graph.nodes[edge["to"]])
		var color := TUBE_COLOR if edge["hp"] >= edge["max_hp"] else DAMAGED_COLOR
		# Sale dalla prima bocca, corre in orizzontale e scende nella seconda
		var corner := Vector2(to.x, from.y)
		draw_polyline(PackedVector2Array([from, corner, to]), Color(0, 0, 0, 0.6), 5.0 * zoom)
		draw_polyline(PackedVector2Array([from, corner, to]), color, 2.5 * zoom)
		for mouth in [from, to]:
			draw_circle(mouth, 5.0 * zoom, color)
			draw_circle(mouth, 2.5 * zoom, Color.BLACK)


## Bocca del tubo: in basso a destra nella prima casella della stanza.
func _tube_mouth(room: RoomData) -> Vector2:
	return MARGIN + (Vector2(room.position) + Vector2(0.82, 0.8)) * _cell


# --- Disegni in pixel art (PixelArt, StaffVisuals) ---

## Pixel d'arte → punti, allo zoom corrente.
func art_scale() -> float:
	return PixelArt.POINTS_PER_PIXEL * zoom


## Interno della stanza: immagine animata se accesa e alimentata, ferma e scurita se no.
func _draw_room_art(room: RoomData, rect: Rect2) -> bool:
	var info := PixelArt.room_info(room.type)
	var tex: Texture2D = PixelArt.texture(info.get("image", "")) if not info.is_empty() else null
	if tex == null:
		return false
	var frames := maxi(int(info.get("frames", 1)), 1)
	var size := Vector2(tex.get_width() / float(frames), tex.get_height())
	var working := room.is_active and room.powered and not room.flooded and not room.breached and not room.infested
	var frame := int(_anim_time * float(info.get("fps", 2.0))) % frames if working else 0
	draw_texture_rect_region(tex, rect, Rect2(Vector2(frame * size.x, 0), size))
	if info.has("overlay"):
		var overlay := PixelArt.texture(info["overlay"])
		if overlay != null:
			draw_texture_rect(overlay, rect, false)
	if not working:
		draw_rect(rect, Color(UiPalette.INK, 0.4))
	if room.flooded:
		draw_rect(Rect2(rect.position + Vector2(0, rect.size.y * 0.55), Vector2(rect.size.x, rect.size.y * 0.45)),
			Color(0.2, 0.45, 0.9, 0.45))
	return true


## Le persone nella stanza, ai posti indicati in art.json, con la posa di cosa stanno facendo.
func _draw_people(font: Font, room: RoomData, rect: Rect2) -> void:
	var sp := PixelArt.sprite()
	var body := PixelArt.texture(sp.get("body", ""))
	var skin := PixelArt.texture(sp.get("skin", ""))
	var hair := PixelArt.texture(sp.get("hair", ""))
	if body == null or skin == null or hair == null:
		return
	var info := PixelArt.room_info(room.type)
	var px := art_scale()
	var spots: Array = info.get("spots", [])
	var beds: Array = info.get("beds", [])
	var floor_y := float(info.get("floor", rect.size.y / px - 4))
	var people := StaffVisuals.sort_for_room(GameState.staff.filter(
		func(s: StaffData) -> bool: return s.assigned_room_id == room.id), room)
	var next_spot := 0
	var next_bed := 0
	var hidden := 0
	var bubbles := []
	for s: StaffData in people:
		var act := StaffVisuals.activity(s, room)
		var pose := act
		var at := Vector2.ZERO
		var face := 1
		if act in StaffVisuals.LYING and next_bed < beds.size():
			at = Vector2(float(beds[next_bed]["x"]), float(beds[next_bed]["y"]))
			next_bed += 1
		elif next_spot < spots.size():
			var spot: Dictionary = spots[next_spot]
			next_spot += 1
			face = 1 if float(spot.get("face", 1)) >= 0.0 else -1
			if pose == "":
				pose = spot.get("pose", "attesa")
			elif pose in StaffVisuals.LYING:
				pose = "seduto"   # nessun letto libero: si arrangia a terra
			var y := floor_y
			if spot.has("y") and (not spot.get("seat", false) or pose == spot.get("pose", "")):
				y = float(spot["y"])
			at = Vector2(float(spot["x"]), y)
		else:
			hidden += 1
			continue
		var pos := rect.position + at * px
		var frame := int(_anim_time * float(sp.get("fps", 2.5)) + s.id * 0.37)
		_draw_person(s, pose, frame, pos, face, px, body, skin, hair)
		var hit := Rect2(pos + Vector2(-8, -7) * px, Vector2(16, 8) * px) if pose in StaffVisuals.LYING \
			else Rect2(pos + Vector2(-5, -13) * px, Vector2(10, 14) * px)
		_people_hits.append([hit, "%s (%s) — %s" % [s.name, StaffRules.ROLE_NAMES[s.role], StaffVisuals.describe(s, room)]])
		var icon: String = StaffVisuals.ICONS.get(act if act in StaffVisuals.LYING else pose, "")
		if icon != "":
			bubbles.append([icon, pose, pos, face])
	for b in bubbles:
		_draw_bubble(b[0], b[1], b[2], b[3], rect, px)
	if hidden > 0:
		var more := "+%d" % hidden
		var width := font.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x
		_text(font, Vector2(rect.end.x - width - 5, rect.end.y - 6 * px), more, Color.WHITE)


## Una persona: pelle e capelli colorati, divisa del suo ruolo; face −1 = guarda a sinistra.
func _draw_person(s: StaffData, pose: String, frame: int, pos: Vector2, face: int, px: float,
		body: Texture2D, skin: Texture2D, hair: Texture2D) -> void:
	var sp := PixelArt.sprite()
	var col := PixelArt.pose_column(pose, frame)
	if col < 0:
		col = maxi(PixelArt.pose_column("attesa", frame), 0)
	var size := PixelArt.vec(sp.get("size"), Vector2(24, 24))
	var anchor := PixelArt.vec(sp.get("anchor"), Vector2(12, 22))
	var role_row := maxi((sp.get("roles", []) as Array).find(StaffData.Role.keys()[s.role]), 0)
	var dst := Rect2(-anchor, size)
	var x := col * size.x
	# Specchiata, la colonna dei piedi resta sotto la stessa casella di pixel
	draw_set_transform(pos + Vector2(px if face < 0 else 0.0, 0), 0.0, Vector2(px * face, px))
	draw_texture_rect_region(skin, dst, Rect2(Vector2(x, 0), size), StaffVisuals.skin_color(s))
	draw_texture_rect_region(body, dst, Rect2(Vector2(x, role_row * size.y), size))
	draw_texture_rect_region(hair, dst, Rect2(Vector2(x, StaffVisuals.hair_style(s) * size.y), size),
		StaffVisuals.hair_color(s))
	draw_set_transform(Vector2.ZERO)


## Fumetto accanto alla testa (z, cuore, nota…), dentro la stanza; ondeggia piano.
func _draw_bubble(icon_name: String, pose: String, pos: Vector2, face: int, rect: Rect2, px: float) -> void:
	var icons: Dictionary = PixelArt.spec().get("icons", {})
	var tex := PixelArt.texture(icons.get("image", ""))
	var k := PixelArt.icon_index(icon_name)
	if tex == null or k < 0:
		return
	var size := PixelArt.vec(icons.get("size"), Vector2(9, 9))
	var off := PixelArt.vec(PixelArt.sprite().get("icon_offset", {}).get(pose), Vector2(2, -19))
	if face < 0:
		off.x = -off.x - size.x + 1
	var p := pos + off * px
	p.y -= float(int(_anim_time * 1.5) % 2) * px
	p.x = clampf(p.x, rect.position.x + px, rect.end.x - (size.x + 1) * px)
	p.y = maxf(p.y, rect.position.y + px)
	draw_texture_rect_region(tex, Rect2(p, size * px), Rect2(Vector2(k * size.x, 0), size))


## Scelta della stanza per una persona: bordo verde pulsante dove può andare (riempito
## sotto il puntatore), stanze scurite dove non può.
func _draw_assign_targets(graph: BaseGraph) -> void:
	if assigning == null:
		return
	var pulse := 0.65 + 0.35 * sin(_anim_time * 5.0)
	for id in graph.nodes:
		var rect := room_rect(graph.nodes[id]).grow(-2)
		if assign_errors.get(id, "") != "":
			draw_rect(rect, Color(0, 0, 0, 0.55))
			continue
		if id == _hover_room:
			draw_rect(rect, Color(ASSIGN_COLOR, 0.25))
		draw_rect(rect, Color(ASSIGN_COLOR, pulse), false, 3.0)


func _draw_ghost(font: Font) -> void:
	if placing_type == -1 or not BaseLayout.in_grid(_hover):
		return
	var error := BaseLayout.placement_error(placing_type, _hover)
	var rect := Rect2(MARGIN + Vector2(_hover) * _cell,
		Vector2(RoomData.width_of(placing_type), RoomData.height_of(placing_type)) * _cell)
	var ok := error == ""
	draw_rect(rect, Color(0.3, 0.9, 0.4, 0.4) if ok else Color(0.95, 0.25, 0.25, 0.4))
	draw_rect(rect, Color(0.3, 0.9, 0.4) if ok else Color(0.95, 0.25, 0.25), false, 2.0)
	var text := "%s: %d⚙️" % [_room_name(placing_type), BaseLayout.placement_cost(placing_type, _hover)] if ok else error
	_text(font, rect.position + Vector2(4, _font_size + 3), text, Color.WHITE, maxf(rect.size.x - 8, 160.0))


# --- Utilità ---

func _link(a: int, b: int, type: String) -> Dictionary:
	for edge in GameState.base_graph.edges:
		if edge["type"] == type and ((edge["from"] == a and edge["to"] == b) or (edge["from"] == b and edge["to"] == a)):
			return edge
	return {}


static func _room_name(type: int) -> String:
	return RoomData.RoomType.keys()[type].capitalize()


## Testo con il contorno scuro, accorciato con "…" se non entra in max_width.
func _text(font: Font, pos: Vector2, text: String, color: Color, max_width: float = -1.0) -> void:
	if max_width > 0 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x > max_width:
		while text.length() > 1 and font.get_string_size(text + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x > max_width:
			text = text.left(-1)
		text += "…"
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, 3, Color(0, 0, 0, 0.8))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, color)
