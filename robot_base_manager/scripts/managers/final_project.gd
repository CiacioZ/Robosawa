# final_project.gd - Il Progetto Finale: la macchina che chiude la guerra (GDD §6.4, 2026-12-30)
# Nell'Atto III si costruisce dentro la base, in una stanza apposta (il Cantiere), in tre fasi. Ognuna
# mette al lavoro una parte diversa della base:
#   1. il corpo: sei blocchi fatti in Officina, che intanto non ripara il Robot, e montati nel
#      Cantiere dai Manutentori;
#   2. il motore: un nucleo alieno che ha il Generale, un mostro mai visto da queste parti: si vince
#      in battaglia, lo studiano i Laboratori liberi e poi si monta;
#   3. il pieno: per qualche minuto il Cantiere assorbe CHARGE_KW; se manca la corrente aspetta.
# Lo stato sta in GameState.project, non nella stanza: se il Cantiere crolla o si demolisce, nel
# prossimo si riprende da dove si era rimasti.
class_name FinalProject
extends RefCounted

const PHASES := 3
const PHASE_NAMES := ["Il corpo", "Il motore", "Il pieno"]
const SITE_TYPE := RoomData.RoomType.CANTIERE

# --- Fase 1 ---
const BLOCKS := 6
const BLOCK_METAL := 120
const BLOCK_WORK := 80           # nella stessa misura degli HP riparati (ResourceManager.repair_jobs)
const MOUNT_WORK := 60           # per montare un blocco
## Quanto monta in un'ora un Manutentore, più un decimo per ogni punto di Riparazione
const MOUNT_RATE := 3.0
const MOUNT_SKILL := "riparazione"
const MOUNT_SKILL_DIVISOR := 10.0

# --- Fase 2 ---
## Il nucleo: "" non si sa ancora dov'è, poi ce l'ha il Generale, è nei Laboratori, è pronto, è montato
const SOUGHT := "cercato"
const WON := "preso"
const STUDIED := "studiato"
const FITTED := "montato"
const STUDY := 2400              # decimi di ricerca (ResearchManager.lab_speed × 10)
const STUDY_DATA := 600          # Dati, un po' alla volta mentre si studia
const CORE_WORK := 120           # per montarlo

# --- Fase 3 ---
const CHARGE_KW := 40.0
const CHARGE := 48               # cicli di carica (4 minuti)

# --- Gli alieni ---
## Vengono a fermarla una volta per fase, a lavoro avviato (RaidManager): quanto dev'essere avanti il
## corpo, lo studio del nucleo (da 0 a 1) e la carica (in cicli). Durante la carica è un assedio
const RAID_BODY := 0.4
const RAID_STUDY := 0.25
const RAID_CHARGE := 6
## Che cosa si perde se arrivano: blocchi, e quale parte dello studio o della carica
const LOST_BLOCKS := 2
const LOST_SHARE := 0.5


## Lo stato di una partita nuova. blocks: montati; stock: fatti e non ancora montati; work: lavoro
## già fatto sul prossimo; mount: su quello che si sta montando (o sul nucleo); general: chi ha il
## nucleo, { family, species }; first: l'Officina fa prima i blocchi, poi ripara; raids: l'ultima fase
## in cui gli alieni sono venuti a fermarla.
static func blank() -> Dictionary:
	return { "blocks": 0, "stock": 0, "work": 0, "mount": 0, "core": "", "general": {}, "study": 0, "charge": 0, "charging": false,
		"first": false, "raids": 0 }


static func state() -> Dictionary:
	return GameState.project


# --- A che punto è ---

## La fase in corso, da 1 a 3; 4 quando la macchina è pronta.
static func phase() -> int:
	var p := state()
	if p["blocks"] < BLOCKS:
		return 1
	if p["core"] != FITTED:
		return 2
	return 3 if p["charge"] < CHARGE else 4


static func phases_done() -> int:
	return phase() - 1


static func is_ready() -> bool:
	return phase() > PHASES


