class_name SectionPeople
extends RefCounted
## Dove sta e cosa fa ogni persona di una stanza in un certo momento. Il posto dipende solo dalla
## persona e dall'orologio: niente da salvare, e due disegni dello stesso istante sono uguali.
## Gli addetti lavorano ai posti della stanza (spots in art.json) e ogni tanto cambiano macchina;
## chi dorme o si cura prende un letto; chi aspetta passeggia (walk in art.json).

## Passo di chi cammina, in pixel d'arte al secondo
const WALK_SPEED := 14.0
## Quanto resta fermo chi lavora prima di cambiare posto, e chi passeggia prima di ripartire
const WORK_TIME := 15.0
const IDLE_TIME := 7.0
## Spazio minimo per ogni persona che passeggia
const ELBOW_ROOM := 13.0


## Le persone da disegnare, da dietro in avanti: [{staff, pose, icon, pos (i piedi), face, frame}],
## e quante non trovano posto. seats: il posto che ognuno ha già (persona → numero); gli altri
## prendono il primo libero. In seat il posto preso, −1 se è di chi passeggia.
static func places(room: RoomData, staff: Array, now: float, seats := {}) -> Dictionary:
	var info := PixelArt.room_info(room.type)
	var spots: Array = info.get("spots", [])
	var beds: Array = info.get("beds", [])
	var walk: Array = info.get("walk", [10, room.get_width() * 56 - 11, 48])
	var people := StaffVisuals.sort_for_room(staff, room)
	var workers := people.filter(func(s: StaffData) -> bool: return StaffVisuals.activity(s, room) == "").size()
	var placed: Array[Dictionary] = []
	var strolling: Array = []
	var taken := { "letti": {}, "posti": {} }
	for s: StaffData in people:
		if seats.has(s.id):
			taken["letti" if StaffVisuals.activity(s, room) in StaffVisuals.LYING else "posti"][seats[s.id]] = s.id
	# Il suo posto se ce l'ha, altrimenti il primo libero (−1: tutti occupati)
	var seat_of := func(s: StaffData, kind: String, count: int, liked: Array) -> int:
		var mine: int = seats.get(s.id, -1)
		if mine >= 0 and mine < count and taken[kind].get(mine, s.id) == s.id:
			return mine
		for i: int in liked + range(count):
			if i < count and not taken[kind].has(i):
				taken[kind][i] = s.id
				return i
		return -1
	var seat := -1
	# Chi lavora gira tra le macchine: ognuno ha le sue, contando dal posto più alto occupato
	var stride := workers
	for s: StaffData in people:
		if StaffVisuals.activity(s, room) == "" and seats.has(s.id):
			stride = maxi(stride, seats[s.id] + 1)
	for s: StaffData in people:
		var act := StaffVisuals.activity(s, room)
		if act in StaffVisuals.LYING:
			seat = seat_of.call(s, "letti", beds.size(), [])
		elif act == "" or act == StaffVisuals.CARE_POSES.get(room.type, "-"):
			# In Addestramento ognuno ha il suo programma: i Piloti al simulatore, le guardie al poligono…
			seat = seat_of.call(s, "posti", spots.size(), StaffVisuals.TRAINING_SPOTS[s.role] if room.type == RoomData.RoomType.ADDESTRAMENTO else [])
		else:
			seat = -1
		if seat < 0:
			strolling.append(s)
		elif act in StaffVisuals.LYING:
			var bed: Dictionary = beds[seat]
			placed.append(_person(s, act, act, Vector2(float(bed["x"]), float(bed["y"])), 1, now))
		elif act == "":
			placed.append(_at_work(s, spots, seat, stride, float(walk[2]), now))
		else:
			var spot: Dictionary = spots[seat]
			placed.append(_person(s, spot["pose"], spot["pose"], _spot_pos(spot), int(spot["face"]), now))
		if seat >= 0:
			placed.back()["seat"] = seat
	# Chi non ha un posto fisso si divide il corridoio davanti alle macchine
	var left := float(walk[0])
	var width := float(walk[1]) - left
	var room_for := mini(strolling.size(), int(width / ELBOW_ROOM) + 1)
	for i in room_for:
		var s: StaffData = strolling[i]
		var from := left + width * i / room_for
		placed.append(_strolling(s, StaffVisuals.activity(s, room), from, from + width / room_for,
			float(walk[2]) - float(i % 2), now))
	placed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["pos"].y < b["pos"].y if a["pos"].y != b["pos"].y else a["staff"].id < b["staff"].id)
	return {"people": placed, "hidden": strolling.size() - room_for}


