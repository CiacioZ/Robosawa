# test_combat_properties.gd - Property tests per il sistema di combattimento
# Feature: mecha-base-management, Properties 25-29
extends GutTest

const ITERATIONS := 100
const CombatManagerScript = preload("res://scripts/managers/combat_manager.gd")

var _cm: Node


func before_each():
	GameState.base_graph = BaseGraph.new()
	GameState.staff = []
	GameState.relations = {}
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	GameState.armonia = 50
	GameState.combat_count = 0
	GameState.robot = RobotData.new()
	GameState.robot.archetype = GameData.RobotArchetype.SQUADRA_COMBINATA
	GameState.robot.attacco = 5
	GameState.robot.difesa = 5
	GameState.robot.velocita = 5
	GameState.robot.hp = 100
	GameState.robot.max_hp = 100
	GameState.robot.assigned_pilots = []
	_cm = CombatManagerScript.new()
	add_child_autofree(_cm)


func _create_pilot(id: int) -> StaffData:
	var s := StaffData.new()
	s.id = id
	s.role = StaffData.Role.PILOTA
	s.stats = { "attacco": randi_range(1, 10), "difesa": randi_range(1, 10), "tecnica": randi_range(1, 10) }
	s.primary_trait = StaffData.Trait.AGGRESSIVO
	s.secondary_trait = StaffData.Trait.COOPERATIVO
	s.assigned_to_robot = true
	GameState.staff.append(s)
	return s


## Tecnici Hangar assegnati a un Hangar (lancio componenti del Modulare Magnetico).
func _add_launch_crew(count: int) -> void:
	var hangar := RoomData.new()
	hangar.type = RoomData.RoomType.HANGAR
	var hangar_id := GameState.base_graph.add_room(hangar)
	for j in range(count):
		var t := StaffData.new()
		t.id = 100 + j
		t.role = StaffData.Role.TECNICO_HANGAR
		t.assigned_room_id = hangar_id
		GameState.staff.append(t)


# =============================================================================
# Property 25: Formule ricompense e costi combattimento
# **Validates: Requirements 5.17, 5.18, 5.19**
# =============================================================================

func test_combat_rewards_formula():
	seed(250001)
	for i in range(ITERATIONS):
		var level := randi_range(1, 20)
		var rewards: Dictionary = _cm._calculate_rewards(level)

		assert_eq(rewards["leghe"], (10 + 5 * level) * StoryData.FIGHT_WEIGHT,
			"Iter %d: leghe reward should be (10 + 5*L) × weight" % [i])
		assert_eq(rewards["dati"], (5 + 3 * level) * StoryData.FIGHT_WEIGHT,
			"Iter %d: dati reward should be (5 + 3*L) × weight" % [i])


func test_combat_defeat_cost_robot_phase():
	seed(250002)
	for i in range(ITERATIONS):
		var max_hp := randi_range(50, 500)
		GameState.robot.max_hp = max_hp

		var cost: int = _cm._calculate_repair_cost("robot")
		assert_eq(cost, int(max_hp * 0.30),
			"Iter %d: robot phase defeat cost should be 30%% max HP" % [i])


func test_combat_defeat_cost_shooter_phase():
	seed(250003)
	for i in range(ITERATIONS):
		var max_hp := randi_range(50, 500)
		GameState.robot.max_hp = max_hp

		var cost: int = _cm._calculate_repair_cost("shooter")
		assert_eq(cost, int(max_hp * 0.20),
			"Iter %d: shooter phase defeat cost should be 20%% max HP" % [i])


# =============================================================================
# Property 26: Efficacia comandi tattici basata su Carattere e Armonia
# **Validates: Requirements 5.23, 5.24, 5.25, 5.26**
# =============================================================================

