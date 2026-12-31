# duel_data.gd - Armi, parti dei mostri e attacchi di ogni specie nello scontro col Boss
# (2026-12-27). Solo dati e testi, separati dalla logica (BossDuel) per poterli ritoccare.
class_name DuelData
extends RefCounted

# --- Le armi del Robot ---

## test: la prova di abilità (WeaponTest); heat: quanto scalda; wait: scambi prima di poterla
## riusare; power: danno rispetto alla formula del comando; parts: quanto rende su ogni parte;
## air: arriva a chi vola; brood: quanti piccoli della Covata fa fuori un colpo riuscito a metà.
const WEAPONS := {
	"maglio_perforante": { "name": "Maglio Perforante", "test": "ritmo", "heat": 1, "wait": 0, "power": 1.0, "air": false, "brood": 2.2,
		"parts": { "testa": 0.85, "corpo": 1.3, "braccia": 1.0, "gambe": 0.9 }, "best": "la corazza",
		"desc": "Tre pugni a tempo. Sempre pronto, spacca la corazza." },
	"attacco_combinato": { "name": "Raggio Combinato", "test": "mira", "heat": 2, "wait": 1, "power": 1.3, "air": true, "brood": 2.2,
		"parts": { "testa": 1.35, "corpo": 0.8, "braccia": 1.0, "gambe": 0.95 }, "best": "la testa",
		"desc": "Tieni il mirino sul bersaglio che si muove. Preciso, ideale per la testa; più forte con Piloti affiatati." },
	"salva_missili": { "name": "Salva di Missili", "test": "sequenza", "heat": 1, "wait": 2, "power": 1.2, "air": true, "brood": 4.4,
		"parts": { "testa": 0.9, "corpo": 0.85, "braccia": 1.1, "gambe": 1.4 }, "best": "le zampe",
		"desc": "Aggancia i bersagli con le frecce, in ordine e in fretta. Colpisce in basso; più forte con la Velocità." },
	"lama_stellare": { "name": "Lama Stellare", "test": "carica", "heat": 2, "wait": 1, "power": 1.25, "air": false, "brood": 3.0,
		"parts": { "testa": 1.0, "corpo": 0.75, "braccia": 1.4, "gambe": 1.1 }, "best": "gli artigli",
		"desc": "Tieni premuto per caricare e lascia al momento giusto. Taglia gli artigli." },
	"arpione": { "name": "Arpione", "test": "cattura", "heat": 1, "wait": 2, "power": 1.0, "air": true, "brood": 1.4,
		"parts": { "testa": 0.95, "corpo": 0.95, "braccia": 1.25, "gambe": 1.0 }, "best": "chi vola",
		"desc": "Spara quando il mirino passa sul mostro, poi tira il cavo. Tira giù chi vola; gli altri li inchioda: nel prossimo scambio non si proteggono e tutto gli fa più male." },
	"lanciafiamme": { "name": "Lanciafiamme", "test": "pressione", "heat": 2, "wait": 2, "power": 1.2, "air": false, "brood": 99.0,
		"parts": { "testa": 1.05, "corpo": 0.9, "braccia": 1.0, "gambe": 1.2 }, "best": "la Covata",
		"desc": "Tieni la pressione nella fascia giusta. Brucia tutti i piccoli insieme; chi prende fuoco non si rigenera e perde HP per tre scambi." },
	"trivella": { "name": "Trivella", "test": "equilibrio", "heat": 2, "wait": 1, "power": 0.5, "air": false, "brood": 1.4,
		"parts": { "testa": 0.9, "corpo": 1.3, "braccia": 0.85, "gambe": 1.25 }, "best": "le corazze",
		"desc": "Tienila dritta mentre scava. Passa attraverso la corazza e le protezioni, e le parti si rompono prima." },
	"raggio_gelante": { "name": "Raggio Gelante", "test": "quadrante", "heat": 0, "wait": 2, "power": 0.85, "air": true, "brood": 2.8,
		"parts": { "testa": 1.1, "corpo": 0.9, "braccia": 1.0, "gambe": 1.1 }, "best": "i Veloci",
		"desc": "Ferma la lancetta sugli spicchi accesi. Fa poco male, ma congela: il prossimo attacco è più lento e più debole. E per due scambi il mostro è fragile, e se è veloce non schiva." },
	"arma_a_chiamata": { "name": "Arma a Chiamata", "test": "carica", "heat": 0, "wait": 0, "power": 1.0, "air": true, "brood": 99.0,
		"parts": { "testa": 1.1, "corpo": 1.1, "braccia": 1.1, "gambe": 1.1 }, "best": "",
		"desc": "L'ha portata la navicella di supporto. Una volta sola, fortissima ovunque." },
}
## Le quattro armi di sempre: una è il punto debole del mostro, un'altra gli fa poco.
const BASE_WEAPONS := ["maglio_perforante", "attacco_combinato", "salva_missili", "lama_stellare"]
## Quelle che costruisce l'Armeria (Armory): il Robot ne porta quattro in tutto
const FORGED_WEAPONS := ["arpione", "lanciafiamme", "trivella", "raggio_gelante"]
const NAMES := {
	"maglio_perforante": "Maglio Perforante", "attacco_combinato": "Raggio Combinato", "salva_missili": "Salva di Missili",
	"lama_stellare": "Lama Stellare", "arpione": "Arpione", "lanciafiamme": "Lanciafiamme", "trivella": "Trivella",
	"raggio_gelante": "Raggio Gelante", "raffredda": "Difesa totale", "ripara": "Ripara il guasto",
	"scudo_energetico": "Difesa totale", "manovra_evasiva": "Difesa totale", "colpo_finale": "Colpo Finale",
	"aggancio_magnetico": "Aggancio Magnetico", "salto_temporale": "Salto Temporale", "arma_a_chiamata": "Arma a Chiamata",
	"colpo_annullato": "Colpo Finale annullato",
}
const DESCRIPTIONS := {
	"raffredda": "Niente attacco: il Robot si raffredda, recupera un po' di HP e difendersi è più facile",
	"ripara": "Niente attacco: la squadra sistema il guasto",
	"aggancio_magnetico": "Blocca il mostro: in questo scambio non attacca. Una volta sola",
	"salto_temporale": "Annulla i danni dell'ultimo attacco subito. Una volta sola",
	"colpo_finale": "Il colpo più forte: sicure e anelli da prendere a tempo",
}

