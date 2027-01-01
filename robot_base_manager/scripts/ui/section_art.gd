class_name SectionArt
extends RefCounted
## Disegna la base in sezione, in pixel d'arte (una casella = 56 × 52, l'origine è l'angolo in alto
## a sinistra della griglia): terreno del Bioma, zone scavate, stanze animate, porte, scale,
## ascensori, tubi, acqua e luci. Le misure vengono da assets/art/art.json.

const CELL := Vector2(56, 52)
## Riga del pavimento in una casella (dove poggiano porte, scale e ascensori)
const FLOOR_ROW := 49.0
## Fuori dalla griglia (dove non si costruisce) il terreno è più scuro
const OUTSIDE := Color(0.68, 0.70, 0.78)
## Il paesaggio di notte
const NIGHT := Color(0.38, 0.42, 0.72)
## Stanza spenta, al buio o fuori uso
const DARK := Color(0.42, 0.45, 0.60)
## Stanza accesa, ma a quest'ora non ci lavora nessuno: macchine ferme e luci basse
const IDLE := Color(0.70, 0.73, 0.84)
const DAMAGED := Color(1.0, 0.72, 0.45)
const CABLE := Color("#f4c430")
const EDGE := Color("#0a0d14")
## Quanto brillano le luci sommate al disegno
const GLOW := 0.42
## L'ascensore: secondi fermo al piano e velocità (pixel al secondo)
const LIFT_REST := 5.0
const LIFT_SPEED := 34.0

static var _glows := {}


# --- Terreno ---

## Il sottosuolo del Bioma, quello che c'è sopra e le caselle scavate. view: la parte visibile.
static func draw_ground(ci: CanvasItem, view: Rect2) -> void:
	var ground := PixelArt.biome(GameState.base_type, "ground")
	var surface := PixelArt.biome(GameState.base_type, "surface")
	if PixelArt.texture(ground.get("image", "")) == null or PixelArt.texture(surface.get("image", "")) == null:
		return
	var full := Vector2(BaseLayout.grid_size()) * CELL
	# Il giorno e la notte contano solo per l'energia solare
	var sky := NIGHT if not GameState.is_daytime() else Color.WHITE
	# Ai lati e sotto il disegno continua specchiato: le giunte non si vedono
	for k in range(floori(view.position.x / full.x), ceili(view.end.x / full.x)):
		_mirrored(ci, surface, Vector2(k * full.x, -float(surface["size"][1])), k % 2 != 0, sky if k == 0 else sky * OUTSIDE)
		_mirrored(ci, ground, Vector2(k * full.x, 0), k % 2 != 0, Color.WHITE if k == 0 else OUTSIDE)
		_draw_below(ci, ground, Vector2(k * full.x, full.y), k % 2 != 0, view.end.y)
	# Più in basso di dove si può scavare è sempre più buio (nello spazio no: si vedono le stelle)
	if view.end.y > full.y and GameState.base_type != GameData.BaseType.STAZIONE_SPAZIALE:
		for i in 14:
			ci.draw_rect(Rect2(view.position.x, full.y + i * 12.0, view.size.x, maxf(view.end.y - full.y - i * 12.0, 0.0)), Color(EDGE, 0.18))
	var dug := PixelArt.biome(GameState.base_type, "dug")
	var grid := BaseLayout.grid_size()
	for y in grid.y:
		for x in grid.x:
			var cell := Vector2i(x, y)
			if not BaseLayout.is_excavated(cell):
				continue
			PixelArt.draw_piece(ci, dug, Vector2(cell) * CELL, (x * 7 + y * 13 + (x * y) % 5) % 4)
	for y in grid.y:
		for x in grid.x:
			var cell := Vector2i(x, y)
			if BaseLayout.is_excavated(cell):
				_draw_dug_edges(ci, cell)


