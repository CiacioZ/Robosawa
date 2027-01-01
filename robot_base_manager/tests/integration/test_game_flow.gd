# test_game_flow.gd - Test di integrazione: partita reale sulla scena base_view
# Guida la vista principale tramite gli stessi handler dei pulsanti: tutorial,
# costruzione, personale, combattimento, Officina, collegamenti e sconfitta.
extends GutTest

const BaseViewScene := preload("res://scenes/base_view.tscn")

var _view: Control


## Qui si gioca con l'impianto elettrico vero: ogni stanza va collegata.
func before_all():
	Wiring.required = true


func after_all():
	Wiring.required = false


func _new_game(archetype: GameData.RobotArchetype, with_tutorial: bool = true, pilots: int = 0) -> void:
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.MONTAGNA,
		archetype, with_tutorial, pilots)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)


## Costruisce dal pulsante una stanza nel posto più economico accanto a quella
## selezionata, come farebbe il giocatore cliccando la sezione.
func _build(type: String) -> void:
	_view._build_room(type)
	var room_type: RoomData.RoomType = _view.BUILD_TYPES[type]
	if _view.section_view.placing_type == room_type:
		_view._place_room(room_type, BaseLayout.suggest_cell(room_type, _view._selected_room_id))
		_connect_rooms()


## Costruisce dal pulsante una stanza con l'angolo in alto a sinistra in cell.
func _place(type: String, cell: Vector2i) -> int:
	_view._build_room(type)
	_view._place_room(_view.BUILD_TYPES[type], cell)
	_connect_rooms()
	return _view._selected_room_id


## Il pulsante «Collega» del riquadro, per ogni stanza rimasta senza corrente.
func _connect_rooms() -> void:
	var selected: int = _view._selected_room_id
	for id in GameState.base_graph.nodes.keys() + [selected]:
		_view._selected_room_id = id
		_view._update_info_panel()
		if _view.connect_button.visible and not _view.connect_button.disabled:
			_view.connect_button.pressed.emit()
	_view._selected_room_id = selected
	_view._update_info_panel()


## Come se i primi scontri, che introducono una fase alla volta, fossero già passati:
## il prossimo si gioca con tutte le fasi (FightPlan).
func _skip_intro_fights() -> void:
	GameState.stats["victories"] = 3


## Trascina sulla mappa da una casella all'altra, con il mouse.
func _drag(map: SectionView, from: Vector2i, to: Vector2i, through: Array = []) -> void:
	for step in [[from, true]] + through + [[through[-1] if not through.is_empty() else to, false]]:
		if step is Vector2i:
			var move := InputEventMouseMotion.new()
			move.position = map.cell_rect(step).get_center()
			map._gui_input(move)
			continue
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = step[1]
		e.position = map.cell_rect(step[0]).get_center()
		map._gui_input(e)


## Allarme sulla regione della base, poi lancio come dal pulsante (il Robot parte
## solo durante un attacco, GDD §6.3).
func _launch() -> void:
	if not WorldManager.is_alarm():
		WorldManager.start_attack([GameState.home_region])
	_view._on_launch()


## Il giocatore approntà base e Robot dai pulsanti, come indicato dal tutorial.
func _setup_base_and_robot() -> void:
	_build("generator")
	_build("lab")
	_build("foundry")
	_build("generator")
	_build("hangar")
	var hangar_id: int = _view._selected_room_id
	for i in range(ceili(float(GameState.robot.get_crew_size()) / StaffManager.BEDS_PER_LEVEL)):
		_build("quarters")
	for i in range(GameState.robot.get_required_pilots()):
		_view._on_recruit("PILOTA")
	for s in GameState.staff:
		_view._on_assign_robot(s)
	# Stanza indispensabile della Tesi, come chiede il tutorial
	if GameData.THESIS_ROOMS.has(GameState.energy_type):
		_build(_view.BUILD_TYPES.find_key(GameData.THESIS_ROOMS[GameState.energy_type]))
	# Modulare Magnetico: Tecnici Hangar di lancio assegnati all'Hangar
	_view._selected_room_id = hangar_id
	for i in range(GameState.robot.get_required_support()):
		_view._on_assign_room(_view.staff_manager.recruit("TECNICO_HANGAR"))


## Gioca un combattimento con una tattica semplice; ritorna l'esito finale.
func _play_combat() -> String:
	var cm: CombatManager = _view.combat_manager
	_launch()
	if cm.current_phase != CombatManager.CombatPhase.SHOOTER:
		return "not_started"
	var guard := 0
	while cm.current_phase == CombatManager.CombatPhase.SHOOTER and guard < 300:
		cm.resolve_shooter_turn("attacca")
		guard += 1
	cm.finish_docking(CombatManager.auto_docking_result())
	var outcome := "defeat"
	while cm.current_phase == CombatManager.CombatPhase.ROBOT and guard < 600:
		var cmd := "maglio_perforante"
		if float(cm.boss["hp"]) / cm.boss["max_hp"] <= CombatManager.FINISHER_THRESHOLD \
				and CombatManager.can_afford_command("colpo_finale"):
			cmd = "colpo_finale"
		outcome = cm.resolve_robot_turn(cmd)["outcome"]
		guard += 1
	return outcome


func test_tutorial_guides_setup_for_every_archetype():
	for arch in GameData.RobotArchetype.values():
		_new_game(arch)
		var tm: TutorialManager = _view.tutorial_manager
		assert_true(GameState.base_graph.nodes.is_empty(), "Arch %d: base starts empty" % arch)
		assert_true(_view.tutorial_panel.visible, "Arch %d: tutorial panel shown" % arch)
		assert_string_contains(_view.tutorial_panel.why.text, "Leghe", "It starts from the resources")
		assert_true(_view.tutorial_panel.ok.visible, "Nothing to do but read")
		_view.tutorial_panel.ok.pressed.emit()
		assert_string_contains(_view.tutorial_label.text, "Generatore")
		assert_not_null(_view._guide_target(), "Something to point at")

		_setup_base_and_robot()
		for i in 3:
			assert_true(_view.tutorial_panel.ok.visible, "Arch %d: lesson %d" % [arch, i])
			_view.tutorial_panel.ok.pressed.emit()

		assert_true(tm.is_complete(), "Arch %d: tutorial completed by player actions" % arch)
		assert_false(_view.tutorial_panel.visible, "Arch %d: panel hidden when done" % arch)
		assert_eq(GameState.robot.assigned_pilots.size(), GameState.robot.get_required_pilots(),
			"Arch %d: robot crewed" % arch)
		for id in GameState.base_graph.nodes:
			assert_true(GameState.base_graph.is_connected_to_energy(id),
				"Arch %d: room %d connected to energy" % [arch, id])
		_view.free()


func test_layout_has_no_overlaps_in_crowded_game():
	# Caso peggiore: 5 piloti, tutorial visibile, molte stanze
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, true, 5)
	GameState.resources["leghe"] = 2000
	_setup_base_and_robot()
	for i in range(4):
		_build("workshop")
	# Stanze dal nome lungo, danneggiate (testo su più righe)
	for type in ["battery", "infirmary", "bar", "battery"]:
		_build(type)
		GameState.base_graph.nodes[_view._selected_room_id].level = 5
	_view._refresh_ui()
	_view.tutorial_panel.visible = true
	_view.tutorial_panel.show_guide("TUTORIAL 12 DI 13", TutorialManager.INSTRUCTIONS[TutorialManager.TutorialStep.DEFENSE],
		TutorialManager.explain(TutorialManager.TutorialStep.DEFENSE), "allarmi", true, "Salta tutorial")
	# Barra in alto nel caso peggiore: Scorie (Nucleare) e allarme di un dilemma con nomi lunghi
	WorldManager.start_attack(["medio_oriente", "nord_america"])
	_view._update_alarm()
	# La vista occupa la finestra del gioco (risoluzione di progetto), non quella di GUT
	_view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_view.position = Vector2.ZERO
	_view.size = Vector2(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	await wait_physics_frames(3)

	var screen: Rect2 = _view.get_global_rect()
	var hud_box: Control = _view.hud.get_node("HBox")
	assert_lte(hud_box.get_combined_minimum_size().x, _view.hud.size.x, "The top bar fits the window")
	assert_lte(_view.hud.size.x, screen.size.x, "The top bar is not wider than the window")
	assert_lte(_view.hud.size.y, 44.0, "At 1280×720 the top bar stays on one line")
	var toolbar: Control = _view.get_node("%Toolbar")
	var map_area: Control = _view.get_node("%MapArea")
	var stage: Control = _view.get_node("%MapStage")
	var rooms: Control = _view.get_node("%RoomScroll")
	for c in [toolbar, map_area]:
		assert_true(screen.encloses(c.get_global_rect()), "%s should fit the window: %s" % [c.name, c.get_global_rect()])
	assert_lte(toolbar.get_global_rect().end.y, map_area.get_global_rect().position.y, "Buttons above the map")
	assert_lte(_view.hud.get_global_rect().end.y, toolbar.get_global_rect().position.y, "Top bar above the buttons")
	# La mappa è protagonista: quasi tutta la larghezza, e al 100% si vedono tutti i piani
	assert_gte(rooms.size.x, screen.size.x - 20.0, "The map uses the whole width")
	_view.section_view.set_zoom(1.0)
	assert_gte(rooms.size.y, _view.section_view.grid_pixels().y, "All floors visible at 100%%")
	assert_lte(_view.tutorial_panel.get_global_rect().end.y, stage.get_global_rect().position.y,
		"Tutorial above the map, not over it")

	# L'attacco ha aperto da solo il pannello del Robot, dentro la mappa
	assert_true(_view.right_drawer.visible and _view.robot_panel.visible, "Robot panel opens during an attack")
	var launch: Control = _view.robot_panel.get_node("VBox/LaunchButton")
	assert_true(stage.get_global_rect().encloses(_view.right_drawer.get_global_rect()), "Drawer inside the map")
	assert_true(launch.is_visible_in_tree(), "Launch button shown")

	# Riquadro della stanza: in basso a sinistra, accanto al Personale aperto, entro la mappa
	_view.show_right_panel("")
	_view.show_staff_panel(true)
	_view._on_room_selected(_view._selected_room_id)
	await wait_physics_frames(3)
	var box: Control = _view.room_box
	assert_true(box.visible, "Room details shown")
	assert_true(stage.get_global_rect().encloses(box.get_global_rect()), "Room box inside the map: %s" % box.get_global_rect())
	assert_false(box.get_global_rect().intersects(_view.staff_panel.get_global_rect()), "Room box next to the staff list")
	assert_lte(box.size.y, stage.size.y * 0.8, "Room box leaves the map visible")

	# Un messaggio lungo resta dentro la finestra
	_view._show_error("Base e Robot pronti! Lancia il Robot quando vuoi. Buona fortuna, Professore. Messaggio lungo di prova.")
	await wait_physics_frames(2)
	assert_true(_view.status_box.visible)
	assert_true(screen.encloses(_view.status_box.get_global_rect()), "Status message should fit the window")


func test_board_panels_open_on_request():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 2000
	await wait_physics_frames(2)
	# All'inizio solo la mappa
	assert_false(_view.right_drawer.visible, "No side panel at the start")
	assert_false(_view.staff_panel.visible, "Staff list closed")
	assert_false(_view.room_box.visible, "No room selected")
	assert_false(_view.status_box.visible, "No message")
	# Costruisci, poi Rete: uno alla volta nel cassetto di destra
	_view.build_toggle.button_pressed = true
	assert_true(_view.right_drawer.visible and _view.get_node("%BuildPanel").visible)
	_view.power_toggle.button_pressed = true
	assert_false(_view.get_node("%BuildPanel").visible, "Only one panel at a time")
	assert_true(_view.get_node("%PowerPanel").visible)
	assert_false(_view.build_toggle.button_pressed)
	_view.power_toggle.button_pressed = false
	assert_false(_view.right_drawer.visible, "Pressing again closes it")
	# Scelta la stanza da costruire, il cassetto si chiude e si sceglie il posto sulla mappa
	_view.build_toggle.button_pressed = true
	_view._build_room("generator")
	assert_false(_view.right_drawer.visible, "Map free to place the room")
	_view._place_room(RoomData.RoomType.GENERATORE, BaseLayout.suggest_cell(RoomData.RoomType.GENERATORE, -1))
	assert_true(_view.room_box.visible, "The new room shows its details")
	assert_string_contains(_view.room_title.text, "Generatore")
	# Clic su una casella vuota: il riquadro si chiude
	_view.section_view.empty_clicked.emit()
	assert_false(_view.room_box.visible)
	assert_eq(_view._selected_room_id, -1)
	# «👥 Assegna» dal riquadro apre il Personale
	_view._on_room_selected(GameState.base_graph.nodes.keys()[0])
	_view.get_node("%AssignStaffButton").pressed.emit()
	assert_true(_view.staff_panel.visible and _view.staff_toggle.button_pressed)
	# Esc: prima il riquadro, poi i cassetti
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	_view._unhandled_key_input(esc)
	assert_false(_view.room_box.visible, "Esc closes the room box first")
	assert_true(_view.staff_panel.visible)
	_view._unhandled_key_input(esc)
	assert_false(_view.staff_panel.visible, "Then the panels")
	# Attacco: il Robot si apre da solo, col pulsante rosso; finito l'attacco si richiude
	WorldManager.start_attack([GameState.home_region])
	_view._update_alarm()
	assert_true(_view.robot_panel.visible and _view.right_drawer.visible, "Robot panel opens by itself")
	assert_string_contains(_view.robot_toggle.text, "ATTACCO")
	assert_eq(_view.robot_toggle.theme_type_variation, RobosawaTheme.PRIMARY_BUTTON, "Red button")
	GameState.attack = {}
	_view._update_alarm()
	assert_false(_view.right_drawer.visible, "And closes when the attack is over")
	assert_eq(_view.robot_toggle.text, "🤖 Robot · attacco tra 5:00", "And says how long there is to prepare")
	assert_eq(_view.robot_toggle.theme_type_variation, &"", "Back to a normal button")


func test_staff_list_leaves_the_map_free_and_picks_rooms():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 2000
	_view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_view.size = Vector2(1280, 720)
	_build("generator")
	_build("quarters")
	_build("lab")
	var lab: int = _view._selected_room_id
	_view.close_room_box()
	await wait_physics_frames(2)
	var scroll: ScrollContainer = _view.get_node("%RoomScroll")
	var section: SectionView = _view.section_view
	section.fit_to(scroll.size)
	# L'elenco aperto non copre la mappa: la sezione passa alla sua destra, tutta in vista
	_view.show_staff_panel(true)
	await wait_physics_frames(2)
	assert_gte(scroll.get_global_rect().position.x, _view.staff_panel.get_global_rect().end.x,
		"Map beside the staff list")
	assert_eq(section.zoom, section.fitted_zoom(scroll.size), "Whole base still in view")
	# Nessuna stanza selezionata: la stanza si sceglie sulla mappa
	var maint: StaffData = _view.staff_manager.recruit("MANUTENTORE_BASE")
	var button: Button = _view.staff_panel._entries[maint.id][1]
	assert_string_contains(button.text, "Scegli stanza")
	button.pressed.emit()
	assert_eq(_view._assigning, maint)
	assert_eq(section.assigning, maint)
	assert_eq(button.text, "✕ Annulla", "The same button cancels")
	var valid := -1
	var invalid := -1
	for id in section.assign_errors:
		if section.assign_errors[id] != "":
			invalid = id if invalid == -1 else invalid
		elif GameState.base_graph.nodes[id].type not in RoomData.CARE_ROOMS:
			valid = id if valid == -1 else valid
	assert_true(valid != -1 and invalid != -1, "Rooms where he can and can't go")
	assert_string_contains(section._get_tooltip(section.room_rect(GameState.base_graph.nodes[invalid]).get_center()),
		section.assign_errors[invalid], "Tooltip says why not")
	section.room_clicked.emit(invalid)
	assert_eq(_view._assigning, maint, "Wrong room: keep choosing")
	assert_eq(maint.assigned_room_id, -1)
	assert_string_contains(_view.error_label.text, section.assign_errors[invalid])
	section.room_clicked.emit(valid)
	assert_eq(maint.assigned_room_id, valid, "Assigned with a click on the room")
	assert_null(_view._assigning)
	assert_null(section.assigning)
	assert_false(_view.room_box.visible, "The room is not selected")
	assert_true(_view.staff_panel.visible, "The list stays open for the next one")
	# Clic destro, Esc o clic sul vuoto annullano
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	_view.staff_panel._entries[maint.id][1].pressed.emit()
	section._gui_input(right)
	assert_null(_view._assigning, "Right click cancels")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	_view.staff_panel._entries[maint.id][1].pressed.emit()
	_view._unhandled_key_input(esc)
	assert_null(_view._assigning, "Esc cancels")
	assert_true(_view.staff_panel.visible, "Esc cancels only the choice")
	_view.staff_panel._entries[maint.id][1].pressed.emit()
	section.empty_clicked.emit()
	assert_null(_view._assigning, "Empty click cancels")
	# Con una stanza selezionata il pulsante la nomina e ci manda subito
	var tech: StaffData = _view.staff_manager.recruit("TECNICO_LABORATORIO")
	_view._on_room_selected(lab)
	var tech_button: Button = _view.staff_panel._entries[tech.id][1]
	assert_eq(tech_button.text, "→ Laboratorio")
	tech_button.pressed.emit()
	assert_eq(tech.assigned_room_id, lab)
	# Chiuso l'elenco, la mappa torna larga
	_view.show_staff_panel(false)
	assert_eq(scroll.offset_left, 0.0)


func test_tutorial_start_shows_the_whole_base():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, true)
	_view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_view.size = Vector2(1280, 720)
	await wait_physics_frames(4)
	var scroll: ScrollContainer = _view.get_node("%RoomScroll")
	var section: SectionView = _view.section_view
	assert_gt(section.zoom, SectionView.MIN_ZOOM, "Not stuck at the smallest zoom")
	assert_eq(section.zoom, section.fitted_zoom(scroll.size), "Whole base in view with the tutorial open")
	# La finestra si rimpicciolisce: la base resta tutta in vista
	_view.size = Vector2(800, 500)
	await wait_physics_frames(4)
	assert_eq(section.zoom, section.fitted_zoom(scroll.size), "Zoom follows the window")
	# Uno zoom scelto dal giocatore non viene toccato
	section.set_zoom(1.5)
	_view.size = Vector2(1000, 600)
	await wait_physics_frames(4)
	assert_eq(section.zoom, 1.5, "The player's zoom is kept")


