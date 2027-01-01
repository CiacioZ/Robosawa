# test_spare_parts.gd - Il Magazzino e i ricambi: farli, montarli, spenderli per la base, ladri (varietà, passo 3)
extends GutTest

const Type := RoomData.RoomType

var _bm: BaseManager
var _sm: StaffManager
var _dm: DamageManager
var _rm: ResourceManager
var _gen: int


func before_each() -> void:
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_bm = BaseManager.new()
	_sm = StaffManager.new()
	_dm = DamageManager.new()
	_rm = ResourceManager.new()
	for m in [_bm, _sm, _dm, _rm]:
		add_child_autofree(m)
	_dm.set_process(false)
	_rm.set_process(false)
	_rich()
	_gen = _bm.build_room(Type.GENERATORE, Vector2i.ZERO)
	_rich()


func after_each() -> void:
	LaunchBays.required = false


func _rich() -> void:
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }


func _build(type: int) -> RoomData:
	var id := _bm.build_room(type, Vector2i.ZERO, _gen)
	_rich()
	return GameState.base_graph.nodes[id]


func _stock(n: int) -> void:
	GameState.parts["count"] = n


# --- Farli ---

func test_one_store_only_and_it_gets_bigger() -> void:
	assert_eq([SpareParts.capacity(), SpareParts.stock()], [0, 0])
	var store := _build(Type.MAGAZZINO)
	assert_eq(SpareParts.room(), store)
	assert_eq(SpareParts.capacity(), SpareParts.PER_LEVEL)
	assert_string_contains(BaseLayout.placement_error(Type.MAGAZZINO, Vector2i(5, 2)), "Magazzino", "One is enough")
	store.level = store.max_level
	assert_eq(SpareParts.capacity(), 9)
	_stock(50)
	assert_eq(SpareParts.stock(), 9, "Never more than the shelves hold")


func test_the_workshop_makes_them_when_it_has_nothing_else_to_do() -> void:
	var shop := _build(Type.OFFICINA)
	assert_eq(_rm.parts_crew(), [], "No store, no parts")
	_build(Type.MAGAZZINO)
	assert_eq(_rm.parts_crew().size(), 1)
	GameState.robot.hp -= 10
	assert_eq(_rm.parts_crew(), [], "The Robot comes first")
	_rm.robot_away = true
	assert_eq(_rm.parts_crew().size(), 1, "But not while it is out fighting")
	_rm.robot_away = false
	GameState.robot.hp = GameState.robot.max_hp
	watch_signals(_rm)
	var hours := ceili(SpareParts.WORK / float(_rm.workshop_crew()[0]["rate"])) + 1
	for hour in hours:
		_rm._produce_all_rooms()
	assert_eq(SpareParts.stock(), 1)
	assert_signal_emitted(_rm, "part_ready")
	assert_gt(shop.level, 0)


func test_they_cost_alloys_but_never_the_last_ones() -> void:
	_build(Type.MAGAZZINO)
	GameState.resources["leghe"] = SpareParts.METAL + SpareParts.KEEP - 1
	assert_false(SpareParts.wants())
	assert_eq(SpareParts.prepare(500), { "metal": 0, "made": 0 })
	GameState.resources["leghe"] += 1
	assert_eq(SpareParts.prepare(SpareParts.WORK / 2), { "metal": SpareParts.METAL, "made": 0 })
	assert_eq(GameState.resources["leghe"], SpareParts.KEEP)
	GameState.resources["leghe"] = 0
	assert_true(SpareParts.wants(), "The one already begun is paid for")
	assert_eq(SpareParts.prepare(500), { "metal": 0, "made": 1 })


func test_a_full_store_stops_the_work() -> void:
	_build(Type.MAGAZZINO)
	var done := SpareParts.prepare(SpareParts.WORK * 10)
	assert_eq(done, { "metal": SpareParts.METAL * 3, "made": 3 })
	assert_false(SpareParts.wants())
	assert_eq(SpareParts.prepare(100), { "metal": 0, "made": 0 })


func test_building_blocks_come_before_the_parts() -> void:
	_build(Type.OFFICINA)
	_build(Type.MAGAZZINO)
	GameState.story["act"] = 3
	_bm.build_room(Type.CANTIERE, Vector2i.ZERO, _gen)
	if FinalProject.wants_blocks():
		assert_eq(_rm.parts_crew(), [])
	else:
		pending("Nessun posto per il Cantiere in questa base di prova")


# --- Montarli sul Robot ---

