# wiring.gd - Regole dell'impianto elettrico: canaline e scatole di derivazione (2026-12-28)
# Un livello separato da stanze e corridoi: le canaline vanno da una casella a quella accanto,
# passano dove si vuole (anche nella roccia, che costa di più) e ognuna regge un certo numero di
# kW. Una stanza prende corrente dalle canaline che la attraversano, oppure direttamente dal
# Generatore se gli è affiancata. Per far partire un ramo serve una scatola di derivazione, che
# fa anche da interruttore, dà la priorità alle stanze che ha oltre e può avere un fusibile (nei
# blackout salta lui).
# Qui stanno regole e progetti (cosa si può fare e quanto costa); li realizza BaseManager.
class_name Wiring
extends RefCounted

const CANALINA := "canalina"
const DORSALE := "dorsale"
const NAMES := { CANALINA: "Canalina", DORSALE: "Dorsale" }
## kW che regge: una canalina porta poco più di un Generatore Lv1, una dorsale il triplo
const KW := { CANALINA: 15.0, DORSALE: 45.0 }
## Leghe a tratto (da una casella alla successiva)
const COST := { CANALINA: 2, DORSALE: 5 }
const ROCK_COST := 2             # in più per ogni tratto che passa nella roccia
const BOX_COST := 5
const BOX_FUSE_COST := 15
const BOX_FUSE_RESET_COST := 2
const REFUND := 0.75
const WIRE_HP := 20
## Quanto di un danno alla stanza (o al corridoio) arriva alle canaline che ci passano
const DAMAGE_SHARE := 0.4

enum Priority { BASSA = -1, NORMALE = 0, ALTA = 1 }
const PRIORITY_NAMES := { Priority.BASSA: "bassa", Priority.NORMALE: "normale", Priority.ALTA: "alta" }

## Falso solo nei test nati prima dell'impianto: la corrente passa da porte e corridoi
static var required := true

const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


## La canalina tra due caselle vicine: Vector3i(x, y, 0 orizzontale | 1 verticale) della prima.
static func between(a: Vector2i, b: Vector2i) -> Vector3i:
	var first := a if a.x < b.x or a.y < b.y else b
	return Vector3i(first.x, first.y, 0 if a.y == b.y else 1)


static func ends(wire: Vector3i) -> Array[Vector2i]:
	var a := Vector2i(wire.x, wire.y)
	return [a, a + (Vector2i.RIGHT if wire.z == 0 else Vector2i.DOWN)]


## Le canaline che arrivano in una casella (anche bruciate).
static func arms(graph: BaseGraph, cell: Vector2i) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	for side in SIDES:
		var wire := between(cell, cell + side)
		if graph.wires.has(wire):
			result.append(wire)
	return result


## Generatori e Accumulatori uniscono tutte le canaline che li toccano.
static func is_source(type: RoomData.RoomType) -> bool:
	return type in [RoomData.RoomType.GENERATORE, RoomData.RoomType.ACCUMULATORE]


static func new_box() -> Dictionary:
	return { "on": true, "fuse": false, "blown": false, "priority": Priority.NORMALE }


## La corrente passa: interruttore acceso e fusibile a posto.
static func is_closed(box: Dictionary) -> bool:
	return box["on"] and not box["blown"]


static func _in_rock(wire: Vector3i) -> bool:
	return ends(wire).any(func(c): return not BaseLayout.is_excavated(c))


static func wire_refund(wire: Vector3i) -> float:
	var w: Dictionary = GameState.base_graph.wires.get(wire, {})
	return 0.0 if w.is_empty() else COST[w["kind"]] * REFUND * w["hp"] / w["max_hp"]


