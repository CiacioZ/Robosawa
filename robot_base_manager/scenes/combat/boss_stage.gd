# boss_stage.gd - La scena dello scontro col Boss in pixel art (2026-12-26, nuova grafica)
# Lottatori animati (sezione "boss" di art.json) ed effetti seguono le fasi di BossDuel; non decide
# niente. Il disegno sulla griglia dei pixel sta in PixelStage, lo sfondo e l'aria in Landscape.
class_name BossStage
extends PixelStage

## Altezza della scena in pixel d'arte, e quanto stanno in basso i piedi
const PIXEL_HEIGHT := 200.0
const FEET := 34.0
const FEET_BEYOND := 24.0
const SEPARATION := 0.225          # distanza dal centro, in frazioni della larghezza
const GIANT_STEP := 10.0           # un Colosso è un passo più vicino a chi guarda: mani e ginocchia arrivano al bordo
const BACK_SIZE := Landscape.SIZE
## Lo scambio: prima colpisce il Robot, poi il Boss (secondi di stage_time)
const HALF := BossDuel.AFTER_SECONDS / 2.0
## Quando arrivano i colpi: da qui calano le barre degli HP
const ROBOT_HITS := 0.5
const BOSS_HITS := HALF + 0.42
## Fine dello scontro: ultimo colpo, crollo ed esplosioni prima del resoconto
const ENDING_SECONDS := 3.4

const CHARGES := { "maglio_perforante": "maglio_carica", "aggancio_magnetico": "scudo",
	"attacco_combinato": "raggio_carica", "arma_a_chiamata": "finale", "scudo_energetico": "scudo",
	"manovra_evasiva": "evasione", "salto_temporale": "evasione", "colpo_finale": "finale",
	"salva_missili": "raggio_carica", "lama_stellare": "maglio_carica", "raffredda": "scudo",
	"arpione": "maglio_carica", "lanciafiamme": "raggio_carica", "trivella": "maglio_carica", "raggio_gelante": "raggio_carica" }
## Quando una posizione (in piedi, a terra, piegato) non ha un'animazione sua, la più vicina
const TWINS := { "raffica": "carica", "raffica_carica": "carica_carica", "accumulo": "carica_carica", "guardia": "idle",
	"pestone": "carica", "pestone_carica": "carica_carica", "sconfitto": "colpito" }
## Quanto dura il gesto con cui il Robot si difende
const ACT_SECONDS := 0.45

var duel: BossDuel
var texts := []                    # scritte dei danni, disegnate dal pannello: [testo, punto, colore, età]
var _back: Node2D
var _glow: Node2D
var _air: Node2D                   # la navicella di supporto, dietro ai lottatori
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
var assault := AssaultScene.new(self)      # l'assalto finale: trasformazione, macchina, corazza
var kin := FamilyScene.new(self)           # Volanti, Covata e Colossi
var _aimed := Vector2.ZERO                 # dove è diretto il colpo del Robot
var forged := ForgedArms.new(self)         # le armi dell'Armeria
var land := Landscape.new(self)            # il paesaggio della regione in cui si combatte
var _landed := false


static func available() -> bool:
	return CombatArt.available("boss") and CombatArt.phase("boss").has("lottatori")


func _init() -> void:
	super()
	_back = _layer(_draw_back)
	_glow = _layer(_draw_glow, true)
	_air = _layer(_draw_support)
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
	if not _landed:
		_landed = true
		land.go(Landscape.BEYOND if duel.cm.beyond else String(duel.cm.encounter.get("place", Landscape.HOME)))
		_beast.modulate = land.tint()
		_fighters.modulate = land.tint()
	if duel.stage != _last_stage or duel.exchange != _last_exchange:
		_last_stage = duel.stage
		_last_exchange = duel.exchange
		_events.clear()
		_cue_stage()
	_calm_down(delta)
	kin.watch()
	_direct()
	var offset := _shake_offset()
	_back.position = (offset * 0.4).round()
	_glow.position = _back.position
	_fighters.position = offset
	_ground.position = offset
	_beast.position = offset
	_light.position = offset
	_air.position = _back.position
	_watch_support()
	_front.position = (offset * 1.6).round()
	_dress()
	for node in [_back, _glow, _air, _ground, _beast, _fighters, _front, _light]:
		node.queue_redraw()
	queue_redraw()


## Un punto della scena (pixel d'arte) in punti dello schermo.
func to_screen(p: Vector2) -> Vector2:
	return (p + _fighters.position) * _px


# --- La navicella di supporto ---

const FETCH := 0.45                # quando sgancia il carico
const FALL := 0.4                  # quanto ci mette ad arrivare al Robot
const LOAD_COLORS := { "refrigerante": Color("#7fe8ff"), "piastre": Color("#9af07a"), "caricatore": Color("#ffd060"), "arma": Color("#ffe9a0") }
var _called := ""                  # l'ultimo carico chiamato
var _called_at := -9.0
var _seen_call := -9.0


## Un carico appena chiamato: da qui la navicella si muove col tempo della scena.
func _watch_support() -> void:
	if duel.called_at == _seen_call or duel.called_at < 0.0:
		return
	_seen_call = duel.called_at
	_called = duel.called
	_called_at = _clock
	_events.erase("carico")


## Sta in alto a sinistra, dietro al Robot; quando porta un carico gli passa sopra e torna indietro.
func support_spot() -> Vector2:
	var home := Vector2(maxf(robot_spot().x - 118.0, 18.0), 44.0) + Vector2(sin(_clock * 0.7) * 5.0, sin(_clock * 1.6) * 3.0)
	var t := _clock - _called_at
	var over := robot_spot() + Vector2(-14, -ground() + 24.0)
	var there := smoothstep(0.0, FETCH, t) * (1.0 - smoothstep(FETCH + 0.35, FETCH + 1.2, t))
	return home.lerp(over, there)


