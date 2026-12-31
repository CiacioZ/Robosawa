# test_variety.gd - Ogni regione ha i suoi mostri e il suo paesaggio (2026-12-31)
# Quale mostro arriva dipende dalla città attaccata; in quella della base vengono dal suo Bioma. Con due
# città attaccate i mostri sono due, e scegliendo la città si sceglie anche quale affrontare.
extends GutTest

const HOME := "europa"


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.home_region = HOME
	GameState.next_enemy = _enemy("corazzati")


func after_each():
	get_tree().paused = false


func _enemy(family: String, level := 5) -> Dictionary:
	return { "family": family, "name": EnemyData.FAMILIES[family]["name"], "nemesis": false, "ability": "", "level": level }


func _radar(level: int) -> void:
	var bm: BaseManager = add_child_autofree(BaseManager.new())
	GameState.resources["leghe"] = 1000
	GameState.base_graph.nodes[bm.build_room(RoomData.RoomType.RADAR, Vector2i.ZERO)].level = level


# --- Quale mostro ---

func test_every_region_has_its_monsters():
	var used := {}
	for region: String in WorldData.REGIONS:
		var biome: int = WorldData.REGIONS[region]["habitat"]
		used[biome] = true
		assert_true(EnemyData.HABITATS.has(biome), region)
		GameState.home_region = "giappone" if region != "giappone" else "asia"
		assert_eq(WorldManager.habitat(region), biome)
		for family: String in EnemyData.FAMILIES:
			assert_eq(EnemyManager.species(_enemy(family), region), EnemyData.SPECIES[biome][family], "%s, %s" % [region, family])
	assert_eq(used.size(), EnemyData.SPECIES.size(), "Every kind of monster has a place to come from")


func test_at_home_they_come_from_the_biome_of_the_base():
	assert_eq(WorldManager.habitat(HOME), GameData.BaseType.GEOFRONT)
	assert_eq(EnemyManager.species(_enemy("corazzati"), HOME)[0], "talpadon")
	assert_eq(EnemyManager.species(_enemy("corazzati"), "asia")[0], "rocciodonte", "The same kind of enemy, elsewhere")
	assert_eq(EnemyManager.species(_enemy("corazzati"), "")[0], "talpadon", "Off the map it counts as home")


func test_the_nemesis_is_the_same_everywhere_and_comes_one_time_in_four():
	var nemesis := EnemyManager.plan_next([0.2])
	assert_true(nemesis["nemesis"])
	for region: String in WorldData.REGIONS:
		assert_eq(EnemyManager.species(nemesis, region)[0], "divoratori")
	assert_false(EnemyManager.plan_next([0.0, 0.0])["nemesis"], "Never twice in a row")
	seed(4)
	var met := 0
	for i in 2000:
		met += int(EnemyManager.plan_next()["nemesis"])
	assert_between(met / 2000.0, 0.22, 0.28)


func test_the_same_family_never_comes_twice_in_a_row():
	seed(5)
	var last := ""
	for i in 60:
		var family: String = EnemyManager.plan_next()["family"]
		assert_ne(family, last)
		last = family


func test_the_same_city_is_never_attacked_twice_in_a_row():
	seed(6)
	var last := ""
	for i in 60:
		GameState.attack = {}
		WorldManager.start_attack([], randf())
		assert_ne(GameState.attack["targets"][0], last)
		last = GameState.attack["targets"][0]


func test_fights_use_the_monster_and_the_landscape_of_the_city():
	WorldManager.start_attack(["oceania"])
	WorldManager.set_defending("oceania")
	var cm: CombatManager = add_child_autofree(CombatManager.new())
	cm._generate_enemies()
	assert_eq(cm.encounter["species"][0], "karapax")
	assert_eq(cm.encounter["place"], "oceania")
	assert_true(GameState.bestiary.has("karapax"), "Now it has been seen")
	GameState.attack = {}
	WorldManager.start_attack([HOME])
	WorldManager.set_defending(HOME)
	cm._generate_enemies()
	assert_eq(cm.encounter["species"][0], "talpadon")
	assert_eq(cm.encounter["place"], Landscape.HOME, "The city at sunset")


