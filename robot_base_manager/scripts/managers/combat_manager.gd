# combat_manager.gd - Sistema di combattimento a due fasi (Shooter + Robot)
class_name CombatManager
extends Node

enum CombatPhase { NONE, SHOOTER, TRANSITION, ROBOT, DOCKING }

var current_phase: CombatPhase = CombatPhase.NONE
var navicelle: Array[Dictionary] = []  # { pilot: StaffData, hp: int, max_hp: int, stats: Dict }
var boss: Dictionary = {}
var enemies: Array[Dictionary] = []
var _harmony_manager: HarmonyManager
# Scramble Time (GDD §2.2): Verde = iniziativa, Rossa = Robot "freddo"
var _initiative_turns := 0
## Tesi Magnetica: l'Aggancio magnetico si usa una volta per scontro
var grapple_used := false
## Tesi Quantistica: il Salto temporale si usa una volta per scontro e annulla l'ultimo colpo subito
var time_jump_used := false
## L'Arma a Chiamata è arrivata con la navicella di supporto e non si è ancora usata
var weapon_ready := false
## La navicella di supporto in volo, o {} se non è partita: { pilot, hp, max_hp, late, loads: carichi
## a bordo, breakdown, support: true }. Vedi SupportShip.
var support := {}
## Il Modulare: da dove partono i pezzi in questo scontro (SupportShip.CATAPULT, SHIP), "" se da
## nessuna parte perché la navicella è caduta e non ci sono i Tecnici per la catapulta
var launcher := ""
## Pezzi del Modulare persi con la navicella di supporto abbattuta
var pieces_sunk := 0
## Quanto si gioca di questo scontro (fasi e scontro rapido); null = tutto, come nei test
var plan: FightPlan
## Nemico dello scontro in corso (famiglia o nemesi, livello), da GameState.next_enemy
var encounter: Dictionary = {}
## Comandi dati in questo scontro: l'evoluzione darwiniana li studia (GDD §6.1)
var command_log: Dictionary = {}
## Danni che i Viaggiatori hanno portato direttamente alla base, da applicare a fine scontro
var base_hits := 0
var _enemy_attacks := 0
var _last_taken := 0
## Messaggio sullo Scramble del lancio in corso, mostrato nella Fase Shooter
var scramble_message := ""
var _cold_turns := 0
## Sortita in tempo reale
var stance := "attacca"
var sortie_time := 0.0
var sortie_auto := false          # Pilota automatico: sbarramento e scudi decisi dal computer di bordo
var barrage_cooldown := 0.0
var shield_reserve := 0.0
var last_barrage := {}            # { pos, hits, dealt, killed, time } dell'ultima salva, per l'interfaccia
## Ultima raffica, per animarla: { time, shots: [{ nav, enemy, dmg, kill }],
## hits: [{ enemy, nav, dmg, shield, phased, base }] } (indici in navicelle ed enemies)
var last_volley := {}
var _volley_timer := VOLLEY_SECONDS
var sortie_scraps := 0            # Leghe raccolte in volo dal giocatore (SortieGame)
var boss_wounded := false         # nave madre distrutta: il Boss è arrivato ferito
## Aggancio (tra Sortita e Boss): la BaseView lo fa giocare; senza, si risolve da solo
## col risultato medio. docking: moltiplicatori delle statistiche del Robot per il Boss.
var docking_enabled := false
var docking := {}
var last_command := ""            # ultimo comando eseguito contro il Boss (per il messaggio di vittoria)
var launched_cold := false        # Zona Rossa o lancio a secco: l'Aggancio è più difficile
## Assalto finale: la macchina, se è finita: { shots, power: quanto valgono i colpi, wait: scambi di
## ricarica, open: scambi con la corazza aperta, left: scambi in cui l'effetto dura }; {} se non può sparare
var machine := {}
var beyond := false               # si combatte di là dal varco
var region_ships := {}            # le navi delle regioni nell'assalto finale: { sent, back }
## La diretta TV di questo scontro (LiveShow), {} se non va in onda
var live := {}

signal phase_changed(phase: CombatPhase)
signal combat_ended(victory: bool, rewards: Dictionary)

# Comandi tattici: [moltiplicatore fuoco, moltiplicatore danno subito]
const SHOOTER_COMMANDS := {
	"attacca": [1.0, 1.0],
	"concentra_fuoco": [1.3, 1.2],
	"difendi": [0.4, 0.5],
	"copri": [0.6, 0.7],
	"ritirata": [0.0, 0.3],
}
const ROBOT_DAMAGE_SCALE := 4.0
const BOSS_ATTACK_SCALE := 0.5
const DEFENSE_SOFTCAP := 20.0  # danno × SOFTCAP / (SOFTCAP + difesa)
const FINISHER_THRESHOLD := 0.3  # Colpo Finale solo con Boss sotto il 30% HP
const WAVE_SIZE := 3  # Nemici che attaccano contemporaneamente nella Fase Shooter
# HP totali delle navicelle, divisi tra i piloti: più piloti danno più navicelle,
# non più resistenza complessiva (la Squadra a 5 non deve dominare la Sortita)
const NAVICELLE_HP_POOL := 150
const SUPPORT_AIM := 0.08               # colpi nemici diretti alla navicella di supporto, negli scontri rapidi
const SORTIE_DEFEAT_DAMAGE := 0.20       # HP massimi persi dal Robot battuto nella Sortita
## HP del Robot al lancio (i danni non riparati restano)
var _launch_hp := 0
var _departures := {}            # Pilota → secondi di ritardo, -1 se resta a terra
# Sortita in tempo reale: le regole dei turni diventano raffiche a tempo
const VOLLEY_SECONDS := 2.0    # ogni raffica: le navicelle sparano, poi rispondono i nemici in prima fila
const BARRAGE_COOLDOWN := 6.0  # Fuoco di sbarramento: ricarica in secondi
const BARRAGE_RADIUS := 0.12   # raggio della salva, in frazioni del campo di battaglia
const BARRAGE_POWER := 0.6     # danno a ogni nemico colpito, rispetto al colpo medio di una navicella
const SHIELD_RESERVE := 12.0   # secondi di scudo per tutta la flotta (Fotonica: × FOTONICA_DEFENSE)
const SHIELD_TAKEN := 0.4      # danno subito da una navicella con lo scudo alzato
const AUTO_SHIELD_HP := 0.5    # Pilota automatico: scudo alle navicelle sotto metà HP
const FORMATION_COLUMNS := 7
const FORMATION_SPACING := Vector2(0.09, 0.08)   # una salva copre un nemico e i vicini
const FORMATION_FRONT := 0.45  # altezza della prima fila nemica (0 = in alto, 1 = in basso)
const SHIP_ROW := 0.88
# Aggancio: punteggio 0-1 per statistica → moltiplicatore 1 ± DOCKING_SPAN (0,5 = neutro)
const DOCKING_SPAN := 0.15
const PRUDENT_COVER := 0.4     # sotto questa frazione di HP i Piloti prudenti chiamano lo Scudo
# Build-Up: Leghe per ricostruire un pezzo mancato, BASE + PER_LEVEL × livello nemico
# (le ricompense crescono col livello: un costo fisso mangerebbe quelle dell'Atto I)
const PIECE_ALLOYS_BASE := 2
const PIECE_ALLOYS_PER_LEVEL := 0.5
const INITIATIVE_TURNS := 1    # Zona Verde: turni della Sortita senza risposta nemica
const COLD_TURNS := 2          # Zona Rossa: turni con armi non cariche
const COLD_FIRE := 0.5         # Zona Rossa: potenza di fuoco nei turni freddi
const COLD_SHIELDS := 0.5      # Zona Rossa: navicelle partono con metà HP (scudi al 50%)
const SALVAGE_BASE := 5  # Leghe recuperate in sconfitta: BASE + PER_LEVEL × livello nemico
const SALVAGE_PER_LEVEL := 2
# Effetti di combattimento delle Tesi (GDD §1.1, colonna Bonus Robot)
const PSICOTRONICA_DAMAGE_TAKEN := 0.7   # Evasione: -30% danni subiti
const XENO_REGEN_RATIO := 0.05           # Rigenerazione: 5% HP max per turno col Boss
const FOTONICA_DEFENSE := 1.3            # Scudi: +30% Difesa
const PRISMATIC_DEFENSE := 1.4           # con gli Scudi prismatici
const QUANTISTICA_SPEED := 1.3           # Controllo del campo: +30% Velocità
const QUANTISTICA_PHASE_CHANCE := 0.25   # Sortita: Sfasamento, un colpo nemico su quattro attraversa le navicelle
const MAGNETICA_DEFLECTION := 0.7        # Sortita: il campo devia il 30% dei colpi
const RAILGUN_PER_PAIR := 0.15           # Colpo Finale: +15% per coppia N–S nella base
# Disobbedienza (GDD §4.4): Piloti poco leali possono rifiutare gli ordini offensivi
# Energia come "mana" (GDD §2.1): il lancio costa un rifornimento proporzionale alla
# potenza del Robot, i comandi speciali costano Energia a ogni uso
const REFUEL_PER_STAT := 4         # ⚡ per punto di Attacco + Difesa + Velocità
const COMMAND_ENERGY := {
	"salva_missili": 6,
	"attacco_combinato": 10,
	"lanciafiamme": 8,
	"raggio_gelante": 5,
	"aggancio_magnetico": 20,
	"salto_temporale": 20,
	"arma_a_chiamata": 30,
	"colpo_finale": 40,
}
const OFFENSIVE_SHOOTER := ["attacca", "concentra_fuoco"]
const OFFENSIVE_ROBOT := ["maglio_perforante", "attacco_combinato", "salva_missili", "lama_stellare",
	"arpione", "lanciafiamme", "trivella", "raggio_gelante", "colpo_finale"]
