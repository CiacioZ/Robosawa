class_name RaidArt
extends RefCounted
## Il disegno delle incursioni sulla mappa della base: porte blindate e torrette, la trivella che
## buca la parete, gli intrusi e gli Addetti Sicurezza che accorrono, spari e schegge. Le regole
## stanno in RaidManager; qui si guarda GameState.raid e si ascoltano gli spari (add_shot).
## Tutto è in pixel d'arte dall'angolo della griglia, come in SectionArt.

const SHOT_TIME := 0.14
## La rampa di una scala: quanto dista dal centro il primo gradino, e la parte del tragitto in piano
const RAMP_SIDE := 18.0
const RAMP_EDGE := 0.15
const FALL_TIME := 0.9
const FLASH_TIME := 0.16
const CELL := SectionArt.CELL
## Altezza da terra da cui partono e dove arrivano i colpi
const MUZZLE := { "guardia": 20.0, "alieno": 19.0, "torretta": 27.0 }
const BODY := { "ragno": 9.0, "incursore": 19.0, "ariete": 20.0 }
const TALL := { "ragno": 17.0, "incursore": 34.0, "ariete": 38.0 }
const BEAM := { "guardia": Color("#ffe79a"), "alieno": Color("#ff7a3c"), "torretta": Color("#8fe8ff") }
const DANGER := Color(1.0, 0.36, 0.28)
const ENERGY := Color("#5ce4ff")       # la barriera della Cella, e chi va preso vivo
## Fotogrammi al secondo per azione
const RATE := { "cammina": 8.0, "spara": 5.0, "lavora": 7.0 }

var shots: Array[Dictionary] = []      # { who, from, to, start }
var falls: Array[Dictionary] = []      # { kind, at, start }
var broken: Array[Dictionary] = []     # { at, start }: porte sfondate, torrette esplose
var _hits := {}                        # intruso → ultimo colpo preso
var _guns := {}                        # torretta → { start, face }
var _hp := {}


## Uno sparo appena partito, in caselle (vedi RaidManager.fired).
func add_shot(who: String, from: Vector2, to: Vector2, now: float) -> void:
	var a := from * CELL + Vector2(0, SectionArt.FLOOR_ROW - MUZZLE[who])
	var b := to * CELL + Vector2(randf_range(-4, 4), SectionArt.FLOOR_ROW - (17.0 if who != "torretta" else 14.0) + randf_range(-4, 3))
	var way := signf(b.x - a.x) if absf(b.x - a.x) > 1.0 else 1.0
	a.x += way * (13.0 if who != "torretta" else 15.0)
	shots.append({ "who": who, "from": a, "to": b, "start": now })
	if who == "torretta":
		_guns[Vector2i((from - Vector2(0.5, 0)).round())] = { "start": now, "face": way }


func add_fall(unit: Dictionary, now: float) -> void:
	falls.append({ "kind": unit["kind"], "at": feet(unit), "start": now })


func add_break(cell: Vector2i, now: float) -> void:
	broken.append({ "at": (Vector2(cell) + Vector2(0.5, 0)) * CELL + Vector2(0, 28), "start": now })


## Butta via gli effetti finiti; segna chi ha perso HP dall'ultima volta.
func tick(now: float) -> void:
	shots = shots.filter(func(s): return now - s["start"] < SHOT_TIME)
	falls = falls.filter(func(f): return now - f["start"] < FALL_TIME)
	broken = broken.filter(func(f): return now - f["start"] < FALL_TIME)
	var hp := {}
	for unit: Dictionary in RaidManager.alive():
		if unit["hp"] < _hp.get(unit["id"], unit["hp"]):
			_hits[unit["id"]] = now
		hp[unit["id"]] = unit["hp"]
	_hp = hp


