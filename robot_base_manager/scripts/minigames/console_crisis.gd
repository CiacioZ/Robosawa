# console_crisis.gd - Guasti della console e imprevisti delle Tesi nello scontro col Boss
# (GDD §5.2, "Gestione Crisi" e "Imprevisti Energia"). Una crisi resta finché il giocatore
# non la ripara e intanto pesa sugli scambi; ripararla in fretta (entro FAST_FIX_SECONDS)
# potenzia i sistemi per i due scambi seguenti, così in media si pareggia.
# Guasti: cavo staccato, reattore surriscaldato, pilota in panico. Imprevisti: sfiato del
# vapore (Nucleare), comandi invertiti (Quantistica), polarità invertita (Magnetica),
# blackout di luce (Fotonica), risonanza psichica (Psicotronica), infezione (Xenobiologia).
class_name ConsoleCrisis
extends RefCounted

enum Kind { CAVO, REATTORE, PANICO, VAPORE, INVERSIONE, POLARITA, BLACKOUT, RISONANZA, INFEZIONE }

const FAST_FIX_SECONDS := 4.0
const BOOST_EXCHANGES := 2
const BOOST_AIM := 1.15        # potenziamento dopo una riparazione rapida: danno inflitto
const BOOST_GUARD := 0.85      # e danno subito
const CABLE_SYSTEMS := ["scudo", "evasione", "calibrazione"]
const CABLE_COLORS := ["rosso", "verde", "blu"]
const HEAT_RATE := 0.12        # reattore: calore al secondo
const COOL_RATE := 0.4         # raffreddamento al secondo tenendo premuto
const HEAT_RED := 0.75         # sopra: Attacco ridotto
const HEAT_SAFE := 0.35        # sotto: riparato
const HEAT_ATTACK := 0.8
const OVERHEAT_DAMAGE := 0.1   # frazione degli HP massimi del Robot
const PRESSURE_RATE := 0.15    # vapore: pressione al secondo
const VENT_FROM := 0.6         # finestra giusta per lo sfiato
const VENT_EARLY_AIM := 0.8    # sfiato troppo presto: potenza persa per uno scambio
const BURST_DAMAGE := 0.12     # pressione al massimo: il Robot si danneggia
const INVERSION_EXCHANGES := 2
const BLACKOUT_CHARGE := 20.0  # carica degli Accumulatori per deviare la luce
const BLACKOUT_EXCHANGES := 3  # senza Accumulatori il buio passa da solo
const INFECTION_SPOTS := 3
const INFECTION_DRAIN := 0.02  # frazione degli HP massimi per chiazza a ogni scambio
const PANIC_STRESS := 10       # Stress in più per una frase sbagliata
const PANIC_COOLDOWN := 1.5
## Frasi alla radio: quella giusta dipende dal carattere del Pilota
const PHRASES := {
	StaffData.Trait.AGGRESSIVO: "Fagli vedere chi sei!",
	StaffData.Trait.PRUDENTE: "Sei al sicuro, la base ti copre.",
	StaffData.Trait.ANALITICO: "I dati dicono che ce la fai.",
	StaffData.Trait.IMPULSIVO: "Respira. Conta fino a tre.",
	StaffData.Trait.COOPERATIVO: "La squadra conta su di te.",
	StaffData.Trait.SOLITARIO: "Ce la fai da solo, come sempre.",
}
const NAMES := {
	Kind.CAVO: "Cavo staccato", Kind.REATTORE: "Reattore surriscaldato", Kind.PANICO: "Pilota in panico",
	Kind.VAPORE: "Sfiato del vapore", Kind.INVERSIONE: "Comandi invertiti", Kind.POLARITA: "Polarità invertita",
	Kind.BLACKOUT: "Blackout di luce", Kind.RISONANZA: "Risonanza psichica", Kind.INFEZIONE: "Infezione organica",
}
## Imprevisto di ciascuna Tesi
const THESIS_INCIDENT := {
	GameData.EnergyType.NUCLEARE: Kind.VAPORE,
	GameData.EnergyType.QUANTISTICA: Kind.INVERSIONE,
	GameData.EnergyType.MAGNETICA: Kind.POLARITA,
	GameData.EnergyType.FOTONICA: Kind.BLACKOUT,
	GameData.EnergyType.PSICOTRONICA: Kind.RISONANZA,
	GameData.EnergyType.XENOBIOLOGIA: Kind.INFEZIONE,
}

