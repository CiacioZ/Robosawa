# landscape.gd - Il posto in cui si combatte (2026-12-31): i piani dello sfondo, la luce, l'aria che si
# muove (neve, petali, sabbia, lucciole…). Ogni regione ha il suo paesaggio (paesaggi.py, sezione
# combat.boss.luoghi di art.json); la regione della base ha la città al tramonto, oltre il varco c'è il
# mondo dell'Imperatore. Lo usano BossStage e i riquadri con cui si sceglie quale città difendere.
class_name Landscape
extends RefCounted

const SIZE := Vector2(1200, 330)
const GROUND := 280.0              # la riga dove comincia il terreno
const PLANES := ["cielo", "sole", "nuvole_a", "nuvole_b", "monti", "citta_lontana", "citta", "strada"]
const HOME := ""                   # la città al tramonto
const BEYOND := "oltre"            # il mondo dell'Imperatore
## Luce e aria dei due posti che non sono in "luoghi": le voci sono spiegate in paesaggi.py (LUCE)
const OWN := {
	HOME: { "alone": [600, 194, 190, "#ff6b2e", 0.30] },
	BEYOND: { "alone": [600, 194, 190, "#26bfa6", 0.07] },
}

var place := HOME
var stage: PixelStage              # chi disegna: da lì vengono grandezza, tempo e luci sfumate
var _info := {}
var _planes := {}                  # piano → disegno, caricato la prima volta e lasciato andare alla fine


func _init(on: PixelStage) -> void:
	stage = on
	go(HOME)


static func exists(id: String) -> bool:
	return CombatArt.info("boss", "luoghi").has(id)


## Cambia posto: una regione con il suo paesaggio, HOME o BEYOND.
func go(id: String) -> void:
	place = id if id == BEYOND or exists(id) else HOME
	_planes.clear()
	if OWN.has(place):
		_info = OWN[place].duplicate()
		_info["piani"] = CombatArt.info("boss", "sfondo_oltre" if place == BEYOND else "sfondo")
	else:
		_info = CombatArt.info("boss", "luoghi")[place]


func plane(key: String) -> Texture2D:
	if not _planes.has(key):
		var path: String = PixelArt.DIR + String(_info["piani"].get(key, ""))
		_planes[key] = load(path) if ResourceLoader.exists(path) and _info["piani"].has(key) else null
	return _planes[key]


## Dove va l'angolo in alto a sinistra dei piani: al centro, col terreno in basso.
func origin() -> Vector2:
	return Vector2(roundf((stage.view.size.x - SIZE.x) / 2.0), stage.view.size.y - SIZE.y)


## La luce del posto su chi combatte.
func tint() -> Color:
	return Color(String(_info.get("tinta", "#ffffff")))


func shadow() -> Color:
	var s: Array = _info.get("ombra", ["#0d0517", 0.62])
	return Color(Color(String(s[0])), float(s[1]))


## Si combatte nell'acqua bassa: il colore dei cerchi intorno ai piedi (trasparente se si sta sull'asciutto).
func water() -> Color:
	return Color(String(_info["acqua"])) if _info.has("acqua") else Color.TRANSPARENT


func has_air(kind: String) -> bool:
	return kind in _info.get("aria", [])


func names_air() -> Array:
	return _info.get("aria", [])


# --- Disegno ---

func draw_back(node: Node2D) -> void:
	var clock := stage._clock
	var drift := { "nuvole_a": roundf(sin(clock * 0.021) * 40.0), "nuvole_b": roundf(sin(clock * 0.034 + 1.0) * 26.0) }
	for key: String in PLANES:
		var tex := plane(key)
		if tex != null:
			node.draw_texture(tex, origin() + Vector2(drift.get(key, 0.0), 0))
		if key == "nuvole_b":
			_birds(node)
		elif key == "citta" and has_air("nebbia"):
			_mist(node)
	# Rami e foglie più vicini di tutto, attaccati agli angoli in alto
	var corners := plane("angoli")
	if corners != null:
		var half := Vector2(corners.get_width() / 2.0, corners.get_height())
		var sway := roundf(sin(clock * 0.9) * 1.4)
		node.draw_texture_rect_region(corners, Rect2(Vector2(sway - 2.0, -2), half), Rect2(Vector2.ZERO, half))
		node.draw_texture_rect_region(corners, Rect2(Vector2(stage.view.size.x - half.x - sway + 2.0, -2), half), Rect2(Vector2(half.x, 0), half))
	_fall(node, false)