## Quanto è completa una fase, da 0 a 1.
static func progress(which: int) -> float:
	var p := state()
	match which:
		1:
			# Un blocco vale metà quando è fatto e metà quando è montato
			var halves: float = p["blocks"] * 2.0 + p["stock"]
			if p["blocks"] + p["stock"] < BLOCKS:
				halves += float(p["work"]) / BLOCK_WORK
			if p["stock"] > 0:
				halves += float(p["mount"]) / MOUNT_WORK
			return clampf(halves / (BLOCKS * 2.0), 0.0, 1.0)
		2:
			match p["core"]:
				WON:
					return 0.3 + 0.5 * p["study"] / STUDY
				STUDIED:
					return 0.8 + 0.2 * p["mount"] / CORE_WORK
				FITTED:
					return 1.0
			return 0.0
		3:
			return float(p["charge"]) / CHARGE
	return 0.0


## Tutta la macchina, da 0 a 100.
static func percent() -> int:
	var total := 0.0
	for i in PHASES:
		total += progress(i + 1)
	return int(total / PHASES * 100.0)


# --- Il Cantiere ---

## La stanza (null se non c'è ancora).
static func site() -> RoomData:
	if GameState.base_graph == null:
		return null
	for room: RoomData in GameState.base_graph.nodes.values():
		if room.type == SITE_TYPE:
			return room
	return null


## Perché non si può costruire ("" se si può).
static func site_error() -> String:
	if StoryManager.act() < 3:
		return "Il Cantiere arriva con l'Atto III"
	if site() != null:
		return "Il Cantiere è uno solo, e c'è già"
	return ""


## Il Cantiere sta lavorando: acceso, alimentato, agibile e con qualcuno di turno.
static func is_working() -> bool:
	var room := site()
	return room != null and room.is_active and room.powered \
		and not (room.flooded or room.breached or room.infested or room.invaded) and StaffRules.is_manned(room)


## La corrente in più che assorbe durante la carica: va rimessa a posto quando si comincia, quando si
## finisce e quando si carica una partita.
static func set_load() -> void:
	var room := site()
	if room != null:
		room.extra_kw = extra_kw() if state()["charging"] else 0.0


static func extra_kw() -> float:
	return CHARGE_KW - RoomData.LOAD_KW[SITE_TYPE]


## I kW che al Cantiere devono ancora arrivare perché la carica vada avanti: se adesso è al buio, tutti.
static func needed_kw() -> float:
	var room := site()
	if room != null and room.powered:
		return 0.0 if state()["charging"] else extra_kw()
	return CHARGE_KW


## Con la Fotonica di notte i Generatori sono fermi: la carica si interrompe fino all'alba, e quanti
## kW avanzano si può dire solo di giorno.
static func is_dark() -> bool:
	return GameState.energy_type == GameData.EnergyType.FOTONICA and not GameState.is_daytime()


# --- Fase 1: i blocchi ---

## L'Officina deve farne ancora? Comincia appena c'è il Cantiere.
static func wants_blocks() -> bool:
	return StoryManager.act() == 3 and site() != null and state()["blocks"] + state()["stock"] < BLOCKS \
		and (state()["work"] > 0 or GameState.resources["leghe"] >= BLOCK_METAL)


## Un'ora di lavoro sul blocco in corso. Le Leghe si pagano quando si comincia.
## Ritorna { metal: Leghe spese, made: blocchi finiti }.
static func make_blocks(amount: int) -> Dictionary:
	var result := { "metal": 0, "made": 0 }
	var p := state()
	while amount > 0 and p["blocks"] + p["stock"] < BLOCKS:
		if p["work"] <= 0:
			if GameState.resources["leghe"] < BLOCK_METAL:
				break
			GameState.resources["leghe"] -= BLOCK_METAL
			result["metal"] += BLOCK_METAL
		var given := mini(amount, BLOCK_WORK - p["work"])
		p["work"] += given
		amount -= given
		if p["work"] >= BLOCK_WORK:
			p["work"] = 0
			p["stock"] += 1
			result["made"] += 1
	return result


# --- Fase 2: il nucleo ---

## Il prossimo attacco lo guida il Generale?
static func waits_for_general() -> bool:
	return StoryManager.act() == 3 and state()["core"] == SOUGHT