func _draw_support() -> void:
	if duel == null or duel.cm.support.is_empty() or duel.cm.support["hp"] <= 0:
		return
	var info := CombatArt.info("boss", "supporto")
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	_air.draw_texture_rect_region(tex, Rect2((support_spot() - PixelArt.vec(info["anchor"])).round(), cell),
		Rect2(cell.x * (int(_clock * 9.0) % 4), 0, cell.x, cell.y))


## Il carico che cade verso il Robot, e che effetto fa quando arriva.
func _draw_cargo() -> void:
	var t := _clock - _called_at - FETCH
	if _called == "" or t < 0.0 or t > FALL + 1.0:
		return
	var from := robot_spot() + Vector2(-10, -ground() + 46.0)
	var to := robot_spot() + Vector2(4, -84)
	var color: Color = LOAD_COLORS[_called]
	if t < FALL:
		var k := t / FALL
		var tex := CombatLook.icon("arma_a_chiamata" if _called == "arma" else _called)
		if tex != null:
			_front.draw_texture_rect(tex, Rect2((from.lerp(to, k * k) - Vector2(12, 12)).round(), Vector2(24, 24)), false)
		return
	if _once("carico"):
		if _called == "piastre":
			Audio.play("ripara")
		else:
			Audio.play("mira_ok")
		_flash = maxf(_flash, 0.2)
		_burst(to, 26, Vector2(0, -50), color)
	var k := (t - FALL) / 1.0
	for n in 2:
		_front.draw_arc(to, 16.0 + (50.0 + n * 18.0) * k, 0, TAU, 40, Color(color, (1.0 - k) * (0.9 - n * 0.4)), 3.0 - n)
	_label({ "refrigerante": "CALORE A ZERO", "piastre": "PIASTRE NUOVE", "caricatore": "ARMI PRONTE", "arma": "ARMA A CHIAMATA!" }[_called],
		robot_spot() + Vector2(0, -132), color, t - FALL, 24)


# --- Lottatori ---

static func info(kind: String) -> Dictionary:
	return CombatArt.phase("boss").get("lottatori", {}).get(kind, {})


## Il Robot che combatte: ogni tipo ha il suo, lo stesso che si completa nell'Aggancio.
static func robot_kind() -> String:
	var kind: String = { GameData.RobotArchetype.SQUADRA_COMBINATA: "robot_squadra",
		GameData.RobotArchetype.MODULARE_MAGNETICO: "robot_modulare" }.get(GameState.robot_archetype, "robot")
	return kind if CombatArt.phase("boss").get("lottatori", {}).has(kind) else "robot"


## Il disegno del Boss: lo decide EnemyManager.species a inizio scontro. La seconda forma
## dell'Imperatore ne ha due, con la corazza chiusa e aperta.
func boss_kind() -> String:
	var encounter: Dictionary = duel.cm.encounter
	var kind: String = encounter["species"][0] if encounter.has("species") else EnemyManager.species(encounter)[0]
	if kind == EnemyData.SECOND_SPECIES[0] and assault.armour_open():
		kind += "a"
	return kind if CombatArt.phase("boss").get("lottatori", {}).has(kind) else "invasori"


## Le misure di un lottatore, in pixel d'arte dai piedi (altezza, centro, dove lo si colpisce…).
static func measure(kind: String, key: String, fallback: Variant) -> Variant:
	return info(kind).get("misure", {}).get(key, fallback)


## Le misure del Boss com'è messo adesso: un Volante a terra e un Colosso piegato ne hanno altre.
func of_boss(key: String, fallback: Variant) -> Variant:
	var own: Dictionary = info(boss_kind()).get("misure" + kin.stance, {})
	return own[key] if own.has(key) else measure(boss_kind(), key, fallback)


## Il punto del Boss dove arrivano i colpi.
func boss_target() -> Vector2:
	return boss_spot() + PixelArt.vec(of_boss("bersaglio", null), Vector2(-14, -78))


## Il centro del corpo del Boss.
func boss_center() -> Vector2:
	return boss_spot() + PixelArt.vec(of_boss("centro", null), Vector2(0, -70))


## Dove sta una parte del mostro (DuelData.parts_of), per colpirla e per segnarla.
func part_spot(id: String) -> Vector2:
	var kind := boss_kind()
	if id == DuelData.LITTLE_ONES:
		return kin.pups_center()
	if id == "nido":
		return kin.nest_spot() + Vector2(0, -26)
	if DuelData.SPOTS.has(kind):
		return boss_spot() + DuelData.SPOTS[kind][id]
	# I mostri più nuovi dicono da soli dove hanno le parti (art.json, "parti")
	var own: Dictionary = info(kind).get("parti", {}).get(kin.stance, {})
	if own.has(id):
		return boss_spot() + PixelArt.vec(own[id])
	var middle := PixelArt.vec(of_boss("centro", null), Vector2(0, -70))
	match DuelData.like(id, duel.ways.family):
		"testa":
			return boss_spot() + point(kind, "idle", "bocca", Vector2(-4, -boss_height() * 0.84)) + Vector2(6, -6)
		"braccia":
			var hit := PixelArt.vec(of_boss("bersaglio", null), Vector2(-24, -70))
			return boss_spot() + Vector2(hit.x - 20.0, middle.y * 0.78)
		"gambe":
			return boss_spot() + Vector2(middle.x + 14.0, DuelData.LOW_PART.get(kind, -15.0))
	return boss_spot() + middle + Vector2(8, 0)


func boss_height() -> float:
	return float(of_boss("alto", 140))