var kind := Kind.CAVO
var time := 0.0
var resolved := false
var fast := false              # riparata entro FAST_FIX_SECONDS
var message := ""
var exchanges := 0             # scambi passati con la crisi attiva
# Cavo
var system := "scudo"
var sockets: Array[String] = []    # colori delle prese, in ordine sullo schermo
var connected: Array[String] = []  # colori già ricollegati
var selected_plug := ""
# Reattore e vapore
var level := 0.5
var cooling := false
var vented_early := false
# Panico e risonanza
var pilot: StaffData
var phrases: Array[String] = []
var answers_needed := 1
var _cooldown := 0.0
# Infezione
var spots: Array[Vector2] = []
var _rng: RandomNumberGenerator


func setup(crisis_kind: Kind, lead: StaffData, rng: RandomNumberGenerator) -> void:
	kind = crisis_kind
	pilot = lead
	_rng = rng
	match kind:
		Kind.CAVO:
			system = CABLE_SYSTEMS[rng.randi() % CABLE_SYSTEMS.size()]
			sockets.assign(CABLE_COLORS.duplicate())
			_shuffle(sockets)
		Kind.REATTORE:
			level = HEAT_RED
		Kind.VAPORE:
			level = 0.1
		Kind.PANICO, Kind.RISONANZA:
			answers_needed = 2 if kind == Kind.RISONANZA else 1
			_new_phrases()
		Kind.INFEZIONE:
			for i in INFECTION_SPOTS:
				spots.append(Vector2(rng.randf_range(0.1, 0.9), rng.randf_range(0.15, 0.85)))
	message = description()


func description() -> String:
	match kind:
		Kind.CAVO:
			return "Cavo staccato: %s offline. Ricollega le spine ai colori giusti." % system.capitalize()
		Kind.REATTORE:
			return "Reattore surriscaldato: Attacco −20%. Tieni premuto Raffredda (R) finché torna nella zona sicura."
		Kind.PANICO:
			return "%s è in panico e non ascolta gli ordini: calmalo alla radio con la frase giusta." % _pilot_name()
		Kind.RISONANZA:
			return "Risonanza psichica: %s sente voci. Servono due frasi giuste di fila." % _pilot_name()
		Kind.VAPORE:
			return "Pressione del vapore in salita: sfiata (V) quando è nella zona gialla."
		Kind.INVERSIONE:
			return "Anomalia quantistica: Scudo ed Evasione sono invertiti per due scambi!"
		Kind.POLARITA:
			return "Polarità invertita: la zona di calibrazione si sposta e il Colpo Finale è offline. Inverti la polarità (F)."
		Kind.BLACKOUT:
			return "Blackout di luce: la zona di calibrazione si vede a lampi. Devia la carica degli Accumulatori."
		Kind.INFEZIONE:
			return "Infezione organica: ogni chiazza drena HP. Ripuliscile tutte."
	return ""


# --- Effetti sugli scambi ---

## Moltiplicatore del danno inflitto per la crisi in corso.
func attack_factor() -> float:
	if resolved:
		return 1.0
	if kind == Kind.REATTORE and level >= HEAT_RED:
		return HEAT_ATTACK
	return 1.0


## La risposta all'allarme del Boss funziona? (cavo staccato su Scudo o Evasione)
func defense_offline(answer: String) -> bool:
	return not resolved and kind == Kind.CAVO and system == answer


## Inversione quantistica: S ed E si scambiano.
func inverts_defense() -> bool:
	return not resolved and kind == Kind.INVERSIONE


## Calibrazione impossibile (cavo staccato sulla calibrazione).
func calibration_offline() -> bool:
	return not resolved and kind == Kind.CAVO and system == "calibrazione"


## Zona di calibrazione visibile in questo istante (Fotonica: a lampi).
func zone_visible(t: float) -> bool:
	return resolved or kind != Kind.BLACKOUT or fposmod(t, 1.2) < 0.25


## Il Pilota in panico ignora gli ordini.
func ignores_orders() -> bool:
	return not resolved and kind in [Kind.PANICO, Kind.RISONANZA]


func blocks_finisher() -> bool:
	return not resolved and kind == Kind.POLARITA


## La zona di calibrazione deriva (polarità invertita).
func drifting_zone() -> bool:
	return not resolved and kind == Kind.POLARITA


## A ogni scambio: drenaggio dell'infezione, fine dell'inversione o del buio.
## Ritorna i danni da applicare al Robot.
func on_exchange(max_hp: int) -> int:
	if resolved:
		return 0
	exchanges += 1
	match kind:
		Kind.INFEZIONE:
			return int(max_hp * INFECTION_DRAIN * spots.size())
		Kind.INVERSIONE:
			if exchanges >= INVERSION_EXCHANGES:
				_resolve(false, "Le linee quantistiche si riallineano.")
		Kind.BLACKOUT:
			if exchanges >= BLACKOUT_EXCHANGES:
				_resolve(false, "La luce torna da sola.")
	return 0


