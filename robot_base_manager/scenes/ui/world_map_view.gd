# world_map_view.gd - Planisfero in pixel art della mappa del mondo (GDD §6.3)
# Tre piani: le terre e il mare (mondo.png con mappa.gdshader: regioni tinte secondo il Panico,
# onde, notte, nuvole), le figurine (base, navi aliene, città, bandiera ONU, Robot nero e, nell'Atto
# III, il varco che si allarga a ogni attacco) in pixel d'arte, le targhette coi nomi. Passando col mouse si vede la regione, cliccando la si sceglie.
# I disegni e i loro dati ("world" in art.json) vengono da tools/art/scontro/mondo.py.
class_name WorldMapView
extends Control

signal region_selected(id: String)

const LAND_CALM := Color("#7ba848")
const LAND_WORRIED := Color("#f0a52c")
const LAND_PANIC := Color("#d8341c")
const LAND_WITHDRAWN := Color("#7b8590")
## Da questo Panico in su le città cominciano a bruciare
const FIRES_FROM := 40
## Il sole fa il giro del mondo in cinque minuti (gradi al secondo)
const SUN_SPEED := 1.2
## Fin dove un clic in mare vale per la terra vicina (pixel d'arte)
const REACH := 4
## Cornice del monitor, in punti
const FRAME := 5.0
const NAME_SIZE := 14
const SMALL_SIZE := 12
## Fotogrammi delle città in citta.png
enum Town { DAY, NIGHT, FIRE, ABANDONED = 6 }

## Regione scelta (bordo giallo) e sotto il mouse
var selected := ""
var _hover := ""
var _clock := 0.0
var _noon := 0.0                       # longitudine del mezzogiorno all'apertura
var _ground: ColorRect
var _figures: SectionLayer
var _tags: SectionLayer
var _material: ShaderMaterial

static var _cells: Image               # regioni.png: R = numero della regione


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	tooltip_text = " "
	clip_contents = true
	if not load_data():
		return
	_material = ShaderMaterial.new()
	_material.shader = load("res://assets/art/world/mappa.gdshader")
	for key: String in ["ground", "regions", "clouds"]:
		_material.set_shader_parameter(key, PixelArt.texture(_info()[key]))
	_material.set_shader_parameter("lon0", _info()["lon0"])
	_material.set_shader_parameter("top", _info()["top"])
	_ground = ColorRect.new()
	_ground.material = _material
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ground)
	_figures = SectionLayer.new(_paint_figures)
	add_child(_figures)
	_tags = SectionLayer.new(_paint_tags, false)
	add_child(_tags)
	resized.connect(_arrange)
	visibility_changed.connect(_open)
	_arrange()
	_open()


## Alla riapertura è giorno dove sta la base.
func _open() -> void:
	if is_visible_in_tree() and GameState.regions.has(GameState.home_region):
		_noon = _longitude(anchor(GameState.home_region).x) + 25.0


func _process(delta: float) -> void:
	if _ground == null or not is_visible_in_tree():
		return
	_clock += delta
	refresh()


## Aggiorna colori, figurine e targhette.
func refresh() -> void:
	if _ground == null:
		return
	var tints := PackedColorArray()
	tints.resize(16)
	var gone := 0
	for id in region_ids():
		var k := region_number(id)
		tints[k] = region_tint(id)
		if _under_attack(id):
			tints[k] = Color(LAND_PANIC, maxf(tints[k].a, 0.42 + 0.22 * sin(_clock * 6.0)))
		if GameState.regions.has(id) and GameState.regions[id]["withdrawn"]:
			gone |= 1 << k
	_material.set_shader_parameter("tints", tints)
	_material.set_shader_parameter("withdrawn", gone)
	_material.set_shader_parameter("hovered", region_number(_hover))
	_material.set_shader_parameter("selected", region_number(selected))
	_material.set_shader_parameter("select_color", UiPalette.HIGHLIGHT)
	_material.set_shader_parameter("clock", _clock)
	_material.set_shader_parameter("sun", _sun())
	_figures.queue_redraw()
	_tags.queue_redraw()


# --- Dati ---

static func _info() -> Dictionary:
	return PixelArt.spec().get("world", {})


static func load_data() -> bool:
	if _cells != null:
		return true
	var tex := PixelArt.texture(_info().get("regions", ""))
	if tex == null:
		return false
	_cells = tex.get_image()
	if _cells.is_compressed():
		_cells.decompress()
	return true


static func map_size() -> Vector2:
	return PixelArt.vec(_info().get("size"), Vector2(480, 217))


