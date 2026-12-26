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
const PHASES := [SORTITA, AGGANCIO, BOSS, FINISHER]

## Imprevisto della Tesi nello scontro col Boss: come si ripara
const THESIS_CRISIS := {
	GameData.EnergyType.NUCLEARE: "Sfiato del vapore: premi V quando la pressione è nella zona gialla. Troppo presto perdi potenza, troppo tardi il Robot si danneggia.",
	GameData.EnergyType.PSICOTRONICA: "Risonanza psichica: il Pilota sente voci. Scegli alla radio, due volte di fila, la frase adatta al suo carattere.",
	GameData.EnergyType.XENOBIOLOGIA: "Infezione organica: ripulisci tutte le chiazze con i loro pulsanti, ognuna drena HP a ogni scambio.",
	GameData.EnergyType.FOTONICA: "Blackout di luce: la zona verde si vede solo a lampi. Usa «Devia dagli Accumulatori» se sono carichi, altrimenti passa da solo dopo 3 scambi.",
	GameData.EnergyType.QUANTISTICA: "Comandi invertiti: per due scambi S fa Evasione ed E fa Scudo (la scritta in basso te lo ricorda).",
	GameData.EnergyType.MAGNETICA: "Polarità invertita: premi F. Finché non lo fai la zona verde si sposta e il Colpo Finale è bloccato.",
}


## { title, goal, keys: [[tasto, cosa fa]], tips: [testo] } per la fase (vedi PHASES).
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
	return {}


static func _sortita(cm: CombatManager) -> Dictionary:
	var tips: Array[String] = [
		"Mira lo sbarramento dove i nemici sono più ammassati: colpisce anche i vicini.",
		"Alza lo scudo solo sulle navicelle che stanno per cadere: la riserva finisce in fretta e cala finché lo scudo resta alzato.",
		"«Concentra fuoco» fa più danni ma ne fa subire di più; «Difendi» e «Copri» proteggono ma rallentano la Sortita.",
	]
	if GameState.energy_type == GameData.EnergyType.QUANTISTICA:
		tips.append("Quantistica: lo Sfasamento fa passare a vuoto un colpo nemico su quattro.")
	elif GameState.energy_type == GameData.EnergyType.MAGNETICA:
		tips.append("Magnetica: il campo devia il 30% dei colpi nemici.")
	if cm != null and cm.scramble_message != "":
		tips.append("Questo lancio: " + cm.scramble_message)
	return {
		"title": "FASE 1 — SORTITA",
		"goal": "Le navicelle volano verso il Boss e sparano da sole ogni 2 secondi; i nemici in prima fila rispondono. Abbatti tutti i nemici per passare all'Aggancio. Ogni navicella abbattuta indebolisce il Robot contro il Boss; se cadono tutte, lo scontro è perso.",
		"keys": [
			["Clic sul campo", "Fuoco di sbarramento: esplosione che colpisce il nemico cliccato e quelli vicini. Si ricarica in 6 secondi (la scritta «PRONTO» ti dice quando)."],
			["Pulsanti dei Piloti", "Alzano e abbassano lo scudo di una navicella: con lo scudo subisce il 40%% dei danni. Riserva: %.0f secondi per tutta la flotta." % (cm.shield_reserve if cm != null else CombatManager.SHIELD_RESERVE)],
			["1 – 5", "Assetto: 1 Attacca · 2 Concentra fuoco · 3 Difendi · 4 Copri · 5 Ritirata."],
			["Spazio", "Pausa: a gioco fermo puoi cambiare assetto e scudi."],
		],
		"tips": tips,
	}


static func _aggancio(cm: CombatManager) -> Dictionary:
	match GameState.robot_archetype:
		GameData.RobotArchetype.SQUADRA_COMBINATA:
			return {
				"title": "FASE 2 — AGGANCIO: SINCRONIA DEI PILOTI",
				"goal": "Ogni Pilota ha una corsia con un cerchio che scivola via dal centro. Per 8 secondi tieni tutti i cerchi nella fascia verde: più tempo restano in sintonia, più Attacco, Difesa e Velocità avrà il Robot contro il Boss (fino a +15%, o −15% se va male).",
				"keys": [
					["Clic su una corsia", "Spinge quel cerchio verso il centro."],
					["1 – 5", "Lo stesso, col numero del Pilota (scritto sotto la corsia)."],
				],
				"tips": [
					"Intervieni prima che un cerchio esca dalla fascia, non dopo.",
					"Gli amici si muovono insieme, i rivali si respingono: le coppie in rivalità scappano in direzioni opposte.",
					"Lo Stress fa scivolare i cerchi più in fretta.",
					"«Automatico» chiude subito con il risultato medio (statistiche invariate).",
				],
			}
		GameData.RobotArchetype.MODULARE_MAGNETICO:
			return {
				"title": "FASE 2 — AGGANCIO: BUILD-UP DEI COMPONENTI",
				"goal": "Il nucleo del Robot si muove in alto. Dal lanciatore in basso a sinistra lancia i 4 componenti, uno alla volta: ogni pezzo che colpisce il Robot si aggancia. Braccia = Attacco, gambe = Difesa e Velocità contro il Boss.",
				"keys": [
					["Mouse", "Mira: la direzione dal lanciatore al puntatore è l'angolo, la distanza è la forza. I puntini mostrano l'inizio della traiettoria."],
					["Clic", "Lancia il pezzo."],
				],
				"tips": [
					"Hai 6 secondi per ogni pezzo, poi è perso.",
					"Il Robot si sposta: mira dove sarà quando il pezzo arriva.",
					"Ogni pezzo mancato manca nello scontro e va ricostruito: %d Leghe a pezzo a questo livello." % (cm.piece_cost() if cm != null else CombatManager.PIECE_ALLOYS_BASE),
					"Tecnici Hangar più precisi allungano la traiettoria mostrata.",
					"«Automatico» chiude subito con il risultato medio (due pezzi persi su quattro).",
				],
			}
	return {
		"title": "FASE 2 — AGGANCIO: DOCKING DEL PILDER",
		"goal": "Il Pilder scende da solo verso l'aggancio sulla testa del Robot, che ondeggia in battaglia. Allinealo e aggancia quando è nella zona in basso: più sei centrato, più Attacco e Difesa avrà il Robot contro il Boss (fino a +15%, o −15% se va male).",
		"keys": [
			["← / →", "Sposta il Pilder a sinistra e a destra."],
			["Spazio o clic", "Aggancia (solo quando il Pilder è nella zona in basso)."],
		],
		"tips": [
			"Segui l'ondeggiamento dell'aggancio e premi quando il Pilder è proprio sopra il centro.",
			"Se arrivi in fondo senza agganciare, l'aggancio d'emergenza vale la metà.",
			"La Tecnica del Pilota allarga la tolleranza; Stress e lancio in ritardo fanno ondeggiare di più.",
			"«Automatico» chiude subito con il risultato medio (statistiche invariate).",
		],
	}


