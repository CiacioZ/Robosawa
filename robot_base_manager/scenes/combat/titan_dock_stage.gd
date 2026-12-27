# titan_dock_stage.gd - Aggancio del Titano: la vasca di lancio (2026-12-27)
# Il Robot, ancora spento, emerge dall'acqua sotto la base e ondeggia; la navicella rossa della
# Sortita scende, ripiega le ali e si innesta fra le corna. Poi gli occhi si accendono e il
# Titano si alza dalla vasca coi pugni stretti.
class_name TitanDockStage
extends DockingStage

const WATER_FROM_BOTTOM := 36.0
const WALL_WATER := 262.0          # riga dell'acqua nel disegno della parete
const WALL_WIDTH := 1100.0
const FALLS := [-140.0, 140.0]     # le cascate, dal centro della parete
const FALLS_TOP := 152.0
const BUST_WATER := 120.0          # riga del busto a pelo d'acqua
const BUST_PORT := 47.0            # riga dell'attracco, in cima alla testa
const BUST_CHEST := 115.0
const BUST_EYES := 72.0
const RISE := 46.0
const LOCK := 0.35                 # secondi dopo l'aggancio: la navicella è al suo posto

var _back: Node2D
var _falls: Node2D
var _beam: Node2D
var _rays: Node2D
var _robot: Node2D
var _ship: Node2D
var _water: Node2D
var _front: Node2D
var _light: Node2D
var _from := Vector2.ZERO          # dov'era la navicella quando si è agganciata


func _init() -> void:
	super()
	_back = _layer(_draw_back)
	_falls = _layer(_draw_falls)
	_beam = _layer(_draw_beam, true)
	_rays = _layer(_draw_glory, true)
	_robot = _layer(_draw_robot)
	_ship = _layer(_draw_ship)
	_water = _layer(_draw_water)
	_front = _layer(func(): _draw_sparks(_front))
	_light = _layer(_draw_light, true)
	_still = [_back, _falls, _beam]


func water_y() -> float:
	return view.size.y - WATER_FROM_BOTTOM


## Quanto il Robot si è alzato dall'acqua (0-1).
func risen() -> float:
	var k := clampf((ending() - 0.95) / 1.1, 0.0, 1.0) if is_over() else 0.0
	return k * k * (3.0 - 2.0 * k)


func power() -> float:
	return clampf((ending() - LOCK - 0.1) / 1.0, 0.0, 1.0) if is_over() else 0.0


## L'angolo in alto a sinistra del busto.
func bust_at() -> Vector2:
	var g: DockingGame = game
	return Vector2(g.port_x() * view.size.x - 120.0, water_y() - BUST_WATER + sin(_clock * 1.1) * 2.0 - RISE * risen()).round()


func port() -> Vector2:
	return bust_at() + Vector2(120.0, BUST_PORT)


func ship_at() -> Vector2:
	var g: DockingGame = game
	var seat := port() + Vector2(0, 1)
	if is_over():
		var k := clampf(ending() / LOCK, 0.0, 1.0)
		return _from.lerp(seat, k * k)
	return Vector2(g.pilder.x * view.size.x, lerpf(-26.0, water_y() - BUST_WATER + BUST_PORT - 14.0, g.pilder.y))


func aligned() -> bool:
	var g: DockingGame = game
	return absf(g.pilder.x - g.port_x()) <= g.tolerance


func _direct(delta: float) -> void:
	var g: DockingGame = game
	if not is_over():
		_from = ship_at()
		return
	var e := ending()
	if e >= LOCK and _once("innesto"):
		Audio.play("aggancio_perfetto" if g.score >= 0.8 else "aggancio_ok" if g.score >= 0.3 else "aggancio_errore")
		_shake = 5.0
		_flash = 0.55
		_burst(port(), 26, Vector2(0, -50), Color("#ffd86a"))
		_say("PRECISIONE %d%%" % int(round(g.score * 100)), port() + Vector2(0, -74), UiPalette.YELLOW if g.score >= 0.5 else Color("#ff8a5a"), true)
	if e >= 0.95 and e < 2.0:
		_shake = maxf(_shake, 2.2)
		if randf() < delta * 60.0:
			var x := bust_at().x + 120.0 + randf_range(-70.0, 70.0)
			_sparks.append([Vector2(x, water_y() + 2.0), Vector2(randf_range(-30, 30), randf_range(-170, -80)), randf_range(0.4, 0.9), Color("#e8fffa")])
	if e >= 0.95 and _once("acqua"):
		Audio.play("lancio", -8.0, 0.8)
	if e >= 1.3 and _once("occhi"):
		Audio.play("unione")
		_flash = maxf(_flash, 0.35)


