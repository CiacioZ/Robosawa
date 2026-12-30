# power_manager.gd - Rete energetica in kW e blackout (GDD §2.2, S.L.E.)
# I Generatori forniscono capacità (kW), le stanze accese assorbono un carico, e la corrente
# passa dalle canaline (PowerNet) finché reggono. Le stanze si servono una per volta: prima
# l'Hangar se ha la priorità, poi secondo la priorità della scatola che hanno a monte, poi le
# più vicine ai Generatori. Chi resta indietro, perché mancano kW o perché la linea è piena, va
# in blackout. Una stanza tagliata dal blackout:
#   - oltre una scatola col fusibile salta quello: si spegne tutto il ramo, e nessuno si fa male;
#   - senza protezioni subisce una sovratensione (danni), poi si riaccende da sola.
# Il Cantiere che carica la macchina (FinalProject) si serve per ultimo: prende quello che avanza e,
# se non basta, si ferma lui e non le altre stanze.
# Gli Accumulatori si caricano con la capacità in eccesso e la restituiscono
# quando i Generatori non bastano (indispensabili di notte con la Fotonica).
class_name PowerManager
extends Node

## Emesso dopo ogni aggiornamento della rete con il riepilogo (vedi update_grid).
signal grid_updated(report: Dictionary)

const GENERATOR_KW_PER_LEVEL := 12.0
const SURGE_DAMAGE := 10
const LEFTOVERS := -9            # chi si serve per ultimo, dopo anche le scatole a bassa priorità
const BATTERY_STORAGE_PER_LEVEL := 60.0  # kW × cicli immagazzinabili
const BATTERY_RATE_PER_LEVEL := 6.0      # kW massimi in carica o scarica

## Moltiplicatore della capacità (Tesi Quantistica): fornito dal ResourceManager
var _resource_manager: ResourceManager
## Stanze alimentate all'aggiornamento precedente: solo queste subiscono una
## sovratensione quando vengono tagliate (non le stanze appena costruite o caricate)
var _last_powered := {}
## kW che ogni Generatore può ancora dare, dall'ultimo aggiornamento (nodo di PowerNet → kW)
var _spare := {}
## Lo stesso per gli Accumulatori, che danno quello che hanno in serbo
var _stored := {}
## Le canaline che hanno fermato l'ultima stanza rimasta senza corrente
var _choked := []


func set_resource_manager(rm: ResourceManager) -> void:
	_resource_manager = rm


## Capacità di un Generatore acceso: 12 kW × livello, con i modificatori
## di Tesi e Bioma che valgono per l'Energia.
func get_generator_capacity(room: RoomData) -> float:
	if room.type != RoomData.RoomType.GENERATORE or not room.is_active or room.flooded or room.breached:
		return 0.0
	# Senza un Manutentore il Generatore resta fermo
	if not StaffRules.is_staffed(room):
		return 0.0
	var kw := GENERATOR_KW_PER_LEVEL * room.level
	kw *= GameData.thesis_energy_multiplier(GameState.energy_type, GameState.sanita, GameState.is_daytime(),
		ResearchManager.has("specchi_orbitali"))
	kw *= GameData.biome_energy_multiplier(GameState.base_type, GameState.energy_type)
	if GameState.energy_type == GameData.EnergyType.QUANTISTICA and _resource_manager != null:
		kw *= _resource_manager.quantum_factor
	if ResearchManager.has("generatori_ottimizzati"):
		kw *= 1.2
	return kw * MagneticManager.generator_multiplier(room.id) * XenoManager.generator_multiplier(room)


