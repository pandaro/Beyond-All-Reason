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

### T53 — la composizione dai dati delle unità (Opus 5.5, impegno high)

Branch **`sgo1`**. Solo `SGO/` e i suoi spec. Commit per modulo («SGO ArmyGM: …», «SGO LotsGM: …», «SGO CompositionTM: …», «SGO TacticTM: …», «SGO LabsTM: …»). Pesi e curve **in cima ai file**, `TEMPORARY` dove serve. Niente timer. **Solo lab T1.**

**Il disegno.** Oggi il lab sceglie con schemi fissi: tipi `light`/`medium`/`heavy` dalle liste di ruoli scritte a mano (`army_lists.lua`), la più cara se il metallo supera il 50% (`LabsTM:pick`), lotti 5/3/1. Al loro posto (studio in Claude Docs, https://claude.ai/artifact/9Yhd7stTzSjKtmM8YDnkqL, «Proposte per TacticTM» punto 6): `TacticTM` decide **perché** si produce, il nuovo `CompositionTM` decide **quale unità e quante** con un'utility sui **dati delle unità**, `LabsTM` esegue soltanto. **Tutto si calcola nell'`Init` a ogni partita** da `UnitDefs`/`WeaponDefs`: segue le patch di BAR e le unità nuove. A mano restano solo pesi e curve (da tarare, un giorno da allenare); i valori di partenza vengono da BARb (`luarules/configs/BARb/stable/config/hard/factory.json`, `response.json`) dove si traducono in dati.

1. **`ArmyGM`, dps corretto**: usare i parametri di BAR come la formula commentata di STAI (`STAI/armyhst.lua` circa 1009–1030): `statsdamage`, `statsprojectiles`, `script_burst`, `script_reload` (dove ci sono, al posto di danno, `salvoSize × projectiles` e `reload`). Nei risultati una tabella di **10 unità T1** (dps per strato prima e dopo). **Valori per metallo** di ogni unità mobile: `DPS[strato]` / metallo, hp / metallo, `maxRange`, `speed`, vista.
2. **`LotsGM` per scopo, dai dati**: `builder`, `rez`, `scout`, `army`. `scout`: poco dps per metallo, velocità e vista alte (soglie come parametri); `army`: mobile che spara; antiaerea compresa in `army`. Le liste di ruoli di `army_lists.lua` non servono più a `LotsGM`: se nessun altro le usa (oggi solo `ArmyGM:roleOf` e `LotsGM`), si tolgono, detto nei risultati. Candidate per lab T1.
3. **`CompositionTM`** (`composition_tm.lua`, nuovo, ambito team): per un lotto `army` o `scout` di un lab dà **unità e numero**. Utility sulle candidate del lab, considerazioni:
   - dps per metallo contro gli strati del nemico visto, pesato dal metallo nemico mobile per strato (`EnemyAM`): con gli aerei visti esce l'antiaerea da sola;
   - hp per metallo;
   - gittata, contro le torri viste (`EnemyAM` statici);
   - velocità;
   - costo rispetto all'income di metallo (valori di partenza dalle fasce di BARb `factory.json`: 2, 25, 35, 50, 100), al posto della regola del 50%;
   - **raggiungibilità**: parte dei bersagli raggiunti dal lab con la mobilità dell'unità (`MapGM:Reachable`): nemici ed edifici visti, punti contesi di `ControlAM`, partenze nemiche se non si è visto nulla. **Veto a 0.**
   - **Varietà pesata** (decisione dell'utente): estrazione fra le prime `TOP` con probabilità dal punteggio (parametri), non sempre la migliore.
4. **Lotti dal costo**: unità del lotto = `LOT_METAL` (circa 300) / costo, fra `LOT_MIN` 1 e `LOT_MAX` 5; costruttore 1. Tolti `BATCH` 5/3/1, `PICK_RICH` e `LabsTM:pick`.
5. **`TacticTM`**: `batch:light`/`medium`/`heavy`/`antiair` diventano **`batch:army`** (considerazioni prese da quelle di T52: quota d'esercito, income di metallo); restano `batch:builder` (con `labBuilders` di T52) e `batch:scout`. `openings.lua` `LAB_QUEUE`: `light` → `army` (le taglie 3 e 5 restano: in apertura valgono loro). `AttackB` e gli altri lettori di `LotsGM:TypeOf` (`behaviours.lua`, `labs_tm.lua`, `tactic_tm.lua`, `attack_b.lua`) passano agli scopi.
6. **Correzione di T52, `energyUntilUp`** (decisione dell'utente): finisce quando il rapporto **produzione/consumo d'energia, contando il consumo del lab che produce**, è ≥ `ENERGY_UP` **e** il magazzino d'energia è **almeno al 20%** (`ENERGY_UP_LEVEL`, parametro). Oggi scatta 7–30 frame dopo il lab.
7. **Spiegazione**: righe `[SGO composition]` (team, lab, scelta, numero, prime tre con punteggi, considerazioni della prima) e una riga quando un lab **non ha nessuna candidata che arriva**; interruttore `STATS` (spento alla fine).
8. **Prove**:
   - spec sotto `shard_null`: dps corretto su armi d'esempio con e senza i parametri di BAR; valori per metallo; scopi dai dati; ogni considerazione (antiaerea con aerei visti, gittata con torri viste, costo con income alto e basso); veto di raggiungibilità; distribuzione dell'estrazione; lotti dal costo; `energyUntilUp` con le due condizioni;
   - **tre** partite: SGO contro SimpleAI (`j_sgo_vs_simpleai.txt`, Comet, 15 minuti); 3 SGO in FFA (Comet, 10 minuti); **una partita su una mappa con acqua da attraversare** (scegli una mappa installata, di' quale e perché). Riporta: unità prodotte per lab con le loro quote, costo medio dell'unità nel tempo, antiaerea quando si vedono aerei, righe di esempio, righe «nessuna candidata arriva», fine di `energyUntilUp`, campioni d'energia sotto 100 ed eccesso di metallo (confronto con T52), esito contro SimpleAI (T52: nessun vincitore, 244 contro 103, uccisioni/morti 23/91), ms di `CompositionTM` e di `TacticTM`, `Init`.
   - Nei risultati una **tabella dei valori di partenza**: considerazione → curva e numeri → da dove vengono (BARb, STAI o prima taratura).

**Fuori da T53** (note in `coordinatore.md`): scelta del tipo di lab, T2, difesa (torri al fronte e ai choke, minaccia minima dello strato del ruolo), ruoli e ricerca del lavoro, celle eco, debug a canali.

**Controlli**: `lx test` nei due ordini (`.emmyrc.json` ripristinato), StyLua 2.5.2 (`~/.local/bin/stylua`), EmmyLua e `luacheck` 1.2.0 a 0 errori e 0 warning nei file toccati, `run_engine_tests.sh`. Nei risultati: file toccati, numeri, domande.

## Risultati

### T53 (agente locale, 7 dicembre 2026)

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
