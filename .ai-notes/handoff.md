# Handoff fra il coordinatore (claude.ai) e l'agente locale

## Protocollo

- Un solo coordinatore (claude.ai). Branch su `pandaro/Beyond-All-Reason`: **`sgo1`** per SGO (dal 30 novembre 2026, il lavoro corrente), `shardST1` per il framework e STAI; `shard/fase1` e `stai/porting` sono archivio. Il compito dice sempre il suo branch. Il coordinatore scrive qui il compito; l'agente locale lo esegue e scrive qui i risultati.
- Quando l'utente scrive «esegui»:
  1. `git pull` sul branch di lavoro (oggi **`sgo1`**; `shardST1` per il framework e STAI);
  2. leggi «Compito attuale» ed eseguilo, rispettando `CLAUDE.local.md` e `.github/agents.md`;
  3. scrivi i risultati sotto «Risultati», in cima, con intestazione `### T<n> (agente locale, <data>)` (cosa hai fatto, file toccati, numeri, problemi, domande);
  4. commit e push (`git -c push.negotiate=true push origin <branch>`), poi fermati e di' all'utente «fatto».
- «esegui» autorizza i commit e il push sul branch del compito previsti dal compito. Mai push su `master`, mai PR, mai force push.
- Il compito indica nella prima riga impegno e modello. Fermati e scrivi se il compito chiede di toccare cose che non nomina.
- `.ai-notes/` è escluso da git sulla macchina locale: per questi file usa `git add -f` (`.ai-notes/handoff.md`, e altri file di `.ai-notes/` solo se il compito lo dice). Prima di `git add -A` o `git commit -a` segui la skill `submodule-pointer`.
- `.ai-notes/proposta-architettura.md`, `.ai-notes/coordinatore.md`, `.ai-notes/decisioni.md` e `.ai-notes/stai/nuovo-stai.md` li aggiorna il coordinatore: non modificarli. `.ai-notes/stai/` è archivio del porting, salvo i due punti sotto.
- **Codice di STAI**: il codice nuovo o spostato segue lo **stile di STAI** (`.ai-notes/stai/nuovo-stai.md` §7), da leggere prima di ogni compito che tocca STAI; il codice tolto si scrive in `.ai-notes/stai/codice-tolto.md`. Commit che iniziano con «STAI <modulo>: …».
- **Framework** (`shard_runtime/`, `ShardAILoader.lua`, `Shard/`): solo se il compito lo chiede, in commit a parte che iniziano con «Shard …».
- Prima di una PR verso BAR, `.ai-notes/` va tolta dal branch (lo prepara il coordinatore con l'utente, non l'agente).
- Tutto ciò che va nel repository è in inglese: messaggi di commit (anche «Handoff: …»), commenti, nomi, messaggi di log, test. Solo `.ai-notes/` resta in italiano.
- Test con l'engine vero: `.ai-notes/tools/run_engine_tests.sh`; il `PASS` del test runner di BAR non conta. Partite: `.ai-notes/tools/run_engine_game.sh`.
- Strumenti fissati: StyLua 2.5.2 ed EmmyLua 0.24.0 (`emmylua_check`) in `~/.local/bin`, da chiamare con il percorso intero; `lx` è in `/usr/local/bin`. `lx test` riscrive `.emmyrc.json`: ripristinalo, non committarlo.

## Compito attuale

### T70 — prova del movimento delle squadre: FIGHT, tappe, capo e scorta (Opus 5.5, impegno medium)

*Perché opus medio*: logica locale in `AttackTM` con il disegno deciso; i percorsi ci sono già (`PathGM:Path`).

Branch **`sgo1`**. Prima riga dei risultati: il modello usato. **Risultati corti.** Commit «SGO AttackTM: …». Solo `attack_tm.lua`, `attack_b.lua`, la loro spec e gli startscript. È una **prova**: decide come si muoveranno le squadre di `MilitaryTM` (il prossimo modulo, che sostituirà `AttackTM`), quindi niente rifacimenti oltre a quanto chiesto.

