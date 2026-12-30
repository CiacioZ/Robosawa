# combat_briefings.gd - Istruzioni mostrate prima di ogni fase del combattimento (2026-11-21)
# Testi separati dalla logica (PhaseBriefing li mostra) per poterli ritoccare: per ogni
# fase l'obiettivo, i comandi e a cosa stare attenti. Alcune righe dipendono
# dall'archetipo del Robot, dalla Tesi o dal lancio in corso.
class_name CombatBriefings
extends RefCounted

const SORTITA := "sortita"
const AGGANCIO := "aggancio"
const BOSS := "boss"
const FINISHER := "finisher"
const SECOND := "seconda_forma"
## Le fasi di ogni scontro. La seconda forma dell'Imperatore non c'è: nelle Opzioni la svelerebbe.
const PHASES := [SORTITA, AGGANCIO, BOSS, FINISHER]

## Imprevisto della Tesi nello scontro col Boss: che cosa fare
const THESIS_CRISIS := {
	GameData.EnergyType.NUCLEARE: "Vapore sotto pressione: ripara entro tre scambi, o scoppia e danneggia il Robot.",
	GameData.EnergyType.PSICOTRONICA: "Risonanza psichica: il Pilota sente voci e fa di testa sua. Scegli alla radio, in due scambi, la frase adatta al suo carattere.",
	GameData.EnergyType.XENOBIOLOGIA: "Infezione organica: a ogni scambio il Robot perde HP finché non ripari.",
	GameData.EnergyType.FOTONICA: "Blackout di luce: non vedi più che cosa prepara il mostro. Ripara o devia gli Accumulatori.",
	GameData.EnergyType.QUANTISTICA: "Comandi invertiti: per due scambi ↑ e ↓ sono scambiati.",
	GameData.EnergyType.MAGNETICA: "Polarità invertita: Colpo Finale bloccato e mira più difficile finché non ripari.",
}


## { title, goal, keys: [[tasto, cosa fa]], tips: [testo] } per la fase (vedi PHASES, e SECOND).
static func get_briefing(phase: String, cm: CombatManager) -> Dictionary:
	match phase:
		SORTITA:
			return _sortita(cm)
		AGGANCIO:
			return _aggancio(cm)
		BOSS:
			return _boss(cm)
		FINISHER:
			return _finisher(cm)
		SECOND:
			return _second(cm)
	return {}


static func _sortita(cm: CombatManager) -> Dictionary:
	var no_boss: bool = cm != null and cm.plan != null and not cm.plan.boss
	var solo: bool = cm != null and cm.navicelle.size() == 1
	var final := StoryManager.fight() == StoryManager.Fight.FINAL
	var tips: Array[String] = [
		"Il tuo bersaglio è solo il puntino bianco al centro della navicella: i colpi possono sfiorarti le ali.",
		"Una nave aliena si illumina un attimo prima di sparare: è il momento di spostarsi.",
		"Raccogli le capsule: ⬆ armi più forti, scudo, riparazione, sbarramento. Gli ingranaggi sono rottami, e a fine scontro diventano Leghe.",
	]
	if final:
		var ships := FinalAssault.ships().size()
		tips = ["Questa volta dura il doppio: tieni da parte qualche sbarramento per la seconda metà."]
		tips.append("Con te %s: sparano, e si prendono una parte dei colpi." % (
			"vola la nave di una regione" if ships == 1 else "volano %d navi mandate dalle regioni" % ships) if ships > 0
			else "Nessuna regione ha mandato la sua nave: hanno troppa paura.")
	if solo:
		tips.append("Voli da solo: la navicella è più robusta e con Tab cambia arma.")
	else:
		tips.append("Se la tua navicella cade passi ai comandi di un'altra, ma ogni navicella persa indebolisce il Robot.")
	if GameState.energy_type == GameData.EnergyType.QUANTISTICA:
		tips.append("Quantistica: un colpo nemico su quattro ti attraversa senza farti niente.")
	elif GameState.energy_type == GameData.EnergyType.MAGNETICA:
		tips.append("Magnetica: il tuo campo fa rimbalzare quasi un colpo su tre.")
	elif GameState.energy_type == GameData.EnergyType.FOTONICA:
		tips.append("Fotonica: ogni navicella parte già con uno scudo.")
	if cm != null and cm.support_flying():
		tips.append("In fondo vola la navicella di supporto: non spara, e se la abbattono si perde quello che porta. Il segnale rosso avvisa che le stanno mirando: mettiti in mezzo, o abbattili prima.")
	if cm != null and cm.scramble_message != "":
		tips.append("Questo lancio: " + cm.scramble_message)
	return {
		"title": "FASE 1 — SORTITA",
		"goal": "Prendi i comandi di una navicella%s. %s" % ["" if solo else ": gli altri Piloti volano con te",
			_assault_goal(cm) if final
			else "È solo un'avanguardia: tre ondate e hai vinto." if no_boss
			else "Quattro ondate di navi aliene, ognuna con il suo modo di attaccare, poi la nave madre che porta il mostro: distruggi le torrette e il nucleo prima che lo sganci, e il mostro arriverà ferito."],
		"keys": [
			["Frecce, WASD o mouse", "Ti muovi in tutte le direzioni."],
			["Spazio o clic", "Tieni premuto per sparare."],
			["Maiusc", "Scatto: per un attimo i colpi ti attraversano. (Anche tasto destro.)"],
			["E", "Sbarramento: colpisce tutti lì davanti e cancella i colpi nemici. Ne hai pochi."],
			["Tab", "Cambia arma." if solo else "Passa a un'altra navicella: ognuna ha un'arma diversa. (Anche 1 – %d.)" % (cm.navicelle.size() if cm != null else 3)],
		] + ([] if solo else [["Q", "Ordine ai compagni: all'attacco, o tutti attorno a te."]]) + [["P", "Pausa."]],
		"tips": tips,
	}


