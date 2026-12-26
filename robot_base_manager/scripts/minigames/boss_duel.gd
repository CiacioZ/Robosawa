# boss_duel.gd - Scontro col Boss in tempo reale dalla console (GDD §5.2)
# Lo scontro procede a scambi: il Pilota di testa chiama la mossa (o esegue l'ordine del
# giocatore), il giocatore la calibra fermando un ago nella zona verde (critico al centro),
# poi un allarme annuncia il colpo del Boss e il giocatore risponde con Scudo o Evasione.
# Infine CombatManager risolve il turno con i due moltiplicatori. Con auto = true calibrazione
# e difesa valgono 1 (il risultato medio): lo scontro va come prima dei minigiochi.
class_name BossDuel
extends RefCounted

enum Stage { ANNOUNCE, CALIBRATE, FINISHER, DEFEND, AFTER, OVER }

const ANNOUNCE_SECONDS := 0.8  # il Pilota chiama la mossa: c'è tempo per ordinarne un'altra
const CALIBRATE_SECONDS := 1.5
const DEFEND_SECONDS := 1.2
const AFTER_SECONDS := 0.8     # si guarda l'esito dello scambio
const NEEDLE_SPEED := 1.2      # frazioni della barra al secondo (lo Stress lo accelera)
const CRISIS_CHANCE := 0.4     # probabilità di una crisi nello scontro (al massimo una)
const PANIC_STRESS := 30       # da qui in su (Stress o Trauma) il Pilota può andare in panico
## Scambi potenziati dopo una riparazione rapida: lo scambio in corso più i due seguenti
const BOOST_EXCHANGES_PLUS_CURRENT := ConsoleCrisis.BOOST_EXCHANGES + 1
const AIM_CRITICAL := 1.25     # ago al centro della zona verde
const AIM_GOOD := 1.05         # ago nella zona verde
const AIM_MISS := 0.85         # fuori zona o nessun clic
const GUARD_RIGHT := 0.5       # difesa giusta: metà danni
const GUARD_WRONG := 1.15      # difesa sbagliata o nessuna risposta
## Tipi di colpo del Boss e la difesa giusta per ciascuno
const BLOWS := {
	"carica": { "name": "CARICA PESANTE", "answer": "scudo" },
	"raffica": { "name": "RAFFICA RAPIDA", "answer": "evasione" },
}
const NAMES := {
	"maglio_perforante": "Maglio Perforante", "scudo_energetico": "Scudo Energetico",
	"attacco_combinato": "Attacco Combinato", "manovra_evasiva": "Manovra Evasiva",
	"colpo_finale": "Colpo Finale", "aggancio_magnetico": "Aggancio Magnetico",
	"salto_temporale": "Salto Temporale", "arma_a_chiamata": "Arma a Chiamata",
	"colpo_annullato": "Colpo Finale annullato",
}

var cm: CombatManager
var auto := false
var stage := Stage.ANNOUNCE
var stage_time := 0.0
var command := ""
var ordered := false           # la mossa è un ordine del giocatore, non una scelta del Pilota
var pending_order := ""
var needle := 0.0              # posizione dell'ago (0-1)
var zone_center := 0.5
var zone_half := 0.1
var aim := 1.0
var aim_done := false
var blow := "carica"
var guard := 1.0
var guard_done := false
var last_result := {}
var message := ""
## Crisi della console (guasto o imprevisto della Tesi), al massimo una per scontro
var crisis: ConsoleCrisis
## Finisher: al posto della calibrazione quando parte il Colpo Finale
var finisher: FinisherGame
var crisis_at := -1            # scambio in cui scoppia (-1 = nessuna)
var exchange := 0
var boost := 0                 # scambi potenziati dopo una riparazione rapida
var _boost_given := false
var _early_vent_applied := false
var _needle_dir := 1.0
var _needle_speed := NEEDLE_SPEED
var _rng: RandomNumberGenerator


func setup(combat_manager: CombatManager, rng: RandomNumberGenerator) -> void:
	cm = combat_manager
	_rng = rng
	# Crisi rare (circa uno scontro su tre), meno probabili con Tecnici Hangar abili
	if not auto and rng.randf() < CRISIS_CHANCE * _mechanics_factor():
		crisis_at = rng.randi_range(1, 3)
	_start_exchange()


## Tecnici Hangar con molta Meccanica rendono più rari i guasti (×1,23 con 1, ×0,63 con 10).
static func _mechanics_factor() -> float:
	var total := 0.0
	var count := 0
	for s in GameState.staff:
		if s.role == StaffData.Role.TECNICO_HANGAR:
			total += s.stats.get("meccanica", 5)
			count += 1
	var avg := total / count if count > 0 else 5.5
	return 1.3 - avg / 15.0


