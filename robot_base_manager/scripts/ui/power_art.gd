class_name PowerArt
extends RefCounted
## Disegna l'impianto elettrico sopra la base scurita, in pixel d'arte come SectionArt: canaline e
## dorsali con la corrente che scorre, scatole, stanze accese e spente. Quanti kW passano lo dice
## il riepilogo di PowerManager.update_grid.

const CELL := SectionArt.CELL
## Dove passano le canaline in una casella
const CENTER := Vector2(28, 27)
const HALF := { Wiring.CANALINA: 1.0, Wiring.DORSALE: 3.0 }
const VEIL := Color(0.03, 0.045, 0.08, 0.66)

const DEAD := Color("#64748a")       # non arriva a nessun Generatore
const IDLE := Color("#3b9a78")       # viva ma non ci passa niente
const FLOWING := Color("#56e29a")
const NEARLY := Color("#ffd24d")     # oltre il 70%
const FULL := Color("#ff5f4a")
const BATTERY := Color("#6fc3ff")    # staccata dai Generatori, la tiene accesa un Accumulatore
const NEAR_FULL := 0.7
const SPEED := 26.0                  # pixel al secondo degli impulsi
const GAP := 14.0


static func center(cell: Vector2i) -> Vector2:
	return Vector2(cell) * CELL + CENTER


## Quello che serve per disegnare, calcolato una volta a ogni aggiornamento:
## { live: canaline che portano corrente, da un "generatore" o solo da una "batteria", labels: [{ at, text, color, vertical }] }.
static func prepare(graph: BaseGraph, report: Dictionary) -> Dictionary:
	var net := graph.power_net()
	var reached := net.reach(net.generators())
	var backed := net.reach(net.charged_batteries())
	var live := {}
	for l in net.from.size():
		if net.key[l] == null:
			continue
		if reached.has(net.from[l]) or reached.has(net.to[l]):
			live[net.key[l]] = "generatore"
		elif backed.has(net.from[l]) or backed.has(net.to[l]):
			live[net.key[l]] = "batteria"
	return { "live": live, "labels": _labels(graph, report, live) }


static func color_of(graph: BaseGraph, wire: Vector3i, report: Dictionary, live: Dictionary) -> Color:
	if graph.wires[wire]["hp"] <= 0 or not live.has(wire):
		return DEAD
	if report.get("tight", {}).has(wire):
		return FULL
	if live[wire] == "batteria":
		return BATTERY
	var used: float = absf(report.get("flows", {}).get(wire, 0.0)) / Wiring.KW[graph.wires[wire]["kind"]]
	return IDLE if used <= 0.0 else NEARLY if used >= NEAR_FULL else FLOWING


## I kW scritti una volta per ogni tratto senza diramazioni, nel mezzo.
static func _labels(graph: BaseGraph, report: Dictionary, live: Dictionary) -> Array:
	var flows: Dictionary = report.get("flows", {})
	var seen := {}
	var result := []
	for wire: Vector3i in graph.wires:
		if seen.has(wire) or not live.has(wire) or absf(flows.get(wire, 0.0)) < 0.05:
			continue
		# Si allunga nella stessa direzione finché passano gli stessi kW
		var run: Array[Vector3i] = [wire]
		seen[wire] = true
		var step := Vector3i(1, 0, 0) if wire.z == 0 else Vector3i(0, 1, 0)
		for way: int in [1, -1]:
			var next := wire + step * way
			while live.has(next) and not seen.has(next) and graph.wires[next]["kind"] == graph.wires[wire]["kind"] \
					and is_equal_approx(absf(flows.get(next, 0.0)), absf(flows[wire])):
				seen[next] = true
				if way > 0:
					run.append(next)
				else:
					run.push_front(next)
				next += step * way
		var first := center(Wiring.ends(run[0])[0])
		var last := center(Wiring.ends(run[-1])[1])
		result.append({ "at": (first + last) / 2.0, "vertical": wire.z == 1,
			"text": "%s/%d" % [kw(absf(flows[wire])), int(Wiring.KW[graph.wires[wire]["kind"]])],
			"color": color_of(graph, wire, report, live) })
	return result


## 12 kW, ma 7,5 kW quando non sono interi.
static func kw(value: float) -> String:
	return "%d" % roundi(value) if absf(value - roundf(value)) < 0.05 else ("%.1f" % value).replace(".", ",")


