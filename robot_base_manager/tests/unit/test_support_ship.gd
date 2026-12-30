# test_support_ship.gd - La navicella di supporto: hangar, Pilota, stiva, carichi, scontri, Modulare
extends GutTest

const T := RoomData.RoomType
const TITANO := GameData.RobotArchetype.TITANO_SOLITARIO
const SQUADRA := GameData.RobotArchetype.SQUADRA_COMBINATA
const MODULARE := GameData.RobotArchetype.MODULARE_MAGNETICO

var _bm: BaseManager
var _sm: StaffManager
var _rm: ResourceManager
var _cm: CombatManager


func before_each():
	LaunchBays.required = true
	_start(TITANO)
	_bm = add_child_autofree(BaseManager.new())
	_sm = add_child_autofree(StaffManager.new())
	_rm = add_child_autofree(ResourceManager.new())
	_rm.set_process(false)
	_cm = add_child_autofree(CombatManager.new())


func after_each():
	LaunchBays.required = false
	GameState.support = SupportShip.blank()
	GameState.attack = {}


func _start(archetype: int):
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT, archetype, false, 3)
	GameState.resources = { "energia": 900, "leghe": 2000, "fondi": 5000, "dati": 500 }


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


## Una base pronta al lancio, con tutti gli equipaggi: ritorna l'hangar di supporto.
func _ready_base(archetype := TITANO, support := true) -> RoomData:
	_start(archetype)
	if archetype == TITANO:
		_bm.place_room(T.HANGAR, Vector2i(0, 0))
	var bays := []
	for i in GameState.robot.get_required_pilots():
		bays.append(_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(2 + i * 2, 0)))
	var bay := _bm.place_room(T.HANGAR_SUPPORTO, Vector2i(10, 0)) if support else -1
	for i in GameState.robot.get_required_pilots():
		var p := _pilot()
		_sm.assign_to_robot(p)
		p.assigned_room_id = bays[i]
	if support:
		var extra := _pilot()
		_sm.assign_to_support(extra)
		extra.assigned_room_id = bay
	for r: RoomData in GameState.base_graph.nodes.values():
		r.powered = true
	return _room(bay) if support else null


func _pilot() -> StaffData:
	var p := _sm.recruit("PILOTA")
	if p == null:
		p = StaffData.new()
		p.id = 900 + GameState.staff.size()
		p.name = "Riserva"
		p.role = StaffData.Role.PILOTA
		GameState.staff.append(p)
	p.stats = { "attacco": 6, "difesa": 5, "tecnica": 6, "velocita": 5 }
	return p


func _technicians(room_id: int, count := 2):
	for i in count:
		var t := StaffData.new()
		t.id = 700 + GameState.staff.size()
		t.name = "Tecnico %d" % i
		t.role = StaffData.Role.TECNICO_HANGAR
		t.stats = { "meccanica": 5, "precisione": 5 }
		t.assigned_room_id = room_id
		t.post_room_id = room_id
		GameState.staff.append(t)


func _launch() -> bool:
	var way := ScrambleTime.compute()
	return _cm.start_combat(-1, way["pilots"], way["support"])


func _to_boss():
	for e in _cm.enemies:
		e["hp"] = 0
	_cm._end_sortie()


# --- Hangar e Pilota ---

func test_it_is_optional():
	_ready_base(TITANO, false)
	assert_false(SupportShip.is_ready())
	assert_eq(ScrambleTime.compute()["support"], {})
	assert_true(_launch(), "The Robot leaves as always")
	assert_eq(_cm.support, {})
	assert_eq(_cm.all_ships().size(), 1)


func test_its_hangar_is_one_and_has_a_shaft_like_the_others():
	var id := _bm.place_room(T.HANGAR_SUPPORTO, Vector2i(4, 2))
	assert_eq(_room(id).shaft["length"], 2)
	assert_eq(_room(id).max_level, 3)
	assert_string_contains(BaseLayout.placement_error(T.HANGAR_SUPPORTO, Vector2i(9, 0)), "una sola")
	assert_eq(LaunchBays.counted_rooms(), 0, "Like the other small bays it does not fill the Fortress")
	assert_false(StaffRules.needs_staff(T.HANGAR_SUPPORTO))
	assert_eq(StaffRules.worker_role(T.HANGAR_SUPPORTO), StaffData.Role.TECNICO_HANGAR)