static func _assault_goal(cm: CombatManager) -> String:
	if cm != null and not cm.beyond:
		return "Il varco si è aperto e arriva tutta la flotta. Poi esce la guardia dell'Imperatore, con la sua ammiraglia: distruggi le torrette e il nucleo, e lui arriverà ferito."
	return "Fatti strada fino al varco, in cinque ondate, e attraversalo. Di là c'è la guardia dell'Imperatore, poi la sua ammiraglia: distruggi le torrette e il nucleo, e lui ti aspetterà ferito."


static func _aggancio(cm: CombatManager) -> Dictionary:
	match GameState.robot_archetype:
		GameData.RobotArchetype.SQUADRA_COMBINATA:
			return {
				"title": "FASE 2 — AGGANCIO: LA SQUADRA IN SINTONIA",
				"goal": "Le navicelle volano in formazione, ognuna nel suo anello, ma tendono a scivolare fuori. Per 10 secondi tienile tutte dentro: più restano in sintonia, più Attacco, Difesa e Velocità avrà il Robot contro il Boss (fino a +15%, o −15% se va male). Poi si uniscono.",
				"keys": [
					["Clic su una navicella", "La spinge verso il centro del suo anello."],
					["Spazio", "Spinge la navicella più lontana dal suo anello."],
					["1 – 5", "Spinge la navicella di quel Pilota (il numero è scritto accanto al nome)."],
				],
				"tips": [
					"Intervieni prima che una navicella esca dall'anello, non dopo. Se due vicine sono in sintonia, una scarica le unisce.",
					"Gli amici si muovono insieme, i rivali si respingono: le coppie in rivalità scappano in direzioni opposte.",
					"Lo Stress fa scivolare le navicelle più in fretta.",
					"«Automatico» chiude subito con il risultato medio (statistiche invariate).",
				],
			}
		GameData.RobotArchetype.MODULARE_MAGNETICO:
			var ship: bool = cm != null and cm.launcher == SupportShip.SHIP
			var far: bool = not ship and SupportShip.is_far()
			return {
				"title": "FASE 2 — AGGANCIO: BRACCIA E GAMBE DALLA %s" % ("NAVICELLA" if ship else "CATAPULTA"),
				"goal": "Il torso del Robot è sospeso in aria sul suo campo magnetico. %s lancia braccia e gambe, una alla volta: chi entra nel campo, l'anello tratteggiato, scatta al suo posto. Le braccia danno Attacco, le gambe Difesa e Velocità contro il Boss.%s" % [
					"Dalla navicella di supporto" if ship else "Dalla catapulta dell'Hangar",
					" Questo attacco è lontano dalla base: il campo è più stretto e della traiettoria si vede poco." if far else ""],
				"keys": [
					["Mouse", "Mira: la direzione dal lanciatore al puntatore è l'angolo, la distanza è la forza. I puntini mostrano l'inizio della traiettoria."],
					["Clic o Spazio", "Lancia il pezzo."],
				],
				"tips": [
					"Hai 12 secondi per ogni pezzo, poi è perso.",
					"Il Robot si sposta: mira dove sarà quando il pezzo arriva.",
					"Ogni pezzo mancato manca nello scontro e va ricostruito: %d Leghe a pezzo a questo livello." % (cm.piece_cost() if cm != null else CombatManager.PIECE_ALLOYS_BASE),
					"Un Pilota di supporto con più Tecnica allunga la traiettoria mostrata." if ship else "Tecnici Hangar più precisi allungano la traiettoria mostrata.",
				] + (["Il primo pezzo che manchi, la navicella lo riprende: lo puoi rilanciare."] if ship else []) + [
					"«Automatico» chiude subito con il risultato medio (%s su quattro)." % ("un pezzo perso" if ship else "tre pezzi persi" if far else "due pezzi persi"),
				],
			}
	return {
		"title": "FASE 2 — AGGANCIO: IL PILDER NELLA TESTA DEL TITANO",
		"goal": "Il Titano emerge spento dalla vasca di lancio e ondeggia sull'acqua. Il Pilder, la navicella del Pilota, scende da solo verso la sua testa: tienilo in asse e aggancia sotto la linea gialla. Più sei centrato, più Attacco e Difesa avrà il Robot contro il Boss (fino a +15%, o −15% se va male).",
		"keys": [
			["← / →", "Sposta il Pilder a sinistra e a destra."],
			["Spazio o clic", "Aggancia, quando il Pilder è sotto la linea gialla."],
		],
		"tips": [
			"Segui il fascio di luce: è verde quando il Pilder è abbastanza in asse.",
			"Se arrivi in fondo senza agganciare, l'aggancio d'emergenza vale la metà.",
			"La Tecnica del Pilota allarga la tolleranza; Stress e lancio in ritardo fanno ondeggiare di più.",
			"«Automatico» chiude subito con il risultato medio (statistiche invariate).",
		],
	}


