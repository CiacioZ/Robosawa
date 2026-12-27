# boss_stage.gd - La scena dello scontro col Boss in pixel art (2026-12-26, nuova grafica)
# Sfondo a piani, lottatori animati (sezione "boss" di art.json) ed effetti seguono le fasi
# di BossDuel; non decide niente. Il disegno sulla griglia dei pixel sta in PixelStage.
class_name BossStage
extends PixelStage

## Altezza della scena in pixel d'arte, e quanto stanno in basso i piedi
const PIXEL_HEIGHT := 200.0
const FEET := 34.0
const SEPARATION := 0.225          # distanza dal centro, in frazioni della larghezza
const BACK_SIZE := Vector2(1200, 330)
## Lo scambio: prima colpisce il Robot, poi il Boss (secondi di stage_time)
const HALF := BossDuel.AFTER_SECONDS / 2.0
## Quando arrivano i colpi: da qui calano le barre degli HP
const ROBOT_HITS := 0.5
const BOSS_HITS := HALF + 0.42
## Fine dello scontro: ultimo colpo, crollo ed esplosioni prima del resoconto
const ENDING_SECONDS := 3.4

const CHARGES := { "maglio_perforante": "maglio_carica", "aggancio_magnetico": "scudo",
	"attacco_combinato": "raggio_carica", "arma_a_chiamata": "finale", "scudo_energetico": "scudo",
	"manovra_evasiva": "evasione", "salto_temporale": "evasione", "colpo_finale": "finale" }

var duel: BossDuel
var texts := []                    # scritte dei danni, disegnate dal pannello: [testo, punto, colore, età]
var _back: Node2D
var _glow: Node2D
var _ground: Node2D                # ombre
var _beast: Node2D                 # il Boss, con la sua livrea
var _fighters: Node2D              # il Robot
var _front: Node2D
var _light: Node2D
var _coat_key := ""
var _seen := {}                    # lottatore → [animazione, momento in cui è cominciata]
var _dark := 0.0
var _events := {}                  # cose già successe in questo scambio (scossoni, scintille)
var _last_stage := -1
var _last_exchange := -1
var _greeted := false
var _effects := []


static func available() -> bool:
	return CombatArt.available("boss") and CombatArt.phase("boss").has("lottatori")


func _init() -> void:
	super()
	_back = _layer(_draw_back)
	_glow = _layer(_draw_glow, true)
	_ground = _layer(_draw_shadows)
	_beast = _layer(_draw_beast)
	_fighters = _layer(_draw_robot)
	_front = _layer(_draw_front)
	_light = _layer(_draw_light, true)
	dress(_beast, {})


func _process(delta: float) -> void:
	if duel == null or not is_visible_in_tree() or size.y < 10.0:
		return
	_clock += delta
	_fit(PIXEL_HEIGHT, BACK_SIZE.x)
	if duel.stage != _last_stage or duel.exchange != _last_exchange:
		_last_stage = duel.stage
		_last_exchange = duel.exchange
		_events.clear()
		_cue_stage()
	_calm_down(delta)
	_direct()
	var offset := _shake_offset()
	_back.position = (offset * 0.4).round()
	_glow.position = _back.position
	_fighters.position = offset
	_ground.position = offset
	_beast.position = offset
	_light.position = offset
	_front.position = (offset * 1.6).round()
	_dress()
	for node in [_back, _glow, _ground, _beast, _fighters, _front, _light]:
		node.queue_redraw()
	queue_redraw()


## Un punto della scena (pixel d'arte) in punti dello schermo.
func to_screen(p: Vector2) -> Vector2:
	return (p + _fighters.position) * _px


# --- Lottatori ---

static func info(kind: String) -> Dictionary:
	return CombatArt.phase("boss").get("lottatori", {}).get(kind, {})


## Il Robot che combatte: ogni tipo ha il suo, lo stesso che si completa nell'Aggancio.
static func robot_kind() -> String:
	var kind: String = { GameData.RobotArchetype.SQUADRA_COMBINATA: "robot_squadra",
		GameData.RobotArchetype.MODULARE_MAGNETICO: "robot_modulare" }.get(GameState.robot_archetype, "robot")
	return kind if CombatArt.phase("boss").get("lottatori", {}).has(kind) else "robot"