## Dove poggia i piedi chi si muove. Su una scala segue la rampa: sale da sinistra a destra.
static func feet(actor: Dictionary) -> Vector2:
	var at := RaidManager.place_of(actor) * CELL + Vector2(0, SectionArt.FLOOR_ROW)
	if not _on_stairs(actor):
		return at
	var up: float = actor["t"] if actor["next"].y < actor["cell"].y else 1.0 - actor["t"]
	var climb := clampf((up - RAMP_EDGE) / (1.0 - 2.0 * RAMP_EDGE), 0.0, 1.0)
	var low: int = maxi(actor["cell"].y, actor["next"].y)
	at.x += lerpf(-RAMP_SIDE, RAMP_SIDE, climb) * minf(1.0, minf(up, 1.0 - up) / RAMP_EDGE)
	at.y = (low - climb) * CELL.y + SectionArt.FLOOR_ROW
	return at


static func _on_stairs(actor: Dictionary) -> bool:
	var passages: Dictionary = GameState.base_graph.passages
	return actor["cell"].y != actor["next"].y and [actor["cell"], actor["next"]].all(func(c): return passages.get(c, {}).get("kind", "") == BaseGraph.SCALA)


## Da che parte guarda: sulla rampa, dalla parte in cui va.
static func _facing(actor: Dictionary) -> int:
	return actor["face"] if not _on_stairs(actor) or actor["doing"] != "cammina" else 1 if actor["next"].y < actor["cell"].y else -1


## Chi sta nella stessa casella si scosta un po', sempre dalla stessa parte.
static func _aside(id: int, actor: Dictionary) -> float:
	return 0.0 if _on_stairs(actor) else [0.0, -9.0, 8.0, -16.0, 15.0, -4.0, 12.0, -12.0][id % 8]


## Le guardie ferme nella stessa casella si mettono in fila, una accanto all'altra.
static func _in_line(guards: Dictionary, id: int) -> float:
	var here := guards.keys().filter(func(g): return guards[g]["cell"] == guards[id]["cell"] and guards[g]["next"] == guards[g]["cell"])
	here.sort()
	return (here.find(id) - (here.size() - 1) / 2.0) * minf(13.0, 44.0 / here.size())


static func info(key: String) -> Dictionary:
	return PixelArt.spec().get("raids", {}).get(key, {})


## La figura di un intruso fermo, per i riquadri.
static func portrait(kind: String, size: Vector2) -> Control:
	var art := info("units")
	if art.is_empty():
		return Control.new()
	# Il busto: dalla cima della testa in giù, su un fondo chiaro
	var frame := PixelArt.vec(art["size"])
	var side := 30.0
	var top: float = PixelArt.vec(art["anchor"]).y - (TALL[kind] + 1.0 if kind != "ragno" else 23.0)
	var from := Vector2(frame.x + PixelArt.vec(art["anchor"]).x - side / 2.0 + 1.0, art["kinds"].find(kind) * frame.y + top)
	var back := ColorRect.new()
	back.color = Color("#a9b8c4")
	back.custom_minimum_size = size
	var face := UiBits.art(UiBits.region(art["image"], Rect2(from, Vector2(side, minf(side, frame.y - top)))), size)
	face.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.add_child(face)
	return back


# --- Difese ---

## Le porte blindate si chiudono da sole quando c'è un'incursione.
func draw_defenses(ci: CanvasItem, graph: BaseGraph, lit: Dictionary, now: float) -> void:
	var shut := RaidManager.coming() or RaidManager.inside()
	for cell: Vector2i in graph.defenses:
		if not graph.is_open(cell):
			continue
		draw_defense(ci, graph.defenses[cell], cell, lit.has(cell), shut, now)


