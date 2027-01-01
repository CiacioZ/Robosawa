# psychic_manager.gd - Tesi Psicotronica: reattore psichico, relax e follia (GDD §1.1)
# Il reattore si nutre delle menti: Bar, Sala Giochi, Giardino Zen e Mensa sono stanze relax
# obbligatorie. Ogni livello
# alimentato regge RELAX_PER_LEVEL persone; se non bastano, tutto il personale accumula
# Stress a ogni ciclo (tensione psichica). Chi arriva a MADNESS_STRESS
# impazzisce (sabotaggio, abbandono del posto o lite), smette di lavorare e, se Pilota,
# non può pilotare; torna lucido quando lo Stress scende a RECOVERY_STRESS.
# Con le altre Tesi non succede nulla.
class_name PsychicManager
extends Node

const PSYCHIC_DRAIN := 0         # Stress a ciclo per tutti, con relax sufficiente
const UNRELAXED_DRAIN := 3       # Stress a ciclo per tutti, se i Bar non bastano
const RELAX_PER_LEVEL := 4       # persone che ogni livello di Bar alimentato regge
const MADNESS_STRESS := 90
const SHIELDED_MADNESS_STRESS := 97   # con la Schermatura psichica
const GUIDED_RELAX_PER_LEVEL := 6     # con la Meditazione guidata
const RESONANCE_CRIT := 0.10          # in più con la Risonanza mentale
const RECOVERY_STRESS := 40
const SABOTAGE_DAMAGE := 15
# Sincronia neurale (combattimento): probabilità di colpo critico contro il Boss
const CRIT_BASE := 0.10
const CRIT_SYNC := 0.15          # in più con piloti senza Stress
const CRIT_MULTIPLIER := 2.0

enum Outburst { SABOTAGGIO, ABBANDONO, LITE }

var _damage_manager: DamageManager
var _staff_manager: StaffManager
var _harmony_manager: HarmonyManager


func setup(damage_manager: DamageManager, staff_manager: StaffManager, harmony_manager: HarmonyManager) -> void:
	_damage_manager = damage_manager
	_staff_manager = staff_manager
	_harmony_manager = harmony_manager


static func is_active() -> bool:
	return GameState.energy_type == GameData.EnergyType.PSICOTRONICA


## Persone che le stanze relax (Bar, Sala Giochi, Giardino Zen, Mensa) alimentate e accese
## riescono a rilassare.
static func relax_capacity() -> int:
	var total := 0
	for room in GameState.base_graph.nodes.values():
		if (room.type in RoomData.RELAX_ROOMS or room.type == RoomData.RoomType.MENSA) and room.is_active and room.powered:
			total += (GUIDED_RELAX_PER_LEVEL if ResearchManager.has("meditazione_guidata") else RELAX_PER_LEVEL) * room.level
	return total


## Stress a cui si impazzisce.
static func madness_stress() -> int:
	return SHIELDED_MADNESS_STRESS if ResearchManager.has("schermatura_psichica") else MADNESS_STRESS


static func is_relaxed() -> bool:
	return relax_capacity() >= GameState.staff.size()


## Probabilità di colpo critico per piloti con questo Stress medio (0 senza Psicotronica).
static func crit_chance(average_stress: float) -> float:
	if not is_active():
		return 0.0
	return CRIT_BASE + CRIT_SYNC * (1.0 - average_stress / 100.0) \
		+ (RESONANCE_CRIT if ResearchManager.has("risonanza") else 0.0)


## Un ciclo di produzione. rolls: numeri casuali in [0, 1) per i test (uno per crisi).
## Ritorna { relaxed: bool, outbursts: [testo], recovered: [nomi] }.
func on_cycle(rolls: Array = []) -> Dictionary:
	var report := { "relaxed": true, "outbursts": [], "recovered": [] }
	if not is_active():
		return report
	report["relaxed"] = is_relaxed()
	var drain := PSYCHIC_DRAIN if report["relaxed"] else UNRELAXED_DRAIN
	for s in GameState.staff.duplicate():
		s.stress = clampi(s.stress + drain, 0, 100)
		if s.mad and s.stress <= RECOVERY_STRESS:
			s.mad = false
			report["recovered"].append(s.name)
		elif not s.mad and s.stress >= madness_stress():
			s.mad = true
			report["outbursts"].append(_outburst(s, rolls.pop_front() if not rolls.is_empty() else randf()))
	if not report["outbursts"].is_empty() or not report["recovered"].is_empty():
		GameState.staff_changed.emit()
	return report


## La crisi di chi impazzisce: roll sceglie tra sabotaggio, abbandono e lite.
func _outburst(s: StaffData, roll: float) -> String:
	var kind := int(roll * Outburst.size()) as Outburst
	var graph: BaseGraph = GameState.base_graph
	match kind:
		Outburst.SABOTAGGIO:
			if graph.nodes.has(s.assigned_room_id):
				var room_name: String = RoomData.RoomType.keys()[graph.nodes[s.assigned_room_id].type].capitalize()
				if _damage_manager != null:
					_damage_manager.apply_damage_to_room(s.assigned_room_id, SABOTAGE_DAMAGE, "sabotaggio di %s" % s.name)
				GameState.room_changed.emit()
				return "%s impazzisce e sabota %s (%d danni)" % [s.name, room_name, SABOTAGE_DAMAGE]
			return "%s impazzisce e si chiude in se stesso" % s.name
		Outburst.ABBANDONO:
			if s.assigned_room_id != -1 and _staff_manager != null:
				var keep_robot := s.assigned_to_robot
				var keep_support := SupportShip.is_pilot(s)
				_staff_manager.unassign(s)
				if keep_support:
					_staff_manager.assign_to_support(s)
				elif keep_robot:
					_staff_manager.assign_to_robot(s)
			return "%s impazzisce e abbandona il suo posto" % s.name
		_:
			var others := GameState.staff.filter(func(o): return o != s)
			if not others.is_empty() and _harmony_manager != null:
				var other: StaffData = others[randi() % others.size()]
				_harmony_manager.generate_diverbio(s, other, "Follia psicotronica")
				return "%s impazzisce e aggredisce %s" % [s.name, other.name]
			return "%s impazzisce e urla contro il reattore" % s.name
