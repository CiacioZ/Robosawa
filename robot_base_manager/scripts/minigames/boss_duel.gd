# boss_duel.gd - Scontro col Boss a decisioni dalla console (GDD §5.2)
# Lo scontro procede a scambi. A ogni scambio il Boss mostra che cosa prepara (INTENTS) e il
# tempo si ferma: il giocatore sceglie la mossa del Robot (il Pilota ne propone una secondo
# il carattere) e la difesa (STANCES), vede la previsione dei danni e dà il via. Resta un solo
# gesto di abilità, facoltativo: la calibrazione, fermare l'ago nella zona verde. Poi si
# guarda l'esito. Il Colpo Finale ha il suo Finisher (FinisherGame).
# Con auto = true (Pilota automatico e scontri rapidi) il Pilota fa da solo, col risultato
# medio: aim e guard valgono 1, ritoccati dall'ordine dello scontro rapido (FightPlan.ORDERS).
class_name BossDuel
extends RefCounted

enum Stage { DECIDE, CALIBRATE, FINISHER, AFTER, OVER }

const CALIBRATE_SECONDS := 6.0 # poi il colpo parte senza calibrazione
const AFTER_SECONDS := 2.0     # si guarda l'esito dello scambio
const AUTO_SECONDS := 0.4      # Pilota automatico: attesa prima di ogni scambio
const NEEDLE_SPEED := 0.45     # frazioni della barra al secondo (lo Stress lo accelera)
const ZONE_BASE := 0.10        # metà della zona verde, più ZONE_PER_SKILL × Tecnica
const ZONE_PER_SKILL := 0.008
const CRISIS_CHANCE := 0.4     # probabilità di una crisi nello scontro (al massimo una)
const PANIC_STRESS := 30       # da qui in su (Stress o Trauma) il Pilota può andare in panico
const BOOST_EXCHANGES := 2     # scambi potenziati dopo una riparazione rapida
const LONG_FIGHT := 15         # dopo tanti scambi i danni crescono, per tutti e due
const LONG_FIGHT_GROWTH := 0.1 # di quanto, a ogni scambio in più (niente scontri infiniti)
const AIM_CRITICAL := 1.25     # ago al centro della zona verde
const AIM_GOOD := 1.1          # ago nella zona verde
const AIM_NONE := 1.0          # calibrazione saltata
const AIM_MISS := 0.9          # fuori zona

## Che cosa prepara il Boss: power moltiplica il danno che infligge, open quello che subisce,
## answer è la difesa giusta. Dopo "accumulo" arriva sempre "devastante". Rispetto agli
## scontri automatici (danni ×1) chi difende a caso subisce circa ×1,1, chi sceglie bene ×0,65.
const INTENTS := {
	"carica": { "name": "CARICA PESANTE", "power": 1.5, "open": 1.0, "answer": "scudo",
		"hint": "Un colpo lento e potente: lo Scudo ne dimezza i danni." },
	"raffica": { "name": "RAFFICA RAPIDA", "power": 1.2, "open": 1.0, "answer": "evasione",
		"hint": "Tanti colpi veloci: l'Evasione ne dimezza i danni." },
	"guardia": { "name": "GUARDIA CHIUSA", "power": 0.6, "open": 0.6, "answer": "",
		"hint": "Si protegge: i tuoi colpi rendono poco, ma anche i suoi. Buon momento per riparare o risparmiare Energia." },
	"accumulo": { "name": "ACCUMULA ENERGIA", "power": 0.0, "open": 1.15, "answer": "",
		"hint": "Adesso non colpisce ed è scoperto: attacca a fondo! Al prossimo scambio arriva un colpo devastante." },
	"devastante": { "name": "COLPO DEVASTANTE", "power": 2.4, "open": 1.0, "answer": "scudo",
		"hint": "Il doppio dei danni: alza lo Scudo, o fermalo prima che parta." },
}
const INTENT_WEIGHTS := { "carica": 0.35, "raffica": 0.35, "guardia": 0.15, "accumulo": 0.15 }

