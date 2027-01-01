# raid_manager.gd - Le incursioni: squadre aliene che scavano fin dentro la base (2026-12-28)
# Ogni due o tre attacchi, nella pausa tra uno e l'altro, una trivella punta la base: si sa da dove
# entrerà e quanto manca, e con un Radar in funzione anche che cosa cercano. Poi la squadra entra e
# cammina nei corridoi e nelle stanze fino al suo obiettivo:
#   - sabotaggio: rovina una stanza importante;
#   - furto: porta via Leghe o Dati, o i ricambi se nel Magazzino ce n'è, e per tenerseli deve tornare
#     all'uscita;
#   - liberazione: se nella Cella c'è un prigioniero vengono a riprenderselo, e non aspettano il loro turno.
# Uno si può prendere vivo (order_capture): le guardie non gli sparano, gli vanno addosso e lo tengono fermo; poi
# una lo porta nella Cella (Prison), e intanto non combatte. Se la Cella resta al buio si apre, e chi c'era
# dentro corre verso l'uscita: è un'incursione al contrario (break_out, obiettivo «fuga»).
# Li fermano gli Addetti Sicurezza (accorrono da soli; quelli della Guardiola si appostano prima,
# vedi PatrolManager), le torrette e le porte blindate (Defenses).
# Le stanze che attraversano smettono di lavorare e chi ci sta dentro si fa male.
# Guardie e torrette sparano anche oltre le porte blindate, dalle feritoie; gli intrusi no.
# Nell'Atto III, da quando c'è il Cantiere, vogliono solo la macchina (FinalProject.raid_due): una
# volta per fase, e durante la carica è un assedio, due squadre da due punti insieme. Col rivale
# arrestato le nazioni mandano soldati a presidiare il Cantiere: non sono personale, stanno in
# GameState.raid["soldiers"] e si muovono tra le guardie, con numeri negativi.
# La simulazione va a passi di STEP secondi; lo stato sta tutto in GameState.raid, che si salva:
#   { phase, left, total, entry, side, target, goal, res, known, level, job, done, stolen,
#     queue: tipi che devono ancora entrare, units, guards: { persona: … }, turrets, focus, time,
#     killed, escaped; capture: chi va preso vivo (-1 = nessuno), captured, freed; la guardia che ne porta uno
#     ha captive: { l'intruso }; nell'assedio second: { entry, side }, from: da che parte entra ognuno della
#     coda, soldiers: { numero: { salute, look } } }
class_name RaidManager
extends Node

## La trivella si avvicina: { … } è GameState.raid
signal announced
## Il primo intruso è entrato
signal entered
## Uno sparo, in caselle (x = colonna, al centro; y = piano). who: "guardia", "torretta" o "alieno"
signal fired(who: String, from: Vector2, to: Vector2)
signal unit_killed(unit: Dictionary)
## Una guardia è troppo ferita per continuare
signal guard_down(staff: StaffData)
## Preso vivo: la guardia lo sta portando nella Cella
signal captured(unit: Dictionary, guard: StaffData)
## La Cella si è chiusa dietro di lui
signal jailed(unit: Dictionary)
## Era preso, e si è liberato
signal slipped(unit: Dictionary)
## La Cella è al buio: se la corrente non torna subito si apre
signal cell_dark
## …e si è aperta. gone: quanti sono già fuori dalla base, senza che si sia potuto inseguirli
signal broke_out(gone: int)
## Obiettivo raggiunto: testo per il registro
signal job_done(text: String)
signal finished(report: Dictionary)

const STEP := 0.1
const NO_WORKS := "Con gli intrusi nella base i lavori sono fermi"

# --- Quando arrivano ---
const FIRST_AFTER := 4           # intervalli tra gli attacchi: la prima dopo il terzo scontro
const EVERY := [2, 3]            # poi ogni due o tre
const START_AT := 42             # cicli che mancano all'attacco quando la trivella si fa sentire
const WARNING := 35.0            # secondi di preavviso
const WARNING_PER_RADAR := 10.0  # in più per ogni livello del Radar
const TIME_LIMIT := 200.0        # dopo un po' se ne vanno comunque
## Contro la macchina: cicli che devono mancare all'attacco, per finire prima; durante un assedio il
## nemico tiene lì le sue forze, e l'attacco dopo tarda almeno così
const MACHINE_AT := 36
const SIEGE_HOLD := 42

# --- Chi sono ---
## hp, caselle al secondo, danni al secondo, quanto pesa nella squadra; breach: contro le porte
const KINDS := {
	"ragno": { "name": "Ragno", "hp": 18.0, "speed": 1.0, "dps": 2.5, "points": 0.7, "from": 1, "breach": 0.7 },
	"incursore": { "name": "Incursore", "hp": 32.0, "speed": 0.6, "dps": 4.0, "points": 1.0, "from": 1, "breach": 1.0 },
	"ariete": { "name": "Ariete", "hp": 90.0, "speed": 0.4, "dps": 7.0, "points": 2.5, "from": 6, "breach": 2.5 },
}
const HP_PER_LEVEL := 0.07
const FIRST_LEVEL := 2           # la prima squadra, e quanto cresce ogni volta (al più, il livello dei nemici)
const LEVEL_STEP := 3
const SQUAD_BASE := 2.2
const SQUAD_PER_LEVEL := 0.33
const SQUAD_MAX := 8
const SPAWN_EVERY := 1.4
## Assedio: quanto devono essere lontani i due punti da cui entrano, in caselle di strada
const SIEGE_APART := 6.0
const ALIEN_RANGE := 2.3
const ALIEN_EVERY := 0.8
## Quanto pesa una porta blindata nella scelta della strada, in caselle
const DOOR_DETOUR := 9.0

# --- Che cosa fanno ---
const JOB_TIME := 28.0           # secondi di lavoro per un intruso solo
const JOB_HELP := 0.35           # quanto fa ognuno degli altri
const MACHINE_JOB := 1.5         # la macchina dell'Atto III è grossa: ci vuole di più
const SABOTAGE := 30             # HP tolti alla stanza, più SABOTAGE_PER_LEVEL a livello
const SABOTAGE_PER_LEVEL := 2
const LOOT := 12                 # più LOOT_PER_LEVEL a livello e una fetta della scorta
const LOOT_PER_LEVEL := 3
const LOOT_SHARE := 0.10
const LOOT_MAX := 0.30
const HARM := 4                  # Salute persa a ciclo da chi è in una stanza con gli intrusi
const FRIGHT := 6                # Stress
const HIDE_AT := 40              # sotto questa Salute gli intrusi non fanno più male a chi lavora
const SABOTAGE_ROOMS := [RoomData.RoomType.GENERATORE, RoomData.RoomType.HANGAR, RoomData.RoomType.OFFICINA,
	RoomData.RoomType.RADAR, RoomData.RoomType.ACCUMULATORE, RoomData.RoomType.HANGAR_NAVICELLA, RoomData.RoomType.ARMERIA]
const LOOT_ROOMS := { RoomData.RoomType.FONDERIA: "leghe", RoomData.RoomType.OFFICINA: "leghe",
	RoomData.RoomType.LABORATORIO: "dati", RoomData.RoomType.BIBLIOTECA: "dati" }

# --- Gli Addetti Sicurezza ---
const GUARD_SPEED := 1.3
const GUARD_RANGE := 2.7
const GUARD_EVERY := 0.7
const GUARD_DPS := 2.0           # più GUARD_DPS_PER_STAT per ogni punto di vigilanza e reattività
const GUARD_DPS_PER_STAT := 0.35
const GUARD_ARMOR := 0.04        # danno in meno per punto di resistenza
const GUARD_READY := 40          # Salute minima per accorrere
const GUARD_RETREAT := 30        # sotto questa si ritira
const GUARD_TIRED := 10
const GUARD_STRESS := 5
const MUSTER_FAR := 3            # caselle dalla trivella a cui si appostano
const MUSTER_DOOR := 6           # entro quante caselle cercano una porta blindata dietro cui stare