## Il sottosuolo più in basso della griglia: le ultime righe del disegno (deep in art.json, tutte
## se non c'è), una volta capovolte e una dritte, fino in fondo alla vista.
static func _draw_below(ci: CanvasItem, info: Dictionary, at: Vector2, flip_x: bool, bottom: float) -> void:
	var size := PixelArt.vec(info["size"])
	var rows := float(info.get("deep", size.y))
	var turn := 0
	while at.y + turn * rows < bottom:
		var upside := turn % 2 == 0
		ci.draw_set_transform(at + Vector2(size.x if flip_x else 0.0, (turn + (1 if upside else 0)) * rows), 0.0,
			Vector2(-1.0 if flip_x else 1.0, -1.0 if upside else 1.0))
		ci.draw_texture_rect_region(PixelArt.texture(info["image"]), Rect2(0, 0, size.x, rows),
			Rect2(0, size.y - rows, size.x, rows), OUTSIDE)
		turn += 1
	ci.draw_set_transform(Vector2.ZERO)


static func _mirrored(ci: CanvasItem, info: Dictionary, at: Vector2, flip_x: bool, tint: Color) -> void:
	var size := PixelArt.vec(info["size"])
	ci.draw_set_transform(at + Vector2(size.x if flip_x else 0.0, 0), 0.0, Vector2(-1.0 if flip_x else 1.0, 1))
	ci.draw_texture_rect(PixelArt.texture(info["image"]), Rect2(Vector2.ZERO, size), false, tint)
	ci.draw_set_transform(Vector2.ZERO)


## Il bordo tra lo scavo e la roccia: una linea scura e un'ombra sulla roccia.
static func _draw_dug_edges(ci: CanvasItem, cell: Vector2i) -> void:
	var r := Rect2(Vector2(cell) * CELL, CELL)
	for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if BaseLayout.is_excavated(cell + side):
			continue
		for depth in 3:
			var edge := r.grow(depth)
			var color := EDGE if depth == 0 else Color(EDGE, 0.6 - depth * 0.2)
			match side:
				Vector2i.LEFT: ci.draw_rect(Rect2(edge.position.x - 1, r.position.y, 1, CELL.y), color)
				Vector2i.RIGHT: ci.draw_rect(Rect2(edge.end.x, r.position.y, 1, CELL.y), color)
				Vector2i.UP: ci.draw_rect(Rect2(r.position.x, edge.position.y - 1, CELL.x, 1), color)
				Vector2i.DOWN: ci.draw_rect(Rect2(r.position.x, edge.end.y, CELL.x, 1), color)


# --- Stanze ---

## Accesa, ma le macchine sono ferme: non c'è nessuno di turno, o chi lo è sta ancora arrivando.
static func is_resting(room: RoomData) -> bool:
	if not StaffRules.needs_staff(room.type) or room.type in StaffRules.ALWAYS_ON or not StaffRules.enforced:
		return false
	return StaffRules.is_staffed(room) and StaffRules.workers(room).all(func(s): return GameState.walks.has(s.id))


## Accesa, alimentata e agibile: solo così le macchine si muovono e le luci sono accese.
static func is_working(room: RoomData) -> bool:
	return room.is_active and room.powered and not room.flooded and not room.breached and not room.infested and not room.invaded


## Quale versione del disegno: il Generatore cambia con la Tesi, l'Accumulatore con la carica, il
## Magazzino coi ricambi sugli scaffali, la Cella col livello, la Sala trasmissioni se sta per andare in onda.
static func variant(room: RoomData) -> int:
	var count := int(PixelArt.room_info(room.type).get("varianti", 1))
	match room.type:
		RoomData.RoomType.GENERATORE:
			return clampi(GameState.energy_type, 0, count - 1)
		RoomData.RoomType.ACCUMULATORE:
			return clampi(roundi(room.battery_charge / maxf(PowerManager.get_battery_storage(room), 1.0) * (count - 1)), 0, count - 1)
		RoomData.RoomType.MAGAZZINO:
			return clampi(SpareParts.stock(), 0, count - 1)
		RoomData.RoomType.CELLA:
			return clampi(room.level - 1, 0, count - 1)
		RoomData.RoomType.SALA_TRASMISSIONI:
			return 1 if LiveShow.is_chosen() else 0
	return 0