## Ricalcola quali stanze ricevono energia.
## tick = true a ogni ciclo di produzione: consuma e ricarica le batterie.
## Ritorna { capacity, load, blackout: [id], surged: [id], boxes_blown: [celle],
##           given: { Accumulatore: kW che sta dando },
##           open_box: { stanza: scatola aperta che la stacca }, dark_quarters: int, battery_charge, battery_max, battery_flow,
##           why: { stanza senza corrente: "linea"|"kw"|"staccata"|"fusibile"|"interruttore" }, flows: { canalina: kW }, tight: { canalina piena: true },
##           sources: { Generatore: [kW dati, kW che può dare] }, connected: { stanza collegata: true } }.
## capacity include quanto possono erogare gli Accumulatori; battery_flow è positivo
## in carica e negativo in scarica.
func update_grid(tick: bool = false) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return _new_report()
	var was_powered := _last_powered
	var boxes_blown := []
	var report := _share_power(tick, was_powered)
	# Se salta il fusibile di una scatola il suo ramo si stacca, e il resto si divide da capo
	while not report["boxes_blown"].is_empty():
		boxes_blown.append_array(report["boxes_blown"])
		report = _share_power(tick, was_powered)
	report["boxes_blown"] = boxes_blown

	_last_powered = {}
	for id in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if room.powered:
			_last_powered[id] = true
		if room.type == RoomData.RoomType.ALLOGGI and room.is_active and not room.powered:
			report["dark_quarters"] += 1

	grid_updated.emit(report)
	return report


func _new_report() -> Dictionary:
	return {
		"capacity": 0.0, "load": 0.0, "blackout": [], "surged": [],
		"boxes_blown": [], "given": {}, "open_box": {}, "dark_quarters": 0,
		"battery_charge": 0.0, "battery_max": 0.0, "battery_flow": 0.0,
		"why": {}, "flows": {}, "tight": {}, "sources": {}, "connected": {}
	}


## Divide i kW tra le stanze. Se deve saltare il fusibile di una scatola lo fa saltare e si ferma
## lì (boxes_blown), senza toccare le stanze.
func _share_power(tick: bool, was_powered: Dictionary) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	var report := _new_report()
	var net := graph.power_net()
	net.clear_flow()
	# Un'ala staccata dai Generatori la tiene accesa un Accumulatore, finché è carico
	var near_generators := net.reach(net.generators())
	var steps := net.reach(net.generators() + net.charged_batteries())
	_spare = {}                  # nodo del Generatore → kW che può ancora dare
	var stored := {}             # nodo dell'Accumulatore → kW che può ancora dare
	var consumers: Array[RoomData] = []
	var batteries: Array[RoomData] = []
	var detached: Array[RoomData] = []
	for id: int in graph.nodes:
		var room: RoomData = graph.nodes[id]
		room.powered = false
		room.on_battery = false
		var node: int = net.room_node[id]
		if steps.has(node):
			report["connected"][id] = true
		if not room.is_active:
			continue
		if not steps.has(node):
			if room.get_load_kw() > 0.0:
				report["why"][id] = "staccata"
				detached.append(room)
		elif room.type == RoomData.RoomType.GENERATORE:
			room.powered = true
			_spare[node] = get_generator_capacity(room)
			report["capacity"] += _spare[node]
		elif room.type == RoomData.RoomType.ACCUMULATORE:
			room.powered = true
			batteries.append(room)
			stored[node] = minf(get_battery_rate(room), room.battery_charge)
		else:
			consumers.append(room)
			report["load"] += room.get_load_kw()

	var branches := _branches(net)
	var rank := {}
	for room in consumers:
		rank[room.id] = 2 if GameState.hangar_priority and LaunchBays.is_hangar(room) else _priority_of(room.id, branches)
		if room.extra_kw > 0.0 and rank[room.id] <= Wiring.Priority.NORMALE:
			rank[room.id] = LEFTOVERS
	consumers.sort_custom(func(a: RoomData, b: RoomData) -> bool:
		if rank[a.id] != rank[b.id]:
			return rank[a.id] > rank[b.id]
		var far_a: int = steps[net.room_node[a.id]]
		var far_b: int = steps[net.room_node[b.id]]
		if far_a != far_b:
			return far_a < far_b
		if a.get_load_kw() != b.get_load_kw():
			return a.get_load_kw() < b.get_load_kw()
		return a.id < b.id
	)

	var full := stored.duplicate()
	var cut: Array[RoomData] = []
	for room in consumers:
		if not _feed(net, room, stored):
			cut.append(room)
			var node: int = net.room_node[room.id]
			if not near_generators.has(node):
				report["why"][room.id] = "staccata"   # l'Accumulatore della sua ala non basta più
			elif _left_for(net, node, stored) >= room.get_load_kw() - PowerNet.EPS:
				report["why"][room.id] = "linea"
				for wire in _choked:
					report["tight"][wire] = true
			else:
				report["why"][room.id] = "kw"

	_find_open_boxes(detached, report)

	# I fusibili delle scatole: quello che protegge più da vicino ogni stanza appena tagliata
	for room in cut:
		if not was_powered.get(room.id, false) or not near_generators.has(net.room_node[room.id]):
			continue
		var cell := _fuse_for(room.id, branches)
		if cell != BaseLayout.NO_CELL:
			graph.boxes[cell]["blown"] = true
			report["boxes_blown"].append(cell)
	if not report["boxes_blown"].is_empty():
		return report

	for room in consumers:
		if room not in cut:
			room.powered = true
			room.on_battery = not near_generators.has(net.room_node[room.id])
			continue
		report["blackout"].append(room.id)
		if was_powered.get(room.id, false) and near_generators.has(net.room_node[room.id]):
			# Sovratensione (dimezzata dalla tecnologia Cavi schermati); chi era già al buio, o è
			# staccato dai Generatori, non rischia
			room.take_damage(mini(SURGE_DAMAGE / 2 if ResearchManager.has("cavi_schermati") else SURGE_DAMAGE, room.hp - 1), "sovratensione")
			report["surged"].append(room.id)

	for id: int in graph.nodes:
		if graph.nodes[id].type == RoomData.RoomType.GENERATORE and _spare.has(net.room_node[id]):
			var kw := get_generator_capacity(graph.nodes[id])
			report["sources"][id] = [kw - _spare[net.room_node[id]], kw]
	# La ricarica degli Accumulatori si vede nelle linee, ma cede il posto a chi ne ha bisogno
	var needed := net.flow.duplicate()
	_stored = stored
	_use_batteries(net, batteries, full, stored, tick, report)
	for l in net.from.size():
		if net.key[l] != null:
			report["flows"][net.key[l]] = net.flow[l]
	net.flow = needed
	return report


