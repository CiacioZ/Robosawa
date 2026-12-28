# advisor_manager.gd - I consigli dell'assistente (2026-12-27)
# Finito il tutorial, quando nella base succede qualcosa per la prima volta (le Leghe
# finiscono, qualcuno è ferito, la rete è al limite…) spiega che cosa sta succedendo e che
# cosa si può fare. Ogni consiglio arriva una volta sola per partita, uno alla volta, e si
# possono spegnere. Non cambia niente nella base: legge e basta.
class_name AdvisorManager
extends Node

signal advice_ready(advice: Dictionary)

## Cicli tra un consiglio e il successivo (30 secondi)
const PAUSE := 6
## Un consiglio non chiuso si toglie da solo dopo questi cicli (un minuto)
const EXPIRES := 12

var resources: ResourceManager
var staff_manager: StaffManager
var grid := {}
var current := {}
var _wait := PAUSE
var _age := 0


## Tutti i consigli, in ordine di urgenza: { id, title, text, page, when }.
func _advice() -> Array:
	var res: Dictionary = GameState.resources
	return [
		{ "id": "senza_energia", "title": "L'Energia sta finendo", "page": "energia",
			"when": func(): return resources.per_minute("energia") < 0.0 and res["energia"] < -2.0 * resources.per_minute("energia"),
			"text": "Le stanze consumano più di quanto i Generatori producono: tra poco resti al buio. Costruisci o potenzia un Generatore, oppure spegni una stanza che non serve." },
		{ "id": "senza_fondi", "title": "Tra poco non paghi gli stipendi", "page": "fondi",
			"when": func(): return resources.per_minute("fondi") < 0.0 and res["fondi"] < -2.0 * resources.per_minute("fondi"),
			"text": "Senza stipendio la Sanità Mentale crolla, e a zero l'equipaggio si ammutina: è la fine della partita. Vendi subito quello che avanza in «⚡ Rete e mercato»: Leghe, Energia o Dati. Poi non assumere finché le entrate non risalgono." },
		{ "id": "rete_piena", "title": "La rete è al limite", "page": "rete",
			"when": func(): return grid.get("load", 0.0) > grid.get("capacity", 0.0) and grid.get("capacity", 0.0) > 0.0,
			"text": "Le stanze chiedono più kW di quanti ne portano i Generatori, e qualcuna va in blackout. Serve un altro Generatore." },
		{ "id": "stanza_isolata", "title": "Una stanza non è collegata", "page": "rete",
			"when": func(): return _isolated(),
			"text": "Sulla mappa ha il segno ❌: nessun cavo la unisce a un Generatore, quindi resta al buio e non lavora. Selezionala e usa «🔧 Ripristina collegamenti», oppure portale accanto un corridoio o una scala da «🏗 Costruisci»." },
		{ "id": "tratto_crollato", "title": "Un corridoio è crollato", "page": "corridoi",
			"when": func(): return GameState.base_graph.passages.values().any(func(p): return p["hp"] <= 0),
			"text": "Lì non passano né persone né corrente. Lo riapre un Manutentore che non ha altro da riparare, da qualunque stanza: ci mette un po'. Con un secondo percorso, la prossima volta l'ala resta accesa." },
		{ "id": "leghe_finite", "title": "Poche Leghe, molti Fondi", "page": "leghe",
			"when": func(): return res["leghe"] < 40 and res["fondi"] >= 120,
			"text": "Puoi comprare Leghe in «⚡ Rete e mercato»: %d 💰 l'una. A lungo andare conviene potenziare la Fonderia o metterci un secondo Manutentore." % BaseManager.MARKET_RATE },
		{ "id": "senza_fonderia", "title": "Nessuno produce Leghe", "page": "leghe",
			"when": func(): return res["leghe"] < 150 and not _has(RoomData.RoomType.FONDERIA),
			"text": "Le Leghe che hai sono quelle di partenza, e quando finiscono non costruisci più. Costruisci una Fonderia e assegnale un Manutentore." },
		{ "id": "fondi_in_calo", "title": "Gli stipendi superano le entrate", "page": "fondi",
			"when": func(): return resources.per_minute("fondi") < 0.0,
			"text": "Paghi più di quanto le regioni ti danno. Tieni basso il Panico, vinci scontri per far crescere la fiducia, o vendi al mercato quello che avanza. Prima di assumere ancora, guarda i Fondi." },
		{ "id": "stanze_ferme", "title": "C'è una stanza ferma", "page": "personale",
			"when": func(): return not StaffRules.unstaffed_rooms().is_empty(),
			"text": "Una stanza di lavoro senza addetto occupa corrente e non produce. Cliccala per vedere chi le serve." },
		{ "id": "robot_danneggiato", "title": "Il Robot è danneggiato", "page": "robot",
			"when": func(): return GameState.robot != null and GameState.robot.integrity() < 0.8 and not _has(RoomData.RoomType.OFFICINA),
			"text": "Da solo non guarisce. Costruisci un'Officina e mettici un Tecnico Hangar: lo ripara tra uno scontro e l'altro, usando Leghe." },
		{ "id": "pilota_ferito", "title": "Un Pilota è ferito", "page": "personale",
			"when": func(): return GameState.staff.any(func(s): return s.assigned_to_robot and s.salute < ShiftManager.CURE_AT) and not _has(RoomData.RoomType.INFERMERIA),
			"text": "Sotto %d di Salute un Pilota non può combattere. Un'Infermeria con un Medico lo rimette in piedi, e ci va da solo." % StaffData.INJURED_HEALTH },
		{ "id": "stress", "title": "L'equipaggio è sotto pressione", "page": "personale",
			"when": func(): return GameState.staff.any(func(s): return s.stress >= ShiftManager.RELAX_AT) and not _has(RoomData.RoomType.BAR),
			"text": "Chi è stressato rende meno e litiga di più. Con un Bar si rilassano da soli quando ne hanno bisogno." },
		{ "id": "dati_fermi", "title": "Hai Dati da spendere", "page": "dati",
			"when": func(): return res["dati"] >= 80 and GameState.techs.is_empty() and GameState.research.is_empty(),
			"text": "Apri 🔬 Ricerca e avvia una tecnologia: resta per tutta la partita. Il Laboratorio che ci lavora intanto non produce Dati." },
		{ "id": "robot_indietro", "title": "I nemici crescono", "page": "robot",
			"when": func(): return GameState.robot != null and FightPlan.fights_fought() >= 2 and mini(GameState.robot.attacco, GameState.robot.difesa) < EnemyManager.current_level(),
			"text": "I prossimi mostri sono più forti del tuo Robot. Potenziane Attacco e Difesa nel pannello «🤖 Robot», e tieni l'Hangar al passo." },
		{ "id": "panico", "title": "Una regione è nel panico", "page": "allarmi",
			"when": func(): return GameState.regions.values().any(func(r): return r["panic"] >= 50),
			"text": "Più Panico vuol dire meno Fondi, e a %d la regione ti abbandona. Le vittorie lì lo fanno scendere: guarda la 🌍 Mappa." % WorldManager.WITHDRAW_PANIC },
		{ "id": "armonia", "title": "Aria pesante nella base", "page": "morale",
			"when": func(): return GameState.armonia < 25,
			"text": "Con l'Armonia così bassa le stanze producono il 20% in meno. Risolvi i diverbi e separa chi non si sopporta; una Sala Giochi aiuta." },
	]


