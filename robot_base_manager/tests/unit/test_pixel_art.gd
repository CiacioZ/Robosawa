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
	assert_eq(cell, Vector2(28, 26))
	for type in Type.values():
		var info := PixelArt.room_info(type)
		var key: String = Type.keys()[type]
		assert_false(info.is_empty(), "%s is in art.json" % key)
		var tex := PixelArt.texture(info["image"])
		assert_not_null(tex, "%s image loads" % key)
		if tex == null:
			continue
		var frames := int(info["frames"])
		assert_eq(tex.get_width(), int(cell.x) * RoomData.width_of(type) * frames, "%s width" % key)
		assert_eq(tex.get_height(), int(cell.y) * RoomData.height_of(type), "%s height" % key)
		assert_gt((info["spots"] as Array).size(), 0, "%s has places for people" % key)


func test_staff_sheets_match_poses_roles_and_hair_styles():
	var sp := PixelArt.sprite()
	var size := PixelArt.vec(sp["size"])
	var columns := (sp["poses"] as Array).size() * int(sp["frames"])
	var body := PixelArt.texture(sp["body"])
	assert_eq(body.get_size(), Vector2(columns * size.x, (sp["roles"] as Array).size() * size.y))
	assert_eq(PixelArt.texture(sp["skin"]).get_size(), Vector2(columns * size.x, size.y))
	assert_eq(PixelArt.texture(sp["hair"]).get_size(), Vector2(columns * size.x, (sp["hair_styles"] as Array).size() * size.y))
	for role in Role.keys():
		assert_has(sp["roles"], role, "A uniform for every role")
	for pose in sp["poses"]:
		assert_true(sp["icon_offset"].has(pose), "Bubble position for %s" % pose)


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
	for name in StaffVisuals.ICONS.values():
		assert_gt(PixelArt.icon_index(name), -1, "Icon %s" % name)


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


func test_looks_are_stable_per_person():
	var a := _person(Role.PILOTA, 4)
	assert_eq(StaffVisuals.hair_color(a), StaffVisuals.hair_color(_person(Role.MEDICO, 4)))
	assert_between(StaffVisuals.hair_style(a), 0, (PixelArt.sprite()["hair_styles"] as Array).size() - 1)


# --- Zoom a scatti (pixel netti) ---

func test_zoom_snaps_to_levels():
	assert_eq(SectionView.snap_zoom(1.37), 1.25)
	assert_eq(SectionView.snap_zoom(0.1), SectionView.MIN_ZOOM)
	assert_eq(SectionView.snap_zoom(9.0), SectionView.MAX_ZOOM)
	var view := SectionView.new()
	add_child_autofree(view)
	view.set_zoom(1.0)
	view.zoom_in()
	assert_eq(view.zoom, 1.25)
	view.zoom_out()
	view.zoom_out()
	assert_eq(view.zoom, 0.75)
	for level in SectionView.ZOOM_LEVELS:
		var px: float = PixelArt.POINTS_PER_PIXEL * level * 2.0   # pixel dello schermo Retina
		assert_eq(px, roundf(px), "Level %s keeps art pixels whole on Retina" % level)
