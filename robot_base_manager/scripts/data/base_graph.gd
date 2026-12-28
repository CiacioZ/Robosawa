# base_graph.gd - La base: stanze (nodi), rete di corridoi e scale (caselle), collegamenti diretti (archi)
class_name BaseGraph
extends RefCounted

# La rete (2026-12-28): corridoi, scale e ascensori sono caselle della sezione (passages), e si
# uniscono da soli dove si toccano: di fianco sempre, in verticale solo scala con scala e
# ascensore con ascensore. Una stanza si apre sulle caselle che ha accanto, a sinistra e a
# destra. Ogni casella ha i suoi HP: a zero crolla e non ci si passa finché un Manutentore non
# la riapre.
# L'impianto elettrico è un livello a parte (wires e boxes, regole in Wiring): canaline tra due
# caselle vicine e scatole di derivazione. PowerNet ne ricava chi è collegato e quanti kW passano.
# Gli archi restano per le porte tra stanze affiancate, i tubi pneumatici e, nelle partite
# salvate prima della rete, le scale costruite da stanza a stanza.
#
# Nodo: { id: int, room: RoomData }
# Arco: { from: int, to: int, type: "corridoio"|"cavo_energia", hp: int, max_hp: int,
#         kind: String, length: int, cells: Array[Vector2i], column: int }
# Gli archi "corridoio" sono i passaggi a piedi; "cavo_energia" è l'attacco diretto tra un
# Generatore e la stanza che gli è affiancata.
# kind dice com'è fatto il collegamento nella sezione: porta tra stanze affiancate,
# corridoio sullo stesso piano, scala o ascensore tra piani, tubo pneumatico tra due
# stanze qualsiasi (solo persone: non porta corrente e non occupa caselle). length è il
# numero di caselle (corridoio, tubo) o di piani (scala, ascensore); cells le caselle
# che occupa fuori dalle stanze.

const PORTA := "porta"
const CORRIDOIO := "corridoio"
const SCALA := "scala"
const ASCENSORE := "ascensore"
const TUBO := "tubo"

var nodes: Dictionary = {}  # id -> RoomData
var edges: Array[Dictionary] = []
var next_id: int = 0
## Caselle scavate della sezione (Vector2i → true): solo lì si costruisce senza costo di scavo
var excavated: Dictionary = {}
## La rete: Vector2i → { kind, hp, max_hp } (kind: CORRIDOIO, SCALA o ASCENSORE)
var passages: Dictionary = {}
## Porte blindate e torrette: Vector2i → { kind, hp, max_hp } (regole in Defenses)
var defenses: Dictionary = {}
## Macerie di una stanza demolita: Vector2i → cicli che mancano perché ci si possa costruire
var rubble: Dictionary = {}

## Le canaline: Vector3i(x, y, 0 verso destra | 1 verso il basso) → { kind, hp, max_hp }
var wires: Dictionary = {}
## Le scatole di derivazione: Vector2i → { on, fuse, blown, priority } (Wiring.new_box)
var boxes: Dictionary = {}

const PASSAGE_HP := 30
## Quello che si propaga (danni, acqua, parassiti) si dimezza a ogni casella di corridoio
const ISOLATION := 0.5

var _links := {}                 # stanza → { stanza raggiunta: caselle in mezzo }
var _spread := {}                # come _links, ma le porte blindate chiudono
var _links_stamp := -1
var _net: PowerNet
var _net_stamp := 0

const EDGE_HP := {
	"corridoio": 30,
	"cavo_energia": 20
}


func add_room(room: RoomData) -> int:
	var id := next_id
	room.id = id
	nodes[id] = room
	next_id += 1
	return id


func remove_room(id: int) -> void:
	if not nodes.has(id):
		return
	# Rimuovi tutti gli archi collegati a questo nodo
	var remaining: Array[Dictionary] = []
	for edge in edges:
		if edge["from"] != id and edge["to"] != id:
			remaining.append(edge)
	edges = remaining
	nodes.erase(id)


# --- La rete ---

func add_passage(cell: Vector2i, kind: String) -> void:
	var max_hp := PASSAGE_HP
	if ResearchManager.has("cavi_schermati"):
		max_hp += max_hp / 2
	passages[cell] = { "kind": kind, "hp": max_hp, "max_hp": max_hp }


func add_wire(wire: Vector3i, kind: String) -> void:
	var max_hp := Wiring.WIRE_HP
	if ResearchManager.has("cavi_schermati"):
		max_hp += max_hp / 2
	wires[wire] = { "kind": kind, "hp": max_hp, "max_hp": max_hp }


## L'impianto elettrico di adesso (rifatto solo quando cambia qualcosa).
func power_net() -> PowerNet:
	var parts := []
	for wire: Vector3i in wires:
		if wires[wire]["hp"] > 0:
			parts.append(wire)
			parts.append(wires[wire]["kind"])
	parts.append(wires.size())
	for cell: Vector2i in boxes:
		parts.append(cell)
		parts.append(Wiring.is_closed(boxes[cell]))
	for id: int in nodes:
		var room: RoomData = nodes[id]
		parts.append(id)
		parts.append(room.position)
		parts.append(room.type)
	for edge in edges:
		if edge["type"] == "cavo_energia":
			parts.append(edge["from"])
			parts.append(edge["to"])
	parts.append(_stamp() if not Wiring.required else 0)
	var stamp := parts.hash()
	if _net == null or stamp != _net_stamp:
		_net_stamp = stamp
		_net = PowerNet.new(self)
	return _net


