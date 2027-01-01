# manual_pages.gd - Il manuale della base (2026-12-27)
# Come funziona ogni cosa, in parole semplici e con i numeri veri (presi dalle costanti del
# gioco, così non invecchiano). Lo mostra ManualPanel; il tutorial e i consigli rimandano
# alle stesse pagine. `live` aggiunge in cima a una pagina i numeri della base di adesso.
class_name ManualPages
extends RefCounted

const PER_MINUTE := 60.0 / ResourceManager.BASE_PRODUCTION_INTERVAL


## Tutte le pagine, in ordine: { id, title, text }.
static func all() -> Array:
	var pages := [
		{ "id": "inizio", "title": "🏠 Come si gioca", "text": _start() },
		{ "id": "energia", "title": "⚡ Energia", "text": _energy() },
		{ "id": "leghe", "title": "⚙️ Leghe", "text": _alloys() },
		{ "id": "fondi", "title": "💰 Fondi", "text": _funds() },
		{ "id": "dati", "title": "💾 Dati", "text": _data() },
		{ "id": "rete", "title": "⚡ Rete e guasti", "text": _grid() },
		{ "id": "impianto", "title": "🔌 L'impianto elettrico", "text": _plant() },
		{ "id": "corridoi", "title": "🪜 Corridoi e scale", "text": _links() },
		{ "id": "difese", "title": "👾 Incursioni e difese", "text": _raids() },
		{ "id": "cella", "title": "⛓ Cella e prigionieri", "text": _prison() },
		{ "id": "personale", "title": "👥 Personale", "text": _staff() },
		{ "id": "orari", "title": "🌙 Orari e addestramento", "text": _schedule() },
		{ "id": "mensa", "title": "🍜 Mensa", "text": _canteen() },
		{ "id": "morale", "title": "🙂 Morale", "text": _morale() },
		{ "id": "allarmi", "title": "🌍 Allarmi e mappa", "text": _alarms() },
		{ "id": "hangar", "title": "🚀 Hangar e lanci", "text": _hangars() },
		{ "id": "supporto", "title": "📦 Navicella di supporto", "text": _support() },
		{ "id": "robot", "title": "🤖 Robot", "text": _robot() },
		{ "id": "officina", "title": "🔧 Officina e ricambi", "text": _workshop() },
		{ "id": "armeria", "title": "⚔ Armi e Armeria", "text": _armory() },
		{ "id": "scontri", "title": "🎯 Gli scontri", "text": _fights() },
		{ "id": "diretta", "title": "📡 Scontri in diretta TV", "text": _live() },
		{ "id": "mostri", "title": "👹 Le famiglie dei mostri", "text": _families() },
		{ "id": "progetto", "title": "☄ La macchina finale", "text": _project() },
	]
	if StoryManager.act() == 3:
		pages.append({ "id": "assalto", "title": "🌀 L'assalto finale", "text": _assault() })
	if _THESIS.has(GameState.energy_type):
		pages.append({ "id": "tesi", "title": "🔬 La tua Tesi", "text": _THESIS[GameState.energy_type] })
	if _BIOMES.has(GameState.base_type):
		pages.append({ "id": "luogo", "title": "🏔 Il luogo", "text": _BIOMES[GameState.base_type] })
	return pages


static func page(id: String) -> Dictionary:
	for p in all():
		if p["id"] == id:
			return p
	return {}


# --- I numeri di adesso ---

## La situazione della tua base per la pagina data ("" se non c'è niente da dire).
static func live(id: String, resources: ResourceManager, grid: Dictionary) -> String:
	match id:
		"energia", "leghe", "fondi", "dati":
			var text := "Adesso: %d  (%s al minuto)" % [GameState.resources.get(id, 0), signed(resources.per_minute(id))]
			for voice in resources.flow[id]:
				text += "\n   %s %s" % [signed(resources.flow[id][voice] * PER_MINUTE), voice.to_lower()]
			return text
		"rete":
			return "Adesso la tua rete porta %d kW e le stanze ne chiedono %d." % [grid.get("capacity", 0.0), grid.get("load", 0.0)]
		"personale":
			var missing := StaffRules.unstaffed_rooms()
			return "Adesso: %d persone. %s" % [GameState.staff.size(), "Ogni stanza ha il suo addetto." if missing.is_empty() else
				"Ferme senza addetto: %s." % ", ".join(missing.map(func(r): return "%s (serve un %s)" % [
					StaffRules.room_name(r.type), StaffRules.ROLE_NAMES[StaffRules.worker_role(r.type)]]))]
		"orari":
			var idle: Array = GameState.base_graph.nodes.values().filter(func(r): return StaffRules.is_idle(r))
			return "Adesso sono le %s. %s" % [Schedule.clock(), "Tutte le stanze con un addetto stanno lavorando." if idle.is_empty() else
				"Ferme fino al prossimo turno: %s." % ", ".join(idle.map(func(r): return StaffRules.room_name(r.type)))]
		"mensa":
			return "Adesso: siete in %d. %s" % [GameState.staff.size(), "Non c'è una Mensa%s." % (", e servirebbe" if Canteen.is_needed() else "") if Canteen.rooms().is_empty() else
				"La Mensa ha %d posti. %s" % [Canteen.seats(), Canteen.describe()]]
		"morale":
			return "Adesso: Sanità Mentale %d, Armonia %d." % [GameState.sanita, GameState.armonia]
		"hangar":
			var scramble := ScrambleTime.compute()
			if scramble["pilots"].is_empty() or not LaunchBays.required:
				return ""
			return "Adesso: %s\n%s" % [ScrambleTime.describe(scramble["seconds"]), "\n".join(scramble["pilots"].map(func(p):
				return "   %s: %s" % [p["name"], "resta a terra, " + p["grounded"] if p["grounded"] != "" else
					"non può raggiungere il suo hangar" if p["seconds"] == ScrambleTime.UNREACHABLE else
					"pronto in %d s%s" % [int(p["seconds"]), ", poi %d s di ritardo" % int(p["late"]) if p["late"] > 0.0 else ""]]))]
		"supporto":
			if SupportShip.hangar() == null:
				return "Adesso: non ce l'hai."
			var why := SupportShip.grounded()
			return "Adesso: %s\n%s" % ["pronta a partire." if why == "" else "resta a terra, %s." % why, SupportShip.describe_hold()]
		"robot":
			var robot: RobotData = GameState.robot
			return "" if robot == null else "Adesso: HP %d su %d — Attacco %d, Difesa %d, Velocità %d." % [
				robot.hp, robot.max_hp, robot.attacco, robot.difesa, robot.velocita]
		"officina":
			var lines: Array[String] = []
			if GameState.robot != null:
				var ready := resources.repaired_by_next_attack()
				lines.append("il Robot è intero" if not GameState.robot.is_damaged() else
					"il Robot è al %d%%; al prossimo attacco sarà circa al %d%%" % [int(GameState.robot.integrity() * 100), int(ready * 100)])
			if SpareParts.room() != null:
				lines.append("in Magazzino %s" % SpareParts.describe())
			return "" if lines.is_empty() else "Adesso: %s." % "; ".join(lines)
		"armeria":
			var making: String = Armory.state()["making"]
			return "Adesso sul Robot: %s.%s" % [", ".join(Armory.mounted().map(func(w): return DuelData.NAMES[w])),
				" In costruzione: %s, %d%%." % [DuelData.NAMES[making], int(Armory.progress() * 100)] if making != "" else ""]
		"mostri":
			var foe: Dictionary = GameState.next_enemy
			return "Adesso: il Radar non riconosce il prossimo mostro." if EnemyManager.radar_level() < EnemyManager.RADAR_FAMILY or foe.is_empty() else \
				"Adesso: il prossimo è della famiglia %s." % foe["name"]
		"progetto":
			return "Adesso: arriva con l'Atto III. Tieni libero un posto per il Cantiere." if StoryManager.act() < 3 else \
				"Adesso: %s. %s." % [ProjectText.summary(), ProjectText.gate()]
		"assalto":
			return "Adesso partirebbero con te %d navi su %d, e il Cantiere è al %d%%. %s." % [FinalAssault.ships().size(), GameState.regions.size(),
				roundi(FinalAssault.power() * 100.0), ProjectText.gate()]
	return ""