## La livrea: il primo incontro ha i colori del disegno, gli altri li sostituiscono.
func _dress() -> void:
	# Un Generale ha la sua divisa, cremisi e oro, qualunque mostro sia
	var general: bool = duel.cm.encounter.get("general", false)
	var coat := int(duel.cm.encounter.get("coat", 0))
	var key := "%s/%s" % [boss_kind(), "generale" if general else str(coat)]
	if key == _coat_key:
		return
	_coat_key = key
	var coats: Array = info(boss_kind()).get("tinte", [])
	dress(_beast, info(boss_kind()).get("generale", {}) if general else coats[coat - 1] if coat > 0 and coat <= coats.size() else {})


## Dove poggiano i piedi: un po' più in basso di là dal varco, dove l'Imperatore è più alto degli altri.
func ground() -> float:
	return view.size.y - (FEET_BEYOND if duel != null and (duel.cm.beyond or duel.cm.is_second_form()) else FEET)


func robot_spot() -> Vector2:
	return Vector2(roundf(view.size.x * 0.5 - _distance()), ground())


func boss_spot() -> Vector2:
	return Vector2(roundf(view.size.x * 0.5 + _distance()), ground() + (GIANT_STEP if _giant() else 0.0))


## Un Colosso occupa mezza scena: su uno schermo largo i due restano più vicini.
func _distance() -> float:
	return clampf(view.size.x * SEPARATION, 110.0, 132.0 if _giant() else 220.0)


func _giant() -> bool:
	return duel != null and duel.ways.family == "colossi"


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


## Il nome dell'animazione per com'è messo il mostro: «carica» di un Colosso piegato è «carica_1».
func styled(kind: String, anim: String, stance: String) -> String:
	var anims: Dictionary = info(kind).get("anims", {})
	for name: String in [anim, TWINS.get(anim, "idle"), "idle"]:
		if stance != "" and anims.has(name + stance):
			return name + stance
		if stance == "" and anims.has(name) or name in ["si_piega", "crolla", "sconfitto"] and anims.has(name):
			return name
	return anim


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
	_robot = { "anim": "idle", "t": -1.0, "at": robot_spot(), "tint": Color.WHITE, "hold": -1, "ghost": false, "squash": 1.0 }
	_boss = { "kind": kind, "anim": "idle", "t": -1.0, "at": boss_spot(), "tint": Color.WHITE, "alpha": 1.0, "stance": kin.stance }
	_effects = []
	texts = []
	var dark := 0.0
	match duel.stage:
		BossDuel.Stage.DECIDE, BossDuel.Stage.CALIBRATE, BossDuel.Stage.FINISHER:
			_direct_waiting()
			if duel.stage == BossDuel.Stage.FINISHER:
				dark = 0.55
		BossDuel.Stage.STRIKE:
			_direct_robot_blow(duel.stage_time)
			_show_break(duel.stage_time - 0.55)
			if duel.command == "colpo_finale":
				dark = 0.6
		BossDuel.Stage.DEFEND:
			_direct_defense()
		BossDuel.Stage.TRANSFORM:
			assault.direct_transform(duel.stage_time)
			dark = 0.6 if duel.stage_time < AssaultScene.SLAM else 0.0
		BossDuel.Stage.MACHINE:
			assault.direct_machine(duel.stage_time)
			dark = 0.55 if duel.stage_time < AssaultScene.HITS else 0.25
		BossDuel.Stage.AFTER when not duel.auto and duel.returned > 0:
			assault.direct_return(duel.stage_time)
		BossDuel.Stage.AFTER when not duel.auto:
			_direct_pause(duel.stage_time)
		BossDuel.Stage.AFTER:
			_direct_robot_blow(duel.stage_time)
			if duel.stage_time >= HALF:
				_direct_boss_blow(duel.stage_time - HALF)
			if duel.command == "colpo_finale" and duel.stage_time < HALF:
				dark = 0.6
		BossDuel.Stage.OVER when not duel.auto and GameState.robot.hp <= 0:
			_direct_defeat(duel.stage_time)
		BossDuel.Stage.OVER:
			_direct_ending(duel.stage_time)
			if duel.command == "colpo_finale" and duel.stage_time < HALF:
				dark = 0.6
	assault.direct_status()
	kin.direct()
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
			if duel.test.kind != "ritmo":
				Audio.play("carica", -6.0, 1.2)
		BossDuel.Stage.DEFEND:
			Audio.play("ruggito_%d" % _roar(), -4.0, 1.1)
		BossDuel.Stage.AFTER:
			if not duel.auto and duel.staggered:
				Audio.play("ruggito_%d" % _roar(), -3.0, 0.7)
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
			_robot["anim"] = CHARGES.get(duel.command, "idle")
			if duel.command == "raffredda":
				_effects.append(["barriera", _robot["at"] + Vector2(46, -62), false, 0.35])
			if duel.covered != "" and not duel.intent_hidden():
				_effects.append(["barriera", part_spot(duel.covered) + Vector2(-16, 4), true, 0.55])
		BossDuel.Stage.CALIBRATE:
			_robot["anim"] = CHARGES.get(duel.command, "idle")
			_charge_glow(0.6 + 1.4 * duel.test.level if duel.test != null and duel.test.kind == "carica" else 1.0)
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
	if t < 0.25:      # poi il colpo resta diretto lì, anche se il mostro cade o si piega
		_aimed = boss_target() if duel.auto or not duel.needs_target() else part_spot(duel.target)
	var chest := _aimed
	var hit := -1.0        # quando arriva il colpo
	if not duel.auto and duel.covered != "" and duel.covered == duel.target and t < 0.9:
		_effects.append(["barriera", part_spot(duel.covered) + Vector2(-16, 4), true, 0.8])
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
					Audio.play("lama", 0.0, 0.8)
				if t > 0.16 and t < 1.15:
					_effects.append(["spadone", chest, clampf((t - 0.16) / 0.29, 0.0, 1.0), 1.0 - clampf((t - 0.95) / 0.2, 0.0, 1.0)])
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
			"salva_missili":
				_robot["anim"] = "raggio"
				_robot["t"] = minf(t, 0.2)
				hit = 0.58
				var shoulder: Vector2 = _robot["at"] + Vector2(-6, -104)
				for i in 5:
					var f := (t - 0.08 - i * 0.06) / 0.42
					if f > 0.0 and _once("missile%d" % i):
						Audio.play("scatto", -2.0, 1.1 + i * 0.06)
					if f > 0.0 and f < 1.0:
						_effects.append(["missile", shoulder, chest + Vector2((i - 2) * 7, (i % 3 - 1) * 9), f, i])
					elif f >= 1.0 and f < 2.2:
						_effects.append(["esplosione", chest + Vector2((i - 2) * 9, (i % 3 - 1) * 11), (f - 1.0) / 1.2])
			"lama_stellare":
				hit = 0.46
				var reach := maxf(boss_spot().x - robot_spot().x - 84.0, 20.0)
				var go := clampf((t - 0.08) / 0.3, 0.0, 1.0)
				var back := clampf((t - 0.78) / 0.42, 0.0, 1.0)
				_robot["anim"] = "maglio" if t < 0.9 else "idle"
				_robot["t"] = minf(t * 0.7, 0.2) if t < 0.9 else -1.0
				_robot["ghost"] = go > 0.0 and go < 1.0
				_robot["at"] += Vector2(roundf(reach * go * go * (1.0 - back * back * (3.0 - 2.0 * back))), 0)
				if t > 0.3 and _once("suono"):
					Audio.play("lama", 0.0, 1.1)
				if t > 0.34 and t < 0.86:
					_effects.append(["fendente", chest, (t - 0.34) / 0.52])
			"arpione", "lanciafiamme", "trivella", "raggio_gelante":
				hit = forged.direct(command, t, chest)
			"raffredda", "ripara", "colpo_annullato":
				_robot["anim"] = "scudo"
				_robot["t"] = t
				if _once("suono"):
					Audio.play("ripara" if command == "ripara" else "scudo_su")
				if command == "raffredda":
					_effects.append(["fumo", _robot["at"] + Vector2(-16, -96 - 24.0 * fposmod(t * 1.4, 1.0)), fposmod(t * 1.4, 1.0)])
					_effects.append(["fumo", _robot["at"] + Vector2(18, -92 - 24.0 * fposmod(t * 1.4 + 0.5, 1.0)), fposmod(t * 1.4 + 0.5, 1.0)])
					if duel.last_result.get("healed", 0) > 0 and t > 0.2:
						_label("+%d HP" % duel.last_result["healed"], robot_spot() + Vector2(0, -132), Color("#9af07a"), t - 0.2)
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
	if hit >= 0.0 and dealt == 0 and t >= hit and duel.culling():      # il colpo era per i piccoli
		if _once("robot_colpisce"):
			_shake = maxf(_shake, 5.0)
			Audio.play("esplosione")
			_burst(chest, 16, Vector2(60, -80), Color("#ffd86a"))
		if t - hit < 0.42:
			_effects.append(["impatto", chest, (t - hit) / 0.42])
	if hit >= 0.0 and dealt > 0 and t >= hit:
		_land_hit("robot_colpisce", chest, t - hit, dealt, true, command)
		if t < HALF - 0.12:
			_boss["anim"] = "colpito"
			_boss["t"] = t - hit
			_boss["at"] += Vector2(roundf(12.0 * exp(-(t - hit) * 4.0)), 0)
		if t - hit < 0.09:
			_boss["tint"] = Color(6, 6, 6)
		if duel.last_result.get("armoured", false):
			if _once("corazza"):
				Audio.play("parata", 0.0, 0.8)
				_burst(chest, 12, Vector2(-60, -50), Color("#c8d6e0"))
			_label("LA CORAZZA NE FERMA METÀ", chest + Vector2(-10, 40), Color("#c8d6e0"), t - hit - 0.1, 20)


