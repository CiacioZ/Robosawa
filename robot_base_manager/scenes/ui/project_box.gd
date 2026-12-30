# project_box.gd - Il Progetto Finale nel riquadro del Cantiere (2026-12-30)
# Le tre fasi con la loro barra, che cosa sta succedendo o che cosa manca, e i comandi: prima i
# blocchi in Officina, la carica, la dorsale. Le regole sono in FinalProject, le parole in ProjectText.
class_name ProjectBox
extends VBoxContainer

signal charge_requested(on: bool)
signal line_requested

var resource_manager: ResourceManager
var power_manager: PowerManager
var now_label := Label.new()
var first := CheckButton.new()
var charge_button := Button.new()
var line_button := Button.new()
var _title := Label.new()
var _count := Label.new()
var _rows: Array[Dictionary] = []      # una per fase: { title, state, bar }


func _init() -> void:
	name = "ProjectBox"
	add_theme_constant_override("separation", 5)
	_title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	add_child(_title)
	_count.theme_type_variation = RobosawaTheme.MUTED_LABEL
	add_child(_count)
	for i in FinalProject.PHASES:
		add_child(_row(i + 1))
	now_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	now_label.custom_minimum_size.x = 60
	add_child(now_label)
	first.text = "Officina: prima i blocchi, poi il Robot"
	first.tooltip_text = "Chi fa un blocco intanto non ripara il Robot. Spento, i blocchi li fa chi non ha più niente da riparare né carichi da preparare."
	first.toggled.connect(func(on: bool):
		GameState.project["first"] = on
		refresh())
	add_child(first)
	var buttons := HFlowContainer.new()
	add_child(buttons)
	charge_button.name = "ChargeButton"
	charge_button.pressed.connect(func(): charge_requested.emit(not GameState.project["charging"]))
	buttons.add_child(charge_button)
	line_button.name = "LineButton"
	line_button.pressed.connect(func(): line_requested.emit())
	buttons.add_child(line_button)
	add_child(HSeparator.new())


func _row(which: int) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := Label.new()
	head.add_child(title)
	var state := Label.new()
	state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	state.clip_text = true
	state.theme_type_variation = RobosawaTheme.MUTED_LABEL
	head.add_child(state)
	var gap := Control.new()               # la barra di scorrimento del riquadro sta proprio accanto
	gap.custom_minimum_size.x = 2
	head.add_child(gap)
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.001
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	box.add_child(bar)
	_rows.append({ "title": title, "state": state, "bar": bar, "box": box })
	return box


## grid: l'ultimo rapporto della rete (PowerManager.update_grid), per sapere perché manca la corrente.
func refresh(grid := {}) -> void:
	if not visible:
		return
	_title.text = StoryManager.project_name().to_upper()
	_count.text = "☄ %s" % ProjectText.gate()
	var at := FinalProject.phase()
	for i in _rows.size():
		var row := _rows[i]
		var which := i + 1
		row["title"].text = "%s %s" % ["✅" if which < at else "▶" if which == at else "  ", ProjectText.phase_title(which)]
		row["state"].text = "" if which > at else ProjectText.phase_state(which)
		row["bar"].value = FinalProject.progress(which)
		row["bar"].add_theme_stylebox_override("fill", RobosawaTheme.bar_fill(UiPalette.GOOD if which < at else UiPalette.WARNING))
		row["box"].modulate.a = 0.5 if which > at else 1.0
	var now := ProjectText.now(resource_manager, power_manager, grid)
	now_label.text = now["text"]
	if now["blocked"]:
		now_label.add_theme_color_override("font_color", UiPalette.WARNING)
	else:
		now_label.remove_theme_color_override("font_color")
	first.visible = at == 1
	first.set_pressed_no_signal(GameState.project["first"])
	_refresh_charge(at)
	_refresh_link(grid)


func _refresh_charge(at: int) -> void:
	charge_button.visible = at == 3
	line_button.visible = false
	if at != 3 or FinalProject.site() == null:
		return
	var charging: bool = GameState.project["charging"]
	var need := FinalProject.needed_kw()
	var site := FinalProject.site()
	var enough := power_manager.spare_for(site.id, need) >= need - PowerNet.EPS
	charge_button.text = "⏸ Ferma la carica" if charging else "⚡ Carica (%d kW)" % FinalProject.CHARGE_KW
	charge_button.disabled = not charging and (not site.powered or not enough)
	charge_button.tooltip_text = "Libera la corrente: la carica fatta resta." if charging else \
		"Il Cantiere assorbe %d kW finché la macchina non è carica. Se ne mancano si ferma lui, non le altre stanze." % FinalProject.CHARGE_KW
	# La linea può non bastare più anche a carica cominciata: un guasto, o una stanza in più sullo stesso ramo
	if enough or not site.is_active or FinalProject.is_dark() or not Wiring.required:
		return
	var plan := power_manager.plan_feed(site.id, need)
	line_button.visible = true
	line_button.disabled = plan["error"] != ""
	line_button.text = "🔌 Tira una dorsale" if plan["error"] != "" else "🔌 Tira una dorsale (%d⚙️)" % plan["cost"]
	line_button.tooltip_text = plan["error"] if plan["error"] != "" else \
		"Una linea robusta dal Cantiere fino a un Generatore: porterà %d kW in più%s. Per scegliere tu dove passa apri l'impianto (E)." % [
		plan["kw"], "" if plan["kw"] >= need - PowerNet.EPS else ", poi ne servirà un'altra"]


## Prima di tutto il Cantiere va collegato: il pulsante è anche qui, senza cercarlo in fondo al riquadro.
func _refresh_link(grid: Dictionary) -> void:
	var site := FinalProject.site()
	if site == null or not Wiring.required or not site.is_active or GameState.project["charging"] \
			or grid.get("why", {}).get(site.id, "") not in ["staccata", "linea"]:
		return
	var plan := power_manager.plan_connection(site.id)
	line_button.visible = true
	line_button.disabled = plan["error"] != ""
	line_button.text = "🔌 Collega" if plan["error"] != "" else "🔌 Collega (%d⚙️)" % plan["cost"]
	line_button.tooltip_text = plan["error"] if plan["error"] != "" else \
		"Tira la linea più corta fino alla corrente. Per scegliere tu dove passa apri l'impianto (E)."
