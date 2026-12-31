# sortie_stage.gd - La scena della Sortita in pixel art (2026-12-26, nuova grafica)
# Le navicelle terrestri contro la scorta aliena: ogni famiglia e ogni nemesi ha la sua nave,
# con i colori del Boss che sta arrivando, e sullo sfondo incombe la nave madre che lo porta.
# Legge CombatManager e ne mette in scena raffiche, scudi e sbarramenti; non decide niente.
class_name SortieStage
extends PixelStage

const BACK_SIZE := Vector2(1200, 420)
const EARTH_SHOWN := 84.0          # quanta Terra si vede in basso, in pixel d'arte
const SHIP_LIFT := 9.0             # le navicelle stanno un po' più su della loro fila: sotto c'è il nome
## Tempi di una raffica (secondi di Sortita dopo la raffica)
const SHOT_SECONDS := 0.28         # volo dei laser delle navicelle
const REPLY_DELAY := 0.45          # poi rispondono i nemici
const REPLY_SECONDS := 0.4         # volo del plasma
const CHARGE_SECONDS := 0.6        # chi sta per sparare si illumina
const MISSILE_SECONDS := 0.55      # volo dei missili dello sbarramento
const BLAST_SECONDS := 0.7
const BOOM_SECONDS := 0.6
const FLASH_SECONDS := 0.09        # lampo di chi è colpito
const ENDING_SECONDS := 2.6        # ultime esplosioni e uscita di scena, prima della fase dopo
const LASER := Color("#6ee8ff")
const GHOST := Color("#b48aff")
const FLEET_COLORS := [Color("#ff6e42"), Color("#6eb0f4"), Color("#ffdc66"), Color("#80e49c"), Color("#c890fa")]

var combat_manager: CombatManager:
	set(value):
		combat_manager = value
		_reset()
var frozen := false                # in pausa anche motori e stelle si fermano
var targeted := []                 # nemici sotto il mirino, li segna SortieArena
var texts := []                    # scritte dei danni, le disegna SortieArena: [testo, punto, colore, nata a]
var plasma := Color("#ffb13b")     # colore dei colpi nemici: quello del fuoco del Boss
var _back: Node2D
var _mother: Node2D
var _mother_lights: Node2D
var _aliens: Node2D
var _fleet: Node2D
var _front: Node2D
var _light: Node2D
var _now := 0.0                    # tempo della Sortita; dopo la fine va avanti da solo
var _over := -1.0                  # quando è finita (-1 se è in corso)
var _queue := []                   # cose che succedono tra poco: [quando, che cosa]
var _bolts := []                   # colpi in volo
var _booms := []                   # esplosioni: [punto, quando, "piccola"/"grande"]
var _blasts := []                  # sbarramenti: [punto, quando]
var _missiles := []                # [da, a, quando, quale navicella]
var _alien := {}                   # nemico → { hp mostrati, wait: colpo in arrivo, gone: quando è caduto, flash }
var _ship := {}                    # lo stesso per le navicelle
var _seen_volley := -1.0
var _seen_barrage := -1.0
var _advance := 0.0                # le navicelle avanzano o arretrano secondo l'assetto
var _scroll := 0.0                 # le stelle corrono quando le navicelle accelerano
var _near := 0.0                   # quanto si è abbassata la nave madre (0-1)
var _tender := {}                  # la navicella di supporto: { hp, gone, flash }, {} se non c'è


static func available() -> bool:
	return CombatArt.available("sortie") and CombatArt.phase("sortie").has("aliene")


func _init() -> void:
	super()
	_back = _layer(_draw_back)
	_mother = _layer(_draw_mother)
	_mother_lights = _layer(_draw_mother_lights)
	_aliens = _layer(_draw_aliens)
	_fleet = _layer(_draw_fleet)
	_front = _layer(_draw_front)
	_light = _layer(_draw_light, true)


func _reset() -> void:
	_now = combat_manager.sortie_time if combat_manager != null else 0.0
	_over = -1.0
	_seen_volley = -1.0
	_seen_barrage = -1.0
	for list in [_queue, _bolts, _booms, _blasts, _missiles, texts, _sparks]:
		list.clear()
	_alien.clear()
	_ship.clear()
	if combat_manager == null:
		return
	for i in combat_manager.enemies.size():
		_alien[i] = _state(combat_manager.enemies[i]["hp"])
	for i in combat_manager.navicelle.size():
		_ship[i] = _state(combat_manager.navicelle[i]["hp"])
	_tender = _state(combat_manager.support["hp"]) if not combat_manager.support.is_empty() else {}
	var coat := coat_of(combat_manager.encounter)
	for node in [_mother, _mother_lights, _aliens]:
		dress(node, coat)
	(_mother.material as ShaderMaterial).set_shader_parameter("haze", Color("#141a3a", 0.52))
	var colors: Array = coat.get("a", [])
	if colors.size() >= 4:
		plasma = Color(colors[colors.size() - 4])


