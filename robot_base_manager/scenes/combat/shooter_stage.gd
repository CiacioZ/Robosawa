# shooter_stage.gd - La scena della Sortita pilotata (2026-12-27)
# Mette in scena SortieGame con i disegni della Sortita: stesso cielo, stesse navi, stessa
# nave madre di SortieStage, ma qui tutto si muove dove dice la partita. Non decide niente:
# legge posizioni e avvenimenti e ne fa colpi, scoppi, lampi e suoni.
class_name ShooterStage
extends SortieStage

const MOTHER_HIDDEN := -128.0      # finché non tocca a lei, la nave madre spunta appena
const TRAIL := 5

var game: SortieGame:
	set(value):
		game = value
		_over = -1.0
		_now = 0.0
var _trail := []                   # dove è passata la navicella durante lo scatto
var _ghost_hit := -9.0
var _haze := 0.6


func _process(delta: float) -> void:
	if game == null or combat_manager == null or not is_visible_in_tree() or size.y < 10.0:
		return
	_fit(float(CombatArt.phase("sortie").get("pixel_height", 270)), BACK_SIZE.x)
	game.field = Vector2(view.size)
	if not frozen:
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


func won() -> bool:
	return is_over() and game.result == "vittoria"


func arrived() -> bool:
	return _fitted and _clock > 1.0


# --- Posizioni ---

func ship_at(i: int) -> Vector2:
	var p: Vector2 = game.ships[i]["pos"]
	var late := clampf(1.1 - _clock * 1.1 + i * 0.08, 0.0, 1.0)
	p += Vector2(0, sin(_clock * 2.4 + i * 1.7) * 1.0 + late * late * 120.0)
	var fresh := clampf(1.0 - (game.time - game.ships[i]["arrived"]) * 1.1, 0.0, 1.0)      # arrivata dopo le altre
	if game.ships[i]["arrived"] >= 0.0:
		p.y += fresh * fresh * 120.0
	if won():
		var k := maxf(ending_time() - 0.75 - i * 0.07, 0.0)
		p.y -= 260.0 * k * k
	return p


func ship_alive(i: int) -> bool:
	return game.is_flying(i)


func ship_ratio(i: int) -> float:
	return float(game.ships[i]["nav"]["hp"]) / maxf(game.ships[i]["nav"]["max_hp"], 1.0)


func shown_hp(i: int) -> int:
	return game.ships[i]["nav"]["hp"]


func tender_at() -> Vector2:
	var p: Vector2 = game.tender["pos"]
	var late := clampf(1.4 - _clock * 1.1, 0.0, 1.0)
	p += Vector2(0, sin(_clock * 2.1) + late * late * 110.0)
	if game.tender["arrived"] >= 0.0:
		var fresh := clampf(1.0 - (game.time - game.tender["arrived"]) * 1.1, 0.0, 1.0)
		p.y += fresh * fresh * 110.0
	return _leave(p, 0.35)


func tender_flying() -> bool:
	return game.tender_flying()


func mother_at() -> Vector2:
	if game.mother.is_empty():
		var late := 0.0
		if game.gate_at > 0:       # l'ammiraglia si affaccia solo di là dal varco
			late = 1.0 - clampf((game.time - game.gate_since - SortieGame.GATE_SECONDS) / 2.5, 0.0, 1.0) if game.beyond else 1.0
		return Vector2(roundf((view.size.x - SortieGame.MOTHER_SIZE.x) / 2.0 + sin(_clock * 0.35) * 22.0), MOTHER_HIDDEN - 200.0 * late)
	var p := game.mother_pos()
	return Vector2(p.x, maxf(p.y, MOTHER_HIDDEN)).round()


## Una nave mandata da una regione.
func ally_at(k: int) -> Vector2:
	var p: Vector2 = game.allies[k]["pos"]
	var late := clampf(1.5 - _clock * 1.0 + k * 0.06, 0.0, 1.0)
	return _leave(p + Vector2(0, sin(_clock * 2.7 + k * 1.3) + late * late * 90.0), 0.2 + 0.05 * k)


