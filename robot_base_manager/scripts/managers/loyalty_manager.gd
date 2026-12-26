# loyalty_manager.gd - Lealtà del personale verso il Dr. Genesis (GDD §4.4)
# Sale con stipendi regolari, vittorie e risposte apprezzate agli eventi; scende con
# stipendi non pagati, sconfitte, morti tra i colleghi e risposte sgradite.
# Effetti (in StaffData): rendimento +10% da 75, −20% sotto 25, e sotto 25 i Piloti
# possono rifiutare gli ordini offensivi in combattimento.
class_name LoyaltyManager
extends Node

const PAY_PERIOD := 12        # cicli (1 minuto) di stipendi regolari per +1
const PAID_LOYALTY := 1
const UNPAID_LOYALTY := 3
const VICTORY_LOYALTY := 3    # Piloti dopo una vittoria
const DEFEAT_LOYALTY := 2     # Piloti dopo una sconfitta
const DEATH_LOYALTY := 10     # tutti, quando muore un collega

var _paid_cycles := 0


static func modify(s: StaffData, delta: int) -> void:
	s.lealta = clampi(s.lealta + delta, 0, 100)


## Un ciclo di stipendi: regolari per un minuto → +1, non pagati → −3 subito a chi
## è rimasto senza.
func on_cycle(salaries_paid: bool) -> void:
	if not salaries_paid:
		_paid_cycles = 0
		for s in GameState.staff:
			if s.id in GameState.unpaid_staff:
				modify(s, -UNPAID_LOYALTY)
		return
	_paid_cycles += 1
	if _paid_cycles >= PAY_PERIOD:
		_paid_cycles = 0
		for s in GameState.staff:
			modify(s, PAID_LOYALTY)


static func on_combat_ended(victory: bool, pilots: Array) -> void:
	for p in pilots:
		modify(p, VICTORY_LOYALTY if victory else -DEFEAT_LOYALTY)


## Un collega è morto: chi resta si chiede se valga la pena.
static func on_death() -> void:
	for s in GameState.staff:
		modify(s, -DEATH_LOYALTY)
