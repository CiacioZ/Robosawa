# test_save_load_errors.gd - Unit test per gestione errori salvataggio/caricamento
# Feature: mecha-base-management, Req 7.3
extends GutTest

const SaveManagerScript = preload("res://scripts/managers/save_manager.gd")

var _sm: Node


func before_each():
	GameState.base_graph = BaseGraph.new()
	GameState.staff = []
	GameState.relations = {}
	GameState.resources = { "energia": 100, "leghe": 50, "fondi": 50, "dati": 0 }
	GameState.armonia = 50
	GameState.combat_count = 0
	GameState.diverbi = []
	GameState.robot = RobotData.new()
	_sm = SaveManagerScript.new()
	add_child_autofree(_sm)


func test_load_corrupted_json():
	# Scrivi un file JSON corrotto
	var path := "user://test_corrupted.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{invalid json content!!!")
	file.close()

	var result: Error = _sm.load_game(path)
	assert_ne(result, OK, "Loading corrupted JSON should return error")

	# Cleanup
	DirAccess.remove_absolute(path)


func test_load_file_not_found():
	var result: Error = _sm.load_game("user://nonexistent_save_file_12345.json")
	assert_ne(result, OK, "Loading nonexistent file should return error")


func test_load_invalid_data_structure():
	# Scrivi un JSON valido ma con struttura dati errata (manca "resources" e "staff")
	var path := "user://test_invalid_structure.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"foo": "bar"}')
	file.close()

	var result: Error = _sm.load_game(path)
	assert_ne(result, OK, "Loading invalid data structure should return error")

	# Cleanup
	DirAccess.remove_absolute(path)


func test_save_and_load_roundtrip():
	# Imposta uno stato noto
	GameState.resources = { "energia": 200, "leghe": 100, "fondi": 100, "dati": 50 }
	GameState.armonia = 75
	GameState.combat_count = 3

	var path := "user://test_roundtrip.json"
	var save_result: Error = _sm.save_game(path)
	assert_eq(save_result, OK, "Save should succeed")

	# Modifica lo stato
	GameState.resources = { "energia": 0, "leghe": 0, "fondi": 0, "dati": 0 }
	GameState.armonia = 0

	var load_result: Error = _sm.load_game(path)
	assert_eq(load_result, OK, "Load should succeed")
	assert_eq(GameState.resources["energia"], 200, "Energia should be restored")
	assert_eq(GameState.resources["leghe"], 100, "Leghe should be restored")
	assert_eq(GameState.armonia, 75, "Armonia should be restored")

	# Cleanup
	DirAccess.remove_absolute(path)