func _state(hp: int) -> Dictionary:
	return { "hp": hp, "wait": -1.0, "gone": -1.0 if hp > 0 else -100.0, "flash": -1.0 }


## I colori della scorta: quelli del Boss dell'incontro, con la sua livrea.
static func coat_of(encounter: Dictionary) -> Dictionary:
	var kind: String = encounter["species"][0] if encounter.has("species") else EnemyManager.species(encounter)[0]
	var all: Dictionary = CombatArt.info("sortie", "tinte")
	var coats: Array = all.get(kind, all.get("invasori", []))
	if coats.is_empty():
		return {}
	return coats[clampi(int(encounter.get("coat", 0)), 0, coats.size() - 1)]


## Che nave è il nemico i: quella della nemesi o della famiglia, i droni di Kurogane nel duello;
## la flotta dell'Imperatore le ha tutte.
static func alien_row(encounter: Dictionary, i := 0) -> int:
	var rows: Array = CombatArt.info("sortie", "aliene").get("rows", [])
	var kind: String = encounter.get("species", [""])[0]
	if kind == EnemyData.FINAL_SPECIES[0]:
		var fleet := rows.filter(func(r): return r not in SortieGame.NOT_A_FLEET)
		return rows.find(fleet[i % fleet.size()]) if not fleet.is_empty() else 0
	for key in [encounter.get("ability", ""), "kurogane" if kind == "robot_nero" else "", encounter.get("family", "")]:
		if key != "" and rows.has(key):
			return rows.find(key)
	return maxi(rows.find("invasori"), 0)


func has_boss() -> bool:
	return combat_manager.plan == null or combat_manager.plan.boss


## Le due formazioni sono arrivate al loro posto.
func arrived() -> bool:
	return _fitted and _clock > 1.1


## La Sortita è finita (vinta o persa) e si guardano le ultime esplosioni.
func is_over() -> bool:
	return _over >= 0.0


func ending_time() -> float:
	return _now - _over if _over >= 0.0 else 0.0


func won() -> bool:
	return is_over() and combat_manager.enemies.all(func(e): return e["hp"] <= 0)


func _process(delta: float) -> void:
	if combat_manager == null or not is_visible_in_tree() or size.y < 10.0:
		return
	_fit(float(CombatArt.phase("sortie").get("pixel_height", 270)), BACK_SIZE.x)
	if not frozen:
		if _clock <= 0.0:
			Audio.play("arrivo_alieno", 0.0, 1.0, 0.4)
		_clock += delta
		_calm_down(delta, 0.0)
	_follow(delta)
	var offset := _shake_offset()
	_back.position = (offset * 0.3).round()
	_mother.position = (offset * 0.5).round()
	_mother_lights.position = _mother.position
	for node in [_aliens, _fleet, _front, _light]:
		node.position = offset
	for node in [_back, _mother, _mother_lights, _aliens, _fleet, _front, _light]:
		node.queue_redraw()
	queue_redraw()


# --- Posizioni ---

func _field(p: Vector2) -> Vector2:
	return p * Vector2(view.size)


## Dov'è il nemico i sullo schermo d'arte: la formazione, un dondolio suo e l'arrivo dall'alto.
func alien_at(i: int) -> Vector2:
	var p := _field(combat_manager.enemy_pos(combat_manager.enemies[i]))
	var late := clampf(1.3 - _clock * 0.9 + (i % 7) * 0.05, 0.0, 1.0)
	return p + Vector2(sin(_clock * 0.9 + i * 2.1) * 2.0, sin(_clock * 1.7 + i * 1.3) * 2.0 - late * late * 220.0)


func ship_at(i: int) -> Vector2:
	var p := _field(combat_manager.navicelle[i]["pos"])
	var late := clampf(1.1 - _clock * 1.1 + i * 0.08, 0.0, 1.0)
	p += Vector2(sin(_clock * 0.8 + i * 1.9) * 3.0, sin(_clock * 1.5 + i * 1.7) * 2.0 - SHIP_LIFT - _advance + late * late * 120.0)
	if won():
		var k := maxf(ending_time() - 0.75 - i * 0.07, 0.0)       # via libera: accelerano verso il Boss
		p.y -= 260.0 * k * k
	return p


func ship_alive(i: int) -> bool:
	return _ship.has(i) and _ship[i]["gone"] < 0.0


## La navicella di supporto: dietro alle altre, tra le prime due.
func tender_at() -> Vector2:
	var late := clampf(1.3 - _clock * 1.0, 0.0, 1.0)
	var n := combat_manager.navicelle.size()
	var p := Vector2(view.size.x * (1.0 / n if n > 1 else 0.3) + sin(_clock * 0.6) * 5.0, view.size.y - 26.0 + sin(_clock * 1.4) * 2.0 + late * late * 120.0)
	return _leave(p, 0.35)


