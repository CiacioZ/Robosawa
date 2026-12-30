# assault_panel.gd - La partenza per l'assalto finale (2026-12-30)
# Prima di decidere si vede con che cosa si parte: la macchina e il Cantiere, le navi mandate dalle
# regioni, il Robot e i Piloti, l'Energia e i carichi, il rischio che il rivale tradisca. Quello che non
# va è segnato, con che cosa fare. Il gioco è in pausa finché non si sceglie.
class_name AssaultPanel
extends Control

signal launched

const WIDTH := 880.0

var fleet := FleetView.new()
var launch := Button.new()
var wait := Button.new()
var _title := Label.new()
var _cards := GridContainer.new()
var _note := Label.new()


static func create(parent: Control) -> AssaultPanel:
	var panel := AssaultPanel.new()
	panel.name = "AssaultPanel"
	parent.add_child(panel)
	return panel


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(UiPalette.INK, 0.7)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", RobosawaTheme.window_style(Vector2(20, 14)))
	center.add_child(frame)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.add_theme_constant_override("separation", 10)
	frame.add_child(box)
	_title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	_title.add_theme_font_size_override("font_size", 28)
	box.add_child(_title)
	var sky := Control.new()
	sky.custom_minimum_size = Vector2(WIDTH, 216)
	sky.clip_contents = true
	sky.add_child(fleet)
	box.add_child(sky)
	_cards.columns = 2
	_cards.add_theme_constant_override("h_separation", 10)
	_cards.add_theme_constant_override("v_separation", 8)
	box.add_child(_cards)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	box.add_child(foot)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_note.add_theme_font_size_override("font_size", 14)
	foot.add_child(_note)
	wait.text = "Non ancora"
	wait.custom_minimum_size = Vector2(150, 46)
	wait.focus_mode = Control.FOCUS_NONE
	wait.pressed.connect(close)
	foot.add_child(wait)
	launch.text = "LANCIA L'ASSALTO"
	launch.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON
	launch.custom_minimum_size = Vector2(240, 46)
	launch.focus_mode = Control.FOCUS_NONE
	launch.add_theme_font_size_override("font_size", 18)
	launch.pressed.connect(func():
		close()
		launched.emit())
	foot.add_child(launch)


func is_open() -> bool:
	return visible


## Mostra la partenza. Se il conto alla rovescia è finito non si va noi: è l'Imperatore che viene.
func open() -> void:
	refresh()
	visible = true
	move_to_front()
	Audio.play("squillo_dramma")
	get_tree().paused = true


func close() -> void:
	if visible:
		visible = false
		get_tree().paused = false


func refresh() -> void:
	var going := FinalAssault.we_go()
	_title.text = "L'ASSALTO FINALE" if going else "L'IMPERATORE ESCE DAL VARCO"
	launch.text = "LANCIA L'ASSALTO" if going else "LANCIA IL ROBOT"
	fleet.regions = FinalAssault.ships()
	fleet.ships = GameState.robot.get_required_pilots() - _grounded().size()
	fleet.with_support = SupportShip.flies()
	UiBits.clear(_cards)
	for card: Dictionary in FinalAssault.report(_grounded()):
		_cards.add_child(_card(card))
	_note.text = ("Se va male: Panico +%d in tutte le regioni, e si può riprovare dopo %d minuti. La macchina resta carica, ma con più Panico arrivano meno navi." % [
		StoryData.FINAL_FAIL_PANIC, roundi(StoryData.FINAL_RETRY_CYCLES * ResourceManager.BASE_PRODUCTION_INTERVAL / 60.0)]) if going \
		else "Viene lui da noi, e non ci sarà un'altra occasione: se perdi, la Terra cade."


func _grounded() -> Array:
	return ScrambleTime.compute()["pilots"].filter(func(p): return p["grounded"] != "")


## Una scheda: { icon, title, text, state: 1 va bene, 0 si può migliorare, -1 non va, bar: 0-1 facoltativa }.
func _card(data: Dictionary) -> PanelContainer:
	var color: Color = { 1: UiPalette.GOOD, 0: UiPalette.WARNING, -1: UiPalette.DANGER }[data["state"]]
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", RobosawaTheme.panel_style(UiPalette.BORDER, Vector2(12, 9)))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2((WIDTH - 10.0) / 2.0, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)
	var head := Label.new()
	head.text = "%s  %s" % [data["icon"], data["title"]]
	head.add_theme_font_override("font", CombatLook.TEXT_BOLD)
	head.add_theme_font_size_override("font_size", 16)
	head.add_theme_color_override("font_color", color)
	box.add_child(head)
	if data.has("bar"):
		var bar := ProgressBar.new()
		bar.max_value = 1.0
		bar.step = 0.0
		bar.value = data["bar"]
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 14)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("fill", RobosawaTheme.bar_fill(color))
		box.add_child(bar)
	var text := Label.new()
	text.text = data["text"]
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2((WIDTH - 60.0) / 2.0, 0)
	text.add_theme_font_size_override("font_size", 14)
	box.add_child(text)
	return panel


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close()
	get_viewport().set_input_as_handled()
