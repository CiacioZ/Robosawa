extends GutTest
# Nomi del personale, del Rivale e del Robot nero (NameData, NameMaker, 2026-12-30)

const FONTS := ["res://assets/fonts/barlow-500.woff2", "res://assets/fonts/barlow-600.woff2", "res://assets/fonts/chakra-petch-700.woff2"]


func before_each():
	seed(20261230)
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.MONTAGNA, GameData.RobotArchetype.TITANO_SOLITARIO)


func _saves() -> SaveManager:
	return autofree(SaveManager.new())


func _crowd(size: int, home := "") -> Array:
	var people := []
	for i in size:
		var s := StaffData.new()
		s.id = i
		var who := NameMaker.person(people, home)
		s.name = who["name"]
		s.face = who["face"]
		people.append(s)
	return people


# --- Gli elenchi ---

func test_there_are_thousands_of_names():
	var combos := 0
	for g in NameData.PEOPLE:
		combos += (g["m"].size() + g["f"].size()) * g["s"].size()
	assert_gt(combos, 8000, "Before there were 24 names in all")


func test_lists_have_no_repeats_and_known_regions():
	for g in NameData.PEOPLE:
		assert_true(g["region"] == "" or WorldData.REGIONS.has(g["region"]), "Region %s" % g["region"])
		for key in ["m", "f", "s"]:
			var seen := {}
			for word: String in g[key]:
				assert_false(seen.has(word), "%s twice in %s" % [word, g["region"]])
				seen[word] = true
		for word: String in g["m"]:
			assert_does_not_have(g["f"], word, "%s is a man's or a woman's name" % word)
			assert_false(word.contains(" "), "First names are one word: %s" % word)
	for list in [NameData.RIVAL_MEN, NameData.RIVAL_WOMEN, NameData.RIVAL_SURNAMES]:
		var seen := {}
		for word in list:
			assert_false(seen.has(word), word)
			seen[word] = true


func test_every_letter_can_be_written():
	var letters := {}
	for g in NameData.PEOPLE:
		for key in ["m", "f", "s"]:
			for word: String in g[key]:
				for c in word:
					letters[c] = true
	for word: String in NameData.RIVAL_MEN + NameData.RIVAL_WOMEN + NameData.RIVAL_SURNAMES:
		for c in word:
			letters[c] = true
	for path in FONTS:
		var font: FontFile = load(path)
		for c: String in letters:
			if c != "*":
				assert_true(font.has_char(c.unicode_at(0)), "%s in %s" % [c, path])


# --- Il personale ---

func test_nobody_shares_a_name_in_a_full_base():
	for run in 10:
		var first := {}
		var last := {}
		for s: StaffData in _crowd(30):
			var family := s.name.trim_prefix(s.short_name()).strip_edges()
			assert_false(first.has(s.short_name()), "Two %s" % s.short_name())
			assert_false(last.has(family), "Two %s" % family)
			assert_ne(family, "")
			first[s.short_name()] = true
			last[family] = true


func test_names_match_the_faces():
	var women := {}
	var men := {}
	for g in NameData.PEOPLE:
		for word in g["f"]:
			women[word] = true
		for word in g["m"]:
			men[word] = true
	var seen_women := 0
	for s: StaffData in _crowd(60):
		var woman := StaffVisuals.is_woman_face(StaffVisuals.face_index(s))
		seen_women += int(woman)
		assert_true((women if woman else men).has(s.short_name()), "%s with a %s face" % [s.name, "woman's" if woman else "man's"])
	assert_gt(seen_women, 10)


func test_faces_repeat_only_when_they_run_out():
	var seen := {}
	for s: StaffData in _crowd(StaffVisuals.face_count()):
		assert_false(seen.has(s.face), "Everyone looks different at first")
		seen[s.face] = true


func test_russian_surnames_follow_the_gender():
	assert_eq(NameMaker._surname("Volkov*", false), "Volkov")
	assert_eq(NameMaker._surname("Volkov*", true), "Volkova")
	assert_eq(NameMaker._surname("Nowak", true), "Nowak")