## Numero con il segno: +24, −3, 0.
static func signed(value: float) -> String:
	var n := roundi(value)
	return "0" if n == 0 else ("+%d" % n if n > 0 else "−%d" % -n)


## Quanto rende in media una stanza in tutta la giornata, con uno o due addetti (due turni).
static func _mean_yield(type: int, workers: int) -> float:
	var rates: Array = Schedule.PLANTS.get(type, [Schedule.SHIFT_YIELD, 0.0])
	return rates[0] if workers == 2 else (rates[0] + rates[1]) / 2.0


# --- Le pagine ---

static func _start() -> String:
	return "\n".join([
		"Il mondo ha un Robot solo, il tuo. La base serve a tenerlo in piedi.",
		"",
		"Il giro è sempre lo stesso:",
		"1. Costruisci stanze e metti qualcuno a farle lavorare.",
		"2. Le stanze producono risorse da sole, ogni %d secondi." % ResourceManager.BASE_PRODUCTION_INTERVAL,
		"3. Circa ogni %d minuti suona l'allarme: lanci il Robot e combatti." % (WorldManager.ATTACK_INTERVAL / PER_MINUTE),
		"4. Dopo lo scontro ripari il Robot, curi i Piloti e spendi il bottino.",
		"",
		"Le quattro risorse sono in alto: ⚡ Energia, ⚙️ Leghe, 💰 Fondi, 💾 Dati. Il numero tra parentesi è quanto sale o scende in un minuto. Se una è in rosso, cliccala: si apre la pagina che spiega da dove viene.",
		"",
		"Il tempo non si ferma mentre costruisci. Per ragionare con calma premi P: in pausa puoi costruire, assumere e dare ordini.",
		"",
		"La storia ha tre atti: vinci %d scontri per il secondo, dove arriva %s; poi costruisci la macchina che chiude la guerra." % [StoryData.ACT1_VICTORIES,
			"uno scienziato rivale con il suo Robot nero" if GameState.story.is_empty() else StoryManager.tell("[il|la] {rivale} con il suo Robot nero, {robot_nero}")]])


static func _energy() -> String:
	return "\n".join([
		"L'Energia è la benzina della base. La fanno i Generatori e si accumula in alto a sinistra.",
		"",
		"Chi la produce:",
		"• Generatore: circa %d ⚡ al minuto per livello con un Manutentore, %d con due che si danno il cambio. Quando non c'è nessuno di turno va avanti da solo: i kW restano gli stessi, ma di Energia ne dà la metà." % [
			2.0 * PER_MINUTE * _mean_yield(RoomData.RoomType.GENERATORE, 1), 2.0 * PER_MINUTE * _mean_yield(RoomData.RoomType.GENERATORE, 2)],
		"",
		"Chi la consuma:",
		"• Ogni stanza accesa, in proporzione ai suoi kW: un Laboratorio %d ⚡ al minuto, un Hangar %d." % [
			RoomData.LOAD_KW[RoomData.RoomType.LABORATORIO] * RoomData.ENERGY_PER_KW * PER_MINUTE,
			RoomData.LOAD_KW[RoomData.RoomType.HANGAR] * RoomData.ENERGY_PER_KW * PER_MINUTE],
		"• La Fonderia, che ne usa %d ⚡ in più al minuto per fondere le Leghe." % (ResourceManager.FONDERIA_ENERGY_PER_LEVEL * PER_MINUTE),
		"• Il Robot: ogni lancio fa il pieno, e le armi più forti ne chiedono altra in combattimento.",
		"",
		"Se finisce, le stanze restano al buio e smettono di lavorare. Rimedi: un altro Generatore, potenziarne uno, o spegnere le stanze che non servono.",
		"Se avanza, si vende al mercato («⚡ Rete e mercato»): %d ⚡ per 1 💰." % BaseManager.SELL_ENERGY_RATE])


static func _alloys() -> String:
	return "\n".join([
		"Le Leghe sono il metallo: servono per costruire, scavare, potenziare il Robot e ripararlo.",
		"",
		"Da dove vengono:",
		"• Fonderia: circa %d ⚙️ al minuto per livello con un Manutentore, %d con due che si danno il cambio. È l'unica stanza che le produce: costruiscila presto." % [
			ResourceManager.FONDERIA_METAL_PER_LEVEL * PER_MINUTE * _mean_yield(RoomData.RoomType.FONDERIA, 1),
			ResourceManager.FONDERIA_METAL_PER_LEVEL * PER_MINUTE * _mean_yield(RoomData.RoomType.FONDERIA, 2)],
		"• Scontri vinti, più i rottami che raccogli volando nella Sortita.",
		"• Mercato («⚡ Rete e mercato»): %d 💰 per 1 ⚙️. È il modo più rapido quando hai Fondi che avanzano." % BaseManager.MARKET_RATE,
		"",
		"Dove vanno:",
		"• Riparare il Robot costa 1 ⚙️ ogni %d HP: tienine sempre una scorta prima di un attacco." % int(1.0 / ResourceManager.REPAIR_METAL_PER_HP),
		"• I ricambi per il Magazzino, %d ⚙️ l'uno: l'Officina li fa da sola, ma non tocca le ultime %d." % [SpareParts.METAL, SpareParts.KEEP],
		"• Le stanze tecniche (Hangar, Generatore, Officina) chiedono soprattutto Leghe; quelle per le persone (Bar, Infermeria, Biblioteca) soprattutto Fondi."])


static func _funds() -> String:
	return "\n".join([
		"I Fondi sono i soldi delle nazioni: pagano le persone e le attrezzature delle stanze.",
		"",
		"Da dove vengono:",
		"• Ogni regione della 🌍 Mappa paga in continuazione. Paga meno se ha Panico, e smette del tutto se il Panico arriva a %d." % WorldManager.WITHDRAW_PANIC,
		"• La fiducia cresce: ogni vittoria convince le regioni a dare un po' di più.",
		"• Vittorie, missioni dell'ONU e vendite al mercato.",
		"• Gli scontri in diretta TV, con una Sala Trasmissioni, e i prigionieri consegnati all'ONU.",
		"",
		"Dove vanno:",
		"• Stipendi: %d 💰 al minuto per persona. Più gente assumi, meno Fondi restano." % (StaffData.SALARY_PER_CYCLE * PER_MINUTE),
		"• Assumere costa %d 💰, un Pilota %d." % [StaffData.RECRUIT_COSTS[StaffData.Role.TECNICO_HANGAR], StaffData.RECRUIT_COSTS[StaffData.Role.PILOTA]],
		"• Attrezzature delle stanze e del Robot.",
		"",
		"Se non bastano per gli stipendi chi non è pagato si demoralizza, la Sanità Mentale crolla e a zero l'equipaggio si ammutina. Prima di arrivarci vendi al mercato quello che avanza: Leghe, Energia o Dati."])


static func _data() -> String:
	return "\n".join([
		"I Dati sono quello che i Laboratori scoprono.",
		"",
		"Da dove vengono:",
		"• Laboratorio: circa %d 💾 al minuto per livello con un Tecnico di Laboratorio, %d con due che si danno il cambio." % [
			1.5 * ResourceManager.LAB_DATA_PER_LEVEL * PER_MINUTE * _mean_yield(RoomData.RoomType.LABORATORIO, 1),
			1.5 * ResourceManager.LAB_DATA_PER_LEVEL * PER_MINUTE * _mean_yield(RoomData.RoomType.LABORATORIO, 2)],
		"• I rottami dei mostri battuti, da analizzare in 🔬 Ricerca.",
		"",
		"A che cosa servono:",
		"• 🔬 Ricerca: tecnologie che restano per tutta la partita. Un Laboratorio che ricerca non produce Dati: averne due aiuta.",
		"• Potenziare le stanze e il Robot.",
		"• Se avanzano, si vendono come brevetti al mercato: %d 💾 per 1 💰." % BaseManager.SELL_DATA_RATE])


