# biome_manager.gd - Pericoli ambientali dei Biomi (GDD §1.2)
#   - Geo-Front: terremoti, una stanza a caso subisce danni strutturali.
#   - Sottomarino: le stanze sotto metà HP si allagano; l'acqua si diffonde lungo
#     i corridoi, ferma il lavoro e fa ammalare chi c'è dentro. Un Manutentore
#     nella stanza la svuota, oppure si pagano le pompe d'emergenza.
#   - Stazione Spaziale: una stanza sotto un quarto degli HP si squarcia, chi è dentro
#     muore e la stanza resta inagibile finché non torna sopra metà HP.
# Montagna (costi di scavo) e Fortezza Itinerante (movimento) aspettano la vista in
# sezione e la mappa del mondo.
class_name BiomeManager
extends Node

const EARTHQUAKE_CHANCE := 0.02
const EARTHQUAKE_DAMAGE := 20
const FLOOD_HP_RATIO := 0.5        # sotto questa frazione di HP la stanza si allaga
const FLOOD_SPREAD := 0.1          # per stanza allagata, per ciclo, verso un vicino via corridoio
const FLOOD_INJURY := 2            # Salute persa a ciclo da chi è in una stanza allagata
const FLOOD_STRESS := 2
const PUMP_COST := 10              # Fondi per le pompe d'emergenza
const BREACH_HP_RATIO := 0.25      # sotto questa frazione di HP la stanza si squarcia
const SEAL_HP_RATIO := 0.5         # sopra questa frazione la falla è chiusa
const DEATH_SANITY := 5            # Sanità persa per ogni vittima

var _damage_manager: DamageManager
var _wellbeing_manager: WellbeingManager
var _sanity_manager: SanityManager
## HP delle stanze all'ultimo controllo: l'allagamento scatta quando una stanza
## scende sotto la soglia, non finché ci resta (così le pompe servono)
var _last_hp := {}


func setup(damage_manager: DamageManager, wellbeing_manager: WellbeingManager, sanity_manager: SanityManager) -> void:
	_damage_manager = damage_manager
	_wellbeing_manager = wellbeing_manager
	_sanity_manager = sanity_manager


static func is_biome(base: GameData.BaseType) -> bool:
	return GameState.base_type == base


## Un ciclo di produzione. rolls: numeri casuali in [0, 1) per i test.
## Ritorna { earthquake: nome stanza o "", flooded: [nomi], drained: [nomi],
##           breached: [nomi], dead: [nomi], sealed: [nomi], at_risk: [nomi] }.
func on_cycle(rolls: Array = []) -> Dictionary:
	var report := _empty_report()
	var graph: BaseGraph = GameState.base_graph
	if is_biome(GameData.BaseType.GEOFRONT) and not graph.nodes.is_empty() and _roll(rolls) < EARTHQUAKE_CHANCE:
		var ids: Array = graph.nodes.keys()
		var hit: RoomData = graph.nodes[ids[randi() % ids.size()]]
		report["earthquake"] = _name(hit)
		if _wellbeing_manager != null:
			_wellbeing_manager.on_room_hit(hit.id)
		if _damage_manager != null:
			_damage_manager.apply_damage_to_room(hit.id, EARTHQUAKE_DAMAGE, "terremoto")
		GameState.room_changed.emit()

	if is_biome(GameData.BaseType.SOTTOMARINO):
		_update_floods(report, rolls)
	_merge(report, check_structure())
	return report


