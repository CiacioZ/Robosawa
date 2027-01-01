# spare_parts.gd - Il Magazzino e i ricambi (2026-12-31)
# Quando l'Officina non ha altro da fare (né Robot da riparare, né carichi, né blocchi) prepara ricambi
# con le Leghe che avanzano, e il Magazzino li conserva. Il Robot che torna rotto se li monta subito,
# finché ce n'è bisogno; oppure se ne spende uno a mano per una stanza rovinata o il pozzo di un hangar,
# che tornano a posto all'istante, anche con l'allarme che suona. Se in una base ce n'è, i ladri vanno lì.
class_name SpareParts
extends RefCounted

const PER_LEVEL := 3
const SHARE := 0.2               # quanta parte del Robot rimette a posto un ricambio
const WORTH := 0.6               # si monta solo se se ne usa almeno tanto
## Che cosa costa farne uno. work è nella stessa misura dei carichi e delle armi (ResourceManager.workshop_crew):
## in una stanza piccola è quello che ci vorrebbe a riparare gli stessi HP, ma fatto prima
const METAL := 15
const WORK := 200
const KEEP := 60                 # le ultime Leghe non si toccano


static func blank() -> Dictionary:
	return { "count": 0, "work": 0, "auto": true }


static func state() -> Dictionary:
	return GameState.parts


## Il Magazzino (null se non c'è): ne basta uno.
static func room() -> RoomData:
	if GameState.base_graph == null:
		return null
	for r: RoomData in GameState.base_graph.nodes.values():
		if r.type == RoomData.RoomType.MAGAZZINO:
			return r
	return null


static func capacity() -> int:
	var store := room()
	return 0 if store == null else store.level * PER_LEVEL


## Ricambi pronti: senza Magazzino non ce n'è.
static func stock() -> int:
	return mini(state()["count"], capacity())


## Al buio, allagato, squarciato o con gli intrusi dentro non si prende e non si mette niente.
static func is_shut() -> bool:
	return why_shut() != ""


## «Il Magazzino è al buio»; "" se ci si può entrare.
static func why_shut() -> String:
	var store := room()
	if store == null:
		return "Serve un Magazzino"
	if store.invaded:
		return "Nel Magazzino ci sono gli intrusi"
	if store.flooded:
		return "Il Magazzino è allagato"
	if store.breached:
		return "Il Magazzino è squarciato"
	return "" if store.is_active and store.powered else "Il Magazzino è al buio"


## C'è posto e ci sono abbastanza Leghe per farne un altro (o ce n'è uno a metà).
static func wants() -> bool:
	return not is_shut() and stock() < capacity() and (state()["work"] > 0 or GameState.resources["leghe"] >= METAL + KEEP)


# --- Farli ---

## Un po' di lavoro in Officina. Ritorna { metal: Leghe spese, made: quanti ne ha finiti }.
static func prepare(amount: int) -> Dictionary:
	var done := { "metal": 0, "made": 0 }
	while amount > 0 and wants():
		if state()["work"] == 0:
			GameState.resources["leghe"] -= METAL
			done["metal"] += METAL
		var step := mini(amount, WORK - state()["work"])
		state()["work"] += step
		amount -= step
		if state()["work"] >= WORK:
			state()["work"] = 0
			state()["count"] = stock() + 1
			done["made"] += 1
	return done


# --- Usarli ---

## HP che ridà un ricambio.
static func part_hp(robot: RobotData) -> int:
	return maxi(roundi(robot.max_hp * SHARE), 1)


## Quanti ne servono adesso al Robot.
static func needed(robot: RobotData = GameState.robot) -> int:
	return 0 if robot == null else floori(float(robot.max_hp - robot.hp) / part_hp(robot) + 1.0 - WORTH)


## Monta i ricambi sul Robot, dall'elemento più malridotto; at_most: solo uno, se li si monta a mano.
## Ritorna quanti ne ha usati.
static func fit_robot(at_most := 99) -> int:
	var robot: RobotData = GameState.robot
	if robot == null or is_shut():
		return 0
	var used := 0
	while used < at_most and stock() > 0 and needed(robot) > 0:
		var left := part_hp(robot)
		for element: Dictionary in robot.damaged_elements():
			left -= robot.mend(element, left)
			if left <= 0:
				break
		state()["count"] = stock() - 1
		used += 1
	return used


## Perché non si può spendere un ricambio per una stanza ("" se si può). Vale anche per il suo pozzo.
static func fix_error(target: RoomData) -> String:
	if target == null or not is_broken(target):
		return "Qui non c'è niente da aggiustare"
	if is_shut():
		return why_shut()
	if stock() <= 0:
		return "Non ci sono ricambi pronti"
	if target.invaded:
		return "Ci sono gli intrusi dentro"
	return ""


## Rovinata, o col pozzo di lancio rovinato.
static func is_broken(target: RoomData) -> bool:
	return target.hp < target.max_hp or LaunchBays.shaft_ratio(target) < 1.0


## Toglie dei ricambi (rubati, o usati). Ritorna quanti ne ha tolti davvero.
static func take(amount: int) -> int:
	var taken := mini(amount, stock())
	state()["count"] = stock() - taken
	return taken


static func put_back(amount: int) -> void:
	state()["count"] = mini(stock() + amount, capacity())


## Il Magazzino non c'è più, e con lui quello che conteneva.
static func lose_all() -> void:
	state()["count"] = 0
	state()["work"] = 0


static func from_save(data: Dictionary) -> Dictionary:
	var result := blank()
	result["count"] = maxi(int(data.get("count", 0)), 0)
	result["work"] = clampi(int(data.get("work", 0)), 0, WORK - 1)
	result["auto"] = bool(data.get("auto", true))
	return result


# --- In parole ---

## «3 ricambi su 6», «un ricambio su 3».
static func describe() -> String:
	var n := stock()
	return "%s su %d" % ["nessun ricambio" if n == 0 else "un ricambio" if n == 1 else "%d ricambi" % n, capacity()]
