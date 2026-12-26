# docking_game.gd - Aggancio del Titano: Docking del Pilder (GDD §3.1)
# Il Pilder scende da solo verso l'aggancio sulla testa del Robot, che ondeggia in
# battaglia. Il giocatore lo sposta a destra e sinistra e aggancia quando è in zona:
# la precisione (distanza dal centro dell'aggancio) dà il bonus ad Attacco e Difesa.
# La Tecnica del Pilota allarga la tolleranza; Stress e Zona Rossa fanno ondeggiare di più.
class_name DockingGame
extends RefCounted

const DESCENT_SECONDS := 10.0
const DOCK_ZONE := 0.7         # da qui in giù si può agganciare
const STEER_SPEED := 0.45      # frazioni del campo al secondo
const SWAY := 0.12             # ampiezza dell'ondeggiamento dell'aggancio
const SWAY_SPEED := 0.9        # radianti al secondo
const COLD_SWAY := 1.4
const LATE_PENALTY := 0.5      # aggancio d'emergenza a fine corsa: punteggio dimezzato

var time := 0.0
var pilder := Vector2(0.5, 0.0)
var steering := 0              # -1 sinistra, 0 fermo, 1 destra
var finished := false
var score := 0.0
var tolerance := 0.075
var sway := SWAY
var message := ""
var _phase := 0.0


## pilot: Tecnica e Stress del Pilota; cold: Zona Rossa (lancio in ritardo o a secco).
func setup(pilot: StaffData, cold: bool, rng: RandomNumberGenerator) -> void:
	var tecnica: int = pilot.stats.get("tecnica", 5) if pilot != null else 5
	var stress: int = pilot.stress if pilot != null else 0
	tolerance = 0.05 + 0.005 * tecnica
	sway = SWAY * (1.0 + stress / 100.0) * (COLD_SWAY if cold else 1.0)
	_phase = rng.randf() * TAU
	pilder.x = 0.5 + rng.randf_range(-0.2, 0.2)


func port_x() -> float:
	return 0.5 + sway * sin(time * SWAY_SPEED + _phase)


func in_zone() -> bool:
	return pilder.y >= DOCK_ZONE


func step(delta: float) -> void:
	if finished:
		return
	time += delta
	pilder.x = clampf(pilder.x + steering * STEER_SPEED * delta, 0.05, 0.95)
	pilder.y = minf(time / DESCENT_SECONDS, 1.0)
	# A fine corsa l'aggancio avviene comunque, di forza
	if pilder.y >= 1.0:
		_dock(LATE_PENALTY)
		message = "Aggancio d'emergenza: troppo tardi!"


func steer(direction: int) -> void:
	steering = clampi(direction, -1, 1)


## Aggancia ora. Ritorna false se il Pilder non è ancora nella zona di aggancio.
func dock() -> bool:
	if finished:
		return false
	if not in_zone():
		message = "Troppo presto: il Pilder non è ancora in zona"
		return false
	_dock(1.0)
	return true


func _dock(factor: float) -> void:
	var error := absf(pilder.x - port_x())
	score = clampf(1.0 - error / (3.0 * tolerance), 0.0, 1.0) * factor
	finished = true
	message = "Aggancio riuscito: precisione %d%%" % int(round(score * 100))


func result() -> Dictionary:
	return { "attacco": score, "difesa": score, "velocita": 0.5, "lost_pieces": 0 }
