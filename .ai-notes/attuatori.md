# Attuatori di SGO: piano globale (coordinatore, 10 dicembre 2026; da approvare)

Raccoglie in una struttura sola le decisioni dell'utente del 9–10 dicembre 2026 (`decisioni.md`, tema «Attuatori e combattimento») e le idee dal panorama. Non è un compito: è la mappa da cui si tagliano i compiti.

## 1. Chi fa cosa (sapere → decidere → fare)

| Livello | Modulo | Cosa aggiunge per gli attuatori |
|---|---|---|
| sapere | `ArmyGM` | niente: ha già dps per strato, hp, gittate, categorie (supporto, rez, caccia, bombardieri…) |
| sapere | `BlobsAM` | somme `KNOWN.DPS[strato]` e `KNOWN.HP[strato]` nello stesso ciclo di `KNOWN.THREAT`; un numero di versione che cresce quando un blob nasce o si sposta oltre una soglia |
| sapere | `EnemyAM` | evento «intruso»: nemico in vista o al radar nella zona della base, in una zona nostra o vicino a un nostro costruttore |
| sapere | `CoverAM`, `StaticAM`, `ZonesGM` | già pronti: nostre torri per cella, ingressi del nemico (`Entries`), zona della base (`BaseZone`) |
| decidere | `StrategyAM` | concentrazione (0–1); ordini raid, bomb, sweep, lrpc (ci sono già) |
| decidere | `TacticTM` | punteggi delle missioni (famiglia `military`); quote di produzione: **difesa 20% spesa davvero**, anche in apertura |
| decidere | `CompositionTM` | cosa produrre per le missioni: antiaerea mobile quando le squadre prendono danni dall'aria, raider se ci sono raid da fare, rez dalla fase e dai relitti |
| decidere | `StaticTM` | punti delle torri: gruppi di **2+ mex**, choke, fronte, base |
| fare | `BuildersTM` / `BuildersB` | **la torre del gruppo la fa il costruttore che ne fa i mex**; il costruttore colpito avvisa `MilitaryTM` |
| fare | `MilitaryTM` / `MilitaryB` | tutte le unità mobili che non costruiscono, più i rez; il comandante resta a `BuildersTM` |

Regola di fondo (utente): **tutto proporzionato alla partita**: nessuna soglia fissa in metallo; soglie relative al nostro esercito, al numero di nemici, alla stima dello scontro.

## 2. `MilitaryTM` in file (ognuno sotto le ~500 righe)

| File | Contenuto |
|---|---|
| `military_tm.lua` | nucleo: registro delle unità, eventi (`UnitIdle`, `OwnerDamaged`, LOS/radar, morti, costruttore colpito), turni (una squadra a turno), timeout, righe `STATS` |
| `military_squads.lua` | formazione, divisione per `need`, fusione, capo, supporto agganciato (radar, jammer, scudo, targeting, antiaerea mobile), experimental dentro |
| `military_move.lua` | come si va: `fight`, `steps`, `escort` (T70), percorso pesato con la minaccia (`PathGM` con COSTS), timeout dall'engine |
| `military_engage.lua` | contatto, stima alla Lanchester, isteresi, scorciatoie, coraggio, `RetreatPoint`, feriti alla riparazione, registro `[SGO engage]` |
| `military_<missione>.lua` | una missione per file, sempre le stesse voci (§3) |

## 3. Interfaccia di una missione

```
MISSION = {
  OPTION      -- opzione per TacticTM (considerazioni), famiglia "military"
  Fits(UNIT)  -- quali unità accetta
  Goal(SQUAD) -- la meta (o nil)
  Need(SQUAD, GOAL)   -- la forza che serve: dalla stessa stima dell'ingaggio
  move        -- "fight" | "route" | "escort"
  Arrived(SQUAD)      -- cosa fa all'arrivo (attack: FIGHT; defense: resta e guarda)
  Over(SQUAD, EVENT)  -- finita?
  ENGAGE      -- parametri d'ingaggio della missione (ENTER, EXIT, scorciatoie):
                 raid evita gli eserciti, defense combatte con le spalle al muro
}
```

Missioni: **attack**, **defense** (con la scala del §5), **raid** (aspettando un ordine scorta i costruttori che espandono), **bomb**, **airpatrol** (stop dell'aria quando l'antiaerea nemica supera una soglia, come BARb), **scout** (con sweep), **rez**, **spy** più avanti.

## 4. Vita di una squadra

