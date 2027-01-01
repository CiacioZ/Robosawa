# live_show.gd - La Sala trasmissioni e gli scontri in diretta TV (2027-01-01)
# Quando suona l'allarme si decide se mandare in onda lo scontro (GameState.attack["live"]). In diretta si gioca
# per intero, e il pubblico guarda. Gli Ascolti, da 0 a 100, salgono con un bel colpo di un'arma che non si vedeva
# da un po', con una buona difesa, se si rompe una parte del mostro e se si chiude col Colpo Finale; scendono da
# soli un po' a ogni scambio, e molto con la stessa arma due volte di fila o con «Difesa totale». Alla fine (finish):
# - vinto: gli Ascolti diventano Fondi, e il Panico cala in tutto il mondo;
# - perso: l'hanno visto tutti, e il Panico sale in ogni regione;
# - l'hanno visto anche gli alieni: il prossimo mostro è preparato contro l'arma usata di più.
# Se intanto la Sala resta al buio, o le crolla l'antenna, la diretta salta: niente Fondi e niente Panico.
# La trasmissione in corso sta in CombatManager.live:
#   { on: ancora in onda, rating, recent: le ultime mosse, used: { arma: quante volte }, hit: quanto è riuscito
#     l'ultimo colpo (da 0 a 1), note e delta: l'ultimo cambio degli Ascolti, turn: quanti cambi finora }
class_name LiveShow
extends RefCounted

# --- Gli Ascolti ---
const START := 10.0              # i curiosi
const SORTIE := 8.0              # in più se dalla Sortita tornano tutte le navicelle
const DOCKING := 6.0             # in più per un Aggancio perfetto
const FADE := -2.0               # a ogni mossa qualcuno cambia canale: bisogna dare spettacolo
const SHOT := 10.0               # un colpo perfetto con un'arma che non si vedeva da un po'…
const MEMORY := 3
const SEEN := 0.5                # …uno con un'arma vista negli ultimi tre scambi vale la metà…
const AGAIN := -6.0              # …e la stessa di prima annoia
const DULL := -3.0               # «Difesa totale», o riparare un guasto (BORING)
const BORING := ["raffredda", "ripara", "scudo_energetico", "manovra_evasiva"]
const SPECIAL := 6.0             # una mossa speciale della Tesi, o l'Arma a Chiamata
const PARRY := 10.0              # una difesa tutta perfetta
const BLOCK := 0.4               # quanto vale un colpo solo parato
const BROKEN := 3.0              # una parte del mostro distrutta
const FINALE := 5.0              # il Colpo Finale…
const FINALE_HIT := 12.0         # …e quanto in più se è perfetto
const BREATHLESS := 1.3          # col Robot allo stremo il pubblico trattiene il fiato: tutto quello che sale, sale di più
const BREATHLESS_AT := 0.3

# --- Com'è andata ---
## Fondi con gli Ascolti al massimo: PRIZE più PRIZE_PER_LEVEL a livello del mostro, e una fetta in più per ogni
## livello della Sala oltre il primo
const PRIZE := 45
const PRIZE_PER_LEVEL := 5
const ROOM_BONUS := 0.25
const WIN_PANIC := -5            # in ogni regione
const LOSS_PANIC := 10
## Danni dell'arma che il mostro ha visto in TV
const EXPECTED := 0.6
## Il primo scontro della partita è solo un'avanguardia: non c'è niente da mandare in onda
const MIN_FIGHTS := 1


static func blank() -> Dictionary:
	return { "ready_for": "", "last": {} }


static func state() -> Dictionary:
	return GameState.tv


# --- La stanza ---

## La Sala trasmissioni (null se non c'è): ne basta una.
static func room() -> RoomData:
	if GameState.base_graph == null:
		return null
	for r: RoomData in GameState.base_graph.nodes.values():
		if r.type == RoomData.RoomType.SALA_TRASMISSIONI:
			return r
	return null


## Perché dalla Sala non parte nessun segnale ("" se parte). Vale anche a scontro cominciato.
static func signal_error() -> String:
	var studio := room()
	if studio == null:
		return "Serve una Sala Trasmissioni"
	if not studio.is_active or not studio.powered:
		return "La Sala Trasmissioni è al buio"
	if studio.flooded or studio.breached or studio.infested or studio.invaded:
		return "La Sala Trasmissioni è fuori uso"
	if LaunchBays.is_broken(studio):
		return "L'antenna è crollata: la rimette su un Manutentore"
	return ""


## Perché questo scontro non può andare in onda ("" se può).
static func error() -> String:
	var why := signal_error()
	if why != "":
		return why
	if not StaffRules.is_staffed(room()):
		return "Alla regia non c'è nessuno: serve un Tecnico di Laboratorio"
	if GameState.attack.get("final", false):
		return "L'assalto finale non si manda in TV"
	if FightPlan.fights_fought() < MIN_FIGHTS:
		return "È solo un'avanguardia: non c'è niente da vedere"
	return ""


