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

### T81 — aria da tutte le parti: caccia, bombardieri, gunship, antiaerea (mobile, fissa, produzione), stop dell'aria, sweep (Opus 5.5, impegno high)

*Perché opus alto*: missioni nuove dell'aria, produzione e antiaerea su più moduli; lungo e **senza l'utente**.

**Regole come T74–T80: niente domande** (scelta più coerente con `decisioni.md` — «Attuatori e combattimento», «Idee dal panorama» n. 12, decisioni sull'aria di T63c — e con `.ai-notes/attuatori.md` §3 e §12, scritta con il perché in una riga); parte bloccata → spenta o tornata indietro, perché, avanti; **risultati e push dopo ogni parte**; priorità se manca tempo: R, D, 1, 4, 2, 5, 3, 6. Branch **`sgo1`**. Prima riga: il modello. **Risultati corti.** Framework e STAI non si toccano. Numeri nuovi in cima con `--@tune`. Infolog in `~/.spring/infologs/sgo/` con `SGO_TASK=T81`. **Al più due partite** (regola dell'utente).

**Cosa c'è**: ruolo `air` di `StrategyAM` (bandiere) e lab aerei che fanno per lo più caccia (`CompositionTM:fighters`, utente in T63c); ordini `antiair` (light/heavy) → `StaticTM:SetAir`; ordini `bomb` aperti da `strategy_reactions.lua` se una squadra SGO ha l'aria, **ma nessuno li esegue**; in `MilitaryTM` gli aerei fanno squadre d'esercito per `mtype` aria con attack e defense (decisione del 10 dicembre, «fino alle loro missioni»); antiaerea mobile agganciata alle squadre d'attacco (T73b, `AA_PER_ATTACK`); scout aerei con la missione scout (T79).

**R. Resti di T80, prima dell'aria** (piccoli): (a) un raid **per strada** se ne va solo se un nemico viene **verso** la squadra e la raggiunge prima del bersaglio, non per un esercito vicino (T80: 398 raid su 453 usciti per strada, mediana 9,5 s); (b) la ritirata va al **punto sicuro più vicino** (`RetreatPoint`: torre, ancora coperta, squadra vicina), il rally solo se non c'è altro (T80: 75–80% delle morti in ritirata verso il rally, oltre 20 s di strada). Scrivi cosa cambia.

**D. Diagnosi** (prima di cambiare, sugli infolog di T78–T80 se ci sono righe utili, altrimenti dalle prime partite di questo compito): quanti aerei facciamo e di che tipo, cosa fanno, come muoiono (antiaerea fissa, caccia nemici), quanta aria nemica vediamo e cosa ci distrugge, quanto uccide la nostra antiaerea. Tabella corta.

**1. Caccia, missione `airpatrol`** (`military_airpatrol.lua`): i caccia (aerei che colpiscono l'aria più della terra, come `CompositionTM:fighters`) in PATROL sopra ciò che va protetto (base, ancore, squadre nostre che prendono danni dall'aria, fronte), dove la minaccia aerea nemica vista è più alta; **reazione a evento** all'aria nemica vista (intercetto, poi di nuovo in pattuglia); non attaccano la terra; evitano l'antiaerea nemica (strato A di `ThreatAM`).

**1b. Caccia, regole dell'utente** (10 dicembre 2026): intercettano l'aria nemica **puntando su bombardieri e gunship, non sui caccia** (innocui per noi); **scortano i bombardieri** restandogli intorno (GUARD sul capo della squadra di bombardieri o PATROL intorno a lei) per tutto il viaggio.