# --- Due città ---

func test_two_cities_have_two_different_monsters():
	for i in 30:
		GameState.attack = {}
		GameState.next_enemy = _enemy("corazzati") if i % 2 else EnemyManager.plan_next([0.0])
		WorldManager.start_attack(["africa", "asia"])
		var first := EnemyManager.encounter_at("africa")
		var second := EnemyManager.encounter_at("asia")
		assert_eq(first, GameState.next_enemy, "The planned one")
		assert_ne(second["family"], first["family"])
		assert_false(second["nemesis"], "One nemesis is enough")
		assert_eq(second["level"], first["level"])


func test_choosing_the_city_chooses_the_monster():
	WorldManager.start_attack(["africa", "asia"])
	var first := EnemyManager.encounter_at("africa")
	var second := EnemyManager.encounter_at("asia")
	WorldManager.set_defending("asia")
	assert_eq(GameState.next_enemy, second)
	assert_eq(EnemyManager.encounter_at("asia"), second)
	assert_eq(EnemyManager.encounter_at("africa"), first, "The other one stays where it is")
	GameState.attack = {}
	GameState.next_enemy = first
	WorldManager.start_attack(["africa", "asia"])
	WorldManager.set_defending("africa")
	assert_eq(GameState.next_enemy, first)


func test_a_story_attack_hits_one_city_only():
	GameState.story["act"] = 2
	GameState.story["duel_pending"] = true
	WorldManager.start_attack(["africa", "asia"])
	StoryManager.on_alarm()
	assert_eq(GameState.attack["targets"], ["africa"])
	assert_false(GameState.attack.has("enemies"))
	assert_string_contains(EnemyManager.intelligence_report(), StoryManager.black_robot())
	assert_eq(EnemyManager.who_comes("africa"), StoryManager.black_robot())


func test_the_second_monster_survives_a_save():
	WorldManager.start_attack(["africa", "asia"])
	var second := EnemyManager.encounter_at("asia")
	var sm: SaveManager = autofree(SaveManager.new())
	var data: Dictionary = JSON.parse_string(JSON.stringify(sm.serialize_state()))
	GameState.attack = {}
	assert_true(sm.deserialize_state(data))
	assert_eq(EnemyManager.encounter_at("asia"), second)
	assert_typeof(EnemyManager.encounter_at("asia")["level"], TYPE_INT)
	assert_eq(GameState.story["last_city"], "africa")


# --- Che cosa si sa ---

func test_the_report_names_the_monster_once_the_city_is_known():
	_radar(1)
	assert_eq(EnemyManager.intelligence_report(), "Prossimo nemico: Corazzati Lv5")
	WorldManager.start_attack(["oceania"])
	assert_string_contains(EnemyManager.intelligence_report(), "Karapax (Corazzati) Lv5")
	GameState.attack = {}
	WorldManager.start_attack(["oceania", "asia"])
	var report := EnemyManager.intelligence_report()
	assert_string_contains(report, "Oceania: Karapax (Corazzati) Lv5")
	assert_string_contains(report, "Asia: ")


func test_without_a_radar_only_the_place_is_known():
	WorldManager.start_attack(["oceania"])
	assert_eq(EnemyManager.who_comes("oceania"), "di solito mostri marini")
	assert_string_contains(EnemyManager.intelligence_report(), "sconosciuto")


func test_the_weak_spot_is_known_after_trying_it_or_with_a_good_radar():
	var weak: String = DuelData.weakness("karapax")["weak"]
	assert_eq(EnemyManager.weak_spot("karapax"), "")
	assert_string_contains(CityChoicePanel.weak_text("karapax"), "Mai affrontato")
	GameState.bestiary["karapax"] = { "armi": [], "colpi": [] }
	assert_string_contains(CityChoicePanel.weak_text("karapax"), "Già affrontato")
	GameState.bestiary["karapax"]["armi"].append(weak)
	assert_eq(EnemyManager.weak_spot("karapax"), weak)
	assert_eq(EnemyManager.weak_spot("idrakon"), "")
	_radar(2)
	assert_eq(EnemyManager.weak_spot("idrakon"), DuelData.weakness("idrakon")["weak"])