## Il disegno del Boss: lo decide EnemyManager.species a inizio scontro.
func boss_kind() -> String:
	var encounter: Dictionary = duel.cm.encounter
	var kind: String = encounter["species"][0] if encounter.has("species") else EnemyManager.species(encounter)[0]
	return kind if CombatArt.phase("boss").get("lottatori", {}).has(kind) else "invasori"


## Le misure di un lottatore, in pixel d'arte dai piedi (altezza, centro, dove lo si colpisce…).
static func measure(kind: String, key: String, fallback: Variant) -> Variant:
	return info(kind).get("misure", {}).get(key, fallback)


## Il punto del Boss dove arrivano i colpi.
func boss_target() -> Vector2:
	return boss_spot() + PixelArt.vec(measure(boss_kind(), "bersaglio", null), Vector2(-14, -78))


## Il centro del corpo del Boss.
func boss_center() -> Vector2:
	return boss_spot() + PixelArt.vec(measure(boss_kind(), "centro", null), Vector2(0, -70))


func boss_height() -> float:
	return float(measure(boss_kind(), "alto", 140))


## La livrea: il primo incontro ha i colori del disegno, gli altri li sostituiscono.
func _dress() -> void:
	var coat := int(duel.cm.encounter.get("coat", 0))
	var key := "%s/%d" % [boss_kind(), coat]
	if key == _coat_key:
		return
	_coat_key = key
	var coats: Array = info(boss_kind()).get("tinte", [])
	dress(_beast, coats[coat - 1] if coat > 0 and coat <= coats.size() else {})


func ground() -> float:
	return view.size.y - FEET


func robot_spot() -> Vector2:
	return Vector2(roundf(view.size.x * 0.5 - _distance()), ground())


func boss_spot() -> Vector2:
	return Vector2(roundf(view.size.x * 0.5 + _distance()), ground())


func _distance() -> float:
	return clampf(view.size.x * SEPARATION, 110.0, 220.0)


## Un punto notevole (bocca, petto, pugno) di un'animazione, dai piedi del lottatore.
func point(kind: String, anim: String, key: String, fallback: Vector2) -> Vector2:
	var points: Dictionary = info(kind).get("anims", {}).get(anim, {}).get("punti", {})
	return PixelArt.vec(points.get(key), fallback)


## Fotogramma di un'animazione dopo t secondi. Le pose tenute respirano: alternano piano gli
## ultimi due fotogrammi.
func _frame(kind: String, anim: String, t: float, hold := -1) -> int:
	var a: Dictionary = info(kind).get("anims", {}).get(anim, {})
	if a.is_empty():
		return 0
	var n := int(a["count"])
	var i := int(t * float(a["fps"]))
	if a.get("loop", false):
		return int(a["start"]) + posmod(i, n)
	var last := n - 1 if hold < 0 else mini(hold, n - 1)
	if i > last + 4 and last > 0 and anim not in ["maglio", "sconfitto", "ko"]:
		return int(a["start"]) + last - (int(_clock * 2.2) % 2)
	return int(a["start"]) + clampi(i, 0, last)


## Da quanto dura l'animazione di chi: riparte quando cambia.
func _age(who: String, anim: String) -> float:
	if not _seen.has(who) or _seen[who][0] != anim:
		_seen[who] = [anim, _clock]
	return _clock - _seen[who][1]


