# project_text.gd - Che cosa succede al Progetto Finale, in parole (2026-12-30)
# Per il riquadro del Cantiere, il pannello del Robot, quello della Ricerca e i suggerimenti: a che
# punto è ogni fase e soprattutto che cosa manca adesso per andare avanti. Le regole sono in FinalProject.
class_name ProjectText
extends RefCounted


## «Fase 1: il corpo».
static func phase_title(which: int) -> String:
	return "Fase %d: %s" % [which, String(FinalProject.PHASE_NAMES[which - 1]).to_lower()]


## A che punto è una fase, in poche parole.
static func phase_state(which: int) -> String:
	var p := FinalProject.state()
	match which:
		1:
			return "blocchi montati %d di %d%s" % [p["blocks"], FinalProject.BLOCKS, " · %d da montare" % p["stock"] if p["stock"] > 0 else ""]
		2:
			match p["core"]:
				FinalProject.SOUGHT:
					return "il nucleo ce l'ha il Generale %s" % FinalProject.general_name()
				FinalProject.WON:
					return "nucleo in studio, %d%%" % int(100.0 * p["study"] / FinalProject.STUDY)
				FinalProject.STUDIED:
					return "nucleo da montare, %d%%" % int(100.0 * p["mount"] / FinalProject.CORE_WORK)
				FinalProject.FITTED:
					return "nucleo montato"
			return "serve un nucleo alieno"
		3:
			return "%d%% di carica" % int(100.0 * p["charge"] / FinalProject.CHARGE)
	return ""


## Il riassunto su una riga: «Testata planetaria: fase 1 di 3, blocchi montati 2 di 6».
static func summary() -> String:
	if FinalProject.is_ready():
		return "%s: pronta a partire" % StoryManager.project_name() if StoryData.PROJECT_ARTICLES[GameState.energy_type][0] == "la " \
			else "%s: pronto a partire" % StoryManager.project_name()
	if FinalProject.site() == null:
		return "%s: manca il Cantiere" % StoryManager.project_name()
	return "%s: fase %d di %d, %s" % [StoryManager.project_name(), FinalProject.phase(), FinalProject.PHASES, phase_state(FinalProject.phase())]


## Quanto tempo resta: «Il varco si apre tra 5 attacchi».
static func gate() -> String:
	var left: int = GameState.story.get("countdown", 0)
	return "Il varco è aperto" if left == 0 else "Il varco si apre col prossimo attacco" if left == 1 else "Il varco si apre tra %d attacchi" % left


## Che cosa sta succedendo, o che cosa manca: { text, blocked: vero se tocca al giocatore }.
static func now(rm: ResourceManager, pm: PowerManager, grid := {}) -> Dictionary:
	if StoryManager.act() != 3:
		return { "text": "Arriva con l'Atto III.", "blocked": false }
	if FinalProject.is_ready():
		var wait: int = GameState.story.get("final_retry", 0)
		var whole := FinalAssault.power()
		if FinalProject.site() == null:
			return { "text": "⚠ La macchina è carica, ma senza un Cantiere all'assalto non può sparare: costruiscine un altro.", "blocked": true }
		if whole < 0.95:
			return { "text": "⚠ La macchina è carica, ma il Cantiere è al %d%%, e all'assalto i suoi colpi varranno altrettanto: prima di partire fallo riparare." % roundi(whole * 100.0), "blocked": true }
		return { "text": "La macchina è carica. L'assalto si può ritentare tra %s: intanto ripara il Robot, e calma le regioni." % _time(wait) if wait > 0 \
			else "La macchina è carica: l'assalto finale lo decidi tu, dal pannello «🤖 Robot».", "blocked": false }
	if FinalProject.site() == null:
		return { "text": "Costruisci il Cantiere da «🏗 Costruisci»: occupa %d caselle su %d piani." % [
			RoomData.width_of(FinalProject.SITE_TYPE), RoomData.height_of(FinalProject.SITE_TYPE)], "blocked": true }
	match FinalProject.phase():
		1:
			return _blocks_now(rm, grid)
		2:
			return _core_now(rm, grid)
	return _charge_now(pm, grid)