# Nemici (GDD §1.1, §6.1)
const VAMPIRE_NIGHT := 1.5
const VAMPIRE_DAY := 0.7
const SWARM_COUNT := 2.0
const SWARM_HP := 0.5
const DISPERSED_COUNT := 1.5
const DISPERSED_HP := 0.6
const TRAVELER_EVERY := 3          # un attacco su tre dei Viaggiatori colpisce la base
const SPECTER_STRESS := 2
const SPECTER_ARMOR := 0.5         # gli Spettri passano attraverso metà della corazza
const DEVOURER_ENERGY := 3
const FERROPHAGE_ALLOYS := 3
const ABLATIVE_ARMOR := 0.6        # danni del Maglio contro la Corazza ablativa
const PIERCING := 0.5              # efficacia residua dei comandi difensivi contro le armi perforanti
const ACID := 2                    # HP del Robot corrosi a ogni turno contro le armi acide


func set_harmony_manager(hm: HarmonyManager) -> void:
	_harmony_manager = hm


## Verifica piloti e avvia il combattimento (Req 5.1, 5.2).
## scramble_zone: zona dello Scramble Time (ScrambleTime.Zone), -1 = nessun effetto.
## pilots: chi parte e chi no (ScrambleTime.compute()["pilots"]), vuoto = partono tutti insieme.
## support_entry: la navicella di supporto (ScrambleTime.compute()["support"]), vuoto = non c'è.
func start_combat(scramble_zone: int = -1, pilots: Array = [], support_entry := {}) -> bool:
	var robot: RobotData = GameState.robot
	if robot == null:
		return false

	var required := robot.get_required_pilots()
	if robot.assigned_pilots.size() != required:
		return false
	var with_support: bool = not support_entry.is_empty() and support_entry["grounded"] == "" and SupportShip.flies()
	if count_launch_technicians() < robot.get_required_support() and not with_support:
		return false
	for pilot_id in robot.assigned_pilots:
		var pilot := _get_staff_by_id(pilot_id)
		if pilot != null and not pilot.can_pilot():
			return false
	_departures = {}
	for p: Dictionary in pilots:
		_departures[p["id"]] = -1.0 if p["grounded"] != "" else p["late"]
	if not _departures.is_empty() and _departures.values().all(func(t): return t < 0.0):
		return false

	# Il Robot parte con i danni che ha: contano contro il Boss e a fine scontro
	_launch_hp = robot.hp
	# Genera nemici con difficoltà crescente (Req 5.3)
	_generate_enemies()

	# Avvia Fase Shooter
	docking = {}
	last_command = ""
	grapple_used = false
	time_jump_used = false
	weapon_ready = false
	pieces_sunk = 0
	support = {}
	launcher = SupportShip.CATAPULT if SupportShip.is_modular() else ""
	if with_support:
		support = { "pilot": SupportShip.pilot(), "hp": SupportShip.max_hp(), "max_hp": SupportShip.max_hp(),
			"late": support_entry["late"], "loads": SupportShip.loaded(), "breakdown": TraumaManager.Breakdown.NONE, "support": true }
		if SupportShip.is_modular():
			launcher = SupportShip.SHIP
	_last_taken = 0
	# I nemici Veloci attaccano per primi: niente iniziativa
	_initiative_turns = INITIATIVE_TURNS if scramble_zone == ScrambleTime.Zone.VERDE \
		and encounter.get("family", "") != "veloci" else 0
	_cold_turns = COLD_TURNS if scramble_zone == ScrambleTime.Zone.ROSSA else 0
	launched_cold = _cold_turns > 0
	# In diretta TV: lo scontro si gioca per intero
	live = LiveShow.start() if LiveShow.is_chosen() else {}
	if LiveShow.is_on_air(live) and plan != null and plan.quick:
		plan.play_in_full()
	_start_shooter_phase()
	return true


## Energia per il rifornimento al lancio.
static func refuel_cost() -> int:
	var robot: RobotData = GameState.robot
	if robot == null:
		return 0
	return REFUEL_PER_STAT * (robot.attacco + robot.difesa + robot.velocita)


## Paga il rifornimento. Se l'Energia non basta la consuma tutta e ritorna false:
## il Robot parte a secco, freddo come in Zona Rossa.
static func pay_refuel() -> bool:
	var cost := refuel_cost()
	var paid: bool = GameState.resources["energia"] >= cost
	GameState.resources["energia"] = GameState.resources["energia"] - cost if paid else 0
	GameState.resources_changed.emit()
	return paid


func _pay_command(command: String) -> void:
	if COMMAND_ENERGY.has(command):
		GameState.resources["energia"] -= COMMAND_ENERGY[command]
		GameState.resources_changed.emit()


## Vero se c'è abbastanza Energia per il comando (quelli normali sono gratis).
static func can_afford_command(command: String) -> bool:
	return GameState.resources["energia"] >= COMMAND_ENERGY.get(command, 0)


## La navicella di supporto è in volo?
func support_flying() -> bool:
	return not support.is_empty() and support["hp"] > 0


## Tutte le navicelle partite, anche quella di supporto: per ferite, traumi ed esperienza.
func all_ships() -> Array:
	return navicelle + ([support] if not support.is_empty() else [])


## Un colpo alla navicella di supporto. Se cade si perde quello che porta: i carichi, e i pezzi del
## Modulare, che allora lancia la catapulta (se ci sono i Tecnici). Ritorna i danni.
func hit_support(damage: int) -> int:
	if not support_flying():
		return 0
	var taken := mini(damage, support["hp"])
	support["hp"] -= taken
	if support["hp"] > 0:
		return taken
	for id: String in support["loads"]:
		SupportShip.spend(id)
	support["lost_loads"] = support["loads"]
	support["loads"] = []
	if launcher == SupportShip.SHIP:
		pieces_sunk = BuildUpGame.PIECES.size()
		launcher = SupportShip.CATAPULT if SupportShip.has_catapult() else ""
	return taken


## La navicella porta un carico al Robot. Ritorna {} se non si può, se no { id, healed }. Il calore
## e le ricariche delle armi li tiene BossDuel, che ci pensa da sé.
func call_load(id: String) -> Dictionary:
	if current_phase != CombatPhase.ROBOT or not support_flying() or id not in support["loads"]:
		return {}
	support["loads"].erase(id)
	SupportShip.spend(id)
	var result := { "id": id, "healed": 0 }
	match id:
		"piastre":
			var robot: RobotData = GameState.robot
			result["healed"] = mini(int(robot.max_hp * SupportShip.PLATES_HEAL), robot.max_hp - robot.hp)
			robot.hp += result["healed"]
		"arma":
			weapon_ready = true
	return result


## Tecnici Hangar assegnati a un Hangar: lanciano i componenti del Modulare Magnetico.
static func count_launch_technicians() -> int:
	var count := 0
	for s in GameState.staff:
		if s.role != StaffData.Role.TECNICO_HANGAR or s.assigned_room_id == -1:
			continue
		var room: RoomData = GameState.base_graph.nodes.get(s.assigned_room_id)
		if LaunchBays.launches_pieces(room):
			count += 1
	return count


## Bonus degli scudi della Fotonica (Difesa e riserva di scudo nella Sortita).
static func fotonica_defense() -> float:
	return PRISMATIC_DEFENSE if ResearchManager.has("scudi_prismatici") else FOTONICA_DEFENSE


## Statistica del Robot in combattimento, con i bonus della Tesi.
func get_combat_stat(stat_name: String) -> float:
	var robot: RobotData = GameState.robot
	var value: float = robot.get(stat_name) * docking.get(stat_name, 1.0)
	match [GameState.energy_type, stat_name]:
		[GameData.EnergyType.FOTONICA, "difesa"]:
			value *= fotonica_defense()
		[GameData.EnergyType.QUANTISTICA, "velocita"]:
			value *= QUANTISTICA_SPEED
	return value


## Moltiplicatore dei danni subiti dal Robot e dalle navicelle (Psicotronica: evasione).
func _damage_taken_multiplier() -> float:
	return PSICOTRONICA_DAMAGE_TAKEN if GameState.energy_type == GameData.EnergyType.PSICOTRONICA else 1.0


