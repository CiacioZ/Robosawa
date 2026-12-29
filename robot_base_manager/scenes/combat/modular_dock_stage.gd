# modular_dock_stage.gd - Aggancio del Modulare: la catapulta magnetica (2026-12-27)
# Di notte, sotto l'aurora, il torso del Robot resta sospeso sul suo campo magnetico; dalla
# catapulta dell'Hangar partono braccia e gambe, che ruotano in volo e scattano al loro posto.
# I pezzi mancanti si vedono come ologrammi. Se li porta la navicella di supporto (SupportShip), al
# posto della catapulta c'è lei, che li lancia dalla calamita sotto la pancia.
class_name ModularDockStage
extends DockingStage

const GROUND := 286.0              # riga del piazzale nei disegni
const GROUND_WIDTH := 1100.0
const SLOTS := ["braccioL", "braccioR", "gambaL", "gambaR"]
## Il centro di ogni pezzo montato, dal centro del torso
const SLOT_AT: Array[Vector2] = [Vector2(-27, 4), Vector2(31, 6), Vector2(-14, 54), Vector2(13, 54)]
const TORSO := Vector2(75, 74)     # il centro del torso nella cella del disegno
const SNAP_SECONDS := 0.24
const COMPLETE := 1.25             # quando il Robot si accende
const ROBOT := "robot_modulare"
const FIELD := Color(0.35, 0.92, 1.0)

var _back: Node2D
var _aurora: Node2D
var _base: Node2D
var _rays: Node2D
var _robot: Node2D
var _holo: Node2D
var _front: Node2D
var _light: Node2D
var _trail := []                   # [punto, quando]
var _last := Vector2.ZERO          # ultima posizione del pezzo in volo
var _seen := 0                     # pezzi già messi in scena
var _snap := {}                    # pezzo → [da dove, quando]
var _booms := []                   # [punto, quando]
var _angle := 0.8                  # alzo della catapulta
var _recoil := 0.0
var _rescued := 0                  # pezzi ripresi dalla navicella, già annunciati
const MAGNET := Vector2(5, 21)     # la calamita, dal centro della navicella di supporto


func _init() -> void:
	super()
	_back = _layer(_draw_back)
	_aurora = _layer(_draw_aurora, true)
	_base = _layer(_draw_base)
	_rays = _layer(_draw_glory, true)
	_robot = _layer(_draw_robot)
	_holo = _layer(_draw_holo, true)
	_front = _layer(_draw_front)
	_light = _layer(_draw_light, true)
	_still = [_back, _aurora, _base]


func _field(p: Vector2) -> Vector2:
	return p * Vector2(view.size)


func ground_y() -> float:
	return roundf(view.size.y * BuildUpGame.CATAPULT_AT.y + 13.0)


func torso_at() -> Vector2:
	var g: BuildUpGame = game
	return _field(g.robot_pos()) + Vector2(0, sin(_clock * 1.6) * 2.5)


func pivot() -> Vector2:
	var g: BuildUpGame = game
	return _field(g.launcher) + (Vector2(0, sin(_clock * 1.9) * 2.0) if g.from_ship else Vector2.ZERO)


## Vero se il pezzo i è montato (e ha finito di scattare al suo posto).
func attached(i: int) -> bool:
	var g: BuildUpGame = game
	return i < g.hit_log.size() and g.hit_log[i] and (not _snap.has(i) or _clock - _snap[i][1] >= SNAP_SECONDS)


func complete() -> bool:
	return is_over() and ending() >= COMPLETE


