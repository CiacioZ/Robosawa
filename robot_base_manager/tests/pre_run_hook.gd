# pre_run_hook.gd - Eseguito da GUT prima di tutti i test
# I test nati prima delle regole sul personale minimo costruiscono stanze vuote e si
# aspettano che lavorino: qui le regole si spengono per tutta la suite. I test che le
# verificano (test_staffing.gd e quelli d'integrazione dedicati) le riaccendono.
extends GutHookScript


func run() -> void:
	StaffRules.enforced = false
