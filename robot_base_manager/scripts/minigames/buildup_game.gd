# buildup_game.gd - Aggancio del Modulare Magnetico: Build-Up (GDD §3.3)
# Il nucleo del Robot si muove sul campo; dalla base si lanciano quattro componenti
# (due braccia, due gambe) scegliendo angolo e forza. Il pezzo vola in parabola e deve
# colpire il Robot: un pezzo mancato manca nello scontro e va ricostruito con le Leghe.
# La Precisione dei Tecnici Hangar allunga la traiettoria mostrata in anteprima.
class_name BuildUpGame
extends RefCounted

const PIECES := ["braccio", "braccio", "gamba", "gamba"]
const LAUNCHER := Vector2(0.08, 0.92)
const GRAVITY := 1.2
const MIN_SPEED := 0.6
const MAX_SPEED := 1.8
const HIT_RADIUS := 0.09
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
var message := ""
var _wait := 0.0
var _phase := 0.0


## technicians: i Tecnici Hangar (la loro Precisione allunga l'anteprima).
func setup(technicians: Array, rng: RandomNumberGenerator) -> void:
	var precision := 5.0
	if not technicians.is_empty():
		precision = 0.0
		for t in technicians:
			precision += t.stats.get("precisione", 5)
		precision /= technicians.size()
	preview_seconds = 0.5 + 0.06 * precision
	_phase = rng.randf() * TAU


func robot_pos() -> Vector2:
	return Vector2(0.62 + 0.25 * sin(time * ROBOT_SPEED + _phase), ROBOT_Y)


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
	if pos.distance_to(robot_pos()) <= HIT_RADIUS:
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
	projectile = { "pos": LAUNCHER, "vel": launch_velocity(angle, power) }
	return true


## Punti della traiettoria in anteprima, lunga quanto permette la Precisione dei Tecnici.
func preview(angle: float, power: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var pos := LAUNCHER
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