## Si è scelto di andare in onda in questo allarme, e si può ancora.
static func is_chosen() -> bool:
	return GameState.attack.get("live", false) and error() == ""


static func choose(on: bool) -> void:
	if WorldManager.is_alarm():
		GameState.attack["live"] = on


## Fondi con gli Ascolti al massimo, contro un mostro di questo livello.
static func prize(level: int) -> int:
	var studio := room()
	return roundi((PRIZE + PRIZE_PER_LEVEL * level) * (1.0 + ROOM_BONUS * ((studio.level if studio != null else 1) - 1)))


# --- In onda ---

static func start() -> Dictionary:
	return { "on": true, "rating": START, "recent": [], "used": {}, "hit": 0.5, "note": "", "delta": 0.0, "turn": 0 }


static func is_on_air(live: Dictionary) -> bool:
	return live.get("on", false)


static func rating(live: Dictionary) -> int:
	return roundi(live.get("rating", 0.0))


## Il segnale se n'è andato: da qui in poi non conta più niente.
static func cut(live: Dictionary) -> void:
	live["on"] = false


static func _move(live: Dictionary, delta: float, note: String) -> void:
	if not is_on_air(live) or delta == 0.0:
		return
	var robot: RobotData = GameState.robot
	if delta > 0.0 and robot != null and float(robot.hp) / maxi(robot.max_hp, 1) < BREATHLESS_AT:
		delta *= BREATHLESS
	var before: float = live["rating"]
	live["rating"] = clampf(before + delta, 0.0, 100.0)
	live["delta"] = live["rating"] - before
	live["note"] = note
	live["turn"] += 1


## Finita la Sortita: share, quante navicelle sono ancora in volo (da 0 a 1).
static func on_sortie(live: Dictionary, share: float) -> void:
	_move(live, SORTIE * share, "che Sortita!" if share >= 1.0 else "la Sortita")


## Finito l'Aggancio. quality: da 0 a 1.
static func on_docking(live: Dictionary, quality: float) -> void:
	_move(live, DOCKING * quality, "Aggancio perfetto" if quality > 0.9 else "l'Aggancio")


## Che effetto farebbe questa mossa: 1 è una novità, 0 un'arma già vista da poco, -1 annoia.
static func appeal(live: Dictionary, command: String) -> int:
	if command in BORING:
		return -1
	if not _is_common(command):
		return 1
	var recent: Array = live["recent"]
	return 1 if command not in recent else -1 if recent[-1] == command else 0


## Una delle armi che si possono usare più volte: quelle che gli alieni imparano a conoscere.
static func _is_common(command: String) -> bool:
	return DuelData.WEAPONS.has(command) and command != "arma_a_chiamata"


## Una mossa del Robot. hit: quanto è riuscito il colpo, da 0 a 1.
static func on_move(live: Dictionary, command: String, hit := 0.5) -> void:
	if not is_on_air(live):
		return
	live["hit"] = clampf(hit, 0.0, 1.0)
	var liked := appeal(live, command)
	if _is_common(command):
		live["used"][command] = live["used"].get(command, 0) + 1
		if liked < 0:
			_move(live, FADE + AGAIN, "stessa arma")
		elif liked == 0:
			_move(live, FADE + SHOT * SEEN * live["hit"], "arma già vista")
		else:
			_move(live, FADE + SHOT * live["hit"], "che colpo!" if live["hit"] >= 0.8 else "cambio d'arma")
	elif liked < 0:
		_move(live, FADE + DULL, "che noia")
	elif command != "colpo_finale" and command != "colpo_annullato":
		_move(live, FADE + SPECIAL, "mossa speciale")
	var recent: Array = live["recent"]
	recent.append(command)
	while recent.size() > MEMORY:
		recent.pop_front()


## Il mostro ha attaccato: perfect colpi parati alla perfezione e blocked soltanto parati, su total.
static func on_defense(live: Dictionary, perfect: int, blocked: int, total: int) -> void:
	var share := (perfect + BLOCK * blocked) / maxi(total, 1)
	_move(live, PARRY * share, "che difesa!" if share >= 0.8 else "parata")


static func on_break(live: Dictionary) -> void:
	_move(live, BROKEN, "un pezzo in meno")


static func on_finale(live: Dictionary) -> void:
	_move(live, FINALE + FINALE_HIT * live.get("hit", 0.5), "COLPO FINALE!")


## L'arma usata di più ("" se nessuna); a parità, l'ultima usata.
static func favourite(live: Dictionary) -> String:
	var used: Dictionary = live.get("used", {})
	var best := ""
	for id: String in used:
		if best == "" or used[id] > used[best] or (used[id] == used[best] and id in live["recent"] and best not in live["recent"]):
			best = id
	return best


