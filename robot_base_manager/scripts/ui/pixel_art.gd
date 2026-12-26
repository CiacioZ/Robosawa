class_name PixelArt
extends RefCounted
## I disegni in pixel art di stanze e personale (assets/art/). Le immagini e art.json si
## possono sostituire senza toccare il codice: il formato è descritto in assets/art/README.md.

const DIR := "res://assets/art/"
const SPEC_PATH := DIR + "art.json"
## Pixel d'arte per punto allo zoom 100% (una casella di 56×52 punti = 28×26 pixel d'arte)
const POINTS_PER_PIXEL := 2.0

static var _spec := {}
static var _textures := {}


static func spec() -> Dictionary:
	if _spec.is_empty() and FileAccess.file_exists(SPEC_PATH):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(SPEC_PATH)) == OK and json.data is Dictionary:
			_spec = json.data
	return _spec


static func available() -> bool:
	return not spec().is_empty()


## Immagine relativa ad assets/art/ (null se manca).
static func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(DIR + path) if ResourceLoader.exists(DIR + path) else null
	return _textures[path]


static func room_info(type: int) -> Dictionary:
	return spec().get("rooms", {}).get(RoomData.RoomType.keys()[type], {})


static func sprite() -> Dictionary:
	return spec().get("sprite", {})


static func vec(value: Variant, fallback := Vector2.ZERO) -> Vector2:
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return fallback


## Colonna del fotogramma di una posa nei fogli del personale (-1 se la posa non c'è).
static func pose_column(pose: String, frame: int) -> int:
	var poses: Array = sprite().get("poses", [])
	var i := poses.find(pose)
	if i < 0:
		return -1
	var frames := int(sprite().get("frames", 1))
	return i * frames + posmod(frame, frames)


static func icon_index(icon_name: String) -> int:
	return (spec().get("icons", {}).get("names", []) as Array).find(icon_name)


## Una persona del personale (strati pelle, divisa del ruolo, capelli) con i piedi in pos.
## Usata fuori dalla mappa (per esempio nella Sincronia dell'Aggancio).
static func draw_person(ci: CanvasItem, s: StaffData, pose: String, frame: int, pos: Vector2, face: int, px: float) -> void:
	var sp := sprite()
	var body := texture(sp.get("body", ""))
	var skin := texture(sp.get("skin", ""))
	var hair := texture(sp.get("hair", ""))
	var col := pose_column(pose, frame)
	if body == null or skin == null or hair == null or col < 0:
		return
	var size := vec(sp.get("size"), Vector2(24, 24))
	var anchor := vec(sp.get("anchor"), Vector2(12, 22))
	var role_row := maxi((sp.get("roles", []) as Array).find(StaffData.Role.keys()[s.role]), 0)
	var dst := Rect2(-anchor, size)
	var x := col * size.x
	ci.draw_set_transform(pos + Vector2(px if face < 0 else 0.0, 0), 0.0, Vector2(px * face, px))
	ci.draw_texture_rect_region(skin, dst, Rect2(Vector2(x, 0), size), StaffVisuals.skin_color(s))
	ci.draw_texture_rect_region(body, dst, Rect2(Vector2(x, role_row * size.y), size))
	ci.draw_texture_rect_region(hair, dst, Rect2(Vector2(x, StaffVisuals.hair_style(s) * size.y), size), StaffVisuals.hair_color(s))
	ci.draw_set_transform(Vector2.ZERO)


## Dimenticata la cache (dopo aver sostituito le immagini mentre il gioco gira, o nei test).
static func reload() -> void:
	_spec = {}
	_textures = {}