func draw_defense(ci: CanvasItem, d: Dictionary, cell: Vector2i, live: bool, shut: bool, now: float) -> void:
	var tint := Color.WHITE if live else SectionArt.DARK
	var middle := (Vector2(cell) + Vector2(0.5, 0)) * CELL
	if d["kind"] == Defenses.DOOR:
		var frame := 3 if d["hp"] <= 0 else 0 if not shut else 1 if d["hp"] > d["max_hp"] * 0.6 else 2
		PixelArt.draw_piece(ci, info("door"), middle + Vector2(0, SectionArt.FLOOR_ROW), frame, tint)
		return
	var gun: Dictionary = _guns.get(cell, { "start": -9.0, "face": 1.0 if cell.x % 2 == 0 else -1.0 })
	var frame := 3 if d["hp"] <= 0 else 2 if not live else 1 if now - gun["start"] < 0.1 else 0
	ci.draw_set_transform(middle + Vector2(0, 14), 0.0, Vector2(gun["face"], 1))
	PixelArt.draw_piece(ci, info("turret"), Vector2.ZERO, frame, tint)
	ci.draw_set_transform(Vector2.ZERO)


# --- La trivella ---

## Prima si avvicina nella roccia, poi resta piantata nella parete finché l'incursione non finisce.
## Nell'assedio sono due.
func draw_drill(ci: CanvasItem, now: float) -> void:
	if GameState.raid.get("phase", "rientro") == "rientro" or GameState.raid["goal"] == "fuga":
		return
	for gate: Dictionary in RaidManager.gates():
		_drill(ci, gate, now)
		now += 0.37


func _drill(ci: CanvasItem, gate: Dictionary, now: float) -> void:
	var raid: Dictionary = GameState.raid
	var side := Vector2(gate["side"])
	var gone: float = raid["left"] / maxf(raid["total"], 1.0)
	var shake := Vector2(sin(now * 47.0), cos(now * 39.0)) * (1.0 if raid["phase"] == "scavo" else 0.0)
	# Il punto della parete dove sbuca, e quanto è ancora indietro
	var wall := (Vector2(gate["entry"]) + Vector2(0.5, 0.5) + side * 0.5) * CELL
	if side.y == 0.0:
		wall.y = gate["entry"].y * CELL.y + 31.0
	# Mentre scava la punta resta dietro la parete; poi la sfonda
	var at := wall + side * (31.0 + 34.0 * gone if raid["phase"] == "scavo" else 3.0) + shake
	for i in 9:            # la terra che salta davanti alla punta
		var t := fposmod(now * 2.3 + i * 0.37, 1.0)
		var spray := Vector2(-side.x * (16.0 + 14.0 * t) + (i % 3 - 1) * 9.0 * absf(side.y), -14.0 + (i * 17) % 28 + 16.0 * t * t) \
			if side.y == 0.0 else Vector2(-16.0 + (i * 13) % 32, -18.0 - 12.0 * t + 22.0 * t * t)
		if raid["phase"] == "scavo":
			ci.draw_rect(Rect2((at + spray).round(), Vector2(2 + i % 2, 2 + i % 2)), Color([Color("#8a6a4c"), Color("#5c4636"), Color("#b89468")][i % 3], 1.0 - t))
	var turn := 0.0 if side.y == 0.0 else -PI / 2.0
	ci.draw_set_transform(at.round(), turn, Vector2(-side.x if side.x != 0.0 else 1.0, 1))
	PixelArt.draw_piece(ci, info("drill"), Vector2.ZERO, int(now * 14.0) if raid["phase"] == "scavo" else 0)
	ci.draw_set_transform(Vector2.ZERO)


# --- Chi si muove ---