## Il varco: nella prima metà dell'assalto si vede davanti, sempre più grande; poi ci si passa dentro.
## Ritorna [punto, raggio], il raggio è 0 se non si vede.
func gate() -> Array:
	if game.gate_at == 0:
		return [Vector2.ZERO, 0.0]
	var far := Vector2(view.size.x * 0.5, view.size.y * 0.2)
	var small := 12.0 + 22.0 * clampf((game.wave - 1 + minf((game.time - game.wave_started) / 10.0, 1.0)) / game.gate_at, 0.0, 1.0)
	var k := game.gate_progress()
	if not crosses():      # esce la guardia: si spalanca e poi si richiude
		return [far, small + 64.0 * sin(k * PI) if not game.beyond or k < 1.0 else small]
	if k >= 1.0:
		return [far, 0.0]
	var middle := Vector2(view.size) * Vector2(0.5, 0.56)
	return [far.lerp(middle, smoothstep(0.0, 0.42, k)), small + 640.0 * pow(k * 1.7, 4.0)]


## Si attraversa il varco? Se è l'Imperatore a venire da noi si resta di qua.
func crosses() -> bool:
	return game.forces.get("crossing", true)


# --- Regia ---

func _follow(delta: float) -> void:
	if _over < 0.0:
		_now = game.time
		if game.stage == SortieGame.Stage.OVER:
			_over = _now
	else:
		_now += delta
	for e in game.events:
		_play(e[0], e[1], e[2])
	game.events.clear()
	_booms = _booms.filter(func(b): return _now < b[1] + BOOM_SECONDS)
	_blasts = _blasts.filter(func(b): return _now < b[1] + BLAST_SECONDS)
	texts = texts.filter(func(t): return _clock - t[3] < 1.2)
	var wanted := 0.6 if game.mother.is_empty() else 0.0
	_haze = move_toward(_haze, wanted, delta * 0.5)
	if _mother.material is ShaderMaterial:
		(_mother.material as ShaderMaterial).set_shader_parameter("haze", Color("#141a3a", _haze))
	if game._alive(game.lead) and game.ships[game.lead]["dash"] > 0.0:
		_trail.push_front(game.ships[game.lead]["pos"])
		if _trail.size() > TRAIL:
			_trail.pop_back()
	elif not _trail.is_empty():
		_trail.pop_back()
	if game.stage == SortieGame.Stage.GATE and crosses() and not frozen:
		_scroll += delta * 46.0 * sin(game.gate_progress() * PI)
		_shake = maxf(_shake, 4.0 * sin(game.gate_progress() * PI))
	if won():
		_scroll += delta * maxf(ending_time() - 0.75, 0.0) * 12.0
		if has_boss() and ending_time() > 0.9:
			_shake = maxf(_shake, 1.2)


