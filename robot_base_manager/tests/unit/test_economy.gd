# test_economy.gd - Unit test degli usi delle risorse (task.md §14.2, economia)
# Consumo di Energia delle stanze, rifornimento al lancio e comandi speciali che costano
# Energia, mercato delle Leghe, Dati nei potenziamenti.
extends GutTest

var _bm: BaseManager
var _rm: ResourceManager
var _sm: StaffManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_rm = ResourceManager.new()
	add_child_autofree(_rm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


# --- Consumo delle stanze ---

func test_rooms_consume_energy_by_load():
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	assert_almost_eq(_room(lab).get_energy_upkeep(), RoomData.LOAD_KW[RoomData.RoomType.LABORATORIO] * RoomData.ENERGY_PER_KW, 0.001)
	_room(lab).level = 3
	assert_almost_eq(_room(lab).get_energy_upkeep(), 3 * RoomData.LOAD_KW[RoomData.RoomType.LABORATORIO] * RoomData.ENERGY_PER_KW, 0.001)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	assert_eq(_room(gen).get_energy_upkeep(), 0.0, "Generators do not consume")


func test_cycle_pays_upkeep():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, gen)
	var energy: float = GameState.resources["energia"]
	var produced: float = _rm.calculate_room_production(gen)["energia"]
	_rm._produce_all_rooms()
	assert_almost_eq(float(GameState.resources["energia"]), energy + produced - _room(lab).get_energy_upkeep(), 0.001)
	assert_almost_eq(_rm.last_upkeep, _room(lab).get_energy_upkeep(), 0.001)


func test_rooms_go_dark_without_energy():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, gen)
	_room(gen).powered = false   # nessuna produzione in questo ciclo
	GameState.resources["energia"] = 0
	var dati: float = GameState.resources["dati"]
	_rm._produce_all_rooms()
	assert_false(_room(lab).powered, "No energy: the lab goes dark")
	assert_true(lab in _rm.unpaid_rooms)
	assert_eq(float(GameState.resources["dati"]), dati, "A dark lab does not produce")


func test_hangar_priority_pays_first():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, gen)
	var hangar := _bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO, gen)
	_room(gen).powered = false
	GameState.hangar_priority = true
	GameState.resources["energia"] = _room(hangar).get_energy_upkeep()
	_rm._produce_all_rooms()
	assert_true(_room(hangar).powered, "The Hangar is paid first")
	assert_false(_room(lab).powered)


# --- Rifornimento e comandi ---

func test_refuel_scales_with_robot_power():
	var robot: RobotData = GameState.robot
	assert_eq(CombatManager.refuel_cost(), CombatManager.REFUEL_PER_STAT * (robot.attacco + robot.difesa + robot.velocita))
	robot.attacco += 10
	assert_eq(CombatManager.refuel_cost(), CombatManager.REFUEL_PER_STAT * (robot.attacco + robot.difesa + robot.velocita))


func test_refuel_without_energy_empties_the_tank():
	GameState.resources["energia"] = CombatManager.refuel_cost() + 5
	assert_true(CombatManager.pay_refuel())
	assert_eq(GameState.resources["energia"], 5)
	assert_false(CombatManager.pay_refuel(), "Not enough: dry launch")
	assert_eq(GameState.resources["energia"], 0)


func test_special_commands_cost_energy():
	var cm := CombatManager.new()
	add_child_autofree(cm)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)   # posto per il Pilota
	var p := _sm.recruit("PILOTA")
	_sm.assign_to_robot(p)
	GameState.next_enemy = {}   # nemici generici: una nemesi (Divoratori) ruberebbe Energia
	assert_true(cm.start_combat())
	cm.current_phase = CombatManager.CombatPhase.ROBOT
	cm.boss["hp"] = 100000
	cm.boss["max_hp"] = 100000
	GameState.resources["energia"] = 15
	cm.resolve_robot_turn("attacco_combinato")
	assert_eq(GameState.resources["energia"], 15 - CombatManager.COMMAND_ENERGY["attacco_combinato"])
	assert_eq(cm.resolve_robot_turn("attacco_combinato")["outcome"], "no_energy")
	assert_eq(GameState.resources["energia"], 5, "Nothing paid for a refused command")
	assert_ne(cm.resolve_robot_turn("maglio_perforante")["outcome"], "no_energy", "Basic commands are free")


