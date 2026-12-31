# enemy_data.gd - Famiglie di nemici, nemesi delle Tesi e adattamenti (GDD §1.1, §6.1)
# Tabelle di dati pensate per essere ampliate: una famiglia o una nemesi nuova è una
# voce qui; i comportamenti speciali (campo "ability") si agganciano in CombatManager,
# un adattamento nuovo anche in EnemyManager.ADAPTATION_TRIGGERS.
class_name EnemyData
extends RefCounted

## Famiglie comuni. Moltiplicatori su HP e Difesa dei nemici; "dodge" riduce i danni
## che subiscono, "regen" è la frazione di HP recuperata a ogni turno. Le ultime tre hanno anche
## regole loro nello scontro col Boss (FamilyRules).
const FAMILIES := {
	"corazzati": { "name": "Corazzati", "scrap": TechData.Branch.ROBOTICA,
		"hp": 0.8, "defense": 1.5, "dodge": 1.0, "regen": 0.0,
		"desc": "+50% Difesa, −20% HP" },
	"veloci": { "name": "Veloci", "scrap": TechData.Branch.INFRASTRUTTURA,
		"hp": 1.0, "defense": 1.0, "dodge": 0.75, "regen": 0.0,
		"desc": "Attaccano per primi (niente iniziativa) e schivano: −25% danni subiti" },
	"rigeneranti": { "name": "Rigeneranti", "scrap": TechData.Branch.XENOSCIENZA,
		"hp": 1.0, "defense": 1.0, "dodge": 1.0, "regen": 0.05,
		"desc": "Recuperano il 5% degli HP a ogni turno" },
	"volanti": { "name": "Volanti", "scrap": TechData.Branch.INFRASTRUTTURA, "act": 1, "after": 4,
		"hp": 0.85, "defense": 0.9, "dodge": 1.0, "regen": 0.0,
		"desc": "In aria ci arrivano solo certe armi: vanno tirati giù, e a terra ogni colpo fa di più" },
	"covata": { "name": "Covata", "scrap": TechData.Branch.XENOSCIENZA, "act": 2, "after": 0,
		"hp": 0.8, "defense": 0.9, "dodge": 1.0, "regen": 0.0,
		"desc": "I piccoli si prendono metà di ogni colpo e mordono il Robot: ne nascono altri finché non rompi il nido" },
	"colossi": { "name": "Colossi", "scrap": TechData.Branch.ROBOTICA, "act": 2, "after": 4, "often": 0.4,
		"hp": 1.3, "defense": 1.2, "dodge": 1.0, "regen": 0.0,
		"desc": "Grandi il doppio: prima si arriva solo alle zampe, poi al petto, infine alla testa. Attaccano piano, ma ogni colpo pesa" },
}
## Arrivano un po' alla volta. act e after: da quale atto, e dopo quanti scontri di quell'atto; often:
## quanto spesso rispetto alle altre (1)
const SPECIAL := ["volanti", "covata", "colossi"]

## Nemesi di ogni Tesi (GDD §1.1). Il rottame di una nemesi è di un livello superiore.
const NEMESES := {
	GameData.EnergyType.NUCLEARE: { "id": "divoratori", "name": "Divoratori", "ability": "divoratori",
		"scrap": TechData.Branch.INFRASTRUTTURA,
		"desc": "Assorbono energia: ogni colpo ruba Energia alla base e aggiunge Scorie" },
	GameData.EnergyType.PSICOTRONICA: { "id": "spettri", "name": "Spettri", "ability": "spettri",
		"scrap": TechData.Branch.XENOSCIENZA,
		"desc": "Attaccano la mente: passano attraverso metà della corazza e stressano i piloti" },
	GameData.EnergyType.XENOBIOLOGIA: { "id": "sciame", "name": "Sciame", "ability": "sciame",
		"scrap": TechData.Branch.XENOSCIENZA,
		"desc": "Il doppio dei nemici con metà HP; a fine scontro depongono uova (infestazione)" },
	GameData.EnergyType.FOTONICA: { "id": "vampiri", "name": "Vampiri d'Ombra", "ability": "vampiri",
		"scrap": TechData.Branch.XENOSCIENZA,
		"desc": "+50% di notte, −30% di giorno" },
	GameData.EnergyType.QUANTISTICA: { "id": "viaggiatori", "name": "Viaggiatori", "ability": "viaggiatori",
		"scrap": TechData.Branch.INFRASTRUTTURA,
		"desc": "Si teletrasportano oltre le difese: un attacco su tre colpisce la base" },
	GameData.EnergyType.MAGNETICA: { "id": "ferrofagi", "name": "Ferrofagi", "ability": "ferrofagi",
		"scrap": TechData.Branch.ROBOTICA,
		"desc": "Ogni colpo divora Leghe dalla base; lasciano due rottami" },
}
## Mai due volte di fila, quindi in media uno scontro su quattro (fino al 2026-12-30 poteva tornare anche
## subito, e si finiva per rivedere sempre lo stesso mostro)
const NEMESIS_CHANCE := 1.0 / 3.0

