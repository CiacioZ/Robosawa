# defenses.gd - Difese dei corridoi: porte blindate e torrette (2026-12-28)
# Stanno su una casella di corridoio, una per casella (BaseGraph.defenses).
# - Porta blindata: ferma lì danni, acqua e parassiti che si propagano lungo la rete. Il personale
#   passa, gli intrusi devono sfondarla.
#   Dalle feritoie torrette e Addetti Sicurezza sparano al riparo.
# - Torretta: spara agli intrusi sul suo piano, anche oltre le porte blindate.
#   Prende la corrente dalle luci del corridoio: al buio non spara.
# Quando sono rotte le ripara un Manutentore, come il resto della rete.
# Qui stanno regole e costi; li realizza BaseManager.
class_name Defenses
extends RefCounted

const DOOR := "porta_blindata"
const TURRET := "torretta"
const NAMES := { DOOR: "Porta blindata", TURRET: "Torretta" }
const COST := { DOOR: 15, TURRET: 30 }           # Leghe
const DATA_COST := { DOOR: 0, TURRET: 10 }       # Dati
const HP := { DOOR: 160, TURRET: 60 }
const REFUND := 0.75
## Quanto di un colpo che arriva lungo il corridoio se lo prende la porta che lo ferma
const DOOR_SHARE := 0.5

const TURRET_RANGE := 3.6        # caselle, sullo stesso piano
const TURRET_DAMAGE := 4.0
const TURRET_EVERY := 0.6        # secondi tra un colpo e l'altro


static func create(kind: String) -> Dictionary:
	return { "kind": kind, "hp": HP[kind], "max_hp": HP[kind] }


## C'è una difesa di quel tipo, e funziona ancora.
static func stands(graph: BaseGraph, cell: Vector2i, kind: String) -> bool:
	var d: Dictionary = graph.defenses.get(cell, {})
	return not d.is_empty() and d["kind"] == kind and d["hp"] > 0 and graph.is_open(cell)


static func cost_text(kind: String) -> String:
	return "%d⚙️%s" % [COST[kind], " %d💾" % DATA_COST[kind] if DATA_COST[kind] > 0 else ""]


## Perché non si può mettere lì ("" se si può).
static func error(kind: String, cell: Vector2i) -> String:
	var graph: BaseGraph = GameState.base_graph
	if RaidManager.inside():
		return RaidManager.NO_WORKS
	if not graph.passages.has(cell):
		return "%s: serve una casella di corridoio" % NAMES[kind]
	if graph.passages[cell]["kind"] != BaseGraph.CORRIDOIO:
		return "Sulle scale non ci sta: serve una casella di corridoio"
	if not graph.is_open(cell):
		return "Il corridoio qui è crollato: aspetta un Manutentore, oppure toglilo"
	var there: Dictionary = graph.defenses.get(cell, {})
	if not there.is_empty() and there["kind"] == kind:
		return "Qui c'è già"
	if not there.is_empty():
		return "Qui c'è già una difesa: una per casella"
	return ""


## Leghe che si recuperano togliendo la difesa da quella casella.
static func refund(cell: Vector2i) -> int:
	var d: Dictionary = GameState.base_graph.defenses.get(cell, {})
	return 0 if d.is_empty() else int(COST[d["kind"]] * REFUND * d["hp"] / d["max_hp"])


## La torretta ha corrente: il corridoio è illuminato.
static func is_live(graph: BaseGraph, cell: Vector2i, lit: Dictionary) -> bool:
	return stands(graph, cell, TURRET) and lit.has(cell)
