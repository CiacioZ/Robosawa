# staff_data.gd - Dati di un membro del personale della base
class_name StaffData
extends Resource

# Nuovi ruoli sempre in coda: i salvataggi memorizzano il ruolo come intero
enum Role { PILOTA, TECNICO_HANGAR, MANUTENTORE_BASE, ADDETTO_SICUREZZA, TECNICO_LABORATORIO, MEDICO }
enum Trait { AGGRESSIVO, PRUDENTE, ANALITICO, IMPULSIVO, COOPERATIVO, SOLITARIO }

@export var id: int
@export var name: String
@export var role: Role
@export var stats: Dictionary = {}
@export var primary_trait: Trait
@export var secondary_trait: Trait
@export var primary_trait_discovered: bool = false
@export var secondary_trait_discovered: bool = false
@export var work_cycles: int = 0
@export var assigned_room_id: int = -1
@export var assigned_to_robot: bool = false
## Posto: la stanza in cui lavora o aspetta e a cui torna dopo una pausa (-1 = nessuno)
@export var post_room_id: int = -1
## Che cosa fa fuori dal lavoro (ShiftManager.Break): 0 = è al suo posto
@export var on_break: int = 0
## Mandato a mano in una stanza per le persone: ci resta finché non si è ripreso
@export var by_hand: bool = false
## Ha mollato tutto per lo Stress: si rilassa finché non si è calmato (ShiftManager)
@export var collapsed: bool = false
# Orario (Schedule)
## Fa il turno di notte
@export var night_shift: bool = false
## Le sue ore, se diverse da quelle del ruolo ({} = quelle del ruolo)
@export var schedule: Dictionary = {}
## L'abilità da allenare in Addestramento ("" = la più bassa) e le ore già fatte per ognuna
@export var focus: String = ""
@export var training: Dictionary = {}
# Stati della persona (GDD §4.1), 0-100
@export var salute: int = 100
@export var stanchezza: int = 0
@export var stress: int = 0
## Lealtà verso il Dr. Genesis (GDD §4.4), 0-100
@export var lealta: int = 50
## Aumento di stipendio concesso (Fondi in più a ciclo)
@export var salary_bonus: int = 0
## Richieste di aumento rimandate con una promessa (rendono più insistenti)
@export var raise_promises: int = 0
## Cicli prima di poter chiedere di nuovo un aumento
@export var raise_cooldown: int = 0
## Trauma (GDD §4.3), 0-100, visibile solo come stato: sereno, scosso, traumatizzato
@export var trauma: int = 0
## Cicli rimanenti di catatonia dopo un crollo in combattimento
@export var catatonic_cycles: int = 0
## Cicli di lavoro consecutivi nella stanza attuale (si azzera cambiando stanza)
@export var room_cycles: int = 0
## Tesi Psicotronica: in preda alla follia (non lavora e non pilota finché non si calma)
@export var mad: bool = false
## Esperienza di combattimento (Piloti): a ogni soglia (xp_needed) +1 alla statistica più bassa
@export var experience: int = 0
@export var promotions: int = 0
## Il volto (colonna dei fogli del personale); -1 = si ricava dal nome, come nelle partite di prima
@export var face: int = -1

const ROLE_STATS := {
	Role.PILOTA: ["attacco", "difesa", "tecnica"],
	Role.TECNICO_HANGAR: ["meccanica", "precisione", "resistenza"],
	Role.MANUTENTORE_BASE: ["riparazione", "efficienza", "resistenza"],
	Role.ADDETTO_SICUREZZA: ["vigilanza", "reattivita", "resistenza"],
	Role.TECNICO_LABORATORIO: ["analisi", "creativita", "concentrazione"],
	Role.MEDICO: ["medicina", "empatia", "resistenza"]
}