const HEAT_MAX := 5
const COOLING := 1                 # calore perso a ogni scambio
const REST_COOLING := 3            # con «Difesa totale»
const REST_HEAL := 0.04            # HP recuperati con «Difesa totale»
const WEAK := 1.35                 # punto debole del mostro
const RESIST := 0.65
const REPEAT := 0.7                # stessa arma due volte di fila: il mostro se l'aspetta
const COVERED := 0.5               # parte protetta in questo scambio
const OPEN_BODY := 1.25            # corazza rotta: tutto fa più male
const WEAK_ARMS := 0.7             # artigli rotti: i suoi colpi sono più deboli
const SLOW_LEGS := 1.35            # zampe rotte: più tempo per reagire
# Le armi dell'Armeria
const HOOKED := 0.8                # prova dell'Arpione: da qui in su il cavo tiene
const PINNED := 1.2                # inchiodato dall'Arpione: ogni colpo gli fa di più
const DRILLED := 1.5               # Trivella: la parte colpita si rompe prima
const BURN := 0.03                 # HP persi a ogni scambio finché brucia
const BURN_EXCHANGES := 3
const FROZEN_SLOW := 1.5           # congelato: più tempo per reagire, e colpi più deboli
const FROZEN_POWER := 0.6
const BRITTLE := 1.25              # il ghiaccio lo rende fragile: per due scambi ogni colpo gli fa di più
## Contro chi è fatta ognuna
const COUNTERS := { "arpione": ["volanti"], "lanciafiamme": ["covata", "rigeneranti"], "trivella": ["colossi", "corazzati"],
	"raggio_gelante": ["veloci"] }

# --- Le famiglie con regole loro (2026-12-31) ---

