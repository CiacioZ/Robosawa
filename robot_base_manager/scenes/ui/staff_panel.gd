# staff_panel.gd - Pannello personale con lista, ruoli, statistiche e tratti
# Req 8.4, 3.13, 10.7
extends PanelContainer

signal recruit_requested(role: String)
## Gli orari: di tutti (null) o di una persona
signal schedule_requested(staff: StaffData)
signal assign_room_requested(staff: StaffData)
signal assign_robot_requested(staff: StaffData)
signal assign_support_requested(staff: StaffData)
signal unassign_requested(staff: StaffData)

@onready var staff_list := $VBox/Scroll/StaffList
@onready var role_option := $VBox/RecruitBox/RoleOption
@onready var recruit_button := $VBox/RecruitBox/RecruitButton
@onready var schedule_button := $VBox/ScheduleButton

## Stanza selezionata sulla mappa ("" se nessuna): «→ stanza» manda lì
var target_room := ""
## Persona di cui si sta scegliendo la stanza sulla mappa (null se nessuna)
var assigning: StaffData = null
## id persona → [intestazione, pulsante «→ stanza»]
var _entries := {}
var _stale := false             # è cambiato qualcosa mentre il pannello era chiuso


func _ready() -> void:
	for role in StaffData.Role.keys():
		var cost: int = StaffData.RECRUIT_COSTS[StaffData.Role[role]]
		role_option.add_item("%s (%d💰)" % [role.capitalize(), cost])
	recruit_button.pressed.connect(
		func(): recruit_requested.emit(StaffData.Role.keys()[role_option.selected])
	)
	schedule_button.pressed.connect(func(): schedule_requested.emit(null))
	GameState.staff_changed.connect(_refresh)
	visibility_changed.connect(func(): if _stale: _refresh())
	_refresh()


## Le schede si rifanno tutte: a pannello chiuso si aspetta che lo si apra, se no a ogni ciclo il gioco perde
## qualche fotogramma per niente.
func _refresh() -> void:
	_stale = not is_visible_in_tree()
	if _stale:
		return
	for child in staff_list.get_children():
		child.queue_free()
	_entries.clear()

	for s in GameState.staff:
		var entry := _create_staff_entry(s)
		staff_list.add_child(entry)


