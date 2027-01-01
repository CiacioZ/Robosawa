# tutorial_manager.gd - Guida i primi passi: costruire la base capendo come funziona
# Il tutorial non modifica lo stato di gioco: osserva cosa ha fatto il giocatore,
# mostra l'indicazione successiva e avanza quando il passo corrente è soddisfatto.
# Dal 2026-12-27 ogni passo dice anche il perché: che cosa produce la stanza, che cosa
# consuma, da dove vengono le risorse. I passi che spiegano soltanto si chiudono con
# «Ho capito» (acknowledge). Saltarlo lascia la partita identica, solo senza indicazioni.
class_name TutorialManager
extends Node

enum TutorialStep { WELCOME, BUILD_POWER, BUILD_ROOMS, BUILD_HANGARS, WIRING, GRID, BUILD_QUARTERS, RECRUIT_PILOTS, ASSIGN_PILOTS,
	ASSIGN_LAUNCH_CREW, BUILD_THESIS_ROOM, STAFF_ROOMS, ECONOMY, DEFENSE, GROWTH, COMPLETE }

var current_step: TutorialStep = TutorialStep.WELCOME
var _staff_manager: StaffManager

signal step_changed(step: TutorialStep)
signal tutorial_completed

# Stanze della base minima richieste dopo il primo Generatore
const REQUIRED_ROOMS := [
	RoomData.RoomType.LABORATORIO,
	RoomData.RoomType.FONDERIA,
]
## Generatori della base minima: uno solo non regge tutte le stanze
const REQUIRED_GENERATORS := 2

## I passi che spiegano e basta: si chiudono con «Ho capito»
const INFO_STEPS := [TutorialStep.WELCOME, TutorialStep.ECONOMY, TutorialStep.DEFENSE, TutorialStep.GROWTH]

const TITLES := {
	TutorialStep.WELCOME: "Le quattro risorse",
	TutorialStep.BUILD_POWER: "Prima di tutto, la corrente",
	TutorialStep.BUILD_ROOMS: "Le stanze che producono",
	TutorialStep.BUILD_HANGARS: "Da dove si parte",
	TutorialStep.WIRING: "Portare la corrente",
	TutorialStep.GRID: "I kW della rete",
	TutorialStep.BUILD_QUARTERS: "Un letto per tutti",
	TutorialStep.RECRUIT_PILOTS: "I Piloti",
	TutorialStep.ASSIGN_PILOTS: "L'equipaggio del Robot",
	TutorialStep.ASSIGN_LAUNCH_CREW: "Chi lancia i componenti",
	TutorialStep.BUILD_THESIS_ROOM: "La stanza della tua Tesi",
	TutorialStep.STAFF_ROOMS: "Le stanze vuote non lavorano",
	TutorialStep.ECONOMY: "Da dove vengono le risorse",
	TutorialStep.DEFENSE: "Quando suona l'allarme",
	TutorialStep.GROWTH: "E adesso?",
}

## Che cosa fare
const INSTRUCTIONS := {
	TutorialStep.WELCOME: "Guarda i numeri in alto a sinistra: sono le tue scorte.",
	TutorialStep.BUILD_POWER: "Apri «🏗 Costruisci», scegli il Generatore e poi il posto nella sezione.",
	TutorialStep.BUILD_ROOMS: "Costruisci Laboratorio e Fonderia: affiancati, o uniti da un corridoio.",
	TutorialStep.BUILD_HANGARS: "Costruisci gli hangar. In alto, in superficie, non serve scavare il pozzo di lancio.",
	TutorialStep.WIRING: "Clicca una stanza col segno ❌ e premi «🔌 Collega», finché non ce ne sono più.",
	TutorialStep.GRID: "Costruisci un secondo Generatore e collegalo al primo con «🔌 Collega».",
	TutorialStep.BUILD_QUARTERS: "Costruisci gli Alloggi che servono all'equipaggio.",
	TutorialStep.RECRUIT_PILOTS: "Apri «👥 Personale», scegli Pilota e premi Recluta.",
	TutorialStep.ASSIGN_PILOTS: "Nel Personale premi «→ Robot» accanto a ogni Pilota.",
	TutorialStep.ASSIGN_LAUNCH_CREW: "Recluta Tecnici Hangar e assegnali all'hangar: nel Personale «📍 Scegli stanza», poi clic sull'hangar.",
	TutorialStep.BUILD_THESIS_ROOM: "Costruisci la stanza indispensabile della tua Tesi.",
	TutorialStep.STAFF_ROOMS: "Recluta chi manca e mandalo al lavoro: nel Personale «📍 Scegli stanza» accanto al nome, poi clic sulla stanza.",
	TutorialStep.ECONOMY: "Controlla le entrate: il numero tra parentesi è quanto sale o scende in un minuto.",
	TutorialStep.DEFENSE: "Dai un'occhiata alla 🌍 Mappa e al pannello «🤖 Robot».",
	TutorialStep.GROWTH: "Prossime stanze consigliate: Officina, Infermeria, Bar, Addestramento, una Mensa quando siete in dieci, e più avanti Armeria, Magazzino, Cella e Sala Trasmissioni.",
	TutorialStep.COMPLETE: "Base e Robot pronti! Buona fortuna, Professore.",
}


