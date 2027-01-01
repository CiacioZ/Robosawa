# sim_bot.gd - Giocatore automatico per il bilanciamento (task.md §14.2)
# Gioca una partita intera sulla scena vera della base, senza grafica e senza aspettare
# il tempo reale: ogni ciclo di 5 s viene simulato chiamando i manager come farebbe il
# timer. Prende le decisioni di un giocatore ragionevole (costruisce, recluta, ricerca,
# cura i piloti, difende le città, sceglie nella trama) e raccoglie le statistiche.
# Lo usa tools/balance_sim.gd; non fa parte dei test.
extends RefCounted

const BaseViewScene := preload("res://scenes/base_view.tscn")
const MAX_CYCLES := 4000        # oltre 5 ore e mezza la partita si considera bloccata
const METAL_RESERVE := 40       # Leghe da tenere da parte per le emergenze
const FUNDS_RESERVE := 30
const SELL_ENERGY_ABOVE := 1500
const RESEARCH_ORDER := [
	"corazza", "generatori_ottimizzati", "neurostimolanti", "terapia_avanzata",
	"cavi_schermati", "lanciarazzi", "sincronia", "ascensori", "arma_chiamata",
	"automazione", "rigenerazione", "telaio"]

## Opzioni della politica di gioco
var tactics := "smart"          # smart: alterna le tattiche; naive: sempre la stessa
var rival := "auto"             # auto: gareggia se vince spesso; race; let
var recruit_rival := false      # dopo il duello: reclutare il Rivale invece di arrestarlo
var trace := 0                  # se > 0, stampa lo stato ogni trace cicli
var lacking := {}               # atto → quante volte una spesa voluta è stata fermata da ogni risorsa
var trace_fights := false       # stampa turno per turno gli scontri dell'Atto III
# ordini: il bot ordina ogni mossa; pilota: le sceglie il Pilota (danni medi, ×1).
# attento | casuale: gli scontri che contano si giocano col vero duello a decisioni
# (BossDuel), con la difesa giusta o a caso; quelli rapidi col Pilota automatico
var boss_moves := "ordini"
var sala_giochi := false        # usa la Sala Giochi per l'Armonia
var launches := { "partenze": 0, "avanguardia": 0, "in ritardo": 0, "a terra": 0,
	"con supporto": 0, "supporto abbattuto": 0, "carichi usati": 0 }      # come sono andati i pozzi di lancio
var wires_laid := 0              # quante volte ha premuto «Collega»
var network := false            # la base si apre su una scala centrale invece che tutta a stanze attaccate

var view: Control
var tree: SceneTree
var cycle := 0
var fights: Array = []          # { act, victory, level, cycle, final, duel }
var log_lines: Array[String] = []
var _hangar := -1
var _fight_kind := {}
var _hp_before := 1.0
## Ultimo ciclo in cui ogni persona ha cambiato stanza: niente spostamenti a raffica
var _last_move := {}
const MOVE_COOLDOWN := 24
## Diverbi per causa (confrontando la lista prima e dopo ogni ciclo)
var quarrels := {}
## Finestre evento del personale (Rissa, Aumento, Panico) per titolo
var staff_events := {}
## Flussi di risorse per atto: { atto: { "ciclo"|"scontri"|"spese": { risorsa: totale } } }.
## "ciclo" è il saldo del ciclo di produzione (produzione − stipendi e consumi),
## "scontri" quello di combattimenti e trama, "spese" quello delle azioni del giocatore.
var flows := {}
var minutes_by_act := {}
## Saldo di Energia degli ultimi cicli di produzione, per capire se cala davvero
var _energy_trend: Array[float] = []
## Panico totale aggiunto o tolto, per fonte: "ciclo" (calma, missioni ONU, città non
## difese), "scontri" (vittorie, sconfitte, assalti); più le missioni fallite contate
var panic_flow := { "ciclo": 0.0, "scontri": 0.0, "missioni_fallite": 0, "missioni": 0 }
## Cicli con l'Armonia sotto le soglie della Sanità e coppie incompatibili nella stessa stanza
## Lanci rifiutati durante un allarme, per motivo (un conteggio per ciclo)
var launch_refusals := {}
## Come sta la gente e quanto lavorano le stanze, sommati a ogni ciclo (atto → voce → somma)
var life := {}
var harmony_cycles := { "sotto_25": 0, "sotto_40": 0, "coppie_incompatibili": 0 }
## Flusso di Sanità dall'ultima volta che era al massimo (il crollo finale) e quando è iniziato
var _flow_at_full := {}
var _full_cycle := 0


func play(scene_tree: SceneTree, energy: int, base: int, archetype: int, pilots: int = 0) -> Dictionary:
	tree = scene_tree
	if start_from == "":
		GameState.start_new_game("Sim", energy, base, archetype, false, pilots)
	else:
		var saved := SaveManager.new()
		assert(saved.load_game(start_from) == OK, "Partita non caricata")
		saved.free()
		if recruit_rival:                # nelle partite di prova è agli arresti
			StoryManager.resolve_duel(true)
	view = BaseViewScene.instantiate()
	# Il tempo lo scandisce il bot: niente _process automatico
	view.process_mode = Node.PROCESS_MODE_DISABLED
	tree.root.add_child(view)
	view.combat_manager.combat_ended.connect(_on_combat_ended)
	# Il tipo di scontro va letto alla partenza: a fine scontro l'attacco è già chiuso
	view.combat_manager.phase_changed.connect(func(phase):
		if phase == CombatManager.CombatPhase.SHOOTER:
			_hp_before = 1.0
			var cm: CombatManager = view.combat_manager
			_fight_kind = { "final": GameState.attack.get("final", false), "duel": GameState.attack.get("duel", false),
				"nemesis": cm.encounter.get("nemesis", false), "ability": cm.encounter.get("ability", ""),
				"adaptations": GameState.adaptations.duplicate(), "stage": FinalProject.phases_done(), "general": GameState.attack.get("general", false),
				"cold": cm._cold_turns > 0, "green": cm._initiative_turns > 0, "level": cm.encounter.get("level", 0),
				"betrayed": GameState.story.get("rival", "") == "betrayed",
				"enemies": cm.enemies.size(), "enemy_hp": cm.enemies.reduce(func(a, e): return a + e["hp"], 0),
				"enemy_atk": cm.enemies[0]["attack"] if not cm.enemies.is_empty() else 0,
				"ships": cm.navicelle.map(func(n): return "%s atk%d tec%d hp%d eff%.2f leal%d str%d tr%d sal%d" % [
					StaffData.Role.keys()[n["pilot"].role].substr(0, 4), n["pilot"].stats.get("attacco", 0), n["pilot"].stats.get("tecnica", 0), n["hp"], n["pilot"].get_efficiency(), n["pilot"].lealta,
					n["pilot"].stress, n["pilot"].trauma, n["pilot"].salute]) })
	view.damage_manager.wire_burned.connect(func(_w): plant["bruciate"] += 1)
	view.raid_manager.finished.connect(func(report):
		raids.append(report.merged({ "act": StoryManager.act(), "guards": RaidManager.ready_guards().size(), "seconds": _raid_time }))
		if trace > 0:
			print("  [%4d] incursione %s: %s" % [cycle, report["goal"], raids[-1]]))
	view.raid_manager.guard_down.connect(func(_s): guards_down += 1)
	view.raid_manager.jailed.connect(func(_u): prisoners["presi"] += 1)
	view.raid_manager.broke_out.connect(func(_gone): prisoners["al buio"] += 1)
	view.raid_manager.finished.connect(func(report): prisoners["liberati"] += report["freed"])
	view.raid_manager.finished.connect(func(report): spares["rubati"] += report["stolen"] if report["res"] == RaidManager.PARTS else 0)
	view.resource_manager.part_ready.connect(func(): spares["fatti"] += 1)
	if start_from == "":
		_build_starting_base()
	else:
		var hangars := _rooms(RoomData.RoomType.HANGAR) + _rooms(RoomData.RoomType.HANGAR_NAVICELLA)
		_hangar = hangars[0].id if not hangars.is_empty() else -1

	var outcome := "timeout"
	while cycle < MAX_CYCLES:
		cycle += 1
		if canteen_at < 0 and not Canteen.rooms().is_empty():
			canteen_at = cycle
		left_out += GameState.staff.filter(func(s): return s.on_break == ShiftManager.Break.PASTO and Canteen.is_needed() and not Canteen.serves(GameState.base_graph.nodes.get(s.assigned_room_id))).size()
		var before := GameState.diverbi.duplicate()
		var act := StoryManager.act()
		minutes_by_act[act] = minutes_by_act.get(act, 0.0) + ResourceManager.BASE_PRODUCTION_INTERVAL / 60.0
		var snap := GameState.resources.duplicate()
		var panic_before := _total_panic()
		var mission_before: Dictionary = GameState.mission.duplicate()
		view.resource_manager._process(ResourceManager.BASE_PRODUCTION_INTERVAL)
		panic_flow["ciclo"] += _total_panic() - panic_before
		if not mission_before.is_empty() and GameState.mission.is_empty():
			panic_flow["missioni"] += 1
			if _total_panic() - panic_before >= WorldManager.MISSION_PENALTY * GameState.regions.size() / 2:
				panic_flow["missioni_fallite"] += 1
		view.damage_manager._process(DamageManager.REPAIR_INTERVAL)
		if with_raids:
			_play_raid()
		else:
			GameState.raid_in = 99
		_flow(act, "ciclo", snap)
		_watch_life(act)
		_energy_trend.append(GameState.resources["energia"] - snap["energia"])
		if _energy_trend.size() > 24:
			_energy_trend.pop_front()
		snap = GameState.resources.duplicate()
		_handle_overlays()
		if view.game_over_dialog.visible:
			outcome = view.game_over_dialog.title
			break
		if stop_when_armed != "" and StoryManager.act() == 2 and _all_armed() and not WorldManager.is_alarm() and GameState.attack_timer > 12 \
				and view._combat_view == null and not RaidManager.is_active():
			GameState.professor_name = "Prova Atto II"
			outcome = "salvata" if view.save_manager.save_game(stop_when_armed) == OK else "non salvata"
			break
		if stop_when_ready != "" and StoryManager.can_launch_final() and _ready_for_final() and not WorldManager.is_alarm() \
				and view._combat_view == null and not RaidManager.is_active():
			GameState.professor_name = "Prova assalto finale"
			outcome = "salvata" if view.save_manager.save_game(stop_when_ready) == OK else "non salvata"
			break
		var panic_combat := _total_panic()
		_defend()
		_handle_overlays()
		panic_flow["scontri"] += _total_panic() - panic_combat
		_flow(act, "scontri", snap)
		if view.game_over_dialog.visible:
			outcome = view.game_over_dialog.title
			break
		if stop_at_act3 != "" and StoryManager.act() == 3 and view._combat_view == null and not RaidManager.is_active():
			GameState.professor_name = "Prova Atto III"
			outcome = "salvata" if view.save_manager.save_game(stop_at_act3) == OK else "non salvata"
			break
		snap = GameState.resources.duplicate()
		_manage_base()
		_flow(act, "spese", snap)
		_count_new_quarrels(before)
		_track_harmony()
		_track_plant()
		# Lascia passare un frame: liberazioni e chiamate differite della scena
		await tree.process_frame
		if trace > 0 and cycle % trace == 0:
			print("  [%4d] atto %d liv %d  ⚡%d ⚙%d 💰%d 💾%d  🧠%d  staff %d  stanze %d  robot %d/%d/%d  stress %.0f  armonia %d  scorie %d  buio %d  kW %.0f/%.0f" % [
				cycle, StoryManager.act(), EnemyManager.current_level(), GameState.resources["energia"],
				GameState.resources["leghe"], GameState.resources["fondi"], GameState.resources["dati"],
				GameState.sanita, GameState.staff.size(), GameState.base_graph.nodes.size(),
				GameState.robot.attacco, GameState.robot.difesa, GameState.robot.velocita,
				view.wellbeing_manager.average_stress(), GameState.armonia, GameState.scorie,
				view._last_grid_report.get("dark_quarters", 0), view._last_grid_report.get("load", 0.0),
				view._last_grid_report.get("capacity", 0.0)])
	var result := _report(outcome)
	view.queue_free()
	await tree.process_frame
	tree.paused = false
	return result