## Avanza la crisi. Ritorna i danni al Robot (surriscaldamento o scoppio del vapore).
func step(delta: float, max_hp: int) -> int:
	if resolved:
		return 0
	time += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	match kind:
		Kind.REATTORE:
			level += (-COOL_RATE if cooling else HEAT_RATE) * delta
			if level <= HEAT_SAFE:
				_resolve(true, "Reattore di nuovo nella zona sicura.")
			elif level >= 1.0:
				level = HEAT_RED
				message = "SURRISCALDAMENTO! Il Robot subisce danni."
				return int(max_hp * OVERHEAT_DAMAGE)
		Kind.VAPORE:
			level += PRESSURE_RATE * delta
			if level >= 1.0:
				_resolve(false, "Scoppio del vapore! Il Robot subisce danni.")
				return int(max_hp * BURST_DAMAGE)
	return 0


# --- Riparazioni ---

func select_plug(color: String) -> void:
	if not resolved and kind == Kind.CAVO and color not in connected:
		selected_plug = color


func plug_into(socket: int) -> bool:
	if resolved or kind != Kind.CAVO or selected_plug == "" or socket < 0 or socket >= sockets.size():
		return false
	var ok := sockets[socket] == selected_plug
	if ok:
		connected.append(selected_plug)
		message = "Spina %s collegata." % selected_plug
		if connected.size() == sockets.size():
			_resolve(true, "Cavo ricollegato: %s di nuovo online." % system.capitalize())
	else:
		message = "Presa sbagliata!"
	selected_plug = ""
	return ok


func set_cooling(on: bool) -> void:
	cooling = on and not resolved and kind == Kind.REATTORE


func vent() -> void:
	if resolved or kind != Kind.VAPORE:
		return
	if level < VENT_FROM:
		vented_early = true
		_resolve(false, "Sfiato troppo presto: il Robot perde potenza per uno scambio.")
	else:
		_resolve(true, "Sfiato perfetto.")


func flip_polarity() -> void:
	if not resolved and kind == Kind.POLARITA:
		_resolve(true, "Polarità riallineata.")


## Devia la carica degli Accumulatori per riaccendere le luci (Fotonica).
func divert_batteries() -> bool:
	if resolved or kind != Kind.BLACKOUT:
		return false
	if battery_charge() < BLACKOUT_CHARGE:
		message = "Accumulatori troppo scarichi: il buio passerà da solo."
		return false
	var need := BLACKOUT_CHARGE
	for room in GameState.base_graph.nodes.values():
		if room.type == RoomData.RoomType.ACCUMULATORE and need > 0.0:
			var take := minf(room.battery_charge, need)
			room.battery_charge -= take
			need -= take
	_resolve(true, "Luce ripristinata con gli Accumulatori.")
	return true


static func battery_charge() -> float:
	var total := 0.0
	for room in GameState.base_graph.nodes.values():
		if room.type == RoomData.RoomType.ACCUMULATORE:
			total += room.battery_charge
	return total


func clean(spot: int) -> void:
	if resolved or kind != Kind.INFEZIONE or spot < 0 or spot >= spots.size():
		return
	spots.remove_at(spot)
	message = "Chiazza ripulita (%d rimaste)." % spots.size()
	if spots.is_empty():
		_resolve(true, "Infezione debellata.")


## Frase alla radio (indice tra phrases). Ritorna true se era quella giusta.
func say(index: int) -> bool:
	if resolved or kind not in [Kind.PANICO, Kind.RISONANZA] or _cooldown > 0.0 or index < 0 or index >= phrases.size():
		return false
	if phrases[index] == right_phrase():
		answers_needed -= 1
		if answers_needed <= 0:
			_resolve(true, "%s si calma." % _pilot_name())
		else:
			message = "Funziona… ancora una frase."
			_new_phrases()
		return true
	if pilot != null:
		pilot.stress = clampi(pilot.stress + PANIC_STRESS, 0, 100)
	message = "Frase sbagliata: %s si agita di più." % _pilot_name()
	_cooldown = PANIC_COOLDOWN
	_new_phrases()
	return false


## La frase che calma il Pilota: quella del suo carattere principale.
func right_phrase() -> String:
	return PHRASES[pilot.primary_trait] if pilot != null else PHRASES[StaffData.Trait.COOPERATIVO]


func _new_phrases() -> void:
	var right := right_phrase()
	var others: Array = PHRASES.values().filter(func(p): return p != right)
	_shuffle(others)
	phrases.assign([right, others[0], others[1]])
	_shuffle(phrases)


func _resolve(repaired: bool, text: String) -> void:
	resolved = true
	cooling = false
	fast = repaired and time <= FAST_FIX_SECONDS
	message = text + (" Riparazione rapida: sistemi potenziati!" if fast else "")


func _pilot_name() -> String:
	return pilot.name if pilot != null else "Il Pilota"


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var tmp = list[i]
		list[i] = list[j]
		list[j] = tmp
