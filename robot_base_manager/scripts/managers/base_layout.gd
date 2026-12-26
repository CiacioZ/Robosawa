# base_layout.gd - Geometria della base nella vista in sezione (GDD §2)
# La base è una griglia di caselle: colonne da sinistra a destra, piani dall'alto (0)
# verso il basso. Le stanze occupano da 1 a 4 caselle su un piano; l'Hangar Verticale
# è alto tre piani e collega le stanze che tocca su ognuno.
# Costruire su caselle non scavate costa uno scavo: poco su un piano già aperto,
# molto per aprire un piano nuovo (la Montagna accentua la differenza).
# Due stanze affiancate sullo stesso piano sono collegate da una porta (passaggio e cavo);
# corridoi, scale e ascensori collegano stanze lontane e creano percorsi alternativi;
# i Tubi Pneumatici (GDD §2.3) portano una persona alla volta tra due stanze qualsiasi.
class_name BaseLayout
extends RefCounted

const GRID_SIZE := Vector2i(16, 8)
## Fortezza Itinerante: griglia fissa e piccola, già tutta disponibile
const FORTEZZA_GRID_SIZE := Vector2i(12, 4)
## Caverna già scavata a inizio partita: basta per la base minima
const START_CAVERN := Rect2i(0, 0, 8, 3)
const DIG_HORIZONTAL := 2        # Leghe per casella su un piano già aperto
const DIG_VERTICAL := 8          # Leghe per casella su un piano nuovo
const CORRIDOR_BASE_COST := 4
const CORRIDOR_CELL_COST := 2
const STAIRS_FLOOR_COST := 10
const ELEVATOR_BASE_COST := 25
const ELEVATOR_FLOOR_COST := 10
## Tecnologia che sblocca gli ascensori
const ELEVATOR_TECH := "ascensori"
## Tecnologia che sblocca i tubi pneumatici
const TUBE_TECH := "tubi_pneumatici"
const TUBE_BASE_COST := 30
const TUBE_CELL_COST := 4        # Leghe per casella di distanza tra le due stanze
const NO_CELL := Vector2i(-1, -1)

const PASSAGE_NAMES := {
	BaseGraph.PORTA: "Porta",
	BaseGraph.CORRIDOIO: "Corridoio",
	BaseGraph.SCALA: "Scala",
	BaseGraph.ASCENSORE: "Ascensore",
	BaseGraph.TUBO: "Tubo pneumatico"
}


static func grid_size(base: int = GameState.base_type) -> Vector2i:
	return FORTEZZA_GRID_SIZE if base == GameData.BaseType.FORTEZZA_ITINERANTE else GRID_SIZE


## Caselle scavate a inizio partita: la caverna iniziale, o tutta la Fortezza.
static func initial_excavation(base: int) -> Dictionary:
	var area := Rect2i(Vector2i.ZERO, grid_size(base)) \
		if base == GameData.BaseType.FORTEZZA_ITINERANTE else START_CAVERN
	var result := {}
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			result[Vector2i(x, y)] = true
	return result


static func in_grid(cell: Vector2i) -> bool:
	var size := grid_size()
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y


## Mappa casella → id della stanza che la occupa.
static func room_cells() -> Dictionary:
	var result := {}
	for id in GameState.base_graph.nodes:
		for c in GameState.base_graph.nodes[id].cells():
			result[c] = id
	return result


## Mappa casella → tipo di collegamento (corridoio, scala, ascensore) che la attraversa.
static func passage_cells() -> Dictionary:
	var result := {}
	for edge in GameState.base_graph.edges:
		if edge["type"] == "corridoio":
			for c in edge.get("cells", []):
				result[c] = edge["kind"]
	return result


static func is_excavated(cell: Vector2i) -> bool:
	return GameState.base_graph.excavated.has(cell)


## Piani che hanno almeno una casella scavata (piano → true).
static func open_floors() -> Dictionary:
	var result := {}
	for c in GameState.base_graph.excavated:
		result[c.y] = true
	return result


## Leghe per scavare le caselle date (quelle già scavate non costano).
## Una casella su un piano che non ha ancora niente di scavato apre un piano nuovo.
static func dig_cost(cells: Array[Vector2i]) -> int:
	var open := open_floors()
	var total := 0
	for c in cells:
		if is_excavated(c):
			continue
		var vertical := not open.has(c.y)
		var cost := DIG_VERTICAL if vertical else DIG_HORIZONTAL
		total += roundi(cost * GameData.dig_multiplier(GameState.base_type, vertical))
	return total


static func excavate(cells: Array) -> void:
	for c in cells:
		GameState.base_graph.excavated[c] = true


## Vero se almeno una casella è scavata o confina con una casella scavata.
static func touches_excavation(cells: Array[Vector2i]) -> bool:
	for c in cells:
		for n in [c, c + Vector2i.LEFT, c + Vector2i.RIGHT, c + Vector2i.UP, c + Vector2i.DOWN]:
			if is_excavated(n):
				return true
	return false


