# error_handler.gd - Gestione centralizzata messaggi errore UI
# Req 2.3, 3.8, 5.2, 9.21, 10.37
class_name ErrorHandler
extends Node

signal error_message(message: String)


## Verifica risorse insufficienti per costruzione (Req 2.3).
func check_build_resources(cost: int, resource: String = "leghe") -> bool:
	if GameState.resources.get(resource, 0) < cost:
		error_message.emit("Risorse insufficienti: servono %d %s" % [cost, resource.capitalize()])
		return false
	return true


## Da dove viene ogni risorsa: si dice quando manca.
const WHERE_FROM := {
	"leghe": "le fa la Fonderia, o si comprano al mercato (pulsante 🛒 in alto)",
	"fondi": "arrivano dalle regioni a ogni ciclo, meno gli stipendi",
	"dati": "li producono i Laboratori",
	"energia": "la producono i Generatori",
}


## Verifica un costo in più risorse: { risorsa: quantità }. Dice che cosa manca e da dove viene.
func check_cost(cost: Dictionary) -> bool:
	for resource in cost:
		if GameState.resources.get(resource, 0) < cost[resource]:
			error_message.emit("Mancano %d %s: %s" % [ceili(cost[resource] - GameState.resources.get(resource, 0)),
				resource.capitalize(), WHERE_FROM.get(resource, "")])
			return false
	return true


## Verifica risorse per costruire una stanza (dig: Leghe in più per lo scavo).
func check_room_resources(type: RoomData.RoomType, dig := 0) -> bool:
	return check_cost({ "leghe": RoomData.BASE_COSTS[type] + dig, "fondi": RoomData.FUNDS_COSTS[type] })


## Verifica risorse per potenziamento stanza.
func check_upgrade_resources(metal_cost: int, research_cost: int, funds_cost := 0) -> bool:
	return check_cost({ "leghe": metal_cost, "fondi": funds_cost, "dati": research_cost })


## Verifica alloggi pieni per reclutamento (Req 3.8).
func check_staff_capacity(current: int, max_capacity: int) -> bool:
	if current >= max_capacity:
		error_message.emit("Costruisci più Alloggi per ospitare nuovo personale")
		return false
	return true


## Verifica piloti per combattimento (Req 5.2).
func check_combat_pilots(assigned: int, required: int) -> bool:
	if assigned != required:
		error_message.emit("Servono %d piloti per l'Archetipo Robot selezionato" % required)
		return false
	return true


## Verifica Tecnici Hangar di lancio (Modulare Magnetico, GDD §3.3).
func check_launch_crew(assigned: int, required: int) -> bool:
	if assigned < required:
		error_message.emit("Servono %d Tecnici Hangar assegnati %s per lanciare i componenti (ora %d)" % [required,
			"all'Hangar" if LaunchBays.needs_robot_hangar() else "all'hangar della navicella", assigned])
		return false
	return true


## Verifica che tutti i Piloti del Robot possano pilotare (GDD §4.1): nessuno ferito
## (Salute sotto StaffData.INJURED_HEALTH) né in preda alla follia (Psicotronica).
func check_pilot_health(unfit: Array[StaffData]) -> bool:
	if unfit.is_empty():
		return true
	var names: Array[String] = []
	for s in unfit:
		names.append("%s (%s)" % [s.name, "folle: mandalo al Bar" if s.mad else "ferito: mandalo in Infermeria"])
	error_message.emit("Piloti non in grado di pilotare: %s. Oppure sostituiscili" % ", ".join(names))
	return false


## Verifica che l'Hangar riceva energia dalla rete (GDD §2.2).
func check_hangar_power(graph: BaseGraph) -> bool:
	for id in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if room.type == RoomData.RoomType.HANGAR and room.is_active and room.powered and not LaunchBays.is_broken(room):
			if StaffRules.can_launch(room):
				return true
			error_message.emit("L'Hangar è senza personale: assegna un Tecnico Hangar per lanciare il Robot" if not StaffRules.is_staffed(room)
				else "Il Tecnico dell'Hangar non può lavorare (è in Infermeria o fuori di sé): assegnane un altro per lanciare il Robot")
			return false
	if graph.nodes.values().any(func(r): return r.type == RoomData.RoomType.HANGAR and LaunchBays.is_broken(r)):
		error_message.emit("Il pozzo di lancio dell'Hangar è crollato: un Manutentore libero lo sta sgomberando")
		return false
	error_message.emit("L'Hangar è senza energia: riduci il carico della rete o dagli la priorità")
	return false


## Verifica che almeno una navicella possa partire. pilots: ScrambleTime.compute()["pilots"].
func check_ship_hangars(pilots: Array) -> bool:
	if pilots.any(func(p): return p["grounded"] == ""):
		return true
	var bays := LaunchBays.ship_hangars().size()
	if bays == 0:
		error_message.emit("Manca l'hangar della navicella: costruiscine uno per ogni Pilota (🏗 Costruisci)")
	else:
		error_message.emit("Nessuna navicella può partire: %s" % "; ".join(pilots.map(func(p): return "%s, %s" % [p["name"], p["grounded"]])))
	return false


## Verifica il limite di stanze del Bioma (Fortezza Itinerante, GDD §1.2).
func check_room_limit(room_count: int) -> bool:
	var limit := GameData.max_rooms(GameState.base_type)
	if limit >= 0 and room_count >= limit:
		error_message.emit("La Fortezza Itinerante ha spazio per %d stanze al massimo (gli hangar delle navicelle, la Mensa e il Cantiere non contano): demoliscine una" % limit)
		return false
	return true


## Verifica percorso lancio Hangar (Req 9.21).
func check_launch_path(graph: BaseGraph) -> bool:
	if graph == null:
		error_message.emit("Grafo base non inizializzato")
		return false

	# Trova l'Hangar
	var hangar_id := -1
	for id in graph.nodes:
		if graph.nodes[id].type == RoomData.RoomType.HANGAR:
			hangar_id = id
			break

	if hangar_id == -1:
		error_message.emit("Nessun Hangar trovato nella base")
		return false

	# Verifica che esista almeno un percorso di corridoi dall'Hangar
	var neighbors := graph.get_neighbors(hangar_id, "corridoio")
	if neighbors.size() == 0:
		error_message.emit("L'Hangar è isolato: portagli accanto un corridoio o una scala")
		return false

	return true


## Avviso armonia critica (Req 10.37).
func check_harmony_critical() -> void:
	if GameState.armonia < 10:
		error_message.emit("Attenzione: Armonia critica (%d)! Risolvi i diverbi." % GameState.armonia)
