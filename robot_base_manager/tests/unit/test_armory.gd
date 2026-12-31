# test_armory.gd - L'Armeria: costruire le armi, montarle, ritardi, salvataggi e pannelli (varietà, passo 2)
extends GutTest

var _bm: BaseManager
var _sm: StaffManager


func before_each() -> void:
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_rich()


func after_each() -> void:
	StaffRules.enforced = false


func _rich() -> void:
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }


func _armory() -> RoomData:
	_bm.build_room(RoomData.RoomType.ARMERIA, Vector2i.ZERO)
	_rich()
	return Armory.room()


# --- Costruire le armi ---

func test_a_new_game_has_the_four_usual_weapons() -> void:
	assert_eq(Armory.mounted(), DuelData.BASE_WEAPONS)
	assert_eq(Armory.owned(), DuelData.BASE_WEAPONS)
	assert_eq(Armory.spare(), [])
	assert_eq(Armory.to_build(), DuelData.FORGED_WEAPONS)
	assert_true(Armory.reaches_sky(), "Beam and missiles reach flyers from the start")


func test_one_weapon_at_a_time_and_paid_at_the_start() -> void:
	assert_string_contains(Armory.plan_error("arpione"), "Armeria")
	assert_false(Armory.start("arpione"), "No room, no weapon")
	_armory()
	assert_eq(Armory.plan_error("arpione"), "")
	GameState.resources["dati"] = Armory.PLANS["arpione"]["data"] - 1
	assert_string_contains(Armory.plan_error("arpione"), "💾")
	_rich()
	assert_true(Armory.start("arpione"))
	assert_eq(GameState.resources["leghe"], 1000 - Armory.PLANS["arpione"]["metal"])
	assert_eq(GameState.resources["dati"], 1000 - Armory.PLANS["arpione"]["data"])
	assert_string_contains(Armory.plan_error("trivella"), "Una alla volta")
	assert_false(Armory.start("trivella"))


func test_work_adds_up_until_the_weapon_is_ready() -> void:
	_armory()
	Armory.start("lanciafiamme")
	var work: int = Armory.PLANS["lanciafiamme"]["work"]
	assert_eq(Armory.forge(work / 2), "")
	assert_almost_eq(Armory.progress(), 0.5, 0.01)
	assert_eq(Armory.forge(work), "lanciafiamme")
	assert_true("lanciafiamme" in Armory.owned())
	assert_eq(Armory.state()["making"], "")
	assert_eq(Armory.plan_error("lanciafiamme"), "Già costruita")


func test_hangar_technicians_do_the_work() -> void:
	assert_eq(StaffRules.worker_role(RoomData.RoomType.ARMERIA), StaffData.Role.TECNICO_HANGAR)
	var rm := ResourceManager.new()
	rm.set_process(false)
	add_child_autofree(rm)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var id := _bm.build_room(RoomData.RoomType.ARMERIA, Vector2i.ZERO, gen)
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, id)
	_rich()
	StaffRules.enforced = true
	assert_eq(rm.forge_rate(), 0.0, "Nobody there, nothing moves")
	var tech := _sm.recruit("TECNICO_HANGAR")
	assert_true(_sm.assign_to_room(tech, id))
	tech.night_shift = not GameState.is_daytime()
	assert_gt(rm.forge_rate(), 0.0, "A technician on duty works on it")
	Armory.start("arpione")
	watch_signals(rm)
	Armory.state()["work"] = Armory.PLANS["arpione"]["work"] - 1
	rm._process(ResourceManager.BASE_PRODUCTION_INTERVAL)
	assert_signal_emitted_with_parameters(rm, "weapon_ready", ["arpione"])
	assert_true("arpione" in Armory.owned())


# --- Montarle ---

func test_mounting_swaps_and_never_duplicates() -> void:
	assert_false(Armory.mount(0, "arpione"), "You cannot mount what you do not have")
	Armory.state()["built"] = ["arpione"]
	assert_true(Armory.mount(3, "arpione"))
	assert_eq(Armory.mounted(), ["maglio_perforante", "attacco_combinato", "salva_missili", "arpione"])
	assert_eq(Armory.spare(), ["lama_stellare"])
	assert_true(Armory.mount(0, "arpione"), "Already on another slot: they trade places")
	assert_eq(Armory.mounted(), ["arpione", "attacco_combinato", "salva_missili", "maglio_perforante"])


func test_changes_after_the_alarm_delay_the_launch() -> void:
	Armory.state()["built"] = ["arpione", "trivella"]
	Armory.mount(3, "arpione")
	assert_eq(Armory.delay(), 0.0, "In peace it costs nothing")
	WorldManager.start_attack([GameState.home_region])
	Armory.mount(3, "trivella")
	assert_eq(Armory.delay(), Armory.SWAP_SECONDS)
	Armory.mount(0, "arpione")
	assert_eq(Armory.delay(), 2 * Armory.SWAP_SECONDS - Armory.SWAP_SECONDS, "The harpoon was already there when the alarm rang")
	Armory.mount(3, "maglio_perforante")
	assert_eq(Armory.delay(), 0.0, "Back to what it was: no delay")


func test_the_delay_reaches_the_scramble_time() -> void:
	Armory.state()["built"] = ["trivella"]
	WorldManager.start_attack([GameState.home_region])
	assert_eq(ScrambleTime.compute()["arms"], 0.0)
	Armory.mount(0, "trivella")
	assert_eq(ScrambleTime.compute()["arms"], Armory.SWAP_SECONDS)


