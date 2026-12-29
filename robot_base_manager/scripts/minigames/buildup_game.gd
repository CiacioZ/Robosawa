# buildup_game.gd - Aggancio del Modulare Magnetico: Build-Up (GDD §3.3)
# Il nucleo del Robot si muove sul campo; dalla base si lanciano quattro componenti
# (due braccia, due gambe) scegliendo angolo e forza. Il pezzo vola in parabola e deve
# colpire il Robot: un pezzo mancato manca nello scontro e va ricostruito con le Leghe.
# La Precisione dei Tecnici Hangar allunga la traiettoria mostrata in anteprima.
# I lanci partono dalla catapulta dell'hangar (setup) — facili se l'attacco è vicino alla base,
# difficili se è lontano — o dalla navicella di supporto (setup_ship): facili ovunque, e il primo
# pezzo mancato si riprende e si rilancia.
class_name BuildUpGame
extends RefCounted

const PIECES := ["braccio", "braccio", "gamba", "gamba"]
const CATAPULT_AT := Vector2(0.08, 0.92)
const SHIP_AT := Vector2(0.17, 0.62)      # la navicella vola accanto al Robot
const GRAVITY := 1.2
const MIN_SPEED := 0.6
const MAX_SPEED := 1.8
const HIT_RADIUS := 0.09
const FAR_RADIUS := 0.07       # catapulta lontana dalla base: campo magnetico più debole
const FAR_PREVIEW := 0.55      # e traiettoria mostrata per un tratto più corto
const SHIP_PREVIEW := 1.35
const ROBOT_Y := 0.35
const ROBOT_SPEED := 0.5       # radianti al secondo
const LAUNCH_SECONDS := 12.0   # tempo per lanciare ogni pezzo, poi è perso

var time := 0.0
var finished := false
var piece := 0                 # indice del pezzo da lanciare
var hits := { "braccio": 0, "gamba": 0 }
var missed := 0
var hit_log: Array[bool] = []  # esito di ogni pezzo lanciato, in ordine
var projectile := {}           # { pos, vel } del pezzo in volo
var preview_seconds := 0.5
var launcher := CATAPULT_AT
var hit_radius := HIT_RADIUS
var far := false               # catapulta, attacco lontano
var from_ship := false
var retries := 0               # pezzi mancati che si possono ancora riprendere
var rescued := 0               # e quanti se ne sono ripresi
var message := ""
var _wait := 0.0
var _phase := 0.0


## technicians: i Tecnici Hangar (la loro Precisione allunga l'anteprima). far_away: l'attacco è
## lontano dalla base (SupportShip.is_far).
func setup(technicians: Array, rng: RandomNumberGenerator, far_away := false) -> void:
	var precision := 5.0
	if not technicians.is_empty():
		precision = 0.0
		for t in technicians:
			precision += t.stats.get("precisione", 5)
		precision /= technicians.size()
	preview_seconds = 0.5 + 0.06 * precision
	far = far_away
	if far:
		preview_seconds *= FAR_PREVIEW
		hit_radius = FAR_RADIUS
	_phase = rng.randf() * TAU


## Dalla navicella di supporto: conta la Tecnica di chi la guida.
func setup_ship(pilot: StaffData, rng: RandomNumberGenerator) -> void:
	from_ship = true
	launcher = SHIP_AT
	retries = 1
	preview_seconds = (0.5 + 0.06 * (pilot.stats.get("tecnica", 5) if pilot != null else 5)) * SHIP_PREVIEW
	_phase = rng.randf() * TAU


## Lontano dalla base il Robot sta in fondo al campo; con la navicella è a portata di mano.
func robot_pos() -> Vector2:
	var middle := 0.75 if far else 0.62
	var reach := 0.18 if far else (0.2 if from_ship else 0.25)
	return Vector2(middle + reach * sin(time * ROBOT_SPEED + _phase), ROBOT_Y)


func current_piece() -> String:
	return PIECES[piece] if piece < PIECES.size() else ""


func step(delta: float) -> void:
	if finished:
		return
	time += delta
	if projectile.is_empty():
		_wait += delta
		if _wait >= LAUNCH_SECONDS:
			_resolve(false, "Tempo scaduto: %s" % _with_gender("%s pers", current_piece()).to_lower())
		return
	projectile["vel"] += Vector2(0, GRAVITY) * delta
	projectile["pos"] += projectile["vel"] * delta
	var pos: Vector2 = projectile["pos"]
	if pos.distance_to(robot_pos()) <= hit_radius:
		_resolve(true, "%s!" % _with_gender("%s agganciat", current_piece()))
	elif pos.y > 1.05 or pos.x > 1.05 or pos.x < -0.05:
		_resolve(false, "%s: andrà ricostruit%s" % [_with_gender("%s mancat", current_piece()), "a" if current_piece() == "gamba" else "o"])


## Velocità iniziale per un angolo (radianti, 0 = destra, positivo = verso l'alto) e una forza 0-1.
static func launch_velocity(angle: float, power: float) -> Vector2:
	var speed := MIN_SPEED + clampf(power, 0.0, 1.0) * (MAX_SPEED - MIN_SPEED)
	return Vector2(cos(angle), -sin(angle)) * speed


## Lancia il pezzo corrente. Ritorna false se un pezzo è già in volo o non ne restano.
func launch(angle: float, power: float) -> bool:
	if finished or not projectile.is_empty():
		return false
	projectile = { "pos": launcher, "vel": launch_velocity(angle, power) }
	return true


## Punti della traiettoria in anteprima, lunga quanto permette la Precisione dei Tecnici.
func preview(angle: float, power: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var pos := launcher
	var vel := launch_velocity(angle, power)
	var dt := 0.03
	var t := 0.0
	while t < preview_seconds:
		points.append(pos)
		vel += Vector2(0, GRAVITY) * dt
		pos += vel * dt
		t += dt
	return points


## «Braccio agganciato», «Gamba agganciata».
static func _with_gender(text: String, kind: String) -> String:
	return (text % kind.capitalize()) + ("a" if kind == "gamba" else "o")


func _resolve(hit: bool, text: String) -> void:
	if not hit and retries > 0:
		retries -= 1
		rescued += 1
		message = "%s, ma la navicella %s riprende: riprova!" % [_with_gender("%s mancat", current_piece()), "la" if current_piece() == "gamba" else "lo"]
		projectile = {}
		_wait = 0.0
		return
	hit_log.append(hit)
	if hit:
		hits[current_piece()] += 1
	else:
		missed += 1
	message = text
	projectile = {}
	_wait = 0.0
	piece += 1
	if piece >= PIECES.size():
		finished = true


func result() -> Dictionary:
	var legs: float = hits["gamba"] / 2.0
	return { "attacco": hits["braccio"] / 2.0, "difesa": legs, "velocita": legs, "lost_pieces": missed }
