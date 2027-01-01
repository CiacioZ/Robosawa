# shift_manager.gd - Chi va dove, ora per ora
# A ogni ciclo (un'ora) ognuno fa quello che prevede il suo orario (Schedule): al posto di lavoro,
# in Mensa (o a mangiare in camera, se non c'è posto), in una stanza ricreativa, in Addestramento, a dormire negli Alloggi. Vale per chi ha un posto
# (StaffData.post_room_id) e per i Piloti del Robot, che di turno aspettano nell'Hangar se non
# hanno un posto loro.
# Qualche volta l'orario non conta:
#   Salute bassa o trauma → Infermeria (con un Medico), finché non è guarito e sereno
#   sfinito o a un passo dal crollo → dorme, o si rilassa, finché non si è ripreso un po'
#   molto stressato e non stanco → passa in una stanza ricreativa anche le ore di sonno
#   allarme → i Tecnici Hangar, e chi sta alla regia della Sala trasmissioni, rientrano e restano al loro posto
#   scelto per studiare un prigioniero → nelle ore di lavoro va nella Cella invece che al suo posto (Prison)
#   Manutentore mandato a riparare una stanza → non stacca finché non ha finito
#   mandato a mano in una stanza di cura → ci resta finché non si è ripreso
# Chi impazzisce (Psicotronica) va in una stanza relax finché non si calma.
# Fuori turno, o in Infermeria, non si conta come addetto (StaffRules.workers).
class_name ShiftManager
extends Node

## Che cosa fa chi non è al lavoro. Nuove voci sempre in coda: i salvataggi tengono il numero
enum Break { NONE, RIPOSO, RELAX, CURE, STUDIO, PASTO }

const REST_UNTIL := 20       # Stanchezza e
const RELAX_UNTIL := 30      # Stress a cui torna chi era stato mandato a mano
const EXHAUSTED := 95        # Stanchezza che fa crollare dal sonno
const BREAKDOWN := 95        # Stress che fa staccare chiunque
const BETTER := 70           # finché non scendono sotto questi valori (Stanchezza,
const CALMER := 40           # Stress) non si torna al lavoro
const RELAX_AT := 70         # Stress con cui non si prende sonno: chi non è stanco si svaga ancora
const NOT_TIRED := 40
const CURE_AT := 50          # Salute sotto cui si va in Infermeria
const CURE_UNTIL := 90

const BREAK_NAMES := { Break.RIPOSO: "dorme", Break.RELAX: "si svaga", Break.CURE: "si cura", Break.STUDIO: "si allena", Break.PASTO: "mangia" }
const TASK_BREAKS := { "": Break.NONE, Schedule.EAT: Break.PASTO, Schedule.SLEEP: Break.RIPOSO, Schedule.PLAY: Break.RELAX, Schedule.STUDY: Break.STUDIO }


## Un ciclo: ognuno va dove deve essere. Ritorna { left: [testo], back: [testo] } per chi vuole raccontarlo.
func on_cycle() -> Dictionary:
	var report := { "left": [], "back": [] }
	if GameState.base_graph == null:
		return report
	var changed := false
	var moves := []
	var hungry := []
	for s: StaffData in GameState.staff:
		_forget_missing_post(s)
		if s.catatonic_cycles > 0 or not has_schedule(s):
			continue
		var goal := _what_now(s)
		if goal != s.on_break or not _in_the_right_place(s):
			(hungry if goal == Break.PASTO else moves).append([s, goal])
	# A tavola non si siede sempre per primo lo stesso
	for move: Array in moves + Canteen.queue(hungry):
		var s: StaffData = move[0]
		var goal: Break = move[1]
		var before := s.assigned_room_id
		var was := s.on_break
		_send(s, goal)
		if s.on_break != was or s.assigned_room_id != before:
			changed = true
			if s.on_break == Break.NONE:
				report["back"].append(s.name)
			elif was == Break.NONE:
				report["left"].append("%s %s" % [s.name, BREAK_NAMES[s.on_break]])
	if changed:
		GameState.staff_changed.emit()
		GameState.room_changed.emit()
	return report


## L'allarme, o un lancio deciso da noi: chi serve al lancio corre al suo posto.
func recall_hangar_crew() -> void:
	var changed := false
	for s: StaffData in GameState.staff:
		if _is_on_call(s) and s.on_break not in [Break.NONE, Break.CURE] and s.catatonic_cycles == 0 and not s.mad:
			_send(s, Break.NONE)
			changed = true
	if changed:
		GameState.staff_changed.emit()
		GameState.room_changed.emit()