## Le difese: right contro il colpo giusto, other contro gli altri, attack sul danno inflitto.
const STANCES := {
	"scudo": { "name": "Scudo", "right": 0.5, "other": 0.85, "attack": 1.0, "desc": "Giusto contro cariche e colpi devastanti" },
	"evasione": { "name": "Evasione", "right": 0.5, "other": 1.0, "attack": 1.0, "desc": "Giusta contro le raffiche" },
	"affondo": { "name": "Tutto in attacco", "right": 1.2, "other": 1.2, "attack": 1.2, "desc": "+20% danni inflitti e subiti" },
	"ripara": { "name": "Ripara il guasto", "right": 1.0, "other": 1.0, "attack": 1.0, "desc": "Risolve la crisi, ma nessuno difende" },
}
const NAMES := {
	"maglio_perforante": "Maglio Perforante", "scudo_energetico": "Difesa totale",
	"attacco_combinato": "Attacco Combinato", "manovra_evasiva": "Difesa totale",
	"colpo_finale": "Colpo Finale", "aggancio_magnetico": "Aggancio Magnetico",
	"salto_temporale": "Salto Temporale", "arma_a_chiamata": "Arma a Chiamata",
	"colpo_annullato": "Colpo Finale annullato",
}
const DESCRIPTIONS := {
	"maglio_perforante": "Colpo base, gratis",
	"scudo_energetico": "Non attacca, para quasi tutto",
	"manovra_evasiva": "Non attacca, schiva quasi tutto",
	"attacco_combinato": "Rende di più con Piloti affiatati",
	"colpo_finale": "Il più forte: Boss sotto il 30%",
	"aggancio_magnetico": "Blocca il Boss: non colpisce",
	"salto_temporale": "Annulla l'ultimo colpo subito",
	"arma_a_chiamata": "Potentissima, una volta sola",
}

var cm: CombatManager
var auto := false
var order_id := "metodo"       # ordine dello scontro rapido (FightPlan.ORDERS), con auto
var calibration := true        # facoltativa: dalle Opzioni si può togliere
var finisher_enabled := true   # il Finisher si gioca (dal quarto scontro in poi)
var stage := Stage.DECIDE
var stage_time := 0.0
var command := ""
var stance := "scudo"
var ordered := false           # la mossa è un ordine del giocatore, non una proposta del Pilota
var intent := "carica"
var needle := 0.0              # posizione dell'ago (0-1)
var zone_center := 0.5
var zone_half := 0.1
var aim := 1.0
var last_result := {}
var last_intent := ""          # colpo del Boss dello scambio appena risolto
var last_right := false        # la difesa scelta era quella giusta
var message := ""
## Crisi della console (guasto o imprevisto della Tesi), al massimo una per scontro
var crisis: ConsoleCrisis
## Finisher: al posto della calibrazione quando parte il Colpo Finale
var finisher: FinisherGame
var crisis_at := -1            # scambio in cui scoppia (-1 = nessuna)
var exchange := 0
var boost := 0                 # scambi potenziati dopo una riparazione rapida
var _needle_dir := 1.0
var _needle_speed := NEEDLE_SPEED
var _rng: RandomNumberGenerator


func setup(combat_manager: CombatManager, rng: RandomNumberGenerator) -> void:
	cm = combat_manager
	_rng = rng
	# Crisi rare (circa uno scontro su tre), meno probabili con Tecnici Hangar abili
	if not auto and rng.randf() < CRISIS_CHANCE * _mechanics_factor():
		crisis_at = rng.randi_range(2, 3)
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


# --- Decisione ---

## Il Boss non si vede preparare il colpo (blackout della Fotonica).
func intent_hidden() -> bool:
	return crisis_active() and crisis.hides_intent()


