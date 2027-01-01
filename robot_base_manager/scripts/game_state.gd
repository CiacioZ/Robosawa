# game_state.gd - Stato globale della partita
extends Node

# Segnali
signal resources_changed
signal armonia_changed(new_value: int)
signal sanita_changed(new_value: int)
signal staff_changed
signal room_changed

# Configurazione partita
## File del salvataggio automatico di questa partita ("" = non si salva, per esempio nei test)
var save_slot: String = ""
var professor_name: String = ""
var energy_type: GameData.EnergyType
var base_type: GameData.BaseType
var robot_archetype: GameData.RobotArchetype
var tutorial_completed: bool = false

# Risorse (GDD §2.1): Energia Omega, Leghe, Fondi, Dati
var resources := { "energia": 100, "leghe": 50, "fondi": 50, "dati": 0 }

# Grafo base
var base_graph: BaseGraph

# Personale (tutti i ruoli)
var staff: Array[StaffData] = []

# Robot
var robot: RobotData

# La navicella di supporto, vedi SupportShip: chi la guida, che cosa porta, i carichi pronti
var support: Dictionary = SupportShip.blank()
# Le armi montate sul Robot e quelle dell'Armeria, vedi Armory
var arms: Dictionary = Armory.blank()
# I ricambi del Magazzino, vedi SpareParts: quanti, e quello che l'Officina sta facendo
var parts: Dictionary = SpareParts.blank()
# La Cella, vedi Prison: chi c'è dentro, chi lo studia, le famiglie già studiate
var prison: Dictionary = Prison.blank()
# La Sala trasmissioni, vedi LiveShow: l'arma che gli alieni hanno visto in TV, com'è andata l'ultima diretta
var tv: Dictionary = LiveShow.blank()
# La macchina che chiude la guerra, vedi FinalProject: blocchi, nucleo, carica
var project: Dictionary = FinalProject.blank()

# Armonia e Diverbi
var armonia: int = 50
var diverbi: Array[Dictionary] = []

# Relazioni tra il personale (GDD §4.2): "idA_idB" → 0-100, vedi RelationsManager
var relations: Dictionary = {}

# Ricerca (GDD §6.2), vedi ResearchManager: tecnologie sbloccate, rottami in inventario
# ({ type, level }) e analisi in corso per Laboratorio (lab_id → { tech, progress, scrap })
var techs: Array[String] = []
var scraps: Array = []
var research: Dictionary = {}

# Nemici (GDD §6.1), vedi EnemyManager: prossimo nemico, comandi degli ultimi scontri,
# contromisure sviluppate
var next_enemy: Dictionary = {}
var tactics_history: Array = []
var adaptations: Array[String] = []

# Mappa del mondo (GDD §6.3), vedi WorldManager: Panico delle regioni, regione della
# base, attacco in corso, missione ONU, viaggio della Fortezza Itinerante
var regions: Dictionary = {}
var home_region: String = ""
var attack: Dictionary = {}
var attack_timer: int = 0
var mission: Dictionary = {}
var mission_timer: int = 0
var base_travel: Dictionary = {}

# Incursioni nella base, vedi RaidManager: quella in corso e tra quanti attacchi arriva la prossima
var raid: Dictionary = {}
var raid_in: int = 0
## Guardie di ronda, vedi PatrolManager (non salvato: ripartono dalla Guardiola)
var patrols: Dictionary = {}
## Chi sta andando a piedi da una stanza all'altra, vedi WalkManager (non salvato)
var walks: Dictionary = {}

# Trama (GDD §6.4) e statistiche della partita, vedi StoryManager
var story: Dictionary = {}
var stats: Dictionary = {}
## Registro degli eventi della partita: [{ cycle, text }], dal più vecchio al più recente
var event_log: Array[Dictionary] = []
## Consigli dell'assistente già dati in questa partita (AdvisorManager)
var advice_seen: Array = []
## Quello che si è scoperto combattendo: specie → { armi: [provate], colpi: [attacchi visti] }
var bestiary: Dictionary = {}
const EVENT_LOG_MAX := 200
## Un avviso identico ripetuto entro questi cicli (30 s) non si riscrive nel registro
const EVENT_LOG_REPEAT_CYCLES := 6
## Tecnologie da portare nella prossima partita (Nuova partita+)
var ng_plus_techs: Array[String] = []