## Le caselle da una all'altra senza salti: prima in orizzontale, poi in verticale.
static func steps(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var at := from
	while at.x != to.x:
		at.x += signi(to.x - at.x)
		result.append(at)
	while at.y != to.y:
		at.y += signi(to.y - at.y)
		result.append(at)
	return result


## Progetto di una linea lungo le caselle di path (ognuna accanto alla precedente).
## Ritorna { error, wires: tratti da posare, boxes: scatole che servono, cost }.
static func plan_wire(kind: String, path: Array[Vector2i]) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	var plan := { "error": "", "wires": [] as Array[Vector3i], "boxes": [] as Array[Vector2i], "cost": 0 }
	if path.size() < 2:
		plan["error"] = "Trascina da una casella all'altra"
		return plan
	var cost := 0.0
	for i in range(1, path.size()):
		if not BaseLayout.in_grid(path[i]) or not BaseLayout.in_grid(path[i - 1]):
			plan["error"] = "Fuori dalla base"
			return plan
		var wire := between(path[i - 1], path[i])
		var there: Dictionary = graph.wires.get(wire, {})
		# Una canalina sana non si rifà; una dorsale non torna canalina
		if wire in plan["wires"] or (not there.is_empty() and there["hp"] > 0 and there["kind"] in [kind, DORSALE]):
			continue
		plan["wires"].append(wire)
		cost += COST[kind] - wire_refund(wire) + (ROCK_COST if _in_rock(wire) and there.is_empty() else 0)
	if plan["wires"].is_empty():
		plan["error"] = "Qui c'è già"
		return plan
	plan["boxes"] = _boxes_needed(graph, path, plan["wires"])
	plan["cost"] = maxi(ceili(cost), 0) + BOX_COST * plan["boxes"].size()
	return plan


## Dove la linea nuova si attacca a una che c'è già serve una scatola; se la attraversa dritta no.
static func _boxes_needed(graph: BaseGraph, path: Array[Vector2i], added: Array[Vector3i]) -> Array[Vector2i]:
	var rooms := BaseLayout.room_cells()
	var result: Array[Vector2i] = []
	for cell in path:
		if graph.boxes.has(cell) or cell in result:
			continue
		if rooms.has(cell) and is_source(graph.nodes[rooms[cell]].type):
			continue
		var old := arms(graph, cell).filter(func(w): return w not in added)
		var fresh := added.filter(func(w): return cell in ends(w))
		if fresh.is_empty() or old.size() + fresh.size() < 3:
			continue
		var crossing: bool = old.size() == 2 and fresh.size() == 2 and old[0].z == old[1].z and fresh[0].z == fresh[1].z
		if not crossing:
			result.append(cell)
	return result


## Progetto per togliere: lungo un tracciato le canaline; su una casella sola la scatola, o se non
## c'è le canaline che ci arrivano. Ritorna { wires, boxes, refund }.
static func plan_removal(path: Array[Vector2i]) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	var plan := { "wires": [] as Array[Vector3i], "boxes": [] as Array[Vector2i], "refund": 0 }
	if path.size() == 1:
		if graph.boxes.has(path[0]):
			plan["boxes"].append(path[0])
		else:
			plan["wires"] = arms(graph, path[0])
	for i in range(1, path.size()):
		var wire := between(path[i - 1], path[i])
		if graph.wires.has(wire) and wire not in plan["wires"]:
			plan["wires"].append(wire)
	# Una scatola rimasta senza canaline se ne va con loro
	for cell in path:
		if graph.boxes.has(cell) and cell not in plan["boxes"] and not plan["wires"].is_empty() \
				and arms(graph, cell).all(func(w): return w in plan["wires"]):
			plan["boxes"].append(cell)
	var total := 0.0
	for wire: Vector3i in plan["wires"]:
		total += wire_refund(wire)
	for cell: Vector2i in plan["boxes"]:
		total += box_refund(graph.boxes[cell])
	plan["refund"] = int(total)
	return plan


static func box_refund(box: Dictionary) -> float:
	return (BOX_COST + (BOX_FUSE_COST if box["fuse"] else 0)) * REFUND


## Perché non si può mettere una scatola in cell ("" se si può).
static func box_error(cell: Vector2i) -> String:
	var graph: BaseGraph = GameState.base_graph
	if graph.boxes.has(cell):
		return "Qui c'è già una scatola"
	if arms(graph, cell).is_empty():
		return "La scatola va su una canalina"
	var id: int = BaseLayout.room_cells().get(cell, -1)
	if id != -1 and is_source(graph.nodes[id].type):
		return "Qui non serve: un %s unisce già le canaline che lo toccano" % RoomData.RoomType.keys()[graph.nodes[id].type].capitalize()
	return ""


# --- «Collega»: la linea più economica ---

## Progetto per portare corrente a una stanza: la linea più economica fino a un Generatore o a una
## canalina che abbia ancora abbastanza kW; se nessuna basta, fino alla più vicina.
## net: l'impianto con i flussi di adesso; spare: { nodo di Generatore o Accumulatore: kW che può
## ancora dare }. Un Accumulatore non si attacca in coda a un altro: tutti sulla stessa linea non
## darebbero più di quello che lei regge.
## Ritorna { error, path, kind, wires, boxes, cost, weak: la linea non basta per tutti }.
static func plan_connection(room_id: int, net: PowerNet, spare: Dictionary) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	var plan := { "error": "", "path": [] as Array[Vector2i], "kind": CANALINA, "wires": [], "boxes": [], "cost": 0, "weak": false }
	if not graph.nodes.has(room_id):
		plan["error"] = "Seleziona una stanza da collegare"
		return plan
	var room: RoomData = graph.nodes[room_id]
	var load := room.get_load_kw()
	var generators := net.generators()
	generators.erase(net.room_node[room_id])
	if generators.is_empty():
		plan["error"] = "È l'unico Generatore: sono le altre stanze che si collegano a lui" if is_source(room.type) \
			else "Serve un Generatore acceso a cui collegarla"
		return plan
	if load > KW[CANALINA] or is_source(room.type):
		plan["kind"] = DORSALE
	# Un Accumulatore rimasto solo con la sua ala non conta: bisogna tornare ai Generatori
	var near := net.reach(generators)
	var able := generators if is_source(room.type) else spare.keys().filter(func(n): return near.has(n) and spare[n] >= load - PowerNet.EPS)
	var good := _live_cells(net, net.reach(able, BaseLayout.NO_CELL, maxf(load, PowerNet.EPS)), room_id)
	var live := _live_cells(net, near, room_id)
	if room.type == RoomData.RoomType.ACCUMULATORE:
		var alone := good.duplicate()
		for id: int in graph.nodes:
			if graph.nodes[id].type == RoomData.RoomType.ACCUMULATORE:
				for c: Vector2i in graph.nodes[id].cells():
					alone.erase(c)
		if not alone.is_empty():
			good = alone
	var own := {}
	for c in room.cells():
		own[c] = true
	var path := _cheapest(plan["kind"], own, good, live) if not good.is_empty() else ([] as Array[Vector2i])
	if path.is_empty():
		plan["weak"] = true
		# Già collegata: un'altra linea verso Generatori pieni non servirebbe a niente
		if near.has(net.room_node[room_id]):
			plan["error"] = "Nessun Generatore ha abbastanza kW liberi: ne serve un altro, o uno più potente"
			return plan
		path = _cheapest(plan["kind"], own, live, live)
	if path.is_empty():
		plan["error"] = "Non c'è una strada libera fino all'impianto"
		return plan
	var line := plan_wire(plan["kind"], path)
	plan["path"] = path
	for k in ["error", "wires", "boxes", "cost"]:
		plan[k] = line[k]
	return plan


## Le caselle dove ci si può attaccare: canaline raggiunte e Generatori (o Accumulatori) collegati.
static func _live_cells(net: PowerNet, reached: Dictionary, except: int) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	var result := {}
	for cell: Vector2i in net.cell_nodes:
		if net.cell_nodes[cell].any(func(n): return reached.has(n)):
			result[cell] = true
	for id: int in graph.nodes:
		if id != except and is_source(graph.nodes[id].type) and reached.has(net.room_node[id]):
			for c: Vector2i in graph.nodes[id].cells():
				result[c] = true
	return result


## La strada più economica da una delle caselle own a una di goals. Dove passa una linea viva a cui
## non ci si vuole attaccare (live ma non in goals) si può solo attraversarla dritti. full: tratti da
## non usare, perché sono pieni e non si possono rinforzare.
static func _cheapest(kind: String, own: Dictionary, goals: Dictionary, live: Dictionary, full := {}) -> Array[Vector2i]:
	var graph: BaseGraph = GameState.base_graph
	var rooms := BaseLayout.room_cells()
	var best := {}               # Vector3i(x, y, lato da cui si arriva) → costo
	var prev := {}
	var queue: Array = []        # [costo, stato], ordinata dal più caro al più economico
	for c: Vector2i in own:
		var start := Vector3i(c.x, c.y, -1)
		best[start] = 0.0
		queue.append([0.0, start])
	while not queue.is_empty():
		var top: Array = queue.pop_back()
		var state: Vector3i = top[1]
		if top[0] > best[state]:
			continue
		var cell := Vector2i(state.x, state.y)
		if state.z != -1 and goals.has(cell):
			var path: Array[Vector2i] = [cell]
			while prev.has(state):
				state = prev[state]
				path.append(Vector2i(state.x, state.y))
			path.reverse()
			return path
		var only := -1
		if state.z != -1 and live.has(cell) and not own.has(cell):
			var there := arms(graph, cell)
			if graph.boxes.has(cell) or there.size() != 2 or there[0].z != there[1].z or there[0].z == (0 if state.z < 2 else 1):
				continue         # una scatola, una curva o la stessa direzione: di qui non si passa
			only = state.z
		for d in 4:
			var next := cell + SIDES[d]
			if not BaseLayout.in_grid(next) or own.has(next) or (only != -1 and d != only):
				continue
			var wire := between(cell, next)
			if full.has(wire):
				continue
			var there: Dictionary = graph.wires.get(wire, {})
			var ready: bool = not there.is_empty() and there["hp"] > 0
			if ready and live.has(cell) and live.has(next) and not goals.has(next):
				continue         # lungo una linea piena non serve andare
			var cost: float = top[0] + (0.01 if ready and (kind == CANALINA or there["kind"] == DORSALE) \
				else float(COST[kind] + (ROCK_COST if there.is_empty() and _in_rock(wire) else 0)))
			# Attaccarsi in mezzo a una linea vuole una scatola
			if goals.has(next) and not graph.boxes.has(next) and arms(graph, next).size() > 1 \
					and not (rooms.has(next) and is_source(graph.nodes[rooms[next]].type)):
				cost += BOX_COST
			# A parità di costo, meglio non passare dentro alle altre stanze
			if rooms.has(next) and not goals.has(next):
				cost += 0.1
			var state2 := Vector3i(next.x, next.y, d)
			if cost < best.get(state2, INF):
				best[state2] = cost
				prev[state2] = state
				var at := queue.bsearch_custom([cost, state2], func(a, b): return a[0] > b[0])
				queue.insert(at, [cost, state2])
	return []


# --- Partite salvate prima dell'impianto ---

## Rifà con canaline e scatole i collegamenti che c'erano: chi riceveva corrente da porte e
## corridoi la riceve ancora. I Generatori si uniscono con dorsali, poi si collega ogni stanza.
static func convert_old_base() -> void:
	var graph: BaseGraph = GameState.base_graph
	var before := _old_network(graph)
	graph.edges = graph.edges.filter(func(e): return e["type"] != "cavo_energia" or (
		[e["from"], e["to"]].any(func(id): return graph.nodes.has(id) and graph.nodes[id].type == RoomData.RoomType.GENERATORE) \
		and BaseLayout.are_adjacent(graph.nodes[e["from"]], graph.nodes[e["to"]])))
	var rooms := before.filter(func(id): return not is_source(graph.nodes[id].type))
	# Due giri per le stanze: una linea posata dopo può riempire quella di una stanza di prima
	for id: int in before.filter(func(i): return is_source(graph.nodes[i].type)) + rooms + rooms:
		plug_in(id, before)


## Collega una stanza all'impianto senza pagare, se la corrente non le arriva già tutta. others: le
## stanze che contano (tutte se è vuoto).
static func plug_in(id: int, others := []) -> void:
	var graph: BaseGraph = GameState.base_graph
	if others.is_empty():
		others = graph.nodes.keys()
	var net := graph.power_net()
	var spare := {}
	for other: int in others:
		var room: RoomData = graph.nodes[other]
		if room.type == RoomData.RoomType.GENERATORE and room.is_active:
			spare[net.room_node[other]] = PowerManager.GENERATOR_KW_PER_LEVEL * room.level * 1.5
	net.clear_flow()
	var fed := {}
	for other: int in others:
		if not is_source(graph.nodes[other].type):
			var load: float = graph.nodes[other].get_load_kw()
			fed[other] = net.bring(net.room_node[other], load, spare) >= load - PowerNet.EPS
	var starts := net.generators()
	starts.erase(net.room_node[id])
	# Collegata non basta: la linea deve portarle tutto quello che chiede
	if net.reach(starts).has(net.room_node[id]) and fed.get(id, true):
		return
	var plan := plan_connection(id, net, spare)
	if plan["error"] == "":
		BaseManager.lay_wire(plan["kind"], plan["wires"], plan["boxes"])


## Le stanze che ricevevano corrente con le regole di prima, dalle più vicine ai Generatori.
static func _old_network(graph: BaseGraph) -> Array[int]:
	var result: Array[int] = []
	for id: int in graph.nodes:
		if graph.nodes[id].type == RoomData.RoomType.GENERATORE:
			result.append(id)
	var i := 0
	while i < result.size():
		for other: int in graph.get_neighbors(result[i], "cavo_energia") + graph.network_links(result[i]).keys():
			if other not in result:
				result.append(other)
		i += 1
	return result
