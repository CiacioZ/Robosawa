# duel_console.gd - La plancia dello scontro col Boss, a tempo fermo (2026-12-27)
# Tre colonne: che cosa prepara il mostro e quanto è caldo il Robot; le armi; le parti da
# colpire. In basso la previsione e «Esegui». Legge BossDuel e manda indietro le scelte.
class_name DuelConsole
extends VBoxContainer

signal move_chosen(command: String)
signal target_chosen(part: String)
signal confirmed
signal load_called(id: String)
signal machine_ordered

const ICONS := { "salva_missili": "sbarramento", "lama_stellare": "affondo", "raffredda": "difesa_totale" }
const TEST_HINTS := { "ritmo": "a tempo", "mira": "mira mobile", "sequenza": "frecce in ordine", "carica": "carica e lascia",
	"cattura": "spara e tira", "pressione": "fiamma a tratti", "equilibrio": "tienila dritta", "quadrante": "tre spicchi" }

var duel: BossDuel
var attack_icon := TextureRect.new()
var attack_name := Label.new()
var attack_hint := Label.new()
var blows := HBoxContainer.new()
var heat := HBoxContainer.new()
var weapons := GridContainer.new()
var parts := VBoxContainer.new()
var forecast := Label.new()
var confirm := Button.new()
var loads := HBoxContainer.new()   # i carichi della navicella di supporto
const LOAD_KEYS := ["Q", "W", "E", "R"]
var machine := HBoxContainer.new()    # la macchina finale: contro la seconda forma dell'Imperatore
var _fire := Button.new()
var _armour := Label.new()
var _face := HBoxContainer.new()
var _buttons := {}
var _part_buttons := {}
var _shown_pilot: StaffData
var _shown_blows := ""
var _left := VBoxContainer.new()
var _right := VBoxContainer.new()
var _tight := false                # poco posto (finestra piccola o interfaccia grande)

## Sotto questa larghezza i nomi delle mosse si accorciano
const TIGHT_WIDTH := 1180.0
const SHORT_NAMES := { "maglio_perforante": "Maglio", "attacco_combinato": "Raggio", "salva_missili": "Missili",
	"lama_stellare": "Lama", "arpione": "Arpione", "lanciafiamme": "Fiamme", "trivella": "Trivella", "raggio_gelante": "Gelante", "arma_a_chiamata": "Chiamata", "aggancio_magnetico": "Aggancio", "salto_temporale": "Salto",
	"colpo_finale": "Finale", "raffredda": "Difesa", "ripara": "Ripara" }
const SHORT_NOTES := { "★ punto debole": "★ debole", "★ fatta per lui": "★ adatta", "In volo": "è in volo", "se l'aspetta: −30%": "−30%: ripetuta", "raffredda e ripara": "raffredda",
	"Boss sotto il 30%": "sotto il 30%", "in TV: −40%": "TV: −40%" }


func _init() -> void:
	name = "DuelConsole"
	add_theme_constant_override("separation", 6)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 16)
	add_child(row)
	# il mostro
	var left := _left
	row.add_child(left)
	left.add_child(_title("IL MOSTRO PREPARA"))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	left.add_child(head)
	attack_icon.custom_minimum_size = Vector2(36, 36)
	attack_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	attack_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	head.add_child(attack_icon)
	attack_name.theme_type_variation = RobosawaTheme.HEADER_LABEL
	attack_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	attack_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attack_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(attack_name)
	blows.add_theme_constant_override("separation", 5)
	left.add_child(blows)
	attack_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	attack_hint.add_theme_font_size_override("font_size", 14)
	attack_hint.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(attack_hint)
	# le armi
	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(middle)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	middle.add_child(top)
	var title := _title("1 · SCEGLI L'ARMA")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	heat.add_theme_constant_override("separation", 3)
	heat.tooltip_text = "Calore: ogni arma scalda il Robot, a ogni scambio se ne perde un po'. Troppo caldo, certe armi si bloccano: «Difesa totale» raffredda."
	top.add_child(heat)
	weapons.columns = 4
	weapons.add_theme_constant_override("h_separation", 6)
	weapons.add_theme_constant_override("v_separation", 6)
	middle.add_child(weapons)
	# le parti
	var right := _right
	row.add_child(right)
	right.add_child(_title("2 · SCEGLI DOVE"))
	parts.add_theme_constant_override("separation", 5)
	right.add_child(parts)
	_build_machine()
	# previsione e via
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	add_child(foot)
	foot.add_child(_face)
	forecast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	forecast.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	forecast.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(forecast)
	loads.add_theme_constant_override("separation", 5)
	foot.add_child(loads)
	confirm.text = "ESEGUI  (Spazio)"
	confirm.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON
	confirm.custom_minimum_size = Vector2(210, 46)
	confirm.focus_mode = Control.FOCUS_NONE
	confirm.add_theme_font_size_override("font_size", 18)
	confirm.pressed.connect(func(): confirmed.emit())
	foot.add_child(confirm)