## Incursioni: com'è andata ognuna, guardie ritirate, secondi di quella in corso
var raids: Array = []
var guards_down := 0
var _raid_time := 0.0
var with_raids := true           # raids=no: si gioca senza, per confronto
var with_support := true         # supporto=no: senza la navicella di supporto
var with_armory := true          # armeria=no: senza Armeria, e senza il Radar che serve a scegliere le armi
var forged: Array = []           # quando è finita ogni arma: ["arpione al 412", …]
var with_canteen := true         # mensa=no: tutti mangiano in camera
var with_store := true           # magazzino=no: niente ricambi
var with_cell := true            # cella=no: niente prigionieri
var keep_prisoner := true        # cella=prudente: dopo il primo studio lo consegna subito
var with_studio := true          # diretta=no: niente Sala trasmissioni
## Le dirette: { ascolti, fondi, vinta, saltata }; i prigionieri: presi, consegnati, studiati, liberati, scappati al buio
var shows: Array = []
var prisoners := { "presi": 0, "consegnati": 0, "fondi": 0, "studiati": 0, "liberati": 0, "al buio": 0 }
var launch_hp: Array = []        # com'è messo il Robot a ogni partenza, da 0 a 1
## Ricambi fatti, montati sul Robot, spesi per la base e rubati; quando è nata la Mensa e quanti ci sono rimasti fuori
var spares := { "fatti": 0, "robot": 0, "base": 0, "rubati": 0 }
var canteen_at := -1
var left_out := 0
var stop_at_act3 := ""           # file in cui salvare la partita appena comincia l'Atto III, e poi si smette
var stop_when_ready := ""        # lo stesso, quando tutto è pronto per l'assalto finale
var stop_when_armed := ""        # lo stesso, nell'Atto II con l'Armeria, le sue armi, il Radar, la Cella e la Sala
var start_from := ""             # partita salvata da cui partire, invece che da una base vuota


## I cinque secondi di un ciclo, a passi della simulazione.
func _play_raid() -> void:
	for i in 10:
		view.patrol_manager.step(ResourceManager.BASE_PRODUCTION_INTERVAL / 10.0)
	if not RaidManager.is_active() or view._combat_view != null:
		_raid_time = 0.0
		return
	for i in int(ResourceManager.BASE_PRODUCTION_INTERVAL / RaidManager.STEP):
		if RaidManager.is_active():
			_raid_time += RaidManager.STEP if RaidManager.inside() else 0.0
			view.raid_manager.step(RaidManager.STEP)


## Impianto elettrico: cicli-stanza al buio per motivo, canaline bruciate, tratti e scatole a fine partita
var plant := { "stanze": 0, "staccata": 0, "linea": 0, "kw": 0, "bruciate": 0 }


func _track_plant() -> void:
	plant["stanze"] += GameState.base_graph.nodes.size()
	for why: String in view._last_grid_report.get("why", {}).values():
		plant[why] += 1


func _track_harmony() -> void:
	if GameState.sanita >= 100:
		_flow_at_full = view.sanity_manager.flow.duplicate()
		_full_cycle = cycle
	if GameState.armonia < SanityManager.LOW_HARMONY:
		harmony_cycles["sotto_25"] += 1
	if GameState.armonia < SanityManager.CALM_HARMONY:
		harmony_cycles["sotto_40"] += 1
	for i in range(GameState.staff.size()):
		for j in range(i + 1, GameState.staff.size()):
			var a: StaffData = GameState.staff[i]
			var b: StaffData = GameState.staff[j]
			if a.assigned_room_id != -1 and a.assigned_room_id == b.assigned_room_id and not a.is_compatible_with(b):
				harmony_cycles["coppie_incompatibili"] += 1


func _mission_stats() -> Dictionary:
	var result := {}
	for k in GameState.stats:
		if str(k).begins_with("mission_"):
			result[k] = GameState.stats[k]
	return result


func _crash_flow() -> Dictionary:
	var result := {}
	for k in view.sanity_manager.flow:
		var d: int = view.sanity_manager.flow[k] - _flow_at_full.get(k, 0)
		if d != 0:
			result[k] = d
	return result


func _count_new_quarrels(before: Array) -> void:
	for d in GameState.diverbi:
		if d not in before:
			quarrels[d["cause"]] = quarrels.get(d["cause"], 0) + 1


# --- Base iniziale ---

## La base minima nella caverna già scavata. Nella prima riga, in superficie, gli hangar: quello del
## Titano (o la prima navicella) a sinistra della scala, le altre navicelle a destra; poi il
## Generatore e il Laboratorio, se ci stanno. Sotto gli Alloggi, la stanza della Tesi e la Fonderia.
func _build_starting_base() -> void:
	# Con la rete la colonna 2 è della scala, e tutto il resto si sposta di una casella
	var side := 1 if network else 0
	var titan := LaunchBays.needs_robot_hangar()
	var ships := GameState.robot.get_required_pilots() if LaunchBays.required else 0
	if titan:
		_hangar = _place(RoomData.RoomType.HANGAR, Vector2i(0, 0))
	else:
		_hangar = _place(RoomData.RoomType.HANGAR_NAVICELLA, Vector2i(0, 0))
		ships -= 1
	if network:
		view.base_manager.build_line(BaseGraph.SCALA, Vector2i(2, 0), Vector2i(2, 2))
	var x := 2 + side
	for i in ships:
		_place(RoomData.RoomType.HANGAR_NAVICELLA, Vector2i(x, 0))
		x += 2
	# Una colonna libera in superficie, per l'hangar della navicella di supporto
	var crowded := x > 5 + side or (with_support and LaunchBays.required)
	_place(RoomData.RoomType.GENERATORE, Vector2i(0, 1) if x > 5 + side else Vector2i(x, 0))
	if not crowded:
		_place(RoomData.RoomType.LABORATORIO, Vector2i(x + 2, 0))
	_place(RoomData.RoomType.GENERATORE, Vector2i(8 + side, 1))
	for i in ceili(float(GameState.starting_staff(GameState.robot, GameState.energy_type)) / StaffManager.BEDS_PER_LEVEL):
		_place(RoomData.RoomType.ALLOGGI, Vector2i(2 + side + 2 * i, 1) if i < 3 else BaseLayout.NO_CELL)
	# Al terzo piano, attaccate alla scala: la stanza della Tesi e subito dopo la Fonderia
	# (fino al 2026-12-27 con alcune Tesi la Fonderia restava isolata, al buio per sempre)
	var next := Vector2i(2 + side, 2)
	if GameData.THESIS_ROOMS.has(GameState.energy_type):
		_place(GameData.THESIS_ROOMS[GameState.energy_type], next)
		next.x += RoomData.WIDTH[GameData.THESIS_ROOMS[GameState.energy_type]]
	_place(RoomData.RoomType.FONDERIA, next)
	if crowded:
		_place(RoomData.RoomType.LABORATORIO, next + Vector2i(3, 0))
	for i in GameState.robot.get_required_pilots():
		_recruit_pilot()
	for i in GameState.robot.get_required_support():
		var tech: StaffData = view.staff_manager.recruit("TECNICO_HANGAR")
		if tech != null:
			view.staff_manager.assign_to_room(tech, _hangar)
	# Personale minimo: senza addetti le stanze di lavoro restano ferme
	_staff_rooms()


## Un addetto del ruolo giusto in ogni stanza di lavoro che ne è priva: prima chi è
## libero, poi un'assunzione; se mancano i posti letto, altri Alloggi.
## Ritorna true se ha speso l'azione del ciclo per costruire Alloggi.
func _staff_rooms() -> bool:
	# Conta chi ha il posto nella stanza: un addetto in pausa tornerà, non va rimpiazzato
	var rooms: Array = GameState.base_graph.nodes.values().filter(
		func(r): return StaffRules.needs_staff(r.type) and StaffRules.posted_count(r) < StaffRules.MIN_WORKERS)
	# Prima l'energia e il lancio, poi il resto
	var priority := [RoomData.RoomType.GENERATORE, RoomData.RoomType.HANGAR, RoomData.RoomType.LABORATORIO,
		RoomData.RoomType.FONDERIA, RoomData.RoomType.OFFICINA]
	rooms.sort_custom(func(a, b):
		var pa := priority.find(a.type) if a.type in priority else 99
		var pb := priority.find(b.type) if b.type in priority else 99
		return pa < pb)
	for room in rooms:
		var role: int = StaffRules.worker_role(room.type)
		var free: Array = GameState.staff.filter(func(st): return st.role == role and st.assigned_room_id == -1 \
			and st.post_room_id == -1)
		if not free.is_empty():
			view.staff_manager.assign_to_room(free[0], room.id)
			continue
		if view.staff_manager.get_current_count() >= view.staff_manager.get_max_capacity():
			# un Generatore senza addetto non rende: il letto per lui è un'urgenza
			_urgent = room.type == RoomData.RoomType.GENERATORE
			var built := _build_or_upgrade(RoomData.RoomType.ALLOGGI)
			_urgent = false
			return built
		if GameState.resources["fondi"] < StaffData.RECRUIT_COSTS[role]:
			return false
		var hired: StaffData = view.staff_manager.recruit(StaffData.Role.keys()[role])
		if hired != null:
			view.staff_manager.assign_to_room(hired, room.id)
	return false


## Il posto suggerito dal gioco; ma le due caselle in superficie più a destra restano libere per
## l'hangar della navicella di supporto, e dall'Atto II ne resta libero uno per il Cantiere (nella Fortezza, che
## è piccola, da subito).
func _free_cell(type: int) -> Vector2i:
	var kept: Array = []
	var limit := GameData.max_rooms(GameState.base_type)
	if type != FinalProject.SITE_TYPE and (StoryManager.act() >= 2 or limit != -1) and FinalProject.site() == null and _site_cell() != BaseLayout.NO_CELL:
		kept = RoomData.footprint(FinalProject.SITE_TYPE, _site_cell()).filter(func(c): return not GameState.base_graph.rubble.has(c))
	if network:        # sotto la scala non si costruisce: più avanti deve poter scendere ancora
		kept += _stairs_below().filter(func(c): return c not in kept and not GameState.base_graph.rubble.has(c))
	if with_support and LaunchBays.required and SupportShip.hangar() == null and type != RoomData.RoomType.HANGAR_SUPPORTO:
		var last := BaseLayout.grid_size().x - 1
		kept += [Vector2i(last, 0), Vector2i(last - 1, 0)].filter(func(c): return c not in kept and not GameState.base_graph.rubble.has(c))
	# Una colonna anche per l'antenna: la Sala trasmissioni andrà al piano di sotto
	if with_studio and LaunchBays.required and LiveShow.room() == null and type != RoomData.RoomType.SALA_TRASMISSIONI and limit == -1:
		var side := BaseLayout.grid_size().x - 3
		kept += [Vector2i(side, 0), Vector2i(side, 1), Vector2i(side + 1, 1), Vector2i(side + 2, 1)].filter(func(c): return c not in kept and not GameState.base_graph.rubble.has(c))
	for c in kept:
		GameState.base_graph.rubble[c] = 1
	if _keeps_generator(type):
		var spot := BaseLayout.suggest_cell(RoomData.RoomType.GENERATORE, -1)
		if spot != BaseLayout.NO_CELL:
			for c in RoomData.footprint(RoomData.RoomType.GENERATORE, spot):
				kept.append(c)
				GameState.base_graph.rubble[c] = 1
	var cell := BaseLayout.suggest_cell(type, -1)
	for c in kept:
		GameState.base_graph.rubble.erase(c)
	return cell


## Nella Fortezza un posto resta sempre per un altro Generatore, finché non ce ne sono tre.
func _keeps_generator(type: int) -> bool:
	return GameData.max_rooms(GameState.base_type) != -1 and type not in [RoomData.RoomType.GENERATORE, FinalProject.SITE_TYPE] \
		and _rooms(RoomData.RoomType.GENERATORE).size() < 3


func _place(type: int, cell: Vector2i = BaseLayout.NO_CELL) -> int:
	if cell == BaseLayout.NO_CELL:
		cell = _free_cell(type)
	if cell == BaseLayout.NO_CELL:
		return -1
	if type not in LaunchBays.UNCOUNTED and GameData.max_rooms(GameState.base_type) != -1 \
			and LaunchBays.counted_rooms() >= GameData.max_rooms(GameState.base_type) - (1 if _keeps_generator(type) else 0):
		return -1
	var id: int = view.base_manager.place_room(type, cell)
	if id != -1:
		if network and GameState.base_graph.get_neighbors(id, "corridoio").is_empty():
			_link(id)
		view._refresh_ui()
		_wire(id)
	return id


## Il pulsante «Collega» del riquadro della stanza. Ritorna true se ha posato una linea.
func _wire(id: int) -> bool:
	if not Wiring.required or not GameState.base_graph.nodes.has(id):
		return false
	var room: RoomData = GameState.base_graph.nodes[id]
	var why: String = view._last_grid_report.get("why", {}).get(id, "")
	if why not in ["staccata", "linea"] and not (Wiring.is_source(room.type) and view._is_alone(id)):
		return false
	var plan: Dictionary = view.power_manager.plan_connection(id)
	if plan["error"] != "" or plan["cost"] > _metal() or view.base_manager.build_wire(plan["kind"], plan["path"]) != "":
		return false
	wires_laid += 1
	if trace > 0:
		print("  [%4d] collega %s (%d) %s: %s ×%d, %d⚙️ %s" % [cycle, StaffRules.room_name(room.type), id, why, plan["kind"], plan["path"].size() - 1, plan["cost"], "debole" if plan["weak"] else ""])
	view._refresh_ui()
	return true


const STAIRS_X := 2              # la colonna della scala centrale