static func _person(s: StaffData, pose: String, act: String, pos: Vector2, face: int, now: float) -> Dictionary:
	var rate := 8.0 if pose == "cammina" else (3.0 if pose in StaffVisuals.LYING else float(PixelArt.sprite().get("fps", 5)))
	return {"staff": s, "pose": pose, "icon": StaffVisuals.ICONS.get(act, ""), "pos": pos.round(),
		"face": 1 if face >= 0 else -1, "frame": int(now * rate + s.id * 1.7), "seat": -1}


static func _spot_pos(spot: Dictionary) -> Vector2:
	return Vector2(float(spot["x"]), float(spot["y"]))


## Al lavoro: con meno addetti che posti, ognuno gira tra i suoi. Chi è su una passerella
## dell'Hangar (più in alto di floor_y) resta lì.
static func _at_work(s: StaffData, spots: Array, index: int, workers: int, floor_y: float, now: float) -> Dictionary:
	var mine: Array = [spots[index]]
	var next := index + maxi(workers, 1)
	var on_floor := float(spots[index]["y"]) > floor_y - 4.0
	while on_floor and next < spots.size():
		if float(spots[next]["y"]) > floor_y - 4.0:
			mine.append(spots[next])
		next += maxi(workers, 1)
	var move := _move(s.id, now, WALK_SPEED, WORK_TIME,
		func(k: int) -> Vector2: return _spot_pos(mine[posmod(k, mine.size())]))
	if move["walking"]:
		return _person(s, "cammina", "", move["pos"], move["face"], now)
	var spot: Dictionary = mine[posmod(move["stop"], mine.size())]
	return _person(s, spot["pose"], "", _spot_pos(spot), int(spot["face"]), now)


## Chi aspetta va avanti e indietro; chi è sotto shock o sciopera resta dov'è; chi è folle corre.
static func _strolling(s: StaffData, act: String, from: float, to: float, y: float, now: float) -> Dictionary:
	var middle := Vector2((from + to) / 2.0, y)
	if act in StaffVisuals.LYING:
		return _person(s, "seduto", act, middle, 1, now)   # nessun letto libero: si arrangia a terra
	if act in ["seduto", "sciopero", "medita"]:
		return _person(s, act, act, middle, 1 if s.id % 2 == 0 else -1, now)
	var mad := act == "folle"
	var margin := minf(6.0, (to - from) / 4.0)
	var move := _move(s.id, now, WALK_SPEED * (2.6 if mad else 1.0), 2.5 if mad else IDLE_TIME,
		func(k: int) -> Vector2: return Vector2(lerpf(from + margin, to - margin, _chance(s.id, k)), y))
	if move["walking"]:
		return _person(s, "folle" if mad else "cammina", act if mad else "", move["pos"], move["face"], now)
	var pose := act
	if act == "" or act == "attesa":
		pose = "guardia" if s.role == StaffData.Role.ADDETTO_SICUREZZA else "attesa"
	elif act == "rilassa":
		pose = "brinda"
	elif act == "mangia":
		pose = StaffVisuals.STANDING_MEAL
	return _person(s, pose, pose if act != "attesa" else "", move["pos"],
		1 if _chance(s.id, move["stop"] + 1) >= _chance(s.id, move["stop"]) else -1, now)


## A che punto è chi si sposta tra le tappe stop_at(0), stop_at(1)…: fermo per un po', poi in cammino.
static func _move(key: int, now: float, speed: float, rest: float, stop_at: Callable) -> Dictionary:
	var period := rest + float(posmod(key, 5))
	var t := now + key * 3.7
	var k := int(t / period)
	var passed := t - k * period
	var a: Vector2 = stop_at.call(k)
	var b: Vector2 = stop_at.call(k + 1)
	var walk := minf(absf(b.x - a.x) / speed, period * 0.8)
	if walk <= 0.01 or passed < period - walk:
		return {"pos": a, "walking": false, "face": 1, "stop": k}
	return {"pos": a.lerp(b, (passed - period + walk) / walk), "walking": true, "face": 1 if b.x >= a.x else -1, "stop": k}


## Un numero tra 0 e 1 sempre uguale per la stessa persona e la stessa tappa.
static func _chance(key: int, k: int) -> float:
	return fposmod(sin(key * 12.9898 + k * 78.233) * 43758.5453, 1.0)