# --- Com'è finita ---
const KILL_DATA := 4
const KILL_METAL := 3
const WIN_SANITY := 2
const LOSS_SANITY := -3

# --- Prenderne uno vivo ---
const GRAB_RANGE := 0.75         # caselle: da così vicino una guardia gli è addosso…
const GRAB_HEIGHT := 0.55        # …e da quanto più in su o più in giù, su una scala
const GRAB_TIME := { "ragno": 2.5, "incursore": 4.0, "ariete": 8.0 }      # secondi per tenerlo fermo, da soli e se è sano
const GRAB_HURT := 0.35          # quanto ne resta quando è allo stremo
const GRAB_HANDS := { "ariete": 2 }      # quante guardie ci vogliono insieme
const GRAB_FIGHT := 0.5          # quanto fa male mentre lo tengono
const ESCORT_SPEED := 0.8        # chi lo porta via va più piano

const PARTS := "ricambi"

## Che cosa vengono a fare: [«vogliono…», «stanno…»]
const GOAL_NAMES := { "sabotaggio": ["sabotare", "sabotando"], "furto": ["svaligiare", "svaligiando"],
	"liberazione": ["liberare chi tieni nella", "liberando chi tieni nella"], "fuga": ["scappare dalla", "scappando dalla"],
	"macchina": ["distruggere la macchina nel", "distruggendo la macchina nel"], "nucleo": ["distruggere il nucleo nel", "distruggendo il nucleo nel"] }
## Quando finiscono il lavoro la stanza si rovina, e non portano via niente
const WRECKING := ["sabotaggio", "macchina", "nucleo"]
## Un soldato vale una guardia esperta senza equipaggiamento
const SOLDIER_SKILL := 6

## Quando è vero la base è altrove (uno scontro): il tempo delle incursioni si ferma
var hold := Callable()
var _damage: DamageManager
var _sanity: SanityManager
var _map: RaidMap
var _fields := {}                # campi di distanza già calcolati, finché la mappa non cambia
var _lit := {}
var _look := 0.0                 # tra quanto si riguarda chi è dove
var _late := 0.0


func setup(damage: DamageManager, sanity: SanityManager) -> void:
	_damage = damage
	_sanity = sanity


static func is_active() -> bool:
	return not GameState.raid.is_empty()


## La trivella sta arrivando.
static func coming() -> bool:
	return GameState.raid.get("phase", "") == "scavo"


## Gli intrusi sono nella base (o devono ancora entrare tutti).
static func inside() -> bool:
	return GameState.raid.get("phase", "") == "dentro"


static func alive() -> Array:
	return GameState.raid.get("units", [])


## Vengono per la macchina dell'Atto III.
static func on_machine() -> bool:
	return GameState.raid.get("goal", "") in ["macchina", "nucleo"]


static func is_siege() -> bool:
	return not GameState.raid.get("second", {}).is_empty()


## I punti da cui entrano: [{ entry, side }], due nell'assedio.
static func gates() -> Array:
	var raid: Dictionary = GameState.raid
	if raid.is_empty():
		return []
	var result := [{ "entry": raid["entry"], "side": raid["side"] }]
	if is_siege():
		result.append(raid["second"])
	return result


## La posizione di chi si muove, in caselle: x al centro della casella, y = piano.
static func place_of(actor: Dictionary) -> Vector2:
	return Vector2(actor["cell"]).lerp(Vector2(actor["next"]), actor["t"]) + Vector2(0.5, 0)


func _process(delta: float) -> void:
	if not is_active() or (hold.is_valid() and hold.call()):
		return
	_late = minf(_late + delta, 1.0)
	while _late >= STEP and is_active():
		_late -= STEP
		step(STEP)


# --- Quando arrivano ---

## Un ciclo di produzione: conta le pause tra gli attacchi, e fa male a chi sta con gli intrusi.
func on_cycle(in_combat: bool) -> void:
	if in_combat:
		return
	_watch_the_cell()
	if is_active():
		if inside():
			_harm_bystanders()
		return
	if not WorldManager.is_active() or WorldManager.is_alarm():
		return
	if StoryManager.act() == 3 and FinalProject.site() != null:
		_look_for_the_machine()
		return
	if GameState.attack_timer != START_AT:
		return
	GameState.raid_in -= 1
	if GameState.raid_in <= 0 or Prison.is_held():      # chi viene a liberare un prigioniero non aspetta il suo turno
		GameState.raid_in = EVERY[randi() % EVERY.size()]
		start()


## Atto III: una volta per fase, se manca abbastanza al prossimo attacco. L'assedio non aspetta.
func _look_for_the_machine() -> void:
	var at := FinalProject.raid_due()
	if at == 0 or (at < FinalProject.PHASES and GameState.attack_timer < MACHINE_AT):
		return
	GameState.project["raids"] = at       # anche se non trovano da dove entrare: una volta sola
	if at == FinalProject.PHASES:
		start_siege()
	else:
		start(-1, "macchina")


## L'assedio: due squadre che entrano insieme da due punti lontani. Se il rivale è agli arresti le
## nazioni mandano i soldati; se è con noi, il Robot nero ferma mezza squadra prima che arrivi. Se la
## base ha un ingresso solo passano tutti di lì.
func start_siege(level: int = -1) -> bool:
	if not start(level, "macchina", -1, true):
		return false
	GameState.attack_timer = maxi(GameState.attack_timer, SIEGE_HOLD)
	return true


## La trivella si fa sentire. goal ed entry a scelta solo nei test. Ritorna false se nella base non
## c'è niente da prendere.
func start(level: int = -1, goal := "", target := -1, siege := false) -> bool:
	if is_active():
		return false
	if level < 0:
		# Le prime squadre sono piccole: c'è il tempo di capire come ci si difende
		level = mini(EnemyManager.current_level(), FIRST_LEVEL + LEVEL_STEP * GameState.stats.get("raids", 0))
	_map = RaidMap.new(GameState.base_graph)
	_fields.clear()
	var plan := _plan(goal, target)
	if plan.is_empty():
		return false
	var queue := squad(level)
	var from := queue.map(func(_k): return 0)
	var second := {}
	if siege:                    # la seconda squadra entra insieme alla prima, uno per parte
		second = _second_entry(plan)
		var more := squad(level, 1.0 - StoryData.ALLY_SIEGE if StoryManager.has_ally() else 1.0)
		for i in more.size():
			queue.insert(mini(2 * i + 1, queue.size()), more[i])
			from.insert(mini(2 * i + 1, from.size()), 0 if second.is_empty() else 1)
	var radar := EnemyManager.radar_level()
	var warning := WARNING + WARNING_PER_RADAR * radar
	GameState.raid = { "phase": "scavo", "left": warning, "total": warning, "entry": plan["entry"], "side": plan["side"],
		"target": plan["target"], "goal": plan["goal"], "res": plan["res"], "known": radar > 0 or plan["goal"] in ["macchina", "nucleo", "liberazione"],
		"level": level, "job": 0.0, "done": false, "stolen": 0, "queue": queue, "from": from, "second": second, "units": [], "guards": {},
		"turrets": {}, "focus": -1, "time": 0.0, "killed": 0, "escaped": 0, "spawn": 0.0, "last_id": 0,
		"capture": -1, "captured": 0, "freed": 0 }
	if siege and StoryManager.sends_soldiers():
		_send_soldiers()
	for key: String in ["raids", "machine_raids"] if on_machine() else ["raids"]:
		GameState.stats[key] = GameState.stats.get(key, 0) + 1
	announced.emit()
	return true


## I componenti della squadra per il livello dei nemici; share: quanta parte ne arriva.
static func squad(level: int, share := 1.0) -> Array:
	var points := (SQUAD_BASE + SQUAD_PER_LEVEL * level) * share
	var result := []
	while result.size() < SQUAD_MAX:
		var fit: Array = KINDS.keys().filter(func(k): return KINDS[k]["from"] <= level and KINDS[k]["points"] <= points + 0.05)
		if fit.is_empty():
			break
		var kind: String = fit[randi() % fit.size()]
		result.append(kind)
		points -= KINDS[kind]["points"]
	return result


