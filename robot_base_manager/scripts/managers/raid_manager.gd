# raid_manager.gd - Le incursioni: squadre aliene che scavano fin dentro la base (2026-12-28)
# Ogni due o tre attacchi, nella pausa tra uno e l'altro, una trivella punta la base: si sa da dove
# entrerà e quanto manca, e con un Radar in funzione anche che cosa cercano. Poi la squadra entra e
# cammina nei corridoi e nelle stanze fino al suo obiettivo:
#   - sabotaggio: rovina una stanza importante;
#   - furto: porta via Leghe o Dati, e per tenerseli deve tornare all'uscita.
# Li fermano gli Addetti Sicurezza (accorrono da soli; quelli della Guardiola si appostano prima,
# vedi PatrolManager), le torrette e le porte blindate (Defenses).
# Le stanze che attraversano smettono di lavorare e chi ci sta dentro si fa male.
# Guardie e torrette sparano anche oltre le porte blindate, dalle feritoie; gli intrusi no.
# La simulazione va a passi di STEP secondi; lo stato sta tutto in GameState.raid, che si salva:
#   { phase, left, total, entry, side, target, goal, res, known, level, job, done, stolen,
#     queue: tipi che devono ancora entrare, units, guards: { persona: … }, turrets, focus, time,
#     killed, escaped, away }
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
const ALIEN_RANGE := 2.3
const ALIEN_EVERY := 0.8
## Quanto pesa una porta blindata nella scelta della strada, in caselle
const DOOR_DETOUR := 9.0

# --- Che cosa fanno ---
const JOB_TIME := 28.0           # secondi di lavoro per un intruso solo
const JOB_HELP := 0.35           # quanto fa ognuno degli altri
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
	RoomData.RoomType.RADAR, RoomData.RoomType.ACCUMULATORE, RoomData.RoomType.HANGAR_NAVICELLA]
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

const GOAL_NAMES := { "sabotaggio": "sabotare", "furto": "svaligiare" }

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
	if is_active():
		if inside():
			_harm_bystanders()
		return
	if not WorldManager.is_active() or WorldManager.is_alarm() or GameState.attack_timer != START_AT:
		return
	GameState.raid_in -= 1
	if GameState.raid_in <= 0:
		GameState.raid_in = EVERY[randi() % EVERY.size()]
		start()


## La trivella si fa sentire. goal ed entry a scelta solo nei test. Ritorna false se nella base non
## c'è niente da prendere.
func start(level: int = -1, goal := "", target := -1) -> bool:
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
	var radar := EnemyManager.radar_level()
	var warning := WARNING + WARNING_PER_RADAR * radar
	GameState.raid = { "phase": "scavo", "left": warning, "total": warning, "entry": plan["entry"], "side": plan["side"],
		"target": plan["target"], "goal": plan["goal"], "res": plan["res"], "known": radar > 0, "level": level,
		"job": 0.0, "done": false, "stolen": 0, "queue": squad(level), "units": [], "guards": {}, "turrets": {},
		"focus": -1, "time": 0.0, "killed": 0, "escaped": 0, "spawn": 0.0, "last_id": 0 }
	GameState.stats["raids"] = GameState.stats.get("raids", 0) + 1
	announced.emit()
	return true


## I componenti della squadra per il livello dei nemici.
static func squad(level: int) -> Array:
	var points := SQUAD_BASE + SQUAD_PER_LEVEL * level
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
	var choices := []
	for id: int in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if target != -1 and id != target:
			continue
		if room.type in SABOTAGE_ROOMS and goal in ["", "sabotaggio"]:
			choices.append([id, "sabotaggio", ""])
		if LOOT_ROOMS.has(room.type) and goal in ["", "furto"]:
			choices.append([id, "furto", LOOT_ROOMS[room.type]])
	choices.shuffle()
	for choice: Array in choices:
		var gate := _pick_entry(choice[0])
		if not gate.is_empty():
			return { "target": choice[0], "goal": choice[1], "res": choice[2], "entry": gate["cell"], "side": gate["side"] }
	return {}


## Da dove entrano: un punto della rete che tocca la roccia, tra i più lontani dall'obiettivo.
## Solo se non ce n'è nessuno bucano la parete di una stanza.
func _pick_entry(target: int) -> Dictionary:
	var way := _map.field(RaidMap.floor_cells(target), DOOR_DETOUR)
	for from_rooms: bool in [false, true]:
		var gates := entry_points(_map, from_rooms).filter(func(g): return way.has(g["cell"]) and _map.room_at(g["cell"]) != target)
		if gates.is_empty():
			continue
		var most: float = gates.map(func(g): return way[g["cell"]]).max()
		var far := gates.filter(func(g): return way[g["cell"]] >= most * 0.6)
		return far[randi() % far.size()]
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


