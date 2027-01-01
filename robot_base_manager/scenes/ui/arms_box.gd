# arms_box.gd - Le quattro armi montate, nel pannello del Robot (2026-12-31)
# Un posto per arma: si sceglie tra quelle che si hanno. Finché non se n'è costruita nessuna nell'Armeria
# c'è solo l'elenco. Sotto, il consiglio per il prossimo mostro, se il Radar lo riconosce, e quanto
# ritardano i cambi fatti dopo l'allarme. Le regole sono in Armory.
class_name ArmsBox
extends VBoxContainer

signal swapped

var note := Label.new()
var _title := Label.new()
var _list := Label.new()
var _grid := GridContainer.new()
var _slots: Array[OptionButton] = []
var _owned := []


func _init() -> void:
	name = "ArmsBox"
	add_theme_constant_override("separation", 4)
	add_child(HSeparator.new())
	_title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	_title.text = "ARMI MONTATE"
	add_child(_title)
	_wrap(_list)
	add_child(_list)
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 4)
	add_child(_grid)
	for i in Armory.SLOTS:
		var choice := OptionButton.new()
		choice.fit_to_longest_item = false
		choice.clip_text = true
		choice.custom_minimum_size.x = 60
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		choice.add_theme_constant_override("icon_max_width", 24)
		choice.add_theme_font_size_override("font_size", 14)
		choice.item_selected.connect(func(k: int): _choose(i, k))
		_grid.add_child(choice)
		_slots.append(choice)
	_wrap(note)
	note.theme_type_variation = RobosawaTheme.MUTED_LABEL
	add_child(note)


func _wrap(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 60


func _choose(slot: int, k: int) -> void:
	if Armory.mount(slot, _owned[k]):
		Audio.play("assetto")
		swapped.emit()
	refresh()


func refresh() -> void:
	visible = GameState.robot != null
	if not visible:
		return
	var mounted := Armory.mounted()
	var some := not Armory.spare().is_empty()
	_list.visible = not some
	_list.text = " · ".join(mounted.map(func(id): return DuelData.NAMES[id]))
	_grid.visible = some
	var owned := Armory.owned()
	if owned != _owned or _slots[0].item_count != owned.size():
		_owned = owned
		for choice in _slots:
			choice.clear()
			for id: String in owned:
				choice.add_icon_item(CombatLook.icon(DuelConsole.ICONS.get(id, id)), DuelConsole.SHORT_NAMES[id])
				choice.set_item_tooltip(choice.item_count - 1, tip(id))
				choice.get_popup().set_item_icon_max_width(choice.item_count - 1, 24)
	for i in Armory.SLOTS:
		_slots[i].select(owned.find(mounted[i]))
		_slots[i].tooltip_text = tip(mounted[i])
	note.text = _note_text()


## Che cosa conviene montare, e quanto costa farlo adesso.
func _note_text() -> String:
	var lines := []
	var foe := _next_family()
	var made := Armory.made_for(foe)
	if made != "":
		var against := EnemyData.FAMILIES[foe]["name"] as String
		var weapon := Armory.article(made)
		if made in Armory.mounted():
			lines.append("✅ Contro %s hai già %s." % [against, weapon])
		elif made in Armory.owned():
			lines.append("★ In arrivo %s: monta %s." % [against, weapon])
		elif Armory.room() != null:
			lines.append("In arrivo %s: servirebbe %s, che si costruisce nell'Armeria." % [against, weapon])
	if LiveShow.warning() != "":
		lines.append(LiveShow.warning() + ".")
	if not Armory.reaches_sky():
		lines.append("⚠ Nessuna di queste arriva a chi vola.")
	if Armory.delay() > 0.0:
		lines.append("⚠ Armi cambiate dopo l'allarme: la partenza ritarda di %d s." % int(Armory.delay()))
	elif WorldManager.is_alarm() and _grid.visible:
		lines.append("L'allarme è già suonato: ogni arma cambiata adesso ritarda la partenza di %d s." % int(Armory.SWAP_SECONDS))
	if lines.is_empty():
		lines.append("Si cambiano quando vuoi. Con l'allarme già suonato, %d s di ritardo per arma." % int(Armory.SWAP_SECONDS) if _grid.visible \
			else "Nell'Armeria (🏗 Costruisci) se ne costruiscono altre quattro, ognuna fatta contro certi mostri." if Armory.room() == null \
			else "L'Armeria c'è: scegli da lì la prossima arma da costruire.")
	return "\n".join(lines)


## La famiglia del prossimo mostro, se il Radar la riconosce ("" se no).
static func _next_family() -> String:
	if EnemyManager.radar_level() < EnemyManager.RADAR_FAMILY and not GameState.next_enemy.get("general", false):
		return ""
	var where := WorldManager.defending()
	return (EnemyManager.encounter_at(where) if where != "" else GameState.next_enemy).get("family", "")


## «Lama Stellare: tieni premuto…» più contro chi va bene, per i suggerimenti.
static func tip(id: String) -> String:
	var text := "%s. %s" % [DuelData.NAMES[id], DuelData.WEAPONS[id]["desc"]]
	var foes := DuelData.COUNTERS.get(id, []).map(func(f): return EnemyData.FAMILIES[f]["name"]) as Array
	if not foes.is_empty():
		text += "\nFatta contro: %s." % " e ".join(foes)
	text += "\n%s" % ("Arriva anche a chi vola." if DuelData.WEAPONS[id]["air"] else "Non arriva a chi vola.")
	return text
