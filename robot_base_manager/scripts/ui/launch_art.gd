# launch_art.gd - Disegna i pozzi di lancio, i portelli in superficie e le navicelle negli hangar
# Il pozzo sta dietro a tutto: stanze e corridoi gli passano davanti. Al lancio la navicella sale
# dalla rampa, sparisce dietro la trave, attraversa il pozzo ed esce dal portello (play).
# Anche l'antenna della Sala trasmissioni è un pozzo (LaunchBays): al posto del portello ha la parabola.
class_name LaunchArt
extends RefCounted

const CELL := SectionArt.CELL
## Dove sta la navicella ferma, dal bordo in alto a sinistra dell'hangar
const PAD := Vector2(28, 25)
const BEAM := 10.0
const FLOOR := 48.0
## Tempi del lancio, in secondi
const OPENING := 0.55            # i portelli si aprono
const IGNITION := 0.35           # i motori si accendono
const PUSH := 420.0              # accelerazione, in pixel al secondo per secondo
const CLEAR := 260.0             # quanto deve allontanarsi dal portello per dire che è partita
const HAZARD := [Color("#f0b428"), Color("#1a1e26")]
const LAMP := Color("#ff9a30")

## Il lancio in corso: { start, late: { hangar: secondi dopo gli altri } }, vuoto se non ce n'è
static var launch := {}


# --- Il lancio ---

## Fa partire le navicelle dagli hangar dati ({ id: secondi di ritardo }). now: l'orologio del disegno.
static func play(bays: Dictionary, now: float) -> void:
	launch = { "start": now, "late": bays }


static func stop() -> void:
	launch = {}


## Quanto dura, da quando si aprono i portelli a quando l'ultima è fuori.
static func seconds(graph: BaseGraph) -> float:
	var longest := 0.0
	for id: int in launch.get("late", {}):
		if graph.nodes.has(id):
			var room: RoomData = graph.nodes[id]
			var way: float = _reach(room) + CLEAR
			longest = maxf(longest, launch["late"][id] + OPENING + sqrt(2.0 * way / PUSH))
	return longest


## Da quanto sta salendo la navicella di quell'hangar (negativo se deve ancora partire).
static func _flight(room: RoomData, now: float) -> float:
	if not launch.get("late", {}).has(room.id):
		return -INF
	return now - launch["start"] - OPENING - launch["late"][room.id]


## Quanta strada ha fatto, in pixel.
static func _climb(room: RoomData, now: float) -> float:
	var t := _flight(room, now)
	return 0.0 if t <= 0.0 else PUSH * t * t / 2.0


## La strada dalla rampa al portello, in pixel.
static func _reach(room: RoomData) -> float:
	var dir: Vector2i = room.shaft["dir"]
	var side := CELL.y if dir.y != 0 else CELL.x
	return room.shaft["length"] * side + (CELL.y if dir.y != 0 else room.get_width() * CELL.x)


## Il Pilota è già a bordo: nella stanza non si vede più.
static func is_aboard(id: int) -> bool:
	return not launch.is_empty() and launch["late"].has(LaunchBays.berths().get(id, -1))


## Quanto è aperto il portello, da 0 a 1.
static func _opening(room: RoomData, now: float) -> float:
	var t := _flight(room, now)
	return clampf((t + OPENING) / OPENING, 0.0, 1.0) if t > -INF else 0.0


# --- Il pozzo ---

static func draw_shafts(ci: CanvasItem, graph: BaseGraph, now: float) -> void:
	for room: RoomData in graph.nodes.values():
		if room.shaft.is_empty():
			continue
		var tint := _tint(room)
		for cell: Vector2i in room.shaft["cells"]:
			if LaunchBays.is_antenna(room):
				PixelArt.draw_piece(ci, PixelArt.terrain("antenna"), Vector2(cell) * CELL, 0 if room.shaft["dir"].y != 0 else 1, tint)
			else:
				PixelArt.draw_piece(ci, PixelArt.terrain("launch_shaft"), Vector2(cell) * CELL, _tile(room, cell), tint)
			if LaunchBays.shaft_ratio(room) < 0.66:
				PixelArt.draw_piece(ci, PixelArt.terrain("cracks"), Vector2(cell) * CELL, 1 if LaunchBays.shaft_ratio(room) < 0.33 else 0)
			if room.shaft["hp"] <= 0:
				PixelArt.draw_piece(ci, PixelArt.terrain("rubble"), Vector2(cell) * CELL, (cell.x + cell.y) % 2)
		if _climb(room, now) > 0.0:
			_draw_craft(ci, room, now, _outside(room))
	for room: RoomData in graph.nodes.values():
		if LaunchBays.is_antenna(room) and not room.shaft.is_empty():
			_draw_dish(ci, room)
		elif not room.shaft.is_empty():
			_draw_door(ci, room, now)