## Mosse da offrire al giocatore, nell'ordine dei pulsanti.
func moves() -> Array[String]:
	var list: Array[String] = ["maglio_perforante", "attacco_combinato", _total_defense()]
	if MagneticManager.is_active():
		list.append("aggancio_magnetico")
	if QuantumManager.is_active():
		list.append("salto_temporale")
	if ResearchManager.has("arma_chiamata"):
		list.append("arma_a_chiamata")
	list.append("colpo_finale")
	return list


## «Difesa totale» usa la statistica migliore del Robot: Difesa o Velocità.
func _total_defense() -> String:
	return "scudo_energetico" if cm.get_combat_stat("difesa") >= cm.get_combat_stat("velocita") else "manovra_evasiva"


## Difese disponibili: «Ripara» solo con un guasto che si ripara.
func stances() -> Array[String]:
	var list: Array[String] = ["scudo", "evasione", "affondo"]
	if crisis_active() and crisis.can_repair():
		list.append("ripara")
	return list


## Perché una mossa non si può scegliere ora ("" se si può).
func unavailable(cmd: String) -> String:
	if crisis_active() and crisis.ignores_orders() and cmd != command:
		return "%s è in panico e non ascolta gli ordini!" % cm.lead_pilot().name
	if cmd == "colpo_finale" and crisis_active() and crisis.blocks_finisher():
		return "Colpo Finale offline: polarità invertita"
	return cm.command_unavailable(cmd)


func stance_unavailable(id: String) -> String:
	if id not in stances():
		return "Nessun guasto da riparare"
	if crisis_active() and crisis.defense_offline(id):
		return "%s offline: il cavo è staccato" % STANCES[id]["name"]
	return ""


## Sceglie la mossa dello scambio. Ritorna il motivo se non si può ("" se accettata).
func order(cmd: String) -> String:
	if stage != Stage.DECIDE:
		return "Lo scambio è già partito"
	var why := unavailable(cmd)
	if why != "":
		message = why
		return why
	command = cmd
	ordered = true
	message = ""
	return ""


## Sceglie la difesa dello scambio.
func choose_stance(id: String) -> String:
	if stage != Stage.DECIDE:
		return "Lo scambio è già partito"
	var why := stance_unavailable(id)
	if why != "":
		message = why
		return why
	stance = id
	message = ""
	return ""


## Scontro lungo: Robot e Boss sono allo stremo e ogni colpo fa più male. Serve contro chi
## si rigenera più in fretta di quanto lo si colpisce.
func long_fight_factor() -> float:
	return 1.0 + LONG_FIGHT_GROWTH * maxi(exchange - LONG_FIGHT, 0)


## Moltiplicatore dei danni subiti con la difesa id contro il colpo del Boss.
func guard_factor(id: String = stance) -> float:
	var effective := id
	if crisis_active() and crisis.inverts_defense():
		effective = { "scudo": "evasione", "evasione": "scudo" }.get(id, id)
	var data: Dictionary = STANCES[effective]
	var factor: float = data["right"] if INTENTS[intent]["answer"] == effective else data["other"]
	return factor * INTENTS[intent]["power"] * long_fight_factor() * (ConsoleCrisis.BOOST_GUARD if boost > 0 else 1.0)


## Moltiplicatore dei danni inflitti, senza la calibrazione.
func attack_factor(id: String = stance) -> float:
	var factor: float = STANCES[id]["attack"] * INTENTS[intent]["open"] * long_fight_factor()
	if crisis != null:
		factor *= crisis.attack_factor()
	return factor * (ConsoleCrisis.BOOST_AIM if boost > 0 else 1.0)


## Previsione { dealt, taken } per mossa e difesa. Col Boss al buio taken vale -1.
func forecast(cmd: String = command, id: String = stance) -> Dictionary:
	var result := cm.forecast_robot_turn(cmd, attack_factor(id), guard_factor(id))
	if intent_hidden():
		result["taken"] = -1
		result["dealt"] = cm.forecast_robot_turn(cmd, STANCES[id]["attack"])["dealt"]
	return result