## Il tipo di crisi: metà delle volte l'imprevisto della Tesi, altrimenti un guasto
## (il panico solo con un Pilota stressato o traumatizzato).
func _pick_crisis() -> ConsoleCrisis.Kind:
	var thesis: int = ConsoleCrisis.THESIS_INCIDENT.get(GameState.energy_type, -1)
	if thesis != -1 and _rng.randf() < 0.5:
		return thesis
	var kinds: Array = [ConsoleCrisis.Kind.CAVO, ConsoleCrisis.Kind.REATTORE]
	var pilot := cm.lead_pilot()
	if pilot != null and (pilot.stress >= PANIC_STRESS or pilot.trauma >= PANIC_STRESS):
		kinds.append(ConsoleCrisis.Kind.PANICO)
	return kinds[_rng.randi() % kinds.size()]


func crisis_active() -> bool:
	return crisis != null and not crisis.resolved


## Ordina una mossa: vale per lo scambio in corso se il Pilota non ha ancora attaccato,
## altrimenti per il prossimo. Ritorna il motivo se non si può ("" se accettato).
func order(cmd: String) -> String:
	if crisis_active() and crisis.ignores_orders():
		message = "%s è in panico e non ascolta gli ordini!" % cm.lead_pilot().name
		return message
	var why := _unavailable(cmd)
	if why != "":
		message = why
		return why
	if stage == Stage.ANNOUNCE:
		command = cmd
		ordered = true
		message = "Ordine: %s" % NAMES.get(cmd, cmd)
	else:
		pending_order = cmd
		message = "Ordine per il prossimo scambio: %s" % NAMES.get(cmd, cmd)
	return ""


## Ferma l'ago della calibrazione.
func calibrate() -> void:
	if stage != Stage.CALIBRATE or aim_done:
		return
	var error := absf(needle - zone_center)
	if crisis_active() and crisis.calibration_offline():
		aim = AIM_MISS
		message = "Calibrazione offline: il cavo è staccato"
	elif error <= zone_half / 3.0:
		aim = AIM_CRITICAL
		message = "CRITICO!"
	elif error <= zone_half:
		aim = AIM_GOOD
		message = "Calibrazione riuscita"
	else:
		aim = AIM_MISS
		message = "Fuori frequenza: colpo debole"
	aim_done = true
	_advance()


## Risponde all'allarme: "scudo" o "evasione".
func defend(answer: String) -> void:
	if stage != Stage.DEFEND or guard_done:
		return
	if crisis_active() and crisis.inverts_defense():
		answer = "evasione" if answer == "scudo" else "scudo"
	var right: bool = BLOWS[blow]["answer"] == answer
	if crisis_active() and crisis.defense_offline(answer):
		right = false
		message = "%s offline: il cavo è staccato!" % answer.capitalize()
	else:
		message = "Difesa giusta: danni dimezzati" if right else "Difesa sbagliata!"
	guard = GUARD_RIGHT if right else GUARD_WRONG
	guard_done = true
	_advance()


func step(delta: float) -> void:
	if stage == Stage.OVER or cm.current_phase != CombatManager.CombatPhase.ROBOT:
		stage = Stage.OVER
		return
	stage_time += delta
	if crisis_active():
		_damage_robot(crisis.step(delta, GameState.robot.max_hp))
	if crisis != null and crisis.resolved and crisis.fast and not _boost_given:
		_boost_given = true
		boost = BOOST_EXCHANGES_PLUS_CURRENT
	if crisis_active() and crisis.drifting_zone() and stage == Stage.CALIBRATE:
		zone_center = clampf(zone_center + sin(stage_time * 3.0) * delta * 0.4, zone_half, 1.0 - zone_half)
	match stage:
		Stage.ANNOUNCE:
			if stage_time >= ANNOUNCE_SECONDS:
				_advance()
		Stage.FINISHER:
			finisher.step(delta)
			if finisher.stage == FinisherGame.Stage.DONE:
				_finish_finisher()
		Stage.CALIBRATE:
			needle += _needle_dir * _needle_speed * delta
			if needle >= 1.0 or needle <= 0.0:
				needle = clampf(needle, 0.0, 1.0)
				_needle_dir = -_needle_dir
			if stage_time >= CALIBRATE_SECONDS:
				if not aim_done:
					aim = AIM_MISS
					message = "Nessuna calibrazione: colpo debole"
				aim_done = true
				_advance()
		Stage.DEFEND:
			if stage_time >= DEFEND_SECONDS:
				if not guard_done:
					guard = GUARD_WRONG
					message = "Nessuna difesa!"
				guard_done = true
				_advance()
		Stage.AFTER:
			if stage_time >= AFTER_SECONDS:
				_start_exchange()


## Le mosse senza danno non si calibrano; quelle che fermano il Boss non chiedono difesa.
func needs_calibration() -> bool:
	return command not in ["scudo_energetico", "manovra_evasiva", "salto_temporale", "aggancio_magnetico"]


func needs_defense() -> bool:
	return command not in ["salto_temporale", "aggancio_magnetico"]


