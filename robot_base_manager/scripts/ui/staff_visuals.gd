class_name StaffVisuals
extends RefCounted
## Cosa sta facendo una persona nella stanza in cui si trova, per disegnarla nella mappa:
## la posa (vedi PixelArt / assets/art/README.md), il fumetto e la frase del suggerimento.

## Posa di chi usa una stanza di cura senza lavorarci
const CARE_POSES := {
	RoomData.RoomType.ALLOGGI: "dorme",
	RoomData.RoomType.INFERMERIA: "a_letto",
	RoomData.RoomType.BAR: "rilassa",
	RoomData.RoomType.BIBLIOTECA: "cartella",
	RoomData.RoomType.SALA_GIOCHI: "pc",
	RoomData.RoomType.GIARDINO_ZEN: "medita",
}
## Fumetto per posa
const ICONS := {"dorme": "z", "a_letto": "cuore", "rilassa": "nota", "seduto": "puntini", "folle": "spirale"}
const LYING := ["dorme", "a_letto"]
## Colori di capelli e pelle, scelti in base all'id della persona
const HAIR_COLORS := [Color("#1d1d26"), Color("#6b3e26"), Color("#e3b448"), Color("#2c4a7a"),
	Color("#a33a2a"), Color("#9aa0a6")]
const SKIN_COLORS := [Color("#f1c9a5"), Color("#e0ac7e"), Color("#c68a5e"), Color("#8d5a3b")]

## Posa forzata dallo stato della persona; "" = la posa del posto che occupa (il suo lavoro).
static func activity(s: StaffData, room: RoomData) -> String:
	if s.catatonic_cycles > 0:
		return "seduto"
	if s.mad:
		return "folle"
	if s.is_on_strike():
		return "sciopero"
	if StaffRules.is_worker(s, room):
		return "" if room.is_active and room.powered else "attesa"
	if CARE_POSES.has(room.type):
		return CARE_POSES[room.type]
	if s.role == StaffData.Role.MANUTENTORE_BASE and room.hp < room.max_hp:
		return "chiave"   # ripara la stanza
	return "attesa"


## Frase per il suggerimento, es. "lavora", "dorme", "sciopera".
static func describe(s: StaffData, room: RoomData) -> String:
	var act := activity(s, room)
	match act:
		"":
			return "lavora"
		"seduto":
			return "è sotto shock"
		"folle":
			return "è in preda alla follia"
		"sciopero":
			return "sciopera"
		"dorme":
			return "dorme"
		"a_letto":
			return "si cura"
		"rilassa":
			return "si rilassa"
		"cartella":
			return "legge"
		"pc":
			return "gioca"
		"medita":
			return "medita"
		"chiave":
			return "ripara la stanza"
	if StaffRules.is_worker(s, room):
		return "aspetta: la stanza è spenta"
	return "fa la guardia" if s.role == StaffData.Role.ADDETTO_SICUREZZA else "aspetta"


## Ordine in cui le persone occupano i posti: prima gli addetti, poi gli altri, per id.
static func sort_for_room(people: Array, room: RoomData) -> Array:
	var sorted := people.duplicate()
	sorted.sort_custom(func(a: StaffData, b: StaffData) -> bool:
		var wa := StaffRules.is_worker(a, room)
		var wb := StaffRules.is_worker(b, room)
		return (wa and not wb) if wa != wb else a.id < b.id)
	return sorted


static func hair_color(s: StaffData) -> Color:
	return HAIR_COLORS[posmod(s.id * 7 + 3, HAIR_COLORS.size())]


static func skin_color(s: StaffData) -> Color:
	return SKIN_COLORS[posmod(s.id * 5 + 1, SKIN_COLORS.size())]


static func hair_style(s: StaffData) -> int:
	var styles: Array = PixelArt.sprite().get("hair_styles", ["corti"])
	return posmod(s.id * 3 + (s.id >> 2), maxi(styles.size(), 1))
