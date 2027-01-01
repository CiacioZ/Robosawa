# quantum_manager.gd - Tesi Quantistica: anomalie e stabilizzatori (GDD §1.1)
# A ogni ciclo, senza preavviso, può scattare un'anomalia:
#   - Teletrasporto: due stanze della stessa larghezza si scambiano di posto (porte,
#     corridoi e cavi restano al posto, il personale segue la stanza, quindi cambiano
#     percorsi e reti elettriche);
#   - Gravità invertita: per qualche ciclo il personale si stanca di più e lo
#     Scramble Time raddoppia.
# Ogni livello di Stabilizzatore Quantistico alimentato riduce la probabilità
# delle anomalie e restringe l'oscillazione della produzione di energia.
# Con le altre Tesi non succede nulla.
class_name QuantumManager
extends Node

enum Anomaly { TELETRASPORTO, GRAVITA }

const ANOMALY_CHANCE := 0.06            # per ciclo, senza Stabilizzatori
const STABILIZER_REDUCTION := 0.02      # per livello di Stabilizzatore alimentato
const ANCHORED_REDUCTION := 0.03        # con l'Ancoraggio di fase
const MIN_ANOMALY_CHANCE := 0.01
const BASE_SPREAD := 0.5                # produzione tra 50% e 150%
const STABILIZER_SPREAD := 0.1          # oscillazione ridotta per livello
const MIN_SPREAD := 0.1
const GRAVITY_CYCLES := 3
const GRAVITY_FATIGUE := 2              # Stanchezza in più a ciclo durante la gravità invertita
const GRAVITY_SCRAMBLE := 2.0           # moltiplicatore dello Scramble Time


static func is_active() -> bool:
	return GameState.energy_type == GameData.EnergyType.QUANTISTICA


static func stabilizer_levels() -> int:
	var total := 0
	for room in GameState.base_graph.nodes.values():
		if room.type == RoomData.RoomType.STABILIZZATORE and room.is_active and room.powered \
				and StaffRules.is_staffed(room):
			total += room.level
	return total


static func anomaly_chance() -> float:
	var reduction := ANCHORED_REDUCTION if ResearchManager.has("ancoraggio") else STABILIZER_REDUCTION
	return maxf(ANOMALY_CHANCE - reduction * stabilizer_levels(), MIN_ANOMALY_CHANCE)


## Oscillazione della produzione: il fattore quantistico va da 1 − spread a 1 + spread.
static func energy_spread() -> float:
	var spread := maxf(BASE_SPREAD - STABILIZER_SPREAD * stabilizer_levels(), MIN_SPREAD)
	return spread * 0.5 if ResearchManager.has("collasso_guidato") else spread


static func is_gravity_inverted() -> bool:
	return is_active() and GameState.gravity_cycles > 0


## Un ciclo di produzione. rolls: numeri casuali in [0, 1) per i test
## (probabilità dell'anomalia, poi tipo). Ritorna { anomaly: -1 o Anomaly, text }.
func on_cycle(rolls: Array = []) -> Dictionary:
	var report := { "anomaly": -1, "text": "" }
	if not is_active():
		return report
	if GameState.gravity_cycles > 0:
		GameState.gravity_cycles -= 1
		for s in GameState.staff:
			s.stanchezza = clampi(s.stanchezza + GRAVITY_FATIGUE, 0, 100)
		GameState.staff_changed.emit()
	if _roll(rolls) >= anomaly_chance():
		return report

	var kind := Anomaly.TELETRASPORTO if _roll(rolls) < 0.5 else Anomaly.GRAVITA
	var pairs := swappable_pairs()
	if kind == Anomaly.TELETRASPORTO and not pairs.is_empty():
		var pair: Array = pairs.pick_random()
		report["text"] = swap_rooms(pair[0], pair[1])
	else:
		kind = Anomaly.GRAVITA
		GameState.gravity_cycles = GRAVITY_CYCLES
		report["text"] = "gravità invertita per %d s" % (GRAVITY_CYCLES * ResourceManager.BASE_PRODUCTION_INTERVAL)
	report["anomaly"] = kind
	return report


## Coppie di stanze che il teletrasporto può scambiare: della stessa larghezza, perché
## ognuna deve entrare nel posto dell'altra, e mai gli hangar e la Sala trasmissioni, che hanno una colonna
## loro fino in superficie.
static func swappable_pairs() -> Array:
	var graph: BaseGraph = GameState.base_graph
	var ids: Array = graph.nodes.keys().filter(func(id): return not LaunchBays.has_shaft(graph.nodes[id].type))
	var pairs := []
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if graph.nodes[ids[i]].get_width() == graph.nodes[ids[j]].get_width():
				pairs.append([ids[i], ids[j]])
	return pairs


## Scambia di posto due stanze: ognuna prende i collegamenti e la posizione dell'altra,
## il personale assegnato la segue. Ritorna la descrizione dello scambio.
static func swap_rooms(a: int, b: int) -> String:
	var graph: BaseGraph = GameState.base_graph
	var room_a: RoomData = graph.nodes[a]
	var room_b: RoomData = graph.nodes[b]
	graph.nodes[a] = room_b
	graph.nodes[b] = room_a
	room_a.id = b
	room_b.id = a
	var pos := room_a.position
	room_a.position = room_b.position
	room_b.position = pos
	for s in GameState.staff:
		if s.assigned_room_id == a:
			s.assigned_room_id = b
		elif s.assigned_room_id == b:
			s.assigned_room_id = a
		# Il posto segue la stanza
		if s.post_room_id == a:
			s.post_room_id = b
		elif s.post_room_id == b:
			s.post_room_id = a
	GameState.room_changed.emit()
	GameState.staff_changed.emit()
	return "%s e %s si sono scambiati di posto" % [
		RoomData.RoomType.keys()[room_a.type].capitalize(), RoomData.RoomType.keys()[room_b.type].capitalize()]


func _roll(rolls: Array) -> float:
	return rolls.pop_front() if not rolls.is_empty() else randf()