## Obiettivo e punto d'ingresso: { target, goal, res, entry, side }, vuoto se non c'è niente.
func _plan(goal: String, target: int) -> Dictionary:
	var graph: BaseGraph = GameState.base_graph
	if goal in ["macchina", "nucleo"]:
		var room := FinalProject.raid_target()
		var way := _pick_entry(room) if graph.nodes.has(room) else {}
		return {} if way.is_empty() else { "target": room, "goal": _machine_goal(room), "res": "", "entry": way["cell"], "side": way["side"] }
	# Chi è nella Cella vengono a riprenderselo, prima di ogni altra cosa
	if Prison.is_held() and goal in ["", "liberazione"] and target in [-1, Prison.room().id]:
		var way := _pick_entry(Prison.room().id)
		if not way.is_empty():
			return { "target": Prison.room().id, "goal": "liberazione", "res": "", "entry": way["cell"], "side": way["side"] }
	var choices := []
	var others := []
	# Se ci sono ricambi da parte i ladri vanno lì: chi li tiene in fondo alla base se li tiene
	var store: RoomData = SpareParts.room() if SpareParts.stock() > 0 and target in [-1, SpareParts.room().id] else null
	if store != null and target == store.id and goal in ["", "furto"]:
		choices.append([store.id, "furto", PARTS])
	for id: int in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if target != -1 and id != target:
			continue
		if room.type in SABOTAGE_ROOMS and goal in ["", "sabotaggio"]:
			choices.append([id, "sabotaggio", ""])
		if LOOT_ROOMS.has(room.type) and goal in ["", "furto"]:
			(choices if store == null else others).append([id, "furto", LOOT_ROOMS[room.type]])
			if store != null:
				choices.append([store.id, "furto", PARTS])
	choices.shuffle()
	for choice: Array in choices + others:
		var gate := _pick_entry(choice[0])
		if not gate.is_empty():
			return { "target": choice[0], "goal": choice[1], "res": choice[2], "entry": gate["cell"], "side": gate["side"] }
	return {}


## Da dove entrano: un punto della rete che tocca la roccia, tra i più lontani dall'obiettivo.
## Solo se non ce n'è nessuno bucano la parete di una stanza; e se al Cantiere non si arriva da
## nessuna parte, sbucano dritti lì dentro.
func _pick_entry(target: int) -> Dictionary:
	var way := _map.field(RaidMap.floor_cells(target), DOOR_DETOUR)
	for from_rooms: bool in [false, true]:
		var gates := entry_points(_map, from_rooms).filter(func(g): return way.has(g["cell"]) and _map.room_at(g["cell"]) != target)
		if gates.is_empty():
			continue
		var most: float = gates.map(func(g): return way[g["cell"]]).max()
		var far := gates.filter(func(g): return way[g["cell"]] >= most * 0.6)
		return far[randi() % far.size()]
	if GameState.base_graph.nodes[target].type == FinalProject.SITE_TYPE:
		var walls := entry_points(_map, true).filter(func(g): return _map.room_at(g["cell"]) == target)
		return {} if walls.is_empty() else walls[randi() % walls.size()]
	return {}


## «macchina» se vanno al Cantiere, «nucleo» se il nucleo è ancora in un Laboratorio.
static func _machine_goal(room: int) -> String:
	return "macchina" if GameState.base_graph.nodes[room].type == FinalProject.SITE_TYPE else "nucleo"


## L'altro ingresso dell'assedio: lontano dal primo e non proprio accanto all'obiettivo, anche bucando
## la parete di una stanza. Vuoto se nella base non c'è un secondo punto abbastanza lontano.
func _second_entry(plan: Dictionary) -> Dictionary:
	var way := _map.field(RaidMap.floor_cells(plan["target"]), DOOR_DETOUR)
	var apart := _map.field([plan["entry"]])
	for from_rooms: bool in [false, true]:
		var best := {}
		for gate: Dictionary in entry_points(_map, from_rooms):
			if not way.has(gate["cell"]) or _map.room_at(gate["cell"]) == plan["target"] or apart.get(gate["cell"], 0.0) < SIEGE_APART:
				continue
			var worth := minf(apart[gate["cell"]], way[gate["cell"]])
			if worth > best.get("worth", 0.0):
				best = { "entry": gate["cell"], "side": gate["side"], "worth": worth }
		if not best.is_empty():
			best.erase("worth")
			return best
	return {}


## I punti dove una trivella può sbucare: { cell, side: da che parte arriva }.
static func entry_points(map: RaidMap, from_rooms := false) -> Array:
	var graph: BaseGraph = GameState.base_graph
	var result := []
	var cells: Array = map.rooms.keys() if from_rooms else graph.passages.keys()
	for sides: Array in [[Vector2i.LEFT, Vector2i.RIGHT], [Vector2i.DOWN]]:
		for cell: Vector2i in cells:
			if not from_rooms and (not graph.is_open(cell) or graph.defenses.has(cell)):
				continue
			for side: Vector2i in sides:
				if not map.rooms.has(cell + side) and not graph.passages.has(cell + side):
					result.append({ "cell": cell, "side": side })
		if not result.is_empty():
			break
	return result


## La strada che faranno, per disegnarla (solo se si sa dove vanno). gate: da quale ingresso.
func route(gate := 0) -> Array[Vector2i]:
	if gate >= gates().size():
		return []
	_refresh_map()
	var entry: Vector2i = gates()[gate]["entry"]
	var way: Array[Vector2i] = [entry]
	way.append_array(_map.path(entry, _field("meta"), DOOR_DETOUR))
	return way


## Le strade da tutti gli ingressi.
func routes() -> Array:
	return range(gates().size()).map(func(g): return route(g))


# --- La simulazione ---

## Un passo di dt secondi.
func step(dt: float) -> void:
	var raid: Dictionary = GameState.raid
	if raid.is_empty():
		return
	raid["time"] += dt
	_refresh_map()
	match raid["phase"]:
		"scavo":
			raid["left"] -= dt
			_look -= dt
			if _look <= 0.0:
				_look = 0.5
				_call_guards()
			_move_guards(dt)
			if raid["left"] <= 0.0:
				_break_in()
		"dentro":
			_look -= dt
			if _look <= 0.0:
				_look = 0.5
				_follow_the_core()
				_miss_the_captive()
				_mark_rooms()
				_lit = GameState.base_graph.lit_cells()
				_fields.erase("caccia")
				_fields.erase("preda")
				_call_guards()
				_choose_captive()
				_keep_posted()
			_spawn(dt)
			_move_guards(dt)
			_struggle(dt)
			_fire_turrets(dt)
			for unit: Dictionary in raid["units"].duplicate():
				if unit["hp"] > 0.0:
					_act(unit, dt)
			if raid["units"].is_empty() and raid["queue"].is_empty() and escorts() == 0:
				raid["phase"] = "rientro"
				raid["time"] = 0.0
				_mark_rooms()
				_report()
		"rientro":
			_move_guards(dt)
			if raid["guards"].is_empty() or raid["time"] > 30.0:
				GameState.raid = {}
				GameState.staff_changed.emit()


## Rifà la mappa se la base è cambiata.
func _refresh_map() -> void:
	if _map == null or _map._graph != GameState.base_graph or _map.stamp != RaidMap.stamp_of(GameState.base_graph):
		_map = RaidMap.new(GameState.base_graph)
		_fields.clear()
		if coming():
			GameState.raid.erase("posts")      # una porta in più: forse ci si apposta altrove


## Il nucleo è uscito dal Laboratorio mentre arrivavano: cambiano strada e vanno al Cantiere.
func _follow_the_core() -> void:
	var raid: Dictionary = GameState.raid
	var room := FinalProject.raid_target() if raid["goal"] == "nucleo" and raid["job"] <= 0.0 and not raid["done"] else -1
	if room == -1 or _machine_goal(room) == "nucleo":
		return
	raid["target"] = room
	raid["goal"] = "macchina"
	_fields.erase("meta")


