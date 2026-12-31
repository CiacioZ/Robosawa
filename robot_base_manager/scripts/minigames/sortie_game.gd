# sortie_game.gd - La Sortita pilotata dal giocatore (2026-12-27)
# Uno sparatutto di circa un minuto: il giocatore guida una navicella e i compagni volano
# con lui; quattro ondate di navi aliene, ognuna con il suo modo di volare e di sparare, poi
# la nave madre. Qui c'è solo la partita (posizioni, colpi, danni), senza disegni: si può
# giocare senza schermo, nei test e col Pilota automatico. La disegna ShooterStage.
# L'assalto finale dura il doppio (2026-12-30): ci si fa strada fino al varco, lo si attraversa (GATE) e
# di là c'è la guardia dell'Imperatore. Volano con noi le navi mandate dalle regioni (allies).
# Il campo si misura in pixel d'arte, con lo zero in alto a sinistra; le forze in campo
# (danni, robustezza, effetti della Tesi) le dà CombatManager.sortie_forces().
class_name SortieGame
extends RefCounted

enum Stage { WAVES, MOTHER, OVER, GATE }

const STEP := 1.0 / 60.0
const FIELD := Vector2(620, 250)
const SHIP_RADIUS := 6.0            # quanto è grande il bersaglio della navicella: solo la cabina
const SHIP_LOW := 26.0              # quanto può scendere, dal fondo
const SHIP_HIGH := 0.42             # quanto può salire (frazione del campo)
const START_WAIT := 1.6             # prima che arrivi la prima ondata
const WAVE_GAP := 1.0
const WAVE_SECONDS := 15.0          # dopo tanto arriva l'ondata dopo, anche se la prima resiste
const MOTHER_SECONDS := 40.0        # poi la nave madre sgancia il mostro comunque
## La formazione: i compagni volano a V dietro chi guida, ognuno nella sua corsia
const SHIP_GAP := 48.0              # da centro a centro: più vicine di così due navicelle si toccherebbero
const EDGE := 24.0                  # quanto ci si può avvicinare al bordo
const HEIGHT := 0.76                 # dove vola chi guida: sotto resta il posto per la V
const LANE_WIDE := 160.0            # corsia di un compagno mandato all'attacco
const LANE_CLOSE := 50.0            # e quando copre chi guida
## In formazione si schiva meno liberamente: per non rendere la Sortita più dura di prima un
## compagno sente i colpi un po' meno
const WING_GUARD := 0.62
const DODGE_REACH := 20.0           # di quanto può uscire dalla corsia per scansare un colpo
const V_STEP := 15.0                # quanto resta indietro ogni posto della V
const APART_SPEED := 420.0          # a che velocità si scostano se si trovano addosso
const DASH_TIME := 0.2
const DASH_SPEED := 3.4
const DASH_COOLDOWN := 1.2
const HIT_GRACE := 1.0              # dopo un colpo non se ne subiscono altri per un attimo
const BOMB_RADIUS := 105.0
const BOMB_DAMAGE := 9.0
const BOMB_MAX := 3
const BUBBLE_MAX := 2
const POWER_MAX := 3
const POWER_STEP := 0.35            # danni in più per livello dell'arma
## Danni (in HP delle navicelle) di ogni pericolo, prima di difesa e Tesi
const DAMAGE := { "colpo": 5.6, "grande": 7.5, "mina": 7.5, "raggio": 8.0, "urto": 8.5 }
const REPAIR := 16                  # HP restituiti da una capsula di riparazione

## Le armi: una per navicella, così cambiarla cambia il modo di giocare. danno per colpo,
## pausa tra due spari, velocità; i nomi li legge anche la console.
const WEAPONS := [
	{ "id": "gemelli", "name": "Cannoni gemelli", "damage": 0.55, "every": 0.17, "speed": 330.0,
		"hint": "dritti e veloci" },
	{ "id": "ventaglio", "name": "Ventaglio", "damage": 0.5, "every": 0.27, "speed": 280.0,
		"hint": "coprono un'area larga, meglio da vicino" },
	{ "id": "perforante", "name": "Lancia", "damage": 2.1, "every": 0.42, "speed": 460.0,
		"hint": "passa da parte a parte, anche le corazze" },
	{ "id": "ricerca", "name": "Missili a ricerca", "damage": 1.2, "every": 0.36, "speed": 210.0,
		"hint": "inseguono il bersaglio da soli" },
	{ "id": "onda", "name": "Onda", "damage": 1.5, "every": 0.5, "speed": 190.0,
		"hint": "larga e lenta, cancella i colpi nemici" },
]

## Come vola e come spara ogni nave aliena: robustezza, velocità, pausa tra due attacchi. Volanti: stormi
## che entrano dai lati. Covata: sganciano uova (uovo), che dopo un po' si schiudono (piccolo). Colossi:
## poche navi enormi, con i cannoni da smontare uno alla volta (GUNS) prima di arrivare allo scafo.
const ALIENS := {
	"invasori": { "hp": 4.5, "move": "schiera", "fire": "mirato", "speed": 1.0, "every": 3.0 },
	"corazzati": { "hp": 8.0, "move": "lento", "fire": "ventaglio", "speed": 1.0, "every": 3.4, "armor": 0.5 },
	"veloci": { "hp": 2.6, "move": "picchiata", "fire": "mirato", "speed": 1.0, "every": 2.4 },
	"rigeneranti": { "hp": 5.5, "move": "schiera", "fire": "corona", "speed": 0.8, "every": 4.4, "regen": 0.14 },
	"divoratori": { "hp": 4.0, "move": "insegue", "fire": "", "speed": 1.0, "every": 9.0 },
	"spettri": { "hp": 4.5, "move": "schiera", "fire": "grande", "speed": 1.2, "every": 3.4, "ghost": true },
	"sciame": { "hp": 1.2, "move": "serpente", "fire": "mirato", "speed": 1.0, "every": 6.0 },
	"vampiri": { "hp": 5.5, "move": "schiera", "fire": "raggio", "speed": 1.0, "every": 4.2 },
	"viaggiatori": { "hp": 4.2, "move": "salto", "fire": "mirato", "speed": 1.0, "every": 2.6 },
	"ferrofagi": { "hp": 7.0, "move": "lento", "fire": "mine", "speed": 0.8, "every": 3.6 },
	"kurogane": { "hp": 4.5, "move": "specchio", "fire": "raffica", "speed": 1.0, "every": 3.0 },
	"volanti": { "hp": 2.9, "move": "stormo", "fire": "mirato", "speed": 1.0, "every": 2.3 },
	"covata": { "hp": 6.6, "move": "lento", "fire": "uovo", "speed": 0.7, "every": 2.4 },
	"colossi": { "hp": 8.0, "move": "colosso", "fire": "cannoni", "speed": 1.0, "every": 2.1 },
	"uovo": { "hp": 1.3, "move": "uovo", "fire": "", "speed": 1.0, "every": 9.0 },
	"piccolo": { "hp": 0.9, "move": "insegue", "fire": "", "speed": 1.1, "every": 9.0 },
	"guardia": { "hp": 6.0, "move": "giostra", "fire": "ventaglio", "speed": 1.0, "every": 3.6, "armor": 0.75 },
}
## Quelle che non si mandano mai a caso
const NOT_A_FLEET := ["guardia", "uovo", "piccolo"]
## Quante sono rispetto alle altre: lo sciame il doppio, le corazzate meno. Fino al 2026-12-30 erano
## tante quante le altre, e chi vola da solo (Titano e Modulare) non faceva in tempo ad abbatterle: il
## Pilota automatico perdeva più di metà delle Sortite, con le altre famiglie quasi nessuna
const CROWD := { "sciame": 2.0, "corazzati": 0.6, "volanti": 1.6, "covata": 0.5, "colossi": 0.3 }
## Le uova: quante in giro al massimo, dopo quanti secondi si schiudono e quanti piccoli ne escono
const EGGS := 5
const HATCH_SECONDS := 3.4
const HATCHLINGS := 2
const EGG_FALL := 21.0
## I cannoni di un Colosso (dal suo centro) e quanto sono robusti; mezza larghezza e mezza altezza
const GUNS := [Vector2(-49, 6), Vector2(-26, 10), Vector2(26, 10), Vector2(49, 6)]
const GUN_HP := 3.2
const GIANT_SIZE := Vector2(56, 26)
const GIANT_SWAY := 24.0
const GIANTS_MAX := 3              # di più non ci stanno
## Gli stormi: a che velocità attraversano il campo, e a che altezza passano ogni volta
const FLOCK_SPEED := 118.0
const FLOCK_LANES := [0.18, 0.36, 0.26, 0.44, 0.14]
## La guardia dell'Imperatore gira in cerchio: quanto è largo e in quanti secondi fa un giro
const RING := Vector2(0.27, 0.15)
const RING_SECONDS := 9.0
const ALIEN_RADIUS := 14.0
const TURRETS := [Vector2(61, 106), Vector2(104, 84), Vector2(335, 84), Vector2(378, 106)]
const TURRET_HP := 13.0
const CORE := Vector2(220, 132)
const CORE_HP := 34.0
const MOTHER_SIZE := Vector2(440, 210)
const MOTHER_Y := -42.0
## La navicella di supporto vola in fondo, dietro alle altre: non spara, si scansa, e ogni tanto i
## nemici mirano a lei
const TENDER_LOW := 19.0
const TENDER_AIM := 0.45
const TENDER_SPEED := 62.0             # un cargo: si scansa piano
const TENDER_GUARD := 2.1
const DROPS := ["potenza", "scudo", "riparo", "missili", "rottame"]
## Le navi delle regioni: volano in basso, ognuna nella sua corsia, sparano piano e si prendono una
## parte dei colpi. Il varco: quanto ci si mette ad attraversarlo, e quanti HP si riparano intanto
const ALLY_HP := 26
const ALLY_DAMAGE := 0.55
const ALLY_EVERY := 0.6
const ALLY_AIM := 0.05                 # per ogni nave, quanto spesso mirano a loro invece che a noi
const ALLY_LOW := 30.0
const ALLY_SPEED := 84.0
const GATE_SECONDS := 4.6
const GATE_REPAIR := 0.3

