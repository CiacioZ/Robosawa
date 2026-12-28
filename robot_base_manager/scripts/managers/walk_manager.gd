# walk_manager.gd - Chi cambia stanza ci va a piedi (2026-12-28)
# Per le regole una persona è nella stanza nuova da subito (StaffData.assigned_room_id): qui si
# decide soltanto che strada fa e dove si vede intanto. Cammina lungo corridoi e porte, sale le
# scale, prende l'ascensore e la scala a pioli dell'Hangar, dal suo posto a quello nuovo. Se a piedi
# non ci si arriva (corridoio crollato, stanza isolata) ricompare di là, come prima.
# Le guardie di ronda e quelle che combattono le muovono PatrolManager e RaidManager.
# Le posizioni sono in pixel d'arte dall'angolo della griglia, i piedi in basso (come SectionArt).
#   GameState.walks: { persona: { at, way: [{ to, by }], face, speed, wait } }, non salvato
class_name WalkManager
extends Node

const FOOT := "piedi"
const STAIRS := "scala"
const LADDER := "pioli"
const LIFT := "ascensore"

const TRIP := 4.0                # secondi in cui si vorrebbe arrivare: chi va lontano si sbriga
const SLOW := 42.0               # pixel al secondo di chi ha poca strada...
const FAST := 125.0              # ...e di chi ne ha tanta, o corre perché c'è un allarme
const PACE := { FOOT: 1.0, STAIRS: 0.85, LADDER: 0.6 }
const LIFT_SPEED := 90.0
const FLOOR := SectionArt.FLOOR_ROW - 1.0
const RAMP := 18.0               # la rampa di una scala, da una parte e dall'altra del centro
const HANGAR_LADDER := 98.0      # dov'è la scala a pioli nel disegno dell'Hangar
const JUMP := 12.0               # chi si sposta di più tra un disegno e l'altro ci va camminando

const OUTSIDE := -2              # una guardia nei corridoi

## Quando è vero la base è altrove (uno scontro): si fermano tutti
var hold := Callable()
## L'orologio del disegno, per sapere dove sta chi è già arrivato
var clock := Callable()
var _map: RaidMap
var _fields := {}                # casella → campo di distanze, finché la base non cambia
var _where := {}                 # persona → stanza in cui era l'ultima volta
var _seen := {}                  # persona → [dove è stata disegnata, se era sdraiata, in che stanza]
var _seats := {}                 # persona → posto che occupa nella sua stanza


func _ready() -> void:
	GameState.walks = {}


func _process(delta: float) -> void:
	if hold.is_valid() and hold.call():
		return
	sync()
	step(minf(delta, 0.25))


## Guarda chi ha cambiato stanza dall'ultima volta e lo fa partire. Si chiama anche prima di
## ogni disegno, così nessuno si vede già arrivato.
func sync() -> void:
	if GameState.base_graph == null:
		return
	var here := {}
	for s: StaffData in GameState.staff:
		here[s.id] = true
		if not _where.has(s.id):
			_where[s.id] = s.assigned_room_id
		elif _where[s.id] != s.assigned_room_id:
			var from: int = _where[s.id]
			_where[s.id] = s.assigned_room_id
			_seats.erase(s.id)
			if not is_guard(s.id):
				_leave(s, from)
	for group: Dictionary in [_where, _seen, _seats, GameState.walks]:
		for id: int in group.keys():
			if not here.has(id):
				group.erase(id)


## La muove un altro: è di ronda, o sta andando contro gli intrusi.
static func is_guard(id: int) -> bool:
	return GameState.patrols.has(id) or GameState.raid.get("guards", {}).has(id)


## La casella in cui si trova chi sta camminando (BaseLayout.NO_CELL se è fermo): da lì parte una
## guardia chiamata mentre andava altrove.
static func cell_of_walker(id: int) -> Vector2i:
	return cell_of(GameState.walks[id]["at"]) if GameState.walks.has(id) else BaseLayout.NO_CELL


static func cell_of(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / SectionArt.CELL.x), floori((at.y - 2.0) / SectionArt.CELL.y))


static func floor_of(row: int) -> float:
	return row * SectionArt.CELL.y + FLOOR


