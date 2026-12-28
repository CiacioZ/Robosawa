# test_fight_plan.gd - Ritmo degli scontri (2026-12-26): fasi introdotte una alla volta,
# scontri rapidi, meno scontri che valgono di più, conversione delle vecchie partite.
extends GutTest


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.next_enemy = { "family": "corazzati", "name": "Corazzati", "nemesis": false, "ability": "", "level": 1 }


func after_each():
	GameState.attack = {}


func _after(fights: int) -> FightPlan:
	GameState.stats["victories"] = fights
	return FightPlan.decide()


func test_first_fights_add_phases_little_by_little():
	var plan := _after(0)
	assert_eq([plan.boss, plan.finisher, plan.quick], [false, false, false], "Only the sortie")
	assert_eq(plan.introduces, [CombatBriefings.SORTITA])
	plan = _after(1)
	assert_eq([plan.boss, plan.finisher], [true, false])
	assert_eq(plan.introduces, [CombatBriefings.AGGANCIO, CombatBriefings.BOSS], "No Boss without a Robot")
	plan = _after(2)
	assert_eq([plan.boss, plan.finisher], [true, true])
	assert_eq(plan.introduces, [CombatBriefings.FINISHER])
	plan = _after(3)
	assert_eq([plan.boss, plan.finisher, plan.quick], [true, true, false])


## Il Robot si forma nell'Aggancio: non c'è Boss senza passarci, neanche negli scontri rapidi.
func test_the_docking_always_comes_before_the_boss():
	var bm := BaseManager.new()
	add_child_autofree(bm)
	GameState.resources["leghe"] = 1000
	GameState.resources["fondi"] = 1000
	bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var sm := StaffManager.new()
	add_child_autofree(sm)
	sm.assign_to_robot(sm.recruit("PILOTA"))
	for fought in [1, 2, 3, 4, 9]:
		var cm := CombatManager.new()
		add_child_autofree(cm)
		cm.docking_enabled = true
		cm.plan = _after(fought)
		assert_true(cm.start_combat())
		cm._end_sortie()
		assert_eq(cm.current_phase, CombatManager.CombatPhase.DOCKING, "Fight %d%s" % [fought + 1, ", quick" if cm.plan.quick else ""])
		cm.finish_docking(CombatManager.auto_docking_result())
		assert_eq(cm.current_phase, CombatManager.CombatPhase.ROBOT)
		cm._end_combat(true)


func test_common_fights_are_quick_the_important_ones_are_not():
	assert_true(_after(4).quick, "A common enemy")
	GameState.next_enemy["nemesis"] = true
	assert_false(_after(4).quick, "The nemesis is played in full")
	GameState.next_enemy["nemesis"] = false
	for fight in [StoryManager.Fight.RACE, StoryManager.Fight.DUEL, StoryManager.Fight.FINAL]:
		GameState.story["fight"] = fight
		assert_false(_after(9).quick)
	GameState.story["fight"] = StoryManager.Fight.NORMAL
	GameState.stats["victories"] = 9
	assert_false(FightPlan.decide(false).quick, "Quick fights can be switched off")


func test_defeats_count_as_experience():
	GameState.stats["defeats"] = 2
	assert_true(_after(2).quick)


func test_first_fight_ends_with_the_sortie():
	var bm := BaseManager.new()
	add_child_autofree(bm)
	GameState.resources["leghe"] = 1000
	bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var sm := StaffManager.new()
	add_child_autofree(sm)
	sm.assign_to_robot(sm.recruit("PILOTA"))
	var cm := CombatManager.new()
	add_child_autofree(cm)
	cm.docking_enabled = true
	cm.plan = _after(0)
	watch_signals(cm)
	assert_true(cm.start_combat())
	for e in cm.enemies:
		e["hp"] = 0
	cm.enemies[0]["hp"] = 1
	cm.fire_barrage(cm.enemy_pos(cm.enemies[0]))
	assert_eq(cm.current_phase, CombatManager.CombatPhase.NONE)
	assert_signal_emitted(cm, "combat_ended")
	assert_true(get_signal_parameters(cm, "combat_ended")[0], "Won without a Boss")


func test_fewer_fights_are_worth_more():
	assert_eq(WorldManager.ATTACK_INTERVAL * ResourceManager.BASE_PRODUCTION_INTERVAL, 300.0, "Five minutes to prepare")
	assert_lt(StoryData.ACT1_VICTORIES + StoryData.ACT2_COMBATS, 25)
	assert_eq(EnemyManager.level_for(StoryData.ACT1_VICTORIES), 10, "Same enemies at the end of Act I as before")
	assert_eq(EnemyManager.scraps_for(GameState.next_enemy).size(), StoryData.FIGHT_WEIGHT, "Two scraps to analyse")


func test_old_saves_keep_their_place_in_the_story():
	var saver := SaveManager.new()
	add_child_autofree(saver)
	GameState.combat_count = 20
	GameState.story["act"] = 2
	GameState.story["act2_combats"] = 10
	var data: Dictionary = JSON.parse_string(JSON.stringify(saver.serialize_state()))
	assert_true(saver.deserialize_state(data))
	assert_eq(GameState.combat_count, 20, "A new save stays as it is")
	data["story"].erase("fight_weight")
	assert_true(saver.deserialize_state(data))
	assert_eq(GameState.combat_count, 10, "Half the fights, same enemy level")
	assert_eq(GameState.story["act2_combats"], 5)
	assert_eq(GameState.story["act"], 2)


func test_old_fortress_saves_get_the_new_floor():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.FORTEZZA_ITINERANTE,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	var saver := SaveManager.new()
	add_child_autofree(saver)
	var data: Dictionary = JSON.parse_string(JSON.stringify(saver.serialize_state()))
	data["base_graph"]["excavated"] = data["base_graph"]["excavated"].filter(func(c): return c[0] < 10 and c[1] < 3)
	assert_true(saver.deserialize_state(data))
	assert_true(BaseLayout.is_excavated(Vector2i(11, 3)), "The whole Fortress is available")
