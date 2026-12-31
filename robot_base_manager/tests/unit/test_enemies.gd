# test_enemies.gd - Unit test di famiglie, nemesi ed evoluzione darwiniana (GDD §1.1, §6.1)
extends GutTest

var _bm: BaseManager
var _sm: StaffManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	GameState.adaptations = []
	GameState.tactics_history = []
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	for i in range(2):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for i in range(3):
		var p := _sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		_sm.assign_to_robot(p)


func _encounter(family: String, nemesis: bool = false) -> void:
	var ability := ""
	var name: String = EnemyData.FAMILIES[family]["name"] if EnemyData.FAMILIES.has(family) else family
	if nemesis:
		ability = family
	GameState.next_enemy = { "family": family, "name": name, "nemesis": nemesis, "ability": ability, "level": 1 }


func _combat() -> CombatManager:
	var cm := CombatManager.new()
	add_child_autofree(cm)
	assert_true(cm.start_combat())
	return cm


func _neutral() -> CombatManager:
	GameState.next_enemy = {}
	return _combat()


# --- Pianificazione ---

func test_plan_next_picks_nemesis_or_family():
	GameState.next_enemy = {}      # la nemesi non torna due volte di fila, e la prima è a caso
	var e := EnemyManager.plan_next([0.0])
	assert_true(e["nemesis"])
	assert_eq(e["name"], "Divoratori", "Nucleare's nemesis")
	e = EnemyManager.plan_next([0.9, 0.0])
	assert_false(e["nemesis"])
	assert_true(EnemyData.FAMILIES.has(e["family"]))
	assert_eq(GameState.next_enemy, e)
	_bm.build_room(RoomData.RoomType.RADAR, Vector2i.ZERO)
	assert_string_contains(EnemyManager.intelligence_report(), e["name"])


func test_every_thesis_has_a_nemesis():
	for thesis in GameData.EnergyType.values():
		assert_true(EnemyData.NEMESES.has(thesis), "Thesis %d" % thesis)


# --- Famiglie ---

func test_family_stats():
	var base_boss: Dictionary = _neutral().boss
	_encounter("corazzati")
	var armored := _combat()
	assert_eq(armored.boss["defense"], int(base_boss["defense"] * 1.5))
	assert_eq(armored.boss["max_hp"], int(base_boss["max_hp"] * 0.8))


func test_fast_enemies_deny_initiative():
	_encounter("veloci")
	var cm := CombatManager.new()
	add_child_autofree(cm)
	cm.start_combat(ScrambleTime.Zone.VERDE)
	assert_false(cm.resolve_shooter_turn("attacca")["initiative"])


func test_regenerating_enemies_heal():
	_encounter("rigeneranti")
	var cm := _combat()
	cm._transition_to_robot()
	cm.boss["hp"] = 50
	cm.resolve_robot_turn("scudo_energetico")
	assert_gt(cm.boss["hp"], 50)


# --- Nemesi ---

func test_swarm_doubles_enemies():
	var neutral := _neutral().enemies.size()
	GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA
	_encounter("sciame", true)
	var swarm := _combat()
	assert_eq(swarm.enemies.size(), neutral * 2)


func test_vampires_follow_day_and_night():
	GameState.energy_type = GameData.EnergyType.FOTONICA
	var base_attack: int = _neutral().boss["attack"]
	_encounter("vampiri", true)
	GameState.day_cycle = GameData.DAY_CYCLES   # notte
	assert_eq(_combat().boss["attack"], int(base_attack * CombatManager.VAMPIRE_NIGHT))
	GameState.day_cycle = 0
	assert_eq(_combat().boss["attack"], int(base_attack * CombatManager.VAMPIRE_DAY))


func test_devourers_and_ferrophages_eat_resources():
	_encounter("divoratori", true)
	var cm := _combat()
	cm._enemy_hit(10, [])
	assert_eq(GameState.resources["energia"], 1000 - CombatManager.DEVOURER_ENERGY)
	assert_eq(GameState.scorie, 1)
	GameState.energy_type = GameData.EnergyType.MAGNETICA
	_encounter("ferrofagi", true)
	cm = _combat()
	var leghe: int = GameState.resources["leghe"]
	cm._enemy_hit(10, [])
	assert_eq(GameState.resources["leghe"], leghe - CombatManager.FERROPHAGE_ALLOYS)


func test_specters_stress_pilots():
	GameState.energy_type = GameData.EnergyType.PSICOTRONICA
	_encounter("spettri", true)
	var cm := _combat()
	var pilot: StaffData = GameState.staff[0]
	cm._enemy_hit(10, [pilot])
	assert_eq(pilot.stress, CombatManager.SPECTER_STRESS)