var field := FIELD
var rng := RandomNumberGenerator.new()
var time := 0.0
var stage := Stage.WAVES
var result := ""                    # "vittoria" o "sconfitta" quando è finita
var over_at := -1.0

var ships := []                     # le navicelle: vedi _make_ship
var lead := 0                       # quella del giocatore
var tender := {}                    # la navicella di supporto ({} se non c'è): { nav, armor, skill, pos, vel, late, arrived, flash, grace, think, goal, tilt }
var allies := []                    # le navi delle regioni: { region, hp, max_hp, lane, pos, vel, … }
var gate_at := 0                    # dopo quale ondata c'è il varco (0 = non c'è)
var gate_since := -1.0              # quando si è aperto davanti a noi
var beyond := false                 # siamo di là (o la guardia è già uscita)
var aliens := []
var shots := []                     # colpi nostri
var bullets := []                   # colpi loro (e mine)
var beams := []                     # raggi dei vampiri: prima un filo di avviso, poi il raggio
var drops := []                     # capsule e rottami
var mother := {}                    # la nave madre, quando arriva
var events := []                    # quello che è appena successo, per suoni e scintille: [nome, punto, dato]

var wave := 0                       # ondata in corso (da 1)
var waves := []                     # il piano: ogni ondata è una lista di [nave, quante]
var wave_started := -1.0
var _next_wave := START_WAIT
var _queue := []                    # alieni in arrivo: [quando, nave, posto]

var power := 1                      # livello delle armi
var bombs := 1
var cover := false                  # ordine ai compagni: false = all'attacco, true = coprimi
var auto := false                   # Pilota automatico: guida lui anche la navicella del giocatore
var forces := {}                    # da CombatManager.sortie_forces()
var scraps := 0                     # Leghe raccolte in volo
var core_broken := false            # nave madre distrutta: il mostro arriva ferito
var count := { "abbattuti": 0, "colpi_subiti": 0, "spari": 0, "centri": 0 }
var on_hit := Callable()            # (navicella, danno) → true se il colpo è finito sulla base
var on_support := Callable()        # (danno) colpita la navicella di supporto

## Comandi del giocatore, da aggiornare a ogni fotogramma
var move := Vector2.ZERO            # direzione dalla tastiera
var pointer := Vector2(-1, -1)      # dove andare col mouse (-1 = si usa la tastiera)
var firing := false

var _carry := 0.0
var _next_id := 1
var _gifted := 0                    # ultima ondata che ha già lasciato la sua capsula
var _charging := 0                  # quanti alieni stanno caricando un colpo
var _newborn := []                  # usciti in questo istante: uova sganciate, piccoli appena nati
var _slots := {}                    # compagno → [centro della corsia, quanto può spostarsi, posto nella V]
var _on_left := -1                  # quanti compagni volano a sinistra di chi guida


## forces: vedi CombatManager.sortie_forces().
static func create(new_forces: Dictionary, field_size := FIELD, game_seed := -1) -> SortieGame:
	var g := SortieGame.new()
	g.forces = new_forces
	g.field = field_size
	if game_seed >= 0:
		g.rng.seed = game_seed
	else:
		g.rng.seed = randi()
	for i in new_forces["ships"].size():
		g.ships.append(g._make_ship(i, new_forces["ships"][i]))
	g.lead = g._first_alive()
	var support: Dictionary = new_forces.get("support", {})
	if not support.is_empty():
		var at := Vector2(field_size.x * 0.5, field_size.y - TENDER_LOW)
		g.tender = { "nav": support["nav"], "armor": support["armor"], "skill": support["skill"], "late": float(support.get("late", 0.0)),
			"pos": at, "vel": Vector2.ZERO, "arrived": -9.0, "flash": -9.0, "grace": 0.0, "think": 0.0, "goal": at.x, "tilt": 0.0 }
	var regions: Array = new_forces.get("allies", [])
	for k in regions.size():
		var x: float = (k + 0.5) / regions.size()
		g.allies.append({ "region": regions[k], "hp": ALLY_HP, "max_hp": ALLY_HP, "lane": x, "pos": Vector2(x * field_size.x, field_size.y - ALLY_LOW),
			"vel": Vector2.ZERO, "goal": x * field_size.x, "cool": g.rng.randf() * ALLY_EVERY, "think": g.rng.randf() * 0.3, "grace": 0.0, "flash": -9.0, "gone": -1.0 })
	g.waves = g._plan_waves()
	return g


func _make_ship(i: int, data: Dictionary) -> Dictionary:
	var n: int = forces["ships"].size()
	var home := Vector2((i + 0.5) / n, HEIGHT)
	return { "nav": data["nav"], "power": data["power"], "armor": data["armor"], "skill": data["skill"], "speed": data["speed"],
		"weapon": data["nav"].get("slot", i) % WEAPONS.size(), "pos": home * field, "vel": Vector2.ZERO, "home": home, "cool": 0.3 + i * 0.1,
		"dash": 0.0, "dash_cool": 0.0, "dash_dir": Vector2.RIGHT, "grace": 0.0, "bubble": data.get("bubble", 0), "flash": -9.0,
		"away": 0.0, "late": float(data.get("late", 0.0)), "arrived": -9.0, "think": rng.randf() * 0.3, "goal": home * field, "off": 0.0, "tilt": 0.0 }


# --- Il piano delle ondate ---

func _plan_waves() -> Array:
	var kind: String = forces.get("kind", "invasori")
	var level: int = forces.get("level", 1)
	var many := clampi(4 + level / 3, 4, 8)
	if forces.get("intro", false):          # il primo scontro: solo per imparare
		return [[["invasori", 3]], [["invasori", 5]], [["invasori", 3], ["veloci", 2]]]
	if kind == "imperatore":                # l'assalto finale: arrivano tutti
		var all: Array = ALIENS.keys().filter(func(k): return k not in NOT_A_FLEET)
		var plan := []
		for i in 5:
			var a: String = all[rng.randi() % all.size()]
			var b: String = all[rng.randi() % all.size()]
			plan.append([[a, _size(a, many - 1)], [b, _size(b, 4)]])
		gate_at = plan.size()                # poi il varco, e di là la sua guardia
		var last: String = all[rng.randi() % all.size()]
		plan.append([["guardia", 6]])
		plan.append([["guardia", 6], [last, _size(last, 4)]])
		plan.append([["guardia", 8]])
		return plan
	var scouts := "invasori" if kind == "veloci" else "veloci"
	var heavy := "invasori" if kind == "corazzati" else "corazzati"
	return [
		[[kind, _size(kind, many)]],
		[[scouts, 3 + level / 5], [kind, _size(kind, maxi(many / 2, 2))]],
		[[heavy, 1 + mini(level / 5, 2)], [kind, _size(kind, many - 1)]],
		[[kind, _size(kind, many)], [scouts, 2 + level / 6]],
	]


func _size(kind: String, n: int) -> int:
	var many := ceili(n * CROWD.get(kind, 1.0))
	if kind == "colossi":
		return mini(many, GIANTS_MAX)
	return ceili(many * 1.4) if forces.get("dispersed", false) else many


func has_mother() -> bool:
	return forces.get("mother", true)


# --- Il tempo ---

## Avanza la partita di delta secondi (a passi fissi, così va uguale a ogni velocità).
func step(delta: float) -> void:
	_carry += minf(delta, 0.25)
	while _carry >= STEP:
		_carry -= STEP
		_tick(STEP)


func _tick(dt: float) -> void:
	time += dt
	_move_shots(dt)
	_move_bullets(dt)
	_move_beams(dt)
	_move_drops(dt)
	if stage == Stage.OVER:
		for s in ships + allies:
			_coast(s, dt)
		return
	_run_tender(dt)
	if stage == Stage.GATE:
		_run_gate(dt)
	else:
		_run_waves()
		_move_aliens(dt)
	_run_allies(dt)
	if stage == Stage.MOTHER:
		_run_mother(dt)
	_arrivals(dt)
	_form_up()
	for i in ships.size():
		if _alive(i):
			_run_ship(i, dt)
	_keep_apart(dt)
	aliens = aliens.filter(func(a): return a["hp"] > 0.0)
	_check_end()


func _check_end() -> void:
	if stage == Stage.OVER:
		return
	if ships.all(func(s): return s["nav"]["hp"] <= 0):
		_finish("sconfitta")
	elif stage == Stage.WAVES and wave >= waves.size() and aliens.is_empty() and _queue.is_empty():
		if has_mother():
			_call_mother()
		else:
			_finish("vittoria")


func _finish(outcome: String) -> void:
	stage = Stage.OVER
	result = outcome
	over_at = time
	bullets.clear()
	beams.clear()
	events.append(["fine", field / 2.0, outcome])


## In volo: non abbattuta e già arrivata.
func _alive(i: int) -> bool:
	return i >= 0 and i < ships.size() and ships[i]["nav"]["hp"] > 0 and ships[i]["late"] <= 0.0


func is_flying(i: int) -> bool:
	return _alive(i)


## Le navicelle in ritardo (il loro pozzo di lancio era rovinato) raggiungono le altre.
func _arrivals(dt: float) -> void:
	for i in ships.size():
		var s: Dictionary = ships[i]
		if s["late"] <= 0.0:
			continue
		s["late"] -= dt
		if s["late"] <= 0.0:
			s["pos"] = Vector2(s["home"].x * field.x, field.y - SHIP_LOW)
			s["arrived"] = time
			s["grace"] = 1.6
			events.append(["arrivo", s["pos"], i])
			if not _alive(lead):
				lead = i


func _first_alive() -> int:
	for i in ships.size():
		if _alive(i):
			return i
	return 0


func alive_ships() -> Array:
	return range(ships.size()).filter(_alive)


# --- Le ondate ---

