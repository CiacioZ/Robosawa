# weapon_test.gd - Le prove di abilità delle armi del Robot (2026-12-27)
# Ogni arma ha la sua, così usarne una diversa vuol dire giocare in modo diverso:
#  ritmo     (Maglio)  tre pugni: premere quando la tacca passa sulla linea
#  mira      (Raggio)  tenere il mirino sul bersaglio che si muove
#  sequenza  (Missili) ripetere le frecce mostrate, in ordine e in fretta
#  carica    (Lama)    tenere premuto e lasciare nella fascia giusta, senza esagerare
# Il risultato è un punteggio 0-1 (score). Tecnica del Pilota allarga i margini, Stress e
# avanzare dello scontro li stringono.
class_name WeaponTest
extends RefCounted

const ARROWS := ["↑", "→", "↓", "←"]
const BEATS := [0.95, 1.65, 2.2]    # quando passano le tacche del ritmo
const AIM_SECONDS := 2.8
const AIM_WARMUP := 0.5             # il primo mezzo secondo di mira non conta
const SEQUENCE_SECONDS := 3.6
const CHARGE_WAIT := 3.0            # quanto si aspetta che si cominci a caricare

var kind := "ritmo"
var time := 0.0
var done := false
var score := 0.0
var margin := 0.13                  # tolleranza: secondi, raggio o fascia secondo la prova
var pace := 1.0                     # velocità della prova
var _rng: RandomNumberGenerator

# ritmo
var beats := []                     # { at, quality (-1 da premere) }
# mira
var target := Vector2.ZERO          # nel cerchio unitario
var sight := Vector2(-0.6, 0.4)
var inside := 0.0
var _phase := 0.0
# sequenza
var keys := []                      # frecce da premere
var pressed := []                   # true / false per ognuna
# carica
var level := 0.0
var holding := false
var zone := 0.8                     # inizio della fascia giusta


static func create(test: String, skill: float, stress: float, pressure: float, rng: RandomNumberGenerator) -> WeaponTest:
	var t := WeaponTest.new()
	t.kind = test
	t._rng = rng
	t.pace = 1.0 + stress / 260.0 + pressure
	match test:
		"ritmo":
			t.margin = 0.105 + skill * 0.007
			for at in BEATS:
				t.beats.append({ "at": at / t.pace + rng.randf_range(-0.06, 0.06), "quality": -1.0 })
		"mira":
			t.margin = 0.24 + skill * 0.012
			t._phase = rng.randf() * TAU
			t.target = t._drift(0.0)
		"sequenza":
			t.margin = SEQUENCE_SECONDS * (0.85 + skill * 0.025) / t.pace
			for i in 4 + int(pressure * 6.0):
				t.keys.append(ARROWS[rng.randi() % 4])
		"carica":
			t.margin = 0.10 + skill * 0.007
			t.zone = rng.randf_range(0.62, 0.86 - t.margin * 0.3)
	return t


## Tempo che resta (0-1), per la barra.
func left() -> float:
	match kind:
		"mira":
			return 1.0 - time / AIM_SECONDS
		"sequenza":
			return 1.0 - time / margin
		"carica":
			return 1.0 - time / CHARGE_WAIT if not holding else 1.0
	return 1.0


## move: direzione dalla tastiera; pointer: dove punta il mouse nel cerchio (o INF);
## hold: il tasto principale è premuto.
func step(delta: float, move := Vector2.ZERO, pointer := Vector2.INF, hold := false) -> void:
	if done:
		return
	time += delta
	match kind:
		"ritmo":
			for b in beats:
				if b["quality"] < 0.0 and time > b["at"] + margin * 1.3:
					b["quality"] = 0.0
			if beats.all(func(b): return b["quality"] >= 0.0) and time > beats[-1]["at"] + 0.15:
				_finish(beats.reduce(func(sum, b): return sum + b["quality"], 0.0) / beats.size())
		"mira":
			target = _drift(time)
			if pointer != Vector2.INF:
				sight = sight.move_toward(pointer.limit_length(1.15), delta * 3.4)
			else:
				sight = (sight + move.limit_length(1.0) * delta * 1.75).limit_length(1.15)
			if time > AIM_WARMUP and sight.distance_to(target) <= margin:
				inside += delta
			if time >= AIM_SECONDS:
				_finish(clampf(inside / ((AIM_SECONDS - AIM_WARMUP) * 0.85), 0.0, 1.0))
		"sequenza":
			if time >= margin:
				_finish_sequence()
		"carica":
			if hold and not holding and time > 0.12:
				holding = true
			elif not hold and holding:
				release()
				return
			if holding:
				level += delta * pace * (0.42 + level * 0.75)
				if level >= 1.12:
					_finish(0.1)       # troppo: il colpo sfugge di mano
			elif time > CHARGE_WAIT:
				_finish(0.2)


## Il bersaglio della mira vaga su una curva che non si ripete.
func _drift(t: float) -> Vector2:
	var s := t * pace
	return Vector2(sin(s * 1.9 + _phase) * 0.55 + sin(s * 3.1 + _phase * 2.0) * 0.28,
		cos(s * 1.5 + _phase * 1.4) * 0.42 + sin(s * 2.7) * 0.24)


## Un tasto premuto: "SPAZIO" o una freccia. Ritorna 1 se è giusto, -1 se è sbagliato, 0 se
## in questa prova non vuol dire niente.
func press(key: String) -> int:
	if done:
		return 0
	match kind:
		"ritmo":
			if key != "SPAZIO":
				return 0
			for b in beats:
				if b["quality"] >= 0.0:
					continue
				var off := absf(time - b["at"])
				if off > margin * 2.6:
					return 0          # troppo presto: non conta né in bene né in male
				b["quality"] = 1.0 if off <= margin * 0.45 else (0.65 if off <= margin else 0.0)
				return 1 if b["quality"] > 0.0 else -1
		"sequenza":
			if key not in ARROWS:
				return 0
			var right: bool = keys[pressed.size()] == key
			pressed.append(right)
			if pressed.size() == keys.size():
				_finish_sequence()
			return 1 if right else -1
	return 0


## La Lama parte: quanto si era carichi rispetto alla fascia giusta.
func release() -> void:
	if done or kind != "carica" or not holding:
		return
	holding = false
	var off := 0.0
	if level < zone:
		off = zone - level
	elif level > zone + margin:
		off = level - zone - margin
	_finish(1.0 if off <= 0.0 else clampf(0.75 - off * 1.6, 0.1, 0.75))


func _finish_sequence() -> void:
	var right := pressed.filter(func(ok): return ok).size()
	var speed := clampf(1.0 - time / margin, 0.0, 1.0)
	_finish(float(right) / keys.size() * (0.85 + 0.3 * speed))


func _finish(value: float) -> void:
	score = clampf(value, 0.0, 1.0)
	done = true


## Gioca la prova come una persona di una certa bravura (0-1): per il simulatore.
func play(skill: float, rng: RandomNumberGenerator) -> void:
	_finish(clampf(rng.randfn(skill, 0.18), 0.0, 1.0))