func _start_exchange() -> void:
	if cm.current_phase != CombatManager.CombatPhase.ROBOT:
		stage = Stage.OVER
		return
	stage = Stage.ANNOUNCE
	stage_time = 0.0
	aim = 1.0
	guard = 1.0
	aim_done = false
	guard_done = false
	exchange += 1
	if exchange == crisis_at and crisis == null:
		crisis = ConsoleCrisis.new()
		crisis.setup(_pick_crisis(), cm.lead_pilot(), _rng)
	if crisis_active():
		_damage_robot(crisis.on_exchange(GameState.robot.max_hp))
	boost = maxi(boost - 1, 0)
	ordered = pending_order != "" and _unavailable(pending_order) == ""
	command = pending_order if ordered else cm.pilot_choice()
	pending_order = ""
	# Panico: il Pilota chiama mosse a caso; polarità invertita: niente Colpo Finale
	if crisis_active() and crisis.ignores_orders():
		ordered = false
		command = ["maglio_perforante", "manovra_evasiva", "scudo_energetico"][_rng.randi() % 3]
	elif _unavailable(command) != "":
		command = "maglio_perforante"
	var pilot := cm.lead_pilot()
	if pilot != null:
		zone_half = 0.07 + 0.007 * pilot.stats.get("tecnica", 5)
		_needle_speed = NEEDLE_SPEED * (1.0 + pilot.stress / 100.0)
	zone_center = _rng.randf_range(0.2, 0.8)
	needle = 0.0
	_needle_dir = 1.0
	blow = BLOWS.keys()[_rng.randi() % BLOWS.size()]
	message = ""


func _advance() -> void:
	stage_time = 0.0
	match stage:
		Stage.ANNOUNCE:
			if command == "colpo_finale" and not auto:
				_start_finisher()
				return
			stage = Stage.CALIBRATE if needs_calibration() and not auto else Stage.DEFEND
			if stage == Stage.DEFEND and (not needs_defense() or auto):
				_resolve()
		Stage.CALIBRATE, Stage.FINISHER:
			stage = Stage.DEFEND
			if not needs_defense() or auto:
				_resolve()
		Stage.DEFEND:
			_resolve()


func _resolve() -> void:
	if auto:
		aim = 1.0
		guard = 1.0
	var attack := aim
	var defense := guard
	if crisis != null:
		attack *= crisis.attack_factor()
		if crisis.vented_early and not _early_vent_applied:
			_early_vent_applied = true
			attack *= ConsoleCrisis.VENT_EARLY_AIM
	if boost > 0:
		attack *= ConsoleCrisis.BOOST_AIM
		defense *= ConsoleCrisis.BOOST_GUARD
	last_result = cm.resolve_robot_turn(command, attack, defense)
	stage_time = 0.0
	stage = Stage.OVER if cm.current_phase != CombatManager.CombatPhase.ROBOT else Stage.AFTER


## Comando non disponibile: i limiti del CombatManager più il Colpo Finale offline
## durante la polarità invertita.
func _unavailable(cmd: String) -> String:
	if cmd == "colpo_finale" and crisis_active() and crisis.blocks_finisher():
		return "Colpo Finale offline: polarità invertita"
	return cm.command_unavailable(cmd)


## Danni da una crisi (surriscaldamento, vapore, infezione): non abbattono da soli il Robot.
func _damage_robot(amount: int) -> void:
	if amount > 0:
		GameState.robot.hp = maxi(GameState.robot.hp - amount, 1)


# --- Finisher ---

func _start_finisher() -> void:
	stage = Stage.FINISHER
	stage_time = 0.0
	var pilots: Array = cm.navicelle.filter(func(n): return n["hp"] > 0).map(func(n): return n["pilot"])
	var technicians: Array = GameState.staff.filter(func(s): return s.role == StaffData.Role.TECNICO_HANGAR)
	finisher = FinisherGame.new()
	finisher.setup(GameState.robot_archetype, pilots, technicians, cm.crew_affinity(), _rng)
	message = finisher.message


## Un tasto durante il Finisher: sicure (J K L U I O) o anelli (SPAZIO, 1-5, T).
func finisher_key(key: String) -> void:
	if stage != Stage.FINISHER or finisher == null:
		return
	if finisher.stage == FinisherGame.Stage.SAFETY:
		finisher.press_safety(key)
	else:
		finisher.press_ring(key)
	message = finisher.message
	if finisher.stage == FinisherGame.Stage.DONE:
		_finish_finisher()


## Fine del Finisher: colpo annullato (metà dell'Energia persa, si riprova allo scambio
## seguente) oppure il moltiplicatore della sincronia sul Colpo Finale.
func _finish_finisher() -> void:
	message = finisher.message
	if finisher.aborted:
		GameState.resources["energia"] = maxf(GameState.resources["energia"] - CombatManager.COMMAND_ENERGY["colpo_finale"] / 2.0, 0.0)
		GameState.resources_changed.emit()
		command = "colpo_annullato"
		aim = 1.0
	else:
		aim = finisher.multiplier()
	aim_done = true
	_advance()