## Genera nemici con difficoltà crescente basata su combat_count (Req 5.3).
func _generate_enemies() -> void:
	var level := EnemyManager.current_level()
	enemies.clear()
	command_log = {}
	base_hits = 0
	_enemy_attacks = 0

	# Nemico pianificato (rapporto d'intelligence); senza piano, nemici generici
	encounter = GameState.next_enemy.duplicate() if not GameState.next_enemy.is_empty() \
		else { "family": "", "name": "Nemici", "nemesis": false, "ability": "", "level": level }
	var final := StoryManager.fight() == StoryManager.Fight.FINAL
	if final:      # l'Imperatore non è di nessuna famiglia
		encounter.merge({ "family": "", "name": "Invasori", "nemesis": false, "ability": "" }, true)
	beyond = final and FinalAssault.we_go()
	region_ships = {}
	machine = { "shots": FinalAssault.shots(), "power": FinalAssault.power(), "wait": 0, "open": 0, "left": 0 } \
		if final and FinalAssault.can_fire() else {}
	var mods := EnemyManager.family_mods(encounter)
	var ability: String = encounter["ability"]
	# Vampiri d'Ombra: forti al buio, deboli alla luce
	var strength: float = StoryData.ACT_STRENGTH.get(StoryManager.act(), 1.0)
	if ability == "vampiri":
		strength *= VAMPIRE_DAY if GameState.is_daytime() else VAMPIRE_NIGHT
	# Trama: gara con il Black Robot, duello, assalto finale
	var boss_hp_mult := 1.0
	var boss_attack_mult := 1.0
	match StoryManager.fight():
		StoryManager.Fight.RACE:
			strength *= StoryData.RACE_STRENGTH
		StoryManager.Fight.DUEL:
			encounter["name"] = StoryManager.black_robot()
			boss_hp_mult = StoryData.DUEL_HP
			boss_attack_mult = StoryData.DUEL_ATTACK
		StoryManager.Fight.GENERAL:
			boss_hp_mult = StoryData.GENERAL_HP
			boss_attack_mult = StoryData.GENERAL_ATTACK
		StoryManager.Fight.FINAL:
			level += StoryData.FINAL_LEVEL_BONUS
			var hard := StoryManager.final_strength(GameState.story.get("rival", "") == "betrayed")
			boss_hp_mult = AssaultData.FIRST_HP * hard
			boss_attack_mult = AssaultData.FIRST_ATTACK * hard * AssaultData.ROBOT_ATTACK.get(GameState.robot_archetype, 1.0)
	encounter["level"] = level
	# Aspetto del Boss: specie e livrea restano le stesse per tutto lo scontro
	encounter["species"] = EnemyManager.species(encounter)
	encounter["place"] = WorldManager.landscape(WorldManager.defending())
	if StoryManager.fight() == StoryManager.Fight.DUEL:
		encounter["species"] = ["robot_nero", StoryManager.black_robot()]
	elif StoryManager.fight() == StoryManager.Fight.FINAL:
		encounter["species"] = EnemyData.FINAL_SPECIES
	encounter["coat"] = FightPlan.fights_fought() % EnemyData.COATS
	encounter["fresh"] = EnemyManager.is_new(encounter.get("family", ""))      # la prima volta si spiega che cosa cambia
	encounter["ready_for"] = GameState.tv["ready_for"]      # ha visto l'ultima diretta
	GameState.bestiary.get_or_add(encounter["species"][0], { "armi": [], "colpi": [] })      # adesso lo si è visto

	# Crescita lenta per livello: il Robot migliora di ~+1 stat ogni uno-due scontri,
	# quindi i nemici devono crescere in proporzione (~8% per livello)
	# Nemici normali: 2 + livello (3 al primo scontro). Il numero porta già la
	# difficoltà, quindi le stat del singolo nemico crescono poco.
	var count := float(2 + level)
	var hp_mult: float = mods["hp"] * strength
	if ability == "sciame":
		count *= SWARM_COUNT
		hp_mult *= SWARM_HP
	if EnemyManager.has_adaptation("formazioni_disperse"):
		count *= DISPERSED_COUNT
		hp_mult *= DISPERSED_HP
	for i in range(int(ceil(count))):
		var hp := maxi(1, int((26 + 2 * level) * hp_mult))
		enemies.append({
			"hp": hp,
			"max_hp": hp,
			"attack": int((7 + level / 2) * strength),
			"defense": int((4 + level / 2) * mods["defense"]),
			"is_boss": false,
			"level": level
		})

	# Formazione: la prima fila (i primi della lista) è la più vicina alle navicelle
	for i in enemies.size():
		var spread := 1.25 if EnemyManager.has_adaptation("formazioni_disperse") else 1.0
		var columns := mini(enemies.size(), FORMATION_COLUMNS)
		enemies[i]["home"] = Vector2(0.5 + (i % FORMATION_COLUMNS - (columns - 1) / 2.0) * FORMATION_SPACING.x * spread,
			FORMATION_FRONT - (i / FORMATION_COLUMNS) * FORMATION_SPACING.y * spread)

	# Boss nemico per Fase Robot
	var boss_hp := int((140 + 12 * level) * mods["hp"] * strength * boss_hp_mult)
	boss = {
		"hp": boss_hp,
		"max_hp": boss_hp,
		"attack": int((23 + (3 * level) / 2) * strength * boss_attack_mult),
		"defense": int((13 + level) * mods["defense"]),
		"is_boss": true,
		"level": level
	}
	if final:
		boss["form"] = 1


## Avvia la Fase Shooter: separa il Robot in Navicelle (Req 5.4, 5.5).
func _start_shooter_phase() -> void:
	current_phase = CombatPhase.SHOOTER
	navicelle.clear()

	var robot: RobotData = GameState.robot
	var nav_hp := NAVICELLE_HP_POOL / maxi(robot.get_required_pilots(), 1)
	for pilot_id in robot.assigned_pilots:
		var pilot: StaffData = _get_staff_by_id(pilot_id)
		# Chi ha il pozzo di lancio crollato, o l'hangar al buio, resta a terra: il Robot si forma senza
		if pilot == null or _departures.get(pilot_id, 0.0) < 0.0:
			continue
		navicelle.append({
			"pilot": pilot,
			"slot": robot.assigned_pilots.find(pilot_id),      # quale navicella è: livrea e arma
			"late": _departures.get(pilot_id, 0.0),
			"hp": int(nav_hp * COLD_SHIELDS) if _cold_turns > 0 else nav_hp,
			"max_hp": nav_hp,
			"stats": pilot.stats.duplicate(),
			"breakdown": TraumaManager.Breakdown.NONE,
			"shield": false,
		})
	for i in navicelle.size():
		navicelle[i]["pos"] = Vector2((i + 0.5) / navicelle.size(), SHIP_ROW)
	stance = "attacca"
	sortie_time = 0.0
	barrage_cooldown = 0.0
	last_barrage = {}
	last_volley = {}
	sortie_scraps = 0
	boss_wounded = false
	_volley_timer = VOLLEY_SECONDS
	shield_reserve = SHIELD_RESERVE * (fotonica_defense() if GameState.energy_type == GameData.EnergyType.FOTONICA else 1.0)

	phase_changed.emit(CombatPhase.SHOOTER)


## Impartisce un comando tattico a un pilota (Req 5.6, 5.7, 5.8).
## Modificatori: +20% se compatibile col Carattere, -30% se incompatibile con Diverbio.
## Armonia: +15% se > 75, -20% se < 25.
func issue_tactical_command(pilot: StaffData, command: String) -> Dictionary:
	var base_effectiveness := 1.0

	# Modificatore Carattere (Req 5.23, 5.24)
	base_effectiveness += _get_trait_command_modifier(pilot, command)

	# Modificatore Armonia (Req 5.25, 5.26)
	base_effectiveness += _get_harmony_command_modifier()

	# Stanchezza e Stress del Pilota (GDD §4.1)
	base_effectiveness -= 1.0 - pilot.get_efficiency()

	# Coordinamento tra navicelle: affinità dell'equipaggio (GDD §4.2), ±20%
	base_effectiveness += (crew_affinity() - RelationsManager.DEFAULT) / 250.0

	# Tecnologia Neurostimolanti
	if ResearchManager.has("neurostimolanti"):
		base_effectiveness += 0.1

	# Modificatore Tipo Energia al danno (Req 5.21, 5.22)
	var energy_mod := _get_energy_combat_modifier()

	return {
		"effectiveness": base_effectiveness,
		"energy_modifier": energy_mod,
		"command": command
	}


## Fine della Sortita: l'Aggancio, da giocare o risolto subito col risultato medio.
func _end_sortie() -> void:
	# Primo scontro della partita: è solo un'avanguardia, senza Boss
	if plan != null and not plan.boss:
		_end_combat(true)
		return
	LiveShow.on_sortie(live, _survival_ratio())
	current_phase = CombatPhase.DOCKING
	if SupportShip.is_modular() and launcher == "":      # niente da lanciare, e nessuno che lanci
		finish_docking({ "attacco": 0.0, "difesa": 0.0, "velocita": 0.0, "lost_pieces": 0 })
	elif docking_enabled:
		phase_changed.emit(CombatPhase.DOCKING)
	else:
		finish_docking(auto_docking_result(launcher, SupportShip.is_far()))


## Risultato medio dell'Aggancio (risoluzione automatica): statistiche invariate; il
## Modulare perde un braccio e una gamba su quattro pezzi. Con la catapulta e un attacco lontano ne
## perde tre; dalla navicella di supporto uno solo.
static func auto_docking_result(from := SupportShip.CATAPULT, far := false) -> Dictionary:
	if not SupportShip.is_modular():
		return { "attacco": 0.5, "difesa": 0.5, "velocita": 0.5, "lost_pieces": 0, "auto": true }
	if from == SupportShip.SHIP:
		return { "attacco": 0.65, "difesa": 0.6, "velocita": 0.6, "lost_pieces": 1, "auto": true }
	return { "attacco": 0.4, "difesa": 0.35, "velocita": 0.35, "lost_pieces": 3, "auto": true } if far \
		else { "attacco": 0.5, "difesa": 0.5, "velocita": 0.5, "lost_pieces": 2, "auto": true }


## Chiude l'Aggancio: punteggi 0-1 per statistica → moltiplicatori per la fase Boss
## (0,5 = invariata, 1 = +DOCKING_SPAN, 0 = −DOCKING_SPAN); i pezzi mancati costano Leghe.
func finish_docking(result: Dictionary) -> bool:
	if current_phase != CombatPhase.DOCKING:
		return false
	docking = docking_multipliers(result)
	LiveShow.on_docking(live, (result.get("attacco", 0.5) + result.get("difesa", 0.5) + result.get("velocita", 0.5)) / 3.0)
	var lost: int = result.get("lost_pieces", 0) + pieces_sunk
	var cost := mini(lost * piece_cost(), GameState.resources["leghe"])
	GameState.resources["leghe"] -= cost
	docking["lost_pieces"] = lost
	docking["cost"] = cost
	docking["auto"] = result.get("auto", false)
	_transition_to_robot()
	return true


## Leghe per ricostruire un pezzo perso nel Build-Up, al livello del nemico in corso.
func piece_cost() -> int:
	return PIECE_ALLOYS_BASE + int(PIECE_ALLOYS_PER_LEVEL * encounter.get("level", 1))


## Moltiplicatori delle statistiche per un risultato dell'Aggancio (0,5 = invariata).
static func docking_multipliers(result: Dictionary) -> Dictionary:
	var mults := {}
	for stat in ["attacco", "difesa", "velocita"]:
		mults[stat] = 1.0 + DOCKING_SPAN * (2.0 * clampf(result.get(stat, 0.5), 0.0, 1.0) - 1.0)
	return mults


## Effetto dell'Aggancio, per la console della fase Boss.
func docking_text() -> String:
	if docking.is_empty():
		return ""
	var text := "Aggancio%s: ATK ×%.2f · DEF ×%.2f · VEL ×%.2f" % [" automatico" if docking.get("auto", false) else "",
		docking["attacco"], docking["difesa"], docking["velocita"]]
	if launcher == "" and SupportShip.is_modular():
		text = "Senza braccia né gambe: ATK ×%.2f · DEF ×%.2f · VEL ×%.2f" % [docking["attacco"], docking["difesa"], docking["velocita"]]
	if docking.get("lost_pieces", 0) > 0:
		text += " · %d pezzi persi (−%d Leghe)" % [docking["lost_pieces"], docking["cost"]]
	return text


