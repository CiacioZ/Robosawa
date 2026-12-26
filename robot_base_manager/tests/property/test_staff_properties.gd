# test_staff_properties.gd - Property tests per reclutamento e gestione personale
# Feature: mecha-base-management, Properties 10-12: Reclutamento, assegnazione, scoperta carattere
extends GutTest

const ITERATIONS := 100
const StaffManagerScript = preload("res://scripts/managers/staff_manager.gd")

var _staff_manager: Node


func before_each():
	GameState.base_graph = BaseGraph.new()
	GameState.staff = []
	GameState.relations = {}
	GameState.resources = { "energia": 100, "leghe": 500, "fondi": 500, "dati": 0 }
	GameState.armonia = 50
	# Add ALLOGGI for capacity (level 5 -> capacity = 4 * 5 = 20)
	var alloggi = RoomData.new()
	alloggi.type = RoomData.RoomType.ALLOGGI
	alloggi.level = 5
	GameState.base_graph.add_room(alloggi)
	_staff_manager = StaffManagerScript.new()
	add_child_autofree(_staff_manager)


## Helper: pick a random role string from the 5 available roles.
func _random_role_string() -> String:
	var roles := ["PILOTA", "TECNICO_HANGAR", "MANUTENTORE_BASE", "ADDETTO_SICUREZZA", "TECNICO_LABORATORIO"]
	return roles[randi() % roles.size()]


## Helper: get the Role enum value from a role string.
func _role_enum_from_string(role_str: String) -> StaffData.Role:
	match role_str:
		"PILOTA": return StaffData.Role.PILOTA
		"TECNICO_HANGAR": return StaffData.Role.TECNICO_HANGAR
		"MANUTENTORE_BASE": return StaffData.Role.MANUTENTORE_BASE
		"ADDETTO_SICUREZZA": return StaffData.Role.ADDETTO_SICUREZZA
		"TECNICO_LABORATORIO": return StaffData.Role.TECNICO_LABORATORIO
		_: return StaffData.Role.PILOTA


# =============================================================================
# Property 10: Reclutamento personale con statistiche valide
# Feature: mecha-base-management, Property 10: Reclutamento personale
# **Validates: Requirements 3.2, 3.3, 3.4, 3.5, 3.6, 3.7, 3.11**
# =============================================================================

## 10.1: For any role recruited, all stats must be in [1, 10].
func test_recruitment_stats_in_valid_range():
	seed(100001)
	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.resources = { "energia": 100, "leghe": 500, "fondi": 500, "dati": 0 }

		var role_str := _random_role_string()
		var role_enum := _role_enum_from_string(role_str)
		var staff: StaffData = _staff_manager.recruit(role_str)

		assert_not_null(staff,
			"Iter %d: recruit('%s') should succeed with sufficient resources" % [i, role_str])

		var expected_stat_names: Array = StaffData.ROLE_STATS[role_enum]
		assert_eq(staff.stats.size(), expected_stat_names.size(),
			"Iter %d: role %s should have %d stats" % [i, role_str, expected_stat_names.size()])

		for stat_name in expected_stat_names:
			assert_true(staff.stats.has(stat_name),
				"Iter %d: role %s missing stat '%s'" % [i, role_str, stat_name])
			var val: int = staff.stats[stat_name]
			assert_true(val >= 1 and val <= 10,
				"Iter %d: role %s stat '%s' = %d, expected [1, 10]" % [i, role_str, stat_name, val])


## 10.2: Primary and secondary traits must be different, both hidden.
func test_recruitment_traits_valid_and_hidden():
	seed(100002)
	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.resources = { "energia": 100, "leghe": 500, "fondi": 500, "dati": 0 }

		var role_str := _random_role_string()
		var staff: StaffData = _staff_manager.recruit(role_str)

		assert_not_null(staff,
			"Iter %d: recruit('%s') should succeed" % [i, role_str])

		# Primary != secondary
		assert_ne(staff.primary_trait, staff.secondary_trait,
			"Iter %d: primary_trait (%d) must differ from secondary_trait (%d)" % [i, staff.primary_trait, staff.secondary_trait])

		# Both traits hidden
		assert_false(staff.primary_trait_discovered,
			"Iter %d: primary_trait should be hidden at recruitment" % [i])
		assert_false(staff.secondary_trait_discovered,
			"Iter %d: secondary_trait should be hidden at recruitment" % [i])

		# Traits are valid enum values
		var valid_traits := StaffData.Trait.values()
		assert_true(staff.primary_trait in valid_traits,
			"Iter %d: primary_trait %d not a valid Trait" % [i, staff.primary_trait])
		assert_true(staff.secondary_trait in valid_traits,
			"Iter %d: secondary_trait %d not a valid Trait" % [i, staff.secondary_trait])


