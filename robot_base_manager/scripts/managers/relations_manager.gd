# relations_manager.gd - Rete di relazioni tra il personale (GDD §4.2)
# Ogni coppia ha un valore 0-100, salvato in GameState.relations con chiave "idA_idB"
# (idA < idB). Nasce dai caratteri al reclutamento e cambia lavorando insieme, mangiando in Mensa,
# giocando in Sala Giochi, litigando e combattendo fianco a fianco.
# Relazione alta: più produzione per chi lavora insieme e mosse combinate più forti.
# Relazione bassa: meno produzione e, sotto LOW_RELATION, liti spontanee.
# Lontani (in stanze diverse) i rancori sbolliscono: +1 ogni APART_RECOVERY_CYCLES
# fino a APART_RECOVERY_CAP, così separare due litiganti risolve davvero (2026-11-21).
class_name RelationsManager
extends Node

const DEFAULT := 50
const INCOMPATIBLE_START := 30
const SHARED_TRAIT_START := 60
const WORK_TOGETHER := 1          # per ciclo, stessa stanza, compatibili (−1 se incompatibili)
const PLAY_TOGETHER := 2          # per ciclo in Sala Giochi, compatibili
const DIVERBIO_PENALTY := 15
const VICTORY_BOND := 5           # tra i Piloti dopo una vittoria
const DEFEAT_STRAIN := 3          # tra i Piloti dopo una sconfitta
const LOW_RELATION := 20          # sotto questa soglia, nella stessa stanza si litiga da soli
const LOW_QUARREL_CHANCE := 0.05
const PRODUCTION_PER_POINT := 0.002   # per coppia: (relazione − 50) × 0,002 → ±10%
const FRIEND := 70                # da qui in su: amici
const RIVAL := 30                 # da qui in giù: rivali
const APART_RECOVERY_CYCLES := 4  # ogni 20 s, chi non sta nella stessa stanza...
const APART_RECOVERY_CAP := 40    # ...risale di 1 fino a questo valore

var _harmony_manager: HarmonyManager
var _apart_cycles := 0


func setup(harmony_manager: HarmonyManager) -> void:
	_harmony_manager = harmony_manager


static func _key(a: int, b: int) -> String:
	return "%d_%d" % [mini(a, b), maxi(a, b)]


static func get_relation(a: int, b: int) -> int:
	if a == b:
		return 100
	return int(GameState.relations.get(_key(a, b), DEFAULT))


static func modify(a: int, b: int, delta: int) -> void:
	if a == b or a < 0 or b < 0:
		return
	# Tecnologia Sincronia potenziata: i legami crescono il doppio
	if delta > 0 and ResearchManager.has("sincronia"):
		delta *= 2
	GameState.relations[_key(a, b)] = clampi(get_relation(a, b) + delta, 0, 100)


## Relazioni iniziali di un nuovo arrivato con tutti i colleghi, in base ai caratteri.
static func init_relations(newcomer: StaffData) -> void:
	for other in GameState.staff:
		if other == newcomer:
			continue
		var start := DEFAULT
		if not newcomer.is_compatible_with(other):
			start = INCOMPATIBLE_START
		elif _share_trait(newcomer, other):
			start = SHARED_TRAIT_START
		GameState.relations[_key(newcomer.id, other.id)] = start


static func _share_trait(a: StaffData, b: StaffData) -> bool:
	return a.primary_trait in [b.primary_trait, b.secondary_trait] \
		or a.secondary_trait in [b.primary_trait, b.secondary_trait]


## Rimuove le relazioni di chi lascia la base (per esempio morto in una decompressione).
static func forget(staff_id: int) -> void:
	for key in GameState.relations.keys():
		var ids: PackedStringArray = key.split("_")
		if int(ids[0]) == staff_id or int(ids[1]) == staff_id:
			GameState.relations.erase(key)


## Affinità media di un gruppo (per esempio l'equipaggio del Robot): 50 se meno di 2 persone.
static func group_affinity(members: Array) -> float:
	if members.size() < 2:
		return DEFAULT
	var total := 0
	var pairs := 0
	for i in range(members.size()):
		for j in range(i + 1, members.size()):
			total += get_relation(members[i].id, members[j].id)
			pairs += 1
	return float(total) / pairs


