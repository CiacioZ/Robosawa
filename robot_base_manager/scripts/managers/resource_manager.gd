# resource_manager.gd - Gestisce la produzione di risorse con tutti i modificatori
class_name ResourceManager
extends Node

## Emesso a ogni ciclo di produzione: scandisce i cicli di lavoro del personale.
signal cycle_completed
## Emesso a ogni ciclo dopo gli stipendi: paid è false se i Fondi non bastavano.
signal payroll_processed(paid: bool)
## Emesso all'inizio di ogni ciclo, prima della produzione: la rete energetica si aggiorna qui.
signal cycle_started

const BASE_PRODUCTION_INTERVAL := 5.0  # secondi
var production_timer: float = 0.0

# Fonderia: trasforma Energia in Leghe (per livello, per ciclo)
## Dati del Laboratorio per livello a ciclo, prima dei modificatori. Era 1: alzato il
## 2026-11-13 perché con il personale obbligatorio la base produceva un terzo dei Dati
## di prima e il Robot arrivava all'assalto finale indebolito.
const LAB_DATA_PER_LEVEL := 2.0
const FONDERIA_METAL_PER_LEVEL := 2.5
const FONDERIA_ENERGY_PER_LEVEL := 1.0   # era 2: con un Generatore in più la base minima si regge
# Riparazione del Robot (GDD §2.1, §3.3): l'Officina è la stanza del Robot e ripara
# quello danneggiato consumando Leghe; non produce niente (le Leghe le fa la Fonderia)
const REPAIR_HP_PER_LEVEL := 3.0     # quanto si lavora a ciclo per livello di Officina
## Riparare il Robot è un lavoro lungo: HP ridati con quel lavoro, su un Robot da cento (uno più grosso si
## ripara nello stesso tempo: conta la parte). Fino al 2026-12-31 era 1, e il Robot tornava sempre intero
## prima dell'attacco dopo: i danni non contavano
const REPAIR_PACE := 0.11
## Qui la grandezza della stanza conta poco, un decimo in più a livello, e la Meccanica la metà che negli
## altri lavori: quello che conta sono i turni coperti. Se no un'Officina al massimo farebbe sempre in
## tempo, e i ricambi non servirebbero a niente
const REPAIR_LEVEL_GAIN := 0.1
const REPAIR_SKILL_DIVISOR := 20.0
## Finché il Robot è sotto questa parte degli HP i pezzi rotti si cambiano interi, e si va più in fretta:
## dopo una sconfitta si riparte ammaccati, non a pezzi
const REPAIR_ROUGH := 0.5
const REPAIR_ROUGH_PACE := 2.0
## Che parte degli HP torna in un minuto al primo livello, in centesimi, con un Tecnico di turno: per i testi
const REPAIR_PER_MINUTE := REPAIR_HP_PER_LEVEL * REPAIR_PACE * Schedule.SHIFT_YIELD * 60.0 / BASE_PRODUCTION_INTERVAL
const REPAIR_METAL_PER_HP := 0.5     # Leghe per HP riparato
## Ogni Tecnico Hangar in Officina accelera la riparazione di Meccanica / questo valore
## (Meccanica 5 → +50%); chi è in Officina non conta come staff di lancio in Hangar
const REPAIR_MECHANICS_DIVISOR := 10.0
const XENO_HANGAR_REGEN := 0.34      # Xeno-Biologia: HP rigenerati a ciclo, gratis, su un Robot da cento

const PRODUCED_RESOURCE := {
	RoomData.RoomType.GENERATORE: "energia",
	RoomData.RoomType.LABORATORIO: "dati",
	RoomData.RoomType.FONDERIA: "leghe",
}

# Fondi (GDD §2.1): finanziamento fisso in entrata a ogni ciclo, stipendi in uscita
const FUNDING_PER_CYCLE := 20

## Tesi Quantistica: fattore casuale dell'Energia, estratto a ogni ciclo
var quantum_factor: float = 1.0
## Da dove viene e dove va ogni risorsa in un ciclo, in media nelle ultime 24 ore: tra giorno e
## notte cambia chi lavora, e l'ultima ora da sola ingannerebbe. La leggono la barra in alto, il
## manuale e i consigli: risorsa → { voce: quantità }.
var flow: Dictionary:
	get:
		if _mean.is_empty():
			_mean = _average()
		return _mean
