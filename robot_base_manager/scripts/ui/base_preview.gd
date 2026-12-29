class_name BasePreview
extends Control
## L'anteprima della nuova partita: uno spaccato della base con il terreno del Bioma, il nucleo
## della Tesi e il Robot scelto, animato come nella mappa.

## Parte della griglia mostrata (pixel d'arte) e ingrandimento
const VIEW := Vector2(392, 300)
const ZOOM := 1.5
const RATE := 8.0
## Dove stanno le stanze dell'anteprima, in caselle
const HANGAR_AT := Vector2i(1, 0)
const GENERATOR_AT := Vector2i(3, 0)
const LAB_AT := Vector2i(3, 1)
const SHIP_AT := Vector2i(5, 0)
## Il Robot che si forma in volo non ha un hangar suo: qui se ne vede il progetto
const PLAN := Color(0.62, 0.92, 1.15, 0.86)
const PLAN_LINE := Color(0.42, 0.88, 1.0, 0.32)
const HIDDEN_ROWS := 48.0
## Più stretta di così non si capisce niente: meglio non mostrarla
const MIN_WIDTH := 220.0

var energy := 0
var biome := 0
var archetype := 0
var _layer: SectionLayer
var _time := 0.0
var _tick := -1


func _init() -> void:
	custom_minimum_size = VIEW * ZOOM
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer = SectionLayer.new(_paint)
	_layer.scale = Vector2(ZOOM, ZOOM)
	_layer.size = VIEW
	add_child(_layer)


## Si restringe allo spazio che c'è, tenendo in vista l'Hangar. false = non ci sta proprio.
func fit_width(available: float) -> bool:
	var full := VIEW.x * ZOOM
	var width := clampf(floorf(available), MIN_WIDTH, full)
	custom_minimum_size.x = width
	_layer.position.x = -floorf(minf((full - width) / 2.0, (_at(HANGAR_AT).x - 8.0) * ZOOM))
	return available >= MIN_WIDTH


func show_choices(new_energy: int, new_biome: int, new_archetype: int) -> void:
	energy = new_energy
	biome = new_biome
	archetype = new_archetype
	_layer.queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if int(_time * RATE) != _tick:
		_tick = int(_time * RATE)
		_layer.queue_redraw()


func _paint(layer: SectionLayer) -> void:
	var surface := PixelArt.biome(biome, "surface")
	var ground := PixelArt.biome(biome, "ground")
	var dug := PixelArt.biome(biome, "dug")
	if surface.is_empty() or ground.is_empty():
		return
	# La parte centrale del paesaggio, dove si vede l'ingresso della base
	var from := (PixelArt.vec(surface["size"]).x - VIEW.x) / 2.0
	layer.draw_texture_rect_region(PixelArt.texture(surface["image"]), Rect2(0, 0, VIEW.x, HIDDEN_ROWS), Rect2(from, 0, VIEW.x, HIDDEN_ROWS))
	var rows := minf(VIEW.y - HIDDEN_ROWS, float(ground["size"][1]))
	layer.draw_texture_rect_region(PixelArt.texture(ground["image"]), Rect2(0, HIDDEN_ROWS, VIEW.x, rows), Rect2(from, 0, VIEW.x, rows))
	for x in 7:
		for y in 3:
			if x < 6 or y < 1:
				PixelArt.draw_piece(layer, dug, _at(Vector2i(x, y)), (x * 7 + y * 13) % 4)
	if archetype == GameData.RobotArchetype.TITANO_SOLITARIO:
		_room(layer, RoomData.RoomType.HANGAR, HANGAR_AT)
	else:
		_robot_plan(layer)
	_room(layer, RoomData.RoomType.HANGAR_NAVICELLA, SHIP_AT)
	var ships := PixelArt.terrain("hangar_ships")
	var ship := PixelArt.vec(ships["size"])
	layer.draw_texture_rect_region(PixelArt.texture(ships["image"]), Rect2(_at(SHIP_AT) + LaunchArt.PAD - ship / 2.0, ship), Rect2(Vector2.ZERO, ship))
	_room(layer, RoomData.RoomType.GENERATORE, GENERATOR_AT, energy)
	_room(layer, RoomData.RoomType.LABORATORIO, LAB_AT)
	for cell: Vector2i in [GENERATOR_AT, LAB_AT]:
		PixelArt.draw_piece(layer, PixelArt.terrain("door"), _at(cell) + Vector2(0, SectionArt.FLOOR_ROW))


## Il Robot disegnato in azzurro su una griglia, come in un progetto.
func _robot_plan(layer: SectionLayer) -> void:
	var size := Vector2(2, 3) * SectionArt.CELL
	var at := _at(HANGAR_AT)
	for x in range(1, 8):
		layer.draw_rect(Rect2(at + Vector2(x * 14, 6), Vector2(1, size.y - 12)), PLAN_LINE)
	for y in range(1, 11):
		layer.draw_rect(Rect2(at + Vector2(4, y * 14), Vector2(size.x - 8, 1)), PLAN_LINE)
	var glow := 0.94 + 0.06 * sin(_time * 3.0)
	layer.draw_texture_rect_region(PixelArt.texture(PixelArt.room_info(RoomData.RoomType.HANGAR)["robot"]), Rect2(at, size),
		Rect2(Vector2(archetype * size.x, 0), size), Color(PLAN, PLAN.a * glow))


static func _at(cell: Vector2i) -> Vector2:
	return Vector2(cell) * SectionArt.CELL + Vector2(0, HIDDEN_ROWS)


func _room(layer: SectionLayer, type: int, cell: Vector2i, row := 0) -> void:
	var info := PixelArt.room_info(type)
	var size := Vector2(RoomData.width_of(type), RoomData.height_of(type)) * SectionArt.CELL
	var frame := int(_time * float(info["fps"])) % int(info["frames"])
	layer.draw_texture_rect_region(PixelArt.texture(info["image"]), Rect2(_at(cell), size), Rect2(Vector2(frame, row) * size, size))
	if info.has("robot"):
		layer.draw_texture_rect_region(PixelArt.texture(info["robot"]), Rect2(_at(cell), size), Rect2(Vector2(archetype * size.x, 0), size))
