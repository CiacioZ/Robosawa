# prison_box.gd - I prigionieri, nel riquadro della Cella (2027-01-01)
# Chi c'è dentro e che cosa farne: consegnarlo all'ONU, o farlo studiare contro una famiglia di mostri a scelta.
# Le regole sono in Prison.
class_name PrisonBox
extends VBoxContainer

signal deliver_requested(index: int)
signal study_requested(family: String)

const FACE := Vector2(40, 40)

var state_label := Label.new()
var rows := VBoxContainer.new()
var study_row := HBoxContainer.new()
var families := OptionButton.new()
var study_button := Button.new()
var bar := ProgressBar.new()
var note := Label.new()
var auto := CheckBox.new()
var _list := []                # le famiglie nell'elenco, nell'ordine


func _init() -> void:
	name = "PrisonBox"
	add_theme_constant_override("separation", 5)
	var title := Label.new()
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	title.text = "PRIGIONIERI"
	add_child(title)
	add_child(state_label)
	rows.add_theme_constant_override("separation", 4)
	add_child(rows)
	study_row.add_theme_constant_override("separation", 6)
	add_child(study_row)
	families.name = "Families"
	families.fit_to_longest_item = false
	families.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	families.item_selected.connect(func(_k): _refresh_study())
	study_row.add_child(families)
	study_button.name = "Study"
	study_button.pressed.connect(func(): if chosen() != "": study_requested.emit(chosen()))
	study_row.add_child(study_button)
	bar.max_value = 1.0
	bar.step = 0.001
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	add_child(bar)
	for label: Label in [state_label, note]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 60
	note.theme_type_variation = RobosawaTheme.MUTED_LABEL
	add_child(note)
	auto.name = "Auto"
	auto.text = "L'ultimo intruso che resta prendetelo vivo"
	auto.tooltip_text = "Così non serve dirlo ogni volta. Se lo spegni decidi tu: clicca un intruso, poi «Prendetelo vivo»"
	auto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	auto.toggled.connect(func(on: bool): Prison.state()["auto"] = on)
	add_child(auto)
	add_child(HSeparator.new())


## La famiglia scelta nell'elenco ("" se non ce n'è nessuna da studiare).
func chosen() -> String:
	return _list[families.selected] if families.selected >= 0 and families.selected < _list.size() else ""


func refresh() -> void:
	var held := Prison.held()
	state_label.text = "⛓ %s" % Prison.describe()
	auto.set_pressed_no_signal(Prison.state()["auto"])
	UiBits.clear(rows)
	for i in held.size():
		rows.add_child(_row(i, held[i]))
	_refresh_study()


func _row(index: int, prisoner: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(UiBits.framed(RaidArt.portrait(prisoner["kind"], FACE)))
	var deliver := Button.new()
	deliver.name = "Deliver%d" % index
	deliver.text = ("%s già studiato: all'ONU, +%d💰" if Prison.is_known(prisoner) else "%s: consegnalo all'ONU, +%d💰") % [RaidManager.KINDS[prisoner["kind"]]["name"], Prison.price(prisoner)]
	deliver.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	deliver.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deliver.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	deliver.disabled = Prison.deliver_error() != ""
	deliver.tooltip_text = Prison.deliver_error() if deliver.disabled else "Preso con una squadra di livello %d.%s Se l'ONU ha chiesto un alieno vivo, vale anche per la missione" % [
		prisoner["level"], " È già stato studiato: l'ONU paga la metà." if Prison.is_known(prisoner) else ""]
	deliver.pressed.connect(func(): deliver_requested.emit(index))
	row.add_child(deliver)
	return row


func _refresh_study() -> void:
	var list := Prison.to_study()
	if list != _list or families.item_count != list.size():
		var was := chosen()
		_list = list
		families.clear()
		for id: String in list:
			families.add_item(EnemyData.FAMILIES[id]["name"])
		if not list.is_empty():
			families.select(maxi(list.find(Prison.state()["family"] if Prison.is_studying() else was), 0))
	study_row.visible = Prison.is_held() and not list.is_empty()
	var family := chosen()
	var going: bool = Prison.is_studying() and Prison.state()["family"] == family
	var why := "" if family == "" else Prison.study_error(family)
	study_button.text = "🔬 In corso" if going else "🔬 Cambia" if Prison.is_studying() else "🔬 Studialo"
	study_button.disabled = family == "" or going or why != ""
	study_button.tooltip_text = why if why != "" else "Un Tecnico di Laboratorio lascia il suo posto per circa %s ore di lavoro. Da lì in poi il Robot fa il %d%% di danni in più contro questa famiglia%s" % [
		int(Prison.hours_needed()), roundi(Prison.STUDY_BONUS * 100), ". Gli appunti presi finora sull'altra si perdono" if Prison.is_studying() and not going and Prison.state()["hours"] > 0.0 else ""]
	bar.visible = Prison.is_studying()
	bar.value = Prison.progress()
	note.text = text()


## A che punto è lo studio, che cosa si sa già, e che cosa si rischia a tenerlo lì.
static func text() -> String:
	var lines: Array[String] = []
	if Prison.is_studying():
		var who := Prison.scholar()
		lines.append("%s %s: %d ore su %d%s" % ["Nessuno studia" if who == null else "%s studia" % who.short_name(), EnemyData.FAMILIES[Prison.state()["family"]]["name"],
			int(Prison.state()["hours"]), int(Prison.hours_needed()),
			". Serve un Tecnico di Laboratorio." if who == null else "." if Prison.is_at_work(who) else ". Adesso non è qui: riprende quando è di turno."])
	elif not Prison.is_held():
		lines.append("Durante un'incursione le guardie possono prendere vivo un intruso e portarlo qui. Poi decidi: l'ONU lo paga, oppure un Tecnico di Laboratorio lo studia per un giorno e il Robot impara a colpire meglio una famiglia di mostri. Più lo tieni, più s'impara; ma le squadre dopo vengono a liberarlo.")
		if Prison.state()["family"] != "":
			lines.append("Restano gli appunti su %s: %d ore su %d." % [EnemyData.FAMILIES[Prison.state()["family"]]["name"], int(Prison.state()["hours"]), int(Prison.hours_needed())])
	elif Prison.to_study().is_empty():
		lines.append("Le famiglie che hai incontrato sono già state studiate tutte.")
	elif Prison.is_known(Prison.held()[0]):
		lines.append("Puoi farlo studiare ancora, per un'altra famiglia: ha meno da dire, e ci vogliono %d ore. O consegnarlo: adesso l'ONU lo paga la metà." % int(Prison.hours_needed()))
	if Prison.is_held():
		lines.append("⚠ Finché %s qui, la prossima squadra viene a liberar%s. E se la Cella resta al buio si apre." % (["è", "lo"] if Prison.held().size() == 1 else ["sono", "li"]))
	var known: Array = Prison.state()["known"].map(func(f): return EnemyData.FAMILIES[f]["name"])
	if not known.is_empty():
		lines.append("Già studiati (+%d%% di danni): %s." % [roundi(Prison.STUDY_BONUS * 100), ", ".join(known)])
	return "\n".join(lines)