## Gli Addetti Sicurezza fuori dalla loro stanza, di ronda o contro gli intrusi. Ritorna i riquadri [Rect2, persona].
func draw_guards(ci: CanvasItem, now: float) -> Array:
	var boxes := []
	var guards: Dictionary = GameState.raid.get("guards", {})
	for s: StaffData in GameState.staff:
		var patrol := GameState.patrols.has(s.id)
		if not patrol and not guards.has(s.id):
			continue
		var guard: Dictionary = GameState.patrols[s.id] if patrol else guards[s.id]
		var at := feet(guard) + Vector2(_aside(s.id, guard) * 0.6, 0)
		if not patrol and guard["cell"] == guard["next"]:
			at.x = feet(guard).x + _in_line(guards, s.id)
		var pose := { "cammina": "cammina", "spara": "mira", "afferra": "afferra" }.get(guard["doing"], "guardia") as String
		var frame := int(now * (6.0 if patrol else 10.0 if pose in ["cammina", "afferra"] else 5.0) + s.id)
		if pose == "afferra" and not RaidManager.wanted_alive().is_empty():
			at.x = _grip_side(guard, RaidManager.wanted_alive())
		if guard.has("captive"):
			_draw_captive(ci, guard, at, now)
		if pose == "mira":
			frame = 1 if guard["cool"] > RaidManager.GUARD_EVERY - 0.12 else 0
		StaffVisuals.draw_person(ci, s, pose, frame, at.round(), _facing(guard))
		var box := Rect2(at + Vector2(-8, -32), Vector2(16, 33))
		if not patrol:
			_bar(ci, Vector2(at.x, at.y - 37), s.salute / 100.0, Color("#6fe08a") if s.salute > 50 else Color("#ffb347"))
		boxes.append([box, s])
	return boxes


## I soldati che presidiano il Cantiere durante l'assedio. Ritorna i riquadri [Rect2, Salute].
func draw_soldiers(ci: CanvasItem, now: float) -> Array:
	var art := info("soldiers")
	var tex := PixelArt.texture(art.get("image", ""))
	var guards: Dictionary = GameState.raid.get("guards", {})
	var soldiers: Dictionary = GameState.raid.get("soldiers", {})
	var boxes := []
	if tex == null:
		return boxes
	var size := PixelArt.vec(art["size"])
	var anchor := PixelArt.vec(art["anchor"])
	for id: int in soldiers:
		if not guards.has(id):
			continue
		var guard: Dictionary = guards[id]
		var at := feet(guard)
		if guard["cell"] == guard["next"]:
			at.x += _in_line(guards, id)
		var pose := { "cammina": "cammina", "spara": "mira" }.get(guard["doing"], "guardia" if guard["cell"] == guard["post"] else "attesa") as String
		var frame := int(now * (10.0 if pose == "cammina" else 5.0) + id * 1.3)
		if pose == "mira":
			frame = 1 if guard["cool"] > RaidManager.GUARD_EVERY - 0.12 else 0
		var cell := Vector2(art["poses"].find(pose) * int(art["frames"]) + posmod(frame, int(art["frames"])), soldiers[id]["look"] % int(art["looks"]))
		ci.draw_set_transform(at.round(), 0.0, Vector2(_facing(guard), 1))
		ci.draw_texture_rect_region(tex, Rect2(-anchor, size), Rect2(cell * size, size))
		ci.draw_set_transform(Vector2.ZERO)
		var health: int = soldiers[id]["salute"]
		_bar(ci, Vector2(at.x, at.y - 37), health / 100.0, Color("#6fe08a") if health > 50 else Color("#ffb347"))
		boxes.append([Rect2(at + Vector2(-8, -32), Vector2(16, 33)), health])
	return boxes