func _title(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = RobosawaTheme.HEADER_LABEL
	return l


## Vero se la finestra è piccola: la plancia si stringe per lasciare spazio alla scena.
func is_tight() -> bool:
	return is_inside_tree() and get_viewport_rect().size.x < TIGHT_WIDTH


func refresh() -> void:
	var tight := is_tight()
	if tight != _tight or _left.custom_minimum_size.x == 0.0:
		_tight = tight
		_left.custom_minimum_size.x = 188.0 if tight else 226.0
		_right.custom_minimum_size.x = 188.0 if tight else 236.0
		confirm.custom_minimum_size.y = 40.0 if tight else 46.0
		parts.add_theme_constant_override("separation", 3 if tight else 5)
		UiBits.clear(weapons)
		_buttons.clear()
		UiBits.clear(parts)
		_part_buttons.clear()
		UiBits.clear(loads)
	_refresh_loads()
	_refresh_machine()
	_refresh_attack()
	_refresh_heat()
	_refresh_weapons()
	_refresh_parts()
	_refresh_forecast()


# --- Che cosa prepara il mostro ---

func _refresh_attack() -> void:
	var hidden := duel.intent_hidden()
	var key := "?"
	if hidden:
		attack_name.text = "Non si vede nulla!"
		attack_hint.text = "Blackout: difenditi guardando solo i suoi movimenti."
	elif duel.intent == "accumulo":
		attack_name.text = "Raccoglie energia"
		attack_hint.text = "In questo scambio non attacca, ma poi arriva il suo colpo più forte. Rompigli %s e non ci riuscirà." % duel.part_name("testa").to_lower()
		key = ""
	else:
		attack_name.text = duel.attack["name"]
		var seen := duel.attack_known()
		key = duel.attack["pattern"] if seen else "?" .repeat(DuelData.parse(duel.attack["pattern"]).size())
		attack_hint.text = "Il suo colpo più forte!" if duel.attack["big"] else ("Lo conosci già: ecco i suoi colpi." if seen else "Mai visto prima: guarda come si muove.")
	if duel.ways.status(duel.parts) != "":      # Volanti, Covata, Colossi: prima di tutto com'è messo
		attack_hint.text = duel.ways.status(duel.parts) + ("" if duel.intent != "accumulo" or hidden else "\n" + attack_hint.text)
	if not duel.ways.effects().is_empty():
		attack_hint.text += "\n%s." % ", ".join(duel.ways.effects())
	if duel.covered != "" and not hidden:
		attack_hint.text += "\nSi protegge: %s." % duel.part_name(duel.covered).to_lower()
	if duel.exchange > BossDuel.LONG_FIGHT:
		attack_hint.text += "\nSiete allo stremo: danni +%d%%." % roundi((duel.long_fight_factor() - 1.0) * 100)
	attack_icon.texture = CombatLook.icon("ignoto" if hidden else duel.intent)
	attack_name.add_theme_color_override("font_color", UiPalette.DANGER if hidden or duel.intent == "devastante" else UiPalette.WARNING)
	if key == _shown_blows:
		return
	_shown_blows = key
	UiBits.clear(blows)
	if "?" in key:
		for i in key.length():
			blows.add_child(_keycap("?", UiPalette.MUTED))
	else:
		for b in DuelData.parse(key):
			blows.add_child(_keycap(b["kind"], UiPalette.CREAM))


## Un tasto disegnato: la freccia (o la barra dello Spazio) che evita quel colpo.
func _keycap(kind: String, color: Color) -> Control:
	var cap := Control.new()
	cap.custom_minimum_size = Vector2(26, 24)
	cap.tooltip_text = "" if kind == "?" else "%s (%s)" % [DuelData.BLOWS[kind]["word"], DuelData.BLOWS[kind]["key"]]
	cap.draw.connect(func():
		BossDuelPanel.draw_key(cap, Rect2(Vector2.ZERO, cap.size), DuelData.BLOWS[kind]["act"] if kind != "?" else "?", color))
	return cap


func _refresh_heat() -> void:
	if heat.get_child_count() == 0:
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 14)
		heat.add_child(label)
		for i in DuelData.HEAT_MAX:
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(20, 12)
			pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			heat.add_child(pip)
	(heat.get_child(0) as Label).text = "🔥 Calore"
	var next: int = duel.heat + duel.heat_of(duel.command)
	for i in DuelData.HEAT_MAX:
		var pip: ColorRect = heat.get_child(i + 1)
		var hot := Color("#ecaa11").lerp(Color("#ff4a2a"), float(i) / (DuelData.HEAT_MAX - 1))
		pip.color = hot if i < duel.heat else (Color(hot, 0.4) if i < next else Color("#1b2b3a"))