## Che mostro è il Boss (solo aspetto e nome). Ogni posto ha sei specie, una per famiglia: la
## regione attaccata dice da che posto vengono (WorldData "habitat"); in quella della base vengono
## dal suo Bioma. Le nemesi dipendono dalla Tesi e sono le stesse dappertutto.
const SPECIES := {
	GameData.BaseType.MONTAGNA: { "corazzati": ["rocciodonte", "Rocciodonte"], "veloci": ["gelartiglio", "Gelartiglio"],
		"rigeneranti": ["muskorr", "Muskorr"], "volanti": ["aquilonix", "Aquilonix"],
		"covata": ["istrikora", "Istrikora"], "colossi": ["granitor", "Granitor"] },
	GameData.BaseType.SOTTOMARINO: { "corazzati": ["karapax", "Karapax"], "veloci": ["squalarion", "Squalarion"],
		"rigeneranti": ["idrakon", "Idrakon"], "volanti": ["albatrax", "Albatrax"],
		"covata": ["oktopandra", "Oktopandra"], "colossi": ["balenorr", "Balenorr"] },
	GameData.BaseType.GEOFRONT: { "corazzati": ["talpadon", "Talpadon"], "veloci": ["centurix", "Centurix"],
		"rigeneranti": ["micelion", "Micelion"], "volanti": ["quetzalor", "Quetzalor"],
		"covata": ["tarantessa", "Tarantessa"], "colossi": ["idolith", "Idolith"] },
	GameData.BaseType.STAZIONE_SPAZIALE: { "corazzati": ["cristallon", "Cristallon"], "veloci": ["astromante", "Astromante"],
		"rigeneranti": ["nebulon", "Nebulon"], "volanti": ["cometar", "Cometar"],
		"covata": ["gelatrix", "Gelatrix"], "colossi": ["saturnox", "Saturnox"] },
	GameData.BaseType.FORTEZZA_ITINERANTE: { "corazzati": ["scorpiakon", "Scorpiakon"], "veloci": ["dunaraptor", "Dunaraptor"],
		"rigeneranti": ["kaktoro", "Kaktoro"], "volanti": ["nekrovolt", "Nekrovolt"],
		"covata": ["kobrana", "Kobrana"], "colossi": ["sfingor", "Sfingor"] },
}
## I posti da cui vengono i mostri, a parole
const HABITATS := {
	GameData.BaseType.SOTTOMARINO: { "kind": "mostri marini", "from": "dal mare" },
	GameData.BaseType.FORTEZZA_ITINERANTE: { "kind": "mostri del deserto", "from": "dal deserto" },
	GameData.BaseType.MONTAGNA: { "kind": "mostri di montagna", "from": "dalle montagne" },
	GameData.BaseType.GEOFRONT: { "kind": "mostri del sottosuolo", "from": "da sottoterra" },
	GameData.BaseType.STAZIONE_SPAZIALE: { "kind": "mostri dello spazio", "from": "dallo spazio" },
}
const NEMESIS_SPECIES := {
	"divoratori": ["divoratori", "Nukleofago"], "spettri": ["spettri", "Psikomante"], "sciame": ["sciame", "Vesparegina"],
	"vampiri": ["vampiri", "Noxferax"], "viaggiatori": ["viaggiatori", "Kronokulus"], "ferrofagi": ["ferrofagi", "Ferrovorax"],
}
const FINAL_SPECIES := ["imperatore", "Imperatore"]
const SECOND_SPECIES := ["imperatore_2", "Imperatore"]
const UNKNOWN_SPECIES := ["invasori", ""]
## Livree di ogni specie: i colori cambiano da un incontro all'altro
const COATS := 3

## Contromisure che il nemico sviluppa contro le tattiche più usate (GDD §6.1)
const ADAPTATIONS := {
	"corazza_ablativa": { "name": "Corazza ablativa", "desc": "−40% danni dal Maglio Perforante" },
	"disturbatori": { "name": "Disturbatori di formazione", "desc": "L'affinità dell'equipaggio non dà bonus" },
	"perforanti": { "name": "Armi perforanti e acide", "desc": "I comandi difensivi proteggono la metà e l'acido corrode il Robot" },
	"formazioni_disperse": { "name": "Formazioni disperse", "desc": "Più nemici nella Sortita, con meno HP" },
}
