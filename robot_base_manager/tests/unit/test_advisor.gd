# test_advisor.gd - I consigli dell'assistente e il manuale nella vista della base
extends GutTest

var _view: Control


func before_each():
	UiSettings.advice = true
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(_view)
	_view.resource_manager.set_process(false)
	_view.base_manager.build_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	GameState.resources = { "energia": 500, "leghe": 500, "fondi": 100, "dati": 0 }


func after_each():
	UiSettings.advice = true


func _cycles(n: int) -> void:
	for i in n:
		_view.advisor.on_cycle()


func test_silent_when_everything_is_fine():
	_view.base_manager.build_room(RoomData.RoomType.FONDERIA, Vector2i(2, 0))
	_cycles(AdvisorManager.PAUSE * 3)
	assert_true(_view.advisor.current.is_empty())
	assert_false(_view.tutorial_panel.visible)


func test_explains_a_problem_once():
	GameState.resources["leghe"] = 20
	GameState.resources["fondi"] = 300
	_cycles(AdvisorManager.PAUSE + 1)
	assert_eq(_view.advisor.current["id"], "leghe_finite")
	assert_true(_view.tutorial_panel.visible)
	assert_string_contains(_view.tutorial_panel.title.text, "CONSIGLIO")
	assert_string_contains(_view.tutorial_panel.why.text, "mercato")
	_view.tutorial_panel.ok.pressed.emit()
	assert_false(_view.tutorial_panel.visible)
	_cycles(AdvisorManager.PAUSE + 1)
	assert_ne(_view.advisor.current.get("id", ""), "leghe_finite", "Said once")
	assert_has(GameState.advice_seen, "leghe_finite")


func test_the_fortress_fills_up():
	GameState.base_type = GameData.BaseType.FORTEZZA_ITINERANTE
	var tip: Dictionary = _view.advisor._advice().filter(func(a): return a["id"] == "fortezza_piena")[0]
	assert_false(tip["when"].call(), "There is still plenty of room")
	GameState.resources["fondi"] = 2000
	GameState.resources["leghe"] = 2000
	for x in range(0, 14, 2):
		for y in range(1, 3):
			assert_ne(_view.base_manager.place_room(RoomData.RoomType.ALLOGGI, Vector2i(x, y)), -1)
	tip = _view.advisor._advice().filter(func(a): return a["id"] == "fortezza_piena")[0]
	assert_true(tip["when"].call())
	assert_string_contains(tip["text"], "15 stanze su %d" % GameData.FORTEZZA_MAX_ROOMS)
	GameState.base_type = GameData.BaseType.GEOFRONT
	assert_false(tip["when"].call(), "Nowhere else")


func test_advice_can_be_silenced_and_expires():
	GameState.resources["leghe"] = 20
	GameState.resources["fondi"] = 300
	_cycles(AdvisorManager.PAUSE + 1)
	_cycles(AdvisorManager.EXPIRES)
	assert_false(_view.tutorial_panel.visible, "It does not stay forever")
	GameState.advice_seen = []
	var path := UiSettings.settings_path
	UiSettings.settings_path = "user://test_advice.cfg"
	_cycles(AdvisorManager.PAUSE + 1)
	_view.tutorial_panel.skip.pressed.emit()
	assert_false(UiSettings.advice)
	assert_false(_view.tutorial_panel.visible)
	GameState.advice_seen = []
	_cycles(AdvisorManager.PAUSE * 3)
	assert_true(_view.advisor.current.is_empty(), "Not a word")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(UiSettings.settings_path))
	UiSettings.settings_path = path


func test_an_isolated_room_is_noticed():
	assert_false(AdvisorManager.someone_unplugged())
	_view.base_manager.place_room(RoomData.RoomType.GENERATORE, Vector2i(2, 0))
	_view.base_manager.place_room(RoomData.RoomType.ALLOGGI, Vector2i(4, 0))
	assert_false(AdvisorManager.someone_unplugged(), "Side by side: linked")
	_view.base_manager.place_room(RoomData.RoomType.ALLOGGI, Vector2i(4, 2))
	assert_true(AdvisorManager.someone_unplugged(), "Two floors below, nothing around")


func test_every_advice_points_to_a_page():
	assert_true(ManualPages.page("assalto").is_empty(), "The assault is not in the manual before the third act")
	GameState.story["act"] = 3
	for advice in _view.advisor._advice():
		assert_false(ManualPages.page(advice["page"]).is_empty(), advice["id"])
		assert_gt(advice["text"].length(), 40, advice["id"])
		advice["when"].call()   # nessuna condizione inciampa in una base appena nata


func test_manual_stops_the_time_and_shows_the_numbers():
	_view.resource_manager._process(ResourceManager.BASE_PRODUCTION_INTERVAL)
	_view.hud.manual_requested.emit("energia")
	assert_true(_view.manual.visible)
	assert_true(_view.time_paused, "Time to read")
	assert_string_contains(_view.manual._live.text, "al minuto")
	assert_string_contains(_view.manual._live.text, "generatori")
	for page in ManualPages.all():
		_view.manual.show_page(page["id"])
		assert_eq(_view.manual.current, page["id"])
	_view.manual.closed.emit()
	assert_false(_view.manual.visible)
	assert_false(_view.time_paused, "And it starts again")
	_view.set_time_paused(true)
	_view.hud.manual_requested.emit("")
	_view.manual.closed.emit()
	assert_true(_view.time_paused, "A pause chosen by the player stays")


func test_resources_show_their_trend():
	_view.resource_manager._process(ResourceManager.BASE_PRODUCTION_INTERVAL)
	assert_string_contains(_view.hud.fondi_label.text, "(+")
	assert_string_contains(_view.hud.fondi_label.tooltip_text, "finanziamento")