# --- Le armi ---

func _refresh_weapons() -> void:
	var moves := duel.moves()
	if _buttons.keys() != moves:
		UiBits.clear(weapons)
		_buttons.clear()
		weapons.columns = 4 if moves.size() <= 8 else 5
		for cmd in moves:
			_buttons[cmd] = _move_button(cmd)
			weapons.add_child(_buttons[cmd])
	for i in moves.size():
		var cmd: String = moves[i]
		var btn: Button = _buttons[cmd]
		var why := duel.unavailable(cmd)
		var cost: int = CombatManager.COMMAND_ENERGY.get(cmd, 0)
		var note := ""
		var tint := UiPalette.TEXT
		if why != "":
			note = why.get_slice(":", 0) if duel.waits.get(cmd, 0) == 0 else "pronta tra %d" % duel.waits[cmd]
			tint = UiPalette.MUTED
		elif duel.is_weapon(cmd):
			match duel.known(cmd):
				"debole":
					note = "★ punto debole"
					tint = UiPalette.GOOD
				"resiste":
					note = "gli fa poco"
					tint = UiPalette.DANGER
				"" when cmd == "arma_a_chiamata":
					note = "una volta sola"
				"" when duel.suits(cmd):
					note = "★ fatta per lui"
					tint = UiPalette.GOOD
				"" when cmd in DuelData.BASE_WEAPONS:
					note = "mai provata"
				_:
					note = TEST_HINTS[DuelData.WEAPONS[cmd]["test"]]
			if LiveShow.surprise(duel.cm.encounter, cmd) < 1.0:
				note = "%sin TV: −%d%%" % ["" if cost > 0 else "vista ", roundi((1.0 - LiveShow.EXPECTED) * 100)]
				tint = UiPalette.DANGER
			if cmd == duel.last_weapon and cmd != "arma_a_chiamata":
				note = "se l'aspetta: −30%"
				tint = UiPalette.WARNING
		else:
			note = { "raffredda": "raffredda e ripara", "ripara": "via il guasto", "aggancio_magnetico": "lo blocca",
				"salto_temporale": "annulla i danni", "colpo_finale": "il più forte" }.get(cmd, "")
		btn.text = "%d  %s" % [i + 1, SHORT_NAMES[cmd] if _tight else DuelData.NAMES[cmd]]
		if _tight:
			note = SHORT_NOTES.get(note, note)
		var label: Label = btn.get_node("Note")
		label.text = note
		label.add_theme_color_override("font_color", tint)
		var price := cost > 0 and why == ""
		(btn.get_node("Cost") as Label).text = "%d⚡" % cost if price else ""
		# In diretta: che effetto farebbe sul pubblico
		var liked := LiveShow.appeal(duel.cm.live, cmd) if LiveShow.is_on_air(duel.cm.live) and why == "" else 0
		var crowd: Label = btn.get_node("Crowd")
		crowd.text = "📺↑" if liked > 0 else "📺↓" if liked < 0 else ""
		var low := _tight and price            # in alto c'è già il costo
		crowd.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if low else Control.PRESET_TOP_RIGHT)
		crowd.offset_left = -44.0
		crowd.offset_right = -8.0
		crowd.offset_top = -21.0 if low else 3.0
		crowd.offset_bottom = crowd.offset_top + 17.0
		label.offset_right = -46.0 if price and not _tight else -38.0 if liked != 0 and low else -4.0
		btn.tooltip_text = why if why != "" else ("Il mostro l'ha vista nella diretta: gli fa il %d%% in meno. " % roundi((1.0 - LiveShow.EXPECTED) * 100) if LiveShow.surprise(duel.cm.encounter, cmd) < 1.0 else "") + (DuelData.WEAPONS[cmd]["desc"] if duel.is_weapon(cmd) else DuelData.DESCRIPTIONS.get(cmd, ""))
		btn.disabled = why != ""
		btn.set_pressed_no_signal(cmd == duel.command)