func _direct(delta: float) -> void:
	var g: BuildUpGame = game
	_recoil = move_toward(_recoil, 0.0, delta * 40.0)
	if g.projectile.is_empty():
		if not is_over() and mouse.x >= 0.0:
			_angle = lerp_angle(_angle, clampf(DockingArena.aim_from(mouse, g.launcher).x, -PI / 4.0 if g.from_ship else 0.0, PI / 2.0), minf(delta * 14.0, 1.0))
	else:
		if _trail.is_empty():
			_recoil = 9.0
			Audio.play("pezzo_in_volo")
			_shake = maxf(_shake, 3.0)
			_burst(pivot() + Vector2.from_angle(-_angle) * 46.0, 14, Vector2.from_angle(-_angle) * 120.0, Color("#b4f6ff"))
		_last = _field(g.projectile["pos"])
		_trail.append([_last, _clock])
	_trail = _trail.filter(func(t): return _clock - t[1] < 0.45)
	while _rescued < g.rescued:
		_rescued += 1
		var there := Vector2(clampf(_last.x, 20.0, view.size.x - 20.0), minf(_last.y, ground_y() - 10.0))
		Audio.play("aggancio_errore", -4.0, 1.3)
		_burst(there, 14, Vector2(-60, -60), Color("#7ff0e0"))
		_say("RIPRESO: RIPROVA!", pivot() + Vector2(40, -62), Color("#7ff0e0"))
	while _seen < g.hit_log.size():
		_resolve(_seen, g.hit_log[_seen])
		_seen += 1
	for i in _snap:
		if _clock - _snap[i][1] >= SNAP_SECONDS and _once("pezzo%d" % i):
			var at := torso_at() + SLOT_AT[i]
			Audio.play("aggancio_ok")
			_shake = maxf(_shake, 5.0)
			_flash = maxf(_flash, 0.35)
			_burst(at, 20, Vector2.ZERO, Color("#d4fcff"))
			_say("%s AGGANCIAT%s" % [BuildUpGame.PIECES[i].to_upper(), "A" if BuildUpGame.PIECES[i] == "gamba" else "O"], torso_at() + Vector2(0, -62), Color("#8ff5ff"))
	_booms = _booms.filter(func(b): return _clock - b[1] < 0.6)
	if complete() and _once("completo"):
		Audio.play("unione")
		_flash = 1.0
		_shake = 8.0
		_burst(torso_at(), 40, Vector2.ZERO, Color("#8ff5ff"))
		var hits := g.hit_log.count(true)
		_say("%d PEZZI SU %d" % [hits, BuildUpGame.PIECES.size()], torso_at() + Vector2(0, -78), UiPalette.YELLOW if hits >= 2 else Color("#ff8a5a"), true)


## Un pezzo ha colpito il campo magnetico o è andato perso.
func _resolve(i: int, hit: bool) -> void:
	if hit:
		_snap[i] = [_last, _clock]
		return
	var at := Vector2(clampf(_last.x, 20.0, view.size.x - 20.0), minf(_last.y, ground_y()))
	if _trail.is_empty():       # mai partito: tempo scaduto
		at = pivot() + Vector2(20, -20)
	_booms.append([at, _clock])
	Audio.play("aggancio_errore")
	_shake = maxf(_shake, 4.0)
	_burst(at, 18, Vector2(0, -60), Color("#ffb040"))
	_say("%s PERS%s" % [BuildUpGame.PIECES[i].to_upper(), "A" if BuildUpGame.PIECES[i] == "gamba" else "O"], at + Vector2(0, -34), Color("#ff8a5a"))


# --- Disegno ---

func _corner() -> Vector2:
	return Vector2((view.size.x - GROUND_WIDTH) / 2.0, ground_y() - GROUND)


func _draw_back() -> void:
	if game != null:
		_backdrop(_back, "notte", _corner())


func _draw_aurora() -> void:
	if game == null:
		return
	var at := _corner()
	_backdrop(_aurora, "aurora_a", at + Vector2(sin(_clock * 0.11) * 50.0, sin(_clock * 0.23) * 5.0), Color(1, 1, 1, 0.42 + 0.14 * sin(_clock * 0.7)))
	_backdrop(_aurora, "aurora_b", at + Vector2(sin(_clock * 0.09 + 2.0) * 60.0, sin(_clock * 0.19) * 6.0), Color(1, 1, 1, 0.34 + 0.16 * sin(_clock * 0.53 + 1.5)))


func _draw_base() -> void:
	if game == null:
		return
	_backdrop(_base, "base", _corner())
	if not (game as BuildUpGame).from_ship:
		_backdrop(_base, "hangar", Vector2(minf(pivot().x - 78.0, 0.0), ground_y() - 100.0))


func _draw_glory() -> void:
	if complete():
		_radial_at(_rays, torso_at(), 120.0, Color(FIELD, 0.5))
		_draw_rays(_rays, torso_at(), 300.0, Color(FIELD, 0.34))


## Dove si disegna la cella del Robot.
func _frame_at() -> Vector2:
	return torso_at() - TORSO