func _run_waves() -> void:
	for q in _queue.filter(func(e): return e[0] <= time):
		aliens.append(_make_alien(q[1], q[2], q[3], q[4]))
	_queue = _queue.filter(func(e): return e[0] > time)
	if stage != Stage.WAVES or wave >= waves.size():
		return
	var clear := aliens.is_empty() and _queue.is_empty()
	if gate_at > 0 and wave == gate_at and not beyond:
		if clear or time - wave_started > WAVE_SECONDS and _few_left():
			_open_gate()
		return
	if wave > 0 and clear and _next_wave < 0.0:
		_next_wave = time + WAVE_GAP
	if wave > 0 and not clear and time - wave_started > WAVE_SECONDS and _few_left() and _next_wave < 0.0:
		_next_wave = time
	if _next_wave >= 0.0 and time >= _next_wave:
		_next_wave = -1.0
		wave += 1
		wave_started = time
		_launch_wave(waves[wave - 1])
		events.append(["ondata", field / 2.0, wave])


## Ne restano così pochi che può arrivare l'ondata dopo: un Colosso conta per tre.
func _few_left() -> bool:
	return aliens.size() + aliens.filter(func(a): return a["kind"] == "colossi").size() * 2 <= 3


func _launch_wave(groups: Array) -> void:
	var row := 0
	var delay := 0.2
	for g in groups:
		var kind: String = g[0]
		var n: int = g[1]
		var style: String = ALIENS[kind]["move"]
		if style == "serpente":
			for i in n:
				_queue.append([time + delay + i * 0.24, kind, Vector2(0.5, 0.2), i, n])
			delay += 1.0
			continue
		if style == "stormo":       # due stormi, uno per lato
			for i in n:
				_queue.append([time + delay + (0.0 if i % 2 == 0 else 1.3), kind, Vector2(0.5, 0.2), i, n])
			delay += 1.6
			continue
		if style == "colosso":      # x del posto: da -1 a 1, nello spazio che c'è (_slot_pos)
			for i in n:
				_queue.append([time + delay + i * 0.9, kind, Vector2((i - (n - 1) / 2.0) * (1.3 if n == 2 else 1.0), 0.17 + 0.05 * (i % 2)), i, n])
			delay += 1.4
			continue
		if style == "giostra":      # tutte insieme, a distanza uguale sul cerchio
			for i in n:
				_queue.append([time + delay + i * 0.1, kind, Vector2(0.5, 0.24), i, n])
			delay += 0.9
			continue
		var columns := mini(n, 7)
		for i in n:
			var in_row := mini(n - (i / columns) * columns, columns)
			var spread := 0.115 if columns > 5 else 0.14
			var slot := Vector2(0.5 + (i % columns - (in_row - 1) / 2.0) * spread, 0.13 + (row + i / columns) * 0.15)
			_queue.append([time + delay + i * 0.13, kind, slot, i, n])
		row += ceili(float(n) / columns)
		delay += 0.9


func _make_alien(kind: String, slot: Vector2, order: int, many := 1) -> Dictionary:
	var data: Dictionary = ALIENS[kind]
	var hp: float = data["hp"] * forces.get("toughness", 1.0)
	var a := { "id": _next_id, "kind": kind, "slot": slot, "order": order, "many": many, "born": time, "hp": hp, "max_hp": hp,
		"pos": Vector2(slot.x * field.x, -30.0), "vel": Vector2.ZERO, "mode": "arrivo", "since": time, "flash": -9.0, "hurt": -9.0,
		"fire_at": time + 1.6 + rng.randf() * _every(kind), "charge": -1.0, "ghost": false, "burst": 0, "phase": rng.randf() * TAU,
		"from": Vector2((slot.x + (0.35 if order % 2 == 0 else -0.35)) * field.x, -34.0) }
	_next_id += 1
	if kind == "colossi":
		a["from"] = Vector2(_slot_pos(a).x, -60.0)
		a["guns"] = GUNS.map(func(at): return { "at": at, "hp": GUN_HP * forces.get("toughness", 1.0), "flash": -9.0 })
	elif kind == "volanti":
		a["side"] = 1.0 if order % 2 == 0 else -1.0
		a["pass"] = order % 2
	return a


## I cannoni ancora interi di un Colosso ([] per tutti gli altri).
func guns_of(a: Dictionary) -> Array:
	return a.get("guns", []).filter(func(g): return g["hp"] > 0.0)


## Quanto è grande una nave: mezza larghezza e mezza altezza.
static func size_of(kind: String) -> Vector2:
	match kind:
		"colossi":
			return GIANT_SIZE
		"piccolo", "uovo":
			return Vector2(10, 10)
	return Vector2(ALIEN_RADIUS, ALIEN_RADIUS)


## Dove conviene mirare: un cannone ancora intero, se no la nave.
func weak_point(a: Dictionary, from: Vector2) -> Vector2:
	var best: Vector2 = a["pos"]
	var best_d := INF
	for g in guns_of(a):
		var at: Vector2 = a["pos"] + g["at"]
		if absf(at.x - from.x) < best_d:
			best_d = absf(at.x - from.x)
			best = at
	return best


## Pausa tra due attacchi: si accorcia col livello, ma resta leggibile.
func _every(kind: String) -> float:
	return ALIENS[kind]["every"] * forces.get("calm", 1.0)


func _bullet_speed() -> float:
	return 88.0 * forces.get("speed", 1.0)


# --- Il volo degli alieni ---

func _slot_pos(a: Dictionary) -> Vector2:
	if ALIENS[a["kind"]]["move"] == "giostra":
		var turn: float = TAU * (time / RING_SECONDS + float(a["order"]) / a["many"])
		return (a["slot"] + Vector2.from_angle(turn) * RING) * field
	if a["kind"] == "colossi":      # sempre tutti interi sullo schermo, anche se è stretto
		return Vector2(field.x / 2.0 + a["slot"].x * maxf(field.x / 2.0 - GIANT_SIZE.x - GIANT_SWAY - 4.0, 0.0), a["slot"].y * field.y)
	return Vector2(a["slot"].x * field.x, a["slot"].y * field.y)


func _move_aliens(dt: float) -> void:
	_newborn = []
	for a in aliens:
		var data: Dictionary = ALIENS[a["kind"]]
		var t: float = time - a["since"]
		var pace: float = data["speed"] * forces.get("speed", 1.0)
		if a["mode"] == "arrivo" and data["move"] in ["serpente", "insegue", "stormo", "uovo"]:
			_set_mode(a, data["move"])
		match a["mode"]:
			"arrivo":
				var k := clampf(t / 1.1, 0.0, 1.0)
				var ease_k := 1.0 - pow(1.0 - k, 3.0)
				a["pos"] = a["from"].lerp(_slot_pos(a), ease_k) + Vector2(0, sin(k * PI) * 18.0)
				if k >= 1.0:
					_set_mode(a, data["move"])
			"schiera":
				a["pos"] = _slot_pos(a) + _sway(a) * minf(t, 1.0)
				if t > 8.0 + a["order"] * 0.9 and a["charge"] < 0.0 and data["fire"] != "raggio":
					_set_mode(a, "tuffo")
			"lento":
				var low := field.y * 0.34
				a["pos"] = Vector2(a["slot"].x * field.x + sin(time * 0.5 + a["phase"]) * 30.0, minf(_slot_pos(a).y + t * 9.0 * pace, maxf(low, _slot_pos(a).y)))
			"picchiata":
				if t < 0.5 + a["order"] * 0.55:
					a["pos"] = _slot_pos(a) + _sway(a) * 0.5
				else:
					a["vel"] = Vector2((_target_pos().x - a["pos"].x) * 0.5, 0.0)
					_set_mode(a, "tuffo")
			"tuffo":
				# giù verso chi vola sotto, con una curva; in fondo esce e rientra dall'alto
				var side: float = clampf((_target_pos().x - a["pos"].x) * 1.4, -95.0, 95.0)
				a["vel"].x = move_toward(a["vel"].x, side, 150.0 * dt)
				a["vel"].y = move_toward(a["vel"].y, (132.0 if data["move"] == "picchiata" else 104.0) * pace, 260.0 * dt)
				a["pos"] += a["vel"] * dt + Vector2(cos(t * 4.0) * 0.6, 0)
				_wrap(a)
			"insegue":
				if a["pos"].y < field.y * 0.9:
					var wanted: Vector2 = (_target_pos(a["pos"]) - a["pos"]).normalized() * 86.0 * pace
					wanted.y = maxf(wanted.y, 26.0)
					a["vel"] = a["vel"].move_toward(wanted, 95.0 * dt)
				a["pos"] += a["vel"] * dt
				_wrap(a)
			"serpente":
				var s: float = t * 78.0 * pace
				a["pos"] = Vector2(field.x * 0.5 + sin(s / 62.0) * field.x * 0.38, -20.0 + s * 0.42 + sin(s / 24.0) * 8.0)
				if a["pos"].y > field.y + 24.0:
					a["since"] = time
			"salto":
				var since := fposmod(t, 2.9)
				a["ghost"] = since > 2.35 and since < 2.75
				if since > 2.55 and a["charge"] < 0.0 and a.get("jumped", -1) != int(t / 2.9):
					a["jumped"] = int(t / 2.9)
					events.append(["salto", a["pos"], null])
					a["slot"] = Vector2(rng.randf_range(0.1, 0.9), rng.randf_range(0.1, 0.42))
					a["fire_at"] = minf(a["fire_at"], time + 0.45)
				a["pos"] = _slot_pos(a) + _sway(a) * 0.3
			"giostra":
				a["pos"] = _slot_pos(a)
			"stormo":
				_fly_across(a, t, pace)
			"colosso":
				a["pos"] = _slot_pos(a) + Vector2(sin(time * 0.42 + a["phase"]) * GIANT_SWAY * minf(t, 1.0), minf(t * 2.2, field.y * 0.10))
			"uovo":
				a["pos"] += Vector2(sin(time * 2.6 + a["phase"]) * 7.0, EGG_FALL * pace) * dt
				if t >= HATCH_SECONDS or a["pos"].y > field.y * 0.86:
					_hatch(a)
			"specchio":
				var want := clampf(_target_pos().x + (a["order"] - 1.5) * 58.0, 24.0, field.x - 24.0)
				a["pos"].x = move_toward(a["pos"].x, want, 74.0 * pace * dt)
				a["pos"].y = lerpf(a["pos"].y, _slot_pos(a).y + sin(time * 1.4 + a["phase"]) * 8.0, 0.06)
		if data.get("ghost", false):
			a["ghost"] = a["mode"] == "schiera" and fposmod(time - a["born"] + a["phase"], 3.6) > 2.2
		if data.has("regen") and time - a["hurt"] > 2.0 and a["hp"] < a["max_hp"]:
			a["hp"] = minf(a["hp"] + a["max_hp"] * data["regen"] * dt, a["max_hp"])
		_alien_fire(a, data)
		_ram(a)
	aliens.append_array(_newborn)


