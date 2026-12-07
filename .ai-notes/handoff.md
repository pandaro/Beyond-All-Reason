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

### T52 — le aperture e i valori di partenza da STAI (Opus 5.5, impegno high)

Branch **`sgo1`**. Solo `SGO/` e i suoi spec (loader, `shard_runtime/`, STAI e `Shard/` non si toccano). Commit «SGO TacticTM: …», «SGO BuildersTM: …», «SGO LabsTM: …», «SGO EconomyTM: …» e simili, uno per modulo. Parametri, pesi e curve **in cima ai file**; parti provvisorie marcate `TEMPORARY`. Niente timer: tutto a eventi o nel turno.

**Il disegno, da non perdere.** `TacticTM` (T51) è un'utility AI e **resta il cuore**: nessuna regola «se… allora» al posto delle curve. Questo compito aggiunge (1) **le aperture come dati**: nei primi minuti gli intenti vengono dall'apertura, poi decide l'utility (studio in Claude Docs, https://claude.ai/artifact/9Yhd7stTzSjKtmM8YDnkqL, «Proposte per TacticTM» punto 5); (2) **i valori di partenza** di soglie, `from`/`to` e pesi, presi dalle soglie di STAI (`luarules/gadgets/ai/STAI/taskshst.lua`, `startRolesParams` e `startLabsParams`; `labsbst.lua` `countCheck`). Quei numeri sono **solo il punto di partenza**: poi si tarano (e un giorno si allenano). Dove una regola di STAI è un «oppure», si esprime con una curva, non con un `if`. **La composizione dei lotti (tipi `light`/`medium`/`heavy`, regola del 50% sul costo, lotti 5/3/1) non si tocca**: la sostituisce un compito successivo con i dati delle unità (`ArmyGM`).