## Controlli immediati dopo un danno alla base: allagamenti (Sottomarino) e
## decompressione (Stazione Spaziale). Si chiama anche fuori dal ciclo.
func check_structure() -> Dictionary:
	var report := _empty_report()
	var graph: BaseGraph = GameState.base_graph
	if is_biome(GameData.BaseType.SOTTOMARINO):
		for room in graph.nodes.values():
			var threshold: float = room.max_hp * FLOOD_HP_RATIO
			# HP precedenti sconosciuti (partita appena caricata): nessun passaggio di soglia
			var was_above: bool = _last_hp.get(room.id, room.hp) >= threshold
			if not room.flooded and room.hp < threshold and was_above:
				room.flooded = true
				report["flooded"].append(_name(room))
	_last_hp = {}
	for room in graph.nodes.values():
		_last_hp[room.id] = room.hp
	if is_biome(GameData.BaseType.STAZIONE_SPAZIALE):
		for room in graph.nodes.values():
			if room.breached and room.hp >= room.max_hp * SEAL_HP_RATIO:
				room.breached = false
				report["sealed"].append(_name(room))
			elif not room.breached and room.hp < room.max_hp * BREACH_HP_RATIO:
				room.breached = true
				report["breached"].append(_name(room))
				report["dead"].append_array(_kill_occupants(room.id))
			elif not room.breached and room.hp < room.max_hp * SEAL_HP_RATIO:
				report["at_risk"].append(_name(room))
	if not report["flooded"].is_empty() or not report["breached"].is_empty() or not report["sealed"].is_empty():
		GameState.room_changed.emit()
	return report


## Pompe d'emergenza: svuota una stanza allagata a pagamento.
func pump(room_id: int) -> bool:
	var room: RoomData = GameState.base_graph.nodes.get(room_id)
	if room == null or not room.flooded or GameState.resources["fondi"] < PUMP_COST:
		return false
	GameState.resources["fondi"] -= PUMP_COST
	room.flooded = false
	GameState.resources_changed.emit()
	GameState.room_changed.emit()
	return true


func _update_floods(report: Dictionary, rolls: Array) -> void:
	var graph: BaseGraph = GameState.base_graph
	# Un Manutentore nella stanza pompa via l'acqua
	for room in graph.nodes.values():
		if room.flooded and _has_maintainer(room.id):
			room.flooded = false
			report["drained"].append(_name(room))
	for s in GameState.staff:
		var room: RoomData = graph.nodes.get(s.assigned_room_id)
		if room != null and room.flooded:
			s.salute = clampi(s.salute - FLOOD_INJURY, 0, 100)
			s.stress = clampi(s.stress + FLOOD_STRESS, 0, 100)
	var ids: Array = graph.nodes.keys()
	ids.sort()
	for id in ids:
		if not graph.nodes[id].flooded or _roll(rolls) >= FLOOD_SPREAD:
			continue
		var dry: Array = graph.get_neighbors(id, "corridoio", BaseGraph.TUBO).filter(func(n): return not graph.nodes[n].flooded)
		if not dry.is_empty():
			var next: int = dry[randi() % dry.size()]
			var factor := graph.spread_factor(id, next)
			if factor < 1.0 and _roll(rolls) >= factor:
				continue         # il corridoio l'ha fermata
			var target: RoomData = graph.nodes[next]
			target.flooded = true
			report["flooded"].append(_name(target))
	if not report["drained"].is_empty() or not report["flooded"].is_empty():
		GameState.room_changed.emit()


## Decompressione: chi è nella stanza muore. Ritorna i nomi delle vittime.
func _kill_occupants(room_id: int) -> Array:
	var dead: Array = []
	for s in GameState.staff.duplicate():
		if s.assigned_room_id != room_id:
			continue
		dead.append(s.name)
		StoryManager.bury(s)
		if _sanity_manager != null:
			_sanity_manager.modify_sanita(-DEATH_SANITY, "morti")
	return dead


func _has_maintainer(room_id: int) -> bool:
	for s in GameState.staff:
		if s.assigned_room_id == room_id and s.role == StaffData.Role.MANUTENTORE_BASE:
			return true
	return false


func _empty_report() -> Dictionary:
	return { "earthquake": "", "flooded": [], "drained": [], "breached": [], "dead": [], "sealed": [], "at_risk": [] }


func _merge(into: Dictionary, other: Dictionary) -> void:
	for key in other:
		if other[key] is Array:
			into[key].append_array(other[key])


func _roll(rolls: Array) -> float:
	return rolls.pop_front() if not rolls.is_empty() else randf()


func _name(room: RoomData) -> String:
	return "%s (ID %d)" % [RoomData.RoomType.keys()[room.type].capitalize(), room.id]