## Tutto quello che c'è dalla parte del portello: di là dall'hangar non si disegna niente.
static func _outside(room: RoomData) -> Rect2:
	var box := Rect2(Vector2(room.position) * CELL, Vector2(room.get_width(), room.get_height()) * CELL)
	match room.shaft["dir"]:
		Vector2i.UP: return Rect2(box.position - Vector2(200, 4000), Vector2(box.size.x + 400, 4000))
		Vector2i.DOWN: return Rect2(box.position + Vector2(-200, box.size.y), Vector2(box.size.x + 400, 4000))
		Vector2i.LEFT: return Rect2(box.position - Vector2(4000, 200), Vector2(4000, box.size.y + 400))
	return Rect2(box.position + Vector2(box.size.x, -200), Vector2(4000, box.size.y + 400))


static func _tint(room: RoomData) -> Color:
	var tint := Color.WHITE if SectionArt.is_working(room) else SectionArt.DARK
	return tint * SectionArt.DAMAGED if room.shaft["hp"] < room.shaft["max_hp"] else tint


## Quale disegno: il pozzo dell'Hangar grande è largo due caselle (tre piani, in orizzontale).
static func _tile(room: RoomData, cell: Vector2i) -> int:
	if room.shaft["dir"].y != 0:
		if room.type != RoomData.RoomType.HANGAR:
			return 0
		return 1 if cell.x == room.position.x else 2
	if room.type != RoomData.RoomType.HANGAR:
		return 3
	return 4 + clampi(cell.y - room.position.y, 0, 2)


## Il portello, in superficie o sul fianco: due ante che scorrono da una parte e dall'altra.
static func _draw_door(ci: CanvasItem, room: RoomData, now: float) -> void:
	var info := PixelArt.terrain("launch_door")
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var dir: Vector2i = room.shaft["dir"]
	var big := room.type == RoomData.RoomType.HANGAR
	var at := mouth(room)
	var half := (CELL.x * (2.0 if big else 1.0) if dir.y != 0 else CELL.y * (3.0 if big else 1.0)) / 2.0
	var slide := roundf(half * 0.92 * smoothstep(0.0, 1.0, _opening(room, now)))
	var size := PixelArt.vec(info["size"])
	var tint := _tint(room)
	if room.shaft["hp"] <= 0:
		tint = SectionArt.DARK * SectionArt.DAMAGED
	for side: float in [-1.0, 1.0]:
		# L'anta è lunga 28: ne servono una o più per arrivare al centro
		var x := 0.0
		while x < half:
			var piece := minf(size.x, half - x)
			ci.draw_set_transform(at, Vector2(dir).angle() + PI / 2.0, Vector2(side, 1.0))
			ci.draw_texture_rect_region(tex, Rect2(-x - piece - slide, -size.y + 3.0, piece, size.y),
				Rect2(size.x - piece, 0, piece, size.y), tint)
			x += piece
	ci.draw_set_transform(Vector2.ZERO)


## Dove poggia la parabola: sul fianco un po' più in dentro, che lì fuori dalla base c'è poco posto.
static func _dish_foot(room: RoomData) -> Vector2:
	return mouth(room) + Vector2(room.shaft["dir"]) * (-2.0 if room.shaft["dir"].y != 0 else -22.0)


## La parabola in superficie, o sul fianco; crollata, pende da una parte.
static func _draw_dish(ci: CanvasItem, room: RoomData) -> void:
	var down: bool = room.shaft["hp"] <= 0
	var turn := Vector2(room.shaft["dir"]).angle() + PI / 2.0 + (0.5 if down else 0.0)
	ci.draw_set_transform(_dish_foot(room) - Vector2(room.shaft["dir"]) * (3.0 if down else 0.0), turn)
	PixelArt.draw_piece(ci, PixelArt.terrain("antenna_top"), Vector2.ZERO, 0, SectionArt.DARK * SectionArt.DAMAGED if down else _tint(room))
	ci.draw_set_transform(Vector2.ZERO)


