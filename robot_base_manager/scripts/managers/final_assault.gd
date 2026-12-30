# final_assault.gd - Con che cosa si parte per l'assalto finale (GDD §6.4, 2026-12-30)
# Le navi le mandano le regioni che si fidano (poco Panico); la macchina spara dalla base, e i suoi
# colpi valgono quanto è intatto il Cantiere. Se è il conto alla rovescia a finire non si va da
# nessuna parte: è l'Imperatore che esce dal varco.
class_name FinalAssault
extends RefCounted


## Si parte noi, attraverso il varco? Falso se il conto alla rovescia è finito e viene lui.
static func we_go() -> bool:
	return int(GameState.story.get("countdown", 0)) > 0


## L'assalto in corso l'abbiamo scelto noi: nessuno attacca la base, e fino al lancio si può rinunciare.
static func is_ours() -> bool:
	return GameState.attack.get("final", false) and we_go()


## Le regioni che mandano una nave.
static func ships() -> Array:
	return GameState.regions.keys().filter(func(id): return sends_ship(id))


static func sends_ship(region: String) -> bool:
	var state: Dictionary = GameState.regions[region]
	return not state.get("withdrawn", false) and state["panic"] < AssaultData.SHIP_PANIC


## Lo stesso, in poche parole, per la mappa del mondo.
static func ship_text(region: String) -> String:
	return "🚀 Manderà una nave all'assalto" if sends_ship(region) else "🚀 Niente nave: serve Panico sotto %d" % AssaultData.SHIP_PANIC


## Quanto è intatto il Cantiere, da 0 a 1: tanto valgono i colpi della macchina.
static func power() -> float:
	var room := FinalProject.site()
	return clampf(float(room.hp) / maxi(room.max_hp, 1), 0.0, 1.0) if room != null else 0.0


## La macchina può sparare: è finita, e il Cantiere è in piedi.
static func can_fire() -> bool:
	return FinalProject.is_ready() and power() > 0.0


static func shots() -> int:
	return AssaultData.MACHINES.get(GameState.energy_type, { "shots": 3 })["shots"]


## Che cosa fa un colpo della macchina, con il Cantiere com'è adesso (o con la forza data).
static func effect_text(strength := power()) -> String:
	var texts: Array = AssaultData.EFFECTS.get(GameState.energy_type, ["", ""])
	var share: float = { GameData.EnergyType.NUCLEARE: AssaultData.WARHEAD, GameData.EnergyType.XENOBIOLOGIA: AssaultData.HEAL,
		GameData.EnergyType.FOTONICA: AssaultData.BLIND }.get(GameState.energy_type, 1.0)
	var text: String = texts[0] if strength >= 0.995 else texts[1]
	return text % roundi(share * strength * 100.0) if "%d" in text else text


## «un colpo» o «tre colpi».
static func shots_text() -> String:
	return "un colpo solo" if shots() == 1 else "tre colpi"


## Lo stesso, come frase a sé.
static func effect_line(strength := power()) -> String:
	var text := effect_text(strength)
	return text.left(1).to_upper() + text.substr(1) + "."


## Che cosa dice la base alla radio quando l'Imperatore si è trasformato.
static func radio_text(ready: bool) -> String:
	return "📻 Base: «%s ha preso la mira. Un ordine, e spara.»" % _the_machine() if ready \
		else "📻 Base: «La macchina non è finita: quella corazza dovete aprirla voi.»"


## «La Testata planetaria», a inizio frase.
static func _the_machine() -> String:
	var text := StoryManager.the_project()
	return text.left(1).to_upper() + text.substr(1)


# --- La schermata della partenza (AssaultPanel) ---

## Con che cosa si parte, una scheda per ogni cosa: { icon, title, text, state: 1 va bene, 0 si può
## migliorare, -1 non va, bar: da 0 a 1, facoltativa }. grounded: i Piloti che restano a terra.
static func report(grounded: Array) -> Array:
	var cards := [_machine_card(), _ships_card(), _robot_card(grounded), _supplies_card()]
	if StoryManager.has_ally():
		cards.append(_rival_card())
		if we_go():
			cards.append(_time_card())
	return cards


static func _machine_card() -> Dictionary:
	if not can_fire():
		return { "icon": "⚠", "title": "%s: non può sparare" % StoryManager.project_name(), "state": -1,
			"text": "Fasi completate: %d su %d. Contro l'Imperatore ci siete solo voi." % [FinalProject.phases_done(), FinalProject.PHASES]
				if not FinalProject.is_ready() else "Manca il Cantiere: costruiscine un altro, o contro l'Imperatore ci siete solo voi." }
	var strength := power()
	var whole := strength >= 0.95
	return { "icon": AssaultData.MACHINES[GameState.energy_type]["icon"], "title": "%s: può sparare" % StoryManager.project_name(), "state": 1 if whole else 0, "bar": strength,
		"text": "Spara dalla base quando glielo ordini: ha %s. %s" % [shots_text(), "Il Cantiere è intatto, e i colpi sono al massimo." if whole
			else "Il Cantiere è al %d%%, e così i suoi colpi: fallo riparare prima di partire." % roundi(strength * 100.0)] }