func _create_staff_entry(staff: StaffData) -> VBoxContainer:
	var container := VBoxContainer.new()

	# Il ritratto, con accanto nome, statistiche e condizioni
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	container.add_child(top)
	top.add_child(UiBits.portrait(staff))
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(facts)

	# Nome e ruolo
	var role_name: String = StaffData.Role.keys()[staff.role].capitalize()
	var header := Label.new()
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.text = staff.name
	header.theme_type_variation = RobosawaTheme.HEADER_LABEL
	header.add_theme_font_size_override("font_size", 18)
	facts.add_child(header)
	var role_label := Label.new()
	role_label.text = role_name
	facts.add_child(role_label)

	# Statistiche
	var stats: Array[String] = []
	for key: String in staff.stats:
		stats.append("%s %d" % [key.capitalize(), staff.stats[key]])
	var stats_text := " · ".join(stats)
	if staff.role == StaffData.Role.PILOTA:
		stats_text += "\n🎖 %s (esperienza %d/%d)" % [staff.rank(), staff.experience, staff.xp_needed()]
	var stats_label := Label.new()
	stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_label.text = stats_text
	stats_label.theme_type_variation = RobosawaTheme.MUTED_LABEL
	stats_label.mouse_filter = Control.MOUSE_FILTER_PASS
	stats_label.tooltip_text = _stats_tooltip(staff)
	facts.add_child(stats_label)

	# Stati della persona (GDD §4.1): Salute, Stanchezza, Stress
	var gauges := GridContainer.new()
	gauges.columns = 2
	gauges.add_theme_constant_override("h_separation", 12)
	gauges.add_child(UiBits.gauge("❤ Salute %d" % staff.salute, staff.salute, 100))
	gauges.add_child(UiBits.gauge("💤 Stanchezza %d" % staff.stanchezza, staff.stanchezza, 100, false))
	gauges.add_child(UiBits.gauge("😣 Stress %d" % staff.stress, staff.stress, 100, false))
	gauges.add_child(UiBits.gauge("🤝 Lealtà %d" % staff.lealta, staff.lealta, 100))
	container.add_child(gauges)
	# Quello che non va: ferite, crisi, trauma
	var condition_label := Label.new()
	condition_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Trauma: visibile solo come stato (GDD §4.3)
	if staff.trauma_state() != "sereno":
		condition_label.text += "🩹 %s " % staff.trauma_state().capitalize()
	if staff.catatonic_cycles > 0:
		condition_label.text += "🧊 CATATONICO"
		condition_label.add_theme_color_override("font_color", UiPalette.INFO)
	elif staff.mad:
		condition_label.text += "🌀 FOLLIA"
		condition_label.add_theme_color_override("font_color", Color.MEDIUM_PURPLE)
	elif staff.is_injured():
		condition_label.text += "🩹 FERITO"
		condition_label.add_theme_color_override("font_color", UiPalette.DANGER)
	elif staff.is_traumatized():
		condition_label.add_theme_color_override("font_color", Color.MEDIUM_PURPLE)
	elif staff.lealta < StaffData.DISLOYAL:
		condition_label.text += "💢 POCO LEALE"
		condition_label.add_theme_color_override("font_color", UiPalette.DANGER)
	elif staff.stanchezza >= 70 or staff.stress >= 70:
		condition_label.add_theme_color_override("font_color", UiPalette.WARNING)
	gauges.mouse_filter = Control.MOUSE_FILTER_PASS
	gauges.tooltip_text = "Lavorare stanca e stressa. Dormire toglie Stanchezza, la ricreazione toglie Stress: le ore le decidi in Orari.\nChi è ferito va in Infermeria da solo, se c'è un Medico; chi è sfinito va a dormire anche se è di turno.\nStanchezza e Stress riducono il rendimento; con Salute sotto %d un Pilota non può pilotare.\nLealtà: da %d +10%% di rendimento; sotto %d −20%% e i Piloti possono rifiutare gli ordini offensivi.\nTrauma (sereno, scosso, traumatizzato): i traumatizzati hanno incubi e in combattimento possono andare in Berserk o in Catatonia. Si cura in Infermeria, nel Giardino Zen o dormendo abbastanza ogni notte." % [
		StaffData.INJURED_HEALTH, StaffData.LOYAL, StaffData.DISLOYAL]
	condition_label.visible = condition_label.text != ""
	container.add_child(condition_label)

	# Relazioni (GDD §4.2): miglior amico e peggior rivale
	var bonds := RelationsManager.best_and_worst(staff)
	if bonds["friend"] != null or bonds["rival"] != null:
		var parts: Array[String] = []
		if bonds["friend"] != null:
			parts.append("🤝 %s %d" % [bonds["friend"].short_name(), bonds["friend_value"]])
		if bonds["rival"] != null:
			parts.append("💢 %s %d" % [bonds["rival"].short_name(), bonds["rival_value"]])
		var bonds_label := Label.new()
		bonds_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bonds_label.text = " · ".join(parts)
		bonds_label.mouse_filter = Control.MOUSE_FILTER_PASS
		bonds_label.tooltip_text = _relations_tooltip(staff)
		container.add_child(bonds_label)

	# Tratti (solo quelli scoperti, Req 3.13, 10.7)
	var traits_text := "Carattere: "
	if staff.primary_trait_discovered:
		traits_text += StaffData.Trait.keys()[staff.primary_trait].capitalize()
		# Mostra strategie preferite/penalizzate
		var compat: Dictionary = StaffData.TRAIT_COMPATIBILITY.get(staff.primary_trait, {})
		if compat.has("bonus_roles"):
			traits_text += " (bonus)"
	else:
		traits_text += "???"

	traits_text += " / "

	if staff.secondary_trait_discovered:
		traits_text += StaffData.Trait.keys()[staff.secondary_trait].capitalize()
	else:
		traits_text += "???"

	var traits_label := Label.new()
	traits_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	traits_label.text = traits_text
	container.add_child(traits_label)

	# Stato assegnazione
	var assign_label := Label.new()
	assign_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var places: Array[String] = []
	if staff.assigned_to_robot:
		places.append("Navicella di supporto" if SupportShip.is_pilot(staff) else "Robot")
	if staff.assigned_room_id >= 0 and GameState.base_graph.nodes.has(staff.assigned_room_id):
		var room: RoomData = GameState.base_graph.nodes[staff.assigned_room_id]
		places.append("%s (ID %d), da %d s" % [RoomData.RoomType.keys()[room.type].capitalize(), room.id,
			staff.room_cycles * ResourceManager.BASE_PRODUCTION_INTERVAL])
	if places.is_empty() and staff.on_break == ShiftManager.Break.RIPOSO:
		places.append("Senza un letto (Alloggi pieni o al buio)")
	assign_label.text = "📍 " + (" · ".join(places) if not places.is_empty() else "Non assegnato")
	if GameState.patrols.has(staff.id):
		assign_label.text += " — di ronda"
	if ShiftManager.describe(staff) != "":
		assign_label.text += " — %s %s" % ["⛓" if staff.on_break == ShiftManager.Break.NONE else "💤" if staff.on_break == ShiftManager.Break.RIPOSO else "🎯" if staff.on_break == ShiftManager.Break.STUDIO else "🍜" if staff.on_break == ShiftManager.Break.PASTO else "☕", ShiftManager.describe(staff)]
		assign_label.add_theme_color_override("font_color", UiPalette.INFO)
	if staff.is_on_strike():
		assign_label.text += " — ✊ IN SCIOPERO (stipendio non pagato)"
	container.add_child(assign_label)
	if ShiftManager.has_schedule(staff):
		var hours_label := Label.new()
		hours_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hours_label.text = Schedule.describe(staff)
		hours_label.theme_type_variation = RobosawaTheme.MUTED_LABEL
		container.add_child(hours_label)

	# Azioni di assegnazione
	var actions := HFlowContainer.new()
	var to_room := Button.new()
	to_room.pressed.connect(func(): assign_room_requested.emit(staff))
	actions.add_child(to_room)
	_entries[staff.id] = [header, to_room]
	_update_entry(staff)
	if staff.role == StaffData.Role.PILOTA and not staff.assigned_to_robot:
		var to_robot := Button.new()
		to_robot.text = "→ Robot"
		to_robot.pressed.connect(func(): assign_robot_requested.emit(staff))
		actions.add_child(to_robot)
	if staff.role == StaffData.Role.PILOTA and SupportShip.hangar() != null and not SupportShip.is_pilot(staff):
		var to_support := Button.new()
		to_support.text = "→ Supporto"
		to_support.tooltip_text = "Gli affidi la navicella di supporto" + (", al posto di %s" % SupportShip.pilot().name if SupportShip.pilot() != null else "")
		to_support.pressed.connect(func(): assign_support_requested.emit(staff))
		actions.add_child(to_support)
	if staff.assigned_to_robot or staff.assigned_room_id >= 0:
		var free := Button.new()
		free.text = "Libera"
		free.pressed.connect(func(): unassign_requested.emit(staff))
		actions.add_child(free)
	var hours_button := Button.new()
	hours_button.text = "🌙 Orario"
	hours_button.tooltip_text = "Turno di giorno o di notte, ore solo per questa persona, abilità da allenare"
	hours_button.pressed.connect(func(): schedule_requested.emit(staff))
	actions.add_child(hours_button)
	container.add_child(actions)

	# Separatore
	var sep := HSeparator.new()
	container.add_child(sep)

	return container