static func _grid() -> String:
	return "\n".join([
		"Una stanza lavora solo se riceve corrente da un Generatore: se gli è affiancata si attacca da sola, altrimenti le serve una canalina (vedi «🔌 L'impianto elettrico»).",
		"",
		"• Ogni Generatore porta %d kW per livello. Ogni stanza ne occupa qualcuno: Alloggi %d, Laboratorio %d, Fonderia %d, Hangar %d." % [
			PowerManager.GENERATOR_KW_PER_LEVEL, RoomData.LOAD_KW[RoomData.RoomType.ALLOGGI], RoomData.LOAD_KW[RoomData.RoomType.LABORATORIO],
			RoomData.LOAD_KW[RoomData.RoomType.FONDERIA], RoomData.LOAD_KW[RoomData.RoomType.HANGAR]],
		"• Se le stanze chiedono più kW di quanti ce ne sono, o di quanti ne porta la linea, qualcuna va in blackout e può danneggiarsi. Si spengono per prime le più lontane dai Generatori, a meno che tu dia delle priorità.",
		"",
		"I kW e l'Energia ⚡ sono due cose diverse: i kW dicono quante stanze puoi tenere accese insieme, l'Energia è la scorta che si consuma.",
		"",
		"«Priorità all'Hangar» dà la corrente agli hangar per primi. Il fusibile si monta sulle scatole dell'impianto, e protegge un ramo intero. Un Accumulatore copre i momenti in cui i kW non bastano.",
		"",
		"Perché una stanza si rovina:",
		"• va in blackout: la sovratensione le toglie %d HP;" % PowerManager.SURGE_DAMAGE,
		"• nel Geofront c'è un terremoto: %d HP a una stanza a caso;" % BiomeManager.EARTHQUAKE_DAMAGE,
		"• la base è sotto attacco e il Robot parte tardi, o viene sconfitto;",
		"• degli intrusi arrivano fin lì e la sabotano;",
		"• qualcuno perde la testa e la sabota, o esplode un Generatore pieno di Scorie.",
		"A parte la sovratensione, un colpo arriva anche alle stanze vicine: metà a quelle attaccate, sempre meno lungo un corridoio, niente oltre una porta blindata.",
		"",
		"Sulla mappa la stanza rovinata ha una barra sotto e un segnale: passaci sopra per sapere che cosa è successo. La sistema piano un Manutentore che non ha altro da riparare; uno assegnato lì è sei volte più veloce. Se gli HP arrivano a zero la stanza va distrutta."])


static func _plant() -> String:
	return "\n".join([
		"Le canaline portano la corrente dai Generatori alle stanze. Sono un livello a parte: passano dove vuoi, dentro le stanze, nei corridoi e anche nella roccia. Le vedi e le disegni nella vista dell'impianto: tasto E, o il pulsante 🔌.",
		"",
		"• Canalina, %d ⚙️ a tratto: regge %d kW. Alimenta tutte le stanze che attraversa. Nella roccia costa %d ⚙️ in più." % [
			Wiring.COST[Wiring.CANALINA], Wiring.KW[Wiring.CANALINA], Wiring.ROCK_COST],
		"• Dorsale, %d ⚙️ a tratto: regge %d kW. È la linea principale, da cui partono i rami. Tirata sopra una canalina la rinforza." % [
			Wiring.COST[Wiring.DORSALE], Wiring.KW[Wiring.DORSALE]],
		"• Scatola di derivazione, %d ⚙️: serve dove una linea si divide, e si aggiunge da sola quando ti attacchi in mezzo. Due linee che si incrociano dritte non si toccano." % Wiring.BOX_COST,
		"",
		"Clicca una scatola per spegnere tutto quello che ha oltre, o per darle una priorità: chi resta acceso quando i kW non bastano. Ci puoi montare anche una protezione per tutto il ramo:",
		"• 🧯 Fusibile, %d ⚙️: nei blackout salta lui. Il ramo si spegne finché non lo ripristini, ma nessuna stanza si danneggia." % Wiring.BOX_FUSE_COST,
		"",
		"I colori: verde passa bene, giallo è quasi piena, rosso non basta e qualcuno resta al buio, grigio non arriva a nessun Generatore. I numeri sono i kW che passano e quelli che la linea regge.",
		"",
		"Hai fretta? Nel riquadro della stanza c'è «🔌 Collega»: tira la linea più corta fino a dove ci sono kW liberi. Ma con due strade per la stessa ala, se una si rompe l'altra la tiene accesa. Lo stesso fa un Accumulatore messo in quell'ala, finché è carico.",
		"",
		"Un colpo a una stanza può bruciare le canaline che ci passano dentro. Le ripara un Manutentore, o le ritiri tu."])


static func _raids() -> String:
	return "\n".join([
		"Ogni due o tre attacchi, nella pausa tra uno e l'altro, una trivella aliena buca la parete della base. Sbuca dove la rete dei corridoi confina con l'esterno; solo se non trova un punto così entra da una stanza. Hai %d secondi per prepararti, %d in più per ogni livello del Radar, che dice anche che cosa cercano e per dove passeranno." % [
			RaidManager.WARNING, RaidManager.WARNING_PER_RADAR],
		"",
		"Che cosa fanno:",
		"• sabotano una stanza importante: arrivati lì gli servono circa %d secondi, poi la stanza perde almeno %d HP;" % [RaidManager.JOB_TIME, RaidManager.SABOTAGE],
		"• oppure rubano, e scappano verso la trivella: chi cade restituisce il bottino. Cercano prima di tutto i ricambi del Magazzino; se non ce ne sono, Leghe o Dati.",
		"• se nella Cella c'è un prigioniero vengono a liberarlo, prima di ogni altra cosa.",
		"Finché ci sono intrusi in una stanza, quella non lavora e chi ci sta dentro si fa male.",
		"",
		"Chi li ferma:",
		"• Addetti Sicurezza: si assumono da «👥 Personale». Quando entrano gli intrusi accorrono da soli lungo corridoi e scale, sparano, e sotto %d di Salute si ritirano. Vigilanza e reattività fanno più danni, la resistenza ne fa prendere meno." % RaidManager.GUARD_RETREAT,
		"• Guardiola: è la loro stanza, ce ne stanno %d per livello. Metà fa la ronda nei corridoi, così all'allarme c'è già qualcuno in giro; appena si sente la trivella vanno ad appostarsi, dietro una porta blindata se ce n'è una sulla strada. Ogni livello dà il %d%% di danni in più e il %d%% di ferite in meno. Deve essere accesa. Un Addetto Sicurezza in un'altra stanza la protegge, ma parte solo quando gli intrusi sono già dentro." % [
			StaffRules.GUARDS_PER_LEVEL, 100 * PatrolManager.DAMAGE_PER_LEVEL, 100 * PatrolManager.ARMOR_PER_LEVEL],
		"• 🎯 Torretta, %s: sta in un corridoio e spara a chi passa sul suo piano, fino a %d caselle. Vuole il corridoio illuminato, cioè una stanza accesa che ci si apre." % [
			Defenses.cost_text(Defenses.TURRET), int(Defenses.TURRET_RANGE)],
		"• 🚪 Porta blindata, %s: gli intrusi devono sfondarla. Se girarci attorno è più corto fanno il giro, quindi puoi decidere tu dove farli passare. Torrette e Addetti Sicurezza ci sparano attraverso, al riparo." % Defenses.cost_text(Defenses.DOOR),
		"Clicca un intruso per dire a guardie e torrette di mirare prima a lui. Se hai una Cella puoi anche ordinare di prenderlo vivo: vedi «⛓ Cella e prigionieri».",
		"",
		"Una porta blindata serve anche contro i guasti: ferma lì il danno che arriva lungo il corridoio, l'acqua e i parassiti. Il personale ci passa sempre.",
		"",
		"Nell'Atto III, da quando hai il Cantiere, vogliono solo la macchina: vengono una volta per fase, e quando la carichi è un assedio. È tutto nella pagina «☄ La macchina finale».",
		"",
		"Con gli intrusi dentro i lavori sono fermi: corridoi e difese si costruiscono prima. Porte e torrette rotte le ripara un Manutentore. Ogni intruso eliminato lascia %d 💾 e %d ⚙️, e se non ne scappa nessuno prendi un rottame dalla trivella." % [
			RaidManager.KILL_DATA, RaidManager.KILL_METAL]])


