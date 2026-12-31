# armory.gd - L'Armeria e le armi montate sul Robot (2026-12-31)
# Il Robot porta quattro armi. Quattro ce le ha dall'inizio (DuelData.BASE_WEAPONS); le altre quattro
# le costruiscono i Tecnici Hangar nell'Armeria, una alla volta, con Leghe e Dati. Ognuna è fatta
# contro certe famiglie di mostri (DuelData.COUNTERS). Si cambiano quando si vuole dal pannello del
# Robot, ma con l'allarme già suonato ogni arma nuova ritarda la partenza di SWAP_SECONDS.
class_name Armory
extends RefCounted

const SLOTS := 4
const SWAP_SECONDS := 8.0
## metal e data si pagano quando si comincia; work: quanto lavoro chiede, nella stessa misura delle
## riparazioni in Officina (ResourceManager.forge_rate)
const PLANS := {
	"arpione": { "metal": 25, "data": 15, "work": 180 },
	"lanciafiamme": { "metal": 35, "data": 30, "work": 220 },
	"raggio_gelante": { "metal": 30, "data": 40, "work": 220 },
	"trivella": { "metal": 50, "data": 40, "work": 260 },
}


## Lo stato di una partita nuova. mounted: le armi sul Robot, posto per posto; built: quelle costruite;
## making: quella in lavorazione; work: lavoro già fatto su di lei.
static func blank() -> Dictionary:
	return { "mounted": DuelData.BASE_WEAPONS.duplicate(), "built": [], "making": "", "work": 0 }


static func state() -> Dictionary:
	return GameState.arms


# --- Le armi ---

static func mounted() -> Array:
	return state()["mounted"].duplicate()


## Tutte quelle che si hanno, prima quelle di sempre.
static func owned() -> Array:
	return DuelData.BASE_WEAPONS + DuelData.FORGED_WEAPONS.filter(func(id): return id in state()["built"])


## Quelle che si hanno e non sono sul Robot.
static func spare() -> Array:
	return owned().filter(func(id): return id not in state()["mounted"])


## Mette un'arma in un posto; se era già su un altro posto si scambiano. Ritorna false se non ce l'hai.
static func mount(slot: int, id: String) -> bool:
	var now: Array = state()["mounted"]
	if slot < 0 or slot >= SLOTS or id not in owned():
		return false
	if WorldManager.is_alarm() and not GameState.attack.has("arms"):
		GameState.attack["arms"] = now.duplicate()      # com'era all'allarme: contano i cambi rispetto a qui
	var other := now.find(id)
	if other >= 0:
		now[other] = now[slot]
	now[slot] = id
	return true


## Le armi montate dopo l'allarme: di tanto si parte più tardi, in secondi.
static func delay() -> float:
	if not GameState.attack.has("arms"):
		return 0.0
	return SWAP_SECONDS * state()["mounted"].filter(func(id): return id not in GameState.attack["arms"]).size()


## L'arma fatta per una famiglia di mostri ("" se non ce n'è una).
static func made_for(family: String) -> String:
	for id: String in DuelData.COUNTERS:
		if family in DuelData.COUNTERS[id]:
			return id
	return ""


## Le quattro montate arrivano a chi vola?
static func reaches_sky() -> bool:
	return state()["mounted"].any(func(id): return DuelData.WEAPONS[id]["air"])


# --- La stanza ---

## L'Armeria (null se non c'è): ne basta una.
static func room() -> RoomData:
	if GameState.base_graph == null:
		return null
	for r: RoomData in GameState.base_graph.nodes.values():
		if r.type == RoomData.RoomType.ARMERIA:
			return r
	return null


## Quelle che si possono ancora costruire.
static func to_build() -> Array:
	return DuelData.FORGED_WEAPONS.filter(func(id): return id not in state()["built"])


## Perché un'arma non si può cominciare adesso ("" se si può).
static func plan_error(id: String) -> String:
	if room() == null:
		return "Serve un'Armeria"
	if id in state()["built"]:
		return "Già costruita"
	if state()["making"] != "":
		return "Una alla volta: prima va finito %s" % article(state()["making"])
	if not BaseManager.can_pay(PLANS[id]["metal"], 0, PLANS[id]["data"]):
		return "Servono %d⚙️ e %d💾" % [PLANS[id]["metal"], PLANS[id]["data"]]
	return ""


## Comincia un'arma: si paga adesso.
static func start(id: String) -> bool:
	if plan_error(id) != "":
		return false
	GameState.resources["leghe"] -= PLANS[id]["metal"]
	GameState.resources["dati"] -= PLANS[id]["data"]
	state()["making"] = id
	state()["work"] = 0
	GameState.resources_changed.emit()
	return true


## Un'ora di lavoro. Ritorna l'arma finita, "" se nessuna.
static func forge(amount: int) -> String:
	var id: String = state()["making"]
	if id == "" or amount <= 0:
		return ""
	state()["work"] += amount
	if state()["work"] < PLANS[id]["work"]:
		return ""
	state()["built"].append(id)
	state()["making"] = ""
	state()["work"] = 0
	return id


## Quanto manca, da 0 a 1.
static func progress() -> float:
	var id: String = state()["making"]
	return float(state()["work"]) / PLANS[id]["work"] if id != "" else 0.0


## «l'Arpione», «il Lanciafiamme», «la Trivella», «il Raggio Gelante».
static func article(id: String) -> String:
	return { "arpione": "l'", "trivella": "la ", "lama_stellare": "la ", "salva_missili": "la " }.get(id, "il ") + DuelData.NAMES[id]


# --- Partite salvate ---

static func from_save(data: Dictionary) -> Dictionary:
	var arms := blank()
	arms["built"] = data.get("built", []).filter(func(id): return id in DuelData.FORGED_WEAPONS)
	if PLANS.has(data.get("making", "")) and data["making"] not in arms["built"]:
		arms["making"] = data["making"]
		arms["work"] = int(data.get("work", 0))
	var on_robot := []
	for id in data.get("mounted", []):
		if id in DuelData.BASE_WEAPONS + arms["built"] and id not in on_robot:
			on_robot.append(id)
	if on_robot.size() == SLOTS:
		arms["mounted"] = on_robot
	return arms
