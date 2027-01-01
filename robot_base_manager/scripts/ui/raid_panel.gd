class_name RaidPanel
extends PanelContainer
## L'avviso dell'incursione sopra la mappa: tra quanto arrivano e da dove, che cosa cercano
## (se il Radar lo sa), quanti sono rimasti e a che punto sono. Legge GameState.raid.

signal look_requested

var _title := Label.new()
var _text := Label.new()
var _bar := ProgressBar.new()
var _look := Button.new()
var capture := Button.new()      # «Prendetelo vivo», per l'intruso scelto
var _left := 0.0


func _init() -> void:
	name = "RaidPanel"
	visible = false
	theme_type_variation = RobosawaTheme.ALERT_PANEL
	mouse_filter = Control.MOUSE_FILTER_STOP
	# In basso a destra, sopra la riga dei messaggi: in cima ci sono quasi sempre delle stanze
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -8.0
	offset_bottom = -56.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	row.add_child(column)
	_title.theme_type_variation = &"HeaderLabel"
	column.add_child(_title)
	_text.add_theme_font_size_override("font_size", 14)
	column.add_child(_text)
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.custom_minimum_size = Vector2(0, 12)
	column.add_child(_bar)
	capture.name = "Capture"
	capture.focus_mode = Control.FOCUS_NONE
	capture.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	capture.add_theme_font_size_override("font_size", 14)
	capture.pressed.connect(_on_capture)
	column.add_child(capture)
	_look.text = "📍 Mostra"
	_look.tooltip_text = "Porta la mappa sul punto dove sono"
	_look.focus_mode = Control.FOCUS_NONE
	_look.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_look.pressed.connect(func(): look_requested.emit())
	row.add_child(_look)


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_left = 0.2
		refresh()


func refresh() -> void:
	visible = RaidManager.coming() or RaidManager.inside()
	if not visible:
		return
	var raid: Dictionary = GameState.raid
	_title.text = title(raid)
	_text.text = text(raid)
	_bar.value = 1.0 - raid["left"] / raid["total"] if raid["phase"] == "scavo" else raid["job"]
	_bar.visible = raid["phase"] == "scavo" or raid["job"] > 0.0 and not raid["done"]
	_refresh_capture(raid)
	size = Vector2.ZERO          # si stringe attorno al testo, restando nell'angolo


## L'ordine per l'intruso che si è cliccato: prenderlo vivo, o lasciar perdere.
func _refresh_capture(raid: Dictionary) -> void:
	var wanted := RaidManager.wanted_alive()
	var chosen := RaidManager.unit_by_id(raid["focus"])
	capture.visible = raid["phase"] == "dentro" and Prison.room() != null and not (wanted.is_empty() and chosen.is_empty())
	if not capture.visible:
		return
	if not wanted.is_empty():
		capture.text = "✕ Lasciate perdere, sparategli"
		capture.disabled = false
		capture.tooltip_text = "Adesso lo vogliono vivo: gli vanno addosso senza sparare"
		return
	var why := RaidManager.capture_error(chosen)
	capture.text = "⛓ Prendetelo vivo"
	capture.disabled = why != ""
	capture.tooltip_text = why if why != "" else "Nessuno gli spara più: le guardie gli vanno addosso e lo tengono fermo, poi una lo porta nella Cella. Ferito si arrende prima"


func _on_capture() -> void:
	var wanted := RaidManager.wanted_alive()
	var id: int = wanted["id"] if not wanted.is_empty() else GameState.raid["focus"]
	if RaidManager.unit_by_id(id).is_empty():
		return
	RaidManager.order_capture(id)
	Audio.play("conferma")
	refresh()


static func title(raid: Dictionary) -> String:
	if raid["phase"] == "scavo":
		return "👾 %s: %d s" % ["ASSEDIO, DUE TRIVELLE" if RaidManager.is_siege() else "UNA TRIVELLA PUNTA LA BASE", ceili(raid["left"])]
	var many: int = raid["units"].size() + raid["queue"].size()
	if many == 0:
		return "⛓ PRESO VIVO"
	if raid["goal"] == "fuga":
		return "👾 UN PRIGIONIERO SCAPPA" if many == 1 else "👾 %d PRIGIONIERI SCAPPANO" % many
	return "👾 %s: %d" % ["ASSEDIO, INTRUSI NELLA BASE" if RaidManager.is_siege() else "INTRUSI NELLA BASE", many]


