# hud.gd - HUD principale con risorse, Sanità Mentale e Armonia
# Req 1.5, 8.1, 10.24
extends PanelContainer

## Pulsante Menu: la partita è salvata automaticamente, si torna al menu principale
signal menu_requested
signal research_requested
signal map_requested
signal log_requested
signal pause_toggled(paused: bool)
## Il manuale, alla pagina chiesta ("" = l'ultima letta)
signal manual_requested(page: String)
## Gli orari del personale (dall'orologio)
signal schedule_requested

@onready var energia_label := $HBox/EnergiaLabel
@onready var leghe_label := $HBox/LegheLabel
@onready var dati_label := $HBox/DatiLabel
@onready var fondi_label := $HBox/FondiLabel
@onready var sanita_label := $HBox/SanitaLabel
@onready var armonia_label := $HBox/ArmoniaLabel
@onready var menu_button := $HBox/MenuButton
@onready var saved_label := $HBox/SavedLabel
@onready var research_button := $HBox/ResearchButton
@onready var map_button := $HBox/MapButton
@onready var pause_button := $HBox/PauseButton
@onready var log_button := $HBox/LogButton
@onready var alert_label := $HBox/AlertLabel
@onready var clock_label := $HBox/ClockLabel
@onready var scorie_label := $HBox/ScorieLabel
@onready var biomass_label := $HBox/BiomassLabel
var settings_button: Button
var manual_button: Button
## Per le entrate al minuto accanto a ogni risorsa (la imposta la vista della base)
var resources: ResourceManager:
	set(value):
		resources = value
		_on_resources_changed()
var _settings: PopupPanel


func _ready() -> void:
	GameState.resources_changed.connect(_on_resources_changed)
	GameState.armonia_changed.connect(_on_armonia_changed)
	GameState.sanita_changed.connect(_on_sanita_changed)
	_apply_thesis_color()
	menu_button.pressed.connect(func(): menu_requested.emit())
	research_button.pressed.connect(func(): research_requested.emit())
	map_button.pressed.connect(func(): map_requested.emit())
	log_button.pressed.connect(func(): log_requested.emit())
	pause_button.toggled.connect(func(on): pause_toggled.emit(on))
	# Cliccare una risorsa apre la sua pagina del manuale
	for entry in [[energia_label, "energia"], [leghe_label, "leghe"], [fondi_label, "fondi"], [dati_label, "dati"],
			[sanita_label, "morale"], [armonia_label, "morale"], [scorie_label, "tesi"], [biomass_label, "tesi"]]:
		var label: Label = entry[0]
		label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		label.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				manual_requested.emit(entry[1]))
	clock_label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clock_label.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			schedule_requested.emit())
	manual_button = Button.new()
	manual_button.name = "ManualButton"
	manual_button.text = "📖"
	manual_button.tooltip_text = "Manuale: come funzionano energia, risorse, personale, allarmi e scontri"
	manual_button.pressed.connect(func(): manual_requested.emit(""))
	$HBox.add_child(manual_button)
	$HBox.move_child(manual_button, pause_button.get_index())
	# Volume e dimensione dell'interfaccia, prima dei pulsanti a destra
	settings_button = Button.new()
	settings_button.name = "SettingsButton"
	settings_button.tooltip_text = "Volume e dimensione dell'interfaccia (M: senza audio)"
	settings_button.set_meta("suono", "apri")
	settings_button.pressed.connect(_open_settings)
	$HBox.add_child(settings_button)
	$HBox.move_child(settings_button, pause_button.get_index())
	Audio.volumes_changed.connect(_show_volume)
	_show_volume()
	_settings = _build_settings()
	add_child(_settings)
	_update_all()


func _show_volume() -> void:
	settings_button.text = "🔇" if Audio.muted else "🔊"


