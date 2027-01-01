# room_data.gd - Dati di una stanza della base
class_name RoomData
extends Resource

# Nuovi tipi sempre in coda: i salvataggi memorizzano il tipo come intero
enum RoomType { GENERATORE, LABORATORIO, HANGAR, ALLOGGI, OFFICINA, BAR, INFERMERIA, ACCUMULATORE, DEPOSITO_SCORIE, SERRA, STABILIZZATORE, BIBLIOTECA, SALA_GIOCHI, GIARDINO_ZEN, RADAR, FONDERIA, GUARDIOLA, ADDESTRAMENTO, HANGAR_NAVICELLA, HANGAR_SUPPORTO, CANTIERE, ARMERIA, MENSA, MAGAZZINO, CELLA, SALA_TRASMISSIONI }

@export var id: int
@export var type: RoomType
@export var level: int = 1
@export var max_level: int = 5
@export var hp: int = 100
@export var max_hp: int = 100
## Casella in alto a sinistra nella vista in sezione (x = colonna, y = piano, 0 in cima)
@export var position: Vector2i
@export var assigned_staff: Array[int] = []
## Acceso dal Pannello di controllo (spegnere una stanza ne azzera il carico)
@export var is_active: bool = true
## Perché la stanza è rovinata: { causa: HP persi }, finché non è riparata del tutto
@export var damage_by: Dictionary = {}
## L'ultima causa di danno, per l'effetto sulla mappa (non salvata)
var last_cause: String = ""
## Generatore con la Tesi Magnetica: polo (MagneticManager.Pole) e cicli spento dopo un'inversione
@export var polarity: int = 0
@export var polarity_cooldown: int = 0
## Bioma Sottomarino: stanza allagata (non lavora, fa ammalare chi c'è dentro)
@export var flooded: bool = false
## Bioma Stazione Spaziale: stanza squarciata dalla decompressione (inagibile)
@export var breached: bool = false
## Tesi Xeno-Biologia: stanza invasa dai parassiti (non lavora, fa ammalare chi c'è dentro)
@export var infested: bool = false
## Generatore con la Xeno-Biologia: nutrito di Biomassa in questo ciclo (calcolato, non salvato)
var fed: bool = true
## Accumulatore: energia immagazzinata (kW × cicli)
@export var battery_charge: float = 0.0
## Riceve energia in questo momento: calcolato dal PowerManager, non salvato
var powered: bool = true
## Ci sono intrusi dentro: finché restano non lavora (RaidManager, non salvato)
var invaded: bool = false
## Gli hangar hanno il pozzo di lancio, la Sala trasmissioni l'antenna: { cells, dir, length, hp, max_hp, among }
## (vedi LaunchBays)
@export var shaft: Dictionary = {}
## Staccata dai Generatori: la tiene accesa solo un Accumulatore (non salvato)
var on_battery: bool = false
## Il Cantiere, mentre carica la macchina: kW in più del normale (FinalProject.set_load, non salvato)
var extra_kw: float = 0.0

## Costo di una stanza, in due monete (2026-12-27: prima era tutto in Leghe, che finivano
## subito mentre i Fondi si accumulavano). Le Leghe sono la struttura, i Fondi le
## attrezzature: le stanze tecniche pesano sulle Leghe, quelle per le persone sui Fondi.
const BASE_COSTS := {
	RoomType.GENERATORE: 15,
	RoomType.LABORATORIO: 15,
	RoomType.HANGAR: 40,
	RoomType.ALLOGGI: 10,
	RoomType.OFFICINA: 20,
	RoomType.BAR: 10,
	RoomType.INFERMERIA: 15,
	RoomType.ACCUMULATORE: 25,
	RoomType.DEPOSITO_SCORIE: 20,
	RoomType.SERRA: 15,
	RoomType.STABILIZZATORE: 20,
	RoomType.BIBLIOTECA: 10,
	RoomType.SALA_GIOCHI: 10,
	RoomType.GIARDINO_ZEN: 15,
	RoomType.RADAR: 20,
	RoomType.FONDERIA: 15,
	RoomType.GUARDIOLA: 15,
	RoomType.ADDESTRAMENTO: 20,
	RoomType.HANGAR_NAVICELLA: 15,
	RoomType.HANGAR_SUPPORTO: 20,
	RoomType.CANTIERE: 80,
	RoomType.ARMERIA: 30,
	RoomType.MENSA: 15,
	RoomType.MAGAZZINO: 20,
	RoomType.CELLA: 25,
	RoomType.SALA_TRASMISSIONI: 25
}
const FUNDS_COSTS := {
	RoomType.GENERATORE: 15,
	RoomType.LABORATORIO: 30,
	RoomType.HANGAR: 30,
	RoomType.ALLOGGI: 15,
	RoomType.OFFICINA: 20,
	RoomType.BAR: 30,
	RoomType.INFERMERIA: 35,
	RoomType.ACCUMULATORE: 15,
	RoomType.DEPOSITO_SCORIE: 20,
	RoomType.SERRA: 20,
	RoomType.STABILIZZATORE: 25,
	RoomType.BIBLIOTECA: 40,
	RoomType.SALA_GIOCHI: 40,
	RoomType.GIARDINO_ZEN: 45,
	RoomType.RADAR: 30,
	RoomType.FONDERIA: 20,
	RoomType.GUARDIOLA: 25,
	RoomType.ADDESTRAMENTO: 40,
	RoomType.HANGAR_NAVICELLA: 10,
	RoomType.HANGAR_SUPPORTO: 25,
	RoomType.CANTIERE: 80,
	RoomType.ARMERIA: 30,
	RoomType.MENSA: 25,
	RoomType.MAGAZZINO: 10,
	RoomType.CELLA: 20,
	RoomType.SALA_TRASMISSIONI: 45
}

