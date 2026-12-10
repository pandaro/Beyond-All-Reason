### T77 — scala della difesa: traffico normalizzato, ancore dal traffico e dalle zone, interposizione, caccia (Opus 5.5, impegno high)

*Perché opus alto*: griglia di `StaticAM` cambiata e letta da più moduli, ancore nuove, due comportamenti nuovi a eventi; lungo e **senza l'utente**.

**Regole come T74–T76: niente domande** (scelta più coerente con `.ai-notes/attuatori.md` §5 e §10 — decisioni dell'utente del 10 dicembre 2026 — e con `decisioni.md`, scritta con il perché in una riga); parte bloccata → spenta o tornata indietro, perché, avanti; **risultati e push dopo ogni parte**; priorità se manca tempo: 0, 1, 3, 2, 4, 5. Branch **`sgo1`**. Prima riga: il modello. **Risultati corti.** Framework e STAI non si toccano. Numeri nuovi in cima con `--@tune`. Il comandante resta fuori (utente: non caccia).

**0. Traffico normalizzato** (`StaticAM`; utente: «annotare il valore assoluto della griglia con il traffico più pesante ed assegnarle valore 1 e le altre di conseguenza»; «arrotonda i float a 1 decimale così ci sono max 9 scaglioni e quelli troppo bassi vanno a zero»):
- si tiene il traffico assoluto per cella e il massimo; chi legge riceve la **quota** = traffico / massimo **arrotondata a 1 decimale** (sotto 0,05 → 0);
- via il dimezzamento (`halve`), `TRAFFIC_CAP`, `TRAFFIC_LEAST`;
- `Entries`, `Breach`, `Weak`, `StaticTM` e chiunque legga il traffico usano la quota; le soglie che ne derivano diventano quote (scrivi quali e i valori).
- Spec: massimo = 1, arrotondamento, sotto 0,05 = 0, ingressi uguali a prima su un caso semplice.

**1. Ancore nuove della defense** (nome *anchor*, guarnigione *garrison*, come oggi in `military_defense.lua`):
- tipi in più: **buco** (celle dei percorsi `Breach` con quota di traffico ≥ `ANCHOR_TRAFFIC`, non coperte dalle nostre torri — `CoverAM` —, vicino alla nostra roba che il percorso raggiunge; al più `BREACH_ANCHORS` per team, le più trafficate e distanziate) e **zona d'espansione** (zone nostre di `ZonesGM`/`tactic_zones`, anche lontane: un'ancora al loro centro o al loro ingresso più trafficato);
- **all'inizio il traffico è zero**: finché la quota non c'è, ancore a raggiera intorno alla base verso le partenze nemiche (`ZonesGM`, lane di `StrategyAM`), `RADIAL_ANCHORS` in cima; poi passano al traffico;
- le **squadre in formazione si formano sull'ancora** più scoperta invece che al rally (le unità nuove ci vanno); quando raggiungono il `Need` della missione partono, e l'ancora si riempie con le unità dopo (T76 lascia agli attacchi le guarnigioni senza nemici vicini: resta così);
- **soglia della difesa relativa**: `DEFEND_THREAT` fisso → `max(minaccia del più piccolo nemico armato visto, DEFEND_SHARE × metallo del nostro esercito)` (utente: «all'inizio una unità fa tanto male»).

**2. Interposizione** (utente: «se hai unità e vedi roba nel radar ti metti tra loro e la roba, almeno all'inizio ma comunque sempre se non subisci danno»):
- un blob nemico di terra (visto o radar) entro `INTERPOSE_RADIUS` dalla nostra roba (mex, energia, costruttori, base) e non già in ingaggio con noi → la guarnigione più vicina che ci arriva si mette **fra il blob e la roba più vicina a lui**, sul percorso (o sul segmento), a gittata della squadra + `INTERPOSE_MARGIN` dalla roba;
- si ricalcola quando i blob cambiano (non a ogni turno se nulla è cambiato); finisce quando il blob se ne va o non è più vicino; **se prende danni decide l'ingaggio** (T75), anche se la squadra è più debole (blocca, ritarda, vede);
- riga `interpose` nella scatola nera (blob, roba, squadra, esito).

**3. Caccia** (gradino 2):
- l'intruso di `EnemyAM` (oggi solo scatola nera) diventa un **evento vero** per `MilitaryTM`; in più `BuildersB:OwnerDamaged` → `MilitaryTM` (costruttore colpito);
- partono **1–2 unità armate libere più vicine dalle guarnigioni** (non squadre in viaggio, non il comandante), che colpiscono lo strato dell'intruso e lo raggiungono (velocità ≥ `HUNT_SPEED` × la sua, o lo intercettano), ATTACK sull'unità se vista, FIGHT sul punto se solo radar, timeout corto, poi di nuovo all'ancora; gli scout nemici si cacciano; niente aerei;
- **priorità con poche unità**: caccia > interposizione > guarnigione;
- riga `hunt` (intruso, cacciatori, esito: ucciso, scappato, cacciatore morto, timeout).

**4. Scatola nera e script**: righe `anchor` (al cambio: tipo, x, z, need, guarnigione), `interpose`, `hunt`; in `blackbox.py`: ancore per tipo, interposizioni ed esiti, cacce ed esiti, e come in T74 intrusi entro il minuto 10 con risposta %, **risposta mediana**, mex/energia/costruttori persi entro il minuto 10.

**5. Partite** (`BLACKBOX` acceso solo in locale; mappe 8v8 controllate dal coordinatore sul sito di BAR): **The Tartar Steppe a e b** (6v6–8v8, palude piatta; startscript nuovi `u_tartar_8v8_a.txt` / `_b.txt`, lati scambiati) e **All That Glitters a** (confronto con T76); 8 SGO contro 8 BARb easy, 30 minuti. Tabella: risposta mediana e intrusi con risposta %, mex/energia/costruttori persi ≤ 10, interposizioni e cacce con esiti, metallo ucciso/perso al 10, 20, 30, esito; confronto con ATG di T76. Due righe di lettura.

**6. Controlli** dopo ogni parte con codice: `lx test` nei due ordini e con `--shuffle`, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.