func _has(type: RoomData.RoomType) -> bool:
	return GameState.base_graph != null and GameState.base_graph.nodes.values().any(func(r): return r.type == type)


## Vero se una stanza accesa non ha nessun cavo fino a un Generatore.
func _isolated() -> bool:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not _has(RoomData.RoomType.GENERATORE):
		return false
	return graph.nodes.keys().any(func(id): return graph.nodes[id].is_active and RoomData.LOAD_KW[graph.nodes[id].type] > 0.0 \
		and not graph.is_connected_to_energy(id))


func enabled() -> bool:
	return UiSettings.advice and GameState.tutorial_completed


## Da chiamare a ogni ciclo: forse c'è qualcosa di nuovo da spiegare.
func on_cycle() -> void:
	if not enabled() or GameState.base_graph == null or GameState.base_graph.nodes.is_empty():
		return
	if not current.is_empty():
		_age += 1
		if _age >= EXPIRES:
			dismiss()
		return
	if _wait > 0:
		_wait -= 1
		return
	for advice in _advice():
		if advice["id"] not in GameState.advice_seen and advice["when"].call():
			current = advice
			_age = 0
			GameState.advice_seen.append(advice["id"])
			advice_ready.emit(advice)
			return


## Il giocatore ha letto (o il tempo è passato).
func dismiss() -> void:
	current = {}
	_wait = PAUSE
	advice_ready.emit({})
