# nuclear_manager.gd - Scorie, radiazioni e meltdown della Tesi Nucleare (GDD §1.1)
# A ogni ciclo i Generatori accesi producono Scorie e i Depositi alimentati le smaltiscono.
# Oltre RADIATION_THRESHOLD il personale si irradia (Salute e Stress); oltre
# MELTDOWN_THRESHOLD ogni ciclo rischia un meltdown: un Generatore esplode,
# tutti si feriscono, la Sanità crolla e metà delle Scorie si disperde.
# Con le altre Tesi non succede nulla.
class_name NuclearManager
extends Node

const SCORIE_PER_LEVEL := 1        # prodotte da ogni Generatore acceso, per livello
const DISPOSAL_PER_LEVEL := 2      # smaltite da ogni Deposito alimentato, per livello
const RADIATION_THRESHOLD := 50
const RADIATION_INJURY := 1        # Salute persa da tutti, per ciclo, con le radiazioni
const RADIATION_STRESS := 1
const MELTDOWN_THRESHOLD := 100
const MELTDOWN_BASE_CHANCE := 0.05 # + 1% per ogni Scoria oltre la soglia
const MELTDOWN_DAMAGE := 50        # al Generatore che esplode (si propaga)
const MELTDOWN_INJURY := 15        # Salute persa da tutto il personale
const MELTDOWN_SANITY := 10
# Smaltimento d'emergenza a pagamento
const EMERGENCY_BATCH := 10
const EMERGENCY_COST := 15         # Fondi per lotto

var _damage_manager: DamageManager
var _sanity_manager: SanityManager


func setup(damage_manager: DamageManager, sanity_manager: SanityManager) -> void:
	_damage_manager = damage_manager
	_sanity_manager = sanity_manager


func is_active() -> bool:
	return GameState.energy_type == GameData.EnergyType.NUCLEARE


## Scorie prodotte e smaltite in un ciclo con lo stato attuale della base.
func get_production() -> int:
	var total := 0
	for room in GameState.base_graph.nodes.values():
		if room.type == RoomData.RoomType.GENERATORE and room.is_active and StaffRules.is_staffed(room):
			total += SCORIE_PER_LEVEL * room.level
	# Ciclo chiuso: metà delle Scorie (arrotondate per eccesso)
	return ceili(total / 2.0) if ResearchManager.has("ciclo_chiuso") else total


func get_disposal() -> int:
	var total := 0
	for room in GameState.base_graph.nodes.values():
		if room.type == RoomData.RoomType.DEPOSITO_SCORIE and room.is_active and room.powered \
				and StaffRules.is_staffed(room):
			total += roundi(DISPOSAL_PER_LEVEL * room.level * StaffRules.crew_multiplier(room) * StaffRules.shift_yield(room))
	return int(total * 1.5) if ResearchManager.has("vetrificazione") else total


## Probabilità di meltdown per ciclo con le Scorie attuali (0 sotto la soglia).
func meltdown_chance() -> float:
	if GameState.scorie < MELTDOWN_THRESHOLD:
		return 0.0
	var chance := minf(MELTDOWN_BASE_CHANCE + (GameState.scorie - MELTDOWN_THRESHOLD) / 100.0, 1.0)
	return chance * 0.5 if ResearchManager.has("barre_controllo") else chance


## Un ciclo di produzione. roll: numero casuale in [0, 1) per il meltdown
## (passato dai test per renderlo prevedibile).
## Ritorna { produced, disposed, radiation: bool, meltdown: bool, meltdown_room: nome del
## Generatore esploso ("" se non ce n'erano) }.
func on_cycle(roll: float = randf()) -> Dictionary:
	var report := { "produced": 0, "disposed": 0, "radiation": false, "meltdown": false, "meltdown_room": "" }
	if not is_active():
		return report
	report["produced"] = get_production()
	GameState.scorie += report["produced"]
	report["disposed"] = mini(get_disposal(), GameState.scorie)
	GameState.scorie -= report["disposed"]

	if GameState.scorie >= RADIATION_THRESHOLD:
		report["radiation"] = true
		for s in GameState.staff:
			s.salute = clampi(s.salute - RADIATION_INJURY, 0, 100)
			s.stress = clampi(s.stress + RADIATION_STRESS, 0, 100)

	if roll < meltdown_chance():
		report["meltdown"] = true
		report["meltdown_room"] = _meltdown()
	return report


## Smaltimento d'emergenza: EMERGENCY_BATCH Scorie per EMERGENCY_COST Fondi.
func emergency_disposal() -> bool:
	if GameState.scorie <= 0 or GameState.resources["fondi"] < EMERGENCY_COST:
		return false
	GameState.resources["fondi"] -= EMERGENCY_COST
	GameState.scorie = maxi(GameState.scorie - EMERGENCY_BATCH, 0)
	GameState.resources_changed.emit()
	return true


## Ritorna il nome del Generatore esploso, letto prima del danno che può distruggerlo.
func _meltdown() -> String:
	var generators: Array = GameState.base_graph.nodes.values().filter(
		func(r): return r.type == RoomData.RoomType.GENERATORE)
	var room_name := ""
	if not generators.is_empty():
		var room: RoomData = generators[randi() % generators.size()]
		room_name = "Generatore (ID %d)" % room.id
		if _damage_manager != null:
			_damage_manager.apply_damage_to_room(room.id, MELTDOWN_DAMAGE, "meltdown")
	for s in GameState.staff:
		s.salute = clampi(s.salute - MELTDOWN_INJURY, 0, 100)
	if _sanity_manager != null:
		_sanity_manager.modify_sanita(-MELTDOWN_SANITY, "fusione")
	GameState.scorie /= 2
	GameState.room_changed.emit()
	GameState.staff_changed.emit()
	return room_name