static func _boss(cm: CombatManager) -> Dictionary:
	var tips: Array[String] = [
		"Ogni arma ha la sua prova di abilità e rende di più su certe parti (⬆). Usare la stessa due volte di fila rende poco: il mostro se l'aspetta.",
		"Ogni mostro ha un punto debole e una resistenza, da scoprire provando. Quello che impari resta per tutta la partita; un Radar di livello 2 lo dice subito.",
		"Una parte che si rompe stordisce il mostro per uno scambio, e gli toglie qualcosa: senza testa niente colpi devastanti, senza artigli meno danni, senza zampe è più lento, senza corazza tutto gli fa più male.",
		"Le armi scaldano il Robot. Se il calore è al massimo usa «Difesa totale»: raffredda, ripara un po' e per quel turno difendersi è più facile.",
		"Una difesa perfetta dà slancio: il colpo dopo fa più danni.",
		"Il Colpo Finale costa 40⚡ e si sblocca quando il mostro scende sotto il 30%.",
	]
	match GameState.robot_archetype:
		GameData.RobotArchetype.TITANO_SOLITARIO:
			tips.append("Il Titano è il Robot più robusto: può incassare qualche colpo in più.")
		GameData.RobotArchetype.SQUADRA_COMBINATA:
			tips.append("Con la Squadra più occhi sorvegliano il mostro: hai un po' più di tempo per difenderti.")
		GameData.RobotArchetype.MODULARE_MAGNETICO:
			tips.append("Il Modulare è fragile, ma il primo colpo di ogni scambio fa solo sganciare un pezzo: danni ridotti del %d%%." % roundi((1.0 - DuelData.DETACH) * 100))
	if MagneticManager.is_active():
		tips.append("Magnetica: Aggancio magnetico (20⚡), una volta per scontro.")
	if QuantumManager.is_active():
		tips.append("Quantistica: Salto temporale (20⚡), una volta per scontro: annulla l'ultimo colpo subito.")
	var aboard: Array = cm.support["loads"] if cm != null and cm.support_flying() else []
	if not aboard.is_empty():
		tips.append("La navicella di supporto ha a bordo: %s. Ne chiami uno per scambio, e il Robot attacca lo stesso." % ", ".join(
			aboard.map(func(id): return SupportShip.load_name(id))))
	if THESIS_CRISIS.has(GameState.energy_type):
		tips.append("A volte scoppia un guasto: «Ripara» lo risolve al posto di un attacco. Quello della tua Tesi — " + THESIS_CRISIS[GameState.energy_type])
	return {
		"title": "FASE 3 — SCONTRO COL BOSS",
		"goal": "Si va a turni. Prima tocca a te, a tempo fermo: scegli l'arma, la parte del mostro da colpire, ed esegui la prova dell'arma. Poi attacca lui: guarda che colpo arriva e rispondi quando l'anello si chiude sul Robot.",
		"keys": [
			["1 – 8", "Scegli l'arma."],
			["← →  o clic", "Scegli la parte da colpire."],
			["Spazio", "Esegui. Poi la prova: a tempo, mirando, con le frecce, o tenendo premuto (Invio per saltarla)."],
			["Spazio", "In difesa: para i colpi diretti al petto."],
			["↑", "In difesa: salta le onde sul terreno."],
			["↓", "In difesa: abbassati sotto i colpi alti."],
			["← →", "In difesa: spostati quando ti carica."],
		] + ([["Q  W  E  R", "Chiama un carico della navicella di supporto."]] if not aboard.is_empty() else []),
		"tips": tips,
	}