static func frame_of(room: RoomData, now: float) -> int:
	var info := PixelArt.room_info(room.type)
	return int(now * float(info.get("fps", 8)) + room.id * 3) % maxi(int(info.get("frames", 1)), 1) \
		if is_working(room) and not is_resting(room) else 0


static func draw_room(ci: CanvasItem, room: RoomData, now: float) -> void:
	var info := PixelArt.room_info(room.type)
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var at := Vector2(room.position) * CELL
	var size := Vector2(room.get_width(), room.get_height()) * CELL
	var tint := DARK if not is_working(room) else IDLE if is_resting(room) else Color.WHITE
	ci.draw_texture_rect_region(tex, Rect2(at, size), Rect2(Vector2(frame_of(room, now), variant(room)) * size, size), tint)
	# Il Robot sta nell'Hangar solo se è il Titano (LaunchArt disegna chi parte)
	if info.has("robot") and not LaunchBays.required:
		var robots := PixelArt.texture(info["robot"])
		if robots != null:
			ci.draw_texture_rect_region(robots, Rect2(at, size), Rect2(Vector2(GameState.robot_archetype * size.x, 0), size), tint)
	if info.has("machine"):
		_draw_machine(ci, info["machine"], at, now if is_working(room) else 0.0, tint)
	var health := float(room.hp) / maxf(room.max_hp, 1.0)
	for x in room.get_width():
		for y in room.get_height():
			var cell := at + Vector2(x, y) * CELL
			if health < 0.66:
				PixelArt.draw_piece(ci, PixelArt.terrain("cracks"), cell, 1 if health < 0.33 else 0)
			if room.infested:
				PixelArt.draw_piece(ci, PixelArt.terrain("pests"), cell, int(now * 4.0) + x)
	if room.breached:
		PixelArt.draw_piece(ci, PixelArt.terrain("breach"), at + Vector2(roundf((size.x - CELL.x) / 2.0), size.y - CELL.y))


## Quello che in una stanza sta davanti alle persone: i tavoli della Mensa.
static func draw_front(ci: CanvasItem, room: RoomData) -> void:
	var info: Dictionary = PixelArt.room_info(room.type).get("front", {})
	var tex := PixelArt.texture(info.get("image", ""))
	if tex != null:
		ci.draw_texture_rect(tex, Rect2(Vector2(room.position) * CELL, Vector2(room.get_width(), room.get_height()) * CELL), false,
			Color.WHITE if is_working(room) else DARK)


## La macchina del Progetto Finale, nel Cantiere: i blocchi montati finora e, sopra, in trasparenza,
## il progetto di quello che manca. Mentre si carica si accende un po' alla volta.
static func _draw_machine(ci: CanvasItem, info: Dictionary, room_at: Vector2, now: float, tint: Color) -> void:
	var p := FinalProject.state()
	var built := int(info["built"]) - 1          # l'ultima colonna ferma: completa, col nucleo
	var done: int = built if p["core"] == FinalProject.FITTED else mini(p["blocks"], built - 1)
	var at := room_at + PixelArt.vec(info["at"])
	if done < built:
		draw_machine_state(ci, info, at, built, Color(0.45, 0.85, 1.0, 0.17 + 0.05 * sin(now * 2.0)))
	draw_machine_state(ci, info, at, done, tint)
	var lit := FinalProject.progress(3) if done == built else 0.0
	if lit > 0.0:
		draw_machine_state(ci, info, at, built + 1 + int(now * 7.0) % int(info["running"]), Color(tint, lit))


