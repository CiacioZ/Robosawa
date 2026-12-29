# staff_manager.gd - Gestisce reclutamento, assegnazione e scoperta del carattere
class_name StaffManager
extends Node

signal diverbio_generated(staff_a: StaffData, staff_b_or_professor: Variant, cause: String)

## Letti per livello di Alloggi: quante persone può ospitare la base
const BEDS_PER_LEVEL := 4

# Nomi casuali per il personale generato
const STAFF_NAMES := [
	"Koji", "Tetsuya", "Sayaka", "Jun", "Shiro", "Ryoma", "Hayato", "Musashi",
	"Akira", "Daijiro", "Michi", "Hikaru", "Shinji", "Asuka", "Rei", "Misato",
	"Amuro", "Char", "Kamille", "Judau", "Uso", "Loran", "Kira", "Athrun"
]


## Recluta un nuovo membro del personale con il ruolo specificato.
## Crea stats casuali, tratti nascosti, sottrae il costo in Fondi.
## Ritorna null se la capacità è piena o le risorse sono insufficienti.
func recruit(role: String) -> StaffData:
	var role_enum := _parse_role(role)
	if role_enum == -1:
		return null

	# Verifica capacità (Req 3.2, 3.8, 3.11)
	if get_current_count() >= get_max_capacity():
		return null

	# Verifica costo in Fondi (Req 3.3-3.7, GDD §2.1)
	var cost: int = StaffData.RECRUIT_COSTS[role_enum]
	if GameState.resources["fondi"] < cost:
		return null

	# Sottrai costo
	GameState.resources["fondi"] -= cost
	GameState.resources_changed.emit()

	# Crea il nuovo membro del personale
	var staff := StaffData.new()
	staff.id = _next_staff_id()
	staff.role = role_enum
	staff.name = _pick_name()

	# Stats casuali nel range [1, 10] (Req 3.3-3.7)
	staff.generate_random_stats()

	# Tratti nascosti (Req 10.1, 10.4)
	staff.generate_random_traits()
	staff.primary_trait_discovered = false
	staff.secondary_trait_discovered = false
	# Periodo di prova: ha appena accettato lo stipendio, non chiede subito l'aumento
	staff.raise_cooldown = StaffEventsManager.RAISE_PROBATION

	# Aggiungi allo stato globale
	GameState.staff.append(staff)
	RelationsManager.init_relations(staff)
	GameState.staff_changed.emit()

	return staff


## Assegna un membro del personale a una stanza, con validazione vincoli ruolo-stanza.
## Ritorna true se l'assegnazione è riuscita, false altrimenti.
## Emette diverbio_generated se personaggi incompatibili sono nella stessa stanza.
## Vincoli (Req 3.14, 3.15):
##   Tecnico_Hangar → HANGAR e OFFICINA
##   Tecnico_Laboratorio → LABORATORIO, SERRA, STABILIZZATORE, RADAR
##   Manutentore_Base → GENERATORE, FONDERIA, DEPOSITO_SCORIE e qualsiasi stanza danneggiata
##   Medico → INFERMERIA
## Le stanze hanno un massimo di addetti e di posti (StaffRules).
##   Addetto_Sicurezza → qualsiasi stanza
##   Pilota → qualsiasi stanza
func assign_to_room(staff: StaffData, room_id: int) -> bool:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not graph.nodes.has(room_id):
		return false

	if assign_error(staff, room_id) != "":
		return false
	var room: RoomData = graph.nodes[room_id]

	# Mandato a mano in una stanza di cura mentre ha un posto di lavoro: è una pausa,
	# e quando si è ripreso torna al suo posto da solo. Altrimenti la stanza diventa
	# il suo posto.
	var post: RoomData = graph.nodes.get(staff.post_room_id)
	if room.type in RoomData.CARE_ROOMS and post != null and post.id != room_id \
			and (post.type not in RoomData.CARE_ROOMS or StaffRules.is_worker(staff, post)):
		staff.on_break = _break_for(room.type)
		staff.by_hand = true
	else:
		# Un posto nuovo: il turno è quello meno coperto
		if staff.post_room_id != room_id and StaffRules.is_worker(staff, room):
			staff.night_shift = Schedule.suggest_night(room, staff)
		staff.post_room_id = room_id
		staff.on_break = ShiftManager.Break.NONE
		staff.by_hand = false

	# Lascia la stanza precedente. Un Pilota del Robot resta nell'equipaggio:
	# la stanza è dove si trova quando suona l'allarme (Scramble Time)
	_leave_room(staff)

	# Assegna alla stanza: il tempo di permanenza riparte da zero
	staff.assigned_room_id = room_id
	staff.room_cycles = 0
	if staff.id not in room.assigned_staff:
		room.assigned_staff.append(staff.id)

	# Controlla incompatibilità con altri nella stessa stanza (Req 3.12)
	_check_incompatibilities_in_room(staff, room_id)

	GameState.staff_changed.emit()
	GameState.room_changed.emit()
	return true