## Lo scontro è finito: Fondi o Panico, e che cosa hanno imparato gli alieni. level: del mostro battuto (o no).
## Ritorna { lines: per il resoconto, funds }. Chiamarla dopo che il mondo ha fatto i suoi conti.
static func finish(live: Dictionary, victory: bool, level: int) -> Dictionary:
	state()["ready_for"] = ""        # chi si era preparato ha già combattuto
	var result := { "lines": [] as Array[String], "funds": 0 }
	if live.is_empty():
		return result
	if not is_on_air(live):
		result["lines"].append("📡 La diretta si è interrotta a metà: niente incasso.")
		return result
	var seen := rating(live)
	if victory:
		result["funds"] = roundi(prize(level) * seen / 100.0)
		GameState.resources["fondi"] += result["funds"]
	for id: String in GameState.regions:
		WorldManager.modify_panic(id, WIN_PANIC if victory else LOSS_PANIC, "dirette")
	result["lines"].append("📡 In diretta: Ascolti %d%%. %s" % [seen, "+%d💰 tra sponsor e robottini, e Panico −%d in tutto il mondo." % [result["funds"], -WIN_PANIC]
		if victory else "Ti hanno visto perdere tutti: Panico +%d in ogni regione." % LOSS_PANIC])
	var weapon := favourite(live)
	if weapon != "":
		state()["ready_for"] = weapon
		result["lines"].append("📺 L'hanno visto anche gli alieni: il prossimo mostro arriva preparato contro %s." % Armory.article(weapon))
	state()["last"] = { "rating": seen, "funds": result["funds"], "won": victory }
	var stats: Dictionary = GameState.stats
	stats["shows"] = int(stats.get("shows", 0)) + 1
	stats["show_funds"] = int(stats.get("show_funds", 0)) + result["funds"]
	GameState.resources_changed.emit()
	return result


## Quanto fa un'arma contro un mostro che l'ha vista in TV.
static func surprise(encounter: Dictionary, command: String) -> float:
	return EXPECTED if command != "" and encounter.get("ready_for", "") == command else 1.0


# --- Partite salvate ---

static func from_save(data: Dictionary) -> Dictionary:
	var result := blank()
	if DuelData.WEAPONS.has(data.get("ready_for", "")):
		result["ready_for"] = data["ready_for"]
	var last: Dictionary = data.get("last", {})
	if last.has("rating"):
		result["last"] = { "rating": int(last["rating"]), "funds": int(last.get("funds", 0)), "won": bool(last.get("won", true)) }
	return result


# --- In parole ---

## Per la scheda della Sala e il pannello del Robot: che cosa c'è in gioco.
static func stakes() -> String:
	return "Se vinci, fino a %d💰 secondo gli Ascolti, e Panico −%d ovunque. Se perdi, Panico +%d in ogni regione." % [
		prize(EnemyManager.current_level()), -WIN_PANIC, LOSS_PANIC]


## Per la scheda della stanza: se è pronta, l'antenna, com'è andata l'ultima volta e che cosa sanno gli alieni.
static func describe() -> String:
	var studio := room()
	var why := signal_error()
	var lines: Array[String] = ["📡 %s." % why if why != "" else "📡 Pronta a trasmettere. " + stakes()]
	lines.append("Antenna: %s · HP %d/%d%s" % ["direttamente fuori" if studio.shaft.get("length", 0) == 0 else "alta 1 casella" if studio.shaft["length"] == 1 else "alta %d caselle" % studio.shaft["length"],
		studio.shaft["hp"], studio.shaft["max_hp"], "\n💥 CROLLATA: la rimette su un Manutentore che non ha altro da fare (%d%%)" % (100 * studio.shaft.get("mend", 0) / studio.shaft["max_hp"]) if LaunchBays.is_broken(studio) else ""])
	lines.append(last_text())
	if warning() != "":
		lines.append(warning() + ".")
	return "\n".join(lines)


static func last_text() -> String:
	var last: Dictionary = state()["last"]
	if last.is_empty():
		return "Non è ancora andata in onda nessuna diretta."
	return "L'ultima diretta: Ascolti %d%%, %s." % [last["rating"], "+%d💰" % last["funds"] if last["won"] else "ma è finita male"]


## «Ha visto la diretta: è preparato contro la Lama Stellare», vuoto se nessuno ha visto niente.
static func warning() -> String:
	var weapon: String = state()["ready_for"]
	return "" if weapon == "" else "📺 Il prossimo mostro ha visto la diretta: contro di lui %s fa il %d%% in meno" % [Armory.article(weapon), roundi((1.0 - EXPECTED) * 100)]