func test_its_hangar_does_not_count_for_the_robot():
	_ready_base(SQUADRA)
	assert_eq(LaunchBays.ship_hangars().size(), 3)
	_room(SupportShip.hangar().id).level = 3
	assert_almost_eq(LaunchBays.robot_level(), 1.0, 0.01, "Only the crew's bays raise the limit")
	assert_eq(SupportShip.hangar().get_upgrade_metal_cost(), RoomData.BASE_COSTS[T.HANGAR_SUPPORTO] * 3)
	var first: RoomData = LaunchBays.ship_hangars()[0]
	first.shaft["hp"] = 0
	assert_ne(LaunchBays.berths()[GameState.robot.assigned_pilots[0]], SupportShip.hangar().id, "Nor is it a spare")


func test_the_support_pilot_is_not_in_the_robot():
	_ready_base()
	var pilot := SupportShip.pilot()
	assert_not_null(pilot)
	assert_true(pilot.assigned_to_robot, "Has a post, like the crew")
	assert_does_not_have(GameState.robot.assigned_pilots, pilot.id)
	assert_eq(LaunchBays.pilot_of(SupportShip.hangar().id), pilot)
	_sm.unassign(pilot)
	assert_null(SupportShip.pilot())
	assert_false(pilot.assigned_to_robot)


func test_a_new_pilot_takes_the_place_of_the_old_one():
	_ready_base()
	var old := SupportShip.pilot()
	var other := _pilot()
	assert_true(_sm.assign_to_support(other))
	assert_eq(SupportShip.pilot(), other)
	assert_false(old.assigned_to_robot)
	var crew := GameState.staff.filter(func(s): return s.id == GameState.robot.assigned_pilots[0])[0] as StaffData
	_sm.assign_to_support(crew)
	assert_does_not_have(GameState.robot.assigned_pilots, crew.id, "Leaves the Robot")
	assert_true(_sm.assign_to_robot(crew), "And can go back")
	assert_null(SupportShip.pilot())


func test_without_a_hangar_nobody_can_take_it():
	assert_false(_sm.assign_to_support(_pilot()))


func test_a_damaged_shaft_makes_it_late_and_a_broken_one_keeps_it_home():
	var bay := _ready_base()
	bay.shaft["hp"] = bay.shaft["max_hp"] / 2
	var way: Dictionary = ScrambleTime.compute()["support"]
	assert_gt(way["late"], 5.0)
	assert_eq(ScrambleTime.compute()["pilots"].size(), 1, "The Robot does not wait for it")
	bay.shaft["hp"] = 0
	assert_string_contains(ScrambleTime.compute()["support"]["grounded"], "crollato")
	assert_true(_launch())
	assert_eq(_cm.support, {}, "It stays home")


func test_a_far_pilot_arrives_later_without_slowing_the_robot():
	_ready_base()
	var before: float = ScrambleTime.compute()["seconds"]
	SupportShip.pilot().assigned_room_id = _bm.place_room(T.ALLOGGI, Vector2i(12, 0))
	for r: RoomData in GameState.base_graph.nodes.values():
		r.powered = true
	assert_eq(ScrambleTime.compute()["seconds"], before)
	assert_gt(ScrambleTime.compute()["support"]["late"], 0.0)
	SupportShip.pilot().assigned_room_id = GameState.base_graph.nodes.values()[0].id
	assert_string_contains(ScrambleTime.compute()["support"]["grounded"], "non riesce a raggiungere", "No way there")


func test_the_wounded_pilot_stays_home():
	_ready_base()
	SupportShip.pilot().salute = 5
	assert_false(SupportShip.flies())
	assert_string_contains(SupportShip.grounded(), "non è in grado")


# --- La stiva e l'Officina ---

func test_the_hold_grows_with_the_hangar():
	var bay := _ready_base()
	assert_eq(SupportShip.hold_size(), 2)
	bay.level = 3
	assert_eq(SupportShip.hold_size(), 4)
	assert_eq(SupportShip.slots().size(), 4)


func test_the_called_weapon_needs_the_tech_and_travels_alone():
	_ready_base()
	assert_does_not_have(SupportShip.choices(0), "arma")
	GameState.techs.append("arma_chiamata")
	assert_has(SupportShip.choices(0), "arma")
	assert_true(SupportShip.choose(0, "arma"))
	assert_does_not_have(SupportShip.choices(1), "arma", "One is enough")
	assert_false(SupportShip.choose(1, "arma"))
	assert_true(SupportShip.choose(1, "refrigerante"))
	assert_false(SupportShip.choose(5, "refrigerante"), "No such place")


