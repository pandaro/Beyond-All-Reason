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
- `.ai-notes/proposta-architettura.md`, `.ai-notes/coordinatore.md` e `.ai-notes/stai/nuovo-stai.md` li aggiorna il coordinatore: non modificarli. `.ai-notes/stai/` è archivio del porting, salvo i due punti sotto.
- **Codice di STAI**: il codice nuovo o spostato segue lo **stile di STAI** (`.ai-notes/stai/nuovo-stai.md` §7), da leggere prima di ogni compito che tocca STAI; il codice tolto si scrive in `.ai-notes/stai/codice-tolto.md`. Commit che iniziano con «STAI <modulo>: …».
- **Framework** (`shard_runtime/`, `ShardAILoader.lua`, `Shard/`): solo se il compito lo chiede, in commit a parte che iniziano con «Shard …».
- Prima di una PR verso BAR, `.ai-notes/` va tolta dal branch (lo prepara il coordinatore con l'utente, non l'agente).
- Tutto ciò che va nel repository è in inglese: messaggi di commit (anche «Handoff: …»), commenti, nomi, messaggi di log, test. Solo `.ai-notes/` resta in italiano.
- Test con l'engine vero: `.ai-notes/tools/run_engine_tests.sh`; il `PASS` del test runner di BAR non conta. Partite: `.ai-notes/tools/run_engine_game.sh`.
- Strumenti fissati: StyLua 2.5.2 ed EmmyLua 0.24.0 (`emmylua_check`) in `~/.local/bin`, da chiamare con il percorso intero; `lx` è in `/usr/local/bin`. `lx test` riscrive `.emmyrc.json`: ripristinalo, non committarlo.

## Compito attuale

### T64 — rifinitura dei moduli che decidono (Opus 5.5, impegno medium)

*Perché medium*: correzioni piccole su moduli che ci sono, più una regressione da trovare. **Compito breve e poco costoso** (utente): niente lavoro oltre i punti, risultati corti.

Branch **`sgo1`**. Solo `SGO/` e i suoi spec. Commit per modulo. Parametri in cima ai file. Tutto a eventi. Esegui con **Opus 5.5**; prima riga dei risultati: il modello usato.

