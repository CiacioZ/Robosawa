# fight_plan.gd - Quanto si gioca di uno scontro (2026-12-26)
# I primi scontri aggiungono una fase alla volta: prima solo la Sortita, poi il Boss,
# l'Aggancio e il Colpo Finale. Da lì in poi si giocano per intero gli scontri che contano
# (nemesi, Black Robot, duello, assalto finale); quelli comuni sono rapidi: uno o due
# ordini e il Pilota fa il resto. Dalle Opzioni si possono giocare tutti per intero.
class_name FightPlan
extends RefCounted

## Scontri della partita che introducono una fase
const INTRO_FIGHTS := 4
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
var docking := true
var finisher := true
## Fase che si gioca per la prima volta in questo scontro ("" se nessuna)
var introduces := ""


## Il piano dello scontro che sta per cominciare.
static func decide(quick_allowed: bool = true) -> FightPlan:
	var plan := FightPlan.new()
	var fought := fights_fought()
	plan.boss = fought >= 1
	plan.docking = fought >= 2
	plan.finisher = fought >= 3
	if fought < INTRO_FIGHTS:
		plan.introduces = CombatBriefings.PHASES[[0, 2, 1, 3][fought]]
	# Un duello o l'assalto finale hanno sempre tutto
	if StoryManager.fight() in [StoryManager.Fight.DUEL, StoryManager.Fight.FINAL]:
		plan.boss = true
		plan.docking = true
		plan.finisher = true
	plan.quick = quick_allowed and fought >= INTRO_FIGHTS and not is_important()
	if plan.quick:
		plan.docking = false
		plan.finisher = false
	return plan


static func fights_fought() -> int:
	return GameState.stats.get("victories", 0) + GameState.stats.get("defeats", 0)


## Gli scontri che contano: nemesi della Tesi, gara col Black Robot, duello, assalto finale.
static func is_important() -> bool:
	return GameState.next_enemy.get("nemesis", false) or StoryManager.fight() != StoryManager.Fight.NORMAL


## Il giocatore vuole giocare per intero uno scontro rapido.
func play_in_full() -> void:
	quick = false
	docking = true
	finisher = true