## Larghezza in caselle nella vista in sezione (GDD §2, da 1 a 4)
const WIDTH := {
	RoomType.GENERATORE: 2,
	RoomType.LABORATORIO: 3,
	RoomType.HANGAR: 2,
	RoomType.ALLOGGI: 2,
	RoomType.OFFICINA: 3,
	RoomType.BAR: 2,
	RoomType.INFERMERIA: 2,
	RoomType.ACCUMULATORE: 1,
	RoomType.DEPOSITO_SCORIE: 2,
	RoomType.SERRA: 3,
	RoomType.STABILIZZATORE: 1,
	RoomType.BIBLIOTECA: 2,
	RoomType.SALA_GIOCHI: 3,
	RoomType.GIARDINO_ZEN: 4,
	RoomType.RADAR: 2,
	RoomType.FONDERIA: 3,
	RoomType.GUARDIOLA: 2,
	RoomType.ADDESTRAMENTO: 3,
	RoomType.HANGAR_NAVICELLA: 2,
	RoomType.HANGAR_SUPPORTO: 2,
	RoomType.CANTIERE: 4,
	RoomType.ARMERIA: 3,
	RoomType.MENSA: 3,
	RoomType.MAGAZZINO: 2,
	RoomType.CELLA: 2,
	RoomType.SALA_TRASMISSIONI: 3
}
## Livello massimo delle stanze che non arrivano a 5 (GDD §2.3: Radar Lv1-3)
const MAX_LEVELS := {
	RoomType.RADAR: 3,
	RoomType.GUARDIOLA: 3,
	RoomType.HANGAR_SUPPORTO: 3,
	RoomType.CANTIERE: 1,
	RoomType.ARMERIA: 3,
	RoomType.MAGAZZINO: 3,
	RoomType.CELLA: 3,
	RoomType.SALA_TRASMISSIONI: 3
}
const DEFAULT_MAX_LEVEL := 5
## Altezza in piani: l'Hangar Verticale è la spina dorsale della base, nel Cantiere ci sta la macchina
## che chiude la guerra; le altre stanze stanno su un piano
const HANGAR_HEIGHT := 3
const HEIGHT := { RoomType.HANGAR: HANGAR_HEIGHT, RoomType.CANTIERE: 2 }
## Quello grande, del Robot, quelli piccoli, uno per navicella, e quello della navicella di supporto
const HANGARS := [RoomType.HANGAR, RoomType.HANGAR_NAVICELLA, RoomType.HANGAR_SUPPORTO]
## Demolire una stanza costa più che togliere un corridoio (2026-12-28): Fondi per chi la smonta,
## poche Leghe indietro e un paio di minuti di macerie
const DEMOLITION_REFUND := 0.3   # frazione delle Leghe spese che si recupera
const DEMOLITION_FUNDS := 0.4    # Fondi da pagare, in proporzione a quelli della costruzione
const RUBBLE_CYCLES := 24        # 2 minuti

## Stanze per le persone (GDD §2.3, Vitali e Sociali): chiunque può andarci e, se alimentate,
## fanno passare la Stanchezza (Alloggi) e lo Stress (Bar e simili), ridanno Salute (Infermeria),
## danno da mangiare (Mensa) o migliorano le abilità (Addestramento)
const CARE_ROOMS := [RoomType.ALLOGGI, RoomType.BAR, RoomType.INFERMERIA,
	RoomType.BIBLIOTECA, RoomType.SALA_GIOCHI, RoomType.GIARDINO_ZEN, RoomType.ADDESTRAMENTO, RoomType.MENSA]
## Stanze ricreative, per le ore di svago (relax obbligatorio della Psicotronica, dove conta anche la Mensa)
const RELAX_ROOMS := [RoomType.BAR, RoomType.BIBLIOTECA, RoomType.SALA_GIOCHI, RoomType.GIARDINO_ZEN]


