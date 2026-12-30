# boss_duel.gd - Scontro col Boss: scelte e abilità (GDD §5.2, rifatto il 2026-12-27)
# Lo scontro procede a scambi. A tempo fermo si sceglie l'arma e la parte del mostro da
# colpire; poi si gioca la prova di quell'arma (WeaponTest), si guarda il colpo, e tocca al
# mostro: il suo attacco è una fila di colpi da parare, saltare, schivare (DefenseTest), e
# ogni specie ha i suoi. Le armi scaldano il Robot e si ricaricano, la stessa due volte di
# fila rende poco, ogni mostro ha un punto debole da scoprire, e le parti si rompono con
# effetti diversi: non c'è una mossa sempre migliore. Il Colpo Finale ha FinisherGame.
# Nell'assalto finale l'Imperatore, battuto, si trasforma (TRANSFORM) e si chiude in una corazza: la
# apre la macchina, che spara dalla base quando glielo si ordina (fire, MACHINE).
# Con auto = true (Pilota automatico e scontri rapidi) il Pilota fa da solo, col risultato
# medio: aim e guard valgono 1, ritoccati dall'ordine dello scontro rapido (FightPlan.ORDERS).
class_name BossDuel
extends RefCounted

enum Stage { DECIDE, CALIBRATE, FINISHER, STRIKE, DEFEND, AFTER, OVER, TRANSFORM, MACHINE }

const AFTER_SECONDS := 2.8     # scambio automatico: si guarda il colpo e la risposta
const STRIKE_SECONDS := 1.4    # il colpo del Robot, prima che tocchi al mostro
const PAUSE_SECONDS := 1.1     # quando il mostro non attacca
const RETURN_SECONDS := 2.4    # quando il suo attacco gli torna addosso (Portale dimensionale)
const TRANSFORM_SECONDS := 6.0 # l'Imperatore cade, si rialza e si chiude nella corazza
const TRANSFORM_PEAK := 3.0    # quando cambia davvero
const MACHINE_SECONDS := 4.2   # l'ordine, la macchina che spara, il colpo che arriva
const MACHINE_HITS := 2.3      # quando arriva
const AUTO_SECONDS := 0.4      # Pilota automatico: attesa prima di ogni scambio
const CRISIS_CHANCE := 0.4     # probabilità di una crisi nello scontro (al massimo una)
const PANIC_STRESS := 30       # da qui in su (Stress o Trauma) il Pilota può andare in panico
const BOOST_EXCHANGES := 2     # scambi potenziati dopo una riparazione rapida
const LONG_FIGHT := 15         # dopo tanti scambi i danni crescono, per tutti e due
const LONG_FIGHT_GROWTH := 0.1 # di quanto, a ogni scambio in più (niente scontri infiniti)
const AIM_MIN := 0.6           # prova dell'arma sbagliata del tutto
const AIM_MAX := 1.35          # prova perfetta
const AIM_NONE := 0.95         # prova saltata o disattivata
const AIM_CRITICAL := 1.28     # da qui in su è un colpo critico
const MOMENTUM_STEP := 0.08    # danni in più per ogni difesa perfetta
const MOMENTUM_MAX := 3
const BREAK_DAMAGE := 0.05     # rompere una parte: HP massimi persi in più dal mostro
const AUTO_LOAD_POWER := 1.5   # scontri rapidi: lo scambio con il Refrigerante o il Caricatore
const SHIELD_CHANCE := 0.45    # probabilità che il mostro protegga una parte

## Come si prepara il mostro, per la scena: quale animazione e quale colpo automatico.
const INTENTS := ["carica", "raffica", "guardia", "accumulo", "devastante"]
const NAMES := DuelData.NAMES

