# schedule_panel.gd - Gli orari del personale: le ore di sonno, ricreazione e addestramento
# Si apre in due modi: per tutti (una riga per ruolo, e sotto i posti in Mensa e le ore coperte delle
# stanze) o per una persona sola (person), con il turno, le sue ore e l'abilità da allenare.
class_name SchedulePanel
extends ColorRect

signal closed

const TASK_ICONS := { Schedule.SLEEP: "💤", Schedule.PLAY: "☕", Schedule.STUDY: "🎯" }
const LOCKS := {
	Schedule.PLAY: "Serve un Bar, una Biblioteca, una Sala Giochi o un Giardino Zen: per ora queste ore si dormono",
	Schedule.STUDY: "Serve la stanza Addestramento: per ora queste ore si dormono",
}

## La persona di cui si guarda l'orario (null: tutti, ruolo per ruolo)
var person: StaffData = null
var _title := Label.new()
var _intro := Label.new()
var _presets := HBoxContainer.new()
var _content := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _filling := false                # si stanno mettendo i valori: gli scorrevoli non rispondono


func _init() -> void:
	name = "ScheduleOverlay"
	color = Color(UiPalette.INK, 0.7)
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.theme_type_variation = RobosawaTheme.WINDOW_PANEL
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_top = 46
	panel.offset_right = -60
	panel.offset_bottom = -30
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	_title.add_theme_font_size_override("font_size", 22)
	header.add_child(_title)
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "Chiudi"
	close.pressed.connect(func(): closed.emit())
	header.add_child(close)
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intro.theme_type_variation = RobosawaTheme.MUTED_LABEL
	box.add_child(_intro)
	_presets.add_theme_constant_override("separation", 8)
	box.add_child(_presets)
	box.add_child(DayStrip.legend(["lavoro", "straordinari", Schedule.EAT, Schedule.PLAY, Schedule.STUDY, Schedule.SLEEP]))
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	_scroll.add_child(_content)


func open(s: StaffData = null) -> void:
	person = s
	visible = true
	_scroll.scroll_vertical = 0
	refresh()


## Rifà il contenuto. Mentre si trascina uno scorrevole si aggiornano solo i numeri (_update).
func refresh() -> void:
	UiBits.clear(_content)
	UiBits.clear(_presets)
	_title.text = "🌙 Orari di lavoro e di riposo" if person == null else "🌙 Orario di %s" % person.name
	_intro.text = "La giornata dura 24 ore, due minuti veri; adesso sono le %s. Un turno sono 12 ore di lavoro, dalle 6 alle 18 o dalle 18 alle 6; poi si mangia, %d ore per tutti. Le altre %d si dividono qui: quelle che avanzano diventano straordinari, che rendono ma stancano e stressano." % [
		Schedule.clock(), Schedule.MEAL_HOURS, Schedule.SPLIT_HOURS]
	var label := Label.new()
	label.text = "Per tutti:" if person == null else "Ore già pronte:"
	_presets.add_child(label)
	for preset: String in Schedule.PRESETS:
		var button := Button.new()
		button.text = preset
		var hours: Dictionary = Schedule.PRESETS[preset]
		button.tooltip_text = "%d h di sonno, %d di ricreazione, %d di addestramento%s" % [hours[Schedule.SLEEP], hours[Schedule.PLAY],
			hours[Schedule.STUDY], "" if Schedule.total(hours) == Schedule.SPLIT_HOURS else " e %d di straordinari" % (Schedule.SPLIT_HOURS - Schedule.total(hours))]
		button.pressed.connect(_use_preset.bind(hours))
		_presets.add_child(button)
	if person == null:
		for role: int in StaffRules.ROLE_NAMES:
			_content.add_child(_role_row(role))
		_content.add_child(_meals())
		_content.add_child(_rooms())
	else:
		_content.add_child(_person_box())


func _use_preset(hours: Dictionary) -> void:
	if person == null:
		for role: int in GameState.schedules:
			GameState.schedules[role] = hours.duplicate()
	else:
		person.schedule = hours.duplicate()
	GameState.staff_changed.emit()
	refresh.call_deferred()


# --- Una riga con le tre barre ---

func _role_row(role: int) -> Control:
	var crew: Array = GameState.staff.filter(func(s): return s.role == role)
	var sample := StaffData.new()        # uno qualunque con le ore del ruolo, per disegnare la giornata
	sample.role = role as StaffData.Role
	var nights: int = crew.filter(func(s): return s.night_shift).size()
	var facts := "nessuno" if crew.is_empty() else "%d di giorno, %d di notte" % [crew.size() - nights, nights]
	var own: int = crew.filter(func(s): return not s.schedule.is_empty()).size()
	if own > 0:
		facts += "\n%s ore sue" % ("1 con le" if own == 1 else "%d con le" % own)
	var row := _hours_row(StaffRules.ROLE_NAMES[role], facts, sample, func() -> Dictionary: return GameState.schedules[role])
	if crew.is_empty():
		row.modulate = Color(1, 1, 1, 0.55)
	return row


