# staff_rules.gd - Personale minimo e massimo delle stanze
# Le stanze di lavoro non funzionano da sole: serve almeno MIN_WORKERS addetti del
# ruolo giusto, e non ne entrano più di MAX_WORKERS (di più in Guardiola). L'Infermeria cura solo con un
# Medico. Le stanze per le persone (Alloggi, Bar, Biblioteca, Addestramento...)
# funzionano da sole ma hanno un numero massimo di posti. Chi è assegnato a una
# stanza senza esserne l'addetto (Piloti in attesa, Addetti Sicurezza, Manutentori
# che riparano) non conta per il minimo né per il massimo.
# Dal 2026-12-28 ci sono gli orari (Schedule): una stanza può avere un addetto (is_staffed) ma
# nessuno di turno in questo momento (is_manned). Radar, Stabilizzatore, Hangar, Sala trasmissioni, Serra, Deposito
# Scorie e Generatori chiedono solo che un addetto ci sia; il resto va avanti con chi è di turno.
class_name StaffRules
extends RefCounted

const MIN_WORKERS := 1
const MAX_WORKERS := 4          # due per turno (3 fino al 2026-12-28, quando nessuno staccava)
## Nella Guardiola ne stanno di più, e dipende dal livello
const GUARDS_PER_LEVEL := 2
## Resa in più per ogni addetto oltre il primo (produzione, smaltimento, Biomassa, cure)
const EXTRA_WORKER_BONUS := 0.25

## Stanza di lavoro → ruolo che la fa funzionare
const WORKERS := {
	RoomData.RoomType.GENERATORE: StaffData.Role.MANUTENTORE_BASE,
	RoomData.RoomType.FONDERIA: StaffData.Role.MANUTENTORE_BASE,
	RoomData.RoomType.DEPOSITO_SCORIE: StaffData.Role.MANUTENTORE_BASE,
	RoomData.RoomType.LABORATORIO: StaffData.Role.TECNICO_LABORATORIO,
	RoomData.RoomType.SERRA: StaffData.Role.TECNICO_LABORATORIO,
	RoomData.RoomType.STABILIZZATORE: StaffData.Role.TECNICO_LABORATORIO,
	RoomData.RoomType.RADAR: StaffData.Role.TECNICO_LABORATORIO,
	RoomData.RoomType.HANGAR: StaffData.Role.TECNICO_HANGAR,
	RoomData.RoomType.OFFICINA: StaffData.Role.TECNICO_HANGAR,
	RoomData.RoomType.INFERMERIA: StaffData.Role.MEDICO,
	RoomData.RoomType.GUARDIOLA: StaffData.Role.ADDETTO_SICUREZZA,
	RoomData.RoomType.CANTIERE: StaffData.Role.MANUTENTORE_BASE,
	RoomData.RoomType.ARMERIA: StaffData.Role.TECNICO_HANGAR,
	RoomData.RoomType.SALA_TRASMISSIONI: StaffData.Role.TECNICO_LABORATORIO,
}

## Stanza che funziona da sola, ma dove questo ruolo può lavorare: nell'hangar di una navicella un
## Tecnico la tiene pronta (LaunchBays), e quelli del Modulare ci lanciano i componenti; nella Cella un
## Tecnico di Laboratorio studia il prigioniero (Prison)
const HELPERS := { RoomData.RoomType.HANGAR_NAVICELLA: StaffData.Role.TECNICO_HANGAR,
	RoomData.RoomType.HANGAR_SUPPORTO: StaffData.Role.TECNICO_HANGAR, RoomData.RoomType.CELLA: StaffData.Role.TECNICO_LABORATORIO }

## Posti per livello nelle stanze di cura (nell'Infermeria i Medici non occupano posti)
const SEATS_PER_LEVEL := {
	RoomData.RoomType.ALLOGGI: 4,
	RoomData.RoomType.BAR: 4,
	RoomData.RoomType.BIBLIOTECA: 4,
	RoomData.RoomType.SALA_GIOCHI: 4,
	RoomData.RoomType.GIARDINO_ZEN: 2,
	RoomData.RoomType.INFERMERIA: 4,
	RoomData.RoomType.ADDESTRAMENTO: 3,
}