## Una parte si è rotta: la scritta e gli scoppi sul punto.
func _show_break(t: float) -> void:
	if duel.broken_now == "" or t < 0.0:
		if t > 0.0 and duel.last_result.has("found"):
			_label(duel.last_result["found"], part_spot(duel.target) + Vector2(-20, 34), Color("#9af07a") if "!" in duel.last_result["found"] else Color("#b8c4d8"), t, 24)
		return
	var at := part_spot(duel.broken_now)
	if _once("rotta"):
		Audio.play("esplosione_grande", 0.0, 0.9)
		_shake = maxf(_shake, 10.0)
		_burst(at, 30, Vector2(40, -120), Color("#ffb040"))
	for i in 3:
		var f := (t - i * 0.12) / 0.6
		if f > 0.0 and f < 1.0:
			_effects.append(["esplosione", at + Vector2([0, 14, -12][i], [0, -12, 10][i]), f])
	_label("%s: DISTRUTTA!" % duel.part_name(duel.broken_now).to_upper(), at + Vector2(-20, 30), UiPalette.YELLOW, t, 26)


## Il mostro non attacca: è stordito, bloccato, o sta raccogliendo energia.
func _direct_pause(t: float) -> void:
	if duel.staggered:
		_boss["anim"] = "colpito"
		_boss["t"] = minf(t, 0.2)
		_boss["at"] += Vector2(roundf(sin(_clock * 9.0) * 2.0), 0)
		_label("STORDITO", boss_spot() + Vector2(0, -boss_height() - 10.0), Color("#8fe3ff"), t)
	elif duel.intent == "accumulo":
		if _once("ricarica"):
			Audio.play("carica", 0.0, 0.7)
		_boss["anim"] = "accumulo"
		_effects.append(["alone", boss_center(), 90.0 + 60.0 * t, Color(1.0, 0.5, 0.15, 0.5)])
		_embers(_boss["at"], 0.6)
		_label("RACCOGLIE ENERGIA…", boss_spot() + Vector2(0, -boss_height() - 10.0), Color("#ffb13b"), t)
	elif duel.last_result.get("grappled", false):
		_boss["anim"] = "guardia"
		_label("BLOCCATO", boss_spot() + Vector2(0, -boss_height() - 10.0), Color("#8fe3ff"), t)
	elif duel.stopped:
		_boss["anim"] = "guardia"
		_label("NON ATTACCA", boss_spot() + Vector2(0, -150.0), assault.color(), t)


