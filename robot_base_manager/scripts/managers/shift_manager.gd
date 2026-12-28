# shift_manager.gd - Turni automatici: lavoratori e Piloti vanno in pausa da soli
# Chi ha un posto (la stanza in cui lavora o aspetta, StaffData.post_room_id) lo lascia
# quando serve e ci torna quando si è ripreso:
#   Salute bassa o trauma → Infermeria (con un Medico), finché non è guarito e sereno
#   Stress alto    → una stanza relax (Bar, Sala Giochi, Giardino Zen)
#   Stanchezza alta → Alloggi
# In pausa non conta come addetto, quindi nessuno lascia scoperta la propria stanza:
# l'ultimo addetto rimasto al lavoro resta al suo posto anche sfinito (rende meno) e
# stacca solo se è ferito o a un passo dal crollo (Stress a BREAKDOWN_STRESS). Con due
# o tre addetti ci si dà il cambio e la stanza non si ferma mai: per questo conviene
# averne più del minimo. All'allarme il personale dell'Hangar rientra e non va
# in pausa. Chi impazzisce (Psicotronica) va in una stanza relax finché non si calma.
# Con i turni forzati (GameState.forced_shifts, per le emergenze) nessuno va
# in pausa e chi c'è rientra subito, ma lavorare così stressa.
class_name ShiftManager
extends Node

enum Break { NONE, RIPOSO, RELAX, CURE }

const REST_AT := 80          # Stanchezza che manda a riposare
const REST_UNTIL := 20
const RELAX_AT := 70         # Stress che manda in una stanza relax
const RELAX_UNTIL := 30
const BREAKDOWN_STRESS := 95 # Stress che fa staccare anche l'ultimo addetto di una stanza
const CURE_AT := 50          # Salute sotto cui si va in Infermeria
const CURE_UNTIL := 90
const FORCED_STRESS := 1     # Stress a ciclo per chi lavora con i turni forzati

const BREAK_NAMES := { Break.RIPOSO: "riposa", Break.RELAX: "si rilassa", Break.CURE: "si cura" }


## Un ciclo: fa rientrare chi si è ripreso e manda in pausa chi ne ha bisogno.
## Ritorna { left: [testo], back: [testo] } per chi vuole raccontarlo.
func on_cycle() -> Dictionary:
	var report := { "left": [], "back": [] }
	var graph: BaseGraph = GameState.base_graph
	if graph == null:
		return report
	var changed := false
	for s in GameState.staff:
		_forget_missing_post(s)
		if s.catatonic_cycles > 0:
			continue
		# In preda alla follia (Psicotronica) non lavora: va a calmarsi in una stanza relax
		# finché lo Stress non scende (prima restava al suo posto e non guariva mai)
		if s.mad:
			if s.on_break != Break.RELAX and _start_break(s, Break.RELAX):
				report["left"].append("%s %s" % [s.name, BREAK_NAMES[Break.RELAX]])
				changed = true
			continue
		if s.on_break != Break.NONE:
			if GameState.forced_shifts or _recalled_by_alarm(s) or _recovered(s) or not _still_useful(s):
				var next := Break.NONE if GameState.forced_shifts or _recalled_by_alarm(s) else _needed_break(s)
				if next != Break.NONE and _start_break(s, next):
					pass   # da una pausa all'altra (es. dal Bar agli Alloggi)
				else:
					_return_to_post(s)
					report["back"].append(s.name)
				changed = true
			continue
		if not _takes_breaks(s):
			continue
		# Chi ha lasciato il posto senza una pausa (follia passata) ci torna
		if s.assigned_room_id == -1 and graph.nodes.has(s.post_room_id):
			_return_to_post(s)
			changed = true
			continue
		if GameState.forced_shifts:
			if graph.nodes.has(s.assigned_room_id):
				s.stress = mini(s.stress + FORCED_STRESS, 100)
			continue
		if WorldManager.is_alarm() and _at_hangar(s):
			continue
		var needed := _needed_break(s)
		if needed != Break.NONE and _start_break(s, needed):
			report["left"].append("%s %s" % [s.name, BREAK_NAMES[needed]])
			changed = true
	if changed:
		GameState.staff_changed.emit()
		GameState.room_changed.emit()
	return report


## Testo breve per l'interfaccia, es. "in pausa: riposa, poi torna a Generatore".
static func describe(s: StaffData) -> String:
	if s.on_break == Break.NONE:
		return ""
	var text: String = "in pausa: %s" % BREAK_NAMES[s.on_break]
	var post: RoomData = GameState.base_graph.nodes.get(s.post_room_id)
	if post != null:
		text += ", poi torna a %s" % StaffRules.room_name(post.type)
	return text


