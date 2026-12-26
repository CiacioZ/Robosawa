# map_panel.gd - Pannello della mappa del mondo (GDD §6.3)
# Il planisfero in pixel art (WorldMapView) con le regioni colorate secondo il Panico e,
# a lato, la scheda della regione scelta: Panico, finanziamento, bonus, stato (attaccata,
# ritirata, base), missione ONU e, con la Fortezza Itinerante, il pulsante per spostare la base.
extends PanelContainer

signal closed
signal move_requested(region_id: String)

@onready var summary_label := $VBox/SummaryLabel
@onready var mission_label := $VBox/MissionLabel
@onready var world_map: WorldMapView = $VBox/Body/WorldMap
@onready var details: HBoxContainer = $VBox/Body/Details
@onready var close_button := $VBox/Header/CloseButton

## Regione mostrata nella scheda ("" = la più importante: attaccata, poi la base)
var selected := ""


func _ready() -> void:
	close_button.pressed.connect(func(): closed.emit())
	world_map.region_selected.connect(func(id: String):
		selected = id
		_fill_details())


func refresh() -> void:
	summary_label.text = "Finanziamento: %d💰 a ciclo · Panico medio: %d · Prossimo attacco: %s" % [
		WorldManager.funding(), int(WorldManager.average_panic()), _attack_text()]
	mission_label.text = "🇺🇳 Nessuna missione del Consiglio ONU in corso"
	if not GameState.mission.is_empty():
		var deadline := "al prossimo scontro" if GameState.mission["type"] == WorldManager.MissionType.VINCI \
			else "%d s" % (GameState.mission["cycles_left"] * ResourceManager.BASE_PRODUCTION_INTERVAL)
		mission_label.text = "🇺🇳 Missione ONU: %s (%s) · se fallisce: Panico +%d in %s" % [GameState.mission["text"],
			deadline, WorldManager.MISSION_PENALTY, WorldManager.region_name(GameState.mission.get("region", GameState.home_region))]
	if selected == "" or not GameState.regions.has(selected):
		selected = GameState.home_region
		if WorldManager.is_alarm() and not GameState.attack["targets"].is_empty():
			selected = GameState.attack["targets"][0]
	world_map.selected = selected
	world_map.queue_redraw()
	_fill_details()


## La scheda della regione scelta sulla mappa.
func _fill_details() -> void:
	for child in details.get_children():
		details.remove_child(child)
		child.queue_free()
	world_map.selected = selected
	if GameState.regions.has(selected):
		details.add_child(_region_card(selected))
	var hint := Label.new()
	hint.text = "Clicca una regione sulla mappa per vederne i dettagli."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(240, 0)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.theme_type_variation = RobosawaTheme.MUTED_LABEL
	details.add_child(hint)


func _attack_text() -> String:
	if WorldManager.is_alarm():
		return "IN CORSO (%d s)" % (GameState.attack["countdown"] * ResourceManager.BASE_PRODUCTION_INTERVAL)
	return "tra %d s" % (GameState.attack_timer * ResourceManager.BASE_PRODUCTION_INTERVAL)


func _region_card(id: String) -> Control:
	var region: Dictionary = GameState.regions[id]
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	card.add_child(box)

	var title := Label.new()
	title.text = "%s%s" % ["🏠 " if id == GameState.home_region else "", WorldManager.region_name(id)]
	if WorldManager.is_alarm() and id in GameState.attack["targets"]:
		title.text += "  ⚠ ATTACCATA"
		title.add_theme_color_override("font_color", UiPalette.DANGER)
	elif region["withdrawn"]:
		title.text += "  (ritirata)"
		title.add_theme_color_override("font_color", UiPalette.MUTED)
	box.add_child(title)

	var panic := ProgressBar.new()
	panic.max_value = 100
	panic.value = region["panic"]
	panic.show_percentage = false
	panic.custom_minimum_size = Vector2(0, 12)
	# Dal verde (calma) al rosso (sull'orlo del ritiro)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiPalette.GOOD.lerp(UiPalette.DANGER, region["panic"] / 100.0)
	panic.add_theme_stylebox_override("fill", fill)
	box.add_child(panic)

	var info := Label.new()
	info.add_theme_font_size_override("font_size", 13)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var funding: float = 0.0 if region["withdrawn"] else WorldData.REGIONS[id]["funding"] * (1.0 - region["panic"] / 100.0)
	info.text = "Panico %d · %.1f💰 a ciclo\nSe difesa: %s" % [region["panic"], funding, WorldData.bonus_text(id)]
	if not GameState.mission.is_empty() and GameState.mission.get("region", "") == id:
		info.text += "\n🇺🇳 Da proteggere"
	box.add_child(info)

	# Fortezza Itinerante: la base può spostarsi
	if GameState.base_type == GameData.BaseType.FORTEZZA_ITINERANTE and id != GameState.home_region:
		var move := Button.new()
		if WorldManager.is_travelling():
			move.text = "In viaggio verso %s" % WorldManager.region_name(GameState.base_travel["to"]) \
				if GameState.base_travel["to"] == id else "Fortezza in viaggio"
			move.disabled = true
		else:
			move.text = "Sposta qui la base (%d⚡, %d s)" % [WorldManager.TRAVEL_ENERGY,
				WorldManager.TRAVEL_CYCLES * ResourceManager.BASE_PRODUCTION_INTERVAL]
			move.disabled = GameState.resources["energia"] < WorldManager.TRAVEL_ENERGY
		move.pressed.connect(func(): move_requested.emit(id))
		box.add_child(move)
	return card