static func _ships_card() -> Dictionary:
	var coming := ships().size()
	var all := GameState.regions.size()
	var scared: Array = GameState.regions.keys().filter(func(id): return not sends_ship(id))
	var text := "Volano con te: sparano, e si prendono una parte dei colpi."
	if not scared.is_empty():
		text = "Non la mandano: %s. Il Panico deve stare sotto %d." % [", ".join(scared.map(func(id): return "%s (%s)" % [WorldManager.region_name(id),
			"ritirata" if GameState.regions[id]["withdrawn"] else "Panico %d" % GameState.regions[id]["panic"]])), AssaultData.SHIP_PANIC]
	return { "icon": "🌍", "title": "Navi delle regioni: %d su %d" % [coming, all], "text": text, "state": 1 if coming * 4 >= all * 3 else 0 if coming * 3 >= all else -1 }


static func _robot_card(grounded: Array) -> Dictionary:
	var robot: RobotData = GameState.robot
	var crew: Array = GameState.staff.filter(func(s): return s.id in robot.assigned_pilots)
	var troubles: Array = grounded.map(func(p): return "%s resta a terra, %s." % [p["name"], p["grounded"]])
	var down: Array = grounded.map(func(p): return p["id"])
	var up: Array = crew.filter(func(p): return p.id not in down)
	var hurt: Array = up.filter(func(s): return s.is_injured())
	var shaken: Array = up.filter(func(s): return s.is_traumatized() and s not in hurt)
	var tired: Array = up.filter(func(s): return s.stress >= 60 and s not in hurt and s not in shaken)
	for group in [["Feriti", hurt], ["Traumatizzati", shaken], ["Molto stressati", tired]]:
		if not group[1].is_empty():
			troubles.append("%s: %s." % [group[0], _names(group[1])])
	var whole := robot.integrity() >= 0.95
	var lines: Array = ["Attacco %d · Difesa %d · Velocità %d. Pilot%s: %s." % [robot.attacco, robot.difesa, robot.velocita, "a" if crew.size() == 1 else "i", _names(crew)]]
	if not whole:
		lines.append("L'Officina lo ripara, se gliene dai il tempo.")
	return { "icon": "🤖", "title": "Robot al %d%%" % int(robot.integrity() * 100.0), "bar": robot.integrity(), "text": " ".join(lines + troubles),
		"state": -1 if robot.integrity() < 0.6 or not grounded.is_empty() else 1 if whole and troubles.is_empty() else 0 }


static func _names(people: Array) -> String:
	return ", ".join(people.map(func(s): return s.short_name()))


static func _supplies_card() -> Dictionary:
	var energy: int = GameState.resources["energia"]
	var refuel := CombatManager.refuel_cost()
	var finisher: int = CombatManager.COMMAND_ENERGY["colpo_finale"]
	var aboard := SupportShip.loaded() if SupportShip.flies() else []
	var text := "Il lancio ne costa %d, ogni Colpo Finale %d%s " % [refuel, finisher, ": non bastano, il Robot partirebbe a secco." if energy < refuel else "."]
	text += "A bordo della navicella di supporto: %s." % ", ".join(aboard.map(func(id): return SupportShip.load_name(id))) if not aboard.is_empty() \
		else "La navicella di supporto parte vuota." if SupportShip.flies() else "La navicella di supporto non parte."
	return { "icon": "⚡", "title": "Energia: %d" % energy, "text": text, "state": -1 if energy < refuel else 0 if energy < refuel + finisher * 2 or aboard.is_empty() else 1 }


static func _rival_card() -> Dictionary:
	var risk := StoryManager.betrayal_risk()
	return { "icon": "🤝", "title": StoryManager.risk_text(), "state": 1 if risk == 0 else 0 if risk <= 20 else -1,
		"text": StoryManager.tell("{robot_nero} combatte al tuo fianco. " + ("Se tradisce passa con gli invasori, e l'Imperatore è più forte. Ogni città che gli affidi abbassa il rischio di %d." % StoryData.RISK_PER_CITY
			if risk > 0 else "Vi siete guadagnati la fiducia l'uno dell'altro.")) }


static func _time_card() -> Dictionary:
	var left: int = GameState.story["countdown"]
	return { "icon": "🌀", "title": "Il varco si apre tra %s" % ("un attacco" if left == 1 else "%d attacchi" % left), "state": 1 if left > 2 else 0 if left == 2 else -1,
		"text": "C'è ancora tempo per prepararsi meglio." if left > 2 else "Poi sarà l'Imperatore a venire da te, e non ci sarà una seconda occasione." }