## Le caselle ancora libere sotto la scala centrale, e quelle per arrivare da lì al Cantiere.
func _stairs_below() -> Array:
	var rooms := BaseLayout.room_cells()
	var result := []
	for y in BaseLayout.grid_size().y:
		if not rooms.has(Vector2i(STAIRS_X, y)) and not GameState.base_graph.passages.has(Vector2i(STAIRS_X, y)):
			result.append(Vector2i(STAIRS_X, y))
	if _site_spot != BaseLayout.NO_CELL and _site_spot.x == STAIRS_X + 3 and FinalProject.site() == null:
		result += [Vector2i(STAIRS_X + 1, _site_spot.y + 1), Vector2i(STAIRS_X + 2, _site_spot.y + 1)]
	return result


## Le stanze a cui non si arriva a piedi dagli hangar: si apre la strada che manca.
func _join_islands() -> bool:
	if not network or not GameState.base_graph.nodes.has(_hangar) or _metal() < METAL_RESERVE:
		return false
	var reached := RaidMap.new(GameState.base_graph).field(RaidMap.floor_cells(_hangar))
	for id: int in GameState.base_graph.nodes:
		if not reached.has(RaidMap.floor_cells(id)[0]) and _link(id, reached):
			return true
	return false


## Collega una stanza rimasta isolata alla rete o alla stanza più vicina: cerca la strada più
## corta tra le caselle libere e la costruisce, corridoi in orizzontale e scale in verticale.
## reached: se c'è, bisogna arrivare a una di queste caselle.
func _link(id: int, reached := {}) -> bool:
	var graph: BaseGraph = GameState.base_graph
	var rooms := BaseLayout.room_cells()
	var shafts := BaseLayout.old_shafts()
	var wells := LaunchBays.shaft_cells()
	# Dove andrà il Cantiere niente scale: bisognerebbe toglierle
	var site: Array = RoomData.footprint(FinalProject.SITE_TYPE, _site_spot) if _site_spot != BaseLayout.NO_CELL and FinalProject.site() == null else []
	var from := {}
	var queue: Array[Vector2i] = []
	for c: Vector2i in rooms:
		if rooms[c] == id:
			for side in [Vector2i.LEFT, Vector2i.RIGHT]:
				if not rooms.has(c + side) and not from.has(c + side):
					from[c + side] = c + side
					queue.append(c + side)
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if not BaseLayout.in_grid(c) or rooms.has(c) or shafts.has(c):
			continue
		if (graph.is_open(c) and (reached.is_empty() or reached.has(c))) \
				or [Vector2i.LEFT, Vector2i.RIGHT].any(func(d): return rooms.get(c + d, id) != id and (reached.is_empty() or reached.has(c + d))):
			var way: Array[Vector2i] = [c]
			while from[way.back()] != way.back():
				way.append(from[way.back()])
			for i in range(1, way.size()):
				if way[i].x == way[i - 1].x:
					view.base_manager.build_line(BaseGraph.SCALA, way[i - 1], way[i])
			for cell in way:
				view.base_manager.build_line(BaseGraph.CORRIDOIO, cell, cell)
			return true
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var kind := BaseGraph.CORRIDOIO if d.y == 0 else BaseGraph.SCALA
			if not from.has(c + d) and [c, c + d].all(func(p): return LaunchBays.passage_error(p, kind, wells) == "" and not (d.x == 0 and p in site)):
				from[c + d] = c
				queue.append(c + d)
	return false


## Fortezza Itinerante: se l'Hangar distrutto non ci sta più, demolisce le stanze che
## valgono meno tra quelle che occupano due colonne affiancate (mai i Generatori).
func _make_room_for_hangar() -> void:
	if _make_room(RoomData.RoomType.HANGAR, 1):
		_hangar = _place(RoomData.RoomType.HANGAR)


## Demolisce le stanze meno care, e le scale, che stanno dove andrebbe questa, nelle prime righe della sezione.
## Mai gli hangar, gli ultimi due Generatori e l'ultima di quelle che servono. Ritorna se ha demolito qualcosa.
func _make_room(type: int, rows: int) -> bool:
	var cells := BaseLayout.room_cells()
	var passages := GameState.base_graph.passages
	var best: Array = []
	var best_steps: Array = []
	var best_value := INF
	for y in rows:
		for x in BaseLayout.grid_size().x - RoomData.width_of(type) + 1:
			var ids := {}
			var steps := []
			var value := 0.0
			for cell in RoomData.footprint(type, Vector2i(x, y)):
				if cells.has(cell):
					ids[cells[cell]] = true
				elif LaunchBays.shaft_cells().has(cell) or (network and cell.x == STAIRS_X):      # la scala centrale serve a tutti
					value = INF
				elif passages.has(cell) and passages[cell]["kind"] != BaseGraph.CORRIDOIO:
					steps.append(cell)
					value += 15.0
			for id in ids:
				var room: RoomData = GameState.base_graph.nodes[id]
				var needed: bool = room.type == FinalProject.SITE_TYPE or LaunchBays.is_hangar(room) \
					or (room.type == RoomData.RoomType.GENERATORE and _rooms(room.type).size() <= 2) \
					or (room.type in [RoomData.RoomType.OFFICINA, RoomData.RoomType.LABORATORIO, RoomData.RoomType.ALLOGGI, GameData.THESIS_ROOMS.get(GameState.energy_type, -1)] and _rooms(room.type).size() == 1)
				value += INF if needed else float(room.invested_metal())
			if value < best_value and not (ids.is_empty() and steps.is_empty()):
				best_value = value
				best = ids.keys()
				best_steps = steps
				if type == FinalProject.SITE_TYPE:
					_site_spot = Vector2i(x, y)
	for id in best:
		view.base_manager.demolish_room(id)
	for cell in best_steps:
		view.base_manager.remove_line(cell, cell)
	return not (best.is_empty() and best_steps.is_empty())


func _recruit_pilot() -> bool:
	var p: StaffData = view.staff_manager.recruit("PILOTA")
	if p == null:
		return false
	view.staff_manager.assign_to_robot(p)
	return true


# --- Dialoghi e scelte ---

func _handle_overlays() -> void:
	for i in 10:
		if view.story_overlay.visible:
			_press(view.story_choices, _story_choice())
		elif view.assault_panel.is_open():
			view.assault_panel.launch.pressed.emit()
		elif view.event_panel.visible:
			_choose_event()
		elif view.city_choice.is_open():
			view.city_choice.choose(_least_panicked(GameState.attack["targets"]))
		elif view.trauma_confirm.visible:
			view.trauma_confirm.hide()
			view._on_trauma_launch_confirmed()
		else:
			return
		_play_combat()


func _press(container: Node, label_part: String) -> void:
	var buttons: Array = container.get_children().filter(func(b): return b is Button and not b.is_queued_for_deletion())
	if buttons.is_empty():
		return
	var chosen: Button = buttons[0]
	for b in buttons:
		if label_part != "" and label_part in b.text and not b.disabled:
			chosen = b
	chosen.pressed.emit()


## Testo del pulsante da scegliere nella scena di trama mostrata.
func _story_choice() -> String:
	var title: String = view.story_title.text
	if "già sul posto" in title:
		var recent := fights.slice(-6)
		var wins := recent.filter(func(f): return f["victory"]).size()
		var race := rival == "race" or (rival == "auto" and recent.size() >= 4 and wins >= recent.size() - 1)
		return "Gareggia" if race else "Lascia fare"
	if title == StoryManager.scene("duel_won")["title"]:
		return "Recluta" if recruit_rival else "Arresta"
	return ""


func _choose_event() -> void:
	var title: String = view.event_title.text
	staff_events[title] = staff_events.get(title, 0) + 1
	var buttons: Array = view.event_choices.get_children().filter(func(b): return b is Button and not b.disabled)
	if buttons.is_empty():
		view.event_panel.visible = false
		tree.paused = false
		return
	# Approccio empatico se possibile (secondo pulsante), altrimenti il primo disponibile
	var chosen: Button = buttons[0]
	for b in buttons:
		if b.get_index() == StaffEventsManager.Choice.EMPATICO:
			chosen = b
	chosen.pressed.emit()


func _least_panicked(targets: Array) -> String:
	var best: String = targets[0]
	for t in targets:
		if GameState.regions[t]["panic"] > GameState.regions[best]["panic"]:
			best = t
	return best


# --- Combattimento ---

func _defend() -> void:
	if view._combat_view != null:
		_play_combat()
		return
	# Un pozzo crollato: finché c'è tempo si aspettano i Manutentori, come farebbe un giocatore
	if WorldManager.is_alarm() and GameState.attack["countdown"] > 6 \
			and ScrambleTime.compute()["pilots"].any(func(p): return "crollato" in p["grounded"]):
		return
	if WorldManager.is_alarm() or (StoryManager.can_launch_final() and _ready_for_final()):
		launch_hp.append(GameState.robot.integrity())
		LiveShow.choose(with_studio and _worth_showing())
		view._on_launch()
		_handle_overlays()
		if view._combat_view == null and WorldManager.is_alarm():
			# Lancio rifiutato: il motivo è il messaggio mostrato al giocatore, senza i numeri
			var reason: String = view.error_label.text.split(":")[0].substr(0, 60)
			launch_refusals[reason] = launch_refusals.get(reason, 0) + 1
		_play_combat()


## Si va in onda col Robot in forma e all'altezza del mostro.
func _worth_showing() -> bool:
	var robot: RobotData = GameState.robot
	return LiveShow.error() == "" and robot.integrity() >= 0.75 and mini(robot.attacco, robot.difesa) >= EnemyManager.current_level() - 1


func _play_combat() -> void:
	var cm: CombatManager = view.combat_manager
	var guard := 0
	var turn := 0
	# Sortita in tempo reale col Pilota automatico (sbarramento e scudi), a passi di 0,1 s;
	# l'assetto alterna Attacca e Concentra fuoco a ogni raffica
	cm.sortie_auto = true
	if cm.current_phase == CombatManager.CombatPhase.SHOOTER:
		launches["partenze"] += 1
		launches["in ritardo"] += int(cm._departures.values().any(func(t): return t > 0.0))
		launches["a terra"] += int(cm._departures.values().any(func(t): return t < 0.0))
		launches["con supporto"] += int(not cm.support.is_empty())
	var just_left := cm.current_phase == CombatManager.CombatPhase.SHOOTER
	var cargo: int = cm.support.get("loads", []).size()
	if boss_moves in ["attento", "casuale"] and not (cm.plan != null and cm.plan.quick):
		_play_sortie(cm)
	var steps := 0
	while cm.current_phase == CombatManager.CombatPhase.SHOOTER and steps < 20000:
		var res := cm.sortie_step(0.1)
		steps += 1
		if not res.has("dealt"):
			continue
		if trace_fights and StoryManager.act() == 3:
			print("    sortita %2d %-15s %s  nemici vivi %d  navicelle %s" % [turn, cm.stance, res,
				cm.enemies.filter(func(e): return e["hp"] > 0).size(), cm.navicelle.map(func(n): return n["hp"])])
		turn += 1
		cm.set_stance("concentra_fuoco" if tactics == "smart" and turn % 2 == 1 else "attacca")
	launches["supporto abbattuto"] += int(just_left and not cm.support.is_empty() and cm.support["hp"] <= 0)
	# Aggancio: risoluzione automatica col risultato medio
	if cm.current_phase == CombatManager.CombatPhase.DOCKING:
		if SupportShip.is_modular():
			launches["da " + (cm.launcher if cm.launcher != "" else "nessuno")] = launches.get("da " + cm.launcher, 0) + 1
			launches["lontano"] = launches.get("lontano", 0) + int(SupportShip.is_far())
		cm.finish_docking(CombatManager.auto_docking_result(cm.launcher, SupportShip.is_far()))
	if boss_moves in ["attento", "casuale"] and cm.current_phase == CombatManager.CombatPhase.ROBOT:
		_play_duel(cm)
		if cm.support.get("hp", 0) > 0:
			launches["carichi usati"] += cargo - cm.support["loads"].size()
		return
	turn = 0
	while cm.current_phase == CombatManager.CombatPhase.ROBOT and guard < 800:
		# HP prima del colpo: a fine scontro il Robot torna integro, quindi si misurano qui
		_hp_before = float(GameState.robot.hp) / GameState.robot.max_hp
		cm.resolve_robot_turn(cm.pilot_choice() if boss_moves == "pilota" else _robot_command(cm, turn))
		turn += 1
		guard += 1


## La Sortita pilotata, col Pilota automatico al posto del giocatore.
func _play_sortie(cm: CombatManager) -> void:
	if cm.navicelle.is_empty() or cm.enemies.is_empty():
		return
	var game := SortieGame.create(cm.sortie_forces(), Vector2(620, 250), randi())
	game.on_hit = cm.sortie_hit
	game.on_support = cm.hit_support
	game.play_auto()
	cm.finish_sortie(game)