static func _prison() -> String:
	return "\n".join([
		"Gli intrusi si possono anche prendere vivi. Serve una Cella (%s): ne basta una, e tiene un prigioniero per livello." % _cost_text(RoomData.RoomType.CELLA),
		"",
		"Come si fa:",
		"• Clicca un intruso e premi «⛓ Prendetelo vivo». Da quel momento nessuno gli spara: le guardie gli vanno addosso e lo tengono fermo finché non si arrende. Se è ferito si arrende prima. Per un Ariete ci vogliono due guardie.",
		"• Poi una guardia lo porta nella Cella, e intanto non combatte. Se viene ferita troppo, lui si libera e scappa.",
		"• Se non dici niente, le guardie prendono vivo l'ultimo che resta. Nel riquadro della Cella lo puoi spegnere.",
		"",
		"Che cosa farne:",
		"• Consegnarlo all'ONU: almeno %d 💰, di più se la sua squadra era forte; un Ragno vale meno, un Ariete il doppio. Se l'ONU ti ha chiesto un alieno vivo, la missione è compiuta." % Prison.PRICE,
		"• Studiarlo: scegli una famiglia di mostri tra quelle che hai già incontrato. Un Tecnico di Laboratorio lascia il suo posto e ci lavora circa una giornata; da lì in poi il Robot fa il %d%% di danni in più contro quella famiglia." % roundi(Prison.STUDY_BONUS * 100),
		"• Dopo lo studio resta lì. Lo puoi studiare ancora per un'altra famiglia, ma ha sempre meno da dire: la seconda volta ci vogliono due giornate, la terza tre. O lo consegni, e per uno già studiato l'ONU paga la metà.",
		"",
		"Che cosa si rischia:",
		"• Finché è lì, la squadra dopo viene a liberarlo, e non aspetta il suo turno: più lo tieni, più rischi di perderlo. Però sai già dove andrà: puoi preparare porte blindate e torrette sulla strada.",
		"• La serratura va a corrente. Se la Cella resta al buio tiene ancora qualche secondo, poi si apre, e lui corre verso l'uscita. Le guardie possono riprenderlo."])


static func _links() -> String:
	return "\n".join([
		"Corridoi, scale e ascensori sono una rete sola: li disegni trascinando sulla mappa, da «🏗 Costruisci», e dove due tratti si toccano si uniscono.",
		"",
		"• Corridoio, %d ⚙️ a casella: corre su un piano, e tutte le stanze che tocca ci si aprono." % BaseLayout.PASSAGE_COST[BaseGraph.CORRIDOIO],
		"• Scala, %d ⚙️ a piano: a ogni piano ha un pianerottolo, da cui partono stanze e corridoi da tutti e due i lati. Sopra un corridoio ne diventa la biforcazione. Si sale in %d secondi a piano." % [
			BaseLayout.PASSAGE_COST[BaseGraph.SCALA], ScrambleTime.STAIRS_SECONDS],
		"• Ascensore, %d ⚙️ a piano: come la scala, ma dopo %d secondi di attesa fa un piano ogni %d. Va prima ricercato." % [
			BaseLayout.PASSAGE_COST[BaseGraph.ASCENSORE], ScrambleTime.ELEVATOR_WAIT, ScrambleTime.ELEVATOR_SECONDS],
		"• Nella roccia si paga anche lo scavo.",
		"",
		"Perché non attaccare tutte le stanze? La porta tra due stanze lascia passare metà di un danno. Un corridoio lo dimezza ancora a ogni casella, e rallenta acqua, vapori e parassiti. Una 🚪 porta blindata nel corridoio li ferma del tutto.",
		"",
		"Una casella può crollare: non ci si passa più, e le canaline che ci correvano si rompono. La riapre un Manutentore, quando nella sua stanza non c'è niente da riparare.",
		"",
		"Togliere un tratto è immediato e rende il %d%% delle Leghe; ci puoi costruire sopra una stanza senza toglierlo prima. Demolire una stanza costa Fondi, rende il %d%% e lascia macerie per %d minuti." % [
			roundi(BaseLayout.PASSAGE_REFUND * 100), roundi(RoomData.DEMOLITION_REFUND * 100),
			roundi(RoomData.RUBBLE_CYCLES * ResourceManager.BASE_PRODUCTION_INTERVAL / 60.0)]])


static func _staff() -> String:
	return "\n".join([
		"Una stanza vuota non lavora: serve almeno una persona del ruolo giusto, al massimo %d. Due addetti si danno il cambio, uno di giorno e uno di notte; nello stesso turno, ogni addetto oltre il primo rende il %d%% in più." % [
			StaffRules.MAX_WORKERS, StaffRules.EXTRA_WORKER_BONUS * 100],
		"",
		"• Manutentore: Generatore, Fonderia, Deposito Scorie; ripara le stanze.",
		"• Tecnico di Laboratorio: Laboratorio, Radar, Serra, Stabilizzatore.",
		"• Tecnico Hangar: l'Hangar del Titano (senza, il Robot non parte), l'Officina, l'Armeria, e gli hangar delle navicelle, dove è facoltativo: tiene pronta la navicella.",
		"• Medico: Infermeria.",
		"• Addetto Sicurezza: sta in Guardiola, fa le ronde e accorre contro gli intrusi. Mandato in un'altra stanza elimina i parassiti, e lì un colpo fa il 20% di danni in meno.",
		"• Pilota: guida il Robot. Si assegna con «→ Robot». Uno in più può guidare la navicella di supporto.",
		"",
		"Ogni livello di Alloggi dà %d letti: senza letti non puoi assumere." % StaffManager.BEDS_PER_LEVEL,
		"",
		"Chi lavora si stanca e si stressa, e rende meno. Dopo il turno dorme, si svaga e si allena, se c'è dove andare: le ore le decidi tu, nella pagina 🌙 Orari e addestramento. Chi è ferito va da solo in Infermeria.",
		"",
		"Le abilità contano: passaci sopra col mouse nella scheda di una persona per sapere a che cosa serve ognuna. Chi è bravo nella sua fa rendere la stanza fino al 20% in più, chi è scarso il 16% in meno.",
		"",
		"Ognuno ha un carattere, che si scopre col tempo: certi caratteri nella stessa stanza litigano, altri lavorano meglio insieme."])