## A che punto è l'Officina coi blocchi, anche per il suo riquadro: { text, blocked }.
static func workshop(rm: ResourceManager, grid := {}) -> Dictionary:
	var p := FinalProject.state()
	var made: int = p["blocks"] + p["stock"]
	var shops: Array = GameState.base_graph.nodes.values().filter(func(r): return r.type == RoomData.RoomType.OFFICINA)
	if made >= FinalProject.BLOCKS:
		return { "text": "L'Officina ha finito i blocchi.", "blocked": false }
	if shops.is_empty():
		return { "text": "⚠ I blocchi li fa l'Officina, e non ce l'hai: costruiscila da «🏗 Costruisci».", "blocked": true }
	if rm.repair_workshops().is_empty():
		return { "text": "⚠ I blocchi li fa l'Officina, ed è ferma: %s." % _room_problem(shops[0], grid, "a"), "blocked": true }
	if not FinalProject.wants_blocks():
		return { "text": "⚠ Servono %d⚙️ per cominciare il prossimo blocco." % FinalProject.BLOCK_METAL, "blocked": true }
	if rm.block_crew().is_empty():
		return { "text": "L'Officina ha altro da fare (%s): i blocchi aspettano." % (
			"ripara il Robot" if GameState.robot != null and GameState.robot.is_damaged() else "prepara i carichi"), "blocked": false }
	return { "text": "L'Officina fa il blocco %d di %d: %d%%." % [made + 1, FinalProject.BLOCKS, int(100.0 * p["work"] / FinalProject.BLOCK_WORK)], "blocked": false }


## Perché nel Cantiere non si lavora ("" se si lavora).
static func site_problem(grid := {}) -> String:
	return "non c'è ancora" if FinalProject.site() == null else _room_problem(FinalProject.site(), grid)


## Perché adesso in Officina non lavora nessuno ("" se qualcuno c'è): lo dice a chi aspetta riparazioni,
## carichi e ricambi. «serve un'Officina», «l'Officina è spenta», «l'Officina è ferma: mancano kW».
static func workshop_problem(rm: ResourceManager, grid := {}) -> String:
	if not rm.repair_workshops().is_empty():
		return ""
	var shops: Array = GameState.base_graph.nodes.values().filter(func(r): return r.type == RoomData.RoomType.OFFICINA)
	if shops.is_empty():
		return "serve un'Officina"
	var why := _room_problem(shops[0], grid, "a").get_slice(":", 0)
	return "l'Officina %s" % (why if why.begins_with("è ") or why.begins_with("non è") else "è ferma" if why == "" else "è ferma: " + why)


## Perché in una stanza di lavoro non si lavora ("" se si lavora). a: la desinenza, «è spento» o «è spenta».
static func _room_problem(room: RoomData, grid: Dictionary, a := "o") -> String:
	if not room.is_active:
		return "è spent" + a
	if room.invaded:
		return "ci sono gli intrusi dentro"
	if room.flooded:
		return "è allagat" + a
	if room.breached:
		return "è squarciat" + a
	if room.infested:
		return "è infestat" + a
	if not room.powered:
		match grid.get("why", {}).get(room.id, ""):
			"staccata":
				return "non è collegat%s alla corrente" % a
			"linea":
				return "la sua linea non regge"
			"kw":
				return "mancano kW"
			"fusibile", "interruttore":
				return "il suo ramo è staccato dalla scatola"
		return "manca la corrente"
	var role: String = StaffRules.ROLE_NAMES[StaffRules.worker_role(room.type)]
	if not StaffRules.is_staffed(room):
		return "serve un %s" % role
	if not StaffRules.is_manned(room):
		return "a quest'ora non c'è nessuno di turno: un altro %s farebbe l'altro turno" % role
	return ""


# --- Fase per fase ---

static func _blocks_now(rm: ResourceManager, grid: Dictionary) -> Dictionary:
	var p := FinalProject.state()
	var shop := workshop(rm, grid)
	var lines: Array[String] = [shop["text"]]
	var blocked: bool = shop["blocked"]
	var problem := site_problem(grid)
	if problem != "":
		lines.append("⚠ Il Cantiere è fermo: %s." % problem)
		blocked = true
	elif p["stock"] == 0:
		lines.append("I Manutentori aspettano un blocco da montare.")
	else:
		lines.append("I Manutentori stanno montando un blocco: %d%%." % int(100.0 * p["mount"] / FinalProject.MOUNT_WORK))
	return { "text": "\n".join(lines), "blocked": blocked }