## Venivano a liberare un prigioniero che non c'è più: se la prendono con la Cella.
func _miss_the_captive() -> void:
	var raid: Dictionary = GameState.raid
	if raid["goal"] == "liberazione" and not raid["done"] and not Prison.is_held():
		raid["goal"] = "sabotaggio"


## Un campo di distanze, calcolato una volta sola: "meta", "uscita <ingresso>", "posto <ingresso>",
## "caccia", "preda" (chi va preso vivo), "casa <stanza>" o "cella <x> <y>".
func _field(name: String) -> Dictionary:
	if not _fields.has(name):
		var goals: Array = []
		var shut := 0.0
		if name == "meta":
			goals = RaidMap.floor_cells(GameState.raid["target"])
			shut = DOOR_DETOUR
		elif name.begins_with("uscita"):
			goals = [gates()[int(name.get_slice(" ", 1))]["entry"]]
			shut = DOOR_DETOUR
		elif name.begins_with("posto"):
			goals = _muster(int(name.get_slice(" ", 1)))
		elif name.begins_with("cella"):
			goals = [Vector2i(int(name.get_slice(" ", 1)), int(name.get_slice(" ", 2)))]
		elif name == "caccia":
			var prey: Array = alive().filter(func(u): return u["id"] == GameState.raid["focus"])
			goals = (prey if not prey.is_empty() else alive()).map(func(u): return u["cell"])
		elif name == "preda":
			var wanted := wanted_alive()
			goals = [] if wanted.is_empty() else [wanted["next"] if wanted["t"] > 0.5 else wanted["cell"]]
		else:
			goals = RaidMap.floor_cells(int(name.get_slice(" ", 1)))
		_fields[name] = _map.field(goals, shut)
	return _fields[name]


## La trivella buca la parete.
func _break_in() -> void:
	var raid: Dictionary = GameState.raid
	_follow_the_core()
	# Nel frattempo la base può essere cambiata: se il punto o l'obiettivo non ci sono più, se ne cercano altri
	if not _map.links.has(raid["entry"]) or not _field("meta").has(raid["entry"]) or (raid["goal"] == "liberazione" and not Prison.is_held()):
		var plan := _plan(raid["goal"] if on_machine() else "", -1)
		if plan.is_empty():
			GameState.raid = {}
			return
		raid.merge(plan, true)
		raid["known"] = EnemyManager.radar_level() > 0 or raid["goal"] in ["macchina", "nucleo", "liberazione"]
		raid.erase("posts")
		_fields.clear()
	if is_siege() and not _field("meta").has(raid["second"]["entry"]):
		raid["second"] = _second_entry(raid)
		if raid["second"].is_empty():
			raid["from"] = raid["from"].map(func(_g): return 0)
		raid.erase("posts")
		_fields.clear()
	raid["phase"] = "dentro"
	raid["left"] = 0.0
	raid["time"] = 0.0
	_look = 0.0
	entered.emit()
	GameState.room_changed.emit()


func _spawn(dt: float) -> void:
	var raid: Dictionary = GameState.raid
	raid["spawn"] -= dt
	if raid["spawn"] > 0.0 or raid["queue"].is_empty():
		return
	raid["spawn"] = SPAWN_EVERY / gates().size()
	var kind: String = raid["queue"].pop_front()
	var lines: Array = raid.get("from", [])
	var g: int = 0 if lines.is_empty() else lines.pop_front()
	var gate: Dictionary = gates()[mini(g, gates().size() - 1)]
	var unit := _new_unit(kind, raid["level"], gate["entry"], g)
	unit["face"] = -signi(gate["side"].x) if gate["side"].x != 0 else 1
	raid["units"].append(unit)


func _new_unit(kind: String, level: int, cell: Vector2i, gate: int) -> Dictionary:
	GameState.raid["last_id"] += 1
	var hp: float = KINDS[kind]["hp"] * (1.0 + HP_PER_LEVEL * (level - 1))
	return { "id": GameState.raid["last_id"], "kind": kind, "level": level, "hp": hp, "max_hp": hp, "cell": cell, "gate": gate,
		"next": cell, "t": 0.0, "state": "va", "doing": "entra", "cool": 0.4, "loot": 0, "face": 1, "stuck": 0.0 }


## Un intruso: prima chi gli spara, poi la strada, poi il lavoro.
func _act(unit: Dictionary, dt: float) -> void:
	var raid: Dictionary = GameState.raid
	var kind: Dictionary = KINDS[unit["kind"]]
	unit["cool"] -= dt
	if raid["time"] > TIME_LIMIT and unit["state"] != "torna":
		unit["state"] = "torna"
	if is_gripped(unit):         # lo stanno tenendo: si dibatte
		unit["doing"] = "lotta"
		if unit["cool"] <= 0.0:
			unit["cool"] = ALIEN_EVERY
			_hurt_guard(_holding()[0], kind["dps"] * ALIEN_EVERY * GRAB_FIGHT)
		return
	var foe := _guard_in_sight(unit)
	if foe != -1:
		unit["doing"] = "spara"
		_face(unit, place_of(raid["guards"][foe]).x)
		if unit["cool"] <= 0.0:
			unit["cool"] = ALIEN_EVERY
			fired.emit("alieno", place_of(unit), place_of(raid["guards"][foe]))
			_hurt_guard(foe, kind["dps"] * ALIEN_EVERY)
		return
	var gun := _turret_in_sight(unit)
	if gun != BaseLayout.NO_CELL and unit["cool"] <= 0.0:
		unit["cool"] = ALIEN_EVERY
		_face(unit, gun.x + 0.5)
		fired.emit("alieno", place_of(unit), Vector2(gun) + Vector2(0.5, -0.5))
		_hit_defense(gun, kind["dps"] * ALIEN_EVERY)
	if gun != BaseLayout.NO_CELL and unit["kind"] == "ariete":
		unit["doing"] = "spara"
		return
	if unit["state"] == "va" and unit["cell"] == unit["next"] and _map.room_at(unit["cell"]) == raid["target"] \
			and _field("meta").get(unit["cell"], INF) <= 0.0:
		unit["state"] = "lavora"
	if unit["state"] == "lavora":
		unit["doing"] = "lavora"
		_work(unit, dt)
		return
	_walk(unit, _way_of(unit), kind["speed"], dt, true)
	var out: Vector2i = gates()[mini(unit.get("gate", 0), gates().size() - 1)]["entry"]
	if unit["state"] == "torna" and unit["cell"] == out and unit["next"] == out:
		_escape(unit)
	elif unit["stuck"] > 10.0:
		_escape(unit)            # tagliato fuori: si scava una via di fuga


## Dove sta andando un intruso: alla meta, o al buco da cui è entrato.
static func _way_of(unit: Dictionary) -> String:
	return "uscita %d" % mini(unit.get("gate", 0), gates().size() - 1) if unit["state"] == "torna" else "meta"


## Un tratto di strada verso le mete del campo. Le porte blindate fermano gli intrusi (shut).
func _walk(actor: Dictionary, goal: String, speed: float, dt: float, shut: bool) -> bool:
	if actor["cell"] == actor["next"]:
		var next := _map.step_down(actor["cell"], _field(goal), DOOR_DETOUR if shut else 0.0)
		if next == actor["cell"]:
			if _field(goal).get(actor["cell"], INF) > 0.0:
				actor["stuck"] = actor.get("stuck", 0.0) + dt
			actor["doing"] = "fermo"
			return false
		if shut and GameState.base_graph.is_sealed(next):
			_face(actor, next.x + 0.5)
			actor["doing"] = "sfonda"
			if actor["cool"] <= 0.0:
				actor["cool"] = ALIEN_EVERY
				_hit_defense(next, KINDS[actor["kind"]]["dps"] * KINDS[actor["kind"]]["breach"] * ALIEN_EVERY)
			return false
		actor["next"] = next
	if not RaidMap.advance(actor, speed, dt, _map):
		return false
	actor["stuck"] = 0.0
	return true


