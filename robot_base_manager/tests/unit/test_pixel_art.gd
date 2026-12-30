# test_pixel_art.gd - Disegni in pixel art (PixelArt) e cosa fanno le persone (StaffVisuals)
# Le immagini in assets/art/ si possono rifare a mano: questi test controllano che
# rispettino il formato che il gioco si aspetta (assets/art/README.md).
extends GutTest

const Type := RoomData.RoomType
const Role := StaffData.Role


func before_each():
	PixelArt.reload()
	GameState.unpaid_staff = []


func _room(type: int, hp := 100) -> RoomData:
	var r := RoomData.new()
	r.id = 1
	r.type = type
	r.hp = hp
	r.max_hp = 100
	return r


func _person(role: int, id := 1) -> StaffData:
	var s := StaffData.new()
	s.id = id
	s.role = role
	return s


# --- Formato delle immagini ---

func test_every_room_type_has_a_drawing_of_the_right_size():
	var cell := PixelArt.vec(PixelArt.spec()["cell"])
	assert_eq(cell, SectionArt.CELL)
	for type in Type.values():
		var info := PixelArt.room_info(type)
		var key: String = Type.keys()[type]
		assert_false(info.is_empty(), "%s is in art.json" % key)
		var tex := PixelArt.texture(info["image"])
		assert_not_null(tex, "%s image loads" % key)
		if tex == null:
			continue
		assert_eq(tex.get_width(), int(cell.x) * RoomData.width_of(type) * int(info["frames"]), "%s width" % key)
		assert_eq(tex.get_height(), int(cell.y) * RoomData.height_of(type) * int(info["varianti"]), "%s height" % key)
		assert_eq((info["lights"] as Array).size(), int(info["varianti"]), "%s has lights for every version" % key)
		for light in info["lights"][0]:
			assert_between(float(light[0]), 0.0, cell.x * RoomData.width_of(type), "%s light inside" % key)
			assert_between(float(light[1]), 0.0, cell.y * RoomData.height_of(type), "%s light inside" % key)


func test_generator_battery_and_hangar_change_with_the_game():
	assert_eq(int(PixelArt.room_info(Type.GENERATORE)["varianti"]), GameData.EnergyType.size(), "A core for every Thesis")
	var battery := _room(Type.ACCUMULATORE)
	battery.level = 1
	battery.battery_charge = 0.0
	assert_eq(SectionArt.variant(battery), 0)
	battery.battery_charge = PowerManager.get_battery_storage(battery)
	assert_eq(SectionArt.variant(battery), int(PixelArt.room_info(Type.ACCUMULATORE)["varianti"]) - 1, "Full battery")
	var robots := PixelArt.texture(PixelArt.room_info(Type.HANGAR)["robot"])
	assert_eq(robots.get_size(), Vector2(112 * GameData.RobotArchetype.size(), 156), "Every Robot in the Hangar")


func test_every_biome_has_its_ground_and_passages_have_drawings():
	for biome in GameData.BaseType.values():
		var grid := BaseLayout.FORTEZZA_GRID_SIZE if biome == GameData.BaseType.FORTEZZA_ITINERANTE else BaseLayout.GRID_SIZE
		var key: String = GameData.BaseType.keys()[biome]
		assert_eq(PixelArt.texture(PixelArt.biome(biome, "ground")["image"]).get_size(), Vector2(grid) * SectionArt.CELL, key)
		assert_eq(PixelArt.texture(PixelArt.biome(biome, "surface")["image"]).get_size(),
			Vector2(grid.x * SectionArt.CELL.x, float(PixelArt.spec()["terrain"]["surface_height"])), key)
		assert_eq(PixelArt.texture(PixelArt.biome(biome, "dug")["image"]).get_size(), Vector2(SectionArt.CELL.x * 4, SectionArt.CELL.y), key)
	for key in ["corridor", "door", "ladder", "hatch", "lift_door", "lift_shaft", "lift_cabin", "cracks", "flood", "pests", "breach"]:
		var info := PixelArt.terrain(key)
		assert_eq(PixelArt.texture(info["image"]).get_size(), PixelArt.vec(info["size"]) * Vector2(float(info.get("frames", 1)), 1), key)


