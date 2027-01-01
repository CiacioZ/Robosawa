# staff_events_manager.gd - Eventi tra il personale (GDD §4.5)
# Ogni tanto, se ci sono le condizioni, nasce un evento che il Dr. Genesis deve
# risolvere scegliendo un approccio: Autoritario, Empatico o Corruttivo.
#   - Rissa: tra due persone con una relazione pessima che lavorano nella stessa stanza
#     (separarle la evita); poi la coppia ha una tregua di FIGHT_PAIR_COOLDOWN cicli.
#   - Richiesta di aumento: da chi è poco leale ma bravo nel suo lavoro. Al massimo una
#     ogni RAISE_GAP cicli in tutta la base, non nel periodo di prova dei nuovi assunti
#     (RAISE_PROBATION) e, dopo un rifiuto o una promessa, solo dopo RAISE_COOLDOWN
#     (2026-11-21: arrivava una richiesta ogni 2 minuti circa).
#   - Crisi di panico: di chi è molto stressato.
# Le risposte cambiano Lealtà, Relazioni, Stress, Salute, Armonia e Fondi.
# La vista mette in pausa il gioco finché non si sceglie.
class_name StaffEventsManager
extends Node

enum EventType { RISSA, AUMENTO, PANICO }
enum Choice { AUTORITARIO, EMPATICO, CORRUTTIVO }

const EVENT_GAP := 18           # cicli (90 s) minimi tra un evento e il successivo (2026-11-21: erano 45 s)
const EVENT_CHANCE := 0.25      # per ciclo, passato EVENT_GAP, se c'è un evento possibile
# Rissa
const FIGHT_RELATION := 30      # sotto questa relazione due persone possono azzuffarsi
const FIGHT_PAIR_COOLDOWN := 36 # cicli (3 minuti) di tregua per la coppia dopo una rissa
const FIGHT_PUNISH_LOYALTY := 10
const FIGHT_ORDER_HARMONY := 3
const FIGHT_MEDIATION_BASE := 0.5   # + relazione/100: probabilità che la mediazione riesca
const FIGHT_PEACE := 20
const FIGHT_PEACE_LOYALTY := 5
const FIGHT_INJURY := 10
const FIGHT_BRIBE := 20
const FIGHT_BRIBE_LOYALTY := 10
const FIGHT_ENVY := 3           # Lealtà persa dagli altri che vedono pagare
# Richiesta di aumento
const RAISE_LOYALTY := 60       # sotto questa Lealtà, con una statistica da RAISE_SKILL in su
const RAISE_SKILL := 8
const RAISE_REFUSE_LOYALTY := 15
const RAISE_REFUSE_PER_PROMISE := 10
const RAISE_REFUSE_STRESS := 10
const RAISE_PROMISE_LOYALTY := 5
const RAISE_GRANT_LOYALTY := 20
const RAISE_COOLDOWN := 72      # cicli (6 minuti) prima di richiedere dopo un rifiuto o una promessa
const RAISE_GAP := 60           # cicli (5 minuti) minimi tra due richieste di aumento nella base
const RAISE_PROBATION := 60     # cicli (5 minuti) di prova dei nuovi assunti, senza richieste
const RAISE_GRANTED_COOLDOWN := 120
# Crisi di panico
const PANIC_STRESS := 70
const PANIC_PUSH_STRESS := 10
const PANIC_PUSH_LOYALTY := 10
const PANIC_REST_STRESS := 25
const PANIC_REST_LOYALTY := 10
const PANIC_PILLS := 10
const PANIC_PILLS_STRESS := 20
const PANIC_PILLS_INJURY := 10

var _harmony_manager: HarmonyManager
var _staff_manager: StaffManager
var _cycles_since_event := 0
## Tregua delle coppie dopo una rissa: "idA_idB" → cicli rimasti
var _fight_cooldowns := {}
## Cicli dall'ultima richiesta di aumento (pieno all'inizio: decide il periodo di prova)
var _cycles_since_raise := RAISE_GAP


func setup(harmony_manager: HarmonyManager, staff_manager: StaffManager) -> void:
	_harmony_manager = harmony_manager
	_staff_manager = staff_manager