## Transizione alla Fase Robot: assembla il Robot con stats ridotte (Req 5.10, 5.11).
func _transition_to_robot() -> void:
	current_phase = CombatPhase.TRANSITION

	# Stats ridotte proporzionalmente alle navicelle perse (Req 5.11); un Robot
	# partito danneggiato si assembla con gli HP che aveva
	var robot: RobotData = GameState.robot
	robot.hp = maxi(int(_launch_hp * _survival_ratio()), 1)

	current_phase = CombatPhase.ROBOT
	phase_changed.emit(CombatPhase.ROBOT)


## Impartisce un comando Robot (Req 5.13-5.16).
func issue_robot_command(command: String) -> Dictionary:
	var attacco := get_combat_stat("attacco")
	var difesa := get_combat_stat("difesa")
	var velocita := get_combat_stat("velocita")
	var damage := 0
	var defense_bonus := 0

	match command:
		"maglio_perforante":
			damage = int(attacco * 2)
		"scudo_energetico":
			defense_bonus = int(difesa * 2)
		"attacco_combinato":
			# Mossa combinata: rende di più con un equipaggio affiatato (0,75×–1,25×)
			damage = int((attacco + velocita) * (0.75 + crew_affinity() / 200.0))
		"manovra_evasiva":
			defense_bonus = int(velocita * 2)
		"salva_missili":
			damage = int(velocita * 2.1)
		"lama_stellare":
			damage = int(attacco * 1.3 + difesa * 0.8)
		"arpione":
			damage = int(attacco * 1.1 + velocita * 0.9)
		"lanciafiamme":
			damage = int(attacco * 1.2 + difesa * 0.9)
		"trivella":
			damage = int(attacco * 1.1 + difesa)
		"raggio_gelante":
			damage = int(velocita * 1.1 + difesa * 0.9)
		"arma_a_chiamata":
			# L'arma gigante portata dalla navicella di supporto
			damage = int((attacco + difesa) * 3)
		"colpo_finale":
			# Tesi Magnetica: il Colpo Finale è un Railgun, più forte con più coppie N–S
			var railgun := 1.0 + RAILGUN_PER_PAIR * MagneticManager.opposite_pairs()
			damage = int((attacco + difesa + velocita) * 2 * railgun)

	# Applica modificatore Tipo Energia
	var energy_mod := _get_energy_combat_modifier()
	damage = int(damage * (1.0 + energy_mod))

	return {
		"command": command,
		"damage": damage,
		"defense_bonus": defense_bonus
	}


## Termina il combattimento (Req 5.17, 5.18, 5.19).
func _end_combat(victory: bool) -> void:
	if victory and last_command == "colpo_finale":
		LiveShow.on_finale(live)
	var rewards := {}
	var enemy_level: int = boss.get("level", 1)

	if victory:
		rewards = _calculate_rewards(enemy_level)
		GameState.resources["leghe"] += rewards.get("leghe", 0)
		GameState.resources["dati"] += rewards.get("dati", 0)
		GameState.resources["fondi"] += rewards.get("fondi", 0)
	else:
		var repair_cost := _calculate_repair_cost(
			"robot" if current_phase == CombatPhase.ROBOT else "shooter"
		)
		# Rottami recuperati: anche una sconfitta frutta qualche Lega
		var salvage := SALVAGE_BASE + SALVAGE_PER_LEVEL * enemy_level
		GameState.resources["leghe"] += salvage
		rewards = { "repair_cost": repair_cost, "leghe": salvage }

	# Il Robot rientra in Hangar con i danni subiti: si ripara in Officina.
	# Battuto nella Sortita perde SORTIE_DEFEAT_DAMAGE degli HP massimi; non scende
	# mai sotto il relitto recuperabile.
	if sortie_scraps > 0:      # rottami raccolti in volo: restano comunque
		GameState.resources["leghe"] += sortie_scraps
		rewards["leghe"] = rewards.get("leghe", 0) + sortie_scraps
		rewards["raccolte"] = sortie_scraps
	var robot: RobotData = GameState.robot
	if current_phase != CombatPhase.ROBOT:
		robot.hp = _launch_hp - (int(robot.max_hp * SORTIE_DEFEAT_DAMAGE) if not victory else 0)
	robot.hp = clampi(robot.hp, int(robot.max_hp * RobotData.WRECK_RATIO), robot.max_hp)
	rewards["robot_hp"] = robot.hp

	# Il livello nemico avanza solo con le vittorie: dopo una sconfitta
	# si riaffronta lo stesso livello invece di uno più forte
	if victory:
		GameState.combat_count += 1
	# Evoluzione darwiniana: il nemico studia le tattiche e si prepara al prossimo scontro
	EnemyManager.record_combat(command_log)
	EnemyManager.plan_next()
	current_phase = CombatPhase.NONE
	combat_ended.emit(victory, rewards)
	phase_changed.emit(CombatPhase.NONE)


## Calcola ricompense vittoria: (10+5×L) Leghe, (5+3×L) Dati (Req 5.17),
## (15+5×L) Fondi di premio dai governi (GDD §2.1).
## Il tutto per FIGHT_WEIGHT: gli scontri sono la metà di prima.
func _calculate_rewards(enemy_level: int) -> Dictionary:
	return {
		"leghe": (10 + 5 * enemy_level) * StoryData.FIGHT_WEIGHT,
		"dati": (5 + 3 * enemy_level) * StoryData.FIGHT_WEIGHT,
		"fondi": (15 + 5 * enemy_level) * StoryData.FIGHT_WEIGHT
	}


## Calcola costo riparazione sconfitta (Req 5.18, 5.19).
## Fase_Robot: 30% HP max. Fase_Shooter: 20% HP max.
func _calculate_repair_cost(phase: String) -> int:
	var robot: RobotData = GameState.robot
	if robot == null:
		return 0
	if phase == "robot":
		return int(robot.max_hp * 0.30)
	else:  # shooter
		return int(robot.max_hp * 0.20)


## Modificatore Carattere per comandi tattici (Req 5.23, 5.24).
func _get_trait_command_modifier(pilot: StaffData, command: String) -> float:
	# Comandi aggressivi compatibili con AGGRESSIVO/IMPULSIVO
	var aggressive_commands := ["attacca", "concentra_fuoco"]
	# Comandi difensivi compatibili con PRUDENTE/ANALITICO
	var defensive_commands := ["difendi", "copri", "ritirata"]

	var traits := [pilot.primary_trait, pilot.secondary_trait]

	for trait_val in traits:
		if command in aggressive_commands:
			if trait_val == StaffData.Trait.AGGRESSIVO or trait_val == StaffData.Trait.IMPULSIVO:
				return 0.20
			if trait_val == StaffData.Trait.PRUDENTE or trait_val == StaffData.Trait.ANALITICO:
				return -0.30
		elif command in defensive_commands:
			if trait_val == StaffData.Trait.PRUDENTE or trait_val == StaffData.Trait.ANALITICO:
				return 0.20
			if trait_val == StaffData.Trait.AGGRESSIVO or trait_val == StaffData.Trait.IMPULSIVO:
				return -0.30

	return 0.0


## Modificatore Armonia per comandi (Req 5.25, 5.26).
func _get_harmony_command_modifier() -> float:
	var armonia: int = GameState.armonia
	if armonia > 75:
		return 0.15
	elif armonia < 25:
		return -0.20
	return 0.0


## Modificatore Tesi per danno combattimento: Nucleare (DPS) +25%.
func _get_energy_combat_modifier() -> float:
	return 0.25 if GameState.energy_type == GameData.EnergyType.NUCLEARE else 0.0


## Restituisce le statistiche del Robot ridotte per navicelle perse (Req 5.11).
func get_reduced_robot_stats() -> Dictionary:
	var robot: RobotData = GameState.robot
	if robot == null:
		return {}

	var ratio := _survival_ratio()
	return {
		"attacco": int(robot.attacco * ratio),
		"difesa": int(robot.difesa * ratio),
		"velocita": int(robot.velocita * ratio),
		"hp": int(robot.max_hp * ratio)
	}


## Risolve un turno della Fase Shooter: le navicelle eseguono il comando, poi i nemici rispondono.
## Ritorna { dealt, taken, outcome } con outcome "continue" | "robot_phase" | "defeat".
func resolve_shooter_turn(command: String) -> Dictionary:
	if current_phase != CombatPhase.SHOOTER or not SHOOTER_COMMANDS.has(command):
		return {}
	stance = command
	return _volley()


## È in volo con gli altri: non abbattuta, e già arrivata (LaunchBays: il pozzo rovinato fa ritardare).
func _in_field(nav: Dictionary) -> bool:
	return nav["hp"] > 0 and nav.get("late", 0.0) <= sortie_time


