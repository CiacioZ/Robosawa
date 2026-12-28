# base_manager.gd - Gestisce costruzione e potenziamento stanze, corridoi, cavi e robot
class_name BaseManager
extends Node


## Bastano Leghe, Fondi e Dati?
static func can_pay(metal: int, funds := 0, data := 0) -> bool:
	return GameState.resources["leghe"] >= metal and GameState.resources["fondi"] >= funds \
		and GameState.resources["dati"] >= data


static func _pay(metal: int, funds := 0, data := 0) -> void:
	GameState.resources["leghe"] -= metal
	GameState.resources["fondi"] -= funds
	GameState.resources["dati"] -= data


## Costruisce una stanza nella vista in sezione, con l'angolo in alto a sinistra in cell.
## Paga stanza e scavo, poi la collega alle stanze affiancate.
## Ritorna l'ID della stanza, o -1 se il posto non va bene o le risorse non bastano.
func place_room(type: RoomData.RoomType, cell: Vector2i) -> int:
	if BaseLayout.placement_error(type, cell) != "":
		return -1
	if not can_pay(BaseLayout.placement_cost(type, cell), RoomData.FUNDS_COSTS[type]):
		return -1
	var cells := RoomData.footprint(type, cell)
	GameState.resources["leghe"] += BaseLayout.passage_refund(cells) - BaseLayout.dig_cost(cells)
	BaseLayout.excavate(cells)
	for c in cells:              # la stanza prende il posto dei corridoi
		GameState.base_graph.passages.erase(c)
	return build_room(type, cell)


## Costruisce una nuova stanza del tipo specificato alla posizione data, senza
## controllare il posto né scavare (lo fa place_room).
## Verifica il costo in Leghe e Fondi, sottrae risorse, aggiunge al grafo a livello 1 e la collega
## con porta e cavo alle stanze affiancate. Se connect_to è una stanza esistente
## non affiancata, la collega anche a quella.
## Ritorna l'ID della stanza creata, o -1 se le risorse sono insufficienti.
func build_room(type: RoomData.RoomType, position: Vector2i, connect_to: int = -1) -> int:
	if not can_pay(RoomData.BASE_COSTS[type], RoomData.FUNDS_COSTS[type]):
		return -1
	_pay(RoomData.BASE_COSTS[type], RoomData.FUNDS_COSTS[type])

	var room := RoomData.new()
	room.type = type
	room.level = 1
	room.max_level = RoomData.max_level_of(type)
	room.hp = 100
	room.max_hp = 100
	room.position = position
	room.is_active = true

	var graph: BaseGraph = GameState.base_graph
	var room_id: int = graph.add_room(room)
	var linked: Array[int] = BaseLayout.adjacent_rooms(room_id)
	if graph.nodes.has(connect_to) and connect_to not in linked:
		linked.append(connect_to)
	for other in linked:
		graph.add_edge(other, room_id, "corridoio")
		graph.add_edge(other, room_id, "cavo_energia")
	if type == RoomData.RoomType.GENERATORE:
		var near := connect_to if graph.nodes.has(connect_to) else -1
		for other in linked:
			if near == -1 and graph.nodes[other].type == RoomData.RoomType.GENERATORE:
				near = other
		room.polarity = MagneticManager.pole_for_new_generator(near)

	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return room_id


## Perché la stanza non si può demolire adesso ("" se si può).
func demolish_error(room_id: int) -> String:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(room_id):
		return "Seleziona una stanza da demolire"
	var room: RoomData = graph.nodes[room_id]
	if room.type == RoomData.RoomType.GENERATORE and _count_rooms(room.type) == 1:
		return "È l'ultimo Generatore: senza, la base si spegne per sempre"
	if room.type == RoomData.RoomType.HANGAR and WorldManager.is_alarm():
		return "C'è un attacco in corso: l'Hangar serve adesso"
	if GameState.resources["fondi"] < room.demolition_cost():
		return "Servono %d💰 per demolire: chi la smonta va pagato" % room.demolition_cost()
	return ""


