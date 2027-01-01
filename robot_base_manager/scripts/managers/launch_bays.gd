# launch_bays.gd - Gli hangar e i pozzi di lancio
# Ogni hangar ha un pozzo: una colonna di caselle che sale fino in superficie, dove si può passare
# solo con un corridoio. Per una navicella è largo una casella, sopra la rampa (la casella di
# sinistra dell'hangar); per il Titano è largo quanto il suo Hangar. Nella Stazione Spaziale e nella Fortezza fuori è da ogni parte, e il
# tunnel prende la strada più corta verso l'esterno. Un hangar già in superficie ha il portello lì.
# Chi serve al lancio:
# - Titano: l'Hangar grande, dove sta il Robot, più un hangar piccolo per la navicella del Pilota.
# - Squadra: un hangar piccolo per ogni navicella; il Robot si forma in volo.
# - Modulare: un hangar piccolo per il Pilota; da lì i Tecnici lanciano i componenti.
# La navicella di supporto (SupportShip), facoltativa per tutti, ha un hangar tutto suo.
# Il pozzo ha i suoi HP: rovinato, la navicella parte in ritardo; crollato, non parte. Lo ripara un
# Manutentore, come i corridoi. Un hangar grande in una base che non ne ha bisogno (partite salvate
# prima del 2026-12-29) ospita una navicella.
# L'antenna della Sala trasmissioni è un pozzo come gli altri: la stessa colonna libera fino in superficie,
# gli stessi danni e le stesse riparazioni, ma non ci parte nessuno.
class_name LaunchBays
extends RefCounted

const SHAFT_HP := 60
const SHAFT_HP_PER_LEVEL := 15
const RISE_SECONDS := 1.0        # per casella di pozzo
const DELAY_SECONDS := 20.0      # ritardo col pozzo quasi crollato
const CREW_SECONDS := 5.0        # un Tecnico nell'hangar tiene pronta la navicella
## Quanto di un colpo arriva al pozzo: se è preso il suo hangar, se è presa una stanza accanto
const HIT_SHARE := 0.5
const NEAR_SHARE := 0.3
## L'avanguardia nemica (vanguard): quanto spesso, e quanti danni al pozzo
const VANGUARD_CHANCE := 0.6
const VANGUARD_DAMAGE := Vector2(25, 75)
## Gli hangar piccoli
const SHIP_BAYS := [RoomData.RoomType.HANGAR_NAVICELLA, RoomData.RoomType.HANGAR_SUPPORTO]
## Le stanze che non contano nel limite della Fortezza: non si scelgono, servono e basta
const UNCOUNTED := [RoomData.RoomType.HANGAR_NAVICELLA, RoomData.RoomType.HANGAR_SUPPORTO, RoomData.RoomType.CANTIERE, RoomData.RoomType.MENSA]
## La superficie, e nello spazio o sulla Fortezza anche gli altri lati
const OPEN_BASES := [GameData.BaseType.STAZIONE_SPAZIALE, GameData.BaseType.FORTEZZA_ITINERANTE]

## Falso solo nei test nati prima degli hangar piccoli: tutti i Piloti salgono sul Robot nell'Hangar
static var required := true


## Le stanze che contano per il limite della Fortezza (tutte, tranne UNCOUNTED).
static func counted_rooms() -> int:
	return GameState.base_graph.nodes.values().filter(func(r): return r.type not in UNCOUNTED).size()


static func is_hangar(room: RoomData) -> bool:
	return room != null and room.type in RoomData.HANGARS


## Le stanze che vogliono una colonna libera fino in superficie: gli hangar e la Sala trasmissioni.
static func has_shaft(type: int) -> bool:
	return type in RoomData.HANGARS or type == RoomData.RoomType.SALA_TRASMISSIONI


static func is_antenna(room: RoomData) -> bool:
	return room != null and room.type == RoomData.RoomType.SALA_TRASMISSIONI


## Da quell'hangar i Tecnici possono lanciare i componenti del Modulare? Non da quello della
## navicella di supporto.
static func launches_pieces(room: RoomData) -> bool:
	return is_hangar(room) and room.type != RoomData.RoomType.HANGAR_SUPPORTO


## Il Robot ha un hangar suo? Solo il Titano: gli altri si formano in volo.
static func needs_robot_hangar(robot: RobotData = GameState.robot) -> bool:
	return not required or robot == null or robot.archetype == GameData.RobotArchetype.TITANO_SOLITARIO


