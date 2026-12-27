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


## Danni (GDD §3.3): gli HP persi in combattimento restano e si riparano in Officina
## (le Leghe per farlo vengono dalla Fonderia).
## Un Robot sconfitto rientra come relitto, mai sotto questa frazione degli HP massimi.
const WRECK_RATIO := 0.25


## Frazione di HP rimasti (1 = integro).
func integrity() -> float:
	return clampf(float(hp) / maxf(max_hp, 1.0), 0.0, 1.0)


func is_damaged() -> bool:
	return hp < max_hp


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


## Limite di potenziamento: 5 per livello di Hangar, +5 con il Telaio avanzato.
func get_max_stat(hangar_max_level: int) -> int:
	return hangar_max_level * 5 + (5 if ResearchManager.has("telaio") else 0)