static func _boss(cm: CombatManager) -> Dictionary:
	var keys: Array = [
		["Pulsanti «Ordina»", "Mentre compare «Il Pilota prepara la mossa…» puoi sostituire la sua mossa con un'altra. Se arrivi tardi, vale dallo scambio dopo."],
		["Spazio o clic", "Calibrazione: ferma l'ago nella zona verde. Al centro è un colpo critico (+25%), fuori zona −15%."],
		["S", "Scudo: la risposta giusta alla CARICA PESANTE."],
		["E", "Evasione: la risposta giusta alla RAFFICA RAPIDA."],
		["P", "Pausa."],
	]
	var tips: Array[String] = [
		"Difesa giusta = metà dei danni; sbagliata o nessuna risposta = +15%.",
		"Scudo Energetico e Manovra Evasiva non hanno calibrazione: proteggono e basta.",
		"Attacco Combinato costa 10⚡; il Colpo Finale costa 40⚡ e si sblocca quando il Boss scende sotto il 30%.",
	]
	if MagneticManager.is_active():
		tips.append("Magnetica: Aggancio magnetico (20⚡), una volta per scontro.")
	if QuantumManager.is_active():
		tips.append("Quantistica: Salto temporale (20⚡), una volta per scontro: annulla l'ultimo colpo subito.")
	if ResearchManager.has("arma_chiamata"):
		tips.append("Arma a chiamata (30⚡), una volta per scontro.")
	tips.append("A volte scoppia una crisi della console (riquadro ⚠ con le istruzioni). Ripararla entro 4 secondi dà un bonus per due scambi. Cavo staccato: scegli la spina, poi la presa dello stesso colore. Reattore surriscaldato: tieni premuto R.")
	if THESIS_CRISIS.has(GameState.energy_type):
		tips.append("Imprevisto della tua Tesi — " + THESIS_CRISIS[GameState.energy_type])
	tips.append("«Pilota automatico» calibra e difende col risultato medio: puoi comunque dare ordini.")
	return {
		"title": "FASE 3 — SCONTRO COL BOSS",
		"goal": "Lo scontro va a scambi di circa 4 secondi: il Pilota sceglie una mossa, tu la potenzi fermando l'ago, poi arriva l'allarme del colpo del Boss e rispondi con il tasto giusto. Vince chi azzera per primo gli HP dell'altro.",
		"keys": keys,
		"tips": tips,
	}


static func _finisher(cm: CombatManager) -> Dictionary:
	var ring_keys: Array
	var ring_tip := ""
	match GameState.robot_archetype:
		GameData.RobotArchetype.SQUADRA_COMBINATA:
			ring_keys = ["1 – %d" % (cm.navicelle.size() if cm != null and not cm.navicelle.is_empty() else 5),
				"Un anello per Pilota (il numero è scritto sotto): si chiudono uno dopo l'altro, premi il numero di ciascuno quando il suo si chiude."]
			ring_tip = "È la fusione della Squadra: conta la precisione media di tutti gli anelli."
		GameData.RobotArchetype.MODULARE_MAGNETICO:
			ring_keys = ["Spazio, poi T", "Due anelli: Spazio per il Pilota, T per i Tecnici che lanciano l'arma. Premi ciascuno quando il suo anello si chiude."]
			ring_tip = "L'anello dei Tecnici si chiude dopo quello del Pilota."
		_:
			ring_keys = ["Spazio", "Premi quando l'anello si stringe fino a chiudersi sul centro."]
	var tips: Array[String] = [
		"Hai circa 3 secondi per le sicure (un po' di più con un Pilota dalla Tecnica alta). Un tasto sbagliato toglie mezzo secondo.",
		"Se le sicure non si sbloccano in tempo, il colpo è annullato e costa comunque %d⚡." % int(CombatManager.COMMAND_ENERGY["colpo_finale"] / 2.0),
		"Il danno va da ×0,7 (anelli mancati) a ×1,5 (pressione perfetta).",
	]
	if ring_tip != "":
		tips.insert(1, ring_tip)
	return {
		"title": "COLPO FINALE",
		"goal": "Due passaggi veloci: prima sblocchi le sicure premendo i tasti mostrati, poi premi nell'istante in cui l'anello si chiude.",
		"keys": [
			["J K L U I O", "Sicure: compaiono 3 di questi tasti, da premere nell'ordine mostrato prima che scada il tempo."],
			ring_keys,
		],
		"tips": tips,
	}