## Porta alla stanza il suo carico, prima dai Generatori e poi dagli Accumulatori. Se non ci
## arriva tutto non prende niente, e i flussi tornano com'erano.
func _feed(net: PowerNet, room: RoomData, stored: Dictionary) -> bool:
	var load := room.get_load_kw()
	if load <= 0.0:
		return true
	var node: int = net.room_node[room.id]
	var flow_before := net.flow.duplicate()
	var spare_before := _spare.duplicate()
	var stored_before := stored.duplicate()
	var brought := net.bring(node, load, _spare)
	if load - brought > PowerNet.EPS and not stored.is_empty():
		brought += net.bring(node, load - brought, stored)
	if load - brought <= PowerNet.EPS * 2.0:
		return true
	_choked = net.bottleneck(_joined(_spare, stored))
	net.flow = flow_before
	_spare = spare_before
	for n in stored_before:
		stored[n] = stored_before[n]
	return false


## kW ancora liberi in tutti i Generatori e Accumulatori collegati al nodo, linee a parte.
func _left_for(net: PowerNet, node: int, stored: Dictionary) -> float:
	var total := 0.0
	var together := _joined(_spare, stored)
	for source: int in together:
		if together[source] > PowerNet.EPS and net.reach([source]).has(node):
			total += together[source]
	return total


static func _joined(a: Dictionary, b: Dictionary) -> Dictionary:
	var result := a.duplicate()
	result.merge(b)
	return result


## Le scatole che contano (con fusibile o priorità), con le stanze che hanno oltre: dalla più
## vicina alle stanze (che ne ha meno) alla più lontana. [{ cell, rooms }]
func _branches(net: PowerNet) -> Array:
	var graph: BaseGraph = GameState.base_graph
	var result := []
	for cell: Vector2i in graph.boxes:
		var box: Dictionary = graph.boxes[cell]
		if Wiring.is_closed(box) and (box["fuse"] or box["priority"] != Wiring.Priority.NORMALE):
			result.append({ "cell": cell, "rooms": net.beyond(cell) })
	result.sort_custom(func(a, b): return a["rooms"].size() < b["rooms"].size())
	return result


func _priority_of(id: int, branches: Array) -> int:
	for branch: Dictionary in branches:
		var priority: int = GameState.base_graph.boxes[branch["cell"]]["priority"]
		if priority != Wiring.Priority.NORMALE and branch["rooms"].has(id):
			return priority
	return Wiring.Priority.NORMALE


