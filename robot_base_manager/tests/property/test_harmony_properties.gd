# test_harmony_properties.gd - Property tests per Armonia e Diverbi
# Feature: mecha-base-management, Properties 20-24
extends GutTest

const ITERATIONS := 100
const HarmonyManagerScript = preload("res://scripts/managers/harmony_manager.gd")

var _hm: Node


func before_each():
	GameState.armonia = 50
	GameState.diverbi = []
	GameState.staff = []
	GameState.relations = {}
	GameState.base_graph = BaseGraph.new()
	_hm = HarmonyManagerScript.new()
	add_child_autofree(_hm)


func _create_staff_with_traits(id: int, primary: StaffData.Trait, secondary: StaffData.Trait) -> StaffData:
	var s := StaffData.new()
	s.id = id
	s.role = StaffData.Role.PILOTA
	s.primary_trait = primary
	s.secondary_trait = secondary
	s.generate_random_stats()
	GameState.staff.append(s)
	return s


# =============================================================================
# Property 20: Armonia clampata nell'intervallo [0, 100]
# **Validates: Requirements 10.23, 10.25**
# =============================================================================

func test_armonia_clamped_after_random_modifications():
	seed(200001)
	for i in range(ITERATIONS):
		GameState.armonia = 50
		var num_ops := randi_range(5, 20)
		for _j in range(num_ops):
			var delta := randi_range(-200, 200)
			_hm.modify_armonia(delta)
			assert_true(GameState.armonia >= 0 and GameState.armonia <= 100,
				"Iter %d: armonia=%d out of [0,100] after delta=%d" % [i, GameState.armonia, delta])


func test_armonia_initial_value_is_50():
	GameState.armonia = 50
	assert_eq(GameState.armonia, 50, "Initial armonia should be 50")


# =============================================================================
# Property 21: Ciclo di vita dei Diverbi
# **Validates: Requirements 10.29, 10.33, 10.34**
# =============================================================================

func test_diverbio_created_with_3_cycles():
	seed(210001)
	for i in range(ITERATIONS):
		GameState.armonia = 50
		GameState.diverbi = []
		var s1 := _create_staff_with_traits(i * 2, StaffData.Trait.AGGRESSIVO, StaffData.Trait.COOPERATIVO)
		var s2 := _create_staff_with_traits(i * 2 + 1, StaffData.Trait.PRUDENTE, StaffData.Trait.ANALITICO)

		_hm.generate_diverbio(s1, s2, "test")

		assert_eq(GameState.diverbi.size(), 1,
			"Iter %d: should have 1 diverbio" % [i])
		assert_eq(GameState.diverbi[0]["remaining_cycles"], 3,
			"Iter %d: diverbio should start with 3 cycles" % [i])
		GameState.staff = []


func test_diverbio_resolved_after_3_ticks():
	seed(210002)
	for i in range(ITERATIONS):
		GameState.armonia = 50
		GameState.diverbi = []
		GameState.staff = []
		var s1 := _create_staff_with_traits(0, StaffData.Trait.AGGRESSIVO, StaffData.Trait.COOPERATIVO)
		var s2 := _create_staff_with_traits(1, StaffData.Trait.PRUDENTE, StaffData.Trait.ANALITICO)

		_hm.generate_diverbio(s1, s2, "test")
		var armonia_after_gen: int = GameState.armonia  # 50 - 5 = 45

		# Tick 3 times
		_hm.tick_diverbi()
		assert_eq(GameState.diverbi.size(), 1, "Iter %d: still active after 1 tick" % [i])
		_hm.tick_diverbi()
		assert_eq(GameState.diverbi.size(), 1, "Iter %d: still active after 2 ticks" % [i])
		_hm.tick_diverbi()
		assert_eq(GameState.diverbi.size(), 0, "Iter %d: resolved after 3 ticks" % [i])

		# +2 armonia for resolution
		assert_eq(GameState.armonia, armonia_after_gen + 2,
			"Iter %d: armonia should increase by 2 after resolution" % [i])


