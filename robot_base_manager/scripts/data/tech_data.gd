# tech_data.gd - Albero tecnologico (GDD §6.2): rami, gradi e tecnologie
# Per aggiungere una tecnologia basta una voce in TECHS (ramo, grado, prerequisiti,
# testi); l'effetto si aggancia nel sistema che modifica con ResearchManager.has("id").
# Oltre ai tre rami comuni, ogni Tesi ha un ramo esclusivo (campo "thesis"): compare
# solo nelle partite con quella Tesi e si sblocca con i rottami del tipo lasciato
# dalla sua nemesi (campo "branch").
class_name TechData
extends RefCounted

## Ramo dell'albero e tipo di rottame che lo sblocca
enum Branch { ROBOTICA, INFRASTRUTTURA, XENOSCIENZA }

const BRANCH_NAMES := {
	Branch.ROBOTICA: "🤖 Robotica",
	Branch.INFRASTRUTTURA: "🏗 Infrastruttura",
	Branch.XENOSCIENZA: "🧬 Xeno-Scienza",
}
const SCRAP_NAMES := {
	Branch.ROBOTICA: "meccanico",
	Branch.INFRASTRUTTURA: "strutturale",
	Branch.XENOSCIENZA: "organico",
}

## Per grado: livello minimo del rottame, Dati e cicli di analisi (5 s l'uno)
const TIERS := {
	1: { "scrap_level": 1, "dati": 20, "cycles": 12 },
	2: { "scrap_level": 3, "dati": 50, "cycles": 24 },
	3: { "scrap_level": 5, "dati": 100, "cycles": 36 },
}