static func _schedule() -> String:
	var usual := Schedule.DEFAULT
	return "\n".join([
		"La giornata dura 24 ore, cioè due minuti veri: un'ora ogni %d secondi. L'orologio è in alto, e cliccandolo si aprono gli orari." % ResourceManager.BASE_PRODUCTION_INTERVAL,
		"",
		"Un turno sono 12 ore di lavoro: di giorno dalle 6 alle 18, di notte dalle 18 alle 6. Un nuovo addetto prende da solo il turno scoperto; lo cambi con «🌙 Orario» nella sua scheda. Con un addetto solo una stanza si ferma per mezza giornata, con due non si ferma mai.",
		"Generatori, Serra e Deposito Scorie non si fermano mai: quando non c'è nessuno di turno rendono solo un po' meno. Anche Radar, Stabilizzatore e Hangar funzionano mentre il loro addetto dorme.",
		"",
		"Finito il turno si mangia: %d ore, uguali per tutti (vedi «🍜 Mensa»). Le altre %d si dividono in tre, per ruolo o per una persona sola:" % [Schedule.MEAL_HOURS, Schedule.SPLIT_HOURS],
		"• 💤 Sonno, di solito %d ore: toglie la Stanchezza. Vuole un letto negli Alloggi, accesi." % usual[Schedule.SLEEP],
		"• ☕ Ricreazione, di solito %d: toglie lo Stress. Bar (il più rapido, ma dopo %d ore di fila fa male), Biblioteca (lenta, e riposa un po'), Sala Giochi (alza l'Armonia, ma chi non si sopporta litiga), Giardino Zen (attenua i traumi)." % [
			usual[Schedule.PLAY], WellbeingManager.BAR_SAFE_CYCLES],
		"• 🎯 Addestramento, di solito %d: migliora le abilità, nella stanza Addestramento." % usual[Schedule.STUDY],
		"Senza la stanza giusta quelle ore si dormono. Chi è molto stressato e non è stanco non prende sonno: si svaga anche nelle ore di letto.",
		"",
		"Se la somma non arriva a %d, quello che manca sono straordinari: si lavora di più, ma ogni ora in più stanca il doppio e stressa il triplo. Qualche giorno si regge, poi la gente crolla dal sonno." % Schedule.SPLIT_HOURS,
		"",
		"L'Addestramento va bene per tutti: simulatore per i Piloti, poligono per le guardie, banco di prova per i tecnici, lavagna per chi studia. Al livello 1 porta un'abilità fino a %d, e ogni livello una più su. Per un punto servono da %d a %d ore: più uno è bravo, più ce ne vuole. Quale abilità allenare si sceglie persona per persona. Chi non ha un lavoro ed è assegnato alla stanza ci passa tutto il giorno." % [
			Schedule.cap_of(1), Schedule.hours_needed(1), Schedule.hours_needed(StaffData.MAX_STAT - 1)],
		"",
		"Quando suona l'allarme i Tecnici Hangar si svegliano e corrono al loro posto. I Piloti partono da dove si trovano: di turno aspettano accanto alla loro navicella, di notte dormono, quindi tieni gli Alloggi vicini agli hangar. Le guardie si alzano se arriva una trivella, e un Manutentore mandato a riparare una stanza non stacca finché non ha finito. Gli altri dormono: ne hanno bisogno."])


static func _canteen() -> String:
	return "\n".join([
		"Finito il turno si va tutti a mangiare, per %d ore. Poi vengono la ricreazione, l'addestramento e il sonno." % Schedule.MEAL_HOURS,
		"",
		"• A tavola si stacca un po': ogni pasto toglie %d di Stress e %d di Stanchezza." % [Canteen.RELIEF * Schedule.MEAL_HOURS, Canteen.REST * Schedule.MEAL_HOURS],
		"• Chi mangia insieme fa amicizia più in fretta. Chi non si sopporta invece ogni tanto litiga: se sono sempre gli stessi due, dai a uno l'altro turno.",
		"• Contano i posti: %d, e %d in più per ogni livello. Chi fa lo stesso turno arriva tutto insieme, alle 18 o alle 6; chi fa gli straordinari arriva dopo. Se metà del personale lavora di notte, basta la metà dei posti." % [Canteen.SEATS, Canteen.SEATS_PER_LEVEL],
		"• Chi non trova posto, o trova la Mensa al buio, mangia in camera, e lo Stress gli sale di %d. Ogni giorno tocca a persone diverse." % (Canteen.ALONE * Schedule.MEAL_HOURS),
		"• Se l'allarme suona all'ora di cena, i Piloti partono da lì: vicino agli hangar sta bene.",
		"",
		"Finché siete meno di %d non serve: in pochi ci si arrangia. Il pannello degli orari, cliccando l'orologio in alto, dice a che ora ci si va e se c'è posto per tutti." % Canteen.FEW])


static func _morale() -> String:
	return "\n".join([
		"Due numeri in alto dicono come sta la gente.",
		"",
		"Sanità Mentale: quanto l'equipaggio regge la guerra. Scende con sconfitte, morti e stipendi non pagati; risale con la calma. A zero c'è l'ammutinamento, e la partita finisce.",
		"",
		"Armonia: quanto le persone vanno d'accordo. Sopra 75 le stanze producono il 10% in più, sotto 25 il 20% in meno. Sale quando risolvi i diverbi.",
		"",
		"Quando due litigano, o qualcuno chiede un aumento, si apre una scelta: ascoltare costa tempo o Fondi, ma lascia meno rancore."])


static func _alarms() -> String:
	return "\n".join([
		"Circa ogni %d minuti gli invasori attaccano una regione. Suona l'allarme e hai %d secondi per lanciare il Robot dal pannello «🤖 Robot»." % [
			WorldManager.ATTACK_INTERVAL / PER_MINUTE, WorldManager.ATTACK_COUNTDOWN * ResourceManager.BASE_PRODUCTION_INTERVAL],
		"",
		"Per partire servono: gli hangar accesi e con corrente, coi pozzi di lancio liberi, e tutti i Piloti al loro posto e in salute. Il Titano vuole anche un Tecnico nell'Hangar grande.",
		"",
		"• Vinci: nella regione il Panico scende, e la regione ti ricompensa con la sua specialità (in Europa Leghe, in Giappone Dati…).",
		"• Perdi: il Panico sale e il Robot torna malconcio.",
		"• Non parti: il Panico sale ancora di più.",
		"",
		"👹 Ogni regione ha i suoi mostri: arrivano %s. Fa eccezione la regione della tua base: lì vengono %s. E una volta su quattro, dappertutto, può spuntare la nemesi della tua Tesi." % [
			_wildlife(), EnemyData.HABITATS[GameState.base_type]["from"]],
		"",
		"A volte attaccano due regioni insieme, con due mostri diversi: ne difendi una, che dà la ricompensa doppia, e l'altra paga. Nell'Atto III succede una volta su due. Lì sulla mappa si apre anche il varco, nell'oceano, e a ogni attacco è più largo.",
		"",
		"Il Panico taglia i Fondi della regione. Nella 🌍 Mappa vedi come sta ogni regione e che cosa offre.",
		"Il tempo che i Piloti impiegano a raggiungere la cabina conta: tieni gli hangar vicini agli Alloggi e alla superficie. Un Radar riconosce il mostro in arrivo, e così sai che armi montare; di livello 2 sa anche il suo punto debole, che se no scopri colpendolo."])


## «dal mare in Giappone e in Oceania, dal deserto in Africa…».
static func _wildlife() -> String:
	var parts: Array[String] = []
	for biome: int in EnemyData.HABITATS:
		var names: Array = WorldData.REGIONS.keys().filter(func(id): return WorldData.REGIONS[id]["habitat"] == biome).map(func(id): return "in " + WorldData.REGIONS[id]["name"])
		parts.append("%s %s" % [EnemyData.HABITATS[biome]["from"], " e ".join(names)])
	return ", ".join(parts)


static func _hangars() -> String:
	return "\n".join([
		TutorialManager.hangars_text(),
		"",
		"Sopra la rampa, nella metà di sinistra dell'hangar, sale il pozzo di lancio, fino in superficie; quello del Titano è largo quanto il suo Hangar. Il pozzo occupa la sua colonna: lo attraversano i corridoi, non le stanze né le scale. Scavarlo costa, quindi gli hangar stanno bene in alto; ma in alto lo spazio è poco, e ogni casella in più di pozzo sono %d s." % int(LaunchBays.RISE_SECONDS),
		"Nella Stazione Spaziale e nella Fortezza fuori è da ogni parte: si può uscire anche dai lati.",
		"",
		"Il pozzo ha i suoi HP, di più se potenzi l'hangar. Si rovina quando è colpito l'hangar, o una stanza accanto al pozzo. E se l'attacco è nella regione della base, spesso i primi caccia nemici sparano a un portello prima ancora che tu parta.",
		"• Rovinato: la navicella parte fino a %d s dopo le altre, e le raggiunge in volo." % int(LaunchBays.DELAY_SECONDS),
		"• Crollato: resta a terra. Il Robot si forma senza di lei e colpisce meno; se era l'unica, non si parte.",
		"Lo ripara un Manutentore di turno che non ha altro da fare: di solito basta meno di un minuto. Con l'allarme che suona puoi aspettarlo, o partire com'è.",
		"",
		"Ogni Pilota ha il suo hangar: quando è di turno e non ha altro da fare aspetta lì. Con un hangar in più, chi ha il suo fuori uso parte da quello. Un Tecnico Hangar tiene pronta la navicella: si parte %d s prima." % int(LaunchBays.CREW_SECONDS)])