var cm: CombatManager
var auto := false
var order_id := "metodo"       # ordine dello scontro rapido (FightPlan.ORDERS), con auto
var calibration := true        # facoltative: dalle Opzioni si possono togliere le prove delle armi
var finisher_enabled := true   # il Finisher si gioca (dal quarto scontro in poi)
var stage := Stage.DECIDE
var stage_time := 0.0
var command := "maglio_perforante"
var target := "corpo"          # parte da colpire
var ordered := false           # la mossa è un ordine del giocatore, non una proposta del Pilota
var intent := "carica"
var aim := 1.0
var last_result := {}
var last_intent := ""
var last_right := false        # (scena) il colpo automatico del Boss è stato fermato
var message := ""
## Le parti del mostro: id → { hp, max_hp, broken }
var parts := {}
var covered := ""              # parte protetta in questo scambio
var heat := 0
var waits := {}                # arma → scambi da aspettare
var last_weapon := ""
var momentum := 0              # difese perfette di fila: il prossimo colpo rende di più
var broken_now := ""           # parte rotta dall'ultimo colpo
var attack := {}               # l'attacco che prepara: { name, pattern, power, big }
var staggered := false         # stordito: in questo scambio non attacca
var _dazed_before := false     # lo era già nello scambio prima: non capita due volte di fila
var test: WeaponTest
var defense: DefenseTest
var blows_taken := []          # danni presi in questo attacco, colpo per colpo: [indice, danni, quando]
## Crisi della console (guasto o imprevisto della Tesi), al massimo una per scontro
var crisis: ConsoleCrisis
## Finisher: al posto della prova quando parte il Colpo Finale
var finisher: FinisherGame
var crisis_at := -1            # scambio in cui scoppia (-1 = nessuna)
var exchange := 0
var boost := 0                 # scambi potenziati dopo una riparazione rapida
var hold := []                 # la stiva della navicella di supporto: [{ id, used }], ogni posto col suo tasto
var called := ""               # carico arrivato in questo scambio (uno solo), vedi SupportShip.LOADS
var called_at := -9.0          # quando, sull'orologio dello scontro: la scena fa passare la navicella
var clock := 0.0
var shot := {}                 # l'ultimo colpo della macchina: { dealt, healed }
var returned := 0              # danni dell'attacco che gli è tornato addosso in questo scambio
var stopped := false           # la macchina ha fermato il suo attacco (Amplificatore di coscienza)
var form_start := 0            # scambi già fatti quando è cominciata questa forma
var _pause := PAUSE_SECONDS
var _last_attack := -1
var _resting := false          # «Difesa totale»: difendersi è più facile
var _rng: RandomNumberGenerator


func setup(combat_manager: CombatManager, rng: RandomNumberGenerator) -> void:
	cm = combat_manager
	_rng = rng
	_make_parts()
	if cm.support_flying():
		hold = cm.support["loads"].map(func(id): return { "id": id, "used": false })
	# Crisi rare (circa uno scontro su tre), meno probabili con Tecnici Hangar abili
	if not auto and rng.randf() < CRISIS_CHANCE * _mechanics_factor():
		crisis_at = rng.randi_range(2, 3)
	_start_exchange()


func _make_parts() -> void:
	for id in DuelData.PARTS:
		var hp := maxi(int(cm.boss["max_hp"] * DuelData.PART_DATA[id]["share"]), 1)
		parts[id] = { "hp": hp, "max_hp": hp, "broken": false }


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


# --- Il mostro ---

func species() -> String:
	return cm.encounter.get("species", ["invasori"])[0]


func part_name(id: String) -> String:
	return DuelData.part_name(species(), id)


func is_broken(id: String) -> bool:
	return parts[id]["broken"]


## Parti ancora da colpire: quelle rotte non si scelgono più, a meno che non resti altro.
func targets() -> Array[String]:
	var list: Array[String] = []
	list.assign(DuelData.PARTS.filter(func(id): return not is_broken(id)))
	if list.is_empty():
		list.assign(["corpo"])
	return list


## Quello che si sa di questa specie, anche dagli scontri passati.
func _notes() -> Dictionary:
	return GameState.bestiary.get_or_add(species(), { "armi": [], "colpi": [] })


## Che cosa si sa di un'arma contro questo mostro: "debole", "resiste", "normale" o "" se
## non si è mai provata. Un Radar di livello 2 lo dice prima.
func known(weapon: String) -> String:
	if weapon not in DuelData.BASE_WEAPONS or (weapon not in _notes()["armi"] and EnemyManager.radar_level() < EnemyManager.RADAR_DETAILS):
		return ""
	return _reaction(weapon)


func _reaction(weapon: String) -> String:
	var w := DuelData.weakness(species())
	return "debole" if w["weak"] == weapon else ("resiste" if w["resist"] == weapon else "normale")


## Vero se l'attacco che prepara si è già visto: allora si sa quali colpi lo compongono.
func attack_known() -> bool:
	return attack.get("name", "") in _notes()["colpi"]


## Il mostro non si vede preparare il colpo (blackout della Fotonica).
func intent_hidden() -> bool:
	return crisis_active() and crisis.hides_intent()


# --- Decisione ---

