# damage_manager.gd - Gestisce propagazione danni e riparazione
class_name DamageManager
extends Node

const MAX_PROPAGATION_DEPTH := 2
const REPAIR_INTERVAL := 5.0
## Con gli orari un Manutentore ripara mezza giornata: mentre è di turno va più in fretta
const SHIFT_PACE := 1.7
## Aggiunto alla causa per le stanze che il colpo raggiunge passando da un'altra
const ECHO := " (di riflesso)"

## Una casella della rete è crollata: non ci si passa finché non è riparata del tutto
signal passage_collapsed(cell: Vector2i)
signal passage_reopened(cell: Vector2i)
## Una canalina è bruciata: non passa più corrente finché non è riparata o rifatta
signal wire_burned(wire: Vector3i)
## Una porta blindata o una torretta è andata fuori uso (cell, kind)
signal defense_broken(cell: Vector2i, kind: String)
## Una stanza è andata distrutta
signal room_destroyed(room: RoomData)
## Era la Cella, e c'era qualcuno dentro: nella confusione è scappato
signal prisoners_lost(count: int)
## Il pozzo di lancio di un hangar (o l'antenna della Sala trasmissioni) è crollato, o è di nuovo a posto
signal shaft_collapsed(room: RoomData)
signal shaft_reopened(room: RoomData)

var repair_timer: float = 0.0
var _echo := ""
var _origin := -1       # la stanza colpita: il suo stesso colpo non le torna indietro


func _process(delta: float) -> void:
	repair_timer += delta
	if repair_timer >= REPAIR_INTERVAL:
		repair_timer -= REPAIR_INTERVAL
		_tick_repairs()


## Applica danno a una stanza con riduzione da Addetti_Sicurezza (-20% per addetto).
## Poi propaga il danno nel grafo. La causa resta scritta sulla stanza finché non è riparata.
func apply_damage_to_room(room_id: int, damage: float, cause := "colpo") -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not graph.nodes.has(room_id):
		return

	# Riduzione danno da Addetti_Sicurezza (Req 9.12)
	var reduced_damage: float = _apply_security_reduction(room_id, damage)

	# Applica danno alla stanza
	var room: RoomData = graph.nodes[room_id]
	room.take_damage(int(reduced_damage), cause)
	_echo = cause if cause.ends_with(ECHO) else cause + ECHO
	_origin = room_id
	_damage_wires(room.cells(), reduced_damage)
	_damage_shafts(room, reduced_damage)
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
			if graph.nodes.has(neighbor_id) and neighbor_id != _origin:
				var room_damage: float = damage * 0.50 * propagation_reduction
				var neighbor: RoomData = graph.nodes[neighbor_id]
				neighbor.take_damage(int(room_damage), _echo)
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
			if graph.nodes.has(neighbor_id) and neighbor_id != _origin:
				var room_damage: float = damage * 0.25 * propagation_reduction
				var neighbor: RoomData = graph.nodes[neighbor_id]
				neighbor.take_damage(int(room_damage), _echo)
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
		if id != room_id and id != _origin:
			for cell in graph.doors_of(id):
				at_door.get_or_add(cell, []).append(id)
	var reached := {}
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var force := damage * pow(BaseGraph.ISOLATION, steps[cell] - 1)
		if force < 2.0:
			continue
		if graph.is_sealed(cell):
			damage_defense(cell, int(force * Defenses.DOOR_SHARE))
			continue             # la porta blindata lo ferma qui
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
		neighbor.take_damage(int(reached[id]), _echo)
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
		_damage_wires([cell], amount)
		return false
	_damage_wires([cell], 1000)     # il crollo trancia anche le canaline
	damage_defense(cell, 1000)
	passage_collapsed.emit(cell)
	GameState.room_changed.emit()
	return true