## Dà il via allo scambio con le scelte fatte.
func confirm() -> void:
	if stage != Stage.DECIDE:
		return
	stage_time = 0.0
	if command == "colpo_finale" and finisher_enabled and not auto:
		_start_finisher()
	elif can_calibrate():
		stage = Stage.CALIBRATE
		message = ""
	else:
		_resolve()


## Le mosse senza danno non si calibrano; col cavo della calibrazione staccato non si può.
func needs_calibration() -> bool:
	return command not in ["scudo_energetico", "manovra_evasiva", "salto_temporale", "aggancio_magnetico", "colpo_finale"]


func can_calibrate() -> bool:
	return calibration and not auto and needs_calibration() \
		and not (crisis_active() and crisis.calibration_offline())


# --- Calibrazione ---

## Ferma l'ago.
func calibrate() -> void:
	if stage != Stage.CALIBRATE:
		return
	var error := absf(needle - zone_center)
	if error <= zone_half / 3.0:
		aim = AIM_CRITICAL
		message = "CRITICO!"
	elif error <= zone_half:
		aim = AIM_GOOD
		message = "Calibrazione riuscita"
	else:
		aim = AIM_MISS
		message = "Fuori frequenza: colpo un po' più debole"
	_resolve()


## Rinuncia alla calibrazione: colpo normale.
func skip_calibration() -> void:
	if stage == Stage.CALIBRATE:
		aim = AIM_NONE
		message = ""
		_resolve()


# --- Tempo ---

func step(delta: float) -> void:
	if stage == Stage.OVER or cm.current_phase != CombatManager.CombatPhase.ROBOT:
		stage = Stage.OVER
		return
	# In attesa della decisione il tempo è fermo: scorre solo col Pilota automatico
	if stage == Stage.DECIDE and not auto:
		return
	stage_time += delta
	match stage:
		Stage.DECIDE:
			if stage_time >= AUTO_SECONDS:
				confirm()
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
				skip_calibration()
		Stage.AFTER:
			if stage_time >= AFTER_SECONDS:
				_start_exchange()


func _start_exchange() -> void:
	if cm.current_phase != CombatManager.CombatPhase.ROBOT:
		stage = Stage.OVER
		return
	stage = Stage.DECIDE
	stage_time = 0.0
	aim = AIM_NONE
	exchange += 1
	message = ""
	if exchange == crisis_at and crisis == null:
		crisis = ConsoleCrisis.new()
		crisis.setup(_pick_crisis(), cm.lead_pilot(), _rng)
	intent = _next_intent()
	command = _auto_command() if auto else cm.pilot_choice()
	ordered = false
	# Panico: il Pilota fa di testa sua; polarità invertita: niente Colpo Finale
	if crisis_active() and crisis.ignores_orders():
		command = ["maglio_perforante", "manovra_evasiva", "scudo_energetico"][_rng.randi() % 3]
	elif unavailable(command) != "":
		command = "maglio_perforante"
	stance = pilot_stance()
	var pilot := cm.lead_pilot()
	if pilot != null:
		zone_half = ZONE_BASE + ZONE_PER_SKILL * pilot.stats.get("tecnica", 5)
		_needle_speed = NEEDLE_SPEED * (1.0 + pilot.stress / 200.0)
	# Polarità invertita: la zona verde si stringe
	if crisis_active() and crisis.blocks_finisher():
		zone_half *= 0.5
	zone_center = _rng.randf_range(0.3, 0.75)
	needle = 0.0
	_needle_dir = 1.0