## Mosse da offrire al giocatore, nell'ordine dei pulsanti.
func moves() -> Array[String]:
	var list: Array[String] = ["maglio_perforante", "attacco_combinato", "salva_missili", "lama_stellare", "raffredda"]
	if crisis_active() and crisis.can_repair():
		list.append("ripara")
	if MagneticManager.is_active():
		list.append("aggancio_magnetico")
	if QuantumManager.is_active():
		list.append("salto_temporale")
	if cm.weapon_ready:
		list.append("arma_a_chiamata")
	list.append("colpo_finale")
	return list


func is_weapon(cmd: String) -> bool:
	return DuelData.WEAPONS.has(cmd)


## La mossa colpisce una parte scelta dal giocatore.
func needs_target(cmd: String = command) -> bool:
	return is_weapon(cmd)


func heat_of(cmd: String) -> int:
	return DuelData.WEAPONS[cmd]["heat"] if is_weapon(cmd) else 0


## Il comando di CombatManager per una mossa («Difesa totale» usa la statistica migliore).
func _order_for(cmd: String) -> String:
	if cmd in ["raffredda", "ripara"]:
		return "scudo_energetico" if cm.get_combat_stat("difesa") >= cm.get_combat_stat("velocita") else "manovra_evasiva"
	return cmd


## Perché una mossa non si può scegliere ora ("" se si può).
func unavailable(cmd: String) -> String:
	if crisis_active() and crisis.ignores_orders() and cmd != command:
		return "%s è in panico e non ascolta gli ordini!" % cm.lead_pilot().name
	if cmd == "colpo_finale" and crisis_active() and crisis.blocks_finisher():
		return "Colpo Finale offline: polarità invertita"
	if waits.get(cmd, 0) > 0:
		return "Si ricarica: pronta tra %d %s" % [waits[cmd], "scambio" if waits[cmd] == 1 else "scambi"]
	if heat + heat_of(cmd) > DuelData.HEAT_MAX:
		return "Troppo calore: usa «Difesa totale» per raffreddarti"
	if cmd in ["raffredda", "ripara"]:
		return ""
	return cm.command_unavailable(cmd)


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


## Sceglie la parte da colpire.
func aim_at(id: String) -> String:
	if stage != Stage.DECIDE:
		return "Lo scambio è già partito"
	if id not in targets():
		message = "%s: già distrutta" % part_name(id)
		return message
	target = id
	message = ""
	return ""


## Parte successiva (step = 1) o precedente (−1).
func cycle_target(step_by: int) -> void:
	var list := targets()
	aim_at(list[posmod(list.find(target) + step_by, list.size())])


## Scontro lungo: Robot e Boss sono allo stremo e ogni colpo fa più male. Serve contro chi
## si rigenera più in fretta di quanto lo si colpisce.
func long_fight_factor() -> float:
	return 1.0 + LONG_FIGHT_GROWTH * maxi(exchange - form_start - LONG_FIGHT, 0)


## Quanto rende una mossa su una parte, senza la prova di abilità. discovered: conta solo
## quello che il giocatore sa già (per le previsioni).
func attack_factor(cmd: String = command, id: String = target, discovered := false) -> float:
	var factor := long_fight_factor() * (ConsoleCrisis.BOOST_AIM if boost > 0 else 1.0)
	if crisis != null:
		factor *= crisis.attack_factor()
	factor *= 1.0 + MOMENTUM_STEP * momentum
	if is_broken("corpo"):
		factor *= DuelData.OPEN_BODY
	if intent == "accumulo":
		factor *= 1.1             # mentre accumula è scoperto
	if not is_weapon(cmd):
		return factor
	var w: Dictionary = DuelData.WEAPONS[cmd]
	factor *= (DuelData.PLAYER_DAMAGE + DuelData.PLAYER_DAMAGE_PER_LEVEL * mini(cm.boss.get("level", 1), 20)) * w["power"] * w["parts"][id]
	if cmd == last_weapon and cmd in DuelData.BASE_WEAPONS:
		factor *= DuelData.REPEAT
	if id == covered:
		factor *= DuelData.COVERED
	match _reaction(cmd) if not discovered else known(cmd):
		"debole":
			factor *= DuelData.WEAK
		"resiste":
			factor *= DuelData.RESIST
	return factor


## Danni previsti per una mossa su una parte, con una prova riuscita a metà.
func forecast(cmd: String = command, id: String = target) -> int:
	var order_id_cm := _order_for(cmd)
	return cm.forecast_robot_turn(order_id_cm, attack_factor(cmd, id, true) * (0.98 if is_weapon(cmd) else 1.0))["dealt"]


# --- I carichi della navicella di supporto ---

