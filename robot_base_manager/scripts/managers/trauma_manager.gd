# trauma_manager.gd - Traumi, PTSD, Berserk e Catatonia (GDD §4.3)
# I combattimenti (e la morte dei colleghi) lasciano un Trauma, visibile solo come
# stato. Da TRAUMATIZED il Pilota ha incubi (Stress) e, se mandato a combattere, a ogni
# turno può crollare:
#   - Berserk: attacca sempre ignorando gli ordini, fa e subisce più danni; a fine
#     scontro continua a combattere, ferisce i compagni e danneggia l'Hangar;
#   - Catatonia: si blocca e non agisce; a fine scontro resta catatonico per un po'.
# Si cura con terapia (Infermeria), meditazione (Giardino Zen) o riposo lungo (Alloggi).
class_name TraumaManager
extends Node

enum Breakdown { NONE, BERSERK, CATATONIA }

# Accumulo
const COMBAT_TRAUMA := 5          # ogni scontro
const HEAVY_DAMAGE_TRAUMA := 20   # navicella sotto metà HP
const SHIP_LOST_TRAUMA := 40      # navicella distrutta
const DEFEAT_TRAUMA := 15
const DEATH_TRAUMA := 30          # tutti, quando muore un collega
const BREAKDOWN_TRAUMA := 20      # dopo un crollo
# Effetti e cure, per ciclo
const NIGHTMARE_STRESS := 1
const THERAPY := 2                # Infermeria
const MEDITATION := 1             # Giardino Zen
const LONG_REST := 1              # Alloggi, dopo LONG_REST_CYCLES di fila
const LONG_REST_CYCLES := 4         # era 12: con gli orari si dorme meno di fila, ma ogni notte
# Crollo in combattimento: probabilità per turno (trauma − TRAUMATIZED) / BREAK_DIVISOR
const BREAK_DIVISOR := 200.0
const BERSERK_DAMAGE := 1.5       # danni fatti e subiti
const CATATONIA_CYCLES := 24      # 2 minuti
const LAUNCH_LOYALTY := 10        # Lealtà persa da chi viene mandato a combattere traumatizzato
# Berserk a fine scontro
const RAMPAGE_INJURY := 15        # Salute persa da ogni compagno d'equipaggio
const RAMPAGE_DAMAGE := 20        # all'Hangar
const RAMPAGE_RELATION := 10

var _damage_manager: DamageManager


func setup(damage_manager: DamageManager) -> void:
	_damage_manager = damage_manager


static func add_trauma(s: StaffData, amount: int) -> void:
	s.trauma = clampi(s.trauma + amount, 0, 100)


## Probabilità di crollo per turno di combattimento.
static func breakdown_chance(s: StaffData) -> float:
	return maxf(s.trauma - StaffData.TRAUMATIZED, 0) / BREAK_DIVISOR


## Quale crollo: il carattere rende più probabile il Berserk (Aggressivo, Impulsivo)
## o la Catatonia (Prudente, Analitico, Solitario). roll in [0, 1).
static func breakdown_kind(s: StaffData, roll: float) -> Breakdown:
	var berserk_weight := 0.5
	for t in [s.primary_trait, s.secondary_trait]:
		if t in [StaffData.Trait.AGGRESSIVO, StaffData.Trait.IMPULSIVO]:
			berserk_weight += 0.25
		elif t in [StaffData.Trait.PRUDENTE, StaffData.Trait.ANALITICO, StaffData.Trait.SOLITARIO]:
			berserk_weight -= 0.25
	return Breakdown.BERSERK if roll < berserk_weight else Breakdown.CATATONIA


## A ogni turno: i Piloti traumatizzati ancora lucidi possono crollare.
## Segna nav["breakdown"] e ritorna i testi dei crolli avvenuti.
static func check_breakdowns(navicelle: Array) -> Array:
	var texts := []
	for nav in navicelle:
		if nav["hp"] <= 0 or nav.get("breakdown", Breakdown.NONE) != Breakdown.NONE:
			continue
		var pilot: StaffData = nav["pilot"]
		var chance := breakdown_chance(pilot)
		if chance <= 0.0 or randf() >= chance:
			continue
		nav["breakdown"] = breakdown_kind(pilot, randf())
		texts.append("%s %s" % [pilot.name,
			"va in BERSERK e non ascolta più gli ordini!" if nav["breakdown"] == Breakdown.BERSERK
			else "cade in CATATONIA e si blocca!"])
	return texts