func _draw_back() -> void:
	if game != null:
		_backdrop(_back, "vasca", Vector2((view.size.x - WALL_WIDTH) / 2.0, water_y() - WALL_WATER))


func _draw_falls() -> void:
	if game == null:
		return
	for dx: float in FALLS:
		_reel(_falls, "cascata", int(_clock * 14.0) + int(dx), Vector2(view.size.x / 2.0 + dx - 39.0, water_y() - WALL_WATER + FALLS_TOP))


## Il tramonto entra dal portello aperto in alto; la guida d'attracco sale dalla testa.
func _draw_beam() -> void:
	if game == null:
		return
	var c := view.size.x / 2.0
	var y := water_y()
	for k in 3:
		var a := 0.15 - k * 0.04
		_beam.draw_polygon(PackedVector2Array([Vector2(c - 150 + k * 40, -10), Vector2(c + 150 - k * 40, -10), Vector2(c + 210 - k * 50, y), Vector2(c - 210 + k * 50, y)]),
			PackedColorArray([Color(1.0, 0.62, 0.34, a), Color(1.0, 0.62, 0.34, a), Color(1.0, 0.5, 0.3, 0.0), Color(1.0, 0.5, 0.3, 0.0)]))
	for i in 26:      # pulviscolo nella luce
		var px := c + sin(i * 47.3) * 150.0 + sin(_clock * 0.3 + i) * 8.0
		_beam.draw_rect(Rect2(roundf(px), roundf(fposmod(i * 37.0 - _clock * (3.0 + i % 4), y)), 1, 1), Color(1.0, 0.85, 0.6, 0.35))
	if is_over():
		return
	var g: DockingGame = game
	var p := port()
	var half := g.tolerance * view.size.x
	var top := lerpf(-26.0, p.y - 14.0, DockingGame.DOCK_ZONE)
	var color := Color(0.35, 1.0, 0.6) if aligned() else Color(1.0, 0.75, 0.3)
	_beam.draw_polygon(PackedVector2Array([Vector2(p.x - half, top), Vector2(p.x + half, top), Vector2(p.x + 9, p.y), Vector2(p.x - 9, p.y)]),
		PackedColorArray([Color(color, 0.10), Color(color, 0.10), Color(color, 0.42), Color(color, 0.42)]))
	for k in 4:       # frecce di luce che scendono verso l'attracco
		var f := fposmod(_clock * 0.9 + k * 0.25, 1.0)
		var yy := roundf(lerpf(top, p.y - 4.0, f))
		var w := lerpf(half, 9.0, f) * 0.62
		_beam.draw_polyline(PackedVector2Array([Vector2(p.x - w, yy - 5), Vector2(p.x, yy), Vector2(p.x + w, yy - 5)]), Color(color, 0.7 * sin(f * PI)), 1.0)


## Quando si accende, la luce esplode alle sue spalle.
func _draw_glory() -> void:
	var k := power()
	if k > 0.0:
		var at := bust_at() + Vector2(120.0, BUST_EYES + 10.0)
		_radial_at(_rays, at, 150.0 * k, Color(1.0, 0.6, 0.25, 0.55 * k))
		_draw_rays(_rays, at, 300.0, Color(1.0, 0.7, 0.35, 0.42 * k))


func _draw_robot() -> void:
	if game == null:
		return
	var frame := int(power() * 7.0)
	var lit := lerpf(0.72, 1.0, maxf(power(), 0.35 + 0.25 * sin(_clock * 0.7)))
	_piece(_robot, "busto", frame, 0, bust_at(), Color(lit, lit, minf(lit * 1.06, 1.0)))
	if is_over():
		return
	var g: DockingGame = game      # le due luci dell'attracco: verdi quando la navicella è in asse
	var on := aligned() or int(_clock * 5.0) % 2 == 0
	var color := Color("#5dff9e") if aligned() else Color("#ffb13b")
	for s: float in [-1.0, 1.0]:
		var at := (port() + Vector2(s * 13.0, 3.0)).round()
		_robot.draw_rect(Rect2(at - Vector2(2, 2), Vector2(4, 4)), Color("#0b0916"))
		_robot.draw_rect(Rect2(at - Vector2(1, 1), Vector2(2, 2)), color if on else Color("#4a3a2a"))
	if g.in_zone():
		_dashes(_robot, port() + Vector2(0, -6), Vector2(26, 10), color, 10, 2.4)