# --- Disegno ---

## Il velo scuro sulla base, e un contorno per ogni stanza: verde se riceve corrente, azzurro se la
## prende solo da un Accumulatore, rosso se le manca, giallo se la produce. picked: le stanze da evidenziare.
static func draw_rooms(ci: CanvasItem, graph: BaseGraph, view: Rect2, picked := {}) -> void:
	ci.draw_rect(view, VEIL)
	for id: int in graph.nodes:
		var room: RoomData = graph.nodes[id]
		var box := Rect2(Vector2(room.position) * CELL, Vector2(room.get_width(), room.get_height()) * CELL).grow(-2)
		var color := NEARLY if Wiring.is_source(room.type) else BATTERY if room.on_battery else FLOWING if room.powered else FULL
		if not room.is_active:
			color = DEAD
		ci.draw_rect(box, Color(color, 0.10 if room.powered else 0.16))
		ci.draw_rect(box.grow(-0.5), Color(color, 0.55), false, 1.0)
		# Le stanze del ramo della scatola scelta
		if picked.has(id):
			ci.draw_rect(box.grow(-1.0), UiPalette.YELLOW, false, 2.0)


static func draw_wires(ci: CanvasItem, graph: BaseGraph, report: Dictionary, live: Dictionary, now: float) -> void:
	# Prima quelle orizzontali: agli incroci senza scatola la verticale scavalca
	for direction in 2:
		var line := graph.wires.keys().filter(func(w): return w.z == direction)
		for wire: Vector3i in line:
			ci.draw_rect(_body(graph, wire).grow(2.0), SectionArt.EDGE)
		for wire: Vector3i in line:
			_draw_wire(ci, graph, wire, report, live, now)
	_draw_bends(ci, graph, report, live)
	for id: int in graph.nodes:
		if Wiring.is_source(graph.nodes[id].type):
			_draw_plugs(ci, graph, graph.nodes[id])


static func _body(graph: BaseGraph, wire: Vector3i) -> Rect2:
	var ends := Wiring.ends(wire)
	return Rect2(center(ends[0]), Vector2.ZERO).expand(center(ends[1])).grow(HALF[graph.wires[wire]["kind"]] + 0.5)


static func _draw_wire(ci: CanvasItem, graph: BaseGraph, wire: Vector3i, report: Dictionary, live: Dictionary, now: float) -> void:
	var w: Dictionary = graph.wires[wire]
	var ends := Wiring.ends(wire)
	var half: float = HALF[w["kind"]]
	var color := color_of(graph, wire, report, live)
	if report.get("tight", {}).has(wire):
		color = color.lightened(0.25 * (0.5 + 0.5 * sin(now * 6.0)))
	var a := center(ends[0])
	var b := center(ends[1])
	var body := _body(graph, wire)
	var middle := ((a + b) / 2.0).round()
	if w["hp"] <= 0:
		if wire.z == 1:
			middle.y += 11.0     # sotto il pavimento della stanza di sopra, dove c'è la barra degli HP
		# Bruciata: due monconi, una croce rossa e qualche scintilla nel mezzo
		ci.draw_rect(body, Color("#7a3a34"))
		ci.draw_rect(Rect2(middle - Vector2(9, 9), Vector2(18, 18)), SectionArt.EDGE)
		for i in range(-5, 6):
			for way: int in [1, -1]:
				ci.draw_rect(Rect2(middle + Vector2(i - 1, i * way - 1), Vector2(3, 3)), FULL)
		if sin(now * 9.0 + wire.x * 1.7 + wire.y) > 0.4:
			ci.draw_rect(Rect2(middle + Vector2(-1, -7), Vector2(2, 2)), Color("#fff6c0"))
			ci.draw_rect(Rect2(middle + Vector2(5, 1), Vector2(2, 2)), Color("#ff9a30"))
		return
	ci.draw_rect(body, color.darkened(0.45))
	ci.draw_rect(Rect2(a, Vector2.ZERO).expand(b).grow(maxf(half - 1.0, 0.5)), color)
	if w["hp"] < w["max_hp"]:
		ci.draw_rect(Rect2(middle - Vector2(3, half + 1), Vector2(2, half * 2 + 2)), SectionArt.EDGE)
		ci.draw_rect(Rect2(middle + Vector2(3, -half - 1), Vector2(1, half * 2 + 2)), SectionArt.EDGE)
	var kw_now: float = report.get("flows", {}).get(wire, 0.0)
	if absf(kw_now) < 0.05 or not live.has(wire):
		return
	# Gli impulsi corrono nel verso della corrente
	var from := a.x if wire.z == 0 else a.y
	var to := b.x if wire.z == 0 else b.y
	var at := from - fposmod(from - now * SPEED * signf(kw_now), GAP)
	var bright := color.lightened(0.72)
	while at < to:
		if at >= from:
			var spot := (Vector2(at, a.y) if wire.z == 0 else Vector2(a.x, at)).round()
			var size := Vector2(4, half * 2.0 - 1.0) if wire.z == 0 else Vector2(half * 2.0 - 1.0, 4)
			ci.draw_rect(Rect2(spot - size / 2.0, size).grow(0.5 if half <= 1.0 else 0.0), bright)
		at += GAP


