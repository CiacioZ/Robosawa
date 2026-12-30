# test_story.gd - Unit test di atti, Rivale, Progetto Finale, morti e game over (GDD §6.4, §8)
extends GutTest

const Fight := StoryManager.Fight

var _bm: BaseManager
var _sm: StaffManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.FOTONICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 5000, "leghe": 5000, "fondi": 1000, "dati": 5000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)


func _to_act2() -> void:
	GameState.combat_count = StoryData.ACT1_VICTORIES
	assert_eq(StoryManager.on_combat_ended(true), "act2")


# --- Atti ---

func test_story_starts_in_act_one():
	assert_eq(StoryManager.act(), 1)
	assert_eq(GameState.story["glory"], 0)


func test_act_two_after_enough_victories():
	GameState.combat_count = StoryData.ACT1_VICTORIES - 1
	assert_eq(StoryManager.on_combat_ended(true), "")
	_to_act2()
	assert_eq(StoryManager.act(), 2)
	assert_eq(GameState.story["rival"], "active")
	assert_eq(GameState.stats["victories"], 2)


func test_duel_after_act_two_combats():
	_to_act2()
	for i in range(StoryData.ACT2_COMBATS - 1):
		assert_eq(StoryManager.on_combat_ended(i % 2 == 0), "")
	assert_eq(StoryManager.on_combat_ended(true), "duel")
	assert_true(GameState.story["duel_pending"])
	WorldManager.start_attack([GameState.home_region])
	StoryManager.on_alarm(0.999)
	assert_true(GameState.attack.get("duel", false), "The next alarm is the duel")


func test_duel_outcomes_and_act_three():
	_to_act2()
	GameState.story["duel_pending"] = true
	GameState.story["fight"] = Fight.DUEL
	assert_eq(StoryManager.on_combat_ended(false), "")
	assert_eq(GameState.story["glory"], StoryData.GLORY_DUEL_LOSS, "Losing the duel feeds the rival")
	GameState.story["fight"] = Fight.DUEL
	assert_eq(StoryManager.on_combat_ended(true), "duel_won")
	var panic: int = GameState.regions[GameState.home_region]["panic"]
	StoryManager.resolve_duel(false)
	assert_eq(GameState.story["rival"], "arrested")
	assert_eq(GameState.story["glory"], 0)
	assert_eq(GameState.regions[GameState.home_region]["panic"], maxi(panic + StoryData.ARREST_PANIC, 0))
	assert_eq(StoryManager.act(), 3)
	assert_eq(GameState.story["countdown"], StoryData.ACT3_ATTACKS)


# --- Il Rivale ---

func test_rival_appears_at_alarms():
	_to_act2()
	WorldManager.start_attack([GameState.home_region])
	StoryManager.on_alarm(0.0)
	assert_true(GameState.attack.get("rival", false))
	WorldManager.start_attack([GameState.home_region])
	StoryManager.on_alarm(0.999)
	assert_false(GameState.attack.get("rival", false))


func test_letting_the_rival_fight():
	_to_act2()
	var region: String = GameState.home_region
	WorldManager.start_attack([region])
	var text := StoryManager.rival_takes_attack()
	assert_string_contains(text, StoryManager.rival_name())
	assert_string_contains(text, StoryManager.black_robot())
	assert_eq(GameState.story["glory"], StoryData.GLORY_LET)
	assert_false(WorldManager.is_alarm(), "The city is safe")
	assert_lt(GameState.regions[region]["panic"], WorldManager.START_PANIC + 1)


func test_glory_cuts_funding():
	var full := WorldManager.funding()
	GameState.story["glory"] = 100
	# Il totale si arrotonda una volta sola, dopo il taglio: può scartare di 1 dal conto fatto sull'intero
	assert_almost_eq(float(WorldManager.funding()), full * StoryData.GLORY_FUNDING, 1.0)
	assert_lt(WorldManager.funding(), full)


func test_racing_the_rival():
	_to_act2()
	GameState.story["fight"] = Fight.RACE
	assert_eq(StoryManager.on_combat_ended(true), "")
	assert_eq(GameState.story["glory"], 0, "Clamped at 0")
	GameState.story["glory"] = 50
	GameState.story["fight"] = Fight.RACE
	StoryManager.on_combat_ended(false)
	assert_eq(GameState.story["glory"], 50 + StoryData.GLORY_RACE_LOSS)


