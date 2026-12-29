# robot_data.gd - Dati del Robot come Resource
class_name RobotData
extends Resource

@export var archetype: GameData.RobotArchetype
@export var attacco: int = 5
@export var difesa: int = 5
@export var velocita: int = 5
@export var hp: int = 100
@export var max_hp: int = 100
@export var assigned_pilots: Array[int] = []  # ID dei piloti assegnati
## Piloti scelti per la Squadra Combinata (0 = valore dell'archetipo)
@export var pilot_slots: int = 0
## Come si dividono i danni tra gli elementi: [{ name, hp, max_hp }]. Si legge con elements()
@export var parts: Array = []


## Danni (GDD §3.3): gli HP persi in combattimento restano e si riparano in Officina
## (le Leghe per farlo vengono dalla Fonderia).
## Un Robot sconfitto rientra come relitto, mai sotto questa frazione degli HP massimi.
const WRECK_RATIO := 0.25


## Frazione di HP rimasti (1 = integro).
func integrity() -> float:
	return clampf(float(hp) / maxf(max_hp, 1.0), 0.0, 1.0)


func is_damaged() -> bool:
	return hp < max_hp


# --- Gli elementi (2026-12-29): in Officina ogni addetto ne ripara uno per volta ---

## Quanta parte degli HP ha ogni elemento: { nome: peso }.
func element_weights() -> Dictionary:
	match archetype:
		GameData.RobotArchetype.SQUADRA_COMBINATA:
			var ships := {}
			for i in get_required_pilots():
				ships["Navicella %d" % (i + 1)] = 1.0
			return ships
		GameData.RobotArchetype.MODULARE_MAGNETICO:
			return { "Navicella": 2.0, "Braccio sinistro": 1.0, "Braccio destro": 1.0, "Gamba sinistra": 1.0, "Gamba destra": 1.0 }
	return { "Titano": 3.0, "Navicella": 1.0 }


## Gli elementi con i loro HP, che insieme fanno sempre quelli del Robot. Chi cambia hp (scontri,
## rigenerazione) non deve pensarci: la differenza si divide qui.
func elements() -> Array:
	var weights := element_weights()
	var total: float = weights.values().reduce(func(a, b): return a + b, 0.0)
	if parts.map(func(p): return p["name"]) != weights.keys():
		parts = weights.keys().map(func(n): return { "name": n, "hp": 0, "max_hp": 0 })
	var left := max_hp
	for i in parts.size():
		var size := left if i == parts.size() - 1 else roundi(max_hp * weights[parts[i]["name"]] / total)
		left -= size
		parts[i]["hp"] = mini(parts[i]["hp"] + maxi(size - parts[i]["max_hp"], 0), size)
		parts[i]["max_hp"] = size
	var gap: int = hp - parts.reduce(func(a, p): return a + p["hp"], 0)
	if gap < 0:
		wear(-gap)
	elif gap > 0:                # aggiustato da solo: prima il più malridotto
		for p: Dictionary in _worst_first():
			var more := mini(gap, p["max_hp"] - p["hp"])
			p["hp"] += more
			gap -= more
	return parts


## Toglie HP agli elementi in proporzione a bias ({ nome: quanto è stato colpito }, 1 se manca),
## senza toccare quelli del Robot.
func wear(amount: int, bias := {}) -> void:
	while amount > 0:
		var left := parts.filter(func(p): return p["hp"] > 0)
		if left.is_empty():
			return
		var total: float = left.reduce(func(a, p): return a + p["max_hp"] * bias.get(p["name"], 1.0), 0.0)
		var given := 0
		for p: Dictionary in left:
			var cut := mini(mini(ceili(amount * p["max_hp"] * bias.get(p["name"], 1.0) / maxf(total, 1.0)), amount - given), p["hp"])
			p["hp"] -= cut
			given += cut
		if given == 0:
			return
		amount -= given