## Le luci che si sommano: il sole o la luna, le finestre, le crepe che pulsano. strength: 0-1.
func draw_lights(node: Node2D, strength := 1.0) -> void:
	var clock := stage._clock
	var glow: Array = _info["alone"]
	stage._radial_at(node, origin() + Vector2(glow[0], glow[1]), float(glow[2]) + 6.0 * sin(clock * 0.8), Color(Color(String(glow[3])), float(glow[4]) * strength))
	var lights := plane("luci")
	if lights != null:
		var pulse: Array = _info.get("luci", [0.22, 0.06, 1.7])
		node.draw_texture(lights, origin(), Color(1, 1, 1, (float(pulse[0]) + float(pulse[1]) * sin(clock * float(pulse[2]))) * strength))
	for kind: String in names_air():
		match kind:
			"luccichii":
				_glints(node, strength)
			"stelle":
				_twinkles(node, strength)
			"stelle_cadenti":
				_shooting_star(node, strength)
			"lucciole":
				_fireflies(node, strength, 0, 20)


## Quello che passa davanti a chi combatte, e il primo piano.
func draw_front(node: Node2D) -> void:
	_fall(node, true)
	var near := plane("primo_piano")
	if near != null:
		node.draw_texture(near, origin())


func draw_front_lights(node: Node2D) -> void:
	if has_air("lucciole"):
		_fireflies(node, 1.0, 20, 7)


## I cerchi nell'acqua intorno ai piedi; wide: quanto è largo chi ci sta dentro.
func draw_ripples(node: Node2D, feet: Vector2, wide: float) -> void:
	for i in 3:
		var k := fposmod(stage._clock * 0.42 + i / 3.0, 1.0)
		var r := wide * (0.7 + 0.75 * k)
		var points := PackedVector2Array()
		for n in 29:
			points.append((feet + Vector2(0, 2) + Vector2.from_angle(n * TAU / 28.0) * Vector2(r, r * 0.17)).round())
		node.draw_polyline(points, Color(water(), 0.75 * (1.0 - k)), 1.0)


## La schiuma davanti ai piedi: chi combatte sta nell'acqua, non ci cammina sopra.
func draw_foam(node: Node2D, feet: Vector2, wide: float) -> void:
	for i in int(wide / 2.6):
		var x := feet.x + (_h(i, 1) * 2.0 - 1.0) * wide * 0.92
		var bob := sin(stage._clock * (2.0 + _h(i, 2) * 2.0) + i)
		node.draw_rect(Rect2(roundf(x), roundf(feet.y - 1.0 + _h(i, 3) * 3.0 + bob * 0.7), roundf(3.0 + _h(i, 4) * 6.0 + bob), 1), Color(water(), 0.85 - 0.35 * _h(i, 5)))


# --- L'aria: tutto dipende solo dal tempo della scena, così in pausa si ferma anche lei ---

## Un numero 0-1 sempre uguale per l'i-esimo granello.
static func _h(i: int, k: int) -> float:
	return fposmod(sin(i * 127.1 + k * 311.7) * 43758.5453, 1.0)


func _fall(node: Node2D, front: bool) -> void:
	for kind: String in names_air():
		match kind:
			"neve":
				if front:
					_flakes(node, 150, 46, Vector2(-18, 44), Vector2(6, 14), 7.0, [Color("#ffffff"), Color("#e8f0ff")], 2)
				else:      # sul cielo chiaro il bianco non si vede: metà dei fiocchi è in ombra
					_flakes(node, 0, 150, Vector2(-9, 22), Vector2(4, 9), 5.0, [Color("#ffffff"), Color("#8fb0e0"), Color("#ffffff"), Color("#b4caec")], 1)
			"petali":
				_leaves(node, front, 34, 9, Vector2(-17, 13), [Color("#ffb8d2"), Color("#ff8cb4"), Color("#fff0f4")])
			"foglie":
				_leaves(node, front, 16, 5, Vector2(-11, 17), [Color("#7ab850"), Color("#b4dc70"), Color("#3a8648")])
			"polvere":
				_flakes(node, 40 if front else 0, 12 if front else 30, Vector2(11, 1.5), Vector2(8, 3), 9.0, [Color(1.0, 0.93, 0.66, 0.75), Color(1.0, 0.82, 0.45, 0.6)], 1)
			"sabbia":
				_sand(node, front)