static func text(raid: Dictionary) -> String:
	var stake := FinalProject.stake() if RaidManager.on_machine() else ""
	if raid["phase"] == "scavo":
		var goal := "Vogliono %s%s." % [RaidManager.aim(), ": perderesti " + stake if stake != "" else ""] if raid["known"] \
			else "Che cosa cercano lo direbbe un Radar in funzione."
		return "Sbucheranno %s. %s\n%s" % [RaidManager.floors("al piano", "ai piani"), goal, defenders()]
	if RaidManager.escorts() > 0 and raid["units"].is_empty():
		return "Lo stanno portando nella Cella."
	var wanted := RaidManager.wanted_alive()
	if not wanted.is_empty():
		return "Lo tengono: si arrende tra poco." if RaidManager.is_gripped(wanted) else "%s va preso vivo: nessuno gli spara, le guardie gli vanno addosso." % (
			"Questo" if raid["units"].size() > 1 else RaidManager.KINDS[wanted["kind"]]["name"])
	if raid["goal"] == "fuga":
		return "Corre verso l'uscita. Le guardie gli stanno dietro: cliccalo, se lo rivuoi vivo." if raid["units"].size() == 1 else "Corrono verso l'uscita, e le guardie gli stanno dietro."
	if raid["done"] and raid.get("freed", 0) > 0:
		return "Se ne vanno con %s: fermateli prima che escano!" % ("il prigioniero" if raid["freed"] == 1 else "i prigionieri")
	if raid["done"]:
		return "Scappano con %d%s: ferma chi ha il bottino sulla schiena!" % [raid["stolen"], RaidManager.resource_icon(raid["res"])] \
			if raid["stolen"] > 0 else "Tornano verso %s." % ("le trivelle" if RaidManager.is_siege() else "la trivella")
	if raid["job"] > 0.0:
		return "Stanno %s: %d%%" % [RaidManager.aim(true), 100 * raid["job"]]
	return "%s. Clicca un intruso: guardie e torrette mirano a lui%s." % ["Vanno a %s" % RaidManager.aim() if raid["known"] else "Cercano qualcosa",
		", o lo prendono vivo" if Prison.room() != null else ""]


## "Pronti a fermarli: 2 Addetti Sicurezza, 3 soldati, 1 torretta accesa, 3 porte blindate."
static func defenders() -> String:
	var graph: BaseGraph = GameState.base_graph
	var lit := graph.lit_cells()
	var all := RaidManager.ready_guards()
	var guards := all.filter(func(s): return RaidManager.can_reach(s)).size()
	var cut_off := all.size() - guards
	var turrets: int = graph.defenses.keys().filter(func(c): return Defenses.is_live(graph, c, lit)).size()
	var doors: int = graph.defenses.keys().filter(func(c): return graph.is_sealed(c)).size()
	var parts: Array[String] = []
	for found: Array in [[guards, "1 Addetto Sicurezza", "%d Addetti Sicurezza"],
			[RaidManager.soldiers_ready(), "1 soldato", "%d soldati"], [turrets, "1 torretta accesa", "%d torrette accese"], [doors, "1 porta blindata", "%d porte blindate"]]:
		if found[0] > 0:
			parts.append(found[1] if found[0] == 1 else found[2] % found[0])
	var stuck := "" if cut_off == 0 else "⚠ 1 Addetto Sicurezza non ha una strada per arrivarci." if cut_off == 1 \
		else "⚠ %d Addetti Sicurezza non hanno una strada per arrivarci." % cut_off
	if parts.is_empty():
		return stuck if stuck != "" else "Nessuno può fermarli: servono Addetti Sicurezza (meglio se in una Guardiola) o torrette nei corridoi."
	return "Pronti a fermarli: %s.%s" % [", ".join(parts), " " + stuck if stuck != "" else ""]
