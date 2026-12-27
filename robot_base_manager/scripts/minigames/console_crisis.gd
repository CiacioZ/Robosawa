# console_crisis.gd - Guasti della console e imprevisti delle Tesi nello scontro col Boss
# (GDD §5.2, "Gestione Crisi" e "Imprevisti Energia"). Una crisi va a scambi, non a tempo:
# resta finché il giocatore non la risolve e intanto pesa sullo scontro. La maggior parte si
# risolve scegliendo «Ripara il guasto» al posto di un attacco; il panico e la risonanza con
# la frase giusta alla radio; l'inversione passa da sola. Risolverla subito, nello scambio in
# cui scoppia, potenzia i sistemi per i due scambi seguenti.
# Guasti: cavo staccato, reattore surriscaldato, pilota in panico. Imprevisti: sfiato del
# vapore (Nucleare), comandi invertiti (Quantistica), polarità invertita (Magnetica),
# blackout di luce (Fotonica), risonanza psichica (Psicotronica), infezione (Xenobiologia).
class_name ConsoleCrisis
extends RefCounted

enum Kind { CAVO, REATTORE, PANICO, VAPORE, INVERSIONE, POLARITA, BLACKOUT, RISONANZA, INFEZIONE }

const BOOST_AIM := 1.15        # potenziamento dopo una riparazione rapida: danno inflitto
const BOOST_GUARD := 0.85      # e danno subito
const CABLE_SYSTEMS := ["scudo", "evasione", "calibrazione"]
const HEAT_ATTACK := 0.8       # reattore surriscaldato: Attacco ridotto
const OVERHEAT_AFTER := 2      # scambi prima che il calore danneggi il Robot
const OVERHEAT_DAMAGE := 0.08  # frazione degli HP massimi, a ogni scambio
const BURST_AFTER := 3         # vapore: scambi prima dello scoppio
const BURST_DAMAGE := 0.15
const INVERSION_EXCHANGES := 2
const BLACKOUT_CHARGE := 20.0  # carica degli Accumulatori per deviare la luce
const BLACKOUT_EXCHANGES := 3  # senza riparazione il buio passa da solo
const INFECTION_DRAIN := 0.05  # frazione degli HP massimi a ogni scambio
const PANIC_STRESS := 10       # Stress in più per una frase sbagliata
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
	Kind.VAPORE: "Vapore sotto pressione", Kind.INVERSIONE: "Comandi invertiti", Kind.POLARITA: "Polarità invertita",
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
var resolved := false
var fast := false              # risolta nello scambio in cui è scoppiata
var rewarded := false          # il potenziamento è già stato dato
var message := ""
var exchanges := 0             # scambi passati con la crisi attiva
var system := "scudo"          # cavo: il sistema offline
# Panico e risonanza
var pilot: StaffData
var phrases: Array[String] = []
var answers_needed := 1
var answered := false          # una frase sola a ogni scambio
var _rng: RandomNumberGenerator


func setup(crisis_kind: Kind, lead: StaffData, rng: RandomNumberGenerator) -> void:
	kind = crisis_kind
	pilot = lead
	_rng = rng
	match kind:
		Kind.CAVO:
			system = CABLE_SYSTEMS[rng.randi() % CABLE_SYSTEMS.size()]
		Kind.PANICO, Kind.RISONANZA:
			answers_needed = 2 if kind == Kind.RISONANZA else 1
			_new_phrases()
	message = description()


## Che cosa succede e che cosa fare.
func description() -> String:
	match kind:
		Kind.CAVO:
			return "%s finché non ripari il cavo." % { "scudo": "Non puoi parare (Spazio)", "evasione": "Non puoi schivare di lato (← →)",
				"calibrazione": "Le armi non si possono mirare" }[system]
		Kind.REATTORE:
			return "Attacco −20%. Se non lo ripari, tra poco il calore danneggia il Robot."
		Kind.PANICO:
			return "%s non ascolta gli ordini: calmalo alla radio con la frase adatta al suo carattere." % _pilot_name()
		Kind.RISONANZA:
			return "%s sente voci e non ascolta gli ordini: servono due frasi giuste, una a scambio." % _pilot_name()
		Kind.VAPORE:
			return "La pressione sale: ripara entro %d scambi o il vapore scoppia (−%d%% HP)." % [BURST_AFTER, int(BURST_DAMAGE * 100)]
		Kind.INVERSIONE:
			return "Per due scambi salto e schivata bassa sono scambiati: ↑ abbassa e ↓ salta."
		Kind.POLARITA:
			return "Colpo Finale bloccato e mira più difficile finché non ripari."
		Kind.BLACKOUT:
			return "Non vedi più che cosa prepara il mostro. Ripara, devia gli Accumulatori o aspetta tre scambi."
		Kind.INFEZIONE:
			return "A ogni scambio il Robot perde il %d%% degli HP finché non ripari." % int(INFECTION_DRAIN * 100)
	return ""