func test_command_trait_compatibility():
	seed(260001)
	for i in range(ITERATIONS):
		var pilot := StaffData.new()
		pilot.id = 0
		pilot.role = StaffData.Role.PILOTA
		pilot.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }

		# Aggressive pilot with aggressive command → +20%
		pilot.primary_trait = StaffData.Trait.AGGRESSIVO
		pilot.secondary_trait = StaffData.Trait.COOPERATIVO
		var result: Dictionary = _cm.issue_tactical_command(pilot, "attacca")
		assert_true(result["effectiveness"] > 1.0,
			"Iter %d: aggressive pilot + attack command should have bonus" % [i])

		# Prudent pilot with defensive command → +20%
		pilot.primary_trait = StaffData.Trait.PRUDENTE
		pilot.secondary_trait = StaffData.Trait.COOPERATIVO
		result = _cm.issue_tactical_command(pilot, "difendi")
		assert_true(result["effectiveness"] > 1.0,
			"Iter %d: prudent pilot + defend command should have bonus" % [i])

		# Aggressive pilot with defensive command → -30%
		pilot.primary_trait = StaffData.Trait.AGGRESSIVO
		pilot.secondary_trait = StaffData.Trait.COOPERATIVO
		result = _cm.issue_tactical_command(pilot, "difendi")
		assert_true(result["effectiveness"] < 1.0,
			"Iter %d: aggressive pilot + defend command should have malus" % [i])


func test_command_harmony_modifier():
	seed(260002)
	for i in range(ITERATIONS):
		var pilot := StaffData.new()
		pilot.id = 0
		pilot.role = StaffData.Role.PILOTA
		pilot.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		pilot.primary_trait = StaffData.Trait.COOPERATIVO
		pilot.secondary_trait = StaffData.Trait.SOLITARIO

		# High harmony → +15%
		GameState.armonia = randi_range(76, 100)
		var result_high: Dictionary = _cm.issue_tactical_command(pilot, "attacca")

		# Low harmony → -20%
		GameState.armonia = randi_range(0, 24)
		var result_low: Dictionary = _cm.issue_tactical_command(pilot, "attacca")

		assert_true(result_high["effectiveness"] > result_low["effectiveness"],
			"Iter %d: high harmony should give better effectiveness than low" % [i])


# =============================================================================
# Property 27: Verifica piloti per avvio combattimento
# **Validates: Requirements 5.1, 5.2**
# =============================================================================

func test_combat_requires_exact_pilots():
	seed(270001)
	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.robot.assigned_pilots = []

		var archetype_values = GameData.RobotArchetype.values()
		var arch = archetype_values[randi() % archetype_values.size()]
		GameState.robot.archetype = arch
		var required: int = GameData.ARCHETYPE_PILOTS[arch]
		GameState.base_graph = BaseGraph.new()

		# With fewer pilots than required → should fail
		var fewer := randi_range(0, maxi(required - 1, 0))
		GameState.robot.assigned_pilots = []
		for j in range(fewer):
			var p := _create_pilot(j)
			GameState.robot.assigned_pilots.append(p.id)

		var started: bool = _cm.start_combat()
		if fewer != required:
			assert_false(started,
				"Iter %d: combat should not start with %d/%d pilots" % [i, fewer, required])

		# Reset and try with exact pilots
		GameState.staff = []
		GameState.robot.assigned_pilots = []
		for j in range(required):
			var p := _create_pilot(j)
			GameState.robot.assigned_pilots.append(p.id)

		_cm.current_phase = CombatManager.CombatPhase.NONE
		var support: int = GameData.ARCHETYPE_SUPPORT[arch]
		if support > 0:
			# Modulare Magnetico: senza Tecnici di lancio non parte
			assert_false(_cm.start_combat(), "Iter %d: no launch crew → no combat" % i)
			_add_launch_crew(support)
		started = _cm.start_combat()
		assert_true(started,
			"Iter %d: combat should start with exactly %d pilots" % [i, required])

		# Reset phase for next iteration
		_cm.current_phase = CombatManager.CombatPhase.NONE
		_cm.navicelle.clear()
		_cm.enemies.clear()


# =============================================================================
# Property 28: Difficoltà crescente dei nemici
# **Validates: Requisito 5.3**
# =============================================================================

