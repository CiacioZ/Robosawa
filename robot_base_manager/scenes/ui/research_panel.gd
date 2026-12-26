# research_panel.gd - Pannello Ricerca: albero tecnologico, rottami e analisi in corso
# Si costruisce da TechData.TECHS: una colonna per ramo comune più quella della Tesi
# della partita, una scheda per tecnologia con stato, effetto, requisiti e pulsante
# per avviare l'analisi.
extends PanelContainer

signal closed
signal research_started(tech_id: String)
signal project_stage_requested

@onready var scraps_label := $VBox/ScrapsLabel
@onready var columns := $VBox/Scroll/Columns
@onready var close_button := $VBox/Header/CloseButton


func _ready() -> void:
	close_button.pressed.connect(func(): closed.emit())


func refresh() -> void:
	_refresh_scraps()
	_refresh_project()
	for child in columns.get_children():
		child.queue_free()
	for branch in TechData.Branch.values():
		columns.add_child(_column(TechData.BRANCH_NAMES[branch], TechData.branch_techs(branch)))
	var thesis_techs := TechData.thesis_techs(GameState.energy_type)
	if not thesis_techs.is_empty():
		var column := _column("⚛ Tesi %s" % GameData.ENERGY_NAMES[GameState.energy_type], thesis_techs)
		column.name = "ThesisColumn"
		columns.add_child(column)


func _column(title_text: String, tech_ids: Array) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	for tech_id in tech_ids:
		column.add_child(_tech_card(tech_id))
	return column


## Atto III: il Progetto Finale si costruisce nei Laboratori liberi dalla ricerca.
func _refresh_project() -> void:
	var box: Control = get_node_or_null("VBox/Project")
	if box != null:
		# Via subito dall'albero: il nuovo riquadro deve poter riprendere il nome "Project"
		$VBox.remove_child(box)
		box.queue_free()
	if StoryManager.act() != 3:
		return
	var project := HBoxContainer.new()
	project.name = "Project"
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var story: Dictionary = GameState.story
	label.text = "☄ Progetto Finale — %s: fase %d/%d" % [StoryManager.project_name(), story["project_stage"], StoryData.PROJECT_STAGES]
	if story["project_active"]:
		label.text += " (in costruzione: %d%%)" % int(story["project_progress"] / StoryData.PROJECT_CYCLES * 100)
	project.add_child(label)
	if not StoryManager.project_complete():
		var cost := StoryManager.stage_cost(story["project_stage"] + 1)
		var btn := Button.new()
		btn.text = "Avvia fase %d (%d⚡ %d⚙️ %d💾)" % [story["project_stage"] + 1, cost["energia"], cost["leghe"], cost["dati"]]
		var blocker := StoryManager.stage_blocker()
		btn.disabled = blocker != ""
		btn.tooltip_text = blocker
		btn.pressed.connect(func(): project_stage_requested.emit())
		project.add_child(btn)
	$VBox.add_child(project)
	$VBox.move_child(project, 1)


func _refresh_scraps() -> void:
	if GameState.scraps.is_empty():
		scraps_label.text = "Rottami: nessuno. Ogni vittoria ne lascia uno."
		return
	var names: Array[String] = []
	for scrap in GameState.scraps:
		names.append(ResearchManager.scrap_name(scrap))
	scraps_label.text = "Rottami: " + ", ".join(names)


func _tech_card(tech_id: String) -> Control:
	var tech: Dictionary = TechData.TECHS[tech_id]
	var card := PanelContainer.new()
	var box := VBoxContainer.new()
	card.add_child(box)

	var header := Label.new()
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var status := ""
	if ResearchManager.has(tech_id):
		status = "✅ "
		header.add_theme_color_override("font_color", UiPalette.GOOD)
	elif ResearchManager.is_in_progress(tech_id):
		status = "🔬 "
		header.add_theme_color_override("font_color", UiPalette.INFO)
	header.text = "%s%s (grado %d)" % [status, tech["name"], tech["tier"]]
	box.add_child(header)

	var effect := Label.new()
	effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effect.add_theme_font_size_override("font_size", 13)
	effect.text = tech["effect"]
	box.add_child(effect)

	if ResearchManager.has(tech_id):
		return card
	if ResearchManager.is_in_progress(tech_id):
		var progress := Label.new()
		progress.add_theme_font_size_override("font_size", 13)
		for lab_id in GameState.research:
			if GameState.research[lab_id]["tech"] == tech_id:
				progress.text = "In analisi nel Laboratorio (ID %d): %d%%" % [lab_id, int(ResearchManager.progress_ratio(lab_id) * 100)]
		box.add_child(progress)
		return card

	var button := Button.new()
	var blocker := ResearchManager.blocker(tech_id)
	button.text = "Analizza (%d💾, %d s)" % [TechData.get_dati_cost(tech_id),
		TechData.get_cycles(tech_id) * ResourceManager.BASE_PRODUCTION_INTERVAL]
	button.disabled = blocker != ""
	button.tooltip_text = blocker if blocker != "" else "Usa un %s" % ResearchManager.scrap_name(
		{ "type": tech["branch"], "level": TechData.get_scrap_level(tech_id) })
	button.pressed.connect(func(): research_started.emit(tech_id))
	box.add_child(button)
	if blocker != "":
		var why := Label.new()
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.add_theme_font_size_override("font_size", 12)
		why.add_theme_color_override("font_color", UiPalette.MUTED)
		why.text = blocker
		box.add_child(why)
	return card