# --- Atto III ---

func _to_act3() -> void:
	_to_act2()
	StoryManager.resolve_duel(true)


func test_countdown_forces_final_assault():
	_to_act3()
	GameState.story["countdown"] = 1
	WorldManager.start_attack([GameState.home_region])
	StoryManager.on_alarm()
	assert_true(GameState.attack.get("final", false))
	assert_true(StoryManager.can_launch_final())


func test_the_last_attack_hits_one_city():
	_to_act3()
	GameState.story["countdown"] = 1
	WorldManager.start_attack([], 0.0)
	assert_true(WorldManager.is_dilemma())
	StoryManager.on_alarm()
	assert_true(GameState.attack["final"])
	assert_false(WorldManager.is_dilemma(), "Nothing to choose against the Emperor")
	assert_eq(GameState.attack["targets"], [GameState.home_region], "He comes to us")


# --- Atto III: la sorte del Rivale ---

func test_arresting_brings_funds_and_soldiers():
	_to_act2()
	GameState.stats["victories"] = 10
	for id in GameState.regions:
		GameState.regions[id]["panic"] = 0
	var before := float(WorldManager.funding())
	StoryManager.resolve_duel(false)
	assert_almost_eq(float(WorldManager.funding()), before * StoryData.ARREST_FUNDING, 1.0)
	assert_true(StoryManager.sends_soldiers())
	assert_false(StoryManager.has_ally())
	WorldManager.start_attack([GameState.home_region])
	assert_false(StoryManager.ally_can_go())


func test_two_cities_more_often_in_the_third_act():
	var roll := (WorldManager.DILEMMA_CHANCE + StoryData.ACT3_DILEMMA) / 2.0
	WorldManager.start_attack([], roll)
	assert_false(WorldManager.is_dilemma())
	_to_act3()
	WorldManager.start_attack([], roll)
	assert_true(WorldManager.is_dilemma())


func test_the_ally_defends_the_other_city():
	_to_act3()
	var ids: Array = GameState.regions.keys()
	for id: String in ids:
		GameState.regions[id]["panic"] = 40
	WorldManager.start_attack([ids[0], ids[1]])
	assert_true(StoryManager.ally_beside_us())
	assert_true(StoryManager.ally_can_go())
	StoryManager.send_ally(ids[1])
	assert_true(WorldManager.is_alarm(), "The other one is up to us")
	assert_false(StoryManager.ally_can_go(), "One city at a time")
	assert_false(StoryManager.ally_beside_us(), "He is somewhere else")
	assert_eq(WorldManager.our_targets(), [ids[0]])
	assert_eq(GameState.story["risk"], StoryData.RISK_START, "Trust comes at the end")
	WorldManager.set_defending(ids[0])
	var metal: int = GameState.resources["leghe"] + GameState.resources["energia"] + GameState.resources["fondi"] + GameState.resources["dati"]
	seed(1)
	var text := WorldManager.resolve_attack(true)
	assert_string_contains(text, StoryManager.black_robot())
	assert_eq(GameState.regions[ids[0]]["panic"], 40 + WorldManager.VICTORY_PANIC)
	assert_has([40 + StoryData.ALLY_PANIC, 40 + WorldManager.DEFEAT_PANIC], GameState.regions[ids[1]]["panic"], "Saved or lost, not abandoned")
	assert_eq(GameState.story["risk"], StoryData.RISK_START - StoryData.RISK_PER_CITY)
	var bonus := 0
	for res: String in WorldData.REGIONS[ids[0]]["bonus"]:
		bonus += WorldData.REGIONS[ids[0]]["bonus"][res]
	assert_eq(GameState.resources["leghe"] + GameState.resources["energia"] + GameState.resources["fondi"] + GameState.resources["dati"] - metal, bonus,
		"No double prize with a helper")


func test_the_ally_goes_even_if_we_never_launch():
	_to_act3()
	var ids: Array = GameState.regions.keys()
	for id: String in ids:
		GameState.regions[id]["panic"] = 40
	WorldManager.start_attack([ids[0], ids[1]])
	StoryManager.send_ally(ids[1])
	WorldManager.resolve_attack(false)
	assert_eq(GameState.regions[ids[0]]["panic"], 40 + WorldManager.UNDEFENDED_PANIC)
	assert_ne(GameState.regions[ids[1]]["panic"], 40 + WorldManager.UNDEFENDED_PANIC)


