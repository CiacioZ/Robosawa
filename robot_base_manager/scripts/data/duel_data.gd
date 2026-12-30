# duel_data.gd - Armi, parti dei mostri e attacchi di ogni specie nello scontro col Boss
# (2026-12-27). Solo dati e testi, separati dalla logica (BossDuel) per poterli ritoccare.
class_name DuelData
extends RefCounted

# --- Le armi del Robot ---

## test: la prova di abilità (WeaponTest); heat: quanto scalda; wait: scambi prima di poterla
## riusare; power: danno rispetto alla formula del comando; parts: quanto rende su ogni parte.
const WEAPONS := {
	"maglio_perforante": { "name": "Maglio Perforante", "test": "ritmo", "heat": 1, "wait": 0, "power": 1.0,
		"parts": { "testa": 0.85, "corpo": 1.3, "braccia": 1.0, "gambe": 0.9 }, "best": "la corazza",
		"desc": "Tre pugni a tempo. Sempre pronto, spacca la corazza." },
	"attacco_combinato": { "name": "Raggio Combinato", "test": "mira", "heat": 2, "wait": 1, "power": 1.3,
		"parts": { "testa": 1.35, "corpo": 0.8, "braccia": 1.0, "gambe": 0.95 }, "best": "la testa",
		"desc": "Tieni il mirino sul bersaglio che si muove. Preciso, ideale per la testa; più forte con Piloti affiatati." },
	"salva_missili": { "name": "Salva di Missili", "test": "sequenza", "heat": 1, "wait": 2, "power": 1.2,
		"parts": { "testa": 0.9, "corpo": 0.85, "braccia": 1.1, "gambe": 1.4 }, "best": "le zampe",
		"desc": "Aggancia i bersagli con le frecce, in ordine e in fretta. Colpisce in basso; più forte con la Velocità." },
	"lama_stellare": { "name": "Lama Stellare", "test": "carica", "heat": 2, "wait": 1, "power": 1.25,
		"parts": { "testa": 1.0, "corpo": 0.75, "braccia": 1.4, "gambe": 1.1 }, "best": "gli artigli",
		"desc": "Tieni premuto per caricare e lascia al momento giusto. Taglia gli artigli." },
	"arma_a_chiamata": { "name": "Arma a Chiamata", "test": "carica", "heat": 0, "wait": 0, "power": 1.0,
		"parts": { "testa": 1.1, "corpo": 1.1, "braccia": 1.1, "gambe": 1.1 }, "best": "",
		"desc": "L'ha portata la navicella di supporto. Una volta sola, fortissima ovunque." },
}
## Le quattro armi di sempre: una è il punto debole del mostro, un'altra gli fa poco.
const BASE_WEAPONS := ["maglio_perforante", "attacco_combinato", "salva_missili", "lama_stellare"]
const NAMES := {
	"maglio_perforante": "Maglio Perforante", "attacco_combinato": "Raggio Combinato", "salva_missili": "Salva di Missili",
	"lama_stellare": "Lama Stellare", "raffredda": "Difesa totale", "ripara": "Ripara il guasto",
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

# --- Le parti del mostro ---

const PARTS := ["testa", "corpo", "braccia", "gambe"]
## share: HP della parte rispetto a quelli del mostro
const PART_DATA := {
	"testa": { "name": "Testa", "share": 0.17, "broken": "non può più preparare colpi devastanti" },
	"corpo": { "name": "Corazza", "share": 0.26, "broken": "tutte le armi gli fanno il 25% in più" },
	"braccia": { "name": "Artigli", "share": 0.19, "broken": "i suoi attacchi perdono il 30% di forza" },
	"gambe": { "name": "Zampe", "share": 0.19, "broken": "è più lento: hai più tempo per difenderti" },
}
## Come si chiamano davvero le parti di certi mostri
const PART_NAMES := {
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


static func part_name(species: String, part: String) -> String:
	return PART_NAMES.get(species, {}).get(part, PART_DATA[part]["name"])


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
## «+» prima di un colpo = arriva subito dopo, «~» = si fa aspettare.
const ATTACKS := {
	"centurix": [["Onda di zampe", "B B +B"], ["Morso a tenaglia", "D ~D"], ["Spirale della terra", "B +B A ~C"]],
	"cometar": [["Picchiata", "A ~A"], ["Pioggia di comete", "D +D +D"], ["Coda di stella", "A B +A ~C"]],
	"cristallon": [["Raggio rifratto", "D A"], ["Schegge radenti", "B +B D"], ["Prisma accecante", "A +A B ~D"]],
	"divoratori": [["Fauci spalancate", "~C"], ["Tenaglie", "D +D ~A"], ["Digestione atomica", "C +D B ~C"]],
	"dunaraptor": [["Scatto del predatore", "C +C"], ["Colpo di coda", "~B D"], ["Tempesta di sabbia", "B +C A +C"]],
	"ferrofagi": [["Morsa magnetica", "D ~D +D"], ["Rottami volanti", "A D"], ["Campo gravitazionale", "B ~D +A +D"]],
	"gelartiglio": [["Artigliata", "A +A"], ["Lancia di ghiaccio", "~D D"], ["Bufera", "A +B +A ~C"]],
	"idrakon": [["Tre teste", "D +A +B"], ["Frustata di coda", "~B B"], ["Marea nera", "B +A D +A ~B"]],
	"imperatore": [["Decreto", "D A ~D"], ["Condanna", "C +B A"], ["Fine del mondo", "A +B +D ~C +D"]],
	"imperatore_2": [["Mille lame", "D +D A ~D"], ["Esilio", "~C B +A"], ["Eclisse", "B +A ~D +D ~C"]],
	"invasori": [["Raggio di prova", "D"], ["Spazzata", "B ~A"], ["Raggio traente", "D A ~C"]],
	"kaktoro": [["Aculei", "D +D"], ["Radici", "B ~B"], ["Fioritura", "D +D B +D ~B"]],
	"karapax": [["Chela destra, chela sinistra", "A ~D"], ["Onda di marea", "B"], ["Stritolamento", "~C D +D"]],
	"micelion": [["Spore", "D ~D"], ["Filamenti", "B A"], ["Nube tossica", "A D ~B +B"]],
	"muskorr": [["Carica del branco", "C"], ["Zoccolata", "B +B"], ["Furia di montagna", "C ~C +B"]],
	"nebulon": [["Impulso", "A +D"], ["Tentacoli", "B +A ~B"], ["Collasso", "D +A +B +D"]],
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