## Via libera: accelerano verso il Boss.
func _leave(p: Vector2, wait: float) -> Vector2:
	if won():
		var k := maxf(ending_time() - 0.75 - wait, 0.0)
		p.y -= 260.0 * k * k
	return p


func tender_flying() -> bool:
	return not _tender.is_empty() and _tender["gone"] < 0.0 and combat_manager.support["late"] <= combat_manager.sortie_time


## Un colpo le è arrivato: la scritta, le scintille, e se cade lo scoppio.
func _watch_tender() -> void:
	if _tender.is_empty() or _tender["gone"] >= 0.0:
		return
	var hp: int = combat_manager.support["hp"]
	if hp < _tender["hp"]:
		_burst(tender_at(), 9, Vector2(0, 40), plasma)
		_say("−%d" % (_tender["hp"] - hp), tender_at() + Vector2(0, -20), Color("#ff7a5a"))
		_tender["flash"] = _clock
	_settle(_tender, hp, tender_at(), true)


func _draw_tender() -> void:
	if _tender.is_empty():
		return
	var p := tender_at()
	if not tender_flying():
		var t: float = _now - _tender["gone"]
		if _tender["gone"] >= 0.0 and t < 5.0 and t > 0.12:
			var dim := clampf(1.0 - t / 5.0, 0.0, 1.0)
			_cell(_fleet, "supporto", 8, 0, p + Vector2(t * 5.0, t * t * 3.0), Color(dim, dim, dim, minf(dim * 2.0, 1.0)))
		return
	var hit: bool = _tender["flash"] >= 0.0 and _clock - _tender["flash"] < FLASH_SECONDS
	_cell(_fleet, "supporto", int(_clock * 10.0) % 8, 0, p, Color(6, 6, 6) if hit else Color(0.9, 0.92, 0.98))


func alien_alive(i: int) -> bool:
	return _alien.has(i) and _alien[i]["gone"] < 0.0


## HP da mostrare (0-1): calano quando il colpo arriva, non quando si calcola.
func ship_ratio(i: int) -> float:
	return float(shown_hp(i)) / maxf(combat_manager.navicelle[i]["max_hp"], 1.0)


func shown_hp(i: int) -> int:
	return _ship[i]["hp"] if _ship.has(i) and _now < _ship[i]["wait"] else combat_manager.navicelle[i]["hp"]


# --- Regia: le raffiche diventano colpi in volo, scoppi e scintille ---

func _follow(delta: float) -> void:
	var cm := combat_manager
	if _over < 0.0:
		_now = cm.sortie_time
		if cm.current_phase != CombatManager.CombatPhase.SHOOTER:
			_over = _now
	else:
		_now += delta
	if cm.last_volley.get("time", -1.0) > _seen_volley:
		_seen_volley = cm.last_volley["time"]
		if _now - _seen_volley < 1.0:
			_stage_volley(cm.last_volley)
	if cm.last_barrage.get("time", -1.0) > _seen_barrage:
		_seen_barrage = cm.last_barrage["time"]
		if _now - _seen_barrage < 1.0:
			_stage_barrage(cm.last_barrage)
	var due := _queue.filter(func(q): return q[0] <= _now)
	_queue = _queue.filter(func(q): return q[0] > _now)
	for q in due:
		q[1].call()
	for i in _alien:
		_settle(_alien[i], cm.enemies[i]["hp"], alien_at(i), false)
	for i in _ship:
		_settle(_ship[i], cm.navicelle[i]["hp"], ship_at(i), true)
	_watch_tender()
	_bolts = _bolts.filter(func(b): return _now < b["end"])
	_booms = _booms.filter(func(b): return _now < b[1] + BOOM_SECONDS)
	_blasts = _blasts.filter(func(b): return _now < b[1] + BLAST_SECONDS)
	_missiles = _missiles.filter(func(m): return _now < m[2] + MISSILE_SECONDS)
	texts = texts.filter(func(t): return _clock - t[3] < 1.2)
	var wanted: float = { "attacca": 6.0, "concentra_fuoco": 10.0, "difendi": -2.0, "copri": 0.0, "ritirata": -8.0 }.get(cm.stance, 0.0)
	_advance = move_toward(_advance, wanted, delta * 14.0)
	var alive := cm.enemies.filter(func(e): return e["hp"] > 0).size()
	_near = move_toward(_near, 1.0 - float(alive) / maxf(cm.enemies.size(), 1.0), delta * 0.12)
	if won():
		_scroll += delta * maxf(ending_time() - 0.75, 0.0) * 12.0
	if won() and has_boss() and ending_time() > 0.9:
		_shake = maxf(_shake, 1.2)