func test_staff_sheets_match_poses_roles_and_faces():
	var sp := PixelArt.sprite()
	var size := PixelArt.vec(sp["size"])
	var roles: int = (sp["roles"] as Array).size()
	var columns := (sp["poses"] as Array).size() * int(sp["frames"])
	assert_eq(PixelArt.texture(sp["body"]).get_size(), Vector2(columns * size.x, roles * StaffVisuals.BUILDS * size.y))
	assert_eq((sp["builds"] as Array).size(), (sp["names"] as Array).size(), "A build for every face")
	for build in sp["builds"]:
		assert_between(int(build), 0, StaffVisuals.BUILDS - 1)
	assert_eq((sp["head_at"] as Array).size(), roles * StaffVisuals.BUILDS)
	assert_eq(PixelArt.texture(sp["heads"]).get_size(),
		PixelArt.vec(sp["head_size"]) * Vector2((sp["names"] as Array).size(), roles * int(sp["head_variants"])))
	assert_eq(PixelArt.texture(sp["portraits"]).get_size(), PixelArt.vec(sp["portrait_size"]) * Vector2((sp["names"] as Array).size(), roles))
	assert_eq((sp["head_of"] as Array).size(), columns)
	for role in Role.keys():
		assert_has(sp["roles"], role, "A uniform for every role")
	for places in sp["head_at"]:
		assert_eq((places as Array).size(), columns, "The neck of every frame")


func test_every_drawn_name_has_its_own_face():
	var seen := {}
	for person_name: String in PixelArt.sprite()["names"]:
		var s := _person(Role.PILOTA, seen.size() + 1)
		s.name = person_name
		var face := StaffVisuals.face_index(s)
		assert_false(seen.has(face), "%s looks like nobody else" % person_name)
		seen[face] = true
		s.name = person_name + " II"
		assert_eq(StaffVisuals.face_index(s), face, "Relatives look alike")
	var stranger := _person(Role.MEDICO, 5)
	stranger.name = "Nessuno"
	assert_eq(StaffVisuals.face_index(stranger), StaffVisuals.face_index(stranger))
	assert_not_null(StaffVisuals.portrait(stranger))


func test_room_places_use_known_poses_and_beds_exist_where_people_lie_down():
	var poses: Array = PixelArt.sprite()["poses"]
	for type in Type.values():
		for spot in PixelArt.room_info(type)["spots"]:
			if spot.has("pose"):
				assert_has(poses, spot["pose"], "%s uses a known pose" % Type.keys()[type])
	for pose in StaffVisuals.CARE_POSES.values():
		assert_has(poses, pose)
	assert_gt((PixelArt.room_info(Type.ALLOGGI)["beds"] as Array).size(), 0)
	assert_gt((PixelArt.room_info(Type.INFERMERIA)["beds"] as Array).size(), 0)
	for pose in StaffVisuals.ICONS:
		assert_has(poses, pose)
		assert_gt(PixelArt.icon_index(StaffVisuals.ICONS[pose]), -1, "Bubble for %s" % pose)
	for key in SectionView.SIGN_NAMES:
		assert_gt(PixelArt.sign_index(key), -1, "Sign %s" % key)


# --- Cosa fa ognuno ---

func test_workers_work_in_their_room_and_wait_when_it_is_off():
	var gen := _room(Type.GENERATORE)
	var maint := _person(Role.MANUTENTORE_BASE)
	assert_eq(StaffVisuals.activity(maint, gen), "", "Uses the work pose of its place")
	assert_eq(StaffVisuals.describe(maint, gen), "lavora")
	gen.powered = false
	assert_eq(StaffVisuals.activity(maint, gen), "attesa")
	gen.powered = true
	gen.is_active = false
	assert_eq(StaffVisuals.activity(maint, gen), "attesa")