# Volanti: in aria ci arrivano solo certe armi; tirati giù restano a terra un po'
const GROUNDED := 3                # scambi a terra
const GROUND_BONUS := 1.25         # a terra ogni colpo gli fa di più
const GROUND_POWER := 0.75         # e i suoi sono più deboli
const MENDED_WINGS := 0.6          # ali che ha quando riprende il volo
# Covata: i piccoli si mettono davanti e mordono; nascono dal nido
const BROOD := 6
const BROOD_MAX := 8
const HATCH_EVERY := 3
const HATCH := 3
const SCREENED := 0.5              # quanto arriva alla madre finché c'è un piccolo
const SHIELDS := 1                 # …e chi si è messo in mezzo ci rimette: tanti in meno a ogni colpo
const BITE := 0.04                 # ogni morso, rispetto a un attacco intero preso in pieno
const LITTLE_ONES := "piccoli"     # come bersaglio
# Colossi: 0 in piedi (solo le zampe), 1 piegato (petto e braccia), 2 crollato (la testa)
const HEAD_BONUS := 2.0
const COLOSSUS_POWER := 1.1        # attacca piano, ma pesa
## Scontri rapidi: quanto pesa la famiglia sui danni [inflitti, subiti], e quanto rende l'arma adatta
const AUTO_ODDS := { "volanti": [0.95, 1.0], "covata": [0.9, 1.1], "colossi": [0.95, 1.05] }
const COUNTER_BONUS := 1.15

# --- Le parti del mostro ---

const PARTS := ["testa", "corpo", "braccia", "gambe"]
## share: HP della parte rispetto a quelli del mostro
const PART_DATA := {
	"testa": { "name": "Testa", "share": 0.17, "broken": "non può più preparare colpi devastanti" },
	"corpo": { "name": "Corazza", "share": 0.26, "broken": "tutte le armi gli fanno il 25% in più" },
	"braccia": { "name": "Artigli", "share": 0.19, "broken": "i suoi attacchi perdono il 30% di forza" },
	"gambe": { "name": "Zampe", "share": 0.19, "broken": "è più lento: hai più tempo per difenderti" },
}
## Chi ha parti diverse. like: a quale delle quattro somiglia (per le armi, il disegno e il nome);
## posture: Colossi, da quando ci si arriva
const FAMILY_PARTS := {
	"volanti": {
		"testa": { "name": "Testa", "share": 0.17, "broken": "non può più preparare colpi devastanti" },
		"corpo": { "name": "Corazza", "share": 0.24, "broken": "tutte le armi gli fanno il 25% in più" },
		"braccia": { "name": "Ali", "share": 0.13, "broken": "cade, e quando riprende il volo le ali reggono meno" },
		"gambe": { "name": "Zampe", "share": 0.17, "broken": "è più lento: hai più tempo per difenderti" },
	},
	"covata": {
		"testa": { "name": "Testa", "share": 0.17, "broken": "non può più preparare colpi devastanti" },
		"corpo": { "name": "Corazza", "share": 0.24, "broken": "tutte le armi gli fanno il 25% in più" },
		"braccia": { "name": "Artigli", "share": 0.17, "broken": "i suoi attacchi perdono il 30% di forza" },
		"nido": { "name": "Nido", "share": 0.14, "broken": "non nascono più piccoli", "like": "gambe" },
	},
	"colossi": {
		"zampa_a": { "name": "Zampa davanti", "share": 0.10, "broken": "con due zampe rotte si piega", "like": "gambe", "posture": 0 },
		"zampa_b": { "name": "Zampa dietro", "share": 0.10, "broken": "con due zampe rotte si piega", "like": "gambe", "posture": 0 },
		"corpo": { "name": "Petto", "share": 0.15, "broken": "crolla in avanti, e arrivi alla testa", "posture": 1 },
		"braccia": { "name": "Braccia", "share": 0.15, "broken": "i suoi attacchi perdono il 30% di forza", "posture": 1 },
		"testa": { "name": "Testa", "share": 0.40, "broken": "non può più preparare colpi devastanti", "posture": 2 },
	},
}
## Come si chiamano davvero le parti di certi mostri
const PART_NAMES := {
	"albatrax": { "testa": "Becco" }, "aquilonix": { "testa": "Becco", "gambe": "Artigli" }, "astromante": { "braccia": "Falci" },
	"balenorr": { "braccia": "Pinne" }, "gelatrix": { "testa": "Occhio", "corpo": "Nucleo", "braccia": "Tentacoli" }, "granitor": { "braccia": "Pugni" },
	"idolith": { "corpo": "Piramide", "testa": "Maschera", "braccia": "Mani" }, "istrikora": { "corpo": "Aculei" },
	"kobrana": { "testa": "Fauci", "corpo": "Cappuccio", "braccia": "Spire" }, "nekrovolt": { "testa": "Becco", "corpo": "Petto" },
	"oktopandra": { "testa": "Becco", "corpo": "Mantello", "braccia": "Tentacoli", "nido": "Uova" },
	"quetzalor": { "testa": "Fauci", "corpo": "Spire", "gambe": "Coda" }, "saturnox": { "corpo": "Pianeta", "braccia": "Anello" },
	"sfingor": { "braccia": "Fianchi" }, "tarantessa": { "testa": "Zanne", "corpo": "Addome", "braccia": "Zampe a uncino", "nido": "Bozzolo" },
	"centurix": { "braccia": "Zanne", "gambe": "Cento zampe" }, "cometar": { "braccia": "Ali", "gambe": "Coda" },
	"cristallon": { "corpo": "Cristallo", "braccia": "Lame", "gambe": "Base" }, "divoratori": { "testa": "Fauci", "braccia": "Tenaglie" },
	"dunaraptor": { "gambe": "Zampe da corsa" }, "ferrofagi": { "testa": "Fauci", "braccia": "Magneti" },
	"idrakon": { "testa": "Teste", "braccia": "Colli", "gambe": "Coda" }, "imperatore": { "testa": "Corona", "braccia": "Braccia", "gambe": "Manto" },
	"imperatore_2": { "testa": "Elmo", "corpo": "Corazza", "braccia": "Lame", "gambe": "Mantello" },
	"invasori": { "braccia": "Tentacoli", "gambe": "Base" }, "kaktoro": { "corpo": "Tronco", "braccia": "Braccia", "gambe": "Radici" },
	"karapax": { "corpo": "Guscio", "braccia": "Chele" }, "micelion": { "testa": "Cappello", "braccia": "Filamenti", "gambe": "Radici" },
	"nebulon": { "corpo": "Nucleo", "braccia": "Tentacoli", "gambe": "Base" }, "robot_nero": { "corpo": "Blindatura", "braccia": "Pugni", "gambe": "Gambe" },
	"sciame": { "braccia": "Pungiglioni", "gambe": "Ali" }, "scorpiakon": { "braccia": "Chele", "gambe": "Coda" },
	"spettri": { "testa": "Maschera", "corpo": "Nucleo", "braccia": "Mani", "gambe": "Velo" }, "squalarion": { "testa": "Mascella", "braccia": "Pinne", "gambe": "Coda" },
	"vampiri": { "corpo": "Petto", "braccia": "Ali" }, "viaggiatori": { "testa": "Occhio", "corpo": "Quadrante", "braccia": "Lancette", "gambe": "Perno" },
}
## Dove stanno le parti (pixel d'arte dai piedi) quando non si ricavano dal disegno: l'Imperatore nella
## sua seconda forma, con la corazza chiusa e aperta
const SPOTS := {
	"imperatore_2": { "testa": Vector2(-9, -137), "corpo": Vector2(-20, -98), "braccia": Vector2(-60, -56), "gambe": Vector2(-4, -32) },
	"imperatore_2a": { "testa": Vector2(-9, -146), "corpo": Vector2(-18, -106), "braccia": Vector2(-60, -60), "gambe": Vector2(-4, -36) },
}
## Chi vola o striscia: la parte bassa sta più in alto o più in basso del solito
const LOW_PART := { "cometar": -46.0, "spettri": -36.0, "sciame": -40.0, "vampiri": -40.0, "viaggiatori": -34.0 }