func _draw_robot() -> void:
	if game == null:
		return
	if complete():
		var t := ending() - COMPLETE
		var tint := Color(5, 5, 5).lerp(Color.WHITE, clampf(t * 4.0, 0.0, 1.0))
		_fighter(_robot, ROBOT, "finale" if t < 0.7 else "vittoria", t if t < 0.7 else t - 0.7, _frame_at() + Vector2(75, 150), tint)
		return
	_draw_jets()
	var names: Array = part("modulare").get("names", [])
	for col in names.size():
		var i := SLOTS.find(names[col])
		if i < 0 or attached(i):
			_piece(_robot, "modulare", col, 0, _frame_at(), _glint(i))


## Appena montato, il pezzo brilla.
func _glint(i: int) -> Color:
	if i >= 0 and _snap.has(i) and _clock - _snap[i][1] < SNAP_SECONDS + 0.12:
		return Color(4, 4, 4)
	return Color.WHITE


## I getti che tengono sospeso il Robot: dai fianchi finché mancano le gambe, poi dai piedi.
func _draw_jets() -> void:
	for i in [2, 3]:
		var on := attached(i)
		var from := torso_at() + (SLOT_AT[i] + Vector2(0, 26) if on else Vector2(SLOT_AT[i].x, 34))
		var length := 13.0 + 4.0 * sin(_clock * 31.0 + i)
		for k in 6:
			var f := k / 6.0
			_robot.draw_circle((from + Vector2(0, f * length)).round(), 3.6 * (1.0 - f * 0.8), Color("#eaffff").lerp(Color("#30b8f0"), f))


## Gli ologrammi dei pezzi che mancano, il campo magnetico, la traiettoria.
func _draw_holo() -> void:
	if game == null or complete():
		return
	var g: BuildUpGame = game
	var names: Array = part("modulare").get("names", [])
	for col in names.size():
		var i := SLOTS.find(names[col])
		if i < 0 or attached(i):
			continue
		var a := 0.32
		if is_over():
			a = 0.35 + 0.35 * absf(sin(ending() * 14.0))
		elif i == g.piece:
			a = 0.62 + 0.28 * sin(_clock * 6.0)
		_piece(_holo, "modulare", col, 0, _frame_at(), Color(FIELD, a))
	if is_over():
		for k in 3:
			_arc(_holo, torso_at(), torso_at() + SLOT_AT[randi() % 4], Color(FIELD, 0.9))
		return
	# il campo che cattura i pezzi: è largo quanto il bersaglio vero
	var radius := Vector2(view.size) * g.hit_radius
	_dashes(_holo, torso_at(), radius, Color(FIELD, 0.75), 18, 0.9)
	for k in 2:
		var f := fposmod(_clock * 0.7 + k * 0.5, 1.0)
		_dashes(_holo, torso_at(), radius * (1.9 - f * 0.9), Color(FIELD, 0.35 * f), 24, -0.5)


func _draw_front() -> void:
	if game == null:
		return
	var g: BuildUpGame = game
	if g.from_ship:
		_draw_ship(g)
	else:
		_draw_catapult(g)
	for i in _snap:         # il pezzo scatta dal campo al suo posto
		var k: float = (_clock - _snap[i][1]) / SNAP_SECONDS
		if k < 1.0:
			var p: Vector2 = (_snap[i][0] as Vector2).lerp(torso_at() + SLOT_AT[i], k * k)
			_piece(_front, "pezzi", int(lerpf(12.0, 16.0, k)) % 16, 0 if i < 2 else 1, p - Vector2(38, 38), Color(1.4, 1.6, 1.7))
	if not g.projectile.is_empty():
		_piece(_front, "pezzi", int(_clock * 17.0) % 16, 0 if g.current_piece() == "braccio" else 1, _last - Vector2(38, 38))
	elif not is_over() and mouse.x >= 0.0:
		var aim := DockingArena.aim_from(mouse, g.launcher)
		var points := g.preview(aim.x, aim.y)
		for i in range(1, points.size()):
			var a := 1.0 - float(i) / points.size() * 0.6
			var lit := (i - int(_clock * 16.0)) % 4 == 0
			if i % 2 == 0 or lit:
				_front.draw_rect(Rect2((_field(points[i]) - Vector2.ONE).round(), Vector2(3, 3) if lit else Vector2(2, 2)), Color("#ffffff", a) if lit else Color(FIELD, a))
	for b in _booms:
		_draw_strip(_front, CombatArt.info("boss", "effetti").get("esplosione_grande", {}), int((_clock - b[1]) / 0.6 * 12.0), b[0])
	_draw_sparks(_front)