## Gli hangar che servono per lanciare: uno per navicella, più quello del Titano.
static func needed_rooms(robot: RobotData) -> Array:
	var rooms := []
	if needs_robot_hangar(robot):
		rooms.append(RoomData.RoomType.HANGAR)
	if required:
		for i in robot.get_required_pilots():
			rooms.append(RoomData.RoomType.HANGAR_NAVICELLA)
	return rooms


# --- Il pozzo ---

## Dove passerebbe il pozzo di un hangar in cell: { error, cells, dir, length: caselle da risalire }.
## lenient: dove c'è una stanza il pozzo le passa dietro (partite di prima).
static func plan_shaft(type: RoomData.RoomType, cell: Vector2i, lenient := false) -> Dictionary:
	var best := { "error": "", "cells": [] as Array[Vector2i], "dir": Vector2i.UP, "length": 0 }
	var best_score := INF
	var shortest := INF
	var error := ""
	for route: Array in _routes(type, cell):
		var cells: Array[Vector2i] = route[0]
		var blocked := _obstacle(type, cells, route[1])
		if blocked != "" and not lenient:
			if cells.size() < shortest:
				shortest = cells.size()
				error = blocked
			continue
		var score := cells.size() + BaseLayout.dig_cost(cells) + (1000.0 if blocked != "" else 0.0)
		if score < best_score:
			best_score = score
			best = { "error": "", "cells": cells, "dir": route[1], "length": route[2] }
	if best_score == INF:
		best["error"] = error
	elif best_score >= 1000.0:
		var rooms := BaseLayout.room_cells()
		best["cells"] = best["cells"].filter(func(c): return not rooms.has(c))
	return best


## Le strade verso l'esterno: [caselle, direzione, quante di fila]. Il pozzo del Titano è largo quanto
## l'Hangar, quello di una navicella una casella.
static func _routes(type: RoomData.RoomType, cell: Vector2i) -> Array:
	var size := Vector2i(RoomData.width_of(type), RoomData.height_of(type))
	var big := type == RoomData.RoomType.HANGAR
	var routes := [[cell + Vector2i.UP, Vector2i.UP, Vector2i.RIGHT, size.x if big else 1]]
	if GameState.base_type in OPEN_BASES:
		routes.append([cell + Vector2i.LEFT, Vector2i.LEFT, Vector2i.DOWN, size.y])
		routes.append([cell + Vector2i(size.x, 0), Vector2i.RIGHT, Vector2i.DOWN, size.y])
		if GameState.base_type == GameData.BaseType.STAZIONE_SPAZIALE:
			routes.append([cell + Vector2i(0, size.y), Vector2i.DOWN, Vector2i.RIGHT, size.x if big else 1])
	return routes.map(func(r):
		var cells: Array[Vector2i] = []
		var at: Vector2i = r[0]
		var length := 0
		while BaseLayout.in_grid(at):
			for i in r[3]:
				cells.append(at + r[2] * i)
			at += r[1]
			length += 1
		return [cells, r[1], length])


## Che cosa impedisce al pozzo di passare ("" se è libero).
static func _obstacle(type: RoomData.RoomType, cells: Array[Vector2i], dir: Vector2i) -> String:
	var graph: BaseGraph = GameState.base_graph
	var rooms := BaseLayout.room_cells()
	var old := BaseLayout.old_shafts()
	var taken := shaft_cells()
	var way := "L'antenna non arriva fuori" if type == RoomData.RoomType.SALA_TRASMISSIONI \
		else "Il pozzo di lancio non arriva in superficie" if dir == Vector2i.UP else "Il tunnel di lancio non arriva fuori"
	for c in cells:
		if rooms.has(c):
			return "%s: in mezzo c'è %s" % [way, StaffRules.room_name(graph.nodes[rooms[c]].type)]
		if taken.has(c):
			return "%s: in mezzo passa %s" % [way, "l'antenna della Sala Trasmissioni" if is_antenna(graph.nodes[taken[c]]) else "il pozzo di lancio di un hangar"]
		if old.has(c) or (graph.passages.has(c) and not crosses(graph.passages[c]["kind"], dir)):
			return "%s: in mezzo c'è %s" % [way, "un corridoio" if dir.x != 0 else "una scala o un ascensore"]
		if graph.rubble.has(c):
			return "%s: in mezzo ci sono macerie" % way
	return ""


## Un corridoio attraversa un pozzo che sale; un tunnel in orizzontale lo attraversano le scale.
static func crosses(kind: String, dir: Vector2i) -> bool:
	return (kind == BaseGraph.CORRIDOIO) == (dir.y != 0)