## Il duello come lo giocherebbe una persona: «attento» è bravo nelle prove e nelle difese,
## «casuale» è alle prime armi (BossDuel.play_out).
func _play_duel(cm: CombatManager) -> void:
	var duel := BossDuel.new()
	duel.auto = cm.plan != null and cm.plan.quick
	duel.finisher_enabled = false
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	duel.setup(cm, rng)
	_hp_before = float(GameState.robot.hp) / GameState.robot.max_hp
	if not duel.auto:
		duel.play_out(0.7 if boss_moves == "attento" else 0.35)
	var guard := 0
	while duel.stage != BossDuel.Stage.OVER and guard < 20000:
		guard += 1
		_hp_before = float(GameState.robot.hp) / GameState.robot.max_hp
		duel.step(0.5)



func _robot_command(cm: CombatManager, turn: int) -> String:
	var boss_ratio: float = float(cm.boss["hp"]) / cm.boss["max_hp"]
	var afford := CombatManager.can_afford_command
	# Missione Cattura: il Boss va vinto senza Colpo Finale
	var capture: bool = GameState.mission.get("type", -1) == WorldManager.MissionType.CATTURA
	if boss_ratio <= CombatManager.FINISHER_THRESHOLD and afford.call("colpo_finale") and not capture:
		return "colpo_finale"
	if tactics == "naive":
		return "maglio_perforante"
	if afford.call("arma_a_chiamata") and (cm.weapon_ready or not cm.call_load("arma").is_empty()):
		return "arma_a_chiamata"
	if MagneticManager.is_active() and not cm.grapple_used and turn == 0 and afford.call("aggancio_magnetico"):
		return "aggancio_magnetico"
	var robot_ratio: float = float(GameState.robot.hp) / GameState.robot.max_hp
	if QuantumManager.is_active() and not cm.time_jump_used and robot_ratio < 0.5 and afford.call("salto_temporale"):
		return "salto_temporale"
	# Tiene l'Energia per il Colpo Finale: Attacco Combinato solo se avanza
	if turn % 2 == 1 and GameState.resources["energia"] >= CombatManager.COMMAND_ENERGY["colpo_finale"] \
			+ CombatManager.COMMAND_ENERGY["attacco_combinato"]:
		return "attacco_combinato"
	return "maglio_perforante"


func _on_combat_ended(victory: bool, rewards: Dictionary) -> void:
	var robot: RobotData = GameState.robot
	var on_air: Dictionary = view.combat_manager.live
	if not on_air.is_empty():
		shows.append({ "atto": StoryManager.act(), "ascolti": LiveShow.rating(on_air), "fondi": GameState.tv["last"].get("funds", 0) if LiveShow.is_on_air(on_air) else 0,
			"vinta": victory, "saltata": not LiveShow.is_on_air(on_air) })
	fights.append({ "act": StoryManager.act(), "victory": victory, "level": view.combat_manager.encounter.get("level", 0),
		"cycle": cycle, "sortie_s": view.combat_manager.sortie_time, "final": _fight_kind.get("final", false), "duel": _fight_kind.get("duel", false), "general": _fight_kind.get("general", false),
		"power": robot.attacco + robot.difesa + robot.velocita, "hp_left": _hp_before,
		"boss_left": float(view.combat_manager.boss.get("hp", 0)) / max(1, view.combat_manager.boss.get("max_hp", 1)),
		"info": _fight_kind.duplicate(), "beast": view.combat_manager.encounter.get("species", [""])[0],
		"family": view.combat_manager.encounter.get("family", ""), "right_arm": Armory.made_for(view.combat_manager.encounter.get("family", "")) in Armory.mounted(),
		"forged_for": Armory.made_for(view.combat_manager.encounter.get("family", "")) != "", "place": view.combat_manager.encounter.get("place", "") })
	if trace_fights:
		var cm: CombatManager = view.combat_manager
		print("    ciclo %d  %s %s liv %d  %s  sortita %.0f s navicelle %s  Boss %d%%  Robot %d%% (%d/%d/%d) partito al %d%%  mosse %s" % [
			cycle, "VINTO" if victory else "perso", "%s%s%s" % ["GENERALE " if _fight_kind.get("general", false) else "", cm.encounter.get("family", ""),
				" (con l'arma adatta)" if fights[-1]["right_arm"] else ""], cm.encounter.get("level", 0),
			"rapido" if cm.plan != null and cm.plan.quick else "per intero", cm.sortie_time, cm.navicelle.map(func(n): return n["hp"]),
			100 * cm.boss.get("hp", 0) / maxi(1, cm.boss.get("max_hp", 1)), 100 * rewards["robot_hp"] / robot.max_hp,
			robot.attacco, robot.difesa, robot.velocita, 100.0 * launch_hp.back() if not launch_hp.is_empty() else 100.0, cm.command_log])


# --- Gestione della base, un'azione per ciclo ---

var _urgent := false


func _manage_base() -> void:
	if view._combat_view != null or tree.paused:
		return
	_trade()
	# Sonno, svago e turni sono automatici (Schedule); con sala_giochi
	# il bot manda ancora in Sala Giochi chi non ha incarichi
	if sala_giochi:
		_care_for_pilots()
	_loadout()
	_use_parts()
	_ensure_launch_crew()
	_assign_maintainers()
	if _staff_rooms():
		return
	# Al buio o in emergenza si spende anche quello che si teneva per gli stipendi
	_urgent = true
	var busy := _emergencies() or _power()
	_urgent = false
	if busy:
		return
	# Robot indietro rispetto ai nemici: i potenziamenti vengono prima della ricerca e
	# della crescita della base, e se le risorse non bastano si mette da parte invece
	# di costruire (come farebbe un giocatore che perde metà degli scontri)
	if _project():
		return
	if _canteen() or _workshop():
		return
	var behind := _robot_behind()
	if behind and _upgrade_robot():
		return
	if _defences():
		return
	if _support_ship():
		return
	if _prisoners():
		return
	if _studio():
		return
	if _armory():
		return
	if _extra_workers():
		return
	# Provato il 2026-11-13: tenere i Dati per il Robot invece di avviare ricerche quando
	# è indietro fa perdere tecnologie decisive (Telaio, Neurostimolanti) e peggiora tutto
	# (5 vittorie su 39 partite invece di 39 su 54). La ricerca resta prioritaria.
	if _research():
		return
	if not behind and _grow():
		return
	if not behind:
		_upgrade_robot()


## Quanto serve per il prossimo potenziamento del Robot, con le scorte: la spesa più grossa.
func _goal() -> Dictionary:
	var robot: RobotData = GameState.robot
	var level := mini(robot.attacco, robot.difesa)
	return { "leghe": robot.get_upgrade_metal_cost(level) + METAL_RESERVE,
		"fondi": robot.get_upgrade_funds_cost(level) + _payroll_reserve() + FUNDS_RESERVE,
		"dati": robot.get_upgrade_research_cost(level) + 20 }


## Mercato: quello che avanza rispetto alla prossima grossa spesa diventa quello che manca.
func _trade() -> void:
	var goal := _goal()
	var res: Dictionary = GameState.resources
	# prima di tutto gli stipendi: senza Fondi si vende quello che c'è
	var salaries := 0
	for st in GameState.staff:
		salaries += st.get_salary()
	if res["fondi"] < salaries * 5:
		for offer in [["dati", 100], ["leghe", 50], ["energia", 250]]:
			if res[offer[0]] >= offer[1] * 1.3:
				view.base_manager.sell(offer[0], offer[1])
				return
	if _metal() < goal["leghe"] and res["fondi"] >= goal["fondi"] + 50 * BaseManager.MARKET_RATE:
		view.base_manager.buy_alloys(50)
	elif _metal() < METAL_RESERVE and res["fondi"] >= salaries * 6 + 40:
		view.base_manager.buy_alloys(10)
	if res["dati"] >= goal["dati"] * 1.5 + 100:
		view.base_manager.sell("dati", 100)
	if res["energia"] >= SELL_ENERGY_ABOVE + 250 and res["fondi"] < goal["fondi"]:
		view.base_manager.sell("energia", 250)
	if _metal() >= goal["leghe"] * 1.5 + 50 and res["fondi"] < goal["fondi"]:
		view.base_manager.sell("leghe", 50)


## Contro le incursioni: una Guardiola con gli Addetti Sicurezza (uno dopo i primi scontri, poi di più) e, nei corridoi
## illuminati, una torretta ogni quattro caselle con accanto una porta blindata.
func _defences() -> bool:
	var fought := FightPlan.fights_fought()
	if not with_raids or fought < 2:
		return false
	var graph: BaseGraph = GameState.base_graph
	var guards := GameState.staff.filter(func(s): return s.role == StaffData.Role.ADDETTO_SICUREZZA)
	var houses := _rooms(RoomData.RoomType.GUARDIOLA)
	var limit := GameData.max_rooms(GameState.base_type)
	if houses.is_empty() and (limit == -1 or LaunchBays.counted_rooms() < limit):
		return _build_or_upgrade(RoomData.RoomType.GUARDIOLA)
	# Senza posto per una Guardiola (Fortezza) stanno nella stanza con più uscite sui corridoi
	var posts: Array = houses if not houses.is_empty() else graph.nodes.values().filter(func(r): return r.type not in RoomData.CARE_ROOMS and not r.breached)
	posts.sort_custom(func(a, b): return graph.doors_of(a.id).size() > graph.doors_of(b.id).size())
	for s: StaffData in guards:
		if s.assigned_room_id == -1 and s.post_room_id == -1 and not posts.is_empty() and view.staff_manager.assign_to_room(s, posts[0].id):
			return true
	if not houses.is_empty() and guards.size() >= StaffRules.max_workers(houses[0]) and guards.size() < clampi(1 + fought / 6, 1, 4):
		return _upgrade(houses[0])
	if guards.size() < clampi(1 + fought / 6, 1, 4):
		if view.staff_manager.get_current_count() >= view.staff_manager.get_max_capacity():
			return _can_pay_one_more() and _build_or_upgrade(RoomData.RoomType.ALLOGGI)
		if _can_hire(StaffData.Role.ADDETTO_SICUREZZA):
			return view.staff_manager.recruit("ADDETTO_SICUREZZA") != null
	if _metal() < METAL_RESERVE + 60 or RaidManager.is_active():
		return false
	var halls: Array = graph.passages.keys().filter(func(c): return graph.is_open(c) and graph.passages[c]["kind"] == BaseGraph.CORRIDOIO)
	var lit := graph.lit_cells()
	var turrets: Array = graph.defenses.keys().filter(func(c): return graph.defenses[c]["kind"] == Defenses.TURRET)
	var doors: int = graph.defenses.size() - turrets.size()
	# Atto III: prima di tutto il corridoio davanti al Cantiere, con la torretta dietro la porta blindata
	if FinalProject.site() != null:
		var far := RaidMap.new(graph).field(RaidMap.floor_cells(FinalProject.site().id))
		var near: Array = halls.filter(func(c): return far.get(c, INF) <= 3.0)
		near.sort_custom(func(a, b): return far[a] < far[b])
		for i in mini(near.size(), 2):
			if not graph.defenses.has(near[i]) and view.base_manager.build_defense(Defenses.TURRET if i == 0 else Defenses.DOOR, near[i]) == "":
				return true
	if turrets.size() < mini(ceili(halls.size() / 4.0), 3) and GameState.resources["dati"] >= 60:
		for c: Vector2i in halls:
			if lit.has(c) and turrets.all(func(t): return absi(t.x - c.x) + absi(t.y - c.y) > 2) and view.base_manager.build_defense(Defenses.TURRET, c) == "":
				return true
	if doors < turrets.size():
		for t: Vector2i in turrets:
			for side in [Vector2i.LEFT, Vector2i.RIGHT]:
				if t + side in halls and view.base_manager.build_defense(Defenses.DOOR, t + side) == "":
					return true
	return false


## Fondi che avanzano: un secondo e un terzo addetto dove si produce quello che manca.
func _extra_workers() -> bool:
	var goal := _goal()
	if GameState.resources["fondi"] < goal["fondi"] + 60 or not _can_pay_one_more():
		return false
	var types := [RoomData.RoomType.LABORATORIO, RoomData.RoomType.FONDERIA] if GameState.resources["dati"] < goal["dati"] \
		else [RoomData.RoomType.FONDERIA, RoomData.RoomType.LABORATORIO]
	for type in types:
		for room in _rooms(type):
			if StaffRules.posted_count(room) >= StaffRules.MAX_WORKERS:
				continue
			if view.staff_manager.get_current_count() >= view.staff_manager.get_max_capacity():
				return _build_or_upgrade(RoomData.RoomType.ALLOGGI)
			var hired: StaffData = view.staff_manager.recruit(StaffData.Role.keys()[StaffRules.worker_role(type)])
			if hired != null:
				view.staff_manager.assign_to_room(hired, room.id)
				return true
	return false