## Granelli che scendono (o volano) ondeggiando: da quale cominciare, quanti, velocità media e quanto cambia.
func _flakes(node: Node2D, from: int, count: int, speed: Vector2, spread: Vector2, sway: float, colors: Array, big: int) -> void:
	var w := stage.view.size.x + 40.0
	var h := stage.view.size.y + 16.0
	for i in range(from, from + count):
		var v := speed + Vector2(_h(i, 1) - 0.5, _h(i, 2) - 0.5) * 2.0 * spread
		var x := fposmod(_h(i, 3) * w + stage._clock * v.x + sin(stage._clock * (0.7 + _h(i, 4)) + i) * sway, w) - 20.0
		var y := fposmod(_h(i, 5) * h + stage._clock * v.y, h) - 8.0
		node.draw_rect(Rect2(roundf(x), roundf(y), big, big), colors[i % colors.size()])


## Petali e foglie: cadono girando su se stessi.
func _leaves(node: Node2D, front: bool, behind: int, ahead: int, speed: Vector2, colors: Array) -> void:
	const TURNS := [Vector2(3, 1), Vector2(2, 2), Vector2(1, 2), Vector2(2, 2)]
	var w := stage.view.size.x + 60.0
	var h := stage.view.size.y + 20.0
	for i in range(behind if front else 0, behind + ahead if front else behind):
		var v := speed * (0.7 + 0.7 * _h(i, 1)) * (1.7 if front else 1.0)
		var x := fposmod(_h(i, 3) * w + stage._clock * v.x + sin(stage._clock * 1.3 + i * 1.9) * 8.0, w) - 30.0
		var y := fposmod(_h(i, 5) * h + stage._clock * v.y, h) - 10.0
		var turn: Vector2 = TURNS[int(stage._clock * (3.0 + 3.0 * _h(i, 6)) + i) % 4]
		node.draw_rect(Rect2(roundf(x), roundf(y), turn.x + (1.0 if front else 0.0), turn.y + (1.0 if front else 0.0)), colors[i % colors.size()])


## Folate di sabbia rasoterra.
func _sand(node: Node2D, front: bool) -> void:
	var w := stage.view.size.x + 80.0
	var gust := 0.35 + 0.65 * maxf(0.0, sin(stage._clock * 0.55))
	for i in range(30 if front else 0, 40 if front else 30):
		var x := fposmod(_h(i, 1) * w + stage._clock * (90.0 + 130.0 * _h(i, 2)), w) - 40.0
		var y := stage.view.size.y - (4.0 + _h(i, 3) * (40.0 if front else 78.0)) + sin(stage._clock * 2.0 + i) * 2.0
		node.draw_rect(Rect2(roundf(x), roundf(y), roundf(8.0 + 24.0 * _h(i, 4)), 1), Color(0.96, 0.82, 0.62, (0.42 if front else 0.28) * gust))


func _mist(node: Node2D) -> void:
	for i in 5:
		var w := stage.view.size.x + 400.0
		var x := fposmod(_h(i, 1) * w + stage._clock * (3.0 + 4.0 * _h(i, 2)), w) - 200.0
		var r := 120.0 + 70.0 * _h(i, 3)
		var y := stage.view.size.y - 58.0 - 16.0 * i
		node.draw_texture_rect(stage._radial, Rect2(x - r, y - r * 0.13, r * 2.0, r * 0.26), false, Color(0.97, 0.98, 0.87, 0.34))


## Uno stormo che attraversa il cielo (Africa) o i gabbiani che girano in tondo (Oceania).
func _birds(node: Node2D) -> void:
	var clock := stage._clock
	var w := float(stage.view.size.x)
	if has_air("uccelli"):
		var t := fposmod(clock + 4.0, 34.0) / 20.0
		if t < 1.0:
			for i in 7:
				var rank := (i + 1) / 2
				var at := Vector2(lerpf(-70.0, w + 70.0, t) - rank * 11.0, 46.0 - 14.0 * t + (rank * 5.0 if i % 2 else -rank * 5.0) + sin(clock * 1.5 + i))
				_bird(node, at, int(clock * 5.0 + i * 0.7) % 2, 3, Color("#5a2420"))
	if has_air("gabbiani"):
		for i in 5:
			var at := Vector2(w * (0.16 + 0.17 * i) + cos(clock * 0.23 + i * 2.1) * 70.0, 34.0 + 13.0 * _h(i, 1) + sin(clock * 0.41 + i * 1.7) * 12.0)
			var flap := int(clock * 6.0 + i) % 2 if sin(clock * 0.7 + i * 2.0) > 0.0 else 0
			_bird(node, at, flap, 4 + i % 2, Color("#ffffff"), Color("#7fa4c0"))