func test_research_panel_fits_the_window():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_view.size = Vector2(1280, 720)
	_view.hud.research_requested.emit()
	await wait_physics_frames(3)
	assert_true(_view.get_global_rect().encloses(_view.research_panel.get_global_rect()),
		"Research panel inside the window: %s" % _view.research_panel.get_global_rect())


func test_demolish_from_the_room_box():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 2000
	_build("generator")
	var generator: int = _view._selected_room_id
	assert_true(_view.demolish_button.disabled, "The last Generator stays")
	assert_string_contains(_view.demolish_button.tooltip_text, "ultimo Generatore")
	_build("lab")
	var lab: int = _view._selected_room_id
	var before: float = GameState.resources["leghe"]
	var refund: int = GameState.base_graph.nodes[lab].demolition_refund()
	_view.demolish_button.pressed.emit()
	assert_true(GameState.base_graph.nodes.has(lab), "Asks first")
	assert_string_contains(_view.demolish_confirm.dialog_text, "Laboratorio Lv1")
	_view.demolish_confirm.confirmed.emit()
	assert_false(GameState.base_graph.nodes.has(lab), "Demolished")
	assert_eq(GameState.resources["leghe"], before + refund)
	assert_false(_view.room_box.visible, "No room selected any more")
	assert_true(GameState.base_graph.nodes.has(generator))
	# Confermare quando la stanza non c'è più non rompe niente
	_view.demolish_confirm.confirmed.emit()
	assert_eq(GameState.resources["leghe"], before + refund, "No double refund")
	_view.demolish_confirm.hide()


func test_section_zoom():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	var section: SectionView = _view.section_view
	var full := section.grid_pixels()
	section.zoom_out()
	assert_lt(section.grid_pixels().x, full.x, "Zooming out shrinks the section")
	assert_eq(section.cell_at(section.cell_rect(Vector2i(5, 3)).get_center()), Vector2i(5, 3),
		"Clicks still hit the right cell")
	section.set_zoom(100.0)
	assert_eq(section.zoom, SectionView.MAX_ZOOM, "Zoom is clamped")
	# Tutta la base: la sezione entra nella vista
	_view.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_view.size = Vector2(1280, 720)
	await wait_physics_frames(2)
	var scroll: ScrollContainer = _view.get_node("%RoomScroll")
	section.fit_to(scroll.size)
	assert_lte(section.grid_pixels().x, scroll.size.x)
	assert_lte(section.grid_pixels().y, scroll.size.y)
	# La rotella ingrandisce attorno al puntatore
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(100, 100)
	var before := section.zoom
	section._gui_input(wheel)
	assert_gt(section.zoom, before)


func test_skipping_tutorial_hides_panel_without_changes():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA)
	var metal: int = GameState.resources["leghe"]
	_view.tutorial_panel.skip.pressed.emit()
	assert_false(_view.tutorial_panel.visible)
	assert_true(GameState.tutorial_completed)
	assert_eq(GameState.resources["leghe"], metal, "Skipping must not change resources")
	assert_true(GameState.base_graph.nodes.is_empty(), "Skipping must not build anything")


func test_new_game_without_tutorial_has_no_panel():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	assert_false(_view.tutorial_panel.visible)
	assert_true(_view.tutorial_manager.is_complete())


func test_combat_round_trip_through_ui():
	seed(42)
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_setup_base_and_robot()
	_skip_intro_fights()

	var outcome := _play_combat()
	await wait_physics_frames(2)

	assert_true(outcome == "victory" or outcome == "defeat", "Combat should end: %s" % outcome)
	assert_eq(_view.combat_manager.current_phase, CombatManager.CombatPhase.NONE)
	assert_null(_view._combat_view, "Combat overlay should be removed")
	var robot: RobotData = GameState.robot
	assert_between(robot.hp, int(robot.max_hp * RobotData.WRECK_RATIO), robot.max_hp, "Damage stays after combat")
	assert_false(_view.resource_manager.robot_away, "Back in the Hangar")
	if robot.is_damaged():
		assert_string_contains(_view.error_label.text, "Robot al %d%%" % int(robot.integrity() * 100))
		assert_string_contains(_view.robot_panel.stats_label.text, "Danneggiato")
	assert_eq(GameState.combat_count, 1 if outcome == "victory" else 0,
		"Enemy level advances only on victory")


func test_foundry_and_reconnect():
	_new_game(GameData.RobotArchetype.MODULARE_MAGNETICO, false)
	_build("generator")
	var gen_id: int = _view._selected_room_id
	_build("foundry")
	var workshop_id: int = _view._selected_room_id

	var metal: float = GameState.resources["leghe"]
	_view.resource_manager._produce_all_rooms()
	assert_gt(GameState.resources["leghe"], metal, "Foundry produces metal")

	# Fonderia Lv2 consuma 4 Energia: il Generatore Lv1 (2.5 con Atomica) non basta
	GameState.base_graph.nodes[workshop_id].level = 2
	GameState.resources["energia"] = 0
	metal = GameState.resources["leghe"]
	_view.resource_manager._produce_all_rooms()
	assert_eq(GameState.resources["leghe"], metal, "Foundry stops without enough energy")
	GameState.base_graph.nodes[workshop_id].level = 1

	# Un cavo distrutto si ripristina dal pulsante Ripristina collegamenti
	GameState.resources["energia"] = 50
	GameState.base_graph.remove_edge(gen_id, workshop_id, "cavo_energia")
	assert_false(GameState.base_graph.is_connected_to_energy(workshop_id))
	_view._on_room_selected(workshop_id)
	assert_false(_view.restore_button.disabled, "Something to restore")
	_view._on_restore_links()
	assert_true(GameState.base_graph.is_connected_to_energy(workshop_id), "Reconnected")
	assert_true(_view.restore_button.disabled, "Nothing left to restore")


func test_build_in_the_section_and_connect_floors():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 500
	# Il pulsante entra in modalità costruzione, la casella costruisce
	_view._build_room("generator")
	assert_eq(_view.section_view.placing_type, RoomData.RoomType.GENERATORE)
	assert_true(GameState.base_graph.nodes.is_empty(), "Nothing built before choosing the cell")
	_view._place_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	assert_eq(_view.section_view.placing_type, -1, "Placing mode ends")
	var gen: int = _view._selected_room_id
	assert_eq(GameState.base_graph.nodes[gen].position, Vector2i(0, 0))
	# Casella occupata: messaggio e niente costruzione
	_view._build_room("quarters")
	_view._place_room(RoomData.RoomType.ALLOGGI, Vector2i(1, 0))
	assert_eq(GameState.base_graph.nodes.size(), 1)
	assert_ne(_view.error_label.text, "")
	# Alloggi al piano sotto: isolati finché non si costruisce la scala
	_view._place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 1))
	var quarters: int = _view._selected_room_id
	assert_string_contains(_view.error_label.text, "isolata")
	_view.stairs_button.pressed.emit()
	assert_eq(_view.section_view.drawing, BaseGraph.SCALA)
	assert_true(_view.link_bar.visible, "The tools stay at hand")
	var map: SectionView = _view.section_view
	_drag(map, Vector2i(2, 0), Vector2i(2, 1))
	assert_true(gen in GameState.base_graph.get_neighbors(quarters, "corridoio"))
	assert_false(GameState.base_graph.is_connected_to_energy(quarters), "The stairs carry people, not power")
	assert_eq(map.drawing, BaseGraph.SCALA, "You can go on drawing")
	_view._link_tools[SectionView.REMOVE].pressed.emit()
	_drag(map, Vector2i(2, 0), Vector2i(2, 1))
	assert_true(GameState.base_graph.passages.is_empty(), "And take it away")
	assert_false(_view.build_toggle.visible, "The tools take the place of the panel buttons")
	_view._stop_building()
	assert_false(map.is_building() or _view.link_bar.visible)
	assert_true(_view.build_toggle.visible)
	assert_true(_view.elevator_button.disabled, "Elevators need the tech")


