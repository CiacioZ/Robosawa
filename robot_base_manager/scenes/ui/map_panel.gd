# map_panel.gd - Pannello della mappa del mondo (GDD §6.3)
# Il planisfero in pixel art (WorldMapView) con le regioni colorate secondo il Panico e, sopra
# l'oceano, la scheda della regione scelta: cartolina, Panico, finanziamento, bonus, stato (attaccata,
# ritirata, base), missione ONU e, con la Fortezza Itinerante, il pulsante per spostare la base.
extends PanelContainer

signal closed
signal move_requested(region_id: String)

@onready var summary_label := $VBox/SummaryLabel
@onready var mission_label := $VBox/MissionLabel
@onready var world_map: WorldMapView = $VBox/Body/WorldMap
@onready var close_button := $VBox/Header/CloseButton

## Regione mostrata nella scheda ("" = la più importante: attaccata, poi la base)
var selected := ""
var card: PanelContainer
## Nome della regione nella scheda
var card_title: Label

## Larghezza della cartolina: segue la mappa, per stare nel Pacifico senza coprire le terre
const CARD_WIDTH := Vector2(188, 224)
const CARD_SHARE := 0.24
const CARD_GAP := 8.0


func _ready() -> void:
	close_button.pressed.connect(func(): closed.emit())
	world_map.region_selected.connect(func(id: String):
		selected = id
		_fill_details())
	world_map.resized.connect(_fill_details)


func refresh() -> void:
	summary_label.text = "Finanziamento: %d💰 a ciclo%s · Panico medio: %d · Prossimo attacco: %s%s" % [
		WorldManager.funding(), " (+%d%% con l'arresto)" % roundi((StoryData.ARREST_FUNDING - 1.0) * 100) if StoryManager.sends_soldiers() else "",
		int(WorldManager.average_panic()), _attack_text(),
		" · ☄ %s" % ProjectText.gate() if StoryManager.act() == 3 else ""]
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
	world_map.refresh()
	_fill_details()


## La scheda della regione scelta, appoggiata sull'oceano in basso a sinistra.
func _fill_details() -> void:
	world_map.selected = selected
	if card != null:
		card.queue_free()
		card = null
	if not GameState.regions.has(selected):
		return
	var map := world_map.map_rect()
	card = _region_card(selected, clampf(floorf(map.size.x * CARD_SHARE) - CARD_GAP - 18.0, CARD_WIDTH.x, CARD_WIDTH.y))
	world_map.add_child(card)
	card.size = card.get_combined_minimum_size()
	card.position = Vector2(map.position.x + CARD_GAP, map.end.y - CARD_GAP - card.size.y).round()


func _attack_text() -> String:
	if WorldManager.is_alarm():
		return "IN CORSO (%d s)" % (GameState.attack["countdown"] * ResourceManager.BASE_PRODUCTION_INTERVAL)
	return "tra %d s" % (GameState.attack_timer * ResourceManager.BASE_PRODUCTION_INTERVAL)


