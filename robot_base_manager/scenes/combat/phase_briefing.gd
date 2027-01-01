# phase_briefing.gd - Istruzioni in sovraimpressione prima di una fase del combattimento
# (richiesta dell'utente, 2026-11-21): prima si dice cosa fare, a cosa stare attenti e
# quali tasti usare, poi si gioca. Finché è aperta la fase resta ferma (la fase controlla
# is_open()); si chiude con «Inizia», Spazio o Invio. «Non mostrare più» vale per quella
# fase (UiSettings); il pulsante «❔ Istruzioni» delle fasi la riapre a richiesta.
# I testi sono in CombatBriefings.
class_name PhaseBriefing
extends Control

signal closed

## Larghezza del riquadro: quanto la finestra permette, tra questi due valori.
## Comandi e consigli stanno su due colonne, così tutto entra in altezza.
const MAX_WIDTH := 1160.0
const MIN_WIDTH := 700.0
const KEYCAP_WIDTH := 150.0
const LOOK_HEIGHT := 190.0

var phase := ""
var _data := {}
var _next := []                # le pagine che si leggono dopo questa
var _cm: CombatManager
var _panel: PanelContainer
var _dont_show: CheckBox
var _start_button: Button
var _content: VBoxContainer
## Solo i testi scorrono, se la finestra è troppo bassa: «Inizia» resta sempre visibile
var _scroll: ScrollContainer
var _footer: Control


## Crea la sovraimpressione (nascosta) sopra a tutta la fase.
static func create(parent: Control) -> PhaseBriefing:
	var briefing := PhaseBriefing.new()
	briefing.name = "PhaseBriefing"
	parent.add_child(briefing)
	return briefing


## Aiuto rapido: il pulsante «❔ Istruzioni» da mettere nella barra della fase.
static func make_help_button(action: Callable) -> Button:
	var btn := Button.new()
	btn.name = "HelpButton"
	btn.text = "Istruzioni"
	btn.tooltip_text = "Rileggi cosa fare in questa fase e quali tasti usare (il gioco si ferma)"
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(action)
	return btn


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(UiPalette.INK, 0.8)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	_panel = panel
	panel.add_theme_stylebox_override("panel", RobosawaTheme.window_style(Vector2(22, 18)))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_content)
	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	box.add_child(footer)
	_footer = footer
	footer.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	footer.add_child(row)
	_dont_show = CheckBox.new()
	_dont_show.text = "Non mostrarle più prima di questa fase"
	_dont_show.tooltip_text = "Potrai sempre rileggerle col pulsante «❔ Istruzioni»"
	_dont_show.focus_mode = Control.FOCUS_NONE
	_dont_show.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_dont_show)
	_start_button = Button.new()
	_start_button.name = "StartButton"
	_start_button.text = "▶  Inizia  (Spazio)"
	_start_button.custom_minimum_size = Vector2(220, 44)
	_start_button.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON
	_start_button.add_theme_font_size_override("font_size", 18)
	_start_button.pressed.connect(start)
	row.add_child(_start_button)


func _ready() -> void:
	get_viewport().size_changed.connect(func():
		if visible and not _data.is_empty():
			_fill(_data))


func is_open() -> bool:
	return visible


## Mostra le istruzioni della fase (CombatBriefings.PHASES). Se il giocatore le ha
## nascoste non compaiono, a meno di force (pulsante «❔ Istruzioni»). Ritorna se è aperta.
func show_phase(phase_id: String, cm: CombatManager, force: bool = false) -> bool:
	if not force and not UiSettings.briefing_enabled(phase_id):
		return false
	var data := CombatBriefings.get_briefing(phase_id, cm)
	if data.is_empty():
		return false
	phase = phase_id
	if cm != null and cm.plan != null and phase_id in cm.plan.introduces and not force:
		data["title"] = "NOVITÀ · " + data["title"]
	_data = data
	_fill(data)
	_dont_show.button_pressed = not UiSettings.briefing_enabled(phase_id)
	_dont_show.modulate.a = 0.0 if phase_id in CombatBriefings.ONCE else 1.0
	_dont_show.mouse_filter = Control.MOUSE_FILTER_IGNORE if phase_id in CombatBriefings.ONCE else Control.MOUSE_FILTER_STOP
	visible = true
	move_to_front()
	_start_button.grab_focus()
	return true


## Più pagine, una dopo l'altra; quelle che il giocatore ha nascosto si saltano.
func show_all(phases: Array, cm: CombatManager) -> void:
	_cm = cm
	_next = phases.duplicate()
	while not _next.is_empty():
		if show_phase(_next.pop_front(), cm):
			return


