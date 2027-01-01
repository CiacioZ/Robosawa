# test_robot_repair.gd - Danni del Robot e riparazione in Officina (GDD §2.1, §3.3)
# Gli HP persi in combattimento restano dopo lo scontro; l'Officina ripara il Robot
# consumando Leghe e non produce niente (le Leghe le fa la Fonderia); un Robot
# danneggiato parte con gli HP che ha.
extends GutTest

var _bm: BaseManager
var _sm: StaffManager
var _rm: ResourceManager
var _cm: CombatManager
var _workshop: int
var _foundry: int


func before_each():
	_start(GameData.EnergyType.NUCLEARE)


func _start(thesis: int) -> void:
	GameState.start_new_game("Test", thesis, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	GameState.next_enemy = {}
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_rm = ResourceManager.new()
	add_child_autofree(_rm)
	_rm.set_process(false)
	_cm = CombatManager.new()
	add_child_autofree(_cm)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	_workshop = _bm.build_room(RoomData.RoomType.OFFICINA, Vector2i.ZERO, gen)
	_foundry = _bm.build_room(RoomData.RoomType.FONDERIA, Vector2i.ZERO, gen)
	var hangar := _bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO, gen)
	for i in 2:
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, hangar)
	for i in 3:
		var p := _sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		_sm.assign_to_robot(p)


func _robot() -> RobotData:
	return GameState.robot


# --- I danni restano ---

func test_damage_stays_after_a_victory():
	assert_true(_cm.start_combat())
	_cm._transition_to_robot()
	_robot().hp = 40
	_cm._end_combat(true)
	assert_eq(_robot().hp, 40, "No free repair when the Robot comes home")
	assert_true(_robot().is_damaged())
	assert_almost_eq(_robot().integrity(), 0.4, 0.001)


func test_a_destroyed_robot_comes_back_as_a_wreck():
	assert_true(_cm.start_combat())
	_cm._transition_to_robot()
	_robot().hp = 0
	_cm._end_combat(false)
	assert_eq(_robot().hp, int(_robot().max_hp * RobotData.WRECK_RATIO))


func test_defeat_in_the_sortie_damages_the_robot():
	assert_true(_cm.start_combat())
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.SHOOTER)
	_cm._end_combat(false)
	assert_eq(_robot().hp, _robot().max_hp - int(_robot().max_hp * CombatManager.SORTIE_DEFEAT_DAMAGE))


func test_damaged_robot_fights_with_the_hp_it_has():
	_robot().hp = 60
	assert_true(_cm.start_combat(), "A damaged Robot can still launch")
	_cm._transition_to_robot()
	assert_eq(_robot().hp, 60, "All ships back: the HP it left with")
	_cm._end_combat(true)
	assert_true(_cm.start_combat())
	_cm.navicelle[0]["hp"] = 0
	_cm._transition_to_robot()
	assert_eq(_robot().hp, 40, "A lost ship still costs a third")


# --- Officina ---

func test_workshop_repairs_and_foundry_keeps_producing():
	_robot().hp = _robot().max_hp - 50
	var rate := _rm.repair_rate(_workshop)
	assert_almost_eq(rate, ResourceManager.mending(1), 0.001)
	var hours := ceili(3.0 / rate)
	var metal: float = GameState.resources["leghe"]
	var produced: float = _rm.calculate_room_production(_foundry)["leghe"]
	var mended := 0
	for hour in hours:
		_rm._produce_all_rooms()
		mended += _rm.last_repair["hp"]
	assert_eq(mended, int(hours * rate), "Slow work: the halves of HP are kept for the next hour")
	assert_eq(_robot().hp, _robot().max_hp - 50 + mended)
	assert_almost_eq(float(GameState.resources["leghe"]), metal - mended * ResourceManager.REPAIR_METAL_PER_HP + hours * produced, 0.01,
		"Alloys spent on the repair, while the Foundry keeps producing")


func test_a_bad_fight_leaves_its_marks():
	_robot().hp = int(_robot().max_hp * 0.2)
	GameState.attack_timer = WorldManager.ATTACK_INTERVAL
	var ready := _rm.repaired_by_next_attack()
	assert_between(ready, 0.25, 0.75, "A small Workshop does not make it in time")
	GameState.base_graph.nodes[_workshop].level = 4
	assert_gt(_rm.repaired_by_next_attack(), ready + 0.03, "A better one gets a little closer")
	GameState.resources["leghe"] = 10
	assert_almost_eq(_rm.repaired_by_next_attack(), 0.2 + 10.0 / ResourceManager.REPAIR_METAL_PER_HP / _robot().max_hp, 0.011, "But not without Alloys")
	_robot().hp = _robot().max_hp
	assert_eq(_rm.repaired_by_next_attack(), 1.0)


func test_a_bigger_robot_takes_the_same_time():
	var small := _rm.repair_rate(_workshop) / _robot().max_hp
	_robot().max_hp = 200
	assert_almost_eq(_rm.repair_rate(_workshop) / 200.0, small, 0.0001)


