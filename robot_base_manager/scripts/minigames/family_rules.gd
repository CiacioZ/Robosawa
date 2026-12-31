# family_rules.gd - Le famiglie che cambiano che cosa si può colpire, e quando (2026-12-31)
#  Volanti  in aria ci arrivano solo certe armi (DuelData.WEAPONS "air"). Cadono se gli si rompono
#           le ali, se si para alla perfezione una picchiata, o con l'Arpione: restano a terra tre
#           scambi, poi riprendono il volo.
#  Covata   finché ci sono i piccoli alla madre arriva metà di ogni colpo, e a fine scambio mordono:
#           i morsi non si parano. Dal nido ne nascono altri ogni tre scambi, finché non si rompe.
#  Colossi  si arriva prima alle zampe, poi al petto, infine alla testa, dove si fa il doppio.
# Qui stanno anche gli effetti delle armi dell'Armeria (inchiodato, in fiamme, congelato), che valgono
# per tutti. Le altre famiglie e le nemesi non hanno regole loro. Lo usa BossDuel, che gli racconta
# che cosa succede e legge che cosa si può fare.
class_name FamilyRules
extends RefCounted

enum Posture { STANDING, KNEELING, FALLEN }

var family := ""
# Volanti
var airborne := false
var ground_left := 0           # scambi che resta ancora a terra, dopo questo
# Covata
var brood := 0
var hatch_in := 0              # scambi alla prossima nascita
# Colossi
var posture := Posture.STANDING
# Effetti delle armi
var pinned := 0                # inchiodato dall'Arpione (scambi, contando questo)
var burning := 0
var stiff := 0                 # congelato: è fragile, e chi è veloce non schiva
var chilled := false           # il prossimo attacco sarà più lento e più debole
## Quello che è appena successo, per la scena e le scritte: [cosa, quando (orologio del duello), numero]
var news := []


static func create(family_id: String) -> FamilyRules:
	var r := FamilyRules.new()
	r.family = family_id if family_id in EnemyData.SPECIAL else ""
	match r.family:
		"volanti":
			r.airborne = true
		"covata":
			r.brood = DuelData.BROOD
			r.hatch_in = DuelData.HATCH_EVERY
	return r


func tell(what: String, clock: float, amount := 0) -> void:
	news.append([what, clock, amount])


# --- Che cosa si può colpire ---

## Le parti a tiro e ancora intere, più i piccoli se ce ne sono.
func reachable(parts: Dictionary) -> Array[String]:
	var list: Array[String] = []
	list.assign(parts.keys().filter(func(id): return not parts[id]["broken"] and in_reach(id)))
	if brood > 0:
		list.append(DuelData.LITTLE_ONES)
	if list.is_empty():
		list.append(["zampa_a", "corpo", "testa"][posture] if family == "colossi" else "corpo")
	return list


## Un Colosso ha la testa troppo in alto finché non crolla.
func in_reach(id: String) -> bool:
	return family != "colossi" or DuelData.parts_of(family)[id]["posture"] <= posture


## Perché un'arma adesso non ci arriva ("" se ci arriva).
func too_high(weapon: String) -> String:
	if not airborne or not DuelData.WEAPONS.has(weapon) or DuelData.WEAPONS[weapon]["air"]:
		return ""
	return "In volo: non ci arriva"


## Quanto rende un colpo per via della famiglia e degli effetti.
func factor(command: String, id: String) -> float:
	var f := DuelData.PINNED if pinned > 0 else 1.0
	match family:
		"volanti":
			if not airborne:
				f *= DuelData.GROUND_BONUS
		"covata":
			if brood > 0 and not sweeps(command):
				f *= DuelData.SCREENED
		"colossi":
			if id == "testa":
				f *= DuelData.HEAD_BONUS
	return f


## Un colpo che spazza via tutti i piccoli, e quindi alla madre arriva intero.
func sweeps(command: String) -> bool:
	return command == "colpo_finale" or DuelData.WEAPONS.get(command, {}).get("brood", 0.0) > DuelData.BROOD_MAX


## Quanti piccoli fa fuori un'arma mirata su di loro (aim: com'è andata la prova).
func culled(weapon: String, aim := BossDuel.AIM_NONE) -> int:
	return clampi(roundi(DuelData.WEAPONS[weapon]["brood"] * aim / BossDuel.AIM_NONE), 1, brood)


# --- Che cosa succede ---

## Comincia uno scambio. Ritorna true se un Volante ha appena ripreso il volo.
func start_exchange(clock: float) -> bool:
	pinned = maxi(pinned - 1, 0)
	stiff = maxi(stiff - 1, 0)
	if family != "volanti" or airborne:
		return false
	if ground_left > 0:
		ground_left -= 1
		return false
	airborne = true
	tell("vola", clock)
	return true


## Il Volante cade, e per tre scambi resta a terra.
func fall(clock: float) -> void:
	if family != "volanti" or not airborne:
		return
	airborne = false
	ground_left = DuelData.GROUNDED
	tell("cade", clock)