## Uno stormo a freccia attraversa il campo da un lato all'altro; poi torna indietro più in alto o più in basso.
func _fly_across(a: Dictionary, t: float, pace: float) -> void:
	var rank: int = a["order"] / 2
	var row := ceili(rank / 2.0)
	var place := Vector2(-a["side"] * row * 36.0, (1.0 if rank % 2 == 0 else -1.0) * (row % 4) * 21.0)      # dopo la prima freccia ne comincia un'altra
	var ahead := t * FLOCK_SPEED * pace
	var x: float = (-30.0 if a["side"] > 0.0 else field.x + 30.0) + a["side"] * ahead
	var lane: float = FLOCK_LANES[a["pass"] % FLOCK_LANES.size()]
	a["pos"] = Vector2(x, field.y * (lane + 0.07 * sin(ahead / 70.0 + a["pass"]))) + place
	a["pos"].y = maxf(a["pos"].y, 16.0)
	if ahead > field.x + 60.0 + absf(place.x):
		a["side"] = -a["side"]
		a["pass"] += 3
		a["since"] = time


## L'uovo si apre: ne escono i piccoli, e corrono addosso alla navicella più vicina.
func _hatch(egg: Dictionary) -> void:
	egg["hp"] = 0.0
	for i in HATCHLINGS:
		var p := _make_alien("piccolo", egg["slot"], i)
		p["pos"] = egg["pos"] + Vector2((i * 2 - 1) * 9.0, 0)
		p["vel"] = Vector2((i * 2 - 1) * 46.0, -12.0)
		_set_mode(p, "insegue")
		_newborn.append(p)
	events.append(["schiude", egg["pos"], null])


func _sway(a: Dictionary) -> Vector2:
	return Vector2(sin(time * 0.8 + a["slot"].y * 9.0) * 26.0, sin(time * 1.5 + a["phase"]) * 5.0)


func _set_mode(a: Dictionary, mode: String) -> void:
	a["mode"] = mode
	a["since"] = time


## Uscito in fondo, rientra dall'alto al suo posto.
func _wrap(a: Dictionary) -> void:
	if a["pos"].y > field.y + 30.0 or a["pos"].x < -60.0 or a["pos"].x > field.x + 60.0:
		a["from"] = Vector2(rng.randf_range(0.15, 0.85) * field.x, -34.0)
		a["pos"] = a["from"]
		a["vel"] = Vector2.ZERO
		_set_mode(a, "arrivo")


# --- La navicella di supporto ---

func tender_flying() -> bool:
	return not tender.is_empty() and tender["nav"]["hp"] > 0 and tender["late"] <= 0.0


## Un nemico sta mirando a lei: chi guida può mettersi in mezzo, o abbatterlo prima che spari.
func tender_in_danger() -> bool:
	return tender_flying() and aliens.any(func(a): return a["charge"] >= 0.0 and a.get("at_tender", false))


func _run_tender(dt: float) -> void:
	if tender.is_empty() or tender["nav"]["hp"] <= 0:
		return
	var t := tender
	if t["late"] > 0.0:
		t["late"] -= dt
		if t["late"] <= 0.0:
			t["arrived"] = time
			t["grace"] = 1.6
			events.append(["supporto_arriva", t["pos"], null])
		return
	t["grace"] = maxf(t["grace"] - dt, 0.0)
	t["think"] -= dt
	if t["think"] <= 0.0:
		t["think"] = lerpf(0.75, 0.35, t["skill"])
		t["goal"] = _safest_place()
	var speed: float = TENDER_SPEED * lerpf(0.7, 1.1, t["skill"])
	var gap: float = t["goal"] - t["pos"].x
	t["vel"] = t["vel"].move_toward(Vector2(clampf(gap / 10.0, -1.0, 1.0) * speed, 0), 700.0 * dt)
	t["pos"] += t["vel"] * dt
	t["pos"].x = clampf(t["pos"].x, EDGE, field.x - EDGE)
	t["pos"].y = field.y - TENDER_LOW
	t["tilt"] = lerpf(t["tilt"], clampf(t["vel"].x / 120.0, -1.0, 1.0), 0.15)


## Il punto della sua fila più tranquillo: lontano dai colpi in arrivo e non sotto un'altra navicella.
func _safest_place() -> float:
	var here: Vector2 = tender["pos"]
	var best: float = here.x
	var best_cost := INF
	for k in range(-4, 5):
		var x := clampf(here.x + k * 26.0, EDGE, field.x - EDGE)
		var cost := absf(k) * 0.12 + absf(x - field.x / 2.0) / field.x * 0.5
		for i in alive_ships():
			cost += maxf(1.0 - absf(ships[i]["pos"].x - x) / 44.0, 0.0) * (1.6 if ships[i]["pos"].y > here.y - 46.0 else 0.3)
		for b in bullets:
			if b.get("ghost", false) or b["pos"].y > here.y + 6.0:
				continue
			var left: float = (here.y - b["pos"].y) / maxf(b["vel"].y, 12.0)
			if left < 1.4:
				var lands: float = b["pos"].x + b["vel"].x * left
				cost += maxf(1.0 - absf(lands - x) / 24.0, 0.0) * 4.0 * tender["skill"]
		for b in beams:
			cost += maxf(1.0 - absf(b["x"] - x) / 30.0, 0.0) * 4.0 * tender["skill"]
		if cost < best_cost:
			best_cost = cost
			best = x
	return best


## Un colpo, un raggio o un alieno la tocca. Ritorna true se il colpo si è fermato lì.
func _hurt_tender(what: String) -> bool:
	if tender["grace"] > 0.0:
		return false
	tender["grace"] = HIT_GRACE
	tender["flash"] = time
	var lost := maxi(roundi(DAMAGE[what] * forces.get("threat", 1.0) / tender["armor"] * TENDER_GUARD), 1)
	if on_support.is_valid():
		on_support.call(lost)
	else:
		tender["nav"]["hp"] = maxi(tender["nav"]["hp"] - lost, 0)
	events.append(["supporto_colpita", tender["pos"], lost])
	if tender["nav"]["hp"] <= 0:
		events.append(["supporto_abbattuta", tender["pos"], null])
	return true


## A chi mirano: più spesso alla navicella del giocatore, se no a una dei compagni.
func _target_pos(near := Vector2(-1, -1)) -> Vector2:
	var alive := alive_ships()
	if alive.is_empty():
		return Vector2(field.x / 2.0, field.y)
	if near.x >= 0.0:
		var spots: Array = alive.map(func(i): return ships[i]["pos"]) + alive_allies().map(func(a): return a["pos"])
		spots.sort_custom(func(a, b): return a.distance_squared_to(near) < b.distance_squared_to(near))
		return spots[0]
	return ships[lead]["pos"] if _alive(lead) else ships[alive[0]]["pos"]


func _aim_at(at_tender := false) -> Vector2:
	var alive := alive_ships()
	if alive.is_empty():
		return Vector2(field.x / 2.0, field.y)
	if at_tender and tender_flying():
		return tender["pos"]
	var others := alive_allies()
	if not others.is_empty() and rng.randf() < ALLY_AIM * others.size():
		return others[rng.randi() % others.size()]["pos"]
	if _alive(lead) and (alive.size() == 1 or rng.randf() < 0.6):
		return ships[lead]["pos"]
	return ships[alive[rng.randi() % alive.size()]]["pos"]


# --- Il fuoco degli alieni ---

const CHARGE_TIME := 0.5            # si illuminano prima di sparare: è il momento di spostarsi

func _alien_fire(a: Dictionary, data: Dictionary) -> void:
	if a["charge"] >= 0.0:
		if a["ghost"]:
			a["charge"] = -1.0
			_charging -= 1
		elif time - a["charge"] >= CHARGE_TIME:
			_charging -= 1
			a["charge"] = -1.0
			_shoot(a, data["fire"])
		return
	if a["burst"] > 0 and time >= a["fire_at"]:
		a["burst"] -= 1
		a["fire_at"] = time + (0.16 if a["burst"] > 0 else _every(a["kind"]) * rng.randf_range(0.85, 1.2))
		_bullet(a["pos"] + Vector2(0, 14), Vector2.DOWN, 1.35, "colpo")
		return
	if data["fire"] == "" or time < a["fire_at"] or a["mode"] == "arrivo" or a["ghost"] or forces.get("silent_until", 0.0) > time:
		return
	if a["pos"].x < 4.0 or a["pos"].x > field.x - 4.0:      # gli stormi, finché sono fuori
		return
	# Non sparano tutti insieme: troppi colpi nello stesso momento non si leggono
	if _charging >= 2 + forces.get("level", 1) / 5 or a["pos"].y > field.y * 0.62 or a["pos"].y < 6.0:
		a["fire_at"] = time + 0.3
		return
	a["charge"] = time
	a["at_tender"] = tender_flying() and rng.randf() < TENDER_AIM
	_charging += 1
	a["fire_at"] = time + _every(a["kind"]) * rng.randf_range(0.85, 1.2)


