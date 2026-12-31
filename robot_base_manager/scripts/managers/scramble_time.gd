# scramble_time.gd - Tempo dei Piloti per raggiungere la cabina (GDD §2.2, Scramble Time)
# All'allarme ogni Pilota parte dalla stanza in cui si trova (quella assegnata,
# altrimenti gli Alloggi più vicini al suo hangar) e segue il percorso più rapido fino
# al suo hangar (LaunchBays): attraversa le stanze a piedi e prende porte, corridoi, scale e ascensori.
# Un tubo pneumatico porta da una stanza all'altra quasi all'istante, ma una persona
# alla volta: chi lo prende dopo un compagno aspetta la capsula.
# Si parte quando è a bordo l'ultimo Pilota: poi le navicelle salgono dai pozzi di lancio. Quelle
# col pozzo rovinato partono dopo e raggiungono le altre in volo; dove è crollato restano a terra.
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
const OBSTACLE_SECONDS := 5.0    # porta danneggiata o stanza al buio lungo il percorso
const WRECK_SECONDS := 2.0       # casella di corridoio o scala danneggiata
const GREEN_LIMIT := 30.0
const YELLOW_LIMIT := 60.0
const UNREACHABLE := -1.0        # nessun percorso fino all'Hangar

const ZONE_NAMES := { Zone.VERDE: "Verde", Zone.GIALLA: "Gialla", Zone.ROSSA: "Rossa" }
const ZONE_ICONS := { Zone.VERDE: "🟢", Zone.GIALLA: "🟡", Zone.ROSSA: "🔴" }


## Hangar grande da cui parte il Robot: il primo acceso, alimentato, con un Tecnico Hangar e col
## pozzo di lancio libero (-1 se nessuno).
static func launch_hangar() -> int:
	var graph: BaseGraph = GameState.base_graph
	for id in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if room.is_active and room.powered and StaffRules.can_launch(room) and not LaunchBays.is_broken(room):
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


## Percorso più rapido fino alla cabina: { seconds, tubes: tubi pneumatici usati,
## rooms: stanze attraversate, cells: caselle della rete percorse }.
## Si cammina da centro stanza a centro stanza, per le porte o lungo la rete. L'ascensore si
## aspetta una volta sola, quando si sale: poi conta i piani.
static func route(from_id: int, hangar_id: int) -> Dictionary:
	var result := { "seconds": UNREACHABLE, "tubes": [], "rooms": [], "cells": [] }
	var graph: BaseGraph = GameState.base_graph
	if from_id == -1 or hangar_id == -1 or not graph.nodes.has(from_id) or not graph.nodes.has(hangar_id):
		return result
	# Tappe: una stanza (int), una casella della rete (x, y, 0) o la cabina dell'ascensore (x, y, 1)
	var rooms_at := {}
	for id: int in graph.nodes:
		for cell in graph.doors_of(id):
			rooms_at.get_or_add(cell, []).append(id)
	var dist := { from_id: 0.0 }
	var prev := {}
	var by := {}                 # tappa → tubo preso per arrivarci
	var open := [from_id]
	var done := {}
	while not open.is_empty():
		var best := 0
		for i in range(1, open.size()):
			if dist[open[i]] < dist[open[best]]:
				best = i
		var here: Variant = open.pop_at(best)
		if done.has(here):
			continue
		done[here] = true
		if here is int and here == hangar_id:
			break
		for step: Array in _steps(graph, here, hangar_id, rooms_at):
			var d: float = dist[here] + step[1]
			if not dist.has(step[0]) or d < dist[step[0]]:
				dist[step[0]] = d
				prev[step[0]] = here
				by[step[0]] = step[2]
				open.append(step[0])
	if not dist.has(hangar_id):
		return result
	result["seconds"] = dist[hangar_id] + BOARDING_SECONDS
	var at: Variant = hangar_id
	while true:
		if at is int:
			result["rooms"].push_front(at)
		elif at.z == 0:
			result["cells"].push_front(Vector2i(at.x, at.y))
		if by.get(at) != null:
			result["tubes"].push_front(by[at])
		if not prev.has(at):
			break
		at = prev[at]
	return result