## Che cosa manca per una spesa voluta: serve a capire se le risorse sono in equilibrio.
func _miss(metal: int, funds: int, data := 0) -> void:
	var act := StoryManager.act()
	if not lacking.has(act):
		lacking[act] = { "leghe": 0, "fondi": 0, "dati": 0 }
	if _metal() < metal:
		lacking[act]["leghe"] += 1
	if GameState.resources["fondi"] < funds:
		lacking[act]["fondi"] += 1
	if GameState.resources["dati"] < data:
		lacking[act]["dati"] += 1


## Fondi da tenere per gli stipendi che il finanziamento non paga già, più mezzo minuto.
func _payroll_reserve() -> int:
	var salaries := 0
	for st in GameState.staff:
		salaries += st.get_salary()
	if _urgent:
		return salaries
	var income := WorldManager.funding() if WorldManager.is_active() else ResourceManager.FUNDING_PER_CYCLE
	return maxi(salaries - income, 0) * WorldManager.ATTACK_INTERVAL + salaries * 6


func _rooms(type: int) -> Array:
	return GameState.base_graph.nodes.values().filter(func(r): return r.type == type)


func _metal() -> int:
	return GameState.resources["leghe"]


func _emergencies() -> bool:
	var graph: BaseGraph = GameState.base_graph
	# Piloti morti: servono nuovi Piloti
	if GameState.robot.assigned_pilots.size() < GameState.robot.get_required_pilots():
		if view.staff_manager.get_current_count() >= view.staff_manager.get_max_capacity():
			return _place(RoomData.RoomType.ALLOGGI) != -1
		if GameState.resources["fondi"] >= StaffData.RECRUIT_COSTS[StaffData.Role.PILOTA]:
			return _recruit_pilot()
	# Stanze senza corrente perché staccate, o perché la linea è piena; Generatori da unire agli altri
	for id: int in graph.nodes:
		if _wire(id):
			return true
	if _join_islands():
		return true
	# Una stanza tagliata fuori da un crollo: si apre un'altra strada
	if network and _metal() >= METAL_RESERVE:
		for id: int in graph.nodes:
			if graph.nodes[id].is_active and graph.nodes.size() > 1 and graph.get_neighbors(id, "corridoio").is_empty() and _link(id):
				return true
	for cell: Vector2i in graph.boxes:
		if graph.boxes[cell]["blown"] and view.base_manager.fix_box_fuse(cell):
			return true
	for room in graph.nodes.values():
		if room.flooded and GameState.resources["fondi"] >= BiomeManager.PUMP_COST + FUNDS_RESERVE:
			view._selected_room_id = room.id
			view._on_pump()
			return true
		if room.infested and view.xeno_manager.pest_control(room.id):
			return true
		var missing: Dictionary = view.base_manager.missing_links(room.id)
		if missing["corridors"] + missing["cables"] > 0 and view.base_manager.restore_links(room.id) > 0:
			return true
		if room.type == RoomData.RoomType.GENERATORE and MagneticManager.is_active() \
				and MagneticManager.generator_multiplier(room.id) < 1.0 and room.polarity_cooldown == 0 \
				and view.base_manager.flip_polarity(room.id):
			return true
	# Hangar distrutto: senza non si lancia, viene prima di tutto il resto
	if LaunchBays.required and LaunchBays.ship_hangars().size() < GameState.robot.get_required_pilots() \
			and _metal() >= RoomData.BASE_COSTS[RoomData.RoomType.HANGAR_NAVICELLA]:
		if _place(RoomData.RoomType.HANGAR_NAVICELLA) != -1:
			return true
	if LaunchBays.needs_robot_hangar() and _rooms(RoomData.RoomType.HANGAR).is_empty():
		_hangar = _place(RoomData.RoomType.HANGAR)
		# Finché ci sono macerie da sgombrare si aspetta, invece di demolire altre stanze
		if _hangar == -1 and graph.rubble.is_empty() and _metal() >= RoomData.BASE_COSTS[RoomData.RoomType.HANGAR]:
			_make_room_for_hangar()
		return true
	# Piloti feriti o traumatizzati e nessuna Infermeria: senza cure crollano in combattimento
	var needs_care := GameState.staff.any(func(s): return s.assigned_to_robot and (s.salute < ShiftManager.CURE_AT or s.is_traumatized()))
	if needs_care and _rooms(RoomData.RoomType.INFERMERIA).is_empty():
		return _build_or_upgrade(RoomData.RoomType.INFERMERIA)
	# Robot danneggiato e nessuna Officina: senza non si ripara e si combatte da relitto.
	# (_grow, che la costruisce di solito, resta ferma finché il Robot è indietro: prima
	# il bot riaffrontava il Rivale 55 volte di fila con il Robot al 25%)
	if GameState.robot.integrity() < 0.6 and _rooms(RoomData.RoomType.OFFICINA).is_empty():
		return _build_or_upgrade(RoomData.RoomType.OFFICINA)
	if view.nuclear_manager.is_active():
		# Oltre la soglia il personale si irradia, e a tutti sale lo Stress: un giocatore non lo lascia succedere
		if GameState.scorie >= NuclearManager.RADIATION_THRESHOLD and view.nuclear_manager.emergency_disposal():
			return true
		if view.nuclear_manager.get_production() > _per_hour(RoomData.RoomType.DEPOSITO_SCORIE, NuclearManager.DISPOSAL_PER_LEVEL) + 0.5:
			return _build_or_upgrade(RoomData.RoomType.DEPOSITO_SCORIE)
	if XenoManager.is_active():
		var serre := _rooms(RoomData.RoomType.SERRA)
		# Troppa Biomassa attira parassiti: spegne una Serra, la riaccende se scarseggia.
		# Prima si riaccendono quelle spente, poi se ne costruiscono altre (prima il bot
		# potenziava una Serra spenta e i Generatori restavano a digiuno per sempre)
		for s in serre:
			if not s.is_active and GameState.biomassa < 40:
				view.base_manager.set_room_active(s.id, true)
				return true
		if _per_hour(RoomData.RoomType.SERRA, XenoManager.GREENHOUSE_PER_LEVEL) < XenoManager.get_consumption() and GameState.biomassa < 30:
			return _build_or_upgrade(RoomData.RoomType.SERRA)
		for s in serre:
			if s.is_active and GameState.biomassa > 60:
				view.base_manager.set_room_active(s.id, false)
				return true
	if PsychicManager.is_active():
		var relax := 0
		for r in GameState.base_graph.nodes.values():
			if r.type in RoomData.RELAX_ROOMS and r.is_active and r.powered:
				relax += r.level
		if relax * PsychicManager.RELAX_PER_LEVEL < GameState.staff.size():
			return _build_or_upgrade(RoomData.RoomType.BAR)
	if QuantumManager.is_active() and QuantumManager.anomaly_chance() > 0.03:
		return _build_or_upgrade(RoomData.RoomType.STABILIZZATORE)
	return false


## Come farebbe un giocatore che legge il motivo del lancio rifiutato: Tecnici Hangar
## rimasti senza stanza (Hangar ricostruito) di nuovo all'Hangar, quelli mancanti
## reclutati, e durante un allarme la priorità d'energia all'Hangar.
func _ensure_launch_crew() -> void:
	GameState.hangar_priority = WorldManager.is_alarm()
	var hangars := _rooms(RoomData.RoomType.HANGAR) + _rooms(RoomData.RoomType.HANGAR_NAVICELLA)
	if hangars.is_empty():
		return
	# Contano i Tecnici che hanno il posto in un Hangar, anche se in pausa: all'allarme
	# rientrano da soli. Si spostano solo quelli senza incarico.
	var posted: int = GameState.staff.filter(func(st): return st.role == StaffData.Role.TECNICO_HANGAR \
		and GameState.base_graph.nodes.has(st.post_room_id) \
		and LaunchBays.is_hangar(GameState.base_graph.nodes[st.post_room_id])).size()
	var needed: int = GameState.robot.get_required_support() - posted
	for s in GameState.staff:
		if needed <= 0:
			return
		if s.role == StaffData.Role.TECNICO_HANGAR and s.post_room_id == -1 and s.assigned_room_id == -1:
			if view.staff_manager.assign_to_room(s, hangars[0].id):
				needed -= 1
	while needed > 0 and GameState.resources["fondi"] >= StaffData.RECRUIT_COSTS[StaffData.Role.TECNICO_HANGAR] + FUNDS_RESERVE:
		var tech: StaffData = view.staff_manager.recruit("TECNICO_HANGAR")
		if tech == null or not view.staff_manager.assign_to_room(tech, hangars[0].id):
			return
		needed -= 1


## Piloti: Infermeria se feriti, Bar se stressati, altrimenti Alloggi. Cambiano stanza
## solo a soglie distanti, per non creare diverbi a ogni spostamento. Con sala_giochi
## il personale senza lavoro va in Sala Giochi quando l'Armonia cala.
func _care_for_pilots() -> void:
	for s in GameState.staff:
		var current: RoomData = GameState.base_graph.nodes.get(s.assigned_room_id)
		var current_type: int = current.type if current != null else -1
		var is_pilot: bool = s.assigned_to_robot
		if ShiftManager.has_schedule(s):
			continue
		if not is_pilot and (current != null or not sala_giochi):
			continue
		var target := RoomData.RoomType.ALLOGGI if is_pilot else RoomData.RoomType.SALA_GIOCHI
		if current_type == RoomData.RoomType.INFERMERIA and s.salute < 90:
			continue
		if current_type == RoomData.RoomType.BAR and s.stress > 20:
			continue
		if s.salute < 50 or s.trauma >= 50:
			target = RoomData.RoomType.INFERMERIA
		elif s.stress > 60:
			target = RoomData.RoomType.BAR
		elif sala_giochi and GameState.armonia < 50 and not _rooms(RoomData.RoomType.SALA_GIOCHI).is_empty():
			target = RoomData.RoomType.SALA_GIOCHI
		elif current_type in [RoomData.RoomType.ALLOGGI, RoomData.RoomType.SALA_GIOCHI] \
				and _conflicts(s, current.id) == 0:
			continue
		if current_type == target and _conflicts(s, current.id) == 0:
			continue
		# Feriti gravi sempre in Infermeria; gli altri non si spostano più di una volta ogni 2 minuti
		if current != null and target != RoomData.RoomType.INFERMERIA and cycle - _last_move.get(s.id, -999) < MOVE_COOLDOWN:
			continue
		var rooms := _rooms(target)
		if rooms.is_empty():
			if target != RoomData.RoomType.ALLOGGI and _metal() >= RoomData.BASE_COSTS[target] + METAL_RESERVE:
				_place(target)
			continue
		# Prima le stanze senza conflitti noti; Alloggi nuovi se ci sono solo quelli
		rooms.sort_custom(func(a, b): return _conflicts(s, a.id) < _conflicts(s, b.id))
		if _conflicts(s, rooms[0].id) > 0 and target == RoomData.RoomType.ALLOGGI \
				and _metal() >= RoomData.BASE_COSTS[target] + METAL_RESERVE:
			var fresh := _place(target)
			if fresh != -1:
				rooms.push_front(GameState.base_graph.nodes[fresh])
		for r in rooms:
			if view.staff_manager.assign_to_room(s, r.id):
				_last_move[s.id] = cycle
				break


## Conflitti che il giocatore può conoscere tra s e chi è già nella stanza: caratteri
## incompatibili già scoperti e relazioni sotto 30.
func _conflicts(s: StaffData, room_id: int) -> int:
	var count := 0
	for other in view.staff_manager.get_staff_in_room(room_id):
		if other.id == s.id:
			continue
		if RelationsManager.get_relation(s.id, other.id) < 30:
			count += 1
		elif s.primary_trait_discovered and other.primary_trait_discovered and not _known_compatible(s, other):
			count += 1
	return count


func _known_compatible(a: StaffData, b: StaffData) -> bool:
	var mine := [a.primary_trait] + ([a.secondary_trait] if a.secondary_trait_discovered else [])
	var theirs := [b.primary_trait] + ([b.secondary_trait] if b.secondary_trait_discovered else [])
	for pair in StaffData.INCOMPATIBLE_PAIRS:
		if (pair[0] in mine and pair[1] in theirs) or (pair[1] in mine and pair[0] in theirs):
			return false
	return true


## Un Manutentore per ogni stanza danneggiata (ne recluta uno se non ce ne sono liberi).
func _assign_maintainers() -> void:
	var damaged := GameState.base_graph.nodes.values().filter(func(r): return r.hp < r.max_hp)
	if damaged.is_empty():
		return
	damaged.sort_custom(func(a, b): return a.hp < b.hp)
	var free := GameState.staff.filter(func(s): return s.role == StaffData.Role.MANUTENTORE_BASE \
		and s.assigned_room_id == -1 and s.post_room_id == -1)
	if free.is_empty() and _can_hire(StaffData.Role.MANUTENTORE_BASE) \
			and GameState.staff.filter(func(s): return s.role == StaffData.Role.MANUTENTORE_BASE \
				and not (GameState.base_graph.nodes.has(s.post_room_id)
				and StaffRules.is_worker(s, GameState.base_graph.nodes[s.post_room_id]))).size() < 2:
		var m: StaffData = view.staff_manager.recruit("MANUTENTORE_BASE")
		if m != null:
			free.append(m)
	for m in free:
		var room: RoomData = damaged.pop_front()
		if room == null:
			return
		view.staff_manager.assign_to_room(m, room.id)


