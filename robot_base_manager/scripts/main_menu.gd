# main_menu.gd - Menu principale (2026-11-21): Nuova partita, Carica partita, Opzioni, Esci.
# La partita si salva da sola (vedi BaseView), una per file: «Carica partita» le elenca
# dalla più recente, con Carica ed Elimina. «Opzioni»: dimensione dell'interfaccia e
# istruzioni prima delle fasi del combattimento (UiSettings).
extends Control

const SETUP_SCENE := "res://scenes/setup_screen.tscn"
## Logo del menu: dal 2026-11-22 quello in pixel art. La versione vettoriale resta nel
## progetto: per rimetterla basta LOGO := LOGO_VECTOR.
const LOGO_PIXEL := "res://assets/branding/robosawa_logo_pixel.png"
const LOGO_VECTOR := "res://assets/branding/robosawa_logo_transparent.svg"
const LOGO := LOGO_PIXEL
## Larghezza del logo nel menu (in proporzione 3:2), ridotta se la finestra è bassa
const LOGO_WIDTH := 600.0
## Spazio che serve sotto al logo per i quattro pulsanti
const BUTTONS_HEIGHT := 300.0
const BUTTON_ROW := 64.0
## Larghezza di ogni colonna delle Opzioni
const OPTIONS_COLUMN := 440.0
const GAME_SCENE := "res://scenes/base_view.tscn"
const ACTS := ["I", "II", "III"]
## Le partite di prova (tools/crea_prove.gd le prepara). Nell'Atto II l'allarme suona dopo TRIAL_WAIT cicli, la
## trivella arriva dopo TRIAL_RAID
const TRIALS := "res://tools/prove"
const TRIAL_WAIT := 12
const TRIAL_RAID := 3
const BRIEFING_NAMES := {
	CombatBriefings.SORTITA: "Sortita",
	CombatBriefings.AGGANCIO: "Aggancio",
	CombatBriefings.BOSS: "Scontro col Boss",
	CombatBriefings.FINISHER: "Colpo Finale",
	CombatBriefings.SECOND: "Imperatore, seconda forma",
}

var home: VBoxContainer
var logo: TextureRect
var load_panel: VBoxContainer
var options_panel: VBoxContainer
var trial_panel: VBoxContainer
var load_button: Button
var _save_list: VBoxContainer
var _load_message: Label
var _delete_confirm: ConfirmationDialog
var _pending_delete := ""
## Cambio di scena (i test lo sostituiscono per restare nella scena di prova)
var scene_changer := Callable()


func _ready() -> void:
	Audio.music("titolo")
	var bg := ColorRect.new()
	bg.color = UiPalette.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = RobosawaTheme.on_background()   # il testo dei pannelli sta sullo sfondo
	add_child(center)
	home = _build_home()
	load_panel = _build_load_panel()
	options_panel = _build_options_panel()
	trial_panel = _build_trial_panel()
	for panel in [home, load_panel, options_panel, trial_panel]:
		center.add_child(panel)
	_delete_confirm = ConfirmationDialog.new()
	_delete_confirm.title = "Elimina partita"
	_delete_confirm.ok_button_text = "Elimina"
	_delete_confirm.cancel_button_text = "Annulla"
	_delete_confirm.confirmed.connect(_on_delete_confirmed)
	add_child(_delete_confirm)
	get_viewport().size_changed.connect(_fit_logo)
	_fit_logo()
	show_home()


## Il logo è grande quanto la finestra permette, lasciando posto ai pulsanti. Quello in
## pixel art si ingrandisce di un numero di punti per pixel multiplo di ½ (pixel tutti
## uguali anche sugli schermi Retina).
func _fit_logo() -> void:
	var height := clampf(get_viewport_rect().size.y - BUTTONS_HEIGHT - (BUTTON_ROW if trials_enabled() else 0.0), 180.0, LOGO_WIDTH / 1.5)
	if is_pixel_logo():
		var px := CombatArt.pixel_size(height, logo.texture.get_height())
		logo.custom_minimum_size = Vector2(logo.texture.get_size()) * px
	else:
		logo.custom_minimum_size = Vector2(height * 1.5, height)


func is_pixel_logo() -> bool:
	return logo.texture != null and logo.texture.get_height() <= 256


