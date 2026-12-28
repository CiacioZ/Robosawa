# magnetic_manager.gd - Tesi Magnetica: polarità, interferenza e tempeste (decisione 2026-10-29)
# Ogni Generatore ha un polo (Nord o Sud). Due Generatori affiancati, o uniti da una linea
# senza scatole in mezzo, si rinforzano se di polo opposto e si respingono se dello stesso polo.
# Il campo disturba le stanze affiancate a un Generatore (Laboratorio,
# Infermeria). Le tempeste magnetiche, annunciate qualche ciclo prima, invertono
# il polo di un Generatore a caso. Con le altre Tesi non succede nulla.
class_name MagneticManager
extends Node

enum Pole { NORD, SUD }

const POLE_NAMES := { Pole.NORD: "🔴 N", Pole.SUD: "🔵 S" }
const PAIR_BONUS := 0.25        # per ogni Generatore collegato di polo opposto
const COIL_PAIR_BONUS := 0.35   # con le Bobine superconduttrici
const PAIR_MALUS := 0.25        # per ogni Generatore collegato dello stesso polo
const MIN_MULTIPLIER := 0.25
const INTERFERENCE_LAB := 0.7   # Dati prodotti da un Laboratorio disturbato
const INTERFERENCE_HEALING := 3 # Salute curata da un'Infermeria disturbata (invece di 5)
const FLIP_COST := 10           # Leghe per invertire a mano il polo
const FLIP_DOWNTIME := 1        # cicli con il Generatore spento dopo l'inversione
const STORM_CHANCE := 0.03      # per ciclo, se non ce n'è già una in arrivo
const STORM_WARNING := 3        # cicli di preavviso
const FORECAST_WARNING := 8     # con la Previsione delle tempeste


static func is_active() -> bool:
	return GameState.energy_type == GameData.EnergyType.MAGNETICA


## Generatori affiancati a questo o uniti da una linea diretta: { "opposite": n, "same": n }.
static func generator_pairs(room_id: int) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	var result := { "opposite": 0, "same": 0 }
	var room: RoomData = graph.nodes.get(room_id)
	if room == null or room.type != RoomData.RoomType.GENERATORE:
		return result
	var near := graph.get_neighbors(room_id, "cavo_energia")
	for n in graph.power_net().paired_generators(room_id):
		if n not in near:
			near.append(n)
	for n in near:
		var other: RoomData = graph.nodes[n]
		if other.type != RoomData.RoomType.GENERATORE or not other.is_active:
			continue
		if other.polarity == room.polarity:
			result["same"] += 1
		else:
			result["opposite"] += 1
	return result


## Moltiplicatore di un Generatore (kW ed Energia): 1 senza la Tesi Magnetica.
## Spento per FLIP_DOWNTIME cicli dopo un'inversione di polo.
static func generator_multiplier(room_id: int) -> float:
	if not is_active():
		return 1.0
	var room: RoomData = GameState.base_graph.nodes.get(room_id)
	if room == null:
		return 1.0
	if room.polarity_cooldown > 0:
		return 0.0
	var pairs := generator_pairs(room_id)
	var bonus := COIL_PAIR_BONUS if ResearchManager.has("bobine_superconduttrici") else PAIR_BONUS
	return maxf(1.0 + bonus * pairs["opposite"] - PAIR_MALUS * pairs["same"], MIN_MULTIPLIER)


## Cicli di preavviso di una tempesta magnetica.
static func storm_warning() -> int:
	return FORECAST_WARNING if ResearchManager.has("previsione_tempeste") else STORM_WARNING


## Coppie N–S nella base (ogni coppia contata una volta): potenziano il Railgun.
static func opposite_pairs() -> int:
	if not is_active():
		return 0
	var total := 0
	for id in GameState.base_graph.nodes:
		total += generator_pairs(id)["opposite"]
	return total / 2


## Stanza affiancata a un Generatore acceso: subisce l'interferenza del campo.
static func is_interfered(room_id: int) -> bool:
	if not is_active() or ResearchManager.has("gabbia_faraday"):
		return false
	var graph: BaseGraph = GameState.base_graph
	if not graph.nodes.has(room_id) or graph.nodes[room_id].type == RoomData.RoomType.GENERATORE:
		return false
	for n in graph.get_neighbors(room_id, "cavo_energia"):
		var other: RoomData = graph.nodes[n]
		if other.type == RoomData.RoomType.GENERATORE and other.is_active:
			return true
	return false


## Polo per un nuovo Generatore: opposto a quello del Generatore a cui si collega,
## così costruendo in fila si formano coppie N–S.
static func pole_for_new_generator(connect_to: int) -> int:
	var other: RoomData = GameState.base_graph.nodes.get(connect_to)
	if other != null and other.type == RoomData.RoomType.GENERATORE:
		return Pole.SUD if other.polarity == Pole.NORD else Pole.NORD
	return Pole.NORD


## Un ciclo di produzione. roll: numero casuale in [0, 1) per la tempesta (dai test).
## Ritorna { warning: cicli all'arrivo (-1 se nessuna), flipped: nome del Generatore invertito }.
func on_cycle(roll: float = randf()) -> Dictionary:
	var report := { "warning": -1, "flipped": "" }
	if not is_active():
		return report
	for room in GameState.base_graph.nodes.values():
		if room.polarity_cooldown > 0:
			room.polarity_cooldown -= 1

	if GameState.storm_countdown < 0:
		if roll < STORM_CHANCE:
			GameState.storm_countdown = storm_warning()
			report["warning"] = GameState.storm_countdown
		return report

	GameState.storm_countdown -= 1
	if GameState.storm_countdown > 0:
		report["warning"] = GameState.storm_countdown
		return report

	# La tempesta arriva: inverte il polo di un Generatore a caso
	GameState.storm_countdown = -1
	var generators: Array = GameState.base_graph.nodes.values().filter(
		func(r): return r.type == RoomData.RoomType.GENERATORE)
	if not generators.is_empty():
		var room: RoomData = generators[randi() % generators.size()]
		room.polarity = Pole.SUD if room.polarity == Pole.NORD else Pole.NORD
		report["flipped"] = "Generatore (ID %d)" % room.id
		GameState.room_changed.emit()
	return report
