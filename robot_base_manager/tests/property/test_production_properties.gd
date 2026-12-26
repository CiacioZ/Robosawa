# test_production_properties.gd - Property tests per la produzione di risorse
# Feature: mecha-base-management, Properties 1-5: Produzione risorse e modificatori
extends GutTest

const ITERATIONS := 100
const ResourceManagerScript = preload("res://scripts/managers/resource_manager.gd")

var _resource_manager: Node


func before_each():
	# Reset GameState for clean test
	GameState.base_graph = BaseGraph.new()
	GameState.staff = []
	GameState.relations = {}
	GameState.armonia = 50
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	GameState.resources = { "energia": 100, "leghe": 50, "fondi": 50, "dati": 0 }
	# Create a fresh ResourceManager instance
	_resource_manager = ResourceManagerScript.new()
	add_child_autofree(_resource_manager)


## Helper: Create a room connected to energy network via cavo_energia from a generator.
func _create_connected_room(graph: BaseGraph, room_type: RoomData.RoomType, level: int) -> int:
	var gen_id := -1
	for id in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if room.type == RoomData.RoomType.GENERATORE and room.is_active:
			gen_id = id
			break

	if gen_id == -1 and room_type != RoomData.RoomType.GENERATORE:
		var gen = RoomData.new()
		gen.type = RoomData.RoomType.GENERATORE
		gen.level = 1
		gen.is_active = true
		gen_id = graph.add_room(gen)

	var room = RoomData.new()
	room.type = room_type
	room.level = level
	room.is_active = true
	var room_id = graph.add_room(room)

	if room_type != RoomData.RoomType.GENERATORE:
		graph.add_edge(gen_id, room_id, "cavo_energia")

	return room_id


## Helper: Create a StaffData with specific role and traits, add to GameState.staff
func _create_staff(role: StaffData.Role, primary: StaffData.Trait, secondary: StaffData.Trait) -> StaffData:
	var staff = StaffData.new()
	staff.id = GameState.staff.size()
	staff.role = role
	staff.primary_trait = primary
	staff.secondary_trait = secondary
	staff.generate_random_stats()
	GameState.staff.append(staff)
	return staff


# =============================================================================
# Property 1: Formula di produzione base
# Feature: mecha-base-management, Property 1: Formula di produzione base
# **Validates: Requirements 1.1, 1.2**
# =============================================================================

func test_base_production_formula_generatore():
	seed(10001)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		GameState.armonia = 50
		GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA

		var level = randi_range(1, 5)
		var room_id = _create_connected_room(GameState.base_graph, RoomData.RoomType.GENERATORE, level)

		var production = _resource_manager.calculate_room_production(room_id)
		var expected = 2.0 * level

		assert_true(production.has("energia"),
			"Iteration %d: Generatore level %d should produce energia" % [i, level])
		assert_almost_eq(production["energia"] as float, expected, 0.001,
			"Iteration %d: Generatore level %d expected %.1f energia, got %.1f" % [i, level, expected, production["energia"]])