func _draw_catapult(g: BuildUpGame) -> void:
	var degrees := rad_to_deg(_angle)
	var dir := Vector2.from_angle(-_angle)
	if not is_over() and g.projectile.is_empty():      # il pezzo pronto, dentro le guide
		var turn := posmod(int(roundf((degrees - 90.0) / 22.5)), 16)
		_piece(_front, "pezzi", turn, 0 if g.current_piece() == "braccio" else 1, pivot() + dir * 26.0 - Vector2(38, 38))
	_piece(_front, "catapulta", clampi(int(roundf(degrees / 7.5)), 0, 12), 0, pivot() - Vector2(34, 66) - dir * _recoil * 0.5)


## La navicella di supporto, accanto al Robot, col prossimo pezzo attaccato alla calamita. Finiti i
## pezzi se ne va.
func _draw_ship(g: BuildUpGame) -> void:
	var info := CombatArt.info("boss", "supporto")
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	var at := ship_center()
	_front.draw_texture_rect_region(tex, Rect2((at - PixelArt.vec(info["anchor"])).round(), cell), Rect2(cell.x * (int(_clock * 9.0) % 4), 0, cell.x, cell.y))
	if not is_over() and g.projectile.is_empty():
		var turn := posmod(int(roundf((rad_to_deg(_angle) - 90.0) / 22.5)), 16)
		_piece(_front, "pezzi", turn, 0 if g.current_piece() == "braccio" else 1, pivot() + Vector2(0, 12) - Vector2(38, 38))


func ship_center() -> Vector2:
	var away := maxf(ending() - 0.6, 0.0) if is_over() else 0.0
	return pivot() - MAGNET - Vector2(260.0 * away * away, 90.0 * away * away) + Vector2(-_recoil, 0)


func _draw_light() -> void:
	if game == null:
		return
	var g: BuildUpGame = game
	if g.from_ship:
		for y: float in [-3.0, 8.0]:
			_radial_at(_light, ship_center() + Vector2(-52, y), 26.0 + 3.0 * sin(_clock * 27.0 + y), Color(0.4, 0.7, 1.0, 0.5))
	else:
		_radial_at(_light, Vector2(maxf(pivot().x - 8.0, 40.0), ground_y() - 26.0), 74.0, Color(1.0, 0.6, 0.25, 0.30))
	if not complete():
		_radial_at(_light, torso_at() + Vector2(2, -9), 30.0 + 3.0 * sin(_clock * 4.0), Color(FIELD, 0.5))
		for i in [2, 3]:
			_radial_at(_light, torso_at() + (SLOT_AT[i] + Vector2(0, 32) if attached(i) else Vector2(SLOT_AT[i].x, 40)), 20.0, Color(FIELD, 0.5))
	if not g.projectile.is_empty():
		for i in _trail.size():
			var f: float = 1.0 - (_clock - _trail[i][1]) / 0.45
			_radial_at(_light, _trail[i][0], 7.0 + 15.0 * f, Color(FIELD, 0.22 * f))
		_radial_at(_light, _last, 36.0, Color(FIELD, 0.5))
		if _last.distance_to(torso_at()) < 110.0:
			for k in 2:
				_arc(_light, torso_at(), _last, Color(FIELD, 0.9))
	elif not (g.from_ship and is_over()):
		_radial_at(_light, pivot() + Vector2.from_angle(-_angle) * 24.0, 26.0 + 5.0 * sin(_clock * 8.0), Color(FIELD, 0.4))
	for b in _booms:
		_radial_at(_light, b[0], 90.0 * (1.0 - (_clock - b[1]) / 0.6), Color(1.0, 0.5, 0.2, 0.6))
	_draw_flash(_light)


func draw_hud(arena: DockingArena) -> void:
	if is_over():
		return
	var g: BuildUpGame = game
	if not g.projectile.is_empty():
		return
	# il tempo per lanciare questo pezzo
	var left := clampf(1.0 - g._wait / BuildUpGame.LAUNCH_SECONDS, 0.0, 1.0)
	var at := to_screen(pivot() + Vector2(0, 0))
	var color := UiPalette.YELLOW if left > 0.35 else Color("#ff5a4a")
	arena.canvas().draw_arc(at, 15.0 * scale_px() / 2.0 + 14.0, -PI / 2.0, -PI / 2.0 + TAU * left, 40, Color("#0b0916", 0.8), 8.0, true)
	arena.canvas().draw_arc(at, 15.0 * scale_px() / 2.0 + 14.0, -PI / 2.0, -PI / 2.0 + TAU * left, 40, color, 4.0, true)
