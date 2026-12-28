# power_net.gd - L'impianto elettrico come rete di nodi e collegamenti (2026-12-28)
# Si costruisce da BaseGraph (canaline, scatole, stanze) e serve a due cose: sapere chi è
# collegato a un Generatore e portare i kW dai Generatori alle stanze senza superare quello che
# ogni canalina regge. La corrente sceglie da sola tra le strade che hanno ancora spazio, e se
# serve sposta quella già assegnata (flusso massimo, un consumatore per volta).
#
# Nodi: uno per stanza, più uno per ogni casella dove passano canaline unite tra loro.
# - Generatori e Accumulatori uniscono tutto quello che li tocca, come una grande scatola.
# - Le altre stanze prendono corrente dalle canaline che le attraversano, ma non la passano.
# - Tre canaline sulla stessa casella si uniscono solo con una scatola di derivazione: senza, il
#   tratto dritto prosegue e l'altro resta staccato. Quattro senza scatola sono un incrocio.
class_name PowerNet
extends RefCounted

const EPS := 0.001
const PLENTY := 1e9

## Collegamento i: dal nodo from[i] al nodo to[i]; cap = kW che regge, flow = kW che passano
## (negativi se vanno da to a from); one_way = la stanza prende e basta; key = la canalina
var from := PackedInt32Array()
var to := PackedInt32Array()
var cap := PackedFloat64Array()
var flow := PackedFloat64Array()
var one_way := PackedByteArray()
var key: Array = []

var links: Array[PackedInt32Array] = []   # nodo → collegamenti
var room_node := {}                       # stanza → nodo
var cell_nodes := {}                      # casella → [nodi delle canaline]
var _lanes := {}                          # Vector3i(x, y, verso) → nodo

var _graph: BaseGraph
var _forced := {}                         # scatole da considerare chiuse anche se non lo sono


## as_closed: { casella: true } delle scatole aperte da considerare chiuse, per sapere che cosa
## si riaccenderebbe.
func _init(graph: BaseGraph, as_closed := {}) -> void:
	_graph = graph
	_forced = as_closed
	for id: int in graph.nodes:
		room_node[id] = _add_node()
	for edge in graph.edges:
		if edge["type"] == "cavo_energia" and room_node.has(edge["from"]) and room_node.has(edge["to"]):
			var a: int = edge["from"]
			var b: int = edge["to"]
			# Una stanza accanto a un Generatore riceve e basta: accanto a due non li unisce
			if Wiring.required and Wiring.is_source(graph.nodes[a].type) != Wiring.is_source(graph.nodes[b].type):
				if Wiring.is_source(graph.nodes[b].type):
					a = b
					b = edge["from"]
				_add_link(room_node[a], room_node[b], PLENTY, null, true)
			else:
				_add_link(room_node[a], room_node[b], PLENTY, null)
	if not Wiring.required:
		for id: int in graph.nodes:
			for other: int in graph.network_links(id):
				if other > id:
					_add_link(room_node[id], room_node[other], PLENTY, null)
	if graph.wires.is_empty():
		return
	var rooms := BaseLayout.cells_of(graph)
	for wire: Vector3i in graph.wires:
		if graph.wires[wire]["hp"] <= 0:
			continue
		var ends := Wiring.ends(wire)
		var a := _node_at(ends[0], wire.z, rooms)
		var b := _node_at(ends[1], wire.z, rooms)
		if a != b:
			_add_link(a, b, Wiring.KW[graph.wires[wire]["kind"]], wire)


func _add_node() -> int:
	links.append(PackedInt32Array())
	return links.size() - 1


func _add_link(a: int, b: int, kw: float, wire: Variant, only_in := false) -> void:
	from.append(a)
	to.append(b)
	cap.append(kw)
	flow.append(0.0)
	one_way.append(1 if only_in else 0)
	key.append(wire)
	links[a].append(from.size() - 1)
	links[b].append(from.size() - 1)


## Il nodo della casella per una canalina che ci arriva (direction: 0 orizzontale, 1 verticale).
func _node_at(cell: Vector2i, direction: int, rooms: Dictionary) -> int:
	var id: int = rooms.get(cell, -1)
	var source: bool = id != -1 and Wiring.is_source(_graph.nodes[id].type)
	if _graph.boxes.has(cell) and not Wiring.is_closed(_graph.boxes[cell]) and not _forced.has(cell):
		return _add_node()       # interruttore aperto: la canalina finisce lì, e non alimenta niente
	if source:
		return room_node[id]
	var lane := 0 if _graph.boxes.has(cell) or Wiring.arms(_graph, cell).size() < 3 else direction
	var spot := Vector3i(cell.x, cell.y, lane)
	if not _lanes.has(spot):
		var node := _add_node()
		_lanes[spot] = node
		cell_nodes.get_or_add(cell, []).append(node)
		if id != -1:
			_add_link(node, room_node[id], PLENTY, null, true)
	return _lanes[spot]


# --- Chi è collegato ---