**2. Bombardieri, missione `bomb`** (`military_bomb.lua`): gli ordini `bomb` di `StrategyAM` (concentrazione di eco nemica) e, senza ordine, eco nemica preziosa lontana dall'antiaerea; squadre di **unità uguali** partite insieme (come i raid, T80); percorso che evita l'antiaerea (COSTS dallo strato A), ATTACK sull'edificio **che fa più «boom»** (utente): la scelta del bersaglio usa l'esplosione alla morte degli edifici (dai dati delle unità, `ArmyGM`: danno e raggio dell'esplosione) **e la reazione a catena** (gli edifici vicini dentro il raggio che a loro volta esplodono): fusion, advanced fusion, geotermiche di livello 1 e 2, convertitori; **una concentrazione di fusion e advanced fusion è il bersaglio migliore**; le fabbriche sono bersagli buoni ma non i migliori; poi ritorno; con la scorta dei caccia se la minaccia aerea nemica lungo la strada è alta (se facile). Numeri dai dati e dai layer (decisione: non quelli di STAI).

**2b. Scout aerei** (utente): quelli di **livello 1** fanno la missione scout (T79) e **ne servono la metà di quelli di terra** (voluti aerei = 0,5 × voluti di terra); al **livello 2** si usano gli aerei radar/sonar, **che costano**: pochi, come radar volanti sopra il fronte, lontani dall'antiaerea, non per esplorare a caso. Scrivi quali unità sono per fazione.

**3. Gunship**: aerei che colpiscono la terra e non sono bombardieri: squadre come l'esercito (attack, defense) **o raid** se veloci (stesse regole del raid di T80); scegli e motiva.

**4. Antiaerea**: (a) **produzione** in `CompositionTM`: domanda di antiaerea mobile come `RaidWant` (aria nemica vista, danni presi dall'aria dalle nostre squadre, `DamageAM`), curva scritta; (b) agganciata alle squadre d'attacco come in T73b, e anche alle guarnigioni delle ancore che prendono danni dall'aria; (c) **fissa**: `StaticTM` mette l'antiaerea dove ci colpiscono dall'aria (danni aerei per cella) oltre che per gli ordini `antiair`; controlla che le due cose non si contraddicano.

**5. Stop dell'aria** (BARb `aa_threat`): quando l'antiaerea nemica (metallo delle statiche e mobili che colpiscono l'aria, visto o ricordato) supera una quota della nostra aria, la produzione d'aria cala (peso del ruolo `air` e dei lab aerei in `TacticTM`, `CompositionTM`); si riprende quando scende. Curva scritta.

**6. Sweep** (decisione: sweep = scout): gli ordini `sweep` di `StrategyAM` (zone con mine) li esegue la missione scout con l'unità più economica che passa sopra la zona (qualche MOVE che la attraversa); riga `sweep`.

**7. Scatola nera e partite**: righe `air` (missione, bersaglio, esito), `bomb`, `airpatrol` (intercetti), antiaerea prodotta e uccisioni; `blackbox.py`: aerei per tipo, morti e cause, aria nemica vista, uccisioni della nostra antiaerea, bombe e metallo eco ucciso. **Due partite**: **Eight Horses a** e **All That Glitters a** (confronto con T80), 8 SGO contro 8 BARb easy, 30 minuti. Tabella e due righe di lettura.

**8. Controlli** dopo ogni parte con codice: `lx test` nei due ordini e con `--shuffle`, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.

## Risultati

### T81 (agente locale, 10 dicembre 2026)

Modello: **Opus 5.5**.

**Parte R** — `4040fe3cc6` («SGO MilitaryTM: a raid leaves on the way only for an enemy that catches it; …»).
- Diagnosi sugli infolog di T80 (morti in ritirata, metallo, per come è finita l'ultima missione della squadra): le morti «verso il rally» erano per lo più **ritorni a casa senza scontro** (`goBack` dopo una missione finita, una squadra che si forma lontano, uno split: EH 6,1 k, ATG 4,6 k), **raid usciti** mandati al rally (EH 2,9 k, ATG 0,7 k) e **ritirate vere senza un posto sicuro** (ATG 5,1 k, EH 0,3 k).
- (a) Per strada il raid guarda solo un blob mobile armato che **viene verso** la squadra (velocità verso di lei) ed entra in `ENGAGE_RADIUS` (+ raggio) **prima che la squadra arrivi** al bersaglio (linea dritta alla velocità dei raider, la squadra come ferma; `raidCaught`); allora la stima con gli arrivi sotto `RAID_ENTER` → via. Un esercito vicino e fermo, o che arriva dopo, non fa uscire. Al bersaglio invariato (in tempo).
- (b) `RetreatPoint`: il più vicino sicuro fra torre, ancora coperta, squadra **e il primo punto sicuro della strada verso il rally**, ora un punto ogni `ROUTE_STEP` 400 (`RoutePoints`, prima solo le svolte e solo se nient'altro); il rally solo se nessuno. Il raid uscito senza un nuovo bersaglio va lì (lungo la strada cara), non più al rally. Il ritorno a casa senza scontro (`goBack`) ha il tipo `home` nella riga `fallen` (`back=home`), per non confonderlo con le ritirate.
- Spec: 2 nuovi (per strada solo per chi raggiunge; punto della strada più vicino di una torre), 2 adattati. `lx test` 4334 ok, 0 falliti, 1 pending (normale, `SPEC_ORDER=reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte D** — dagli infolog di T79–T80 (righe `lost`, `hit`, `kill`, `mission`; tipi d'aria dal motore, partita da 0 minuti):

| | EH a (T80) | ATG a (T80) | Hellas a (T79) |
|---|---|---|---|
| nostri aerei morti (n, metallo) | 0 (nessun aereo) | caccia 115 (4,6 k), bombardieri 6 (0,6 k) | caccia 49 (3,6 k), scout aerei 9 (0,5 k) |
| chi li uccide (n) | — | antiaerea mobile 70, armsam/cormist 29, fissa 9, caccia 6 | corban 15, cormist/armsam 15, mobile 3, caccia 3 |
| cosa fanno | — | attack/defense/raid/hold con la terra (45 viaggi `mtype=air`) | attack/defense/hold (41) |
| aria nemica: danni a noi (metallo perso) | bombardieri 1,2 k (1,0 k) | 1,9 k (1,0 k) | 2,6 k (1,1 k) |
| aria nemica uccisa (n, metallo) | 21 (1,8 k) | 38 (2,2 k) | 21 (1,4 k) |

- Lettura: l'aria di BARb easy è poca (1 k di nostro metallo perso in 30 minuti); i nostri caccia muoiono andando con le squadre di terra contro l'antiaerea mobile (su ATG 115 caccia, quasi tutto il nostro aereo). Le righe di T78–T80 non dicono chi uccide (niente `killer` nella riga `kill`): l'antiaerea nostra non si misura, se ne contano le uccisioni d'aria con la riga nuova `aakill` (parte 7).

**Parti 1, 1b, 2, 3** — `4456d2b90e` («SGO MilitaryTM: the missions of the air, airpatrol for the fighters and bomb for the bombers»), file nuovi `military_air.lua`, `military_bomb.lua`.
- Tipi (`MilitaryTM.AirKind`, dalle categorie di `ArmyGM`): caccia, bombardiere (con danno a terra: legcib, armstil, legmineb esclusi), gunship. Caccia e bombardieri escono da attack e defense (`Fits` nuovo, `NotAirMission`); i gunship restano lì.
- **airpatrol** (caccia, peso 2): scorta prima (una squadra di bombardieri in missione con meno caccia dei suoi bombardieri, almeno `ESCORT_FIGHTERS` 2: GUARD sul primo bombardiere per tutto il viaggio; i caccia che arrivano dopo si uniscono); altrimenti PATROL dal punto più premuto verso il centro della mappa per `PATROL_SPAN` 600. Punti: ancore (la base prima) e squadre nostre di terra attive; pressione = metallo di bombardieri e gunship nemici visti entro `PATROL_RADIUS` 1500 + danni degli aerei a noi lì (`DamageAM`, campo nuovo `air` per cella che sfuma); scartati i punti con antiaerea nemica (`ThreatAM` strato A) sopra `AIR_RISK` 0; nessuna pressione → la base. Due pattuglie allo stesso punto diventano una. Ogni `AIR_LOOK_FRAMES` 90 si sposta se un altro punto preme `AIR_MOVE` 1,5 volte di più.
- **Intercetto** (evento `UnitEnteredLos` di un bombardiere o gunship, e a ogni sguardo): il più vicino al punto entro `INTERCEPT_RADIUS` 2500, fuori dall'antiaerea nemica, ATTACK; i caccia nemici no. Fine: ucciso, sparito, sotto antiaerea, `INTERCEPT_FRAMES` 900; poi di nuovo pattuglia. I caccia non attaccano la terra (non hanno armi per farlo).
- **bomb** (bombardieri di un solo tipo, almeno `BOMB_UNITS` 3, peso 2): bersaglio = edificio nemico visto con il valore di «boom» più alto: metallo (+ energia / `BOMB_ENERGY` 60) suo e della **catena**: gli edifici dentro l'esplosione alla morte (danno, raggio, edge dai dati, `ArmyGM.boomDamage/boomRadius/boomEdge`, nuovi) muoiono se la somma dei danni arriva alla loro salute, e così via (`CHAIN_MOST` 40). Fabbriche a `FACTORY_WEIGHT` 0,5. Punteggio = valore × ordine (`BOMB_ORDER_BOOST` 2 entro `BOMB_ORDER_RADIUS` 1500 da un ordine `bomb`) × sicuro (`BOMB_RISK_HALF` 300 / (300 + antiaerea sommata sulle celle della strada)) / (secondi in linea d'aria + `BOMB_TIME` 30); dei `BOMB_CHOICES` 4 migliori si guarda la strada. **Strada dell'aria** (`AirRoad`): A* di `PathGM` sulle celle con `AIR_COST` 60 dove l'antiaerea nemica arriva; MOVE di svolta in svolta, ATTACK sul posto del bersaglio (un edificio fuori vista non è un bersaglio per l'engine). Bersaglio morto → nuova scelta o a casa. Ordini `bomb` di `StrategyAM` riaccesi (`BOMBS = true`).
- Esempio dai dati: fusion 2650 di danno su 240 elmo; advanced fusion e advanced geo 10600 su 640 (uccidono una fusion a 200 elmo: 7300 > 3800–4600 di salute); convertitori 167 di salute.
- **3, gunship**: restano nelle squadre d'esercito (attack, defense), non raid. Perché: i gunship di livello 1 vanno a 150–185 elmo/s (i caccia a 290), il raid è fatto per la terra (strada cara di `PathGM`, `raidCaught` sui blob di terra) e i raider di `ArmyGM` sono solo di terra.
- Spec: 5 nuovi (caccia in pattuglia separati dalla terra; intercetto sì/no e riga; valore della catena e scelta del bombardiere; strada dell'aria con le svolte; scorta e sua fine), 3 adattati (opzioni militari, risposta a una concentrazione: `bomb`). `CMD.ATTACK` aggiunto allo stub dei comandi (prima era nil: un test passava a vuoto). `lx test` 4339 ok, 0 falliti, 1 pending (normale, `SPEC_ORDER=reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`; avvio in partita senza errori.

**Parte 4, antiaerea** — `90c0421f5b` («SGO antiair: mobile antiair wanted for the planes seen and the damage they did, …»).
- (a) **Produzione**: `MilitaryTM:AAWant` (in `military_air.lua`) = quota di metallo dell'esercito voluta in antiaerea mobile = `AA_SHARE` 0,2 × d / (d + `AA_WANT_HALF` 600); d = metallo di bombardieri e gunship nemici in vista + danni degli aerei all'ally team (`DamageAM:AirDamage`, che sfuma; `DAMAGE_WEIGHT` 1 per metallo). 0 senza domanda, 0,1 a 600, 0,2 al massimo; ricalcolata ogni `AA_LOOK_FRAMES` 150. `CompositionTM`: considerazione nuova `aa` come `raid` (lack = parte della quota voluta che manca, da `LabsTM:AntiairMetal`, nuovo; per l'antiaerea lack, per gli altri 1 − lack, floor 0,5).
- (b) **Agganciata**: una squadra «colpita dall'aria» (`airHit`: un attack con `airOnAttacks` come in T73b, o una guarnigione con danni aerei entro `AA_ANCHOR_RADIUS` 1200 dalla sua ancora) viene prima per l'antiaerea, al più `AA_PER_ATTACK` 2 per squadra; un'antiaerea con una squadra quieta va da quella colpita (contatore `aa_garrison`). Nessun supporto segue più raid, airpatrol, bomb.
- (c) **Fissa**: in `StaticTM` i danni aerei entro `AIR_DAMAGE_RADIUS` 1000 da un punto sono minaccia d'aria vista lì (`AIR_DAMAGE_WEIGHT` 1); i punti si riguardano quando il totale cambia di `AIR_DAMAGE_CHANGE` 100. Le torri degli ordini `antiair` usano lo stesso punto migliore dello strato A (`OrderPlace`), quindi le due cose vanno nello stesso posto; `hold` limita solo il minimo, come per gli aerei visti.
- Spec: 3 nuovi (domanda e lack; guarnigione colpita, due al massimo; torre d'aria dove ci colpiscono e ordine lì), 3 adattati (righe). `lx test` 4342 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 5, stop dell'aria** — `32bea21792` («SGO air stop: fewer planes while the antiair of the enemy is over a share of ours, …»).
- `MilitaryTM:AirGo` (0–1, ogni `AIR_STOP_FRAMES` 300): r = antiaerea nemica / max(metallo dei nostri aerei d'esercito, `AIR_STOP_LEAST` 300). Antiaerea nemica = metallo degli edifici visti e vivi che colpiscono l'aria + mobili di terra che la colpiscono, visti, poi ricordati a metà ogni `AA_MEMORY_HALF` 5400 fuori vista, fino alla morte. **Curva**: 1 fino a r = `AIR_STOP_FROM` 1,5, 0 da `AIR_STOP_TO` 4, retta fra i due (r = 2,75 → 0,5); la produzione torna quando r scende. Riga `airstop` a ogni cambio di `AIR_STOP_STEP` 0,25 e a 0 e 1.
- `TacticTM`: la bandiera `air` × AirGo nella quota dei lab per ruolo (`labRoleQuota`: a 0 il lab d'aria non produce) e nella scelta del lab del ruolo (`RoleLab`: nessun nuovo lab d'aria sotto `LAB_MIN`).
- `CompositionTM`: un lab d'aria faceva **solo caccia** (T63c), quindi la missione bomb non aveva bombardieri. Ora fa i suoi bombardieri mentre sono sotto `BOMB_SHARE` 0,35 × AirGo del metallo dei nostri aerei, con un edificio nemico da bombardare (`Booms`) e almeno un aereo già fatto; altrimenti caccia. A stop pieno, solo caccia (difendono sopra di noi, lontano dall'antiaerea). Gunship: nessun cambio (non prodotti dai lab d'aria, come prima).
- Spec: 3 nuovi (curva con memoria e morte, riga; quota e lab del ruolo; bombardieri o caccia). `lx test` 4345 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 2b, scout aerei** — `057ec8bd00` («SGO scouts of the air: …»; con la riga `airstop` ora solo con la scatola nera).
- Tipo dello scout (`LabsTM.ScoutKind`): terra; aereo; **aereo radar** con radar ≥ `RADAR_PLANE` 2000 elmo. Per fazione (dai dati): livello 1 armpeep (radar 1140), corfink (1120); Legion nessuno scout aereo di livello 1 (il lab d'aria fa scout del suo esercito); livello 2, radar armawac (2500, sonar 1200), corawac (2400), legwhisper (2400); idrovolanti armsehak (2250) e corhunt (2200), radar anche loro.
- Livello 1: missione scout com'era (gli aerei vanno già dritti fuori dalla minaccia). Voluti: `scoutRatio` ora è per il lab che chiede, del tipo che fa: terra / voluti di `ScoutWant`; aerei / (`AIR_SCOUT_SHARE` 0,5 × voluti); radar / `RADAR_PLANES` 1 (pochi). Conti per tipo vivi, nel lab e ordinati (`LabsTM:Scouts`).
- Livello 2: l'aereo radar non cerca celle: sta sopra il punto di fronte di `TacticTM`, o sul primo punto della linea verso la base (un passo ogni `RADAR_BACK` 400) fuori dall'antiaerea nemica (`ThreatAM`); la base senza fronte. Riguarda ogni `RADAR_LOOK_FRAMES` 300, subito se in pericolo o colpito; riga `radar` a ogni spostamento.
- Spec: 2 nuovi (rapporto per tipo; aereo radar indietro dall'antiaerea, poi al fronte). `lx test` 4347 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 6, sweep** — `8a499eb482` («SGO sweep: the cheapest scout of the ground crosses the zone of an order sweep»).
- Un ordine `sweep` aperto (mine viste) prende lo **scout di terra più economico** libero (non radar, non in attacco, non in un altro sweep) che raggiunge il punto: lascia il viaggio e fa 4 MOVE a zigzag attraverso la zona (da `SWEEP_RADIUS` 300 prima del punto a 300 oltre, mezzo raggio di lato), timeout sulla strada. Pericoli e colpi non lo fermano (è lì per perdersi). Fine all'ultimo punto o al timeout; stesso punto non prima di `SWEEP_AGAIN` 3600. Riga `sweep` (unità, metallo, frame, come).
- Spec: 1 nuovo. `lx test` 4348 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 7, scatola nera e partita** — `39f4916a57` («SGO black box: the line air every minute, the killer in the line kill, and the line aakill»), `b05168bc9f` (`blackbox.py`: sezione «Aria» per partita).
- Righe nuove: `air` ogni minuto (aerei per tipo, scout aerei e radar, aria e antiaerea nemiche, AirGo, AAWant, nostra antiaerea mobile e torri, intercetti, bombardamenti); `kill` con `killer=`; `aakill` (aereo nemico ucciso da nostra antiaerea di terra, `static=`); `airstop`, `radar`, `sweep` dalle parti 5, 2b, 6.
- **Una sola partita** (richiesta dell'utente durante il lavoro): ATG a (`s_atg_8v8.txt`), 8 SGO contro 8 BARb easy, `BLACKBOX` acceso solo in locale. Infolog `~/.spring/infologs/sgo/T81_s_atg_8v8_2026-12-10_23-53-01.txt`. Nessun errore Lua; `MilitaryTM` 0,313 ms a chiamata (max 47,6).

| ATG a | T80 | T81 |
|---|---|---|
| esito | persa al minuto 23,3 | persa al minuto 23,7 |
| ucciso/perso 10 · 20 · fine | 6,1 k/9,5 k · 33,7 k/117 k · 40,9 k/166 k | 5,5 k/6,9 k · 23,7 k/78 k · 37,6 k/185 k |
| reddito SGO 20 (nemici) | 8,8 (23,1) | 19,5 (17,7) |
| nostri aerei morti (metallo) | 121 (5,2 k) | 40 (2,2 k): bombardieri 25, caccia 15 |
| aerei al massimo (somma dei team) | — | caccia 15, bombardieri 4, scout aerei 3, radar 0 |
| aerei nemici uccisi (metallo) | 38 (2,2 k) | 21 (1,6 k), 20 dalla nostra antiaerea mobile |
| antiaerea nostra al massimo | — | mobile 5,4 k metallo (1,4 k un team), torri 3 |
| bombardamenti (bersaglio ucciso) | — | 6 (0), tutte le squadre morte; eco uccisa 150 |
| intercetti, sweep, aerei radar | — | 0, 0, 0 |
| AirGo minimo | — | 0,00 (antiaerea nemica fino a 3,8 k) |

- Lettura: i caccia non muoiono più con la terra (15 contro 115) e l'antiaerea mobile prodotta su domanda abbatte quasi tutta l'aria nemica uccisa; lo stop dell'aria scatta presto (antiaerea nemica 0,7–0,9 k contro i nostri 0–500).
- I bombardieri invece muoiono tutti senza uccidere il bersaglio (6 su 6, tutti legkam di un team, 3 volte lo stesso corhp e 3 lo stesso armgeo, quasi sempre con `risk=0`): l'antiaerea che li uccide non era vista, quindi né la strada né la scelta la evitano, e lo stesso bersaglio viene ripreso dopo una squadra morta; scorta partita 2 volte con 1 caccia, nessun intercetto. Da rivedere: un bersaglio dove una squadra è morta va escluso per un po'. La partita resta persa come in T80, con meno perdite a metà partita.

### T80 (agente locale, 10 dicembre 2026) — verificato dal coordinatore (dai risultati: scout dimezzati; raid che escono per strada, ritirata verso il rally lontano → parte R di T81)

Modello: **Opus 5.5**.

Codice: `e140f3f54b` («SGO MilitaryTM: raids of one kind to what is isolated and free, …»), un commit per le parti 0–3 (toccano gli stessi file); `blackbox.py` esteso (committato con i risultati, `5896d0de7d`). Durante la parte 4, dopo partenze fermate: `4fa4d03797` (in tempo = uccisione < arrivo dell'esercito; per strada via solo se deboli alla squadra), `2a63ccb909` (il raid lascia solo da sé, niente ritirate generiche), `272eb4f413` (costruttore bersaglio solo entro `RAID_BUILDER_SECONDS` 20); Eight Horses giocata prima di quest'ultimo.

**Parte 0 — bersaglio** (`military_raid.lua`, in cima al file). Bersagli: edifici eco nemici visti, **radar**, costruttori in vista; con un ordine `raid` aperto quelli entro `RAID_ORDER_RADIUS` dal suo punto.
- valore = metallo dei bersagli entro `RAID_GROUP` 600 (lui compreso: una concentrazione vale di più)
- guardia = `RAID_RISK_HALF` 100 / (100 + rischio `ThreatAM` lì)
- lontananza = t / (t + `RAID_ARMY_HALF` 20 s), t = secondi perché il blob mobile armato più vicino entri a `ENGAGE_RADIUS` dal bersaglio, alla sua velocità misurata (almeno `ARMY_SPEED` 50 elmo/s); 1 senza eserciti visti
- sicurezza = `RAID_DANGER_HALF` 800 / (800 + elmo della strada cara di `RaidCosts` dentro la portata dei blob che sparano)
- **punteggio = valore × guardia × lontananza × sicurezza / (secondi di strada alla velocità dei raider + `RAID_TIME` 30)**
- dei `RAID_CHOICES` 4 migliori in linea d'aria si guarda la strada; scartati quelli per cui **non siamo in tempo** (strada + uccisione, salute / dps dei raider, ≥ t) e quelli la cui need supera la forza. Tolti `RAID_PERIPHERY` e `RAID_NEAR` (la periferia la sostituisce la lontananza dagli eserciti).

**Parte 1 — squadre di un solo tipo**. `Fits(behaviour, SQUAD)`: raider del tipo con più metallo nella squadra (`raidKind`); gli altri tipi restano in formazione e fanno altre squadre (`splitUnfit` passa la squadra). Partenza: se un'unità è a più di `RAID_GATHER` 300 dall'unità centrale, MOVE di raduno lì (fase `gather`, finita all'arrivo di `STEP_SHARE` o al timeout); poi **ogni unità ha tutta la strada cara in coda** (MOVE di svolta in svolta, alla fine ATTACK sul bersaglio se in vista, altrimenti FIGHT), un timeout: nessuna attesa per strada. `RAID_MODES`, `MilitaryMove.route`, `Strike` e lo spread delle scorte via.

**Parte 2 — sorpresa e uscita**. A ogni turno, dove il raid combatte (alla squadra se ingaggiata o entro `ENGAGE_RADIUS` dal bersaglio, altrimenti al bersaglio): stima con i blob in arrivo sotto `RAID_ENTER` = sorpresa (alla partenza era ≥ `RAID_ENTER`). **In tempo** se secondi per arrivare + per uccidere < secondi d'arrivo dell'esercito e < secondi perché ciò che c'è già uccida un raider (salute / dps nemico nello scontro): si resta (conta `stayed`, il turno d'ingaggio non fa ritirare); **altrimenti via tutti insieme subito**: bersaglio escluso `LEFT_FRAMES`, nuovo bersaglio da dove è (il filtro «in tempo» e la lontananza lo portano lontano da loro), altrimenti a casa lungo la strada cara (coda di MOVE, stato `retreating`). «Svantaggioso all'arrivo» è il caso «non in tempo» con le statiche che sparano già.
- **Ordini `raid` mai nati**: l'evento `ecoCluster` scatta 1–2 volte a partita e per un cluster a più di `RAID_DISTANCE` dalle nostre partenze la risposta era `bomb` (c'è sempre un team SGO con flag aria), ma **nessun modulo esegue gli ordini `bomb`**. Corretto: `BOMBS = false` (TEMPORARY in `strategy_am.lua`) finché non c'è la missione bomb; un cluster lontano si attacca con un raid (o lrpc, eseguito da `tactic_orders`).

**Parte S — scout**. Area = quota vista delle celle raggiunte **dalla base senza pericolo**: flood (`ScoutedAM:SafeSeenShare`, nuovo) attraverso le celle del componente con minaccia per lo scout ≤ `SAFE_THREAT` 0. Curva: voluti = max(`SCOUTS_LEAST` 1, (3 + 4 × spinta) / (1 + `SCOUT_LOSS_WEIGHT` 1 × perdita)), perdita = scout morti negli ultimi `SCOUT_LOSS_FRAMES` 3600 / scout vivi (almeno 1): con tanti morti recenti quanti vivi i voluti si dimezzano; 1 vivo e 6 morti → 7/7 = 1. Riga `know` con `loss`.

**Parte 3 — ritirata**. Morti in ritirata in T78 (tre partite, ogni morto abbinato all'ultima ritirata della sua squadra per team e unità), metallo: allontanandosi dalla base di oltre 300 elmo 28%, **tardiva** (entro 5 s) 24%, **lunga** (oltre 20 s) 24%, **inseguita** (5–20 s) 21%, non abbinati 2%; per missione: defense 25,9 k, raid 18,9 k, attack 6,1 k. «Attraverso il nemico» non si vede dalle righe di T78. Scelta: **non ritirarsi se il nemico è più veloce** (`outrun`: un blob mobile armato nello scontro o in arrivo con velocità misurata > `OUTRUN` 1 × l'unità più lenta) → ritirata solo verso una nostra torre entro `RETREAT_TURRET` 800, altrimenti si combatte (conta `stood`). Perché: copre tardiva, inseguita e lunga (69%), cioè chi viene raggiunto mentre scappa e non spara. Riga `fallen` con `back` (dove andava), `since` (frame dalla ritirata) e `squad`, per misurarlo.

**Controlli** (parti 0–3): `lx test` 4330 ok, 0 falliti, 1 pending (normale, `SPEC_ORDER=reverse`, `--shuffle`); spec nuovi 7 (un tipo di raider; raduno e coda della strada; concentrazione; filtro «in tempo», con controllo negativo: senza il filtro il test fallisce; sorpresa: avanti in tempo, poi via tutti e a casa; ritirata da un nemico più veloce: resta, poi verso la torre; scout voluti con le perdite e area senza minaccia), `SafeSeenShare` in `scouted_am_spec`, `ClusterAnswer` adattato; StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 4** — 8 SGO contro 8 BARb easy, 30 minuti, `BLACKBOX`; nessun errore Lua. Script nuovo `w_eighthorses_8v8_a.txt` (da Hellas a, `MapName=Eight Horses 1.2`).

| | Eight Horses a | ATG a | confronto |
|---|---|---|---|
| scout prodotti a 10 / 20 min (per team) | 7,2 / 16,5 | 10,5 / 26,1 | T79 Hellas a 14,2 / 35 |
| scout morti (metallo, % del morto fuori ingaggio) | 228 (7,7 k, 31%) | 236 (6,3 k, 16%) | T79 Hellas a 437 (21,6 k, 26%) |
| raid da soli / con ordine | 453 / 0 | 15 / 0 | T78 ATG a 463 / 0 |
| arrivati | 1 (0,1%) | 0 | T78 1% |
| come finiscono | scappati in tempo 80%, con perdite 7%, danno e via 7%, persi 1%, urgent 5% | scappati in tempo 73%, danno e via 13%, urgent 13% | |
| eco nemica uccisa dai raid; mex nemici uccisi (tutti) | 750; 2 | 0; 2 | T78 ATG a 2465; 12 |
| ucciso/perso dei raid | 2,04 | — (0 raider persi, ucciso 473) | T78 ATG a 2,48 |
| scorte (morte) | 230 (63) | 130 (34) | |
| morto in ritirata (% del metallo dell'esercito) | 12,4 k (27%): oltre 20 s 43%, entro 5 s 34%; verso il rally 75% | 13,0 k (23%): oltre 20 s 56%, 5–20 s 32%; rally 80% | T78 ATG a 22% |
| `stood` (non ritirati da un nemico più veloce) | 212 | 19 | |
| ucciso/perso 10 / 20 / 30 | 905/4834 · 14214/34894 · 39360/81086 | 6077/9530 · 33654/117355 · 40890/165729 (a 23,3) | T78 ATG a 6413/11349 · 34694/78178 · 62493/218141 |
| esito | aperta, 8/8 | persa al 23,3 | T78 ATG a persa al 29,6 |

- Lettura 1: il raid non arriva più perché **esce per strada**: su Eight Horses 398 su 453 `left`, mediana 9,5 s dalla partenza su 7,8 km di strada (la stima alla squadra con i blob in arrivo scende sotto `RAID_ENTER` per qualunque esercito incontrato) e la scelta seguente riparte verso un altro bersaglio dietro il fronte; su ATG il filtro «in tempo» lascia solo 15 raid (gli eserciti sono vicini a ogni bersaglio) e i raider restano scorte. Correzione proposta: per strada via solo se il nemico viene **verso** la squadra e la raggiunge prima del bersaglio, non per un esercito vicino; ordini `raid` ancora 0 e senza righe di `StrategyAM` nella scatola nera non si vede se `ecoCluster` scatta: serve una riga `order`.
- Lettura 2: scout dimezzati (prodotti e metallo morto: 6–8 k contro 21,6 k), ma la quota sul fuori ingaggio di Eight Horses resta 31% perché il resto è sceso. La ritirata non cala (23–27% contro 22%): `outrun` tiene a combattere (212 / 19 volte) e le morti si spostano sulla **lunga strada verso il rally** (oltre 20 s 43–56%, rally 75–80%); su ATG la partita si perde con la difesa (180 ingaggi sotto 0,8, ucciso/perso 20 k / 144 k).

Controlli dopo l'ultimo codice (`272eb4f413`, `87be20bb03`): `lx test` 4331 ok, 0 falliti, 1 pending; StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`. Infolog: `~/.spring/infologs/sgo/T80_w_eighthorses_8v8_a_2026-12-10_21-49-52.txt`, `T80_s_atg_8v8_2026-12-10_22-05-16.txt` (le due prove Eight Horses fermate: `…21-38-20`, `…21-45-49`).

### T79 (agente locale, 10 dicembre 2026) — verificato dal coordinatore (dai risultati; partite b e Ascendancy fermate dall'utente; da correggere: scout morti e rifatti, 26% del morto fuori ingaggio → parte S di T80)

Modello: **Opus 5.5**.

**Parte 0** — `f86939663a` («SGO MilitaryTM: the scouts go by the value of the cells, …»), `military_scout.lua` riscritto.
- **Valore** = età (frame dall'ultima vista, al più `SCOUT_AGE_MOST` 5400) × importanza; importanza = base × nemico × ingresso × partenza × mai vista: base `IMP_EMPTY` 0,5 sul bordo della mappa e sull'acqua (se nient'altro), nemico `IMP_ENEMY` 3 in una zona di `ZonesGM` con un edificio nemico visto (base ed espansioni), ingresso `IMP_ENTRY` 2 (`StaticAM:Entries`), partenza 1 + `IMP_START` 1,5 per ciascuno fra comandante e lab non ancora visti della squadra, entro `START_RADIUS` 1200 (il massimo fra le partenze vicine: col prodotto su ATG le partenze vicine davano 1024×), mai vista `IMP_NEVER` 2. **Punteggio** = valore / (frame di strada in linea d'aria alla sua velocità + `SCOUT_TIME` 300). Dei `SCOUT_CHOICES` 6 migliori (non presi da un altro scout, senza minaccia, fuori dai pericoli) il primo raggiungibile; aereo: il primo con la linea dritta senza minaccia.
- **Percorso**: `PathGM` con i costi dei blob che sparano (`BlobCosts`, tolto da `RaidCosts` e condiviso) + i pericoli; tappe MOVE in coda (`2-1`), un timeout. Aereo: dritto (PathGM manda gli aerei dritti).
- **Pericolo** (evento, `MilitaryTM:UnitEnteredLos` e colpo allo scout in `MilitaryB:OwnerDamaged`): un nemico che lo può colpire visto entro gittata + `DANGER_MARGIN` 200 dallo scout o dai prossimi `DANGER_AHEAD` 1500 elmo del percorso → posto evitato `DANGER_FRAMES` 450, nuova scelta subito (al più una ogni `DANGER_GAP` 90 frame); un nemico dentro un pericolo già noto alla scelta non conta. Correzioni dopo due prove ATG da 10 minuti: con tutto il percorso e senza «già noto» 998 cambi su 1061 viaggi e 7 arrivi.
- **Aggressione**: scout armato (`THREAT.G` > 0), ogni 60 frame, bersaglio in vista entro `AGGRESS_RADIUS` 600 × (1 + spinta) con stima dello scout da solo ≥ `ENTER` (nessun armato: enorme); prima costruttori, eco e radar; ATTACK con timeout `AGGRESS_FRAMES` 450; fine: killed, gone, timeout, weak (stima sotto `ENTER`), danger/hit, dead; un bersaglio lasciato non si riprende per `AGGRESS_LEFT` 1800.
- `EnemyAM:Sighted(team)`: comandante e lab di una squadra visti (una volta).
- Riga `scout` nella scatola nera (fine viaggio: cella, valore, strada, durata, come; fine aggressione: preda, durata, esito).
- Spec: 6 nuovi (ingresso e zona nemica sopra una cella più vecchia; fattore delle partenze; percorso in coda; pericolo e cambio subito; aggressione a un costruttore indifeso e ripresa; niente aggressione con un blob armato vicino), `Sighted` in `enemy_am_spec`. Controlli: `lx test` 4321 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.
- ATG a 10 minuti con `BLACKBOX` (terza prova, `T79p0c_*`): nessun errore Lua, `MilitaryTM` 0,143 ms (max 17); viaggi: arrivati 8, pericolo 147 (mediana 496 frame di viaggio), colpito 62, aggressione 11, morti 56; scout morti 59.

**Parte 1** — `53060a225b` («SGO MilitaryTM: the scouts wanted fall with what we know, then bigger units»).
- **Curva**: voluti = `SCOUTS_BASE` 3 + `SCOUTS_PUSH` 4 × spinta; spinta = 1 − noto; noto = (min(1, area / `AREA_ENOUGH` 0,8) + min(1, avvistati / `SIGHT_ENOUGH` 0,9)) / 2. Area = quota delle celle che i nostri scout raggiungono dalla base (componente di `MapGM` del loro `mtype`, `bot` senza scout, tutte per l'aria) mai viste (`ScoutedAM:SeenShare`, tenuta 300 frame): la vista di tutta l'alleanza conta, raider compresi. Avvistati = comandanti e lab visti / (2 × squadre nemiche vive) (`EnemyAM:Sighted`). 7 all'inizio, 3 (il livello di prima) con tutto noto.
- `batch:scout`: considerazione `scoutRatio` (scout / voluti, inversa da 0 a 1) al posto di `scouts` inversa 0–3; con 3 voluti è la stessa curva. Apertura: `{ type = "scout", size = 2 }` dopo il primo costruttore (lab senza scout: il più economico dell'esercito).
- La spinta allarga anche il raggio d'aggressione (×(1 + spinta)). Quota dei raider **non toccata**.
- **Roba più grossa**: `CompositionTM`, considerazione dell'esercito `heavy` = 1 − `HEAVY` 0,5 × noto × (1 − metallo / metallo del candidato più caro), curva lineare 0–1; 1 per i raider e con noto 0. Con tutto noto un'unità che costa metà della più cara vale 0,75.
- Riga `know` ogni 900 frame (area, avvistati, noto, voluti, scout, pericoli, esiti).
- Spec: 3 nuovi (curva di `ScoutWant`, `SeenShare`, `heavy`), 3 adattati (riga composition, coda d'apertura, stub). Controlli: `lx test` 4323 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.
- ATG a 10 minuti (`T79p1_*`): nessun errore; voluti 7 → 5,8 al minuto 2,5 → 4 dal minuto 6 (area 0,80, avvistati 0,44: i lab in fondo alle basi non si vedono, la spinta resta 0,26); scout vivi in tutto 4–9 (8 squadre), 89 morti; viaggi arrivati 59, pericolo 196, colpito 78, aggressioni 27 (uccisi 2).

**Parte 2** — `f08bc0733a` («SGO TacticTM: more radars, …»).
- **Regole**: buchi di `radarGaps` (fuori dal raggio di un nostro radar) = mex nostri e punti nostri o contesi (come prima) + **ancore** della difesa (`MilitaryTM:Anchors`: base, punti tenuti, buchi del traffico, zone, radiali) + **ingressi** di `StaticAM` in territorio nostro o conteso (verso il nemico; il fronte conteso c'era già coi punti). Energia: `radarEnergy` = livello d'energia + `RADAR_EARLY` 0,3 × (1 − noto), stessa curva 0,4–0,6 (all'inizio basta 0,1–0,3 di livello). Peso `radar` 0,5 → 0,8. Apertura: il comandante fa `baseRadar` subito dopo la LLT della partenza (prima arrivava all'evento `nano`, dopo il minuto 5). Radar mobili agganciati alle squadre: già come supporti (T73b), invariati.
- Riga `know` con radar, copertura (quota di celle della mappa sotto un nostro radar) e buchi.
- Spec: 2 nuovi (buchi da ancore e ingressi; energia più bassa con poco noto), 1 adattato (apertura: radar dopo la LLT). Controlli: `lx test` 4325 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.
- ATG a 10 minuti, radar per squadra (media di 8) e copertura: senza la LLT+radar dell'apertura (`T79p2_*`) 0 al minuto 3 e 5, 2,75 e 0,35 al 9,5; con (`T79p2b_*`) 1,0 e 0,16 al 2, 3 e 5, 1,1 al 5,5, 3,0 e 0,37 al 9,5. L'utility sceglie il radar dal minuto 3 (dopo l'apertura): `radar:0.67` sopra mex ed energia.


**Parte 3** — `24d13087be` («Tools: the Hellas Basin 8v8 startscripts and the scouts and radars in the black box»). Riga `scout` già nella parte 0, riga `know` ogni 900 frame; `blackbox.py`: per minuto area vista, comandanti+lab visti, scout vivi/voluti/prodotti (vivi + morti), radar e copertura; scout morti e metallo contro il morto fuori ingaggio; viaggi a una cella e aggressioni con gli esiti; il morto fuori ingaggio per stato c'era già (T78).

**Parte 4** — **solo Hellas a** (`T79_v_hellas_8v8_a_*`): Hellas b e Ascendancy a non giocate, fermate dall'utente («troppo tempo, devo avanzare»). Nessun errore Lua. Valori per team SGO (media degli 8).

| | Hellas a |
|---|---|
| scout prodotti entro 5 / 10 | 3,1 / 14,2 (35 entro 20) |
| area raggiungibile vista 3 / 5 / 10 | 0,23 / 0,49 / 0,60 |
| comandanti+lab visti 3 / 5 / 10 | 0,13 / 0,25 / 0,44 |
| scout morti | 437, 21,6 k metallo = 26% del morto fuori ingaggio (T77 ATG 19%, T78 Ascendancy 17 / 12%) |
| viaggi a una cella | 2065: pericolo 896, colpiti 479, morti 429, arrivati 232 |
| aggressioni (uccisioni) | 36 (8): colpiti 14, deboli 13, gone 1 |
| radar 5 / 10 / 20 (copertura) | 1,4 / 3,2 / 5,1 (0,10 / 0,21 / 0,27) |
| risposta mediana agli intrusi | 26 s (85% con risposta) |
| ucciso/perso 10 / 20 / 30 | 3,4 k/9,6 k · 18,5 k/36,3 k · 53,4 k/217 k |
| esito | persa al minuto 29 |

- Lettura: l'area si ferma a 0,60 e gli avvistamenti a 0,44 (lab in fondo alle basi), quindi i voluti restano ~4,4 e lo scout muore e si rifà di continuo: 35 prodotti a team entro 20 minuti, la quota sul morto fuori ingaggio sale da 12–19% a 26%.
- Da decidere: un tetto agli scout rifatti (per esempio per perdite al minuto) o l'area «abbastanza» misurata su ciò che gli scout raggiungono senza pericolo; i radar crescono (5 a team al minuto 20) ma coprono poco (27%).

**Parte 5** — nessun codice Lua cambiato dopo la parte 2 (i controlli sono lì); `blackbox.py` provato sugli infolog di T79.

### T78 (agente locale, 10 dicembre 2026) — verificato dal coordinatore (dai risultati: C1 funziona, fuori ingaggio da 80% a 58–67%, feriti da 40% a 3–11%; cacce riuscite 17–27; raid primo abbozzo: arrivi 1%, `steps` il modo migliore; da rivedere bersaglio e uscita per un esercito)

Modello: **Opus 5.5**.

**Parte C** — `6b36e3549e` («SGO MilitaryTM: the wounded go with their squad, …»).
- **C1**: niente più uscita da soli al colpo (`Damaged` conta solo il colpo). Si va a riparare con la squadra: in ritirata e al punto di ritirata (`WoundedRetreat`, come prima) e quando la squadra è ferma all'ancora (guarnigione arrivata, non ingaggiata, né caccia né interposizione; o squadra che si forma lì) con una nano entro `REPAIR_REACH` dall'ancora (`WoundedAtAnchor`, a ogni turno). Anche i supporti che seguono la squadra. Un'unità tornata non riparata non riparte finché non è colpita di nuovo (sennò andrebbe e tornerebbe a ogni turno).
- **C2**: `chooseDefence` prende un punto solo se la squadra lo **regge**: sotto le nostre torri (muro) o stima ≥ `EXIT` con le squadre che lo difendono già (stima × ((forza + loro) / forza)², legge del quadrato: sennò un rinforzo piccolo non raggiungerebbe mai il punto). `Need` di un punto = metallo per stima `EXIT` (`NeedOfFight(SQUAD, EXIT)`), almeno un raider; sotto le torri solo il raider. Un punto sopra soglia che non si regge → in quella scelta solo ancore sotto le nostre torri (senza nessuna: la base). Tolto `RETREAT_RATIO`.
- **C3**: `HUNT_SPEED` 1,3 (`--@tune 1.3 2`); cacciatore più lento solo se la preda va verso di lui o verso la base (velocità dell'engine, `GetUnitVelocity`) e il punto d'intercetto è a ≤ `HUNT_INTERCEPT` 600 di strada del cacciatore. Preda solo radar: velocità misurata. Riga `hunt` con `reachable=fast|intercept|both`.
- **C4**: la stima della squadra ingaggiata conta anche i blob mobili che vengono verso di lei ed entrano in `ENGAGE_RADIUS` entro `ARRIVE_FRAMES` 150 (nuovo, `--@tune 90 300`). `RetreatPoint`: il più vicino sicuro fra torre (più vicina del rally), **ancora coperta** (nuovo tipo `anchor`) e squadra entro `RETREAT_JOIN`; poi la strada, poi il rally. Unità di valore davanti: **non fatto**, perché la ritirata è un ordine solo per tutta la squadra a turno e le unità a gittata lunga sono le più lente: per metterle davanti servirebbe fermare le altre (un secondo ordine per squadra).
- Spec: 5 nuovi (feriti all'ancora; non da ingaggiati; punto retto con la stima e sua need; ancore coperte dopo un punto non retto; blob in arrivo; ritirata al più vicino fra torre, ancora coperta, squadra), 6 adattati. Stub `GetUnitVelocity` in `spec/support/sgo_team.lua`.
- Controlli: `lx test` 4303 ok, 0 falliti, 1 pending (normale, `SPEC_ORDER=reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`. ATG a 10 minuti con `BLACKBOX`: nessun errore Lua, `MilitaryTM` 0,096 ms a chiamata (max 10,6); `fallen` 124, nessuno `wounded` (scout 69, way 20, hunt 18, retreating 8); cacce 91: killed 29, escaped 8, timeout 43, cacciatore morto 11 (T77 ATG a 30 minuti: 3 su 95); ritirate: anche verso ancore coperte.

**Parte 0** — `18cc65a62f` («SGO ArmyGM: the raiders, …»).
- `UNIT.raider` in `ArmyGM:raiders()`: unità d'esercito di terra (categoria `attack`, non aria, ufficiale) che colpisce terra, con velocità ≥ `RAIDER_SPEED` 1,2 × la mediana e metallo ≤ `RAIDER_COST` 1 × la mediana dell'esercito dello stesso livello (`floor(techLevel)`) e `mtype`; le copie scav non entrano nelle mediane. La riga di debug di un'unità dice `raider`.
- Raider dal motore (partita da 0 minuti), terra e mare:

| fazione | livello 1 | livello 2 |
|---|---|---|
| Armada | bot: armflea, armpw; veh: armflash, armfav; hov: armsh; shp: armdecade | bot: armfast, armfido; veh: armlatnk, armgremlin; hov: armamph; shp: armlship |
| Cortex | bot: corak; veh: corgator, corfav; hov: corsh; shp: coresupp | bot: corpyro; veh: correap; amp: corsala, corseal; shp: corfship |
| Legion | bot: leggob; veh: leghades, legscout; hov: legsh | bot: legstr, legbart; veh: legmrv, legaskirmtank; shp: leganavyantiswarm |

- Da guardare: anche gli scout veloci ed economici (armflea, armfav, corfav, legscout) escono raider; al livello 2 qualche unità non da raid (armfido, correap, legaskirmtank) perché il gruppo è piccolo e la mediana bassa.
- Spec: 1 nuovo (raider per livello e mtype, non l'antiaerea, copia scav marcata ma fuori dalle mediane). Controlli: `lx test` 4304 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck, EmmyLua ok.

**Parte 1** — `00a6d33488` («SGO MilitaryTM: the mission raid»), file nuovo `military_raid.lua`.
- Interfaccia: `Accepts` + `Fits` (solo raider: `Accept` vuole almeno un raider; in `assign` la need si confronta con il metallo dei soli raider e gli altri restano a formarsi, `splitUnfit`), `Choose`, `Need`, `Over`; ganci nuovi e facoltativi delle missioni: `Units` (massimo di unità), `Go`, `Strike`, `Turn`, `Started`, `Ended`. Opzione `military:raid` (peso 1,5 nel generalista) con input `raidReady` (raider + bersaglio o costruttore da scortare).
- **Goal**: con un ordine `raid` aperto di `StrategyAM` (il livello più alto), il bersaglio migliore entro `RAID_ORDER_RADIUS` 1500 dal suo punto, altrimenti il punto stesso; senza ordine, da soli: edifici eco nemici visti (mex, energia, convertitori, depositi; `EnemyAM.STATICS`) e costruttori in vista, punteggio = metallo × periferia (d/(d + `RAID_PERIPHERY` 1500) dalla partenza del nemico affrontato) / (rischio `ThreatAM` + 1) × vicinanza alla squadra (`RAID_NEAR` 2000); dei `RAID_CHOICES` 4 migliori il primo raggiungibile con la need coperta.
- **Need**: stima al bersaglio `RAID_ENTER` 1,6 (statiche comprese), almeno `RAID_UNITS` 3 raider. **Niente scontri con eserciti**: un blob mobile armato che viene verso la squadra (nel suo scontro o in arrivo) con stima sotto `RAID_ENTER` → bersaglio lasciato (`left`, non ripreso per `LEFT_FRAMES` 900) e nuova scelta; non vale sotto le nostre torri o nella zona della base.
- **Movimento `route`**: percorso di `PathGM` con COSTS (`ROUTE_COST` 60 nelle celle entro gittata, almeno `ROUTE_REACH` 400, + `ROUTE_MARGIN` 200 dei blob che sparano; rifatto ogni 60 frame), MOVE da svolta a svolta, al bersaglio ATTACK se in vista, altrimenti FIGHT; poi **catena** (nuova scelta da dove è).
- **In attesa**: `ESCORT_UNITS` 2 raider fanno GUARD su un nostro costruttore che costruisce a più di `ESCORT_DISTANCE` 2000 dalla base, finché torna entro metà distanza, muore, o i suoi raider potrebbero fare un raid (guardato ogni 60 frame).
- **Limite** non chiesto, aggiunto: raid e scorte al più `RAID_SHARE` 0,3 del metallo delle squadre. Perché: i raider dai dati sono armpw, corak, leggob, cioè quasi tutto l'esercito di terra del livello 1; nella prima prova i raid prendevano squadre da 20–39 unità e la difesa restava vuota.
- Le squadre in raid non sono punti di ritirata per le altre e i supporti non le seguono (troppo lenti).
- Spec: 7 nuovi (solo i raider, almeno `RAID_UNITS`; percorso a tappe con COSTS; ordine e suo punto; catena; lasciato per un esercito, con riga `raid`; scorta finché il costruttore torna); stub `RaidReady`. Controlli: `lx test` 4310 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck, EmmyLua ok; `run_engine_tests.sh` `RESULT: ok`.
- ATG a 15 minuti con `BLACKBOX` (terza prova, dopo due correzioni: un indice fuori mappa in `raidScore`, scorte chiuse e riaperte a ogni turno): nessun errore Lua, `MilitaryTM` 0,078 ms (max 13,6); raid 57 (mex 36, eco 16, costruttori 5): ritirata 31 (11 sotto 10 s; negli ingaggi dei raid quasi sempre già al bersaglio, `by=near`), lasciati 18, catena 3, urgenza 5; scorte 182: ritirata 135, finite 33, morte 5, urgenza 9; metallo ucciso vicino a raid e scorte 5731, di cui eco 220; raider morti 10. Primo abbozzo: i raid arrivano, ma si ritirano appena arriva qualcosa al bersaglio, e le scorte si ritirano spesso (il costruttore lontano è dove sta il nemico).

**Parte 2** — `a5ac2feb27` («SGO MilitaryTM: the ways of the raid in turn, …»).
- `RAID_MODES` (TEMPORARY, in `military_raid.lua`): ogni squadra di raid prende a turno `fight`, `steps`, `escort` e lo tiene finché fa raid; `steps` ed `escort` vanno lungo il percorso caro di `RaidCosts` (`fight` dritto). Per tornare a `route`: `RAID_MODES = false`.
- Riga `raid` con `mode`, `road`, `arrived` (entro `RAID_ARRIVED` 400 dal bersaglio, nuovo: un raid fa ATTACK al bersaglio e non è mai fermo lì, quindi l'arrivo «fermo al goal» non scattava mai), `frames_per_1000`, `spread` (distanza media capo–scorta in `escort`). Spec: 1 nuovo (rotazione), 2 adattati.
- ATG a 15 minuti con `BLACKBOX` (prima della correzione dell'arrivo: `arrived=no` per tutti): nessun errore Lua, `MilitaryTM` 0,106 ms (max 15). Raid per modo — fight 23 (ucciso 203, persi 1), steps 20 (0, 0), escort 19 (245 di cui eco 110, 0; capo–scorta 283 elmo in media); finiscono quasi tutti in ritirata (40 su 62) o lasciati (14). Scorte 206: ritirata 143. Confronto vero nella parte 4.

**Parte 3** — `dc58f313b8` («SGO CompositionTM: the raiders while the army lacks them»).
- `MilitaryTM:RaidWant()`: quota di metallo dell'esercito che dovrebbe essere raider = `RAID_SHARE` × d / (d + `RAID_WANT_HALF`), con d = bersagli senza minaccia (`ThreatFor` 0 dove sono) + `RAID_ORDER_DEMAND` 3 se c'è un ordine `raid` aperto + costruttori nostri da scortare. Curva: 0 senza domanda, metà di 0,3 a d = 4 (`RAID_WANT_HALF`, `--@tune 2 8`), tende a 0,3.
- `CompositionTM`, considerazione `raid` dell'esercito: mancanza = (voluta − attuale) / voluta, tra 0 e 1 (attuale = metallo raider / metallo esercito, `LabsTM:RaiderMetal`); un raider prende la mancanza, gli altri 1 − mancanza, curva lineare con pavimento 0,5: senza raider e con domanda i raider valgono il doppio degli altri, con abbastanza raider (o senza domanda) la metà.
- Spec: 2 nuovi (domanda e curva in `MilitaryTM`; considerazione in `CompositionTM`), riga `composition` con `raid:`. Controlli parti 2–3: `lx test` 4313 ok, 0 falliti, 1 pending (tre ordini, con `BLACKBOX` spento); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 4** — script `s_ascendancy_8v8_a.txt` / `_b.txt` (da ATG: partenze pari a ovest, dispari a est; b a lati scambiati), `blackbox.py` con la sezione raid (per modo, da soli / con ordine, scorte; ucciso = metallo nemico morto entro `ENGAGE_RADIUS` dalla squadra, perso = raider persi × metallo di uno), mex nemici uccisi e metallo morto fuori ingaggio per stato. Tre partite da 30 minuti con `BLACKBOX` (`T78_*` in `~/.spring/infologs/sgo/`): nessun errore Lua; `MilitaryTM` 0,103 / 0,149 / 0,106 ms (max 36 / 55 / 27).

| | ATG a | ATG a T77 | Ascendancy a | Ascendancy b |
|---|---|---|---|---|
| morto fuori ingaggio (% del metallo dell'esercito) | 67%: ritirata 22, scout 19, feriti 11, forming 11 | 80% (3 partite): feriti 40, scout 19, ritirata 14 | 64%: ritirata 28, scout 17, forming 7, caccia 4, feriti 4 | 58%: ritirata 24, scout 12, supporti 10, forming 7, feriti 3 |
| ingaggi sotto 0,8 (3 partite) | 1638 su 2263 (72%): raid 46%, defense 29%, hold 20%, attack 6% | 69%: hold 55, defense 39, attack 6 | | |
| cacce (killed) | 110 (17) | 95 (3) | 213 (27) | 171 (24) |
| raid da soli / con ordine | 463 / 0 | — | 893 / 0 | 433 / 0 |
| eco nemica uccisa dai raid | 2465 | — | 350 | 1161 |
| ucciso/perso dei raid | 2,48 | — | 1,88 | 1,61 |
| mex nemici uccisi | 12 | — | 4 | 6 |
| scorte (in ritirata) | 276 (223) | — | 221 (149) | 131 (94) |
| ucciso/perso 10 | 6413/11349 | 2838/8404 | 2738/6478 | 4951/6415 |
| ucciso/perso 20 | 34694/78178 | 27421/76250 | 19594/65137 | 23503/87240 |
| ucciso/perso 30 | 62493/218141 | 70595/202970 | 55180/163014 | 40100/133100 |
| esito | persa al 29,6 | aperta, 8/8 | aperta, 8/8 | aperta, 8/8 |

| modo (3 partite) | raid | arrivati | frame per 1000 elmo | raider persi | ucciso (eco) | ucciso/perso | capo–scorta |
|---|---|---|---|---|---|---|---|
| fight | 627 | 5 (1%) | 274 | 180 | 16365 (1085) | 1,88 | — |
| steps | 591 | 8 (1%) | 258 | 104 | 16704 (1883) | 2,43 | — |
| escort | 571 | 4 (1%) | 302 | 180 | 15870 (1008) | 1,82 | 180 |

Finiscono: lasciati per un esercito 52%, ritirata 30%, catena 10%. Nessun raid con ordine: gli ordini `raid` nascono solo dall'evento `cluster` di `StrategyAM`; non verificato se in queste partite è scattato.

Lettura: C1 funziona (fuori ingaggio da 80% a 58–67%, feriti da 40% a 3–11%; cacce riuscite da 3 su 95 a 17–27), ma ora la prima causa è la ritirata (22–28%) e ATG a va peggio di T77 (persa al 29,6). Il raid così non rende: arriva l'1% delle volte (lasciato o in ritirata prima del bersaglio), fa il 46% degli ingaggi sotto 0,8 e uccide 22 mex in tre partite; fra i modi `steps` è il migliore (meno raider persi, ucciso/perso 2,43), `fight` ed `escort` si equivalgono. Prima di produrre più raider va rivista la scelta del bersaglio (dietro il fronte nemico) e l'uscita per un esercito.

### T77 (agente locale, 10 dicembre 2026) — verificato dal coordinatore (dai risultati e dall'infolog sul PC; diagnosi accettata: 80% del metallo dell'esercito muore fuori ingaggio, feriti 40%; ingaggi cattivi difensivi vicino alla base; regola della forza minima delle guarnigioni accettata)

Modello: **Opus 5.5**.

**Parte L** — `fed1d796a0` («Tools: the game runner keeps every infolog in ~/.spring/infologs/sgo»).
- `run_engine_game.sh` non cancella più l'infolog (uno più vecchio dell'avvio non è della partita: «no infolog of this game»); a fine partita lo copia in `~/.spring/infologs/sgo/<SGO_TASK o prova>_<startscript>_<data-ora>.txt` (cartella cambiabile con `INFOLOG_ARCHIVE`) e l'ultima riga del riepilogo dice dove. `run_engine_tests.sh` non lo cancellava: invariato.
- Lì anche i tre di T76 (`T76_s_atg_8v8_…`, `T76_s_atg_8v8_b_…`, `T76_q_isthmus_8v8_a_…`, con `BLACKBOX`); provato con una partita da 0 minuti (`prova_s_atg_8v8_…`).

**Parte D** — `0e251c0333` («SGO MilitaryTM: the black box says where an engagement started and where an army unit fell»).
- Le righe `engage` di T76 non dicevano stato, distanza né chi aveva iniziato: aggiunti `by` (hit, seen, near = nemico visto vicino al turno, arrive), `place` (way, anchor, goal, chase, wait), `base` (elmo dal centro della base), `known` (blob visti nello scontro), `hold`; riga nuova `fallen` per ogni unità dell'esercito morta. Rigiocate ATG a, ATG b, Isthmus a (codice di T76 + righe nuove; `T77D_*` in `~/.spring/infologs/sgo/`). `blackbox.py`: diagnosi in fondo («Tutte le partite»).
- Ingaggi sotto 0,8: 890 su 1283 (69%), 140 k uccisi contro 414 k persi.

| aspetto | ripartizione degli ingaggi sotto 0,8 |
|---|---|
| missione | hold (guarnigioni) 55%, defense di un punto 39%, attack 6% |
| stato | in viaggio 63%, all'ancora 31%, caccia della guarnigione 5% |
| unità | 1: 47%, 2: 12%, 3–5: 10%, 6+: 31% |
| distanza dalla base | < 1500: 67%, 1500–3000: 23%, oltre: 10% |
| chi ha iniziato | nemico visto vicino (turno) 94%, colpo con nemico visto 4%, colpo senza nemico visto 0% |

- Incroci principali: defense in viaggio con 6+ unità 26%; hold all'ancora con 1 unità 22%; hold in viaggio verso l'ancora con 1 unità 16%. Squadre di 1–2 unità: 59% (ferme all'ancora: 27%). Unità morte (2746, 160 k metallo): feriti fuori squadra 40% del metallo, scout 19%, in ritirata 14%; l'80% del metallo muore fuori ingaggio.
- **Regola**: la maggior parte viene da guarnigioni di 1–2 unità (ferme o in viaggio verso l'ancora) → forza minima delle guarnigioni `MinForce` = metallo del blob medio visto nelle nostre zone × √(`EXIT` × coraggio) (stima `EXIT` contro un blob buono quanto noi per metallo, Lanchester), dentro il `Need` di ancore e punti; ancore nuove al più `floor(esercito / max(MinForce, raider)) − ancore fisse`. Perché: è la regola del compito e copre il 51% (hold di 1–2 unità). Da guardare (non toccato): la defense di un punto parte con 6+ unità e sta sotto 0,8 nel 26% dei casi (scelta del punto fino a `RETREAT_RATIO` 1,5 × la forza).

**Parte 0** — `05cc092e02` («SGO StaticAM: the traffic is read as a share of the busiest cell»).
- Traffico in metallo per cella (`TrafficMetal`, con i colpi di `DamageAM`) e massimo `most` (il traffico solo cresce: tenuto in `addTraffic`; i colpi riletti a ogni turno). `Traffic(i)` = quota arrotondata a 0,1, sotto 0,05 = 0. Via `halve`, `TRAFFIC_CAP`, `TRAFFIC_LEAST`.
- Lettori: ingressi = celle con quota > 0 (parità: più metallo, poi indice più basso); `TacticTM:zoneTraffic` era già un rapporto; `StaticTM` non legge il traffico. Soglie nuove in quota: `ANCHOR_TRAFFIC` 0,3 (parte 1). Disegno a livelli dalla quota.
- Spec: quota (max 1, 0,34 → 0,3, 0,36 → 0,4, 0,049 → 0, 0,051 → 0,1, nuovo massimo), colpi, ingressi uguali a prima sul caso «hottest cells», cella sotto 0,05 non è ingresso.

**Parte 1** — `50efda93fc` («SGO MilitaryTM: anchors at the holes, in our zones and radial; squads form at an anchor»), file nuovo `military_anchors.lua`.
- Ancore nuove (ricalcolate ogni `EXTRA_FRAMES` 150 o al cambio di versione di `StaticAM`): **breach** = cella più trafficata (quota ≥ `ANCHOR_TRAFFIC` 0,3, copertura `CoverAM` 0) entro `BREACH_REACH` 2000 dalla nostra roba sul suo percorso `Breach` (roba nelle nostre zone, `DebugGM.WhereFor`), al più `BREACH_ANCHORS` 3, distanti `ANCHOR_SPACING` 800; **zone** = per ogni zona nostra (non della base) la strozzatura verso una zona non nostra con più traffico, altrimenti il punto più largo; **radial** = `RADIAL_ANCHORS` 3 a `RADIAL_DISTANCE` 1200 dalla base, `RADIAL_SPREAD` 0,6 rad attorno alla direzione del nemico (lane di `StrategyAM`, altrimenti media delle partenze), solo finché nessun buco ha traffico.
- Limite e forza minima della parte D. `chooseAnchor` sceglie l'ancora a cui manca di più (prima: più minaccia).
- **Formazione sull'ancora**: la squadra che si forma prende come rally l'ancora a cui manca più guarnigione (raggiungibile), altrimenti il rally del laboratorio; le unità nuove ci vanno; chi torna (`goBack`) va dove si forma.
- **Soglia della difesa** `DefendThreat` = max(metallo del più piccolo nemico armato di terra visto, `EnemyAM.leastArmed`; `DEFEND_SHARE` 0,1 × metallo delle nostre squadre); via `DEFEND_THREAT`.
- Righe `anchor` (nuova/sparita: tipo, x, z, need, guarnigione).
- Spec: 5 nuovi (buco e copertura, radiali e passaggio ai buchi, zone, formazione sull'ancora, soglia, forza minima e limite), 7 adattati (forma al rally solo senza ancore; soglia 64,8 di un esercito di 648; ancore per mancanza).
- Controlli: `lx test` 4295 ok, 0 falliti, 1 pending (normale, `SPEC_ORDER=reverse`, `--shuffle`; con `BLACKBOX` spento); StyLua, luacheck ok; EmmyLua nessun avviso nuovo nei file toccati; `run_engine_tests.sh` `RESULT: ok`; ATG 8 minuti senza errori Lua, `MilitaryTM` 0,132 ms a chiamata (max 8,3).

**Parti 3 e 2** — `fe2795efac` («SGO MilitaryTM: the hunt of intruders and the interposition of garrisons»), file nuovi `military_hunt.lua`, `military_interpose.lua`. Un commit solo: toccano gli stessi punti di `MilitaryTM` (fine missione, morte, turno).
- **Caccia**: l'intruso di `EnemyAM` è sempre un evento per `MilitaryTM:Intruder` (scansione ogni 30 frame anche senza scatola nera); `BuildersB:OwnerDamaged` → `MilitaryTM:BuilderHit`. Prede in coda (dimenticate dopo `INTRUDER_FRAMES` 900); a ogni turno le unità delle guarnigioni all'ancora (non ingaggiate) più vicine, che colpiscono lo strato della preda, entro `HUNT_REACH` 3000, con velocità ≥ `HUNT_SPEED` 1,1 × la sua o entro `HUNT_INTERCEPT` 600: al più `HUNTERS` 2, finché il loro metallo arriva a quello della preda. Escono dalla guarnigione, ATTACK sulla preda vista (FIGHT sul punto se solo radar), ordine rinnovato ogni `HUNT_ORDER_FRAMES` 60 se si sposta, timeout `HUNT_FRAMES` 450; poi tornano alla guarnigione (FIGHT all'ancora) o si formano. Niente aerei (né prede né cacciatori), il comandante non è in `MilitaryTM`.
- **Interposizione**: quando cambiano i blob di terra (`BlobsAM`, frame del tipo G), per ogni blob G entro `INTERPOSE_RADIUS` 1500 dalla nostra roba (edifici di `BuildingsTM.BY_UNIT`, costruttori, centro della base) e senza nostre squadre ingaggiate vicino: la guarnigione all'ancora più vicina che ci arriva va (FIGHT) sul segmento roba → blob, a gittata + `INTERPOSE_MARGIN` 100 dalla roba (al più a metà); segue il blob se il punto si sposta oltre `REACHED`; finisce se il blob sparisce o si allontana (FIGHT di ritorno all'ancora). Presa di mira, decide l'ingaggio. Priorità: la caccia prende anche dalle guarnigioni che si interpongono; le interposte non inseguono (`UnitEnteredLos`) e non vanno con gli attacchi.
- Spec: 3 nuovi (interposizione e ritorno con riga, caccia a un intruso con ritorno e riga «killed», caccia all'attaccante di un costruttore: niente aereo, FIGHT su un radar), 2 righe di `STATS` aggiornate. Fixture: `GetUnitIsDead`, `enemyam.ENEMIES`.
- Controlli: `lx test` 4298 ok, 0 falliti, 1 pending (normale, `SPEC_ORDER=reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`; ATG 12 minuti con `BLACKBOX`: nessun errore Lua, `MilitaryTM` 0,109 ms a chiamata (max 5,6), 124 interposizioni (38 in ingaggio), 50 cacce (killed 9, escaped 15, timeout 23, cacciatore morto 3), risposta mediana agli intrusi 10 s.

**Parte 4** — righe `anchor` (nuova/sparita), `interpose`, `hunt` nei commit sopra; `blackbox.py` (in `0e251c0333`): ancore nuove per tipo con guarnigione mediana, interposizioni ed esiti, cacce per causa ed esiti; intrusi ≤ 10 con risposta %, risposta mediana, mex/energia/costruttori persi ≤ 10 c'erano già. Nota: le ancore «base» cambiano spesso chiave perché il centro della base si sposta (righe new/gone in più).

**Parte 5** — 8 SGO contro 8 BARb easy, 30 minuti, `BLACKBOX` acceso solo in locale (rimesso a `false`); infolog in `~/.spring/infologs/sgo/T77_*`. Nessun errore Lua.

| | Tartar a | Tartar b | ATG a | ATG a T76 |
|---|---|---|---|---|
| risposta mediana · intrusi ≤10 con risposta | 47 s · 258/261 (99%) | 30 s · 171/172 (99%) | 37 s · 265/265 (100%) | 33 s · 344/351 (98%) |
| persi ≤10: mex · energia · costruttori | 22 · 8 · 17 | 18 · 1 · 14 | 13 · 0 · 23 | 22 · 1 · 21 |
| interposizioni (in ingaggio) | 93 (19) | 171 (63) | 175 (74) | — |
| cacce: killed / escaped / timeout / cacciatore morto | 5 / 13 / 25 / 5 | 28 / 43 / 73 / 6 | 3 / 18 / 72 / 2 | — |
| ucciso/perso 10 | 3131/5760 | 3568/5008 | 2838/8404 | 3912/8017 |
| ucciso/perso 20 | 27067/108002 | 30739/70870 | 27421/76250 | 25074/80947 |
| ucciso/perso 30 | 56467/222654 | 100195/224354 | 70595/202970 | 43350/181479 |
| ingaggi sotto 0,8 | 43% | 45% | 75% | 69% (D, tutte) |
| esito | persa al 29,6 | aperta, 8/8 vivi | aperta, 8/8 vivi | persa al 25,4 |
| `MilitaryTM` media · max · picchi | 0,133 · 51 · 97 ms | 0,131 · 60 · 126 ms | 0,075 · 35 · 214 ms | 0,064 · 31 · 134 ms |

Lettura: su ATG la difesa tiene di più (aperta al 30 invece che persa al 25,4; mex persi ≤10 da 22 a 13; rapporto a 30 da 0,24 a 0,35), ma la risposta mediana non scende (37 s contro 33) e le cacce finiscono quasi tutte in timeout o fuga (killed 3 su 95): con `HUNT_SPEED` 1,1 i cacciatori raramente raggiungono gli esploratori, e su Tartar a la risposta resta lenta (47 s). Sotto 0,8 su ATG gli ingaggi sono ancora tre su quattro, quasi tutti per strada e vicino alla base (vedi Tartar a: way 77%, near 82%). I prossimi passi sono quelli: caccia solo a prede raggiungibili, e una squadra per strada che non accetta lo scontro con il nemico «vicino al turno».

### T76 (agente locale, 10 dicembre 2026) — verificato dal coordinatore (dai risultati; nessun miglioramento del combattimento: 72% degli ingaggi ancora sotto 0,8, arrivi 2–6%; le strade evitate toccano pochi viaggi: i contatti cattivi non sono quelli visti prima di partire)

Modello: **Opus 5.5**.

**Parte 0** — `9eee31e45a` («SGO MilitaryTM: the need of an attack along its road»), file nuovo `military_route.lua`.
- `Need` dell'attacco = massimo fra il need al bersaglio (come T75) e quello degli scontri **lungo la strada**: `PathGM:Path` (solo le svolte) campionato a ogni svolta e ogni `ROUTE_STEP` 400 elmo (`--@tune` 200 800); in ogni punto con un blob (visto o radar) nel suo scontro, che non sia il bersaglio, il need della stima lì (`Estimate` + `NeedOfFight`). Stesso conto in scelta (`BestRatio`, `chooseAttack`), `Accept`, divisione e `taken` (tutto passa da `blobNeed`).
- Costo: il percorso si chiede solo ai blob il cui need al solo bersaglio passa già il filtro (`targetNeed`); i need di una squadra restano per il frame (`SQUAD.NEEDS`), perché la scelta li chiede due volte.
- Spec: 1 nuovo (bersaglio debole dietro un blob forte: niente attacco con il blob da 800, attacco con need del blob da 400; strada che gira al largo: solo il need del bersaglio), 1 aggiornato (`targetNeed`).
- Controlli: `lx test` 4279 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`; ATG 6 minuti senza errori, `MilitaryTM` 0,245 ms a chiamata (0,167 in T75).

**Parte 1** — `3f4fff4140` («SGO: concentration of the attacks, joins, garrisons in attacks»).
- `StrategyAM:Concentration(team)` = R / A × (1 se ha una lane, altrimenti `NO_LANE` 0,5) / (1 + `THREATENED` 0,5)^d, almeno `BIG_TARGET` 0,8 con un raid aperto. R = lunghezza della media dei versori dalla partenza alle partenze nemiche vive (1 tutti da un lato, 0 tutt'intorno); A = alleanze nemiche vive (FFA); d = ordini `defence` aperti del team (nostre cose colpite). In ATG e Isthmus 8v8 con la lane vale circa 0,8–1, quindi 1 bersaglio.
- `MilitaryTM`: bersagli contemporanei ≤ `1 + round((1 − c) × (ATTACK_TARGETS − 1))` (`ATTACK_TARGETS` 4, `--@tune` 2 8). Una squadra che sceglie un bersaglio già preso **si unisce**: le serve al bersaglio quello che manca a chi ci va (`need − there`) ma **tutto** il need della strada (ci va da sola); al limite sceglie solo fra i bersagli presi e va intera (niente divisione). Diventa una con la squadra che raggiunge entro `JOIN_REACH` 600 o alla meta (`merge`, fine «joined» in `ENDS` e negli ingaggi); se quella non è più su quell'attacco va avanti da sola.
- **Guarnigioni**: un attacco accettato prende le guarnigioni (stessa rete, all'ancora, non ingaggiate né a caccia) entro `GARRISON_ROAD` 1500 dalla sua strada, le più vicine prima, finché la forza diretta al bersaglio è sotto `SPLIT × need` (scelta: è il massimo che un attacco prende, come la divisione); con un blob nemico (non aereo) entro `ANCHOR_RADIUS` dall'ancora la guarnigione tiene il need dell'ancora. Contatori `joined=`, `garrisoned=` nelle righe `military`.
- **Costo** (prima versione: `MilitaryTM` 0,644 ms, picchi a 58 ms, ~55 percorsi a turno): `TacticTM` rinfresca gli input a ogni frame senza squadra e `BestRatio(nil)` passava tutte le squadre. Ora senza squadra contano solo quelle in formazione (le altre tengono la meta), i blob si guardano in ordine di quello che manca al solo bersaglio e la strada (un percorso) solo finché può battere il migliore, i need restano 30 frame se la squadra non si sposta oltre `REACHED`. ATG 10 minuti: **0,077 ms** a chiamata, max 5,7, nessun picco.
- Spec: 4 nuovi in `military_tm_spec.lua` (limite e unione intera; unione con quello che manca e fusione vicina; fusione alla meta e squadra rimasta sola che si ritira; guarnigioni con e senza nemico all'ancora), 2 in `strategy_am_spec.lua` (lane, difese, raid, senza lane; direzioni e FFA); 2 righe di `STATS` aggiornate.
- Controlli: `lx test` 4285 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`; ATG 10 minuti senza errori (con `BLACKBOX`: `joined` 4–6 per team, `garrisoned` 0).

**Parte 2** — `df55ea2fbc` («SGO MilitaryTM: the bad contacts on the way are avoided»), in `military_route.lua`.
- Solo per l'attacco (`MISSION.avoids`; la defense va a difendere proprio dove c'è il nemico). Ogni `AVOID_FRAMES` 90 al turno della squadra in viaggio (non ingaggiata, non arrivata): il resto della strada (i passi rimasti se è già su una strada che evita, altrimenti il percorso alla meta) campionato come nella parte 0; un punto fuori dallo scontro alla meta con un blob entro `AVOID_RADIUS` 800 e stima `< EXIT` è un **contatto cattivo**.
- **Costi**: dai blob, non da `ThreatAM` (perché: la stima conta dps e vita dei blob, `ThreatAM` solo metallo e non sa la vita; così il percorso evita proprio quello che la stima dice di non poter battere). Celle entro `AVOID_RADIUS` dai blob vicini ai punti cattivi: `AVOID_COST` 60 a passo (un passo dritto vale 12), `PathGM:Path` con COSTS (strato denso di `GridGM`, riusato). Se la strada nuova non ha contatti cattivi la squadra la segue a **tappe** (`MilitaryMove.Steps`, MOVE di svolta in svolta, FIGHT dall'ultima).
- Altrimenti **aspetta** in un punto sicuro: `RetreatPoint` (torre, strada indietro, squadra vicina; al posto del rally resta dov'è), fase `wait` (gli idle non sono arrivi, chi si unisce va lì, la meta segue il blob senza ordini), e riparte (FIGHT alla meta) quando la strada non ha più contatti cattivi: la forza cresce con le unioni della parte 1. Dopo `WAIT_FRAMES` 1800 rinuncia (fine «timeout»).
- **Aerei esclusi** dai blob della strada (anche nel need della parte 0): vanno ovunque, li gestiscono ingaggio e antiaerea; con loro dentro una squadra di terra avrebbe stima 0 su ogni strada sotto un aereo.
- Righe: `mission` con `avoided=` e `waited=`, `military` con i contatori. Fixture: `world.costPaths` (percorso con costi).
- Spec: 3 nuovi (strada che evita a tappe; attesa dov'è, niente arrivo, ripartenza quando il blob si indebolisce; rinuncia dopo `WAIT_FRAMES`), 2 righe aggiornate.
- Controlli: `lx test` 4288 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`; ATG 12 minuti con `BLACKBOX`: nessun errore, `MilitaryTM` 0,075 ms, per team `joined` 12–24, `garrisoned` 0–2, `avoided` 0–3, `waited` 0–9; attacchi 431, arrivati 7, fine: over 207, joined 121, retreat 94.

**Parte 3** — `d9ff2e0dc7` («SGO MilitaryTM: an attacker not seen is measured from the damage taken»), in `military_engage.lua`.
- La squadra somma i danni presi (`MilitaryB` li legge dal danno del framework, `ShardSpringDamage:Damage()`, paralizzanti esclusi) in finestre di `HURT_FRAMES` 150 (`--@tune` 60 300): quella corrente e la precedente.
- Ingaggiata (`EstimateEngaged`, all'inizio e a ogni turno), se la stima non trova nemici noti che la colpiscono (enorme) ma ha preso danni: dps nemico = danni delle due finestre al secondo (la precedente contata lunga `HURT_FRAMES`), vita nemica = quella della squadra per quel dps (`hurt × hp / dps` della squadra su unità come le sue), stima = Lanchester delle due, con il coraggio: `(dps squadra / dps subito)² / coraggio`. Riga `engage` con `unseen=1` se è successo almeno una volta nell'ingaggio.
- Problema trovato in partita: il framework passa il danno come oggetto, non come numero (lo spec passava un numero); corretto in `MilitaryB`, lo spec ora usa un oggetto come quello del framework.
- Spec: 1 nuovo (stima dai danni 81 = (1080/120)², finestra successiva, paralizzante ignorato, di nuovo enorme senza danni recenti, riga con `unseen=1`), 1 riga aggiornata.
- Controlli: `lx test` 4289 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`; ATG 10 minuti con `BLACKBOX`: nessun errore, `MilitaryTM` 0,093 ms, 2 ingaggi `unseen=1` su 121.

Ordine: la parte 4 prima della 5 (perché, come in T75: le partite misurano i feriti morti in strada).

**Parte 4** — `0de2b5249f` («SGO MilitaryTM: a wounded unit leaves its squad only for a nano turret near»), in `military_repair.lua`.
- Sotto `RETREAT_HEALTH` l'unità esce dalla squadra **solo** con una torretta nano nostra entro `REPAIR_REACH` dalla sua posizione (tolta la condizione «la squadra si ritira»). In una ritirata va con la squadra (`WoundedRetreat` prende solo i feriti con una nano vicina) e al punto di ritirata (`backThere`) esce se lì una nano è vicina. Contatore `wounded_dead` come T75.
- Spec: 1 riscritto (resta in squadra anche nella ritirata, con una nano lontana; esce al rally con una nano vicina), 1 adattato (il ripiego al rally ora solo se la nano non c'è più).
- Controlli: `lx test` 4289 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 5** — partite (codice fino alla parte 4, `BLACKBOX` acceso solo in locale; 8 SGO contro 8 BARb easy, 30 minuti; nessun errore Lua; `MilitaryTM` 0,064 / 0,065 / 0,075 ms a chiamata, max 28,8 / 31,1 / 15,0 ms). Startscript nuovo `s_atg_8v8_b.txt` (ATG con i lati scambiati: SGO a sud, team dispari). `blackbox.py`: arrivi in %, strade che evitano / attese, mediana delle unità senza i viaggi finiti «joined», ingaggi sotto 0,8 e `unseen`.

| partita | ucciso / perso al 10 | al 20 | al 30 | unità per viaggio d'attacco, mediana (senza joined) | viaggi d'attacco (arrivati, %) | ordini per squadra per turno (max) | feriti ritirati / riparati / morti in strada | avoided / waited | ingaggi sotto 0,8 (% , ucciso / perso) | unseen | esito |
|---|---|---|---|---|---|---|---|---|---|---|---|
| ATG T75 | 5226 / 8495 | 27412 / 91621 | 45029 / 186380 | 2 | 1095 (21, 1,9%) | 1 | 603 / 96 / 462 | — | — | — | persa al 26,0 |
| **ATG a** | 3912 / 8017 | 25074 / 80947 | 43350 / 181479 | 1 (2) | 513 (22, 4,3%) | 1 | 471 / 104 / 291 | 17 / 29 | 70%, 45394 / 130099 | 19 | **persa al 25,4** |
| **ATG b** | 3442 / 9782 | 31612 / 81558 | 65162 / 186926 | 2 (2) | 506 (30, 5,9%) | 1 | 459 / 104 / 303 | 25 / 62 | 79%, 88980 / 237634 | 29 | aperta |
| Isthmus a T75 | 9979 / 10837 | 42885 / 72318 | 92611 / 143357 | 2 | 1417 (50, 3,5%) | 1 | 545 / 147 / 337 | — | — | — | aperta |
| **Isthmus a** | 3234 / 3841 | 23099 / 37525 | 52533 / 97928 | 1 (1) | 821 (16, 1,9%) | 1 | 153 / 46 / 93 | 7 / 26 | 62%, 77259 / 132219 | 26 | aperta |

Fine degli attacchi: ATG a retreat 174, over 166, joined 138; ATG b retreat 194, joined 134, over 112; Isthmus a joined 342, over 331, retreat 125.

Stima contro esito, somma delle tre partite (1640 ingaggi):

| stima d'ingresso | ingaggi | vinti | ritirata | morti | altro | ucciso / perso |
|---|---|---|---|---|---|---|
| 0–0,8 | 1186 | 444 | 543 | 55 | 144 | 211633 / 499952 |
| 0,8–1,2 | 26 | 10 | 15 | 0 | 1 | 3310 / 3719 |
| 1,2–2 | 33 | 22 | 10 | 0 | 1 | 7111 / 2475 |
| 2–5 | 73 | 48 | 19 | 1 | 5 | 13866 / 15758 |
| 5–99 | 160 | 108 | 33 | 6 | 13 | 14909 / 9986 |
| ≥ 99 | 162 | 103 | 40 | 9 | 10 | 13948 / 19838 |

Con attaccante non visto (`unseen`): 74 ingaggi, vinti 35, ucciso / perso 17493 / 37035.

- Lettura: ATG come in T75 (0,24, persa al 25,4 contro 26,0), b aperta a 0,35, Isthmus a 0,54 contro 0,65 (una partita per lato, non deterministiche). Il **72% degli ingaggi parte ancora sotto 0,8** (78% in T75) e porta 212 k uccisi contro 500 k persi; strade evitate e attese toccano pochi viaggi (49 e 117 su 1840), e gli attacchi arrivano ancora al 2–6%.
- Metà dei viaggi d'attacco di T75 (513 contro 1095 in ATG; il 27–42% finisce unito a un'altra squadra) e meno feriti morti in strada (291 contro 462); i contatti che fanno le perdite non sono quelli che la strada vede prima di partire.

### T75 (agente locale, 10 dicembre 2026) — verificato dal coordinatore (a campione: `mayOrder`, `Estimate` in `military_engage.lua`; stima ≥ 99 = «niente di noto ci colpisce», cioè colpi da nemici non visti; scelte delle parti 0–5 accettate)

Modello: **Opus 5.5**.

**Parte 0** — `2b1fdc7aab` («SGO MilitaryTM: end of the round of orders»), file nuovo `military_engage.lua`.
- Attacco all'arrivo: **engaged** (non più `endsOnArrival`) finché il bersaglio è lì; nessun ordine finché il blob resta entro `REACHED` dalla meta; oltre, **un FIGHT** al turno e la meta lo segue (blob irraggiungibile: fine «over»). Fine dell'attacco: blob sparito, o `QUIET_FRAMES` 300 senza contatto (un colpo preso è contatto) con la squadra alla meta.
- **Un ordine per squadra per turno** per costruzione: `MilitaryTM:mayOrder`; gli eventi (Idle: passo, fine dell'escort, fine della caccia; LOS: caccia; morte del capo; unità nuova che fa scegliere) non ordinano una squadra che ha già avuto un ordine nel turno: lo fa il turno (`MilitaryMove.Check`, caccia arrivata). Scelta: rinviare al turno invece di scartare l'ordine (perché: lo stato resta coerente, si perde al più un turno).
- Contatori: `orders` per viaggio nella riga `mission`, `orders=` e `orders_turn_most=` in `military` (e nel summary di `STATS`), `engaged=` fra gli stati.
- Spec: 4 nuovi (fanno fallire il codice di prima: 8 falliti con `HEAD~1`), 7 aggiornati (un `turn()` fra un ordine e l'evento che ne darebbe un altro).
- Controlli: `lx test` 4251 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua: solo i soliti hint «implicit self»; `run_engine_tests.sh` `RESULT: ok`.

**Parte 1** — `aa7c5ef06f` («SGO: blobs know dps and health, Toolbox.Lanchester»).
- `BlobsAM`, nello stesso ciclo di `THREAT`: `KNOWN.DPS[strato]` (come la minaccia: intera in ogni strato colpito, solo dove l'unità ha minaccia: niente LRPC né oggetti), `KNOWN.HP[strato]` (nello strato di minaccia dove sta, `Toolbox.ThreatLayerAt`), statiche comprese. **In più** `KNOWN.ARMED_HP` (la vita delle sole armate): la stima usa questa (perché: la vita di lab e mex non risponde al fuoco; con `HP` intero 6 pawn contro 1 LLT + lab + 5 mex davano 1,07, cioè «non attaccare»).
- `Toolbox.Lanchester(dpsA, hpA, dpsB, hpB)` → rapporto delle forze (dps × hp), parte che resta al vincitore `sqrt(1 − perdente/vincitore)`; enorme se colpisce solo A, 0 se solo B, 1 se nessuno. Spec nuovo `toolbox_spec.lua` (5 casi a mano), 5 spec in `blobs_am_spec.lua` (fixture: dps = 1/10 del metallo).
- Controlli: `lx test` 4257 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 2** — `0eefdd37e4` («SGO MilitaryTM: engagement»). In cima a `military_engage.lua`: `QUIET_FRAMES` 300, `ENGAGE_MARGIN` 200, `ENGAGE_RADIUS` 800, `ENTER` 1,2, `EXIT` 0,8, `MIN_ENGAGE` 150, `COURAGE_LEAST` 0,5, `COURAGE_CROWD` 40, `BANZAI_ARMY` 1,5, `RETREAT_JOIN` 1500 (tutti `--@tune`).

| punto | scelta (perché) |
|---|---|
| engaged | **campo** `SQUAD.engaged` (frame d'inizio) di una squadra active, non uno stato nuovo (perché: tiene missione e meta, come `chase`; gli stati restano tre). Si apre con un colpo preso, un nemico in vista (LOS, aerei compresi) entro gittata massima + margine, o al turno con un blob **visto** (non solo radar) entro quella distanza; si chiude con la quiete o con la fine della missione |
| stima | squadra + **torri dell'alleanza** (`AlliesAM.TURRET_LIST`, anche umane) entro `ENGAGE_RADIUS` contro i blob (statiche comprese) entro `ENGAGE_RADIUS` + raggio del blob, e il bersaglio ovunque sia. Dps di una parte sull'altra distribuito come la vita dell'altra negli strati; vita nemica = `ARMED_HP`; i **puntini radar** contano come unità buone quanto la squadra per metallo (perché: senza informazioni, neutro). Niente che ci colpisca → stima enorme |
| coraggio | `0,5 + 0,5 × CROWD / (CROWD + n)`, n = `EnemyAM:ArmyCount()` (nuovo: le unità di `ArmyMetal`); 40 nemici → 0,75 |
| isteresi | ingaggiata: si ritira se dopo `MIN_ENGAGE` la stima è sotto `EXIT`; in viaggio: solo se la stima **al bersaglio** è sotto `EXIT` (`mustRetreat` con la minaccia di passaggio tolta). `ENTER` usato dalla parte 3 e dai posti sicuri |
| scorciatoie | muro: zona della base, cella con copertura di torri nostre (`CoverAM`) nello strato della squadra, defense entro `ANCHOR_RADIUS` dall'ancora; banzai: `excess` di metallo > 0 e esercito ≥ 1,5 × esercito medio di un team nemico (`ArmyMetal` / team nemici) |
| `RetreatPoint` | 1) torre nostra più vicina, **più vicina del rally**, raggiungibile, fuori dal raggio della mischia e con stima ≥ `ENTER`; 2) primo punto del percorso verso il rally con lo stesso «sicuro»; 3) squadra della stessa rete entro `RETREAT_JOIN`, sicura (fusione all'arrivo); 4) rally. All'arrivo in 1–2 la squadra è in formazione lì e sceglie al turno; se non trova nulla va al rally (perché: con il `Need` della parte 3 non riprende un bersaglio che non batte) |
| righe | `military`: `engagements=`, `engage_ends=` (quiet, retreat, dead, over, timeout, urgent, repair), `retreats=` (turret, road, squad, rally) |

- Spec: 19 nuovi (ingaggio, stima con torri, puntini, coraggio, isteresi, muro, banzai, viaggio, quiete, `RetreatPoint` nei quattro casi, arrivo e fusione), 6 riscritti (le ritirate ora vengono dai blob, non da `ThreatAM`). Fixture: `THREAT` e `maxRange` alle unità di `sgo_team.lua`, `ArmyCount`.
- Controlli: `lx test` 4274 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`; partita DWorld a di 6 minuti: nessun errore dell'AI.

**Parte 3** — `54e56c7c37` («SGO MilitaryTM: the need of an attack from the estimate»).
- `Need` dell'attacco = il metallo con cui la stima al blob (blob + blob e torri nostre entro `ENGAGE_RADIUS` + coraggio) vale `ENTER`: la forza della squadra cresce col quadrato del metallo (dps e vita per metallo della squadra stessa), le torri restano; forma chiusa di `(d·m + D)(h·m + H) = ENTER · forza nemica`. 0 se bastano le torri, enorme se la squadra non colpisce nulla lì.
- Stesso conto in scelta (`BestRatio` = need / forza, si sceglie il più basso, al più 1: la squadra in formazione aspetta di arrivarci), `Accept`, divisione (`SPLIT × max(need, raider)`) e blob già presi (`taken`). Tolti `ATTACK_RATIO` e `blobRisk` (la minaccia di `ThreatAM` alla meta non conta più nell'attacco). Curva di `attackRatio` in `TacticTM`: inversa da 0,3 a 1 (era 0,2–0,7 sul vecchio rapporto, 0,7 ↔ 1). `RATIO_TIE` 0,1 → 0,15 (stessa scala).
- `ENGAGE_RADIUS` letto come `self.ENGAGE_RADIUS` (gli spec lo abbassano: la mappa finta è 1024 × 768).
- Spec: 1 nuovo (need con e senza torre, blob innocuo), 6 riscritti con i numeri nuovi (need = √1,2 × minaccia per blob «come armpw»; la torre vicina ora è un blob, non `ThreatAM`).
- Controlli: `lx test` 4275 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`; DWorld a 6 minuti senza errori, `MilitaryTM` media 0,167 ms a chiamata (0,143 con la parte 2).

Ordine delle parti: 4 e 5 prima della 6 (perché: le partite misurano feriti morti in strada e stima contro esito, che vengono da 4 e 5).

**Parte 4** — `d459c21634` («SGO MilitaryTM: the wounded go only to a nano near or with the retreat»).
- Sotto `RETREAT_HEALTH` l'unità esce solo se una torretta nano nostra è entro `REPAIR_REACH` 1500 (`--@tune` 750 3000, in cima a `military_repair.lua`) o se la sua squadra si ritira (anche dopo: `WoundedRetreat` in ogni ritirata prende i membri feriti); altrimenti resta e combatte. Stesso criterio per il supporto (nano vicina).
- Contatore `wounded_dead=` nelle righe `military` e riga **`wounded_dead`** (def, at nano/rally, frames dal ferimento, far = distanza che mancava, x, z) nella scatola nera. Un ferito morto in strada conta nelle perdite (`lost`) del viaggio da cui è uscito, se quel viaggio è ancora in corso.
- Spec: 2 nuovi (resta senza nano e parte con la ritirata; morto in strada con riga e perdita del viaggio), 5 aggiornati (una nano vicina).
- Controlli: `lx test` 4277 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 5** — `690857725d` («SGO MilitaryTM: the line engage of the black box, and the estimate against the outcome»).
- Riga **`engage`** a ogni fine d'ingaggio: squad, mtype, mission, start, end, ours/enemy (forze dps × hp, in migliaia), estimate (all'inizio) e least (la più bassa), courage, units/left, lost/killed (metallo morto entro `ENGAGE_RADIUS` dal centro della squadra durante l'ingaggio, da `MilitaryTM:UnitDead`, solo con `BLACKBOX`), how. Stima enorme scritta 99. Una fusione chiude l'ingaggio della squadra assorbita («over»).
- `blackbox.py`: sezione **«Stima contro esito»** per partita e, con più infolog, sommata («Tutte le partite»): fasce della stima d'ingresso (< 0,8, 0,8–1,2, 1,2–2, 2–5, 5–99, ≥ 99) → vinti (over o quiet), ritirata, morti, altro, metallo ucciso/perso; unità per viaggio (mediana) nella tabella delle missioni; `wounded_dead`, `orders`, `engagements` e il massimo di `orders_turn_most` nei contatori.
- Spec: 1 nuovo (riga engage con perdita, uccisione vicina e una lontana non contata).
- Controlli: `lx test` 4278 ok, 0 falliti, 1 pending (tre ordini); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 6** — partite (codice fino alla parte 5, `BLACKBOX` acceso solo in locale; 8 SGO contro 8 BARb easy, 30 minuti; a 410 s, b 248 s, ATG 241 s; nessun errore Lua). Startscript nuovo `s_atg_8v8.txt`: All That Glitters v2.2.3, partenze fisse, SGO a nord (team pari), BARb a sud. T74 «dopo» rifatta con il `blackbox.py` nuovo sugli infolog salvati.

| partita | ucciso / perso al 10 | al 20 | al 30 | unità per viaggio d'attacco (mediana) | viaggi d'attacco (arrivati) | ordini per squadra per turno (max) | feriti ritirati / riparati / morti in strada | esito |
|---|---|---|---|---|---|---|---|---|
| a T74 dopo | 6833 / 14971 | 30967 / 98647 | 56248 / 155654 | 1 | 2162 (540) | — | 1086 / 183 / — | aperta |
| **a** | 9979 / 10837 | 42885 / 72318 | **92611 / 143357** | 2 | 1417 (50) | 1 | 545 / 147 / 337 | aperta |
| b T74 dopo | 5325 / 8987 | 36231 / 93021 | 64248 / 197036 | 1 | 7586 (5988) | — | 1177 / 130 / — | aperta |
| **b** | 9897 / 20695 | 29429 / 89730 | 42387 / 199698 | 1 | 944 (37) | 1 | 451 / 98 / 311 | **persa al 24,3** |
| **ATG** | 5226 / 8495 | 27412 / 91621 | 45029 / 186380 | 2 | 1095 (21) | 1 | 603 / 96 / 462 | **persa al 26,0** |

Stima contro esito, somma delle tre (3357 ingaggi; vinti = bersaglio sparito o quiete):

| stima d'ingresso | ingaggi | vinti | ritirata | morti | altro | ucciso / perso |
|---|---|---|---|---|---|---|
| < 0,8 | 2608 | 716 | 1443 | 152 | 297 | 264358 / 745299 |
| 0,8–1,2 | 55 | 21 | 29 | 3 | 2 | 5802 / 8404 |
| 1,2–2 | 95 | 39 | 49 | 2 | 5 | 16807 / 14048 |
| 2–5 | 134 | 67 | 54 | 3 | 10 | 22659 / 17004 |
| 5–99 | 216 | 131 | 65 | 2 | 18 | 20082 / 24499 |
| ≥ 99 | 249 | 105 | 112 | 16 | 16 | 17450 / 22787 |

- Lettura: gli ingaggi con stima ≥ 1,2 chiudono in pari (77 k uccisi / 78 k persi, vinti 45–60%); il **78% degli ingaggi parte sotto 0,8** (contatti subiti: colpi in viaggio, intrusi, non scelti) e porta il 3 : 1 delle perdite, che la ritirata dopo `MIN_ENGAGE` non salva. a migliora (0,65 contro 0,36), b e ATG perse (0,21 e 0,24): una partita per lato, non deterministiche.
- Un ordine per squadra per turno tiene (max 1) e gli attacchi ripetuti spariscono (viaggi 2162 e 7586 → 1417 e 944), ma le squadre d'attacco restano piccole (mediana 1–2) e **quasi non arrivano** (3,5% contro 25% e 79%: metà finisce in ritirata); i feriti ritirati muoiono quasi tutti in strada (1110 contro 341 riparati).

### T73b + T74 (agente locale, 10 dicembre 2026) — verificato dal coordinatore (a campione: `endsOnArrival` dell'attacco confermato come causa del giro di un ordine a frame; `BLACKBOX` false; 178 `@tune`; scelte delle parti 1, 2, 5 accettate)

Modello: **Opus 5.5**.

**Parte 0** — `40bbee9256` su `shardST1` («Shard loader: limit of 16 AIs per type»), merge `bb5fc48c8d` in `sgo1`.
- `MAX_INSTANCES_PER_AI_TYPE` 4 → **16** (commento: tutte le partenze delle mappe più grandi). Spec: 17 squadre dello stesso tipo, la 17ª non parte (unsynced) e il relay rifiuta i suoi messaggi (synced).
- Controlli: `lx test` 2868 ok, 0 falliti, 1 pending (normale, `SPEC_ORDER=reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 1** — `606eddc6a1` («SGO MilitaryTM: wounded, split, support, anchors»). File nuovi `military_squads.lua` (divisione, supporto), `military_repair.lua` (feriti).

| punto | cosa fa | scelta (perché) |
|---|---|---|
| feriti | `MilitaryB:OwnerDamaged` → sotto 0,5 esce dalla squadra, MOVE (timeout) a metà del raggio di costruzione della nano nostra più vicina, senza nano al rally; lista guardata a ogni turno: sopra 0,9 torna nella squadra in formazione | `NanosB` avvisa `MilitaryTM` delle sue torrette (`AddNano`/`RemoveNano`); **ferma senza salute guadagnata per 450 frame → torna non riparata** (al rally senza nano non c'è riparazione: senza questo resterebbe ferma per sempre); al rally e poi nasce una nano → ci va; ultima unità di una squadra che va a riparare: fine del viaggio `repair` |
| divisione | all'`Accept` restano in formazione le unità oltre 1,5 × need, prima le più economiche; nel join la squadra entra solo con ciò che manca alla squadra lì | limite = 1,5 × **max(need, un raider)** (scelta (5) di T73a anche per l'attacco: senza, un mex = 1 unità); il resto lontano dal rally torna al rally; **un blob che le squadre d'attacco già in viaggio coprono con 1,5 × need non si sceglie più** (senza, la divisione manda una fila di squadre da 2 sullo stesso blob, un turno dopo l'altro) |
| supporto | radar, jammer, targeting, antiaerea (categorie di `ArmyGM`) e chi ha uno scudo non fanno squadra: GUARD sul capo o sulla prima unità della squadra attiva più vicina; senza squadra al rally (una volta) | **GUARD** (segue e difende il capo senza ordini nuovi a ogni turno); «stesso `mtype`» → **che la raggiunge** (`armjeth` è `amp`, le squadre `bot`); antiaerea con un attacco solo con `StrategyAM:LastAir()` e un colpo d'aereo preso da una squadra d'attacco, al più `AA_PER_ATTACK` 2, altrimenti con le altre missioni. Nota: radar e jammer mobili disarmati non hanno uno scopo in `LotsGM` e non li produce nessuno (la produzione non si tocca): il codice c'è, in partita li vedremo solo con l'antiaerea |
| ancore | ancore = centro della base (con la minaccia del punto tenuto lì, se c'è) + punti tenuti di `StaticTM`; ognuna prende fino al suo need (minaccia, almeno un raider), la più minacciata per prima, poi la più vicina; FIGHT a evento (`UnitEnteredLos` del nostro ally team, non aerei né oggetti) entro `ANCHOR_RADIUS` 700 o, per la base, nella zona di `ZonesGM:BaseZone`; ritorno all'ancora all'arrivo (STEP_SHARE ferme lì) o al timeout | **tolto il `Pick` a ogni turno dell'hold** (scelta (2) di T73a): con le guarnigioni piccole il resto dell'esercito resta in formazione e prende l'attacco da lì; la guarnigione finisce quando l'ancora non c'è più |
| turni | `MilitaryTM` è già in `MScheduler` (`ai.lua`): un turno per giro dello scheduler (8 SGO: 9 moduli ally + 6 × 8 di team ≈ 57 frame), non a ogni frame | nessun cambio: tutte le squadre a ogni turno |

- Conseguenza da guardare nella parte 4: le squadre in formazione **stanno al rally** (le ancore piene non le prendono); prima stavano tutte all'hold. È il comportamento chiesto (divisione per need), ma cambia molto il gioco.
- Spec: 30 nuovi o riscritti in `military_tm_spec.lua` (divisione, join con divisione, blob preso, ancore, caccia, zona della base, timeout della caccia, supporto, antiaerea, feriti), anchors in `static_tm_spec.lua` (al posto di `HoldPoint`, tolta).
- Controlli: `lx test` 4231 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua: nessun avviso sui file toccati (solo i soliti hint «implicit self»); `run_engine_tests.sh` `RESULT: ok`; partita di prova di 4 minuti su DWorld 8v8: 8 SGO partite, nessun errore.

**Parte 2** — `5642f83fe5` («SGO: black box»). Interruttore `DebugGM.BLACKBOX` in cima a `debug_gm.lua` (**false** nel commit). Righe `[SGO bb] <frame> <team> <tipo> chiave=valore …`:

| tipo | chi | chiavi | scelta (perché) |
|---|---|---|---|
| `hit` | `DamageAM` | def, x, z, attacker (def o `?`), damage | ≤ 1 riga per unità ogni `BB_HIT_FRAMES` 90; solo team SGO |
| `lost` | `DamageAM:UnitDead` | def, class (mex, energy, builder, tower, army, other), x, z, where (base, zone, out), attacker, metal | attacker = ultimo che l'ha colpita (anche fra righe hit saltate); niente nanoframe né oggetti |
| `kill` | `DamageAM:UnitDead` | def, class, x, z, metal | **in più**: al team SGO che ha colpito per ultimo il nemico (serve al metallo ucciso dello script) |
| `intruder` | `EnemyAM` | unit, def (o `radar`), x, z, where (base, zone, builder) | la prima volta che il nemico è visto **o trovato** (giro ogni 30 frame dei nemici mobili) nella base, in una zona nostra (`TacticTM.OURS`) o entro `BB_NEAR` 600 da un nostro costruttore; una volta per unità e team; **non gli aerei** (la misura è la risposta a terra) |
| `response` | `EnemyAM:BBResponse` | unit, def, frames, by | evento usato: **il primo danno di qualunque team del nostro ally team** (`by=damage`); la morte per mano nostra viene sempre dopo un danno |
| `tower` | `TacticTM:UnitBuilt` | def, x, z, where | **in più**: per il minuto della prima torre |
| `mission` | `MilitaryTM:endTrip` | le chiavi della riga trip di `STATS` | stesso testo; `STATS` resta a parte |
| `military` | `MilitaryTM` ogni minuto | le chiavi del summary di `STATS` (contatori T73b compresi) | **in più**: feriti/divisione/supporto dello script |
| `team` | `DebugGM` ogni minuto, tutti i team tranne gaia | ally, ai, dead, metallo e energia prodotti/usati, metal_excess, units_killed/died, damage_dealt/received, army_metal | statistiche dell'engine (`GetTeamStatsHistory`); army_metal = unità costruite con scopo `army` di `LotsGM` |

- Script `.ai-notes/tools/blackbox.py <infolog>…`: per partita una tabella per team SGO (1ª torre, persi ≤ 10 per classe e dove, intrusi ≤ 10 e con risposta, risposta mediana, reddito 10/20 contro la media dei nemici, ucciso/perso 10/20/30, viaggi, feriti), una tabella delle missioni (somma), i contatori di `MilitaryTM`, una riga della partita. Esito da `GAME OVER`; senza, «aperta» con i team vivi per parte.
- Prova: partita DWorld a di 11 minuti con la scatola accesa: 2807 righe, nessun errore Lua, pagina completa.
- Spec: 12 nuovi (formati, classi, limite hit, dove, intrusi una volta, risposta una volta, righe team ogni minuto, mission/military).
- Controlli: `lx test` 4243 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso sui file toccati; `run_engine_tests.sh` `RESULT: ok`.

**Parte 4** — misura «prima» (codice delle parti 0–2, `BLACKBOX` acceso solo in locale): DWorld 8v8, 8 SGO contro 8 BARb easy, 30 minuti; a 283 s, b 235 s di tempo reale; nessun errore Lua. Pagine di `blackbox.py` (persi ≤10 = quanti (base/zona/fuori); ucciso/perso in metallo; reddito in metallo/s nel minuto prima):

#### Partita a (SGO a ovest): 30.0 minuti, team SGO 0 3 4 6 9 11 12 14

| team | 1ª torre (min) | persi ≤10: mex · energia · costr. (base/zona/fuori) | intrusi ≤10 (risposta) | risposta mediana s | reddito 10 (nemici) | reddito 20 (nemici) | ucciso/perso 10 | 20 | 30 | viaggi | feriti/riparati/non rip. |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | 11.1 | 4 (1/3/0) · 1 (1/0/0) · 4 (0/0/4) | 48 (48) | 45 | 25.0 (16.0) | 22.6 (21.3) | 1064/3009 | 2103/12018 | 4803/25224 | 759 | 63/8/3 |
| 3 | 4.9 | 3 (3/0/0) · 24 (24/0/0) · 3 (2/0/1) | 28 (27) | 23 | 4.7 (16.0) | 0.0 (21.3) | 1921/4929 | 2441/9642 | 2441/9642 | 140 | 37/4/3 |
| 4 | 6.2 | 1 (0/1/0) · 0 (0/0/0) · 3 (0/0/3) | 91 (60) | 30 | 17.2 (16.0) | 0.1 (21.3) | 982/710 | 5515/14539 | 5515/14539 | 138 | 71/3/4 |
| 6 | 5.6 | 0 (0/0/0) · 0 (0/0/0) · 2 (0/0/2) | 49 (28) | 34 | 16.5 (16.0) | 45.8 (21.3) | 0/280 | 1078/5328 | 6994/29049 | 292 | 188/28/20 |
| 9 | 3.2 | 0 (0/0/0) · 0 (0/0/0) · 3 (0/1/2) | 55 (53) | 30 | 23.9 (16.0) | 17.1 (21.3) | 0/480 | 6715/11743 | 12609/24973 | 419 | 284/72/0 |
| 11 | 4.5 | 0 (0/0/0) · 0 (0/0/0) · 4 (0/0/4) | 55 (45) | 28 | 24.5 (16.0) | 26.3 (21.3) | 43/710 | 5889/11896 | 14063/35167 | 451 | 379/74/6 |
| 12 | 3.4 | 6 (6/0/0) · 28 (28/0/0) · 3 (0/0/3) | 34 (34) | 26 | 3.4 (16.0) | 0.7 (21.3) | 1953/4083 | 3548/13719 | 3591/13779 | 202 | 43/0/7 |
| 14 | 4.2 | 10 (7/3/0) · 36 (36/0/0) · 5 (0/1/4) | 49 (48) | 35 | 2.0 (16.0) | 0.0 (21.3) | 1286/4548 | 1581/10246 | 1581/10246 | 95 | 43/1/10 |

| missione | viaggi | arrivati | come finiti |
|---|---|---|---|
| attack | 2168 | 793 | over 1169, retreat 887, repair 71, urgent 40, timeout 1 |
| hold | 219 | 89 | retreat 182, repair 13, over 13, urgent 10, timeout 1 |
| defense | 109 | 16 | retreat 63, over 43, repair 2, timeout 1 |

Contatori MilitaryTM (somma): wounded 1108, repaired 190, unrepaired 53, split 788, attached 308, aa_attack 130, chases 81

**Partita**: 1ª torre media 5.4 min (8/8 team); persi ≤10 24 (17/7/0) · 89 (89/0/0) · 27 (2/2/23); intrusi ≤10 409, con risposta 343 (84%); risposta mediana 31 s; reddito SGO 10 14.6 (nemici 16.0), 20 14.1 (nemici 21.3); ucciso/perso 10 7249/18749, 20 28870/89131, 30 51597/162619; esito aperta al minuto 30.0, vivi SGO 8/8, nemici 8/8


#### Partita b (SGO a est): 26.7 minuti, team SGO 1 2 5 7 8 10 13 15

| team | 1ª torre (min) | persi ≤10: mex · energia · costr. (base/zona/fuori) | intrusi ≤10 (risposta) | risposta mediana s | reddito 10 (nemici) | reddito 20 (nemici) | ucciso/perso 10 | 20 | 30 | viaggi | feriti/riparati/non rip. |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 3.1 | 2 (2/0/0) · 0 (0/0/0) · 5 (0/0/5) | 47 (43) | 44 | 13.2 (16.4) | 0.0 (23.9) | 324/1173 | 3377/12470 | 3377/12675 | 106 | 44/2/1 |
| 2 | 4.8 | 2 (0/1/1) · 0 (0/0/0) · 3 (0/2/1) | 47 (45) | 29 | 20.7 (16.4) | 23.1 (23.9) | 451/589 | 1937/7552 | 6706/29813 | 372 | 242/46/14 |
| 5 | 5.3 | 1 (0/1/0) · 0 (0/0/0) · 4 (0/0/4) | 41 (40) | 17 | 22.1 (16.4) | 8.7 (23.9) | 390/600 | 3953/12215 | 5538/27203 | 372 | 226/43/15 |
| 7 | 3.2 | 6 (6/0/0) · 20 (20/0/0) · 4 (1/0/3) | 46 (41) | 37 | 9.3 (16.4) | 0.0 (23.9) | 753/3282 | 3453/8737 | 3453/8882 | 26 | 26/4/2 |
| 8 | 5.1 | 2 (2/0/0) · 19 (19/0/0) · 5 (0/0/5) | 44 (44) | 24 | 13.9 (16.4) | 11.2 (23.9) | 431/2345 | 4917/14301 | 5747/16673 | 259 | 77/16/11 |
| 10 | 3.5 | 0 (0/0/0) · 0 (0/0/0) · 2 (0/0/2) | 24 (24) | 38 | 20.8 (16.4) | 4.9 (23.9) | 150/1060 | 863/15442 | 3495/20601 | 2749 | 100/12/3 |
| 13 | 6.0 | 6 (5/1/0) · 25 (25/0/0) · 6 (3/0/3) | 38 (38) | 49 | 0.1 (16.4) | 0.0 (23.9) | 1505/7849 | 1635/7966 | 1635/7966 | 60 | 23/1/3 |
| 15 | 3.4 | 3 (2/1/0) · 0 (0/0/0) · 12 (0/9/3) | 94 (84) | 77 | 18.7 (16.4) | 31.8 (23.9) | 379/2434 | 2562/11426 | 4987/25911 | 225 | 105/12/10 |

| missione | viaggi | arrivati | come finiti |
|---|---|---|---|
| attack | 3747 | 2533 | over 2759, retreat 884, repair 69, urgent 31, timeout 4 |
| hold | 288 | 120 | retreat 242, repair 33, urgent 7, over 6 |
| defense | 134 | 32 | over 79, retreat 55 |

Contatori MilitaryTM (somma): wounded 843, repaired 136, unrepaired 59, split 748, attached 29, aa_attack 4, chases 100

**Partita**: 1ª torre media 4.3 min (8/8 team); persi ≤10 22 (17/4/1) · 64 (64/0/0) · 41 (4/11/26); intrusi ≤10 381, con risposta 359 (94%); risposta mediana 34 s; reddito SGO 10 14.9 (nemici 16.4), 20 10.0 (nemici 23.9); ucciso/perso 10 4383/19332, 20 22697/90109, 30 34938/149724; esito persa al minuto 26.7

Tabella T73b (somma degli 8 SGO, ultima riga `military`):

| partita | feriti ritirati | tornati riparati / non riparati | squadre divise | supporti agganciati | antiaeree con un attacco | cacce delle guarnigioni | viaggi attack / hold / defense |
|---|---|---|---|---|---|---|---|
| a | 1108 | 190 / 53 | 788 | 308 | 130 | 81 | 2168 / 219 / 109 |
| b | 843 | 136 / 59 | 748 | 29 | 4 | 100 | 3747 / 288 / 134 |

- I feriti che tornano sono pochi (a 22%, b 23%): gli altri muoiono mentre vanno a riparare o restano feriti a fine partita.
- Perdite in viaggio = 0 in tutti i viaggi: un'unità sotto 0,5 esce dalla squadra come ferita prima di morire, quindi la misura di T73a (903) non è più confrontabile (scelta da rivedere: contare anche i feriti morti).

**Parte 3** — diagnosi (righe `mission` della partita a; non corretto):

| domanda | perché, con i numeri |
|---|---|
| attacchi tanti e brevi | 736 viaggi d'attacco su 2168 (34%) partono con il bersaglio già entro `REACHED` (350 elmo): l'unità è ferma lì al frame dopo (arrivo mediano 1 frame), `endsOnArrival` → «over» → `afterMission` rifà `Pick` dallo stesso posto e riprende lo stesso blob, con un FIGHT nuovo. Il giro va a eventi (`Idle`), non a turni: la squadra 29 del team 0 fa 259 viaggi, uno per frame (intervallo mediano fra due viaggi della stessa squadra: 2 frame), cioè un ordine a frame. |
| | Le squadre d'attacco sono piccole (unità per viaggio mediana 1; 1268 viaggi con una sola unità: limite di divisione 1,5 × max(need, un raider)) e i viaggi lunghi non arrivano: strada mediana 5698 elmo per i non arrivati contro 62 per gli arrivati; 887 finiscono in ritirata (`mustRetreat` in viaggio). |
| timeout dell'hold (T73a 82 e 38) | Dedotto dal codice di T73a: all'hold arrivato la squadra rifaceva `Pick` a ogni turno (scelta (2)); ogni `Pick` è un viaggio nuovo con un FIGHT verso un punto entro `REACHED` e un timeout di strada × 2 / velocità + 300 frame, cioè circa 300 frame; con FIGHT le unità ingaggiano e non sono ferme (idle) entro `REACHED` per `STEP_SHARE` → nessun arrivo in 10 s → timeout. |
| | Prova a contrario: con le ancore (parte 1, `Pick` dell'hold tolto) i timeout dell'hold sono 1 su 219 (a) e 0 su 288 (b); ora l'hold finisce in ritirata (a 182 su 219): le guarnigioni sono di 1 unità (mediana) e la minaccia all'ancora le supera. |

**Parte 5** — `d6b94b2400` («SGO: towers of the first minutes»).

| punto | fatto | scelta (perché) |
|---|---|---|
| `TOWER_SPOTS` | 3 → **2** | — |
| torre del gruppo | `BuildersTM:Ready` dopo un job `mex` ricorda il posto; al job dopo (`groupTower`, prima dell'apertura e dei ruoli) `StaticTM:GroupTower`: gruppo = gli spot entro la gittata a terra della torre (`CompositionTM:ChooseTower`) dal mex fatto; torre se sono ≥ 2, **tutti** con un nostro estrattore finito o in costruzione (quindi è l'ultimo del gruppo) e nessuna torre nostra (finita, in costruzione o in viaggio: `Planned`) copre il centro; posto `outpost` più vicino al centro, entro la gittata | gruppo dalla gittata del mex appena fatto (non dai punti di `ControlAM`: un gruppo per ogni mex, senza dati nuovi); **non dopo i mex di partenza** del comandante (altrimenti la torre arriva prima del lab; la base ha la sua LLT); uno spot solo promesso non conta: la torre la fa chi finisce l'ultimo |
| quote | `OPENING_SHARES` → eco 0,4, difesa 0,2, esercito 0,4 | `defenceQuota` (inversa 0,6 → 1,4): con obiettivo 0,2 l'opzione `defence` vale 1 fino al 12% speso, 0,5 al 20%, veto dal 28%: spende fino al 20% e oltre di poco (spec) |
| `advantage` | tolta dall'opzione `defence` | commento delle quote: la difesa è un obiettivo da spendere |
| apertura | job `llt` dopo `lab` nel passo di partenza del comandante (`startMex, startEnergy, lab, llt, energyUntilUp, assistLab`) | la fine (nano + LLT) non cambia; **conseguenza**: nella strada 3 l'apertura finisce con la nano, prima del secondo costruttore, che quindi non fa più i job del fronte (spec riscritto) |

- Spec: 3 nuovi (torre del gruppo, nessuna torre con spot mancante o promesso o con torre nostra, nessuna dopo i mex di partenza) e la curva di `defenceQuota`; riscritti quelli dell'apertura (LLT dopo il lab), delle quote, dell'`advantage` (non cambia più le torri) e di `TOWER_SPOTS`.
- Controlli: `lx test` 4247 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo (resta quello vecchio di `tryFusion`, «unnecessary-if»); `run_engine_tests.sh` `RESULT: ok`.

**Parte 6** — misura «dopo» (codice fino alla parte 5, stessi startscript, `BLACKBOX` acceso solo in locale; a 327 s, b 286 s; nessun errore Lua):

| partita | 1ª torre (min, media SGO) | mex / energia persi ≤10 | intrusi con risposta | reddito al 10 (nemici) | metallo ucciso / perso al 30 | esito |
|---|---|---|---|---|---|---|
| a prima | 5,4 | 24 / 89 | 84% | 14,6 (16,0) | 51597 / 162619 | aperta |
| a dopo | 1,3 | 14 / 29 | 91% | 17,0 (15,1) | 56248 / 155654 | aperta |
| b prima | 4,3 | 22 / 64 | 94% | 14,9 (16,4) | 34938 / 149724 (al 26,7) | persa al 26,7 |
| b dopo | 1,5 | 12 / 29 | 90% | 17,9 (16,8) | 64248 / 197036 | aperta |

- Lettura: la LLT della base dopo il lab e le torri dei gruppi (59 e 43 torri contro 29 e 25) dimezzano le perdite dell'economia entro il minuto 10 (mex 46 → 26, energia 153 → 58) e portano il reddito sopra quello dei nemici (al 20: 21,8 e 25,9 contro 14,1 e 10,0); b non è più persa.
- Il combattimento non cambia: ucciso / perso al 30 resta circa 1 : 3 (0,36 e 0,33 contro 0,32 e 0,23), le risposte agli intrusi sono simili; una partita per lato e partite non deterministiche (seme dal GameID): differenze piccole sono rumore.

**Parte 7** — `da3c35b7b9` («SGO: cleanup: ZonesGM stats off, TacticTM:Keeps removed») e `192c8cf33b` («SGO: @tune ranges»).
- `zones_gm.lua` `STATS` → false (lo spec delle ancore leggeva la riga: ora legge `zonesgm.reach`). `TacticTM:Keeps` tolta; `COMMIT` resta (lo usa `Pick`); spec: tolti gli assert su `Keeps`, restano quelli su `Pick`.
- Funzioni mai chiamate (non tolte):

| funzioni | perché esistono |
|---|---|
| `GridGM`: `Flood`, `GetCell`, `GridToRawPos`, `PosToCell`, `PosToGrid`, `RawPosToCell`, `RingCells`, `isInMap` | API generale della griglia, ereditata da STAI |
| `MapGM`: `ComponentsIn`, `FinePasses`, `FineSlope`, `LinkedBy`, `PointIn` | API della griglia fine e delle componenti, per i percorsi (rinviati) |
| `BuildGM`: `Fits`, `Height`, `Snap` | la regola di costruzione dell'engine per un punto, per i piazzamenti fuori dalle celle |
| `EcoAM:MetalZones` | i gruppi di spot di un team con stato e minaccia, per chi espande |
| `EconomyTM:History` | la storia delle letture dell'economia, per chi la vuole leggere |
| `players.lua: Events` | lettura del bus degli eventi dei giocatori (lo usano solo gli spec) |
| `tactic_zones: Phase` | la fase dell'espansione (1 spot liberi nelle nostre zone, 2 NEXT) |
| `ZonesGM:Coasts` | le coste fra zone di terra e di mare, per le zone di mare |
| `behaviourfactory: AddBehaviours` | **è chiamata**: dal framework (`shard_runtime/unithandler.lua:49`), non da SGO |

- `--@tune`: **178 costanti segnate** (base metà–doppio, interi arrotondati, quote dentro 0–1); **saltate 49**: engine 21 (frame, byte, `MAX_VERSION`/`FAR` 2^24, quadrati e mappe dell'engine), gioco 2 (`MIN_DAMAGE`, `DEEP` di `movedefs`), enumerazioni/indici/codici/costanti di calcolo 12 (`PRIORITY`, `VULNERABILITY`, `KEY_STEP`, `EDGE`, `MIN_THREAT`…), debug/statistiche/scatola nera 14 (`STATS_FRAMES`, `BB_*`, `MAX_SHAPES`, `OLD` di `ScoutedAM` che è solo del disegno, `MAX_EVENTS`); più 4 assegnazioni multiple di enumerazioni e le liste di dati, non contate. `BIG_TIER` e `BIG_HELD`: il `---@type` passa alla riga sopra.
- Intervalli non standard (13): `SPLIT` 1–3, `CHOKE_SIDE` 1–2,2, `ECO_CLUSTER_GROWTH` 1,1–3 (sotto 1 il significato si rovescia); `RETREAT_HEALTH` 0,25–0,75 e `REPAIRED_HEALTH` 0,6–1 (uno sotto l'altro); `ROLE_SHARE` e `DRASTIC` 50–100 (punti di una bandiera, 100 al più); `SPOT_LINK` 363–1024 (non sotto la diagonale di una cella, dal suo commento); `BUILDERS_MAX` 4–10, `AA_PER_ATTACK` 1–2, `TOWER_SPOTS` 2–3, `FUSIONS_BEFORE_AFUS` 2–4 (dall'utente); `Toolbox.THREAT_EDGE` 0,5–1 (un peso).
- Controlli: `lx test` 4247 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok (tutti i file di SGO); EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`; partita DWorld a di 3 minuti senza errori.

### T73a (agente locale, 10 dicembre 2026) — verificato dal coordinatore e chiuso (partita b e `--shuffle` aggiunti il 10 dicembre; scelte (1)–(7) accettate per ora; limite di 4 AI per tipo → T74, parte 0)

Modello: **Opus 5.5**. Chiuso in anticipo per i token; partita b e `--shuffle` aggiunti dopo.

**Fatto**: `9a099f6470` (solo rinomina con `git mv`, canale `militarytm`) e `f53e7df259` (squadre, missioni, timeout). File nuovi `military_move.lua`, `military_attack.lua`, `military_defense.lua`, `military_scout.lua`; startscript `q_isthmus_8v8_a.txt` / `_b.txt`.

- **Registrazione**: `TacticTM.AddOption` / `AddInput` (con lo stesso nome sostituiscono), chiamate dai file delle missioni al caricamento; `military_tm.lua` le include in fondo e `modules.lua` lo carica dopo `tactic_tm.lua`, quindi prima di ogni `Init`. Negli spec `sgo_team.load` include `military_tm.lua` dopo `tactic_tm.lua`. Famiglie create dalle opzioni.
- **Hold dentro defense**: una sola opzione `military:defense` = `any{ defend di prima, hold }`; per tenere il peso 0,5 dell'hold ho aggiunto a `TacticTM.Curve` un `ceiling` facoltativo (gli stessi punteggi di prima).
- **Scelte non scritte nel compito** (da verificare): (1) una squadra che prende la stessa ancora di defense **si unisce** alla squadra già lì (senza questo l'esercito si spezzava in squadre da 1–2 unità in hold e non attaccava mai); (2) all'hold, una volta arrivata, la squadra rifà `Pick` a ogni turno (lì aspetta un'opzione migliore); (3) fine «over» → nuovo `Pick` da dove si trova, altrimenti torna al rally; timeout → torna al rally; (4) urgenza: `URGENT_THREAT` 400 su `baseThreat`, una sola squadra alla volta, salta il controllo di `need`; (5) `need` minimo = `StaticTM:groundLeast()`; (6) `Force(nil)` = metallo della rete di movimento più forte (tutte le sue squadre); (7) `Release` di `TacticTM` cancella anche `FAILED`.
- **Limite del framework**: `loader/admission.lua` ammette **4 AI per tipo**: alla prima partita a erano partite solo 4 SGO su 8. Per le prove l'ho portato a 8 **solo in locale** (come dice il commento del file), poi rimesso a 4: non committato. Domanda: serve un compito «Shard …» per un limite più alto o configurabile?
- **Mappe da 16 partenze** in `~/.spring/maps` (conteggio di `startPos` in `mapinfo.lua`): 71 archivi, fra cui `supreme_isthmus_v2.1.sd7`, `all_that_glitters_v2.2.3.sd7`, `dworld_v4.sd7`, `the_tartar_steppe_v1.1.sd7`, `forge_v2.3.sd7`, `tabula_remake_1.5.1.sd7`, `melting_glacier_v1.1.2.sd7` (lista completa nel conteggio, rifacibile).
- **Tempo reale** di una partita 8v8 di 30 minuti a velocità massima: **438 s** (con 4 SGO: 134 s).

Partite su Isthmus, 30 minuti, 8 SGO contro 8 BARb easy: **a** SGO sulle partenze pari, **b** sulle dispari (fazioni a rotazione).

| missione | viaggi | arrivati | frame / 1000 elmo | perdite in viaggio | come sono finiti |
|---|---|---|---|---|---|
| a: attack | 792 | 488 (61%) | 156 | 903 | over 637, ritirata 123, urgente 28, timeout 2, morte 2 |
| a: defense | 200 | 43 (21%) | 687 | 299 | over 167, ritirata 29, timeout 4 |
| a: hold | 282 | 109 (38%) | 698 | 21 | over 158, timeout 82, ritirata 21, urgente 21 |
| b: attack | 444 | 119 (26%) | 250 | 683 | over 243, ritirata 157, urgente 36, morte 7, timeout 1 |
| b: defense | 173 | 28 (16%) | 1037 | 200 | over 132, ritirata 30, timeout 11 |
| b: hold | 252 | 125 (49%) | 471 | 34 | over 168, timeout 38, ritirata 24, urgente 21, morte 1 |

Kill / perdite (unità, 8 SGO): a 437 / 2127, b 375 / 1756. Esito: nessun vincitore a 30 minuti in tutte e due. Gli arrivi in attacco salgono dal 9% di T71 al 61% (a) e 26% (b): il lato conta molto. Da guardare: molti viaggi (frame / 1000 elmo bassi = viaggi brevi, forse attacchi ripetuti a blob vicini); i timeout dell'hold (82 in a, 38 in b). Tempo reale: a 438 s, b 336 s. La correzione di `idleSerial` (un'unità che entra in una squadra non porta l'idle della vecchia) è arrivata dopo la prima prova a 4 SGO: c'è in a e in b.

- Controlli: `lx test` 4212 ok, 0 falliti, 1 pending, anche con `--shuffle`; StyLua, luacheck ok; EmmyLua nessun avviso sui file toccati; `run_engine_tests.sh` `RESULT: ok`. `STATS` torna `false`.

### T72 (agente locale, 10 dicembre 2026) — verificato dal coordinatore (a campione: relay, rifiuto del timeout scaduto, 0 → nil; prova nell'engine: idle ~11 frame dopo il timeout, coerente con lo `SlowUpdate` ogni 15)

Modello: **Sonnet 5.5**.

**Fatto**: «Shard runtime: timeout in the orders of the AI» (`8ba0f72753`) su `shardST1`, poi merge in `sgo1` senza conflitti. `game:GiveOrder(id, cmd, params, options, method, timeout)`; formato versione 3 (timeout U32 in ogni record, `PackOrder`/`PackGroup` lo prendono come ultimo argomento facoltativo, `UnpackOrder` lo restituisce per ultimo); il relay rifiuta il record con timeout non maggiore del frame di emissione e passa `nil` per 0; guida (`.ai-notes/drafts/README.md`) aggiornata. STAI e SGO non toccati.

- **Prova nell'engine**: gadget di controllo `.ai-notes/tools/order_timeout_gadget.lua` (`run_order_timeout.sh`), messaggi binari veri attraverso un relay suo, ordini al frame 30:

| caso (chiamata dell'engine) | timeout | idle al frame |
|---|---|---|
| un ordine (`GiveOrderToUnit`) | 90 | 101 |
| due ordini in coda (`GiveOrderArrayToUnit`) | 90, 120 | 131 |
| gruppo di 2 (`GiveOrderToUnitArray`) | 90 | 101, 102 |
| senza timeout | – | mai fino a 300 |
| timeout = frame di emissione | rifiutato | nessun ordine |

  Con un secondo ordine in coda senza timeout, allo scadere del primo (frame 104) l'unità passa al secondo, senza `UnitIdle`.
- `shard_null` non aveva `game:GiveOrder`: aggiunto, ritorna `false`.
- Nei metodi ad array un numero vale per tutti i comandi (`options` invece lì rifiuta il numero). `ShardUnit:Move` e simili non prendono il timeout: solo `game:GiveOrder`.
- Messaggio più grande: 30.896 byte (era 30.816).
- Controlli su `shardST1` e `sgo1`: `lx test` 0 falliti nei due ordini (2868 e 4214 ok, 1 pending); StyLua e luacheck ok; EmmyLua sui file toccati solo suggerimenti; `run_engine_tests.sh` e `run_order_timeout.sh` ok.

### T71 (agente locale, 10 dicembre 2026) — verificato dal coordinatore (a campione: `blobRisk` in `chooseAttack` e `BestRatio`, rischio in `chooseDefence`; ciclo sparito, arrivi ancora 7 su 75: le mete finiscono per le scelte di `TacticTM` e dei blob, non per il movimento; loop dei «defend» da T70)

Modello: **Sonnet 5.5**.

**Fatto**: commit «SGO AttackTM: …». Nuova `blobRisk` = `max(blobThreat, threatAt(blob))`, usata da `chooseAttack` e anche da `BestRatio` (altrimenti il confronto coi pari merito scarterebbe tutto; quindi cambia anche il punteggio dell'attacco in `TacticTM`). `chooseDefence` **aveva lo stesso scarto**: `POINT.threat` è quella del costruttore anfibio, nel suo strato; ora serve anche `threatAt(GROUP, punto) <= 1,5 × forza`. Spec: 2 nuovi. Startscript `p_dsd_3sgo_3barb_a.txt` / `_b.txt`: SGO sulle partenze 0, 2, 4 (a) e 1, 3, 5 (b), 6 e 7 vuote.

| modo (fazione) | partita | attacchi | arrivati (80%) | frame / 1000 elmo | dispersione | perdite in viaggio | capo morto per primo | capo–scorta media / max | ritirate in attacco / tutte | kill / perdite (unità) |
|---|---|---|---|---|---|---|---|---|---|---|
| fight (Armada) | a | 12 | 1 | 643 | 1232 | 32 | – | – | 2 / 9 | 41 / 116 |
| fight (Armada) | b | 15 | 3 | 717, 387, 699 | 533, 264, 1988 | 4 | – | – | 1 / 1 | 34 / 89 |
| steps (Cortex) | a | 10 | 1 | 573 | 69 | 19 | – | – | 3 / 12 | 36 / 80 |
| steps (Cortex) | b | 15 | 0 | – | – | 8 | – | – | 1 / 5 | 19 / 85 |
| escort (Legion) | a | 4 | 1 | (1213, tratta di 89 elmo) | 286 | 2 | 0 su 1 | 75 / 165 | 1 / 9 | 21 / 79 |
| escort (Legion) | b | 19 | 1 | 625 | 226 | 10 | 0 su 1 | 79 / 172 | 0 / 0 | 19 / 89 |

- **Esito**: vincono i BARb in tutte e due (min 14,5 e 14,1). Con `deathmode=com` e alleati le tre SGO cadono insieme alla fine; kill e perdite sono all'ultimo riepilogo (min 14).
- **Il ciclo attacco → ritirata è sparito** (T70: 128 ritirate in una partita; ora 30 in a e 6 in b), **ma gli arrivi restano pochi: 7 su 75**. Come finiscono gli altri 68: nuovo attacco 33, hold 16, difesa 11, ritirata 8. Ipotesi, non verificata: il blob mobile lascia la cella della meta (in b le tre squadre chiudono il viaggio nello stesso frame).
- **Le misure non bastano ancora per scegliere un modo**; inoltre modo e fazione coincidono in entrambe le partite.
- **Problema visto, non toccato** (viene da T70): in b ogni SGO fa 174–191 «defend»: arrivata al punto, gli idle la danno per raggiunta, e al turno dopo sceglie lo stesso punto (una ogni ~27 frame).
- Controlli: `lx test` 4207 ok, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato. StyLua e luacheck ok; EmmyLua sui due file solo suggerimenti già presenti. `run_engine_tests.sh`: `RESULT: ok`. Nelle partite solo gli errori soliti dell'engine/grafica. `STATS` torna `false` nel commit.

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