func test_a_broken_robot_takes_what_it_needs() -> void:
	_build(Type.MAGAZZINO).level = 3
	_stock(9)
	var robot: RobotData = GameState.robot
	var part := SpareParts.part_hp(robot)
	assert_eq(part, 20)
	robot.hp = 25
	assert_eq(SpareParts.needed(), 4, "Seventy-five HP missing: the fourth one is used almost whole")
	assert_eq(SpareParts.fit_robot(), 4)
	assert_eq([robot.hp, SpareParts.stock()], [100, 5])
	robot.hp = 90
	assert_eq(SpareParts.needed(), 0, "Not for a scratch: the Workshop will do")
	assert_eq(SpareParts.fit_robot(), 0)
	robot.hp = 85
	assert_eq(SpareParts.fit_robot(), 1)
	robot.hp = 10
	assert_eq(SpareParts.fit_robot(1), 1, "One at a time, by hand")
	assert_eq(robot.hp, 30)
	assert_eq(robot.elements().reduce(func(sum, p): return sum + p["hp"], 0), robot.hp, "Spread over the elements")


func test_not_enough_parts_still_help() -> void:
	_build(Type.MAGAZZINO)
	_stock(2)
	GameState.robot.hp = 20
	assert_eq(SpareParts.fit_robot(), 2)
	assert_eq([GameState.robot.hp, SpareParts.stock()], [60, 0])
	GameState.robot.hp = 20
	assert_eq(SpareParts.fit_robot(), 0)


# --- Spenderli per la base ---

func test_a_room_is_as_good_as_new_at_once() -> void:
	var store := _build(Type.MAGAZZINO)
	var lab := _build(Type.LABORATORIO)
	assert_string_contains(SpareParts.fix_error(lab), "niente da aggiustare")
	lab.hp = 7
	assert_string_contains(SpareParts.fix_error(lab), "Non ci sono ricambi")
	assert_false(_dm.fix_with_part(lab))
	_stock(1)
	assert_eq(SpareParts.fix_error(lab), "")
	store.flooded = true
	assert_eq(SpareParts.fix_error(lab), "Il Magazzino è allagato")
	store.flooded = false
	store.powered = false
	assert_eq(SpareParts.fix_error(lab), "Il Magazzino è al buio")
	assert_eq(SpareParts.fit_robot(), 0)
	store.powered = true
	lab.invaded = true
	assert_string_contains(SpareParts.fix_error(lab), "intrusi")
	lab.invaded = false
	lab.flooded = true
	assert_true(_dm.fix_with_part(lab))
	assert_eq([lab.hp, SpareParts.stock()], [lab.max_hp, 0])
	assert_false(lab.flooded, "Dry again")


func test_the_store_can_mend_itself() -> void:
	var store := _build(Type.MAGAZZINO)
	store.hp = 5
	_stock(1)
	assert_true(_dm.fix_with_part(store))
	assert_eq(store.hp, store.max_hp)


func test_a_collapsed_shaft_opens_again() -> void:
	LaunchBays.required = true
	_build(Type.MAGAZZINO)
	var id := _bm.place_room(Type.HANGAR_NAVICELLA, Vector2i(12, 0))
	assert_ne(id, -1, BaseLayout.placement_error(Type.HANGAR_NAVICELLA, Vector2i(12, 0)))
	var bay: RoomData = GameState.base_graph.nodes[id]
	assert_false(bay.shaft.is_empty(), "It has its own shaft")
	bay.shaft["hp"] = 0
	assert_true(LaunchBays.is_broken(bay))
	_stock(1)
	watch_signals(_dm)
	assert_true(_dm.fix_with_part(bay), "Even with the alarm ringing")
	assert_false(LaunchBays.is_broken(bay))
	assert_eq(bay.shaft["hp"], bay.shaft["max_hp"])
	assert_signal_emitted(_dm, "shaft_reopened")


func test_clicking_a_shaft_opens_its_hangar() -> void:
	LaunchBays.required = true
	_build(Type.MAGAZZINO)
	var id := _bm.place_room(Type.HANGAR_NAVICELLA, Vector2i(12, 2))
	var bay: RoomData = GameState.base_graph.nodes[id]
	bay.shaft["hp"] = 0
	_stock(1)
	var view := _view()
	var well: Vector2i = LaunchBays.shaft_cells().keys().filter(func(c): return LaunchBays.shaft_cells()[c] == id)[0]
	var map: SectionView = view.section_view
	assert_string_contains(map._get_tooltip(map.cell_rect(well).get_center()), "con un ricambio")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = map.cell_rect(well).get_center()
	map._gui_input(click)
	assert_eq(view._selected_room_id, id)
	assert_true(view.part_button.visible)
	view.part_button.pressed.emit()
	assert_false(LaunchBays.is_broken(bay))


