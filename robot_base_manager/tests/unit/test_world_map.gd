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


func test_panic_colors_the_land():
	var id: String = WorldData.REGIONS.keys()[0]
	GameState.regions[id]["panic"] = 0
	var calm := WorldMapView.region_color(id)
	GameState.regions[id]["panic"] = 100
	var panic := WorldMapView.region_color(id)
	assert_gt(panic.r - panic.g, calm.r - calm.g, "More panic, redder land")
	GameState.regions[id]["withdrawn"] = true
	assert_eq(WorldMapView.region_color(id), WorldMapView.LAND_WITHDRAWN)
