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
	var site := BaseLayout.site(type, cell)
	GameState.resources["leghe"] += BaseLayout.passage_refund(cells) - BaseLayout.dig_cost(site)
	BaseLayout.excavate(site)
	for c in cells:              # la stanza prende il posto dei corridoi
		GameState.base_graph.passages.erase(c)
		GameState.base_graph.defenses.erase(c)
	return build_room(type, cell)


## Costruisce una nuova stanza del tipo specificato alla posizione data, senza
## controllare il posto né scavare (lo fa place_room).
## Verifica il costo in Leghe e Fondi, sottrae risorse, aggiunge al grafo a livello 1 e mette
## le porte con le stanze affiancate; se una delle due è un Generatore passa anche la corrente.
## Se connect_to è una stanza esistente non affiancata, la collega anche a quella.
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
	LaunchBays.open_shaft(room)
	var linked: Array[int] = BaseLayout.adjacent_rooms(room_id)
	if graph.nodes.has(connect_to) and connect_to not in linked:
		linked.append(connect_to)
	for other in linked:
		graph.add_edge(other, room_id, "corridoio")
		if _plugs_into(room_id, other) or other == connect_to:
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


## Due stanze affiancate si passano la corrente solo se una è un Generatore.
static func _plugs_into(a: int, b: int) -> bool:
	var graph: BaseGraph = GameState.base_graph
	return not Wiring.required or [a, b].any(func(id): return graph.nodes[id].type == RoomData.RoomType.GENERATORE)


## Perché la stanza non si può demolire adesso ("" se si può).
func demolish_error(room_id: int) -> String:
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(room_id):
		return "Seleziona una stanza da demolire"
	if RaidManager.inside():
		return RaidManager.NO_WORKS
	var room: RoomData = graph.nodes[room_id]
	if room.type == RoomData.RoomType.GENERATORE and _count_rooms(room.type) == 1:
		return "È l'ultimo Generatore: senza, la base si spegne per sempre"
	if LaunchBays.is_hangar(room) and WorldManager.is_alarm():
		return "C'è un attacco in corso: l'Hangar serve adesso"
	if room.type == RoomData.RoomType.CELLA and Prison.is_held():
		return "C'è qualcuno dentro: prima decidi che cosa farne"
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
	if room.type == RoomData.RoomType.MAGAZZINO:
		SpareParts.lose_all()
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
		GameState.base_graph.defenses.erase(c)      # il rimborso è già nel conto
		GameState.base_graph.add_passage(c, kind)
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return ""


## Mette una porta blindata o una torretta. Ritorna "" o il motivo per cui non si può.
func build_defense(kind: String, cell: Vector2i) -> String:
	var error := Defenses.error(kind, cell)
	if error != "":
		return error
	if not can_pay(Defenses.COST[kind], 0, Defenses.DATA_COST[kind]):
		return "Servono %s" % Defenses.cost_text(kind)
	_pay(Defenses.COST[kind], 0, Defenses.DATA_COST[kind])
	GameState.base_graph.defenses[cell] = Defenses.create(kind)
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return ""


## Toglie le caselle della rete tra from e to, subito e recuperando quasi tutto. Se tra quelle ci
## sono porte blindate o torrette toglie solo quelle: il corridoio si toglie dopo.
## Ritorna le Leghe recuperate, o -1 se non c'era niente da togliere.
func remove_line(from: Vector2i, to: Vector2i) -> int:
	var cells := BaseLayout.removable(from, to)
	if cells.is_empty() or RaidManager.inside():
		return -1
	var defended := cells.filter(func(c): return GameState.base_graph.defenses.has(c))
	if not defended.is_empty():
		var back := 0
		for c: Vector2i in defended:
			back += Defenses.refund(c)
			GameState.base_graph.defenses.erase(c)
		GameState.resources["leghe"] += back
		GameState.resources_changed.emit()
		GameState.room_changed.emit()
		return back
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


## Ripristina porte e attacchi distrutti della stanza: la porta con ogni stanza affiancata
## e l'attacco diretto con ogni Generatore accanto. Ritorna quanti collegamenti ha ricostruito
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
		if _plugs_into(room_id, other) and not graph.has_edge(room_id, other, "cavo_energia"):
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
		if _plugs_into(room_id, other) and not graph.has_edge(room_id, other, "cavo_energia"):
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
	LaunchBays.reinforce(room)

	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return true


# --- Impianto elettrico ---

## Posa una linea lungo le caselle di path, con le scatole che servono dove si attacca ad altre.
## Ritorna "" se posata, altrimenti il motivo per cui non si può.
func build_wire(kind: String, path: Array[Vector2i]) -> String:
	var plan := Wiring.plan_wire(kind, path)
	if plan["error"] != "":
		return plan["error"]
	if GameState.resources["leghe"] < plan["cost"]:
		return "Servono %d⚙️" % plan["cost"]
	GameState.resources["leghe"] -= plan["cost"]
	lay_wire(kind, plan["wires"], plan["boxes"])
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return ""


## Mette canaline e scatole nell'impianto, senza pagare.
static func lay_wire(kind: String, wires: Array, boxes: Array) -> void:
	for wire: Vector3i in wires:
		GameState.base_graph.add_wire(wire, kind)
	for cell: Vector2i in boxes:
		GameState.base_graph.boxes[cell] = Wiring.new_box()


## Toglie canaline e scatole lungo path (vedi Wiring.plan_removal). Ritorna le Leghe recuperate,
## o -1 se non c'era niente da togliere.
func remove_wire(path: Array[Vector2i]) -> int:
	var plan := Wiring.plan_removal(path)
	if plan["wires"].is_empty() and plan["boxes"].is_empty():
		return -1
	for wire: Vector3i in plan["wires"]:
		GameState.base_graph.wires.erase(wire)
	for cell: Vector2i in plan["boxes"]:
		GameState.base_graph.boxes.erase(cell)
	GameState.resources["leghe"] += plan["refund"]
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return plan["refund"]


## Mette una scatola di derivazione. Ritorna "" o il motivo per cui non si può.
func build_box(cell: Vector2i) -> String:
	var error := Wiring.box_error(cell)
	if error != "":
		return error
	if GameState.resources["leghe"] < Wiring.BOX_COST:
		return "Servono %d⚙️" % Wiring.BOX_COST
	GameState.resources["leghe"] -= Wiring.BOX_COST
	GameState.base_graph.boxes[cell] = Wiring.new_box()
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return ""


## Interruttore e priorità della scatola.
func set_box(cell: Vector2i, field: String, value: Variant) -> void:
	if GameState.base_graph.boxes.has(cell):
		GameState.base_graph.boxes[cell][field] = value
		GameState.room_changed.emit()


## Mette il fusibile alla scatola, o lo ripristina se è saltato.
func fix_box_fuse(cell: Vector2i) -> bool:
	var box: Dictionary = GameState.base_graph.boxes.get(cell, {})
	if box.is_empty() or (box["fuse"] and not box["blown"]):
		return false
	var price := Wiring.BOX_FUSE_RESET_COST if box["blown"] else Wiring.BOX_FUSE_COST
	if GameState.resources["leghe"] < price:
		return false
	GameState.resources["leghe"] -= price
	box["fuse"] = true
	box["blown"] = false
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
## Limite: 5 per livello dell'Hangar, o per il livello medio di quelli delle navicelle.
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

	if current_level >= GameState.robot.get_max_stat(LaunchBays.robot_level()):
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
