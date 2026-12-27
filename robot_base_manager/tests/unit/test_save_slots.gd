# test_save_slots.gd - Una partita per file, elenco e menu principale (2026-11-21)
# Usa cartelle di prova: le partite vere del giocatore non vengono toccate.
extends GutTest

const TEST_DIR := "user://test_saves"
const TEST_OLD := "user://test_old_savegame.json"
const MenuScene := preload("res://scenes/main_menu.tscn")

var _saved_dir: String
var _saved_old: String


func before_each():
	_saved_dir = SaveManager.saves_dir
	_saved_old = SaveManager.old_save_path
	SaveManager.saves_dir = TEST_DIR
	SaveManager.old_save_path = TEST_OLD
	_clear()


func after_each():
	_clear()
	SaveManager.saves_dir = _saved_dir
	SaveManager.old_save_path = _saved_old


func _clear() -> void:
	var dir := DirAccess.open(TEST_DIR)
	if dir != null:
		for f in dir.get_files():
			DirAccess.remove_absolute("%s/%s" % [TEST_DIR, f])
	if FileAccess.file_exists(TEST_OLD):
		DirAccess.remove_absolute(TEST_OLD)


## Salva una partita col nome dato e la ritorna (percorso).
func _save(professor: String, energy := GameData.EnergyType.NUCLEARE) -> String:
	GameState.start_new_game(professor, energy, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	var path := SaveManager.new_slot_path()
	var sm := SaveManager.new()
	assert_eq(sm.save_game(path), OK)
	sm.free()
	return path


func test_each_game_gets_its_own_file():
	var a := _save("Rossi")
	var b := _save("Bianchi")
	assert_ne(a, b, "Two games, two files")
	assert_eq(SaveManager.list_saves().size(), 2)
	assert_true(SaveManager.has_save())


func test_summary_for_the_list():
	var path := _save("Rossi", GameData.EnergyType.MAGNETICA)
	GameState.stats["cycles"] = 24
	GameState.story["act"] = 2
	var sm := SaveManager.new()
	sm.save_game(path)
	sm.free()
	var s := SaveManager.read_summary(path)
	assert_true(s["ok"])
	assert_eq(s["professor"], "Rossi")
	assert_eq(s["energy"], GameData.EnergyType.MAGNETICA)
	assert_eq(s["act"], 2)
	assert_eq(s["minutes"], 2, "24 cycles of 5 s")
	assert_gt(s["saved_at"], 0)


func test_damaged_save_is_listed_but_not_loadable():
	_save("Rossi")
	var bad := "%s/partita_1.json" % TEST_DIR
	var f := FileAccess.open(bad, FileAccess.WRITE)
	f.store_string("{rotto")
	f.close()
	var saves := SaveManager.list_saves()
	assert_eq(saves.size(), 2)
	assert_false(saves.filter(func(x): return x["path"] == bad)[0]["ok"])


func test_delete_removes_it_from_the_list():
	var path := _save("Rossi")
	SaveManager.delete_save(path)
	assert_false(SaveManager.has_save())


func test_old_single_save_joins_the_list():
	GameState.start_new_game("Vecchio", GameData.EnergyType.NUCLEARE, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	var sm := SaveManager.new()
	sm.save_game(TEST_OLD)
	sm.free()
	var saves := SaveManager.list_saves()
	assert_eq(saves.size(), 1)
	assert_eq(saves[0]["professor"], "Vecchio")
	assert_false(FileAccess.file_exists(TEST_OLD), "Moved into the saves folder")


func test_write_leaves_no_temporary_file():
	var path := _save("Rossi")
	assert_true(FileAccess.file_exists(path))
	assert_false(FileAccess.file_exists(path + ".tmp"))


# --- Menu principale ---

func _menu() -> Control:
	var menu: Control = MenuScene.instantiate()
	add_child_autofree(menu)
	return menu


func test_menu_without_saves():
	var menu := _menu()
	assert_true(menu.home.visible)
	assert_true(menu.load_button.disabled, "Nothing to load")
	for name in ["NewButton", "LoadButton", "OptionsButton", "QuitButton"]:
		assert_not_null(menu.home.get_node(name), name)


func test_menu_shows_the_logo_above_the_buttons():
	var menu := _menu()
	var logo: TextureRect = menu.home.get_node("Logo")
	assert_not_null(logo.texture, "Logo loaded")
	assert_lt(logo.get_index(), menu.home.get_node("NewButton").get_index(), "Logo first")
	assert_gt(logo.custom_minimum_size.y, 0.0, "Logo has a size")
	# Logo in pixel art: pixel netti e ingrandimento a multipli di ½ punto
	assert_true(menu.is_pixel_logo(), "Pixel art logo in the menu")
	assert_eq(logo.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	var px: float = logo.custom_minimum_size.y / logo.texture.get_height()
	assert_eq(px * 2.0, roundf(px * 2.0), "Whole pixels: %s points per pixel" % px)
	assert_almost_eq(logo.custom_minimum_size.x / logo.texture.get_width(), px, 0.001)
	# La versione vettoriale resta disponibile
	assert_true(ResourceLoader.exists(menu.LOGO_VECTOR), "Vector logo kept")


func test_project_uses_the_robosawa_branding():
	assert_eq(ProjectSettings.get_setting("application/config/name"), "Robosawa")
	for key in ["application/config/icon", "application/boot_splash/image"]:
		var path: String = ProjectSettings.get_setting(key, "")
		assert_true(ResourceLoader.exists(path), "%s → %s" % [key, path])


func test_menu_lists_saves_and_loads():
	_save("Rossi")
	var newest := _save("Bianchi")
	var menu := _menu()
	assert_false(menu.load_button.disabled)
	menu.show_load()
	await wait_process_frames(2)
	assert_true(menu.load_panel.visible)
	assert_eq(menu._save_list.get_child_count(), 2, "One row per game")
	var target := [""]
	menu.scene_changer = func(scene): target[0] = scene
	GameState.start_new_game("Altro", GameData.EnergyType.FOTONICA, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	assert_true(menu.load_save(newest))
	assert_eq(GameState.professor_name, "Bianchi", "The chosen game is loaded")
	assert_eq(GameState.save_slot, newest, "And keeps saving on its own file")
	assert_eq(target[0], menu.GAME_SCENE)


func test_menu_rejects_damaged_save():
	var bad := "%s/partita_1.json" % TEST_DIR
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	var f := FileAccess.open(bad, FileAccess.WRITE)
	f.store_string("{rotto")
	f.close()
	var menu := _menu()
	menu.show_load()
	assert_false(menu.load_save(bad))
	assert_string_contains(menu._load_message.text, "danneggiato")


func test_menu_delete_asks_then_removes():
	var path := _save("Rossi")
	var menu := _menu()
	menu.show_load()
	menu._ask_delete(SaveManager.read_summary(path))
	assert_true(menu._delete_confirm.visible, "Asks first")
	assert_string_contains(menu._delete_confirm.dialog_text, "Rossi")
	menu._delete_confirm.hide()
	menu._on_delete_confirmed()
	assert_false(FileAccess.file_exists(path))
	assert_true(menu.home.visible, "Back to the menu when nothing is left")


func test_menu_options_change_settings():
	var saved_path: String = UiSettings.settings_path
	var saved_hidden: Array = UiSettings._hidden_briefings.duplicate()
	var saved_scale: float = UiSettings.ui_scale
	UiSettings.settings_path = "user://settings_test.cfg"
	UiSettings.briefings_in_headless = true
	UiSettings._hidden_briefings = []
	var menu := _menu()
	menu.show_options()
	assert_true(menu.options_panel.visible)
	var check: CheckBox = menu.options_panel.find_child("Briefing_" + CombatBriefings.BOSS, true, false)
	assert_true(check.button_pressed)
	check.button_pressed = false
	assert_false(UiSettings.briefing_enabled(CombatBriefings.BOSS), "Unticked: no more Boss instructions")
	UiSettings.settings_path = saved_path
	UiSettings._hidden_briefings = saved_hidden
	UiSettings.briefings_in_headless = false
	UiSettings.ui_scale = saved_scale
	if FileAccess.file_exists("user://settings_test.cfg"):
		DirAccess.remove_absolute("user://settings_test.cfg")


func test_setup_screen_goes_back_to_menu():
	var setup = load("res://scenes/setup_screen.tscn").instantiate()
	add_child_autofree(setup)
	assert_not_null(setup.find_child("BackButton", true, false), "«Menu principale» button")


# --- Tema coi colori del logo ---

func test_project_theme_is_up_to_date_with_the_palette():
	var path: String = ProjectSettings.get_setting("gui/theme/custom", "")
	assert_eq(path, RobosawaTheme.PATH)
	var saved: Theme = load(path)
	var fresh := RobosawaTheme.build()
	# Se cambia la palette o il tema va rilanciato tools/build_theme.gd
	assert_eq(saved.get_color("font_color", &"Label"), fresh.get_color("font_color", &"Label"))
	var saved_bg: PixelStyle = saved.get_stylebox("normal", RobosawaTheme.PRIMARY_BUTTON)
	assert_eq(saved_bg.fill, UiPalette.ACTION, "Primary button is the logo red")
	assert_eq(saved.get_color("font_color", RobosawaTheme.HEADER_LABEL), UiPalette.ACCENT)


func test_checkboxes_do_not_inherit_the_button_background():
	var saved: Theme = load(RobosawaTheme.PATH)
	assert_true(saved.get_stylebox("normal", &"CheckBox") is StyleBoxEmpty, "No box behind a checkbox")


func test_menu_buttons_use_the_logo_style():
	var menu := _menu()
	assert_eq(menu.home.get_node("NewButton").theme_type_variation, RobosawaTheme.SLANTED_PRIMARY_BUTTON)
	assert_eq(menu.home.get_node("LoadButton").theme_type_variation, RobosawaTheme.SLANTED_BUTTON)


func test_background_matches_the_palette():
	# Sfondo delle schermate: una sola scelta in UiPalette.BG, da riportare nel progetto
	var clear: Color = ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color")
	assert_true(clear.is_equal_approx(UiPalette.BG), "Project background = UiPalette.BG")
	var on_bg: Theme = load(RobosawaTheme.ON_BG_PATH)
	assert_eq(on_bg.get_color("font_color", &"Label"), UiPalette.on_bg_text(), "Text on the background")
	assert_eq(on_bg.get_color("font_color", RobosawaTheme.HEADER_LABEL), UiPalette.on_bg_accent())
