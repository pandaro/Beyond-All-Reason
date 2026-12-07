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

### T57a — il tipo di lab, e le correzioni di T56 (Opus 5.5, impegno medium)

*Perché medium*: utility su dati che esistono già (reti di `MapGM`, raggiungibilità e candidate di T53), nessuna struttura nuova.

Branch **`sgo1`**. Solo `SGO/`, i suoi spec e `.ai-notes/tools/startscripts/`. Commit per modulo. Pesi, curve e soglie **in cima ai file** (parametri esterni e settabili). Niente timer per decidere. **Risultati corti**: tabelle essenziali, niente ripetizioni.

**Parte A — correzioni di T56** (risposte dell'utente).
1. **Metà del comandante**: un mex è suo se è più vicino alla nostra partenza che a quella di ogni nemico **vivo**, **e** se dista dalla nostra partenza al più quanto la nostra partenza dista dal **centro della mappa** (`COMMANDER_REACH`, fattore 1, parametro). Finiti quei mex si ferma e lavora in base (`[SGO commander] … home`).
2. **Memoria del nemico per `advantage`**: si ricorda solo il metallo dei nemici visti **nel nostro territorio o al confine** (`TerritoryAM`: celle nostre o contese); gli altri restano solo finché si vedono. In FFA non si sommano più gli eserciti di nemici che combattono altrove.

**Parte B — il tipo di lab** (decisioni dell'utente del 7 dicembre).
3. **Primo lab**: utility fra i lab T1 della fazione che il comandante sa fare: **bot, veicoli, hover, cantiere navale**. **Lab aereo escluso** (sarà il ruolo aria di `StrategyAM`). Considerazioni:
   - **voto di STAI** come partenza (`STAI/labshst.lua` `factoriesRating`): per ogni unità dell'esercito del lab, parte della mappa e degli spot raggiunti dalla sua mobilità (reti di `MapGM`, dalla partenza); media sulle unità; normalizzato sul migliore;
   - **raggiungibilità dei bersagli** come in T53 (partenze nemiche all'inizio): parte dei bersagli raggiunti dall'esercito del lab; **veto a 0**;
   - **hover da evitare il più possibile** (utente: «poco efficiente»): peso basso (`HOVER_WEIGHT`, parametro), vince solo se nient'altro arriva;
   - cantiere navale solo con un posto in acqua costruibile vicino alla partenza.
   - Riga `[SGO lab]` con i punteggi di tutti i lab e il perché.
4. **Il lab scelto vale per tutto SGO**: apertura (`lab`, `LAB_QUEUE`, costruttore del lab), posti di `PlacesGM`/`BuildingsTM` (footprint del lab scelto, porta verso il centro come T56), `labBuilders`, `CompositionTM`. Oggi `FactionLists.lab` è il lab bot fisso: diventa la scelta.
5. **Un altro lab T1 solo quando serve** (utente): nuova opzione `lab` di `TacticTM` che vale solo quando **nessun lab che abbiamo** arriva ai bersagli (le righe `none reaches`/`none hits` di T53 per lo scopo `army` in tutti i nostri lab); sceglie il tipo con la stessa utility del punto 3. Per il resto niente secondo lab T1: l'eccesso di metallo si spende con il T2 (T57b).

**Prove** (regola di questa fase: **una sola partita**):
- **FFA a 8 su DSD 8 Way** (`n_dsd8_ffa8.txt`): 3 SGO, 3 BARb easy, 2 STAI, SGO mai vicine, 30 minuti, velocità massima. Serve anche a provare la correzione del comandante.
- **Solo il voto dei lab, senza partita** (avvio di 1 minuto, nessuna analisi oltre la riga `[SGO lab]`): `Shore_to_Shore_V3` (acqua: T53 non arrivava nessuno), `comet_catcher_remake_1.8`, `eye_of_horus_1.7.1`. Riporta il lab scelto e i punteggi.
- spec: metà del comandante (nemico morto ignorato; limite di distanza); memoria solo in territorio nostro o conteso; voto dei lab su mappe finte (terra, acqua, misto); hover che perde a parità; veto a 0; aereo mai scelto; opzione `lab` solo con «nessuno arriva».
- Riporta in breve: lab scelto per team e mappa; comandanti morti e dove si ferma ciascuno; `advantage` ai minuti 5 / 10 / 15 / 20 (contro T56); chi è vivo a 30 minuti; ms di `TacticTM`; `Init`.

**Controlli**: `lx test` nei due ordini (`.emmyrc.json` ripristinato), StyLua 2.5.2 (`~/.local/bin/stylua`), EmmyLua e `luacheck` 1.2.0 a 0 errori e 0 warning nei file toccati, `run_engine_tests.sh`. Nei risultati: file toccati, numeri, domande.

## Risultati

### T57a (agente locale, 7 dicembre 2026)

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

### T55 (agente locale, 7 dicembre 2026) — verificato dal coordinatore (risposte dell'utente: memoria del nemico che cala, scout più economico, soglia d'aria più bassa senza base vista, prove su DSD 8 Way: in T56)

**Fatto**: parti A e B in sette commit di codice: «SGO DebugGM: …» (`debug_gm.lua` e i 12 moduli che disegnano, `map_gm.lua` compreso, con gli spec), «SGO EnemyAM: …» (`enemy_am.lua`, spec, `spec/support/sgo_team.lua`), «SGO CompositionTM: …» (`composition_tm.lua`, spec), «SGO LabsTM: …» (`labs_tm.lua`, `attack_b.lua`, spec di labs e attack), «SGO TacticTM: …» (`tactic_tm.lua`, spec di tactic e builders), «SGO AttackTM: …» (disegni del canale 9), «SGO EconomyTM: …» (la riga di STATS scriveva male un rapporto infinito: errore in partita, team 3 al frame 22066, solo con STATS acceso). Questo è il commit «Handoff», con gli startscript nuovi `l_pentos_ffa5.txt` e `m_sgo_vs_barb_horus.txt`. Loader, `shard_runtime/`, STAI e `Shard/` non toccati; `STATS` spento in tutti i moduli. Controlli: `lx test` **3599 ok**, 0 falliti, 1 pending (`def_invariants_spec`), anche con `--shuffle`; `.emmyrc.json` ripristinato; StyLua ok; `luacheck` 0 / 0 in 38 file; EmmyLua 0 warning e 0 errori nei file toccati; `run_engine_tests.sh` `RESULT: ok`.

**Parte A — canali**
- Tabella unica `DebugGM.CHANNELS` (nome interno → canale) in `debug_gm.lua`, come nel compito: 1 `mapgm`; 2 `territoryam`, `controlam`; 3 `enemyam`, `blobsam`; 4 `threatam`, `damageam`; 5 `scoutedam`, `coveram`; 6 `alliesam`, `ecoam`; 7 `buildingstm`; 8 `tactictm`; 9 `attacktm`. I `CHANNEL` locali dei moduli la leggono.
- Il widget cancella un canale intero di un team (`EraseAll`): `DebugGM.Clear(module)`, all'inizio di ogni `DrawDebug`, cancella il canale e fa ridisegnare gli altri moduli accesi dello stesso ambito su quel canale (altrimenti `ThreatAM` cancellava `DamageAM`).
- `MapGM`: tutto sul canale 1, a livelli accesi a parte (`spots` acceso all'inizio; `buildable`, `buildablesub` e uno per tipo di movimento: `veh 1`, `veh 2`… per le reti).
- `TacticTM` (canale 8, nuovo): candidati della difesa con il punteggio, punto da difendere scelto, fronte, punto `hold`, e alla base una riga di stato («opening road 2 at builder1 | build mex 0.80 | advantage 1.20 | air off»). `AttackTM` (canale 9, nuovo): gruppi (cerchio, linea al goal o al punto di raccolta, bersaglio) e linee degli scout.
- Comandi solo in minuscolo: `sgodebug all on|off` (anche tutti i livelli), `sgodebug <1-9> on|off`, `sgodebug <modulo> on|off`, `sgodebug <modulo> <livello> on|off`, `sgodebug` = elenco. I nomi con maiuscole non sono più riconosciuti. Lo spec prova anche che ogni file di `modules.lua` con `DrawDebug` ha un canale 1–9.
- In partita (Pentos, comandi da `debugcommands` ai frame 900–906), elenco dopo `all on`:
```
[SGO debug] all the drawings on
[SGO debug] 1: mapgm on (spots:on buildable:on buildablesub:on veh:on bot:on amp:on spider:on hov:on shp:on sub:on air:on)
[SGO debug] 2: controlam on, territoryam on
[SGO debug] 3: blobsam on, enemyam on
[SGO debug] 4: damageam on, threatam on
[SGO debug] 5: coveram on, scoutedam on
[SGO debug] 6: alliesam on, ecoam on
[SGO debug] 7: buildingstm on
[SGO debug] 8: tactictm on
[SGO debug] 9: attacktm on
[SGO debug] all the drawings off
[SGO debug] channel 8 on (3 objects)
[SGO debug] channel 9 on (3 objects)
[SGO debug] mapgm veh on (1 object)
```
  Nessun errore. I disegni a schermo li deve guardare una persona (headless).

**Parte B — cosa c'è**
- **`advantage`** = (metallo del nostro esercito vivo o nel lab, secondo ritorno di `LabsTM:ArmyMetal`, + `ADVANTAGE_EVEN`) / (`EnemyAM:ArmyMetal()` + `ADVANTAGE_EVEN`). `EnemyAM:ArmyMetal` = mobili nemici armati noti (visti o fantasmi, comandanti esclusi) + puntini radar mobili a `UnknownMetal`; `AirMetal` la parte in aria. Entra in `defence` (veto da 1,5: in vantaggio niente torri), `mex`, `buildpower`, `batch:builder` (in svantaggio l'eco sale) e `batch:army` (in svantaggio meno lotti d'esercito). Il 20% della difesa è segnato `TEMPORARY`, tetto e non obiettivo. Nuovi campi `advantage=` nelle righe `[SGO defence]` e nel riepilogo, `spots=` in `[SGO defence]`.
- **Torri**: un punto vale solo se la torre scelta (`CompositionTM:ChooseTower`, la sua gittata) copre almeno `TOWER_SPOTS` 3 metal spot di `MapGM`, o se è base, choke o fronte (`FrontPoint`). Conteggio in cache per punto e gittata.
- **Aria**: minimo con aerei visti = `max(AIR_SEEN_LEAST × raider, EnemyAM:AirMetal())`. `unseen` da solo non accende più: il fatto è `income` o `income+unseen`.
- **Quote per metallo**: `LabsTM` tiene il metallo vivo per scopo; la riga di STATS dà `metal=` per scopo e `army_metal=` per unità (parte del metallo dell'esercito), oltre a scelte e unità. `returns` era già per metallo.
- **Scout di ripiego**: se il lab non ha candidate `scout`, `CompositionTM:Candidates` dà l'esercito del lab con le considerazioni dello scout (la più veloce ed economica), la migliore, 1 a lotto, senza sorteggio. Un'unità d'esercito nata per un lotto scout è uno scout (`LabsTM:PurposeOfUnit` → `AttackB` la manda in ricognizione).

**Valori di partenza**

| parametro | curva e numeri | da dove |
| --- | --- | --- |
| `ADVANTAGE_EVEN` | 300 metallo sommati ai due lati (vantaggio ~1 finché gli eserciti sono piccoli) | prima taratura |
| `defence`: `advantage` | inverse 0,8–1,5, senza floor (veto da 1,5) | regola dell'utente, prima taratura |
| `mex`, `buildpower`: `advantage` | inverse 0,8–1,5, floor 0,7 | prima taratura |
| `batch:builder`: `advantage` | inverse 0,8–1,5, floor 0,6 | prima taratura |
| `batch:army`: `advantage` | lineare 0,5–1, floor 0,6 | prima taratura |
| `TOWER_SPOTS` | 3 metal spot nella gittata | compito |
| `AIR_SEEN_LEAST` | 1 raider, sotto la minaccia aerea vista | T54 |
| quota difesa | 20% tetto `TEMPORARY` | utente |
| scout di ripiego | 1 unità a lotto, la migliore per l'utility dello scout | compito |

**Partita 1v1** (`m_sgo_vs_barb_horus.txt`: BARb easy arm team 0 contro SGO cor team 1, Eye Of Horus 1.7.1, STATS acceso). **Vince SGO al minuto 15,6.** Metallo prodotto SGO +49111 contro BARb +15413; danni fatti SGO 31606, BARb 50938.
- `advantage` per minuto 1–15: 1,00 · 1,43 · 2,90 · 3,26 · 4,45 · 6,28 · 6,99 · 4,61 · 6,63 · 7,50 · 4,15 · 10,35 · 13,27 · 2,49 · 2,07. Sopra 1,5 dal minuto 2: **nessuna torre di terra dall'utility**.
- Quota difesa / torri min 3–8: 0,00/1 · 0,10/2 · 0,13/3 · 0,09/3 · 0,03/3 · 0,00/3 (le 3 torri dell'apertura); poi 0.
- **Prima AA**: **corerad** ai frame 27310 e 27360, coprono 4 e 5 spot, fatto `income` (acceso a 27023); `advantage` 0,57 e 0,67 in quelle righe (l'esercito nemico visto era salito).
- Scout: corak ×6 lotti (ripiego).
- Unità (metallo dell'esercito): corak 0,45, corstorm 0,30, corthud 0,25; corak 64% delle scelte / 78% delle unità / **55% del metallo**.
- Energia < 100: 14/62. Eccesso di metallo min 0 / 5 / 10 / 15: 0,3 / 0 / 0 / 7,7.

**Partita FFA a 5** (`l_pentos_ffa5.txt`, Pentos_V1, 30 min previsti). Team: 0 SGO arm, 1 BARb easy cor, 2 STAI cor, 3 SGO cor, 4 SGO leg; partenze nell'ordine dei team. **Le SGO non possono stare tutte separate**: con 5 partenze in anello e 3 SGO, due sono per forza vicine (servirebbero 3 AI non SGO); l'anello è 0-2-4-1-3, quindi solo 3 e 0 sono vicine, 4 sta fra STAI e BARb.
- **Finita al minuto 21,7: vince il team 4 (SGO leg)** (deathmode com). Ultimo minuto con unità: BARb min 10, SGO cor (3) min 13, SGO arm (0) min 14; STAI aveva ancora 80 unità al minuto 21 ma il comandante era morto.
- Torri dall'utility: team 3 corhllt su un choke al frame 15928 (0 spot, `advantage` 1,08) e corllt su un choke a 18328 (2 spot, costruita da corcom); team 4 leglht su un choke a 17465 (1 spot, `advantage` 1,24). **Nessuna torre su gruppi di mex** (T54: 11 LLT in 15 minuti).
- `advantage` min 3 / 6 / 9 / 12 / 15 / 18 / 21: team 0 2,26 · 5,44 · 2,34 · 4,79 · –; team 3 2,67 · 3,60 · 1,16 · 0,53 · –; team 4 2,70 · 5,43 · 4,09 · 3,18 · 1,53 · 6,45 · 19,30. Quota difesa 0,00–0,05.
- Aria: nessun fatto d'aria acceso, nessuna AA.
- Scout: team 0 armflea (lab con scout), 5 uscite; team 3 corak 4; team 4 **25 lotti** (leggob 68% / legcen 32%; legcen ha il 68% del metallo degli scout).
- Unità (scelte / unità / metallo): team 0 armpw 44 / 66 / 42%; team 3 corak 50 / 66 / 41%; team 4 legcen 25 / 13 / 31%, leggob 45 / 60 / 30%.
- Energia < 100: 15/86, 11/82, 21/86 (team 0, 3, 4). Eccesso di metallo quasi sempre 0; team 4 44,2 al minuto 20.

**Tempi**: `TacticTM` 0,198 ms in media, 1,0 al massimo (1v1); 0,153 / 1,3 (FFA). `AttackTM` 0,424 ms in media nella FFA, con i canali 8 e 9 e il livello `veh` di `MapGM` accesi tutta la partita. `ControlAM` 10,1 ms al massimo. `MapGM` init 512 ms (Horus) e 1190 ms (Pentos); finestra di `Init` ~1,64 s e ~1,77 s. Un solo errore di SGO, quello di `EconomyTM` (corretto).

**Problemi**
- **`advantage` quasi sempre sopra 1,5**: conta solo l'esercito nemico noto adesso. I nemici usciti dalla vista spariscono dalla memoria dopo un po', i puntini radar valgono `UnknownMetal`; il nostro esercito invece c'è tutto. Risultato: niente torri di terra in 1v1, e solo 3 nella FFA (tutte su choke).
- Scout di ripiego: legcen (più caro) scelto dall'utility nel 32% dei lotti di team 4, con il 68% del metallo degli scout; 25 lotti scout in 21 minuti.
- `unseen` con `income` è ridondante: `income` da solo già accende, quindi `unseen` oggi cambia solo il testo del fatto.

**Domande**
- La memoria dell'esercito nemico per `advantage`: tenere il metallo visto con un decadimento lento (per esempio metà in 3 minuti) invece di contare solo i nemici noti adesso?
- Scout di ripiego: la più economica in assoluto (come scrive il compito, «unità più conveniente») invece della migliore per l'utility dello scout?
- `unseen`: toglierlo (oggi non cambia nulla) o farlo valere come moltiplicatore della soglia `income` (per esempio `AIR_INCOME` più basso se la base nemica non è vista)?
- FFA: con 3 SGO su 5 partenze due sono sempre vicine; ridurre a 2 SGO o va bene così?

### T54 (agente locale, 7 dicembre 2026) — verificato dal coordinatore (risposte dell'utente alle domande: minimo d'aria dalla minaccia vista, `unseen` solo con l'economia, 20% tetto indicativo e statiche secondo il vantaggio, mai una LLT per mex, quote per metallo, scout di ripiego: in T55)

**Fatto**: i punti 1–9, in otto commit di codice: «SGO EnemyAM: …» (`toolbox.lua`, `enemy_am.lua`, spec), «SGO AlliesAM: …» (`allies_am.lua`, spec, `spec/support/sgo_ally.lua`), «SGO LotsGM: …» (`lots_gm.lua`, spec), «SGO LabsTM: …» (`labs_tm.lua`, spec), «SGO CompositionTM: …» (`composition_tm.lua`, spec), «SGO TacticTM: …» (`tactic_tm.lua`, spec, `spec/support/sgo_team.lua`), «SGO BuildersTM: …» (`builders_tm.lua`, spec), «SGO AttackTM: …» (`attack_tm.lua`, spec); questo è il commit «Handoff». Loader, `shard_runtime/`, STAI e `Shard/` non toccati. `STATS` acceso solo per le partite, spento in tutti i moduli. Controlli: `lx test` **3587 ok**, 0 falliti, 1 pending (`def_invariants_spec`), anche con `--shuffle`; spec di SGO 726 ok; `.emmyrc.json` ripristinato; StyLua ok (19 file); `luacheck` 0 / 0 in 19 file; EmmyLua 0 warning e 0 errori nei file toccati (i 15 errori del repo sono altrove); `run_engine_tests.sh` `RESULT: ok`.

**Cosa c'è**
- **Quote** (`PROFILES.generalist.SHARES`, sostituisce `ARMY_SHARE`): apertura eco 50 / difesa 0 / unità 50; dopo eco 40 / difesa 20 / unità 40. `armyShare` conta anche il metallo delle difese finite (`UnitBuilt`) nella stessa finestra; ingressi `defenceShare`, `armyQuota`, `defenceQuota` (quota / obiettivo; con obiettivo 0 la quota è enorme → veto). `batch:army` e `batch:scout` guardano `armyQuota`, `defence` guarda `defenceQuota`.
- **Minimo a terra**: `LotsGM:Raider(side)` = il più economico con dps a terra dell'esercito dei lab T1 della fazione (una volta per partita); `TacticTM` prende le fazioni nemiche da `GetTeamInfo` (`armada/cortex/legion`), tutte se una è ignota. Il minimo è il metallo del raider (la minaccia di `ThreatAM` è in metallo): contro arm armpw 54, contro cor corak 43, contro leg leggob 30.
- **Minimo in aria**: 0 con un alleato d'aria (`AlliesAM:AirAlly`: un altro team dell'alleanza con aerei armati o un lab d'aerei finito). Altrimenti acceso dal primo di: `seen` (`EnemyAM:AirSeen`: lab d'aerei, aereo, o puntino radar sullo strato A), `income` (estrattori nemici visti × 2 / team + 2 ≥ 15 metallo/s), `unseen` (la partenza di un nemico non vista da 9000 frame). Valore: `AIR_LEAST` 0,5 del raider; **con aerei visti `AIR_SEEN_LEAST` 1** (vedi problemi). Il fatto si rivaluta a ogni sguardo: `unseen` si spegne quando la base è rivista; `airFirst`/`airFirstWhy` tengono il primo.
- **Dove** (`TacticTM:lookDefence`, ogni 30 frame): per ogni punto (base, gruppi di mex nostri o contesi, geo, choke nostri) e per strato G/A: veto se territorio nemico, non raggiungibile, già coperto (torre nostra finita o in costruzione, piano di un costruttore, torretta alleata di `AlliesAM` con gittata sul punto) o fallito da meno di 1800 frame; punteggio = `threat` × `choke` × `position` × `resources`. `DefenceTarget()` è il migliore; `defenceNeed` il suo punteggio. **Una torre per punto e per strato**; contro di più copre l'esercito.
- **AttackTM e i punti con torre**: `army:defend` va al punto nostro (territorio nostro o conteso) con più minaccia sopra `DEFEND_THREAT` 150, qualunque sia; **non guarda le torri**, quindi difende i punti con torre come gli altri. Non cambiato. **`army:hold`** ora va al punto con torre nostra con più minaccia vista (a parità il più sul confine), altrimenti alla base, con `FIGHT`; il goal finisce se il punto si sposta di più di `REACHED`.
- **Quale torre** (`CompositionTM:ChooseTower`): fra le unità ferme di categoria `turret`, T1, che il costruttore sa fare e con dps e gittata > 0 sullo strato: `towerDps` (dps per metallo relativo), `towerRange` (relativa), `hp` (relativo), `cost` (secondi di income). Scelte viste: armllt, corllt/corhllt, leglht; AA armcir, cormadsam, legrl.
- **Chi** (`BuildersTM:tryDefence`): il costruttore libero (in attesa, che aiuta, o quello che cerca lavoro) più vicino al punto che sa fare la torre e lo raggiunge; il comandante solo entro `COMMANDER_FRONT` 1500 dal punto del fronte. Torre in cella `outpost` (base: `mix`); se il posto trovato è fuori gittata dal punto, il punto è segnato fallito. Al più 2 torri in corso (`pending` 2).
- **`energyUntilUp`**: al consumo si somma `LabsTM:AssistDrain(buildSpeed del comandante)` (energia dell'unità in testa del lab pronto, o del costruttore più economico) quando il comandante non sta già assistendo.
- **Rendimenti decrescenti**: considerazione `returns` = metallo vivo di quell'unità / metallo vivo dell'esercito (`LabsTM:ArmyMetal`), inverse 0,1–0,4, floor 0,1.
- **Scout di cor/leg**: corlab e leglab non ne hanno; esistono solo nei lab di veicoli T1 (corvp → corfav, legvp → legscout; armvp → armfav). Facendo solo lab di bot **va bene così finché non c'è la scelta del tipo di lab**.
- **Righe `[SGO defence]`**: una per torre chiesta, più una per cambio del fatto d'aria (`air=unseen first=9031:unseen`). Esempio:
```
[SGO defence] team=0 frame=13446 point=group:4672,2560 layer=G seen=0 least=G:43,A:21 raider=corak score=0.40 why=threat:1.00>1.00,choke:0.00>0.40,position:0.82>1.00,resources:1.00>1.00 tower=armllt score=1.00 builder=25947:armcom distance=568 share=0.05/0.20 air=unseen
[SGO defence] team=1 frame=17040 point=group:…,… layer=A seen=0 least=G:43,A:43 raider=corak … tower=cormadsam … builder=…:corck distance=3520 share=0.11/0.20 air=seen
```

**Valori di partenza**

| considerazione | curva e numeri | da dove |
| --- | --- | --- |
| quote | apertura 50/0/50, dopo 40/20/40 | utente |
| `defence`: `defenceQuota` | inverse 0,6–1,4 (veto da 1,4) | come `armyShare` di T51/T52 |
| `defence`: `defenceNeed` | lineare 0–0,3 | prima taratura |
| `defence`: `metalLevel` | lineare 0–0,2, floor 0,3 | prima taratura |
| peso `defence` / `pending` | 1 / 2 (prima 0,6 / 1: quota 0,02–0,09) | prima taratura, dalla partita (a) |
| `batch:army`: `armyQuota` | inverse 0,6–1,4, floor 0,2 | da `armyShare` 0,3–0,7 di T53 riportato alla quota |
| `batch:scout`: `armyQuota` | inverse 0,6–1,4, floor 0,5 | prima taratura |
| punto: `threat` | lineare 0–1 (minaccia / minimo a terra) | prima taratura |
| punto: `choke` / `position` / `resources` | lineare 0–1 floor 0,4 / 0–0,8 floor 0,3 / 0–1 floor 0,4 | prima taratura |
| minimo a terra | 1 raider (il suo metallo) | compito |
| `AIR_LEAST` / `AIR_SEEN_LEAST` | 0,5 / 1 del raider | prima taratura (1 dopo la partita c) |
| `AIR_UNSEEN` | 9000 frame (5 min) | prima taratura |
| `AIR_INCOME`, `MEX_METAL`, `COMMANDER_METAL` | 15 / 2 / 2 metallo al secondo | prima taratura (BARb non ha una soglia per il lab d'aerei: il suo `income_tier` 30 di armap sceglie solo il mix di unità) |
| `CHOKE_SIDE` | 1,1 | prima taratura |
| `DEFENCE_FRAMES` / `DEFENCE_RETRY` | 30 / 1800 frame | prima taratura |
| torre: `towerDps` / `towerRange` / `hp` | lineare 0–1, floor 0,3 / 0,5 / 0,5 | prima taratura |
| torre: `cost` | inverse 8–30 s di income, floor 0,05 (armllt piena fino a ~10 di income, armhlt da ~15, armguard mai presto) | prima taratura |
| `COMMANDER_FRONT` | 1500 elmo | prima taratura |
| `returns` | inverse 0,1–0,4, floor 0,1 (prima 0,15–0,6: armpw 63% delle scelte) | prima taratura, dalla partita (a) |
| STAI | — | la sua difesa era a liste fisse (`turtle`), niente da riprendere |

**Partita (a)**: SGO contro SimpleAI (`j_sgo_vs_simpleai.txt`, Comet, 15 min, strada 3). **Nessun vincitore**; unità costruite **237 contro 74**; uccisioni / morti **58 / 59** (T53: 269/78, 44/92); danni 48189 fatti / 26965 subiti.
- Torri (tutte su gruppi di mex, mai base né choke): armllt ai frame 8464, 8643, 9391, 12480, 12589, 12853, 14922, 17469, 19001, 21202, 24031; **AA armcir** a 16078 e 22688. Costruttori: armcom ×5 (distanza 68–3391), armck ×8 (174–3111).
- Quota difesa / torri (comprese quelle dell'apertura) min 2/4/6/8/10/12/14: 0,00/0 · 0,05/1 · 0,07/3 · 0,10/6 · 0,08/8 · 0,05/11 · 0,12/13.
- Aria: `unseen` a 9031, spenta a 10864 (base rivista), **`seen` a 15986** (SimpleAI fa aerei) → prima AA 16078.
- Scelte del lab (scelte / unità / metallo): armpw **41%** / 64% / 39%, armham 22/13/20, armwar 19/6/18, armrock 17/15/21 (T53: armpw 55% delle scelte). Con la curva `returns` iniziale (0,15–0,6): armpw 63% delle scelte, 86% delle unità.
- Apertura: lab 1807, **nessun `energyUp`**: il comandante resta su `energyUntilUp` fino a builder1 (2541) perché ora conta l'assistenza (T53 1855); nano 3677, fine 4066.
- Energia < 100: **13/60** (T53 6/60). Eccesso di metallo min 5 / 10 / 15: **0 / 17,3 / 42,7** (T53 0 / 25,8 / 70,8).

**Partita (b)**: 3 SGO FFA (`i_3sgo_ffa.txt`, Comet, 10 min). Nessun vincitore; team 2 (leg) eliminato (50 costruite, 50 morte), come in T53.

| | team 0 arm | team 1 cor | team 2 leg |
| --- | --- | --- | --- |
| lab / energyUp / builder1 / fine apertura | 1852 / – / 2583 / 10271 | 2106 / 2524 / 2711 / 7992 | 2016 / – / 2699 / 6117 |
| torri | armllt ×6 (10620–17411) | corllt ×2, corhllt ×3 | leglht ×4 (8725–9548), poi distrutte |
| quota difesa min 6 / 8 / 10 | 0,10 / 0,06 / 0,06 | 0,08 / 0,05 / 0,07 | 0,04 / 0,00 / – |
| aria | `unseen` 9036, `income` 15627 | `unseen` 9037 | `unseen` 9038 |
| scelte (scelte / unità) | armpw 63%/81%, armham 18, armrock 9, armwar 9 | corak **40%**/57%, corthud 33, corstorm 26 | leggob **57%**/71%, legcen, legkark, leglob 14 |
| energia < 100 (T53) | 6/40 (12) | 14/40 (13) | 5/40 (10) |
| eccesso di metallo min 5 / 10 | 0 / 0 | 0 / 0 | 0 / 0 |

Partite brevi: 7–15 scelte per team, quote poco stabili. In una prima FFA (curva `returns` vecchia) la prima AA fu **legrl** del team 2 al frame 9551, col fatto `unseen`.

**Partita (c), con aria nemica**: SGO (cor) contro **BARb con i lab di terra e mare tolti** (`disabledunits=corlab+corvp+corhp+corsy+corfhp+coramsub`: fa solo aerei), Comet, 15 min. Startscript `k_sgo_vs_barb_air.txt` (nella scratchpad, non nel repo). Nessun vincitore; 199 contro 119 costruite; uccisioni/morti 11/39.
- Aria: `unseen` 9005, **`seen` 13620**; **prima AA cormadsam a 17040**. Torri: corhllt ×6, cormadsam ×1. Quota difesa 0,00–0,14.
- Con `AIR_SEEN_LEAST` 0,5 (prima prova, stessa partita): aerei visti a ~20000 e **nessuna AA in 15 minuti**: a terra c'era sempre un punto scoperto con minaccia 1 contro 0,5 dell'aria.
- Il lab risponde agli aerei: corcrash (AA) 57% delle scelte. Eccesso di metallo 0 / 52,1 / 78,5; energia < 100 31/60.

**Tempi**: `TacticTM` **0,282 ms** in media, 1,2 al massimo (a; T53 0,198); 0,237 (b); 0,282 (c). Una scelta di `CompositionTM` 0,058 ms in media, 0,083 al massimo (a); fino a 0,21 (b). `Init` di SGO **2,06 s** (a; T53 2,0): `ArmyGM` 14,8 ms, `LotsGM` 0,7 ms. 0 errori di SGO nelle partite.

**Problemi**
- **La quota della difesa non arriva a 0,20** (0,05–0,14): una torre per punto e per strato, e i punti sono pochi (solo gruppi di mex; base e choke mai scelti su Comet: choke 0, base con `position` 0). Con metallo in eccesso dal minuto 10 le torri non lo spendono.
- **`unseen` scatta in tutte le partite al minuto 5** (nessuno scout vede la base nemica prima): il minimo d'aria è acceso quasi sempre da lì. Con 0,5 non porta AA se a terra resta un punto scoperto.
- **`energyUp`** con l'assistenza del comandante spesso non arriva prima di builder1; energia < 100 più frequente di T53 nella partita (a) (13/60 contro 6/60), meno in FFA.
- **armpw/leggob ancora alti nelle unità** (lotti da 5): sotto il 45% delle scelte in (a), ma il 64% delle unità.
- **Mai torri sui choke** su Comet: `ControlAM` non ne dà con valore > 0 nel nostro territorio.

**Domande**
- `AIR_SEEN_LEAST` 1 (minimo d'aria pari a un raider quando si vedono aerei) va bene, o l'aria deve contare la minaccia aerea vista (`EnemyAM`) invece di un minimo?
- `AIR_UNSEEN` 9000 frame: alzarlo, o togliere il fatto `unseen` finché non ci sono scout che guardano le basi?
- Quota difesa 20% irraggiungibile con «1 torre per punto»: va bene così (la quota è un tetto), o la difesa deve spendere fino alla quota (più torri per punto, torri più grosse, punti in più)?
- Quote delle unità: contarle per scelta, per numero o per metallo?

### T53 (agente locale, 7 dicembre 2026) — verificato dal coordinatore (dps da `common/weapons.lua` perché i parametri di STAI non esistono più in BAR: accettato; scout per soglie assolute: accettato dall'utente; `energyUntilUp` con l'assistenza del comandante e rendimenti decrescenti: in T54)

**Fatto**: i punti 1–8, in cinque commit di codice: «SGO ArmyGM: …» (`army_gm.lua`, `army_lists.lua` → `army_exceptions.lua`, spec), «SGO LotsGM: …» (`lots_gm.lua`, `behaviours.lua`, `attack_b.lua`, spec), «SGO CompositionTM: …» (`composition_tm.lua` nuovo, `modules.lua`, `spec/support/sgo_team.lua`, spec nuovo), «SGO TacticTM: …» (`tactic_tm.lua`, `openings.lua`, spec), «SGO LabsTM: …» (`labs_tm.lua`, spec); questo è il commit «Handoff». Loader, `shard_runtime/`, STAI e `Shard/` non toccati. `STATS` acceso solo per le partite, spento in tutti i moduli; `FORCE_ROAD = {}`. Controlli: `lx test` **3547 ok**, 0 falliti, 1 pending (`def_invariants_spec`), anche con `--shuffle`; `.emmyrc.json` ripristinato; StyLua ok (16 file); `luacheck` 0 / 0 in 16 file; EmmyLua: 0 warning e 0 errori nei file toccati (solo hint; i 15 errori del repo sono altrove); `run_engine_tests.sh` `RESULT: ok`.

**Cosa c'è**
- **`ArmyGM`, dps**: `dpsOf` usa l'helper di BAR `common/weapons.lua` (`GetDamagePerSecond`: ciclo di fuoco con salve, `salvoDelay`, beam e sweepfire; paralizzatori a 0), caricato con `VFS.Include` (`require` negli spec cerca sotto `luarules/gadgets/ai/`). **I parametri di STAI `statsdamage`, `statsprojectiles`, `script_burst`, `script_reload` non esistono più in BAR**: nessuna unità li ha, quindi la formula di STAI non si applica; gli spec provano il ciclo di fuoco (salva 4 × 0,5 s, beam 0,5 s, reload 0,11) al posto di «con e senza i parametri». **Valori per metallo**: `UNIT.DPS_METAL[G/A/S/W]` e `UNIT.hpMetal` (metallo 0 → 0); `maxRange`, `speed`, vista c'erano già. Tolti `roles()`, `roleOf`, `UNIT.role`.
- **`army_lists.lua` → `army_exceptions.lua`**: le liste di ruoli (`ArmyLists`) non avevano più lettori e sono tolte; resta solo `ArmyExceptions` (lo usa `ArmyGM`).
- **`LotsGM` per scopo** (`PURPOSES = builder, rez, scout, army`): immobile → nessuno; categoria `con` → builder, `rez` → rez; categorie che non fanno esercito (`object`, `commander`, `decoy`, `drone`, `con`, `rez`, `engineer`, `spy`, `transport`, `crawler`, `carrier`) → nessuno; velocità ≥ 120, vista ≥ 550 e dps ≤ 50 sullo strato migliore → scout; dps > 0 → army (antiaerea compresa). `Candidates(lab, scopo)` per costo. **Il dps per metallo non distingue gli scout** (armflea 1,9, il più alto di armlab): soglia sul dps assoluto. corlab e leglab non hanno scout.
- **`CompositionTM`** (team): `Choose(rec, scopo)` → unità e numero. Pesi degli strati dal metallo nemico mobile visto (`EnemyAM.LIST`, i puntini radar a `UnknownMetal`; solo terra se non si è visto nulla); torri = statici `turret` con gittata a terra, gittata media pesata dal metallo; bersagli = centri dei blob G/S/STATIC di `BlobsAM`, se non ce ne sono le partenze nemiche, più i punti contesi di `ControlAM`; raggiungibilità con `MapGM:Reachable` dal lab, in cache per scelta. Ingressi relativi (`dps`, `hp`, `speed`, `sight`) sulla migliore delle candidate; **0 a tutte se la migliore è 0**. Poi estrazione fra le prime `TOP` = 3 con probabilità score^`DRAW_POWER` (1). Lotto = `floor(LOT_METAL / costo + 0,5)` fra 1 e 5 (armflea/armpw 5, armrock 3, armham/armjeth 2, armwar 1); costruttori e rez 1.
- **Nessuna candidata**: una riga `none hits` (qualcuna arriva ma nessuna colpisce il nemico visto) o `none reaches` (nessuna arriva), una volta per cambio; il lab non chiede nulla per quello scopo.
- **`LabsTM`**: tolti `BATCH_SIZE`, `PICK_RICH`, `pick`; `Accept` chiede la scelta a `CompositionTM` (veto se nessuna) e la tiene per l'`ask`; `IdleDrain()` = energia al secondo che chiederebbero i lab fermi (unità della testa o costruttore più economico, `energyCost × buildSpeed / buildTime`).
- **`TacticTM`**: `batch:army` al posto di light/medium/heavy/antiair; tolto l'ingresso `enemyAir` (l'antiaerea ora esce da `CompositionTM`). `openings.lua`: `LAB_QUEUE` `army` 3 e 5. `AttackB`, `behaviours.lua`, `labs_tm.lua`, `tactic_tm.lua` leggono gli scopi.
- **`energyUntilUp`**: finisce con income / (pull + `IdleDrain`) ≥ `ENERGY_UP` (1) **e** magazzino d'energia ≥ `ENERGY_UP_LEVEL` (0,2).

**Dps di 10 unità T1** (sonda in partita, poi tolta; per strato, prima = formula vecchia, dopo = `common/weapons.lua`)

| unità | metallo | dps G prima → dopo | dps A | dps G / metallo |
| --- | --- | --- | --- | --- |
| armpw | 54 | 90 → 90 | – | 1,67 |
| armflea | 21 | 40 → 40 | – | 1,90 |
| armrock | 120 | 41,3 → 41,3 | – | 0,34 |
| armham | 130 | 60 → 60 | – | 0,46 |
| armwar | 270 | 183,3 → 183,3 | – | 0,68 |
| armjeth | 125 | – | 55 → 55 | 0 (A 0,44) |
| corak | 43 | 74 → 74 | – | 1,72 |
| corthud | 140 | 60 → 60 | – | 0,43 |
| legcen | 140 | 107,1 → 107,1 | – | 0,77 |
| corgator | – | 93,8 → 93,7 | – | – |

Per le T1 i due conti coincidono salvo l'arrotondamento ai frame (corgator); la differenza c'è sulle armi con salve lunghe, beam e sweepfire (T2 e torri). Armi spark/cluster/split (le conta il widget di BAR) non contate: le hanno solo torri e T2. hp/metallo: armpw 6,85, armflea 2,86, armham 7,69, armwar 5,89.

**Valori di partenza**

| considerazione | curva e numeri | da dove |
| --- | --- | --- |
| army `dps` (dps per metallo sugli strati pesati, relativo alla migliore) | lineare 0–1, **senza floor** (veto: chi non colpisce il nemico visto non è esercito) | prima taratura; peso degli strati dal compito |
| army `hp` (hp/metallo relativo) | lineare 0–1, floor 0,3 | prima taratura |
| army `outrange` (gittata / gittata media delle torri; 2 senza torri) | lineare 0,8–1,1, floor 0,5 | prima taratura |
| army `speed` (relativa) | lineare 0–1, floor 0,6 | prima taratura |
| army `cost` (secondi di income di metallo, income almeno 1) | inverse 5–11, floor 0,2 | BARb `factory.json`, fasce 2/25/35/50/100 di armlab: armrock/armham pieni da 25 di income (~5 s), armwar fra 25 e 35 (~11 s) |
| `reach` (parte dei bersagli raggiunti) | lineare 0–0,5 (veto a 0, piena da metà) | veto dal compito; 0,5 prima taratura |
| scout `speed` / `sight` / `cost` / `reach` | lineare floor 0,3 / lineare floor 0,5 / inverse 2–6 floor 0,3 / come army | prima taratura |
| soglie scout | velocità ≥ 120, vista ≥ 550, dps ≤ 50 | prima taratura sulle T1 (armflea 132/600/40, armfav 168/635/35; armpw 87, corak 520) |
| estrazione | `TOP` 3, `DRAW_POWER` 1 | prima taratura (con 2 armpw 84%) |
| lotto | `LOT_METAL` 300, 1–5 | compito |
| `batch:army` | `armyShare` inverse 0,3–0,7 floor 0,2; `metalIncome` lineare 0–20 floor 0,5 | `armyShare` da `batch:medium` di T51/T52; income prima taratura |
| `energyUntilUp` | `ENERGY_UP` 1, `ENERGY_UP_LEVEL` 0,2 | compito (decisione dell'utente) |
| STAI | — | nessun valore: i parametri della sua formula del dps non esistono più |

**Partita (a)**: SGO contro SimpleAI, Comet, 15 minuti, strada 3 (a caso). **Nessun vincitore**; unità costruite **269 contro 78** (T52: 244 contro 103), vive alla fine 177 contro 20; uccisioni / morti **44 / 92** (T52: 23 / 91).
- Scelte del lab (unità): armpw 55%, armjeth 34%, armham 4%, armflea 3%, armrock 2%, armwar 1%.
- Costo medio dell'unità per finestra 0–3 / 3–6 / 6–10 / 10–15 min: **76 / 46 / 66 / 100** metallo.
- **Antiaerea**: aerei visti dal frame 18705 al 23942: tutte le 25 scelte in quel tratto armjeth ×2 (`enemy=G:0.00,A:1.00`), poi di nuovo armpw.
- Costruttori/combattenti del lab, min 3/5/10/15: 1/4, 3/16, 6/33, 7/39.
- Apertura: lab 1822, **energyUp 1855**, nano 3631, fine 4380. Mex 58+6, radar 4, nano 7, magazzini M 1.
- Campioni d'energia < 100: **6/60** (T52 11/60). Eccesso di metallo min 5 / 10 / 15: **0 / 25,8 / 70,8** (T52 0 / 0 / 36,6).

**Partita (b)**: 3 SGO in FFA, Comet, 10 minuti, strade 1/2/3 forzate. Nessun vincitore; il team 2 (leg) eliminato verso il minuto 8.

| | team 0 arm, strada 1 | team 1 cor, strada 2 | team 2 leg, strada 3 |
| --- | --- | --- | --- |
| lab / energyUp / nano / fine apertura | 1852 / 1899 / 4935 / 5467 | 2106 / 2251 / 6371 / 6661 | 2016 / 2057 / 3542 / 3813 |
| unità scelte | armpw 72%, armflea 14%, armrock 13% | corak 85%, corstorm 9%, corthud 6% | leggob 52%, leglob 31%, legcen 17% |
| costo medio 0–3 / 3–6 / 6–10 min | 54 / 55 / 60 | 43 / 43 / 66 | 30 / 54 / 104 |
| campioni d'energia < 100 (T52) | 12/40 (10) | 13/40 (10) | 10/40 (12) |
| eccesso di metallo min 5 / 10 (T52) | 0 / 0 (0 / 15,4) | 0 / 0 (0 / 0) | 0 / 0 (0 / 5,0) |

**Partita (c)**: **Shore_to_Shore_V3**, SGO contro SimpleAI, 10 minuti: due coste separate da mare profondo (tidal 20), unica installata dove bot e veicoli non arrivano al nemico. Con il codice finale armlab: `army` **`none hits`** al frame 1905 (arriva solo armjeth, anfibio, che non colpisce la terra), `scout` **`none reaches`** al 3905; il lab fa i 2 costruttori e poi resta fermo (`nothing to ask`). Nessun vincitore; 53 unità contro 39; metallo nel magazzino 4934 al minuto 10, eccesso 0 al min 5 e 26,7 al min 10; energia < 100 3/40; energyUp 3246. Una prima prova con dps floor 0,1 dava 100% armjeth (42, contro la terra): da lì il dps senza floor e il «none hits». **Serve la scelta del tipo di lab** (compito futuro).

**Righe di esempio**
```
[SGO composition] team=0 lab=14835 name=armlab frame=18705 purpose=army chose=armjeth x2 metal=125 top=armjeth:0.65,armham:0.00,armpw:0.00 why=dps:1.00>1.00,hp:0.66>0.76,outrange:2.00>1.00,speed:0.65>0.86,cost:2.37>1.00,reach:1.00>1.00 enemy=G:0.00,A:1.00,S:0.00 towers=0 ms=0.058
[SGO composition] team=0 lab=14835 name=armlab frame=24145 purpose=army chose=armham x2 metal=130 top=armpw:0.92,armwar:0.27,armham:0.22 why=dps:0.28>0.28,hp:1.00>1.00,outrange:2.00>1.00,speed:0.53>0.81,cost:1.29>1.00,reach:1.00>1.00 enemy=G:1.00,A:0.00,S:0.00 towers=0 ms=0.048
[SGO composition] team=2 lab=10571 name=leglab frame=11760 purpose=army chose=legcen x2 metal=140 top=leggob:0.76,legcen:0.53,leglob:0.46 why=dps:0.86>0.86,hp:0.65>0.76,outrange:2.00>1.00,speed:1.00>1.00,cost:6.45>0.81,reach:1.00>1.00 enemy=G:1.00,A:0.00,S:0.00 towers=0 ms=0.060
[SGO composition] team=0 lab=14835 name=armlab frame=5554 purpose=scout chose=armflea x5 metal=21 top=armflea:0.79 why=speed:1.00>1.00,sight:1.00>1.00,cost:3.19>0.79,reach:1.00>1.00 enemy=G:1.00,A:0.00,S:0.00 towers=0 ms=0.025
[SGO composition] team=0 lab=14835 name=armlab frame=1905 purpose=army none hits targets=1 enemy=G:1.00,A:0.00,S:0.00
[SGO composition] team=0 lab=14835 name=armlab frame=3905 purpose=scout none reaches targets=1 enemy=G:1.00,A:0.00,S:0.00
[SGO opening] team=0 road=3 frame=1855 event=energyUp over=false commander=startMex+startEnergy+lab+energyUntilUp+assistLab builder1=- builder2=- builder3=- lab=never/2
```

**Tempi**: una scelta di `CompositionTM` **0,053–0,066 ms** in media, 0,110 al massimo (dalle righe; non ha `Update` proprio, gira dentro `LabsTM`). `TacticTM` **0,198 ms** in media, 0,6 al massimo (a; T52 0,208); 0,124 (b); 0,184 (c). `Init` di SGO **2,0 s** (a; T52 2,08): `ArmyGM` 12,8 ms, `LotsGM` 0,6 ms. 0 errori di SGO nelle tre partite.

**Problemi**
- **Concentrazione sul raider più economico**: armpw 55–72%, corak 85%, leggob 52%. Il dps per metallo relativo li porta in cima e `DRAW_POWER` 1 lascia alle altre solo 1/4–1/3 delle estrazioni.
- **`energyUp` ancora 30–145 frame dopo il lab**, ma secondo la regola: al frame 1899 (team 0) income 70 E/s, il lab chiede circa 46, magazzino 1092/1100. Lo stallo arriva dopo, quando il comandante assiste il lab. In (c) 3246.
- **Team 2 (leg) eliminato** nella FFA verso il minuto 8 (leggob, dps 26,7, è il più debole dei raider).
- **Mappe d'acqua**: armlab da solo non fa esercito; serve la scelta del tipo di lab.
- **Eccesso di metallo al minuto 15** più alto di T52 (70,8 contro 36,6): con più unità economiche l'income cresce (58 mex) e un solo lab non lo spende; è la questione T2 / secondo lab.

**Domande**
- `energyUntilUp`: contare anche l'assistenza del comandante (`buildSpeed` del comandante sul lab) nel consumo?
- Concentrazione: va bene così (il raider economico è davvero il migliore in T1), o alzare il floor di `hp`/`cost`, oppure abbassare `TOP`/usare `DRAW_POWER` < 1 per più varietà?
- Criterio degli scout (velocità, vista e dps assoluti): accettato, o lo si vuole per metallo?

### T52 (agente locale, 7 dicembre 2026) — verificato dal coordinatore (convertitore della strada 1 con l'energia in overflow: accettato salvo diversa indicazione dell'utente; `energyUntilUp` da correggere in T53; eccesso di metallo al minuto 15 → T2, compito futuro)

**Fatto**: i punti 1–8, in cinque commit di codice: «SGO EconomyTM: …» (`economy_tm.lua`, spec), «SGO BuildingsTM: …» (`buildings_tm.lua`), «SGO TacticTM: …» (`tactic_tm.lua`, `openings.lua` nuovo, `faction_lists.lua`, `spec/support/sgo_team.lua`, spec), «SGO LabsTM: …» (`labs_tm.lua`, `labs_b.lua`, spec), «SGO BuildersTM: …» (`builders_tm.lua`, `builders_b.lua`, spec); questo è il commit «Handoff». Loader, `shard_runtime/`, STAI e `Shard/` non toccati. `STATS` acceso solo per le partite, spento nei cinque moduli; `FORCE_ROAD = {}`. Controlli: `lx test` **3529 ok**, 0 falliti, 1 pending (`def_invariants_spec`), anche con `--shuffle`; spec di SGO 668; `.emmyrc.json` ripristinato; StyLua ok; `luacheck` 0 / 0 in 14 file; EmmyLua: 0 warning e 0 errori nei file toccati (solo hint; i 15 errori del repo sono altrove); `run_engine_tests.sh` `RESULT: ok`.

**Cosa c'è**
- **`any` / `all`** (`TacticTM:Consider`, ricorsiva): `any` = massimo delle curve, `all` = prodotto, entrambe col loro `floor`; la riga `why` riporta l'ingresso che decide (il più alto di `any`, il più basso di `all`).
- **Aperture** (`openings.lua`, dati; logica in `TacticTM`): `START` comune (comandante: `startMex` → `startEnergy` → `lab` → `energyUntilUp` → `assistLab`), `ROADS[1..3]` come passi `{on = evento, who = esecutore, JOBS = {…}}` o `{who = "lab", wait = never|poor|always}`; un esecutore fa il primo lavoro voluto e fattibile del suo ultimo passo scattato, senza lavori l'utility. Eventi: `start`, `lab`, `energyUp`, `builder1..3`, `nano`, `llt`. Fine: nano **e** LLT di base finite (o lab dell'apertura perso). `LAB_QUEUE` 1 costruttore, 3 leggere, 1, 5, 1. `ROAD_WEIGHTS = {1,1,1}`, `FORCE_ROAD` vuoto. La modalità `starter` di `BuildersTM` è tolta.
- **`WAIT` del lab** (`LabsTM:hold`): `TacticTM:LabWait` dà lo stato voluto; si guarda la testa con `GetFactoryCommands(id, 1)`; si manda `WAIT` solo se la testa non è nello stato voluto e nessun `WAIT` è in volo (`WAIT_GRACE` 90 frame, poi si considera perso).
- **Costruttori per lab**: ingresso `labBuilders` = costruttori del tipo del lab (vivi, nel lab, in coda) − clamp(combattenti dello stesso tipo / K, 1, 7); tipo = `mtype` + livello del costruttore più economico del lab. Tolti `BUILDERS_MOST`, `COMBAT_MOST`, `START_BUILDERS`, curve 4..20.
- **Quale energia** (`EconomyTM:EnergyKind`): solare fino a vento medio 7,5; sopra, 2 solari e poi vento; sopra 12 vento subito. Tidal prima di tutto se `Game.tidal` ≥ 15 e il costruttore lo sa fare (in pratica solo il comandante: i bot non hanno il tidal).

**Valori di partenza** (STAI = `git show 3ad8f3fb^:luarules/gadgets/ai/STAI/taskshst.lua`, `labsbst.lua`)

| opzione (peso) | considerazione → curva | da STAI |
| --- | --- | --- |
| `energy` (1; in corso 1, 2 se corta) | `any`{ livello inverse 0,4–0,6; flusso income/spesa inverse 0,95–1,1; income inverse 30–40; `energyAhead` inverse 0,9–1,1 } | `_solar_`/`_wind_`/`_tide_`: `E.full < 0.5 or E.income < E.usage or E.income < 30` (solare 40); `energyAhead` non è di STAI |
| | income inverse 2500–3000 | `E.income < 3000` |
| | trend inverse −0,2–0,2 floor 0,7; metallo lin 0,1–0,6 floor 0,5 | di T51, restano |
| `storage` (0,7; 1) | livello lin 0,85–0,95; income soft 350–450; `storagesLeft` lin 0–1 | `_estor_`: `E.full > 0.9 and E.income > 400`; massimo `1 + floor((windMax − windMin) × 0,1)` (regola dell'utente) |
| `mstorage` (0,6; 1) | metallo lin 0,7–0,8; income metallo soft 15–25; magazzini inverse 0–1 | `_mstor_` senza energia: `M.full > 0.75 and M.income > 20`, 1 |
| `converter` (0,6; 1) | flusso lin 1,15–1,35; livello lin 0,85–0,95; income soft 500–700; `converted` inverse 0,7–0,8 | `_convs_`: `E.income > E.usage × 1.25 and E.full > 0.9 and E.income > 600`; veto 80% dell'utente |
| `buildpower` (0,9; 2) | income metallo soft 8–12; `any`{ `all`{ E lin 0,25–0,35, M lin 0,25–0,35, income E soft 90–110 }, `all`{ nano inverse 0–1, income E soft 50–70 } }; nano inverse 0–16 floor 0,3 | `_nano_`: `(E.full > 0.3 and M.full > 0.3 and M.income > 10 and E.income > 100) or (nessuna nano and M.income > 10 and E.income > 60)` |
| `radar` (0,5; 1) | `radarGaps` lin 0–3; livello E lin 0,4–0,6 | `_radar_`: `E.full > 0.5`; vicino ai mex / lontano dagli altri radar → i «buchi» |
| `batch:builder` (1) | `labBuilders` inverse −1–0; spot lin 0–6 floor **0,7** | `techs` + `countCheck` (min 1, mtype 5) e regola dell'utente (K_T1 5, K_T2 7, 1–7) |
| `batch:light`/`medium`/`heavy`/`antiair` | quota esercito e income di metallo (o aerei) di T51; tolte le curve su costruttori e combattenti | — (composizione dei lotti non toccata) |
| `batch:scout` | scout inverse 0–3; celle non viste lin floor 0,2 | tolta la curva su `START_BUILDERS` |
| `mex`, `defence`, `army:*` | invariati (T51) | — |

**Scelte fatte (da verificare)**
- **`energyAhead`** = income d'energia / (income di metallo × energia per metallo di ciò che è stato finito negli ultimi `ARMY_MINUTES`; 10 senza dati). Sotto 1 l'energia non regge il metallo che arriva. Usato dentro la `any` dell'energia.
- **Copertura radar**: niente `Spring.IsPosInRadar` (dice cosa *vede* l'ally team, compresi radar alleati, e costa una chiamata per punto); griglia propria: i radar nostri (costruiti o in corso, `radarDistance` ≥ 1000) e i mex e i punti nostri/contesi fuori dal loro raggio. Costo: dentro i 0,14–0,21 ms per turno di `TacticTM`.
- **Floor degli spot di `batch:builder` alzato a 0,7** (da 0,5): con 0 costruttori un lab sceglieva `light` (0,6) invece del costruttore.
- **LLT di base**: nella strada 1 la fa il comandante dopo la nano; nelle strade 2 e 3 il 1° costruttore (`llt`, poi `eco`). La LLT messa da `frontTower` non conta come LLT di base.
- **Fronte** (`TacticTM:FrontPoint`): il punto di `ControlAM` conteso, o non nemico con `Position` ≥ `FRONT_POSITION` 0,7, più vicino al comandante; mex entro `FRONT_REACH` 700, torri e radar in celle `outpost` vicino al punto. `FRONT_MEX` 2, `FRONT_TOWERS` 2, `FRONT_RADARS` 1.
- **`START_MEX` 3** (i primi 2 entro 25 s di cammino, il 3° entro 12 s: `MEX_WALK × UNIT.speed`), `START_ENERGY` 2, `ENERGY_UP` 1 (flusso ≥ 1 dopo il lab), `LAB_OFF_METAL` 0,2, `OVERFLOW` 0,9.
- Il **convertitore della strada 1** scatta con il magazzino d'**energia** sopra `OVERFLOW` (vedi domande).

**Partita (b)**: 3 SGO in FFA, Comet, 10 minuti, strade forzate. Nessun vincitore; 0 errori di SGO; relay 617 messaggi, 1677 ordini, 2 rifiutati.

| | team 0 arm, strada 1 | team 1 cor, strada 2 | team 2 leg, strada 3 |
| --- | --- | --- | --- |
| fine apertura | frame 5481 (3:03) | 6915 (3:50) | 4097 (2:17) |
| prima nano finita | 4940 (2:45) | 6341 (3:31) | 3541 (1:58) |
| costruttori/combattenti del lab, min 2/3/5/7/10 | 2/3, 2/5, 3/18, 5/14, 6/27 | 2/3, 3/8, 4/23, 6/33, 7/53 | 1/1, 2/8, 5/28, 6/9, 3/15 |
| campioni d'energia < 100 (T51: 13–19/40) | **10/40** | **10/40** | **12/40** |
| minuti dei campioni < 100 | 1,8; 4–4,8; 8–9,5 | 2; 4,8–5,2; 7,2–8; 9,5–10 | 1,8; 4,5–5,5; 6,5–6,8; 8,5–9,8 |
| eccesso di metallo, min 5 / 10 | 0 / 15,4 | 0 / 0 | 0 / 5,0 |
| mex fatti+in corso, min 10 | 19+2 | 25+5 | 12+1 |
| convertitori / magazzini E / magazzini M / radar, min 10 | 1 / 0 / 1 / 0 | 0 / 0 / 1 / 0+1 | 0 / 0 / 0+1 / 0 |
| `WAIT` mandati (un on e un off) | 2 | 2 | 2 |

**Partita (a)**: SGO contro SimpleAI, Comet, 15 minuti, strada a caso: **strada 2**. **Nessun vincitore**; unità **244 contro 103** (T51: 260 contro 93); danni 32 729 / 37 037 contro 36 395 / 32 948; relay 480 messaggi, 1115 ordini, 1 rifiutato. Apertura: lab 1822, 1° costruttore 2279, 2° 3616, 3° 5747, nano 7157 (3:59), **fine 7936 (4:25)**.

| minuto | 3 | 5 | 7 | 10 | 15 |
| --- | --- | --- | --- | --- | --- |
| costruttori/combattenti del lab | 3/8 | 3/15 | 3/12 | 5/25 | 7/59 |
| eccesso di metallo | 0 | 0 | 0 | 0 | **36,6** |
| mex fatti+in corso | 3+1 | 7+4 | 12+4 | 16+4 | 46+6 |
| nano / LLT / convertitori / magazzini M / radar | 0/0/0/0/0 | 1/1/1/0/0 | 1/1/1/0/0 | 3/1/1/1/0 | 5/1/1/1/1 |

- Campioni d'energia sotto 100: **11/60** (come T51), ai minuti 5,2–6; 8,2–9; 9,8; 10,5; 14,5.
- Eccesso di metallo: 0 in tutti i minuti tranne il 9 (2,4) e il **15 (36,6**: income 98 per 46 mex, un solo lab con 7 costruttori al massimo). T51: 24–66 dal minuto 11.
- Esercito: 17 attacchi, 0 difese, 6 hold, 2 ritirate; uccisioni / morti 23 / 91.

**Righe di esempio** (b):
```
[SGO opening] team=0 road=1 frame=4132 event=builder2 over=false commander=energyShort+assistNano+assistLab builder1=expand builder2=nano+assistNano builder3=- lab=poor/4
[SGO opening] team=1 road=2 frame=5606 event=builder3 over=false commander=frontMex+frontTower+frontRadar builder1=nano+assistNano builder2=nano+assistNano builder3=nano+assistNano lab=poor/5
[SGO opening] team=2 road=3 frame=2479 event=builder1 over=false commander=energyShort+assistNano builder1=nano+assistNano builder2=- builder3=- lab=always/2
[SGO opening] team=2 road=3 frame=4097 event=llt over=true commander=- builder1=- builder2=- builder3=- lab=-
[SGO tactic] team=1 frame=11299 who=builders chose=buildpower top=buildpower:0.86,mex:0.80,energy:0.53 why=metalIncome:29.92>1.00,energyLevel:0.71>1.00,nanos:1.00>0.96
[SGO tactic] team=1 frame=12157 who=builders chose=energy top=energy:0.95,buildpower:0.78,mex:0.75 why=energyFlow:0.88>1.00,energyIncome:247.92>1.00,energyTrend:-0.21>1.00,metalLevel:0.55>0.95
```

**Tempi**: `TacticTM` **0,136 ms** in media per turno, 0,7 al massimo (b); **0,208**, 0,5 al massimo (a; T51 0,188). `Init` di SGO **2,05 s** (b) e 2,08 s (a) (T51 2,04).

**Problemi**
- **Stallo d'energia**: meno campioni nella FFA (10–12/40 contro 13–19), uguale contro SimpleAI (11/60). Nei minuti 7–10 c'è ancora, ma più corto; i nuovi buchi sono ai minuti 4–5, quando escono i lotti da 5 e la nano.
- **`energyUp` scatta 7–30 frame dopo il lab**: `energyUntilUp` in pratica non fa nulla (il flusso è sopra 1 appena il comandante smette di costruire).
- **Fronte poco usato**: nella FFA il comandante ha preso `frontMex` (team 1 a 4075 e 6750, team 2 a 3885) ma mai `frontTower` né `frontRadar`; radar quasi assenti anche dall'utility (`energyLevel` spesso < 0,5).
- **Magazzini d'energia mai costruiti** (income < 400 col magazzino > 0,9 non capita in 10–15 minuti).
- I log delle partite in `/tmp` sono andati persi con un riavvio dopo l'estrazione: i numeri sopra sono quelli estratti prima.

**Domande**
- Strada 1, «in **overflow di metallo** un solo convertitore»: il convertitore trasforma energia in metallo, quindi l'ho fatto scattare con l'**energia** che trabocca (> 0,9). Era questo, o con il metallo che trabocca si voleva un'altra cosa (per esempio niente convertitore)?
- **Eccesso al minuto 15** con un solo lab a 7 costruttori: serve un secondo lab (compito a parte) o alzare `BUILDERS_MAX`?
- `energyUntilUp`: lasciarlo, o legarlo a un numero di edifici d'energia dopo il lab?
- Torri e radar al fronte: dare loro priorità prima dei mex al fronte, o un tetto di tempo/di mex?

### T51 (agente locale, 5 dicembre 2026) — verificato dal coordinatore (`army:hold` fermo sul posto, `START_BUILDERS = 3` e `EconomyTM:Needs()` senza lettori: accettati; i tetti `BUILDERS_MOST` 20 e `COMBAT_MOST` 60 e le curve sui costruttori 4..20 sono da togliere in T52)

**Fatto**: i punti 1-8, in quattro commit di codice: «SGO TacticTM: …» (`tactic_tm.lua` e `tactic_tm_spec.lua` nuovi, `ai.lua` con `TacticTM` in `MScheduler` dopo `EconomyTM`, `modules.lua`, `spec/support/sgo_team.lua`, lista dello scheduler in `map_gm_spec.lua`), «SGO BuildersTM: …» (`builders_tm.lua`, commento in `builders_b.lua`, `builders_tm_spec.lua`), «SGO LabsTM: …» (`labs_tm.lua`, `labs_tm_spec.lua`), «SGO AttackTM: …» (`attack_tm.lua`, `attack_tm_spec.lua`); questo è il commit «Handoff». Loader, `shard_runtime/`, STAI e `Shard/` non toccati. `STATS` acceso solo per le partite, ora spento nei cinque moduli. Controlli: `lx test` **3503 ok**, 0 falliti, 1 pending (quello di sempre, `def_invariants_spec`), anche con `--shuffle`, `.emmyrc.json` ripristinato; StyLua ok; `luacheck` 0 warning / 0 errori in 31 file; EmmyLua: nei file toccati solo hint («implicit self», `redefined-local`); `run_engine_tests.sh` `RESULT: ok`.

**`TacticTM`** (`tactic_tm.lua`, ambito `team`, tutto in cima e `TEMPORARY`). Curve: `linear` (0 a `from`, 1 a `to`), `inverse` (il contrario), `soft` (smoothstep fra `from` e `to`), `logistic` (`mid`, `slope`); un `floor` > 0 toglie il veto. Punteggio = prodotto × peso del profilo `generalist`. Gli ingressi si calcolano una volta per frame; `armyForce`, `attackRatio`, `defendRatio` sono del gruppo che chiede (dati da `AttackTM:Force` e `BestRatio`). `COMMIT = 0.3`, `ARMY_MINUTES = 3`, `ARMY_SHARE = 0.5` (quota senza unità finite), `START_BUILDERS = 3`.

| opzione (peso) | considerazione → curva | perché |
| --- | --- | --- |
| `mex` (0,8) | spot liberi linear 0..2; energia lin 0,1..0,3 floor 0,4; metallo in magazzino inverse 0,5..1 floor 0,3 | finché ci sono spot; meno con l'energia vuota (servirebbe a poco) e col magazzino pieno (il metallo traboccava) |
| `energy` (1; in corso 1, 2 se corta) | energia inverse 0,3..0,9 floor 0,3; flusso (income/spesa) inverse 0,9..1,4 floor 0,2; trend inverse −0,2..0,2 floor 0,7; metallo lin 0,1..0,6 floor 0,5 | magazzino basso, spesa sopra l'income, trend in calo; più energia quando il metallo galleggia |
| `storage` (0,7; 1) | income d'energia soft 200..300; magazzini inverse 0..1; energia lin 0,5..0,9 floor 0,3 | regola dell'utente (magazzino a 250), uno solo, quando l'energia trabocca |
| `buildpower` (0,9; 2) | metallo lin 0,05..0,3; `MetalRatio` lin 1..1,5; energia lin 0,2..0,5; nano inverse 0..16 floor 0,3 | metallo che avanza e prodotto > speso, con energia per spenderlo |
| `defence` (0,6; 1) | minaccia sulla base lin 50..300; difese inverse 0..8; metallo lin 0..0,2 floor 0,3 | solo con minaccia sui nostri punti |
| `batch:builder` (1) | costruttori inverse 4..20; quota esercito lin 0,3..0,7 floor 0,4; spot lin 0..6 floor 0,5; metallo lin 0,3..0,9 floor 0,5 | pochi costruttori, esercito sopra la quota, spot e metallo da spendere |
| `batch:light` (1) / `medium` (1) / `heavy` (0,8) | costruttori lin `START_BUILDERS`−1..+4; quota inverse 0,3..0,7 floor 0,2; combattenti inverse 0..60; income di metallo: light inverse 10..40 floor 0,4, medium lin 5..30 floor 0,3, heavy lin 20..60 | prima i 3 costruttori; esercito sotto la quota; tipi più cari con più income |
| `batch:antiair` (1) | costruttori, quota come sopra; aerei nemici (blob `A`) lin 0..600 | solo con aerei visti |
| `batch:scout` (1) | costruttori lin `START_BUILDERS`−1..`START_BUILDERS`; scout inverse 0..3; celle non viste lin 0..0,3 floor 0,2 | pochi scout, dopo i costruttori |
| `army:attack` (1) | forza del gruppo logistic mid 600 slope 0,012; miglior rapporto minaccia/forza inverse 0,2..0,7; minaccia sulla base inverse 100..400 floor 0,2 | ex `MIN_FORCE` 600 e `ATTACK_RATIO` 0,7; meno se la base è minacciata |
| `army:defend` (1,2) | minaccia sulla base soft 150..250; rapporto della difesa inverse 0,5..1,5 | ex `DEFEND_THREAT` 150 e `RETREAT_RATIO` 1,5; peso più alto: la difesa vince sull'attacco |
| `army:hold` (0,5) | forza inverse 400..1200 floor 0,2 | gruppo piccolo: resta fermo; sempre > 0, è il ripiego |

**Esecutori**. `TacticTM:Pick(chi, famiglia, esecutore, gruppo)` scorre gli intenti della famiglia in ordine e chiede `esecutore:Accept(intento, chi)`; tiene la scelta per `chi` finché `Keeps` (non vetata e non battuta di più del 30 %; un intento rifiutato all'ultima scelta non conta); `Release` la lascia. `BuildersTM` prende il primo intento di costruzione che può fare (lontano dalla base solo `mex`); `defence` mette una LLT in una cella mista vicino a `ThreatPosition()`, altrimenti vicino al centro della base. `LabsTM:nextBatch` chiede `batch:*`; `Accept` guarda i tipi del lab e i tetti `BUILDERS_MOST` 20 / `COMBAT_MOST` 60 (vivi + in coda). `AttackTM`: senza obiettivo chiede `army:*`; con obiettivo lo lascia se è finito o se `Keeps` dice no; un attacco finisce solo se non c'è più il blob **né un blob dello stesso tipo nella cella** (`BlobAt`).

**Scostamenti dal compito**
- **`army:hold` resta sul posto, senza ordini** (le unità che arrivano dopo ricevono FIGHT al gruppo). Prima versione: ritorno al punto di raccolta; nella partita oscillava fra attacco e hold, avanti e indietro. La ritirata vale anche in hold.
- **`START_BUILDERS = 3`** (richiesta dell'utente durante il compito, «parti con 3 costruttori»): i lotti da combattimento e gli scout sono a 0 fino a 3 costruttori. Sostituisce l'inizio di T50, non è un'apertura di T52.
- **`EconomyTM:Needs()` non è letto da TacticTM**: le stesse cose (energia, mex, buildpower) sono considerazioni sui dati di `EconomyTM` (`Now`, `Trend`, `MetalRatio`), per non avere due regole sulla stessa decisione. `Needs()` resta in `EconomyTM`, senza lettori.
- `pendingShort` dell'energia: provato 4, nessuna differenza sullo stallo; tornato a 2 come in T49.

**Partita (a)**: SGO contro SimpleAI, Comet, 15 minuti. **Nessun vincitore**; a fine partita unità **260 (SGO) contro 93** (T50: 32 contro 71); danni 43 733 contro 36 825. `[AI Loader]` 0 errori, relay 538 messaggi, 1094 ordini, **0 rifiutati**.

| minuto | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| quota esercito (3 min) | 0 | 0 | 0 | 0,12 | 0,30 | 0,45 | 0,50 | 0,28 | 0,27 | 0,37 | 0,46 | 0,53 | 0,40 | 0,46 | 0,47 |
| costruttori / combattenti | 2/0 | 4/0 | 4/5 | 4/10 | 4/13 | 4/13 | 6/11 | 6/19 | 6/25 | 6/29 | 12/24 | 14/32 | 15/42 | 17/49 | 19/59 |
| nano (fatte+in corso) | 0 | 0 | 0 | 0 | 0+1 | 0+2 | 0+2 | 2 | 3 | 3 | 3 | 3+1 | 8 | 8 | 8+1 |
| mex (fatti+in corso) | 2+0 | 2+1 | 2+3 | 8+5 | 14+4 | 20+2 | 21+2 | 19+5 | 17+3 | 21+6 | 29+10 | 36+11 | 44+14 | 51+16 | 56+16 |
| livello d'energia (campione) | 788 | 106 | 1497 | 1549 | 1582 | 1134 | 17 | 506 | 111 | 109 | 629 | 4356 | 160 | 233 | 2166 |

- **Eccesso di metallo**: minuto 5 **0,0** (income 32,6, spesa 13,1); minuto 10 **0,0** (45,0 / 40,3); in mezzo 20–33 al secondo (minuti 6–8), poi di nuovo 24–66 dal minuto 11 (tetti di 20 costruttori e 60 combattenti quasi raggiunti).
- **Stallo d'energia**: 11 campioni su 60 sotto 100 di livello, quasi tutti fra i minuti 7 e 10 e attorno al 13; income e spesa d'energia pari (178/178, 417/415): si costruisce energia ma la spesa sale con lei.
- Prima nano: minuto 5 (in corso), prima `buildpower` scelta a frame 7952 (T49: minuto 7, T50: 0–1 nano); 8 nano al minuto 13.
- **Esercito**: 22 attacchi, **0 difese**, 2 hold, 13 ritirate; perdite del gruppo 46, uccisioni / morti del team 46 / 80. **Mex persi**: 4 fra i minuti 7 e 9 (21 → 17), poi nessun calo.
- `base_threat` 0 in tutti i campioni: nessuna `defence` costruita (la sola LLT è quella della modalità `starter`).

**Partita (b)**: 3 SGO in FFA su Comet, 10 minuti. Nessun vincitore; `[AI Loader]` 0 errori, relay 716 messaggi, 1679 ordini, **1 rifiutato** (unità morta fra ordine e consegna, come in T50).

| Comet | team 0 arm | team 1 cor | team 2 leg |
| --- | --- | --- | --- |
| quota esercito, minuto 3 / 5 / 7 / 10 | 0,03 / 0,30 / 0,39 / 0,43 | 0 / 0,42 / 0,27 / 0,44 | 0,04 / 0,42 / 0,30 / 0,48 |
| costruttori, minuto 2 / 5 / 10 | 4 / 3 / 5 | 4 / 5 / 8 | 4 / 4 / 8 |
| nano, minuto 5 / 10 | 1 / 4 | 1 / 4 | 2 / 2 |
| minuto 5: metallo income / spesa / eccesso | 35,3 / 14,2 / 0,0 | 22,8 / 12,1 / 0,0 | 19,3 / 10,1 / 0,0 |
| minuto 10: metallo income / spesa / eccesso | 43,8 / 38,2 / 0,0 | 59,4 / 47,1 / 12,4 | 26,3 / 18,3 / 0,0 |
| mex fatti+in corso, minuto 10 | 19+4 | 25+6 | 11+5 |
| campioni d'energia sotto 100 | 14 / 40 | 19 / 40 | 13 / 40 |
| attacchi / difese / hold / ritirate | 11 / 0 / 2 / 0 | 26 / 0 / 5 / 0 | 14 / 0 / 6 / 1 |
| scout vivi al minuto 10 | 6 | **0** | **0** |

**Righe `[SGO tactic]`** (partita a, 59 righe; b, 117):
```
team=0 frame=243 who=builders chose=energy top=energy:0.25,mex:0.24,storage:0.00 why=energyLevel:0.98>0.30,energyFlow:0.92>0.98,energyTrend:0.00>0.85,metalLevel:1.00>1.00
team=0 frame=1672 who=lab:28531 chose=batch:builder top=batch:builder:0.30,batch:light:0.00,batch:medium:0.00 why=builders:0.00>1.00,armyShare:0.00>0.40,spots:78.00>1.00,metalLevel:0.61>0.75
team=0 frame=4552 who=lab:… chose=batch:light top=batch:light:0.40,batch:builder:0.20,batch:scout:0.20 why=builders:4.00>0.40,…
team=0 frame=9853 who=army:bot chose=army:hold top=army:hold:0.38,army:attack:0.00,army:defend:0.00 why=armyForce:630.00>0.77
team=0 frame=14413 who=builders chose=buildpower top=buildpower:0.30,mex:0.24,energy:0.14 why=metalLevel:1.03>1.00,metalRatio:2.09>1.00,energyLevel:0.31>0.36,nanos:2.00>0.91
```
(`why` = valore > risultato della curva per ogni considerazione della prima.)

**Tempi**: `TacticTM` **0,188 ms in media per turno, 0,6 al massimo** (partita a; b: 0,154); `AttackTM` 0,144 (b: 0,175, più di T50 per `BlobAt` e `BestRatio`). `Init` di SGO 2,04 s (T50: 2,03).

**Domande**
- **Stallo d'energia ai minuti 7–10**: l'energia segue la spesa ma non la anticipa (income = spesa). Si vuole una considerazione sull'energia che il metallo in arrivo spenderà (per esempio income di metallo × costo d'energia medio), o un peso più alto di `energy`?
- **`base_threat` sempre 0 e nessuna difesa** in tutte e quattro le basi: `ControlAM` non ha mai segnato minaccia sui nostri punti, anche quando SimpleAI uccideva mex (minuti 7–9). Va guardato se la minaccia dei punti arriva dove serve, o se `defence` deve leggere anche le perdite (mex persi).
- **Nessuno scout per `cor` e `leg`** nella FFA: il loro lab non ha uno scout fra i candidati di `LotsGM`, o `Accept` lo scarta? Da verificare (non fatto qui).
- **Metallo in eccesso dal minuto 11** con i tetti quasi pieni: alzare `BUILDERS_MOST` / `COMBAT_MOST`, o lasciarlo alle aperture e ai lab nuovi (T52 e oltre)?
- **`army:hold` fermo sul posto**: va bene, o hold deve diventare «torna alla base» quando la base ha minaccia?

### T50 (agente locale, 5 dicembre 2026) — verificato dal coordinatore (alternanza dei lotti da 4 costruttori e `LabsTM:Update` ogni 300 frame aggiunti dopo la prima partita: accettati, motivati, `TEMPORARY`)

**Fatto**: i punti 1-6, in due commit di codice: «SGO AttackTM: …» (`attack_b.lua` e `attack_tm.lua` nuovi, `behaviours.lua`, `modules.lua`, `ai.lua` con `LabsTM` e `AttackTM` in `MScheduler`, `attack_tm_spec.lua`, `spec/support/sgo_team.lua`, lista dello scheduler in `map_gm_spec.lua`, startscript `j_sgo_vs_simpleai.txt`) e «SGO LabsTM: …» (`labs_tm.lua`, `labs_tm_spec.lua`); questo è il commit «Handoff». Loader, `shard_runtime/`, STAI e `Shard/` non toccati. `STATS` acceso solo per le partite, ora spento in `AttackTM`, `EconomyTM`, `BuildersTM`, `LabsTM`. Controlli: `lx test` **3479 ok**, 0 falliti (T49: 3444), anche con `--shuffle`, `.emmyrc.json` ripristinato; StyLua, `luacheck` ed EmmyLua a 0 errori e 0 warning nei file toccati (restano gli hint «implicit self»); `run_engine_tests.sh` `RESULT: ok`. Mutazione provata: senza il limite «sotto `RETREAT_RATIO` × forza» della difesa lo spec fallisce.

**`AttackB`** (`attack_b.lua`): sta sui tipi `scout`, `light`, `medium`, `heavy`, `antiair` di `LotsGM`; `behaviours.lua` li elenca una volta per nome da `ai.lotsgm.TYPE_OF`. Si registra in `AttackTM` a `OwnerBuilt` (o subito, se l'unità c'era già) e esce a `OwnerDead`. Ha `Order(cmd, x, z)` per un'unità sola.

**`AttackTM`** (`attack_tm.lua`, ambito `team`, parametri in cima, `TEMPORARY`):

| parametro | valore | significato |
| --- | --- | --- |
| `MIN_FORCE` | 600 | metallo di un gruppo prima che scelga un obiettivo |
| `DEFEND_THREAT` | 150 | minaccia in un nostro punto sopra cui si difende |
| `ATTACK_RATIO` | 0,7 | minaccia del blob / forza sotto cui si attacca |
| `RETREAT_RATIO` | 1,5 | minaccia attorno al gruppo o all'obiettivo / forza sopra cui si ritira |
| `RATIO_TIE` / `ROAD_CHOICES` | 0,1 / 3 | blob a pari rapporto: i 3 più vicini in linea d'aria, il più vicino per strada |
| `REACHED` / `GOAL_FRAMES` | 350 elmi / 5400 | arrivo; un obiettivo o una ritirata che dura troppo si rifà |
| `SCOUT_REACH` / `SCOUT_FRAMES` | 150 elmi / 2700 | arrivo e scadenza dello scout |

- **Forza**: somma del `metalCost` delle unità del gruppo; **minaccia del blob**: `KNOWN.THREAT[strato]` + metallo dei punti di radar (`GUESS.metal`), con lo strato della cella del gruppo. **Scelta**: stessa unità (metallo) di `ThreatAM`, nessuna conversione; `ArmyGM` dà lo stesso numero (`THREAT` = costo) ma per unità, e il blob lo ha già sommato.
- **Un gruppo per `mtype`**, con un punto di raccolta = dove sta la prima unità arrivata a gruppo vuoto (davanti alla porta del suo lab). Una unità che arriva dopo: con un obiettivo FIGHT verso di esso, senza obiettivo MOVE al punto di raccolta solo se è a più di `REACHED` (altro lab).
- **Turno** (una volta ogni giro dello scheduler): centro del gruppo; in ritirata aspetta di essere tornato; con obiettivo controlla ritirata, poi se è finito (blob sparito, punto senza minaccia, arrivato, troppo tempo) e **sceglie il nuovo al turno dopo**; senza obiettivo e con forza ≥ `MIN_FORCE` sceglie. **Un solo messaggio per gruppo** (`GiveOrder` «1-2»: un comando, tutte le unità), FIGHT all'obiettivo, MOVE al punto di raccolta nella ritirata.
- **Difesa** (prima): il punto di `ControlAM` `ours`/`contested` con la minaccia più alta, se ≥ `DEFEND_THREAT`, raggiungibile (`MapGM:Reachable`) **e sotto `RETREAT_RATIO` × forza** (aggiunto: sopra quel valore il gruppo si ritirerebbe subito, avanti e indietro). **Attacco**: tra i blob `STATIC` e `G` raggiungibili con rapporto < `ATTACK_RATIO` vince il rapporto più basso; entro `RATIO_TIE` si misura la strada (`PathGM:Path`) dei 3 più vicini.
- **Scout**: uno per turno sceglie la cella con `ScoutedAM:Age` più alta (a pari età la più vicina), raggiungibile, senza minaccia (aggiunto: non va dove c'è una torre) e non scelta da un altro scout; MOVE, poi la prossima all'arrivo o dopo `SCOUT_FRAMES`.

**`LabsTM`, `TEMPORARY`**: dopo `WANTS` (costruttori) lotti `light, medium, light, medium, light, scout` a ciclo (tipo che il lab non fa: saltato), solo con metallo > `COMBAT_METAL = 0,2` della capienza e meno di `COMBAT_MOST = 60` unità; le unità scelte sono le più care se il team è ricco (`pick`, come prima). **Dalla prima partita**: aspettare tutti i 10 costruttori lasciava la base senza esercito (SimpleAI la distruggeva al minuto 5), quindi da `COMBAT_AFTER = 4` costruttori vivi i lotti da combattimento **si alternano** ai lotti dei tipi voluti. `LabsTM:Update` (nuovo, in `MScheduler`) fa riprovare i lab fermi ogni `RETRY_FRAMES = 300` (prima solo alla morte di un'unità).

**Righe di misura** (`STATS`): `[SGO attack] team frame attack|defend mtype units force threat road goal blob`, `… retreat mtype units force threat_here threat_goal`, e ogni minuto `… summary groups=mtype:n scouts attacks defends retreats lost scouted team_killed team_died` (uccisioni e morti sono dell'**intero team**, dall'ultimo campione di `GetTeamStatsHistory`; non c'è un evento con chi uccide).

**Partita (a)**: SGO contro SimpleAI, Comet, 15 minuti, `j_sgo_vs_simpleai.txt`. **Nessun vincitore**; a fine partita unità 32 (SGO) contro 71. `[AI Loader]` 0 errori, relay 345 messaggi, 563 ordini, **0 rifiutati**.

| minuto | 6 | 8 | 10 | 12 | 13 | 15 |
| --- | --- | --- | --- | --- | --- | --- |
| unità nel gruppo `bot` | 3 | 3 | 10 | 9 | 8 | 9 |
| attacchi (totale) | 0 | 1 | 3 | 9 | 13 | 18 |
| difese (totale) | 0 | 1 | 1 | 1 | 1 | 1 |
| ritirate (totale) | 0 | 0 | 0 | 0 | 0 | 0 |
| perdite del gruppo e degli scout (totale) | 0 | 6 | 6 | 12 | 16 | 25 |
| scout vivi / celle raggiunte | 0 | 0 | 0 | 3 / 6 | 4 / 87 | 0 / 113 |
| uccisioni / morti del team | 0 / 6 | 4 / 23 | 5 / 41 | 13 / 68 | 18 / 81 | 27 / 96 |

Prima difesa a frame 13259 (punto 906,613, minaccia 170); primo attacco 13427 (blob 7, minaccia 155, strada 419). Gli obiettivi sono blob lontani (strada 1000–5500 elmi, la maggior parte con minaccia 0–290: mex e edifici); 18 attacchi in 7,5 minuti = un obiettivo ogni ~25 s di gioco, perché **l'id di un blob mobile cambia spesso** (fusione, divisione) e un obiettivo il cui blob non c'è più si lascia e se ne sceglie uno al turno dopo (spesso lo stesso posto): costa un messaggio, non cambia dove vanno. Nessuna ritirata: la minaccia attorno al gruppo non è mai arrivata a 1,5 volte la forza (≈900–1400), le unità muoiono prima. Gli mex SGO scendono da 24 (minuto 8) a 9 (minuto 14): SimpleAI li uccide mentre il gruppo (10 unità al massimo) è altrove.

**Partita (b)**: 3 SGO in FFA su Comet, 10 minuti, `i_3sgo_ffa.txt`, `STATS` acceso. `[AI Loader]` 0 errori, `trapped=none`, relay 316 messaggi, 588 ordini, 21 gruppi, **4 rifiutati**: sono unità di un gruppo morte fra l'ordine e la consegna (il relay controlla ogni unità con `ValidUnitID`); i 316 messaggi e gli altri ordini sono tutti accettati.

| Comet | team 0 arm | team 1 cor | team 2 leg |
| --- | --- | --- | --- |
| minuto 5: metallo income / spesa / eccesso | 23,3 / 9,7 / 0,0 | 25,1 / 7,0 / 0,0 | 33,4 / 10,6 / 0,0 |
| minuto 5: livello | 573 | 519 | 968 |
| minuto 10: metallo income / spesa / eccesso | 46,4 / 25,6 / 24,1 | — (lab e base distrutti) | 64,1 / 18,0 / 46,1 |
| minuto 10: livello | 2071 | — | 2545 |
| mex fatti+in corso, minuto 5 / 10 | 11+8 / 19+4 | 11+8 / 0 | 15+9 / 29+7 |
| costruttori vivi, minuto 5 / 10 | 9 / 6 | 8 / 0 | 9 / 10 |
| nano (fatte+in corso) minuto 10 | 1+0 | 0 | 0+0 |
| `waiting` / righe «nothing to do» / righe `[SGO idle] nano` | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |
| unità da combattimento uscite (light / medium) al minuto 10 | 13 / 6 | 9 / 3 | 10 / 6 |
| attacchi / difese / ritirate (minuto 9) | 6 / 0 / 0 | 4 / 0 / 0 | 9 / 0 / 0 |

Economia rispetto a T49: **income di metallo al minuto 10 uguale** (46 contro 48 per il team 0, 64 contro 55 per il team 2), eccesso ancora 24–46 al secondo, mex uguali; al minuto 5 l'income è **più basso del 10–30 %** (23–33 contro 27–37) perché i lotti da combattimento si alternano ai costruttori da 4 costruttori in poi, e **le nano sono molte meno** (0–1 contro 4–8 al minuto 10): il metallo va all'esercito e il rapporto prodotto/speso dell'ultimo minuto non supera `BUILDPOWER_RATIO`, quindi il bisogno `buildpower` non compare. Il team 1 ha perso lab e base contro gli altri due (units 62 su 62 morte a fine partita): è un FFA.

**Tempi** (partita a, 15 minuti): `AttackTM` **0,009 ms in media per turno, 0,4 al massimo** (2254 turni; partita b: 0,006 / 0,4); `LabsTM` 0,001; `AttackB` come `LabsB` (la chiamata di `Update` di ogni unità a ogni frame: 153 796 chiamate, 15 ms in tutto; è il costo del framework per unità, non di `AttackB`, e si può togliere con `BScheduler`). `EconomyTM` 0,216 ms, `BuildersTM` 0,028 (partita b). `Init` di SGO 2,03 s.

**Domande**
- **Costruttori e esercito**: l'alternanza da 4 costruttori in poi costa il 10–30 % di income al minuto 5 e le nano. Si vuole una quota diversa fino a `TacticTM` (per esempio da 6 costruttori)?
- **Obiettivi che cambiano a ogni id di blob**: va bene così fino a `TacticTM`, o tengo l'obiettivo finché c'è un blob nella cella (`BlobAt`) anche con un altro id?
- **Il gruppo non si ferma mai da solo** dopo l'arrivo: resta dove ha combattuto fino al prossimo obiettivo (turno dopo). Nessun ritorno alla base se non per ritirata.
- **Uccisioni** misurate solo a livello di team (nessun evento con l'attaccante per i moduli): se si vuole il conto del solo gruppo serve un call-in nuovo nel framework (compito a parte).


Risultati da T49 in giù: `handoff-archivio.md`.