## Ogni avvenimento della partita: che cosa si vede e che cosa si sente.
func _play(what: String, at: Vector2, data: Variant) -> void:
	match what:
		"sparo":
			if data[0] == game.lead:
				_shot_sound(data[1])
		"sparo_nemico":
			Audio.play("laser_nemico", -9.0)
		"centro":
			_burst(at, 2, Vector2(0, 40), Color("#d8fbff") if not data else Color("#8a97a8"))
		"esplode" when data == "colossi":      # una nave enorme non sparisce in un colpo solo
			_flash = maxf(_flash, 0.3)
			_shake = maxf(_shake, 9.0)
			for k in 7:
				_booms.append([at + Vector2(randf_range(-52, 52), randf_range(-20, 18)), _now + k * 0.08, "grande" if k % 2 == 0 else "piccola"])
			_burst(at, 34, Vector2.ZERO, Color("#ffd86a"))
			Audio.play("esplosione_grande", 0.0, 0.9)
		"schiude":
			_burst(at, 14, Vector2(0, 20), plasma.lightened(0.4))
			Audio.play("morsi", -7.0, 1.35)
		"esplode":
			_booms.append([at, _now, "piccola"])
			_shake = maxf(_shake, 1.5)
			_burst(at, 12, Vector2.ZERO, Color("#ffd86a"))
			_burst(at, 7, Vector2.ZERO, plasma)
			Audio.play("esplosione", -4.0)
		"colpita":
			var by_me: bool = data[0] == game.lead
			_shake = maxf(_shake, 5.0 if by_me else 1.5)
			_burst(at, 10, Vector2(0, 40), plasma)
			_say("−%d" % data[1], at + Vector2(0, -22), Color("#ff7a5a"), by_me)
			if by_me:
				_flash = maxf(_flash, 0.35)
				Audio.play("danno", -2.0)
		"scudo":
			_burst(at, 10, Vector2.ZERO, LASER)
			Audio.play("scudo_colpo")
		"base":
			Audio.play("danno", -3.0)
			_booms.append([Vector2(at.x, view.size.y - 24.0), _now, "piccola"])
			_say("BASE COLPITA", at + Vector2(0, -26), Color("#ff7a5a"))
		"attraversa":
			_burst(at, 5, Vector2.ZERO, GHOST)
			_say("sfasato", at + Vector2(0, -20), GHOST)
		"devia":
			_burst(at, 5, Vector2(0, -60), Color("#9fd8ff"))
		"abbattuta":
			_booms.append([at, _now, "grande"])
			_ship[data]["gone"] = _now
			_shake = maxf(_shake, 9.0)
			_burst(at, 24, Vector2.ZERO, Color("#ffd86a"))
			Audio.play("abbattuta")
		"supporto_colpita":
			_shake = maxf(_shake, 2.5)
			_burst(at, 10, Vector2(0, 40), plasma)
			_say("−%d" % data, at + Vector2(0, -20), Color("#ff7a5a"))
			_tender["flash"] = _clock
			Audio.play("danno", -7.0, 1.2)
		"supporto_abbattuta":
			_booms.append([at, _now, "grande"])
			_tender["gone"] = _now
			_shake = maxf(_shake, 8.0)
			_burst(at, 24, Vector2.ZERO, Color("#ffd86a"))
			Audio.play("abbattuta")
		"supporto_arriva":
			Audio.play("assetto")
		"alleata_colpita":
			_burst(at, 6, Vector2(0, 40), plasma)
			Audio.play("danno", -13.0, 1.4)
		"alleata_abbattuta":
			_booms.append([at, _now, "grande"])
			_shake = maxf(_shake, 3.0)
			_burst(at, 14, Vector2.ZERO, Color("#ffd86a"))
			_say("%s: perduta" % WorldManager.region_name(data), at + Vector2(0, -20), Color("#ffb0a0"))
			Audio.play("abbattuta", -7.0, 1.2)
		"varco":
			Audio.play("varco" if crosses() else "arrivo_alieno")
		"oltre":
			if crosses():
				_flash = 1.0
		"presa":
			var label: Array = { "potenza": ["ARMI PIÙ FORTI", UiPalette.YELLOW], "scudo": ["SCUDO", Color("#8fe3ff")],
				"riparo": ["+%d HP" % SortieGame.REPAIR, Color("#9af07a")], "missili": ["+1 SBARRAMENTO", Color("#ff9a7a")],
				"rottame": ["+%d⚙" % game.forces.get("scrap", 2), Color("#dbe4e6")] }.get(data, ["", Color.WHITE])
			_say(label[0], at + Vector2(0, -20), label[1], data == "potenza")
			_burst(at, 8, Vector2(0, -30), label[1])
			var useful: bool = data != "rottame"
			Audio.play("mira_ok" if useful else "seleziona", -4.0, 1.3 if useful else 1.5)
		"scatto":
			Audio.play("schivata", -3.0)
		"sbarramento":
			_blasts.append([at, _now])
			_flash = 0.55
			_shake = maxf(_shake, 9.0)
			_burst(at, 34, Vector2.ZERO, Color("#ffd86a"))
			for k in 6:
				_booms.append([at + Vector2.from_angle(k * TAU / 6.0 + randf()) * randf_range(26, 86), _now + k * 0.05, "piccola"])
			Audio.play("sbarramento")
			Audio.play("esplosione_grande", 0.0, 1.0, 0.12)
		"cambio", "ordine", "arrivo":
			Audio.play("assetto")
		"cancella", "mina":
			_burst(at, 6, Vector2.ZERO, plasma)
			if what == "mina":
				_booms.append([at, _now, "piccola"])
				Audio.play("esplosione", -8.0, 1.4)
		"salto":
			_burst(at, 10, Vector2.ZERO, GHOST)
			Audio.play("scatto", -10.0, 1.6)
		"raggio":
			Audio.play("carica", -9.0, 1.4)
		"ondata":
			if data == 1:
				Audio.play("arrivo_alieno", -2.0)
		"nave_madre":
			Audio.play("arrivo_alieno", 2.0, 0.7)
			_shake = maxf(_shake, 4.0)
		"scudo_madre":
			_ghost_hit = _clock
			_burst(at, 3, Vector2(0, 50), Color("#9fd8ff"))
		"torretta":
			_booms.append([at, _now, "grande"])
			_shake = maxf(_shake, 6.0)
			_burst(at, 22, Vector2(0, 40), Color("#ffd86a"))
			Audio.play("esplosione_grande", -3.0, 1.2)
		"nucleo":
			_say("NUCLEO SCOPERTO!", at + Vector2(0, 34), UiPalette.YELLOW, true)
			Audio.play("guasto", -4.0)
		"nucleo_rotto":
			_flash = 0.9
			_shake = maxf(_shake, 14.0)
			for k in 12:
				_booms.append([at + Vector2(randf_range(-170, 170), randf_range(-60, 20)), _now + k * 0.09, "grande" if k % 2 == 0 else "piccola"])
			Audio.play("esplosione_grande", 3.0, 0.8)