## La strada che faranno, per disegnarla (solo se il Radar dice dove vanno).
func route() -> Array[Vector2i]:
	var raid: Dictionary = GameState.raid
	if raid.is_empty():
		return []
	_refresh_map()
	var way: Array[Vector2i] = [raid["entry"]]
	way.append_array(_map.path(raid["entry"], _field("meta"), DOOR_DETOUR))
	return way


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
				_mark_rooms()
				_lit = GameState.base_graph.lit_cells()
				_fields.erase("caccia")
				_call_guards()
				_keep_posted()
			_spawn(dt)
			_move_guards(dt)
			_fire_turrets(dt)
			for unit: Dictionary in raid["units"].duplicate():
				if unit["hp"] > 0.0:
					_act(unit, dt)
			if raid["units"].is_empty() and raid["queue"].is_empty():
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
			GameState.raid.erase("muster")      # una porta in più: forse ci si apposta altrove


## Un campo di distanze, calcolato una volta sola: "meta", "uscita", "caccia" o "casa <stanza>".
func _field(name: String) -> Dictionary:
	if not _fields.has(name):
		var goals: Array = []
		var shut := 0.0
		if name == "meta":
			goals = RaidMap.floor_cells(GameState.raid["target"])
			shut = DOOR_DETOUR
		elif name == "uscita":
			goals = [GameState.raid["entry"]]
			shut = DOOR_DETOUR
		elif name == "posto":
			goals = _muster()
		elif name == "caccia":
			var prey: Array = alive().filter(func(u): return u["id"] == GameState.raid["focus"])
			goals = (prey if not prey.is_empty() else alive()).map(func(u): return u["cell"])
		else:
			goals = RaidMap.floor_cells(int(name.get_slice(" ", 1)))
		_fields[name] = _map.field(goals, shut)
	return _fields[name]


## La trivella buca la parete.
func _break_in() -> void:
	var raid: Dictionary = GameState.raid
	# Nel frattempo la base può essere cambiata: se il punto o l'obiettivo non ci sono più, se ne cercano altri
	if not _map.links.has(raid["entry"]) or not _field("meta").has(raid["entry"]):
		var plan := _plan("", -1)
		if plan.is_empty():
			GameState.raid = {}
			return
		raid.merge(plan, true)
		raid.erase("muster")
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
	raid["spawn"] = SPAWN_EVERY
	var kind: String = raid["queue"].pop_front()
	raid["last_id"] += 1
	var hp: float = KINDS[kind]["hp"] * (1.0 + HP_PER_LEVEL * (raid["level"] - 1))
	raid["units"].append({ "id": raid["last_id"], "kind": kind, "hp": hp, "max_hp": hp, "cell": raid["entry"],
		"next": raid["entry"], "t": 0.0, "state": "va", "doing": "entra", "cool": 0.4, "loot": 0, "face": -signi(raid["side"].x) if raid["side"].x != 0 else 1,
		"stuck": 0.0 })


## Un intruso: prima chi gli spara, poi la strada, poi il lavoro.
func _act(unit: Dictionary, dt: float) -> void:
	var raid: Dictionary = GameState.raid
	var kind: Dictionary = KINDS[unit["kind"]]
	unit["cool"] -= dt
	if raid["time"] > TIME_LIMIT and unit["state"] != "torna":
		unit["state"] = "torna"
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
	_walk(unit, "uscita" if unit["state"] == "torna" else "meta", kind["speed"], dt, true)
	if unit["state"] == "torna" and unit["cell"] == raid["entry"] and unit["next"] == raid["entry"]:
		_escape(unit)
	elif unit["stuck"] > 10.0:
		_escape(unit)            # tagliato fuori: si scava una via di fuga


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
	raid["job"] += dt / JOB_TIME * (1.0 if is_same(first[0], unit) else JOB_HELP)
	if raid["job"] < 1.0:
		return
	raid["job"] = 1.0
	raid["done"] = true
	for u: Dictionary in raid["units"]:
		u["state"] = "torna"
	raid["queue"].clear()
	var room: RoomData = GameState.base_graph.nodes[raid["target"]]
	var name := room_name(room.type)
	if raid["goal"] == "sabotaggio":
		# Non la distruggono mai del tutto: una stanza persa così sarebbe una beffa
		var damage: int = mini(SABOTAGE + SABOTAGE_PER_LEVEL * raid["level"], room.hp - 5)
		if damage > 0:
			_damage.apply_damage_to_room(raid["target"], damage, "sabotaggio alieno")
		job_done.emit("💥 Gli intrusi hanno sabotato %s: −%d HP. Ora scappano." % [name, maxi(damage, 0)])
	else:
		var there: int = GameState.resources[raid["res"]]
		var loot := mini(LOOT + LOOT_PER_LEVEL * raid["level"] + int(there * LOOT_SHARE), int(there * LOOT_MAX))
		GameState.resources[raid["res"]] -= loot
		raid["stolen"] = loot
		var hands: Array = first.duplicate()
		for i in hands.size():
			hands[i]["loot"] = loot / hands.size() + (1 if i < loot % hands.size() else 0)
		GameState.resources_changed.emit()
		job_done.emit("💥 Gli intrusi hanno preso %d%s e scappano: fermali prima che escano!" % [loot, resource_icon(raid["res"])])


