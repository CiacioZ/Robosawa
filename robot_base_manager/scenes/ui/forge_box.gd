# forge_box.gd - Le armi da costruire, nel riquadro dell'Armeria (2026-12-31)
# Una riga per arma: contro chi serve, quanto costa o a che punto è. Se ne costruisce una alla volta.
# Le regole sono in Armory.
class_name ForgeBox
extends VBoxContainer

signal requested(id: String)

var resource_manager: ResourceManager
var now_label := Label.new()
var _rows := {}                    # arma → { button, state, bar, against }


func _init() -> void:
	name = "ForgeBox"
	add_theme_constant_override("separation", 5)
	var title := Label.new()
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	title.text = "ARMI PER IL ROBOT"
	add_child(title)
	for id: String in DuelData.FORGED_WEAPONS:
		add_child(_row(id))
	now_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	now_label.custom_minimum_size.x = 60
	now_label.theme_type_variation = RobosawaTheme.MUTED_LABEL
	add_child(now_label)
	add_child(HSeparator.new())


func _row(id: String) -> Control:
	var row := HBoxContainer.new()
	row.name = id
	row.add_theme_constant_override("separation", 8)
	row.tooltip_text = ArmsBox.tip(id)
	var icon := TextureRect.new()
	icon.texture = CombatLook.icon(id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(32, 32)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var title := Label.new()
	title.text = DuelData.NAMES[id]
	title.clip_text = true
	text.add_child(title)
	var against := Label.new()
	against.theme_type_variation = RobosawaTheme.MUTED_LABEL
	against.add_theme_font_size_override("font_size", 13)
	against.text = "contro " + " e ".join(DuelData.COUNTERS[id].map(func(f): return EnemyData.FAMILIES[f]["name"]))
	against.clip_text = true
	text.add_child(against)
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.001
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	text.add_child(bar)
	var state := Label.new()
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(state)
	var button := Button.new()
	button.name = "Build"
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(func(): requested.emit(id))
	row.add_child(button)
	_rows[id] = { "button": button, "state": state, "bar": bar, "against": against }
	return row


func refresh() -> void:
	var making: String = Armory.state()["making"]
	for id: String in _rows:
		var row: Dictionary = _rows[id]
		var done: bool = id in Armory.state()["built"]
		var busy := id == making
		var button: Button = row["button"]
		button.visible = not done and not busy
		button.text = "%d⚙️ %d💾" % [Armory.PLANS[id]["metal"], Armory.PLANS[id]["data"]]
		button.disabled = Armory.plan_error(id) != ""
		button.tooltip_text = Armory.plan_error(id) if button.disabled else "Costruisci %s: si paga adesso" % Armory.article(id)
		(row["bar"] as ProgressBar).visible = busy
		(row["bar"] as ProgressBar).value = Armory.progress()
		(row["against"] as Label).visible = not busy
		var state: Label = row["state"]
		state.visible = done or busy
		state.text = "🔧 %d%%" % int(Armory.progress() * 100) if busy else ("✅ montata" if id in Armory.mounted() else "✅ pronta")
		state.add_theme_color_override("font_color", UiPalette.GOOD if done else UiPalette.MUTED)
	now_label.text = _now_text(making)


func _now_text(making: String) -> String:
	if Armory.to_build().is_empty():
		return "Le armi sono tutte costruite. Quali montare lo scegli dal pannello del Robot."
	if making == "":
		return "Scegli l'arma da costruire. Poi la monti dal pannello del Robot: ne porta quattro."
	var rate := resource_manager.forge_rate() if resource_manager != null else 0.0
	if rate <= 0.0:
		return "%s aspetta: %s." % [DuelData.NAMES[making], _why_stopped()]
	var cycles := ceili((Armory.PLANS[making]["work"] - Armory.state()["work"]) / rate)
	return "Ci lavorano adesso: ancora circa %d min di turno." % maxi(roundi(cycles * ResourceManager.BASE_PRODUCTION_INTERVAL / 60.0), 1)


## Perché adesso non ci lavora nessuno.
func _why_stopped() -> String:
	var room := Armory.room()
	if room == null:
		return "l'Armeria non c'è più"
	if not StaffRules.is_staffed(room):
		return "serve un Tecnico Hangar"
	if not room.is_active or not room.powered:
		return "la stanza è senza corrente"
	if not StaffRules.is_manned(room):
		return "a quest'ora non c'è nessuno di turno"
	return "la stanza adesso non può lavorare"