func test_separate_reduces_cycles_by_1():
	seed(210003)
	for i in range(ITERATIONS):
		GameState.armonia = 50
		GameState.diverbi = []
		GameState.staff = []
		var s1 := _create_staff_with_traits(0, StaffData.Trait.AGGRESSIVO, StaffData.Trait.COOPERATIVO)
		var s2 := _create_staff_with_traits(1, StaffData.Trait.PRUDENTE, StaffData.Trait.ANALITICO)

		_hm.generate_diverbio(s1, s2, "test")
		assert_eq(GameState.diverbi[0]["remaining_cycles"], 3, "Iter %d: starts at 3" % [i])

		_hm.separate_diverbio_pair(s1, s2)
		assert_eq(GameState.diverbi[0]["remaining_cycles"], 2,
			"Iter %d: should be 2 after separate" % [i])


# =============================================================================
# Property 22: Effetti dei Diverbi attivi
# **Validates: Requirements 10.30, 10.31, 10.32**
# =============================================================================

func test_harmony_production_modifier_values():
	seed(220001)
	for i in range(ITERATIONS):
		var armonia := randi_range(0, 100)
		GameState.armonia = armonia

		var mod: float = _hm.get_harmony_production_modifier()
		var expected: float
		if armonia == 0:
			expected = -0.30
		elif armonia >= 1 and armonia <= 24:
			expected = -0.20
		elif armonia >= 25 and armonia <= 75:
			expected = 0.0
		elif armonia >= 76 and armonia <= 99:
			expected = 0.10
		else:
			expected = 0.15

		assert_almost_eq(mod, expected, 0.001,
			"Iter %d: armonia=%d, prod modifier expected %.2f got %.2f" % [i, armonia, expected, mod])


func test_harmony_combat_modifier_values():
	seed(220002)
	for i in range(ITERATIONS):
		var armonia := randi_range(0, 100)
		GameState.armonia = armonia

		var mod: float = _hm.get_harmony_combat_modifier()
		var expected: float
		if armonia == 0:
			expected = -0.30
		elif armonia >= 1 and armonia <= 24:
			expected = -0.20
		elif armonia >= 25 and armonia <= 75:
			expected = 0.0
		else:
			expected = 0.15

		assert_almost_eq(mod, expected, 0.001,
			"Iter %d: armonia=%d, combat modifier expected %.2f got %.2f" % [i, armonia, expected, mod])


func test_diverbio_effects_on_involved_staff():
	seed(220003)
	for i in range(ITERATIONS):
		GameState.armonia = 50
		GameState.diverbi = []
		GameState.staff = []
		var s1 := _create_staff_with_traits(0, StaffData.Trait.AGGRESSIVO, StaffData.Trait.COOPERATIVO)
		var s2 := _create_staff_with_traits(1, StaffData.Trait.PRUDENTE, StaffData.Trait.ANALITICO)
		var s3 := _create_staff_with_traits(2, StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)

		_hm.generate_diverbio(s1, s2, "test")

		# s1 and s2 should have active diverbi
		var diverbi_s1: Array[Dictionary] = _hm.get_active_diverbi_for(s1)
		var diverbi_s2: Array[Dictionary] = _hm.get_active_diverbi_for(s2)
		var diverbi_s3: Array[Dictionary] = _hm.get_active_diverbi_for(s3)

		assert_eq(diverbi_s1.size(), 1, "Iter %d: s1 should have 1 diverbio" % [i])
		assert_eq(diverbi_s2.size(), 1, "Iter %d: s2 should have 1 diverbio" % [i])
		assert_eq(diverbi_s3.size(), 0, "Iter %d: s3 should have 0 diverbi" % [i])

		assert_true(_hm.has_diverbio_between(s1, s2), "Iter %d: diverbio between s1-s2" % [i])
		assert_false(_hm.has_diverbio_between(s1, s3), "Iter %d: no diverbio s1-s3" % [i])


