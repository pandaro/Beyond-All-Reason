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

### T66 — controllo dopo il merge di BAR in `sgo1` (Sonnet 5.5, impegno medium)

*Perché medium*: controlli e confronti meccanici, nessun codice nuovo.

Branch **`sgo1`**. Esegui con **Sonnet 5.5**; prima riga dei risultati: il modello usato. **Risultati corti.**

Il coordinatore ha fatto il merge di `beyond-all-reason/master` in `sgo1` (commit `115ec198`, 170 commit, fra cui «December balance Update» #10121 ed «Extra units balance pass» #10242; 0 conflitti). Cambiano i dati delle unità (`alldefs_post.lua`, `unitdefs_post.lua`, 142 file in `units/`), le config di BARb (`behaviour.json`, `factory.json` di tutti i livelli) e il puntatore di `recoil-lua-library`. Tolti 26 tipi (i lab e i costruttori `*ha*` di arm/cor/leg, più `scavengerbossv5` e `vision_grant`): nessuno è citato in `SGO/`, `STAI/`, `Shard/` o nelle spec.

1. `git pull`, poi `git submodule update --recursive --force` (skill `submodule-pointer`).
2. `lx test` (ordine normale e `--shuffle`), `run_engine_tests.sh`; `.emmyrc.json` ripristinato.
3. **Unità**: elenco grezzo di `ArmyGM` (`DebugEnabled = true` in `ArmyGM:Init`, non committato) su `HEAD` e su `175986b4` (in un worktree), una partita di 1 minuto ciascuna; confronta i due elenchi. Riporta **solo le righe cambiate** (mtype, strato, categoria, `techLevel`, ruolo) e aggiorna quelle righe in `.ai-notes/sgo-unita.md` (con `git add -f`). Controlla anche che ogni nome in `army_lists.lua`, `faction_lists.lua` ed `eco_lists.lua` esista ancora.
4. **Partita**: una FFA a 8 su DSD (`n_dsd8_ffa8.txt`, 30 minuti, velocità massima). Riporta: errori di SGO e del loader, minuto di morte dei comandanti SGO, squadre vive al 30, minuto del lab T2 di ogni SGO. Una riga di confronto con T62/T61b (comandanti morti al minuto 5–8).
5. Se un controllo fallisce per il merge, **fermati e scrivi** prima di correggere: nessuna correzione al codice di SGO senza un compito.

Commit solo di `handoff.md` e `sgo-unita.md` («Handoff: T66 results», «SGO notes: …»).

## Risultati

### T66 (agente locale, 9 dicembre 2026) — verificato dal coordinatore (merge pulito; su DSD le SGO cadono al 14–15 invece di 5–8: bilanciamento nuovo o caso, una partita sola)

Modello: **Sonnet 5.5** (impegno medium).

**Il merge non ha rotto niente.**
- `lx test`: 4186 ok, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato. `run_engine_tests.sh`: `RESULT: ok`.
- **Unità** (`ArmyGM` su `175986b4` e `4b493672`, Legion e `forceallunits` accesi, 1076 → 1049 senza le `_scav`): nessuna riga comune cambia. Il ruolo non esiste più (`army_lists.lua` tolta in `8dcd2cb9`), quindi confronto senza ruolo.
  - Tolte 24: `{arm,cor}ha{ap,apuw,ca,ck,cs,cv,lab,sy,vp}`, `legha{ap,ca,ck,cv,lab,vp}`; `scavengerbossv4_{veryeasy…veryhard}` diventano una sola `scavengerbossv4` (amp, X, T1, attack).
  - **Aggiunte, non tolte** come dice il compito: `scavengerbossv5` (amp, X, T4, attack) e `vision_grant` (veh, G, T1, object).
  - Nomi di `faction_lists.lua` (51) e `army_exceptions.lua` (4): esistono tutti. `eco_lists.lua` non contiene nomi di unità.
- **FFA a 8 su DSD, 30 minuti**: 0 errori di SGO e del loader (le righe «Error» sono di engine, widget e defs in headless).

| squadra | a zero unità (min) | lab T2 |
|---|---|---|
| 0 SGO (Cortex) | 15 | `coralab`, scelto 8,3, iniziato 9,0, finito entro il 10 |
| 2 SGO (Legion) | 14 | nessuno |
| 3 SGO (Armada) | 14 | nessuno |

- Vive al 30: STAI 4, BARb 5, 6, 7 (STAI 1 cade al 22).
- Confronto: le SGO cadono fra il 13 e il 15, contro 4,8–7,7 di T62 e 11–16 della regola della metà (T61b).

### T65 (agente locale, 9 dicembre 2026) — verificato dal coordinatore (a campione: indice e canali corretti; i `.backup` di `BarrierTM` da togliere prima della PR)

Modello: **Sonnet 5.5** (impegno medium).

**Fatto**:
- `luarules/gadgets/ai/SGO/README.md` (nuovo, ~210 righe), i 9 punti del compito.
- `drafts/README.md`: «Files and folders» con `loader/`, `spring_lua/`, `shard_null/` e i file mancanti della radice (`unithandler`, `perceptionhandler`, `tablepool`); tre AI, con il rimando al README di SGO (link `SGO/README.md`, valido quando la guida sarà in `luarules/gadgets/ai/README.md`); tolto l'esempio con `schedulerHST.lua`, che non esiste.

**Controlli** (script non committato: file, link e nomi fra apici inversi): nessun percorso o nome inesistente. Le sole segnalazioni sono suffissi (`AM`, `GM`, `TM`, `hst.lua`, `bst.lua`), la chiave `ShortName` dello start script, il nome del gadget senza estensione e i nomi dell'esempio `MyAI`. `lx test` non eseguito (nessun codice).

**Note**:
- Il widget da riavviare viene da `decisioni.md`.
- In `SGO/` e nelle spec restano `barrier_tm.lua.backup` e `barrier_tm_spec.lua.backup`: non citati, non toccati.

### T64 (agente locale, 9 dicembre 2026) — verificato dal coordinatore (regressione non riprodotta; energia: SGO lenta, 320 al minuto 10 e 980 al 20 su Comet, da discutere con l'eco)

Modello: **Opus 5.5** (impegno medium). 3 commit: `StrategyAM` (ruoli), `BuildersTM` (fusion), `Players`/`EnemyAM` (lab dedotti).

**1. Regressione su Comet: non si riproduce.** È la non determinazione delle partite. Una partita per versione, contro BARb easy:

| versione | lab T2 | esercito (metallo) al 10 / 20 | esito |
|---|---|---|---|
| riferimento `fb6206798d` (prima di T63c) | 10,4 | 2248 / 8844 | vivo al 30 |
| `HEAD` di T63c (`f30554b23b`) | 9,7 | 2980 / 9912 | **vince** al 24,9 |
| T64 | 9,5 | 3744 / — | **vince** al 13,6 |

Con lo stesso codice di T63c il T2 passa da 18,1 a 9,7. Il flag `front` 20 da `enemyNoT2` arriva in tutte e tre le partite (fra il minuto 7,3 e il 9,1) e non ritarda il T2. Nessun ordine urgente. Una causa possibile della partita di T63c era il bug dell'ordine chiuso e ripreso subito, corretto dopo quella partita. Nessuna correzione.

**2. Ruoli dal tipo della lane** (`StrategyAM.Roles`, `StrategyLanes.Overlap`):
- In ordine di distanza dal nemico, un team con una lane propria prende `front` (terra) o `water` (mare).
- Una lane non è propria se è dello stesso tipo di una già presa e: guarda lo stesso nemico, la incrocia, oppure il suo punto medio sta entro `LANE_OVERLAP` (500 elmo) dall'altra.
- Due lane che si toccano solo agli estremi (alleati affiancati, o terra che continua in mare su Isthmus: 267 elmo) restano due.
- I team senza una lane propria prendono `eco`, poi `air`, partendo dal più lontano; dopo, il tipo della loro lane. Se nessun team ha una lane, il più vicino prende `front`.
- **Isthmus 4v4 (1 min)**: team 0 e 1 `front` 100, team 2 e 3 `water` 100. 0 errori.

**3. Fusion avanzata**: solo con almeno `FUSIONS_BEFORE_AFUS` (3) fusion normali finite (`BuildingsTM:CountOf`). Vale anche nel nucleo, perché passa da `tryFusion`.

**4. Lab dedotti** (`Players:madeByLab`):
- **Resuscitata**: ha il rules param `resurrected`, letto quando entra nella LOS (`unit_resurrected.lua`; gli zombie lo mettono a 0).
- **Presa da un altro team**: dopo il frame 0 arriva a `EnemyAM:UnitCreated` già finita. Il loader passa `UnitGiven` come `UnitCreated`, dopo `UnitDead` che la toglie da `GIVEN`.
- Un tipo visto la prima volta senza venire da un lab può ancora dedurre il lab più tardi, da un'unità fatta da un lab.
- Limite: un nanoframe ceduto non costruito conta come fatto da un lab.

**5. Energia, diagnosi** (SGO, partita di riferimento, la sola arrivata al 30; con `HEAD` le stesse cifre al 5 e al 10):

| minuto | carta (`Player`) | edifici (engine) | comandante | costruttori mobili | reddito | convertitori (uso) |
|---|---|---|---|---|---|---|
| 5 | 140 | 140 | 30 | 14 | 184 | 0 |
| 10 | 320 | 320 | 30 | 35 | 385 | 0 |
| 20 | 980 | 980 | 30 | 77 | 1087 | 0 |
| 30 | 8050 | 8050 | 30 | 42 | 8122 | 280 (5 conv.) |

- La carta coincide con l'energia fatta dagli edifici. Reddito = edifici + comandante (30) + costruttori mobili (14–91).
- I convertitori non toccano il reddito: la loro energia sta nelle spese.
- Su Comet il vento non pesa: la media della carta coincide col valore vero.

**Controlli**:
- `lx test` 3715 ok, 0 falliti, 1 pending, nell'ordine normale e con `--shuffle`.
- StyLua ok; `luacheck` 0/0 nei 9 file.
- EmmyLua: nessun warning nuovo nei file toccati. Il warning di `tactic_t2_spec.lua:428` c'era già.
- `run_engine_tests.sh` `RESULT: ok`. Sonde e worktree tolti.

### T63c (agente locale, 9 dicembre 2026) — verificato dal coordinatore (domande: 1 il tipo della lane decide front o water, in T64; 2 ok; 3 sì, in T64: il T2 di Comet da 9,1 a 18,1 e la sconfitta sono da spiegare)

Modello: **Opus 5.5** (impegno high).

**Fatto** (8 commit + 1 di T63c.0 già spinto): `strategy_lanes.lua` (simmetria), `tactic_roles.lua` e `tactic_orders.lua` (nuovi), `tactic_tm.lua`, `tactic_t2.lua`, `economy_tm.lua`, `static_tm.lua`, `builders_tm.lua`, `labs_tm.lua`, `composition_tm.lua`, `behaviours.lua`; spec `tactic_roles_spec.lua` (12 prove) e `strategy_am_spec.lua`.

**Scelte**:
- **Simmetria**: `FACING_TOLERANCE` 1000. Con 300 su Isthmus vale solo il centro: l'errore della diagonale è 802, perché le immagini dei team 6/7 cadono su partenze non prese. Senza trasformazioni valide vince quella con l'errore minore.
- **Profili**: pesi di partenza = generalist. front: army/attacco 1,3, difesa 1,2, lab:t2 2. air: lab:role 2, batch esercito 1,3, scout 1,2, difesa 0,8. eco: mex/energia/buildpower 1,2, fusion 1,3, lab:t2 3, costruttori 1,3, esercito 0,6. water = front + lab:role 2. Le flag si leggono solo quando cambia `StrategyAM:FlagsVersion(team)`: TacticTM non può ricevere eventi dall'ambito ally. Così il controllo costa un confronto per turno.
- **Lab di ruolo**: `LAB_MIN` 30 per front/air/water; sotto la soglia, torri del ruolo (una ogni 10 punti di flag). Esercito diviso con `labRoleQuota`: metallo fatto per tipo di lab (dimezzato ogni 2700 frame) diviso la quota delle flag.
- **Drastica**: non scatta alla prima lettura (`ROLE_SHARE` 100 parte già da 100). Resta l'ultimo lab che fa costruttori, altrimenti il team resterebbe senza.
- **Urgente**: `EconomyTM:Blocked()` è vero finché l'edificio non è iniziato e poi finché `metallo + reddito·20 s < costo rimasto`. Mentre è vero: le opzioni non-esercito hanno punteggio 0, i lab aspettano, i costruttori liberi aiutano l'edificio. Chi sta già costruendo finisce il suo lavoro. Se nessun nostro costruttore lo sa fare, non blocca niente.
- **Intrusion** = edificio con `seismicDistance > 0` (rivelatore sismico: trova chi si muove nascosto). L'antiaerea la eseguo solo con torri, non con unità dei lab. Gli sperimentali restano aperti.
- **Regalo**: raggiungibilità con `MapGM:Reachable`, dal lab alla partenza dell'alleato e dalla partenza al mex: le stesse reti di mobilità dei costruttori, senza costo di path. Il trasferimento passa da `GameCMD.SHARE_UNIT` sul relay; `cmd_share_unit.lua` (synced) chiama `Spring.TransferUnit`. Se dopo 90 frame il costruttore è ancora nostro, lavora per noi.

**Isthmus 4v4** (30 min, nessun vincitore, 0 errori SGO/loader). Simmetria: diagonale per entrambe le alleanze (centro 63/8391, diagonale 802/7707; x, z e antidiagonale oltre 3900).

| team | lane | di fronte | flag |
|---|---|---|---|
| 0 SGO | terra 6796,6985→5485,5412 | 1 | front 100 |
| 1 SGO | terra 5485,5412→6796,6985 | 0 | front 100 |
| 2 SGO | **mare** 5317,5619→220,46 | 5 | eco 100 (front 20/eco 80 da 8,3 a 17,5 min) |
| 3 SGO | **mare** 6917,6620→11960,12242 | 4 | eco 100 |
| 4/5/6/7 BARb | mare | 3/2/5/4 | — |

- **Lab**: role=front all'avvio per 0 e 1, di nuovo per 0 al minuto 13,9 (aveva perso il lab). Al minuto 30: team 0 nessuno, team 1 coralab, team 2 nessuno, team 3 coralab+corlab.
- **Ordini**: chiusi con `Close`:
  - defence:ground: team 0 a 9,5 e 14,0; team 2 a 9,9 e 13,9; team 1 a 10,6, 20,1, 27,1 e 28,0; team 3 a 22,3, 26,8 e 29,2;
  - intrusion: team 1 a 23,3 (corsd);
  - aperti: shield del team 1 (iniziato a 28,1), raid (fuori). antiair hold da 10 min.
  - Nessun urgente in partita.
- **Regali**: 2→4 (10,3), 2→6 (11,6), 0→4 (12,8), 1→3 (16,2), 1→5 (16,5), 1→7 (17,0).
- **Drastiche**: 1, eco del team 2 a 17,5 min (reclaim=none: il lab era già perso).

**Difetti trovati in partita e corretti dopo** (non rigiocato, per i token):
- **Doppio regalo** al team 4: ora si salta chi ha già un'unità T2 (`CARD.level ≥ 2`).
- **Ordine chiuso ripreso nello stesso frame** da un costruttore libero (un secondo corsd): ora `watchOrders` gira subito dopo `Close`.

Spec per entrambi.

**Stalli** (secondi di stallo metallo/energia nei 30 min) **e mex** (a 5/10/20/30 min). Riferimento = `HEAD` senza T63c, stessa partita:

| team | T63c mex | T63c stallo M/E | rif. mex | rif. stallo M/E |
|---|---|---|---|---|
| 0 front | 5/7/8/0 | 41/149 | 5/2/3/1 | 45/170 |
| 1 front | 6/7/10/9 | 233/222 | 3/4/6/9 | 89/140 |
| 2 eco | 7/14/5/0 | 0/628 | 5/8/10/5 | 641/813 |
| 3 eco | 5/10/11/19 | 419/195 | 8/13/11/14 | 0/449 |

Con eco 100 l'espansione sale (team 2: 14 mex al minuto 10; team 3: 19 al minuto 30). Lo stallo di metallo del team 3 viene dalla spesa (quota eco 0,8 su molti cantieri), non dal reddito. Il team 2 (esercito 0,1) ha perso la base al minuto 20, sul lato attaccato. Le partite non sono deterministiche: un confronto solo.

**Comet 1v1** (30 min):
- simmetria nel centro (errore 22), generalist 100; front 20/generalist 80 dal minuto 14,8 (`enemyNoT2`);
- lab T2 finito al minuto 18,1; nessun nucleo;
- **persa contro BARb easy al minuto 24,4**, 0 errori;
- non ho rifatto il riferimento T57c: da verificare se è una regressione.

**DSD FFA** (1 min): generalist 100 per i 3 SGO, 0 errori. Scelta la diagonale (centro 36/4089, diagonale 725/2643), lane di terra.

**Tempi** (Isthmus, 4 team, 30 min; somma / picco):

| gestore | somma | picco |
|---|---|---|
| `RoleLab` | 51 ms | 2,0 ms (`ChooseLab`/`LabSite`, ogni 900 frame) |
| `watchOrders` | 43 ms | 0,03 ms |
| `Blocked` | 38 ms (183k chiamate) | 0,03 ms |
| `INPUTS.orders` | 26 ms | — |
| `watchRoles` | 9 ms | 0,06 ms |
| `OrderWeight` | 8 ms | — |
| `Urgent` | 7 ms | — |
| `labRoleQuota` | 6 ms | — |
| `watchGift` | 4 ms | — |

**Controlli**:
- `lx test` 3711 ok, 0 falliti, 1 pending, nei due ordini; `.emmyrc.json` ripristinato.
- StyLua ok; `luacheck` 0/0 in 15 file; EmmyLua 0/0 nei file toccati.
- `run_engine_tests.sh` `RESULT: ok`.
- Sonde tolte.

**Domande**:
1. Su Isthmus le lane in mare toccano ai team eco (2, 3), quindi nessun water: i ruoli danno front/water solo al team più vicino. Water va al team con la lane in mare anche se è lontano?
2. `FACING_TOLERANCE` 1000 sceglie la diagonale anche su DSD: il centro ha errore minore, ma il nemico più lontano. Va bene?
3. Comet persa a 24,4: rifaccio il riferimento?

### T63b (agente locale, 9 dicembre 2026) — verificato dal coordinatore (domande: 1 lane con la simmetria globale e le diagonali, in T63c; 2 `ROLE_SHARE` 100 resta, la difesa la dà il profilo eco; 3 sì, `Close` in T63c)

Modello: **Opus 5.5** (impegno high).

**Fatto** (4 commit):
- **0. `players.lua`**: scaglioni assoluti, `ENERGY_FIRST` 500 e poi raddoppi (`TierOf`); scaglione 0 sotto 500. Confronto con `TierDifference(a, b)`: `nil` se uno dei due è a 0. Tolte media, `ratio` e isteresi: i confini non si muovono più, e l'energia (degli edifici) cambia solo quando un edificio finisce o muore, sempre di tutta la sua energia. Lo sfarfallio veniva dalla media degli altri, che oggi non c'è più. `EVENT_LINES` spento; lo accende la modoption `sgo_event_lines = 1` nel `[MODOPTIONS]` dello startscript, aggiunta a `s_events_isthmus.txt`. Comet senza modoption: 0 righe `[SGO event]`.
- **Dati in più per lo stratega** (commit a parte):
  - gli eventi `class` dicono dov'è l'unità;
  - classe nuova `antiair`;
  - `CARD.BIG[tipo]`;
  - `metalHeld` degli alleati, letto da `AlliesAM` al suo giro;
  - `unknownHit` dice il team colpito e il punto; `bigDamage` ricevuto dice il tipo dell'attaccante.
- **`EnemyAM`**: la lista dei cluster si rifà prima dell'evento. Difetto trovato in partita: l'ordine `raid` si chiudeva nello stesso frame.
- **`StrategyAM`**: `strategy_am.lua`, `strategy_lanes.lua` (geometria), `strategy_reactions.lua` (tabella `EVENTS`/`STATES`).
  - `Players:AddEvent` chiama `StrategyAM:PlayerEvent`.
  - La morte di un team si legge da `UnitDead` più `isDead` dell'engine: non c'è un call-in `TeamDied`.
  - Interfaccia: `Flags`, `Lane`, `Orders`, `Facing`.
  - Canale 8; righe `[SGO strategy] lane/flags/react/close/dead`.

**Scelte**:
- **Somma 100**: una flag prende punti dalle altre in proporzione; gli arrotondamenti vanno ai resti maggiori. Così il mix delle altre resta uguale e una flag a 0 resta a 0; se le altre sono tutte a 0, i punti vanno a generalist. Le flag temporanee si ricalcolano ogni volta dalla base più le righe attive: nessuna deriva.
- **`ROLE_SHARE` 100**: il ruolo iniziale vale 100, come negli esempi dell'utente («eco 100 = solo eco»).
- **Ruoli**: i team SGO in ordine di distanza dal nemico di fronte. Il più vicino prende front (water se la sua lane è in mare); dal più lontano, eco, poi air, poi gli altri front. Gli alleati non SGO non prendono posti: con un lab aereo coprono air. I ruoli si rivedono alla morte di un team o al lab aereo di un alleato non SGO.
- **Nemico di fronte**: si provano i riflessi nel centro, in x e in z. I riflessi che cadono entro `FACING_TOLERANCE` 300 elmo dal migliore valgono uguale, e fra loro vince il nemico più vicino alla partenza. Senza questa regola, una mappa simmetrica in due modi dà il nemico in diagonale.
  - Isthmus: centro (88 elmo dal nemico; diagonale 360; x e z oltre 2500).
  - Comet: centro (7389,5325 ↔ circa 817,801).
  - DSD: centro.
- **Lane**:
  - un alleato è «di lato» se è più spostato di lato che in avanti; altrimenti non divide il fronte;
  - `LANE_MAX` 3000 (1500 per lato, circa il fronte di un giocatore su mappe da 8–16);
  - punti ogni 64 elmo; il tipo è quello della maggioranza dei punti; la lane finisce all'ultimo punto del suo tipo prima di uno dell'altro tipo, e gli ostacoli non la fermano;
  - in mare la lane arriva fino al bordo.
- **Ordini**: livelli `urgent`/`high`/`normal`/`hold` (hold = non crescere oltre il minimo). Una chiave per team; i grandi progetti hanno una chiave per alleanza. Si chiudono da soli solo dove lo stratega lo sa:
  - antinuke: l'alleanza ne ha uno;
  - raid sul cluster: il cluster è sparito;
  - grande progetto: ce n'è uno in più del suo tipo;
  - hold: la condizione non regge più.

  Gli altri restano aperti.
- **`ecoCluster`**:
  - `raid` se è entro `RAID_DISTANCE` 3000 dalla nostra partenza più vicina;
  - altrimenti `bomb` se un SGO ha air;
  - altrimenti `lrpc` se un SGO di livello 2 lo ha in portata (la portata più corta fra gli LRPC);
  - altrimenti `raid`.
- **`defence`**:
  - attaccante aereo → `antiair`;
  - LRPC o gittata ≥ `LONG_RANGE` 1100 → `shield`;
  - nave, sottomarino o arma solo S → `naval`;
  - il resto → `ground`.
- **Metallo fermo**: `StrategyAM` (ambito ally) non può leggere `TacticTM` (ambito team): le dipendenze vanno solo verso l'alto. Lo legge quindi `AlliesAM` dall'engine, istantaneo (non la media di 2 minuti).
- **Grandi progetti**: si aprono quando l'energia degli edifici di tutta l'alleanza arriva allo scaglione `BIG_TIER` 5 (≥ 8000) e un SGO ha `metalHeld` ≥ 0,5. Tipo: quello che l'alleanza ha meno fra lrpc, experimental e nuke. Vanno al team eco, altrimenti al più lontano. L'antinuke passa fuori turno.
- **«Nessuna aria da 10 minuti»**: l'ultima aria nemica vista si aggiorna a ogni evento di `EnemyAM` con `AirMetal() > 0` o classe aerea. Nessun timer.

**Isthmus 4 contro 4** (30 minuti, nessun vincitore, 0 errori; 207 righe `[SGO event]`):

| team | partenza | di fronte | lane |
|---|---|---|---|
| 0 SGO | 7600,4900 | 1 | 6796,6985 → 5485,5412 |
| 1 SGO | 4600,7400 | 0 | 5485,5412 → 6796,6985 |
| 2 SGO | 7400,1200 | 3 | 6966,6377 → 5233,5922 |
| 3 SGO | 4800,11100 | 2 | 5233,5922 → 6966,6377 |
| 4 BARb | 11600,5000 | 5 | 6469,7590 → 5860,4709 |
| 5 BARb | 730,7300 | 4 | 5860,4709 → 6469,7590 |
| 6 BARb | 7955,2412 | 7 | 6874,6511 → 5667,5920 |
| 7 BARb | 4300,9880 | 6 | 5322,5752 → 6529,6342 |

Tutte di terra, tutte con il riflesso nel centro. Flag iniziali: 0 e 1 front 100; 2 e 3 (i più lontani) eco 100. Unico cambio: team 3 front 20 / eco 80 dal minuto 8,3 (`enemyNoT2`), di nuovo eco 100 al minuto 11,1 (il nemico ha mostrato T2).

| reazione | minuto | effetto |
|---|---|---|
| unknownHit | 4,6 / 5,0 / 5,5 / 5,9 | defence:ground ai team 1, 0, 3, 2 |
| invisible (stealth) | 7,6 / 9,0 | intrusion ai team 0, 1 |
| enemyNoT2 | 8,3 / 10,6 | front+20 ai team 3, 0 (il team 0 è già a 100: nessun effetto) |
| noEnemyAir | 10,2 / 10,6 | antiair hold ai 4 team SGO (nessun aereo nemico in tutta la partita) |
| ecoCluster | 14,1 / 21,9 | raid al team 0 (con il difetto, già corretto: chiuso subito, poi riaperto da «grown») |

Ordini aperti: al minuto 10 defence:ground su tutti e 4, più intrusion su 0 e 1; al 20 e al 30 gli stessi più antiair:hold, e al 30 anche raid sul team 0. **Grandi progetti: nessuno**: l'energia degli edifici dell'alleanza 0 al minuto 30 è circa 3650, scaglione 3, sotto `BIG_TIER` 5 (la stessa poca energia da edifici già vista in T63a).

**Comet 1 contro 1** (1 minuto): generalist 100, lane 3269,4276 → 4938,1851 (centro). **DSD FFA** (1 minuto): i 3 SGO generalist 100, lane dal centro (2↔3, 0↔1), 0 errori.

**Tempi** (`GetTimerMicros`):
- Init: Isthmus 0,21–0,23 ms per alleanza (di cui lane 0,15–0,16); Comet e DSD 0,08–0,10.
- `PlayerEvent`: 118 e 88 chiamate, somma 5,5 e 4,1 ms, picco 0,28 ms.
- `UnitDead`: 1214 chiamate, somma 1,0 e 2,6 ms, picco 0,016 ms.

**Controlli**:
- `lx test` 3697 ok, 0 falliti, 1 pending, nei due ordini; `.emmyrc.json` ripristinato.
- StyLua ok; `luacheck` 0/0 in 11 file.
- EmmyLua: 0 warning e 0 errori nei file toccati (i 15 errori del repo sono altrove).
- `run_engine_tests.sh` `RESULT: ok`.
- Sonde e gadget di prova tolti.

**Domande**:
1. **Lane su mappe simmetriche rispetto al centro** (Isthmus): il punto a metà fra una partenza e il suo riflesso è sempre il centro. Le 4 lane passano tutte di lì, tutte di terra e sovrapposte: niente lane in mare, quindi niente `water`, e il disegno dell'utente (2 navali + 2 di terra) non esce. Proposta: centrare la lane sulla proiezione della propria partenza sulla linea del fronte fra le due alleanze (la bisettrice fra i loro baricentri), e usare il nemico di fronte solo per la direzione.
2. `ROLE_SHARE` 100, o un resto a generalist (per esempio 80/20) perché un eco 100 non resti senza difesa?
3. Gli ordini senza `done` (defence, intrusion, sweep, antiair) restano aperti finché qualcuno li chiude: T63c avrà un `Close(team, key)`?

### T63a (agente locale, 9 dicembre 2026) — verificato dal coordinatore (le tre domande vanno all'utente; SGO con poca energia da edifici: al compito sull'eco)

Modello: **Opus 5.5** (impegno medium).

**Fatto**: tre commit, uno per modulo. **`players.lua` (nuovo)** è la classe base `Players = class(Module)` da cui derivano `EnemyAM` e `AlliesAM`; non è un modulo caricato. Contiene la scheda, gli eventi e gli scaglioni, in comune fra i due moduli. Parametri in cima ai file, tutti `TEMPORARY`. Tutto avviene a eventi: los, UnitCreated, UnitBuilt, UnitDead, UnitDamaged. Non ci sono timer nuovi: il reddito degli alleati si legge nel giro di conto che `AlliesAM` già fa.
- **Scheda** (`Player(team)`): `LABS[chiave]` = {kind, level, state deduced/started/finished, alive}, `level`, `CLASSES[classe]` = frame, `bigProjects`, `ECO[eco]`, `energy`, `energyTier`, `ratio`; degli alleati anche `income` (esatto).
- **Come si riconosce** (campi di `ArmyGM`, non nomi):
  - tipo di lab: l'`mtype` più frequente fra le unità mobili dei suoi `BUILDS` (bot/spider → bot, veh, hov, air, shp/sub → naval, amp);
  - livello: `floor(techLevel)` limitato a 1..3;
  - lab dedotto: dai `BUILDS` di tutte le fabbriche, unità → lab, e solo se tutte le fabbriche che la fanno hanno la stessa chiave; niente deduzione da unità di un altro lato (resuscitate o prese);
  - grande progetto: `category == "nuke"`, `antiNuke`, `isLRPC`, edificio armato (o con arma a comando) sopra `BIG_PROJECT_METAL` 3000 (le torri T1/T2 costano meno), unità mobile armata di livello 3;
  - eco, livello ≥ 2: fusion (`category fusion`), avanzata se `energyMake ≥ ADVANCED_FUSION_ENERGY` 2000 (fusion 750–1200, avanzate ≥ 3000), convertitore avanzato, mex2;
  - classi: T2, T3, mine (`category mine`), cloak (`canCloak`, non il comandante), stealth (non le mine); armedAir, bomber, ship, sub **solo per le unità mobili** (le tidal hanno `mtype` sub).
- **Energia**: quella degli **edifici finiti e vivi**, per alleati e nemici: tutti quelli degli alleati, quelli visti dei nemici; vento alla media, `tidalGenerator × Game.tidal`. Con il reddito vero gli scaglioni sfarfallavano (vento, stalli), e così si confrontano grandezze simili. Il reddito esatto resta in `income`. Scaglione = energia / media degli altri giocatori noti (con energia > 0 almeno una volta), `ENERGY_TIERS` {0,5; 0,8; 1,25; 2}, isteresi `TIER_MARGIN` 5 %.
- **Eventi** (`Events(from)` → lista riusata e ultimo `seq`; anello `MAX_EVENTS` 256): `lab`, `tier`, `class`, `bigProject` (placed/seen/finished), `eco` (il primo di ogni tipo), `energyTier`, `ecoCluster` (new/grown: zona di `ZonesGM`, `ECO_CLUSTER_METAL` 1500, `ECO_CLUSTER_GROWTH` 1,5; `EcoClusters()`), `unknownHit` (uno per **tipo** d'attaccante e team: per unità erano 314 in una partita), `bigDamage` (unità disarmate, `BIG_DAMAGE_METAL` 1000 in `BIG_DAMAGE_WINDOW` 900 frame, received in `AlliesAM`, dealt in `EnemyAM`). Riga `[SGO event] <kind> team <n> ally=<a> frame=<f> <dati>` (`EVENT_LINES = true`); ogni alleanza ha i suoi moduli, quindi lo stesso fatto può comparire una volta per alleanza.
- File: `SGO/players.lua` (nuovo), `enemy_am.lua`, `allies_am.lua`, `damage_am.lua`; spec dei tre moduli, `spec/support/sgo_ally.lua` (campi e unità finte, `Team()`, `Echo`, `IsUnitInLos`, `GetTeamResources`), `control_am_spec.lua` (`ZoneAt`/`CellZone` finti). Startscript `.ai-notes/tools/startscripts/s_events_isthmus.txt`.

**Partita** (Isthmus 4v4: team 0–3 SGO, 4–7 **BARb medium**; partenze 0↔1, 2↔3, 4↔5, 6↔7 simmetriche rispetto al centro; 30 min, nessun vincitore; 0 errori del loader e di SGO). Servite 5 partite: le prime due hanno trovato i difetti già corretti sopra, la terza e la quarta sono finite al minuto 26 e 24. I numeri sono della quinta.

| evento | n | primo (min) |
|---|---|---|
| energyTier | 186 | 0,7 |
| unknownHit | 70 | 2,8 (armflash) |
| lab | 60 (13 dedotti, 19 iniziati, 28 finiti) | 0,9 |
| bigDamage | 45 (25 ricevuti, 20 inflitti) | 6,5 |
| class | 17 (T2 11, stealth 4, cloak 2) | 3,9 |
| eco | 14 (mex2 9, afusion 3, fusion 1, aconverter 1) | 11,1 |
| tier | 11 | 8,9 |
| ecoCluster | 11 (7 nuove, 4 cresciute) | 11,8 |
| bigProject | 2 (silo, antinuke: piazzati) | 29,8 |

Scheda di `EnemyAM` (alleanza 0) al minuto 30 contro le unità vere:

| team | scheda | vero |
|---|---|---|
| 7 BARb | vehicle1 finito 1, vehicle2 dedotto; T2; eco nessuna; energia 130 | vehicle1 e vehicle2 finiti; T2; 1 grande progetto; aconverter 2, mex2 4; reddito 1379 |
| 5 BARb | bot1 finito, bot2 dedotto, **vehicle1 dedotto**; T2, stealth | bot1, bot2; T2, stealth; 1 grande progetto; mex2 7; reddito 1543 |
| 3 SGO | bot2 finito, bot1 morto; T2; mex2 2; energia 260 | bot2; T2; afusion 1, fusion 1, mex2 12; reddito 5297 |

La scheda dice il vero, ma vede poco: l'alleanza 0 al minuto 30 è quasi distrutta, e della base nemica vede solo i margini. Due lab «vehicle1» dedotti a team che non li hanno (team 5 da corgator, team 4 da armjanus): sono unità del loro stesso lato, probabilmente resuscitate da relitti di un alleato (hanno rez bot) o lab persi prima. Il controllo del lato non le esclude.

Scaglioni (energia degli edifici; `t:scaglione`). A1 = `AlliesAM` dell'alleanza 1, esatto; E0 = `EnemyAM` dell'alleanza 0, stimato:

| min | A0: 0 / 2 / 4 / 6 | A1: 1 / 3 / 5 / 7 | E0 vede 1 / 3 / 5 / 7 | E1 vede 0 / 2 / 4 / 6 |
|---|---|---|---|---|
| 10 | 1 / 5 / 4 / 5 | 1 / 5 / 3 / 5 | 1 / – / 1 / 3 | 1 / – / – / 1 |
| 20 | 1 / 1 / 5 / 4 | 1 / 5 / 4 / 4 | 1 / 5 / 1 / 3 | 1 / 1 / 1 / 1 |
| 30 | 1 / 1 / 1 / 1 | 1 / 5 (4600) / 4 / 3 | 1 / 5 / 3 / 5 | 1 / 1 / 1 / 1 |

I team SGO 0 e 1 sono a energia ~0 già al minuto 10: SGO fa poca energia da edifici; da guardare in un compito sull'eco. I 186 cambi di scaglione sono circa 6 per scheda in 30 minuti (16 schede), 63 nei primi 5 minuti, quando i valori sono piccoli.

**Costo** (punto D; gestori nuovi delle 6 istanze: `seePlayer`, `UnitBuilt`, `UnknownHit`, `unitGone`, `UnitCreated`, `UnitDead`, `RefreshAllTiers`, `bigDamage`): **101 ms in 30 minuti**, al massimo 5,9 ms in un minuto, picco di una chiamata 0,72 ms, 140 825 chiamate.

**Controlli**: `lx test` **3670 ok**, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato; StyLua ok; `luacheck` 0/0 in 9 file; EmmyLua 0 warning e 0 errori nei file toccati (i 15 errori del repo sono altrove); `run_engine_tests.sh` `RESULT: ok`. Sonde e gadget di prova tolti.

**Domande**:
1. `EVENT_LINES` è acceso nel commit, come chiede il compito: lo lascio acceso anche nelle partite normali?
2. Va bene usare l'energia degli edifici al posto del reddito vero per gli scaglioni degli alleati? Il reddito resta in `income`.
3. I primi minuti danno molti `energyTier` (63 nei primi 5 minuti). Serve una soglia minima di energia prima di confrontare?

### T57c (agente locale, 8 dicembre 2026) — verificato dal coordinatore (controlli ridotti su richiesta dell'utente: shuffle, EmmyLua e run_engine_tests da rifare al prossimo compito; domande all'utente)

Eseguito con **Opus 5.5**. **Nota: l'utente ha chiesto a metà compito di stringere i test per restare nel budget di token.** Per questo: una sola partita su DSD, EmmyLua non rifatto dopo le ultime correzioni (l'ultimo giro: 0 warning nuovi nei file toccati, dopo le correzioni dei `DEFS`), `lx test` solo nell'ordine normale alla fine (un giro con `--shuffle` prima è caduto solo per la sonda temporanea), niente `run_engine_tests.sh`, comandanti morti non misurati.

**Fatto** (5 commit):
- `TacticTM`:
  - `METAL_HELD` (held 0,3→0,6 **e** surplus 1,05→1,3);
  - redditi di `lab:t2` morbidi (soft 8→14 e 150→300, floor 0,7), peso 2,5;
  - `baseDanger` al più `BASE_DANGER_MAX` = 10, anche senza forza;
  - nuclei ADVANCED (`tactic_t2.lua`): `watchNuclei` apre un nucleo di EcoAM a ogni turno, se c'è un costruttore T2, il metallo è fermo (≥ `NUCLEUS_HELD` 0,5), quelli aperti sono pieni e sono meno di `MAX_ADVANCED` (2);
  - passi del nucleo: fusion nelle A (`NUCLEUS_FUSIONS` 1), poi la N piena di nano, poi i convertitori nelle C, poi pieno;
  - input `nucleusStep/Fusion/Nanos/Converters`; opzione nuova `nucleus:nano` (peso 0,9, pending 2, energyLevel 0,25→0,35); `fusion` vale anche con `nucleusFusion`, `aconverter` solo con `nucleusConverters`;
  - righe `[SGO t2]` `nucleus` (open/full/again/lost), `nano`, `fusion`, `aconverter`.
- `BuildingsTM`: `InNucleus` e `PlaceInNucleus`. Le celle A e C di un nucleo si aprono solo per fusion e convertitori avanzati. Tolte le lettere ADVANCED da `NUCLEUS_LETTERS`.
- `BuildersTM`:
  - `tryFusion`: la fusion avanzata se il costruttore la sa fare, l'energia serve e non ce n'è già una in costruzione, altrimenti la fusion; nelle A dei nuclei aperti, altrimenti come prima;
  - `tryNucleus` per le nano e i convertitori.
- `FactionLists`: `afusion` (armafus, corafus, legafus).
- `LotsGM` (non chiesto, necessario): i costruttori che fanno l'estrattore del livello del laboratorio vengono prima. Il coralab faceva solo `corfast`, che non costruisce né moho né fusion.

**Scelte e perché** (dalle partite su Comet):
1. Metallo: con l'«or» il T2 partiva sul surplus di rumore (1,06) con lo stoccaggio vuoto (punteggio 0,05, minuto 6). Il laboratorio da 2600 di metallo con un reddito di 7,6 non è mai finito e SGO è crollato. All'inizio il metallo iniziale dà held 0,89 con surplus 0,4. Per questo è un «and».
2. Peso 2,5: con il metallo fermo `lab:t2` vale 1,2–2,4 e supera gli altri (massimo 1,0–1,2) nei minuti 7–11.

**Spec**: 5 casi nuovi in `tactic_t2_spec.lua` (18 in tutto), 1 in `lots_gm_spec.lua`; aggiornati 2 casi di `lab:t2` e il `before_each` di buildpower di `builders_tm_spec.lua`. `lx test`: 3651 ok, 1 pending. StyLua e luacheck: 0/0.

**Partite** (startscript nuovo `r_sgo_vs_barb_easy_comet.txt`; sonde temporanee, tolte):

| | lab T2 (punteggio) | costruttori T2 | mex T2 | fusion | nano nella N | conv. avanzati | nuclei | esito |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Comet, ultima versione | min 9,1 (1,16), pronto al 13,6 | 2 corack | 6 | corafus + 2 corfus (dal 18,7) | 16 (al 27,3) | 0 (passo raggiunto al 28) | 1 (aperto al 14,5, perso al 29,7) | SGO sconfitto al 29,8 |
| DSD FFA a 8 | team 0 al 6,5 (1,57); mai finito | 0 | 0 | 0 | 0 | 0 | 0 | 3 SGO vivi al 30 |

- Comet, versioni intermedie: (1) «or» → crollo, sconfitta al 18,6; (2) costruttori corfast → fusion bloccata 16 minuti con 7000 di metallo; (3) fusion avanzata unica in costruzione → passo fusion bloccato dal 22 al 30, 17 moho, nessuna sconfitta.
- Metallo fermo fra i minuti 7 e 11: Comet sale da 350 a 2000 (stoccaggio pieno dal 9), come in T57b. Il T2 lo usa solo dal 13–14: fino al 30 lo stoccaggio resta pieno (7000–14000).
- Metallo fermo su DSD: team 0 held 0,45–0,82, metallo ~600–1260; team 2 da 600 a 3285 (surplus 2) ma `baseDanger` = 10 (nessuna forza), quindi veto sul T2; team 3 da 250 a 570.
- `TacticTM` (sonda): Comet 0,38–0,61 ms in media, al più 3; DSD 0,94–1,22 ms in media, al più 7.
- Errori dell'AI: nessuno.

**Domande**
- Il nucleo è lento: la fusion avanzata impiega più di 10 minuti con 1–2 corack, e le nano aspettano l'energia. Faccio aiutare la fusion del nucleo dai costruttori T1, oppure solo fusion normali nel nucleo?
- Su DSD il team 2 tiene 3000 di metallo, ma il veto viene da `baseDanger` = 10 perché non ha un esercito. Senza forza deve contare come pericolo?