## Carichi a bordo, nell'ordine della stiva.
func loads() -> Array:
	return cm.support["loads"] if cm.support_flying() else []


## Perché un carico adesso non si può chiamare ("" se si può).
func load_unavailable(id: String) -> String:
	if stage != Stage.DECIDE:
		return "Lo scambio è già partito"
	if called != "":
		return "Un carico per scambio: %s è appena arrivato" % SupportShip.load_name(called)
	match id:
		"refrigerante":
			return "Il Robot è già freddo" if heat == 0 else ""
		"piastre":
			return "Il Robot è già integro" if GameState.robot.hp >= GameState.robot.max_hp else ""
		"caricatore":
			return "" if waits.values().any(func(w): return w > 0) else "Nessun'arma si sta ricaricando"
		"arma":
			return "" if CombatManager.can_afford_command("arma_a_chiamata") else "Servono %d⚡ per usarla" % CombatManager.COMMAND_ENERGY["arma_a_chiamata"]
	return ""


## Chiama un carico: arriva subito e il Robot in questo scambio attacca lo stesso. Ritorna il motivo
## se non si può ("" se è arrivato).
func call_load(id: String) -> String:
	var why := load_unavailable(id)
	if why == "" and cm.call_load(id).is_empty():
		why = "La navicella non ce l'ha"
	if why != "":
		message = why
		return why
	_arrived(id)
	message = ""
	match id:
		"refrigerante":
			heat = 0
		"caricatore":
			waits.clear()
		"arma":
			command = "arma_a_chiamata"
			ordered = true
	return ""


func _arrived(id: String) -> void:
	called = id
	called_at = clock
	for slot: Dictionary in hold:
		if slot["id"] == id and not slot["used"]:
			slot["used"] = true
			return


## Il carico che serve adesso, per chi non sceglie a mano ("" se nessuno): scontri rapidi, Pilota
## automatico, simulatore.
func useful_load() -> String:
	var hurt := float(GameState.robot.hp) / maxi(GameState.robot.max_hp, 1)
	var boss_left := float(cm.boss["hp"]) / maxi(cm.boss["max_hp"], 1)
	var there := loads().filter(func(id): return load_unavailable(id) == "")
	if "piastre" in there and hurt <= 0.55:
		return "piastre"
	if "arma" in there and boss_left > 0.35 and exchange >= 2:
		return "arma"
	if auto:      # il Pilota automatico non conta calore e ricariche: gli servono quando va per le lunghe
		return ""
	if "refrigerante" in there and heat >= DuelData.HEAT_MAX - 1:
		return "refrigerante"
	if "caricatore" in there and waits.values().filter(func(w): return w > 0).size() >= 2:
		return "caricatore"
	return ""


## Scambio automatico: refrigerante e caricatore lasciano andare il Robot al massimo.
func _auto_loads() -> float:
	if called != "" or not cm.support_flying():
		return 1.0
	var id := useful_load()
	if id != "":
		call_load(id)
		return 1.0
	if exchange >= 3 and float(cm.boss["hp"]) / cm.boss["max_hp"] > CombatManager.FINISHER_THRESHOLD:
		for extra: String in ["refrigerante", "caricatore"]:
			if extra in loads():
				cm.call_load(extra)
				_arrived(extra)
				return AUTO_LOAD_POWER
	return 1.0


# --- La macchina finale ---

## C'è una macchina da comandare in questo scontro (anche se deve ancora prendere la mira).
func has_machine() -> bool:
	return not cm.machine.is_empty()


## Fuoco alla macchina: come i carichi, non consuma lo scambio. Ritorna il motivo se non può sparare.
func fire() -> String:
	if stage != Stage.DECIDE:
		return "Lo scambio è già partito"
	var why := cm.machine_unavailable()
	if why != "":
		message = why
		return why
	shot = cm.fire_machine()
	message = ""
	stage = Stage.MACHINE
	stage_time = 0.0
	return ""


## È il momento di sparare? Per il Pilota automatico e il simulatore: appena la corazza è chiusa; il
## Ponte simbiotico aspetta che ci sia qualcosa da rigenerare, il Portale un attacco da rimandare.
func should_fire() -> bool:
	if cm.machine_unavailable() != "" or not cm.is_armoured():
		return false
	match GameState.energy_type:
		GameData.EnergyType.XENOBIOLOGIA:
			return float(GameState.robot.hp) / GameState.robot.max_hp < 0.8 or float(cm.boss["hp"]) / cm.boss["max_hp"] < 0.5
		GameData.EnergyType.QUANTISTICA:
			return intent != "accumulo"
	return true