# --- Ladri, demolizioni, salvataggi ---

func test_the_parts_go_with_the_store() -> void:
	var store := _build(Type.MAGAZZINO)
	_stock(3)
	GameState.parts["work"] = 50
	_bm.demolish_room(store.id)
	assert_eq([GameState.parts["count"], GameState.parts["work"]], [0, 0])


func test_taken_and_given_back() -> void:
	_build(Type.MAGAZZINO)
	_stock(3)
	assert_eq(RaidManager.resource_icon(RaidManager.PARTS), "📦")
	assert_eq(SpareParts.take(2), 2)
	assert_eq(SpareParts.stock(), 1)
	assert_eq(SpareParts.take(5), 1)
	SpareParts.put_back(5)
	assert_eq(SpareParts.stock(), 3, "As many as fit")


func test_saved_and_loaded() -> void:
	_build(Type.MAGAZZINO)
	GameState.parts = { "count": 2, "work": 60, "auto": false }
	var sm := SaveManager.new()
	add_child_autofree(sm)
	var path := "user://test_ricambi.json"
	assert_eq(sm.save_game(path), OK)
	GameState.parts = SpareParts.blank()
	assert_eq(sm.load_game(path), OK)
	assert_eq(GameState.parts, { "count": 2, "work": 60, "auto": false })
	assert_eq(SpareParts.from_save({}), SpareParts.blank(), "Old saves have none")
	SaveManager.delete_save(path)


# --- Pannelli ---

func _view() -> Control:
	var view: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(view)
	view.resource_manager.set_process(false)
	return view


func test_the_box_of_the_store() -> void:
	var store := _build(Type.MAGAZZINO)
	_build(Type.OFFICINA)
	var view := _view()
	view._on_room_selected(store.id)
	var box: PartsBox = view.parts_box
	assert_true(box.is_visible_in_tree())
	assert_string_contains(box.stock_label.text, "nessun ricambio su 3")
	assert_string_contains(box.now_label.text, "ne sta facendo uno")
	box.auto.button_pressed = false
	assert_false(GameState.parts["auto"])
	GameState.resources["leghe"] = 20
	view._update_info_panel()
	assert_string_contains(box.now_label.text, "non si toccano")
	_rich()
	_stock(3)
	view._update_info_panel()
	assert_string_contains(box.now_label.text, "È pieno")
	view._on_room_selected(_gen)
	assert_false(box.is_visible_in_tree())


func test_a_click_and_the_room_is_fixed() -> void:
	_build(Type.MAGAZZINO)
	var lab := _build(Type.LABORATORIO)
	var view := _view()
	view._on_room_selected(lab.id)
	assert_false(view.part_button.visible, "Nothing to fix")
	lab.hp = 4
	view._update_info_panel()
	assert_true(view.part_button.visible)
	assert_true(view.part_button.disabled, "No parts yet")
	_stock(2)
	view._update_info_panel()
	assert_false(view.part_button.disabled)
	view.part_button.pressed.emit()
	assert_eq([lab.hp, SpareParts.stock()], [lab.max_hp, 1])
	assert_false(view.part_button.visible)
	assert_true(GameState.event_log.any(func(e): return "rimessa a posto con un ricambio" in e["text"]))


func test_back_from_a_fight_they_fit_by_themselves() -> void:
	_build(Type.MAGAZZINO)
	var view := _view()
	_stock(3)
	GameState.robot.hp = 55
	assert_string_contains(view._fit_parts(), "Montati 2 ricambi")
	assert_eq([GameState.robot.hp, SpareParts.stock()], [95, 1])
	GameState.robot.hp = 55
	GameState.parts["auto"] = false
	assert_eq(view._fit_parts(), "", "The player keeps them")
	view.robot_panel._refresh()
	assert_true(view.robot_panel.part_button.visible)
	assert_string_contains(view.robot_panel.part_button.text, "+20 HP (1)")
	view.robot_panel.part_button.pressed.emit()
	assert_eq([GameState.robot.hp, SpareParts.stock()], [75, 0])
	view.robot_panel._refresh()
	assert_false(view.robot_panel.part_button.visible)


func test_the_shelves_fill_up_on_the_map() -> void:
	var store := _build(Type.MAGAZZINO)
	store.level = 3
	assert_eq(int(PixelArt.room_info(Type.MAGAZZINO)["varianti"]), store.max_level * SpareParts.PER_LEVEL + 1)
	assert_eq(SectionArt.variant(store), 0)
	_stock(4)
	assert_eq(SectionArt.variant(store), 4)
	_stock(9)
	assert_eq(SectionArt.variant(store), 9)