## Ogni arma ha la sua voce; bassa, perché spara di continuo.
func _shot_sound(weapon: String) -> void:
	var pitch: float = { "perforante": 0.7, "ventaglio": 1.25, "onda": 0.7, "ricerca": 1.5 }.get(weapon, 1.05)
	match weapon:
		"ricerca":
			Audio.play("scatto", -13.0, pitch)
		"onda":
			Audio.play("schivata", -13.0, pitch)
		_:
			Audio.play("laser", -13.0, pitch)


# --- Disegno ---

## Di là dal varco cambia tutto il cielo.
func _image(key: String) -> Texture2D:
	var other: Dictionary = CombatArt.info("sortie", "sfondo_oltre")
	if game != null and game.beyond and crosses() and other.has(key):
		return PixelArt.texture(other[key])
	return super(key)


func _draw_back() -> void:
	super()
	if game == null:
		return
	var g := gate()
	if g[1] > 0.0:
		_draw_vortex(_back, g[0], g[1])


func _draw_aliens() -> void:
	if game == null:
		return
	var rows: Array = CombatArt.info("sortie", "aliene").get("rows", [])
	for a in game.aliens:
		var flash: bool = game.time - a["flash"] < FLASH_SECONDS and a["flash"] >= 0.0
		var tint := Color(6, 6, 6) if flash else Color.WHITE
		if a["ghost"]:
			tint = Color(0.8, 0.8, 1.4, 0.22 + 0.08 * sin(_clock * 14.0))
		elif a["kind"] == "colossi":
			_draw_giant(a, tint)
			continue
		elif a["kind"] == "uovo" and not flash:      # sta per aprirsi: lampeggia sempre più in fretta
			var ripe: float = (game.time - a["since"]) / SortieGame.HATCH_SECONDS
			if ripe > 0.45 and int(_clock * lerpf(6.0, 18.0, ripe)) % 2 == 0:
				tint = Color(1.9, 1.9, 1.9)
		_cell(_aliens, "aliene", int(_clock * 9.0 + a["id"] * 3) % 8, maxi(rows.find(a["kind"]), 0), a["pos"], tint)


## Un Colosso: lo scafo e sopra i suoi quattro cannoni; quelli distrutti restano buchi che fumano.
func _draw_giant(a: Dictionary, tint: Color) -> void:
	_cell(_aliens, "colosso", int(_clock * 5.0 + a["id"]) % 8, 0, a["pos"], tint)
	for g in a["guns"]:
		var at: Vector2 = a["pos"] + g["at"]
		if g["hp"] > 0.0:
			_cell(_aliens, "cannoni", int(_clock * 6.0 + g["at"].x) % 4, 0, at, Color(6, 6, 6) if game.time - g["flash"] < FLASH_SECONDS else tint)
			continue
		_cell(_aliens, "cannoni", 4, 0, at, tint)
		for k in 4:
			var f := fposmod(_clock * 0.9 + k * 0.25, 1.0)
			var r := 1.0 + f * 3.0
			_aliens.draw_rect(Rect2((at + Vector2(sin(k * 2.0 + _clock) * 3.0, -2.0 - f * 20.0) - Vector2.ONE * r).round(), Vector2.ONE * roundf(r * 2.0)), Color(0.16, 0.14, 0.2, 0.6 * (1.0 - f)))