## Cambia forma: parti nuove, e mentre si trasforma il Robot si raffredda, ricarica le armi e la squadra
## sistema il guasto, se c'era.
func _take_second_form() -> void:
	cm.transform()
	_make_parts()
	crisis = null
	crisis_at = -1
	form_start = exchange
	heat = 0
	waits.clear()
	last_weapon = ""
	covered = ""
	intent = "carica"
	staggered = false
	_dazed_before = false


## Dà il via allo scambio con le scelte fatte.
func confirm() -> void:
	if stage != Stage.DECIDE:
		return
	stage_time = 0.0
	if auto:
		_resolve_auto()
	elif command == "colpo_finale" and finisher_enabled:
		_start_finisher()
	elif can_test():
		_start_test()
	else:
		aim = AIM_NONE if is_weapon(command) else 1.0
		_strike()


func can_test() -> bool:
	return calibration and not auto and is_weapon(command) and not (crisis_active() and crisis.calibration_offline())


# --- La prova dell'arma ---

func _skill() -> float:
	var pilot := cm.lead_pilot()
	return pilot.stats.get("tecnica", 5) if pilot != null else 5.0


func _stress() -> float:
	var pilot := cm.lead_pilot()
	return pilot.stress if pilot != null else 0.0


## Con la Squadra più Piloti guardano il mostro (vedi DuelData.MANY_EYES).
func _is_team() -> bool:
	return GameState.robot_archetype == GameData.RobotArchetype.SQUADRA_COMBINATA


## Quanto è alta la tensione: cresce col livello del mostro e man mano che lo scontro va avanti.
func pressure() -> float:
	return clampf(cm.boss.get("level", 1) * 0.011 + (exchange - form_start - 1) * 0.018 + (AssaultData.SECOND_PRESSURE if cm.is_second_form() else 0.0), 0.0, 0.42)


func _start_test() -> void:
	stage = Stage.CALIBRATE
	message = ""
	test = WeaponTest.create(DuelData.WEAPONS[command]["test"], _skill(), _stress(), pressure(), _rng)
	if crisis_active() and crisis.blocks_finisher():
		test.margin *= 0.6 if test.kind != "sequenza" else 0.8


## La prova è finita: il punteggio diventa un moltiplicatore.
func finish_test() -> void:
	if stage != Stage.CALIBRATE or test == null:
		return
	aim = lerpf(AIM_MIN, AIM_MAX, test.score)
	message = "PERFETTO!" if aim >= AIM_CRITICAL else ("Ben fatto" if test.score >= 0.6 else ("Così così" if test.score >= 0.3 else "Mancato: colpo debole"))
	_strike()


## Rinuncia alla prova: colpo normale.
func skip_test() -> void:
	if stage == Stage.CALIBRATE:
		aim = AIM_NONE
		message = ""
		_strike()


# --- Tempo ---

func step(delta: float) -> void:
	clock += delta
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
		Stage.CALIBRATE:
			if test.done:
				finish_test()
		Stage.FINISHER:
			finisher.step(delta)
			if finisher.stage == FinisherGame.Stage.DONE:
				_finish_finisher()
		Stage.STRIKE:
			if stage_time >= STRIKE_SECONDS:
				_boss_turn()
		Stage.DEFEND:
			for i in defense.step(delta):
				_blow_lands(i)
				if stage == Stage.OVER:
					return
			if defense.done:
				_end_defense()
		Stage.AFTER:
			if stage_time >= (AFTER_SECONDS if auto else _pause):
				if cm.is_falling():
					_begin_transform()
				else:
					_start_exchange()
		Stage.TRANSFORM:
			if cm.is_falling() and stage_time >= TRANSFORM_PEAK:
				_take_second_form()
			if stage_time >= TRANSFORM_SECONDS:
				_start_exchange()
		Stage.MACHINE:
			if stage_time >= MACHINE_SECONDS:
				stage = Stage.DECIDE
				stage_time = 0.0
				if not auto and not ordered:
					command = pilot_proposal()


func _begin_transform() -> void:
	stage = Stage.TRANSFORM
	stage_time = 0.0
	message = ""


## Tasti e mouse della prova in corso, a ogni fotogramma (vedi WeaponTest.step).
func feed_test(delta: float, move := Vector2.ZERO, pointer := Vector2.INF, hold := false) -> void:
	if stage == Stage.CALIBRATE and test != null:
		test.step(delta, move, pointer, hold)