func test_loads_swapped_out_of_the_hold_are_kept():
	_ready_base()
	GameState.support["stock"] = { "refrigerante": 1 }
	assert_eq(SupportShip.loaded(), ["refrigerante"])
	SupportShip.choose(0, "caricatore")
	assert_eq(SupportShip.loaded(), [])
	SupportShip.choose(1, "refrigerante")
	assert_eq(SupportShip.loaded(), ["refrigerante"])


func test_two_of_the_same_need_two_in_stock():
	_ready_base()
	SupportShip.choose(0, "piastre")
	SupportShip.choose(1, "piastre")
	GameState.support["stock"] = { "piastre": 1 }
	assert_eq(SupportShip.slots().map(func(s): return s["ready"]), [true, false])
	assert_eq(SupportShip.to_make(), ["piastre"])


func test_preparing_costs_alloys_once():
	_ready_base()
	var data: Dictionary = SupportShip.LOADS["refrigerante"]
	var had: float = GameState.resources["leghe"]
	assert_false(SupportShip.prepare("refrigerante", 10)["done"])
	assert_eq(GameState.resources["leghe"], had - data["metal"])
	var end := SupportShip.prepare("refrigerante", data["work"])
	assert_true(end["done"])
	assert_eq(end["left"], 10, "The rest goes to the next one")
	assert_eq(GameState.resources["leghe"], had - data["metal"])
	assert_eq(GameState.support["stock"]["refrigerante"], 1)
	GameState.resources["leghe"] = 0
	assert_eq(SupportShip.prepare("piastre", 10)["left"], 10, "Nothing starts without alloys")


func _workshop() -> int:
	var gen := _bm.place_room(T.GENERATORE, Vector2i(0, 3))
	var shop := _bm.place_room(T.OFFICINA, Vector2i(2, 3))
	for r: RoomData in GameState.base_graph.nodes.values():
		r.powered = true
	assert_ne(gen, -1)
	StaffRules.enforced = true
	return shop


func test_who_prepares_a_load_does_not_repair():
	_ready_base()
	var shop := _workshop()
	_technicians(shop, 1)
	GameState.robot.hp = 50
	assert_eq(_rm.repair_jobs().size(), 1)
	assert_eq(_rm.load_jobs().size(), 0, "The Robot comes first")
	GameState.support["first"] = true
	assert_eq(_rm.repair_jobs().size(), 0)
	assert_eq(_rm.load_jobs().map(func(j): return j["load"]), ["refrigerante"])
	_technicians(shop, 1)
	assert_eq(_rm.load_jobs().size(), 2, "One load each")
	SupportShip.choose(1, "")
	assert_eq(_rm.load_jobs().size(), 1)
	assert_eq(_rm.repair_jobs().size(), 1, "One load to make: the other goes back to the Robot")
	StaffRules.enforced = false


func test_the_workshop_fills_the_hold_when_the_robot_is_whole():
	_ready_base()
	var shop := _workshop()
	_technicians(shop, 1)
	watch_signals(_rm)
	for i in 60:
		_rm._make_loads(_rm.load_jobs())
	StaffRules.enforced = false
	assert_signal_emit_count(_rm, "load_ready", 2)
	assert_eq(SupportShip.loaded(), ["refrigerante", "piastre"])
	assert_true(_rm.load_jobs().is_empty(), "Then it stops")


# --- La Sortita ---

func test_it_flies_behind_and_can_be_shot_down():
	_ready_base()
	GameState.support["stock"] = { "refrigerante": 1, "piastre": 1 }
	assert_true(_launch())
	assert_eq(_cm.support["loads"], ["refrigerante", "piastre"])
	var game := SortieGame.create(_cm.sortie_forces(), Vector2(620, 250), 3)
	game.on_support = _cm.hit_support
	assert_true(game.tender_flying())
	assert_gt(game.tender["pos"].y, game.ships[0]["pos"].y, "Behind the others")
	for i in 20:
		game._hurt_tender("colpo")
		game.tender["grace"] = 0.0
	assert_false(game.tender_flying())
	assert_has(game.events.map(func(e): return e[0]), "supporto_abbattuta")
	assert_eq(_cm.support["lost_loads"], ["refrigerante", "piastre"])
	assert_eq(SupportShip.loaded(), [], "The cargo is lost")
	_to_boss()
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.ROBOT, "The Robot fights on")