## Il corpo è finito: si scopre chi ha il nucleo, un mostro che non viene dal nostro Bioma e, finché ce
## n'è, uno mai affrontato in questa partita (GameState.bestiary). Arriva col prossimo attacco.
static func find_general() -> void:
	var strangers := []
	for biome: int in EnemyData.SPECIES:
		if biome != GameState.base_type:
			for family: String in EnemyData.SPECIES[biome]:
				strangers.append({ "family": family, "species": EnemyData.SPECIES[biome][family].duplicate() })
	var unseen := strangers.filter(func(s): return not GameState.bestiary.has(s["species"][0]))
	state()["general"] = (strangers if unseen.is_empty() else unseen).pick_random()
	state()["core"] = SOUGHT
	# Se c'è già un attacco in corso il suo nemico resta quello: il Generale viene dopo
	if not WorldManager.is_alarm():
		EnemyManager.plan_next()


## Il Generale come avversario, al livello di adesso (EnemyManager.plan_next).
static func general_encounter() -> Dictionary:
	var g: Dictionary = state()["general"]
	return { "family": g["family"], "name": EnemyData.FAMILIES[g["family"]]["name"], "nemesis": false, "ability": "",
		"level": EnemyManager.current_level(), "general": true, "species": (g["species"] as Array).duplicate() }


## «Karapax», "" se non si sa ancora chi è.
static func general_name() -> String:
	return state()["general"].get("species", ["", ""])[1]


## Dopo lo scontro col Generale: se si vince il nucleo va in Laboratorio, se no lui torna la volta dopo.
static func on_general_fought(victory: bool) -> void:
	if victory:
		state()["core"] = WON
		state()["mount"] = 0
	EnemyManager.plan_next()


## Quanto studiano in un'ora i Laboratori liberi, in decimi.
static func study_rate() -> int:
	var speed := 0.0
	for lab_id in ResearchManager.free_labs():
		speed += ResearchManager.lab_speed(lab_id)
	return roundi(speed * 10.0)


## I Dati che servono per quest'ora di studio.
static func study_cost(rate: int) -> int:
	return ceili(float(mini(rate, STUDY - state()["study"])) * STUDY_DATA / STUDY)


# --- Fase 3: la carica ---

## Comincia (o ferma) la carica. Ritorna false se la macchina non è ancora completa.
static func charge(on: bool) -> bool:
	if on and (phase() != 3 or site() == null):
		return false
	state()["charging"] = on
	set_load()
	return true


# --- Gli alieni vengono a fermarla ---

## La fase in cui tocca a un'incursione adesso (0 = nessuna): una per fase, a lavoro avviato.
static func raid_due() -> int:
	var p := state()
	var at := phase()
	if StoryManager.act() != 3 or site() == null or at > PHASES or p["raids"] >= at:
		return 0
	var ripe := false
	match at:
		1:
			ripe = progress(1) >= RAID_BODY
		2:
			ripe = p["core"] == STUDIED or p["core"] == WON and p["study"] >= STUDY * RAID_STUDY
		3:
			ripe = p["charging"] and p["charge"] >= RAID_CHARGE
	return at if ripe else 0


## Al Cantiere non si arriva a piedi da nessun hangar: gli Addetti Sicurezza non possono difenderlo.
static func is_cut_off() -> bool:
	if site() == null:
		return false
	var reached := RaidMap.new(GameState.base_graph).field(RaidMap.floor_cells(site().id))
	var hangars: Array = GameState.base_graph.nodes.values().filter(func(r): return LaunchBays.is_hangar(r))
	return not hangars.is_empty() and not hangars.any(func(r): return reached.has(RaidMap.floor_cells(r.id)[0]))


## La stanza a cui puntano: il Laboratorio che sta studiando il nucleo, se no il Cantiere (-1 se non c'è).
static func raid_target() -> int:
	if state()["core"] == WON:
		var labs := ResearchManager.free_labs()
		labs.sort_custom(func(a, b): return ResearchManager.lab_speed(a) > ResearchManager.lab_speed(b))
		if not labs.is_empty():
			return labs[0]
	return site().id if site() != null else -1


