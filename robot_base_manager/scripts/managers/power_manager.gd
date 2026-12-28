# power_manager.gd - Rete energetica in kW e blackout (GDD §2.2, S.L.E.)
# I Generatori forniscono capacità (kW), le stanze accese assorbono un carico.
# Se in una rete il carico supera la capacità, saltano le stanze periferiche
# (più lontane dai Generatori via cavi), salvo l'Hangar se ha la priorità.
# Una stanza tagliata dal blackout:
#   - con UPS carico resta accesa a batteria;
#   - con fusibile integro è protetta, ma il fusibile salta e va ripristinato a mano;
#   - senza protezioni subisce una sovratensione (danni), poi si riaccende da sola.
# Gli Accumulatori si caricano con la capacità in eccesso e la restituiscono
# quando i Generatori non bastano (indispensabili di notte con la Fotonica).
class_name PowerManager
extends Node

## Emesso dopo ogni aggiornamento della rete con il riepilogo (vedi update_grid).
signal grid_updated(report: Dictionary)

const GENERATOR_KW_PER_LEVEL := 12.0
const SURGE_DAMAGE := 10
const UPS_MAX_CHARGE := 24   # cicli di produzione: 24 × 5 s = 2 minuti
const BATTERY_STORAGE_PER_LEVEL := 60.0  # kW × cicli immagazzinabili
const BATTERY_RATE_PER_LEVEL := 6.0      # kW massimi in carica o scarica

## Moltiplicatore della capacità (Tesi Quantistica): fornito dal ResourceManager
var _resource_manager: ResourceManager
## Stanze alimentate all'aggiornamento precedente: solo queste subiscono una
## sovratensione quando vengono tagliate (non le stanze appena costruite o caricate)
var _last_powered := {}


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
## tick = true a ogni ciclo di produzione: consuma e ricarica le batterie UPS.
## Ritorna { capacity, load, blackout: [id], surged: [id], fuses_blown: [id],
##           on_ups: [id], dark_quarters: int, battery_charge, battery_max, battery_flow }.
## capacity include quanto possono erogare gli Accumulatori; battery_flow è positivo
## in carica e negativo in scarica.
func update_grid(tick: bool = false) -> Dictionary:
	var report := {
		"capacity": 0.0, "load": 0.0, "blackout": [], "surged": [],
		"fuses_blown": [], "on_ups": [], "dark_quarters": 0,
		"battery_charge": 0.0, "battery_max": 0.0, "battery_flow": 0.0
	}
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return report

	var was_powered := _last_powered
	for id in graph.nodes:
		graph.nodes[id].powered = false

	var visited := {}
	for id in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if visited.has(id) or room.type != RoomData.RoomType.GENERATORE or not room.is_active:
			continue
		_update_network(_collect_network(id, visited), tick, was_powered, report)

	_last_powered = {}
	for id in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if room.powered:
			_last_powered[id] = true
		if room.type == RoomData.RoomType.ALLOGGI and room.is_active and not room.powered:
			report["dark_quarters"] += 1

	grid_updated.emit(report)
	return report


## Distanze in cavi dai Generatori accesi della rete che contiene start.
## Ritorna { id: distanza } e segna i nodi visitati.
func _collect_network(start: int, visited: Dictionary) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	# Prima raccoglie la componente collegata via cavi
	var members: Array[int] = [start]
	visited[start] = true
	var i := 0
	while i < members.size():
		for n in graph.get_neighbors(members[i], "cavo_energia"):
			if not visited.has(n):
				visited[n] = true
				members.append(n)
		i += 1
	# Poi la distanza da tutti i Generatori accesi: 1 per ogni collegamento, più le caselle di
	# corridoio in mezzo
	var dist := {}
	var queue: Array[int] = []
	for id in members:
		var room: RoomData = graph.nodes[id]
		if room.type == RoomData.RoomType.GENERATORE and room.is_active:
			dist[id] = 0
			queue.append(id)
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		var far := graph.network_links(cur)
		for n in graph.get_neighbors(cur, "cavo_energia"):
			var d: int = dist[cur] + 1 + (far[n] if far.has(n) and not graph.has_edge(cur, n, "cavo_energia") else 0)
			if not dist.has(n) or d < dist[n]:
				dist[n] = d
				queue.append(n)
	return dist