func _start_exchange() -> void:
	if cm.current_phase != CombatManager.CombatPhase.ROBOT:
		stage = Stage.OVER
		return
	stage = Stage.DECIDE
	stage_time = 0.0
	aim = 1.0
	exchange += 1
	message = ""
	broken_now = ""
	called = ""
	returned = 0
	stopped = false
	_pause = PAUSE_SECONDS
	_resting = false
	test = null
	defense = null
	blows_taken = []
	if exchange > 1:
		heat = maxi(heat - DuelData.COOLING, 0)
		for id in waits:
			waits[id] = maxi(waits[id] - 1, 0)
	if exchange == crisis_at and crisis == null:
		crisis = ConsoleCrisis.new()
		crisis.setup(_pick_crisis(), cm.lead_pilot(), _rng)
	_prepare_attack()
	ordered = false
	if auto:
		command = _auto_command()
		return
	if target not in targets():
		target = targets()[0]
	covered = _next_cover()
	command = pilot_proposal()
	# Panico: il Pilota fa di testa sua
	if crisis_active() and crisis.ignores_orders():
		command = ["maglio_perforante", "raffredda"][_rng.randi() % 2]


## Che cosa prepara il mostro: uno dei due attacchi della specie, a volte accumula energia e
## allo scambio dopo arriva quello devastante (con la testa rotta non ci riesce più).
func _prepare_attack() -> void:
	var list := DuelData.attacks_of(species())
	if auto:
		intent = _next_auto_intent()
		return
	if intent == "accumulo" and exchange > 1 and not is_broken("testa"):
		attack = { "name": StoryManager.tell(list[2][0]), "pattern": list[2][1], "power": DuelData.DEVASTATING_POWER, "big": true }
		intent = "devastante"
		return
	if exchange > 2 and intent != "devastante" and not is_broken("testa") and _rng.randf() < 0.24:
		attack = {}
		intent = "accumulo"
		return
	var i := _rng.randi() % 2
	if i == _last_attack and _rng.randf() < 0.6:
		i = 1 - i
	_last_attack = i
	attack = { "name": list[i][0], "pattern": list[i][1], "power": DuelData.ATTACK_POWER, "big": false }
	intent = "carica" if DuelData.parse(list[i][1])[0]["kind"] in ["C", "B"] else "raffica"


## Scontri automatici: solo l'animazione cambia, il conto è sempre quello medio.
func _next_auto_intent() -> String:
	if intent == "accumulo" and exchange > 1:
		return "devastante"
	var roll := _rng.randf()
	if exchange > 2 and roll < 0.15 and intent != "devastante":
		return "accumulo"
	return "carica" if roll < 0.55 else "raffica"


## Il mostro protegge più volentieri la parte appena colpita.
func _next_cover() -> String:
	var list := targets()
	if exchange < 3 or list.size() < 2 or intent == "accumulo" or _rng.randf() > SHIELD_CHANCE:
		return ""
	if target in list and last_weapon != "" and _rng.randf() < 0.65 and covered != target:
		return target
	list.erase(covered)
	return list[_rng.randi() % list.size()] if not list.is_empty() else ""


## La mossa che propone il Pilota, secondo il carattere: prudenti e analitici quella che
## rende di più per quel che si sa, gli impetuosi la Lama, i cooperativi il Raggio.
func pilot_proposal() -> String:
	if cm.pilot_choice() == "colpo_finale" and unavailable("colpo_finale") == "":
		return "colpo_finale"
	var options: Array = DuelData.BASE_WEAPONS.filter(func(w): return unavailable(w) == "")
	if options.is_empty():
		return "raffredda"
	var pilot := cm.lead_pilot()
	var wish := ""
	if pilot != null:
		match pilot.primary_trait:
			StaffData.Trait.AGGRESSIVO, StaffData.Trait.IMPULSIVO:
				wish = "lama_stellare"
			StaffData.Trait.COOPERATIVO:
				wish = "attacco_combinato"
			StaffData.Trait.SOLITARIO:
				wish = "maglio_perforante"
	if wish in options and wish != last_weapon:
		return wish
	options.sort_custom(func(a, b): return forecast(a) > forecast(b))
	return options[0]


# --- Il colpo del Robot ---

