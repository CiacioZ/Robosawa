# world_map_view.gd - Planisfero in pixel art della mappa del mondo (GDD §6.3)
# Disegna mondo.png (assets/art/world/, formato in assets/art/README.md): ogni regione del
# gioco col colore del suo Panico (dal verde al rosso, grigia se ritirata), coste e confini,
# il mare con le onde, la base, gli attacchi col nemico che sorvola la regione, la missione
# ONU e il viaggio della Fortezza. Passando col mouse si vede la regione, cliccando la si sceglie.
class_name WorldMapView
extends Control

signal region_selected(id: String)

const SEA := Color("#14365a")
const SEA_LIGHT := Color("#2a5a8a")
const GRID_COLOR := Color(1, 1, 1, 0.08)
const LAND_CALM := Color("#5f9a3a")
const LAND_WORRIED := Color("#c8952a")
const LAND_PANIC := Color("#c0392b")
const LAND_WITHDRAWN := Color("#6f7a84")

## Regione scelta (bordo giallo) e sotto il mouse
var selected := ""
var _hover := ""

# Dati ricavati dall'immagine (in comune fra tutte le mappe)
static var _ready_data := false
static var _ids: Array[String] = [""]          # 0 = mare
static var _cells := PackedByteArray()
static var _size := Vector2i.ZERO
static var _runs: Array = []                   # [y, x0, lunghezza, indice regione]
static var _coast := PackedVector2Array()      # mare che tocca la terra
static var _borders := PackedVector2Array()    # terra che confina con un'altra regione
static var _light := PackedVector2Array()      # terra col mare sopra
static var _shade := PackedVector2Array()      # terra col mare sotto
static var _edges := {}                        # indice → bordo della regione


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	process_mode = Node.PROCESS_MODE_ALWAYS
	tooltip_text = " "
	clip_contents = true


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()   # onde e allarmi animati


## Legge mondo.png e i colori chiave delle regioni (una volta sola).
static func load_data() -> bool:
	if _ready_data:
		return true
	var info: Dictionary = PixelArt.spec().get("world", {})
	var tex := PixelArt.texture(info.get("image", "")) if not info.is_empty() else null
	if tex == null:
		return false
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	_size = img.get_size()
	var keys := {}
	var regions: Dictionary = info.get("regions", {})
	for id in regions:
		_ids.append(id)
		keys[Color(regions[id]).to_rgba32()] = _ids.size() - 1
	_cells.resize(_size.x * _size.y)
	for y in _size.y:
		for x in _size.x:
			var c := img.get_pixel(x, y)
			_cells[y * _size.x + x] = keys.get(Color(c.r, c.g, c.b, 1.0).to_rgba32(), 0) if c.a > 0.5 else 0
	for y in _size.y:
		var x := 0
		while x < _size.x:
			var idx := _cell(x, y)
			var start := x
			while x < _size.x and _cell(x, y) == idx:
				x += 1
			if idx > 0:
				_runs.append([y, start, x - start, idx])
	for y in _size.y:
		for x in _size.x:
			var idx := _cell(x, y)
			var p := Vector2(x, y)
			if idx == 0:
				if _cell(x + 1, y) > 0 or _cell(x - 1, y) > 0 or _cell(x, y + 1) > 0 or _cell(x, y - 1) > 0:
					_coast.append(p)
				continue
			if _cell(x, y - 1) == 0:
				_light.append(p)
			if _cell(x, y + 1) == 0:
				_shade.append(p)
			var right := _cell(x + 1, y)
			var down := _cell(x, y + 1)
			if (right > 0 and right != idx) or (down > 0 and down != idx):
				_borders.append(p)
			if _cell(x + 1, y) != idx or _cell(x - 1, y) != idx or _cell(x, y + 1) != idx or _cell(x, y - 1) != idx:
				if not _edges.has(idx):
					_edges[idx] = PackedVector2Array()
				_edges[idx].append(p)
	_ready_data = true
	return true


static func _cell(x: int, y: int) -> int:
	if y < 0 or y >= _size.y:
		return 0
	return _cells[y * _size.x + posmod(x, _size.x)]


## Regioni presenti nell'immagine.
static func region_ids() -> Array[String]:
	load_data()
	var out: Array[String] = []
	for id in _ids:
		if id != "":
			out.append(id)
	return out


## Grandezza di un pixel d'arte (multiplo di mezzo punto) e angolo in alto a sinistra della mappa.
func _layout() -> Array:
	var px := maxf(1.0, floorf(minf(size.x / _size.x, size.y / _size.y) * 2.0) / 2.0)
	var origin := ((size - Vector2(_size) * px) / 2.0).floor()
	return [px, origin]