static func _finisher(_cm: CombatManager) -> Dictionary:
	var tips: Array[String] = [
		"Hai circa 7 secondi per le sicure (un po' di più con un Pilota dalla Tecnica alta). Un tasto sbagliato toglie un secondo.",
		"Se le sicure non si sbloccano in tempo, il colpo è annullato e costa comunque %d⚡." % int(CombatManager.COMMAND_ENERGY["colpo_finale"] / 2.0),
		"Il danno va da ×0,7 (anelli mancati) a ×1,5 (pressione perfetta).",
	]
	match GameState.robot_archetype:
		GameData.RobotArchetype.SQUADRA_COMBINATA:
			tips.insert(1, "Un anello per Pilota, uno dopo l'altro: è la fusione della Squadra, conta la precisione media.")
		GameData.RobotArchetype.MODULARE_MAGNETICO:
			tips.insert(1, "Due anelli: prima quello del Pilota, poi quello dei Tecnici che lanciano l'arma.")
	return {
		"title": "COLPO FINALE",
		"goal": "Due passaggi: prima sblocchi le tre sicure nell'ordine mostrato, poi premi nell'istante in cui l'anello si chiude.",
		"keys": [
			["1 · 2 · 3", "Le sicure, nell'ordine mostrato sullo schermo."],
			["Spazio", "Premi quando l'anello più spesso si stringe fino a chiudersi sul centro."],
		],
		"tips": tips,
	}


## L'assalto finale, quando l'Imperatore si è trasformato: la corazza e la macchina.
static func _second(cm: CombatManager) -> Dictionary:
	var ready: bool = cm != null and not cm.machine.is_empty()
	var forever: bool = GameState.energy_type == GameData.EnergyType.NUCLEARE
	var power: float = cm.machine["power"] if ready else 0.0
	var tips: Array[String] = []
	if ready:
		tips.append("%s: %s." % [StoryManager.project_name(), FinalAssault.effect_text(power)])
		if not forever:
			tips.append("Ogni colpo apre la corazza per due scambi, e intanto la macchina si ricarica: scegli bene quando.")
		tips.append("I suoi colpi valgono quanto il Cantiere è intatto: adesso è al %d%%." % roundi(power * 100.0))
		tips.append("Sotto il 30% di vita il Colpo Finale lo date insieme, tu e la macchina: la corazza non lo ferma.")
	else:
		tips.append("Sotto il 30% di vita si sblocca il Colpo Finale, come sempre; ma la corazza ferma metà anche di quello.")
	tips.append("Ha parti nuove, attacchi nuovi, e un altro punto debole.")
	tips.append("Mentre si trasformava il Robot si è raffreddato: calore a zero e armi cariche.")
	return {
		"title": "L'IMPERATORE — SECONDA FORMA",
		"goal": "Si è chiuso in una corazza: le tue armi gli fanno metà danno. %s" % (
			"La apre %s, che spara dalla base quando glielo ordini: hai %s." % [StoryManager.the_project(), FinalAssault.shots_text()] if ready
			else "Poteva aprirla la macchina, ma non è finita: dovete farcela da soli."),
		"keys": ([["M  o il pulsante", "Fuoco alla macchina. Non consuma lo scambio: poi attacchi lo stesso."]] if ready else []) + [
			["1 – 8", "Le armi, come prima: con la corazza aperta fanno il doppio dei danni." if ready else "Le armi, come prima."],
			["← →  o clic", "La parte da colpire: ne ha quattro nuove."]],
		"tips": tips,
	}
