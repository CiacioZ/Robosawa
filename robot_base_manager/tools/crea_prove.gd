# crea_prove.gd - Prepara le partite di prova del menu («Prova l'Atto III», solo dall'editor)
# Per ogni Tesi il giocatore automatico (sim_bot.gd) gioca fino al duello vinto e salva in tools/prove.
# Da rifare quando cambiano le regole degli Atti I e II, o il formato dei salvataggi.
# Uso (dalla cartella del progetto), una Tesi o tutte:
#   Godot --headless --path . -s tools/crea_prove.gd -- energy=NUCLEARE [seed=17]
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


func _initialize() -> void:
	await process_frame
	var wanted := ""
	var other_seed := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("energy="):
			wanted = arg.get_slice("=", 1)
		elif arg.begins_with("seed="):
			other_seed = int(arg.get_slice("=", 1))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tools/prove"))
	for energy: String in TRIALS:
		if wanted != "" and wanted != energy:
			continue
		var how: Array = TRIALS[energy]
		seed(how[2] if other_seed == 0 else other_seed)
		var bot = load("res://tools/sim_bot.gd").new()
		bot.network = true
		bot.boss_moves = "casuale"
		bot.stop_at_act3 = ProjectSettings.globalize_path("res://tools/prove/atto3_%s.json" % energy.to_lower())
		var result: Dictionary = await bot.play(self, GameData.EnergyType[energy], GameData.BaseType[how[0]], GameData.RobotArchetype[how[1]], 3)
		print("%s: %s dopo %.0f minuti" % [energy, result["outcome"], result["minutes"]])
	quit()
