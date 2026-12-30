# name_maker.gd - Estrae i nomi: personale, Rivale e Robot nero (elenchi in NameData)
# A chi arriva si dà prima un volto, tra quelli che in base si vedono meno, e poi un nome che gli
# stia bene: nome e cognome dello stesso posto (ogni tanto di due posti diversi). Nella base non ci
# sono mai due persone con lo stesso nome di battesimo, finché ce n'è uno libero.
class_name NameMaker
extends RefCounted

const TRIES := 60


## Una persona nuova accanto a queste: { name, face }. home: la regione in cui sorge la base.
static func person(people: Array, home := "") -> Dictionary:
	var face := _free_face(people)
	var woman := StaffVisuals.is_woman_face(face)
	var first_names := {}
	var surnames := {}
	var full_names := {}
	for s: StaffData in people:
		full_names[s.name] = true
		first_names[s.name.get_slice(" ", 0)] = true
		surnames[s.name.trim_prefix(s.name.get_slice(" ", 0)).strip_edges()] = true
	var full := ""
	for i in TRIES:
		var from := _group(home, "f" if woman else "m")
		var first: String = _pick(from["f" if woman else "m"])
		var family := from
		if from["s"].is_empty() or randf() < NameData.MIXED_CHANCE:
			family = _group("", "s")
		var last := _surname(_pick(family["s"]), woman)
		full = "%s %s" % [first, last]
		# Verso la fine ci si accontenta di un nome intero diverso dagli altri
		if not full_names.has(full) and (i > TRIES / 2 or not first_names.has(first) and not surnames.has(last)):
			break
	if full_names.has(full):
		full = "%s %d" % [full, people.size()]
	return { "name": full, "face": _own_face(full, face, people) }


## Il Rivale e il suo Robot nero: { rival_name, rival_surname, rival_woman, black_robot } (StoryManager).
static func rival() -> Dictionary:
	var woman := randf() < 0.5
	var surname: String = _pick(NameData.RIVAL_SURNAMES)
	return { "rival_name": "%s %s %s" % ["Dr.ssa" if woman else "Dr.", _pick(NameData.RIVAL_WOMEN if woman else NameData.RIVAL_MEN), surname],
		"rival_surname": surname, "rival_woman": woman, "black_robot": black_robot() }


static func black_robot() -> String:
	var style: Dictionary = _pick(NameData.BLACK_ROBOTS)
	var first: String = _pick(style["first"])
	var second: String = _pick(style["second"].filter(func(w: String): return w != first.to_lower()))
	return first + style["join"] + second


# --- Metodi privati ---

static func _pick(list: Array) -> Variant:
	return list[randi() % list.size()]


## Un gruppo di NameData.PEOPLE a caso secondo il peso, tra quelli che hanno questo elenco.
static func _group(home: String, list: String) -> Dictionary:
	var total := 0.0
	var weights: Array[float] = []
	for g: Dictionary in NameData.PEOPLE:
		var w: float = 0.0 if g[list].is_empty() else g["weight"] * (NameData.HOME_WEIGHT if home != "" and g["region"] == home else 1.0)
		weights.append(w)
		total += w
	var roll := randf() * total
	for i in weights.size():
		roll -= weights[i]
		if roll < 0.0 and weights[i] > 0.0:
			return NameData.PEOPLE[i]
	return NameData.PEOPLE[0]


## «Volkov*» è Volkov per un uomo e Volkova per una donna.
static func _surname(text: String, woman: bool) -> String:
	return text.trim_suffix("*") + ("a" if woman and text.ends_with("*") else "")


## Un volto tra quelli che nella base si vedono meno.
static func _free_face(people: Array) -> int:
	var uses: Array[int] = []
	uses.resize(StaffVisuals.face_count())
	uses.fill(0)
	for s: StaffData in people:
		uses[StaffVisuals.face_index(s)] += 1
	var least: int = uses.min()
	return _pick(range(uses.size()).filter(func(i: int): return uses[i] == least))


## Certi nomi hanno già un volto loro nei disegni (Koji, Sayaka…): se è libero prendono quello.
static func _own_face(full: String, face: int, people: Array) -> int:
	var own := StaffVisuals.face_named(full.get_slice(" ", 0))
	if own < 0 or StaffVisuals.is_woman_face(own) != StaffVisuals.is_woman_face(face) \
			or people.any(func(s: StaffData): return StaffVisuals.face_index(s) == own):
		return face
	return own