static func _support() -> String:
	var lines := [
		"Facoltativa, per qualunque Robot. È una navicella da carico: contro il Boss porta al Robot quello che gli serve.",
		"",
		"Le servono un Hangar Supporto, con il suo pozzo di lancio come gli altri, e un Pilota in più, che non faccia parte dell'equipaggio. La affidi dal pannello «🤖 Robot». Se in superficie non resta una colonna libera per il pozzo, bisogna spostare una stanza.",
		"",
		"Nella stiva ci stanno due carichi, uno in più per ogni livello dell'hangar (fino a %d). Li scegli tu nel pannello del Robot, e l'Officina prepara da sola quelli che mancano:" % SupportShip.MAX_HOLD]
	for id: String in SupportShip.LOADS:
		var data: Dictionary = SupportShip.LOADS[id]
		lines.append("• %s %s (%d⚙️): %s.%s" % [data["icon"], data["name"], data["metal"], data["text"],
			" Prima va ricercata." if data.has("tech") and not ResearchManager.has(data["tech"]) else ""])
	lines.append_array([
		"Un Tecnico che prepara un carico intanto non ripara il Robot: con «prima i carichi» comincia da lì, se no li fa quando non c'è più niente da riparare.",
		"",
		"Nello scontro:",
		"• Nella Sortita vola dietro a tutti e non spara. Ogni tanto i nemici mirano a lei (segnale rosso): se cade, il Pilota si salva ma quello che portava è perso.",
		"• Contro il Boss chiami un carico quando vuoi, uno per scambio, e il Robot attacca lo stesso. Quelli non usati tornano alla base.",
		"• Negli scontri rapidi i carichi si usano da soli, quando servono."])
	if SupportShip.is_modular():
		lines.append_array(["",
			"Il tuo Robot ha due modi di ricevere braccia e gambe, e li scegli a ogni attacco:",
			"• Catapulta: bastano due Tecnici nell'hangar del Pilota, e nella Sortita non si rischia niente. Se l'attacco è nella regione della base o in una confinante i lanci sono facili; più lontano sono lunghi e difficili. La navicella resta alla base, e niente carichi.",
			"• Navicella: lanci facili ovunque, e il primo pezzo mancato si riprende. Porta anche i carichi. Ma se la abbattono perdi i pezzi: allora li lancia la catapulta, se ci sono i Tecnici.",
			"Il gioco segna con ★ quella adatta al luogo." + (" Con la Fortezza puoi anche avvicinarti tu." if GameState.base_type == GameData.BaseType.FORTEZZA_ITINERANTE else "")])
	return "\n".join(lines)


static func _robot() -> String:
	return "\n".join([
		"I danni restano: il Robot non torna nuovo da solo.",
		"",
		"• Lo ripara l'Officina, tra uno scontro e l'altro. Ci mette un po': se torna malridotto può non essere pronto per il prossimo allarme, a meno di avere dei ricambi. Vedi «🔧 Officina e ricambi».",
		"• Si potenzia nel pannello «🤖 Robot»: Attacco (danni), Difesa (danni subiti), Velocità (armi rapide e precisione). Ogni passo costa Leghe, Fondi e Dati.",
		"• Il limite è 5 per ogni livello dell'Hangar. Se il Robot si forma in volo conta la media degli hangar delle navicelle: ognuno che potenzi lo alza un po'.",
		"• I nemici crescono a ogni scontro: se resti fermo, ti superano.",
		"",
		"Conta anche chi lo guida: Attacco e Tecnica dei Piloti, quanto sono riposati e quanto vanno d'accordo."])


static func _workshop() -> String:
	return "\n".join([
		"L'Officina rimette in piedi il Robot. Ci lavorano i Tecnici Hangar, che fanno una cosa per volta, in quest'ordine:",
		"1. Riparano il Robot: circa il %d%% degli HP al minuto, 1 ⚙️ ogni %d HP. Vanno più in fretta se sono bravi in Meccanica, e un decimo in più per ogni livello della stanza. Ogni Tecnico lavora a un elemento per volta (una navicella, un braccio, il corpo del Titano): due nello stesso turno ne riparano due insieme. Finché il Robot è sotto la metà si va il doppio più in fretta, perché i pezzi si cambiano interi." % [
			roundi(ResourceManager.REPAIR_PER_MINUTE), int(1.0 / ResourceManager.REPAIR_METAL_PER_HP)],
		"2. Preparano i carichi della navicella di supporto e, nell'Atto III, i blocchi per il Cantiere.",
		"3. Se non c'è altro da fare, fanno ricambi per il Magazzino.",
		"",
		"Dopo uno scontro andato male il Robot può ripartire ancora ammaccato: il pannello «🤖 Robot» ti dice come sarà al prossimo attacco. Per fare prima servono più Tecnici: il secondo fa l'altro turno, e dal terzo in poi si lavora in due per volta. La Meccanica e il livello della stanza aiutano un po'. Ma ogni Tecnico vuole lo stipendio: i ricambi no.",
		"",
		"Il Magazzino (%s) tiene %d ricambi per livello, e ne basta uno. L'Officina li fa da sola, più in fretta se è di livello alto: %d ⚙️ l'uno, ma le ultime %d Leghe non le tocca." % [
			_cost_text(RoomData.RoomType.MAGAZZINO), SpareParts.PER_LEVEL, SpareParts.METAL, SpareParts.KEEP],
		"• Se il Robot torna rotto si montano subito, da soli: ognuno gli ridà il %d%% degli HP. Se preferisci decidere tu, togli la spunta nel riquadro del Magazzino." % roundi(SpareParts.SHARE * 100),
		"• Oppure ne spendi uno per la base: clicca una stanza rovinata e premi «📦 Usa un ricambio». Torna a posto all'istante, col suo pozzo di lancio, anche con l'allarme che suona.",
		"• I ladri cercano quelli, e chi ci arriva ne porta via metà: metti il Magazzino in fondo alla base, dietro una porta blindata."])


static func _armory() -> String:
	var lines := [
		"Il Robot porta %d armi. Quattro le hai dall'inizio; altre quattro si costruiscono nell'Armeria." % Armory.SLOTS,
		"",
		"L'Armeria (%s) ne basta una. Ci lavorano i Tecnici Hangar, un'arma alla volta: Leghe e Dati si pagano quando si comincia. Una stanza di livello più alto fa prima." % _cost_text(RoomData.RoomType.ARMERIA),
		"",
		"Ogni arma ha la sua prova di abilità, ed è fatta contro certi mostri:"]
	for id: String in DuelData.FORGED_WEAPONS:
		lines.append("• %s (%d⚙️ %d💾), contro %s. %s" % [DuelData.NAMES[id], Armory.PLANS[id]["metal"], Armory.PLANS[id]["data"],
			" e ".join(DuelData.COUNTERS[id].map(func(f): return EnemyData.FAMILIES[f]["name"])), DuelData.WEAPONS[id]["desc"]])
	lines.append_array([
		"",
		"Quali montare lo scegli dal pannello «🤖 Robot», quando vuoi. Ma con l'allarme già suonato ogni arma cambiata ritarda la partenza di %d secondi. Per questo serve il Radar: ti dice prima che famiglia arriva." % int(Armory.SWAP_SECONDS),
		"",
		"Senza Armeria si vince lo stesso, ma con più fatica. Negli scontri rapidi conta averla a bordo: con l'arma adatta il Robot fa il %d%% di danni in più, e ne prende di meno." % roundi((DuelData.COUNTER_BONUS - 1.0) * 100)])
	return "\n".join(lines)