static func _face(actor: Dictionary, x: float) -> void:
	if absf(x - place_of(actor).x) > 0.05:
		actor["face"] = 1 if x > place_of(actor).x else -1


func _work(unit: Dictionary, dt: float) -> void:
	var raid: Dictionary = GameState.raid
	var first: Array = raid["units"].filter(func(u): return u["state"] == "lavora")
	raid["job"] += dt / JOB_TIME / (MACHINE_JOB if on_machine() else 1.0) * (1.0 if is_same(first[0], unit) else JOB_HELP)
	if raid["job"] < 1.0:
		return
	raid["job"] = 1.0
	raid["done"] = true
	for u: Dictionary in raid["units"]:
		u["state"] = "torna"
	raid["queue"].clear()
	raid["from"] = []
	var room: RoomData = GameState.base_graph.nodes[raid["target"]]
	var name := room_name(room.type)
	if raid["goal"] in WRECKING:
		# Non la distruggono mai del tutto: una stanza persa così sarebbe una beffa
		var damage: int = mini(SABOTAGE + SABOTAGE_PER_LEVEL * raid["level"], room.hp - 5)
		if damage > 0:
			_damage.apply_damage_to_room(raid["target"], damage, "sabotaggio alieno")
		job_done.emit("💥 Gli intrusi hanno sabotato %s: −%d HP. %sOra scappano." % [name, maxi(damage, 0),
			FinalProject.sabotage() + " " if on_machine() else ""])
	elif raid["goal"] == "liberazione":
		var out := _captives_out(unit.get("gate", 0))
		raid["freed"] = out.size()
		raid["units"].append_array(out)
		job_done.emit("💥 Hanno liberato %s: scappano insieme, fermateli prima che escano!" % ("il prigioniero" if out.size() == 1 else "i prigionieri"))
	else:
		var loot := 0
		if raid["res"] == PARTS:                       # metà della scorta
			loot = SpareParts.take(ceili(SpareParts.stock() / 2.0))
		else:
			var there: int = GameState.resources[raid["res"]]
			loot = mini(LOOT + LOOT_PER_LEVEL * raid["level"] + int(there * LOOT_SHARE), int(there * LOOT_MAX))
			GameState.resources[raid["res"]] -= loot
		raid["stolen"] = loot
		var hands: Array = first.duplicate()
		for i in hands.size():
			hands[i]["loot"] = loot / hands.size() + (1 if i < loot % hands.size() else 0)
		GameState.resources_changed.emit()
		job_done.emit("💥 Gli intrusi hanno preso %d%s e scappano: fermali prima che escano!" % [loot, resource_icon(raid["res"])])


## Che cosa vogliono, per le frasi: «sabotare l'Officina», «distruggere la macchina nel Cantiere»; o,
## con doing, che cosa stanno facendo: «sabotando l'Officina».
static func aim(doing := false) -> String:
	var goal: String = GameState.raid["goal"]
	var verb: String = GOAL_NAMES[goal][1 if doing else 0]
	var room: RoomData = GameState.base_graph.nodes.get(GameState.raid["target"])
	if goal in ["sabotaggio", "furto"]:
		return "%s %s" % [verb, "la stanza" if room == null else room_name(room.type)]
	# Nelle altre frasi l'articolo c'è già: «…la macchina nel Cantiere», «…chi tieni nella Cella»
	return verb.get_slice(" nel", 0).trim_suffix(" dalla") if room == null else "%s %s" % [verb, StaffRules.room_name(room.type)]


## I piani da cui entrano: floors("il piano", "i piani") → «il piano 3» o «i piani 3 e 6».
static func floors(one: String, many: String) -> String:
	var at := gates().map(func(g): return -g["entry"].y)
	return "%s %d" % [one, at[0]] if at.size() < 2 or at[0] == at[1] else "%s %d e %d" % [many, maxi(at[0], at[1]), mini(at[0], at[1])]


## Il nome della stanza con l'articolo, per le frasi.
static func room_name(type: int) -> String:
	var name := StaffRules.room_name(type)
	if name[0] in "AEIOUH":
		return "l'" + name
	return ("la " if name.ends_with("a") or name == "Serra" else "lo " if name.begins_with("St") else "il ") + name


static func resource_icon(res: String) -> String:
	return { "leghe": "⚙️", PARTS: "📦" }.get(res, "💾")


func _escape(unit: Dictionary) -> void:
	GameState.raid["units"].erase(unit)
	GameState.raid["escaped"] += 1


## Ferisce un intruso; se cade lascia quello che portava via, più qualcosa da studiare.
func hurt_unit(unit: Dictionary, amount: float) -> void:
	if unit["hp"] <= 0.0:
		return
	unit["hp"] -= amount
	if unit["hp"] > 0.0:
		return
	var raid: Dictionary = GameState.raid
	raid["units"].erase(unit)
	raid["killed"] += 1
	_give_back(unit)
	GameState.resources["dati"] += KILL_DATA
	GameState.resources["leghe"] += KILL_METAL
	GameState.resources_changed.emit()
	_fields.erase("caccia")
	unit_killed.emit(unit)


## Quello che portava via torna al suo posto.
func _give_back(unit: Dictionary) -> void:
	var raid: Dictionary = GameState.raid
	if unit["loot"] <= 0:
		return
	if raid["res"] == PARTS:
		SpareParts.put_back(unit["loot"])
	else:
		GameState.resources[raid["res"]] += unit["loot"]
	raid["stolen"] -= unit["loot"]


# --- Prenderne uno vivo ---

## L'intruso con quel numero, {} se non c'è più.
static func unit_by_id(id: int) -> Dictionary:
	for unit: Dictionary in alive():
		if unit["id"] == id:
			return unit
	return {}


## Chi le guardie devono prendere vivo, {} se nessuno.
static func wanted_alive() -> Dictionary:
	return unit_by_id(GameState.raid.get("capture", -1))


## Lo stanno tenendo fermo.
static func is_gripped(unit: Dictionary) -> bool:
	return unit.get("gripped", false) and unit["id"] == GameState.raid.get("capture", -1) and not _holding().is_empty()


## Le guardie che gli sono addosso.
static func _holding() -> Array:
	var guards: Dictionary = GameState.raid["guards"]
	return guards.keys().filter(func(id): return guards[id]["doing"] == "afferra")


## Quante guardie ne stanno portando uno nella Cella.
static func escorts() -> int:
	return GameState.raid.get("guards", {}).values().filter(func(g): return g.has("captive")).size()


## Perché un intruso non si può prendere vivo ("" se si può).
static func capture_error(unit: Dictionary) -> String:
	var why := Prison.hold_error(escorts())
	if why != "":
		return why
	var hands: int = GRAB_HANDS.get(unit["kind"], 1)
	if ready_guards().filter(func(s): return can_reach(s)).size() - escorts() < hands:
		return "Serve un Addetto Sicurezza che possa arrivarci" if hands == 1 else "È grosso: per tenerlo servono %d Addetti Sicurezza" % hands
	return ""


## «Prendetelo vivo»: nessuno gli spara più, e le guardie gli vanno addosso. Ridato, si annulla.
static func order_capture(id: int) -> void:
	var raid: Dictionary = GameState.raid
	var off: bool = raid.get("capture", -1) == id
	raid["capture"] = -1 if off else id
	raid["spared"] = id if off else -1      # se non lo si vuole vivo non ci riprovano da sole
	if raid["focus"] == id:
		raid["focus"] = -1


