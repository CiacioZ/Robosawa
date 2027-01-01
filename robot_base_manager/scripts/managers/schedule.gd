# schedule.gd - Gli orari del personale (2026-12-28, idea dell'utente)
# La giornata è di 24 ore, una per ciclo di produzione (due minuti veri). Ognuno ha un turno, di
# giorno o di notte, che comincia con 12 ore di lavoro; le altre 12 sono libere. Prima si mangia, due
# ore uguali per tutti (Canteen), poi SPLIT_HOURS si dividono tra ricreazione, addestramento e sonno, in
# quest'ordine. Si decidono per ruolo (GameState.schedules) o per una persona sola (StaffData.schedule).
# - Se manca la stanza per un'attività, quelle ore si dormono.
# - Se la somma è meno di SPLIT_HOURS, il resto sono straordinari: si lavora di più, in coda al
#   turno, ma costa più stanchezza e più stress.
# Una stanza va avanti quando c'è qualcuno di turno: con due addetti, uno di giorno e uno di
# notte, non si ferma mai (gli impianti, PLANTS, rallentano soltanto). Chi fa che cosa e quando lo decide ShiftManager.
class_name Schedule
extends RefCounted

const HOURS := 24
const FREE_HOURS := 12
const MEAL_HOURS := 2                          # dieci secondi veri: il tempo di arrivarci e sedersi
const SPLIT_HOURS := FREE_HOURS - MEAL_HOURS   # quelle che si decidono
const EAT := "mensa"
const SLEEP := "sonno"
const PLAY := "ricreazione"
const STUDY := "addestramento"
const TASKS := [PLAY, STUDY, SLEEP]            # nell'ordine in cui si fanno
const NAMES := { SLEEP: "Sonno", PLAY: "Ricreazione", STUDY: "Addestramento", EAT: "Mensa" }
const DEFAULT := { SLEEP: 6, PLAY: 2, STUDY: 2 }
## Ore già pronte da scegliere con un clic
const PRESETS := {
	"Equilibrato": DEFAULT,
	"Studio": { SLEEP: 6, PLAY: 1, STUDY: 3 },
	"Riposo": { SLEEP: 7, PLAY: 3, STUDY: 0 },
	"Straordinari": { SLEEP: 5, PLAY: 1, STUDY: 0 },
}
## La giornata del gioco comincia all'alba
const DAWN := 6

## In una stanza di lavoro con qualcuno di turno la resa oraria è più alta che ai tempi in cui
## l'addetto si riposava solo quando era sfinito: così con una persona sola rende quasi come prima, e
## con due che si danno il cambio parecchio di più (con 1,8 le Leghe e i Dati crescevano della metà).
const SHIFT_YIELD := 1.5
## Gli impianti da cui dipende la vita della base non si fermano mai: senza nessuno di turno rendono
## solo di meno. Se di notte la Serra o il Deposito Scorie si fermassero, i Generatori resterebbero a
## digiuno e le Scorie salirebbero oltre la soglia ogni mattina. Tipo → [con qualcuno, da soli]
const PLANTS := {
	RoomData.RoomType.GENERATORE: [1.25, 0.6],
	RoomData.RoomType.SERRA: [1.2, 0.8],
	RoomData.RoomType.DEPOSITO_SCORIE: [1.2, 0.8],
}

## Falso solo nei test nati prima degli orari: tutti sempre al lavoro
static var enforced := true


static func new_schedules() -> Dictionary:
	var result := {}
	for role: int in StaffData.Role.values():
		result[role] = DEFAULT.duplicate()
	return result


# --- Le ore ---

## Che ora è adesso, da 0 (l'alba) a 23.
static func now() -> int:
	return GameState.day_cycle % HOURS


## "14:00" per un'ora del gioco.
static func clock(hour: int = now()) -> String:
	return "%02d:00" % posmod(hour + DAWN, HOURS)


## Le ore scelte per una persona: le sue, o quelle del suo ruolo.
static func chosen(s: StaffData) -> Dictionary:
	if not s.schedule.is_empty():
		return s.schedule
	return GameState.schedules.get(s.role, DEFAULT)


static func total(hours: Dictionary) -> int:
	return hours[SLEEP] + hours[PLAY] + hours[STUDY]


## Quante ore si possono dare al massimo a un'attività senza passare SPLIT_HOURS in tutto.
static func most(hours: Dictionary, task: String) -> int:
	return SPLIT_HOURS - total(hours) + hours[task]


## Un orario di quando le ore da dividere erano di più: lo svago e il sonno ne cedono una per volta.
static func fitted(hours: Dictionary) -> Dictionary:
	var result := hours.duplicate()
	var turn := 0
	while total(result) > SPLIT_HOURS:
		var task: String = [PLAY, SLEEP][turn % 2]
		if result[task] <= 0:
			task = TASKS.reduce(func(a, b): return a if result[a] >= result[b] else b)
		result[task] -= 1
		turn += 1
	return result


## C'è nella base la stanza per farlo (anche se adesso è piena o al buio).
static func has_room_for(task: String) -> bool:
	if task == SLEEP or GameState.base_graph == null:
		return true
	return GameState.base_graph.nodes.values().any(func(r): return offers(r.type, task))


static func offers(type: int, task: String) -> bool:
	match task:
		SLEEP:
			return type == RoomData.RoomType.ALLOGGI
		PLAY:
			return type in RoomData.RELAX_ROOMS
	return type == RoomData.RoomType.ADDESTRAMENTO