## Punto della mappa (in pixel d'arte) di una regione, dal file delle specifiche.
static func anchor(id: String) -> Vector2:
	var a: Variant = PixelArt.spec().get("world", {}).get("anchors", {}).get(id)
	return PixelArt.vec(a, Vector2(-1, -1))


func region_at(pos: Vector2) -> String:
	if not load_data():
		return ""
	var l := _layout()
	var px: float = l[0]
	var origin: Vector2 = l[1]
	var cell := ((pos - origin) / px).floor()
	if cell.x < 0 or cell.y < 0 or cell.x >= _size.x or cell.y >= _size.y:
		return ""
	return _ids[_cell(int(cell.x), int(cell.y))]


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
	if id == "" or not GameState.regions.has(id):
		return ""
	var region: Dictionary = GameState.regions[id]
	var text := "%s — Panico %d" % [WorldManager.region_name(id), region["panic"]]
	if region["withdrawn"]:
		text += " (ritirata)"
	return text + "\nClic per i dettagli"


## Colore della regione: dal verde (calma) al rosso (sull'orlo del ritiro), grigio se ritirata.
static func region_color(id: String) -> Color:
	if not GameState.regions.has(id):
		return LAND_WITHDRAWN
	var region: Dictionary = GameState.regions[id]
	if region["withdrawn"]:
		return LAND_WITHDRAWN
	var panic := clampf(region["panic"] / 100.0, 0.0, 1.0)
	return LAND_CALM.lerp(LAND_WORRIED, panic * 2.0) if panic < 0.5 else LAND_WORRIED.lerp(LAND_PANIC, panic * 2.0 - 1.0)


