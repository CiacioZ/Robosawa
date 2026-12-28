# staff_rules.gd - Personale minimo e massimo delle stanze
# Le stanze di lavoro non funzionano da sole: serve almeno MIN_WORKERS addetti del
# ruolo giusto, e non ne entrano più di MAX_WORKERS (di più in Guardiola). L'Infermeria cura solo con un
# Medico. Le stanze di cura (Alloggi, Bar, Biblioteca, Sala Giochi, Giardino Zen)
# funzionano da sole ma hanno un numero massimo di posti. Chi è assegnato a una
# stanza senza esserne l'addetto (Piloti in attesa, Addetti Sicurezza, Manutentori
# che riparano) non conta per il minimo né per il massimo.
class_name StaffRules
extends RefCounted

const MIN_WORKERS := 1
const MAX_WORKERS := 3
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
}

## Posti per livello nelle stanze di cura (nell'Infermeria i Medici non occupano posti)
const SEATS_PER_LEVEL := {
	RoomData.RoomType.ALLOGGI: 4,
	RoomData.RoomType.BAR: 4,
	RoomData.RoomType.BIBLIOTECA: 4,
	RoomData.RoomType.SALA_GIOCHI: 4,
	RoomData.RoomType.GIARDINO_ZEN: 2,
	RoomData.RoomType.INFERMERIA: 4,
}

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
	return GUARDS_PER_LEVEL * room.level if room.type == RoomData.RoomType.GUARDIOLA else MAX_WORKERS


static func needs_staff(type: int) -> bool:
	return WORKERS.has(type)


## Ruolo che fa funzionare la stanza (-1 se funziona da sola).
static func worker_role(type: int) -> int:
	return WORKERS.get(type, -1)


static func is_worker(staff: StaffData, room: RoomData) -> bool:
	return staff.role == worker_role(room.type)


## Addetti della stanza: persone assegnate che hanno il ruolo giusto.
static func workers(room: RoomData) -> Array:
	var role := worker_role(room.type)
	if role == -1:
		return []
	return GameState.staff.filter(func(s): return s.assigned_room_id == room.id and s.role == role)


static func worker_count(room: RoomData) -> int:
	return workers(room).size()


## Addetti che hanno il posto nella stanza, compresi quelli in pausa.
static func posted_count(room: RoomData) -> int:
	var role := worker_role(room.type)
	return GameState.staff.filter(func(s): return s.role == role \
		and (s.post_room_id == room.id or s.assigned_room_id == room.id)).size()


## Vero se la stanza ha il personale minimo per funzionare (sempre vero per le stanze
## che funzionano da sole).
static func is_staffed(room: RoomData) -> bool:
	return not enforced or not needs_staff(room.type) or worker_count(room) >= MIN_WORKERS


## Moltiplicatore per gli addetti oltre il primo: +25% ciascuno.
static func crew_multiplier(room: RoomData) -> float:
	return 1.0 + EXTRA_WORKER_BONUS * maxi(worker_count(room) - 1, 0)


## Efficacia delle cure in Infermeria: dipende dalla Medicina del Medico migliore
## (5 → normale, 10 → +50%), più gli altri Medici presenti.
static func medic_factor(room: RoomData) -> float:
	var medics := workers(room)
	if medics.is_empty():
		return 1.0
	var best := 0
	for m in medics:
		best = maxi(best, m.stats.get("medicina", 5))
	return (0.5 + best / 10.0) * crew_multiplier(room)


## Posti della stanza per chi non ci lavora (-1 = nessun limite).
static func seats(room: RoomData) -> int:
	return SEATS_PER_LEVEL[room.type] * room.level if SEATS_PER_LEVEL.has(room.type) else -1


## Persone che occupano un posto nella stanza (nell'Infermeria i Medici non contano).
static func occupants(room: RoomData) -> int:
	return GameState.staff.filter(func(s): return s.assigned_room_id == room.id and not is_worker(s, room)).size()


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
	if needs_staff(room.type):
		var text := "Addetti: %d/%d %s (minimo %d)" % [worker_count(room), max_workers(room),
			ROLE_NAMES[worker_role(room.type)], MIN_WORKERS]
		var away := posted_count(room) - worker_count(room)
		if away > 0:
			text += " · %d in pausa" % away
		if room.type == RoomData.RoomType.INFERMERIA:
			text += " · pazienti %d/%d" % [occupants(room), seats(room)]
		return text
	if seats(room) >= 0:
		return "Posti: %d/%d" % [occupants(room), seats(room)]
	return ""


## Personale minimo per far funzionare la base iniziale (due Generatori, Laboratorio,
## Fonderia, Hangar, stanza della Tesi), oltre a Piloti e Tecnici di lancio: ruoli da reclutare.
static func base_crew(robot: RobotData, energy: int) -> Array:
	if not enforced:
		return []
	var roles: Array = [StaffData.Role.MANUTENTORE_BASE, StaffData.Role.MANUTENTORE_BASE,
		StaffData.Role.MANUTENTORE_BASE, StaffData.Role.TECNICO_LABORATORIO]
	# I Tecnici di lancio del Modulare Magnetico stanno già nell'Hangar
	if robot.get_required_support() < MIN_WORKERS:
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
