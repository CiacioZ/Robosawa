# test_psychic.gd - Unit test della Tesi Psicotronica (GDD §1.1)
# Reattore che stressa il personale, Bar come stanze relax obbligatorie,
# follia (crisi, stop al lavoro e al pilotaggio, guarigione) e colpi critici.
extends GutTest

var _pm: PsychicManager
var _bm: BaseManager
var _sm: StaffManager
var _hm: HarmonyManager
var _dm: DamageManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.PSICOTRONICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_hm = HarmonyManager.new()
	add_child_autofree(_hm)
	_dm = DamageManager.new()
	add_child_autofree(_dm)
	_pm = PsychicManager.new()
	_pm.setup(_dm, _sm, _hm)
	add_child_autofree(_pm)
	for i in range(3):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)


func _recruit(n: int) -> Array[StaffData]:
	var result: Array[StaffData] = []
	for i in range(n):
		result.append(_sm.recruit("PILOTA"))
	return result


# --- Relax ---

func test_drain_depends_on_relax_capacity():
	var staff := _recruit(5)
	assert_false(PsychicManager.is_relaxed(), "No Bar")
	var report := _pm.on_cycle()
	assert_false(report["relaxed"])
	assert_eq(staff[0].stress, PsychicManager.UNRELAXED_DRAIN)

	var bar := _bm.build_room(RoomData.RoomType.BAR, Vector2i.ZERO)
	assert_eq(PsychicManager.relax_capacity(), PsychicManager.RELAX_PER_LEVEL)
	assert_false(PsychicManager.is_relaxed(), "4 places for 5 people")
	GameState.base_graph.nodes[bar].level = 2
	assert_true(PsychicManager.is_relaxed())
	_pm.on_cycle()
	assert_eq(staff[0].stress, PsychicManager.UNRELAXED_DRAIN + PsychicManager.PSYCHIC_DRAIN)

	GameState.base_graph.nodes[bar].powered = false
	assert_eq(PsychicManager.relax_capacity(), 0, "Dark bar relaxes nobody")


func test_other_theses_do_not_drain():
	var staff := _recruit(2)
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	_pm.on_cycle()
	assert_eq(staff[0].stress, 0)


# --- Follia ---

func test_madness_and_recovery():
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	var s: StaffData = _recruit(1)[0]
	_sm.assign_to_room(s, lab)
	s.stress = PsychicManager.MADNESS_STRESS - 1
	var report := _pm.on_cycle([0.0])   # 0.0 → sabotaggio
	assert_true(s.mad)
	assert_string_contains(report["outbursts"][0], "sabota")
	assert_eq(GameState.base_graph.nodes[lab].hp, 100 - PsychicManager.SABOTAGE_DAMAGE)
	assert_eq(s.get_efficiency(), 0.0, "Mad staff does not work")
	assert_false(s.can_pilot())

	_pm.on_cycle()
	assert_eq(report["outbursts"].size(), 1, "Outburst only when going mad")
	s.stress = PsychicManager.RECOVERY_STRESS - PsychicManager.PSYCHIC_DRAIN
	_bm.build_room(RoomData.RoomType.BAR, Vector2i.ZERO)
	report = _pm.on_cycle()
	assert_false(s.mad)
	assert_eq(report["recovered"], [s.name])


func test_outburst_abandon_keeps_robot_seat():
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	var s: StaffData = _recruit(1)[0]
	_sm.assign_to_robot(s)
	_sm.assign_to_room(s, lab)
	s.stress = PsychicManager.MADNESS_STRESS
	var report := _pm.on_cycle([0.5])   # 0.5 → abbandono
	assert_string_contains(report["outbursts"][0], "abbandona")
	assert_eq(s.assigned_room_id, -1)
	assert_true(s.assigned_to_robot, "Still in the crew")


func test_outburst_fight_creates_diverbio():
	var staff := _recruit(2)
	staff[0].stress = PsychicManager.MADNESS_STRESS
	var armonia := GameState.armonia
	var report := _pm.on_cycle([0.9])   # 0.9 → lite
	assert_string_contains(report["outbursts"][0], "aggredisce")
	assert_eq(GameState.diverbi.size(), 1)
	assert_lt(GameState.armonia, armonia)


func test_mad_pilot_cannot_launch():
	var cm := CombatManager.new()
	add_child_autofree(cm)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	var pilots := _recruit(3)
	for p in pilots:
		_sm.assign_to_robot(p)
	pilots[1].mad = true
	var wm := WellbeingManager.new()
	add_child_autofree(wm)
	assert_eq(wm.unfit_pilots(), [pilots[1]])
	assert_false(cm.start_combat())
	pilots[1].mad = false
	assert_true(cm.start_combat())


# --- Sincronia neurale ---

func test_crit_chance():
	assert_almost_eq(PsychicManager.crit_chance(0.0), PsychicManager.CRIT_BASE + PsychicManager.CRIT_SYNC, 0.001)
	assert_almost_eq(PsychicManager.crit_chance(100.0), PsychicManager.CRIT_BASE, 0.001)
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	assert_eq(PsychicManager.crit_chance(0.0), 0.0)


func test_critical_hits_double_damage():
	seed(11)
	var cm := CombatManager.new()
	add_child_autofree(cm)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for p in _recruit(3):
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		_sm.assign_to_robot(p)
	assert_true(cm.start_combat())
	cm._transition_to_robot()
	var normal := -1
	var crit := -1
	for i in range(60):
		cm.boss["hp"] = 100000
		GameState.robot.hp = GameState.robot.max_hp
		var r := cm.resolve_robot_turn("maglio_perforante")
		if r["critical"]:
			crit = r["dealt"]
		else:
			normal = r["dealt"]
	assert_gt(crit, 0, "Some critical hits in 60 turns")
	assert_almost_eq(float(crit), normal * PsychicManager.CRIT_MULTIPLIER, 1.0)


# --- Partenza ---

func test_bar_is_the_thesis_room():
	assert_eq(GameData.THESIS_ROOMS[GameData.EnergyType.PSICOTRONICA], RoomData.RoomType.BAR)
	assert_eq(GameState.starting_metal(GameState.robot, GameData.EnergyType.PSICOTRONICA),
		GameState.starting_metal(GameState.robot) + RoomData.BASE_COSTS[RoomData.RoomType.BAR])
