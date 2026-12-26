# base_graph.gd - Grafo della base: nodi (stanze) e archi (corridoi/cavi energia)
class_name BaseGraph
extends RefCounted

# Nodo: { id: int, room: RoomData }
# Arco: { from: int, to: int, type: "corridoio"|"cavo_energia", hp: int, max_hp: int,
#         kind: String, length: int, cells: Array[Vector2i], column: int }
# Gli archi "corridoio" sono i passaggi a piedi, gli archi "cavo_energia" portano la corrente.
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
	return result


func get_edges_for_node(id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for edge in edges:
		if edge["from"] == id or edge["to"] == id:
			result.append(edge)
	return result


func get_energy_network() -> Array[int]:
	# BFS dai generatori via cavi_energia
	var network: Array[int] = []
	var queue: Array[int] = []

	# Trova tutti i generatori attivi come punti di partenza
	for id in nodes:
		var room: RoomData = nodes[id]
		if room.type == RoomData.RoomType.GENERATORE and room.is_active:
			queue.append(id)
			if id not in network:
				network.append(id)

	# BFS attraverso cavi_energia
	while queue.size() > 0:
		var current: int = queue.pop_front()
		var neighbors := get_neighbors(current, "cavo_energia")
		for neighbor in neighbors:
			if neighbor not in network:
				network.append(neighbor)
				queue.append(neighbor)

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


## Percorso più rapido a piedi (passaggi "corridoio"): cost(edge, arrivo) dà i secondi
## per percorrere un arco entrando nella stanza d'arrivo. Ritorna le stanze dalla partenza all'arrivo, vuoto se non c'è percorso.
func fastest_path(from: int, to: int, cost: Callable) -> Array[int]:
	if not nodes.has(from) or not nodes.has(to):
		return []
	var dist := { from: 0.0 }
	var prev := { from: -1 }
	var open: Array[int] = [from]
	var done := {}
	while not open.is_empty():
		var best := 0
		for i in range(1, open.size()):
			if dist[open[i]] < dist[open[best]]:
				best = i
		var current: int = open[best]
		open.remove_at(best)
		if current == to:
			break
		if done.has(current):
			continue
		done[current] = true
		for edge in edges:
			if edge["type"] != "corridoio" or (edge["from"] != current and edge["to"] != current):
				continue
			var next: int = edge["to"] if edge["from"] == current else edge["from"]
			var d: float = dist[current] + cost.call(edge, next)
			if not dist.has(next) or d < dist[next]:
				dist[next] = d
				prev[next] = current
				open.append(next)
	if not prev.has(to):
		return []
	var path: Array[int] = []
	var node: int = to
	while node != -1:
		path.insert(0, node)
		node = prev[node]
	return path


func is_connected_to_energy(room_id: int) -> bool:
	return room_id in get_energy_network()