## Una colonna del foglio delle macchine: 0-6 blocchi, poi col nucleo, poi accesa. at: l'angolo in alto a sinistra.
static func draw_machine_state(ci: CanvasItem, info: Dictionary, at: Vector2, column: int, tint := Color.WHITE) -> void:
	var tex := PixelArt.texture(info["image"])
	var size := PixelArt.vec(info["size"])
	if tex != null:
		ci.draw_texture_rect_region(tex, Rect2(at, size), Rect2(Vector2(column, GameState.energy_type) * size, size), tint)


## Il nucleo che brilla, e durante la carica gli impulsi che corrono nei cavi.
static func _draw_machine_lights(ci: CanvasItem, info: Dictionary, bounds: Rect2, now: float) -> void:
	var p := FinalProject.state()
	if p["core"] != FinalProject.FITTED:
		return
	var hue := Color(info["glow"][GameState.energy_type])
	var lit := FinalProject.progress(3)
	_draw_glow(ci, bounds, PixelArt.vec(info["core"]), roundi(20.0 + 28.0 * lit), hue * GLOW * (0.5 + lit * (0.9 + 0.25 * sin(now * 5.0))))
	if p["charging"]:
		for i in 4:
			var way := fposmod(now * 0.9 + i / 4.0, 1.0)
			_draw_glow(ci, bounds, Vector2(lerpf(194.0, 142.0, way), 97.0 + 2.0 * sin(way * PI)), 9, hue * 0.9)


## L'acqua, davanti a chi è nella stanza.
static func draw_flood(ci: CanvasItem, room: RoomData, now: float) -> void:
	var water := PixelArt.terrain("flood")
	if not room.flooded or water.is_empty():
		return
	for x in room.get_width():
		PixelArt.draw_piece(ci, water, (Vector2(room.position) + Vector2(x, room.get_height())) * CELL
			- Vector2(0, float(water["size"][1])), int(now * 8.0))


# --- Luci (sommate al disegno) ---

static func draw_lights(ci: CanvasItem, room: RoomData, now: float) -> void:
	if not is_working(room):
		return
	var all: Array = PixelArt.room_info(room.type).get("lights", [])
	var frame := frame_of(room, now)
	var bounds := Rect2(Vector2(room.position) * CELL, Vector2(room.get_width(), room.get_height()) * CELL)
	var dim := 0.35 if is_resting(room) else 1.0
	var lights: Array = all[mini(variant(room), all.size() - 1)] if not all.is_empty() else []
	for i in lights.size():
		var light: Array = lights[i]
		var hue: String = light[3][frame % light[3].size()] if light[3] is Array else light[3]
		_draw_glow(ci, bounds, Vector2(float(light[0]), float(light[1])), int(light[2]),
			Color(hue) * _strength(light[4], now + room.id * 1.3 + i * 0.7) * dim)
	var info := PixelArt.room_info(room.type)
	if info.has("machine"):
		_draw_machine_lights(ci, info["machine"], bounds, now)


## Quanto brilla una luce adesso, secondo il suo tipo.
static func _strength(kind: String, t: float) -> float:
	match kind:
		"pulsa":
			return GLOW * (0.85 + 0.3 * sin(t * 2.6))
		"fiamma":
			return GLOW * (0.95 + 0.14 * sin(t * 11.0) + 0.12 * sin(t * 17.3))
		"schermo":
			return GLOW * (0.75 + 0.2 * signf(sin(t * 3.1) + sin(t * 7.7)))
		"scintille":
			return GLOW * (1.7 if sin(t * 9.0) + sin(t * 23.0) > 0.7 else 0.0)
		"lampada":
			return GLOW * 0.75
	return GLOW * 0.9


## Un alone tondo, ovunque.
static func glow_at(ci: CanvasItem, at: Vector2, radius: int, color: Color) -> void:
	_draw_glow(ci, Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0), Vector2(radius, radius), radius, color)