## Demolisce la stanza: costa Fondi, rende una parte delle Leghe e per un po' lascia macerie, dove
## non si costruiscono stanze (un corridoio sì, facendosi strada). Lo scavo resta.
## Ritorna le Leghe recuperate, o -1 se non si può.
func demolish_room(room_id: int) -> int:
	if demolish_error(room_id) != "":
		return -1
	var graph: BaseGraph = GameState.base_graph
	var room: RoomData = graph.nodes[room_id]
	var refund := room.demolition_refund()
	GameState.resources["fondi"] -= room.demolition_cost()
	for c in room.cells():
		graph.rubble[c] = RoomData.RUBBLE_CYCLES
	StaffManager.release_room(room_id)
	graph.remove_room(room_id)
	GameState.resources["leghe"] += refund
	GameState.resources_changed.emit()
	GameState.staff_changed.emit()
	GameState.room_changed.emit()
	return refund


func _count_rooms(type: RoomData.RoomType) -> int:
	return GameState.base_graph.nodes.values().filter(func(r): return r.type == type).size()


## Costruisce un tratto di rete da una casella all'altra: corridoio (in orizzontale), scala o
## ascensore (in verticale). Ritorna "" se costruito, altrimenti il motivo per cui non si può.
func build_line(kind: String, from: Vector2i, to: Vector2i) -> String:
	var plan := BaseLayout.plan_line(kind, from, to)
	if plan["error"] != "":
		return plan["error"]
	if GameState.resources["leghe"] < plan["cost"]:
		return "Servono %d⚙️" % plan["cost"]
	GameState.resources["leghe"] -= plan["cost"]
	BaseLayout.excavate(plan["cells"])
	for c: Vector2i in plan["cells"]:
		GameState.base_graph.rubble.erase(c)
		GameState.base_graph.add_passage(c, kind)
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return ""


## Toglie le caselle della rete tra from e to, subito e recuperando quasi tutto.
## Ritorna le Leghe recuperate, o -1 se non c'era niente da togliere.
func remove_line(from: Vector2i, to: Vector2i) -> int:
	var cells := BaseLayout.removable(from, to)
	if cells.is_empty():
		return -1
	var refund := BaseLayout.passage_refund(cells)
	for c in cells:
		# Un tratto crollato lascia i suoi detriti
		if not GameState.base_graph.is_open(c):
			GameState.base_graph.rubble[c] = RoomData.RUBBLE_CYCLES
		GameState.base_graph.passages.erase(c)
	GameState.resources["leghe"] += refund
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return refund


## Tubo pneumatico tra due stanze: solo persone, niente corrente e niente caselle occupate.
## Ritorna "" se costruito, altrimenti il motivo per cui non si può.
func build_tube(from_id: int, to_id: int) -> String:
	var plan := BaseLayout.plan_tube(from_id, to_id)
	if plan["error"] != "":
		return plan["error"]
	if GameState.resources["leghe"] < plan["cost"]:
		return "Servono %d⚙️" % plan["cost"]
	GameState.resources["leghe"] -= plan["cost"]
	GameState.base_graph.add_edge(from_id, to_id, "corridoio", BaseGraph.TUBO, plan["length"])
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return ""


## Ripristina porte e cavi distrutti della stanza: la porta con ogni stanza affiancata
## e il cavo lungo ogni passaggio rimasto. Ritorna quanti collegamenti ha ricostruito
## (si ferma quando le risorse finiscono).
func restore_links(room_id: int) -> int:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(room_id):
		return 0
	var restored := 0
	for other in BaseLayout.adjacent_rooms(room_id):
		if not graph.has_edge(room_id, other, "corridoio"):
			if not build_corridor(room_id, other):
				return restored
			restored += 1
	for other in graph.linked_rooms(room_id):
		if not graph.has_edge(room_id, other, "cavo_energia"):
			if not build_cable(room_id, other):
				return restored
			restored += 1
	return restored