func _strike() -> void:
	var order_name := _order_for(command)
	_resting = command == "raffredda"
	if command == "ripara" and crisis_active():
		crisis.repair()
	if command == "colpo_annullato":
		order_name = "scudo_energetico"
	last_intent = intent
	var joint := order_name == "colpo_finale" and cm.is_joint_blow()
	var armoured := cm.is_armoured() and not joint
	last_result = cm.robot_strike(order_name, aim * attack_factor())
	last_result["joint"] = joint
	last_result["armoured"] = armoured
	last_result["command"] = command if not last_result.get("refused", false) else last_result["command"]
	stage_time = 0.0
	stage = Stage.STRIKE
	_dazed_before = staggered
	staggered = false
	var acted: String = last_result.get("command", command)
	if is_weapon(command):
		heat = mini(heat + heat_of(command), DuelData.HEAT_MAX)
		waits[command] = DuelData.WEAPONS[command]["wait"] + (1 if DuelData.WEAPONS[command]["wait"] > 0 else 0)
		if command not in _notes()["armi"] and command in DuelData.BASE_WEAPONS and not last_result.get("refused", false):
			_notes()["armi"].append(command)
			match _reaction(command):
				"debole":
					last_result["found"] = "PUNTO DEBOLE!"
				"resiste":
					last_result["found"] = "Resiste…"
		last_weapon = command
	elif command == "raffredda":
		heat = maxi(heat - DuelData.REST_COOLING, 0)
		var robot: RobotData = GameState.robot
		last_result["healed"] = mini(int(robot.max_hp * DuelData.REST_HEAL), robot.max_hp - robot.hp)
		robot.hp += last_result["healed"]
		last_weapon = ""
	elif command == "ripara":
		last_weapon = ""
	momentum = 0
	if cm.current_phase != CombatManager.CombatPhase.ROBOT:
		stage = Stage.OVER
		return
	if is_weapon(acted) and last_result.get("dealt", 0) > 0 and not cm.is_falling():
		_damage_part(target, last_result["dealt"])


## La parte colpita perde HP; se si rompe il mostro resta stordito e perde un attacco (non due
## volte di fila, sennò a chi gioca bene non attaccherebbe mai).
func _damage_part(id: String, dealt: int) -> void:
	var p: Dictionary = parts[id]
	if p["broken"]:
		return
	p["hp"] = maxi(p["hp"] - dealt, 0)
	if p["hp"] > 0:
		return
	p["broken"] = true
	broken_now = id
	staggered = not _dazed_before
	cm.boss["hp"] = maxi(cm.boss["hp"] - int(cm.boss["max_hp"] * BREAK_DAMAGE), 1)
	if intent == "devastante" and id == "testa":
		intent = "carica"


# --- L'attacco del mostro ---

func _boss_turn() -> void:
	stage_time = 0.0
	if cm.is_falling():
		_begin_transform()
		return
	if boost > 0:
		boost -= 1
	if staggered or intent == "accumulo" or last_result.get("grappled", false) or last_result.has("restored"):
		_close_exchange()
		if stage != Stage.OVER:
			stage = Stage.AFTER
		return
	returned = cm.reflect(attack["big"])
	if cm.attack_share() <= 0.0 and not cm.machine_works(GameData.EnergyType.MAGNETICA):
		# La macchina ha fermato il suo attacco, o glielo ha rimandato indietro: non c'è da difendersi
		stopped = returned == 0
		_pause = RETURN_SECONDS if returned > 0 else PAUSE_SECONDS
		_close_exchange()
		stage = Stage.AFTER
		return
	stage = Stage.DEFEND
	var ease_by := (DuelData.SLOW_LEGS if is_broken("gambe") else 1.0) * (1.5 if _resting else 1.0) * (DuelData.MANY_EYES if _is_team() else 1.0)
	defense = DefenseTest.create(attack["pattern"], _skill(), pressure() + _stress() / 700.0, ease_by)
	if crisis_active():
		if crisis.defense_offline("scudo"):
			defense.offline = "para"
		elif crisis.defense_offline("evasione"):
			defense.offline = "lato"
		defense.swapped = crisis.inverts_defense()


## Il giocatore si difende ("para", "giu", "su", "lato"). Ritorna l'esito di DefenseTest.press.
func defend(act: String) -> String:
	if stage != Stage.DEFEND:
		return ""
	var i := defense.next()
	var outcome := defense.press(act)
	if outcome == "sbagliata":
		_blow_lands(i)
	return outcome


## Quanto pesa ogni colpo dell'attacco sul danno totale.
func blow_power() -> float:
	var fought := FightPlan.fights_fought()
	var learning: float = DuelData.LEARNING[fought] if fought < DuelData.LEARNING.size() else 1.0
	return attack["power"] * (1.0 + DuelData.POWER_PER_LEVEL * clampi(cm.boss.get("level", 1) - 4, 0, 14)) / maxf(defense.blows.size(), 1.0) * (DuelData.WEAK_ARMS if is_broken("braccia") else 1.0) \
		* learning * long_fight_factor() * (ConsoleCrisis.BOOST_GUARD if boost > 0 else 1.0)