var _mean := {}
var _hours: Array[Dictionary] = [_blank()]      # il bilancio di ogni ora, l'ultima in coda
## Energia pagata dalle stanze nell'ultimo ciclo, e stanze rimaste al buio perché
## l'Energia non bastava (si azzera a ogni ciclo, la usa la vista per avvisare)
var last_upkeep: float = 0.0
var unpaid_rooms: Array[int] = []
## Il Robot è fuori in combattimento: non si ripara (lo imposta la vista della base)
var robot_away := false
## HP riparati e Leghe spese nell'ultimo ciclo (per l'interfaccia)
var last_repair := { "hp": 0, "leghe": 0.0 }
## Un carico della navicella di supporto è pronto (SupportShip.LOADS)
signal load_ready(id: String)
## L'Armeria ha finito un'arma (Armory.PLANS)
signal weapon_ready(id: String)
## L'Officina ha finito un ricambio (SpareParts)
signal part_ready
## La macchina del Progetto Finale va avanti (FinalProject.on_cycle), "fatto" = un blocco è pronto in Officina
signal project_moved(event: String)
## Il lavoro cominciato da chi ripara il Robot (persona, o stanza che lavora da sola → parte di HP):
## si va piano, e gli HP sono interi
var _filings := {}
var _growth := 0.0        # lo stesso per il Robot organico, che si rigenera da solo


func _process(delta: float) -> void:
	production_timer += delta
	if production_timer >= BASE_PRODUCTION_INTERVAL:
		production_timer -= BASE_PRODUCTION_INTERVAL
		if GameState.energy_type == GameData.EnergyType.QUANTISTICA:
			# Gli Stabilizzatori restringono l'oscillazione attorno al 100%
			var spread := QuantumManager.energy_spread()
			quantum_factor = randf_range(1.0 - spread, 1.0 + spread)
		GameState.day_cycle += 1
		unpaid_rooms = []
		if _hours.back() != _blank():
			_hours.append(_blank())
		if _hours.size() > Schedule.HOURS:
			_hours.pop_front()
		if GameState.base_graph != null:
			GameState.base_graph.clear_rubble()
		cycle_started.emit()
		_produce_all_rooms()
		payroll_processed.emit(process_payroll())
		cycle_completed.emit()


## Incassa il finanziamento e paga gli stipendi finché i Fondi bastano: chi resta
## senza finisce in GameState.unpaid_staff. Ritorna true se sono stati pagati tutti.
func process_payroll() -> bool:
	# Finanziamento dalle regioni della mappa (GDD §6.3), ridotto dal loro Panico
	var funding: int = WorldManager.funding() if WorldManager.is_active() else FUNDING_PER_CYCLE
	GameState.resources["fondi"] += funding
	_note("fondi", "Finanziamento dalle regioni", funding)
	GameState.unpaid_staff = []
	for s in GameState.staff:
		if GameState.resources["fondi"] >= s.get_salary():
			GameState.resources["fondi"] -= s.get_salary()
			_note("fondi", "Stipendi", -s.get_salary())
		else:
			GameState.unpaid_staff.append(s.id)
	GameState.resources_changed.emit()
	return GameState.unpaid_staff.is_empty()


## Segna una voce del bilancio di quest'ora.
func _note(resource: String, voice: String, amount: float) -> void:
	var hour: Dictionary = _hours.back()[resource]
	hour[voice] = hour.get(voice, 0.0) + amount
	_mean = {}


static func _blank() -> Dictionary:
	return { "energia": {}, "leghe": {}, "dati": {}, "fondi": {} }


func _average() -> Dictionary:
	var result := _blank()
	for hour in _hours:
		for resource: String in hour:
			for voice: String in hour[resource]:
				result[resource][voice] = result[resource].get(voice, 0.0) + hour[resource][voice] / _hours.size()
	return result


## Il saldo di una risorsa in un minuto, in media nelle ultime 24 ore (senza spese e scontri).
func per_minute(resource: String) -> float:
	var total := 0.0
	for voice in flow[resource]:
		total += flow[resource][voice]
	return total * 60.0 / BASE_PRODUCTION_INTERVAL


