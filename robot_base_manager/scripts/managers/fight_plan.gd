# fight_plan.gd - Quanto si gioca di uno scontro (2026-12-26)
# I primi scontri aggiungono le fasi un po' alla volta: prima solo la Sortita, poi Aggancio e
# Boss, poi il Colpo Finale. Da lì in poi si giocano per intero gli scontri che contano
# (nemesi, Black Robot, duello, Generale, assalto finale, una famiglia mai vista); quelli comuni sono
# rapidi: un ordine per la Sortita e uno per il Boss. Dalle Opzioni si possono giocare tutti per intero.
# L'Aggancio si gioca sempre, anche negli scontri rapidi: contro un Boss serve il Robot, e il
# Robot nasce lì (richiesta dell'utente del 2026-12-28).
class_name FightPlan
extends RefCounted

## I primi scontri della partita, sempre per intero, e le fasi nuove di ognuno
const INTRO_FIGHTS := 4
const NEW_PHASES := [[CombatBriefings.SORTITA], [CombatBriefings.AGGANCIO, CombatBriefings.BOSS], [CombatBriefings.FINISHER], []]
## Ordini di uno scontro rapido: assetto della Sortita a rotazione, danni inflitti e subiti
const ORDERS := {
	"assalto": { "name": "All'assalto", "stances": ["concentra_fuoco"], "attack": 1.15, "defense": 1.15,
		"desc": "+15% danni inflitti, +15% subiti. Finisce prima." },
	"metodo": { "name": "Con metodo", "stances": ["attacca"], "attack": 1.0, "defense": 1.0,
		"desc": "Nessun rischio in più: danni normali." },
	"prudenza": { "name": "Con prudenza", "stances": ["attacca", "copri"], "attack": 0.85, "defense": 0.8,
		"desc": "−20% danni subiti, −15% inflitti. Per un Robot già malconcio." },
}

var quick := false
var boss := true
var finisher := true
## Fasi che si giocano per la prima volta in questo scontro
var introduces := []


## Il piano dello scontro che sta per cominciare.
static func decide(quick_allowed: bool = true) -> FightPlan:
	var plan := FightPlan.new()
	var fought := fights_fought()
	plan.boss = fought >= 1
	plan.finisher = fought >= 2
	if fought < INTRO_FIGHTS:
		plan.introduces = NEW_PHASES[fought]
	# Un duello, il Generale o l'assalto finale hanno sempre tutto
	if StoryManager.fight() in [StoryManager.Fight.DUEL, StoryManager.Fight.GENERAL, StoryManager.Fight.FINAL]:
		plan.boss = true
		plan.finisher = true
	plan.quick = quick_allowed and fought >= INTRO_FIGHTS and not is_important()
	if plan.quick:
		plan.finisher = false
	return plan


static func fights_fought() -> int:
	return GameState.stats.get("victories", 0) + GameState.stats.get("defeats", 0)


## Gli scontri che contano: nemesi della Tesi, gara col Black Robot, duello, Generale, assalto finale, e
## la prima volta con Volanti, Covata o Colossi.
static func is_important() -> bool:
	return GameState.next_enemy.get("nemesis", false) or StoryManager.fight() != StoryManager.Fight.NORMAL \
		or EnemyManager.is_new(GameState.next_enemy.get("family", ""))


## Il giocatore vuole giocare per intero uno scontro rapido.
func play_in_full() -> void:
	quick = false
	finisher = true
