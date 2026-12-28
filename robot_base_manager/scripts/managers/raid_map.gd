# raid_map.gd - Dove si cammina nella base, casella per casella (2026-12-28)
# Serve alle incursioni: intrusi e guardie si muovono nelle caselle della rete e dentro le stanze.
# Dai corridoi si entra nelle stanze di fianco, tra due stanze affiancate si passa dalla porta, e
# dentro una stanza alta (l'Hangar) si sale e si scende. I tubi pneumatici non contano.
class_name RaidMap
extends RefCounted

const UP_COST := 1.5             # salire o scendere di un piano, rispetto a una casella in piano
const ROOM_COST := 1.0           # in più per ogni casella di stanza: gli intrusi preferiscono i corridoi

## casella → caselle dove si può andare
var links := {}
var rooms := {}                  # casella → stanza
var stamp := 0
var _graph: BaseGraph


func _init(graph: BaseGraph) -> void:
	_graph = graph
	rooms = BaseLayout.cells_of(graph)
	stamp = stamp_of(graph)
	for cell: Vector2i in graph.passages:
		if graph.is_open(cell):
			links[cell] = graph.passage_neighbors(cell)
	for cell: Vector2i in rooms:
		var inside: Array[Vector2i] = []
		for side in Wiring.SIDES:
			if rooms.get(cell + side, -1) == rooms[cell]:
				inside.append(cell + side)
		links[cell] = inside
	for id: int in graph.nodes:
		var room: RoomData = graph.nodes[id]
		for door in graph.doors_of(id):
			_join(door, Vector2i(clampi(door.x, room.position.x, room.position.x + room.get_width() - 1), door.y))
	for edge in graph.edges:
		if edge["type"] == "corridoio" and edge.get("kind", BaseGraph.PORTA) != BaseGraph.TUBO \
				and graph.nodes.has(edge["from"]) and graph.nodes.has(edge["to"]):
			_join_rooms(graph.nodes[edge["from"]], graph.nodes[edge["to"]], edge)


static func stamp_of(graph: BaseGraph) -> int:
	return [graph._stamp(), graph.edges.size()].hash()


func _join(a: Vector2i, b: Vector2i) -> void:
	for pair: Array in [[a, b], [b, a]]:
		if not links.has(pair[0]):
			links[pair[0]] = [] as Array[Vector2i]
		if pair[1] not in links[pair[0]]:
			links[pair[0]].append(pair[1])


## La porta tra due stanze affiancate, sul piano più basso che hanno in comune; oppure, nelle
## partite salvate prima della rete, la vecchia scala con le sue caselle.
func _join_rooms(a: RoomData, b: RoomData, edge: Dictionary) -> void:
	if BaseLayout.are_adjacent(a, b):
		var y := mini(a.position.y + a.get_height(), b.position.y + b.get_height()) - 1
		var left := a if a.position.x < b.position.x else b
		var x := left.position.x + left.get_width() - 1
		_join(Vector2i(x, y), Vector2i(x + 1, y))
		return
	var way: Array = edge.get("cells", []).duplicate()
	if way.is_empty():
		var column: int = edge.get("column", -1)
		if column < 0:
			column = maxi(a.position.x, b.position.x)
		way = [Vector2i(column, a.position.y)]
	way.sort_custom(func(p, q): return _far(p, a) < _far(q, a))
	var last := _nearest(way[0], a)
	for cell: Vector2i in way:
		if cell != last:
			_join(last, cell)
		last = cell
	var end := _nearest(last, b)
	if end != last:
		_join(last, end)


static func _nearest(cell: Vector2i, room: RoomData) -> Vector2i:
	return cell.clamp(room.position, room.position + Vector2i(room.get_width() - 1, room.get_height() - 1))


static func _far(cell: Vector2i, room: RoomData) -> int:
	var d := (cell - _nearest(cell, room)).abs()
	return d.x + d.y