## I passi possibili da una tappa: [tappa dopo, secondi, tubo usato o null].
static func _steps(graph: BaseGraph, here: Variant, hangar_id: int, rooms_at: Dictionary) -> Array:
	var steps := []
	if here is int:
		for edge in graph.edges:
			if edge["type"] != "corridoio" or (edge["from"] != here and edge["to"] != here):
				continue
			var next: int = edge["to"] if edge["from"] == here else edge["from"]
			steps.append([next, edge_seconds(edge) + _darkness(graph, next, hangar_id),
				edge if edge.get("kind", BaseGraph.PORTA) == BaseGraph.TUBO else null])
		for cell in graph.doors_of(here):
			steps.append([Vector3i(cell.x, cell.y, 0), WALK_SECONDS * (graph.nodes[here].get_width() + 1) / 2.0 + _wreck(graph, cell), null])
		return steps
	var cell := Vector2i(here.x, here.y)
	if here.z == 1:              # in cabina: si scende o si va di piano in piano
		steps.append([Vector3i(cell.x, cell.y, 0), 0.0, null])
		for side: Vector2i in [Vector2i.UP, Vector2i.DOWN]:
			if graph.climbs(cell, side):
				steps.append([Vector3i(cell.x, cell.y + side.y, 1), ELEVATOR_SECONDS, null])
		return steps
	for id: int in rooms_at.get(cell, []):
		steps.append([id, WALK_SECONDS * (graph.nodes[id].get_width() + 1) / 2.0 + _darkness(graph, id, hangar_id), null])
	for next in graph.passage_neighbors(cell):
		if next.y == cell.y:
			steps.append([Vector3i(next.x, next.y, 0), WALK_SECONDS + _wreck(graph, next), null])
		elif graph.passages[cell]["kind"] == BaseGraph.SCALA:
			steps.append([Vector3i(next.x, next.y, 0), STAIRS_SECONDS + _wreck(graph, next), null])
	if graph.passages[cell]["kind"] == BaseGraph.ASCENSORE:
		steps.append([Vector3i(cell.x, cell.y, 1), ELEVATOR_WAIT, null])
	return steps


## Ogni stanza attraversata al buio (non l'Hangar d'arrivo) rallenta.
static func _darkness(graph: BaseGraph, id: int, hangar_id: int) -> float:
	return OBSTACLE_SECONDS if id != hangar_id and not graph.nodes[id].powered else 0.0


## I detriti di una casella danneggiata.
static func _wreck(graph: BaseGraph, cell: Vector2i) -> float:
	return WRECK_SECONDS if graph.passages[cell]["hp"] < graph.passages[cell]["max_hp"] else 0.0


static func zone_for(seconds: float) -> Zone:
	if seconds == UNREACHABLE or seconds > YELLOW_LIMIT:
		return Zone.ROSSA
	if seconds >= GREEN_LIMIT:
		return Zone.GIALLA
	return Zone.VERDE


## Scramble Time dell'equipaggio del Robot.
## Ritorna { seconds, zone, pilots: [{ name, id, hangar, from, seconds, late, grounded }], robot_late, arms }:
## seconds è quello del Pilota più lento (UNREACHABLE se uno non può arrivare), senza contare chi
## resta a terra (grounded dice perché) e i secondi di ritardo (late) di chi ha il pozzo rovinato,
## che raggiunge gli altri in volo. Se tutti sono in ritardo si aspetta il primo. arms: i secondi
## per le armi cambiate dopo l'allarme (Armory.delay). support: la navicella di supporto, se parte
## (support_entry).
static func compute() -> Dictionary:
	var result := { "seconds": 0.0, "zone": Zone.VERDE, "pilots": [], "robot_late": 0.0, "arms": Armory.delay(), "support": {} }
	var robot: RobotData = GameState.robot
	if robot == null or robot.assigned_pilots.is_empty():
		# Il Robot non parte, ma il pannello dice lo stesso come sta la navicella di supporto
		if SupportShip.is_ready():
			result["support"] = _support_entry(UNREACHABLE, {})
		return result
	var berths := LaunchBays.berths()
	var slowest := 0.0
	var tube_users := {}   # tubo (id d'istanza del dizionario) → Piloti già passati
	for s in GameState.staff:
		if s.id not in robot.assigned_pilots:
			continue
		var hangar_id: int = berths[s.id]
		var hangar: RoomData = GameState.base_graph.nodes.get(hangar_id)
		var from := start_room(s, hangar_id)
		var entry := { "name": s.name, "id": s.id, "hangar": hangar_id, "from": from, "seconds": UNREACHABLE, "late": 0.0,
			"grounded": LaunchBays.hangar_error(hangar) if LaunchBays.required else "" }
		result["pilots"].append(entry)
		if entry["grounded"] != "":
			continue
		var seconds := _way_out(from, hangar_id, tube_users)
		if seconds != UNREACHABLE and LaunchBays.required:
			entry["late"] = LaunchBays.delay(hangar)
		entry["seconds"] = seconds
		if seconds == UNREACHABLE or slowest == UNREACHABLE:
			slowest = UNREACHABLE
		else:
			slowest = maxf(slowest, seconds)
	var flying: Array = result["pilots"].filter(func(p): return p["grounded"] == "")
	if slowest != UNREACHABLE and not flying.is_empty():
		var wait: float = flying.map(func(p): return p["late"]).min()
		for p: Dictionary in flying:
			p["late"] -= wait
		# Il Titano esce dal suo pozzo: se è rovinato lo si aspetta
		if LaunchBays.required and LaunchBays.needs_robot_hangar():
			var home: RoomData = GameState.base_graph.nodes.get(launch_hangar())
			result["robot_late"] = LaunchBays.delay(home) if home != null else 0.0
		slowest += maxf(wait, result["robot_late"]) + result["arms"]
	elif flying.is_empty():
		slowest = UNREACHABLE        # nessuno può partire
	result["seconds"] = slowest
	result["zone"] = zone_for(slowest)
	if SupportShip.is_ready():
		result["support"] = _support_entry(slowest, tube_users)
	return result