## Aggiorna gli HP mostrati di una nave; se è caduta, esplode.
func _settle(s: Dictionary, hp: int, at: Vector2, ours: bool) -> void:
	if s["gone"] >= 0.0 or s["gone"] < -50.0 or _now < s["wait"]:
		return
	s["hp"] = hp
	if hp > 0:
		return
	s["gone"] = _now
	_booms.append([at, _now, "grande" if ours else "piccola"])
	_shake = maxf(_shake, 6.0 if ours else 2.0)
	_burst(at, 18 if ours else 12, Vector2.ZERO, Color("#ffd86a"))
	Audio.play("abbattuta" if ours else "esplosione")
	_burst(at, 8, Vector2.ZERO, LASER if ours else plasma)


func _stage_volley(v: Dictionary) -> void:
	var start: float = v["time"]
	var dealt := {}
	for shot in v["shots"]:
		var nav: int = shot["nav"]
		var enemy: int = shot["enemy"]
		if nav < 0 or enemy < 0:
			continue
		var lag := (nav % 5) * 0.035
		var from := ship_at(nav) + Vector2(0, -16)
		_bolts.append({ "kind": "laser", "from": from, "enemy": enemy, "start": start + lag, "end": start + lag + SHOT_SECONDS,
			"color": Color("#ff5a3c") if _berserk(nav) else LASER })
		_alien[enemy]["wait"] = maxf(_alien[enemy]["wait"], start + lag + SHOT_SECONDS)
		_queue.append([start + lag, Audio.play.bind("laser", -3.0, 1.0 + 0.04 * (nav % 5))])
		dealt[enemy] = dealt.get(enemy, 0) + shot["dmg"]
	for enemy in dealt:
		_queue.append([_alien[enemy]["wait"], _hit_alien.bind(enemy, dealt[enemy])])
	for k in v["hits"].size():
		var h: Dictionary = v["hits"][k]
		if h["nav"] < 0 or h["enemy"] < 0:
			continue
		var t: float = start + REPLY_DELAY + k * 0.06
		var bolt := { "kind": "plasma", "from": alien_at(h["enemy"]) + Vector2(0, 14), "nav": h["nav"], "start": t,
			"end": t + REPLY_SECONDS, "color": plasma }
		if h.get("phased", false):
			bolt["kind"] = "fantasma"
			bolt["color"] = GHOST
			bolt["end"] = t + REPLY_SECONDS * 1.6      # attraversa la navicella e prosegue
		elif h.get("base", false):
			bolt["kind"] = "base"
			bolt["color"] = Color("#ffd24a")
			var ships := maxi(combat_manager.navicelle.size(), 1)     # passa fra una navicella e l'altra
			bolt["to"] = Vector2(clampf(roundf(bolt["from"].x / view.size.x * ships) / ships, 0.06, 0.94) * view.size.x, view.size.y - 30.0)
			_queue.append([t + REPLY_SECONDS, _hit_base.bind(bolt["to"])])
		else:
			_ship[h["nav"]]["wait"] = maxf(_ship[h["nav"]]["wait"], t + REPLY_SECONDS)
			_queue.append([t + REPLY_SECONDS, _hit_ship.bind(h["nav"], h.get("dmg", 0), h.get("shield", false))])
		_bolts.append(bolt)
		_queue.append([t, Audio.play.bind("laser_nemico", -4.0)])


func _stage_barrage(b: Dictionary) -> void:
	Audio.play("sbarramento")
	var target := _field(b["pos"])
	for i in combat_manager.navicelle.size():
		if ship_alive(i) and not _catatonic(i):
			_missiles.append([ship_at(i), target, b["time"], i])
	for i in combat_manager.enemies.size():
		if combat_manager.enemy_pos(combat_manager.enemies[i]).distance_to(b["pos"]) <= CombatManager.BARRAGE_RADIUS:
			_alien[i]["wait"] = maxf(_alien[i]["wait"], b["time"] + MISSILE_SECONDS)
	_queue.append([b["time"] + MISSILE_SECONDS, _blast.bind(target, b)])


func _hit_alien(i: int, dmg: int) -> void:
	_alien[i]["flash"] = _clock
	_burst(alien_at(i), 5, Vector2(0, -40), Color("#d8fbff"))
	_say("−%d" % dmg, alien_at(i) + Vector2(0, -18), UiPalette.YELLOW)


func _hit_ship(i: int, dmg: int, shield: bool) -> void:
	_ship[i]["flash"] = _clock
	Audio.play("scudo_colpo" if shield else "esplosione", 0.0 if shield else -5.0, 1.0 if shield else 1.25)
	_shake = maxf(_shake, 1.5 if shield else 3.0)
	_burst(ship_at(i) + Vector2(0, -12), 5 if shield else 9, Vector2(0, 40), LASER if shield else plasma)
	_say("−%d" % dmg, ship_at(i) + Vector2(0, -26), Color("#8fe3ff") if shield else Color("#ff7a5a"))