## Testo breve per l'interfaccia, es. "dorme, poi torna a Generatore". Vuoto se è al lavoro.
static func describe(s: StaffData) -> String:
	if s.on_break == Break.NONE:
		return "studia il prigioniero, nella Cella" if Prison.is_scholar(s) else ""
	var text: String = BREAK_NAMES[s.on_break]
	var post: RoomData = GameState.base_graph.nodes.get(s.post_room_id)
	if post != null:
		text += ", poi torna a %s" % StaffRules.room_name(post.type)
	return text


## Segue un orario chi ha un posto di lavoro o d'attesa e chi è del Robot; anche chi, senza un
## lavoro, è stato messo in Addestramento: è il suo posto, studia a tempo pieno. Chi è stato
## lasciato in un'altra stanza per le persone, o non ha incarichi, resta dov'è.
static func has_schedule(s: StaffData) -> bool:
	if s.mad:
		return true
	var post: RoomData = GameState.base_graph.nodes.get(s.post_room_id)
	if post != null:
		return post.type not in RoomData.CARE_ROOMS or StaffRules.is_worker(s, post) \
			or post.type == RoomData.RoomType.ADDESTRAMENTO
	return s.assigned_to_robot


# --- Che cosa deve fare adesso ---

func _what_now(s: StaffData) -> Break:
	if s.mad:
		return Break.RELAX if _find_room(s, Break.RELAX) != -1 else s.on_break as Break
	if _needs_cure(s) and _find_room(s, Break.CURE) != -1:
		return Break.CURE
	if s.by_hand and not _recovered(s):
		return s.on_break as Break
	if WorldManager.is_alarm() and _is_on_call(s):
		return Break.NONE
	if _is_repairing(s) and s.stanchezza < EXHAUSTED:
		return Break.NONE
	if s.stanchezza >= (BETTER if s.on_break == Break.RIPOSO else EXHAUSTED):
		return Break.RIPOSO
	if s.stress >= BREAKDOWN or (s.collapsed and s.stress >= CALMER):
		if _find_room(s, Break.RELAX) != -1:
			s.collapsed = true
			return Break.RELAX
	s.collapsed = false
	var plan: Break = TASK_BREAKS[Schedule.task_at(s)]
	if plan == Break.RIPOSO and s.stress >= RELAX_AT and s.stanchezza < NOT_TIRED and _find_room(s, Break.RELAX) != -1:
		return Break.RELAX
	return plan


## Ferito, o traumatizzato (un Pilota traumatizzato crolla in combattimento). Chi si sta già
## curando resta finché non è guarito.
func _needs_cure(s: StaffData) -> bool:
	if s.on_break == Break.CURE:
		return s.salute < CURE_UNTIL or s.trauma >= StaffData.SHAKEN
	return s.salute < CURE_AT or s.is_traumatized()


## Mandato a mano: si è ripreso abbastanza da tornare all'orario?
func _recovered(s: StaffData) -> bool:
	match s.on_break:
		Break.RIPOSO:
			return s.stanchezza <= REST_UNTIL
		Break.RELAX:
			return s.stress <= RELAX_UNTIL
		Break.CURE:
			return s.salute >= CURE_UNTIL and s.trauma < StaffData.SHAKEN
		Break.STUDIO:
			return s.stanchezza >= BETTER or Schedule.nothing_to_learn(s)
	return true


## È stato mandato in una stanza rovinata, dove non lavora: ci resta finché non è a posto.
static func _is_repairing(s: StaffData) -> bool:
	var post: RoomData = GameState.base_graph.nodes.get(s.post_room_id)
	return post != null and s.role == StaffData.Role.MANUTENTORE_BASE and not StaffRules.is_worker(s, post) \
		and post.type not in RoomData.CARE_ROOMS and (post.hp < post.max_hp or post.flooded or post.breached)


## Quando suona l'allarme si alza anche se dorme: i Tecnici negli hangar, e chi manda in onda la diretta.
static func _is_on_call(s: StaffData) -> bool:
	var post: RoomData = GameState.base_graph.nodes.get(s.post_room_id)
	return (LaunchBays.is_hangar(post) and s.role == StaffData.Role.TECNICO_HANGAR) \
		or (LaunchBays.is_antenna(post) and StaffRules.is_worker(s, post))


# --- Dove si va ---

