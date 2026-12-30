# sync_game.gd - Aggancio della Squadra Combinata: Sincronia (GDD §3.2)
# Una barra per Pilota scivola fuori dal centro; il giocatore la riporta nella fascia
# di sintonia con un clic. Gli amici (relazione alta) si muovono insieme, i rivali si
# respingono, lo Stress fa scivolare più in fretta. Punteggio: tempo medio in fascia.
class_name SyncGame
extends RefCounted

const DURATION := 10.0
const BAND := 0.3              # fascia di sintonia: |valore| ≤ BAND
const DRIFT := 1.0             # forza delle spinte casuali
const DAMPING := 0.6
const PUSH := 1.4              # velocità verso il centro data da un clic
const BOND := 0.8              # attrazione tra amici, repulsione tra rivali

var time := 0.0
var finished := false
var values: Array[float] = []
var velocities: Array[float] = []
var names: Array[String] = []
var _in_band: Array[float] = []
var _stress: Array[float] = []
var _bonds := []               # [i, j, +1 amici | -1 rivali]
var _rng: RandomNumberGenerator


func setup(pilots: Array, rng: RandomNumberGenerator) -> void:
	_rng = rng
	for p in pilots:
		names.append(p.short_name())
		values.append(rng.randf_range(-0.2, 0.2))
		velocities.append(0.0)
		_in_band.append(0.0)
		_stress.append(p.stress / 100.0)
	for i in pilots.size():
		for j in range(i + 1, pilots.size()):
			var r := RelationsManager.get_relation(pilots[i].id, pilots[j].id)
			if r >= RelationsManager.FRIEND:
				_bonds.append([i, j, 1])
			elif r <= RelationsManager.RIVAL:
				_bonds.append([i, j, -1])


func step(delta: float) -> void:
	if finished:
		return
	time += delta
	for i in values.size():
		velocities[i] += _rng.randf_range(-1.0, 1.0) * DRIFT * (1.0 + _stress[i]) * delta
	# Amici: le barre si avvicinano; rivali: si allontanano
	for b in _bonds:
		var pull: float = (values[b[1]] - values[b[0]]) * BOND * b[2] * delta
		velocities[b[0]] += pull
		velocities[b[1]] -= pull
	for i in values.size():
		velocities[i] *= 1.0 - DAMPING * delta
		values[i] += velocities[i] * delta
		if absf(values[i]) > 1.0:
			values[i] = signf(values[i])
			velocities[i] = -velocities[i] * 0.5
		if absf(values[i]) <= BAND:
			_in_band[i] += delta
	if time >= DURATION:
		finished = true


## Riporta la barra i verso il centro.
func push(i: int) -> void:
	if finished or i < 0 or i >= values.size():
		return
	velocities[i] = -signf(values[i]) * PUSH if values[i] != 0.0 else 0.0


func in_band(i: int) -> bool:
	return absf(values[i]) <= BAND


func score() -> float:
	if values.is_empty() or time <= 0.0:
		return 0.0
	var total := 0.0
	for t in _in_band:
		total += t
	return clampf(total / (time * values.size()), 0.0, 1.0)


func result() -> Dictionary:
	var s := score()
	return { "attacco": s, "difesa": s, "velocita": s, "lost_pieces": 0 }