func test_a_wreck_gets_going_twice_as_fast():
	_robot().hp = 60
	var fine := _rm.repair_rate(_workshop)
	_robot().hp = 49
	assert_almost_eq(_rm.repair_rate(_workshop), fine * ResourceManager.REPAIR_ROUGH_PACE, 0.001, "Whole pieces are swapped, then comes the fine work")
	_robot().hp = 25
	GameState.attack_timer = 60
	var left := 60.0 - 25.0 / (fine * ResourceManager.REPAIR_ROUGH_PACE)
	assert_almost_eq(_rm.repaired_by_next_attack(), (50.0 + left * fine) / 100.0, 0.02, "The forecast knows it")


func test_the_forecast_counts_the_shifts():
	StaffRules.enforced = true
	Schedule.enforced = true
	var gen := _sm.recruit("MANUTENTORE_BASE")
	_sm.assign_to_room(gen, 0)
	var tech := _sm.recruit("TECNICO_HANGAR")
	tech.stats["meccanica"] = 5
	_sm.assign_to_room(tech, _workshop)
	tech.night_shift = false
	_robot().hp = 55
	GameState.attack_timer = 48
	GameState.day_cycle = 15
	tech.on_break = ShiftManager.Break.RIPOSO
	assert_true(_rm.repair_workshops().is_empty(), "Nobody on duty at night")
	var one := _rm.repaired_by_next_attack()
	assert_gt(one, 0.6, "But tomorrow he goes on")
	var second := _sm.recruit("TECNICO_HANGAR")
	second.stats["meccanica"] = 5
	_sm.assign_to_room(second, _workshop)
	second.night_shift = true
	assert_almost_eq(_rm.repaired_by_next_attack() - 0.55, 2.0 * (one - 0.55), 0.01, "Two shifts, twice the work")
	StaffRules.enforced = false
	Schedule.enforced = false


func test_workshop_produces_nothing():
	assert_true(_rm.calculate_room_production(_workshop).is_empty())
	assert_true(_rm.get_room_consumption(_workshop).is_empty())
	GameState.base_graph.nodes[_foundry].is_active = false
	var metal: float = GameState.resources["leghe"]
	_rm._produce_all_rooms()
	assert_eq(float(GameState.resources["leghe"]), metal, "Robot intact: the workshop has nothing to do")


func test_foundry_turns_energy_into_alloys():
	GameState.base_graph.nodes[_workshop].is_active = false
	assert_eq(_rm.get_room_consumption(_foundry), { "energia": ResourceManager.FONDERIA_ENERGY_PER_LEVEL })
	assert_almost_eq(_rm._get_base_production(GameState.base_graph.nodes[_foundry]), ResourceManager.FONDERIA_METAL_PER_LEVEL, 0.001)
	var metal: float = GameState.resources["leghe"]
	_rm._produce_all_rooms()
	assert_gt(float(GameState.resources["leghe"]), metal)


func test_higher_level_repairs_faster():
	var slow := _rm.repair_rate(_workshop)
	GameState.base_graph.nodes[_workshop].level = 3
	assert_almost_eq(_rm.repair_rate(_workshop), slow * (1.0 + 2 * ResourceManager.REPAIR_LEVEL_GAIN), 0.001, "A little faster at every level")
	assert_almost_eq(_rm.workshop_crew()[0]["rate"], 3 * ResourceManager.REPAIR_HP_PER_LEVEL, 0.001, "The other jobs go three times as fast")


func test_hangar_technicians_speed_up_the_repair():
	var base := _rm.repair_rate(_workshop)
	var tech := _sm.recruit("TECNICO_HANGAR")
	tech.stats["meccanica"] = 5
	assert_true(_sm.assign_to_room(tech, _workshop), "Hangar technicians can work in the workshop")
	assert_almost_eq(_rm.repair_crew_bonus(_workshop), 0.5, 0.001)
	assert_almost_eq(_rm.repair_rate(_workshop), base * 1.25 * tech.get_work_efficiency(), 0.001, "On the Robot half as much as in the other jobs")
	assert_almost_eq(_rm.workshop_crew()[0]["rate"], ResourceManager.REPAIR_HP_PER_LEVEL * 1.5 * tech.get_work_efficiency(), 0.001)
	_robot().hp = 50
	for hour in 10:
		_rm._produce_all_rooms()
	assert_eq(_robot().hp, 50 + int(10 * _rm.repair_rate(_workshop)))
	tech.stats["meccanica"] = 10
	assert_almost_eq(_rm.repair_crew_bonus(_workshop), 1.0, 0.001, "Twice as fast with a master mechanic")


func test_tired_technician_repairs_slower():
	var tech := _sm.recruit("TECNICO_HANGAR")
	tech.stats["meccanica"] = 5
	_sm.assign_to_room(tech, _workshop)
	var rested := _rm.repair_rate(_workshop)
	tech.stanchezza = 100
	assert_lt(_rm.repair_rate(_workshop), rested)


