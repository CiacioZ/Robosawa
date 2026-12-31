# story_data.gd - Atti, Rivale, Progetti Finali e finali (GDD §6.4, §8)
# Parametri e testi della trama, separati dalla logica (StoryManager) per poterli
# ritoccare: durata degli atti, costi del Progetto Finale, testi delle scene.
class_name StoryData
extends RefCounted

## Pochi scontri che contano (2026-12-26: erano circa 45 a partita, uno ogni 3 minuti):
## uno ogni 5 minuti, e ognuno vale FIGHT_WEIGHT dei vecchi per livello dei nemici,
## ricompense, rottami ed esperienza dei Piloti.
const FIGHT_WEIGHT := 2
# Durata (partita di circa 2 ore e mezza con un attacco ogni 5 minuti)
const ACT1_VICTORIES := 7         # vittorie per passare all'Atto II
const ACT2_COMBATS := 8           # scontri dell'Atto II prima del duello col Rivale (11 fino al 2026-12-29)
const ACT3_ATTACKS := 9           # al nono attacco il varco si apre (15 fino al 2026-12-29: non pesavano)
## Forza dei nemici per atto (HP e attacco): gli invasori mandano truppe migliori man
## mano che la guerra avanza (bilanciamento 2026-11-07: vittorie 90% → 85% → 75%)
const ACT_STRENGTH := { 1: 1.0, 2: 1.1, 3: 1.12 }

## Il Rivale e il suo Robot nero hanno un nome diverso a ogni partita (NameMaker.rival); questi
## restano nelle partite salvate prima del 2026-12-30. Nei testi ci sono dei segnaposto: {rivale},
## {robot_nero}, {il_progetto}… e [un modo|un altro] secondo se il Rivale è un uomo o una donna
## (StoryManager.tell).
const OLD_NAMES := { "rival_name": "Dr. Viktor Raske", "rival_surname": "Raske", "rival_woman": false, "black_robot": "Kurogane" }

# Atto II: il Rivale
const RIVAL_CHANCE := 0.4         # il Black Robot si presenta a un allarme
const GLORY_LET := 15             # Gloria se lo lasci fare
const GLORY_RACE_WIN := -10
const GLORY_RACE_LOSS := 10
const GLORY_DUEL_LOSS := 20
const GLORY_FUNDING := 0.7        # finanziamento con la Gloria del Rivale a 100
const RACE_STRENGTH := 1.2        # nemici più forti quando si gareggia col Black Robot
const RACE_BONUS := 2             # bonus della regione se si vince la gara
const DUEL_HP := 1.5              # il Robot nero rispetto a un Boss normale
const DUEL_ATTACK := 1.3
const ARREST_PANIC := -10         # Panico in tutte le regioni dopo l'arresto
const BETRAYAL_STRENGTH := 1.1    # 1.25 fino al 2026-12-30: l'assalto era più corto

# Atto III: che cosa cambia secondo la sorte del rivale (2026-12-30)
const ARREST_FUNDING := 1.25      # arrestato: le nazioni si fidano e pagano di più…
const SOLDIERS := 3               # …e mandano soldati quando la base è assediata
const ALLY_DAMAGE := 1.25         # reclutato: il suo Robot al fianco del nostro
const ALLY_SAVES := 0.8           # quante volte salva da solo la città che gli si affida
const ALLY_PANIC := -10           # Panico in quella città, se la salva
const ALLY_SIEGE := 0.5           # nell'assedio: quanta parte di una delle due squadre ferma da fuori
const RISK_START := 40            # rischio, su 100, che tradisca all'assalto finale
const RISK_PER_CITY := 12         # di quanto cala per ogni città che gli si affida
## Due città attaccate insieme: più spesso che negli altri atti (WorldManager.DILEMMA_CHANCE)
const ACT3_DILEMMA := 0.5

# Atto III: il Generale col nucleo e l'assalto (la macchina si costruisce in FinalProject)
const GENERAL_HP := 1.3           # il Generale rispetto a un Boss normale
const GENERAL_ATTACK := 1.15
const FINAL_LEVEL_BONUS := 1
const MISSING_STAGE_STRENGTH := 0.1
const FINAL_FAIL_PANIC := 15      # Panico in tutte le regioni per un assalto respinto
const FINAL_RETRY_CYCLES := 36    # cicli (3 minuti) prima di poter ritentare l'assalto

