### T80 — raid completato (bersaglio dietro il fronte, uscita per un esercito, `steps`) e ritirata, prima causa di perdita (Opus 5.5, impegno high)

*Perché opus alto*: scelta del bersaglio e uscita del raid, ritirata di tutte le squadre; lungo e **senza l'utente**.

**Regole come T74–T79: niente domande** (scelta più coerente con `decisioni.md` e `.ai-notes/attuatori.md` §12, scritta con il perché in una riga); parte bloccata → spenta o tornata indietro, perché, avanti; **risultati e push dopo ogni parte**; priorità se manca tempo: 0, 1, 2, 3. Branch **`sgo1`**. Prima riga: il modello. **Risultati corti.** Framework e STAI non si toccano. Numeri nuovi in cima con `--@tune`. Infolog in `~/.spring/infologs/sgo/` con `SGO_TASK=T80`.

**Perché** (T78, tre partite): il raid arriva al bersaglio **l'1% delle volte** (lasciato per un esercito 52%, ritirata 30%), fa il 46% degli ingaggi sotto 0,8; nessun raid con ordine (gli ordini `raid` nascono solo dall'evento `cluster` di `StrategyAM`); fra i modi `steps` è il migliore (ucciso/perso 2,43); fuori ingaggio la **prima causa di perdita è ora la ritirata** (22–28% del metallo dell'esercito).

**0. Bersaglio del raid**: preferire l'eco nemica **dietro il fronte** e lontana dai suoi eserciti (non solo la periferia rispetto alla partenza): punteggio con la distanza dai blob mobili armati del nemico (`BlobsAM`) e dal fronte (`StrategyAM`/lane), e con la strada sicura (costo del percorso di `RaidCosts`, non solo `ThreatAM` al bersaglio). Scrivi la formula.

**1. Uscita per un esercito**: oggi un blob armato in arrivo con stima sotto `RAID_ENTER` fa lasciare il bersaglio; i raid finiscono lì quasi tutti. Si lascia solo se l'esercito **arriva prima che il raid abbia finito** (tempo d'arrivo del blob contro tempo per uccidere il bersaglio, dal dps dei raider), altrimenti si colpisce e poi si va; quando si lascia, si va al bersaglio successivo **lontano da quell'esercito** (catena), non in ritirata. Perché gli ordini `raid` di `StrategyAM` non nascono: guarda e scrivi (una riga); se è un errore piccolo correggilo.

**2. Modo fisso**: `RAID_MODES` (TEMPORARY) via; il raid usa `steps` sul percorso caro (il migliore in T78). Righe `raid` come prima.

**3. Ritirata** (prima causa di perdita fuori ingaggio): dagli infolog `T78_*` guarda come muoiono le unità in ritirata (inseguite, ritirata troppo lunga, ritirata attraverso il nemico, ritirata tardiva) e scrivi la ripartizione; poi la correzione più chiara fra: ritirata più corta (punto sicuro più vicino, già da T78), **non ritirarsi se il nemico è più veloce** (si combatte o ci si ritira solo verso una nostra torre vicina), ritirata lungo il percorso sicuro (COSTS). Scrivi cosa hai scelto e perché.

**4. Partite** (mappe 8v8 già sul PC, `.ai-notes/mappe-8v8.md`, mappa nuova): **Eight Horses a e b** (24×12, lati scambiati) e **All That Glitters a** (confronto con T78); 8 SGO contro 8 BARb easy, 30 minuti. Tabella: raid arrivati %, come finiscono, eco nemica uccisa e mex uccisi, ucciso/perso dei raid, raid con ordine, metallo morto fuori ingaggio per causa (ritirata contro T78), metallo ucciso/perso al 10, 20, 30, esito. Due righe di lettura.

**5. Controlli** dopo ogni parte con codice: `lx test` nei due ordini e con `--shuffle`, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.
