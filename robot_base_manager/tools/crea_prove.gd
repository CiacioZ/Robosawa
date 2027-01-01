# crea_prove.gd - Prepara le partite di prova del menu («Partite di prova», solo dall'editor)
# Per ogni Tesi il giocatore automatico (sim_bot.gd) gioca e salva in tools/prove: atto3_<tesi>.json
# appena vinto il duello, assalto_<tesi>.json quando è tutto pronto per l'assalto finale. E una sola,
# mostri.json, nell'Atto II con l'Armeria, le sue armi, la Cella e la Sala trasmissioni: per provare Volanti,
# Covata e Colossi, un'incursione e una diretta TV (da=mostri).
# Da rifare quando cambiano le regole che vengono prima, o il formato dei salvataggi.
# Uso (dalla cartella del progetto), una Tesi o tutte:
#   Godot --headless --path . -s tools/crea_prove.gd -- energy=NUCLEARE da=assalto [seed=17]
extends SceneTree

## Tesi → [Bioma, tipo di Robot, seme]: basi diverse, per vedere il Cantiere in posti diversi
const TRIALS := {
	"NUCLEARE": ["GEOFRONT", "TITANO_SOLITARIO", 21],
	"PSICOTRONICA": ["MONTAGNA", "SQUADRA_COMBINATA", 12],
	"XENOBIOLOGIA": ["SOTTOMARINO", "TITANO_SOLITARIO", 13],
	"FOTONICA": ["STAZIONE_SPAZIALE", "SQUADRA_COMBINATA", 14],
	"QUANTISTICA": ["GEOFRONT", "MODULARE_MAGNETICO", 15],
	"MAGNETICA": ["FORTEZZA_ITINERANTE", "MODULARE_MAGNETICO", 16],
}
const MONSTERS := ["PSICOTRONICA", "MONTAGNA", "SQUADRA_COMBINATA", 1916]
## In queste, davanti al varco, il rivale è stato reclutato: si può vedere il tradimento
const RECRUITED := ["PSICOTRONICA", "FOTONICA", "QUANTISTICA"]


func _initialize() -> void:
	await process_frame
	var options := { "energy": "", "seed": "0", "da": "inizio" }
	for arg in OS.get_cmdline_user_args():
		options[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tools/prove"))
	if options["da"] == "mostri":
		seed(MONSTERS[3] if int(options["seed"]) == 0 else int(options["seed"]))
		var hunter = load("res://tools/sim_bot.gd").new()
		hunter.network = true
		hunter.boss_moves = "casuale"
		hunter.stop_when_armed = ProjectSettings.globalize_path("res://tools/prove/mostri.json")
		var end: Dictionary = await hunter.play(self, GameData.EnergyType[MONSTERS[0]], GameData.BaseType[MONSTERS[1]], GameData.RobotArchetype[MONSTERS[2]], 3)
		print("mostri: %s dopo %.0f minuti" % [end["outcome"], end["minutes"]])
		quit()
		return
	for energy: String in TRIALS:
		if options["energy"] not in ["", energy]:
			continue
		var how: Array = TRIALS[energy]
		seed(how[2] if int(options["seed"]) == 0 else int(options["seed"]))
		var bot = load("res://tools/sim_bot.gd").new()
		bot.network = true
		bot.boss_moves = "casuale"
		var file := ProjectSettings.globalize_path("res://tools/prove/%s_%s.json")
		if options["da"] == "assalto":
			bot.recruit_rival = energy in RECRUITED
			bot.stop_when_ready = file % ["assalto", energy.to_lower()]
		else:
			bot.stop_at_act3 = file % ["atto3", energy.to_lower()]
		var result: Dictionary = await bot.play(self, GameData.EnergyType[energy], GameData.BaseType[how[0]], GameData.RobotArchetype[how[1]], 3)
		print("%s: %s dopo %.0f minuti" % [energy, result["outcome"], result["minutes"]])
	quit()