## A che cosa serve ogni abilità (nelle schede)
const STAT_USES := {
	"attacco": "i danni che fa in combattimento",
	"difesa": "i danni che prende in combattimento",
	"tecnica": "mira e danni, l'aggancio, le prove contro il Boss",
	"meccanica": "la velocità con cui ripara il Robot, in Officina e nel duello col Boss",
	"precisione": "la resa dell'Officina e il lancio dei componenti del Modulare",
	"resistenza": "si stanca meno al lavoro; le guardie reggono più colpi",
	"riparazione": "la velocità con cui ripara stanze e corridoi",
	"efficienza": "la resa di Generatori, Fonderia e Deposito Scorie",
	"vigilanza": "i colpi contro gli intrusi",
	"reattivita": "i colpi contro gli intrusi",
	"analisi": "la velocità delle ricerche",
	"creativita": "la resa della Serra",
	"concentrazione": "i Dati del Laboratorio",
	"medicina": "le cure in Infermeria",
	"empatia": "la terapia dei traumi",
}

const RECRUIT_COSTS := {
	Role.PILOTA: 20,
	Role.TECNICO_HANGAR: 15,
	Role.MANUTENTORE_BASE: 15,
	Role.ADDETTO_SICUREZZA: 15,
	Role.TECNICO_LABORATORIO: 15,
	Role.MEDICO: 15
}

## Sotto questa Salute un Pilota è ferito e non può pilotare
const INJURED_HEALTH := 30
## Lealtà: da LOYAL in su +10% di rendimento; sotto DISLOYAL −20% e disobbedienza
const LOYAL := 75
const DISLOYAL := 25
const MAX_DISOBEDIENCE := 0.3
## Trauma: da SHAKEN scosso, da TRAUMATIZED traumatizzato (PTSD)
const SHAKEN := 25
const TRAUMATIZED := 50

## Stipendio in Fondi pagato a ogni ciclo di produzione, per ogni membro del personale
const SALARY_PER_CYCLE := 1

const DISCOVERY_THRESHOLDS := { "primary": 3, "secondary": 6 }

const TRAIT_COMPATIBILITY := {
	Trait.ANALITICO: { "bonus_rooms": [RoomData.RoomType.LABORATORIO], "bonus_roles": [Role.TECNICO_LABORATORIO] },
	Trait.IMPULSIVO: { "bonus_rooms": [RoomData.RoomType.HANGAR, RoomData.RoomType.HANGAR_NAVICELLA], "bonus_roles": [Role.TECNICO_HANGAR] },
	Trait.COOPERATIVO: { "bonus_condition": "multi_staff" },
	Trait.SOLITARIO: { "malus_condition": "multi_staff" },
	Trait.PRUDENTE: { "bonus_roles": [Role.MANUTENTORE_BASE, Role.ADDETTO_SICUREZZA] },
	Trait.AGGRESSIVO: { "bonus_roles": [Role.ADDETTO_SICUREZZA, Role.PILOTA] }
}

const INCOMPATIBLE_PAIRS := [
	[Trait.AGGRESSIVO, Trait.PRUDENTE],
	[Trait.IMPULSIVO, Trait.ANALITICO],
	[Trait.COOPERATIVO, Trait.SOLITARIO]
]


## Il nome di battesimo, per gli spazi stretti e per la radio in battaglia.
func short_name() -> String:
	return name if face < 0 else name.get_slice(" ", 0)


func generate_random_stats() -> void:
	for stat_name in ROLE_STATS[role]:
		stats[stat_name] = randi_range(1, 10)


func generate_random_traits() -> void:
	var traits = Trait.values()
	primary_trait = traits[randi() % traits.size()]
	var remaining = traits.filter(func(t): return t != primary_trait)
	secondary_trait = remaining[randi() % remaining.size()]


## Rendimento al lavoro e in combattimento: cala con Stanchezza e Stress.
## 1.0 a riposo e sereno, 0.4 sfinito e sotto massimo stress.
func get_efficiency() -> float:
	if mad or catatonic_cycles > 0:
		return 0.0
	var loyalty := 0.1 if lealta >= LOYAL else (-0.2 if lealta < DISLOYAL else 0.0)
	return 1.0 - 0.3 * stanchezza / 100.0 - 0.3 * stress / 100.0 + loyalty


