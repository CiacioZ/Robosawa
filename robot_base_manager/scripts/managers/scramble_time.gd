# scramble_time.gd - Tempo dei Piloti per raggiungere la cabina (GDD §2.2, Scramble Time)
# All'allarme ogni Pilota parte dalla stanza in cui si trova (quella assegnata,
# altrimenti gli Alloggi più vicini all'Hangar) e segue il percorso più rapido fino
# all'Hangar: attraversa le stanze a piedi e prende porte, corridoi, scale e ascensori.
# Un tubo pneumatico porta da una stanza all'altra quasi all'istante, ma una persona
# alla volta: chi lo prende dopo un compagno aspetta la capsula.
# Il Robot parte quando è a bordo l'ultimo Pilota.
class_name ScrambleTime
extends RefCounted

enum Zone { VERDE, GIALLA, ROSSA }

const WALK_SECONDS := 2.0        # per casella, a piedi (stanze e corridoi)
const STAIRS_SECONDS := 8.0      # per piano di scala
const ELEVATOR_WAIT := 4.0       # attesa dell'ascensore
const ELEVATOR_SECONDS := 2.0    # per piano di ascensore
const TUBE_SECONDS := 1.0        # viaggio in tubo pneumatico, qualunque sia la distanza
const TUBE_QUEUE_SECONDS := 4.0  # attesa per ogni compagno passato prima nello stesso tubo
const BOARDING_SECONDS := 10.0   # salire in cabina dall'Hangar
const OBSTACLE_SECONDS := 5.0    # passaggio danneggiato o stanza al buio lungo il percorso
const GREEN_LIMIT := 30.0
const YELLOW_LIMIT := 60.0
const UNREACHABLE := -1.0        # nessun percorso fino all'Hangar

const ZONE_NAMES := { Zone.VERDE: "Verde", Zone.GIALLA: "Gialla", Zone.ROSSA: "Rossa" }
const ZONE_ICONS := { Zone.VERDE: "🟢", Zone.GIALLA: "🟡", Zone.ROSSA: "🔴" }


## Hangar da cui parte il Robot: il primo acceso, alimentato e con un Tecnico Hangar (-1 se nessuno).
static func launch_hangar() -> int:
	var graph: BaseGraph = GameState.base_graph
	for id in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if room.type == RoomData.RoomType.HANGAR and room.is_active and room.powered and StaffRules.is_staffed(room):
			return id
	return -1


## Stanza in cui si trova il Pilota all'allarme: quella assegnata,
## altrimenti gli Alloggi più vicini all'Hangar (-1 se non ce ne sono).
static func start_room(pilot: StaffData, hangar_id: int) -> int:
	var graph: BaseGraph = GameState.base_graph
	if graph.nodes.has(pilot.assigned_room_id):
		return pilot.assigned_room_id
	var best := -1
	var best_time := INF
	for id in graph.nodes:
		if graph.nodes[id].type != RoomData.RoomType.ALLOGGI:
			continue
		var seconds := travel_time(id, hangar_id)
		var t: float = seconds if seconds != UNREACHABLE else INF
		if best == -1 or t < best_time:
			best = id
			best_time = t
	return best


## Secondi per percorrere un passaggio: dal centro di una stanza al centro dell'altra,
## più il corridoio, la scala o l'ascensore, più 5 s se è danneggiato. Il tubo
## pneumatico porta da bocca a bocca in un tempo fisso.
static func edge_seconds(edge: Dictionary) -> float:
	var graph: BaseGraph = GameState.base_graph
	var a: RoomData = graph.nodes[edge["from"]]
	var b: RoomData = graph.nodes[edge["to"]]
	var seconds := WALK_SECONDS * (a.get_width() + b.get_width()) / 2.0
	var length: int = edge.get("length", 0)
	match edge.get("kind", BaseGraph.PORTA):
		BaseGraph.TUBO:
			seconds = TUBE_SECONDS
		BaseGraph.CORRIDOIO:
			seconds += WALK_SECONDS * length
		BaseGraph.SCALA:
			seconds += STAIRS_SECONDS * length
		BaseGraph.ASCENSORE:
			seconds += ELEVATOR_WAIT + ELEVATOR_SECONDS * length
	if edge["hp"] < edge["max_hp"]:
		seconds += OBSTACLE_SECONDS
	return seconds


