# test_world_map.gd - Planisfero della mappa del mondo (WorldMapView, assets/art/world/)
extends GutTest


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)


func test_every_region_is_painted_on_the_planisphere():
	var ids := WorldMapView.region_ids()
	for id in WorldData.REGIONS:
		assert_has(ids, id, "%s is on the map" % id)
		var a := WorldMapView.anchor(id)
		assert_true(a.x >= 0, "%s has a place for name and markers" % id)


func test_clicking_a_region_selects_it():
	var view := WorldMapView.new()
	view.size = Vector2(960, 400)
	add_child_autofree(view)
	watch_signals(view)
	for id in WorldData.REGIONS:
		var l := view._layout()
		var point: Vector2 = l[1] + (WorldMapView.anchor(id) + Vector2(0.5, 0.5)) * l[0]
		assert_eq(view.region_at(point), id, "The marker of %s is on its land" % id)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = point
		view._gui_input(click)
		assert_eq(view.selected, id)
	assert_signal_emit_count(view, "region_selected", WorldData.REGIONS.size())
	assert_eq(view.region_at(Vector2(-10, -10)), "", "Outside the map")


func test_small_regions_are_easy_to_click():
	var view := WorldMapView.new()
	view.size = Vector2(960, 440)
	add_child_autofree(view)
	var l := view._layout()
	for id in WorldData.REGIONS:
		assert_eq(view.region_at(view._tag_rect(id).get_center()), id, "The name plate of %s counts as the region" % id)
	# In mare, a un passo da una costa, vale la terra più vicina; in mezzo all'oceano niente
	var tokyo: Array = PixelArt.spec()["world"]["towns"].filter(func(t): return t[0] == "giappone")[0]
	var x: int = tokyo[1]
	while WorldMapView._region_in_cell(x, tokyo[2]) != 0:
		x += 1
	assert_eq(view.region_at(l[1] + Vector2(x + 1.5, tokyo[2] + 0.5) * l[0]), "giappone")
	assert_eq(view.region_at(l[1] + Vector2(30, 120) * l[0]), "", "Open ocean")


func test_towns_stand_in_their_region():
	var ids := WorldMapView.region_ids()
	var count := {}
	for town: Array in PixelArt.spec()["world"]["towns"]:
		assert_eq(ids[WorldMapView._region_in_cell(town[1], town[2]) - 1], town[0])
		count[town[0]] = count.get(town[0], 0) + 1
	for id in WorldData.REGIONS:
		assert_gte(count.get(id, 0), 3, "%s has its towns" % id)
	for key in ["stemma", "bandiera", "citta"]:
		assert_not_null(PixelArt.texture(PixelArt.spec()["world"]["figures"][key]["image"]), key)


func test_the_card_does_not_cover_the_names():
	var panel: PanelContainer = load("res://scenes/base_view.tscn").instantiate().get_node("MapOverlay/MapPanel")
	var view_root := panel.get_parent().get_parent()
	panel.get_parent().remove_child(panel)
	view_root.free()
	add_child_autofree(panel)
	GameState.base_type = GameData.BaseType.FORTEZZA_ITINERANTE   # la scheda più alta, col pulsante
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	GameState.story["act"] = 3
	GameState.story["countdown"] = 1
	for window: Vector2 in [Vector2(1552, 852), Vector2(1232, 672), Vector2(976, 528)]:
		panel.size = window
		await wait_process_frames(3)
		for id in ["africa", "sud_america"]:
			panel.selected = id
			panel.refresh()
			await wait_process_frames(1)
			assert_string_contains(panel.card_title.text, WorldManager.region_name(id))
			var card := Rect2(panel.card.position, panel.card.size)
			for other in WorldData.REGIONS:
				assert_false(card.intersects(panel.world_map._tag_rect(other)), "%s readable at %s" % [other, window])
			assert_false(card.intersects(panel.world_map._gate_tag_rect()), "The gate too")


func test_the_gate_opens_in_the_third_act():
	assert_eq(WorldMapView.gate_stage(), -1, "Nothing before")
	var view := WorldMapView.new()
	view.size = Vector2(960, 440)
	add_child_autofree(view)
	assert_false(view._gate_rect().has_area())
	GameState.story["act"] = 3
	var last := -1
	var wide := 0.0
	for left in range(StoryData.ACT3_ATTACKS, 0, -1):
		GameState.story["countdown"] = left
		assert_gt(WorldMapView.gate_stage(), last, "Wider at every attack")
		assert_gt(view._gate_rect().size.x, wide)
		last = WorldMapView.gate_stage()
		wide = view._gate_rect().size.x
		for id: String in WorldData.REGIONS:
			assert_false(view._gate_tag_rect().intersects(view._tag_rect(id)), "%s stays readable" % id)
	assert_eq(last, int(PixelArt.spec()["world"]["gate"]["stages"]) - 1, "Wide open at the last one")
	GameState.story["countdown"] = 0
	assert_eq(WorldMapView.gate_stage(), last)
	var middle := view._gate_rect().get_center()
	assert_string_contains(view._get_tooltip(middle), "Imperatore")
	assert_eq(view.region_at(middle), "", "It is in the ocean")


func test_where_the_black_robot_is():
	assert_eq(WorldMapView.black_robot_at(), "", "Nobody knows him yet")
	var other: String = WorldData.REGIONS.keys().filter(func(id): return id != GameState.home_region)[0]
	WorldManager.start_attack([other])
	GameState.attack["rival"] = true
	assert_eq(WorldMapView.black_robot_at(), other, "He got there first")
	GameState.attack = {}
	GameState.story["act"] = 3
	GameState.story["rival"] = "ally"
	assert_eq(WorldMapView.black_robot_at(), GameState.home_region)
	WorldManager.start_attack([GameState.home_region, other])
	StoryManager.send_ally(other)
	assert_eq(WorldMapView.black_robot_at(), other)


func test_panic_colors_the_land():
	var id: String = WorldData.REGIONS.keys()[0]
	GameState.regions[id]["panic"] = 0
	var calm := WorldMapView.region_color(id)
	GameState.regions[id]["panic"] = 100
	var panic := WorldMapView.region_color(id)
	assert_gt(panic.r - panic.g, calm.r - calm.g, "More panic, redder land")
	GameState.regions[id]["withdrawn"] = true
	assert_eq(WorldMapView.region_color(id), WorldMapView.LAND_WITHDRAWN)


func test_calm_land_keeps_its_own_colors():
	var id: String = WorldData.REGIONS.keys()[0]
	GameState.regions[id]["panic"] = 10
	assert_eq(WorldMapView.region_tint(id).a, 0.0, "Calm: forests, deserts and snow as painted")
	GameState.regions[id]["panic"] = 50
	var worried := WorldMapView.region_tint(id).a
	GameState.regions[id]["panic"] = 90
	assert_gt(WorldMapView.region_tint(id).a, worried, "The more panic, the more red covers them")