## 10.3: Correct Fondi cost subtracted (Pilota: 20, others: 15).
func test_recruitment_correct_funds_cost():
	seed(100003)
	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.resources = { "energia": 100, "leghe": 500, "fondi": 500, "dati": 0 }

		var role_str := _random_role_string()
		var role_enum := _role_enum_from_string(role_str)
		var expected_cost: int = StaffData.RECRUIT_COSTS[role_enum]
		var funds_before: int = GameState.resources["fondi"]
		var metal_before: int = GameState.resources["leghe"]

		var staff: StaffData = _staff_manager.recruit(role_str)
		assert_not_null(staff,
			"Iter %d: recruit('%s') should succeed" % [i, role_str])

		var funds_after: int = GameState.resources["fondi"]
		assert_eq(funds_before - funds_after, expected_cost,
			"Iter %d: role %s cost should be %d Fondi, but %d was subtracted" % [i, role_str, expected_cost, funds_before - funds_after])
		assert_eq(GameState.resources["leghe"], metal_before, "Iter %d: recruiting does not use Leghe" % i)


## 10.4: Recruitment blocked when staff >= capacity (BEDS_PER_LEVEL * sum ALLOGGI levels).
func test_recruitment_blocked_at_capacity():
	seed(100004)
	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.resources = { "energia": 100, "leghe": 5000, "fondi": 5000, "dati": 0 }

		GameState.base_graph = BaseGraph.new()
		var alloggi_level := randi_range(1, 3)
		var alloggi = RoomData.new()
		alloggi.type = RoomData.RoomType.ALLOGGI
		alloggi.level = alloggi_level
		GameState.base_graph.add_room(alloggi)

		var max_cap: int = StaffManagerScript.BEDS_PER_LEVEL * alloggi_level

		# Fill to capacity
		for j in range(max_cap):
			var s: StaffData = _staff_manager.recruit("PILOTA")
			assert_not_null(s,
				"Iter %d: recruit #%d should succeed (cap=%d)" % [i, j, max_cap])

		assert_eq(_staff_manager.get_current_count(), max_cap,
			"Iter %d: should have exactly %d staff" % [i, max_cap])

		# Next recruit should fail
		var overflow: StaffData = _staff_manager.recruit(_random_role_string())
		assert_null(overflow,
			"Iter %d: recruit should return null when at capacity %d" % [i, max_cap])


# =============================================================================
# Property 11: Vincoli di assegnazione ruolo-stanza
# Feature: mecha-base-management, Property 11: Vincoli assegnazione ruolo-stanza
# **Validates: Requirements 3.14, 3.15**
# =============================================================================

## 11.1: Tecnico_Hangar -> only HANGAR, Tecnico_Laboratorio -> only LABORATORIO.
func test_assignment_specialist_roles_restricted():
	seed(110001)
	var room_types := [
		RoomData.RoomType.GENERATORE,
		RoomData.RoomType.LABORATORIO,
		RoomData.RoomType.HANGAR,
		RoomData.RoomType.ALLOGGI,
	]

	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.resources = { "energia": 100, "leghe": 500, "fondi": 500, "dati": 0 }
		GameState.base_graph = BaseGraph.new()

		# Add ALLOGGI for capacity
		var alloggi = RoomData.new()
		alloggi.type = RoomData.RoomType.ALLOGGI
		alloggi.level = 5
		GameState.base_graph.add_room(alloggi)

		# Create one room of each type
		var room_ids := {}
		for rt in room_types:
			var room = RoomData.new()
			room.type = rt
			room.level = 1
			room.hp = 100
			room.max_hp = 100
			room_ids[rt] = GameState.base_graph.add_room(room)

		# Recruit Tecnico_Hangar
		var th: StaffData = _staff_manager.recruit("TECNICO_HANGAR")
		assert_not_null(th, "Iter %d: recruit TECNICO_HANGAR should succeed" % [i])

		# Should succeed only for HANGAR
		for rt in room_types:
			_staff_manager.unassign(th)
			var result: bool = _staff_manager.assign_to_room(th, room_ids[rt])
			if rt == RoomData.RoomType.HANGAR or rt in RoomData.CARE_ROOMS:
				assert_true(result,
					"Iter %d: TECNICO_HANGAR should be assignable to HANGAR and care rooms (%d)" % [i, rt])
			else:
				assert_false(result,
					"Iter %d: TECNICO_HANGAR should NOT be assignable to %d" % [i, rt])

		# Recruit Tecnico_Laboratorio
		var tl: StaffData = _staff_manager.recruit("TECNICO_LABORATORIO")
		assert_not_null(tl, "Iter %d: recruit TECNICO_LABORATORIO should succeed" % [i])

		# Should succeed only for LABORATORIO
		for rt in room_types:
			_staff_manager.unassign(tl)
			var result: bool = _staff_manager.assign_to_room(tl, room_ids[rt])
			if rt == RoomData.RoomType.LABORATORIO or rt in RoomData.CARE_ROOMS:
				assert_true(result,
					"Iter %d: TECNICO_LABORATORIO should be assignable to LABORATORIO and care rooms (%d)" % [i, rt])
			else:
				assert_false(result,
					"Iter %d: TECNICO_LABORATORIO should NOT be assignable to %d" % [i, rt])