**Perché** (letto dal coordinatore nell'engine, `MobileCAI.cpp`, `CommandAI.cpp`, `SelectedUnitsAI.cpp`):
- la velocità di gruppo dell'engine vale solo per gli ordini dei giocatori, non per quelli da Lua;
- **GUARD** su un'unità che si muove: chi è vicino ne prende la velocità (`StartSlowGuard`), chi è lontano va verso la sua posizione prevista; se il guardato è colpito, ATTACK sull'attaccante entro 40 frame; guardato morto → comando finito → `UnitIdle`;
- `UnitIdle` arriva nel frame in cui la coda si svuota; il controllo d'arrivo gira ogni 15 frame; arriva anche se il percorso fallisce;
- FIGHT si ferma su ogni nemico entro gittata + guinzaglio (100 × moveState²): può rallentare;
- **dubbio dell'utente** su capo e scorta: il capo è sempre davanti, la scorta tiene una distanza minima, quindi il capo è isolato e muore per primo. Va misurato.

1. **Tre modi** per andare al bersaglio di un **attacco** (defend e hold come oggi). Parametro in cima, segnato TEMPORARY: `MOVE_MODES = { "fight", "steps", "escort" }`; la squadra SGO i-esima della partita (team id SGO in ordine, con `StrategyAM:IsSGO`) usa il modo `((i - 1) % 3) + 1`. Riga `[SGO move] team=… mode=…` all'avvio.
   - `fight`: come oggi, un FIGHT a tutto il gruppo.
   - `steps`: tappe da `PathGM:Path(mtype, allyId, x, z, goalX, goalZ, OUT, nil, true)` (solo le svolte); MOVE a tutto il gruppo verso la tappa k; si passa alla k+1 quando `STEP_SHARE` (0,8, in cima) dei membri è idle entro `REACHED` della tappa; all'ultima, FIGHT.
   - `escort`: capo = il membro più lento (a parità il più resistente); riceve le tappe come MOVE in coda (shift); gli altri GUARD sul capo con un ordine di gruppo; le unità nuove fanno GUARD sul capo; idle del capo all'ultima tappa → FIGHT a tutti; capo morto → nuovo capo, tappe dal punto del percorso più vicino.
   - Rete di sicurezza: `GOAL_FRAMES` come oggi (il timeout dell'engine negli ordini arriverà con un compito del framework).
2. `AttackB:OwnerIdle` → `AttackTM:Idle(behaviour)`: l'arrivo si decide a evento; il ricalcolo a turni resta solo per minaccia e ritirata.
3. **Misure** (con `STATS`, righe `[SGO move]`), per ogni attacco: modo, unità, lunghezza del percorso, frame dall'ordine all'arrivo (prima unità e 80% entro `REACHED`), dispersione all'arrivo (distanza massima dal centro), perdite in viaggio. Solo per `escort`: distanza fra il capo e la scorta più vicina (nel riepilogo ogni `STATS_FRAMES`), quante volte il capo muore per primo nella sua squadra.
4. **Spec**: `steps` passa alla tappa dopo con la quota di idle; `escort` sceglie il capo più lento, manda i GUARD, sostituisce il capo morto.
5. **Partite**: 2 FFA a 8 su DSD, 30 minuti (`n_dsd8_ffa8.txt` e una copia `n_dsd8_ffa8_b.txt` con le SGO in partenze diverse). Tabella per modo: attacchi, frame all'arrivo per 1000 elmo di percorso, dispersione, perdite in viaggio, capo morto per primo (escort), kill e perdite in metallo del team al minuto 30.
6. Controlli soliti: `lx test` nei due ordini, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.

## Risultati

### T70 (agente locale, 10 dicembre 2026) — verificato dal coordinatore (a campione: modi, capo e scorta, arrivo dagli idle; dati non conclusivi: 4 arrivi su 57 attacchi, ciclo attacco → ritirata confermato nel codice: `chooseAttack` usa la minaccia del blob, `mustRetreat` quella di `ThreatAM` sulla meta)

Modello: **Opus 5.5** (impegno medium).

**Fatto**: commit «SGO AttackTM: …» con i tre modi (`MOVE_MODES`, `STEP_SHARE` 0,8, entrambi TEMPORARY). `AttackB:OwnerIdle` → `AttackTM:Idle`; l'arrivo (tappa o meta di attacco/difesa) è deciso dagli idle entro `REACHED` dall'ultimo ordine di gruppo (`serial`). Il controllo «centro entro `REACHED`» di `isGoalOver` non c'è più. Righe `[SGO move]`: modo all'avvio (sempre), `trip` alla fine di ogni attacco, `summary` ogni `STATS_FRAMES`. Startscript `n_dsd8_ffa8_b.txt` (SGO sui team 1 Armada, 4 Cortex, 7 Legion). Spec: 7 nuovi, quello dell'arrivo rifatto sugli idle.

- **Indice della SGO**: `StrategyAM:IsSGO` conosce solo le SGO della propria alleanza: in FFA tutte avrebbero indice 1. Ho usato `Spring.GetTeamList` + `GetTeamLuaAI == "SGO"` (senza le due funzioni, come negli spec di altri moduli, vale `fight`).
- Le tappe sono le svolte prima della meta; dall'ultima si fa FIGHT. In `escort` il capo riceve un MOVE per svolta (shift dalla seconda); conta solo l'idle del capo **entro `REACHED` dall'ultima svolta**, per non scambiare un idle vecchio (prima che arrivi l'ordine) per un arrivo. Lo stesso per `steps`: contano solo gli idle vicini alla tappa.

| modo | partita | attacchi | arrivati (80%) | frame / 1000 elmo | dispersione | perdite in viaggio | capo morto per primo | kill / perdite del team (unità, min 30) |
|---|---|---|---|---|---|---|---|---|
| fight | a (team 0) | 3 | 0 | – | – | 2 | – | 13 / 72 |
| fight | b (team 1) | 6 | 2 | 377, 339 | 67, 57 | 3 | – | 40 / 52 |
| steps | a (team 2) | 41 | 2 | 438, 566 | 1004, 263 | 20 | – | 41 / 186 |
| steps | b (team 4) | 4 | 0 | – | – | 9 | – | 26 / 82 |
| escort | a (team 3) | 2 | 0 | – | – | 0 | 0 su 0 | 15 / 34 |
| escort | b (team 7) | 1 | 0 | – | – | 4 | 0 su 1 | 23 / 83 |

Escort: distanza capo–scorta più vicina 150 e 167 di media, 227 al massimo (partita a).

- **Le misure non bastano per decidere**: 57 attacchi, 4 arrivati. **Tutte e sei le SGO muoiono prima del minuto 30**: l'ultimo riepilogo con un gruppo è fra i minuti 8 e 18. Kill e perdite sono quindi in unità e non in metallo: la statistica dell'engine non dà il metallo ucciso.
- **Causa dei pochi arrivi** (non toccata, fuori compito): ciclo attacco → ritirata. Es.: team 2, frame 15244–15874, quattro volte di fila sul blob 22. `chooseAttack` prende il blob con `threat=173` (minaccia del blob), poi 63 frame dopo `mustRetreat` vede intorno alla meta `threat_goal` 2519–2784 (ThreatAM) contro 1,5 × 1530: ritirata. Nella partita a ci sono 128 ritirate. Il viaggio finisce prima di arrivare in qualunque modo.
- Controlli: `lx test` 4205 ok, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato. StyLua, luacheck: ok. EmmyLua: nessun avviso sui file toccati. `run_engine_tests.sh`: `RESULT: ok`. Nelle partite nessun errore di SGO (solo quelli soliti dell'engine/grafica). `STATS` torna `false` nel commit.
- **Domanda**: la prova va ripetuta dopo aver allineato `chooseAttack` a `mustRetreat` (stessa minaccia sui due lati)?

### T69 (agente locale, 9 dicembre 2026) — verificato dal coordinatore (bug vero di `MapGM`: il tipo di terreno era letto dal valore del metallo; regola delle àncore rafforzata dall'esecutore, motivata; Isthmus asimmetrico e Asteroid Mines senza mex: aperti)

Modello: **Opus 5.5** (impegno medium).

**Fatto**: commit «SGO MapGM: …» (`a84bad53`) e «SGO ZonesGM: …» (`a298fad6`); startscript `t_zones_asteroid.txt` (4 SGO). Spec: 3 nuovi (due àncore che non si fondono, àncora solo con una squadra entro 145, zona dell'àncora dai mex e non dalla partenza), quello di `BaseZone` rifatto sui mex.

- **TMA20X, causa**: `Spring.GetGroundInfo` restituisce `index, name, metal, …` (l'engine toglie `ix, iz` dallo stack; la documentazione li elenca). `select(3, …)` leggeva il **metallo** come tipo di terreno: quasi ovunque tipo 0, che su TMA20X ferma i kbot → `com` solo sui quadratini col metallo. Correzione in `readSlopes` e `squarePasses`; sonda nell'engine: `0, "Space", 0, 1.25, …`. Lo stub dello spec copiava la documentazione: allineato.
- **Partenze vere**: le AI partono a `GameStart` (`Lifecycle.StartAIs`) e lì `GetTeamStartPosition` dà già le partenze vere (in tutte le prove «N teams» = squadre in partita): nessun rifacimento al primo frame.
- **Raggio di costruzione**: il massimo di `armcom`, `corcom`, `legcom` (145).
- **Regola delle fusioni, più forte di quella chiesta**: non si fondono due zone se la zona avrebbe **mex di due àncore** (entro i loro raggi). Con la sola «due zone con un'àncora» su Isthmus l'àncora 2 restava in 0,06 M: i suoi mex erano in tre zone grezze, due assorbite dalle zone delle àncore 1 e 6 prima che la sua potesse unirsi. Una zona con un'àncora e nessun vicino non si toglie più.
- `BaseZone(x, z)`: entro 145 da un'àncora, la sua zona; altrove la zona coi mex più pesanti entro metà della distanza dalla partenza della mappa più vicina (oltre 145); senza mex la zona sul punto. Seconda risposta: parte del peso dei mex in quella zona.

| mappa | zone terra / mare | choke | partenze in zone diverse | zona di ogni àncora | Init ms |
|---|---|---|---|---|---|
| DSD | 24 / 8 (T68 26 / 8) | 40 | 8 su 8 (T68 2) | **8 crateri**, 0,78–0,91 M | 428 |
| Isthmus | 21 / 17 (19 / 18) | 45 | 8 su 8 (6) | 0,42–12,5 M | 613 |
| DWorld | 30 / 9 (32 / 9) | 44 | 8 su 8 | 1,43–8,29 M | 819 |
| Horus | 13 / 0 (14 / 0) | 15 | 6 su 6 | 3,49–4,96 M | 150 |
| Comet | 24 / 0 (28 / 0) | 46 | 8 su 8 | 0,87–5,63 M | 183 |
| TMA20X | **18 / 10** (0 / 0) | 30 | 8 su 8 | 1,22–6,04 M | 265 |
| Asteroid Mines | 8 / 0 | 4 | 4 su 4 | 1,84–2,11 M | 64 |

- **Isthmus asimmetrico** su una mappa speculare: àncora 1 (7600, 4900) in 0,42 M (i suoi 3 mex), la speculare 2 (4600, 7400) nella zona centrale da 6,85 M. Decide l'ordine delle fusioni: la zona centrale prende per prima i mex di una delle due.
- **Asteroid Mines**: nessun mex letto entro i raggi (`spots=0`), vale la zona alla partenza; non indagato. `sky_isle` non provato.
- Controlli: `lx test` 4198 ok, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato. StyLua e luacheck ok. EmmyLua: solo suggerimenti. `run_engine_tests.sh`: `RESULT: ok`. Nessun errore di SGO nelle partite.