## Gli intrusi. Ritorna i riquadri [Rect2, intruso], per cliccarli.
func draw_units(ci: CanvasItem, now: float) -> Array:
	var art := info("units")
	var tex := PixelArt.texture(art.get("image", ""))
	var boxes := []
	if tex == null:
		return boxes
	var size := PixelArt.vec(art["size"])
	var anchor := PixelArt.vec(art["anchor"])
	var wanted: int = GameState.raid.get("capture", -1)
	for unit: Dictionary in RaidManager.alive():
		var at := feet(unit) + Vector2(_aside(unit["id"], unit) if unit["id"] != wanted else 0.0, 0)
		if unit["doing"] == "lotta":
			at.x += roundf(sin(now * 31.0))
		var action: String = { "spara": "spara", "lavora": "lavora", "sfonda": "lavora", "lotta": "lavora" }.get(unit["doing"], "cammina")
		var frame := int(now * RATE[action] + unit["id"] * 1.3) % int(art["frames"])
		if action == "spara":
			frame = 1 if unit["cool"] > RaidManager.ALIEN_EVERY - 0.14 else 0
		elif unit["doing"] in ["fermo", "entra"]:
			frame = 1
		var column: int = art["actions"].find(action) * int(art["frames"]) + frame
		var row: int = art["kinds"].find(unit["kind"])
		var hot: float = 1.0 - (now - _hits.get(unit["id"], -9.0)) / FLASH_TIME
		var tint := Color.WHITE.lerp(Color(2.4, 2.2, 2.0), clampf(hot, 0.0, 1.0))
		ci.draw_set_transform(at.round(), 0.0, Vector2(_facing(unit), 1))
		ci.draw_texture_rect_region(tex, Rect2(-anchor, size), Rect2(Vector2(column, row) * size, size), tint)
		ci.draw_set_transform(Vector2.ZERO)
		var tall: float = TALL[unit["kind"]]
		if unit["loot"] > 0:        # il bottino sulla schiena
			ci.draw_rect(Rect2(at + Vector2(-unit["face"] * 9.0 - 4.0, -tall * 0.72), Vector2(9, 9)), SectionArt.EDGE)
			ci.draw_rect(Rect2(at + Vector2(-unit["face"] * 9.0 - 3.0, -tall * 0.72 + 1.0), Vector2(7, 7)), Color("#f4c430"))
		_bar(ci, Vector2(at.x, at.y - tall - 5.0), unit["hp"] / unit["max_hp"], DANGER)
		if unit["id"] == GameState.raid["focus"] or unit["id"] == wanted:
			_corners(ci, Rect2(at + Vector2(-15, -tall - 2.0), Vector2(30, tall + 4.0)), ENERGY if unit["id"] == wanted else UiPalette.YELLOW, 6.0)
		if unit.get("grip", 0.0) > 0.0:
			_bar(ci, Vector2(at.x, at.y - tall - 10.0), unit["grip"], ENERGY)
		boxes.append([Rect2(at + Vector2(-13, -tall), Vector2(26, tall + 2.0)), unit])
	return boxes


## Dove si mette chi lo tiene: di fianco, dalla sua parte.
static func _grip_side(guard: Dictionary, unit: Dictionary) -> float:
	var side := signf(feet(guard).x - feet(unit).x)
	return feet(unit).x + (side if side != 0.0 else -float(unit["face"])) * 15.0


## L'intruso preso vivo, che cammina davanti alla guardia con le braccia bloccate da due anelli d'energia.
func _draw_captive(ci: CanvasItem, guard: Dictionary, at: Vector2, now: float) -> void:
	var unit: Dictionary = guard["captive"]
	var face := _facing(guard)
	var where := at + Vector2(face * 19.0, 0)
	if _on_stairs(guard):          # sulla rampa chi sta davanti è anche più in alto, o più in basso
		var ramp := at + Vector2(face * 12.0, -face * 12.0 * CELL.y / (RAMP_SIDE * 2.0))
		var low := maxi(guard["cell"].y, guard["next"].y) * CELL.y + SectionArt.FLOOR_ROW
		ramp.y = clampf(ramp.y, low - CELL.y, low)
		where = where.lerp(ramp, clampf(minf(guard["t"], 1.0 - guard["t"]) / 0.3, 0.0, 1.0))
	_draw_unit(ci, unit["kind"], "cammina", int(now * 7.0), where, face)
	_draw_rings(ci, unit["kind"], where, now)