## Una raffica della Sortita con l'assetto corrente: sparano le navicelle, poi i
## primi WAVE_SIZE nemici. Ritorna lo stesso risultato di resolve_shooter_turn.
func _volley() -> Dictionary:
	var command := stance
	_log_command(command)
	var fire_mult: float = SHOOTER_COMMANDS[command][0]
	var hit_mult: float = SHOOTER_COMMANDS[command][1]
	# Armi perforanti: i comandi difensivi proteggono la metà
	if hit_mult < 1.0 and EnemyManager.has_adaptation("perforanti"):
		hit_mult = 1.0 - (1.0 - hit_mult) * PIERCING
	var dodge: float = EnemyManager.family_mods(encounter)["dodge"]
	var alive := navicelle.filter(_in_field)
	# La potenza di fuoco totale non dipende dal numero di navicelle dell'archetipo, ma chi è rimasto
	# a terra o deve ancora arrivare manca
	var away := GameState.robot.get_required_pilots() - navicelle.filter(func(n): return n["hp"] <= 0 or _in_field(n)).size()
	var fleet_share := 3.0 / maxf(alive.size() + maxi(away, 0), 1.0)
	# Le navicelle sono parti del Robot: ne ereditano attacco e difesa,
	# così i potenziamenti del Robot contano anche in questa fase
	var dealt := 0
	var taken := 0
	# Zona Rossa: armi non ancora cariche nei primi turni
	if _cold_turns > 0:
		fire_mult *= COLD_FIRE

	# Piloti traumatizzati: a ogni turno possono crollare (Berserk o Catatonia)
	var breakdowns := TraumaManager.check_breakdowns(navicelle)
	var refused: Array = []
	var shots: Array = []
	var hits: Array = []
	for nav in alive:
		var pilot: StaffData = nav["pilot"]
		var cmd := issue_tactical_command(pilot, command)
		nav["effectiveness"] = cmd["effectiveness"]
		var breakdown: int = nav.get("breakdown", TraumaManager.Breakdown.NONE)
		# Catatonia: la navicella è bloccata e non agisce
		if breakdown == TraumaManager.Breakdown.CATATONIA:
			nav["refused"] = false
			continue
		var nav_fire := fire_mult
		if breakdown == TraumaManager.Breakdown.BERSERK:
			# Berserk: ignora l'ordine e attacca sempre, più forte del normale
			nav["refused"] = false
			nav_fire = SHOOTER_COMMANDS["attacca"][0] * TraumaManager.BERSERK_DAMAGE
		else:
			# Disobbedienza: il Pilota non attacca e si mette in difesa
			nav["refused"] = command in OFFENSIVE_SHOOTER and _refuses(pilot.disobedience_chance())
			if nav["refused"]:
				refused.append(pilot.name)
				continue
		var target := _first_alive_enemy()
		if target.is_empty() or nav_fire == 0.0:
			continue
		var power: float = (pilot.stats.get("attacco", 0) + pilot.stats.get("tecnica", 0) + get_combat_stat("attacco")) \
			* nav_fire * cmd["effectiveness"] * (1.0 + cmd["energy_modifier"]) * fleet_share \
			* (1.2 if ResearchManager.has("lanciarazzi") else 1.0)
		var dmg := maxi(1, int((power - target["defense"] * 0.5) * dodge))
		target["hp"] = maxi(target["hp"] - dmg, 0)
		dealt += dmg
		shots.append({ "nav": navicelle.find(nav), "enemy": enemies.find(target), "dmg": dmg, "kill": target["hp"] <= 0 })

	# Risposta nemica a ondate: solo i primi WAVE_SIZE nemici vivi sparano,
	# così la difficoltà cresce col numero di nemici in modo lineare e non quadratico
	# Zona Verde: con l'iniziativa i nemici non rispondono al primo turno
	var phased := 0
	var attackers := WAVE_SIZE if _initiative_turns > 0 else 0
	for enemy in enemies:
		if enemy["hp"] <= 0:
			continue
		if attackers >= WAVE_SIZE:
			break
		attackers += 1
		var targets := navicelle.filter(_in_field)
		if targets.is_empty():
			break
		# Ogni tanto mirano alla navicella di supporto, che vola dietro e non spara
		if support_flying() and _in_field(support) and randf() < SUPPORT_AIM:
			var cover: float = support["pilot"].stats.get("difesa", 0) + get_combat_stat("difesa") / 2
			taken += hit_support(maxi(1, int((enemy["attack"] - cover / 2.0) * hit_mult * _damage_taken_multiplier())))
			continue
		var nav: Dictionary = targets[randi() % targets.size()]
		var pilot: StaffData = nav["pilot"]
		var eff: float = maxf(nav.get("effectiveness", 1.0), 0.2)
		var armor: float = pilot.stats.get("difesa", 0) + get_combat_stat("difesa") / 2
		# Spettri: attaccano la mente, passano attraverso metà della corazza
		if encounter.get("ability", "") == "spettri":
			armor *= SPECTER_ARMOR
		var deflection := MAGNETICA_DEFLECTION if MagneticManager.is_active() else 1.0
		var nav_hit: float = SHOOTER_COMMANDS["difendi"][1] if nav.get("refused", false) else hit_mult
		# Berserk: non si difende e incassa di più
		if nav.get("breakdown", TraumaManager.Breakdown.NONE) == TraumaManager.Breakdown.BERSERK:
			nav_hit = SHOOTER_COMMANDS["attacca"][1] * TraumaManager.BERSERK_DAMAGE
		# Sfasamento (Quantistica): il colpo attraversa la navicella senza danni
		if GameState.energy_type == GameData.EnergyType.QUANTISTICA and randf() < QUANTISTICA_PHASE_CHANCE:
			phased += 1
			hits.append({ "enemy": enemies.find(enemy), "nav": navicelle.find(nav), "phased": true })
			continue
		var shield := SHIELD_TAKEN if nav.get("shield", false) else 1.0
		var dmg := maxi(1, int((enemy["attack"] - armor) * nav_hit / eff * _damage_taken_multiplier() * deflection * shield))
		# Viaggiatori: un attacco su tre si teletrasporta oltre le difese e colpisce la base
		if _enemy_hit(dmg, [pilot]):
			hits.append({ "enemy": enemies.find(enemy), "nav": navicelle.find(nav), "base": true })
			continue
		nav["hp"] = maxi(nav["hp"] - dmg, 0)
		taken += dmg
		hits.append({ "enemy": enemies.find(enemy), "nav": navicelle.find(nav), "dmg": dmg,
			"shield": nav.get("shield", false) })

	last_volley = { "time": sortie_time, "shots": shots, "hits": hits }
	_regenerate_enemies()
	var result := { "dealt": dealt, "taken": taken, "outcome": "continue",
		"initiative": _initiative_turns > 0, "cold": _cold_turns > 0, "refused": refused,
		"breakdowns": breakdowns, "phased": phased }
	_initiative_turns = maxi(_initiative_turns - 1, 0)
	_cold_turns = maxi(_cold_turns - 1, 0)
	if _first_alive_enemy().is_empty():
		_end_sortie()
		result["outcome"] = "robot_phase"
	elif navicelle.all(func(n): return n["hp"] <= 0):
		_end_combat(false)
		result["outcome"] = "defeat"
	return result


## Risolve un turno della Fase Robot: il Robot esegue il comando, poi il Boss contrattacca.
## Ritorna { command, dealt, taken, outcome } con outcome
## "continue" | "victory" | "defeat" | "finisher_locked".
## aim: moltiplicatore sul danno inflitto (calibrazione, difesa del Boss, crisi);
## guard: moltiplicatore sul danno subito (difesa scelta e colpo del Boss); 0 = il Boss non colpisce.
func resolve_robot_turn(command: String, aim: float = 1.0, guard: float = 1.0) -> Dictionary:
	var result := robot_strike(command, aim)
	if result.is_empty() or result["outcome"] != "continue" or result.get("grappled", false) or result.has("restored") or result.has("transformed"):
		return result
	result["returned"] = reflect(false)
	result["taken"] = boss_blow(guard)
	if current_phase == CombatPhase.ROBOT:
		result.merge(end_exchange(), true)
	else:
		result["outcome"] = "defeat"
	return result


## Comando in corso, per il contrattacco del Boss: { command, damage, defense_bonus }
var _strike := {}
var _rage := 1.0


## Prima metà dello scambio: il colpo del Robot, senza la risposta del Boss.
func robot_strike(command: String, aim: float = 1.0) -> Dictionary:
	if current_phase != CombatPhase.ROBOT:
		return {}
	if is_falling():      # chi non guarda la scena (test, simulatore) lo trova già trasformato
		transform()
	_log_command(command)

	# Piloti traumatizzati: un Berserk a bordo ignora gli ordini e attacca sempre
	var breakdowns := TraumaManager.check_breakdowns(navicelle)
	var berserk := _berserk_aboard()
	if berserk and (command not in OFFENSIVE_ROBOT
			or (command == "colpo_finale" and float(boss["hp"]) / boss["max_hp"] > FINISHER_THRESHOLD)):
		command = "maglio_perforante"

	if command == "colpo_finale" and float(boss["hp"]) / boss["max_hp"] > FINISHER_THRESHOLD:
		return { "command": command, "dealt": 0, "taken": 0, "outcome": "finisher_locked" }
	if not can_afford_command(command):
		return { "command": command, "dealt": 0, "taken": 0, "outcome": "no_energy" }
	if command == "aggancio_magnetico" and (grapple_used or not MagneticManager.is_active()):
		return { "command": command, "dealt": 0, "taken": 0, "outcome": "grapple_unavailable" }
	if command == "salto_temporale":
		var jump := _time_jump()
		if jump["outcome"] == "continue":
			_pay_command(command)
		return jump
	if command == "arma_a_chiamata":
		if not weapon_ready:
			return { "command": command, "dealt": 0, "taken": 0, "outcome": "weapon_unavailable" }

	# Disobbedienza: l'equipaggio poco leale può rifiutare l'attacco e difendersi
	var refused := not berserk and command in OFFENSIVE_ROBOT and _refuses(_crew_disobedience())
	var rage := TraumaManager.BERSERK_DAMAGE if berserk else 1.0
	if refused:
		command = "scudo_energetico"
	# I comandi speciali si pagano solo se eseguiti (non quando l'equipaggio rifiuta)
	_pay_command(command)
	if command == "arma_a_chiamata":
		weapon_ready = false
	last_command = command
	var cmd := issue_robot_command(command)
	_strike = cmd
	_rage = rage
	var dealt := 0
	# Psicotronica, sincronia neurale: colpo critico più probabile con piloti sereni
	var critical: bool = cmd["damage"] > 0 and PsychicManager.is_active() \
		and randf() < PsychicManager.crit_chance(_crew_stress())
	if cmd["damage"] > 0:
		dealt = _damage_to_boss(cmd, aim * rage * (PsychicManager.CRIT_MULTIPLIER if critical else 1.0))
		boss["hp"] = maxi(boss["hp"] - dealt, 0)

	var result := { "command": command, "dealt": dealt, "taken": 0, "outcome": "continue", "critical": critical,
		"refused": refused, "breakdowns": breakdowns, "berserk": berserk }
	if is_falling():      # l'Imperatore non è finito: si trasforma (BossDuel lo mette in scena)
		result["transformed"] = true
		return result
	if boss["hp"] <= 0:
		_end_combat(true)
		result["outcome"] = "victory"
		return result

	# Aggancio magnetico: il Boss resta bloccato e salta il contrattacco
	if command == "aggancio_magnetico":
		grapple_used = true
		result["grappled"] = true
		return result

	return result