func _shoot(a: Dictionary, style: String) -> void:
	var muzzle: Vector2 = a["pos"] + Vector2(0, 12)
	var dir := (_aim_at(a.get("at_tender", false)) - muzzle).normalized()
	if dir.y < 0.15:
		dir = Vector2(signf(dir.x) * 0.5, 0.8).normalized()
	match style:
		"mirato":
			_bullet(muzzle, dir, 1.0, "colpo")
		"grande":
			_bullet(muzzle, dir, 0.8, "grande")
		"ventaglio":
			for k in [-1, 0, 1]:
				_bullet(muzzle, dir.rotated(k * 0.34), 0.9, "colpo")
		"corona":
			for k in 7:
				_bullet(muzzle, Vector2.DOWN.rotated((k - 3) * 0.42), 0.62, "colpo")
		"raffica":
			a["burst"] = 3
			a["fire_at"] = time
		"mine":
			bullets.append({ "pos": muzzle, "vel": Vector2(rng.randf_range(-22, 22), 38.0), "kind": "mina", "r": 7.0, "life": 9.0, "hp": 1.0, "born": time })
		"uovo":
			if aliens.filter(func(e): return e["kind"] == "uovo").size() >= EGGS:
				return
			var egg := _make_alien("uovo", a["slot"], a["order"])
			egg["pos"] = muzzle
			_newborn.append(egg)
		"cannoni":
			var guns := guns_of(a)
			if guns.is_empty():
				_bullet(muzzle + Vector2(0, 12), dir, 0.8, "grande")
			for g in guns:
				var at: Vector2 = a["pos"] + g["at"] + Vector2(0, 14)
				_bullet(at, (_aim_at(a.get("at_tender", false)) - at).normalized(), 0.85 + 0.1 * (guns.find(g) % 2), "colpo")
		"raggio":
			beams.append({ "id": a["id"], "x": a["pos"].x, "y": a["pos"].y + 10.0, "start": time, "hit": [] })
			events.append(["raggio", a["pos"], null])
			return
	events.append(["sparo_nemico", muzzle, style])


func _bullet(at: Vector2, dir: Vector2, pace: float, kind: String) -> void:
	bullets.append({ "pos": at, "vel": dir * _bullet_speed() * pace, "kind": kind, "r": 5.5 if kind == "grande" else 3.5, "life": 9.0,
		"hp": 0.0, "born": time })


const BEAM_WARN := 0.8
const BEAM_TIME := 0.55
const BEAM_WIDTH := 9.0

func _move_beams(_dt: float) -> void:
	for b in beams:
		var owner_list := aliens.filter(func(a): return a["id"] == b["id"])
		if b["id"] > 0 and owner_list.is_empty():
			b["start"] = -99.0
			continue
		if b["id"] > 0:
			b["x"] = owner_list[0]["pos"].x if time - b["start"] < BEAM_WARN * 0.6 else b["x"]
			b["y"] = owner_list[0]["pos"].y + 10.0
		if time - b["start"] < BEAM_WARN:
			continue
		for i in alive_ships():
			if i not in b["hit"] and absf(ships[i]["pos"].x - b["x"]) < BEAM_WIDTH + SHIP_RADIUS and ships[i]["pos"].y > b["y"]:
				b["hit"].append(i)
				if _hurt(i, "raggio") and not owner_list.is_empty():     # i vampiri si nutrono
					owner_list[0]["hp"] = minf(owner_list[0]["hp"] + owner_list[0]["max_hp"] * 0.4, owner_list[0]["max_hp"])
		if tender_flying() and -1 not in b["hit"] and absf(tender["pos"].x - b["x"]) < BEAM_WIDTH + SHIP_RADIUS:
			b["hit"].append(-1)
			_hurt_tender("raggio")
		for a in alive_allies():
			if a["region"] not in b["hit"] and absf(a["pos"].x - b["x"]) < BEAM_WIDTH + SHIP_RADIUS:
				b["hit"].append(a["region"])
				_hurt_ally(a, "raggio")
	beams = beams.filter(func(b): return time - b["start"] < BEAM_WARN + BEAM_TIME)


func _move_bullets(dt: float) -> void:
	for b in bullets:
		b["life"] -= dt
		if b["kind"] == "mina":
			b["vel"] = b["vel"].move_toward((_target_pos(b["pos"]) - b["pos"]).normalized() * 42.0, 30.0 * dt)
		b["pos"] += b["vel"] * dt
		if b.get("ghost", false):
			continue
		for i in alive_ships():
			var s: Dictionary = ships[i]
			if b["pos"].distance_to(s["pos"]) > SHIP_RADIUS + b["r"]:
				continue
			if s["grace"] > 0.0 or s["dash"] > 0.0:
				continue
			# Tesi Quantistica: certi colpi attraversano la navicella. Magnetica: altri rimbalzano.
			if rng.randf() < forces.get("phase", 0.0):
				b["ghost"] = true
				events.append(["attraversa", b["pos"], null])
				break
			if b["kind"] != "mina" and rng.randf() < forces.get("deflect", 0.0):
				b["vel"] = Vector2(signf(b["pos"].x - s["pos"].x + 0.01) * 0.9, -0.5).normalized() * b["vel"].length()
				b["ghost"] = true
				events.append(["devia", b["pos"], null])
				break
			_hurt(i, b["kind"])
			b["life"] = 0.0
			break
		if b["life"] > 0.0 and tender_flying() and not b.get("ghost", false) and b["pos"].distance_to(tender["pos"]) <= SHIP_RADIUS + b["r"] \
				and _hurt_tender(b["kind"]):
			b["life"] = 0.0
		if b["life"] > 0.0 and not b.get("ghost", false):
			for a in alive_allies():
				if b["pos"].distance_to(a["pos"]) <= SHIP_RADIUS + b["r"] and _hurt_ally(a, b["kind"]):
					b["life"] = 0.0
					break
	var out := Rect2(Vector2(-30, -60), field + Vector2(60, 90))
	bullets = bullets.filter(func(b): return b["life"] > 0.0 and out.has_point(b["pos"]))


## Un alieno addosso a una navicella: si fanno male tutti e due.
func _ram(a: Dictionary) -> void:
	if a["ghost"]:
		return
	for i in alive_ships():
		var s: Dictionary = ships[i]
		if s["grace"] <= 0.0 and s["dash"] <= 0.0 and _touches(a, s["pos"], SHIP_RADIUS):
			_hurt(i, "urto")
			_hit_alien(a, 3.0, true)
	if tender_flying() and _touches(a, tender["pos"], SHIP_RADIUS) and _hurt_tender("urto"):
		_hit_alien(a, 3.0, true)
	for f in alive_allies():
		if _touches(a, f["pos"], SHIP_RADIUS) and _hurt_ally(f, "urto"):
			_hit_alien(a, 3.0, true)


func _touches(a: Dictionary, at: Vector2, r: float) -> bool:
	if a["kind"] == "colossi":
		return Rect2(a["pos"] - GIANT_SIZE, GIANT_SIZE * 2.0).grow(r).has_point(at)
	return a["pos"].distance_to(at) < size_of(a["kind"]).x + r


## Una navicella colpita. Ritorna true se ha perso HP.
func _hurt(i: int, what: String) -> bool:
	var s: Dictionary = ships[i]
	if s["grace"] > 0.0 or s["dash"] > 0.0 or s["nav"]["hp"] <= 0:
		return false
	s["grace"] = HIT_GRACE if i == lead else HIT_GRACE * 0.7
	s["flash"] = time
	var halved := false
	if s["bubble"] > 0:
		s["bubble"] -= 1
		events.append(["scudo", s["pos"], i])
		# Armi perforanti (adattamento): lo scudo ferma solo metà del colpo
		if not forces.get("piercing", false):
			return false
		halved = true
	var dmg: float = DAMAGE[what] * forces.get("threat", 1.0) / s["armor"] * (0.5 if halved else 1.0)
	if i != lead:
		dmg *= WING_GUARD
	if s["nav"].get("breakdown", 0) == TraumaManager.Breakdown.BERSERK:
		dmg *= TraumaManager.BERSERK_DAMAGE
	var lost := maxi(roundi(dmg), 1)
	if i == lead:
		count["colpi_subiti"] += 1
	if on_hit.is_valid() and on_hit.call(s["nav"], lost):
		events.append(["base", s["pos"], lost])
		return false
	s["nav"]["hp"] = maxi(s["nav"]["hp"] - lost, 0)
	events.append(["colpita", s["pos"], [i, lost]])
	if s["nav"]["hp"] <= 0:
		events.append(["abbattuta", s["pos"], i])
		if i == lead:
			power = maxi(power - 1, 1)
			switch_ship()
	return true


# --- Le navi delle regioni ---

func alive_allies() -> Array:
	return allies.filter(func(a): return a["hp"] > 0)


## Volano ognuna nella sua corsia: si mettono sotto il nemico più vicino, si scansano dai colpi quando
## li vedono arrivare, e sparano.
func _run_allies(dt: float) -> void:
	for k in allies.size():
		var a: Dictionary = allies[k]
		if a["hp"] <= 0:
			continue
		a["grace"] = maxf(a["grace"] - dt, 0.0)
		a["think"] -= dt
		if a["think"] <= 0.0:
			a["think"] = 0.3
			var lane: float = a["lane"] * field.x
			var reach := field.x / maxf(allies.size(), 1.0) * 0.45
			var prey := _prey(a, lane)
			var goal := clampf(prey.x if prey.x >= 0.0 else lane, lane - reach, lane + reach)
			for b in bullets:
				var d: Vector2 = a["pos"] - b["pos"]
				if d.length() < 46.0 and b["vel"].dot(d) > 0.0 and not b.get("ghost", false):
					goal += (signf(d.x) if absf(d.x) > 0.5 else 1.0) * 22.0
			a["goal"] = clampf(goal, 14.0, field.x - 14.0)
		var gap: float = a["goal"] - a["pos"].x
		a["vel"] = a["vel"].move_toward(Vector2(clampf(gap / 10.0, -1.0, 1.0) * ALLY_SPEED, 0), 520.0 * dt)
		a["pos"] = Vector2(clampf(a["pos"].x + a["vel"].x * dt, 14.0, field.x - 14.0), field.y - ALLY_LOW + (k % 2) * 11.0)
		a["cool"] -= dt
		if a["cool"] <= 0.0 and (stage == Stage.MOTHER and mother["state"] != "arriva" or not aliens.is_empty()):
			a["cool"] = ALLY_EVERY * rng.randf_range(0.9, 1.15)
			_shot(a["pos"] + Vector2(0, -10), Vector2.UP * 300.0, ALLY_DAMAGE, "alleata", -1)


func _hurt_ally(a: Dictionary, what: String) -> bool:
	if a["grace"] > 0.0:
		return false
	a["grace"] = 0.5
	a["flash"] = time
	a["hp"] = maxi(a["hp"] - maxi(roundi(DAMAGE[what] * forces.get("threat", 1.0)), 1), 0)
	if a["hp"] > 0:
		events.append(["alleata_colpita", a["pos"], a["region"]])
	else:
		a["gone"] = time
		events.append(["alleata_abbattuta", a["pos"], a["region"]])
	return true