## Che cosa si perderebbe adesso, in poche parole ("" se niente).
static func stake() -> String:
	var p := state()
	match phase():
		1:
			var lost: int = mini(p["stock"] + p["blocks"], LOST_BLOCKS)
			return "" if lost == 0 else "un blocco" if lost == 1 else "%d blocchi" % lost
		2:
			return "metà dello studio" if p["core"] == WON else "il montaggio" if p["core"] == STUDIED and p["mount"] > 0 else ""
		3:
			return "metà della carica" if p["charge"] > 0 else ""
	return ""


## Ci sono arrivati: si perde una parte del lavoro della fase in corso, mai una fase finita.
## Ritorna il testo per il giocatore ("" se non c'era niente da perdere).
static func sabotage() -> String:
	var p := state()
	match phase():
		1:
			var lost := 0
			while lost < LOST_BLOCKS and p["stock"] + p["blocks"] > 0:
				var pile := "stock" if p["stock"] > 0 else "blocks"
				p[pile] -= 1
				lost += 1
			p["mount"] = 0
			return "" if lost == 0 else "Distrutto un blocco della macchina." if lost == 1 else "Distrutti %d blocchi della macchina." % lost
		2:
			if p["core"] == WON:
				p["study"] = int(p["study"] * (1.0 - LOST_SHARE))
				return "Lo studio del nucleo torna al %d%%." % int(100.0 * p["study"] / STUDY)
			if p["core"] == STUDIED:
				p["mount"] = 0
				return "Il montaggio del nucleo ricomincia da capo."
		3:
			p["charge"] = int(p["charge"] * (1.0 - LOST_SHARE))
			return "La carica scende al %d%%." % int(100.0 * p["charge"] / CHARGE)
	return "La macchina ha retto."


# --- Il ciclo ---

## Un'ora nel Cantiere e nei Laboratori. mount: quanto montano quelli di turno (ResourceManager).
## Ritorna che cos'è successo: "blocco", "corpo", "studiato", "motore", "pieno".
static func on_cycle(mount: int) -> Array[String]:
	var events: Array[String] = []
	if StoryManager.act() != 3:
		return events
	var p := state()
	match phase():
		1:
			if p["stock"] > 0 and mount > 0:
				p["mount"] += mount
				if p["mount"] >= MOUNT_WORK:
					p["mount"] = 0 if p["stock"] == 1 else p["mount"] - MOUNT_WORK
					p["stock"] -= 1
					p["blocks"] += 1
					events.append("blocco")
					if p["blocks"] >= BLOCKS:
						p["mount"] = 0
						find_general()
						events.append("corpo")
		2:
			if p["core"] == WON:
				var rate := study_rate()
				var cost := study_cost(rate)
				if rate > 0 and GameState.resources["dati"] >= cost:
					GameState.resources["dati"] -= cost
					p["study"] = mini(p["study"] + rate, STUDY)
					if p["study"] >= STUDY:
						p["core"] = STUDIED
						events.append("studiato")
			elif p["core"] == STUDIED and mount > 0:
				p["mount"] += mount
				if p["mount"] >= CORE_WORK:
					p["mount"] = 0
					p["core"] = FITTED
					events.append("motore")
		3:
			if p["charging"] and is_working():
				p["charge"] += 1
				if p["charge"] >= CHARGE:
					charge(false)
					events.append("pieno")
	if site() == null and p["charging"]:
		charge(false)
	return events


# --- Partite salvate ---

## Fino al 2026-12-30 le fasi si avviavano dal pannello Ricerca: quelle fatte restano fatte, e quella
## che era in corso (già pagata) vale come finita.
static func convert_old_story(story: Dictionary) -> void:
	var done := int(story.get("project_stage", 0)) + int(bool(story.get("project_active", false)))
	var p := state()
	if done >= 1:
		p["blocks"] = BLOCKS
	if done >= 2:
		p["core"] = FITTED
	elif done == 1:
		find_general()
	if done >= 3:
		p["charge"] = CHARGE