## Un colpo del Boss che arriva a segno: ritorna i danni. guard: quanto ne passa (0 = niente).
func boss_blow(guard: float = 1.0) -> int:
	if current_phase != CombatPhase.ROBOT:
		return 0
	var taken := _damage_from_boss(_strike, guard * _rage)
	var crew: Array = navicelle.filter(func(n): return n["hp"] > 0).map(func(n): return n["pilot"])
	if taken > 0 and _enemy_hit(taken, crew):
		taken = 0
	GameState.robot.hp = maxi(GameState.robot.hp - taken, 0)
	_last_taken = taken
	if GameState.robot.hp <= 0:
		_end_combat(false)
	return taken


## Fine dello scambio: chi si rigenera recupera HP (non se è in fiamme).
func end_exchange(burning := false) -> Dictionary:
	if burning:
		_wound(DuelData.BURN)
	else:
		_regenerate_enemies()
	for key: String in ["wait", "open", "left"]:
		if machine.get(key, 0) > 0:
			machine[key] -= 1
	var robot: RobotData = GameState.robot
	# Xeno-Biologia: rigenerazione organica a ogni turno
	if GameState.energy_type == GameData.EnergyType.XENOBIOLOGIA:
		var regen := maxi(1, int(robot.max_hp * XENO_REGEN_RATIO))
		robot.hp = mini(robot.hp + regen, robot.max_hp)
		return { "regen": regen }
	return {}


## Danno del comando (issue_robot_command) al Boss, con tutti i modificatori tranne quelli
## dello scambio, che arrivano in factor (0 = il colpo era per qualcun altro: i piccoli della Covata).
func _damage_to_boss(cmd: Dictionary, factor: float) -> int:
	if factor <= 0.0:
		return 0
	var harmony := _harmony_manager.get_harmony_combat_modifier() if _harmony_manager else 0.0
	if ResearchManager.has("neurostimolanti"):
		harmony += 0.1
	# Atto III: il Black Robot, reclutato, combatte al fianco del Robot
	if StoryManager.ally_beside_us():
		harmony += StoryData.ALLY_DAMAGE - 1.0
	var adapted := ABLATIVE_ARMOR if cmd["command"] == "maglio_perforante" and EnemyManager.has_adaptation("corazza_ablativa") else 1.0
	adapted = minf(adapted, LiveShow.surprise(encounter, cmd["command"]))      # quest'arma l'ha vista in TV
	var defense: float = 0.0 if cmd["command"] == "trivella" else float(boss["defense"])      # la Trivella passa attraverso
	return maxi(1, int(cmd["damage"] * _survival_ratio() * (1.0 + harmony) * _crew_efficiency() * ROBOT_DAMAGE_SCALE
		* DEFENSE_SOFTCAP / (DEFENSE_SOFTCAP + defense)
		* EnemyManager.family_mods(encounter)["dodge"] * adapted * armour_factor(cmd["command"]) * Prison.edge(encounter.get("family", "")) * factor))


## Danno del Boss al Robot; factor 0 = in questo scambio non colpisce.
func _damage_from_boss(cmd: Dictionary, factor: float) -> int:
	if factor * attack_share() <= 0.0:
		return 0
	var defense_bonus: float = cmd["defense_bonus"] * (PIERCING if EnemyManager.has_adaptation("perforanti") else 1.0)
	# Spettri: passano attraverso metà della corazza del Robot
	var armor: float = get_combat_stat("difesa") * 2 * (SPECTER_ARMOR if encounter.get("ability", "") == "spettri" else 1.0)
	var robot_defense: float = (armor + defense_bonus) * _survival_ratio()
	var taken := maxi(1, int(boss["attack"] * BOSS_ATTACK_SCALE
		* DEFENSE_SOFTCAP / (DEFENSE_SOFTCAP + robot_defense) * _damage_taken_multiplier() * attack_share() * factor))
	return taken + (ACID if EnemyManager.has_adaptation("perforanti") else 0)


## Previsione di uno scambio, senza eseguirlo: { dealt, taken }. Critici, rifiuti e crolli
## non si possono prevedere.
func forecast_robot_turn(command: String, aim: float = 1.0, guard: float = 1.0) -> Dictionary:
	var cmd := issue_robot_command(command)
	var dealt := _damage_to_boss(cmd, aim) if cmd["damage"] > 0 else 0
	var stopped: bool = command in ["aggancio_magnetico", "salto_temporale"] or dealt >= boss.get("hp", 0)
	return { "dealt": dealt, "taken": 0 if stopped else _damage_from_boss(cmd, guard) }


# --- L'assalto finale: la seconda forma e la macchina (FinalAssault, AssaultData) ---

func is_second_form() -> bool:
	return boss.get("form", 0) == 2


## La prima forma è battuta: sta per trasformarsi.
func is_falling() -> bool:
	return boss.get("form", 0) == 1 and boss["hp"] <= 0


## L'Imperatore si trasforma: vita nuova, e una corazza addosso.
func transform() -> void:
	if not is_falling():
		return
	var hp := maxi(int(boss["max_hp"] * AssaultData.SECOND_HP[GameState.energy_type]), 1)
	boss.merge({ "form": 2, "hp": hp, "max_hp": hp, "attack": int(boss["attack"] * AssaultData.SECOND_ATTACK) }, true)
	encounter["species"] = EnemyData.SECOND_SPECIES
	encounter["name"] = "seconda forma"
	GameState.story["second_form"] = true      # da adesso il manuale ne parla


## La corazza della seconda forma è chiusa?
func is_armoured() -> bool:
	return is_second_form() and machine.get("open", 0) <= 0


## Il Colpo Finale lo danno insieme il Robot e la macchina?
func is_joint_blow() -> bool:
	return is_second_form() and not machine.is_empty()


## Quanto conta la seconda forma sui danni che gli si fanno: la corazza li dimezza, lo Specchio
## orbitale li aumenta, e il Colpo Finale dato con la macchina la corazza non la sente nemmeno.
func armour_factor(command := "") -> float:
	if command == "colpo_finale" and is_joint_blow():
		return (1.0 + AssaultData.JOINT * machine["power"]) * _blinded()
	return (AssaultData.ARMOUR if is_armoured() else 1.0) * _blinded()


func _blinded() -> float:
	return 1.0 + AssaultData.BLIND * machine["power"] if machine_works(GameData.EnergyType.FOTONICA) else 1.0


## L'effetto della macchina di questa Tesi è in corso?
func machine_works(thesis: int) -> bool:
	return GameState.energy_type == thesis and machine.get("left", 0) > 0


## Quanto arriva dei suoi attacchi (1 = tutto): la macchina li ferma, li devia o li rimanda indietro.
func attack_share() -> float:
	for thesis in [GameData.EnergyType.PSICOTRONICA, GameData.EnergyType.QUANTISTICA, GameData.EnergyType.MAGNETICA]:
		if machine_works(thesis):
			return 1.0 - machine["power"] if machine["power"] < 0.995 else 0.0
	return 1.0


## Perché la macchina adesso non può sparare ("" se può).
func machine_unavailable() -> String:
	if machine.is_empty():
		return "La macchina non è finita: non può sparare"
	if not is_second_form():
		return "La macchina sta prendendo la mira"
	if machine["shots"] <= 0:
		return "La macchina ha finito i colpi: le resta la forza per il Colpo Finale"
	if machine["wait"] > 0:
		return "La macchina si ricarica: pronta tra %d %s" % [machine["wait"], "scambio" if machine["wait"] == 1 else "scambi"]
	return ""


## Fuoco alla macchina: la corazza si apre e arriva l'effetto della Tesi, forte quanto il Cantiere è
## intatto. Ritorna { dealt: danni al mostro, healed: HP ridati al Robot }, {} se non può sparare.
func fire_machine() -> Dictionary:
	if current_phase != CombatPhase.ROBOT or machine_unavailable() != "":
		return {}
	var result := { "dealt": 0, "healed": 0 }
	machine["shots"] -= 1
	machine["wait"] = AssaultData.OPEN_EXCHANGES
	machine["open"] = AssaultData.OPEN_EXCHANGES
	machine["left"] = AssaultData.MACHINES[GameState.energy_type]["lasts"]
	match GameState.energy_type:
		GameData.EnergyType.NUCLEARE:
			machine["open"] = AssaultData.FOREVER
			result["dealt"] = _wound(AssaultData.WARHEAD * machine["power"])
		GameData.EnergyType.XENOBIOLOGIA:
			var robot: RobotData = GameState.robot
			result["healed"] = mini(int(robot.max_hp * AssaultData.HEAL * machine["power"]), robot.max_hp - robot.hp)
			robot.hp += result["healed"]
	return result


## Quantistica: l'attacco che sta partendo entra nel portale e gli torna addosso. Vale una volta sola.
## Ritorna i danni che si fa.
func reflect(big: bool) -> int:
	if not machine_works(GameData.EnergyType.QUANTISTICA):
		return 0
	machine["left"] = 1       # finisce con questo scambio
	return _wound(AssaultData.REFLECT * machine["power"] * (AssaultData.REFLECT_BIG if big else 1.0))


## Danni della macchina al mostro, in parte della vita: non bastano mai a finirlo, quello tocca al Robot.
func _wound(share: float) -> int:
	var dealt := clampi(int(boss["max_hp"] * share), 0, maxi(boss["hp"] - 1, 0))
	boss["hp"] -= dealt
	return dealt


## Perché un comando non si può eseguire ora ("" se si può): Colpo Finale bloccato,
## Energia, comandi speciali già usati o non disponibili.
func command_unavailable(command: String) -> String:
	if command == "colpo_finale" and float(boss.get("hp", 0)) / maxf(boss.get("max_hp", 1), 1.0) > FINISHER_THRESHOLD:
		return "Boss sotto il %d%%: solo allora il Colpo Finale si sblocca" % int(FINISHER_THRESHOLD * 100)
	if not can_afford_command(command):
		return "Energia insufficiente"
	if command == "aggancio_magnetico" and (grapple_used or not MagneticManager.is_active()):
		return "Aggancio magnetico non disponibile"
	if command == "salto_temporale" and (time_jump_used or not QuantumManager.is_active()):
		return "Salto temporale non disponibile"
	if command == "arma_a_chiamata" and not weapon_ready:
		return "L'Arma a Chiamata la porta la navicella di supporto"
	return ""