## L'attacco del mostro, colpo per colpo: ogni tipo si vede arrivare in un modo diverso.
func _direct_defense() -> void:
	var d := duel.defense
	if d == null:
		return
	var now := d.time
	var shown := -1
	for i in d.blows.size():
		var b: Dictionary = d.blows[i]
		var k: float = 1.0 - (b["at"] - now) / d.lead      # 0 = si comincia a vedere, 1 = arriva
		var after: float = now - b["at"]
		if k > 0.0 and after < 0.3:
			if shown < 0:
				shown = i
			_show_blow(b, k, after, i)
		if b["result"] in ["bene", "perfetta"]:
			var age: float = now - b["pressed"]
			var perfect: bool = b["result"] == "perfetta"
			var parried: bool = b["kind"] == "D"
			if _once("evitato%d" % i):
				Audio.play("parata" if parried else "schivata", 0.0, 1.15 if perfect else 1.0)
				if perfect:
					_flash = maxf(_flash, 0.25)
					_burst(robot_spot() + Vector2(30, -70), 10, Vector2(60, -40), Color("#8fe3ff"))
			_label("PERFETTO!" if perfect else "BENE", robot_spot() + Vector2(-74, -84), Color("#8fe3ff") if perfect else Color("#c8f0a0"), age, 26)
	for hit in duel.blows_taken:
		var age: float = duel.stage_time - hit[2]
		if age < 1.2 and hit[1] <= 0:
			if _once("rimbalza%d" % hit[0]):
				Audio.play("scudo_colpo")
				_burst(robot_spot() + Vector2(60, -70), 12, Vector2(80, -30), assault.color())
			_label("RIMBALZA", robot_spot() + Vector2(0, -132), assault.color(), age, 24)
		elif age < 1.2:
			_land_hit("preso%d" % hit[0], robot_spot() + Vector2(12, -76), age, hit[1], false, "devastante" if duel.attack.get("big", false) else "carica")
			if hit[3]:
				_label("PEZZO SGANCIATO", robot_spot() + Vector2(-10, -104), Color("#8fe3ff"), age, 20)
			if age < 0.4:
				_robot["anim"] = "colpito"
				_robot["t"] = age
				_robot["at"] += Vector2(roundf(-14.0 * exp(-age * 5.0)), 0)
			if age < 0.09:
				_robot["tint"] = Color(6, 6, 6)
	# il gesto del Robot: para, si abbassa, salta o si sposta
	var since: float = now - d.last["at"]
	if since < ACT_SECONDS and _robot["anim"] != "colpito":
		var arc := sin(clampf(since / ACT_SECONDS, 0.0, 1.0) * PI)
		var act: String = d.last["act"]
		if d.swapped:
			act = { "su": "giu", "giu": "su" }.get(act, act)
		match act:
			"para":
				_robot["anim"] = "scudo"
				_robot["t"] = since + 0.1
				_effects.append(["barriera", _robot["at"] + Vector2(46, -62), false, arc])
			"giu":
				_robot["squash"] = 1.0 - 0.36 * arc
			"su":
				_robot["anim"] = "evasione"
				_robot["hold"] = 2
				_robot["at"] += Vector2(0, roundf(-62.0 * arc))
			"lato":
				_robot["anim"] = "evasione"
				_robot["t"] = since
				_robot["ghost"] = true
				_robot["at"] += Vector2(roundf(-46.0 * arc), 0)