## La stanza selezionata sulla mappa ("" se nessuna) cambia il pulsante «→ stanza».
func set_target_room(room_name: String) -> void:
	if room_name != target_room:
		target_room = room_name
		_update_entries()


## Mentre si sceglie la stanza per staff, la sua scheda è evidenziata e il pulsante annulla.
func set_assigning(staff: StaffData) -> void:
	assigning = staff
	_update_entries()


func _update_entries() -> void:
	for s in GameState.staff:
		_update_entry(s)


## Il pulsante dice dove andrà la persona: nella stanza selezionata, se c'è; altrimenti
## la stanza si sceglie sulla mappa.
func _update_entry(staff: StaffData) -> void:
	var entry: Array = _entries.get(staff.id, [])
	if entry.is_empty() or not is_instance_valid(entry[1]):
		return
	var header: Label = entry[0]
	var button: Button = entry[1]
	if staff == assigning:
		header.add_theme_color_override("font_color", UiPalette.ACCENT)
		button.text = "✕ Annulla"
		button.tooltip_text = "Annulla la scelta della stanza (anche clic destro o Esc)"
		button.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON
		return
	header.remove_theme_color_override("font_color")
	button.theme_type_variation = &""
	if target_room != "":
		button.text = "→ " + target_room
		button.tooltip_text = "Assegna alla stanza selezionata sulla mappa"
	else:
		button.text = "📍 Scegli stanza"
		button.tooltip_text = "Scegli la stanza sulla mappa: quelle dove può andare si illuminano di verde"


## A che cosa serve ogni abilità, e quale si sta allenando.
func _stats_tooltip(staff: StaffData) -> String:
	var lines: Array[String] = []
	for stat: String in staff.stats:
		lines.append("%s: %s" % [stat.capitalize(), StaffData.STAT_USES.get(stat, "")])
	var trained := Schedule.training(staff)
	if trained != "":
		lines.append("Si allena in %s: %d ore su %d" % [trained, staff.training.get(trained, 0), Schedule.hours_needed(staff.stats[trained])])
	return "\n".join(lines)


## Relazione con ogni collega, dalla migliore alla peggiore.
func _relations_tooltip(staff: StaffData) -> String:
	var others := GameState.staff.filter(func(o): return o != staff)
	others.sort_custom(func(a, b): return RelationsManager.get_relation(staff.id, a.id) > RelationsManager.get_relation(staff.id, b.id))
	var lines: Array[String] = ["Relazioni (0-100): lavorare insieme e vincere avvicina, litigare allontana."]
	for o in others:
		lines.append("%s: %d" % [o.name, RelationsManager.get_relation(staff.id, o.id)])
	return "\n".join(lines)