## Le onde che partono dalla parabola quando si sta per andare in onda, e la sua luce rossa.
static func _draw_waves(ci: CanvasItem, room: RoomData, now: float) -> void:
	var out := Vector2(room.shaft["dir"])
	var turn := out.angle() + PI / 2.0
	var tip := _dish_foot(room) + Vector2(11, -37).rotated(turn)
	SectionArt.glow_at(ci, tip, 9, Color("#ff4a30") * (0.9 if fposmod(now, 1.4) < 0.7 else 0.2))
	if not LiveShow.is_chosen():
		return
	for i in 3:
		var t := fposmod(now * 0.9 + i / 3.0, 1.0)
		ci.draw_arc(tip, 8.0 + 34.0 * t, turn - 1.15, turn + 0.25, 14, Color(1.0, 0.45, 0.3, 0.75 * (1.0 - t)), 2.0)


## Il centro del portello, in pixel dall'angolo della griglia.
static func mouth(room: RoomData) -> Vector2:
	var at := axis(room)
	var full := Vector2(BaseLayout.grid_size()) * CELL
	match room.shaft["dir"]:
		Vector2i.UP: return Vector2(at.x, 0)
		Vector2i.DOWN: return Vector2(at.x, full.y)
		Vector2i.LEFT: return Vector2(0, at.y)
	return Vector2(full.x, at.y)


## Il centro della rampa, da dove si parte.
static func axis(room: RoomData) -> Vector2:
	var corner := Vector2(room.position) * CELL
	if room.type != RoomData.RoomType.HANGAR:
		return corner + PAD
	if LaunchBays.needs_robot_hangar():
		return corner + Vector2(CELL.x, CELL.y * 1.5)
	return corner + Vector2(CELL.x, CELL.y * 2.0 + PAD.y)


## Dove il pozzo attraversa un corridoio: le due botole a strisce, sul soffitto e sul pavimento.
static func draw_crossings(ci: CanvasItem, graph: BaseGraph) -> void:
	var wells := LaunchBays.shaft_cells()
	for cell: Vector2i in wells:
		if not graph.is_open(cell):
			continue
		var at := Vector2(cell) * CELL
		var up: bool = graph.nodes[wells[cell]].shaft["dir"].y != 0
		for edge in 2:
			for k in 11:
				var color: Color = HAZARD[k % 2]
				if up:
					ci.draw_rect(Rect2(at.x + 6 + k * 4, at.y + (0.0 if edge == 0 else CELL.y - 3.0), 4, 3), color)
				else:
					ci.draw_rect(Rect2(at.x + (0.0 if edge == 0 else CELL.x - 3.0), at.y + 4 + k * 4, 3, 4), color)


# --- Le navicelle ---

## La navicella di supporto, che ha il suo disegno
const SUPPORT := 5


## Quale navicella sta in quell'hangar (la stessa della Sortita), -1 se è vuoto.
static func ship_of(room: RoomData) -> int:
	if not LaunchBays.required or GameState.robot == null or LaunchBays.is_antenna(room):
		return -1
	if room.type == RoomData.RoomType.HANGAR_SUPPORTO:
		return SUPPORT
	var crew: Array = GameState.robot.assigned_pilots
	var berths := LaunchBays.berths()
	for i in crew.size():
		if berths[crew[i]] == room.id:
			return i
	# I Piloti che mancano non hanno ancora scelto: le navicelle sono già lì
	var place := LaunchBays.ship_hangars().find(room)
	return place if place >= crew.size() and place < GameState.robot.get_required_pilots() else -1


## La navicella nel suo hangar, dopo la stanza: resta dentro alle pareti.
static func draw_parked(ci: CanvasItem, room: RoomData, now: float) -> void:
	if room.shaft.is_empty():
		return
	var box := Rect2(Vector2(room.position) * CELL + Vector2(3, BEAM), Vector2(room.get_width() * CELL.x - 6, room.get_height() * CELL.y - BEAM - (CELL.y - FLOOR)))
	_draw_craft(ci, room, now, box)
	var t := _flight(room, now)
	if t > -IGNITION and t < 1.2:
		_draw_smoke(ci, room, t)