## Un alone tondo, che non esce dalla stanza.
static func _draw_glow(ci: CanvasItem, bounds: Rect2, at: Vector2, radius: int, color: Color) -> void:
	var tex := _glow(radius)
	var rect := Rect2(bounds.position + at - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	var seen := rect.intersection(bounds)
	if seen.has_area():
		ci.draw_texture_rect_region(tex, seen, Rect2(seen.position - rect.position, seen.size), Color(color, 1.0))


## Alone in pochi toni retinati, come il resto dei disegni.
static func _glow(radius: int) -> Texture2D:
	if not _glows.has(radius):
		var bayer := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
		var image := Image.create(radius * 2, radius * 2, false, Image.FORMAT_RGBA8)
		for y in radius * 2:
			for x in radius * 2:
				var d := Vector2(x - radius + 0.5, y - radius + 0.5).length() / radius
				var v := pow(clampf(1.0 - d, 0.0, 1.0), 1.5) * 9.0 + float(bayer[(y % 4) * 4 + x % 4]) / 16.0 - 0.47
				var tone := clampf(floorf(v) / 9.0, 0.0, 1.0)
				image.set_pixel(x, y, Color(tone, tone, tone, 1.0))
		_glows[radius] = ImageTexture.create_from_image(image)
	return _glows[radius]


# --- Passaggi ---

## La rete di corridoi, scale e ascensori, casella per casella, e le macerie. lit: le caselle
## con la corrente (lit_cells): le altre sono al buio.
static func draw_network(ci: CanvasItem, graph: BaseGraph, lit: Dictionary) -> void:
	for cell: Vector2i in graph.rubble:
		PixelArt.draw_piece(ci, PixelArt.terrain("rubble"), Vector2(cell) * CELL, (cell.x + cell.y) % 2)
	var rooms := BaseLayout.room_cells()
	for cell: Vector2i in graph.passages:
		var p: Dictionary = graph.passages[cell]
		var at := Vector2(cell) * CELL
		var tint := Color.WHITE if lit.has(cell) else DARK
		if p["hp"] < p["max_hp"]:
			tint *= DAMAGED
		PixelArt.draw_piece(ci, PixelArt.terrain("corridor"), at, 0, tint)
		if p["hp"] <= 0:
			PixelArt.draw_piece(ci, PixelArt.terrain("rubble"), at, 2, tint)
			continue
		if p["kind"] == BaseGraph.SCALA:
			if graph.climbs(cell, Vector2i.DOWN):
				PixelArt.draw_piece(ci, PixelArt.terrain("stairs_top"), at, 0, tint)
			if graph.climbs(cell, Vector2i.UP):
				PixelArt.draw_piece(ci, PixelArt.terrain("stairs"), at, 0, tint)
		if p["hp"] < p["max_hp"]:
			PixelArt.draw_piece(ci, PixelArt.terrain("cracks"), at, 0)
		# Dove il corridoio finisce c'è una parete
		for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
			if not graph.passages.has(cell + side) and not rooms.has(cell + side):
				PixelArt.draw_piece(ci, PixelArt.terrain("corridor_end"), at + Vector2(0.0 if side.x < 0 else CELL.x - 8.0, 0),
					0 if side.x < 0 else 1, tint)


## Le caselle della rete dove arriva la corrente: quelle unite a una stanza accesa.
static func lit_cells(graph: BaseGraph) -> Dictionary:
	return graph.lit_cells()


## Una lampada ogni due caselle di corridoio (sommata al disegno).
static func draw_network_lights(ci: CanvasItem, graph: BaseGraph, lit: Dictionary) -> void:
	for cell: Vector2i in lit:
		if (cell.x + cell.y) % 2 == 0 and graph.is_open(cell):
			var bounds := Rect2(Vector2(cell) * CELL - Vector2(14, 0), CELL + Vector2(28, 0))
			_draw_glow(ci, bounds, Vector2(14.0 + CELL.x / 2.0, 20), 34, Color("#ffdf9e") * GLOW * 0.8)


## Gli ascensori della rete: una porta per piano, il pozzo in mezzo e una cabina che va e viene, o
## che porta chi ci è salito (riders: dove sono, vedi WalkManager).
static func draw_lifts(ci: CanvasItem, graph: BaseGraph, now: float, riders := []) -> void:
	for cell: Vector2i in graph.passages:
		if graph.passages[cell]["kind"] != BaseGraph.ASCENSORE or not graph.is_open(cell) or graph.climbs(cell, Vector2i.UP):
			continue
		var floors := 1
		while graph.climbs(cell + Vector2i(0, floors - 1), Vector2i.DOWN):
			floors += 1
		var x := (cell.x + 0.5) * CELL.x
		var first := cell.y * CELL.y + FLOOR_ROW
		var last := first + (floors - 1) * CELL.y
		if floors > 1:
			var shaft := PixelArt.terrain("lift_shaft")
			for i in floors - 1:
				PixelArt.draw_piece(ci, shaft, Vector2(x - 12, first + i * CELL.y))
		for i in floors:
			PixelArt.draw_piece(ci, PixelArt.terrain("lift_door"), Vector2(x, first + i * CELL.y))
		var trip := (last - first) / LIFT_SPEED
		var phase := fposmod(now + cell.x * 2.1, 2.0 * (LIFT_REST + trip))
		var way := 0.0
		if trip > 0.0:
			way = clampf((phase - LIFT_REST) / trip, 0.0, 1.0) if phase < LIFT_REST + trip \
				else 1.0 - clampf((phase - 2.0 * LIFT_REST - trip) / trip, 0.0, 1.0)
		var feet := roundf(lerpf(first, last, smoothstep(0.0, 1.0, way)))
		for rider: Vector2 in riders:
			if absf(rider.x - x) < 1.0 and rider.y > first - CELL.y / 2.0 and rider.y < last + CELL.y / 2.0:
				feet = roundf(rider.y)
		_draw_cabin(ci, x, feet, first - 31.0, last, Color.WHITE)


## Le porte delle stanze che si aprono sulla rete.
static func draw_network_doors(ci: CanvasItem, graph: BaseGraph) -> void:
	for id: int in graph.nodes:
		var room: RoomData = graph.nodes[id]
		for cell in graph.doors_of(id):
			var x := (cell.x + (1 if cell.x < room.position.x else 0)) * CELL.x
			PixelArt.draw_piece(ci, PixelArt.terrain("door"), Vector2(x, cell.y * CELL.y + FLOOR_ROW), 0)


## Porte tra stanze affiancate (integre, danneggiate, distrutte) col cavo dell'energia in alto.
static func draw_doors(ci: CanvasItem, graph: BaseGraph, now: float) -> void:
	var ids: Array = graph.nodes.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: RoomData = graph.nodes[ids[i]]
			var b: RoomData = graph.nodes[ids[j]]
			if not BaseLayout.are_adjacent(a, b):
				continue
			var left := a if a.position.x < b.position.x else b
			var floor_y := mini(a.position.y + a.get_height(), b.position.y + b.get_height()) - 1
			var at := Vector2(left.position.x + left.get_width(), floor_y) * CELL
			var door := graph_link(graph, a.id, b.id, "corridoio")
			var state := 2 if door.is_empty() else (0 if door["hp"] >= door["max_hp"] else 1)
			PixelArt.draw_piece(ci, PixelArt.terrain("door"), at + Vector2(0, FLOOR_ROW), state)
			# Accanto a un Generatore passa anche la corrente
			if RoomData.RoomType.GENERATORE not in [a.type, b.type]:
				continue
			if not graph_link(graph, a.id, b.id, "cavo_energia").is_empty():
				_draw_cable(ci, at + Vector2(-9, 11), Vector2(18, 1))
				ci.draw_rect(Rect2(at + Vector2(-10, 10), Vector2(2, 3)), CABLE)
				ci.draw_rect(Rect2(at + Vector2(8, 10), Vector2(2, 3)), CABLE)
			else:
				# Cavo tranciato: due capi che penzolano e qualche scintilla
				for side: float in [-1.0, 1.0]:
					ci.draw_rect(Rect2(at + Vector2(side * 9 - 1, 10), Vector2(2, 3)), CABLE)
					ci.draw_rect(Rect2(at + Vector2(side * 7 - 1, 12), Vector2(1, 4)), CABLE.darkened(0.3))
				if sin(now * 7.0 + a.id) + sin(now * 19.0) > 1.1:
					ci.draw_rect(Rect2(at + Vector2(-1, 14), Vector2(2, 2)), Color("#fff6c0"))
					ci.draw_rect(Rect2(at + Vector2(3, 17), Vector2(1, 1)), CABLE)


static func _draw_cable(ci: CanvasItem, at: Vector2, size: Vector2) -> void:
	ci.draw_rect(Rect2(at, size).grow(1), Color(EDGE, 0.85))
	ci.draw_rect(Rect2(at, size), CABLE)


## Scale a pioli e ascensori, dal pavimento della stanza di sopra a quello della stanza di sotto.
static func draw_shafts(ci: CanvasItem, graph: BaseGraph, now: float) -> void:
	for edge in graph.edges:
		var kind: String = edge.get("kind", BaseGraph.PORTA)
		if edge["type"] != "corridoio" or kind not in [BaseGraph.SCALA, BaseGraph.ASCENSORE]:
			continue
		var a: RoomData = graph.nodes[edge["from"]]
		var b: RoomData = graph.nodes[edge["to"]]
		var upper := a if a.position.y < b.position.y else b
		var lower := b if upper == a else a
		var x := (float(edge["column"]) + 0.5) * CELL.x
		var top := (upper.position.y + upper.get_height()) * CELL.y
		var bottom := lower.position.y * CELL.y
		var tint := Color.WHITE if edge["hp"] >= edge["max_hp"] else DAMAGED
		if kind == BaseGraph.SCALA:
			if bottom > top:
				ci.draw_rect(Rect2(x - 11, top, 22, bottom - top), EDGE)
			_draw_ladder(ci, x, top - 14, bottom + FLOOR_ROW - 1, tint)
			PixelArt.draw_piece(ci, PixelArt.terrain("hatch"), Vector2(x, top - 1), 0, tint)
		else:
			_draw_lift(ci, x, top, bottom, now + edge["from"] * 2.1, tint)
		if not graph_link(graph, a.id, b.id, "cavo_energia").is_empty():
			_draw_cable(ci, Vector2(x + 13, top - 4), Vector2(1, bottom - top + 15))


static func _draw_ladder(ci: CanvasItem, x: float, from: float, to: float, tint: Color) -> void:
	var info := PixelArt.terrain("ladder")
	var tex := PixelArt.texture(info.get("image", "")) if not info.is_empty() else null
	if tex == null:
		return
	var size := PixelArt.vec(info["size"])
	var y := to
	while y > from:
		var h := minf(size.y, y - from)
		ci.draw_texture_rect_region(tex, Rect2(x - size.x / 2.0, y - h, size.x, h), Rect2(0, size.y - h, size.x, h), tint)
		y -= h


## Le due porte dell'ascensore, il pozzo tra un piano e l'altro e la cabina che va e viene.
static func _draw_lift(ci: CanvasItem, x: float, top: float, bottom: float, t: float, tint: Color) -> void:
	var high := top - 4.0
	var low := bottom + FLOOR_ROW - 1.0
	var y := top
	while y < bottom:
		PixelArt.draw_piece(ci, PixelArt.terrain("lift_shaft"), Vector2(x - 12, y), 0, tint)
		y += CELL.y
	for level: float in [high, low]:
		PixelArt.draw_piece(ci, PixelArt.terrain("lift_door"), Vector2(x, level), 0, tint)
	var trip := (low - high) / LIFT_SPEED
	var phase := fposmod(t, 2.0 * (LIFT_REST + trip))
	var way := clampf((phase - LIFT_REST) / trip, 0.0, 1.0) if phase < LIFT_REST + trip \
		else 1.0 - clampf((phase - 2.0 * LIFT_REST - trip) / trip, 0.0, 1.0)
	var feet := roundf(lerpf(high, low, smoothstep(0.0, 1.0, way)))
	_draw_cabin(ci, x, feet, high - 31.0, high, tint)
	_draw_cabin(ci, x, feet, top, bottom, tint)
	_draw_cabin(ci, x, feet, low - 31.0, low, tint)


## La parte della cabina che si vede tra due altezze (una porta, il pozzo).
static func _draw_cabin(ci: CanvasItem, x: float, feet: float, from: float, to: float, tint: Color) -> void:
	var info := PixelArt.terrain("lift_cabin")
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var size := PixelArt.vec(info["size"])
	var top := maxf(feet - size.y, from)
	var bottom := minf(feet, to)
	if bottom > top:
		ci.draw_texture_rect_region(tex, Rect2(x - 8, top, 16, bottom - top),
			Rect2(1, top - feet + size.y, 16, bottom - top), tint)


## Tubi pneumatici: vetro azzurro da bocca a bocca, con una capsula che corre dentro.
static func draw_tubes(ci: CanvasItem, graph: BaseGraph, now: float) -> void:
	for edge in graph.edges:
		if edge["type"] != "corridoio" or edge.get("kind", BaseGraph.PORTA) != BaseGraph.TUBO:
			continue
		var from := tube_mouth(graph.nodes[edge["from"]])
		var to := tube_mouth(graph.nodes[edge["to"]])
		var broken: bool = edge["hp"] < edge["max_hp"]
		var glass := Color("#f0a050") if broken else Color("#6ce0f4")
		var corner := Vector2(to.x, from.y)
		for part: Array in [[from, corner], [corner, to]]:
			var box := Rect2(part[0], Vector2.ZERO).expand(part[1])
			ci.draw_rect(box.grow(3), Color(EDGE, 0.85))
			ci.draw_rect(box.grow(2), Color(glass.darkened(0.55), 0.9))
			var along := Vector2(1, 0) if box.size.x >= box.size.y else Vector2(0, 1)
			ci.draw_rect(Rect2(box.position - Vector2.ONE, box.size * along + Vector2.ONE), glass)
		for mouth: Vector2 in [from, to]:
			ci.draw_rect(Rect2(mouth - Vector2(5, 5), Vector2(10, 10)), EDGE)
			ci.draw_rect(Rect2(mouth - Vector2(4, 4), Vector2(8, 8)), Color("#8a9cac"))
			ci.draw_rect(Rect2(mouth - Vector2(2, 2), Vector2(4, 4)), glass)
		if broken:
			continue
		var first := absf(corner.x - from.x)
		var length := first + absf(to.y - corner.y)
		var run := fposmod(now * 90.0 + float(edge["from"]) * 50.0, length + 260.0)
		if run < length:
			var at := from.move_toward(corner, run) if run < first else corner.move_toward(to, run - first)
			ci.draw_rect(Rect2(at.round() - Vector2(2, 2), Vector2(4, 4)), Color("#fff6d8"))
			ci.draw_rect(Rect2(at.round() - Vector2(1, 1), Vector2(2, 2)), Color("#ff9a30"))


## Bocca del tubo: in alto a destra nella prima casella della stanza, sotto la trave.
static func tube_mouth(room: RoomData) -> Vector2:
	return (Vector2(room.position) * CELL + Vector2(46, 18)).round()


static func graph_link(graph: BaseGraph, a: int, b: int, type: String) -> Dictionary:
	for edge in graph.edges:
		if edge["type"] == type and ((edge["from"] == a and edge["to"] == b) or (edge["from"] == b and edge["to"] == a)):
			return edge
	return {}
