# tutorial_manager.gd - Guida i primi passi: approntare la base e il Robot
# Il tutorial non modifica lo stato di gioco: osserva cosa ha fatto il giocatore,
# mostra l'indicazione successiva e avanza quando il passo corrente è soddisfatto.
# Saltarlo lascia la partita identica, solo senza indicazioni.
class_name TutorialManager
extends Node

enum TutorialStep { BUILD_ROOMS, BUILD_QUARTERS, RECRUIT_PILOTS, ASSIGN_PILOTS, ASSIGN_LAUNCH_CREW, BUILD_THESIS_ROOM, STAFF_ROOMS, COMPLETE }

var current_step: TutorialStep = TutorialStep.BUILD_ROOMS
var _staff_manager: StaffManager

signal step_changed(step: TutorialStep)
signal tutorial_completed

# Stanze della base minima richieste al primo passo
const REQUIRED_ROOMS := [
	RoomData.RoomType.LABORATORIO,
	RoomData.RoomType.GENERATORE,
	RoomData.RoomType.HANGAR,
]

const INSTRUCTIONS := {
	TutorialStep.BUILD_ROOMS: "Costruisci Laboratorio, Generatore e Hangar: apri «🏗 Costruisci», scegli la stanza e poi il posto nella sezione: le stanze affiancate sullo stesso piano si collegano da sole (passaggio e cavo), e l'Hangar, alto tre piani, collega le stanze che tocca.",
	TutorialStep.BUILD_QUARTERS: "Costruisci Alloggi («🏗 Costruisci») per l'equipaggio e per il personale delle stanze: ogni livello ospita 4 persone.",
	TutorialStep.RECRUIT_PILOTS: "Recluta i Piloti: apri «👥 Personale», scegli il ruolo e premi Recluta.",
	TutorialStep.ASSIGN_PILOTS: "Assegna i Piloti al Robot con il pulsante \"→ Robot\" nel Personale.",
	TutorialStep.ASSIGN_LAUNCH_CREW: "Il Robot Modulare lancia i componenti dalla base: recluta Tecnici Hangar e assegnali all'Hangar (nel Personale «📍 Scegli stanza» accanto al nome, poi clic sull'Hangar).",
	TutorialStep.BUILD_THESIS_ROOM: "Costruisci la stanza indispensabile della tua Tesi.",
	TutorialStep.STAFF_ROOMS: "Le stanze di lavoro non funzionano da sole: recluta il personale e assegnalo (nel Personale «📍 Scegli stanza» accanto al nome, poi clic sulla stanza). Da 1 a 3 addetti per stanza.",
	TutorialStep.COMPLETE: "Base e Robot pronti! Quando suona l'allarme hai 60 secondi per lanciare il Robot: controlla la 🌍 Mappa. Buona fortuna, Professore."
}


## Indicazione del passo BUILD_THESIS_ROOM per ogni Tesi che ha una stanza indispensabile
const THESIS_ROOM_INSTRUCTIONS := {
	GameData.EnergyType.FOTONICA: "Con la Fotonica i Generatori di notte non producono: costruisci un Accumulatore collegato alla rete. Si carica di giorno e alimenta la base di notte.",
	GameData.EnergyType.NUCLEARE: "Con il Nucleare i Generatori producono Scorie: costruisci un Deposito Scorie collegato alla rete per smaltirle, o rischi radiazioni e meltdown.",
	GameData.EnergyType.PSICOTRONICA: "Con la Psicotronica il reattore si nutre delle menti: costruisci un Bar collegato alla rete. Ogni livello protegge 4 persone; senza abbastanza Bar lo Stress sale e chi arriva a 90 impazzisce.",
	GameData.EnergyType.QUANTISTICA: "Con la Quantistica la base è soggetta ad anomalie: stanze che si scambiano di posto e gravità invertita. Costruisci uno Stabilizzatore Quantistico collegato alla rete: riduce le anomalie e rende l'energia più regolare.",
	GameData.EnergyType.XENOBIOLOGIA: "Con la Xeno-Biologia i Generatori vanno nutriti di Biomassa: costruisci una Serra collegata alla rete prima che la scorta finisca. Non accumularne troppa: attira parassiti."
}


func set_staff_manager(sm: StaffManager) -> void:
	_staff_manager = sm


## Attiva la guida: da qui in poi segue le modifiche a stanze e personale.
## Se il tutorial risulta già completato (o saltato) non fa nulla.
func start() -> void:
	if GameState.tutorial_completed:
		current_step = TutorialStep.COMPLETE
		return
	GameState.room_changed.connect(_update)
	GameState.staff_changed.connect(_update)
	step_changed.emit(current_step)
	_update()