## Le parti di un mostro di questa famiglia: id → { name, share, broken, like, posture }.
static func parts_of(family: String) -> Dictionary:
	return FAMILY_PARTS.get(family, PART_DATA)


static func part_name(species: String, part: String, family := "") -> String:
	if part == LITTLE_ONES:
		return "Piccoli"
	return PART_NAMES.get(species, {}).get(part, parts_of(family)[part]["name"])


## Quale delle quattro parti di sempre è (la zampa di un Colosso sono le zampe).
static func like(part: String, family := "") -> String:
	return parts_of(family).get(part, {}).get("like", part)


## Il punto debole e la resistenza di una specie: sempre gli stessi, da scoprire provando
## (o con un Radar di livello 2).
static func weakness(species: String) -> Dictionary:
	var h := absi(species.hash())
	var weak: String = BASE_WEAPONS[h % 4]
	var resist: String = BASE_WEAPONS[(h % 4 + 1 + (h / 4) % 3) % 4]
	return { "weak": weak, "resist": resist }


# --- Gli attacchi dei mostri ---

## I quattro colpi e come si evitano.
const BLOWS := {
	"D": { "id": "diretto", "key": "SPAZIO", "act": "para", "word": "Para" },
	"A": { "id": "alto", "key": "↓", "act": "giu", "word": "Abbassati" },
	"B": { "id": "basso", "key": "↑", "act": "su", "word": "Salta" },
	"C": { "id": "carica", "key": "←", "act": "lato", "word": "Schiva" },
}
## Ogni specie ha due attacchi suoi e uno devastante, che arriva dopo aver accumulato
## energia: [nome, colpi]. D diretto (Spazio), A alto (giù), B basso (su), C carica (di lato);
## «+» prima di un colpo = arriva subito dopo, «~» = si fa aspettare. Per i Volanti il primo è la
## picchiata, tutta di colpi diretti (pararla alla perfezione li fa cadere), e il quarto è quello che
## fanno a terra. I Colossi danno pochi colpi, lenti e pesanti.
const ATTACKS := {
	"albatrax": [["Tuffo", "~D"], ["Raffica di piume", "A +A D"], ["Tempesta sull'oceano", "A +B D ~C +A"], ["Beccate", "D B"]],
	"aquilonix": [["Discesa dal ghiacciaio", "~D"], ["Penne di ghiaccio", "D +A +A"], ["Bora", "A +A B ~C +D"], ["Colpo d'ala", "A B"]],
	"astromante": [["Falci gemelle", "A +D"], ["Balzo stellare", "C ~D"], ["Danza delle falci", "A +D B +A ~C"]],
	"balenorr": [["Pestone", "~B"], ["Pinna in faccia", "~A"], ["Onda gigante", "~B ~B ~A"]],
	"centurix": [["Onda di zampe", "B B +B"], ["Morso a tenaglia", "D ~D"], ["Spirale della terra", "B +B A ~C"]],
	"cometar": [["Picchiata", "D ~D"], ["Pioggia di comete", "A +A D"], ["Coda di stella", "A B +A ~C"], ["Sbattere d'ali", "B +A"]],
	"cristallon": [["Raggio rifratto", "D A"], ["Schegge radenti", "B +B D"], ["Prisma accecante", "A +A B ~D"]],
	"divoratori": [["Fauci spalancate", "~C"], ["Tenaglie", "D +D ~A"], ["Digestione atomica", "C +D B ~C"]],
	"dunaraptor": [["Scatto del predatore", "C +C"], ["Colpo di coda", "~B D"], ["Tempesta di sabbia", "B +C A +C"]],
	"ferrofagi": [["Morsa magnetica", "D ~D +D"], ["Rottami volanti", "A D"], ["Campo gravitazionale", "B ~D +A +D"]],
	"gelatrix": [["Onda di gelatina", "B"], ["Schizzi", "D +A"], ["Inglobare", "~C B +B ~C"]],
	"granitor": [["Pugno di granito", "~D"], ["Pestone", "~B"], ["Frana", "~B ~C ~D"]],
	"gelartiglio": [["Artigliata", "A +A"], ["Lancia di ghiaccio", "~D D"], ["Bufera", "A +B +A ~C"]],
	"idolith": [["Mano di pietra", "~A"], ["Passo del tempio", "~B"], ["Maledizione verde", "~D ~B ~A"]],
	"idrakon": [["Tre teste", "D +A +B"], ["Frustata di coda", "~B B"], ["Marea nera", "B +A D +A ~B"]],
	"imperatore": [["Decreto", "D A ~D"], ["Condanna", "C +B A"], ["Fine del mondo", "A +B +D ~C +D"]],
	"imperatore_2": [["Mille lame", "D +D A ~D"], ["Esilio", "~C B +A"], ["Eclisse", "B +A ~D +D ~C"]],
	"invasori": [["Raggio di prova", "D"], ["Spazzata", "B ~A"], ["Raggio traente", "D A ~C"]],
	"istrikora": [["Lancio di aculei", "D +D +D"], ["Palla di spine", "C"], ["Valanga di aculei", "D +D ~C +A"]],
	"kobrana": [["Morso velenoso", "~D D"], ["Spira", "B ~B"], ["Danza del cobra", "A ~D B +A ~D"]],
	"kaktoro": [["Aculei", "D +D"], ["Radici", "B ~B"], ["Fioritura", "D +D B +D ~B"]],
	"karapax": [["Chela destra, chela sinistra", "A ~D"], ["Onda di marea", "B"], ["Stritolamento", "~C D +D"]],
	"micelion": [["Spore", "D ~D"], ["Filamenti", "B A"], ["Nube tossica", "A D ~B +B"]],
	"muskorr": [["Carica del branco", "C"], ["Zoccolata", "B +B"], ["Furia di montagna", "C ~C +B"]],
	"nebulon": [["Impulso", "A +D"], ["Tentacoli", "B +A ~B"], ["Collasso", "D +A +B +D"]],
	"nekrovolt": [["Picchiata sulla preda", "D ~D"], ["Pioggia di ossa", "A D +A"], ["Vortice di sabbia", "C +A B ~D +D"], ["Artigli a terra", "B ~D"]],
	"oktopandra": [["Frustata di tentacoli", "B +B"], ["Getto d'inchiostro", "D ~A"], ["Abbraccio dell'abisso", "B +A ~C +D"]],
	"quetzalor": [["Saetta di smeraldo", "D +D"], ["Soffio verde", "B A +A"], ["Spirale piumata", "A +B +A ~D +D"], ["Morso", "~D"]],
	"saturnox": [["Anello tagliente", "~A"], ["Passo lunare", "~B"], ["Gravità", "~B ~A ~C"]],
	"sfingor": [["Zampata", "~D"], ["Spazzata di coda", "~B"], ["Sguardo del deserto", "~A ~D ~B"]],
	"tarantessa": [["Zampe a uncino", "A B"], ["Ragnatela", "D ~D"], ["Tela mortale", "B +A D ~A +B"]],
	"robot_nero": [["Pugno nero", "D +D"], ["Lama d'ombra", "A +B"], ["{robot_nero} Finale", "D A +D ~C"]],
	"rocciodonte": [["Testata", "~C"], ["Pestone", "B D"], ["Valanga", "B +B ~C"]],
	"sciame": [["Pungiglioni", "D +D +D"], ["Volo radente", "A +A"], ["Regina furiosa", "D +D A +D +D"]],
	"scorpiakon": [["Pungiglione", "~A"], ["Chele", "D B"], ["Danza del deserto", "A +D B ~A"]],
	"spettri": [["Voci", "D ~D"], ["Mano dal nulla", "A ~B"], ["Incubo", "~D A ~B +D"]],
	"squalarion": [["Morso", "C"], ["Pinna", "A +B"], ["Frenesia", "C +C ~C"]],
	"talpadon": [["Scavo", "~B"], ["Artigli da miniera", "D +D"], ["Terremoto", "B +B ~B D"]],
	"vampiri": [["Battito d'ali", "A D"], ["Sete", "~C"], ["Notte eterna", "A +A C ~D"]],
	"viaggiatori": [["Tic", "D ~D"], ["Tac", "~B +A"], ["Paradosso", "D ~D +D ~A"]],
}
## Quanto fa male un attacco se si prendono tutti i colpi (1 = un turno automatico)
const ATTACK_POWER := 3.5
const DEVASTATING_POWER := 5.8
const POWER_PER_LEVEL := 0.05      # i mostri di livello alto pesano di più (dal quarto in su)
## Le armi scelte e mirate rendono più dei colpi automatici: questo riporta i conti in pari
const PLAYER_DAMAGE := 0.8
const PLAYER_DAMAGE_PER_LEVEL := -0.01
## Il Titano ha più HP di tutti; gli altri due Robot si difendono a modo loro. Senza, chi è
## alle prime armi vinceva 85 duelli su 100 col Titano, 65 con la Squadra e 45 col Modulare.
const DETACH := 0.6                # Modulare: il primo colpo di ogni scambio fa solo sganciare un pezzo
const MANY_EYES := 1.15            # Squadra: più Piloti di guardia, più tempo per reagire
## I primi Boss della partita picchiano meno: si sta imparando
const LEARNING := [0.6, 0.6, 0.7, 0.8, 0.9]


static func attacks_of(species: String) -> Array:
	return ATTACKS.get(species, ATTACKS["invasori"])


## "D +D ~A" → [{ kind: "D", gap: 0.8 }, …]
static func parse(pattern: String) -> Array:
	var blows := []
	for token in pattern.split(" ", false):
		var gap := 0.95
		if token.begins_with("+"):
			gap = 0.62
		elif token.begins_with("~"):
			gap = 1.45
		blows.append({ "kind": token.right(1), "gap": gap })
	return blows
