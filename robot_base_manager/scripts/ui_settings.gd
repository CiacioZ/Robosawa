# ui_settings.gd - Dimensione dell'interfaccia (2026-11-21)
# La finestra si adatta da sola allo schermo (stretch "canvas_items" in project.godot:
# l'interfaccia è disegnata per 1280×720 e si ingrandisce con la finestra). Sopra a
# questo il giocatore può scegliere una scala, salvata in user://settings.cfg (dove si
# ricordano anche le istruzioni dei combattimenti da non mostrare più, vedi PhaseBriefing):
# menu "Aa" nella barra in alto e nella schermata iniziale, oppure Cmd/Ctrl + e Cmd/Ctrl −
# (Cmd/Ctrl 0 torna al 100%).
# Sugli schermi Retina (scala dello schermo 2) una finestra di 1280×720 pixel sarebbe
# grande la metà: all'avvio la si porta a 1280×720 punti, se lo schermo lo permette.
extends Node

signal scale_changed(value: float)

const SETTINGS_PATH := "user://settings.cfg"
const BASE_SIZE := Vector2i(1280, 720)
const SCALES := [0.8, 0.9, 1.0, 1.1, 1.25]
const DEFAULT_SCALE := 1.0
## Quota massima dello schermo utilizzabile che la finestra occupa all'avvio
const MAX_SCREEN_SHARE := 0.92
## Spazio minimo (in unità dell'interfaccia) perché le tre colonne della base non si
## sovrappongano: oltre, la scala scelta viene ridotta finché la finestra non si allarga
const MIN_LAYOUT := Vector2(1024, 576)

var ui_scale := DEFAULT_SCALE
## Istruzioni prima delle fasi del combattimento (PhaseBriefing): quelle da non mostrare più.
## Senza schermo (test, simulatore) non compaiono, a meno di accenderle per un test.
var briefings_in_headless := false
## File delle impostazioni (i test ne usano uno loro, per non toccare quello del giocatore)
var settings_path := SETTINGS_PATH
var _hidden_briefings: Array = []
## Scala applicata davvero: ui_scale, ridotta se la finestra è troppo piccola
var effective_scale := DEFAULT_SCALE


func _ready() -> void:
	RenderingServer.set_default_clear_color(UiPalette.BG)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var config := ConfigFile.new()
	if config.load(settings_path) == OK:
		ui_scale = _nearest(float(config.get_value("ui", "scale", DEFAULT_SCALE)))
		_hidden_briefings = config.get_value("ui", "hidden_briefings", [])
	if DisplayServer.get_name() != "headless":
		_fit_window_to_screen()
	get_tree().root.size_changed.connect(_apply)
	_apply()


## Imposta la scala dell'interfaccia (arrotondata alla più vicina di SCALES) e la salva.
func set_ui_scale(value: float) -> void:
	ui_scale = _nearest(value)
	_apply()
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value("ui", "scale", ui_scale)
	config.save(settings_path)


## Vero se le istruzioni della fase vanno mostrate prima che cominci.
func briefing_enabled(phase: String) -> bool:
	if DisplayServer.get_name() == "headless" and not briefings_in_headless:
		return false
	return phase not in _hidden_briefings


## Mostra o nasconde d'ora in poi le istruzioni della fase (salvato in settings_path).
func set_briefing_enabled(phase: String, enabled: bool) -> void:
	if enabled:
		_hidden_briefings.erase(phase)
	elif phase not in _hidden_briefings:
		_hidden_briefings.append(phase)
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value("ui", "hidden_briefings", _hidden_briefings)
	config.save(settings_path)


## Scala precedente o successiva in SCALES (step = -1 o +1).
func step_ui_scale(step: int) -> void:
	var i := SCALES.find(ui_scale)
	set_ui_scale(SCALES[clampi(i + step, 0, SCALES.size() - 1)])


## Testo del menu: "Aa 125%" (solo "Aa" nella versione compatta).
static func label(value: float, compact: bool = false) -> String:
	return "Aa" if compact else "Aa %d%%" % roundi(value * 100)


## La scala più grande che lascia almeno MIN_LAYOUT di spazio nella finestra.
static func max_scale_for(window: Vector2) -> float:
	var stretch := minf(window.x / BASE_SIZE.x, window.y / BASE_SIZE.y)
	if stretch <= 0.0:
		return DEFAULT_SCALE
	return minf(window.x / (stretch * MIN_LAYOUT.x), window.y / (stretch * MIN_LAYOUT.y))


## Menu a tendina con le scale disponibili, da mettere in una barra. compact: solo
## "Aa" (la barra in alto è già piena), la scala è nel tooltip e nel menu.
func make_menu_button(compact: bool = false) -> MenuButton:
	var button := MenuButton.new()
	button.flat = false
	var popup := button.get_popup()
	for i in SCALES.size():
		popup.add_radio_check_item("%d%%" % roundi(SCALES[i] * 100), i)
	popup.id_pressed.connect(func(id): set_ui_scale(SCALES[id]))
	var update := func(_value: float):
		button.text = label(effective_scale, compact)
		if effective_scale < ui_scale and not compact:
			button.text += " (max)"
		button.tooltip_text = "Dimensione dell'interfaccia: %d%% (Cmd/Ctrl + e −)" % roundi(effective_scale * 100) + (
			"\nScelta: %d%%. Allarga la finestra per ingrandire ancora." % roundi(ui_scale * 100)
			if effective_scale < ui_scale else "")
		for i in SCALES.size():
			popup.set_item_checked(i, is_equal_approx(SCALES[i], ui_scale))
	update.call(ui_scale)
	scale_changed.connect(update)
	return button


func _shortcut_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and event.is_command_or_control_pressed()):
		return
	match event.keycode:
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			step_ui_scale(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			step_ui_scale(-1)
		KEY_0, KEY_KP_0:
			set_ui_scale(DEFAULT_SCALE)
		_:
			return
	get_viewport().set_input_as_handled()


func _apply() -> void:
	var root := get_tree().root
	effective_scale = ui_scale
	if DisplayServer.get_name() != "headless":
		effective_scale = clampf(ui_scale, SCALES[0], maxf(SCALES[0], max_scale_for(Vector2(root.size))))
	if not is_equal_approx(root.content_scale_factor, effective_scale):
		root.content_scale_factor = effective_scale
	scale_changed.emit(ui_scale)


func _nearest(value: float) -> float:
	var best: float = SCALES[0]
	for s in SCALES:
		if absf(s - value) < absf(best - value):
			best = s
	return best


## Finestra di 1280×720 punti sugli schermi ad alta densità (se Godot non l'ha già
## ingrandita), senza uscire dallo schermo utilizzabile.
func _fit_window_to_screen() -> void:
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	var screen := DisplayServer.window_get_current_screen()
	var screen_scale := DisplayServer.screen_get_scale(screen)
	var current := DisplayServer.window_get_size()
	if screen_scale <= 1.0 or current.x > BASE_SIZE.x:
		return
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var target := Vector2(BASE_SIZE) * screen_scale
	var fit := minf(1.0, minf(usable.size.x * MAX_SCREEN_SHARE / target.x, usable.size.y * MAX_SCREEN_SHARE / target.y))
	var size := Vector2i(target * fit)
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(usable.position + (usable.size - size) / 2)