## Perché la persona non può essere assegnata alla stanza ("" se può): ruolo non
## ammesso, oppure stanza al completo (massimo di addetti o di posti).
func assign_error(staff: StaffData, room_id: int) -> String:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not graph.nodes.has(room_id):
		return "Seleziona prima una stanza"
	var room: RoomData = graph.nodes[room_id]
	if not _is_role_allowed_in_room(staff, room):
		return "Questo ruolo non può lavorare in questa stanza"
	return StaffRules.capacity_error(staff, room)


## Pausa che corrisponde a una stanza di cura scelta a mano.
func _break_for(type: int) -> int:
	if type == RoomData.RoomType.INFERMERIA:
		return ShiftManager.Break.CURE
	if type in RoomData.RELAX_ROOMS:
		return ShiftManager.Break.RELAX
	if type == RoomData.RoomType.ADDESTRAMENTO:
		return ShiftManager.Break.STUDIO
	return ShiftManager.Break.RIPOSO


## La stanza non c'è più (distrutta o demolita): chi ci lavorava o ci si trovava resta senza.
static func release_room(room_id: int) -> void:
	for staff in GameState.staff:
		if staff.assigned_room_id == room_id:
			staff.assigned_room_id = -1
		if staff.post_room_id == room_id:
			staff.post_room_id = -1


## Rimuove l'assegnazione di un membro del personale dalla stanza e dal robot.
func unassign(staff: StaffData) -> void:
	_leave_room(staff)
	staff.post_room_id = -1
	staff.on_break = ShiftManager.Break.NONE
	staff.by_hand = false

	# Rimuovi dal robot
	if staff.assigned_to_robot:
		if GameState.robot != null:
			GameState.robot.assigned_pilots.erase(staff.id)
		if SupportShip.is_pilot(staff):
			GameState.support["pilot"] = -1
		staff.assigned_to_robot = false

	GameState.staff_changed.emit()
	GameState.room_changed.emit()


## Assegna un Pilota al Robot per il combattimento (Req 3.15).
## Solo i Piloti possono essere assegnati al Robot.
func assign_to_robot(staff: StaffData) -> bool:
	if staff.role != StaffData.Role.PILOTA:
		return false

	if GameState.robot == null:
		return false

	# Verifica che non sia già al massimo dei piloti richiesti
	var required := GameState.robot.get_required_pilots()
	if GameState.robot.assigned_pilots.size() >= required:
		return false

	# Entra nell'equipaggio restando nella sua stanza (da lì parte all'allarme)
	if SupportShip.is_pilot(staff):
		GameState.support["pilot"] = -1
	staff.assigned_to_robot = true
	if staff.id not in GameState.robot.assigned_pilots:
		GameState.robot.assigned_pilots.append(staff.id)

	GameState.staff_changed.emit()
	return true