func _paint(node: Node2D, kind: String, frame: int, feet: Vector2, tint := Color.WHITE) -> void:
	var i := info(kind)
	var tex := PixelArt.texture(i.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(i["size"])
	var cols := int(i["cols"])
	node.draw_texture_rect_region(tex, Rect2((feet - PixelArt.vec(i["anchor"])).round(), cell),
		Rect2(Vector2(frame % cols, frame / cols) * cell, cell), tint)


# --- Regia: che cosa fanno i due in questo momento ---

var _robot := {}
var _boss := {}


func _direct() -> void:
	var kind := boss_kind()
	_robot = { "anim": "idle", "t": -1.0, "at": robot_spot(), "tint": Color.WHITE, "hold": -1, "ghost": false }
	_boss = { "kind": kind, "anim": "idle", "t": -1.0, "at": boss_spot(), "tint": Color.WHITE, "alpha": 1.0 }
	_effects = []
	texts = []
	var dark := 0.0
	match duel.stage:
		BossDuel.Stage.DECIDE, BossDuel.Stage.CALIBRATE, BossDuel.Stage.FINISHER:
			_direct_waiting()
			if duel.stage == BossDuel.Stage.FINISHER:
				dark = 0.55
		BossDuel.Stage.AFTER:
			_direct_robot_blow(duel.stage_time)
			if duel.stage_time >= HALF:
				_direct_boss_blow(duel.stage_time - HALF)
			if duel.command == "colpo_finale" and duel.stage_time < HALF:
				dark = 0.6
		BossDuel.Stage.OVER:
			_direct_ending(duel.stage_time)
			if duel.command == "colpo_finale" and duel.stage_time < HALF:
				dark = 0.6
	_dark = move_toward(_dark, dark, 0.06)


## Il verso del mostro: sempre lo stesso per la sua specie.
func _roar() -> int:
	return absi(boss_kind().hash()) % 5 + 1


## Suoni dell'inizio di ogni fase dello scambio.
func _cue_stage() -> void:
	match duel.stage:
		BossDuel.Stage.DECIDE:
			if not _greeted:
				_greeted = true
				Audio.play("ruggito_%d" % _roar(), 0.0, 1.0, 0.5)
			elif duel.intent == "devastante" and not duel.auto and not duel.intent_hidden():
				Audio.play("ruggito_%d" % _roar(), -2.0, 0.85)
		BossDuel.Stage.CALIBRATE:
			Audio.play("carica", -4.0, 1.2)
		BossDuel.Stage.FINISHER:
			Audio.play("carica")
			Audio.play("lama", -3.0, 0.8, 0.3)


## Si decide o si prepara il colpo: il Boss mostra che cosa farà, il Robot si mette in guardia.
func _direct_waiting() -> void:
	if not duel.auto and not duel.intent_hidden():
		match duel.intent:
			"carica":
				_boss["anim"] = "carica_carica"
			"raffica":
				_boss["anim"] = "raffica_carica"
			"guardia":
				_boss["anim"] = "guardia"
				_effects.append(["barriera", _boss_front(), true, 0.55])
			"accumulo", "devastante":
				var fierce: bool = duel.intent == "devastante"
				_boss["anim"] = "accumulo"
				var pulse := 0.5 + 0.5 * sin(_clock * (11.0 if fierce else 5.0))
				_boss["tint"] = Color.WHITE.lerp(Color(1.45, 1.05, 0.82), pulse)
				_effects.append(["alone", boss_center(), 120.0 + 30.0 * pulse, Color(1.0, 0.45, 0.15, 0.5)])
				_embers(_boss["at"], 0.5 if fierce else 0.25)
				if fierce:
					_boss["at"] += Vector2(roundf(sin(_clock * 47.0)), 0)
	match duel.stage:
		BossDuel.Stage.DECIDE:
			if duel.auto:
				return
			match duel.stance:
				"scudo":
					_robot["anim"] = "scudo"
					_effects.append(["barriera", _robot["at"] + Vector2(46, -62), false, 0.35])
				"evasione":
					_robot["anim"] = "evasione"
					_robot["hold"] = 2
				"affondo":
					_robot["anim"] = CHARGES.get(duel.command, "idle")
		BossDuel.Stage.CALIBRATE:
			_robot["anim"] = CHARGES.get(duel.command, "idle")
			_charge_glow()
		BossDuel.Stage.FINISHER:
			_robot["anim"] = "finale"
			_charge_glow(1.6)
			_embers(_robot["at"], 0.5)


func _charge_glow(power := 1.0) -> void:
	var anim: String = _robot["anim"]
	var where := "pugno" if anim == "maglio_carica" else "petto"
	var p: Vector2 = _robot["at"] + point(robot_kind(), anim, where, Vector2(8, -80))
	_effects.append(["alone", p, (34.0 + 10.0 * sin(_clock * 14.0)) * power, Color(1.0, 0.75, 0.3, 0.8)])


## Il colpo del Robot. t = secondi dall'inizio dello scambio.
func _direct_robot_blow(t: float) -> void:
	var dealt: int = duel.last_result.get("dealt", 0)
	var command: String = duel.last_result.get("command", duel.command)
	if duel.command == "colpo_annullato":
		command = duel.command
	var chest := boss_target()
	var hit := -1.0        # quando arriva il colpo
	if duel.last_intent == "guardia" and t < HALF:
		_boss["anim"] = "guardia"
		_effects.append(["barriera", _boss_front(), true, 0.7])
	if t < HALF:
		match command:
			"maglio_perforante", "aggancio_magnetico":
				hit = _rocket_punch(t, chest)
			"attacco_combinato":
				_robot["anim"] = "raggio"
				_robot["t"] = t
				hit = 0.28
				if t > 0.16 and _once("suono"):
					Audio.play("raggio")
				if t > 0.18 and t < 0.95:
					_beam("raggio", _robot["at"] + point(robot_kind(), "raggio", "petto", Vector2(20, -84)), chest, t)
			"arma_a_chiamata":
				_robot["anim"] = "finale"
				_robot["t"] = t
				hit = 0.45
				if t > 0.2 and _once("suono"):
					Audio.play("lama")
				if t > 0.38 and t < 1.05:
					_effects.append(["raggio_dal_cielo", chest + Vector2(6, 0), t])
			"colpo_finale":
				_robot["anim"] = "raggio" if t > 0.32 else "finale"
				_robot["t"] = t - 0.32 if t > 0.32 else 1.0
				hit = 0.44
				if t > 0.05 and _once("suono"):
					Audio.play("lama", 0.0, 1.15)
				if t <= 0.36:
					_charge_glow(2.2 + t * 4.0)
				if t > 0.38 and t < 1.2:
					_beam("raggio_finale", _robot["at"] + point(robot_kind(), "raggio", "petto", Vector2(20, -84)), chest, t)
					_shake = maxf(_shake, 3.0)
			"scudo_energetico":
				if _once("suono"):
					Audio.play("scudo_su")
				_robot["anim"] = "scudo"
				_robot["t"] = t
				_effects.append(["barriera", _robot["at"] + Vector2(46, -62), false, 1.0])
			"manovra_evasiva", "salto_temporale":
				if _once("suono"):
					Audio.play("schivata")
				_robot["anim"] = "evasione"
				_robot["t"] = t
				_robot["ghost"] = true
				_robot["at"] += Vector2(-26.0 * sin(clampf(t / 0.6, 0.0, 1.0) * PI * 0.5), 0)
	if hit >= 0.0 and dealt > 0 and t >= hit:
		_land_hit("robot_colpisce", chest, t - hit, dealt, true, command)
		if t < HALF - 0.12 and duel.last_intent != "guardia":
			_boss["anim"] = "colpito"
			_boss["t"] = t - hit
			_boss["at"] += Vector2(roundf(12.0 * exp(-(t - hit) * 4.0)), 0)
		if t - hit < 0.09:
			_boss["tint"] = Color(6, 6, 6)


## Il Maglio Perforante: il pugno parte, colpisce e torna al braccio.
func _rocket_punch(t: float, target: Vector2) -> float:
	const LAUNCH := 0.26
	const HIT := 0.52
	const BACK := 0.66
	const HOME := 1.12
	_robot["anim"] = "maglio"
	_robot["t"] = minf(t, 0.2) if t < LAUNCH else 1.0
	var from: Vector2 = _robot["at"] + point(robot_kind(), "maglio", "pugno", Vector2(26, -84)) + Vector2(12, 0)
	if t >= HOME:
		_robot["anim"] = "idle"
		_robot["t"] = -1.0
	elif t >= LAUNCH:
		var p := target
		if t < HIT:
			p = from.lerp(target, pow((t - LAUNCH) / (HIT - LAUNCH), 1.5))
			if _once("razzo"):
				Audio.play("pugno_razzo")
				_burst(from, 10, Vector2(-120, -10), Color("#ffd25a"))
				_shake = maxf(_shake, 2.0)
		elif t >= BACK:
			var k := (t - BACK) / (HOME - BACK)
			p = target.lerp(from, k * k * (3.0 - 2.0 * k)) + Vector2(0, -26.0 * sin(k * PI))
		_effects.append(["pugno", p, t < HIT, int(t * 26.0) % 3])
		if t < HIT:
			_effects.append(["fiamma", p + Vector2(-22, 0), t])
	return HIT


## Il colpo del Boss sul Robot. t = secondi da quando tocca a lui.
func _direct_boss_blow(t: float) -> void:
	var taken: int = duel.last_result.get("taken", 0)
	var blocked := duel.last_right and not duel.auto
	var blow: String = { "carica": "carica", "devastante": "carica", "accumulo": "" }.get(duel.last_intent, "raffica")
	var chest: Vector2 = robot_spot() + Vector2(12, -76)
	if duel.last_intent == "accumulo":
		if _once("ricarica"):
			Audio.play("carica", 0.0, 0.7)
		_boss["anim"] = "accumulo"
		_effects.append(["alone", boss_center(), 90.0 + 60.0 * t, Color(1.0, 0.5, 0.15, 0.5)])
		_embers(_boss["at"], 0.6)
		return
	if blow == "" or (taken == 0 and not blocked):
		return     # fermato prima di colpire
	var hit := 0.42
	if _once("boss_parte"):
		Audio.play("ruggito_%d" % _roar(), -5.0, 1.12)
		if blow == "carica":
			for i in 2:
				Audio.play("passo_gigante", 0.0, 1.0, 0.16 + i * 0.13)
	if blow == "carica":
		var reach := maxf(boss_spot().x - robot_spot().x - float(measure(_boss["kind"], "slancio", 60)) - 22.0, 20.0)
		_boss["anim"] = "carica_carica" if t < 0.16 else "carica"
		_boss["t"] = 1.0 if t < 0.16 else t - 0.16
		var k := clampf((t - 0.14) / 0.28, 0.0, 1.0)
		var back := clampf((t - 0.72) / 0.45, 0.0, 1.0)
		_boss["at"] += Vector2(-reach * k * k * (1.0 - back * back * (3.0 - 2.0 * back)), 0)
		if t > 1.05:
			_boss["anim"] = "idle"
			_boss["t"] = -1.0
	else:
		_boss["anim"] = "raffica"
		_boss["t"] = t
		var mouth: Vector2 = _boss["at"] + point(_boss["kind"], "raffica", "bocca",
			point(_boss["kind"], "raffica", "petto", Vector2(-40, -100)))
		if t > 0.12 and t < 0.75:
			_effects.append(["alone", mouth, 26.0 + 8.0 * sin(_clock * 30.0), Color(1.0, 0.6, 0.2, 0.9)])
		for i in 4:
			var f := (t - 0.14 - i * 0.13) / 0.28
			if f > 0.0 and _once("plasma%d" % i):
				Audio.play("laser_nemico", 3.0, 0.7)
			if f > 0.0 and f < 1.0:
				_effects.append(["plasma", mouth.lerp(chest + Vector2(0, i * 9 - 14), f), int(_clock * 18.0 + i) % 4])
			elif f >= 1.0 and f < 1.7 and not (blocked and duel.stance == "evasione"):
				_effects.append(["scoppio", chest + Vector2(6, i * 9 - 14), (f - 1.0) / 0.7])
	# la risposta del Robot
	if blocked:
		var dodging: bool = BossDuel.INTENTS[duel.last_intent]["answer"] == "evasione"
		if dodging:
			_robot["anim"] = "evasione" if t < 0.95 else "idle"
			_robot["t"] = t if t < 0.95 else -1.0
			_robot["ghost"] = true
			_robot["at"] += Vector2(roundf(-34.0 * sin(clampf(t / 0.95, 0.0, 1.0) * PI)), 0)
		else:
			_robot["anim"] = "scudo" if t < 1.1 else "idle"
			_robot["t"] = t
			_effects.append(["barriera", _robot["at"] + Vector2(46, -62), false, clampf(1.6 - t, 0.0, 1.0)])
		if t >= hit - 0.1 and _once("difesa"):
			Audio.play("schivata" if dodging else "parata")
		if t >= hit:
			_label("SCHIVATO" if dodging else "PARATO", robot_spot() + Vector2(0, -156), Color("#8fe3ff"), t - hit)
	if t >= hit and taken > 0:
		_land_hit("boss_colpisce", chest, t - hit, taken, false, blow if duel.last_intent != "devastante" else "devastante")
		if not blocked:
			if t < 1.05:
				_robot["anim"] = "colpito"
				_robot["t"] = t - hit
				_robot["at"] += Vector2(roundf(-14.0 * exp(-(t - hit) * 4.0)), 0)
			if t - hit < 0.09:
				_robot["tint"] = Color(6, 6, 6)


## Scontro finito: l'ultimo colpo, poi crolla il Boss (o il Robot).
func _direct_ending(t: float) -> void:
	var won: bool = duel.cm.boss.get("hp", 1) <= 0
	if won:
		_direct_robot_blow(minf(t, HALF - 0.13))
		if t < HALF - 0.13:
			return
		var k := t - HALF + 0.13
		if _once("crollo"):
			Audio.play("morte_mostro", 0.0, 1.0 if _roar() != 3 else 0.85)
		_boss["anim"] = "sconfitto"
		_boss["t"] = k
		_boss["tint"] = Color.WHITE.lerp(Color(0.32, 0.22, 0.30), clampf(k / 1.2, 0.0, 1.0))
		_boss["alpha"] = clampf(2.6 - k * 1.2, 0.0, 1.0)
		_robot["anim"] = "vittoria" if k > 0.7 else "idle"
		_robot["t"] = k - 0.7 if k > 0.7 else -1.0
		_effects = _effects.filter(func(e): return e[0] == "impatto")
		for i in 9:
			var f := (k - i * 0.17) / 0.75
			if f > 0.0:
				if _once("botto%d" % i):
					Audio.play("esplosione", 2.0, 0.85)
					_shake = maxf(_shake, 5.0)
					_burst(boss_center(), 8, Vector2(0, -90), Color("#ffb040"))
				if f < 1.0:
					_effects.append(["esplosione", boss_center() + Vector2([0, -26, 24, -8, 30, -34, 12, -18, 4][i], [10, -16, 30, -36, -20, 32, 0, 14, -14][i]), f])
	else:
		_direct_robot_blow(minf(t, HALF - 0.01))
		if t >= HALF:
			_direct_boss_blow(t - HALF)
			if t > HALF + 0.75:
				if _once("robot_ko"):
					Audio.play("demolisci")
				_robot["anim"] = "ko"
				_robot["t"] = t - HALF - 0.75
				_robot["tint"] = Color(0.8, 0.72, 0.78)
				_effects.append(["fumo", robot_spot() + Vector2(-8, -80 - fposmod(_clock * 22.0, 30.0)), fposmod(_clock * 0.9, 1.0)])


# --- Colpi, scintille, scritte ---

func _once(id: String) -> bool:
	if _events.has(id):
		return false
	_events[id] = true
	return true


func _land_hit(id: String, at: Vector2, age: float, amount: int, on_boss: bool, how: String) -> void:
	var big := how in ["colpo_finale", "arma_a_chiamata", "devastante"]
	if _once(id):
		_shake = maxf(_shake, 9.0 if big else 5.0)
		_flash = 0.8 if big else 0.25
		Audio.play("colpo_finale" if how == "colpo_finale" else "esplosione_grande" if big else "pugno")
		_burst(at, 26 if big else 14, Vector2(70 if on_boss else -70, -60), Color("#ffd86a"))
	if age < 0.42:
		_effects.append(["impatto", at, age / 0.42])
	if big and age < 0.9:
		for i in 3:
			var f := (age - i * 0.14) / 0.6
			if f > 0.0 and f < 1.0:
				_effects.append(["esplosione", at + Vector2([0, 22, -18][i], [0, -26, 24][i]), f])
	var critical: bool = on_boss and (duel.aim >= BossDuel.AIM_CRITICAL or duel.last_result.get("critical", false))
	var base := boss_spot() if on_boss else robot_spot()
	_label(("CRITICO  " if critical else "") + "−%d" % amount, base + Vector2(0, -boss_height() - 10.0 if on_boss else -128.0),
		Color("#ffe26b") if on_boss else Color("#ff7a5a"), age)


func _label(text: String, at: Vector2, color: Color, age: float) -> void:
	texts.append([text, at + Vector2(0, -10.0 * minf(age, 1.0)), color, age])


## Braci che salgono da chi accumula energia.
func _embers(feet: Vector2, chance: float) -> void:
	if randf() < chance:
		_sparks.append([feet + Vector2(randf_range(-46, 46), randf_range(-20, 0)), Vector2(randf_range(-8, 8), randf_range(-190, -120)),
			randf_range(0.5, 0.9), Color("#ff9a3a")])


func _beam(key: String, from: Vector2, to: Vector2, t: float) -> void:
	_effects.append(["raggio", key, from, to, t])


# --- Disegno ---

func _origin() -> Vector2:
	return Vector2(roundf((view.size.x - BACK_SIZE.x) / 2.0), view.size.y - BACK_SIZE.y)


func _background(name: String) -> Texture2D:
	return PixelArt.texture(CombatArt.phase("boss").get("sfondo", {}).get(name, ""))


func _draw_back() -> void:
	if duel == null:
		return
	var o := _origin()
	var drift := { "nuvole_a": roundf(sin(_clock * 0.021) * 40.0), "nuvole_b": roundf(sin(_clock * 0.034 + 1.0) * 26.0) }
	for name in ["cielo", "sole", "nuvole_a", "nuvole_b", "monti", "citta_lontana", "citta", "strada"]:
		var tex := _background(name)
		if tex != null:
			_back.draw_texture(tex, o + Vector2(drift.get(name, 0.0), 0))
	if _dark > 0.01:
		_back.draw_rect(Rect2(-20, -20, view.size.x + 40, view.size.y + 40), Color(0.05, 0.03, 0.12, _dark))
		_speed_lines()


## Linee di velocità verso il Boss, come nei cartoni: solo nel Colpo Finale.
func _speed_lines() -> void:
	var step := int(_clock * 18.0)
	for i in 26:
		var h := fposmod(sin(i * 91.7 + step * 13.1) * 4375.5, 1.0)
		var y := h * view.size.y
		var x := fposmod(sin(i * 37.3 + step * 7.7) * 9871.3, 1.0) * view.size.x
		_back.draw_rect(Rect2(roundf(x), roundf(y), 40 + 90 * h, 1), Color(1.0, 0.86, 0.6, 0.35 * _dark))


func _draw_glow() -> void:
	if duel == null:
		return
	var o := _origin()
	_radial_at(_glow, o + Vector2(600, 194), 190.0 + 6.0 * sin(_clock * 0.8), Color(1.0, 0.42, 0.18, 0.30 * (1.0 - _dark)))
	var lights := _background("luci")
	if lights != null:
		_glow.draw_texture(lights, o, Color(1, 1, 1, (0.22 + 0.06 * sin(_clock * 1.7)) * (1.0 - _dark)))


func _draw_shadows() -> void:
	if duel == null or _boss.is_empty():
		return
	var wide := float(measure(_boss["kind"], "ombra", 52))
	_shadow(_boss["at"], wide * 0.9 + 8.0 if wide > 0.0 else 34.0)     # chi vola ha un'ombra piccola
	_shadow(_robot["at"], 40.0)


## Dove sta la barriera del Boss: davanti al corpo, appoggiata a terra.
func _boss_front() -> Vector2:
	return Vector2(boss_target().x - 34.0, minf(boss_center().y, ground() - 62.0))


func _draw_beast() -> void:
	if duel == null or _boss.is_empty():
		return
	var tint: Color = _boss["tint"]
	tint.a = _boss["alpha"]
	var bt: float = _boss["t"] if _boss["t"] >= 0.0 else _age("boss", _boss["anim"])
	if _boss["t"] >= 0.0:
		_seen.erase("boss")
	if tint.a > 0.0:
		_paint(_beast, _boss["kind"], _frame(_boss["kind"], _boss["anim"], bt), _boss["at"], tint)


func _draw_robot() -> void:
	if duel == null or _robot.is_empty():
		return
	var rt: float = _robot["t"] if _robot["t"] >= 0.0 else _age("robot", _robot["anim"])
	if _robot["t"] >= 0.0:
		_seen.erase("robot")
	var frame := _frame(robot_kind(), _robot["anim"], rt, _robot["hold"])
	if _robot["ghost"]:
		for i in 2:
			_paint(_fighters, robot_kind(), frame, _robot["at"] + Vector2(12 + i * 13, 0), Color(0.45, 0.8, 1.0, 0.34 - i * 0.14))
	_paint(_fighters, robot_kind(), frame, _robot["at"], _robot["tint"])


## L'ombra si allunga verso chi guarda: il sole è alle spalle.
func _shadow(feet: Vector2, half: float) -> void:
	for i in 7:
		var w := half * (1.0 - absf(i - 2.0) / 7.0) + i * 2.0
		_ground.draw_rect(Rect2(roundf(feet.x - w), feet.y - 3 + i, roundf(w * 2.0), 1), Color(0.05, 0.02, 0.09, 0.62 - i * 0.05))


func _strip(node: Node2D, key: String, frame: int, center: Vector2, tint := Color.WHITE, flip := false) -> void:
	_draw_strip(node, CombatArt.info("boss", "effetti").get(key, {}), frame, center, tint, flip)


func _draw_front() -> void:
	if duel == null:
		return
	for e in _effects:
		match e[0]:
			"raggio":
				_draw_beam(e[1], e[2], e[3], e[4])
			"raggio_dal_cielo":
				_draw_sky_beam(e[1], e[2])
			"pugno":
				_strip(_front, robot_kind().replace("robot", "pugno"), e[3], e[1] + Vector2(6, 0))
			"fiamma":
				_strip(_front, "plasma", int(_clock * 20.0) % 4, e[1] + Vector2(-10, 0), Color.WHITE, false)
			"plasma":
				_strip(_front, "plasma", e[2], e[1])
			"impatto":
				_strip(_front, "impatto", int(e[2] * 7.0), e[1])
			"scoppio":
				_strip(_front, "fumo", int(e[2] * 8.0), e[1])
			"fumo":
				_strip(_front, "fumo", int(e[2] * 8.0), e[1])
			"esplosione":
				_strip(_front, "esplosione_grande", int(e[2] * 12.0), e[1])
			"barriera":
				_strip(_front, "barriera", int(_clock * 9.0) % 6, e[1], Color(1, 1, 1, e[3]), e[2])
	_draw_sparks(_front)
	var near := _background("primo_piano")
	if near != null:
		_front.draw_texture(near, _origin())


func _draw_beam(key: String, from: Vector2, to: Vector2, t: float) -> void:
	var i := CombatArt.info("boss", "effetti").get(key, {}) as Dictionary
	var tex := PixelArt.texture(i.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(i["size"])
	var frame := int(t * 22.0) % int(i["frames"])
	var reach := minf(from.distance_to(to), (t - 0.12) * 2600.0)
	_front.draw_set_transform(from.round(), from.angle_to_point(to))
	var x := 0.0
	while x < reach:
		var w := minf(cell.x, reach - x)
		_front.draw_texture_rect_region(tex, Rect2(x, -cell.y / 2.0, w, cell.y), Rect2(frame * cell.x, 0, w, cell.y))
		x += cell.x
	_front.draw_set_transform(Vector2.ZERO)
	_front.draw_circle(from.round(), cell.y * 0.42, Color("#ffe07a"))
	_front.draw_circle(from.round(), cell.y * 0.30, Color("#ffffff"))


## L'arma a chiamata: un raggio che scende dall'orbita.
func _draw_sky_beam(to: Vector2, t: float) -> void:
	var i := CombatArt.info("boss", "effetti").get("raggio_finale", {}) as Dictionary
	var tex := PixelArt.texture(i.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(i["size"])
	var frame := int(t * 22.0) % int(i["frames"])
	_front.draw_set_transform(Vector2(to.x, to.y + 30), -PI / 2.0, Vector2(1.0, 0.7))
	var x := 0.0
	while x < to.y + 60:
		_front.draw_texture_rect_region(tex, Rect2(x, -cell.y / 2.0, cell.x, cell.y), Rect2(frame * cell.x, 0, cell.x, cell.y))
		x += cell.x
	_front.draw_set_transform(Vector2.ZERO)


func _draw_light() -> void:
	if duel == null:
		return
	for e in _effects:
		match e[0]:
			"alone":
				_radial_at(_light, e[1], e[2], e[3])
			"raggio":
				var wide := 90.0 if e[1] == "raggio_finale" else 46.0
				_radial_at(_light, e[2], wide, Color(1.0, 0.6, 0.25, 0.7))
				_radial_at(_light, e[3], wide * 1.5, Color(1.0, 0.45, 0.2, 0.6))
			"raggio_dal_cielo":
				_radial_at(_light, e[1], 130.0, Color(1.0, 0.45, 0.2, 0.6))
			"esplosione":
				_radial_at(_light, e[1], 90.0 * (1.0 - e[2]), Color(1.0, 0.5, 0.2, 0.5))
			"impatto":
				_radial_at(_light, e[1], 70.0 * (1.0 - e[2]), Color(1.0, 0.8, 0.4, 0.7))
			"fiamma", "plasma":
				_radial_at(_light, e[1], 26.0, Color(1.0, 0.5, 0.2, 0.5))
	if _flash > 0.0:
		_light.draw_rect(Rect2(-20, -20, view.size.x + 40, view.size.y + 40), Color(1.0, 0.95, 0.85, _flash * _flash * 0.8))