const PROJECTS := {
	GameData.EnergyType.NUCLEARE: "Testata planetaria",
	GameData.EnergyType.PSICOTRONICA: "Amplificatore di coscienza",
	GameData.EnergyType.XENOBIOLOGIA: "Ponte simbiotico",
	GameData.EnergyType.FOTONICA: "Specchio orbitale",
	GameData.EnergyType.QUANTISTICA: "Portale dimensionale",
	GameData.EnergyType.MAGNETICA: "Generatore di scudo planetario",
}
## Gli articoli per metterle in una frase: «la Testata…», «della Testata…»
const PROJECT_ARTICLES := {
	GameData.EnergyType.NUCLEARE: ["la ", "della "],
	GameData.EnergyType.PSICOTRONICA: ["l'", "dell'"],
	GameData.EnergyType.XENOBIOLOGIA: ["il ", "del "],
	GameData.EnergyType.FOTONICA: ["lo ", "dello "],
	GameData.EnergyType.QUANTISTICA: ["il ", "del "],
	GameData.EnergyType.MAGNETICA: ["il ", "del "],
}

const SCENES := {
	"intro": { "title": "Atto I — Sopravvivenza",
		"text": "I primi mostri sono emersi dall'oceano tre settimane fa. Gli eserciti non sono serviti a nulla.\n\nIl mondo ha affidato le sue ultime speranze a te, Professore, e a una base ancora vuota. Costruisci, recluta, e quando suonerà l'allarme… lancia il Robot." },
	"act2": { "title": "Atto II — Il Rivale",
		"text": "Le tue vittorie hanno fatto notizia. Troppa, per qualcuno.\n\n[Il|La] {rivale}, [tuo|tua] ex collega, si presenta in diretta mondiale accanto al suo Black Robot, {robot_nero}: «Il Dr. Genesis ha avuto fortuna. Ora ci penso io.»\n\nDa oggi, a ogni allarme, potresti trovar[lo|la] già sul posto." },
	"duel": { "title": "Il duello",
		"text": "[Il|La] {rivale} ha smesso di nascondersi: {robot_nero} è schierato davanti alla tua base.\n\n«Il mondo ha bisogno di un solo salvatore, Genesis. Dimostrami che sei tu.»\n\nAl prossimo allarme sarà lui il tuo avversario." },
	"duel_won": { "title": "{robot_nero} è a terra",
		"text": "Il Black Robot è fuori combattimento. [Il|La] {rivale} esce dalla cabina, ferit[o|a] ma sprezzante.\n\nAdesso decidi tu.\n\n• Arrestar[lo|la]: le nazioni si fidano di te. Meno Panico, più Fondi, e soldati quando la base ne avrà bisogno.\n\n• Reclutar[lo|la]: {robot_nero} combatte al tuo fianco e, se attaccano due città insieme, difende la seconda. Ma alla fine potrebbe tradirti: il rischio per ora è del {rischio}%, e cala ogni volta che [gli|le] affidi una città." },
	"machine_raid": { "title": "Sanno della macchina",
		"text": "Una trivella punta dritta verso la base, e stavolta non cercano né Leghe né Dati: vogliono fermare {il_progetto}.\n\nCi proveranno una volta per fase, al Cantiere o nel Laboratorio che studia il nucleo. Se ci arrivano perdi una parte del lavoro in corso; le fasi già finite sono al sicuro.\n\nSulla mappa vedi dove sbucheranno e che strada faranno: mettici porte blindate, torrette e Addetti Sicurezza." },
	"siege_soldiers": { "title": "Assedio",
		"text": "La macchina si è accesa, e dall'altra parte del varco l'hanno vista. Questa volta le trivelle sono due, da due parti diverse, e puntano tutte e due al Cantiere. Se ci arrivano, metà della carica va persa.\n\nLe nazioni mantengono la parola: {soldati} soldati scendono dall'hangar e presidiano il Cantiere." },
	"siege": { "title": "Assedio",
		"text": "La macchina si è accesa, e dall'altra parte del varco l'hanno vista. Questa volta le trivelle sono due, da due parti diverse, e puntano tutte e due al Cantiere. Se ci arrivano, metà della carica va persa.\n\n{robot_nero} nei corridoi non ci passa, ma scava anche lui: piomba su una delle due trivelle prima che arrivi, e di quella squadra ne entrerà solo metà." },
	"act3": { "title": "Atto III — Apocalisse",
		"text": "I radar captano il segnale: il mondo alieno sta aprendo un varco. Tra %d attacchi ne uscirà l'Imperatore in persona.\n\nC'è un solo modo per fermarlo: costruire {il_progetto}. Ci vuole un posto adatto, un Cantiere: la stanza più grande che tu abbia mai scavato. Lo trovi in «🏗 Costruisci»." % ACT3_ATTACKS },
	"body_done": { "title": "Manca il motore",
		"text": "La macchina ha un corpo, ma è ancora un guscio vuoto: per accendersi le serve un nucleo che sulla Terra non esiste.\n\nI radar l'hanno trovato. Lo custodisce il Generale {generale}, un Colosso che da queste parti non si era mai visto. Verrà a cercarti col prossimo attacco: battilo, e il nucleo è tuo." },
	"core_won": { "title": "Il nucleo è nostro",
		"text": "{generale} è a terra, e nel suo petto il nucleo batte ancora.\n\nAdesso tocca ai Laboratori: quelli liberi da altre ricerche lo studieranno, un po' di Dati alla volta. Poi i Manutentori lo monteranno nella macchina." },
	"core_lost": { "title": "Il Generale si ritira",
		"text": "{generale} se ne va col nucleo, convinto di aver vinto. Tornerà col prossimo attacco.\n\nRipara il Robot, prepara i carichi e riprova: senza nucleo la macchina resta un guscio vuoto." },
	"engine_done": { "title": "Manca solo il pieno",
		"text": "Il nucleo è al suo posto e la macchina è completa, ma è spenta. Per caricarla servono {kw} kW per circa {minuti} minuti: quasi metà di quello che consuma tutta la base.\n\nPrima controlla che i Generatori ce la facciano e che al Cantiere arrivi una dorsale. E prepara le difese: appena si accende, dall'altra parte del varco la vedranno. Poi selezionalo e premi «⚡ Carica»." },
	"machine_ready": { "title": "La macchina è pronta",
		"text": "Le luci della base si abbassano per un istante, poi tornano: {il_progetto} non aspetta altro che un ordine.\n\nDa adesso l'assalto finale lo decidi tu, dal pannello «🤖 Robot»: prima di confermare vedrai con che cosa parti.\n\n• La macchina sparerà dalla base mentre combatti: più il Cantiere è intatto, più i suoi colpi sono forti.\n• Le regioni con poco Panico manderanno una nave a volare con te.\n• Ripara il Robot, fai riposare i Piloti e prepara i carichi.\n\nMa non aspettare troppo: il varco si apre tra {attacchi}." },
	"gate_open": { "title": "Il varco si è aperto",
		"text": "Il cielo sopra l'oceano si spalanca, e ne esce l'Imperatore in persona. Viene da te.\n\nPoteva essere un assalto in casa sua: adesso si combatte in casa nostra. Ma {il_progetto} può sparare, e aspetta solo un tuo ordine.\n\nHai {secondi} secondi per lanciare il Robot. Non ci sarà un'altra occasione." },
	"gate_open_alone": { "title": "Il varco si è aperto",
		"text": "Il cielo sopra l'oceano si spalanca, e ne esce l'Imperatore in persona. Viene da te.\n\nLa macchina non può sparare. Ci siete solo voi, e chi ha ancora il coraggio di volarvi accanto.\n\nHai {secondi} secondi per lanciare il Robot. Non ci sarà un'altra occasione." },
	"final_failed": { "title": "Assalto respinto",
		"text": "Il Robot rientra a pezzi: l'Imperatore ha retto. Il mondo ha visto la ritirata e il panico dilaga: se non lo calmi, la prossima volta arriveranno meno navi.\n\nLa macchina però è ancora carica. Ripara, rinforza, e tra {riprova} minuti potrai riprovare. Il tempo è quello che è: il varco si apre tra {attacchi}." },
	"betrayal": { "title": "Tradimento",
		"text": "Al momento dell'assalto [il|la] {rivale} spegne le comunicazioni. {robot_nero} si schiera con gli invasori: «Se non posso salvare il mondo, ne erediterò ciò che resta.»\n\nL'assalto sarà più duro del previsto." },
}