func test_care_rooms_show_how_they_are_used():
	var pilot := _person(Role.PILOTA)
	assert_eq(StaffVisuals.activity(pilot, _room(Type.ALLOGGI)), "dorme")
	assert_eq(StaffVisuals.activity(pilot, _room(Type.INFERMERIA)), "a_letto")
	assert_eq(StaffVisuals.activity(pilot, _room(Type.BAR)), "rilassa")
	assert_eq(StaffVisuals.activity(pilot, _room(Type.GIARDINO_ZEN)), "medita")
	assert_eq(StaffVisuals.describe(pilot, _room(Type.INFERMERIA)), "si cura")
	# Il Medico in Infermeria lavora, non è un paziente
	assert_eq(StaffVisuals.activity(_person(Role.MEDICO), _room(Type.INFERMERIA)), "")
	# Piloti in Hangar aspettano, gli Addetti Sicurezza fanno la guardia
	assert_eq(StaffVisuals.activity(pilot, _room(Type.HANGAR)), "attesa")
	assert_eq(StaffVisuals.describe(_person(Role.ADDETTO_SICUREZZA), _room(Type.LABORATORIO)), "fa la guardia")
	# Un Manutentore in una stanza danneggiata la ripara
	assert_eq(StaffVisuals.activity(_person(Role.MANUTENTORE_BASE), _room(Type.BAR, 60)), "rilassa",
		"In a care room he takes a break")
	assert_eq(StaffVisuals.activity(_person(Role.MANUTENTORE_BASE), _room(Type.LABORATORIO, 60)), "chiave")


func test_states_show_over_the_job():
	var gen := _room(Type.GENERATORE)
	var maint := _person(Role.MANUTENTORE_BASE, 7)
	GameState.unpaid_staff = [7]
	assert_eq(StaffVisuals.activity(maint, gen), "sciopero")
	maint.mad = true
	assert_eq(StaffVisuals.activity(maint, gen), "folle")
	maint.catatonic_cycles = 2
	assert_eq(StaffVisuals.activity(maint, gen), "seduto")
	assert_eq(StaffVisuals.describe(maint, gen), "è sotto shock")


func test_workers_take_the_first_places():
	var lab := _room(Type.LABORATORIO)
	var guard := _person(Role.ADDETTO_SICUREZZA, 1)
	var tech := _person(Role.TECNICO_LABORATORIO, 2)
	assert_eq(StaffVisuals.sort_for_room([guard, tech], lab), [tech, guard])


# --- Dove sta ognuno ---

func _crowd(role: int, count: int) -> Array:
	var people := []
	for i in count:
		people.append(_person(role, i + 1))
	return people


func test_people_stay_inside_the_room_and_out_of_each_others_way():
	for type in Type.values():
		var room := _room(type)
		for role in [Role.MANUTENTORE_BASE, Role.PILOTA, Role.ADDETTO_SICUREZZA]:
			var crowd := _crowd(role, 4)
			for now in [0.0, 7.3, 33.1, 120.7]:
				var there := SectionPeople.places(room, crowd, now)
				assert_eq(there["people"].size() + int(there["hidden"]), 4)
				for p in there["people"]:
					assert_between(p["pos"].x, 5.0, room.get_width() * 56.0 - 5.0, "%s: inside" % Type.keys()[type])
					assert_between(p["pos"].y, 15.0, room.get_height() * 52.0, "%s: on the floor" % Type.keys()[type])
					assert_gt(PixelArt.pose_column(p["pose"], 0), -1, "%s: known pose %s" % [Type.keys()[type], p["pose"]])