func _blow_lands(i: int) -> void:
	var detached := blows_taken.is_empty() and GameState.robot_archetype == GameData.RobotArchetype.MODULARE_MAGNETICO
	var taken := cm.boss_blow(blow_power() * (DuelData.DETACH if detached else 1.0))
	blows_taken.append([i, taken, stage_time, detached])
	last_result["taken"] = last_result.get("taken", 0) + taken
	momentum = 0
	if cm.current_phase != CombatManager.CombatPhase.ROBOT:
		last_result["outcome"] = "defeat"
		stage = Stage.OVER
		stage_time = 0.0


func _end_defense() -> void:
	if attack["name"] not in _notes()["colpi"]:
		_notes()["colpi"].append(attack["name"])
	momentum = clampi(defense.blows.filter(func(b): return b["result"] == "perfetta").size(), 0, MOMENTUM_MAX)
	if defense.perfect():
		heat = maxi(heat - 1, 0)
	_close_exchange()
	if stage != Stage.OVER:
		_start_exchange()


## Fine dello scambio: rigenerazione e conseguenze della crisi.
func _close_exchange() -> void:
	cm.end_exchange()
	if crisis != null and crisis.fast and not crisis.rewarded:
		crisis.rewarded = true
		boost = BOOST_EXCHANGES
	if crisis_active():
		_damage_robot(crisis.on_exchange(GameState.robot.max_hp))
	if cm.current_phase != CombatManager.CombatPhase.ROBOT:
		stage = Stage.OVER


## Danni da una crisi (surriscaldamento, vapore, infezione): non abbattono da soli il Robot.
func _damage_robot(amount: int) -> void:
	if amount > 0 and cm.current_phase == CombatManager.CombatPhase.ROBOT:
		GameState.robot.hp = maxi(GameState.robot.hp - amount, 1)


# --- Scambio automatico ---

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
				return _order_for("raffredda")
	return choice


func _resolve_auto() -> void:
	if should_fire():
		fire()
		return
	last_intent = intent
	last_right = false
	aim = 1.0
	var push := _auto_loads()
	last_result = cm.resolve_robot_turn(command, FightPlan.ORDERS[order_id]["attack"] * long_fight_factor() * push,
		FightPlan.ORDERS[order_id]["defense"] * long_fight_factor())
	returned = last_result.get("returned", 0)
	stage_time = 0.0
	stage = Stage.OVER if cm.current_phase != CombatManager.CombatPhase.ROBOT else Stage.AFTER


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
		aim = 1.0
	else:
		aim = finisher.multiplier()
	_strike()


# --- Per il simulatore ---

## Gioca lo scontro da qui alla fine come una persona di una certa bravura (0-1): sceglie
## l'arma che rende di più, ogni tanto si raffredda, e si difende.
func play_out(skill: float, max_exchanges := 60) -> void:
	auto = false
	while stage != Stage.OVER and exchange < max_exchanges:
		match stage:
			Stage.DECIDE:
				if should_fire():
					fire()
					continue
				var help := useful_load()
				if help != "":
					call_load(help)
				var best := "raffredda"
				var best_score := 0.0
				for cmd in moves():
					if unavailable(cmd) != "" or cmd in ["raffredda", "aggancio_magnetico", "salto_temporale"]:
						continue
					if cmd == "ripara":
						best = "ripara"
						break
					for id in (targets() if is_weapon(cmd) else ["corpo"]):
						var score := forecast(cmd, id) * _rng.randf_range(0.5 + skill * 0.4, 1.0)
						if score > best_score:
							best_score = score
							best = cmd
							target = id if is_weapon(cmd) else target
				if unavailable(best) == "":
					command = best
				confirm()
			Stage.CALIBRATE:
				test.play(skill, _rng)
				finish_test()
			Stage.FINISHER:
				aim = lerpf(0.8, 1.4, skill)
				_strike()
			Stage.DEFEND:
				for i in defense.play(clampf(skill + (0.18 if _resting else 0.0) + (0.1 if is_broken("gambe") else 0.0) + (0.05 if _is_team() else 0.0), 0.0, 0.97), _rng):
					_blow_lands(i)
					if stage == Stage.OVER:
						return
				_end_defense()
			_:
				step(0.5)