## Perché farlo, e come funziona. Con i numeri veri del gioco.
static func explain(step: TutorialStep) -> String:
	var m := ManualPages.PER_MINUTE
	match step:
		TutorialStep.WELCOME:
			return "⚡ Energia tiene accese le stanze. ⚙️ Leghe servono per costruire e riparare. 💰 Fondi pagano le persone e le attrezzature. 💾 Dati servono per la ricerca e i potenziamenti. Clicca su una risorsa quando vuoi sapere da dove viene. Il tempo scorre: con P lo fermi e costruisci con calma."
		TutorialStep.BUILD_POWER:
			return "Il Generatore fa due cose: produce %d ⚡ al minuto, che si accumulano, e porta %d kW, cioè quante stanze puoi tenere accese insieme. Ogni stanza costa Leghe (la struttura) e Fondi (le attrezzature)." % [
				2.0 * m, PowerManager.GENERATOR_KW_PER_LEVEL]
		TutorialStep.BUILD_ROOMS:
			return "Il Laboratorio produce Dati. La Fonderia trasforma Energia in Leghe, ed è l'unica stanza che le fa: senza, finiscono in fretta. Tra stanze affiancate c'è una porta; le altre si uniscono con corridoi e scale, che disegni trascinando sulla mappa. Costano poco, si tolgono quando vuoi, e fermano i danni meglio di una porta."
		TutorialStep.BUILD_HANGARS:
			return hangars_text() + " Sopra ogni hangar c'è un pozzo di lancio, che sale fino in superficie: lo attraversano solo i corridoi, non le stanze né le scale. Se si rovina la navicella parte in ritardo, se crolla resta a terra: lo riparano i Manutentori. Se puoi, lascia una colonna libera fino in superficie: più avanti ci starà l'hangar della navicella di supporto, o l'antenna per le dirette TV."
		TutorialStep.WIRING:
			return "La corrente non passa dalle porte: solo una stanza affiancata al Generatore si attacca da sola. Alle altre serve una canalina, che regge %d kW e alimenta tutte le stanze che attraversa. «🔌 Collega» tira la più corta; con E apri l'impianto e la disegni tu dove vuoi. Le stanze si accenderanno tra poco, quando avrai un Manutentore per il Generatore." % Wiring.KW[Wiring.CANALINA]
		TutorialStep.GRID:
			return "Ogni stanza accesa occupa kW e consuma un po' di ⚡. Se chiedono più kW di quanti ne porti, qualcuna va in blackout. Due Generatori uniti da una dorsale, che regge %d kW, sommano la loro forza. Dove passa la corrente lo vedi con E." % Wiring.KW[Wiring.DORSALE]
		TutorialStep.BUILD_QUARTERS:
			return "Ogni livello di Alloggi ha %d letti. Senza un letto libero non puoi assumere nessuno. E chi è stanco viene a dormire qui da solo." % StaffManager.BEDS_PER_LEVEL
		TutorialStep.RECRUIT_PILOTS:
			return "I Piloti guidano le navicelle e il Robot. Assumere costa Fondi una volta, poi c'è lo stipendio: %d 💰 al minuto per ogni persona." % (StaffData.SALARY_PER_CYCLE * m)
		TutorialStep.ASSIGN_PILOTS:
			return "Solo chi è assegnato al Robot parte per la battaglia. Contano le loro statistiche, quanto sono riposati e quanto vanno d'accordo."
		TutorialStep.ASSIGN_LAUNCH_CREW:
			return "Il Robot Modulare si monta in volo: i Tecnici Hangar lanciano braccia e gambe dall'hangar della navicella."
		TutorialStep.BUILD_THESIS_ROOM:
			return THESIS_ROOM_INSTRUCTIONS.get(GameState.energy_type, "")
		TutorialStep.STAFF_ROOMS:
			return "Ogni stanza di lavoro vuole almeno una persona del suo mestiere, fino a %d. Un addetto lavora 12 ore su 24, e quando dorme la stanza si ferma (i Generatori rallentano e basta): più avanti assumine un secondo, che farà l'altro turno. Gli orari si aprono cliccando l'orologio in alto." % StaffRules.MAX_WORKERS
		TutorialStep.ECONOMY:
			return "Leghe: dalla Fonderia e dagli scontri vinti. Fondi: dalle regioni, meno gli stipendi. Dati: dai Laboratori. Se una scorta avanza e un'altra manca, in «⚡ Rete e mercato» le scambi: %d 💰 per una Lega." % BaseManager.MARKET_RATE
		TutorialStep.DEFENSE:
			return "Circa ogni %d minuti una regione viene attaccata e hai %d secondi per lanciare il Robot. Se perdi o non parti, lì cresce il Panico, e una regione nel panico paga meno Fondi. I danni del Robot restano finché un'Officina non li ripara, con le Leghe: tienine una scorta." % [
				WorldManager.ATTACK_INTERVAL / m, WorldManager.ATTACK_COUNTDOWN * ResourceManager.BASE_PRODUCTION_INTERVAL]
		TutorialStep.GROWTH:
			return "L'Officina ripara il Robot, l'Infermeria cura i Piloti feriti, il Bar toglie lo Stress, nell'Addestramento si diventa più bravi. Con i Dati avvia una 🔬 Ricerca e potenzia il Robot: i nemici diventano più forti a ogni scontro. Tutto il resto è nel 📖 Manuale, sempre in alto."
	return ""


