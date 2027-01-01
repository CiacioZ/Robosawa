# wellbeing_manager.gd - Salute, Stanchezza e Stress del personale (GDD §4.1)
# Le stanze cambiano lo stato di chi ci si trova: Alloggi → Stanchezza,
# Bar → Stress, Infermeria → Salute, Addestramento → abilità (solo se alimentate). In Mensa si stacca un
# po', ma chi non ci trova posto mangia in camera e si porta via dello Stress (Canteen). Lavorare
# stanca e stressa un po', gli straordinari di più: con gli orari normali (Schedule) il sonno e la
# ricreazione bastano a tornare come prima.
# combattimenti, Armonia bassa e stipendi non pagati stressano; ferite e
# colpi alla base tolgono Salute. Stanchezza e Stress riducono il rendimento
# (StaffData.get_efficiency); con Salute sotto 30 un Pilota non può pilotare.
class_name WellbeingManager
extends Node

# Effetti per ciclo di lavoro (5 s)
const REST_QUARTERS := 4      # Stanchezza recuperata negli Alloggi
const REST_IDLE := 2          # Stanchezza recuperata senza una stanza
const WORK_FATIGUE := 2       # Stanchezza accumulata in una stanza di lavoro
const WAIT_FATIGUE := 1       # ... da chi aspetta soltanto (un Pilota di turno)
const TOUGHNESS := 0.03       # fatica in meno per ogni punto di Resistenza
const WORK_STRESS := 0.5      # Stress accumulato lavorando
const SLEEP_RELIEF := 0.5     # Stress smaltito dormendo
const OVERTIME_FATIGUE := 2   # in più, a ogni ora di straordinario
const OVERTIME_STRESS := 1
const TRAINING_FATIGUE := 1
const BED_REST := 2           # Stanchezza recuperata in un letto dell'Infermeria
const BAR_RELIEF := 5         # Stress smaltito al Bar
const INFIRMARY_HEALING := 5  # Salute recuperata in Infermeria
const REST_HEALING := 1       # Salute recuperata riposando (Alloggi o nessuna stanza)
# Stanze sociali: ognuna ha un bonus e un malus
const BAR_SAFE_CYCLES := 6       # dopo 30 s di fila al Bar si comincia a esagerare
const BAR_ABUSE_INJURY := 1      # Salute persa a ciclo oltre BAR_SAFE_CYCLES
const LIBRARY_RELIEF := 3        # legge e si rilassa: riposa anche un po'
const LIBRARY_REST := 1
const GAME_ROOM_RELIEF := 3
const GAME_ROOM_FATIGUE := 1     # si fa tardi
const GAME_ROOM_HARMONY := 1     # Armonia per ciclo, con almeno 2 persone a giocare
const GAME_ROOM_QUARREL := 0.1   # per coppia incompatibile, per ciclo
const ZEN_RELIEF := 2            # Stress e Stanchezza
const ZEN_CAPACITY := 2          # persone per livello che ne beneficiano
const LOW_HARMONY_STRESS := 1
const UNPAID_STRESS := 3
# Eventi
const VICTORY_STRESS := 5
const DEFEAT_STRESS := 15
const COMBAT_INJURY := 30     # Salute persa da un Pilota con la navicella distrutta
const DEFEAT_INJURY := 10     # Salute persa in più da ogni Pilota in sconfitta
const ROOM_HIT_INJURY := 10   # Salute persa da chi è in una stanza colpita dal nemico
const SURGE_INJURY := 5       # Salute persa da chi è in una stanza in sovratensione
## Stress medio oltre cui la base perde Sanità Mentale
const STRESS_SANITY_THRESHOLD := 60


var _harmony_manager: HarmonyManager


func setup(harmony_manager: HarmonyManager) -> void:
	_harmony_manager = harmony_manager