# Sanità Mentale (GDD §2.1): a 0 il personale si ammutina ed è Game Over
var sanita: int = STARTING_SANITA

# Contatore combattimenti
var combat_count: int = 0

# Pannello di controllo della rete: l'Hangar salta per ultimo nei blackout
var hangar_priority: bool = false
## Le ore di sonno, ricreazione e addestramento di ogni ruolo (Schedule)
var schedules: Dictionary = Schedule.new_schedules()

# Orologio: cicli di produzione trascorsi nella giornata (giorno, poi notte)
var day_cycle: int = 0

# Tesi Nucleare: Scorie accumulate nella base
var scorie: int = 0

# Tesi Magnetica: cicli all'arrivo della prossima tempesta (-1 = nessuna in arrivo)
var storm_countdown: int = -1

# Tesi Xeno-Biologia: Biomassa che nutre i Generatori
var biomassa: int = 0

# Tesi Quantistica: cicli rimanenti di gravità invertita
var gravity_cycles: int = 0

## Personale rimasto senza stipendio nell'ultimo ciclo (non salvato: si ricalcola a ogni ciclo)
var unpaid_staff: Array[int] = []
## Variazioni effettive di Panico (somma sulle regioni) per causa, dall'inizio della partita
var panic_log: Dictionary = {}


## Margine di Leghe oltre la base minima: collegamenti, primi potenziamenti del Robot e
## prime scelte del giocatore (alzato da 50 il 2026-11-12: con il personale obbligatorio
## le Leghe dell'avvio andavano tutte in stanze e Alloggi e il Robot restava indietro)
const STARTING_METAL_MARGIN := 250
## Margine di Fondi oltre il reclutamento dell'equipaggio e del personale minimo:
## primi stipendi e un paio di assunzioni (alzato da 40 il 2026-11-12, stesso motivo)
const STARTING_FUNDS_MARGIN := 200
const STARTING_SANITA := 80


## Avvia una partita da zero: base vuota, Robot senza piloti.
## Il giocatore costruisce la base e prepara il Robot, con o senza tutorial:
## il tutorial dà solo indicazioni e non cambia lo stato di partenza.
## pilots conta solo per la Squadra Combinata (3-5); gli altri archetipi hanno 1 Pilota.
func start_new_game(prof_name: String, energy: GameData.EnergyType, base: GameData.BaseType, archetype: GameData.RobotArchetype, with_tutorial: bool = true, pilots: int = 0) -> void:
	professor_name = prof_name
	save_slot = ""
	energy_type = energy
	base_type = base
	robot_archetype = archetype
	tutorial_completed = not with_tutorial
	staff = []
	armonia = 50
	sanita = STARTING_SANITA
	diverbi = []
	relations = {}
	techs = []
	scraps = []
	research = {}
	tactics_history = []
	adaptations = []
	combat_count = 0
	hangar_priority = false
	schedules = Schedule.new_schedules()
	unpaid_staff = []
	day_cycle = 0
	scorie = 0
	storm_countdown = -1
	biomassa = XenoManager.STARTING_BIOMASS if energy == GameData.EnergyType.XENOBIOLOGIA else 0
	gravity_cycles = 0
	event_log = []
	advice_seen = []
	bestiary = {}
	support = SupportShip.blank()
	arms = Armory.blank()
	parts = SpareParts.blank()
	prison = Prison.blank()
	tv = LiveShow.blank()
	project = FinalProject.blank()

	base_graph = BaseGraph.new()
	base_graph.excavated = BaseLayout.initial_excavation(base)
	robot = RobotData.create(archetype, pilots)
	resources = {
		"energia": 100,
		"leghe": starting_metal(robot, energy),
		"fondi": starting_funds(robot, energy),
		"dati": 0
	}

	raid = {}
	patrols = {}
	walks = {}
	raid_in = RaidManager.FIRST_AFTER
	EnemyManager.plan_next()
	WorldManager.init_world()
	story = StoryManager.new_story()
	stats = StoryManager.new_stats()

	room_changed.emit()
	staff_changed.emit()
	resources_changed.emit()
	sanita_changed.emit(sanita)