## Collegamenti distrutti che restore_links può ricostruire: { corridors, cables }.
func missing_links(room_id: int) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	var result := { "corridors": 0, "cables": 0 }
	if not graph.nodes.has(room_id):
		return result
	var linked := graph.linked_rooms(room_id)
	for other in BaseLayout.adjacent_rooms(room_id):
		if other not in linked:
			result["corridors"] += 1
			linked.append(other)
	for other in linked:
		if not graph.has_edge(room_id, other, "cavo_energia"):
			result["cables"] += 1
	return result


## Rifà la porta tra due stanze affiancate. Costo: 5 Leghe. HP: 30.
func build_corridor(from_id: int, to_id: int) -> bool:
	if GameState.resources["leghe"] < 5:
		return false

	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(from_id) or not graph.nodes.has(to_id):
		return false

	GameState.resources["leghe"] -= 5
	graph.add_edge(from_id, to_id, "corridoio")

	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return true


## Costruisce un cavo energia tra due stanze. Costo: 3 Leghe + 2 Energia. HP: 20.
func build_cable(from_id: int, to_id: int) -> bool:
	if GameState.resources["leghe"] < 3 or GameState.resources["energia"] < 2:
		return false

	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(from_id) or not graph.nodes.has(to_id):
		return false

	GameState.resources["leghe"] -= 3
	GameState.resources["energia"] -= 2
	graph.add_edge(from_id, to_id, "cavo_energia")

	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return true


## Potenzia una stanza esistente.
## Costo: (costo di costruzione × livello) in Leghe e Fondi + (20 × livello) Dati.
## Limite massimo: livello 5.
func upgrade_room(room_id: int) -> bool:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(room_id):
		return false

	var room: RoomData = graph.nodes[room_id]
	if not room.can_upgrade():
		return false

	var cost: Array = [room.get_upgrade_metal_cost(), room.get_upgrade_funds_cost(), room.get_upgrade_research_cost()]
	if not can_pay(cost[0], cost[1], cost[2]):
		return false
	_pay(cost[0], cost[1], cost[2])
	room.level += 1

	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return true


# --- Pannello di controllo della rete energetica (GDD §2.2) ---

## Accende o spegne una stanza: spenta non assorbe carico e non lavora.
func set_room_active(room_id: int, active: bool) -> bool:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(room_id):
		return false
	graph.nodes[room_id].is_active = active
	GameState.room_changed.emit()
	return true


## Installa un fusibile: in un blackout salta lui e la stanza non subisce danni.
func install_fuse(room_id: int) -> bool:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(room_id) or graph.nodes[room_id].has_fuse:
		return false
	if GameState.resources["leghe"] < RoomData.FUSE_COST:
		return false
	GameState.resources["leghe"] -= RoomData.FUSE_COST
	graph.nodes[room_id].has_fuse = true
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return true


## Ripristina un fusibile saltato: la stanza torna a ricevere energia.
func reset_fuse(room_id: int) -> bool:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(room_id) or not graph.nodes[room_id].fuse_blown:
		return false
	if GameState.resources["leghe"] < RoomData.FUSE_RESET_COST:
		return false
	GameState.resources["leghe"] -= RoomData.FUSE_RESET_COST
	graph.nodes[room_id].fuse_blown = false
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return true


## Installa una batteria UPS: tiene accesa la stanza durante i blackout.
## Parte carica, poi si ricarica quando la stanza riceve energia dalla rete.
func install_ups(room_id: int) -> bool:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(room_id) or graph.nodes[room_id].has_ups:
		return false
	if GameState.resources["leghe"] < RoomData.UPS_METAL_COST or GameState.resources["dati"] < RoomData.UPS_DATA_COST:
		return false
	GameState.resources["leghe"] -= RoomData.UPS_METAL_COST
	GameState.resources["dati"] -= RoomData.UPS_DATA_COST
	var room: RoomData = graph.nodes[room_id]
	room.has_ups = true
	room.ups_charge = PowerManager.UPS_MAX_CHARGE
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return true