const TECHS := {
	# Robotica
	"corazza": { "branch": Branch.ROBOTICA, "tier": 1, "requires": [],
		"name": "Corazza composita", "effect": "Robot +25 HP" },
	"lanciarazzi": { "branch": Branch.ROBOTICA, "tier": 1, "requires": [],
		"name": "Lanciarazzi", "effect": "+20% di fuoco nella Sortita" },
	"arma_chiamata": { "branch": Branch.ROBOTICA, "tier": 2, "requires": ["corazza"],
		"name": "Arma a chiamata", "effect": "Nuovo carico per la navicella di supporto: l'arma gigante, un colpo fortissimo contro il Boss" },
	"telaio": { "branch": Branch.ROBOTICA, "tier": 3, "requires": ["arma_chiamata"],
		"name": "Telaio avanzato", "effect": "+2 a tutte le statistiche del Robot e limite di potenziamento +5" },
	# Infrastruttura
	"cavi_schermati": { "branch": Branch.INFRASTRUTTURA, "tier": 1, "requires": [],
		"name": "Cavi schermati", "effect": "Corridoi e canaline +50% HP, sovratensioni dimezzate" },
	"generatori_ottimizzati": { "branch": Branch.INFRASTRUTTURA, "tier": 1, "requires": [],
		"name": "Generatori ottimizzati", "effect": "+20% di kW dai Generatori" },
	"ascensori": { "branch": Branch.INFRASTRUTTURA, "tier": 2, "requires": ["cavi_schermati"],
		"name": "Ascensori", "effect": "Sblocca gli ascensori: collegamenti rapidi tra i piani" },
	"tubi_pneumatici": { "branch": Branch.INFRASTRUTTURA, "tier": 2, "requires": ["cavi_schermati"],
		"name": "Tubi pneumatici", "effect": "Sblocca i tubi pneumatici: da una stanza all'altra in 1 s, una persona alla volta" },
	"automazione": { "branch": Branch.INFRASTRUTTURA, "tier": 3, "requires": ["ascensori"],
		"name": "Automazione", "effect": "+15% di produzione in tutte le stanze" },
	# Xeno-Scienza
	"neurostimolanti": { "branch": Branch.XENOSCIENZA, "tier": 1, "requires": [],
		"name": "Neurostimolanti", "effect": "+10% di efficacia dei Piloti in combattimento" },
	"terapia_avanzata": { "branch": Branch.XENOSCIENZA, "tier": 1, "requires": [],
		"name": "Terapia avanzata", "effect": "L'Infermeria cura il doppio (Salute e Trauma)" },
	"sincronia": { "branch": Branch.XENOSCIENZA, "tier": 2, "requires": ["neurostimolanti"],
		"name": "Sincronia potenziata", "effect": "Le relazioni crescono il doppio, Stress da combattimento dimezzato" },
	"rigenerazione": { "branch": Branch.XENOSCIENZA, "tier": 3, "requires": ["sincronia"],
		"name": "Rigenerazione cellulare", "effect": "+1 Salute a ciclo per tutto il personale" },

	# --- Rami di Tesi: tre tecnologie in fila per ogni Tesi ---
	# Nucleare
	"vetrificazione": { "thesis": GameData.EnergyType.NUCLEARE, "branch": Branch.INFRASTRUTTURA, "tier": 1, "requires": [],
		"name": "Vetrificazione", "effect": "I Depositi Scorie smaltiscono il 50% in più" },
	"barre_controllo": { "thesis": GameData.EnergyType.NUCLEARE, "branch": Branch.INFRASTRUTTURA, "tier": 2, "requires": ["vetrificazione"],
		"name": "Barre di controllo", "effect": "Rischio di meltdown dimezzato" },
	"ciclo_chiuso": { "thesis": GameData.EnergyType.NUCLEARE, "branch": Branch.INFRASTRUTTURA, "tier": 3, "requires": ["barre_controllo"],
		"name": "Ciclo chiuso", "effect": "I Generatori producono metà delle Scorie" },
	# Psicotronica
	"meditazione_guidata": { "thesis": GameData.EnergyType.PSICOTRONICA, "branch": Branch.XENOSCIENZA, "tier": 1, "requires": [],
		"name": "Meditazione guidata", "effect": "Ogni livello di stanza relax regge 6 persone invece di 4" },
	"schermatura_psichica": { "thesis": GameData.EnergyType.PSICOTRONICA, "branch": Branch.XENOSCIENZA, "tier": 2, "requires": ["meditazione_guidata"],
		"name": "Schermatura psichica", "effect": "La follia scatta a 97 di Stress invece di 90" },
	"risonanza": { "thesis": GameData.EnergyType.PSICOTRONICA, "branch": Branch.XENOSCIENZA, "tier": 3, "requires": ["schermatura_psichica"],
		"name": "Risonanza mentale", "effect": "+10% di probabilità di colpo critico" },
	# Xeno-Biologia
	"colture_idroponiche": { "thesis": GameData.EnergyType.XENOBIOLOGIA, "branch": Branch.XENOSCIENZA, "tier": 1, "requires": [],
		"name": "Colture idroponiche", "effect": "Le Serre producono 4 di Biomassa per livello invece di 3" },
	"feromoni": { "thesis": GameData.EnergyType.XENOBIOLOGIA, "branch": Branch.XENOSCIENZA, "tier": 2, "requires": ["colture_idroponiche"],
		"name": "Feromoni repellenti", "effect": "Rischio d'infestazione dimezzato" },
	"simbiosi": { "thesis": GameData.EnergyType.XENOBIOLOGIA, "branch": Branch.XENOSCIENZA, "tier": 3, "requires": ["feromoni"],
		"name": "Simbiosi", "effect": "I Generatori nutriti rendono il 15% in più" },
	# Fotonica
	"celle_alta_densita": { "thesis": GameData.EnergyType.FOTONICA, "branch": Branch.XENOSCIENZA, "tier": 1, "requires": [],
		"name": "Celle ad alta densità", "effect": "Gli Accumulatori immagazzinano il 50% in più" },
	"specchi_orbitali": { "thesis": GameData.EnergyType.FOTONICA, "branch": Branch.XENOSCIENZA, "tier": 2, "requires": ["celle_alta_densita"],
		"name": "Specchi orbitali", "effect": "Di notte i Generatori rendono il 25% invece di niente" },
	"scudi_prismatici": { "thesis": GameData.EnergyType.FOTONICA, "branch": Branch.XENOSCIENZA, "tier": 3, "requires": ["specchi_orbitali"],
		"name": "Scudi prismatici", "effect": "Scudi del Robot: +40% Difesa invece di +30%" },
	# Quantistica
	"ancoraggio": { "thesis": GameData.EnergyType.QUANTISTICA, "branch": Branch.INFRASTRUTTURA, "tier": 1, "requires": [],
		"name": "Ancoraggio di fase", "effect": "Ogni livello di Stabilizzatore toglie il 3% di anomalie invece del 2%" },
	"collasso_guidato": { "thesis": GameData.EnergyType.QUANTISTICA, "branch": Branch.INFRASTRUTTURA, "tier": 2, "requires": ["ancoraggio"],
		"name": "Collasso guidato", "effect": "Oscillazione dell'Energia dimezzata" },
	"stivali_gravitazionali": { "thesis": GameData.EnergyType.QUANTISTICA, "branch": Branch.INFRASTRUTTURA, "tier": 3, "requires": ["collasso_guidato"],
		"name": "Stivali gravitazionali", "effect": "La gravità invertita non rallenta lo Scramble Time" },
	# Magnetica
	"bobine_superconduttrici": { "thesis": GameData.EnergyType.MAGNETICA, "branch": Branch.ROBOTICA, "tier": 1, "requires": [],
		"name": "Bobine superconduttrici", "effect": "Ogni coppia N–S dà +35% invece di +25%" },
	"gabbia_faraday": { "thesis": GameData.EnergyType.MAGNETICA, "branch": Branch.ROBOTICA, "tier": 2, "requires": ["bobine_superconduttrici"],
		"name": "Gabbia di Faraday", "effect": "Niente interferenza magnetica su Laboratori e Infermerie" },
	"previsione_tempeste": { "thesis": GameData.EnergyType.MAGNETICA, "branch": Branch.ROBOTICA, "tier": 3, "requires": ["gabbia_faraday"],
		"name": "Previsione delle tempeste", "effect": "Le tempeste magnetiche si annunciano 40 s prima invece di 15" },
}


