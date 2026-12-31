# weapon_test.gd - Le prove di abilità delle armi del Robot (2026-12-27)
# Ogni arma ha la sua, così usarne una diversa vuol dire giocare in modo diverso:
#  ritmo       (Maglio)       tre pugni: premere quando la tacca passa sulla linea
#  mira        (Raggio)       tenere il mirino sul bersaglio che si muove
#  sequenza    (Missili)      ripetere le frecce mostrate, in ordine e in fretta
#  carica      (Lama)         tenere premuto e lasciare nella fascia giusta, senza esagerare
# Quelle dell'Armeria (2026-12-31):
#  cattura     (Arpione)      sparare quando il mirino passa sul mostro, poi tirare il cavo: ← → ← →
#  pressione   (Lanciafiamme) tenere premuto a tratti, e restare nella fascia che si sposta
#  equilibrio  (Trivella)     correggere con ← e → la punta che scappa di lato
#  quadrante   (Gelante)      fermare la lancetta su tre spicchi accesi, uno dopo l'altro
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
const SHOT_SECONDS := 3.4           # Arpione: quanto si aspetta il tiro
const PULL_SECONDS := 2.3           # …e quanto c'è per tirare il cavo
const PULLS := 7                    # strattoni che servono
const FLAME_SECONDS := 3.0
const DRILL_SECONDS := 3.0
const HOLD_WARMUP := 0.45           # fiamma e trivella: il primo mezzo secondo non conta
const WEDGES := 3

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
# cattura
var swing := -1.0                   # dov'è il mirino, da -1 a 1 (0 = sul mostro)
var hooked := -1.0                  # com'è andato il tiro (-1 = da fare)
var hooked_at := 0.0
var pulls := 0
var _last_side := ""
# pressione (level è la fiamma, zone il centro della fascia)
var _speed := 0.0
# equilibrio
var tilt := 0.0                     # quanto pende la punta, da -1 a 1
# quadrante
var angle := 0.0                    # la lancetta
var spin := 1.0
var wedge := 0.0                    # lo spicchio acceso
var tries := []                     # quanto è riuscito ognuno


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
		"cattura":
			t.margin = 0.20 + skill * 0.012
			t._phase = rng.randf_range(-0.4, 0.4)
			t.swing = t._sweep(0.0)
		"pressione":
			t.margin = 0.13 + skill * 0.006      # metà della fascia
			t._phase = rng.randf() * TAU
			t.zone = t._band(0.0)
			t.level = 0.15
		"equilibrio":
			t.margin = 0.26 + skill * 0.012
			t._phase = rng.randf() * TAU
			t.tilt = 0.25 * (1.0 if rng.randf() < 0.5 else -1.0)
		"quadrante":
			t.margin = 0.24 + skill * 0.013      # radianti
			t.angle = -PI / 2.0
			t.wedge = t.angle + rng.randf_range(1.9, 2.8)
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
		"cattura":
			return 1.0 - time / SHOT_SECONDS if hooked < 0.0 else 1.0 - (time - hooked_at) * pace / PULL_SECONDS
		"pressione":
			return 1.0 - time / FLAME_SECONDS
		"equilibrio":
			return 1.0 - time / DRILL_SECONDS
	return 1.0


## Quanto si è stati nella fascia finora (0-1): mira, pressione, equilibrio.
func steady() -> float:
	var whole: float = { "pressione": FLAME_SECONDS - HOLD_WARMUP, "equilibrio": DRILL_SECONDS - HOLD_WARMUP }.get(kind, AIM_SECONDS - AIM_WARMUP)
	return clampf(inside / (whole * 0.85), 0.0, 1.0)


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
				_finish(steady())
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
		"cattura":
			if hooked < 0.0:
				swing = _sweep(time)
				if time > SHOT_SECONDS:
					_finish(0.1)
			elif (time - hooked_at) * pace > PULL_SECONDS:
				_finish_catch()
		"pressione":
			_speed = clampf(_speed + (1.7 if hold else -1.5) * delta, -0.65, 0.65)
			level += _speed * delta
			if level <= 0.0 or level >= 1.0:
				level = clampf(level, 0.0, 1.0)
				_speed = 0.0
			zone = _band(time)
			_stay(absf(level - zone) <= margin, delta, FLAME_SECONDS)
		"equilibrio":
			# Più pende, più scappa; la roccia intanto la spinge a caso di qua e di là
			var steer := clampf(pointer.x / 0.6, -1.0, 1.0) if pointer != Vector2.INF else clampf(move.x, -1.0, 1.0)
			var push := sin(time * 2.3 * pace + _phase) * 0.45 + sin(time * 4.1 * pace + _phase * 2.0) * 0.2
			tilt = clampf(tilt + (tilt * 0.7 + push + steer * 1.35) * delta * pace, -1.0, 1.0)
			_stay(absf(tilt) <= margin, delta, DRILL_SECONDS)
		"quadrante":
			angle += spin * delta * (2.3 + tries.size() * 0.45) * pace
			if (angle - wedge) * spin > margin:
				_next_wedge(0.0)


## Le prove in cui bisogna resistere: conta quanto si è rimasti nella fascia giusta.
func _stay(good: bool, delta: float, seconds: float) -> void:
	if time > HOLD_WARMUP and good:
		inside += delta
	if time >= seconds:
		_finish(steady())


## Il mirino dell'Arpione va avanti e indietro davanti al mostro.
func _sweep(t: float) -> float:
	return -cos(t * 2.7 * pace + _phase)


## La fascia della fiamma sale e scende.
func _band(t: float) -> float:
	return 0.52 + 0.15 * sin(t * 1.5 * pace + _phase) + 0.06 * sin(t * 2.9 * pace + _phase * 1.7)


## Il cavo: un tiro mancato non prende niente, poi contano gli strattoni.
func _finish_catch() -> void:
	_finish(0.5 * hooked + 0.5 * minf(float(pulls) / PULLS, 1.0))


## Spicchio fatto (o passato): la lancetta torna indietro e se ne accende un altro.
func _next_wedge(quality: float) -> void:
	tries.append(quality)
	if tries.size() >= WEDGES:
		_finish(tries.reduce(func(sum, q): return sum + q, 0.0) / WEDGES)
		return
	spin = -spin
	wedge = angle + spin * _rng.randf_range(1.5, 2.9)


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
		"cattura":
			if hooked < 0.0:
				if key != "SPAZIO":
					return 0
				hooked = 1.0 if absf(swing) <= margin * 0.5 else (0.65 if absf(swing) <= margin else 0.0)
				hooked_at = time
				if hooked <= 0.0:
					_finish(0.05)
					return -1
				return 1
			# Si tira a strattoni, una mano per volta: la stessa freccia due volte non conta
			if key in ["↑", "↓"] or (key == _last_side and key != "SPAZIO"):
				return 0
			_last_side = key
			pulls += 1
			if pulls >= PULLS:
				_finish_catch()
			return 1
		"quadrante":
			if key != "SPAZIO":
				return 0
			var off := absf(angle - wedge)
			if off > margin * 2.2:
				return 0          # troppo presto
			var quality := 1.0 if off <= margin * 0.5 else (0.65 if off <= margin else 0.0)
			_next_wedge(quality)
			return 1 if quality > 0.0 else -1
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