func test_power_view_draw_connect_and_switch():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 500
	_view._place_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	_view._place_room(RoomData.RoomType.ALLOGGI, Vector2i(3, 0))
	var quarters: RoomData = GameState.base_graph.nodes[_view._selected_room_id]
	assert_false(quarters.powered)
	assert_true(_view.connect_button.visible, "The way out is in the room box")
	assert_string_contains(_view.error_label.text, "Collega")
	_view.connect_button.pressed.emit()
	assert_true(quarters.powered)
	assert_false(_view.connect_button.visible, "Nothing left to connect")
	# La vista dell'impianto, col tasto E
	var key := InputEventKey.new()
	key.keycode = KEY_E
	key.pressed = true
	_view._unhandled_key_input(key)
	var map: SectionView = _view.section_view
	assert_true(map.electric and _view.power_board.bar.visible)
	assert_false(_view.build_toggle.visible)
	# Una linea a gomito dal Generatore al piano sotto, seguendo il puntatore
	_view._place_room(RoomData.RoomType.BAR, Vector2i(5, 1))
	var bar: RoomData = GameState.base_graph.nodes[_view._selected_room_id]
	_view.show_power_view(true)
	_view.power_board.tools[Wiring.CANALINA].pressed.emit()
	assert_eq(map.drawing, Wiring.CANALINA)
	_drag(map, Vector2i(1, 0), Vector2i(1, 1), [Vector2i(1, 1), Vector2i(7, 1), Vector2i(5, 1)])
	assert_eq(GameState.base_graph.wires.size(), 2 + 5, "Going back shortens the line")
	assert_true(bar.powered)
	# Una scatola in mezzo, e si spegne il ramo dal suo riquadro
	_view.power_board.tools[SectionView.BOX].pressed.emit()
	_drag(map, Vector2i(3, 1), Vector2i(3, 1))
	assert_true(GameState.base_graph.boxes.has(Vector2i(3, 1)))
	_view.power_board.tools[SectionView.BOX].pressed.emit()
	assert_eq(map.drawing, "", "Pressed again, the tool goes back")
	_drag(map, Vector2i(3, 1), Vector2i(3, 1))
	assert_true(_view.power_board.box_panel.visible)
	assert_string_contains(_view.power_board._text.text, "Bar")
	_view.power_board._switch.pressed.emit()
	assert_false(bar.powered)
	assert_true(quarters.powered)
	assert_string_contains(_view.power_board._text.text, "Bar", "It still says what would come back on")
	_view.power_board._switch.pressed.emit()
	assert_true(bar.powered)
	# I suggerimenti dicono quanti kW passano e chi li chiede
	map.power_report = _view._last_grid_report
	map.refresh()
	assert_string_contains(map._electric_tooltip(Vector2i(3, 1)), "accesa")
	assert_string_contains(map._electric_tooltip(Vector2i(2, 1)), "2 kW su 15")
	assert_string_contains(map._electric_tooltip(Vector2i(5, 1)), "chiede 2 kW · accesa")
	assert_string_contains(map._electric_tooltip(Vector2i(0, 0)), "dà 3 kW su")
	assert_string_contains(map._electric_tooltip(Vector2i(9, 5)), "Roccia")
	# Togliere, e un allarme riporta alla vista normale
	_view.power_board.use(SectionView.REMOVE_WIRE)
	_drag(map, Vector2i(3, 1), Vector2i(3, 1))
	assert_false(GameState.base_graph.boxes.has(Vector2i(3, 1)))
	WorldManager.start_attack([GameState.home_region])
	_view._update_alarm()
	assert_false(map.electric or _view.power_board.bar.visible)
	assert_true(_view.build_toggle.visible)


func test_defeat_damages_base_and_gives_salvage():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_setup_base_and_robot()
	GameState.combat_count = 2
	var cm: CombatManager = _view.combat_manager
	cm.current_phase = CombatManager.CombatPhase.ROBOT
	cm.boss = { "level": 3 }
	var metal: float = GameState.resources["leghe"]

	cm._end_combat(false)

	assert_eq(GameState.combat_count, 2, "Defeat does not raise enemy level")
	assert_eq(float(GameState.resources["leghe"]), metal + CombatManager.SALVAGE_BASE + CombatManager.SALVAGE_PER_LEVEL * 3,
		"Salvage metal after defeat")
	var damaged := false
	for id in GameState.base_graph.nodes:
		if GameState.base_graph.nodes[id].hp < GameState.base_graph.nodes[id].max_hp:
			damaged = true
	assert_true(damaged, "Enemy should damage a room after defeat")


# --- Salvataggio automatico ---

const TEST_SAVE_PATH := "user://test_ui_savegame.json"


## Indirizza la vista su un file di prova, per non toccare il salvataggio vero.
func _use_test_save(clear: bool = true) -> void:
	_view.save_path = TEST_SAVE_PATH
	if clear and FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)


func after_each():
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)


func test_save_and_load_resume_game_mid_tutorial():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA)
	_use_test_save()
	_build("generator")
	_build("lab")
	GameState.resources["energia"] = 12.5
	var rooms := GameState.base_graph.nodes.size()
	var metal = GameState.resources["leghe"]

	assert_true(_view.save_game(), "Autosave writes the file")
	assert_true(FileAccess.file_exists(TEST_SAVE_PATH))
	assert_eq(_view.hud.saved_label.modulate.a, 1.0, "«Salvato» shows up for a moment")

	# Altra partita nel frattempo, poi si carica il salvataggio
	_view.free()
	_new_game(GameData.RobotArchetype.MODULARE_MAGNETICO, false)
	_use_test_save(false)
	assert_true(_view.load_saved_game(), "Load succeeds")
	_view.free()
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)

	assert_eq(GameState.robot_archetype, GameData.RobotArchetype.SQUADRA_COMBINATA)
	assert_eq(GameState.base_graph.nodes.size(), rooms, "Rooms restored")
	assert_eq(GameState.resources["leghe"], metal, "Metal restored")
	assert_eq(GameState.resources["energia"], 12.5, "Fractional resources kept")
	assert_true(_view.tutorial_panel.visible, "Tutorial resumes after load")
	assert_string_contains(_view.tutorial_label.text, "Fonderia", "Tutorial asks for the missing room")

	# La partita caricata prosegue normalmente fino al combattimento
	_build("hangar")
	_build("foundry")
	_build("generator")
	for i in range(2):
		_build("quarters")
	for i in range(3):
		_view._on_recruit("PILOTA")
	for s in GameState.staff:
		_view._on_assign_robot(s)
	_build("waste")   # Nucleare: il tutorial chiede il Deposito Scorie
	for i in 3:
		_view.tutorial_panel.ok.pressed.emit()
	assert_true(_view.tutorial_manager.is_complete(), "Tutorial completes after load")
	var outcome := _play_combat()
	assert_true(outcome == "victory" or outcome == "defeat", "Combat after load: %s" % outcome)


func test_saved_right_before_launch_and_never_during_combat():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	_setup_base_and_robot()
	_launch()
	assert_not_null(_view._combat_view, "Combat started")
	assert_true(FileAccess.file_exists(TEST_SAVE_PATH), "Saved right before the launch")
	var before := FileAccess.get_file_as_string(TEST_SAVE_PATH)
	assert_false(_view.save_game(), "Never saves during combat")
	assert_eq(FileAccess.get_file_as_string(TEST_SAVE_PATH), before)
	assert_false(_view.load_saved_game(), "Cannot load during combat")


func test_failed_load_keeps_current_game():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	_build("generator")

	assert_false(_view.load_saved_game(), "No save file")
	assert_eq(_view.error_label.text, "Nessuna partita salvata")

	var file := FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	file.store_string("{corrotto")
	file.close()
	assert_false(_view.load_saved_game(), "Corrupted save")
	assert_string_contains(_view.error_label.text, "danneggiato")
	assert_eq(GameState.base_graph.nodes.size(), 1, "Current game untouched")


func test_diverbi_ids_stay_integers_after_load():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	GameState.diverbi = [{ "staff_a_id": 3, "staff_b_id": -1, "cause": "test", "remaining_cycles": 2 }]
	assert_true(_view.save_game())
	assert_true(_view.load_saved_game())
	assert_typeof(GameState.diverbi[0]["staff_a_id"], TYPE_INT)
	assert_typeof(GameState.diverbi[0]["remaining_cycles"], TYPE_INT)
	assert_typeof(GameState.diverbi[0]["cause"], TYPE_STRING)


func test_autosave_after_events_and_as_time_passes():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	assert_false(FileAccess.file_exists(TEST_SAVE_PATH))
	_build("generator")
	assert_true(_view._autosave_dirty, "Building marks the game as changed")
	await wait_seconds(_view.AUTOSAVE_CHECK_SECONDS + 0.5)
	assert_true(FileAccess.file_exists(TEST_SAVE_PATH), "Saved by itself shortly after")
	assert_false(_view._autosave_dirty)
	for i in range(_view.AUTOSAVE_EVERY_CYCLES):
		_view._autosave_dirty = false
		_view._on_work_cycle()
	assert_true(_view._autosave_dirty, "Time passing asks for a save too")


func test_new_game_is_saved_at_once():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	GameState.save_slot = TEST_SAVE_PATH
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	assert_true(FileAccess.file_exists(TEST_SAVE_PATH), "A new game shows up among the saves right away")
	assert_eq(SaveManager.read_summary(TEST_SAVE_PATH)["professor"], "Test")


func test_menu_button_saves_and_returns_to_menu():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	_build("generator")
	var target := [""]
	_view.scene_changer = func(scene): target[0] = scene
	_view.hud.menu_button.pressed.emit()
	assert_true(FileAccess.file_exists(TEST_SAVE_PATH), "Saved before leaving")
	assert_eq(target[0], _view.MENU_SCENE, "Back to the main menu")


func test_menu_and_quit_during_combat():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	_setup_base_and_robot()
	_launch()
	var target := [""]
	_view.scene_changer = func(scene): target[0] = scene
	_view.return_to_menu()
	assert_eq(target[0], "", "No menu in the middle of a fight")
	assert_string_contains(_view.error_label.text, "combattimento")
	_view.request_quit()
	assert_true(_view.quit_confirm.visible, "Closing the window asks first")
	assert_string_contains(_view.quit_confirm.dialog_text, "prima del lancio")
	_view.quit_confirm.hide()


func test_finished_game_deletes_its_save():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	assert_true(_view.save_game())
	_view._game_over("Prova")
	assert_false(FileAccess.file_exists(TEST_SAVE_PATH), "A finished game cannot be continued")
	assert_false(_view.save_game(), "No more saves after the end")
	var target := [""]
	_view.scene_changer = func(scene): target[0] = scene
	_view._on_game_over_confirmed()
	assert_eq(target[0], _view.MENU_SCENE)
	assert_false(get_tree().paused)


# --- Regole del GDD nella partita ---

func test_mutiny_ends_game():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.sanita = SanityManager.UNPAID_SALARY_LOSS
	GameState.unpaid_staff = [1, 2, 3]
	_view._on_payroll(false)
	assert_eq(GameState.sanita, 0)
	assert_true(_view.game_over_dialog.visible, "Game over shown on mutiny")
	assert_true(get_tree().paused, "Game paused on game over")
	get_tree().paused = false
	_view.game_over_dialog.hide()


func test_modulare_needs_launch_crew_to_launch():
	_new_game(GameData.RobotArchetype.MODULARE_MAGNETICO, false)
	_build("generator")
	_build("lab")
	_build("hangar")
	for i in range(2):
		_build("quarters")
	_view._on_recruit("PILOTA")
	_view._on_assign_robot(GameState.staff[0])
	_launch()
	assert_null(_view._combat_view, "No launch without technicians")
	assert_string_contains(_view.error_label.text, "Tecnici Hangar")


func test_save_keeps_gdd_fields_and_rejects_old_saves():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false, 4)
	_use_test_save()
	GameState.sanita = 42
	GameState.resources["fondi"] = 77
	assert_true(_view.save_game())
	GameState.sanita = 1
	GameState.robot.pilot_slots = 0
	assert_true(_view.load_saved_game())
	assert_eq(GameState.sanita, 42)
	assert_eq(GameState.resources["fondi"], 77)
	assert_eq(GameState.robot.get_required_pilots(), 4, "Team size restored")

	# Un salvataggio senza versione è del formato precedente
	var data: Dictionary = _view.save_manager.serialize_state()
	data.erase("version")
	var file := FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	assert_false(_view.load_saved_game())
	assert_eq(_view.error_label.text, SaveManager.OLD_VERSION_MESSAGE)


func test_montagna_reduces_damage_to_base():
	for base in [GameData.BaseType.MONTAGNA, GameData.BaseType.GEOFRONT]:
		GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, base,
			GameData.RobotArchetype.SQUADRA_COMBINATA, false)
		_view = BaseViewScene.instantiate()
		add_child_autofree(_view)
		_build("generator")
		_view._on_combat_ended(false, { "repair_cost": 30, "leghe": 0 })
		var room: RoomData = GameState.base_graph.nodes.values()[0]
		assert_eq(room.max_hp - room.hp, int(30 * GameData.base_damage_multiplier(base)),
			"Biome %d damage" % base)
		_view.free()


# --- Rete energetica nella partita ---