# --- Dove stanno ---

## Le persone di una stanza ai loro posti (vedi SectionPeople.places). Chi ha preso un posto lo
## tiene finché non esce: se un altro va via, chi dorme non cambia letto.
func places(room: RoomData, people: Array, now: float) -> Dictionary:
	var there := SectionPeople.places(room, people, now, _seats)
	for p: Dictionary in there["people"]:
		if p["seat"] >= 0:
			_seats[p["staff"].id] = p["seat"]
	return there


## Il disegno dice dove ha messo una persona. Se è lontana da dov'era un attimo fa ma nella stessa
## stanza (un altro posto, una guardia che rientra) ci va camminando: in quel caso ritorna vero.
func saw(s: StaffData, at: Vector2, lying := false) -> bool:
	var before: Array = _seen.get(s.id, [])
	_seen[s.id] = [at, lying, OUTSIDE if is_guard(s.id) else s.assigned_room_id]
	if before.is_empty() or before[1] or lying or absf(before[0].x - at.x) + absf(before[0].y - at.y) <= JUMP:
		return false
	_refresh_map()
	if is_guard(s.id) or _map.room_at(cell_of(before[0])) != s.assigned_room_id:
		return false
	_seen[s.id] = before
	return _go(s, before[0], at)


func _leave(s: StaffData, from: int) -> void:
	_refresh_map()
	var graph: BaseGraph = GameState.base_graph
	var at := Vector2.INF
	if GameState.walks.has(s.id):
		at = GameState.walks[s.id]["at"]
	elif _seen.has(s.id) and _seen[s.id][2] in [from, OUTSIDE]:
		at = _seen[s.id][0]
	elif graph.nodes.has(from):
		var cells := RaidMap.floor_cells(from)
		at = _middle(cells[s.id % cells.size()])
	GameState.walks.erase(s.id)
	if at == Vector2.INF or not graph.nodes.has(s.assigned_room_id):
		_seen.erase(s.id)
		return
	if not _go(s, at, _place_of(s)):
		_seen.erase(s.id)


## Il posto che avrà nella stanza dove va.
func _place_of(s: StaffData) -> Vector2:
	var room: RoomData = GameState.base_graph.nodes[s.assigned_room_id]
	var people: Array = GameState.staff.filter(func(o): return o.assigned_room_id == room.id and not is_guard(o.id))
	var now: float = clock.call() if clock.is_valid() else 0.0
	for p: Dictionary in places(room, people, now + TRIP)["people"]:
		if p["staff"] == s:
			return Vector2(room.position) * SectionArt.CELL + p["pos"]
	return _middle(RaidMap.floor_cells(room.id)[0])


static func _middle(cell: Vector2i) -> Vector2:
	return Vector2((cell.x + 0.5) * SectionArt.CELL.x, floor_of(cell.y))


# --- La strada ---

## Da un punto a un altro. Ritorna falso se a piedi non si può, o se è già lì.
func _go(s: StaffData, from: Vector2, to: Vector2) -> bool:
	var start := cell_of(from)
	var goal := cell_of(to)
	# Chi era a letto si alza: da qui in poi i piedi stanno per terra
	var at := Vector2(from.x, floor_of(start.y))
	var cells: Array[Vector2i] = []
	if start != goal:
		if not _map.links.has(start) or not _map.links.has(goal):
			return false
		cells = _map.path(start, _field(goal))
		if cells.is_empty() or cells.back() != goal:
			return false
	var way := route(at, start, cells, to)
	var length := 0.0
	var last := at
	for leg: Dictionary in way:
		length += last.distance_to(leg["to"])
		last = leg["to"]
	if length < 4.0:
		return false
	var hurry := WorldManager.is_alarm() and s.role in [StaffData.Role.TECNICO_HANGAR, StaffData.Role.PILOTA]
	GameState.walks[s.id] = { "at": at, "way": way, "face": 1, "speed": FAST if hurry else clampf(length / TRIP, SLOW, FAST),
		"wait": 0.0 if hurry else posmod(s.id * 7, 5) * 0.15 }
	return true