## Stanza → l'abilità di chi ci lavora che la fa rendere di più o di meno
const SKILLS := {
	RoomData.RoomType.GENERATORE: "efficienza",
	RoomData.RoomType.FONDERIA: "efficienza",
	RoomData.RoomType.DEPOSITO_SCORIE: "efficienza",
	RoomData.RoomType.LABORATORIO: "concentrazione",
	RoomData.RoomType.SERRA: "creativita",
	RoomData.RoomType.OFFICINA: "precisione",
	RoomData.RoomType.ARMERIA: "precisione",
}
const SKILL_AVERAGE := 5
const SKILL_BONUS := 0.04        # per ogni punto sopra (o sotto) la media

## Stanze a cui basta avere un addetto, di turno o no
const ALWAYS_ON := [RoomData.RoomType.GENERATORE, RoomData.RoomType.SERRA, RoomData.RoomType.DEPOSITO_SCORIE,
	RoomData.RoomType.RADAR, RoomData.RoomType.STABILIZZATORE, RoomData.RoomType.HANGAR, RoomData.RoomType.GUARDIOLA,
	RoomData.RoomType.SALA_TRASMISSIONI]

const ROLE_NAMES := {
	StaffData.Role.PILOTA: "Pilota",
	StaffData.Role.TECNICO_HANGAR: "Tecnico Hangar",
	StaffData.Role.MANUTENTORE_BASE: "Manutentore",
	StaffData.Role.ADDETTO_SICUREZZA: "Addetto Sicurezza",
	StaffData.Role.TECNICO_LABORATORIO: "Tecnico di Laboratorio",
	StaffData.Role.MEDICO: "Medico",
}

## Le regole valgono sempre in partita. I test nati prima di queste regole costruiscono
## stanze senza personale: la suite le spegne (tests/pre_run_hook.gd) e le riaccende
## solo dove le verifica.
static var enforced := true


## Quanti addetti ci stanno al massimo.
static func max_workers(room: RoomData) -> int:
	if room.type == RoomData.RoomType.SALA_TRASMISSIONI:      # alla regia ci sta uno solo
		return 1
	return GUARDS_PER_LEVEL * room.level if room.type == RoomData.RoomType.GUARDIOLA else MAX_WORKERS


static func needs_staff(type: int) -> bool:
	return WORKERS.has(type)


## Ruolo che lavora nella stanza (-1 se nessuno).
static func worker_role(type: int) -> int:
	return WORKERS.get(type, HELPERS.get(type, -1))


static func is_worker(staff: StaffData, room: RoomData) -> bool:
	return staff.role == worker_role(room.type)


## È nella stanza a farla funzionare, adesso (e non a curarsi, o a dormire).
static func is_on_duty(s: StaffData, room: RoomData) -> bool:
	return s.assigned_room_id == room.id and is_worker(s, room) and s.on_break == ShiftManager.Break.NONE


## Addetti al lavoro nella stanza in questo momento.
static func workers(room: RoomData) -> Array:
	return [] if worker_role(room.type) == -1 else GameState.staff.filter(func(s): return is_on_duty(s, room))


static func worker_count(room: RoomData) -> int:
	return workers(room).size()


## Addetti che hanno il posto nella stanza, di turno o no.
static func posted_count(room: RoomData) -> int:
	var role := worker_role(room.type)
	return GameState.staff.filter(func(s): return s.role == role \
		and (s.post_room_id == room.id or s.assigned_room_id == room.id)).size()


## Vero se la stanza ha il personale minimo, anche se adesso non è il suo turno (sempre vero
## per le stanze che funzionano da sole).
static func is_staffed(room: RoomData) -> bool:
	return not enforced or not needs_staff(room.type) or posted_count(room) >= MIN_WORKERS