# Carico in kW per livello (GDD §2.2): i Generatori producono, non assorbono
const LOAD_KW := {
	RoomType.GENERATORE: 0.0,
	RoomType.LABORATORIO: 3.0,
	RoomType.HANGAR: 5.0,
	RoomType.ALLOGGI: 1.0,
	RoomType.OFFICINA: 4.0,
	RoomType.BAR: 2.0,
	RoomType.INFERMERIA: 3.0,
	RoomType.ACCUMULATORE: 0.0,
	RoomType.DEPOSITO_SCORIE: 2.0,
	RoomType.SERRA: 2.0,
	RoomType.STABILIZZATORE: 3.0,
	RoomType.BIBLIOTECA: 2.0,
	RoomType.SALA_GIOCHI: 3.0,
	RoomType.GIARDINO_ZEN: 1.0,
	RoomType.RADAR: 3.0,
	RoomType.FONDERIA: 4.0,
	RoomType.GUARDIOLA: 1.0,
	RoomType.ADDESTRAMENTO: 2.0,
	RoomType.HANGAR_NAVICELLA: 1.0,
	RoomType.HANGAR_SUPPORTO: 1.0,
	RoomType.CANTIERE: 6.0,      # durante la carica molti di più (FinalProject.CHARGE_KW)
	RoomType.ARMERIA: 3.0,
	RoomType.MENSA: 1.0,
	RoomType.MAGAZZINO: 1.0,
	RoomType.CELLA: 2.0,
	RoomType.SALA_TRASMISSIONI: 2.0
}
## Energia (⚡) che ogni stanza consuma a ciclo per kW di carico: le stanze più potenti
## costano di più. Generatori e Accumulatori non consumano.
const ENERGY_PER_KW := 0.15


## Il costo di costruzione come si legge sui pulsanti (dig: Leghe in più per lo scavo).
static func cost_text(t: RoomType, dig := 0) -> String:
	return "%d⚙️ %d💰" % [BASE_COSTS[t] + dig, FUNDS_COSTS[t]]


static func width_of(t: RoomType) -> int:
	return WIDTH[t]


static func max_level_of(t: RoomType) -> int:
	return MAX_LEVELS.get(t, DEFAULT_MAX_LEVEL)


static func height_of(t: RoomType) -> int:
	return HEIGHT.get(t, 1)


func get_width() -> int:
	return width_of(type)


func get_height() -> int:
	return height_of(type)


## Caselle occupate dalla stanza nella sezione.
func cells() -> Array[Vector2i]:
	return footprint(type, position)


## Caselle che occuperebbe una stanza del tipo dato con l'angolo in alto a sinistra in cell.
static func footprint(t: RoomType, cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dy in height_of(t):
		for dx in width_of(t):
			result.append(cell + Vector2i(dx, dy))
	return result


func get_load_kw() -> float:
	return LOAD_KW[type] * level + extra_kw


## Energia consumata a ciclo dalla stanza accesa.
func get_energy_upkeep() -> float:
	return get_load_kw() * ENERGY_PER_KW


## Leghe spese per portare la stanza al livello attuale (costruzione e potenziamenti).
func invested_metal() -> int:
	return BASE_COSTS[type] + roundi(_upgrade_base(BASE_COSTS) * level * (level - 1) / 2.0)


## Leghe recuperate demolendola: metà della spesa, in proporzione agli HP rimasti.
func demolition_refund() -> int:
	return int(invested_metal() * DEMOLITION_REFUND * clampf(float(hp) / max_hp, 0.0, 1.0))


## Toglie HP e si ricorda perché, finché la stanza non è riparata del tutto.
func take_damage(amount: int, cause: String) -> void:
	if amount <= 0:
		return
	if hp >= max_hp:
		damage_by.clear()
	hp -= amount
	damage_by[cause] = int(damage_by.get(cause, 0)) + amount
	last_cause = cause


## Ripara la stanza; tornata come nuova si dimentica dei danni.
func repair(amount: int) -> void:
	hp = mini(hp + amount, max_hp)
	if hp >= max_hp:
		damage_by.clear()


## "terremoto −20, sovratensione −10", dalla causa più grave; vuoto se non si sa.
func damage_text() -> String:
	var causes := damage_by.keys()
	causes.sort_custom(func(a, b): return damage_by[a] > damage_by[b])
	return ", ".join(causes.map(func(c): return "%s −%d" % [c, damage_by[c]]))


func demolition_cost() -> int:
	return roundi(FUNDS_COSTS[type] * DEMOLITION_FUNDS)


## Su che costo si calcola il potenziamento: quello di costruzione. Dove il Robot non ha un hangar
## suo sono quelli delle navicelle ad alzarne il limite, e tutti insieme costano come quello grande.
func _upgrade_base(costs: Dictionary) -> float:
	var share := _share()
	return costs[RoomType.HANGAR] * share if share > 0.0 else float(costs[type])


func _share() -> float:
	return 1.0 / shaft["among"] if shaft.get("among", 0) > 0 else 0.0


func get_upgrade_metal_cost() -> int:
	return roundi(_upgrade_base(BASE_COSTS) * level)


func get_upgrade_funds_cost() -> int:
	return roundi(_upgrade_base(FUNDS_COSTS) * level)


func get_upgrade_research_cost() -> int:
	return roundi(20.0 * level * (_share() if _share() > 0.0 else 1.0))


func can_upgrade() -> bool:
	return level < max_level
