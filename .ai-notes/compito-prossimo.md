### T79 — vedere: scout (percorso, valore delle celle, pericolo e aggressione, spinta all'inizio) e più radar (Opus 5.5, impegno high)

*Perché opus alto*: missione scout rifatta, produzione nuova che cambia con la fase, radar con regole nuove; lungo e **senza l'utente**.

**Regole come T74–T78: niente domande** (scelta più coerente con `.ai-notes/attuatori.md` §12 — ordine e appunti dell'utente del 10 dicembre 2026 — e con `decisioni.md`, scritta con il perché in una riga); parte bloccata → spenta o tornata indietro, perché, avanti; **risultati e push dopo ogni parte**; priorità se manca tempo: 0, 1, 2, 4, 3. Branch **`sgo1`**. Prima riga: il modello. **Risultati corti.** Framework e STAI non si toccano. Numeri nuovi in cima con `--@tune`. Infolog delle prove in `~/.spring/infologs/sgo/` con `SGO_TASK=T79`.

**Perché**: in T77 gli **scout sono il 19% del metallo dell'esercito morto**; la missione scout è quella portata in T73a: cella vista da più tempo (solo l'età), sicura solo all'arrivo, MOVE dritto, nessuna reazione a ciò che vede; in produzione al più ~3 scout (`batch:scout`, `scouts` inversa 0–3); i radar si fanno con `radarGaps` solo con energia oltre 0,4–0,6 (`TacticTM`, valori da STAI) e la LLT/radar della base. Utente: «all'inizio deve spingere di più su scout e raid», «cambio di meta se c'è un pericolo, aggressione se qualcosa è indifeso», «servono più radar», «calano con la percentuale di area scoutata e con l'avvistamento di commander e lab».

**0. Missione scout** (`military_scout.lua`):
- **Valore della cella** = età × importanza: più alta per zone ed espansioni nemiche (`ZonesGM`, `EnemyAM`), ingressi (`StaticAM:Entries`), partenze nemiche non viste, zone mai viste; più bassa per celle vuote lontane da tutto (mare per uno scout di terra, angoli). Distanza come costo (valore / tempo di strada). Scrivi la formula.
- **Percorso pesato con la minaccia** (`PathGM` con COSTS, come i raid di T78) al posto del MOVE dritto; tappe in coda.
- **Pericolo**: un nemico armato che lo minaccia sul resto del percorso (blob nuovi o vicini) → cambia meta o percorso subito (evento), non al prossimo turno.
- **Aggressione se indifeso**: uno scout **armato** che vede un costruttore, un mex, un radar o un'unità nemica senza minaccia intorno che lo possa reggere (stima d'ingaggio ≥ `ENTER`, o nessun nemico armato entro `ENGAGE_RADIUS`) lo attacca, poi riprende il giro; timeout corto.
- Gli scout aerei: stessa logica con lo strato aria (minaccia antiaerea).

**1. Spinta all'inizio** (utente, 10 dicembre 2026: «calano con la percentuale di area scoutata e con l'avvistamento di commander e lab; ci saranno zone dove non possono andare, ma il concetto all'inizio è capire chi c'è e dove è e cercare di infastidire»):
- quanti scout volere non dipende dal tempo ma da **quanto sappiamo**: cala con la **quota di area vista** (`ScoutedAM`), contata **solo sulle celle che gli scout possono raggiungere** (per `mtype`: le zone dove non possono andare non contano), e con **quanti comandanti e lab nemici abbiamo visto** (su quanti nemici ci sono: `EnemyAM`); quando sappiamo chi c'è e dove, si torna al livello di oggi.
- considerazione nuova in `batch:scout` (o nella curva di `scouts`) con questi due ingressi; nell'apertura se serve (`openings.lua`). Scrivi la curva.
- **lo scopo dei primi minuti** è sapere chi c'è e dove e **infastidire**: nel valore delle celle (parte 0) comandanti e lab nemici non ancora visti valgono di più finché non li vediamo; l'aggressione su ciò che è indifeso vale soprattutto all'inizio (costruttori ed eco nemica dei primi minuti).
- **Quando basta**: con l'area raggiungibile vista quasi tutta e quasi tutti i lab e i comandanti nemici visti, la spinta finisce del tutto (non si insiste oltre); lo stesso vale per i **raider** (T78): la loro quota cala con quanto sappiamo e con la fase, e **ad un certo punto si produce roba più grossa, non solo scout e raider** (utente): la produzione passa all'esercito vero (`CompositionTM`, quote dell'esercito). Se T78 ha già fatto la curva dei raider, aggiungi solo questo calo; scrivi le curve.

**2. Più radar**: radar non solo per buchi di copertura vicino ai mex: anche sulle **ancore** (`military_anchors.lua`: buchi del traffico, zone, radiali) e **verso il nemico** (ingressi, fronte), con la soglia d'energia più bassa all'inizio (un radar costa poco e serve all'interposizione e alla caccia); radar mobili agganciati alle squadre come già previsto (T73b). Scrivi le regole e i valori.

**3. Scatola nera**: riga `scout` (scout, meta e valore, arrivato / cambiato per pericolo / aggressione e esito / morto, durata); `blackbox.py`: scout morti e metallo, mete raggiunte, aggressioni ed esiti, celle viste al minuto (da `ScoutedAM` se si può), radar per minuto e copertura; e come in T77 il metallo morto fuori ingaggio per causa.

**4. Partite** (mappe 8v8 già sul PC, `.ai-notes/mappe-8v8.md`, mappa nuova): **Hellas Basin a e b** (20×16, lati scambiati) e **Ascendancy a** (confronto con T78); 8 SGO contro 8 BARb easy, 30 minuti. Tabella: scout prodotti entro 5 e 10 minuti, quota d'area raggiungibile vista e comandanti/lab nemici visti al 3, 5, 10, scout morti (metallo, % del morto fuori ingaggio, contro T77/T78), mete raggiunte, aggressioni (uccisi), radar al 5, 10, 20, risposta mediana agli intrusi, metallo ucciso/perso al 10, 20, 30, esito. Due righe di lettura.

**5. Controlli** dopo ogni parte con codice: `lx test` nei due ordini e con `--shuffle`, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.