func test_enemies_aim_at_it_now_and_then():
	_ready_base()
	_launch()
	var forces := _cm.sortie_forces()
	forces["kind"] = "invasori"
	var danger := 0
	for game_seed in 3:
		_cm.support["hp"] = _cm.support["max_hp"]
		_cm.navicelle[0]["hp"] = _cm.navicelle[0]["max_hp"]
		var game := SortieGame.create(forces, Vector2(620, 250), game_seed)
		game.on_support = _cm.hit_support
		game.auto = true
		while game.stage != SortieGame.Stage.OVER and game.time < 60.0:
			game._tick(1.0 / 30.0)
			danger += int(game.tender_in_danger())
	assert_gt(danger, 5)


func test_a_late_ship_joins_the_sortie():
	_ready_base()
	_launch()
	_cm.support["late"] = 2.0
	var game := SortieGame.create(_cm.sortie_forces(), Vector2(620, 250), 3)
	assert_false(game.tender_flying())
	for i in 200:
		game._tick(1.0 / 60.0)
	assert_true(game.tender_flying())


func test_unused_loads_come_home():
	_ready_base()
	GameState.support["stock"] = { "refrigerante": 1, "piastre": 1 }
	_launch()
	_cm._end_combat(true)
	assert_eq(SupportShip.loaded(), ["refrigerante", "piastre"])


func test_its_pilot_shares_the_risks():
	_ready_base()
	_launch()
	_cm.hit_support(999)
	assert_eq(_cm.all_ships().size(), 2)
	var pilot := SupportShip.pilot()
	var health := pilot.salute
	(add_child_autofree(WellbeingManager.new()) as WellbeingManager).on_combat_ended(true, _cm.all_ships())
	assert_lt(pilot.salute, health)


# --- Il Boss ---

func _duel() -> BossDuel:
	_launch()
	_to_boss()
	_cm.boss["hp"] = 100000
	_cm.boss["max_hp"] = 100000
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var duel := BossDuel.new()
	duel.setup(_cm, rng)
	duel.crisis_at = -1
	return duel


func test_one_load_per_exchange_and_the_robot_still_attacks():
	_ready_base()
	GameState.support["stock"] = { "refrigerante": 1, "piastre": 1 }
	var duel := _duel()
	assert_eq(duel.loads(), ["refrigerante", "piastre"])
	assert_ne(duel.call_load("refrigerante"), "", "Already cold")
	duel.heat = 5
	GameState.robot.hp = 40
	assert_eq(duel.call_load("refrigerante"), "")
	assert_eq(duel.heat, 0)
	assert_eq(duel.stage, BossDuel.Stage.DECIDE, "The exchange has not started")
	assert_ne(duel.call_load("piastre"), "", "One at a time")
	duel._start_exchange()
	assert_eq(duel.call_load("piastre"), "")
	assert_eq(GameState.robot.hp, 40 + int(GameState.robot.max_hp * SupportShip.PLATES_HEAL))
	assert_eq(duel.loads(), [])
	assert_eq(duel.hold.map(func(s): return s["used"]), [true, true], "Every place keeps its key")
	assert_eq(SupportShip.loaded(), [], "Used up")


func test_the_magazine_readies_every_weapon():
	_ready_base()
	SupportShip.choose(0, "caricatore")
	GameState.support["stock"] = { "caricatore": 1 }
	var duel := _duel()
	assert_ne(duel.call_load("caricatore"), "", "Nothing to reload")
	duel.waits["salva_missili"] = 2
	duel.waits["lama_stellare"] = 1
	assert_eq(duel.call_load("caricatore"), "")
	assert_eq(duel.unavailable("salva_missili"), "")


func test_the_called_weapon_arrives_with_the_ship():
	_ready_base()
	GameState.techs.append("arma_chiamata")
	SupportShip.choose(0, "arma")
	GameState.support["stock"] = { "arma": 1 }
	var duel := _duel()
	assert_does_not_have(duel.moves(), "arma_a_chiamata", "Not before it is called")
	assert_eq(duel.call_load("arma"), "")
	assert_eq(duel.command, "arma_a_chiamata")
	assert_has(duel.moves(), "arma_a_chiamata")
	assert_gt(duel.forecast("arma_a_chiamata"), duel.forecast("maglio_perforante"))
	_cm.robot_strike("arma_a_chiamata")
	assert_false(_cm.weapon_ready, "Once")