func _produce_all_rooms() -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return

	var energy_network := graph.get_energy_network()

	# Prima producono i Generatori, poi ogni stanza accesa paga il suo consumo di Energia:
	# chi non può pagare resta al buio per questo ciclo (l'Hangar per primo se ha la priorità)
	var order: Array = graph.nodes.keys()
	order.sort_custom(func(a, b): return _upkeep_priority(graph.nodes[a]) < _upkeep_priority(graph.nodes[b]))
	last_upkeep = 0.0
	last_repair = { "hp": 0, "leghe": 0.0 }
	_regenerate_robot()
	for room_id in order:
		var room: RoomData = graph.nodes[room_id]
		if not _is_working(room, room_id, energy_network):
			continue
		if room.type != RoomData.RoomType.GENERATORE:
			continue
		var production := calculate_room_production(room_id)
		for resource_type in production:
			GameState.resources[resource_type] += production[resource_type]
			_note(resource_type, "Generatori", production[resource_type])
	for room_id in order:
		var room: RoomData = graph.nodes[room_id]
		if not room.is_active or not room.powered or room_id not in energy_network:
			continue
		var upkeep := room.get_energy_upkeep()
		if upkeep <= 0.0:
			continue
		if GameState.resources["energia"] < upkeep:
			room.powered = false
			unpaid_rooms.append(room_id)
			continue
		GameState.resources["energia"] -= upkeep
		last_upkeep += upkeep
		_note("energia", "Consumo delle stanze", -upkeep)

	# Le Officine riparano il Robot danneggiato, preparano i carichi della navicella di supporto, i
	# blocchi del Progetto Finale e i ricambi, prima che le altre stanze spendano le Leghe
	var loads := load_jobs()
	var builders := block_crew()
	var idle := parts_crew()
	_repair_robot()
	_make_loads(loads)
	_make_blocks(builders)
	_make_parts(idle)
	var forged := Armory.forge(roundi(forge_rate()))
	if forged != "":
		weapon_ready.emit(forged)
	for room_id in order:
		var room: RoomData = graph.nodes[room_id]
		if room.type == RoomData.RoomType.GENERATORE or not _is_working(room, room_id, energy_network):
			continue

		# Le stanze con consumi producono solo se le risorse bastano
		var consumption := get_room_consumption(room_id)
		var affordable := true
		for resource_type in consumption:
			if GameState.resources[resource_type] < consumption[resource_type]:
				affordable = false
		if not affordable:
			continue
		for resource_type in consumption:
			GameState.resources[resource_type] -= consumption[resource_type]
			_note(resource_type, "Fonderia", -consumption[resource_type])

		var production := calculate_room_production(room_id)
		for resource_type in production:
			GameState.resources[resource_type] += production[resource_type]
			_note(resource_type, "Laboratori" if room.type == RoomData.RoomType.LABORATORIO else "Fonderia", production[resource_type])

	var data: float = GameState.resources["dati"]
	for event in FinalProject.on_cycle(roundi(mount_rate())):
		project_moved.emit(event)
	if GameState.resources["dati"] < data:
		_note("dati", "Studio del nucleo", GameState.resources["dati"] - data)
	GameState.resources_changed.emit()


## HP che un'Officina ripara in un ciclo: la somma di quello che fanno i suoi addetti (repair_jobs),
## o quello che farebbero, se il Robot è integro.
func repair_rate(room_id: int) -> float:
	var total := 0.0
	for job: Dictionary in repair_jobs([room_id]):
		total += job["rate"]
	return total


## Chi ripara che cosa in quest'ora. Ogni addetto lavora a un elemento del Robot per volta, il più
## malridotto che nessun altro ha già preso: due persone vanno il doppio più in fretta, se ci sono
## due elementi da riparare. Ognuno fa mending(livello della stanza), più la sua Meccanica, con i
## modificatori del lavoro (stato del personale, Armonia, caratteri, Automazione), e il doppio finché il
## Robot è sotto la metà.
## Chi sta preparando un carico della navicella di supporto (load_jobs) intanto non ripara.
## Ritorna [{ room, staff, element, rate }], con staff null se la stanza lavora da sola.
func repair_jobs(workshops: Array = repair_workshops()) -> Array:
	var jobs := []
	var robot: RobotData = GameState.robot
	if robot == null:
		return jobs
	var crew := workshop_crew(workshops)
	if robot.is_damaged() and blocks_first():
		return jobs
	if robot.is_damaged() and GameState.support["first"]:
		crew = crew.slice(load_jobs(workshops).size())
	var work := robot.damaged_elements() if robot.is_damaged() else robot.elements()
	for i in mini(crew.size(), work.size()):
		crew[i]["element"] = work[i]
		var level: int = GameState.base_graph.nodes[crew[i]["room"]].level
		var skill: float = crew[i]["staff"].stats.get("meccanica", 0) if crew[i]["staff"] != null else 0.0
		crew[i]["rate"] *= mending(level) / (REPAIR_HP_PER_LEVEL * level) * (1.0 + skill / REPAIR_SKILL_DIVISOR) / (1.0 + skill / REPAIR_MECHANICS_DIVISOR) \
			* (REPAIR_ROUGH_PACE if robot.integrity() < REPAIR_ROUGH else 1.0)
		jobs.append(crew[i])
	return jobs