## Danneggia la porta blindata o la torretta in quella casella. Ritorna true se si è rotta adesso.
func damage_defense(cell: Vector2i, amount: int) -> bool:
	var d: Dictionary = GameState.base_graph.defenses.get(cell, {})
	if d.is_empty() or d["hp"] <= 0 or amount <= 0:
		return false
	d["hp"] = maxi(d["hp"] - amount, 0)
	if d["hp"] > 0:
		return false
	defense_broken.emit(cell, d["kind"])
	GameState.room_changed.emit()
	return true


## Un colpo a una stanza arriva anche al suo pozzo di lancio, se è un hangar, e a quelli che le
## passano accanto: più il pozzo è lungo, più è esposto.
func _damage_shafts(hit: RoomData, damage: float) -> void:
	var around := {}
	for cell in hit.cells():
		for side in Wiring.SIDES:
			around[cell + side] = true
	for room: RoomData in GameState.base_graph.nodes.values():
		if room.shaft.is_empty():
			continue
		if room == hit:
			damage_shaft(room, int(damage * LaunchBays.HIT_SHARE))
		elif room.shaft["cells"].any(func(c): return around.has(c)):
			damage_shaft(room, int(damage * LaunchBays.NEAR_SHARE))


## Danneggia il pozzo di un hangar. Ritorna true se è crollato adesso.
func damage_shaft(room: RoomData, amount: int) -> bool:
	if room.shaft.is_empty() or room.shaft["hp"] <= 0 or amount <= 0:
		return false
	room.shaft["hp"] = maxi(room.shaft["hp"] - amount, 0)
	if room.shaft["hp"] > 0:
		return false
	shaft_collapsed.emit(room)
	GameState.room_changed.emit()
	return true


## Le canaline che passano da quelle caselle prendono una parte del colpo.
func _damage_wires(cells: Array, damage: float) -> void:
	var graph: BaseGraph = GameState.base_graph
	var hit := {}
	for cell: Vector2i in cells:
		for wire in Wiring.arms(graph, cell):
			hit[wire] = true
	for wire: Vector3i in hit:
		var w: Dictionary = graph.wires[wire]
		if w["hp"] > 0:
			w["hp"] = maxi(w["hp"] - int(damage * Wiring.DAMAGE_SHARE), 0)
			if w["hp"] <= 0:
				wire_burned.emit(wire)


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

	var room: RoomData = graph.nodes.get(room_id)
	StaffManager.release_room(room_id)
	graph.remove_room(room_id)
	if room != null:
		if room.type == RoomData.RoomType.MAGAZZINO:
			SpareParts.lose_all()
		elif room.type == RoomData.RoomType.CELLA:
			var gone := Prison.lose_all()
			if gone > 0:
				prisoners_lost.emit(gone)
		room_destroyed.emit(room)
	GameState.room_changed.emit()


## Un ricambio del Magazzino rimette a posto una stanza in un attimo: gli HP, il pozzo se è un hangar, e
## via anche l'acqua che era entrata.
func fix_with_part(room: RoomData) -> bool:
	if SpareParts.fix_error(room) != "":
		return false
	SpareParts.take(1)
	var collapsed := LaunchBays.is_broken(room)
	room.repair(room.max_hp)
	room.breached = false
	room.flooded = false
	if not room.shaft.is_empty():
		room.shaft["hp"] = room.shaft["max_hp"]
		room.shaft.erase("mend")
	for s: StaffData in GameState.staff:      # chi era stato mandato lì a ripararla ha finito
		if s.role == StaffData.Role.MANUTENTORE_BASE and s.post_room_id == room.id and not StaffRules.is_worker(s, room):
			room.assigned_staff.erase(s.id)
			s.assigned_room_id = -1 if s.assigned_room_id == room.id else s.assigned_room_id
			s.post_room_id = -1
	if collapsed:
		shaft_reopened.emit(room)
	GameState.staff_changed.emit()
	GameState.room_changed.emit()
	return true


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
		# Chi dorme o si svaga non ripara (a meno che non ce l'abbiano mandato apposta)
		if staff.assigned_room_id == -1 or (staff.on_break != ShiftManager.Break.NONE and not staff.by_hand):
			continue

		# Il Bioma può rallentare le riparazioni (Sottomarino: corrosione)
		var repair_stat: float = staff.stats.get("riparazione", 0) * GameData.repair_multiplier(GameState.base_type)
		if Schedule.enforced:
			repair_stat *= SHIFT_PACE

		# Controlla se è assegnato a una stanza
		if graph.nodes.has(staff.assigned_room_id):
			var room: RoomData = graph.nodes[staff.assigned_room_id]
			if room.hp < room.max_hp:
				# Stanza: (riparazione × 1.5) HP (Req 9.17)
				room.repair(int(repair_stat * 1.5))
				if room.hp >= room.max_hp and not StaffRules.is_worker(staff, room):
					# Liberazione al completamento (Req 9.18); chi ci lavora resta al suo posto
					room.assigned_staff.erase(staff.id)
					staff.assigned_room_id = -1
					staff.post_room_id = -1
					GameState.staff_changed.emit()
			else:
				_repair_elsewhere(repair_stat)


