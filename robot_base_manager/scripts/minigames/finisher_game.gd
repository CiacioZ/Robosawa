# finisher_game.gd - Finisher: il Colpo Finale dalla console (GDD §5.2, Fase Finisher)
# Prima lo sblocco delle sicure (1, 2 e 3 nell'ordine mostrato prima che scada il tempo:
# altrimenti il colpo è annullato), poi la pressione sincrona: uno o più anelli si
# stringono e vanno "premuti" nell'istante in cui si chiudono. Lo Spazio preme sempre
# l'anello più vicino a chiudersi.
# Titano: l'anello del Pilota. Squadra: uno per pilota (anche con i tasti 1-5), la fusione.
# Modulare: l'anello del Pilota e poi quello dei Tecnici che lanciano l'arma.
# Precisione media degli anelli → danno del Colpo Finale da ×0,7 a ×1,5.
class_name FinisherGame
extends RefCounted

enum Stage { SAFETY, SYNC, DONE }

const SAFETY_KEYS := ["1", "2", "3"]
const CODE_LENGTH := 3
const SAFETY_SECONDS := 6.0    # più 0,2 s per punto di Tecnica del Pilota
const WRONG_KEY_PENALTY := 1.0
const RING_START := 2.0        # primo anello che si chiude, in secondi dall'inizio della sincronia
const RING_GAP := 0.8          # distanza tra un anello e il successivo (Squadra)
const WINDOW := 0.45           # tolleranza attorno alla chiusura (secondi), ritoccata dal personale
const MIN_MULT := 0.7
const MAX_MULT := 1.5

var stage := Stage.SAFETY
var time := 0.0
var code: Array[String] = []
var unlocked := 0
var safety_time := SAFETY_SECONDS
var aborted := false
var rings: Array[Dictionary] = []   # { label, key, close, window, pressed (-1 = no), score }
var message := ""
var _sync_time := 0.0


## archetype: GameData.RobotArchetype; pilots: i Piloti dell'equipaggio (il primo è di testa);
## technicians: i Tecnici Hangar (Modulare); affinity: affinità dell'equipaggio (0-100).
func setup(archetype: int, pilots: Array, technicians: Array, affinity: float, rng: RandomNumberGenerator) -> void:
	var lead: StaffData = pilots[0] if not pilots.is_empty() else null
	safety_time = SAFETY_SECONDS + 0.2 * (lead.stats.get("tecnica", 5) if lead != null else 5)
	var pool := SAFETY_KEYS.duplicate()
	for i in CODE_LENGTH:
		code.append(pool.pop_at(rng.randi() % pool.size()))
	match archetype:
		GameData.RobotArchetype.SQUADRA_COMBINATA:
			# La fusione: un anello per pilota, finestre più larghe con un equipaggio affiatato
			var window := WINDOW + (affinity - RelationsManager.DEFAULT) / 500.0
			var order := range(pilots.size())
			for i in range(order.size() - 1, 0, -1):
				var j := rng.randi() % (i + 1)
				var tmp = order[i]
				order[i] = order[j]
				order[j] = tmp
			for i in pilots.size():
				_add_ring(pilots[i].name, str(i + 1), RING_START + order[i] * RING_GAP + rng.randf_range(-0.08, 0.08), window)
		GameData.RobotArchetype.MODULARE_MAGNETICO:
			_add_ring(lead.name if lead != null else "Pilota", "SPAZIO", RING_START, _pilot_window(lead))
			var precision := 5.0
			if not technicians.is_empty():
				precision = 0.0
				for t in technicians:
					precision += t.stats.get("precisione", 5)
				precision /= technicians.size()
			_add_ring("Tecnici", "SPAZIO", RING_START + RING_GAP * 2 + rng.randf_range(-0.1, 0.1), 0.3 + 0.02 * precision)
		_:
			_add_ring(lead.name if lead != null else "Pilota", "SPAZIO", RING_START + rng.randf_range(0.0, 0.3), _pilot_window(lead))
	message = "Sblocca le sicure: %s" % " · ".join(code)


func _pilot_window(pilot: StaffData) -> float:
	return 0.3 + 0.02 * (pilot.stats.get("tecnica", 5) if pilot != null else 5)


func _add_ring(label: String, key: String, close: float, window: float) -> void:
	rings.append({ "label": label, "key": key, "close": close, "window": maxf(window, 0.1), "pressed": -1.0, "score": -1.0 })


func step(delta: float) -> void:
	if stage == Stage.DONE:
		return
	time += delta
	match stage:
		Stage.SAFETY:
			safety_time -= delta
			if safety_time <= 0.0:
				aborted = true
				stage = Stage.DONE
				message = "Sicure ancora bloccate: Colpo Finale annullato!"
		Stage.SYNC:
			_sync_time += delta
			# Anelli lasciati chiudere senza pressione: zero
			for ring in rings:
				if ring["score"] < 0.0 and _sync_time > ring["close"] + ring["window"]:
					ring["score"] = 0.0
			_check_done()


## Un tasto delle sicure (J, K, L, U, I, O).
func press_safety(key: String) -> void:
	if stage != Stage.SAFETY:
		return
	if key == code[unlocked]:
		unlocked += 1
		if unlocked == code.size():
			stage = Stage.SYNC
			message = "Sicure sbloccate! Premi quando l'anello si chiude"
	else:
		safety_time -= WRONG_KEY_PENALTY
		message = "Tasto sbagliato!"


## Il prossimo anello da premere: il primo a chiudersi tra quelli rimasti ({} se nessuno).
func next_ring() -> Dictionary:
	var next := {}
	for ring in rings:
		if ring["score"] < 0.0 and (next.is_empty() or ring["close"] < next["close"]):
			next = ring
	return next


## Pressione: SPAZIO vale per l'anello più vicino a chiudersi, "1"-"5" per quel Pilota.
func press_ring(key: String) -> void:
	if stage != Stage.SYNC:
		return
	var target := next_ring()
	if key != "SPAZIO":
		target = {}
		for ring in rings:
			if ring["key"] == key and ring["score"] < 0.0:
				target = ring
	if target.is_empty():
		return
	target["pressed"] = _sync_time
	target["score"] = clampf(1.0 - absf(_sync_time - target["close"]) / target["window"], 0.0, 1.0)
	_check_done()


## Raggio di un anello: 1 all'inizio della sincronia, 0 quando si chiude.
func ring_radius(ring: Dictionary) -> float:
	return clampf(1.0 - _sync_time / ring["close"], 0.0, 1.0)


func score() -> float:
	if aborted or rings.is_empty():
		return 0.0
	var total := 0.0
	for ring in rings:
		total += maxf(ring["score"], 0.0)
	return total / rings.size()


## Moltiplicatore del danno del Colpo Finale.
func multiplier() -> float:
	return MIN_MULT + (MAX_MULT - MIN_MULT) * score()


func _check_done() -> void:
	if rings.all(func(r): return r["score"] >= 0.0):
		stage = Stage.DONE
		message = "Sincronia %d%%: Colpo Finale ×%.2f!" % [int(round(score() * 100)), multiplier()]
