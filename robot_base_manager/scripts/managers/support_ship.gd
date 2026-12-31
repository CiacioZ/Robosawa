# support_ship.gd - La navicella di supporto (GDD §2.2, 2026-12-29)
# Facoltativa, per tutti i Robot: la guida un Pilota in più, che non fa parte dell'equipaggio, e
# parte da un hangar suo con le regole di tutti i pozzi (LaunchBays). Nella stiva porta dei carichi
# da usare contro il Boss, uno per scambio: li prepara l'Officina con le Leghe, e intanto chi ci
# lavora non ripara il Robot. Il giocatore sceglie che cosa caricare; quello che manca l'Officina lo
# prepara da sola. Nella Sortita vola dietro alle altre senza sparare: se cade si perde il carico.
# Il Modulare può portarci braccia e gambe, al posto della catapulta: lanci facili anche lontano
# dalla base, e un pezzo mancato si riprende. Con la catapulta la navicella resta alla base.
class_name SupportShip
extends RefCounted

## work: quanto lavoro chiede, nella stessa misura degli HP riparati (ResourceManager.repair_jobs);
## tech: la tecnologia che serve; single: nella stiva ne sta uno solo
const LOADS := {
	"refrigerante": { "name": "Refrigerante", "short": "Freddo", "icon": "🧊", "metal": 6, "work": 30,
		"text": "azzera il calore del Robot: tutte le armi tornano usabili" },
	"piastre": { "name": "Piastre di ricambio", "short": "Piastre", "icon": "🛡", "metal": 12, "work": 50,
		"text": "ridanno al Robot il 25% dei suoi HP, durante lo scontro" },
	"caricatore": { "name": "Caricatore", "short": "Caricat.", "icon": "🔋", "metal": 10, "work": 40,
		"text": "le armi che si stanno ricaricando sono subito pronte" },
	"arma": { "name": "Arma a Chiamata", "short": "Arma", "icon": "⚔", "metal": 24, "work": 100, "tech": "arma_chiamata", "single": true,
		"text": "l'arma gigante: un colpo fortissimo su qualunque parte del mostro (30⚡)" },
}
const PLATES_HEAL := 0.25
const HULL := 45                 # HP della navicella, più HULL_PER_LEVEL per livello del suo hangar
const HULL_PER_LEVEL := 10
const MAX_HOLD := 4
## Il Modulare: come partono braccia e gambe
const CATAPULT := "catapulta"
const SHIP := "navicella"


## Lo stato di una partita nuova. hold: che cosa si vuole in ogni posto della stiva ("" = niente);
## stock: carichi pronti; work: lavoro già fatto su quelli a metà; first: l'Officina prepara i
## carichi prima di riparare; fly: parte col Robot; launcher: la scelta del Modulare ("" = quella
## che propone il gioco).
static func blank() -> Dictionary:
	return { "pilot": -1, "hold": ["refrigerante", "piastre", "", ""], "stock": {}, "work": {}, "first": false, "fly": true, "launcher": "" }


static func state() -> Dictionary:
	return GameState.support


# --- Hangar e Pilota ---

## Il suo hangar (null se non c'è).
static func hangar() -> RoomData:
	if GameState.base_graph == null:
		return null
	for room: RoomData in GameState.base_graph.nodes.values():
		if room.type == RoomData.RoomType.HANGAR_SUPPORTO:
			return room
	return null


## Chi la guida (null se nessuno).
static func pilot() -> StaffData:
	if state()["pilot"] == -1:
		return null
	for s: StaffData in GameState.staff:
		if s.id == state()["pilot"]:
			return s
	return null


static func is_pilot(s: StaffData) -> bool:
	return s != null and s.id == state()["pilot"]


## Ha tutto quello che le serve: un hangar e chi la guida.
static func is_ready() -> bool:
	return hangar() != null and pilot() != null


## Perché adesso non può partire ("" se può). way: ScrambleTime.support_entry(), se già calcolato.
static func grounded(way := {}) -> String:
	var bay := hangar()
	var who := pilot()
	if bay == null:
		return "non ha un hangar"
	if who == null:
		return "non ha un Pilota"
	if not who.can_pilot():
		return "%s non è in grado di pilotare" % who.name
	if LaunchBays.hangar_error(bay) != "":
		return LaunchBays.hangar_error(bay)
	if way.get("seconds", 0.0) == ScrambleTime.UNREACHABLE:
		return "%s non riesce a raggiungere il suo hangar" % who.name
	return ""


## Parte col Robot al prossimo lancio?
static func flies() -> bool:
	if grounded() != "":
		return false
	return launcher() == SHIP if is_modular() else state()["fly"]


static func max_hp() -> int:
	var bay := hangar()
	return HULL + HULL_PER_LEVEL * (bay.level if bay != null else 1)


# --- La stiva ---

## Posti nella stiva: due, più uno per ogni potenziamento dell'hangar.
static func hold_size() -> int:
	var bay := hangar()
	return mini(1 + bay.level, MAX_HOLD) if bay != null else 0


static func load_name(id: String) -> String:
	return LOADS[id]["name"] if LOADS.has(id) else "Vuoto"


static func can_make(id: String) -> bool:
	return LOADS.has(id) and (not LOADS[id].has("tech") or ResearchManager.has(LOADS[id]["tech"]))