# --- Effetti sugli scambi ---

## Si risolve scegliendo «Ripara il guasto» al posto di un attacco.
func can_repair() -> bool:
	return not resolved and kind not in [Kind.PANICO, Kind.RISONANZA, Kind.INVERSIONE]


## Moltiplicatore del danno inflitto per la crisi in corso.
func attack_factor() -> float:
	return HEAT_ATTACK if not resolved and kind == Kind.REATTORE else 1.0


## La difesa scelta non funziona (cavo staccato su Scudo o Evasione).
func defense_offline(answer: String) -> bool:
	return not resolved and kind == Kind.CAVO and system == answer


## Inversione quantistica: Scudo ed Evasione si scambiano.
func inverts_defense() -> bool:
	return not resolved and kind == Kind.INVERSIONE


## Calibrazione impossibile (cavo staccato sulla calibrazione).
func calibration_offline() -> bool:
	return not resolved and kind == Kind.CAVO and system == "calibrazione"


## Non si vede che cosa prepara il Boss (Fotonica: al buio).
func hides_intent() -> bool:
	return not resolved and kind == Kind.BLACKOUT


## Il Pilota in panico ignora gli ordini.
func ignores_orders() -> bool:
	return not resolved and kind in [Kind.PANICO, Kind.RISONANZA]


## Polarità invertita: Colpo Finale bloccato e zona verde dimezzata.
func blocks_finisher() -> bool:
	return not resolved and kind == Kind.POLARITA


## Fine di uno scambio con la crisi ancora attiva: le sue conseguenze. Ritorna i danni da
## applicare al Robot.
func on_exchange(max_hp: int) -> int:
	if resolved:
		return 0
	exchanges += 1
	if answered:
		answered = false
		_new_phrases()
	match kind:
		Kind.REATTORE:
			if exchanges >= OVERHEAT_AFTER:
				message = "SURRISCALDAMENTO! Il Robot subisce danni: ripara il reattore."
				return int(max_hp * OVERHEAT_DAMAGE)
		Kind.VAPORE:
			if exchanges >= BURST_AFTER:
				_resolve(false, "Il vapore è scoppiato: il Robot subisce danni.")
				return int(max_hp * BURST_DAMAGE)
			message = "La pressione sale: ancora %d scambi allo scoppio." % (BURST_AFTER - exchanges)
		Kind.INFEZIONE:
			return int(max_hp * INFECTION_DRAIN)
		Kind.INVERSIONE:
			if exchanges >= INVERSION_EXCHANGES:
				_resolve(false, "Le linee quantistiche si riallineano.")
		Kind.BLACKOUT:
			if exchanges >= BLACKOUT_EXCHANGES:
				_resolve(false, "La luce torna da sola.")
	return 0


# --- Riparazioni ---

## «Ripara il guasto»: la squadra risolve la crisi in questo scambio.
func repair() -> bool:
	if not can_repair():
		return false
	_resolve(true, {
		Kind.CAVO: "Cavo ricollegato: tutto di nuovo online.",
		Kind.REATTORE: "Reattore raffreddato.",
		Kind.VAPORE: "Vapore sfiatato in tempo.",
		Kind.POLARITA: "Polarità riallineata.",
		Kind.BLACKOUT: "Luce ripristinata.",
		Kind.INFEZIONE: "Infezione debellata.",
	}.get(kind, "Guasto riparato."))
	return true


## Devia la carica degli Accumulatori per riaccendere le luci (Fotonica), senza rinunciare
## alla difesa.
func divert_batteries() -> bool:
	if resolved or kind != Kind.BLACKOUT:
		return false
	if battery_charge() < BLACKOUT_CHARGE:
		message = "Accumulatori troppo scarichi: ripara, o il buio passerà da solo."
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


## Frase alla radio (indice tra phrases), una a scambio. Ritorna true se era quella giusta.
func say(index: int) -> bool:
	if resolved or answered or kind not in [Kind.PANICO, Kind.RISONANZA] or index < 0 or index >= phrases.size():
		return false
	answered = true
	if phrases[index] == right_phrase():
		answers_needed -= 1
		if answers_needed <= 0:
			_resolve(true, "%s si calma." % _pilot_name())
		else:
			message = "Funziona… ancora una frase al prossimo scambio."
		return true
	if pilot != null:
		pilot.stress = clampi(pilot.stress + PANIC_STRESS, 0, 100)
	message = "Frase sbagliata: %s si agita di più. Riprova al prossimo scambio." % _pilot_name()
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
	fast = repaired and exchanges == 0
	message = text + (" Risolto subito: sistemi potenziati per due scambi!" if fast else "")


func _pilot_name() -> String:
	return pilot.name if pilot != null else "Il Pilota"


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var tmp = list[i]
		list[i] = list[j]
		list[j] = tmp