## Fine scontro: accumulo di Trauma e conseguenze dei crolli.
## Ritorna i testi delle conseguenze (Berserk che continua a combattere, Catatonia).
func on_combat_ended(victory: bool, navicelle: Array) -> Array:
	var texts := []
	var crew: Array = navicelle.map(func(n): return n["pilot"])
	for nav in navicelle:
		var pilot: StaffData = nav["pilot"]
		var trauma := COMBAT_TRAUMA
		if nav["hp"] <= 0:
			trauma += SHIP_LOST_TRAUMA
		elif nav["hp"] < nav["max_hp"] / 2:
			trauma += HEAVY_DAMAGE_TRAUMA
		if not victory:
			trauma += DEFEAT_TRAUMA
		match nav.get("breakdown", Breakdown.NONE):
			Breakdown.BERSERK:
				trauma += BREAKDOWN_TRAUMA
				texts.append(_rampage(pilot, crew))
			Breakdown.CATATONIA:
				trauma += BREAKDOWN_TRAUMA
				pilot.catatonic_cycles = CATATONIA_CYCLES
				texts.append("%s è ancora catatonico: per %d s non lavora e non pilota." % [
					pilot.name, CATATONIA_CYCLES * ResourceManager.BASE_PRODUCTION_INTERVAL])
		add_trauma(pilot, trauma)
	GameState.staff_changed.emit()
	return texts


## Il Berserk continua a combattere dopo la fine dello scontro: ferisce i compagni
## e danneggia l'Hangar; l'equipaggio non glielo perdona.
func _rampage(berserk: StaffData, crew: Array) -> String:
	for mate in crew:
		if mate == berserk:
			continue
		mate.salute = clampi(mate.salute - RAMPAGE_INJURY, 0, 100)
		RelationsManager.modify(berserk.id, mate.id, -RAMPAGE_RELATION)
	var hangar: int = LaunchBays.berths().get(berserk.id, -1)
	if hangar == -1:
		for room in GameState.base_graph.nodes.values():
			if LaunchBays.is_hangar(room):
				hangar = room.id
	if hangar != -1 and _damage_manager != null:
		_damage_manager.apply_damage_to_room(hangar, RAMPAGE_DAMAGE, "furia di %s" % berserk.name)
		GameState.room_changed.emit()
	return "%s continua a combattere dopo lo scontro: colpisce i compagni e danneggia l'Hangar!" % berserk.name


## Un ciclo: incubi per i traumatizzati, cure nelle stanze, catatonia che passa.
func on_cycle() -> void:
	for s in GameState.staff:
		if s.catatonic_cycles > 0:
			s.catatonic_cycles -= 1
		if s.is_traumatized():
			s.stress = clampi(s.stress + NIGHTMARE_STRESS, 0, 100)
		var room: RoomData = GameState.base_graph.nodes.get(s.assigned_room_id)
		if room == null or not room.powered or not room.is_active or not StaffRules.is_manned(room):
			continue
		match room.type:
			RoomData.RoomType.INFERMERIA:
				# Conta l'Empatia del Medico
				add_trauma(s, -maxi(roundi(THERAPY * (2 if ResearchManager.has("terapia_avanzata") else 1)
					* StaffRules.medic_factor(room, "empatia")), 1))
			RoomData.RoomType.GIARDINO_ZEN:
				add_trauma(s, -MEDITATION)
			RoomData.RoomType.ALLOGGI:
				if s.room_cycles >= LONG_REST_CYCLES:
					add_trauma(s, -LONG_REST)


## Un collega è morto davanti a tutti.
static func on_death_witnessed() -> void:
	for s in GameState.staff:
		add_trauma(s, DEATH_TRAUMA)
