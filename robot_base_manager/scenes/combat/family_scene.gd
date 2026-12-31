# family_scene.gd - Quello che si vede solo con Volanti, Covata e Colossi (2026-12-31)
# Il Volante che precipita e riprende il volo, i piccoli che corrono, mordono e saltano via, il nido, il
# Colosso che si piega e crolla; e addosso a tutti i segni delle armi dell'Armeria (fiamme, gelo, cavo).
# Le regole sono in FamilyRules e cambiano appena il colpo parte: qui si mostrano quando arriva.
# È un pezzo di BossStage, come AssaultScene.
class_name FamilyScene
extends RefCounted

const HIT := 0.62                  # quando si vede l'effetto del colpo del Robot (secondi di STRIKE)
const FALL := 0.40                 # il Volante che precipita
const DAZED := 0.45                # …e resta a terra senza fiato
const RISE := 0.9                  # il decollo
const BITE := 0.95                 # i piccoli corrono a mordere e tornano indietro
const ARRIVE := 0.7                # dal nido al loro posto
const LEAVE := 0.8                 # volano via
## Dove stanno i piccoli, davanti alla madre (pixel d'arte dai suoi piedi)
const SLOTS := [Vector2(-88, 6), Vector2(-122, 2), Vector2(-104, 12), Vector2(-142, 9), Vector2(-70, 13), Vector2(-160, 5),
	Vector2(-54, 7), Vector2(-128, 15)]
const NEST := Vector2(84, 7)
## Che cosa si legge quando succede qualcosa: [scritta, colore, grandezza]
const NEWS := {
	"cade": ["A TERRA!", Color("#8fe3ff"), 30], "vola": ["RIPRENDE IL VOLO", Color("#ffb13b"), 24],
	"nascono": ["+%d PICCOLI", Color("#ffb13b"), 24], "via": ["−%d PICCOLI", Color("#9af07a"), 26],
	"puliti": ["SPAZZATI VIA!", Color("#9af07a"), 28], "morsi": ["MORSI  −%d", Color("#ff7a5a"), 28],
	"si_piega": ["SI PIEGA!", Color("#ffd060"), 30], "crolla": ["CROLLA!", Color("#ffd060"), 32],
	"brucia": ["IN FIAMME", Color("#ff9a3a"), 24], "congelato": ["CONGELATO", Color("#9fe8ff"), 24],
	"inchiodato": ["INCHIODATO", Color("#e8dcc0"), 24],
}

var stage: BossStage
var stance := ""                   # come si vede adesso: "", "_terra", "_1", "_2" (le animazioni in art.json)
var pups := []                     # i piccoli: { slot, born, gone (-1 finché ci sono), side }
var _duel: BossDuel
var _from := ""
var _since := -9.0                 # quando è cambiato
var _bit := -9.0
var _read := 0
var _labels := []                  # [scritta, colore, grandezza, quando, sul Robot]


func _init(boss_stage: BossStage) -> void:
	stage = boss_stage


func _ways() -> FamilyRules:
	return stage.duel.ways


## Com'è messo il mostro secondo le regole.
func _rule_stance() -> String:
	match _ways().family:
		"volanti":
			return "" if _ways().airborne else "_terra"
		"colossi":
			return ["", "_1", "_2"][_ways().posture]
	return ""


## A ogni fotogramma: quello che è successo si vede quando il colpo è arrivato.
func watch() -> void:
	var duel := stage.duel
	if duel != _duel:
		_duel = duel
		stance = _rule_stance()
		_from = stance
		_since = -9.0
		_bit = -9.0
		_read = duel.ways.news.size()
		_labels.clear()
		pups.clear()
		_count(duel.ways.brood, true)
	if duel.stage == BossDuel.Stage.STRIKE and duel.stage_time < HIT:
		return
	var now := _rule_stance()
	if now != stance:
		_from = stance
		stance = now
		_since = stage._clock
	_count(duel.ways.brood)
	while _read < duel.ways.news.size():
		_announce(duel.ways.news[_read])
		_read += 1


func _announce(item: Array) -> void:
	var what: String = item[0]
	if what == "morsi":
		_bit = stage._clock
		Audio.play("morsi", 0.0, 1.0, BITE * 0.3)
	if not NEWS.has(what):
		return
	var line: Array = NEWS[what]
	var text: String = line[0] % item[2] if "%d" in line[0] else line[0]
	if item[2] == 1:
		text = text.replace("PICCOLI", "PICCOLO")
	_labels.append([text, line[1], line[2], stage._clock + (BITE * 0.45 if what == "morsi" else 0.0), what == "morsi"])


# --- Il mostro ---

## Quanto è alto da terra chi vola, in pixel: da lì precipita.
func _height(when := "colpito") -> float:
	var free := float(BossStage.measure(stage.boss_kind(), "altezza_" + when, 44))
	return maxf(free, 26.0) if when == "colpito" else free      # chi ha la coda che tocca terra scende lo stesso


