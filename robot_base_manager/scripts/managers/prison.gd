# prison.gd - La Cella di contenimento e i prigionieri (2027-01-01)
# Durante un'incursione si può ordinare alle guardie di prendere vivo un intruso (RaidManager.order_capture):
# una lo porta nella Cella, e lì resta finché non si decide che cosa farne.
# - Studiarlo: un Tecnico di Laboratorio lascia il suo posto per una giornata di lavoro, e da lì in poi il
#   Robot fa più danni contro una famiglia di mostri a scelta (una volta sola per famiglia). Lui resta lì, e si
#   può studiare ancora per un'altra: ogni volta ci vuole una giornata in più, perché ha meno da dire.
# - Consegnarlo all'ONU, che paga in Fondi: la metà, se è già stato studiato. Se ha chiesto un alieno vivo, vale
#   anche per la missione.
# Più resta, più s'impara; ma finché c'è qualcuno dentro la squadra dopo viene a liberarlo, e non aspetta il suo
# turno. La serratura va a corrente: al buio tiene per un ciclo, poi si apre e lui scappa (RaidManager.break_out).
class_name Prison
extends RefCounted

const STUDY_HOURS := 12.0        # una giornata di lavoro di un Tecnico nella media; la volta dopo due, poi tre
const STUDY_BONUS := 0.2         # danni in più del Robot contro la famiglia studiata
const SKILL_AVERAGE := 5         # analisi di un Tecnico nella media
const SKILL_BONUS := 0.06        # quanto va più in fretta per ogni punto in più
## Quanto paga l'ONU: di più se la squadra era forte, e a seconda di chi è
const PRICE := 40
const PRICE_PER_LEVEL := 5
const WORTH := { "ragno": 0.7, "incursore": 1.0, "ariete": 2.0 }
const STUDIED := 0.5             # quanto resta del prezzo se è già stato studiato


## held: chi c'è dentro, { kind, level, hp: da 0 a 1, studied: per quante famiglie è già servito }; si studia
## sempre il primo. family e hours: la famiglia che si sta studiando e le ore già fatte; who: il Tecnico che ci lavora; known: le famiglie già studiate; auto: le guardie prendono vivo
## l'ultimo che resta, senza doverlo dire; dark: da quanti cicli la Cella è al buio.
static func blank() -> Dictionary:
	return { "held": [], "family": "", "hours": 0.0, "who": -1, "known": [], "auto": true, "dark": 0 }


static func state() -> Dictionary:
	return GameState.prison


# --- La stanza ---

## La Cella (null se non c'è): ne basta una.
static func room() -> RoomData:
	if GameState.base_graph == null:
		return null
	for r: RoomData in GameState.base_graph.nodes.values():
		if r.type == RoomData.RoomType.CELLA:
			return r
	return null


## Un prigioniero per livello.
static func places() -> int:
	var cell := room()
	return 0 if cell == null else cell.level


static func held() -> Array:
	return state()["held"] if room() != null else []


static func is_held() -> bool:
	return not held().is_empty()


## La serratura è chiusa: c'è corrente.
static func is_locked() -> bool:
	var cell := room()
	return cell != null and cell.is_active and cell.powered


## Perché nella Cella non si può mettere nessuno ("" se si può). coming: quanti ce ne stanno già portando.
static func hold_error(coming := 0) -> String:
	var cell := room()
	if cell == null:
		return "Serve una Cella"
	if not is_locked():
		return "La Cella è al buio"
	if cell.flooded:
		return "La Cella è allagata"
	if cell.breached:
		return "La Cella è squarciata"
	if held().size() + coming >= places():
		return "La Cella è piena" + (": potenziandola ce ne sta un altro" if cell.can_upgrade() else "")
	return ""


## Chiude dentro un intruso preso vivo. level: quello della sua squadra.
static func lock(unit: Dictionary, level: int) -> void:
	state()["held"].append({ "kind": unit["kind"], "level": level, "hp": clampf(unit["hp"] / maxf(unit["max_hp"], 1.0), 0.1, 1.0),
		"studied": unit.get("studied", 0) })
	state()["dark"] = 0
	GameState.stats["captured"] = int(GameState.stats.get("captured", 0)) + 1


## Escono tutti: liberati, o scappati. Gli appunti di chi li studiava restano.
static func let_out() -> Array:
	var out: Array = state()["held"]
	state()["held"] = []
	state()["who"] = -1
	state()["dark"] = 0
	return out


## La Cella è andata distrutta: chi c'era dentro se l'è filata. Ritorna quanti erano.
static func lose_all() -> int:
	return let_out().size()


# --- Consegnarlo ---

## È già servito per una famiglia: l'ONU lo paga la metà.
static func is_known(prisoner: Dictionary) -> bool:
	return prisoner.get("studied", 0) > 0


static func price(prisoner: Dictionary) -> int:
	return roundi((PRICE + PRICE_PER_LEVEL * prisoner["level"]) * WORTH.get(prisoner["kind"], 1.0) * (STUDIED if is_known(prisoner) else 1.0))


## Perché adesso non si può consegnare ("" se si può).
static func deliver_error() -> String:
	if not is_held():
		return "Non c'è nessuno da consegnare"
	return "Con gli intrusi nella base non viene a prenderlo nessuno" if RaidManager.inside() else ""


## L'ONU lo viene a prendere. Ritorna { funds, mission: testo, vuoto se non c'entrava una missione }.
static func deliver(index := 0) -> Dictionary:
	if deliver_error() != "" or index >= held().size():
		return {}
	var prisoner: Dictionary = held()[index]
	held().remove_at(index)
	var funds := price(prisoner)
	GameState.resources["fondi"] += funds
	GameState.stats["delivered"] = int(GameState.stats.get("delivered", 0)) + 1
	var mission := WorldManager.deliver_alien()
	GameState.resources_changed.emit()
	return { "funds": funds, "mission": mission }