# --- Schermate ---

func show_home() -> void:
	load_button.disabled = not SaveManager.has_save()
	load_button.tooltip_text = "" if not load_button.disabled else "Nessuna partita salvata"
	_show(home)
	if load_button.disabled:
		home.get_node("NewButton").grab_focus()
	else:
		load_button.grab_focus()


func show_load() -> void:
	_load_message.text = ""
	_refresh_saves()
	_show(load_panel)


func show_options() -> void:
	_show(options_panel)


## Partite di prova (tools/prove): basi già fatte per provare mostri e stanze nuovi e l'Atto III senza rigiocare
## due ore. Solo aprendo il gioco dall'editor: nelle versioni esportate la cartella non c'è.
func show_trials() -> void:
	_show(trial_panel)


static func trials_enabled() -> bool:
	return OS.has_feature("editor") and DirAccess.dir_exists_absolute(TRIALS)


func _show(panel: Control) -> void:
	for p in [home, load_panel, options_panel, trial_panel]:
		p.visible = p == panel


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_ESCAPE and not home.visible:
		show_home()
		get_viewport().set_input_as_handled()


# --- Menu ---

func _build_home() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Home"
	box.add_theme_constant_override("separation", 12)
	# Il logo del gioco (sfondo trasparente fuori dal sole)
	logo = TextureRect.new()
	logo.name = "Logo"
	logo.texture = load(LOGO)
	if is_pixel_logo():
		logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.tooltip_text = "Robosawa"
	box.add_child(logo)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 12)
	box.add_child(gap)
	var new_button := _menu_button("NewButton", "▶   Nuova partita", func(): _go_to(SETUP_SCENE))
	new_button.theme_type_variation = RobosawaTheme.SLANTED_PRIMARY_BUTTON
	box.add_child(new_button)
	load_button = _menu_button("LoadButton", "📂   Carica partita", show_load)
	box.add_child(load_button)
	if trials_enabled():
		var trial := _menu_button("TrialButton", "☄   Partite di prova", show_trials)
		trial.tooltip_text = "Solo nell'editor: basi già fatte, per provare i mostri nuovi, le stanze nuove o l'Atto III"
		box.add_child(trial)
	box.add_child(_menu_button("OptionsButton", "⚙   Opzioni", show_options))
	box.add_child(_menu_button("QuitButton", "🚪   Esci", func(): get_tree().quit()))
	return box