func _move_button(cmd: String) -> Button:
	var btn := Button.new()
	btn.toggle_mode = true
	btn.set_meta("muto", true)     # il suono lo sceglie la vista: accettato o no
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.clip_text = true
	btn.custom_minimum_size = Vector2(0, 50 if _tight else 58)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.icon = CombatLook.icon(ICONS.get(cmd, cmd))
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	btn.add_theme_constant_override("icon_max_width", 28)
	btn.add_theme_constant_override("h_separation", 6)
	btn.add_theme_font_size_override("font_size", 13)
	btn.pressed.connect(func(): move_chosen.emit(cmd))
	# sotto il nome: che cosa se ne sa; nell'angolo il costo in Energia
	# (con poco posto il costo sale accanto al nome, che è più corto); nell'altro angolo, in diretta, il pubblico
	for part in [["Crowd", Control.PRESET_TOP_RIGHT, Vector2(-44, 3), HORIZONTAL_ALIGNMENT_RIGHT],
			["Note", Control.PRESET_BOTTOM_WIDE, Vector2(43, -21), HORIZONTAL_ALIGNMENT_LEFT],
			["Cost", Control.PRESET_TOP_RIGHT if _tight else Control.PRESET_BOTTOM_RIGHT, Vector2(-44, 7 if _tight else -21), HORIZONTAL_ALIGNMENT_RIGHT]]:
		var l := Label.new()
		l.name = part[0]
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size", 12)
		l.horizontal_alignment = part[3]
		btn.add_child(l)
		l.set_anchors_preset(part[1])
		l.clip_text = part[0] == "Note"
		l.offset_left = part[2].x
		l.offset_top = part[2].y
		l.offset_right = -4.0 if part[0] == "Note" else -8.0
		l.offset_bottom = part[2].y + 17.0
	return btn


# --- Le parti ---