## HP che ridà al Robot in un'ora un'Officina di quel livello.
static func mending(level: int) -> float:
	return REPAIR_HP_PER_LEVEL * REPAIR_PACE * (1.0 + REPAIR_LEVEL_GAIN * (level - 1)) * GameState.robot.max_hp / 100.0


## Chi prepara i carichi della navicella di supporto: con «prima i carichi» i più svelti, se no chi
## non ha più niente da riparare. Un carico per volta ciascuno. Ritorna [{ room, staff, load, rate }].
func load_jobs(workshops: Array = repair_workshops()) -> Array:
	var jobs := []
	var loads := SupportShip.to_make().filter(func(id): return GameState.support["work"].has(id) \
		or GameState.resources["leghe"] >= SupportShip.LOADS[id]["metal"])
	if loads.is_empty() or blocks_first():
		return jobs
	var crew := workshop_crew(workshops)
	var robot: RobotData = GameState.robot
	if robot != null and robot.is_damaged() and not robot_away and not GameState.support["first"]:
		crew = crew.slice(robot.damaged_elements().size())
	for i in mini(crew.size(), loads.size()):
		crew[i]["load"] = loads[i]
		jobs.append(crew[i])
	return jobs


## Chi fa i blocchi del Progetto Finale: tutti, con «prima i blocchi», se no chi non ha più niente da
## riparare né carichi da preparare. Più persone lavorano allo stesso blocco. Ritorna come workshop_crew.
func block_crew(workshops: Array = repair_workshops()) -> Array:
	if not FinalProject.wants_blocks():
		return []
	var crew := workshop_crew(workshops)
	if blocks_first():
		return crew
	var robot: RobotData = GameState.robot
	var busy := load_jobs(workshops).size()
	if robot != null and robot.is_damaged() and not robot_away:
		busy += repair_jobs(workshops).size()
	return crew.slice(busy)


## Chi fa i ricambi: chi non ha proprio altro da fare. Tutti insieme sullo stesso. Come workshop_crew.
func parts_crew(workshops: Array = repair_workshops()) -> Array:
	if FinalProject.wants_blocks() or not SpareParts.wants():
		return []
	var robot: RobotData = GameState.robot
	var busy := load_jobs(workshops).size()
	if robot != null and robot.is_damaged() and not robot_away:
		busy += repair_jobs(workshops).size()
	return workshop_crew(workshops).slice(busy)


## L'ordine del giocatore: prima i blocchi per il Cantiere, poi il Robot e i carichi.
func blocks_first() -> bool:
	return GameState.project["first"] and FinalProject.wants_blocks()


## Quanto montano in un'ora i Manutentori di turno nel Cantiere (FinalProject.MOUNT_WORK a blocco).
func mount_rate() -> float:
	if not FinalProject.is_working():
		return 0.0
	var site := FinalProject.site()
	var hands := StaffRules.workers(site)
	if hands.is_empty():
		hands = [null]           # solo nei test con le stanze che lavorano da sole
	var rate := 0.0
	for s: StaffData in hands:
		rate += FinalProject.MOUNT_RATE * (1.0 + (s.stats.get(FinalProject.MOUNT_SKILL, 0) / FinalProject.MOUNT_SKILL_DIVISOR if s != null else 0.0))
	return _apply_work_modifiers(rate * StaffRules.shift_yield(site), site.id)


## Quanto lavora in un'ora l'Armeria: come l'Officina, tutti sulla stessa arma.
func forge_rate() -> float:
	var room := Armory.room()
	if room == null or not _is_operational(room, room.id, GameState.base_graph.get_energy_network()):
		return 0.0
	return workshop_crew([room.id]).reduce(func(sum, c): return sum + c["rate"], 0.0)


## Gli addetti delle Officine di turno adesso, dal più svelto: [{ room, staff, rate }].
func workshop_crew(workshops: Array = repair_workshops()) -> Array:
	var crew := []
	for id: int in workshops:
		var room: RoomData = GameState.base_graph.nodes[id]
		var rate := REPAIR_HP_PER_LEVEL * room.level * StaffRules.shift_yield(room)
		var hands := StaffRules.workers(room)
		if hands.is_empty():
			hands = [null]
		for s: StaffData in hands:
			crew.append({ "room": id, "staff": s,
				"rate": _apply_work_modifiers(rate * (1.0 + (s.stats.get("meccanica", 0) / REPAIR_MECHANICS_DIVISOR if s != null else 0.0)), id) })
	crew = crew.filter(func(c): return c["rate"] > 0.0)
	crew.sort_custom(func(x, y): return x["rate"] > y["rate"])
	return crew