1. **Curve: considerazione `any`.** Una considerazione può essere il **massimo** di più curve (`any = { {input, curve, …}, … }`), con il suo `floor`. Serve per le regole «A oppure B» di STAI: il prodotto esprime solo «A e B».
2. **Energia, valori di partenza da STAI** (`_solar_`, `_wind_`, `_tide_`): si costruisce se il magazzino è **sotto il 50%** **oppure** la **spesa supera la produzione** **oppure** la produzione è sotto **30–40** (inizio partita); tetto a income 3000. In SGO: una `any` fra livello (inverse attorno a 0,5), flusso income/spesa (inverse attorno a 1) e income (inverse attorno a 30–40), più le considerazioni di T51 che restano utili. Aggiungi un ingresso che **anticipa** la spesa (per esempio income di metallo × energia media per metallo di ciò che si costruisce: domanda di T51); scegli tu se e come usarlo, e dillo nei risultati. **Quale energia** (`EconomyTM`/`BuildersTM`, parametri): sempre **2 solari** per primi; poi vento se la media supera `WIND_AVERAGE` (7,5); **vento da subito** sopra `WIND_EARLY` (12); **tidal** in acqua (`Game.tidal`, se il posto è in acqua). Obiettivo misurato: lo **stallo d'energia ai minuti 7–10** di T51 non c'è più.
3. **Opzioni nuove**, ognuna con l'edificio in `FactionLists` (nomi da verificare contro `ArmyGM`, l'`Init` di `BuildersTM` già avvisa):
   - `mstorage` (magazzino di metallo): da STAI `_mstor_` **senza le condizioni sull'energia** (correzione dell'utente): metallo in magazzino sopra **0,75**, income di metallo sopra **20**, al più **1** in T1;
   - `converter`: da STAI `_convs_`: produzione d'energia sopra la spesa di **25%**, magazzino d'energia sopra **0,9**, income d'energia sopra **600**; più la regola dell'utente: **veto** se l'energia convertita supera l'**80%** della produzione;
   - `radar`: copertura radar dei nostri mex e dei punti nostri o contesi di `ControlAM` (scoperti → punteggio alto); da STAI `_radar_` energia sopra **0,5**, vicino ai mex, lontano dagli altri radar. Per la copertura: `Spring.IsPosInRadar` (esiste nel fork) o una griglia propria dai raggi dei radar: scegli tu, misura il costo;
   - `storage` (energia, già in T51): da STAI `_estor_` magazzino sopra **0,9** e income sopra **400**; il **massimo** dipende dalla forbice del vento (`Game.windMax − Game.windMin`): senza vento 1, con vento 0–30 di più (regola dell'utente, parametri);
   - `buildpower` (nano, già in T51): valori di partenza da STAI `_nano_`: energia sopra **0,3**, metallo sopra **0,3**, income di metallo sopra **10** e d'energia sopra **100**; la **prima nano** basta income di metallo sopra 10 e d'energia sopra 60.
4. **Costruttori per lab** (regola dell'utente, valori da STAI `techs` + `countCheck`): il numero voluto per un lab = **combattenti della stessa mobilità e dello stesso livello / K**, fra un minimo e un massimo: `K_T1 = 5` (l'utente: 5–6), `K_T2 = 7`, `BUILDERS_MIN = 1`, `BUILDERS_MAX = 7` (l'utente gioca con 3–7; più di 10 per tipo è un errore). Entra come considerazione di `batch:builder` (costruttori del lab rispetto al numero voluto), più gli spot liberi che restano. **Si tolgono** `BUILDERS_MOST`, `COMBAT_MOST`, `START_BUILDERS` e le curve sui costruttori 4..20. Obiettivo misurato: niente più **metallo in eccesso dal minuto 11** per i tetti pieni.
5. **Aperture** (nuovo file di dati senza suffisso, per esempio `openings.lua`; la logica in `TacticTM`). L'apertura dà gli intenti ai suoi esecutori (comandante, costruttori 1–3, lab) e **scatta a eventi**: mex fatti, lab finito, **1°, 2°, 3° costruttore uscito**, **nano finita**, **LLT finita**. **Fine**: nano finita **e** LLT in base; da lì decide solo l'utility. La modalità `starter` di T48 sparisce (diventa lo start comune più la strada 1).
   - **Start comune**: **2–3 mex** di partenza camminando poco (tempo di cammino = strada / velocità del comandante, un parametro: non un orologio); poi **2 solari e il lab**; energia finché non si vede risalire; poi il comandante **boosta il lab**.
   - **Coda del lab nell'apertura**: 1 costruttore, 3 unità, il 2° costruttore, 5 unità, il 3° costruttore (numeri come dati); poi la coda la decide l'utility.
   - **Strada 1**: il 1° costruttore **espande** (mex); il comandante boosta e fa energia; in **overflow** di metallo **un solo convertitore** fino al costruttore dopo; all'uscita del 2° costruttore **la nano**, boostata dal 2° costruttore e dal comandante, **spegnendo il lab se necessario**.
   - **Strada 2**: all'uscita del 1° costruttore il **comandante va al fronte** (il punto di `ControlAM` conteso o di confine più vicino) con **mex, qualche torretta e radar**; il costruttore fa il lavoro di prima del comandante (energia e boost); il 2° fa lo stesso (boost e le 2–3 cose d'eco che servono: energia, 1 convertitore, magazzino se serve); **all'uscita del 3° tutti e tre fanno la nano** (lab spento se serve); finita la nano uno fa eco e due espandono.
   - **Strada 3**: all'uscita del 1° costruttore **il costruttore mette la nano**, il comandante la boosta e **il lab si spegne** finché non è finita; se finisce l'energia il comandante fa un pannello o una pala; finita la nano il comandante va al fronte e il costruttore fa economia dietro.
   - **Scelta**: **a caso con un peso**, `ROAD_WEIGHTS` in cima al file; più un `FORCE_ROAD` per team usato **solo nelle prove** (spento alla fine).
   - **«Se necessario»** (strade 1 e 2): il lab si spegne durante la nano se il metallo in magazzino è sotto una soglia (parametro); nella strada 3 sempre.
   - **`WAIT` del lab** (`LabsTM`): uno **stato voluto** per lab; si manda `WAIT` solo se la testa della coda (`GetFactoryCommands(id, 1)`) non è già nello stato voluto; **mai due `WAIT` in volo** (`WAIT` fa da interruttore; vedi `ShardUnit:FactoryWait`/`FactoryUnWait` in `spring_lua/unit.lua`).
6. **Problemi aperti di T51**: lo stallo d'energia e il metallo in eccesso si chiudono qui (punti 2 e 4). **Non** sono in questo compito: `base_threat` a 0 e nessuna difesa, nessuno scout per `cor`/`leg`, `army:hold`.
7. **Spiegazione**: righe `[SGO opening]` a ogni passo (team, strada, evento, cosa fa ogni esecutore) e le righe `[SGO tactic]` di T51; interruttore `STATS` (spento alla fine).
8. **Prove**:
   - spec sotto `shard_null`: `any`; energia (ognuna delle tre condizioni da sola alza il punteggio); `mstorage` senza energia; veto del convertitore all'80%; costruttori per lab (sotto, sopra, minimo, massimo, T1 e T2); ogni strada passo per passo sugli eventi; fine dell'apertura; scelta a caso con i pesi (e `FORCE_ROAD`); `WAIT` mai doppio;
   - **due** partite: **3 SGO in FFA** su Comet, 10 minuti, **una strada forzata per team** (team 0 strada 1, team 1 strada 2, team 2 strada 3); **SGO contro SimpleAI** (`j_sgo_vs_simpleai.txt`, Comet, 15 minuti, strada a caso). Riporta: strada, minuto di fine dell'apertura, prima nano, costruttori per lab nel tempo, campioni d'energia sotto 100 (T51: 11 su 60 in a; 13–19 su 40 in b), eccesso di metallo ai minuti 5, 10 e 15, mex, convertitori, magazzini, radar, esito contro SimpleAI (T51: nessun vincitore, 260 unità contro 93), righe `[SGO opening]` di esempio; `Init` di SGO e ms di `TacticTM` per turno.
   - Nei risultati una **tabella dei valori di partenza**: opzione → considerazione → curva e numeri → da quale riga di STAI vengono (o perché no).

**Controlli**: `lx test` nei due ordini (`.emmyrc.json` ripristinato), StyLua 2.5.2 (`~/.local/bin/stylua`), EmmyLua e `luacheck` 1.2.0 a 0 errori e 0 warning nei file toccati, `run_engine_tests.sh`. Nei risultati: file toccati, numeri, domande.

## Risultati

### T52 (agente locale, 7 dicembre 2026)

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
