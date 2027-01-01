# base_layout.gd - Geometria della base nella vista in sezione (GDD §2)
# La base è una griglia di caselle: colonne da sinistra a destra, piani dall'alto (0)
# verso il basso. Le stanze occupano da 1 a 4 caselle su un piano; l'Hangar Verticale
# è alto tre piani e collega le stanze che tocca su ognuno.
# Costruire su caselle non scavate costa uno scavo: poco su un piano già aperto,
# molto per aprire un piano nuovo (la Montagna accentua la differenza).
# Due stanze affiancate sullo stesso piano sono collegate da una porta (passaggio e cavo).
# Corridoi, scale e ascensori sono caselle che si disegnano sulla mappa e formano una rete
# (BaseGraph.passages): si uniscono da soli dove si toccano, e le stanze si aprono sui lati.
# I Tubi Pneumatici (GDD §2.3) portano una persona alla volta tra due stanze qualsiasi.
class_name BaseLayout
extends RefCounted

const GRID_SIZE := Vector2i(16, 8)
## Fortezza Itinerante: griglia fissa e piccola, già tutta disponibile
const FORTEZZA_GRID_SIZE := Vector2i(14, 6)
## Caverna già scavata a inizio partita: basta per la base minima
const START_CAVERN := Rect2i(0, 0, 8, 3)
const DIG_HORIZONTAL := 2        # Leghe per casella su un piano già aperto
const DIG_VERTICAL := 8          # Leghe per casella su un piano nuovo
## Leghe per casella della rete. Una scala tra due piani sono due caselle: un pianerottolo per piano
const PASSAGE_COST := { BaseGraph.CORRIDOIO: 2, BaseGraph.SCALA: 5, BaseGraph.ASCENSORE: 15 }
const PASSAGE_REFUND := 0.75     # quanto si recupera togliendo una casella della rete
const RUBBLE_PASSAGE_COST := 4   # Leghe in più per farsi strada tra le macerie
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
const PASSAGE_PLURALS := {
	BaseGraph.PORTA: "Porte",
	BaseGraph.CORRIDOIO: "Corridoi",
	BaseGraph.SCALA: "Scale",
	BaseGraph.ASCENSORE: "Ascensori",
	BaseGraph.TUBO: "Tubi pneumatici"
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
	return cells_of(GameState.base_graph)


static func cells_of(graph: BaseGraph) -> Dictionary:
	var result := {}
	for id in graph.nodes:
		for c in graph.nodes[id].cells():
			result[c] = id
	return result


## Mappa casella → tipo di collegamento (corridoio, scala, ascensore) che la occupa.
static func passage_cells() -> Dictionary:
	var result := old_shafts()
	for c: Vector2i in GameState.base_graph.passages:
		result[c] = GameState.base_graph.passages[c]["kind"]
	return result


## Le caselle delle scale da stanza a stanza, che restano solo nelle partite salvate prima della rete.
static func old_shafts() -> Dictionary:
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
## un piano nuovo si apre solo scavando accanto a uno scavo. Un corridoio non blocca: la
## stanza prende il suo posto.
static func placement_error(type: RoomData.RoomType, cell: Vector2i) -> String:
	if type == RoomData.RoomType.HANGAR_SUPPORTO and SupportShip.hangar() != null:
		return "La navicella di supporto è una sola: ha già il suo hangar"
	if type == RoomData.RoomType.ARMERIA and Armory.room() != null:
		return "Di Armeria ne basta una: costruisce un'arma alla volta"
	if type == RoomData.RoomType.MAGAZZINO and SpareParts.room() != null:
		return "Di Magazzino ne basta uno: per più ricambi potenzialo"
	if type == RoomData.RoomType.CELLA and Prison.room() != null:
		return "Di Cella ne basta una: per più prigionieri potenziala"
	if type == RoomData.RoomType.SALA_TRASMISSIONI and LiveShow.room() != null:
		return "Di Sala Trasmissioni ne basta una"
	if type == FinalProject.SITE_TYPE and FinalProject.site_error() != "":
		return FinalProject.site_error()
	var error := space_error(type, cell)
	if error == "" and LaunchBays.has_shaft(type):
		error = LaunchBays.plan_shaft(type, cell)["error"]
	return error


## Come placement_error, senza guardare dove passerebbe il pozzo di lancio (o l'antenna).
static func space_error(type: RoomData.RoomType, cell: Vector2i) -> String:
	var cells := RoomData.footprint(type, cell)
	var rooms := room_cells()
	var shafts := old_shafts()
	var wells := LaunchBays.shaft_cells()
	var graph: BaseGraph = GameState.base_graph
	if RaidManager.inside() and cells.any(func(c): return graph.passages.has(c)):
		return RaidManager.NO_WORKS
	for c in cells:
		if not in_grid(c):
			return "La stanza non entra nella base"
		if rooms.has(c) or shafts.has(c):
			return "Lo spazio è occupato"
		if wells.has(c):
			return "Qui passa %s: ci si può mettere solo un corridoio" % ("l'antenna della Sala Trasmissioni" if LaunchBays.is_antenna(graph.nodes[wells[c]]) else "il pozzo di lancio di un hangar")
		if graph.passages.has(c) and graph.passages[c]["kind"] != BaseGraph.CORRIDOIO:
			return "C'è %s di mezzo: prima si toglie, poi si costruisce" % ("una scala" if graph.passages[c]["kind"] == BaseGraph.SCALA else "un ascensore")
		if graph.passages.has(c) and not graph.is_open(c):
			return "Il corridoio qui è crollato: aspetta un Manutentore, oppure toglilo"
		if graph.rubble.has(c):
			return "Macerie: si costruisce tra %d s" % rubble_seconds(cells)
	var open := open_floors()
	if not touches_excavation(cells) and not cells.any(func(c): return open.has(c.y)):
		return "Piano non ancora scavato: per aprirlo costruisci accanto a uno scavo"
	return ""


## Secondi perché tutte le caselle date siano libere dalle macerie.
static func rubble_seconds(cells: Array[Vector2i]) -> int:
	var cycles := 0
	for c in cells:
		cycles = maxi(cycles, GameState.base_graph.rubble.get(c, 0))
	return int(cycles * ResourceManager.BASE_PRODUCTION_INTERVAL)


## Leghe totali per costruire la stanza in cell: stanza più scavo (anche del pozzo o dell'antenna), meno
## quello che si recupera dai corridoi che toglie di mezzo.
static func placement_cost(type: RoomData.RoomType, cell: Vector2i) -> int:
	return RoomData.BASE_COSTS[type] + dig_cost(site(type, cell)) - passage_refund(RoomData.footprint(type, cell))


## Le caselle da scavare per costruirla: le sue e, se ce l'ha, quelle del pozzo di lancio o dell'antenna.
static func site(type: RoomData.RoomType, cell: Vector2i) -> Array[Vector2i]:
	var cells := RoomData.footprint(type, cell)
	if LaunchBays.has_shaft(type):
		cells.append_array(LaunchBays.plan_shaft(type, cell)["cells"])
	return cells


## Leghe che si recuperano togliendo le caselle della rete tra quelle date (danneggiate valgono meno).
static func passage_refund(cells: Array[Vector2i]) -> int:
	var total := 0.0
	for c in cells:
		var p: Dictionary = GameState.base_graph.passages.get(c, {})
		if not p.is_empty():
			total += PASSAGE_COST[p["kind"]] * PASSAGE_REFUND * p["hp"] / p["max_hp"] + Defenses.refund(c)
	return int(total)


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


## Vero se una stanza del tipo dato, messa in cell, si aprirebbe su un corridoio o una scala.
static func touches_network(type: RoomData.RoomType, cell: Vector2i) -> bool:
	for y in RoomData.height_of(type):
		if GameState.base_graph.is_open(cell + Vector2i(-1, y)) or GameState.base_graph.is_open(cell + Vector2i(RoomData.width_of(type), y)):
			return true
	return false


## Casella più economica dove costruire una stanza del tipo dato, preferendo quelle affiancate
## a near_id, poi quelle collegate a una stanza o alla rete. NO_CELL se non c'è posto.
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
			# Meglio non mangiarsi un corridoio che serve a qualcuno
			for c in RoomData.footprint(type, cell):
				if graph.passages.has(c):
					score += 15000.0
			var probe := RoomData.new()
			probe.type = type
			probe.position = cell
			if near != null and not are_adjacent(probe, near):
				score += 10000.0
			if not graph.nodes.is_empty() and not touches_network(type, cell) \
					and not graph.nodes.values().any(func(r): return are_adjacent(probe, r)):
				score += 20000.0
			if score < best_score:
				best = cell
				best_score = score
	return best


## Le caselle dritte da una all'altra: in orizzontale per il corridoio, in verticale per scale e
## ascensori. Conta solo la direzione giusta, così il disegno a mano può sbandare un po'.
static func line(kind: String, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var end := Vector2i(to.x, from.y) if kind == BaseGraph.CORRIDOIO else Vector2i(from.x, to.y)
	var step := (end - from).sign()
	var cells: Array[Vector2i] = [from]
	while cells.back() != end:
		cells.append(cells.back() + step)
	return cells


## Progetto di un tratto di rete. Ritorna { error, line: tutte le caselle, cells: quelle da
## costruire, cost }. Un corridoio che comincia o finisce dentro una stanza parte dalla sua porta;
## una scala sopra un corridoio ne diventa la biforcazione.
static func plan_line(kind: String, from: Vector2i, to: Vector2i) -> Dictionary:
	var plan := { "error": "", "line": [] as Array[Vector2i], "cells": [] as Array[Vector2i], "cost": 0 }
	if RaidManager.inside():
		plan["error"] = RaidManager.NO_WORKS
		return plan
	if kind == BaseGraph.ASCENSORE and not ResearchManager.has(ELEVATOR_TECH):
		plan["error"] = "Gli ascensori si sbloccano con la tecnologia Ascensori"
		return plan
	var graph: BaseGraph = GameState.base_graph
	var rooms := room_cells()
	var shafts := old_shafts()
	var wells := LaunchBays.shaft_cells()
	var cells := line(kind, from, to)
	if kind == BaseGraph.CORRIDOIO:
		while not cells.is_empty() and rooms.has(cells.front()):
			cells.pop_front()
		while not cells.is_empty() and rooms.has(cells.back()):
			cells.pop_back()
	plan["line"] = cells
	if cells.is_empty():
		plan["error"] = "Qui c'è una stanza: il corridoio parte da una casella accanto"
		return plan
	var build: Array[Vector2i] = []
	for c in cells:
		if not in_grid(c):
			plan["error"] = "Fuori dalla base"
		elif rooms.has(c):
			plan["error"] = "In mezzo c'è una stanza" if kind == BaseGraph.CORRIDOIO \
				else "Le scale passano accanto alle stanze, non dentro: scegli una colonna libera"
		elif shafts.has(c):
			plan["error"] = "Qui passa già una vecchia scala"
		else:
			plan["error"] = LaunchBays.passage_error(c, kind, wells)
		if plan["error"] != "":
			return plan
		var there: String = graph.passages.get(c, {}).get("kind", "")
		if there == kind or (kind == BaseGraph.CORRIDOIO and there != ""):
			continue             # c'è già: il tratto nuovo ci si attacca
		build.append(c)
	if build.is_empty():
		plan["error"] = "Qui c'è già"
		return plan
	var open := open_floors()
	if not touches_excavation(cells) and not cells.any(func(c): return open.has(c.y)):
		plan["error"] = "Piano non ancora scavato: parti da una casella accanto a uno scavo"
		return plan
	plan["cells"] = build
	plan["cost"] = PASSAGE_COST[kind] * build.size() + dig_cost(build) - passage_refund(build)
	for c in build:
		if graph.rubble.has(c) or (graph.passages.has(c) and not graph.is_open(c)):
			plan["cost"] += RUBBLE_PASSAGE_COST
	return plan


## Le caselle della rete tra from e to che si possono togliere, in linea retta. Dove c'è una difesa
## si toglie prima quella, e il corridoio resta.
static func removable(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var kind := BaseGraph.CORRIDOIO if absi(to.x - from.x) >= absi(to.y - from.y) else BaseGraph.SCALA
	var result: Array[Vector2i] = []
	for c in line(kind, from, to):
		if GameState.base_graph.passages.has(c):
			result.append(c)
	return result


## Progetto di un tubo pneumatico tra due stanze: { error, length, cost }.
static func plan_tube(a_id: int, b_id: int) -> Dictionary:
	var plan := { "error": "", "length": 0, "cost": 0 }
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(a_id) or not graph.nodes.has(b_id) or a_id == b_id:
		plan["error"] = "Scegli due stanze diverse"
		return plan
	if not ResearchManager.has(TUBE_TECH):
		plan["error"] = "I tubi pneumatici si sbloccano con la tecnologia Tubi pneumatici"
		return plan
	for id in [a_id, b_id]:
		if has_tube(id):
			plan["error"] = "Ogni stanza ha una sola bocca: %s ha già un tubo pneumatico" % \
				RoomData.RoomType.keys()[graph.nodes[id].type].capitalize()
			return plan
	plan["length"] = room_distance(graph.nodes[a_id], graph.nodes[b_id])
	plan["cost"] = TUBE_BASE_COST + TUBE_CELL_COST * plan["length"]
	return plan


## Caselle che separano due stanze: colonne più piani tra i loro bordi più vicini.
static func room_distance(a: RoomData, b: RoomData) -> int:
	var dx := maxi(maxi(a.position.x - _right(b), b.position.x - _right(a)) - 1, 0)
	var dy := maxi(maxi(a.position.y - _bottom(b), b.position.y - _bottom(a)), 0)
	return dx + dy


## Vero se la stanza ha già la bocca di un tubo pneumatico.
static func has_tube(room_id: int) -> bool:
	return GameState.base_graph.edges.any(func(e): return e.get("kind", "") == BaseGraph.TUBO \
		and (e["from"] == room_id or e["to"] == room_id))