func _show_blow(b: Dictionary, k: float, after: float, i: int) -> void:
	var robot := robot_spot()
	var mouth: Vector2 = boss_spot() + point(_boss["kind"], "raffica", "bocca", point(_boss["kind"], "raffica", "petto", Vector2(-40, -100)))
	var travel := clampf((k - 0.4) / 0.6, 0.0, 1.0)
	if duel.attack.get("dive", false):      # il Volante si butta giù addosso al Robot
		_boss["anim"] = "carica_carica" if k < 0.42 else "carica"
		_boss["t"] = -1.0 if k < 0.42 else (k - 0.42) * 0.5
		if k >= 0.42 and _once("colpo%d" % i):
			Audio.play("schivata", 2.0, 0.6)
		_boss["at"] += kin.dive(k, after)
		return
	if duel.ways.family == "colossi":
		_show_giant_blow(b, k, after, travel, i)
		return
	match b["kind"]:
		"D":      # un colpo dritto al petto: si para
			_boss["anim"] = "raffica_carica" if k < 0.4 else "raffica"
			_boss["t"] = -1.0 if k < 0.4 else k * 0.4
			if k < 0.4:
				_effects.append(["alone", mouth, 16.0 + 50.0 * k, Color(1.0, 0.6, 0.2, 0.9)])
			elif after < 0.0:
				if _once("colpo%d" % i):
					Audio.play("laser_nemico", 1.0, 0.7)
				_effects.append(["plasma", mouth.lerp(robot + Vector2(26, -76), travel), int(_clock * 18.0) % 4])
		"A":      # una lama d'aria all'altezza della testa: ci si abbassa
			_boss["anim"] = "raffica_carica" if k < 0.4 else "raffica"
			_boss["t"] = -1.0 if k < 0.4 else k * 0.4
			if k >= 0.4 and after < 0.22:
				if _once("colpo%d" % i):
					Audio.play("lama", -4.0, 1.4)
				var x := lerpf(boss_spot().x - 40.0, robot.x + 6.0, travel) - maxf(after, 0.0) * 700.0
				_effects.append(["falce", Vector2(x, robot.y - 112.0)])
			elif k < 0.4:
				_effects.append(["alone", boss_spot() + Vector2(-30, -112), 14.0 + 50.0 * k, Color(0.7, 0.9, 1.0, 0.8)])
		"B":      # un'onda che corre sul terreno: si salta
			_boss["anim"] = "carica_carica"
			_boss["at"] += Vector2(0, roundf(-10.0 * sin(clampf(k / 0.4, 0.0, 1.0) * PI)))
			if k >= 0.4 and after < 0.22:
				if _once("colpo%d" % i):
					Audio.play("passo_gigante", 1.0)
					_shake = maxf(_shake, 3.0)
				_effects.append(["onda_terra", Vector2(lerpf(boss_spot().x - 46.0, robot.x + 8.0, travel) - maxf(after, 0.0) * 500.0, ground())])
		"C":      # il mostro stesso si lancia addosso: ci si sposta
			var reach := maxf(boss_spot().x - robot.x - float(measure(_boss["kind"], "slancio", 60)) - 18.0, 20.0)
			_boss["anim"] = "carica_carica" if k < 0.55 else "carica"
			_boss["t"] = -1.0 if k < 0.55 else (k - 0.55) * 0.6
			if k >= 0.55 and _once("colpo%d" % i):
				Audio.play("passo_gigante", 1.0)
			var rush := clampf((k - 0.5) / 0.5, 0.0, 1.0)
			_boss["at"] += Vector2(roundf(-reach * rush * rush * (1.0 - clampf(after / 0.3, 0.0, 1.0))), 0)
			if k < 0.55:
				_boss["at"] += Vector2(roundf(10.0 * k), 0)


## Il colpo di un Colosso: alza il braccio (o la zampa) piano, e poi viene giù tutto insieme.
func _show_giant_blow(b: Dictionary, k: float, after: float, travel: float, i: int) -> void:
	var stomp: bool = b["kind"] == "B" and kin.stance == ""
	_boss["anim"] = ("pestone" if stomp else "carica") if k >= 0.72 else ("pestone_carica" if stomp else "carica_carica")
	_boss["t"] = -1.0 if k < 0.72 else (k - 0.72) * 0.9 + maxf(after, 0.0)
	var reach := maxf(boss_spot().x - robot_spot().x - float(of_boss("slancio", 150)) - 26.0, 0.0)
	var go := clampf((k - 0.6) / 0.4, 0.0, 1.0) * (1.0 - clampf((after - 0.12) / 0.3, 0.0, 1.0))
	_boss["at"] += Vector2(roundf(-reach * go * go), 0)
	if k >= 0.86 and _once("colpo%d" % i):
		Audio.play("demolisci", 0.0, 0.75)
		_shake = maxf(_shake, 9.0)
		for x in [-30, 0, 30]:
			_burst(robot_spot() + Vector2(52 + x, -4), 6, Vector2(0, -90), Color("#c8b494"))
	match b["kind"]:
		"A":
			if k >= 0.6 and after < 0.22:
				_effects.append(["falce", Vector2(lerpf(boss_spot().x - 70.0, robot_spot().x + 6.0, clampf((k - 0.6) / 0.4, 0.0, 1.0)) - maxf(after, 0.0) * 700.0, robot_spot().y - 112.0)])
		"B":
			if k >= 0.6 and after < 0.22:
				_effects.append(["onda_terra", Vector2(lerpf(boss_spot().x - 70.0, robot_spot().x + 8.0, clampf((k - 0.6) / 0.4, 0.0, 1.0)) - maxf(after, 0.0) * 500.0, ground())])
		"C":      # massi che piovono: bisogna spostarsi
			for n in 4:
				var f := clampf((k - 0.45 - n * 0.05) / 0.5, 0.0, 1.0)
				if f > 0.0 and after < 0.1:
					_effects.append(["masso", Vector2(robot_spot().x + [-26, 14, -4, 34][n], lerpf(-30.0, ground() - 8.0, f * f)), n])
		"D":
			if k < 0.6:
				_effects.append(["alone", boss_spot() + Vector2(-60, -96), 20.0 + 50.0 * k, Color(1.0, 0.6, 0.2, 0.7)])


## Il Robot è caduto: crolla e fuma.
func _direct_defeat(t: float) -> void:
	for hit in duel.blows_taken.slice(-1):
		_land_hit("ultimo", robot_spot() + Vector2(12, -76), t, hit[1], false, "devastante")
	if t < 0.5:
		_robot["anim"] = "colpito"
		_robot["t"] = t
		return
	if _once("robot_ko"):
		Audio.play("demolisci")
	_robot["anim"] = "ko"
	_robot["t"] = t - 0.5
	_robot["tint"] = Color(0.8, 0.72, 0.78)
	_effects.append(["fumo", robot_spot() + Vector2(-8, -80 - fposmod(_clock * 22.0, 30.0)), fposmod(_clock * 0.9, 1.0)])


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
	var blow: String = { "carica": "carica", "devastante": "carica", "accumulo": "" }.get(duel.last_intent, "raffica")
	var chest: Vector2 = robot_spot() + Vector2(12, -76)
	if duel.last_intent == "accumulo":
		if _once("ricarica"):
			Audio.play("carica", 0.0, 0.7)
		_boss["anim"] = "accumulo"
		_effects.append(["alone", boss_center(), 90.0 + 60.0 * t, Color(1.0, 0.5, 0.15, 0.5)])
		_embers(_boss["at"], 0.6)
		return
	if blow == "" or taken == 0:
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
			elif f >= 1.0 and f < 1.7:
				_effects.append(["scoppio", chest + Vector2(6, i * 9 - 14), (f - 1.0) / 0.7])
	if t >= hit and taken > 0:
		_land_hit("boss_colpisce", chest, t - hit, taken, false, blow if duel.last_intent != "devastante" else "devastante")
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