## Il riquadro che si apre dal pulsante 🔊: volumi e scala dell'interfaccia.
func _build_settings() -> PopupPanel:
	var popup := PopupPanel.new()
	popup.name = "SettingsPopup"
	popup.theme = RobosawaTheme.panel_theme()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	popup.add_child(box)
	var volume_title := Label.new()
	volume_title.text = "VOLUME"
	volume_title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	box.add_child(volume_title)
	box.add_child(VolumeControls.new())
	box.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var size_label := Label.new()
	size_label.text = "Dimensione dell'interfaccia"
	size_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(size_label)
	row.add_child(UiSettings.make_menu_button())
	return popup


func _open_settings() -> void:
	_settings.reset_size()
	var under := settings_button.get_screen_position() + Vector2(0, settings_button.size.y + 6.0) if get_window().gui_embed_subwindows \
		else settings_button.get_global_rect().position + Vector2(0, settings_button.size.y + 6.0)
	_settings.popup(Rect2i(Vector2i(under), Vector2i.ZERO))


## Stato della pausa sul pulsante (senza riemettere il segnale).
func show_paused(paused: bool) -> void:
	pause_button.set_pressed_no_signal(paused)
	pause_button.text = "▶ IN PAUSA — riprendi" if paused else "⏸ Pausa (P)"
	if paused:
		pause_button.add_theme_color_override("font_color", UiPalette.WARNING)
		pause_button.add_theme_color_override("font_pressed_color", UiPalette.WARNING)
	else:
		pause_button.remove_theme_color_override("font_color")
		pause_button.remove_theme_color_override("font_pressed_color")


## Eventi non ancora letti sul pulsante del registro.
func show_unread(count: int) -> void:
	log_button.text = "📜 Registro (%d)" % count if count > 0 else "📜 Registro"


## Il dischetto 💾 compare per un attimo dopo ogni salvataggio automatico (resta al suo
## posto, trasparente, così la barra non si sposta).
func show_saved() -> void:
	saved_label.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(1.2)
	tween.tween_property(saved_label, "modulate:a", 0.0, 0.8)


func _update_all() -> void:
	_on_resources_changed()
	_on_armonia_changed(GameState.armonia)
	_on_sanita_changed(GameState.sanita)


## Che ora è (aggiornato a ogni ciclo: un'ora). Con la Tesi Fotonica il sole conta anche per l'Energia.
func _update_clock() -> void:
	var day := GameState.is_daytime()
	clock_label.text = "%s %s" % ["☀" if day else "🌙", Schedule.clock()]
	var left := GameState.cycles_to_dawn_or_dusk() * ResourceManager.BASE_PRODUCTION_INTERVAL
	clock_label.tooltip_text = "%s: mancano %d secondi %s.\nUn'ora dura %d secondi.%s\nClicca per gli orari del personale" % [
		"Giorno" if day else "Notte", left, "al tramonto" if day else "all'alba", ResourceManager.BASE_PRODUCTION_INTERVAL,
		" Di notte i Generatori a luce solare non danno niente." if GameState.energy_type == GameData.EnergyType.FOTONICA else ""]


## Scorie, solo con la Tesi Nucleare: arancio con le radiazioni, rosso col rischio meltdown.
func _update_scorie() -> void:
	scorie_label.visible = GameState.energy_type == GameData.EnergyType.NUCLEARE
	if not scorie_label.visible:
		return
	scorie_label.text = "☢ %d" % GameState.scorie
	if GameState.scorie >= NuclearManager.MELTDOWN_THRESHOLD:
		scorie_label.add_theme_color_override("font_color", UiPalette.DANGER)
	elif GameState.scorie >= NuclearManager.RADIATION_THRESHOLD:
		scorie_label.add_theme_color_override("font_color", UiPalette.WARNING)
	else:
		scorie_label.remove_theme_color_override("font_color")


func _on_resources_changed() -> void:
	_show_resource(energia_label, "⚡", "energia")
	_show_resource(leghe_label, "⚙️", "leghe")
	_show_resource(fondi_label, "💰", "fondi")
	_show_resource(dati_label, "💾", "dati")
	_update_clock()
	_update_scorie()
	_update_biomass()
	_update_alert()