func _draw() -> void:
	if not load_data():
		draw_string(get_theme_default_font(), Vector2(10, 24), "Mappa non disponibile", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		return
	var l := _layout()
	var px: float = l[0]
	var o: Vector2 = l[1]
	var t := Time.get_ticks_msec() / 1000.0
	var full := Vector2(_size) * px
	# mare, onde e reticolo di meridiani e paralleli ogni 30°
	draw_rect(Rect2(o, full), SEA)
	for k in 140:
		var x := int(fposmod(k * 37.13 + t * 1.2 * (1 + k % 2), _size.x))
		var y := int(fposmod(k * 13.71, _size.y))
		if _cell(x, y) == 0 and _cell(x + 1, y) == 0 and int(t * 1.5 + k) % 3 != 0:
			draw_rect(Rect2(o + Vector2(x, y) * px, Vector2(2, 1) * px), SEA_LIGHT)
	var deg: float = PixelArt.spec()["world"].get("deg_per_pixel", 1.875)
	for i in range(1, 12):
		var gx := roundf(i * 30.0 / deg)
		for y in range(0, _size.y, 3):
			draw_rect(Rect2(o + Vector2(gx, y) * px, Vector2(px, px)), GRID_COLOR)
	var lat0: float = PixelArt.spec()["world"].get("lat0", 80.0)
	for lat in [60, 30, 0, -30]:
		var gy := roundf((lat0 - lat) / deg)
		for x in range(0, _size.x, 3):
			draw_rect(Rect2(o + Vector2(x, gy) * px, Vector2(px, px)), GRID_COLOR if lat != 0 else Color(1, 1, 1, 0.16))
	# terre
	var colors := {}
	for i in range(1, _ids.size()):
		var c := region_color(_ids[i])
		if _ids[i] == _hover:
			c = c.lightened(0.18)
		colors[i] = c
	for run in _runs:
		draw_rect(Rect2(o + Vector2(run[1], run[0]) * px, Vector2(run[2], 1) * px), colors[run[3]])
	for p in _light:
		draw_rect(Rect2(o + p * px, Vector2(px, px)), Color(1, 1, 1, 0.22))
	for p in _shade:
		draw_rect(Rect2(o + p * px, Vector2(px, px)), Color(0, 0, 0, 0.22))
	# regioni ritirate: righe diagonali
	for run in _runs:
		var id: String = _ids[run[3]]
		if GameState.regions.has(id) and GameState.regions[id]["withdrawn"]:
			for x in range(run[1], run[1] + run[2]):
				if (x + run[0]) % 4 == 0:
					draw_rect(Rect2(o + Vector2(x, run[0]) * px, Vector2(px, px)), Color(0, 0, 0, 0.35))
	for p in _coast:
		draw_rect(Rect2(o + p * px, Vector2(px, px)), Color(UiPalette.INK, 0.85))
	for p in _borders:
		draw_rect(Rect2(o + p * px, Vector2(px, px)), Color(UiPalette.INK, 0.55))
	# bordo della regione scelta, che pulsa
	var sel := _ids.find(selected)
	if sel > 0 and _edges.has(sel):
		var glow := Color(UiPalette.YELLOW, 0.65 + 0.35 * sin(t * 5.0))
		for p in _edges[sel]:
			draw_rect(Rect2(o + p * px, Vector2(px, px)), glow)
	_draw_markers(o, px, t)


func _draw_markers(o: Vector2, px: float, t: float) -> void:
	var font := get_theme_default_font()
	var targets: Array = GameState.attack.get("targets", []) if WorldManager.is_alarm() else []
	# viaggio della Fortezza: tratteggio dalla regione attuale a quella d'arrivo
	if WorldManager.is_travelling():
		var from := o + anchor(GameState.home_region) * px
		var to := o + anchor(GameState.base_travel["to"]) * px
		var steps := int(from.distance_to(to) / (3 * px))
		for i in steps:
			if (i + int(t * 6.0)) % 2 == 0:
				draw_rect(Rect2(CombatArt.snap(from.lerp(to, float(i) / maxf(steps, 1)), px), Vector2(px, px)), Color.WHITE)
	# prima i nomi, poi i segni sopra (così un segno non finisce sotto il nome di un vicino)
	for id in region_ids():
		var a := anchor(id)
		if not GameState.regions.has(id) or a.x < 0:
			continue
		var p := o + (a + Vector2(0.5, 0.5)) * px
		if id in targets:
			p.y += 3 * px
		_draw_label(font, id, p, px, targets)
	for id in region_ids():
		var a := anchor(id)
		if not GameState.regions.has(id) or a.x < 0:
			continue
		var p := o + (a + Vector2(0.5, 0.5)) * px
		if id in targets:
			var pulse := 0.5 + 0.5 * sin(t * 8.0)
			draw_arc(p, (7.0 + 2.0 * pulse) * px, 0, TAU, 32, Color(UiPalette.DANGER, 0.5 + 0.5 * pulse), px)
			var bob := roundf(sin(t * 3.0)) * px
			if not CombatArt.draw(self, "sortie", "nemici", int(t * 3.0) % 2, _enemy_row(), p + Vector2(0, -2 * px + bob), px * 0.7):
				_icon("allarme", p + Vector2(0, -2 * px), px)
		if id == GameState.home_region:
			_icon("base", p + Vector2(0, (-13 if id in targets else -7) * px), px)      # sotto attacco lascia posto alla nave aliena
		if not GameState.mission.is_empty() and GameState.mission.get("region", GameState.home_region) == id:
			_icon("onu", p + Vector2(8 * px, -7 * px), px)


## Nome della regione e Panico sotto il suo punto.
func _draw_label(font: Font, id: String, p: Vector2, px: float, targets: Array) -> void:
	var region: Dictionary = GameState.regions[id]
	var label := WorldManager.region_name(id)
	var sub := "ritirata" if region["withdrawn"] else "Panico %d" % region["panic"]
	var fs := 15
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pos := p + Vector2(-w / 2.0, 4 * px + fs)
	draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, UiPalette.INK)
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiPalette.YELLOW if id == selected else Color.WHITE)
	var w2 := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var pos2 := pos + Vector2((w - w2) / 2.0, 14)
	draw_string_outline(font, pos2, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, UiPalette.INK)
	draw_string(font, pos2, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiPalette.DANGER if id in targets else Color(1, 1, 1, 0.85))


func _icon(icon_name: String, center: Vector2, px: float) -> void:
	var icons: Dictionary = PixelArt.spec().get("world", {}).get("icons", {})
	var tex := PixelArt.texture(icons.get("image", ""))
	var k := (icons.get("names", []) as Array).find(icon_name)
	if tex == null or k < 0:
		return
	var size := PixelArt.vec(icons.get("size"), Vector2(11, 11))
	draw_texture_rect_region(tex, Rect2(CombatArt.snap(center - size * px / 2.0, px), size * px), Rect2(Vector2(k * size.x, 0), size))


## Lo sprite del nemico in arrivo (lo stesso della Sortita).
func _enemy_row() -> int:
	var rows: Array = CombatArt.info("sortie", "nemici").get("rows", [])
	for key in [GameState.next_enemy.get("ability", ""), GameState.next_enemy.get("family", "")]:
		if key != "" and rows.has(key):
			return rows.find(key)
	return maxi(rows.find("invasori"), 0)