## Bonus dei Tecnici Hangar assegnati all'Officina: somma della loro Meccanica / 10.
func repair_crew_bonus(room_id: int) -> float:
	var bonus := 0.0
	for staff_id in GameState.base_graph.nodes[room_id].assigned_staff:
		var staff := _get_staff_by_id(staff_id)
		if staff != null and staff.role == StaffData.Role.TECNICO_HANGAR:
			bonus += staff.stats.get("meccanica", 0) / REPAIR_MECHANICS_DIVISOR
	return bonus


## A che punto sarà il Robot al prossimo attacco, da 0 a 1, con gli orari di adesso: di notte un'Officina
## con un Tecnico solo si ferma. Una stima: non conta ricambi, stanchezza e imprevisti.
func repaired_by_next_attack() -> float:
	var robot: RobotData = GameState.robot
	if robot == null or not robot.is_damaged():
		return 1.0
	if blocks_first():
		return robot.integrity()
	var hp := float(robot.hp)
	var shops := repair_workshops(false)
	var most := robot.damaged_elements().size()
	for hour in GameState.attack_timer:
		var rates: Array[float] = []
		for id: int in shops:
			var room: RoomData = GameState.base_graph.nodes[id]
			for s: StaffData in Schedule.posted(room) if StaffRules.enforced else [null]:
				if s == null or Schedule.task_at(s, Schedule.now() + hour + 1) == "":
					rates.append(mending(room.level) * (Schedule.SHIFT_YIELD if StaffRules.enforced and Schedule.enforced else 1.0) \
						* (1.0 + (s.stats.get("meccanica", 0) / REPAIR_SKILL_DIVISOR if s != null else 0.0)))
		rates.sort()
		hp += rates.slice(-most).reduce(func(sum, r): return sum + r, 0.0) * (REPAIR_ROUGH_PACE if hp < robot.max_hp * REPAIR_ROUGH else 1.0)
	hp = minf(hp, robot.hp + GameState.resources["leghe"] / REPAIR_METAL_PER_HP)
	if GameState.energy_type == GameData.EnergyType.XENOBIOLOGIA:
		hp += XENO_HANGAR_REGEN * robot.max_hp / 100.0 * GameState.attack_timer
	return clampf(hp / robot.max_hp, robot.integrity(), 1.0)


## Un'ora di lavoro delle Officine sul Robot: consuma Leghe, si ferma agli HP massimi. Chi finisce il
## suo elemento passa al prossimo libero. Ritorna gli HP riparati.
func _repair_robot() -> int:
	var robot: RobotData = GameState.robot
	if robot == null or robot_away or not robot.is_damaged():
		return 0
	var affordable := int(GameState.resources["leghe"] / REPAIR_METAL_PER_HP)
	var jobs := repair_jobs()
	var taken := jobs.map(func(j): return j["element"]["name"])
	var total := 0
	for job: Dictionary in jobs:
		var element: Dictionary = job["element"]
		var hand: int = job["staff"].id if job["staff"] != null else -job["room"]
		var work: float = job["rate"] + _filings.get(hand, 0.0)
		_filings[hand] = work - int(work)
		var left := mini(int(work), affordable - total)
		while left > 0 and not element.is_empty():
			var done := robot.mend(element, left)
			left -= done
			total += done
			element = {}
			for other: Dictionary in robot.damaged_elements():
				if other["name"] not in taken:
					element = other
					taken.append(other["name"])
					break
	if total <= 0:
		return 0
	GameState.resources["leghe"] -= total * REPAIR_METAL_PER_HP
	_note("leghe", "Riparazione del Robot", -total * REPAIR_METAL_PER_HP)
	last_repair["hp"] += total
	last_repair["leghe"] += total * REPAIR_METAL_PER_HP
	return total


## Un'ora di lavoro sui carichi. Chi ne finisce uno comincia il prossimo che nessuno ha preso.
func _make_loads(jobs: Array) -> void:
	var taken := jobs.map(func(j): return j["load"])
	for job: Dictionary in jobs:
		var left := roundi(job["rate"])
		var id: String = job["load"]
		while left > 0 and id != "":
			var done := SupportShip.prepare(id, left)
			if done["metal"] > 0:
				_note("leghe", "Carichi della navicella", -done["metal"])
			if not done["done"]:
				break
			left = done["left"]
			load_ready.emit(id)
			id = ""
			for other: String in SupportShip.to_make():
				if other not in taken:
					id = other
					taken.append(other)
					break


