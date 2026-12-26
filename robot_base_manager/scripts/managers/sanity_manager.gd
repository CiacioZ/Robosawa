# sanity_manager.gd - Sanità Mentale del personale (GDD §2.1)
# Distinta dall'Armonia: misura lo stress della base. Scende con gli scioperi (stipendi non pagati),
# combattimenti e Armonia bassa; risale con calma e stipendi regolari.
# A 0 il personale si ammutina: Game Over.
class_name SanityManager
extends Node

signal mutiny

const UNPAID_SALARY_LOSS := 1    # per ciclo di sciopero, qualunque sia il numero di scioperanti
const LOW_HARMONY_LOSS := 1      # Armonia sotto LOW_HARMONY
const CALM_RECOVERY := 1         # stipendi pagati e Armonia almeno CALM_HARMONY
const LOW_HARMONY := 25
const CALM_HARMONY := 40
const VICTORY_STRESS := 3
const DEFEAT_STRESS := 5
const DARK_QUARTERS_LOSS := 1    # per ciclo, se degli Alloggi restano al buio
const STAFF_STRESS_LOSS := 1     # per ciclo, se lo Stress medio del personale è alto

## Variazioni effettive di Sanità accumulate per causa (per spiegare al giocatore dove se ne va).
var flow := {}


## Modifica la Sanità Mentale (0-100). Emette mutiny quando arriva a 0.
func modify_sanita(delta: int, cause := "altro") -> void:
	var before := GameState.sanita
	GameState.sanita = clampi(GameState.sanita + delta, 0, 100)
	if GameState.sanita != before:
		flow[cause] = flow.get(cause, 0) + GameState.sanita - before
	if GameState.sanita != before:
		GameState.sanita_changed.emit(GameState.sanita)
	if GameState.sanita == 0 and before > 0:
		mutiny.emit()


## Effetto di un ciclo di lavoro, dopo gli stipendi.
func on_cycle(salaries_paid: bool) -> void:
	if not salaries_paid:
		modify_sanita(-UNPAID_SALARY_LOSS, "stipendi")
	if GameState.armonia < LOW_HARMONY:
		modify_sanita(-LOW_HARMONY_LOSS, "armonia")
	elif salaries_paid and GameState.armonia >= CALM_HARMONY:
		modify_sanita(CALM_RECOVERY, "calma")


## Stress del combattimento: una sconfitta pesa molto più di una vittoria.
func on_combat_ended(victory: bool) -> void:
	modify_sanita(-(VICTORY_STRESS if victory else DEFEAT_STRESS), "vittorie" if victory else "sconfitte")


## Alloggi senza energia: il personale dorme al buio.
func on_dark_quarters(count: int) -> void:
	if count > 0:
		modify_sanita(-DARK_QUARTERS_LOSS, "alloggi al buio")


## Personale stressato in media oltre la soglia: la base perde Sanità.
func on_staff_stress(average_stress: float) -> void:
	if average_stress > WellbeingManager.STRESS_SANITY_THRESHOLD:
		modify_sanita(-STAFF_STRESS_LOSS, "stress")


func is_mutiny() -> bool:
	return GameState.sanita <= 0