func _fuse_for(id: int, branches: Array) -> Vector2i:
	for branch: Dictionary in branches:
		var box: Dictionary = GameState.base_graph.boxes[branch["cell"]]
		if box["fuse"] and not box["blown"] and branch["rooms"].has(id):
			return branch["cell"]
	return BaseLayout.NO_CELL


## Una stanza staccata perché una scatola è spenta o ha il fusibile saltato non ha bisogno di
## un'altra linea: basta richiudere la scatola. Qui si trova quale.
func _find_open_boxes(detached: Array[RoomData], report: Dictionary) -> void:
	var graph: BaseGraph = GameState.base_graph
	var left := detached.duplicate()
	for cell: Vector2i in graph.boxes:
		if left.is_empty():
			return
		if Wiring.is_closed(graph.boxes[cell]):
			continue
		var net := PowerNet.new(graph, { cell: true })
		var reached := net.reach(net.generators() + net.charged_batteries())
		for room: RoomData in left.duplicate():
			if reached.has(net.room_node[room.id]):
				report["why"][room.id] = "fusibile" if graph.boxes[cell]["blown"] else "interruttore"
				report["open_box"][room.id] = cell
				left.erase(room)


## Progetto del pulsante «Collega» per una stanza, con i kW liberi dell'ultimo aggiornamento.
func plan_connection(room_id: int) -> Dictionary:
	var plan := Wiring.plan_connection(room_id, GameState.base_graph.power_net(), _joined(_spare, _stored))
	var room: RoomData = GameState.base_graph.nodes.get(room_id)
	if plan["error"] == "" or not plan["weak"] or room == null or Wiring.is_source(room.type) or free_kw() < room.get_load_kw() - PowerNet.EPS:
		return plan
	# I kW ci sono, ma attorno alla stanza le linee sono piene e una canalina nuova non ha da dove passare:
	# una dorsale che ne rinforza qualcuna
	var feed := plan_feed(room_id, room.get_load_kw())
	if feed["error"] != "" or feed["kw"] < room.get_load_kw() - PowerNet.EPS:
		return plan
	var line := Wiring.plan_wire(feed["kind"], feed["path"])
	return { "error": "", "path": feed["path"], "kind": feed["kind"], "wires": line["wires"], "boxes": line["boxes"], "cost": line["cost"], "weak": false }


## kW in più che la stanza potrebbe ancora ricevere, contando Generatori e linee.
func spare_for(room_id: int, up_to := 100.0) -> float:
	var net := GameState.base_graph.power_net()
	if not net.room_node.has(room_id):
		return 0.0
	var flow_before := net.flow.duplicate()
	var free := net.bring(net.room_node[room_id], up_to, _joined(_spare, _stored))
	net.flow = flow_before
	return free


## kW che avanzano in tutti i Generatori e gli Accumulatori, linee a parte.
func free_kw() -> float:
	var total := 0.0
	for kw: float in _joined(_spare, _stored).values():
		total += kw
	return total


## Progetto di una dorsale per la carica del Cantiere: vuole più kW di quanti ne avanzino di solito a
## un Generatore solo. Verso ognuno si provano tre strade: una tutta sua, una che rinforza le linee che
## ci sono già, e una che gira al largo delle dorsali piene. Si tiene la più economica che porta
## abbastanza kW o, se nessuna basta, quella che ne porta di più (poi se ne può tirare un'altra).
## need: kW oltre a quelli che la stanza riceve già. Ritorna { error, kind, path, cost, kw }.
func plan_feed(room_id: int, need: float) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	var plan := { "error": "", "kind": Wiring.DORSALE, "path": [] as Array[Vector2i], "cost": 0, "kw": spare_for(room_id, need) }
	if free_kw() < need - PowerNet.EPS:
		plan["error"] = "Ai Generatori avanzano %d kW su %d: potenziane uno, costruiscine un altro o spegni qualche stanza" % [free_kw(), need]
		return plan
	var net := graph.power_net()
	var live := Wiring._live_cells(net, net.reach(net.generators()), room_id)
	var full := _full_lines(net, room_id, need, need - plan["kw"])
	var own := {}
	for c in graph.nodes[room_id].cells():
		own[c] = true
	for id: int in graph.nodes:
		if graph.nodes[id].type != RoomData.RoomType.GENERATORE or get_generator_capacity(graph.nodes[id]) <= 0.0:
			continue
		var goals := {}
		for c: Vector2i in graph.nodes[id].cells():
			goals[c] = true
		for way: Array in [[live, {}], [{}, {}], [{}, full]]:
			var path := Wiring._cheapest(Wiring.DORSALE, own, goals, way[0], way[1])
			var line := Wiring.plan_wire(Wiring.DORSALE, path)
			if line["error"] != "":
				continue
			var kw := _kw_with(line, room_id, need)
			var enough: bool = plan["kw"] >= need - PowerNet.EPS
			if kw >= need - PowerNet.EPS and (not enough or line["cost"] < plan["cost"]) or not enough and kw > plan["kw"] + 1.0:
				plan["kw"] = kw
				plan["path"] = path
				plan["cost"] = line["cost"]
	if plan["path"].is_empty():
		plan["error"] = "Una dorsale sola non basta: rinforza tu le linee piene dall'impianto (E)"
	return plan