# --- Il varco ---

## La strada è libera: i nemici rimasti scappano, e davanti a noi si apre il varco.
func _open_gate() -> void:
	stage = Stage.GATE
	gate_since = time
	bullets.clear()
	beams.clear()
	for a in aliens:
		if a["charge"] >= 0.0:
			_charging -= 1
			a["charge"] = -1.0
	events.append(["varco", field / 2.0, null])


## Quanto si è avanti nell'attraversarlo, da 0 a 1 (0 prima, 1 dopo).
func gate_progress() -> float:
	return clampf((time - gate_since) / GATE_SECONDS, 0.0, 1.0) if gate_since >= 0.0 else 0.0


## A metà si passa di là: un attimo di respiro, e le squadre riparano quello che possono.
func _run_gate(dt: float) -> void:
	for a in aliens:
		a["pos"].y -= 260.0 * dt
	aliens = aliens.filter(func(a): return a["pos"].y > -40.0)
	if not beyond and gate_progress() >= 0.5:
		beyond = true
		aliens.clear()
		for i in alive_ships():
			var nav: Dictionary = ships[i]["nav"]
			nav["hp"] = mini(nav["hp"] + int(nav["max_hp"] * GATE_REPAIR), nav["max_hp"])
		bombs = mini(bombs + 1, BOMB_MAX)
		events.append(["oltre", field / 2.0, null])
	if gate_progress() >= 1.0:
		stage = Stage.WAVES
		_next_wave = time + 0.3


# --- Le navicelle ---

func _run_ship(i: int, dt: float) -> void:
	var s: Dictionary = ships[i]
	s["cool"] -= dt
	s["dash"] = maxf(s["dash"] - dt, 0.0)
	s["dash_cool"] = maxf(s["dash_cool"] - dt, 0.0)
	s["grace"] = maxf(s["grace"] - dt, 0.0)
	var breakdown: int = s["nav"].get("breakdown", TraumaManager.Breakdown.NONE)
	var by_hand := i == lead and not auto
	var goal_vel := Vector2.ZERO
	var fire := false
	if by_hand:
		goal_vel = _hand_velocity(s)
		fire = firing
	else:
		var plan := _pilot(i, s, dt)
		goal_vel = plan[0]
		fire = plan[1]
	if breakdown == TraumaManager.Breakdown.CATATONIA:
		goal_vel *= 0.45 if by_hand else 0.15        # il Pilota è altrove
		fire = fire and by_hand and int(time * 1.5) % 2 == 0
	elif breakdown == TraumaManager.Breakdown.BERSERK:
		fire = true
	if s["dash"] > 0.0:
		goal_vel = s["dash_dir"] * s["speed"] * DASH_SPEED
		s["vel"] = goal_vel
	s["vel"] = s["vel"].move_toward(goal_vel, 1500.0 * dt)
	s["pos"] += s["vel"] * dt
	s["pos"] = _inside(s["pos"])
	s["tilt"] = lerpf(s["tilt"], clampf(s["vel"].x / 200.0, -1.0, 1.0), 0.2)
	if fire and s["cool"] <= 0.0:
		_fire(i, s, 1.0 if i == lead else forces.get("wing", 0.4))


func _hand_velocity(s: Dictionary) -> Vector2:
	if move != Vector2.ZERO:
		return move.limit_length(1.0) * s["speed"]
	if pointer.x >= 0.0:
		var to: Vector2 = pointer - s["pos"]
		return Vector2.ZERO if to.length() < 1.5 else to.limit_length(12.0) / 12.0 * s["speed"] * 1.25
	return Vector2.ZERO


## I posti della formazione. Ogni compagno ha una corsia tutta sua accanto a chi guida e la
## segue: ci si muove dentro per mirare e per scansarsi, senza finire addosso agli altri
## (2026-12-28: prima ognuno inseguiva il suo bersaglio e si sovrapponevano di continuo).
func _form_up() -> void:
	_slots.clear()
	var wings := alive_ships().filter(func(k): return k != lead)
	if wings.is_empty() or not _alive(lead):
		return
	var at := clampf(ships[lead]["pos"].x, EDGE, field.x - EDGE)
	wings.sort_custom(func(a, b): return ships[a]["pos"].x < ships[b]["pos"].x)
	# Quanti a sinistra e quanti a destra: metà e metà, finché da una parte c'è posto
	var many := wings.size()
	if _on_left > many:
		_on_left = -1
	var best := -INF
	var left := 0
	for k in many + 1:
		var worth := minf(_lane_width(at - EDGE, k), _lane_width(field.x - EDGE - at, many - k)) \
			- 26.0 * absf(2 * k - many) + (14.0 if k == _on_left else 0.0)
		if worth > best:
			best = worth
			left = k
	_on_left = left
	for n in many:
		var to_left := n < left
		var rank := left - n if to_left else n - left + 1          # 1 = accanto a chi guida
		var width := _lane_width(at - EDGE, left) if to_left else _lane_width(field.x - EDGE - at, many - left)
		var off := SHIP_GAP / 2.0 + (rank - 0.5) * width
		_slots[wings[n]] = [at + (-off if to_left else off), maxf(0.0, (width - SHIP_GAP) / 2.0), rank]


func _lane_width(room: float, many: int) -> float:
	var widest := LANE_CLOSE if cover else LANE_WIDE
	return widest if many == 0 else minf(widest, room / many)


## Nessuna navicella sopra un'altra: chi è troppo vicino si scosta. Chi guida non viene mai
## spostato: sono i compagni a fargli posto.
func _keep_apart(dt: float) -> void:
	var up := alive_ships()
	for n in up.size():
		for m in range(n + 1, up.size()):
			var a: Dictionary = ships[up[n]]
			var b: Dictionary = ships[up[m]]
			var to: Vector2 = b["pos"] - a["pos"]
			var overlap := SHIP_GAP - 2.0 - to.length()
			if overlap <= 0.0:
				continue
			var way := to.normalized() if to.length() > 1.0 else Vector2(1, 0.4).normalized()
			var shift := minf(overlap, APART_SPEED * dt)
			if up[n] == lead:
				b["pos"] += way * shift
			elif up[m] == lead:
				a["pos"] -= way * shift
			else:
				a["pos"] -= way * shift / 2.0
				b["pos"] += way * shift / 2.0
	for i in up:
		ships[i]["pos"] = _inside(ships[i]["pos"])


func _inside(pos: Vector2) -> Vector2:
	return pos.clamp(Vector2(18, field.y * SHIP_HIGH), Vector2(field.x - 18, field.y - SHIP_LOW))


## Dove deve stare adesso un compagno: il suo posto nella V, più lo scarto deciso per mirare.
## Se il posto è dall'altra parte di chi guida ci passa davanti o dietro, mai attraverso.
func _in_formation(i: int, s: Dictionary) -> Vector2:
	var slot: Array = _slots[i]
	var head: Vector2 = ships[lead]["pos"]
	var goal := Vector2(slot[0] + s["off"], maxf(head.y, field.y * 0.62) + V_STEP * slot[2])
	if s["away"] > 0.0:
		goal.y = field.y - SHIP_LOW
	var gap: float = s["pos"].x - head.x
	if signf(slot[0] - head.x) != signf(gap) and absf(s["pos"].y - head.y) < SHIP_GAP + 8.0 or absf(gap) < SHIP_GAP * 0.7:
		var behind := head.y + SHIP_GAP + 6.0
		goal.y = behind if behind <= field.y - SHIP_LOW else head.y - SHIP_GAP - 6.0
	return goal.clamp(Vector2(EDGE, field.y * 0.45), Vector2(field.x - EDGE, field.y - SHIP_LOW))


## Il pilota automatico: resta in fila col bersaglio e si scansa dai colpi (tanto meglio
## quanto è bravo). I compagni lo fanno restando nel loro posto in formazione.
func _pilot(i: int, s: Dictionary, dt: float) -> Array:
	var wing := _slots.has(i)
	s["think"] -= dt
	if s["think"] <= 0.0:
		s["think"] = lerpf(0.34, 0.14, s["skill"])
		var lane: float = _slots[i][0] if wing else field.x / 2.0
		var goal := Vector2(lane, field.y * HEIGHT)
		var prey := _prey(s, lane)
		if prey.x >= 0.0:
			goal.x = prey.x
		# i colpi in arrivo spingono via
		var push := 0.0
		for b in bullets:
			var d: Vector2 = s["pos"] - b["pos"]
			if d.length() < 66.0 and b["vel"].dot(d) > 0.0 and not b.get("ghost", false):
				push += (signf(d.x) if absf(d.x) > 0.5 else 1.0) * (1.0 - d.length() / 66.0) * 95.0
		for b in beams:
			if absf(s["pos"].x - b["x"]) < 26.0:
				push += (signf(s["pos"].x - b["x"]) if absf(s["pos"].x - b["x"]) > 0.5 else 1.0) * 60.0
		for a in aliens:
			var d: Vector2 = s["pos"] - a["pos"]
			if d.length() < 52.0 and not a["ghost"]:
				push += (signf(d.x) if absf(d.x) > 0.5 else 1.0) * 60.0
		goal.x += push * s["skill"]
		for d in drops:
			if i == lead and absf(push) < 10.0 and d["pos"].distance_to(s["pos"]) < 90.0:
				goal = d["pos"]
		s["goal"] = goal.clamp(Vector2(EDGE, field.y * 0.5), Vector2(field.x - EDGE, field.y - SHIP_LOW))
		if wing:
			# per schivare può sconfinare un poco
			var reach: float = _slots[i][1] + (DODGE_REACH if absf(push) > 20.0 else 0.0)
			s["off"] = clampf(goal.x - lane, -reach, reach)
	if wing:
		s["goal"] = _in_formation(i, s)
	s["away"] = maxf(s["away"] - dt, 0.0)
	if i == lead and bombs > 0 and stage != Stage.GATE and (bullets.size() > 14 or aliens.size() >= 6 and time - wave_started > 4.0):
		bomb()
	var to: Vector2 = s["goal"] - s["pos"]
	var speed: float = s["speed"] * lerpf(0.55, 0.95, s["skill"])
	if wing:          # chi è rimasto indietro accelera per riprendere il posto
		speed = lerpf(speed, s["speed"] * 1.2, clampf((to.length() - 20.0) / 60.0, 0.0, 1.0))
	return [Vector2.ZERO if to.length() < 3.0 else to.limit_length(14.0) / 14.0 * speed, s["away"] <= 0.0 and (not aliens.is_empty() or stage == Stage.MOTHER)]