func _draw_ship() -> void:
	if game == null:
		return
	var g: DockingGame = game
	var fold := 1.0 if is_over() else clampf((g.pilder.y - 0.42) / 0.26, 0.0, 1.0)
	var p := ship_at()
	if not is_over():
		p += Vector2(sin(_clock * 3.1), sin(_clock * 2.3)) * 1.2
	var row := int(_clock * 16.0) % 2
	var ready: bool = not is_over() and g.in_zone() and aligned()
	var col := 6 if ending() >= LOCK else int(roundf(fold * 5.0))      # al suo posto spegne i motori
	_piece(_ship, "pilder", col, row, p - Vector2(36, 32), Color(1.12, 1.3, 1.12) if ready and int(_clock * 10.0) % 2 == 0 else Color.WHITE)


func _draw_water() -> void:
	if game == null:
		return
	var x := (view.size.x - WALL_WIDTH) / 2.0
	_reel(_water, "acqua", int(_clock * 8.0), Vector2(x, water_y()))
	_reel(_water, "schiuma", int(_clock * 9.0), Vector2(bust_at().x + 120.0 - 118.0, water_y() - 12.0))
	for dx: float in FALLS:      # spruzzi ai piedi delle cascate
		for i in 9:
			var f := fposmod(_clock * 1.6 + i * 0.37, 1.0)
			_water.draw_rect(Rect2(Vector2(view.size.x / 2.0 + dx + sin(i * 5.1) * 42.0, water_y() + 3.0 - sin(f * PI) * (5.0 + i % 4 * 3.0)).round(), Vector2(2, 2)), Color("#e8fffa", 0.9 - f * 0.6))


func _draw_light() -> void:
	if game == null:
		return
	var p := ship_at()
	if ending() < LOCK:
		_radial_at(_light, p + Vector2(0, 14), 26.0 + 3.0 * sin(_clock * 27.0), Color(0.35, 0.65, 1.0, 0.55))
	for dx: float in [-364.0, 364.0]:
		_radial_at(_light, Vector2(view.size.x / 2.0 + dx, water_y() - WALL_WATER + 56.0), 60.0, Color(0.25, 0.75, 0.9, 0.25))
	for s: float in [-1.0, 1.0]:     # i lampeggianti girano durante la manovra
		var on := 0.5 + 0.5 * sin(_clock * 5.0 + s)
		_radial_at(_light, Vector2(view.size.x / 2.0 + s * 230.0, water_y() - WALL_WATER + 30.0), 46.0, Color(1.0, 0.25, 0.12, 0.45 * on))
	var k := power()
	if k > 0.0:
		var at := bust_at() + Vector2(120.0, 0)
		_radial_at(_light, at + Vector2(0, BUST_EYES), 34.0 * k + 6.0 * sin(_clock * 9.0) * k, Color(1.0, 0.85, 0.35, 0.65 * k))
		_radial_at(_light, at + Vector2(0, BUST_CHEST), 44.0 * k, Color(1.0, 0.62, 0.22, 0.5 * k))
	_draw_flash(_light)


func draw_hud(arena: DockingArena) -> void:
	if is_over():
		return
	var g: DockingGame = game
	var y := to_screen(Vector2(0, lerpf(-26.0, port().y - 14.0, DockingGame.DOCK_ZONE))).y
	var c := size.x / 2.0
	var half := 186.0 * scale_px()
	var color := Color("#5dff9e") if g.in_zone() else UiPalette.YELLOW
	for i in 24:
		var x := c - half + i * half / 12.0
		if absf(x - to_screen(port()).x) > (g.tolerance * view.size.x + 6.0) * scale_px():
			arena.canvas().draw_rect(Rect2(x, y, half / 24.0, 2), Color(color, 0.75))
	arena.write("ZONA D'AGGANCIO", Vector2(c - half + 74.0, y - 8.0), 13, color)
	if not aligned():
		var p := to_screen(ship_at())
		var way := signf(g.port_x() - g.pilder.x)
		for k in 3:
			var x := p.x + way * (38.0 * scale_px() / 2.0 + 26.0 + k * 13.0)
			var a := 0.35 + 0.65 * maxf(sin(_clock * 9.0 - k * 1.1), 0.0)
			arena.canvas().draw_polyline(PackedVector2Array([Vector2(x - way * 5.0, p.y - 9.0), Vector2(x + way * 4.0, p.y), Vector2(x - way * 5.0, p.y + 9.0)]), Color(UiPalette.YELLOW, a), 4.0, true)
