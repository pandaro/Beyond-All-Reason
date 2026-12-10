### T78 — raid: raider dai dati, missione raid (con ordine o da soli), scorta ai costruttori in attesa, i tre modi di movimento a confronto (Opus 5.5, impegno high)

*Perché opus alto*: missione nuova con percorsi pesati, classe nuova dai dati, produzione e confronto di movimento; lungo e **senza l'utente**.

**Regole come T74–T77: niente domande** (scelta più coerente con `decisioni.md` — «Attuatori e combattimento»: raid, «i raider scortano i costruttori mentre attendono un ordine», «niente numeri di STAI come base», «non sempre un rez dietro un raid» — e con `.ai-notes/attuatori.md`, scritta con il perché in una riga); parte bloccata → spenta o tornata indietro, perché, avanti; **risultati e push dopo ogni parte**; priorità se manca tempo: 0, 1, 2, 4, 3. Branch **`sgo1`**. Prima riga: il modello. **Risultati corti.** Framework e STAI non si toccano. Numeri nuovi in cima con `--@tune`. Infolog delle prove in `~/.spring/infologs/sgo/` (parte L di T77).

**Cosa c'è**: `StrategyAM` apre ordini `raid` contro le concentrazioni di eco nemica vicine (`RAID_DISTANCE` in `strategy_reactions.lua`), ma **nessuno li esegue**; `LotsGM` conosce «il raider di una fazione» (il più economico del livello 1 che colpisce terra); in `ArmyGM` le unità d'esercito di terra sono tutte `attack`.

**0. Raider dai dati**: una classe (o un flag) **raider** in `ArmyGM` dai dati delle unità, non da liste: veloce (velocità ≥ `RAIDER_SPEED` × la mediana delle unità d'esercito dello stesso livello e `mtype`) ed economica (costo ≤ `RAIDER_COST` × la mediana), che colpisce terra. Scrivi quali unità escono per fazione (Armada, Cortex, Legion), livello 1 e 2. Spec.

**1. Missione `military_raid.lua`** (stessa interfaccia delle altre):
- `Fits`: solo raider.
- `Goal`: l'ordine `raid` aperto di `StrategyAM` (con il suo livello); senza ordine, **da soli**: eco nemica nota (mex, energia, costruttori isolati; `BlobsAM`/`EnemyAM`) scelta per valore / (rischio + 1), preferendo la periferia (lontana dal centro nemico) e i bersagli non difesi.
- `Need`: la stima d'ingaggio contro le difese del bersaglio (statiche comprese), con parametri d'ingaggio **del raid**: `ENTER` più alto, e **niente scontri con eserciti**: un blob mobile nemico armato che si avvicina oltre la stima → si lascia il bersaglio per il prossimo (non ritirata al rally).
- Movimento `route`: percorso pesato con la minaccia (`PathGM` con COSTS, come T76), MOVE lungo le tappe, FIGHT/ATTACK solo sul bersaglio (prima i mex e i costruttori); dopo, **catena** al bersaglio eco vicino successivo.
- **In attesa di un bersaglio**: i raider **scortano i costruttori nostri che si espandono** (GUARD su un costruttore che costruisce lontano dalla base o in una zona nuova), uno o due per costruttore.

**2. I tre modi di movimento a confronto** (dal 9 dicembre: «vediamo così se non aspettano troppo e poi vediamo se il fight non rallenta»; T70–T71 non conclusive): solo per il raid, parametro TEMPORARY che dà a ogni squadra di raid un modo (`fight`, `steps`, `escort`) a rotazione; righe con modo, tempo per 1000 elmo, arrivati %, perdite in viaggio, distanza capo–scorta (escort).

**3. Produzione**: `CompositionTM` produce raider quando ci sono bersagli di raid (ordini aperti o eco nemica nota non difesa) e costruttori da scortare, in proporzione (curve, non numeri fissi); scrivi la curva.

**4. Scatola nera, script e partite**: riga `raid` (bersaglio, tipo, metallo ucciso, perdite, durata, modo, come è finito: catena, lasciato, morti, timeout); `blackbox.py`: metallo eco nemico ucciso dai raid, rapporto ucciso/perso dei raid, per modo. **Partite** (mappe 8v8 già sul PC, `.ai-notes/mappe-8v8.md`): **Ascendancy a e b** (18×16, lati scambiati) e **All That Glitters a** (confronto con T77); 8 SGO contro 8 BARb easy, 30 minuti. Tabella: raid (con ordine / da soli), metallo eco nemica ucciso, ucciso/perso dei raid, per modo di movimento, mex nemici uccisi, scorte ai costruttori, metallo ucciso/perso totale al 10, 20, 30, esito. Due righe di lettura.

**5. Controlli** dopo ogni parte con codice: `lx test` nei due ordini e con `--shuffle`, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.
