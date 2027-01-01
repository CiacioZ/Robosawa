# advisor_manager.gd - I consigli dell'assistente (2026-12-27)
# Finito il tutorial, quando nella base succede qualcosa per la prima volta (le Leghe
# finiscono, qualcuno è ferito, la rete è al limite…) spiega che cosa sta succedendo e che
# cosa si può fare. Ogni consiglio arriva una volta sola per partita, uno alla volta, e si
# possono spegnere. Non cambia niente nella base: legge e basta.
class_name AdvisorManager
extends Node

signal advice_ready(advice: Dictionary)

## Cicli tra un consiglio e il successivo (30 secondi)
const PAUSE := 6
## Un consiglio non chiuso si toglie da solo dopo questi cicli (un minuto)
const EXPIRES := 12
## Quanto costa una persona in più, al minuto: sotto questo margine non si consiglia di assumere
const PER_PERSON := StaffData.SALARY_PER_CYCLE * ManualPages.PER_MINUTE

var resources: ResourceManager
var staff_manager: StaffManager
var grid := {}
var current := {}
var _wait := PAUSE
var _age := 0


## Tutti i consigli, in ordine di urgenza: { id, title, text, page, when }.
func _advice() -> Array:
	var res: Dictionary = GameState.resources
	return [
		{ "id": "senza_energia", "title": "L'Energia sta finendo", "page": "energia",
			"when": func(): return resources.per_minute("energia") < 0.0 and res["energia"] < -2.0 * resources.per_minute("energia"),
			"text": "Le stanze consumano più di quanto i Generatori producono: tra poco resti al buio. Costruisci o potenzia un Generatore, oppure spegni una stanza che non serve." },
		{ "id": "senza_fondi", "title": "Tra poco non paghi gli stipendi", "page": "fondi",
			"when": func(): return resources.per_minute("fondi") < 0.0 and res["fondi"] < -2.0 * resources.per_minute("fondi"),
			"text": "Senza stipendio la Sanità Mentale crolla, e a zero l'equipaggio si ammutina: è la fine della partita. Vendi subito quello che avanza in «⚡ Rete e mercato»: Leghe, Energia o Dati. Poi non assumere finché le entrate non risalgono." },
		{ "id": "rete_piena", "title": "La rete è al limite", "page": "rete",
			"when": func(): return grid.get("load", 0.0) > grid.get("capacity", 0.0) and grid.get("capacity", 0.0) > 0.0,
			"text": "Le stanze chiedono più kW di quanti ne portano i Generatori, e qualcuna va in blackout. Serve un altro Generatore." },
		{ "id": "linea_piena", "title": "Una linea non regge", "page": "impianto",
			"when": func(): return "linea" in grid.get("why", {}).values(),
			"text": "I Generatori avrebbero kW da dare, ma la canalina ne porta %d e non di più. Aprila con E: è quella rossa. Tiraci sopra una dorsale, che ne regge %d, oppure dai alla stanza al buio una linea sua con «🔌 Seconda linea»." % [Wiring.KW[Wiring.CANALINA], Wiring.KW[Wiring.DORSALE]] },
		{ "id": "stanza_isolata", "title": "Una stanza non è collegata", "page": "impianto",
			"when": func(): return "staccata" in grid.get("why", {}).values(),
			"text": "Sulla mappa ha il segno ❌: nessuna canalina la unisce a un Generatore, quindi resta al buio e non lavora. Selezionala e premi «🔌 Collega», oppure apri l'impianto con E e tira tu la linea." },
		{ "id": "stanza_rovinata", "title": "Una stanza si è rovinata", "page": "rete",
			"when": func(): return not _damaged_room().is_empty(),
			"text": "%s ha perso HP (%s). Se arrivano a zero va distrutta. I Manutentori che non hanno altro da riparare la sistemano da soli, ma piano: per fare prima selezionala e con «Assegna» mandacene uno." % _damaged_room().get("text", ["", ""]) },
		{ "id": "tratto_crollato", "title": "Un corridoio è crollato", "page": "corridoi",
			"when": func(): return GameState.base_graph.passages.values().any(func(p): return p["hp"] <= 0),
			"text": "Lì non passa più nessuno, e le canaline che ci correvano sono tranciate. Lo riapre un Manutentore che non ha altro da riparare, da qualunque stanza: ci mette un po'. Con un secondo percorso, la prossima volta l'ala resta raggiungibile." },
		{ "id": "pozzo_crollato", "title": "Un pozzo di lancio è crollato", "page": "hangar",
			"when": func(): return GameState.base_graph.nodes.values().any(func(r): return LaunchBays.is_hangar(r) and LaunchBays.is_broken(r)),
			"text": "Da quell'hangar non si parte: se è di una navicella il Robot si forma senza, e colpisce meno. Lo sgombera un Manutentore che non ha altro da riparare. Un hangar in più, di riserva, salva la partenza: chi ha il suo fuori uso va lì." },
		{ "id": "senza_hangar", "title": "Un Pilota non ha l'hangar", "page": "hangar",
			"when": func(): return LaunchBays.required and GameState.robot != null and LaunchBays.ship_hangars().size() < GameState.robot.get_required_pilots(),
			"text": "Ogni navicella parte dal suo hangar, e chi non ce l'ha resta a terra. Costruiscine un altro: è piccolo e costa poco, ma il pozzo di lancio deve poter salire fino in superficie." },
		{ "id": "difese", "title": "La base è indifesa", "page": "difese",
			"when": func(): return GameState.raid_in <= 2 and FightPlan.fights_fought() >= 2 and not RaidManager.is_active() and _defenceless(),
			"text": "Prima o poi una trivella aliena bucherà una parete della base, per sabotare o per rubare. Costruisci una Guardiola e assumi un paio di Addetti Sicurezza: faranno la ronda nei corridoi e accorreranno da soli. Una 🎯 torretta in un corridoio illuminato aiuta parecchio." },
		{ "id": "cantiere", "title": "Costruisci il Cantiere", "page": "progetto",
			"when": func(): return StoryManager.act() == 3 and FinalProject.site() == null,
			"text": "%s, e la macchina non è ancora cominciata. Il Cantiere è il primo dell'elenco in «🏗 Costruisci»: occupa %d caselle su %d piani. Se non c'è un posto così, demolisci una stanza che serve meno." % [
				ProjectText.gate(), RoomData.width_of(FinalProject.SITE_TYPE), RoomData.height_of(FinalProject.SITE_TYPE)] },
		{ "id": "cantiere_fermo", "title": "Al Cantiere servono Manutentori", "page": "progetto",
			"when": func(): return StoryManager.act() == 3 and FinalProject.phase() < 3 and FinalProject.site() != null and StaffRules.posted_count(FinalProject.site()) < 2,
			"text": "Montano loro i blocchi. Mettine due: si danno il cambio, e il lavoro non si ferma nemmeno di notte. Scegli i più bravi in Riparazione, fanno prima." },
		{ "id": "blocchi", "title": "I blocchi li fa l'Officina", "page": "progetto",
			"when": func(): return StoryManager.act() == 3 and FinalProject.phase() == 1 and FinalProject.site() != null and _weak_workshop(),
			"text": "Con un'Officina piccola, o un Tecnico solo, ci vuole parecchio. Potenziala e aggiungi un Tecnico: farà prima i blocchi, e anche le riparazioni del Robot. Di solito il Robot ha la precedenza: se ha solo qualche ammaccatura, nel riquadro del Cantiere puoi far passare avanti i blocchi." },
		{ "id": "nucleo_fermo", "title": "Il nucleo aspetta un Laboratorio", "page": "progetto",
			"when": func(): return FinalProject.state()["core"] == FinalProject.WON and ResearchManager.free_labs().is_empty(),
			"text": "I tuoi Laboratori sono tutti fermi, o occupati con una ricerca. Il primo che si libera comincia a studiare il nucleo; con un Laboratorio in più fai prima." },
		{ "id": "corrente_carica", "title": "Prepara la corrente", "page": "progetto",
			"when": func(): return StoryManager.act() == 3 and FinalProject.phase() == 2 and FinalProject.state()["core"] != FinalProject.SOUGHT \
				and not FinalProject.is_dark() and grid.get("capacity", 0.0) - grid.get("load", 0.0) < FinalProject.extra_kw(),
			"text": "Tra poco la macchina andrà caricata: per %d minuti il Cantiere vorrà altri %d kW, e adesso non ti avanzano. Potenzia un Generatore, o costruiscine un altro, mentre i Laboratori studiano il nucleo." % [
				roundi(FinalProject.CHARGE / ManualPages.PER_MINUTE), FinalProject.extra_kw()] },
		{ "id": "cantiere_isolato", "title": "Al Cantiere non si arriva a piedi", "page": "corridoi",
			"when": func(): return StoryManager.act() == 3 and not FinalProject.is_ready() and FinalProject.is_cut_off(),
			"text": "Nessun corridoio e nessuna scala lo uniscono al resto della base. Gli alieni verranno a fermare la macchina, e gli Addetti Sicurezza non potrebbero raggiungerla. Collegalo da «🏗 Costruisci», meglio con un corridoio: lì ci stanno anche una torretta e una porta blindata." },
		{ "id": "assedio", "title": "Preparati all'assedio", "page": "progetto",
			"when": func(): return StoryManager.act() == 3 and FinalProject.phase() == FinalProject.PHASES and FinalProject.state()["raids"] < FinalProject.PHASES \
				and FinalProject.state()["charge"] == 0,
			"text": "Appena la macchina si accende gli alieni vengono a spegnerla: due trivelle insieme, da due parti diverse. Prima di premere «⚡ Carica» controlla che sulla strada per il Cantiere ci siano una porta blindata e una torretta accesa, e che gli Addetti Sicurezza stiano bene." },
		{ "id": "cantiere_rovinato", "title": "Il Cantiere è rovinato", "page": "assalto",
			"when": func(): return StoryManager.act() == 3 and FinalProject.is_ready() and FinalAssault.power() < 0.95,
			"text": "All'assalto la macchina sparerà dalla base, e i suoi colpi valgono quanto il Cantiere è intatto: adesso il %d%%. Prima di partire selezionalo e mandaci un Manutentore con «Assegna»." % roundi(FinalAssault.power() * 100.0) },
		{ "id": "navi", "title": "Le regioni possono aiutarti", "page": "assalto",
			"when": func(): return StoryManager.act() == 3 and FinalProject.phases_done() >= 2 and FinalAssault.ships().size() * 4 < GameState.regions.size() * 3,
			"text": "All'assalto finale ogni regione con il Panico sotto %d manderà una nave: adesso ne partirebbero %d su %d. Il Panico cala vincendo, e da solo di 1 al minuto: quando ne attaccano due, pensa anche a quale vuoi con te." % [
				AssaultData.SHIP_PANIC, FinalAssault.ships().size(), GameState.regions.size()] },
		{ "id": "fortezza_piena", "title": "La Fortezza si riempie in fretta", "page": "luogo",
			"when": func(): return LaunchBays.counted_rooms() >= GameData.max_rooms(GameState.base_type) * 0.6 and GameData.max_rooms(GameState.base_type) != -1 and FinalProject.site() == null,
			"text": "Sei già a %d stanze su %d. Tieni un posto per un altro Generatore, perché l'Energia è la prima cosa che manca, e uno largo %d caselle e alto %d piani per il Cantiere, che servirà nell'Atto III. Se ti manca lo spazio, una stanza si può sempre demolire." % [
				LaunchBays.counted_rooms(), GameData.max_rooms(GameState.base_type), RoomData.width_of(FinalProject.SITE_TYPE), RoomData.height_of(FinalProject.SITE_TYPE)] },
		{ "id": "cantiere_posto", "title": "Pensa già al Cantiere", "page": "progetto",
			"when": func(): return StoryManager.act() == 2 and GameState.story["act2_combats"] >= 2 and FinalProject.site() == null,
			"text": "Dopo il duello dovrai costruire il Cantiere, dove nasce la macchina che chiude la guerra. È grande, %d caselle su %d piani, e per caricare la macchina vorrà %d kW: tienigli libero un posto, meglio se vicino ai Generatori." % [
				RoomData.width_of(FinalProject.SITE_TYPE), RoomData.height_of(FinalProject.SITE_TYPE), FinalProject.CHARGE_KW] },
		{ "id": "arma_adatta", "title": "Hai l'arma giusta, ma non è montata", "page": "armeria",
			"when": func(): return not WorldManager.is_alarm() and _forgotten_weapon() != "",
			"text": "Il Radar ha riconosciuto il prossimo mostro, e %s è fatta apposta contro la sua famiglia. Montala dal pannello «🤖 Robot» prima che suoni l'allarme: dopo, ogni cambio ritarda la partenza." % (
				DuelData.NAMES[_forgotten_weapon()] if _forgotten_weapon() != "" else "") },
		{ "id": "leghe_finite", "title": "Poche Leghe, molti Fondi", "page": "leghe",
			"when": func(): return res["leghe"] < 40 and res["fondi"] >= 120,
			"text": "Puoi comprare Leghe in «⚡ Rete e mercato»: %d 💰 l'una. A lungo andare conviene potenziare la Fonderia o metterci un secondo Manutentore." % BaseManager.MARKET_RATE },
		{ "id": "senza_fonderia", "title": "Nessuno produce Leghe", "page": "leghe",
			"when": func(): return res["leghe"] < 150 and not _has(RoomData.RoomType.FONDERIA),
			"text": "Le Leghe che hai sono quelle di partenza, e quando finiscono non costruisci più. Costruisci una Fonderia e assegnale un Manutentore." },
		{ "id": "fondi_in_calo", "title": "Gli stipendi superano le entrate", "page": "fondi",
			"when": func(): return resources.per_minute("fondi") < 0.0,
			"text": "Paghi più di quanto le regioni ti danno. Tieni basso il Panico, vinci scontri per far crescere la fiducia, o vendi al mercato quello che avanza. Prima di assumere ancora, guarda i Fondi." },
		{ "id": "stanze_ferme", "title": "C'è una stanza ferma", "page": "personale",
			"when": func(): return not StaffRules.unstaffed_rooms().is_empty(),
			"text": "Una stanza di lavoro senza addetto occupa corrente e non produce. Cliccala per vedere chi le serve." },
		{ "id": "robot_danneggiato", "title": "Il Robot è danneggiato", "page": "robot",
			"when": func(): return GameState.robot != null and GameState.robot.integrity() < 0.8 and not _has(RoomData.RoomType.OFFICINA),
			"text": "Da solo non guarisce. Costruisci un'Officina e mettici un Tecnico Hangar: lo ripara tra uno scontro e l'altro, usando Leghe." },
		{ "id": "officina_lenta", "title": "Il Robot non farà in tempo", "page": "officina",
			"when": func(): return _has(RoomData.RoomType.OFFICINA) and not WorldManager.is_alarm() and not resources.robot_away and resources.repaired_by_next_attack() < 0.8,
			"text": "Con l'Officina di adesso, al prossimo attacco sarà circa al %d%%. %s%s" % [
				int(resources.repaired_by_next_attack() * 100), "Un secondo Tecnico Hangar farebbe l'altro turno: adesso per metà giornata non ci lavora nessuno." if _one_shift_workshop() else
				"Con altri Tecnici si fa prima: quelli dello stesso turno riparano un elemento diverso ciascuno." if _workshop_has_room() else
				"L'Officina sta già facendo tutto il possibile.",
				" Un Magazzino di ricambi aiuterebbe: si montano appena il Robot torna." if SpareParts.room() == null else ""] },
		{ "id": "pilota_ferito", "title": "Un Pilota è ferito", "page": "personale",
			"when": func(): return GameState.staff.any(func(s): return s.assigned_to_robot and s.salute < ShiftManager.CURE_AT) and not _has(RoomData.RoomType.INFERMERIA),
			"text": "Sotto %d di Salute un Pilota non può combattere. Un'Infermeria con un Medico lo rimette in piedi, e ci va da solo." % StaffData.INJURED_HEALTH },
		{ "id": "stress", "title": "L'equipaggio è sotto pressione", "page": "personale",
			"when": func(): return GameState.staff.any(func(s): return s.stress >= ShiftManager.RELAX_AT) and not Schedule.has_room_for(Schedule.PLAY),
			"text": "Chi è stressato rende meno e litiga di più. Costruisci un Bar o un'altra stanza ricreativa: ci andranno da soli nelle ore di ricreazione." },
		{ "id": "senza_mensa", "title": "Siete in tanti: serve una Mensa", "page": "mensa",
			"when": func(): return Canteen.is_needed() and Canteen.rooms().is_empty() and Schedule.enforced,
			"text": "Finito il turno si mangia, e senza Mensa ognuno lo fa da solo in camera: in pochi non pesava, adesso a tutti sale lo Stress. Costruiscila da «🏗 Costruisci»: %d⚙️ e %d💰, e va collegata alla corrente." % [
				RoomData.BASE_COSTS[RoomData.RoomType.MENSA], RoomData.FUNDS_COSTS[RoomData.RoomType.MENSA]] },
		{ "id": "mensa_piccola", "title": "In Mensa non c'è posto per tutti", "page": "mensa",
			"when": func(): return Canteen.is_needed() and Canteen.seats() > 0 and Canteen.left_out() > 0,
			"text": "Nell'ora di punta %s in camera, dove lo Stress sale. Potenzia la Mensa, sono %d posti in più a livello, oppure sposta qualcuno nell'altro turno: mangerà a un'altra ora." % [
				"una persona resta senza posto e mangia" if Canteen.left_out() == 1 else "%d persone restano senza posto e mangiano" % Canteen.left_out(), Canteen.SEATS_PER_LEVEL] },
		{ "id": "di_notte", "title": "Una stanza si è fermata per la notte" if not GameState.is_daytime() else "Una stanza è ferma fino a stasera", "page": "orari",
			"when": func(): return _idle_room() != null and res["fondi"] >= 60 and resources.per_minute("fondi") > PER_PERSON,
			"text": "%s ha un addetto solo, e quando dorme la stanza si ferma. Assumine un secondo e mandalo lì: prende da solo l'altro turno, e la stanza lavora tutto il giorno. Clicca l'orologio in alto per vedere chi copre che cosa." % (
				StaffRules.room_name(_idle_room().type) if _idle_room() != null else "") },
		{ "id": "sfinito", "title": "Qualcuno non si regge in piedi", "page": "orari",
			"when": func(): return GameState.staff.any(func(s): return s.stanchezza >= 85),
			"text": "Dorme troppo poco, o lavora troppo: a %d di Stanchezza va a letto anche se è di turno. Clicca l'orologio in alto e dagli più ore di sonno; se gli Alloggi sono al buio, riaccendili." % ShiftManager.EXHAUSTED },
		{ "id": "addestramento", "title": "Le abilità si possono migliorare", "page": "orari",
			"when": func(): return FightPlan.fights_fought() >= 3 and res["fondi"] >= 100 and res["leghe"] >= 80 and not _has(RoomData.RoomType.ADDESTRAMENTO),
			"text": "Costruisci la stanza Addestramento: Piloti, tecnici e guardie ci andranno qualche ora al giorno e diventeranno più bravi. Un Pilota migliore fa più danni, un Manutentore migliore fa rendere di più la sua stanza." },
		{ "id": "armeria", "title": "Armi fatte su misura", "page": "armeria",
			"when": func(): return FightPlan.fights_fought() >= 3 and res["fondi"] >= 60 and res["leghe"] >= 80 and Armory.room() == null,
			"text": "Presto arriveranno mostri che si combattono in un altro modo, per esempio in aria. Costruisci un'Armeria e mettici un Tecnico Hangar: farà per il Robot altre quattro armi, ognuna contro certi mostri. Quali montare lo decidi tu." },
		{ "id": "armeria_ferma", "title": "L'Armeria non sta costruendo niente", "page": "armeria",
			"when": func(): return Armory.room() != null and Armory.state()["making"] == "" and not Armory.to_build().is_empty() \
				and Armory.to_build().any(func(id): return Armory.plan_error(id) == ""),
			"text": "Le armi le scegli tu: seleziona l'Armeria e premi il costo accanto a quella che vuoi. L'Arpione è la più economica, e tira giù i mostri che volano." },
		{ "id": "magazzino", "title": "Leghe che avanzano", "page": "officina",
			"when": func(): return FightPlan.fights_fought() >= 4 and res["leghe"] >= 130 and res["fondi"] >= 40 and _has(RoomData.RoomType.OFFICINA) and SpareParts.room() == null,
			"text": "Con un Magazzino diventano ricambi: li prepara l'Officina quando non ha altro da fare. Se il Robot torna rotto si montano subito, e con uno rimetti a posto una stanza all'istante, anche ad allarme suonato. Costruiscilo in fondo alla base: i ladri vanno lì per primi." },
		{ "id": "cella", "title": "Un intruso vale di più da vivo", "page": "cella",
			"when": func(): return GameState.stats.get("raids", 0) >= 2 and res["fondi"] >= 60 and res["leghe"] >= 90 and Prison.room() == null \
				and GameState.staff.any(func(s): return s.role == StaffData.Role.ADDETTO_SICUREZZA),
			"text": "Con una Cella le guardie possono prendere vivo l'ultimo intruso che resta. Poi decidi tu: l'ONU lo paga in Fondi, oppure un Tecnico di Laboratorio lo studia e il Robot impara a colpire meglio una famiglia di mostri." },
		{ "id": "prigioniero", "title": "Che cosa ne facciamo?", "page": "cella",
			"when": func(): return Prison.is_held() and not Prison.is_studying() and (not Prison.to_study().is_empty() or not Prison.held().all(Prison.is_known)),
			"text": "Nella Cella c'è un prigioniero. Cliccala: puoi consegnarlo all'ONU, o farlo studiare. Finché è lì, la prossima squadra viene a liberarlo; e se la Cella resta senza corrente, si apre." },
		{ "id": "diretta", "title": "Il mondo vuole vedere il Robot", "page": "diretta",
			"when": func(): return LaunchBays.required and FightPlan.fights_fought() >= 5 and res["fondi"] >= 80 and res["leghe"] >= 90 and LiveShow.room() == null,
			"text": "Con una Sala Trasmissioni gli scontri vanno in diretta TV: se vinci, più piacciono al pubblico più Fondi incassi, e il Panico cala dappertutto. Se perdi, però, lo vedono tutti. Vuole una colonna libera fino in superficie, per l'antenna." },
		{ "id": "in_onda", "title": "Lo scontro si può mandare in TV", "page": "diretta",
			"when": func(): return WorldManager.is_alarm() and LiveShow.error() == "" and GameState.stats.get("shows", 0) == 0 and not LiveShow.is_chosen(),
			"text": "La Sala Trasmissioni è pronta. Nel pannello «🤖 Robot», sotto il pulsante per partire, metti la spunta a «📡 Manda in diretta TV lo scontro». Lo decidi a ogni allarme: conviene se il Robot è in forma." },
		{ "id": "supporto", "title": "Un aiuto contro il Boss", "page": "supporto",
			"when": func(): return LaunchBays.required and FightPlan.fights_fought() >= 4 and res["fondi"] >= 140 and res["leghe"] >= 90 and SupportShip.hangar() == null,
			"text": "Con un Hangar Supporto e un Pilota in più hai la navicella di supporto: contro il Boss porta al Robot refrigerante, piastre e munizioni, preparati in Officina.%s Serve una colonna libera fino in superficie, per il pozzo: se non c'è, tocca spostare una stanza." % (
				" E lancia braccia e gambe da vicino, anche quando l'attacco è lontano dalla base." if SupportShip.is_modular() else "") },
		{ "id": "supporto_pilota", "title": "La navicella di supporto è ferma", "page": "supporto",
			"when": func(): return SupportShip.hangar() != null and SupportShip.pilot() == null,
			"text": "Ha l'hangar ma nessuno che la guidi. Assumi un Pilota in più, poi affidagliela dal pannello «🤖 Robot»: non deve essere uno di quelli del Robot." },
		{ "id": "dati_fermi", "title": "Hai Dati da spendere", "page": "dati",
			"when": func(): return res["dati"] >= 80 and GameState.techs.is_empty() and GameState.research.is_empty(),
			"text": "Apri 🔬 Ricerca e avvia una tecnologia: resta per tutta la partita. Il Laboratorio che ci lavora intanto non produce Dati." },
		{ "id": "robot_indietro", "title": "I nemici crescono", "page": "robot",
			"when": func(): return GameState.robot != null and FightPlan.fights_fought() >= 2 and mini(GameState.robot.attacco, GameState.robot.difesa) < EnemyManager.current_level(),
			"text": "I prossimi mostri sono più forti del tuo Robot. Potenziane Attacco e Difesa nel pannello «🤖 Robot», e tieni gli hangar al passo." },
		{ "id": "panico", "title": "Una regione è nel panico", "page": "allarmi",
			"when": func(): return GameState.regions.values().any(func(r): return r["panic"] >= 50),
			"text": "Più Panico vuol dire meno Fondi, e a %d la regione ti abbandona. Le vittorie lì lo fanno scendere: guarda la 🌍 Mappa." % WorldManager.WITHDRAW_PANIC },
		{ "id": "armonia", "title": "Aria pesante nella base", "page": "morale",
			"when": func(): return GameState.armonia < 25,
			"text": "Con l'Armonia così bassa le stanze producono il 20% in meno. Risolvi i diverbi e separa chi non si sopporta; una Sala Giochi aiuta." },
	]