1. **Regressione su Comet** (domanda 3 di T63c): in T57c il lab T2 era al minuto 9,1 e SGO viveva fino al 30; in T63c il lab T2 è al 18,1 e SGO perde al 24,4 contro BARb easy. Gioca **una** partita di riferimento (il commit prima di T63c, `git worktree` per non toccare il branch) e **una** con `HEAD`; trova la causa (candidati: i profili mescolati o `front` 20 da `enemyNoT2`, il blocco urgente, gli ordini `defence` che tolgono metallo, la quota dei lab di ruolo) e correggila. Se la causa è la non determinazione, dillo con i numeri (minuto del T2, metallo nell'esercito al 10 e al 20).
2. **Ruoli dal tipo della lane** (domanda 1 di T63c): la lane in mare dà `water`, quella di terra `front`, a chi la prende per primo (il più vicino al suo nemico di fronte); `eco` e `air` solo ai team che restano senza una lane propria (lane già presa o sovrapposta). Su Isthmus con 2 SGO per parte: un SGO `front` e uno `water` se le loro lane sono una di terra e una di mare. Spec.
3. **Fusion prima dell'avanzata**: la fusion avanzata solo dopo almeno `FUSIONS_BEFORE_AFUS` fusion normali (3, parametro; utente 2–4), nucleo ADVANCED compreso.
4. **Lab dedotti** (`players.lua`): niente deduzione da unità resuscitate o prese da un altro team (scrivi come le riconosci).
5. **Energia, solo diagnosi**: per i team SGO, energia degli edifici (`Player`) contro reddito vero (`income`) al 5, 10, 20, 30 della partita di Comet, e da dove viene la differenza (comandante, convertitori, metallo trasformato, altro). Nessuna correzione.

**Prova**: spec dei punti 2–4; le due partite di Comet del punto 1 (30 minuti, velocità massima); Isthmus 4 contro 4 **solo l'avvio** (1 minuto) per le flag e le lane del punto 2.

**Controlli**: `lx test` nei due ordini, StyLua 2.5.2, EmmyLua e `luacheck` a 0/0 nei file toccati, `run_engine_tests.sh`.

## Risultati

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

### T57b (agente locale, 8 dicembre 2026) — verificato dal coordinatore (codice e spec; in partita il T2 non parte su DSD; metallo in eccesso fra i minuti 7 e 11: all'utente)

Eseguito con **Opus 5.5**.

**Fatto** (5 commit):
- `EconomyTM.LevelPart` (parte media dello stoccaggio piena).
- `FactionLists`: mex2, fusion e aconverter per arm, cor e leg.
- `BuildingsTM`: `Upgrades`, `TakeUpgrade` e `UpgradeCount` (mex T2 sopra i nostri mex T1). Fusion e convertitori avanzati vanno nelle lettere T2/ADVANCED dei nuclei; il lab T2 evita le celle dei nuclei.
- `BuildersTM`:
  - `CommanderMay`, la regola provvisoria (`COMMANDER_HALF`, commento TEMPORARY), usata in radar, difesa, aiuto, prima torre e mex;
  - ruolo `advanced`: 3 mex T2, poi le intenzioni;
  - reclaim del lab T1.
- `TacticTM`, con un file nuovo `tactic_t2.lua`:
  - opzioni `lab:t2`, `mex2`, `fusion` e `aconverter`;
  - coda del lab T2 in `Openings.T2_LAB_QUEUE`: costruttore, poi un secondo costruttore dopo 3 mex T2 (o se il primo è morto);
  - `LabToReclaim`;
  - riga `[SGO t2]` (eventi `chose`, `batch`, `builder`, `started`, `finished`, `reclaim`, `reclaimed`).
- `behaviours.lua` dà LabsB/BuildersB ai lab T2 e ai loro costruttori. CompositionTM sul lab T2 sceglie i candidati T2 (spec).

Controlli:
- `lx test` 3645 ok, 1 pending, anche con `--shuffle` (`.emmyrc.json` ripristinato);
- StyLua ok; `luacheck` 0/0; EmmyLua 0 warning nei file toccati;
- `run_engine_tests.sh` ok;
- spec nuovo `tactic_t2_spec.lua`, 13 casi, più un caso della regola del comandante in `builders_tm_spec.lua`.

**Scelte da confermare**
- Lab T2: il più economico di livello ≥ 2, non aereo, fra quelli che costruisce il costruttore T1. Posto: quello dei lab, porta verso il centro, fuori dalle celle dei nostri nuclei (la L di «LNE» è il lab T1). Fusion nelle lettere E/A, convertitori avanzati nelle lettere C/E.
- `lab:t2`:
  - eccesso di metallo su 2 minuti: `metalHeld` 0,4 → 0,7 oppure `metalSurplus` 1,1 → 1,4;
  - redditi: metallo 12 → 18, energia 250 → 350;
  - veto con `baseDanger` 1 → 1,5 (minaccia sulla base / forza del gruppo più forte, 0 sotto 100);
  - una volta sola.
- Su DSD ho abbassato le soglie dei redditi (erano 15 → 25 e 500 → 700, simili a STAI), perché in partita l'energia non supera ~410 e il metallo resta fra 8 e 25.
- Fusion: con almeno un costruttore T2, se l'energia prodotta è minore di quella usata (`energyFlow` 0,95 → 1,1) o lo stoccaggio è sotto 0,2 → 0,3.
- Reclaim del lab T1: metallo sotto il 5% ora e in media su 1 minuto, con il lab T2 pronto che produce; si toglie il lab T1 pronto con l'ID più basso.
- `T2_FIRST_MEX` = 3; il secondo costruttore arriva quando ne sono partiti 3.

**FFA a 8 su DSD, 30 minuti** (non deterministiche; sonde temporanee, tolte).

| | lab T2 | comandanti SGO morti (minuto, distanza dalla partenza, lavoro) | basi SGO finite | `TacticTM` media / max ms |
| --- | --- | --- | --- | --- |
| soglie 15→25 / 500→700 | mai | 11,2 (959, assist) · 11,4 (263, defence) · 16,1 (208, storage) | 12–17 | 0,219 / 3,9 |
| soglie 12→18 / 250→350 | mai | 14,9 (196, wind) · 14,9 (218, mex) · 15,8 (1301, mex) | ~16 | 0,278 / 5,4 |

- **Comandanti:** con la regola della metà muoiono fra l'11° e il 16° minuto, contro il 4,8–7,7 di T62; quasi sempre vicino alla partenza, quando cade la base.
- **Perché non c'è T2:**
  - con le soglie vecchie il veto viene sempre dai redditi (energia massima ~410);
  - con le nuove il punteggio di `lab:t2` arriva al massimo a 0,65 (squadra 2, minuto 8,1: metalSurplus 1,42, metallo 15,6, energia 463), ma vincono altre intenzioni, e dopo il minuto 15 le basi cadono.
- Nessun costruttore T2, mex T2, fusion, convertitore avanzato o reclaim in partita: li provano solo gli spec.
- **Eccesso di metallo:** c'è anche qui. Lo stoccaggio è pieno a metà fra i minuti 7 e 10 (la partita 1, senza sonde, aveva 2593 di metallo al minuto 10), e `metalSurplus` è 1,2–2,0 fra i minuti 7 e 11.
- Errori: solo nella sonda (formato di `baseDanger` = ∞), tolta. Nessun errore del codice del compito.

**Domande**
- Il T2 su DSD non parte: le basi SGO vivono poco e hanno un'economia piccola. (a) Abbasso ancora le soglie o alzo il peso di `lab:t2` (oggi 1); (b) lo provo prima su una mappa dove SGO sopravvive (Comet, 1 contro 1); (c) aspetto che l'economia T1 cresca?
- `baseDanger` vale ∞ senza forza: va bene come veto, ma chi lo formatta con `%.2f` cade. Lo limito a un numero grande?

### T62 (agente locale, 8 dicembre 2026) — verificato dal coordinatore (su Comet funziona: fase 2 al minuto 1,6–3,4, mex al 10 fino a 18+5; su DSD la zona 1 fa morire il comandante: domanda all'utente)

Eseguito con **Opus 5.5**.

**Fatto** (3 commit): `StaticTM` (`OpenChokes`, `Closed`, `ZoneTarget`); `TacticTM` con la logica in un file nuovo `tactic_zones.lua` (come `tactic_labs.lua`): `OurZones`, `NextZone`, `Phase`, `InOurArea`, `InExpansion`, `FirstTowerZone`, disegno sul canale 8, riga `[SGO zones]` con `ZONE_STATS`; `BuildersTM` (`ECO_SHARE`, `RoleOf`, `expansionJob`, `tryFirstTower`; via `ourHalf`, `keepHalf`, `commanderJob`, `COMMANDER_REACH`). Righe: +976 / −104 (`tactic_zones.lua` 475, spec nuovo 238).
Controlli: `lx test` 3630 ok, 1 pending, anche con `--shuffle` (`.emmyrc.json` ripristinato); StyLua ok; `luacheck` 0/0; EmmyLua 0 warning nei file toccati; `run_engine_tests.sh` ok. Lo spec nuovo (14 casi) fallisce su `HEAD` prima del compito; il caso della PROSSIMA stabile fallisce senza la correzione.

**Scelte da confermare**
- **PROSSIMA stabile**: resta finché il suo punteggio è > 0 (o ha un nostro mex), anche se un'altra zona ora vale di più. Nella prima partita su Comet cambiava (5 → 2) prima di essere presa, e la 5 diventava nostra col mex senza LLT.
- Una zona con un nostro mex che non è la PROSSIMA è nostra subito, senza LLT (regola «zone nostre»): succede coi mex del fronte dell'apertura (`frontMex`).
- **Prima LLT** = una qualsiasi nostra torre finita nella zona o con la portata di terra sul collo di un suo choke. Se nella PROSSIMA c'è un nostro mex e nessuna torre (anche in costruzione), un costruttore d'espansione alla volta la fa: sul punto migliore di `StaticTM` nella zona, altrimenti vicino al nostro mex; il posto vale solo se è della zona, altrimenti la zona non si richiede fino al prossimo sguardo. Questa torre **non passa dal punteggio `defence`** (altrimenti con il vantaggio sopra 1,5 non si passerebbe mai).
- Veti: territorio nemico per la parte delle celle (0,1 → 0,3); minaccia massima per il nostro costruttore nelle celle sopra la forza del gruppo più forte (1 → 1,5, come `RETREAT_RATIO`; forza almeno 1, quindi a inizio partita ogni minaccia è un veto). Mex liberi 0 → veto. Il traffico è sulla zona più trafficata fra le candidate.
- **Costruttori**: la divisione vale **dopo l'apertura**; prima, come oggi. Eco = intenzioni senza mex. Espansione = prima LLT, mex dove si espande, torre di `StaticTM` se il punto è nell'area, poi le intenzioni senza mex; **con l'energia corta prima le intenzioni** (senza, i costruttori facevano mex nello stallo). Il ruolo è per numero, nell'ordine d'arrivo.
- In fase 1 la PROSSIMA è nil (salvo una già presa con un nostro mex).

**Comet, 10 minuti, SGO contro SGO** (versione finale): nessun errore, comandanti vivi.
- Fase 2: squadra 0 al minuto 1,6, squadra 1 al 3,4.
- PROSSIME, squadra 0: 5 (1,6) → presa al 3,8 → 2 (3,9) → presa al 5,8 → 12 (5,9) → presa al 7,3 → 7 (7,6). Squadra 1: 6 (3,4) → presa al 4,9; poi fase 1 fino al 9,2 → 3.
- Mex (finiti+in corso) al 5 / 10: squadra 0 8+2 / 18+5; squadra 1 4+3 / 7+3. Divisione al 10: 1 eco e 4 espansione (5 costruttori), 2 e 4 (6).
- `TacticTM` 0,233 ms di media, 1,1 massimo; `StaticTM` 0,016 / 0,4.

**FFA a 8 su DSD**, 2 partite con T62 e 1 di riferimento su `HEAD` (stesse sonde); non deterministiche. Nessun errore del loader. **Su DSD la fase 2 non parte mai**: tutto è nella zona 1.

| | mex al 5 (squadre 0, 2, 3) | al 10 | al 20 | comandanti SGO morti (minuto) | `TacticTM` media / max ms |
| --- | --- | --- | --- | --- | --- |
| `HEAD` | 6+1, 8+2, 5+1 | 17+2, 16+0, 13+2 | 30+4, morta, 11+1 | 16,5 · 20,3 · vivo al 30 | 0,246 / 4,8 |
| T62, 1 | 8+1, 4+2, 3+2 | morta, morta, 12+3 | morte | 5,7 · 7,7 · 15,6 | 0,291 / 13,3 |
| T62, 2 | 7+2, morta, 5+4 | morte | morte | 4,8 · 5,4 · 5,9 | 0,272 / 4,0 |

(la prima partita era prima della PROSSIMA stabile, che su DSD non conta: nessuna PROSSIMA.)

**Problema: su DSD il comandante muore presto.** Nella seconda partita tutti e tre muoiono con `need=expansion job=mex`, a 2,0–3,2 km dalla partenza, nella zona 1: `InOurArea` è vero su quasi tutta la mappa, quindi il comandante va ai mex verso il centro e le basi nemiche (prima `ourHalf` lo teneva più vicino della partenza di ogni nemico). Il disegno è quello del compito; il guaio è la zona 1 di DSD.

**Domande**
- Comandante su DSD: (a) finché `ZonesGM` non divide DSD, tengo per il comandante anche il vecchio limite della metà (più vicino alla nostra partenza che a quella di ogni nemico vivo) quando la zona della partenza contiene altre partenze; (b) oppure prima le prove sui parametri di `ZonesGM` (nota «Zone e partenze»); (c) altro?
- I picchi di `TacticTM` (13,3 ms, 5 sopra soglia nella prima partita su DSD) non li ho misurati pezzo per pezzo: probabilmente il primo sguardo alle zone (zone di tutte le celle con `CellZone`, una volta a squadra) o `chooseNext` con le celle della zona 1.

### T61b (agente locale, 8 dicembre 2026) — verificato dal coordinatore (eseguito con Sonnet 5.5; morte più presto in 3 partite, da tenere d'occhio; zona 1 di DSD con basi nostre e nemiche: all'utente)

Eseguito con **Sonnet 5.5**, non Opus 5.5.

**Fatto** (3 commit): `StaticAM` come al punto 1; `StaticTM` con vulnerabilità e buco, choke senza torre prima di una seconda torre, niente timer. Tocca anche `ZonesGM` (`CellZone`), `ControlAM` (`pointsVersion`), `BuildersTM` (`StaticTM:Dropped`).
Controlli: `lx test` 3617 ok, 1 pending, anche con `--shuffle`; StyLua ok; `luacheck` 0/0; EmmyLua 0 warning nei file toccati (anche i 19 di T60); `run_engine_tests.sh` ok.

**Scelte da confermare**
- Curve nuove: vulnerabilità `floor 0,6`, buco `floor 0,8`. Pesano sulla scelta del punto, **non sul bisogno di difesa** che legge `TacticTM` (`Need`): moltiplicate anche lì, le torri scendevano a 15–18 contro 27–47.
- «Seconda torre» = una torre su un punto già coperto sull'altro strato. Sullo stesso strato il veto di oggi non ne permette mai una seconda: non l'ho cambiato. «Choke di confine» = ogni choke che `StaticTM` difende.
- Il buco vale anche per la cella del bersaglio stesso (base, gruppo): è la fine del suo percorso.
- `Failed`: il punto torna quando cambia il territorio o perdiamo un edificio (si libera posto).
- **Eventi in più**: `ControlAM.pointsVersion` (territorio, mex nostri e posizione dei punti si aggiornano dopo il territorio delle celle); torre nostra iniziata o persa (`CoverAM` vede solo quelle finite); torre abbandonata da un costruttore; per gli ingressi di `StaticAM`, il cambio delle zone dei bersagli (altrimenti un ingresso resta in una zona diventata nostra).
- Nel traffico totale di `ENTRY_CHANGE` contano anche i danni di `DamageAM`.

**FFA a 8 su DSD**, 3 partite prima (codice di T61a) e 3 dopo; non deterministiche. Nessun errore del loader.

| | torri (choke + gruppi) | entro 10 min | morte delle 3 SGO (minuto) | `StaticAM` media / max ms | `StaticTM` media / max ms |
| --- | --- | --- | --- | --- | --- |
| prima | 28+19, 22+5, 32+11 | 22, 17, 18 | 26 16 18 · 22 22 19 · 16 20 21 | 0,37–0,48 / 3,2 | 0,075 / 7,7 |
| dopo | 21+10, 42+13, 22+11 | 19, 20, 11 | 14 14 10 · 9 23 13 · 12 vince 27 | 0,17–0,33 / 3,2 | 0,012–0,016 / 7,4 |

- Choke con almeno una LLT (squadra, choke): 12, 12, 14.
- Vivi alla fine: 2, 3, 1 (la terza finisce al 27,5: vince una SGO).
- Sguardi di `StaticTM` (una partita, prima della correzione del bisogno; stessi eventi): 118, 36, 89 sguardi su 856 turni a squadra.
- Ingressi (stessa partita): al minuto 5 sono tutti del **ripiego** (7–8, quasi tutti nella zona 1, che ha anche i nostri bersagli); più tardi, per l'ally 0, ingressi dal traffico nelle zone 10, 7 e poi 11. Primo di `Weak()`: choke 388 con 3 percorsi (min 5), choke 1034 con 21 percorsi (min 20).

**Problemi**
- Le SGO muoiono prima (mediana minuto 14 contro 20). Con 3 partite non so dire se è un effetto di T61b o il caso; non l'ho indagato.
- Su DSD la zona 1 è enorme e contiene basi nostre e nemiche: il traffico lì non fa mai un ingresso, e si finisce spesso nel ripiego, che non guarda le zone.

### T61a (agente locale, 8 dicembre 2026) — verificato dal coordinatore (i warning di EmmyLua di `static_am.lua` si correggono in T61b)

**Fatto**: `static_tm.lua` (537 righe, `StaticTM`, team, prima di `TacticTM` in `modules.lua` e in `SGO.MScheduler`); `tactic_tm.lua` da 1922 a 1457 righe; `HoldPoint` in `AttackTM`; `BuildersTM` chiama `Target`, `Taken`, `Failed`, `Line`. **Un solo commit di codice** invece di uno per modulo: i pezzi dipendono l'uno dall'altro e uno stato intermedio non girerebbe.

**Scelte**
- `StaticTM:Update` guarda i punti nel suo turno (stesso `DEFENCE_FRAMES`); `defenceNeed` chiama `StaticTM:Need`, e `Target` passa da `TacticTM:refresh(false)` come prima.
- `HoldPoint` legge da `StaticTM:Held()` (i punti dell'ultimo sguardo con una nostra torre, e il centro della base): così i candidati (difendibili, raggiungibili, non falliti) restano scritti una volta sola.
- `FrontPoint` resta in `TacticTM` (serve all'apertura). `TOWERS`, `IsTower`, `towerCount`, minaccia minima e aria in `StaticTM`; `TacticTM` li legge per quota e righe.
- Disegno: punti, bersaglio e fronte di `StaticTM` sul canale 8; `TacticTM` tiene solo la riga di stato, ridisegnata nel suo turno. **Il cerchio del punto di tenuta non c'è più**: sul canale 9 `AttackTM` disegnava già la meta `hold` di ogni gruppo.
- Spec: «shares» e «advantage» restano in `tactic_tm_spec.lua` (provano `TacticTM`), il resto in `static_tm_spec.lua`; aiuto comune `SgoTeam.point`.

**Righe** (aggiunte / tolte): `static_tm.lua` +537; `tactic_tm.lua` +17/−482; `attack_tm.lua` +18/−4; `builders_tm.lua` +7/−7; `ai.lua`, `modules.lua`, `debug_gm.lua`, `enemy_am.lua` +6/−2; `static_tm_spec.lua` +257; `tactic_tm_spec.lua` +6/−260; `sgo_team.lua` +33/−5; altri spec +8/−7.

**Controlli**: `lx test` 3609 ok prima e dopo, 1 pending, anche con `--shuffle`; StyLua ok; `luacheck` 0/0; EmmyLua 0 warning nei file toccati; `run_engine_tests.sh` `RESULT: ok`.

**FFA a 8 su DSD** (30 minuti): nessun errore di SGO né del loader, nessun vincitore. 51 righe `[SGO defence]` di torri: 40 su choke, 11 su gruppi (squadre 0, 2, 3), 0 sulla base; 1 riga dell'aria.

| modulo | chiamate | media ms | massimo ms |
| --- | --- | --- | --- |
| `TacticTM` | 13900 | 0,179 | 3,4 |
| `StaticTM` | 8215 | 0,076 | 7,0 |

**Da sapere**: EmmyLua dà 15 warning in `static_am.lua` e 4 nel suo spec, già in `HEAD` prima di questo compito (T60 diceva 0). Non toccati.

### T60 (agente locale, 8 dicembre 2026) — verificato dal coordinatore (le tre domande vanno all'utente; le risposte entrano in T61b)

**Fatto**: un commit «SGO StaticAM: …»: `static_am.lua` (ambito ally, dopo `ControlAM` in `modules.lua` e in `SGO.MScheduler`), spec nuovo (12 casi), `CoverAM.version`, `ControlAM:NearNetwork` pubblica (era `nearNetwork`), `staticam` sul canale 4 di `DebugGM`. Framework, widget e STAI non toccati.
Controlli: `lx test` **3609 ok**, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato; StyLua ok; `luacheck` 0/0 e EmmyLua senza warning né errori nei 9 file toccati; `run_engine_tests.sh` `RESULT: ok`.

**Scelte**
- **Lettura di `EnemyAM`**: la sua `LIST`, senza funzione nuova: ogni voce ha già `set`, `UNIT`, `INDEX` e `layer` del turno, mentre `ENEMY_MOBILE.ARMED` mescola i fantasmi con quelli in vista. Contano i nemici `los`, mobili, con `maxRange > 0`, sullo strato G (terra e navi: il percorso è solo di terra).
- **Vicinanza**: `GridGM:Distances` dalle celle `ours` (strato G) e dalle basi di `ControlAM`, rifatta quando cambia `VERSION.G` o la base; fattore `1 + CLOSE_GAIN / (1 + celle)`, `CLOSE_GAIN = 3`. `Traffic(i)` aggiunge `DAMAGE.G` della cella, letto ogni volta.
- **Ingressi**: fuori dal territorio vuol dire «neutral» o «enemy» (il contestato no), più `ENTRY_SPACING = 3` celle fra due ingressi, altrimenti i 5 più caldi stanno tutti nella stessa macchia. Senza traffico: le partenze dei nemici vivi e i choke fuori dal territorio a non più di `BORDER = 2` celle, senza limite di numero.
- **Bersagli**: partenze delle squadre vive dell'alleanza, gruppi con `COUNT.ours > 0`, `INDEX` dei nuclei di `EcoAM` (si leggono già, kind `eco`). **In più rispetto al compito**: il Dijkstra si rifà anche quando cambiano i bersagli, altrimenti un bersaglio nuovo resta senza percorso.
- **Costo**: passo 12/17 + `round(COVER_WEIGHT × COVER.G / massimo di COVER.G)`, `COVER_WEIGHT = 120` (10 passi dritti).
- **Ritmo**: `CoverAM.version` (cambia a ogni torre fatta o persa, anche dove la cella era già coperta: `CHANGED` di `ControlAM` vede solo i passaggi da e verso 0).
- **`Weak()`**: choke (cella `INDEX`) e celle `ours` sui percorsi; ordine: percorsi decrescenti, copertura crescente, choke prima delle celle, indice.
- **Disegno** (`sgodebug staticam traffic|entries|breach|weak on|off`, tutti accesi): traffico a 3 livelli, un rettangolo per tratto di riga; ingressi cerchi viola; percorsi una linea azzurra per tratto dritto, freccia e costo sul bersaglio; choke con percorsi > 0.

**Problema trovato in prova**: nella prima partita `StaticAM` non era in `SGO.MScheduler` e girava a ogni frame: 138 858 chiamate, 26,6 s in tutto, 0,19 ms di media. Aggiunto dopo `ControlAM`, quindi la partita è stata rifatta (spec di `MapGM` aggiornato).

**FFA a 8 su DSD** (seconda partita, 3 SGO, 2 STAI, 3 BARb; arriva al minuto 30, vince il BARb della squadra 6): nessun errore di SGO né del loader.

| ally | min | ingressi | choke più vulnerabile | buco verso la base | Dijkstra (cumulati) |
| --- | --- | --- | --- | --- | --- |
| 0 | 5 | 2 | 259: 0 percorsi, copertura 0 | 132 | 16 |
| 2 | 5 | 3 | 259: 0 / 0 | 293 | 19 |
| 3 | 5 | 1 | 259: 0 / 0 | 161 | 17 |
| 0 | 10 | 5 | 259: 0 / 0 | 89 | 32 |
| 2 | 10 | 5 | 259: 0 / 0 | 161 | 36 |
| 3 | 10 | 5 | 259: 0 / 0 | 0 (un ingresso nella base) | 34 |
| 0, 2, 3 | 20 | 5 | 259: 0 / 0 | nessuno: 0 bersagli, squadre morte | 53, 43, 52 |

Dimezzamenti: 0 (nella prima partita, con l'errore del ritmo, 7–58). `StaticAM`: 2703 chiamate, media **0,346 ms**, massimo 3,3, 0,93 s in tutto (`ControlAM` 0,139 / 7,9; `TacticTM` 0,257 / 7,6). Nella prima partita, al minuto 20 l'ally 0 aveva un choke (388) su 2 percorsi con copertura 0.

**Domande**
- Nella seconda partita, su DSD nessun percorso passa da un choke: il primo di `Weak()` è sempre il choke 259 con 0 percorsi. Gli ingressi sono vicini alle basi (costi da 0 a 300, cioè meno di 25 passi), dentro la zona della base. Va bene così, o un ingresso dovrebbe stare oltre i choke (per esempio in un'altra zona di `ZonesGM`)?
- Con il ritmo a turni `TRAFFIC_CAP = 1 000 000` non si raggiunge in 30 minuti: lo abbasso (per esempio a 200 000)?
- La media di 0,35 ms è più del doppio di quella di `ControlAM`: il grosso dovrebbe essere la scelta degli ingressi (5 giri su traffico e danni, con `TerritoryAt`) a ogni turno. Non l'ho misurata pezzo per pezzo.

### T59 (agente locale, 8 dicembre 2026) — verificato dal coordinatore (risposta: il valore del choke solo dalla larghezza va bene per ora; la posizione e la vulnerabilità le peserà `StaticTM`, con i dati di `StaticAM`)

**Fatto**: quattro commit su `sgo1`: «SGO ControlAM: …» (territorio dentro, choke di terra da `ZonesGM`, analisi dei passaggi tolta; `territory_am.lua` e spec via; chiamanti `CoverAM`, `ThreatAM`, `EcoAM`, `EnemyAM`, `BuildingsTM` su `controlam`), «SGO TacticTM: …», «SGO EconomyTM: …», «SGO ZonesGM: …» (canale 2, strati, tratti; `DebugGM`). Framework, widget, STAI non toccati.
Controlli: `lx test` **3597 ok**, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato; StyLua ok; `luacheck` 0/0 e EmmyLua 0 warning, 0 errori nei 23 file toccati; `run_engine_tests.sh` `RESULT: ok`.

**Scelte**
- **Causa delle celle senza colore su Isthmus**: l'ipotesi è giusta. Isthmus ha 2295 celle con una zona, più 24 choke e 28 zone fanno 2347 forme, oltre `MAX_SHAPES` (2000), quindi si disegnavano solo i choke e i centri; Comet ne ha 807. **Scelta**: un rettangolo per ogni tratto di celle della stessa zona su una riga: Isthmus 366 forme, DSD 221, Comet 159. `MAX_SHAPES` resta come sicurezza.
- **`DebugGM`**: `ZonesGM` è globale e `ControlAM` è di ally team. Quando un modulo cancella il canale 2, prima si ridisegnavano solo i moduli del suo ambito. Ora si ridisegnano i moduli di ogni ambito che disegnano per la stessa squadra (la squadra si ricava come in `shard_runtime/spring_lua/map.lua`).
- **Strati**: `sgodebug controlam territory|points on|off` (all'avvio acceso solo `points`; `territory` mostra la classe `drawLayer`, "G"); `sgodebug zonesgm cells|chokes on|off` (all'avvio accesi entrambi).
- **Choke**: si usano solo quelli fra due zone di terra. `CELLS` è il segmento da un capo al collo e dal collo all'altro capo (così la cella del collo, `INDEX`, è sempre dentro). `UNIT` è l'esempio di `amp`, come per i gruppi. `TacticTM`: un choke vale per `veh`, `bot`, `amp`, `spider`, `hov` (non per `shp`, `sub`, `air`); `Ratio` si calcola su `POINT.INDEX`.
- **Ordine in `modules.lua`**: invariato. `Changed` arriva solo dagli eventi (`AddTurret`, `AddStatic`), mai durante un `Init`, e gli `Init` di tutti i moduli si fanno prima degli eventi.
- **`EconomyTM`**: tolto anche `freeSpots`; `defOf` resta, perché lo usa `EnergyKind`. Nella riga di `STATS` restano `energy_kind`, `ratio` e `builders` (`teamStats`).

**Prima e dopo** (`ControlAM`; «lavoro» = i giri dopo l'`Init`, fino a pronto)

| mappa | `Init` prima / dopo | lavoro prima | lavoro dopo | punti dopo: group / geo / choke (prima: choke di tutti i mtype) |
| --- | --- | --- | --- | --- |
| Comet | 1 / 0 ms | 190 ms, 78 giri, pronto al frame 2012 | 18 ms, 6 giri, frame 140 | 51 / 0 / 26 (5) |
| DSD 8 Way | 2 / 1 ms | 330 ms, 110 giri, frame 6238 | 27 ms, 6 giri, frame 310 | 45 / 0 / 12 di 16 (51) |
| Supreme Isthmus | 2 / 2 ms | 555 ms, 139 giri, frame 4978 | 42 ms, 6 giri, frame 190 | 58 / 4 / 8 di 24 (24) |

Righe tolte / aggiunte: `control_am.lua` −594/+183, spec −1064/+295; `territory_am.lua` −103 e spec −190; `economy_tm.lua` −128/+9, spec −69/+10; `zones_gm.lua` −35/+64, spec −5/+29; `debug_gm.lua` −23/+45, spec −4/+23; `tactic_tm.lua` −4/+6, spec −1/+12; gli altri file da 1 a 8 righe.

**FFA a 8 su DSD** (30 minuti, velocità massima): nessun errore di SGO né del loader; tutte e 8 le squadre vive al minuto 30, nessun vincitore. 29 righe `[SGO defence]`: 20 su un choke (5 choke diversi, squadre 0 e 2), 9 su un gruppo. `ControlAM` in media 0,113 ms, al massimo 7,7; `TacticTM` 0,266 / 3,5. Il gadget del runner ha acceso e spento tutti i disegni (`sgodebug all`) senza errori.

**Domande**
- Il valore di un choke ora dipende solo dalla larghezza: il più stretto vale 1. Va bene anche quando il più stretto è lontano da tutto?

### T58d (agente locale, 8 dicembre 2026) — verificato dal coordinatore (codice, misure, causa del widget controllata in `shardai.lua` 155)

**Fatto**: due commit, «SGO MapGM: …» (mare su FINE, `com` letto con le righe di `amp`, `fineRow` più veloce; spec) e «SGO ZonesGM: …» (tipi, coste, unione relativa, flood più veloce, disegno; `toolbox.lua`: `navyGlass`, `skyGlass`; spec). Startscript nuovo `.ai-notes/tools/startscripts/q_zones_isthmus.txt` (4 contro 4 su «Supreme Isthmus v2.1»). `STATS` spento. Framework, widget, STAI, `Shard/` non toccati.
Controlli: `lx test` **3645 ok**, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato; StyLua ok; `luacheck` 0/0 in 5 file; EmmyLua 0 warning e 0 errori nei file toccati; `run_engine_tests.sh` `RESULT: ok`; nessun errore negli avvii.

**Scelte**
- **Mare** (`MapGM`): un quadratino fine è mare se tutti i suoi 4 quadratini da 8 elmo hanno l'angolo più alto sotto `−depth` di `armck` (20 elmo: `SEA_EXAMPLE`). Si legge nel giro delle altezze, come tratti per riga; `FINE.seaBit` (dopo i bit dei mtype), `seaDepth`, `seaSquares`.
- **`com` con le righe di `amp`**: stesse regole (tipo, `maxSlope`, `depth`, tipi di terreno che fermano); se non coincidono, `com` si scandisce da solo come prima (lo provano le mappe casuali dello spec: con i semi pari i tipi differiscono).
- **Il costo di `com` era `fineRow`**, non la riga: un giro per quadratino fine su ogni riga da 8 elmo, con `math.max/min`. Ora per riga solo gli estremi dei tratti (vettore di differenze), un giro per riga fine.
- **Tipi in `ZonesGM`**: i quadratini di terra e mare a contatto partono a 10 o 14 (come vicini a un ostacolo); il flood non passa mai da un tipo all'altro; un contatto terra-mare è una costa (`Coasts(id)`: zona, un punto, quadratini sulla costa). `KIND` esiste solo se la mappa ha mare. I tipi si leggono solo ai livelli ≤ 14: più in là un quadratino non ha vicini dell'altro tipo.
- **Unione relativa**: contatti dal collo più largo (sono già in quell'ordine), `collo ≥ 0,75 × larghezza della più stretta`; poi `MIN_ZONE` come prima. Per i capi di un choke l'altro tipo conta come ostacolo.
- **Velocità**: flood con un solo giro sui vicini per quadratino (i contatti solo dove ci sono due zone), niente `math.min` nelle distanze. **Chiave intera di coppia: no**, i contatti si cercano solo sui quadratini con due zone (1445 su DSD), le tabelle annidate non pesano. **Srotolare il giro sui vicini**: −14 ms (5%) per 150 righe, scartato.
- Risultato invariato a parità di regole (prima del mare e dell'unione relativa): zone, choke, pozze e contatti uguali su DSD, Comet e Horus (somma di controllo sui quadratini).

**Prima e dopo** (DSD, avvii di 0–1 minuti)

| | prima | dopo, stesse regole | dopo, con mare e unione relativa |
| --- | --- | --- | --- |
| `ZonesGM` | 426–443 ms (distanze 84, flood 339) | 307 ms (70, 220) | 333–351 ms |
| `MapGM` | 1302 ms (senza griglia fine 1127–1167) | — | 1160–1212 ms (`com` + mare ≈ 40 ms invece di 150) |

**Misure** (avvii di 1 minuto, 16 elmo, `MERGE_RATIO` 0,75; memoria dal timer, in buona parte temporanea)

| mappa | zone terra / mare | choke | coste | choke: larghezza min / media / mediana / max | `ZonesGM` | `MapGM` | `Init` |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Comet | 13 / 0 | 26 | 0 | 163 / 747 / 764 / 1040 | 137 ms, 16,8 MB | 569 ms, 9,2 MB | 2,3 s |
| DSD 8 Way | 8 / 4 | 16 | 11 | 112 / 601 / 572 / 918 | 339 ms, 41,9 MB | 1203 ms, 19,1 MB | 4,7 s |
| Eye of Horus | 8 / 0 | 13 | 0 | 105 / 553 / 611 / 1059 | 131 ms, 16,8 MB | 557 ms, 9,6 MB | 2,2 s |
| Supreme Isthmus | 15 / 13 | 24 | 16 | 60 / 661 / 630 / 1494 | 521 ms, 83,8 MB | 1750 ms, 37,3 MB | 6,7 s |

Colli e rapporti, per scegliere il numero (colli = tutti i contatti fra pozze prima delle unioni; rapporto = collo / larghezza della più stretta delle due):

| mappa | colli | collo min / media / mediana / max | rapporto dei colli min / media / mediana / max | rapporto dei choke finali |
| --- | --- | --- | --- | --- |
| Comet | 682 | 16 / 593 / 592 / 1654 | 0,01 / 0,67 / 0,76 / 1,00 | 0,14 / 0,53 / 0,51 / 0,73 |
| DSD 8 Way | 1445 | 16 / 729 / 688 / 2428 | 0,01 / 0,69 / 0,82 / 1,00 | 0,09 / 0,46 / 0,46 / 0,75 |
| Eye of Horus | 849 | 16 / 410 / 188 / 1648 | 0,01 / 0,64 / 0,70 / 1,00 | 0,06 / 0,43 / 0,47 / 0,64 |
| Supreme Isthmus | 2264 | 16 / 625 / 336 / 2736 | 0,01 / 0,66 / 0,76 / 1,00 | 0,18 / 0,47 / 0,47 / 0,73 |

`MERGE_RATIO` (prova a parte, poi rimesso a 0,75):

| `MERGE_RATIO` | Comet zone / choke | Isthmus terra / mare / choke / coste |
| --- | --- | --- |
| 0,6 | 6 / 10 | 13 / 10 / 14 / 14 |
| 0,75 | 13 / 26 | 15 / 13 / 24 / 16 |
| 0,9 | 22 / 47 | 22 / 22 / 55 / 22 |

Spec nuovi: istmo fra due mari (2 terre unite dall'istmo con un choke di 112, 2 mari senza vicini per choke, ognuno sulle coste di entrambe le terre); varco di 560 elmo fra due metà larghe 1008 (0,56: 2 zone; con `MERGE_WIDTH` 512 sarebbe stata una); varco di 816 (0,81: 1 zona); mare su FINE su mappe casuali.

**Widget da riavviare** (causa nel framework, non corretta): `ShardAI:Init` (`shard_runtime/shardai.lua:155`) chiama `self.game:DrawDisplay(false)`, che manda `ShardDrawDisplay(false)` al widget se è già acceso: `displayOnOff` diventa `false`, e `Update`, i `Draw*` e `KeyPress` escono subito finché il widget non si ricarica (lì torna `true`); nessuno chiama mai `DrawDisplay(true)`. Probabilmente prima il widget si accendeva dopo l'avvio delle AI (che partono a `GameStart` o al primo evento), e la chiamata non lo trovava. **Correzione proposta** (commit «Shard runtime: …»): in `ShardAI:Init` scrivere `self.drawDebug = false` invece di `self.game:DrawDisplay(false)`; il widget resta com'è.

**Problemi**
- Isthmus: 2641 pozze iniziali e 13 zone di mare: da guardare a occhio (`sgodebug 9 on`).
- Memoria di `ZonesGM` su Isthmus 84 MB (5 tabelle da 590 000 quadratini e la loro crescita, temporanee); DSD 42 MB (era 33: `KIND`).
- Un lago piccolo (zona di mare sotto `MIN_ZONE` senza mare vicino) non è una zona: i suoi quadratini hanno zona 0, come un'isola piccola.

**Domande**
- `MERGE_RATIO`: 0,75 o un altro valore, dalle tabelle sopra?
- Il lago piccolo: zona 0 va bene, o deve restare una zona di mare a sé?
- Il widget: faccio la correzione nel framework in un compito?

### T58b (agente locale, 8 dicembre 2026) — verificato dal coordinatore (codice e misure; a vista: Comet una zona sola, Isthmus mare e coste in una zona: unione e acqua da decidere con l'utente)

**Fatto**: due commit di codice: «SGO MapGM: …» (`com` su FINE), «SGO ZonesGM: …» (`zones_gm.lua` nuovo, spec, `modules.lua`, canale 9 in `debug_gm.lua`; `barrier_tm.lua` e il suo spec rinominati `.backup`). Nessuno usa più `BarrierTM` (anche `tactic_tm_spec.lua` non lo nomina: verificato con grep). Loader, `shard_runtime/`, STAI, `Shard/` non toccati; `STATS` spento, `FINE_SQUARES` = 2.
Controlli: `lx test` **3643 ok**, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato; StyLua ok; `luacheck` 0/0 in 6 file; EmmyLua 0 warning e 0 errori nei file toccati; `run_engine_tests.sh` `RESULT: ok`; nessun errore di SGO negli avvii.

**Scelte**
- **`com` solo classe e riga fine, senza reti** (`FINE_EXAMPLES`, `CLASS.fineOnly`: niente `joinRow`, componenti, passi; non è in `CLASSES`). Il mtype intero costava troppo su DSD: `MapGM` senza griglia fine 1139 ms, con `com` intero 1350–1356 (**+215 ms**); su Comet 552–556 → 659–672 (+110). Con la sola classe: DSD 1291 (+150), Comet 647–658 (+95). Il risparmio è piccolo: quasi tutto il costo è la lettura della riga per una classe in più.
- **Livelli con code** (Vincent–Soille): a ogni distanza prima i quadratini vicini a una zona, in coda (larghezza), poi le macchie rimaste fanno una zona ciascuna. Senza, un altopiano di pari distanza si spezzava in zone finte.
- **Larghezza** = (2·d/10 − 1) × lato del quadratino: due volte la distanza dal centro del quadratino al bordo dell'ostacolo. Esatta per un passaggio dispari, sotto di un quadratino per uno pari.
- Il quadratino conteso va alla zona del vicino più largo; il primo contatto di una coppia è il suo collo più largo (i livelli scendono). **Prima `MERGE_WIDTH`, poi `MIN_ZONE`** a giri, la più piccola per prima; una zona piccola **senza vicini** non è una zona (0). Il centro di una zona unita è il punto più largo.
- **Estremi del choke**: l'ostacolo più vicino al punto del collo e il più vicino dall'altra parte, sul loro bordo.
- Un mex su un ostacolo prende la zona di un quadratino entro 2.
- `ZONE` resta in memoria, un numero per quadratino (16 elmo: Comet 196 608, DSD 409 600, Horus 172 032; circa 16 B l'uno).
- Disegno: celle col colore della zona, choke rossi con la larghezza, centri «zone n: m mex». `STATS` (riga `[SGO zones]`) come in T58a.
- **Difetto trovato e corretto**: la chiave di una coppia `a · 2^24 + b` perde precisione con i float dell'engine (contatti persi, errore su DSD). Ora tabelle annidate. I primi numeri a 16 elmo (Comet 9 zone) erano falsati da questo.

**Misure** (avvii di 1 minuto, codice finale; «Init» = somma delle righe `[Shard timer]` di `Init`; memoria dal timer, in buona parte temporanea):

16 elmo (`FINE_SQUARES` 2)

| mappa | `ZonesGM` | memoria | `MapGM` | memoria | `Init` | zone | choke | larghezze min / mediana / max |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Comet | 209–218 ms | 16,7 MB | 647–658 ms | 9,1 MB | ~2,5 s | 1 | 0 | — |
| DSD 8 Way | 433 ms | 33,4 MB | 1291 ms | 19,1 MB | ~4,9 s | 1 | 0 | — |
| Eye of Horus | 182 ms | 16,8 MB | 565 ms | 9,6 MB | ~2,2 s | 4 | 4 | 150 / 227 / 496 |

32 elmo (`FINE_SQUARES` 4)

| mappa | `ZonesGM` | memoria | `MapGM` | memoria | `Init` | zone | choke | larghezze min / mediana / max |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Comet | 52 ms | 4,2 MB | 628 ms | 6,1 MB | ~2,3 s | 1 | 0 | — |
| DSD 8 Way | 109 ms | 8,5 MB | 1255 ms | 13,0 MB | ~4,5 s | 1 | 0 | — |
| Eye of Horus | 45 ms | 4,3 MB | 556 ms | 6,6 MB | ~2,0 s | 5 | 5 | 160 / 300 / 505 |

Con `BarrierTM` tolto l'`Init` di Comet passa da ~6,4 s a ~2,5 s.

Sensibilità a `MERGE_WIDTH` (prova a parte, 16 elmo, poi rimesso a 512):

| `MERGE_WIDTH` | Comet zone / choke | Horus zone / choke |
| --- | --- | --- |
| 512 | 1 / 0 | 4 / 4 |
| 1024 | 23 / 51 (118 / 764 / 988) | 24 / 45 (73 / 592 / 1008) |
| nessuna unione | 52 / 101 (48 / 777 / 1654) | 44 / 82 (48 / 636 / 1641) |

**Problemi**
- **Con 512 Comet e DSD sono una zona sola**: i colli fra le pozze sono quasi tutti larghi (mediana 600–780 elmo), e l'unione sopra 512 le lega in catena; i choke stretti ci sono, ma fra zone già unite per un'altra via. Il comandante anfibio apre anche l'acqua (DSD). Così su Comet a occhio non c'è niente da vedere.
- A 32 elmo le larghezze vanno a passi di 64 elmo e i passaggi stretti si chiudono (un quadratino passa solo se passano tutti i suoi 16).
- `MapGM` con `com` resta sopra i 150 ms su DSD anche senza reti (+150).

**Domande**
- `MERGE_WIDTH`: alzarlo (1024 dà 23 zone su Comet) o una regola relativa (unire se il collo è almeno una parte, per esempio 0,8, della larghezza della zona più stretta delle due)? Per il controllo a occhio su Comet conviene provare con 1024 (`sgodebug 9 on`, `sgodebug attacktm off`).
- 16 o 32 elmo? A 16 `ZonesGM` costa 4 volte (433 ms su DSD).

### T58a (agente locale, 8 dicembre 2026) — verificato dal coordinatore (codice e misure; il confronto a vista con l'immagine di Comet lo fa l'utente)

**Fatto**: tre commit di codice: «SGO MapGM: …» (griglia fine), «SGO BarrierTM: …» (file nuovo `barrier_tm.lua`, `modules.lua`, canale in `debug_gm.lua`, spec), «SGO TerritoryAM: …» (scritta solo sulle celle non neutrali). Startscript nuovo `p_barriers_comet.txt` (8 SGO su Comet, 4 ospitate). Loader, `shard_runtime/`, STAI, `Shard/` non toccati; `STATS` spento.
Controlli: `lx test` **3644 ok**, 0 falliti, 1 pending, anche con `--shuffle`; spec di SGO 783; `.emmyrc.json` ripristinato; StyLua ok; `luacheck` 0/0 in 8 file; EmmyLua 0 warning e 0 errori nei file toccati; `run_engine_tests.sh` `RESULT: ok`.

**Scelte**
- **Griglia fine** in `MapGM` (`FINE_SQUARES` = 2, `FINE_MTYPES` bot e veh): la scansione legge già le altezze, la riga fine si calcola lì. Un quadrato fine passa se passano tutti i suoi quadrati. Lettura: `MapGM:FinePasses(mtype, fx, fz)`.
- **16 elmo, non 8**. A 8 elmo su Comet `BarrierTM` costa 3,4–4,6 s e 41–78 MB per team (`MapGM` +3,5 MB in più), con barriere quasi uguali.
- **Modulo nuovo `BarrierTM`, ambito team**, non `ControlAM`: le barriere dipendono dalla nostra partenza, e i disegni si archiviano per team. Lettura: `Barriers(mtype)` (lista per tappa), `StageAt(mtype, cella)` (prima tappa che chiude la cella, 0 nessuna).
- **Taglio minimo** = cammino più corto nel duale, da bordo a bordo, con parità degli attraversamenti del segmento nostra partenza → nemico più vicino; Dijkstra a bucket. Costi: passo percorribile 10 / 14 in diagonale, ostacolo 1. Si cercano anche gli **anelli** che chiudono la partenza senza toccare i bordi.
- **Tappe** (`STAGES` = 3): la tappa n+1 obbliga dentro il gruppo successivo di spot metallo (`SPOT_GROUPS`, solo metallo, entro `SPOT_SIDE` = 0,8) e cresce di `STAGE_STEP` = 512 elmo se c'è posto. «Nostro lato» = partenza alleata più vicina ≤ `SIDE` × nemica.
- **FFA**: una ricerca per team; ogni choke porta il `sector` (ally team del nemico più vicino). Le ricerche a coppie costavano 5,5 s per team.
- Dati per T58b: per barriera `CHOKES` (x, z, larghezza, mobilità, settore, estremi), `lane`, `METALS`, `area` (celle), `ring`, `open`, `leaks`. Choke sotto `LEAST_CHOKE` = 32 elmo tolti (`cracks`).
- Disegno sul canale 2: linee nel colore della tappa, choke con la sua larghezza e un cerchio; `sgodebug barriertm` lo accende, `drawMtype` = bot.

**Misure** (avvii di 1 minuto, griglia a 16 elmo; DSD `n_dsd8_ffa8.txt`, Horus `o_labs_horus.txt`):

| mappa | `BarrierTM` per team | memoria (temporanea) | `MapGM`: con la griglia fine | `Init` totale |
| --- | --- | --- | --- | --- |
| Comet, giocatore 1 | 0,86–1,2 s (4 team) | 12–22 MB | +68 ms, +4,1 MB | ~6,4 s |
| DSD 8 Way | ~1,0 s (3 SGO) | ~19 MB | +100 ms, +8,2 MB | ~7,3 s |
| Eye of Horus | ~1,25 s | ~16 MB | — | ~4,5 s |

Tutte le mappe: 3 tappe per mobilità, `leaks` 0, `open` false.
- Comet team 0, bot: lane 2404 / 3703 / 4745 elmo; mex 3 / 6 / 11; area 28,9 / 83,7 / 123,9 celle.
- DSD: la tappa 1 è un anello (bot lane ~2200, 5 mex); la tappa 3 ~5200 con 21 mex.
- Horus: tappa 1 bot è un anello di 3340 (2 mex); la tappa 2 ha 15–16 choke, molti piccoli. Veicoli: lane 1887 / 2055 / 2132.

**Problemi**
- In campo aperto la prima barriera tende a seguire il disco di base (`BASE_RADIUS` 512) invece degli ostacoli.
- Su Horus troppi choke piccoli: forse serve unire i choke vicini o alzare `LEAST_CHOKE`.
- L'`Init` totale arriva a ~7,3 s su DSD (sotto i 10).

**Domande**
- Le linee di Comet corrispondono all'immagine del giocatore 1 (`sgodebug 2 on`, `sgodebug territoryam off`)?
- Per Horus: unire i choke vicini o alzare la larghezza minima?

### T57a (agente locale, 7 dicembre 2026) — verificato dal coordinatore (risposte dell'utente: `HOVER_WEIGHT` 0,05 ok; cantiere navale con un raggio più largo per l'acqua, parametro, da fare con T58b o T57b)

**Fatto**: sei commit di codice: «SGO BuildersTM: the half of the commander…» (A1), «SGO EnemyAM: …» (A2), «SGO MapGM: …» (`NetworkShare`), «SGO BuildingsTM: …» (`LabSite`), «SGO TacticTM: …» (file nuovo `tactic_labs.lua`, incluso in fondo a `tactic_tm.lua`, e spec `tactic_labs_spec.lua`), «SGO BuildersTM: the lab chosen…» (`builders_tm.lua`, `behaviours.lua`). Startscript nuovi `o_labs_shore.txt`, `o_labs_comet.txt`, `o_labs_horus.txt` (SGO arm contro SGO cor). Loader, `shard_runtime/`, STAI, `Shard/` non toccati; `STATS` spento.
Controlli: `lx test` **3632 ok**, 0 falliti, 1 pending (`def_invariants_spec`), anche con `--shuffle`; spec di SGO 771; `.emmyrc.json` ripristinato; StyLua ok, `luacheck` 0/0 in 13 file; EmmyLua 0 warning e 0 errori nei file toccati (i 15 errori del repo sono altrove); `run_engine_tests.sh` `RESULT: ok`.

**Scelte**
- **A1**: `ourHalf` = più vicino alla nostra partenza che a quella di ogni nemico **vivo** (`GetTeamInfo` isDead) **e** distanza dalla partenza ≤ `BuildersTM.COMMANDER_REACH` (1) × distanza partenza–centro mappa.
- **A2**: `EnemyAM:drop` ricorda il metallo solo se la cella dell'ultimo turno è `ours` o `contested` per `TerritoryAM:TerritoryAt(layer, cella)` (layer G/A/S dell'unità).
- **Tipo di lab** (`tactic_labs.lua`, parametri in cima): candidati = lab del `BUILDS` del comandante con `isFactory`, `techLevel < 2` (gli hover sono 1.5) e senza unità aeree (`Toolbox.MakesAir`). Ogni lab si valuta **nel posto dove BuildingsTM lo aprirebbe** (`LabSite`: nucleo o `bestCandidate`, niente preso): senza posto è fuori (`out=place`: cantiere navale e piattaforma hover galleggiante senza acqua entro `LAB_REACH`). Per ogni unità dell'esercito (`LotsGM` army): `MapGM:NetworkShare` (parte delle celle e degli spot della sua componente) e parte dei bersagli raggiunti; medie sulle unità. `vote` = media di area e spot, ciascuna sul miglior lab (STAI); considerazioni `vote` lineare 0→1, `reach` lineare 0→0,5 (veto a 0); per `HOVER_WEIGHT` = 0,05 se più di metà dell'esercito è `hov`. A parità vince l'ID più basso. Bersagli: quelli dell'ultima scelta di `CompositionTM`, altrimenti le partenze dei nemici vivi.
  - Primo lab (`FirstLab`, chiamato da `BuildersTM:setFaction`): se tutti sono a 0, il miglior `vote × peso` fra quelli con posto; se nessuno, il lab di `FactionLists`. Riga `[SGO lab] team=… frame=… choice=first chose=… <lab>:<score>(vote=…>…,reach=…>…,weight=…)` sempre scritta (il prefisso `[SGO lab]` era già usato da `LabsTM`, per questo `choice=`).
  - `BuildersTM.FACTION` è ora una **copia per team** con `lab` = lab scelto e `builder` = il costruttore più economico che fa (`FactionLists` non cambia). I controlli «è un nostro lab» (`labPosition`, `closestLab`, `labFinished`) valgono per ogni lab (`isFactory`). `behaviours.lua` mette `LabsB` su ogni lab non aereo che il comandante costruisce e `BuildersB` sui loro costruttori.
- **Opzione `lab`** (famiglia build, `pending` 1, peso 1, input `newLab`): 1 solo se c'è almeno un lab pronto e **ogni** lab pronto ha la riga `none reaches`/`none hits` per `army` (`CompositionTM.UNREACHED`); sceglie fra gli altri tipi (esclusi quelli che abbiamo) con la stessa utility, senza ripiego; scelta rifatta ogni `LAB_RECHECK` = 900 frame, riga `choice=none reaches` quando cambia. La esegue `BuildersTM:tryNewLab`.

**Voto dei lab** (avvio di 1 minuto; arm e cor uguali in tutte e tre):

| mappa | scelto | bot | veicoli | hover | navale / hover galleggiante |
| --- | --- | --- | --- | --- | --- |
| Shore_to_Shore_V3 | lab bot | 0,15–0,21 (vote 0,36–0,41, reach 0,20–0,25) | 0,11 (reach 0,17) | 0,05 (vote 1, reach 1) | fuori: nessun posto in acqua vicino |
| Comet Catcher Remake 1.8 | lab bot | 1,00 | 0,97 | 0,05 | fuori |
| Eye of Horus 1.7.1 | lab bot | 1,00 | 0,92 | 0,05 | fuori |

Su Shore_to_Shore arrivano solo le unità anfibie del lab bot (un quarto); il lab hover arriva a tutto ma resta a 0,05.

**Partita** (`n_dsd8_ffa8.txt`, 30 minuti, velocità massima, `STATS` acceso in `BuildersTM` e `TacticTM` per la partita):
- Lab: tutte e tre le SGO **lab bot** (0,84–0,85 contro veicoli 0,75–0,76, hover 0,05). Nessuna riga `none reaches`: l'opzione `lab` non è mai scattata.
- **Vivi a 30 minuti: solo BARb 6 e 7.** Morti (ultimo minuto con unità): SGO leg (2) al **12**, STAI 1 al 15, SGO cor (0) e arm (3) al **16**, STAI 4 al 23, BARb 5 al 27. Peggio di T56 (arm vivo a 30).
- Comandanti: tutti e tre morti (deathmode com). Si sono fermati a lavorare in base più volte (27 righe `[SGO commander] … home`: dopo ogni stop un mex della metà si libera e lo riprende). Ultime posizioni note: cor 3873,6867 (min 15), leg 3699,3456 (min 10), arm 7200,6112 (min 16). Nessun mex lontano come in T56; sono morti con la base.
- `advantage` ai minuti 5 / 10 / 15 / 20: cor 0,42 · 0,35 · 0,16 · morto; leg 0,70 · 0,99 · morto; arm 0,51 · 0,93 · 0,15 · morto. (T56: cor 0,41 · 0,44 · 0,10; leg 0,54 · 0,61 · 0,59; arm 0,46 · 0,17 · 0,07.) Picchi sopra 1 al minuto 6–7, 9, 11 e 14. Più alto di T56 nei minuti 5–10 per leg e arm; ancora quasi sempre sotto 1.
- Tempi: `TacticTM` **0,247 ms** in media, 3,2 al massimo (T56 0,240 / 2,2); `BuildersTM` 0,046 / 4,2. `Init`: `ArmyGM` 23 ms, `MapGM` 1188, `BuildGM` 2625, `PlacesGM` 550. Errori di SGO: nessuno.

**Problemi**
- Le tre SGO muoiono entro il minuto 16 nella FFA a 8, con il comandante in base: la causa non è più la metà del comandante, ma la base che non regge (come in T56 per cor e leg).
- La scelta `LabSite` dipende dalla cella del lab entro `LAB_REACH` (2 celle): su Shore_to_Shore il cantiere navale è fuori perché l'acqua è più lontana.
- `newLab` usa i bersagli dell'ultima scelta di `CompositionTM` (quelli dell'ultimo lab che ha scelto).

**Domande**
- `HOVER_WEIGHT` = 0,05 va bene? Con questo valore l'hover vince solo se nessun altro lab ha un voto sopra 0,05 e arriva a qualcosa.
- Il cantiere navale deve stare entro 2 celle dalla partenza (come gli altri lab) o va bene un raggio più largo per l'acqua?

### T56 (agente locale, 7 dicembre 2026) — verificato dal coordinatore (risposte dell'utente: comandante contro i nemici vivi e fino al centro mappa, memoria solo dei nemici nel nostro territorio o al confine, prova in T57a)

**Fatto**: parti A, B e C in cinque commit di codice: «SGO EnemyAM: …» (`enemy_am.lua`, spec, `spec/support/sgo_team.lua`), «SGO CompositionTM: …» (`composition_tm.lua`, spec), «SGO BuildingsTM: …» (`places_gm.lua`, `buildings_tm.lua`, `army_gm.lua`, `builders_b.lua`, `labs_b.lua`, spec di buildings e labs), «SGO TacticTM: …» (`tactic_tm.lua`, `openings.lua`, spec), «SGO BuildersTM: …» (`builders_tm.lua`, spec); questo è il commit «Handoff», con lo startscript nuovo `n_dsd8_ffa8.txt`. Loader, `shard_runtime/`, STAI e `Shard/` non toccati; `STATS` spento in tutti i moduli (acceso solo per la partita, con una sonda temporanea delle celle in `BuildingsTM`, tolta). Controlli: `lx test` **3618 ok**, 0 falliti, 1 pending (`def_invariants_spec`), anche con `--shuffle`; spec di SGO 757 ok; `.emmyrc.json` ripristinato; StyLua ok (17 file); `luacheck` 0 / 0 in 17 file; EmmyLua 0 warning e 0 errori nei file toccati (i 15 errori del repo sono altrove); `run_engine_tests.sh` `RESULT: ok`.

**Scelte**
- **Radar e torretta in base** (A1): **subito dopo `START`**, nel passo `nano` di ogni strada, al costruttore che fa già la LLT (strada 1 il comandante, strade 2 e 3 `builder1`): lavori `baseRadar` e `llt`, il radar prima. Sono fuori dalla quota della difesa (`TacticTM:OpeningBuilt` li segna, `UnitBuilt` non li conta in `spentDefence`). In partita: radar e torretta di base fatti da tutte e tre le SGO fra i frame 6144 e 7510.
- **Comandante** (A2, `TEMPORARY`): finita l'apertura prende i mex liberi della nostra metà, il più vicino prima (`need = "half"`), poi lavora in base (`intentJob` senza mex) e lo scrive una volta (`[SGO commander] … home at x,z`, con STATS). Nelle strade 2 e 3 i lavori `frontMex`/`frontTower`/`frontRadar` sono solo dei costruttori; per il comandante anche `tryRadar`, `mayDefend` e l'aiuto restano nella nostra metà.
  - **Metà della mappa**: avevo scelto `ControlAM:Ratio ≤ 1` (cammino dalla nostra base contro quello dalla base nemica). **La partita ha mostrato che in FFA è sbagliato**: `ControlAM` ha **una sola** base nemica (quella di `BlobsAM` appena si vede un edificio), quindi «la nostra metà» era la metà contro un solo nemico. Il comandante cor (team 0) è andato a fare mex a 1872,4000, vicino alla base di leg (team 2), ed è morto lì al minuto ~16; quello di leg ha preso mex più vicini alle partenze di BARb (team 6) e STAI (team 4). **Corretto dopo la partita**: un punto è nostro se è più vicino alla nostra partenza che a quella di **ogni** nemico, vivo o morto (in linea d'aria, pari = del nemico). Spec nuovo: un secondo nemico più vicino al mex blocca il comandante anche quando `ControlAM` dice «nostro» (fallisce con il codice di prima). **Questa correzione non è provata in partita** (regola di una partita sola).
- **Memoria del nemico** (B3): `EnemyAM` ricorda il metallo di un'unità mobile armata uscita dalla vista o dal radar e lo dimezza ogni `ENEMY_MEMORY_HALF` = 5400 frame (3 minuti, `TEMPORARY`); sotto 1 metallo la dimentica; la dimentica anche quando torna in vista o muore. `advantage` usa `ArmyMetal() + RememberedMetal()`.
- **Scout di ripiego** (B4): la più economica dell'esercito del lab (metallo, a parità l'ID più basso), 1 a lotto.
- **`unseen`** (B5): `AIR_INCOME_UNSEEN` = 10. Reddito < 10 → niente; ≥ 15 → `income`; fra 10 e 15 → `income+unseen` solo se una partenza nemica non è vista.
- **Blocchi** (C6): ogni cella ha una maschera dei lati aperti verso celle dello stesso blocco (stesso ruolo eco e stesso edificio); il corridoio si lascia solo sui lati chiusi. Quando una cella nuova si unisce, le celle vicine rifanno i posti liberi (`relayout`): i posti presi restano, i liberi vecchi diventano `DROPPED` e se ne aggiungono di nuovi, le chiavi non cambiano. `CORRIDOR` = 16 (`TEMPORARY`). Prova di trappola invariata.
- **Lab** (C7): `PlacesGM:FacingOf(i)` = `GetFacing` di STAI (asse su cui la cella è più lontana dal centro). Posti del lab calcolati solo quando servono (lazy), quelli dal lato della porta prima. La cella davanti alla porta (`Front`) non si apre mai, e un lab non si mette dove quella cella manca o è già aperta. Un solo lab per cella. Il punto di raccolta (`LabsB`) va nella cella libera davanti alla porta (`2 · CORRIDOR + 32`).
- **Nano** (C8): ogni cella eco si dispone con un posto per una nano (nello spazio libero, o togliendo al massimo `NANO_DROPS` = 2 posti in fondo), salvo che sia già coperta da una nano posata di un'altra cella: coperta vuol dire distanza ≤ raggio − `NANO_COVER` (0,5) · lato della cella (`NanoReach` ≤ 1). Il posto della nano non viene mai tolto da un `relayout`.
- **Reclaim** (C9): se una cella eco non coperta non ha posto per una nano, `NanoRoom` reclama un pannello nella cella meno coperta (un reclaim alla volta, `[SGO reclaim]` sempre scritto) e poi ci costruisce la nano. Senza motivo (`covered when laid out` o `no room when laid out`) scrive `Warn` («no place for a nano turret without a reason»).

**Valori di partenza**

| parametro | valore | da dove |
| --- | --- | --- |
| `PlacesGM.CORRIDOR` | 16 elmo, `TEMPORARY` | utente (24 se si incastrano) |
| `NANO_DROPS` | 2 posti tolti al massimo per la nano | prima taratura |
| `NANO_COVER` | 0,5 cella di margine sul raggio | prima taratura |
| `ENEMY_MEMORY_HALF` | 5400 frame (3 min), `TEMPORARY` | compito |
| `AIR_INCOME_UNSEEN` | 10 (contro `AIR_INCOME` 15) | compito |
| metà del comandante | più vicino alla nostra partenza che a ogni partenza nemica | scelta (vedi sopra) |

**Celle negli spec** (stessa mappa finta): solari, 4 celle in un blocco 2×2 **36**, 4 celle separate **16** (prima di T56, corridoio 32: 16). Una cella sola: 4 solari o 16 pale, come prima.

**Partita** (`n_dsd8_ffa8.txt`, DSD 8 Way 1.1, FFA a 8, 30 minuti, velocità massima, STATS acceso). Partenze nell'anello: 3 7 0 4 2 6 1 5. SGO: team 3 arm, team 0 cor, team 2 leg; BARb easy: 7, 6, 5; STAI: 4, 1. **Le SGO non sono mai vicine**: fra 3 e 0 c'è 7, fra 0 e 2 c'è 4, fra 2 e 3 ci sono 6, 1, 5. (Una prima partenza è caduta in 1 s per il nome della mappa, che è «DSD 8 Way 1.1»: non è una partita.)
- **A 30 minuti nessun vincitore; vivi: BARb team 6** (293 unità, 36 mex) **e SGO arm team 3** (11 unità, 9 mex, un costruttore). Morti (ultimo minuto con unità): STAI 1 al 4, STAI 4 all'8, **SGO cor (0) al 16**, **SGO leg (2) al 17**, BARb 5 al 22, BARb 7 al 27.
- **Comandanti morti**: cor e leg (deathmode com: con il comandante muore il team), arm vivo a 30 minuti. Cor è morto andando al mex 1872,4000, vicino alla base di leg (errore della metà, vedi sopra).
- **Mex del comandante dopo l'apertura** (ordini): cor 12, leg 15, arm 7; 5 su 34 erano più vicini alla partenza di un altro nemico (leg 3, cor 1, arm 1), due erano negli angoli della mappa a ~4000 elmo dalla partenza (cor 1480,9976, arm 9976,8776). **Nessuno si è mai fermato** (nessuna riga `[SGO commander]`): con la metà di `ControlAM` c'era sempre un mex libero «nostro».
- **Pannelli** (la mappa ha vento: pale, niente solari). Posti presi / posti, per blocco:
  - cor (0): blocco di 3 celle (maschere 1, 10, 4), **53 posti** + 2 nano (11 + 22 + 20); pale 17/29 a 5 min (2 celle), 31/53 a 10, 41/53 a 15, poi base distrutta.
  - leg (2): blocco di 2 celle (4, 8), **29 posti** + 2 nano (11 + 18); 11/29 a 5, 16/29 a 10, 0 a 15.
  - arm (3): blocco di 2 celle (1, 2), **29 posti** + 2 nano (10 + 19); 15/29 a 5, 1/29 a 10; le pale rifatte fino a 16 (min 14) e di nuovo distrutte al 15; poi nessuna.
  - Prima di T56 una cella di pale aveva 16 posti (4×4): il blocco di 3 celle di cor ne ha 53 contro 48; nei blocchi di 2 celle la prima cella, disposta da sola con il posto della nano, ha 10–11 posti, la seconda 18–19 (un lato aperto).
- **Lab**: cor porta a nord (2), leg a est (1), arm a ovest (3): tutti verso il centro. **Pista d'uscita libera**: in ogni sonda (5, 10, 15, 20, 25, 29, 30 min) la cella davanti alla porta non è mai aperta e non ha edifici di nessun team.
- **Nano per cella**: cor, 2 posti nano nel blocco di 3 celle (la terza cella coperta, `NanoReach` 0,76), tutte e 2 fatte a 10 min, più 1/1 nella cella del lab; leg 1/2 nel blocco a 5 e 10 min, 1/2 nel lab a 10; arm 0/2 a 5 e 10, 1/2 a 15.
- **Reclaim**: 0. Nessun `Warn` «no place for a nano turret without a reason».
- **Costruttori bloccati**: nessuno (`trapped=none` in tutte le 90 righe di `[SGO builders]`). Lavori fermati: 17 mex, 9 defence, 4 wind, 4 nano; 3 «the place is blocked» (mex).
- **`advantage`** (minuti 2 / 3 / 4 / 5 / 8 / 10 / 12 / 15):
  - cor 1,43 · 2,00 · 0,75 · 0,41 · 0,37 · 0,44 · 0,22 · 0,10;
  - leg 1,30 · 2,30 · 0,65 · 0,54 · 0,41 · 0,61 · 0,50 · 0,59;
  - arm 1,54 · 2,44 · 3,34 · 0,46 · 0,33 · 0,17 · 0,14 · 0,07, poi 0,04–0,92 fino al 30.
  - T55: quasi sempre sopra 1,5. Ora sopra 1,5 solo nei primi 3–4 minuti, poi sempre sotto 1. Nella FFA la memoria somma gli eserciti di tutti i nemici, anche quelli che combattono fra loro.
- **Torri e AA** dall'utility (righe `[SGO defence]`):
  - cor: corllt 1, corhllt 4, AA corrl 1 e cormadsam 5 (aria vista al frame 22389);
  - leg: leglht 7;
  - arm: armllt 3, AA armrl 5 (aria vista al frame 17774).
  - Punti con 1–12 spot nella gittata. Quota della difesa 0,00–0,12 finché il team è vivo; arm 0,36 al minuto 18, quando quasi tutto il resto era distrutto.
- **Scout**: arm armflea (lab con scout), 4 lotti, 20 unità; cor 8 di 9 lotti fatti, 43 metallo l'uno (corak, il ripiego più economico); leg 4 di 5 fatti, 0 vivi al minuto 15 (lab distrutto).
- **Energia sotto 100** (righe di `EconomyTM` da vivo): cor 19/67, leg 24/71, arm 63/120. **Eccesso di metallo** (massimo per tratto di 5 minuti): cor 0 sempre; leg 20 / 30 / 57 nei minuti 5–20; arm 21–24 dal minuto 10.
- **Tempi**: `TacticTM` 0,240 ms in media, 2,2 al massimo; `BuildingsTM` 0,002 ms in media, 0,1 al massimo; `BuildersTM` 0,052, 8,2 al massimo; `AttackTM` 0,581; `ControlAM` 7,7 al massimo.
  - `Init` globale di SGO: `ArmyGM` 21 ms, `MapGM` 1136, `BuildGM` 2637, `PlacesGM` **558** (~4,35 s in tutto, la mappa più grande finora).
  - Con il codice di HEAD (partita di misura da 1 minuto, stessa mappa) `PlacesGM` fa 475 ms e 1449 KB, contro 558 ms e 1692 KB ora.
  - Errori di SGO: nessuno.

**Problemi**
- La metà del comandante con `ControlAM` (corretta, non provata in gioco): due comandanti su tre sono morti, uno di sicuro fuori dalla sua metà.
- Le basi di cor e leg sono cadute fra il minuto 10 e il 15 (pale da 41 a 0 per cor), quella di arm due volte; con l'`advantage` basso le torri arrivano, ma sui gruppi di mex lontani e non in base.
- `advantage` ora quasi sempre sotto 1 in FFA: la memoria somma eserciti di nemici diversi, e un'unità uccisa da un altro team fuori dalla nostra vista resta ricordata fino al dimezzamento.
- La prima cella di un blocco di pale, disposta da sola con il posto della nano, ha 10–11 posti (16 in una cella piena senza nano); quando arriva la seconda cella si ridispongono solo i suoi posti ancora liberi.

**Domande**
- Metà del comandante: va bene la linea d'aria contro tutte le partenze nemiche, morti compresi? Oppure solo i nemici vivi, o in più un limite di distanza dalla base, visto che gli angoli della mappa dietro di noi sono a 4000 elmo?
- `advantage` in FFA: contare la memoria solo per i nemici vicini (per esempio quelli della metà o delle celle di contatto) o dividerla per il numero di nemici vivi?
- Una partita di prova della correzione del comandante in T57?