static func _core_now(rm: ResourceManager, grid: Dictionary) -> Dictionary:
	var p := FinalProject.state()
	match p["core"]:
		FinalProject.WON:
			var rate := FinalProject.study_rate()
			if rate <= 0:
				return { "text": "⚠ Nessun Laboratorio libero: sono fermi, o occupati con una ricerca.", "blocked": true }
			if GameState.resources["dati"] < FinalProject.study_cost(rate):
				return { "text": "⚠ Mancano Dati: lo studio ne chiede %d💾 all'ora." % FinalProject.study_cost(rate), "blocked": true }
			return { "text": "I Laboratori liberi studiano il nucleo: ancora %s." % _time((FinalProject.STUDY - p["study"]) / float(rate)), "blocked": false }
		FinalProject.STUDIED:
			var problem := site_problem(grid)
			if problem != "":
				return { "text": "⚠ Il nucleo è pronto, ma il Cantiere è fermo: %s." % problem, "blocked": true }
			var mount := roundi(rm.mount_rate())
			return { "text": "I Manutentori montano il nucleo: ancora %s." % _time((FinalProject.CORE_WORK - p["mount"]) / float(maxi(mount, 1))), "blocked": false }
	return { "text": "Il Generale %s arriva col prossimo attacco. Battilo, e il nucleo è tuo." % FinalProject.general_name(), "blocked": false }


static func _charge_now(pm: PowerManager, grid: Dictionary) -> Dictionary:
	var p := FinalProject.state()
	var problem := site_problem(grid)
	var dawn := _time(GameState.cycles_to_dawn_or_dusk())
	if p["charging"]:
		if problem != "" and FinalProject.is_dark():
			return { "text": "Carica al %d%%, ferma per la notte: senza sole la corrente non basta. Riprende da sola all'alba, tra %s." % [
				int(100.0 * p["charge"] / FinalProject.CHARGE), dawn], "blocked": false }
		if problem != "":
			return { "text": "⚠ Carica ferma al %d%%: %s. %s" % [int(100.0 * p["charge"] / FinalProject.CHARGE), problem,
				"Gli serve una dorsale." if grid.get("why", {}).get(FinalProject.site().id, "") in ["linea", "staccata"] else "Riprende da sola appena si sistema."],
				"blocked": true }
		return { "text": "⚡ In carica: ancora %s." % _time(FinalProject.CHARGE - p["charge"]), "blocked": false }
	if problem != "":
		return { "text": "⚠ Il Cantiere è fermo: %s." % problem, "blocked": true }
	var need := FinalProject.needed_kw()
	var there := pm.spare_for(FinalProject.site().id, need)
	if there >= need - PowerNet.EPS:
		return { "text": "La corrente c'è: premi «⚡ Carica».%s" % (
			" Prima prepara le difese: appena si accende, gli alieni verranno a spegnerla." if p["raids"] < FinalProject.PHASES else ""), "blocked": false }
	if FinalProject.is_dark():
		return { "text": "Di notte senza sole la corrente non basta. Se premi «⚡ Carica» adesso, comincia da sola all'alba, tra %s." % dawn, "blocked": false }
	if pm.free_kw() < need - PowerNet.EPS:
		return { "text": "⚠ Per la carica servono altri %d kW, e adesso ne avanzano %d: potenzia un Generatore, costruiscine un altro o spegni qualche stanza." % [
			need, pm.free_kw()], "blocked": true }
	return { "text": "⚠ I kW ci sono, ma al Cantiere ne arrivano solo %d in più su %d: gli serve una dorsale." % [there, need], "blocked": true }


## Cicli di gioco in parole: «3 min e 20 s».
static func _time(cycles: float) -> String:
	var seconds := int(ceilf(cycles) * ResourceManager.BASE_PRODUCTION_INTERVAL)
	return "%d s" % seconds if seconds < 60 else "%d min%s" % [seconds / 60, " e %02d s" % (seconds % 60) if seconds % 60 > 0 else ""]