## Tesi Magnetica: inverte il polo di un Generatore, che resta spento per un ciclo.
func flip_polarity(room_id: int) -> bool:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(room_id) or graph.nodes[room_id].type != RoomData.RoomType.GENERATORE:
		return false
	if GameState.resources["leghe"] < MagneticManager.FLIP_COST:
		return false
	GameState.resources["leghe"] -= MagneticManager.FLIP_COST
	var room: RoomData = graph.nodes[room_id]
	room.polarity = MagneticManager.Pole.SUD if room.polarity == MagneticManager.Pole.NORD else MagneticManager.Pole.NORD
	room.polarity_cooldown = MagneticManager.FLIP_DOWNTIME
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return true


## Mercato: quello che avanza diventa quello che manca, a un cambio sfavorevole.
const MARKET_RATE := 2          # Fondi per una Lega comprata (era 3 fino al 2026-12-27)
const SELL_ALLOYS_RATE := 2     # Leghe vendute per un Fondo
const SELL_ENERGY_RATE := 5     # Energia venduta per un Fondo
const SELL_DATA_RATE := 5       # Dati venduti per un Fondo (brevetti)
const SELL_RATES := { "leghe": SELL_ALLOYS_RATE, "energia": SELL_ENERGY_RATE, "dati": SELL_DATA_RATE }


func buy_alloys(amount: int) -> bool:
	var cost := amount * MARKET_RATE
	if amount <= 0 or GameState.resources["fondi"] < cost:
		return false
	GameState.resources["fondi"] -= cost
	GameState.resources["leghe"] += amount
	GameState.resources_changed.emit()
	return true


## Vende Leghe, Energia o Dati al mercato: ritorna i Fondi incassati (0 se non basta la risorsa).
func sell(resource: String, amount: int) -> int:
	var rate: int = SELL_RATES.get(resource, SELL_ENERGY_RATE)
	if amount < rate or GameState.resources.get(resource, 0) < amount:
		return 0
	var funds := amount / rate
	GameState.resources[resource] -= funds * rate
	GameState.resources["fondi"] += funds
	GameState.resources_changed.emit()
	return funds


## Potenzia una statistica del Robot.
## Costo in Leghe, Fondi e Dati: cresce con la statistica (RobotData).
## Limite: (max_livello_Hangar × 5).
func upgrade_robot_stat(stat_name: String) -> bool:
	if GameState.robot == null:
		return false

	var current_level: int
	match stat_name:
		"attacco":
			current_level = GameState.robot.attacco
		"difesa":
			current_level = GameState.robot.difesa
		"velocita":
			current_level = GameState.robot.velocita
		_:
			return false

	# Calcola il livello massimo dell'Hangar
	var max_hangar_level := 0
	for rid in GameState.base_graph.nodes:
		var room: RoomData = GameState.base_graph.nodes[rid]
		if room.type == RoomData.RoomType.HANGAR:
			max_hangar_level = maxi(max_hangar_level, room.level)

	var max_stat: int = GameState.robot.get_max_stat(max_hangar_level)
	if current_level >= max_stat:
		return false

	var cost: Array = [GameState.robot.get_upgrade_metal_cost(current_level),
		GameState.robot.get_upgrade_funds_cost(current_level), GameState.robot.get_upgrade_research_cost(current_level)]
	if not can_pay(cost[0], cost[1], cost[2]):
		return false
	_pay(cost[0], cost[1], cost[2])

	match stat_name:
		"attacco":
			GameState.robot.attacco += 1
		"difesa":
			GameState.robot.difesa += 1
		"velocita":
			GameState.robot.velocita += 1

	GameState.resources_changed.emit()
	return true
