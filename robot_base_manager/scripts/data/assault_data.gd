# assault_data.gd - L'assalto finale in numeri e testi (GDD §6.4, 2026-12-30): le navi delle regioni,
# la seconda forma dell'Imperatore, i colpi della macchina. Le regole stanno in FinalAssault (con che
# cosa si parte), CombatManager (corazza ed effetti) e BossDuel (quando si spara).
class_name AssaultData
extends RefCounted

# --- Le navi delle regioni ---
## Una regione manda la sua nave se il Panico è sotto questo valore. Un assalto respinto lo alza di 15
## dappertutto: chi riprova subito parte senza navi, chi aspetta che torni la calma le ritrova
const SHIP_PANIC := 10
const THREAT := 1.25             # i colpi della flotta dell'Imperatore fanno più male degli altri

# --- L'Imperatore ---
## La prima forma rispetto a un Boss dello stesso livello: ne arrivano due, quindi è meno robusta
const FIRST_HP := 1.5
const FIRST_ATTACK := 1.25
## Gli HP della seconda forma rispetto alla prima: di più contro le macchine che gli fermano gli
## attacchi, di meno contro quelle che lasciano fare tutto al Robot. Così ogni Tesi ha le sue possibilità
const SECOND_HP := {
	GameData.EnergyType.NUCLEARE: 1.0, GameData.EnergyType.PSICOTRONICA: 1.8, GameData.EnergyType.XENOBIOLOGIA: 1.1,
	GameData.EnergyType.FOTONICA: 1.25, GameData.EnergyType.QUANTISTICA: 1.2, GameData.EnergyType.MAGNETICA: 1.35 }
## In uno scontro così lungo conta soprattutto quanti HP ha il Robot: per dare a tutti e tre le stesse
## possibilità l'Imperatore picchia più forte sul Titano e sulla Squadra, e meno sul Modulare
const ROBOT_ATTACK := { GameData.RobotArchetype.TITANO_SOLITARIO: 1.2, GameData.RobotArchetype.SQUADRA_COMBINATA: 1.2,
	GameData.RobotArchetype.MODULARE_MAGNETICO: 0.78 }
const SECOND_ATTACK := 1.25
const SECOND_PRESSURE := 0.1     # e i suoi colpi arrivano più in fretta
const ARMOUR := 0.5              # a corazza chiusa le armi fanno metà danno

# --- La macchina ---
const OPEN_EXCHANGES := 2        # scambi in cui un colpo tiene aperta la corazza; intanto si ricarica
const FOREVER := 999             # la Testata la distrugge: non si richiude più
const JOINT := 0.4               # quanto aggiunge al Colpo Finale, a Cantiere intatto
const WARHEAD := 0.5             # Nucleare: quanta vita toglie, a Cantiere intatto
const HEAL := 0.55               # Xeno-Biologia: quanti HP ridà al Robot
const BLIND := 1.0               # Fotonica: danni in più finché è accecato
const REFLECT := 0.15            # Quantistica: danni dell'attacco che gli torna addosso
const REFLECT_BIG := 1.6         # se era quello devastante
## Colpi, e per quanti scambi dura l'effetto (0 = è immediato)
const MACHINES := {
	GameData.EnergyType.NUCLEARE: { "shots": 1, "lasts": 0, "icon": "☢", "label": "CORAZZA DISTRUTTA" },
	GameData.EnergyType.PSICOTRONICA: { "shots": 3, "lasts": 2, "icon": "🧠", "label": "LA SUA MENTE VACILLA" },
	GameData.EnergyType.XENOBIOLOGIA: { "shots": 3, "lasts": 0, "icon": "🧬", "label": "IL ROBOT SI RIGENERA" },
	GameData.EnergyType.FOTONICA: { "shots": 3, "lasts": 2, "icon": "☀", "label": "ACCECATO" },
	GameData.EnergyType.QUANTISTICA: { "shots": 3, "lasts": 999, "icon": "⚛", "label": "PORTALE APERTO" },
	GameData.EnergyType.MAGNETICA: { "shots": 3, "lasts": 3, "icon": "🧲", "label": "SCUDO ALZATO" },
}
## Che cosa fa un colpo: a Cantiere intatto, e quando è rovinato (%d = quanto ne resta)
const EFFECTS := {
	GameData.EnergyType.NUCLEARE: ["gli toglie metà della vita e distrugge la corazza", "gli toglie il %d%% della vita e distrugge la corazza"],
	GameData.EnergyType.PSICOTRONICA: ["per due scambi non attacca", "per due scambi i suoi attacchi perdono il %d%% di forza"],
	GameData.EnergyType.XENOBIOLOGIA: ["ridà al Robot il %d%% degli HP", "ridà al Robot il %d%% degli HP"],
	GameData.EnergyType.FOTONICA: ["lo acceca: per due scambi i tuoi colpi fanno il doppio dei danni", "lo acceca: per due scambi i tuoi colpi fanno il %d%% di danni in più"],
	GameData.EnergyType.QUANTISTICA: ["il suo prossimo attacco torna indietro e colpisce lui", "il %d%% del suo prossimo attacco torna indietro e colpisce lui"],
	GameData.EnergyType.MAGNETICA: ["per tre scambi i suoi colpi rimbalzano", "per tre scambi i suoi colpi perdono il %d%% di forza"],
}