func test_the_ally_can_take_a_whole_attack():
	_to_act3()
	var id: String = GameState.home_region
	GameState.regions[id]["panic"] = 40
	WorldManager.start_attack([id])
	GameState.attack_timer = 0
	var before: Dictionary = GameState.resources.duplicate()
	assert_string_contains(StoryManager.send_ally(id, 0.0), "salva")
	assert_false(WorldManager.is_alarm(), "It is over")
	assert_eq(GameState.attack_timer, WorldManager.ATTACK_INTERVAL)
	assert_eq(GameState.regions[id]["panic"], 40 + StoryData.ALLY_PANIC)
	assert_eq(GameState.resources, before, "No prize")
	WorldManager.start_attack([id])
	assert_string_contains(StoryManager.send_ally(id, 0.99), "non riesce")
	assert_eq(GameState.regions[id]["panic"], 40 + StoryData.ALLY_PANIC + WorldManager.DEFEAT_PANIC)
	assert_eq(GameState.story["risk"], StoryData.RISK_START - 2 * StoryData.RISK_PER_CITY)
	for flag: String in ["general", "final"]:
		WorldManager.start_attack([id])
		GameState.attack[flag] = true
		assert_false(StoryManager.ally_can_go(), "Not the %s" % flag)


func test_betrayal_follows_the_risk():
	_to_act3()
	assert_eq(StoryManager.betrayal_risk(), StoryData.RISK_START)
	assert_string_contains(StoryManager.risk_text(), "%d%%" % StoryData.RISK_START)
	GameState.story.erase("risk")
	assert_eq(StoryManager.betrayal_risk(), StoryData.RISK_START, "Games saved before the risk existed")
	GameState.story["risk"] = 20
	assert_false(StoryManager.betrays(0.21))
	assert_eq(StoryManager.betrayal_risk(), 0, "He has chosen his side")
	assert_false(StoryManager.betrays(0.0))
	assert_string_contains(StoryManager.risk_text(), "dalla tua parte")
	GameState.story["risk"] = 20
	assert_true(StoryManager.betrays(0.19))
	assert_eq(GameState.story["rival"], "betrayed")
	assert_false(StoryManager.has_ally())


## La macchina finita, senza passare dal Cantiere (le sue regole le prova test_final_project.gd).
func _machine_ready() -> void:
	GameState.project.merge({ "blocks": FinalProject.BLOCKS, "core": FinalProject.FITTED, "charge": FinalProject.CHARGE }, true)


func test_final_strength():
	_to_act3()
	assert_almost_eq(StoryManager.final_strength(false), 1.0 + StoryData.MISSING_STAGE_STRENGTH * 3, 0.001)
	GameState.project["blocks"] = FinalProject.BLOCKS
	assert_almost_eq(StoryManager.final_strength(false), 1.0 + StoryData.MISSING_STAGE_STRENGTH * 2, 0.001, "Every phase counts")
	_machine_ready()
	assert_almost_eq(StoryManager.final_strength(false), 1.0, 0.001)
	assert_almost_eq(StoryManager.final_strength(true), StoryData.BETRAYAL_STRENGTH, 0.001)


func test_final_assault_decides_the_ending():
	_to_act3()
	GameState.story["fight"] = Fight.FINAL
	assert_eq(StoryManager.on_combat_ended(true), "ending")
	assert_eq(GameState.story["ending"], "victory")
	# Respinto con il conto alla rovescia ancora aperto: Panico e nuovo tentativo più tardi
	GameState.story["ending"] = ""
	_machine_ready()
	var region: String = GameState.regions.keys()[0]
	var panic: int = GameState.regions[region]["panic"]
	GameState.story["fight"] = Fight.FINAL
	assert_eq(StoryManager.on_combat_ended(false), "final_failed")
	assert_eq(GameState.story["ending"], "", "Not over yet")
	assert_eq(GameState.regions[region]["panic"], mini(panic + StoryData.FINAL_FAIL_PANIC, 100))
	assert_false(StoryManager.can_launch_final(), "The base needs time to regroup")
	for i in StoryData.FINAL_RETRY_CYCLES:
		StoryManager.on_cycle()
	assert_true(StoryManager.can_launch_final(), "Retry allowed")
	# Respinto a conto alla rovescia finito: invasione
	GameState.story["countdown"] = 0
	GameState.story["fight"] = Fight.FINAL
	StoryManager.on_combat_ended(false)
	assert_eq(GameState.story["ending"], "invasione")