## La pagina del manuale che approfondisce il passo
const PAGES := {
	TutorialStep.WELCOME: "inizio", TutorialStep.BUILD_POWER: "energia", TutorialStep.BUILD_ROOMS: "leghe", TutorialStep.BUILD_HANGARS: "hangar",
	TutorialStep.WIRING: "impianto", TutorialStep.GRID: "rete", TutorialStep.BUILD_QUARTERS: "personale", TutorialStep.RECRUIT_PILOTS: "personale",
	TutorialStep.ASSIGN_PILOTS: "robot", TutorialStep.ASSIGN_LAUNCH_CREW: "robot", TutorialStep.BUILD_THESIS_ROOM: "tesi",
	TutorialStep.STAFF_ROOMS: "personale", TutorialStep.ECONOMY: "fondi", TutorialStep.DEFENSE: "allarmi",
	TutorialStep.GROWTH: "inizio",
}

## Spiegazione del passo BUILD_THESIS_ROOM per ogni Tesi che ha una stanza indispensabile
const THESIS_ROOM_INSTRUCTIONS := {
	GameData.EnergyType.FOTONICA: "Con la Fotonica i Generatori di notte non producono: costruisci un Accumulatore e collegalo. Si carica di giorno e alimenta la base di notte.",
	GameData.EnergyType.NUCLEARE: "Con il Nucleare i Generatori producono Scorie: costruisci un Deposito Scorie e collegalo per smaltirle, o rischi radiazioni e meltdown.",
	GameData.EnergyType.PSICOTRONICA: "Con la Psicotronica il reattore si nutre delle menti: costruisci un Bar e collegalo. Ogni livello protegge 4 persone; senza abbastanza Bar lo Stress sale e chi arriva a 90 impazzisce.",
	GameData.EnergyType.QUANTISTICA: "Con la Quantistica la base è soggetta ad anomalie: stanze che si scambiano di posto e gravità invertita. Costruisci uno Stabilizzatore e collegalo: riduce le anomalie e rende l'energia più regolare.",
	GameData.EnergyType.XENOBIOLOGIA: "Con la Xeno-Biologia i Generatori vanno nutriti di Biomassa: costruisci una Serra e collegala prima che la scorta finisca. Non accumularne troppa: attira parassiti."
}


