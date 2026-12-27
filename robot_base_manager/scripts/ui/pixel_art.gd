class_name PixelArt
extends RefCounted
## I disegni in pixel art (assets/art/). Le immagini e art.json si possono sostituire senza
## toccare il codice: il formato è descritto in assets/art/README.md.

const DIR := "res://assets/art/"
const SPEC_PATH := DIR + "art.json"
## Lo shader che tiene netti i pixel a qualsiasi zoom (vedi sharp_material)
const SHARP_SHADER := "res://assets/art/pixel_netti.gdshader"

static var _spec := {}
static var _textures := {}
static var _sharp: ShaderMaterial = null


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


## Un pezzo del terreno e dei passaggi: porte, scale, crepe…
static func terrain(key: String) -> Dictionary:
	return spec().get("terrain", {}).get(key, {})


## Un pezzo del terreno del Bioma: "ground" (sottosuolo), "surface" (cosa c'è sopra), "dug" (casella scavata).
static func biome(base_type: int, key: String) -> Dictionary:
	var all: Dictionary = spec().get("terrain", {}).get("biomes", {})
	return all.get(GameData.BaseType.keys()[base_type], {}).get(key, {})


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


static func sign_index(sign_name: String) -> int:
	return (spec().get("signs", {}).get("names", []) as Array).find(sign_name)


## Il fotogramma di un pezzo ({image, size, frames, anchor}) con l'ancora in pos.
static func draw_piece(ci: CanvasItem, info: Dictionary, pos: Vector2, frame := 0, tint := Color.WHITE) -> void:
	var tex := texture(info.get("image", "")) if not info.is_empty() else null
	if tex == null:
		return
	var size := vec(info["size"])
	ci.draw_texture_rect_region(tex, Rect2(pos - vec(info.get("anchor")), size),
		Rect2(Vector2(size.x * posmod(frame, int(info.get("frames", 1))), 0), size), tint)


## Il materiale dei disegni ingranditi: pixel netti e tutti uguali anche a zoom non interi.
## Chi lo usa deve avere texture_filter = LINEAR.
static func sharp_material() -> ShaderMaterial:
	if _sharp == null:
		_sharp = ShaderMaterial.new()
		_sharp.shader = load(SHARP_SHADER)
	return _sharp


## Dimenticata la cache (dopo aver sostituito le immagini mentre il gioco gira, o nei test).
static func reload() -> void:
	_spec = {}
	_textures = {}