## Un ciclo: forse nasce un evento. rolls: numeri casuali in [0, 1) per i test
## (probabilità, poi scelta dell'evento). Ritorna l'evento o {} (vedi _make_event).
func on_cycle(rolls: Array = []) -> Dictionary:
	for s in GameState.staff:
		s.raise_cooldown = maxi(s.raise_cooldown - 1, 0)
	for key in _fight_cooldowns.keys():
		_fight_cooldowns[key] -= 1
		if _fight_cooldowns[key] <= 0:
			_fight_cooldowns.erase(key)
	_cycles_since_event += 1
	_cycles_since_raise += 1
	if _cycles_since_event < EVENT_GAP:
		return {}
	var candidates := possible_events()
	if candidates.is_empty() or _roll(rolls) >= EVENT_CHANCE:
		return {}
	_cycles_since_event = 0
	var event: Dictionary = candidates[int(_roll(rolls) * candidates.size()) % candidates.size()]
	if event["type"] == EventType.AUMENTO:
		_cycles_since_raise = 0
	return event


## Tutti gli eventi che le condizioni attuali rendono possibili (uno per tipo).
func possible_events() -> Array:
	var events := []
	# Rissa: la coppia con la relazione peggiore, se è sotto la soglia, lavora nella
	# stessa stanza e non è in tregua
	var worst := FIGHT_RELATION
	var pair := []
	for i in range(GameState.staff.size()):
		for j in range(i + 1, GameState.staff.size()):
			var a: StaffData = GameState.staff[i]
			var b: StaffData = GameState.staff[j]
			if a.assigned_room_id == -1 or a.assigned_room_id != b.assigned_room_id \
					or ShiftManager.Break.RIPOSO in [a.on_break, b.on_break] or ShiftManager.Break.PASTO in [a.on_break, b.on_break] \
					or _fight_cooldowns.has(RelationsManager._key(a.id, b.id)):
				continue
			var relation := RelationsManager.get_relation(a.id, b.id)
			if relation < worst:
				worst = relation
				pair = [a, b]
	if not pair.is_empty():
		events.append(_make_event(EventType.RISSA, pair))
	for s in GameState.staff:
		if _cycles_since_raise < RAISE_GAP:
			break
		if s.lealta < RAISE_LOYALTY and s.raise_cooldown == 0 and _best_stat(s) >= RAISE_SKILL:
			events.append(_make_event(EventType.AUMENTO, [s]))
			break
	for s in GameState.staff:
		if s.stress > PANIC_STRESS and not s.mad:
			events.append(_make_event(EventType.PANICO, [s]))
			break
	return events


## Applica la scelta. roll: numero casuale per l'esito della mediazione (dai test).
## Ritorna il testo dell'esito.
func resolve(event: Dictionary, choice: Choice, roll: float = randf()) -> String:
	var staff: Array = event["staff"]
	var text := ""
	match event["type"]:
		EventType.RISSA:
			text = _resolve_fight(staff[0], staff[1], choice, roll)
		EventType.AUMENTO:
			text = _resolve_raise(staff[0], choice)
		EventType.PANICO:
			text = _resolve_panic(staff[0], choice)
	GameState.staff_changed.emit()
	GameState.resources_changed.emit()
	return text


## Vero se la scelta si può permettere (le risposte corruttive costano Fondi).
static func is_affordable(event: Dictionary, choice: Choice) -> bool:
	return GameState.resources.get("fondi", 0) >= event["options"][choice]["cost"]


