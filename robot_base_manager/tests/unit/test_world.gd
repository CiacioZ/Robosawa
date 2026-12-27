# test_world.gd - Unit test della mappa del mondo (GDD §6.3)
# Panico e finanziamento delle regioni, attacchi e allarme, dilemma del tram,
# Consiglio ONU, Fortezza Itinerante, Taglio Fondi Totale, salvataggio.
extends GutTest

const MissionType := WorldManager.MissionType

var _wm: WorldManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_wm = WorldManager.new()
	add_child_autofree(_wm)


func _other_region() -> String:
	return WorldData.REGIONS.keys().filter(func(r): return r != GameState.home_region)[0]


# --- Regioni ---

func test_world_starts_calm():
	assert_eq(GameState.regions.size(), WorldData.REGIONS.size())
	assert_true(GameState.regions.has(GameState.home_region))
	for id in GameState.regions:
		assert_eq(GameState.regions[id]["panic"], WorldManager.START_PANIC)
	assert_false(WorldManager.is_alarm())


func test_funding_falls_with_panic_and_withdrawal():
	var full := WorldManager.funding()
	assert_between(full, 13, 16, "Enough for the salaries of the starting base, not much more")
	GameState.stats["victories"] = 10
	assert_gt(WorldManager.funding(), full, "Victories earn trust, and trust pays")
	GameState.stats["victories"] = 0
	for id in GameState.regions:
		WorldManager.modify_panic(id, 40)
	assert_lt(WorldManager.funding(), full)
	var region := _other_region()
	WorldManager.modify_panic(region, 100)
	assert_true(GameState.regions[region]["withdrawn"], "Withdrawn at 100 panic")
	WorldManager.modify_panic(region, -40)
	assert_true(GameState.regions[region]["withdrawn"], "Still out at 60")
	WorldManager.modify_panic(region, -20)
	assert_false(GameState.regions[region]["withdrawn"], "Back below 50")


func test_all_withdrawn_cuts_funding():
	for id in GameState.regions:
		WorldManager.modify_panic(id, 100)
	assert_true(WorldManager.all_withdrawn())
	assert_eq(WorldManager.funding(), 0)
	assert_true(_wm.on_cycle(false)["funding_cut"])


func test_panic_calms_down_slowly():
	var id := _other_region()
	WorldManager.modify_panic(id, 20)
	GameState.attack_timer = 1000
	for i in range(WorldManager.CALM_PERIOD):
		_wm.on_cycle(false)
	assert_eq(GameState.regions[id]["panic"], WorldManager.START_PANIC + 20 - 1)


# --- Attacchi ---

func test_attack_timer_starts_alarm():
	GameState.attack_timer = 1
	var report := _wm.on_cycle(false, 0.999)
	assert_true(report["attack_started"])
	assert_true(WorldManager.is_alarm())
	assert_eq(GameState.attack["targets"].size(), 1)
	assert_eq(GameState.attack["countdown"], WorldManager.ATTACK_COUNTDOWN)


func test_dilemma_has_two_targets():
	WorldManager.start_attack([], 0.0)
	assert_true(WorldManager.is_dilemma())
	assert_ne(GameState.attack["targets"][0], GameState.attack["targets"][1])


func test_undefended_attack_raises_panic():
	var id := _other_region()
	WorldManager.start_attack([id])
	GameState.attack["countdown"] = 1
	var report := _wm.on_cycle(false)
	assert_string_contains(report["undefended"], WorldManager.region_name(id))
	assert_eq(GameState.regions[id]["panic"], WorldManager.START_PANIC + WorldManager.UNDEFENDED_PANIC)
	assert_false(WorldManager.is_alarm())
	assert_eq(GameState.attack_timer, WorldManager.ATTACK_INTERVAL)


func test_countdown_pauses_during_combat():
	WorldManager.start_attack([_other_region()])
	_wm.on_cycle(true)
	assert_eq(GameState.attack["countdown"], WorldManager.ATTACK_COUNTDOWN)


func test_victory_and_defeat():
	var id := _other_region()
	WorldManager.start_attack([id])
	WorldManager.set_defending(id)
	var leghe: int = GameState.resources["leghe"]
	var fondi: int = GameState.resources["fondi"]
	WorldManager.resolve_attack(true)
	assert_eq(GameState.regions[id]["panic"], maxi(WorldManager.START_PANIC + WorldManager.VICTORY_PANIC, 0))
	var bonus: Dictionary = WorldData.REGIONS[id]["bonus"]
	if bonus.has("leghe"):
		assert_eq(GameState.resources["leghe"], leghe + bonus["leghe"], "Region bonus")
	if bonus.has("fondi"):
		assert_eq(GameState.resources["fondi"], fondi + bonus["fondi"], "Region bonus")
	WorldManager.start_attack([id])
	WorldManager.set_defending(id)
	var panic: int = GameState.regions[id]["panic"]
	WorldManager.resolve_attack(false)
	assert_eq(GameState.regions[id]["panic"], panic + WorldManager.DEFEAT_PANIC)


func test_dilemma_saves_one_abandons_other():
	var ids: Array = WorldData.REGIONS.keys()
	WorldManager.start_attack([ids[0], ids[1]])
	WorldManager.set_defending(ids[0])
	var text := WorldManager.resolve_attack(true)
	assert_string_contains(text, "×2", "Double bonus for the saved city")
	assert_string_contains(text, "abbandonata")
	assert_eq(GameState.regions[ids[1]]["panic"], WorldManager.START_PANIC + WorldManager.UNDEFENDED_PANIC)