func _draw_fleet() -> void:
	if game == null:
		return
	_draw_allies()
	_draw_tender()
	for i in game.ships.size():
		var s: Dictionary = game.ships[i]
		var p := ship_at(i)
		var row: int = s["nav"].get("slot", i) % 5
		if not ship_alive(i):
			var t: float = _now - _ship[i]["gone"]
			if _ship[i]["gone"] >= 0.0 and t < 5.0 and t > 0.12:
				var dim := clampf(1.0 - t / 5.0, 0.0, 1.0)
				_cell(_fleet, "navicelle", 8, row, p + Vector2(t * 5.0, t * t * 3.0), Color(dim, dim, dim, minf(dim * 2.0, 1.0)))
			continue
		if i == game.lead:
			for k in _trail.size():
				_cell(_fleet, "navicelle", 0, row, _trail[k], Color(0.5, 0.9, 1.6, 0.42 - k * 0.07))
		var breakdown: int = s["nav"].get("breakdown", 0)
		var tint := Color.WHITE
		if breakdown == TraumaManager.Breakdown.CATATONIA:
			tint = Color(0.42, 0.44, 0.58)
		elif breakdown == TraumaManager.Breakdown.BERSERK:
			tint = Color(1.5, 0.75, 0.7).lerp(Color.WHITE, 0.5 + 0.5 * sin(_clock * 16.0))
		elif i != game.lead:
			tint = Color(0.82, 0.84, 0.94)       # i compagni un po' più spenti: la tua si trova subito
		if s["flash"] >= 0.0 and game.time - s["flash"] < FLASH_SECONDS:
			tint = Color(6, 6, 6)
		elif s["grace"] > 0.0 and s["dash"] <= 0.0 and int(_clock * 16.0) % 2 == 0 and not is_over():
			tint.a = 0.35
		_cell(_fleet, "navicelle", int(_clock * 10.0 + i * 3) % 8, row, p, tint)
		if ship_ratio(i) < 0.4:
			for k in 5:
				var f := fposmod(_clock * 1.3 + k * 0.2, 1.0)
				var r := 1.0 + f * 3.0
				_fleet.draw_rect(Rect2((p + Vector2(5 + sin(k * 2.0 + _clock * 3.0) * 3.0, 6 + f * 26.0) - Vector2.ONE * r).round(), Vector2.ONE * roundf(r * 2.0)),
					Color(0.16, 0.14, 0.2, 0.75 * (1.0 - f)))


## Le navi delle regioni: più piccole e più spente delle nostre, ognuna coi suoi colori.
func _draw_allies() -> void:
	var rows: Array = CombatArt.info("sortie", "regioni").get("rows", [])
	for k in game.allies.size():
		var a: Dictionary = game.allies[k]
		var row := maxi(rows.find(a["region"]), 0)
		if a["hp"] <= 0:
			var t: float = _now - a["gone"]
			if t > 0.1 and t < 4.0:
				var dim := clampf(1.0 - t / 4.0, 0.0, 1.0)
				_cell(_fleet, "regioni", 8, row, a["pos"] + Vector2(t * 6.0, t * t * 4.0), Color(dim, dim, dim, minf(dim * 2.0, 1.0)))
			continue
		var hit: bool = game.time - a["flash"] < FLASH_SECONDS
		_cell(_fleet, "regioni", int(_clock * 10.0 + k * 3) % 8, row, ally_at(k), Color(6, 6, 6) if hit else Color(0.86, 0.88, 0.96))


func _draw_front() -> void:
	if game == null:
		return
	_draw_parts()
	_draw_bars()
	for d in game.drops:
		_draw_drop(d)
	for s in game.shots:
		_draw_shot(s)
	for i in game.ships.size():
		if ship_alive(i) and game.ships[i]["bubble"] > 0 and not won():
			_draw_strip(_front, _effect("scudo"), int(_clock * 8.0) % 6, ship_at(i), Color(1, 1, 1, 0.75))
	if ship_alive(game.lead) and not is_over():
		_draw_lead(ship_at(game.lead))
	if game.tender_in_danger() and not is_over() and int(_clock * 9.0) % 3 != 0:
		_draw_danger(tender_at())
	for b in game.beams:
		_draw_beam(b)
	for b in game.bullets:
		_draw_bullet(b)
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


## La navicella del giocatore: quattro angoli gialli attorno e, al centro, il punto che i
## colpi devono toccare per farle male.
func _draw_lead(p: Vector2) -> void:
	p = p.round()
	var c := UiPalette.YELLOW
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			var corner := p + Vector2(sx * 21, sy * 19)
			_front.draw_rect(Rect2(corner - Vector2(4 if sx > 0 else 0, 0), Vector2(5, 1)), c)
			_front.draw_rect(Rect2(corner - Vector2(0, 3 if sy > 0 else 0), Vector2(1, 4)), c)
	_front.draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color("#0b0916"))
	_front.draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), Color.WHITE if int(_clock * 6.0) % 2 == 0 else LASER)