## Miglior amico e peggior rivale di una persona: { friend, friend_value, rival, rival_value }
## (StaffData o null se non ce ne sono oltre le soglie FRIEND e RIVAL).
static func best_and_worst(staff: StaffData) -> Dictionary:
	var result := { "friend": null, "friend_value": FRIEND - 1, "rival": null, "rival_value": RIVAL + 1 }
	for other in GameState.staff:
		if other == staff:
			continue
		var value := get_relation(staff.id, other.id)
		if value > result["friend_value"]:
			result["friend"] = other
			result["friend_value"] = value
		if value < result["rival_value"]:
			result["rival"] = other
			result["rival_value"] = value
	return result


## Un ciclo di lavoro: chi sta nella stessa stanza si avvicina o si allontana.
## rolls: numeri casuali in [0, 1) per i test (liti spontanee). Ritorna le liti nate.
func on_cycle(rolls: Array = []) -> Array:
	var quarrels := []
	var by_room := {}
	for s in GameState.staff:
		# Chi dorme o è malato non fa amicizia e non litiga
		if s.assigned_room_id != -1 and s.on_break not in [ShiftManager.Break.RIPOSO, ShiftManager.Break.CURE]:
			by_room.get_or_add(s.assigned_room_id, []).append(s)
	_apart_cycles += 1
	if _apart_cycles >= APART_RECOVERY_CYCLES:
		_apart_cycles = 0
		_recover_apart()
	for room_id in by_room:
		var room: RoomData = GameState.base_graph.nodes.get(room_id)
		var people: Array = by_room[room_id]
		var at_table := room != null and room.type == RoomData.RoomType.MENSA
		for i in range(people.size()):
			for j in range(i + 1, people.size()):
				var a: StaffData = people[i]
				var b: StaffData = people[j]
				if a.is_compatible_with(b):
					var playing := room != null and room.type == RoomData.RoomType.SALA_GIOCHI
					modify(a.id, b.id, PLAY_TOGETHER if playing else Canteen.TOGETHER if at_table else WORK_TOGETHER)
				elif at_table:
					var roll: float = rolls.pop_front() if not rolls.is_empty() else randf()
					if roll < Canteen.QUARREL and _harmony_manager != null:
						_harmony_manager.generate_diverbio(a, b, "Lite a tavola")
						quarrels.append("%s e %s litigano a tavola" % [a.name, b.name])
				elif a.on_break == ShiftManager.Break.NONE and b.on_break == ShiftManager.Break.NONE:
					# Nel tempo libero chi non si sopporta si evita
					modify(a.id, b.id, -WORK_TOGETHER)
				if get_relation(a.id, b.id) < LOW_RELATION:
					var roll: float = rolls.pop_front() if not rolls.is_empty() else randf()
					if roll < LOW_QUARREL_CHANCE and _harmony_manager != null:
						_harmony_manager.generate_diverbio(a, b, "Rancore tra colleghi")
						quarrels.append("%s e %s litigano" % [a.name, b.name])
	return quarrels


## Le coppie che non lavorano nella stessa stanza risalgono di 1 (fino a APART_RECOVERY_CAP).
static func _recover_apart() -> void:
	for i in range(GameState.staff.size()):
		for j in range(i + 1, GameState.staff.size()):
			var a: StaffData = GameState.staff[i]
			var b: StaffData = GameState.staff[j]
			if a.assigned_room_id != -1 and a.assigned_room_id == b.assigned_room_id:
				continue
			var key := _key(a.id, b.id)
			var value := get_relation(a.id, b.id)
			if value < APART_RECOVERY_CAP:
				GameState.relations[key] = value + 1


## Dopo uno scontro: chi ha combattuto insieme si lega (vittoria) o si incolpa (sconfitta).
static func on_combat_ended(victory: bool, pilots: Array) -> void:
	for i in range(pilots.size()):
		for j in range(i + 1, pilots.size()):
			modify(pilots[i].id, pilots[j].id, VICTORY_BOND if victory else -DEFEAT_STRAIN)