static func _draw_rings(ci: CanvasItem, kind: String, at: Vector2, now: float) -> void:
	var tall: float = TALL[kind]
	var wide := 11.0 if kind != "incursore" else 8.0
	for share: float in ([0.42, 0.6] if kind != "ragno" else [0.5]):
		var y := roundf(at.y - tall * share + sin(now * 6.0) * 0.8)
		ci.draw_rect(Rect2(roundf(at.x - wide), y, wide * 2.0, 2.0), ENERGY)
		ci.draw_rect(Rect2(roundf(at.x - wide + 2.0), y, wide * 2.0 - 4.0, 1.0), Color.WHITE)


## Un intruso, coi piedi in at.
static func _draw_unit(ci: CanvasItem, kind: String, action: String, frame: int, at: Vector2, face: int, tint := Color.WHITE) -> void:
	var art := info("units")
	var tex := PixelArt.texture(art.get("image", ""))
	if tex == null:
		return
	var size := PixelArt.vec(art["size"])
	var from := Vector2(art["actions"].find(action) * int(art["frames"]) + posmod(frame, int(art["frames"])), art["kinds"].find(kind)) * size
	ci.draw_set_transform(at.round(), 0.0, Vector2(face, 1))
	ci.draw_texture_rect_region(tex, Rect2(-PixelArt.vec(art["anchor"]), size), Rect2(from, size), tint)
	ci.draw_set_transform(Vector2.ZERO)


## Chi è nella Cella: ognuno nella sua nicchia, dietro la barriera d'energia. Senza corrente la barriera non c'è.
func draw_prisoners(ci: CanvasItem, now: float) -> void:
	var cell := Prison.room()
	var held := Prison.held()
	if cell == null or held.is_empty():
		return
	var alcoves: Array = PixelArt.room_info(cell.type).get("alcoves", [])
	var lit := SectionArt.is_working(cell)
	for i in mini(held.size(), alcoves.size()):
		var box := Rect2(Vector2(cell.position) * CELL + Vector2(alcoves[i][0], alcoves[i][1]), Vector2(alcoves[i][2], alcoves[i][3]))
		# Ogni tanto si gira, o prova la barriera
		var turn := int(now / 3.1 + i * 1.7)
		var pushing: bool = turn % 4 == 2 and held[i]["kind"] != "ragno"
		_draw_unit(ci, held[i]["kind"], "lavora" if pushing else "cammina", int(now * 5.0) if pushing else 1, Vector2(box.get_center().x, box.end.y - 1.0),
			1 if turn % 2 == 0 else -1, Color.WHITE if lit else SectionArt.DARK)
		if not Prison.is_locked():
			continue
		ci.draw_rect(box, Color(ENERGY, 0.13 + 0.04 * sin(now * 9.0 + i)))
		for k in 5:
			var y := box.position.y + fposmod(now * 11.0 + k * box.size.y / 5.0 + i * 3.0, box.size.y)
			ci.draw_rect(Rect2(box.position.x, floorf(y), box.size.x, 1.0), Color(ENERGY, 0.5))


func _bar(ci: CanvasItem, middle: Vector2, share: float, color: Color) -> void:
	var box := Rect2((middle - Vector2(9, 1.5)).round(), Vector2(18, 3))
	ci.draw_rect(box.grow(1), SectionArt.EDGE)
	ci.draw_rect(Rect2(box.position, Vector2(box.size.x * clampf(share, 0.0, 1.0), 3)), color)


static func _corners(ci: CanvasItem, box: Rect2, color: Color, arm: float, width := 2.0) -> void:
	for corner: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2.ONE]:
		var at := box.position + box.size * corner
		var inward := Vector2.ONE - corner * 2.0
		ci.draw_line(at, at + Vector2(arm * inward.x, 0), color, width)
		ci.draw_line(at, at + Vector2(0, arm * inward.y), color, width)


# --- Effetti ---