## L'arma fatta per il prossimo mostro, se il Radar lo riconosce e quell'arma è rimasta in magazzino.
func _forgotten_weapon() -> String:
	if EnemyManager.radar_level() < EnemyManager.RADAR_FAMILY:
		return ""
	var id := Armory.made_for(GameState.next_enemy.get("family", ""))
	return id if id in Armory.spare() else ""


## Una stanza che produce, ma non adesso perché il suo addetto è fuori turno (null se non ce n'è).
func _idle_room() -> RoomData:
	for room: RoomData in GameState.base_graph.nodes.values():
		if StaffRules.is_idle(room) and room.powered and StaffRules.posted_count(room) == 1:
			return room
	return null


func _workshop_has_room() -> bool:
	return GameState.base_graph.nodes.values().any(func(r): return r.type == RoomData.RoomType.OFFICINA and StaffRules.posted_count(r) < StaffRules.MAX_WORKERS)


## Un'Officina dove si lavora in un turno solo.
func _one_shift_workshop() -> bool:
	var shops: Array = GameState.base_graph.nodes.values().filter(func(r): return r.type == RoomData.RoomType.OFFICINA)
	return shops.all(func(r): return StaffRules.posted_count(r) < 2)


## Un'Officina sola di livello 1, o con meno di due Tecnici.
func _weak_workshop() -> bool:
	var shops: Array = GameState.base_graph.nodes.values().filter(func(r): return r.type == RoomData.RoomType.OFFICINA)
	return shops.size() == 1 and (shops[0].level < 2 or StaffRules.posted_count(shops[0]) < 2)