func test_only_mounted_weapons_reach_the_duel() -> void:
	Armory.state()["built"] = ["raggio_gelante"]
	Armory.mount(3, "raggio_gelante")
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i(6, 0))
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i(10, 0))
	_rich()
	var pilot := _sm.recruit("PILOTA")
	_sm.assign_to_robot(pilot)
	var cm := CombatManager.new()
	add_child_autofree(cm)
	assert_true(cm.start_combat())
	cm.current_phase = CombatManager.CombatPhase.ROBOT
	var duel := BossDuel.new()
	duel.setup(cm, RandomNumberGenerator.new())
	assert_eq(duel.arms, Armory.mounted())
	assert_eq(duel.unavailable("raggio_gelante"), "")


func test_every_weapon_has_a_plan_a_test_and_a_foe() -> void:
	for id: String in DuelData.FORGED_WEAPONS:
		assert_true(Armory.PLANS.has(id), id)
		assert_true(DuelData.WEAPONS.has(id), id)
		assert_false(DuelData.COUNTERS[id].is_empty(), id)
		assert_ne(DuelData.WEAPONS[id]["desc"], "")
	for family: String in EnemyData.FAMILIES:
		assert_ne(Armory.made_for(family), "", "There is a weapon against the %s" % family)
	assert_eq(Armory.made_for("divoratori"), "", "Nobody has one against a nemesis")


# --- Partite salvate ---

func test_weapons_survive_a_saved_game() -> void:
	Armory.state()["built"] = ["arpione"]
	Armory.mount(3, "arpione")
	Armory.state()["making"] = "trivella"
	Armory.state()["work"] = 90
	var back := Armory.from_save(JSON.parse_string(JSON.stringify(Armory.state())))
	assert_eq(back, Armory.state())
	assert_typeof(back["work"], TYPE_INT)


func test_old_and_broken_saves_get_the_usual_weapons() -> void:
	assert_eq(Armory.from_save({}), Armory.blank())
	var odd := Armory.from_save({ "built": ["arpione", "spada"], "mounted": ["arpione", "arpione", "trivella"], "making": "arpione", "work": 40.0 })
	assert_eq(odd["built"], ["arpione"])
	assert_eq(odd["mounted"], DuelData.BASE_WEAPONS, "Four different ones, all yours, or the usual four")
	assert_eq(odd["making"], "", "It is already built")


# --- Pannelli, consigli, manuale ---

func test_robot_panel_offers_the_choice_only_with_something_to_choose() -> void:
	var box := ArmsBox.new()
	add_child_autofree(box)
	box.refresh()
	assert_false(box._grid.visible, "Only four weapons: nothing to choose")
	assert_string_contains(box.note.text, "Armeria")
	Armory.state()["built"] = ["arpione"]
	box.refresh()
	assert_true(box._grid.visible)
	assert_eq(box._slots[0].item_count, 5)
	watch_signals(box)
	box._choose(3, box._owned.find("arpione"))
	assert_true("arpione" in Armory.mounted())
	assert_signal_emitted(box, "swapped")


func test_robot_panel_points_to_the_right_weapon() -> void:
	Armory.state()["built"] = ["arpione"]
	GameState.next_enemy = { "family": "volanti", "name": "Volanti", "nemesis": false, "ability": "", "level": 5 }
	var box := ArmsBox.new()
	add_child_autofree(box)
	box.refresh()
	assert_false("Volanti" in box.note.text, "Without a Radar nobody knows")
	_bm.build_room(RoomData.RoomType.RADAR, Vector2i.ZERO)
	assert_eq(EnemyManager.radar_level(), 1)
	box.refresh()
	assert_string_contains(box.note.text, "monta l'Arpione")
	Armory.mount(3, "arpione")
	box.refresh()
	assert_string_contains(box.note.text, "hai già l'Arpione")


func test_forge_box_follows_the_work() -> void:
	_armory()
	var box := ForgeBox.new()
	add_child_autofree(box)
	box.refresh()
	assert_true((box._rows["arpione"]["button"] as Button).visible)
	assert_false((box._rows["arpione"]["button"] as Button).disabled)
	watch_signals(box)
	(box._rows["arpione"]["button"] as Button).pressed.emit()
	assert_signal_emitted_with_parameters(box, "requested", ["arpione"])
	Armory.start("arpione")
	box.refresh()
	assert_true((box._rows["arpione"]["bar"] as ProgressBar).visible)
	assert_true((box._rows["trivella"]["button"] as Button).disabled, "One at a time")
	Armory.forge(10000)
	box.refresh()
	assert_string_contains((box._rows["arpione"]["state"] as Label).text, "pronta")


func test_manual_explains_weapons_and_families() -> void:
	var weapons := ManualPages.page("armeria")
	for id: String in DuelData.FORGED_WEAPONS:
		assert_string_contains(weapons["text"], DuelData.NAMES[id])
	assert_string_contains(ManualPages.live("armeria", null, {}), DuelData.NAMES["maglio_perforante"])
	var families: String = ManualPages.page("mostri")["text"]
	assert_string_contains(families, "Corazzati")
	assert_false("Colossi" in families, "The ones still to come are not told")
	GameState.bestiary["granitor"] = { "armi": [], "colpi": [] }
	assert_string_contains(ManualPages.page("mostri")["text"], "Colossi")
