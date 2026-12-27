# test_xeno.gd - Unit test della Tesi Xeno-Biologia (GDD §1.1)
# Generatori da nutrire con la Biomassa prodotta dalle Serre, infestazioni di
# parassiti (comparsa, effetti, diffusione, bonifica), partenza e tutorial.
extends GutTest

var _xm: XenoManager
var _bm: BaseManager
var _pm: PowerManager
var _rm: ResourceManager
var _sm: StaffManager

## Estrazioni che non provocano mai diffusione né nuove infestazioni.
const SAFE := [0.999, 0.999, 0.999, 0.999, 0.999, 0.999, 0.999, 0.999]


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_rm = ResourceManager.new()
	add_child_autofree(_rm)
	_pm = PowerManager.new()
	_pm.set_resource_manager(_rm)
	add_child_autofree(_pm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_xm = XenoManager.new()
	add_child_autofree(_xm)


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


func _safe() -> Array:
	return SAFE.duplicate()


# --- Biomassa ---

func test_starting_biomass():
	assert_eq(GameState.biomassa, XenoManager.STARTING_BIOMASS)
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	assert_eq(GameState.biomassa, 0, "Only Xeno-Bio has biomass")


func test_generators_eat_and_greenhouses_grow():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	_room(gen).level = 2
	var report := _xm.on_cycle(_safe())
	assert_eq(report["consumed"], 2)
	assert_eq(GameState.biomassa, XenoManager.STARTING_BIOMASS - 2)
	assert_true(_room(gen).fed)

	var serra := _bm.build_room(RoomData.RoomType.SERRA, Vector2i.ZERO, gen)
	report = _xm.on_cycle(_safe())
	assert_eq(report["produced"], XenoManager.GREENHOUSE_PER_LEVEL)
	assert_eq(GameState.biomassa, XenoManager.STARTING_BIOMASS - 2 + 3 - 2)
	_room(serra).powered = false
	assert_eq(XenoManager.get_production(), XenoManager.DARK_PER_LEVEL, "Dark greenhouse grows slowly")
	_room(serra).is_active = false
	assert_eq(XenoManager.get_production(), 0, "Switched off it does not")


func test_a_starved_base_recovers_on_its_own():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var serra := _bm.build_room(RoomData.RoomType.SERRA, Vector2i.ZERO, gen)
	GameState.biomassa = 0
	_room(gen).fed = false
	_room(serra).powered = false
	var fed := 0
	for i in 4:
		_xm.on_cycle(_safe())
		fed += 1 if _room(gen).fed else 0
	assert_gt(fed, 0, "No dead end: a starving base with a greenhouse starts again")


func test_starving_generator_stops():
	var a := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var b := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO, a)
	GameState.biomassa = 1
	var report := _xm.on_cycle(_safe())
	assert_true(_room(a).fed, "First built eats first")
	assert_false(_room(b).fed)
	assert_eq(report["starving"].size(), 1)
	assert_eq(_pm.get_generator_capacity(_room(b)), 0.0, "No food, no power")
	assert_almost_eq(_pm.get_generator_capacity(_room(a)), 12.0, 0.001)
	assert_false(_rm.calculate_room_production(b)["energia"] > 0.0, "No food, no energy")


func test_feeding_is_xeno_only():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	_room(gen).fed = false
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	assert_almost_eq(XenoManager.generator_multiplier(_room(gen)), 1.0, 0.001)
	assert_eq(_xm.on_cycle([0.0, 0.0])["consumed"], 0)


# --- Infestazioni ---

func test_infestation_chance_grows_with_biomass():
	GameState.biomassa = XenoManager.INFESTATION_THRESHOLD
	assert_eq(XenoManager.infestation_chance(), 0.0)
	GameState.biomassa = 100
	assert_almost_eq(XenoManager.infestation_chance(), 0.05, 0.001)
	GameState.biomassa = 150
	assert_almost_eq(XenoManager.infestation_chance(), 0.1, 0.001)


func test_new_infestation_starts_in_a_greenhouse():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var serra := _bm.build_room(RoomData.RoomType.SERRA, Vector2i.ZERO, gen)
	GameState.biomassa = 200
	var report := _xm.on_cycle([0.0])
	assert_true(_room(serra).infested, "Parasites come from the biomass")
	assert_false(_room(gen).infested)
	assert_eq(report["infested"].size(), 1)
	assert_eq(XenoManager.get_production(), 0, "Infested greenhouse does not grow")


func test_infested_room_stops_and_sickens_occupants():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, gen)
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, gen)
	var s := _sm.recruit("TECNICO_LABORATORIO")
	_sm.assign_to_room(s, lab)
	_room(lab).infested = true
	_xm.on_cycle(_safe())
	assert_eq(s.salute, 100 - XenoManager.INFESTED_INJURY)
	assert_eq(s.stress, XenoManager.INFESTED_STRESS)
	var dati: float = GameState.resources["dati"]
	_pm.update_grid()
	_rm._produce_all_rooms()
	assert_eq(GameState.resources["dati"], dati, "Infested lab produces nothing")


func test_infested_generator_stops():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	_room(gen).infested = true
	assert_eq(_pm.get_generator_capacity(_room(gen)), 0.0)


func test_infestation_spreads_along_corridors():
	var a := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	var b := _bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, a)
	_room(a).infested = true
	GameState.biomassa = 0
	var report := _xm.on_cycle([0.0, 0.999])
	assert_true(_room(b).infested, "Spread to the neighbour")
	assert_eq(report["infested"].size(), 1)


func test_security_cleans_infested_room():
	var a := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, a)
	_room(a).infested = true
	var guard := _sm.recruit("ADDETTO_SICUREZZA")
	_sm.assign_to_room(guard, a)
	var report := _xm.on_cycle(_safe())
	assert_false(_room(a).infested)
	assert_eq(report["cleaned"].size(), 1)


func test_pest_control_costs_funds():
	var a := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	assert_false(_xm.pest_control(a), "Nothing to clean")
	_room(a).infested = true
	GameState.resources["fondi"] = 1000
	assert_true(_xm.pest_control(a))
	assert_false(_room(a).infested)
	assert_eq(GameState.resources["fondi"], 1000 - XenoManager.PEST_CONTROL_COST)


# --- Partenza e tutorial ---

func test_xeno_starts_with_metal_for_a_greenhouse():
	assert_eq(GameState.starting_metal(GameState.robot, GameData.EnergyType.XENOBIOLOGIA),
		GameState.starting_metal(GameState.robot) + RoomData.BASE_COSTS[RoomData.RoomType.SERRA])