func _update_network(dist: Dictionary, tick: bool, was_powered: Dictionary, report: Dictionary) -> void:
	var graph: BaseGraph = GameState.base_graph
	var capacity := 0.0
	var load := 0.0
	var consumers: Array[RoomData] = []
	var batteries: Array[RoomData] = []

	for id in dist:
		var room: RoomData = graph.nodes[id]
		if room.type == RoomData.RoomType.GENERATORE:
			capacity += get_generator_capacity(room)
			room.powered = room.is_active
		elif room.type == RoomData.RoomType.ACCUMULATORE:
			room.powered = room.is_active
			if room.is_active:
				batteries.append(room)
		elif room.is_active and not room.fuse_blown:
			consumers.append(room)
			load += room.get_load_kw()

	# Ordine di taglio: prima le stanze più periferiche e, a parità, le più energivore.
	# Con la priorità attiva l'Hangar salta per ultimo.
	consumers.sort_custom(func(a: RoomData, b: RoomData) -> bool:
		var a_last := GameState.hangar_priority and a.type == RoomData.RoomType.HANGAR
		var b_last := GameState.hangar_priority and b.type == RoomData.RoomType.HANGAR
		if a_last != b_last:
			return b_last
		if dist[a.id] != dist[b.id]:
			return dist[a.id] > dist[b.id]
		if a.get_load_kw() != b.get_load_kw():
			return a.get_load_kw() > b.get_load_kw()
		return a.id > b.id
	)

	# Gli Accumulatori coprono la parte di carico che i Generatori non reggono
	var generated := capacity
	if load > generated:
		var available := 0.0
		for b in batteries:
			available += minf(get_battery_rate(b), b.battery_charge)
		capacity += minf(load - generated, available)

	report["capacity"] += capacity
	report["load"] += load

	var cut := {}
	for room in consumers:
		if load <= capacity:
			break
		load -= room.get_load_kw()
		cut[room.id] = true
		if room.has_ups and room.ups_charge > 0:
			room.powered = true
			report["on_ups"].append(room.id)
			if tick:
				room.ups_charge -= 1
			continue
		report["blackout"].append(room.id)
		if not was_powered.get(room.id, false):
			continue  # Già al buio: nessuna nuova sovratensione
		if room.has_fuse:
			room.fuse_blown = true
			report["fuses_blown"].append(room.id)
		else:
			# Tecnologia Cavi schermati: sovratensioni dimezzate
			room.hp = maxi(room.hp - (SURGE_DAMAGE / 2 if ResearchManager.has("cavi_schermati") else SURGE_DAMAGE), 1)
			report["surged"].append(room.id)

	for room in consumers:
		if cut.has(room.id):
			continue
		room.powered = true
		if tick and room.has_ups:
			room.ups_charge = mini(room.ups_charge + 1, UPS_MAX_CHARGE)

	report["battery_flow"] += _update_batteries(batteries, generated - load, tick)
	for b in batteries:
		report["battery_charge"] += b.battery_charge
		report["battery_max"] += get_battery_storage(b)


static func get_battery_storage(room: RoomData) -> float:
	return BATTERY_STORAGE_PER_LEVEL * room.level * (1.5 if ResearchManager.has("celle_alta_densita") else 1.0)


func get_battery_rate(room: RoomData) -> float:
	return BATTERY_RATE_PER_LEVEL * room.level


## Carica gli Accumulatori con l'eccesso (balance > 0) o li scarica per coprire
## il deficit (balance < 0) del carico rimasto acceso. Solo a ogni ciclo (tick)
## l'energia si sposta davvero; ritorna il flusso totale (kW, + carica / − scarica).
func _update_batteries(batteries: Array[RoomData], balance: float, tick: bool) -> float:
	var flow := 0.0
	for b in batteries:
		if balance > 0.0:
			var take := minf(minf(balance, get_battery_rate(b)), get_battery_storage(b) - b.battery_charge)
			balance -= take
			flow += take
			if tick:
				b.battery_charge += take
		elif balance < 0.0:
			var give := minf(minf(-balance, get_battery_rate(b)), b.battery_charge)
			balance += give
			flow -= give
			if tick:
				b.battery_charge -= give
	return flow
