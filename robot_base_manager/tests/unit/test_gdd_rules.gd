# test_gdd_rules.gd - Unit test delle regole allineate al GDD
# Sanità Mentale, Fondi e stipendi, effetti di combattimento delle Tesi, effetti dei Biomi.
extends GutTest

var _sanity: SanityManager
var _rm: ResourceManager
var _cm: CombatManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_sanity = SanityManager.new()
	add_child_autofree(_sanity)
	_rm = ResourceManager.new()
	add_child_autofree(_rm)
	_cm = CombatManager.new()
	add_child_autofree(_cm)


func _add_staff(count: int) -> void:
	for i in range(count):
		var s := StaffData.new()
		s.id = i
		s.role = StaffData.Role.PILOTA
		s.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		GameState.staff.append(s)


# --- Sanità Mentale ---

func test_sanity_recovers_when_calm_and_paid():
	GameState.sanita = 60
	GameState.armonia = 50
	_sanity.on_cycle(true)
	assert_eq(GameState.sanita, 60 + SanityManager.CALM_RECOVERY)


func test_unpaid_salaries_and_low_harmony_cost_sanity():
	GameState.sanita = 60
	GameState.armonia = 10
	GameState.unpaid_staff = [1, 2]
	_sanity.on_cycle(false)
	assert_eq(GameState.sanita, 60 - SanityManager.UNPAID_SALARY_LOSS - SanityManager.LOW_HARMONY_LOSS,
		"A strike costs the same however many strike")


func test_combat_stress():
	GameState.sanita = 50
	_sanity.on_combat_ended(true)
	assert_eq(GameState.sanita, 50 - SanityManager.VICTORY_STRESS)
	_sanity.on_combat_ended(false)
	assert_eq(GameState.sanita, 50 - SanityManager.VICTORY_STRESS - SanityManager.DEFEAT_STRESS)


func test_mutiny_fires_once_at_zero():
	GameState.sanita = SanityManager.UNPAID_SALARY_LOSS
	GameState.unpaid_staff = [1, 2, 3, 4, 5]
	watch_signals(_sanity)
	_sanity.on_cycle(false)
	assert_eq(GameState.sanita, 0, "Sanità is clamped at 0")
	assert_signal_emit_count(_sanity, "mutiny", 1)
	assert_true(_sanity.is_mutiny())
	_sanity.on_cycle(false)
	assert_signal_emit_count(_sanity, "mutiny", 1, "Mutiny is not repeated")


func test_sanity_clamped_at_100():
	GameState.sanita = 100
	_sanity.on_cycle(true)
	assert_eq(GameState.sanita, 100)


# --- Fondi e stipendi ---

func test_payroll_adds_funding_and_pays_salaries():
	_add_staff(3)
	GameState.resources["fondi"] = 10
	assert_true(_rm.process_payroll())
	assert_eq(GameState.resources["fondi"],
		10 + WorldManager.funding() - 3 * StaffData.SALARY_PER_CYCLE, "Funding comes from the regions")


func test_payroll_unpaid_when_funds_short():
	_add_staff(WorldManager.funding() + 2)
	GameState.resources["fondi"] = 0
	assert_false(_rm.process_payroll(), "Salaries exceed funds")
	assert_eq(GameState.resources["fondi"], 0, "Whoever can be paid is paid")
	assert_eq(GameState.unpaid_staff.size(), 2, "The others stay unpaid")


func test_victory_rewards_funds():
	var rewards := _cm._calculate_rewards(3)
	assert_eq(rewards["fondi"], (15 + 5 * 3) * StoryData.FIGHT_WEIGHT)


# --- Effetti di combattimento delle Tesi ---

func test_nucleare_deals_more_damage():
	GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA
	var base_damage: int = _cm.issue_robot_command("maglio_perforante")["damage"]
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	assert_eq(_cm.issue_robot_command("maglio_perforante")["damage"], int(base_damage * 1.25))


func test_fotonica_and_quantistica_boost_stats():
	GameState.robot.difesa = 10
	GameState.robot.velocita = 10
	GameState.energy_type = GameData.EnergyType.FOTONICA
	assert_almost_eq(_cm.get_combat_stat("difesa"), 13.0, 0.001)
	assert_almost_eq(_cm.get_combat_stat("velocita"), 10.0, 0.001)
	GameState.energy_type = GameData.EnergyType.QUANTISTICA
	assert_almost_eq(_cm.get_combat_stat("difesa"), 10.0, 0.001)
	assert_almost_eq(_cm.get_combat_stat("velocita"), 13.0, 0.001)


