class_name StaffVisuals
extends RefCounted
## L'aspetto e le azioni di una persona: quale volto ha (dal nome), come si disegna, cosa sta
## facendo nella stanza in cui si trova, il fumetto e la frase del suggerimento.

## Posa di chi usa una stanza di cura senza lavorarci
const CARE_POSES := {
	RoomData.RoomType.ALLOGGI: "dorme",
	RoomData.RoomType.INFERMERIA: "a_letto",
	RoomData.RoomType.BAR: "rilassa",
	RoomData.RoomType.BIBLIOTECA: "cartella",
	RoomData.RoomType.SALA_GIOCHI: "pc",
	RoomData.RoomType.GIARDINO_ZEN: "medita",
	RoomData.RoomType.ADDESTRAMENTO: "pc",
	RoomData.RoomType.MENSA: "mangia",
}
## Chi non ha trovato posto in Mensa: in piedi, col vassoio in mano
const STANDING_MEAL := "vassoio"
## Che programma segue ognuno in Addestramento, e quale posto della stanza (spots in art.json) preferisce
const TRAINING := {
	StaffData.Role.PILOTA: "si allena al simulatore",
	StaffData.Role.TECNICO_HANGAR: "si esercita al banco di prova",
	StaffData.Role.MANUTENTORE_BASE: "si esercita al banco di prova",
	StaffData.Role.ADDETTO_SICUREZZA: "si allena al poligono",
	StaffData.Role.TECNICO_LABORATORIO: "studia alla lavagna",
	StaffData.Role.MEDICO: "studia alla lavagna",
}
const TRAINING_SPOTS := {
	StaffData.Role.PILOTA: [0, 5, 6],
	StaffData.Role.TECNICO_HANGAR: [2, 3, 6],
	StaffData.Role.MANUTENTORE_BASE: [2, 4, 6],
	StaffData.Role.ADDETTO_SICUREZZA: [1, 4, 5],
	StaffData.Role.TECNICO_LABORATORIO: [3, 6, 5],
	StaffData.Role.MEDICO: [3, 6, 5],
}
## Fumetto per posa
const ICONS := {"dorme": "z", "a_letto": "cuore", "rilassa": "nota", "brinda": "nota",
	"seduto": "puntini", "folle": "spirale", "sciopero": "attenzione"}
const LYING := ["dorme", "a_letto"]
## Corporature disegnate per ogni ruolo
const BUILDS := 3
const WOMAN_BUILD := 1


## È lì per lavorare, e non è malato né in pausa.
static func _works(s: StaffData, room: RoomData) -> bool:
	return StaffRules.is_worker(s, room) and s.on_break == ShiftManager.Break.NONE


## Posa forzata dallo stato della persona; "" = la posa del posto che occupa (il suo lavoro).
static func activity(s: StaffData, room: RoomData) -> String:
	if s.catatonic_cycles > 0:
		return "seduto"
	if s.mad:
		return "folle"
	if s.is_on_strike():
		return "sciopero"
	if _works(s, room):
		return "" if room.is_active and room.powered else "attesa"
	if s.on_break == ShiftManager.Break.PASTO and room.type != RoomData.RoomType.MENSA:
		return STANDING_MEAL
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
			return { RoomData.RoomType.GUARDIOLA: "è pronto in Guardiola", RoomData.RoomType.CELLA: "studia il prigioniero",
				RoomData.RoomType.SALA_TRASMISSIONI: "è alla regia" }.get(room.type, "lavora")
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
			return TRAINING[s.role] if room.type == RoomData.RoomType.ADDESTRAMENTO else "gioca"
		"medita":
			return "medita"
		"mangia":
			return "mangia in Mensa"
		STANDING_MEAL:
			return "mangia da solo: in Mensa non c'era posto" if Canteen.seats() > 0 else "mangia da solo: non c'è una Mensa"
		"chiave":
			return "ripara la stanza"
	if room.type == RoomData.RoomType.ADDESTRAMENTO:
		return TRAINING[s.role]
	if _works(s, room):
		return "aspetta: la stanza è spenta"
	return "fa la guardia" if s.role == StaffData.Role.ADDETTO_SICUREZZA else "aspetta"


## Ordine in cui le persone occupano i posti: prima gli addetti, poi gli altri, per id.
static func sort_for_room(people: Array, room: RoomData) -> Array:
	var sorted := people.duplicate()
	sorted.sort_custom(func(a: StaffData, b: StaffData) -> bool:
		var wa := _works(a, room)
		var wb := _works(b, room)
		return (wa and not wb) if wa != wb else a.id < b.id)
	return sorted