# --- Studiarlo ---

## Le famiglie che si possono scegliere: quelle che si sono già viste, tranne le già studiate.
static func to_study() -> Array:
	return EnemyData.FAMILIES.keys().filter(func(f): return f not in state()["known"] and not EnemyManager.is_new(f))


## Lo studio è cominciato, e dentro c'è ancora qualcuno.
static func is_studying() -> bool:
	return state()["family"] != "" and is_held()


static func study_error(family: String) -> String:
	if not is_held():
		return "Nella Cella non c'è nessuno"
	if family in state()["known"]:
		return "%s: già studiati" % EnemyData.FAMILIES[family]["name"]
	if _pick_scholar() == null:
		return "Serve un Tecnico di Laboratorio che abbia un posto di lavoro"
	return ""


## Comincia, o riprende da dove si era rimasti se la famiglia è la stessa.
static func study(family: String) -> bool:
	if study_error(family) != "":
		return false
	if state()["family"] != family:
		state()["family"] = family
		state()["hours"] = 0.0
	state()["who"] = _pick_scholar().id
	return true


## Il Tecnico che lo sta studiando (null se nessuno).
static func scholar() -> StaffData:
	return RaidManager.staff_by_id(state()["who"]) if is_studying() and state()["who"] >= 0 else null


static func is_scholar(s: StaffData) -> bool:
	return s.id == state()["who"] and is_studying()


static func _can_work(s: StaffData) -> bool:
	return s != null and s.role == StaffData.Role.TECNICO_LABORATORIO and not s.mad and s.catatonic_cycles == 0 \
		and GameState.base_graph.nodes.has(s.post_room_id) and ShiftManager.has_schedule(s)


## Chi ci va: meglio se dal Laboratorio, se è di turno adesso, e il più bravo nelle analisi.
static func _pick_scholar() -> StaffData:
	var best: StaffData = null
	var best_score := -1.0
	for s: StaffData in GameState.staff:
		if not _can_work(s):
			continue
		var post: int = GameState.base_graph.nodes[s.post_room_id].type
		var score: float = s.stats.get("analisi", SKILL_AVERAGE)
		score += 100.0 if post == RoomData.RoomType.LABORATORIO else 0.0 if post == RoomData.RoomType.SALA_TRASMISSIONI else 50.0
		score += 20.0 if Schedule.task_at(s) == "" and s.on_break != ShiftManager.Break.CURE else 0.0
		if score > best_score:
			best = s
			best_score = score
	return best


## Ore di studio che fa in un ciclo chi è al lavoro nella Cella.
static func speed(s: StaffData) -> float:
	return 1.0 + SKILL_BONUS * (s.stats.get("analisi", SKILL_AVERAGE) - SKILL_AVERAGE)


## È nella Cella, ed è di turno.
static func is_at_work(s: StaffData) -> bool:
	return s != null and room() != null and s.assigned_room_id == room().id and s.on_break == ShiftManager.Break.NONE


## Un ciclo: avanza lo studio. Ritorna la famiglia che si è finito di studiare ("" se nessuna).
static func on_cycle() -> String:
	if not is_studying():
		return ""
	if not _can_work(scholar()):
		var other := _pick_scholar()
		state()["who"] = other.id if other != null else -1
	var s := scholar()
	var cell := room()
	if not is_at_work(s) or not is_locked() or cell.flooded or cell.breached or cell.infested or cell.invaded:
		return ""
	state()["hours"] += speed(s)
	if state()["hours"] < hours_needed():
		return ""
	var done: String = state()["family"]
	state()["known"].append(done)
	state()["family"] = ""
	state()["hours"] = 0.0
	state()["who"] = -1
	held()[0]["studied"] += 1
	return done


## Quante ore di studio ci vogliono con chi c'è adesso: una giornata in più per ogni famiglia che ha già dato.
static func hours_needed() -> float:
	return STUDY_HOURS * (1 + held()[0]["studied"] if is_held() else 1)


static func progress() -> float:
	return clampf(state()["hours"] / hours_needed(), 0.0, 1.0)


## Danni del Robot contro questo mostro: di più se la sua famiglia è stata studiata.
static func edge(family: String) -> float:
	return 1.0 + STUDY_BONUS if family in state()["known"] else 1.0


# --- Partite salvate ---

static func from_save(data: Dictionary) -> Dictionary:
	var result := blank()
	for p: Dictionary in data.get("held", []):
		if WORTH.has(p.get("kind", "")):
			result["held"].append({ "kind": str(p["kind"]), "level": int(p.get("level", 1)), "hp": float(p.get("hp", 1.0)), "studied": maxi(int(p.get("studied", 0)), 0) })
	result["known"] = data.get("known", []).filter(func(f): return EnemyData.FAMILIES.has(f))
	if EnemyData.FAMILIES.has(data.get("family", "")) and data["family"] not in result["known"]:
		result["family"] = data["family"]
		result["hours"] = maxf(float(data.get("hours", 0.0)), 0.0)
	result["who"] = int(data.get("who", -1))
	result["auto"] = bool(data.get("auto", true))
	result["dark"] = int(data.get("dark", 0))
	return result


# --- In parole ---

static func name_of(prisoner: Dictionary) -> String:
	return "%s Lv%d" % [RaidManager.KINDS[prisoner["kind"]]["name"], prisoner["level"]]


## «dentro non c'è nessuno», «un prigioniero su 2».
static func describe() -> String:
	var n := held().size()
	return "Dentro non c'è nessuno" if n == 0 else "%s su %d" % ["Un prigioniero" if n == 1 else "%d prigionieri" % n, places()]