## Perché non si può costruire una stanza del tipo dato in cell ("" se si può).
## Su un piano già aperto si costruisce ovunque (poi un corridoio la collega);
## un piano nuovo si apre solo scavando accanto a uno scavo.
static func placement_error(type: RoomData.RoomType, cell: Vector2i) -> String:
	var cells := RoomData.footprint(type, cell)
	var rooms := room_cells()
	var passages := passage_cells()
	for c in cells:
		if not in_grid(c):
			return "La stanza non entra nella base"
		if rooms.has(c) or passages.has(c):
			return "Lo spazio è occupato"
	var open := open_floors()
	if not touches_excavation(cells) and not cells.any(func(c): return open.has(c.y)):
		return "Piano non ancora scavato: per aprirlo costruisci accanto a uno scavo"
	return ""


## Leghe totali per costruire la stanza in cell: stanza più scavo.
static func placement_cost(type: RoomData.RoomType, cell: Vector2i) -> int:
	return RoomData.BASE_COSTS[type] + dig_cost(RoomData.footprint(type, cell))


static func _right(room: RoomData) -> int:
	return room.position.x + room.get_width() - 1


static func _bottom(room: RoomData) -> int:
	return room.position.y + room.get_height() - 1


static func _share_floor(a: RoomData, b: RoomData) -> bool:
	return a.position.y <= _bottom(b) and b.position.y <= _bottom(a)


## Vero se le due stanze si toccano di fianco su almeno un piano.
static func are_adjacent(a: RoomData, b: RoomData) -> bool:
	return _share_floor(a, b) and (_right(a) + 1 == b.position.x or _right(b) + 1 == a.position.x)


## Stanze affiancate alla stanza data.
static func adjacent_rooms(room_id: int) -> Array[int]:
	var graph: BaseGraph = GameState.base_graph
	var result: Array[int] = []
	var room: RoomData = graph.nodes[room_id]
	for id in graph.nodes:
		if id != room_id and are_adjacent(room, graph.nodes[id]):
			result.append(id)
	return result


## Casella più economica dove costruire una stanza del tipo dato, preferendo quelle
## affiancate a near_id, poi quelle affiancate a una stanza qualsiasi. NO_CELL se non c'è posto.
static func suggest_cell(type: RoomData.RoomType, near_id: int = -1) -> Vector2i:
	var graph: BaseGraph = GameState.base_graph
	var near: RoomData = graph.nodes.get(near_id)
	var best := NO_CELL
	var best_score := INF
	var size := grid_size()
	for y in size.y:
		for x in size.x:
			var cell := Vector2i(x, y)
			if placement_error(type, cell) != "":
				continue
			var score := float(placement_cost(type, cell))
			var probe := RoomData.new()
			probe.type = type
			probe.position = cell
			if near != null and not are_adjacent(probe, near):
				score += 10000.0
			if not graph.nodes.is_empty() and not graph.nodes.values().any(func(r): return are_adjacent(probe, r)):
				score += 20000.0
			if score < best_score:
				best = cell
				best_score = score
	return best


## Progetto di un collegamento costruito a mano tra due stanze.
## Ritorna { error, links: [{ from, to, length, cells, column }], dig: caselle da scavare, cost }:
## scale e ascensori si fermano anche nelle stanze che incontrano lungo la colonna.
static func plan_passage(a_id: int, b_id: int, kind: String) -> Dictionary:
	var plan := { "error": "", "links": [], "dig": [] as Array[Vector2i], "cost": 0 }
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(a_id) or not graph.nodes.has(b_id) or a_id == b_id:
		plan["error"] = "Scegli due stanze diverse"
		return plan
	var a: RoomData = graph.nodes[a_id]
	var b: RoomData = graph.nodes[b_id]
	if kind == BaseGraph.CORRIDOIO:
		_plan_corridor(plan, a, b)
	elif kind == BaseGraph.TUBO:
		_plan_tube(plan, a, b)
	else:
		_plan_vertical(plan, a, b, kind)
	return plan


static func _plan_corridor(plan: Dictionary, a: RoomData, b: RoomData) -> void:
	if are_adjacent(a, b):
		plan["error"] = "Le stanze sono già affiancate"
		return
	if not _share_floor(a, b):
		plan["error"] = "Il corridoio unisce stanze sullo stesso piano: per cambiare piano usa scale o ascensori"
		return
	var left := a if a.position.x < b.position.x else b
	var right := b if left == a else a
	var rooms := room_cells()
	var passages := passage_cells()
	for y in range(maxi(a.position.y, b.position.y), mini(_bottom(a), _bottom(b)) + 1):
		var cells: Array[Vector2i] = []
		var blocked := false
		for x in range(_right(left) + 1, right.position.x):
			var c := Vector2i(x, y)
			if rooms.has(c) or passages.get(c, "") == BaseGraph.CORRIDOIO:
				blocked = true
				break
			cells.append(c)
		if blocked:
			continue
		plan["links"] = [{ "from": a.id, "to": b.id, "length": cells.size(), "cells": cells, "column": -1 }]
		plan["dig"] = cells.filter(func(c): return not is_excavated(c))
		plan["cost"] = CORRIDOR_BASE_COST + CORRIDOR_CELL_COST * cells.size() + dig_cost(cells)
		return
	plan["error"] = "Tra le due stanze c'è un'altra stanza o un corridoio"