## Interrompe la guida: la partita prosegue identica, senza indicazioni.
func skip() -> void:
	_complete()


func is_complete() -> bool:
	return current_step == TutorialStep.COMPLETE


func get_current_instruction() -> String:
	var text: String = INSTRUCTIONS.get(current_step, "")
	if current_step == TutorialStep.BUILD_THESIS_ROOM:
		text = THESIS_ROOM_INSTRUCTIONS.get(GameState.energy_type, text)
	match current_step:
		TutorialStep.BUILD_ROOMS:
			var names: Array[String] = []
			for type in get_missing_rooms():
				names.append(RoomData.RoomType.keys()[type].capitalize())
			text += " (mancano: %s)" % ", ".join(names)
		TutorialStep.BUILD_QUARTERS:
			text += " (posti: %d/%d)" % [_staff_capacity(), _crew_size()]
		TutorialStep.RECRUIT_PILOTS:
			text += " (%d/%d)" % [_pilot_count(), _required_pilots()]
		TutorialStep.ASSIGN_PILOTS:
			text += " (%d/%d)" % [GameState.robot.assigned_pilots.size(), _required_pilots()]
		TutorialStep.ASSIGN_LAUNCH_CREW:
			text += " (%d/%d)" % [CombatManager.count_launch_technicians(), _required_support()]
		TutorialStep.STAFF_ROOMS:
			var missing: Array[String] = []
			for room in StaffRules.unstaffed_rooms():
				missing.append("%s → %s" % [StaffRules.room_name(room.type), StaffRules.ROLE_NAMES[StaffRules.worker_role(room.type)]])
			text += " (mancano: %s)" % ", ".join(missing)
	return text


## Tipi di stanza della base minima non ancora presenti.
func get_missing_rooms() -> Array:
	var present: Array = []
	if GameState.base_graph != null:
		for id in GameState.base_graph.nodes:
			present.append(GameState.base_graph.nodes[id].type)
	return REQUIRED_ROOMS.filter(func(type): return type not in present)


## Avanza finché i passi risultano già soddisfatti dallo stato di gioco.
func _update() -> void:
	if is_complete():
		return
	var advanced := false
	while current_step != TutorialStep.COMPLETE and _is_step_done(current_step):
		current_step = (current_step + 1) as TutorialStep
		advanced = true
	if current_step == TutorialStep.COMPLETE:
		_complete()
	elif advanced:
		step_changed.emit(current_step)


func _is_step_done(step: TutorialStep) -> bool:
	match step:
		TutorialStep.BUILD_ROOMS:
			return get_missing_rooms().is_empty()
		TutorialStep.BUILD_QUARTERS:
			return _staff_capacity() >= _crew_size()
		TutorialStep.RECRUIT_PILOTS:
			return _pilot_count() >= _required_pilots()
		TutorialStep.ASSIGN_PILOTS:
			return GameState.robot.assigned_pilots.size() >= _required_pilots()
		TutorialStep.ASSIGN_LAUNCH_CREW:
			return CombatManager.count_launch_technicians() >= _required_support()
		TutorialStep.BUILD_THESIS_ROOM:
			return not GameData.THESIS_ROOMS.has(GameState.energy_type) \
				or _has_room(GameData.THESIS_ROOMS[GameState.energy_type])
		TutorialStep.STAFF_ROOMS:
			return StaffRules.unstaffed_rooms().is_empty()
	return false


func _complete() -> void:
	if GameState.room_changed.is_connected(_update):
		GameState.room_changed.disconnect(_update)
		GameState.staff_changed.disconnect(_update)
	current_step = TutorialStep.COMPLETE
	GameState.tutorial_completed = true
	step_changed.emit(current_step)
	tutorial_completed.emit()


func _required_pilots() -> int:
	return GameState.robot.get_required_pilots() if GameState.robot != null else 0


func _has_room(type: RoomData.RoomType) -> bool:
	for id in GameState.base_graph.nodes:
		if GameState.base_graph.nodes[id].type == type:
			return true
	return false


## Tecnici Hangar di lancio richiesti (solo Modulare Magnetico).
func _required_support() -> int:
	return GameState.robot.get_required_support() if GameState.robot != null else 0


## Persone da alloggiare: Piloti, Tecnici di lancio e personale minimo delle stanze.
func _crew_size() -> int:
	return GameState.starting_staff(GameState.robot, GameState.energy_type) if GameState.robot != null else 0


func _staff_capacity() -> int:
	return _staff_manager.get_max_capacity() if _staff_manager != null else 0


func _pilot_count() -> int:
	return GameState.staff.filter(func(s): return s.role == StaffData.Role.PILOTA).size()
