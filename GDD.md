Ecco il **Game Design Document (GDD) Esteso e Tecnico** per **"Project: Super Robot Defense"**.
Questo documento aggrega ogni singola meccanica, sistema e sfumatura discussa finora, fungendo da "Bibbia di Sviluppo" per il team.

---

# GAME DESIGN DOCUMENT: "PROJECT S.R.D."
**Versione:** 1.0 (Master Plan)
**Genere:** Gestionale Hardcore / Simulazione Operativa / RPG Tattico
**Core Loop:** Costruzione Base -> Gestione Psico-Fisica Staff -> Combattimento (Console System) -> Ricerca Inversa -> Evoluzione.

---

## 1. FASE 0: GENESI E SETTAGGI (START GAME)

Il gioco non ha livelli standard. Ogni partita è una "Timeline" unica definita dalle scelte iniziali del giocatore (Il Dr. Genesis).

### 1.1 La Scelta della "Tesi" (Sorgente Energetica)
Questa scelta è irreversibile e modifica UI, economia, nemici e finale.

| Tesi (Archetipo) | Colore UI | Meccanica Produzione | Gestione Crisi (Base) | Bonus Robot | Nemesi Specifica |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Fisica Nucleare** | Verde/Giallo | Costante. Alta densità. Genera **Scorie**. | Smaltimento Scorie. Rischio Meltdown (Radiazioni). | **DPS/Tank**. Danno puro. "Autodistruzione". | "Divoratori": Assorbono energia e sono radioattivi. |
| **Psicotronica** | Viola/Neon | Variabile. Basata sul **Morale**. | Gestione "Follia". Stanze relax obbligatorie. | **Evasione/Critico**. Sincronia neurale. | "Spettri": Attaccano la mente, ignorano armature. |
| **Xeno-Biologia** | Rosso/Organico | Consumo. Richiede **Cibo/Biomassa**. | Il reattore va nutrito. Rischio Infestazione parassiti. | **Rigenerazione**. Riparazione organica (lenta ma gratis). | "Sciame": Insetti che depongono uova nella base. |
| **Fotonica Solare** | Ciano/Bianco | Ciclica. Giorno (200%) / Notte (0%). | Gestione **Batterie**. Blackout notturni se mal gestiti. | **Scudi**. Munizioni Laser infinite. | "Vampiri d'Ombra": Forti al buio, deboli alla luce. |
| **Quantistica** | Nero/Glitch | RNG. Imprevedibile. | **Anomalie**. Stanze cambiano posto, gravità invertita. | **Tempo/Teletrasporto**. Controllo del campo di battaglia; nella Sortita lo Sfasamento fa attraversare le navicelle a un colpo nemico su quattro; Salto temporale contro il Boss. | "Viaggiatori": Si teletrasportano saltando le difese. |
| **Magnetica** *(aggiunta il 2026-10-29)* | Rosso/Blu (i due poli) | **Polarità**. Generatori collegati di polo opposto (N–S) si rinforzano, dello stesso polo si respingono: conta la disposizione. | **Tempeste magnetiche** che invertono i poli. Interferenza del campo sulle stanze vicine ai Generatori (Laboratorio, Infermeria). | **Attrazione/Repulsione**. Devia i colpi nella Sortita, Aggancio magnetico sul Boss, Railgun come arma finale. Sinergia con il Modulare Magnetico. | "Ferrofagi": corrodono il metallo e si nutrono di Leghe. |

### 1.2 Il Bioma (Sede Operativa)
Influenza i costi di espansione e i pericoli ambientali.
1.  **Montagna:** Difesa alta. Costo scavo orizzontale basso / verticale alto.
2.  **Sottomarino:** Bonus raffreddamento (+Efficienza Energia). Malus corrosione (Costi riparazione base alti). Possibilità di allagamento.
3.  **Geo-Front (Sotterraneo):** Bilanciato. Rischio terremoti (danni strutturali random).
4.  **Stazione Spaziale:** Energia solare +20%. Malus: Se un muro si rompe, decompressione immediata (Morte staff nella stanza).
5.  **Fortezza Itinerante:** Griglia di costruzione fissa e piccola (Tetris gestionale; 14 × 6 caselle, al massimo 22 stanze più corridoi e scale). Bonus: Può spostarsi sulla World Map per evitare zone ad alto rischio.