## Un ciclo di lavoro: effetto della stanza in cui si trova ciascuno.
## rolls: numeri casuali in [0, 1) per i test (litigi in Sala Giochi).
## Ritorna { learned: [testo], overindulging: [nomi], worn_out: [nomi] } per gli avvisi.
func on_cycle(salaries_paid: bool, rolls: Array = []) -> Dictionary:
	var report := { "learned": [], "overindulging": [], "worn_out": [] }
	var graph: BaseGraph = GameState.base_graph
	var zen_seats := {}   # posti rimasti nei Giardini Zen in questo ciclo
	for s in GameState.staff:
		var room: RoomData = graph.nodes.get(s.assigned_room_id) if graph != null else null
		if room != null:
			s.room_cycles += 1
		var was_fresh: bool = s.stanchezza < ShiftManager.EXHAUSTED
		var eating: bool = s.on_break == ShiftManager.Break.PASTO
		if eating and not Canteen.serves(room) and Canteen.is_needed():
			s.stress += Canteen.ALONE
		if room == null:
			s.stanchezza -= REST_IDLE
			s.salute += REST_HEALING
			if s.on_break == ShiftManager.Break.RIPOSO:
				s.stress -= _share(SLEEP_RELIEF, GameState.day_cycle)
		elif StaffRules.is_on_duty(s, room):
			_work(s, true)
		elif room.type in RoomData.CARE_ROOMS:
			if room.powered and room.is_active:
				match room.type:
					RoomData.RoomType.ALLOGGI:
						s.stanchezza -= REST_QUARTERS
						s.salute += REST_HEALING
						if Schedule.enforced:
							s.stress -= _share(SLEEP_RELIEF, s.room_cycles)
					RoomData.RoomType.BAR:
						s.stress -= BAR_RELIEF
						if s.room_cycles > BAR_SAFE_CYCLES:
							s.salute -= BAR_ABUSE_INJURY
							if s.room_cycles == BAR_SAFE_CYCLES + 1:
								report["overindulging"].append(s.name)
					RoomData.RoomType.INFERMERIA:
						s.stanchezza -= BED_REST
						s.salute += _healing(room)
					RoomData.RoomType.BIBLIOTECA:
						s.stress -= LIBRARY_RELIEF
						s.stanchezza -= LIBRARY_REST
					RoomData.RoomType.MENSA:
						if eating:
							s.stress -= Canteen.RELIEF
							s.stanchezza -= Canteen.REST
					RoomData.RoomType.ADDESTRAMENTO:
						s.stanchezza += TRAINING_FATIGUE
						var learned := _train(s, room)
						if learned != "":
							report["learned"].append(learned)
					RoomData.RoomType.SALA_GIOCHI:
						s.stress -= GAME_ROOM_RELIEF
						s.stanchezza += GAME_ROOM_FATIGUE
					RoomData.RoomType.GIARDINO_ZEN:
						var seats: int = zen_seats.get(room.id, ZEN_CAPACITY * room.level)
						if seats > 0:
							s.stress -= ZEN_RELIEF
							s.stanchezza -= ZEN_RELIEF
							zen_seats[room.id] = seats - 1
		else:
			_work(s, s.role == StaffData.Role.MANUTENTORE_BASE)
		if GameState.armonia < SanityManager.LOW_HARMONY:
			s.stress += LOW_HARMONY_STRESS
		if not salaries_paid and s.id in GameState.unpaid_staff:
			s.stress += UNPAID_STRESS
		# Tecnologia Rigenerazione cellulare
		if ResearchManager.has("rigenerazione"):
			s.salute += 1
		_clamp(s)
		if was_fresh and s.stanchezza >= ShiftManager.EXHAUSTED:
			report["worn_out"].append(s.name)
	_game_room_social(rolls)
	return report


## Salute ridata a un malato in un'ora. Cura solo un Medico di turno: se no si resta a letto ad aspettarlo.
static func _healing(room: RoomData) -> int:
	if not StaffRules.is_manned(room):
		return REST_HEALING
	# Tesi Magnetica: il campo di un Generatore vicino disturba le apparecchiature
	var healing: int = MagneticManager.INTERFERENCE_HEALING if MagneticManager.is_interfered(room.id) else INFIRMARY_HEALING
	# Tecnologia Terapia avanzata: cura il doppio
	return roundi(healing * (2 if ResearchManager.has("terapia_avanzata") else 1) * StaffRules.medic_factor(room))


## Un'ora di lavoro (busy) o d'attesa: la Resistenza la rende meno faticosa, gli straordinari di più.
func _work(s: StaffData, busy: bool) -> void:
	if not Schedule.enforced:
		s.stanchezza += WORK_FATIGUE
		return
	var hour := maxi(s.room_cycles, 1)
	s.stanchezza += _share((WORK_FATIGUE if busy else WAIT_FATIGUE) * (1.0 - TOUGHNESS * s.stats.get("resistenza", 0)), hour)
	if busy:
		s.stress += _share(WORK_STRESS, hour)
	if Schedule.is_overtime(s):
		s.stanchezza += OVERTIME_FATIGUE
		s.stress += OVERTIME_STRESS