## Quanto ci mette un Pilota dalla stanza dov'è a uscire dal pozzo di lancio.
static func _way_out(from: int, hangar_id: int, tube_users: Dictionary) -> float:
	var way := route(from, hangar_id)
	var seconds: float = way["seconds"]
	if seconds == UNREACHABLE:
		return seconds
	# Il tubo porta una persona alla volta: chi arriva dopo aspetta la capsula
	for tube in way["tubes"]:
		var key := "%d-%d" % [tube["from"], tube["to"]]
		seconds += TUBE_QUEUE_SECONDS * tube_users.get(key, 0)
		tube_users[key] = tube_users.get(key, 0) + 1
	# Il pozzo da risalire, e un Tecnico che tiene pronta la navicella
	if LaunchBays.required:
		var hangar: RoomData = GameState.base_graph.nodes[hangar_id]
		seconds += LaunchBays.RISE_SECONDS * hangar.shaft["length"] - (LaunchBays.CREW_SECONDS if LaunchBays.has_crew(hangar) else 0.0)
	# Quantistica: con la gravità invertita si cammina sul soffitto
	if QuantumManager.is_gravity_inverted() and not ResearchManager.has("stivali_gravitazionali"):
		seconds *= QuantumManager.GRAVITY_SCRAMBLE
	# Attacco nella regione della base: il Robot è già vicino
	if WorldManager.is_alarm() and GameState.home_region in WorldManager.our_targets():
		seconds *= WorldManager.HOME_SCRAMBLE
	return seconds


## La navicella di supporto non fa mai aspettare il Robot: se il suo Pilota ci mette di più, o il
## pozzo è rovinato, raggiunge gli altri in volo. Stessa forma delle altre voci di pilots.
static func _support_entry(robot_seconds: float, tube_users: Dictionary) -> Dictionary:
	var pilot := SupportShip.pilot()
	var bay := SupportShip.hangar()
	var from := start_room(pilot, bay.id)
	var entry := { "name": pilot.name, "id": pilot.id, "hangar": bay.id, "from": from, "seconds": UNREACHABLE, "late": 0.0,
		"grounded": SupportShip.grounded() }
	if entry["grounded"] != "":
		return entry
	entry["seconds"] = _way_out(from, bay.id, tube_users)
	entry["grounded"] = SupportShip.grounded(entry)
	if entry["grounded"] == "":
		entry["late"] = LaunchBays.delay(bay) + maxf(entry["seconds"] - maxf(robot_seconds, 0.0), 0.0)
	return entry


## Testo breve per l'interfaccia, es. "🟢 24 s (Verde)".
static func describe(seconds: float) -> String:
	var zone := zone_for(seconds)
	var time_text := "irraggiungibile" if seconds == UNREACHABLE else "%d s" % int(seconds)
	return "%s %s (%s)" % [ZONE_ICONS[zone], time_text, ZONE_NAMES[zone]]