func _resolve_fight(a: StaffData, b: StaffData, choice: Choice, roll: float) -> String:
	_fight_cooldowns[RelationsManager._key(a.id, b.id)] = FIGHT_PAIR_COOLDOWN
	match choice:
		Choice.AUTORITARIO:
			LoyaltyManager.modify(a, -FIGHT_PUNISH_LOYALTY)
			LoyaltyManager.modify(b, -FIGHT_PUNISH_LOYALTY)
			if _harmony_manager != null:
				_harmony_manager.modify_armonia(FIGHT_ORDER_HARMONY)
			return "Punisci %s e %s: la rissa finisce, ma ti guardano storto." % [a.name, b.name]
		Choice.EMPATICO:
			if roll < FIGHT_MEDIATION_BASE + RelationsManager.get_relation(a.id, b.id) / 100.0:
				RelationsManager.modify(a.id, b.id, FIGHT_PEACE)
				LoyaltyManager.modify(a, FIGHT_PEACE_LOYALTY)
				LoyaltyManager.modify(b, FIGHT_PEACE_LOYALTY)
				return "La mediazione funziona: %s e %s fanno pace." % [a.name, b.name]
			if _harmony_manager != null:
				_harmony_manager.generate_diverbio(a, b, "Rissa")
			a.salute = clampi(a.salute - FIGHT_INJURY, 0, 100)
			b.salute = clampi(b.salute - FIGHT_INJURY, 0, 100)
			return "La mediazione fallisce: %s e %s tornano a picchiarsi." % [a.name, b.name]
		_:
			GameState.resources["fondi"] -= FIGHT_BRIBE
			RelationsManager.modify(a.id, b.id, 5)
			LoyaltyManager.modify(a, FIGHT_BRIBE_LOYALTY)
			LoyaltyManager.modify(b, FIGHT_BRIBE_LOYALTY)
			for other in GameState.staff:
				if other != a and other != b:
					LoyaltyManager.modify(other, -FIGHT_ENVY)
			return "Paghi %s e %s per chiudere la faccenda. Gli altri se ne accorgono." % [a.name, b.name]


func _resolve_raise(s: StaffData, choice: Choice) -> String:
	match choice:
		Choice.AUTORITARIO:
			LoyaltyManager.modify(s, -(RAISE_REFUSE_LOYALTY + RAISE_REFUSE_PER_PROMISE * s.raise_promises))
			s.stress = clampi(s.stress + RAISE_REFUSE_STRESS, 0, 100)
			s.raise_promises = 0
			s.raise_cooldown = RAISE_COOLDOWN
			return "Rifiuti l'aumento a %s." % s.name
		Choice.EMPATICO:
			# La prima promessa rassicura; le successive non convincono più
			if s.raise_promises == 0:
				LoyaltyManager.modify(s, RAISE_PROMISE_LOYALTY)
			s.raise_promises += 1
			s.raise_cooldown = RAISE_COOLDOWN
			return "Prometti un aumento a %s: tornerà a chiederlo." % s.name
		_:
			s.salary_bonus += 1
			LoyaltyManager.modify(s, RAISE_GRANT_LOYALTY)
			s.raise_promises = 0
			s.raise_cooldown = RAISE_GRANTED_COOLDOWN
			return "Concedi l'aumento a %s: ora costa %d💰 a ciclo." % [s.name, s.get_salary()]


func _resolve_panic(s: StaffData, choice: Choice) -> String:
	match choice:
		Choice.AUTORITARIO:
			s.stress = clampi(s.stress + PANIC_PUSH_STRESS, 0, 100)
			LoyaltyManager.modify(s, -PANIC_PUSH_LOYALTY)
			return "Ordini a %s di tornare al lavoro." % s.name
		Choice.EMPATICO:
			if _staff_manager != null:
				_staff_manager.leave_room(s)
			s.stress = clampi(s.stress - PANIC_REST_STRESS, 0, 100)
			LoyaltyManager.modify(s, PANIC_REST_LOYALTY)
			return "Mandi %s a riposare: lascia il suo posto." % s.name
		_:
			GameState.resources["fondi"] -= PANIC_PILLS
			s.stress = clampi(s.stress - PANIC_PILLS_STRESS, 0, 100)
			s.salute = clampi(s.salute - PANIC_PILLS_INJURY, 0, 100)
			return "Dai dei calmanti a %s: torna al lavoro, ma la salute ne risente." % s.name


