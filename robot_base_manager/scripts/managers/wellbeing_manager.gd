# wellbeing_manager.gd - Salute, Stanchezza e Stress del personale (GDD §4.1)
# Le stanze cambiano lo stato di chi ci si trova: Alloggi → Stanchezza,
# Bar → Stress, Infermeria → Salute (solo se alimentate). Lavorare stanca;
# combattimenti, Armonia bassa e stipendi non pagati stressano; ferite e
# colpi alla base tolgono Salute. Stanchezza e Stress riducono il rendimento
# (StaffData.get_efficiency); con Salute sotto 30 un Pilota non può pilotare.
class_name WellbeingManager
extends Node

# Effetti per ciclo di lavoro (5 s)
const REST_QUARTERS := 6      # Stanchezza recuperata negli Alloggi
const REST_IDLE := 2          # Stanchezza recuperata senza una stanza
const WORK_FATIGUE := 2       # Stanchezza accumulata in una stanza di lavoro
const BAR_RELIEF := 5         # Stress smaltito al Bar
const INFIRMARY_HEALING := 5  # Salute recuperata in Infermeria
const REST_HEALING := 1       # Salute recuperata riposando (Alloggi o nessuna stanza)
# Stanze sociali: ognuna ha un bonus e un malus
const BAR_SAFE_CYCLES := 6       # dopo 30 s di fila al Bar si comincia a esagerare
const BAR_ABUSE_INJURY := 1      # Salute persa a ciclo oltre BAR_SAFE_CYCLES
const LIBRARY_STUDY_CYCLES := 6  # ogni 30 s di studio +1 alla statistica più bassa
const LIBRARY_FATIGUE := 2
const GAME_ROOM_RELIEF := 3
const GAME_ROOM_FATIGUE := 1     # si fa tardi
const GAME_ROOM_HARMONY := 1     # Armonia per ciclo, con almeno 2 persone a giocare
const GAME_ROOM_QUARREL := 0.1   # per coppia incompatibile, per ciclo
const ZEN_RELIEF := 2            # Stress e Stanchezza
const ZEN_CAPACITY := 2          # persone per livello che ne beneficiano
const MAX_STAT := StaffData.MAX_STAT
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
## Ritorna { learned: [testo], overindulging: [nomi] } per gli avvisi.
func on_cycle(salaries_paid: bool, rolls: Array = []) -> Dictionary:
	var report := { "learned": [], "overindulging": [] }
	var graph: BaseGraph = GameState.base_graph
	var zen_seats := {}   # posti rimasti nei Giardini Zen in questo ciclo
	for s in GameState.staff:
		var room: RoomData = graph.nodes.get(s.assigned_room_id) if graph != null else null
		if room != null:
			s.room_cycles += 1
		if room == null:
			s.stanchezza -= REST_IDLE
			s.salute += REST_HEALING
		elif room.type in RoomData.CARE_ROOMS:
			# L'Infermeria cura solo con un Medico; le altre stanze di cura funzionano da sole
			if room.powered and room.is_active and StaffRules.is_staffed(room):
				match room.type:
					RoomData.RoomType.ALLOGGI:
						s.stanchezza -= REST_QUARTERS
						s.salute += REST_HEALING
					RoomData.RoomType.BAR:
						s.stress -= BAR_RELIEF
						if s.room_cycles > BAR_SAFE_CYCLES:
							s.salute -= BAR_ABUSE_INJURY
							if s.room_cycles == BAR_SAFE_CYCLES + 1:
								report["overindulging"].append(s.name)
					RoomData.RoomType.INFERMERIA:
						# Tesi Magnetica: il campo di un Generatore vicino disturba le apparecchiature
						var healing: int = MagneticManager.INTERFERENCE_HEALING if MagneticManager.is_interfered(room.id) \
							else INFIRMARY_HEALING
						# Tecnologia Terapia avanzata: cura il doppio
						s.salute += roundi(healing * (2 if ResearchManager.has("terapia_avanzata") else 1)
							* StaffRules.medic_factor(room))
					RoomData.RoomType.BIBLIOTECA:
						s.stanchezza += LIBRARY_FATIGUE
						if s.room_cycles % LIBRARY_STUDY_CYCLES == 0:
							var learned := _study(s)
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
			s.stanchezza += WORK_FATIGUE
		if GameState.armonia < SanityManager.LOW_HARMONY:
			s.stress += LOW_HARMONY_STRESS
		if not salaries_paid and s.id in GameState.unpaid_staff:
			s.stress += UNPAID_STRESS
		# Tecnologia Rigenerazione cellulare
		if ResearchManager.has("rigenerazione"):
			s.salute += 1
		_clamp(s)
	_game_room_social(rolls)
	return report


## Biblioteca: +1 alla statistica più bassa (fino a MAX_STAT). Ritorna l'avviso o "".
func _study(s: StaffData) -> String:
	var lowest := ""
	for stat in s.stats:
		if s.stats[stat] < MAX_STAT and (lowest == "" or s.stats[stat] < s.stats[lowest]):
			lowest = stat
	if lowest == "":
		return ""
	s.stats[lowest] += 1
	return "%s migliora in %s (%d)" % [s.name, lowest, s.stats[lowest]]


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