func test_dark_hangar_blocks_launch_until_priority():
	# Nucleare: Generatore Lv1 = 15 kW. Laboratorio 3 + Alloggi 1 + Officine 8 + Hangar 5 = 17 kW
	# Stanze affiancate al piano 0: Hangar — Officina — Officina — Laboratorio — Alloggi — Generatore,
	# più altri Alloggi al piano sotto il primo
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources["leghe"] = 2000
	var hangar_id := _place("hangar", Vector2i(0, 0))   # in fondo alla catena: la stanza più periferica
	_place("workshop", Vector2i(2, 0))
	_place("workshop", Vector2i(5, 0))
	_place("lab", Vector2i(8, 0))
	_place("quarters", Vector2i(11, 0))
	_place("quarters", Vector2i(11, 1))
	_place("generator", Vector2i(13, 0))
	for i in range(3):
		_view._on_recruit("PILOTA")
	for s in GameState.staff:
		_view._on_assign_robot(s)
	_view._refresh_ui()
	var hangar: RoomData = GameState.base_graph.nodes[hangar_id]
	assert_false(hangar.powered, "Overloaded grid leaves the far Hangar dark")
	assert_string_contains(_view._power_status(hangar.id), "⚫")

	_launch()
	assert_null(_view._combat_view, "No launch with the Hangar dark")
	assert_string_contains(_view.error_label.text, "Hangar")

	_view.hangar_priority_check.button_pressed = true
	assert_true(hangar.powered, "Priority keeps the Hangar powered")
	_launch()
	assert_not_null(_view._combat_view, "Launch works again")


func test_dark_quarters_cost_sanity():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_build("generator")
	var gen_id: int = _view._selected_room_id
	_build("quarters")
	var quarters_id: int = _view._selected_room_id
	GameState.sanita = 50
	_view.base_manager.set_room_active(gen_id, false)
	_view._on_power_cycle()
	assert_false(GameState.base_graph.nodes[quarters_id].powered)
	assert_eq(GameState.sanita, 50 - SanityManager.DARK_QUARTERS_LOSS, "Dark quarters cost Sanità")


func test_grid_settings_survive_save():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	_build("generator")
	_build("lab")
	var lab_id: int = _view._selected_room_id
	_view.damage_manager.apply_damage_to_room(lab_id, 30, "terremoto")
	GameState.hangar_priority = true
	assert_true(_view.save_game())
	GameState.hangar_priority = false
	assert_true(_view.load_saved_game())
	var lab: RoomData = GameState.base_graph.nodes[lab_id]
	assert_eq(lab.damage_by.get("terremoto"), 30, "It still knows what hit it")
	assert_true(GameState.hangar_priority, "Hangar priority restored")


# --- Scramble Time al lancio ---

func test_launch_applies_scramble_zone():
	# Hangar — Alloggi — Generatore al piano 0; Laboratorio in fondo, con un corridoio di 4 caselle
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 2000
	_place("hangar", Vector2i(0, 0))
	_place("quarters", Vector2i(2, 0))
	var gen_id := _place("generator", Vector2i(4, 0))
	var lab_id := _place("lab", Vector2i(10, 0))
	_view._on_line_drawn(BaseGraph.CORRIDOIO, Vector2i(6, 0), Vector2i(9, 0))
	assert_true(gen_id in GameState.base_graph.get_neighbors(lab_id, "corridoio"), "Corridor built")
	_view._on_recruit("PILOTA")
	var pilot: StaffData = GameState.staff[0]
	_view._on_assign_robot(pilot)

	# Dagli Alloggi, accanto all'Hangar: 14 s, Zona Verde
	assert_string_contains(_view.robot_panel.pilots_label.text, "Verde")
	_launch()
	assert_string_contains(_view.combat_manager.scramble_message, "iniziativa")
	_play_until_end()
	pilot.trauma = 0   # il primo scontro non deve far scattare la conferma per il PTSD

	# Il Pilota lavora in Laboratorio: 5 + 8 (corridoio) + 4 + 4 + 10 = 31 s, Zona Gialla.
	# Attacco in un'altra regione: nell'attesa è la città a subire danni, non la base
	_play_until_end()
	pilot.trauma = 0
	_view._selected_room_id = lab_id
	_view._on_assign_room(pilot)
	assert_true(pilot.assigned_to_robot, "Still in the crew")
	var away: String = WorldData.REGIONS.keys().filter(func(r): return r != GameState.home_region)[0]
	var panic: int = GameState.regions[away]["panic"]
	var hp_before := _total_room_hp()
	# Il primo scontro è casuale e a volte lascia il Robot senza rifornimento: qui conta solo lo Scramble
	GameState.resources["energia"] = 1000
	WorldManager.start_attack([away])
	_launch()
	assert_string_contains(_view.combat_manager.scramble_message, "subisce danni")
	assert_eq(GameState.regions[away]["panic"], panic + WorldManager.LATE_PANIC, "The city pays for the delay")
	assert_eq(_total_room_hp(), hp_before, "Away from home the base is safe")


func test_yellow_scramble_at_home_hits_the_base():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 2000
	_setup_base_and_robot()
	# Pilota lontano: Laboratorio al piano 3, dall'Hangar ci si arriva dalla scala nella colonna 12:
	# 4 (Laboratorio) + 8 (un piano) + 3 (Hangar) + 10 in cabina = 25 s, più un corridoio lungo
	var hangar := _place("hangar", Vector2i(10, 0))
	_place("generator", Vector2i(12, 0))
	_view._on_line_drawn(BaseGraph.SCALA, Vector2i(12, 2), Vector2i(12, 5))
	_view._on_line_drawn(BaseGraph.CORRIDOIO, Vector2i(11, 5), Vector2i(12, 5))
	var lab := _place("lab", Vector2i(8, 5))
	assert_true(lab in GameState.base_graph.get_neighbors(hangar, "corridoio"), "Stairs built")
	_view._selected_room_id = lab
	_view._on_assign_room(GameState.staff[0])
	# Lancia dall'Hangar appena costruito: spegne quelli del tutorial
	for room in GameState.base_graph.nodes.values():
		if room.type == RoomData.RoomType.HANGAR and room.id != hangar:
			_view.base_manager.set_room_active(room.id, false)
	var hp_before := _total_room_hp()
	_launch()
	assert_string_contains(_view.combat_manager.scramble_message, "colpisce")
	assert_lt(_total_room_hp(), hp_before, "Yellow zone at home: the base is hit during the scramble")


func _total_room_hp() -> int:
	var total := 0
	for room in GameState.base_graph.nodes.values():
		total += room.hp
	return total


## Chiude il combattimento in corso con la stessa tattica di _play_combat.
func test_combat_phases_wait_for_instructions():
	var saved_path: String = UiSettings.settings_path
	var saved_hidden: Array = UiSettings._hidden_briefings.duplicate()
	UiSettings.settings_path = "user://settings_test.cfg"
	UiSettings._hidden_briefings = []
	UiSettings.briefings_in_headless = true
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 2000
	GameState.resources["energia"] = 1000
	_setup_base_and_robot()
	_skip_intro_fights()
	_launch()
	var cm: CombatManager = _view.combat_manager
	assert_eq(cm.current_phase, CombatManager.CombatPhase.SHOOTER)
	var view = _view._combat_view
	assert_true(view.briefing.is_open(), "Instructions before the Sortie")
	assert_not_null(view.find_child("HelpButton", true, false), "Help button in the Sortie")
	var t := cm.sortie_time
	await wait_process_frames(5)
	assert_eq(cm.sortie_time, t, "The Sortie waits for the player")
	view.briefing.start()
	await wait_process_frames(5)
	assert_gt(cm.sortie_time, t, "Then it starts")

	var guard := 0
	while cm.current_phase == CombatManager.CombatPhase.SHOOTER and guard < 300:
		cm.resolve_shooter_turn("attacca")
		guard += 1
	await wait_process_frames(2)
	view = _view._combat_view
	assert_eq(cm.current_phase, CombatManager.CombatPhase.DOCKING)
	assert_true(view.briefing.is_open(), "Instructions before the docking")
	var docking_time: float = view.game.time
	await wait_process_frames(5)
	assert_eq(view.game.time, docking_time, "The docking waits")
	view.briefing.start()
	view._auto()
	await wait_process_frames(2)
	view = _view._combat_view
	assert_eq(cm.current_phase, CombatManager.CombatPhase.ROBOT)
	assert_true(view.briefing.is_open(), "Instructions before the Boss")
	var stage: int = view.duel.stage
	var exchange: int = view.duel.exchange
	await wait_process_frames(30)
	assert_eq([view.duel.stage, view.duel.exchange], [stage, exchange], "The Boss waits")
	view.briefing.start()

	UiSettings.settings_path = saved_path
	UiSettings._hidden_briefings = saved_hidden
	UiSettings.briefings_in_headless = false
	if FileAccess.file_exists("user://settings_test.cfg"):
		DirAccess.remove_absolute("user://settings_test.cfg")


func _play_until_end() -> void:
	var cm: CombatManager = _view.combat_manager
	var guard := 0
	while cm.current_phase == CombatManager.CombatPhase.SHOOTER and guard < 300:
		cm.resolve_shooter_turn("attacca")
		guard += 1
	cm.finish_docking(CombatManager.auto_docking_result())
	while cm.current_phase == CombatManager.CombatPhase.ROBOT and guard < 600:
		var finisher: bool = float(cm.boss["hp"]) / cm.boss["max_hp"] <= CombatManager.FINISHER_THRESHOLD \
			and CombatManager.can_afford_command("colpo_finale")
		cm.resolve_robot_turn("colpo_finale" if finisher else "maglio_perforante")
		guard += 1
	await wait_physics_frames(1)


# --- Stati del personale nella partita ---

func test_injured_pilot_blocks_launch_and_heals_in_infirmary():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 2000
	_setup_base_and_robot()
	_build("infirmary")
	var infirmary_id: int = _view._selected_room_id
	var pilot: StaffData = GameState.staff[0]
	pilot.salute = 20
	_launch()
	assert_null(_view._combat_view, "Injured pilot: no launch")
	assert_string_contains(_view.error_label.text, pilot.name)

	_view._on_assign_room(pilot)
	assert_eq(pilot.assigned_room_id, infirmary_id)
	for i in range(3):
		_view._on_payroll(true)
	assert_eq(pilot.salute, 20 + 3 * WellbeingManager.INFIRMARY_HEALING, "Heals in the infirmary")
	assert_true(pilot.assigned_to_robot, "Still in the crew while healing")


func test_staff_states_survive_save():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	_build("quarters")
	_view._on_recruit("PILOTA")
	var s: StaffData = GameState.staff[0]
	s.salute = 42
	s.stanchezza = 17
	s.stress = 63
	assert_true(_view.save_game())
	assert_true(_view.load_saved_game())
	var loaded: StaffData = GameState.staff[0]
	assert_eq([loaded.salute, loaded.stanchezza, loaded.stress], [42, 17, 63])


# --- Fotonica: giorno/notte e Accumulatori ---