static func get_dati_cost(tech_id: String) -> int:
	return TIERS[TECHS[tech_id]["tier"]]["dati"]


static func get_cycles(tech_id: String) -> int:
	return TIERS[TECHS[tech_id]["tier"]]["cycles"]


static func get_scrap_level(tech_id: String) -> int:
	return TIERS[TECHS[tech_id]["tier"]]["scrap_level"]


## Tesi a cui la tecnologia è riservata (-1 per quelle dei rami comuni).
static func thesis_of(tech_id: String) -> int:
	return TECHS[tech_id].get("thesis", -1)


## Vero se la tecnologia esiste in una partita con questa Tesi.
static func is_available(tech_id: String, thesis: int = GameState.energy_type) -> bool:
	return thesis_of(tech_id) in [-1, thesis]


## ID delle tecnologie esclusive di una Tesi, in ordine di grado.
static func thesis_techs(thesis: int) -> Array:
	var ids := TECHS.keys().filter(func(id): return thesis_of(id) == thesis)
	ids.sort_custom(func(a, b): return TECHS[a]["tier"] < TECHS[b]["tier"])
	return ids


## ID delle tecnologie comuni di un ramo, in ordine di grado.
static func branch_techs(branch: Branch) -> Array:
	var ids := TECHS.keys().filter(func(id): return TECHS[id]["branch"] == branch and thesis_of(id) == -1)
	ids.sort_custom(func(a, b): return TECHS[a]["tier"] < TECHS[b]["tier"])
	return ids