func test_without_the_ship_there_are_no_loads():
	_ready_base()
	GameState.support["stock"] = { "refrigerante": 1 }
	_launch()
	_cm.hit_support(999)
	_to_boss()
	assert_eq(_cm.call_load("refrigerante"), {})


func test_quick_fights_use_the_loads_when_needed():
	_ready_base()
	GameState.support["stock"] = { "refrigerante": 1, "piastre": 1 }
	var duel := _duel()
	duel.auto = true
	assert_eq(duel.useful_load(), "")
	GameState.robot.hp = int(GameState.robot.max_hp * 0.3)
	assert_eq(duel.useful_load(), "piastre")
	duel._auto_loads()
	assert_eq(duel.called, "piastre")
	duel._start_exchange()
	duel.exchange = 4
	assert_eq(duel._auto_loads(), BossDuel.AUTO_LOAD_POWER, "In a long fight the coolant lets the Robot push")
	assert_eq(duel.loads(), [])


# --- Il Modulare ---

func test_near_and_far():
	_ready_base(MODULARE)
	GameState.home_region = "asia"
	assert_false(SupportShip.is_far(), "No attack")
	for where in [["asia", false], ["giappone", false], ["medio_oriente", false], ["europa", true], ["sud_america", true]]:
		GameState.attack = { "targets": [where[0]], "countdown": 10, "defending": "" }
		assert_eq(SupportShip.is_far(), where[1], where[0])
	for a in WorldData.NEAR:
		for b in WorldData.NEAR[a]:
			assert_has(WorldData.NEAR[b], a, "Neighbours are mutual")


func test_the_game_suggests_the_launcher_for_the_place():
	var bay := _ready_base(MODULARE)
	_technicians(LaunchBays.ship_hangars()[0].id)
	GameState.home_region = "asia"
	GameState.attack = { "targets": ["asia"], "countdown": 10, "defending": "asia" }
	assert_eq(SupportShip.launcher(), SupportShip.CATAPULT)
	assert_false(SupportShip.flies(), "With the catapult it stays home")
	GameState.attack["defending"] = "europa"
	assert_eq(SupportShip.launcher(), SupportShip.SHIP)
	assert_true(SupportShip.flies())
	GameState.support["launcher"] = SupportShip.CATAPULT
	assert_eq(SupportShip.launcher(), SupportShip.CATAPULT, "The player decides")
	GameState.support["launcher"] = SupportShip.SHIP
	bay.shaft["hp"] = 0
	assert_eq(SupportShip.launcher(), SupportShip.CATAPULT, "If it cannot leave, the catapult covers")


func test_the_ship_replaces_the_technicians():
	_ready_base(MODULARE)
	assert_eq(SupportShip.launcher(), SupportShip.SHIP, "Nobody at the catapult")
	assert_true(_launch())
	assert_eq(_cm.launcher, SupportShip.SHIP)
	_ready_base(MODULARE, false)
	assert_false(_launch(), "Without the ship they are needed")


func test_technicians_in_the_support_hangar_do_not_man_the_catapult():
	var bay := _ready_base(MODULARE)
	_technicians(bay.id)
	assert_false(SupportShip.has_catapult())
	assert_eq(CombatManager.count_launch_technicians(), 0)


func test_shot_down_the_catapult_takes_over():
	_ready_base(MODULARE)
	_technicians(LaunchBays.ship_hangars()[0].id)
	GameState.support["launcher"] = SupportShip.SHIP
	_launch()
	_cm.hit_support(999)
	assert_eq(_cm.launcher, SupportShip.CATAPULT)
	assert_eq(_cm.pieces_sunk, 4)
	_to_boss()
	assert_eq(_cm.docking["lost_pieces"], 6, "The four on board, and the two the catapult misses")


func test_shot_down_without_technicians_the_robot_has_no_limbs():
	_ready_base(MODULARE)
	_launch()
	_cm.hit_support(999)
	assert_eq(_cm.launcher, "")
	_to_boss()
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.ROBOT)
	assert_almost_eq(_cm.docking["attacco"], 1.0 - CombatManager.DOCKING_SPAN, 0.001)
	assert_string_contains(_cm.docking_text(), "Senza braccia")