## Chi è stato scelto si può ancora prendere? E se nessuno è stato scelto, con l'ordine lasciato acceso nella
## Cella si prende vivo l'ultimo che resta. Le guardie appostate più vicine lasciano il posto e gli vanno incontro.
func _choose_captive() -> void:
	var raid: Dictionary = GameState.raid
	var unit := wanted_alive()
	if unit.is_empty() or capture_error(unit) != "":
		raid["capture"] = -1
		unit = {}
		if Prison.state()["auto"] and raid["queue"].is_empty() and raid["units"].size() == 1 and not raid["done"] \
				and raid["units"][0]["id"] != raid.get("spared", -1) and capture_error(raid["units"][0]) == "":
			unit = raid["units"][0]
			raid["capture"] = unit["id"]
			raid["focus"] = -1
	if unit.is_empty():
		return
	var way := _field("preda")
	var near: Array = raid["guards"].keys().filter(func(id): return id >= 0 and raid["guards"][id]["state"] != "torna" and not raid["guards"][id].has("captive"))
	near.sort_custom(func(a, b): return way.get(raid["guards"][a]["cell"], INF) < way.get(raid["guards"][b]["cell"], INF))
	for id: int in near.slice(0, GRAB_HANDS.get(unit["kind"], 1) + 1):
		if raid["guards"][id]["state"] == "apposta":
			raid["guards"][id]["state"] = "corre"


## Gli è addosso: a meno di una casella, e non da un piano all'altro. Vale anche a metà di una scala, dove lui si
## ferma a sparare.
static func _is_on(guard: Dictionary, unit: Dictionary) -> bool:
	var gap := place_of(guard) - place_of(unit)
	return absf(gap.x) <= GRAB_RANGE and absf(gap.y) <= GRAB_HEIGHT


## Lo tengono fermo finché non si arrende: prima se sono in tanti e robusti, e se lui è ferito.
func _struggle(dt: float) -> void:
	var unit := wanted_alive()
	if unit.is_empty():
		return
	var holding := _holding()
	unit["gripped"] = not holding.is_empty()
	if holding.size() < GRAB_HANDS.get(unit["kind"], 1):
		unit["grip"] = maxf(unit.get("grip", 0.0) - dt * 0.2, 0.0)
		return
	var strength := 0.0
	for id: int in holding:
		var stats := staff_by_id(id).stats
		strength += 0.5 + (stats.get("resistenza", 5) + stats.get("reattivita", 5)) / 20.0
	unit["grip"] = unit.get("grip", 0.0) + dt * strength / (GRAB_TIME[unit["kind"]] * lerpf(GRAB_HURT, 1.0, unit["hp"] / unit["max_hp"]))
	if unit["grip"] >= 1.0:
		_seize(unit, holding)


## Preso: lo porta via la guardia più in forma, le altre tornano a combattere.
func _seize(unit: Dictionary, holding: Array) -> void:
	var raid: Dictionary = GameState.raid
	raid["units"].erase(unit)
	raid["capture"] = -1
	_give_back(unit)
	unit["loot"] = 0
	GameState.resources_changed.emit()
	holding.sort_custom(func(a, b): return staff_by_id(a).salute > staff_by_id(b).salute)
	for id: int in holding:
		raid["guards"][id]["doing"] = "fermo"
	var guard: Dictionary = raid["guards"][holding[0]]
	guard["captive"] = unit
	guard["state"] = "corre"
	_fields.erase("caccia")
	captured.emit(unit, staff_by_id(holding[0]))


## La guardia che ne porta uno: va nella Cella, e lo chiude dentro. Se non si può più, lui si libera.
func _escort(guard: Dictionary, dt: float) -> void:
	var cell := Prison.room()
	if cell == null:
		_slip(guard)
		return
	var home := "casa %d" % cell.id
	if guard["cell"] != guard["next"] or _field(home).get(guard["cell"], INF) > 0.0:
		if not _walk(guard, home, ESCORT_SPEED, dt, false) and guard.get("stuck", 0.0) > 3.0:
			_slip(guard)
		return
	if Prison.hold_error() != "":
		_slip(guard)
		return
	var unit: Dictionary = guard["captive"]
	Prison.lock(unit, unit.get("level", GameState.raid["level"]))
	GameState.raid["captured"] = GameState.raid.get("captured", 0) + 1
	guard.erase("captive")
	guard["doing"] = "fermo"
	jailed.emit(unit)
	GameState.room_changed.emit()


## Si libera dalla guardia, e cerca di andarsene.
func _slip(guard: Dictionary) -> void:
	var unit: Dictionary = guard["captive"]
	guard.erase("captive")
	unit.merge({ "cell": guard["cell"], "next": guard["cell"], "t": 0.0, "state": "torna", "doing": "cammina", "cool": 0.5,
		"stuck": 0.0, "grip": 0.0, "gripped": false }, true)
	GameState.raid["units"].append(unit)
	slipped.emit(unit)


## La Cella è aperta: chi c'era dentro è in mezzo alla stanza, e vuole uscire.
func _captives_out(gate: int) -> Array:
	var cells: Array = RaidMap.floor_cells(Prison.room().id)
	var result := []
	for prisoner: Dictionary in Prison.let_out():
		var unit := _new_unit(prisoner["kind"], prisoner["level"], cells[result.size() % cells.size()], gate)
		unit["hp"] *= prisoner["hp"]
		unit["studied"] = prisoner["studied"]
		unit["state"] = "torna"
		result.append(unit)
	return result


## La serratura va a corrente: al buio tiene per un ciclo, poi si apre.
func _watch_the_cell() -> void:
	if not Prison.is_held() or Prison.is_locked():
		Prison.state()["dark"] = 0
		return
	Prison.state()["dark"] += 1
	if Prison.state()["dark"] == 1:
		cell_dark.emit()
	else:
		break_out()


## Chi era nella Cella scappa verso il punto più lontano da cui si può uscire: è un'incursione al contrario. Se
## gli intrusi sono già nella base si unisce a loro; se stanno arrivando, o non c'è una strada, è già fuori.
func break_out() -> void:
	if not Prison.is_held() or GameState.raid.get("phase", "") == "rientro":
		return
	if inside():
		GameState.raid["units"].append_array(_captives_out(0))
		broke_out.emit(0)
		return
	_refresh_map()
	var gate := _pick_entry(Prison.room().id)
	if coming() or gate.is_empty():
		broke_out.emit(Prison.let_out().size())
		return
	GameState.raid = { "phase": "dentro", "left": 0.0, "total": 1.0, "entry": gate["cell"], "side": gate["side"], "target": Prison.room().id,
		"goal": "fuga", "res": "", "known": true, "level": EnemyManager.current_level(), "job": 0.0, "done": false, "stolen": 0, "queue": [],
		"from": [], "second": {}, "units": [], "guards": {}, "turrets": {}, "focus": -1, "time": 0.0, "killed": 0, "escaped": 0,
		"spawn": 0.0, "last_id": 0, "capture": -1, "captured": 0, "freed": 0 }
	GameState.raid["units"] = _captives_out(0)
	_fields.clear()
	_look = 0.0
	broke_out.emit(0)
	GameState.room_changed.emit()


# --- Torrette e porte ---

func _fire_turrets(dt: float) -> void:
	var raid: Dictionary = GameState.raid
	var graph: BaseGraph = GameState.base_graph
	for cell: Vector2i in graph.defenses:
		if not Defenses.is_live(graph, cell, _lit):
			continue
		raid["turrets"][cell] = raid["turrets"].get(cell, 0.0) - dt
		if raid["turrets"][cell] > 0.0:
			continue
		var best := {}
		var best_far := INF
		for unit: Dictionary in raid["units"]:
			var far := absf(place_of(unit).x - cell.x - 0.5)
			if unit["id"] == raid.get("capture", -1):
				continue             # lo vogliamo vivo
			if far <= Defenses.TURRET_RANGE and _map.sees(cell, unit["cell"], true):
				if unit["id"] == raid["focus"]:
					far = -1.0
				if far < best_far:
					best = unit
					best_far = far
		if best.is_empty():
			continue
		raid["turrets"][cell] = Defenses.TURRET_EVERY
		fired.emit("torretta", Vector2(cell) + Vector2(0.5, 0), place_of(best))
		hurt_unit(best, Defenses.TURRET_DAMAGE)