## Le schegge di chi cade e delle porte sfondate (sopra le persone).
func draw_falls(ci: CanvasItem, now: float) -> void:
	for f: Dictionary in falls + broken:
		var age: float = now - f["start"]
		var alien: bool = f.has("kind")
		var middle: Vector2 = f["at"] - Vector2(0, TALL[f["kind"]] * 0.5) if alien else f["at"]
		if age < 0.12:
			ci.draw_circle(middle, 12.0 - age * 40.0, Color(1.0, 0.95, 0.8, 0.9))
		var colors: Array = [Color("#a47ce8"), Color("#6440a8"), Color("#ffa020"), Color("#dccca0")] if alien \
			else [Color("#8ea2b8"), Color("#607288"), Color("#ecac1c"), Color("#cddae6")]
		for i in 16:
			var speed := Vector2(-52.0 + (i * 47) % 104, -78.0 - (i * 31) % 52)
			var at := middle + speed * age + Vector2(0, 150.0 * age * age)
			at.y = minf(at.y, f["at"].y - 1.0 if alien else middle.y + 20.0)
			var side := 1.0 + i % 3
			ci.draw_rect(Rect2(at.round(), Vector2(side, side)), Color(colors[i % 4], clampf((FALL_TIME - age) * 3.0, 0.0, 1.0)))


## I raggi, da sommare al disegno (piano delle luci).
func draw_shots(ci: CanvasItem, now: float) -> void:
	for s: Dictionary in shots:
		var fade: float = 1.0 - (now - s["start"]) / SHOT_TIME
		var color: Color = BEAM[s["who"]]
		ci.draw_line(s["from"], s["to"], Color(color, 0.45 * fade), 4.0)
		ci.draw_line(s["from"], s["to"], Color(color.lightened(0.5), fade), 1.5)
		ci.draw_circle(s["to"], 3.0 + 3.0 * (1.0 - fade), Color(color, 0.8 * fade))
	# Le scintille di chi sta sabotando
	for unit: Dictionary in RaidManager.alive():
		if unit["doing"] in ["lavora", "sfonda"]:
			var at := feet(unit) + Vector2(_aside(unit["id"], unit) + unit["face"] * 17.0, -8.0 if unit["kind"] == "ragno" else -14.0)
			for i in 4:
				var t := fposmod(now * 3.1 + i * 0.27 + unit["id"] * 0.4, 1.0)
				ci.draw_rect(Rect2(at + Vector2(sin(i * 2.4 + now * 9.0) * 11.0 * t, -9.0 * t + 14.0 * t * t), Vector2(2, 2)), Color(1.0, 0.8, 0.35, 1.0 - t))


# --- Avvisi (nel piano delle scritte: at e scale portano dai pixel d'arte ai punti) ---

## Dove vanno (se il Radar lo sa): il percorso a puntini e la stanza nel mirino.
func draw_route(ci: CanvasItem, route: Array[Vector2i], origin: Vector2, zoom: float, now: float) -> void:
	var raid: Dictionary = GameState.raid
	if route.size() < 2 or not raid["known"]:
		return
	var points: Array[Vector2] = []
	for cell in route:
		points.append(origin + (Vector2(cell) + Vector2(0.5, 0.62)) * CELL * zoom)
	var step := 11.0
	var run := fposmod(now * 16.0, step)
	for i in range(1, points.size()):
		var length := points[i - 1].distance_to(points[i])
		while run < length:
			var at := points[i - 1].move_toward(points[i], run)
			ci.draw_rect(Rect2(at - Vector2(2.5, 2.5), Vector2(5, 5)), SectionArt.EDGE)
			ci.draw_rect(Rect2(at - Vector2(1.5, 1.5), Vector2(3, 3)), DANGER)
			run += step
		run -= length


func draw_target(ci: CanvasItem, rect: Rect2, now: float) -> void:
	var grow := 1.0 + 2.0 * sin(now * 5.0)
	_corners(ci, rect.grow(grow - 2.0), SectionArt.EDGE, 15.0, 6.0)
	_corners(ci, rect.grow(grow - 2.0), DANGER, 14.0, 3.0)