## Ritocca quello che la regia ha deciso: cadute, decolli, crolli, fiamme e gelo.
func direct() -> void:
	var boss: Dictionary = stage._boss
	var t := stage._clock - _since
	match _ways().family:
		"volanti":
			_direct_flyer(boss, t)
		"colossi":
			if stance != _from and t < 0.55 and boss["anim"] != "sconfitto":
				boss["anim"] = "si_piega" if stance == "_1" else "crolla"
				boss["t"] = t
			if stance != _from and t > 0.3 and stage._once("tonfo%s" % stance):
				Audio.play("demolisci", 2.0, 0.8)
				stage._shake = maxf(stage._shake, 14.0)
				for x in [-90, -40, 20, 70]:
					stage._burst(stage.boss_spot() + Vector2(x, -4), 8, Vector2(0, -80), Color("#c8b494"))
	if boss["anim"] != "sconfitto":
		_direct_effects(boss)
	_labels = _labels.filter(func(l): return stage._clock - l[3] < 1.4)
	var below := 0.0       # due notizie insieme non si coprono
	for l in _labels:
		var at := stage.robot_spot() + Vector2(6, -118) if l[4] else stage.boss_spot() + Vector2(0, below - minf(stage.boss_height(), 150.0) * 0.52)
		if not l[4]:
			below += 17.0
		stage._label(l[0], at, l[1], stage._clock - l[3], l[2])


func _direct_flyer(boss: Dictionary, t: float) -> void:
	if boss["anim"] == "sconfitto":      # abbattuto in volo o a terra, finisce a terra
		var k := clampf(boss["t"] / 0.45, 0.0, 1.0) if stance == "" else 1.0
		boss["stance"] = ""
		boss["at"] += Vector2(0, roundf(_height("sconfitto") * k * k))
		return
	if stance == "_terra" and _from == "":
		if t < FALL:
			boss["stance"] = ""
			boss["anim"] = "colpito"
			boss["t"] = 0.15
			boss["at"] += Vector2(roundf(10.0 * t / FALL), roundf(_height() * pow(t / FALL, 2.0)))
		elif t < FALL + DAZED:
			boss["anim"] = "colpito"
			boss["t"] = t - FALL
			if stage._once("schianto"):
				Audio.play("esplosione_grande", -1.0, 0.8)
				stage._shake = maxf(stage._shake, 11.0)
				for x in [-60, -20, 25, 65]:
					stage._burst(stage.boss_spot() + Vector2(x, -3), 9, Vector2(0, -90), Color("#c8b494"))
	elif stance == "" and _from == "_terra" and t < RISE:
		if stage._once("decollo"):
			Audio.play("schivata", 0.0, 0.7)
		boss["t"] = t * 1.6
		boss["anim"] = "idle"
		boss["at"] += Vector2(0, roundf(_height() * (1.0 - smoothstep(0.0, RISE, t))))


## Fiamme addosso, ghiaccio ai piedi, il cavo che lo tiene.
func _direct_effects(boss: Dictionary) -> void:
	var ways := _ways()
	if stage.duel.stage == BossDuel.Stage.STRIKE and stage.duel.stage_time < HIT:
		return
	if ways.burning > 0:
		boss["tint"] = boss["tint"] * Color.WHITE.lerp(Color(1.5, 0.95, 0.75), 0.5 + 0.5 * sin(stage._clock * 13.0))
		stage._effects.append(["fiamme", boss["at"]])
		stage._effects.append(["alone", stage.boss_center(), 110.0, Color(1.0, 0.45, 0.12, 0.35)])
		stage._embers(boss["at"], 0.35)
	if ways.stiff > 0 or ways.chilled:
		boss["tint"] = boss["tint"] * Color(0.72, 0.95, 1.35)
		stage._effects.append(["ghiaccio", Vector2(boss["at"].x, stage.ground())])
	if ways.pinned > 0 and stage.duel.stage != BossDuel.Stage.STRIKE:
		stage._effects.append(["ancora", stage.boss_center()])


## Come arriva addosso al Robot chi vola in picchiata: k 0-1, 1 = colpisce.
func dive(k: float, after: float) -> Vector2:
	var go := clampf((k - 0.42) / 0.58, 0.0, 1.0)
	var back := clampf(after / 0.32, 0.0, 1.0)
	var reach := maxf(stage.boss_spot().x - stage.robot_spot().x - 74.0, 30.0)
	return Vector2(-reach * go * go, 34.0 * sin(go * PI * 0.5)) * (1.0 - back * back * (3.0 - 2.0 * back))


# --- La Covata ---