## Regioni presenti nel disegno, nell'ordine dei loro numeri.
static func region_ids() -> Array[String]:
	var out: Array[String] = []
	out.assign(_info().get("names", []))
	return out


## Numero della regione nel disegno (0 = nessuna).
static func region_number(id: String) -> int:
	return (_info().get("names", []) as Array).find(id) + 1


## Punto della mappa (in pixel d'arte) di una regione, dal file delle specifiche.
static func anchor(id: String) -> Vector2:
	return PixelArt.vec(_info().get("anchors", {}).get(id), Vector2(-1, -1))


static func _region_in_cell(x: int, y: int) -> int:
	if y < 0 or y >= _cells.get_height():
		return 0
	return _cells.get_pixel(posmod(x, _cells.get_width()), y).r8


static func _longitude(x: float) -> float:
	return float(_info().get("lon0", -170.0)) + x * 360.0 / map_size().x


# --- Posizioni ---

## Grandezza di un pixel d'arte e angolo in alto a sinistra della mappa.
func _layout() -> Array:
	var art := map_size()
	var px := maxf(minf((size.x - FRAME * 2) / art.x, (size.y - FRAME * 2) / art.y), 0.5)
	return [px, ((size - art * px) / 2.0).floor()]


## La cornice del monitor intorno alla mappa.
func _draw() -> void:
	if _ground == null:
		draw_string(get_theme_default_font(), Vector2(10, 24), "Mappa non disponibile", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		return
	draw_style_box(PixelStyle.plate(UiPalette.INK, UiPalette.BORDER_LIGHT), Rect2(_ground.position, _ground.size).grow(FRAME))


## Il rettangolo della mappa dentro il controllo.
func map_rect() -> Rect2:
	var l := _layout()
	return Rect2(l[1], map_size() * l[0])


func _arrange() -> void:
	var l := _layout()
	_ground.position = l[1]
	_ground.size = map_size() * l[0]
	_figures.position = l[1]
	_figures.scale = Vector2.ONE * l[0]
	_figures.size = map_size()
	_tags.size = size
	queue_redraw()


## La regione sotto un punto: la sua targhetta, la terra, o la terra più vicina se si è in mare.
func region_at(pos: Vector2) -> String:
	if not load_data():
		return ""
	var ids := region_ids()
	var l := _layout()
	var cell := Vector2i(((pos - l[1]) / l[0]).floor())
	if not Rect2i(Vector2i.ZERO, Vector2i(map_size())).has_point(cell):
		return ""
	for id in ids:
		if GameState.regions.has(id) and _tag_rect(id).has_point(pos):
			return id
	var best := _region_in_cell(cell.x, cell.y)
	var nearest := REACH * REACH + 1
	if best == 0:
		for dy in range(-REACH, REACH + 1):
			for dx in range(-REACH, REACH + 1):
				var far := dx * dx + dy * dy
				var id := _region_in_cell(cell.x + dx, cell.y + dy) if far < nearest else 0
				if id > 0:
					nearest = far
					best = id
	return ids[best - 1] if best > 0 else ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var id := region_at(event.position)
		if id != _hover:
			_hover = id
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != "" else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := region_at(event.position)
		if id != "":
			selected = id
			region_selected.emit(id)
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hover = ""


func _get_tooltip(at_position: Vector2) -> String:
	var id := region_at(at_position)
	if id == "" and _gate_rect().has_point(at_position):
		return "Il varco del mondo alieno: si allarga a ogni attacco.\n%s, e ne %s l'Imperatore." % [
			ProjectText.gate(), "è uscito" if GameState.story.get("countdown", 0) == 0 else "uscirà"]
	if id == "" or not GameState.regions.has(id):
		return ""
	var region: Dictionary = GameState.regions[id]
	var text := "%s — Panico %d" % [WorldManager.region_name(id), region["panic"]]
	if region["withdrawn"]:
		text += " (ritirata)"
	elif StoryManager.act() == 3:
		text += "\n" + FinalAssault.ship_text(id)
	return text + "\nClic per i dettagli"


# --- Stato delle regioni ---

## Colore della regione: dal verde (calma) al rosso (sull'orlo del ritiro), grigio se ritirata.
static func region_color(id: String) -> Color:
	if not GameState.regions.has(id):
		return LAND_WITHDRAWN
	var region: Dictionary = GameState.regions[id]
	if region["withdrawn"]:
		return LAND_WITHDRAWN
	var panic := clampf(region["panic"] / 100.0, 0.0, 1.0)
	return LAND_CALM.lerp(LAND_WORRIED, panic * 2.0) if panic < 0.5 else LAND_WORRIED.lerp(LAND_PANIC, panic * 2.0 - 1.0)


## Quanto quel colore copre il disegno (alfa): niente se è calma, quasi tutto se è nel panico.
static func region_tint(id: String) -> Color:
	var color := region_color(id)
	if not GameState.regions.has(id):
		return Color(color, 0.0)
	if GameState.regions[id]["withdrawn"]:
		return Color(color, 0.88)
	var panic: float = GameState.regions[id]["panic"]
	return Color(color, clampf((panic - 10.0) / 62.0, 0.0, 1.0) * 0.74)


static func _under_attack(id: String) -> bool:
	return WorldManager.is_alarm() and id in GameState.attack.get("targets", [])


func _sun() -> float:
	return _noon - _clock * SUN_SPEED


## È notte in quel punto della mappa? (come nello shader)
func _is_night(cell: Vector2) -> bool:
	var row: float = float(_info().get("top", 1.6)) - cell.y * TAU / map_size().x
	var lat := 1.25 * atan(sinh(0.8 * row))
	return sin(lat) * 0.16 + cos(lat) * 0.987 * cos(deg_to_rad(_longitude(cell.x) - _sun())) < -0.09


# --- Figurine (in pixel d'arte) ---

func _paint_figures(layer: SectionLayer) -> void:
	_paint_gate(layer)
	_paint_towns(layer)
	var home := anchor(GameState.home_region)
	var to := home
	if WorldManager.is_travelling():
		to = anchor(GameState.base_travel["to"])
		_route(layer, home, to, UiPalette.CREAM)
	var pin := home.lerp(to, 1.0 - float(GameState.base_travel.get("cycles_left", 0)) / WorldManager.TRAVEL_CYCLES)
	for id in region_ids():
		if _under_attack(id):
			if id != GameState.home_region:
				_route(layer, home, anchor(id), UiPalette.YELLOW)
			_target(layer, anchor(id))
	var black := black_robot_at()
	if black != "":        # accanto al nostro stemma, o nella città che difende
		var by_us := black == GameState.home_region
		if not by_us and StoryManager.has_ally():
			_route(layer, home, anchor(black), UiPalette.WARNING)
		_figure(layer, "stemma_nero", 0, ((pin + Vector2(17, 1) if by_us else anchor(black) + Vector2(12, 1)) - Vector2(0, absf(sin(_clock * 2.0 + 1.0)) * 1.5)).round())
	if GameState.regions.has(GameState.home_region):
		_figure(layer, "stemma", 0, (pin - Vector2(0, absf(sin(_clock * 2.0)) * 1.5)).round())
	for id in region_ids():
		if not GameState.mission.is_empty() and GameState.mission.get("region", GameState.home_region) == id:
			var aside := 6 if id != GameState.home_region else 18 if black != id else 34
			_figure(layer, "bandiera", int(_clock * 7.0), anchor(id) + Vector2(aside, 0))
		if _under_attack(id):
			_alien(layer, id, anchor(id) + Vector2(-24 if id == GameState.home_region else 0, 0))


## La regione in cui si trova il Robot nero: con noi se è reclutato o se ci sfida a duello, se no
## nella città dov'è arrivato prima lui, o che gli abbiamo affidato. "" quando non si sa dov'è.
static func black_robot_at() -> String:
	if GameState.attack.get("ally", "") != "":
		return GameState.attack["ally"]
	if GameState.attack.get("rival", false):
		return GameState.attack["targets"][0]
	return GameState.home_region if StoryManager.has_ally() or GameState.attack.get("duel", false) else ""


## A che punto è il varco: 0 appena si apre, poi sempre più largo a ogni attacco; quando manca
## l'ultimo ci si affaccia l'Imperatore. -1 fuori dall'Atto III.
static func gate_stage() -> int:
	if StoryManager.act() != 3 or not _info().has("gate"):
		return -1
	var gone := (StoryData.ACT3_ATTACKS - int(GameState.story.get("countdown", 0))) / (StoryData.ACT3_ATTACKS - 1.0)
	return roundi(clampf(gone, 0.0, 1.0) * (int(_info()["gate"]["stages"]) - 1))


func _paint_gate(layer: SectionLayer) -> void:
	var stage := gate_stage()
	if stage < 0:
		return
	var info: Dictionary = _info()["gate"]
	var cell := PixelArt.vec(info["size"])
	layer.draw_texture_rect_region(PixelArt.texture(info["image"]), Rect2(PixelArt.vec(info["at"]) - cell / 2.0, cell),
		Rect2(Vector2(int(_clock * 9.0) % int(info["frames"]), stage) * cell, cell))


## Il varco nel controllo, in punti (vuoto fuori dall'Atto III).
func _gate_rect() -> Rect2:
	var stage := gate_stage()
	if stage < 0:
		return Rect2()
	var half := Vector2(9, 5).lerp(Vector2(33, 29), stage / (float(_info()["gate"]["stages"]) - 1.0))
	var l := _layout()
	return Rect2(l[1] + (PixelArt.vec(_info()["gate"]["at"]) - half) * l[0], half * 2.0 * l[0])


## Una figurina col piede (centro in basso) in un punto.
func _figure(layer: SectionLayer, key: String, frame: int, foot: Vector2) -> void:
	var info: Dictionary = _info().get("figures", {}).get(key, {})
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	var from := Vector2((frame % int(info["frames"])) * cell.x, 0)
	layer.draw_texture_rect_region(tex, Rect2((foot - Vector2(cell.x / 2.0, cell.y)).round(), cell), Rect2(from, cell))


## Le città: luci di notte, incendi dove il Panico è alto o c'è un attacco, spente se la regione si è ritirata.
func _paint_towns(layer: SectionLayer) -> void:
	var count := {}
	var towns: Array = _info().get("towns", [])
	for town: Array in towns:
		count[town[0]] = count.get(town[0], 0) + 1
	var seen := {}
	for i in towns.size():
		var id: String = towns[i][0]
		var at := Vector2(towns[i][1], towns[i][2])
		if not GameState.regions.has(id):
			continue
		var k: int = seen.get(id, 0)
		seen[id] = k + 1
		var region: Dictionary = GameState.regions[id]
		var burning := ceili(clampf((region["panic"] - FIRES_FROM) / float(WorldManager.WITHDRAW_PANIC - FIRES_FROM), 0.0, 1.0) * count[id])
		if _under_attack(id):
			burning = maxi(burning, 2)
		var frame := Town.NIGHT if _is_night(at) else Town.DAY
		if region["withdrawn"]:
			frame = Town.ABANDONED
		elif k < burning:
			frame = Town.FIRE + (int(_clock * 7.0) + i) % 4 as Town
		_figure(layer, "citta", frame, at + Vector2(0, 2))


## La rotta fra due punti: trattini che scorrono lungo un arco.
func _route(layer: SectionLayer, from: Vector2, to: Vector2, color: Color) -> void:
	var top := (from + to) / 2.0 - Vector2(0, from.distance_to(to) * 0.22)
	var steps := maxi(int(from.distance_to(to) / 1.6), 2)
	for i in steps:
		var t := float(i) / steps
		if posmod(i - int(_clock * 9.0), 5) < 3:
			var p := (from.lerp(top, t).lerp(top.lerp(to, t), t)).round()
			layer.draw_rect(Rect2(p + Vector2(0, 1), Vector2(2, 2)), Color(UiPalette.INK, 0.7))
			layer.draw_rect(Rect2(p, Vector2(2, 2)), color)


## Il mirino rosso che si stringe sulla città attaccata.
func _target(layer: SectionLayer, at: Vector2) -> void:
	var r := roundf(15.0 - 4.0 * fposmod(_clock * 1.6, 1.0))
	var color := UiPalette.DANGER if int(_clock * 6.0) % 2 == 0 else UiPalette.YELLOW
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var corner := at + s * Vector2(r, r * 0.7).round()
		layer.draw_rect(Rect2(corner - Vector2(6 if s.x > 0 else 0, 0), Vector2(7, 1)), color)
		layer.draw_rect(Rect2(corner - Vector2(0, 4 if s.y > 0 else 0), Vector2(1, 5)), color)


## L'astronave del nemico in arrivo, sospesa col raggio puntato a terra.
func _alien(layer: SectionLayer, id: String, at: Vector2) -> void:
	var info: Dictionary = CombatArt.info("sortie", "nemici")
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var hover := at + Vector2(0, -22 + roundf(sin(_clock * 2.5) * 1.5))
	for i in 9:
		var half := 1.0 + i * 0.55
		var y := hover.y + 7 + i * 1.6
		if y < at.y:
			layer.draw_rect(Rect2(roundf(at.x - half), roundf(y), roundf(half * 2.0), 2), Color(1.0, 0.45, 0.3, 0.55 if (i + int(_clock * 10.0)) % 3 else 0.25))
	var cell := PixelArt.vec(info["size"])
	layer.draw_texture_rect_region(tex, Rect2((hover - cell / 2.0).round(), cell), Rect2(Vector2(int(_clock * 5.0) % int(info["frames"]), _enemy_row(id)) * cell, cell))


## La figura del nemico in arrivo su una regione (la stessa della Sortita).
func _enemy_row(id: String) -> int:
	var rows: Array = CombatArt.info("sortie", "nemici").get("rows", [])
	var enemy := EnemyManager.encounter_at(id)
	for key in [enemy.get("ability", ""), enemy.get("family", "")]:
		if key != "" and rows.has(key):
			return rows.find(key)
	return maxi(rows.find("invasori"), 0)


# --- Targhette ---

func _tag_rect(id: String) -> Rect2:
	var l := _layout()
	var at: Vector2 = l[1] + (anchor(id) + Vector2(0.5, 3.0)) * l[0]
	var wide := RobosawaTheme.font("forte").get_string_size(WorldManager.region_name(id), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x
	var box := Vector2(maxf(ceilf(wide), 66.0) + 14.0, 33.0)
	return Rect2((at - Vector2(box.x / 2.0, 0)).round(), box)


static func _gate_note() -> String:
	var left := int(GameState.story.get("countdown", 0))
	return "aperto" if left == 0 else "al prossimo attacco" if left == 1 else "tra %d attacchi" % left


## Il cartellino del varco, sotto di lui.
func _gate_tag_rect() -> Rect2:
	var gate := _gate_rect()
	var box := Vector2(ceilf(RobosawaTheme.font("forte").get_string_size(_gate_note(), HORIZONTAL_ALIGNMENT_LEFT, -1, SMALL_SIZE).x) + 14.0, 33.0)
	return Rect2(Vector2(gate.get_center().x - box.x / 2.0, minf(gate.end.y + 1.0, map_rect().end.y - box.y - 2.0)).round(), box)


## Tra quanti attacchi si apre il varco.
func _paint_gate_tag(layer: SectionLayer, bold: Font) -> void:
	var rect := _gate_tag_rect()
	var plate := PixelStyle.plate(Color(UiPalette.INK, 0.86), UiPalette.DANGER if int(GameState.story.get("countdown", 0)) <= 2 else UiPalette.WARNING)
	plate.notch = 1
	layer.draw_style_box(plate, rect)
	layer.draw_string(bold, rect.position + Vector2(7, 15), "VARCO", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 14.0, NAME_SIZE, UiPalette.TEXT)
	layer.draw_string(bold, rect.position + Vector2(7, 28), _gate_note(), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 14.0, SMALL_SIZE, UiPalette.WARNING)


## Nome della regione con la barra del Panico, sotto il suo punto.
func _paint_tags(layer: SectionLayer) -> void:
	var bold := RobosawaTheme.font("forte")
	if gate_stage() >= 0:
		_paint_gate_tag(layer, bold)
	for id in region_ids():
		if not GameState.regions.has(id):
			continue
		var region: Dictionary = GameState.regions[id]
		var attacked := _under_attack(id)
		var rect := _tag_rect(id)
		var border := UiPalette.DANGER if attacked else UiPalette.YELLOW if id == selected else UiPalette.BORDER_LIGHT if id == _hover else UiPalette.BORDER
		var plate := PixelStyle.plate(Color(UiPalette.INK, 0.86), border)
		plate.notch = 1
		layer.draw_style_box(plate, rect)
		var left := rect.position + Vector2(7, 15)
		var room := rect.size.x - 14.0
		layer.draw_string(bold, left, WorldManager.region_name(id), HORIZONTAL_ALIGNMENT_CENTER, room, NAME_SIZE, UiPalette.YELLOW if id == selected else UiPalette.TEXT)
		if region["withdrawn"] or attacked:
			var note := "ritirata" if region["withdrawn"] else "attacco %d s" % (GameState.attack["countdown"] * ResourceManager.BASE_PRODUCTION_INTERVAL)
			layer.draw_string(bold, left + Vector2(0, 13), note, HORIZONTAL_ALIGNMENT_CENTER, room, SMALL_SIZE, UiPalette.DANGER if attacked else UiPalette.MUTED)
			continue
		var bar := Rect2(left + Vector2(0, 6), Vector2(room - 20.0, 5))
		layer.draw_rect(bar, UiPalette.PANEL_DEEP)
		layer.draw_rect(Rect2(bar.position, Vector2(roundf(bar.size.x * region["panic"] / 100.0), bar.size.y)), region_color(id))
		layer.draw_string(bold, left + Vector2(room - 18.0, 13), str(region["panic"]), HORIZONTAL_ALIGNMENT_RIGHT, 18.0, SMALL_SIZE, region_color(id).lightened(0.35))
