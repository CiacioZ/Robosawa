# pre_run_hook.gd - Eseguito da GUT prima di tutti i test
# I test nati prima delle regole sul personale minimo costruiscono stanze vuote e si
# aspettano che lavorino: qui le regole si spengono per tutta la suite. I test che le
# verificano (test_staffing.gd e quelli d'integrazione dedicati) le riaccendono.
# Lo stesso vale per l'impianto elettrico: senza canaline la corrente passa da porte e corridoi
# (lo provano test_wiring.gd e i test d'integrazione dedicati).
# E per gli orari: tutti sempre al lavoro (li provano test_schedule.gd e test_shifts.gd).
# E per gli hangar: tutti i Piloti partono dall'Hangar grande (li prova test_hangars.gd).
extends GutHookScript


func run() -> void:
	StaffRules.enforced = false
	Wiring.required = false
	Schedule.enforced = false
	LaunchBays.required = false