## Ci si passa: c'è una casella della rete e non è crollata.
func is_open(cell: Vector2i) -> bool:
	return passages.has(cell) and passages[cell]["hp"] > 0


## Le caselle della rete unite a cell (tutte aperte).
func passage_neighbors(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not is_open(cell):
		return result
	for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT]:
		if is_open(cell + side):
			result.append(cell + side)
	for side: Vector2i in [Vector2i.UP, Vector2i.DOWN]:
		if climbs(cell, side):
			result.append(cell + side)
	return result


## Da cell si sale (UP) o si scende (DOWN) di un piano: scala con scala, ascensore con ascensore.
func climbs(cell: Vector2i, side: Vector2i) -> bool:
	return is_open(cell) and is_open(cell + side) and passages[cell]["kind"] != CORRIDOIO \
		and passages[cell]["kind"] == passages[cell + side]["kind"]


## Le caselle della rete su cui la stanza si apre (una porta ciascuna).
func doors_of(id: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not nodes.has(id) or passages.is_empty():
		return result
	var room: RoomData = nodes[id]
	for y in range(room.position.y, room.position.y + room.get_height()):
		for x: int in [room.position.x - 1, room.position.x + room.get_width()]:
			if is_open(Vector2i(x, y)):
				result.append(Vector2i(x, y))
	return result


## Le stanze a cui la rete porta senza attraversarne altre: { id: caselle in mezzo }.
func network_links(id: int) -> Dictionary:
	if passages.is_empty():
		return {}
	var stamp := _stamp()
	if stamp != _links_stamp:
		_links_stamp = stamp
		_links = {}
		_spread = {}
	if not _links.has(id):
		_links[id] = _find_links(id)
	return _links[id]


## Le stanze che danni, acqua e parassiti raggiungono lungo la rete: come network_links, ma non
## passano dalle porte blindate.
func spread_links(id: int) -> Dictionary:
	var all := network_links(id)
	if all.is_empty() or defenses.is_empty():
		return all
	if not _spread.has(id):
		_spread[id] = _find_links(id, true)
	return _spread[id]


## Una porta blindata intera chiude questa casella.
func is_sealed(cell: Vector2i) -> bool:
	return Defenses.stands(self, cell, Defenses.DOOR)


## Un numero che cambia quando cambia la forma della base (stanze spostate, caselle nuove o crollate).
func _stamp() -> int:
	var stamp := passages.size() * 7919 + nodes.size()
	for cell: Vector2i in passages:
		var p: Dictionary = passages[cell]
		stamp = (stamp * 31 + cell.x * 64 + cell.y * 2 + (1 if p["hp"] > 0 else 0) + p["kind"].length() * 4096) & 0xffffffffffff
	for cell: Vector2i in defenses:
		if is_sealed(cell):
			stamp = (stamp * 31 + cell.x * 64 + cell.y * 2 + 1) & 0xffffffffffff
	for id: int in nodes:
		var room: RoomData = nodes[id]
		stamp = (stamp * 31 + id * 8192 + room.position.x * 64 + room.position.y * 8 + room.type) & 0xffffffffffff
	return stamp


func _find_links(id: int, sealed := false) -> Dictionary:
	var at_door := {}            # casella → stanze che ci si aprono
	for other: int in nodes:
		if other != id:
			for cell in doors_of(other):
				at_door.get_or_add(cell, []).append(other)
	var result := {}
	var steps := {}
	var queue := doors_of(id)
	for cell in queue:
		steps[cell] = 1
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if sealed and is_sealed(cell):
			continue
		for other: int in at_door.get(cell, []):
			if not result.has(other):
				result[other] = steps[cell]
		for next in passage_neighbors(cell):
			if not steps.has(next):
				steps[next] = steps[cell] + 1
				queue.append(next)
	return result


## Quanto arriva da una stanza all'altra di quello che si propaga: 1 da una porta, metà per
## ogni casella di corridoio in mezzo, 0 se non sono collegate o c'è una porta blindata.
func spread_factor(from: int, to: int) -> float:
	for edge in edges:
		if edge["type"] == "corridoio" and edge.get("kind", PORTA) != TUBO \
				and ((edge["from"] == from and edge["to"] == to) or (edge["from"] == to and edge["to"] == from)):
			return 1.0
	var links := spread_links(from)
	return pow(ISOLATION, links[to]) if links.has(to) else 0.0


## Un ciclo in più per sgomberare le macerie.
func clear_rubble() -> void:
	for cell in rubble.keys():
		rubble[cell] -= 1
		if rubble[cell] <= 0:
			rubble.erase(cell)


## column: per scale e ascensori, la colonna in cui salgono (-1 per gli altri).
func add_edge(from: int, to: int, type: String, kind: String = PORTA, length: int = 0, cells: Array[Vector2i] = [], column: int = -1) -> void:
	var max_hp: int = EDGE_HP.get(type, 30)
	# Tecnologia Cavi schermati: collegamenti più resistenti
	if ResearchManager.has("cavi_schermati"):
		max_hp += max_hp / 2
	var edge := {
		"from": from,
		"to": to,
		"type": type,
		"hp": max_hp,
		"max_hp": max_hp,
		"kind": kind,
		"length": length,
		"cells": cells.duplicate(),
		"column": column
	}
	edges.append(edge)


## Toglie proprio questo arco (tra due stanze possono esserci una scala e un ascensore).
func erase_edge(edge: Dictionary) -> void:
	for i in edges.size():
		if is_same(edges[i], edge):
			edges.remove_at(i)
			return


func remove_edge(from: int, to: int, type: String) -> void:
	var remaining: Array[Dictionary] = []
	for edge in edges:
		if edge["from"] == from and edge["to"] == to and edge["type"] == type:
			continue
		if edge["from"] == to and edge["to"] == from and edge["type"] == type:
			continue
		remaining.append(edge)
	edges = remaining


## Le stanze collegate a questa, da un arco o dalla rete.
## skip_kind: collegamenti da ignorare (es. TUBO per ciò che si propaga solo a piedi).
func get_neighbors(id: int, edge_type: String = "", skip_kind: String = "") -> Array[int]:
	var result: Array[int] = []
	for edge in edges:
		if skip_kind != "" and edge.get("kind", PORTA) == skip_kind:
			continue
		if edge["from"] == id:
			if edge_type == "" or edge["type"] == edge_type:
				var neighbor: int = edge["to"]
				if neighbor not in result:
					result.append(neighbor)
		elif edge["to"] == id:
			if edge_type == "" or edge["type"] == edge_type:
				var neighbor: int = edge["from"]
				if neighbor not in result:
					result.append(neighbor)
	# La corrente non passa dai corridoi (tranne nei test nati prima dell'impianto)
	if edge_type != "cavo_energia" or not Wiring.required:
		for neighbor: int in network_links(id):
			if neighbor not in result:
				result.append(neighbor)
	return result


## C'è un arco (porta, vecchia scala, tubo o cavo) proprio tra queste due stanze.
func has_edge(a: int, b: int, type: String) -> bool:
	return edges.any(func(e): return e["type"] == type and ((e["from"] == a and e["to"] == b) or (e["from"] == b and e["to"] == a)))


## Stanze unite a questa da una porta o da una vecchia scala (non dalla rete né da un tubo).
func linked_rooms(id: int) -> Array[int]:
	var result: Array[int] = []
	for edge in edges:
		if edge["type"] == "corridoio" and edge.get("kind", PORTA) != TUBO and id in [edge["from"], edge["to"]]:
			var other: int = edge["to"] if edge["from"] == id else edge["from"]
			if other not in result:
				result.append(other)
	return result


func get_edges_for_node(id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for edge in edges:
		if edge["from"] == id or edge["to"] == id:
			result.append(edge)
	return result


## Le caselle della rete illuminate: quelle dove si apre una stanza accesa, e tutte quelle unite.
func lit_cells() -> Dictionary:
	var lit := {}
	var queue: Array[Vector2i] = []
	for id: int in nodes:
		if nodes[id].powered:
			for cell in doors_of(id):
				if not lit.has(cell):
					lit[cell] = true
					queue.append(cell)
	while not queue.is_empty():
		for next in passage_neighbors(queue.pop_back()):
			if not lit.has(next):
				lit[next] = true
				queue.append(next)
	return lit


## Generatori accesi, Accumulatori carichi e stanze che ne ricevono la corrente, da vicino o con
## le canaline.
func get_energy_network() -> Array[int]:
	var network: Array[int] = []
	var net := power_net()
	var reached := net.reach(net.generators() + net.charged_batteries())
	for id: int in nodes:
		if reached.has(net.room_node[id]):
			network.append(id)
	return network


func shortest_path(from: int, to: int, edge_type: String = "corridoio") -> Array[int]:
	if from == to:
		return [from]
	if not nodes.has(from) or not nodes.has(to):
		return []

	# BFS per trovare il percorso più breve
	var queue: Array[int] = [from]
	var visited: Dictionary = {}  # nodo -> nodo precedente
	visited[from] = -1

	while queue.size() > 0:
		var current: int = queue.pop_front()
		var neighbors := get_neighbors(current, edge_type)
		for neighbor in neighbors:
			if not visited.has(neighbor):
				visited[neighbor] = current
				if neighbor == to:
					# Ricostruisci il percorso
					var path: Array[int] = []
					var node: int = to
					while node != -1:
						path.insert(0, node)
						node = visited[node]
					return path
				queue.append(neighbor)

	return []  # Nessun percorso trovato


func is_connected_to_energy(room_id: int) -> bool:
	return room_id in get_energy_network()