## Nodi raggiungibili da quelli dati, con la distanza in tratti. without: casella di una scatola
## da considerare aperta; need: contano solo le canaline con almeno questi kW liberi.
func reach(starts: Array, without := BaseLayout.NO_CELL, need := 0.0) -> Dictionary:
	var closed := {}
	for node: int in cell_nodes.get(without, []):
		closed[node] = true
	var steps := {}
	var queue: Array[int] = []
	for node: int in starts:
		steps[node] = 0
		queue.append(node)
	var i := 0
	while i < queue.size():
		var node := queue[i]
		i += 1
		for l in links[node]:
			var forward := from[l] == node
			var other := to[l] if forward else from[l]
			if steps.has(other) or closed.has(other) or (one_way[l] and not forward):
				continue
			if need > 0.0 and room_left(l, forward) < need - EPS:
				continue
			steps[other] = steps[node] + (0 if one_way[l] else 1)
			queue.append(other)
	return steps


## kW che possono ancora passare in un collegamento, nel verso dato.
func room_left(l: int, forward: bool) -> float:
	if one_way[l]:
		return PLENTY if forward else flow[l]
	return cap[l] - flow[l] if forward else cap[l] + flow[l]


## I nodi dei Generatori accesi.
func generators() -> Array:
	var result := []
	for id: int in room_node:
		var room: RoomData = _graph.nodes[id]
		if room.type == RoomData.RoomType.GENERATORE and room.is_active:
			result.append(room_node[id])
	return result


## I nodi degli Accumulatori accesi che hanno ancora qualcosa da dare.
func charged_batteries() -> Array:
	var result := []
	for id: int in room_node:
		var room: RoomData = _graph.nodes[id]
		if room.type == RoomData.RoomType.ACCUMULATORE and room.is_active and room.battery_charge > EPS:
			result.append(room_node[id])
	return result


## Stanze che si spengono se la scatola in cell si apre: { id: true }.
func beyond(cell: Vector2i) -> Dictionary:
	var starts := generators()
	var all := reach(starts)
	var left := reach(starts, cell)
	var result := {}
	for id: int in room_node:
		if all.has(room_node[id]) and not left.has(room_node[id]):
			result[id] = true
	return result


## Le stanze che contano su una scatola: quelle che ha oltre o, se la linea a monte è interrotta,
## tutte quelle che le sono ancora attaccate. { id: true }
func branch(cell: Vector2i) -> Dictionary:
	if not cell_nodes.has(cell) or reach(generators()).has(cell_nodes[cell][0]):
		return beyond(cell)
	var near := reach([cell_nodes[cell][0]])
	var result := {}
	for id: int in room_node:
		if near.has(room_node[id]):
			result[id] = true
	return result


## Generatori uniti a questo da una linea senza scatole né altri Generatori in mezzo.
func paired_generators(id: int) -> Array[int]:
	var result: Array[int] = []
	var sources := {}
	for other: int in room_node:
		if Wiring.is_source(_graph.nodes[other].type):
			sources[room_node[other]] = other
	var boxed := {}
	for cell: Vector2i in _graph.boxes:
		for node: int in cell_nodes.get(cell, []):
			boxed[node] = true
	var seen := { room_node[id]: true }
	var queue := [room_node[id]]
	while not queue.is_empty():
		var node: int = queue.pop_back()
		for l in links[node]:
			var other := to[l] if from[l] == node else from[l]
			if seen.has(other) or boxed.has(other) or one_way[l] or key[l] == null:
				continue
			seen[other] = true
			if not sources.has(other):
				queue.append(other)
			elif _graph.nodes[sources[other]].type == RoomData.RoomType.GENERATORE:
				result.append(sources[other])
	return result


# --- Portare i kW ---

func clear_flow() -> void:
	flow.fill(0.0)


## Porta fino a kw dai nodi di sources ({ nodo: kW che può ancora dare }) al nodo dest.
## Ritorna quanti ne sono arrivati; sources viene aggiornato.
func bring(dest: int, kw: float, sources: Dictionary) -> float:
	var brought := 0.0
	while kw - brought > EPS:
		var via := {}            # nodo → collegamento da cui ci si è arrivati (-1 per le sorgenti)
		var queue: Array[int] = []
		for node: int in sources:
			if sources[node] > EPS:
				via[node] = -1
				queue.append(node)
		var i := 0
		while i < queue.size() and not via.has(dest):
			var node := queue[i]
			i += 1
			for l in links[node]:
				var forward := from[l] == node
				var other := to[l] if forward else from[l]
				if not via.has(other) and room_left(l, forward) > EPS:
					via[other] = l
					queue.append(other)
		if not via.has(dest):
			return brought
		# Quanto ci sta lungo la strada trovata, poi lo si fa passare
		var path := PackedInt32Array()
		var amount := kw - brought
		var node := dest
		while via[node] != -1:
			var l: int = via[node]
			path.append(l)
			var forward := to[l] == node
			amount = minf(amount, room_left(l, forward))
			node = from[l] if forward else to[l]
		amount = minf(amount, sources[node])
		sources[node] -= amount
		node = dest
		for l in path:
			var forward := to[l] == node
			flow[l] += amount if forward else -amount
			node = from[l] if forward else to[l]
		brought += amount
	return brought


## Le canaline piene che fermano la corrente verso dest: dividono chi ha ancora kW da chi non ne riceve.
func bottleneck(sources: Dictionary) -> Array:
	var starts := sources.keys().filter(func(n): return sources[n] > EPS)
	var near := reach(starts, BaseLayout.NO_CELL, EPS * 2.0)
	var result := []
	for l in from.size():
		if key[l] != null and near.has(from[l]) != near.has(to[l]) and absf(flow[l]) >= cap[l] - EPS * 3.0:
			result.append(key[l])
	return result
