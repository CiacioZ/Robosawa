# test_magnetica.gd - Unit test della Tesi Magnetica (decisione 2026-10-29)
# Polarità dei Generatori, inversione manuale, interferenza, tempeste,
# effetti in combattimento e sinergia con il Modulare Magnetico.
extends GutTest

var _bm: BaseManager
var _pm: PowerManager
var _rm: ResourceManager
var _mm: MagneticManager

const N := MagneticManager.Pole.NORD
const S := MagneticManager.Pole.SUD


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.MAGNETICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_rm = ResourceManager.new()
	add_child_autofree(_rm)
	_pm = PowerManager.new()
	_pm.set_resource_manager(_rm)
	add_child_autofree(_pm)
	_mm = MagneticManager.new()
	add_child_autofree(_mm)


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


func _gen(connect_to: int = -1) -> int:
	return _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO, connect_to)


# --- Polarità ---

func test_new_generators_alternate_poles():
	var a := _gen()
	var b := _gen(a)
	var c := _gen(b)
	assert_eq(_room(a).polarity, N)
	assert_eq(_room(b).polarity, S, "Opposite of the generator it connects to")
	assert_eq(_room(c).polarity, N)


func test_pairs_change_output():
	var a := _gen()
	assert_almost_eq(MagneticManager.generator_multiplier(a), 1.0, 0.001, "Alone: no effect")
	var b := _gen(a)
	assert_almost_eq(MagneticManager.generator_multiplier(a), 1.25, 0.001, "N–S pair")
	assert_almost_eq(_pm.get_generator_capacity(_room(b)), 12.0 * 1.25, 0.001)
	_room(b).polarity = N
	assert_almost_eq(MagneticManager.generator_multiplier(a), 0.75, 0.001, "Same pole repels")
	assert_eq(MagneticManager.opposite_pairs(), 0)

	# Generatore in mezzo a due di polo opposto: +50%
	_room(b).polarity = S
	var c := _gen(b)
	assert_almost_eq(MagneticManager.generator_multiplier(b), 1.5, 0.001)
	assert_eq(MagneticManager.opposite_pairs(), 2)


func test_multiplier_has_a_floor():
	var a := _gen()
	for i in range(5):
		var other := _gen(a)
		_room(other).polarity = N
	assert_almost_eq(MagneticManager.generator_multiplier(a), MagneticManager.MIN_MULTIPLIER, 0.001)


func test_production_follows_polarity():
	var a := _gen()
	var b := _gen(a)
	var energy: float = _rm.calculate_room_production(a)["energia"]
	assert_almost_eq(energy, 2.0 * 1.25, 0.001)


func test_no_effect_with_other_theses():
	var a := _gen()
	var b := _gen(a)
	_room(b).polarity = N
	GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA
	assert_almost_eq(MagneticManager.generator_multiplier(a), 1.0, 0.001)
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, a)
	assert_false(MagneticManager.is_interfered(lab))


# --- Inversione manuale ---

func test_flip_polarity_costs_and_downtime():
	var a := _gen()
	var b := _gen(a)
	var leghe: int = GameState.resources["leghe"]
	assert_true(_bm.flip_polarity(b))
	assert_eq(_room(b).polarity, N)
	assert_eq(GameState.resources["leghe"], leghe - MagneticManager.FLIP_COST)
	assert_eq(_pm.get_generator_capacity(_room(b)), 0.0, "Off while realigning")
	_mm.on_cycle(0.999)
	assert_almost_eq(_pm.get_generator_capacity(_room(b)), 12.0 * 0.75, 0.001, "Back on after one cycle")
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, a)
	assert_false(_bm.flip_polarity(lab), "Only generators have a pole")


# --- Interferenza ---

func test_interference_on_lab_and_infirmary():
	var a := _gen()
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, a)
	var far_lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, lab)
	assert_true(MagneticManager.is_interfered(lab))
	assert_false(MagneticManager.is_interfered(far_lab), "Two cables away: no interference")
	var near: float = _rm.calculate_room_production(lab)["dati"]
	var far: float = _rm.calculate_room_production(far_lab)["dati"]
	assert_almost_eq(near, far * MagneticManager.INTERFERENCE_LAB, 0.001)

	var infirmary := _bm.build_room(RoomData.RoomType.INFERMERIA, Vector2i.ZERO, a)
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, a)
	var sm := StaffManager.new()
	add_child_autofree(sm)
	var s := sm.recruit("PILOTA")
	sm.assign_to_room(s, infirmary)
	s.salute = 50
	var wm := WellbeingManager.new()
	add_child_autofree(wm)
	wm.on_cycle(true)
	assert_eq(s.salute, 50 + MagneticManager.INTERFERENCE_HEALING)


