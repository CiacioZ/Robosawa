# patrol_manager.gd - La Guardiola e le ronde nei corridoi (2026-12-28)
# La Guardiola è la stanza degli Addetti Sicurezza. Quando è accesa e funziona, metà di loro (per
# eccesso) gira nei corridoi a turno, gli altri restano pronti; il livello dice quanti ce ne stanno
# (StaffRules.max_workers) e quanto sono equipaggiati. Chi sta di guardia in un'altra stanza
# accorre lo stesso alle incursioni, ma non fa ronde e non ha l'equipaggiamento.
# Durante un'incursione le guardie le muove RaidManager, a partire da dove si trovano.
# Le ronde stanno in GameState.patrols, che non si salva: al caricamento ripartono dalla Guardiola.
#   { persona: { cell, next, t, doing, face, way: caselle da fare, wait, left, state } }
class_name PatrolManager
extends Node

const STEP := 0.1
const SPEED := 0.5               # caselle al secondo: una ronda passeggia
const TURN := 40.0               # secondi di ronda prima del cambio, più o meno
const REST := 12.0               # secondi in Guardiola prima di ripartire
const STOP := [1.5, 3.5]         # quanto si ferma a ogni tappa
## Per ogni livello della Guardiola: danni in più e danni presi in meno contro gli intrusi
const DAMAGE_PER_LEVEL := 0.2
const ARMOR_PER_LEVEL := 0.1

## Quando è vero la base è altrove (uno scontro): le ronde si fermano
var hold := Callable()
var _map: RaidMap
var _rested := {}                # persona → secondi passati in Guardiola dall'ultima ronda
var _look := 0.0
var _late := 0.0


func _process(delta: float) -> void:
	if hold.is_valid() and hold.call():
		return
	_late = minf(_late + delta, 1.0)
	while _late >= STEP:
		_late -= STEP
		step(STEP)


# --- La Guardiola ---

## Accesa e agibile: le guardie che ci stanno fanno la ronda e hanno l'equipaggiamento.
static func works(room: RoomData) -> bool:
	return room != null and room.type == RoomData.RoomType.GUARDIOLA and room.is_active and room.powered \
		and not (room.flooded or room.breached or room.infested)


static func guardhouses() -> Array:
	return [] if GameState.base_graph == null else GameState.base_graph.nodes.values().filter(func(r): return works(r))


## Livello dell'equipaggiamento di una guardia: quello della sua Guardiola, 0 se non ne ha una che funziona.
static func gear(s: StaffData) -> int:
	var room: RoomData = GameState.base_graph.nodes.get(s.post_room_id)
	return room.level if works(room) else 0


## Quante di n guardie girano insieme.
static func out_at_once(n: int) -> int:
	return ceili(n / 2.0)


static func describe(room: RoomData) -> String:
	var inside := StaffRules.workers(room)
	var out: int = inside.filter(func(s): return GameState.patrols.has(s.id)).size()
	var text := "Le guardie fanno la ronda nei corridoi, e contro gli intrusi fanno il %d%% di danni in più e ne prendono il %d%% in meno" % [
		100 * DAMAGE_PER_LEVEL * room.level, 100 * ARMOR_PER_LEVEL * room.level]
	if not works(room):
		return text + ". Adesso non funziona: niente ronde e niente equipaggiamento"
	if inside.is_empty():
		return text
	return text + "\nDi ronda: %d · pronte: %d" % [out, inside.size() - out]


# --- Le ronde ---

func step(dt: float) -> void:
	if GameState.base_graph == null or RaidManager.is_active():
		return
	_look -= dt
	if _look <= 0.0:
		_look = 1.0
		_refresh_map()
		_change_shift()
	for id: int in GameState.patrols.keys():
		_walk(id, GameState.patrols[id], dt)


func _refresh_map() -> void:
	var stamp := RaidMap.stamp_of(GameState.base_graph)
	if _map == null or _map._graph != GameState.base_graph or _map.stamp != stamp:
		_map = RaidMap.new(GameState.base_graph)
		for actor: Dictionary in GameState.patrols.values():
			actor["way"] = [] as Array[Vector2i]      # la base è cambiata: si sceglie un'altra tappa