func test_sleepers_take_a_bed_each_and_the_rest_sit_down():
	var there := SectionPeople.places(_room(Type.ALLOGGI), _crowd(Role.PILOTA, 6), 5.0)
	var beds := {}
	for p in there["people"]:
		if p["pose"] == "dorme":
			beds[p["pos"]] = true
	assert_eq(beds.size(), 4, "Four different beds")
	assert_eq(there["people"].filter(func(p): return p["pose"] == "seduto").size(), 2)


func test_a_lone_worker_walks_between_machines_and_the_idle_stroll():
	var room := _room(Type.GENERATORE)
	var maint := _person(Role.MANUTENTORE_BASE, 3)
	var poses := {}
	var places := {}
	for i in 400:
		var p: Dictionary = SectionPeople.places(room, [maint], i * 0.25)["people"][0]
		poses[p["pose"]] = true
		if p["pose"] != "cammina":
			places[p["pos"]] = true
	assert_true(poses.has("cammina"), "Walks to the next machine")
	assert_eq(places.size(), (PixelArt.room_info(Type.GENERATORE)["spots"] as Array).size(), "Uses every machine")
	# Sulle passerelle dell'Hangar non si cammina nel vuoto
	var hangar := _room(Type.HANGAR)
	var tech := _person(Role.TECNICO_HANGAR, 1)
	var first: Vector2 = SectionPeople.places(hangar, [tech], 0.0)["people"][0]["pos"]
	if first.y < 140.0:
		for i in 200:
			assert_eq(SectionPeople.places(hangar, [tech], i * 0.5)["people"][0]["pos"], first)


func test_same_moment_same_place():
	var crowd := _crowd(Role.ADDETTO_SICUREZZA, 3)
	assert_eq(str(SectionPeople.places(_room(Type.BAR), crowd, 42.0)), str(SectionPeople.places(_room(Type.BAR), crowd, 42.0)))


# --- Zoom a scatti (pixel netti) ---

func test_zoom_snaps_to_levels():
	assert_eq(SectionView.snap_zoom(1.37), 1.25)
	assert_eq(SectionView.snap_zoom(0.1), SectionView.MIN_ZOOM)
	assert_eq(SectionView.snap_zoom(9.0), SectionView.MAX_ZOOM)
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.MONTAGNA, GameData.RobotArchetype.TITANO_SOLITARIO)
	var view := SectionView.new()
	add_child_autofree(view)
	view.set_zoom(1.0)
	view.zoom_in()
	assert_eq(view.zoom, 1.25)
	view.zoom_out()
	view.zoom_out()
	assert_eq(view.zoom, 0.75)
	assert_eq(view._rooms.scale, Vector2(0.75, 0.75), "The art scales with the zoom")
	assert_eq(view._rooms.material, PixelArt.sharp_material(), "Sharp pixels at every zoom")


func test_landscape_shows_only_where_there_is_space():
	var scroll := ScrollContainer.new()
	add_child_autofree(scroll)
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	var view := SectionView.new()
	scroll.add_child(view)
	var grid := Vector2(BaseLayout.GRID_SIZE) * SectionView.BASE_CELL
	scroll.size = grid + Vector2(200, 30)
	view.fit_to(scroll.size)
	assert_eq(view.zoom, 1.0)
	assert_lte(view.grid_pixels().y, scroll.size.y, "The sky takes only what is left")
	assert_eq(view.cell_rect(Vector2i.ZERO).position.x, 100.0, "The base is centered")
	view.set_zoom(1.5)
	assert_eq(view.cell_rect(Vector2i.ZERO).position.y, 72.0, "All the landscape when scrolling anyway")
	assert_eq(view.cell_at(view.cell_rect(Vector2i(3, 2)).get_center()), Vector2i(3, 2))
	for layer in [view._ground, view._rooms, view._people, view._front, view._lights, view._notes]:
		assert_gte(layer.size.x, view.custom_minimum_size.x, "Layers without a size vanish while scrolling")