## Dove due linee si uniscono ad angolo (o una scatola ne unisce di più) il bordo non le taglia.
static func _draw_bends(ci: CanvasItem, graph: BaseGraph, report: Dictionary, live: Dictionary) -> void:
	var seen := {}
	for wire: Vector3i in graph.wires:
		for cell in Wiring.ends(wire):
			if seen.has(cell):
				continue
			seen[cell] = true
			var arms := Wiring.arms(graph, cell)
			var corner := arms.size() == 2 and arms[0].z != arms[1].z
			if not corner or arms.any(func(w): return graph.wires[w]["hp"] <= 0):
				continue
			var half := minf(HALF[graph.wires[arms[0]]["kind"]], HALF[graph.wires[arms[1]]["kind"]])
			var color := color_of(graph, arms[0], report, live)
			ci.draw_rect(Rect2(center(cell), Vector2.ZERO).grow(half + 0.5), color.darkened(0.45))
			ci.draw_rect(Rect2(center(cell), Vector2.ZERO).grow(maxf(half - 1.0, 0.5)), color)


## Dove una canalina entra in un Generatore o in un Accumulatore c'è una presa.
static func _draw_plugs(ci: CanvasItem, graph: BaseGraph, room: RoomData) -> void:
	for cell in room.cells():
		if not Wiring.arms(graph, cell).is_empty():
			var at := center(cell)
			ci.draw_rect(Rect2(at - Vector2(6, 6), Vector2(12, 12)), SectionArt.EDGE)
			ci.draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), Color("#d99218"))
			ci.draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 1)), Color("#ffcd5c"))
			ci.draw_rect(Rect2(at - Vector2(3, 2), Vector2(2, 4)), SectionArt.EDGE)
			ci.draw_rect(Rect2(at - Vector2(-1, 2), Vector2(2, 4)), SectionArt.EDGE)


static func draw_boxes(ci: CanvasItem, graph: BaseGraph, selected: Vector2i, now: float) -> void:
	for cell: Vector2i in graph.boxes:
		var box: Dictionary = graph.boxes[cell]
		var at := center(cell)
		if cell == selected:
			ci.draw_rect(Rect2(at - Vector2(13, 14), Vector2(26, 28)), UiPalette.YELLOW, false, 2.0)
		var glow := 1.0 + (0.5 * maxf(0.0, sin(now * 6.0)) if box["blown"] else 0.0)
		PixelArt.draw_piece(ci, PixelArt.terrain("junction"), at, 2 if box["blown"] else 0 if box["on"] else 1, Color(glow, glow, glow))
		if box["fuse"]:
			ci.draw_rect(Rect2(at + Vector2(11, 1), Vector2(5, 9)), SectionArt.EDGE)
			ci.draw_rect(Rect2(at + Vector2(12, 2), Vector2(3, 7)), Color("#e8f4ff") if not box["blown"] else Color("#5a3020"))
			ci.draw_rect(Rect2(at + Vector2(12, 4), Vector2(3, 3)), Color("#ff8a24"))
		# La priorità, sopra la scatola: freccia verde in su, rossa in giù
		var up: int = box["priority"]
		if up != Wiring.Priority.NORMALE:
			for grown: int in [1, 0]:
				for i in 4:
					var y := (-18.0 + i) if up > 0 else (-15.0 - i)
					ci.draw_rect(Rect2(at + Vector2(-i, y), Vector2(i * 2 + 1, 1)).grow(grown), SectionArt.EDGE if grown == 1 else FLOWING if up > 0 else FULL)