## Caselle che separano due stanze: colonne più piani tra i loro bordi più vicini.
static func room_distance(a: RoomData, b: RoomData) -> int:
	var dx := maxi(maxi(a.position.x - _right(b), b.position.x - _right(a)) - 1, 0)
	var dy := maxi(maxi(a.position.y - _bottom(b), b.position.y - _bottom(a)), 0)
	return dx + dy


## Vero se la stanza ha già la bocca di un tubo pneumatico.
static func has_tube(room_id: int) -> bool:
	return GameState.base_graph.edges.any(func(e): return e.get("kind", "") == BaseGraph.TUBO \
		and (e["from"] == room_id or e["to"] == room_id))


## Tubo pneumatico: unisce due stanze qualsiasi passando nella roccia (niente scavo,
## niente caselle occupate). Ogni stanza ha posto per una sola bocca.
static func _plan_tube(plan: Dictionary, a: RoomData, b: RoomData) -> void:
	if not ResearchManager.has(TUBE_TECH):
		plan["error"] = "I tubi pneumatici si sbloccano con la tecnologia Tubi pneumatici"
		return
	for room in [a, b]:
		if has_tube(room.id):
			plan["error"] = "Ogni stanza ha una sola bocca: %s ha già un tubo pneumatico" % \
				RoomData.RoomType.keys()[room.type].capitalize()
			return
	var distance := room_distance(a, b)
	plan["links"] = [{ "from": a.id, "to": b.id, "length": distance, "cells": [] as Array[Vector2i], "column": -1 }]
	plan["cost"] = TUBE_BASE_COST + TUBE_CELL_COST * distance


static func _plan_vertical(plan: Dictionary, a: RoomData, b: RoomData, kind: String) -> void:
	if kind == BaseGraph.ASCENSORE and not ResearchManager.has(ELEVATOR_TECH):
		plan["error"] = "Gli ascensori si sbloccano con la tecnologia Ascensori"
		return
	if _share_floor(a, b):
		plan["error"] = "Le stanze sono sullo stesso piano: usa un corridoio"
		return
	var upper := a if a.position.y < b.position.y else b
	var lower := b if upper == a else a
	var from_x := maxi(upper.position.x, lower.position.x)
	var to_x := mini(_right(upper), _right(lower))
	if from_x > to_x:
		plan["error"] = "Scale e ascensori salgono in verticale: le stanze devono avere almeno una colonna in comune"
		return
	var graph: BaseGraph = GameState.base_graph
	var rooms := room_cells()
	var passages := passage_cells()
	var floors := lower.position.y - _bottom(upper)
	for x in range(from_x, to_x + 1):
		# Fermate lungo la colonna, dall'alto: ogni stanza attraversata è una fermata
		var stops: Array[RoomData] = [upper]
		var shaft: Array[Vector2i] = []
		var blocked := false
		for y in range(_bottom(upper) + 1, lower.position.y):
			var c := Vector2i(x, y)
			if rooms.has(c):
				var stop: RoomData = graph.nodes[rooms[c]]
				if stop != stops.back():
					stops.append(stop)
			elif passages.get(c, BaseGraph.CORRIDOIO) != BaseGraph.CORRIDOIO:
				blocked = true   # c'è già una scala o un ascensore
				break
			else:
				shaft.append(c)
		if blocked:
			continue
		stops.append(lower)
		var links := []
		for i in range(stops.size() - 1):
			var top := stops[i]
			var bottom := stops[i + 1]
			var cells: Array[Vector2i] = []
			for c in shaft:
				if c.y > _bottom(top) and c.y < bottom.position.y:
					cells.append(c)
			links.append({ "from": top.id, "to": bottom.id, "length": bottom.position.y - _bottom(top),
				"cells": cells, "column": x })
		plan["links"] = links
		plan["dig"] = shaft.filter(func(c): return not is_excavated(c))
		var build_cost := STAIRS_FLOOR_COST * floors if kind == BaseGraph.SCALA \
			else ELEVATOR_BASE_COST + ELEVATOR_FLOOR_COST * floors
		plan["cost"] = build_cost + dig_cost(shaft)
		return
	plan["error"] = "La colonna è già occupata da un'altra scala o un ascensore"