```
forming --Accept (forza >= Need)--> active (in viaggio | all'arrivo)
active --contatto (colpo preso, nemico a tiro)--> engaged
engaged --stima sotto EXIT dopo MIN_ENGAGE--> retreating --> forming (o fusione)
engaged --nessun contatto per QUIET_FRAMES--> active
active --Over / timeout / difesa urgente della base--> forming o nuova missione
unità ferita (sotto 0,5) --> esce: riparazione (rez della squadra, torretta nano, rally) --> sopra 0,9 rientra
```

La meta si tiene in viaggio (niente nuovo `Pick`); il ricalcolo lo fa solo chi è in formazione o ha finito.

## 5. Difesa a scala (le regole dell'utente sui primi minuti, ma valgono sempre)

| Gradino | Quando | Cosa fa la squadra |
|---|---|---|
| 0 picchetto | nessun nemico noto | sta sugli ingressi (`StaticAM:Entries`) della zona della base e delle zone nostre, e su punti a raggiera fra questi, vicino alle nostre torri |
| 1 interposizione | nemico al radar o in vista vicino alla nostra roba | si mette fra il nemico e la nostra roba più vicina a lui (mex, costruttori, base), a gittata + margine dalla roba |
| 2 caccia | intruso in una zona nostra, costruttore colpito | le 1–2 unità armate libere più vicine, FIGHT con timeout corto, poi tornano |
| 3 ingaggio | contatto | decide `military_engage.lua` (combatti o ritirati); in base e accanto alle torri non si scappa |
| 4 difesa urgente | minaccia sulla base oltre una soglia relativa | squadre attive richiamate, la più vicina per prima |

Le torri sono l'altra metà della difesa: picchetti e ancore preferiscono i punti coperti dalle torri (`CoverAM`), e le torri vanno dove si perdono i mex (gruppi di 2+, il costruttore che espande).

## 6. Vedere le partite (debug scritti, utente)

Righe a eventi, accese per la domanda del momento e spente nel commit: colpi presi (`DamageAM`), intrusi (`EnemyAM`), mex, energia e costruttori persi (posizione, minuto, attaccante), tempo intruso → prima risposta, viaggi e fine delle missioni (`MilitaryTM`), scontri (`[SGO engage]`), statistiche dell'engine di tutti i team al minuto. Uno **script** riassume l'infolog in una pagina. Gli appunti a vista dell'utente sono il riferimento del giudizio.

## 7. Ordine proposto (i numeri dei compiti si danno quando si scrivono)