## Il nome della stanza con l'articolo, per le frasi.
static func room_name(type: int) -> String:
	var name := StaffRules.room_name(type)
	if name[0] in "AEIOUH":
		return "l'" + name
	return ("la " if name.ends_with("a") or name == "Serra" else "lo " if name.begins_with("St") else "il ") + name


static func resource_icon(res: String) -> String:
	return "⚙️" if res == "leghe" else "💾"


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
	if unit["loot"] > 0:
		GameState.resources[raid["res"]] += unit["loot"]
		raid["stolen"] -= unit["loot"]
	GameState.resources["dati"] += KILL_DATA
	GameState.resources["leghe"] += KILL_METAL
	GameState.resources_changed.emit()
	_fields.erase("caccia")
	unit_killed.emit(unit)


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
			guard["state"] = "apposta"
		guards[s.id] = guard
	for id: int in guards.keys():
		if staff_by_id(id) == null:
			guards.erase(id)
	# Le ronde rimaste (chi non può combattere) tornano nella loro stanza
	GameState.patrols.clear()


## Dove si appostano: sulla strada tra la trivella e la Guardiola, tre caselle prima, oppure subito
## dietro la prima porta blindata che trovano.
func _muster() -> Array:
	var raid: Dictionary = GameState.raid
	if not raid.has("muster"):
		raid["muster"] = []
		for room: RoomData in PatrolManager.guardhouses():
			var way: Array[Vector2i] = _map.path(raid["entry"], _map.field(RaidMap.floor_cells(room.id)))
			if way.is_empty():
				continue
			var spot := way[mini(MUSTER_FAR, way.size()) - 1]
			for i in mini(way.size() - 1, MUSTER_DOOR):
				if GameState.base_graph.is_sealed(way[i]):
					spot = way[i + 1]
					break
			raid["muster"].append(spot)
	return raid["muster"]


## Chi è appostato resta lì finché gli intrusi devono ancora passarci davanti.
func _keep_posted() -> void:
	var raid: Dictionary = GameState.raid
	if raid["units"].is_empty() and not raid["queue"].is_empty():
		return
	var expected := {}
	for unit: Dictionary in raid["units"]:
		expected[unit["cell"]] = true
		for cell in _map.path(unit["cell"], _field("uscita" if unit["state"] == "torna" else "meta"), DOOR_DETOUR):
			expected[cell] = true
	for guard: Dictionary in raid["guards"].values():
		if guard["state"] == "apposta" and not _muster().any(func(c): return expected.has(c)):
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
		var over: bool = raid["phase"] == "rientro" or (inside() and raid["units"].is_empty() and raid["queue"].is_empty())
		if guard["state"] == "apposta" and not over and _unit_in_sight(guard).is_empty():
			if not _walk(guard, "posto", GUARD_SPEED, dt, false):
				guard["doing"] = "fermo"
				_face(guard, raid["entry"].x + 0.5)
			continue
		if guard["state"] == "torna" or over:
			var home := "casa %d" % home_of(s)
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
			_walk(guard, "caccia", GUARD_SPEED, dt, false)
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
	if s.salute < GUARD_RETREAT:
		guard["state"] = "torna"
		guard_down.emit(s)


static func staff_by_id(id: int) -> StaffData:
	for s: StaffData in GameState.staff:
		if s.id == id:
			return s
	return null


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
	var report := { "killed": raid["killed"], "escaped": raid["escaped"], "done": raid["done"], "goal": raid["goal"],
		"stolen": raid["stolen"], "res": raid["res"], "target": raid["target"], "scrap": {},
		"dati": raid["killed"] * KILL_DATA, "leghe": raid["killed"] * KILL_METAL }
	if raid["escaped"] == 0:
		report["scrap"] = ResearchManager.add_scrap(raid["level"])
	if _sanity != null:
		_sanity.modify_sanita(LOSS_SANITY if raid["done"] and (raid["goal"] == "sabotaggio" or raid["stolen"] > 0) else WIN_SANITY, "incursioni")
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