## Vero se c'è qualcuno di turno.
static func is_manned(room: RoomData) -> bool:
	return not enforced or not needs_staff(room.type) or worker_count(room) >= MIN_WORKERS


## Un addetto ce l'ha, ma a quest'ora non lavora nessuno e la stanza è ferma. Radar, Stabilizzatore,
## Hangar e Guardiola restano in servizio lo stesso; gli impianti (Schedule.PLANTS) rallentano soltanto.
static func is_idle(room: RoomData) -> bool:
	return needs_staff(room.type) and room.type not in ALWAYS_ON and not is_manned(room) and is_staffed(room)


## Può lanciare il Robot: ha un Tecnico Hangar che, anche se dorme, all'allarme accorre.
static func can_launch(room: RoomData) -> bool:
	return room.type == RoomData.RoomType.HANGAR and (not enforced or GameState.staff.any(func(s): return is_worker(s, room) \
		and (s.post_room_id == room.id or s.assigned_room_id == room.id) and s.on_break != ShiftManager.Break.CURE \
		and s.catatonic_cycles == 0 and not s.mad))


## Quanto rende la stanza in questa ora: niente se non c'è nessuno di turno, tranne gli impianti,
## che vanno avanti da sé più piano.
static func shift_yield(room: RoomData) -> float:
	if not enforced or not Schedule.enforced or not needs_staff(room.type):
		return 1.0 if is_manned(room) else 0.0
	if Schedule.PLANTS.has(room.type):
		if not is_manned(room):
			return Schedule.PLANTS[room.type][1] if is_staffed(room) else 0.0
		# Col sole si lavora solo di giorno: la resa piena è già quella
		if room.type == RoomData.RoomType.GENERATORE and GameState.energy_type == GameData.EnergyType.FOTONICA:
			return skill_factor(room)
		return Schedule.PLANTS[room.type][0] * skill_factor(room)
	return Schedule.SHIFT_YIELD * skill_factor(room) if is_manned(room) else 0.0


## La resa media di una stanza in tutta la giornata, con gli orari di adesso.
static func daily_yield(room: RoomData) -> float:
	if not enforced or not Schedule.enforced or not needs_staff(room.type):
		return shift_yield(room)
	var hours := Schedule.covered_hours(room)
	if Schedule.PLANTS.has(room.type):
		return (hours * Schedule.PLANTS[room.type][0] + (Schedule.HOURS - hours) * Schedule.PLANTS[room.type][1]) / Schedule.HOURS
	return Schedule.SHIFT_YIELD * hours / Schedule.HOURS


## L'abilità di chi è di turno (SKILLS): +4% per ogni punto sopra 5, −4% per ogni punto sotto.
static func skill_factor(room: RoomData) -> float:
	var crew := workers(room)
	if not SKILLS.has(room.type) or crew.is_empty():
		return 1.0
	var total := 0
	for s: StaffData in crew:
		total += s.stats.get(SKILLS[room.type], SKILL_AVERAGE)
	return 1.0 + SKILL_BONUS * (float(total) / crew.size() - SKILL_AVERAGE)


## Moltiplicatore per gli addetti oltre il primo: +25% ciascuno.
static func crew_multiplier(room: RoomData) -> float:
	return 1.0 + EXTRA_WORKER_BONUS * maxi(worker_count(room) - 1, 0)


## Efficacia delle cure in Infermeria: dipende dalla Medicina del Medico migliore
## (5 → normale, 10 → +50%), più gli altri Medici presenti. Per i traumi conta l'Empatia.
static func medic_factor(room: RoomData, skill := "medicina") -> float:
	var medics := workers(room)
	if medics.is_empty():
		return 1.0
	var best := 0
	for m in medics:
		best = maxi(best, m.stats.get(skill, 5))
	return (0.5 + best / 10.0) * crew_multiplier(room)


## Posti della stanza per chi non ci lavora (-1 = nessun limite).
static func seats(room: RoomData) -> int:
	if room.type == RoomData.RoomType.MENSA:
		return Canteen.seats_of(room.level)
	return SEATS_PER_LEVEL[room.type] * room.level if SEATS_PER_LEVEL.has(room.type) else -1