## title e facts a sinistra, le tre barre, la giornata a destra. hours: il Dictionary da cambiare.
func _hours_row(title: String, facts: String, sample: StaffData, hours: Callable) -> PanelContainer:
	var frame := PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	frame.add_child(row)
	var who := VBoxContainer.new()
	who.custom_minimum_size = Vector2(172, 0)
	row.add_child(who)
	var name_label := Label.new()
	name_label.text = title
	name_label.theme_type_variation = RobosawaTheme.HEADER_LABEL
	who.add_child(name_label)
	var facts_label := Label.new()
	facts_label.text = facts
	facts_label.theme_type_variation = RobosawaTheme.MUTED_LABEL
	facts_label.add_theme_font_size_override("font_size", 14)
	who.add_child(facts_label)
	var sliders := {}
	var strip := DayStrip.new()
	var sum := Label.new()
	for task: String in [Schedule.SLEEP, Schedule.PLAY, Schedule.STUDY]:
		var cell := VBoxContainer.new()
		cell.custom_minimum_size = Vector2(116, 0)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cell)
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 14)
		cell.add_child(label)
		var slider := HSlider.new()
		slider.name = task.capitalize()
		slider.max_value = Schedule.SPLIT_HOURS
		slider.step = 1
		slider.ticks_on_borders = true
		slider.editable = Schedule.has_room_for(task)
		slider.tooltip_text = LOCKS.get(task, "") if not slider.editable else ""
		slider.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.add_child(slider)
		sliders[task] = [slider, label]
	var day := VBoxContainer.new()
	row.add_child(day)
	day.add_child(strip)
	sum.add_theme_font_size_override("font_size", 14)
	day.add_child(sum)
	var show_hours := func() -> void:
		_filling = true
		var now: Dictionary = hours.call()
		for task: String in sliders:
			var slider: HSlider = sliders[task][0]
			slider.value = now[task]
			sliders[task][1].text = "%s %s: %d h" % [TASK_ICONS[task], Schedule.NAMES[task], now[task]]
			if not slider.editable:
				sliders[task][1].text = "⛔ %s: manca la stanza" % Schedule.NAMES[task]
			sliders[task][1].modulate = Color.WHITE if slider.editable else Color(1, 1, 1, 0.6)
		_filling = false
		strip.hours = DayStrip.day_of(sample)
		var extra := Schedule.overtime(sample)
		sum.text = "Lavoro %d h%s" % [Schedule.work_hours(sample), " · 🚨 straordinari %d h" % extra if extra > 0 else ""]
		sum.add_theme_color_override("font_color", UiPalette.DANGER if extra > 0 else UiPalette.MUTED)
	for task: String in sliders:
		var slider: HSlider = sliders[task][0]
		slider.value_changed.connect(func(value: float) -> void:
			if _filling:
				return
			var now: Dictionary = hours.call()
			now[task] = mini(int(value), Schedule.most(now, task))
			show_hours.call())
		slider.drag_ended.connect(func(_changed: bool) -> void:
			GameState.staff_changed.emit()
			refresh.call_deferred())
	show_hours.call()
	return frame


# --- A tavola ---

## Quando ci si va, e se c'è posto per tutti.
func _meals() -> Control:
	var box := VBoxContainer.new()
	box.name = "Meals"
	var title := Label.new()
	title.text = "IN MENSA"
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	box.add_child(title)
	var text := Label.new()
	text.name = "Text"
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if Canteen.rooms().is_empty():
		text.text = "⚠ Non c'è una Mensa: si mangia in camera%s" % (", e a tutti sale lo Stress. Costruiscila da «🏗 Costruisci»." if Canteen.is_needed() \
			else ". In %d ci si arrangia; da %d in su a tutti salirebbe lo Stress." % [GameState.staff.size(), Canteen.FEW])
	elif Canteen.seats() == 0:
		text.text = "⚠ La Mensa è chiusa: senza corrente, o fuori uso."
	else:
		text.text = "%d posti a tavola. %s" % [Canteen.seats(), Canteen.describe()]
	box.add_child(text)
	return box


# --- Le stanze ---

## Le ore coperte di ogni stanza che va avanti solo con qualcuno di turno.
func _rooms() -> Control:
	var box := VBoxContainer.new()
	var title := Label.new()
	title.text = "ORE COPERTE DELLE STANZE"
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	box.add_child(title)
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.theme_type_variation = RobosawaTheme.MUTED_LABEL
	help.text = "Con due addetti, uno di giorno e uno di notte, una stanza non si ferma mai. Generatori, Serra e Deposito Scorie vanno avanti anche da soli, un po' più piano; Radar, Stabilizzatore, Hangar, Guardiola e Sala Trasmissioni restano in servizio."
	box.add_child(help)
	box.add_child(DayStrip.legend(["lavoro", "da sola", "nessuno"]))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	box.add_child(grid)
	for room: RoomData in GameState.base_graph.nodes.values():
		if not StaffRules.needs_staff(room.type):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var label := Label.new()
		label.custom_minimum_size = Vector2(200, 0)
		var posted := StaffRules.posted_count(room)
		label.text = "%s Lv%d · %s" % [StaffRules.room_name(room.type), room.level,
			"🚷 nessuno" if posted == 0 else "1 addetto" if posted == 1 else "%d addetti" % posted]
		row.add_child(label)
		var strip := DayStrip.new(192.0, 10.0)
		strip.hours = DayStrip.day_of_room(room)
		row.add_child(strip)
		grid.add_child(row)
	return box