func _turret_in_sight(unit: Dictionary) -> Vector2i:
	var graph: BaseGraph = GameState.base_graph
	for cell: Vector2i in graph.defenses:
		if cell.y == unit["cell"].y and absf(place_of(unit).x - cell.x - 0.5) <= ALIEN_RANGE \
				and Defenses.stands(graph, cell, Defenses.TURRET) and _map.sees(unit["cell"], cell):
			return cell
	return BaseLayout.NO_CELL


## Gli HP sono interi: quello che avanza di un colpo si somma al prossimo.
func _hit_defense(cell: Vector2i, amount: float) -> void:
	var d: Dictionary = GameState.base_graph.defenses[cell]
	var total: float = d.get("rest", 0.0) + amount
	d["rest"] = total - int(total)
	_damage.damage_defense(cell, int(total))


# --- Gli Addetti Sicurezza ---

## Chi può accorrere, anche se dormiva: sta in piedi e non è già in Infermeria.
static func ready_guards() -> Array:
	return GameState.staff.filter(func(s: StaffData): return s.role == StaffData.Role.ADDETTO_SICUREZZA \
		and home_of(s) != -1 and is_fit(s) and s.on_break != ShiftManager.Break.CURE)


## Ha una strada per arrivare dove vanno gli intrusi? Il conto si rifà solo se cambiano la base o la meta.
static func can_reach(s: StaffData) -> bool:
	var stamp := [RaidMap.stamp_of(GameState.base_graph), GameState.raid.get("target", -1)].hash()
	if _reach_stamp != stamp:
		_reach_stamp = stamp
		_reach = RaidMap.new(GameState.base_graph).field(RaidMap.floor_cells(GameState.raid.get("target", -1)))
	return RaidMap.floor_cells(home_of(s)).any(func(c): return _reach.has(c))


static var _reach := {}
static var _reach_stamp := 0


## Da dove parte e dove torna: la stanza in cui si trova o, per chi dorme senza un letto, il suo posto.
static func home_of(s: StaffData) -> int:
	if GameState.base_graph.nodes.has(s.assigned_room_id):
		return s.assigned_room_id
	return s.post_room_id if GameState.base_graph.nodes.has(s.post_room_id) else -1


## Sta in piedi e ascolta gli ordini.
static func is_fit(s: StaffData) -> bool:
	return s.salute >= GUARD_READY and s.catatonic_cycles == 0 and not s.mad and not s.is_on_strike()


## Danni al secondo di un Addetto Sicurezza, con l'equipaggiamento della sua Guardiola.
static func guard_dps(s: StaffData) -> float:
	return (GUARD_DPS + GUARD_DPS_PER_STAT * (s.stats.get("vigilanza", 5) + s.stats.get("reattivita", 5))) \
		* s.get_efficiency() * (1.0 + PatrolManager.DAMAGE_PER_LEVEL * PatrolManager.gear(s))


## Chi va incontro agli intrusi, da dove si trova. Mentre la trivella si avvicina escono solo le
## guardie di una Guardiola che funziona, e si appostano; le altre accorrono quando sono entrati.
func _call_guards() -> void:
	var guards: Dictionary = GameState.raid["guards"]
	for s: StaffData in ready_guards():
		if guards.has(s.id) or (coming() and PatrolManager.gear(s) == 0):
			continue
		var home: Array = RaidMap.floor_cells(home_of(s))
		var from: Vector2i = home[s.id % home.size()]
		if _map.links.has(WalkManager.cell_of_walker(s.id)):      # era per strada: parte da lì
			from = WalkManager.cell_of_walker(s.id)
		var guard := { "cell": from, "next": from, "t": 0.0, "state": "corre", "doing": "fermo", "cool": 0.0, "wound": 0.0, "face": 1 }
		if GameState.patrols.has(s.id):      # era di ronda: parte da lì
			for key in ["cell", "next", "t", "face"]:
				guard[key] = GameState.patrols[s.id][key]
		if PatrolManager.gear(s) > 0:
			# Nell'assedio si dividono: metà da una parte e metà dall'altra
			guard["state"] = "apposta"
			guard["gate"] = guards.values().filter(func(g): return g["state"] == "apposta").size() % gates().size()
		guards[s.id] = guard
	for id: int in guards.keys():
		if staff_by_id(id) == null:
			if guards[id].has("captive"):
				_slip(guards[id])
			guards.erase(id)
	# Le ronde rimaste (chi non può combattere) tornano nella loro stanza
	GameState.patrols.clear()


## Dove si appostano contro chi entra da quell'ingresso: sulla strada tra la trivella e la Guardiola,
## tre caselle prima, oppure subito dietro la prima porta blindata che trovano.
func _muster(gate := 0) -> Array:
	var raid: Dictionary = GameState.raid
	var posts: Dictionary = raid.get_or_add("posts", {})
	if not posts.has(gate):
		posts[gate] = []
		var entry: Vector2i = gates()[mini(gate, gates().size() - 1)]["entry"]
		for room: RoomData in PatrolManager.guardhouses():
			var way: Array[Vector2i] = _map.path(entry, _map.field(RaidMap.floor_cells(room.id)))
			if way.is_empty():
				continue
			var spot := way[mini(MUSTER_FAR, way.size()) - 1]
			for i in mini(way.size() - 1, MUSTER_DOOR):
				if GameState.base_graph.is_sealed(way[i]):
					spot = way[i + 1]
					break
			posts[gate].append(spot)
	return posts[gate]


## Chi è appostato resta lì finché gli intrusi devono ancora passarci davanti.
func _keep_posted() -> void:
	var raid: Dictionary = GameState.raid
	if raid["units"].is_empty() and not raid["queue"].is_empty():
		return
	var expected := {}
	for unit: Dictionary in raid["units"]:
		expected[unit["cell"]] = true
		for cell in _map.path(unit["cell"], _field(_way_of(unit)), DOOR_DETOUR):
			expected[cell] = true
	# Chi deve ancora entrare da quella parte
	var later: Array = raid.get("from", []).map(func(g): return gates()[mini(g, gates().size() - 1)]["entry"])
	for guard: Dictionary in raid["guards"].values():
		var post: int = guard.get("gate", 0)
		if guard["state"] == "apposta" and not _muster(post).any(func(c): return expected.has(c)) \
				and (not is_siege() or gates()[mini(post, gates().size() - 1)]["entry"] not in later):
			guard["state"] = "corre"


func _move_guards(dt: float) -> void:
	var raid: Dictionary = GameState.raid
	for id: int in raid["guards"].keys():
		var guard: Dictionary = raid["guards"][id]
		var s := staff_by_id(id)
		if s == null:
			raid["guards"].erase(id)
			continue
		guard["cool"] -= dt
		if guard.has("captive"):
			_escort(guard, dt)
			continue
		var over: bool = raid["phase"] == "rientro" or (inside() and raid["units"].is_empty() and raid["queue"].is_empty())
		if guard["state"] == "apposta" and not over and _unit_in_sight(guard).is_empty():
			var post: int = mini(guard.get("gate", 0), gates().size() - 1)
			if not _walk(guard, "posto %d" % post, GUARD_SPEED, dt, false):
				guard["doing"] = "fermo"
				_face(guard, gates()[post]["entry"].x + 0.5)
			continue
		# I soldati non inseguono nessuno: restano al Cantiere finché c'è qualcuno da fermare
		if guard["state"] == "presidia" and not over and _unit_in_sight(guard).is_empty():
			guard["wait"] -= dt               # scendono uno alla volta
			if guard["wait"] <= 0.0 and not _walk(guard, "cella %d %d" % [guard["post"].x, guard["post"].y], GUARD_SPEED, dt, false):
				guard["doing"] = "fermo"
			continue
		if guard["state"] == "torna" or over:
			var home := "casa %d" % home_of(s) if id >= 0 else "cella %d %d" % [guard["from"].x, guard["from"].y]
			if not _walk(guard, home, GUARD_SPEED, dt, false) and guard["cell"] == guard["next"] \
					and (raid["phase"] == "rientro" or guard["state"] == "torna"):
				if guard["state"] != "torna":
					s.stanchezza = mini(s.stanchezza + GUARD_TIRED, 100)
					s.stress = mini(s.stress + GUARD_STRESS, 100)
				if guard["state"] != "torna" or raid["phase"] == "rientro":
					raid["guards"].erase(id)
			continue
		var prey := _unit_in_sight(guard)
		if prey.is_empty():
			var wanted := wanted_alive() if id >= 0 else {}
			if wanted.is_empty():
				_walk(guard, "caccia", GUARD_SPEED, dt, false)
			elif _is_on(guard, wanted):
				guard["doing"] = "afferra"
				_face(guard, place_of(wanted).x)
			else:
				_walk(guard, "preda", GUARD_SPEED, dt, false)
			continue
		guard["doing"] = "spara"
		_face(guard, place_of(prey).x)
		if guard["cool"] <= 0.0:
			guard["cool"] = GUARD_EVERY
			fired.emit("guardia", place_of(guard), place_of(prey))
			hurt_unit(prey, guard_dps(s) * GUARD_EVERY)


