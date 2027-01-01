# parts_box.gd - I ricambi, nel riquadro del Magazzino (2026-12-31)
# Quanti ce ne sono, a che punto è quello in Officina (o perché non se ne fanno), e se il Robot se li
# monta da solo quando torna rotto. Le regole sono in SpareParts.
class_name PartsBox
extends VBoxContainer

var resource_manager: ResourceManager
var stock_label := Label.new()
var now_label := Label.new()
var bar := ProgressBar.new()
var auto := CheckBox.new()


func _init() -> void:
	name = "PartsBox"
	add_theme_constant_override("separation", 5)
	var title := Label.new()
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	title.text = "RICAMBI"
	add_child(title)
	add_child(stock_label)
	bar.max_value = 1.0
	bar.step = 0.001
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	add_child(bar)
	for label: Label in [stock_label, now_label]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 60
	now_label.theme_type_variation = RobosawaTheme.MUTED_LABEL
	add_child(now_label)
	auto.name = "Auto"
	auto.text = "Il Robot che torna rotto se li monta da solo"
	auto.tooltip_text = "Se lo spegni decidi tu, dal pannello del Robot, e puoi tenerli per la base"
	auto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	auto.toggled.connect(func(on: bool): GameState.parts["auto"] = on)
	add_child(auto)
	add_child(HSeparator.new())


func refresh() -> void:
	stock_label.text = "📦 %s" % SpareParts.describe()
	auto.set_pressed_no_signal(GameState.parts["auto"])
	bar.visible = SpareParts.stock() < SpareParts.capacity()
	bar.value = float(GameState.parts["work"]) / SpareParts.WORK
	now_label.text = "%s\nOgnuno rimette a posto un quinto del Robot, oppure una stanza rovinata, o il pozzo di un hangar: basta cliccarla." % status(resource_manager)


## A che punto è il prossimo, o perché adesso non se ne fanno.
static func status(rm: ResourceManager) -> String:
	if SpareParts.is_shut():
		return "%s: per ora non si prende e non si mette niente." % SpareParts.why_shut()
	if SpareParts.stock() >= SpareParts.capacity():
		return "È pieno: l'Officina non ne fa altri%s." % ("" if SpareParts.room().level >= SpareParts.room().max_level else ". Potenziandolo ce ne stanno %d in più" % SpareParts.PER_LEVEL)
	if rm == null:
		return ""
	var idle := ProjectText.workshop_problem(rm)
	if idle != "":
		return UiBits.sentence(idle) + "."
	if not SpareParts.wants():
		return "Uno costa %d⚙️, e le ultime %d Leghe non si toccano: per ora sono troppo poche." % [SpareParts.METAL, SpareParts.KEEP]
	var rate := 0.0
	for job: Dictionary in rm.parts_crew():
		rate += job["rate"]
	if rate <= 0.0:
		return "L'Officina %s: poi tocca ai ricambi." % ("fa i blocchi per il Cantiere" if FinalProject.wants_blocks() else \
			"a quest'ora è vuota, non c'è nessuno di turno" if rm.workshop_crew().is_empty() else "ha altro da fare")
	var left: int = SpareParts.WORK - GameState.parts["work"]
	return "L'Officina ne sta facendo uno (%d⚙️): ancora circa %d s." % [SpareParts.METAL, ceili(left / rate) * int(ResourceManager.BASE_PRODUCTION_INTERVAL)]