## Tanti piccoli quanti dicono le regole: chi manca arriva dal nido, chi è di troppo salta via.
func _count(brood: int, there := false) -> void:
	pups = pups.filter(func(p): return p["gone"] < 0.0 or stage._clock - p["gone"] < LEAVE)
	var here := pups.filter(func(p): return p["gone"] < 0.0)
	while here.size() < brood:
		var taken := here.map(func(p): return p["slot"])
		var slot := 0
		while slot in taken:
			slot += 1
		here.append({ "slot": slot % SLOTS.size(), "born": -9.0 if there else stage._clock + (here.size() % 3) * 0.12, "gone": -1.0, "side": 1.0 if slot % 2 == 0 else -0.6 })
		pups.append(here[-1])
	var i := 0
	while here.size() > brood:
		var p: Dictionary = here.pop_front()
		p["gone"] = stage._clock + i * 0.05
		i += 1


func has_nest() -> bool:
	return _ways().family == "covata"


func nest_spot() -> Vector2:
	var home := stage.boss_spot() + NEST
	return Vector2(minf(home.x, stage.view.size.x - 40.0), home.y)


## Dov'è un piccolo adesso, e che cosa fa: [punto, animazione, da quanto, trasparenza].
func _pup(p: Dictionary) -> Array:
	var now := stage._clock
	var home: Vector2 = stage.boss_spot() + SLOTS[p["slot"]]
	var beat: float = now * 5.2 + p["slot"] * 1.7
	if p["gone"] >= 0.0 and now >= p["gone"]:
		var k: float = (now - p["gone"]) / LEAVE
		return [home + Vector2((60.0 + p["slot"] * 9.0) * k * p["side"], -90.0 * k + 130.0 * k * k), "via", 0.2, 1.0 - k]
	if now - p["born"] < ARRIVE:
		var k := clampf((now - p["born"]) / ARRIVE, 0.0, 1.0)
		return [nest_spot().lerp(home, k) + Vector2(0, -16.0 * absf(sin(k * PI * 2.0))), "corsa", now, 1.0 if now >= p["born"] else 0.0]
	var t: float = now - _bit - p["slot"] * 0.035
	if t > 0.0 and t < BITE:
		var k := t / BITE
		var goal := stage.robot_spot() + Vector2(34.0 - p["slot"] * 5.0, SLOTS[p["slot"]].y)
		var go := sin(k * PI)
		return [home.lerp(goal, go) + Vector2(0, -22.0 * absf(sin(k * PI * 3.0)) * (0.4 + 0.6 * go)), "morso" if k > 0.25 and k < 0.6 else "corsa", t, 1.0]
	return [home + Vector2(roundf(2.5 * sin(beat * 0.37)), -absf(roundf(3.0 * sin(beat)))), "corsa", now + p["slot"] * 0.21, 1.0]


## Il punto da colpire quando si mira ai piccoli: in mezzo a loro.
func pups_center() -> Vector2:
	var here := pups.filter(func(p): return p["gone"] < 0.0)
	var sum := Vector2.ZERO
	for p in here:
		sum += SLOTS[p["slot"]]
	return stage.boss_spot() + (sum / here.size() if not here.is_empty() else Vector2(-100, 6)) + Vector2(0, -20)


# --- Disegno ---

func _strip_info(group: String) -> Dictionary:
	return CombatArt.phase("boss").get(group, {}).get(stage.boss_kind(), {})


## Il nido e i piccoli, nello stesso piano della madre: la sua livrea vale anche per loro.
func draw_beasts(node: Node2D) -> void:
	if not has_nest():
		return
	var nest := _strip_info("nidi")
	var tex := PixelArt.texture(nest.get("image", ""))
	if tex != null:
		var cell := PixelArt.vec(nest["size"])
		var broken: bool = stage.duel.is_broken("nido") and not (stage.duel.stage == BossDuel.Stage.STRIKE and stage.duel.stage_time < HIT)
		node.draw_texture_rect_region(tex, Rect2((nest_spot() - PixelArt.vec(nest["anchor"])).round(), cell), Rect2(cell.x if broken else 0.0, 0, cell.x, cell.y))
	var info := _strip_info("piccoli")
	tex = PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	var order := pups.duplicate()
	order.sort_custom(func(a, b): return SLOTS[a["slot"]].y < SLOTS[b["slot"]].y)
	for p in order:
		var how := _pup(p)
		var anim: Dictionary = info["anims"][how[1]]
		var n := int(anim["count"])
		var i := int(how[2] * float(anim["fps"]))
		i = posmod(i, n) if anim["loop"] else clampi(i, 0, n - 1)
		i += int(anim["start"])
		if how[3] > 0.0:
			node.draw_texture_rect_region(tex, Rect2((how[0] - PixelArt.vec(info["anchor"])).round(), cell),
				Rect2((i % int(info["cols"])) * cell.x, (i / int(info["cols"])) * cell.y, cell.x, cell.y), Color(1, 1, 1, how[3]))


func draw_shadows() -> void:
	if not has_nest():
		return
	stage._shadow(Vector2(nest_spot().x, nest_spot().y + 2.0), 34.0)
	for p in pups:
		if p["gone"] < 0.0:
			var at: Vector2 = _pup(p)[0]
			stage._shadow(Vector2(at.x, stage.boss_spot().y + SLOTS[p["slot"]].y), 12.0)