# --- Chi va in pausa e quando ---

## Va in pausa da solo chi ha un posto di lavoro o d'attesa e i Piloti del Robot.
## Chi è stato messo a mano in una stanza di cura, o non ha incarichi, resta dov'è.
func _takes_breaks(s: StaffData) -> bool:
	var post: RoomData = GameState.base_graph.nodes.get(s.post_room_id)
	if post != null:
		return post.type not in RoomData.CARE_ROOMS
	return s.assigned_to_robot and s.assigned_room_id == -1


func _needed_break(s: StaffData) -> Break:
	var covered := not _last_worker_standing(s)
	if s.salute < CURE_AT and _find_room(s, Break.CURE) != -1:
		return Break.CURE
	# Traumatizzato: un Pilota traumatizzato crolla in combattimento (Catatonia, Berserk).
	# L'ultimo addetto di una stanza non la lascia per il trauma, solo se ferito.
	if s.is_traumatized() and covered and _find_room(s, Break.CURE) != -1:
		return Break.CURE
	if s.stress >= (RELAX_AT if covered else BREAKDOWN_STRESS) and _find_room(s, Break.RELAX) != -1:
		return Break.RELAX
	if s.stanchezza >= REST_AT and covered:
		return Break.RIPOSO
	return Break.NONE


## Vero se è l'ultimo addetto al lavoro nella sua stanza: andando in pausa la fermerebbe.
func _last_worker_standing(s: StaffData) -> bool:
	var post: RoomData = GameState.base_graph.nodes.get(s.post_room_id)
	return post != null and StaffRules.is_worker(s, post) and s.assigned_room_id == post.id \
		and StaffRules.worker_count(post) <= StaffRules.MIN_WORKERS


func _recovered(s: StaffData) -> bool:
	match s.on_break:
		Break.RIPOSO:
			return s.stanchezza <= REST_UNTIL
		Break.RELAX:
			return s.stress <= RELAX_UNTIL
		Break.CURE:
			return s.salute >= CURE_UNTIL and s.trauma < StaffData.SHAKEN
	return true


## La stanza della pausa funziona ancora? (Infermeria rimasta senza Medico, blackout…)
func _still_useful(s: StaffData) -> bool:
	var room: RoomData = GameState.base_graph.nodes.get(s.assigned_room_id)
	return room != null and _room_helps(room, s.on_break)


func _recalled_by_alarm(s: StaffData) -> bool:
	if not WorldManager.is_alarm() or s.on_break == Break.CURE:
		return false
	var post: RoomData = GameState.base_graph.nodes.get(s.post_room_id)
	return post != null and post.type == RoomData.RoomType.HANGAR


func _at_hangar(s: StaffData) -> bool:
	var room: RoomData = GameState.base_graph.nodes.get(s.assigned_room_id)
	return room != null and room.type == RoomData.RoomType.HANGAR


# --- Dove si va in pausa ---

func _room_helps(room: RoomData, kind: Break) -> bool:
	if not room.is_active or not room.powered or room.flooded or room.breached or room.infested or room.invaded:
		return false
	match kind:
		Break.RIPOSO:
			return room.type == RoomData.RoomType.ALLOGGI
		Break.RELAX:
			return room.type in RoomData.RELAX_ROOMS
		Break.CURE:
			return room.type == RoomData.RoomType.INFERMERIA and StaffRules.is_staffed(room)
	return false


## Stanza adatta alla pausa con un posto libero (-1 se non c'è): prima quelle senza
## persone di carattere incompatibile, poi la meno affollata.
func _find_room(s: StaffData, kind: Break) -> int:
	var best := -1
	var best_score := -INF
	for room in GameState.base_graph.nodes.values():
		if not _room_helps(room, kind):
			continue
		if room.id == s.assigned_room_id:
			return room.id
		var free: int = StaffRules.seats(room) - StaffRules.occupants(room)
		if free <= 0:
			continue
		var clashes: int = GameState.staff.filter(func(o): return o != s and o.assigned_room_id == room.id \
			and not s.is_compatible_with(o)).size()
		var score := free - 100.0 * clashes
		if score > best_score:
			best = room.id
			best_score = score
	return best


func _start_break(s: StaffData, kind: Break) -> bool:
	var room_id := _find_room(s, kind)
	if room_id == -1:
		return false
	s.on_break = kind
	move(s, room_id)
	return true


func _return_to_post(s: StaffData) -> void:
	s.on_break = Break.NONE
	move(s, s.post_room_id if GameState.base_graph.nodes.has(s.post_room_id) else -1)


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