## Il colpo è arrivato: che cosa si porta dietro.
func on_hit(command: String, id: String, aim: float, clock: float) -> void:
	if brood > 0:
		var gone := brood if sweeps(command) else (culled(command, aim) if id == DuelData.LITTLE_ONES else mini(DuelData.SHIELDS, brood))
		if gone > 0:
			brood -= gone
			tell("via" if brood > 0 else "puliti", clock, gone)
	match command:
		"arpione":
			if aim >= DuelData.HOOKED:
				if airborne:
					fall(clock)
				else:
					pinned = 2      # vale nello scambio dopo
					tell("inchiodato", clock)
		"lanciafiamme":
			burning = DuelData.BURN_EXCHANGES
			tell("brucia", clock)
		"raggio_gelante":
			chilled = true
			stiff = 3               # due scambi dopo questo
			tell("congelato", clock)


## Una parte si è rotta: ali, nido, zampe e petto cambiano lo scontro.
func on_break(id: String, parts: Dictionary, clock: float) -> void:
	match family:
		"volanti":
			if id == "braccia":
				fall(clock)
		"covata":
			if id == "nido":
				tell("nido", clock)
		"colossi":
			if posture == Posture.STANDING and parts["zampa_a"]["broken"] and parts["zampa_b"]["broken"]:
				posture = Posture.KNEELING
				tell("si_piega", clock)
			elif posture == Posture.KNEELING and id == "corpo":
				posture = Posture.FALLEN
				tell("crolla", clock)


## Fine dello scambio, dopo i morsi: nascono altri piccoli.
func hatch(parts: Dictionary, clock: float) -> void:
	if family != "covata" or parts["nido"]["broken"]:
		return
	hatch_in -= 1
	if hatch_in > 0:
		return
	hatch_in = DuelData.HATCH_EVERY
	var born := mini(DuelData.HATCH, DuelData.BROOD_MAX - brood)
	if born > 0:
		brood += born
		tell("nascono", clock, born)


# --- In parole e in numeri ---

## Com'è messo il mostro adesso, in una riga ("" se non c'è niente da dire).
func status(parts: Dictionary) -> String:
	match family:
		"volanti":
			if airborne:
				return "In volo: rompigli le ali, o para alla perfezione una sua picchiata, e cade."
			return "A terra %s: ogni colpo gli fa il %d%% in più." % ["ancora in questo scambio" if ground_left == 0 else "per %d scambi" % (ground_left + 1),
				roundi((DuelData.GROUND_BONUS - 1.0) * 100)]
		"covata":
			var births := "Il nido è rotto: non ne nascono più." if parts["nido"]["broken"] else "Altri %d tra %d %s." % [DuelData.HATCH, hatch_in, "scambio" if hatch_in == 1 else "scambi"]
			return ("%d piccoli: si prendono metà dei colpi e mordono. " % brood if brood > 1 else ("Un piccolo: si prende metà dei colpi e morde. " if brood == 1 else "Niente piccoli: colpiscilo. ")) + births
		"colossi":
			return ["In piedi: arrivi solo alle zampe.", "Piegato: arrivi al petto e alle braccia.", "Crollato: la testa è a tiro, e lì fai il doppio."][posture]
	return ""


## Gli effetti in corso: ["Brucia", …].
func effects() -> Array[String]:
	var list: Array[String] = []
	if pinned > 0:
		list.append("Inchiodato")
	if burning > 0:
		list.append("In fiamme")
	if stiff > 0 or chilled:
		list.append("Congelato")
	return list


## Uno scambio automatico, visto nella scena: il Volante va e viene, i piccoli calano e tornano, il
## Colosso si piega e crolla man mano che perde HP.
func drift(boss_left: float, mounted: Array, rng: RandomNumberGenerator, clock: float) -> void:
	match family:
		"volanti":
			if airborne and rng.randf() < (0.9 if "arpione" in mounted else 0.4):
				fall(clock)
		"covata":
			hatch_in -= 1
			if hatch_in <= 0:
				hatch_in = DuelData.HATCH_EVERY
				brood += DuelData.HATCH
			else:
				brood = maxi(brood - (DuelData.BROOD if "lanciafiamme" in mounted else 2), 0)
		"colossi":
			posture = Posture.STANDING if boss_left > 0.66 else (Posture.KNEELING if boss_left > 0.33 else Posture.FALLEN)


## Scontri rapidi e Pilota automatico non contano ali, piccoli e zampe: la famiglia pesa in media, e
## avere montata l'arma adatta conta. Ritorna { attack, defense }: danni inflitti e subiti.
static func odds(family_id: String, mounted: Array) -> Dictionary:
	var plain: Array = DuelData.AUTO_ODDS.get(family_id, [1.0, 1.0])
	if mounted.any(func(w): return family_id in DuelData.COUNTERS.get(w, [])):
		return { "attack": plain[0] * DuelData.COUNTER_BONUS, "defense": plain[1] / DuelData.COUNTER_BONUS }
	return { "attack": plain[0], "defense": plain[1] }
