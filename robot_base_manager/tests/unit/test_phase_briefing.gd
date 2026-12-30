# test_phase_briefing.gd - Istruzioni prima delle fasi del combattimento (2026-11-21)
# Testi per ogni fase e archetipo, apertura e chiusura della sovraimpressione,
# «Non mostrarle più» salvato nelle impostazioni e riapertura a richiesta.
extends GutTest

const TEST_SETTINGS := "user://settings_test.cfg"

var _saved_path: String
var _saved_hidden: Array
var _saved_headless: bool


func before_each():
	_saved_path = UiSettings.settings_path
	_saved_hidden = UiSettings._hidden_briefings.duplicate()
	_saved_headless = UiSettings.briefings_in_headless
	UiSettings.settings_path = TEST_SETTINGS
	UiSettings._hidden_briefings = []
	UiSettings.briefings_in_headless = true
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)


func after_each():
	UiSettings.settings_path = _saved_path
	UiSettings._hidden_briefings = _saved_hidden
	UiSettings.briefings_in_headless = _saved_headless
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(TEST_SETTINGS)


func test_every_phase_has_instructions_for_every_archetype():
	for archetype in GameData.RobotArchetype.values():
		GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT, archetype, false, 3)
		for phase in CombatBriefings.PHASES + [CombatBriefings.SECOND]:
			var b := CombatBriefings.get_briefing(phase, null)
			var where := "%s / %s" % [phase, GameData.RobotArchetype.keys()[archetype]]
			assert_ne(b.get("title", ""), "", "Title: " + where)
			assert_ne(b.get("goal", ""), "", "Goal: " + where)
			assert_gte(b.get("keys", []).size(), 2, "Keys: " + where)
			assert_gte(b.get("tips", []).size(), 2, "Tips: " + where)


func test_docking_instructions_follow_the_archetype():
	var keys := {}
	for archetype in GameData.RobotArchetype.values():
		GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT, archetype, false, 3)
		keys[archetype] = CombatBriefings.get_briefing(CombatBriefings.AGGANCIO, null)["keys"][0][0]
	assert_eq(keys[GameData.RobotArchetype.TITANO_SOLITARIO], "← / →")
	assert_eq(keys[GameData.RobotArchetype.MODULARE_MAGNETICO], "Mouse")
	assert_eq(keys[GameData.RobotArchetype.SQUADRA_COMBINATA], "Clic su una navicella")


func test_boss_instructions_explain_the_thesis_incident():
	for energy in GameData.EnergyType.values():
		GameState.start_new_game("Test", energy, GameData.BaseType.GEOFRONT, GameData.RobotArchetype.TITANO_SOLITARIO, false)
		var tips: Array = CombatBriefings.get_briefing(CombatBriefings.BOSS, null)["tips"]
		var text := "\n".join(tips)
		assert_string_contains(text, CombatBriefings.THESIS_CRISIS[energy], GameData.ENERGY_NAMES[energy])


func test_overlay_opens_and_closes():
	var parent := Control.new()
	add_child_autofree(parent)
	var briefing := PhaseBriefing.create(parent)
	watch_signals(briefing)
	assert_false(briefing.is_open(), "Hidden until a phase starts")
	assert_true(briefing.show_phase(CombatBriefings.SORTITA, null))
	assert_true(briefing.is_open())
	briefing.start()
	assert_false(briefing.is_open(), "Closed by «Inizia»")
	assert_signal_emitted(briefing, "closed")


func test_dont_show_again_and_reopen_on_request():
	var parent := Control.new()
	add_child_autofree(parent)
	var briefing := PhaseBriefing.create(parent)
	briefing.show_phase(CombatBriefings.BOSS, null)
	briefing._dont_show.button_pressed = true
	briefing.start()
	assert_false(UiSettings.briefing_enabled(CombatBriefings.BOSS), "Hidden from now on")
	assert_true(UiSettings.briefing_enabled(CombatBriefings.SORTITA), "Only for that phase")
	var config := ConfigFile.new()
	config.load(TEST_SETTINGS)
	assert_has(config.get_value("ui", UiSettings.BRIEFINGS_KEY, []), CombatBriefings.BOSS, "Saved in the settings")
	assert_false(briefing.show_phase(CombatBriefings.BOSS, null), "Not shown automatically any more")
	assert_true(briefing.show_phase(CombatBriefings.BOSS, null, true), "The help button still opens it")
	assert_true(briefing._dont_show.button_pressed, "The box shows the current choice")
	briefing._dont_show.button_pressed = false
	briefing.start()
	assert_true(UiSettings.briefing_enabled(CombatBriefings.BOSS), "Unticking shows them again")


func test_no_instructions_without_a_screen():
	if DisplayServer.get_name() != "headless":
		pass_test("Only meaningful without a screen")
		return
	UiSettings.briefings_in_headless = false
	assert_false(UiSettings.briefing_enabled(CombatBriefings.SORTITA), "Tests and simulator are never stopped")