## Il teletrasporto dei Viaggiatori: il colpo arriva sulla Terra.
func _hit_base(at: Vector2) -> void:
	Audio.play("danno")
	_shake = maxf(_shake, 3.0)
	_booms.append([at, _now, "piccola"])
	_say("BASE COLPITA", at + Vector2(0, -22), Color("#ff7a5a"))


func _blast(at: Vector2, b: Dictionary) -> void:
	_blasts.append([at, _now])
	Audio.play("esplosione_grande")
	_shake = maxf(_shake, 8.0)
	_flash = 0.55
	_burst(at, 34, Vector2.ZERO, Color("#ffd86a"))
	var reach := Vector2(view.size) * CombatManager.BARRAGE_RADIUS
	for k in 5:
		var a := k * TAU / 5.0 + randf()
		_booms.append([at + Vector2(cos(a), sin(a)) * reach * randf_range(0.35, 0.8), _now + k * 0.045, "piccola"])
	for i in _alien:
		if alien_alive(i) and combat_manager.enemy_pos(combat_manager.enemies[i]).distance_to(b["pos"]) <= CombatManager.BARRAGE_RADIUS:
			_alien[i]["flash"] = _clock
	if b["hits"] > 0:
		_say("−%d" % (b["dealt"] / b["hits"]) if b["hits"] == 1 else "%d colpiti  −%d" % [b["hits"], b["dealt"]], at + Vector2(0, -34), Color("#fff2c0"), true)


func _say(text: String, at: Vector2, color: Color, big := false) -> void:
	texts.append([text, at, color, _clock, big])


func _berserk(i: int) -> bool:
	return combat_manager.navicelle[i].get("breakdown", TraumaManager.Breakdown.NONE) == TraumaManager.Breakdown.BERSERK


func _catatonic(i: int) -> bool:
	return combat_manager.navicelle[i].get("breakdown", TraumaManager.Breakdown.NONE) == TraumaManager.Breakdown.CATATONIA


# --- Disegno ---

## Un pezzo dello sfondo. La Terra che si vede in basso è quella della regione attaccata.
func _image(key: String) -> Texture2D:
	var place: String = combat_manager.encounter.get("place", "") if key == "terra" and combat_manager != null else ""
	return PixelArt.texture(CombatArt.info("sortie", "terre").get(place, CombatArt.info("sortie", "sfondo").get(key, "")))


## La nebulosa, tre piani di stelle che scorrono (si vola verso il Boss), la Luna e la Terra.
func _draw_back() -> void:
	if combat_manager == null:
		return
	var w := float(view.size.x)
	var h := float(view.size.y)
	var x := roundf((w - BACK_SIZE.x) / 2.0)
	_back.draw_rect(Rect2(-20, -20, w + 40, h + 40), Color("#080a1c"))
	var space := _image("spazio")
	if space != null:
		_back.draw_texture(space, Vector2(x, minf(roundf(h - BACK_SIZE.y + _clock * 0.5), 0.0)))
	for layer in [["stelle_a", 2.0], ["stelle_b", 6.0], ["stelle_c", 15.0]]:
		var tex := _image(layer[0])
		if tex == null:
			continue
		var y := roundf(fposmod(_clock * layer[1] + _scroll * layer[1], BACK_SIZE.y))
		_back.draw_texture(tex, Vector2(x, y - BACK_SIZE.y))
		_back.draw_texture(tex, Vector2(x, y))
	var moon := _image("luna")
	if moon != null:
		_back.draw_texture(moon, Vector2(roundf(w * 0.885) - 56.0, roundf(h * 0.10 + _clock * 0.12)))
	var earth := _image("terra")
	if earth != null:
		_back.draw_texture(earth, Vector2(x + roundf(sin(_clock * 0.02) * 16.0), h - EARTH_SHOWN))


## La nave madre si abbassa piano mentre la scorta si assottiglia.
func mother_at() -> Vector2:
	var info := CombatArt.info("sortie", "nave_madre")
	var cell := PixelArt.vec(info.get("size"), Vector2(440, 210))
	return Vector2(roundf((view.size.x - cell.x) / 2.0 + sin(_clock * 0.17) * 5.0),
		roundf(-46.0 + 20.0 * _near + sin(_clock * 0.31) * 2.0))


func _draw_mother() -> void:
	if combat_manager == null or not has_boss():
		return
	var tex := PixelArt.texture(CombatArt.info("sortie", "nave_madre").get("image", ""))
	if tex != null:
		_mother.draw_texture(tex, mother_at())


