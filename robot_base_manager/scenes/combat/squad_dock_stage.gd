# squad_dock_stage.gd - Aggancio della Squadra: la formazione sopra le nuvole (2026-12-27)
# Le navicelle dei Piloti, viste da dietro, corrono verso il sole: chi è fuori sintonia esce
# dal suo anello. Quando due vicini sono in sintonia li unisce una scarica. Alla fine
# convergono al centro e nasce il Robot della Squadra.
class_name SquadDockStage
extends DockingStage

const HORIZON := 140.0             # riga dell'orizzonte nel disegno del cielo
const MERGE := 0.95                # secondi per riunirsi al centro
const ROBOT := "robot_squadra"
const COLORS := [Color("#ff6e42"), Color("#6eb0f4"), Color("#ffdc66"), Color("#80e49c"), Color("#c890fa")]

## I volti dei Piloti, accanto ai nomi
var _faces: Array = []
var _back: Node2D
var _clouds: Node2D
var _glow: Node2D
var _rings: Node2D
var _ships: Node2D
var _rays: Node2D
var _robot: Node2D
var _front: Node2D
var _light: Node2D
var _reel_at := 0.0
var _speed := []                   # velocità al passo prima, per accorgersi delle spinte
var _kick := []                    # quando ogni navicella ha ricevuto l'ultima spinta


func _init() -> void:
	super()
	_back = _layer(_draw_back)
	_clouds = _layer(_draw_clouds)
	_glow = _layer(_draw_glow, true)
	_rings = _layer(_draw_rings)
	_ships = _layer(_draw_ships)
	_rays = _layer(_draw_glory, true)
	_robot = _layer(_draw_robot)
	_front = _layer(func(): _draw_sparks(_front))
	_light = _layer(_draw_light, true)
	_still = [_back, _clouds, _glow]


func _gravity() -> float:
	return 60.0


func horizon() -> float:
	return roundf(view.size.y * 0.42)


func middle() -> Vector2:
	return Vector2(view.size.x / 2.0, roundf(view.size.y * 0.47))


## Quanto è alta la fascia di sintonia e quanto si allontana una navicella, in pixel d'arte.
func reach() -> float:
	return view.size.y * 0.33


func ring_radius() -> Vector2:
	var n: int = maxi(game.values.size(), 1)
	return Vector2(minf(view.size.x / n * 0.40, 62.0), SyncGame.BAND * reach() + 9.0)


func ring_at(i: int) -> Vector2:
	return Vector2((i + 0.5) / game.values.size() * view.size.x, middle().y)