func _menu_button(node_name: String, text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = text
	btn.custom_minimum_size = Vector2(440, 52)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.theme_type_variation = RobosawaTheme.SLANTED_BUTTON
	btn.add_theme_font_size_override("font_size", 20)
	btn.pressed.connect(action)
	return btn


func _panel_title(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = RobosawaTheme.HEADER_LABEL
	label.add_theme_font_size_override("font_size", 30)
	return label


func _back_button() -> Button:
	var btn := Button.new()
	btn.name = "BackButton"
	btn.text = "← Indietro"
	btn.custom_minimum_size = Vector2(160, 44)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn.pressed.connect(show_home)
	return btn


# --- Partite di prova ---

func _build_trial_panel() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "TrialPanel"
	box.custom_minimum_size = Vector2(800, 0)
	box.add_theme_constant_override("separation", 10)
	box.add_child(_panel_title("Partite di prova"))
	box.add_child(_trial_note("Atto II, una base con tutto già costruito. Contro i mostri nuovi l'allarme suona dopo circa un minuto: intanto scegli le armi nel pannello «🤖 Robot», e lì all'allarme si accende anche la diretta TV. Nell'incursione la trivella arriva subito: clicca un intruso e ordina «⛓ Prendetelo vivo»."))
	if trials_enabled():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		box.add_child(row)
		for family: String in EnemyData.SPECIAL:
			row.add_child(_trial_button(family, "%s/mostri.json" % TRIALS, EnemyData.FAMILIES[family]["name"], family))
		row.add_child(_trial_button("incursione", "%s/mostri.json" % TRIALS, "Un'incursione", "incursione"))
		row.add_child(_trial_button("diretta", "%s/mostri.json" % TRIALS, "Una diretta TV", "diretta"))
	box.add_child(_trial_note("Atto III: appena vinto il duello col Robot nero, con la macchina da costruire, oppure davanti al varco, con la macchina carica e l'assalto da lanciare."))
	if trials_enabled():
		var table := GridContainer.new()
		table.columns = 3
		table.add_theme_constant_override("h_separation", 12)
		table.add_theme_constant_override("v_separation", 8)
		box.add_child(table)
		for energy: int in GameData.ENERGY_NAMES:
			var thesis: String = GameData.EnergyType.keys()[energy]
			var label := Label.new()
			label.text = "%s — %s" % [GameData.ENERGY_NAMES[energy], StoryData.PROJECTS[energy]]
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			table.add_child(label)
			for from: Array in [["atto3", "Dall'inizio"], ["assalto", "Dall'assalto"]]:
				table.add_child(_trial_button("%s_%s" % [thesis, from[0]], "%s/%s_%s.json" % [TRIALS, from[0], thesis.to_lower()], from[1]))
	box.add_child(_back_button())
	return box


func _trial_note(text: String) -> Label:
	var note := Label.new()
	note.text = text
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return note


func _trial_button(node_name: String, path: String, text: String, what := "") -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.custom_minimum_size = Vector2(150, 44)
	btn.text = text
	btn.disabled = not FileAccess.file_exists(path)
	btn.pressed.connect(start_trial.bind(path, what))
	return btn


## Comincia una partita di prova: si salva in un posto suo, come una partita nuova. what, nell'Atto II: il
## prossimo mostro è di quella famiglia, come se non la si fosse mai vista; oppure «incursione» o «diretta».
func start_trial(path: String, what := "") -> bool:
	var save_manager := SaveManager.new()
	var err := save_manager.load_game(path)
	save_manager.free()
	if err != OK:
		return false
	GameState.save_slot = SaveManager.new_slot_path()
	if what != "":
		# Sul Robot le armi di sempre: le altre le sceglie chi gioca. La Cella è vuota, e in TV non si è ancora visto niente
		Armory.state()["mounted"] = DuelData.BASE_WEAPONS.duplicate()
		GameState.prison = Prison.blank()
		GameState.tv = LiveShow.blank()
		GameState.stats.erase("shows")
		GameState.attack_timer = TRIAL_WAIT
		if what == "incursione":
			GameState.raid_in = 1
			GameState.stats["raids"] = 1      # una squadra piccola: c'è il tempo di provare a prenderne uno
			GameState.attack_timer = RaidManager.START_AT + TRIAL_RAID
		elif what != "diretta":
			for kinds: Dictionary in EnemyData.SPECIES.values():
				GameState.bestiary.erase(kinds[what][0])
			GameState.next_enemy = EnemyManager.of_family(what, EnemyManager.current_level())
		_go_to(GAME_SCENE)
		return true
	GameState.story["intro_pending"] = true
	GameState.story.merge(NameMaker.rival(), true)
	if FinalProject.is_ready():
		GameState.attack_timer = WorldManager.ATTACK_INTERVAL      # il tempo di guardarsi intorno
	else:
		GameState.story.erase("risk")        # la sorte del rivale si sceglie appena si comincia
	_go_to(GAME_SCENE)
	return true


# --- Carica partita ---

func _build_load_panel() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "LoadPanel"
	box.custom_minimum_size = Vector2(800, 0)
	box.add_theme_constant_override("separation", 12)
	box.add_child(_panel_title("Carica partita"))
	_load_message = Label.new()
	_load_message.add_theme_color_override("font_color", UiPalette.on_bg_danger())
	_load_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_load_message)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_save_list = VBoxContainer.new()
	_save_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_save_list)
	box.add_child(_back_button())
	return box


func _refresh_saves() -> void:
	for child in _save_list.get_children():
		child.queue_free()
	var saves := SaveManager.list_saves()
	if saves.is_empty():
		var none := Label.new()
		none.text = "Nessuna partita salvata."
		_save_list.add_child(none)
		return
	for summary in saves:
		_save_list.add_child(_save_row(summary))