## Quale volto ha una persona: quello scelto quando è arrivata (NameMaker). Chi c'era già nelle
## partite di prima lo prende dal nome ("Koji II" somiglia a "Koji"), o dal suo numero.
static func face_index(s: StaffData) -> int:
	if s.face >= 0 and s.face < face_count():
		return s.face
	var i := face_named(s.name.get_slice(" ", 0))
	return i if i >= 0 else posmod(s.id * 7 + 3, face_count())


static func face_count() -> int:
	return maxi((PixelArt.sprite().get("names", []) as Array).size(), 1)


## Il volto disegnato apposta per un nome (-1 se non c'è).
static func face_named(first_name: String) -> int:
	return (PixelArt.sprite().get("names", []) as Array).find(first_name)


static func is_woman_face(face: int) -> bool:
	var builds: Array = PixelArt.sprite().get("builds", [])
	return face < builds.size() and int(builds[face]) == WOMAN_BUILD


## Riga del ruolo nei fogli del personale.
static func role_row(s: StaffData) -> int:
	return maxi((PixelArt.sprite().get("roles", []) as Array).find(StaffData.Role.keys()[s.role]), 0)


## Riga del corpo: per ogni ruolo tre corporature (slanciato, donna, massiccio), secondo il volto.
static func body_row(s: StaffData) -> int:
	var builds: Array = PixelArt.sprite().get("builds", [])
	var build := int(builds[face_index(s)]) if not builds.is_empty() else 0
	return role_row(s) * BUILDS + build


## Una persona intera (divisa, volto, cappello) con i piedi in pos; face −1 = guarda a sinistra.
## Un pixel d'arte = un'unità del disegno.
static func draw_person(ci: CanvasItem, s: StaffData, pose: String, frame: int, pos: Vector2, face := 1,
		tint := Color.WHITE) -> void:
	var sp := PixelArt.sprite()
	var body := PixelArt.texture(sp.get("body", ""))
	var heads := PixelArt.texture(sp.get("heads", ""))
	if body == null or heads == null:
		return
	var col := PixelArt.pose_column(pose, frame)
	if col < 0:
		col = maxi(PixelArt.pose_column("attesa", frame), 0)
	var row := body_row(s)
	var size := PixelArt.vec(sp["size"])
	var head := PixelArt.vec(sp["head_size"])
	var at := PixelArt.vec(sp["head_at"][row][col]) - PixelArt.vec(sp["head_anchor"])
	var look := int(sp["head_of"][col])
	# Ogni tanto si chiudono gli occhi
	if look == 0 and posmod(frame + s.id * 5, 19) == 0:
		look = 1
	# Specchiata, la colonna dei piedi resta sotto la stessa casella di pixel
	ci.draw_set_transform(pos + Vector2(1.0 if face < 0 else 0.0, 0), 0.0, Vector2(face, 1))
	ci.draw_texture_rect_region(body, Rect2(-PixelArt.vec(sp["anchor"]), size),
		Rect2(Vector2(col, row) * size, size), tint)
	# Nel foglio dei volti le prime righe sono a testa nuda, poi col cappello di ogni ruolo
	var hat := 0 if pose in (sp.get("bare", []) as Array) else role_row(s)
	ci.draw_texture_rect_region(heads, Rect2(at, head),
		Rect2(Vector2(face_index(s), hat * int(sp["head_variants"]) + look) * head, head), tint)
	ci.draw_set_transform(Vector2.ZERO)


## Dov'è il collo di una persona rispetto ai piedi, in questa posa (per il fumetto).
static func neck(s: StaffData, pose: String, frame: int, face := 1) -> Vector2:
	var col := maxi(PixelArt.pose_column(pose, frame), 0)
	var at := PixelArt.vec(PixelArt.sprite().get("head_at", [])[body_row(s)][col])
	return Vector2(at.x * face, at.y)


## Il ritratto di una persona, con la divisa del suo ruolo.
static func portrait(s: StaffData) -> Texture2D:
	var sp := PixelArt.sprite()
	var sheet := PixelArt.texture(sp.get("portraits", ""))
	if sheet == null:
		return null
	var size := PixelArt.vec(sp["portrait_size"])
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(Vector2(face_index(s), role_row(s)) * size, size)
	return atlas