## Affida a un Pilota la navicella di supporto (serve il suo hangar). Chi la guidava resta libero;
## chi era sul Robot lo lascia: assigned_to_robot vuol dire «ha un posto su una navicella».
func assign_to_support(staff: StaffData) -> bool:
	if staff.role != StaffData.Role.PILOTA or SupportShip.hangar() == null or SupportShip.is_pilot(staff):
		return false
	var before := SupportShip.pilot()
	if before != null:
		before.assigned_to_robot = false
	if GameState.robot != null:
		GameState.robot.assigned_pilots.erase(staff.id)
	staff.assigned_to_robot = true
	GameState.support["pilot"] = staff.id
	GameState.staff_changed.emit()
	return true


## Lascia la stanza in cui si trova (resta nell'equipaggio del Robot, se ci è).
func leave_room(staff: StaffData) -> void:
	_leave_room(staff)
	staff.post_room_id = -1
	staff.on_break = ShiftManager.Break.NONE
	staff.by_hand = false
	GameState.staff_changed.emit()
	GameState.room_changed.emit()


## Calcola la capacità massima di personale: BEDS_PER_LEVEL × somma livelli di tutti gli ALLOGGI
## (Req 3.11; erano 2 letti per livello prima del personale obbligatorio nelle stanze).
func get_max_capacity() -> int:
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return 0

	var total_alloggi_levels := 0
	for room_id in graph.nodes:
		var room: RoomData = graph.nodes[room_id]
		if room.type == RoomData.RoomType.ALLOGGI:
			total_alloggi_levels += room.level

	return BEDS_PER_LEVEL * total_alloggi_levels


## Ritorna il numero attuale di personale.
func get_current_count() -> int:
	return GameState.staff.size()


## Controlla e rivela i tratti del Carattere dopo i cicli di lavoro (Req 10.4-10.7).
## Dopo 3 cicli → rivela tratto primario.
## Dopo 6 cicli → rivela tratto secondario.
func check_character_discovery(staff: StaffData) -> void:
	staff.check_discovery()


## Vero se la persona sta stabilmente nella stanza: è il suo posto, non è in pausa e
## non ci è entrata solo per ripararla (Manutentore in una stanza che non fa funzionare).
static func is_resident(s: StaffData, room: RoomData) -> bool:
	if s.post_room_id != room.id or s.on_break != ShiftManager.Break.NONE:
		return false
	return not (s.role == StaffData.Role.MANUTENTORE_BASE and not StaffRules.is_worker(s, room))


## Ritorna tutti i membri del personale assegnati a una stanza specifica.
func get_staff_in_room(room_id: int) -> Array[StaffData]:
	var result: Array[StaffData] = []
	for staff in GameState.staff:
		if staff.assigned_room_id == room_id:
			result.append(staff)
	return result


# --- Metodi privati ---

## Toglie il membro del personale dalla stanza in cui si trova.
func _leave_room(staff: StaffData) -> void:
	if staff.assigned_room_id == -1:
		return
	staff.room_cycles = 0
	var graph: BaseGraph = GameState.base_graph
	if graph != null and graph.nodes.has(staff.assigned_room_id):
		graph.nodes[staff.assigned_room_id].assigned_staff.erase(staff.id)
	staff.assigned_room_id = -1

