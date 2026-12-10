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

## 9. Taratura complessiva: una suite di prova «come un allenamento» (utente, 10 dicembre 2026: «un testsuite da far girare al termine delle integrazioni per l'ottimizzazione complessiva, come se ti trainassi»)

Si fa **dopo** le integrazioni (punto 4 della roadmap, «Taratura»), ma alcune regole valgono **da subito**, perché la suite funzioni senza riscrivere il codice.

**Da subito (convenzioni, da approvare)**
- Ogni numero tarabile resta in cima al suo file come `local NOME = valore` (oggi ~400 in SGO, 37 righe segnate TEMPORARY) e porta un **segno nel commento con l'intervallo**: `local EXIT = 0.8 --@tune 0.5 1.2`. Costo zero in partita, nessun interruttore esterno (regola dell'utente): la suite **riscrive le costanti in una copia di lavoro** del gioco, mai nel codice distribuito.
- Le righe scritte della scatola nera (§6) hanno un **formato fisso**: sono anche le misure della suite.
- Seme: oggi è un hash del `GameID` (`loader/types.lua`); da verificare se si fissa dallo startscript, per confrontare due tarature sulle **stesse partite** (meno rumore).

**La suite** (strumenti in `.ai-notes/tools/`, fuori dal gioco)
- *Banco*: mappe scelte per tipo (aperta, crateri e choke come DSD, acqua come Isthmus, lane come Tartar, rilievi come TMA20X, 16 giocatori), formati (1v1, 4v4, 8v8, FFA), avversari (BARb easy → medium → hard, STAI, la versione precedente di SGO). Due livelli: **rapida** (partite piccole e corte, per la ricerca) e **completa** (8v8 da 30 minuti, per la conferma).
- *Punteggio* (dalle righe scritte e dalle statistiche dell'engine, non solo vittoria o sconfitta, che è rumorosa): metallo ucciso / metallo perso, reddito al minuto 10 e 20, mex ed energia persi nei primi 10 minuti, tempo di risposta agli intrusi, sopravvivenza, vittoria; un punteggio composto con pesi decisi dall'utente.
- *Ricerca* (in tre passi, come si fa nella configurazione automatica degli algoritmi):
  1. **screening**: quali parametri contano (uno alla volta ±, o metodo di Morris), sulla suite rapida;
  2. **ottimizzazione** dei pochi che contano con un metodo che regge il rumore (CMA-ES, SPSA o una corsa a eliminazione tipo irace), su semi comuni;
  3. **conferma** sulla suite completa con **mappe tenute da parte** (per non tarare sulle mappe di prova), e regola del campione: la taratura nuova entra solo se batte la precedente.
- *Calibrazione diretta* dove i dati bastano, senza partite in più: le soglie dell'ingaggio (`ENTER`, `EXIT`, coraggio) dai registri `[SGO engage]` (stima contro esito).
- *Motore*: script che lancia N partite headless in parallelo (quante ne regge il PC), con startscript a modello (mappa, squadre, seme), riscrittura delle costanti, lettura dei log, punteggio in JSON, riepilogo corto per il coordinatore.

**Da decidere con l'utente**: pesi del punteggio; avversario di riferimento (BARb di che livello); ore di macchina per giro; quanti parametri tarare (meglio pochi e importanti).