func _draw_mother_lights() -> void:
	if combat_manager == null or not has_boss():
		return
	var tex := PixelArt.texture(CombatArt.info("sortie", "nave_madre").get("luci", ""))
	if tex != null:
		_mother_lights.draw_texture(tex, mother_at(), Color(1, 1, 1, 0.62 + 0.18 * sin(_clock * 1.6)))


## Il punto della capsula che contiene il Boss.
func _capsule() -> Vector2:
	return mother_at() + PixelArt.vec(CombatArt.info("sortie", "nave_madre").get("capsula"), Vector2(220, 132))


func _cell(node: Node2D, key: String, col: int, row: int, center: Vector2, tint := Color.WHITE) -> void:
	var info := CombatArt.info("sortie", key)
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	var pivot: Vector2 = PixelArt.vec(info["anchor"]) if info.has("anchor") else cell / 2.0
	node.draw_texture_rect_region(tex, Rect2((center - pivot).round(), cell), Rect2(Vector2(col, row) * cell, cell), tint)


## I primi nemici in vita della formazione: sono loro che rispondono al fuoco.
func front_row() -> Array:
	var row := []
	for i in combat_manager.enemies.size():
		if combat_manager.enemies[i]["hp"] > 0 and row.size() < CombatManager.WAVE_SIZE:
			row.append(i)
	return row


func _draw_aliens() -> void:
	if combat_manager == null:
		return
	for k in _alien.size():
		var i := _alien.size() - 1 - k       # prima quelli dietro
		if not alien_alive(i):
			continue
		var flash: bool = _alien[i]["flash"] >= 0.0 and _clock - _alien[i]["flash"] < FLASH_SECONDS
		_cell(_aliens, "aliene", int(_clock * 9.0 + i * 3) % 8, alien_row(combat_manager.encounter, i), alien_at(i),
			Color(6, 6, 6) if flash else Color.WHITE)


func _draw_fleet() -> void:
	if combat_manager == null:
		return
	_draw_tender()
	for i in _ship:
		var p := ship_at(i)
		var row: int = i % 5
		if not ship_alive(i):
			var t: float = _now - _ship[i]["gone"]
			if _ship[i]["gone"] >= 0.0 and t < 5.0 and t > 0.12:     # il relitto cade verso la Terra
				var dim := clampf(1.0 - t / 5.0, 0.0, 1.0)
				_cell(_fleet, "navicelle", 8, row, p + Vector2(t * 5.0, t * t * 3.0), Color(dim, dim, dim, minf(dim * 2.0, 1.0)))
			continue
		var tint := Color.WHITE
		if _catatonic(i):
			tint = Color(0.42, 0.44, 0.58)
		elif _berserk(i):
			tint = Color(1.5, 0.75, 0.7).lerp(Color.WHITE, 0.5 + 0.5 * sin(_clock * 16.0))
		if _ship[i]["flash"] >= 0.0 and _clock - _ship[i]["flash"] < FLASH_SECONDS:
			tint = Color(6, 6, 6)
		_cell(_fleet, "navicelle", 0 if _catatonic(i) else int(_clock * 10.0 + i * 3) % 8, row, p, tint)
		if ship_ratio(i) < 0.4:              # malridotta: fumo nero dai motori
			for k in 5:
				var f := fposmod(_clock * 1.3 + k * 0.2, 1.0)
				var r := 1.0 + f * 3.0
				_fleet.draw_rect(Rect2((p + Vector2(5 + sin(k * 2.0 + _clock * 3.0) * 3.0, 6 + f * 26.0) - Vector2.ONE * r).round(), Vector2.ONE * roundf(r * 2.0)),
					Color(0.16, 0.14, 0.2, 0.75 * (1.0 - f)))


func _effect(key: String) -> Dictionary:
	return CombatArt.info("sortie", "effetti").get(key, {})


func _draw_front() -> void:
	if combat_manager == null:
		return
	_draw_marks()
	for i in _ship:
		if ship_alive(i) and combat_manager.navicelle[i].get("shield", false) and not won():
			var hit: bool = _ship[i]["flash"] >= 0.0 and _clock - _ship[i]["flash"] < 0.25
			_draw_strip(_front, _effect("scudo"), int(_clock * 8.0) % 6, ship_at(i), Color(1.3, 1.6, 1.8) if hit else Color.WHITE)
	for b in _bolts:
		_draw_bolt(b)
	for m in _missiles:
		_draw_missile(m)
	for b in _blasts:
		_draw_wave(b)
	for b in _booms:
		var k: float = (_now - b[1]) / BOOM_SECONDS
		if k < 0.0:
			continue
		if b[2] == "grande":
			_draw_strip(_front, CombatArt.info("boss", "effetti").get("esplosione_grande", {}), int(k * 12.0), b[0])
		else:
			_draw_strip(_front, _effect("esplosione"), int(k * 10.0), b[0])
	_draw_sparks(_front)
	if won() and has_boss():
		_draw_descent()


