# city_choice_panel.gd - Due città attaccate, se ne difende una (2026-12-31)
# Ogni città ha una scheda col suo paesaggio, il mostro che c'è arrivato (o la sua sagoma, senza un
# Radar), che cosa si guadagna a difenderla e che cosa succede a lasciarla. Le due città hanno mostri
# diversi: si sceglie anche quale affrontare. Il gioco è in pausa finché non si decide.
class_name CityChoicePanel
extends Control

signal chosen(region: String)

const WIDTH := 470.0               # quanto è larga una scheda
const HIGH := [200.0, 152.0]       # quanto è alta la figura, e quanto se lo schermo è basso

var wait := Button.new()
var buttons: Array[Button] = []    # uno per città, nell'ordine delle schede
var note := Label.new()
var _cards := HBoxContainer.new()
var _targets := []


static func create(parent: Control) -> CityChoicePanel:
	var panel := CityChoicePanel.new()
	panel.name = "CityChoicePanel"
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
	frame.add_theme_stylebox_override("panel", RobosawaTheme.window_style(Vector2(18, 12)))
	center.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	frame.add_child(box)
	var title := Label.new()
	title.text = "DUE CITTÀ SOTTO ATTACCO"
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)
	_cards.add_theme_constant_override("separation", 12)
	box.add_child(_cards)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	box.add_child(foot)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	note.add_theme_font_size_override("font_size", 14)
	foot.add_child(note)
	wait.text = "Non ancora"
	wait.custom_minimum_size = Vector2(150, 42)
	wait.focus_mode = Control.FOCUS_NONE
	wait.pressed.connect(close)
	foot.add_child(wait)


func is_open() -> bool:
	return visible


func open(targets: Array) -> void:
	_targets = targets
	UiBits.clear(_cards)
	buttons.clear()
	for region: String in targets:
		_cards.add_child(_card(region))
	note.text = "Dove vai tu? L'altra la difende %s, ma così combatti senza il suo aiuto. %s." % [StoryManager.black_robot(), StoryManager.risk_text()] \
		if StoryManager.ally_can_go() else "Il Robot è uno solo: puoi difenderne una. Quella che salvi dà il bonus doppio."
	visible = true
	move_to_front()
	Audio.play("squillo_dramma")
	get_tree().paused = true


func close() -> void:
	if visible:
		visible = false
		get_tree().paused = false


func choose(region: String) -> void:
	close()
	chosen.emit(region)


func _card(region: String) -> PanelContainer:
	var enemy := EnemyManager.encounter_at(region)
	var known := EnemyManager.radar_level() >= EnemyManager.RADAR_FAMILY
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", RobosawaTheme.panel_style(UiPalette.BORDER, Vector2(8, 8)))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	panel.add_child(box)
	var window := Control.new()
	window.custom_minimum_size = Vector2(WIDTH, HIGH[0] if get_viewport_rect().size.y >= 640.0 else HIGH[1])
	window.clip_contents = true
	var picture := PlaceView.new()
	window.add_child(picture)
	picture.show_place(region, enemy, known)
	box.add_child(window)

	var head := _line(box, "%s%s" % ["🏠 " if region == GameState.home_region else "", WorldManager.region_name(region)], UiPalette.YELLOW, 20)
	head.theme_type_variation = RobosawaTheme.HEADER_LABEL
	head.add_theme_font_size_override("font_size", 20)
	var beast: String = EnemyManager.species(enemy, region)[0]
	if known:
		_line(box, EnemyManager.describe(enemy, region), UiPalette.TEXT, 16, true)
	else:
		_line(box, "Mostro sconosciuto: per riconoscerlo serve un Radar", UiPalette.TEXT, 16, true)
	if EnemyManager.radar_level() >= EnemyManager.RADAR_DETAILS:
		_line(box, EnemyManager.abilities(enemy), UiPalette.MUTED)
	elif not known:
		_line(box, "Da quelle parti di solito arrivano %s" % WorldManager.wildlife(region), UiPalette.MUTED)
	if known:
		_line(box, weak_text(beast), UiPalette.GOOD if EnemyManager.weak_spot(beast) != "" else UiPalette.MUTED)
		var made := Armory.made_for(enemy.get("family", ""))
		if made in Armory.owned():
			_line(box, "★ Hai montato %s: è l'arma fatta per lui" % Armory.article(made) if made in Armory.mounted() \
				else "L'arma fatta per lui, %s, non è montata" % Armory.article(made), UiPalette.GOOD if made in Armory.mounted() else UiPalette.WARNING)
	var helped := StoryManager.ally_can_go()
	_line(box, "Se la difendi: Panico −%d, %s%s" % [-WorldManager.VICTORY_PANIC, WorldData.bonus_text(region), "" if helped else " ×%d" % WorldManager.DILEMMA_BONUS], UiPalette.GOOD)
	_line(box, _left_alone(region, helped), UiPalette.MUTED if helped else UiPalette.DANGER)
	if region == GameState.home_region:
		_line(box, "È la tua regione: il Robot arriva prima, ma i colpi cadono anche sulla base", UiPalette.WARNING)
	elif SupportShip.is_modular() and SupportShip.is_far(region):
		_line(box, "È lontana: dalla catapulta il lancio è più difficile", UiPalette.WARNING)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(space)
	var button := Button.new()
	button.text = "Difendi %s (%d)" % [WorldManager.region_name(region), buttons.size() + 1]
	button.theme_type_variation = RobosawaTheme.PRIMARY_BUTTON
	button.custom_minimum_size = Vector2(0, 42)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 17)
	button.pressed.connect(func(): choose(region))
	buttons.append(button)
	box.add_child(button)
	return panel


## Che cosa si sa del punto debole di un mostro: lo si scopre colpendolo, o con un Radar di livello 2.
static func weak_text(beast: String) -> String:
	var weak := EnemyManager.weak_spot(beast)
	if weak != "":
		return "Punto debole: %s" % DuelData.NAMES[weak]
	return "Già affrontato: il punto debole non l'hai ancora trovato" if GameState.bestiary.has(beast) else "Mai affrontato: il punto debole è da scoprire"


func _left_alone(region: String, helped: bool) -> String:
	if helped:
		return "Se la lasci a %s: la salva %d volte su 10" % [StoryManager.black_robot(), roundi(StoryData.ALLY_SAVES * 10)]
	var panic: int = GameState.regions[region]["panic"]
	var after := mini(panic + WorldManager.UNDEFENDED_PANIC, WorldManager.WITHDRAW_PANIC)
	return "Se la lasci: Panico da %d a %d%s" % [panic, after, ", e si ritira" if after >= WorldManager.WITHDRAW_PANIC else ""]


func _line(box: Container, text: String, color: Color, font_size := 14, bold := false) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(WIDTH, 0)
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	if bold:
		label.add_theme_font_override("font", CombatLook.TEXT_BOLD)
	box.add_child(label)
	return label


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				close()
			KEY_1, KEY_KP_1:
				choose(_targets[0])
			KEY_2, KEY_KP_2:
				choose(_targets[1])
	get_viewport().set_input_as_handled()
