# damage_manager.gd - Gestisce propagazione danni e riparazione
class_name DamageManager
extends Node

const MAX_PROPAGATION_DEPTH := 2
const REPAIR_INTERVAL := 5.0

## Una casella della rete è crollata: non ci si passa finché non è riparata del tutto
signal passage_collapsed(cell: Vector2i)
signal passage_reopened(cell: Vector2i)

var repair_timer: float = 0.0


func _process(delta: float) -> void:
	repair_timer += delta
	if repair_timer >= REPAIR_INTERVAL:
		repair_timer -= REPAIR_INTERVAL
		_tick_repairs()


## Applica danno a una stanza con riduzione da Addetti_Sicurezza (-20% per addetto).
## Poi propaga il danno nel grafo.
func apply_damage_to_room(room_id: int, damage: float) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not graph.nodes.has(room_id):
		return

	# Riduzione danno da Addetti_Sicurezza (Req 9.12)
	var reduced_damage: float = _apply_security_reduction(room_id, damage)

	# Applica danno alla stanza
	var room: RoomData = graph.nodes[room_id]
	room.hp -= int(reduced_damage)
	if room.hp <= 0:
		_destroy_room(room_id)
		return

	# Propaga il danno (Req 9.4-9.7)
	_propagate_damage(room_id, reduced_damage, 0)


## Propagazione ricorsiva del danno nel grafo.
## 50% via corridoi alle stanze, 25% via cavi alle stanze.
## 30% HP corridoi, 40% HP cavi.
## Max profondità 2. Riduzione uscita -15% per Addetto_Sicurezza.
func _propagate_damage(room_id: int, damage: float, depth: int) -> void:
	if depth >= MAX_PROPAGATION_DEPTH:
		return

	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return

	# Riduzione propagazione uscita per Addetti_Sicurezza (Req 9.13)
	var security_count := _count_security_in_room(room_id)
	var propagation_reduction := 1.0 - (0.15 * security_count)
	propagation_reduction = maxf(propagation_reduction, 0.0)

	var edges := graph.get_edges_for_node(room_id)
	for edge in edges:
		var neighbor_id: int = edge["to"] if edge["from"] == room_id else edge["from"]

		if edge["type"] == "corridoio":
			# 30% danno al corridoio (Req 9.6)
			edge["hp"] -= int(damage * 0.30)
			if edge["hp"] <= 0:
				_destroy_edge(edge)
				continue
			# 50% danno alla stanza vicina (Req 9.4)
			if graph.nodes.has(neighbor_id):
				var room_damage: float = damage * 0.50 * propagation_reduction
				var neighbor: RoomData = graph.nodes[neighbor_id]
				neighbor.hp -= int(room_damage)
				if neighbor.hp <= 0:
					_destroy_room(neighbor_id)
				else:
					_propagate_damage(neighbor_id, room_damage, depth + 1)

		elif edge["type"] == "cavo_energia":
			# 40% danno al cavo (Req 9.7)
			edge["hp"] -= int(damage * 0.40)
			if edge["hp"] <= 0:
				_destroy_edge(edge)
				continue
			# 25% danno alla stanza vicina (Req 9.5)
			if graph.nodes.has(neighbor_id):
				var room_damage: float = damage * 0.25 * propagation_reduction
				var neighbor: RoomData = graph.nodes[neighbor_id]
				neighbor.hp -= int(room_damage)
				if neighbor.hp <= 0:
					_destroy_room(neighbor_id)
				else:
					_propagate_damage(neighbor_id, room_damage, depth + 1)

	_spread_in_network(room_id, damage, propagation_reduction, depth)


## Il colpo entra nella rete dalle porte della stanza e si dimezza a ogni casella: più è lungo il
## corridoio, meno ne arriva alle stanze in fondo. Dove una casella crolla si ferma.
func _spread_in_network(room_id: int, damage: float, reduction: float, depth: int) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not graph.nodes.has(room_id):
		return
	var steps := {}
	var queue := graph.doors_of(room_id)
	for cell in queue:
		steps[cell] = 1
	var at_door := {}
	for id: int in graph.nodes:
		if id != room_id:
			for cell in graph.doors_of(id):
				at_door.get_or_add(cell, []).append(id)
	var reached := {}
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var force := damage * pow(BaseGraph.ISOLATION, steps[cell] - 1)
		if force < 2.0:
			continue
		var next := graph.passage_neighbors(cell)
		if damage_passage(cell, int(force * 0.30)):
			continue
		for id: int in at_door.get(cell, []):
			if not reached.has(id):
				reached[id] = force * BaseGraph.ISOLATION * 0.50 * reduction
		for other in next:
			if not steps.has(other):
				steps[other] = steps[cell] + 1
				queue.append(other)
	for id: int in reached:
		if not graph.nodes.has(id):
			continue
		var neighbor: RoomData = graph.nodes[id]
		neighbor.hp -= int(reached[id])
		if neighbor.hp <= 0:
			_destroy_room(id)
		else:
			_propagate_damage(id, reached[id], depth + 1)


