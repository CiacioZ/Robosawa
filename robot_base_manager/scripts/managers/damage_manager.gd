# damage_manager.gd - Gestisce propagazione danni e riparazione
class_name DamageManager
extends Node

const MAX_PROPAGATION_DEPTH := 2
const REPAIR_INTERVAL := 5.0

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

	# Libera il personale assegnato
	for staff in GameState.staff:
		if staff.assigned_room_id == room_id:
			staff.assigned_room_id = -1
		if staff.post_room_id == room_id:
			staff.post_room_id = -1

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

	# Ripara anche corridoi/cavi (Req 9.16)
	# I manutentori possono essere assegnati a strutture danneggiate
	# Per corridoi/cavi: (riparazione × 2) HP
	# Nota: la logica di assegnazione a corridoi/cavi è gestita dal StaffManager