## Un'ora di lavoro sui ricambi del Magazzino.
func _make_parts(crew: Array) -> void:
	var total: float = crew.reduce(func(sum, job): return sum + job["rate"], 0.0)
	if total <= 0.0:
		return
	var done := SpareParts.prepare(roundi(total))
	if done["metal"] > 0:
		_note("leghe", "Ricambi per il Magazzino", -done["metal"])
	for i in done["made"]:
		part_ready.emit()


## Un'ora di lavoro sui blocchi del Progetto Finale.
func _make_blocks(crew: Array) -> void:
	var total := 0.0
	for job: Dictionary in crew:
		total += job["rate"]
	if total <= 0.0:
		return
	var done := FinalProject.make_blocks(roundi(total))
	if done["metal"] > 0:
		_note("leghe", "Blocchi del Progetto Finale", -done["metal"])
	for i in done["made"]:
		project_moved.emit("fatto")


## Xeno-Biologia: il Robot organico si rigenera da solo, lentamente e gratis.
func _regenerate_robot() -> void:
	var robot: RobotData = GameState.robot
	if robot == null or robot_away or not robot.is_damaged() \
			or GameState.energy_type != GameData.EnergyType.XENOBIOLOGIA:
		return
	_growth += XENO_HANGAR_REGEN * robot.max_hp / 100.0
	var hp := mini(int(_growth), robot.max_hp - robot.hp)
	_growth -= int(_growth)
	robot.hp += hp
	last_repair["hp"] += hp


## Officine che possono riparare il Robot: accese, alimentate, agibili e, se right_now, con qualcuno di turno.
func repair_workshops(right_now := true) -> Array[int]:
	var result: Array[int] = []
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return result
	var network := graph.get_energy_network()
	for id in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if room.type == RoomData.RoomType.OFFICINA and _is_operational(room, id, network, right_now):
			result.append(id)
	return result


## Vero se la stanza può lavorare in questo ciclo: accesa, collegata, alimentata e agibile.
func _is_operational(room: RoomData, room_id: int, energy_network: Array[int], right_now := true) -> bool:
	if not room.is_active or room_id not in energy_network or not room.powered:
		return false
	# Una stanza infestata (Xeno-Bio), allagata (Sottomarino), squarciata (Stazione Spaziale) o
	# con gli intrusi dentro non lavora, e nemmeno una senza nessuno di turno (il Generatore va avanti da sé)
	return not (room.infested or room.flooded or room.breached or room.invaded) \
		and (StaffRules.is_staffed(room) if room.type == RoomData.RoomType.GENERATORE or not right_now else StaffRules.is_manned(room))


## Vero se la stanza produce una risorsa in questo ciclo.
func _is_working(room: RoomData, room_id: int, energy_network: Array[int]) -> bool:
	return _is_operational(room, room_id, energy_network) and PRODUCED_RESOURCE.has(room.type)


## Ordine in cui le stanze pagano l'Energia: gli hangar per primi se hanno la priorità.
func _upkeep_priority(room: RoomData) -> int:
	if LaunchBays.is_hangar(room) and GameState.hangar_priority:
		return -1
	return room.id


## Energia consumata dalle stanze a ogni ciclo (tutte quelle accese e alimentate).
static func total_upkeep() -> float:
	var total := 0.0
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return total
	for room in graph.nodes.values():
		if room.is_active and room.powered:
			total += room.get_energy_upkeep()
	return total


## Calcola la produzione di una stanza con tutti i modificatori applicati in catena.
## Ritorna { tipo_risorsa: quantità } (es. { "energia": 4.5 })
func calculate_room_production(room_id: int) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not graph.nodes.has(room_id):
		return {}

	var room: RoomData = graph.nodes[room_id]

	if not PRODUCED_RESOURCE.has(room.type):
		return {}

	var resource_type: String = PRODUCED_RESOURCE[room.type]
	var value: float = _get_base_production(room)

	# Catena di modificatori: prima di tutto, se c'è qualcuno di turno e quanto è bravo
	value *= StaffRules.shift_yield(room)
	value = _apply_staff_bonus(value, room_id)
	value = _apply_staff_condition(value, room_id)
	value = _apply_energy_type_modifier(value, resource_type)
	value = _apply_biome_modifier(value, resource_type)
	value = _apply_magnetic_modifier(value, room_id)
	value = _apply_harmony_modifier(value)
	value = _apply_personality_modifiers(value, room_id)
	# Tecnologia Automazione: +15% in tutte le stanze
	if ResearchManager.has("automazione"):
		value *= 1.15

	return { resource_type: value }