## Segni sotto i nemici che sparano e attorno a quelli sotto il mirino.
func _draw_marks() -> void:
	if is_over():
		return
	for i in front_row():
		if alien_alive(i):
			var p := (alien_at(i) + Vector2(0, 21)).round()
			var c := Color("#ffb13b") if int(_clock * 4.0) % 2 == 0 else Color("#ff5a3c")
			for k in 3:
				_front.draw_rect(Rect2(p + Vector2(-3 + k, k), Vector2(1, 2)), c)
				_front.draw_rect(Rect2(p + Vector2(3 - k, k), Vector2(1, 2)), c)
	for i in targeted:
		if alien_alive(i):
			var p := alien_at(i).round()
			for sx in [-1, 1]:
				for sy in [-1, 1]:
					var corner := p + Vector2(sx * 20, sy * 17)
					_front.draw_rect(Rect2(corner - Vector2(4 if sx > 0 else 0, 0), Vector2(5, 1)), Color("#fff2c0"))
					_front.draw_rect(Rect2(corner - Vector2(0, 3 if sy > 0 else 0), Vector2(1, 4)), Color("#fff2c0"))
	for i in _alien:      # barrette dei nemici danneggiati
		var e: Dictionary = combat_manager.enemies[i]
		if alien_alive(i) and _alien[i]["hp"] < e["max_hp"]:
			var p := (alien_at(i) + Vector2(-11, -21)).round()
			var left := clampf(float(_alien[i]["hp"]) / maxf(e["max_hp"], 1.0), 0.0, 1.0)
			_front.draw_rect(Rect2(p - Vector2.ONE, Vector2(24, 4)), Color("#0b0916"))
			_front.draw_rect(Rect2(p, Vector2(maxf(roundf(22 * left), 1.0), 2)), Color("#7fe36a") if left > 0.5 else (Color("#ecaa11") if left > 0.25 else Color("#ff5a3c")))


func _bolt_point(b: Dictionary, k: float) -> Vector2:
	var to: Vector2
	if b.has("enemy"):
		to = alien_at(b["enemy"])
	elif b.has("to"):
		to = b["to"]
	else:
		to = ship_at(b["nav"])
		if b["kind"] == "fantasma":
			k *= 1.6
	return (b["from"] as Vector2).lerp(to, k)


func _draw_bolt(b: Dictionary) -> void:
	if _now < b["start"]:
		return
	var k: float = (_now - b["start"]) / (b["end"] - b["start"])
	var p := _bolt_point(b, k)
	var dir := (_bolt_point(b, k + 0.05) - p).normalized()
	var c: Color = b["color"]
	match b["kind"]:
		"laser":
			var side := dir.orthogonal() * 6.0
			for s in [-1.0, 1.0]:
				var q: Vector2 = p + side * s * (1.0 - k * 0.7)
				_front.draw_line(q - dir * 18.0, q, c, 3.0)
				_front.draw_line(q - dir * 14.0, q, Color.WHITE, 1.0)
		"fantasma":
			for n in 3:
				_front.draw_circle((p - dir * n * 6.0).round(), 4.0 - n, Color(c, 0.55 - n * 0.15))
			_front.draw_circle(p.round(), 2.0, Color(1, 1, 1, 0.8))
		_:
			for n in 4:
				_front.draw_circle((p - dir * (4 + n * 4.0)).round(), 3.4 - n * 0.8, Color(c, 0.7 - n * 0.16))
			_front.draw_circle(p.round(), 4.0, c)
			_front.draw_circle(p.round(), 2.4, c.lightened(0.7))


## I missili partono a ventaglio e si stringono sul bersaglio, con la scia di fumo.
func _missile_point(m: Array, k: float) -> Vector2:
	var from: Vector2 = m[0]
	var to: Vector2 = m[1]
	var out := from + Vector2((m[3] % 2 * 2 - 1) * (30.0 + m[3] * 9.0), -50.0)
	return from.bezier_interpolate(out, to + Vector2((from.x - to.x) * 0.25, 70.0), to, k)


func _draw_missile(m: Array) -> void:
	var k: float = (_now - m[2]) / MISSILE_SECONDS
	if k < 0.0:
		return
	k = k * k * 0.4 + k * 0.6
	for n in range(16, 0, -1):
		var j := k - n * 0.022
		if j > 0.0:
			var r := 1.0 + n * 0.18
			_front.draw_rect(Rect2((_missile_point(m, j) - Vector2.ONE * r).round(), Vector2.ONE * roundf(r * 2.0)),
				Color("#ffb040") if n < 3 else Color(0.72, 0.70, 0.78, 0.55 - n * 0.03))
	var p := _missile_point(m, k)
	var angle := (_missile_point(m, minf(k + 0.03, 1.0)) - _missile_point(m, k - 0.03)).angle() + PI / 2.0
	var info := _effect("missile")
	var tex := PixelArt.texture(info.get("image", ""))
	if tex != null:
		_front.draw_set_transform(p.round(), angle)
		_front.draw_texture(tex, -PixelArt.vec(info["size"]) / 2.0)
		_front.draw_set_transform(Vector2.ZERO)