---

## 2. SISTEMA GESTIONALE: LA BASE

La visuale è laterale (Sezione). La struttura è dominata dagli **hangar** e dai loro **pozzi di lancio**, che salgono fino in superficie.

*   **Un hangar per ogni navicella** (2 caselle, economico), più l'**Hangar Verticale** (3xAltezza) per il solo Robot che non si forma in volo, il Titano. *Titano:* due hangar, il suo e quello del Pilota. *Squadra:* da tre a cinque piccoli. *Modulare:* uno piccolo, da cui i Tecnici lanciano anche i pezzi.
*   **Navicella di supporto** (facoltativa per tutti): un hangar suo e un Pilota in più. Porta contro il Boss i carichi preparati in Officina: refrigerante, piastre di ricambio, caricatore e, una volta ricercata, l'Arma a Chiamata. Nella Sortita vola dietro alle altre e va protetta: se cade, il carico è perso.
*   **Pozzo di lancio:** la colonna sopra la rampa, fino in superficie (largo quanto l'Hangar per il Titano). Lo attraversano i corridoi, non le stanze né le scale: dove si mettono gli hangar decide la forma della base. Nella Stazione Spaziale e nella Fortezza si esce anche dai lati.
*   **Danni:** pozzo rovinato, la navicella parte in ritardo e raggiunge le altre in volo; pozzo crollato, resta a terra e il Robot si forma senza di lei.

### 2.1 Economia e Risorse
*   **Energia Omega (⚡):** "Benzina" per la base e "Mana" per le mosse speciali.
*   **Leghe (⚙️):** Materiale da costruzione e riparazione fisica del Robot. *(Le produce la Fonderia, presente fin dall'inizio.)*
*   **Fondi (💰):** Denaro per stipendi, reclutamento e mazzette politiche. *(Dal 2026-12-27 servono anche per costruire e potenziare: ogni stanza ha un costo in Leghe e uno in Fondi.)*
*   **Dati (💾):** Valuta per l'Albero Tecnologico. *(Quelli che avanzano si vendono come brevetti.)*
*   **Sanità Mentale (🧠):** Risorsa critica. Se scende a 0, Game Over (Ammutinamento).

### 2.2 Sistema Logistico "S.L.E." (Simulazione Logistica Energetica)
Il posizionamento delle stanze non è estetico, è funzionale.

*   **Rete Energetica (Power Grid):**
    *   L'energia viaggia per **Adiacenza** (solo accanto a un Generatore) o tramite un **impianto separato** da stanze e corridoi, che si disegna in una seconda vista della mappa.
    *   **Canaline** (15 kW) e **Dorsali** (45 kW) alimentano le stanze che attraversano; le **Scatole di derivazione** fanno partire i rami e fanno da interruttore, fusibile e priorità. Una linea piena lascia al buio chi sta in fondo: si rinforza, o se ne tira un'altra.
    *   **Corridoi, Scale e Ascensori** sono una rete a caselle: si biforcano e si incrociano liberamente, le scale hanno un pianerottolo a ogni piano. Un corridoio smorza danni, acqua e parassiti; se crolla non ci si passa e trancia le canaline che ci corrono, salvo un secondo percorso.
    *   Togliere un corridoio è gratis e immediato, demolire una stanza costa e lascia macerie.
    *   Ogni stanza ha un **Carico (kW)**.
    *   *Blackout Dinamico:* Se il consumo > produzione, saltano le stanze periferiche. Il giocatore può montare sulle scatole di derivazione dei **Fusibili** (salta il ramo, ma nessuna stanza si danneggia). Gli **Accumulatori** coprono i momenti in cui i kW non bastano e tengono accesa la loro ala, finché sono carichi, anche se la linea verso i Generatori si rompe.
    *   *Pannello Controllo:* UI dedicata per spegnere settori interi e dirottare energia all'Hangar.

*   **Logistica del Personale (Scramble Time):**
    *   All'allarme, il gioco calcola il tempo (in secondi) che il Pilota impiega per andare dalla sua posizione attuale (es. Bagno) alla cabina di pilotaggio.
    *   *Variabili:* Distanza + Velocità Ascensori + Ostacoli + Pozzo di lancio da risalire (ogni Pilota ha il suo hangar).
    *   *Conseguenza:*
        *   **Zona Verde (<30s):** Robot parte al 100%. Bonus Iniziativa.
        *   **Zona Gialla (30-60s):** Robot parte, ma la base subisce danni esterni.
        *   **Zona Rossa (>60s):** Robot parte "Freddo" (Scudi al 50%, Armi non cariche).

### 2.3 Catalogo Stanze (Categorie)
*   **Operative:** Reattore, Officina (ogni addetto ripara un elemento del Robot per volta; quando è libera prepara ricambi), Laboratorio, Radar (Livelli 1-3 per previsione nemici), Armeria (i Tecnici Hangar costruiscono quattro armi nuove per il Robot), Sala trasmissioni *(dal 2027-01-01, livelli 1-3, con un'antenna fino in superficie: manda in diretta TV lo scontro del Robot, se lo si sceglie quando suona l'allarme; gli Ascolti diventano Fondi e calmano il mondo, una sconfitta in diretta lo spaventa, e il mostro dopo arriva preparato contro l'arma più usata)*, Cantiere (nell'Atto III, 4 caselle su 2 piani: ci si costruisce la macchina finale).
*   **Logistiche:** Ascensori, Tubi Pneumatici (viaggio istantaneo), Magazzino *(dal 2026-12-31, livelli 1-3: tiene i ricambi fatti in Officina; il Robot che torna rotto se li monta subito, oppure se ne spende uno per una stanza rovinata o un pozzo di lancio crollato, che tornano a posto all'istante; i ladri vanno lì per primi)*.
*   **Addestramento:** una stanza sola per tutti i ruoli, con un programma diverso per ciascuno (simulatore, poligono, banco di prova, lavagna); il livello dice fin dove si può migliorare.
*   **Vitali:** Dormitori, Mensa *(dal 2026-12-31: obbligatoria, finito il turno ci vanno tutti; contano i posti, e chi resta fuori mangia in camera e si stressa)*, Infermeria.
*   **Sociali:** Bar, Sala Giochi, Biblioteca, Giardino Zen.
*   **Difensive:** Torrette Corridoio, Porte Blindate (nei corridoi, da «Costruisci»), Guardiola (la stanza degli Addetti Sicurezza, livelli 1-3: ronde nei corridoi ed equipaggiamento), Cella di contenimento *(dal 2027-01-01, livelli 1-3, un prigioniero per livello: gli intrusi presi vivi si studiano, e il Robot fa più danni a una famiglia di mostri, o si consegnano all'ONU per dei Fondi; al buio si apre)*.
*   **Incursioni:** ogni due o tre attacchi una trivella aliena buca la parete della base e una squadra cerca di sabotare una stanza o di rubare Leghe, Dati o ricambi. Se nella Cella c'è un prigioniero vengono a liberarlo, e non aspettano il loro turno. La fermano gli Addetti Sicurezza, che accorrono da soli e possono prenderne uno vivo, le torrette e le porte blindate; queste ultime fermano anche danni, acqua e parassiti che si propagano lungo i corridoi.

---

## 3. MECHA DESIGN (IL ROBOT)

Il giocatore sceglie un Archetipo. Questo definisce lo stile di gioco e la gestione dello staff.

### 3.1 Archetipo A: "TITANO SOLITARIO" (Mazinga / Daitarn)
*   **Struttura:** 1 Pilota Asso. Robot pesante e resistente.
*   **Gestione:** Focalizzata su un singolo "Eroe". Se lui si ammala, sei fermo.
*   **Meccanica Battaglia (Docking):** Minigioco iniziale di agganciamento (Pilder). Precisione = Bonus Statistiche. *(Implementato il 2026-11-09 come Aggancio tra Sortita e Boss: si allinea il Pilder all'aggancio che ondeggia; ±15% ad Attacco e Difesa. Dal 2026-12-27 ogni tipo di Robot ha la sua scena e il suo aspetto: vasca di lancio per il Titano, formazione sopra le nuvole per la Squadra, catapulta magnetica per il Modulare.)*
*   **Tech Tree:** Sblocco armi "a chiamata" (dalla base sblocchi la Spada o il Raggio man mano che la battaglia avanza). *(Dal 2026-12-29 l'Arma a Chiamata la porta la navicella di supporto, per qualunque Robot.)*

### 3.2 Archetipo B: "SQUADRA COMBINATA" (Voltron / Getter)
*   **Struttura:** 3-5 Piloti. Robot bilanciato.
*   **Gestione:** Focalizzata sulle **Relazioni**. Serve alta affinità tra i piloti.
*   **Meccanica Battaglia (Sincronia):** Minigioco di mantenimento dell'equilibrio mentale dei 5 piloti *(implementato il 2026-11-09: una barra per pilota da tenere in sintonia; amici legati, rivali che si respingono; ±15% alle statistiche contro il Boss)*. Possibilità di scomporsi in veicoli per schivare attacchi ad area.
*   **Tech Tree:** Formazioni diverse (Configurazione Terra, Cielo, Mare).

### 3.3 Archetipo C: "MODULARE MAGNETICO" (Jeeg / Gaiking)
*   **Struttura:** 1 Pilota (Testa) + Staff di Supporto (Lancio). Robot fragile ma versatile.
*   **Gestione:** Focalizzata sulla **Produzione**. Il robot si consuma. Devi produrre braccia e gambe in massa.
*   **Meccanica Battaglia (Build-Up):** Lancio fisico dei componenti (stile Angry Birds). Devi mirare al robot in movimento. Se sbagli, perdi il pezzo. *(Implementato il 2026-11-09: due braccia e due gambe; un pezzo mancato manca nello scontro col Boss e costa Leghe per ricostruirlo.)*
*   **Catapulta o navicella** *(2026-12-29)*: a ogni attacco si sceglie da dove partono i pezzi. La catapulta della base non rischia niente, ma lontano dalla base i lanci sono lunghi e difficili; la navicella di supporto lancia da vicino ovunque e riprende il primo pezzo mancato, ma possono abbatterla. Con la Fortezza Itinerante ci si può anche avvicinare.
*   **Tech Tree:** Componenti situazionali (Trivelle per nemici corazzati, Razzi per volanti). *(Dal 2026-12-31 li fa l'Armeria, per qualunque Robot: vedi 3.4.)*

### 3.4 Le armi *(2026-12-31)*
*   Il Robot porta **quattro armi**. Quattro le ha dall'inizio (Maglio, Raggio, Missili, Lama); altre quattro si costruiscono nell'**Armeria**, una alla volta, con Leghe e Dati. Ognuna ha la sua prova di abilità ed è fatta contro certi mostri.
    *   **Arpione:** tira giù i Volanti; gli altri li inchioda, e non riescono a proteggersi.
    *   **Lanciafiamme:** brucia tutti i piccoli della Covata insieme, e ferma i Rigeneranti.
    *   **Trivella:** passa attraverso la corazza di Colossi e Corazzati, e rompe prima le parti.
    *   **Raggio Gelante:** fa poco male, ma il prossimo attacco è più lento e più debole, e i Veloci non schivano.
*   Si cambiano quando si vuole, ma con l'allarme già suonato ogni cambio ritarda la partenza. Il Radar dice prima quale famiglia arriva.

---

## 4. IL FATTORE UMANO (HR & PSICOLOGIA)

### 4.1 Statistiche e Tratti
Statistiche **C.R.I.S.I.** (Coraggio, Riflessi, Intelletto, Sintonia, Ingegneria).
Ogni personaggio ha tratti procedurali (es. *Narcisista, Claustrofobico, Leader, Codardo*), un volto e un nome con cognome da ogni parte del mondo.

*   **Orari** (dal 2026-12-28): la giornata è di 24 ore, due minuti veri. Un turno sono 12 ore di lavoro, di giorno o di notte; poi si mangia, due ore uguali per tutti, e le altre 10 si dividono tra **sonno**, **ricreazione** e **addestramento**, per ruolo o persona per persona. Quello che manca alla somma sono straordinari. Una stanza lavora quando c'è qualcuno di turno: con due addetti non si ferma mai.

### 4.2 Dinamiche Sociali
*   **Rete di Relazioni:** Ogni coppia di personaggi ha un valore 0-100.
    *   *Alta:* Bonus in battaglia (Mosse combinate).
    *   *Bassa:* Litigi, malus performance, sabotaggio.
*   **Lealtà:** Verso lo Scienziato. Se bassa, disobbediscono agli ordini diretti ("Non attacco, è troppo pericoloso!").

### 4.3 Gestione Conflitti e Traumi
*   **Eventi:** Risse in mensa, richieste di aumento, crisi di panico. Lo scienziato deve intervenire scegliendo approcci (Autoritario, Empatico, Corruttivo).
*   **PTSD:** I piloti possono tornare traumatizzati. Necessitano terapia o riposo lungo. Se forzati a combattere, possono impazzire (Berserk o Catatonia).

---

## 5. BATTLE SYSTEM: "L'OPERATORE IN CONSOLE"

Il giocatore **NON** pilota direttamente il Robot. Il giocatore agisce come **Supporto Tattico** dalla sala comandi. *(Dal 2026-12-27, su richiesta dell'utente dopo le prove, nella Sortita pilota una navicella e contro il Boss esegue di persona la prova di ogni arma e le parate.)*

### 5.1 Interfaccia (HUD)
Schermo diviso: 70% Azione Cinematografica (AI vs AI) / 30% Console Comandi (Interattiva).

### 5.2 Loop di Combattimento
1.  **Fase Sortita (Shoot-em-up):** Gestione scudi e fuoco di sbarramento mentre il robot si avvicina al boss. *(Implementata il 2026-11-09: in tempo reale, le navicelle volano e sparano da sole; dalla console si mira la salva ad area, si alzano gli scudi delle singole navicelle e si cambia l'assetto. Finisce quando cade l'ultimo nemico o l'ultima navicella. Pilota automatico per chi non vuole giocarla. Dal 2026-12-26 i nemici sono le navicelle aliene di scorta al Boss: ogni famiglia e ogni nemesi ha la sua nave, coi colori del Boss, e la nave madre che lo trasporta incombe sullo sfondo. Dal 2026-12-27 è uno sparatutto di circa un minuto: il giocatore pilota una navicella, i compagni volano in formazione, ogni nave aliena si muove e spara a modo suo e alla fine si affronta la nave madre. L'assalto finale dura il doppio: a metà si attraversa il varco.)*
2.  **Fase Boss (1vs1):**
    *   **Attacco:** Il pilota chiama la mossa. Il giocatore esegue un minigioco di calibrazione (es. allineare frequenze, mirare reticolo). *Successo = Critico*. *(Implementato il 2026-11-10: il Pilota chiama la mossa secondo il carattere, il giocatore può ordinarne un'altra; calibrazione = ago da fermare nella zona verde. Dal 2026-12-26 lo scontro è a scambi: il tempo si ferma, il giocatore vede che cosa prepara il Boss, sceglie mossa e difesa con la previsione dei danni; la calibrazione è facoltativa. Dal 2026-12-27 si scelgono arma e parte del mostro da colpire; ogni arma ha una prova diversa — ritmo, mira, sequenza, carica — e ogni mostro un punto debole. Dal 2026-12-31 tre famiglie cambiano che cosa si può colpire e quando: vedi 6.1.)*
    *   **Difesa:** Allarme Visivo/Sonoro. QTE rapido per attivare Scudi o Evasione. *(Implementato il 2026-11-10: carica pesante → Scudo, raffica rapida → Evasione; per ora solo allarme visivo. Dal 2026-12-26 non è più un QTE: la difesa si sceglie a tempo fermo. Dal 2026-12-27 ogni specie attacca con la sua sequenza di colpi, da parare, saltare o schivare a tempo, con il tasto giusto mostrato in anticipo.)*
    *   **Gestione Crisi:** Risolvere guasti sulla console (es. ricollegare cavi virtuali, raffreddare reattore, calmare pilota via radio). *(Implementata il 2026-11-10: rara, una crisi al massimo per scontro; ripararla in fretta potenzia i sistemi per qualche scambio.)*
    *   **Imprevisti Energia:** (Es. Nucleare: Sfiato vapore obbligatorio / Dimensionale: Comandi invertiti). *(Implementati il 2026-11-10, uno per Tesi: Nucleare sfiato del vapore, Quantistica comandi invertiti, Magnetica polarità invertita, Fotonica blackout di luce, Psicotronica risonanza psichica, Xenobiologia infezione organica.)*
3.  **Fase Finisher:** Cutscene interattiva per l'arma finale (Sblocco tasti di sicurezza + Pressione sincrona). *(Implementata il 2026-11-10: codice di tre tasti, se scade il tempo il colpo è annullato; poi anelli da premere quando si chiudono, diversi per archetipo; danno da ×0,7 a ×1,5.)*

**Ritmo (2026-12-26).** Circa 20 scontri a partita, uno ogni 5 minuti. I primi aggiungono le fasi un po' alla volta (Sortita; poi Aggancio e Boss; poi Colpo Finale). Poi si giocano per intero gli scontri che contano (nemesi, Black Robot, duello, Generale, assalto finale); quelli comuni si risolvono con un ordine per la Sortita e uno per il Boss. L'Aggancio si gioca sempre: senza, il Robot non esiste (2026-12-28).

---

## 6. NEMICI E PROGRESSIONE

### 6.1 Evoluzione Darwiniana
Il nemico si adatta (Rock-Paper-Scissors).
*   Giocatore usa solo Laser -> Nemici sviluppano "Specchi".
*   Giocatore usa tattiche "Tartaruga" (Difesa alta) -> Nemici sviluppano armi "Perforanti" o "Acido".
*   *Conseguenza:* Il giocatore è costretto a variare armi e strategie.

*(Dal 2026-12-31 ogni regione ha i suoi mostri: dal mare in Giappone e in Oceania, dal deserto in Africa e in Medio Oriente, dalle montagne in Europa e in Asia, dal sottosuolo in Sud America, dallo spazio in Nord America. Nella regione della base vengono dal suo Bioma. La nemesi della Tesi può spuntare dappertutto, circa uno scontro su quattro. Ogni regione ha anche il suo paesaggio nello scontro col Boss; quella della base la città al tramonto.)*

**Le famiglie** *(le ultime tre dal 2026-12-31)*
*   **Corazzati, Veloci, Rigeneranti:** molta Difesa; attaccano per primi e schivano; recuperano HP a ogni turno.
*   **Volanti:** in aria ci arrivano solo certe armi. Cadono se gli rompi le ali, se pari alla perfezione una picchiata o con l'Arpione; restano a terra tre scambi, e lì ogni colpo fa di più.
*   **Covata:** finché ci sono i piccoli al mostro arriva metà di ogni colpo, e a fine scambio mordono il Robot. Ne nascono altri finché non rompi il nido.
*   **Colossi:** grandi il doppio. Prima si arriva solo alle zampe, poi al petto, infine alla testa, dove i colpi fanno il doppio. Il Generale è sempre uno di loro.
*   Arrivano un po' alla volta: i Volanti verso la fine dell'Atto I, la Covata nell'Atto II, i Colossi da metà Atto II e di rado. Anche nella Sortita ogni famiglia ha le sue navi: stormi che arrivano dai lati, navi che sganciano uova, poche navi enormi da smontare un cannone alla volta.

### 6.2 Ricerca (Reverse Engineering)
*   Sconfiggi Mostro -> Raccogli Rottame -> Analisi in Laboratorio -> Sblocco Tecnologia.
*   **Tech Tree:**
    1.  *Robotica:* Nuove armi/telai.
    2.  *Infrastruttura:* Efficienza base.
    3.  *Xeno-Scienza:* Potenziamenti biologici/psichici per i piloti.

### 6.3 Geopolitica e Mappa
Mappa del Mondo divisa in nazioni con barra **Panico**.
*   **Dilemma del Tram:** Due città attaccate, puoi salvarne solo una. *(Ognuna ha il suo mostro, e scegliendo la città si sceglie anche quale affrontare. Nell'Atto III succede una volta su due; se il rivale è con te, all'altra pensa lui.)*
*   **Conseguenze:** La nazione salvata dà Tecnologia/Bonus. La nazione abbandonata alza il Panico e taglia i Fondi.
*   **Consiglio ONU:** Missioni periodiche ("Cattura alieno vivo") con reward/penalty.

### 6.4 Struttura Narrativa (Stagioni)
1.  **Atto I (Survival):** Costruire la base. Primi mostri.
2.  **Atto II (Il Rivale):** Appare uno scienziato nemico con un "Black Robot". Interviene nelle battaglie per rubare gloria o risorse. *(Dal 2026-12-30 lui, o lei, e il suo Robot hanno un nome diverso a ogni partita.)*
3.  **Atto III (Apocalisse):** Countdown finale. Preparazione all'assalto al mondo alieno. *(Dal 2026-12-30: gli alieni aprono un varco in 9 attacchi. Nel frattempo si costruisce dentro la base, nel **Cantiere**, la macchina della propria Tesi, in tre fasi che mettono al lavoro tutti:*
    *   ***Il corpo:*** *l'Officina fa sei blocchi, e intanto non ripara il Robot; i Manutentori li montano.*
    *   ***Il motore:*** *il nucleo ce l'ha un Generale alieno, un Colosso mai visto in quella partita. Va battuto, il nucleo studiato nei Laboratori e poi montato.*
    *   ***Il pieno:*** *40 kW per qualche minuto, presi dalla corrente che avanza, con una dorsale apposta.*

    *La macchina si vede crescere pezzo per pezzo. Poi l'assalto.*

    *Il nemico reagisce: il varco si vede sulla mappa del mondo e si allarga a ogni attacco; una volta per fase una squadra entra nella base per rovinare la macchina, e durante il pieno è un **assedio**, da due parti insieme. Conta anche la sorte del rivale, battuto alla fine dell'Atto II. **Arrestato**: le nazioni danno più Fondi, e soldati per l'assedio. **Reclutato**: combatte con noi e difende la seconda città, ma all'assalto finale può tradire; il rischio si vede, e cala se gli si affidano delle città.*

    *L'**assalto finale** lo decide il giocatore, dopo aver visto con che cosa parte. Le regioni con poco Panico mandano una nave a volare con lui. Oltre il varco c'è l'Imperatore, in **due forme**: battuto, si trasforma e si chiude in una corazza che dimezza i danni. La apre la macchina, che spara dalla base quando glielo si ordina, tanto più forte quanto più il Cantiere è intatto:*

    *   *Nucleare: un colpo solo, metà della vita e corazza distrutta.*
    *   *Psicotronica: per due scambi l'Imperatore non attacca.*
    *   *Xeno-Biologia: il Robot si rigenera.*
    *   *Fotonica: accecato, per due scambi subisce il doppio.*
    *   *Quantistica: il suo prossimo attacco gli torna addosso.*
    *   *Magnetica: per tre scambi i suoi colpi rimbalzano.*

    *Il colpo di grazia lo danno insieme il Robot e la macchina. Se va male il Panico sale dappertutto, e si può riprovare. Se invece il varco si apre prima, è l'Imperatore a venire alla base: con la macchina non finita nessuno la aiuta, e se si perde la Terra cade.)*

---

## 7. VISUAL & AUDIO

*   **Grafica:** Pixel Art Hi-Bit. Contrasto tra i toni freddi/blu della base (tecnologia) e i colori accesi/neon delle energie e delle esplosioni. Nella base ogni stanza è illuminata dalle sue macchine e si spegne con la corrente; il personale si riconosce dalla divisa e ogni persona ha il suo volto.
*   **Feedback Visivo:** Cavi che pulsano, personaggi con nuvolette di umore, robot che cambia aspetto man mano che viene danneggiato/riparato.
*   **Audio:** Doppiaggio "Simlish/Gibberish" militare. Colonna sonora dinamica (Calma nella base -> Epica orchestrale/Rock in battaglia). *(Implementato il 2026-12-27: vedi `task.md`; gli script sono in `robot_base_manager/tools/audio/`.)*

---

## 8. CONDIZIONI DI VITTORIA (FINALI)

Il finale dipende dall'Energia scelta all'inizio, e così la macchina che si costruisce nell'Atto III (testata planetaria, amplificatore di coscienza, ponte simbiotico, specchio orbitale, portale dimensionale, generatore di scudo planetario):
*   **Nucleare:** Vittoria Militare (Distruzione del pianeta nemico).
*   **Psichica:** Vittoria Diplomatica (Ascensione/Contatto mentale).
*   **Bio:** Vittoria Evolutiva (Simbiosi tra specie).
*   **Dimensionale:** Fuga (La base lascia la Terra per un'altra dimensione).
*   **Magnetica:** Vittoria "Scudo Planetario" (la base riattiva il campo magnetico terrestre e la Terra diventa impenetrabile).
*   **Senza macchina:** *Vittoria di misura (2026-12-30: il varco si è aperto prima, la macchina non era finita, e il Robot ce l'ha fatta da solo).*
*   **Game Over:** Distruzione Reattore, Morte Piloti (senza eredi), Taglio Fondi Totale.