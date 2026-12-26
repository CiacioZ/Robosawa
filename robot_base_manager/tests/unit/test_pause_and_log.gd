# test_pause_and_log.gd - Pausa tattica e registro degli eventi
# In pausa il tempo della base si ferma ma si può continuare a dare ordini; il registro
# conserva gli eventi della partita con l'ora di gioco, anche dopo un salvataggio.
extends GutTest

const BaseViewScene := preload("res://scenes/base_view.tscn")

var _view: Control


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources["leghe"] = 2000
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)


func _place(type: String, cell: Vector2i) -> int:
	_view._build_room(type)
	_view._place_room(_view.BUILD_TYPES[type], cell)
	return _view._selected_room_id


# --- Pausa ---

func test_pause_stops_the_base_clock():
	assert_false(_view.time_paused)
	assert_true(_view.resource_manager.is_processing())
	_view.hud.pause_button.button_pressed = true
	assert_true(_view.time_paused)
	assert_false(_view.resource_manager.is_processing(), "No production cycles")
	assert_false(_view.damage_manager.is_processing(), "No repairs")
	assert_string_contains(_view.hud.pause_button.text, "IN PAUSA")
	_view.hud.pause_button.button_pressed = false
	assert_false(_view.time_paused)
	assert_true(_view.resource_manager.is_processing())
	assert_true(_view.damage_manager.is_processing())
	assert_eq(_view.hud.pause_button.text, "⏸ Pausa (P)")


func test_space_toggles_the_pause():
	var key := InputEventKey.new()
	key.keycode = KEY_P
	key.pressed = true
	_view._unhandled_key_input(key)
	assert_true(_view.time_paused)
	assert_true(_view.hud.pause_button.button_pressed, "The button follows the key")
	_view._unhandled_key_input(key)
	assert_false(_view.time_paused)


func test_orders_still_work_while_paused():
	_view.set_time_paused(true)
	var rooms := GameState.base_graph.nodes.size()
	_place("generator", Vector2i(0, 0))
	assert_eq(GameState.base_graph.nodes.size(), rooms + 1, "Building is allowed")
	assert_true(_view.time_paused)


func test_no_pause_during_combat_and_combat_resumes_the_clock():
	_view.set_time_paused(true)
	_view._on_combat_phase_changed(CombatManager.CombatPhase.SHOOTER)
	assert_false(_view.time_paused, "The fight is in real time")
	assert_true(_view.resource_manager.is_processing())
	_view.set_time_paused(true)
	assert_false(_view.time_paused)
	assert_string_contains(_view.error_label.text, "combattimento")
	assert_false(_view.hud.pause_button.button_pressed)


# --- Registro ---

func test_events_go_to_the_log_with_the_game_time():
	GameState.stats["cycles"] = 151   # 12 minuti e 35 secondi
	_view._log_event("🌍 TERREMOTO! Colpita Officina")
	assert_eq(_view.error_label.text, "🌍 TERREMOTO! Colpita Officina", "Still shown in the status bar")
	assert_eq(GameState.event_log.size(), 1)
	assert_eq(GameState.event_log[0], { "cycle": 151, "text": "🌍 TERREMOTO! Colpita Officina" })
	assert_eq(LogPanel.time_text(151), "12:35")
	assert_eq(_view.hud.log_button.text, "📜 Registro (1)")


func test_hints_do_not_go_to_the_log():
	_view._show_error("Seleziona prima una stanza")
	_view._build_room("generator")
	assert_true(GameState.event_log.is_empty(), "Only what happens in the game is logged")


func test_repeated_warnings_are_logged_once():
	_view._log_event("BLACKOUT!")
	GameState.stats["cycles"] += 1
	_view._log_event("BLACKOUT!")
	assert_eq(GameState.event_log.size(), 1, "Same warning in the next cycle")
	GameState.stats["cycles"] += GameState.EVENT_LOG_REPEAT_CYCLES
	_view._log_event("BLACKOUT!")
	assert_eq(GameState.event_log.size(), 2, "Later it is news again")
	assert_eq(_view.hud.log_button.text, "📜 Registro (2)")


func test_log_keeps_only_the_latest_entries():
	for i in GameState.EVENT_LOG_MAX + 10:
		GameState.log_event("Evento %d" % i)
	assert_eq(GameState.event_log.size(), GameState.EVENT_LOG_MAX)
	assert_eq(GameState.event_log[-1]["text"], "Evento %d" % (GameState.EVENT_LOG_MAX + 9))


func test_log_panel_lists_newest_first_and_clears_the_counter():
	_view._log_event("Primo")
	GameState.stats["cycles"] = 12
	_view._log_event("Secondo")
	_view.hud.log_button.pressed.emit()
	assert_true(_view.log_panel.visible)
	var rows: Array = _view.log_panel.list.get_children()
	assert_eq(rows.size(), 2)
	assert_eq(rows[0].text, "1:00  Secondo")
	assert_eq(rows[1].text, "0:00  Primo")
	assert_eq(_view.hud.log_button.text, "📜 Registro", "Read")
	_view.log_panel.closed.emit()
	assert_false(_view.log_panel.visible)


func test_empty_log_says_so():
	_view.hud.log_button.pressed.emit()
	assert_eq(_view.log_panel.list.get_child(0).text, "Ancora nessun evento.")


func test_game_events_are_logged():
	var region: String = WorldData.REGIONS.keys()[0]
	WorldManager.start_attack([region])
	_view._on_world_cycle({ "attack_started": true, "undefended": "", "mission": "", "arrived": "",
		"funding_cut": false, "final_missed": false })
	assert_eq(GameState.event_log.size(), 1)
	assert_string_contains(GameState.event_log[0]["text"], "ATTACCO: %s" % WorldManager.region_name(region))


func test_log_survives_save_and_load():
	GameState.stats["cycles"] = 30
	GameState.log_event("Vittoria!")
	var sm := SaveManager.new()
	add_child_autofree(sm)
	var path := "user://test_log_save.json"
	assert_eq(sm.save_game(path), OK)
	GameState.start_new_game("Altro", GameData.EnergyType.NUCLEARE, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	assert_true(GameState.event_log.is_empty(), "A new game starts with an empty log")
	assert_eq(sm.load_game(path), OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_eq(GameState.event_log, [{ "cycle": 30, "text": "Vittoria!" }] as Array[Dictionary])