func test_home_attack():
	WorldManager.start_attack([GameState.home_region])
	WorldManager.set_defending(GameState.home_region)
	assert_true(WorldManager.is_home_attack())
	WorldManager.start_attack([_other_region()])
	WorldManager.set_defending(_other_region())
	assert_false(WorldManager.is_home_attack())


# --- Consiglio ONU ---

func test_mission_appears_and_rewards():
	GameState.mission_timer = 1
	GameState.attack_timer = 1000
	var report := _wm.on_cycle(false)
	assert_string_contains(report["mission"], "Nuova missione")
	WorldManager.start_mission(MissionType.VINCI)
	var fondi: int = GameState.resources["fondi"]
	var text := WorldManager.on_combat_for_mission(true, {})
	assert_string_contains(text, "compiuta")
	assert_eq(GameState.resources["fondi"], fondi + WorldManager.MISSION_REWARD["fondi"])
	assert_true(GameState.mission.is_empty())


func test_capture_mission_needs_no_finisher():
	WorldManager.start_mission(MissionType.CATTURA)
	assert_string_contains(WorldManager.on_combat_for_mission(true, { "colpo_finale": 1 }), "fallita",
		"The next fight decides")
	WorldManager.start_mission(MissionType.CATTURA)
	assert_string_contains(WorldManager.on_combat_for_mission(true, { "maglio_perforante": 5 }), "compiuta")


func test_missions_judged_at_deadline():
	GameState.attack_timer = 1000
	WorldManager.start_mission(MissionType.CALMA)
	GameState.mission["cycles_left"] = 1
	assert_string_contains(_wm.on_cycle(false)["mission"], "compiuta", "Average panic is low")
	WorldManager.start_mission(MissionType.PROTEGGI, 0)
	var region: String = GameState.mission["region"]
	WorldManager.modify_panic(region, 50)
	GameState.mission["cycles_left"] = 1
	var panic: int = GameState.regions[region]["panic"]
	var others := {}
	for id in GameState.regions:
		others[id] = GameState.regions[id]["panic"]
	assert_string_contains(_wm.on_cycle(false)["mission"], "fallita")
	assert_eq(GameState.regions[region]["panic"], panic + WorldManager.MISSION_PENALTY, "Panic in the mission's region")
	for id in GameState.regions:
		if id != region:
			assert_eq(GameState.regions[id]["panic"], others[id], "Other regions untouched")


func test_win_mission_waits_for_the_next_fight():
	GameState.attack_timer = 1000
	WorldManager.start_mission(MissionType.VINCI)
	assert_eq(GameState.mission["region"], GameState.home_region, "Tied to the base's region")
	GameState.mission["cycles_left"] = 1
	for i in 5:
		_wm.on_cycle(false)
	assert_false(GameState.mission.is_empty(), "No deadline: it waits for the next fight")
	var panic: int = GameState.regions[GameState.home_region]["panic"]
	assert_string_contains(WorldManager.on_combat_for_mission(false, {}), "fallita", "A defeat fails it")
	assert_eq(GameState.regions[GameState.home_region]["panic"], panic + WorldManager.MISSION_PENALTY)


func test_win_mission_fails_if_the_alarm_expires():
	WorldManager.start_mission(MissionType.VINCI)
	WorldManager.start_attack([_other_region()])
	GameState.attack["countdown"] = 1
	assert_string_contains(_wm.on_cycle(false)["mission"], "fallita")
	assert_true(GameState.mission.is_empty())


# --- Fortezza Itinerante ---

func test_only_the_fortress_moves():
	assert_false(WorldManager.move_base(_other_region()), "Geo-Front cannot move")
	GameState.base_type = GameData.BaseType.FORTEZZA_ITINERANTE
	var target := _other_region()
	assert_true(WorldManager.move_base(target))
	assert_eq(GameState.resources["energia"], 1000 - WorldManager.TRAVEL_ENERGY)
	assert_true(WorldManager.is_travelling())
	assert_false(WorldManager.move_base(target), "Already travelling")
	GameState.attack_timer = 1000
	var arrived := ""
	for i in range(WorldManager.TRAVEL_CYCLES):
		arrived = _wm.on_cycle(false)["arrived"]
	assert_eq(arrived, WorldManager.region_name(target))
	assert_eq(GameState.home_region, target)


# --- Salvataggio ---

func test_world_survives_serialization():
	var sm := SaveManager.new()
	add_child_autofree(sm)
	var id := _other_region()
	WorldManager.modify_panic(id, 33)
	WorldManager.start_attack([id, GameState.home_region])
	WorldManager.set_defending(id)
	WorldManager.start_mission(MissionType.PROTEGGI, 2)
	GameState.base_travel = { "to": id, "cycles_left": 4 }
	var home := GameState.home_region
	var data = JSON.parse_string(JSON.stringify(sm.serialize_state()))
	GameState.regions = {}
	GameState.attack = {}
	GameState.mission = {}
	assert_true(sm.deserialize_state(data))
	assert_eq(GameState.regions[id]["panic"], WorldManager.START_PANIC + 33)
	assert_eq(GameState.home_region, home)
	assert_eq(GameState.attack["targets"], [id, home])
	assert_eq(WorldManager.defending(), id)
	assert_eq(GameState.mission["type"], MissionType.PROTEGGI)
	assert_eq(GameState.base_travel["cycles_left"], 4)