## Tutte le caselle dei pozzi: casella → id dell'hangar.
static func shaft_cells() -> Dictionary:
	var result := {}
	for room: RoomData in GameState.base_graph.nodes.values():
		for c: Vector2i in room.shaft.get("cells", []):
			result[c] = room.id
	return result


## Perché un tratto di rete non può passare in quella casella ("" se può).
static func passage_error(cell: Vector2i, kind: String, taken: Dictionary) -> String:
	if not taken.has(cell) or crosses(kind, GameState.base_graph.nodes[taken[cell]].shaft["dir"]):
		return ""
	if is_antenna(GameState.base_graph.nodes[taken[cell]]):
		return "Qui passa l'antenna della Sala Trasmissioni: la attraversano solo %s" % ("i corridoi" if kind != BaseGraph.CORRIDOIO else "scale e ascensori")
	return "Qui passa un pozzo di lancio: lo attraversano solo i corridoi" if kind != BaseGraph.CORRIDOIO \
		else "Qui passa un tunnel di lancio: lo attraversano solo scale e ascensori"


static func max_shaft_hp(level: int) -> int:
	return SHAFT_HP + SHAFT_HP_PER_LEVEL * (level - 1)


## Dà alla stanza il suo pozzo, se è un hangar, o la sua antenna.
static func open_shaft(room: RoomData) -> void:
	if not has_shaft(room.type):
		return
	var plan := plan_shaft(room.type, room.position, true)
	var hp := max_shaft_hp(room.level)
	# among: quanti hangar insieme alzano il limite del Robot e si dividono il costo dei potenziamenti
	# (0 = questo no: è quello del Titano, della sua navicella o di quella di supporto)
	var among := 0 if room.type != RoomData.RoomType.HANGAR_NAVICELLA or needs_robot_hangar() else GameState.robot.get_required_pilots()
	room.shaft = { "cells": plan["cells"], "dir": plan["dir"], "length": plan["length"], "hp": hp, "max_hp": hp, "among": among }


## Un hangar potenziato ha il pozzo più robusto.
static func reinforce(room: RoomData) -> void:
	if room.shaft.is_empty():
		return
	var more := max_shaft_hp(room.level) - int(room.shaft["max_hp"])
	room.shaft["max_hp"] += more
	room.shaft["hp"] += more


static func shaft_ratio(room: RoomData) -> float:
	return 1.0 if room.shaft.is_empty() else clampf(float(room.shaft["hp"]) / room.shaft["max_hp"], 0.0, 1.0)


static func is_broken(room: RoomData) -> bool:
	return required and not room.shaft.is_empty() and room.shaft["hp"] <= 0


## Secondi di ritardo con il pozzo rovinato.
static func delay(room: RoomData) -> float:
	return ceilf(DELAY_SECONDS * (1.0 - shaft_ratio(room))) if required else 0.0


## Da dove si esce, per la scheda: "3 piani di pozzo" o "portello in superficie".
static func shaft_text(room: RoomData) -> String:
	var n: int = room.shaft.get("length", 0)
	var up: bool = room.shaft.get("dir", Vector2i.UP).y != 0
	if n == 0:
		return "Portello di lancio: direttamente fuori"
	return "%s: %d %s" % ["Pozzo di lancio" if up else "Tunnel di lancio", n,
		("piano" if n == 1 else "piani") if up else ("casella" if n == 1 else "caselle")]


## Per la scheda dell'hangar: chi parte da qui, e in che stato è il pozzo.
static func describe(room: RoomData) -> String:
	var lines: Array[String] = []
	var pilot := pilot_of(room.id)
	if room.type == RoomData.RoomType.HANGAR and needs_robot_hangar():
		lines.append("🤖 Qui sta il Titano")
	elif room.type == RoomData.RoomType.HANGAR_SUPPORTO:
		lines.append("🚀 Navicella di supporto, la guida %s" % pilot.name if pilot != null
			else "🚀 Navicella di supporto: le serve un Pilota che non sia già sul Robot")
	else:
		lines.append("🚀 Navicella di %s" % pilot.name if pilot != null else "Nessun Pilota parte da qui")
	var state := " · HP %d/%d" % [room.shaft["hp"], room.shaft["max_hp"]]
	if room.shaft["hp"] <= 0:
		state += "\n💥 CROLLATO: di qui non si parte. Lo sgombera un Manutentore che non ha altro da fare (%d%%)" % (
			100 * room.shaft.get("mend", 0) / room.shaft["max_hp"])
	elif delay(room) > 0.0:
		state += "\n⚠ Rovinato: chi parte da qui esce con %d s di ritardo" % int(delay(room))
	lines.append(shaft_text(room) + state)
	if not needs_robot_hangar() and room.type == RoomData.RoomType.HANGAR_NAVICELLA:
		lines.append("Più sono alti di livello gli hangar, più si può potenziare il Robot (ora fino a %d)" % GameState.robot.get_max_stat(robot_level()))
	if room.type == RoomData.RoomType.HANGAR_SUPPORTO:
		lines.append(SupportShip.describe_hold(room.can_upgrade()))
	return "\n".join(lines)