1. **T73b** in corso (feriti, divisione, supporto, ancore, LOS).
2. **Limite delle AI per tipo** (framework, `shardST1`): serve a ogni prova 8v8 (oggi alzato solo in locale). Piccolo.
3. **Scatola nera**: righe scritte del §6 + script di riassunto. Prima di tutto il resto, perché ogni compito dopo si giudica con quella.
4. **Primi minuti**: torri dei gruppi di 2+ mex dal costruttore, difesa 20% spesa, LLT anticipata (lato costruzione); poi la scala della difesa gradini 0–2 e la soglia relativa (lato `MilitaryTM`). Due compiti se conviene.
5. **Ingaggio**: stima, somme di `BlobsAM`, engaged con isteresi, registro; poi ritirata in ordine, scorciatoie, coraggio, `Need` dalla stima; poi taratura sui registri.
6. **Raid** (percorso pesato, escort/steps/fight confrontati lì, scorta ai costruttori).
7. **Aria**: airpatrol, bomb, antiaerea nelle squadre e nella produzione, stop dell'aria.
8. **Rez** (dopo la discussione estesa con l'utente).
9. **Concentrazione** in `StrategyAM`, richieste di bomb/lrpc, scout con sweep.
10. Dopo: grappoli per posizione, kiting, retroguardia, spy.

## 8. Vincoli da ricordare

- Ordini: al più 20 record per messaggio, un messaggio per frame per AI; un ordine di gruppo conta uno. Ordini singoli solo per capo, feriti, cacciatori. Da verificare cosa fa l'outbox con più di 20 ordini in un frame.
- Eventi prima dei turni; i turni solo per le squadre ingaggiate, la lista dei feriti, le squadre in formazione.
- Numeri in cima ai file, TEMPORARY finché non sono tarati sui dati.
- Ogni compito chiude con 1–2 partite 8v8 su una mappa nuova e le righe scritte che servono a giudicarlo.


## 9. Taratura complessiva

In `.ai-notes/taratura.md` (da fare dopo le integrazioni; la convenzione `--@tune` vale da subito, approvata dall'utente il 10 dicembre 2026: «mi fido della convenzione»).

## 10. Scala della difesa: proposta per la discussione (coordinatore, 10 dicembre 2026, durante T75)

Cosa c'è dopo T73b/T74: guarnigioni sulle **ancore** (centro della base + punti tenuti di `StaticTM`), FIGHT a evento su un nemico in vista entro `ANCHOR_RADIUS` (700), ritorno all'ancora; difesa di un punto sopra `DEFEND_THREAT` 150 (fisso); squadre in formazione **al rally**; intrusi rilevati solo per la scatola nera (`EnemyAM`, giro ogni 30 frame).

Proposta (file nuovo, nome a scelta dell'utente, per esempio `military_pickets.lua`, accanto a `military_defense.lua`):
- **Gradino 0, picchetti**: le squadre **si formano sul picchetto** invece che al rally (le unità nuove vanno al picchetto più scoperto); picchetti = ingressi (`StaticAM:Entries`) sul bordo delle zone nostre + punti a raggiera intorno alla base, quanti la zona e gli ingressi chiedono, più fitti verso il nemico (`StrategyAM`, lane), preferiti sotto le nostre torri (`CoverAM`). Quando una squadra raggiunge il `need` della sua missione parte, e il picchetto si riempie con le unità dopo. Un ordine solo quando ci si mette.
- **Integrazione della griglia del traffico** (utente, 10 dicembre 2026: «va integrata la griglia che misura le zone più trafficate»): `StaticAM` sa già dove passano i nemici armati nel nostro territorio (`Traffic`, pesato con il metallo e che invecchia), gli **ingressi** (`Entries`, le celle di traffico più alto, distanziate) e i **percorsi più economici dagli ingressi alla nostra roba pesati con le nostre torri** (`Breach`, `Weak`: i buchi della difesa). I picchetti stanno **sui percorsi dei buchi**, dove il traffico è alto e le torri non coprono, vicino alla roba che quei percorsi raggiungono; l'interposizione usa gli stessi percorsi (ci si mette sul percorso fra l'ingresso e la roba). Le torri (`StaticTM`) e i picchetti leggono la stessa griglia: le torri chiudono i buchi fissi, i picchetti coprono quelli che restano. **All'inizio il traffico è zero**: finché non c'è, picchetti a raggiera verso le partenze nemiche (`ZonesGM`, lane di `StrategyAM`); il peso passa al traffico man mano che cresce.
- **Gradino 1, interposizione** (regola dell'utente): un blob (anche solo radar) vicino alla nostra roba → la squadra di picchetto più vicina si mette fra il blob e la roba più vicina a lui, a gittata + margine dalla roba; ricalcolo quando `BlobsAM` cambia (numero di versione); se prende danni decide l'ingaggio (T75). Anche se è più debole: blocca, ritarda e vede.
- **Gradino 2, caccia**: intruso (l'evento di `EnemyAM`, oggi solo scatola nera, diventa vero) o costruttore colpito (`BuildersB:OwnerDamaged` → `MilitaryTM`) → 1–2 unità armate libere più vicine **dai picchetti** (non dalle squadre in viaggio), che colpiscono lo strato dell'intruso e lo raggiungono (velocità), ATTACK/FIGHT con timeout corto, poi di nuovo al picchetto. Gli scout nemici si cacciano (si nega l'informazione). Niente aerei (antiaerea fissa e airpatrol).
- **Gradini 3 e 4**: ingaggio (T75) e difesa urgente (c'è).
- **Soglia della difesa** relativa: `max(minaccia del più piccolo nemico armato visto, DEFEND_SHARE × metallo del nostro esercito)` al posto di 150.
- Priorità con poche unità: caccia > interposizione > picchetto.

**Risposte dell'utente (10 dicembre 2026)**: il nome «picchetti» non gli piace; il **comandante non caccia** gli scout; posti **anche nelle zone d'espansione lontane** («teoricamente sì»); **unità di guardia fisse, purché si possano usare anche per attaccare** («la miglior difesa è l'attacco»); domanda: la griglia del traffico decade? Risposta del coordinatore (letto in `static_am.lua`): **decade a evento, non a tempo**: quando il traffico totale supera `TRAFFIC_CAP` (200000 di metallo) tutte le celle si dimezzano (`halve`, «an event, not a clock»), e sotto `TRAFFIC_LEAST` (1) una cella torna a zero; con poco traffico quindi i vecchi passaggi restano a lungo.
**Proposta che ne segue** (nome: **anchor**, già nel codice: `MilitaryTM:Anchors`, `ANCHOR_RADIUS`; guarnigione = *garrison*): niente nome nuovo: i posti diventano **ancore** della missione defense che c'è già (oggi base e punti tenuti), con due tipi in più: **buchi** (celle dei percorsi `Breach` con traffico alto, scoperte dalle torri) e **zone d'espansione**; le guarnigioni sono le unità di guardia fisse; **un attacco può prendere unità dalle guarnigioni** (le più vicine al bersaglio, lasciando il minimo solo dove il buco è attivo, cioè con traffico recente o un blob vicino). `TRAFFIC_CAP` **proporzionato alla partita** (al metallo dell'esercito nemico visto, `EnemyAM`) invece che fisso, così il dimezzamento arriva prima nelle partite piccole; l'interposizione usa i blob di adesso (`BlobsAM`), la griglia solo per dove stare.

**Griglia del traffico, decisione dell'utente (10 dicembre 2026)**: «non mi piace questo sistema» (dimezzamento a `TRAFFIC_CAP`): **annotare il valore assoluto della cella con il traffico più pesante, darle valore 1 e alle altre di conseguenza** (traffico letto come quota del massimo, 0–1). Note del coordinatore per il compito: (a) senza dimezzamento la griglia non dimentica: un percorso vecchio molto usato resta vicino a 1; il «recente» lo danno i blob di adesso (`BlobsAM`) per l'interposizione; (b) le quote si **arrotondano a 1 decimale** (utente: «così ci sono max 9 scaglioni e quelli troppo bassi vanno a zero»): sotto 0,05 una cella vale 0; il limite di precisione dei float (2^24) per l'utente è «quasi impossibile» da raggiungere: niente riscalatura; (c) chi legge (`Entries`, `Breach`, `StaticTM`, guarnigioni) usa la quota, così le soglie sono proporzionate alla partita (regola dell'utente) e `TRAFFIC_CAP`/`TRAFFIC_LEAST` spariscono.

Domande per l'utente (prima versione, superata dalle risposte sopra):
1. Picchetti = squadre in formazione (si formano lì) o unità di guardia fisse a parte?
2. Picchetti anche nelle zone d'espansione lontane, o solo intorno alla base e agli ingressi?
3. Il **comandante** caccia gli scout vicini alla base (in BAR lo si fa spesso col d-gun) o resta fuori (regola: comandante a parte)?
4. Nome del file.

## 11. Problemi aperti visti dall'utente

- **Unità ferme in base che stentano a intervenire** (utente, 10 dicembre 2026: «un errore che vedo ancora è che le unità ferme in base stentano ad intervenire, ma ce ne occupiamo dopo»): dopo il raid. Collegato a guarnigioni, caccia e interposizione (T77) e alla soglia della difesa.

## 12. Ordine deciso dall'utente (10 dicembre 2026) e appunti

- **Ordine**: **raid** (T78, bozza in `compito-prossimo.md`) → **scout** (compito a sé: percorso pesato con la minaccia; valore della cella = età × importanza — zone ed espansioni nemiche, ingressi, mai viste —; cambio di meta se compare un pericolo, **aggressione se qualcosa è indifeso** (utente: uno scout armato che vede un costruttore, un mex o un radar nemico senza difese lo attacca, poi riprende il giro); righe `scout` nella scatola nera; lo sweep con l'aria) → **aria** (airpatrol, bomb, antiaerea nelle squadre e nella produzione, stop dell'aria, sweep) → **concentrazione completa** (coordinamento fra alleati sulla stessa lane o bersaglio, fronti contati davvero, richieste di bomb/lrpc contro le statiche).
- **All'inizio spingere di più su scout e raid** (utente; per gli scout: calano con la quota d'area vista — solo quella raggiungibile — e con comandanti e lab nemici visti; scopo: sapere chi c'è e dove, e infastidire; con l'area raggiungibile vista e lab e comandanti visti non si insiste più sugli scout; anche i raider vedono; la quota dei raider NON cala con quanto sappiamo («noooo attento»); poi si produce roba più grossa): nella produzione dei primi minuti (`CompositionTM`, apertura) e nelle missioni, quote più alte di scout e raider all'inizio, che calano con la fase.
- **Le unità devono stare pronte a intervenire** (utente; vedi §11, unità ferme in base che stentano): guarnigioni e squadre in formazione reagiscono subito a eventi (intrusi, colpi, interposizione), non al turno lento.
- **Servono più radar** (utente): più radar (copertura della nostra territorio e verso il nemico; chi li decide: `StaticTM`/`BuildingsTM` e le quote), perché interposizione, caccia, scout e raid dipendono da cosa vediamo.

## 13. Concentrazione fra alleati: sospesa (utente, 10 dicembre 2026)

«Questa cosa è molto X: se due AI SGO sono distanti, una attraversa tutta la mappa per arrivare allo stesso obiettivo… lasciala in sospeso, rifaccio». La concentrazione resta quella di T76 (per team); la versione d'alleanza la ripensa l'utente. Prima: composizione contro BARb e unità ferme in base (T82).