## I posti della stiva: [{ id, ready, progress }]; progress va da 0 a 1 mentre l'Officina ci lavora.
static func slots() -> Array:
	var left: Dictionary = state()["stock"].duplicate()
	var result := []
	var started := {}
	for i in hold_size():
		var id: String = state()["hold"][i]
		var ready: bool = left.get(id, 0) > 0
		if ready:
			left[id] -= 1
		var progress := 1.0 if ready else 0.0
		if LOADS.has(id) and not ready and not started.has(id):
			started[id] = true
			progress = float(state()["work"].get(id, 0)) / LOADS[id]["work"]
		result.append({ "id": id, "ready": ready, "progress": progress })
	return result


## I carichi pronti, quelli che parte per portare.
static func loaded() -> Array:
	return slots().filter(func(s): return s["ready"]).map(func(s): return s["id"])


## Per la scheda del suo hangar.
static func describe_hold(can_grow := false) -> String:
	var parts := []
	for s: Dictionary in slots():
		if s["id"] != "":
			parts.append("%s %s%s" % [LOADS[s["id"]]["icon"], load_name(s["id"]), "" if s["ready"] else " (in Officina, %d%%)" % int(s["progress"] * 100)])
	return "Stiva da %d%s: %s" % [hold_size(), ", un posto in più per livello" if can_grow else "",
		", ".join(parts) if not parts.is_empty() else "vuota, scegli i carichi dal pannello del Robot"]


## Che cosa si può mettere in un posto: niente, o un carico (uno solo di quelli unici).
static func choices(slot: int) -> Array:
	var list := [""]
	for id: String in LOADS:
		if can_make(id) and (not LOADS[id].get("single", false) or not _elsewhere(id, slot)):
			list.append(id)
	return list


static func _elsewhere(id: String, slot: int) -> bool:
	for i in hold_size():
		if i != slot and state()["hold"][i] == id:
			return true
	return false


## Sceglie il carico di un posto. Quelli già pronti tolti dalla stiva restano da parte.
static func choose(slot: int, id: String) -> bool:
	if slot < 0 or slot >= hold_size() or id not in choices(slot):
		return false
	state()["hold"][slot] = id
	return true


## Un carico usato, o perso con la navicella.
static func spend(id: String) -> void:
	state()["stock"][id] = maxi(state()["stock"].get(id, 0) - 1, 0)


# --- L'Officina ---

## I carichi da preparare, in ordine di posto: ogni tipo una volta sola.
static func to_make() -> Array:
	var list := []
	for s: Dictionary in slots():
		if not s["ready"] and can_make(s["id"]) and s["id"] not in list:
			list.append(s["id"])
	return list


## Un'ora di lavoro su un carico. Le Leghe si pagano quando si comincia. Ritorna { left: lavoro
## avanzato, metal: Leghe spese, done: vero se è pronto }.
static func prepare(id: String, amount: int) -> Dictionary:
	var result := { "left": amount, "metal": 0, "done": false }
	var data: Dictionary = LOADS[id]
	var work: Dictionary = state()["work"]
	if not work.has(id):
		if GameState.resources["leghe"] < data["metal"]:
			return result
		GameState.resources["leghe"] -= data["metal"]
		result["metal"] = data["metal"]
		work[id] = 0
	var given := mini(amount, data["work"] - work[id])
	work[id] += given
	result["left"] = amount - given
	if work[id] >= data["work"]:
		work.erase(id)
		state()["stock"][id] = state()["stock"].get(id, 0) + 1
		result["done"] = true
	return result


# --- Il Modulare: catapulta o navicella ---

static func is_modular() -> bool:
	return GameState.robot_archetype == GameData.RobotArchetype.MODULARE_MAGNETICO


## I Tecnici per la catapulta ci sono? Conta il posto di lavoro: all'allarme accorre anche chi dorme.
static func has_catapult() -> bool:
	if GameState.robot == null:
		return false
	var crew := GameState.staff.filter(func(s): return s.role == StaffData.Role.TECNICO_HANGAR and s.catatonic_cycles == 0 and not s.mad \
		and [s.post_room_id, s.assigned_room_id].any(func(id): return LaunchBays.launches_pieces(GameState.base_graph.nodes.get(id))))
	return crew.size() >= GameState.robot.get_required_support()


## L'attacco (o la regione indicata) è lontano dalla base? La sua regione e quelle confinanti sono vicine.
static func is_far(where := WorldManager.defending()) -> bool:
	if not WorldManager.is_active() or not WorldManager.is_alarm():
		return false
	if where == "":
		where = WorldManager.our_targets()[0]
	return where != GameState.home_region and where not in WorldData.NEAR.get(GameState.home_region, [])


## Da dove partono i pezzi, se si può: la navicella quando il lancio è lontano, la catapulta quando
## è vicino.
static func suggested() -> String:
	if grounded() != "":
		return CATAPULT
	return SHIP if is_far() or not has_catapult() else CATAPULT


## Come partono i pezzi in questo attacco: la scelta del giocatore, o quella proposta.
static func launcher() -> String:
	if grounded() != "":
		return CATAPULT
	return state()["launcher"] if state()["launcher"] != "" else suggested()


# --- Partite salvate ---

## Chi aveva già ricercato l'Arma a Chiamata riceve l'hangar della navicella che la porta.
static func convert_old_base() -> bool:
	return ResearchManager.has("arma_chiamata") and hangar() == null and GameState.robot != null \
		and LaunchBays.add_free_hangar(RoomData.RoomType.HANGAR_SUPPORTO, 1)