func _refresh_parts() -> void:
	var ids := duel.parts.keys() + ([DuelData.LITTLE_ONES] if duel.ways.family == "covata" else [])
	if _part_buttons.keys() != ids:
		UiBits.clear(parts)
		_part_buttons.clear()
		parts.add_theme_constant_override("separation", 3 if _tight or ids.size() > 4 else 5)
		for id in ids:
			var btn := Button.new()
			btn.toggle_mode = true
			btn.set_meta("muto", true)
			btn.focus_mode = Control.FOCUS_NONE
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.custom_minimum_size = Vector2(0, 24 if _tight else 28)
			if ids.size() > 4:
				btn.theme_type_variation = CombatLook.SLIM_BUTTON
				btn.custom_minimum_size.y = 20 if _tight else 25
			btn.add_theme_font_size_override("font_size", 14)
			btn.pressed.connect(func(): target_chosen.emit(id))
			parts.add_child(btn)
			_part_buttons[id] = btn
			var bar := ProgressBar.new()
			bar.name = "Bar"
			bar.show_percentage = false
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			CombatLook.thin_bar(bar, Color("#e23a2a"))
			btn.add_child(bar)
			bar.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
			bar.offset_left = -70
			bar.offset_right = -10
			bar.offset_top = -4
			bar.offset_bottom = 4
	var aiming := duel.needs_target()
	for id in _part_buttons:
		var btn: Button = _part_buttons[id]
		var little: bool = id == DuelData.LITTLE_ONES
		var p: Dictionary = duel.parts.get(id, { "hp": duel.ways.brood, "max_hp": DuelData.BROOD_MAX })
		var dead: bool = id not in duel.targets()
		if little:
			btn.text = "Piccoli: %d" % duel.ways.brood if not dead else "Piccoli: nessuno"
			btn.tooltip_text = "Finché ce n'è uno, al mostro arriva solo metà dei colpi. A fine scambio mordono, e i morsi non si parano."
		else:
			var worth: float = DuelData.WEAPONS[duel.command]["parts"][DuelData.like(id, duel.ways.family)] if aiming else 1.0
			var mark := "" if dead or not aiming else ("  ⬆" if worth >= 1.25 else ("  −" if worth <= 0.8 else ""))
			btn.text = duel.part_name(id) + (" — distrutta" if duel.is_broken(id) else (" — in alto" if dead else (" — protetta" if id == duel.covered and not duel.intent_hidden() else mark)))
			btn.tooltip_text = "Se si rompe: %s, e il mostro resta stordito per uno scambio (mai due volte di fila)." % DuelData.parts_of(duel.ways.family)[id]["broken"]
		btn.disabled = dead or not aiming
		btn.set_pressed_no_signal(aiming and id == duel.target)
		var bar: ProgressBar = btn.get_node("Bar")
		bar.visible = not dead
		bar.max_value = p["max_hp"]
		bar.value = p["hp"]


# --- I carichi della navicella di supporto ---

## Un pulsante per carico a bordo: uno per scambio, e il Robot attacca lo stesso.
func _refresh_loads() -> void:
	loads.visible = duel.hold.any(func(s): return not s["used"])
	if loads.get_child_count() != duel.hold.size():
		UiBits.clear(loads)
		for i in duel.hold.size():
			loads.add_child(_load_button(duel.hold[i]["id"], i))
	var best := duel.useful_load() if duel.stage == BossDuel.Stage.DECIDE and duel.called == "" else ""
	for i in duel.hold.size():
		var b: Button = loads.get_child(i)
		var id: String = b.get_meta("id")
		var why := duel.load_unavailable(id) if not duel.hold[i]["used"] else "Già usato in questo scontro"
		b.disabled = why != ""
		b.tooltip_text = "%s: %s.\n%s" % [SupportShip.load_name(id), SupportShip.LOADS[id]["text"],
			why if why != "" else "La navicella lo porta subito, e il Robot attacca lo stesso. Uno per scambio (%s)." % b.get_meta("key")]
		b.add_theme_color_override("font_color", UiPalette.YELLOW if id == best else UiPalette.TEXT)
		b.modulate.a = 0.35 if duel.hold[i]["used"] else 1.0


func _load_button(id: String, i: int) -> Button:
	var b := Button.new()
	b.set_meta("id", id)
	b.set_meta("key", LOAD_KEYS[i])
	b.set_meta("muto", true)
	b.focus_mode = Control.FOCUS_NONE
	b.icon = CombatLook.icon("arma_a_chiamata" if id == "arma" else id)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.add_theme_constant_override("icon_max_width", 26)
	b.add_theme_constant_override("h_separation", 5)
	b.add_theme_font_size_override("font_size", 13)
	b.text = LOAD_KEYS[i] if _tight else "%s\n%s" % [SupportShip.LOADS[id]["short"], LOAD_KEYS[i]]
	b.custom_minimum_size = Vector2(56 if _tight else 98, 40 if _tight else 46)
	b.pressed.connect(func(): load_called.emit(id))
	return b


# --- La macchina finale ---