## Modificatori del lavoro che non dipendono dalla risorsa prodotta: stato del personale,
## Armonia, caratteri e Automazione (li usa la riparazione del Robot in Officina).
func _apply_work_modifiers(value: float, room_id: int) -> float:
	value = _apply_staff_condition(value, room_id)
	value = _apply_harmony_modifier(value)
	value = _apply_personality_modifiers(value, room_id)
	if ResearchManager.has("automazione"):
		value *= 1.15
	return value


## Consumo per ciclo di una stanza: { tipo_risorsa: quantità }.
## Fonderia → FONDERIA_ENERGY_PER_LEVEL × L Energia; le altre stanze non consumano.
func get_room_consumption(room_id: int) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not graph.nodes.has(room_id):
		return {}
	var room: RoomData = graph.nodes[room_id]
	if room.type == RoomData.RoomType.FONDERIA:
		return { "energia": FONDERIA_ENERGY_PER_LEVEL * room.level * (Schedule.SHIFT_YIELD if Schedule.enforced else 1.0) }
	return {}


## Produzione base: Generatore → 2×L, Laboratorio → LAB_DATA_PER_LEVEL×L, Fonderia → FONDERIA_METAL_PER_LEVEL×L
func _get_base_production(room: RoomData) -> float:
	match room.type:
		RoomData.RoomType.GENERATORE:
			return 2.0 * room.level
		RoomData.RoomType.LABORATORIO:
			return LAB_DATA_PER_LEVEL * room.level
		RoomData.RoomType.FONDERIA:
			return FONDERIA_METAL_PER_LEVEL * room.level
		_:
			return 0.0


## Bonus personale assegnato:
## - Pilota in Generatore/Laboratorio → +50%
## - Tecnico_Laboratorio in Laboratorio → +50%
func _apply_staff_bonus(base: float, room_id: int) -> float:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not graph.nodes.has(room_id):
		return base

	var room: RoomData = graph.nodes[room_id]
	var multiplier := 1.0

	for staff_id in room.assigned_staff:
		var staff := _get_staff_by_id(staff_id)
		if staff == null:
			continue

		# Pilota assegnato a Generatore o Laboratorio → +50%
		if staff.role == StaffData.Role.PILOTA:
			if room.type == RoomData.RoomType.GENERATORE or room.type == RoomData.RoomType.LABORATORIO:
				multiplier += 0.5

		# Tecnico_Laboratorio assegnato a Laboratorio → +50%
		if staff.role == StaffData.Role.TECNICO_LABORATORIO:
			if room.type == RoomData.RoomType.LABORATORIO:
				multiplier += 0.5

	# Addetti oltre il primo: +25% ciascuno (nel Laboratorio vale già il bonus dei Tecnici)
	if room.type != RoomData.RoomType.LABORATORIO:
		multiplier *= StaffRules.crew_multiplier(room)
	return base * multiplier


## Tesi Magnetica (polarità, interferenza sui Laboratori vicini) e Xeno-Biologia
## (Generatori a digiuno o infestati non producono).
func _apply_magnetic_modifier(value: float, room_id: int) -> float:
	var room: RoomData = GameState.base_graph.nodes[room_id]
	if room.type == RoomData.RoomType.GENERATORE:
		return value * MagneticManager.generator_multiplier(room_id) * XenoManager.generator_multiplier(room)
	if room.type == RoomData.RoomType.LABORATORIO and MagneticManager.is_interfered(room_id):
		return value * MagneticManager.INTERFERENCE_LAB
	return value


## Personale stanco o stressato rende meno: produzione × rendimento medio
## di chi lavora nella stanza (StaffData.get_work_efficiency, zero chi sciopera).
## Stanze vuote invariate.
func _apply_staff_condition(value: float, room_id: int) -> float:
	var room: RoomData = GameState.base_graph.nodes[room_id]
	if room.assigned_staff.is_empty():
		return value
	var total := 0.0
	var count := 0
	for staff_id in room.assigned_staff:
		var staff := _get_staff_by_id(staff_id)
		if staff != null:
			total += staff.get_work_efficiency()
			count += 1
	return value * (total / count) if count > 0 else value