## Le ore come si fanno davvero: quelle senza una stanza diventano sonno.
static func actual(s: StaffData) -> Dictionary:
	var hours := chosen(s).duplicate()
	for task: String in [PLAY, STUDY]:
		if hours[task] > 0 and (not has_room_for(task) or (task == STUDY and not s.stats.is_empty() and nothing_to_learn(s))):
			hours[SLEEP] += hours[task]
			hours[task] = 0
	return hours


static func work_hours(s: StaffData) -> int:
	return HOURS - MEAL_HOURS - total(actual(s)) if enforced else HOURS


static func overtime(s: StaffData) -> int:
	return maxi(work_hours(s) - (HOURS - FREE_HOURS), 0)


## Ora in cui comincia il turno: all'alba o al tramonto.
static func start_of(s: StaffData) -> int:
	return HOURS - FREE_HOURS if s.night_shift else 0


## Che cosa prevede l'orario a una certa ora: "" = lavoro.
static func task_at(s: StaffData, hour: int = now()) -> String:
	if not enforced:
		return ""
	var hours := actual(s)
	var k := posmod(hour - start_of(s), HOURS) - (HOURS - MEAL_HOURS - total(hours))
	if k < 0:
		return ""
	if k < MEAL_HOURS:
		return EAT
	k -= MEAL_HOURS
	for task: String in TASKS:
		if k < hours[task]:
			return task
		k -= hours[task]
	return ""


## Sta facendo gli straordinari: è al lavoro oltre la dodicesima ora.
static func is_overtime(s: StaffData, hour: int = now()) -> bool:
	return enforced and task_at(s, hour) == "" and posmod(hour - start_of(s), HOURS) >= HOURS - FREE_HOURS


# --- Le stanze ---

## Quanti addetti della stanza sono di turno a ogni ora (se nessuno è malato).
static func coverage(room: RoomData) -> PackedInt32Array:
	var result := PackedInt32Array()
	result.resize(HOURS)
	for s: StaffData in posted(room):
		for hour in HOURS:
			if task_at(s, hour) == "":
				result[hour] += 1
	return result


static func covered_hours(room: RoomData) -> int:
	return Array(coverage(room)).filter(func(n): return n > 0).size()


## Chi ha il posto in quella stanza e la fa funzionare.
static func posted(room: RoomData) -> Array:
	return GameState.staff.filter(func(s): return s.post_room_id == room.id and StaffRules.is_worker(s, room))


## Il turno per un nuovo addetto, true = di notte: quello meno coperto, o quello in corso se è il
## primo (così comincia subito). Un Generatore a luce solare di notte non dà niente: lì servono
## tutti di giorno.
static func suggest_night(room: RoomData, newcomer: StaffData) -> bool:
	if room.type == RoomData.RoomType.GENERATORE and GameState.energy_type == GameData.EnergyType.FOTONICA:
		return false
	var others := posted(room).filter(func(s): return s != newcomer)
	if others.is_empty():
		return not GameState.is_daytime()
	var night: int = others.filter(func(s): return s.night_shift).size()
	if others.size() == 2 * night:
		return not GameState.is_daytime()
	return others.size() > 2 * night


## Partite salvate prima degli orari: in ogni stanza ci si divide tra giorno e notte.
static func deal_shifts() -> void:
	for room: RoomData in GameState.base_graph.nodes.values():
		var crew := posted(room)
		for s: StaffData in crew:
			s.night_shift = false
		for i in crew.size():
			crew[i].night_shift = i % 2 == 1 and not (room.type == RoomData.RoomType.GENERATORE \
				and GameState.energy_type == GameData.EnergyType.FOTONICA)


# --- Imparare ---

## Fin dove si migliora con la stanza Addestramento migliore che c'è (0 se non c'è).
static func skill_cap() -> int:
	var best := 0
	if GameState.base_graph != null:
		for room: RoomData in GameState.base_graph.nodes.values():
			if room.type == RoomData.RoomType.ADDESTRAMENTO:
				best = maxi(best, cap_of(room.level))
	return best


static func cap_of(level: int) -> int:
	return mini(5 + level, StaffData.MAX_STAT)


## L'abilità che sta allenando: quella scelta se può ancora salire, altrimenti la più bassa ("" se nessuna).
static func training(s: StaffData, cap: int = skill_cap()) -> String:
	if s.focus != "" and s.stats.get(s.focus, 99) < cap:
		return s.focus
	var lowest := ""
	for stat: String in s.stats:
		if s.stats[stat] < cap and (lowest == "" or s.stats[stat] < s.stats[lowest]):
			lowest = stat
	return lowest


static func nothing_to_learn(s: StaffData) -> bool:
	return training(s) == ""


## Ore di addestramento per il prossimo punto: più si è bravi, più ce ne vuole.
static func hours_needed(value: int) -> int:
	return 4 + value


## "6:00-18:00 lavoro, poi mensa, 2 h svago, 2 h addestramento, 6 h sonno"
static func describe(s: StaffData) -> String:
	var hours := actual(s)
	var work := HOURS - MEAL_HOURS - total(hours)
	var parts: Array[String] = ["%s lavora %s-%s" % ["🌙" if s.night_shift else "☀", clock(start_of(s)), clock(start_of(s) + work)], "mensa %d h" % MEAL_HOURS]
	for task: String in TASKS:
		if hours[task] > 0:
			parts.append("%s %d h" % [NAMES[task].to_lower(), hours[task]])
	var text := " · ".join(parts)
	if work > HOURS - FREE_HOURS:
		text += " (%d h di straordinari)" % (work - HOURS + FREE_HOURS)
	return text