## 11.2: Manutentore_Base -> only damaged rooms.
func test_assignment_manutentore_damaged_only():
	seed(110002)
	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.resources = { "energia": 100, "leghe": 500, "fondi": 500, "dati": 0 }
		GameState.base_graph = BaseGraph.new()

		# Add ALLOGGI for capacity
		var alloggi = RoomData.new()
		alloggi.type = RoomData.RoomType.ALLOGGI
		alloggi.level = 5
		GameState.base_graph.add_room(alloggi)

		# Create a random room type
		# Stanze che il Manutentore non fa funzionare: ci entra solo per ripararle
		# (Generatore, Fonderia e Deposito Scorie sono le sue stanze di lavoro)
		var room_types := [RoomData.RoomType.LABORATORIO, RoomData.RoomType.HANGAR]
		var rt = room_types[randi() % room_types.size()]

		# Healthy room
		var healthy_room = RoomData.new()
		healthy_room.type = rt
		healthy_room.level = 1
		healthy_room.hp = 100
		healthy_room.max_hp = 100
		var healthy_id: int = GameState.base_graph.add_room(healthy_room)

		# Damaged room (hp < max_hp)
		var damaged_room = RoomData.new()
		damaged_room.type = rt
		damaged_room.level = 1
		damaged_room.max_hp = 100
		damaged_room.hp = randi_range(1, 99)
		var damaged_id: int = GameState.base_graph.add_room(damaged_room)

		var mb: StaffData = _staff_manager.recruit("MANUTENTORE_BASE")
		assert_not_null(mb, "Iter %d: recruit MANUTENTORE_BASE should succeed" % [i])

		# Should fail on healthy room
		var result_healthy: bool = _staff_manager.assign_to_room(mb, healthy_id)
		assert_false(result_healthy,
			"Iter %d: MANUTENTORE_BASE should NOT be assignable to healthy room (hp=%d/%d)" % [i, healthy_room.hp, healthy_room.max_hp])

		# Should succeed on damaged room
		var result_damaged: bool = _staff_manager.assign_to_room(mb, damaged_id)
		assert_true(result_damaged,
			"Iter %d: MANUTENTORE_BASE should be assignable to damaged room (hp=%d/%d)" % [i, damaged_room.hp, damaged_room.max_hp])


## 11.3: Addetto_Sicurezza -> any room, Pilota -> any room.
func test_assignment_addetto_and_pilota_any_room():
	seed(110003)
	var room_types := [
		RoomData.RoomType.GENERATORE,
		RoomData.RoomType.LABORATORIO,
		RoomData.RoomType.HANGAR,
		RoomData.RoomType.ALLOGGI,
	]

	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.resources = { "energia": 100, "leghe": 500, "fondi": 500, "dati": 0 }
		GameState.base_graph = BaseGraph.new()

		# Add ALLOGGI for capacity
		var alloggi = RoomData.new()
		alloggi.type = RoomData.RoomType.ALLOGGI
		alloggi.level = 5
		GameState.base_graph.add_room(alloggi)

		# Pick a random room type
		var rt = room_types[randi() % room_types.size()]
		var room = RoomData.new()
		room.type = rt
		room.level = 1
		room.hp = 100
		room.max_hp = 100
		var room_id: int = GameState.base_graph.add_room(room)

		# Addetto_Sicurezza should be assignable to any room
		var as_staff: StaffData = _staff_manager.recruit("ADDETTO_SICUREZZA")
		assert_not_null(as_staff, "Iter %d: recruit ADDETTO_SICUREZZA should succeed" % [i])
		var result_as: bool = _staff_manager.assign_to_room(as_staff, room_id)
		assert_true(result_as,
			"Iter %d: ADDETTO_SICUREZZA should be assignable to room type %d" % [i, rt])

		# Pilota should be assignable to any room
		var pilota: StaffData = _staff_manager.recruit("PILOTA")
		assert_not_null(pilota, "Iter %d: recruit PILOTA should succeed" % [i])
		_staff_manager.unassign(as_staff)
		var result_p: bool = _staff_manager.assign_to_room(pilota, room_id)
		assert_true(result_p,
			"Iter %d: PILOTA should be assignable to room type %d" % [i, rt])