## Né Addetti Sicurezza in servizio né torrette.
func _defenceless() -> bool:
	return RaidManager.ready_guards().is_empty() and not GameState.base_graph.defenses.values().any(func(d): return d["kind"] == Defenses.TURRET)


func _has(type: RoomData.RoomType) -> bool:
	return GameState.base_graph != null and GameState.base_graph.nodes.values().any(func(r): return r.type == type)


## La stanza messa peggio, se sa perché: { text: [nome, cause] }; vuoto se sono tutte a posto.
func _damaged_room() -> Dictionary:
	var worst: RoomData = null
	for room: RoomData in GameState.base_graph.nodes.values():
		if room.hp < room.max_hp and not room.damage_by.is_empty() and (worst == null or room.hp < worst.hp):
			worst = room
	return {} if worst == null else { "text": [StaffRules.room_name(worst.type), worst.damage_text()] }


## Vero se una stanza accesa non riceve corrente da nessun Generatore.
static func someone_unplugged() -> bool:
	var graph: BaseGraph = GameState.base_graph
	if graph == null or not graph.nodes.values().any(func(r): return r.type == RoomData.RoomType.GENERATORE):
		return false
	var network := graph.get_energy_network()
	return graph.nodes.keys().any(func(id): return graph.nodes[id].is_active and graph.nodes[id].get_load_kw() > 0.0 and id not in network)


## Vero se nessuna linea unisce due Generatori: ognuno alimenta solo le sue stanze.
static func generators_apart() -> bool:
	var net := GameState.base_graph.power_net()
	var generators := net.generators()
	return generators.size() > 1 and not generators.any(func(n): return n != generators[0] and net.reach([generators[0]]).has(n))


func enabled() -> bool:
	return UiSettings.advice and GameState.tutorial_completed


## Da chiamare a ogni ciclo: forse c'è qualcosa di nuovo da spiegare.
func on_cycle() -> void:
	if not enabled() or GameState.base_graph == null or GameState.base_graph.nodes.is_empty():
		return
	if not current.is_empty():
		_age += 1
		if _age >= EXPIRES:
			dismiss()
		return
	if _wait > 0:
		_wait -= 1
		return
	for advice in _advice():
		if advice["id"] not in GameState.advice_seen and advice["when"].call():
			current = advice
			_age = 0
			GameState.advice_seen.append(advice["id"])
			advice_ready.emit(advice)
			return


## Il giocatore ha letto (o il tempo è passato).
func dismiss() -> void:
	current = {}
	_wait = PAUSE
	advice_ready.emit({})