# --- Il Generale ---

func test_the_general_has_never_been_met():
	for biome: int in EnemyData.SPECIES:
		for family: String in EnemyData.SPECIES[biome]:
			if EnemyData.SPECIES[biome][family][0] != "saturnox":
				GameState.bestiary[EnemyData.SPECIES[biome][family][0]] = { "armi": [], "colpi": [] }
	for i in 10:
		FinalProject.find_general()
		assert_eq(FinalProject.general_name(), "Saturnox", "The only Colossus left")
	GameState.bestiary["saturnox"] = { "armi": [], "colpi": [] }
	FinalProject.find_general()
	assert_ne(FinalProject.general_name(), "", "If they have all been seen, one of them comes back")
	var ours: Array = EnemyData.SPECIES[GameState.base_type].values().map(func(s): return s[1])
	assert_does_not_have(ours, FinalProject.general_name())


# --- I paesaggi ---

func test_every_region_has_its_landscape():
	for region: String in WorldData.REGIONS:
		assert_true(Landscape.exists(region), region)
		var info: Dictionary = CombatArt.info("boss", "luoghi")[region]
		for key: String in Landscape.PLANES + ["primo_piano"]:
			assert_true(info["piani"].has(key), "%s: %s" % [region, key])
		for key: String in info["piani"]:
			var tex: Texture2D = load(PixelArt.DIR + info["piani"][key])
			assert_eq(tex.get_size(), Vector2(480, 150) if key == "angoli" else Landscape.SIZE, "%s: %s" % [region, key])
		assert_gt((info["aria"] as Array).size(), 0, "Something moves in %s" % region)
	assert_eq(WorldManager.landscape(HOME), Landscape.HOME)
	assert_eq(WorldManager.landscape("asia"), "asia")


func test_the_air_moves_only_with_the_time_of_the_scene():
	var frame: Control = add_child_autofree(Control.new())
	frame.size = Vector2(480, 200)
	var stage := PlaceView.new()
	frame.add_child(stage)
	for region: String in WorldData.REGIONS:
		GameState.home_region = "asia" if region != "asia" else HOME
		stage.show_place(region, _enemy("veloci"), true)
		assert_eq(stage.land.place, region)
		await wait_process_frames(2)
	assert_eq(Landscape._h(3, 1), Landscape._h(3, 1))
	assert_between(Landscape._h(12, 5), 0.0, 1.0)


func test_the_choice_panel_shows_what_the_radar_says():
	WorldManager.start_attack(["oceania", HOME])
	GameState.regions["oceania"]["panic"] = 80
	var panel := CityChoicePanel.create(add_child_autofree(Control.new()))
	panel.open(GameState.attack["targets"])
	assert_true(get_tree().paused)
	assert_eq(panel.buttons.size(), 2)
	var words := _words(panel)
	assert_string_contains(words, "serve un Radar")
	assert_string_contains(words, "mostri marini")
	assert_string_contains(words, "e si ritira")
	assert_string_contains(words, "È la tua regione")
	assert_eq(words.find("Karapax"), -1)
	panel.close()
	_radar(1)
	panel.open(GameState.attack["targets"])
	words = _words(panel)
	assert_string_contains(words, "Karapax (Corazzati) Lv5")
	watch_signals(panel)
	panel.buttons[1].pressed.emit()
	assert_signal_emitted_with_parameters(panel, "chosen", [HOME])
	assert_false(panel.is_open() or get_tree().paused)


func _words(node: Node) -> String:
	var all := ""
	for label: Label in node.find_children("*", "Label", true, false):
		if not label.is_queued_for_deletion():
			all += label.text + "\n"
	return all