# =============================================================================
# Property 12: Scoperta progressiva del Carattere
# Feature: mecha-base-management, Property 12: Scoperta progressiva Carattere
# **Validates: Requirements 10.1, 10.2, 10.4, 10.5, 10.6, 10.7, 3.13**
# =============================================================================

## 12.1: Discovery thresholds: <3 both hidden, 3-5 primary visible, >=6 both visible.
func test_character_discovery_thresholds():
	seed(120001)
	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.resources = { "energia": 100, "leghe": 500, "fondi": 500, "dati": 0 }

		var role_str := _random_role_string()
		var staff: StaffData = _staff_manager.recruit(role_str)
		assert_not_null(staff, "Iter %d: recruit should succeed" % [i])

		# Random work_cycles in [0, 10]
		var cycles := randi_range(0, 10)
		staff.work_cycles = cycles

		# Record original traits before discovery
		var original_primary: StaffData.Trait = staff.primary_trait
		var original_secondary: StaffData.Trait = staff.secondary_trait

		_staff_manager.check_character_discovery(staff)

		if cycles < 3:
			assert_false(staff.primary_trait_discovered,
				"Iter %d: cycles=%d (<3), primary should be hidden" % [i, cycles])
			assert_false(staff.secondary_trait_discovered,
				"Iter %d: cycles=%d (<3), secondary should be hidden" % [i, cycles])
		elif cycles >= 3 and cycles < 6:
			assert_true(staff.primary_trait_discovered,
				"Iter %d: cycles=%d (3-5), primary should be visible" % [i, cycles])
			assert_false(staff.secondary_trait_discovered,
				"Iter %d: cycles=%d (3-5), secondary should be hidden" % [i, cycles])
		else:  # cycles >= 6
			assert_true(staff.primary_trait_discovered,
				"Iter %d: cycles=%d (>=6), primary should be visible" % [i, cycles])
			assert_true(staff.secondary_trait_discovered,
				"Iter %d: cycles=%d (>=6), secondary should be visible" % [i, cycles])

		# Traits themselves must never change (immutability)
		assert_eq(staff.primary_trait, original_primary,
			"Iter %d: primary_trait must not change after discovery" % [i])
		assert_eq(staff.secondary_trait, original_secondary,
			"Iter %d: secondary_trait must not change after discovery" % [i])


## 12.2: Discovery is monotonic - once discovered, traits stay discovered.
func test_character_discovery_monotonic():
	seed(120002)
	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.resources = { "energia": 100, "leghe": 500, "fondi": 500, "dati": 0 }

		var role_str := _random_role_string()
		var staff: StaffData = _staff_manager.recruit(role_str)
		assert_not_null(staff, "Iter %d: recruit should succeed" % [i])

		# Simulate progressive work cycles
		var max_cycles := randi_range(0, 10)
		for c in range(max_cycles + 1):
			staff.work_cycles = c
			_staff_manager.check_character_discovery(staff)

			# Once primary is discovered, it stays discovered
			if c >= 3:
				assert_true(staff.primary_trait_discovered,
					"Iter %d: at cycle %d (>=3), primary must remain discovered" % [i, c])
			# Once secondary is discovered, it stays discovered
			if c >= 6:
				assert_true(staff.secondary_trait_discovered,
					"Iter %d: at cycle %d (>=6), secondary must remain discovered" % [i, c])


# =============================================================================
# Nomi del personale univoci, anche oltre l'esaurimento della lista
# =============================================================================

func test_recruited_names_are_unique():
	seed(130001)
	for i in range(10):
		GameState.staff = []
		GameState.resources["fondi"] = 100000
		# 6 Alloggi Lv5 → capacità 60, oltre i 24 nomi della lista
		for j in range(5):
			var alloggi = RoomData.new()
			alloggi.type = RoomData.RoomType.ALLOGGI
			alloggi.level = 5
			GameState.base_graph.add_room(alloggi)

		var names := {}
		for j in range(StaffManager.STAFF_NAMES.size() + 20):
			var staff: StaffData = _staff_manager.recruit(_random_role_string())
			assert_not_null(staff, "Iter %d: recruit %d should succeed" % [i, j])
			assert_false(names.has(staff.name),
				"Iter %d: name '%s' should not be reused" % [i, staff.name])
			names[staff.name] = true

		# Ripulisce gli alloggi extra per l'iterazione successiva
		GameState.base_graph = BaseGraph.new()
		var base_alloggi = RoomData.new()
		base_alloggi.type = RoomData.RoomType.ALLOGGI
		base_alloggi.level = 5
		GameState.base_graph.add_room(base_alloggi)