## Chi esce e chi rientra. Una volta al secondo.
func _change_shift() -> void:
	var on_duty := {}
	for room: RoomData in guardhouses():
		var ready: Array = StaffRules.workers(room).filter(func(s): return RaidManager.is_fit(s))
		var out := 0
		for s: StaffData in ready:
			on_duty[s.id] = true
			if GameState.patrols.has(s.id):
				out += 1 if GameState.patrols[s.id]["state"] == "ronda" else 0
				_rested[s.id] = 0.0
			else:
				_rested[s.id] = _rested.get(s.id, REST) + 1.0
		var fresh: Array = ready.filter(func(s): return not GameState.patrols.has(s.id) and _rested[s.id] >= REST)
		fresh.sort_custom(func(a, b): return _rested[a.id] > _rested[b.id])
		while out < out_at_once(ready.size()) and not fresh.is_empty():
			if not _send(fresh.pop_front(), room):
				break
			out += 1
	for id: int in GameState.patrols.keys():
		if RaidManager.staff_by_id(id) == null:
			GameState.patrols.erase(id)
		elif not on_duty.has(id):
			_go_home(GameState.patrols[id])


## Manda una guardia di ronda. Ritorna false se non c'è un corridoio dove andare.
func _send(s: StaffData, room: RoomData) -> bool:
	# Se sta ancora arrivando comincia da dov'è
	var cell := WalkManager.cell_of_walker(s.id)
	if not _map.links.has(cell):
		cell = Vector2i(room.position.x + s.id % room.get_width(), room.position.y)
	var actor := { "cell": cell, "next": cell, "t": 0.0, "doing": "fermo", "face": 1, "way": [] as Array[Vector2i],
		"wait": 0.0, "left": TURN * randf_range(0.7, 1.2), "state": "ronda" }
	if _pick_stop(actor).is_empty():
		return false
	GameState.patrols[s.id] = actor
	return true


static func _go_home(actor: Dictionary) -> void:
	if actor["state"] == "ronda":
		actor["state"] = "rientra"
		actor["way"] = [] as Array[Vector2i]
		actor["wait"] = 0.0


## Una tappa a caso nella rete, meglio se lontana. Ritorna la strada, vuota se non ce ne sono.
func _pick_stop(actor: Dictionary) -> Array[Vector2i]:
	var graph: BaseGraph = GameState.base_graph
	var costs := _map.field([actor["cell"]])
	var stops: Array = graph.passages.keys().filter(func(c): return costs.get(c, 0.0) >= 1.0)
	var far := stops.filter(func(c): return costs[c] >= 4.0)
	if not far.is_empty():
		stops = far
	if stops.is_empty():
		return []
	return _map.path(actor["cell"], _map.field([stops[randi() % stops.size()]]))


func _walk(id: int, actor: Dictionary, dt: float) -> void:
	actor["left"] -= dt
	if actor["left"] <= 0.0:
		_go_home(actor)
	if actor["cell"] == actor["next"]:
		if actor["wait"] > 0.0:
			actor["wait"] -= dt
			actor["doing"] = "fermo"
			return
		if actor["way"].is_empty():
			if actor["state"] == "ronda":
				actor["way"] = _pick_stop(actor)
				if actor["way"].is_empty():
					_go_home(actor)
			if actor["state"] == "rientra":
				var s := RaidManager.staff_by_id(id)
				if s == null or _map.room_at(actor["cell"]) == s.assigned_room_id:
					GameState.patrols.erase(id)
					return
				actor["way"] = _map.path(actor["cell"], _map.field(RaidMap.floor_cells(s.assigned_room_id)))
				if actor["way"].is_empty():
					GameState.patrols.erase(id)      # tagliato fuori, o rimasto senza stanza
					return
		actor["next"] = actor["way"].pop_front()
	if not RaidMap.advance(actor, SPEED, dt, _map):
		actor["way"] = [] as Array[Vector2i]
	elif actor["cell"] == actor["next"] and actor["way"].is_empty() and actor["state"] == "ronda":
		actor["wait"] = randf_range(STOP[0], STOP[1])
		actor["face"] = -actor["face"]
