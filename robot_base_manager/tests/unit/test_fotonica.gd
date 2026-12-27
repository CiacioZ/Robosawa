# test_fotonica.gd - Unit test della Tesi Fotonica (GDD §1.1) e degli Accumulatori
# Ciclo giorno/notte (Generatori al 200% / 0%), Accumulatori che si caricano con
# l'eccesso e alimentano la rete quando i Generatori non bastano.
extends GutTest

var _pm: PowerManager
var _bm: BaseManager
var _rm: ResourceManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.FOTONICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_rm = ResourceManager.new()
	add_child_autofree(_rm)
	_pm = PowerManager.new()
	_pm.set_resource_manager(_rm)
	add_child_autofree(_pm)


func _night() -> void:
	GameState.day_cycle = GameData.DAY_CYCLES


func _day() -> void:
	GameState.day_cycle = 0


## Generatore → Accumulatore → Laboratorio (3 kW) → Hangar (5 kW): carico 8 kW.
func _base() -> Dictionary:
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var bat := _bm.build_room(RoomData.RoomType.ACCUMULATORE, Vector2i.ZERO, gen)
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, bat)
	var hangar := _bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO, lab)
	return { "gen": gen, "bat": bat, "lab": lab, "hangar": hangar }


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


# --- Orologio ---

func test_day_night_clock():
	_day()
	assert_true(GameState.is_daytime())
	assert_eq(GameState.cycles_to_dawn_or_dusk(), GameData.DAY_CYCLES)
	GameState.day_cycle = GameData.DAY_CYCLES - 1
	assert_true(GameState.is_daytime())
	assert_eq(GameState.cycles_to_dawn_or_dusk(), 1, "Sunset next cycle")
	_night()
	assert_false(GameState.is_daytime())
	assert_eq(GameState.cycles_to_dawn_or_dusk(), GameData.NIGHT_CYCLES)
	GameState.day_cycle = GameData.DAY_CYCLES + GameData.NIGHT_CYCLES
	assert_true(GameState.is_daytime(), "A new day begins")


func test_clock_advances_every_cycle():
	_day()
	_rm._process(ResourceManager.BASE_PRODUCTION_INTERVAL)
	assert_eq(GameState.day_cycle, 1)


# --- Produzione ---

func test_generators_double_by_day_and_stop_at_night():
	var ids := _base()
	_day()
	assert_almost_eq(_pm.get_generator_capacity(_room(ids["gen"])), 24.0, 0.001)
	_night()
	assert_almost_eq(_pm.get_generator_capacity(_room(ids["gen"])), 0.0, 0.001)
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	assert_almost_eq(_pm.get_generator_capacity(_room(ids["gen"])), 15.0, 0.001, "Other theses ignore the night")


func test_space_station_bonus_on_top():
	var ids := _base()
	_day()
	GameState.base_type = GameData.BaseType.STAZIONE_SPAZIALE
	assert_almost_eq(_pm.get_generator_capacity(_room(ids["gen"])), 24.0 * 1.2, 0.001)


# --- Accumulatori ---

func test_battery_charges_with_daytime_surplus():
	var ids := _base()
	_day()
	var report := _pm.update_grid()
	assert_eq(_room(ids["bat"]).battery_charge, 0.0, "Energy moves only on a production cycle")
	assert_almost_eq(report["battery_flow"], PowerManager.BATTERY_RATE_PER_LEVEL, 0.001,
		"24 - 8 = 16 kW surplus, limited by the charge rate")
	_pm.update_grid(true)
	assert_almost_eq(_room(ids["bat"]).battery_charge, PowerManager.BATTERY_RATE_PER_LEVEL, 0.001)
	_room(ids["bat"]).battery_charge = PowerManager.BATTERY_STORAGE_PER_LEVEL - 1.0
	_pm.update_grid(true)
	assert_almost_eq(_room(ids["bat"]).battery_charge, PowerManager.BATTERY_STORAGE_PER_LEVEL, 0.001, "Capped at storage")


func test_battery_powers_the_base_at_night():
	var ids := _base()
	_night()
	_room(ids["bat"]).battery_charge = 20.0
	# 8 kW di carico, l'Accumulatore Lv1 eroga al massimo 6 kW: salta la stanza più lontana
	var report := _pm.update_grid(true)
	assert_eq(report["blackout"], [ids["hangar"]], "Battery rate too low for everything")
	assert_true(_room(ids["lab"]).powered, "Lab runs on the battery")
	assert_almost_eq(_room(ids["bat"]).battery_charge, 20.0 - 3.0, 0.001, "Only the served load drains it")
	assert_almost_eq(report["battery_flow"], -3.0, 0.001)

	# Accumulatore Lv2: 12 kW di potenza, tutta la base resta accesa
	_room(ids["bat"]).level = 2
	report = _pm.update_grid(true)
	assert_true(report["blackout"].is_empty())
	assert_almost_eq(_room(ids["bat"]).battery_charge, 17.0 - 8.0, 0.001)


func test_empty_battery_means_night_blackout():
	var ids := _base()
	_night()
	var report := _pm.update_grid(true)
	assert_eq(report["blackout"].size(), 2, "No sun, no charge: everything goes dark")
	assert_true(_room(ids["bat"]).powered, "The accumulator itself is part of the grid")


func test_switched_off_battery_does_nothing():
	var ids := _base()
	_night()
	_room(ids["bat"]).battery_charge = 50.0
	_bm.set_room_active(ids["bat"], false)
	_pm.update_grid(true)
	assert_eq(_room(ids["bat"]).battery_charge, 50.0)
	assert_false(_room(ids["lab"]).powered)


# --- Partenza e tutorial ---

func test_fotonica_starts_with_metal_for_a_battery():
	var base_metal := GameState.starting_metal(GameState.robot)
	assert_eq(GameState.starting_metal(GameState.robot, GameData.EnergyType.FOTONICA),
		base_metal + RoomData.BASE_COSTS[RoomData.RoomType.ACCUMULATORE])
	GameState.start_new_game("Test", GameData.EnergyType.FOTONICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, true)
	assert_eq(GameState.resources["leghe"], base_metal + RoomData.BASE_COSTS[RoomData.RoomType.ACCUMULATORE])


func test_tutorial_asks_fotonica_for_a_battery():
	var sm := StaffManager.new()
	add_child_autofree(sm)
	var tm := TutorialManager.new()
	tm.set_staff_manager(sm)
	add_child_autofree(tm)
	GameState.tutorial_completed = false
	tm.start()
	# Base minima senza Accumulatore, Robot pronto
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	for type in [RoomData.RoomType.LABORATORIO, RoomData.RoomType.FONDERIA, RoomData.RoomType.HANGAR, RoomData.RoomType.GENERATORE]:
		_bm.build_room(type, Vector2i.ZERO, gen)
	for i in range(2):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, gen)
	for i in range(3):
		sm.assign_to_robot(sm.recruit("PILOTA"))
	assert_eq(tm.current_step, TutorialManager.TutorialStep.BUILD_THESIS_ROOM)
	assert_string_contains(tm.get_current_instruction(), "Accumulatore")
	_bm.build_room(RoomData.RoomType.ACCUMULATORE, Vector2i.ZERO, gen)
	assert_eq(tm.current_step, TutorialManager.TutorialStep.ECONOMY, "Only the explanations are left")