## La parte intera che tocca alla k-esima ora di una quantità con la virgola: 0,5 all'ora fa 1
## punto ogni due ore.
static func _share(rate: float, k: int) -> int:
	return int(rate * k) - int(rate * (k - 1))


## Un'ora di Addestramento: ogni tanto +1 all'abilità che si sta allenando, fin dove arriva la
## stanza. Ritorna l'avviso o "".
func _train(s: StaffData, room: RoomData) -> String:
	var stat := Schedule.training(s, Schedule.cap_of(room.level))
	if stat == "":
		return ""
	s.training[stat] = s.training.get(stat, 0) + 1
	if s.training[stat] < Schedule.hours_needed(s.stats[stat]):
		return ""
	s.training.erase(stat)
	s.stats[stat] += 1
	return "%s migliora in %s (%d)" % [s.name, stat, s.stats[stat]]


## Sala Giochi: con almeno 2 persone cresce l'Armonia, ma le coppie incompatibili litigano.
func _game_room_social(rolls: Array) -> void:
	if _harmony_manager == null:
		return
	for room in GameState.base_graph.nodes.values():
		if room.type != RoomData.RoomType.SALA_GIOCHI or not room.powered or not room.is_active:
			continue
		var players: Array = GameState.staff.filter(func(s): return s.assigned_room_id == room.id)
		if players.size() < 2:
			continue
		_harmony_manager.modify_armonia(GAME_ROOM_HARMONY)
		for i in range(players.size()):
			for j in range(i + 1, players.size()):
				if not players[i].is_compatible_with(players[j]):
					var roll: float = rolls.pop_front() if not rolls.is_empty() else randf()
					if roll < GAME_ROOM_QUARREL:
						_harmony_manager.generate_diverbio(players[i], players[j], "Lite in Sala Giochi")


## Dopo uno scontro: stress per tutti i Piloti, ferite in base ai danni della navicella.
## navicelle: quelle di CombatManager, { pilot, hp, max_hp }.
func on_combat_ended(victory: bool, navicelle: Array) -> void:
	for nav in navicelle:
		var pilot: StaffData = nav["pilot"]
		var lost := 1.0 - float(nav["hp"]) / maxf(nav["max_hp"], 1.0)
		pilot.salute -= int(COMBAT_INJURY * lost)
		if not victory:
			pilot.salute -= DEFEAT_INJURY
		var stress: int = VICTORY_STRESS if victory else DEFEAT_STRESS
		# Tecnologia Sincronia potenziata: Stress da combattimento dimezzato
		pilot.stress += stress / 2 if ResearchManager.has("sincronia") else stress
		_clamp(pilot)


## Il nemico (o una sovratensione) colpisce una stanza: chi è dentro si ferisce.
func on_room_hit(room_id: int, injury: int = ROOM_HIT_INJURY) -> Array[StaffData]:
	var hurt: Array[StaffData] = []
	for s in GameState.staff:
		if s.assigned_room_id == room_id:
			s.salute -= injury
			_clamp(s)
			hurt.append(s)
	return hurt


## Stress medio del personale (0 se non c'è nessuno).
func average_stress() -> float:
	if GameState.staff.is_empty():
		return 0.0
	var total := 0
	for s in GameState.staff:
		total += s.stress
	return float(total) / GameState.staff.size()


## Piloti del Robot feriti (Salute sotto StaffData.INJURED_HEALTH).
func injured_pilots() -> Array[StaffData]:
	var result: Array[StaffData] = []
	if GameState.robot == null:
		return result
	for s in GameState.staff:
		if s.id in GameState.robot.assigned_pilots and s.is_injured():
			result.append(s)
	return result


## Piloti del Robot che non possono pilotare: feriti o (Psicotronica) in preda alla follia.
func unfit_pilots() -> Array[StaffData]:
	var result: Array[StaffData] = []
	if GameState.robot == null:
		return result
	for s in GameState.staff:
		if s.id in GameState.robot.assigned_pilots and not s.can_pilot():
			result.append(s)
	return result


func _clamp(s: StaffData) -> void:
	s.salute = clampi(s.salute, 0, 100)
	s.stanchezza = clampi(s.stanchezza, 0, 100)
	s.stress = clampi(s.stress, 0, 100)