static func _cost_text(type: int) -> String:
	return "%d⚙️ %d💰" % [RoomData.BASE_COSTS[type], RoomData.FUNDS_COSTS[type]]


## Quelle con regole loro si raccontano quando è il loro momento: prima se ne dice solo che arriveranno.
static func _families() -> String:
	var lines := [
		"Ogni mostro è di una famiglia, e la famiglia dice come si combatte. Il Radar, già al livello 1, ti dice quale arriva: hai il tempo di scegliere le armi.",
		"",
		"• Corazzati: molta Difesa, meno HP. Armi pesanti, e la corazza si rompe.",
		"• Veloci: attaccano per primi e schivano una parte dei colpi.",
		"• Rigeneranti: a ogni turno recuperano HP. Conviene fare in fretta."]
	var known: Array = EnemyData.SPECIAL.filter(func(f): return EnemyManager.is_unlocked(f) or not EnemyManager.is_new(f))
	for id: String in known:
		lines.append_array(["", "%s. %s" % [EnemyData.FAMILIES[id]["name"], CombatBriefings.family_text(id)],
			"Nella Sortita: " + CombatBriefings.ships_text(id),
			"L'arma fatta per loro è %s." % Armory.article(Armory.made_for(id))])
	if known.size() < EnemyData.SPECIAL.size():
		lines.append_array(["", "Più avanti ne arriveranno altre, che si combattono in un altro modo. La prima volta il gioco si ferma e te lo spiega."])
	return "\n".join(lines)


static func _fights() -> String:
	return "\n".join([
		"Uno scontro importante ha tre parti.",
		"",
		"🚀 Sortita. Guidi una navicella: ti muovi con le frecce, spari tenendo premuto Spazio e scatti con Maiusc per passare in mezzo ai colpi. Gli altri Piloti volano con te; con Tab prendi i comandi della loro navicella, e ognuna ha un'arma diversa. I nemici lasciano capsule: raccoglile.",
		"",
		"📦 Se c'è la navicella di supporto, vola in fondo: proteggila. Contro il Boss i suoi carichi li chiami con Q, W, E, R.",
		"",
		"🔗 Aggancio. Le parti si uniscono e nasce il Robot: più sei preciso, più bonus ha contro il Boss.",
		"",
		"👹 Boss. A tempo fermo scegli l'arma e la parte del mostro da colpire. Ogni arma ha la sua prova di abilità, scalda il Robot e poi si ricarica. Quando attacca lui, guarda che colpo prepara: si salta, ci si abbassa, si schiva o si para.",
		"",
		"Gli scontri comuni si possono fare in fretta: un ordine per la Sortita, l'Aggancio come sempre, un ordine per il Boss."])


static func _live() -> String:
	return "\n".join([
		"Con una Sala Trasmissioni (%s) puoi mandare in TV lo scontro del Robot. Ne basta una, con un Tecnico di Laboratorio alla regia. Ma vuole un'antenna: una colonna libera fino in superficie, come il pozzo di un hangar." % _cost_text(RoomData.RoomType.SALA_TRASMISSIONI),
		"",
		"Quando suona l'allarme decidi tu, dal pannello «🤖 Robot», con «📡 Manda in diretta TV lo scontro». In diretta si gioca per intero, e in alto c'è la barra degli Ascolti.",
		"",
		"Salgono:",
		"• con un bel colpo di un'arma che non si vedeva da un po' (nella plancia ha il segno 📺↑);",
		"• con una buona difesa, e quando rompi una parte del mostro;",
		"• col Colpo Finale: più è preciso, meglio è;",
		"• di più, se il Robot è quasi a terra: il pubblico trattiene il fiato.",
		"Scendono un po' a ogni scambio, e molto con la stessa arma due volte di fila o con «Difesa totale» (📺↓).",
		"",
		"Se vinci, gli Ascolti diventano Fondi: contro un mostro di livello 10, fino a %d 💰. E il Panico cala di %d in ogni regione." % [
			LiveShow.PRIZE + 10 * LiveShow.PRIZE_PER_LEVEL, -LiveShow.WIN_PANIC],
		"Se perdi non incassi niente, e il Panico sale di %d dappertutto." % LiveShow.LOSS_PANIC,
		"",
		"Anche gli alieni guardano la TV: il mostro dopo arriva preparato contro l'arma che hai usato di più, che gli fa il %d%% in meno. Dura uno scontro solo; il pannello del Robot te lo ricorda." % roundi((1.0 - LiveShow.EXPECTED) * 100),
		"",
		"Se durante lo scontro la Sala resta al buio, o le crolla l'antenna, la diretta salta: lo scontro continua, ma niente Fondi e niente Panico. L'antenna la ripara un Manutentore, come i pozzi di lancio."])


static func _project() -> String:
	return "\n".join([
		StoryManager.tell("Nell'Atto III c'è un modo solo per chiudere la guerra: costruire {il_progetto}, la macchina della tua Tesi, e partire all'assalto."),
		"",
		"Si costruisce nel Cantiere, una stanza grande (%d caselle su %d piani) che trovi in «🏗 Costruisci». Ci lavorano i Manutentori: due si danno il cambio, e chi è bravo in Riparazione monta più in fretta. Le fasi sono tre." % [
			RoomData.width_of(FinalProject.SITE_TYPE), RoomData.height_of(FinalProject.SITE_TYPE)],
		"",
		"1. Il corpo. L'Officina fa %d blocchi, %d⚙️ l'uno, e i Manutentori li montano. Chi fa un blocco intanto non ripara il Robot: nel riquadro del Cantiere decidi che cosa viene prima. Un'Officina di livello più alto, con più Tecnici, fa molto prima." % [
			FinalProject.BLOCKS, FinalProject.BLOCK_METAL],
		"",
		"2. Il motore. Il nucleo ce l'ha un Generale: un Colosso mai visto, che arriva con l'attacco successivo. Se lo batti, i Laboratori che non hanno ricerche in corso lo studiano (%d💾 in tutto) e poi va montato. Se perdi, il Generale torna all'attacco dopo." % FinalProject.STUDY_DATA,
		"",
		"3. Il pieno. Con «⚡ Carica» il Cantiere assorbe %d kW per circa %d minuti. Prende solo la corrente che avanza: se non basta si ferma lui, non le altre stanze, e poi riprende da solo. Serve una dorsale: se manca, il riquadro del Cantiere ti propone dove tirarla.%s" % [
			FinalProject.CHARGE_KW, roundi(FinalProject.CHARGE / PER_MINUTE),
			" Di notte, senza sole, la carica si ferma: con la tua Tesi ci vuole il doppio." if GameState.energy_type == GameData.EnergyType.FOTONICA else ""],
		"",
		"Il tempo. %s: ne esce l'Imperatore, e se perdi lì la partita finisce. Con la macchina carica invece parti tu quando vuoi, e se va male puoi riprovare." % [
			ProjectText.gate() if StoryManager.act() == 3 else "Nell'Atto III gli alieni aprono un varco in %d attacchi" % StoryData.ACT3_ATTACKS],
		"",
		"👾 Gli alieni. Una volta per fase, a lavoro avviato, una trivella viene a fermarla: punta al Cantiere, o al Laboratorio che studia il nucleo. Se ci arrivano perdi %d blocchi, o metà dello studio, o metà della carica; mai una fase finita. La carica è il momento peggiore: è un assedio, due trivelle insieme da due parti. Prima di cominciarla metti porte blindate e torrette sulla strada, e controlla gli Addetti Sicurezza." % FinalProject.LOST_BLOCKS,
		"",
		_rival(),
		"",
		"Se il Cantiere crolla, o lo demolisci per spostarlo, la macchina non va persa: la ritrovi nel prossimo."])