## Le dorsali dove, portati alla stanza i kW che già ci arrivano, non ne passano altri missing.
func _full_lines(net: PowerNet, room_id: int, need: float, missing: float) -> Dictionary:
	var flow_before := net.flow.duplicate()
	net.bring(net.room_node[room_id], need, _joined(_spare, _stored))
	var full := {}
	for l in net.key.size():
		if net.key[l] != null and GameState.base_graph.wires[net.key[l]]["kind"] == Wiring.DORSALE \
				and net.cap[l] - absf(net.flow[l]) < missing - PowerNet.EPS:
			full[net.key[l]] = true
	net.flow = flow_before
	return full


## Quanti kW in più arriverebbero alla stanza con una linea in più, senza toglierne a chi li riceve già.
func _kw_with(line: Dictionary, room_id: int, need: float) -> float:
	var graph: BaseGraph = GameState.base_graph
	var wires := graph.wires.duplicate()
	var boxes := graph.boxes.duplicate()
	BaseManager.lay_wire(Wiring.DORSALE, line["wires"], line["boxes"])
	var trial := PowerNet.new(graph)
	graph.wires = wires
	graph.boxes = boxes
	var sources := {}
	for id: int in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if room.type == RoomData.RoomType.GENERATORE:
			sources[trial.room_node[id]] = get_generator_capacity(room)
		elif room.type == RoomData.RoomType.ACCUMULATORE and room.is_active:
			sources[trial.room_node[id]] = minf(get_battery_rate(room), room.battery_charge)
	for id: int in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if room.powered and not Wiring.is_source(room.type):
			trial.bring(trial.room_node[id], room.get_load_kw(), sources)
	return trial.bring(trial.room_node[room_id], need, sources)


static func get_battery_storage(room: RoomData) -> float:
	return BATTERY_STORAGE_PER_LEVEL * room.level * (1.5 if ResearchManager.has("celle_alta_densita") else 1.0)


func get_battery_rate(room: RoomData) -> float:
	return BATTERY_RATE_PER_LEVEL * room.level


## Gli Accumulatori che non hanno dato niente si caricano con quello che avanza ai Generatori,
## finché le linee ci arrivano. Solo a ogni ciclo (tick) l'energia si sposta davvero.
func _use_batteries(net: PowerNet, batteries: Array[RoomData], full: Dictionary, stored: Dictionary, tick: bool, report: Dictionary) -> void:
	var left := _spare.duplicate()
	for b in batteries:
		var node: int = net.room_node[b.id]
		var given: float = full[node] - stored[node]
		if given > PowerNet.EPS:
			report["given"][b.id] = given
			report["capacity"] += given
			report["battery_flow"] -= given
			if tick:
				b.battery_charge = maxf(b.battery_charge - given, 0.0)
		else:
			var wanted := minf(get_battery_rate(b), get_battery_storage(b) - b.battery_charge)
			var taken := net.bring(node, wanted, left) if wanted > PowerNet.EPS else 0.0
			report["battery_flow"] += taken
			if tick:
				b.battery_charge += taken
		report["battery_charge"] += b.battery_charge
		report["battery_max"] += get_battery_storage(b)