## La prima incursione (RaidManager): %d = secondi che mancano
const RAID := { "title": "Qualcosa si avvicina",
	"text": "I sensori impazziscono: una trivella aliena punta dritta verso la base. Tra %d secondi sbucherà una squadra, decisa a sabotare una stanza o a rubare quello che trova.\n\nSulla mappa vedi dove entreranno. Prima che arrivino puoi:\n• mandare degli Addetti Sicurezza: accorrono da soli da qualsiasi stanza, e quelli di una Guardiola si appostano già adesso;\n• costruire torrette e porte blindate nei corridoi, da «🏗 Costruisci».\n\nUna volta dentro i lavori si fermano, e le stanze che attraversano smettono di lavorare. Se rubano qualcosa, fermali prima che tornino alla trivella." }

const ENDINGS := {
	GameData.EnergyType.NUCLEARE: { "title": "Vittoria militare",
		"text": "L'Imperatore è a terra, e il Robot è già sulla via di casa quando un'altra testata attraversa il varco. Un lampo bianco, poi il silenzio: il mondo alieno non esiste più.\n\nLa Terra festeggia. Tu guardi il cielo, e ti chiedi quanto sia costata davvero questa vittoria." },
	GameData.EnergyType.PSICOTRONICA: { "title": "Vittoria diplomatica",
		"text": "Con l'Imperatore tace la sola voce che gli invasori abbiano mai obbedito. Nel silenzio, l'Amplificatore di coscienza apre un canale con la loro mente collettiva. Per la prima volta, ascoltano.\n\nIl varco si richiude. Non è una resa: è l'inizio di un dialogo tra due specie." },
	GameData.EnergyType.XENOBIOLOGIA: { "title": "Vittoria evolutiva",
		"text": "Caduto l'Imperatore, il Ponte simbiotico unisce la biologia aliena a quella terrestre. Gli invasori smettono di attaccare un mondo che ora riconoscono come parte di sé.\n\nNasce qualcosa di nuovo, che non è più né umano né alieno." },
	GameData.EnergyType.FOTONICA: { "title": "L'Alba",
		"text": "L'Imperatore è caduto. Lo Specchio orbitale si apre come un fiore d'argento e concentra la luce del Sole dentro il varco.\n\nIl mondo alieno, nato nell'ombra, non sopporta un sole artificiale. Si ritira. Sulla Terra, per la prima volta dopo mesi, è l'alba per tutti." },
	GameData.EnergyType.QUANTISTICA: { "title": "Fuga",
		"text": "L'Imperatore è caduto, ma il varco non si chiude. Allora il Portale dimensionale si accende un'ultima volta. La base, con tutto il suo equipaggio, scivola in un'altra realtà, portando con sé il varco e gli invasori.\n\nLa Terra è salva. Voi siete altrove, in un universo ancora tutto da esplorare." },
	GameData.EnergyType.MAGNETICA: { "title": "Scudo planetario",
		"text": "L'Imperatore è caduto. Il Generatore riattiva il campo magnetico terrestre e lo amplifica mille volte: le ultime navi aliene rimbalzano contro un muro invisibile.\n\nLa Terra è diventata una fortezza. Gli invasori, dopo anni di tentativi, si arrendono." },
}

## Vinto senza la macchina, col varco già aperto: non è finita, ma la Terra è salva
const ENDING_ALONE := { "title": "Vittoria di misura",
	"text": "L'Imperatore è a terra, davanti alla tua base, e il varco si richiude dietro di lui.\n\nLa macchina non è mai entrata in funzione: l'avete fermato voi, con un Robot e nient'altro. Dall'altra parte, però, adesso qualcuno sa chi siete." }

const GAME_OVERS := {
	"reattore": "DISTRUZIONE DEL REATTORE\nL'ultimo Generatore è crollato: senza energia la base si spegne per sempre.",
	"piloti": "NESSUN PILOTA\nTutti i piloti sono morti e non ci sono Fondi per reclutarne altri. Il Robot resterà nell'Hangar.",
	"invasione": "INVASIONE\nL'Imperatore è uscito dal varco, e nessuno l'ha fermato. La Terra cade.",
	"fondi": "TAGLIO FONDI TOTALE\nIl Panico ha convinto tutte le nazioni a ritirare i finanziamenti: la base chiude.",
	"ammutinamento": "AMMUTINAMENTO\nLa Sanità Mentale del personale è crollata: l'equipaggio ha preso il controllo della base.",
}