## Il bersaglio più comodo da raggiungere restando nella propria corsia.
func _prey(s: Dictionary, lane: float) -> Vector2:
	var best := Vector2(-1, -1)
	var best_cost := INF
	for a in aliens:
		if a["ghost"] or a["pos"].y < 0.0 or a["pos"].y > s["pos"].y - 20.0:
			continue
		var at := weak_point(a, s["pos"])
		var cost := absf(at.x - s["pos"].x) + absf(at.x - lane) * 0.5
		if a["kind"] == "volanti":      # passano in fretta: si mira un po' avanti
			at.x += a["side"] * 26.0
		if cost < best_cost:
			best_cost = cost
			best = at
	if stage == Stage.MOTHER and mother.get("state", "") in ["torrette", "nucleo"]:
		for p in mother["parts"]:
			if p["hp"] <= 0.0 or (p["core"] and mother["state"] == "torrette"):
				continue
			var at := part_pos(p)
			var cost := absf(at.x - s["pos"].x) + absf(at.x - lane) * 0.4
			if cost < best_cost:
				best_cost = cost
				best = at
	return best


func _fire(i: int, s: Dictionary, share: float) -> void:
	var w: Dictionary = WEAPONS[s["weapon"]]
	var berserk: bool = s["nav"].get("breakdown", 0) == TraumaManager.Breakdown.BERSERK
	s["cool"] = w["every"] / (1.4 if berserk else 1.0)
	if i == lead:
		count["spari"] += 1
	var level := power if i == lead else mini(power, 2)
	var dmg: float = w["damage"] * s["power"] * share * (1.0 + POWER_STEP * (level - 1)) * (forces.get("cold_fire", 1.0) if time < forces.get("cold_until", 0.0) else 1.0)
	var nose: Vector2 = s["pos"] + Vector2(0, -16)
	var up: Vector2 = Vector2.UP * w["speed"]
	match w["id"]:
		"gemelli":
			for side in ([-1, 1] if level < 3 else [-1.8, -0.6, 0.6, 1.8]):
				_shot(nose + Vector2(side * 5.0, 4), up, dmg if level < 3 else dmg * 0.62, "gemelli", i)
		"ventaglio":
			for k in ([-1, 0, 1] if level < 3 else [-2, -1, 0, 1, 2]):
				_shot(nose, up.rotated(k * 0.17), dmg if level < 3 else dmg * 0.75, "ventaglio", i)
		"perforante":
			_shot(nose, up, dmg, "perforante", i)
		"ricerca":
			for side in [-1, 1]:
				_shot(nose + Vector2(side * 9.0, 8), up.rotated(side * 0.5), dmg * 0.62, "ricerca", i)
		"onda":
			_shot(nose, up, dmg, "onda", i)
	events.append(["sparo", nose, [i, w["id"]]])


func _shot(at: Vector2, vel: Vector2, dmg: float, kind: String, ship: int) -> void:
	shots.append({ "pos": at, "vel": vel, "damage": dmg, "kind": kind, "ship": ship, "hit": [], "born": time, "dead": false })


## Mezza larghezza di un colpo: l'onda si allarga mentre vola.
func shot_reach(shot: Dictionary) -> float:
	match shot["kind"]:
		"onda":
			return minf(12.0 + (time - shot["born"]) * 26.0, 34.0)
		"perforante":
			return 4.0
	return 3.0


func _move_shots(dt: float) -> void:
	for s in shots:
		if s["kind"] == "ricerca":
			var prey := _nearest(s["pos"])
			if prey.x >= -90.0:
				var wanted: Vector2 = (prey - s["pos"]).normalized() * WEAPONS[3]["speed"]
				s["vel"] = s["vel"].move_toward(wanted, 720.0 * dt)
		s["pos"] += s["vel"] * dt
		var reach := shot_reach(s)
		if s["kind"] == "onda":
			for b in bullets:
				if absf(b["pos"].x - s["pos"].x) < reach and absf(b["pos"].y - s["pos"].y) < 7.0:
					b["life"] = 0.0
					events.append(["cancella", b["pos"], null])
		for b in bullets:      # le mine si possono far scoppiare
			if b["kind"] == "mina" and b["life"] > 0.0 and b["pos"].distance_to(s["pos"]) < b["r"] + reach + 2.0:
				b["life"] = 0.0
				s["dead"] = s["kind"] != "onda" and s["kind"] != "perforante"
				events.append(["mina", b["pos"], null])
		if s["dead"]:
			continue
		for a in aliens:
			if a["ghost"] or a["hp"] <= 0.0 or a["id"] in s["hit"] or a["pos"].y < -8.0:
				continue
			var wide := size_of(a["kind"])
			if absf(a["pos"].x - s["pos"].x) < wide.x + reach - 2.0 and absf(a["pos"].y - s["pos"].y) < wide.y:
				_hit_alien(a, s["damage"], s["kind"] == "perforante", s)
				if s["ship"] == lead:
					count["centri"] += 1
				if s["kind"] in ["perforante", "onda"]:
					s["hit"].append(a["id"])
				else:
					s["dead"] = true
					break
		if not s["dead"] and stage == Stage.MOTHER:
			_hit_mother(s, reach)
	shots = shots.filter(func(s): return not s["dead"] and s["pos"].y > -30.0 and s["pos"].x > -30.0 and s["pos"].x < field.x + 30.0 and s["pos"].y < field.y + 20.0)


func _nearest(at: Vector2) -> Vector2:
	var best := Vector2(-99, -99)
	var best_d := INF
	for a in aliens:
		var spot := weak_point(a, at)
		if not a["ghost"] and a["pos"].y > -4.0 and spot.distance_squared_to(at) < best_d:
			best_d = spot.distance_squared_to(at)
			best = spot
	if stage == Stage.MOTHER:
		for p in mother["parts"]:
			var pos := part_pos(p)
			if p["hp"] > 0.0 and (not p["core"] or mother["state"] == "nucleo") and pos.distance_squared_to(at) < best_d:
				best_d = pos.distance_squared_to(at)
				best = pos
	return best


## Un alieno colpito: la corazza davanti dimezza i colpi normali. Lo scafo di un Colosso non sente niente
## finché ha dei cannoni: il colpo finisce sul più vicino (una salva li prende tutti).
func _hit_alien(a: Dictionary, dmg: float, pierce := false, shot := {}) -> void:
	var guns := guns_of(a)
	if not guns.is_empty():
		if not shot.is_empty():
			guns.sort_custom(func(x, y): return absf(a["pos"].x + x["at"].x - shot["pos"].x) < absf(a["pos"].x + y["at"].x - shot["pos"].x))
			guns = [guns[0]]
		for g in guns:
			_hit_gun(a, g, dmg * forces.get("dodge", 1.0))
		return
	var armor: float = 1.0 if pierce else ALIENS[a["kind"]].get("armor", 1.0)
	a["hp"] -= dmg * armor * forces.get("dodge", 1.0)
	a["flash"] = time
	a["hurt"] = time
	events.append(["centro", shot.get("pos", a["pos"]), armor < 1.0])
	if a["hp"] <= 0.0:
		count["abbattuti"] += 1
		if a["charge"] >= 0.0:
			_charging -= 1
		events.append(["esplode", a["pos"], a["kind"]])
		if a["kind"] not in ["uovo", "piccolo"]:
			_drop(a)


func _hit_gun(a: Dictionary, gun: Dictionary, dmg: float) -> void:
	var at: Vector2 = a["pos"] + gun["at"]
	gun["hp"] -= dmg
	gun["flash"] = time
	a["hurt"] = time
	events.append(["centro", at, false])
	if gun["hp"] > 0.0:
		return
	gun["hp"] = 0.0
	events.append(["torretta", at, null])
	if rng.randf() < 0.35:
		drops.append({ "pos": at, "vel": Vector2(0, 34), "kind": "rottame", "born": time, "value": forces.get("scrap", 2) })


# --- Capsule e rottami ---

## Ogni ondata lascia almeno una capsula utile; il resto sono rottami, cioè Leghe.
func _drop(a: Dictionary) -> void:
	var kind := ""
	if wave > _gifted:
		_gifted = wave
		kind = "potenza" if power < POWER_MAX else ["scudo", "missili"][rng.randi() % 2]
	else:
		var roll := rng.randf()
		var hurt: bool = _alive(lead) and ships[lead]["nav"]["hp"] < ships[lead]["nav"]["max_hp"] * 0.5
		if roll < (0.16 if hurt else 0.06):
			kind = "riparo"
		elif roll < 0.24:
			kind = ["scudo", "missili"][rng.randi() % 2]
		elif roll < 0.7:
			kind = "rottame"
	if kind != "":
		drops.append({ "pos": a["pos"], "vel": Vector2(rng.randf_range(-14, 14), 34.0), "kind": kind, "born": time,
			"value": forces.get("scrap", 2) })


func _move_drops(dt: float) -> void:
	for d in drops:
		d["pos"] += d["vel"] * dt
		d["pos"].x = clampf(d["pos"].x, 10.0, field.x - 10.0)
		if stage == Stage.OVER and result == "sconfitta":
			continue
		for i in alive_ships():
			var s: Dictionary = ships[i]
			var gap: float = d["pos"].distance_to(s["pos"])
			if i == lead and gap < 58.0:          # quelle vicine si lasciano attirare
				d["pos"] = d["pos"].move_toward(s["pos"], 130.0 * dt)
			if gap < 16.0 and (i == lead or d["kind"] == "rottame"):
				_take(i, d)
				d["kind"] = ""
				break
	drops = drops.filter(func(d): return d["kind"] != "" and d["pos"].y < field.y + 16.0)


