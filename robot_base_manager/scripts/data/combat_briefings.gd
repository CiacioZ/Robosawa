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

## Imprevisto della Tesi nello scontro col Boss: che cosa fare
const THESIS_CRISIS := {
	GameData.EnergyType.NUCLEARE: "Vapore sotto pressione: ripara entro tre scambi, o scoppia e danneggia il Robot.",
	GameData.EnergyType.PSICOTRONICA: "Risonanza psichica: il Pilota sente voci. Scegli alla radio, in due scambi, la frase adatta al suo carattere.",
	GameData.EnergyType.XENOBIOLOGIA: "Infezione organica: a ogni scambio il Robot perde HP finché non ripari.",
	GameData.EnergyType.FOTONICA: "Blackout di luce: non vedi più che cosa prepara il Boss. Ripara o devia gli Accumulatori.",
	GameData.EnergyType.QUANTISTICA: "Comandi invertiti: per due scambi Scudo ed Evasione sono scambiati.",
	GameData.EnergyType.MAGNETICA: "Polarità invertita: Colpo Finale bloccato e zona verde dimezzata finché non ripari.",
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
	var no_boss: bool = cm != null and cm.plan != null and not cm.plan.boss
	var tips: Array[String] = [
		"La scritta grande sotto il campo ti dice sempre che cosa puoi fare in quel momento.",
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
		"goal": "Le navicelle volano e sparano da sole ogni 2 secondi; i nemici in prima fila rispondono. %s" % (
			"È solo un'avanguardia: abbattila tutta e hai vinto. Se cadono tutte le navicelle, lo scontro è perso." if no_boss
			else "Abbatti tutti i nemici per arrivare al Boss. Ogni navicella abbattuta indebolisce il Robot; se cadono tutte, lo scontro è perso."),
		"keys": [
			["Spazio o clic", "Fuoco di sbarramento: un'esplosione sul gruppo di nemici più fitto, o dove clicchi. Si ricarica in 6 secondi."],
			["S", "Alza lo scudo della navicella più malridotta (o clicca il nome di un Pilota): subisce il 40%% dei danni. Riserva: %.0f secondi per tutta la flotta." % (cm.shield_reserve if cm != null else CombatManager.SHIELD_RESERVE)],
			["1 – 5", "Assetto: 1 Attacca · 2 Concentra fuoco · 3 Difendi · 4 Copri · 5 Ritirata."],
			["P", "Pausa: a gioco fermo puoi cambiare assetto e scudi."],
		],
		"tips": tips,
	}


static func _aggancio(cm: CombatManager) -> Dictionary:
	match GameState.robot_archetype:
		GameData.RobotArchetype.SQUADRA_COMBINATA:
			return {
				"title": "FASE 2 — AGGANCIO: SINCRONIA DEI PILOTI",
				"goal": "Ogni Pilota ha una corsia con un cerchio che scivola via dal centro. Per 10 secondi tieni tutti i cerchi nella fascia verde: più tempo restano in sintonia, più Attacco, Difesa e Velocità avrà il Robot contro il Boss (fino a +15%, o −15% se va male).",
				"keys": [
					["Clic su una corsia", "Spinge quel cerchio verso il centro."],
					["Spazio", "Spinge il cerchio più lontano dal centro."],
					["1 – 5", "Spinge il cerchio di quel Pilota (il numero è scritto sotto la corsia)."],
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
					["Clic o Spazio", "Lancia il pezzo."],
				],
				"tips": [
					"Hai 12 secondi per ogni pezzo, poi è perso.",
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
			["Spazio o clic", "Aggancia, quando il Pilder è sotto la linea gialla."],
		],
		"tips": [
			"Segui l'ondeggiamento dell'aggancio e premi quando il Pilder è proprio sopra il centro.",
			"Se arrivi in fondo senza agganciare, l'aggancio d'emergenza vale la metà.",
			"La Tecnica del Pilota allarga la tolleranza; Stress e lancio in ritardo fanno ondeggiare di più.",
			"«Automatico» chiude subito con il risultato medio (statistiche invariate).",
		],
	}


static func _boss(cm: CombatManager) -> Dictionary:
	var tips: Array[String] = [
		"Carica pesante e colpo devastante: Scudo. Raffica rapida: Evasione. La difesa giusta dimezza i danni.",
		"Quando il Boss accumula energia non colpisce: attacca a fondo, poi alza lo Scudo.",
		"Quando chiude la guardia i tuoi colpi rendono poco: buon momento per riparare o risparmiare Energia.",
		"Il Colpo Finale costa 40⚡ e si sblocca quando il Boss scende sotto il 30%.",
	]
	if MagneticManager.is_active():
		tips.append("Magnetica: Aggancio magnetico (20⚡), una volta per scontro.")
	if QuantumManager.is_active():
		tips.append("Quantistica: Salto temporale (20⚡), una volta per scontro: annulla l'ultimo colpo subito.")
	if ResearchManager.has("arma_chiamata"):
		tips.append("Arma a chiamata (30⚡), una volta per scontro.")
	tips.append("A volte scoppia un guasto (riquadro ⚠): «Ripara» lo risolve al posto della difesa. Risolverlo subito potenzia il Robot per due scambi.")
	if THESIS_CRISIS.has(GameState.energy_type):
		tips.append("Imprevisto della tua Tesi — " + THESIS_CRISIS[GameState.energy_type])
	return {
		"title": "FASE 3 — SCONTRO COL BOSS",
		"goal": "Lo scontro va a scambi, e il tempo è fermo finché decidi. A sinistra vedi che cosa prepara il Boss; scegli la mossa del Robot e la difesa, guarda la previsione dei danni e premi «Esegui». Vince chi azzera per primo gli HP dell'altro.",
		"keys": [
			["1 – 6", "La mossa del Robot. Il Pilota ne propone già una: puoi cambiarla o lasciarla."],
			["S · E · A · R", "La difesa: Scudo, Evasione, tutto in Attacco, Ripara (solo con un guasto)."],
			["Spazio", "Esegui. Poi, se il colpo si può calibrare, ferma l'ago nella zona verde (Invio per saltare)."],
			["P", "Pausa."],
		],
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
