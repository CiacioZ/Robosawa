# canteen.gd - La Mensa: finito il turno si va tutti a mangiare (2026-12-31)
# Sono Schedule.MEAL_HOURS ore fisse, uguali per tutti, prima di svago, studio e sonno: nel pannello
# degli orari non si toccano. Chi fa lo stesso turno ci arriva insieme, quindi contano i posti (con metà
# del personale di notte basta una Mensa più piccola). Chi non trova posto, o la trova al buio, mangia
# in camera: da FEW persone in su gli sale lo Stress. Chi mangia insieme fa amicizia, ma chi non si
# sopporta può litigare (RelationsManager). Chi ci va, e quando, lo decide ShiftManager.
class_name Canteen
extends RefCounted

const FEW := 10                  # finché si è di meno, se ne fa a meno
const SEATS := 8
const SEATS_PER_LEVEL := 4       # in più per ogni livello oltre il primo
# A ogni ora di pasto. Lo Stress del lavoro (WellbeingManager) non basta a toglierlo: ci vuole anche lo svago
const RELIEF := 1                # Stress che passa a tavola…
const REST := 2                  # …e Stanchezza
const ALONE := 4                 # Stress di chi mangia in camera
const TOGETHER := 2              # relazione tra chi mangia insieme e va d'accordo
const QUARREL := 0.003           # quanto spesso litigano due che non si sopportano


static func seats_of(level: int) -> int:
	return SEATS + SEATS_PER_LEVEL * (level - 1)


## Le Mense della base, anche quelle fuori uso.
static func rooms() -> Array:
	return [] if GameState.base_graph == null else GameState.base_graph.nodes.values().filter(func(r): return r.type == RoomData.RoomType.MENSA)


## In questa stanza adesso si mangia davvero.
static func serves(room: RoomData) -> bool:
	return room != null and ShiftManager.room_helps(room, ShiftManager.Break.PASTO)


## Posti a tavola in tutta la base, adesso.
static func seats() -> int:
	return rooms().filter(serves).reduce(func(sum, r): return sum + seats_of(r.level), 0)


## In pochi ci si arrangia: mangiare in camera non pesa a nessuno.
static func is_needed() -> bool:
	return GameState.staff.size() >= FEW


## Chi va a mangiare a una certa ora, secondo gli orari.
static func eaters(hour: int) -> Array:
	return GameState.staff.filter(func(s): return ShiftManager.has_schedule(s) and Schedule.task_at(s, hour) == Schedule.EAT)


## L'ora in cui si è di più a tavola: { hour, people }.
static func peak() -> Dictionary:
	var best := { "hour": 0, "people": 0 }
	for hour in Schedule.HOURS:
		var people := eaters(hour).size()
		if people > best["people"]:
			best = { "hour": hour, "people": people }
	return best


## Quanti restano senza posto nell'ora di punta.
static func left_out() -> int:
	return maxi(peak()["people"] - seats(), 0)


## In che ordine ci si siede: ogni giorno comincia un altro, così non resta fuori sempre lo stesso.
static func queue(hungry: Array) -> Array:
	if hungry.is_empty():
		return []
	var first := (GameState.day_cycle / Schedule.HOURS * 3) % hungry.size()
	return hungry.slice(first) + hungry.slice(0, first)


## Le tavolate della giornata: «Alle 18:00 ci vanno in 9.»; vuoto se non ci va nessuno.
static func sittings() -> Array[String]:
	var lines: Array[String] = []
	for hour in Schedule.HOURS:
		var now := eaters(hour)
		var before := eaters(posmod(hour - 1, Schedule.HOURS))
		var arriving: int = now.filter(func(s): return s not in before).size()
		if arriving > 0:
			lines.append("Alle %s %s." % [Schedule.clock(hour), "ci va una persona" if arriving == 1 else "ci vanno in %d" % arriving])
	return lines


## Per la scheda della stanza.
static func describe() -> String:
	var lines := sittings()
	if lines.is_empty():
		return "Nessuno ha ancora un turno: ci andranno finito il lavoro."
	var text := " ".join(lines)
	var out := left_out()
	if out > 0:
		text += "\n⚠ Nell'ora di punta %s senza posto: %s in camera%s." % ["uno resta" if out == 1 else "in %d restano" % out,
			"mangia" if out == 1 else "mangiano", ", e %s sale lo Stress" % ("gli" if out == 1 else "a loro") if is_needed() else ""]
	return text