func test_enemy_difficulty_scaling():
	# Il livello cresce come 1 + k√vittorie: mai in calo, e in salita su intervalli ampi
	seed(280001)
	for i in range(ITERATIONS):
		var c1 := randi_range(0, 60)
		var c2 := randi_range(c1 + 1, c1 + 40)

		GameState.combat_count = c1
		_cm._generate_enemies()
		var before := { "hp": _cm.boss["hp"], "attack": _cm.boss["attack"], "defense": _cm.boss["defense"],
			"enemies": _cm.enemies.size(), "level": _cm.boss["level"] }

		GameState.combat_count = c2
		_cm._generate_enemies()
		var after := { "hp": _cm.boss["hp"], "attack": _cm.boss["attack"], "defense": _cm.boss["defense"],
			"enemies": _cm.enemies.size(), "level": _cm.boss["level"] }

		for key in before:
			assert_true(after[key] >= before[key], "Iter %d: %s never decreases (%d → %d victories)" % [i, key, c1, c2])
		if after["level"] > before["level"]:
			assert_gt(after["hp"], before["hp"], "Iter %d: a higher level means a stronger boss" % i)
			assert_gt(after["enemies"], before["enemies"], "Iter %d: and more enemies" % i)


func test_enemy_level_curve():
	assert_eq(EnemyManager.level_for(0), 1)
	assert_gt(EnemyManager.level_for(StoryData.ACT1_VICTORIES), EnemyManager.level_for(0))
	# Rendimenti decrescenti: le prime vittorie alzano il livello più delle ultime
	var early := EnemyManager.level_for(7) - EnemyManager.level_for(0)
	var late := EnemyManager.level_for(32) - EnemyManager.level_for(25)
	assert_gt(early, late)
	assert_lt(EnemyManager.level_for(32), 30, "A 3-hour game stays winnable")


# =============================================================================
# Property 29: Statistiche Robot ridotte per navicelle perse
# **Validates: Requisito 5.11**
# =============================================================================

func test_reduced_robot_stats_proportional():
	seed(290001)
	for i in range(ITERATIONS):
		GameState.staff = []
		GameState.robot.assigned_pilots = []

		# Use THREE_VEHICLES (3 pilots)
		GameState.robot.archetype = GameData.RobotArchetype.SQUADRA_COMBINATA
		var attacco := randi_range(5, 30)
		var difesa := randi_range(5, 30)
		var velocita := randi_range(5, 30)
		var max_hp := randi_range(50, 300)
		GameState.robot.attacco = attacco
		GameState.robot.difesa = difesa
		GameState.robot.velocita = velocita
		GameState.robot.max_hp = max_hp

		# Create 3 pilots
		for j in range(3):
			var p := _create_pilot(j)
			GameState.robot.assigned_pilots.append(p.id)

		# Start combat to create navicelle
		_cm.start_combat()

		# Kill some navicelle randomly
		var to_kill := randi_range(0, 2)
		for j in range(to_kill):
			if j < _cm.navicelle.size():
				_cm.navicelle[j]["hp"] = 0

		var surviving: int = _cm.navicelle.filter(func(n): return n["hp"] > 0).size()
		var ratio := float(surviving) / 3.0

		var stats: Dictionary = _cm.get_reduced_robot_stats()

		assert_eq(stats["attacco"], int(attacco * ratio),
			"Iter %d: attacco should be proportionally reduced" % [i])
		assert_eq(stats["difesa"], int(difesa * ratio),
			"Iter %d: difesa should be proportionally reduced" % [i])
		assert_eq(stats["velocita"], int(velocita * ratio),
			"Iter %d: velocita should be proportionally reduced" % [i])
		assert_eq(stats["hp"], int(max_hp * ratio),
			"Iter %d: hp should be proportionally reduced" % [i])

		# Reset for next iteration
		_cm.current_phase = CombatManager.CombatPhase.NONE
		_cm.navicelle.clear()
		_cm.enemies.clear()