func _label(text: String, at: Vector2, color: Color, age: float, big := 34) -> void:
	if age < 0.0:
		return
	texts.append([text, at + Vector2(0, -10.0 * minf(age, 1.0)), color, age, big])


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


func _draw_back() -> void:
	if duel == null:
		return
	land.draw_back(_back)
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
	land.draw_lights(_glow, 1.0 - _dark)


func _draw_shadows() -> void:
	if duel == null or _boss.is_empty():
		return
	kin.draw_shadows()
	var wide := float(of_boss("ombra", 52))
	_shadow(Vector2(_boss["at"].x, ground()), wide * 0.9 + 8.0 if wide > 0.0 else 34.0)     # chi vola ha un'ombra piccola
	_shadow(Vector2(_robot["at"].x, ground()), 40.0)       # anche mentre salta
	if land.water().a > 0.0:
		if wide > 0.0:
			land.draw_ripples(_ground, Vector2(_boss["at"].x, ground()), wide)
		land.draw_ripples(_ground, Vector2(_robot["at"].x, ground()), 40.0)


func _draw_beast() -> void:
	if duel == null or _boss.is_empty():
		return
	var tint: Color = _boss["tint"]
	tint.a = _boss["alpha"]
	var bt: float = _boss["t"] if _boss["t"] >= 0.0 else _age("boss", _boss["anim"])
	if _boss["t"] >= 0.0:
		_seen.erase("boss")
	if tint.a > 0.0:
		_paint(_beast, _boss["kind"], _frame(_boss["kind"], styled(_boss["kind"], _boss["anim"], _boss["stance"]), bt), _boss["at"], tint)
	kin.draw_beasts(_beast)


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
	if _robot["squash"] < 1.0:      # si abbassa: il disegno si schiaccia sui piedi
		_fighters.draw_set_transform(_robot["at"], 0.0, Vector2(1.0 + (1.0 - _robot["squash"]) * 0.35, _robot["squash"]))
		_paint(_fighters, robot_kind(), frame, Vector2.ZERO, _robot["tint"])
		_fighters.draw_set_transform(Vector2.ZERO)
		return
	_paint(_fighters, robot_kind(), frame, _robot["at"], _robot["tint"])


## L'ombra si allunga verso chi guarda: il sole è alle spalle.
func _shadow(feet: Vector2, half: float) -> void:
	var color := land.shadow()
	for i in 7:
		var w := half * (1.0 - absf(i - 2.0) / 7.0) + i * 2.0
		_ground.draw_rect(Rect2(roundf(feet.x - w), feet.y - 3 + i, roundf(w * 2.0), 1), Color(color, color.a * (1.0 - i * 0.08)))


func _strip(node: Node2D, key: String, frame: int, center: Vector2, tint := Color.WHITE, flip := false) -> void:
	_draw_strip(node, CombatArt.info("boss", "effetti").get(key, {}), frame, center, tint, flip)


func _strip_scaled(node: Node2D, key: String, frame: int, center: Vector2, scaled: float) -> void:
	_strip_scaled_info(node, CombatArt.info("boss", "effetti").get(key, {}), frame, center, scaled)


func _draw_front() -> void:
	if duel == null:
		return
	_draw_water_line()
	for e in _effects:
		if forged.draw(_front, e):
			continue
		match e[0]:
			"raggio":
				_draw_beam(e[1], e[2], e[3], e[4])
			"spadone":
				_draw_sword(e[1], e[2], e[3])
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
			"missile":
				_draw_missile(e[1], e[2], e[3], e[4])
			"fendente":
				_draw_slash(e[1], e[2])
			"falce":
				for n in 4:
					_front.draw_arc(e[1] + Vector2(n * 9.0, 0), 15.0 - n * 2.0, PI * 0.62, PI * 1.38, 12, Color(Color("#dff6ff") if n == 0 else Color("#6ec8ff"), 1.0 - n * 0.24), 5.0 - n)
			"onda_terra":
				_draw_ground_wave(e[1])
			"masso":
				_draw_boulder(e[1], e[2])
			"barriera":
				_strip(_front, "barriera", int(_clock * 9.0) % 6, e[1], Color(1, 1, 1, e[3]), e[2])
	assault.draw_front(_front)
	_draw_cargo()
	_draw_sparks(_front)
	land.draw_front(_front)


## Nell'acqua bassa la schiuma passa davanti ai piedi (non a chi salta o vola).
func _draw_water_line() -> void:
	if land.water().a <= 0.0 or _boss.is_empty():
		return
	var wide := float(of_boss("ombra", 52))
	if wide > 0.0 and _boss["alpha"] > 0.3:
		land.draw_foam(_front, Vector2(_boss["at"].x, ground()), wide * 0.8)
	if _robot["at"].y > ground() - 5.0:
		land.draw_foam(_front, _robot["at"], 32.0)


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
	_front.draw_circle(from.round(), cell.y * 0.42, Color("#ffe07a") if key != "raggio_gelo" else Color("#94dcff"))
	_front.draw_circle(from.round(), cell.y * 0.30, Color("#ffffff"))