## Vero se dopo un'altra assunzione le entrate superano ancora gli stipendi.
func _can_pay_one_more() -> bool:
	var income := WorldManager.funding() if WorldManager.is_active() else ResourceManager.FUNDING_PER_CYCLE
	var salaries := 0
	for s in GameState.staff:
		salaries += s.get_salary()
	return income - salaries >= 2


func _can_hire(role: int) -> bool:
	var income := WorldManager.funding() if WorldManager.is_active() else ResourceManager.FUNDING_PER_CYCLE
	var salaries := 0
	for s in GameState.staff:
		salaries += s.get_salary()
	return view.staff_manager.get_current_count() < view.staff_manager.get_max_capacity() \
		and GameState.resources["fondi"] >= StaffData.RECRUIT_COSTS[role] + FUNDS_RESERVE \
		and income - salaries >= 2


const MAX_BATTERIES := 8


## Blackout o Energia in calo: più Generatori. Con la Fotonica di notte i Generatori
## non producono: lì servono Accumulatori, e si misura la rete solo di giorno.
func _power() -> bool:
	var grid: Dictionary = view._last_grid_report
	# Se è la linea a non reggere non servono altri kW: ci pensa _wire
	var dark: bool = "kw" in grid.get("why", {}).values()
	if GameState.energy_type == GameData.EnergyType.FOTONICA:
		if _rooms(RoomData.RoomType.ACCUMULATORE).size() < 2:
			return _build_or_upgrade(RoomData.RoomType.ACCUMULATORE, true)
		if dark and not GameState.is_daytime():
			# Oltre un certo numero la linea è già piena e un'altra batteria non dà niente: si potenziano
			# quelle che ci sono, se no qualche stanza aspetta l'alba (una partita ne aveva messe 80)
			var batteries := _rooms(RoomData.RoomType.ACCUMULATORE)
			if batteries.size() < MAX_BATTERIES:
				return _build_or_upgrade(RoomData.RoomType.ACCUMULATORE)
			batteries.sort_custom(func(a, b): return a.level < b.level)
			return _upgrade(batteries[0])
		dark = dark or (GameState.is_daytime() and grid.get("load", 0.0) > grid.get("capacity", 0.0) * 0.5)
	elif grid.get("load", 0.0) > grid.get("capacity", 0.0) * 0.9:
		dark = true
	if _is_full():
		_save_energy()
	# Energia per il prossimo rifornimento: più Generatori solo se la scorta non basta
	# e negli ultimi cicli l'Energia non è cresciuta abbastanza da recuperare in un attacco
	var needed := CombatManager.refuel_cost() + CombatManager.COMMAND_ENERGY["colpo_finale"]
	var trend := 0.0
	for d in _energy_trend:
		trend += d
	trend /= maxf(_energy_trend.size(), 1.0)
	# Di notte i Generatori rendono meno: si giudica su una giornata intera
	var short: bool = _energy_trend.size() >= Schedule.HOURS and GameState.resources["energia"] + trend * WorldManager.ATTACK_INTERVAL < needed
	if dark or short or not view.resource_manager.unpaid_rooms.is_empty():
		_energy_trend.clear()
		# finché un Generatore aspetta il suo addetto, un altro non serve a niente
		if _rooms(RoomData.RoomType.GENERATORE).any(func(r): return StaffRules.posted_count(r) < StaffRules.MIN_WORKERS):
			return false
		# un secondo Manutentore, per la notte: costa meno di un Generatore nuovo
		if short and GameState.energy_type != GameData.EnergyType.FOTONICA:
			for room: RoomData in _rooms(RoomData.RoomType.GENERATORE):
				if StaffRules.posted_count(room) == 1 and _can_hire(StaffData.Role.MANUTENTORE_BASE):
					var hired: StaffData = view.staff_manager.recruit("MANUTENTORE_BASE")
					if hired != null and view.staff_manager.assign_to_room(hired, room.id):
						return true
		# se non può permetterselo mette da parte: spendere in altro peggiora le cose
		return _build_or_upgrade(RoomData.RoomType.GENERATORE) or dark or GameState.resources["energia"] < 20
	return false


func _watch_life(act: int) -> void:
	if GameState.staff.is_empty():
		return
	var sums: Dictionary = life.get_or_add(act, {})
	var n := float(GameState.staff.size())
	var add := func(key: String, value: float) -> void: sums[key] = sums.get(key, 0.0) + value
	add.call("cicli", 1.0)
	add.call("persone", n)
	add.call("armonia", GameState.armonia)
	for key in ["stanchezza", "stress", "salute"]:
		add.call(key, GameState.staff.reduce(func(t, s): return t + s.get(key), 0.0) / n)
	add.call("sfiniti", GameState.staff.filter(func(s): return s.stanchezza >= 90).size() / n)
	add.call("resa", GameState.staff.reduce(func(t, s): return t + s.get_efficiency(), 0.0) / n)
	var skill := 0.0
	for s: StaffData in GameState.staff:
		skill += s.stats.values().reduce(func(t, v): return t + v, 0.0) / s.stats.size()
	add.call("abilità", skill / n)
	var rooms: Array = GameState.base_graph.nodes.values().filter(func(r): return StaffRules.needs_staff(r.type))
	add.call("ore coperte", rooms.reduce(func(t, r): return t + Schedule.covered_hours(r), 0.0) / maxf(rooms.size(), 1.0))


## Quanto fa in media all'ora un tipo di stanza, contando le ore senza nessuno di turno.
func _per_hour(type: int, per_level: float) -> float:
	var total := 0.0
	for room: RoomData in _rooms(type):
		if room.is_active and room.powered:
			total += per_level * room.level * StaffRules.daily_yield(room)
	return total


func _research() -> bool:
	for tech_id in RESEARCH_ORDER:
		if ResearchManager.blocker(tech_id) == "" and ResearchManager.start(tech_id):
			return true
	return false


## Il posto che si tiene libero per il Cantiere: vicino a una stanza o a un corridoio, il meno caro.
var _site_spot := BaseLayout.NO_CELL


func _site_cell() -> Vector2i:
	var type := FinalProject.SITE_TYPE
	# Anche se lì ci sono ancora le macerie di quello che si è demolito
	if _site_spot != BaseLayout.NO_CELL and (BaseLayout.space_error(type, _site_spot) == "" or BaseLayout.space_error(type, _site_spot).begins_with("Macerie")):
		return _site_spot
	_site_spot = BaseLayout.NO_CELL
	# Con la scala centrale: in fondo a un corridoio di due caselle, che si può difendere
	if network:
		var rooms := BaseLayout.room_cells()
		for y in BaseLayout.grid_size().y - 1:
			var way := range(y + 2).map(func(r): return Vector2i(STAIRS_X, r)) + [Vector2i(STAIRS_X + 1, y + 1), Vector2i(STAIRS_X + 2, y + 1)]
			if way.all(func(c): return not rooms.has(c)) and BaseLayout.space_error(type, Vector2i(STAIRS_X + 3, y)) == "":
				_site_spot = Vector2i(STAIRS_X + 3, y)
				return _site_spot
	var best := INF
	var last := BaseLayout.grid_size().x - 1
	for y in BaseLayout.grid_size().y:
		for x in BaseLayout.grid_size().x:
			var cell := Vector2i(x, y)
			if BaseLayout.space_error(type, cell) != "" or (with_support and SupportShip.hangar() == null and y == 0 and x + 3 >= last - 1):
				continue
			var cost := float(BaseLayout.placement_cost(type, cell))
			if not BaseLayout.touches_network(type, cell):
				cost += 40.0
			for c in RoomData.footprint(type, cell):
				if GameState.base_graph.passages.has(c):
					cost += 100.0
			if cost < best:
				best = cost
				_site_spot = cell
	return _site_spot


## Quando ogni fase dell'Atto III è finita, in cicli, per capire dove si perde tempo
var project_log := {}
var charge_stops := 0            # cicli di carica persi perché mancava la corrente o chi la segue


## Atto III: il Cantiere coi suoi Manutentori, un'Officina che regge, la corrente per la carica.
func _project() -> bool:
	if StoryManager.act() != 3:
		return false
	for key in ["inizio"] + (["cantiere"] if FinalProject.site() != null else []) + ["corpo", "motore", "pieno"].slice(0, FinalProject.phases_done()):
		if not project_log.has(key):
			project_log[key] = cycle
	if GameState.project["charging"] and not FinalProject.is_working():
		charge_stops += 1
		if trace > 0 and charge_stops % 24 == 1:
			print("  [%4d] carica ferma: %s, kW %.0f/%.0f, liberi %.0f" % [cycle, ProjectText.site_problem(view._last_grid_report),
				view._last_grid_report.get("load", 0.0), view._last_grid_report.get("capacity", 0.0), view.power_manager.free_kw()])
	if trace > 0 and (cycle - project_log["inizio"]) % 24 == 23:
		print("  [%4d] %s | %s | leghe %d fondi %d dati %d" % [cycle, ProjectText.summary(),
			String(ProjectText.now(view.resource_manager, view.power_manager, view._last_grid_report)["text"]).replace("\n", " "),
			GameState.resources["leghe"], GameState.resources["fondi"], GameState.resources["dati"]])
	if FinalProject.is_ready():
		for id in _dimmed:
			view.base_manager.set_room_active(id, true)
		_dimmed.clear()
		_save_energy()
		return false
	var site := FinalProject.site()
	if site == null:
		var spot := _site_cell()
		if spot != BaseLayout.NO_CELL:
			if _place(FinalProject.SITE_TYPE, spot) == -1:
				return false
			if network and spot.x == STAIRS_X + 3:      # la scala fin lì, e il corridoio da difendere
				view.base_manager.build_line(BaseGraph.SCALA, Vector2i(STAIRS_X, 0), Vector2i(STAIRS_X, spot.y + 1))
				view.base_manager.build_line(BaseGraph.CORRIDOIO, Vector2i(STAIRS_X + 1, spot.y + 1), Vector2i(STAIRS_X + 2, spot.y + 1))
			return true
		return GameState.base_graph.rubble.is_empty() and _make_room(FinalProject.SITE_TYPE, BaseLayout.grid_size().y - 1)
	if FinalProject.phase() < 3 and StaffRules.posted_count(site) < 2 and _hire_for(site):
		return true
	var shops := _rooms(RoomData.RoomType.OFFICINA)
	match FinalProject.phase():
		1:
			if shops.is_empty():
				return _build_or_upgrade(RoomData.RoomType.OFFICINA) or (_metal() >= RoomData.BASE_COSTS[RoomData.RoomType.OFFICINA] \
					and GameState.base_graph.rubble.is_empty() and _make_room(RoomData.RoomType.OFFICINA, BaseLayout.grid_size().y))
			GameState.project["first"] = GameState.robot.integrity() > 0.6
			if StaffRules.posted_count(shops[0]) < 2 and _hire_for(shops[0]):
				return true
			if shops[0].level < 3 and _upgrade(shops[0]):
				return true
		3:
			return not (GameState.project["charging"] and site.powered) and _feed_site(site)
	# La corrente per la carica si prepara prima, mentre i Laboratori studiano
	if FinalProject.phase() == 2 and FinalProject.state()["core"] != FinalProject.SOUGHT \
			and view.power_manager.free_kw() < FinalProject.extra_kw() and _daylight():
		return _build_or_upgrade(RoomData.RoomType.GENERATORE)
	return false


## Con la Fotonica i conti della corrente si fanno di giorno.
func _daylight() -> bool:
	return GameState.energy_type != GameData.EnergyType.FOTONICA or GameState.is_daytime()


## La carica: subito se la corrente arriva, se no una dorsale o un Generatore più grande.
func _feed_site(site: RoomData) -> bool:
	var need := FinalProject.needed_kw()
	if not GameState.project["charging"] and site.powered and view.power_manager.spare_for(site.id, need) >= need - PowerNet.EPS:
		view._on_charge(true)
		return true
	if not _daylight():
		return false
	if view.power_manager.free_kw() < need:
		return _build_or_upgrade(RoomData.RoomType.GENERATORE) or _spare_power()
	var plan: Dictionary = view.power_manager.plan_feed(site.id, need)
	if plan["error"] == "" and plan["cost"] <= _metal() and view.base_manager.build_wire(plan["kind"], plan["path"]) == "":
		wires_laid += 1
		view._refresh_ui()
		return true
	return false


