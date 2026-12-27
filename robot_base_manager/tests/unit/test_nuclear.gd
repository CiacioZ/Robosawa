# test_nuclear.gd - Unit test della Tesi Nucleare (GDD §1.1)
# Scorie prodotte dai Generatori e smaltite dai Depositi, radiazioni, meltdown,
# smaltimento d'emergenza, partenza e tutorial.
extends GutTest

var _nm: NuclearManager
var _bm: BaseManager
var _sanity: SanityManager
var _dm: DamageManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sanity = SanityManager.new()
	add_child_autofree(_sanity)
	_dm = DamageManager.new()
	add_child_autofree(_dm)
	_nm = NuclearManager.new()
	_nm.setup(_dm, _sanity)
	add_child_autofree(_nm)


func _add_staff(count: int) -> Array[StaffData]:
	var result: Array[StaffData] = []
	for i in range(count):
		var s := StaffData.new()
		s.id = i
		GameState.staff.append(s)
		result.append(s)
	return result


## Roll che non provoca mai il meltdown.
const SAFE := 0.999


func test_generators_produce_and_deposits_dispose():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	GameState.base_graph.nodes[gen].level = 3
	var report := _nm.on_cycle(SAFE)
	assert_eq(report["produced"], 3)
	assert_eq(GameState.scorie, 3)

	var dep := _bm.build_room(RoomData.RoomType.DEPOSITO_SCORIE, Vector2i.ZERO, gen)
	report = _nm.on_cycle(SAFE)
	assert_eq(report["disposed"], NuclearManager.DISPOSAL_PER_LEVEL)
	assert_eq(GameState.scorie, 3 + 3 - 2)

	# Deposito senza energia: fermo
	GameState.base_graph.nodes[dep].powered = false
	assert_eq(_nm.get_disposal(), 0)
	# Generatore spento: niente Scorie
	_bm.set_room_active(gen, false)
	assert_eq(_nm.get_production(), 0)


func test_disposal_never_goes_negative():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var dep := _bm.build_room(RoomData.RoomType.DEPOSITO_SCORIE, Vector2i.ZERO, gen)
	GameState.base_graph.nodes[dep].level = 5
	_nm.on_cycle(SAFE)
	assert_eq(GameState.scorie, 0)


func test_radiation_hurts_staff():
	var staff := _add_staff(2)
	GameState.scorie = NuclearManager.RADIATION_THRESHOLD - 1
	assert_false(_nm.on_cycle(SAFE)["radiation"], "Below the threshold")
	_bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var report := _nm.on_cycle(SAFE)
	assert_true(report["radiation"])
	for s in staff:
		assert_eq(s.salute, 100 - NuclearManager.RADIATION_INJURY)
		assert_eq(s.stress, NuclearManager.RADIATION_STRESS)


func test_meltdown_chance_grows_with_waste():
	GameState.scorie = NuclearManager.MELTDOWN_THRESHOLD - 1
	assert_eq(_nm.meltdown_chance(), 0.0)
	GameState.scorie = NuclearManager.MELTDOWN_THRESHOLD
	assert_almost_eq(_nm.meltdown_chance(), NuclearManager.MELTDOWN_BASE_CHANCE, 0.001)
	GameState.scorie = NuclearManager.MELTDOWN_THRESHOLD + 20
	assert_almost_eq(_nm.meltdown_chance(), NuclearManager.MELTDOWN_BASE_CHANCE + 0.2, 0.001)
	GameState.scorie = 1000
	assert_eq(_nm.meltdown_chance(), 1.0)


func test_meltdown():
	var staff := _add_staff(2)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	GameState.scorie = NuclearManager.MELTDOWN_THRESHOLD + 10
	GameState.sanita = 60
	var report := _nm.on_cycle(0.0)
	assert_true(report["meltdown"])
	assert_string_contains(report["meltdown_room"], "Generatore")
	assert_eq(GameState.base_graph.nodes[gen].hp, 100 - NuclearManager.MELTDOWN_DAMAGE)
	for s in staff:
		assert_eq(s.salute, 100 - NuclearManager.RADIATION_INJURY - NuclearManager.MELTDOWN_INJURY)
	assert_eq(GameState.sanita, 60 - NuclearManager.MELTDOWN_SANITY)
	assert_eq(GameState.scorie, (NuclearManager.MELTDOWN_THRESHOLD + 10 + 1) / 2, "Half the waste disperses")


func test_no_meltdown_with_safe_roll():
	_bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	GameState.scorie = NuclearManager.MELTDOWN_THRESHOLD
	assert_false(_nm.on_cycle(SAFE)["meltdown"])


func test_emergency_disposal():
	GameState.scorie = 25
	assert_true(_nm.emergency_disposal())
	assert_eq(GameState.scorie, 25 - NuclearManager.EMERGENCY_BATCH)
	assert_eq(GameState.resources["fondi"], 1000 - NuclearManager.EMERGENCY_COST)
	GameState.resources["fondi"] = NuclearManager.EMERGENCY_COST - 1
	assert_false(_nm.emergency_disposal(), "Not enough funds")
	GameState.resources["fondi"] = 1000
	GameState.scorie = 0
	assert_false(_nm.emergency_disposal(), "Nothing to dispose")


func test_other_theses_have_no_waste():
	_bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	GameState.energy_type = GameData.EnergyType.FOTONICA
	var report := _nm.on_cycle(0.0)
	assert_eq(report["produced"], 0)
	assert_eq(GameState.scorie, 0)


func test_nucleare_starts_with_metal_for_a_deposit():
	var base_metal := GameState.starting_metal(GameState.robot)
	assert_eq(GameState.starting_metal(GameState.robot, GameData.EnergyType.NUCLEARE),
		base_metal + RoomData.BASE_COSTS[RoomData.RoomType.DEPOSITO_SCORIE])


func test_tutorial_asks_nucleare_for_a_deposit():
	var sm := StaffManager.new()
	add_child_autofree(sm)
	var tm := TutorialManager.new()
	tm.set_staff_manager(sm)
	add_child_autofree(tm)
	GameState.tutorial_completed = false
	tm.start()
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	for type in [RoomData.RoomType.LABORATORIO, RoomData.RoomType.FONDERIA, RoomData.RoomType.HANGAR, RoomData.RoomType.GENERATORE]:
		_bm.build_room(type, Vector2i.ZERO, gen)
	for i in range(2):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, gen)
	for i in range(3):
		sm.assign_to_robot(sm.recruit("PILOTA"))
	assert_eq(tm.current_step, TutorialManager.TutorialStep.BUILD_THESIS_ROOM)
	assert_string_contains(tm.get_current_instruction(), "Deposito Scorie")
	_bm.build_room(RoomData.RoomType.DEPOSITO_SCORIE, Vector2i.ZERO, gen)
	assert_eq(tm.current_step, TutorialManager.TutorialStep.ECONOMY, "Only the explanations are left")