func test_launch_from_the_ship_is_easier_and_gives_a_second_chance():
	var rng := RandomNumberGenerator.new()
	var ship := BuildUpGame.new()
	ship.setup_ship(null, rng)
	var near := BuildUpGame.new()
	near.setup([], rng)
	var far := BuildUpGame.new()
	far.setup([], rng, true)
	assert_gt(ship.preview_seconds, near.preview_seconds)
	assert_lt(far.preview_seconds, near.preview_seconds)
	assert_lt(far.hit_radius, near.hit_radius)
	assert_gt(far.robot_pos().x, 0.5, "Far away")
	ship._resolve(false, "")
	assert_eq(ship.piece, 0, "Caught, same piece again")
	assert_eq(ship.missed, 0)
	ship._resolve(false, "")
	assert_eq(ship.missed, 1, "Only once")
	assert_eq(ship.piece, 1)


func test_every_launch_can_be_won():
	for kind in 3:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9 + kind
		var g := BuildUpGame.new()
		if kind == 0:
			g.setup_ship(null, rng)
		else:
			g.setup([], rng, kind == 2)
		while not g.finished:
			var best := Vector2(0.8, 0.7)
			var closest := 9.0
			for a in range(-30, 88, 3):
				for power in range(3, 21):
					var pos := g.launcher
					var vel := BuildUpGame.launch_velocity(deg_to_rad(a), power / 20.0)
					var now := g.time
					for k in 45:
						vel += Vector2(0, BuildUpGame.GRAVITY) * 0.04
						pos += vel * 0.04
						g.time += 0.04
						if pos.distance_to(g.robot_pos()) < closest:
							closest = pos.distance_to(g.robot_pos())
							best = Vector2(deg_to_rad(a), power / 20.0)
					g.time = now
			g.launch(best.x, best.y)
			while not g.projectile.is_empty():
				g.step(1.0 / 60.0)
		assert_eq(g.result()["lost_pieces"], 0, "Launcher %d" % kind)


# --- Salvataggi ---

func test_save_and_load():
	var bay := _ready_base()
	bay.level = 2
	GameState.techs.append("arma_chiamata")
	SupportShip.choose(0, "arma")
	SupportShip.choose(2, "caricatore")
	GameState.support["stock"] = { "arma": 1 }
	GameState.support["work"] = { "caricatore": 12 }
	GameState.support["first"] = true
	var pilot: int = GameState.support["pilot"]
	var save: SaveManager = add_child_autofree(SaveManager.new())
	var data: Dictionary = JSON.parse_string(JSON.stringify(save.serialize_state()))
	GameState.support = SupportShip.blank()
	assert_true(save.deserialize_state(data))
	assert_eq(GameState.support["pilot"], pilot)
	assert_eq(SupportShip.loaded(), ["arma"])
	assert_eq(GameState.support["work"], { "caricatore": 12 })
	assert_eq(typeof(GameState.support["work"]["caricatore"]), TYPE_INT)
	assert_true(GameState.support["first"])
	assert_true(SupportShip.flies())


func test_who_had_the_called_weapon_gets_the_hangar():
	_ready_base(TITANO, false)
	GameState.techs.append("arma_chiamata")
	var save: SaveManager = add_child_autofree(SaveManager.new())
	var data: Dictionary = JSON.parse_string(JSON.stringify(save.serialize_state()))
	data.erase("support")
	var metal: float = GameState.resources["leghe"]
	assert_true(save.deserialize_state(data))
	assert_not_null(SupportShip.hangar())
	assert_eq(float(GameState.resources["leghe"]), metal, "For free")
	data["techs"] = []
	assert_true(save.deserialize_state(data))
	assert_null(SupportShip.hangar(), "Only for them")


# --- La vista ---

func _view() -> Control:
	var view: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(view)
	view.resource_manager.set_process(false)
	view.damage_manager.set_process(false)
	for r: RoomData in GameState.base_graph.nodes.values():
		r.powered = true
	return view