## Turno col Boss a stato fissato: ritorna { taken, regen, hp }.
func _boss_turn(thesis: GameData.EnergyType) -> Dictionary:
	GameState.energy_type = thesis
	_add_staff(3)
	GameState.robot.assigned_pilots = [0, 1, 2]
	_cm.navicelle = []
	for s in GameState.staff:
		_cm.navicelle.append({ "pilot": s, "hp": 50, "max_hp": 50, "stats": s.stats })
	_cm.boss = { "hp": 10000, "max_hp": 10000, "attack": 60, "defense": 10, "level": 1 }
	_cm.current_phase = CombatManager.CombatPhase.ROBOT
	GameState.robot.hp = 50
	var result := _cm.resolve_robot_turn("scudo_energetico")
	return { "taken": result["taken"], "regen": result.get("regen", 0), "hp": GameState.robot.hp }


func test_psicotronica_takes_less_damage():
	var normal := _boss_turn(GameData.EnergyType.NUCLEARE)
	GameState.staff = []
	var evasive := _boss_turn(GameData.EnergyType.PSICOTRONICA)
	assert_lt(evasive["taken"], normal["taken"], "Psicotronica evades part of the damage")


func test_xenobiologia_regenerates():
	var turn := _boss_turn(GameData.EnergyType.XENOBIOLOGIA)
	assert_gt(turn["regen"], 0, "Xeno-Biologia regenerates every boss turn")
	assert_eq(turn["hp"], 50 - turn["taken"] + turn["regen"])


# --- Effetti dei Biomi ---

func test_biome_damage_and_repair_multipliers():
	assert_almost_eq(GameData.base_damage_multiplier(GameData.BaseType.MONTAGNA), 0.7, 0.001)
	assert_almost_eq(GameData.base_damage_multiplier(GameData.BaseType.STAZIONE_SPAZIALE), 1.25, 0.001)
	assert_almost_eq(GameData.base_damage_multiplier(GameData.BaseType.GEOFRONT), 1.0, 0.001)
	assert_almost_eq(GameData.repair_multiplier(GameData.BaseType.SOTTOMARINO), 0.6, 0.001)
	assert_almost_eq(GameData.repair_multiplier(GameData.BaseType.MONTAGNA), 1.0, 0.001)


func test_sottomarino_repairs_slower():
	var dm := DamageManager.new()
	add_child_autofree(dm)
	var room := RoomData.new()
	room.type = RoomData.RoomType.LABORATORIO
	room.hp = 10
	var room_id := GameState.base_graph.add_room(room)
	var m := StaffData.new()
	m.role = StaffData.Role.MANUTENTORE_BASE
	m.stats = { "riparazione": 10 }
	m.assigned_room_id = room_id
	GameState.staff.append(m)

	GameState.base_type = GameData.BaseType.GEOFRONT
	dm._tick_repairs()
	assert_eq(room.hp, 10 + 15, "Normal repair: riparazione × 1.5")
	GameState.base_type = GameData.BaseType.SOTTOMARINO
	dm._tick_repairs()
	assert_eq(room.hp, 25 + 9, "Sottomarino: 40% slower")


func test_fortezza_room_limit():
	var eh := ErrorHandler.new()
	add_child_autofree(eh)
	GameState.base_type = GameData.BaseType.FORTEZZA_ITINERANTE
	assert_true(eh.check_room_limit(GameData.FORTEZZA_MAX_ROOMS - 1))
	assert_false(eh.check_room_limit(GameData.FORTEZZA_MAX_ROOMS))
	GameState.base_type = GameData.BaseType.MONTAGNA
	assert_true(eh.check_room_limit(100), "Other biomes have no limit")


func test_the_words_match_the_numbers_of_the_fortress():
	var grid := BaseLayout.FORTEZZA_GRID_SIZE
	var limit := "%d stanze" % GameData.FORTEZZA_MAX_ROOMS
	var words: String = GameData.BASE_DESCRIPTIONS[GameData.BaseType.FORTEZZA_ITINERANTE]
	assert_string_contains(words, "%d × %d" % [grid.x, grid.y])
	assert_string_contains(words, limit)
	GameState.base_type = GameData.BaseType.FORTEZZA_ITINERANTE
	var page: Array = ManualPages.all().filter(func(p): return p["id"] == "luogo")
	assert_string_contains(page[0]["text"], "%d piani" % grid.y)
	assert_string_contains(page[0]["text"], limit)


# --- Archetipi ---

func test_archetype_starting_stats_and_pilots():
	var titano := RobotData.create(GameData.RobotArchetype.TITANO_SOLITARIO)
	assert_eq(titano.get_required_pilots(), 1)
	assert_eq(titano.max_hp, 130)
	var modulare := RobotData.create(GameData.RobotArchetype.MODULARE_MAGNETICO)
	assert_eq(modulare.get_crew_size(), 1 + 2, "1 pilot + 2 launch technicians")
	for n in [1, 3, 4, 5, 9]:
		var squadra := RobotData.create(GameData.RobotArchetype.SQUADRA_COMBINATA, n)
		assert_eq(squadra.get_required_pilots(), clampi(n, 3, 5), "Squadra pilots clamped to 3-5")
	assert_eq(RobotData.create(GameData.RobotArchetype.SQUADRA_COMBINATA).get_required_pilots(), 3,
		"Default team size")
