# defense_test.gd - Difendersi dagli attacchi del mostro (2026-12-27)
# Un attacco è una fila di colpi, e ogni specie ha i suoi (DuelData.ATTACKS). Ogni colpo si
# vede arrivare: i diretti si parano, gli alti si evitano abbassandosi, i bassi saltando, le
# cariche spostandosi di lato. Conta il momento: al volo, né prima né dopo.
class_name DefenseTest
extends RefCounted

const LEAD := 1.05                  # quanto prima si vede arrivare un colpo
const TAIL := 0.55                  # dopo l'ultimo colpo
const LOCK := 0.22                  # premere a caso blocca i comandi per un attimo

var blows := []                     # { kind, at, result ("" da fare, "perfetta", "bene", "preso"), pressed }
var time := 0.0
var window := 0.17                  # margine per reagire
var lead := LEAD
var done := false
var offline := ""                   # azione che non funziona (guasto): "para" o "lato"
var swapped := false                # comandi invertiti: su e giù scambiati
var last := { "act": "", "at": -9.0, "good": false }    # ultimo movimento del Robot, per la scena
var _lock_until := -1.0


## skill: Tecnica del Pilota; pressure: 0-0.4, cresce col livello e con la durata; ease:
## margini più larghi (zampe rotte, Difesa totale).
static func create(pattern: String, skill: float, pressure: float, ease := 1.0) -> DefenseTest:
	var d := DefenseTest.new()
	d.window = (0.15 + skill * 0.006) * ease
	d.lead = LEAD * (1.0 - pressure * 0.6) * minf(ease, 1.2)
	var at := d.lead + 0.35
	for b in DuelData.parse(pattern):
		if not d.blows.is_empty():
			at += b["gap"] * (1.0 - pressure * 0.5)
		d.blows.append({ "kind": b["kind"], "at": at, "result": "", "pressed": -1.0 })
	return d


func step(delta: float) -> Array:
	if done:
		return []
	time += delta
	var landed := []
	for i in blows.size():
		var b: Dictionary = blows[i]
		if b["result"] == "" and time > b["at"] + window * 0.6:
			b["result"] = "preso"
			landed.append(i)
	if time > blows[-1]["at"] + TAIL:
		done = true
	return landed


## Il prossimo colpo da evitare (-1 se non ce ne sono più).
func next() -> int:
	for i in blows.size():
		if blows[i]["result"] == "":
			return i
	return -1


## Quale azione serve per un colpo, tenendo conto dei comandi invertiti.
func answer(kind: String) -> String:
	var act: String = DuelData.BLOWS[kind]["act"]
	if swapped:
		act = { "su": "giu", "giu": "su" }.get(act, act)
	return act


## Il giocatore si difende: "para", "giu", "su" o "lato". Ritorna "perfetta", "bene",
## "sbagliata" (il colpo arriva) o "" se era troppo presto per contare.
func press(act: String) -> String:
	if done or time < _lock_until:
		return ""
	last = { "act": act, "at": time, "good": false }
	var i := next()
	if i < 0:
		return ""
	var b: Dictionary = blows[i]
	var off: float = b["at"] - time          # positivo: in anticipo
	# Schivare può partire un po' prima del colpo; parare vuole il momento esatto
	var early := window * (1.25 if act == "para" else 1.7)
	if off > early:
		_lock_until = time + LOCK
		return ""
	if act != answer(b["kind"]) or act == offline:
		b["result"] = "preso"
		b["pressed"] = time
		return "sbagliata"
	b["result"] = "perfetta" if absf(off) <= window * 0.45 else "bene"
	b["pressed"] = time
	last["good"] = true
	return b["result"]


func perfect() -> bool:
	return blows.all(func(b): return b["result"] == "perfetta")


func avoided() -> int:
	return blows.filter(func(b): return b["result"] in ["perfetta", "bene"]).size()


## Difesa giocata da una persona di una certa bravura (0-1): per il simulatore.
## Ritorna gli indici dei colpi presi.
func play(skill: float, rng: RandomNumberGenerator) -> Array:
	var landed := []
	for i in blows.size():
		var ok := rng.randf() < skill
		blows[i]["result"] = ("perfetta" if rng.randf() < skill * 0.5 else "bene") if ok else "preso"
		if not ok:
			landed.append(i)
	time = blows[-1]["at"] + TAIL + 0.01
	done = true
	return landed