## Evento pronto per la vista: { type, staff, title, text, options: { Choice: {label, effect, cost} } }.
func _make_event(type: EventType, staff: Array) -> Dictionary:
	var event := { "type": type, "staff": staff, "options": {} }
	match type:
		EventType.RISSA:
			var a: StaffData = staff[0]
			var b: StaffData = staff[1]
			event["title"] = "👊 Rissa"
			event["text"] = "%s e %s si stanno picchiando. Relazione: %d.\n%s\n%s" % [
				a.name, b.name, RelationsManager.get_relation(a.id, b.id), _describe(a), _describe(b)]
			event["options"] = {
				Choice.AUTORITARIO: { "label": "Autoritario: punisci entrambi", "cost": 0,
					"effect": "La rissa finisce. Lealtà −%d a entrambi, Armonia +%d." % [FIGHT_PUNISH_LOYALTY, FIGHT_ORDER_HARMONY] },
				Choice.EMPATICO: { "label": "Empatico: fai da mediatore", "cost": 0,
					"effect": "Probabilità %d%%: pace (relazione +%d, Lealtà +%d). Altrimenti diverbio e −%d Salute a entrambi." % [
						int((FIGHT_MEDIATION_BASE + RelationsManager.get_relation(a.id, b.id) / 100.0) * 100), FIGHT_PEACE, FIGHT_PEACE_LOYALTY, FIGHT_INJURY] },
				Choice.CORRUTTIVO: { "label": "Corruttivo: paga %d💰" % FIGHT_BRIBE, "cost": FIGHT_BRIBE,
					"effect": "Relazione +5, Lealtà +%d ai due; gli altri Lealtà −%d." % [FIGHT_BRIBE_LOYALTY, FIGHT_ENVY] },
			}
		EventType.AUMENTO:
			var s: StaffData = staff[0]
			event["title"] = "💰 Richiesta di aumento"
			event["text"] = "%s chiede un aumento%s. Lealtà: %d.\n%s" % [
				s.name, " (di nuovo, più insistente)" if s.raise_promises > 0 else "", s.lealta, _describe(s)]
			event["options"] = {
				Choice.AUTORITARIO: { "label": "Autoritario: rifiuta", "cost": 0,
					"effect": "Lealtà −%d, Stress +%d." % [RAISE_REFUSE_LOYALTY + RAISE_REFUSE_PER_PROMISE * s.raise_promises, RAISE_REFUSE_STRESS] },
				Choice.EMPATICO: { "label": "Empatico: prometti e rimanda", "cost": 0,
					"effect": ("Lealtà +%d. " % RAISE_PROMISE_LOYALTY if s.raise_promises == 0 else "Non ci crede più. ") + "Tornerà a chiederlo tra %d minuti." % (RAISE_COOLDOWN * ResourceManager.BASE_PRODUCTION_INTERVAL / 60) },
				Choice.CORRUTTIVO: { "label": "Corruttivo: concedi", "cost": 0,
					"effect": "Stipendio +1💰 a ciclo per sempre, Lealtà +%d." % RAISE_GRANT_LOYALTY },
			}
		EventType.PANICO:
			var s: StaffData = staff[0]
			event["title"] = "😰 Crisi di panico"
			event["text"] = "%s ha una crisi di panico. Stress: %d.\n%s" % [s.name, s.stress, _describe(s)]
			event["options"] = {
				Choice.AUTORITARIO: { "label": "Autoritario: torna al lavoro!", "cost": 0,
					"effect": "Resta al suo posto. Stress +%d, Lealtà −%d." % [PANIC_PUSH_STRESS, PANIC_PUSH_LOYALTY] },
				Choice.EMPATICO: { "label": "Empatico: vai a riposare", "cost": 0,
					"effect": "Lascia la sua stanza. Stress −%d, Lealtà +%d." % [PANIC_REST_STRESS, PANIC_REST_LOYALTY] },
				Choice.CORRUTTIVO: { "label": "Corruttivo: calmanti (%d💰)" % PANIC_PILLS, "cost": PANIC_PILLS,
					"effect": "Stress −%d e resta al lavoro, ma Salute −%d." % [PANIC_PILLS_STRESS, PANIC_PILLS_INJURY] },
			}
	return event


## Ruolo, carattere scoperto e Lealtà di una persona, per decidere a ragion veduta.
func _describe(s: StaffData) -> String:
	var traits: Array[String] = []
	if s.primary_trait_discovered:
		traits.append(StaffData.Trait.keys()[s.primary_trait].capitalize())
	if s.secondary_trait_discovered:
		traits.append(StaffData.Trait.keys()[s.secondary_trait].capitalize())
	return "%s (%s): carattere %s, Lealtà %d" % [s.name, StaffData.Role.keys()[s.role].capitalize(),
		" / ".join(traits) if not traits.is_empty() else "sconosciuto", s.lealta]


func _best_stat(s: StaffData) -> int:
	var best := 0
	for v in s.stats.values():
		best = maxi(best, v)
	return best


func _roll(rolls: Array) -> float:
	return rolls.pop_front() if not rolls.is_empty() else randf()