## Le tappe: dritto nei corridoi, da un capo all'altro della rampa sulle scale, in verticale con
## l'ascensore e con la scala a pioli dell'Hangar.
func route(at: Vector2, start: Vector2i, cells: Array[Vector2i], to: Vector2) -> Array[Dictionary]:
	var graph: BaseGraph = GameState.base_graph
	var way: Array[Dictionary] = []
	var here := start
	for next: Vector2i in cells:
		if next.y == here.y:
			_add(way, _middle(next), FOOT)
			here = next
			continue
		var middle := (here.x + 0.5) * SectionArt.CELL.x
		var from := Vector2(middle, floor_of(here.y))
		var end := Vector2(middle, floor_of(next.y))
		var by := LADDER
		var room: RoomData = graph.nodes.get(_map.room_at(here))
		var kinds := [here, next].map(func(c): return graph.passages.get(c, {}).get("kind", ""))
		if kinds == [BaseGraph.SCALA, BaseGraph.SCALA]:
			by = STAIRS
			var up := 1.0 if next.y < here.y else -1.0
			from.x -= RAMP * up
			end.x += RAMP * up
		elif kinds == [BaseGraph.ASCENSORE, BaseGraph.ASCENSORE]:
			by = LIFT
		elif room != null and room.type == RoomData.RoomType.HANGAR:
			from.x = room.position.x * SectionArt.CELL.x + HANGAR_LADDER
			end.x = from.x
		_add(way, from, FOOT)
		_add(way, end, by)
		here = next
	_add(way, Vector2(to.x, floor_of(here.y)), FOOT)
	return way


## Aggiunge una tappa. Due tappe in piano di fila sono una sola, e chi deve prendere una scala non
## passa prima dal centro della casella; in ascensore si va dritti fino al piano giusto.
static func _add(way: Array[Dictionary], to: Vector2, by: String) -> void:
	if not way.is_empty():
		var last: Dictionary = way.back()
		if by == FOOT and last["to"] == to:
			return
		if by == last["by"] and (by == FOOT or (by != STAIRS and last["to"].x == to.x)):
			last["to"] = to
			return
	way.append({ "to": to, "by": by })


func _field(goal: Vector2i) -> Dictionary:
	if not _fields.has(goal):
		_fields[goal] = _map.field([goal])
	return _fields[goal]


func _refresh_map() -> void:
	var stamp := RaidMap.stamp_of(GameState.base_graph)
	if _map == null or _map._graph != GameState.base_graph or _map.stamp != stamp:
		_map = RaidMap.new(GameState.base_graph)
		_fields = {}


# --- In cammino ---

func step(dt: float) -> void:
	for id: int in GameState.walks.keys():
		if is_guard(id):
			GameState.walks.erase(id)
			continue
		var walk: Dictionary = GameState.walks[id]
		walk["wait"] -= dt
		if walk["wait"] > 0.0:
			continue
		var left := dt
		while left > 0.0 and not walk["way"].is_empty():
			var leg: Dictionary = walk["way"][0]
			var speed: float = LIFT_SPEED if leg["by"] == LIFT else walk["speed"] * PACE[leg["by"]]
			var far: float = walk["at"].distance_to(leg["to"])
			if absf(leg["to"].x - walk["at"].x) > 0.5:
				walk["face"] = signi(int(signf(leg["to"].x - walk["at"].x)))
			if far > speed * left:
				walk["at"] = walk["at"].move_toward(leg["to"], speed * left)
				left = 0.0
			else:
				walk["at"] = leg["to"]
				left -= far / speed
				walk["way"].pop_front()
		_seen[id] = [walk["at"], false, _where.get(id, OUTSIDE)]
		if walk["way"].is_empty():
			GameState.walks.erase(id)


## Come si muove adesso: a piedi, sulle scale, in ascensore...
static func moving_by(walk: Dictionary) -> String:
	return walk["way"][0]["by"] if not walk["way"].is_empty() else FOOT


## Dove sono le cabine con qualcuno a bordo: la loro posizione, in pixel d'arte.
static func riders() -> Array:
	return GameState.walks.values().filter(func(w): return w["wait"] <= 0.0 and moving_by(w) == LIFT).map(func(w): return w["at"])