const _RESOURCE_HELP := {
	"energia": "Energia: tiene accese le stanze e fa il pieno al Robot",
	"leghe": "Leghe: costruzione, potenziamenti e riparazione del Robot",
	"fondi": "Fondi: stipendi, assunzioni e attrezzature",
	"dati": "Dati: ricerca e potenziamenti",
}


## La scorta e, tra parentesi, quanto sale o scende al minuto; nel suggerimento le voci.
## In rosso se sta finendo.
func _show_resource(label: Label, icon: String, id: String) -> void:
	var amount: float = GameState.resources.get(id, 0)
	label.text = "%s %d" % [icon, amount]
	var tip: String = _RESOURCE_HELP[id]
	var falling := false
	if resources != null and not resources.flow[id].is_empty():
		var rate := resources.per_minute(id)
		label.text += " (%s)" % ManualPages.signed(rate)
		for voice in resources.flow[id]:
			tip += "\n%s al minuto: %s" % [ManualPages.signed(resources.flow[id][voice] * ManualPages.PER_MINUTE), voice.to_lower()]
		falling = rate < 0.0 and amount < -rate * 2.0
	label.tooltip_text = tip + "\nClicca per saperne di più"
	if falling:
		label.add_theme_color_override("font_color", UiPalette.DANGER)
	else:
		label.remove_theme_color_override("font_color")


## Allarme della mappa del mondo: regione attaccata e secondi per lanciare il Robot.
func _update_alert() -> void:
	alert_label.visible = WorldManager.is_alarm()
	if alert_label.visible:
		var names: Array = GameState.attack["targets"].map(func(t): return WorldManager.region_name(t))
		# I secondi vanno per primi: se manca spazio il testo si accorcia dalla fine
		alert_label.text = "⚠ %d s — %s" % [GameState.attack["countdown"] * ResourceManager.BASE_PRODUCTION_INTERVAL,
			" / ".join(names)]
		alert_label.custom_minimum_size.x = 76.0      # i secondi si leggono sempre
		alert_label.tooltip_text = "Attacco in corso: %s. Lancia il Robot prima che scada il tempo." % " / ".join(names)


## Biomassa, solo con la Xeno-Biologia: arancio quando attira i parassiti.
func _update_biomass() -> void:
	biomass_label.visible = XenoManager.is_active()
	if not biomass_label.visible:
		return
	biomass_label.text = "🧬 %d" % GameState.biomassa
	if GameState.biomassa > XenoManager.INFESTATION_THRESHOLD:
		biomass_label.add_theme_color_override("font_color", UiPalette.WARNING)
	else:
		biomass_label.remove_theme_color_override("font_color")


func _on_armonia_changed(new_value: int) -> void:
	armonia_label.text = "♥ %d" % new_value
	# Colore di avviso se armonia critica (Req 10.37)
	if new_value < 10:
		armonia_label.add_theme_color_override("font_color", UiPalette.DANGER)
	elif new_value < 25:
		armonia_label.add_theme_color_override("font_color", UiPalette.WARNING)
	else:
		armonia_label.remove_theme_color_override("font_color")


func _on_sanita_changed(new_value: int) -> void:
	sanita_label.text = "🧠 %d" % new_value
	# Avviso quando ci si avvicina all'ammutinamento
	if new_value < 15:
		sanita_label.add_theme_color_override("font_color", UiPalette.DANGER)
	elif new_value < 35:
		sanita_label.add_theme_color_override("font_color", UiPalette.WARNING)
	else:
		sanita_label.remove_theme_color_override("font_color")


## Barra nei colori del logo; la Tesi energetica (GDD §1.1) resta nella linea sotto.
func _apply_thesis_color() -> void:
	var color: Color = GameData.ENERGY_COLORS.get(GameState.energy_type, UiPalette.MUTED)
	var style := StyleBoxFlat.new()
	style.bg_color = UiPalette.PANEL_DEEP
	style.border_color = color
	style.border_width_bottom = 3
	style.content_margin_left = 8
	style.content_margin_right = 8
	add_theme_stylebox_override("panel", style)