func test_the_robot_panel_shows_the_ship():
	_ready_base()
	GameState.support["stock"] = { "refrigerante": 1 }
	var box: SupportBox = _view().robot_panel.support_box
	box.refresh()
	assert_true(box.visible)
	assert_string_contains(box.status.text, SupportShip.pilot().name)
	assert_eq(box._rows.size(), 2)
	assert_string_contains(box._rows[0]["state"].text, "pronto")
	assert_false(box.launchers.visible, "Only the Modular robot has a choice")
	SupportShip.hangar().level = 2
	box.refresh()
	assert_eq(box._rows.size(), 3)


func test_the_panel_explains_what_is_missing():
	_ready_base(TITANO, false)
	var view := _view()
	var box: SupportBox = view.robot_panel.support_box
	assert_string_contains(box.status.text, "Hangar Supporto")
	_bm.place_room(T.HANGAR_SUPPORTO, Vector2i(10, 0))
	box.refresh()
	assert_string_contains(box.status.text, "Pilota")
	assert_true(box.candidates.visible)
	var extra := _pilot()
	box.refresh()
	box.candidates.get_child(0).pressed.emit()
	assert_eq(SupportShip.pilot(), extra, "One click and it is his")


## Fino al 2026-12-30, morti o tolti tutti i Piloti del Robot, il riquadro andava in errore.
func test_the_panel_works_when_the_robot_has_no_pilots():
	_ready_base()
	for s in GameState.staff.filter(func(s): return s.id in GameState.robot.assigned_pilots):
		StoryManager.bury(s)
	assert_eq(ScrambleTime.compute()["support"]["grounded"], "")
	var panel: Control = add_child_autofree(load("res://scenes/ui/robot_panel.tscn").instantiate())
	assert_string_contains(panel.support_box.status.text, SupportShip.pilot().name)


func test_the_modular_chooses_in_the_panel():
	_ready_base(MODULARE)
	_technicians(LaunchBays.ship_hangars()[0].id)
	GameState.home_region = "asia"
	GameState.attack = { "targets": ["europa"], "countdown": 10, "defending": "europa" }
	var box: SupportBox = _view().robot_panel.support_box
	box.refresh()
	assert_true(box.launchers.visible)
	assert_true(box.launchers.get_node(SupportShip.SHIP).button_pressed, "Suggested for a far attack")
	assert_string_contains(box.launch_note.text, "lontano")
	box.launchers.get_node(SupportShip.CATAPULT).pressed.emit()
	assert_eq(SupportShip.launcher(), SupportShip.CATAPULT)


func test_a_whole_fight_with_the_ship():
	_ready_base()
	GameState.support["stock"] = { "refrigerante": 1, "piastre": 1 }
	GameState.stats["victories"] = 6
	var view := _view()
	WorldManager.start_attack([GameState.home_region])
	view._on_launch()
	assert_not_null(view._combat_view)
	var cm: CombatManager = view.combat_manager
	assert_true(cm.support_flying())
	await wait_seconds(0.4)
	for e in cm.enemies:
		e["hp"] = 0
	cm._end_sortie()
	cm.finish_docking(CombatManager.auto_docking_result())
	await wait_seconds(0.3)
	var phase: Control = view._combat_view
	assert_eq(phase.duel.hold.size(), 2)
	cm.hit_support(999)
	cm._end_combat(true)
	assert_true(GameState.event_log.any(func(e): return "Navicella di supporto abbattuta" in e["text"]))
	assert_eq(GameState.support["launcher"], "")


func test_calling_a_load_from_the_console():
	_ready_base()
	GameState.support["stock"] = { "refrigerante": 1, "piastre": 1 }
	GameState.robot.hp = 60
	_launch()
	_to_boss()
	var phase: Control = load("res://scenes/combat/combat_phase_robot.tscn").instantiate()
	add_child_autofree(phase)
	phase.set_combat_manager(_cm)
	phase.briefing.visible = false
	phase._refresh()
	var console: DuelConsole = phase.console
	assert_true(console.loads.visible)
	assert_eq(console.loads.get_child_count(), 2)
	assert_true(console.loads.get_child(0).disabled, "Already cold")
	var before: int = GameState.robot.hp
	assert_true(phase._press(KEY_W), "The second place in the hold")
	assert_gt(GameState.robot.hp, before)
	phase._refresh()
	assert_true(console.loads.get_child(1).disabled)
	await wait_seconds(0.4)
	assert_eq(phase.duel.stage, BossDuel.Stage.DECIDE)