## L'assalto. La seconda forma dell'Imperatore si racconta solo a chi l'ha già vista.
static func _assault() -> String:
	var second := "👹 L'Imperatore. Combatte come gli altri mostri, ma è molto più forte: tieni da parte i carichi e l'Energia per i Colpi Finali. E non dare niente per scontato."
	if GameState.story.get("second_form", false):
		second = "👹 L'Imperatore. Battuto una volta si trasforma, e si chiude in una corazza: le armi gli fanno metà danno. La apre la macchina, col tasto M: ha %s%s. %s Sotto il 30%% di vita il Colpo Finale lo date insieme, tu e la macchina." % [
			FinalAssault.shots_text(), "" if FinalAssault.shots() == 1 else ", e ognuno la apre per due scambi", FinalAssault.effect_line()]
	return "\n".join([
		"Quando la macchina è carica l'assalto lo decidi tu, dal pannello «🤖 Robot». Prima di confermare vedi con che cosa parti, e che cosa si può ancora sistemare.",
		"",
		"🏗 Il Cantiere. La macchina spara dalla base mentre combatti, e i suoi colpi valgono quanto lui è intatto: al 60% fanno il 60%. Prima di partire fallo riparare.",
		"",
		"🌍 Le navi. Ogni regione con il Panico sotto %d ne manda una, fino a %d. Sparano con te, e si prendono una parte dei colpi. Il Panico cala vincendo, e da solo di 1 al minuto." % [AssaultData.SHIP_PANIC, WorldData.REGIONS.size()],
		"",
		"🚀 Il volo. Dura il doppio di una Sortita normale. A metà si passa il varco: attraversandolo le navicelle si riparano un po' e trovano uno sbarramento in più. Di là c'è la guardia dell'Imperatore, poi la sua nave ammiraglia.",
		"",
		second,
		"",
		"⚠ Se va male il Panico sale di %d in tutte le regioni, e dopo %d minuti puoi riprovare: la macchina resta carica, ma con più Panico arrivano meno navi." % [
			StoryData.FINAL_FAIL_PANIC, roundi(StoryData.FINAL_RETRY_CYCLES / PER_MINUTE)],
		"",
		"Se invece il varco si apre prima, è lui a venire da te, e non c'è una seconda volta. Con la macchina non finita nessuno spara dalla base, e ogni fase che manca lo rende più forte del %d%%." % roundi(StoryData.MISSING_STAGE_STRENGTH * 100)])


## Che cosa cambia secondo la sorte del rivale: tutte e due le strade, finché non si è scelto.
static func _rival() -> String:
	var arrested := "le nazioni pagano il %d%% in più e, durante l'assedio, %d soldati presidiano il Cantiere." % [
		roundi((StoryData.ARREST_FUNDING - 1.0) * 100), StoryData.SOLDIERS]
	var ally := "{robot_nero} combatte al tuo fianco (+%d%% di danno), durante l'assedio ferma da fuori mezza squadra e può difendere una città al posto tuo: ce la fa %d volte su 10." % [
		roundi((StoryData.ALLY_DAMAGE - 1.0) * 100), roundi(StoryData.ALLY_SAVES * 10)]
	var turncoat := " All'assalto finale però può passare col nemico, e lo scontro sarebbe più duro."
	var trust := " Il rischio %s %d%%, e cala di %d punti per ogni città che [gli|le] affidi."
	var text := "🤖 [Il|La] rivale. Vinto il duello decidi tu. Se [lo|la] arresti, " + arrested + " Se [lo|la] recluti, " + ally + turncoat + trust % [
		"parte dal", StoryData.RISK_START, StoryData.RISK_PER_CITY]
	if StoryManager.sends_soldiers():
		text = "🤖 {cognome} è agli arresti: " + arrested
	elif StoryManager.has_ally():
		text = "🤖 {cognome} è con te. " + ally + (turncoat + trust % ["adesso è del", StoryManager.betrayal_risk(), StoryData.RISK_PER_CITY] \
			if StoryManager.betrayal_risk() > 0 else " Ormai puoi fidarti.")
	return StoryManager.tell(text)


const _THESIS := {
	GameData.EnergyType.NUCLEARE: "Tanta Energia (+25%), ma i Generatori producono Scorie ☢.\n\n• Il Deposito Scorie le smaltisce: tienine abbastanza da compensare i Generatori.\n• Da 50 Scorie in su le radiazioni fanno ammalare tutti.\n• Da 100 in su ogni pochi secondi c'è il rischio che un reattore esploda.\n• In emergenza puoi smaltirle pagando, in «⚡ Rete e mercato».",
	GameData.EnergyType.PSICOTRONICA: "Il reattore si nutre delle menti: più alta è la Sanità Mentale, più Energia ottieni.\n\n• Ogni livello di Bar (o di un'altra stanza sociale) protegge 4 persone. Chi resta scoperto si stressa di continuo.\n• A 90 di Stress una persona impazzisce e può sabotare la base.\n• In cambio i Piloti mettono a segno più colpi critici.",
	GameData.EnergyType.XENOBIOLOGIA: "I Generatori sono vivi e mangiano Biomassa 🧬.\n\n• La Serra la coltiva: senza, i Generatori smettono di produrre. Al buio cresce piano, un terzo del normale, ma basta a ripartire.\n• Non accumularne troppa: sopra 50 attira i parassiti, che bloccano le stanze e si allargano.\n• Il Robot è organico e guarisce un poco da solo.",
	GameData.EnergyType.FOTONICA: "Vai a luce solare: di giorno tanta Energia, di notte niente.\n\n• L'Accumulatore si carica di giorno e tiene accesa la base di notte: averne due è prudente.\n• In alto vedi quanto manca al tramonto.\n• In combattimento gli scudi della tua flotta durano di più.",
	GameData.EnergyType.QUANTISTICA: "L'Energia cambia a caso a ogni ciclo, dalla metà a una volta e mezza.\n\n• La base subisce anomalie: stanze che si scambiano di posto, gravità invertita.\n• Lo Stabilizzatore le riduce e rende l'Energia più regolare.\n• In combattimento certi colpi nemici ti attraversano senza farti niente.",
	GameData.EnergyType.MAGNETICA: "I Generatori hanno un polo, Nord o Sud.\n\n• Due Generatori affiancati, o uniti da una linea senza scatole in mezzo, si aiutano se hanno polo opposto e si disturbano se ce l'hanno uguale. Una scatola sulla linea li scherma. Il polo si inverte con pochi ⚙️.\n• I Laboratori accanto a un Generatore ricevono interferenze: tienili lontani.\n• Ogni tanto arriva una tempesta magnetica, con un po' di preavviso.",
}

const _BIOMES := {
	GameData.BaseType.MONTAGNA: "La roccia protegge: quando il nemico colpisce la base, i danni sono il 30% in meno.

Ogni tanto però la terra trema e rovina le stanze. Un Manutentore libero è una buona assicurazione.",
	GameData.BaseType.SOTTOMARINO: "Il mare raffredda i Generatori: Energia +15%. La corrosione però rallenta le riparazioni.

Una stanza ridotta sotto metà degli HP si allaga: non lavora e fa ammalare chi c'è dentro. Riparala, o usa le pompe.",
	GameData.BaseType.GEOFRONT: "Nessun bonus e nessun guaio particolare: il posto migliore per imparare.",
	GameData.BaseType.FORTEZZA_ITINERANTE: "La base cammina: dalla 🌍 Mappa puoi spostarla vicino alle regioni in pericolo.

Lo spazio però è poco: 6 piani e 22 stanze al massimo (gli hangar delle navicelle, la Mensa e il Cantiere non contano). Ci sta una stanza di ogni tipo, non due di tutto: quando è piena, potenzia.

Tieni libero un posto per un Generatore in più, e uno grande per il Cantiere, che serve nell'Atto III.",
	GameData.BaseType.STAZIONE_SPAZIALE: "Il sole non manca mai: +20% Energia con la Fotonica. Le pareti però sono fragili: gli attacchi alla base fanno il 25% di danni in più.

Una stanza ridotta molto male si squarcia, e chi è dentro rischia la vita. Ripara presto.",
}