## Gli hangar che vuole il Robot scelto, e perché.
static func hangars_text() -> String:
	match GameState.robot.archetype if GameState.robot != null else GameData.RobotArchetype.TITANO_SOLITARIO:
		GameData.RobotArchetype.SQUADRA_COMBINATA:
			return "Ogni Pilota ha la sua navicella, e ogni navicella il suo hangar: piccolo ed economico. Il Robot non ne ha uno suo, perché si forma in volo."
		GameData.RobotArchetype.MODULARE_MAGNETICO:
			return "Basta un hangar piccolo: da lì parte la navicella del Pilota, e da lì i Tecnici Hangar lanciano i pezzi del Robot."
	return "Servono due hangar: quello grande per il Titano, alto tre piani, e uno piccolo per la navicella con cui il Pilota lo raggiunge."


func set_staff_manager(sm: StaffManager) -> void:
	_staff_manager = sm


## Attiva la guida: da qui in poi segue le modifiche a stanze e personale.
## Se il tutorial risulta già completato (o saltato) non fa nulla.
func start() -> void:
	if GameState.tutorial_completed:
		current_step = TutorialStep.COMPLETE
		return
	# Una partita ripresa con la base già avviata non ricomincia dalle presentazioni
	if current_step == TutorialStep.WELCOME and GameState.base_graph != null and not GameState.base_graph.nodes.is_empty():
		current_step = TutorialStep.BUILD_POWER
	GameState.room_changed.connect(_update)
	GameState.staff_changed.connect(_update)
	step_changed.emit(current_step)
	_update()


## Interrompe la guida: la partita prosegue identica, senza indicazioni.
func skip() -> void:
	_complete()


## «Ho capito»: chiude un passo che spiega soltanto.
func acknowledge() -> void:
	if not is_info():
		return
	current_step = (current_step + 1) as TutorialStep
	if current_step == TutorialStep.COMPLETE:
		_complete()
		return
	step_changed.emit(current_step)
	_update()


func is_complete() -> bool:
	return current_step == TutorialStep.COMPLETE


## Vero se il passo spiega soltanto, e aspetta «Ho capito».
func is_info() -> bool:
	return current_step in INFO_STEPS


func get_title() -> String:
	return TITLES.get(current_step, "")


func get_page() -> String:
	return PAGES.get(current_step, "inizio")


## I passi di questa partita (senza quelli che non servono) e a che punto siamo: [3, 13].
func progress() -> Array:
	var steps := []
	for step in TutorialStep.values():
		if step == TutorialStep.COMPLETE or (step == TutorialStep.ASSIGN_LAUNCH_CREW and _required_support() == 0) \
				or (step == TutorialStep.BUILD_THESIS_ROOM and not GameData.THESIS_ROOMS.has(GameState.energy_type)):
			continue
		steps.append(step)
	return [maxi(steps.find(current_step), 0) + 1, steps.size()]


## Perché farlo, e come funziona.
func get_explanation() -> String:
	return explain(current_step)


func get_current_instruction() -> String:
	var text: String = INSTRUCTIONS.get(current_step, "")
	if current_step == TutorialStep.BUILD_THESIS_ROOM and GameData.THESIS_ROOMS.has(GameState.energy_type):
		text = "Costruisci: %s." % StaffRules.room_name(GameData.THESIS_ROOMS[GameState.energy_type])
	match current_step:
		TutorialStep.BUILD_ROOMS:
			var names: Array[String] = []
			for type in get_missing_rooms():
				names.append(StaffRules.room_name(type))
			text += " (mancano: %s)" % ", ".join(names)
		TutorialStep.BUILD_HANGARS:
			var needed := get_missing_hangars()
			var names := {}
			for type: int in needed:
				names[StaffRules.room_name(type)] = names.get(StaffRules.room_name(type), 0) + 1
			text += " (mancano: %s)" % ", ".join(names.keys().map(func(n): return n if names[n] == 1 else "%d %s" % [names[n], n]))
		TutorialStep.BUILD_QUARTERS:
			text += " (letti: %d su %d)" % [_staff_capacity(), _crew_size()]
		TutorialStep.RECRUIT_PILOTS:
			text += " (%d su %d)" % [_pilot_count(), _required_pilots()]
		TutorialStep.ASSIGN_PILOTS:
			text += " (%d su %d)" % [GameState.robot.assigned_pilots.size(), _required_pilots()]
		TutorialStep.ASSIGN_LAUNCH_CREW:
			text += " (%d su %d)" % [CombatManager.count_launch_technicians(), _required_support()]
		TutorialStep.STAFF_ROOMS:
			var missing: Array[String] = []
			for room in StaffRules.unstaffed_rooms():
				missing.append("%s → %s" % [StaffRules.room_name(room.type), StaffRules.ROLE_NAMES[StaffRules.worker_role(room.type)]])
			text += " (mancano: %s)" % ", ".join(missing)
	return text