## Il Pilota di testa: il primo ancora in volo (chi chiama le mosse contro il Boss).
func lead_pilot() -> StaffData:
	for nav in navicelle:
		if nav["hp"] > 0:
			return nav["pilot"]
	return navicelle[0]["pilot"] if not navicelle.is_empty() else null


## La mossa che il Pilota di testa chiama da solo, secondo il carattere (GDD §5.2):
## il Colpo Finale appena possibile; Prudenti e Analitici si coprono quando il Robot è
## malridotto; i Cooperativi cercano l'Attacco Combinato con la squadra; gli altri il Maglio.
func pilot_choice() -> String:
	# Missione «Cattura un alieno vivo»: il Pilota sa che non deve usare il Colpo Finale
	if command_unavailable("colpo_finale") == "" \
			and GameState.mission.get("type", -1) != WorldManager.MissionType.CATTURA:
		return "colpo_finale"
	if weapon_ready and command_unavailable("arma_a_chiamata") == "":
		return "arma_a_chiamata"
	var pilot := lead_pilot()
	var traits: Array = [pilot.primary_trait, pilot.secondary_trait] if pilot != null else []
	var robot_ratio := float(GameState.robot.hp) / maxf(GameState.robot.max_hp, 1.0)
	if robot_ratio < PRUDENT_COVER and (StaffData.Trait.PRUDENTE in traits or StaffData.Trait.ANALITICO in traits):
		return "scudo_energetico"
	var crew := navicelle.filter(func(n): return n["hp"] > 0).size()
	if StaffData.Trait.COOPERATIVO in traits and crew >= 2 and command_unavailable("attacco_combinato") == "":
		return "attacco_combinato"
	return "maglio_perforante"


## Salto temporale (Quantistica): il tempo si riavvolge, il Robot recupera i danni
## dell'ultimo colpo subito e il Boss non attacca in questo turno.
func _time_jump() -> Dictionary:
	if time_jump_used or not QuantumManager.is_active():
		return { "command": "salto_temporale", "dealt": 0, "taken": 0, "outcome": "time_jump_unavailable" }
	time_jump_used = true
	var robot: RobotData = GameState.robot
	var restored := mini(_last_taken, robot.max_hp - robot.hp)
	robot.hp += restored
	_last_taken = 0
	return { "command": "salto_temporale", "dealt": 0, "taken": 0, "outcome": "continue", "restored": restored }


## Estrae un rifiuto con la probabilità data; non consuma numeri casuali se è 0
## (così la Lealtà alta non cambia le sequenze casuali del combattimento).
func _refuses(chance: float) -> bool:
	return chance > 0.0 and randf() < chance


## Registra un comando per l'evoluzione darwiniana.
func _log_command(command: String) -> void:
	command_log[command] = command_log.get(command, 0) + 1


## Effetti delle nemesi a ogni colpo nemico. Ritorna true se il colpo è finito sulla
## base (Viaggiatori) invece che sul bersaglio.
func _enemy_hit(damage: int, victims: Array) -> bool:
	_enemy_attacks += 1
	match encounter.get("ability", ""):
		"viaggiatori":
			if _enemy_attacks % TRAVELER_EVERY == 0:
				base_hits += damage
				return true
		"spettri":
			for p in victims:
				p.stress = clampi(p.stress + SPECTER_STRESS, 0, 100)
		"divoratori":
			GameState.resources["energia"] = maxf(GameState.resources["energia"] - DEVOURER_ENERGY, 0)
			GameState.scorie += 1
		"ferrofagi":
			GameState.resources["leghe"] = maxi(GameState.resources["leghe"] - FERROPHAGE_ALLOYS, 0)
	return false


## Rigeneranti: nemici e Boss recuperano HP a ogni turno.
func _regenerate_enemies() -> void:
	var regen: float = EnemyManager.family_mods(encounter)["regen"]
	if regen <= 0.0:
		return
	for enemy in enemies:
		if enemy["hp"] > 0:
			enemy["hp"] = mini(enemy["hp"] + maxi(1, int(enemy["max_hp"] * regen)), enemy["max_hp"])
	if boss.get("hp", 0) > 0:
		boss["hp"] = mini(boss["hp"] + maxi(1, int(boss["max_hp"] * regen)), boss["max_hp"])


## Vero se a bordo c'è un Pilota in Berserk.
func _berserk_aboard() -> bool:
	return navicelle.any(func(n): return n["hp"] > 0 and n.get("breakdown", 0) == TraumaManager.Breakdown.BERSERK)


## Disobbedienza media dei Piloti a bordo.
func _crew_disobedience() -> float:
	var total := 0.0
	var count := 0
	for nav in navicelle:
		if nav["hp"] > 0:
			total += nav["pilot"].disobedience_chance()
			count += 1
	return total / count if count > 0 else 0.0


## Affinità media tra i Piloti a bordo (50, neutra, con un solo Pilota).
func crew_affinity() -> float:
	# Disturbatori di formazione: l'affinità non dà bonus
	if EnemyManager.has_adaptation("disturbatori"):
		return RelationsManager.DEFAULT
	var crew: Array = []
	for nav in navicelle:
		if nav["hp"] > 0:
			crew.append(nav["pilot"])
	return RelationsManager.group_affinity(crew)


## Stress medio dei Piloti a bordo.
func _crew_stress() -> float:
	var total := 0.0
	var count := 0
	for nav in navicelle:
		if nav["hp"] > 0:
			total += nav["pilot"].stress
			count += 1
	return total / count if count > 0 else 0.0


## Rendimento medio dei Piloti a bordo (Stanchezza e Stress) per la Fase Robot.
## Un Pilota in Catatonia conta zero.
func _crew_efficiency() -> float:
	var total := 0.0
	var count := 0
	for nav in navicelle:
		if nav["hp"] > 0:
			if nav.get("breakdown", 0) != TraumaManager.Breakdown.CATATONIA:
				total += nav["pilot"].get_efficiency()
			count += 1
	return total / count if count > 0 else 1.0


func _first_alive_enemy() -> Dictionary:
	for enemy in enemies:
		if enemy["hp"] > 0:
			return enemy
	return {}


## Frazione di navicelle sopravvissute rispetto ai piloti richiesti (Req 5.11).
func _survival_ratio() -> float:
	var total := GameState.robot.get_required_pilots()
	if total <= 0:
		return 0.0
	var surviving := navicelle.filter(func(n): return n["hp"] > 0)
	return float(surviving.size()) / float(total)


func _get_staff_by_id(staff_id: int) -> StaffData:
	for s in GameState.staff:
		if s.id == staff_id:
			return s
	return null


# --- Sortita pilotata dal giocatore (SortieGame) ---

const HIT_TARGET := 3.3           # raffiche per abbattere un nemico quando le forze sono pari
const WING_FIRE := 0.55           # quanto spara un compagno rispetto al giocatore
const SOLO_FIRE := 1.6            # chi vola da solo ha armi più potenti
const COLD_SECONDS := 9.0         # Zona Rossa: armi a metà potenza per i primi secondi
const INITIATIVE_SECONDS := 9.0   # Zona Verde: per i primi secondi i nemici non sparano
const WOUNDED_BOSS := 0.92        # HP del Boss se la nave madre è stata distrutta
const SCRAP_PER_LEVEL := 0.2      # Leghe di un rottame: 1 + livello / 5


## Le forze in campo per lo sparatutto: quanto sono robusti i nemici rispetto alle nostre
## armi, quanto fanno male rispetto alla nostra difesa, gli effetti di Tesi, lancio,
## nemesi e adattamenti. Le stesse grandezze della Sortita automatica, in rapporti.
func sortie_forces() -> Dictionary:
	var level: int = encounter.get("level", 1)
	var enemy: Dictionary = enemies[0]
	var alive := navicelle.filter(func(n): return n["hp"] > 0)
	var powers := []
	var armors := []
	for nav in alive:
		var pilot: StaffData = nav["pilot"]
		var cmd := issue_tactical_command(pilot, "attacca")
		powers.append(maxf((pilot.stats.get("attacco", 0) + pilot.stats.get("tecnica", 0) + get_combat_stat("attacco")) * cmd["effectiveness"], 1.0))
		armors.append(maxf(pilot.stats.get("difesa", 0) + get_combat_stat("difesa") / 2.0, 1.0))
	var power: float = powers.reduce(func(a, b): return a + b, 0.0) / maxi(powers.size(), 1)
	var armor: float = armors.reduce(func(a, b): return a + b, 0.0) / maxi(armors.size(), 1)
	var solo := alive.size() == 1
	var arms: float = (1.0 + _get_energy_combat_modifier()) * (1.2 if ResearchManager.has("lanciarazzi") else 1.0) * (SOLO_FIRE if solo else 1.0)
	var ships := []
	for i in alive.size():
		var pilot: StaffData = alive[i]["pilot"]
		var skill: float = (0.32 + pilot.stats.get("tecnica", 0) * 0.055) * pilot.get_efficiency()
		ships.append({ "nav": alive[i], "power": clampf(powers[i] / power, 0.7, 1.4) * arms, "armor": clampf(armors[i] / armor, 0.75, 1.4),
			"skill": clampf(skill, 0.2, 0.92), "speed": clampf(148.0 + get_combat_stat("velocita") * 2.0 + pilot.stats.get("tecnica", 0) * 2.5, 150.0, 215.0),
			"bubble": 1 if GameState.energy_type == GameData.EnergyType.FOTONICA else 0, "late": alive[i].get("late", 0.0) })
	if encounter.get("ability", "") == "spettri":
		armor *= SPECTER_ARMOR
	var mods := EnemyManager.family_mods(encounter)
	var intro := plan != null and not plan.boss
	var forces := {
		"ships": ships, "level": level, "intro": intro, "mother": not intro,
		"kind": _sortie_kind(),
		"toughness": clampf((enemy["max_hp"] / maxf(power - enemy["defense"] * 0.5, 2.0)) / HIT_TARGET, 0.75, 1.9),
		"mother_scale": { StoryManager.Fight.FINAL: 2.0, StoryManager.Fight.DUEL: 1.35 }.get(StoryManager.fight(), 1.0),
		"threat": clampf(enemy["attack"] / armor, 0.7, 2.2) * _damage_taken_multiplier() * (AssaultData.THREAT if StoryManager.fight() == StoryManager.Fight.FINAL else 1.0),
		"dodge": mods["dodge"],
		"speed": clampf(0.92 + level * 0.02, 0.92, 1.35) * (0.85 if intro else 1.0),
		"calm": clampf(1.2 - level * 0.032, 0.66, 1.2) * (1.35 if FightPlan.fights_fought() < 2 else 1.0),
		"phase": QUANTISTICA_PHASE_CHANCE if GameState.energy_type == GameData.EnergyType.QUANTISTICA else 0.0,
		"deflect": 1.0 - MAGNETICA_DEFLECTION if MagneticManager.is_active() else 0.0,
		"extra_bubble": 1 if ResearchManager.has("scudi_prismatici") else 0,
		"piercing": EnemyManager.has_adaptation("perforanti"),
		"dispersed": EnemyManager.has_adaptation("formazioni_disperse"),
		"wing": WING_FIRE * (1.0 + (crew_affinity() - RelationsManager.DEFAULT) / 125.0),
		"scrap": 1 + int(level * SCRAP_PER_LEVEL),
		"cold_until": COLD_SECONDS if _cold_turns > 0 else 0.0, "cold_fire": COLD_FIRE,
		"silent_until": INITIATIVE_SECONDS if _initiative_turns > 0 else 0.0,
		"support": {},
	}
	if StoryManager.fight() == StoryManager.Fight.FINAL:
		forces["allies"] = FinalAssault.ships()
		forces["crossing"] = FinalAssault.we_go()
	if support_flying():
		var tender: StaffData = support["pilot"]
		forces["support"] = { "nav": support, "late": support["late"], "armor": clampf((tender.stats.get("difesa", 0) + get_combat_stat("difesa") / 2.0) / armor, 0.75, 1.4),
			"skill": clampf((0.4 + tender.stats.get("tecnica", 0) * 0.055) * tender.get_efficiency(), 0.25, 0.95) }
	_cold_turns = 0
	_initiative_turns = 0
	return forces