func test_fotonica_clock_and_batteries_survive_save():
	GameState.start_new_game("Test", GameData.EnergyType.FOTONICA, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	_use_test_save()
	assert_string_contains(_view.hud.clock_label.text, "☀ 06:00")
	assert_string_contains(_view.hud.clock_label.tooltip_text, "luce solare")
	_build("generator")
	_build("battery")
	var bat_id: int = _view._selected_room_id
	_view._on_power_cycle()
	assert_gt(GameState.base_graph.nodes[bat_id].battery_charge, 0.0, "Charged by day")
	assert_string_contains(_view.grid_label.text, "Accumulatori")

	GameState.day_cycle = GameData.DAY_CYCLES + 3
	var charge: float = GameState.base_graph.nodes[bat_id].battery_charge
	assert_true(_view.save_game())
	GameState.day_cycle = 0
	assert_true(_view.load_saved_game())
	assert_eq(GameState.day_cycle, GameData.DAY_CYCLES + 3)
	assert_almost_eq(GameState.base_graph.nodes[bat_id].battery_charge, charge, 0.001)


func test_clock_for_the_other_theses():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	assert_true(_view.hud.clock_label.visible, "Everybody works by the clock")
	assert_false("luce solare" in _view.hud.clock_label.tooltip_text)
	GameState.day_cycle = 14
	GameState.resources_changed.emit()
	assert_string_contains(_view.hud.clock_label.text, "🌙 20:00")


# --- Nucleare: Scorie nella partita ---

func test_nuclear_waste_in_game():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	assert_true(_view.waste_label.visible, "Waste panel shown with Nucleare")
	assert_true(_view.hud.scorie_label.visible)
	_build("generator")
	GameState.scorie = 30
	_view._on_power_cycle()
	assert_eq(GameState.scorie, 31, "Generator Lv1 adds 1 per cycle")

	# Radiazioni: il pannello del personale mostra la Salute aggiornata
	_build("quarters")
	_view._on_recruit("PILOTA")
	GameState.scorie = NuclearManager.RADIATION_THRESHOLD
	_view._on_power_cycle()
	await wait_process_frames(1)
	assert_eq(_view.staff_panel.staff_list.get_child_count(), 0, "Closed: nothing to draw")
	_view.show_staff_panel(true)
	var entry_text := ""
	for label in _view.staff_panel.find_children("*", "Label", true, false):
		entry_text += label.text
	assert_string_contains(entry_text, "Salute %d" % (100 - NuclearManager.RADIATION_INJURY))
	GameState.scorie = 31
	assert_string_contains(_view.waste_label.text, "+1 per ciclo")

	_view.dispose_button.pressed.emit()
	assert_eq(GameState.scorie, 31 - NuclearManager.EMERGENCY_BATCH)

	_build("waste")
	assert_string_contains(_view.waste_label.text, "-1 per ciclo", "Deposit outpaces the generator")

	assert_true(_view.save_game())
	GameState.scorie = 0
	assert_true(_view.load_saved_game())
	assert_eq(GameState.scorie, 31 - NuclearManager.EMERGENCY_BATCH, "Waste survives save")


func test_waste_hidden_for_other_theses():
	GameState.start_new_game("Test", GameData.EnergyType.FOTONICA, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	assert_false(_view.waste_label.visible)
	assert_false(_view.hud.scorie_label.visible)
	assert_false(_view.get_node("%BuildPanel/Grid/BuildWaste").visible)


# --- Magnetica nella partita ---

func test_magnetica_in_game():
	GameState.start_new_game("Test", GameData.EnergyType.MAGNETICA, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	_use_test_save()
	_build("generator")
	var a: int = _view._selected_room_id
	_build("generator")
	var b: int = _view._selected_room_id
	assert_true(_view.polarity_button.visible, "Flip button on generators")
	assert_string_contains(_view.info_label.text, "1 coppia N–S")
	_build("lab")
	assert_string_contains(_view.info_label.text, "Interferenza", "Lab next to a generator")

	# Tempesta in arrivo e salvataggio di poli e tempesta
	_view._on_magnetic_cycle({ "warning": MagneticManager.STORM_WARNING, "flipped": "" })
	assert_string_contains(_view.error_label.text, "Tempesta")
	GameState.storm_countdown = 2
	_view._selected_room_id = b
	_view._on_flip_polarity()
	assert_true(_view.save_game())
	GameState.storm_countdown = -1
	assert_true(_view.load_saved_game())
	assert_eq(GameState.storm_countdown, 2)
	assert_eq(GameState.base_graph.nodes[b].polarity, GameState.base_graph.nodes[a].polarity, "Flipped pole saved")
	assert_eq(GameState.base_graph.nodes[b].polarity_cooldown, MagneticManager.FLIP_DOWNTIME)


func test_polarity_button_hidden_for_other_theses():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_build("generator")
	assert_false(_view.polarity_button.visible)


# --- Xeno-Biologia nella partita ---

func test_xeno_in_game():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	_use_test_save()
	assert_true(_view.hud.biomass_label.visible)
	assert_true(_view.get_node("%BuildPanel/Grid/BuildGreenhouse").visible)
	_build("generator")
	_build("greenhouse")
	var serra: int = _view._selected_room_id
	_view._on_power_cycle()
	assert_eq(GameState.biomassa, XenoManager.STARTING_BIOMASS + 3 - 1, "Grow 3, eat 1")
	assert_string_contains(_view.grid_label.text, "Biomassa")

	# Infestazione: messaggio, simbolo sulla stanza, disinfestazione a pagamento
	_view._on_xeno_cycle({ "produced": 0, "consumed": 0, "starving": [], "infested": ["Serra (ID %d)" % serra], "cleaned": [] })
	assert_string_contains(_view.error_label.text, "INFESTAZIONE")
	GameState.base_graph.nodes[serra].infested = true
	_view._selected_room_id = serra
	_view._refresh_ui()
	assert_true(_view.pest_control_button.visible)
	assert_string_contains(_view.info_label.text, "INFESTATA", "Infestation shown on the greenhouse card")
	assert_string_contains(_view.info_label.text, "FERMA: infestata")
	assert_true(_view.save_game())
	assert_true(_view.load_saved_game())
	assert_true(GameState.base_graph.nodes[serra].infested, "Infestation saved")
	assert_eq(GameState.biomassa, XenoManager.STARTING_BIOMASS + 2, "Biomass saved")
	_view._on_pest_control()
	assert_false(GameState.base_graph.nodes[serra].infested)


# --- Psicotronica nella partita ---

func test_psychic_in_game():
	GameState.start_new_game("Test", GameData.EnergyType.PSICOTRONICA, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	_use_test_save()
	_setup_base_and_robot()
	assert_true(GameState.base_graph.nodes.values().any(func(r): return r.type == RoomData.RoomType.BAR),
		"The Bar is the thesis room")
	assert_string_contains(_view.grid_label.text, "Relax")
	var pilot: StaffData = GameState.staff[0]
	pilot.stress = PsychicManager.MADNESS_STRESS
	_view._on_power_cycle()
	assert_true(pilot.mad)
	assert_string_contains(_view.error_label.text, "FOLLIA")
	_launch()
	assert_null(_view._combat_view, "Mad pilot cannot launch")
	assert_string_contains(_view.error_label.text, "folle")
	assert_true(_view.save_game())
	assert_true(_view.load_saved_game())
	assert_true(GameState.staff[0].mad, "Madness saved")


# --- Regressioni: HUD e manager collegati nella scena reale ---

func test_hud_shows_resources_for_every_thesis():
	for thesis in GameData.EnergyType.values():
		GameState.start_new_game("Test", thesis, GameData.BaseType.MONTAGNA,
			GameData.RobotArchetype.SQUADRA_COMBINATA, false)
		_view = BaseViewScene.instantiate()
		add_child_autofree(_view)
		assert_eq(_view.hud.energia_label.text, "⚡ %d" % GameState.resources["energia"], "Thesis %d: energy shown" % thesis)
		assert_eq(_view.hud.leghe_label.text, "⚙️ %d" % GameState.resources["leghe"], "Thesis %d: alloys shown" % thesis)
		assert_eq(_view.hud.fondi_label.text, "💰 %d" % GameState.resources["fondi"], "Thesis %d: funds shown" % thesis)
		assert_eq(_view.hud.dati_label.text, "💾 %d" % GameState.resources["dati"], "Thesis %d: data shown" % thesis)
		_view.free()


func test_meltdown_and_sabotage_damage_rooms_in_game():
	# Meltdown: il NuclearManager della scena deve avere il DamageManager
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_build("generator")
	var gen: int = _view._selected_room_id
	GameState.scorie = NuclearManager.MELTDOWN_THRESHOLD
	_view.nuclear_manager.on_cycle(0.0)
	assert_eq(GameState.base_graph.nodes[gen].hp, 100 - NuclearManager.MELTDOWN_DAMAGE, "Meltdown damages the generator")
	_view.free()

	# Sabotaggio: il PsychicManager della scena deve avere il DamageManager
	GameState.start_new_game("Test", GameData.EnergyType.PSICOTRONICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	_build("quarters")
	_build("lab")
	var lab: int = _view._selected_room_id
	_view._on_recruit("PILOTA")
	_view._on_assign_room(GameState.staff[0])
	GameState.staff[0].stress = PsychicManager.MADNESS_STRESS
	_view.psychic_manager.on_cycle([0.0])
	# Almeno il danno del sabotaggio (la propagazione ai vicini può rimbalzarne un po' indietro)
	assert_true(GameState.base_graph.nodes[lab].hp <= 100 - PsychicManager.SABOTAGE_DAMAGE, "Sabotage damages the room")


# --- Quantistica nella partita ---

func test_quantum_in_game():
	GameState.start_new_game("Test", GameData.EnergyType.QUANTISTICA, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	_use_test_save()
	assert_true(_view.get_node("%BuildPanel/Grid/BuildStabilizer").visible)
	_build("generator")
	_build("stabilizer")
	assert_string_contains(_view.grid_label.text, "Anomalie: 4%")
	assert_string_contains(_view.grid_label.text, "Energia 60%–140%")
	_view._on_quantum_cycle({ "anomaly": QuantumManager.Anomaly.GRAVITA, "text": "gravità invertita per 15 s" })
	assert_string_contains(_view.error_label.text, "ANOMALIA")
	GameState.gravity_cycles = 2
	assert_true(_view.save_game())
	GameState.gravity_cycles = 0
	assert_true(_view.load_saved_game())
	assert_eq(GameState.gravity_cycles, 2, "Gravity saved")


# --- Pericoli dei Biomi nella partita ---

func test_space_station_decompression_in_game():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.STAZIONE_SPAZIALE,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	_use_test_save()
	_build("quarters")
	_build("lab")
	var lab: int = _view._selected_room_id
	_view._on_recruit("PILOTA")
	var pilot: StaffData = GameState.staff[0]
	_view._on_assign_room(pilot)
	GameState.base_graph.nodes[lab].hp = 40
	_view._refresh_ui()
	assert_string_contains(_view.info_label.text, "Rischio decompressione")
	# Un colpo la porta sotto un quarto: decompressione immediata al refresh
	GameState.base_graph.nodes[lab].hp = 10
	GameState.room_changed.emit()
	assert_false(pilot in GameState.staff, "The pilot died in the breach")
	assert_string_contains(_view.error_label.text, "DECOMPRESSIONE")
	assert_true(_view.save_game())
	assert_true(_view.load_saved_game())
	assert_true(GameState.base_graph.nodes[lab].breached, "Breach saved")


func test_flood_in_game():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.SOTTOMARINO,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	_build("lab")
	var lab: int = _view._selected_room_id
	GameState.base_graph.nodes[lab].hp = 30
	GameState.room_changed.emit()
	assert_true(GameState.base_graph.nodes[lab].flooded)
	await wait_process_frames(1)
	assert_eq(_view.section_view.signs.size(), GameState.base_graph.nodes.size(), "Signs for every room")
	assert_has(_view.section_view.signs[lab], "acqua", "The flooded room says so")
	assert_string_contains(_view.info_label.text, "Produzione: ferma")
	assert_string_contains(_view.error_label.text, "ALLAGAMENTO")
	assert_true(_view.pump_button.visible)
	_view._on_pump()
	assert_false(GameState.base_graph.nodes[lab].flooded)


# --- Eventi tra il personale nella partita ---

func test_staff_event_pauses_and_resolves():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_use_test_save()
	_build("quarters")
	_view._on_recruit("PILOTA")
	var s: StaffData = GameState.staff[0]
	s.stress = 90
	var event: Dictionary = _view.staff_events_manager.possible_events().filter(
		func(e): return e["type"] == StaffEventsManager.EventType.PANICO)[0]
	_view.show_staff_event(event)
	assert_true(_view.event_panel.visible)
	assert_true(get_tree().paused, "The game waits for a decision")
	assert_eq(_view.event_choices.get_child_count(), 3)
	_view._on_staff_event_choice(event, StaffEventsManager.Choice.EMPATICO)
	assert_false(get_tree().paused)
	assert_false(_view.event_panel.visible)
	assert_string_contains(_view.error_label.text, s.name)
	assert_eq(s.stress, 90 - StaffEventsManager.PANIC_REST_STRESS)

	s.lealta = 12
	s.salary_bonus = 1
	assert_true(_view.save_game())
	assert_true(_view.load_saved_game())
	assert_eq(GameState.staff[0].lealta, 12, "Loyalty saved")
	assert_eq(GameState.staff[0].salary_bonus, 1, "Raise saved")


# --- Traumi nella partita ---

func test_traumatized_launch_needs_confirmation():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 2000
	_setup_base_and_robot()
	_use_test_save()
	var pilot: StaffData = GameState.staff[0]
	pilot.trauma = 70
	assert_true(_view.save_game())
	assert_true(_view.load_saved_game())
	assert_eq(GameState.staff[0].trauma, 70, "Trauma saved")
	_view.free()
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	pilot = GameState.staff[0]
	_launch()
	assert_null(_view._combat_view, "Waits for confirmation")
	assert_true(_view.trauma_confirm.visible)
	assert_string_contains(_view.trauma_confirm.dialog_text, pilot.name)
	_view.trauma_confirm.hide()
	var loyalty := pilot.lealta
	_view._on_trauma_launch_confirmed()
	assert_not_null(_view._combat_view, "Launched after confirming")
	assert_eq(pilot.lealta, loyalty - TraumaManager.LAUNCH_LOYALTY)


# --- Ricerca nella partita ---

func test_research_in_game():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources["dati"] = 100
	_build("generator")
	_build("lab")
	var cm: CombatManager = _view.combat_manager
	cm.boss = { "level": 2 }
	_view._on_combat_ended(true, { "leghe": 0, "dati": 0, "fondi": 0 })
	assert_eq(GameState.scraps.size(), StoryData.FIGHT_WEIGHT, "Victory leaves scraps")
	assert_string_contains(_view.error_label.text, "rottame")

	_view.hud.research_button.pressed.emit()
	assert_true(_view.research_overlay.visible)
	var branch: int = GameState.scraps[0]["type"]
	var tech_id: String = TechData.branch_techs(branch)[0]
	_view.research_panel.research_started.emit(tech_id)
	assert_true(ResearchManager.is_in_progress(tech_id))
	assert_string_contains(_view.grid_label.text, TechData.TECHS[tech_id]["name"])
	for i in range(TechData.get_cycles(tech_id)):
		_view._on_payroll(true)
	assert_true(ResearchManager.has(tech_id))
	assert_string_contains(_view.error_label.text, "sbloccata")


# --- Tubi pneumatici nella partita ---

func test_tube_button_links_two_rooms():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources["leghe"] = 2000
	var hangar := _place("hangar", Vector2i(0, 0))
	var bar := _place("bar", Vector2i(6, 2))
	_view._on_room_selected(hangar)
	assert_true(_view.tube_button.disabled, "Locked until researched")
	_view.research_manager.unlock(BaseLayout.TUBE_TECH)
	assert_false(_view.tube_button.disabled)
	_view.tube_button.button_pressed = true
	_view._on_room_selected(bar)
	assert_string_contains(_view.error_label.text, "Tubo pneumatico costruito")
	assert_true(BaseLayout.has_tube(hangar))
	assert_string_contains(_view.info_label.text, "1 tubo pneumatico")
	assert_true(_view.tube_button.disabled, "One mouth per room")
	assert_false(_view.tube_button.button_pressed)


# --- Nemici nella partita ---

func test_intelligence_report_and_nemesis_aftermath():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.energy_type = GameData.EnergyType.XENOBIOLOGIA
	GameState.next_enemy = { "family": "sciame", "name": "Sciame", "nemesis": true, "ability": "sciame", "level": 1 }
	GameState.resources["leghe"] = 2000
	GameState.staff_changed.emit()
	assert_string_contains(_view.robot_panel.pilots_label.text, "sconosciuto (serve un Radar)", "No Radar, no report")
	_build("generator")
	_build("radar")
	assert_eq(EnemyManager.radar_level(), 1, "Radar powered by the Generator next to it")
	assert_string_contains(_view.robot_panel.pilots_label.text, "(Sciame) Lv1 (NEMESI)")
	assert_string_contains(_view.info_label.text, "Radar")
	_view.combat_manager.encounter = GameState.next_enemy.duplicate()
	_view.combat_manager.boss = { "level": 1 }
	_view._on_combat_ended(true, { "leghe": 0, "dati": 0, "fondi": 0 })
	assert_true(GameState.base_graph.nodes.values().any(func(r): return r.infested), "The swarm laid eggs")
	assert_string_contains(_view.error_label.text, "uova")


# --- Mappa del mondo nella partita ---

func test_launch_needs_an_alarm_and_dilemma_asks_which_city():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources["leghe"] = 2000
	_setup_base_and_robot()
	_view._on_launch()
	assert_null(_view._combat_view, "No alarm, no launch")
	assert_string_contains(_view.error_label.text, "allarme")

	var ids: Array = WorldData.REGIONS.keys()
	WorldManager.start_attack([ids[0], ids[1]])
	_view._on_launch()
	assert_true(_view.city_choice.is_open() and get_tree().paused, "Two cities: choose one, with no hurry")
	assert_null(_view._combat_view)
	_view.city_choice.wait.pressed.emit()
	assert_false(_view.city_choice.is_open() or get_tree().paused, "Not yet")
	assert_eq(WorldManager.defending(), "")
	_view._on_launch()
	var enemy := EnemyManager.encounter_at(ids[1])
	assert_ne(enemy["family"], EnemyManager.encounter_at(ids[0])["family"], "Each city has its own monster")
	_view.city_choice.buttons[1].pressed.emit()
	assert_not_null(_view._combat_view, "Launched to defend the chosen city")
	assert_false(_view.city_choice.is_open() or get_tree().paused)
	assert_eq(WorldManager.defending(), ids[1])
	assert_eq(_view.combat_manager.encounter["family"], enemy["family"], "And this is the monster that was there")
	assert_string_contains(_view.hud.alert_label.text, WorldManager.region_name(ids[0]))


func test_with_the_ally_both_cities_are_defended():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_setup_base_and_robot()
	GameState.story["act"] = 3
	GameState.story["rival"] = "ally"
	GameState.story["countdown"] = 6
	var ids: Array = WorldData.REGIONS.keys()
	WorldManager.start_attack([ids[0], ids[1]])
	_view._on_launch()
	assert_string_contains(_view.city_choice.note.text, StoryManager.black_robot())
	assert_string_contains(_view.city_choice.note.text, "%d%%" % StoryData.RISK_START)
	_view.city_choice.buttons[0].pressed.emit()
	assert_not_null(_view._combat_view)
	assert_eq(GameState.attack["ally"], ids[1], "The other one is his")
	assert_eq(WorldManager.defending(), ids[0])


func test_the_robot_panel_sends_the_ally():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_setup_base_and_robot()
	var panel = _view.robot_panel
	GameState.story["act"] = 3
	GameState.story["rival"] = "ally"
	GameState.story["countdown"] = 6
	GameState.staff_changed.emit()
	assert_false(panel.ally_button.visible, "No alarm")
	assert_gt(panel.launch_button.get_index(), panel.stats_label.get_index())
	assert_string_contains(panel.pilots_label.text, "tradisca")
	var ids: Array = WorldData.REGIONS.keys()
	WorldManager.start_attack([ids[0], ids[1]])
	assert_true(panel.ally_button.visible)
	assert_lt(panel.launch_button.get_index(), panel.stats_label.get_index(), "In an alarm the buttons go on top")
	assert_between(panel.ally_button.get_index(), panel.launch_button.get_index() + 1, panel.stats_label.get_index() - 1)
	# Due città: gliene si affida una, l'altra resta a noi e non si chiede più niente
	panel.ally_button.pressed.emit()
	assert_true(_view.story_overlay.visible)
	assert_eq(_view.story_choices.get_child_count(), 3)
	_view.story_choices.get_child(1).pressed.emit()
	assert_eq(GameState.attack["ally"], ids[1])
	assert_false(panel.ally_button.visible)
	assert_string_contains(panel.pilots_label.text, "difende " + WorldManager.region_name(ids[1]))
	assert_string_contains(_view.hud.alert_label.text, WorldManager.region_name(ids[0]))
	assert_does_not_have(_view.hud.alert_label.text.split(" "), WorldManager.region_name(ids[1]), "That one is no longer ours")
	_view._on_launch()
	assert_false(_view.city_choice.is_open())
	assert_eq(WorldManager.defending(), ids[0])


func test_an_attack_left_to_the_ally():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_setup_base_and_robot()
	GameState.story["act"] = 3
	GameState.story["rival"] = "ally"
	WorldManager.start_attack([GameState.home_region])
	_view._on_send_ally()
	await wait_process_frames(1)
	var last: Button = _view.story_choices.get_child(_view.story_choices.get_child_count() - 1)
	assert_eq(last.text, "Annulla")
	last.pressed.emit()
	assert_true(WorldManager.is_alarm(), "Nothing happens")
	_view._on_send_ally()
	await wait_process_frames(1)
	_view.story_choices.get_child(0).pressed.emit()
	assert_false(WorldManager.is_alarm())
	assert_null(_view._combat_view)
	assert_string_contains(_view.error_label.text, StoryManager.black_robot())


func test_map_panel_and_funding_cut():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view.hud.map_button.pressed.emit()
	assert_true(_view.map_overlay.visible)
	assert_eq(WorldMapView.region_ids().size(), WorldData.REGIONS.size(), "Every region is on the world map")
	assert_string_contains(_view.map_panel.card_title.text,
		WorldManager.region_name(GameState.home_region), "The home region's card by default")
	for id in GameState.regions:
		WorldManager.modify_panic(id, 100)
	_view._on_world_cycle(_view.world_manager.on_cycle(false))
	assert_true(_view.game_over_dialog.visible)
	assert_string_contains(_view.game_over_dialog.dialog_text, "TAGLIO FONDI")
	get_tree().paused = false
	_view.game_over_dialog.hide()


# --- Trama nella partita ---

func test_story_scenes_pause_and_resume():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view.show_story("Titolo", "Testo")
	assert_true(_view.story_overlay.visible)
	assert_true(get_tree().paused)
	_view.story_choices.get_child(0).pressed.emit()
	assert_false(_view.story_overlay.visible)
	assert_false(get_tree().paused)


func test_rival_choice_on_launch():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources["leghe"] = 2000
	_setup_base_and_robot()
	GameState.combat_count = StoryData.ACT1_VICTORIES
	StoryManager.on_combat_ended(true)
	WorldManager.start_attack([GameState.home_region])
	GameState.attack["rival"] = true
	_view._on_launch()
	assert_true(_view.story_overlay.visible, "Asks what to do with the Black Robot")
	assert_null(_view._combat_view)
	_view.story_choices.get_child(0).pressed.emit()   # lascia fare al Rivale
	assert_false(WorldManager.is_alarm())
	assert_eq(GameState.story["glory"], StoryData.GLORY_LET)


func test_final_assault_and_victory_screen():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources["leghe"] = 2000
	_setup_base_and_robot()
	GameState.story["act"] = 3
	GameState.project.merge({ "blocks": FinalProject.BLOCKS, "core": FinalProject.FITTED, "charge": FinalProject.CHARGE }, true)
	_view._on_launch()
	assert_true(_view.assault_panel.is_open(), "What we leave with, before deciding")
	assert_true(get_tree().paused)
	_view.assault_panel.wait.pressed.emit()
	assert_false(_view.assault_panel.is_open() or get_tree().paused or WorldManager.is_alarm(), "Not yet: nothing has happened")
	_view._on_launch()
	_view.assault_panel.launch.pressed.emit()
	assert_not_null(_view._combat_view, "Final assault launched without an alarm")
	assert_eq(StoryManager.fight(), StoryManager.Fight.FINAL)
	_view.combat_manager.current_phase = CombatManager.CombatPhase.ROBOT
	_view.combat_manager._end_combat(true)
	await wait_process_frames(2)
	assert_true(_view.story_overlay.visible, "Ending scene")
	_view.story_choices.get_child(0).pressed.emit()
	assert_true(_view.game_over_dialog.visible)
	assert_string_contains(_view.game_over_dialog.dialog_text, "VITTORIA")
	assert_string_contains(_view.game_over_dialog.dialog_text, "Vittorie: 1")
	get_tree().paused = false
	_view.game_over_dialog.hide()


## Il varco si apre prima di noi: lo si racconta, si vede con che cosa si parte, e non si può rinunciare.
func test_the_emperor_comes_when_the_time_is_up():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources["leghe"] = 2000
	_setup_base_and_robot()
	GameState.story.merge({ "act": 3, "rival": "arrested", "countdown": 1 }, true)
	GameState.attack_timer = 1
	_view._on_world_cycle(_view.world_manager.on_cycle(false))
	await wait_process_frames(2)
	assert_true(GameState.attack.get("final", false))
	assert_eq(_view.story_title.text, StoryManager.scene("gate_open_alone")["title"])
	assert_string_contains(_view.story_text.text, "non può sparare")
	_view.story_choices.get_child(0).pressed.emit()
	_view._on_launch()
	assert_true(_view.assault_panel.is_open())
	assert_false(FinalAssault.we_go())
	_view.assault_panel.wait.pressed.emit()
	assert_true(WorldManager.is_alarm(), "He does not go away")
	_view._on_launch()
	_view.assault_panel.launch.pressed.emit()
	assert_not_null(_view._combat_view)
	assert_false(_view.combat_manager.beyond, "On our side of the gate")
	assert_true(_view.combat_manager.machine.is_empty())


## Una partita salvata un attimo prima di partire: si decide di nuovo, senza allarmi.
func test_a_game_saved_before_the_assault_lets_choose_again():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.story.merge({ "act": 3, "rival": "arrested", "countdown": 4 }, true)
	WorldManager.start_attack([GameState.home_region])
	GameState.attack["final"] = true
	var again: Control = BaseViewScene.instantiate()
	add_child_autofree(again)
	assert_false(WorldManager.is_alarm())
	GameState.story["countdown"] = 0
	WorldManager.start_attack([GameState.home_region])
	GameState.attack["final"] = true
	again = BaseViewScene.instantiate()
	add_child_autofree(again)
	assert_true(WorldManager.is_alarm(), "The Emperor waits for nobody")


## Il Cantiere nella partita: scheda in «Costruisci», pulsante ☄, riquadro, scene e carica.
func test_the_machine_in_the_game():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 3000, "leghe": 5000, "fondi": 3000, "dati": 3000 }
	_setup_base_and_robot()
	var card: Button = _view.get_node("%BuildPanel/Grid/BuildSite")
	assert_false(card.visible, "Not in the first act")
	GameState.story["act"] = 2
	_view._refresh_ui()
	assert_true(card.visible and card.disabled, "In the second act it says to keep a place")
	GameState.story.merge({ "act": 3, "countdown": StoryData.ACT3_ATTACKS }, true)
	_view._refresh_ui()
	assert_false(card.disabled)
	assert_true(_view.get_node("%ProjectButton").visible)
	_view._open_project()
	assert_eq(_view.right_panel, "build", "No site yet: straight to building it")
	var cell := BaseLayout.suggest_cell(FinalProject.SITE_TYPE)
	_view._place_room(FinalProject.SITE_TYPE, cell)
	var site := FinalProject.site()
	assert_not_null(site)
	_view._refresh_ui()
	assert_false(card.visible, "One is enough")
	_view._open_project()
	assert_eq(_view._selected_room_id, site.id)
	assert_true(_view.project_box.visible)
	# Il riquadro non copre la macchina, e non finisce sotto ai pannelli di destra
	_view.show_right_panel("")
	_view._box_on_right = true
	_view._place_room_box()
	assert_gt(_view.room_box.offset_left, _view.get_node("%MapStage").size.x / 2.0 - 8.0)
	assert_lte(_view.status_box.offset_right + _view.get_node("%MapStage").size.x / 2.0, _view.room_box.offset_left)
	_view.show_right_panel("robot")
	assert_eq(_view.room_box.offset_left, 8.0)
	_view.show_right_panel("")
	assert_false(_view.project_box.charge_button.visible)
	# Finito il corpo si scopre chi ha il nucleo
	GameState.project.merge({ "blocks": FinalProject.BLOCKS - 1, "stock": 1 }, true)
	for event in FinalProject.on_cycle(FinalProject.MOUNT_WORK):
		_view._on_project_moved(event)
	await wait_process_frames(2)
	assert_true(_view.story_overlay.visible)
	assert_string_contains(_view.story_text.text, FinalProject.general_name())
	_view.story_choices.get_child(0).pressed.emit()
	WorldManager.start_attack([GameState.home_region])
	StoryManager.on_alarm()
	_view._on_launch()
	assert_eq(StoryManager.fight(), StoryManager.Fight.GENERAL)
	assert_not_null(_view._combat_view)
	_view.combat_manager.current_phase = CombatManager.CombatPhase.ROBOT
	_view.combat_manager._end_combat(true)
	await wait_process_frames(2)
	assert_eq(GameState.project["core"], FinalProject.WON)
	assert_true(_view.story_overlay.visible, "The core is ours")
	_view.story_choices.get_child(0).pressed.emit()
	# La carica
	GameState.project["core"] = FinalProject.FITTED
	_view.project_box.refresh(_view._last_grid_report)
	assert_true(_view.project_box.charge_button.visible)
	_view._on_charge(true)
	assert_true(GameState.project["charging"])
	_view.project_box.refresh(_view._last_grid_report)
	assert_string_contains(_view.project_box.charge_button.text, "Ferma")
	_view._on_charge(false)
	assert_false(GameState.project["charging"])


func test_story_scenes_wait_for_the_end_of_the_fight():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_setup_base_and_robot()
	GameState.story["act"] = 3
	FinalProject.find_general()
	_launch()
	assert_not_null(_view._combat_view)
	_view._tell("engine_done")
	await wait_process_frames(2)
	assert_false(_view.story_overlay.visible, "Not in the middle of a fight")
	_view.combat_manager.current_phase = CombatManager.CombatPhase.ROBOT
	_view.combat_manager._end_combat(true)
	await wait_process_frames(2)
	_view._tell_waiting()
	assert_true(_view.story_overlay.visible)
	_view.story_choices.get_child(0).pressed.emit()


func test_new_game_plus_keeps_techs():
	_new_game(GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.techs.append("corazza")
	GameState.ng_plus_techs = GameState.techs.duplicate()
	var setup = load("res://scenes/setup_screen.tscn").instantiate()
	add_child_autofree(setup)
	setup.name_input.text = "Rossi"
	setup.archetype_option.select(GameData.RobotArchetype.TITANO_SOLITARIO)
	setup.start_game()
	assert_true(ResearchManager.has("corazza"), "Tech carried over")
	assert_eq(GameState.robot.max_hp, 130 + 25, "Effects applied to the new robot")
	assert_true(GameState.ng_plus_techs.is_empty(), "Used once")
	assert_true(GameState.story["intro_pending"], "Intro scene for games started from the menu")


# --- Ritmo degli scontri e resoconto (2026-12-26) ---

func test_first_fight_is_only_the_sortie_and_common_ones_are_quick():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_setup_base_and_robot()
	_launch()
	var cm: CombatManager = _view.combat_manager
	assert_false(cm.plan.boss, "First fight: no Boss yet")
	assert_false(_view._combat_view._is_quick())
	var guard := 0
	while cm.current_phase == CombatManager.CombatPhase.SHOOTER and guard < 300:
		cm.resolve_shooter_turn("attacca")
		guard += 1
	assert_eq(cm.current_phase, CombatManager.CombatPhase.NONE, "Won with the Sortie alone")
	await wait_process_frames(2)
	GameState.stats["victories"] = 6
	GameState.next_enemy["nemesis"] = false
	GameState.robot.hp = GameState.robot.max_hp
	GameState.resources["energia"] = 1000
	_launch()
	assert_true(cm.plan.quick, "A common enemy after the first fights")
	assert_true(_view._combat_view.order_card.is_open(), "One order")


## La Sortita chiude la sua scena sopra la fase dopo, che intanto aspetta.
func test_next_phase_waits_for_the_end_of_the_sortie():
	UiSettings.farewells_in_headless = true
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_setup_base_and_robot()
	_skip_intro_fights()
	_launch()
	var cm: CombatManager = _view.combat_manager
	var sortie = _view._combat_view
	var guard := 0
	while cm.current_phase == CombatManager.CombatPhase.SHOOTER and guard < 300:
		cm.resolve_shooter_turn("attacca")
		guard += 1
	assert_ne(cm.current_phase, CombatManager.CombatPhase.SHOOTER)
	var next = _view._combat_view
	assert_ne(next, sortie)
	assert_gt(sortie.get_index(), next.get_index(), "The last explosions stay on top")
	assert_false(next.can_process(), "The next phase waits")
	var e := InputEventKey.new()
	e.keycode = KEY_SPACE
	e.pressed = true
	sortie._unhandled_key_input(e)
	assert_true(next.can_process(), "Space goes on")
	await wait_process_frames(2)
	assert_false(is_instance_valid(sortie))
	UiSettings.farewells_in_headless = false


func test_fight_report_pauses_then_the_game_goes_on():
	UiSettings.reports_in_headless = true
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_setup_base_and_robot()
	_launch()
	var cm: CombatManager = _view.combat_manager
	var guard := 0
	while cm.current_phase == CombatManager.CombatPhase.SHOOTER and guard < 300:
		cm.resolve_shooter_turn("attacca")
		guard += 1
	var report: FightReport = _view.fight_report
	assert_true(report.is_open(), "Rewards and damage in one card")
	assert_true(get_tree().paused)
	assert_eq(report._title.text, "VITTORIA!")
	assert_string_contains(report._lines.get_child(0).text, "Leghe")
	assert_not_null(_view._closing_view, "The battlefield stays behind the card")
	report.close()
	assert_false(get_tree().paused)
	assert_null(_view._closing_view)
	UiSettings.reports_in_headless = false


func test_robot_damage_and_injuries_are_both_reported():
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_setup_base_and_robot()
	GameState.robot.hp = int(GameState.robot.max_hp * 0.5)
	GameState.staff.filter(func(s): return s.role == StaffData.Role.PILOTA)[0].salute = 1
	_view.combat_manager.boss = { "level": 2 }
	_view._on_combat_ended(true, { "leghe": 0, "dati": 0, "fondi": 0 })
	assert_string_contains(_view.error_label.text, "Robot al 50%")
	assert_string_contains(_view.error_label.text, "Piloti feriti")


func test_story_scene_waits_for_the_fight_report():
	UiSettings.reports_in_headless = true
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_setup_base_and_robot()
	GameState.combat_count = StoryData.ACT1_VICTORIES - 1
	_launch()
	_view.combat_manager._end_combat(true)
	await wait_process_frames(2)
	assert_eq(GameState.story["act"], 2)
	assert_true(_view.fight_report.is_open())
	assert_false(_view.story_overlay.visible, "First the report")
	_view.fight_report.close()
	assert_true(_view.story_overlay.visible, "Then Act II begins")
	_view.story_choices.get_child(0).pressed.emit()
	assert_false(get_tree().paused)
	UiSettings.reports_in_headless = false


# --- Incursioni ---

## Un Laboratorio, un corridoio che finisce nella roccia, e la partita pronta per un'incursione.
func _raid_base() -> int:
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_view.raid_manager.set_process(false)
	var lab := _place("lab", Vector2i(0, 0))
	_view._start_drawing(BaseGraph.CORRIDOIO)
	_drag(_view.section_view, Vector2i(3, 0), Vector2i(12, 0))
	return lab


func test_defenses_are_built_from_the_map():
	_raid_base()
	_view.turret_button.pressed.emit()
	assert_eq(_view.section_view.drawing, Defenses.TURRET)
	_drag(_view.section_view, Vector2i(6, 0), Vector2i(6, 0))
	assert_eq(GameState.base_graph.defenses[Vector2i(6, 0)]["kind"], Defenses.TURRET)
	assert_string_contains(_view.error_label.text, "buio", "No generator: it warns that the corridor is dark")
	_view.door_button.pressed.emit()
	_drag(_view.section_view, Vector2i(6, 0), Vector2i(6, 0))
	assert_eq(GameState.base_graph.defenses.size(), 1, "One per cell")
	_drag(_view.section_view, Vector2i(5, 0), Vector2i(5, 0))
	assert_true(GameState.base_graph.is_sealed(Vector2i(5, 0)))
	_view.remove_link_button.pressed.emit()
	_drag(_view.section_view, Vector2i(5, 0), Vector2i(6, 0))
	assert_true(GameState.base_graph.defenses.is_empty())
	assert_true(GameState.base_graph.is_open(Vector2i(5, 0)), "The corridor stays")
	await wait_physics_frames(2)


func test_a_raid_from_the_warning_to_the_report():
	var lab := _raid_base()
	_view.raid_manager.start(1, "furto", lab)
	assert_true(_view.story_overlay.visible, "The first time it is explained")
	_view.story_choices.get_child(0).pressed.emit()
	assert_false(get_tree().paused)
	_view.raid_panel.refresh()
	assert_true(_view.raid_panel.visible)
	assert_string_contains(_view.raid_panel._title.text, "%d s" % RaidManager.WARNING)
	assert_string_contains(_view.raid_panel._text.text, "Radar", "Without a Radar nobody knows what they want")
	assert_eq(_view.section_view.raid_routes[0][0], Vector2i(12, 0))
	GameState.raid["queue"] = ["incursore"]
	GameState.raid["left"] = 0.0
	for i in 30:
		_view.raid_manager.step(0.1)
	_view.raid_panel.refresh()
	assert_string_contains(_view.raid_panel._title.text, "1")
	await wait_physics_frames(4)      # un giro di disegno con l'intruso sulla mappa
	assert_eq(_view.section_view._raider_boxes.size(), 1)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = _view.section_view._raider_boxes[0][0].get_center()
	_view.section_view._gui_input(click)
	assert_eq(GameState.raid["focus"], 1, "Clicked: guards aim at him first")
	_view._start_drawing(BaseGraph.CORRIDOIO)
	_drag(_view.section_view, Vector2i(13, 0), Vector2i(13, 0))
	assert_eq(_view.error_label.text, RaidManager.NO_WORKS)
	_view.raid_manager.hurt_unit(GameState.raid["units"][0], 999.0)
	for i in 5:
		_view.raid_manager.step(0.1)
	assert_string_contains(GameState.event_log[-1]["text"], "respinta")
	_view.raid_panel.refresh()
	assert_false(_view.raid_panel.visible)
	await wait_physics_frames(2)


func test_the_pause_stops_the_raiders():
	var lab := _raid_base()
	UiSettings.advice = false
	_view.raid_manager.set_process(true)
	_view.raid_manager.start(1, "furto", lab)
	UiSettings.advice = true
	assert_false(_view.story_overlay.visible)
	_view.set_time_paused(true)
	var left: float = GameState.raid["left"]
	await wait_physics_frames(20)
	assert_eq(GameState.raid["left"], left)
	_view.set_time_paused(false)
	await wait_physics_frames(20)
	assert_lt(GameState.raid["left"], left)


func test_guards_leave_the_guardhouse_on_patrol():
	_raid_base()
	_view.patrol_manager.set_process(false)
	_place("quarters", Vector2i(0, 1))
	_place("generator", Vector2i(3, 1))
	_view._stop_building()
	var house := _place("guardhouse", Vector2i(13, 0))
	assert_ne(house, -1)
	var guard: StaffData = _view.staff_manager.recruit("ADDETTO_SICUREZZA")
	assert_true(_view.staff_manager.assign_to_room(guard, house))
	GameState.base_graph.nodes[house].powered = true
	for i in 100:
		_view.patrol_manager.step(0.1)
	assert_true(GameState.patrols.has(guard.id))
	await wait_physics_frames(4)      # un giro di disegno con la ronda sulla mappa
	var hits: Array = _view.section_view._people_hits.filter(func(h): return guard.name in h[1])
	assert_eq(hits.size(), 1, "Drawn once, in the corridor")
	assert_string_contains(hits[0][1], "ronda")
	_view._on_room_selected(house)
	assert_string_contains(_view.info_label.text, "Di ronda: 1")
	_view.patrol_manager.set_process(true)
	_view.set_time_paused(true)
	var actor: Dictionary = GameState.patrols[guard.id].duplicate(true)
	await wait_physics_frames(10)
	assert_eq(var_to_str(GameState.patrols[guard.id]), var_to_str(actor), "Paused: nobody moves")
	_view.set_time_paused(false)


func test_every_raid_sound_exists():
	_raid_base()
	for who in _view.RAID_SOUNDS:
		assert_false(Audio.variants(_view.RAID_SOUNDS[who]).is_empty(), who)
	await wait_physics_frames(1)


func test_the_siege_is_told_and_drawn():
	_raid_base()
	_view.base_manager.build_line(BaseGraph.SCALA, Vector2i(4, 0), Vector2i(4, 2))
	GameState.stats["raids"] = 3
	GameState.story["act"] = 3
	GameState.story["rival"] = "arrested"
	assert_ne(_view.base_manager.place_room(FinalProject.SITE_TYPE, Vector2i(5, 1)), -1)
	GameState.project["blocks"] = 3
	_view.raid_manager.start(1, "macchina")
	await wait_process_frames(2)
	assert_eq(_view.story_title.text, StoryManager.scene("machine_raid")["title"])
	_view.story_choices.get_child(0).pressed.emit()
	GameState.raid = {}
	GameState.project.merge({ "blocks": FinalProject.BLOCKS, "core": FinalProject.FITTED, "charge": 10, "charging": true }, true)
	assert_true(_view.raid_manager.start_siege(1))
	await wait_process_frames(2)
	assert_eq(_view.story_title.text, "Assedio")
	assert_string_contains(_view.story_text.text, "soldati")
	_view.story_choices.get_child(0).pressed.emit()
	assert_eq(_view.section_view.raid_routes.size(), 2)
	_view.raid_panel.refresh()
	assert_string_contains(_view.raid_panel._title.text, "DUE TRIVELLE")
	await wait_physics_frames(4)
	assert_eq(_view.section_view._people_hits.filter(func(h): return "Soldato" in h[1]).size(), StoryData.SOLDIERS)
	assert_ne(_view.section_view.raid_spot(), _view.section_view.raid_spot(), "The button shows one side, then the other")
	for unit in 200:
		_view.raid_manager.step(0.5)
		if not RaidManager.is_active():
			break
	assert_false(RaidManager.is_active())
	assert_true(GameState.event_log.any(func(e): return "Assedio" in e["text"]))


func test_trial_games_can_begin_before_the_assault():
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	add_child_autofree(menu)
	menu.scene_changer = func(_scene): pass
	var path := "%s/assalto_psicotronica.json" % menu.TRIALS
	if not FileAccess.file_exists(path):
		pass_test("No trial games here")
		return
	assert_true(menu.start_trial(path))
	GameState.save_slot = ""      # nei test non si salva
	assert_eq(GameState.attack_timer, WorldManager.ATTACK_INTERVAL, "Time to look around")
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	await wait_process_frames(2)
	assert_eq(_view.story_title.text, StoryManager.scene("machine_ready")["title"])
	_view.story_choices.get_child(0).pressed.emit()
	LaunchBays.required = true
	_view._on_launch()
	LaunchBays.required = false
	assert_true(_view.assault_panel.is_open(), "Ready to go: " + _view.error_label.text)
	_view.assault_panel.wait.pressed.emit()


func test_trial_games_bring_the_new_monsters():
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	add_child_autofree(menu)
	menu.scene_changer = func(_scene): pass
	var path := "%s/mostri.json" % menu.TRIALS
	if not FileAccess.file_exists(path):
		pass_test("No trial games here")
		return
	for family: String in EnemyData.SPECIAL:
		assert_true(menu.start_trial(path, family))
		GameState.save_slot = ""      # nei test non si salva
		assert_eq(StoryManager.act(), 2)
		assert_eq(GameState.next_enemy["family"], family)
		assert_true(EnemyManager.is_new(family), "Never seen: the first meeting is explained")
		assert_eq(GameState.attack_timer, menu.TRIAL_WAIT)
		assert_eq(Armory.to_build(), [], "Every weapon is ready")
		assert_eq(Armory.mounted(), DuelData.BASE_WEAPONS, "But the choice is up to the player")
		assert_gt(EnemyManager.radar_level(), 0, "The radar says who is coming")
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	await wait_process_frames(2)
	assert_false(_view.story_overlay.visible, "Straight to the base")


func test_trial_games_bring_the_new_rooms():
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	add_child_autofree(menu)
	menu.scene_changer = func(_scene): pass
	var path := "%s/mostri.json" % menu.TRIALS
	if not FileAccess.file_exists(path):
		pass_test("No trial games here")
		return
	assert_true(menu.start_trial(path, "diretta"))
	assert_eq(LiveShow.signal_error(), "", "The antenna is up")
	assert_true(StaffRules.is_staffed(LiveShow.room()))
	assert_eq([GameState.attack_timer, GameState.stats.get("shows", 0)], [menu.TRIAL_WAIT, 0])
	assert_true(menu.start_trial(path, "incursione"))
	GameState.save_slot = ""      # nei test non si salva
	assert_eq(Prison.hold_error(), "", "The Cell is empty, and it works")
	assert_gt(RaidManager.ready_guards().size(), 1)
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	await wait_process_frames(2)
	GameState.attack_timer = RaidManager.START_AT
	_view.raid_manager.on_cycle(false)
	assert_true(RaidManager.coming(), "The drill is on its way")
	RaidManager.call_off()


func test_trial_games_begin_with_the_rival():
	var menu = load("res://scenes/main_menu.tscn").instantiate()
	add_child_autofree(menu)
	menu.scene_changer = func(_scene): pass
	var path := "%s/atto3_nucleare.json" % menu.TRIALS
	if not FileAccess.file_exists(path):
		pass_test("No trial games here")
		return
	assert_true(menu.start_trial(path))
	GameState.save_slot = ""      # nei test non si salva
	_view = BaseViewScene.instantiate()
	add_child_autofree(_view)
	await wait_process_frames(2)
	assert_eq(_view.story_title.text, StoryManager.scene("duel_won")["title"])
	assert_string_contains(_view.story_text.text, "%d%%" % StoryData.RISK_START)
	_view.story_choices.get_child(1).pressed.emit()
	assert_true(StoryManager.has_ally(), "Recruited")
	await wait_process_frames(2)
	assert_eq(_view.story_title.text, StoryManager.scene("act3")["title"])
	_view.story_choices.get_child(0).pressed.emit()
	assert_eq(GameState.story["countdown"], StoryData.ACT3_ATTACKS)


# --- La Cella e la Sala trasmissioni ---

func _hit_alien(unit: Dictionary) -> void:
	var box: Rect2 = _view.section_view._raider_boxes.filter(func(b): return b[1]["id"] == unit["id"])[0][0]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = box.get_center()
	_view.section_view._gui_input(click)


func test_a_prisoner_from_the_map_to_the_un():
	var lab := _raid_base()
	UiSettings.advice = false
	_place("quarters", Vector2i(0, 1))
	_place("generator", Vector2i(3, 1))
	_view._start_drawing(BaseGraph.SCALA)
	_drag(_view.section_view, Vector2i(5, 0), Vector2i(5, 1))
	_view._stop_building()
	var cell := _place("cell", Vector2i(6, 1))
	assert_ne(cell, -1)
	_view._stop_building()
	GameState.base_graph.nodes[cell].powered = true
	var guard: StaffData = _view.staff_manager.recruit("ADDETTO_SICUREZZA")
	assert_true(_view.staff_manager.assign_to_room(guard, lab))
	_view._on_room_selected(cell)
	assert_true(_view.prison_box.visible)
	assert_string_contains(_view.prison_box.state_label.text, "non c'è nessuno")
	_view.prison_box.auto.button_pressed = false
	assert_false(GameState.prison["auto"])

	_view.raid_manager.start(1, "furto", lab)
	GameState.raid["queue"] = ["incursore"]
	GameState.raid["left"] = 0.0
	for i in 4:
		_view.raid_manager.step(0.1)
	_view.raid_panel.refresh()
	assert_false(_view.raid_panel.capture.visible, "Nobody chosen yet")
	await wait_physics_frames(4)
	_hit_alien(GameState.raid["units"][0])
	_view.raid_panel.refresh()
	assert_true(_view.raid_panel.capture.visible)
	assert_false(_view.raid_panel.capture.disabled)
	_view.raid_panel.capture.pressed.emit()
	assert_eq(GameState.raid["capture"], GameState.raid["units"][0]["id"])
	assert_string_contains(_view.raid_panel._text.text, "vivo")
	var guard_time := 0
	while Prison.held().is_empty() and guard_time < 600:
		_view.raid_manager.step(0.1)
		guard_time += 1
		if guard_time % 40 == 0:      # la presa, poi la strada verso la Cella: si disegnano
			await wait_physics_frames(2)
			_view.raid_panel.refresh()
	assert_eq(Prison.held().size(), 1)
	for i in 100:
		_view.raid_manager.step(0.1)
	assert_string_contains("\n".join(GameState.event_log.map(func(e): return e["text"])), "nella Cella")
	await wait_physics_frames(2)      # il prigioniero dietro la barriera
	_view._on_room_selected(cell)
	assert_eq(_view.prison_box.rows.get_child_count(), 1)
	assert_true(_view.prison_box.study_button.disabled, "No technician")
	assert_string_contains(_view.prison_box.note.text, "liberarlo")
	assert_true(_view.demolish_button.disabled)
	var before: int = GameState.resources["fondi"]
	var funds := Prison.price(Prison.held()[0])
	_view.prison_box.rows.get_child(0).get_child(1).pressed.emit()
	assert_eq(GameState.resources["fondi"], before + funds)
	assert_eq(_view.prison_box.rows.get_child_count(), 0)
	UiSettings.advice = true


func test_a_prisoner_teaches_something():
	_raid_base()
	_place("quarters", Vector2i(0, 1))
	var cell := _place("cell", Vector2i(6, 1))
	_view._stop_building()
	GameState.base_graph.nodes[cell].powered = true
	var tech: StaffData = _view.staff_manager.recruit("TECNICO_LABORATORIO")
	_view.staff_manager.assign_to_room(tech, 0)
	Prison.lock({ "kind": "ariete", "hp": 1.0, "max_hp": 2.0 }, 5)
	_view._on_room_selected(cell)
	var family: String = _view.prison_box.chosen()
	assert_ne(family, "")
	assert_false(_view.prison_box.study_button.disabled)
	_view.prison_box.study_button.pressed.emit()
	assert_string_contains(GameState.event_log[-1]["text"], tech.name)
	assert_true(_view.prison_box.bar.visible)
	assert_string_contains(_view.prison_box.note.text, "0 ore su 12")
	tech.assigned_room_id = cell
	GameState.base_graph.nodes[cell].powered = true
	GameState.prison["hours"] = Prison.STUDY_HOURS - 0.5
	_view._on_prison_cycle()
	assert_gt(Prison.edge(family), 1.0)
	assert_string_contains(GameState.event_log[-1]["text"], EnemyData.FAMILIES[family]["name"])
	assert_string_contains(_view.prison_box.note.text, "Già studiati")


## Titano, base pronta, e una Sala trasmissioni accesa con chi sta alla regia.
func _studio_base() -> RoomData:
	_new_game(GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources = { "energia": 1000, "leghe": 2000, "fondi": 2000, "dati": 1000 }
	_place("studio", Vector2i(13, 0))      # in superficie: dopo non ci sarebbe più posto per l'antenna
	_setup_base_and_robot()
	GameState.stats["victories"] = 6
	_view._stop_building()
	var studio := LiveShow.room()
	assert_not_null(studio, "Built from its button")
	_build("quarters")
	_view._stop_building()
	_view.staff_manager.assign_to_room(_view.staff_manager.recruit("TECNICO_LABORATORIO"), studio.id)
	studio.powered = true
	return studio


func test_a_fight_on_air():
	UiSettings.reports_in_headless = true
	var studio := _studio_base()
	_view._on_room_selected(studio.id)
	assert_string_contains(_view.info_label.text, "Antenna")
	var panel = _view.robot_panel
	assert_false(panel.live_box.visible, "No alarm")
	WorldManager.start_attack([GameState.home_region])
	_view.robot_panel._refresh()
	assert_true(panel.live_box.visible)
	assert_false(panel.live_check.button_pressed, "Off at every alarm")
	assert_string_contains(panel.live_note.text, "💰")
	panel.live_check.button_pressed = true
	assert_true(LiveShow.is_chosen())
	assert_eq(SectionArt.variant(studio), 1, "The studio lights up")
	_view._on_launch()
	var cm: CombatManager = _view.combat_manager
	assert_true(LiveShow.is_on_air(cm.live))
	assert_false(cm.plan.quick)
	var badge := _view._combat_view.find_child("LiveBadge", true, false) as LiveBadge
	assert_not_null(badge, "The ratings are on top")
	assert_eq(badge.words(), "IN DIRETTA")
	cm._end_sortie()
	cm.finish_docking(CombatManager.auto_docking_result())
	badge = _view._combat_view.find_child("LiveBadge", true, false) as LiveBadge
	assert_not_null(badge)
	LiveShow.on_break(cm.live)
	await wait_process_frames(3)
	assert_string_contains(badge.words(), "+")
	cm.live["rating"] = 50.0
	var before: int = GameState.resources["fondi"]
	var level: int = cm.encounter["level"]
	cm.last_command = ""
	cm._end_combat(true)
	assert_eq(GameState.tv["last"]["rating"], 50)
	assert_eq(GameState.tv["last"]["funds"], roundi(LiveShow.prize(level) * 0.5))
	assert_gte(GameState.resources["fondi"], before + GameState.tv["last"]["funds"])
	assert_string_contains(GameState.event_log[-1]["text"], "Ascolti 50%")
	var lines: Array = _view.fight_report._lines.get_children().map(func(l): return l.text)
	assert_true(lines.any(func(t): return "In diretta" in t), "And in the report")
	_view.fight_report.close()
	UiSettings.reports_in_headless = false


func test_the_lights_go_out_during_the_show():
	var studio := _studio_base()
	WorldManager.start_attack([GameState.home_region])
	LiveShow.choose(true)
	_view._on_launch()
	var cm: CombatManager = _view.combat_manager
	_view._watch_the_show()
	assert_true(LiveShow.is_on_air(cm.live))
	studio.powered = false
	_view._watch_the_show()
	assert_false(LiveShow.is_on_air(cm.live))
	assert_string_contains(GameState.event_log[-1]["text"], "diretta è saltata")
	var badge := _view._combat_view.find_child("LiveBadge", true, false) as LiveBadge
	assert_eq(badge.words(), "SEGNALE PERSO")
	cm._end_combat(true)
	assert_eq(GameState.tv["last"], {}, "Nothing to remember")