const MAX_STAT := 10
const XP_VICTORY := 4             # raddoppiati il 2026-12-26, con la metà degli scontri
const XP_DEFEAT := 2
const XP_PER_STAT := 4          # il miglioramento n costa n × XP_PER_STAT
## Gradi per numero di miglioramenti ottenuti in battaglia
const RANKS := [[6, "Asso"], [4, "Veterano"], [2, "Esperto"], [0, "Recluta"]]


## Dopo uno scontro: esperienza, e a ogni soglia +1 alla statistica più bassa (fino a
## MAX_STAT). Ritorna l'avviso del miglioramento o "".
func gain_experience(victory: bool) -> String:
	var lowest := ""
	for stat in stats:
		if stats[stat] < MAX_STAT and (lowest == "" or stats[stat] < stats[lowest]):
			lowest = stat
	if lowest == "":
		return ""
	experience += XP_VICTORY if victory else XP_DEFEAT
	if experience < xp_needed():
		return ""
	experience -= xp_needed()
	stats[lowest] += 1
	promotions += 1
	return "🎖 %s migliora in %s (%d)" % [name, lowest, stats[lowest]]


## Esperienza per il prossimo miglioramento: ogni volta serve di più.
func xp_needed() -> int:
	return XP_PER_STAT * (promotions + 1)


func rank() -> String:
	for r in RANKS:
		if promotions >= r[0]:
			return r[1]
	return RANKS[-1][1]


## Senza stipendio nell'ultimo ciclo: incrocia le braccia (resta ai comandi del Robot).
func is_on_strike() -> bool:
	return id in GameState.unpaid_staff


## Rendimento nelle stanze: zero durante uno sciopero.
func get_work_efficiency() -> float:
	return 0.0 if is_on_strike() else get_efficiency()


## Probabilità di rifiutare un ordine offensivo in combattimento (GDD §4.4):
## 0 da DISLOYAL in su, fino a MAX_DISOBEDIENCE con Lealtà 0.
func disobedience_chance() -> float:
	if lealta >= DISLOYAL:
		return 0.0
	return MAX_DISOBEDIENCE * float(DISLOYAL - lealta) / DISLOYAL


## Stipendio a ciclo, con l'eventuale aumento concesso.
func get_salary() -> int:
	return SALARY_PER_CYCLE + salary_bonus


func is_injured() -> bool:
	return salute < INJURED_HEALTH


## Un Pilota può salire sul Robot se non è ferito, folle o catatonico.
## Un Pilota traumatizzato può partire, ma solo con la conferma del Dr. Genesis.
func can_pilot() -> bool:
	return not is_injured() and not mad and catatonic_cycles == 0


func is_traumatized() -> bool:
	return trauma >= TRAUMATIZED


## Stato del trauma mostrato al giocatore (il valore resta nascosto).
func trauma_state() -> String:
	if trauma >= TRAUMATIZED:
		return "traumatizzato"
	if trauma >= SHAKEN:
		return "scosso"
	return "sereno"


## Due persone sono incompatibili se i loro caratteri principali sono opposti
## (INCOMPATIBLE_PAIRS). Il secondo carattere non conta: contandolo, 6 coppie su 10
## erano incompatibili e in ogni stanza si litigava (2026-11-21); così è circa 1 su 6,
## e scoperto il carattere principale si sa chi tenere separato.
func is_compatible_with(other: StaffData) -> bool:
	for pair in INCOMPATIBLE_PAIRS:
		if (primary_trait == pair[0] and other.primary_trait == pair[1]) or \
		   (primary_trait == pair[1] and other.primary_trait == pair[0]):
			return false
	return true


func check_discovery() -> void:
	if work_cycles >= DISCOVERY_THRESHOLDS.primary and not primary_trait_discovered:
		primary_trait_discovered = true
	if work_cycles >= DISCOVERY_THRESHOLDS.secondary and not secondary_trait_discovered:
		secondary_trait_discovered = true