## Un missile della Salva: parte dalle spalle, sale e piomba sul punto.
func _draw_missile(from: Vector2, to: Vector2, k: float, i: int) -> void:
	var up := from + Vector2(-20.0 + i * 16.0, -60.0 - i * 9.0)
	var down := to + Vector2(-46.0, -74.0 + i * 8.0)
	var at := func(f: float) -> Vector2: return from.bezier_interpolate(up, down, to, clampf(f, 0.0, 1.0))
	for n in range(9, 0, -1):
		var p: Vector2 = at.call(k - n * 0.035)
		_front.draw_rect(Rect2((p - Vector2.ONE * (1.0 + n * 0.2)).round(), Vector2.ONE * roundf(2.0 + n * 0.4)), Color("#ffb040") if n < 3 else Color(0.75, 0.72, 0.8, 0.5 - n * 0.045))
	var info := CombatArt.info("sortie", "effetti").get("missile", {}) as Dictionary
	var tex := PixelArt.texture(info.get("image", ""))
	if tex != null:
		var here: Vector2 = at.call(k)
		_front.draw_set_transform(here.round(), (here - at.call(k - 0.03)).angle() + PI / 2.0, Vector2(0.75, 0.75))
		_front.draw_texture(tex, -PixelArt.vec(info["size"]) / 2.0)
		_front.draw_set_transform(Vector2.ZERO)


## La Lama Stellare: una falce di luce che attraversa il punto colpito.
func _draw_slash(at: Vector2, k: float) -> void:
	var open := clampf(k * 3.0, 0.0, 1.0)
	var fade := clampf((1.0 - k) * 1.8, 0.0, 1.0)
	for n in 3:
		var r := 58.0 - n * 7.0
		_front.draw_arc(at + Vector2(-34, -10), r, -PI * 0.42, -PI * 0.42 + PI * 0.84 * open, 22, Color([Color("#3aa0ff"), Color("#9fe4ff"), Color.WHITE][n], fade), 7.0 - n * 2.0)


func _draw_ground_wave(at: Vector2) -> void:
	for n in 5:
		var h := [30.0, 22.0, 15.0, 9.0, 5.0][n] as float
		var x := at.x + n * 11.0
		_front.draw_colored_polygon(PackedVector2Array([Vector2(x - 9, at.y + 4), Vector2(x - 2, at.y - h), Vector2(x + 9, at.y + 4)]).duplicate(), Color("#ffb13b").lerp(Color("#7a3a1c"), n * 0.22))
	_front.draw_colored_polygon(PackedVector2Array([at + Vector2(-5, 4), at + Vector2(-2, -20), at + Vector2(5, 4)]), Color("#fff2c0"))


## Un masso che cade, con la sua ombra che si stringe a terra.
func _draw_boulder(at: Vector2, i: int) -> void:
	var r := 13.0 + (i % 3) * 3.0
	var turn := _clock * 4.0 + i
	var points := PackedVector2Array()
	for n in 8:
		points.append((at + Vector2.from_angle(turn + n * TAU / 8.0) * r * (0.82 + 0.26 * absf(sin(n * 2.3 + i)))).round())
	_front.draw_rect(Rect2(at.x - r * 0.8, ground() - 1, r * 1.6, 3), Color(0.05, 0.04, 0.1, 0.5))
	_front.draw_colored_polygon(points, Color("#5c5860"))
	points.append(points[0])
	_front.draw_polyline(points, Color("#17131c"), 2.0)
	_front.draw_rect(Rect2((at + Vector2(-r * 0.45, -r * 0.5)).round(), Vector2(r * 0.6, r * 0.3).round()), Color("#a09aa0"))


## L'Arma a Chiamata: la spada gigante cade dal cielo e si pianta nel mostro.
func _draw_sword(to: Vector2, k: float, fade: float) -> void:
	var tip := to + Vector2(0, lerpf(-230.0, 26.0, k * k))
	if k < 1.0:
		for n in 5:
			_front.draw_line(tip + Vector2(-12 + n * 6, -120), tip + Vector2(-12 + n * 6, -150.0 - 26.0 * (n % 2)), Color(1.0, 0.95, 0.75, 0.5), 2.0)
	var info := CombatArt.info("boss", "effetti").get("spadone", {}) as Dictionary
	_draw_strip(_front, info, 0, tip - Vector2(0, PixelArt.vec(info.get("size"), Vector2(48, 118)).y / 2.0), Color(1, 1, 1, fade))


func _draw_light() -> void:
	if duel == null:
		return
	for e in _effects:
		forged.draw_light(_light, e)
		match e[0]:
			"alone":
				_radial_at(_light, e[1], e[2], e[3])
			"raggio" when e[1] != "raggio_gelo":
				var wide := 90.0 if e[1] == "raggio_finale" else 46.0
				_radial_at(_light, e[2], wide, Color(1.0, 0.6, 0.25, 0.7))
				_radial_at(_light, e[3], wide * 1.5, Color(1.0, 0.45, 0.2, 0.6))
			"spadone":
				if e[2] >= 1.0:
					_radial_at(_light, e[1], 120.0 * e[3], Color(1.0, 0.75, 0.3, 0.6))
			"esplosione":
				_radial_at(_light, e[1], 90.0 * (1.0 - e[2]), Color(1.0, 0.5, 0.2, 0.5))
			"impatto":
				_radial_at(_light, e[1], 70.0 * (1.0 - e[2]), Color(1.0, 0.8, 0.4, 0.7))
			"fiamma", "plasma":
				_radial_at(_light, e[1], 26.0, Color(1.0, 0.5, 0.2, 0.5))
	assault.draw_light(_light)
	land.draw_front_lights(_light)
	if _flash > 0.0:
		_light.draw_rect(Rect2(-20, -20, view.size.x + 40, view.size.y + 40), Color(1.0, 0.95, 0.85, _flash * _flash * 0.8))