## Qualcuno mira alla navicella di supporto: un segnale rosso sopra di lei.
func _draw_danger(p: Vector2) -> void:
	var at := (p + Vector2(0, -26)).round()
	_front.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -8), at + Vector2(9, 7), at + Vector2(-9, 7)]), Color("#0b0916"))
	_front.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -5), at + Vector2(6, 5), at + Vector2(-6, 5)]), Color("#ff5a3c"))
	_front.draw_rect(Rect2(at + Vector2(-1, -2), Vector2(2, 4)), Color.WHITE)
	_front.draw_rect(Rect2(at + Vector2(-1, 3), Vector2(2, 1)), Color.WHITE)


func _draw_bars() -> void:
	if game.tender_flying() and not is_over():
		_bar((tender_at() + Vector2(-13, -19)).round(), 26, clampf(float(game.tender["nav"]["hp"]) / game.tender["nav"]["max_hp"], 0.0, 1.0))
	for k in game.allies.size():
		var left: float = float(game.allies[k]["hp"]) / game.allies[k]["max_hp"]
		if left > 0.0 and left < 1.0 and not is_over():
			_bar((ally_at(k) + Vector2(-9, 13)).round(), 18, left)
	for a in game.aliens:
		for g in game.guns_of(a):
			if g["hp"] < SortieGame.GUN_HP * game.forces.get("toughness", 1.0):
				_bar((a["pos"] + g["at"] + Vector2(-8, -13)).round(), 16, clampf(g["hp"] / (SortieGame.GUN_HP * game.forces.get("toughness", 1.0)), 0.0, 1.0))
		if a["hp"] < a["max_hp"] and not a["ghost"]:
			_bar((a["pos"] + Vector2(-11, -21)).round() if a["kind"] != "colossi" else (a["pos"] + Vector2(-26, -36)).round(),
				22 if a["kind"] != "colossi" else 52, clampf(a["hp"] / a["max_hp"], 0.0, 1.0))


func _bar(at: Vector2, width: int, left: float) -> void:
	_front.draw_rect(Rect2(at - Vector2.ONE, Vector2(width + 2, 4)), Color("#0b0916"))
	_front.draw_rect(Rect2(at, Vector2(maxf(roundf(width * left), 1.0), 2)),
		Color("#7fe36a") if left > 0.5 else (Color("#ecaa11") if left > 0.25 else Color("#ff5a3c")))


## Torrette e nucleo della nave madre: quanto resistono ancora, e i buchi di quelle distrutte.
func _draw_parts() -> void:
	if game.mother.is_empty() or game.mother["state"] == "arriva":
		return
	var closed: bool = game.mother["state"] == "torrette"
	for p in game.mother["parts"]:
		var at := game.part_pos(p).round()
		var r := 21.0 if p["core"] else 9.0
		if p["hp"] <= 0.0:
			_front.draw_circle(at, r * 0.8, Color("#0b0916"))
			_front.draw_circle(at + Vector2(1, 1), r * 0.45, Color("#5a1a14").lerp(Color("#d8502a"), 0.5 + 0.5 * sin(_clock * 9.0 + at.x)))
			for k in 4:
				var f := fposmod(_clock * 0.9 + k * 0.25, 1.0)
				_front.draw_circle((at + Vector2(sin(k * 2.0 + _clock) * 3.0, -f * 22.0)).round(), 2.0 + f * 4.0, Color(0.16, 0.14, 0.2, 0.6 * (1.0 - f)))
			continue
		if game.time - p["flash"] < FLASH_SECONDS and p["flash"] >= 0.0:
			_front.draw_circle(at, r, Color(1, 1, 1, 0.85))
		if p["core"] and closed:
			# finché ci sono torrette il nucleo è dietro uno scudo
			var hit := _clock - _ghost_hit < 0.15
			_front.draw_arc(at, r + 6.0, 0, TAU, 40, Color("#9fd8ff", 0.9 if hit else 0.4 + 0.15 * sin(_clock * 4.0)), 2.0)
			continue
		var pulse := 1.0 + 0.12 * sin(_clock * 8.0)
		_front.draw_arc(at, (r + 5.0) * pulse, 0, TAU, 32, Color(UiPalette.YELLOW, 0.85), 1.0)
		_bar(at + Vector2(-16 if p["core"] else -11, r + 8.0), 32 if p["core"] else 22, clampf(p["hp"] / p["max_hp"], 0.0, 1.0))