# --- Mercato e Dati ---

func test_market_buys_alloys_with_funds():
	GameState.resources["fondi"] = 40
	var leghe: int = GameState.resources["leghe"]
	assert_true(_bm.buy_alloys(10))
	assert_eq(GameState.resources["fondi"], 40 - 10 * BaseManager.MARKET_RATE)
	assert_eq(GameState.resources["leghe"], leghe + 10)
	assert_false(_bm.buy_alloys(10), "Not enough funds")


func test_upgrades_cost_double_data():
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	assert_eq(_room(lab).get_upgrade_research_cost(), 20)
	assert_eq(GameState.robot.get_upgrade_research_cost(RobotData.UPGRADE_FREE_LEVEL), 20 * RobotData.UPGRADE_FREE_LEVEL)


func test_robot_upgrades_grow_faster_than_linear():
	var robot: RobotData = GameState.robot
	var free := RobotData.UPGRADE_FREE_LEVEL
	assert_eq(robot.get_upgrade_metal_cost(free), 15 * free, "Linear up to the free level")
	var step := robot.get_upgrade_metal_cost(free + 2) - robot.get_upgrade_metal_cost(free + 1)
	var later := robot.get_upgrade_metal_cost(free + 6) - robot.get_upgrade_metal_cost(free + 5)
	assert_gt(later, step, "Each level costs more than the previous jump")
	assert_gt(robot.get_upgrade_metal_cost(free + 5), 15 * (free + 5) * 2, "Late upgrades are rare")


func test_market_sells_alloys_and_energy():
	GameState.resources["fondi"] = 0
	assert_eq(_bm.sell("leghe", 50), 50 / BaseManager.SELL_ALLOYS_RATE)
	assert_eq(GameState.resources["leghe"], 1000 - 50)
	assert_eq(_bm.sell("energia", 250), 250 / BaseManager.SELL_ENERGY_RATE)
	assert_eq(GameState.resources["energia"], 1000 - 250)
	assert_eq(GameState.resources["fondi"], 50 / BaseManager.SELL_ALLOYS_RATE + 250 / BaseManager.SELL_ENERGY_RATE)
	assert_eq(_bm.sell("leghe", 5000), 0, "Cannot sell what you do not have")
	assert_lt(1.0 / BaseManager.SELL_ALLOYS_RATE, float(BaseManager.MARKET_RATE), "Selling pays less than buying costs")


# --- Sciopero ---

func test_unpaid_staff_strike():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, gen)
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, gen)
	var s := _sm.recruit("TECNICO_LABORATORIO")
	_sm.assign_to_room(s, lab)
	var working: float = _rm.calculate_room_production(lab)["dati"]
	assert_gt(working, 0.0)
	GameState.resources["fondi"] = -1000   # nemmeno il finanziamento basta
	assert_false(_rm.process_payroll(), "Nobody is paid")
	assert_true(s.is_on_strike())
	assert_eq(_rm.calculate_room_production(lab)["dati"], 0.0, "Strikers do not work")
	GameState.resources["fondi"] = 100
	assert_true(_rm.process_payroll())
	assert_false(s.is_on_strike(), "Paid again: back to work")


func test_strike_costs_flat_sanity():
	var sanity := SanityManager.new()
	add_child_autofree(sanity)
	GameState.armonia = 30   # niente recupero né perdita per l'Armonia
	GameState.sanita = 50
	GameState.unpaid_staff = [1, 2, 3, 4, 5, 6]
	sanity.on_cycle(false)
	assert_eq(GameState.sanita, 50 - SanityManager.UNPAID_SALARY_LOSS, "One point per cycle, however many strike")
	assert_eq(sanity.flow["stipendi"], -SanityManager.UNPAID_SALARY_LOSS)


func test_new_game_clears_the_strike():
	GameState.unpaid_staff = [1, 2]
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	assert_true(GameState.unpaid_staff.is_empty())