## Quanto manca da ogni casella alle mete, in caselle. shut_cost: quanto pesa sfondare una porta
## blindata intera (0 per chi ha le chiavi).
func field(goals: Array, shut_cost := 0.0) -> Dictionary:
	var cost := {}
	var open: Array[Vector2i] = []
	for cell: Vector2i in goals:
		if links.has(cell):
			cost[cell] = 0.0
			open.append(cell)
	while not open.is_empty():
		var best := 0
		for i in range(1, open.size()):
			if cost[open[i]] < cost[open[best]]:
				best = i
		var cell := open[best]
		open.remove_at(best)
		# Si torna indietro dalla meta: chi arriva da next deve entrare in cell
		var enter := _toll(cell, shut_cost)
		for next: Vector2i in links[cell]:
			var total: float = cost[cell] + (1.0 if next.y == cell.y else UP_COST) + enter
			if not cost.has(next):
				open.append(next)
			elif total >= cost[next]:
				continue
			cost[next] = total
	return cost


## Quanto costa in più entrare in una casella, per chi non è di casa.
func _toll(cell: Vector2i, shut_cost: float) -> float:
	if shut_cost <= 0.0:
		return 0.0
	return ROOM_COST if rooms.has(cell) else shut_cost if _graph.is_sealed(cell) else 0.0


## Il passo migliore da cell verso le mete del campo; cell stessa se è già arrivato o non si può.
func step_down(cell: Vector2i, costs: Dictionary, shut_cost := 0.0) -> Vector2i:
	var best := cell
	var best_cost: float = costs.get(cell, INF)
	if best_cost <= 0.0:
		return cell
	best_cost = INF
	for next: Vector2i in links.get(cell, []):
		if costs.has(next):
			var total: float = costs[next] + (1.0 if next.y == cell.y else UP_COST) + _toll(next, shut_cost)
			if total < best_cost:
				best_cost = total
				best = next
	return best


## La strada da cell alle mete del campo (senza la casella di partenza).
func path(cell: Vector2i, costs: Dictionary, shut_cost := 0.0) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var at := cell
	while result.size() < 200:
		var next := step_down(at, costs, shut_cost)
		if next == at:
			break
		result.append(next)
		at = next
	return result


## Da a si vede b: stesso piano, e in mezzo si passa. Le porte blindate intere coprono, a meno che
## through sia vero (torrette e guardie sparano dalle feritoie).
func sees(a: Vector2i, b: Vector2i, through := false) -> bool:
	if a.y != b.y:
		return false
	var at := a
	while at != b:
		var next := at + Vector2i(signi(b.x - at.x), 0)
		if next not in links.get(at, []):
			return false
		if not through and next != b and _graph.is_sealed(next):
			return false
		at = next
	return through or a == b or not _graph.is_sealed(b)


## Il pavimento di una stanza: lì si lavora, e lì si torna.
static func floor_cells(id: int) -> Array:
	var room: RoomData = GameState.base_graph.nodes.get(id)
	if room == null:
		return []
	var floor_y := room.position.y + room.get_height() - 1
	return range(room.get_width()).map(func(x): return Vector2i(room.position.x + x, floor_y))


## Un tratto di strada da cell verso next (caselle vicine). Ritorna false se la strada non c'è più.
static func advance(actor: Dictionary, speed: float, dt: float, map: RaidMap) -> bool:
	if actor["next"] != actor["cell"] and actor["next"] not in map.links.get(actor["cell"], []):
		actor["next"] = actor["cell"]
		actor["t"] = 0.0
		return false
	actor["doing"] = "cammina"
	if actor["next"].x != actor["cell"].x:
		actor["face"] = signi(actor["next"].x - actor["cell"].x)
	actor["t"] += speed * dt / (1.0 if actor["next"].y == actor["cell"].y else UP_COST)
	if actor["t"] >= 1.0:
		actor["cell"] = actor["next"]
		actor["t"] = 0.0
	return true


func room_at(cell: Vector2i) -> int:
	return rooms.get(cell, -1)