# --- Tempeste ---

func test_storm_is_announced_then_flips_a_generator():
	var a := _gen()
	var report := _mm.on_cycle(0.0)
	assert_eq(report["warning"], MagneticManager.STORM_WARNING, "Storm announced")
	assert_eq(GameState.storm_countdown, MagneticManager.STORM_WARNING)
	for i in range(MagneticManager.STORM_WARNING - 1):
		report = _mm.on_cycle(0.999)
		assert_eq(report["flipped"], "")
	report = _mm.on_cycle(0.999)
	assert_string_contains(report["flipped"], "Generatore")
	assert_eq(_room(a).polarity, S, "Pole inverted")
	assert_eq(GameState.storm_countdown, -1, "Ready for the next storm")


func test_no_storm_with_high_roll():
	_gen()
	assert_eq(_mm.on_cycle(0.999)["warning"], -1)
	assert_eq(GameState.storm_countdown, -1)


# --- Combattimento ---

func _ready_crew(cm: CombatManager) -> void:
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for i in range(2):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var sm := StaffManager.new()
	add_child_autofree(sm)
	for i in range(3):
		var p := sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		sm.assign_to_robot(p)
	assert_true(cm.start_combat())


func test_grapple_blocks_boss_once():
	var cm := CombatManager.new()
	add_child_autofree(cm)
	_ready_crew(cm)
	cm._transition_to_robot()
	var hp := GameState.robot.hp
	var result := cm.resolve_robot_turn("aggancio_magnetico")
	assert_true(result["grappled"])
	assert_eq(result["taken"], 0)
	assert_eq(GameState.robot.hp, hp, "No counterattack")
	assert_eq(cm.resolve_robot_turn("aggancio_magnetico")["outcome"], "grapple_unavailable", "Once per combat")


func test_grapple_needs_magnetica():
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	var cm := CombatManager.new()
	add_child_autofree(cm)
	_ready_crew(cm)
	cm._transition_to_robot()
	assert_eq(cm.resolve_robot_turn("aggancio_magnetico")["outcome"], "grapple_unavailable")


func test_railgun_grows_with_pairs():
	var cm := CombatManager.new()
	add_child_autofree(cm)
	var alone: int = cm.issue_robot_command("colpo_finale")["damage"]
	var a := _gen()
	_gen(a)
	assert_eq(cm.issue_robot_command("colpo_finale")["damage"], int(alone * (1.0 + CombatManager.RAILGUN_PER_PAIR)))


## Nemici abbastanza forti perché l'arrotondamento non nasconda la deviazione.
func _strong_enemies(cm: CombatManager) -> void:
	for enemy in cm.enemies:
		enemy["attack"] = 60


func test_shooter_deflection():
	seed(9)
	var cm := CombatManager.new()
	add_child_autofree(cm)
	_ready_crew(cm)
	_strong_enemies(cm)
	var deflected: int = cm.resolve_shooter_turn("attacca")["taken"]
	cm.current_phase = CombatManager.CombatPhase.NONE
	GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA
	seed(9)
	assert_true(cm.start_combat())
	_strong_enemies(cm)
	var normal: int = cm.resolve_shooter_turn("attacca")["taken"]
	assert_lt(deflected, normal, "The field deflects part of the shots")


# --- Sinergia con il Modulare Magnetico ---

func test_modulare_needs_one_launcher_less():
	var modulare := RobotData.create(GameData.RobotArchetype.MODULARE_MAGNETICO)
	assert_eq(modulare.get_required_support(), GameData.ARCHETYPE_SUPPORT[GameData.RobotArchetype.MODULARE_MAGNETICO] - 1)
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	assert_eq(modulare.get_required_support(), GameData.ARCHETYPE_SUPPORT[GameData.RobotArchetype.MODULARE_MAGNETICO])
	var squadra := RobotData.create(GameData.RobotArchetype.SQUADRA_COMBINATA)
	GameState.energy_type = GameData.EnergyType.MAGNETICA
	assert_eq(squadra.get_required_support(), 0, "Never below zero")
