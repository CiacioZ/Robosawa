# support_box.gd - La navicella di supporto nel pannello del Robot (2026-12-29)
# Chi la guida, che cosa porta nella stiva e a che punto è l'Officina, se parte col Robot; per il
# Modulare anche da dove si lanciano i pezzi in questo attacco. Le regole sono in SupportShip.
class_name SupportBox
extends VBoxContainer

signal pilot_chosen(staff: StaffData)

var resource_manager: ResourceManager
var status := Label.new()
var slots := VBoxContainer.new()
var first := CheckButton.new()
var fly := CheckButton.new()
var candidates := HFlowContainer.new()
var launchers := HBoxContainer.new()
var launch_note := Label.new()
var _title := Label.new()
var _head := HBoxContainer.new()
var _face := HBoxContainer.new()
var _ship: TextureRect
var _rows: Array[Dictionary] = []      # { choice: OptionButton, state: Label, ids: carichi delle voci }
var _shown_pilot: StaffData
var _shown_free := []


func _init() -> void:
	name = "SupportBox"
	add_theme_constant_override("separation", 4)
	add_child(HSeparator.new())
	_title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	_title.text = "NAVICELLA DI SUPPORTO"
	add_child(_title)
	_head.add_theme_constant_override("separation", 8)
	add_child(_head)
	_head.add_child(_face)
	_wrap(status)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(status)
	add_child(candidates)
	add_child(slots)
	first.text = "Officina: prima i carichi, poi il Robot"
	first.tooltip_text = "Chi prepara un carico intanto non ripara il Robot. Spento, i carichi li prepara chi non ha più niente da riparare."
	first.toggled.connect(func(on: bool):
		GameState.support["first"] = on
		refresh())
	add_child(first)
	fly.text = "Parte col Robot"
	fly.tooltip_text = "Spento, resta alla base: non rischia niente, ma contro il Boss non ci sono carichi."
	fly.toggled.connect(func(on: bool):
		GameState.support["fly"] = on
		refresh())
	add_child(fly)
	launchers.add_theme_constant_override("separation", 6)
	add_child(launchers)
	for id: String in [SupportShip.CATAPULT, SupportShip.SHIP]:
		var b := Button.new()
		b.name = id
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			GameState.support["launcher"] = id
			refresh())
		launchers.add_child(b)
	_wrap(launch_note)
	launch_note.theme_type_variation = RobosawaTheme.MUTED_LABEL
	add_child(launch_note)