## Un uccello visto da lontano: due ali che battono. span: quanto è lunga un'ala.
func _bird(node: Node2D, at: Vector2, down: int, span: int, color: Color, tip := Color.TRANSPARENT) -> void:
	var c := at.round()
	node.draw_rect(Rect2(c.x - 1, c.y, 2, 1), color)
	for n in range(1, span + 1):
		var lift := roundf((n - 1) * 0.6) if n <= span - 1 else roundf((n - 2) * 0.6)
		var y := c.y + (lift if down else -lift)
		var ink := tip if n == span and tip.a > 0.0 else color
		node.draw_rect(Rect2(c.x - 1 - n, y, 1, 1), ink)
		node.draw_rect(Rect2(c.x + n, y, 1, 1), ink)


## Il sole sull'acqua.
func _glints(node: Node2D, strength: float) -> void:
	var w := float(stage.view.size.x)
	for i in 44:
		var on := maxf(sin(stage._clock * (0.8 + 1.6 * _h(i, 1)) + i * 2.4), 0.0)
		var deep := _h(i, 2)
		if on > 0.55:
			node.draw_rect(Rect2(roundf(_h(i, 3) * w), stage.view.size.y - 47.0 + roundf(deep * 45.0), roundf(2.0 + deep * 6.0), 1), Color(1.0, 0.97, 0.92, (on - 0.55) * 2.0 * strength))


func _twinkles(node: Node2D, strength: float) -> void:
	var w := float(stage.view.size.x)
	for i in 20:
		var on := pow(maxf(sin(stage._clock * (0.7 + 1.5 * _h(i, 1)) + i * 1.7), 0.0), 3.0) * strength
		if on < 0.1:
			continue
		var at := Vector2(_h(i, 2) * w, 4.0 + _h(i, 3) * maxf(stage.view.size.y - 140.0, 20.0)).round()
		node.draw_rect(Rect2(at, Vector2.ONE), Color(0.9, 0.95, 1.0, on))
		if on > 0.7 and i % 3 == 0:
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				node.draw_rect(Rect2(at + d, Vector2.ONE), Color(0.6, 0.75, 1.0, on * 0.6))


func _shooting_star(node: Node2D, strength: float) -> void:
	const EVERY := 3.7
	var n := int(stage._clock / EVERY)
	var t := fposmod(stage._clock, EVERY) / (0.55 + 0.4 * _h(n, 4))
	if t >= 1.0:
		return
	var way := Vector2(150.0 if _h(n, 3) > 0.35 else -150.0, 46.0)
	var head := Vector2(stage.view.size.x * (0.1 + 0.75 * _h(n, 1)), 4.0 + 34.0 * _h(n, 2)) + way * t
	for j in 24:
		var fade := (1.0 - j / 24.0) * (1.0 - t * t) * strength
		node.draw_rect(Rect2((head - way.normalized() * j * 1.6).round(), Vector2(2, 1) if j < 4 else Vector2.ONE), Color(0.85, 0.92, 1.0, fade))


func _fireflies(node: Node2D, strength: float, from: int, count: int) -> void:
	var w := float(stage.view.size.x)
	var h := float(stage.view.size.y)
	for i in range(from, from + count):
		var on := maxf(sin(stage._clock * (0.9 + 0.9 * _h(i, 1)) + i * 2.3), 0.0) * strength
		var at := Vector2(_h(i, 2) * w + sin(stage._clock * 0.6 + i * 2.0) * 16.0, h - 12.0 - _h(i, 3) * 104.0 + cos(stage._clock * 0.8 + i * 3.0) * 9.0)
		stage._radial_at(node, at, 5.0 + 3.0 * _h(i, 4), Color(0.75, 1.0, 0.4, 0.65 * on))
		node.draw_rect(Rect2(at.round(), Vector2.ONE), Color(0.98, 1.0, 0.8, on))