## Un Manutentore che non ha da fare nella sua stanza guarda in giro: prima corridoi crollati e
## canaline bruciate, poi la stanza messa peggio (a un sesto della velocità di chi ci è assegnato),
## poi il resto della rete. Le stanze allagate o squarciate vogliono qualcuno sul posto.
func _repair_elsewhere(repair_stat: float) -> void:
	var graph: BaseGraph = GameState.base_graph
	var broken: bool = graph.passages.values().any(func(p): return p["hp"] <= 0) or graph.wires.values().any(func(w): return w["hp"] <= 0) \
		or graph.nodes.values().any(func(r): return LaunchBays.is_broken(r))
	var worst: RoomData = null
	for room: RoomData in graph.nodes.values():
		if room.hp < room.max_hp and not room.flooded and not room.breached and (worst == null or room.hp < worst.hp):
			worst = room
	if broken or worst == null:
		_repair_network(int(repair_stat * 2.0))
	else:
		worst.repair(maxi(int(repair_stat * 0.25), 1))


## Un Manutentore che non ha da fare nella sua stanza rimette a posto corridoi e canaline:
## (riparazione × 2) HP al pezzo messo peggio (Req 9.16), porte blindate e torrette comprese (ma non
## con gli intrusi in giro). Una casella crollata va prima sgomberata
## (metà velocità) e si riapre tutta insieme; una canalina bruciata torna a funzionare subito.
func _repair_network(points: int) -> void:
	var graph: BaseGraph = GameState.base_graph
	var worst: Dictionary = {}
	var where: Variant = null
	var groups := [_shafts(), graph.passages, graph.wires]
	if not RaidManager.inside():
		groups.append(graph.defenses)
	for group: Dictionary in groups:
		for spot: Variant in group:
			var piece: Dictionary = group[spot]
			if piece["hp"] < piece["max_hp"] and (worst.is_empty() or piece["hp"] < worst["hp"]):
				worst = piece
				where = spot
	if worst.is_empty() or points <= 0:
		return
	if where is RoomData:            # un pozzo è lungo e scomodo: ci vuole il doppio
		points = ceili(points / 2.0)
	if worst["hp"] > 0 or where is Vector3i or (where is Vector2i and worst["kind"] in Defenses.NAMES):
		var burned: bool = worst["hp"] <= 0
		worst["hp"] = mini(worst["hp"] + points, worst["max_hp"])
		if burned:
			GameState.room_changed.emit()
		return
	worst["mend"] = worst.get("mend", 0) + ceili(points / 2.0)
	if worst["mend"] >= worst["max_hp"]:
		worst.erase("mend")
		worst["hp"] = worst["max_hp"]
		if where is RoomData:
			shaft_reopened.emit(where)
		else:
			passage_reopened.emit(where)
		GameState.room_changed.emit()


## I pozzi di lancio da tenere in ordine: hangar → pozzo.
func _shafts() -> Dictionary:
	var result := {}
	if LaunchBays.required:
		for room: RoomData in GameState.base_graph.nodes.values():
			if not room.shaft.is_empty():
				result[room] = room.shaft
	return result