## Fortezza piena, di stanze o di caselle, e i Generatori sono già al massimo: per qualche minuto si spegne quello
## che serve meno.
func _spare_power() -> bool:
	if not _is_full():
		return false
	for type in [RoomData.RoomType.ADDESTRAMENTO, RoomData.RoomType.SALA_GIOCHI, RoomData.RoomType.BIBLIOTECA, RoomData.RoomType.FONDERIA,
			RoomData.RoomType.LABORATORIO, RoomData.RoomType.OFFICINA, RoomData.RoomType.BAR]:
		for room: RoomData in _rooms(type):
			if room.is_active and view.base_manager.set_room_active(room.id, false):
				_dimmed.append(room.id)
				return true
	return false


## Un altro Generatore non ci sta, e quelli che ci sono non si potenziano più (solo nella Fortezza).
func _is_full() -> bool:
	var limit := GameData.max_rooms(GameState.base_type)
	return limit != -1 and not _rooms(RoomData.RoomType.GENERATORE).any(func(r): return r.can_upgrade()) \
		and (LaunchBays.counted_rooms() >= limit or _free_cell(RoomData.RoomType.GENERATORE) == BaseLayout.NO_CELL)


var _dimmed: Array[int] = []      # stanze spente per la carica


## Se per partire manca l'Energia, le Fonderie si fermano finché non ce n'è abbastanza: davanti all'assalto, e
## nella Fortezza piena.
func _save_energy() -> void:
	var needed := CombatManager.refuel_cost() + CombatManager.COMMAND_ENERGY["colpo_finale"] * 2
	var energy: int = GameState.resources["energia"]
	for room: RoomData in _rooms(RoomData.RoomType.FONDERIA).filter(func(r): return r.id not in _dimmed):
		if room.is_active and energy < needed or not room.is_active and energy > needed * 2:
			view.base_manager.set_room_active(room.id, not room.is_active)


## Un addetto in più per questa stanza, se c'è un letto e si può pagare.
func _hire_for(room: RoomData) -> bool:
	var role := StaffRules.worker_role(room.type)
	if view.staff_manager.get_current_count() >= view.staff_manager.get_max_capacity():
		return _build_or_upgrade(RoomData.RoomType.ALLOGGI)
	if GameState.resources["fondi"] < StaffData.RECRUIT_COSTS[role] + FUNDS_RESERVE:
		return false
	var hired: StaffData = view.staff_manager.recruit(StaffData.Role.keys()[role])
	return hired != null and view.staff_manager.assign_to_room(hired, room.id)


## Prima dell'assalto si ripara il Robot, si preparano i carichi, si mette da parte l'Energia, si sistema il
## Cantiere e si fanno riposare i Piloti, se il tempo c'è.
func _ready_for_final() -> bool:
	if GameState.story["countdown"] <= 1:
		return true
	var crew: Array = GameState.staff.filter(func(s): return s.id in GameState.robot.assigned_pilots)
	return GameState.robot.integrity() >= 0.95 and SupportShip.to_make().is_empty() and FinalAssault.power() >= 0.95 \
		and GameState.resources["energia"] >= CombatManager.refuel_cost() + CombatManager.COMMAND_ENERGY["colpo_finale"] * 2 \
		and crew.all(func(s): return s.stress < 60 and not s.is_injured())


## Crescita: Fonderia (Leghe), Officina (riparazione del Robot), Laboratori e personale,
## poi potenziamenti delle stanze.
func _grow() -> bool:
	if _rooms(RoomData.RoomType.FONDERIA).is_empty():
		return _build_or_upgrade(RoomData.RoomType.FONDERIA)
	if _rooms(RoomData.RoomType.OFFICINA).is_empty():
		return _build_or_upgrade(RoomData.RoomType.OFFICINA)
	if _rooms(RoomData.RoomType.INFERMERIA).is_empty():
		return _build_or_upgrade(RoomData.RoomType.INFERMERIA)
	if _rooms(RoomData.RoomType.BAR).is_empty() and _metal() >= 2 * METAL_RESERVE:
		return _build_or_upgrade(RoomData.RoomType.BAR)
	if _metal() >= 2 * METAL_RESERVE and FightPlan.fights_fought() >= 3:
		var gyms := _rooms(RoomData.RoomType.ADDESTRAMENTO)
		var limit := GameData.max_rooms(GameState.base_type)
		if gyms.is_empty() and (limit == -1 or LaunchBays.counted_rooms() < limit - 1):
			return _build_or_upgrade(RoomData.RoomType.ADDESTRAMENTO)
		# Più in alto quando i Piloti hanno imparato tutto quello che si può
		if not gyms.is_empty() and gyms[0].can_upgrade() \
				and GameState.staff.filter(func(s): return s.assigned_to_robot).all(func(s): return Schedule.nothing_to_learn(s)):
			return _upgrade(gyms[0])
	if sala_giochi and GameState.armonia < 45 and _rooms(RoomData.RoomType.SALA_GIOCHI).is_empty():
		return _build_or_upgrade(RoomData.RoomType.SALA_GIOCHI)
	# Pochi Dati e Leghe in avanzo: un Laboratorio in più (massimo 3)
	if GameState.resources["dati"] < 60 and _metal() >= 120 and _rooms(RoomData.RoomType.LABORATORIO).size() < 3:
		return _build_or_upgrade(RoomData.RoomType.LABORATORIO, true)
	# Un Tecnico di Laboratorio per Laboratorio, accelera ricerca e Dati
	for lab in _rooms(RoomData.RoomType.LABORATORIO):
		if StaffRules.posted_count(lab) == 0:
			if view.staff_manager.get_current_count() >= view.staff_manager.get_max_capacity():
				return _build_or_upgrade(RoomData.RoomType.ALLOGGI)
			if _can_hire(StaffData.Role.TECNICO_LABORATORIO):
				var t: StaffData = view.staff_manager.recruit("TECNICO_LABORATORIO")
				if t != null:
					view.staff_manager.assign_to_room(t, lab.id)
					return true
	return false


## La Mensa quando si è in tanti, e più grande se qualcuno resta in piedi.
func _canteen() -> bool:
	if not with_canteen or GameState.staff.size() < Canteen.FEW:
		return false
	var rooms := _rooms(RoomData.RoomType.MENSA)
	if rooms.is_empty():
		return _build_or_upgrade(RoomData.RoomType.MENSA)
	return Canteen.left_out() > 0 and _upgrade(rooms[0])


## L'Officina al passo coi danni (un Tecnico per turno, poi un livello in più, poi altri due Tecnici), e il
## Magazzino.
func _workshop() -> bool:
	var shops := _rooms(RoomData.RoomType.OFFICINA)
	if shops.is_empty():
		return false
	if GameState.robot.is_damaged() and view.resource_manager.repaired_by_next_attack() < 0.85:
		if StaffRules.posted_count(shops[0]) < 2 and _can_pay_one_more():
			if view.staff_manager.get_current_count() >= view.staff_manager.get_max_capacity():
				return _build_or_upgrade(RoomData.RoomType.ALLOGGI)
			var tech: StaffData = view.staff_manager.recruit("TECNICO_HANGAR")
			if tech != null:
				view.staff_manager.assign_to_room(tech, shops[0].id)
				return true
		if shops[0].level < 3 and _upgrade(shops[0]):
			return true
		if StaffRules.posted_count(shops[0]) < StaffRules.MAX_WORKERS and FightPlan.fights_fought() >= 8 and _can_pay_one_more() and _hire_for(shops[0]):
			return true
	if not with_store or FightPlan.fights_fought() < 4 or _metal() < 2 * METAL_RESERVE:
		return false
	if SpareParts.room() == null:
		return _build_or_upgrade(RoomData.RoomType.MAGAZZINO)
	return SpareParts.stock() >= SpareParts.capacity() and _metal() >= 3 * METAL_RESERVE and _upgrade(SpareParts.room())


## I ricambi per la base: un pozzo crollato subito, una stanza molto rovinata se al Robot ne restano.
func _use_parts() -> void:
	for room: RoomData in GameState.base_graph.nodes.values():
		if SpareParts.fix_error(room) == "" and (LaunchBays.is_broken(room) or room.hp < room.max_hp * 0.4 and SpareParts.stock() > 2):
			if view.damage_manager.fix_with_part(room):
				spares["base"] += 1


## La navicella di supporto: l'hangar, un Pilota in più, i carichi, e col tempo una stiva più grande.
func _support_ship() -> bool:
	if not with_support or not LaunchBays.required or FightPlan.fights_fought() < 4 or _metal() < 2 * METAL_RESERVE:
		return false
	var bay := SupportShip.hangar()
	var rich: bool = _can_pay_one_more() or GameState.resources["fondi"] >= 260
	if bay == null:
		return rich and _build_or_upgrade(RoomData.RoomType.HANGAR_SUPPORTO)
	if SupportShip.pilot() == null:
		if view.staff_manager.get_current_count() >= view.staff_manager.get_max_capacity():
			return rich and _build_or_upgrade(RoomData.RoomType.ALLOGGI)
		if not rich or GameState.resources["fondi"] < StaffData.RECRUIT_COSTS[StaffData.Role.PILOTA] + FUNDS_RESERVE:
			return false
		var pilot: StaffData = view.staff_manager.recruit("PILOTA")
		return pilot != null and view.staff_manager.assign_to_support(pilot)
	GameState.support["hold"] = ["piastre", "arma" if ResearchManager.has("arma_chiamata") else "refrigerante", "caricatore",
		"refrigerante" if ResearchManager.has("arma_chiamata") else "piastre"]
	return FightPlan.fights_fought() >= 8 and bay.can_upgrade() and _metal() >= 3 * METAL_RESERVE and _upgrade(bay)


## La Cella dopo la prima incursione; chi c'è dentro si studia, e se c'è chi la difende lo si tiene per un'altra
## famiglia (keep_prisoner). Si consegna se i Fondi mancano, o se non c'è altro da imparare.
func _prisoners() -> bool:
	if not with_cell or not with_raids:
		return false
	if Prison.is_held() and (not Prison.is_studying() or Prison.held().size() > 1):
		var families := Prison.to_study()
		families.sort_custom(func(a, b): return _met(a) > _met(b))
		var guards := RaidManager.ready_guards().size()
		var turrets: int = GameState.base_graph.defenses.values().filter(func(d): return d["kind"] == Defenses.TURRET).size()
		var go: bool = GameState.resources["fondi"] >= _goal()["fondi"] * 0.5 if not Prison.is_known(Prison.held()[0]) else keep_prisoner and (guards >= 2 or guards == 1 and turrets > 0)
		# Uno solo basta per studiare: gli altri si consegnano
		if Prison.held().size() > 1 or not go or families.is_empty() or Prison.study_error(families[0]) != "":
			var done := Prison.deliver(Prison.held().size() - 1)
			if not done.is_empty():
				prisoners["consegnati"] += 1
				prisoners["fondi"] += done["funds"]
		elif Prison.study(families[0]):
			prisoners["studiati"] += 1
	return Prison.room() == null and GameState.stats.get("raids", 0) >= 1 and not RaidManager.ready_guards().is_empty() and _metal() >= 2 * METAL_RESERVE \
		and _room_to_spare() and _build_or_upgrade(RoomData.RoomType.CELLA)


## Nella Fortezza le stanze sono contate: la Cella e la Sala trasmissioni si fanno se ne avanzano, dopo l'Armeria e
## tenendo il posto per un Generatore in più.
func _room_to_spare() -> bool:
	var limit := GameData.max_rooms(GameState.base_type)
	return limit == -1 or LaunchBays.counted_rooms() < limit - (2 if Armory.room() == null and with_armory else 1)


## Quante volte si è incontrata una famiglia di mostri.
func _met(family: String) -> int:
	return fights.filter(func(f): return f["family"] == family).size()


## La Sala trasmissioni, chi sta alla regia, e col tempo un livello in più.
func _studio() -> bool:
	if not with_studio or not LaunchBays.required or FightPlan.fights_fought() < 5 or _metal() < 2 * METAL_RESERVE:
		return false
	var studio := LiveShow.room()
	if studio == null:
		return _room_to_spare() and (_can_pay_one_more() or GameState.resources["fondi"] >= 200) and _build_or_upgrade(RoomData.RoomType.SALA_TRASMISSIONI)
	if StaffRules.posted_count(studio) == 0:
		return (_can_pay_one_more() or GameState.resources["fondi"] >= 200) and _hire_for(studio)
	return FightPlan.fights_fought() >= 10 and _metal() >= 3 * METAL_RESERVE and _upgrade(studio)


## L'Armeria e le sue armi: prima l'Arpione, che i Volanti arrivano presto. E un Radar, per sapere quale portare.
func _armory() -> bool:
	if not with_armory or FightPlan.fights_fought() < 4 or _metal() < 2 * METAL_RESERVE:
		return false
	if Armory.room() == null:
		return (_can_pay_one_more() or GameState.resources["fondi"] >= 200) and _build_or_upgrade(RoomData.RoomType.ARMERIA)
	for id: String in ["arpione", "lanciafiamme", "trivella", "raggio_gelante"]:
		if Armory.plan_error(id) == "" and _metal() >= Armory.PLANS[id]["metal"] + METAL_RESERVE:
			return Armory.start(id)
	return EnemyManager.has_radar() == false and (_can_pay_one_more() or GameState.resources["fondi"] >= 200) \
		and _build_or_upgrade(RoomData.RoomType.RADAR)