func test_technician_in_the_workshop_is_not_launch_crew():
	var hangar: int = GameState.base_graph.nodes.keys().filter(
		func(id): return GameState.base_graph.nodes[id].type == RoomData.RoomType.HANGAR)[0]
	var tech := _sm.recruit("TECNICO_HANGAR")
	_sm.assign_to_room(tech, hangar)
	assert_eq(CombatManager.count_launch_technicians(), 1)
	_sm.assign_to_room(tech, _workshop)
	assert_eq(CombatManager.count_launch_technicians(), 0, "Repairing or launching: not both")
	assert_false(_sm.assign_to_room(tech, _foundry), "Not in the foundry")


func test_other_roles_give_no_repair_bonus():
	var pilot: StaffData = GameState.staff[0]
	_sm.assign_to_room(pilot, _workshop)
	assert_eq(_rm.repair_crew_bonus(_workshop), 0.0)


func test_repair_stops_at_full_hp():
	_robot().hp = _robot().max_hp - 1
	GameState.base_graph.nodes[_foundry].is_active = false
	var metal: float = GameState.resources["leghe"]
	for hour in 5:
		_rm._produce_all_rooms()
	assert_eq(_robot().hp, _robot().max_hp)
	assert_almost_eq(float(GameState.resources["leghe"]), metal - ResourceManager.REPAIR_METAL_PER_HP, 0.001)
	metal = GameState.resources["leghe"]
	_rm._produce_all_rooms()
	assert_eq(float(GameState.resources["leghe"]), metal, "Nothing left to repair, nothing spent")
	assert_eq(_rm.last_repair["hp"], 0)


func test_no_repair_without_alloys():
	_robot().hp = 50
	GameState.base_graph.nodes[_foundry].is_active = false
	GameState.resources["leghe"] = 0
	_rm._produce_all_rooms()
	assert_eq(_robot().hp, 50)


func test_no_repair_without_a_working_workshop():
	_robot().hp = 50
	GameState.base_graph.nodes[_workshop].is_active = false
	assert_true(_rm.repair_workshops().is_empty())
	_rm._produce_all_rooms()
	assert_eq(_robot().hp, 50)
	GameState.base_graph.nodes[_workshop].is_active = true
	assert_eq(_rm.repair_workshops(), [_workshop] as Array[int])


func test_no_repair_while_the_robot_is_away():
	_robot().hp = 50
	_rm.robot_away = true
	_rm._produce_all_rooms()
	assert_eq(_robot().hp, 50)


func test_xenobiologia_regenerates_for_free():
	_start(GameData.EnergyType.XENOBIOLOGIA)
	GameState.base_graph.nodes[_workshop].is_active = false
	GameState.base_graph.nodes[_foundry].is_active = false
	_robot().hp = 50
	var metal: float = GameState.resources["leghe"]
	for hour in 6:
		_rm._produce_all_rooms()
	assert_eq(_robot().hp, 50 + int(6 * ResourceManager.XENO_HANGAR_REGEN), "Slow but free, even without a workshop")
	assert_eq(float(GameState.resources["leghe"]), metal)


func test_other_theses_do_not_regenerate():
	GameState.base_graph.nodes[_workshop].is_active = false
	_robot().hp = 50
	_rm._produce_all_rooms()
	assert_eq(_robot().hp, 50)


# --- Interfaccia ---

func test_view_reports_damage_and_the_finished_repair():
	var view: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(view)
	view.resource_manager.set_process(false)
	_robot().hp = _robot().max_hp - 2
	GameState.resources_changed.emit()
	assert_string_contains(view.robot_panel.stats_label.text, "Danneggiato (98%)")
	assert_string_contains(view.robot_panel.stats_label.text, "HP al minuto, gliene mancano 2 (1⚙️)")
	assert_string_contains(view._robot_damage_text(), "farà in tempo")
	view._on_work_cycle()
	for hour in 10:
		view.resource_manager._produce_all_rooms()
	assert_eq(_robot().hp, _robot().max_hp)
	view._on_work_cycle()
	assert_true(GameState.event_log.any(func(e): return "Robot riparato" in e["text"]))
	assert_eq(view.robot_panel.stats_label.text.find("Danneggiato"), -1)


func test_view_asks_for_a_workshop():
	var view: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(view)
	view.resource_manager.set_process(false)
	GameState.base_graph.nodes[_workshop].is_active = false
	_robot().hp = 50
	GameState.resources_changed.emit()
	assert_string_contains(view.robot_panel.stats_label.text, "l'Officina è spenta")
	assert_string_contains(view._robot_damage_text(), "l'Officina è spenta")
	GameState.base_graph.nodes.erase(_workshop)
	assert_string_contains(view._robot_damage_text(), "serve un'Officina")


func test_damage_survives_save_and_load():
	_robot().hp = 37
	var sm := SaveManager.new()
	add_child_autofree(sm)
	var path := "user://test_repair_save.json"
	assert_eq(sm.save_game(path), OK)
	_robot().hp = _robot().max_hp
	assert_eq(sm.load_game(path), OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_eq(_robot().hp, 37)