## Nome casuale non ancora in uso. Esauriti i nomi della lista,
## aggiunge un numerale ("Koji II", "Koji III", ...) per restare univoco.
func _pick_name() -> String:
	var used: Array[String] = []
	for s in GameState.staff:
		used.append(s.name)

	var free := STAFF_NAMES.filter(func(n): return n not in used)
	if not free.is_empty():
		return free[randi() % free.size()]

	var base: String = STAFF_NAMES[randi() % STAFF_NAMES.size()]
	for numeral in ["II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]:
		var candidate := "%s %s" % [base, numeral]
		if candidate not in used:
			return candidate
	var n := used.size()
	while "%s %d" % [base, n] in used:
		n += 1
	return "%s %d" % [base, n]


## Primo ID libero: deriva dal personale esistente (equipaggio iniziale, partite caricate).
func _next_staff_id() -> int:
	var max_id := -1
	for s in GameState.staff:
		max_id = maxi(max_id, s.id)
	return max_id + 1


## Converte una stringa ruolo nell'enum Role corrispondente.
## Ritorna -1 se il ruolo non è valido.
func _parse_role(role: String) -> int:
	match role.to_upper():
		"PILOTA":
			return StaffData.Role.PILOTA
		"TECNICO_HANGAR":
			return StaffData.Role.TECNICO_HANGAR
		"MANUTENTORE_BASE":
			return StaffData.Role.MANUTENTORE_BASE
		"ADDETTO_SICUREZZA":
			return StaffData.Role.ADDETTO_SICUREZZA
		"TECNICO_LABORATORIO":
			return StaffData.Role.TECNICO_LABORATORIO
		"MEDICO":
			return StaffData.Role.MEDICO
		_:
			return -1


## Verifica se un ruolo è ammesso in un dato tipo di stanza (Req 3.14, 3.15).
func _is_role_allowed_in_room(staff: StaffData, room: RoomData) -> bool:
	# Stanza squarciata (Stazione Spaziale): entrano solo i Manutentori, per ripararla
	if room.breached:
		return staff.role == StaffData.Role.MANUTENTORE_BASE
	# Alloggi, Bar e Infermeria accolgono tutti per riposare e curarsi
	if room.type in RoomData.CARE_ROOMS:
		return true
	match staff.role:
		StaffData.Role.TECNICO_HANGAR:
			# In Hangar lanciano il Robot, in Officina lo riparano più in fretta
			return LaunchBays.is_hangar(room) or room.type == RoomData.RoomType.OFFICINA
		StaffData.Role.TECNICO_LABORATORIO:
			# Laboratorio, Serra, Stabilizzatore e Radar: le stanze che fa funzionare
			return StaffRules.is_worker(staff, room)
		StaffData.Role.MANUTENTORE_BASE:
			# Fa funzionare Generatore, Fonderia e Deposito Scorie, e può essere
			# assegnato a qualsiasi stanza danneggiata o allagata (pompe)
			return StaffRules.is_worker(staff, room) or room.hp < room.max_hp or room.flooded
		StaffData.Role.MEDICO:
			# Lavora solo in Infermeria (stanza di cura, ammessa sopra)
			return false
		StaffData.Role.ADDETTO_SICUREZZA:
			# Può essere assegnato a qualsiasi stanza
			return true
		StaffData.Role.PILOTA:
			# Può essere assegnato a qualsiasi stanza
			return true
		_:
			return false


## Controlla incompatibilità tra il nuovo staff e gli altri nella stessa stanza.
## Emette diverbio_generated per ogni coppia incompatibile (Req 3.12).
## Litiga solo chi ci sta stabilmente (vedi is_resident): un Manutentore che entra a
## riparare o chi passa per una pausa non litiga, né con loro litigano gli altri
## (chi fa l'altro turno non lo incontra nemmeno). (2026-11-13: con il personale obbligatorio ogni riparazione faceva crollare l'Armonia).
func _check_incompatibilities_in_room(new_staff: StaffData, room_id: int) -> void:
	var room: RoomData = GameState.base_graph.nodes.get(room_id)
	if room == null or not is_resident(new_staff, room):
		return
	var others := get_staff_in_room(room_id)
	for other in others:
		if other.id == new_staff.id or not is_resident(other, room) or (Schedule.enforced and other.night_shift != new_staff.night_shift):
			continue
		if not new_staff.is_compatible_with(other):
			diverbio_generated.emit(new_staff, other, "Caratteri incompatibili nella stessa stanza")