# --- Una persona ---

func _person_box() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	box.add_child(top)
	top.add_child(UiBits.portrait(person))
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(facts)
	var post: RoomData = GameState.base_graph.nodes.get(person.post_room_id)
	var where := Label.new()
	where.text = "%s · %s" % [StaffRules.ROLE_NAMES[person.role], StaffRules.room_name(post.type) if post != null else
		("sulla navicella di supporto" if SupportShip.is_pilot(person) else "sul Robot") if person.assigned_to_robot else "senza un posto: riposa finché non gli dai qualcosa da fare"]
	facts.add_child(where)
	var shifts := HBoxContainer.new()
	facts.add_child(shifts)
	for night: bool in [false, true]:
		var button := Button.new()
		button.name = "Notte" if night else "Giorno"
		button.text = "🌙 Turno di notte" if night else "☀ Turno di giorno"
		button.toggle_mode = true
		button.set_pressed_no_signal(person.night_shift == night)
		button.pressed.connect(func() -> void:
			person.night_shift = night
			GameState.staff_changed.emit()
			refresh.call_deferred())
		shifts.add_child(button)
	var follow := CheckBox.new()
	follow.name = "ComeIlRuolo"
	follow.text = "Segue le ore del suo ruolo"
	follow.button_pressed = person.schedule.is_empty()
	follow.toggled.connect(func(on: bool) -> void:
		person.schedule = {} if on else Schedule.chosen(person).duplicate()
		GameState.staff_changed.emit()
		refresh.call_deferred())
	facts.add_child(follow)
	box.add_child(_hours_row("Le sue ore", "come tutto il ruolo" if person.schedule.is_empty() else "solo per lui", person, func() -> Dictionary:
		# Toccare una barra stacca la persona dalle ore del ruolo
		if person.schedule.is_empty():
			person.schedule = Schedule.chosen(person).duplicate()
		return person.schedule) if not person.schedule.is_empty() else _role_hours_note())
	box.add_child(_skills())
	return box


func _role_hours_note() -> Control:
	var frame := PanelContainer.new()
	var column := VBoxContainer.new()
	frame.add_child(column)
	var label := Label.new()
	label.text = Schedule.describe(person)
	column.add_child(label)
	var strip := DayStrip.new(400.0)
	strip.hours = DayStrip.day_of(person)
	strip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(strip)
	return frame


## Le abilità, a che cosa servono, e quale allenare.
func _skills() -> Control:
	var box := VBoxContainer.new()
	var title := Label.new()
	title.text = "ABILITÀ DA ALLENARE"
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	box.add_child(title)
	var cap := Schedule.skill_cap()
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.theme_type_variation = RobosawaTheme.MUTED_LABEL
	help.text = "Con la vostra stanza Addestramento si arriva fino a %d: potenziandola si va oltre." % cap if cap > 0 \
		else "Senza una stanza Addestramento nessuno si allena. Al livello 1 si arriva fino a %d." % Schedule.cap_of(1)
	box.add_child(help)
	var current := Schedule.training(person)
	var group := ButtonGroup.new()
	for stat: String in [""] + person.stats.keys():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var button := CheckBox.new()
		button.button_group = group
		button.set_pressed_no_signal(person.focus == stat)
		button.custom_minimum_size = Vector2(250, 0)
		button.text = "La più bassa, a turno" if stat == "" else "%s %d" % [stat.capitalize(), person.stats[stat]]
		button.pressed.connect(func() -> void:
			person.focus = stat
			GameState.staff_changed.emit()
			refresh.call_deferred())
		row.add_child(button)
		var note := Label.new()
		note.theme_type_variation = RobosawaTheme.MUTED_LABEL
		note.text = StaffData.STAT_USES.get(stat, "")
		if stat != "" and person.stats[stat] >= StaffData.MAX_STAT:
			note.text += " · al massimo"
		elif stat != "" and cap > 0 and person.stats[stat] >= cap:
			note.text += " · qui non si migliora di più"
		elif stat != "" and (stat == current or person.training.has(stat)):
			note.text += " · %d ore su %d per il prossimo punto" % [person.training.get(stat, 0), Schedule.hours_needed(person.stats[stat])]
		row.add_child(note)
		box.add_child(row)
	return box