func test_travelers_hit_the_base():
	GameState.energy_type = GameData.EnergyType.QUANTISTICA
	_encounter("viaggiatori", true)
	var cm := _combat()
	assert_false(cm._enemy_hit(7, []))
	assert_false(cm._enemy_hit(7, []))
	assert_true(cm._enemy_hit(7, []), "Every third attack teleports into the base")
	assert_eq(cm.base_hits, 7)


func test_scraps_follow_the_enemy():
	_encounter("corazzati")
	var scraps := EnemyManager.scraps_for(GameState.next_enemy)
	assert_eq(scraps[0]["type"], TechData.Branch.ROBOTICA)
	assert_eq(scraps[0]["level"], 1)
	GameState.energy_type = GameData.EnergyType.MAGNETICA
	_encounter("ferrofagi", true)
	scraps = EnemyManager.scraps_for(GameState.next_enemy)
	assert_eq(scraps.size(), StoryData.FIGHT_WEIGHT + 1, "Ferrofagi leave one more scrap")
	assert_eq(scraps[0]["level"], 2, "Nemesis scrap is one level higher")


# --- Evoluzione darwiniana ---

func test_adaptations_follow_tactics():
	EnemyManager.record_combat({ "maglio_perforante": 6, "scudo_energetico": 2, "attacca": 5 })
	assert_true(EnemyManager.has_adaptation("corazza_ablativa"), "Hammer used in 75% of robot commands")
	assert_false(EnemyManager.has_adaptation("perforanti"))
	EnemyManager.record_combat({ "difendi": 20, "scudo_energetico": 10 })
	assert_true(EnemyManager.has_adaptation("perforanti"), "Turtle tactics")
	assert_false(EnemyManager.has_adaptation("corazza_ablativa"), "Hammer no longer dominant")


func test_adaptations_fade_after_three_combats():
	EnemyManager.record_combat({ "concentra_fuoco": 10 })
	assert_true(EnemyManager.has_adaptation("formazioni_disperse"))
	for i in range(EnemyManager.HISTORY_SIZE):
		EnemyManager.record_combat({ "attacca": 10 })
	assert_false(EnemyManager.has_adaptation("formazioni_disperse"), "Forgotten after 3 different combats")


func test_adaptation_effects():
	var cm := _neutral()
	cm._transition_to_robot()
	cm.boss["hp"] = 100000
	seed(1)
	var normal: int = cm.resolve_robot_turn("maglio_perforante")["dealt"]
	GameState.adaptations = ["corazza_ablativa"] as Array[String]
	seed(1)
	assert_lt(cm.resolve_robot_turn("maglio_perforante")["dealt"], normal, "Ablative armor")

	GameState.adaptations = ["disturbatori"] as Array[String]
	assert_eq(cm.crew_affinity(), float(RelationsManager.DEFAULT), "No affinity bonus")

	GameState.adaptations = ["formazioni_disperse"] as Array[String]
	var dispersed := _combat()
	assert_eq(dispersed.enemies.size(), int(ceil(3 * CombatManager.DISPERSED_COUNT)))


func test_combat_records_commands_and_plans_next():
	var cm := _neutral()
	cm.resolve_shooter_turn("concentra_fuoco")
	cm.resolve_shooter_turn("concentra_fuoco")
	assert_eq(cm.command_log["concentra_fuoco"], 2)
	cm.current_phase = CombatManager.CombatPhase.ROBOT
	cm.boss["level"] = 1
	cm._end_combat(true)
	assert_eq(GameState.tactics_history.size(), 1)
	assert_true(EnemyManager.has_adaptation("formazioni_disperse"))
	assert_false(GameState.next_enemy.is_empty(), "Next enemy planned")
	assert_eq(GameState.next_enemy["level"], EnemyManager.level_for(1), "Level follows the curve")


func test_enemy_state_survives_serialization():
	var sm := SaveManager.new()
	add_child_autofree(sm)
	EnemyManager.record_combat({ "maglio_perforante": 5 })
	_encounter("veloci")
	var data = JSON.parse_string(JSON.stringify(sm.serialize_state()))
	GameState.next_enemy = {}
	GameState.adaptations = []
	GameState.tactics_history = []
	assert_true(sm.deserialize_state(data))
	assert_eq(GameState.next_enemy["family"], "veloci")
	assert_true(EnemyManager.has_adaptation("corazza_ablativa"))
	assert_eq(GameState.tactics_history[0]["maglio_perforante"], 5)
