# guide_panel.gd - La striscia sopra la mappa: tutorial e consigli (2026-12-27)
# Un titolo, che cosa fare, perché; «Ho capito» quando non c'è niente da fare, e la pagina
# del manuale che approfondisce. I testi li danno TutorialManager e AdvisorManager.
class_name GuidePanel
extends PanelContainer

var title := Label.new()
var what := Label.new()            # che cosa fare
var why := Label.new()             # perché, e come funziona
var ok := Button.new()
var more := Button.new()
var skip := Button.new()
var page := "inizio"               # pagina del manuale da aprire con «Approfondisci»


func _init() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	row.add_child(texts)
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	title.name = "Title"
	what.name = "What"
	why.name = "Why"
	for label in [title, what, why]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.add_child(label)
	what.add_theme_color_override("font_color", UiPalette.HIGHLIGHT)
	why.add_theme_font_size_override("font_size", 14)
	var buttons := VBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 4)
	row.add_child(buttons)
	ok.name = "OkButton"
	ok.text = "Ho capito"
	ok.theme_type_variation = &"PrimaryButton"
	more.name = "MoreButton"
	more.text = "📖 Approfondisci"
	skip.name = "SkipButton"
	for b in [ok, more, skip]:
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		buttons.add_child(b)


## info: non c'è niente da fare, solo da leggere.
func show_guide(heading: String, action: String, reason: String, manual_page: String, info: bool, skip_text: String) -> void:
	title.text = heading
	what.text = action
	what.visible = action != ""
	why.text = reason
	why.visible = reason != ""
	page = manual_page
	ok.visible = info
	skip.text = skip_text