## Danneggia una casella della rete. Ritorna true se è crollata.
func damage_passage(cell: Vector2i, amount: int) -> bool:
	var graph: BaseGraph = GameState.base_graph
	if amount <= 0 or not graph.is_open(cell):
		return false
	var p: Dictionary = graph.passages[cell]
	p["hp"] = maxi(p["hp"] - amount, 0)
	if p["hp"] > 0:
		return false
	passage_collapsed.emit(cell)
	GameState.room_changed.emit()
	return true


## Riduzione danno da Addetti_Sicurezza: -20% per addetto (Req 9.12).
func _apply_security_reduction(room_id: int, damage: float) -> float:
	var count := _count_security_in_room(room_id)
	var reduction := 1.0 - (0.20 * count)
	reduction = maxf(reduction, 0.0)
	return damage * reduction


## Conta gli Addetti_Sicurezza assegnati a una stanza.
func _count_security_in_room(room_id: int) -> int:
	var count := 0
	for staff in GameState.staff:
		if staff.assigned_room_id == room_id and staff.role == StaffData.Role.ADDETTO_SICUREZZA:
			count += 1
	return count


## Distrugge un arco dal grafo. Ricalcola rete energetica (cavi) o percorso lancio (corridoi).
func _destroy_edge(edge: Dictionary) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return
	graph.erase_edge(edge)
	GameState.room_changed.emit()


## Distrugge una stanza: rimuove nodo e tutti gli archi collegati.
func _destroy_room(room_id: int) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return

	StaffManager.release_room(room_id)
	graph.remove_room(room_id)
	GameState.room_changed.emit()


## Contrattacco Addetto_Sicurezza: danno al nemico = (vigilanza + reattività) per addetto (Req 9.14).
func security_counterattack(room_id: int) -> float:
	var total_damage := 0.0
	for staff in GameState.staff:
		if staff.assigned_room_id == room_id and staff.role == StaffData.Role.ADDETTO_SICUREZZA:
			var vigilanza: int = staff.stats.get("vigilanza", 0)
			var reattivita: int = staff.stats.get("reattivita", 0)
			total_damage += vigilanza + reattivita
	return total_damage


## Tick riparazioni: Manutentore_Base ripara strutture danneggiate.
## Corridoi/cavi: (riparazione × 2) HP. Stanze: (riparazione × 1.5) HP.
## Libera il manutentore quando la riparazione è completa.
func _tick_repairs() -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return

	for staff in GameState.staff:
		if staff.role != StaffData.Role.MANUTENTORE_BASE:
			continue
		if staff.assigned_room_id == -1:
			continue

		# Il Bioma può rallentare le riparazioni (Sottomarino: corrosione)
		var repair_stat: float = staff.stats.get("riparazione", 0) * GameData.repair_multiplier(GameState.base_type)

		# Controlla se è assegnato a una stanza
		if graph.nodes.has(staff.assigned_room_id):
			var room: RoomData = graph.nodes[staff.assigned_room_id]
			if room.hp < room.max_hp:
				# Stanza: (riparazione × 1.5) HP (Req 9.17)
				room.hp = mini(room.hp + int(repair_stat * 1.5), room.max_hp)
				if room.hp >= room.max_hp and not StaffRules.is_worker(staff, room):
					# Liberazione al completamento (Req 9.18); chi ci lavora resta al suo posto
					room.assigned_staff.erase(staff.id)
					staff.assigned_room_id = -1
					staff.post_room_id = -1
					GameState.staff_changed.emit()
			else:
				_repair_network(int(repair_stat * 2.0))


## Un Manutentore che non ha da fare nella sua stanza rimette a posto la rete: (riparazione × 2) HP
## alla casella messa peggio (Req 9.16). Una casella crollata va prima sgomberata (metà velocità)
## e si riapre tutta insieme.
func _repair_network(points: int) -> void:
	var graph: BaseGraph = GameState.base_graph
	var worst := BaseLayout.NO_CELL
	for cell: Vector2i in graph.passages:
		var p: Dictionary = graph.passages[cell]
		if p["hp"] < p["max_hp"] and (worst == BaseLayout.NO_CELL or p["hp"] < graph.passages[worst]["hp"]):
			worst = cell
	if worst == BaseLayout.NO_CELL or points <= 0:
		return
	var p: Dictionary = graph.passages[worst]
	if p["hp"] > 0:
		p["hp"] = mini(p["hp"] + points, p["max_hp"])
		return
	p["mend"] = p.get("mend", 0) + ceili(points / 2.0)
	if p["mend"] >= p["max_hp"]:
		p.erase("mend")
		p["hp"] = p["max_hp"]
		passage_reopened.emit(worst)
		GameState.room_changed.emit()