func _draw_drop(d: Dictionary) -> void:
	var late: bool = d["pos"].y > game.field.y - 40.0
	if late and int(_clock * 12.0) % 2 == 0:
		return
	var info := _effect("capsule")
	_draw_strip(_front, info, maxi((info.get("names", []) as Array).find(d["kind"]), 0), d["pos"] + Vector2(0, sin(_clock * 4.0 + d["born"]) * 1.5))


func _draw_shot(s: Dictionary) -> void:
	var p: Vector2 = s["pos"]
	var c: Color = FLEET_COLORS[int(s["ship"]) % 5] if game.ships.size() > 1 else LASER
	var soft: float = 1.0 if s["ship"] == game.lead else 0.6
	var dir: Vector2 = s["vel"].normalized()
	match s["kind"]:
		"alleata":
			_front.draw_line(p - dir * 7.0, p, Color("#bfe8d0", 0.75), 2.0)
		"perforante":
			_front.draw_line(p - dir * 26.0, p, Color(c, soft), 4.0)
			_front.draw_line(p - dir * 22.0, p, Color(1, 1, 1, soft), 2.0)
		"onda":
			var r := game.shot_reach(s)
			_front.draw_arc(p + Vector2(0, r * 0.7), r, -PI * 0.86, -PI * 0.14, 18, Color(c, 0.9 * soft), 4.0)
			_front.draw_arc(p + Vector2(0, r * 0.7), r - 1.0, -PI * 0.8, -PI * 0.2, 18, Color(1, 1, 1, 0.9 * soft), 1.0)
		"ricerca":
			for n in 5:
				_front.draw_rect(Rect2((p - dir * (6.0 + n * 4.0)).round() - Vector2.ONE, Vector2(3, 3)), Color("#ffb040", soft) if n < 2 else Color(0.72, 0.7, 0.78, 0.5 - n * 0.08))
			var info := _effect("missile")
			var tex := PixelArt.texture(info.get("image", ""))
			if tex != null:
				_front.draw_set_transform(p.round(), dir.angle() + PI / 2.0, Vector2(0.55, 0.55))
				_front.draw_texture(tex, -PixelArt.vec(info["size"]) / 2.0, Color(1, 1, 1, soft))
				_front.draw_set_transform(Vector2.ZERO)
		_:
			var length := 11.0 if s["kind"] == "gemelli" else 7.0
			_front.draw_line(p - dir * length, p, Color(c, soft), 3.0)
			_front.draw_line(p - dir * (length - 3.0), p, Color(1, 1, 1, soft), 1.0)


## I colpi nemici: bordo scuro, colore del Boss, cuore chiaro. Si devono vedere bene.
func _draw_bullet(b: Dictionary) -> void:
	var p: Vector2 = b["pos"].round()
	if b.get("ghost", false):
		_front.draw_circle(p, b["r"], Color(GHOST, 0.3))
		return
	if b["kind"] == "mina":
		_draw_strip(_front, _effect("mina"), int(_clock * 6.0) % 4, p)
		return
	var r: float = b["r"] + (0.8 * sin(_clock * 12.0) if b["kind"] == "grande" else 0.0)
	_front.draw_circle(p, r + 1.6, Color("#0b0916"))
	_front.draw_circle(p, r + 0.4, plasma)
	_front.draw_circle(p, r * 0.55, plasma.lightened(0.8))


func _draw_beam(b: Dictionary) -> void:
	var t: float = game.time - b["start"]
	var x: float = roundf(b["x"])
	if t < SortieGame.BEAM_WARN:
		var on := int(t * 16.0) % 2 == 0
		_front.draw_rect(Rect2(x - 1, b["y"], 2, game.field.y - b["y"]), Color(plasma, 0.75 if on else 0.35))
		return
	var k := clampf((t - SortieGame.BEAM_WARN) / SortieGame.BEAM_TIME, 0.0, 1.0)
	var w := SortieGame.BEAM_WIDTH * (1.0 - k * k)
	_front.draw_rect(Rect2(x - w - 1, b["y"], w * 2 + 2, game.field.y - b["y"]), Color("#0b0916", 0.8))
	_front.draw_rect(Rect2(x - w, b["y"], w * 2, game.field.y - b["y"]), plasma)
	_front.draw_rect(Rect2(x - w * 0.45, b["y"], w * 0.9, game.field.y - b["y"]), plasma.lightened(0.85))