func _take(i: int, d: Dictionary) -> void:
	var s: Dictionary = ships[i]
	match d["kind"]:
		"potenza":
			power = mini(power + 1, POWER_MAX)
		"scudo":
			s["bubble"] = mini(s["bubble"] + 1, BUBBLE_MAX + forces.get("extra_bubble", 0))
		"riparo":
			s["nav"]["hp"] = mini(s["nav"]["hp"] + REPAIR, s["nav"]["max_hp"])
		"missili":
			bombs = mini(bombs + 1, BOMB_MAX)
		"rottame":
			scraps += d["value"]
	events.append(["presa", d["pos"], d["kind"]])


# --- Comandi speciali del giocatore ---

## Scatto: per un attimo la navicella è velocissima e i colpi le passano attraverso.
func dash() -> bool:
	if stage == Stage.OVER or not _alive(lead):
		return false
	var s: Dictionary = ships[lead]
	if s["dash_cool"] > 0.0:
		return false
	var dir := move
	if dir == Vector2.ZERO and pointer.x >= 0.0 and pointer.distance_to(s["pos"]) > 8.0:
		dir = pointer - s["pos"]
	if dir == Vector2.ZERO:
		dir = Vector2(signf(s["vel"].x) if absf(s["vel"].x) > 5.0 else (1.0 if s["pos"].x < field.x / 2.0 else -1.0), 0)
	s["dash_dir"] = dir.normalized()
	s["dash"] = DASH_TIME
	s["dash_cool"] = DASH_COOLDOWN
	events.append(["scatto", s["pos"], lead])
	return true


## Sbarramento: una salva di missili davanti alla navicella; cancella anche i colpi nemici.
func bomb() -> bool:
	if stage == Stage.OVER or bombs <= 0 or not _alive(lead):
		return false
	bombs -= 1
	var at: Vector2 = ships[lead]["pos"] + Vector2(0, -95)
	at.y = maxf(at.y, field.y * 0.22)
	bullets = bullets.filter(func(b): return b["pos"].distance_to(at) > BOMB_RADIUS * 1.25)
	beams.clear()
	for a in aliens:
		if a["hp"] > 0.0 and a["pos"].distance_to(at) <= BOMB_RADIUS:
			_hit_alien(a, BOMB_DAMAGE * ships[lead]["power"], true)
	if stage == Stage.MOTHER:
		for p in mother["parts"]:
			if part_pos(p).distance_to(at) <= BOMB_RADIUS + 12.0:
				_hit_part(p, BOMB_DAMAGE * ships[lead]["power"])
	events.append(["sbarramento", at, lead])
	return true


## Passa ai comandi della prossima navicella ancora in volo. Con una sola navicella
## (Titano, Modulare) cambia l'arma. Ritorna false se non c'è niente da cambiare.
func switch_ship(to := -1) -> bool:
	if stage == Stage.OVER:
		return false
	var alive := alive_ships()
	if alive.is_empty():
		return false
	if ships.size() == 1:
		ships[0]["weapon"] = to if to >= 0 and to < WEAPONS.size() else (ships[0]["weapon"] + 1) % 3
		events.append(["cambio", ships[0]["pos"], 0])
		return true
	var next := to
	if to < 0:
		next = alive[0]
		for i in alive:
			if i > lead:
				next = i
				break
	if not _alive(next) or next == lead:
		return false
	lead = next
	ships[lead]["grace"] = maxf(ships[lead]["grace"], 0.8)
	events.append(["cambio", ships[lead]["pos"], lead])
	return true


func toggle_cover() -> void:
	cover = not cover
	events.append(["ordine", ships[lead]["pos"] if _alive(lead) else field / 2.0, cover])


## Un compagno si tira indietro per un po' (disobbedienza).
func hold_back(i: int, seconds := 6.0) -> void:
	if _alive(i) and i != lead:
		ships[i]["away"] = seconds


# --- La nave madre ---

func _call_mother() -> void:
	stage = Stage.MOTHER
	var parts := []
	var toughness: float = forces.get("toughness", 1.0) * forces.get("mother_scale", 1.0)
	for t in TURRETS:
		parts.append({ "at": t, "hp": TURRET_HP * toughness, "max_hp": TURRET_HP * toughness, "core": false, "flash": -9.0, "gone": -1.0,
			"fire_at": 0.0, "charge": -1.0 })
	parts.append({ "at": CORE, "hp": CORE_HP * toughness, "max_hp": CORE_HP * toughness, "core": true, "flash": -9.0, "gone": -1.0,
		"fire_at": 0.0, "charge": -1.0 })
	mother = { "state": "arriva", "since": time, "parts": parts, "y": -128.0, "turn": 0 }
	events.append(["nave_madre", field / 2.0, null])
	drops.append({ "pos": Vector2(field.x / 2.0, -10), "vel": Vector2(0, 40), "kind": "missili", "born": time, "value": 0 })


func mother_pos() -> Vector2:
	return Vector2((field.x - MOTHER_SIZE.x) / 2.0 + sin(time * 0.35) * 22.0, mother.get("y", -210.0))


func part_pos(p: Dictionary) -> Vector2:
	return mother_pos() + p["at"]


## Quanto resta prima che la nave madre sganci comunque il mostro (secondi).
func mother_left() -> float:
	return maxf(MOTHER_SECONDS - (time - mother.get("since", time)), 0.0)


func _run_mother(dt: float) -> void:
	var m := mother
	var t: float = time - m["since"]
	match m["state"]:
		"arriva":
			m["y"] = move_toward(m["y"], MOTHER_Y, 95.0 * dt)
			if m["y"] >= MOTHER_Y:
				m["state"] = "torrette"
				for k in m["parts"].size():
					m["parts"][k]["fire_at"] = time + 0.8 + k * 0.7
		"torrette", "nucleo":
			if m["state"] == "torrette" and m["parts"].filter(func(p): return not p["core"] and p["hp"] > 0.0).is_empty():
				m["state"] = "nucleo"
				m["parts"][-1]["fire_at"] = time + 1.0
				events.append(["nucleo", part_pos(m["parts"][-1]), null])
			for k in m["parts"].size():
				_turret_fire(m["parts"][k], k)
			if t > MOTHER_SECONDS:
				_finish("vittoria")
				events.append(["sgancio", part_pos(m["parts"][-1]), null])


## Le torrette sparano a turno, ognuna a modo suo; il nucleo scoperto fa girare i colpi.
func _turret_fire(p: Dictionary, k: int) -> void:
	if p["hp"] <= 0.0 or (p["core"] and mother["state"] != "nucleo"):
		return
	if p["charge"] >= 0.0:
		if time - p["charge"] < CHARGE_TIME:
			return
		p["charge"] = -1.0
		var at := part_pos(p) + Vector2(0, 8)
		if p["core"]:
			mother["turn"] += 1
			if mother["turn"] % 3 == 0:
				var there := _aim_at(tender_flying() and rng.randf() < TENDER_AIM)
				for j in 3:
					_bullet(at, (there - at).normalized().rotated((j - 1) * 0.2), 1.1, "grande")
			else:
				for j in 9:
					_bullet(at, Vector2.DOWN.rotated((j - 4) * 0.36 + sin(mother["turn"] * 1.7) * 0.18), 0.72, "colpo")
		elif k in [0, 3]:
			for j in 3:
				_bullet(at, (_aim_at() - at).normalized().rotated((j - 1) * 0.26), 0.85, "colpo")
		else:
			_bullet(at, (_aim_at(tender_flying() and rng.randf() < TENDER_AIM) - at).normalized(), 1.25, "colpo")
		events.append(["sparo_nemico", at, "torretta"])
	elif time >= p["fire_at"] and forces.get("silent_until", 0.0) <= time:
		p["charge"] = time
		p["fire_at"] = time + (1.9 if p["core"] else 3.2) * forces.get("calm", 1.0)


func _hit_mother(s: Dictionary, reach: float) -> void:
	if mother["state"] == "arriva":
		return
	for k in mother["parts"].size():
		var p: Dictionary = mother["parts"][k]
		if p["hp"] <= 0.0 or -k - 1 in s["hit"]:
			continue
		var r := 21.0 if p["core"] else 13.0
		var at := part_pos(p)
		if absf(at.x - s["pos"].x) > r + reach or absf(at.y - s["pos"].y) > r:
			continue
		if p["core"] and mother["state"] == "torrette":
			events.append(["scudo_madre", s["pos"], null])     # finché ci sono torrette il nucleo è protetto
		else:
			_hit_part(p, s["damage"])
			if s["ship"] == lead:
				count["centri"] += 1
		if s["kind"] in ["perforante", "onda"]:
			s["hit"].append(-k - 1)
		else:
			s["dead"] = true
		return


func _hit_part(p: Dictionary, dmg: float) -> void:
	if p["hp"] <= 0.0 or (p["core"] and mother["state"] != "nucleo"):
		return
	p["hp"] -= dmg
	p["flash"] = time
	events.append(["centro", part_pos(p), false])
	if p["hp"] > 0.0:
		return
	p["hp"] = 0.0
	p["gone"] = time
	events.append(["torretta" if not p["core"] else "nucleo_rotto", part_pos(p), null])
	if p["core"]:
		core_broken = true
		_finish("vittoria")
	else:
		drops.append({ "pos": part_pos(p), "vel": Vector2(0, 40), "kind": "rottame" if rng.randf() < 0.7 else "riparo", "born": time,
			"value": forces.get("scrap", 2) * 2 })


## A partita finita le navicelle rallentano dove sono (poi le porta via la scena).
func _coast(s: Dictionary, dt: float) -> void:
	s["vel"] = s["vel"].move_toward(Vector2.ZERO, 300.0 * dt)
	s["pos"] = (s["pos"] + s["vel"] * dt).clamp(Vector2(18, 0), field - Vector2(18, SHIP_LOW))


## Gioca la partita fino in fondo col Pilota automatico (test, simulatore). max_seconds
## evita partite infinite (l'assalto finale dura il doppio).
func play_auto(max_seconds := 0.0) -> String:
	auto = true
	if max_seconds <= 0.0:
		max_seconds = 280.0 if gate_at > 0 else 150.0
	while stage != Stage.OVER and time < max_seconds:
		_tick(STEP * 2.0)
		events.clear()
	return result