func test_base_production_formula_laboratorio():
	seed(10002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		GameState.armonia = 50
		GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA

		var level = randi_range(1, 5)
		var room_id = _create_connected_room(GameState.base_graph, RoomData.RoomType.LABORATORIO, level)

		var production = _resource_manager.calculate_room_production(room_id)
		var expected = ResourceManagerScript.LAB_DATA_PER_LEVEL * level

		assert_true(production.has("dati"),
			"Iteration %d: Laboratorio level %d should produce dati" % [i, level])
		assert_almost_eq(production["dati"] as float, expected, 0.001,
			"Iteration %d: Laboratorio level %d expected %.1f dati, got %.1f" % [i, level, expected, production["dati"]])


# =============================================================================
# Property 2: Bonus di assegnazione personale alla produzione
# Feature: mecha-base-management, Property 2: Bonus di assegnazione personale
# **Validates: Requirements 1.3, 1.4, 1.16, 3.9, 3.10**
# =============================================================================

func test_staff_assignment_bonus_pilota_generatore():
	seed(20001)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		GameState.armonia = 50
		GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA

		var level = randi_range(1, 5)
		var room_id = _create_connected_room(GameState.base_graph, RoomData.RoomType.GENERATORE, level)
		var base_expected = 2.0 * level

		# Verify base production without staff
		var prod_no_staff = _resource_manager.calculate_room_production(room_id)
		assert_almost_eq(prod_no_staff["energia"] as float, base_expected, 0.001,
			"Iteration %d: base production without staff should be %.1f" % [i, base_expected])

		# Assign Pilota with traits that have no bonus_rooms for GENERATORE
		var staff = _create_staff(StaffData.Role.PILOTA, StaffData.Trait.PRUDENTE, StaffData.Trait.AGGRESSIVO)
		staff.assigned_room_id = room_id
		GameState.base_graph.nodes[room_id].assigned_staff.append(staff.id)

		var prod_with = _resource_manager.calculate_room_production(room_id)
		var expected_with = base_expected * 1.5
		assert_almost_eq(prod_with["energia"] as float, expected_with, 0.001,
			"Iteration %d: Pilota in Generatore level %d expected %.1f, got %.1f" % [i, level, expected_with, prod_with["energia"]])

		# Remove staff, verify return to base
		GameState.base_graph.nodes[room_id].assigned_staff.clear()
		var prod_after = _resource_manager.calculate_room_production(room_id)
		assert_almost_eq(prod_after["energia"] as float, base_expected, 0.001,
			"Iteration %d: after removing Pilota, production should return to %.1f" % [i, base_expected])


func test_staff_assignment_bonus_pilota_laboratorio():
	seed(20002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		GameState.armonia = 50
		GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA

		var level = randi_range(1, 5)
		var room_id = _create_connected_room(GameState.base_graph, RoomData.RoomType.LABORATORIO, level)
		var base_expected = ResourceManagerScript.LAB_DATA_PER_LEVEL * level

		var staff = _create_staff(StaffData.Role.PILOTA, StaffData.Trait.PRUDENTE, StaffData.Trait.AGGRESSIVO)
		staff.assigned_room_id = room_id
		GameState.base_graph.nodes[room_id].assigned_staff.append(staff.id)

		var prod = _resource_manager.calculate_room_production(room_id)
		var expected = base_expected * 1.5
		assert_almost_eq(prod["dati"] as float, expected, 0.001,
			"Iteration %d: Pilota in Laboratorio level %d expected %.1f, got %.1f" % [i, level, expected, prod["dati"]])


func test_staff_assignment_bonus_tecnico_laboratorio():
	seed(20003)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		GameState.armonia = 50
		GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA

		var level = randi_range(1, 5)
		var room_id = _create_connected_room(GameState.base_graph, RoomData.RoomType.LABORATORIO, level)
		var base_expected = ResourceManagerScript.LAB_DATA_PER_LEVEL * level

		# Tecnico_Laboratorio with traits that have no bonus_rooms for LABORATORIO
		var staff = _create_staff(StaffData.Role.TECNICO_LABORATORIO, StaffData.Trait.PRUDENTE, StaffData.Trait.AGGRESSIVO)
		staff.assigned_room_id = room_id
		GameState.base_graph.nodes[room_id].assigned_staff.append(staff.id)

		var prod = _resource_manager.calculate_room_production(room_id)
		var expected = base_expected * 1.5
		assert_almost_eq(prod["dati"] as float, expected, 0.001,
			"Iteration %d: Tecnico_Lab in Laboratorio level %d expected %.1f, got %.1f" % [i, level, expected, prod["dati"]])

		# Remove staff, verify return to base
		GameState.base_graph.nodes[room_id].assigned_staff.clear()
		var prod_after = _resource_manager.calculate_room_production(room_id)
		assert_almost_eq(prod_after["dati"] as float, base_expected, 0.001,
			"Iteration %d: after removing Tecnico_Lab, production should return to %.1f" % [i, base_expected])


# =============================================================================
# Property 3: Modificatori Tipo Energia
# Feature: mecha-base-management, Property 3: Modificatori Tipo Energia
# **Validates: Requirements 1.6, 1.7, 4.5, 4.6, 5.21, 5.22**
# =============================================================================

func test_energy_type_modifiers():
	seed(30001)
	for i in range(ITERATIONS):
		var energy_type: GameData.EnergyType = GameData.EnergyType.values()[randi() % GameData.EnergyType.size()]
		GameState.energy_type = energy_type
		GameState.sanita = randi_range(0, 100)
		GameState.day_cycle = randi_range(0, 100)
		_resource_manager.quantum_factor = randf_range(0.5, 1.5)
		var base_value = randf_range(1.0, 50.0)

		var expected_mult := 1.0
		match energy_type:
			GameData.EnergyType.NUCLEARE:
				expected_mult = 1.25
			GameData.EnergyType.PSICOTRONICA:
				expected_mult = 0.5 + GameState.sanita / 100.0
			GameData.EnergyType.QUANTISTICA:
				expected_mult = _resource_manager.quantum_factor
			GameData.EnergyType.FOTONICA:
				expected_mult = 2.0 if GameState.is_daytime() else 0.0

		var result = _resource_manager._apply_energy_type_modifier(base_value, "energia")
		assert_almost_eq(result as float, base_value * expected_mult, 0.001,
			"Iter %d: thesis %d, energia ×%.3f" % [i, energy_type, expected_mult])

		# Le Tesi agiscono solo sull'Energia
		for resource_type in ["dati", "leghe"]:
			result = _resource_manager._apply_energy_type_modifier(base_value, resource_type)
			assert_almost_eq(result as float, base_value, 0.001,
				"Iter %d: thesis %d, '%s' should be neutral" % [i, energy_type, resource_type])
	GameState.sanita = GameState.STARTING_SANITA
	GameState.day_cycle = 0


func test_biome_energy_modifiers():
	var cases := [
		[GameData.BaseType.MONTAGNA, GameData.EnergyType.NUCLEARE, 1.0],
		[GameData.BaseType.SOTTOMARINO, GameData.EnergyType.NUCLEARE, 1.15],
		[GameData.BaseType.GEOFRONT, GameData.EnergyType.FOTONICA, 1.0],
		[GameData.BaseType.STAZIONE_SPAZIALE, GameData.EnergyType.FOTONICA, 1.2],
		[GameData.BaseType.STAZIONE_SPAZIALE, GameData.EnergyType.NUCLEARE, 1.0],
		[GameData.BaseType.FORTEZZA_ITINERANTE, GameData.EnergyType.FOTONICA, 1.0],
	]
	for c in cases:
		GameState.base_type = c[0]
		GameState.energy_type = c[1]
		assert_almost_eq(_resource_manager._apply_biome_modifier(10.0, "energia"), 10.0 * c[2], 0.001,
			"Biome %d with thesis %d" % [c[0], c[1]])
		assert_almost_eq(_resource_manager._apply_biome_modifier(10.0, "leghe"), 10.0, 0.001,
			"Biomes only affect energia")
	GameState.base_type = GameData.BaseType.MONTAGNA


# =============================================================================
# Property 4: Modificatori Armonia sulla produzione
# Feature: mecha-base-management, Property 4: Modificatori Armonia
# **Validates: Requirements 1.8, 1.9, 1.10, 10.35, 10.36**
# =============================================================================

func _get_expected_harmony_multiplier(armonia: int) -> float:
	if armonia == 0:
		return 0.70
	elif armonia >= 1 and armonia <= 24:
		return 0.80
	elif armonia >= 25 and armonia <= 75:
		return 1.0
	elif armonia >= 76 and armonia <= 99:
		return 1.10
	else:  # 100
		return 1.15


func test_harmony_production_modifiers():
	seed(40001)
	for i in range(ITERATIONS):
		var armonia = randi_range(0, 100)
		GameState.armonia = armonia

		var base_value = randf_range(1.0, 50.0)
		var result = _resource_manager._apply_harmony_modifier(base_value)
		var expected_mult = _get_expected_harmony_multiplier(armonia)
		var expected = base_value * expected_mult

		assert_almost_eq(result as float, expected, 0.001,
			"Iter %d: armonia=%d, base=%.3f, expected=%.3f (x%.2f), got=%.3f" % [i, armonia, base_value, expected, expected_mult, result])


func test_harmony_boundary_values():
	var boundaries = [0, 1, 24, 25, 75, 76, 99, 100]
	var base_value = 10.0

	for armonia in boundaries:
		GameState.armonia = armonia
		var result = _resource_manager._apply_harmony_modifier(base_value)
		var expected = base_value * _get_expected_harmony_multiplier(armonia)
		assert_almost_eq(result as float, expected, 0.001,
			"Boundary armonia=%d: expected %.3f, got %.3f" % [armonia, expected, result])


# =============================================================================
# Property 5: Modificatori di personalità sulla produzione
# Feature: mecha-base-management, Property 5: Modificatori di personalità
# **Validates: Requirements 1.11, 1.12, 1.13, 1.14, 1.15, 10.8-10.20**
# =============================================================================

# 5.1: ANALITICO trait in LABORATORIO → +20% bonus
func test_personality_compatible_trait_bonus():
	seed(50001)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		GameState.armonia = 50
		GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA

		var level = randi_range(1, 5)
		var room_id = _create_connected_room(GameState.base_graph, RoomData.RoomType.LABORATORIO, level)
		var base_production = ResourceManagerScript.LAB_DATA_PER_LEVEL * level

		# ADDETTO_SICUREZZA to avoid staff_bonus; ANALITICO has bonus_rooms [LABORATORIO] → +20%
		# COOPERATIVO alone (1 staff) → no multi_staff bonus
		var staff = _create_staff(StaffData.Role.ADDETTO_SICUREZZA, StaffData.Trait.ANALITICO, StaffData.Trait.COOPERATIVO)
		staff.assigned_room_id = room_id
		GameState.base_graph.nodes[room_id].assigned_staff.append(staff.id)

		var prod = _resource_manager.calculate_room_production(room_id)
		# personality multiplier: 1.0 + 0.20 (ANALITICO in LAB) = 1.20
		var expected = base_production * 1.20
		assert_almost_eq(prod["dati"] as float, expected, 0.001,
			"Iter %d: ANALITICO in Laboratorio lv%d expected %.3f, got %.3f" % [i, level, expected, prod["dati"]])


# 5.2: SOLITARIO trait with colleagues → -10% malus
func test_personality_solitario_malus_with_colleagues():
	seed(50002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		GameState.armonia = 50
		GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA

		var level = randi_range(1, 5)
		var room_id = _create_connected_room(GameState.base_graph, RoomData.RoomType.GENERATORE, level)
		var base_production = 2.0 * level

		# Staff1: SOLITARIO + ANALITICO, Staff2: PRUDENTE + AGGRESSIVO
		# Cross-staff compatibility check:
		#   [AGGRESSIVO, PRUDENTE]: staff1 has neither → compatible
		#   [IMPULSIVO, ANALITICO]: staff2 has neither IMPULSIVO → compatible
		#   [COOPERATIVO, SOLITARIO]: staff2 has neither COOPERATIVO → compatible
		var staff1 = _create_staff(StaffData.Role.ADDETTO_SICUREZZA, StaffData.Trait.SOLITARIO, StaffData.Trait.ANALITICO)
		staff1.assigned_room_id = room_id
		GameState.base_graph.nodes[room_id].assigned_staff.append(staff1.id)

		var staff2 = _create_staff(StaffData.Role.ADDETTO_SICUREZZA, StaffData.Trait.PRUDENTE, StaffData.Trait.AGGRESSIVO)
		staff2.assigned_room_id = room_id
		GameState.base_graph.nodes[room_id].assigned_staff.append(staff2.id)

		var prod = _resource_manager.calculate_room_production(room_id)
		# SOLITARIO malus_condition multi_staff (2 staff) → -10%
		# No other trait-room modifiers on GENERATORE
		# No COOPERATIVO → no cooperativo bonus
		# Compatible pair → no incompatible penalty
		# personality multiplier: 1.0 + (-0.10) = 0.90
		var expected = base_production * 0.90
		assert_almost_eq(prod["energia"] as float, expected, 0.001,
			"Iter %d: SOLITARIO with colleague in Generatore lv%d expected %.3f, got %.3f" % [i, level, expected, prod["energia"]])


# 5.3: COOPERATIVO trait with colleagues → +10% bonus
func test_personality_cooperativo_bonus_with_colleagues():
	seed(50003)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		GameState.armonia = 50
		GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA

		var level = randi_range(1, 5)
		var room_id = _create_connected_room(GameState.base_graph, RoomData.RoomType.GENERATORE, level)
		var base_production = 2.0 * level

		# Both COOPERATIVO + ANALITICO, compatible with each other
		var staff1 = _create_staff(StaffData.Role.ADDETTO_SICUREZZA, StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
		staff1.assigned_room_id = room_id
		GameState.base_graph.nodes[room_id].assigned_staff.append(staff1.id)

		var staff2 = _create_staff(StaffData.Role.ADDETTO_SICUREZZA, StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
		staff2.assigned_room_id = room_id
		GameState.base_graph.nodes[room_id].assigned_staff.append(staff2.id)

		var prod = _resource_manager.calculate_room_production(room_id)
		# Each COOPERATIVO with multi_staff → +10% each = +20%
		# ANALITICO bonus_rooms [LABORATORIO] → not GENERATORE → 0
		# Compatible → no penalty
		# personality multiplier: 1.0 + 0.10 + 0.10 = 1.20
		var expected = base_production * 1.20
		assert_almost_eq(prod["energia"] as float, expected, 0.001,
			"Iter %d: two COOPERATIVO in Generatore lv%d expected %.3f, got %.3f" % [i, level, expected, prod["energia"]])


# 5.4: Incompatible staff pairs → -10% per pair
func test_personality_incompatible_pairs_malus():
	seed(50004)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		GameState.armonia = 50
		GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA

		var level = randi_range(1, 5)
		var room_id = _create_connected_room(GameState.base_graph, RoomData.RoomType.GENERATORE, level)
		var base_production = 2.0 * level

		# AGGRESSIVO vs PRUDENTE → incompatible pair
		# Both have COOPERATIVO → +10% each
		var staff1 = _create_staff(StaffData.Role.ADDETTO_SICUREZZA, StaffData.Trait.AGGRESSIVO, StaffData.Trait.COOPERATIVO)
		staff1.assigned_room_id = room_id
		GameState.base_graph.nodes[room_id].assigned_staff.append(staff1.id)

		var staff2 = _create_staff(StaffData.Role.ADDETTO_SICUREZZA, StaffData.Trait.PRUDENTE, StaffData.Trait.COOPERATIVO)
		staff2.assigned_room_id = room_id
		GameState.base_graph.nodes[room_id].assigned_staff.append(staff2.id)

		var prod = _resource_manager.calculate_room_production(room_id)
		# No trait-room modifiers on GENERATORE
		# COOPERATIVO × 2 with multi_staff → +10% + +10%
		# 1 incompatible pair (AGGRESSIVO-PRUDENTE) → -10%
		# personality multiplier: 1.0 + 0.10 + 0.10 - 0.10 = 1.10
		var expected = base_production * 1.10
		assert_almost_eq(prod["energia"] as float, expected, 0.001,
			"Iter %d: incompatible pair in Generatore lv%d expected %.3f, got %.3f" % [i, level, expected, prod["energia"]])