func _build_machine() -> void:
	machine.name = "Machine"
	machine.add_theme_constant_override("separation", 14)
	add_child(machine)
	_fire.set_meta("muto", true)
	_fire.focus_mode = Control.FOCUS_NONE
	_fire.custom_minimum_size = Vector2(330, 32)
	_fire.add_theme_font_override("font", CombatLook.DISPLAY)
	_fire.add_theme_font_size_override("font_size", 17)
	for look: Array in [["normal", 0.35, 1.0], ["hover", 0.5, 1.0], ["pressed", 0.2, 1.0], ["disabled", 0.12, 0.35]]:
		var c: Color = AssaultScene.COLORS.get(GameState.energy_type, Color.WHITE)
		_fire.add_theme_stylebox_override(look[0], CombatLook.plate(Color("#0c1420").lerp(c, look[1]), Color(c, look[2]), 8, 2, 0))
	_fire.add_theme_color_override("font_color", Color.WHITE)
	_fire.pressed.connect(func(): machine_ordered.emit())
	machine.add_child(_fire)
	_armour.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_armour.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_armour.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_armour.add_theme_font_size_override("font_size", 14)
	machine.add_child(_armour)


## Il pulsante per farla sparare, quanti colpi restano, e com'è la corazza adesso.
func _refresh_machine() -> void:
	var cm := duel.cm
	machine.visible = cm.is_second_form()
	if not machine.visible:
		return
	_fire.visible = duel.has_machine()
	var left: int = cm.machine.get("open", 0)
	_armour.text = "Corazza chiusa: le tue armi gli fanno metà danno." if left <= 0 else ("Corazza distrutta: non si chiude più." if left > 99 \
		else "Corazza aperta: %s danno pieno." % ("in questo scambio" if left == 1 else "per %d scambi" % left))
	_armour.add_theme_color_override("font_color", UiPalette.WARNING if left <= 0 else UiPalette.GOOD)
	if not _fire.visible:
		return
	var why := cm.machine_unavailable()
	var shots: int = cm.machine["shots"]
	_fire.disabled = why != ""
	_fire.text = "%s %s  (M)  %s" % [AssaultData.MACHINES[GameState.energy_type]["icon"], "FUOCO!" if _tight else "FUOCO ALLA MACCHINA!", "🔴".repeat(shots) + "⚫".repeat(FinalAssault.shots() - shots)]
	_fire.tooltip_text = "%s: %s\nNon consuma lo scambio: poi attacchi lo stesso." % [StoryManager.project_name(), FinalAssault.effect_line(cm.machine["power"])] if why == "" else why
	if why != "" and shots > 0:
		_armour.text += " %s." % why


# --- Previsione ---

func _refresh_forecast() -> void:
	var pilot := duel.cm.lead_pilot()
	if pilot != _shown_pilot:
		_shown_pilot = pilot
		UiBits.clear(_face)
		if pilot != null:
			_face.add_child(UiBits.portrait(pilot, 44.0))
	var who := "Il tuo ordine" if duel.ordered or pilot == null else "%s propone" % pilot.short_name()
	var text := "%s: %s" % [who, DuelData.NAMES.get(duel.command, duel.command)]
	if duel.culling():
		var gone := duel.ways.culled(duel.command)
		text += " sui piccoli. %s." % ("Li spazza via tutti" if gone >= duel.ways.brood else ("Ne toglie circa %d" % gone if gone > 1 else "Ne toglie uno"))
	elif duel.needs_target():
		text += " su %s. Danni: circa %d" % [duel.part_name(duel.target).to_lower(), duel.forecast()]
		var left: int = duel.parts[duel.target]["hp"]
		text += ", bastano a romperla." if duel.forecast() >= left and not duel.is_broken(duel.target) else "."
	elif DuelData.DESCRIPTIONS.has(duel.command):
		text += ". %s." % DuelData.DESCRIPTIONS[duel.command]
	if duel.momentum > 0:
		text += "  Slancio: +%d%%." % roundi(duel.momentum * BossDuel.MOMENTUM_STEP * 100)
	forecast.text = duel.message if duel.message != "" else text