## Tipi di stanza della base minima non ancora presenti.
func get_missing_rooms() -> Array:
	return REQUIRED_ROOMS.filter(func(type): return _count_rooms(type) == 0)


## Gli hangar che mancano per lanciare (un tipo può comparire più volte).
func get_missing_hangars() -> Array:
	if GameState.robot == null:
		return []
	var missing := LaunchBays.needed_rooms(GameState.robot)
	for room: RoomData in GameState.base_graph.nodes.values():
		missing.erase(room.type)
	return missing


## Avanza finché i passi risultano già soddisfatti dallo stato di gioco.
func _update() -> void:
	if is_complete():
		return
	var advanced := false
	while current_step != TutorialStep.COMPLETE and _is_step_done(current_step):
		current_step = (current_step + 1) as TutorialStep
		advanced = true
	if current_step == TutorialStep.COMPLETE:
		_complete()
	elif advanced:
		step_changed.emit(current_step)


func _is_step_done(step: TutorialStep) -> bool:
	match step:
		TutorialStep.WELCOME:
			# Chi costruisce subito ha già capito da dove si comincia
			return GameState.base_graph != null and not GameState.base_graph.nodes.is_empty()
		TutorialStep.BUILD_POWER:
			return _count_rooms(RoomData.RoomType.GENERATORE) > 0
		TutorialStep.BUILD_ROOMS:
			return get_missing_rooms().is_empty()
		TutorialStep.BUILD_HANGARS:
			return get_missing_hangars().is_empty()
		TutorialStep.WIRING:
			return not AdvisorManager.someone_unplugged()
		TutorialStep.GRID:
			return _count_rooms(RoomData.RoomType.GENERATORE) >= REQUIRED_GENERATORS and not AdvisorManager.generators_apart()
		TutorialStep.BUILD_QUARTERS:
			return _staff_capacity() >= _crew_size()
		TutorialStep.RECRUIT_PILOTS:
			return _pilot_count() >= _required_pilots()
		TutorialStep.ASSIGN_PILOTS:
			return GameState.robot.assigned_pilots.size() >= _required_pilots()
		TutorialStep.ASSIGN_LAUNCH_CREW:
			return CombatManager.count_launch_technicians() >= _required_support()
		TutorialStep.BUILD_THESIS_ROOM:
			return not GameData.THESIS_ROOMS.has(GameState.energy_type) \
				or _count_rooms(GameData.THESIS_ROOMS[GameState.energy_type]) > 0
		TutorialStep.STAFF_ROOMS:
			return StaffRules.unstaffed_rooms().is_empty()
	return false


func _complete() -> void:
	if GameState.room_changed.is_connected(_update):
		GameState.room_changed.disconnect(_update)
		GameState.staff_changed.disconnect(_update)
	current_step = TutorialStep.COMPLETE
	GameState.tutorial_completed = true
	step_changed.emit(current_step)
	tutorial_completed.emit()


func _required_pilots() -> int:
	return GameState.robot.get_required_pilots() if GameState.robot != null else 0


func _count_rooms(type: RoomData.RoomType) -> int:
	if GameState.base_graph == null:
		return 0
	return GameState.base_graph.nodes.values().filter(func(r): return r.type == type).size()


## Tecnici Hangar di lancio richiesti (solo Modulare Magnetico).
func _required_support() -> int:
	return GameState.robot.get_required_support() if GameState.robot != null else 0


## Persone da alloggiare: Piloti, Tecnici di lancio e personale minimo delle stanze.
func _crew_size() -> int:
	return GameState.starting_staff(GameState.robot, GameState.energy_type) if GameState.robot != null else 0


func _staff_capacity() -> int:
	return _staff_manager.get_max_capacity() if _staff_manager != null else 0


func _pilot_count() -> int:
	return GameState.staff.filter(func(s): return s.role == StaffData.Role.PILOTA).size()