## L'onda d'urto copre proprio l'area colpita (il raggio è in frazioni del campo).
func _draw_wave(b: Array) -> void:
	var info := _effect("onda")
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	var reach := Vector2(view.size) * CombatManager.BARRAGE_RADIUS * 2.0 * Vector2(cell.x / 208.0, cell.y / 84.0)
	var frame := clampi(int((_now - b[1]) / BLAST_SECONDS * int(info["frames"])), 0, int(info["frames"]) - 1)
	_front.draw_texture_rect_region(tex, Rect2(((b[0] as Vector2) - reach / 2.0).round(), reach.round()), Rect2(frame * cell.x, 0, cell.x, cell.y))


## Via libera, ma la capsula col Boss si stacca e scende verso la Terra.
func _descent() -> float:
	return clampf((ending_time() - 0.9) / 1.5, 0.0, 1.0)


func _descent_point(k: float) -> Vector2:
	var from := _capsule()
	return from + Vector2(-34.0 * k, (view.size.y - 40.0 - from.y) * k * k)


func _draw_descent() -> void:
	var k := _descent()
	if k <= 0.0:
		return
	_front.draw_circle(_capsule(), 13.0, Color("#0b0d20"))      # il guscio vuoto
	_front.draw_arc(_capsule(), 13.0, 0.4, 2.4, 16, Color(plasma, 0.5), 1.0)
	for n in range(12, 0, -1):
		var j := k - n * 0.02
		if j > 0.0:
			_front.draw_circle(_descent_point(j).round(), maxf(9.0 - n * 0.6, 1.0) * (1.0 - k * 0.45), Color(plasma, 0.6 - n * 0.045))
	_front.draw_circle(_descent_point(k).round(), 10.0 * (1.0 - k * 0.45), plasma)
	_front.draw_circle(_descent_point(k).round(), 6.5 * (1.0 - k * 0.45), plasma.lightened(0.75))


func _draw_light() -> void:
	if combat_manager == null:
		return
	if has_boss():
		_radial_at(_light, _capsule(), 64.0 + 8.0 * sin(_clock * 1.6), Color(plasma, 0.30 * (1.0 - _descent() if won() else 1.0)))
	for i in _ship:
		if ship_alive(i) and not _catatonic(i):
			_radial_at(_light, ship_at(i) + Vector2(0, 17), 15.0 + 2.0 * sin(_clock * 31.0 + i), Color(0.35, 0.65, 1.0, 0.55))
			if _berserk(i):
				_radial_at(_light, ship_at(i), 34.0, Color(1.0, 0.2, 0.1, 0.35 + 0.2 * sin(_clock * 16.0)))
	# chi sta per sparare raccoglie energia: è il momento di alzare gli scudi
	var left := combat_manager.reply_in(REPLY_DELAY)
	if left >= 0.0 and left < CHARGE_SECONDS and not is_over():
		var k := 1.0 - left / CHARGE_SECONDS
		for i in front_row():
			_radial_at(_light, alien_at(i) + Vector2(0, 14), 8.0 + 18.0 * k, Color(plasma, k))
	for b in _bolts:
		if _now >= b["start"]:
			_radial_at(_light, _bolt_point(b, (_now - b["start"]) / (b["end"] - b["start"])), 20.0, Color(b["color"], 0.55))
	for m in _missiles:
		var k: float = clampf((_now - m[2]) / MISSILE_SECONDS, 0.0, 1.0)
		_radial_at(_light, _missile_point(m, k * k * 0.4 + k * 0.6), 18.0, Color(1.0, 0.6, 0.2, 0.6))
	for b in _blasts:
		_radial_at(_light, b[0], 130.0 * (1.0 - (_now - b[1]) / BLAST_SECONDS), Color(1.0, 0.55, 0.2, 0.7))
	for b in _booms:
		var k: float = (_now - b[1]) / BOOM_SECONDS
		if k >= 0.0:
			_radial_at(_light, b[0], (90.0 if b[2] == "grande" else 50.0) * (1.0 - k), Color(1.0, 0.5, 0.2, 0.55))
	if won() and has_boss() and _descent() > 0.0:
		_radial_at(_light, _descent_point(_descent()), 60.0, Color(plasma, 0.7))
	if _flash > 0.0:
		_light.draw_rect(Rect2(-20, -20, view.size.x + 40, view.size.y + 40), Color(1.0, 0.95, 0.85, _flash * _flash * 0.8))