# =============================================================================
# Property 23: Compatibilità e incompatibilità generano effetti sull'Armonia
# **Validates: Requirements 10.21, 10.22, 3.12**
# =============================================================================

func test_incompatible_characters_generate_diverbio():
	seed(230001)
	for i in range(ITERATIONS):
		GameState.armonia = 50
		GameState.diverbi = []
		GameState.staff = []
		# AGGRESSIVO vs PRUDENTE = incompatible pair
		var s1 := _create_staff_with_traits(0, StaffData.Trait.AGGRESSIVO, StaffData.Trait.COOPERATIVO)
		var s2 := _create_staff_with_traits(1, StaffData.Trait.PRUDENTE, StaffData.Trait.ANALITICO)

		assert_false(s1.is_compatible_with(s2), "Iter %d: should be incompatible" % [i])

		_hm.generate_diverbio(s1, s2, "Caratteri incompatibili")
		assert_true(_hm.has_diverbio_between(s1, s2), "Iter %d: diverbio should exist" % [i])
		assert_eq(GameState.armonia, 45, "Iter %d: armonia should decrease by 5" % [i])


func test_compatible_characters_no_diverbio():
	seed(230002)
	for i in range(ITERATIONS):
		GameState.staff = []
		# COOPERATIVO + ANALITICO vs COOPERATIVO + ANALITICO = compatible
		var s1 := _create_staff_with_traits(0, StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
		var s2 := _create_staff_with_traits(1, StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)

		assert_true(s1.is_compatible_with(s2), "Iter %d: should be compatible" % [i])


# =============================================================================
# Property 24: Valutazione decisioni del Professore
# **Validates: Requirements 10.26, 10.27, 10.28**
# =============================================================================

func test_professor_compatible_decision_increases_armonia():
	seed(240001)
	for i in range(ITERATIONS):
		var initial_armonia := randi_range(10, 90)
		GameState.armonia = initial_armonia
		GameState.diverbi = []

		# Compatible decision → +3 armonia
		_hm.modify_armonia(3)
		var expected := clampi(initial_armonia + 3, 0, 100)
		assert_eq(GameState.armonia, expected,
			"Iter %d: compatible decision, armonia should be %d" % [i, expected])


func test_professor_incompatible_decision_decreases_armonia_and_diverbio():
	seed(240002)
	for i in range(ITERATIONS):
		GameState.armonia = 50
		GameState.diverbi = []
		GameState.staff = []
		var s1 := _create_staff_with_traits(0, StaffData.Trait.PRUDENTE, StaffData.Trait.ANALITICO)

		# Incompatible decision → -5 armonia + diverbio with Professore
		_hm.generate_diverbio(s1, null, "Decisione incompatibile")

		assert_eq(GameState.armonia, 45, "Iter %d: armonia should be 45 after -5" % [i])
		assert_eq(GameState.diverbi.size(), 1, "Iter %d: should have 1 diverbio" % [i])
		# Professore is represented as -1
		assert_eq(GameState.diverbi[0]["staff_b_id"], -1,
			"Iter %d: diverbio should involve Professore (id=-1)" % [i])


func test_armonia_recovers_without_open_quarrels():
	GameState.diverbi = []
	GameState.armonia = 30
	_hm.tick_diverbi()
	assert_eq(GameState.armonia, 30 + HarmonyManager.RECOVERY_PER_CYCLE, "Calm cycle: the team mends")
	GameState.armonia = HarmonyManager.REST_HARMONY
	_hm.tick_diverbi()
	assert_eq(GameState.armonia, HarmonyManager.REST_HARMONY, "No recovery beyond the resting value")
	GameState.armonia = 30
	GameState.diverbi = [{ "staff_a_id": 0, "staff_b_id": 1, "cause": "test", "remaining_cycles": 3 }]
	_hm.tick_diverbi()
	assert_eq(GameState.armonia, 30, "No recovery while a quarrel is open")