func _region_card(id: String, width: float) -> PanelContainer:
	var region: Dictionary = GameState.regions[id]
	var panel := PanelContainer.new()
	var attacked: bool = WorldManager.is_alarm() and id in GameState.attack["targets"]
	panel.add_theme_stylebox_override("panel", RobosawaTheme.panel_style(UiPalette.DANGER if attacked else UiPalette.YELLOW, Vector2(8, 8)))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	box.add_child(_postcard(id, width, attacked, region["withdrawn"]))
	panel.tooltip_text = "Da queste parti arrivano %s.%s Solo la nemesi della tua Tesi può spuntare dappertutto." % [WorldManager.wildlife(id),
		" È la tua regione: se li è tirati dietro la base." if id == GameState.home_region else ""]

	var title := Label.new()
	title.theme_type_variation = RobosawaTheme.HEADER_LABEL
	title.add_theme_font_size_override("font_size", 16)
	title.text = "%s%s" % ["🏠 " if id == GameState.home_region else "", WorldManager.region_name(id)]
	if attacked:
		title.add_theme_color_override("font_color", UiPalette.DANGER)
	elif region["withdrawn"]:
		title.add_theme_color_override("font_color", UiPalette.MUTED)
	card_title = title
	box.add_child(title)

	var panic := ProgressBar.new()
	panic.max_value = 100
	panic.value = region["panic"]
	panic.show_percentage = false
	panic.custom_minimum_size = Vector2(0, 12)
	# Dal verde (calma) al rosso (sull'orlo del ritiro)
	panic.add_theme_stylebox_override("fill", RobosawaTheme.bar_fill(UiPalette.GOOD.lerp(UiPalette.DANGER, region["panic"] / 100.0)))
	box.add_child(panic)

	var info := Label.new()
	info.add_theme_font_size_override("font_size", 13)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var funding: float = 0.0 if region["withdrawn"] else WorldData.REGIONS[id]["funding"] * (1.0 - region["panic"] / 100.0)
	info.text = "Panico %d · %.1f💰 a ciclo\nSe difesa: %s" % [region["panic"], funding, WorldData.bonus_text(id)]
	if not GameState.mission.is_empty() and GameState.mission.get("region", "") == id:
		info.text += "\n🇺🇳 Da proteggere"
	# Sulla mappa più piccola, col pulsante della Fortezza, la scheda coprirebbe i nomi: resta nel suggerimento
	if StoryManager.act() == 3 and not region["withdrawn"] and (world_map.size.y >= 440.0 or GameState.base_type != GameData.BaseType.FORTEZZA_ITINERANTE):
		info.text += "\n" + FinalAssault.ship_text(id)
	info.custom_minimum_size = Vector2(width, 0)
	box.add_child(info)

	# Fortezza Itinerante: la base può spostarsi
	if GameState.base_type == GameData.BaseType.FORTEZZA_ITINERANTE and id != GameState.home_region:
		var move := Button.new()
		if WorldManager.is_travelling():
			move.text = "In arrivo" if GameState.base_travel["to"] == id else "Fortezza in viaggio"
			move.disabled = true
		else:
			move.tooltip_text = "Sposta qui la base"
			move.text = "Sposta qui (%d⚡, %d s)" % [WorldManager.TRAVEL_ENERGY,
				WorldManager.TRAVEL_CYCLES * ResourceManager.BASE_PRODUCTION_INTERVAL]
			move.disabled = GameState.resources["energia"] < WorldManager.TRAVEL_ENERGY
		move.pressed.connect(func(): move_requested.emit(id))
		box.add_child(move)
	return panel


## La cartolina della regione, con scritto che mostri ci sono da quelle parti: arrossata se è sotto
## attacco (e il Radar dice chi è), grigia se si è ritirata.
func _postcard(id: String, width: float, attacked: bool, withdrawn: bool) -> TextureRect:
	var views: Dictionary = PixelArt.spec().get("world", {}).get("views", {})
	var cell := PixelArt.vec(views.get("size"), Vector2(112, 48))
	var picture := UiBits.region(views.get("image", ""), Rect2(Vector2((WorldMapView.region_number(id) - 1) * cell.x, 0), cell))
	var view := UiBits.art(picture, Vector2(width, roundf(width * cell.y / cell.x)))
	var who := _badge(view, EnemyManager.who_comes(id) if attacked else WorldManager.wildlife(id), UiPalette.DANGER if attacked else UiPalette.BORDER_LIGHT)
	who.anchor_top = 1.0
	who.anchor_bottom = 1.0
	who.grow_vertical = Control.GROW_DIRECTION_BEGIN
	who.offset_left = 4
	who.offset_top = -4
	who.offset_bottom = -4
	if attacked or withdrawn:
		view.self_modulate = Color(1.0, 0.62, 0.55) if attacked else Color(0.5, 0.55, 0.62)
		_badge(view, "⚠ ATTACCATA" if attacked else "Ritirata", UiPalette.DANGER if attacked else UiPalette.MUTED).position = Vector2(4, 4)
	return view


func _badge(view: Control, words: String, border: Color) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", PixelStyle.plate(Color(UiPalette.INK, 0.86), border, Vector2(6, 1)))
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var text := Label.new()
	text.text = words
	text.add_theme_font_size_override("font_size", 13)
	badge.add_child(text)
	view.add_child(badge)
	return badge