## Modificatore della Tesi sull'Energia: Nucleare +25%, Psicotronica in base
## alla Sanità Mentale, Quantistica casuale a ogni ciclo. Le altre risorse non cambiano.
func _apply_energy_type_modifier(value: float, resource_type: String) -> float:
	if resource_type != "energia":
		return value
	value *= GameData.thesis_energy_multiplier(GameState.energy_type, GameState.sanita, GameState.is_daytime(),
		ResearchManager.has("specchi_orbitali"))
	if GameState.energy_type == GameData.EnergyType.QUANTISTICA:
		value *= quantum_factor
	return value


## Modificatore del Bioma sull'Energia: Sottomarino +15%, Stazione Spaziale +20% con Fotonica.
func _apply_biome_modifier(value: float, resource_type: String) -> float:
	if resource_type != "energia":
		return value
	return value * GameData.biome_energy_multiplier(GameState.base_type, GameState.energy_type)


## Modificatore Armonia secondo la tabella:
## 0 → -30%, 1-24 → -20%, 25-75 → 0%, 76-99 → +10%, 100 → +15%
func _apply_harmony_modifier(value: float) -> float:
	var armonia: int = GameState.armonia

	if armonia == 0:
		return value * 0.70
	elif armonia >= 1 and armonia <= 24:
		return value * 0.80
	elif armonia >= 25 and armonia <= 75:
		return value  # nessun modificatore
	elif armonia >= 76 and armonia <= 99:
		return value * 1.10
	else:  # armonia == 100
		return value * 1.15


## Modificatori di personalità:
## - Tratto compatibile con stanza → +20% (Req 1.11)
## - Tratto incompatibile con stanza → -10% (Req 1.12)
## - Personale cooperativo con colleghi → +10% (Req 1.13)
## - Personale incompatibile tra loro → -10% per coppia (Req 1.14)
func _apply_personality_modifiers(value: float, room_id: int) -> float:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not graph.nodes.has(room_id):
		return value

	var room: RoomData = graph.nodes[room_id]
	var staff_list: Array[StaffData] = []

	for staff_id in room.assigned_staff:
		var staff := _get_staff_by_id(staff_id)
		if staff != null:
			staff_list.append(staff)

	if staff_list.is_empty():
		return value

	var multiplier := 1.0

	# Per ogni membro del personale, controlla compatibilità tratto-stanza
	for staff in staff_list:
		multiplier += _get_trait_room_modifier(staff, room)

	# Bonus cooperativo: personale con tratto COOPERATIVO e colleghi nella stanza (Req 1.13)
	for staff in staff_list:
		if _has_trait(staff, StaffData.Trait.COOPERATIVO) and staff_list.size() > 1:
			multiplier += 0.10

	# Malus coppie incompatibili (Req 1.14) e relazione di ogni coppia (GDD §4.2)
	for i in range(staff_list.size()):
		for j in range(i + 1, staff_list.size()):
			if not staff_list[i].is_compatible_with(staff_list[j]):
				multiplier -= 0.10
			var relation := RelationsManager.get_relation(staff_list[i].id, staff_list[j].id)
			multiplier += (relation - RelationsManager.DEFAULT) * RelationsManager.PRODUCTION_PER_POINT

	return value * multiplier


## Calcola il modificatore tratto-stanza per un singolo membro del personale.
## Tratto compatibile con stanza → +20%, incompatibile → -10%
func _get_trait_room_modifier(staff: StaffData, room: RoomData) -> float:
	var modifier := 0.0

	for trait_val in [staff.primary_trait, staff.secondary_trait]:
		if not StaffData.TRAIT_COMPATIBILITY.has(trait_val):
			continue

		var compat: Dictionary = StaffData.TRAIT_COMPATIBILITY[trait_val]

		# Controlla se il tratto ha bonus_rooms e la stanza è tra quelle
		if compat.has("bonus_rooms"):
			if room.type in compat["bonus_rooms"]:
				modifier += 0.20
			# Se il tratto ha bonus_rooms ma la stanza NON è tra quelle,
			# non è necessariamente incompatibile (solo se esplicitamente definito)

		# Controlla malus_condition "multi_staff" per SOLITARIO
		if compat.has("malus_condition") and compat["malus_condition"] == "multi_staff":
			var staff_in_room := room.assigned_staff.size()
			if staff_in_room > 1:
				modifier -= 0.10

	return modifier


## Verifica se un membro del personale ha un dato tratto (primario o secondario)
func _has_trait(staff: StaffData, trait_val: StaffData.Trait) -> bool:
	return staff.primary_trait == trait_val or staff.secondary_trait == trait_val


## Cerca un membro del personale per ID nell'array globale
func _get_staff_by_id(staff_id: int) -> StaffData:
	for staff in GameState.staff:
		if staff.id == staff_id:
			return staff
	return null