## Chiude le istruzioni: la fase riparte, se non c'è un'altra pagina da leggere.
func start() -> void:
	if not visible:
		return
	if phase not in CombatBriefings.ONCE:
		UiSettings.set_briefing_enabled(phase, not _dont_show.button_pressed)
	visible = false
	show_all(_next, _cm)
	if not visible:
		closed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	# Mentre le istruzioni sono aperte i tasti non arrivano alla fase
	if event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		start()
	get_viewport().set_input_as_handled()


func _fill(data: Dictionary) -> void:
	for child in _content.get_children():
		child.queue_free()
	var width := clampf(get_viewport_rect().size.x - 60.0, MIN_WIDTH, MAX_WIDTH)
	var inner := width - 44.0 - 12.0   # margini e posto per la barra di scorrimento
	var left := floorf(inner * 0.47)
	var right := inner - left - 28.0
	_panel.custom_minimum_size = Vector2(width, 0)
	var accent: Color = UiPalette.ACCENT
	var title := Label.new()
	title.text = data["title"]
	title.add_theme_font_size_override("font_size", 26)
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	title.add_theme_color_override("font_color", accent)
	_content.add_child(title)
	_content.add_child(_paragraph(data["goal"], 17, inner))
	if data.has("about"):
		_content.add_child(_about(data["about"], inner))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	_content.add_child(columns)
	# Sinistra: i comandi
	var keys_box := VBoxContainer.new()
	keys_box.add_theme_constant_override("separation", 8)
	keys_box.custom_minimum_size = Vector2(left, 0)
	columns.add_child(keys_box)
	keys_box.add_child(_heading(data.get("keys_title", "COMANDI"), accent))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	for pair in data["keys"]:
		grid.add_child(_keycap(pair[0]))
		grid.add_child(_paragraph(pair[1], 15, left - KEYCAP_WIDTH - 12.0))
	keys_box.add_child(grid)
	# Destra: a cosa stare attenti
	var tips_box := VBoxContainer.new()
	tips_box.add_theme_constant_override("separation", 6)
	tips_box.custom_minimum_size = Vector2(right, 0)
	columns.add_child(tips_box)
	if data.has("look"):
		tips_box.add_child(_window(data["look"], right))
	else:
		tips_box.add_child(_heading(data.get("tips_title", "ATTENZIONE A"), accent))
	for tip in data["tips"]:
		tips_box.add_child(_paragraph("•  " + tip, 15, right))
	_fit_height.call_deferred()


## Altezza della parte che scorre: tutto il testo se entra nella finestra, altrimenti
## quanto resta tolti i margini e la barra con «Inizia».
func _fit_height() -> void:
	_scroll.custom_minimum_size.y = 0.0
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var room := get_viewport_rect().size.y - 40.0 - 44.0 - 12.0 - _footer.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = maxf(minf(_content.get_combined_minimum_size().y, room), 120.0)


## La finestra della prima volta: le navi nuove che si combattono da sole, o il mostro nel suo paesaggio.
func _window(look: Dictionary, width: float) -> Control:
	var window := Control.new()
	window.custom_minimum_size = Vector2(width, LOOK_HEIGHT if get_viewport_rect().size.y >= 640.0 else LOOK_HEIGHT * 0.75)
	window.clip_contents = true
	if look["what"] == "navi":
		var ships := FirstLook.new()
		window.add_child(ships)
		ships.show_ships(look["encounter"])
	else:
		var place := PlaceView.new()
		window.add_child(place)
		place.show_place(WorldManager.defending(), look["encounter"], true)
	return window


## Il riquadro sulla famiglia del mostro, quando ha regole sue: [nome, che cosa cambia].
func _about(about: Array, width: float) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", RobosawaTheme.keycap_style(UiPalette.RAISED, UiPalette.WARNING))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	card.add_child(box)
	box.add_child(_heading("CHI HAI DAVANTI: %s" % (about[0] as String).to_upper(), UiPalette.WARNING))
	box.add_child(_paragraph(about[1], 16, width - 30.0))
	return card


func _heading(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", color.lightened(0.2))
	label.theme_type_variation = RobosawaTheme.HEADER_LABEL
	return label


func _paragraph(text: String, font_size: int, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(width, 0)
	label.add_theme_font_size_override("font_size", font_size)
	return label


## Il tasto in un riquadro, come sulla tastiera.
func _keycap(text: String) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cap.add_theme_stylebox_override("panel", RobosawaTheme.keycap_style(UiPalette.RAISED, UiPalette.BORDER_LIGHT))
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 16)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(label)
	cap.custom_minimum_size = Vector2(KEYCAP_WIDTH, 0)
	return cap