## Il prossimo colpo del Boss: i primi due scambi insegnano le due difese; dopo un accumulo
## arriva il colpo devastante; mai due pause di fila.
func _next_intent() -> String:
	if intent == "accumulo" and exchange > 1:
		return "devastante"
	if exchange <= 2:
		return ["carica", "raffica"][(exchange - 1 + int(cm.boss.get("level", 1))) % 2]
	var rest := intent in ["guardia", "devastante"]
	var roll := _rng.randf()
	for id in INTENT_WEIGHTS:
		roll -= INTENT_WEIGHTS[id]
		if roll < 0.0:
			return id if not (rest and id in ["guardia", "accumulo"]) else "carica"
	return "carica"


## La difesa che propone il Pilota, secondo il carattere: gli impetuosi attaccano a fondo,
## prudenti e analitici scelgono quella giusta, gli altri si riparano dietro lo Scudo.
func pilot_stance() -> String:
	var pilot := cm.lead_pilot()
	var choice := "scudo"
	if pilot != null:
		match pilot.primary_trait:
			StaffData.Trait.AGGRESSIVO, StaffData.Trait.IMPULSIVO:
				choice = "affondo"
			StaffData.Trait.PRUDENTE, StaffData.Trait.ANALITICO:
				if INTENTS[intent]["answer"] != "" and not intent_hidden():
					choice = INTENTS[intent]["answer"]
	return choice if stance_unavailable(choice) == "" else "affondo"


## Scontro rapido: la mossa segue l'ordine ricevuto.
func _auto_command() -> String:
	var choice := cm.pilot_choice()
	if choice == "colpo_finale":
		return choice
	match order_id:
		"assalto":
			var reserve: int = CombatManager.COMMAND_ENERGY["attacco_combinato"] + CombatManager.COMMAND_ENERGY["colpo_finale"]
			if cm.command_unavailable("attacco_combinato") == "" and GameState.resources["energia"] >= reserve:
				return "attacco_combinato"
		"prudenza":
			if float(GameState.robot.hp) / GameState.robot.max_hp < CombatManager.PRUDENT_COVER and exchange % 2 == 0:
				return _total_defense()
	return choice


func _resolve() -> void:
	var attack := aim * attack_factor()
	var defense := guard_factor()
	last_right = INTENTS[intent]["answer"] != "" and defense < INTENTS[intent]["power"] * long_fight_factor() * 0.6
	if auto:
		attack = FightPlan.ORDERS[order_id]["attack"] * long_fight_factor()
		defense = FightPlan.ORDERS[order_id]["defense"] * long_fight_factor()
	last_intent = intent
	if stance == "ripara" and crisis_active():
		crisis.repair()
	last_result = cm.resolve_robot_turn(command, attack, defense)
	boost = maxi(boost - 1, 0)
	if crisis != null and crisis.fast and not crisis.rewarded:
		crisis.rewarded = true
		boost = BOOST_EXCHANGES
	if crisis_active():
		_damage_robot(crisis.on_exchange(GameState.robot.max_hp))
	stage_time = 0.0
	stage = Stage.OVER if cm.current_phase != CombatManager.CombatPhase.ROBOT else Stage.AFTER


## Danni da una crisi (surriscaldamento, vapore, infezione): non abbattono da soli il Robot.
func _damage_robot(amount: int) -> void:
	if amount > 0 and cm.current_phase == CombatManager.CombatPhase.ROBOT:
		GameState.robot.hp = maxi(GameState.robot.hp - amount, 1)


# --- Finisher ---

func _start_finisher() -> void:
	stage = Stage.FINISHER
	var pilots: Array = cm.navicelle.filter(func(n): return n["hp"] > 0).map(func(n): return n["pilot"])
	var technicians: Array = GameState.staff.filter(func(s): return s.role == StaffData.Role.TECNICO_HANGAR)
	finisher = FinisherGame.new()
	finisher.setup(GameState.robot_archetype, pilots, technicians, cm.crew_affinity(), _rng)
	message = finisher.message


## Un tasto durante il Finisher: sicure (1-3) o anelli (SPAZIO, 1-5).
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
		aim = AIM_NONE
	else:
		aim = finisher.multiplier()
	_resolve()