func _draw_wave(b: Array) -> void:
	var info := _effect("onda")
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	var reach := Vector2(1.0, 0.62) * SortieGame.BOMB_RADIUS * 2.0 * Vector2(cell.x / 208.0, cell.y / 84.0)
	var frame := clampi(int((_now - b[1]) / BLAST_SECONDS * int(info["frames"])), 0, int(info["frames"]) - 1)
	_front.draw_texture_rect_region(tex, Rect2(((b[0] as Vector2) - reach / 2.0).round(), reach.round()), Rect2(frame * cell.x, 0, cell.x, cell.y))


func _draw_light() -> void:
	if game == null:
		return
	if has_boss():
		var core := 0.24 if game.mother.is_empty() or game.mother["state"] != "nucleo" else 0.55
		_radial_at(_light, _capsule(), 64.0 + 8.0 * sin(_clock * 1.6), Color(plasma, core * (1.0 - _descent() if won() else 1.0)))
	for i in game.ships.size():
		if ship_alive(i):
			_radial_at(_light, ship_at(i) + Vector2(0, 17), 15.0 + 2.0 * sin(_clock * 31.0 + i), Color(0.35, 0.65, 1.0, 0.55))
	for k in game.allies.size():
		if game.allies[k]["hp"] > 0:
			_radial_at(_light, ally_at(k) + Vector2(0, 11), 9.0 + 2.0 * sin(_clock * 27.0 + k), Color(0.35, 0.65, 1.0, 0.4))
	var g := gate()
	if g[1] > 0.0:
		_radial_at(_light, g[0], g[1] * 1.8 + 10.0, Color(0.55, 0.3, 1.0, 0.35))
	if game.tender_flying():
		for side: float in [-13.0, -3.0, 3.0, 13.0]:
			_radial_at(_light, tender_at() + Vector2(side, 18), 9.0 + 2.0 * sin(_clock * 29.0 + side), Color(0.35, 0.65, 1.0, 0.45))
	for a in game.aliens:      # chi sta per sparare raccoglie energia: è il momento di spostarsi
		if a["charge"] >= 0.0:
			var k := clampf((game.time - a["charge"]) / SortieGame.CHARGE_TIME, 0.0, 1.0)
			for gun in game.guns_of(a):
				_radial_at(_light, a["pos"] + gun["at"] + Vector2(0, 12), 7.0 + 15.0 * k, Color(plasma, k))
			if game.guns_of(a).is_empty():
				_radial_at(_light, a["pos"] + Vector2(0, 12), 8.0 + 18.0 * k, Color(plasma, k))
	if not game.mother.is_empty():
		for p in game.mother["parts"]:
			if p["charge"] >= 0.0 and p["hp"] > 0.0:
				var k := clampf((game.time - p["charge"]) / SortieGame.CHARGE_TIME, 0.0, 1.0)
				_radial_at(_light, game.part_pos(p), 12.0 + 26.0 * k, Color(plasma, k))
	for b in game.bullets:
		if not b.get("ghost", false):
			_radial_at(_light, b["pos"], b["r"] * 3.4, Color(plasma, 0.35))
	for b in game.beams:
		if game.time - b["start"] >= SortieGame.BEAM_WARN:
			_radial_at(_light, Vector2(b["x"], b["y"]), 40.0, Color(plasma, 0.8))
	for d in game.drops:
		_radial_at(_light, d["pos"], 15.0, Color(1.0, 0.9, 0.6, 0.25 + 0.1 * sin(_clock * 6.0)))
	for b in _blasts:
		_radial_at(_light, b[0], 150.0 * (1.0 - (_now - b[1]) / BLAST_SECONDS), Color(1.0, 0.55, 0.2, 0.7))
	for b in _booms:
		var k: float = (_now - b[1]) / BOOM_SECONDS
		if k >= 0.0:
			_radial_at(_light, b[0], (90.0 if b[2] == "grande" else 50.0) * (1.0 - k), Color(1.0, 0.5, 0.2, 0.5))
	if won() and has_boss() and _descent() > 0.0:
		_radial_at(_light, _descent_point(_descent()), 60.0, Color(plasma, 0.7))
	if _flash > 0.0:
		_light.draw_rect(Rect2(-20, -20, view.size.x + 40, view.size.y + 40), Color(1.0, 0.95, 0.85, _flash * _flash * 0.8))