func _unit_in_sight(guard: Dictionary) -> Dictionary:
	var best := {}
	var best_far := INF
	for unit: Dictionary in GameState.raid["units"]:
		if unit["id"] == GameState.raid.get("capture", -1):
			continue                 # lo vogliamo vivo
		var far := absf(place_of(unit).x - place_of(guard).x)
		if far <= GUARD_RANGE and _map.sees(guard["cell"], unit["cell"], true):
			if unit["id"] == GameState.raid["focus"]:
				far = -1.0
			if far < best_far:
				best = unit
				best_far = far
	return best


## La guardia più vicina che l'intruso vede (-1 se nessuna). Chi si ritira viene lasciato andare.
func _guard_in_sight(unit: Dictionary) -> int:
	var best := -1
	var best_far := ALIEN_RANGE + 0.001
	for id: int in GameState.raid["guards"]:
		var guard: Dictionary = GameState.raid["guards"][id]
		var far := absf(place_of(unit).x - place_of(guard).x)
		if guard["state"] != "torna" and far < best_far and _map.sees(unit["cell"], guard["cell"]):
			best = id
			best_far = far
	return best


func _hurt_guard(id: int, amount: float) -> void:
	var guard: Dictionary = GameState.raid["guards"][id]
	var s := staff_by_id(id)
	guard["wound"] += amount * (1.0 - GUARD_ARMOR * s.stats.get("resistenza", 5)) * (1.0 - PatrolManager.ARMOR_PER_LEVEL * PatrolManager.gear(s))
	s.salute = maxi(s.salute - int(guard["wound"]), 0)
	guard["wound"] -= int(guard["wound"])
	if id < 0:
		GameState.raid["soldiers"][id]["salute"] = s.salute
	if s.salute < GUARD_RETREAT:
		guard["state"] = "torna"
		guard["doing"] = "fermo"
		if guard.has("captive"):
			_slip(guard)
		guard_down.emit(s)


static func staff_by_id(id: int) -> StaffData:
	if id < 0:
		return _soldier(id)
	for s: StaffData in GameState.staff:
		if s.id == id:
			return s
	return null


# --- I soldati ---

## Fanno i conti come una guardia, ma non sono personale: la persona si rifà ogni volta dai dati salvati.
static var _soldiers := {}


static func _soldier(id: int) -> StaffData:
	var data: Dictionary = GameState.raid.get("soldiers", {}).get(id, {})
	if data.is_empty():
		return null
	if not _soldiers.has(id):
		var s := StaffData.new()
		s.id = id
		s.name = "Soldato"
		s.role = StaffData.Role.ADDETTO_SICUREZZA
		s.stats = { "vigilanza": SOLDIER_SKILL, "reattivita": SOLDIER_SKILL, "resistenza": SOLDIER_SKILL }
		s.stress = 0
		s.stanchezza = 0
		_soldiers[id] = s
	_soldiers[id].salute = data["salute"]
	return _soldiers[id]


## Scendono dall'hangar più vicino al Cantiere e ne presidiano il pavimento, uno per lato e uno in mezzo.
func _send_soldiers() -> void:
	var raid: Dictionary = GameState.raid
	var site := FinalProject.site()
	var floor_cells: Array = RaidMap.floor_cells(site.id)
	var far := _map.field(floor_cells)
	var from: Vector2i = floor_cells[0]
	var best := INF
	for room: RoomData in GameState.base_graph.nodes.values():
		if LaunchBays.is_hangar(room):
			for cell: Vector2i in RaidMap.floor_cells(room.id):
				if far.get(cell, INF) < best:
					best = far[cell]
					from = cell
	raid["soldiers"] = {}
	_soldiers.clear()
	for i in StoryData.SOLDIERS:
		var post: Vector2i = floor_cells[roundi((floor_cells.size() - 1) * float(i) / maxi(StoryData.SOLDIERS - 1, 1))]
		raid["soldiers"][-1 - i] = { "salute": 100, "look": i }
		raid["guards"][-1 - i] = { "cell": from, "next": from, "t": 0.0, "state": "presidia", "doing": "fermo", "cool": 0.0, "wound": 0.0,
			"face": 1, "from": from, "post": post, "wait": 0.7 * i }


## Quanti soldati sono ancora in piedi.
static func soldiers_ready() -> int:
	return GameState.raid.get("soldiers", {}).values().filter(func(d): return d["salute"] >= GUARD_RETREAT).size()


# --- Le stanze attraversate ---

## Segna le stanze dove ci sono intrusi: finché ci restano non lavorano.
func _mark_rooms() -> void:
	var busy := {}
	for unit: Dictionary in alive():
		busy[_map.room_at(unit["cell"])] = true
	var changed := false
	for id: int in GameState.base_graph.nodes:
		var room: RoomData = GameState.base_graph.nodes[id]
		if room.invaded != busy.has(id):
			room.invaded = busy.has(id)
			changed = true
	if changed:
		GameState.room_changed.emit()


func _harm_bystanders() -> void:
	for id: int in GameState.base_graph.nodes:
		if GameState.base_graph.nodes[id].invaded:
			for s: StaffData in GameState.staff:
				if s.assigned_room_id == id and not GameState.raid["guards"].has(s.id):
					s.stress = mini(s.stress + FRIGHT, 100)
					if s.salute > HIDE_AT:      # chi è già malconcio si nasconde
						s.salute = maxi(s.salute - HARM, HIDE_AT)


# --- Com'è finita ---

func _report() -> void:
	var raid: Dictionary = GameState.raid
	var report := { "killed": raid["killed"], "escaped": raid["escaped"], "done": raid["done"], "goal": raid["goal"], "siege": is_siege(),
		"captured": raid.get("captured", 0), "freed": raid.get("freed", 0),
		"stolen": raid["stolen"], "res": raid["res"], "target": raid["target"], "scrap": {},
		"dati": raid["killed"] * KILL_DATA, "leghe": raid["killed"] * KILL_METAL }
	if raid["goal"] == "fuga":       # uno solo che correva verso l'uscita: niente trivella, e niente da festeggiare
		finished.emit(report)
		return
	if raid["escaped"] == 0:
		report["scrap"] = ResearchManager.add_scrap(raid["level"])
	if _sanity != null:
		_sanity.modify_sanita(LOSS_SANITY if raid["done"] and (raid["goal"] in WRECKING or raid["goal"] == "liberazione" or raid["stolen"] > 0) else WIN_SANITY, "incursioni")
	for key: String in ["killed", "escaped"]:
		GameState.stats["raid_" + key] = GameState.stats.get("raid_" + key, 0) + raid[key]
	if not raid["done"]:
		GameState.stats["raids_stopped"] = GameState.stats.get("raids_stopped", 0) + 1
	finished.emit(report)


## Scaccia tutti e chiude: nei test e quando la base si prepara allo scontro finale.
static func call_off() -> void:
	GameState.raid = {}
	for room: RoomData in GameState.base_graph.nodes.values():
		room.invaded = false