## Persone che occupano un posto nella stanza (nell'Infermeria i Medici di turno non contano).
static func occupants(room: RoomData) -> int:
	return GameState.staff.filter(func(s): return s.assigned_room_id == room.id and not is_on_duty(s, room)).size()


## Perché la persona non entra nella stanza per motivi di posto ("" se entra).
static func capacity_error(staff: StaffData, room: RoomData) -> String:
	if not enforced or staff.assigned_room_id == room.id or staff.post_room_id == room.id:
		return ""
	if is_worker(staff, room):
		if posted_count(room) >= max_workers(room):
			return "%s al completo: al massimo %d addetti%s" % [room_name(room.type), max_workers(room),
				", poi va potenziata" if room.type == RoomData.RoomType.GUARDIOLA and room.can_upgrade() else ""]
		return ""
	var limit := seats(room)
	if limit >= 0 and occupants(room) >= limit:
		return "%s al completo: %d posti" % [room_name(room.type), limit]
	return ""


## Testo per la scheda della stanza, es. "Addetti: 1/3 Manutentore (minimo 1)".
static func describe(room: RoomData) -> String:
	if room.type == RoomData.RoomType.CELLA:      # ci va da solo chi deve studiare (Prison)
		return ""
	if HELPERS.has(room.type):
		return "Addetti: %d/%d %s (facoltativi)" % [posted_count(room), max_workers(room), ROLE_NAMES[worker_role(room.type)]] \
			if GameState.robot == null or GameState.robot.get_required_support() == 0 or not LaunchBays.required \
				or room.type == RoomData.RoomType.HANGAR_SUPPORTO \
			else "Addetti: %d/%d %s (per lanciare i componenti ne servono %d)" % [posted_count(room), max_workers(room),
				ROLE_NAMES[worker_role(room.type)], GameState.robot.get_required_support()]
	if needs_staff(room.type):
		var posted := posted_count(room)
		var text := "Addetti: %d/%d %s (minimo %d)" % [posted, max_workers(room), ROLE_NAMES[worker_role(room.type)], MIN_WORKERS]
		if posted > 0 and Schedule.enforced:
			text += " · di turno adesso %d" % worker_count(room)
			text += "\nCoperta %d ore su 24" % Schedule.covered_hours(room)
		if room.type == RoomData.RoomType.INFERMERIA:
			text += " · pazienti %d/%d" % [occupants(room), seats(room)]
		return text
	if seats(room) >= 0:
		return "Posti: %d/%d" % [occupants(room), seats(room)]
	return ""


## Personale minimo per far funzionare la base iniziale (due Generatori, Laboratorio,
## Fonderia, hangar, stanza della Tesi), oltre a Piloti e Tecnici di lancio: ruoli da reclutare.
static func base_crew(robot: RobotData, energy: int) -> Array:
	if not enforced:
		return []
	var roles: Array = [StaffData.Role.MANUTENTORE_BASE, StaffData.Role.MANUTENTORE_BASE,
		StaffData.Role.MANUTENTORE_BASE, StaffData.Role.TECNICO_LABORATORIO]
	# L'Hangar del Titano vuole un Tecnico; quelli delle navicelle funzionano da soli
	if robot.get_required_support() < MIN_WORKERS and LaunchBays.needs_robot_hangar(robot):
		roles.append(StaffData.Role.TECNICO_HANGAR)
	if GameData.THESIS_ROOMS.has(energy) and needs_staff(GameData.THESIS_ROOMS[energy]):
		roles.append(worker_role(GameData.THESIS_ROOMS[energy]))
	return roles


## Stanze di lavoro della base senza personale (in partita, a regole accese).
static func unstaffed_rooms() -> Array:
	if GameState.base_graph == null:
		return []
	return GameState.base_graph.nodes.values().filter(func(r): return not is_staffed(r))


static func room_name(type: int) -> String:
	return RoomData.RoomType.keys()[type].capitalize()