## Tutte le armi pronte, un Radar che riconosce i mostri, il Robot intero e montate le armi di sempre.
func _all_armed() -> bool:
	return Armory.to_build().is_empty() and EnemyManager.radar_level() >= EnemyManager.RADAR_FAMILY \
		and GameState.robot.hp >= GameState.robot.max_hp and GameState.resources["energia"] >= 300 \
		and Prison.is_locked() and LiveShow.signal_error() == "" and StaffRules.posted_count(LiveShow.room()) > 0 and RaidManager.ready_guards().size() >= 2


## Le armi da portare: quelle di sempre, e al posto della Lama quella fatta per il prossimo mostro, se il
## Radar lo riconosce (l'Imperatore non ne ha una). Con l'allarme già suonato non cambia più niente.
func _loadout() -> void:
	for id: String in Armory.state()["built"]:
		if not forged.any(func(done): return done.begins_with(id)):
			forged.append("%s al %d" % [id, cycle])
	if WorldManager.is_alarm() or Armory.owned().size() == Armory.SLOTS:
		return
	var wanted: Array = DuelData.BASE_WEAPONS.duplicate()
	var made := Armory.made_for(GameState.next_enemy.get("family", "")) if EnemyManager.radar_level() >= EnemyManager.RADAR_FAMILY else ""
	if made in Armory.owned() and not StoryManager.can_launch_final():
		wanted[wanted.find("lama_stellare")] = made
	for i in Armory.SLOTS:
		if Armory.mounted()[i] != wanted[i]:
			Armory.mount(i, wanted[i])


## Statistiche del Robot, poi l'Hangar quando sono al massimo.
## Vero se Attacco o Difesa del Robot sono sotto il livello dei nemici più ROBOT_LEAD.
## Scelto provando 1, 2 e 3 su tre partite (2026-11-12): con 1 il bot non si accorge di
## essere indietro (Robot 6 contro nemici di livello 5 e due scontri su tre persi), con 3
## smette di far crescere la base; 2 dà le partite più lunghe.
const ROBOT_LEAD := 2


func _robot_behind() -> bool:
	var robot: RobotData = GameState.robot
	return robot != null and mini(robot.attacco, robot.difesa) < EnemyManager.current_level() + ROBOT_LEAD


## Potenzia la statistica più indietro (o l'Hangar se è al limite). Ritorna true se ha speso.
func _upgrade_robot() -> bool:
	var robot: RobotData = GameState.robot
	var best := ""
	var best_level := 999
	for stat in ["attacco", "difesa", "velocita"]:
		var level: int = robot.get(stat)
		# Attacco e Difesa contano di più della Velocità
		var weight := level + (2 if stat == "velocita" else 0)
		if weight < best_level:
			best = stat
			best_level = weight
	var level: int = robot.get(best)
	_miss(robot.get_upgrade_metal_cost(level) + METAL_RESERVE, robot.get_upgrade_funds_cost(level) + _payroll_reserve(),
		robot.get_upgrade_research_cost(level) + 20)
	if _metal() >= robot.get_upgrade_metal_cost(level) + METAL_RESERVE \
			and GameState.resources["fondi"] >= robot.get_upgrade_funds_cost(level) + _payroll_reserve() \
			and GameState.resources["dati"] >= robot.get_upgrade_research_cost(level) + 20:
		if view.base_manager.upgrade_robot_stat(best):
			return true
		var hangar: RoomData = GameState.base_graph.nodes.get(_hangar)
		if not LaunchBays.needs_robot_hangar():
			# Conta la media: si alza sempre il più indietro
			var bays := LaunchBays.ship_hangars()
			bays.sort_custom(func(a, b): return a.level < b.level)
			hangar = bays[0] if not bays.is_empty() else null
		elif hangar == null and not _rooms(RoomData.RoomType.HANGAR).is_empty():
			hangar = _rooms(RoomData.RoomType.HANGAR)[0]
		if hangar != null and _upgrade(hangar):
			return true
	if _robot_behind():
		# Si potenzia chi produce quello che manca; un secondo Laboratorio se non basta
		var goal := _goal()
		var type := RoomData.RoomType.LABORATORIO if GameState.resources["dati"] < goal["dati"] \
			else RoomData.RoomType.FONDERIA
		if type == RoomData.RoomType.FONDERIA and _metal() >= goal["leghe"]:
			return false
		var producers := _rooms(type)
		producers.sort_custom(func(a, b): return a.level < b.level)
		for r in producers:
			if _upgrade(r):
				return true
		if producers.size() < 2 and _can_pay_one_more():
			return _build_or_upgrade(type, true)
		return false
	# Leghe in eccesso: prima i Laboratori (Dati), la Fonderia solo se le Leghe scarseggiano
	if _metal() >= 150:
		var order := [RoomData.RoomType.LABORATORIO, RoomData.RoomType.GENERATORE]
		if _metal() < 300:
			order.append(RoomData.RoomType.FONDERIA)
		for type in order:
			for r in _rooms(type):
				if _upgrade(r):
					return true
	return false


## Potenzia la stanza di quel tipo di livello più basso, o ne costruisce una nuova.
## Se il carico in più manderebbe la rete in sovraccarico, prima un Generatore.
## Una stanza di lavoro nuova vuol dire un addetto in più da pagare: se le entrate non
## lo reggono si potenzia soltanto (come farebbe un giocatore che guarda il bilancio).
func _build_or_upgrade(type: int, prefer_new: bool = false) -> bool:
	if StaffRules.needs_staff(type) and not _rooms(type).is_empty() and not _can_pay_one_more():
		var existing := _rooms(type)
		existing.sort_custom(func(a, b): return a.level < b.level)
		return _upgrade(existing[0])
	var grid: Dictionary = view._last_grid_report
	var extra: float = RoomData.LOAD_KW[type]
	if type != RoomData.RoomType.GENERATORE and extra > 0.0 \
			and grid.get("load", 0.0) + extra > grid.get("capacity", 0.0) \
			and (GameState.energy_type != GameData.EnergyType.FOTONICA or GameState.is_daytime()):
		type = RoomData.RoomType.GENERATORE
	var rooms := _rooms(type)
	rooms.sort_custom(func(a, b): return a.level < b.level)
	if not prefer_new and not rooms.is_empty() and _upgrade(rooms[0]):
		return true
	var cell := _free_cell(type)
	if cell != BaseLayout.NO_CELL and _metal() >= BaseLayout.placement_cost(type, cell) + (0 if _urgent else METAL_RESERVE / 2) \
			and GameState.resources["fondi"] >= RoomData.FUNDS_COSTS[type] + _payroll_reserve():
		return _place(type, cell) != -1
	return not rooms.is_empty() and _upgrade(rooms[0])


func _upgrade(room: RoomData) -> bool:
	if not room.can_upgrade():
		return false
	if _metal() < room.get_upgrade_metal_cost() + (0 if _urgent else METAL_RESERVE / 2) \
			or GameState.resources["fondi"] < room.get_upgrade_funds_cost() + _payroll_reserve() \
			or GameState.resources["dati"] < room.get_upgrade_research_cost():
		_miss(room.get_upgrade_metal_cost() + METAL_RESERVE / 2, room.get_upgrade_funds_cost() + _payroll_reserve(), room.get_upgrade_research_cost())
		return false
	return view.base_manager.upgrade_room(room.id)


# --- Risultati ---

func _total_panic() -> float:
	var total := 0.0
	for id in GameState.regions:
		total += GameState.regions[id]["panic"]
	return total


func _flow(act: int, kind: String, before: Dictionary) -> void:
	var by_kind: Dictionary = flows.get_or_add(act, {}).get_or_add(kind, {})
	for res in GameState.resources:
		by_kind[res] = by_kind.get(res, 0.0) + GameState.resources[res] - before.get(res, 0)


## Motivo della fine partita: la chiave di StoryData.GAME_OVERS il cui testo è nel dialogo.
func _game_over_key() -> String:
	if not view.game_over_dialog.visible or view.game_over_dialog.title == "Vittoria!":
		return ""
	var text: String = view.game_over_dialog.dialog_text
	for key in StoryData.GAME_OVERS:
		if text.begins_with(StoryData.GAME_OVERS[key].left(30)):
			return key
	return text.left(40)


## Com'è piena la base: stanze, quante contano per il limite della Fortezza, caselle libere, e che cosa c'è.
func _space() -> Dictionary:
	var taken := BaseLayout.room_cells()
	taken.merge(GameState.base_graph.passages)
	taken.merge(LaunchBays.shaft_cells())
	var kinds := {}
	for room: RoomData in GameState.base_graph.nodes.values():
		var key: String = RoomData.RoomType.keys()[room.type].to_lower()
		kinds[key] = kinds.get(key, 0) + 1
	return { "rooms": GameState.base_graph.nodes.size(), "counted": LaunchBays.counted_rooms(),
		"free": BaseLayout.grid_size().x * BaseLayout.grid_size().y - taken.size(), "kinds": kinds }


func _report(outcome: String) -> Dictionary:
	var by_act := {}
	for act in [1, 2, 3]:
		var list := fights.filter(func(f): return f["act"] == act and not f["final"] and not f["duel"])
		var wins := list.filter(func(f): return f["victory"]).size()
		by_act[act] = { "fights": list.size(), "wins": wins }
	var duels := fights.filter(func(f): return f["duel"])
	var finals := fights.filter(func(f): return f["final"])
	var robot: RobotData = GameState.robot
	return {
		"lacking": lacking,
		"energy": GameData.EnergyType.keys()[GameState.energy_type],
		"base": GameData.BaseType.keys()[GameState.base_type],
		"archetype": GameData.RobotArchetype.keys()[GameState.robot_archetype],
		"outcome": outcome,
		"ending": GameState.story.get("ending", ""),
		"reason": _game_over_key(),
		"minutes": cycle * ResourceManager.BASE_PRODUCTION_INTERVAL / 60.0,
		"act": StoryManager.act(),
		"act1": by_act[1], "act2": by_act[2], "act3": by_act[3],
		"duels": duels.size(), "duel_wins": duels.filter(func(f): return f["victory"]).size(),
		"final_win": finals.any(func(f): return f["victory"]),
		"level": EnemyManager.current_level(),
		"robot": "%d/%d/%d" % [robot.attacco, robot.difesa, robot.velocita],
		"rooms": GameState.base_graph.nodes.size(),
		"staff": GameState.staff.size(),
		"lost": GameState.stats.get("staff_lost", 0),
		"techs": GameState.techs.size(),
		"sanita": GameState.sanita,
		"panic": WorldManager.average_panic(),
		"resources": GameState.resources.duplicate(),
		"quarrels": quarrels,
		"staff_events": staff_events,
		"fight_log": fights,
		"forged": forged,
		"launch_hp": launch_hp,
		"spares": spares.merged({ "robot": spares["fatti"] - spares["base"] - spares["rubati"] - SpareParts.stock(), "restano": SpareParts.stock() }, true),
		"canteen": [canteen_at, left_out],
		"space": _space(),
		"shows": shows, "studio": LiveShow.room() != null, "prisoners": prisoners, "studied": Prison.state()["known"].duplicate(),
		"panic_flow": panic_flow,
		"missions": _mission_stats(),
		"launch_refusals": launch_refusals, "launches": launches.merged({ "avanguardia": GameState.stats.get("vanguards", 0) }, true),
		"plant": plant.merged({ "linee": wires_laid, "tratti": GameState.base_graph.wires.size(),
			"dorsali": GameState.base_graph.wires.values().filter(func(w): return w["kind"] == Wiring.DORSALE).size(),
			"scatole": GameState.base_graph.boxes.size() }),
		"raids": raids, "guards_down": guards_down,
		"arms": Armory.owned(),
		"defences": GameState.base_graph.defenses.values().map(func(d): return d["kind"]),
		"panic_log": GameState.panic_log.duplicate(),
		"sanity_flow": view.sanity_manager.flow.duplicate(),
		"crash_flow": _crash_flow(),
		"payroll": GameState.staff.reduce(func(acc, x): return acc + x.get_salary(), 0),
		"raises": GameState.staff.reduce(func(acc, x): return acc + x.salary_bonus, 0),
		"funding": WorldManager.funding(),
		"withdrawn": GameState.regions.values().filter(func(r): return r["withdrawn"]).size(),
		"crash_minutes": (cycle - _full_cycle) * ResourceManager.BASE_PRODUCTION_INTERVAL / 60.0,
		"harmony_cycles": harmony_cycles,
		"life": life,
		"cycles": cycle,
		"flows": flows,
		"minutes_by_act": minutes_by_act,
		"project": project_log, "charge_stops": charge_stops, "countdown": GameState.story.get("countdown", 0),
		"rival": GameState.story.get("rival", ""), "risk": StoryManager.betrayal_risk(), "ally_cities": int(GameState.stats.get("ally_cities", 0)),
	}