func ship_at(i: int) -> Vector2:
	var p := ring_at(i) + Vector2(sin(_clock * 1.3 + i * 2.0) * 3.0, float(game.values[i]) * reach() + sin(_clock * 2.6 + i * 1.7) * 1.5)
	if is_over():
		var k := clampf(ending() / MERGE, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		var spin := (1.0 - k) * 34.0
		p = p.lerp(middle(), k) + Vector2(cos(ending() * 7.0 + i * TAU / game.values.size()), sin(ending() * 7.0 + i * TAU / game.values.size())) * spin * minf(ending() * 3.0, 1.0)
	return p


func merged() -> bool:
	return is_over() and ending() >= MERGE


func _direct(delta: float) -> void:
	var g: SyncGame = game
	_reel_at += delta * (14.0 + (30.0 if is_over() and not merged() else 0.0))
	while _speed.size() < g.values.size():
		_speed.append(0.0)
		_kick.append(-10.0)
	for i in g.values.size():
		if absf(g.velocities[i] - _speed[i]) > 0.7 and not is_over():
			_kick[i] = _clock
			Audio.play("schivata", 0.0, 1.0 + 0.06 * i)
			_burst(ship_at(i) + Vector2(0, 10), 7, Vector2(0, 60), Color("#b4f0ff"))
		_speed[i] = g.velocities[i]
	if merged() and _once("unione"):
		Audio.play("unione")
		_flash = 1.0
		_shake = 9.0
		for c: Color in COLORS:
			_burst(middle(), 14, Vector2.ZERO, c)
		_say("SINTONIA %d%%" % int(round(g.score() * 100)), middle() + Vector2(0, -92), UiPalette.YELLOW if g.score() >= 0.5 else Color("#ff8a5a"), true)


func _draw_back() -> void:
	if game != null:
		_backdrop(_back, "giorno", Vector2((view.size.x - BACK_WIDTH) / 2.0, horizon() - HORIZON))


func _draw_clouds() -> void:
	if game != null:
		_reel(_clouds, "nuvole", int(_reel_at), Vector2((view.size.x - BACK_WIDTH) / 2.0, horizon()))


## Il sole davanti e le linee di velocità che si aprono dall'orizzonte.
func _draw_glow() -> void:
	if game == null:
		return
	var sun := Vector2(view.size.x / 2.0, horizon() - 34.0)
	_radial_at(_glow, sun, 96.0 + 5.0 * sin(_clock * 0.9), Color(1.0, 0.80, 0.45, 0.20))
	var from := Vector2(view.size.x / 2.0, horizon())
	var fast := 2.4 if is_over() and not merged() else 1.0
	for i in 22:
		var f := fposmod(_clock * 0.7 * fast + i * 0.137, 1.0)
		var a := i * 2.399
		var dir := Vector2(cos(a), absf(sin(a)) * 0.8 + 0.04 if i % 3 else -absf(sin(a)) * 0.7)
		var near := f * f * view.size.x * 0.75
		_glow.draw_line((from + dir * near).round(), (from + dir * near * (1.05 + 0.05 * fast)).round(), Color(1, 1, 1, 0.35 * f), 1.0)


## Ogni navicella ha il suo anello: dentro è in sintonia.
func _draw_rings() -> void:
	if game == null or merged():
		return
	var g: SyncGame = game
	var fade := 1.0 - clampf(ending() * 3.0, 0.0, 1.0)
	var r := ring_radius()
	for i in g.values.size():
		var good := g.in_band(i)
		var c := Color("#2fd88a") if good else (Color("#ff5a3c") if int(_clock * 6.0) % 2 == 0 else Color("#ff9a4a"))
		var at := ring_at(i)
		for k in 3:       # l'anello corre verso l'orizzonte
			var f := fposmod(_clock * 0.8 + k / 3.0, 1.0)
			var p := at.lerp(Vector2(view.size.x / 2.0, horizon()), f * 0.30)
			_draw_ring(p, r * (1.0 - f * 0.55), Color(c, (1.0 - f) * 0.35 * fade), 1.0)
		_draw_ring(at, r + Vector2.ONE, Color("#0b1a30", 0.55 * fade), 3.0)
		_draw_ring(at, r, Color(c, fade), 1.0)
		for s: float in [-1.0, 1.0]:
			_rings.draw_rect(Rect2((at + Vector2(s * (r.x + 2.0) - 2.0, -1)).round(), Vector2(5, 3)), Color(c, fade))
		if not good and not is_over():      # dove deve tornare
			var ship := ship_at(i)
			var way := signf(at.y - ship.y)
			for k in 3:
				var y := ship.y + way * (20.0 + k * 6.0 + fposmod(_clock * 12.0, 6.0))
				_rings.draw_polyline(PackedVector2Array([Vector2(ship.x - 5, y - way * 3.0), Vector2(ship.x, y), Vector2(ship.x + 5, y - way * 3.0)]), Color("#fff2c0", 0.9 - k * 0.25), 1.0)


func _draw_ring(at: Vector2, r: Vector2, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for k in 41:
		points.append(at + Vector2(cos(k * TAU / 40.0), sin(k * TAU / 40.0)) * r)
	_rings.draw_polyline(points, color, width)


func _draw_ships() -> void:
	if game == null or merged():
		return
	var g: SyncGame = game
	for i in g.values.size():
		var p := ship_at(i)
		for s: float in [-1.0, 1.0]:       # le scie dalle punte delle ali, verso chi guarda
			for k in 9:
				var f := k / 9.0
				_ships.draw_rect(Rect2((p + Vector2(s * (33.0 + f * 26.0), 6.0 + f * f * 46.0)).round(), Vector2.ONE * (1.0 + roundf(f * 2.0))), Color(1, 1, 1, 0.55 * (1.0 - f)))
		var tilt := clampi(2 - int(roundf(g.velocities[i] * 2.6)), 0, 4) if not is_over() else 3
		_piece(_ships, "squadra", tilt * 2 + int(_clock * 18.0 + i) % 2, _livery(i), p - Vector2(48, 38))


func _draw_glory() -> void:
	if merged():
		_radial_at(_rays, middle(), 110.0, Color(1.0, 0.8, 0.4, 0.45))
		_draw_rays(_rays, middle(), 320.0, Color(1.0, 0.85, 0.5, 0.42))


func _draw_robot() -> void:
	if not merged():
		return
	var t := ending() - MERGE
	var feet := middle() + Vector2(0, 72.0 + sin(_clock * 1.8) * 3.0)
	var tint := Color(5, 5, 5).lerp(Color.WHITE, clampf(t * 4.0, 0.0, 1.0))
	if t < 0.7:
		_fighter(_robot, ROBOT, "finale", t, feet, tint)
	else:
		_fighter(_robot, ROBOT, "vittoria", t - 0.7, feet, tint)


func _draw_light() -> void:
	if game == null:
		return
	var g: SyncGame = game
	if not merged():
		for i in g.values.size():
			var p := ship_at(i) + Vector2(0, 5)
			var boost := clampf(1.0 - (_clock - float(_kick[i] if i < _kick.size() else -10.0)) * 2.5, 0.0, 1.0)
			_radial_at(_light, p, 17.0 + 2.0 * sin(_clock * 30.0 + i) + 26.0 * boost, Color(0.4, 0.75, 1.0, 0.6))
			if i > 0 and (is_over() or (g.in_band(i) and g.in_band(i - 1))):
				var a := ship_at(i - 1) + Vector2(36, 0)
				var b := ship_at(i) + Vector2(-36, 0)
				if is_over():
					a = ship_at(i - 1)
					b = ship_at(i)
				for k in 2:
					_arc(_light, a, b, Color(0.45, 0.95, 1.0, 0.95 if k == 0 else 0.5), 1.0)
				_radial_at(_light, (a + b) / 2.0, 30.0, Color(0.3, 0.8, 1.0, 0.22))
		if is_over():
			_radial_at(_light, middle(), 20.0 + 130.0 * pow(ending() / MERGE, 3.0), Color(1.0, 0.9, 0.7, 0.9))
	else:
		_radial_at(_light, middle() + Vector2(0, 74), 34.0 + 4.0 * sin(_clock * 21.0), Color(0.4, 0.75, 1.0, 0.6))
	_draw_flash(_light)


func draw_hud(arena: DockingArena) -> void:
	if is_over():
		return
	var g: SyncGame = game
	for i in g.values.size():
		var at := to_screen(ring_at(i) + Vector2(0, reach() + 22.0))
		at.y = minf(at.y, size.y - 14.0)
		var good := g.in_band(i)
		var wide := CombatLook.DISPLAY.get_string_size(g.names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		arena.key_cap(str(i + 1), at + Vector2(-wide / 2.0 - 8.0, -6.0), good)
		if _faces.size() != g.names.size():
			_faces = g.names.map(func(n: String) -> Texture2D: return UiBits.face_of(n))
		if _faces[i] != null:
			var box := Rect2(at + Vector2(-wide / 2.0 - 68.0, -28.0), Vector2(42, 42))
			arena.canvas().draw_rect(box.grow(3.0), Color("#0b0916"))
			arena.canvas().draw_rect(box.grow(2.0), UiPalette.GOOD if good else UiPalette.DANGER)
			arena.canvas().draw_texture_rect(_faces[i], box, false)
		arena.write(g.names[i], at + Vector2(16.0, 0.0), 17, Color("#d8ffe8") if good else Color("#ffc0a8"))
	# tempo rimasto
	var left := clampf(1.0 - g.time / SyncGame.DURATION, 0.0, 1.0)
	var w := minf(size.x * 0.5, 620.0)
	var bar := Rect2(size.x / 2.0 - w / 2.0, 16.0, w, 8.0)
	arena.canvas().draw_rect(bar.grow(3.0), Color("#0b0916", 0.8))
	arena.canvas().draw_rect(Rect2(bar.position, Vector2(w * left, 8.0)), UiPalette.YELLOW)
	arena.canvas().draw_rect(Rect2(bar.position, Vector2(w * left, 3.0)), UiPalette.YELLOW.lightened(0.5))


## Quale navicella è: chi è rimasto a terra lascia un buco, e i colori non si spostano.
func _livery(i: int) -> int:
	var slot: int = GameState.robot.assigned_pilots.find(pilots[i].id) if i < pilots.size() and GameState.robot != null else i
	return maxi(slot, 0) % 5