func test_locals_show_up_more_often():
	var count := func(home: String) -> int:
		var n := 0
		for i in 400:
			if NameMaker._group(home, "m")["region"] == "africa":
				n += 1
		return n
	assert_gt(count.call("africa"), count.call("") * 1.5)


func test_recruits_get_a_name_and_a_face():
	var manager := StaffManager.new()
	add_child_autofree(manager)
	var room := RoomData.new()
	room.type = RoomData.RoomType.ALLOGGI
	GameState.base_graph.add_room(room)
	var s := manager.recruit("PILOTA")
	assert_not_null(s)
	assert_gt(s.name.split(" ").size(), 1, "Name and surname")
	assert_between(s.face, 0, StaffVisuals.face_count() - 1)
	assert_eq(StaffVisuals.face_index(s), s.face)


func test_old_people_keep_name_and_face():
	var s := StaffData.new()
	s.name = "Koji II"
	assert_eq(s.short_name(), "Koji II")
	assert_eq(StaffVisuals.face_index(s), StaffVisuals.face_named("Koji"))


func test_name_and_face_are_saved():
	GameState.staff.assign(_crowd(3))
	var data := _saves().serialize_state()
	var names := GameState.staff.map(func(s): return [s.name, s.face])
	GameState.staff = []
	assert_true(_saves().deserialize_state(JSON.parse_string(JSON.stringify(data))))
	assert_eq(GameState.staff.map(func(s): return [s.name, s.face]), names)


# --- Il Rivale ---

func test_the_rival_changes_every_game():
	var rivals := {}
	var robots := {}
	for i in 40:
		var story := StoryManager.new_story()
		rivals[story["rival_name"]] = true
		robots[story["black_robot"]] = true
		assert_true(story["rival_name"].ends_with(story["rival_surname"]))
		assert_true(story["rival_name"].begins_with("Dr.ssa " if story["rival_woman"] else "Dr. "))
	assert_gt(rivals.size(), 30)
	assert_gt(robots.size(), 25)


func test_every_scene_reads_well_for_him_and_for_her():
	for woman in [false, true]:
		GameState.story.merge({ "rival_name": "Dr.ssa Ilse Krell" if woman else "Dr. Egon Krell", "rival_surname": "Krell",
			"rival_woman": woman, "black_robot": "Yamigane" }, true)
		for id in StoryData.SCENES:
			var told := StoryManager.scene(id)
			for text: String in [told["title"], told["text"]]:
				for mark in ["[", "]", "{", "}", "|", "%d", "%s", "%%"]:
					assert_false(text.contains(mark), "%s in %s" % [mark, id])
		var act2: String = StoryManager.scene("act2")["text"]
		assert_string_contains(act2, "La Dr.ssa Ilse Krell, tua ex collega" if woman else "Il Dr. Egon Krell, tuo ex collega")
		assert_string_contains(act2, "Yamigane")
		assert_string_contains(StoryManager.scene("duel_won")["title"], "Yamigane")


func test_old_games_keep_the_old_rival():
	var data := _saves().serialize_state()
	for key in StoryData.OLD_NAMES:
		data["story"].erase(key)
	assert_true(_saves().deserialize_state(JSON.parse_string(JSON.stringify(data))))
	assert_eq(StoryManager.rival_name(), "Dr. Viktor Raske")
	assert_eq(StoryManager.black_robot(), "Kurogane")


func test_new_games_keep_their_rival_when_loaded():
	var before := [StoryManager.rival_name(), StoryManager.rival_surname(), StoryManager.black_robot(), GameState.story["rival_woman"]]
	var data := _saves().serialize_state()
	GameState.story = StoryManager.new_story()
	assert_true(_saves().deserialize_state(JSON.parse_string(JSON.stringify(data))))
	assert_eq([StoryManager.rival_name(), StoryManager.rival_surname(), StoryManager.black_robot(), GameState.story["rival_woman"]], before)