# --- Chi parte da dove ---

## Gli hangar per le navicelle, dal primo costruito.
static func ship_hangars() -> Array:
	var graph: BaseGraph = GameState.base_graph
	var big := not needs_robot_hangar()
	var ids := graph.nodes.keys().filter(func(id): return graph.nodes[id].type == RoomData.RoomType.HANGAR_NAVICELLA \
		or (big and graph.nodes[id].type == RoomData.RoomType.HANGAR))
	ids.sort()
	return ids.map(func(id): return graph.nodes[id])


## L'hangar di ogni Pilota del Robot: { id del Pilota: id dell'hangar, -1 se non ce l'ha }. Ognuno ha
## sempre il suo; se non funziona e ce n'è uno di riserva, usa quello. La navicella di supporto ha
## solo il suo.
static func berths() -> Dictionary:
	var result := {}
	var robot: RobotData = GameState.robot
	if robot == null or GameState.base_graph == null:
		return result
	if not required:
		var all := ScrambleTime.launch_hangar()
		for id in robot.assigned_pilots:
			result[id] = all
		return result
	var bays := ship_hangars()
	var spare := bays.slice(robot.assigned_pilots.size()).filter(func(r): return hangar_error(r) == "")
	for i in robot.assigned_pilots.size():
		var room: RoomData = bays[i] if i < bays.size() else null
		if (room == null or hangar_error(room) != "") and not spare.is_empty():
			room = spare.pop_front()
		result[robot.assigned_pilots[i]] = room.id if room != null else -1
	if SupportShip.is_ready():
		result[SupportShip.pilot().id] = SupportShip.hangar().id
	return result


## Il Pilota che parte da quell'hangar (null se nessuno).
static func pilot_of(room_id: int) -> StaffData:
	var all := berths()
	for s: StaffData in GameState.staff:
		if all.get(s.id, -1) == room_id:
			return s
	return null


## Perché da quell'hangar adesso non si parte ("" se si può).
static func hangar_error(room: RoomData) -> String:
	if room == null:
		return "non ha un hangar"
	if not room.is_active:
		return "il suo hangar è spento"
	if not room.powered:
		return "il suo hangar è senza corrente"
	if is_broken(room):
		return "il pozzo di lancio è crollato"
	return ""


## Un Tecnico Hangar tiene pronta la navicella.
static func has_crew(room: RoomData) -> bool:
	return GameState.staff.any(func(s): return s.role == StaffData.Role.TECNICO_HANGAR \
		and (s.post_room_id == room.id or s.assigned_room_id == room.id))


## L'avanguardia: quando l'attacco è nella regione della base, spesso i primi caccia sparano a un
## portello prima ancora che il Robot parta. Non fa crollare il pozzo da cui dipende tutto il lancio.
## Ritorna l'hangar colpito (null se nessuno).
static func vanguard(damage: DamageManager, rolls := [randf(), randf()]) -> RoomData:
	if not required or GameState.robot == null or rolls[0] >= VANGUARD_CHANCE:
		return null
	var used := berths()
	if not SupportShip.flies() and SupportShip.is_ready():
		used.erase(SupportShip.pilot().id)
	var bays: Array = GameState.base_graph.nodes.values().filter(func(r): return not is_broken(r) \
		and (r.id in used.values() or (r.type == RoomData.RoomType.HANGAR and needs_robot_hangar())))
	if bays.is_empty():
		return null
	var bay: RoomData = bays.pick_random()
	var amount := roundi(lerpf(VANGUARD_DAMAGE.x, VANGUARD_DAMAGE.y, rolls[1]))
	var crew := GameState.robot.assigned_pilots.filter(func(id): return hangar_error(GameState.base_graph.nodes.get(used.get(id, -1))) == "")
	if bay.type != RoomData.RoomType.HANGAR_SUPPORTO and crew.size() <= 1:
		amount = mini(amount, bay.shaft["hp"] - bay.shaft["max_hp"] / 4)
	damage.damage_shaft(bay, amount)
	return bay