func _wrap(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 60


## scramble: ScrambleTime.compute(), se chi chiama ce l'ha già.
func refresh(scramble := {}) -> void:
	visible = LaunchBays.required and GameState.robot != null
	if not visible:
		return
	var bay := SupportShip.hangar()
	var pilot := SupportShip.pilot()
	status.text = _status_text(bay, pilot, scramble)
	_refresh_face(pilot)
	_refresh_candidates(bay, pilot)
	_refresh_slots(bay)
	first.visible = bay != null
	first.set_pressed_no_signal(GameState.support["first"])
	fly.visible = SupportShip.is_ready() and not SupportShip.is_modular()
	fly.set_pressed_no_signal(GameState.support["fly"])
	_refresh_launchers()


func _status_text(bay: RoomData, pilot: StaffData, scramble: Dictionary) -> String:
	if bay == null:
		return "Facoltativa. Vola dietro al Robot e contro il Boss gli porta i carichi preparati in Officina: refrigerante, piastre, un caricatore%s. Le servono un Hangar Supporto (🏗 Costruisci) e un Pilota in più." % (
			", e braccia e gambe del Modulare" if SupportShip.is_modular() else ", l'Arma a Chiamata")
	if pilot == null:
		return "Le serve un Pilota che non sia già sul Robot."
	var entry: Dictionary = (scramble if not scramble.is_empty() else ScrambleTime.compute())["support"]
	if entry["grounded"] != "":
		return "⚠ La guida %s, ma adesso resta a terra: %s" % [pilot.name, entry["grounded"]]
	if not SupportShip.flies():
		return "La guida %s. Stavolta resta alla base." % pilot.name
	return "La guida %s · %d HP. Parte %s." % [pilot.name, SupportShip.max_hp(),
		"insieme agli altri" if entry["late"] < 1.0 else "%d s dopo gli altri" % ceili(entry["late"])]


func _refresh_face(pilot: StaffData) -> void:
	_face.visible = pilot != null
	if pilot == _shown_pilot:
		return
	_shown_pilot = pilot
	UiBits.clear(_face)
	if pilot != null:
		_face.add_child(UiBits.named_portrait(pilot))


## Senza Pilota: i nomi di chi è libero.
func _refresh_candidates(bay: RoomData, pilot: StaffData) -> void:
	var free := GameState.staff.filter(func(s): return s.role == StaffData.Role.PILOTA and not s.assigned_to_robot)
	candidates.visible = bay != null and pilot == null
	if not candidates.visible or (free == _shown_free and candidates.get_child_count() > 0):
		return
	_shown_free = free
	UiBits.clear(candidates)
	for s: StaffData in free:
		var b := Button.new()
		b.text = "Affidala a %s" % s.short_name()
		b.pressed.connect(func(): pilot_chosen.emit(s))
		candidates.add_child(b)
	if free.is_empty():
		var l := Label.new()
		l.text = "Nessun Pilota libero: assumine uno dal pannello Personale."
		_wrap(l)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		candidates.add_child(l)


# --- La stiva ---

func _refresh_slots(bay: RoomData) -> void:
	slots.visible = bay != null
	if bay == null:
		return
	if _rows.size() != SupportShip.hold_size():
		UiBits.clear(slots)
		_rows.clear()
		for i in SupportShip.hold_size():
			_rows.append(_make_row(i))
	var states := SupportShip.slots()
	var jobs := {}
	if resource_manager != null:
		for job: Dictionary in resource_manager.load_jobs():
			jobs[job["load"]] = job
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var choice: OptionButton = row["choice"]
		var ids := SupportShip.choices(i)
		if row["ids"] != ids:
			row["ids"] = ids
			choice.clear()
			for id: String in ids:
				choice.add_item("— posto vuoto —" if id == "" else "%s %s" % [SupportShip.LOADS[id]["icon"], SupportShip.load_name(id)])
		var slot: Dictionary = states[i]
		choice.select(maxi(ids.find(slot["id"]), 0))
		choice.tooltip_text = _load_tip(slot["id"])
		var state: Label = row["state"]
		state.text = _slot_text(slot, jobs)
		var who: StaffData = jobs[slot["id"]]["staff"] if jobs.has(slot["id"]) and not slot["ready"] else null
		state.tooltip_text = "In Officina ci lavora %s" % who.name if who != null else ("" if slot["ready"] or slot["id"] == "" else _why_waiting(slot["id"]))
		state.add_theme_color_override("font_color", UiPalette.GOOD if slot["ready"] else UiPalette.MUTED)


func _make_row(i: int) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	slots.add_child(row)
	var choice := OptionButton.new()
	choice.fit_to_longest_item = false
	choice.clip_text = true
	choice.add_theme_font_size_override("font_size", 15)
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.item_selected.connect(func(k: int):
		SupportShip.choose(i, _rows[i]["ids"][k])
		refresh())
	row.add_child(choice)
	var state := Label.new()
	state.mouse_filter = Control.MOUSE_FILTER_PASS
	state.custom_minimum_size.x = 82
	state.add_theme_font_size_override("font_size", 14)
	row.add_child(state)
	return { "choice": choice, "state": state, "ids": [] }


## Perché nessuno sta preparando un carico.
func _why_waiting(id: String) -> String:
	if resource_manager == null:
		return "Lo prepara l'Officina"
	var idle := ProjectText.workshop_problem(resource_manager)
	if idle != "":
		return UiBits.sentence(idle)
	if GameState.resources["leghe"] < SupportShip.LOADS[id]["metal"] and not GameState.support["work"].has(id):
		return "Mancano le Leghe: ne servono %d" % SupportShip.LOADS[id]["metal"]
	if resource_manager.workshop_crew().is_empty():
		return "In Officina a quest'ora non c'è nessuno di turno"
	return "L'Officina sta riparando il Robot: poi tocca ai carichi"


static func _load_tip(id: String) -> String:
	if not SupportShip.LOADS.has(id):
		return "Un posto vuoto nella stiva: scegli che cosa portare"
	return "%s: %s.\nL'Officina lo prepara con %d⚙️, e si paga quando comincia." % [SupportShip.load_name(id), SupportShip.LOADS[id]["text"], SupportShip.LOADS[id]["metal"]]


static func _slot_text(slot: Dictionary, jobs: Dictionary) -> String:
	if slot["id"] == "":
		return ""
	if slot["ready"]:
		return "✅ pronto"
	if slot["progress"] > 0.0 or jobs.has(slot["id"]):
		return "🔧 %d%%" % int(slot["progress"] * 100)
	return "in attesa"


# --- Il Modulare ---

func _refresh_launchers() -> void:
	var modular := SupportShip.is_modular()
	launchers.visible = modular and SupportShip.is_ready()
	var far := SupportShip.is_far()
	launch_note.visible = modular and (launchers.visible or WorldManager.is_alarm())
	if not modular:
		return
	var now := SupportShip.launcher()
	var best := SupportShip.suggested()
	for b: Button in launchers.get_children():
		var ship: bool = b.name == SupportShip.SHIP
		b.text = ("Navicella" if ship else "Catapulta") + (" ★" if b.name == best else "")
		b.set_pressed_no_signal(b.name == now)
		b.disabled = SupportShip.grounded() != "" if ship else not SupportShip.has_catapult()
		b.tooltip_text = "Lanci facili anche lontano dalla base; il primo pezzo mancato si riprende. Ma se la abbattono si perdono i pezzi e i carichi." if ship \
			else "Nessun rischio nella Sortita, e bastano i Tecnici nell'hangar del Pilota. Lontano dalla base i lanci sono difficili, e i carichi restano a terra."
	var where := "Questo attacco è %s dalla base. " % ("lontano" if far else "vicino") if WorldManager.is_alarm() else ""
	if launchers.visible:
		launch_note.text = where + ("Braccia e gambe partono con la navicella, insieme ai carichi." if now == SupportShip.SHIP else
			"Braccia e gambe partono dalla catapulta%s; la navicella resta alla base." % (", con lanci lunghi" if far else ""))
	else:
		launch_note.text = where + ("Dalla catapulta saranno lanci lunghi, più difficili." if far else "Lanci facili dalla catapulta.")
