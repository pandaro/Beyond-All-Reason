### T82 — concentrazione completa: spinte insieme fra alleati, fronti contati davvero, statiche che bloccano → bomb/lrpc (Opus 5.5, impegno high)

*Perché opus alto*: decisione a livello d'alleanza (`StrategyAM`) letta da tutte le SGO alleate, con effetti sulla scelta delle missioni; lungo e **senza l'utente**.

**Regole come T74–T81: niente domande** (scelta più coerente con `decisioni.md` — «Attuatori e combattimento»: «una squadra è un rischio con più fronti, un vantaggio quando si è deciso dove sfondare; la concentrazione la decide `StrategyAM`, la legge `MilitaryTM`» — e con `.ai-notes/attuatori.md` §12, scritta con il perché in una riga); parte bloccata → spenta o tornata indietro, perché, avanti; **risultati e push dopo ogni parte**; priorità se manca tempo: 0, 1, 2, 3. Branch **`sgo1`**. Prima riga: il modello. **Risultati corti.** Framework e STAI non si toccano. Numeri nuovi in cima con `--@tune`. Infolog in `~/.spring/infologs/sgo/` con `SGO_TASK=T82`. **Al più due partite.**

**Cosa c'è** (T76): `StrategyAM:Concentration(team)` 0–1 dalla dispersione delle direzioni dei nemici vivi, alzata da un raid aperto; `MilitaryTM` limita i bersagli d'attacco contemporanei per team e fa unire le squadre in formazione a chi va già su un bersaglio; le guarnigioni partecipano agli attacchi.

**0. Fronti contati davvero**: la concentrazione di un team guarda anche i **punti nostri minacciati** (`ControlAM`, ancore con nemici vicini), le **lane** di `StrategyAM` e i **grandi bersagli** (eco nemica concentrata, ordini aperti), non solo la direzione dei nemici. Scrivi la formula.

**1. Spinte insieme fra alleati**: `StrategyAM` (dell'alleanza) sceglie **un bersaglio d'alleanza** per lane o per tutta l'alleanza quando la concentrazione è alta (il blob o l'eco nemica con il miglior rapporto valore/rischio, raggiungibile da più SGO alleate) e un **momento** (quando la forza sommata delle squadre alleate disponibili basta, con la stima d'ingaggio); le SGO alleate mandano lì le loro squadre d'attacco, con un punto di raccolta comune prima dell'ultimo tratto, così arrivano insieme. Le squadre di difesa e le guarnigioni con nemici vicini restano. Riga `push` (bersaglio, squadre, team, forza, esito).

**2. Statiche che bloccano**: se un attacco o una spinta si ferma (ritirata o stima bassa) per le statiche nemiche, `MilitaryTM` chiede a `StrategyAM` un ordine `bomb` o `lrpc` su quel punto (la reazione esiste già in `strategy_reactions.lua` per l'eco: estendila alle statiche); con l'aria di T81 i bombardieri lo eseguono.

**3. Scatola nera e partite**: righe `push` e `blocked`; `blackbox.py`: spinte d'alleanza, squadre e team per spinta, arrivi insieme, esiti, metallo ucciso/perso nelle spinte contro gli attacchi da soli. **Due partite**: **Supreme Isthmus a** (confronto con T73a) e **All That Glitters a** (confronto con T81), 8 SGO contro 8 BARb easy, 30 minuti. Tabella e due righe di lettura.

**4. Controlli** dopo ogni parte con codice: `lx test` nei due ordini e con `--shuffle`, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.

Dopo T82 (utente): i due compitini — **composizione contro BARb** (perché il combattimento resta 1 : 3) e **unità ferme in base che stentano a intervenire**.