## Il livello che conta per i potenziamenti del Robot: quello dell'Hangar grande; dove il Robot non
## ne ha uno, la media di quelli delle navicelle (chi manca conta zero).
static func robot_level() -> float:
	var graph: BaseGraph = GameState.base_graph
	if needs_robot_hangar():
		var best := 0
		for room: RoomData in graph.nodes.values():
			if room.type == RoomData.RoomType.HANGAR:
				best = maxi(best, room.level)
		return best
	var levels := ship_hangars().map(func(r): return r.level)
	levels.sort()
	levels.reverse()
	var needed := GameState.robot.get_required_pilots()
	return float(levels.slice(0, needed).reduce(func(a, b): return a + b, 0)) / needed


# --- Partite salvate prima dei pozzi ---

## Dà un pozzo agli hangar che ci sono e costruisce quelli che mancano, gratis, dove c'è posto.
## Ritorna quanti hangar ha aggiunto.
static func convert_old_base() -> int:
	var graph: BaseGraph = GameState.base_graph
	var old := graph.nodes.values().filter(func(r): return is_hangar(r) and r.shaft.is_empty())
	for room: RoomData in old:
		open_shaft(room)
	if GameState.robot == null or old.is_empty():
		return 0                 # partita recente, o appena cominciata: li costruisce il giocatore
	# Dove sono loro ad alzare il limite del Robot, valgono quanto l'Hangar che c'era
	var level := 1
	if not needs_robot_hangar():
		for room: RoomData in ship_hangars():
			level = maxi(level, room.level)
	var added := 0
	while ship_hangars().size() < GameState.robot.get_required_pilots():
		if not add_free_hangar(RoomData.RoomType.HANGAR_NAVICELLA, level):
			break
		added += 1
	return added


## Costruisce un hangar gratis nel posto migliore che trova, già collegato e allacciato.
static func add_free_hangar(type: RoomData.RoomType, level: int) -> bool:
	var graph: BaseGraph = GameState.base_graph
	var homes: Array = graph.nodes.values().filter(func(r): return r.type in [RoomData.RoomType.ALLOGGI, RoomData.RoomType.HANGAR])
	var best := BaseLayout.NO_CELL
	var best_score := INF
	var by_tube := false
	var size := BaseLayout.grid_size()
	for y in size.y:
		for x in size.x:
			var cell := Vector2i(x, y)
			var error := BaseLayout.space_error(type, cell)
			if error != "" or RoomData.footprint(type, cell).any(func(c): return graph.passages.has(c)):
				continue
			var probe := RoomData.new()
			probe.type = type
			probe.position = cell
			var score := float(BaseLayout.dig_cost(RoomData.footprint(type, cell)))
			for home: RoomData in homes:
				score += BaseLayout.room_distance(probe, home) / float(homes.size())
			var plan := plan_shaft(type, cell)
			score += plan["cells"].size() * 4.0          # meglio non mangiarsi mezzo piano
			if plan["error"] != "":
				score += 200.0           # il pozzo passa dietro alle stanze
			var alone: bool = not BaseLayout.touches_network(type, cell) and not graph.nodes.values().any(func(r): return BaseLayout.are_adjacent(probe, r))
			if alone:
				score += 30.0            # ci si arriva con un tubo
			if score < best_score:
				best_score = score
				best = cell
				by_tube = alone
	if best == BaseLayout.NO_CELL:
		return false
	var room := RoomData.new()
	room.type = type
	room.level = level
	room.max_level = RoomData.max_level_of(type)
	room.position = best
	BaseLayout.excavate(room.cells())
	var id := graph.add_room(room)
	open_shaft(room)
	BaseLayout.excavate(room.shaft["cells"])
	for other in BaseLayout.adjacent_rooms(id):
		graph.add_edge(other, id, "corridoio")
	if by_tube:
		var near := -1
		for other: int in graph.nodes:
			if other != id and not BaseLayout.has_tube(other) and (near == -1 \
					or BaseLayout.room_distance(graph.nodes[other], room) < BaseLayout.room_distance(graph.nodes[near], room)):
				near = other
		if near != -1:
			graph.add_edge(near, id, "corridoio", BaseGraph.TUBO, BaseLayout.room_distance(graph.nodes[near], room))
	if Wiring.required:
		Wiring.plug_in(id)
	return true