func test_every_thesis_has_project_and_ending():
	for thesis in GameData.EnergyType.values():
		assert_true(StoryData.PROJECTS.has(thesis))
		assert_true(StoryData.ENDINGS.has(thesis))


# --- Combattimenti della trama ---

func _boss(fight: int) -> Dictionary:
	GameState.next_enemy = {}
	GameState.story["fight"] = fight
	var cm := CombatManager.new()
	add_child_autofree(cm)
	cm._generate_enemies()
	return cm.boss


func test_story_fights_are_harder():
	var normal := _boss(Fight.NORMAL)
	assert_eq(_boss(Fight.RACE)["attack"], int(normal["attack"] * StoryData.RACE_STRENGTH))
	var duel := _boss(Fight.DUEL)
	assert_eq(duel["max_hp"], int(normal["max_hp"] * StoryData.DUEL_HP))
	var final := _boss(Fight.FINAL)
	assert_eq(final["level"], normal["level"] + StoryData.FINAL_LEVEL_BONUS)
	assert_gt(final["max_hp"], duel["max_hp"])


# --- Morti e game over ---

func test_staff_dies_at_zero_health():
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var a := _sm.recruit("PILOTA")
	var b := _sm.recruit("PILOTA")
	_sm.assign_to_robot(a)
	a.salute = 0
	assert_eq(StoryManager.check_deaths(), [a.name])
	assert_false(a in GameState.staff)
	assert_false(a.id in GameState.robot.assigned_pilots)
	assert_eq(b.lealta, 50 - LoyaltyManager.DEATH_LOYALTY, "Colleagues are shaken")
	assert_eq(GameState.stats["staff_lost"], 1)


func test_game_over_reasons():
	assert_eq(StoryManager.game_over_reason(), "", "Empty base at start is fine")
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	assert_eq(StoryManager.game_over_reason(), "")
	GameState.base_graph.remove_room(gen)
	assert_eq(StoryManager.game_over_reason(), "reattore")

	GameState.story["reactor_built"] = false
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var pilot := _sm.recruit("PILOTA")
	assert_eq(StoryManager.game_over_reason(), "")
	pilot.salute = 0
	StoryManager.check_deaths()
	GameState.resources["fondi"] = 5
	assert_eq(StoryManager.game_over_reason(), "piloti", "No pilots and no money to recruit")
	GameState.resources["fondi"] = 100
	assert_eq(StoryManager.game_over_reason(), "", "Can still recruit")


func test_story_survives_serialization():
	var save := SaveManager.new()
	add_child_autofree(save)
	_to_act3()
	GameState.project["study"] = 750
	GameState.stats["victories"] = 12
	GameState.story["risk"] = 16
	var ids: Array = GameState.regions.keys()
	WorldManager.start_attack([ids[0], ids[1]])
	StoryManager.send_ally(ids[1])
	var data = JSON.parse_string(JSON.stringify(save.serialize_state()))
	GameState.story = StoryManager.new_story()
	assert_true(save.deserialize_state(data))
	assert_eq(StoryManager.act(), 3)
	assert_eq(GameState.story["rival"], "ally")
	assert_eq(StoryManager.betrayal_risk(), 16)
	assert_eq(GameState.attack["ally"], ids[1])
	assert_eq(GameState.project["study"], 750)
	assert_eq(GameState.stats["victories"], 12)


func test_enemies_grow_stronger_with_each_act():
	var hp_by_act := {}
	for act in [1, 2, 3]:
		GameState.story["act"] = act
		hp_by_act[act] = _boss(Fight.NORMAL)["max_hp"]
	assert_gt(hp_by_act[2], hp_by_act[1], "Act II troops are tougher")
	assert_gt(hp_by_act[3], hp_by_act[2], "Act III troops are the toughest")