## Quello che parte da quell'hangar: il Titano o una navicella. clip vuoto = si vede tutto.
static func _draw_craft(ci: CanvasItem, room: RoomData, now: float, clip: Rect2) -> void:
	var dir: Vector2i = room.shaft["dir"]
	var climb := _climb(room, now)
	if climb > _reach(room) + CLEAR:
		return
	var at := axis(room) + (Vector2(dir) * climb).round()
	var tint := Color.WHITE if SectionArt.is_working(room) else SectionArt.DARK
	if room.type == RoomData.RoomType.HANGAR and LaunchBays.needs_robot_hangar():
		var info := PixelArt.room_info(RoomData.RoomType.HANGAR)
		var robots := PixelArt.texture(info.get("robot", ""))
		var size := Vector2(CELL.x * 2.0, CELL.y * 3.0)
		if robots != null:
			_clipped(ci, robots, Rect2(at - size / 2.0, size), Vector2(GameState.robot_archetype * size.x, 0), clip, tint)
		if climb > 0.0:
			for foot: float in [-17.0, 17.0]:
				_draw_flame(ci, at + Vector2(foot, size.y / 2.0 - 8.0), 7.0, now, clip)
		return
	var ship := ship_of(room)
	var info := PixelArt.terrain("support_ship" if ship == SUPPORT else "hangar_ships")
	var tex := PixelArt.texture(info.get("image", ""))
	if ship < 0 or tex == null:
		return
	var size := PixelArt.vec(info["size"])
	var burning := _flight(room, now) > -IGNITION
	var from := Vector2((1 + int(now * 14.0) % 2) if burning else 0, 0 if ship == SUPPORT else ship % 5) * size
	if dir == Vector2i.UP or climb <= 0.0:
		_clipped(ci, tex, Rect2(at - size / 2.0, size), from, clip, tint)
		return
	# Di fianco o in giù: si gira verso l'uscita. Dietro alle stanze basta il pozzo, senza ritaglio
	if clip.has_area() and not clip.has_point(at):
		return
	ci.draw_set_transform(at, Vector2(dir).angle() + PI / 2.0)
	ci.draw_texture_rect_region(tex, Rect2(-size / 2.0, size), Rect2(from, size), tint)
	ci.draw_set_transform(Vector2.ZERO)


static func _clipped(ci: CanvasItem, tex: Texture2D, box: Rect2, from: Vector2, clip: Rect2, tint: Color) -> void:
	var seen := box.intersection(clip) if clip.has_area() else box
	if seen.has_area():
		ci.draw_texture_rect_region(tex, seen, Rect2(from + seen.position - box.position, seen.size), tint)


static func _draw_flame(ci: CanvasItem, at: Vector2, width: float, now: float, clip: Rect2) -> void:
	var length := 16.0 + 5.0 * sin(now * 40.0 + at.x)
	for layer: Array in [[1.0, Color("#ff6a20")], [0.66, Color("#ffc040")], [0.34, Color("#fff6d0")]]:
		var box := Rect2(at.x - width * layer[0] / 2.0, at.y, width * layer[0], length * (0.5 + layer[0] / 2.0)).abs()
		box = Rect2(box.position.round(), box.size.round())
		if clip.has_area():
			box = box.intersection(clip)
		if box.has_area():
			ci.draw_rect(box, layer[1])


## Il fumo dello scarico, che si allarga sul pavimento.
static func _draw_smoke(ci: CanvasItem, room: RoomData, t: float) -> void:
	var at := Vector2(axis(room).x, (room.position.y + room.get_height()) * CELL.y - 14.0)
	var k := (t + IGNITION) / 1.5
	for i in 10:
		var side := -1.0 if i % 2 == 0 else 1.0
		var far := (6.0 + i * 3.4) * minf(k * 2.4, 1.0)
		var r := roundf(2.0 + (i % 4) + k * 4.0)
		ci.draw_rect(Rect2((at + Vector2(side * far, 6.0 - k * (4.0 + i % 5)) - Vector2.ONE * r).round(), Vector2.ONE * r * 2.0),
			Color(0.82, 0.84, 0.88, clampf(0.8 - k * 0.8, 0.0, 1.0)))


# --- Luci ---

static func draw_lights(ci: CanvasItem, graph: BaseGraph, now: float) -> void:
	for room: RoomData in graph.nodes.values():
		if room.shaft.is_empty() or not SectionArt.is_working(room) or room.shaft["hp"] <= 0:
			continue
		if LaunchBays.is_antenna(room):
			_draw_waves(ci, room, now)
			continue
		var going := _flight(room, now) > -OPENING
		var k := 0.0
		for cell: Vector2i in room.shaft["cells"]:
			# Le lampade si accendono una dopo l'altra, verso l'uscita
			var blink := 0.35 + 0.65 * float(int(now * (14.0 if going else 2.0) - k) % 4 == 0)
			k += 1.0
			SectionArt.glow_at(ci, Vector2(cell) * CELL + CELL / 2.0, 26, LAMP * SectionArt.GLOW * blink * (1.4 if going else 0.7))
		var climb := _climb(room, now)
		if going and climb < _reach(room) + CLEAR:
			SectionArt.glow_at(ci, axis(room) + Vector2(room.shaft["dir"]) * (climb - 30.0), 40, Color("#ffb870") * 0.5)