## Che navi manda il nemico: quelle della nemesi, della famiglia o di Kurogane; l'assalto
## finale le ha tutte.
func _sortie_kind() -> String:
	var species: String = encounter.get("species", [""])[0]
	if species == EnemyData.FINAL_SPECIES[0]:
		return "imperatore"
	if species == "robot_nero":
		return "kurogane"
	for key in [encounter.get("ability", ""), encounter.get("family", "")]:
		if SortieGame.ALIENS.has(key):
			return key
	return "invasori"


## Un colpo a segno nello sparatutto: gli effetti delle nemesi. True se è finito sulla base.
func sortie_hit(nav: Dictionary, damage: int) -> bool:
	return _enemy_hit(damage, [nav["pilot"]])


## Crolli e disobbedienza durante lo sparatutto: da chiamare ogni tanto. Ritorna i testi e
## gli indici delle navicelle che si tirano indietro.
func sortie_nerves(cover: bool) -> Dictionary:
	var texts: Array = TraumaManager.check_breakdowns(navicelle)
	var refused := []
	_log_command("copri" if cover else "attacca")
	for i in navicelle.size():
		var nav: Dictionary = navicelle[i]
		if nav["hp"] > 0 and not cover and nav["breakdown"] == TraumaManager.Breakdown.NONE and _refuses(nav["pilot"].disobedience_chance()):
			refused.append(i)
			texts.append("%s si tira indietro: «È troppo pericoloso!»" % nav["pilot"].name)
	return { "texts": texts, "refused": refused }


## La partita è finita: si passa al Boss (o si torna alla base).
func finish_sortie(game: SortieGame) -> void:
	if current_phase != CombatPhase.SHOOTER:
		return
	sortie_time = game.time
	sortie_scraps = game.scraps
	region_ships = { "sent": game.allies.size(), "back": game.alive_allies().size() } if not game.allies.is_empty() else {}
	if not support.is_empty():
		support["late"] = 0.0         # dal Boss ci arriva comunque
	if game.result != "vittoria":
		_end_combat(false)
		return
	for enemy in enemies:
		enemy["hp"] = 0
	if game.core_broken:
		boss_wounded = true
		boss["hp"] = maxi(int(boss["max_hp"] * WOUNDED_BOSS), 1)
	_end_sortie()


# --- Sortita automatica: scontri rapidi e simulatore ---

## Avanza la Sortita di delta secondi: scudi, formazione nemica, Pilota automatico e,
## allo scadere del timer, una raffica. Ritorna il risultato della raffica o {}.
func sortie_step(delta: float) -> Dictionary:
	if current_phase != CombatPhase.SHOOTER:
		return {}
	sortie_time += delta
	barrage_cooldown = maxf(barrage_cooldown - delta, 0.0)
	_drain_shields(delta)
	if sortie_auto:
		_auto_pilot()
		if current_phase != CombatPhase.SHOOTER:
			return { "outcome": "robot_phase" }
	_volley_timer -= delta
	if _volley_timer > 0.0:
		return {}
	_volley_timer += VOLLEY_SECONDS
	return _volley()


## Fra quanto i nemici della prima fila sparano (la risposta parte delay secondi dopo la
## raffica), -1 se al prossimo giro non rispondono.
func reply_in(delay: float) -> float:
	if current_phase != CombatPhase.SHOOTER or _initiative_turns > 0:
		return -1.0
	return fposmod(_volley_timer + delay, VOLLEY_SECONDS)


## Posizione di un nemico nel campo (0-1): la formazione oscilla e scende piano.
func enemy_pos(enemy: Dictionary) -> Vector2:
	var home: Vector2 = enemy.get("home", Vector2(0.5, FORMATION_FRONT))
	var sway := sin(sortie_time * 0.6 + home.y * 10.0) * 0.04
	var descent := minf(sortie_time * 0.005, 0.12)
	return Vector2(clampf(home.x + sway, 0.02, 0.98), home.y + descent)


## Cambia l'assetto delle navicelle (uno dei comandi tattici): vale dalla prossima raffica.
func set_stance(command: String) -> bool:
	if not SHOOTER_COMMANDS.has(command):
		return false
	stance = command
	return true


## Fuoco di sbarramento: una salva ad area dove mira il giocatore. Colpisce tutti i
## nemici entro BARRAGE_RADIUS. Ritorna { pos, hits, dealt } o {} se non è pronta.
func fire_barrage(pos: Vector2) -> Dictionary:
	if current_phase != CombatPhase.SHOOTER or barrage_cooldown > 0.0:
		return {}
	var power := _barrage_power()
	if power <= 0.0:
		return {}
	_log_command("sbarramento")
	barrage_cooldown = BARRAGE_COOLDOWN
	var dodge: float = EnemyManager.family_mods(encounter)["dodge"]
	var hits := 0
	var dealt := 0
	var killed: Array[int] = []
	for i in enemies.size():
		var enemy: Dictionary = enemies[i]
		if enemy["hp"] <= 0 or enemy_pos(enemy).distance_to(pos) > BARRAGE_RADIUS:
			continue
		var dmg := maxi(1, int((power - enemy["defense"] * 0.5) * dodge))
		enemy["hp"] = maxi(enemy["hp"] - dmg, 0)
		dealt += dmg
		hits += 1
		if enemy["hp"] <= 0:
			killed.append(i)
	last_barrage = { "pos": pos, "hits": hits, "dealt": dealt, "killed": killed, "time": sortie_time }
	if _first_alive_enemy().is_empty():
		_end_sortie()
	return last_barrage


## Danno della salva a ogni nemico: colpo medio delle navicelle in grado di sparare.
func _barrage_power() -> float:
	var total := 0.0
	var count := 0
	for nav in navicelle:
		if nav["hp"] <= 0 or nav.get("breakdown", TraumaManager.Breakdown.NONE) == TraumaManager.Breakdown.CATATONIA:
			continue
		var pilot: StaffData = nav["pilot"]
		var cmd := issue_tactical_command(pilot, "attacca")
		total += (pilot.stats.get("attacco", 0) + pilot.stats.get("tecnica", 0) + get_combat_stat("attacco")) \
			* cmd["effectiveness"] * (1.0 + cmd["energy_modifier"]) * (1.2 if ResearchManager.has("lanciarazzi") else 1.0)
		count += 1
	if count == 0:
		return 0.0
	return total / count * BARRAGE_POWER * (COLD_FIRE if _cold_turns > 0 else 1.0)


## Alza o abbassa lo scudo di una navicella. Senza riserva non si alza.
func toggle_shield(index: int) -> bool:
	if index < 0 or index >= navicelle.size() or navicelle[index]["hp"] <= 0:
		return false
	var nav: Dictionary = navicelle[index]
	if not nav.get("shield", false) and shield_reserve <= 0.0:
		return false
	nav["shield"] = not nav.get("shield", false)
	return true


func _drain_shields(delta: float) -> void:
	for nav in navicelle:
		if nav.get("shield", false) and nav["hp"] > 0:
			shield_reserve = maxf(shield_reserve - delta, 0.0)
	if shield_reserve <= 0.0:
		for nav in navicelle:
			nav["shield"] = false


## Il punto dove una salva colpisce più nemici (centrato su un nemico vivo).
func best_barrage_target() -> Vector2:
	var best := Vector2(-1, -1)
	var best_count := 0
	for enemy in enemies:
		if enemy["hp"] <= 0:
			continue
		var center := enemy_pos(enemy)
		var count := 0
		for other in enemies:
			if other["hp"] > 0 and enemy_pos(other).distance_to(center) <= BARRAGE_RADIUS:
				count += 1
		if count > best_count:
			best_count = count
			best = center
	return best


## Pilota automatico (risoluzione automatica): sbarramento sul gruppo più fitto appena
## pronto, scudo alle navicelle sotto metà HP finché c'è riserva.
func _auto_pilot() -> void:
	if barrage_cooldown <= 0.0:
		var target := best_barrage_target()
		if target.x >= 0.0:
			fire_barrage(target)
	for i in navicelle.size():
		var nav: Dictionary = navicelle[i]
		if nav["hp"] > 0 and not nav.get("shield", false) and shield_reserve > 0.0 \
				and nav["hp"] < nav["max_hp"] * AUTO_SHIELD_HP:
			toggle_shield(i)