func _save_row(summary: Dictionary) -> PanelContainer:
	var row := PanelContainer.new()
	row.theme = RobosawaTheme.panel_theme()
	var style := RobosawaTheme.panel_style(GameData.ENERGY_COLORS.get(summary["energy"], Color(0.4, 0.4, 0.4)))
	row.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	row.add_child(line)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(info)
	var name_label := Label.new()
	name_label.text = summary["professor"] if summary["professor"] != "" else "Partita senza nome"
	name_label.add_theme_font_size_override("font_size", 20)
	info.add_child(name_label)
	var details := Label.new()
	var when := Label.new()
	when.theme_type_variation = RobosawaTheme.MUTED_LABEL
	if summary["ok"]:
		details.text = "%s · %s · %s" % [GameData.ENERGY_NAMES.get(summary["energy"], "?"),
			GameData.BASE_NAMES.get(summary["base"], "?"), GameData.ARCHETYPE_NAMES.get(summary["archetype"], "?")]
		when.text = "Atto %s · %s di gioco · salvata %s" % [ACTS[clampi(summary["act"] - 1, 0, ACTS.size() - 1)],
			play_time_text(summary["minutes"]), date_text(summary["saved_at"])]
	else:
		details.text = "Salvataggio danneggiato o di una versione precedente del gioco"
		when.text = "salvata %s" % date_text(summary["saved_at"])
	info.add_child(details)
	info.add_child(when)
	var load_btn := Button.new()
	load_btn.text = "Carica"
	load_btn.custom_minimum_size = Vector2(120, 44)
	load_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	load_btn.disabled = not summary["ok"]
	load_btn.pressed.connect(load_save.bind(summary["path"]))
	line.add_child(load_btn)
	var delete_btn := Button.new()
	delete_btn.text = "🗑"
	delete_btn.tooltip_text = "Elimina questa partita"
	delete_btn.custom_minimum_size = Vector2(44, 44)
	delete_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	delete_btn.pressed.connect(_ask_delete.bind(summary))
	line.add_child(delete_btn)
	return row


## Carica la partita e la apre; in caso di errore resta nell'elenco con il motivo.
func load_save(path: String) -> bool:
	var save_manager := SaveManager.new()
	var err := save_manager.load_game(path)
	save_manager.free()
	if err == ERR_FILE_UNRECOGNIZED:
		_load_message.text = SaveManager.OLD_VERSION_MESSAGE
		return false
	if err != OK:
		_load_message.text = "Il salvataggio è danneggiato e non può essere caricato"
		return false
	GameState.save_slot = path
	_go_to(GAME_SCENE)
	return true


func _go_to(scene: String) -> void:
	if scene_changer.is_valid():
		scene_changer.call(scene)
	else:
		get_tree().change_scene_to_file(scene)


func _ask_delete(summary: Dictionary) -> void:
	_pending_delete = summary["path"]
	var who: String = summary["professor"] if summary["professor"] != "" else "senza nome"
	_delete_confirm.dialog_text = "Eliminare la partita di %s? Non si potrà recuperare." % who
	_delete_confirm.popup_centered()


func _on_delete_confirmed() -> void:
	SaveManager.delete_save(_pending_delete)
	_pending_delete = ""
	if SaveManager.has_save():
		_refresh_saves()
	else:
		show_home()


## «1 h 05 min» o «12 min».
static func play_time_text(minutes: int) -> String:
	if minutes >= 60:
		return "%d h %02d min" % [minutes / 60, minutes % 60]
	return "%d min" % minutes


## Data e ora locali del salvataggio: «21/11/2026 alle 23:40».
static func date_text(unix: int) -> String:
	var local := unix + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	var d := Time.get_datetime_dict_from_unix_time(local)
	return "il %02d/%02d/%d alle %02d:%02d" % [d["day"], d["month"], d["year"], d["hour"], d["minute"]]


# --- Opzioni ---