func _in_the_right_place(s: StaffData) -> bool:
	if s.on_break == Break.NONE:
		return s.assigned_room_id == _work_place(s)
	var room: RoomData = GameState.base_graph.nodes.get(s.assigned_room_id)
	if s.on_break == Break.PASTO:      # chi ha cominciato in camera finisce in camera
		return room == null or room.type != RoomData.RoomType.MENSA or room_helps(room, Break.PASTO)
	if room == null:
		return _find_room(s, s.on_break as Break) == -1
	return room_helps(room, s.on_break as Break)


## Il posto di lavoro; la Cella per chi studia il prigioniero; per un Pilota senza posto il suo hangar,
## accanto alla navicella.
static func _work_place(s: StaffData) -> int:
	if Prison.is_scholar(s):
		return Prison.room().id
	if GameState.base_graph.nodes.has(s.post_room_id):
		return s.post_room_id
	if s.assigned_to_robot and Schedule.enforced:
		var bay: RoomData = GameState.base_graph.nodes.get(LaunchBays.berths().get(s.id, -1)) if LaunchBays.required else null
		if bay != null and not bay.breached:
			return bay.id
		for room: RoomData in GameState.base_graph.nodes.values():
			if room.type == RoomData.RoomType.HANGAR and not room.breached:
				return room.id
	return -1


## Senza posto nella stanza giusta si va a dormire; senza un letto ci si arrangia (nessuna stanza). Chi
## non trova posto in Mensa mangia in camera.
func _send(s: StaffData, goal: Break) -> void:
	if goal == Break.NONE:
		s.on_break = Break.NONE
		s.by_hand = false
		move(s, _work_place(s))
		return
	var room_id := _find_room(s, goal)
	if room_id == -1 and goal == Break.PASTO:
		room_id = _find_room(s, Break.RIPOSO)
	if room_id == -1 and goal in [Break.RELAX, Break.STUDIO]:
		goal = Break.RIPOSO
		room_id = _find_room(s, goal)
	if goal != s.on_break:
		s.by_hand = false
	s.on_break = goal
	if room_id != s.assigned_room_id:
		move(s, room_id)


static func room_helps(room: RoomData, kind: Break) -> bool:
	if not room.is_active or not room.powered or room.flooded or room.breached or room.infested or room.invaded:
		return false
	match kind:
		Break.RIPOSO:
			return room.type == RoomData.RoomType.ALLOGGI
		Break.RELAX:
			return room.type in RoomData.RELAX_ROOMS
		Break.CURE:
			return room.type == RoomData.RoomType.INFERMERIA and StaffRules.is_staffed(room)
		Break.STUDIO:
			return room.type == RoomData.RoomType.ADDESTRAMENTO
		Break.PASTO:
			return room.type == RoomData.RoomType.MENSA
	return false


## Stanza adatta con un posto libero (-1 se non c'è): prima quelle senza persone di carattere
## incompatibile, poi la meno affollata; ogni giorno, a parità, se ne prova un'altra.
func _find_room(s: StaffData, kind: Break) -> int:
	var best := -1
	var best_score := -INF
	for room: RoomData in GameState.base_graph.nodes.values():
		if not room_helps(room, kind):
			continue
		if room.id == s.assigned_room_id:
			return room.id
		var free: int = StaffRules.seats(room) - StaffRules.occupants(room)
		if free <= 0:
			continue
		var clashes: int = GameState.staff.filter(func(o): return o != s and o.assigned_room_id == room.id \
			and not s.is_compatible_with(o)).size()
		var mood := posmod(s.id * 7 + room.id * 5 + GameState.day_cycle / Schedule.HOURS * 3, 11) / 4.0 if kind == Break.RELAX else 0.0
		var score := free + mood - 100.0 * clashes
		if score > best_score:
			best = room.id
			best_score = score
	return best


## Il posto non esiste più (stanza distrutta): la persona resta senza incarico.
func _forget_missing_post(s: StaffData) -> void:
	if s.post_room_id != -1 and not GameState.base_graph.nodes.has(s.post_room_id):
		s.post_room_id = -1


## Sposta la persona senza toccare il suo posto e senza far scattare i diverbi
## (chi va a riposare non cerca la lite).
static func move(s: StaffData, room_id: int) -> void:
	var graph: BaseGraph = GameState.base_graph
	if graph.nodes.has(s.assigned_room_id):
		graph.nodes[s.assigned_room_id].assigned_staff.erase(s.id)
	s.assigned_room_id = room_id
	s.room_cycles = 0
	if graph.nodes.has(room_id) and s.id not in graph.nodes[room_id].assigned_staff:
		graph.nodes[room_id].assigned_staff.append(s.id)