## Secondi per andare da una stanza alla cabina nell'Hangar (UNREACHABLE se non c'è percorso).
static func travel_time(from_id: int, hangar_id: int) -> float:
	return route(from_id, hangar_id)["seconds"]


## Percorso più rapido fino alla cabina: { seconds, tubes: tubi pneumatici usati }.
static func route(from_id: int, hangar_id: int) -> Dictionary:
	var result := { "seconds": UNREACHABLE, "tubes": [] }
	var graph: BaseGraph = GameState.base_graph
	if from_id == -1 or hangar_id == -1:
		return result
	# Ogni stanza attraversata al buio (non l'Hangar d'arrivo) rallenta di 5 s
	var step := func(edge: Dictionary, into: int) -> float:
		var dark: bool = into != hangar_id and not graph.nodes[into].powered
		return edge_seconds(edge) + (OBSTACLE_SECONDS if dark else 0.0)
	var path := graph.fastest_path(from_id, hangar_id, step)
	if path.is_empty():
		return result
	var seconds := BOARDING_SECONDS
	for i in range(path.size() - 1):
		var edge := _fastest_edge(path[i], path[i + 1])
		seconds += step.call(edge, path[i + 1])
		if edge.get("kind", "") == BaseGraph.TUBO:
			result["tubes"].append(edge)
	result["seconds"] = seconds
	return result


static func zone_for(seconds: float) -> Zone:
	if seconds == UNREACHABLE or seconds > YELLOW_LIMIT:
		return Zone.ROSSA
	if seconds >= GREEN_LIMIT:
		return Zone.GIALLA
	return Zone.VERDE


## Scramble Time dell'equipaggio del Robot.
## Ritorna { seconds, zone, pilots: [{ name, from, seconds }] }:
## seconds è quello del Pilota più lento (UNREACHABLE se uno non può arrivare).
static func compute() -> Dictionary:
	var result := { "seconds": 0.0, "zone": Zone.VERDE, "pilots": [] }
	var robot: RobotData = GameState.robot
	if robot == null or robot.assigned_pilots.is_empty():
		return result
	var hangar_id := launch_hangar()
	var slowest := 0.0
	var tube_users := {}   # tubo (id d'istanza del dizionario) → Piloti già passati
	for s in GameState.staff:
		if s.id not in robot.assigned_pilots:
			continue
		var from := start_room(s, hangar_id)
		var way := route(from, hangar_id)
		var seconds: float = way["seconds"]
		# Il tubo porta una persona alla volta: chi arriva dopo aspetta la capsula
		for tube in way["tubes"]:
			var key := "%d-%d" % [tube["from"], tube["to"]]
			seconds += TUBE_QUEUE_SECONDS * tube_users.get(key, 0)
			tube_users[key] = tube_users.get(key, 0) + 1
		# Quantistica: con la gravità invertita si cammina sul soffitto
		if seconds != UNREACHABLE and QuantumManager.is_gravity_inverted() \
				and not ResearchManager.has("stivali_gravitazionali"):
			seconds *= QuantumManager.GRAVITY_SCRAMBLE
		# Attacco nella regione della base: il Robot è già vicino
		if seconds != UNREACHABLE and WorldManager.is_alarm() and GameState.home_region in GameState.attack["targets"]:
			seconds *= WorldManager.HOME_SCRAMBLE
		result["pilots"].append({ "name": s.name, "from": from, "seconds": seconds })
		if seconds == UNREACHABLE or slowest == UNREACHABLE:
			slowest = UNREACHABLE
		else:
			slowest = maxf(slowest, seconds)
	result["seconds"] = slowest
	result["zone"] = zone_for(slowest)
	return result


## Testo breve per l'interfaccia, es. "🟢 24 s (Verde)".
static func describe(seconds: float) -> String:
	var zone := zone_for(seconds)
	var time_text := "irraggiungibile" if seconds == UNREACHABLE else "%d s" % int(seconds)
	return "%s %s (%s)" % [ZONE_ICONS[zone], time_text, ZONE_NAMES[zone]]


## Il passaggio più rapido tra due stanze collegate (possono averne più di uno).
static func _fastest_edge(a: int, b: int) -> Dictionary:
	var best := {}
	for edge in GameState.base_graph.edges:
		if edge["type"] == "corridoio" and ((edge["from"] == a and edge["to"] == b) or (edge["from"] == b and edge["to"] == a)):
			if best.is_empty() or edge_seconds(edge) < edge_seconds(best):
				best = edge
	return best