func _build_options_panel() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "OptionsPanel"
	box.add_theme_constant_override("separation", 14)
	box.add_child(_panel_title("Opzioni"))
	# Due colonne: a sinistra schermo e volume, a destra i combattimenti
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 40)
	box.add_child(columns)
	var left := _options_column(columns)
	var right := _options_column(columns)
	left.add_child(_section("Dimensione dell'interfaccia"))
	var scales := HBoxContainer.new()
	scales.add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	for value in UiSettings.SCALES:
		var btn := Button.new()
		btn.text = "%d%%" % roundi(value * 100)
		btn.toggle_mode = true
		btn.button_group = group
		btn.custom_minimum_size = Vector2(80, 40)
		btn.button_pressed = is_equal_approx(value, UiSettings.ui_scale)
		btn.pressed.connect(func(): UiSettings.set_ui_scale(value))
		scales.add_child(btn)
	left.add_child(scales)
	left.add_child(_section("Volume"))
	left.add_child(VolumeControls.new())
	left.add_child(_note("In partita volume e dimensione si cambiano dal pulsante 🔊 nella barra in alto (o con M e con Cmd/Ctrl + e −)."))
	right.add_child(_section("Combattimenti"))
	var speeds := HBoxContainer.new()
	speeds.name = "CombatSpeeds"
	speeds.add_theme_constant_override("separation", 8)
	var speed_label := Label.new()
	speed_label.text = "Velocità"
	speeds.add_child(speed_label)
	var speed_group := ButtonGroup.new()
	for id in UiSettings.COMBAT_SPEEDS:
		var btn := Button.new()
		btn.name = id
		btn.text = UiSettings.COMBAT_SPEED_NAMES[id]
		btn.toggle_mode = true
		btn.button_group = speed_group
		btn.custom_minimum_size = Vector2(110, 40)
		btn.button_pressed = id == UiSettings.combat_speed
		btn.tooltip_text = "Velocità dei minigiochi"
		btn.pressed.connect(func(): UiSettings.set_combat_speed(id))
		speeds.add_child(btn)
	right.add_child(speeds)
	var quick := CheckBox.new()
	quick.name = "QuickFights"
	quick.text = "Scontri comuni rapidi"
	quick.tooltip_text = "Un ordine per la Sortita e uno per il Boss; l'Aggancio si gioca sempre. Nemesi, mostri di una famiglia mai vista, Black Robot, duello, Generale e assalto finale si giocano sempre per intero"
	quick.button_pressed = UiSettings.quick_fights
	quick.toggled.connect(func(on): UiSettings.set_quick_fights(on))
	right.add_child(quick)
	var advice := CheckBox.new()
	advice.name = "Advice"
	advice.text = "Consigli durante la partita"
	advice.tooltip_text = "Quando nella base succede qualcosa di nuovo, una riga spiega che cosa fare"
	advice.button_pressed = UiSettings.advice
	advice.toggled.connect(func(on): UiSettings.set_advice(on))
	right.add_child(advice)
	var calibrate := CheckBox.new()
	calibrate.name = "Calibration"
	calibrate.text = "Prove di abilità delle armi contro il Boss"
	calibrate.tooltip_text = "Ritmo, mira, sequenza e carica. Senza, i colpi partono sempre con la potenza normale (difendersi resta da giocare)"
	calibrate.button_pressed = UiSettings.calibration
	calibrate.toggled.connect(func(on): UiSettings.set_calibration(on))
	right.add_child(calibrate)
	right.add_child(_section("Istruzioni prima delle fasi"))
	# La seconda forma solo a chi l'ha già vista, e ne ha nascosto le istruzioni
	for phase: String in CombatBriefings.PHASES + ([] if UiSettings.briefing_enabled(CombatBriefings.SECOND) else [CombatBriefings.SECOND]):
		var check := CheckBox.new()
		check.name = "Briefing_" + phase
		check.text = BRIEFING_NAMES[phase]
		check.button_pressed = UiSettings.briefing_enabled(phase)
		check.toggled.connect(func(on): UiSettings.set_briefing_enabled(phase, on))
		right.add_child(check)
	right.add_child(_note("In ogni fase puoi comunque riaprirle col pulsante «❔ Istruzioni»."))
	box.add_child(_back_button())
	return box


func _options_column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(OPTIONS_COLUMN, 0)
	column.add_theme_constant_override("separation", 10)
	parent.add_child(column)
	return column


func _section(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 19)
	label.theme_type_variation = RobosawaTheme.HEADER_LABEL
	return label


func _note(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(OPTIONS_COLUMN, 0)
	label.theme_type_variation = RobosawaTheme.MUTED_LABEL
	return label