func _worst_first() -> Array:
	var list := parts.duplicate()
	list.sort_custom(func(a, b): return float(a["hp"]) / maxi(a["max_hp"], 1) < float(b["hp"]) / maxi(b["max_hp"], 1))
	return list


## Gli elementi da riparare, dal più malridotto.
func damaged_elements() -> Array:
	elements()
	return _worst_first().filter(func(p): return p["hp"] < p["max_hp"])


## Ripara un elemento; ritorna gli HP ridati al Robot.
func mend(element: Dictionary, amount: int) -> int:
	var given := mini(amount, element["max_hp"] - element["hp"])
	element["hp"] += given
	hp += given
	return given


## Robot nuovo con le statistiche iniziali dell'archetipo.
## pilots vale solo per la Squadra Combinata ed è limitato a 3-5.
static func create(arch: GameData.RobotArchetype, pilots: int = 0) -> RobotData:
	var r := RobotData.new()
	r.archetype = arch
	var stats: Array = GameData.ARCHETYPE_STATS[arch]
	r.attacco = stats[0]
	r.difesa = stats[1]
	r.velocita = stats[2]
	r.max_hp = stats[3]
	r.hp = r.max_hp
	if arch == GameData.RobotArchetype.SQUADRA_COMBINATA and pilots > 0:
		r.pilot_slots = clampi(pilots, GameData.SQUADRA_PILOTS_MIN, GameData.SQUADRA_PILOTS_MAX)
	return r


func get_required_pilots() -> int:
	return pilot_slots if pilot_slots > 0 else GameData.ARCHETYPE_PILOTS[archetype]


## Tecnici Hangar di lancio necessari (Modulare Magnetico). Con la Tesi Magnetica
## i componenti si agganciano da soli con più precisione: ne basta uno in meno.
func get_required_support() -> int:
	var support: int = GameData.ARCHETYPE_SUPPORT[archetype]
	if support > 0 and GameState.energy_type == GameData.EnergyType.MAGNETICA:
		support -= 1
	return support


## Equipaggio minimo da ospitare negli Alloggi: Piloti più staff di lancio.
func get_crew_size() -> int:
	return get_required_pilots() + get_required_support()


## Costo dei potenziamenti: cresce più che linearmente con la statistica, così la
## potenza del Robot rallenta invece di distanziare i nemici (bilanciamento 2026-11-06).
## Fino a UPGRADE_FREE_LEVEL il costo è lineare, poi il moltiplicatore cresce di 1 ogni
## UPGRADE_SCALE livelli: i primi potenziamenti restano accessibili, gli ultimi sono rari.
const UPGRADE_FREE_LEVEL := 5
const UPGRADE_SCALE := 1.5


func _upgrade_growth(stat_level: int) -> float:
	return stat_level * (1.0 + maxi(0, stat_level - UPGRADE_FREE_LEVEL) / UPGRADE_SCALE)


## Un potenziamento costa Leghe, Fondi e Dati (2026-12-27: prima solo Leghe e Dati, e le
## Leghe non bastavano mai; i Dati invece avanzavano a migliaia).
const UPGRADE_METAL := 12
const UPGRADE_FUNDS := 4
const UPGRADE_DATA := 22


func get_upgrade_metal_cost(stat_level: int) -> int:
	return roundi(UPGRADE_METAL * _upgrade_growth(stat_level))


func get_upgrade_funds_cost(stat_level: int) -> int:
	return roundi(UPGRADE_FUNDS * _upgrade_growth(stat_level))


func get_upgrade_research_cost(stat_level: int) -> int:
	return roundi(UPGRADE_DATA * _upgrade_growth(stat_level))


## Limite di potenziamento: 5 per livello di Hangar, +5 con il Telaio avanzato. Con la media dei
## livelli di più hangar (LaunchBays.robot_level) cresce un po' per volta.
func get_max_stat(hangar_level: float) -> int:
	return int(hangar_level * 5.0 + 0.01) + (5 if ResearchManager.has("telaio") else 0)
