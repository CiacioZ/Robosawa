# xeno_manager.gd - Tesi Xeno-Biologia: biomassa e infestazioni (GDD §1.1)
# I Generatori sono bioreattori: ogni ciclo consumano Biomassa e, se restano a
# digiuno, non producono. Le Serre alimentate producono Biomassa. Una scorta
# alta attira parassiti: una stanza infestata non lavora e fa ammalare chi c'è
# dentro, e l'infestazione si diffonde lungo i corridoi. Un Addetto Sicurezza
# assegnato alla stanza la bonifica; altrimenti si paga una disinfestazione.
# Con le altre Tesi non succede nulla.
class_name XenoManager
extends Node

const FEED_PER_LEVEL := 1          # Biomassa consumata da ogni Generatore, per livello
const GREENHOUSE_PER_LEVEL := 3    # Biomassa prodotta da ogni Serra alimentata, per livello
const DARK_PER_LEVEL := 1          # al buio la Serra cresce piano: così la base si riprende da sola
const HYDROPONIC_PER_LEVEL := 4    # con le Colture idroponiche
const SYMBIOSIS_MULTIPLIER := 1.15 # Generatori nutriti, con la Simbiosi
const STARTING_BIOMASS := 40
const INFESTATION_THRESHOLD := 50  # sotto questa scorta niente parassiti
const INFESTATION_PER_UNIT := 0.001  # rischio per ciclo per ogni unità oltre la soglia (100 → 5%)
const SPREAD_CHANCE := 0.1         # per stanza infestata, per ciclo, verso un vicino via corridoio
const INFESTED_INJURY := 1         # Salute persa a ciclo da chi è in una stanza infestata
const INFESTED_STRESS := 2
const PEST_CONTROL_COST := 15      # Fondi per una disinfestazione d'emergenza


static func is_active() -> bool:
	return GameState.energy_type == GameData.EnergyType.XENOBIOLOGIA


## Moltiplicatore di un Generatore: 0 se a digiuno o infestato (solo Xeno-Biologia).
static func generator_multiplier(room: RoomData) -> float:
	if not is_active():
		return 1.0
	if not room.fed or room.infested:
		return 0.0
	return SYMBIOSIS_MULTIPLIER if ResearchManager.has("simbiosi") else 1.0


## Biomassa consumata e prodotta in un ciclo con lo stato attuale della base.
static func get_consumption() -> int:
	var total := 0
	for room in GameState.base_graph.nodes.values():
		if room.type == RoomData.RoomType.GENERATORE and room.is_active:
			total += FEED_PER_LEVEL * room.level
	return total


static func get_production() -> int:
	var total := 0
	for room in GameState.base_graph.nodes.values():
		if room.type != RoomData.RoomType.SERRA or not room.is_active or room.infested or not StaffRules.is_staffed(room):
			continue
		# Prima al buio non produceva niente: Generatori a digiuno, Serra spenta, e la base
		# restava ferma per sempre (partita simulata del 2026-12-27)
		var each := DARK_PER_LEVEL
		if room.powered:
			each = HYDROPONIC_PER_LEVEL if ResearchManager.has("colture_idroponiche") else GREENHOUSE_PER_LEVEL
		total += roundi(each * room.level * StaffRules.crew_multiplier(room) * StaffRules.shift_yield(room))
	return total


static func infestation_chance() -> float:
	return maxf(GameState.biomassa - INFESTATION_THRESHOLD, 0) * INFESTATION_PER_UNIT \
		* (0.5 if ResearchManager.has("feromoni") else 1.0)


## Un ciclo di produzione, prima dell'aggiornamento della rete (i Generatori nutriti
## forniscono energia). rolls: numeri casuali in [0, 1) per i test, uno per ogni estrazione.
## Ritorna { produced, consumed, starving: [nomi], infested: [nomi], cleaned: [nomi] }.
func on_cycle(rolls: Array = []) -> Dictionary:
	var report := { "produced": 0, "consumed": 0, "starving": [], "infested": [], "cleaned": [] }
	if not is_active():
		return report
	var graph: BaseGraph = GameState.base_graph

	# Le Serre producono, poi i Generatori mangiano in ordine di costruzione
	report["produced"] = get_production()
	GameState.biomassa += report["produced"]
	var ids: Array = graph.nodes.keys()
	ids.sort()
	for id in ids:
		var room: RoomData = graph.nodes[id]
		if room.type != RoomData.RoomType.GENERATORE:
			continue
		var need := FEED_PER_LEVEL * room.level
		room.fed = not room.is_active or GameState.biomassa >= need
		if room.is_active and room.fed:
			GameState.biomassa -= need
			report["consumed"] += need
		elif room.is_active:
			report["starving"].append(_name(room))

	# Bonifica: un Addetto Sicurezza nella stanza la ripulisce
	for room in graph.nodes.values():
		if room.infested and _has_security(room.id):
			room.infested = false
			report["cleaned"].append(_name(room))

	# Chi è in una stanza infestata si ammala
	for s in GameState.staff:
		var room: RoomData = graph.nodes.get(s.assigned_room_id)
		if room != null and room.infested:
			s.salute = clampi(s.salute - INFESTED_INJURY, 0, 100)
			s.stress = clampi(s.stress + INFESTED_STRESS, 0, 100)

	# Diffusione lungo i corridoi
	for id in ids:
		var room: RoomData = graph.nodes[id]
		if not room.infested or _roll(rolls) >= SPREAD_CHANCE:
			continue
		var clean: Array = graph.get_neighbors(id, "corridoio", BaseGraph.TUBO).filter(func(n): return not graph.nodes[n].infested)
		if not clean.is_empty():
			var next: int = clean[randi() % clean.size()]
			var factor := graph.spread_factor(id, next)
			if factor < 1.0 and _roll(rolls) >= factor:
				continue         # il corridoio li ha fermati
			var target: RoomData = graph.nodes[next]
			target.infested = true
			report["infested"].append(_name(target))

	# Nuova infestazione dalla Biomassa accumulata: parte da una Serra, se c'è
	if _roll(rolls) < infestation_chance():
		var candidates: Array = graph.nodes.values().filter(func(r): return not r.infested)
		var greenhouses: Array = candidates.filter(func(r): return r.type == RoomData.RoomType.SERRA)
		if not greenhouses.is_empty():
			candidates = greenhouses
		if not candidates.is_empty():
			var target: RoomData = candidates[randi() % candidates.size()]
			target.infested = true
			report["infested"].append(_name(target))
	return report


## Disinfestazione d'emergenza di una stanza, a pagamento.
func pest_control(room_id: int) -> bool:
	var room: RoomData = GameState.base_graph.nodes.get(room_id)
	if room == null or not room.infested or GameState.resources["fondi"] < PEST_CONTROL_COST:
		return false
	GameState.resources["fondi"] -= PEST_CONTROL_COST
	room.infested = false
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return true


func _has_security(room_id: int) -> bool:
	for s in GameState.staff:
		if s.assigned_room_id == room_id and s.role == StaffData.Role.ADDETTO_SICUREZZA:
			return true
	return false


func _roll(rolls: Array) -> float:
	return rolls.pop_front() if not rolls.is_empty() else randf()


func _name(room: RoomData) -> String:
	return "%s (ID %d)" % [RoomData.RoomType.keys()[room.type].capitalize(), room.id]
