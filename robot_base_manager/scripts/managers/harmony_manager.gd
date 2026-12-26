# harmony_manager.gd - Gestisce il valore di Armonia e i Diverbi
# I diverbi abbassano l'Armonia; quando non ce ne sono di aperti risale da sola,
# un punto a ciclo, fino a REST_HARMONY. Oltre si sale solo con le scelte del
# giocatore (Sala Giochi, eventi).
class_name HarmonyManager
extends Node

const REST_HARMONY := 50
const RECOVERY_PER_CYCLE := 1


## Converte un Variant (StaffData o null/stringa per Professore) in un ID intero.
## -1 rappresenta il Professore.
func _to_staff_id(who: Variant) -> int:
	if who is StaffData:
		return (who as StaffData).id
	return -1


## Modifica il valore di Armonia globale, clampato nell'intervallo [0, 100].
## Emette il segnale armonia_changed di GameState.
func modify_armonia(delta: int) -> void:
	GameState.armonia = clampi(GameState.armonia + delta, 0, 100)
	GameState.armonia_changed.emit(GameState.armonia)


## Genera un nuovo Diverbio tra due personaggi (o Professore).
## Registra il diverbio in GameState.diverbi e riduce l'Armonia di 5 punti.
func generate_diverbio(a: Variant, b: Variant, cause: String) -> void:
	var id_a := _to_staff_id(a)
	var id_b := _to_staff_id(b)

	# Evita duplicati: se esiste già un diverbio tra i due, non crearne un altro
	if has_diverbio_between(a, b):
		return

	var diverbio := {
		"staff_a_id": id_a,
		"staff_b_id": id_b,
		"cause": cause,
		"remaining_cycles": 3,
	}
	GameState.diverbi.append(diverbio)
	modify_armonia(-5)
	# Un diverbio tra due membri del personale guasta la loro relazione (GDD §4.2)
	RelationsManager.modify(id_a, id_b, -RelationsManager.DIVERBIO_PENALTY)


## Decrementa i contatori di tutti i diverbi attivi.
## Rimuove quelli scaduti (remaining_cycles == 0) e aumenta l'Armonia di 2 per ciascuno risolto.
func tick_diverbi() -> void:
	var calm := GameState.diverbi.is_empty()
	# Decrementa tutti i contatori
	for diverbio in GameState.diverbi:
		diverbio["remaining_cycles"] -= 1

	# Separa diverbi scaduti da quelli ancora attivi
	var resolved: Array[Dictionary] = []
	var active: Array[Dictionary] = []
	for diverbio in GameState.diverbi:
		if diverbio["remaining_cycles"] <= 0:
			resolved.append(diverbio)
		else:
			active.append(diverbio)

	GameState.diverbi = active

	# +2 Armonia per ogni diverbio risolto
	for _d in resolved:
		modify_armonia(2)
	# Nessun diverbio aperto nemmeno a inizio ciclo: la squadra si ricompone
	if calm and GameState.armonia < REST_HARMONY:
		modify_armonia(mini(RECOVERY_PER_CYCLE, REST_HARMONY - GameState.armonia))


## Restituisce tutti i diverbi attivi che coinvolgono un dato membro del personale.
func get_active_diverbi_for(staff: StaffData) -> Array[Dictionary]:
	var staff_id := staff.id
	var result: Array[Dictionary] = []
	for diverbio in GameState.diverbi:
		if diverbio["staff_a_id"] == staff_id or diverbio["staff_b_id"] == staff_id:
			result.append(diverbio)
	return result


## Verifica se esiste un diverbio attivo tra due personaggi (o Professore).
func has_diverbio_between(a: Variant, b: Variant) -> bool:
	var id_a := _to_staff_id(a)
	var id_b := _to_staff_id(b)
	for diverbio in GameState.diverbi:
		var da: int = diverbio["staff_a_id"]
		var db: int = diverbio["staff_b_id"]
		if (da == id_a and db == id_b) or (da == id_b and db == id_a):
			return true
	return false


## Separa una coppia in diverbio riducendo il contatore di 1 ciclo aggiuntivo.
## Req 10.34: il Professore assegna i due personaggi a stanze/team diversi.
func separate_diverbio_pair(a: Variant, b: Variant) -> void:
	var id_a := _to_staff_id(a)
	var id_b := _to_staff_id(b)
	for diverbio in GameState.diverbi:
		var da: int = diverbio["staff_a_id"]
		var db: int = diverbio["staff_b_id"]
		if (da == id_a and db == id_b) or (da == id_b and db == id_a):
			diverbio["remaining_cycles"] -= 1
			return


## Restituisce il modificatore di produzione basato sull'Armonia corrente.
## Tabella: 0→-0.30, 1-24→-0.20, 25-75→0.0, 76-99→+0.10, 100→+0.15
func get_harmony_production_modifier() -> float:
	var armonia: int = GameState.armonia
	if armonia == 0:
		return -0.30
	elif armonia >= 1 and armonia <= 24:
		return -0.20
	elif armonia >= 25 and armonia <= 75:
		return 0.0
	elif armonia >= 76 and armonia <= 99:
		return 0.10
	else:  # armonia == 100
		return 0.15


## Restituisce il modificatore di combattimento basato sull'Armonia corrente.
## Tabella: 0→-0.30, 1-24→-0.20, 25-75→0.0, 76-99→+0.15, 100→+0.15
func get_harmony_combat_modifier() -> float:
	var armonia: int = GameState.armonia
	if armonia == 0:
		return -0.30
	elif armonia >= 1 and armonia <= 24:
		return -0.20
	elif armonia >= 25 and armonia <= 75:
		return 0.0
	else:  # armonia >= 76 (sia 76-99 che 100 danno +0.15)
		return 0.15