## Stanze della base minima: due Generatori, Laboratorio, Fonderia, Hangar, Alloggi per
## equipaggio e personale minimo, la stanza indispensabile della Tesi.
static func starting_rooms(r: RobotData, energy: int = -1) -> Array:
	var rooms: Array = [RoomData.RoomType.GENERATORE, RoomData.RoomType.GENERATORE, RoomData.RoomType.LABORATORIO,
		RoomData.RoomType.FONDERIA]
	rooms.append_array(LaunchBays.needed_rooms(r))
	for i in ceili(float(starting_staff(r, energy)) / StaffManager.BEDS_PER_LEVEL):
		rooms.append(RoomData.RoomType.ALLOGGI)
	if GameData.THESIS_ROOMS.has(energy):
		rooms.append(GameData.THESIS_ROOMS[energy])
	return rooms


## Leghe iniziali: coprono la base minima, più un margine.
static func starting_metal(r: RobotData, energy: int = -1) -> int:
	return starting_rooms(r, energy).reduce(func(sum, t): return sum + RoomData.BASE_COSTS[t], STARTING_METAL_MARGIN)


## Vero di giorno (primi DAY_CYCLES cicli della giornata), falso di notte.
func is_daytime() -> bool:
	return day_cycle % (GameData.DAY_CYCLES + GameData.NIGHT_CYCLES) < GameData.DAY_CYCLES


## Cicli che mancano al tramonto (di giorno) o all'alba (di notte).
func cycles_to_dawn_or_dusk() -> int:
	var t := day_cycle % (GameData.DAY_CYCLES + GameData.NIGHT_CYCLES)
	return GameData.DAY_CYCLES - t if t < GameData.DAY_CYCLES else GameData.DAY_CYCLES + GameData.NIGHT_CYCLES - t


## Fondi iniziali: coprono le attrezzature della base minima, il reclutamento
## dell'equipaggio (Piloti e Tecnici Hangar di lancio) e del personale che la fa
## funzionare, più un margine per i primi stipendi.
static func starting_funds(r: RobotData, energy: int = -1) -> int:
	var total: int = StaffData.RECRUIT_COSTS[StaffData.Role.PILOTA] * r.get_required_pilots() \
		+ StaffData.RECRUIT_COSTS[StaffData.Role.TECNICO_HANGAR] * r.get_required_support() \
		+ STARTING_FUNDS_MARGIN
	for type in starting_rooms(r, energy):
		total += RoomData.FUNDS_COSTS[type]
	for role in StaffRules.base_crew(r, energy):
		total += StaffData.RECRUIT_COSTS[role]
	return total


## Persone da alloggiare per far partire la base: equipaggio più personale minimo.
static func starting_staff(r: RobotData, energy: int = -1) -> int:
	return r.get_crew_size() + StaffRules.base_crew(r, energy).size()


## Aggiunge una riga al registro degli eventi, con il ciclo di gioco in cui è successa.
## Tiene solo le ultime EVENT_LOG_MAX e non ripete un avviso identico appena scritto
## (un blackout che dura più cicli è una riga sola). Ritorna false se non l'ha aggiunta.
func log_event(text: String) -> bool:
	var cycle := int(stats.get("cycles", 0))
	for i in range(event_log.size() - 1, -1, -1):
		if cycle - event_log[i]["cycle"] >= EVENT_LOG_REPEAT_CYCLES:
			break
		if event_log[i]["text"] == text:
			return false
	event_log.append({ "cycle": cycle, "text": text })
	while event_log.size() > EVENT_LOG_MAX:
		event_log.pop_front()
	return true
