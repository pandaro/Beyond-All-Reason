# Archivio di handoff.md: risultati da T68 in giù (aggiornato il 9 dicembre 2026)

Copia integrale, senza modifiche. Si cerca con `grep -n "### T<n>"` solo se serve un dettaglio di un compito passato.

### T68 (agente locale, 9 dicembre 2026) — verificato dal coordinatore (crateri di DSD separati: 8 zone; `BaseZone` alla partenza dà il centro; TMA20X senza zone: tipi di terreno?; da guardare i disegni con l'utente)

Modello: **Opus 5.5** (impegno medium).

**Fatto**: commit «SGO ZonesGM: …» (`2bf5a176`); `MERGE_SIZE = "area"` e `BASE_RADIUS = 512` in cima al file, `ZonesGM:BaseZone(x, z)` → zona, share (parte dei quadratini con zona entro il raggio), riga `[SGO zones] base team=… zone=… share=…% area=…M`. La riga `size=…` dice anche `mergeSize=`. Spec: 3 nuovi (aperti con collo largo, stanza con porta stretta in `area` e in `width`, `BaseZone`); quello vecchio di `merge` ora gira con `"width"`. 11 startscript `t_zones_<mappa>.txt` (10 s, tutte SGO in FFA sulle prime partenze).

**DSD, crateri** (sonde temporanee, tolte): il flood **non** si prende il cratere. Ogni cratere ha la sua zona grezza (punto più largo 745–764, 0,46–0,54 M elmo²); la porta (470–500) è una zona grezza piccola (0,01–0,02 M) che si fonde col cratere o col centro. Cratere contro centro: collo 470–496, servono 684–718 (0,75 × diametro di 0,65–0,72 M) → restano separati. Alla fine **8 zone dei crateri da 0,78–0,91 M**.
- **Ma `BaseZone` alla partenza dà il centro**: le partenze stanno sulla porta e il cerchio di 512 copre più centro aperto che cratere (share 63–71% al centro). 400 elmo dietro la partenza, verso il bordo, dà il cratere con il 76–82%. Da decidere: raggio, centro del cerchio o altro.

**Taratura** (partenze: in quante zone diverse con `BaseZone`; Init di `ZonesGM` dal timer)

| mappa | criterio | steep | width | slope | merge | minZone | zone terra / mare | choke | partenze | share min | Init ms |
|---|---|---|---|---|---|---|---|---|---|---|---|
| DSD | area | 15,2 | 348 | 27,9 | 0,75 | 5,0 | 26 / 8 | 44 | 2 su 8 | 63% | 396 |
| DSD | width | | | | | | 19 / 4 | 29 | 1 su 8 | 67% | 395 |
| Comet | area | 7,4 | 425 | 27,0 | 0,83 | 3,5 | 28 / 0 | 55 | 8 su 8 | 43% | 188 |
| Comet | width | | | | | | 27 / 0 | 55 | 8 su 8 | 43% | 188 |
| Isthmus | area | 12,7 | 624 | 27,0 | 0,95 | 6,0 | 19 / 18 | 46 | 6 su 8 | 52% | 613 |
| Isthmus | width | | | | | | 26 / 29 | 77 | 6 su 8 | 52% | 609 |
| Pentos | area | 29,7 | 342 | 38,9 | 0,74 | 5,0 | 25 / 22 | 53 | 5 su 5 | 100% | 405 |
| Pentos | width | | | | | | 11 / 18 | 34 | 5 su 5 | 100% | 396 |
| DWorld | area | 20,6 | 387 | 32,4 | 0,79 | 7,0 | 32 / 9 | 46 | 8 su 8 | 78% | 776 |
| DWorld | width | | | | | | 27 / 8 | 40 | 8 su 8 | 78% | 813 |
| TMA20X | area | 40,7 | **16** | 45,5 | 0,50 | 5,0 | **0 / 0** | 0 | — | — | 85 |
| TMA20X | width | | | | | | 0 / 0 | 0 | — | — | 84 |
| Halite Maze | area | 16,5 | 176 | 29,0 | 0,53 | 2,4 | 23 / 0 | 35 | 6 su 6 | 94% | 89 |
| Halite Maze | width | | | | | | 19 / 0 | 25 | 6 su 6 | 94% | 90 |
| Glacier Pass | area | 28,8 | 208 | 38,3 | 0,58 | 2,5 | 10 / 0 | 10 | 3 su 4 | 100% | 92 |
| Glacier Pass | width | | | | | | 7 / 0 | 6 | 3 su 4 | 100% | 86 |
| SailAway | area | 15,8 | 272 | 28,4 | 0,66 | 5,0 | 21 / 9 | 18 | 4 su 6 | 38% | 425 |
| SailAway | width | | | | | | 19 / 6 | 10 | 4 su 6 | 38% | 413 |
| Eye of Horus | area | 19,3 | 432 | 31,4 | 0,83 | 3,2 | 14 / 0 | 17 | 6 su 6 | 100% | 150 |
| Eye of Horus | width | | | | | | 14 / 0 | 17 | 6 su 6 | 100% | 148 |
| Tartar Steppe | area | 18,1 | 419 | 30,4 | 0,82 | 6,0 | 54 / 0 | 112 | 7 su 8 | 91% | 546 |
| Tartar Steppe | width | | | | | | 50 / 0 | 105 | 7 su 8 | 94% | 529 |

(nelle righe `width` i parametri sono gli stessi della riga sopra)

- **TMA20X: nessuna zona** con tutti e due i criteri (Warn «no square where com passes»): `com` passa quasi solo su quadratini isolati (59 zone grezze, tutte tolte). È un problema di `MapGM`/`FINE`, non di questo compito: non l'ho toccato.
- `area` dà più zone quasi ovunque (Pentos da 11 a 25), meno su Isthmus (da 26/29 a 19/18). Il tempo non cambia.
- Controlli: `lx test` 4195 ok, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato. StyLua e luacheck ok. EmmyLua: solo i 10 suggerimenti di prima. `run_engine_tests.sh`: `RESULT: ok`. Nessun errore di SGO nelle 22 partite.

### T67 (agente locale, 9 dicembre 2026) — verificato dal coordinatore (a campione: `REF`/`PARAMS` in cima, formula, spec; DSD resta una zona per tutte le partenze, Comet e Isthmus si frantumano: all'utente)

Modello: **Opus 5.5** (impegno medium).

**Fatto**: due commit, «SGO MapGM: …» (`bde73664`) e «SGO ZonesGM: …» (`c23f02e7`). Framework, STAI e altri moduli non toccati; `STATS` acceso.
- **Impacchettamento**: nessun problema, ma in **decimi di grado**: `PASS = bit + round(gradi × 10) × 4` (2 bit: `com` e mare). I gradi interi non bastano: `% (2*bit)` su un numero con decimali dà un resto sbagliato. `FINE.slopeUnit` = 4 e `FINE.slopeSteps` = 10; `MapGM:FineSlope(k)` dà i gradi. Massimo 3603, esatto anche in singola precisione.
- **Profilo**: `MapGM.PROFILE = { steep, area }`. Come «terra asciutta» uso l'altezza del primo quadratino da 8 di ogni quadratino di FINE (l'angolo più alto, ≥ 0); come pendenza uso il campione della mappa delle pendenze (16 elmo, uno per quadratino di FINE).
- **`ZonesGM`**: `REF`, `PARAMS` e `WIDTH_SLOPE = 27` in cima al file. La larghezza usa la stessa `distances` con il mare e la terra oltre 27° come ostacoli; il secondo passaggio riusa la tabella `DIST` del primo. Nella maschera delle zone il limite di pendenza vale solo per la terra. Senza `PROFILE` (gli spec vecchi) si usano i valori di `REF`, quindi i parametri restano `base`.
- **Riga**: `[SGO zones] profile steep=… width=… area=…M -> slope=… merge=… minZone=… widthMs=…`.
- **Spec**: 6 nuovi (formula, limiti, `exp = 0`, assenza del profilo, larghezza su una striscia, maschera con pendenza; impacchettamento con pendenze 0, 30 e 90 e mare).

**Prova** (partite di 1 minuto; tempi dalle righe `[Shard timer]` di `Init`, prima → dopo su due avvii; memoria = `kb` del timer)

| mappa | steep % | width (profilatore) | slope | merge | minZone | zone terra / mare | choke | partenze |
|---|---|---|---|---|---|---|---|---|
| DSD 8 Way | 15,2 | 348 (336) | 27,9 | 0,75 | 5,0 | 19 / 4 | 29 | **8 su 8 nella stessa zona** |
| Comet | 7,4 | 425 (411) | 27,0 | 0,83 | 3,5 | 27 / 0 | 55 | 2 in zone diverse |
| Isthmus | 12,7 | 624 (602) | 27,0 | **0,95** (tetto) | 6,0 | 26 / 29 | 77 | 4 sole; 2 coppie di alleati (squadre 1 e 5, 2 e 6) |
| Pentos | 29,7 | 342 (330) | 38,9 | 0,74 | 5,0 | 11 / 18 | 34 | 5 in zone diverse |

| mappa | `MapGM` ms | `ZonesGM` ms | di cui larghezza | memoria `ZonesGM` |
|---|---|---|---|---|
| DSD | 1172 → 1218–1234 | 340 → 390–391 | 61 ms | 41,8 → 42,2 MB |
| Comet | 573 → 599–606 | 139 → 185–189 | 42 ms | 16,8 → 16,9 MB |
| Isthmus | 1764 → 1830–1838 | 524 → 621–628 | 90 ms | 83,7 → 77,0 MB |
| Pentos | 1224 → 1255–1257 | 342 → 395–400 | 59 ms | 42,4 → 42,2 MB |

- `MapGM` non usa memoria in più (stessa tabella). Costa da +30 a +70 ms per gli `acos`, ma un avvio varia fino a 2×.
- `width`: la nostra è sempre il 3–4% più alta del profilatore, su tutte e quattro le mappe. È vicina; la differenza probabilmente viene dalla distanza chamfer 10/14 contro una distanza euclidea.
- `steep` coincide con il piano (DSD 27,9° contro 27,6°; Pentos 38,9° contro 38,8°).
- Controlli: `lx test` 4192 ok, 0 falliti, 1 pending, anche con `--shuffle`; `.emmyrc.json` ripristinato. StyLua e luacheck ok. EmmyLua: solo suggerimenti, gli stessi di prima. `run_engine_tests.sh`: `RESULT: ok`. Nessun errore di SGO nelle partite.

**Da notare**:
- **DSD resta una zona sola per tutte le partenze**: `merge` vale 0,75 perché la larghezza della mappa è nella mediana (348 contro 349). Il centro e i settori si fondono come prima. Per separarli serve un altro numero: `merge.base` più alto o un `exp` diverso.
- **Isthmus** è larga (624), quindi `merge` arriva al tetto di 0,95 e le zone si frantumano: 26 / 29 contro 15 / 13 di T58d. Anche Comet passa da 13 a 27 zone di terra (`merge` 0,83). Una mappa più aperta fonde meno, come vuole la regola, ma il numero delle zone cresce molto.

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

### T49 (agente locale, 4 dicembre 2026) — verificato dal coordinatore (`BASE_REACH` e aiuto a un costruttore aggiunti dopo le prime partite: accettati, motivati)

**Fatto**: i punti 1-6, in quattro commit di codice: `6576f48833` «SGO PlacesGM: …» (`places_gm.lua`, `faction_lists.lua`), `d2bb48f9b2` «SGO BuildingsTM: …» (`buildings_tm.lua`, `buildings_tm_spec.lua`, `spec/support/sgo_team.lua`, `map_gm_spec.lua`), `7a28b6d29d` «SGO EconomyTM: …» (`economy_tm.lua`, `labs_tm.lua`, `economy_tm_spec.lua`, `labs_tm_spec.lua`), `01600b4d9b` «SGO BuildersTM: …» (`builders_tm.lua`, `builders_b.lua`, nuovo `nanos_b.lua`, `behaviours.lua`, `builders_tm_spec.lua`); questo è il commit «Handoff». Loader, `shard_runtime/`, STAI e `Shard/` non toccati; `map_gm_spec.lua` e `sgo_team.lua` toccati solo per gli spec (vento nel `Game` finto, unità nuove). `STATS` acceso solo per le partite, ora spento in `EconomyTM`, `BuildersTM`, `LabsTM`. Controlli: `lx test` nei due ordini **3444 ok**, 0 falliti (T48: 3411), `.emmyrc.json` ripristinato; StyLua, `luacheck` (0/0 su 15 file) ed EmmyLua a 0 errori e 0 warning nei file toccati (solo gli hint «implicit self» di `Name`/`Scope`, come negli altri moduli); `run_engine_tests.sh` `RESULT: ok`.

**Bisogni** (`EconomyTM`, ricalcolati in ogni turno dopo la lettura; tabella `NEEDS` in cima, `TEMPORARY`):

| bisogno | lavoro | priorità | in corso al massimo | quando |
| --- | --- | --- | --- | --- |
| `energyShort` | energia | 90 | 2 | `EnergyShort()` |
| `mex` | mex | 80 | — | ci sono spot liberi, raggiungibili e fuori minaccia (`BuildingsTM:Spots` dalla partenza) |
| `storage` | magazzino d'energia | 70 | 1 | income d'energia > `STORAGE_INCOME = 250` e meno di `STORAGES = 1` magazzini (fatti o in corso) |
| `buildpower` | nano, altrimenti un costruttore | 60 | 1 | metallo > `BUILDPOWER_METAL = 0.1` della capienza, prodotto/speso dell'ultimo minuto (`BUILDPOWER_MINUTES = 1`, dallo storico) > `BUILDPOWER_RATIO = 1.1`, energia > `BUILDPOWER_ENERGY = 0.5` della capienza |
| `energyBuildpower` | energia | 60 | 1 | come `buildpower` ma l'energia è sotto 0,5 (e non corta) |
| `energyGrow` | energia | 10 | 1 | energia non corta: cresce sempre, piano |

- `Needs()` dà l'elenco ordinato per priorità; `MetalRatio(minuti)` il rapporto (nil senza storico, `math.huge` con spesa 0). La riga `[SGO economy]` ha in più `energy_kind=`, `needs=tipo:priorità,…`, `ratio=` e `builders=` (bisogno di ogni costruttore, `id:bisogno`).
- **Vento o solare**: nel fork `Game.windMin`/`windMax` **non** sono un intervallo uniforme ma i limiti di una passeggiata casuale; BAR ha già la media in `common/wind_functions.lua` (`getAverageWind()`, tabella Monte Carlo). Uso quella: vento se > `WIND_AVERAGE = 7.5`, deciso nell'`Init`. Medie: Comet (1–4) 3,0 → solare; Death Valley (4–14) 10,6 → vento; Supreme Isthmus (1–19) 14,2; (0, 10) dà 7,5 esatto → solare.
- `LabsTM`: `WANTS` copiato per team (`self.WANTS`); `MoreBuilders(most)` alza `WANTS.builder` di 1 se sotto il tetto e se i costruttori voluti sono già tutti vivi (sennò ne chiederebbe uno a ogni turno mentre il primo è in coda). Riga `[SGO labs]` con `wants=`.

**`BuildersTM` esegue i bisogni**: tolti `wanted`, `energyShort` e `RULE` (resta `LAB_AFTER_MEX = 3`, `TEMPORARY`, e lo `starter` di T48, che fa l'energia del tipo giusto). Un costruttore libero prende il primo bisogno che può fare: lo costruisce (cache `CAN_BUILD`), ne sono in corso meno di `pending` (`BuildingsTM:CountOf(defID)`), ha un posto. Energia → solare o vento (cella `solar` o `wind`); magazzino → cella `mix` vicino al baricentro; buildpower → nano nella cella del lab (`LAB_NANOS = 1`), altrimenti cella `nano` vicino al lab, altrimenti `LabsTM:MoreBuilders(BUILDERS_MOST = 20)` e il bisogno dopo. LLT: cella del lab (`LAB_TOWERS = 1`) se ci sta, altrimenti `mix`.
- **Lontano dalla base** (aggiunto dopo la terza partita, `BASE_REACH = 1500`, `TEMPORARY`): un costruttore oltre 1500 elmo dal baricentro lascia i bisogni di base (energia, magazzino, buildpower) a un costruttore entro quella distanza, se ce n'è uno; i mex li prende. **Perché**: nella terza partita il nano e un solare restavano «in corso» per circa 5400 frame senza un ordine fallito: li avevano presi il comandante a (5135, 1666) per un solare a (584, 664) e un costruttore a (3368, 3547) per il nano a (872, 968), più di 2 minuti a piedi. Con la regola: nano a minuto 10 8 / 4 / 5 (prima 1 / 1 / 1).

**Costruttori mai fermi**: senza un bisogno, il costruttore fa GUARD sul **lab che produce** più vicino, altrimenti sulla **costruzione** più vicina per strada (le 3 più vicine in linea d'aria, poi `PathGM`), altrimenti su **un altro costruttore che va a costruire** (aggiunto dopo la prima partita: 23–38 righe «nothing to do» per team, costruttori senza niente da aiutare mentre quello del solare camminava; dopo, 0). Chi aiuta guarda di nuovo i bisogni ogni `HELP_RECHECK = 300` frame (`left_help` conta chi lascia l'aiuto per un bisogno). Solo se non c'è niente resta in `waiting` e scrive una volta `[SGO idle] builder … reason=nothing to do: …`. `EconomyTM:Idle()` (= `waiting`) **0 in tutte le righe** delle partite finali.

**Dove** (`BuildingsTM`, `PlacesGM`):
- Ruoli nuovi `wind` (come i solari) e `nano` (celle attorno al lab, `NANO_REACH = 1` cella; fino a `NANO_PER_CELL = 16` per cella, `ROLE_LIMIT`). `FactionLists`: `wind`, `storage`, `nano` (`armwin`/`corwin`/`legwin`, `armestor`/`corestor`/`legestor`, `armnanotc`/`cornanotc`/`legnanotc`, controllati da `checkLists`).
- **Posti di `wind` e `nano` nell'`Init` di `PlacesGM`**: 282–288 ms su Comet (T48: 131, +155 ms), 235 ms su Death Valley. Lasciati lì; se è troppo si possono fare alla prima richiesta come `mix`.
- **Impronte diverse nella stessa cella** (`mix` e cella del lab): i posti propri della cella restano quelli del suo `defID` (`CELL.base`, i primi della lista); un edificio di un altro `defID` prende un **posto extra** dalla lista che `PlacesGM:Places("mix", defID, i)` dà per quella cella, salvato in `CELL.EXTRAS` (terne x, z, defID; chiave della cella × 256 + n con n > `base`; un extra liberato si riusa). Un extra si prende solo se passa `TestBuildOrder`, **non si sovrappone** (rettangoli delle impronte) a nessun posto preso della cella, propri o extra, e la prova anti-intrappolamento; nella cella del lab un extra non va nella colonna davanti alla porta (a sud del lab). Così nella cella del lab ci stanno il lab, 1 nano e la LLT, e nella `mix` LLT e magazzino insieme. `Count(role)` conta solo i posti propri; `CountOf(defID)` tutti (totale, in corso); `BaseCentre` solo i propri.
- **Nano ferma** (letto nel fork): una nano ferma **non aiuta da sola** (`CMobileCAI::MobileAutoGenerateTarget` genera solo attacchi). Scelto **PATROL** (nuovo `NanosB`, priorità 100): su un costruttore immobile diventa FIGHT, che cerca entro il raggio di costruzione riparazioni, aiuti e reclaim, quindi aiuta **ogni** costruzione vicina, lab compreso; GUARD sul lab aiuterebbe solo il lab e niente quando il lab è fermo. Il punto è **32 elmo** accanto alla nano (`PATROL_REACH`), non sul posto: `CCommandAI::GiveAllowedCommand` inserisce un PATROL a `owner->pos` e `CancelCommands` toglie i comandi entro `COMMAND_CANCEL_DIST = 17` elmo, quindi un PATROL sul posto si cancella, segue uno STOP e la nano torna ferma (prima partita: 1210 righe idle di nano nel team 0, ogni ~27 frame; dopo: **0**). `UnitIdle` di una nano ripete il PATROL e scrive `[SGO idle] nano …`.

**Righe di misura**: `[SGO builders]` con `solar`, `wind`, `storage`, `nano`, `llt` (fatti+in corso), `helping`, `on=bisogno=quanti`, `idle_lines`, `left_help`, `more_builders`; `[SGO idle] builder team unit name job last frame reason` contate in `idle_lines`.

**Spec** (`shard_null`): `economy_tm_spec` «the needs» — mex ed `energyGrow`; minaccia sugli spot → niente mex; `energyShort` primo (lavoro, priorità, pending 2); magazzino a income 250 no, 251 sì, nessuno dopo il primo; buildpower a rapporto 1,15 sì, metallo al 10% no, rapporto 1,08 no, energia a 500 su 1000 → `energyBuildpower`; conta solo l'ultimo minuto (`MetalRatio(1)` ≈ 1, `MetalRatio(2)` ≈ 5,5); vento a 7,6, solare a 7,5 e 3,0. `labs_tm_spec`: `MoreBuilders` fino al tetto. `buildings_tm_spec`: posti extra di impronte diverse nella `mix`, presi e liberati, `most` nella cella del lab, mai davanti alla porta, nessuno senza lab; 16 nano per cella. `builders_tm_spec`: bisogni in ordine, `energyShort` con pending 2, cella `wind`, magazzino in `mix`, nano nella cella del lab poi nella cella `nano`, una nano alla volta, `MoreBuilders` senza posto, il comandante non fa nano; lontano dalla base lascia i bisogni di base ma prende i mex, e li prende se nessuno è vicino; aiuto al lab che produce, alla costruzione più vicina per strada, al costruttore più vicino; fermo scritto una volta; dopo `HELP_RECHECK` prende un bisogno; lab fermo → lavoro dopo; LLT nella cella del lab e in `mix` se la cella del lab è bloccata; PATROL della nano a 32 elmo e di nuovo quando è ferma.

**Partite**: quattro su Comet (10 minuti, `i_3sgo_ffa.txt`), le prime tre per trovare i problemi sopra (nano che si fermavano, «nothing to do», nano lontano); i numeri qui sotto sono della quarta, col codice dei commit. Più una su Death Valley (5 minuti). `[AI Loader]` 0 errori; relay 401 messaggi, 660 ordini, **0 rifiutati**; `trapped=none`; righe d'errore solo quelle dell'headless (widget e shader).

| Comet | team 0 arm | team 1 cor | team 2 leg |
| --- | --- | --- | --- |
| minuto 5: metallo income / spesa / eccesso (al s) | 27,2 / 6,1 / 0,0 | 34,7 / 11,1 / 0,0 | 36,6 / 10,1 / 0,0 |
| minuto 5: metallo livello / capienza | 878 / 1650 | 1215 / 1900 | 1415 / 1900 |
| minuto 10: metallo income / spesa / eccesso | 47,9 / 26,1 / **21,9** | 73,1 / 41,8 / **31,4** | 54,8 / 16,2 / **38,5** |
| minuto 10: metallo livello / capienza | 2099 / 2100 | 2649 / 2650 | 2249 / 2250 |
| righe `[SGO idle] builder` in 10 min | 44 | 42 | 39 |
| di cui «order on its way» / lavoro fermo (posto bloccato) / lavoro fermo / «nothing to do» | 24 / 16 / 4 / **0** | 29 / 11 / 2 / **0** | 26 / 13 / 0 / **0** |
| `waiting` (`Idle()`) in ogni riga | 0 | 0 | 0 |
| righe `[SGO idle] nano` | 0 | 0 | 0 |
| mex minuto 5 / 10 (fatti+in corso) | 11+8 / 20+1 | 14+8 / 31+2 | 15+9 / 23+0 |
| solari minuto 5 / 10 | 7 / 20 | 6 / 12 | 7 / 16 |
| magazzino d'energia (frame della capienza > 5000) | 15750 | 18000 | 17100 |
| letture con energia minima < 1 (di 40) | 6: frame 1800–3600, 15300–15750 | 5: 1350–3150, 16650 | 6: 1800–3600, 17100 |

Le righe «order on its way» sono l'`UnitIdle` dell'engine fra un ordine e il successivo mentre il nuovo ordine passa dal relay (entro `ORDER_GRACE`): il costruttore ha già un lavoro. «Lavoro fermo, posto bloccato»: un edificio nemico sul posto (FFA). Rispetto a T48 (9–10 costruttori fermi al minuto 10) i fermi senza lavoro sono 0.

Costruttori usciti (`out=builder`) e nano (fatte+in corso) nel tempo:

| minuto | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| usciti team 0 | 0 | 1 | 3 | 5 | 7 | 10 | 12 | 15 | 16 | 16 |
| usciti team 1 | 0 | 2 | 3 | 5 | 7 | 10 | 10 | 11 | 11 | 11 |
| usciti team 2 | 0 | 1 | 3 | 6 | 8 | 10 | 12 | 13 | 13 | 13 |
| nano team 0 | | | | | | | 0+1 | 1+1 | 3+1 | 8+1 |
| nano team 1 | | | | | | | 0+1 | 0+1 | 1+1 | 4+0 |
| nano team 2 | | | | | | | 0+1 | 0+1 | 2+1 | 5+1 |

`more_builders` = 0 (le nano hanno sempre trovato posto); `WANTS.builder` resta 10. Il buildpower compare nei bisogni già verso il minuto 5, ma i costruttori prendono prima i mex (80 > 60): la prima nano parte quando gli spot liberi finiscono (minuto 7). Lo stallo d'energia dei minuti 8,5–9,5 viene mentre si costruiscono le nano (alta spesa d'energia), poi torna `energyShort`.

**Tempi**: `Init` di SGO **circa 2,09 s** (`BuildGM` 1213, `MapGM` 565, `PlacesGM` 288, `GridGM` 3,5, `LotsGM` 1,3, il resto sotto 1 ms). **`EconomyTM` per turno 0,244 ms in media, 0,7 al massimo** (1806 turni; T48 0,021: ora ricalcola i bisogni a ogni turno, con la ricerca degli spot liberi). **`BuildersTM` 0,108 ms in media, 4,1 al massimo** (2652 turni; T48 0,123); `NanosB` 0,000.

**Death Valley** (5 minuti, `MapName=Death Valley v1.0.1`, vento medio 10,6): `energy_kind=wind` per tutti e tre; al minuto 5 vento 10 / 9 / 11, solari 0, mex 11+9 / 11+8 / 10+9, `waiting` 0, righe idle solo «order on its way» (21 / 21 / 22) e 3 di lavoro fermo nel team 2. `PlacesGM` 235 ms, `EconomyTM` 0,148 ms per turno, `BuildersTM` 0,018. Energia a zero nelle letture fino al frame 4050–4950 (income 30–97): i primi generatori a vento rendono poco.

**Domande**
- **Mex prima del buildpower**: con priorità 80 contro 60 ogni costruttore libero va ai mex finché ci sono spot; le nano partono solo al minuto 7 e il metallo resta in magazzino (livello 878–1415 al minuto 5, pieno al minuto 10, eccesso 22–39/s contro 39–68 di T48). Si vuole una quota fissa (per esempio un costruttore sul buildpower anche con spot liberi, o un massimo di costruttori sui mex)?
- **Una nano alla volta** (`pending` 1 del buildpower): 4–8 nano al minuto 10. Alzarlo a 2–3?
- **Magazzino d'energia** a income > 250: arriva solo ai minuti 9–10. Va bene la soglia?
- **`BASE_REACH = 1500`** (nuovo, `TEMPORARY`): va bene come regola fino a `TacticTM`?
- **`EconomyTM` a 0,24 ms per turno** (10 volte T48) per i bisogni a ogni turno: va bene, o li ricalcolo una volta al secondo (con la lettura nuova)?
- **Energia a zero all'inizio** su Death Valley fino al minuto 2,5 e su Comet fino al minuto 2, e di nuovo con le nano su Comet: alzare il `pending` di `energyShort` (2) o tenere conto dell'energia delle nano nel buildpower?

### T48 (agente locale, 4 dicembre 2026) — verificato dal coordinatore

**Fatto**: i punti 1-3, in due commit di codice: `84b323fe0a` «SGO EconomyTM: …» (`economy_tm.lua`, registrazione in `modules.lua` e in `MScheduler` di `ai.lua`, `economy_tm_spec.lua`, impalcatura `spec/support/sgo_team.lua`, lista dello scheduler in `map_gm_spec.lua`) e `587eaa71f4` «SGO BuildersTM: …» (`builders_tm.lua`, `builders_b.lua`, `buildings_tm.lua`, commento in `places_gm.lua`, `llt` in `faction_lists.lua`, spec in `builders_tm_spec.lua`); questo è il commit «Handoff». Loader, `shard_runtime/`, STAI e `Shard/` non toccati. `STATS` acceso solo per la partita, ora spento in `EconomyTM`, `BuildersTM`, `LabsTM`. Controlli: `lx test` nei due ordini (3411 ok, 0 falliti; T47: 3393, +18 = 13 di `economy_tm_spec`, 5 di `starter`), `.emmyrc.json` ripristinato; StyLua, `luacheck` ed EmmyLua a 0 errori e 0 warning nei file toccati (rimasti solo gli hint «implicit self» di `Name`/`Scope`, come negli altri moduli); `run_engine_tests.sh` `RESULT: ok`. Mutazione provata: senza il «non due solari di fila» lo spec del solare fallisce.

**`EconomyTM`** (ambito `"team"`, in `MScheduler` prima di `BuildersTM`). Parametri in cima: `SHORT_SECONDS = 15`, `TREND_MINUTES = { 1, 5, 10, 0 }` (0 = tutta la partita), `ENERGY_SHORT = 0.25`, `STATS`.
- **Adesso**: a ogni turno, se è cambiato il secondo di gioco (`floor(frame / 30)`), legge `GetTeamResources` per metallo ed energia in un anello di 16 letture preallocato (nessuna tabella nuova nel turno); `Now(risorsa, campo)` dà la media delle letture degli ultimi 15 s di `level`, `pull`, `income`, `expense`, `excess`, più `storage` (l'ultima), `levelMin`, `levelMax`. Con 3 SGO il turno di `EconomyTM` arriva circa una volta al secondo per team (1806 turni in 10 minuti per 3 team).
- **Storico** (letto nel fork: `Team.cpp`, `LuaSyncedRead.cpp`): l'ultima voce di `GetTeamStatsHistory` è quella **ancora aperta** (cumulativa, il suo `frame` è «adesso»); le voci prima sono chiuse, con i totali dall'inizio partita. Ogni turno chiede solo il conto (`GetTeamStatsHistory(team)`, nessuna tabella); se ci sono voci chiuse non lette le legge **tutte** in una chiamata. La prima voce letta (frame 0) fa da base; per ogni voce chiusa dopo, una voce dello storico: `frame`, `seconds` e per risorsa `income`, `expense`, `excess`, `sent`, `received` **al secondo** (differenza fra due campioni divisa per i secondi: così si confrontano con `Now` e anche voci di durata diversa; `seconds` resta per riavere la somma) più `level`, la media dei livelli letti da noi in quel periodo. Se arrivano più voci insieme, le letture vanno alla più vecchia, le altre non hanno `level` (nil). Buffer che cresce (spec: 240 voci = un'ora).
- **Trend**: a ogni voce nuova, per `income`, `expense`, `excess`, `level` di metallo ed energia, la pendenza dei minimi quadrati su ogni finestra, **in unità al minuto** (x = frame / 1800), calcolata attorno alle medie (i numeri dell'engine sono a precisione singola); voci senza il campo saltate; 0 con meno di due voci. `Trend(risorsa, campo, minuti)`.
- **Interfaccia**: `Now`, `History()` (da non modificare), `Trend`, `EnergyShort()` (livello medio dell'energia sotto `ENERGY_SHORT` della capienza; falso prima della prima lettura), `Idle()` (= `BuildersTM:Waiting()`, i costruttori senza lavoro).

**Comandante `starter`** (`BuildersTM`, `TEMPORARY`; `builder.starter` vale per il comandante fino alla fine della modalità).
- Senza lab: come prima (regola provvisoria e `energyShort` vecchio, `COMMANDER_REACH`).
- Con il lab iniziato o finito (`starterWanted`): `helpLab` = GUARD sul lab (sulla costruzione del lab se non è finito, poi sul lab finito); **resta sul lab anche quando il lab non produce** (per gli altri costruttori l'aiuto finisce lì). Dopo `STARTER_RECHECK = 450` frame sul lab (il tempo perché la media corta veda un solare nuovo), se `EconomyTM:EnergyShort()` lascia il lab e fa **un solare** dove dice `BuildingsTM`; finito il solare torna al lab (mai due solari di fila: `lastJob`, nuovo campo di `BuildersB`).
- **Primo costruttore uscito** (il primo `Ready` di un costruttore che non è un comandante): il comandante sul lab lascia subito il lab per la LLT (se sta facendo un solare, la LLT è il lavoro dopo). Se la LLT non trova posto torna al lab e riprova dopo `STARTER_RECHECK`.
- **LLT finita** (`UnitBuilt` della torre a cui è legato): `starter = false` per sempre; da lì `wanted` come gli altri costruttori, niente `COMMANDER_REACH` né `COMMANDER_ASSIST_REACH`.
- **Dove la LLT** (scelta): una **cella del ruolo nuovo `mix`** accanto a quella del lab (`MIX_REACH = 1` cella; senza lab, attorno alla partenza), nel posto libero **più vicino al baricentro** (`BuildingsTM:BaseCentre`: gli edifici già piazzati delle nostre celle lab e solari e i nostri mex entro `BASE_MEX_REACH` dalla partenza). `BuildingsTM:PlaceNear`: prima le celle `mix` già aperte, altrimenti apre fra le candidate quella che contiene il posto più vicino e prende quel posto, provando i posti dal più vicino (`TestBuildOrder` e prova anti-intrappolamento come per gli altri: `takePlace` e `takeNearest` usano lo stesso `tryPlace`). **Perché**: un blocco a sé lascia intatti le file del lab e dei solari e i corridoi (una torre in una fila di solari la romperebbe, e un posto fuori dalle celle starebbe nei corridoi); la prova anti-intrappolamento vale anche lì; ed è la cella `mix` che l'utente vuole per i pezzi singoli. I posti `mix` non si fanno nell'`Init` di `PlacesGM` (`ROLES` non cambia: nessun costo d'avvio), ma la prima volta che servono (circa 8 celle). **Limite**: una cella ha un solo `defID`; un magazzino o un radar nella stessa cella `mix` (T49) chiederanno posti per più impronte nella stessa cella.
- `LLT`: `armllt`, `corllt`, `leglht` (controllati da `checkLists`: il comandante li costruisce).
- Righe `[SGO starter]` (con `STATS`): lab finito, primo costruttore, torre iniziata, torre finita; con `lab_frames` (frame passati sul lab dopo il lab) e `solars` (solari del `starter` dopo il lab).

**Spec** (`shard_null`): `economy_tm_spec.lua` — media corta e minimo/massimo con livello che sfarfalla, letture vecchie dimenticate, una lettura al secondo, `EnergyShort`, voce dello storico (differenze al secondo, livello letto), voce ancora aperta non letta, campioni saltati presi tutti (livello solo al più vecchio), buffer da 240 voci, trend con pendenza nota (+3 al minuto, −40 al minuto) sulle quattro finestre, finestra che vede il cambio di rotta, 0 con una voce, `Idle`, nessuna riga con `STATS` spento. `builders_tm_spec.lua`, «the starter»: GUARD sul lab in costruzione e finito; resta sul lab che non produce; solare con energia corta solo dopo 450 frame, poi di nuovo il lab anche con l'energia ancora corta (`labFrames` 460, `solars` 1); LLT al primo costruttore in una cella `mix` accanto al lab, al posto più vicino al baricentro (472, 216); fine della modalità alla LLT finita e mex lontano dalla partenza (1000, 700).

**Partita** (10 minuti, `i_3sgo_ffa.txt`, Comet, `STATS` acceso): `[AI Loader]` 0 errori; relay 384 messaggi, 590 ordini, **0 rifiutati**; nessuna unità intrappolata (`trapped=none` in tutte le righe); righe d'errore solo quelle dell'headless.

| | team 0 arm | team 1 cor | team 2 leg |
| --- | --- | --- | --- |
| lab finito (frame) | 1703 | 1581 | 1717 |
| primo costruttore uscito | 2255 | 2356 | 2298 |
| LLT iniziata | 2611 | 2370 | 2580 |
| LLT finita = fine `starter` | 3096 | 2855 | 2993 |
| comandante sul lab (frame) | 454 | 478 | 472 |
| solari in modalità `starter` (dopo il lab) | 1 | 1 | 1 |

Il comandante è rimasto sul lab circa 15 s (i 450 frame di `STARTER_RECHECK`): poi l'energia era corta in tutti e tre i team, ha fatto il solare, e mentre lo faceva è uscito il primo costruttore; finito il solare è andato alla LLT. Al lab non è più tornato.

Costruttori usciti dal lab (righe `[SGO labs]`, `out=builder`):

| minuto | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| team 0 | 2 | 3 | 5 | 8 | 10 | 11 | 12 | 13 |
| team 1 | 2 | 4 | 6 | 9 | 10 | 10 | 11 | 11 |
| team 2 | 2 | 3 | 6 | 8 | 11 | 12 | 14 | 16 |

Ritmo: **circa uno ogni 50-60 s nei minuti 1-3**, uno ogni 25-30 s nei minuti 3-6; al minuto 5 8 / 9 / 8 usciti (T47, comandante senza aiuto al lab: 10 / 10 / 10). Il primo tratto è limitato dal metallo: al minuto 1 income 6,6 m/s contro 24 di spesa, livello del metallo da 601 a 168 fra il minuto 1 e il minuto 2, energia a 119 su 1400 al minuto 2 (sotto la soglia). Dopo il minuto 6 le uscite sono rimpiazzi: 9 / 11 / 12 unità morte (danni 6774 / 6608 / 3089 inflitti), e `stalls` 3 / 1 / 5 sono i lotti chiesti di nuovo dopo il «nothing to ask».

Righe `[SGO economy]` di esempio (team 0; `trend(income/level)=finestra:pendenza income/pendenza level` al minuto):
- frame 1800: `metal=income:6.6 expense:24.1 excess:0.0 level:601 now=level:601(497-754)/1200 … energy=income:50.0 expense:59.4 excess:0.0 level:859 now=level:859(797-938)/1150`
- frame 3600: `metal=income:6.6 expense:18.7 level:168 now=level:168(91-270)/1200 trend=1:-0.03/-434.3,5:+2.21/-480.0,… energy=income:93.4 expense:71.9 level:119 now=level:119(20-332)/1400`

Al minuto 10 (frame 18000):

| | team 0 | team 1 | team 2 |
| --- | --- | --- | --- |
| metallo income / spesa / eccesso (al s) | 53,7 / 2,4 / 48,0 | 69,0 / 0,9 / 68,1 | 43,3 / 4,6 / 38,7 |
| metallo livello / capienza | 2227 / 2250 | 2557 / 2550 | 2000 / 2000 |
| trend income metallo 1 / 5 / 10 / tutto (al min) | +3,46 / +2,98 / +6,76 / +6,76 | +0,55 / +4,48 / +9,05 / +9,05 | −2,40 / +1,52 / +5,29 / +5,29 |
| trend livello metallo 1 / 5 / 10 / tutto | +58,9 / +124,3 / +262,4 / +262,4 | +8,5 / +139,1 / +316,1 / +316,1 | 0,0 / +66,2 / +229,9 / +229,9 |
| energia income / spesa / eccesso | 400 / 91,5 / 308,5 | 460 / 96,9 / 363,1 | 355 / 127,8 / 227,2 |
| trend income energia 1 / 5 / 10 / tutto | +1,68 / +37,25 / +43,53 / +43,53 | 0,00 / +42,57 / +49,88 / +49,88 | −3,93 / +31,34 / +37,65 / +37,65 |
| costruttori fermi (`Idle`) | 10 | 9 | 0 |

40 voci per team al minuto 10 (una ogni 15 s dal frame 450). **`Init` di SGO circa 1,89 s**: `BuildGM` 1185, `MapGM` 552, `PlacesGM` 131, `ArmyGM` 17,9, `GridGM` 3,5, `LotsGM` 1,2, il resto (con `EconomyTM`) sotto 1 ms. **`EconomyTM` per turno: 0,021 ms in media, 0,5 ms al massimo** (1806 turni, nessun picco); `BuildersTM` 0,123 ms in media (T47 non misurato per turno). Heap 27,6 MB al minuto 10 (T47: 25,3 al minuto 5).

**Domande**
- Il primo tratto è più lento di T47 (8-9 costruttori al minuto 5 contro 10): il comandante aiuta il lab solo 15 s, poi solare e LLT (costo in metallo), e prima del lab fa solo 2 mex. Va bene, o la LLT deve aspettare qualcosa (per esempio un numero di costruttori o l'energia non corta)? Si può anche allungare `STARTER_RECHECK`.
- Al minuto 10 due team buttano 48-68 di metallo al secondo con 9-10 costruttori fermi: atteso con lo scopo ristretto (niente da costruire oltre mex e solari); è il caso della «pressione» di T49.
- Morti 9-12 unità per team (FFA, costruttori sui mex vicini agli altri): non indagato, fuori dallo scopo.

### T47 (agente locale, 4 dicembre 2026) — verificato dal coordinatore (`map_gm_spec.lua` e `spec/support/sgo_team.lua` toccati fuori dallo scopo: accettato, servivano agli spec; conto dei costruttori in `LabsTM` invece che da `BuildersTM`: accettato, motivato)

**Fatto**: i punti 1-5, in quattro commit: «SGO LabsTM: …» (`LotsGM`, `LabsTM`, registrazione in `modules.lua`, spec e impalcatura), «SGO LabsB: …» (`labs_b.lua`, `behaviours.lua`, spec di `LabsTM`+`LabsB`), «SGO BuildersTM: …» (tolto `LAB_BUILDERS`/`LAB_ORDERS` e l'ordine dei 10 costruttori; `LABS` e `labFrame` restano) e questo «Handoff». Il loader, STAI, `Shard/` e `shard_runtime/` non toccati. Sonde temporanee (`STATS` acceso, `WANTS` cambiati, elenco delle candidate) tolte: `STATS = false`, `WANTS = { builder = 10 }`. Controlli: `lx test` nei due ordini (3393 ok, 0 falliti; T46: 3353, +40 = 8 di `lots_gm_spec`, 32 di `labs_tm_spec`; ho provato che due mutazioni — penultima unità, lotto da 1 — fanno fallire gli spec), StyLua, EmmyLua e `luacheck` a 0 errori e 0 warning nei file toccati, `run_engine_tests.sh` `RESULT: ok`.

**Scelte**
- **Candidate per tipo: modulo globale `LotsGM`** (`lots_gm.lua`, ambito `"global"`, dopo `PlacesGM`). Dipendono solo dai dati delle unità (`ArmyGM`) e dalla tabella dei tipi (`LotsGM.TYPES`, provvisoria, la sostituirà `TacticTM`): per la regola degli ambiti si calcolano una volta sola, non per team. Fa anche `TypeOf(defId)` (il tipo di un'unità: la prima riga della tabella che combacia, per categoria o per ruolo, solo unità mobili) e `Candidates(labDefId, tipo)` (def ID ordinati per `metalCost`, a pari costo per def ID; per ogni fabbrica di `ArmyGM`, non solo i sei lab). `Init` 1,4 ms (con la sonda di stampa).
- **Conto delle unità in `LabsTM`, non da `BuildersTM`**: il compito dice «vivi di `BuildersTM`», ma `UnitHandler` è l'ultimo dei moduli, quindi quando `LabsTM` sente `UnitCreated` di un costruttore il suo `BuildersB` non esiste ancora e `#LIST` è indietro di uno (si ordinerebbe un costruttore di troppo). `LabsTM` tiene `COUNT[tipo]` (unità del team vive o nel lab, da `UnitCreated`/`UnitDead`, più quelle già presenti all'`Init` con `GetTeamUnits`) e `QUEUED[tipo]` (ordinate, non ancora entrate). `nextBatch` chiede un `builder` finché `COUNT + QUEUED < WANTS.builder`. Il comandante non è del tipo `builder` (categoria `commander`), quindi non conta. `LabsTM:Alive(tipo)` è pubblica per `TacticTM`.
- **Un lotto = un'unità sola ripetuta N volte** (la scelta di `pick` si fa una volta per lotto), un solo `GiveOrder` `"2-1"` con N comandi di costruzione. `FactoryCAI` del fork: i comandi di costruzione vanno sempre in coda (`commandQue.push_back`), anche senza shift, quindi nessuna opzione; il MOVE senza shift sostituisce la coda dei comandi delle unità nuove (`newUnitCommands`), cioè è il rally point, dato una volta sola.
- **Rally point** (`LabsB:rally`): al centro del corridoio davanti alla porta, cioè a `PlacesGM.CORRIDOR / 2` (16 elmi) oltre l'impronta del lab, sul lato della porta secondo `GetUnitBuildFacing` (oggi sempre sud: `z + 4·zsize + 16`).
- **Lotto nuovo** (tutto a eventi, niente `Update`): ogni lotto ha `entered` e `out`; quando `out ≥ size − 1` (lotto da 1: quando `entered ≥ 1`) e il lotto è l'ultimo del lab, una volta sola (`chained`) si chiede il successivo. Un'unità morta in produzione conta come uscita (`UnitDead` con l'unità ancora in `MADE`). Lab morto: i lotti spariscono, `QUEUED` si corregge, le unità che stavano uscendo non fanno più nulla.
- **Lab fermo** (`LabsB:OwnerIdle` → `LabsTM:Idle`): non costruito → niente; «niente da chiedere» (atteso) → niente riga, solo il contatore `expected`; entro `ORDER_GRACE = 30` frame dall'ultimo ordine → `[SGO idle] lab … reason=order on its way`; altrimenti `queue lost` (lotti in testa ma il lab è fermo) o `no batch`: si azzerano i lotti e si chiede di nuovo. Per il «niente da chiedere» c'è **una riga a parte**, una volta per lab: `[SGO lab] team=… unit=… name=… frame=… nothing to ask (wants -)`. **Limite noto**: senza `Update`, un primo ordine perso dal relay con un `UnitIdle` arrivato prima dell'ordine non si scoprirebbe (il relay oggi ha 0 ordini rifiutati).
- **Provvisorio, segnato `TEMPORARY`**: `WANTS`, `nextBatch`, `pick` (50 % del metallo → la più cara, altrimenti la più economica), `LotsGM.TYPES`. `BATCH` è dato.
- **Righe di misura**: `STATS` (interruttore in cima a `labs_tm.lua`, `STATS_FRAMES = 1800`): `[SGO labs] team= frame= labs= asked=<tipo=n,…> out=… alive=… first= stalls= stall_frames= stall_max= idle= expected= in_flight= lost=`. Escono insieme agli eventi del team (nessun `Update`): se non succede niente non c'è riga. `first` = frame dall'ordine del primo lotto al primo `UnitCreated`; `stalls`/`stall_frames`/`stall_max` = lo stesso per un lotto ordinato a un lab **vuoto** dopo il primo (se il lotto nuovo arriva in tempo, non c'è mai).
- **Fuori dallo scopo**: `map_gm_spec.lua` (stub di `GetTeamUnits`: avvia tutto SGO sotto `shard_null`, senza dava 53 errori, come in T45) e `spec/support/sgo_team.lua` (`armck` ora categoria `con`, sette unità di `armlab` con costo, ruolo o categoria, `GetTeamUnits`, metallo, `loadLabs`).

**Tabella delle candidate sui dati veri** (sonda in partita, `ArmyGM` vero, costi del gioco): **nessuna differenza** con la tabella del compito per `armlab`, `corlab` e `leglab` (stesse unità, stessi costi, stesso ordine; `corlab` senza `scout` e senza `heavy`; `leglab` senza `scout`). Lo spec `lots_gm_spec.lua` usa i ruoli veri di `army_lists.lua` e le categorie date (`con`, `rez`, `antiair`) sulle unità della tabella. I tre lab di veicoli (non nel compito, solo informazione):

| Tipo | `armvp` | `corvp` | `legvp` |
| --- | --- | --- | --- |
| builder | armcv 135, **armbeaver 150** | corcv 145, **cormuskrat 170** | legcv 125, **legotter 150** |
| rez | — | — | — |
| scout | armfav 31 | corfav 26 | legscout 23 |
| light | armflash 110 | corgator 120 | leghades 65, leghelios 160 |
| medium | armart 135, armstump 225 | corwolv 170, corraid 235 | legbar 250, leggat 300 |
| heavy | armjanus 240 | corlevlr 220 | — |
| antiair | armsam 150 | cormist 155 | legrail 240 |

Con la regola del 50 % un `*vp` ricco sceglierebbe il costruttore anfibio (il più caro del tipo `builder`): da vedere con `TacticTM`.

**Partita 1** (5 minuti, `i_3sgo_ffa.txt`, Comet, `STATS` acceso): 0 errori `[AI Loader]`, relay 155 messaggi, 211 ordini, **0 rifiutati**; righe d'errore solo quelle dell'headless.

| | team 0 arm | team 1 cor | team 2 leg |
| --- | --- | --- | --- |
| lab finito | prima del frame 1800 | prima del frame 1800 | prima del frame 1800 |
| costruttori dal lab al min 5 (uscite / vivi) | 10 / 10 | 10 / 10 | 10 / 10 |
| lotti chiesti (builder) | 10 | 10 | 10 |
| `first` (ordine → prima unità) | 28 frame | 132 | 3 |
| **frame fermi del lab fra un lotto e l'altro** (`stalls`/`stall_frames`) | **0 / 0** | **0 / 0** | **0 / 0** |
| righe `[SGO idle] lab` | 0 | 0 | 0 |
| fermi attesi (niente da chiedere) | 1 | 1 | 1 |
| mex / unità al min 5 | 17 / 41 | 14 / 35 | 14 / 36 |

(T46: mex 16 / 14 / 17, unità 40 / 36 / 40: stesso ordine di grandezza.) Il decimo costruttore esce prima del minuto 5 e il lab si ferma con la riga «nothing to ask» (frame 7618, 7917, 7947). L'`UnitIdle` del lab non arriva alla fine della costruzione: l'unico fermo del lab è quello atteso a fine lotti. **`Init` di SGO in tutto circa 1,94 s**: `BuildGM` 1213, `MapGM` 562, `PlacesGM` 135, `ArmyGM` 18, `GridGM` 3,5, `LotsGM` 1,4, il resto sotto 1 ms (T46: 1,9 s). Eventi: `LabsTM` 1,2 ms in tutto in 430 chiamate, `LabsB` 2,1 ms in 23 580 chiamate. Heap 25,3 MB a fine partita. La `first` di 132 frame del `corlab` (4,4 s fra l'ordine e il primo `UnitCreated`) si è ripetuta uguale nelle due partite: non so la causa (il resto della coda è puntuale); non è un fermo fra lotti.

**Partita 2** (5 minuti, solo per provare i lotti da più unità sul vero: `WANTS = { builder = 3, light = 15, medium = 6 }` temporaneo, `STATS_FRAMES = 900`): 0 errori. Team 2: 3 lotti `light` da 5 (15 uscite) e 2 `medium` da 3 (6 uscite) al frame 8129, poi «nothing to ask»; team 0 e 1 con gli stessi lotti in corso. **`stalls = 0` per tutti**: il lotto nuovo arriva sempre alla penultima uscita, il lab non si ferma mai. Nessuna riga `[SGO idle] lab`.

**Non fatto / domande**
- Il comandante non aiuta il lab (compito: `BuildersTM` con `EconomyTM`): con il metallo a 0 al minuto 2-3 il ritmo dei costruttori è quello del lab da solo (circa uno ogni 20 s in partita).
- Domanda: la `first` lunga del `corlab` merita un'indagine (per esempio se il comandante sta sulla porta)? Non l'ho fatta perché il compito non la chiede.
- Domanda: nei lab di veicoli il tipo `builder` comprende l'anfibio (categoria `con`, come aveva visto il coordinatore): va bene lasciarlo a `TacticTM`?

### T46 (agente locale, 4 dicembre 2026) — verificato dal coordinatore

**Fatto**: i punti 1-4, in tre commit: `292875c695` «SGO MapGM: …», `497d99c1f7` «SGO PlacesGM: …», `f507325740` «SGO DebugGM: …». Il loader, STAI, `Shard/` e `shard_runtime/` non toccati: il comando sta tutto dentro `SGO/`. Sonde e gadget di prova temporanei, tolti. Controlli: `lx test` nei due ordini (3353 ok, 0 falliti; normale e `--shuffle`), StyLua, EmmyLua e `luacheck` a 0 errori e 0 warning nei file toccati, `run_engine_tests.sh` `RESULT: ok`.

**1. Bordi di `MapGM`.** `Toolbox.Corner(v, w, sideX, sideZ)` e `Toolbox.ReadCorners(…)` (l'ex `BuildGM:readCorners`, con una base d'indice) sono l'unico posto della correzione; `BuildGM:corner` e `readCorners` li chiamano, e `MapGM` li usa nella passata (`scanSquares`) e in `squarePasses`. Le altre letture di `MapGM` non toccano il bordo (`cellGround` e `cellPoints` stanno dentro le celle).
- **Prova in engine, 7 mappe** (Isthmus, Comet, Altair, Death Valley, Glacier Pass, Great Divide, All That Glitters), ultima riga e colonna di quadretti (895-3071 per classe), 7 classi, `TestMoveOrder` con solo il terreno (`true, false, true`): **0 differenze fra `squarePasses` e l'engine, 0 fra `ComponentAt` e l'engine, 0 fra regola vecchia e nuova.** Su queste mappe l'interpolazione del bordo non cambia mai la risposta, quindi reti e `passable` non cambiano in nessun quadretto (nemmeno quelli del bordo): niente da vedere nelle reti.
- Con `TestMoveOrder` con gli oggetti (`true, true, true`, come `PathGM:isFree`) Altair dà 2 quadretti diversi sul bordo (`qx=511`, `qz=413-414`, classi bot e spider): è un oggetto, non il terreno; vecchia e nuova regola sbagliano uguale.
- **Spec che fallisce senza la correzione**: `map_gm_spec.lua`, «reads the last row and column of corners where the engine holds them…» (angoli a −40 e ultima colonna a −19: la lettura stretta dà −21,6 e un veicolo, profondità 20, non passa). Il mondo finto di `map_gm_spec.lua` ora stringe e interpola come l'engine (`groundHeight`); `build_gm_spec.lua` solo `shard_include`.

**2. Posti nell'ambito globale.** Nuovo modulo `PlacesGM` (`places_gm.lua`, ambito `"global"`, dopo `BuildGM` in `modules.lua`): file a sé perché `BuildGM` resta solo terreno (e ha già 800 righe) mentre i posti dipendono anche da `MapGM` (spot) e `ArmyGM` (impronte). Fa i posti di **tutte le celle** per lab e solare di tutte e tre le fazioni nell'`Init`. Dentro: `Places`, `HalfOf`, `CornerOf`, `makePlaces`, `onSpot`, `SPOT_CLEAR`; `IsClear`/`Fill` stanno in `Toolbox` (le usano anche i quadretti del flood di `BuildingsTM`, che ha due sottili involucri). Costanti `CORRIDOR`, `SQUARE`, `FACING`, `ROLES` su `PlacesGM`. In `BuildingsTM` restano **lo stato per team** (`CELL.STATE`, prenotati, presi, ordini falliti, flood). Stessi posti di prima (gli spec di `buildings_tm_spec.lua` non sono cambiati nei numeri); spec nuovi: «for every cell, once» e «are shared by the teams».

| `Init` | prima (T45, per team, 3 team) | dopo |
| --- | --- | --- |
| Comet, posti | 9,5-11,8 ms e 54-59 KB per team (circa 32 ms e 171 KB in tutto) | `PlacesGM` 130 ms e 306 KB **una volta**; `BuildingsTM` 0,02 ms e 20 KB per team |
| Isthmus, posti | — | `PlacesGM` 319 ms e 663 KB una volta |

Con tre team costa circa 100 ms in più su Comet (ma fisso, non cresce con i team), sul totale d'`Init` di SGO circa 1,9 s su Comet (T45: 1,8 s; `BuildGM` 1185, `MapGM` 550, `PlacesGM` 130, `ArmyGM` 18 ms).

**3. Comando in chat.** Nuovo modulo globale `DebugGM` (`debug_gm.lua`), **senza toccare il loader**: l'ambiente dell'AI vede `gadgetHandler` (il `gh` del gadget, via `gadget`) e `DebugGM:Init` chiama `gadgetHandler:AddChatAction`. Una variabile `REGISTER_COMMAND` in testa al file (ora `true`) decide se il comando si registra. Ogni modulo con `drawDebug` ha ora anche `self.drawChannels = { CHANNEL }` (`MapGM`: la lista 1…11); spegnere cancella quei canali, accendere chiama subito `DrawDebug()`. Spento non costa niente (nessun codice nuovo nei percorsi per frame). Funziona in partita headless (frame 300-350: righe nell'infolog).
- Comandi (`/luarules …`; nome del modulo senza distinzione di maiuscole, tutti gli oggetti di quel modulo di ogni team/ally):
  - `sgodebug`: elenca i moduli con disegni (oggi AlliesAM, BlobsAM, BuildingsTM, ControlAM, CoverAM, DamageAM, EcoAM, EnemyAM, MapGM, ScoutedAM, TerritoryAM, ThreatAM);
  - `sgodebug <modulo>`: inverte; `sgodebug <modulo> on|off`: imposta;
  - `sgodebug off`: spegne tutto.
- Risposte: `[SGO debug] threatam on (3 objects)`, `[SGO debug] all the drawings off`, `[SGO debug] no module 'nada' with drawings; …`. I disegni si vedono solo con il widget «Shard Help: Draw and timer» acceso.
- Spec: `debug_gm_spec.lua` (registrazione con e senza `gadgetHandler`, lista, on/off, inversione, tutti i team, `off`, errori).

**4. Partita** (5 minuti, `i_3sgo_ffa.txt`, Comet): `[AI Loader]` 0 errori, righe d'errore solo quelle dell'headless (shader, atlante, `AdvSky`). Al minuto 5 (frame 9000): mex 16 / 14 / 17, unità 40 / 36 / 40, 1 fabbrica per team già dal minuto 1; metallo prodotto / speso 3863 / 4083, 3089 / 3763, 3424 / 3930 (T45: 3025 / 3691, 3132 / 3824, 3583 / 4028): stesso ordine di grandezza. Non ho rifatto le tabelle di lab/solari (T45) con una sonda. Domanda: `REGISTER_COMMAND` a `true` va bene come valore di partenza?

### T45 (agente locale, 3 dicembre 2026) — verificato dal coordinatore (`map_gm_spec.lua` toccato fuori dallo scopo: accettato, serviva perché l'avvio di SGO sotto `shard_null` non desse errori)

**Fatto**: i punti 1-5, in quattro commit: `c45a617df3` «SGO BuildingsTM: …» (con `faction_lists.lua`), `0f14fd6e67` «SGO BuildersTM: …», `1300a02dcf` «SGO BuildersB: …» (con gli spec e l'impalcatura `spec/support/sgo_team.lua`, che carica tutti e tre i file), `399c775c72` «SGO: register …» (`modules.lua`, `ai.lua`, `behaviours.lua`, startscript `i_3sgo_ffa.txt`). STAI, `Shard/` e `shard_runtime/` non toccati. Sonda e gadget di prova temporanei, tolti. `STATS` e `MEASURE` spenti. **Fuori dallo scopo**: `map_gm_spec.lua`, che avvia tutto SGO sotto `shard_null`. Ha avuto lo stub di `GetTeamStartPosition` e `BuildersTM` nell'elenco dello scheduler; senza, 52 errori. **`Init` di SGO in tutto circa 1,8 s su Comet** (sotto i 10 s).

**Scelte**
- **Celle** (`BuildingsTM`):
  - Una cella si apre per un ruolo quando non ne resta una aperta con un posto libero.
  - Il lab va nella cella del nucleo T1 di `EcoAM`, se ci sta; altrimenti entro 2 celle dalla partenza.
  - I solari vanno entro 2 celle dalla partenza o entro 1 dal lab.
  - Fra le candidate vince la più vicina al «punto della base», cioè la media fra la partenza e i nostri mex entro 600 elmo (quelli del comandante); a pari distanza vince il `LabScore` più alto.
  - Una cella si apre solo se rispetta tutte queste condizioni: `EcoAM` non la dà a un altro team; minaccia 0; stessa rete della partenza; ha posti.
  - Il lab guarda a sud e i suoi posti partono dalla riga sud: la porta dà sul corridoio.
- **Posti**: nell'`Init`, per le celle entro 4 dalla partenza e per solare e lab di tutte e tre le fazioni (10-12 ms e 60 KB per team); le altre celle si calcolano alla prima domanda. I centri di `SitesIn` sono presi riga per riga se non si sovrappongono ai già presi, con l'impronta dentro il blocco e fuori dagli spot. Un posto è un numero: `cella·256 + n`; un mex è `−spot`.
- **Occupazione**: stato per posto (0 libero, ID dell'edificio, −ID del costruttore che l'ha prenotato), aggiornato dagli eventi. Prima di dare un posto valgono anche due controlli:
  - `TestBuildOrder` ≠ 0;
  - nessun ordine fallito lì negli ultimi 900 frame.

  `AlliesAM` ha solo il metallo per cella, non gli edifici: gli edifici alleati li vedono `TestBuildOrder` e il test anti-intrappolamento (`GetUnitsInRectangle`). In FFA non ci sono alleati: questa parte non è provata in partita.
- **Anti-intrappolamento**: solo se nel blocco c'è una nostra unità mobile.
  1. Si segnano i quadretti da 16 elmo occupati dagli edifici della cella, dai posti prenotati e dal posto nuovo.
  2. Un flood a 4 vicini parte dal corridoio, con la misura della più grande delle nostre unità lì.
  3. Ogni nostra unità deve arrivarci; un'unità che sta su un'impronta conta se un quadretto raggiunto è entro 4 (l'engine la sposta con `BuggerOffRectangle`).

  **Costo misurato: circa 0,1 ms per flood**; in partita 2, 1 e 6 flood, 0 posti saltati.
- **Strada per i mex**: gli spot vengono ordinati in linea d'aria e filtrati con `Reachable`; sui 3 più vicini decide la lunghezza di `PathGM:Path`. **Circa 65 µs per percorso.** La strada ha cambiato la scelta 26, 38 e 42 volte su circa 40 mex per team.
- **Aiuto con GUARD, non REPAIR**: REPAIR finisce con l'edificio e il costruttore va idle prima che l'evento gli dia il lavoro successivo; GUARD non finisce mai, quindi il lavoro dopo viene solo dagli eventi. Sul lab, GUARD aiuta anche la produzione; il lab si aiuta solo mentre costruisce.
- **Ordini falliti** (fork `RecoilEngine`, `BuilderCAI`):
  - Un ordine di costruzione su un posto bloccato viene scartato in silenzio in `GiveCommandReal`: nessun evento.
  - Se il posto si blocca durante l'ordine, `StopMoveAndFinishCommand` manda `UnitCmdDone` e poi `UnitIdle`.
  - Un ordine su una nanoframe esistente diventa una riparazione.

  Il framework non passa `UnitCmdDone` né `UnitMoveFailed`. Perciò `BuildersTM` controlla nei suoi turni, dopo 30 frame dall'ordine, il comando corrente (`GetUnitCurrentCommand`, che non alloca):
  - senza comando, o con un comando diverso dalla costruzione e da MOVE: ordine fallito, posto liberato e lavoro nuovo;
  - fermo sul proprio edificio: GUARD sull'edificio.
- **Prima partita** (3 minuti): il lab non arrivava, perché il comandante aveva solo 2 spot entro 600 elmo e non arrivava mai a 3 mex. Ora il lab parte anche quando il comandante non ha più spot vicini.
- **Fazioni**: senza l'opzione Legion le unità `leg*` non esistono (`gamedata/unitdefs.lua:47`). Il controllo di `FactionLists` salta quindi una fazione il cui comandante non c'è; altrimenti ogni partita senza Legion avrebbe dato un warning. Lo spec fallisce senza questa correzione.

**Partita** (terza e ultima, 10 minuti, `i_3sgo_ffa.txt`, Comet Catcher; team 0 arm, 1 cor, 2 leg). Le prime due partite (3 e 6 minuti) sono servite per la correzione del lab e per le misure.

| | team 0 arm | team 1 cor | team 2 leg |
| --- | --- | --- | --- |
| lab finito | 0:57 (frame 1703) | 0:53 (1596) | 0:58 (1732) |
| mex al min 5 (finiti + promessi) | 11 + 9 | 12 + 10 | 15 + 10 |
| solari al min 5 | 9 + 2 | 10 + 1 | 12 + 1 |
| mex al min 10 | 23 + 0 | 31 + 0 | 26 + 0 |
| solari al min 10 | 32 + 1 | 32 + 1 | 32 + 1 |
| costruttori vivi (con il comandante) | 11 | 11 | 11 |
| al lavoro al min 5 / 10 | 11 / 3 | 11 / 1 | 11 / 11 |
| in attesa senza lavoro al min 10 | 8 | 10 | 0 |
| ordini falliti | 15 | 8 | 18 |
| intrappolati | nessuno | nessuno | nessuno |
| metallo prodotto / speso al min 5 | 3025 / 3691 | 3132 / 3824 | 3583 / 4028 |
| metallo prodotto / speso al min 10 | 17 562 / 7737 | 21 952 / 8020 | 20 537 / 7699 |
| metallo in deposito al min 10 | 2248 | 2650 | 2398 |
| energia prodotta / spesa al min 10 | 200 311 / 49 842 | 202 492 / 61 180 | 200 248 / 55 331 |

- **Righe `[SGO idle]`**:

  | | team 0 | team 1 | team 2 |
  | --- | --- | --- | --- |
  | «order on its way» | 26 (15 del comandante) | 37 (25 del comandante) | 32 (19 del comandante) |
  | «job mex stopped, the place is blocked» | 15 | 8 | 18 |
  | «no job» | 1 | 0 | 1 |

  - «Order on its way»: il costruttore finisce l'edificio e va idle nei pochi frame in cui l'ordine successivo è ancora nel relay; è innocuo.
  - «Place is blocked»: sono tutti ordini mex, e coincidono con gli ordini falliti; arrivano dal minuto 5 in poi, quando gli spot sono contesi fra i team. Ipotesi **non verificata**: un altro team ha costruito sullo spot fra la scelta e l'arrivo, prima che `EcoAM:SpotState` lo sapesse.
- **Errori**: `[AI Loader] error lines: 0`. Le 8 righe d'errore dello script sono dell'engine e dei widget headless al frame −1 (shader, `gui_pip`), come nelle partite di T44.
- **Tempi** (`[Shard timer summary]`, tre team insieme):

  | | chiamate | media | massimo | somma |
  | --- | --- | --- | --- | --- |
  | `BuildersTM` | 2856 | 0,130 ms | 4,5 ms | 370 ms |
  | `BuildingsTM` (solo eventi e `Init`, non è nello scheduler) | 853 | 0,040 ms | 11,9 ms, che è l'`Init` | 34 ms |
  | `BuildersB` | 445 569 | 0,000 ms | 0,6 ms | 63 ms |

  - `BuildingsTM`, `Init` per team: 11,9 e 10,4 ms (il terzo sotto i 10 ms, non scritto).
  - **`Init` di SGO**: `BuildGM` 1181 ms, `MapGM` 545 ms, `ArmyGM` 18 ms, `GridGM` 3,5 ms, `PathGM` 0,2 ms, `BuildingsTM` circa 11 ms per team.
  - Memoria per frame (`[AI Loader]`): media da 0,05 KB al minuto 2 a 0,48 KB al minuto 7, poi 0,25 KB; heap da 24 a 27 MB. Non indagata.
- **Cosa si vede**:
  - Dal minuto 8-9 i team 0 e 1 non hanno più spot liberi, raggiungibili e senza minaccia. I costruttori aspettano, perché l'unica costruzione da aiutare è il solare del comandante, che passa molto tempo a camminare verso celle sempre più lontane.
  - Il comandante fa solari quando non ha altro (la regola provvisoria lo vuole): 32 solari, con l'energia prodotta 4 volte quella spesa e il deposito pieno. Il metallo resta in gran parte non speso.
  - Per confronto con il riferimento dell'utente: niente T2, come previsto dallo scopo.

**Schizzo della base del team 0 al minuto 10** (frame 17990; 1 carattere = 32 elmo; x da 256 a sinistra, z a sinistra di ogni riga).
- Legenda:
  - celle: `:` corridoio di una cella aperta, `.` blocco libero, `X` partenza;
  - nostri edifici: `S` solare, `L` lab, `M` mex, minuscole se in costruzione;
  - nostre unità: `C` comandante, `b` costruttore.
- Celle aperte, nell'ordine: solar@768,512, lab@768,768, solar@512,768, solar@512,512, solar@768,1024, solar@1024,768, solar@512,1024, solar@1024,512, solar@256,768, solar@768,256, solar@256,512.

```
  256 |                ::::::::     MM |
  288 |                :...SSS:     MM |
  320 |                :...SSS:        |
  352 |                :...SSS:        |
  384 |                :...SSS:        |
  416 |                :...SSS:        |
  448 |                :...SSS:        |
  480 |                ::b:::::        |
  512 |:::::::C::bbbb::::::::::::::::::|
  544 |:SSSsss::SSSSSS::....SSS:SSSSSS:|
  576 |:SSSsss::SSSSSS::..MMSSS:SSSSSS:|
  608 |:SSSsss::SSSSSS::..MMSSS:SSSSSS:|
  640 |:......::SSSSSS::SSS.SSS:SSSSSS:|
  672 |:......::SSSSSS::SSS.SSS:SSSSSS:|
  704 |:......::SSSSSS::SSS.SSS:SSSSSS:|
  736 |::::::::::::::::::::::::::::::::|
  768 |::::::::::::::::::::::::::::::::|
  800 |:SSSSSS::SSSSSS::X.....::SSSSSS:|
  832 |:SSSSSS::SSSSSS::......::SSSSSS:|
  864 |:SSSSSS::SSSSSS::......::SSSSSS:|
  896 |:SSSSSS::......::...LLL::SSSSSS:|
  928 |:SSSSSS::..MM..::...LLL::SSSSSS:|
  960 |:SSSSSS::..MM..::...LLL::SSSSSS:|
  992 |::::::::::::::::::::::::::::::::|
 1024 |        ::::::::::::::::        |
 1056 |        :SSSSSS::SSSSSS:        |
 1088 |        :SSSSSS::SSSSSS:        |
 1120 |        :SSSSSS::SSSSSS:        |
 1152 |        :SSSSSS::SSS.SSS        |
 1184 |        :SSSSSS::SSS.SSS        |
 1216 |        :SSSSSS::SSS.SSS        |
 1248 |        ::::::::::::::::        |
```

- Ogni cella ha 4 solari in due file (80 elmo l'uno nel blocco da 192); le celle con uno spot ne hanno meno e lasciano libero il mex.
- Il lab è nell'angolo sud-est della sua cella, con la porta sul corridoio sud; il resto del blocco è libero per le future nano.
- Comandante e costruttori stanno nei corridoi; nessuno è chiuso in un blocco.
- Lo spazio di un carattere fra due solari (`SSS.SSS`) è un arrotondamento del disegno: un solare è 2,5 caratteri.

**Spec**:
- `buildings_tm_spec.lua`: 24 prove. Posti in fila senza buchi (anche con centri scartati dal terreno); lab dalla riga sud; celle aperte e scelte; prenotazione e liberazione (creato, finito, morto, fallito); anti-intrappolamento; corridoio; spot (preso, fuori portata, minaccia, non libero per `EcoAM`).
- `builders_tm_spec.lua`: 22 prove. Liste delle fazioni; regola provvisoria; chi va dove (strada, uscita dal blocco, aiuto, attesa); eventi; ordini falliti e fermi; idle senza lavoro con il motivo; ordine del lab.
- Senza il test anti-intrappolamento falliscono 2 prove; senza il controllo per fazione, altre 2.

**Controlli**:
- `lx test`: 3343 successi, 0 fallimenti, 1 pending di prima, nei due ordini (`SPEC_ORDER=reverse`; `.emmyrc.json` ripristinato).
- StyLua: pulito.
- `luacheck` 1.2.0: 0 warning e 0 errori.
- EmmyLua: 0 errori e 0 warning nei file di SGO.
- `run_engine_tests.sh`: `RESULT: ok`.

**Domande**
1. I posti dipendono solo da terreno e spot, ma oggi li calcola ogni team (10-12 ms e 60 KB a testa). Vanno nell'ambito globale (decisione 1)? Lo stato dei posti resta per team.
2. Il comandante fa solari quando non ha altro: in 10 minuti 32 solari e un'energia 4 volte quella spesa. Lo lascio alla regola provvisoria fino a `EconomyTM`, o metto un tetto (per esempio niente solari con il deposito pieno)?
3. Ordini mex falliti su spot contesi (8-18 per team): va bene così (posto liberato, lavoro nuovo), o `EcoAM` deve sapere prima dei mex nemici in costruzione?
4. La memoria per frame cresce con l'attività (fino a 0,48 KB/frame): la indago in un compito a parte?

### T44 (agente locale, 3 dicembre 2026) — verificato dal coordinatore

**Fatto**: i punti 1-5, in un commit (`SGO BuildGM: …`, con la registrazione in `modules.lua` e lo spec). STAI, `Shard/`, `shard_runtime/` e `BUILDABLE` di `MapGM` non toccati; sonde e gadget di prova temporanei, tolti. **`Init` di SGO in tutto circa 5,2 s su Isthmus** (sotto i 10 s; `BuildGM` 3,5 s, `MapGM` 1,7 s) e 1,8-2,4 s su Comet. **Contro `TestBuildOrder`: 0 differenze di terreno su 20,6 milioni di centri di 7 mappe.**

**La regola** (dai sorgenti di `RecoilEngine` upstream, `GameHelper.cpp`, `Ground.cpp`, `ReadMap.cpp`): coincide con quella del coordinatore, con questi dettagli.
- L'altezza al centro di un quadretto (`centerHeightMap`) è proprio la media dei 4 angoli (`UpdateCenterHeightmap`); `GetBuildHeight` usa il quadretto **in alto a sinistra del vertice del centro**, la cui altezza centrale è quindi la stessa media. Il limite di `h` è `[max angolo − maxHeightDif, min angolo + maxHeightDif]` (+0,01 / −0,01), solo se l'intervallo non è vuoto; i limiti della mappa (`GetCurrMin/MaxHeight`) non cambiano mai il risultato.
- Il centro è sempre su un vertice; l'impronta **parte sempre da un quadretto pari e ha lato pari**: è una finestra di blocchi da 16 elmo.
- Senza `levelGround`: `h` = altezza al vertice del centro (per i galleggianti `max(0, ·)`, con il livello dell'acqua a 0).
- `Spring.GetGroundHeight` sull'ultima riga e colonna di vertici legge 1 elmo dentro (`maxxpos = mapx·8 − 1`): interpola. L'angolo vero si ricava dal triangolo (`/0,875`; l'angolo della mappa da `/0,75`). Vale anche per `MapGM` (T39), che legge lì senza correzione: non l'ho toccato.
- `buildingMask`: nessun getter Lua (solo `SetSquareBuildingMask`, synced), non è in `UnitDefs`; BAR non la usa (né unità né gadget). Una mappa che la imposta darebbe differenze: non controllata.
- `TestBuildOrder` restituisce 2 per gli oggetti della mappa reclamabili e 1 per le unità mobili: per lui bloccano solo gli oggetti non reclamabili, gli edifici e `yardmapStatusEffectsMap`.

**Codice** (`build_gm.lua`, `BuildGM`, globale, dopo `MapGM`)
- **Classi**: unità immobili di arm, cor, leg (copie scav escluse) che qualcuno costruisce, raggruppate per impronta, `maxHeightDif`, profondità minima e massima, `floatOnWater`, `waterline`, `levelGround`, `needGeo`. In partita: **187 unità, 81 classi** (leg non entra: nessuno la costruisce senza l'opzione Legion). `CLASS.needGeo` segnato; il terreno si calcola anche per loro. La pendenza ha 4 modi: nessuna (galleggianti tenuti in acqua dalla profondità: i quadretti sotto 0 sono esenti), media degli angoli, punto, galleggiante che può stare a terra (`armeyes`: solo i quadretti sopra 0, via lenta).
- **Finestre**: una per impronta in blocchi e facing (1 se quadrata, 2 se no): 20 in partita. Ogni classe e facing è una voce della sua finestra.
- **Scansione nell'`Init`**: angoli letti una volta, riga per riga (circa 2,4 milioni di `GetGroundHeight` su Isthmus); per riga di blocchi il quadretto più basso e più alto; minimi scorrevoli lungo X (diretti fino a 3 blocchi, van Herk oltre) e lungo Z (van Herk a tratti di `deep` righe, in streaming: anelli di poche righe, niente tabelle grandi quanto la mappa); il massimo come minimo dei negati. Per ogni centro un **codice di un byte** delle voci che ci stanno: dai posti del centro fra i limiti della finestra (profondità da sotto e da sopra, pendenze ordinate), tenuti dal centro prima; la via lenta (regola voce per voce) dove gli angoli del quadretto del centro distano più del `maxHeightDif` minimo (lì il limite di `h` conta) e nella finestra dei galleggianti da terra.
- **Formato**: per finestra e riga di centri una stringa a tratti (3 byte: primo centro su 2 byte, codice); `FITS[codice][voce]`. Letture: ricerca binaria nella riga.
- **Interfaccia**: `BuildGM:ClassOf(defID)` (la classe o nil); `BuildGM:Snap(defID, x, z, facing)` (come `Pos2BuildPos`, per ogni def); `BuildGM:Fits(defID, x, z, facing)` (scatta e legge: solo terreno; falso fuori mappa o senza classe); `BuildGM:SitesIn(defID, i, facing, OUT)` (i centri buoni con il centro dentro la cella `i`, in `OUT` come x, z di fila, coda pulita; quanti); `BuildGM:Height(defID, x, z, facing)` (la `h`, dagli angoli di adesso con 4 `GetGroundHeight`; nil fuori mappa o senza classe). Facing 2 e 3 come 0 e 1.

**Spec** (`build_gm_spec.lua`, 17 prove, circa 7 s): `GridGM` vero, `GetGroundHeight` finto che fa come l'engine (bordo a 1 elmo, triangoli); 13 edifici (anche un galleggiante da terra con `levelGround`, che in BAR non c'è), contro la regola fatta quadretto per quadretto su 6 mappe (piatta, pendii, gradini in diagonale, costa da +40 a −150, bassifondi intorno a 0, rumore), su ogni centro e fuori mappa, facing 0 e 1; ogni classe ci sta e non ci sta da qualche parte; i gradini rendono necessario il limite di `h` (senza la via lenta lo spec fallisce: provato); `Snap` contro `Pos2BuildPos` per ogni dimensione, facing e posizione; `Height`; l'ultima riga e colonna di angoli; `SitesIn` cella per cella; facing 2 e 3; senza edifici.

**Confronto con l'engine** (al frame 1, per ogni centro della griglia da 16 nella mappa e intorno; 11 edifici, i due non quadrati con 2 facing: `armmex`, `armsolar`, `armlab`, `armap`, `armvp` (senza `levelGround`), `armsy` (galleggiante), `armuwmme` (sommerso), `armeyes`, `armfdrag`, `armuwfus` (sommerso non quadrato), `armdrag`):

| mappa | celle | centri confrontati | differenze di terreno | da ostacoli | `Init` `BuildGM` | `Init` `MapGM` | memoria tenuta da `BuildGM` |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Supreme Isthmus v2.1 | 2304 | 7 594 205 | 0 | 0 | 3538 ms | 1658 ms | 1,7 MB |
| Comet Catcher Remake 1.8 | 768 | 2 513 117 | 0 | 0 | 1202-1558 ms | 546-874 ms | 0,7 MB |
| Altair Crossing V4.1 | 256 | 827 613 | 0 | 0 | 423-1067 ms | 199 ms | 0,4 MB |
| Death Valley v1.0.1 | 672 | 2 196 701 | 0 | 0 | 1119 ms | 492 ms | 0,8 MB |
| Glacier Pass 1.2 | 400 | 1 300 701 | 0 | 0 | 718 ms | 284 ms | 0,8 MB |
| Shallow Straits v1.0.1 (acqua) | 576 | 1 880 285 | 0 | 0 | 964 ms | 421 ms | 0,9 MB |
| Ring Atoll Remake v2.0 (acqua) | 1296 | 4 258 013 | 0 | 0 | 1841 ms | 929 ms | 1,0 MB |

- Gli edifici d'acqua ci stanno davvero da qualche parte (Ring Atoll: `armsy` 145 035 centri, `armuwmme` 153 509, `armuwfus` 136 832; Death Valley e Shallow Straits anche), quindi il confronto li copre.
- `Snap` uguale a `Pos2BuildPos` su tutti i centri; `Height` contro la `y` di `Pos2BuildPos`: scarto massimo 0,00012 elmo (arrotondamenti a 32 bit dell'engine; 0 senza `levelGround`).
- **Ostacoli: 0 differenze**: al frame 1 nessun oggetto non reclamabile e nessun edificio sulle impronte; gli oggetti reclamabili e le unità mobili `TestBuildOrder` non li conta come blocco (vedi sopra). Nessuna mappa con `buildingMask` fra quelle installate che io sappia riconoscere (non si legge).
- I tempi variano fra un avvio e l'altro (Altair 1067 e poi 423 ms, Comet `MapGM` 546-874 ms); `kb` dell'`Init` nelle righe `[Shard timer]`: 11 190 su Isthmus (comprende la spazzatura). Memoria tenuta: misurata nella sonda con `collectgarbage` togliendo le tabelle di `BuildGM`. Tutte le stringhe delle righe: 0,8 MB su Isthmus.

**Numeri per l'utente** (punto 5; celle di `GridGM` con almeno un centro buono, facing sud)

| | celle | lab bot: con un centro buono | di queste `BUILDABLE` > 0 (≥ 0,5) | di queste `BUILDABLE` = 0 | solare: con un centro buono | `BUILDABLE` > 0 / = 0 |
| --- | --- | --- | --- | --- | --- | --- |
| Isthmus | 2304 | 1230 | 781 (670) | 449 | 1193 | 781 / 412 |
| Comet Catcher | 768 | 763 | 666 (603) | 97 | 761 | 666 / 95 |

Nessuna cella con `BUILDABLE` > 0 è senza centro buono. Classi 81, finestre 20, su tutte e due. `Init` di SGO: Isthmus GridGM 11 + ArmyGM 13 + MapGM 1658 + BuildGM 3538 ms (gli altri sotto 10 ms, non scritti dal timer); Comet circa 1,8-2,4 s.

**Controlli**: `lx test` 3297 successi, 0 fallimenti, 1 pending di prima, nei due ordini (`SPEC_ORDER=reverse`; `.emmyrc.json` ripristinato); StyLua pulito; `luacheck` 1.2.0 0 warning e 0 errori; EmmyLua 0 errori e 0 warning nei file di SGO (solo hint, come gli altri moduli); `run_engine_tests.sh` `RESULT: ok`; avvio breve su Comet con il codice finale, `[AI Loader] error lines: 0`.

**Domande**
1. `BuildGM` costa 3,5 s su Isthmus (circa 6 µs per blocco da 16 elmo, 20 finestre). Il grosso è il codice di ogni centro per ogni finestra (circa 120 ns in Lua). Si potrebbe scendere solo togliendo finestre (per esempio calcolare all'`Init` solo le classi che SGO costruisce e le altre alla prima domanda, o in più turni dopo l'`Init`). Va bene così?
2. `BUILDABLE`: sul terreno è sempre più severo di `SitesIn` (nessuna cella `BUILDABLE` > 0 senza centro buono, ma 449 celle di Isthmus e 97 di Comet hanno un posto per il lab bot e `BUILDABLE` = 0). Lo tengo, lo sostituisco con `SitesIn`, o lo tolgo?
3. Gli ostacoli (punto escluso dal compito): se servono in T45, `TestBuildOrder` dice «libero» anche sopra gli oggetti reclamabili; un'occupazione nostra dovrà decidere se contarli.

### T43 (agente locale, 3 dicembre 2026) — verificato dal coordinatore

**Fatto**: i punti 1-3, in un commit (`SGO PathGM: …`, con gli spec). STAI, `Shard/` e `shard_runtime/` non toccati; sonda e gadget di prova temporanei, tolti.

**Codice** (`path_gm.lua`)
- `NearestFree(mtype, allyId, x, z, c, reach, half)` e `Path(mtype, allyId, x1, z1, x2, z2, OUT, COSTS, turnsOnly, half)`; `half` facoltativo (0). Commenti aggiornati.
- `Init`: `TEAMS[allyId]` = i team di ogni alleanza (da `GetTeamList()` raggruppati con `GetTeamAllyTeamID`, non da `GetTeamList(allyId)`: gli spec già simulano questo e non serve toccare i mock). `findLabs(allyId, half)` scorre solo quei team; il rettangolo di ogni lab è allargato di `half` su ogni lato (dopo la rotazione del facing), per `NearestFree`, `isFree` e i waypoint di `leaveLabs`. I lab nemici non sono in `LABS`: calpestabili.
- `PathGM:HalfFootprint(unitDefID)`: `max(xsize, zsize) * 8 / 2`, 0 se la def non c'è (qui, nella classe di `PathGM`; nessun chiamante nel codice oltre agli spec).

**Spec**: `lx test` 3280 successi, 0 fallimenti, 1 pending di prima, nei due ordini (`SPEC_ORDER=reverse`; `.emmyrc.json` ripristinato). Nuovi in `map_gm_spec.lua` (lab del team 1, alleanza 1): lab nemico calpestabile (`NearestFree` dà il punto stesso, anche per `air`), lab alleato evitato; margine 0, 8, 16, 40: il quadretto trovato è fuori dal rettangolo allargato e un punto dentro con reach corto non trova nulla; un waypoint a 12 elmo dal lab resta con `half` 0 e con alleanza nemica, si sposta con `half` 32; `HalfFootprint`. Chiamate di `Path` e `NearestFree` negli spec adattate alla firma. StyLua pulito, `luacheck` 0/0, EmmyLua 0 errori e 0 warning nei file di SGO.

**Partite** (SGO team 3 + STAI team 1 contro 2 BARb, 10 minuti, `[AI Loader] error lines: 0` in tutte e due). Al frame 9000 (minuto 5), dalla partenza del team SGO, `half` della T1 Cortex: `bot` corck 16, `veh` corcv 24; 10 destinazioni al centro di edifici: 3 lab (1 alleato di STAI, 2 nemici di BARb) e 7 mex (alleati e nemici). Tempi: media su 50 ripetizioni per destinazione, µs (`GetTimerMicros`).

| | `NearestFree` trovato | distanza dall'impronta | `Path` | waypoint su lab alleati allargati | `NearestFree` media / max | `Path` media / max |
| --- | --- | --- | --- | --- | --- | --- |
| Isthmus `bot` | 10/10 | lab alleato 20, lab nemici 4 e 0 (punto stesso), mex 4 | 10/10 | 0 | 69 / 191 µs | 164 / 319 µs |
| Isthmus `veh` | 10/10 | lab alleato 28, nemici 4 e 0, mex 4 | 10/10 | 0 | 74 / 242 µs | 162 / 314 µs |
| Comet Catcher `bot` | 10/10 | lab alleato 20, nemici 0 e 4, mex 4 | 10/10 | 0 | 68 / 192 µs | 173 / 252 µs |
| Comet Catcher `veh` | 10/10 | lab alleato 28, nemici 0 e 4, mex 4 | 10/10 | 0 | 74 / 249 µs | 158 / 247 µs |

Il lab alleato (Isthmus `corvp`, Comet Catcher `corlab`, l'unico di STAI al minuto 5) sta a `half` + 4 (il quadretto) dall'impronta: il margine tiene. Dei lab nemici, `corvp` dà 0 (il punto stesso, calpestabile) e `corap` 4 (il `TestMoveOrder` sul centro lo respinge). SGO in queste partite non costruisce (1 unità), quindi nessun lab suo.

### T42 (agente locale, 2 dicembre 2026) — verificato dal coordinatore

**Fatto**: i punti 1-4, in due commit (`SGO MapGM: …`, `SGO PathGM: …` con gli spec). STAI, `Shard/` e `shard_runtime/` non toccati; sonde e gadget di prova temporanei, tolti. `Init` di SGO in tutto circa **1,7 s su Isthmus** e 0,5 s su Death Valley (sotto i 10 s). **Una cosa oltre la lettera del compito, da leggere per prima: spostare i waypoint non bastava, `Path` ora cerca sui pezzi di componente di ogni cella.**

**Perché**: con la sonda sul codice di T41 tutte le varianti di posizione lasciavano `hov` di Isthmus con 5-6 coppie su 19 oltre 1,3 (fino a 2,4). Nei casi cattivi un solo tratto fra due celle vicine (256 elmo) costava all'engine fino a 4700: la componente è la stessa, ma dentro quelle celle è divisa in pezzi che si toccano solo passando lontano. A* sulle celle credeva di poter passare.

**Varianti provate** (Isthmus, frame 1, 20 coppie a caso per classe; lunghezza seguita / percorso diretto: media · massimo · coppie oltre 1,3). Le coppie sono di un generatore mio, non quelle di T41: la prima riga è il codice di T41 rimisurato su di esse.

| ricerca sulle **celle** (T41) | veh (14) | bot (13) | hov (19) |
| --- | --- | --- | --- |
| centro della cella (T41) | 1,070 · 1,15 · 0 | 1,070 · 1,14 · 0 | 1,314 · 2,44 · 6 |
| (a) quadretto vicino alla linea prima → cella dopo | 1,060 · 1,15 · 0 | 1,060 · 1,15 · 0 | 1,313 · 2,42 · 6 |
| (c) centro del tratto attraversato sul bordo | 1,047 · 1,11 · 0 | 1,047 · 1,11 · 0 | 1,296 · 2,33 · 6 |
| punto sul bordo tirato sulla retta, margine 0 quadretti | 1,038 · 1,10 · 0 | 1,041 · 1,12 · 0 | 1,288 · 2,37 · 5 |
| lo stesso, margine 3 | 1,037 · 1,09 · 0 | 1,037 · 1,12 · 0 | 1,288 · 2,36 · 5 |
| lo stesso, margine 6 | 1,036 · 1,09 · 0 | 1,037 · 1,11 · 0 | 1,291 · 2,34 · 5 |
| (b) margine 3, solo dove cambia direzione | 0,996 · 1,03 · 0 | 0,999 · 1,02 · 0 | 1,081 · 1,84 · 2 |

| **scelta**: ricerca sui **pezzi**, punto tirato, margine 3 | veh | bot | hov |
| --- | --- | --- | --- |
| Isthmus, uno per cella | 1,032 · 1,06 · 0 | 1,033 · 1,09 · 0 | 1,038 · 1,08 · 0 |
| Isthmus, solo svolte | 1,024 · 1,06 · 0 | 1,019 · 1,06 · 0 | 1,029 · 1,07 · 0 |
| Death Valley, uno per cella | 1,030 · 1,08 · 0 | 1,034 · 1,10 · 0 | 1,044 · 1,22 · 0 |
| Death Valley, solo svolte | 1,022 · 1,07 · 0 | 1,026 · 1,08 · 0 | 1,028 · 1,13 · 0 |

Obiettivo raggiunto: media 1,02-1,04, **nessun caso oltre 1,3**. Un solo tratto su circa 1950 (uno per cella) non arriva entro 64 elmo (Isthmus `bot`).

**Codice**
- `MapGM`, nell'`Init`, dentro la passata di T39: i **pezzi** (quadretti che passano e si toccano per un lato senza uscire dalla cella), numerati cella per cella, il più grande per primo. `CLASS.CELL`, `COMP`, `SPOT` (quadretto più vicino al centro), `FIRST_NODE`, `PARTS`, `PORTALS[a][b]` (tratti di bordo dove ci sono tutti e due), `NEAR` (passi dritti, poi diagonali attraverso un pezzo di lato). `RUNS` ora tiene i tratti dei pezzi dopo il primo (al posto di quelli delle componenti dopo la principale). Nuova `PartAt(mtype, x, z)`.
- `PointIn` (punto 2): solo letture di `SPOT`, nessuna chiamata all'engine; stesso risultato della ricerca a forza dello spec di T41. Via la spirale.
- `PathGM:AStar(NEAR, from, to, COSTS, CELL)`: **firma cambiata**, è un A* su un grafo qualsiasi (nodi = celle se `CELL` è nil), senza più chiamate a `LinkedBy`. `Dijkstra` e `ControlAM` invariati.
- `PathGM:Path(..., OUT, COSTS, turnsOnly)`: A* sui pezzi; il waypoint di una cella è il quadretto appena dentro il bordo da cui il percorso entra, nel punto tirato sulla retta fra i passaggi prima e dopo (4 giri), a 3 quadretti dai capi del tratto. `turnsOnly` (di default falso: uno per cella) tiene solo i waypoint che servono perché la spezzata passi entro 32 elmo da quelli tolti. `air` come prima.
- **Lab** (punto 3): impronta di ogni unità `isFactory` di ogni team (`GetTeamUnitsByDefs`, con il facing), letta a ogni `Path` e `NearestFree`; i quadretti con il centro dentro non vanno bene; un waypoint di `Path` lì dentro si sposta sul quadretto libero più vicino della stessa cella (se c'è). Le def dei lab e i team si leggono nell'`Init`.

**Spec**: `lx test` 3276 successi, 0 fallimenti, 1 pending di prima, nei due ordini (`.emmyrc.json` ripristinato). Nuovi, in `map_gm_spec.lua`: pezzi, `PartAt`, passi dritti e diagonali contro un flood dentro ogni cella (2 mappe a caso); sulle 4 mappe a caso ogni waypoint di `Path` sulla componente, in una cella collegata (`LinkedBy`) e in un pezzo a un passo dal precedente, anche con `turnsOnly`; A* sui pezzi lungo quanto il riferimento; una componente tagliata dentro una cella (il percorso ci gira intorno); `turnsOnly` su un rettilineo; `NearestFree` e `Path` con un lab finto (anche girato a est). `path_gm_spec.lua` adattato alla firma di `AStar`. `spec/support/sgo_ally.lua`: aggiunto `UnitDefs = {}`. Il file di spec di `MapGM` va da circa 12 a 24 s.

**Controlli**: StyLua pulito; `luacheck` 1.2.0 0 warning e 0 errori; EmmyLua 0 errori e 0 warning nei file di SGO; `run_engine_tests.sh` `RESULT: ok`.

**Partite** (SGO + STAI contro 2 BARb, 10 minuti, Isthmus e Death Valley v1.0.1; `[AI Loader] error lines: 0` in tutte e due). Dopo le partite solo annotazioni di tipo in `path_gm.lua`; rifatto l'avvio su Isthmus, senza errori.

*Raggiungibilità* (frame 1; tutti e due / nessuno / solo noi / solo l'engine): Isthmus `veh` 14/6/0/0, `bot` 13/7/0/0, `hov` 19/1/0/0; Death Valley 19/1/0/0, 20/0/0/0, 19/1/0/0. Nessuna discordanza.

*`Path`* (400 coppie a caso per classe, 10 ripetizioni, `GetTimerMicros`; media / massimo in ms, al frame 1; al minuto 5, con i lab, quasi uguali: massimo 0,93 e 0,32):

| | veh | bot | hov | amp | spider | shp | sub |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Isthmus | 0,18 / 0,63 | 0,18 / **0,93** | 0,19 / 0,70 | 0,18 / 0,70 | 0,18 / 0,63 | 0,07 / 0,26 | 0,07 / 0,26 |
| Death Valley | 0,10 / 0,32 | 0,09 / 0,26 | 0,09 / 0,21 | 0,08 / 0,25 | 0,08 / 0,27 | 0,02 / 0,03 | 0,02 / 0,03 |
| pezzi (nodi) Isthmus | 4218 | 3927 | 5037 | 4690 | 1562 | 1175 | 1154 |

Sotto 1 ms anche nel caso peggiore (T41: 3,7). Circa 0,5 kb a chiamata (comprese le coppie della sonda; `GetTeamUnitsByDefs` fa una tabella per team).

*Minuto 5, 10 edifici* (3 lab e 7 mex su tutte e due le mappe; dalla partenza del team proprietario, `veh` e `bot`):

| | `RequestPath` nil | `NearestFree` trovato | distanza dal centro / dall'impronta | `Path` dopo | waypoint su un lab | tempo `NearestFree` |
| --- | --- | --- | --- | --- | --- | --- |
| Isthmus | 0/20 | 20/20, tutti fuori dall'impronta | lab 52 / 4, mex 36 / 4 | 20/20 | 0 | 0,06-0,12 ms |
| Death Valley | 0/20 | 20/20, tutti fuori | lab 52 / 4, mex 36 / 4 | 20/20 | 0 | 0,05-0,12 ms |

*`Init`*: `MapGM` 1675-1698 ms su Isthmus (T41 circa 1380), 490 ms su Death Valley (T39: 386); `PathGM` 0,4 ms. **Memoria**: ciò che resta di `passable` su Isthmus va da 3,2 a **15,4 MB** (misura con `collectgarbage` in una sonda): sono le tabelle `NEAR` e `PORTALS` dei circa 22 000 pezzi. `ControlAM` come in T41 (Isthmus turno più lungo 10,6 ms, media 0,565).

**Domande**
1. Vanno bene i 12 MB in più? Si possono ridurre (passi e tratti in stringhe o in liste piatte), al prezzo di codice meno leggibile.
2. `LinkedBy` ora lo usano solo gli spec: lo tolgo?
3. `NearestFree` intorno a un lab dà un quadretto a 4 elmo dall'impronta: il centro è fuori, ma un'unità larga ci sta sopra in parte. Serve un margine (per esempio mezza impronta dell'unità)?
4. I lab sono quelli che il client host vede (`GetTeamUnitsByDefs` unsynced): nelle partite headless, da spettatore, tutti. Un lab nemico mai visto non viene evitato. Va bene?

### T41 (agente locale, 2 dicembre 2026) — verificato dal coordinatore

**Fatto**: i punti 1-8, in due commit (`SGO PathGM: …` con `MapGM` e gli spec, `SGO ControlAM: …`). STAI, `Shard/` e `shard_runtime/` non toccati; sonda e gadget di prova temporanei, tolti. `Init` di SGO in tutto circa 1,4 s su Isthmus (sotto i 10 s). **Da leggere per prime: la domanda 1 (i waypoint al centro della cella allungano il tragitto vero: in media del 6-24%, fino a 2,2 volte) e la 2 (`Path` fino a 3,7 ms su Isthmus per `PointIn`).**

**Codice**
- `path_gm.lua`, `PathGM`, ambito `"global"`, in `modules.lua` dopo `MapGM`. Nell'`Init` le tabelle `DISTANCE`, `FROM`, `ORDER`, `ESTIMATE`, `TOUCHED` (le celle toccate, rimesse a `FAR` alla ricerca dopo: A\* si ferma prima di svuotare la coda) e i secchi.
- `Dijkstra(LINKS, SOURCES, COSTS)`: il codice di `ControlAM` (`push`, `lookBucket`, `relax`), con l'anello di `DIAGONAL + 1 + costo massimo` secchi (18 senza costi, come prima). Restituisce le celle raggiunte, i primi di `ORDER`.
- `AStar(mtype, from, to, c, COSTS)`: stima a ottagono `12·max + 5·min`, coda a secchi su distanza + stima con anello di `2·DIAGONAL + 1 + costo massimo` (35 senza costi); un secchio si legge anche per le celle che entrano mentre lo si legge (stessa chiave). Passo solo se `MapGM:LinkedBy(mtype, i, j, c)`, chiamato solo quando il passo accorcerebbe o pareggerebbe. A parità il predecessore con l'indice più basso, come Dijkstra (per le celle già lette quando arriva il pari). Lunghezza o nil; `FROM` dà le celle a ritroso.
- `Path(mtype, x1, z1, x2, z2, OUT, COSTS)`: `ComponentAt` dei due punti, 0 se diversi; A\*; in `OUT` un waypoint per cella **dopo quella di partenza** (lì l'unità c'è già), `MapGM:PointIn`, l'ultimo è l'arrivo; coda di `OUT` svuotata. `air` dritto, un waypoint per cella (passi = celle sull'asse più lungo).
- `NearestFree(mtype, x, z, c, reach)`: x, z stessi se il loro quadretto va bene, se no anelli di quadretti attorno; il più vicino per quadretti, fermo quando l'anello dopo non può fare meglio; `TestMoveOrder(esempio, x, y, z, nil, nil, nil, true, true, true)` solo sui quadretti della componente giusta e più vicini del migliore trovato.
- `MapGM`: `LinkedBy(mtype, i, j, c)` (la regola di `Linked` per una componente: per un lato `c` attraversa il bordo; per una diagonale `c` attraversa i due bordi di una cella di lato), `PointIn(mtype, i, c)` (il centro del quadretto di `c` più vicino al centro della cella, a parità riga e poi colonna più bassa: per la componente principale una spirale di quadretti fatta una volta nell'`Init`, `SPIRAL`, e la regola rilette dall'engine; per le altre dai tratti, senza chiamate all'engine), `squareComponent` (la parte di `ComponentAt` dopo la cella), `CLASS.defID`.
- `ControlAM`: `visits()` al posto di `resetVisit()` (restano `JUMPS`, `SINGLE`, `THROUGH`); `countPaths` e `makeDistances` chiamano `PathGM:Dijkstra` e leggono `ORDER`, `FROM`, `DISTANCE`. Via `visit`, `push`, `lookBucket`, `relax`, `BUCKETS`.

**Coda: secchi, misurando** (Lua 5.1 fuori dall'engine, mappa finta di 48 × 48 celle, 30% di muri, 400 coppie, `LinkedBy` finto uguale per tutte e due; ms per ricerca; heap binario con due liste, scarto pigro):

| costi per cella | secchi 48² | heap 48² | secchi 96² | heap 96² |
| --- | --- | --- | --- | --- |
| nessuno | 0,255 | 0,293 | 0,760 | 1,071 |
| 0..10 | 0,378 | 0,454 | 1,410 | 1,815 |
| 0..100 | 0,662 | 0,753 | 2,490 | 3,067 |
| 0..1000 | 0,985 | 0,941 | 3,408 | 3,721 |

I secchi vincono fin dove i costi sono comparabili ai passi (12 e 17) e pareggiano a 0..1000 (dentro c'è anche `COSTS:Max()`, una passata sulle celle a ricerca). Prezzo: l'anello cresce una volta sola al costo massimo visto (35 tabelle senza costi, 1035 con costi fino a 1000) e resta. I secchi vuoti si saltano senza chiamare la funzione.

**Spec** (`lx test` 3272 successi, 0 fallimenti, 1 pending di prima, nei due ordini; `.emmyrc.json` ripristinato):
- `path_gm_spec.lua` (nuovo, mondo finto di `SgoAlly` con `LinkedBy` finto su celle a caso, componenti 1 e 2 e muri): Dijkstra uguale al riferimento (ogni passo riprovato finché nessun percorso si accorcia) su 6 mappe, con e senza costi, conteggio, ordine crescente, predecessore con l'indice più basso fra quelli del percorso più corto; A\* lungo quanto il riferimento per ogni coppia (6 mappe 20 × 15, 5 partenze, tutte le arrivi, con e senza costi), il percorso a ritroso sta sui passi di `c` e la sua somma è la lunghezza, nil verso un'altra componente; il costo finto (30 su una cella sposta il percorso intorno, 9 no: il giro costa 1 in più); il percorso resta sulla componente (un muro di componente 2 con un varco); **niente tabelle nuove**: 100 A\* e 100 Dijkstra (metà con costi) dopo un primo giro, con il GC fermo, crescono meno di 1 kb.
- `map_gm_spec.lua`: nel test di riferimento delle mappe a caso (4 mappe, 7 classi) anche `LinkedBy` per ogni componente di ogni cella e ogni vicina (più una componente che non c'è), `PointIn` contro il quadretto più vicino al centro cercato a forza su tutti i quadretti, e 20 `Path` a caso per classe: 0 se le componenti differiscono, se no ogni waypoint sulla componente, celle successive collegate da `LinkedBy`, l'ultimo l'arrivo, A\* lungo quanto Dijkstra sui `LINKS` di `LinkedBy`. Nuovi: la valle della cella mista di T39 (`ring(34, 61)`, cella con altipiano principale): il percorso da (1,2) a (3,2) passa per la cella con il waypoint sulla valle; arrivo sull'altipiano → 0 e `OUT` vuota; stessa cella → 1; `air` dritto; `NearestFree` intorno a un lab finto di 96 elmo (il quadretto libero più vicino, gli argomenti di `TestMoveOrder`, nil con `reach` corto) e con la componente (dall'altipiano a `c` = 1 la valle; per `shp` la fossa, che è acqua). Il mondo finto ha `TestMoveOrder` (`world.blocked`).
- `control_am_spec.lua`: carica `PathGM` prima di `ControlAM`; nessun valore atteso cambiato, tutti passano.

**Controlli**: StyLua pulito; `luacheck` 1.2.0 0 warning e 0 errori sui 7 file; EmmyLua 0 errori e 0 warning nei file di SGO (solo hint); `run_engine_tests.sh` `RESULT: ok`.

**Partite** (SGO + STAI contro 2 BARb, 10 minuti; sonda temporanea). Isthmus 3 partite (la prima con il timer a millisecondi e i lab misurati al centro, rifatta; la terza con la lunghezza seguita), Altair Crossing e Death Valley 2. `[AI Loader] error lines: 0` in tutte. Numeri dell'ultima partita salvo dove detto.

*Frame 1, 20 coppie a caso di quadretti che passano per classe*: tutti e due arrivano / nessuno / solo noi / solo l'engine (arriva = ultimo waypoint a meno di 64 elmo, come T39); rapporto della nostra spezzata (partenza e waypoint) sulla spezzata dell'engine, media (min–max), sulle coppie dove arrivano tutti e due.

| | veh | bot | hov |
| --- | --- | --- | --- |
| Isthmus | 15/5/0/0 · 0,98 (0,83–1,04) | 16/4/0/0 · 1,00 (0,95–1,04) | 19/1/0/0 · 1,03 (0,94–1,11) |
| Altair | 14/6/0/0 · 1,02 (0,89–1,17) | 16/3/0/**1** · 1,01 (0,91–1,05) | 19/1/0/0 · 1,00 (0,76–1,18) |
| Death Valley | 19/1/0/0 · 0,99 (0,63–1,11) | 20/0/0/0 · 1,00 (0,79–1,07) | 19/1/0/0 · 0,98 (0,40–1,08) |

**Nessuna discordanza sulla raggiungibilità** (177 coppie qui, 180 nelle partite prima). L'unico «solo l'engine» è il criterio dei 64 elmo: arrivo su un altipiano (componente 16), l'engine si ferma sotto a 36 elmo. La nostra spezzata non è il tragitto: taglia dentro le celle. Per questo ho misurato anche la **lunghezza seguita**: la somma dei percorsi dell'engine da un waypoint al successivo, sul percorso dell'engine diretto:

| | veh | bot | hov |
| --- | --- | --- | --- |
| Isthmus | 1,08 (0,97–1,26) | 1,11 (1,01–1,88) | 1,14 (0,97–1,62); 1 tratto su 336 non arriva |
| Altair | 1,06 (0,98–1,18) | 1,10 (1,01–1,73) | 1,19 (0,99–1,46) |
| Death Valley | 1,24 (0,99–2,22) | 1,11 (0,96–1,81) | 1,09 (1,00–1,33) |

*Minuto 5, 10 edifici* (3 lab e 7 mex su Isthmus, 2 lab e 8 mex su Altair, 3 lab e 7 mex su Death Valley; dalla partenza del team proprietario, `veh` e `bot`). Il centro di un mex non passa per `TestMoveOrder`; **il centro dei lab sì** (il cortile d'uscita): per i lab la sonda ha preso un punto a un quarto dell'impronta che non passa, se c'era (per `corlab` nessuno: anche i quattro punti passano).

| | `RequestPath` nil veh / bot | `NearestFree` trovato | distanza dall'edificio | `Path` dopo |
| --- | --- | --- | --- | --- |
| Isthmus | 0/10 · 0/10 (partita 2: 0/10 · 5/10, `corlab` e 4 mex del team 0) | 20/20 | mex 36, `corvp` 13, `corlab` 0 | 20/20 |
| Altair | **6/10 · 10/10** | 20/20 | mex 36, `corap` 52, `corlab` 0; un mex 214 (sotto) | 20/20 |
| Death Valley | 0/10 · 0/10 | 20/20 | mex 36, `corvp` 13, `corap` 52, `corlab` 0 | 20/20 |

- Quando non dà nil, l'engine si ferma a 48 elmo dal mex (veh) o 40 (bot).
- Altair, un mex per `veh`: l'edificio sta su un'altra componente dei veicoli rispetto alla partenza (`Path` diretto 0); `NearestFree` con la componente della partenza trova un punto a 214 elmo e `Path` ci arriva con 9 waypoint. L'engine dà un percorso che si ferma a 234 elmo.
- `NearestFree`: al più 0,13 ms (1,4 ms nel caso dei 214 elmo).

*Tempi* (per chiamata, 10 ripetizioni con `GetTimerMicros`; `Spring.GetTimer` ha passo di 1 ms, inutile qui). A\* da solo; `Path` con `ComponentAt` dei due punti e `PointIn` di ogni cella:

| | A\* media / massimo | `Path` media / massimo | kb per chiamata |
| --- | --- | --- | --- |
| Isthmus | 0,26 / 0,66 ms (partita 2: 0,20 / 0,76) | 0,55 / 3,71 ms (0,36 / 2,36) | prime 60: 2,2; altre 171: 10 kb in tutto |
| Altair | 0,04 / 0,09 ms | 0,06 / 0,25 ms | 0,39; altre 171: 1,3 kb |
| Death Valley | 0,09 / 0,28 ms | 0,15 / 0,47 ms | 0,87; altre 171: 0 kb |

I kb delle prime chiamate sono le liste dei secchi e di `TOUCHED` che si allungano fino alla misura che serve; dopo, meno di 0,06 kb a chiamata. `PathGM:Init` 0,15 ms (Isthmus).

*`ControlAM`*: pronto al frame **2357 su Isthmus** in tutte e tre (T40: 2356), 861 su Altair, 1150 su Death Valley. Turno più lungo 10,4 / 10,1 ms su Isthmus (T40: 10,0), media 0,547 / 0,555 (0,535); Altair 4,3 ms, media 0,06; Death Valley 5,2–5,5 ms, media 0,17. **Strozzi di Isthmus uguali a T40** per tutti e 6 i `mtype` (celle, valori, larghezze a due decimali, flussi). Per le altre due mappe T40 non ha numeri: nella partita, a `ControlAM` pronto, ho rifatto ogni visita (da ogni sorgente e da tutte insieme, sui `LINKS` di ogni `mtype`) con il codice di prima e con `PathGM:Dijkstra`: **0 differenze** in conteggio, `ORDER`, `DISTANCE` e `FROM` su 266 visite (Isthmus), 86 (Altair) e 164 (Death Valley). Quindi strozzi e punteggi sono quelli del codice di T40 anche lì.

**Domande**
1. **Waypoint al centro**: il punto di `PointIn` è il più vicino al centro della cella, e seguire i waypoint costa all'engine in media il 6-24% in più del suo percorso diretto, fino a 2,2 volte (Death Valley `veh`). Il tragitto passa per i centri delle celle (zigzag), e dove la componente è spezzata dentro la cella il punto può stare dalla parte sbagliata. Proposte, da scegliere prima di scriverle: (a) il quadretto di `c` più vicino al waypoint prima (o alla linea fra il prima e il dopo); (b) tenere solo i waypoint dove la direzione cambia; (c) il punto sul bordo attraversato da `c`.
2. **`Path` fino a 3,7 ms su Isthmus** con 33-36 waypoint: quasi tutto è `PointIn` della componente principale, che rilegge la regola dall'engine quadretto per quadretto dalla spirale (6 chiamate a quadretto). Si può tenere `PointIn` in un layer per `mtype` e componente principale, fatto la prima volta (circa 2300 celle × 7 classi × 2 numeri su Isthmus). Lo faccio?
3. **Lab**: per `TestMoveOrder` il centro di un lab (e per `corlab` tutta l'impronta provata) è libero: `NearestFree` restituisce il centro. Va bene, o un lab deve contare come ostacolo intero (impronta da `UnitDefs`)?
4. `RequestPath` dà nil per una destinazione occupata solo a volte: Altair 10 su 10 per i bot e 6 su 10 per i veicoli, Isthmus 5 su 10 per i bot in una partita e 0 nell'altra, Death Valley mai. Non ho cercato la causa.

### T40 (agente locale, 2 dicembre 2026) — verificato dal coordinatore

**Fatto**: i punti 1-4, in `SGO/control_am.lua` e nel suo spec (commit `SGO ControlAM: …`). **Una richiesta del punto 5 non è soddisfatta: lo strozzo centrale B di Isthmus per i bot, (24,23), non c'è più** (domanda 1). Non ho cambiato regole fuori dal compito per riaverlo.

**Codice**
- `isSameRun(GROUND, i, j)`: stessa rete e `MapGM:Linked`. La usano `eachRun` (larghezza e flusso) e `across`, tramite `nextOfRun`. La cella che chiude la fila conta come prima: su un altipiano adiacente la larghezza prende quindi la parte passabile della sua prima cella, non delle altre.
- `POINT.ORIGIN` in `newChoke`; `isFarFromChokes` confronta la sua rete (la distanza resta da `INDEX`). Con le file sulle componenti `INDEX` e `ORIGIN` sono sempre nella stessa rete: da sola questa modifica non cambia risultati, e nessun test la può distinguere.
- `GROUND.LINE = nil` in fondo a `chokes`; `self.LINES = nil` quando il modulo è pronto. Nessun altro li legge dopo.
- `isCrossed`, `countWays` e i `JUMPS` invariati. Un `JUMPS` sul confine fra due file adiacenti può ora contare in tutte e due (solo file diagonali; il flusso resta al massimo 1).

**Spec**: finto `Linked` mai fra due reti diverse (salvo giunte a mano); il riferimento sulle mappe a caso segue le file nuove; test nuovi: l'altipiano nella fila (uno strozzo di 2 celle, larghezza 2,6 con la cella che chiude), la fila che finisce a un taglio e a un cambio di rete anche con `Linked` vero, `LINE` e `LINES` nil; `ORIGIN` nel test esistente. Sul codice di prima cadono 5 test.

**Controlli**: `lx test` 3261 successi, 0 fallimenti nei due ordini; StyLua pulito; `luacheck` 1.2.0 0 warning e 0 errori sui due file; EmmyLua 0 errori e 0 warning nei file di SGO (solo hint); `run_engine_tests.sh` `RESULT: ok`.

**Partite** (SGO + STAI contro 2 BARb, 10 minuti; sonda temporanea in `control_am.lua`, tolta): `[AI Loader] error lines: 0` su tutte e due, nessun errore di SGO.

| | `ControlAM` pronto (T39) | turno più lungo (T39) | media (T39) |
| --- | --- | --- | --- |
| Isthmus | frame 2356 (2357) | 10,0 ms (9,9) | 0,535 ms (0,50) |
| Comet | frame 1353 (1354) | 4,9 ms (4,9) | 0,214 ms (0,18) |

Strozzi (cella · valore / larghezza / flusso). **Nessun doppione** (T39: (18,29), (21,27) e (26,17) due volte per i bot).

| mappa, `mtype` | strozzi |
| --- | --- |
| Isthmus `veh`, 9 | (20,27) 0,089/5,1/0,45 · (30,20) 0,068/3,3/0,22 · (25,19) 0,046/5,8/0,27 · (26,14) 0,043/6,0/0,25 · (5,25) 0,040/9,1/0,36 · (24,31) 0,040/5,1/0,20 · (12,32) 0,035/7,1/0,25 · (37,17) 0,035/6,9/0,24 · (45,12) 0,023/6,0/0,14 |
| Isthmus `bot`, 9 | (20,27) 0,092/6,1/0,56 · (30,20) 0,053/3,6/0,19 · (25,19) 0,047/6,1/0,29 · (21,30) 0,037/2,4/0,09 · (37,18) 0,034/7,0/0,23 · (12,31) 0,033/7,2/0,24 · (12,40) 0,024/2,1/0,05 · (23,32) 0,022/6,4/0,14 · (45,12) 0,020/6,8/0,14 |
| Isthmus `amp`, 2 | (16,36) 0,022/11,1/0,24 · (30,18) 0,021/2,1/0,04 |
| Isthmus `shp`, 2 | (15,24) 0,028/9,5/0,27 · (33,25) 0,028/9,6/0,27 |
| Isthmus `sub`, 3 | (13,23) 0,059/10,8/0,63 · (29,36) 0,032/9,4/0,30 · (33,25) 0,029/9,2/0,27 |
| Isthmus `hov` | nessuno |
| Comet `veh`, 3 | (13,9) 0,030/7,1/0,21 · (16,16) 0,026/8,4/0,21 · (26,14) 0,021/3,3/0,07 |
| Comet `hov`, 1 | (13,9) 0,027/8,0/0,22 (T39: 0) |
| Comet altri | nessuno |

**Perché B sparisce** (Isthmus `bot`, due partite di 2 minuti con la stessa sonda, codice di prima e nuovo):
- La cella (24,23) non cambia: larghezza 7,78, flusso 0,510, valore 0,066, stessa fila diagonale da (22,21) a (27,26).
- La fila dell'altra diagonale per (20,27) attraversava un altipiano di un'altra rete in (29,18) e (30,17). Ora finisce prima: (20,27) passa da larghezza 9,2 a 6,1, e con flusso 0,56 diventa uno strozzo di valore 0,092 (per i veicoli c'era già in T39).
- B sta a meno di 7,8 celle (la sua larghezza) dal centro di (20,27), nella stessa rete: per la regola «più lontani della larghezza» è lo stesso passaggio, e vince il migliore.
- Anche prima era al limite: il centro di B era a 6 celle da (18,29), che stava sopra di lui in classifica; B passava perché la distanza si misura dalla cella candidata (una a un capo della sua fila, a 8 o più) e non dal suo centro.

**Domande**
1. B: va bene che lo assorba (20,27), più stretto e con più flusso, a 4 celle di distanza fra i centri? Se B deve restare, serve una regola nuova per «stesso passaggio» (per esempio: file che non si toccano, o stessa direzione), da decidere prima di scriverla.

### T39 (agente locale, 2 dicembre 2026) — verificato dal coordinatore (secondo commit di `MapGM` per la riga sulle misure pushata dal coordinatore mentre l'esecutore lavorava: errore del coordinatore)

**Fatto**: tutti i punti, in quattro commit (`SGO ArmyGM: …`, `SGO MapGM: …` due volte, `SGO ControlAM: …`). Il secondo di `MapGM` segue la riga «nessuna misura scritta nel codice», arrivata dopo il mio pull: quadretto `Game.squareSize`, slope map `SLOPE_SQUARES = 2` quadretti, cella `gridSize`; i tratti tenuti in 5 byte (riga, primo e ultimo quadretto, componente su 2 byte) invece di un numero da 24 bit che valeva solo per celle di 32 quadretti. Prove 5a e 5b rifatte dopo su Isthmus, Altair e Death Valley: identiche. STAI, `Shard/` e `shard_runtime/` non toccati; sonde e partite di prova temporanee, tolte. **Da leggere per prime: la scelta 1 (la soglia di metà cella per `NETWORKS`, con i dati di tre varianti) e la domanda 1 (doppioni negli strozzi di `ControlAM`).**

**In breve**: la regola rifatta sui quadretti dà **0 differenze** con `TestMoveOrder` su tutti i quadretti delle 7 mappe di T38 per 7 classi (5,7 milioni di quadretti per classe), e le componenti danno **0 discordanze** con `RequestPath` sulle 7 mappe di T38, Altair Crossing e Death Valley comprese. L'engine non unisce mai due quadretti che si toccano solo in diagonale (0 su 2035 prove). Prezzo: l'`Init` di `MapGM` va da 102 a 1380 ms su Isthmus.

**File**
- `army_gm.lua`: `{ "tbot", "spider" }` prima di `abot` (prende `TBOT3` e `HTBOT6`, non `ABOTBOMB2` né le `EPIC`).
- `map_gm.lua`: la sezione `PASSABLE` nuova (regola, passata, componenti, letture), `NETWORKS` sulle componenti; via `MOVE_OFFSETS`, `canMove`, `floodNetworks`, `appendSpots`.
- `control_am.lua`: `isStep`.
- Spec: `map_gm_spec.lua` (mondo finto rifatto: altezze ai vertici, slope map da 16 elmo, tipi di terreno, `moveDef` degli esempi), `control_am_spec.lua`, `army_gm_spec.lua`.

**Punto 1, le classi.** Dall'engine (`UnitDefs[id].moveDef`, `smClass` 0 Tank, 1 KBot, 2 Hover, 3 Ship):

| `mtype` | esempio | movedef | `smClass` | `maxSlope` | `depth` |
| --- | --- | --- | --- | --- | --- |
| veh | `armcv` | tank3 | 0 | 0,10899 (27°) | 20 |
| bot | `armck` | bot2 | 1 | 0,41221 (54°) | 20 |
| amp | `armbeaver` | atank3 | 0 | 0,41221 (54°) | 5000 |
| spider | `armspid` | tbot3 | 1 | 1 (90°) | 20 |
| hov | `armch` | hover3 | 2 | 0,16133 (33°) | 1 000 000 |
| shp | `armcs` | boat3 | 3 | 1 | 8 |
| sub | `armacsub` | uboat4 | 3 | 1 | 15 |

Tutte le 337 unità ufficiali mobili (arm, cor e leg, Legion accesa con `experimentallegionfaction = 1`) trovano una classe, **nessuna cade nel «veh» di riserva**. `spider`: `armscab`, `armspid`, `armsptk`, `cortermite`, `legaceb`, `leghack`, `leginfestor`, `legsrail` (tbot3), `armvang`, `corkarg`, `legeallterrainmech` (htbot6). `htank7` (`armthor`, `legerailtank`) → veh, `ahover2` (`armamph`) → hov, `sbot2` (`armflea`) → bot, `hover7` (`leganavybattleship`) → shp per l'eccezione, `armexcalibur` (boat3) → sub per la sua eccezione.

**Punto 2, la passata** (`MapGM:passable`, un turno solo). Riga per riga (z, poi x): per ogni riga le altezze dei vertici con `GetGroundHeight` una volta sola per tutte le classi, l'altezza massima dei 4 angoli di ogni quadretto, la slope map ogni due righe (`GetGroundNormal` al centro del quadretto da 16), i tipi di terreno con `GetGroundInfo` solo se un tipo ha velocità 0 per una classe (su queste 7 mappe nessuno). Per ogni classe: i tratti della riga, uniti ai tratti della riga sopra che li toccano su un lato (union-find, la radice è sempre il nodo più vecchio), il conto dei quadretti per cella e per radice, i bordi delle celle attraversati. Alla fine di ogni fila di celle, le celle con più di una radice tengono i loro tratti; il resto si butta. `air` non si scandisce: passa ovunque, una componente.

`Init` di `MapGM` (partite miste finali; prima = `sgo1` a `df47507e`):

| | prima | dopo |
| --- | --- | --- |
| Supreme Isthmus v2.1 (1536 × 1536 quadretti) | 102,5 ms, 1763 kb | 1380,2 ms, 11 520 kb |
| Comet Catcher Remake 1.8 (1024 × 768) | 36,8 ms, 561 kb | 445,7 ms, 2136 kb |
| (altre, dalle prove) Altair 151 ms, 839 kb · Death Valley 386 ms, 1859 kb · All That Glitters 577 ms, 4708 kb · Glacier Pass 233 ms, 1767 kb · Great Divide 113 ms, 683 kb | | |

I kb sono la crescita dell'heap durante l'`Init`, con la spazzatura della passata. Per sapere quanto resta (misura fatta una volta con una sonda, fuori dal compito): su Isthmus circa 2,5 MB (tratti 0,24 con 3 byte, quindi circa 0,4 con 5; dati delle componenti 0,25; bordi e celle miste 1,6; layer 0,26). Prima della compattazione erano 13 MB: vedi le scelte 3 e 4.

**Punto 3, le componenti.** Numerate nell'ordine del loro primo quadretto (riga dopo riga). `TERRAIN.PASSABLE[mtype]` = quadretti che passano / 1024, esatto. `NETWORKS[mtype]` = la componente più grande della cella (a parità la più bassa), **solo dove più di metà della cella passa** (scelta 1); per le altre celle la componente principale resta per le letture esatte. API nuove: `ComponentAt(mtype, x, z)`, `Reachable(mtype, x1, z1, x2, z2)`, `Linked(mtype, i, j)`, più `ComponentsIn(mtype, i, OUT)` (componente, quadretti… della cella). `ComponentAt` rilegge la regola dall'engine per il solo quadretto (6 chiamate) e guarda i tratti solo nelle celle miste. `Linked`: lato = una componente attraversa il bordo (due quadretti vicini ai due lati); diagonale = la stessa componente attraversa i due bordi di una delle due celle di lato. Spot: dalla componente del loro quadretto.

Componenti per classe e celle con più di una componente:

| | veh | bot | amp | spider | hov | shp | sub |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Isthmus: componenti (di almeno una cella) | 2511 (14) | 2059 (16) | 1910 (14) | 55 (4) | 2377 (11) | 4 (4) | 4 (4) |
| Isthmus: celle miste | 384 | 374 | 365 | 20 | 380 | 0 | 0 |
| Isthmus: celle in `NETWORKS` (T38) | 1130 (1138) | 1245 (1239) | 2269 (2267) | 1291 | 2197 (2198) | 1055 (1050) | 1027 (1024) |
| Comet: componenti (di almeno una cella) | 154 (5) | 92 (1) | 92 (1) | 1 (1) | 133 (3) | 0 | 0 |
| Comet: celle miste | 93 | 46 | 46 | 0 | 94 | 0 | 0 |

Quasi tutte le componenti sono briciole: un pezzo piano su un pendio, pochi quadretti.

**Punto 4.** `ControlAM:isStep` = la cella d'arrivo è in `NETWORKS` e `MapGM:Linked`. `ControlAM` resta sui suoi 6 `mtype`, senza `spider`. `EcoAM` non cambia: `NetworkAt("spider", i)` c'è, e `BUILDER_MTYPE` prende il `mtype` dal costruttore (`legaceb` → spider).

**Punto 5, prove con l'engine** (sonde temporanee nella partita mista, frame 1).

(a) **Regola contro `TestMoveOrder`**, tutti i quadretti, `TestMoveOrder(esempio, centro, nil, nil, nil, true, false, true)` contro `ComponentAt > 0`: quadretti che passano (noi = engine) e differenze.

| mappa (quadretti) | veh | bot | amp | spider | hov | shp | sub |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Comet (786 432) | 727 876, 0 | 769 560, 0 | 769 560, 0 | 786 432, 0 | 736 724, 0 | 0, 0 | 0, 0 |
| Isthmus (2 359 296) | 1 168 400, 0 | 1 238 831, 0 | 2 252 868, 0 | 1 337 916, 0 | 2 214 934, 0 | 1 060 567, 0 | 1 038 025, 0 |
| Altair Crossing (262 144) | 243 352, 0 | 254 544, 0 | 254 544, 0 | 262 144, 0 | 248 184, 0 | 0, 0 | 0, 0 |
| Death Valley (688 128) | 574 802, 0 | 623 460, 0 | 671 916, 0 | 639 672, 0 | 634 921, 0 | 54 189, 0 | 50 571, 0 |

Fatte anche su All That Glitters, Glacier Pass e Great Divide: 0 differenze. Compresi i bordi della mappa (l'ultimo vertice, `GetGroundHeight` a x = larghezza della mappa, l'engine lo legge come noi).

(b) **Spot contro `RequestPath`**: ogni spot di metallo, dalla partenza di ognuno dei 4 team, per classe (`moveDef` dell'esempio; arriva se l'ultimo waypoint è a meno di 64 elmo). Entrambi / nessuno / solo noi / solo l'engine, sommati sui 4 team:

| mappa | veh | bot | amp | spider | hov | shp e sub |
| --- | --- | --- | --- | --- | --- | --- |
| Isthmus (90 spot) | 296 / 64 / 0 / 0 | 296 / 64 / 0 / 0 | 360 / 0 / 0 / 0 | 296 / 64 / 0 / 0 | 360 / 0 / 0 / 0 | 24 / 336 / 0 / 0 |
| Comet (80) | 320 / 0 / 0 / 0 | uguale | uguale | uguale | uguale | niente acqua |
| **Altair Crossing** (30) | **80 / 40 / 0 / 0** | 112 / 8 / 0 / 0 | 112 / 8 / 0 / 0 | 120 / 0 / 0 / 0 | 112 / 8 / 0 / 0 | niente acqua |
| **Death Valley** (52) | **200 / 8 / 0 / 0** | 200 / 8 / 0 / 0 | 200 / 8 / 0 / 0 | 208 / 0 / 0 / 0 | 200 / 8 / 0 / 0 | 0 / 208 / 0 / 0 |
| All That Glitters (152) | 608 / 0 / 0 / 0 | uguale | uguale | uguale | uguale | 0 / 607 / 0 / 1 |
| Glacier Pass (19) | 76 / 0 / 0 / 0 | uguale | uguale | uguale | uguale | 0 / 74 / 0 / 2 |
| Great Divide (22) | 88 / 0 / 0 / 0 | uguale | uguale | uguale | uguale | 0 / 88 / 0 / 0 |

- **Gli altipiani di T38 ora sono non raggiungibili per noi come per l'engine**: Altair 10 spot per i veicoli e 2 per bot, amp e hover (×4 team); Death Valley 2 spot per tutti tranne spider. Per partenza sono i numeri di T38 senza più i «solo noi».
- **Nessuna destinazione spostata**: `RequestPath` non ha mai dato nil per una destinazione occupata (prove al frame 1).
- shp e sub partono da terra: la partenza va sul quadretto più vicino che passa, cercato ad anelli di 64 elmo (Isthmus: 6 spot per partenza, come in T38).
- **Le 3 «solo l'engine»** (shp e sub su All That Glitters e Glacier Pass) **non sono discordanze**: su queste mappe non c'è acqua, quindi né partenza né spot passano per una nave. Lo spot sta a 19, 51 e 108 elmo dalla partenza, e l'engine dà un percorso che arriva lì.

(c) **Diagonali**: coppie di quadretti di due componenti diverse che si toccano solo per un angolo. Ho chiesto all'engine un percorso dall'uno a un punto dell'altra componente lontano almeno 4 quadretti dal contatto e almeno 3 dalla prima componente (più vicino il criterio dei 64 elmo non distingue). Risultato: **l'engine non le unisce mai, come noi**.

| mappa | veh | bot | amp | hov |
| --- | --- | --- | --- | --- |
| contatti / coppie / provate / unite dall'engine: Isthmus | 512 / 480 / 292 / 0 | 645 / 588 / 370 / 0 | 636 / 577 / 361 / 0 | 528 / 495 / 281 / 0 |
| Comet | 36 / 34 / 16 / 0 | 53 / 40 / 27 / 0 | 53 / 40 / 27 / 0 | 41 / 35 / 24 / 0 |
| Altair · Death Valley · ATG · Glacier · Divide | 10 · 40 · 49 · 45 · 9 provate, 0 | 4 · 0 · 136 · 18 · 5, 0 | uguale ai bot | 5 · 13 · 86 · 46 · 8, 0 |

Spider, shp e sub non hanno contatti in diagonale. Con il primo criterio, più largo, 18 casi sembravano uniti: in tutti il punto d'arrivo stava a uno o due quadretti dalla componente di partenza.

**Punto 6, spec** (`map_gm_spec.lua`, 38 test):
- la pendenza e la `maxSlope` per classe, compreso il valore uguale a `maxSlope` (passa);
- la profondità sull'angolo più alto (−20 passa per veh, −15 per sub, −8 per shp), un angolo fuori dall'acqua che fa terra i 4 quadretti intorno;
- l'hover sull'acqua sotto 0 e non a 0;
- i tipi di terreno con velocità 0, letti solo se servono;
- la parte esatta;
- **la fossa larga un quadretto sul bordo fra due celle** (non raggiungibile; i 9 punti di prima non la vedevano) e **la rampa di un quadretto** (raggiungibile);
- **il passaggio solo in diagonale** (non connesso);
- l'altipiano in una cella (risposta per quadretto, componente principale, `ComponentsIn`, lo spot sull'altipiano) e la valle in una cella dove l'altipiano è il principale;
- fuori mappa, air, esempio mancante;
- **un riferimento** (un flood a 4 vicini dalla definizione, numerato dal primo quadretto) su 4 mappe a caso, una su due con un tipo di terreno che ferma Tank e Hover: `ComponentAt` su ogni quadretto, aree, componente principale, `PASSABLE`, `ComponentsIn` e `Linked` per ogni coppia di celle vicine, per le 7 classi.

Il resto degli spec di `MapGM` (risorse, `BUILDABLE`, disegno) è aggiornato alle 8 classi. `control_am_spec.lua`: il finto `Linked` (la regola di prima sulle reti, con tagli e giunte a mano); due test nuovi: un passo solo dove `Linked` lo dà, e mai verso una cella fuori dalle reti anche se `Linked` dice sì. `army_gm_spec.lua`: le classi nuove. Prove di mutazione su `MapGM` (19): colte tutte dopo due test aggiunti (pendenza uguale a `maxSlope`, hover a quota 0), tranne 2 equivalenti (un'uscita anticipata nel ciclo dei tratti, un `or 0` mai usato); un ramo morto tolto (`qz == squaresZ − 1`: le mappe sono multipli di 512 elmo). Su `ControlAM`, senza il controllo della cella d'arrivo il test nuovo cade.

**Punto 7, partite miste** SGO + STAI contro 2 BARb, 10 minuti, senza sonde: `[AI Loader] error lines: 0` su tutte e due, nessun errore di SGO (le 8 righe di errore sono dell'engine headless e dei widget). `ControlAM` è pronto al **frame 2357 su Isthmus** (T38: 2356) e **1354 su Comet** (T38: 1353). Il turno più lungo di `ControlAM` è 9,9 ms su Isthmus e 4,9 su Comet (T38: 5,6 e 5,0; in una partita prima 10,3 e 6,6); media 0,50 e 0,18 ms (T38: 0,49 e 0,19). Non ho misurato quale turno: `Linked` costa più della regola di prima, e lo chiamano i turni che fanno i passi.

**Strozzi** (sonda nella partita, codice finale; cella, centro, valore, larghezza, flusso):
- Isthmus `bot`, 12 in tutto: (18,29) 4480,7296 0,071 / 5,6 / 0,40 · **(24,23) 6016,5760 0,066 / 7,8 / 0,51: lo strozzo centrale B di T38 c'è (T38: 0,065 / 7,9 / 0,51)** · (21,27) 0,060 / 7,5 / 0,45 · (20,32) · (21,30) · (28,16)… **con due doppioni** ((18,29) e (21,27) due volte, domanda 1).
- Isthmus `veh`, 9: (20,27) 0,089 / 5,1 / 0,45 (come T38) · (30,20) 0,068 / 3,3 · (25,19) · (26,14) · (5,25) · (24,31).
- Isthmus: amp 1, hov 0 (T38: 2), shp 2, sub 3.
- Comet: veh 3 ((13,9), (16,16), (26,14)), gli altri 0 (T38: 1 veh e 1 hov).

**Scelte mie, da confermare**
1. **`NETWORKS` con la soglia di prima**: una cella è nella rete della sua componente principale se più di metà dei suoi quadretti passa (`PASSABLE_FRACTION`, ora su numeri esatti). Le componenti, `ComponentAt`, `Linked` e `Reachable` non hanno soglie. Alla lettera («la componente più grande della cella» e basta) ogni cella con un solo quadretto buono entra nelle reti. Su Isthmus erano 1488 celle per i veicoli e 1510 per i bot, contro 1138 e 1239. I dirupi non fanno più da muro per `ControlAM`: le file della strettezza passano attraverso. Ho provato tre varianti, strozzi su Isthmus e Comet:
   - **alla lettera**: B per i bot sparisce (compare per i veicoli), 18 strozzi per i veicoli e 14 per i bot, nessuno su Comet;
   - **soglia sulla cella (tenuta)**: come T38, B c'è;
   - **soglia sulla sola componente principale**: B sparisce di nuovo.
   Con la soglia una cella può avere `Linked` vero e `NetworkAt` 0, quindi `isStep` chiede anche che la cella d'arrivo sia in rete. Senza questo controllo `ControlAM` cade (provato).
2. Componenti numerate dal primo quadretto, riga dopo riga.
3. **Le celle miste tengono solo i tratti delle componenti non principali**, 5 byte l'uno in una stringa per cella: riga, primo e ultimo quadretto nella cella, posto della componente fra quelle della cella (2 byte). Vale per celle fino a 256 quadretti di lato. Su Isthmus: da 8 MB a circa 0,4.
4. **`NETWORK_DATA[mtype]` in colonne**: `AREA[n]` (celle), `METALS[n]` e `GEOS[n]` (nil se la componente non ha spot), invece di una tabella con due liste per componente. Lo usano solo `MapGM` e il suo spec; su Isthmus da 3,3 MB a 0,25.
5. I bordi attraversati sono liste dense (0 = nessuno) più le altre componenti dove ce n'è più di una.
6. Uno spot su un quadretto che non passa non va in nessuna rete, alla lettera. Nelle prove (b) non è successo su nessuna delle 7 mappe: nessun «solo l'engine» sulla terra.

**Controlli**
- Spec: 3258 successi, 0 falliti, 1 pending (quello che c'era già), in ordine normale e `SPEC_ORDER=reverse`; 397 di SGO. `.emmyrc.json` ripristinato.
- StyLua pulito. EmmyLua: 0 errori e 0 warning nei file di SGO e nei loro spec. `luacheck` 1.2.0: 0 warning e 0 errori (35 file).
- `run_engine_tests.sh`: `RESULT: ok`.

**Domande aperte**
1. **Doppioni e file di `ControlAM`** (non corretti: fuori dal compito). Una fila della strettezza va da muro a muro attraverso celle «in rete» di qualunque numero. Con le componenti esatte attraversa altipiani di un'altra componente: la fila di (18,29) per i bot passa per (20,31), rete 1215. Il controllo dei doppioni (`isFarFromChokes`) confronta la rete della cella candidata con quella della cella di mezzo della fila. Se sono diverse non scarta, e lo stesso punto entra due volte. Proposta: la fila prosegue solo fra celle `Linked` della stessa rete (così non conta nemmeno la larghezza di un altipiano), e il confronto si fa con la cella da cui è nato lo strozzo. Lo faccio?
2. La scelta 1 va bene, o si preferisce la lettera, con `ControlAM` da rivedere?
3. `NETWORK_DATA` in colonne (scelta 4) va bene?
4. L'`Init` di `MapGM` sale a 1,4 s su Isthmus e il turno di `ControlAM` a 10 ms: per ora un turno solo come chiesto. Quando servirà, la passata si spezza bene per righe.

### T38 (agente locale, 2 dicembre 2026) — verificato dal coordinatore

**Fatto**: tutti i punti, in due commit (`SGO EcoAM: …` per il punto 0, `SGO ControlAM: …`). STAI, `Shard/` e `shard_runtime/` non toccati; sonde e codice di prova del pathfinder temporanei, tolti. **Da leggere per prime: la scelta 1 (gli strozzi si misurano sul flusso di tutta la sezione, non sul passaggio della cella) e il risultato del pathfinder sulle mappe con altipiani.**

**Il risultato da guardare: il caso dell'utente esiste.** Su Comet e Isthmus le nostre reti e il pathfinder sono d'accordo su tutto (0 discordanze, tutti gli spot, tutti i `mtype`). Ho provato anche altre 5 mappe con rilievi: su Altair Crossing e Death Valley ci sono spot **su altipiani che per noi sono raggiungibili e per l'engine no**. Il dirupo è sottile e cade fra due celle (o fra due dei 9 punti di prova di una cella): le due celle sono piane e percorribili, ma il passaggio fra loro non c'è. Sbaglia sempre in questo verso: «raggiungibile per noi, non per l'engine», mai il contrario. Correggerlo vuol dire provare anche il bordo fra due celle in `MapGM` (fuori dal compito: proposta sotto).

**File**
- Nuovi: `control_am.lua` (≈ 960 righe), `control_am_spec.lua`.
- `eco_am.lua` (punto 0; e `SpotState`, `StartOf`, `AddEnemyStarts` per `ControlAM`), `modules.lua` e `ai.lua` (`ControlAM` dopo `EcoAM`, anche nel `MScheduler`), `map_gm.lua` (`EXAMPLES`: il costruttore di esempio di ogni `mtype`, una riga).
- Spec: `eco_am_spec.lua`, `map_gm_spec.lua`, `spec/support/sgo_ally.lua` (`armcom`, `shipyard`, `nano`, `BUILDS` e `mtype`).

**Punto 0, `EcoAM`**
- (a) La N della prima T2 può stare su una E del T1 dello stesso team (`EcoAM:shares`); nei due schemi della T2 la N è sempre su un lato del lab. Una cella di due nuclei ha la lettera dell'ultimo: `Nuclei` dà le `LETTERS` di adesso (il T1 ha N dove c'è la T2), e se la T2 se ne va il T1 riprende la sua E. Nelle partite il team 1 ha ora la T2 su **tutte e due le mappe** (T37: su nessuna).
- (b) **Non ho aggiunto codice, scelta 2**: «più lontano dal fronte» era già il secondo criterio, quindi un modulo va dietro il lab quando lì c'è posto, e dove c'è posto se no. Messo prima del punteggio avrebbe fatto file `ANC` dietro il lab invece dei moduli davanti (provato: gli spec di T37 si rompevano in questo modo). Uno spec nuovo prova che il criterio vale.
- (c) Le partenze nemiche contano come fronte finché `ENEMY_STATIC` è vuoto, insieme a ciò che si conosce.
- (d) Tutte le celle del nucleo stanno nella rete dell'ancora per il `mtype` dei costruttori del team: quello del primo costruttore mobile che fa il suo lab (`armck` → `bot`), il comandante (`amp`) senza lab o con un lab che non ne fa (per esempio un cantiere navale in questo modo di provare). Con l'ancora fuori da ogni rete non si controlla. Se il `mtype` cambia, il team cerca di nuovo; i nuclei già scelti restano.

**`ControlAM` (ally)**
- **Init**: solo le strutture (Isthmus 2,2 ms, 3626 kb; Comet 0,8 ms, 1008 kb). Tutto il calcolo statico va in turni (scelta 3), circa 140 turni su Isthmus e 75 su Comet, da 2 a 6 ms l'uno. È pronto al frame 2356 (1:18) su Isthmus e al 1353 (0:45) su Comet nella partita mista. Motivo: tutto insieme farebbe circa 600 ms su Isthmus, e le posizioni di partenza servono già (`GetTeamStartPosition` prima dell'inizio non le dà sempre).
- **Visita**: Dijkstra a secchi (Dial), passo dritto 12 e diagonale 17 (17/12 = √2 a meno di 2 per mille, interi esatti). Ho scelto Dijkstra e non una visita in ampiezza: con la diagonale lunga quanto il passo dritto i percorsi vanno a zigzag, e i pareggi sono ovunque. Il passo diagonale non passa se le due celle ai lati sono fuori dalle reti tutte e due (alla lettera). A parità di lunghezza vince il predecessore con l'indice più basso. Una visita per sorgente; i conteggi risalgono l'albero dalla cella più lontana (O(celle) per sorgente).
- **Sorgenti** per `mtype`: le partenze di tutti i team tranne gaia, ogni gruppo di spot con metallo (la sua cella in rete più vicina al centro) e ogni geo; ogni cella una volta sola. Su una mappa di metallo non ci sono gruppi: solo partenze e geo.
- **Punteggi**, da 0 a 1, separati, per `mtype` dove serve: `Passage` (la parte dei percorsi che attraversa la cella, senza le estremità), `Narrowness` (1 / larghezza), `Flow` (scelta 1), `Fan` (dalle vie, `Ways`), `Height`, `Resources`, `Position` (con `Ratio` grezzo). `Score(i, WEIGHTS, mtype)` somma quelli nominati in `WEIGHTS`. `Chokes(mtype)` e `Points()` come chiesto; per un `mtype` senza reti (`air`) si ha solo altura e risorse. Fino a quando un `mtype` è pronto tutto quello che è suo vale 0.
- **Strettezza** (scelta 4): per ognuna delle 4 direzioni, le file di celle in rete da un lato all'altro (fino a un muro o al bordo). La larghezza è la somma di `PASSABLE` delle celle della fila e delle due che la chiudono, per √2 in diagonale. Conta solo una fila che un percorso può attraversare (la terra continua da tutti e due i lati), altrimenti gli angoli sarebbero i posti più stretti. La cella prende la fila più stretta. Costo O(celle × 4), niente limite di raggio.
- **Ventaglio** (scelta 5): archi distinti dello stesso numero di rete sull'anello a 6 celle (1536 elmo), presi in giro sull'anello. `RingCells` dà l'anello riga per riga: ho fatto l'ordine circolare a parte. Ho provato in Python anche la versione con flood nel quadrato: uguale nel 98% delle celle, e circa 10 volte più cara. Con 3 celle quasi tutto era 1, anche lo strozzo di Isthmus. `Fan` = (vie − 1) / 4, fino a 1.
- **Altura** (scelta 6): l'altezza media della cella (l'acqua conta come suolo a 0) meno la media del quadrato a 3 celle, solo se positiva, divisa per la più alta della mappa. Vale solo con `BUILDABLE` > 0 (una torre chiede meno di un lab T3: non il 0,75 di `EcoAM`) e in una rete `veh` o `bot` che ha una partenza.
- **Risorse**: il metallo della cella; un geo vale quanto lo spot medio. 1 = la cella più ricca.
- **Posizione**: percorso dalle nostre ancore (`EcoAM`) / percorso dalla base nemica (+1 sopra e sotto, per non dividere per 0); il punteggio è min(r, 1/r). Una base fuori dalle reti va alla cella in rete più vicina entro 6 celle. Si rifà solo quando una base cambia cella, un `mtype` e un lato per turno (12 turni al più). Se `ENEMY_BASE` non c'è ancora si tiene la base di prima.
- **Stato**, a ogni giro di 20 turni (l'ultimo, dopo le distanze): `territory` e `threat` delle celle del punto per chi ci costruisce (`armbeaver`, così la classe segue la profondità dell'acqua) o ci passa (l'esempio del `mtype` per uno strozzo), e `COUNT` degli spot da `EcoAM:SpotState`. I punteggi dei punti hanno la `position` del giro.
- `DrawDebug` spento, canale 20: passaggio, strettezza e vie di `drawMtype` (bot), e i punti con il loro stato. Provato negli spec, **non guardato a schermo**.

**Scelte mie, da confermare**
1. **Gli strozzi su `Flow`, non su `Passage`.** Con «massimi locali di passaggio × strettezza» alla lettera lo strozzo centrale di Isthmus non c'è: è largo circa 8 celle, i percorsi si dividono su più corsie (ogni cella ne ha il 10–20%) e i primi 5 strozzi per i bot erano varchi di una cella fra due rocce isolate (passaggio 9%, strettezza 0,69). Così `Flow` è la parte dei percorsi che attraversa tutta la fila più stretta della cella. I percorsi che saltano una fila diagonale con un passo sull'altra diagonale si contano anche loro. Valore di uno strozzo = `Flow` × strettezza, soglia 0,02, larghezza 12 celle al più (3072 elmo). Al posto dei massimi locali si fa una scelta golosa: il migliore per primo, a pari valore quello con più passaggio, poi l'indice. Un altro strozzo dello stesso `mtype` e della stessa rete deve stare più lontano di 2 celle e della larghezza di tutti e due. Il punto sta nel mezzo della fila, e le sue `CELLS` sono la fila intera. `Passage` resta alla lettera ed è uno dei punteggi.
2. Il punto (b) di `EcoAM` senza codice (sopra).
3. Tutto in turni, nulla nell'`Init` (sopra).
4. La strettezza sulle file intere da muro a muro.
5. Il ventaglio sull'anello a 6 celle, senza flood.
6. L'altura con `BUILDABLE` > 0 e solo `veh`/`bot`.
7. Un limite noto: una partenza vicino a un angolo della mappa ha una fila diagonale corta che la separa dal resto. Con poche sorgenti diventa uno «strozzo» (negli spec, con 2 sorgenti); nelle mappe vere la parte di una sorgente è 2/n dei percorsi e resta sotto soglia.

**Prove con il pathfinder** (temporanee, tolte; `Spring.RequestPath` con la `moveDef` del costruttore di esempio, all'inizio della partita, prima che gli edifici occupino le celle; si arriva se l'ultimo waypoint è a meno di 64 elmo). Con le prove fatte a partita avviata, su All That Glitters le partenze erano chiuse dagli edifici e l'engine dava nil per tutto: rifatte al frame 1.

(a) Coppie partenza → gruppo, fino a 20 per `mtype`: d'accordo / in disaccordo; lunghezza dell'engine / nostra, media (min–max); quota delle celle dell'engine nel nostro percorso o accanto.

| mappa | veh | bot | amp | hov | shp, sub |
| --- | --- | --- | --- | --- | --- |
| Isthmus | 20/0, 1,00 (0,94–1,13), 71% | 20/0, 0,99 (0,95–1,03), 71% | 20/0, 0,99, 53% | 20/0, 0,99, 63% | 9/0, 0,95, 74% e 78% |
| Comet | 20/0, 0,97 (0,93–1,01), 87% | 20/0, 0,98, 80% | 20/0, 0,98, 79% | 20/0, 0,97, 87% | niente acqua |
| Altair Crossing | 11/9 | 16/4 | 16/4 | 16/4 | — |
| Death Valley | 20/0, 1,05 (0,94–1,61) | 20/0, 1,04 | 20/0, 1,00 | 20/0, 1,00 | nessuna coppia |
| All That Glitters, Glacier Pass, Great Divide | 20/0 | 20/0 | 20/0 | 20/0 | — |

L'engine è un po' più corto (taglia gli angoli dentro le celle). Le celle in comune sono poche in campo aperto, dove i percorsi a pari lunghezza sono tanti. Tutti i disaccordi di Altair vanno ai gruppi sugli altipiani qui sotto.

(b) Ogni spot di metallo, dalla partenza di ogni team, per `mtype`: entrambi / nessuno / solo noi / solo l'engine (dalla prima partenza; le altre uguali).

| mappa | veh | bot, amp, hov | shp, sub |
| --- | --- | --- | --- |
| Isthmus | 74 / 16 / 0 / 0 | bot 74/16/0/0, amp e hov 90/0/0/0 | 6 / 84 / 0 / 0 |
| Comet | 80 / 0 / 0 / 0 | 80 / 0 / 0 / 0 | — |
| Altair Crossing | 20 / 0 / **10** / 0 | 28 / 0 / **2** / 0 | — |
| Death Valley | 50 / 1 / **1** / 0 | 50 / 0 / **2** / 0 | 0 / 52 / 0 / 0 |
| All That Glitters | 152 / 0 / 0 / 0 | 152 / 0 / 0 / 0 | — |
| Glacier Pass, Great Divide | 19 e 22, 0 discordanze | uguale | — |

**Tutte le discordanze** («solo noi»; il perché è il flood a quadretti di 16 elmo con `TestMoveOrder` dallo spot: quanti quadretti tocca, in quante celle, e quante celle tocca lo stesso flood dalla partenza):
- Altair Crossing, `veh`: spot 1 (2000, 112), 2 (2384, 136), 5 (1776, 176): altipiano nord di 2043 quadretti in 14 celle; spot 3 (80, 152) e 25 (3960, 3984): due altipiani d'angolo di 525–586 quadretti in 4 celle; spot 12 (1520, 1568) e 19 (2400, 2384): altipiani di 1239 e 1309 quadretti in 13 celle; spot 28 (1584, 4008), 29 (2352, 4024), 30 (1920, 4048): altipiano sud di 2625 quadretti in 15 celle. Dalla partenza il flood tocca 104 celle; la nostra rete ne ha 254, con dentro tutti questi altipiani.
- Altair Crossing, `bot`, `amp`, `hov`: solo gli spot 3 e 25 (gli altipiani d'angolo): le rampe degli altri reggono la pendenza dei bot (0,41 contro 0,11 dei veicoli).
- Death Valley: spot 26 (4616, 3424) per `veh`, `bot`, `amp`, `hov` e spot 27 (1528, 3744) per `bot`, `amp`, `hov`: altipiani di 1160–1904 quadretti in 12–15 celle. Lo spot 26 per `veh` sta nella nostra rete, ma la nostra visita, che non taglia gli angoli, già non lo raggiunge: la rete unisce le celle in diagonale anche fra due muri, la visita no.
- Il perché, per tutti: due celle piane accanto, ciascuna percorribile in più di metà dei suoi 9 punti, con il dirupo sul bordo fra le due. I punti di prova stanno a 85 elmo dal centro, a 43 dal bordo: un dirupo più stretto di 85 elmo che cade fra i punti non si vede. Il caso contrario («solo l'engine», una rampa più stretta di una cella) non è venuto su nessuna mappa: una rampa così fa al più una cella con meno di metà dei punti, e le reti la perdono.
- **Proposta (non fatta)**: in `MapGM:passable`, per ogni coppia di celle vicine, provare anche i punti sul loro bordo (o un `TestMoveOrder` lungo il segmento fra i due centri), e unire due celle in rete solo se il bordo passa. Costo stimato: 4 coppie per cella, 3 punti ciascuna, cioè circa 12 × 2304 × 6 `mtype` ≈ 166 000 chiamate su Isthmus, oggi sono 9 per cella e `mtype`.

**Brandes da ogni cella a ogni cella** (non fatto): una visita costa circa 1,1 ms su Isthmus. Le celle in rete per `mtype` sono 1138, 1239, 2267, 2198, 1050, 1024: 8916 visite, circa 10 s di calcolo, il doppio con i conteggi di Brandes (σ e δ). A 5 ms per turno sono circa 4000 turni: una ventina di minuti con SGO da solo, una quarantina nella partita mista. Oggi sono 260 visite.

**Partite miste** SGO + STAI contro 2 BARb, 10 minuti (ms media / picco)

| | Isthmus | Comet |
| --- | --- | --- |
| `ControlAM` Init | 2,2 ms, 3626 kb | 0,8 ms, 1008 kb |
| turni di costruzione, pronto al frame | circa 140, 2356 | circa 75, 1353 |
| · un turno di visite (`countPaths`) | 4,3 / 5,6 | 3,8 / 5,0 |
| · strettezza, vie, link, flusso (per turno) | 1,4–3,9 / 5,2 | 0,7–2,9 / 4,6 |
| · una visita | 1,13 / 2,3 | 0,52 / 0,85 |
| · kb in un turno, picco | 487 (le liste dei passi, una volta) | 159 |
| dopo: `lookPoints` (una volta per giro) | 0,51 / 0,57 | 0,34 / 0,43 |
| dopo: una base, un `mtype` e un lato | 1,15 / 1,98 | 0,44 / 0,93 |
| `Update`, tutta la partita | 0,49 / 5,6 | 0,19 / 5,0 |
| `EcoAM` Update (T37: 0,020 / 1,136 e 0,014 / 0,272) | 0,021 / 1,12 | 0,013 / 0,46 |
| sorgenti, percorsi (bot) | 53, 2550 | 55, 2970 |

Dopo la costruzione si allocano 0,07 kb per un turno di distanze e 0 per `lookPoints`. Comet è aperta: 1 strozzo per i veicoli e 1 per gli hover, 0 per gli altri.

**Strozzi migliori su Supreme Isthmus** (cella, centro in elmo, flusso, larghezza in celle, valore, passaggio della cella, vie, posizione a fine partita)

| `mtype` | strozzo |
| --- | --- |
| veh | (20, 27) 4992, 6784: 0,45, 5,1, 0,087, 0,25, 2, 0,53 · (31, 19) 7808, 4736: 0,24, 3,5, 0,070 · (43, 26) 10880, 6528: 0,06, 1,1, 0,056 · (25, 18) 6272, 4480: 0,25, 5,2, 0,048 · (24, 31) 6016, 7808: 0,20, 5,0, 0,040 |
| bot | (19, 28) 4736, 7040: 0,34, 4,1, 0,083 · **(24, 23) 6016, 5760: 0,51, 7,9, 0,065, vie 2: lo strozzo centrale** · (33, 19) 8320, 4736: 0,21, 4,7, 0,044 · (11, 31) 2688, 7808: 0,24, 7,7, 0,031 (4 in tutto) |
| amp | nessuno: l'acqua lo rende largo |
| hov | (43, 26) 10880, 6528: 0,03, 1,3, 0,024 · (5, 25) 1152, 6272: 0,20, 9,4, 0,021 |
| shp e sub | (13, 23) 3200, 5760: 0,63, 10,7, 0,059 · (32, 23) 8064, 5760: 0,17, 4,1 (3,6 sub), 0,041 · (36, 25) 9088, 6272: 0,10, 3,8, 0,026 |

Schizzo di Isthmus per i bot (`#` fuori dalle reti, `@` partenza, `m` sorgente, `.` passaggio sotto il 2,5%, cifra = passaggio × 20, lettere = gli strozzi in ordine; B è lo strozzo centrale, nel mezzo della sua fila):

```
####################........###..........#......
#####################....m.......#.....m........
#######################..0............0.........
#########################0...........0..........
.########################0..@.......0...........
..########################00m......0m...........
m...######################10......00.........m..
....######################1......00.............
.....#####################1.....00....#........#
.....####################1.....m0...............
.########################1.m..m0.....###........
########################1.0..10....######.0000m.
########################10..10.m...######1......
#######################1...10.00....###00.......
#######################1..10.m000...100.........
######################1..10.1...................
######################1.1m.1..#000m000m.......#.
.....#################110.00000..1............#.
.......###############20.m0.....C..............#
.m0..#...#############3.11111@m32222210011..0m..
...m......###########2.11...0.1.####000...0.....
....1..m..###########21m00.m.1#######000...0....
.....1.0..###########32B0.0.1#########000...0...
......10.###########3200.m.1##########0.00...m..
..m00002..#########320m.0.1.##########0..00.....
........2.#########5.0.0.1.###########.0..00....
.........2########50m01.m..###########..m..00...
..........22####35A..002...###########....#.m0..
...m0000011133331@0.002...#############..##...m.
#..........0...0...0#2m...###############.......
..........D...0.0.0011....##################....
......0..m...m..0001#1m...######################
.....0.......0..001000...#######################
....0........0..01m00....#######################
...0....###..0..1000.....#######################
..0....######1..m000....########################
.m.....######1..0000....#######################.
........####00..0m00m..#######################..
...........1....m.00...####################.....
...........0......00..#####################.....
...........0......00..######################....
..m........0......00..######################...m
...........m......0m..########################..
........0.........@....########################.
........0..............#########################
........0............0...#######################
....#...m.............m....#####################
...........#....##.#........####################
```

**Controlli**
- Spec: 3248 successi, 0 falliti, 1 pending (quello che c'era già), in ordine normale e `SPEC_ORDER=reverse`; 387 di SGO, di cui 63 di `ControlAM`. Fra questi uno che rifà passaggio, flusso e strettezza dalla definizione (tutti i percorsi uno per uno, i passaggi sulla fila contati sul percorso) su 8 mappe a caso: uguale. Lo strozzo finto: passaggio, flusso × strettezza, strettezza e vie massimi lì; altura 0 su una cella non raggiungibile; somme di `Score`; i ritocchi del punto 0. `.emmyrc.json` ripristinato.
- Lo stesso calcolo rifatto a parte in Python sui dati della partita di Isthmus: gli stessi strozzi in cima (veh (20, 27) 0,45 / 5,1; bot lo strozzo centrale 0,51 / 7,9). Gli spec hanno trovato un difetto, corretto: gli strozzi dei `mtype` già fatti entravano come sorgenti di quelli dopo.
- 73 prove di mutazione su `ControlAM` e sul punto 0: 6 vive al primo giro, 0 dopo aver aggiunto gli spec.
- StyLua pulito. EmmyLua: 0 errori e 0 warning nei file di SGO, nei loro spec e in `sgo_ally.lua`. `luacheck` 1.2.0: 0 warning e 0 errori (35 file).
- `run_engine_tests.sh`: `RESULT: ok`.
- Partite finali senza sonde (miste, 10 minuti, due mappe): `[AI Loader] error lines: 0`, nessun errore di SGO; le 8 righe di errore sono dell'engine headless e dei widget.

**Domande aperte**
1. La scelta 1 (strozzi sul flusso della sezione) va bene?
2. Correggere le reti di `MapGM` sul bordo fra le celle (proposta sopra)? Oggi `ControlAM`, `EcoAM` (punto d) e tutto quello che usa `NetworkAt` credono raggiungibili gli altipiani di Altair e Death Valley.
3. Le reti uniscono due celle in diagonale anche fra due muri, la visita di `ControlAM` no («niente tagli d'angolo», alla lettera): una cella può stare nella rete senza un percorso. Su Death Valley capita una volta (spot 26, veicoli). Uniformare le reti alla stessa regola?
4. Memoria: 3,6 MB nell'`Init` su Isthmus (7 layer densi per `mtype`, le liste dei passi). Per il calcolo unico del coordinatore: i layer che servono dopo la costruzione sono `PASSAGE`, `WIDTH`, `FLOW`, `WAYS`, `OURS`, `ENEMY` e `LINKS`; `LINE` si potrebbe liberare.

### T37 (agente locale, 1 dicembre 2026) — verificato dal coordinatore

**Fatto**: i ritocchi del punto 0 (commit a parte) ed `EcoAM`, tutti i punti. STAI, `Shard/` e `shard_runtime/` non toccati (sonde e gadget temporanei, tolti). I team di SGO li dice il framework (`self.ai.AIs`). **Da leggere per prime le scelte mie e il risultato sulla prima T2.**

**Il risultato da guardare: la prima T2 spesso non trova posto.** Il T1 si sceglie per primo e prende tutte le celle libere attorno al lab, poi le celle non si sovrappongono. Alla T2 resta solo la X del T1, se è buildabile: con `EXE / ELE / EEE` intero `LNE` passa dalla X (N sulla X, E dietro), altrimenti quasi mai. Nelle partite il team 1 non ha la T2 su nessuna delle due mappe; il team 3 (nelle prove con due SGO) l'ha su tutte e due. Su tutte le celle dove un T1 ci sta, una T2 entra dopo il T1 migliore nel **34%** (Comet, 149 su 438) e nel **62%** (Isthmus, 317 su 509).

**File** (dentro `SGO/`, i suoi spec e `spec/support/sgo_ally.lua`)
- Nuovi: `eco_am.lua` (770 righe), `eco_lists.lua`, `eco_am_spec.lua`.
- `ai.lua`, `modules.lua` (dopo `BlobsAM`); `grid_gm.lua` (`Distances`: passi dalla più vicina di più celle); `territory_am.lua` (`IsHostile`, nemica o contesa, e `VERSION` per classe); `blobs_am.lua`, `enemy_am.lua` (punto 0).

**Scelte mie, da confermare**
1. **Nuclei provvisori prima del lab**: finché il team non ha mai avuto un lab finito, se l'ancora cambia cella i suoi nuclei si liberano e si rifanno attorno alla nuova. Alla lettera («un nucleo scelto resta») il T1 resterebbe attorno alla partenza anche con il lab altrove. Dal primo lab finito in poi restano. Un lab in costruzione conta già come ancora. Se il lab muore l'ancora resta lì finché non c'è un altro lab: tornare alla partenza farebbe scegliere una T2 con un L inventato.
2. **Alla morte di un team si liberano anche i suoi nuclei** (decisione 2 di `sgo-griglie.md`), non solo i gruppi di metallo. Vale anche se la sua AI si ferma.
3. **Numeri**: buildabile se `BUILDABLE` > 0,75 (4 prove su 5); distanza massima 6 celle (1536 elmo) dall'ancora alla cella N, in quadrato; giro di 20 turni.
4. **Varianti del T1**: le 14 forme con almeno 5 E (6 celle con L) e almeno un lato libero, per tutte le 29 disposizioni dell'anello. Punteggio 100, meno 10 per un angolo e meno 15 per un lato che manca (le nano coprono meglio i lati).
5. **X non si prenota**: può finirci un altro nucleo (la N della T2 ci va apposta).
6. **`ANC`** solo per un team che non ha nessun modulo `CCC / ANA / CCC`, e allora quante ne entrano.
7. **Distanza dal fronte**: in passi di cella (diagonale compresa), della cella del nucleo **più vicina** al fronte; la distanza dalla base in linea d'aria, dalla cella L o N. Se si cambia in distanza in linea d'aria i pari merito spariscono, e con loro il secondo criterio.
8. **Più team**: un nucleo a testa, a turno (prima tutti i T1, poi le T2, poi i moduli a rotazione).
9. **Zone di metallo**: «noi» = un team di SGO, «alleato» = gli altri team dell'alleanza; contano anche i geo e gli estrattori in costruzione. Un gruppo non è di nessuno se è tutto in territorio nemico (senza celle nostre o contese) o se tutti gli spot sono presi da alleati o nemici. L'assegnazione si rifà a ogni giro: l'ancora più vicina, senza memoria.
10. **`LabScore(i, teamId)`**: secondo parametro facoltativo. Le celle dei nuclei non sono libere, ma quelle del team che chiede sì (se il lab va altrove si liberano).
11. **`BlobsAM`**: campo `keptVelocity`. Un blob «nasce da un'unione» se prende celle (o, senza celle in comune, un blob vecchio entro 2 celle) da più di un blob vecchio; «si divide» se un blob vecchio finisce in più di uno. I due pezzi di una divisione tengono tutti e due la velocità di prima. Un contatto nuovo o morto entro 2 celle da un blob si confonde con una divisione o un'unione: la velocità resta ferma un giro. **`EnemyAM`**: un contatto visto in aria è mobile per sempre, anche dopo che atterra.

**Come è fatto**
- **Giro di 20 turni** (circa 5 s con SGO da solo, 10 s nella partita mista): turno 1 team, ancore e nuclei persi; turno 2 zone; gli altri, un nucleo per turno finché c'è posto. Un team senza più posto non cerca finché non cambia il territorio (G), un'ancora o un nucleo. Motivo del ritmo: un estrattore impiega altrettanto a nascere e un nucleo si sceglie una volta sola.
- Il **fronte** si calcola solo quando c'è un posto da confrontare (1–2 volte in 10 minuti), al più una volta per giro.
- **Estrattori**: `GetTeamUnitsByDefs`, una chiamata per team dell'alleanza, che dà solo gli estrattori; `GetUnitsInCylinder` sarebbe una per spot, con tutte le unità lì da controllare e anche i nemici che non vediamo. Quelli nemici vengono da `ENEMY_STATIC`, senza chiamate. Lo spot più vicino entro 100 elmo.
- `Nuclei(teamId)`: `kind`, `score`, `SCHEME`, `INDEX` (L o N), `CELLS`, `LETTERS`, `front` e `base` (com'erano alla scelta). `MetalZones(teamId)`: `GROUP`, `SPOTS` (`spot`, `state`, `team`), `COUNT`, `territory`, `threat`.

**Partite miste** SGO + STAI contro 2 BARb, 10 minuti (ms media / picco, senza i controlli; nelle partite SGO non costruisce, quindi l'ancora è la partenza)

| | Comet | Isthmus |
| --- | --- | --- |
| `EcoAM` Update, tutti i turni | 0,014 / 0,272 | 0,020 / 1,136 |
| · team e ancore | 0,019 / 0,028 | 0,029 / 0,067 |
| · zone di metallo | 0,190 / 0,230 | 0,218 / 0,309 |
| · un nucleo (ricerca) | 0,126 / 0,270 | 0,279 / 1,132 |
| · · il fronte | 0,219 (1 volta) | 0,900 / 0,956 (2 volte) |
| `EcoAM` Init | 1,4 ms, 337 kb | 2,0 ms, 414 kb |
| Celle buildabili (> 0,75) / tutte, regioni | 535 / 768, 1 | 617 / 2304, 7 |
| Zone al team 1 / tutte | 41 / 51 | 54 / 60 |
| Spot liberi / nostri / alleati / nemici | 59 / 0 / 21 / 0 | 82 / 0 / 12 / 0 |
| Velocità tenute (blob mobili, per giro) | 41 su 328 | 10 su 153 |
| Velocità massima (T36: fino a 320 e/s) | 240 | 245 |

Nuclei scelti dal team 1 (distanza dal fronte in celle; dall'ancora in elmo):

| | schema | celle | fronte | ancora |
| --- | --- | --- | --- | --- |
| Comet | T1 `XXE / ELE / EEE` | 7 | 24 | 0 |
| | modulo × 3 | 9 | 26, 26, 21 | 923, 1619, 923 |
| Isthmus | T1 `XXE / ELE / EEX` | 6 | 11 | 0 |
| | modulo × 6 | 9 | 17, 14, 14, 14, 7, 5 | 1619, 923, 1536, 1717, 1144, 1999 |

Isthmus, nella partita delle misure: una torre nemica ha liberato l'ultimo modulo, che è rinato nello stesso posto quando le celle si sono liberate, a 1 cella dal fronte.

Schizzi (`@` l'ancora, `.` buildabile, `#` no): Comet e Isthmus team 1; a destra il team 3 di Isthmus con due SGO, che ha la T2.

```
.#......#...     ##############...     ####.......#####
.#.......CCC     #############....     #####......######
.##.###..ANA     #############CCC.     #####......######
..#.###..CCC     ############.ANA.     ######.CCC.######
.#...#...CCC     ############.CCC.     ######.ANA#######
###.CCC..ANA     ###########CCC...     #######CCC.######
###.ANA##CCC     ##########.ANA..#     ...####.E..######
###.CCC##E..     #########E.CCC..#     ...####ENE.######
###..#.E@E..     ...####E@E.#....#     ...####E@E.######
###..##EEE..     .CCCCCCEE####..##     ...####EEE.######
.....#..##..     .ANAANA.#####..##     ..######....#####
........##..     .CCCCCC.####...##     .#########....###
                 .........#.#...##     ############...##
                 ####...CCCCCC.###
                 #####..ANAANA####
                 #####..CCCCCC####
                 ######......#####
```

**Controlli**
- **Ricalcolo indipendente in partita**, in 10 partite (miste e con due SGO; in 8 un gadget crea un lab, estrattori e torri nemiche, uccide il lab e, con due SGO, un team): 122 scelte di nuclei rifatte a forza bruta (fronte, tutte le forme, tutte le celle, punteggio e i due criteri) e, in 4 di queste, 53010 confronti di spot e zone: 0 differenze.
- Spec: 3176 successi, 0 falliti, 1 pending (quello che c'era già), in ordine normale e `SPEC_ORDER=reverse`; 315 di SGO. `.emmyrc.json` ripristinato.
- 171 prove di mutazione: 31 vive al primo giro; dopo aver rafforzato gli spec 10, tutte equivalenti o di sola velocità (celle fuori mappa già non buildabili, liste già ordinate, `CCC/ANA/CCC` ruotato…). Una riga superflua trovata così e tolta.
- StyLua pulito. EmmyLua: 0 errori e 0 warning nei file di SGO, nei loro spec e in `sgo_ally.lua`. `luacheck` 1.2.0: 0 warning e 0 errori (33 file).
- `run_engine_tests.sh`: `RESULT: ok`.
- Partite finali senza sonde (miste, 10 minuti, due mappe): `[AI Loader] error lines: 0`, nessun errore di SGO; le 8 righe di errore sono dell'engine headless e dei widget.
- Il disegno (canale 19) provato negli spec e acceso 8 minuti in headless, senza errori; **non guardato a schermo**.
- Non provato in partita: una mappa di metallo e una partenza in acqua (la prima solo negli spec). Una partenza o un lab su una cella non buildabile non ha T1, alla lettera.

**Domande aperte**
1. **La prima T2**: la N può sostituire una E del T1 dello stesso team (la cella cambia lettera)? Oppure si sceglie il T1 che lascia posto alla T2? Oppure va bene così? Con la prima, la T2 entrerebbe quasi sempre.
2. **Distanza minima dal fronte** per i moduli avanzati? «Quanti ne entrano» ne mette anche a 5 celle dal nemico (Isthmus) o accanto a una torre appena vista (distanza 1, in prova e in partita). Per esempio: mai più vicino al fronte dell'ancora.
3. **«Finché non si conosce nulla»** alla lettera: basta un solo nemico visto in giro e le partenze nemiche non contano più. Aggiungerle finché non si conosce un edificio nemico?
4. **Raggiungibilità**: il modulo non controlla che il posto sia nella stessa rete dell'ancora. Nelle due mappe tutti i nuclei scelti lo sono; su mappe con altipiani isolati potrebbe non esserlo. Una riga con `NetworkAt`, se va bene.
5. L'orientamento dei moduli (`CCC / ANA / CCC` o girato) e di `ANC` non guarda il fronte: le A possono stare dal lato del nemico.

### T36 (agente locale, 1 dicembre 2026) — verificato dal coordinatore

**Fatto**: i due punti. STAI, `Shard/` e `shard_runtime/` non toccati (sonda e gadget di carico temporanei, tolti). **Da leggere per prime le scelte mie**, soprattutto la prima (una regola in più per gli ID).

**File** (tutti dentro `SGO/`, i suoi spec e `spec/support/sgo_ally.lua`)
- Nuovo: `blobs_am.lua` (425 righe, + `blobs_am_spec.lua`); in `modules.lua` dopo `TerritoryAM`, nel `MScheduler` dopo `ThreatAM`.
- `enemy_am.lua` (immobili sconosciuti; `ENEMY.layer`, `x`, `z` per ogni nemico contato), `grid_gm.lua` (`NEAR`, `Regions` con `OUT` e `CELLS`, `GridLayer:IsMarked`), `ai.lua`.
- Spec: `enemy_am`, `grid_gm`, `map_gm` aggiornati; `sgo_ally.lua` (`GetUnitVelocity`, larghezza della mappa, `DrawPoint` e `DrawCircle`).

**Scelte mie, da confermare**
1. **ID, una regola in più (solo mobili)**: con le sole celle in comune gli ID non erano stabili. Un'unità sola che cambia cella fra due calcoli non ha celle in comune: nelle partite miste prendeva un ID nuovo il **47–54%** dei blob, e la velocità restava 0. Il 71–76% di quei casi aveva un blob vecchio libero entro 2 celle. Ora un blob rimasto senza ID prende quello del blob vecchio libero con il centro più vicino, entro 2 celle: ID nuovi **12–16%**. La prova di carico, stesse unità: 38% → 13%. Sta tutta in `BlobsAM:oldNear`: si toglie in un attimo.
2. **«Il più grande»** = più celle; a parità, più metallo. Così «più celle in comune», divisione e unione non si contraddicono. Sceglie per primo il blob nuovo più grande; chi trova già preso il suo blob vecchio prende il secondo, se ha celle in comune.
3. **THREAT_MOBILE non cambia**: un contatto fermo resta in `EnemyAM.LIST` e continua a minacciare come prima (il compito non nomina `ThreatAM`). Esce solo da `ENEMY_MOBILE`.
4. **Metallo stimato di un immobile sconosciuto**: quello di `UnknownMetal` al primo turno in cui lo si conta, poi fisso. Se crescesse con il tempo, i blob immobili cambierebbero a ogni turno.
5. **«Mobile per sempre»**: fino alla morte, anche se il radar lo perde e lo ritrova. Vale anche per un'unità già vista in LOS come mobile. Soglia `STILL` = 0,1 elmo per frame.

**Come è fatto**
- `EnemyAM.UNKNOWN_STATIC` è la lista degli immobili sconosciuti. `EnemyAM.staticVersion` cambia a ogni edificio che arriva o muore e a ogni contatto fermo che arriva, esce o cambia cella; `BlobsAM` rifà gli immobili al suo turno dopo, solo se è cambiata.
- **Mobili**: un giro di 6 turni, G, A, S (uno per turno), poi tre turni senza. Circa 48 frame con SGO da solo, circa 90 (3 s) nella partita mista.
- `KNOWN` (`count`, `armed`, `unarmed`, `THREAT`, e per gli immobili `RANGE` e `factory`), `GUESS` (`count`, `metal`), `reliability`, `POS`, `radius`, `VELOCITY` e `speed`. Centro dalle **posizioni** delle unità (quelle dell'ultimo giro di `EnemyAM`), raggio dalle celle. I fantasmi contano come noti.
- Chi li usa: `Blobs(kind)` (il più grande per primo), `BlobAt(kind, i)`, `BlobByID(id)`, `ENEMY_BASE`. Le tabelle dei blob si riusano: si tiene l'ID, non il blob.
- `NEAR` occupa circa 1,3 MB su Isthmus (2304 celle × 24).
- `GridGM:Regions` ha due parametri facoltativi: `OUT` (liste da riusare) e `CELLS` (le sole celle da cui partire); chi la usava prima non cambia.

**Prova di carico** (Isthmus, 1000 mobili, dal minuto 1 al 4; ms media / picco)

| | sparse | eserciti |
| --- | --- | --- |
| `BlobsAM` Update, tutti i turni | 0,47 / 1,90 | 0,25 / 0,80 |
| · un turno con uno strato | 0,94 / 1,90 | 0,50 / 0,80 |
| · · `Regions` | 0,37 / 0,91 | 0,13 / 0,26 |
| · · centri, raggi, ID | 0,20 / 0,47 | 0,07 / 0,09 |
| `EnemyAM` Update (T33: 1,18 sparse, 0,78 eserciti) | 1,18 / 1,48 | 0,80 / 1,33 |
| `ThreatAM` Update, per confronto | 1,17 / 1,88 | 0,59 / 0,90 |
| kb per turno con uno strato | 1,17 | 0,06 |
| Blob (celle) G / A / S a fine prova | 24 (395) / 21 (93) / 9 (105) | 5 (115) / 6 (59) / 4 (73) |

Uno strato per turno perché tutti e tre insieme farebbero circa 2,8 ms di media su Isthmus sparso. I kb sono la crescita delle liste di celle riusate (massimo 14); le tabelle dei blob non si rifanno (provato negli spec).

**Partite miste** SGO + STAI contro 2 BARb, 15 minuti (ms media / picco, dal minuto 1)

| | Comet | Isthmus |
| --- | --- | --- |
| `BlobsAM` Update | 0,012 / 0,164 | 0,012 / 0,107 |
| · uno strato | 0,019 / 0,102 | 0,021 / 0,102 |
| · immobili (volte) | 0,072 / 0,120 (36) | 0,038 / 0,068 (24) |
| `EnemyAM` Update | 0,017 / 0,108 | 0,017 / 0,048 |
| `BlobsAM` Init | 0,011 ms, 7 kb | 0,012 ms, 7 kb |
| Fine partita, blob G (celle) | 1 (15) | 1 (4) |
| · il più grande: metallo, affidabilità, velocità | 9822, 3%, 27 e/s | 4188, 6%, 76 e/s |
| Blob A, S | 0, 0 | 0, 0 |
| Blob immobili (celle) | 8 (12) | 3 (5) |
| · quello con più metallo, affidabilità | 949, 0% | 464, 100% |
| Contatti fermi visti / diventati mobili | 16 / 9 | 0 / 0 |
| Base: distanza dal centro vero degli immobili | 2690 elmo | 1930 elmo |
| · metallo noto e stimato / vero | 2510 / 35582 | 689 / 24897 |

- **Contatti fermi visti / diventati mobili** (mossi, o visti in LOS come mobili), in tutte le partite di 15 minuti fatte: Comet 42 / 13, 36 / 20, 23 / 1, 41 / 5, 16 / 9; Isthmus 6 / 6, 2 / 0, 0 / 0 (due volte; una quinta, finita al minuto 13,5, 0 / 0). Quasi tutti i mobili fermi si sono mossi prima della fine: ne è rimasto al più uno creduto immobile.
- **Base**: si conosce l'1–12% del metallo immobile, cioè gli avamposti verso di noi: il centro cade a 1800–3100 elmo da quello vero. Da guardare in gioco, oggi è fuorviante come temeva l'utente.

**Controlli**
- **Ricalcolo indipendente in partita** (componenti a forza bruta da tutte le coppie di celle, somme, minacce, centro, raggio, affidabilità, ID, base): 2639 confronti, in sei partite miste e quattro di carico, due miste ancora con la sola regola delle celle in comune: 0 differenze.
- Spec: 3101 successi, 0 falliti, 1 pending (quello che c'era già), in ordine normale e `SPEC_ORDER=reverse`; 240 di SGO. `.emmyrc.json` ripristinato.
- 92 prove di mutazione: 91 viste (14 dopo aver rafforzato gli spec), una equivalente (il conto delle celle in comune che parte da 1 per tutti).
- StyLua pulito. EmmyLua: 0 errori e 0 warning nei file di SGO, nei loro spec e in `sgo_ally.lua`. `luacheck` 1.2.0: 0 warning e 0 errori (30 file).
- `run_engine_tests.sh`: `RESULT: ok`.
- Partite finali senza sonde (miste, 15 minuti, due mappe): `[AI Loader] error lines: 0`, nessun errore di SGO; le 8 righe di errore sono dell'engine headless e dei widget.
- Il disegno (canale 18: G rosso, A azzurro, S blu, immobili viola, base un cerchio giallo) provato negli spec e acceso 8 minuti in headless, senza errori; **non guardato a schermo**.

**Domande aperte**
- La scelta 1 va bene? Senza, ID e velocità dei blob piccoli servono a poco.
- Con i mobili molto sparsi il buco di una cella unisce quasi tutto: nella prova di carico sparsa un solo blob G ha 346 celle su 395 (raggio 5828). È l'effetto di «nessuna soglia» più la cella vuota; nelle partite vere il blob più grande era di una ventina di celle.
- La velocità è lo spostamento del centro: quando due blob si uniscono o si dividono il centro salta (fino a 320 e/s nelle miste, quasi 2000 nel carico). Ignorarla nel giro in cui il blob cambia molto?
- La scelta 3: i contatti fermi devono restare in THREAT_MOBILE?
- Un contatto in volo e fermo (velocità sotto la soglia, strato A) conta come immobile, alla lettera. Non l'ho escluso: un edificio non vola, si può escludere con una riga.

### T35 (agente locale, 1 dicembre 2026) — verificato dal coordinatore

**Fatto**: i ritocchi del punto 0 e `TerritoryAM`. STAI, `Shard/` e `shard_runtime/` non toccati (sonda temporanea in `TerritoryAM` e `ThreatAM`, tolta).

**File** (tutti dentro `SGO/`, i suoi spec e `spec/support/sgo_ally.lua`)
- Nuovo: `territory_am.lua` (+ `territory_am_spec.lua`); in `modules.lua` dopo `CoverAM`.
- `army_lists.lua` (`leganavybattleship` → `mtype = "shp"`, `legfloat` → `floats = true`, un commento per voce), `army_gm.lua` (`UNIT.floats = false` di base), `toolbox.lua` (`isAfloat` legge `floats`; `NewChanged`; `AddThreat` e `RemoveThreat` danno le celle cambiate), `grid_gm.lua` (`Spread` con `min`), `enemy_am.lua` (`ENEMY.afloat`), `threat_am.lua`, `cover_am.lua`.
- Spec: `army_gm`, `grid_gm`, `threat_am`, `cover_am` aggiornati; `sgo_ally.lua` (modulo finto `territoryam` che copia e svuota le liste, `world.groundAt`).

**Come è fatto**
- **Ritocchi**: `legfloat` legge W su una cella con acqua sopra 0, G a terra (da `UNIT.floats`, nessun nome nel codice). **Contatti radar**: `EnemyAM` segna `ENEMY.afloat` (terreno sotto 0 nella posizione esatta del contatto). `UNKNOWN_HITS` ha ora G (a terra), W (in superficie sull'acqua), S (S e W), A. Gli `eyes` e `legvision` restano come sono.
- **`Spread`**: il settimo parametro `min`: con `min`, `TOUCHED` riceve le celle che passano da `min` o più a meno di `min` (una `Spread` negativa; `Trim` poi le porta a 0), senza `min` quelle che erano a 0, come prima. Il caso «torna esattamente a 0» non lo vedrebbe `Trim`, per questo è dentro `Spread`.
- **Eventi**: `ThreatAM` (parte statica) e `CoverAM` hanno `CHANGED` (G, A, S, W: liste riusate, niente tabelle nuove per evento), le passano a `AddThreat`/`RemoveThreat` e poi a `TerritoryAM:Changed`, che le svuota.
- **`TerritoryAM`**: `STATE[classe]` denso con il codice 1 + nostro + 2 × nemico (neutral, ours, enemy, contested), `COUNT[classe][codice]`. `TerritoryAt(class, i)` è calcolato al momento da COVER e THREAT_STATIC (nome dello stato); `Count(class, state)` dà le celle. Niente `Update`. Debug spento, canale 17, una classe alla volta (`drawLayer`, "G" di base), un colore per stato: neutrale bianco, nostro verde, nemico rosso, conteso giallo.
- Una torre in costruzione del nemico conta (T34: minaccia intera); la nostra no (CoverAM).

**Costi** (partite miste SGO + STAI contro 2 BARb, 10 minuti, ally dell'SGO; ms per chiamata di `TerritoryAM:Changed` con `GetTimerMicros`)

| | Comet | Isthmus |
| --- | --- | --- |
| Chiamate (eventi di torri nostre e nemiche) | 34 | 28 |
| ms media / picco | 0,0075 / 0,018 | 0,0075 / 0,018 |
| Celle G e W a fine partita (neutrali / nostre / nemiche / contese) | 692 / 63 / 13 / 0 | 2215 / 76 / 13 / 0 |
| Celle A e S | 768 / 0 / 0 / 0 | 2304 / 0 / 0 / 0 |

Le torri sono poche: le contese non si sono viste in partita (provate solo negli spec); A e S sono neutrali perché non ci sono torri antiaeree o lanciasiluri. W uguale a G: nelle due mappe le torri sono a terra, e un'arma che spara in G spara anche in W.

**Controlli**
- Spec: 3056 successi, 0 falliti, 1 pending (quello che c'era già), in ordine normale e `SPEC_ORDER=reverse`. `.emmyrc.json` ripristinato.
- Ricalcolo da zero contro quello a eventi: negli spec (`assertFromScratch`, dopo ogni passo) e in partita (19 controlli per mappa, ogni 900 frame, stato e conti di tutte e quattro le classi): differenza 0.
- StyLua pulito. EmmyLua: 0 errori e 0 warning nei file di SGO e nei loro spec (restano solo gli hint di prima e gli errori fuori da SGO). `luacheck` 1.2.0: 0 warning e 0 errori su `SGO/`, i suoi spec e `sgo_ally.lua`.
- `run_engine_tests.sh`: `RESULT: ok`.
- Partite miste: `[AI Loader] error lines: 0` in tutte e due, nessun errore di SGO (le 8 righe di errore sono dell'engine headless e dei widget).
- Il disegno di debug (canale 17) provato solo negli spec, **non guardato a schermo**.
- Prove di mutazione non fatte.

**Domande aperte**: nessuna.

### T34 (agente locale, 1 dicembre 2026) — verificato dal coordinatore

**Fatto**: i cinque punti. STAI, `Shard/` e `shard_runtime/` non toccati (sonde e gadget temporanei, tolti). **Da leggere per primi gli altri casi di `ThreatFor`** e la scelta sui contatti radar, qui sotto.

**File** (tutti dentro `SGO/` e i suoi spec)
- `army_gm.lua` (`official`, classe W, `disarm`), `toolbox.lua` (`THREAT_LAYERS`, `ThreatLayerAt`), `threat_am.lua`, `cover_am.lua`, `grid_gm.lua` (`gridSideMax`, `Spread`), `enemy_am.lua` (solo `RANGE` di `ENEMY_STATIC`, ora anche in W).
- Spec: `army_gm`, `threat_am`, `cover_am`, `enemy_am`, `grid_gm`; `sgo_ally.lua`.

**Altri casi di `ThreatFor`** (trovati nelle `UnitDefs` dell'engine, `forceallunits` + Legion; nessuno aggiunto)
1. **`legfloat` e `leganavybattleship`**: classe di movimento da hover, ma per BAR sono `ship` e non `hover`: i siluri «nothover» le colpiscono in acqua. Oggi leggono G. `leganavybattleship` sta solo in acqua: basta `mtype = "shp"` in `army_lists.lua`. `legfloat` va anche a terra: leggerebbe W solo in acqua, come una X.
2. **`armeyes`, `coreyes`, `legeyes`, `legvision`**: edifici che stanno a terra o galleggiano (`needsWater` falso): leggono G anche in acqua. Sono disarmati e costano 32 o 1 metallo: si può lasciare.
3. **Unità di terra in acqua fino a 20**: i siluri «nothover» le possono prendere di mira; il compito dice G, resta G.
4. **`armplat`, `corplat`, `legsplab`** (fabbriche di idrovolanti): `floatOnWater`, ma con 39–50 elmo di immersione e categoria `underwater`: S. Le lascerei così. Niente da fare nemmeno per `armexcalibur` (`ship`, ma sommergibile: S).

**Contatti radar (scelta mia, da confermare)**: con W una nave non avrebbe più visto i contatti solo radar (prima leggeva G + S). Un contatto in superficie ora minaccia G e W, uno sommerso S e W, uno in aria solo A (`UNKNOWN_HITS`).

**Come è fatto**
- **Unità ufficiali**: `UNIT.official`, dal lato del nome (per una copia `_scav`, dal nome dell'unità copiata). `disarm` azzera `RANGE` e `maxRange` **dopo** la categoria, che ha bisogno delle armi vere: un raptor resta `attack`, ma minaccia e gittata sono 0 in ogni classe. `DPS`, `strikeRange` e `strikeDamage` restano (nessuna griglia li legge). In `ENEMY_MOBILE` il loro metallo conta come `UNARMED`.
- **Classe W**: un'arma ci va se fra i bersagli c'è `surface`, `notsub`, `notair`, `nothover` o `empable`, e non è un antiaereo. I siluri «nothover» e «notair» (i comandanti Legion) vanno in S e W, le bombe di profondità (`canbeuw` / `underwater`) solo in S. `DPS` ha anche W (armatura `default`).
- **`armroy`**: le bombe di profondità vanno solo in S, il cannone in G e W, quindi l'unità ha minaccia in G, S, W, con gittata 400 in S e 700 in G e W. Lo spec prova l'una e l'altra cosa.
- `notship` resta solo in G: nessuna unità ufficiale ha un'arma `notship` che spari da sola (solo i boss scavenger).
- **`Toolbox.LAYERS`** (G, A, S) resta lo strato delle unità; **`THREAT_LAYERS`** (G, A, S, W) è ciò che le armi colpiscono. `ThreatLayerAt(UNIT, profondità)` dà l'unica classe da leggere. La profondità della cella è la massima (`TERRAIN.DEPTH`): una X su una cella di riva legge W.
- **THREAT_MOBILE in quattro turni** (S, G, A, W): si rinnova ogni 20 frame con SGO da solo (prima 15), circa 52 (1,7 s) nella partita mista.
- **`Spread`**: righe e colonne fuori mappa già non si scorrevano (T33); ora la gittata si limita a `gridSideMax`, quindi nemmeno il kernel diventa più grande. Conseguenza: su una mappa quadrata, dall'angolo, un'arma che arriva oltre il lato non copre l'angolo opposto (la diagonale). Le unità ufficiali con minaccia arrivano al massimo a 20 celle (`corslrpc`), quindi non cambia niente.
- **Edificio in costruzione**: commento in `ThreatAM:AddStatic`, più una prova.

**Non ufficiali** (`forceallunits` + Legion, 2017 unità): 1670 ufficiali (arm 278, cor 291, leg 266, copie `_scav` 835) e **347 non ufficiali**, di cui 157 avevano una minaccia; ora 0 in tutte e quattro le classi.

| Tipo (copie `_scav` comprese) | Unità | Con minaccia prima |
| --- | --- | --- |
| raptor | 127 | 95 |
| casse e capsule (`loot*`) | 84 | 0 |
| boss scavenger (`armscavengerboss*`, `scavengerboss*`) | 24 | 24 |
| altre scavenger (`scavbeacon*`, `scavmist*`, `scavempspawner`, `scavtacnukespawner`, capsule…) | 26 | 12 |
| palle di Natale (`xmasball*`) | 24 | 0 |
| `squad*` (`squadarmpw`, `squadcorak`…) | 16 | 16 |
| `comeffigylvl*` | 10 | 0 |
| critter | 8 | 0 |
| `nuketest*` | 6 | 6 |
| `meteor`, `volcano_projectile_unit` | 4 | 4 |
| `dbg_sphere*`, `dice`, `dummycom`, `freefusion`, `pbr_cube`, `resourcecheat`, `ceg_test_projectile_unit`, `mission_command_tower` | 18 | 0 |

Le `squad*` sono copie di unità arm e cor ma non hanno il prefisso: per la regola sono non ufficiali.

**Confronto di `ArmyGM` prima e dopo** (2017 unità, stessa partita di prova): categoria, ruolo, strato, mtype, gittata, minaccia e DPS in G, A, S delle unità ufficiali **tutti uguali**; non ufficiali a 0 ovunque. Classi delle 835 ufficiali senza copie: 388 nessuna, 242 GW, 69 GSW, 55 A, 36 GAW, 29 SW, 11 GASW, 4 S (`armtrident`, `corsentinel` e i loro droni), 1 ASW (`armptt2`). Chi spara in G spara sempre anche in W.

**Prova di carico** (Isthmus sparso, 1000 mobili, dal minuto 1 al 4; tre partite per versione, alternate; ms media / picco)

| | T33 (3 turni) | T34 (4 turni) |
| --- | --- | --- |
| `ThreatAM` Update, partita 1 | 0,90 / 1,84 | 1,12 / 1,74 |
| partita 2 | 0,91 / 2,21 | 1,12 / 2,47 |
| partita 3 | 0,89 / 1,70 | 1,15 / 2,40 |
| · raggruppamento (un turno su tre, su quattro) | 0,51–0,54 | 0,74–0,82 |
| · azzeramento | 0,07 | 0,08 |
| · `Spread` dei gruppi | 0,65 | 0,84–0,86 |
| Un giro intero (media × turni) | 2,7 | 4,5 |
| kb per turno | 0,00 | 0,00–0,01 |
| `ThreatAM` Init | 0,15 ms, 388 kb | 0,20 ms, 517 kb |
| Celle con minaccia G / A / S / W | 1842 / 1248 / 554 / – | 1842 / 1237 / 555 / 1843 |

W costa quanto G, e il raggruppamento ha un gruppo in più per unità: media per turno +25%; i picchi oscillano fra una partita e l'altra (1,7–2,5) in tutte e due le versioni.

**Ricalcolo da zero contro incrementale**
- Partite miste (10 minuti, due mappe, un controllo ogni 900 frame): THREAT_STATIC e COVER nelle quattro classi, differenza 0.
- Partita di prova in più (Isthmus, `forceallunits`, 1100 mobili anche navali, aerei e non ufficiali, 120 edifici sempre in cambio: torri, lanciasiluri, galleggianti, un terzo in costruzione, circa 40 non ufficiali): THREAT_STATIC differenza 0; THREAT_MOBILE contro uno `Spread` per unità, a ogni giro (oltre 320 giri), differenza 0; `ThreatFor` di 10 unità vere (`armfig`, `armsub`, `armroy`, `armtl`, `armfhlt`, `armsh`, `armpw`, `armllt`, `armcom`, `armmex`) su tutte le 2304 celle, 7 volte: 0 sbagliati.

**Partite miste** SGO + STAI contro 2 BARb, 10 minuti (ms media / picco)

| | Comet | Isthmus |
| --- | --- | --- |
| `EnemyAM` Update | 0,012 / 0,057 | 0,009 / 0,039 |
| `AlliesAM` Update | 0,070 / 0,343 | 0,054 / 0,220 |
| `ThreatAM` Update | 0,011 / 0,061 | 0,009 / 0,156 |
| `ThreatAM` AddStatic (chiamate) | 0,006 / 0,015 (4) | 0,004 / 0,008 (9) |
| `ThreatAM` RemoveStatic | – | 0,007 / 0,017 (6) |
| `CoverAM` AddTurret | 0,011 / 0,020 (10) | 0,012 / 0,019 (6) |
| kb del primo giro con i gruppi nuovi | 34 | 195 |
| Minuto 9,6: celle statiche G / W | 22 / 22 | 13 / 13 |
| Celle mobili G / W | 94 / 88 | 67 / 65 |
| Celle COVER G / W | 82 / 82 | 56 / 56 |

**Controlli**
- Spec: 185 prove di SGO; con il codice di prima 13 falliscono e 23 vanno in errore.
- `lx test`: 3046 successi, 0 falliti, 1 pending (quello che c'era già), nei due ordini. `.emmyrc.json` ripristinato.
- 50 prove di mutazione, tutte viste (tre dopo aver rafforzato gli spec).
- StyLua pulito. EmmyLua: 0 errori e 0 warning nei file di SGO, nei loro spec e in `sgo_ally.lua` (i 15 errori dell'albero sono fuori da SGO: STAI, `Shard/`, LuaUI, `gadgets.lua`, `.ai-notes/drafts`).
- `luacheck` **non è installato**: non eseguito.
- `run_engine_tests.sh`: `RESULT: ok`.
- Partite finali senza sonde (miste, 10 minuti, due mappe): `[AI Loader] error lines: 0`, nessun errore di SGO; le 8 righe di errore sono dell'engine headless e dei widget.
- I disegni di debug hanno anche W; **non guardati a schermo**.

**Domande aperte**
- I casi 1 e 2 di `ThreatFor`: correggo `leganavybattleship` con `mtype = "shp"` e faccio leggere W in acqua a `legfloat`?
- Contatti radar in W: va bene?

### T33 (agente locale, 1 dicembre 2026) — verificato dal coordinatore

**Fatto**: i quattro punti. STAI, `Shard/` e `shard_runtime/` non toccati (sonde e gadget di carico temporanei, tolti). **Da leggere per prime le eccezioni di `ThreatFor`**, qui sotto: ne servirebbero altre, non le ho messe.

**File** (righe)
- `luarules/gadgets/ai/SGO/`: `threat_am.lua` (193) e `cover_am.lua` (60), nuovi; `grid_gm.lua` (`Spread`, `Trim`, `RangeInCells`), `enemy_am.lua` (le due chiamate, `ENEMY.INDEX`, `ENEMY.layer`, `UnknownMetal` ora pubblica), `allies_am.lua` (le torri), `modules.lua`, `ai.lua`.
- **Non nominato dal compito**, dentro `SGO/`: `toolbox.lua` (`NewThreat`, `AddThreat`, `RemoveThreat`, `THREAT_EDGE` = 1: il codice che `ThreatAM` e `CoverAM` hanno in comune).
- Spec: `threat_am_spec.lua` e `cover_am_spec.lua` nuovi; `grid_gm`, `enemy_am`, `allies_am`, `map_gm` aggiornati; `sgo_ally.lua` (altre unità, `SgoAlly.add`, i due moduli finti che registrano le chiamate).

**Eccezioni di `ThreatFor`: servono altre decisioni** (in gioco c'è solo quella prevista, nave G + S). Categorie e armi lette dalle `UnitDefs` nell'engine:
1. **Nave, doppio conteggio**: 50 unità hanno minaccia sia in G sia in S, ognuna con il metallo intero, quindi una nave le conta due volte: 43 comandanti ed esche (laser in superficie e laser subacqueo) e `armroy`, `corroy`, `armcrus`, `corcrus`, `armlun`, `corsok`, `coramph`.
2. **Nave, bombe di profondità**: le armi di `armroy`, `corroy`, `armcrus`, `corcrus`, `armlun`, `corsok`, `armtrident`, `corsentinel` e dei loro droni colpiscono solo `canbeuw` e `underwater`: stanno in S ma **non** colpiscono le navi. Solo i siluri «nothover» (21 armi) le colpiscono.
3. **Edifici galleggianti** (51, strato G: cantieri, torri, radar…): i siluri «nothover» li colpiscono, ma oggi leggono solo G.
4. **Unità X in acqua fino a 20** (82 tipi X): leggono G; i siluri «nothover» le possono prendere di mira quando sono in acqua.

Le prime due si chiudono in `ArmyGM` (per esempio una minaccia `ship` a parte, calcolata dalle armi), senza altre eccezioni in `ThreatFor`; la 3 è un «galleggiante = come una nave».

**Come è fatto**
- **`GridGM:Spread(layer, i, value, range, edge, TOUCHED)`**: kernel in cache `KERNELS[range][edge]`, a righe (il disco è contiguo per riga: i bordi si controllano una volta per riga, non per cella). `TOUCHED`, facoltativo, riceve le celle che erano a 0. `Trim(layer, i, R, min)` riporta a 0 i valori sotto la soglia (0,5 metallo) nel quadrato intorno. Gittata in celle = `ceil(gittata / 256)`, anche per torri e copertura: un'arma da 300 copre 2 celle.
- **THREAT_MOBILE**: gruppi per strato e gittata (`GROUPS[layer]`), con il metallo per cella; i gruppi di un tipo di unità sono in cache (`HITS[UNIT]`). Si legge la cella dell'ultimo giro di `EnemyAM` (`ENEMY.INDEX`), senza richiedere le posizioni all'engine. Chi non è ancora stato contato o è fuori mappa non conta.
- **Diviso in tre turni, uno strato per turno** (S con il raggruppamento, poi G, poi A): ogni strato si azzera e si riempie nello stesso turno, quindi è sempre completo e non serve un secondo buffer. Motivo, 1000 unità sparse su Isthmus: in un turno solo 2,5 ms di media e 2,9 di picco; in tre 0,9 e 1,6. THREAT_MOBILE si rinnova ogni 15 frame con SGO da solo, circa 42 (1,4 s) nella partita mista.
- **Contatti solo radar**: `UNKNOWN_RANGE` = 600 elmo (3 celle). È la mediana della gittata più lunga dei mobili armati arm, cor e leg: 600 in aria, 600 sommersi, 620 anfibi, 625 a terra.
- **`CoverAM`**: senza `Update`, non è nel `MScheduler`. `AlliesAM` tiene `TURRETS`; un'unità con lo stesso ID ma tipo o cella diversi vale come un'altra torre. Una torre in costruzione non copre. Una torre che cambia team dentro l'alleanza può sparire e tornare fra due giri, se il passaggio cade a metà giro.
- **Debug**: spenti, canali 15 (viola statica, rosso solo mobile) e 16 (`aquaGlass`). Provati nell'engine headless accesi, nessun errore; **non guardati a schermo**.

**Prova di carico** (Comet 768 celle, Isthmus 2304; 1000 unità mobili del team nemico, 36 tipi di terra e aria più 10 navali dove c'è acqua, sempre in LOS, in movimento, `NullAI`; «sparse» su tutta la mappa, «eserciti» in quattro quadrati da 1400 elmo; dal minuto 1 al 4, 1080 turni; ms media / picco)

| | Comet sparse | Comet eserciti | Isthmus sparse | Isthmus eserciti |
| --- | --- | --- | --- | --- |
| Celle con mobili | 256 | 152 | 482 | 139 |
| `EnemyAM:countMobiles` | 0,63 / 0,93 | 0,58 / 0,96 | 1,18 / 1,50 | 0,78 / 1,05 |
| `ThreatAM` Update (un turno) | 0,57 / 1,35 | 0,37 / 0,70 | 0,90 / 1,58 | 0,48 / 0,73 |
| · raggruppamento (un turno su tre) | 0,28 / 0,47 | 0,26 / 0,37 | 0,52 / 0,77 | 0,44 / 0,52 |
| · azzeramento | 0,03 / 0,05 | 0,02 / 0,04 | 0,07 / 0,13 | 0,03 / 0,06 |
| · `Spread` dei gruppi | 0,45 / 1,31 | 0,26 / 0,67 | 0,65 / 1,47 | 0,30 / 0,68 |
| Tutto in un turno, stesso codice | 1,61 / 3,03 | 1,04 / 1,47 | 2,48 / 2,87 | 1,28 / 1,57 |
| kb per turno, `EnemyAM` e `ThreatAM` | 0,01 | 0,01 | 0,01 | 0,00–0,01 |
| Celle con minaccia G / A / S | 715 / 604 / 156 | 698 / 376 / 62 | 1842 / 1248 / 554 | 826 / 346 / 246 |

I kb sono a regime (massimo 2,8, la crescita delle liste; escluse le chiamate in cui passa il garbage collector). Prima di `Spread` a righe e dei gruppi in cache: 1,93 / 2,66 su Comet sparse. Fra una partita e l'altra la velocità della macchina cambia: i confronti valgono a grandi linee.

**Partite miste** SGO + STAI contro 2 BARb, 15 minuti (ms media / picco, dal minuto 1 al 14,7)

| | Comet | Isthmus |
| --- | --- | --- |
| `EnemyAM` Update | 0,021 / 0,698 | 0,018 / 0,098 |
| `AlliesAM` Update | 0,100 / 0,720 | 0,089 / 0,370 |
| · confronto delle torri | 0,002 / 0,026 | 0,001 / 0,022 |
| `ThreatAM` Update (mobile) | 0,015 / 0,134 | 0,012 / 0,131 |
| `ThreatAM` AddStatic (chiamate) | 0,003 / 0,006 (3) | 0,004 / 0,007 (8) |
| `ThreatAM` RemoveStatic | 0,006 / 0,012 (3) | 0,011 / 0,017 (6) |
| `CoverAM` AddTurret | 0,008 / 0,015 (18) | 0,009 / 0,015 (12) |
| `CoverAM` RemoveTurret | 0,015 / 0,020 (5) | 0,015 / 0,016 (4) |
| `ThreatAM` Init | 0,05 ms, 100 kb | 0,14 ms, 388 kb |
| kb del primo giro con un nemico (i gruppi nuovi) | 34 | 130 |
| Minuto 14,7: mobili noti, celle mobile G / A / S | 55, 164 / 0 / 0 | 57, 171 / 0 / 0 |
| Celle statiche G (massimo visto: 12 e 13) | 0 | 0 |
| Torri nostre, celle COVER G / A / S | 13, 90 / 0 / 0 | 8, 82 / 0 / 0 |

Nelle partite miste le minacce statiche vere sono poche (3 e 8 edifici aggiunti): la prova dice poco su quella parte. **Confronto con il ricalcolo da zero** (ogni 900 frame, THREAT_STATIC dagli edifici di `EnemyAM` e COVER dalle torri di `AlliesAM`): 116 confronti, differenza massima 0, nessun valore negativo.

**Controlli**
- `lx test`: 3033 successi, 0 falliti, 1 pending (quello che c'era già), nei due ordini. `.emmyrc.json` ripristinato.
- 90 prove di mutazione sui punti nuovi, tutte viste (quattro dopo aver rafforzato gli spec).
- StyLua pulito; EmmyLua: 0 errori e 0 warning nei file di SGO, nei loro spec e in `sgo_ally.lua`.
- `luacheck` **non è installato** e la copia nella scratchpad vecchia non c'è più: non eseguito.
- `run_engine_tests.sh`: `RESULT: ok`.
- Partite finali senza sonde (miste, 10 minuti, due mappe): `[AI Loader] error lines: 0`, nessun errore di SGO; le 8 righe di errore sono dell'engine headless e dei widget.

**Domande aperte**
- Le quattro eccezioni di `ThreatFor` qui sopra.
- Un edificio nemico **in costruzione** minaccia con il metallo pieno da quando lo si vede (conta così anche in `ENEMY_STATIC`): va bene?
- `meteor`, `nuketest*` e `volcano_projectile_unit` hanno gittata di circa 120 celle e minaccia > 0: non sono unità di un team nemico normale; se servisse, un'eccezione in `army_lists.lua`.

### T32 (agente locale, 1 dicembre 2026) — verificato dal coordinatore

**Fatto**: i cinque punti. STAI, `Shard/` e `shard_runtime/` non toccati (sonde temporanee per le misure, tolte).

**File** (righe)
- `luarules/gadgets/ai/SGO/`: `enemy_am.lua` (319), `allies_am.lua` (125), `damage_am.lua` (123), `scouted_am.lua` (71), nuovi; `modules.lua`, `ai.lua` (i quattro in `MScheduler`), `army_lists.lua` e `sgo-unita.md` (`legkeres` → `break`).
- **Non nominati dal compito**, dentro `SGO/`: `toolbox.lua` (`LAYERS` e `LayerAt(UNIT, depth)`, che scioglie X), `grid_gm.lua` (`DrawCell(map, …)`, usata anche da `MapGM`, e il tipo di `GridLayer.LIST`), `map_gm.lua` (`drawCell` la chiama).
- Spec: uno per modulo (49 prove), una prova d'avvio in più in `map_gm_spec.lua`, e un aiuto comune `spec/support/sgo_ally.lua` (il mondo finto dei quattro, con il `GridGM` vero).

**Moduli**
- **`EnemyAM`**: `ENEMIES[unitID]` e `LIST` (gli stessi dati in fila) con `set` = `los`, `radar` o `ghost`: un insieme solo per costruzione. `UNIT` è `nil` per chi è visto solo al radar (il tipo che l'evento dà non si usa). `STATICS[unitID]` → `BUILDING` (`id`, `UNIT`, `INDEX`, `POS`, `layer`). `ENEMY_STATIC` (sparso): `BUILDINGS`, `metal`, `METAL[G/A/S]`, `RANGE[G/A/S]` (la più lunga), `factory`; alla morte di un edificio si riconta solo la sua cella. `ENEMY_MOBILE[kind][layer]` (denso): `ARMED`, `UNARMED`, `UNKNOWN`; si azzerano solo le celle del turno prima (`MOBILE_CELLS`).
- **`AlliesAM`**: `OWN[teamId]` e `ALLY`, sparsi (come nel catalogo: densi sarebbero circa 440 kb per team su Isthmus), cella = `ARMED`, `UNARMED`, `TURRETS`, `BUILDINGS`, ognuno con `G`, `A`, `S`. Un team a turno; `ALLY` si costruisce a parte e si scambia a giro finito, quindi **va letta ogni volta da `self.ai.alliesam.ALLY`**.
- **`DamageAM`**: `DAMAGE` (sparso), cella = `G`, `A`, `S`, `frame`. ×0,9 ogni 300 frame con `math.floor`.
- **`ScoutedAM`**: `SCOUTED` (denso, 0 = mai vista) e `Age(i)`. 128 celle a turno.
- Debug: canali 11 (nemici), 12 (alleati), 13 (danni), 14 (viste). I tasti del widget arrivano a 9, ma il widget parte dal primo canale disegnato: basta accendere un modulo per volta. Provato nell'engine headless con i quattro accesi, nessun errore; **non guardato a schermo**.

**Scelte**
- **X**: sommerso se `TERRAIN.DEPTH` della cella è **oltre 20** (`MAX_SHALLOW` di `movedefs.lua`, la profondità massima delle unità di terra).
- **Solo radar**: metallo stimato 30 + frame / 90 (la regola di `loshst.lua`); strato dall'altezza: oltre 50 elmo sopra terreno o acqua = A, sotto −15 = S (la profondità minima dei sommergibili), altrimenti G. Nel gadget la posizione di un contatto radar è esatta (accesso pieno in lettura): l'errore del radar non c'è.
- **Nemico** = team di un'altra alleanza, esclusa gaia. Le unità di categoria `object` (cappelli) non si contano in nessuna griglia; un'unità in costruzione non si conta in `AlliesAM`, ma un edificio nemico in costruzione sì (si aggiunge una volta, all'entrata in LOS).
- **Cambio di team**: l'engine manda `UnitTaken` (→ `UnitDead`), poi rifà gli eventi di LOS, poi `UnitGiven`: i moduli si aggiornano da soli (letto nel sorgente di Recoil; nelle partite non è capitato).
- **Danno**: al massimo il metallo dell'unità; non contano paralisi, urti e cadute (arma negativa), colpi della propria alleanza. Un colpo **senza attaccante** conta (in STAI no): l'attaccante può essere morto prima dell'arrivo del colpo. Il calo non si rimanda a ogni colpo (in STAI sì, e una cella sempre sotto tiro non calava mai).
- `EnemyAM` tiene da sé chi è sul radar (`ONRADAR`), senza `PerceptionHandler`: sono gli stessi eventi, letti una volta.

**Numeri** (engine 2026.09; partite `h_sgo_vs_barb` di 10 minuti; ms media / picco, kb medi per chiamata, escluse le chiamate in cui passa il garbage collector)

| Modulo | Comet Init | Comet Update | Isthmus Init | Isthmus Update |
| --- | --- | --- | --- | --- |
| `EnemyAM` | 0,10 ms, 149 kb | 0,002 / 0,020 ms, 0 kb | 0,27 ms, 581 kb | 0,002 / 0,084 ms, 0 kb |
| `AlliesAM` | 0,01 ms, 2 kb | 0,007 / 0,030 ms, 0,08 kb (max 2,5) | 0,01 ms, 2 kb | 0,007 / 0,076 ms, 0,08 kb (max 2,5) |
| `DamageAM` | < 0,01 ms, 1 kb | 0,001 / 0,005 ms, 0 kb | < 0,01 ms, 1 kb | 0,001 / 0,005 ms, 0 kb |
| `ScoutedAM` | 0,01 ms, 16 kb | 0,019 / < 0,05 ms, 0 kb | 0,02 ms, 64 kb | 0,018 / < 0,05 ms, 0 kb |

Celle marcate a fine partita, uguali sulle due mappe: ENEMY_STATIC 0, ENEMY_MOBILE 0, ALLY 1, OWN 1, DAMAGE 0, SCOUTED 11. **Dicono poco**: SGO ha solo il comandante fermo e BARb non lo attacca mai.

Per questo ho fatto anche partite **SGO + STAI contro 2 BARb** (copia di `g_2stai_vs_2barb.txt`, 15 minuti; un turno ogni 13 frame, ci sono anche i 9 moduli di STAI):

| | Comet | Isthmus |
| --- | --- | --- |
| `EnemyAM` Update, ms | 0,018 / 0,070 | 0,025 / 0,102 |
| `AlliesAM` Update, ms; kb | 0,108 / 0,600; 1,0 (max 13) | 0,077 / 0,226; 0,9 (max 12) |
| `DamageAM` Update, ms | 0,007 / 0,035 | 0,009 / 0,032 |
| `ScoutedAM` Update, ms | 0,036 | 0,048 |
| Eventi di `EnemyAM`, ms | 0,002–0,005 / 0,022 | 0,001–0,003 / 0,021 |
| `UnitDamaged`, ms (chiamate) | 0,002 / 0,025 (4032) | 0,003 / 0,020 (4221) |
| Minuto 14,5: LOS / radar / fantasmi / edifici noti | 6 / 12 / 1 / 4 | 0 / 1 / 0 / 6 |
| Celle: ENEMY_STATIC; MOBILE armato, non armato, sconosciuto | 3; 4, 2, 7 | 6; 0, 0, 1 |
| Celle: ALLY e OWN / DAMAGE / SCOUTED | 47 / 40 / 375 su 768 | 15 / 40 / 449 su 2304 |

I ms di `ScoutedAM` qui comprendono la sonda (circa 15 µs a turno). I kb di `AlliesAM` sono le tabelle di `Spring.GetTeamUnits` e le celle nuove.

**Confronto con l'engine** (due partite miste di 12 minuti, un controllo ogni 900 frame, fino a 220 unità nemiche per controllo): l'insieme di ogni unità contro `Spring.GetUnitLosState` (LOS, radar, «tipo noto») → **0 differenze**; edifici in LOS mancanti 0, edifici noti già morti 0. Metallo di ALLY contro la somma dell'engine: uguale, o diverso di poche unità finite o morte dopo l'ultimo giro.

**`CELLS_PER_TURN` = 128**: 64 celle costano circa 12 µs, 128 circa 20 (35 con più unità). Con un turno ogni 4 frame le 2304 celle di Isthmus si rivedono in 72 frame (2,4 s); con altre AI sullo stesso client di più (13 frame a turno: 234, 8 s).

**Controlli**
- `lx test`: 2999 successi, 0 falliti, 1 pending (quello che c'era già), nei due ordini. `.emmyrc.json` ripristinato.
- 71 prove di mutazione (i quattro moduli, `Toolbox.LayerAt`, la registrazione, `DrawCell`), tutte viste (quattro dopo aver rafforzato lo spec).
- StyLua pulito; EmmyLua: 0 errori e 0 warning nei file di SGO, nei loro spec e in `sgo_ally.lua` (due esecuzioni).
- `luacheck` **non è installato**; con la copia 1.2.0 rimasta nella scratchpad di una vecchia sessione (può sparire): 0 warning, 0 errori sui 22 file.
- `run_engine_tests.sh`: `RESULT: ok`.
- Partite: `[AI Loader] error lines: 0` in tutte; le 8 righe di errore delle `h_sgo_vs_barb` sono dell'engine headless e dei widget. Le partite finali di 10 minuti sulle due mappe sono senza sonde.

**Domande aperte**
- Ordine: un modulo che leggerà `ALLY` dentro lo stesso turno vede il giro prima; con 8 team e un turno ogni 4 frame `ALLY` è vecchia di circa un secondo (32 frame). Va bene per TERRITORY?
- Un edificio nemico morto **fuori vista** si toglie subito (l'evento di morte arriva comunque, come in STAI): è un piccolo imbroglio, lo si tiene?
- Un contatto radar che è in realtà un edificio conta come mobile sconosciuto finché non lo si vede: si vuole distinguerlo dalla velocità (come faceva STAI)?

### T31 (agente locale, 1 dicembre 2026) — verificato dal coordinatore

**Fatto**: i tre punti. STAI, `Shard/` e `shard_runtime/` non toccati.

1. `UNIT.isBuilding` → `UNIT.isImmobile` in `army_gm.lua`, con il commento sul campo dell'engine. Negli spec e nelle intestazioni di `sgo-unita.md` il nome vecchio non c'era.
2. `ArmyExceptions` in `army_lists.lua` (`armexcalibur`, `armuwgeo`), applicata da `ArmyGM:exceptions` in fondo a `newUnit`, quindi prima di categorie, ruoli e minaccia. **Scelta**: vale anche per le copie `_scav`, come i ruoli. Effetto: la categoria di `armexcalibur` passa da `attack` a `sub`. Aggiornate le due righe di `sgo-unita.md` (per `armexcalibur` anche la categoria).
3. Mappe di metallo: `self.metalMap = true` quando `simplifyMetals` semplifica; `SPOT_GROUPS` vuoto e nessun `group` nelle celle (regola rinviata alla fase 5).

**Prove nuove**: eccezioni applicate prima della categoria e alle copie `_scav`; ogni nome della tabella è un file di `units/` e ogni campo esiste in `UNIT`; i tre geotermici sommersi hanno uguali `mtype`, `LAYER`, `minWaterDepth`, `maxWaterDepth`, `needsWater` (calcolati da `ArmyGM` sui valori letti dai loro file; le categorie di bersaglio sono inventate nello spec; non confrontati con un dump dell'engine); più di 1024 spot finti → nessun gruppo.

**Controlli**
- `lx test`: 2949 successi, 0 falliti, 1 pending (quello che c'era già), nei due ordini. `.emmyrc.json` ripristinato.
- StyLua pulito; EmmyLua: nei file di SGO solo hint, 0 errori e 0 warning; luacheck 1.2.0: 0 warning, 0 errori sui 13 file. `luacheck` non è installato: usata ancora la copia nella scratchpad di una vecchia sessione, che può sparire.
- `run_engine_tests.sh`: `RESULT: ok`.
- `h_sgo_vs_barb`, 2 minuti: `[AI Loader] error lines: 0`, nessun errore di SGO (le 8 righe di errore del riepilogo non nominano SGO). Init: `ArmyGM` 14,2 ms, `MapGM` 38,7 ms.
- Non provato su una mappa di metallo vera.

### T30 (agente locale, 30 novembre 2026) — verificato dal coordinatore

**Fatto**: i cinque punti del compito. STAI, `Shard/` e `shard_runtime/` non toccati.

**File** (righe): `luarules/gadgets/ai/SGO/map_gm.lua` (476), `spec/luarules/gadgets/ai/SGO/map_gm_spec.lua` (618, 27 prove).

**`BUILDABLE_SUB`**: `buildable()` = due chiamate a `footprintRoom(unitName)` → layer denso nuovo, con `armshltx` e `armshltxuw` (sagoma 12 × 12, 192 elmo, per tutti e due).

**Bordi**: `keepInMap(POINTS, halfX, halfZ)` toglie i punti in cui la sagoma esce dalla mappa (toccare il bordo va bene); le metà vengono da `UnitDefs[defID].xsize` e `zsize` (quadretti da 8). `fraction` con nessun punto vale 0. Con queste sagome restano 5 punti dentro, 3 sul bordo, 2 negli angoli: ai bordi compaiono i valori 0,33, 0,5 e 0,67.

**Gruppi**: `spotGroups()` = `spotsInCells()` (metalli e poi geo, solo quelli in una cella) → `linkSpots(SPOTS, SPOT_LINK)` → `chainFrom` → `newSpotGroup(n, SPOTS)`. Gruppi in ordine del primo spot, spot in ordine di indice, celle in ordine di indice. Distanza sul piano X–Z, il limite è compreso. `GROUP` = `SPOTS`, `metal`, `POS`, `CELLS`; il campo `group` delle celle resta. **CAUTION**: `SPOT_LINK` non deve scendere sotto la diagonale di una cella (363), altrimenti due spot della stessa cella potrebbero finire in gruppi diversi.

**Distanza scelta: `SPOT_LINK` = 512.** Prove sulle posizioni vere degli spot (stesso algoritmo, fuori dal gioco; a 512 coincide con il gioco). Distanza dallo spot più vicino, mediana: 476 (Comet), 471 (Isthmus). «Largo» = distanza massima fra due spot di uno stesso gruppo.

| D | Comet: gruppi / spot max / soli / largo | Isthmus: gruppi / spot max / soli / largo |
| --- | --- | --- |
| 384 | 73 / 2 / 66 / 380 | 84 / 3 / 76 / 382 |
| 448 | 65 / 2 / 50 / 439 | 66 / 3 / 50 / 536 |
| **512** | **51 / 4 / 29 / 1199** | **60 / 3 / 42 / 536** |
| 576 | 45 / 4 / 23 / 1377 | 58 / 4 / 40 / 906 |
| 640 | 27 / 16 / 6 / 3227 | 56 / 4 / 36 / 906 |
| 768 | 11 / 55 / 2 / 8281 | 40 / 6 / 16 / 2272 |
| 896 | 4 / 68 / 0 / 8281 | 29 / 32 / 12 / 8443 |

- Da 640 in su su Comet la catena prende mezza mappa (16 spot, poi 55): il limite utile è sotto circa 580.
- Su Isthmus fra 496 e 574 i gruppi non cambiano (nessun arco dell'albero di copertura minimo fra 495 e 575), e 512 ci sta dentro: ci sono le terne (16).
- Su Comet fra 496 e 574 cambiano (53 → 45 gruppi). 512 ha più margine dal salto di 576 → 640 e gruppi più compatti. Con 576 si unirebbero altri 6 spot soli.

**Reti**: invariate. **Debug**: `drawRoom(ROOM, colour, channel)` per i due layer, `BUILDABLE` `greenGlass` sul canale 2, `BUILDABLE_SUB` `blueGlass` sul canale 3. Le reti passano ai canali **4–10** (veh … air). Il widget cambia canale solo con i tasti 1–9: il 10 è la rete aerea (una sola, tutta la mappa), che non si può selezionare. Non guardato a schermo.

**Numeri** (partite `h_sgo_vs_barb` di 2 minuti; su Isthmus copia dello startscript con `Supreme Isthmus v2.1`; conteggi con un dump temporaneo, tolto prima delle partite per i ms)

| Celle per frazione di `BUILDABLE` | 0 | 0,2 | 0,33 | 0,4 | 0,6 | 0,67 | 0,8 | 1 | > 0 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Comet prima | 102 | 18 | – | 53 | 164 | – | 53 | 378 | 666 |
| Comet dopo | 102 | 18 | 0 | 45 | 64 | 4 | 53 | **482** | 666 |
| Isthmus prima | 1523 | 54 | – | 68 | 80 | – | 50 | 529 | 781 |
| Isthmus dopo | 1523 | 46 | 8 | 57 | 42 | 11 | 50 | **567** | 781 |

| Celle per frazione di `BUILDABLE_SUB` (nuovo) | 0 | 0,2 | 0,33 | 0,4 | 0,6 | 0,67 | 0,8 | 1 | > 0 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Comet | 768 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| Isthmus | 1537 | 62 | 4 | 50 | 50 | 2 | 68 | 531 | 767 |

Nessuna cella ha spazio in tutti e due i layer; insieme coprono 666 celle su Comet (mappa asciutta) e 1548 su 2304 su Isthmus.

| Gruppi (spot per gruppo: quanti gruppi) | Prima (celle adiacenti) | Dopo (512) |
| --- | --- | --- |
| Comet, 80 spot | 60: 1 spot 42, 2 spot 16, 3 spot 2 | 51: 1 spot 29, 2 spot 17, 3 spot 3, 4 spot 2 |
| Isthmus, 94 spot | 74: 1 spot 62, 2 spot 4, 3 spot 8 | 60: 1 spot 42, 2 spot 2, 3 spot 16 |

Celle per gruppo: dopo, uguali agli spot per gruppo (su queste due mappe ogni spot ha la sua cella).

| `MapGM` Init (tre partite) | Comet | Isthmus |
| --- | --- | --- |
| Prima (T28) | 36,8–38,3 ms, 542 kb | 78,6–81,5 ms, 1699 kb |
| Dopo | 37,3–40,3 ms, 561 kb | **103,0–105,0 ms**, 1763 kb |

I circa 25 ms in più su Isthmus sono il secondo layer (`buildable` in T28 costava 28 ms); una volta per partita, nel frame 0.

**Controlli**
- `lx test`: 2945 successi, 0 falliti, 1 pending (quello che c'era già). `.emmyrc.json` ripristinato. Questa volta non ho rifatto l'ordine inverso né le prove di mutazione.
- StyLua 2.5.2 pulito; luacheck 1.2.0: 0 warning, 0 errori sui 13 file (`luacheck` non è installato sulla macchina: usata la copia rimasta nella scratchpad di una sessione precedente, che può sparire); EmmyLua 0.24.0: 0 errori e 0 warning nei file di SGO e nei loro spec.
- `run_engine_tests.sh`: `RESULT: ok`.
- Otto partite (una con il dump e tre pulite per mappa) più due di partenza: nessun errore di SGO, `[AI Loader] error lines: 0`; le 8 righe di errore sono dell'engine headless e dei widget.

**Domande aperte**
- Mappe di metallo: `simplifyMetals` tiene uno spot ogni 512 elmo, la stessa distanza di `SPOT_LINK`; in teoria gli spot tenuti si concatenano in un solo gruppo enorme (prima: celle alterne, quindi molti gruppi). Non provato su una mappa di metallo. Serve una regola a parte (nessun gruppo, o gruppi a riquadri)?

### T29 (agente locale, 30 novembre 2026) — verificato dal coordinatore (elenco delle classificazioni da controllare dall'utente)

**Fatto**: colori del debug in `Toolbox`, `ArmyGM` con le liste a mano, elenco delle classificazioni in `.ai-notes/sgo-unita.md` (**da controllare dall'utente**, sezione 1 per prima). STAI, `Shard/` e `shard_runtime/` non toccati.

**File** (righe)
- `luarules/gadgets/ai/SGO/`: `toolbox.lua` (24, nuovo), `army_gm.lua` (548, nuovo), `army_lists.lua` (353, nuovo), `map_gm.lua` (394), `modules.lua` (11: `ArmyGM` prima di `MapGM`).
- `spec/luarules/gadgets/ai/SGO/`: `army_gm_spec.lua` (599, 27 prove, nuovo), `map_gm_spec.lua` (491: la prova d'avvio di SGO controlla anche `ArmyGM`).

**Parte A**: `Toolbox.COLOURS` = `red`, `green`, `blue`, `aqua`, `yellow`, `purple`, `white`, `black` e gli stessi in trasparenza (alfa 0,3) con il suffisso `Glass` (`redGlass`…). `MapGM` disegna solo con quelli, stessi valori di prima; l'elenco dei colori a rotazione (gruppi, reti) è `CYCLE`, locale in `map_gm.lua`.

**Parte B, `ArmyGM`** (`"global"`, `armygm`)
- Macro: `Init()` = `roles`, `units`, `builds`, `classify`, `threats`, `features`, `EchoUnits`.
- Tabelle: `UNITS[nome]` e `DEFS[defId]` (la stessa tabella per unità), `FEATURES[nome]`, `ROLES[nome]`.
- Una unità: `newUnit(defId, unitDef)` = `sideOf(name)`, `body(UNIT, unitDef, PARAMS)`, `movement(UNIT, unitDef)` (`mtypeOf`, `layerOf`), `builder(UNIT, unitDef)`, `economy(UNIT, unitDef, PARAMS)`, `sensors(UNIT, unitDef)`, `weapons(UNIT, unitDef)`.
- Armi: `weapon(UNIT, weapon, weaponDef, SETS)`, `armament(UNIT, weapon, weaponDef, PARAMS, set, SETS)`, `dpsOfSets(SET)`.
- Quando ci sono tutte: `builds()`, `classify()` (`categoryOf(UNIT, unitDef)`, `roleOf(UNIT)`), `threats()`. Categorie: funzioni locali corte, vince il primo test (`anyCategory`, `economyCategory`, `strategicCategory`, `airCategory`…).
- Debug: `EchoUnits()`, una riga per unità (nome, lato, mtype, strato, livello, categoria, ruolo) con `DebugEnabled = true`.

**Campi di `UNIT`**
- Identità: `name`, `defId`, `side`, `techLevel`, `unitGroup`, `category`, `role` (nil se in nessuna lista).
- Corpo: `metalCost`, `energyCost`, `buildTime`, `hp`, `xsize`, `zsize` (quadretti da 8), `isBuilding`, `canCloak`, `stealth`, `sonarStealth`, `isTransport`, `isLRPC`.
- Movimento: `speed`, `mclass`, `mtype`, `LAYER`, `minWaterDepth`, `maxWaterDepth`, `needsWater`.
- Costruzione: `isBuilder`, `isFactory`, `buildSpeed`, `canAssist`, `canResurrect`, `BUILDS` (nomi), `FACTORIES` (fabbriche che un mobile costruisce).
- Economia: `extractsMetal`, `needGeo`, `energyMake` (anche l'upkeep negativo dei solari), `energyUse`, `windGenerator`, `tidalGenerator`, `energyStorage`, `metalStorage`, `energyConv`, `metalConv`.
- Sensori: `sightDistance`, `airSightDistance`, `radarDistance`, `sonarDistance`, `radarDistanceJam`, `seismicDistance`.
- Armi: `RANGE`, `DPS`, `THREAT` (ognuna con `G`, `A`, `S`), `maxRange`, `threat`, `paralyzer`, `strikeRange`, `strikeDamage`, `antiNuke`, `shieldRadius`, `carries`.
- `FEATURE`: `name`, `metal`, `energy`, `reclaimable`, `blocking`, `unitName` (dal `fromunit` di BAR: rottami e anche «heap»).

**Scelte**
- **Strato** (`LAYER`): G superficie, A aria, S sommerso, **X** come in STAI (superficie a terra, sommerso in acqua profonda). Viene dalle categorie di bersaglio di BAR (`canbeuw`, `underwater`), non dal nome: un edificio che galleggia è G.
- **Arma → strato**, dai bersagli (`onlyTargets`): A se è fatta per gli aerei; S se è subacquea e accetta i sommergibili; G se accetta la superficie. Un'arma può valere per G e S. Un siluro vale solo per S (altrimenti minaccerebbe i carri vicino alla costa), quindi **non conta come minaccia per le navi**. Le armi che sparano anche agli aerei senza essere antiaeree (laser del comandante) non contano per A.
- **DPS**: danno contro l'armatura dello strato (per A l'armatura `vtol`, per S `subs`) × salve × proiettili / ricarica, più un secondo dell'acido o del fuoco che il colpo lascia. Armi alternative (`weapons_group`): quelle sempre attive più l'insieme migliore. I paralizzatori danno gittata e non DPS.
- **Fuori da gittata, DPS e minaccia**: scudi, antinuke, armi finte, armi che lanciano solo droni, e le armi che sparano solo a comando (`manualFire`, `targetable`: nuke, EMP, dgun), tenute in `strikeRange`/`strikeDamage`. Minaccia 0 anche per i cannoni a lunga gittata (`islrpc`).
- **mtype**: regole di `ArmyHST`, più le classi `epic*` (T4) che lì finivano in `veh`/`bot`.
- **Lato**: prefissi in cima al file; `_scav` in fondo al nome = `scav`, con il ruolo dell'unità copiata.
- **Costruttori** dai dati dell'engine (`isBuilder` + cosa costruisce), controllati contro `unitgroup`: in arm, cor e leg le eccezioni sono 6 (le 3 spie, `corvacct` e `legmohobpct` che sono pezzi di altre unità, `leginfestor` che ha gruppo `weapon`).

**Numeri**

| Partita | Unità | `ArmyGM` Init | Tenuti | `ArmyHST` Init | Tenuti |
| --- | --- | --- | --- | --- | --- |
| normale | 593: arm 251, cor 255, leg 6, unknown 81 | 12,7–13,1 ms, 6.277 kb | 2.556 kb | 27,8 ms, 6.003 kb | 4.160 kb |
| con Legion | 837: arm 251, cor 255, leg 250, unknown 81 | 16,8–17,9 ms, 8.989 kb | 3.594 kb | 41,9 ms, 12.259 kb | 5.896 kb |
| `forceallunits` | 2017: arm 278, cor 291, leg 266, raptor 127, scav 966, unknown 89 | 48,7–80,9 ms, 22.277 kb | 8.358 kb | 142,9 ms, 47.309 kb | 14.066 kb |

Prima colonna di kb = allocati durante `Init`; «tenuti» = dopo una `collect`, nel gadget di prova. `unknown`: cappelli, casse, critter, oggetti di prova. Senza la modoption di Legion i 6 `leg` sono quelli fuori dalla cartella `Legion` (droni, `leghaap`, `leghaca`, `legnanotcbase`, un cappello). Costruibili partendo dai comandanti: arm 190, cor 187, leg 194.

**Confronto con `ArmyHST`** (arm e cor, 506 unità; partita con Legion; i due moduli girano sugli stessi `UnitDefs`)

| Campo | Diverse | Perché |
| --- | --- | --- |
| fabbrica | 0 | |
| costruttore (fa fabbriche) | 0 | |
| mtype | 10 | galleggianti che l'engine non segna come edifici (nano, scudi, `*respawn`) e mine navali: `veh` → `sub`. Con `forceallunits` 26: si aggiungono le classi `epic*` |
| livello | 372 | scala diversa: `ArmyHST` conta i passi dal comandante (0–6), qui è il `techlevel` (1, 1,5, 2, 3) |
| edificio | 37 | 18 oggetti (cappelli), 10 nano, 7 mine, 2 scudi galleggianti: immobili ma non `isBuilding` per l'engine |
| strato | 47 | 40 edifici galleggianti S → G; 6 (`mex`, depositi) G → X; `armexcalibur` G → S |
| gittata G | 40 | fuori nuke, antinuke, scudi, juno, EMP, mine, armi finte; `thor` e i droni |
| gittata A | 12 | 8 caccia (lì 0) e `armliche`, che l'engine segna come caccia; 3 antiaerei con l'arma finta |
| gittata S | 11 | armi finte e nuke di spie, crawler, sommergibili nucleari |
| nano | 0 | |

Difetti di `ArmyHST` visti qui (STAI non toccato): **`threat` e `maxRange` sono 0 per tutte le unità** (`or self._juno_` è una tabella, sempre vera: 0 unità su 837 con minaccia; qui 381); il DPS degli antiaerei è circa 0 (legge il danno di default); quello del comandante è 111.298 (conta il dgun); `corvamp` e `cortitan` hanno le liste scambiate, `coruwmmm` è fra i depositi, `armconsul` punta a `amracv`, che non esiste.

**Rimaste a mano** (`army_lists.lua`, un ruolo per unità, nomi al singolare): attacco `scout`, `raider`, `artillery`, `rocketer`, `battle`, `break`, `amphibious`, `spider`, `paralyzer`, `subkiller`, `coastbreaker` (nuovo), `antiair` (chi colpisce anche a terra); costruttori `engineer`, `miner`; torri `popup1/2`, `llt`, `specialt`, `heavyt`, `laser2`, `naval1/2` (nuovi), `coast1/2`, `plasma`, `lol`, `torpedo1/2`, `torpedoground`, `aa1`, `aabomb`, `aaheavy`, `aa2`, `flak`; `eyes`. Tutto il resto è ricavato.
- Liste di STAI tolte perché ricavabili: costruttori, rez, spie, trasporti, radar, jammer, sonar, caccia, bombardieri, siluranti, cannoniere, antinuke, crawler, economia, depositi, muri, mine, scudi, juno, tattici, nuke, targeting. Tolte anche `heavyAmphibious` e `cloakables`.
- Non portate: `techPenalty`, `factoryMobilities`, `factoryExitSides`, `mobilityEffeciencyMultiplier`, `cleanable`, `mexUpgrade`, `t1tot2factory`.
- Ruoli nuovi da controllare: 77 Legion, 4 arm, 6 cor. Per Legion ho deciso per somiglianza e confrontato con i ruoli di BARb (nella tabella). **Diverse da STAI**: 8, fra cui ho **scambiato `corerad` e `cormadsam`** fra `aabomb` e `aaheavy` (per costo e gittata `corerad` è il gemello di `armcir`, `cormadsam` di `armferret`).

**Controlli**
- `lx test`: 2937 successi, 0 falliti, 1 pending (quello che c'era già), nei due ordini. `.emmyrc.json` ripristinato.
- StyLua 2.5.2 pulito; luacheck 1.2.0: 0 warning, 0 errori sui 13 file; EmmyLua 0.24.0: 0 errori e 0 warning nei file di SGO e nei loro spec (due esecuzioni finali; 13 hint in `army_gm.lua`, `self` non usato).
- Prove di mutazione: 53 cambi ad `army_gm.lua`, tutti visti tranne uno equivalente (il controllo di `DebugEnabled` in `EchoUnits`); per cinque ho aggiunto prove.
- Lo spec controlla anche che ogni nome delle liste sia un file di `units/` e abbia un ruolo solo.
- `run_engine_tests.sh`: `RESULT: ok` (6 file per lato, controllo negativo rilevato).
- Tre partite `h_sgo_vs_barb.txt` di 2 minuti: nessun errore di SGO, `[AI Loader] error lines: 0`; le 8 righe di errore sono dell'engine headless e dei widget, come in T28.
- Le prove con Legion e `forceallunits` usano copie dello startscript e un gadget di confronto temporaneo, tolti. I colori **non sono stati guardati a schermo**.

**Domande aperte**
- Siluri: la minaccia verso le navi va in G (e allora tocca anche la terra vicino all'acqua), o serve un quarto strato per le navi?
- `LAYER` X: va bene una lettera sola per gli anfibi, da sciogliere con la profondità della cella?
- `armexcalibur` è un sommergibile con la classe di movimento `boat3`: mtype `shp` (regola di `ArmyHST`), strato S. `armuwgeo` nei file di BAR non ha `minWaterDepth` (i gemelli cor e leg sì): risulta di terra. Si corregge a mano o si lascia?
- `leghive`/`legfhive` (categoria `hive`) non hanno ruolo: equivalgono a una torre media? Per gittata e minaccia contano 0, come le altre portadroni: si stima la minaccia dai droni?
- 25 mobili armati T3/T4 o degli scavenger restano senza ruolo: servono?
- `isBuilding` qui vuol dire «immobile» (nano e mine compresi): va bene?

### T28 (agente locale, 30 novembre 2026) — verificato dal coordinatore

**Fatto**: `GridGM:GetCell` per indice e `MapGM` con le griglie statiche. STAI, `Shard/` e `shard_runtime/` non toccati.

**File** (righe)
- `luarules/gadgets/ai/SGO/map_gm.lua` (392, nuovo), `modules.lua` (9: `MapGM` dopo `GridGM`), `grid_gm.lua` (456).
- `spec/luarules/gadgets/ai/SGO/map_gm_spec.lua` (486, 19 prove, nuovo), `grid_gm_spec.lua` (386: cambia solo la prova di `GetCell`).

**Parte A**: `GetCell(i, layer)` → dati della cella se marcata, altrimenti `nil`; `i` `nil` (posizione fuori mappa da `PosToIndex`) dà `nil`.

**Parte B, `MapGM`** (ambito `"global"`, `internalName` `mapgm`)
- Macro: `Init()` = `terrain`, `passable`, `resources`, `spotGroups`, `networks`, `buildable`, `DrawDebug`. Le risorse vengono prima delle reti, che ne contano gli spot.
- Primitive: `cellPoints(CELL, OFFSETS, POINTS)` (posizioni nella cella, `x, y, z` di fila), `fraction(POINTS, test, defID)` → 0–1, `exampleID(unitName)` → id, o `nil` e `Warn`. Le usano sia `passable` sia `buildable`.
- **TERRAIN**: `terrain()`, `cellGround(CELL)` → minimo, massimo, pendenza; `passable()`. Layer densi `TERRAIN.LOWEST`, `HIGHEST`, `DEPTH`, `SLOPE`, `PASSABLE[mtype]`.
- **RESOURCES**: `resources()`, `metalSpots()`, `simplifyMetals(SPOTS)`, `scanSpots(SPOTS, field)`. `METALS` (copie degli spot con il campo `metal`), `GEOS`, `RESOURCES` (layer sparso: `METALS`, `GEOS`, `metal`, `group`). Gruppi: `spotGroups()`, `newSpotGroup(n, cells)`, `middleOf(SPOTS)`, `appendSpots(LIST, SPOTS)`; `SPOT_GROUPS[n]` = `CELLS`, `SPOTS`, `metal`, `POS`.
- **NETWORKS**: `networks()`, `floodNetworks(mtype)`, `networkSpots(mtype)`, `NetworkAt(mtype, i)` → numero, 0 se nessuna (anche con mtype sconosciuto o `i` `nil`). `NETWORKS[mtype]` layer denso; `NETWORK_DATA[mtype][n]` = `area` (celle), `METALS`, `GEOS`.
- **BUILDABLE**: `buildable()`; layer denso `BUILDABLE`.
- **Debug**: `DrawDebug()`, `drawSpots()`, `drawBuildable()`, `drawNetworks()`, `drawCell(i, colour, label, channel)`. Spento: `self.drawDebug = false` in `Init`, con il commento che dice come accenderlo. Serve anche il widget «Shard Help: Draw and timer» (`shard_help_draw`, `enabled = false`), acceso **prima** dell'avvio della partita (o `/luarules reload` dopo): le griglie si disegnano una volta sola, in `Init`. Canali: 1 spot e gruppi, 2 costruibile, 3–9 reti (veh, bot, amp, hov, shp, sub, air).

**Scelte**
- **Pendenza**: quarto valore di `Spring.GetGroundNormal` (0 piano, 1 verticale). È la pendenza che l'engine confronta con il `maxslope` delle unità; dalle altezze a 32 elmo una parete stretta si appiattirebbe. Campioni ogni 32 elmo, come le altezze (64 per cella). Misurato: le celle oltre 0,2 di pendenza sono 187 con passo 32, 199 con 16 e 199 con 8 (Comet); 597, 632, 632 (Isthmus). Il passo 16 è esatto (è la risoluzione della mappa delle pendenze), ma quadruplica i campioni di TERRAIN; tenuto 32 perché per ora nessuno usa `SLOPE`.
- **Profondità**: quella del campione più basso della cella (una cella di costa ha profondità > 0).
- **Soglia** `PASSABLE_FRACTION` = 0,5 («più di metà dei punti»: almeno 5 su 9). Reti con le altre soglie, e con il solo centro (il metodo di STAI):

| Reti (di cui da 1 cella) | > 0 | > 0,3 | **> 0,5** | > 0,7 | tutti | solo centro |
| --- | --- | --- | --- | --- | --- | --- |
| Comet veh | 1 (0) | 1 (0) | **3 (2)** | 3 (2) | 1 (0) | 3 (2) |
| Comet hov | 1 (0) | 1 (0) | **2 (1)** | 4 (3) | 1 (0) | 1 (0) |
| Comet bot, amp | 1 (0) | 1 (0) | **1 (0)** | 1 (0) | 4 (3) | 1 (0) |
| Isthmus veh | 20 (8) | 5 (2) | **3 (0)** | 6 (1) | 8 (5) | 9 (5) |
| Isthmus bot | 23 (8) | 12 (9) | **3 (0)** | 4 (1) | 9 (3) | 13 (9) |
| Isthmus amp | 1 (0) | 1 (0) | **1 (0)** | 2 (1) | 7 (3) | 1 (0) |
| Isthmus hov | 1 (0) | 1 (0) | **1 (0)** | 4 (2) | 7 (4) | 1 (0) |
| Isthmus shp, sub | 4 (0) | 4 (0) | **4 (0)** | 4 (0) | 4 (0) | 4 (0) |

- **Punti**: 9 = i centri delle 3 × 3 parti della cella. BUILDABLE: centro e centri dei quattro quarti; conta come costruibile ogni risposta diversa da 0 (unità e rottami riciclabili non bloccano). Provato nell'engine: la `y` di `TestMoveOrder` non conta (0 differenze) e `TestBuildOrder` aggancia da solo la posizione alla griglia (0 differenze con `Pos2BuildPos`).
- **Metallo**: `map:GetMetalSpots` non lo dà, quindi `MapGM` legge `mex_metal<n>` dai game rules param con `Spring.GetGameRulesParam` (stesso ordine degli spot). È il valore dello spot finder (circa 2300 per uno spot normale), non il reddito.
- **`simplifyMetals`**: stessa regola di STAI (uno spot ogni 2 × 2 celle oltre 1024), in un solo passaggio; non perde gli spot sui bordi dei quadrati. Se scatta, il metallo è quello degli spot tenuti.
- **Air**: frazione 1 ovunque, quindi una rete sola, senza casi a parte.
- **Nomi**: unità d'esempio con `game:GetTypeByName`; se manca un'unità, `Warn` e nessuna rete per quel tipo.

**Numeri** (partite di 2 minuti; `[Shard timer]`; per ms e kb tre partite, kb sempre uguali)

| | Comet (768 celle) | Isthmus (2304 celle) |
| --- | --- | --- |
| `GridGM` Init | 1,9 ms, 641 kb | 5,9–6,0 ms, 1985 kb |
| `MapGM` Init | 36,8–38,3 ms, 542 kb | 78,6–81,5 ms, 1699 kb |
| STAI `GridHST` Init | 0,7 ms, 353 kb | 1,9–2,0 ms, 1073 kb |
| STAI `MapHST` Init | 8,9–9,2 ms, 1041 kb | 27,2–31,9 ms, 3220 kb |
| `MapGM` per passo: terrain / passable / networks / buildable | 9 / 6 / 2 / 18 ms | 29 / 19 / 3 / 28 ms |
| Spot di metallo / geo / celle con spot / gruppi | 80 / 0 / 80 / 60 | 90 / 4 / 94 / 74 |
| BUILDABLE: celle a 0 / 0,2 / 0,4 / 0,6 / 0,8 / 1 | 102 / 18 / 53 / 164 / 53 / 378 | 1523 / 54 / 68 / 80 / 50 / 529 |
| Celle costruibili (> 0) | 666 | 781 |

`MapGM` costa 2,5–4 volte `MapHST` in tempo (9 punti invece di 1, BUILDABLE, pendenza) e la metà in memoria; una volta per partita, nel frame 0. Gli altri passi stanno sotto 1 ms.

| Reti: numero (celle della più grande; metallo e geo che contiene) | Comet | Isthmus |
| --- | --- | --- |
| veh | 3 (726; 80, 0) | 3 (1103; 74, 4) |
| bot | 1 (765; 80, 0) | 3 (1193; 74, 4) |
| amp | 1 (765; 80, 0) | 1 (2267; 90, 4) |
| hov | 2 (735; 80, 0) | 1 (2198; 90, 4) |
| shp | 0 | 4 (513; 6, 0) |
| sub | 0 | 4 (499; 6, 0) |
| air | 1 (768; 80, 0) | 1 (2304; 90, 4) |

**Osservazioni**
- **Acqua**: serve una seconda prova. Con `armshltxuw` su Isthmus 767 celle hanno spazio (491 piene), e nessuna cella ne ha sia per il lab di terra sia per quello sommerso: un secondo layer raddoppia la copertura della mappa (781 + 767 celle) e, se la prova fosse una sola, le celle d'acqua resterebbero sempre a 0.
- **Bordi**: le celle sul bordo della mappa non superano 0,6 (0,4 negli angoli), perché la sagoma nei quarti esterni esce dalla mappa. Su Comet 100 delle 164 celle a 0,6 sono di bordo. La frazione lì è quindi bassa anche se il terreno è buono.
- **Gruppi**: quasi tutti da uno spot solo (Comet 60 gruppi per 80 spot, Isthmus 74 per 94, al massimo 3 celle): celle di 256 elmo adiacenti sono più strette della distanza fra gli spot di una base.
- **Quando**: `Init` gira al frame 0 con una sola unità in campo, quindi comandanti e edifici non alterano BUILDABLE (49 posizioni su 49.152 provate su Comet rispondono «occupata da un'unità», e contano come libere).

**Controlli**
- `lx test`: 2910 successi, 0 falliti, 1 pending (quello che c'era già). `.emmyrc.json` ripristinato.
- StyLua 2.5.2 pulito; luacheck 1.2.0: 0 warning, 0 errori sui 9 file; EmmyLua 0.24.0: 0 errori, 0 warning (13 hint in `SGO/`, quasi tutti `self` non usato).
- Prove di mutazione sullo spec: 11 cambi al codice (soglia, punti, passo, gruppi, semplificazione, reti, profondità, debug), tutti visti; per uno ho aggiunto una prova.
- Lo spec avvia SGO intera con `shard_null` (globale, alleanza, team), quindi è anche la prova d'avvio di SGO (decisione del 30 novembre).
- `run_engine_tests.sh`: `RESULT: ok` (6 file per lato, controllo negativo rilevato).
- Partite di 2 minuti su Comet e Isthmus: nessun errore di SGO, `[AI Loader] error lines: 0`; le 8 righe di errore sono dell'engine headless e dei widget, come in T27.
- Disegno provato nell'engine headless su Isthmus (widget e `drawDebug` accesi solo per la prova): oltre 12.000 forme sui 9 canali, nessun errore. **Non visto a schermo**: va guardato in gioco.
- Per i numeri ho modificato per un momento `SPIKE_MS` in `loader/timers.lua` (0,5) e aggiunto una sonda a `map_gm.lua`; tutto ripristinato, fuori dal commit.

**Domande aperte**
- BUILDABLE in acqua: un secondo layer con `armshltxuw`, o un layer solo con il massimo dei due?
- Bordi della mappa: va bene la frazione bassa, o si contano solo i punti in cui la sagoma sta nella mappa?
- Gruppi di spot: bastano le celle adiacenti, o si allarga (spot entro 2 celle)? Così CONTROL_POINTS avrebbe quasi un punto per spot.
- Soglia 0,5: le reti da 1 cella (Comet veh e hov) si scartano, o restano?

### T27 (agente locale, 30 novembre 2026) — verificato dal coordinatore

**Fatto**: scheletro di SGO e `GridGM` sul branch `sgo1`. STAI, `Shard/` e `shard_runtime/` non toccati.

**File** (righe)
- `luarules/gadgets/ai/SGO/`: `boot.lua` (18), `ai.lua` (14; `SGO = class(ShardAI)`, `MScheduler` e `BScheduler` vuote), `modules.lua` (7; `GridGM`, `UnitHandler` del runtime), `behaviours.lua` (2; tabella vuota), `behaviourfactory.lua` (25; sul modello di quella di STAI: dà a un'unità i behaviour elencati per il suo nome, nessuno di default; quella di `Shard/` usa il globale `ai`), `grid_gm.lua` (463).
- `spec/luarules/gadgets/ai/SGO/grid_gm_spec.lua` (386, 30 prove).
- `luaai.lua`: voce `SGO`, «Shard Grid Overview - experimental AI by @pandaro».
- `.ai-notes/tools/startscripts/h_sgo_vs_barb.txt`: `f_stai_vs_barb.txt` con SGO al posto di STAI.

**Registrazione altrove** (grep su nomi di AI, `SimpleConstructorAI`, `GetTeamLuaAI`): nessun'altra lista. Il loader prende ogni AI di `luaai.lua` che ha `luarules/gadgets/ai/<nome>/boot.lua`; le altre liste di nomi sono solo in `tools/StartScripts/` e negli spec del loader (fixture proprie).

**`GridGM`** (ambito `"global"`; `internalName` `gridgm`). Cella di 256 elmo, scritta solo in `basicGridInfo`. Indice `i = (X - 1) * gridSideZ + Z`.
- Macro: `Init()` = `basicGridInfo`, `createCells`, `buildNeighbours`, `resetFlood`, cache dei kernel `KERNELS`.
- Geometria: `basicGridInfo()`, `createCells()`, `cellCentre(X, Z)` (posizione nuova, con l'altezza del suolo).
- Conversioni (nomi di STAI): `GridToIndex(X, Z)`, `IndexToGrid(i)` (nuova), `IsCellInGrid(X, Z)`, `PosToGrid(pos)`, `RawPosToGrid(x, y, z)`, `PosToIndex(pos)`, `RawPosToIndex(x, z)`, `PosToCell(pos)`, `RawPosToCell(x, z)`, `GridToPos(X, Z)`, `GridToRawPos(X, Z)`, `RawPosIsInMap(x, y, z)`, `isInMap(pos)`, `GetCell(X, Z, layer)` / `GetCell(pos, layer)`.
- Vicini: `buildNeighbours()` riempie `NEIGHBOURS[i]` (8) e `NEIGHBOURS4[i]` (4), liste in ordine di indice, bordi esclusi; `adjacentCells(X, Z, orthogonal)`.
- Flood fill: `Flood(i, accept, out, NEIGHBOURS)` → `out, n` (`out` nuova se `nil`; `NEIGHBOURS` di default a 8, `self.NEIGHBOURS4` per 4); `Regions(accept, NEIGHBOURS)` → lista di regioni ordinate per indice più basso. Iterativo in ampiezza (la lista `out` fa da coda: ordine BFS dentro una regione), `floodSeen[i]` con un numero di giro, `nextStamp()`, `floodFrom(...)`, `resetFlood()`. Una cella rifiutata da `accept` viene marcata e non si richiede due volte.
- Area e anello: `AreaCells(X, Z, R, out)`, `RingCells(X, Z, R, out)` → numero di celle; ordine di indice, bordi esclusi, svuotano la coda di `out` lasciata da una chiamata più lunga.
- Propagazione: `Spread(layer, i, value, range)` su un `GridDense` (scrive in `layer.VALUES`, nessuna allocazione dopo il primo kernel); `spreadKernel(range)` (offset e pesi, una volta per `range`); `range` 0 = solo la cella.
- Layer: `NewLayer(resetCell)` → `GridLayer` (sparso, copiato da STAI: `Get`, `GetMarked`, `Mark`, `Unmark`, `Clear`, `resetCell`); `NewDense(default)` → `GridDense` (`VALUES` di `gridArea` numeri: `Get(i)`, `Set(i, v)`, `Add(i, v)` → nuovo valore, `Clear()`, `Max()` → valore più alto e indice più basso che lo tiene).

**Cambiamenti rispetto a `gridhst.lua`**
- Tolti `areaCells` (lista dei dati marcati intorno a una cella), `getCellsFields`, `sumCellsFields`: li sostituisce `AreaCells`; se servono si rifanno sopra le primitive. Tolti `gridSizeDouble` (non usato) e la chiamata a vuoto `self:isInMap(POS)` in `createCells`.
- `map` dal modulo (`self.map`), non il globale.
- `GridToPos`/`GridToRawPos`: `nil` e `Warn` se la cella è fuori dalla griglia (prima: se il centro era fuori dalla mappa; è la stessa cosa). `PosToGrid` e `isInMap` chiamano le versioni «Raw».
- `floodStamp` riparte da 0 a 2^24 (gli interi dell'engine sono esatti fin lì).

**Millisecondi di `Init`** (`[Shard timer summary]`, una chiamata; `run_engine_game.sh`, 2 minuti contro BARb)

| Mappa | Celle | `GridGM` Init |
| --- | --- | --- |
| Comet Catcher Remake 1.8 (8192 × 6144 elmo) | 32 × 24 = 768 | 1,94 ms |
| Supreme Isthmus v2.1 (12288 × 12288 elmo) | 48 × 48 = 2304 | 5,76 ms |

Circa 2,5 µs per cella. Righe `[Shard timer]`: 0 (sotto la soglia dei picchi di 10 ms); `GridGM` compare nella riga `[Shard timer summary]`. Le dimensioni vengono dall'header SMF delle mappe. La seconda partita ha usato una copia dello startscript con un'altra mappa, nello scratchpad.

**Controlli**
- `lx test`: 2891 successi, 0 falliti, 1 pending (quello che c'era già). `.emmyrc.json` ripristinato.
- StyLua 2.5.2: pulito sui file nuovi e su `luaai.lua`.
- luacheck 1.2.0: 0 warning, 0 errori sugli 8 file.
- EmmyLua 0.24.0: 0 errori, 0 warning sui file nuovi; 7 hint (`self` non usato in `Name`/`internalName`/`Scope` di `GridGM` e di `SGO` e in `NewLayer`, `y` non usato in `RawPosToGrid`, che tiene la firma di STAI). Per arrivarci: annotazioni `---@type` su `DebugEnabled`, `floodStamp`, `KERNELS`, `VALUES` in `Max`, e `---@diagnostic disable-next-line: call-non-callable` in `boot.lua`.
- `run_engine_tests.sh`: `RESULT: ok` (6 file per lato, controllo negativo rilevato).
- Partite: SGO parte (`AI team 1 hosted by player 0`), il commander resta fermo, nessuna riga di errore del loader (`[AI Loader] error lines: 0`), nessun errore di SGO. Le 8 righe di errore sono dell'engine headless e dei widget (shader, `gui_pip`, `AdvSky`).

**Domande aperte**
- Connettività di default di `Flood`/`Regions`: 8 (come `TopologyFooded` e `Blobbing`). Va bene?
- `Spread` lavora solo sul layer denso; serve anche una versione per il layer sparso?
- `GetCell` accetta ancora posizione o coordinate (come in STAI): tenerla così o dividerla in due?
- Nessuno spec di avvio di SGO con `shard_null` (il compito non lo chiede): l'avvio è provato solo nell'engine.

### T26 (agente locale, 30 novembre 2026) — verificato dal coordinatore

**Fatto**: i cinque controlli della CI di BAR in locale. Base `50bd47b34f` (merge-base con `master`, uguale a `origin/master`), testa `bab6f739c1`; 161 file `.lua` cambiati (158 senza `.ai-notes/`). Corretto il framework: commit `c812fe9f0d` «Shard runtime: clear the type check findings left in the framework» (7 file). STAI e `Shard/` non toccati.

| Controllo | Esito | Cosa resta |
| --- | --- | --- |
| 1. StyLua 2.5.2, righe cambiate | **non passa** | 2 punti in `STAI/taskshst.lua` (righe 814-817 e 1050); 4 punti in `.ai-notes/` (`drafts/ShardAILoader.lua` 318, 662, 775; `tools/engine_tests_gadget.lua` 126), che nella PR non ci sarà. Framework pulito |
| 2. luacheck 1.2.0, righe aggiunte | **non passa** per 1 punto di STAI | `STAI/scoutbst.lua:252` (W582, negazione prima del confronto). Nessun altro avviso sui 161 file; framework pulito |
| 3. `lx test`, ordine normale e inverso | passa | 2861 successi, 0 falliti, 1 pending, nei due ordini, prima e dopo le correzioni |
| 4. EmmyLua 0.24.0 contro la base | **non passa** | 5 errori nuovi (STAI e `Shard/`) e 522 warning netti, massimo 460 (senza `.ai-notes/`) |
| 5. runner headless di BAR | passa | 24 su 24, 0 falliti, compresi i 6 `shard/*` e `ai_stai_factory_rect.lua` |

**Controllo 4 in numeri**
- Su `bab6f739c1` con `.ai-notes/`: 7 errori (2 in `.ai-notes/drafts/ShardAILoader.lua`: righe 367 e 504), 548 warning, massimo 478.
- Senza `.ai-notes/` (come sarà la PR), prima delle correzioni: 5 errori, 527 warning, massimo 460. Dopo: 5 errori, 522, massimo 460.
- Anche l'altro limite (warning rimasti nei file cambiati) si misura: 522 su un massimo di 921, passa.
- I 5 errori (`undefined-global`, bloccano da soli): `STAI/buildersbst.lua` 360 e 375 (`minDist`), 361 e 376 (`maxDist`); `Shard/taskqueuebehaviour.lua:225` (`value`).
- Warning per area, per esecuzione: STAI 353–357 (spec di STAI 11), `Shard/` 82–83, widget `shard_help_draw.lua` 79, `shard_runtime/` e loader **0**, spec e test del framework **0**.
- File di STAI e `Shard/` con più warning (una esecuzione): `targethst` 42, `buildingshst` 42, `Shard/taskqueuebehaviour` 42, `armyhst` 39, `buildersbst` 27, `labsbst` 22, `maphst` 21, `raidbst` 15.
- Circa 160 warning nuovi cadono in file non toccati (inferenza): lo script li riporta ma non li conta.

**Corretto nel framework** (EmmyLua; alcuni punti compaiono solo in certe esecuzioni, per questo in T25 il framework risultava a 0)
- `spring_lua/unit.lua`, `AreaRepair` **e `RestoreTerrain`**: tolta `local gid = self:Unit_to_id(unit)`. `unit` era un globale mai definito (`nil`), `Unit_to_id(nil)` dà `nil` e `gid` non era usato: **nessun effetto** sugli ordini. Nessun controllo l'aveva segnalato come errore. In STAI e `Shard/` nessuno chiama i due metodi (grep).
- `spring_lua/map.lua`: `maxX`, `maxZ` dichiarati `number`.
- `api.lua`, `ordercodec.lua` (le funzioni `VFS.Pack*` prendono più valori, gli stub ne dichiarano uno), `spec/.../unithandler_spec.lua`, `luaui/Tests/shard/test_unit_dead.lua` e `test_ordercodec.lua`: solo righe `---@diagnostic`.

**Lasciato al coordinatore: `luaui/Widgets/shard_help_draw.lua`**
- È il widget di disegno di Shard del 2016, recuperato com'era (`enabled = false`; comandi `ShardDraw*`). Non è in `shard_runtime/` né nel loader e il compito non lo nomina: non toccato. StyLua e luacheck non lo segnalano.
- 79 warning EmmyLua (quasi tutti `need-check-nil` e `call-non-callable` sui font, più `unnecessary-if` e 2 `param-type-mismatch`): più di trenta.
- Stima, non rifatta con lo script: senza quei 79 warning si arriverebbe a circa 443, sotto il massimo di 460 (togliendo il file cambia un poco anche il massimo, perché dipende dalle righe cambiate). I 5 errori resterebbero.
- Da decidere: tenerlo, sistemarlo o toglierlo dal branch per BAR.

**Come ho replicato la CI, e le differenze**
- Controlli 1 e 4: gli script dei workflow estratti dal file YAML ed eseguiti su cloni puliti (3 esecuzioni per lato, confronto con `.github/scripts/emmylua_compare.py`).
- Controllo 2: luacheck 1.2.0 installato nello scratchpad con `lx`; `reviewdog` non c'è, il filtro sulle righe aggiunte l'ho fatto con uno script mio.
- Controllo 3: ho eseguito tutte le spec (la CI su una PR può saltare quelle di mission API).
- Controllo 5: senza Docker, engine `recoil_2026.09.03` di `~/.spring`; la CI usa quello della sua immagine, non ho confrontato le versioni. Ho creato `~/.spring/testlog/`; la run ha riscritto `~/.spring/infolog.txt`. Il `PASS` di quel runner non prova i nostri test (T4): prova solo che non rompono la suite.

**Prove dopo le correzioni**: `lx test` nei due ordini (sopra); `run_engine_tests.sh` `RESULT: ok`, 6 file per lato; StyLua pulito sui file toccati; luacheck ed EmmyLua rifatti sul codice finale; runner di BAR. `.emmyrc.json` ripristinato. Nessuna partita (il compito non la chiede) e niente provato in gioco da una persona.

### T25 (agente locale, 30 novembre 2026) — verificato dal coordinatore (tolti anche codice morto e duplicati in `aibase.lua`, `shardai.lua`, `behaviour.lua`, `shard_null/unit.lua`, `unittype.lua`: dentro lo scopo «altro codice morto»)

**Fatto**: pulizia del framework. Commit `c2462714b3` «Shard runtime: remove dead code and clear the framework's EmmyLua diagnostics» (14 file in `shard_runtime/`; `ShardAILoader.lua`, STAI e `Shard/` non toccati). Un solo commit: i pezzi si sovrappongono negli stessi file.

**1. `unit.lua`**: tolti `tracyZoneBeginMem`/`tracyZoneEndMem`, il blocco `if tracy and not tracy`, `logRAM`/`lastGCinfo`. Le chiamate esistevano solo come righe commentate, lasciate. Blocco T21 e `SHARD_DEBUG_UNIT` intatti.

**Lo stesso codice altrove** (dava errori EmmyLua anche lì):
- `aibase.lua`: tolto tutto il blocco `if tracy` (metodi `AIBase:tracyZone*`, mai chiamati in AI, loader, spec e test; `tracyZoneBeginMem` usava un `fname` non definito).
- `shardai.lua`: tolti gli helper di memoria (`logRAM` sempre `false`). **Resta la zona Tracy attorno all'`Init` di ogni modulo** (`tracy.ZoneBeginN`/`ZoneEnd`, se `tracy` esiste). Spariscono le due righe di log «Enabled Tracy support for …».

**2. `GetUnitCommands(0)`**: spiegato in un commento, comportamento invariato. Per l'engine un conteggio 0 chiede la **lunghezza della coda** (un numero; forma deprecata, vedi `Spring.GetUnitCommandCount`), non una lista: i chiamanti indicizzano il risultato, quindi il wrapper dà una lista vuota. Oggi nessun chiamante passa 0 (`bomberhst` non passa niente → 1; `engineerbst` passa 1), e non ne ho visti nei commit controllati (`087bb5422f` e il precedente, `237626f32f`): chi lo passasse non è accertato. Nella partita la riga «received 0» non è comparsa.

**3. `shard_null/game.lua`**: nessun test legge file; i due `@TODO` sono ora commenti («shard_null reads no files»).

**4. EmmyLua 0.24.0**, file del framework (`shard_runtime/`, `ShardAILoader.lua`):

| | errori | warning | hint |
|---|---|---|---|
| framework prima | 4 | 55 | 535 |
| framework dopo | 0 | 0 | 529 |
| STAI prima / dopo (non toccata) | 4 / 4 | 351 / 353–354 | 459 / 459 |
| Shard prima / dopo (non toccata) | 1 / 1 | 80 / 80–81 | 70 / 70 |

- Errori del repository: da 19 a 15.
- I 4 errori erano `fname` (`aibase.lua`), `logRAM` due volte (`unit.lua`) e `team` (`spring_lua/game.lua`).
- Due warning erano scritture o letture di globali non volute: `game:getUnitsInCylinder` passava il globale `team`, mai definito (ora non lo passa: stesso risultato, **le unità di tutti i team**); `ShardUnit:Build` scriveva il globale `timeout = 2000`, che `SyncOrder` ignora (tolto, con il quinto argomento).
- Il resto sono annotazioni di tipo. Con `---@diagnostic`: i tre costruttori `class()` in `spring_lua/shard.lua`, le globali volute di `ShardAI:Prepare`, due controlli in `unit.lua`. L'annotazione `---@class ShardAI` è stata provata e scartata: stacca la classe da `AIBase` e aggiunge decine di warning.
- L'uscita di EmmyLua non è stabile (come in T24): fra esecuzioni sullo stesso albero cambiano il totale e il file a cui è attribuito `global-in-non-module`. Le differenze di STAI e Shard sono di questo tipo, per quanto si vede dal confronto dei messaggi. Il framework è a 0/0 nelle ultime due esecuzioni.

**5. Altro codice morto o duplicato**
- Tolto: seconde definizioni identiche di `Behaviour:IsActive`, `ShardUnit:Repair` (`spring_lua` e `shard_null`) e `ShardUnitType:CanCloak` (definita tre volte); i tre rami `if m == nil` dentro cicli `ipairs` in `shardai.lua`.
- Lasciato, solo elencato:
  - `api.lua` e `spring_lua/fakeapi.lua` hanno `Position` e `vectorFloat` uguali; in `api.lua` c'è anche un lungo blocco di documentazione commentata.
  - Blocchi commentati: vecchie `FactoryWait`/`FactoryUnWait`/`GetUnitCommands` in `spring_lua/unit.lua`, gran parte di `map:TestPath`, la coda di `game:GetResources`.
  - Metodi senza chiamanti nel repository, ma **API pubblica** per le AI: molti in `spring_lua/unit.lua`, `unittype.lua`, `damage.lua`, `map.lua` (fra cui `SaveTable`) e `game.lua` (fra cui `StartTimer`/`StopTimer`, `ConfigFolderPath`, `ReadFile`); i gemelli in `shard_null/`; `Behaviour:YieldControlOfUnit`/`RequestControlOfUnit`/`RecalculatePriority`.
  - `map:RequestPath` e i percorsi: non toccati.
  - `Shard/behaviour.lua` ha la stessa doppia `IsActive` (fuori dal compito).

**6. Prove**
- `lx test`: 2861 successi, 0 falliti, 1 pending. Nessuna spec nuova: non c'è logica nuova. `.emmyrc.json` ripristinato.
- `run_engine_tests.sh`: `RESULT: ok`, 6 file per lato.
- StyLua 2.5.2 pulito sui file toccati.
- Partita F (`f_stai_vs_barb.txt`, tetto 40 minuti, `-T`): **nessun vincitore** al tetto (f=72030; in T24 vinceva BARb al minuto 36,2; le partite non sono deterministiche). Errori `[AI Loader]` 0, righe `[Shard debug]` 0, `[Shard unit]` 0, nessun traceback; le righe di errore che ho visto vengono da engine, LuaUI e shader in headless. Relay: 7794 messaggi, 31494 ordini, 26 rifiutati. `UnitHandler`: 111486 chiamate, max 49,1 ms, avg 0,066 ms, somma 7410,5 ms, 14 spike.
- Non provato in gioco da una persona.

### T24 (agente locale, 30 novembre 2026) — verificato dal coordinatore (cambio a `spring_lua/shard.lua` non nominato dal compito: giustificato dalla prova nell'engine, confermato dall'utente il 30 novembre)

**Fatto**: `UnitHandler` nel runtime (`shard_runtime/unithandler.lua`); Shard lo usa; `UnitHST = class(UnitHandler)` con la sola cache delle posizioni.

**Commit**
- `45c1077fb3` «Shard unithandler: …»
- `5a78873bb5` «Shard example: …»
- `5712b04744` «STAI unithst: …»

(Le annotazioni di tipo chieste da EmmyLua sono entrate con un fixup nel primo e nel terzo commit, prima del push.)

**Da approvare: un cambio al framework che il compito non nomina, in `spring_lua/shard.lua`** (nel primo commit). Il segno `destroyed` da solo non bastava.
- **Ordine nel loader**: `UnitDestroyed` consegna `UnitDead` e **poi** `UnitDied` mette `destroyed`: `OwnerDead` arriva sempre all'unità che muore.
- **Prova nell'engine** (`recoil_2026.09.03`, gadget temporaneo non committato: un `armpw` distrutto, poi `AddUnitDamage` ogni frame): per tutti i 30 frame osservati il morto resta `ValidUnitID == true`, `GetUnitIsDead == true`, e un `UnitDamaged` con il morto come `attacker` arriva alla parte unsynced.
- **Conseguenza**: il loader chiama `shardify_unit(attackerId)`, che con `destroyed` e ID valido creava un `ShardUnit` nuovo **senza segno** al posto di quello marcato (e `ExpireDeadUnits` non lo toglieva più dalla cache).
- **Correzione**: se l'unità in cache è `destroyed` e `GetUnitIsDead` è vero, resta quella. Un ID passato a un'unità viva dà un `ShardUnit` nuovo, come prima. Ho aggiunto `GetUnitIsDead` allo `Spring` finto di `shard_ai_loader_unsynced_spec.lua`.

**Sull'ipotesi del coordinatore** (evento dopo `UnitDead` che ricrea l'unità in `UnitHST`): **non riprodotta**. Il vecchio `UnitHST` ricreava solo l'unità soggetto dell'evento; nella prova il danno dato al morto non ha prodotto `UnitDamaged` e non ho visto `UnitIdle` (provata una sola unità, ferma, senza ordini). Il nuovo codice blocca quel percorso comunque. Il crash di `RaidHST` non è dimostrato risolto.

**Come si usa il modulo** (per la guida)
- Facoltativo, ambito `"team"`: in `modules.lua`, `shard_include("unithandler")` e `UnitHandler` nella lista; oppure una classe `class(UnitHandler)`, dopo lo stesso include.
- Serve la `BehaviourFactory` dell'AI (`Init`, `AddBehaviours(unit)`): decide lei quali unità hanno behaviour. Un'unità senza behaviour non riceve `Update` né eventi.
- Un `Unit` solo per le unità del proprio team, in `self.ai.<internalName>.units[unitID]`; ogni evento va solo al `Unit` interessato. Un'unità `destroyed` non si ricrea; `UnitDead` non crea mai un `Unit`.
- Per estenderlo: `UpdateUnit(unit)` (l'`Update` di una unità) e `AIRepresentation(engineUnit)` (il suo `Unit`, o `nil`).

**Scelte e differenze**
- `UnitHST` ridefinisce `UpdateUnit` (cache, poi quello del framework; senza posizione niente `Update`, come prima) e `UnitCreated` (cache prima che i behaviour sentano la creazione, come prima).
- Le unità altrui non hanno più `x, y, z` in STAI. STAI legge quei campi solo in `AttackerBST` e `RaidBST`, sulle proprie unità; per le altre usa `GetPosition`/`GetRawPos`.
- `UnitDead` su un'unità mai vista non crea più `Unit` e behaviour per dar loro `OwnerDead`.
- Con a) il ramo `else` di `Unit:UnitDead` non è più raggiunto dal framework: **lasciato com'è**, con il controllo di T21.
- Shard: nessun suo behaviour ridefinisce gli eventi delle altre unità, quindi senza broadcast non perde nulla. La lista `inactive` è in `Shard/behaviourfactory.lua`, copiata com'era (righe commentate comprese).
- `STAI/test.lua` e `Shard/test.lua` chiamano `UnitHandler()`: non li carica nessuno, non toccati. In STAI il nome ora esiste (dal runtime).

**Prove**
- `lx test`: 2861 successi, 0 falliti, 1 pending. Spec nuove: `unithandler_spec` (evento dopo `UnitDead` con il vero `UnitDied` del loader, unità non nostra, unità senza behaviour, `OwnerDead` al morente, ID riusato, morte di un'unità mai vista), `shard_spec` (`shardify_unit`), `Shard/behaviourfactory_spec`, `STAI/unithst_spec` (cache).
- `run_engine_tests.sh`: `RESULT: ok`, 6 file per lato (nuovo `test_unithandler.lua`: i quattro casi del compito e `shardify_unit` sul morente; unità e `Spring` finti, la prova con unità vere è quella sopra).
- StyLua 2.5.2 pulito sui file toccati.
- EmmyLua 0.24.0: 19 errori come nella base. Nei file toccati gli avvisi passano da 17 a 6. **Il totale non è stabile**: sullo stesso albero 22979 e 23316 avvisi in due esecuzioni (base, un'esecuzione: 23443).

**Partita F** (`f_stai_vs_barb.txt`, tetto 40 minuti): **vince BARb (ally 0) al minuto 36,2**. Errori `[AI Loader]` 0 (l'errore di `cleanhst.lua:28` non si è visto, non è corretto), righe `[Shard debug]` 0, `[Shard unit]` 0, nessun traceback. Relay: 5478 messaggi, 17958 ordini, 21 rifiutati.

| `UnitHandler` | frame | `calls` | `max` ms | `avg` ms | `sum` ms | `spikes` |
|---|---|---|---|---|---|---|
| T23 | 71361 | 102146 | 40,7 | 0,092 | 9438,6 | 9 |
| T24 | 65217 | 80127 | 21,8 | 0,044 | 3522,5 | 3 |

Una partita per parte, di durata e andamento diversi: il calo è atteso (niente `Unit` né cache per le unità altrui), ma la misura non lo isola.

**Partita D** (`d_shard_vs_simpleai.txt`, 5 minuti): 0 errori `[AI Loader]`, 0 `[Shard debug]`. T23 non l'aveva giocata: ho rigiocato anche la base (`1bd5792fb2`, file di `luarules/gadgets/ai` ripristinati dopo).

| D | partite | ordini | rifiutati | unità Shard a fine | mex | `UnitHandler` `sum` ms |
|---|---|---|---|---|---|---|
| base | 5 | 439–443 | 0 | 9–14 | 0 | 131–144 |
| T24 | 4 | 440–443 | 0 | 11–14 | 0 | 131–150 |
| T24, la prima | 1 | 156 | 0 | 18 | 1 | 157 |

La prima partita di T24 è l'unica con un mex e con molti meno ordini. Ipotesi, non verificata: negli altri casi i circa 440 ordini sono il mex ritentato.

### T23 (agente locale, 30 novembre 2026) — verificato dal coordinatore (il gadget di partita chiude l'engine a `GameOver`: scostamento accettato, serve al riepilogo)

**Fatto**, solo in `.ai-notes/tools/`; framework e STAI non toccati.

- `run_engine_game.sh`: uso `[-T] [-a] [-g REGEX] <startscript> <minutes>` (nell'intestazione). In diretta segue la console dell'engine (`tail -f` + `awk`, con `mawk -W interactive`); toglie il timestamp, tiene il frame; stampa anche le righe di continuazione (traceback). Colori solo su terminale. Ctrl+C: SIGTERM all'engine (SIGKILL dopo 10 s), poi il riepilogo.
  - `-T` niente righe `[Shard timer]` (restano contate); `-a` tutto; `-g REGEX` **aggiunge** al filtro le righe che combaciano (non lo restringe).
  - Gli avvisi `IsPathOnSpinningDisk` (più di 100, dal write dir temporaneo) contengono «Error»: non sono stampati né contati.
  - L'infolog vecchio si cancella prima di partire solo nel write dir temporaneo.
- `engine_game_gadget.lua`: a `GameOver` scrive le righe `SUMMARY` e `[SHARD-GAME] GAME OVER frame … minute … winning ally teams: …`, poi **chiude l'engine** (`quitforce` dopo 30 update): senza, la partita continuava fino al tetto. I nomi dei vincitori vengono dalle righe `[Shard stats]` (il synced non ha il nome corto di BARb); con `SHARD_TEAM_STATS` spento resta solo il numero dell'ally team.
- Startscript `f_stai_vs_barb.txt` e `g_2stai_vs_2barb.txt`: modoptions del riferimento, cambia solo `debugcommands`; testata come A (`FixedRNGSeed=1`), spettatore. Team pari BARb (ally 0), dispari STAI (ally 1). In T21 non ho trovato uno startscript con Barb salvato in `.ai-notes/tools/`.

**Prove** (`recoil_2026.09.03`)

| prova | esito |
|---|---|
| A, 5 minuti | uscita 0, 13 s; «no winner within the time limit of 5 minutes» |
| F, tetto 40 minuti | uscita 0, 87 s; finita da sola: **vince BARb (ally 0) al minuto 39,6** |
| G, Ctrl+C dopo 25 s (`timeout -s INT`, con `-T`) | uscita 130, riepilogo stampato, nessun processo né gadget rimasto; 0 righe timer in diretta, 1 contata |
| colori (finto terminale con `script`), `-a`, `-g` | errori rossi e timer ciano; `-a` 1710 righe in 1 minuto; `-g` mostra la riga `GameID` |

Il giallo di `[Shard debug]`/`[Shard unit]` non si è visto: nessuna riga di quei tipi. Ctrl+C premuto a mano non provato. Dopo Ctrl+C l'engine non scrive i riepiloghi del loader (errori, timer, `[Shard stats] summary`): il riepilogo dello script dice quante righe ci sono e usa l'ultima `[Shard stats]` periodica. La partita G non è stata giocata fino in fondo.

**Estratto in diretta (F)**
```
[f=0070610] [Shard timer] frame=70610 ai=STAI team=1 ally=1 scope=team module=UnitHandler behaviour=BuildersBST call=Update ms=19.8 kb=9.2
[f=0071240] [AI Loader] error in STAI team 1, UnitDead: [string "luarules/gadgets/ai/STAI/cleanhst.lua"]:28: attempt to index local 'executer' (a nil value)
	[string "luarules/gadgets/ai/shard_runtime/shardai.lua"]:412: in function '?'
	[…]
[f=0071361] [SHARD-GAME] SUMMARY team 0 -: units 486, factories 5, mexes 68, metal 4536, energy 9484, aiHostPlayer nil
[f=0071361] [SHARD-GAME] SUMMARY team 1 STAI: units 0, factories 0, mexes 0, metal 500, energy 500, aiHostPlayer 0
[f=0071361] [SHARD-GAME] GAME OVER frame 71361 minute 39.6 winning ally teams: 0
```

**Riepilogo (F)** (timer: 32 nomi, qui i primi)
```
engine exit status: 0 after 87 s
[SHARD-GAME] 121, [AI Loader] 46, [Shard debug] 0, [Shard unit] 0, [Shard stats] 81, [Shard timer] 17,
[Shard timer summary] 33, Shard relay 2, error lines 10
Shard relay: 6921 messages, 31328 orders given, 14 orders rejected; 5900 groups given
[AI Loader] STAI team 1, UnitDead: 1 times, frames 71240 to 71240: …/STAI/cleanhst.lua:28: attempt to index local 'executer' (a nil value)
name=UnitHandler calls=102146 max=40.7 avg=0.092 sum=9438.6 spikes=9
name=AttackHST   calls=7930   max=1.6  avg=0.236 sum=1872.7 spikes=0
name=TargetHST   calls=7930   max=1.6  avg=0.164 sum=1299.8 spikes=0
[Shard stats] f=71361 team=0 ally=0 ai=BARb metal=+358286/-352665 energy=+6312039/-5981722 dmg=488343/244070 units=689/203/290
[Shard stats] f=71361 team=1 ally=1 ai=STAI metal=+145983/-144952 energy=+5393734/-5145410 dmg=231532/502326 units=537/537/123
winner: ally team 0 (team 0 BARb) at minute 39.6
```
(Le prime due righe sono compattate qui; le «error lines» comprendono gli errori di LuaUI e shader dell'avvio headless.)

**Trovato in partita, non corretto**: `STAI/cleanhst.lua:28`, `CleanHST:UnitDead`: `GetUnitByID` del pulitore (`self.dirt[unit:ID()]`) restituisce `nil` e la riga dopo lo usa. Ipotesi dalla sola lettura: il pulitore è morto prima dell'unità da pulire e la voce in `dirt` è rimasta. Una occorrenza, a fine partita.

### T22 (agente locale, 30 novembre 2026) — verificato dal coordinatore (gadget dei test in `.ai-notes/tools/` esteso fuori dal compito: scostamento accettato, serve per i test di rete)

**Esito**: il caso peggiore (30.816 byte) passa e si decodifica identico. Il limite dell'engine è **65.528 byte** per messaggio Lua: il caso peggiore ne usa il 47%. **Consiglio: tenere il marcatore `65535`.** Codec e framework non modificati.

**Commit**: `ff2fe04b41` («Shard ordercodec: …», solo `luaui/Tests/shard/test_ordercodec_limits.lua`); `3e42513388` («Handoff: …», **scostamento**: `.ai-notes/tools/engine_tests_gadget.lua`, non nominato dal compito). Il gadget eseguiva solo test sincroni; per un giro di rete vero un file di test può ora aggiungere `network = { send, receive, done }`, con scadenza al frame 40 (la partita headless finisce verso il frame 60).

**1. Limiti per messaggio** (engine `2026.09.03`, sorgente di Recoil al tag `2026.09.03`, commit `8688dcc269`; percorsi sotto `rts/`)

| domanda | risposta | sorgente |
|---|---|---|
| percorso | `SendLuaRulesMsg` → `SendLuaMsg` → server: controlla il `playerNum` e fa `Broadcast` → ogni client → `HandleLuaMsg` → `RecvLuaMsg` | `Lua/LuaUnsyncedCtrl.cpp:3853-3863`; `Net/Protocol/BaseNetProtocol.cpp:438-449`; `Net/GameServer.cpp:1332-1347`; `Net/NetCommands.cpp:1008-1033`; `Lua/LuaHandle.cpp:2449-2494` e `2369-2389` |
| lunghezza massima | pacchetto ≤ 65.535 byte (lunghezza U16); intestazione dell'engine 7 byte (ID messaggio 1, lunghezza 2, giocatore 1, script 2, modo 1) → **messaggio Lua ≤ 65.528 byte** | `BaseNetProtocol.cpp:440-445`; `NetCommands.cpp:1027`; `BaseNetProtocol.cpp:660` (tipo -2) con `System/Net/ProtocolDef.cpp` (`PacketLength`) |
| oltre il limite | **errore Lua** nel chiamante, `SendLuaRulesMsg() packet error: [BaseNetProto::SendLuaMsg] maximum packet-size exceeded`; non parte niente, nessun troncamento o disconnessione | `BaseNetProtocol.cpp:444-445`; `LuaUnsyncedCtrl.cpp:3860-3861` |
| trasporto UDP | spezzato in chunk di 254 byte e ricomposto: nessun altro tetto per messaggio nelle parti lette | `System/Net/UDPConnection.cpp:28`, `720-764`, `616-681` |
| frequenza sui messaggi Lua | nessun limite specifico per i messaggi Lua | (assente nel percorso sopra) |
| banda per giocatore, in ingresso al server (tutti i pacchetti non-AI, Lua compresi) | config: picco 32.768 B, sostenuta 2.048 B/s, 64 pacchetti/s (usati solo per il costo minimo di 32 B a pacchetto), 512 pacchetti in attesa. **In questa versione conta solo il picco**: `bandwidthUsage` si legge da una copia e non si riscrive, quindi riparte da 0 a ogni giro del server (sonno 5 ms). Passati 32 KiB in un giro, il resto **aspetta** il giro dopo; **niente scarti** | `System/GlobalConfig.cpp:37-58`; `Net/GameServer.cpp:260`, `2063-2135` (copia 2065-2067, riscritto solo `numPacketsSent` 2119-2120); `70`, `2779-2788` |
| banda in uscita, UDP (client → server e server → ogni client) | `LinkOutgoingBandwidth` 64 KiB/s: l'invio rallenta, non scarta | `GlobalConfig.cpp:37-39`; `UDPConnection.cpp:726-728`, `955` |

**Attenzione**: il «non si riscrive» è lettura del codice (in tutto `rts/` non c'è un'assegnazione a quel campo), e la raffica sotto è coerente. Se l'engine lo correggesse, varrebbero 2.048 B/s sostenuti e, con il picco superato, lo **scarto** dei pacchetti oltre i 512 in attesa. La quota è del giocatore host, quindi di **tutte le sue AI insieme** e dei suoi altri pacchetti. In T21 2 STAI hanno mandato 7163 messaggi in 30 minuti; i byte non li ho misurati. Da ricontrollare a ogni cambio di engine.

**2. ID di unità**: `MAX_UNITS = 32000` (`Sim/Misc/GlobalConstants.h:114`); il pool degli ID è solo `[0, 31999]` (`Sim/Units/UnitHandler.cpp:124-125`); un ID esplicito passa solo se sta nel pool ed è sotto `MaxUnits()` (`UnitHandler.h:34-43`, `Sim/Units/UnitLoader.cpp:94`), e i limiti per team sono tagliati su `MAX_UNITS` (`Sim/Misc/TeamHandler.cpp:46`, `75`). `static_assert(MAX_UNITS + MAX_FEATURES < 65535)` (`GlobalConstants.h:118-119`): **65535 non può essere un'unità e U16 basta**, anche se il tetto venisse alzato rispettando l'assert.

**3. Test con l'engine** (`run_engine_tests.sh`: `RESULT: ok`, 5 file per lato)
- Caso peggiore: 20 gruppi × (255 parametri, 255 unità) = **30.816 byte**. Costruito e dato al relay nei due lati; poi spedito con `SendLuaRulesMsg`, arrivato **byte per byte identico** e ridecodificato: 20 chiamate, cmdID, opzioni, parametri e unità uguali, 0 rifiutati. Il relay è il `relay.lua` vero, caricato con uno `Spring` che registra gli ordini (unità finte): `GiveOrderToUnitArray` dell'engine con 255 unità e 255 parametri **non** è stato provato.
- 65.528 byte: arriva intero e identico. 65.529, 65.536 e 200.000: errore Lua (testo sopra) e niente arriva (il messaggio di fine, spedito dopo, arriva subito dopo quello da 65.528).
- I due messaggi lunghi nello stesso frame producono `Warning: Bandwidth limit was reached for ~TestRunner [packets delayed, …]`, e arrivano lo stesso, in ordine.
- Prove temporanee, non committate: **600 messaggi da 1.000 byte** in un frame: tutti arrivati, in ordine, nello stesso frame di simulazione, 18 avvisi di ritardo in quell'esecuzione, nessun `Waiting packet limit`. Un test di rete che non finisce risulta `FAILED` al frame 40.
- **Non provato**: la rete UDP. In headless client e server sono nello stesso processo (connessione locale), quindi chunk e `LinkOutgoingBandwidth` sono solo letti. Il limite del server sì: il suo ciclo vale anche per la connessione locale.
- `lx test`: 2841 successi, 0 falliti, 1 pending. StyLua pulito sul test nuovo. EmmyLua: 19 errori come in T21, 0 diagnostiche sul file nuovo.

**4. `65535` o byte di tipo** (n parametri, k unità)

| | ordine singolo | gruppo |
|---|---|---|
| oggi (`65535`) | 8 + 4n | 10 + 4n + 2k |
| byte di tipo (il gruppo perde il campo `unitID`) | 9 + 4n | 9 + 4n + 2k |

**Consiglio: tenere `65535`.**
- **Costo**: il byte di tipo aggiunge 1 byte a ogni ordine e ne toglie 1 a ogni gruppo. Gli ordini singoli sono il record normale. In assoluto è poco in entrambi i casi.
- **Chiarezza**: è il punto a favore del byte di tipo. Con il marcatore la regola sta in una costante, un commento e un `if` nel relay, ed è già testata.
- **Estensione**: il marcatore non chiude la strada: tutti i valori da 32000 in su non sono unità, quindi un altro tipo di record può usare `65534`. Se i tipi diventassero parecchi, allora conviene il byte di tipo (versione 3).
- **Compatibilità**: non distingue le due scelte. Outbox e relay vengono dallo stesso archivio del gioco, uguale per tutti i client e per i replay; il byte di versione c'è già e il relay rifiuta le altre versioni. Cambiare più avanti costa quanto cambiare ora.

**Domande**
1. Va bene la modifica al gadget dei test in `.ai-notes/tools/`?

### T21 (agente locale, 30 novembre 2026) — verificato dal coordinatore (spec del loader aggiornati fuori dal compito: scostamento accettato, servivano per le statistiche accese)

**Commit**: `3ba109cc0f` («Shard admission, teamstats: …»), `e01a3bf835` («Shard unit: …»). `maphst.lua` non toccato e non committato.

**A.** `MAX_INSTANCES_PER_AI_TYPE = 4` con la riga per gli stress test; `SHARD_TEAM_STATS = true`. Nello stesso commit gli **spec del loader** (non nominati dal compito): con le statistiche accese lo `Spring` finto non aveva `GetAIInfo`/`GetTeamStatsHistory` (decine di test in errore, non solo i 6 visti in T20), e i test del limite presumevano 2. Ora i test della regola forzano 2, un test nuovo fissa il 4 del codice, nello spec synced le squadre STAI sono cinque.

**B. `Unit:UnitDead`** (`unit.lua`)
- Ogni `OwnerDead` in un `xpcall` a parte, senza allocazioni nel percorso senza errori (upvalue invece di una closure); timer invariati; `self.behaviours = nil` sempre. Il blocco temporaneo è uno solo, sotto `-- TEMPORARY (T21)`: per toglierlo si cancella fino alla fine di `ProtectedOwnerDead` e in `UnitDead` si torna a `v:OwnerDead()`.
- Ramo `else`: con `self.behaviours == nil` esce (resta).
- Debug: `SHARD_DEBUG_UNIT = true` in testa. `[Shard debug] OwnerDead error: frame= unit= name= behaviour= error=` a ogni errore; `[Shard debug] dead unit got UnitDead: frame= unit= event_unit=` **una volta per coppia**, senza riepilogo: secondo la lettura del codice il caso è raro (sotto), quindi le righe con gli ID servono più di un contatore.
- In più: `[Shard unit] error in OwnerDead of <behaviour>: <traceback>`, una volta per behaviour e messaggio, **anche a debug spento**: questi errori non arrivano più al loader, quindi non sono nel suo riepilogo.
- **Caso 2, lettura del codice**: con STAI non mi risulta raggiungibile. `UnitHST:UnitDead` chiama solo `u:UnitDead(u)`, cioè il ramo della propria morte, e poi toglie l'unità. Al ramo `else` arriva il `UnitHandler` di Shard (`Shard/unithandler.lua`), che però toglie l'unità da `myActiveUnits` nella stessa chiamata.

**C. Prove** (in un **worktree pulito** dei due commit, per non toccare `maphst.lua`)
- `run_engine_tests.sh`: `RESULT: ok`, 4 test per lato, compreso il nuovo `luaui/Tests/shard/test_unit_dead.lua` (i due casi). Nel lato synced non c'è il traceback: il test lo chiede solo dove c'è. Con il vecchio `unit.lua` il test fallisce sui due lati.
- `lx test`: 2841 successi, 0 falliti, 1 pending. Aggiunti due spec in `unit_spec.lua`, che falliscono con il vecchio `unit.lua`.
- StyLua 2.5.2 pulito sui file toccati. EmmyLua 0.24.0 (nel repository principale): 19 errori, nessuno nuovo (in `unit.lua` restano i 2 di `logRAM`); `test_unit_dead.lua` ha 5 warning (4 `unnecessary-assert`, 1 `unnecessary-if`).

**Partita**: 2 STAI (team 0, 2) contro 2 BARb `stable` (team 1, 3), Comet Catcher Remake 1.8, `neverend`, 30 minuti, `recoil_2026.09.03`. Una sola partita.

| | numero |
|---|---|
| righe `[Shard debug]` (errori in `OwnerDead` / unità morta che riceve `UnitDead`) | **0** (0 / 0) |
| righe `[Shard unit]` | 0 |
| errori `[AI Loader]` (nessun riepilogo errori) | 0 |
| errore di `RaidHST` (`gridhst.lua:123`) | non comparso |
| morti di unità STAI (team 0 + team 2) | 178 + 363 = 541 |
| relay: messaggi / ordini / rifiutati | 7163 / 31358 / 33 |
| righe `[Shard timer]` | 8: `ArmyHST` `Init` 19,5 ms; le altre team 2, `UnitHandler`/`BuildersBST` `Update`, 10,1–23,6 ms |
| memoria per frame, massimo visto nei minuti 20–30 | 102,4 KB (heap 17–19 MB) |

| unità / fabbriche / mex | min 5 | min 10 | min 15 | min 26 | min 27 e fine |
|---|---|---|---|---|---|
| team 0 STAI | 17/1/1 | 27/1/3 | 46/1/4 | 33/1/1 | 0/0/0 |
| team 2 STAI | 38/1/5 | 98/1/18 | 91/2/15 | 19/1/1 | 0/0/0 |
| team 1 BARb | 34/1/7 | 75/1/10 | 132/2/20 | 224/3/36 | 245/3/37 (fine) |
| team 3 BARb | 25/1/5 | 66/2/14 | 107/2/22 | 230/3/40 | 283/3/45 (fine) |

BARb vince: le due STAI sono a zero unità dal minuto 27. Zero righe di debug vuol dire che in questa partita nessun `OwnerDead` ha dato errore, **non** che il difetto che ha motivato il debug sia spiegato. Il caso di `RaidHST` può dipendere dalla partita.

**Problema nella copia di lavoro**: la modifica non committata di `maphst.lua` chiama `self:buildT3()`, che non esiste. Così com'è, `MapHST:Init` dà errore e i 3 test di `stai_null_spec.lua` falliscono (`attempt to call method 'buildT3'`). Va completata o tolta prima di giocare con STAI (decide l'utente).

**Da sapere**: con 4 istanze per tipo il limite non è stato esercitato in partita (2 STAI).

**Domande**
1. La riga `[Shard unit]` con il traceback sta dentro il blocco temporaneo e sparisce con le chiamate protette (poi l'errore torna al riepilogo del loader). Va bene?

### T20 (agente locale, 26 novembre 2026) — verificato dal coordinatore

**Commit**: `bdb8e55ddc` (`game:GetTeamStats`), `5522e97658` (loader, gadget, `run_engine_game.sh`). Per misurare ho acceso `SHARD_TEAM_STATS` **solo nella copia di lavoro**, poi rimesso spento: nessun commit con l'interruttore acceso.

**Codice**
- `spring_lua/game.lua`: `game:GetTeamStats(teamID)` (default `self.ai.id`; `nil` senza campioni, o per global/ally senza `teamID`). Ogni chiamata alloca le tabelle dell'engine (scritto nel commento): non per ogni frame.
- `shard_null/game.lua`: restituisce `nil`. Scelta: nessuno spec o modulo ha bisogno di un campione finto.
- `loader/teamstats.lua`: `Setup(teamList)` (tipi calcolati una volta, Gaia esclusa; spento non chiama l'engine), `GameFrame(n)`, `WriteSummary()` (solo la prima volta). Legge `Spring.GetTeamStatsHistory` direttamente, senza passare da `game` di un'AI.
- `ShardAILoader.lua`: `ReportTeamStats(n)` dopo `EndMemoryFrame`; riepilogo in `GameOver` e in `Shutdown` (solo se `IsHosting()`). Spento: un controllo per frame.
- Gli stub dell'engine (`TeamStats`) non elencano `unitsKilled`, che nel gioco c'è: una riga `---@diagnostic disable-next-line: undefined-field` con commento.

**Storico dei nemici**: si legge dall'unsynced (client spettatore host): righe per tutti i team, di tutte e due le alleanze.

**Periodo di campionamento**: **450 frame (15 s)**, costante: 60 differenze su 60 uguali a 450, in A e in B; 21, 41, 61 campioni ai minuti 5, 10, 15. L'ultimo campione è **vivo** (si aggiorna fra un confine e l'altro): il riepilogo a 27030/27033 ha valori più alti della riga a 27000 senza che sia passato un confine (27450). `f=` nella riga è il frame della riga, non del campione.

**Riepilogo**: esce **una volta sola**. A e B (`neverend`): da `Shutdown`. Prova in più: B con `Spring.GameOver` forzato al frame 5500 (sonda temporanea): riepilogo al 5500, `Shutdown` al 9030 non lo ripete. Dopo `GameOver` le righe al minuto continuano (6, 7... come `memstats`): se non le vuoi, è una riga.

**Partita A** (STAI contro SimpleAI, 15 minuti; fine: STAI 116 unità, 2 fabbriche, 22 mex; SimpleAI 71/1/12), minuti 5, 10, 15 e riepilogo:

```
[Shard stats] f=9000 team=0 ally=0 ai=STAI metal=+2562/-3555 energy=+38368/-28110 dmg=0/368 units=39/2/0
[Shard stats] f=9000 team=1 ally=1 ai=SimpleAI metal=+2465/-4383 energy=+36985/-38545 dmg=368/0 units=22/0/1
[Shard stats] f=18000 team=0 ally=0 ai=STAI metal=+9706/-8822 energy=+144431/-130567 dmg=18174/25622 units=104/49/7
[Shard stats] f=18000 team=1 ally=1 ai=SimpleAI metal=+5976/-10006 energy=+148734/-113369 dmg=25359/17975 units=50/7/37
[Shard stats] f=27000 team=0 ally=0 ai=STAI metal=+21598/-21544 energy=+356560/-327316 dmg=32610/42155 units=197/81/14
[Shard stats] f=27000 team=1 ally=1 ai=SimpleAI metal=+13442/-18754 energy=+317318/-230152 dmg=41656/32318 units=86/15/61
[Shard stats] summary
[Shard stats] f=27033 team=0 ally=0 ai=STAI metal=+21690/-21674 energy=+358564/-329413 dmg=32715/42327 units=198/81/14
[Shard stats] f=27033 team=1 ally=1 ai=SimpleAI metal=+13497/-18792 energy=+318586/-230931 dmg=41822/32417 units=86/15/62
```

**Partita B** (2 STAI contro 2 SimpleAI, 15 minuti; fine: team 0 96/2/10, team 2 126/2/23; SimpleAI 49/1/7 e 60/2/8):

```
[Shard stats] f=9000 team=0 ally=0 ai=STAI metal=+2393/-3309 energy=+29505/-25937 dmg=3853/1044 units=37/4/4
[Shard stats] f=9000 team=1 ally=1 ai=SimpleAI metal=+2466/-3526 energy=+32545/-22170 dmg=157/249 units=28/1/2
[Shard stats] f=9000 team=2 ally=0 ai=STAI metal=+2525/-3454 energy=+31300/-27388 dmg=1983/1535 units=39/7/1
[Shard stats] f=9000 team=3 ally=1 ai=SimpleAI metal=+2705/-4401 energy=+33510/-42564 dmg=2882/6103 units=33/7/8
[Shard stats] f=18000 team=0 ally=0 ai=STAI metal=+9689/-10682 energy=+124007/-122729 dmg=21034/17352 units=110/42/27
[Shard stats] f=18000 team=1 ally=1 ai=SimpleAI metal=+5247/-8288 energy=+110597/-72278 dmg=15139/13939 units=67/21/28
[Shard stats] f=18000 team=2 ally=0 ai=STAI metal=+9006/-9823 energy=+123111/-105432 dmg=11450/10735 units=103/22/13
[Shard stats] f=18000 team=3 ally=1 ai=SimpleAI metal=+7525/-8990 energy=+116175/-98478 dmg=12976/19306 units=62/25/26
[Shard stats] f=27000 team=0 ally=0 ai=STAI metal=+19089/-20541 energy=+334261/-317570 dmg=46593/53819 units=205/109/55
[Shard stats] f=27000 team=1 ally=1 ai=SimpleAI metal=+9113/-14565 energy=+231011/-145287 dmg=41701/39845 units=109/60/67
[Shard stats] f=27000 team=2 ally=0 ai=STAI metal=+25373/-23043 energy=+343008/-303070 dmg=38710/33851 units=186/60/44
[Shard stats] f=27000 team=3 ally=1 ai=SimpleAI metal=+14764/-16270 energy=+242202/-218918 dmg=44021/45188 units=111/51/73
[Shard stats] summary
[Shard stats] f=27030 team=0 ally=0 ai=STAI metal=+19170/-20624 energy=+336039/-319238 dmg=46593/53819 units=205/109/55
[Shard stats] f=27030 team=1 ally=1 ai=SimpleAI metal=+9154/-14607 energy=+232009/-145848 dmg=41701/39845 units=109/60/67
[Shard stats] f=27030 team=2 ally=0 ai=STAI metal=+25484/-23114 energy=+344858/-304348 dmg=38710/33914 units=186/60/44
[Shard stats] f=27030 team=3 ally=1 ai=SimpleAI metal=+14807/-16335 energy=+243148/-219844 dmg=44084/45188 units=111/51/73
```

**`unitsProduced` contro `[SHARD-GAME]`** (sonda temporanea nel gadget di controllo, synced, stesso frame): in ogni riga letta `unitsProduced − unitsDied = unità vive`; ricevute, inviate, catturate e perse per cattura sono 0. La differenza sono quindi le unità morte.

| partita, team STAI | min 5: prodotte / vive (morte) | min 10 | min 15 |
|---|---|---|---|
| A, team 0 | 39 / 37 (2) | 104 / 55 (49) | 197 / 116 (81) |
| B, team 0 | 37 / 33 (4) | 110 / 68 (42) | 205 / 96 (109) |
| B, team 2 | 39 / 32 (7) | 103 / 81 (22) | 186 / 126 (60) |

**Memoria e tempi** (nessuna differenza visibile)

| | A acceso | B acceso | B spento |
|---|---|---|---|
| memoria per frame, media al minuto (KB) | 0,13–0,48 | 0,23–0,76 | 0,24–1,04 |
| massimo (KB) | 22,2 | 63,8 | 75,6 |
| picco heap (KB) | 15393 | 17370 | 17260 |
| righe `[Shard timer]` | 1 | 5 | 2 |
| `UnitHandler` somma / max (ms) | 1100 / 8,0 | 3130 / 13,3 | 3470 / 12,7 |
| durata della partita headless (s) | 20 | 23 | 24 |

Righe `[Shard timer]`: sempre `ArmyHST` `Init` (circa 20 ms); in B in più `UnitHandler`/`BuildersBST` `Update` (acceso: due coppie, 10,5–13,3 ms; spento: una riga `UnitHandler`, 12,7 ms). Nessuna riga `[AI Loader] error`. Rispetto a T18 (A: media 0,57, max 33,2, heap 15,3 MB, 1 riga) niente di nuovo.
La misura di `memstats` si chiude **prima** di `ReportTeamStats` (chiamata «dopo il resto»), quindi non conta il report: misurato a parte con 4 team, **6,4 KB e circa 0,02 ms per report**, una volta al minuto.

**Controlli**: StyLua 2.5.2 pulito sui quattro file Lua. EmmyLua 0.24.0: 19 errori, nessuno nuovo; `teamstats.lua` senza diagnostiche, in `spring_lua/game.lua` restano l'errore e il warning di prima. `run_engine_tests.sh`: `RESULT: ok`. Nessuna spec nuova. `lx test`: 2838 successi, 0 falliti, 1 pending **con `admission.lua` committato**; con la modifica locale non committata (`MAX_INSTANCES_PER_AI_TYPE = 4`, lasciata com'è) falliscono 6 test del loader. Utile per il `maxInstances` forzabile in prova (coordinatore §5). `.emmyrc.json` ripristinato.

**Da sapere**
- `memstats.lua` è committato con `SHARD_MEM_STATS = true` (da T17), `teamstats.lua` è spento come chiede il compito.
- BAR ha già un gadget `luarules/gadgets/api_teamstats.lua` («Team stats», unsynced, storico per team verso la UI): non l'ho usato né toccato; può interessare per il banco di prova.
- Non provato in una partita vera con giocatori o BARb: i rami `human` e AI nativa di `ai=` non sono stati esercitati.

### T19 (agente locale, 26 novembre 2026) — chiuso a metà dall'utente, tenuto nel codice; **fermato** (richiesta dell'utente) sulla misura: dieci partite A dicono «forse meno unità», da decidere

**Commit**: `60856bd1f2` (punto 1), `1256d0682f` (punto 2), `1581d462aa` (punto 3), `ff3869d33f` (punto 4). Spec in ogni commit; `codice-tolto.md` aggiornato in questo commit.

**Cosa fa il codice**
1. **Acqua/terra**: `CheckBuildPos` controlla per primo la profondità del punto con `minWaterDepth`/`maxWaterDepth` della definizione (le stesse soglie del motore; nuovi campi di `unitTable` in `ArmyHST`). Uscita presto: `MapHST` (globale, una volta) campiona ogni 32 elmi l'altezza minima e massima di ogni cella (`CELL.lowestHeight`, `highestHeight`, `MapHST:HeightsNear`); `FindClosestBuildSite`, `searchPosNearCategories` e `searchPosInList` saltano una ricerca se nel raggio (più mezza impronta) nessuna cella ha una profondità adatta. Tocca `MapHST` e `ArmyHST` di poco (non `BuildersBST`/`LabsHST`). `MapHST:Init` 8–19 ms (prima 12).
2. **Angoli**: punti a `larghezza dell'impronta` (`max(xsize, zsize) * 8` elmi) sull'anello, partenza a caso; passo fra anelli invariato (10 elmi di solito); `MAX_SITE_POINTS = 300` in cima al file.
3. **Unità d'appoggio**: `supportUnits` le dà una volta sola, ordinate una volta, anche a pari distanza. Stesso difetto in `Toolbox:sortByDistance` (distanza come chiave, usata da `searchPosInList` e `ClosestFreeMex`): corretto. `Toolbox:tableSorting` e `pairsByKeys` tolte (nessun uso).
4. **Ordine**: profondità, mappa, `dontBuildRects`, piani, filtro terra/acqua, cilindro, `TestBuildOrder`, per ultimo `UnitCanGoHere` (chiede un percorso). Rettangolo riusato, outsets di `CalculateRect` tenuti per nome (prima una tabella nuova a ogni punto).

**Test**: 11 nuovi (8 `BuildingsHST`, 1 `MapHST`, 1 `Toolbox`, più quello dell'ordine prima del percorso), tutti falliti su `476ff33cf9` e passati sui commit. Mutazioni **non fatte** (fermato prima). `lx test`: 2838 successi, 0 falliti. StyLua pulito sui file toccati. EmmyLua e `run_engine_tests.sh` **non eseguiti**.

**Misura, 60 minuti su Red River Estuary v1.1** (2 STAI contro 2 SimpleAI, una partita per lato, `[Shard timer]` acceso):

| | base | nuovo |
|---|---|---|
| righe `[Shard timer]` | 3348 | 1490 |
| `BuildersBST` max / somma | 4870 ms / 223 763 ms | 208 ms / 2765 ms |
| `UnitHandler` max / somma | 4872 ms / 286 274 ms | 208 ms / 33 036 ms |
| riga più alta | 4872 ms `UnitHandler` → `BuildersBST` (frame 91516) | 208 ms stessa coppia (frame 27820); poi `AttackHST` 63 ms |
| STAI team 0 a fine partita | 1137 unità, 5 fabbriche, 130 mex | 206, 5, 13 |
| contatori team 0 (chiamate / punti / `TestBuildOrder` / percorsi) | 9113 / 323 779 / 45 569 / 90 810 | 1370 / 228 686 / 12 699 / 9807 |

Le due partite non si confrontano sul gioco: nella nuova SimpleAI ha vinto gli scontri (team 3: 758 unità). Il team 2 di STAI muore in tutte e due (8 e 0 unità), come in quasi tutte le partite su questa mappa.

**Dove vanno i punti** (contatore per motivo, 20 minuti, team 0): 8600 punti in 146 chiamate, 6369 scartati dai `dontBuildRects`, 2077 dal cilindro, 137 trovati, 2 chiamate al tetto, nessun percorso fallito. Il team 2 (base fra acqua e terra): 21 600 punti su 23 629 scartati dalla profondità, 72 chiamate su 99 al tetto.

**Effetto sul gioco** (unità del team 0 a fine partita A, 15 minuti; codice base = `476ff33cf9`, nuovo = `ff3869d33f`):
- base, 10 partite: 257 177 163 181 158 182 175 177 219 200 — media **189** (T18, stesso codice: 125 e 151);
- nuovo, 11 partite: 169 135 144 149 153 176 141 167 176 172 101 — media **153**;
- bisezione, 4 partite ognuna: p1 175 121 208 133; p2 94 161 140 130; p3 132 126 165 173.

Red River, 20 minuti, unità/mex del team 0 al minuto 15: base 158/23 152/26 194/31 158/22 106/11 166/28 171/27 (media 158); nuovo 194/28 191/32 **1/0** 174/25 86/14 230/40 138/21 (media 145; senza il crollo 169). Nel crollo il team 0 parte lento (29 unità al minuto 10) e SimpleAI lo distrugge al 13; nessun errore Lua.

**Lettura**: i tempi sono risolti (da secondi a centinaia di ms). Su A la media scende di circa il 20% con varianza larga (base 158–257, nuovo 101–176); su Red River nessuna differenza chiara. La bisezione non indica un punto solo. Il costo che resta: il punto 2 prova circa 5 volte più punti (A: 8666 contro 1702), quasi tutti scartati dal ciclo sui `dontBuildRects` (spot e corsie, un `RectsOverlap` per rettangolo); `BuildersBST` su A somma 143 ms contro 54.

**Domande**
1. Il calo su A è da prendere sul serio? Se sì, l'indiziato è il punto 2 (posti più vicini al centro = base più fitta); proposta: passo fra anelli pari a mezza impronta (circa 2,5 volte meno punti) e ripetere le 10 partite.
2. Il ciclo sui `dontBuildRects` per ogni punto: va filtrato per distanza (o per cella)?
3. Restano da fare: mutazioni, EmmyLua, `run_engine_tests.sh`.

**Partite giocate**: 49 in tutto (A 15 min: 10 base, 11 nuovo, 12 bisezione; Red River: 2 da 60 min, 13 da 20 min). Gli strumenti temporanei (contatori `[T19COUNT]`, script di confronto) sono fuori dal repository.

### T18 (agente locale, 25 novembre 2026) — verificato dal coordinatore

**Commit**: `1b3723e86a` (codice e spec, «Shard timers: …»), `25e2282983` (guida).

**Codice** (`loader/timers.lua`): `BeginModule` restituisce anche `startKb` (`collectgarbage("count")`, letto con il tempo; terzo valore dopo `outerModule`), `BeginBehaviour` restituisce `startTimer, startKb`. `EndModule(startTimer, outerModule, startKb, …)` ed `EndBehaviour(startTimer, startKb, …)` rileggono il conteggio e passano `kb = fine − inizio` a `Record`. Niente tabelle nuove: `startKb` è una variabile locale accanto a `startTimer` nei 16 punti di `shardai.lua` e nei 16 di `unit.lua` (solo le due righe di ogni punto cambiano). Riga: `... call=Update ms=12.3 kb=-48210.3` (`%.1f`, con segno). Spento il timer, niente letture di memoria. Riepilogo invariato. Commento in testa al file aggiornato con il formato e una riga su come si legge `kb`.

**Test busted**: nel mondo dei timer `world.heap` è fisso (la `collectgarbage("count")` finta dello spec), quindi le righe esistenti hanno `kb=0.0`; un test nuovo con il behaviour che fa scendere l'heap di 48210,34 KB (frame 4) e salire di 1536,26 KB (frame 5): quattro righe, behaviour e modulo, `kb=-48210.3` e `kb=1536.3`. Sotto soglia nessuna riga: test esistente, in verde. Mutazioni, ognuna rilevata (1 fallito): segno invertito (`startKb - fine`), `kb` letto solo all'inizio (`startKb - startKb`).

**Partita A** (STAI contro SimpleAI, 15 minuti, `run_engine_game.sh`, uscita 0 in 20 s): STAI 125 unità, 2 fabbriche, 17 mex; SimpleAI 69/1/6. Relay 2999 messaggi, 9951 ordini, 10 rifiutati. Memoria per frame media 0,57 KB, max 33,2 KB, heap 15,3 MB. Nessuna riga `[AI Loader] error`. Righe `[Shard timer]`: **1**

| frame | modulo | call | ms | kb |
|---|---|---|---|---|
| 0 | ArmyHST | Init | 20,7 | 20853,7 |

Lettura: l'`Init` di `ArmyHST` alloca circa 20 MB (le tabelle dei tipi di unità), il tempo è suo e non del garbage collector. Una prima partita uguale (infolog nella cartella temporanea, cancellata) ha dato anch'essa 1 riga (`ArmyHST` con `spikes=1` nel riepilogo), STAI 151/2/21.

**Costo della lettura**: nessun rallentamento visibile. Durata della partita 20 s contro 21 s di T17; nel riepilogo `UnitHandler` somma 1161,7 ms (T17: 1583,4), `BuildersBST` 49,4 ms (T17: 84,1) — varianza fra partite, ma nessun segno di crescita.

**Controlli**: `lx --lua-version 5.1 test` 2827 successi, 0 falliti, 1 pending di sempre. StyLua 2.5.2 pulito sui quattro file. EmmyLua 0.24.0: 19 errori prima e dopo; `timers.lua` 0 diagnostiche (i warning totali cambiano da un'esecuzione all'altra, 23508/23300). `run_engine_tests.sh`: `RESULT: ok`. `.emmyrc.json` ripristinato.

**Nota per la guida**: il comando `awk -F'ms='` della guida funziona ancora (`sort -g` legge il numero davanti a ` kb=`). L'esempio della guida usa ancora `module=TaskQueueBST`, che in questo STAI non esiste (già notato in T17): non l'ho cambiato.

### T17 (agente locale, 25 novembre 2026) — verificato dal coordinatore (`ShardTimers` è un globale del gadget: scostamento accettato, serve a `shardai.lua` e `unit.lua`)

**Commit**: `b204166b0a` (tempi), `f5745cb437` (`ShardMemStats` da codice), `202eddbf18` (guida e strumenti).

**1. Tempi** — `shard_runtime/loader/timers.lua`, unsynced, incluso da `ShardAILoader.lua` e reso visibile al runtime come globale del gadget `ShardTimers` (lo leggono `shardai.lua` e `unit.lua`; senza loader, come negli spec del runtime, le funzioni diventano vuote).
- In cima: `TIMERS_ON = true`, `SPIKE_MS = 10`.
- Quattro funzioni piccole: `BeginModule`/`EndModule` attorno a ogni chiamata a un modulo in `shardai.lua` (Init, Update, ScheduledUpdate, GameMessage e tutti i gestori degli eventi: 16 punti), `BeginBehaviour`/`EndBehaviour` attorno a ogni chiamata a un behaviour in `unit.lua` (Update nei due rami, PreActivate+Activate come `call=Activate`, Owner*/Unit* degli eventi, GameEnd). `delivery.lua` e `scheduler.lua` non toccati; le righe commentate (`game:StartTimer`, tracy) restano, e il codice dei timer di `game.lua` e del widget pure.
- Riga sopra soglia (strettamente > 10 ms), tutti i campi presenti:
  `[Shard timer] frame=5 ai=STAI team=0 ally=0 scope=team module=UnitHandler behaviour=BuildersBST call=Update ms=12.3`
  `team=-` per ally e global, `ally=-` per global, `behaviour=-` per i moduli. Il modulo di un behaviour è quello la cui chiamata è in corso quando il behaviour è chiamato (quello che tiene l'unità); `BeginModule` restituisce il modulo esterno e `EndModule` lo rimette, senza tabelle. Il tempo di un modulo include i behaviour che chiama: un behaviour lento dà due righe.
- Riepilogo a `GameOver`, o a `Shutdown` se la partita non è finita (una volta sola): `[Shard timer summary] names=N spike_ms=10`, poi per nome, somma più alta prima: `name= kind= calls= min= max= avg= sum= spikes=` (ms).
- **Risoluzione**: `Spring.DiffTimers(Spring.GetTimerMicros(), t0, true, true)` (quarto argomento `fromMicroSecs`), letti nel loader e non nell'ambiente dei moduli. In partita il riepilogo mostra `min=0.001`: risoluzione sotto il ms confermata. Il passo di `GetTimerMicros` cresce con l'uptime (memoria: 256 µs dopo 45 minuti), sempre sotto i decimi di ms richiesti fino a lì.
- Un errore dentro un modulo (preso da `xpcall` in `delivery.lua`) salta `EndModule`: quella chiamata non viene contata e il «modulo corrente» resta quello fino alla prossima `BeginModule`.

**3. `ShardMemStats`** — `memstats.lua`: `SHARD_MEM_STATS = true` in cima; tolti `Spring.GetConfigInt` e la rilettura ogni minuto. `SetMeasuring`/`SetEnabled` esistono solo per gli spec.

**Strumenti e guida**: `run_engine_game.sh` non usa più `SHARD_MEM_STATS` (toglie solo un eventuale `ShardMemStats` vecchio dallo springsettings temporaneo), stampa le righe `Shard timer summary` e il numero di righe `[Shard timer]`. `.ai-notes/drafts/README.md`: sezione «How to debug» (i due interruttori, la soglia, i due formati, un comando per i picchi più alti), voce 12 dell'indice.

**Test busted** (spec del loader unsynced, 7 nuovi in «with the timers»): riga sopra soglia con tutti i campi per behaviour e modulo; nessuna riga a 10 ms e sotto; ally e global con il loro scope; `call=UnitCreated`; riepilogo con conteggi, min, max, media, somma, spikes, scritto a GameOver e una volta sola; spento → nessuna lettura del timer e nessuna riga; acceso dalla costante. Memstats: i test usano lo switch al posto di springsettings; «riprende a misurare dopo /set» sostituito da «misura con springsettings vuoto: lo switch è nel codice». Gli spec sovrascrivono gli switch (`world.timers`, `world.memStats`; `"code"` lascia il valore del file).
Mutazioni, ognuna rilevata: `TIMERS_ON = false`, `<` al posto di `<=` sulla soglia, `SetEnabled` ignorato, riepilogo scritto più volte, modulo corrente non registrato, `spikes` non contato, `max` sbagliato, `SHARD_MEM_STATS = false`, tolta la misura di UnitCreated in `shardai.lua`, tolta quella di Update in `unit.lua` (3 falliti), tolto il riepilogo da GameOver (1 fallito dopo aver rafforzato il test: prima `Shutdown` lo copriva).

**Partita A** (STAI contro SimpleAI, 15 minuti, `run_engine_game.sh`; uscita 0 in 21 s): STAI 122 unità, 2 fabbriche, 15 mex; SimpleAI 85/1/11. Relay 3268 messaggi, 10255 ordini, 9 rifiutati. Nessuna riga `[AI Loader] error`. Memoria per frame: media 0,4-0,6 KB, massimo 35,7 KB; picco heap 15374 KB.
- Righe `[Shard timer]`: **2**, tutte e due a `Init` (frame 0), nessuna durante il gioco:

| frame | modulo | call | ms |
|---|---|---|---|
| 0 | ArmyHST | Init | 20,6 |
| 0 | MapHST | Init | 18,2 |

- Riepilogo (29 nomi; i primi per somma, ms):

| nome | tipo | chiamate | max | media | somma |
|---|---|---|---|---|---|
| UnitHandler | modulo | 31672 | 4,1 | 0,050 | 1583,4 |
| LabsHST | modulo | 27032 | 0,3 | 0,011 | 307,9 |
| ScoutBST | behaviour | 302838 | 0,9 | 0,000 | 130,2 |
| EcoHST | modulo | 27032 | 0,7 | 0,004 | 117,7 |
| AttackHST | modulo | 27032 | 0,3 | 0,004 | 102,8 |
| TargetHST | modulo | 27032 | 0,1 | 0,004 | 100,1 |
| BuildersBST | behaviour | 145254 | 1,6 | 0,001 | 84,1 |
| BootBST | behaviour | 587629 | 0,1 | 0,000 | 83,5 |
| RaidHST | modulo | 27032 | 0,1 | 0,003 | 70,7 |
| LosHST | modulo | 32294 | 0,2 | 0,002 | 69,4 |

  Il massimo di una chiamata durante il gioco è 4,1 ms (UnitHandler, che include i behaviour delle unità).
- Lettura: in headless, con una sola STAI e questo STAI di `shard/fase1`, nessuna chiamata supera 10 ms dopo l'avvio. I picchi gravi che l'utente vede vanno cercati in una partita vera con lo stesso codice (le righe e il riepilogo ci sono già): se lì non compaiono righe, i picchi non stanno dentro moduli o behaviour (garbage collector, engine, widget). Nota: `TaskQueueBST` dell'esempio del compito non esiste in questo STAI.

**Controlli**: `lx --lua-version 5.1 test` 2735 successi, 0 falliti, 1 pending di sempre. StyLua 2.5.2 pulito sui file toccati. EmmyLua 0.24.0: 20 errori, gli stessi; `timers.lua` e `memstats.lua` 0 diagnostiche, warning di `unit.lua` da 9 a 6. `run_engine_tests.sh`: `RESULT: ok`. `.emmyrc.json` ripristinato.

### T16 (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Commit**: `05f3c46453` (`maxInstances` per partita), `a816f926b9` (20 ordini per messaggio). Dopo il rebase: `39382534`, `cee1aca2`.

**1. `maxInstances` per partita**

- File nuovo `shard_runtime/loader/admission.lua`, puro (nessuna chiamata `Spring.*`), includibile dal synced: `Admission.MAX_INSTANCES_PER_AI_TYPE = 2` (unico posto da cambiare) e `Admission.Admitted(aiTeams, maxInstances?)` → `teamID -> true`. Ordina per ID i team di `aiTeams` (la stessa tabella da cui `SetupAI` legge il tipo, costruita da `Spring.GetTeamLuaAI` identica su tutti i client) e ammette i primi N di ogni tipo. Il synced non serve: l'input è lo stesso ovunque e non cambia durante la partita, quindi nessun messaggio né rules param.
- `types.lua`: tolta la costante locale; `Setup` calcola `admitted` una volta; `AtInstanceLimit` guarda solo `admitted[id]`. Il cambio di host passa da `LoadAI` → stessa tabella, quindi chi è escluso resta escluso e chi è ammesso resta ammesso. Riga di log: `[AI Loader] AI team 2 not started: 2 SpecAI AIs already in this game, the most one AI type may have`.
- `relay.lua`: `Setup(hostOf, admitted)`; in `CheckHeader`, dopo il controllo `sender`, un team non ammesso dà `Reject("excluded")` (compare nella riga di chiusura come gli altri motivi). `ShardAILoader.lua` synced: `Relay.Setup(Hosts.HostOf, Admission.Admitted(aiTeams))`.
- Il registro degli host non cambia: anche un team escluso riceve `aiHostPlayer`, ma non parte e i suoi messaggi sono rifiutati.

**Test** (nuovi): unsynced — conta la partita e non il client (client che ospita solo il team 2: non parte); ammessi i primi per ID anche con tipi misti (team 0 PercAI, 1-3 SpecAI → 1 e 2 sì, 3 no); escluso resta escluso quando l'host arriva qui; ammesso resta ammesso quando arriva qui (team 0 arriva su un client che ha già 1; con la vecchia regola il client faceva girare 1 e 2 e rifiutava lo 0). Synced — il relay rifiuta il team 2 escluso anche dal suo host (`excluded = 1`); tipi diversi contano separati anche nel relay.
Mutazioni: codice vecchio → 4 falliti; relay senza controllo → 1; senza ordinamento → 6; un conteggio unico per tutti i tipi → 2. Il test «escluso resta escluso» passa anche col codice vecchio (lì il client aveva già 2 AI): lo tengo perché fissa il requisito 2.

**2. 20 ordini per messaggio**: `MAX_ORDERS_PER_MESSAGE = 20`. Test aggiornati: 21 ordini → 20 + 1; gruppo di 6 dopo 15 → 15 poi 7; gruppo di 21 da solo; relay accetta 20 e rifiuta 21 (`count`); '2-1' dopo 19 ordini va nel messaggio dopo. Con la costante a 10 falliscono 4 test.

**Controlli**: `lx --lua-version 5.1 test` 2728 successi, 0 falliti, 1 pending di sempre. StyLua 2.5.2 pulito sui file toccati. EmmyLua 0.24.0: 20 errori, gli stessi; `admission.lua`, `relay.lua`, `types.lua` 0 diagnostiche. `run_engine_tests.sh`: `RESULT: ok`. `.emmyrc.json` ripristinato. Nessuna partita (il codice di gioco è cambiato come previsto).

### T15 (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Commit**: `45b8a1529f` (collect d'avvio), `00e5c38bae` (10 ordini per messaggio), `bcb1cd83be` (tablepool).

**1. `collect` d'avvio**

- Vecchia, `AILoader.lua` r. 276, in `gadget:Initialize` dopo il catch-up, senza condizione: `collectgarbage('collect')`.
- Nuova, `loader/lifecycle.lua` `CatchUpAfterReload`, dopo l'`if spGetGameFrame() > 0`, quindi senza condizione come la vecchia: `-- clean start, as in the old loader` / `collectgarbage("collect")`. Gira solo sui client che ospitano AI (`Initialize` esce prima negli altri), come la vecchia nel suo ramo.
- Test: una sola `collect` in `Initialize` dopo un reload, chiamata quando le AI sono già partite. Il test della rete di sicurezza «solo su frame divisibili per 121» ora svuota il log dopo l'avvio (contava anche questa).

**2. Ordini per messaggio**

- Costante unica `MAX_ORDERS_PER_MESSAGE = 10` in `shard_runtime/ordercodec.lua`, nella tabella `OrderCodec`. Motivo: è già il file del formato incluso da entrambi i lati (outbox unsynced e relay synced), puro e includibile dal synced; nessun file nuovo, nessun `GG`/globale. `outbox.lua` e `relay.lua` fanno `local MAX_ORDERS_PER_MESSAGE = OrderCodec.MAX_ORDERS_PER_MESSAGE`. Il relay prima accettava fino a 4000.
- **Regola tenuta**: un gruppo (gli ordini di una chiamata `GiveOrder` '2-1' o '1-2') non si spezza. Con più di 10 ordini va da solo in un messaggio, e il relay lo **rifiuta intero** (`count`): per esempio un ordine '1-2' a 11+ unità, o una coda di 11+ comandi a una unità, si perde tutto. Prima succedeva solo oltre 4000. Nella partita sotto i rifiutati sono 10 (T14: 13), ma il conteggio per motivo non esce nella riga di chiusura: non so quanti siano `count`. Da decidere: spezzare i gruppi grandi o scartarli nell'outbox con un `Warn`.
- Test: 11 ordini → due messaggi (10 + 1); gruppo di 6 dopo 5 ordini → 5 poi 7; gruppo di 11 inviato da solo; il relay accetta 10 e rifiuta 11 (`count`). Senza la modifica: 5 falliti + 1 errore.

**3. `tablepool`**

- `shard_runtime/tablepool.lua`: `TablePool.New()`, `pool:Get()` (una tabella vuota, riusata o nuova), `pool:Release(t)` (svuota con `pairs` e la tiene). Niente limiti né misure. Commento in testa: conviene con centinaia di tabelle brevi per frame, non per poche o per tabelle che vivono a lungo.
- Accesso: `local TablePool = shard_include("tablepool")`. Motivo: la `shard_include` di ogni AI cerca già in `shard_runtime/` dopo la cartella dell'AI, quindi funziona da moduli e behaviour senza toccare il boot né aggiungere globali; con l'ambiente per tipo il file gira una volta per tipo di AI.
- Test: tabella vuota, riuso svuotato (array e hash), ogni tabella data una volta sola, nessuna allocazione dopo il riscaldamento (`collectgarbage("count")` uguale su 5000 Get/Release). Mutazioni: Get sempre nuova → 3 falliti; Release senza svuotare → 1 fallito. Nessun modulo lo usa.

**Controlli**: `lx --lua-version 5.1 test` 2722 successi, 0 falliti, 1 pending di sempre. StyLua 2.5.2 pulito sui file toccati. EmmyLua 0.24.0: 20 errori, gli stessi; `tablepool.lua` 0 diagnostiche (aggiunto `---@class TablePool`), gli altri file toccati come prima; il totale dei warning nel resto dell'albero oscilla fra due esecuzioni sullo stesso codice. `run_engine_tests.sh`: `RESULT: ok`. `.emmyrc.json` ripristinato.

**Partita A** (STAI contro SimpleAI, `SHARD_MEM_STATS=1`, 15 minuti, uscita 0; nessuna riga `[AI Loader] error`, solo gli errori di sempre)

| | T15 | T14 |
| --- | --- | --- |
| unità STAI min. 1/5/10/13 | 6 / 36 / 74 / 123 | 6 / 31 / 90 / 134 |
| a fine partita (min. 14) | 145 unità, 2 fabbriche, 25 mex | 185, 2, 28 |
| relay: messaggi | **4071** | 2658 |
| relay: ordini dati | 15062 | 15057 |
| relay: ordini rifiutati | 10 | 13 |
| ordini per messaggio, media | 3,7 | 5,7 |
| memoria per frame, medie | 0,18–0,55 KB | 0,18–0,70 KB |
| memoria per frame, massimo | 74 KB (min. 13) | 159 KB (min. 11) |
| heap | 13,1–14,9 MB | |

Lettura: stessi ordini, +53 % di messaggi (i picchi oltre 10 ora vanno sui frame dopo). Unità a fine partita più basse, ma è una partita sola: le differenze di gioco sono nel rumore fra due partite, non ho modo di attribuirle al limite.

### T1 (agente locale, 23 novembre 2026) — verificato dal coordinatore: 95 file identici a `3ad8f3fb^`, nessun file fuori posto

**Fatto**

1. `CLAUDE.local.md` locale: fase «fase 1, runtime», riga che rimanda a questo protocollo. Non committato.
2. Commit 1 `5799277142` «Recupero di Shard e STAI com'erano a 3ad8f3fb^»: 95 file, 19.059 righe, identici a `3ad8f3fb^`.

   | Percorso | File | Righe |
   | --- | --- | --- |
   | `luarules/gadgets/ai/shard_runtime/` | 31 | 4.247 |
   | `luarules/gadgets/ai/STAI/` | 43 | 11.700 |
   | `luarules/gadgets/ai/Shard/` | 18 | 1.850 |
   | `luaui/Widgets/shard_help_draw.lua` | 1 | 1.164 |
   | `common/stai_factory_rect.lua` | 1 | 50 |
   | `luaui/Tests/ai_stai_factory_rect.lua` | 1 | 48 |

   File chiesti che a `3ad8f3fb^` non esistono: nessuno. Non recuperati, come chiesto: `luarules/gadgets/AILoader.lua`, `luaai.lua`.
3. Commit 2 `44c70d3557` «Shard: tolti backend nativo, hooks e scansione dei metal spot»: 9 file, 2 righe aggiunte e 713 tolte.
   - Tolti `shard_runtime/spring_cpp/` (5 file), `shard_runtime/hooks.lua` e `shard_runtime/spring_lua/metal.lua`.
   - `spring_lua/boot.lua`: tolto `"hooks"` da `runtime_includes`.
   - `spring_lua/map.lua`: `map.metalSpots = {}` con un commento che rimanda ai game rules param di BAR (`api_resource_spot_finder`: `mex_count`, `mex_x<i>`…). Ho lasciato una tabella vuota invece di niente perché `map:SpotCount()` e `map:GetSpot()` la leggono; da rivedere quando si collegano i game rules param.
4. Verifica: partita headless (`tools/headless_testing/startscript.txt`, engine 2026.07.04, cartella dati separata per non toccare il gioco aperto), confrontata con la stessa partita sul commit `a3676418d8` prima di T1.
   - Il gioco si avvia e si chiude da solo, codice d'uscita 0, nessun crash.
   - Unico errore nuovo che cita STAI: `[Test Runner] ERROR: ai_stai_factory_rect.lua | LuaUI/Tests/ai_stai_factory_rect.lua did not return a test table { skip, setup, test, cleanup }` (2 volte). Il file recuperato definisce funzioni globali e non restituisce nulla; il test runner di oggi vuole `return { test = … }`, come `luaui/Tests/selftests/test_assertions.lua`. Esce solo nelle partite di test, non in una partita normale.
   - Nessun errore che citi `shard`. `shard_help_draw.lua` ha `enabled = false` e non viene caricato; le cartelle sotto `luarules/gadgets/ai/` non vengono caricate dal gestore dei gadget.
   - Gli altri errori (`setfenv: cannot change this environment` ×16, `gui_pip` `CreateShader`, `gui_sensor_ranges_jammer_preview`, groundFX atlas) c'erano già prima di T1.

**Problemi e domande**

- `luaui/Tests/ai_stai_factory_rect.lua`: lo adeguo al formato del test runner (`return { test = test }`) o lo tolgo finché non serve? Ora genera l'errore sopra in ogni partita di test.
- Riferimenti rimasti a file tolti, non chiesti dal compito e quindi non toccati:
  - `shard_runtime/api.lua` righe 26-27 e `STAI/boot.lua`, `Shard/boot.lua` riga 6: `spring_cpp/...` nel ramo `elseif game_engine` (solo AI native, ora morto);
  - `shard_runtime/shard_null/boot.lua` riga 11: `require "shard_runtime/hooks"`.
- `CLAUDE.local.md` dice ancora che il codice rimosso «non va ripristinato» e «non committare `.ai-notes/`»: contraddicono T1 e questo protocollo. Al primo tentativo il recupero è stato bloccato dal sistema di permessi; è passato quando l'utente ha ridato «vai».
- La copia locale della vecchia proposta (fase 0) è in `.ai-notes/proposta-architettura.fase0-locale.md`, ignorata da git.

### T1b (agente locale, 23 novembre 2026) — verificato dal coordinatore

1. Commit `11c678127f`: `luaui/Tests/ai_stai_factory_rect.lua`, aggiunto `return { test = test }` in fondo (+2 righe, verifiche invariate). Partita headless come in T1: `PASS: ai_stai_factory_rect.lua` (2 volte), l'errore `did not return a test table` non c'è più, codice d'uscita 0, nessun errore che citi `shard` o `STAI`.
2. Commit `c54881ed25`: tolti i rami `elseif game_engine` con `spring_cpp` da `shard_runtime/api.lua` (−4 righe), `STAI/boot.lua` e `Shard/boot.lua` (−2 righe ciascuno), e `require "shard_runtime/hooks"` da `shard_runtime/shard_null/boot.lua` (−1). Nessun riferimento a `spring_cpp` o `hooks` rimasto sotto `luarules/gadgets/ai/`. Rimangono in `STAI/boot.lua` e `Shard/boot.lua` i secondi rami `elseif game_engine` (`ai = STAI()` e simili), che non citano file tolti: non toccati.
3. `CLAUDE.local.md` locale aggiornato come chiesto (contesto, `.ai-notes/` tracciati, impegno). Non committato.

### T2 (agente locale, 23 novembre 2026) — verificato dal coordinatore

**Commit**

- `a6331fda33` «Shard: include per tipo di AI, con ambiente e cache» (punti 2 e 3): `shard_runtime/spring_lua/boot.lua` +30 −2; spec nuova `spec/luarules/gadgets/ai/shard_runtime/spring_lua/boot_spec.lua`, 152 righe.
- `1fe993dddb` «Shard e STAI: tolti i rami game_engine da boot.lua» (punto 4): `STAI/boot.lua` −2, `Shard/boot.lua` −2. Restano `if ShardSpringLua … return` e il ramo `else` di `shard_null`.

**Cosa fa `shard_generate_include_func(runtime_path, ai_path, env)`**

- Senza `env`: stesse righe di prima (`return VFS.Include(file)`, nessuna cache).
- Con `env`: una cache per funzione generata, chiave `string.lower` del percorso del candidato trovato; `VFS.Include(file, env)` solo alla prima richiesta. Un risultato `nil` si memorizza come sentinella `CACHED_NIL` (tabella locale del file); `false` si memorizza così com'è. File inesistente: stessi messaggi di prima, niente in cache. Un file che va in errore non entra in cache: l'errore risale e la richiesta successiva lo riesegue.
- La logica della cache sta in una funzione locale `cachedInclude`, sopra il commento `---` della funzione pubblica, che ha la riga `@param env`.

**Test** (busted, vedi la nota sugli strumenti sotto)

- Spec da sola: 6 successi.
- Suite completa: `2550 successes / 0 failures / 0 errors / 1 pending`, uguale anche con `SPEC_ORDER=reverse`. Prima del compito: 2544 / 0 / 0 / 1 (il pending è `spec/gamedata/def_invariants_spec.lua:321`, già presente).
- Contro il `boot.lua` di prima del compito: falliscono i primi 5 casi (classi separate e fuori dall'ambiente globale, file incluso due volte, maiuscole diverse, `nil`/`false`, file del runtime una volta per tipo). Il sesto («senza ambiente, rieseguito a ogni include nell'ambiente del chiamante») passa con entrambe le versioni: fissa il comportamento che il compito chiede di non cambiare.

**Controlli**

- StyLua 2.5.2: la spec è pulita. Nei sorgenti nessuna riga scritta da me cade in una differenza di StyLua; le differenze più vicine sono righe vecchie accanto (`return function( file )`, righe 46-47). I file recuperati non sono formattati con StyLua: rispetto a `master`, in una PR verso BAR, il controllo di formato li segnalerebbe per intero.
- EmmyLua 0.24.0: 25 errori prima e dopo, nessuno nei file toccati. Warning nei file toccati: `STAI/boot.lua` e `Shard/boot.lua` da 5 a 4, `spring_lua/boot.lua` 0, spec 0. Il totale dei warning cambia di qualche decina fra due esecuzioni sullo stesso albero (in file estranei come `common/constants.lua`), quindi non lo uso come confronto.
- Headless come in T1: codice d'uscita 0, nessun errore nuovo rispetto al commit prima di T1, `PASS: ai_stai_factory_rect.lua`. Nota: la partita non esegue `spring_lua/boot.lua`, perché nessun loader lo include ancora; la prova del comportamento è solo la spec.

**Dubbi**

- Posizione della spec: `spec/luarules/gadgets/ai/shard_runtime/spring_lua/boot_spec.lua`, cioè dentro la cartella chiesta ma rispecchiando il sorgente (`spring_lua/boot.lua`). Se la vuoi direttamente in `shard_runtime/`, è uno spostamento.
- Formato della spec: `loadfile` + `setfenv` con un ambiente costruito a mano, come `spec/luarules/gadgets/api_game_pause_spec.lua`, non `spec/support/spec_env.lua`: serve un VFS finto che conti le esecuzioni, ignori le maiuscole e non cada mai sui file veri. La spec è circa 5 volte il codice che copre (152 contro 30 righe): ogni caso ha bisogno della sua coppia di file finti, e `.github/spec-instructions.md` chiede una frase che lo giustifichi in una PR.
- Firma: la chiave di cache è il percorso del candidato trovato, quindi `"foo"` della cartella dell'AI e `"foo"` del runtime sono due voci diverse, ed è giusto così. Un file che include sé stesso, direttamente o tramite altri, mentre gira non è ancora in cache e si riesegue come prima: nessuna protezione dai cicli, non chiesta.
- Restano riferimenti a `game_engine` in `shard_runtime/shard_null/map.lua:65` (codice vivo nel ramo `shard_null`) e in commenti di `shard_null/game.lua` e `spring_lua/game.lua`: non toccati (punto 5).
- `CLAUDE.local.md` locale: decisione 1 aggiornata con `Scope()` obbligatorio. Non committato.

**Strumenti**

- `lx --lua-version 5.1 test` su questa macchina non parte: l'interprete Lua che lux compila non esporta i simboli `lua_*`, e penlight si ferma su `pl.path requires LuaFileSystem` (`lfs.so: undefined symbol: lua_gettop`). Ho eseguito lo stesso busted di `.lux/` con un Lua 5.1.5 compilato nello scratchpad con `-Wl,-E` (sorgente ufficiale, sha256 `2640fc56…5333`) e gli stessi percorsi delle dipendenze. Il CI, che usa il suo lx, non dovrebbe esserne toccato.
- `lx` riscrive anche `.emmyrc.json` (percorsi `lib/` delle dipendenze compilate): l'ho riportato com'era, non è nei commit.

### T2b (agente locale, 23 novembre 2026) — verificato dal coordinatore

**Commit**

- `9918a93bbf` «gen(stylua): formattazione di Shard e STAI recuperati»: 79 file, +5310 −4459.
- `30d88b9246`: hash aggiunto a `.git-blame-ignore-revs`, stesso formato delle righe esistenti.

**File**

- 87 file `.lua` nei percorsi del compito; StyLua 2.5.2 (`--respect-ignores`, `.stylua.toml`) ne ha cambiati 79, gli altri 8 erano già formattati. Nessuno escluso.
- Fine riga: tutti CRLF. `shard_runtime/spring_lua/unit.lua` era LF nel blob; ora è CRLF come gli altri.

**Confronto del bytecode**

- `luac5.1 -s -o` prima/dopo: **identico solo per 28 file su 87**. Gli altri differiscono anche senza modifiche di codice, perché `-s` toglie le righe delle istruzioni ma non `linedefined`/`lastlinedefined` nell'intestazione di ogni funzione: basta che StyLua sposti una funzione di una riga (es. `class.lua`, funzione 3–45 → 3–47) e il file binario cambia.
- Confronto usato al suo posto: `luac5.1 -l -l -p` (istruzioni, costanti, locali, upvalue di ogni funzione), tolti solo indirizzi di memoria, intervalli di righe delle funzioni e colonna `[riga]`. **87 file su 87 identici.** Quindi nemmeno `sort_requires` ha riordinato nulla (`shard_null/boot.lua` incluso).

**Test**

- `lx --lua-version 5.1 test` (lux e Lua 5.1 di sistema): `2550 successes / 0 failures / 0 errors / 1 pending`, come T2. `lx` ha riscritto `.emmyrc.json`: rimesso com'era, non nei commit.
- Headless come in T2: codice d'uscita 0, insieme delle righe d'errore identico a T2, `PASS: ai_stai_factory_rect.lua` (2 volte).

### T3 (agente locale, 23 novembre 2026) — verificato dal coordinatore

**Commit**

1. `04e219c0f3` «Shard e STAI: Scope() "team" in tutti i moduli»: 26 file, +4 righe ciascuno (`Scope()` subito dopo `internalName()`), nient'altro.
2. `b28f1d888c` «Shard: ambiti team, ally e global nel caricamento dei moduli»:

   | File | + | − |
   | --- | --- | --- |
   | `shard_runtime/shardai.lua` | 92 | 25 |
   | `shard_runtime/module.lua` | 18 | 2 |
   | `shard_runtime/aibase.lua` | 15 | 3 |
   | `shard_runtime/shardally.lua` (nuovo) | 22 | 0 |
   | `shard_runtime/shardglobal.lua` (nuovo) | 20 | 0 |
   | `shard_runtime/spring_lua/boot.lua` | 2 | 0 |
   | `spec/luarules/gadgets/ai/shard_runtime/shardai_spec.lua` (nuovo) | 259 | 0 |

**Cosa fa**

- `Module:Scope()` restituisce `"error"`, con il commento `---` nello stile di `internalName()`.
- `ShardAI:Scope()` `"team"`; `ShardAI:Init` passa ogni classe di `modules.lua` a un nuovo `ShardAI:LoadModule(moduleClass)`, che legge `Name()`, `Scope()` e `internalName()` sulla classe, prima di creare l'istanza:
  - `Scope()` mancante (la classe non ha il metodo) o fuori dai tre valori: `Warn` con nome e valori validi, una volta per classe (tabella locale a chiavi deboli `warnedScopes`), modulo non caricato;
  - ambito più stretto del contenitore: saltato senza avvisi;
  - poi i controlli di prima su `internalName` `"error"` e sui duplicati, con gli stessi messaggi;
  - ambito più largo: `self[internalName]` = l'istanza tenuta da `self.ally` (per `"ally"`) o `self.global` (per `"global"`), solo se sta nei suoi `modules`; altrimenti `Warn` «no ally/global object holds it». Non entra in `self.modules`;
  - stesso ambito: istanza, `Info` «adding», `self[internalName]`, `self.modules`, `SetAI`, come prima; `newmodule` è `local`.
- `Init` include `behaviourfactory` e `unit` solo se `self:Scope() == "team"`.
- `AddModule`: se `Scope()` del modulo differisce da quello del contenitore, `Warn` e niente.
- Callback invariati: scorrono solo `self.modules`.
- `ShardAlly = class(ShardAI)` e `ShardGlobal = class(ShardAI)`, con `Name()` `"ShardAlly"`/`"ShardGlobal"`, `internalName()` `"shardally"`/`"shardglobal"`, `Scope()`, e il commento `---` sui campi impostati dal loader. Aggiunti a `runtime_includes` di `spring_lua/boot.lua` dopo `"shardai"`.

**Punto 4: dove e perché**

Un metodo `AIBase:ConsoleOwner()`: guarda l'ambito di `self.ai or self` (il contenitore per moduli e behaviour, l'oggetto stesso per un contenitore) e restituisce `"ally <allyId>"`, `"global"` o, per un team, `self.game:GetTeamID()` come prima. Le cinque chiamate `SendToConsole(self.game:GetTeamID(), …)` di `AIBase:Warn/Info/EchoDebug` e `Module:Warn/EchoDebug` passano a `self:ConsoleOwner()`. È il punto più piccolo che copre tutto: `AIBase` è la base di `Module`, `ShardAI` (e quindi di `ShardAlly`/`ShardGlobal`) e `Behaviour`. Non ho toccato `game:GetTeamID()` perché i moduli usano il suo valore per decidere (unità mie, scheduler): lì un ambito al posto di un team sarebbe un errore silenzioso, mentre `nil` resta il valore onesto. Nota: oggi `Spring.Echo(nil, …)` non va in errore; senza la modifica la riga diceva `nil`.

**Test**

- Spec nuova, 9 casi: Scope mancante e sconosciuto (un solo `Warn` per classe con 2 ally e 3 team); istanze condivise e separate; raggiungibilità dei tre ambiti verso l'alto e non verso il basso; `Init` una volta per modulo condiviso e un `Update` a ogni modulo una volta; `behaviourfactory`/`unit` solo per i team; `AddModule` di un modulo d'altro ambito; senza `ally`/`global` (due casi); `Warn` da moduli `"ally"`, `"global"` e `"team"` con il proprietario giusto.
- Contro `shardai.lua`/`module.lua`/`aibase.lua`/`boot.lua` di prima (con i due file nuovi presenti): 8 falliscono; passa solo «loads and runs team modules as before», che fissa il comportamento da non cambiare.
- `lx --lua-version 5.1 test`: `2559 successes / 0 failures / 0 errors / 1 pending` (T2b: 2550). `.emmyrc.json` riscritto da `lx`, rimesso com'era.

**Controlli**

- StyLua pulito su tutti i file toccati e sulle righe aggiunte del commit 1. Su `STAI/taskshst.lua` `--check` segnala due tabelle che non ho toccato: StyLua non è idempotente su quel file (le riformatta al secondo passaggio). Fuori dalle righe del commit, quindi fuori dal gate.
- EmmyLua, confrontato con un'esecuzione sullo stato di prima: nei file toccati stessi conteggi (`shardai.lua` 27 warning, `aibase.lua` 1 errore `fname` nel blocco `tracy` e 4 warning, già presenti); nessun warning nei file nuovi. Per la spec ho aggiunto `need-check-nil, inject-field` alla riga `---@diagnostic disable` (accessi a tabelle costruite nel test); in `shardai.lua` un `---@type table<string, integer>` su `SCOPE_RANKS` toglie un falso «impossible if». Totale del repository: 23 errori ora, 25 nell'esecuzione di base; il conteggio oscilla fra esecuzioni come già visto in T2.
- Headless come in T2: codice d'uscita 0, righe d'errore identiche a T2, `PASS: ai_stai_factory_rect.lua` ×2.

**Scostamenti dal compito**

- I moduli di STAI con `class(Module)` sono 20, non 21: `STAI/overviewhst.lua` è tutto commentato. Non toccato.
- `shard_null/boot.lua` non carica `shardai` (richiede solo `class`, `aibase`, `module`): il ramo `shard_null` oggi non ha `ShardAI` e `STAI/boot.lua` vi fallirebbe su `class(ShardAI)`. Non ho aggiunto `shardally`/`shardglobal` lì: senza `shardai` diventerebbero `class(nil)`. Se serve, il compito è aggiungere tutti e tre.
- `Init` salta anche `unit`, non solo `behaviourfactory`, per gli ambiti condivisi: `unit.lua` è la `ShardUnit` con i behaviour.
- `Name()` di `ShardAlly`/`ShardGlobal` sono `"ShardAlly"`/`"ShardGlobal"`, non `"Shard"`: compaiono nelle righe di console accanto al proprietario e distinguono l'oggetto. Se «come in ShardAI» voleva dire lo stesso valore, è una riga per file.

**Dubbi**

- Difetto trovato, non corretto: `shard_runtime/behaviour.lua` riga 7 definisce `function Module:internalName() return "unknown behaviour" end` (dovrebbe essere `Behaviour:`). Poiché `Init` include `behaviourfactory` prima di `modules`, ogni classe di modulo creata dopo eredita `"unknown behaviour"`: il controllo su `internalName` `"error"` non scatta mai, e lo stesso varrebbe per un default di `Scope()` se fosse definito lì. Correzione di una parola; la lascio a un compito.
- `ShardAI:UnitCreated` avvisa «No modules found in AI» se `self.modules` è vuoto: un `ShardAlly` o `ShardGlobal` senza moduli propri lo direbbe a ogni unità, se il loader gli passa gli eventi. Da decidere con la consegna mirata.
- `warnedScopes` è per classe: con l'ambiente per tipo (T2) la classe è una sola per tutte le AI del tipo. Senza ambiente (include rieseguito) ogni contenitore ha classi nuove e l'avviso uscirebbe una volta per contenitore.
- Un modulo condiviso è cercato in `self.ally`/`self.global` solo se quel contenitore ha già fatto `Init`: l'ordine globale → ally → team della bozza del loader è quindi necessario, non solo comodo.

### T3b (agente locale, 23 novembre 2026) — verificato dal coordinatore

**Commit**

1. `9b5a27a61e` «Shard: internalName() di Behaviour, non di Module»: `shard_runtime/behaviour.lua` +1 −1 (riga 7); `shardai_spec.lua` +32 −4: `loadRuntime(extraFiles)` accetta file del runtime in più, e un `describe("behaviour.lua")` con due casi: `Module:internalName()` resta `"error"` dopo `behaviour.lua`; un modulo creato dopo, senza `internalName()`, non si carica (`team.modules` vuoto) e produce una volta «The module with the name noname module has no internal name!». Con la riga vecchia falliscono tutti e due (`9 successes / 2 failures`); con la nuova `11 successes`.
2. `273148b918` «Shard: shard_null carica shardai, shardally e shardglobal»: `shard_runtime/shard_null/boot.lua` +3, tre `require("shard_runtime/…")` subito dopo `module`, nell'ordine `shardai`, `shardally`, `shardglobal`. StyLua (`sort_requires`) non li riordina.

**Punto 2: cosa serve a `shardai.lua`**

Niente in più: al caricamento usa solo `class`, `AIBase` e `setmetatable` (`Spring.Echo` solo se esiste `tracy`). Provato con `lua5.1` da `luarules/gadgets/ai/`: `require("shard_runtime/shard_null/boot")` definisce `ShardAI`, `ShardAlly`, `ShardGlobal` (`Scope()` `"ally"`, `"global"`). Il ramo resta comunque non avviabile così com'è, per un motivo che non tocca questo compito: `require("STAI/boot")` si ferma prima, su `shard_include("ai")` (riga 6 di `shard_null/boot.lua` usa `require(file)`, che cerca `ai.lua` su `package.path`, non nella cartella dell'AI). Non l'ho cambiato.

**Controlli**

- StyLua pulito sui tre file toccati.
- `lx --lua-version 5.1 test`: `2561 successes / 0 failures / 0 errors / 1 pending` (T3: 2559). `.emmyrc.json` rimesso com'era.
- Headless come in T3: codice d'uscita 0, righe d'errore identiche a T3, `PASS: ai_stai_factory_rect.lua` ×2.

### T4 (agente locale, 23 novembre 2026) — verificato dal coordinatore

**Commit** (messaggi in inglese, su richiesta dell'utente)

1. `66cdb93a7f` «Shard: binary order encoding and per-AI outbox»: `shard_runtime/ordercodec.lua` (nuovo, 118 righe), `shard_runtime/spring_lua/outbox.lua` (nuovo, 296), `spring_lua/boot.lua` +1 (`"spring_lua/outbox"` in `runtime_includes`), `spec/luarules/gadgets/ai/shard_runtime/ordercodec_spec.lua` (nuovo, 499).
2. `adda135d9e` «Shard and STAI: GiveOrder and SyncOrder go through the outbox»: `spring_lua/game.lua` +77 −6, `spring_lua/unit.lua` +2 −2, `STAI/tool.lua` +1 −2, spec +85 −1 (i casi di `game:GiveOrder`, che con il `game.lua` di prima falliscono: 7 errori su 20).
3. `5f31cd0ccd` «Shard: headless test of the order encoding with the engine VFS»: `luaui/Tests/shard/test_ordercodec.lua` (nuovo, 67).

**`ordercodec.lua`**: restituisce una tabella (`VFS.Include` dal synced in T5) con le costanti (`MAGIC`, `VERSION`, `HEADER_SIZE`, `ORDER_FIXED_SIZE`, `PARAM_SIZE`, `MAX_PARAMS`), `IsOrderMessage`, `PackHeader`, `PackOrder`, `UnpackHeader` (versione, team, seq, frame, count, posizione del primo ordine; `nil` sotto i 16 byte), `UnpackOrder` (unità, comando, opzioni, n, posizione dei parametri, posizione dell'ordine dopo; `nil` se l'ordine o i suoi parametri escono dal messaggio). Versione+team e opzioni+n si leggono come U16. Nessuna tabella creata, nessuna chiamata unsynced. I parametri li legge chi chiama, come nella bozza (`VFS.UnpackF32(msg, pos, n)`).

**`outbox.lua`**: `ShardOutbox(teamID)` con array paralleli riusati (unità, comando, opzioni, n, gruppo) e una tabella di parametri per posizione della coda, riusata. `Queue` valida e accoda; `BeginGroup`/`EndGroup` tengono insieme gli ordini di una chiamata (se uno è scartato, cade tutto il gruppo); `Flush(frame, send)` prende i gruppi interi dalla testa finché stanno in 25 ordini (`MAX_ORDERS_PER_MESSAGE`; un gruppo più grande parte da solo), costruisce il messaggio con un buffer riusato e `table.concat`, sposta in testa il resto scambiando le tabelle dei parametri, poi chiama `send`. `Reset` svuota e riparte da seq 1. Le uniche tabelle nuove sono quelle dei parametri quando la coda cresce oltre il massimo raggiunto.
- `params`: `nil`, numero, array (≤ 255, altrimenti `Warn` e scartato) o tabella posizione `{x, y, z}`, appiattita in `x, y, z` più `[1]` se c'è, come faceva `Tool:TableToString` (STAI passa posizioni così in decine di punti, es. `scoutbst.lua:106`, `ShardUnit:Patrol`). Posizione senza `y`: scartato, come l'avviso «incomplete position» di STAI.
- `options`: maschera U8, oppure array di nomi (`"shift"`, `"alt"`, `"ctrl"`, `"meta"`, `"right"` → `CMD.OPT_*`, OR senza libreria di bit) e di maschere: `ShardUnit:Build` passa `{ 0 }` per default.

**I quattro metodi** (forma del vecchio loader, `git show 3ad8f3fb^:luarules/gadgets/AILoader.lua`):

| Metodo | Vecchio loader | Ora | Esempio da STAI |
| --- | --- | --- | --- |
| `'1-1'` | `GiveOrderToUnit(id, cmd, params, options)` | un ordine | `GiveOrder(self.id, CMD.GUARD, bossTarget, 0, "1-1")` (`buildersbst.lua:547`) |
| `'2-1'` | `GiveOrderArrayToUnit(id, {{cmd[i], params[i], options[i]}…})` | un ordine per comando, stessa unità, un gruppo | `GiveOrder(self.id, unitList, unitParams, unitOptions, "2-1")`, ondata di costruzione di una fabbrica (`labsbst.lua:163`: comandi `-unitDefID`, parametri e opzioni `0`) |
| `'1-2'` | `GiveOrderToUnitArray(ids, cmd, params, options)` | un ordine per unità, ognuno gruppo a sé | `GiveOrder(squad.cmdUnitId, CMD.MOVE, squad.path[squad.step], 0, "1-2")` (`attackhst.lua:250`) |
| `'2-2'` | `GiveOrderArrayToUnitArray(ids, cmds, true)`: **pairwise**, all'unità `i` il comando `i`, fino al più corto dei due | un ordine per unità, `id[i]` ← `cmd[i]`, `params[i]`, `options[i]` | nessun uso in STAI |

Nota su `'2-2'`: il compito lo descrive come «un array di comandi a un array di unità»; il vecchio loader passava `pairwise = true`, quindi ho seguito il vecchio loader (un comando per unità, non tutti a tutte).

Forme sbagliate: `Warn` e niente in coda (`'2-1'` e `'2-2'` vogliono array di comandi e, se presenti, di parametri e opzioni; `'1-2'` vuole un array di unità e **un** comando; metodo sconosciuto). Senza `self.ai.outbox`: un solo `Warn` per oggetto `game`, poi `false`. Tolti `game:GiveOrder(message)` e `game:SendLuaRulesMessage` (nessun altro uso). `ShardUnit:SyncOrder` restituisce `game:GiveOrder(id, cmd, params, opts, "1-1")`; `Tool:GiveOrder` restituisce `game:GiveOrder(...)` dopo il controllo sugli argomenti che c'era già; `SerializeOrder`/`DeserializeOrder` restano.

**Test**

- Spec, 20 casi: il `VFS` finto (byte noti di F32 1 e −2, S32 −1, U16 258, `PackF32({})` nil, `UnpackU8` all'ultimo byte nil); codec (andata e ritorno con negativi, decimali, limiti U16 e S32; STOP in ultima posizione; header corto e ordine tagliato); outbox (opzioni, parametri e limiti, 60 ordini in tre `Flush` con seq 1-2-3 e frame, gruppo non spezzato, gruppo da 30 da solo, gruppo scartato intero, `Reset`, coda vuota); `game:GiveOrder` (i quattro metodi, `'1-2'` con array di comandi, metodo sconosciuto, nessun outbox).
- Prova delle mutazioni: leggendo `n` come U8 senza ripiego falliscono 7 casi su 20; togliendo il vincolo dei gruppi falliscono 3.
- `lx --lua-version 5.1 test`: `2581 successes / 0 failures / 0 errors / 1 pending` (T3b: 2561). `.emmyrc.json` rimesso com'era.

**Test headless e byte order**: vedi il primo problema sotto. Il nuovo test risulta `PASS` nel runner ma il runner non lo esegue. L'ho quindi fatto girare con il `VFS` vero da un gadget temporaneo (non committato, tolto dopo ogni partita) che carica `luaui/Tests/shard/test_ordercodec.lua` e chiama `test()`, in synced e in unsynced, più una copia con un byte atteso sbagliato come controllo negativo. Risultato sulla versione committata: `synced test_ordercodec: ok`, `unsynced test_ordercodec: ok`, entrambe le copie sbagliate `FAILED … F32 1`. Il `VFS` vero scrive little-endian (F32 1 = `00 00 80 3F`, −2 = `00 00 00 C0`, S32 −1 = `FF FF FF FF`, U16 258 = `02 01`), `UnpackU8` all'ultimo byte restituisce nil, e codec e finto leggono gli stessi byte.

**Controlli**

- StyLua pulito su tutti i file toccati.
- EmmyLua: nessun errore nuovo (l'unico errore nei file toccati è `team` non definito in `game.lua:65`, già presente). Warning: 0 nei file nuovi; `game.lua` da 10 a 2, grazie a `---@class ShardGame` con il campo `ai`; `unit.lua` e `tool.lua` invariati (2 e 6). `---@class ShardOutbox` con i campi; nella spec ho aggiunto alla riga `---@diagnostic disable` le categorie che nascono dal caricare le classi via `env`.
- Headless finale: codice d'uscita 0, righe d'errore identiche a T3b.

**Problemi trovati**

1. **I test headless passano tutti senza girare.** Ogni test in `luaui/Tests/` risulta `PASS … [0 frames] [0 ms]` anche con un `error()` esplicito in `test()` (provato). Causa: `luaui/barwidgets.lua:1754-1758` (`widget.setfenv`, commit upstream #9658/#9660 «owned envs») rifiuta di cambiare l'ambiente se non è posseduto dal widget, scrive `setfenv: cannot change this environment` e restituisce la funzione invariata; `dbg_test_runner.lua:1079` e `:1100` usano proprio `setfenv` per mettere il file di test e `__runTestInternal` nell'ambiente del test, quindi `runTestInternal` non vede `test` e chiude con `PASS`. È l'errore «già presente» `setfenv ×16` che abbiamo ignorato da T1: i `PASS: ai_stai_factory_rect.lua` riportati in T1b–T3b non provano nulla. Non toccato (fuori compito, codice di BAR); probabilmente il runner dovrebbe costruire l'ambiente con `widget.newfenv()`. Da verificare se succede anche nel CI di BAR.
2. **I numeri Lua dell'engine sono float a precisione singola**, in synced e unsynced (verificato in gioco: `2^24 + 1 == 2^24`, `2147483647 == 2^31`, `0.1` con `%.17g` = `0.100000001490116`). Conseguenze:
   - interi esatti solo fino a 2^24: seq e frame di emissione restano esatti per 16.777.216 messaggi o frame, circa 155 ore a 30 frame al secondo con un messaggio per frame; oltre, `seq + 1 == seq` e il relay rifiuterebbe tutto;
   - `2147483647` non esiste: il primo test headless con `seq = 4294967295` lo scriveva come 2^32 e lo rileggeva 0. Corretto prima del commit: i limiti dell'outbox sono potenze di due con estremo superiore escluso (`value < 2^31`), esatte anche in float; il test headless usa valori esatti in float (`2147483520`, `4294967040`, `16777216`);
   - i parametri F32 non perdono precisione: sono già float;
   - la spec gira in doppia precisione, quindi questi casi li copre solo il test con il `VFS` vero.
3. **`attackhst.lua` righe 560, 583, 612, 631** chiamano `'1-2'` con array di comandi, parametri e opzioni (uno per unità): è la forma di `'2-2'`. Con il vecchio loader non funzionava (`GiveOrderToUnitArray` con una tabella come comando); ora danno un `Warn` e nessun ordine. Correzione proposta per il porting di STAI: `'1-2'` → `'2-2'` in quelle quattro righe.

**Dubbi e proposte**

- Gruppi oltre 25 ordini: `'2-1'` in `labsbst.lua:163` manda un'ondata di costruzione; le ondate fisse arrivano a 10, quelle calcolate (`engineerhst.engineerNeeded`) non hanno un limite nel codice. Un gruppo più grande di 25 parte da solo; uno oltre 4.000 ordini sarebbe rifiutato dal relay della bozza (`MAX_ORDERS_PER_MESSAGE`).
- Il tetto di 64 KB del pacchetto non è controllato: 25 ordini restano sotto i 26 KB anche con 255 parametri ciascuno, ma un gruppo grande con molti parametri potrebbe superarlo.
- Non implementati, perché non chiesti: l'accorpamento per unità della proposta (un ordine senza `shift` sostituisce quelli in coda per la stessa unità), le priorità della coda e i controlli locali (unità propria e viva).
- `ShardUnit:SyncOrder` usa il `game` globale, cioè l'AI dell'ultimo `Prepare()`, non necessariamente la proprietaria dell'unità. Proposta, non applicata: risalire alla coda con `Shard.AIsByTeamID[Spring.GetUnitTeam(id)].outbox` (o un `ShardUnit.team` letto alla creazione), che dà sempre l'AI proprietaria.
- Ho aggiunto `"spring_lua/outbox"` ai `runtime_includes` di `spring_lua/boot.lua`, perché la bozza del loader usa `ShardOutbox` come globale; il ramo `shard_null` non lo carica (lì `game:GiveOrder` è quello di `shard_null/game.lua`).

### T5a (agente locale, 23 novembre 2026) — verificato dal coordinatore

**Commit**

1. `31f7694763` «Notes: engine test tool for luaui/Tests/shard, synced and unsynced»: `.ai-notes/tools/engine_tests_gadget.lua` (114 righe), `.ai-notes/tools/run_engine_tests.sh` (69), una riga nel protocollo di questo file.
2. `609e15ad1b` «Shard: move the byte-faithful fake VFS into spec/support»: `spec/support/fake_vfs.lua` (nuovo, 174; restituisce `newVFS(env)`), `ordercodec_spec.lua` +1 −166 (`require("spec/support/fake_vfs")`).
3. `4f122f12b1` «Shard: ShardAILoader synced side, host registry and order relay»: `luarules/gadgets/ShardAILoader.lua` (nuovo, 294), `spec/luarules/gadgets/shard_ai_loader_spec.lua` (nuovo, 367).

**Strumento (punto 0)**

- `run_engine_tests.sh [file…]` copia il gadget in `luarules/gadgets/dbg_shard_engine_tests.lua` (se ci sono file indicati, li scrive nella copia al posto di `REQUESTED_FILES`), lancia `spring-headless` con `tools/headless_testing/startscript.txt`, toglie il gadget con `trap … EXIT INT TERM` e anche subito dopo la partita, stampa le righe `[SHARD-ENGINE-TESTS]` e chiude con `RESULT: ok` (uscita 0) o `RESULT: FAILED` (uscita 1). Se il gadget c'è già, si ferma senza toccarlo.
- Il gadget esegue ogni file (`skip`, `setup`, `test`, `cleanup` come il runner di BAR) in synced e in unsynced, scrive `ok`, `skipped` o `FAILED <file>: <errore>`, poi un controllo negativo (un test che chiama `error`) e la riga `SUMMARY <lato>: N ok, M failed, K skipped; negative control detected`. Restituisce `false`, quindi non resta caricato.
- Provato: senza argomenti `test_ordercodec.lua` passa nei due lati (`RESULT: ok`); con un file inesistente fra quelli indicati, `FAILED … file not found` nei due lati e `RESULT: FAILED`, uscita 1; dopo entrambe le esecuzioni il gadget non c'è più in `luarules/gadgets/`.
- Scostamento: per default lo script **non** usa `~/.spring` come cartella dati ma `${TMPDIR:-/tmp}/shard-engine-tests`, con link a `games`, `maps`, `packages`, `pool`, `rapid` di `~/.spring` e una copia di `tools/headless_testing/springsettings.cfg`. Altrimenti riscriverebbe `~/.spring/infolog.txt` mentre l'utente gioca. `WRITE_DIR=~/.spring` lo fa girare come in `CLAUDE.local.md`; `ENGINE_DIR` sceglie l'engine (default: il più recente in `~/.spring/engine`).

**`ShardAILoader.lua`**

- Dalla bozza: `GetInfo`, localizzazioni, rilevamento dei team con `ai/<NomeAI>/boot.lua`, `return false` senza AI Shard o con `Game.maxUnits > 65536`; lato synced con `IsActive`, `ChooseSuccessor`, `RegisterHosts`, `AddOrder`, `GiveOrders`, `Reject`, `Initialize`, `GameStart`, `PlayerRemoved`, `RecvLuaMsg`, `Shutdown` e gli stessi limiti (`MAX_ORDERS_PER_MESSAGE` 4000, `MAX_MESSAGES_PER_FRAME` 2, `MAX_FRAME_AGE` 900). Lato unsynced: `else` vuoto con un commento che rimanda a T5b.
- Controlli nello stesso ordine della bozza: magic (`false` se manca), dimensione dell'intestazione, versione, mittente, seq, frame di emissione, messaggi per frame di emissione, numero di ordini; poi ordini troncati e, per ogni cambio d'unità, `ValidUnitID` e team. Ogni rifiuto restituisce `true`.

**Scostamenti dalla bozza**

1. Lettura con `ordercodec.lua` (`IsOrderMessage`, `UnpackHeader`, `UnpackOrder`, `OrderCodec.VERSION`): spariti dal loader `ORDER_MAGIC`, `ORDER_VERSION`, `HEADER_SIZE`, gli offset e i `VFS.Unpack*` dell'intestazione. Restano solo i limiti del relay, che non sono del formato. Un'intestazione corta è `UnpackHeader` → `nil` → `Reject("size")`; un ordine troncato è `UnpackOrder` → `nil`, contato come prima (quell'ordine e i seguenti).
2. `params.n = nil` sulla tabella di `VFS.UnpackF32(msg, pos, n)`: l'engine aggiunge il campo `n` (anche il `VFS` finto, come l'engine), e la bozza stessa dice che l'engine legge le tabelle degli ordini con `next()`; tolto, nella tabella restano solo i valori. Senza questa riga due casi della spec falliscono.
3. `spGetPlayerList(-1, true) or {}` al posto di `spGetPlayerList(true)`: la firma documentata è `(teamID, active)`. L'uso con `true` come primo argomento c'è anche in `game_replace_afk_players.lua`, quindi l'engine lo accetta; ho scritto la forma documentata. `ChooseSuccessor` filtra comunque gli attivi da sé.
4. Il lungo commento «DRAFT …» in testa è diventato tre righe che descrivono il file com'è.
5. Annotazioni per EmmyLua (`---@type` su `lastSeq`, `lastFrame`, `cmdArray`, `cmdPool`, `host`; due cast), nessun cambio di logica.

**Test busted** (`shard_ai_loader_spec.lua`, 14 casi; engine finto con team 0 e 1 di STAI nell'ally team 0, team 2 di STAI nell'ally team 1, team 3 umano; host del lobby: giocatore 0 per i team 0 e 1, giocatore 1 per il team 2)

- relay: ordini dell'host con unità, comando, parametri e opzioni giusti; ordini consecutivi della stessa unità in una `GiveOrderArrayToUnit`, con l'array vuoto dopo la chiamata (`next(array) == nil`), e un ordine singolo con `GiveOrderToUnit`; STOP senza parametri in fondo; mittente che non è l'host, host di un altro ally team, team umano; unità di un altro team e unità non valida scartate da sole, con `SendToUnsynced("shard_relay_rejected", 0, 3)`; seq uguale e minore; frame nel futuro e più vecchio di 900, con il limite esatto (900) accettato; terzo messaggio con lo stesso frame di emissione rifiutato, e uno con un frame nuovo nello stesso frame di gioco accettato; versione sbagliata, intestazione di 15 byte, 4001 ordini; ordine troncato (passa quello prima, 2 rifiutati riportati); messaggio senza magic → `false`. I motivi dei rifiuti si leggono dalle righe di `Shutdown`.
- host: all'avvio `aiHostPlayer` pubblico = host del lobby per ogni ally team, nessun `shard_host`; con `PlayerRemoved` dell'host passa al giocatore attivo più basso dello stesso ally team, con `SendToUnsynced("shard_host", …)` per ogni team, il vecchio host viene rifiutato e il nuovo passa con seq 1; senza giocatori dell'ally team passa al giocatore attivo più basso di un altro ally team, e senza giocatori attivi allo spettatore più basso.
- avvio: senza AI Shard il file restituisce `false`.
- Suite completa: `2595 successes / 0 failures / 0 errors / 1 pending` (T4: 2581).

**Prova delle mutazioni** (un controllo tolto alla volta, spec del loader):

| Mutazione | Esito |
| --- | --- |
| mittente, seq, frame nel futuro, frame troppo vecchio, limite per frame di emissione, team dell'unità, numero di ordini, versione, intestazione corta, svuotamento dell'array, campo `n`, `return true` dei rifiuti, `shard_relay_rejected`, `shard_host`, rango del successore, ID più basso | 1 o 2 casi falliscono |
| seq che riparte con il nuovo host | 1 caso in errore |
| `ValidUnitID` tolto (resta il controllo del team) | **nessun caso fallisce** |

L'ultima è una mutazione equivalente: per un'unità che non esiste `GetUnitTeam` restituisce `nil`, nell'engine come nel finto, quindi il controllo del team la scarta comunque. Per farla fallire servirebbe un finto in cui un'unità non valida ha un team, cosa che l'engine non fa; non l'ho aggiunto.

**Controlli**

- StyLua pulito sui file toccati.
- EmmyLua: 0 warning e 0 errori nei file nuovi e in `fake_vfs.lua` (per la spec e per `fake_vfs.lua` ho aggiunto le categorie alla riga `---@diagnostic disable`, come nelle altre spec). Totale invariato: 22 errori. Nota: l'analisi include anche `.ai-notes/drafts/ShardAILoader.lua` (2 errori, 21 warning: `ShardScheduler` e `ShardPerception` non definiti), che non va in una PR.
- Headless con lo strumento: `RESULT: ok` (`test_ordercodec.lua` ok in synced e unsynced, controllo negativo visto); `[AI Loader] ShardLua bot Deactivated!` due volte (synced e unsynced), nessun errore che citi il loader; righe d'errore identiche a T4.

**Dubbi**

- Il commento del lato unsynced rimanda a «T5b», come chiesto; `.github/agents.md` vieta nei commenti i riferimenti ai compiti, quindi va riscritto entro T5b, comunque prima di una PR.
- Dalla bozza, non cambiato: un messaggio rifiutato per numero di ordini consuma lo stesso il posto nel limite per frame di emissione (il contatore sale prima del controllo `count`); e il contatore riparte a ogni cambio di frame di emissione, quindi frame che si alternano (999, 1000, 999…) non incontrano mai il limite. Solo l'host può farlo, e la seq deve comunque crescere; da decidere se basta.
- Il lato synced non verifica che il messaggio arrivi con un frame di emissione non più vecchio di quello del messaggio precedente: un host potrebbe mandare frame decrescenti entro la finestra di 900. Anche questo dalla bozza.

### T5b (agente locale, 23 novembre 2026) — verificato dal coordinatore

**Commit**

1. `ab1c26f58b` «Shard relay: emission frames never go back, size check before the frame limit»: `ShardAILoader.lua` +10 −4, `shard_ai_loader_spec.lua` +22 (due casi).
2. `cd1c46fdd9` «Shard: ShardAILoader unsynced side, the AIs run again on their host»: `ShardAILoader.lua` +689 −1, `spring_lua/unit.lua` +7 −1, `spec/luarules/gadgets/shard_ai_loader_unsynced_spec.lua` (nuovo, 492), tipo di AI finto in `spec/fixtures/shard_ai/` (`boot.lua` 5, `ai.lua` 9, `modules.lua` 3, `specmodules.lua` 45, `behaviourfactory.lua` 1).
3. `3ef3a56aeb` «STAI and Shard back in luaai.lua; STAI squads order with '2-2'»: `luaai.lua` +8 (STAI e Shard fra ScavengersAI e RaptorsAI, come a `3ad8f3fb^`, stessi testi), `STAI/attackhst.lua` +4 −4.

**Punto 1, relay**: dopo il controllo della finestra, `frame < lastFrame[teamID]` → `Reject("frame")`; poi `count`; poi il contatore per frame. Casi nuovi: frame che scende (999 dopo 1000) rifiutato e il 1000 successivo accettato; un messaggio da 4001 ordini fra due messaggi validi con lo stesso frame non consuma il posto (il terzo passa). Mutazioni: senza il controllo del frame che scende fallisce 1 caso; con `count` di nuovo dopo il contatore, 1 caso in errore.

**Punto 2, lato unsynced** (cosa fa, nell'ordine del file)

- `LoadRuntime` come la bozza senza `ShardScheduler` e senza `Shard.perceptions`; il runtime si carica solo in `AddAI`, cioè solo se il giocatore locale è `aiHostPlayer` di un team AI (`Initialize`) o lo diventa (`shard_host`).
- `gadget:HashGameID(gameID)`: `hash = (hash * 31 + byte) % 65521` (primo più grande sotto 2^16; il passaggio massimo è 65520 · 31 + 255 = 2.031.375 < 2^24); `TeamSeed`: `(hash * 31 + teamID + 1) % 65521`. È un metodo del gadget per poterlo provare nella spec.
- `Call(target, name, …)`: `target:Prepare()` e `target[name](…)` dentro `xpcall` con `debug.traceback`; gli argomenti passano per upvalue salvati e ripristinati (rientrante, nessuna closure per chiamata). `ReportError` scrive `[AI Loader] error in <AI> team|ally team|global <id>, <call-in>: <traceback>` una volta per coppia oggetto + call-in ogni 900 frame (tabella a chiavi deboli). L'avvio usa `Call(target, "Prepare")`, quindi anche un errore in `Init` è contenuto e scritto come `Prepare`.
- `LoadAIType`, `GetAlly`, `SetupAI`, `AddAI`, `StartObject`, `StartAIs`, `Ready`, `CatchUp`, `RelayRejected`, `Initialize`, `GameStart`, `FeatureDestroyed`, `GameID`, `Shutdown` come la bozza, tolte percezione e registro.
- `HostChanged`: se il giocatore locale diventa host, `AddAI` e `CatchUp(StartAIs())` (solo gli oggetti nuovi sentono le unità esistenti); se smette di esserlo, `StopAI`: `outbox:Reset()`, l'AI esce da `Shard.AIsByTeamID`, `Shard.AIs` (indici rinumerati), `ally.AIs`, `global.AIs`, e `hosting` torna `false` se non resta nessuna AI.
- `GameOver` → `GameEnd()` con `Call` su team, ally, global (ordine della bozza).
- `UnitDestroyed` → dopo `UnitDead`, `Shard:unshardify_unit(unitId)`.

**Punto 3**: `ShardUnit:SyncOrder` usa `Shard.AIsByTeamID[Spring.GetUnitTeam(id)]` e passa per `owner.game:GiveOrder(…, "1-1")`; se l'unità non è di un'AI ospitata qui: `Spring.Echo("Shard Warning: unit <id> is not of an AI hosted here, order dropped")` e `false`. `ShardUnit` non ha un metodo `Warn` (il vecchio `self:Warn` di `SyncOrder` sarebbe andato in errore), quindi `Spring.Echo`.

**Punto 4**: le quattro righe ora usano `"2-2"`. Le righe 612 e 631 stanno dentro un `--[[ … ]]` (righe 588–634, una seconda `AttackHST:SquadAttack` commentata): cambiate lo stesso, come chiesto, ma non girano.

**Parti provvisorie, esattamente dove sono** (tutte in `ShardAILoader.lua`, lato unsynced)

| Parte | Dove | Come funziona oggi |
| --- | --- | --- |
| Update | `gadget:GameFrame` → `UpdateObject` | a ogni frame `Call(obj, "Update")` su global, poi ally, poi team; poi `outbox:Flush(n, Spring.SendLuaRulesMsg)` di ogni AI di team |
| Consegna eventi | `Deliver`, `DeliverToShared`, `DeliverToAIs`, `DeliverToAll`, `DeliverSight` e i call-in `Unit*` | vedi tabella sotto; il blocco ha il commento «Provisional, as the old loader did» |
| Tabelle di unità | `AddToUnitTables`, `RemoveFromUnitTables`, i cinque campi creati in `SetupAI` | onniscienti; lette da `game:GetUnits()`, `GetFriendlies()`, `GetEnemies()` in `spring_lua/game.lua` |
| Errori | `ReportError`, `Call` | per oggetto + call-in, nessuna quarantena per modulo |
| Oggetti senza moduli | `HasModules` | un `ShardAlly`/`ShardGlobal` senza moduli del suo ambito non riceve né `Update` né eventi |

| Call-in | Chi lo riceve | Tabelle |
| --- | --- | --- |
| `UnitCreated` | global e ally tutti; fra le AI di team **solo la proprietaria** | aggiunge |
| `UnitFinished` → `UnitBuilt` | tutti | — |
| `UnitDestroyed` → `UnitDead` | tutti, poi `unshardify_unit` | toglie |
| `UnitDamaged` | tutti (`unit`, `attacker`, oggetto danno) | — |
| `UnitIdle` | tutti | — |
| `UnitTaken` → `UnitDead` | tutti | toglie |
| `UnitGiven` → `UnitCreated` | tutti | aggiunge col nuovo team |
| `UnitEntered/LeftLos/Radar` | gli ally di quell'`allyTeam` e tutte le AI di team | — |

**Scostamenti dal compito, dalla bozza e dal vecchio loader**

1. **`UnitCreated` solo all'AI proprietaria** (il compito dice «a tutti gli oggetti»): il vecchio loader lo dava solo alla proprietaria, e i moduli di STAI lo trattano come un'unità propria: `BuildingsHST:UnitCreated` blocca il terreno di ogni struttura non pianificata di cui sente parlare (`DontBuildRectangle`). Darlo a tutte le AI cambierebbe il comportamento di STAI in T5c. Global e ally lo ricevono tutti (oggi STAI non ha moduli lì). `UnitGiven` invece va a tutti, come nel vecchio loader.
2. **Oggetti senza moduli saltati** (`HasModules`): con STAI tutti i moduli sono `"team"`, quindi `ShardGlobal` e `ShardAlly` hanno `modules` vuoto, e `ShardAI:UnitCreated` scriverebbe «No modules found in AI» a ogni unità (dubbio di T3).
3. **`Wants`, `AllyTeamWants`, `Sees`, `DeliverToObservers` tolte**, non lasciate inutilizzate: la consegna mirata le riscriverà comunque sopra gli handler per modulo, e codice morto in un gadget non passa le regole di BAR (`CONTRIBUTING.md`: no dead code). Restano nella bozza.
4. **Gaia**: il vecchio loader confrontava l'ally team dell'unità con l'ID del **team** Gaia (`unitAllyTeam == spGetGaiaTeamID`), vero solo quando i due numeri coincidono; ora `teamID == gaiaTeamID`. In una 1v1 i numeri coincidono (stesso risultato di prima); in una 2v2 le unità Gaia (le critter di BAR) prima erano nemiche, ora neutrali.
5. **Tabelle in `UnitTaken`/`UnitGiven`**: il vecchio loader non le aggiornava (le aggiornava solo `UnitCreated`/`UnitDestroyed`); il compito lo chiede: `UnitTaken` toglie l'unità, `UnitGiven` la classifica col nuovo team.
6. **`Shard:RegisterUnit`/`UnregisterUnit` della bozza tolti**: `spring_lua/shard.lua` non li ha; con le tabelle provvisorie non servono.
7. **LOS e radar**: niente `shardify_unit` (il vecchio loader creava l'oggetto e poi passava solo gli ID).
8. **`StopAI`** non esiste nella bozza: la bozza ignorava la perdita dell'host. Gli oggetti ally e global restano anche se restano senza AI.

**Test** (`shard_ai_loader_unsynced_spec.lua`, 14 casi): il runtime vero (`boot.lua`, classi, `game.lua`, `outbox.lua`, codec) sopra un engine finto; l'AI finta `SpecAI` ha un modulo per ambito che scrive ogni chiamata in `SpecLog`, con ganci `SpecHooks` per dare ordini o andare in errore.

- client non host: `Shard` resta `nil`, nessun log, nessun messaggio; client host solo dei team 0 e 1: niente oggetti per il team 2 né per l'ally team 1;
- avvio: 1 global, 1 ally per ally team, 3 team; `Init` nell'ordine global, ally, ally, team ×3; moduli condivisi raggiungibili dai team; `startPos`;
- `UnitFinished` arriva una volta a ognuno dei 6 oggetti; `UnitCreated` a global, ai due ally e alla sola proprietaria; `UnitEnteredLos` all'ally che vede, non all'altro, e alle 3 AI;
- tabelle dopo `UnitCreated` (propria, alleata, nemica, Gaia neutrale), `UnitTaken` + `UnitGiven`, `UnitDestroyed`; `unitsByID` senza l'unità morta;
- un ordine in `Update` esce in `SendLuaRulesMsg` nello stesso `GameFrame` con team, frame e unità giusti; `ShardUnit:Move` su un'unità del team 2 finisce nel messaggio del team 2 anche col `game` globale del team 0; un'unità di un umano: avviso e nessun ordine;
- errore in `Update` del team 1: scritto una volta in due frame, gli altri oggetti girano, il team 1 viene richiamato; 900 frame dopo è scritto di nuovo;
- cambio di host verso questo client (solo i nuovi `ShardAlly` e team sentono le unità esistenti) e via da questo client (AI fuori dalle liste, outbox vuota, niente più `Update` né eventi);
- `GameOver` → `GameEnd` una volta a ogni oggetto;
- seme: stesso `GameID` → stesso valore, ogni passaggio di un riferimento calcolato nel test sotto 2^24, semi diversi per team.

Suite completa: `2611 successes / 0 failures / 0 errors / 1 pending` (T5a: 2595).

**Mutazioni del lato unsynced** (una alla volta, spec unsynced): senza `xpcall` (1 errore); errore scritto a ogni frame; senza filtro del catch-up; `UnitCreated` a tutte le AI; vista a tutti gli ally; senza `Reset()` dell'outbox; AI fermata lasciata in `Shard.AIs`; senza `unshardify_unit`; team avviati prima dei condivisi; modulo del seme `2147483647`; `UnitTaken` senza togliere dalle tabelle; Gaia come nemico; senza `Flush` (2 casi); senza il controllo dell'host in `Initialize` (3 casi); `GameOver` senza i team; `SyncOrder` con il `game` globale. **Tutte e 16 fanno fallire almeno un caso.**

**Controlli**

- StyLua pulito sui file toccati.
- EmmyLua: 0 warning e 0 errori in `ShardAILoader.lua`, nella spec e nelle fixture; `unit.lua` invariato (2 warning). Totale del repository 22 errori, come prima. Annotazioni aggiunte: cast su `gameHash`, `unitDefID`, `teamID`; `---@type any` sulle variabili della chiamata in corso; `disable-next-line` su `ShardGlobal()`, `ShardAlly()`, `ShardOutbox()` (le classi di `class()` non sono chiamabili per l'analizzatore), su `self:UnitCreated`/`UnitFinished` in `CatchUp`, sul controllo di `traceback` e sulle due globali dell'ambiente del gadget (`ShardSpringLua`, `Shard`).
- Strumento: `RESULT: ok` (`test_ordercodec.lua` ok nei due lati, controllo negativo visto); `[AI Loader] ShardLua bot Deactivated!` in synced e unsynced (nessuna AI Shard nella partita); righe d'errore identiche a T4. Il lato unsynced con un'AI vera non è ancora girato nell'engine: è T5c.

**Dubbi**

- `ShardAI:Init` mette `loaded = true` prima di caricare i moduli: se `Init` va in errore a metà, l'oggetto resta caricato con una parte dei moduli e non riprova. L'errore è scritto (come `Prepare`).
- Un `ShardGlobal` che esisteva già non risente le unità del nuovo ally team quando un team arriva per cambio di host (nota della bozza, invariata).
- Gli eventi di vista vanno a tutte le AI di team per ogni ally team, come nel vecchio loader: con molte AI e molte unità è il costo maggiore; la consegna mirata lo toglierà.
- `debug.traceback` nel LuaRules unsynced: usato se c'è, altrimenti il solo messaggio. Da confermare in T5c leggendo una riga d'errore vera.
- Il seme ha solo 65.521 valori possibili: basta per la casualità di un'AI; se serve di più, due hash con moduli diversi.

### T5c (agente locale, 23-24 novembre 2026) — verificato dal coordinatore

**Commit**

1. `4519d047b7` «Shard runtime: no tail call to VFS.Include, the runtime files ran in the global environment»: `spring_lua/boot.lua` +7 −2, `luaui/Tests/shard/test_runtime_environment.lua` (nuovo, 28).
2. `7234ffcd3d` «Shard runtime: metal spots from the game rules params of api_resource_spot_finder»: `spring_lua/map.lua` +27 −5, `spec/luarules/gadgets/ai/shard_runtime/spring_lua/map_spec.lua` (nuovo, 52); `b25ea794cd` +2 −2 (cast per EmmyLua).
3. `84a583fb51` «Shard loader: write the random seed of each AI team»: `ShardAILoader.lua` +3 −1.
4. `4397010419` «Notes: headless games with AI teams, control gadget and three startscripts»: `.ai-notes/tools/engine_game_gadget.lua`, `run_engine_game.sh`, `startscripts/{a_stai_vs_simpleai,b_2stai_vs_2simpleai,c_stai_vs_stai}.txt`.

**Strumento** (`run_engine_game.sh <startscript> <minuti>`): cartella dati in `${TMPDIR:-/tmp}/shard-engine-game` con link a `~/.spring`; copia il gadget di controllo in `luarules/gadgets/dbg_shard_engine_game.lua` e lo toglie sempre (`trap`, e l'engine viene ucciso se lo script è interrotto); sostituisce `@QUIT_FRAME@` (fine + 30 frame) nello startscript; lancia l'engine con `stdbuf -oL` e stampa righe `[SHARD-GAME]`, `[AI Loader]`, `Shard relay`, errori. Il gadget (synced) scrive ogni minuto per ogni team unità, fabbriche, mex, metallo, energia, `aiHostPlayer`, e le righe `SUMMARY`; la sua parte unsynced manda `luarules setTestReadyPlayers` finché la partita non parte.

Tre cose scoperte per far partire una partita headless con AI:
- il giocatore deve essere **spettatore** e qualcuno deve dichiararlo pronto (`setTestReadyPlayers` di `dbg_test_env_helper.lua`, come fa il test runner); con il giocatore nello stesso team di STAI la partita resta al frame -1 e la memoria di LuaUI sale (881 MB in 100 s); anche `startscript_barb_smoke.txt` di BAR resta al frame -1 su questa macchina;
- `setmaxspeed 100`/`setminspeed 100` nei `debugcommands`: 15 minuti di gioco in 21–28 s;
- l'infolog e lo stdout rediretto sono scritti a blocchi: se l'engine viene ucciso, le ultime righe si perdono e sembra fermo prima di quanto sia (`stdbuf -oL` per lo stdout).

**Mappa**: Comet Catcher Remake 1.8 (`comet_catcher_remake_1.8.sd7`), `StartPosType=0`, 15 minuti (frame 27000), velocità 100x.

**Correzioni**

1. **Runtime in `_G`** (nostra, T2): `shard_include` del runtime in `spring_lua/boot.lua` faceva `return VFS.Include(runtime_file)`. In una tail call il chiamante sparisce e `VFS.Include` senza ambiente ripiega sull'ambiente globale: tutti i file del runtime (`class`, `ShardAI`, `ShardOutbox`, `game.lua`, `map.lua`…) finivano nel `_G` del LuaRules, mentre il loader e gli ambienti dei tipi di AI li cercano nella tabella `gadget`. Effetto in partita: `STAI/ai.lua:1: attempt to call global 'class' (a nil value)` in `Initialize`, che faceva cadere tutto il LuaRules unsynced (l'errore di `Initialize` non è contenuto da `Call`). Correzione: `local result = VFS.Include(...) return result`, anche nel ramo senza ambiente di `shard_generate_include_func`. Test con lo strumento `test_runtime_environment.lua`: carica `boot.lua` e `api.lua` in un ambiente nuovo e controlla che `class`, `ShardAI`, `ShardOutbox`, `ShardUnit` e le funzioni di `game.lua`/`map.lua` stiano lì; prima: `FAILED … class: expected function, got nil` in synced e unsynced; dopo: `ok` in entrambi. La spec busted non poteva vederlo: il `VFS` finto non riproduce la regola dell'engine sulle tail call.
2. **Metal spot vuoti** (nostra, T1): `map.metalSpots = {}` lasciato in T1 faceva `LabsHST:factoriesRating` dividere 0 per 0 (`topRatingSpots`) → `labshst.lua:96: table index is NaN` in `Init`; i moduli dopo `LabsHST` non facevano `Init`, e a catena `loshst.lua:182 ownMobile nil`, `unithst.lua:117 units nil`, `unithst.lua:22` in ogni `Update` (visto nella partita in locale dell'utente). Correzione: `map:GetMetalSpots()`, `SpotCount()`, `GetSpot()` leggono `mex_count`, `mex_x<i>`, `mex_y<i>`, `mex_z<i>` di `api_resource_spot_finder` alla prima richiesta (non al caricamento di `map.lua`, che avviene prima che siano sicuramente impostati) e li tengono quando `mex_count` esiste; `mex_count = -1` (mappa di metallo) → nessuno spot. Spec busted, 3 casi: i primi 2 falliscono sul codice di prima, il terzo (mappa di metallo) passa con entrambi e fissa il comportamento.
3. **Seme casuale**: una riga `[AI Loader] AI team <id> random seed <seme>` in `TeamSeed`, lasciata perché serve a riprodurre una partita.

**Partita A — STAI (team 0) contro SimpleAI (team 1)**

| Minuto | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| STAI unità | 6 | 13 | 17 | 25 | 34 | 35 | 47 | 60 | 69 | 84 | 93 | 106 | 125 | 152 | 175 |
| STAI mex | 2 | 3 | 3 | 5 | 6 | 7 | 11 | 13 | 15 | 18 | 19 | 22 | 25 | 30 | 32 |
| SimpleAI unità | 5 | 13 | 20 | 24 | 30 | 38 | 43 | 45 | 50 | 60 | 58 | 56 | 58 | 63 | 60 |

STAI: 1 fabbrica fino al minuto 11, 2 dal 12. Relay: `3741 messages, 14309 orders given, 24 orders rejected`, nessun messaggio rifiutato. Nessuna riga `[AI Loader] error`. Ripetuta 5 volte: in 4 STAI cresce come sopra; in una resta senza metallo dal minuto 3, si ferma a ~38 unità e viene distrutta da SimpleAI al minuto 11 (nessun errore nel log: comportamento di gioco).

**Partita B — STAI (team 0, 2) contro SimpleAI (team 1, 3)**: semi 7325 e 7327.

| Minuto | 1 | 3 | 5 | 7 | 9 | 11 | 13 | 15 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| STAI team 0 unità / mex | 6 / 2 | 15 / 3 | 32 / 6 | 48 / 11 | 61 / 13 | 87 / 16 | 101 / 15 | 134 / 17 |
| STAI team 2 unità / mex | 6 / 2 | 18 / 3 | 32 / 5 | 45 / 9 | 60 / 10 | 78 / 14 | 115 / 20 | 165 / 24 |
| SimpleAI team 1 / 3 unità | 5 / 5 | 19 / 16 | 30 / 26 | 36 / 40 | 41 / 47 | 54 / 57 | 69 / 52 | 63 / 54 |

Relay: `4543 messages, 20802 orders given, 12 orders rejected`. Nessun errore. Un solo `ShardAlly` e un solo `ShardGlobal` per i due STAI: non c'è una riga di log che lo mostri; lo garantiscono `GetAlly`/`LoadAIType` e la spec unsynced («one global per AI type, one ally per ally team and type»).

**Partita C — STAI contro STAI**: semi 44929 e 44930.

| Minuto | 1 | 3 | 5 | 7 | 9 | 11 | 13 | 15 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| team 0 unità / mex | 6 / 2 | 12 / 3 | 31 / 6 | 41 / 7 | 69 / 11 | 103 / 16 | 116 / 19 | 146 / 23 |
| team 1 unità / mex | 6 / 2 | 17 / 3 | 35 / 5 | 55 / 7 | 82 / 11 | 111 / 17 | 143 / 24 | 153 / 24 |

Relay: `3886 messages, 23906 orders given, 14 orders rejected`. Nessun errore.

**Ordini rifiutati** (12–27 per partita, circa 0,1%): con una sonda temporanea nel relay (non committata) tutti risultano `valid false`, cioè unità morte fra l'invio e l'arrivo dell'ordine, con un ritardo di 28–30 frame fra emissione e arrivo. Il ritardo è gonfiato dalla velocità 100x (latenza in tempo reale del server locale contata in frame); a velocità normale la finestra è di pochi frame. Nessun messaggio rifiutato in nessuna partita. Nota per chi scrive sonde: per un'unità che non esiste `Spring.GetUnitTeam` non restituisce nessun valore, e `tostring(Spring.GetUnitTeam(id))` va in errore; la prima versione della sonda faceva fallire `RecvLuaMsg` e nascondeva i rifiuti.

**`debug.traceback`**: esiste nel LuaRules unsynced; confermato dalle righe d'errore vere della partita dell'utente (traceback completi), senza bisogno di un errore voluto.

**Confronto con il vecchio STAI**: 145–175 unità, 2 fabbriche e 20–30 mex a 15 minuti su Comet Catcher, sempre sopra SimpleAI: mi sembra normale per STAI. Si vede spesso energia a 0 nei primi minuti (stallo di energia) e metallo a 0 a tratti; non so dire se il vecchio STAI facesse lo stesso.

**Errori vecchi di STAI**: nessuno nelle tre partite dopo le due correzioni.

**Dubbi**

- Un errore in `gadget:Initialize` del loader (per esempio in `LoadAIType` o in `boot.lua` di un tipo di AI) fa ancora cadere tutto il LuaRules unsynced: `AddAI` non passa da `Call`. È il motivo per cui il primo difetto bloccava la partita invece di scrivere un errore. Proposta: proteggere `AddAI` con `xpcall`, scrivere l'errore e lasciare l'AI non caricata.
- Il blocco con il giocatore nello stesso team di STAI (frame -1, memoria LuaUI in crescita) non l'ho indagato: in una partita normale il giocatore non sta nel team di un bot, ma da capire.
- La partita A persa da STAI per mancanza di metallo: un caso su cinque.

**Prova dell'utente in SkyLobby**

1. In SkyLobby crea una partita (singleplayer o stanza locale) con il gioco «Beyond All Reason $VERSION», cioè la copia di sviluppo `~/.spring/games/BAR.sdd`; mappa: Comet Catcher Remake 1.8 (o un'altra piccola).
2. Aggiungi un bot STAI in un **team diverso dal tuo** (con «Add bot» / «Aggiungi bot», scegliendo STAI). Avversario consigliato: un bot SimpleAI nell'altro ally team, con te spettatore; oppure STAI contro di te.
3. Avvia e lascia giocare 10–15 minuti: il commander di STAI deve costruire subito mex e una fabbrica, poi unità.
4. Chiudi il gioco (l'infolog viene scritto per intero solo alla chiusura) e cerca in `~/.spring/infolog.txt`:
   - `[AI Loader] AI team <n> hosted by player <tu>` e `[AI Loader] AI team <n> random seed …`;
   - righe `<team>, STAI, Info: , adding … module` (tutti i moduli caricati);
   - **nessuna** riga `[AI Loader] error in …`;
   - alla fine `Shard relay:, <messaggi>, messages,, <ordini>, orders given,, <rifiutati>, orders rejected` con messaggi e ordini > 0 e rifiutati pochi.

### T6 (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Commit**

1. `5faa0dad2a` «Shard loader: an AI that fails to load or initialise is dropped, LuaRules goes on»: `ShardAILoader.lua` +107 −18, spec unsynced +99 −7, `spec/fixtures/shard_ai_broken/boot.lua` (nuovo, 6), `luaui/Tests/shard/test_contained_load_error.lua` (nuovo, 20).
2. `19311ddb75` «Shard loader: a dead unit's ShardUnit stays 900 frames before it leaves the cache»: `ShardAILoader.lua` +53 −3, spec unsynced +73 −4, `spec/fixtures/shard_ai/specmodules.lua` +4 −1 (`SpecQuiet`).
3. `45ec9599a3` «Shard loader: ShardMemStats writes the Lua memory allocated per frame once a minute»: `ShardAILoader.lua` +35, spec unsynced +93.
4. `45d5cf2bb1` (strumento): `SHARD_MEM_STATS=1` in `run_engine_game.sh` scrive `ShardMemStats = 1` nel `springsettings.cfg` della cartella dati temporanea (mai in `~/.spring`).
5. `5893143262`: annotazioni per EmmyLua (`newAllies`, contatori della memoria).

**Punto 1 — caricamento protetto**

- `AddAI` esegue `LoadRuntime` e `SetupAI` (quindi `LoadAIType`, `boot.lua` e i file inclusi, `NewAPI`, `GetAlly`, `ShardOutbox`…) dentro `xpcall` con traceback. Se fallisce: `[AI Loader] error loading <AI> for team <id>: <traceback>`, l'AI non entra in `Shard.AIs`/`AIsByTeamID`, e i `ShardAlly` creati durante quel tentativo e rimasti senza AI vengono tolti (`newAllies`, `RemoveNewAllies`). `Shard.types[nome]` e `Shard.globals` si riempiono solo alla fine di `LoadAIType`, quindi un tipo fallito non lascia oggetti.
- Un tipo fallito è ricordato in `failedTypes`: gli altri team di quel tipo scrivono la loro riga con lo stesso errore, senza rieseguire `boot.lua`. Lo stesso per il runtime (`runtimeFailure`). Vale in `Initialize` e nel cambio di host (`HostChanged` → `AddAI`).
- Anche `Init` (primo `Prepare()` in `StartAIs`) fa cadere l'AI: `Call` ora restituisce l'esito; un oggetto il cui `Init` fallisce va in una lista e, alla fine della sua fase (global, ally, team), `DropFailed` lo toglie: un team con `StopAI(id, "failed to initialise")`; un ally o un global con tutte le sue AI (`"lost its ally object, which failed to initialise"`), poi l'ally esce da `alliesByAllyID`, il global da `Shard.globals` e il suo tipo va in `failedTypes`. Motivo: con `Init` interrotto a metà, l'AI sbaglia a ogni chiamata (è quello che si è visto con `LabsHST` in T5c). `StopAI` prende il motivo come argomento.
- Test busted (5 casi nuovi): tipo `BrokenAI` (il cui `boot.lua` va in errore) per due team → nessuna loro AI, nessun ally per l'ally team 1, una riga per team, `boot.lua` eseguito una volta, la terza AI gira; modulo di team in errore in `Init` → solo quel team cade, gli altri fanno `Update`; modulo d'ally in errore in `Init` → cade l'ally e la sua AI; `SetupAI` che fallisce dopo `GetAlly` (con `AreTeamsAllied` finto in errore) → l'ally nuovo viene tolto; cambio di host verso un team `BrokenAI` → riga d'errore e nessuna AI. Contro il loader di prima: 2 fallimenti e 2 errori.
- Mutazioni: senza `xpcall` in `AddAI` 2 errori; senza memoria dei tipi falliti 1 fallimento; senza rimozione degli ally vuoti 1 fallimento; `Init` fallito tenuto 2 fallimenti; oggetto condiviso fallito che tiene le AI 1 fallimento.
- Strumento: `test_contained_load_error.lua` include `spec/fixtures/shard_ai_broken/boot.lua` dentro `xpcall` con `debug.traceback`, controlla che l'errore arrivi con `broken boot` e che dopo il LuaRules includa ancora file: `ok` in synced e unsynced. Limite: non passa dal loader (la partita di test non ha team AI); il percorso del loader è coperto dalle spec.

**Punto 2 — unità morte**

- `UnitDestroyed`: dopo `UnitDead` il `ShardUnit` resta in `Shard.unitsByID`, segnato `destroyed = true`, e va in un anello di tre array paralleli (ID, oggetto, frame di scadenza = frame + 900). L'anello raddoppia solo quando è pieno (prima volta 64 posti); `ExpireDeadUnits(n)` in `GameFrame` toglie dalla testa le voci scadute, e solo se in cache c'è ancora lo stesso oggetto.
- `UnitCreated` di un ID il cui oggetto in cache è `destroyed` lo sostituisce con uno nuovo; la scadenza vecchia trova un oggetto diverso e non tocca il nuovo.
- Test busted (3 casi nuovi): `GetUnitByID(id):Name()` nello stesso frame della morte e 899 frame dopo → nome giusto, dopo 901 frame l'ID non è più in cache (sul loader di prima: errore, l'errore della partita dell'utente riprodotto); ID riusato prima della scadenza → oggetto nuovo col suo nome, ancora in cache dopo la scadenza vecchia; 300 unità morte in coda, 1450 `GameFrame` con le scadenze in mezzo, GC ferma: `collectgarbage("count")` identico prima e dopo (nessuna allocazione; per misurarlo i moduli finti tacciono con `SpecQuiet`). Il caso esistente sulle tabelle di unità ora si aspetta l'unità morta ancora in `unitsByID`. Mutazioni: sostituzione dell'ID riusato tolta, scadenza che toglie anche l'oggetto nuovo, anello ricostruito a ogni frame → 1 fallimento ciascuna.
- `shardify_unit` di un ID che non esiste e non è in cache (invariato): crea un `ShardUnit` con `UnitDefID` nil e `type.def` nil, lo mette in cache **per sempre** (nessun `UnitDestroyed` lo toglierà) e ogni metodo che legge la definizione va in errore (`Name`, `CanMove`…). Proposta: in `shardify_unit`, se l'ID non è in cache e `Spring.ValidUnitID(id)` è falso, restituire `nil` senza mettere niente in cache; il chiamante di STAI che fa `game:GetUnitByID(id):Name()` andrebbe comunque in errore (indice di `nil`), ma senza oggetti fantasma. Da decidere insieme alla correzione di STAI.

**Punto 3 — memoria per frame**

- Commento in testa al lato unsynced con l'opzione. `memoryStats` si legge da `Spring.GetConfigInt("ShardMemStats", 0)` al caricamento e di nuovo ogni 1800 frame (così `/set ShardMemStats 1` vale dal minuto dopo). Spenta: un solo `local memoryBefore = memoryStats and …` per frame. Accesa: `collectgarbage("count")` dopo `Ready()` e alla fine di `GameFrame`; somma, massimo e frame in tre numeri; ogni 1800 frame (non al frame 0) la riga `[AI Loader] memory per frame: avg … KB max … KB over N frames, heap … MB` e i contatori ripartono. Nessuna tabella.
- `Shard memory record:` di `Shutdown` resta, con un commento: è l'unico dato di memoria (picco di `gcinfo()` ogni 300 frame) quando l'opzione è spenta.
- Test busted (3 casi): media, massimo, numero di frame e heap esatti su due minuti, con un heap finto e un modulo che alloca 6 o 2 KB a frame alterni e poi 10; spenta → nessuna riga e nessuna chiamata a `collectgarbage("count")`; accesa a metà del primo minuto → una sola riga, nel secondo. Mutazioni: misura sempre accesa (2 fallimenti), contatori non azzerati, configurazione mai riletta, massimo non tenuto (1 ciascuna); senza il salto del frame 0, 1 fallimento.

**Partita A di T5c, 15 minuti, `SHARD_MEM_STATS=1`** (Comet Catcher Remake 1.8, seme 54414): nessuna riga `[AI Loader] error`; relay `2964 messages, 7725 orders given, 3 orders rejected`; STAI 146 unità, 2 fabbriche, 26 mex; SimpleAI 56 unità. Tutte le righe della memoria:

```
[AI Loader] memory per frame: avg 0.18 KB max 25.82 KB over 1801 frames, heap 13.1 MB
[AI Loader] memory per frame: avg 0.19 KB max 11.69 KB over 1800 frames, heap 13.1 MB
[AI Loader] memory per frame: avg 0.27 KB max 29.73 KB over 1800 frames, heap 13.2 MB
[AI Loader] memory per frame: avg 0.25 KB max 17.17 KB over 1800 frames, heap 13.6 MB
[AI Loader] memory per frame: avg 0.26 KB max 15.07 KB over 1800 frames, heap 13.4 MB
[AI Loader] memory per frame: avg 0.29 KB max 14.33 KB over 1800 frames, heap 13.5 MB
[AI Loader] memory per frame: avg 0.30 KB max 15.96 KB over 1800 frames, heap 13.8 MB
[AI Loader] memory per frame: avg 0.35 KB max 16.79 KB over 1800 frames, heap 13.8 MB
[AI Loader] memory per frame: avg 0.35 KB max 22.86 KB over 1800 frames, heap 13.9 MB
[AI Loader] memory per frame: avg 0.38 KB max 29.79 KB over 1800 frames, heap 13.9 MB
[AI Loader] memory per frame: avg 0.46 KB max 56.52 KB over 1800 frames, heap 14.3 MB
[AI Loader] memory per frame: avg 0.46 KB max 32.70 KB over 1800 frames, heap 14.0 MB
[AI Loader] memory per frame: avg 0.56 KB max 42.14 KB over 1800 frames, heap 14.1 MB
[AI Loader] memory per frame: avg 0.73 KB max 49.75 KB over 1800 frames, heap 14.6 MB
[AI Loader] memory per frame: avg 0.82 KB max 45.50 KB over 1800 frames, heap 14.3 MB
Shard memory record:, 15004
```

**Controlli**: StyLua pulito; EmmyLua 0 warning nei file toccati (22 errori nel repository, come prima); `lx --lua-version 5.1 test`: `2625 successes / 0 failures / 0 errors / 1 pending` (T5c: 2614); `run_engine_tests.sh`: `RESULT: ok`, 3 test per lato.

**Errori di STAI annotati, non corretti**

- `STAI/buildersbst.lua:122` e `STAI/bomberhst.lua:192`: `game:GetUnitByID(id):Name()` su ID di unità che possono essere morte (con il tempo di grazia ora funziona per 30 s; oltre, o per ID mai esistiti, resta l'errore).
- `STAI/buildersbst.lua:122`: gli argomenti di `EchoDebug` (anche `:Name()`) si calcolano a ogni chiamata, anche col debug spento: lavoro e allocazioni inutili.
- `STAI/loshst.lua` (celle) tiene ID di unità senza toglierli alla morte.

**Dubbi**

- La media per frame (0,2–0,8 KB) è probabilmente sottostimata: `collectgarbage("count")` misura tutto lo stato LuaRules unsynced e i passi della GC incrementale dentro il frame la abbassano (il limite è scritto nel commento). Per una misura netta servirebbe fermare la GC durante il frame, che però cambierebbe il comportamento: non l'ho fatto.
- La media cresce nel corso della partita (0,18 → 0,82 KB) insieme al numero di unità: atteso con STAI, che alloca per unità.
- `DropFailed` di un global segna il tipo come fallito per tutta la partita: un cambio di host verso un team di quel tipo non riprova.

### T6b (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Commit**

1. `a282312226` «Shard loader: errors told apart by message, counted, and listed once at the end»: `ShardAILoader.lua`, spec unsynced (+5 casi, uno aggiornato).
2. `912dfb290c` «Shard runtime: a recycled unit ID gets a new ShardUnit, an ID that never existed gets none» (punti 2 e 3): `spring_lua/shard.lua` +11 −4, `ShardAILoader.lua` −5 (il blocco di T6 in `UnitCreated` non serve più), spec unsynced +29.
3. `8e690cf374` (strumento): il gadget di controllo misura dopo quanto un ID morto torna in `UnitCreated`.
4. `33ef1e96da`: annotazioni per EmmyLua (`errorList`, cache delle unità).

**Punto 1**: `ReportError` ha una chiave `"<oggetto>|<call-in>|<prima riga dell'errore>"` (la prima riga contiene file, riga e testo). La prima volta: la riga di sempre con il traceback, subito; poi solo `count` e `last`. Niente più finestra di 900 frame (`ERROR_REPORT_FRAMES` e la tabella per oggetto tolti). Allocazioni solo quando c'è un errore (una stringa chiave a ogni errore, un record al primo). `WriteErrorSummary`, chiamata alla fine di `GameOver` e in `Shutdown`, scrive una volta sola, solo se ci sono stati errori: `[AI Loader] errors in this game, N different:` e poi `[AI Loader] <oggetto>, <call-in>: <n> times, frames <primo> to <ultimo>: <messaggio>`, nell'ordine della prima volta (l'ordine di inserimento). La chiave include il call-in, oltre a oggetto e messaggio: lo stesso messaggio in due call-in diversi conta due volte, come le due righe del riepilogo mostrano. Test (5): due errori diversi in `Update` a 2 frame di distanza → due righe col traceback; lo stesso errore 50 volte → una riga, poi `50 times, frames 1 to 50` una volta sola anche con `GameOver` e `Shutdown`; ordine della prima volta; riepilogo in `GameOver` da solo; nessun riepilogo senza errori. Il caso di T5b ora si aspetta una sola riga anche 900 frame dopo. Contro il loader di prima: 4 fallimenti. Mutazioni (chiave senza messaggio, contatore non incrementato, riepilogo due volte, niente riepilogo in `GameOver`, errore ripetuto scritto, intestazione senza errori): ognuna fa fallire 1–3 casi.

**Punti 2 e 3**: `Shard:shardify_unit(id)`: oggetto in cache e non `destroyed` → quello; altrimenti, se `Spring.ValidUnitID(id)` è falso → quello in cache (l'unità morta nel tempo di grazia) o `nil` (ID mai esistito, nulla in cache); se è vero → `ShardUnit` nuovo al posto del vecchio. `ValidUnitID` si chiama solo per ID non in cache o `destroyed`. La scadenza di T6 toglie solo se in cache c'è ancora lo stesso oggetto, quindi non tocca quello nuovo. Test (2): unità distrutta, ID dato a un'unità di altro tipo prima di `UnitCreated` → `GetUnitByID` restituisce la nuova col suo nome, `UnitCreated` non ne crea un terzo, e dopo la scadenza vecchia è ancora lì; `GetUnitByID(4242)` → `nil` e cache vuota. Contro il codice di prima: 2 fallimenti. Mutazioni: senza `ValidUnitID` 1 fallimento + 1 errore; oggetto `destroyed` sempre tenuto 2 fallimenti. L'engine finto ora ha `ValidUnitID`.

**Punto 4 — riciclo degli ID**: nessun riuso osservato. Partita A di 15 minuti: 128 unità morte, 0 ID riusati. Partita C di 60 minuti di gioco (STAI contro STAI, 265 s reali): 1495 unità morte, 0 ID riusati. In queste partite l'engine non ha mai ridato un ID di un'unità morta entro un'ora di gioco; il caso resta coperto dalle spec.

**Partita A di T5c, 15 minuti, `SHARD_MEM_STATS=1`** (seme 47596): nessun errore, quindi nessun riepilogo; relay `3393 messages, 11492 orders given, 9 orders rejected`; STAI 154 unità, 2 fabbriche, 23 mex; 15 righe di memoria.

**Partita C di 60 minuti**: il riepilogo vero, con due errori di STAI:

```
[AI Loader] errors in this game, 2 different:
[AI Loader] STAI team 0, Update: 51 times, frames 74332 to 75532: [string "luarules/gadgets/ai/STAI/buildersbst.lua"]:121: attempt to index a nil value
[AI Loader] STAI team 1, Update: 1671 times, frames 77955 to 108015: [string "luarules/gadgets/ai/STAI/bomberhst.lua"]:132: attempt to index a nil value
```

Sono gli ID vecchi di STAI annotati in T6 (`game:GetUnitByID(id)` su unità morte da più di 30 s, ora `nil` invece di un oggetto senza definizione). Relay `18781 messages, 142544 orders given, 45 orders rejected`. Il team 0 è stato distrutto (0 unità a fine partita), il team 1 ha 1335 unità.

**Controlli**: StyLua pulito; EmmyLua 0 warning in `ShardAILoader.lua`, 2 in `spring_lua/shard.lua` su righe non toccate (63 e 73, `ShardSpringDamage()`/`ShardSpringFeature()`, c'erano già); 22 errori nel repository come prima; `lx --lua-version 5.1 test`: `2632 successes / 0 failures / 0 errors / 1 pending` (T6: 2625); `run_engine_tests.sh`: `RESULT: ok`.

**Note**

- Lo scratchpad era stato svuotato fra i compiti: StyLua 2.5.2 ed EmmyLua 0.24.0 riscaricati dalle release di GitHub.
- Con 1671 ripetizioni in mezz'ora, l'errore di `bomberhst` ora costa una concatenazione di stringhe (la chiave) a ogni ripetizione: accettabile perché gli errori sono rari, ma STAI che sbaglia a ogni frame lo rende un costo per frame.

### T7 (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Commit** (suite verde dopo ognuno)

1. `2b1fb6e7e7` «memory measure moved to loader/memstats.lua»
2. `277f814414` «unit tables and dead unit ring moved to loader/unitregistry.lua»
3. `a44bb61fe6` «protected calls, error list and event delivery moved to loader/delivery.lua»
4. `4b5fa9bdc4` «loading, start, stop and change of host moved to loader/loader.lua» (con la riscrittura dei call-in unsynced)
5. `ddb57b7e44` «host registry and order relay moved to loader/hosts.lua and loader/relay.lua»: un solo commit per i due file synced, perché si chiamano a vicenda (`Hosts.Setup(…, Relay.ForgetTeam)`, `Relay.Setup(Hosts.HostOf)`); separarli avrebbe chiesto un gadget intermedio scritto solo per il commit.
6. `7012d523b1` test nuovi: nessuna funzione del loader nell'ambiente del gadget, dei tipi di AI, di `_G`.
7. `e35b1955bd` riordino finale: tolto `spGetTeamInfo` non più usato dal gadget, tipi delle funzioni che `loader.lua` riceve da `Setup`.

**Righe**: prima `ShardAILoader.lua` 1194. Dopo:

| File | Lato | Righe |
| --- | --- | --- |
| `luarules/gadgets/ShardAILoader.lua` | entrambi | 285 |
| `shard_runtime/loader/hosts.lua` | synced | 105 |
| `shard_runtime/loader/relay.lua` | synced | 202 |
| `shard_runtime/loader/loader.lua` | unsynced | 498 |
| `shard_runtime/loader/delivery.lua` | unsynced | 230 |
| `shard_runtime/loader/unitregistry.lua` | unsynced | 100 |
| `shard_runtime/loader/memstats.lua` | unsynced | 74 |

Totale 1494: le righe in più sono commenti in testa ai file, le tabelle restituite, `Setup` e i `local` delle funzioni usate a ogni frame.

**Come sono legati**: ogni file restituisce una tabella; nessun globale. Il gadget include i file (`local X = VFS.Include(LOADER_PATH .. "x.lua")`, mai come tail call: vedi T5c) e passa le dipendenze con `Setup`: synced `Hosts.Setup(aiTeams, teamList, Relay.ForgetTeam)` e `Relay.Setup(Hosts.HostOf)`; unsynced `Loader.Setup({ gadget, aiTeams, teamList, aiPath, runtimePath, Delivery, UnitRegistry })`. `memstats`, `unitregistry`, `delivery` non hanno dipendenze e leggono `Shard` (globale dell'ambiente del gadget, come prima). I globali scritti restano quelli di sempre e solo in `loader.lua` (`ShardSpringLua`, `Shard`, `shard_include`). Il gadget mette in `local` le funzioni usate a ogni frame e a ogni evento.

**`Ready()` diviso** in `Loader.IsHosting()` e `Loader.StartAIsOnce()`, chiamate una dopo l'altra in ogni call-in che prima chiamava `Ready()`; `FeatureDestroyed`, `GameOver` e `GameStart` usano solo `IsHosting()`, come prima.

**`GameFrame` e un call-in di unità, ora:**

```lua
function gadget:GameFrame(n)
	if not IsHosting() then
		return
	end
	StartAIsOnce()
	BeginMemoryFrame()
	UpdateAll()
	FlushOrders(n)
	ExpireDeadUnits(n)
	EndMemoryFrame(n)
end

function gadget:UnitDestroyed(unitId, unitDefId, teamId, attackerId, attackerDefId, attackerTeamId)
	if not IsHosting() then
		return
	end
	StartAIsOnce()
	local unit = Shard:shardify_unit(unitId)
	DeliverToAll("UnitDead", unit)
	RemoveFromUnitTables(unitId)
	-- kept a while, with its type and name, then dropped: the old loader kept every dead unit forever
	KeepDeadUnit(unitId, unit, spGetGameFrame())
end
```

**Cose spostate con una piccola forma nuova** (stesso comportamento, verificato dalle spec e dalle mutazioni):
- `UnitCreated`: il blocco «tra le AI solo la proprietaria» è diventato `Delivery.DeliverToOwner(teamID, name, …)`, con il suo commento.
- `KeepDeadUnit` mette anche `unit.destroyed = true` (prima lo faceva `UnitDestroyed` subito prima).
- `RecvLuaMsg` è `Relay.Receive`, diviso in `CheckHeader` (tutti i controlli, nello stesso ordine) e `GiveMessageOrders` (il ciclo sugli ordini); `ReadParams` per i parametri; `Reject` non restituisce più `true`, perché è `Receive` a restituire `true` per ogni messaggio col magic.
- `RegisterHosts` è `Hosts.Register`, diviso in `ChooseHost` e `SetHost`; l'azzeramento di seq e frame del relay quando cambia l'host passa da `onHostChanged` (`Relay.ForgetTeam`), nello stesso punto di prima (dopo `aiHostPlayer`, prima del rules param).
- `GameOver`: `Delivery.EndGameAll()` e `Delivery.WriteErrorSummary()`; `GameID`: `Loader.SetGameID(gameID)`; `Initialize` unsynced: `Loader.AddHostedAIs()` e `Loader.CatchUpAfterReload()`; `FlushOrders` è in `loader.lua`.

**Modifiche alle spec**

1. `shard_ai_loader_unsynced_spec.lua`, caso del seme: `loader.gadget:HashGameID(gameID)` → `HashGameID` preso da `loader/loader.lua` incluso con il `VFS` della spec, perché non è più un metodo del gadget. Le asserzioni sono le stesse.
2. Nuovo, unsynced: «leaves no function of the loader in the environment of an AI type, nor in _G»: i nomi esportati dai quattro file unsynced, i nomi delle tabelle (`Loader`, `Delivery`…) e i vecchi metodi del gadget (`AddAI`, `StartAIs`…); nessuno in `rawget(env)`, nell'ambiente di `SpecAI`, in `_G`. Con il gadget di prima di T7 fallisce (i metodi `gadget:AddAI` ecc. erano visibili alle AI); ora passa.
3. Nuovo, synced: lo stesso per `relay.lua` e `hosts.lua` (nel gadget, nel suo ambiente, in `_G`); la spec ora tiene anche `recorded.env`.
4. Nuovi, synced: «rejects a first message from the future» e «rejects a first message older than 900 frames». Motivo: la prova delle mutazioni sul nuovo `relay.lua` ha mostrato che **togliendo del tutto il controllo della finestra dei frame nessun test falliva**: dal rinforzo di T5b, nel caso esistente il frame futuro arrivava per primo, veniva accettato, e i due messaggi dopo cadevano per «frame che scende» con gli stessi conteggi. Non dipende dallo spostamento. Con i due casi nuovi la rimozione completa fa fallire 2 casi, le due metà 1 e 2.

Nessuna asserzione tolta o allentata. Suite: `2636 successes / 0 failures / 0 errors / 1 pending` (T6b: 2632 + 4 casi nuovi).

**Mutazioni sui file synced dopo lo spostamento**: mittente, seq, finestra dei frame, frame che scende, limite per frame, numero di ordini, team dell'unità, svuotamento dell'array, magic che non è nostro, azzeramento di seq al cambio di host, rango del successore, `shard_host`: tutte fanno fallire almeno un caso.

**Controlli**: StyLua pulito; EmmyLua 0 warning nei file del loader e nel gadget (22 errori nel repository come prima); `run_engine_tests.sh`: `RESULT: ok`. Partita A di T5c, 15 minuti, `SHARD_MEM_STATS=1`, seme 62732: nessuna riga `[AI Loader] error`, relay `3395 messages, 16896 orders given, 9 orders rejected`, STAI 201 unità, 2 fabbriche, 38 mex. Memoria:

```
avg 0.17 KB max 26.79 KB over 1801 frames, heap 13.1 MB
avg 0.20 KB max 22.27 KB over 1800 frames, heap 13.2 MB
avg 0.28 KB max 29.36 KB over 1800 frames, heap 13.2 MB
avg 0.27 KB max 24.69 KB over 1800 frames, heap 13.4 MB
avg 0.29 KB max 17.18 KB over 1800 frames, heap 13.6 MB
avg 0.39 KB max 15.84 KB over 1800 frames, heap 14.0 MB
avg 0.36 KB max 20.09 KB over 1800 frames, heap 13.8 MB
avg 0.37 KB max 24.60 KB over 1800 frames, heap 14.1 MB
avg 0.38 KB max 22.15 KB over 1800 frames, heap 14.3 MB
avg 0.38 KB max 27.50 KB over 1800 frames, heap 14.1 MB
avg 0.38 KB max 27.10 KB over 1800 frames, heap 14.3 MB
avg 0.53 KB max 199.27 KB over 1800 frames, heap 14.3 MB
avg 0.52 KB max 37.83 KB over 1800 frames, heap 15.0 MB
avg 0.49 KB max 27.66 KB over 1800 frames, heap 14.5 MB
avg 0.51 KB max 28.46 KB over 1800 frames, heap 14.7 MB
Shard memory record:, 15577
```

Simili a T6b (medie 0,17–0,53 KB contro 0,18–0,82; heap 13–15 MB). Il massimo di 199 KB al minuto 12 è un frame isolato; in T6b il massimo era 94 KB. Con una sola partita non so dire se sia STAI o il loader.

**Nomi che cambierei** (non cambiati):
- `loader/loader.lua` → `loader/lifecycle.lua`: «loader/loader» non dice nulla, e il file è caricamento + avvio + arresto + cambio di host.
- `loader.lua` è il file più lungo (498 righe): si potrebbe dividere in `types.lua` (runtime, tipi, oggetti, seme, fallimenti) e `lifecycle.lua` (avvio, arresto, catch-up, host).
- `AI_PATH`/`RUNTIME_PATH` in `loader.lua` sono in maiuscolo come costanti ma arrivano da `Setup`; li lascerei così o li passerei come costanti del file.
- `KeepDeadUnit` ora segna anche l'unità morta: `ForgetDeadUnit` o `UnitDied` direbbe meglio cosa fa.

**Difetti visti spostando il codice** (annotati, non corretti):
- `EndGameAll` chiama `GameEnd` anche sugli oggetti senza moduli (non passa da `HasModules`, a differenza di `UpdateAll` e `Deliver`): oggi innocuo, `ShardAI:GameEnd` scorre i moduli.
- `CatchUp` passa dai call-in del gadget: ogni unità rigenera anche `AddToUnitTables` per tutte le AI, non solo per gli oggetti nuovi (idempotente, ma lavoro inutile in un cambio di host).
- La lacuna della spec sulla finestra dei frame (sopra), chiusa con due casi.

### T7b (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Commit**, uno per punto, suite verde dopo ognuno:

1. `920848e188` «loader/loader.lua split into loader/types.lua and loader/lifecycle.lua»
2. `bd9e7bbd11` «KeepDeadUnit renamed UnitDied» (gadget e `unitregistry.lua`; le spec non lo nominavano)
3. `0a763c8aa5` «GameEnd only to the objects that have modules, as Update and the events»
4. `3f804b6f83` «a catch-up writes the unit tables of the AIs it catches up only»

**Punto 1**: `types.lua` (runtime, tipi e loro ambiente, `NewAPI`, `LoadAIType`, `GetAlly`, `SetupAI`, seme, fallimenti del caricamento) e `lifecycle.lua` (`AddAI`, `StopAI`, `StartObject`, `DropFailed`, `StartAIs`, `IsHosting`, `StartAIsOnce`, `CatchUp`, `HostChanged`, `RelayRejected`, `AddHostedAIs`, `CatchUpAfterReload`, `FlushOrders`, `SetGameID`). Scelte dove il posto non era chiaro:
- il vecchio `AddAI` è diviso: il caricamento con `xpcall` e la gestione dei fallimenti sono `Types.LoadAI(id)`; la registrazione in `Shard.AIs`/`AIsByTeamID` e `hosting = true` sono `AddAI` in `lifecycle.lua`, che possiede `hosting`;
- `SetGameID` è in `lifecycle.lua` perché dipende da `hosting`; chiama `Types.SetGameHash` (sempre) e `Types.SeedAIs` (solo se ospita), come prima;
- `RemoveValue` e `RemoveAlly` stanno in `types.lua` (li usa la pulizia dei fallimenti) e sono esportati per `StopAI` e `DropFailed`;
- `DropFailed` segna un tipo fallito con `Types.MarkTypeFailed`, perché `failedTypes` è di `types.lua`.
Gadget: `Types.Setup(...)` e `Lifecycle.Setup(...)` al posto di `Loader.Setup`; i call-in usano `Lifecycle.*`. Spec: `HashGameID` preso da `loader/types.lua`; il test «nessuna funzione del loader visibile» scorre `types` e `lifecycle` al posto di `loader`, e controlla anche i nomi `Types`, `Lifecycle`, `LoadAI`. Righe: `types.lua` 294, `lifecycle.lua` 270; il gadget 294.

**Punto 3**: `EndGameAll` passa da `EndGameObject`, che controlla `HasModules`. Test: un ally con `modules` vuoto e `GameEnd` sostituito non viene chiamato a `GameOver`, l'altro ally sì; fallisce sul codice di prima.

**Punto 4**: `UnitRegistry.SetUnitTableTargets(targets)`, chiamata da `CatchUp` insieme a `SetCatchUpTargets` e azzerata alla fine: durante il catch-up `AddToUnitTables` salta le AI che non sono fra le nuove. Test: AI del team 0 attiva con unità propria e alleata, cambio di host che porta qui il team 2; le cinque tabelle del team 0 sono sostituite da tabelle che contano le scritture: 0 scritture, e il team 2 ha l'unità 100 fra le nemiche e la 300 fra le alleate. Sul codice di prima: 1 fallimento.

**Controlli**: StyLua pulito; EmmyLua 0 warning nei file del loader e nel gadget, 22 errori nel repository come prima; `lx --lua-version 5.1 test`: `2638 successes / 0 failures / 0 errors / 1 pending` (T7: 2636 + 2 casi nuovi); `run_engine_tests.sh`: `RESULT: ok`; partita A di 5 minuti: nessuna riga `[AI Loader] error`, relay `362 messages, 757 orders given, 0 orders rejected`, STAI 37 unità, 1 fabbrica, 6 mex.

**Nota di metodo**: ho scritto i quattro punti insieme e poi li ho separati nei commit, ricostruendo lo stato del solo punto 1 prima del primo commit; ogni commit è stato provato con la suite completa.

### T8 (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Nome della classe: `ShardBasic`** (proposta del coordinatore, da confermare con l'utente). Nessun file di `Shard/` usa il globale `Shard` del runtime, quindi il nome non rompe nulla.

**Commit**

1. `76a55e269c` struttura: `Shard/ai.lua` (nuovo, 11 righe: `ShardBasic = class(ShardAI)`, `Name()` "Shard", `internalName()` "shard"); `Shard/boot.lua` +3 −2 (`shard_include("ai")`, restituisce `ShardBasic()`; ramo `shard_null` invariato).
2. `b69a510a6d` `Shard/behaviours.lua` +4 −1: definisce `behaviours = {}` e lo restituisce. `BehaviourFactory:AddBehaviours` legge il globale `behaviours[nome dell'unità]`, che **nessun file ha mai definito** (nemmeno a `3ad8f3fb^`): con l'ambiente separato per tipo, alla prima unità `attempt to index global 'behaviours'` e Shard non dava ordini. Vuota: ogni unità riceve `defaultBehaviours`. Spec `spec/luarules/gadgets/ai/Shard/behaviours_spec.lua` (fallisce prima).
3. `a8685480d5` `Shard/behaviour.lua` +2: `Behaviour:OwnerCreated`, che `shard_runtime/unit.lua:105` chiama e che il `Behaviour` di Shard (che per Shard prende il posto di quello del runtime) non aveva. Spec `behaviour_spec.lua`: tutti i callback `Owner*` che `Unit` chiama esistono (fallisce prima).
4. `bc25bb59c7` `Shard/placementhandler.lua` +1 −1: `NewJob` passava a `snap_to_grid` un `start_position` inesistente invece di `details.start_position` (`placementhandler.lua:20: attempt to index local 'pos'`); nessuna costruzione partiva. Spec `placementhandler_spec.lua` (stesso errore prima).
5. `fc35147be7` `Shard/placementhandler.lua`: le 19 chiamate `SendToUnsynced("shard_debug_position", …)` (solo nel codice synced: le AI girano nell'unsynced; in partita 27.020 errori in 15 minuti) passano da una `DebugPosition` locale che chiama `Script.LuaUI.shard_debug_position` se il widget c'è, come faceva il vecchio loader. Spec: `CanBuildAt` in un ambiente senza `SendToUnsynced` (fallisce prima).
6. `eee670beae` `Shard/taskqueuebehaviour.lua` +4 −1: stesso difetto in `TaskQueueBehaviour:DebugPoint` (10.253 errori in 15 minuti). Spec `taskqueuebehaviour_spec.lua` (fallisce prima).
7. `c469ee72b0` startscript `d_shard_vs_simpleai.txt` e `e_shard_vs_stai.txt`.

Tutti i difetti 2–6 c'erano già nel vecchio Shard; li ha resi visibili l'ambiente separato per tipo (2), il `Behaviour` del runtime (3) e il fatto che l'AI gira nell'unsynced (5, 6).

**Partita D, Shard contro SimpleAI, 15 minuti, `SHARD_MEM_STATS=1`, dopo tutte le correzioni**: nessuna riga `[AI Loader] error`, nessun riepilogo; relay `879 messages, 881 orders given, 0 orders rejected`.

| Minuto | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Shard unità | 6 | 10 | 11 | 11 | 12 | 12 | 14 | 15 | 3 | 0 |
| fabbriche / mex | 1 / 0 | 1 / 0 | 1 / 0 | 1 / 0 | 1 / 0 | 1 / 0 | 3 / 0 | 3 / 0 | 0 / 0 | 0 / 0 |

Distrutta da SimpleAI al minuto 10 (SimpleAI a fine partita: 32 unità). Memoria: medie da 0,06 a 20 KB per frame, **massimi di circa 5.950 KB in un frame** quasi ogni minuto in cui Shard costruisce, heap da 9,5 a 23,4 MB; dopo la distruzione 0,06 KB.

Prima dell'ultima correzione (con `DebugPoint` ancora in errore) Shard aveva costruito fino a 5 mex e 2 fabbriche, 19 unità, 53 ordini: con `DebugPoint` corretto ne costruisce 0. Non ho indagato (vedi sotto).

**Partita E, Shard contro STAI, 5 minuti**: i due tipi girano insieme, semi 61969 e 61970, nessun errore, relay `724 messages, 898 orders given, 0 orders rejected`. A 5 minuti Shard 14 unità, 1 fabbrica, 0 mex; STAI 39 unità, 1 fabbrica, 7 mex.

**Controlli**: StyLua pulito sui file toccati; EmmyLua: nessun errore o warning nuovo nei file di `Shard/` (confrontato con il codice prima del compito: `taskqueuebehaviour.lua` aveva già 1 errore, `value` non definito, e 44 warning, ora 42; `boot.lua` e `behaviours.lua` invariati); `lx --lua-version 5.1 test`: `2643 successes / 0 failures / 0 errors / 1 pending` (T7b: 2638 + 5 spec di Shard); `run_engine_tests.sh`: `RESULT: ok`.

**Non corretto, da elencare**

- Shard non costruisce mex (0 in due partite dopo le correzioni) e resta senza metallo dal minuto 2: da capire in `TaskQueueBehaviour:BuildExtractor` / `MetalSpotHandler:ClosestFreeSpot` (i metal spot ora vengono dai game rules param). Che con `DebugPoint` in errore ne costruisse è un indizio: l'errore interrompeva `Update` in un punto che forse cambia il flusso della coda.
- Allocazioni di circa 6 MB in un frame: con buona probabilità `PlacementHandler:GenerateSpiral` (raggio 1500, passo 16: una spirale di circa 190 × 190 posizioni a ogni nuovo lavoro di piazzamento).
- `shard_runtime/unit.lua:155` (`Unit:UnitDamaged`, `unit` nil), visto una volta in una partita: da T6b `shardify_unit` restituisce `nil` per un ID non valido e non in cache, e il loader consegna l'evento lo stesso. È del runtime/loader, non di Shard: proposta di non consegnare `UnitDamaged` quando l'unità è `nil`, da decidere.
- `taskqueuebehaviour.lua`: `value` non definito (errore EmmyLua già presente).

### T10 (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Commit**

1. `a571c66fec` runtime e spec: consegna mirata in `shardai.lua`.
2. `28395e3ade` loader e spec: un oggetto senza moduli interessati non viene chiamato.
3. `b26bc57697` unità `nil`.
4. `96f2dcef82` `shard_null`.
5. `393f0ba29e` annotazioni per EmmyLua.

In tutto 9 file, +449 −34. `shardai.lua` 530 righe, `shard_null/boot.lua` 63.

**Runtime**: `EVENTS` (i 14 callback, compreso `UnitGiven`) ed `EVENTS_CALLED` (`UnitBuilt` → `My/Friendly/Enemy/NeutralUnitBuilt`; `UnitGiven` → `UnitCreated`, `UnitBuilt`, quindi per ricorsione anche i quattro `*UnitBuilt`). `WantsEvent(module, event)`: `module[event] ~= AIBase[event]`, letto sull'istanza, oppure uno degli eventi chiamati. Gli altri metodi di `AIBase` che ne chiamano altri: solo questi due (gli altri sono vuoti o di servizio). `ShardAI:BuildHandlers()` costruisce `self.handlers[evento]` alla fine di `Init` (dopo l'`Init` dei moduli, così vale anche un metodo assegnato lì) e in `AddModule`; i callback scorrono `self.handlers.<evento>`. `ShardAI:WantsEvent(event)` (vero anche prima di `Init`). Aggiunto `ShardAI:UnitGiven`, che scorre la sua lista: il loader oggi non lo usa, perché consegna `UnitGiven` dell'engine come `UnitCreated` (come il vecchio loader).

**Loader**: `HasModules` sostituito da `Wants(target, name)` = `target:WantsEvent(name)` in `Deliver`, `UpdateObject` (`Update`) ed `EndGameObject` (`GameEnd`). Ordine verificato call-in per call-in: `DeliverToShared` (global, poi ally) e poi le AI per `UnitCreated` (solo l'owner fra le AI), `UnitBuilt`, `UnitDead`, `UnitDamaged`, `UnitIdle`, `UnitTaken`, `UnitGiven`; `Update` e `GameEnd` uguale (`GameEnd` va team → ally → global, come da T5b); `DeliverSight` va agli ally di quell'ally team e alle AI, mai ai global (scelta di T5b, non cambiata). Commento in testa a `delivery.lua` aggiornato.

**Unità `nil`**: nei call-in `UnitCreated`, `UnitFinished`, `UnitDestroyed`, `UnitDamaged`, `UnitIdle`, `UnitTaken`, `UnitGiven`, se `Shard:shardify_unit(unitId)` è `nil` l'evento non si consegna; le tabelle di unità si aggiornano lo stesso; `UnitDestroyed` consegna `UnitDead` prima di toglierle, come prima. L'attaccante di `UnitDamaged` può restare `nil`.

**`shard_null`**: `shard_null/boot.lua` ha un `shard_include` che cerca prima nella cartella dell'AI e poi in `shard_runtime/` (leggendo `package.path` senza eseguire nulla), e restituisce `{ SetAIFolder, Start }`; `Start(ai, nome)` imposta `api` (quella di `shard_null` da `api.lua`), `fullname`, `id`, `allyId` e chiama `Prepare()`. `shard_null/game.lua`: `DrawDisplay`, che `ShardAI:Init` chiama. `Shard/boot.lua` (come esempio): nel ramo `shard_null`, `SetAIFolder("Shard")` e `Start(ai, "Shard")`. Il `require` in `shard_include` non è una tail call: lo `spec_helper` di BAR lo rifiuta, come l'engine con `VFS.Include` (T5c).

**Test**

- Runtime (6 casi in `shardai_spec.lua`): un modulo senza l'evento non lo riceve, gli altri sì, nell'ordine di `modules.lua`; `MyUnitBuilt` da solo → `UnitBuilt`; `UnitGiven` → chi vuole `UnitCreated`/`UnitBuilt`/`EnemyUnitBuilt`, nessun altro; metodo ereditato da una classe intermedia e metodo assegnato in `Init`; `AddModule` dopo `Init`; 1000 `UnitDead` senza allocazioni. Sul runtime di prima: 4 errori. Mutazioni (`UnitBuilt` senza smistamento, `UnitGiven` senza chiamati, tutti vogliono tutto, metodo letto sulla classe, `AddModule` senza ricostruire): tutte prese.
- Loader (3 casi): un ally i cui moduli non vogliono `UnitIdle` non viene chiamato (`Prepare` contato: 0) mentre gli altri sì (fallisce con il `delivery.lua` di prima); ordine global, ally, ally, team ×3; 500 `UnitIdle` a tutti gli oggetti senza allocazioni.
- Unità `nil` (1 caso): `UnitDamaged`, `UnitIdle`, `UnitFinished`, `UnitDestroyed` per un ID mai esistito → nessun evento; `UnitDamaged` con attaccante inesistente → consegnato con attaccante `nil`. Prima: errore.
- `shard_null` (1 caso): `require("Shard/boot")` con `package.path` su `luarules/gadgets/ai/`, `Init` con 5 moduli, 5 `Update` senza errori. Prima: errore.
- **Modifica a una spec esistente**: «ends the game only for the objects that have modules» (T7b) svuota `modules` a mano dopo `Init`; ora chiama anche `o.ally1:BuildHandlers()`, come fanno `Init` e `AddModule`. Asserzioni invariate. La spec unsynced ha anche `WeaponDefs` finto (serve a `shardify_damage`).
- Suite: `2654 successes / 0 failures / 0 errors / 1 pending`. `run_engine_tests.sh`: `RESULT: ok`.

**Chi riceve cosa** (Shard: liste vere sotto `shard_null`; STAI: dai metodi definiti nelle 20 classi `class(Module)`, comprese quelle che `modules.lua` non carica)

| Evento | Shard | STAI |
| --- | --- | --- |
| Update | 4 (unithandler, attackhandler, placementhandler, sleep) | 13 |
| GameMessage | 0 | 0 |
| UnitCreated | 1 (unithandler) | 3 (BuildingsHST, LosHST, UnitHST) |
| UnitBuilt | 1 | 2 (BuildingsHST, UnitHST) |
| UnitGiven | 1 | 3 |
| UnitDead | 3 | 5 (BuildingsHST, CleanHST, DamageHST, LosHST, UnitHST) |
| UnitIdle | 1 | 1 (UnitHST) |
| UnitDamaged | 1 | 3 (DamageHST, LosHST, UnitHST) |
| UnitEntered/LeftLos, UnitEntered/LeftRadar | 0 | 1 (LosHST) |
| UnitMoveFailed | 0 | 0 |
| GameEnd | 1 | 1 (UnitHST) |

**Partite** (`SHARD_MEM_STATS=1`, 15 minuti, Comet Catcher): nessuna riga `[AI Loader] error` in nessuna delle due.

| | T10 | T7 / T5c |
| --- | --- | --- |
| A, STAI a fine partita | 182 unità, 2 fabbriche, 32 mex | 201 / 2 / 38 (T7) |
| A, unità ai minuti 1/5/10/13 | 6 / 40 / 86 / 142 | 6 / 34 / 84 / 125 (T5c) |
| A, relay | 3638 messaggi, 12169 ordini, 10 rifiutati | 3395 / 16896 / 9 (T7) |
| A, memoria media per frame | 0,18–0,62 KB, max fino a 172 KB, heap 13–14,4 MB | 0,17–0,53, max 199, heap 13–15 (T7) |
| C, STAI a fine partita | 159 e 156 unità, 24 e 25 mex | 146 e 153 (T5c) |
| C, relay | 4255 / 24662 / 34 | 3886 / 23906 / 14 (T5c) |
| C, memoria media per frame | 0,28–1,01 KB, heap 18,7–22,7 MB | — |

Le partite stanno nella variabilità vista in T5c (fra 146 e 201 unità a fine partita); nessun segno di eventi persi. La memoria per frame non cala in modo visibile: gli eventi che STAI non ascolta erano chiamate vuote, senza allocazioni.

**Cosa servirebbe a STAI per girare sotto `shard_null`** (non fatto, STAI non si tocca):
1. `STAI/boot.lua` come `Shard/boot.lua`: `ShardNull.SetAIFolder("STAI")` e `ShardNull.Start(ai, "STAI")`; oggi l'AI parte senza `api` (`shardai.lua:173: attempt to index field 'api'`).
2. Nomi dei file e degli include con le stesse maiuscole: `modules.lua` include `schedulerhst`, il file è `schedulerHST.lua` (il VFS dell'engine non distingue, il file system sì).
3. `Spring`, `UnitDefs`, `Game` finti: 14 file di STAI li usano direttamente.

**Note**: EmmyLua senza errori nuovi; in `shardai.lua` un warning in più (28 contro 27), dello stesso tipo di quelli già presenti nei callback.

### T9 (agente locale, 24 novembre 2026) — verificato dal coordinatore (EmmyLua e StyLua 2.5.2 da rifare)

**Commit**

1. `4d59f1fca8` scheduler e spec (11 file, +568 −11).
2. `2059d084fb` esempio in Shard (3 file).

Nessuno startscript nuovo: `d_shard_vs_simpleai.txt` e `a_stai_vs_simpleai.txt` bastano.

**Righe per file**

| File | Cambio |
| --- | --- |
| `shard_runtime/loader/scheduler.lua` | nuovo, 143 |
| `shard_runtime/shardai.lua` | +31 −1 (`BuildHandlers`, `ScheduledUpdate`) |
| `shard_runtime/loader/types.lua` | +15 −1 (`SetSchedule`) |
| `shard_runtime/loader/lifecycle.lua` | +5 −1 (`Changed()` in `AddAI` e `StopAI`) |
| `shard_runtime/loader/delivery.lua` | commento in testa |
| `ShardAILoader.lua` | +6 (include, `Setup`, `RunScheduledTurn()` dopo `UpdateAll()`) |
| `Shard/ai.lua` | +4; `Shard/attackhandler.lua` +2 −5 |
| spec unsynced | +11 casi; fixture `spec/fixtures/shard_ai_scheduled/` (3 file), `specmodules.lua` +2 moduli |
| `shard_null_spec.lua` | +1 caso |

**Come funziona**

- `ShardAI:BuildHandlers` (alla fine di `Init` e in `AddModule`): se `self.MScheduler` c'è, i moduli di questo oggetto il cui `Name()` è nella lista vanno in `self.scheduledModules` (posizione nella lista → modulo) e **non** entrano in `handlers.Update`. Un oggetto la cui lista `Update` resta vuota non viene chiamato a ogni frame (`WantsEvent`, come T10). Senza `MScheduler` il codice fa esattamente quello di prima (`scheduledModules` vuota).
- `ShardAI:ScheduledUpdate(position)`: `Update` del modulo in quella posizione, se l'oggetto non è a fine partita. Lo scheduler lo chiama con `Delivery.Call` (quindi `Prepare` e `xpcall` come ogni altra chiamata).
- `types.lua` copia la lista della classe dell'AI (`aiType.class.MScheduler`) anche sugli oggetti ally e global del tipo, che sono `ShardAlly`/`ShardGlobal` e non la vedrebbero.
- `scheduler.lua`: una rotazione piatta di record `{ target, position, team, name }`, costruita solo quando `Changed()` è stato chiamato (`AddAI`, `StopAI`), al turno successivo. Ordine: per ogni posizione, le AI in `Shard.AIs` che la dichiarano; il modulo condiviso va all'oggetto che lo tiene (ally o global) una volta per posizione. I record sono riusati fra una ricostruzione e l'altra, quindi il cursore riparte dal record che stava per girare, o dal primo successivo rimasto. Per frame: avanza fino al primo record il cui oggetto ha davvero il modulo (un nome elencato e non tenuto da nessuno non consuma il frame; diventa un turno quando `AddModule` lo aggiunge), un solo turno, nessuna tabella nuova.
- Tipi diversi con liste diverse: la posizione `i` di ciascuno, in un unico giro lungo quanto la lista più lunga.
- `BScheduler`: non letto, scritto nel commento in testa a `scheduler.lua` e in `BuildHandlers`.

**Campi di compatibilità**: `self.ai.scheduler.moduleTeam` e `.moduleUpdate`. `scheduler` è **una sola tabella per client** (`Scheduler.state`), messa da `types.lua` su ogni oggetto (team, ally, global) dei tipi che dichiarano `MScheduler`; i tipi senza lista non hanno il campo (STAI invariato). Perché lì: un modulo raggiunge già il proprio oggetto con `self.ai`, anche se è un modulo condiviso (il suo `ai` è l'ally o il global); il nome ricalca `self.ai.schedulerhst` di STAI, così una condizione come quella dei moduli di STAI si traduce cambiando solo il campo. Per un turno di un modulo ally o global `moduleTeam` è `nil` (non è il turno di un team). Con lo scheduler che chiama solo il modulo di turno, il controllo nei moduli non serve più: i campi sono per chi vuole sapere a chi tocca.

**Shard**: `ShardBasic.MScheduler = { "AttackHandler", "PlacementHandler" }`, con il commento sulla regola. Fuori: `UnitHandler` (fa girare i behaviour) e `Sleep` (conta i frame: a turni le attese si allungherebbero); `MetalSpotHandler` non ha `Update`. `AttackHandler:Update` aveva `if (frame + team) % 15 == 0`: chiamato a turni scatterebbe a caso (con un giro di 2 frame, solo nei frame pari o dispari), quindi ora chiama `DoTargetting` a ogni turno; lo sfasamento fra AI lo fa lo scheduler. Con una sola AI Shard il giro è di 2 frame: la mira passa da ogni 15 frame a ogni 2, il piazzamento da ogni frame a ogni 2.

**Test** (`2666 successes / 0 failures / 0 errors / 1 pending`; T10: 2654, +12)

Fixture `SchedAI`: classe con `MScheduler = { SpecTeamModule, SpecAllyModule, SpecGlobalModule, SpecTeamModuleB }`, `SpecTeamModuleC` non elencato, `BScheduler` dichiarato; i moduli sono quelli di `SpecAI` (la spec mappa `specmodules.lua` e `behaviourfactory.lua` sui file di `shard_ai/`; `realPath` ora sceglie il prefisso più lungo).

1. senza liste: ogni modulo `Update` a ogni frame, nessun campo `scheduler`;
2. con liste: 4 `Update` per frame (3 `specteamc` + 1 elencato), 18 frame = due giri esatti di `t0,t1,t2 / a0,a1 / global / t0,t1,t2`;
3. ally con tutti i moduli a turni: nessun `Prepare` nei frame non suoi, `handlers.Update` vuota; team: solo `specteamc`;
4. modulo condiviso: un turno per giro per contenitore (3 su 3 giri);
5. AI fermata quando era la prossima: il turno passa alla successiva, nessun salto né ripetizione per 14 frame;
6. AI fermata che non era la prossima: si riparte dallo stesso turno;
7. nome elencato non tenuto da nessuno: saltato senza consumare il frame; dopo `AddModule` ha il suo turno (frame 10 e 20);
8. AI presa da un altro host: entra nella rotazione, il cursore resta dov'era;
9. due tipi (SchedAI e SpecAI): SpecAI riceve tutto a ogni frame come prima; SchedAI gira a turni;
10. `moduleTeam`/`moduleUpdate` letti dal modulo durante il turno; la stessa tabella su team, ally, global;
11. 500 frame senza allocazioni (stesso metodo di T6: `collectgarbage("stop")` e confronto di `count`);
12. (`shard_null_spec`) Shard: `handlers.Update` = `UnitHandler`, `Sleep`; `scheduledModules` = `AttackHandler`, `PlacementHandler`.

Sul codice di prima: 7 casi falliscono, 1 errore (il test dei nomi esportati non trova `scheduler.lua`). Passano anche prima il caso 1 (è il «come oggi» chiesto) e il caso 11 (prima non c'erano turni): la mutazione che alloca una tabella per frame in `RunScheduledTurn` lo fa fallire.

**Mutazioni** (tutte prese): elencati lasciati in `Update` (7 fallimenti); condiviso una volta per AI (5); cursore a 1 dopo la ricostruzione (2); cursore che salta un record (2); `StopAI` senza `Changed` (2); `AddAI` senza `Changed` (1); AI in ordine inverso (6); un'allocazione per frame (2); tutti i turni in un frame (6); `moduleUpdate` o `moduleTeam` non scritti (1 ciascuna); nome non tenuto dato all'ally (1); nessun salto dei turni senza modulo (1). Un `Changed()` in `StartAIs` che avevo messo non era coperto: era ridondante (ogni `StartAIs` che crea oggetti segue un `AddAI`, e la ricostruzione avviene al frame dopo) e l'ho tolto.

**Partite** (`SHARD_MEM_STATS=1`, 15 minuti, nessuna riga `[AI Loader] error` in nessuna delle due)

D, Shard contro SimpleAI:

| Minuto | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Shard unità T9 | 6 | 10 | 12 | 15 | 18 | 19 | 14 | 13 | 11 | 0 |
| Shard unità T8 | 6 | 10 | 11 | 11 | 12 | 12 | 14 | 15 | 3 | 0 |
| fabbriche / mex T9 | 0 / 1 | 0 / 1 | 0 / 1 | 1 / 1 | 1 / 1 | 2 / 1 | 0 / 1 | 0 / 1 | 0 / 1 | 0 / 0 |

Distrutto al minuto 10 come in T8 (SimpleAI a fine partita 74 unità). Relay `357 messages, 357 orders given, 1 orders rejected` (T8: 879 / 881 / 0). Memoria: medie 3,5–20 KB per frame, massimi di circa 5.950 KB quasi ogni minuto (la spirale di `PlacementHandler`, come in T8), heap 10–19 MB; dopo la distruzione 0,06 KB. Gli ordini sono meno della metà di T8: con una partita sola non so dire se dipenda dal piazzamento ogni 2 frame o dalla variabilità; Shard costruisce 1 mex (in T8 0).

A, STAI contro SimpleAI:

| | T9 | T10 |
| --- | --- | --- |
| STAI a fine partita | 188 unità, 2 fabbriche, 37 mex | 182 / 2 / 32 |
| unità ai minuti 1/5/10/13 | 6 / 35 / 107 / 164 | 6 / 40 / 86 / 142 |
| relay | 4031 messaggi, 15539 ordini, 6 rifiutati | 3638 / 12169 / 10 |
| memoria media per frame | 0,18–0,83 KB, max fino a 73 KB, heap 13,2–15 MB | 0,18–0,62, max 172, heap 13–14,4 |

Nella variabilità vista fino a T10: per STAI non cambia niente (nessun campo nuovo sui suoi oggetti, `handlers` identiche).

**Controlli**: `run_engine_tests.sh`: `RESULT: ok`. StyLua pulito sui file toccati, ma con **StyLua 2.6.0** (l'estensione di VSCodium): su questa macchina non trovo né StyLua 2.5.2 né `emmylua_check` (non sono nel `PATH` né altrove sul disco), quindi **EmmyLua non l'ho eseguito**. Da controllare con gli strumenti fissati.

**Note**
- `lx test` riscrive `.emmyrc.json` (percorsi `lib`/`src` delle dipendenze); l'ho ripristinato a ogni esecuzione, non è nei commit.
- Un modulo condiviso aggiunto con `AddModule` a un ally dopo l'avvio non entra nella rotazione finché le AI ospitate non cambiano (il caso del team invece sì, test 7). Non l'ho gestito: nessuno lo usa.

### T11 (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Commit**

1. `dca5222bd3` strumenti e controlli di T9: annotazioni in `scheduler.lua` e `shardai.lua`; riga sugli strumenti nel protocollo.
2. `e9e379fafc` elezione, `legacyElection`, riga di STAI, spec.
3. `bbb25cbe57` `BScheduler` e spec.
4. `885f668c6f` esempio in Shard.

**0. Strumenti**: `~/.local/bin/stylua` (2.5.2) e `~/.local/bin/emmylua_check` (0.24.0), dalle release di GitHub (sha256 degli archivi: `bcb0d855…d5ab` StyLua, `f75c6981…7564` EmmyLua). `~/.local/bin` non è nel `PATH` della shell dell'agente: si chiamano col percorso intero (scritto nel protocollo).

**Controlli di T9 rifatti**
- StyLua 2.5.2 sui 14 file `.lua` toccati da T9: puliti.
- EmmyLua 0.24.0 su tutto, contro `50218e25bf` (prima di T9) in un worktree: 20 errori in entrambi, negli stessi punti. Warning nuovi di T9: 6 in `scheduler.lua` (`record may be nil` ×5 e `never` → `integer`) e 1 in `ShardAI:ScheduledUpdate` (`Update` non definito). Corretti con una classe `ShardSchedulerTurn` e tre annotazioni locali: `scheduler.lua` ora ha 0 warning. Gli altri scostamenti per file (per esempio `global-in-non-module` in `ShardAI:Prepare`, codice non toccato) cambiano fra due esecuzioni sullo stesso albero, come già visto in T2.

**Righe per file** (codice; spec a parte)

| File | Cambio |
| --- | --- |
| `shard_runtime/unit.lua` | elezione +50 −16; `Unit:Update` +24 −7 (ora 319 righe) |
| `STAI/ai.lua` | +3 (la riga e il commento) |
| `shard_runtime/loader/scheduler.lua` | +12 −3 (annotazioni), +78 −36 (`BScheduler`); ora 203 righe |
| `shard_runtime/loader/types.lua` | +6 −2 |
| `shard_runtime/shardai.lua` | +1 −1 (annotazione), +10 −1 |
| `ShardAILoader.lua` | +2 |
| `Shard/ai.lua` | +4; `Shard/taskqueuebehaviour.lua` +6 −3 |
| spec | `unit_spec.lua` nuova (373 righe), loader +269, `shard_null_spec.lua` +41; fixture `shard_ai_behaviours/boot.lua` (16), `shard_ai_scheduled/ai.lua` +2 −1 |

**Elezione** (`Unit:ElectBehaviour`): scorre i behaviour in ordine, `Priority() or 0`, vince solo `score > bestScore` partendo da 0 (quindi > 0, e a parità il primo). Poi `nextBehaviour = nil`; se il vincitore è l'attivo (o nessuno vince e non c'è un attivo) finisce lì; altrimenti `nextBehaviour = vincitore` (anche `nil`), e l'attivo, se c'è, esce subito: `activeBehaviour = nil`, `PreDeactivate`, `Deactivate`. Il commento è aggiornato ed è esatto.
- Un cambio in più, motivato: un behaviour disattivato **non resta** `activeBehaviour` fino all'`Update` successivo. Con la regola di oggi resta, e ne seguono due difetti: due elezioni prima di un `Update` lo disattivano due volte; e se rivince prima dell'`Update`, «non cambia niente» ma il `nextBehaviour` già scelto entra lo stesso (c'è un test legacy che fissa proprio questo). Con l'attivo azzerato, `activeBehaviour` e `nextBehaviour` non sono mai impostati insieme. Fuori da `unit.lua` nessuno legge `activeBehaviour`/`ActiveBehaviour()` (grep su `luarules/gadgets/ai` e `shard_help_draw.lua`).
- **`legacyElection`**: `local function LegacyElection(self)` in `unit.lua`, con il corpo di oggi copiato identico; la sceglie `self.ai.legacyElection == true`. `STAI.legacyElection = true` in `STAI/ai.lua`, col commento chiesto. Con la regola di oggi una priorità `nil` dopo il primo behaviour è un errore (`nil > 0`): resta così, e c'è un test.
- `Shard/behaviour.lua`: funziona con la regola nuova. Le sottoclassi hanno `priority = 0` da `init` e `Priority()` restituisce quello; un `Behaviour()` creato direttamente ha `priority` `nil`, che ora vale zero invece di un errore.

**`BScheduler`**
- `scheduler.lua`: una seconda rotazione, di record `{ target = AI, position, team, name }`, costruita come quella dei moduli (per ogni posizione di `BScheduler`, le AI di `Shard.AIs` che la dichiarano) e ricostruita con lei quando c'è `Changed()`. Il cursore riparte come per i moduli: la logica comune è passata in `ResumeAt`, e `Rebuild` ora chiama `RebuildModules` e `RebuildBehaviours`. `NextBehaviourTurn()` fa un turno per frame: scrive `behaviourTeam` e `behaviourUpdate` in `state` (la stessa tabella di `moduleTeam`/`moduleUpdate`), o `nil` se la rotazione è vuota. Non chiama niente.
- `ShardAILoader.lua`: `NextBehaviourTurn()` **prima** di `UpdateAll()`, perché i behaviour girano dentro l'`Update` di ogni frame di `UnitHandler`. Chiamato dopo, come `RunScheduledTurn`, il turno varrebbe per il frame successivo (c'è una mutazione che lo controlla).
- `types.lua`: `scheduler` va agli oggetti dei tipi con `MScheduler` **o** `BScheduler`. Agli ally e ai global va solo la tabella `scheduler`, non `BScheduler`.
- `ShardAI:BuildHandlers`: se c'è `BScheduler`, `self.scheduledBehaviours = { [nome] = true }`.
- `Unit:Update`: l'attivazione del `nextBehaviour` resta in testa, a ogni chiamata. Senza `scheduledBehaviours` o senza `scheduler` (per esempio sotto `shard_null`) c'è il ciclo di prima, identico. Altrimenti il nome di turno è `behaviourUpdate`, se `behaviourTeam == ai.id`, e `behaviour:Update()` va a chi ha quel `Name()` o non è in lista. Nessuna allocazione.
- Una scelta diversa dai moduli: un turno di behaviour **non si salta** quando l'AI non ha unità con quel behaviour. Saperlo costerebbe una scansione delle unità; STAI fa lo stesso. È scritto in testa a `scheduler.lua`.

**Shard**
- `ShardBasic.BScheduler = { "TaskQueueBehaviour" }`: è l'unico behaviour di Shard con lavoro periodico (fa avanzare le code dei costruttori). `AttackerBehaviour` non ha `Update` (quella ereditata è vuota): elencarlo non cambierebbe niente. `BootBehaviour` conta i frame per liberare un'unità nuova e resta fuori, come `Sleep` fra i moduli.
- `TaskQueueBehaviour:Update`: il `countdown` contava le chiamate (15 prima di `ProgressQueue`). Ora somma i frame passati dall'`Update` precedente, quindi a turni l'attesa resta di 15 frame; chiamato a ogni frame conta esattamente come prima. Il controllo viene prima dell'incremento, come prima: a turni si avanza al primo turno dopo i 15 frame. Con una sola AI Shard la rotazione ha un solo turno, quindi in partita non cambia niente.
- **Cosa cambia per Shard con la regola nuova.** Priorità: `BootBehaviour` vale 500 mentre aspetta (solo unità mobili, dopo il frame 10), altrimenti 0. `TaskQueueBehaviour` vale sempre 50. `AttackerBehaviour` vale 100 quando attacca, altrimenti 0.
  - Costruttori (Boot + TaskQueue) e fabbriche: nessun cambio, TaskQueue (50) comanda dopo l'attesa di Boot.
  - Unità d'attacco (Boot + Attacker) e unità con solo Boot: dopo l'attesa, oggi restava attivo Boot (che da attivo non fa niente); ora **nessun behaviour è attivo** finché `AttackCell` non chiede l'elezione, e allora vince Attacker (100) come prima.
  - Effetto pratico nullo, quindi le priorità di Shard non vanno corrette.

**Test** (suite `2694 successes / 0 failures / 0 errors / 1 pending`, uguale con `SPEC_ORDER=reverse`; prima del compito 2666, +28)
- `unit_spec.lua`, elezione, regola nuova (9 casi): vince la più alta > 0; `nil` vale zero (e un attivo con `nil` esce); tutte ≤ 0 → nessuno attivo; l'attivo esce subito quando non resta niente > 0; a parità il primo; vince l'attivo → nessuna chiamata; il perdente esce subito e il nuovo entra all'`Update`; un `nextBehaviour` in attesa che perde si annulla (anche quando nessuno vince); due elezioni prima di un `Update` → una sola disattivazione.
- `legacyElection` (7 casi): più alta > 0; tutte ≤ 0 → il primo; l'attivo resta se nessuno è > 0; parità; `nil` del primo vince, `nil` dopo il primo è un errore; uscita subito e ingresso all'`Update`; l'attivo disattivato resta `ActiveBehaviour()` fino all'`Update` e il `nextBehaviour` entra anche se l'attivo rivince.
- Sul `unit.lua` di prima: falliscono i 6 casi della regola nuova che la cambiano (`nil`, nessuno attivo, uscita senza nulla > 0, perdente e vincitore, attesa annullata, doppia disattivazione). Passano anche prima i 3 casi che la regola nuova lascia uguali (più alta, parità, vince l'attivo) e tutti i casi legacy, che sono la regola di oggi.
- `Unit:Update` (4 casi in `unit_spec.lua`): elencati solo nel turno del loro nome per la loro AI (team diverso, nome di nessuno, turno vuoto), non elencati sempre; senza lista o senza `scheduler`, tutti sempre; l'attivazione del nuovo avviene anche fuori turno; 1000 `Update` senza allocazioni.
- Loader (5 casi, fixture `BehavAI` con solo `BScheduler`): tre AI, giro `SpecBehaviour@t0,t1,t2, SpecBehaviourB@t0,t1,t2` un turno per frame, `SpecBehaviourFree` ogni frame per tutte e tre; due AI che alternano, accanto a una AI `SpecAI` senza lista i cui behaviour girano tutti a ogni frame (né `scheduler` né `scheduledBehaviours`); `behaviourTeam`/`behaviourUpdate` letti da un modulo durante l'`Update` del frame, già sul turno di quel frame; AI fermata → il giro continua senza salti; tipo con solo `BScheduler`, più lungo di `MScheduler`: moduli tutti a ogni frame, behaviour a turni, `scheduler` condiviso; 500 frame senza allocazioni.
- Sul codice senza `BScheduler`: falliscono 5 casi. Passano anche prima «senza lista come oggi», l'attivazione a ogni `Update` e le due prove di allocazione (prima non c'erano turni); le mutazioni con allocazioni le fanno fallire.
- `shard_null_spec.lua` (2 casi): `scheduledBehaviours = { TaskQueueBehaviour = true }`; `countdown` a frame: con `Update` a ogni frame avanza al frame 16 (come prima), ogni 3 frame al 21. Ciascuno fallisce senza la sua modifica.

**Mutazioni** (tutte prese; fra parentesi i fallimenti)
- Elezione: parità all'ultimo (5); ≤ 0 può vincere (4); `nil` non zero (2 errori); attesa non annullata (1); attivo non azzerato (5); vincitore attivato subito (3); l'attivo che rivince rientra (1); perdente non disattivato (4); legacy ignorata (4); legacy sempre (6); legacy senza «primo di default» (2); legacy che azzera l'attivo (1).
- `BScheduler`: elencati sempre (4); turno senza controllo del team (4); non elencati solo nel turno (3); allocazione in `Unit:Update` (2); turno che non avanza (4); AI in ordine inverso (4); cursore a 1 dopo la ricostruzione (1); behaviour non ricostruiti (4); rotazione che legge `MScheduler` (1); `NextBehaviourTurn` dopo `UpdateAll` (4); niente `scheduler` senza `MScheduler` (1); niente `scheduledBehaviours` (4); allocazione nella rotazione (2).
- Una mutazione sopravvissuta ha mostrato un controllo inutile: `self:Scope() == "team"` in `BuildHandlers`. Ally e global non ricevono mai `BScheduler`, quindi l'ho tolto.

**Partite** (`SHARD_MEM_STATS=1`, 15 minuti; nessuna riga `[AI Loader] error`; solo gli errori di sempre: `gui_pip`, `sensor_ranges_jammer_preview`, groundFX, shader, `AdvSky`, `ceg_test_projectile`)

D, Shard contro SimpleAI: la prima partita moriva al minuto 7 (T9: 10). Per capire se fosse la regola nuova ho fatto altre 3 partite con T11 e 3 con il codice di prima del compito (`c706feaca9`, solo `luarules/` rimesso com'era e poi ripristinato).

| Partita | unità Shard ai minuti 1–10 | distrutto | mex | relay (messaggi / ordini / rifiutati) |
| --- | --- | --- | --- | --- |
| T11 #0 | 5 10 11 11 14 10 0 | min. 7 | 1 solo al min. 1 | 557 / 556 / 1 |
| T11 #1 | 5 10 11 11 14 14 10 0 | min. 8 | idem | 700 / 702 / 0 |
| T11 #2 | 5 10 11 11 14 14 10 8 6 0 | min. 10 | idem | 679 / 680 / 1 |
| T11 #3 | 5 10 11 11 13 14 11 9 8 9 … 4 a fine partita | vivo | 1 (min. 1 e 8) | 1252 / 1252 / 0 |
| prima #1 | 5 10 11 11 14 11 7 8 0 | min. 9 | 1 solo al min. 1 | 565 / 566 / 0 |
| prima #2 | 5 10 11 11 14 9 0 | min. 7 | idem | 546 / 549 / 0 |
| prima #3 | 5 10 11 11 13 12 10 0 | min. 8 | idem | 673 / 674 / 0 |
| T9 | 6 10 12 15 18 19 14 13 11 0 | min. 10 | 1 | 357 / 357 / 1 |

Stessa distribuzione prima e dopo il compito: nessun segno che la regola nuova peggiori Shard. Memoria nella partita #0: medie 3,4–13,5 KB per frame con Shard vivo e massimi di circa 5.950 KB (la spirale di `PlacementHandler`, come in T8 e T9), heap 9–13 MB; dopo la distruzione 0,06 KB.

A, STAI contro SimpleAI:

| | T11 | T9 | T10 |
| --- | --- | --- | --- |
| STAI a fine partita | 147 unità, 2 fabbriche, 15 mex | 188 / 2 / 37 | 182 / 2 / 32 |
| unità ai minuti 1/5/10/13 | 6 / 32 / 75 / 125 | 6 / 35 / 107 / 164 | 6 / 40 / 86 / 142 |
| relay | 3052 messaggi, 15253 ordini, 15 rifiutati | 4031 / 15539 / 6 | 3638 / 12169 / 10 |
| memoria media per frame | 0,18–0,65 KB, max 63 KB, heap 13,1–15,4 MB | 0,18–0,83, max 73, heap 13,2–15 | 0,18–0,62, max 172, heap 13–14,4 |

147 unità sta nella variabilità vista in T5c (146–201). Per STAI il codice è lo stesso: `legacyElection` ha il corpo di prima, la classe non dichiara `BScheduler` (quindi niente `scheduledBehaviours` né `scheduler`, e `Unit:Update` prende il ciclo di prima). Ho fatto una sola partita A.

**Controlli**: StyLua 2.5.2 pulito su tutti i file toccati. EmmyLua 0.24.0: 20 errori, gli stessi di prima. Nei file toccati nessun warning nuovo: `scheduler.lua` 0, `shardai.lua` 27, `unit.lua` da 10 a 8, spec solo hint; in `taskqueuebehaviour.lua` restano i 2 `unnecessary-if` di prima, a righe spostate. `run_engine_tests.sh`: `RESULT: ok`.

**Note**
- StyLua 2.5.2 a volte stabilizza una tabella in un `assert.same(...)` solo alla seconda o terza passata: conviene ricontrollare con `--check` dopo aver formattato.
- `lx test` riscrive ancora `.emmyrc.json`: l'ho ripristinato ogni volta, non è nei commit.
- `types.SchedAI.class` è la classe, ma `SetSchedule` copia `MScheduler` sulle istanze già a `Initialize`: per provare un tipo con solo `BScheduler` è servita una fixture (`BehavAI`) invece di cambiare la classe nel test.

### T12 (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Fatto**

1. `shard_runtime/perceptionhandler.lua` (52 righe), classe `PerceptionHandler` (`Module`, `Scope()` `"ally"`): `los` e `radar` `[unitID] = true`, i quattro eventi di vista, `UnitDead` che toglie da tutte e due, `Sees` e `OnRadar` (restituiscono sempre un booleano). Commento in testa di tre righe. Nient'altro.
2. Tolti `Perception()` e `omniscient` da `loader/types.lua` (4 righe: tipo, globale, ally, team); non comparivano altrove fuori da `.ai-notes/drafts/`. In `unitregistry.lua` il commento in testa ora dice che le tabelle tengono tutte le unità, che la percezione è dell'AI e che il loader le passa gli eventi di vista; tolto anche «(provisional)» dal titolo della sezione.
3. Shard: `shard_include("perceptionhandler")` e `PerceptionHandler` in testa alla lista di `Shard/modules.lua`. `AttackHandler:DoTargetting` filtra con `Sees`: `if e ~= nil and perception:Sees(e:ID()) then`, più un commento di una riga (radar no, perché `ScoreUnit` legge il tipo). **Perché `Sees` e non lo scorrere di `los`**: `los` contiene anche unità Gaia (il catch-up e l'engine le mandano per ogni ally team diverso), quindi scorrendo `los` servirebbe comunque un controllo «è nemico» sulle tabelle del loader; con `Sees` la definizione di nemico resta una sola (`GetEnemies`) e la modifica è di due righe. Costo: `GetEnemies` crea uno `ShardUnit` per ogni nemico, ma solo quando le reclute superano `counter`, cioè raramente.

**Consegna degli eventi** (già nel loader, verificato con i test): gli oggetti team tengono solo un riferimento ai moduli d'ambito più largo, non li mettono in `self.modules` né in `handlers`, quindi un evento di vista arriva al `PerceptionHandler` una volta sola, tramite l'oggetto ally dell'ally team che vede (`DeliverSight`), anche con due AI Shard nello stesso ally team. Il catch-up (ricarica e cambio di host) rigenera `UnitEnteredRadar`/`UnitEnteredLos` dallo stato `GetUnitLosState` per ogni ally team con AI diverso da quello dell'unità, e solo verso gli oggetti nuovi.

**Righe per file**

| File | Righe |
| --- | --- |
| `shard_runtime/perceptionhandler.lua` | +52 (nuovo) |
| `shard_runtime/loader/types.lua` | −4 |
| `shard_runtime/loader/unitregistry.lua` | +4 −3 |
| `Shard/modules.lua` | +2 −1 |
| `Shard/attackhandler.lua` | +3 −1 |
| `spec/.../shard_runtime/perceptionhandler_spec.lua` | +91 (nuovo) |
| `spec/.../Shard/attackhandler_spec.lua` | +94 (nuovo) |
| `spec/luarules/gadgets/shard_ai_loader_unsynced_spec.lua` | +118 −2 |
| `spec/fixtures/shard_ai_perception/modules.lua` | +4 (nuovo) |

**Test busted** (`lx --lua-version 5.1 test`: 2707 successi, 0 fallimenti, 1 pending di sempre)

- Modulo (6): ambito e nome; entra/esce da LOS; entra/esce da radar; in LOS e radar, esce da LOS → resta su radar; `UnitDead` pulisce tutte e due e solo quell'unità; ID mai visti → `false`.
- Loader (5), con un tipo `PercAI` (la fixture `SpecAI` più il `PerceptionHandler` vero del runtime): un modulo per ally team, lo stesso per le due AI dell'ally team 0, diverso per l'ally team 1; ogni evento di vista arriva una volta al modulo dell'ally team che vede e zero volte all'altro; un'unità distrutta in vista sparisce; dopo una ricarica a partita in corso il catch-up riempie `los` e `radar` secondo `GetUnitLosState` (il finto engine ora legge `world.losStates`); al cambio di host l'ally team preso in carico ha le unità che vede, l'altro resta com'era.
- `AttackHandler` (2), caricato da solo con il `PerceptionHandler` vero: un nemico solo su radar non è attaccato e le reclute restano; con due nemici visti nella stessa cella e uno non visto da solo (che sarebbe il bersaglio più debole) attacca la cella dei visti.

**Mutazioni** (13, tutte prese; numero di test falliti sui tre file di spec)

| Mutazione | falliti |
| --- | --- |
| `AttackHandler` senza `Sees` | 2 |
| `AttackHandler` con `OnRadar` al posto di `Sees` | 2 |
| `UnitLeftLos` non toglie | 3 |
| `UnitLeftRadar` non toglie | 1 |
| `UnitDead` pulisce solo `los` / solo `radar` | 2 / 2 |
| `UnitLeftLos` toglie anche dal radar | 2 |
| `Sees` / `OnRadar` restituiscono `nil` per ID ignoti | 6 / 4 |
| `Scope()` `"team"` | 2 + 4 errori |
| catch-up senza `UnitEnteredRadar` / senza `UnitEnteredLos` | 2 / 2 |
| `DeliverSight` a tutti gli ally team | 3 |

**Controlli**: StyLua 2.5.2 pulito su tutti i file toccati (il modulo nuovo in CRLF come gli altri). EmmyLua 0.24.0: 20 errori, gli stessi di prima. Nei file toccati un solo warning nuovo: `attackhandler.lua` da 12 a 13, `undefined-field Sees` su `self.ai.perceptionhandler` (il campo non ha tipo); il modulo nuovo ha 3 hint (`self` non usato in `Name`, `internalName`, `Scope`, come gli altri moduli), le spec nessun warning. `run_engine_tests.sh`: `RESULT: ok`, 3 + 3 file. `lx` ha riscritto ancora `.emmyrc.json`: ripristinato, non è nei commit.

**Partite** (`SHARD_MEM_STATS=1`, 15 minuti; nessuna riga `[AI Loader] error`; solo gli errori di sempre: `gui_pip`, `sensor_ranges_jammer_preview`, groundFX, shader, `AdvSky`, `ceg_test_projectile`)

D, Shard contro SimpleAI, due partite, con un contatore temporaneo in `AttackHandler` (tolto, mai committato) che ogni minuto scriveva le ricerche di bersaglio e, in quel momento, nemici totali, `los`, `radar`, reclute:

| Partita | unità Shard ai minuti 1–10 | distrutto | mex | relay (messaggi / ordini / rifiutati) |
| --- | --- | --- | --- | --- |
| T12 #1 | 5 10 11 11 14 12 12 11 0 | min. 9 | 1 solo al min. 1 | 745 / 744 / 1 |
| T12 #2 | 5 10 11 11 13 14 14 15 13 8 0 | min. 11 | idem | 927 / 926 / 1 |
| T11 (7 partite) | — | min. 7–9, una viva | idem | 546–1252 |

| Minuto (partita #2) | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11+ |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| nemici totali | 5 | 11 | 19 | 24 | 35 | 40 | 41 | 45 | 49 | 56 | 58 → 108 |
| in `los` | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 1 | 3 | 5 | 0 |
| su `radar` | 0 | 0 | 0 | 0 | 0 | 2 | 0 | 3 | 4 | 9 | 0 |

In tutte e due le partite **`AttackHandler` non ha mai cercato un bersaglio**: reclute sempre 0, `counter` sempre 8, ricerche 0. Shard in queste partite non arriva ad avere unità d'attacco reclutate, quindi il filtro non cambia niente nel suo gioco attuale; la percezione però lavora: `los` e `radar` seguono le poche unità nemiche che Shard incontra e tornano a 0 quando Shard non ha più unità. Memoria (partita #2) come T11: medie 0,06–13,5 KB per frame, massimi circa 5.950 KB (la spirale di `PlacementHandler`), heap 9–13,6 MB; dopo la distruzione 0,06 KB.

A, STAI contro SimpleAI (controllo per `types.lua`): unità ai minuti 1/5/10/13: 5 / 36 / 100 / 161; a fine partita 194 unità, 2 fabbriche, 36 mex (contro 147–188 e 15 mex di T11); relay 2309 messaggi, 14421 ordini, 8 rifiutati; memoria media 0,17–0,72 KB per frame, massimo 81 KB, heap 13,1–15,1 MB. Nessun segno di cambiamento: STAI non dichiarava `Perception()`, quindi `omniscient` era già `false`.

**Cosa cambia nel gioco di Shard**: quando avrà reclute, attaccherà solo celle con nemici in LOS dell'ally team; se nessun nemico è in vista non attacca e le reclute aspettano (prima andavano verso la cella più debole di tutta la mappa, anche mai vista). Con il gioco attuale di Shard il cambiamento non si vede nelle partite.

**Problemi e domande**

- **`UnitTaken` arriva come `UnitDead`** (il loader fa così da sempre). Un nemico in LOS che passa a un'altra squadra nemica sparisce da `los` e `radar`; se l'engine non manda un nuovo `UnitEnteredLos` dopo il cambio di squadra (non l'ho verificato), resta fuori finché non esce e rientra in vista. Proposta, non fatta: `UnitDead` del modulo toglie l'unità solo se `engineunit.destroyed` o se l'ID non è più valido; oppure il loader distingue `UnitTaken` da `UnitDead`. Da decidere.
- **`shard_null` non ha oggetti ally**: sotto `shard_null` Shard avvisa «Skipping the loading of PerceptionHandler: no ally object holds it» e `self.ai.perceptionhandler` è `nil`. Non dà errori solo perché il `game` di `shard_null` restituisce `GetEnemies() = {}`. Se `shard_null` deve far girare moduli ally, `ShardNull.Start` dovrebbe creare anche uno `ShardAlly`: non l'ho fatto, fuori dal compito.
- Nessun test prova che `Shard/modules.lua` includa il modulo: la spec del loader usa la fixture, e sotto `shard_null` il modulo non si carica (punto sopra). Le partite D lo provano (le righe del contatore leggevano `self.ai.perceptionhandler`).
- Il warning EmmyLua in `attackhandler.lua` si toglierebbe con un `---@type` sul locale, ma `PerceptionHandler = class(Module)` non produce un tipo; lasciato.

**Commit**

1. `21507320d0` Shard runtime: PerceptionHandler, an ally team module with the units its ally team sees in LOS and on radar
2. `55bd31fb9e` Shard loader: no Perception() nor omniscient field; the unit tables hold every unit
3. `a9cf6d542f` Shard example: AttackHandler targets only the enemies its ally team sees in LOS

### T13 (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Fatto**

1. `shard_null/boot.lua`: quattro funzioni locali (`NewAPI`, `NewGlobal`, `NewAlly`, `SetupTeam`) composte in `ShardNull.Start`, che si legge come passi: crea il globale, l'ally (ally team 0), collega il team, poi `Prepare()` di global, ally, team. Commento di due righe in testa a `Start`. I campi sono quelli del loader (`LoadAIType`, `GetAlly`, `SetupAI`): `loaded`, `fullname`, `api`, `AIs`, `allyId` (ally e team), `ally.global`, `ai.global`, `ai.ally`, l'AI dentro `AIs` di tutti e due. Nessuna funzione nuova esportata: i test chiamano `ai.global`, `ai.ally`, `ai` nell'ordine.
2. **`api` propria per ogni oggetto** (`NewAPI`): prima `Start` faceva un solo `require("shard_runtime/api")`, che sotto `shard_null` è in cache, quindi i tre oggetti avrebbero condiviso `game` e `map`; e `ShardAI:Init` scrive `self.game.ai = self`, così `game.ai` di tutti sarebbe stato il team. `NewAPI` toglie da `package.loaded` `api`, `game` e `map` di `shard_null` e li ricarica, come `NewAPI` del loader rilegge `api.lua` per ogni oggetto.
3. `Shard/boot.lua`, Shard, STAI, loader: non toccati. (STAI sotto `shard_null` non usa `ShardNull.Start`: chiama `ai:Init()` da sé, come prima.)

**Lasciato fuori dal loader, e perché**

- `SetSchedule` (`MScheduler`/`scheduler` sugli oggetti ally e global): lo scheduler condiviso non esiste sotto `shard_null`. Effetto: i moduli dell'ally girano tutti nell'`Update` di ogni frame (oggi solo `PerceptionHandler`, che non ha `Update`). Il team mantiene `MScheduler` dalla sua classe, come prima.
- `outbox`, host, semi (`randomseed`), `side`, `alliedTeamIds`/`enemyTeamIds`, tabelle delle unità (`NewUnitTables`), `Shard.alliesByAllyID`/`Shard.globals`: servono solo al loader; nessun modulo di Shard li legge sotto `shard_null`. Niente si è rotto senza di loro.

**Righe per file**

| File | Righe |
| --- | --- |
| `shard_runtime/shard_null/boot.lua` | +48 −4 |
| `spec/.../shard_runtime/shard_null_spec.lua` | +61 |

**Test busted** (`lx --lua-version 5.1 test`: 2710 successi, 0 fallimenti, 1 pending di sempre; i 4 test di prima invariati)

- Oggetti e modulo: nessuna riga «Skipping the loading»; `ai.ally`/`ai.global` con `Scope()` giusto, `ai.ally.global == ai.global`, `allyId` 0, `AIs` = `{ ai }` per tutti e due, tutti e due `loaded`; `ai.perceptionhandler` esiste ed è `ai.ally.perceptionhandler`; `ai.ally.modules` = `{ PerceptionHandler }`, `ai.global.modules` vuoto; `ai.modules` 5, tutti di ambito team; `game` dell'ally diverso da quello del team e `ai.ally.game.ai == ai.ally`.
- Ordine di `Init`: dalle righe `Info` «… - playing: …» stampate da ogni `Init` (catturate sostituendo `_G.print`), proprietari `"global"`, `"ally 0"`, `0`.
- Vista: `ai.ally:UnitEnteredLos(42, …)` → `Sees(42)` vero; `UnitLeftLos` → falso.

**Mutazioni** (11, tutte prese; falliti + errori nella spec di `shard_null`, 7 test)

| Mutazione | falliti |
| --- | --- |
| `ally:Prepare()` tolto (ally mai inizializzato) | 2 + 1 errore |
| `global:Prepare()` tolto | 2 |
| ordine `Prepare` invertito (team, ally, global) | 5 + 1 errore |
| ally prima di global | 1 |
| `ai.ally` non collegato | 1 + 1 errore |
| `ai.global` non collegato | 1 errore |
| `ally.global` non collegato | 1 |
| AI non in `ally.AIs` / non in `global.AIs` | 1 / 1 |
| `api` condivisa (cache di `package.loaded` non tolta) | 1 |
| ally team 1 al posto di 0 | 2 |

**Controlli**: StyLua 2.5.2 pulito sui due file. EmmyLua 0.24.0: 20 errori, gli stessi; `boot.lua` senza diagnostiche; la spec ha solo l'hint di prima (`self` non usato in `ProgressQueue`). Un warning nuovo (`pcall(require, …)`, `param-type-mismatch`) l'ho tolto passando una closure a `pcall`. `run_engine_tests.sh`: `RESULT: ok`, 3 + 3 file. `lx` ha riscritto ancora `.emmyrc.json`: ripristinato, non è nel commit.

**Problemi e domande**

- `Prepare()` assegna i globali `ai`, `game`, `map`: nell'ordine global → ally → team l'ultimo è il team, come si aspetta `Shard/boot.lua` (con l'ordine invertito `ai` diventa lo `ShardGlobal`, ed è così che la mutazione fa fallire 5 test).
- Nessun aiuto aggiunto per consegnare eventi o `Update`: per ora chiamare `ai.global`, `ai.ally`, `ai` a mano basta (lo fa il test di vista in tre righe).

**Commit**

1. `9cc285d311` Shard null: Start builds a ShardGlobal and a ShardAlly and prepares global, ally, team as the loader does

### T14 (agente locale, 24 novembre 2026) — verificato dal coordinatore

**Dove stava la `collect` e dove sta ora**

Il vecchio `luarules/gadgets/AILoader.lua` (`git show 3ad8f3fb^:luarules/gadgets/AILoader.lua`) ne ha **due**:

- r. 276, in `gadget:Initialize`, dopo il catch-up delle unità: `collectgarbage('collect')` senza condizione. **Non l'ho rimessa**: non ha soglia né valori, gira una volta al caricamento e non è la rete di sicurezza descritta nel compito. Se va rimessa anche questa, il punto corrispondente è la fine di `Lifecycle.CatchUpAfterReload`. Da decidere.
- r. 357–369, la rete di sicurezza, in `gadget:GameFrame`, dentro il ciclo sulle AI, dopo `thisAI:Update()` della **prima** AI (`if i == 1 and n % 121 == 0`): `ramuse = gcinfo()`, se `ramuse > garbagelimit` → `collectgarbage("collect")`, poi `newgarbagelimit = math_min(1000000, gcinfo() + basememlimit + pershardmemlimit * numShards)` e una riga di log. I valori (r. 324–328): `basememlimit = 200000`, `pershardmemlimit = 50000`, `garbagelimit` parte da `basememlimit`. A ogni AI caricata (r. 340–342, in `SetupAI`): `garbagelimit = math_min(1000000, garbagelimit + pershardmemlimit)`, riga di log, `numShards + 1`.

Ora:

| Vecchio | Nuovo |
| --- | --- |
| r. 324–328, locali del gadget | `loader/memstats.lua` r. 26–32, stessi nomi e valori |
| r. 340–342, in `SetupAI` dopo `Prepare` | `memstats.lua` `AIAdded` (r. 76), chiamata da `lifecycle.lua` `AddAI` (r. 65) quando l'AI è caricata; stessa riga di log |
| r. 357–369, `GameFrame`, dopo l'`Update` della prima AI | `memstats.lua` `SafetyNet` (r. 91, la `collect` a r. 96), chiamata in `ShardAILoader.lua` `GameFrame` r. 164, dopo `UpdateAll()` e `RunScheduledTurn()`, prima di `FlushOrders`; stessa condizione (`n % 121 == 0`, `ramuse > garbagelimit`), stesso calcolo, stessa riga di log |

Differenze inevitabili: oggi l'`Update` di tutte le AI è in `UpdateAll` (più i turni dello scheduler), quindi la rete scatta dopo l'`Update` di **tutte** le AI del frame, non fra la prima e le altre; `if i == 1` diventa «una volta per frame, se il client ospita AI» (`GameFrame` esce prima se non ne ospita). La riga di log dice ancora «STAIs», identica alla vecchia. `memoryRecord` non l'ho rimesso: c'è già il picco di `MemStats` («Shard memory record»). `AddAI` è chiamata anche al cambio di host, come la vecchia `SetupAI`; `StopAI` non abbassa il limite, come prima.

**`maxInstances`**: `MAX_INSTANCES_PER_AI_TYPE = 2` in testa a `loader/types.lua` (r. 17). `AtInstanceLimit` (r. 192) conta le AI di quel tipo in `Shard.AIs`, cioè quelle che **questo client** fa girare; `SetupAI` la chiama subito dopo la riga «AI Player … is a …» (r. 217) e, al limite, restituisce `nil` prima di caricare il tipo o creare oggetti ally: nessun errore, le altre AI vanno avanti. Riga: `[AI Loader] AI team 2 not started: 2 SpecAI AIs already run on this client, the most one AI type may have`. Una AI fermata (`StopAI`) libera il posto.

- **Da notare**: il limite è per client host, non per partita; con due host (un ally team ciascuno) le AI di un tipo possono essere 2 per host. Se lo volete per partita va contato nel synced. Da decidere.
- **Per la spec**: `Types.Setup` accetta un campo facoltativo `maxInstancesPerAIType` che sostituisce la costante. Il loader non lo passa mai; la spec lo mette a 3 per i test di sempre (il mondo di prova ha tre team SpecAI, 42 righe dipendono dal team 2) e a `nil` (la costante vera) per i test del limite.

**Righe per file**

| File | Commit GC | Commit limite |
| --- | --- | --- |
| `luarules/gadgets/ShardAILoader.lua` | +3 | |
| `loader/lifecycle.lua` | +4 −1 | |
| `loader/memstats.lua` | +49 | |
| `loader/types.lua` | | +33 −1 |
| `spec/.../shard_ai_loader_unsynced_spec.lua` | +87 −1 | +46 −1 |

**Test busted** (2716 successi, 0 fallimenti, 1 pending di sempre; ognuno dei due commit passa da solo: il primo dà 2714). Il finto engine: `gcinfo()` e `collectgarbage("count")` leggono `world.heap`; `collectgarbage("collect")` va in `SpecLog` e mette `world.heap = world.heapAfterCollect`.

- Limite (2): tre team SpecAI → partono 0 e 1, il 2 no, niente ally per l'ally team 1, una riga di log per il team 2 e nessuna per 0 e 1; due SpecAI e un PercAI → partono tutti e tre.
- GC (4): righe «AI 0/1/2 (SpecAI) using 200 MB RAM, adjusting limit to 250/300/350 MB»; nessuna `collect` con heap uguale al limite o su frame non multipli di 121, una con heap sopra a frame 242; la `collect` viene dopo l'ultimo `Update` del frame in `SpecLog`, riga «3 STAIs using 350 MB RAM > 350 MB limit, … adjusting limit to 450 MB», poi 450000 non raccoglie e 450001 sì; tetto a 1000 MB.

**Mutazioni** (16, tutte prese; falliti + errori nella spec del loader, 67 test)

| Mutazione | falliti |
| --- | --- |
| nessun limite | 1 |
| limite uno in meno | 18 + 26 errori |
| conta tutti i tipi | 1 |
| costante 3 | 1 |
| senza riga di log | 1 |
| `SafetyNet` non chiamata | 2 + 1 errore |
| `SafetyNet` prima di `UpdateAll` | 1 |
| ogni 120 frame | 2 + 1 errore |
| `>=` al posto di `>` | 2 |
| limite non aggiornato dopo la `collect` | 1 |
| base 250 MB / per AI 60 MB | 2 + 1 errore / 2 + 1 errore |
| senza tetto di 1 GB | 1 |
| `AIAdded` non chiamata | 3 |
| `numShards` non contato | 1 |
| nessuna `collect` | 1 + 1 errore |

**Controlli**: StyLua 2.5.2 pulito sui 5 file. EmmyLua 0.24.0: 20 errori, gli stessi; nei file toccati le stesse diagnostiche di prima (solo hint). `run_engine_tests.sh`: `RESULT: ok`. `.emmyrc.json` riscritto da `lx`, ripristinato.

**Partita A** (STAI contro SimpleAI, `SHARD_MEM_STATS=1`, 15 minuti; nessuna riga `[AI Loader] error`, solo gli errori di sempre: `gui_pip`, `sensor_ranges_jammer_preview`, groundFX, shader, `AdvSky`, `ceg_test_projectile`)

| | T14 | T12 |
| --- | --- | --- |
| unità STAI min. 1/5/10/13 | 6 / 31 / 90 / 134 | 5 / 36 / 100 / 161 |
| a fine partita | 185 unità, 2 fabbriche, 28 mex | 194, 2, 36 |
| relay (messaggi / ordini / rifiutati) | 2658 / 15057 / 13 | 2309 / 14421 / 8 |
| memoria per frame, medie | 0,18–0,70 KB | 0,17–0,72 KB |
| memoria per frame, massimo | 159 KB (min. 11) | 81 KB |
| heap | 13,2–14,8 MB | 13,1–15,1 MB |
| picco («Shard memory record») | 15.582 KB | — |

La rete di sicurezza ha scritto una sola riga, «AI 0 (STAI) using 200 MB RAM, adjusting limit to 250 MB»: con l'heap sotto i 16 MB non scatta mai, come atteso; nessuna `collect` nella partita. Le differenze nei numeri di STAI sono nella variabilità fra partite già vista in T11/T12; il massimo di 159 KB in un frame è un picco isolato (gli altri minuti 15–62 KB).

**Commit**

1. `ba961659f0` Shard loader: the old loader's garbage collection safety net, with the same limits, every 121 frames after the AIs' Update
2. `7d7a0b0d5f` Shard loader: at most 2 AIs of one type per client; the teams beyond stay without AI and the log says why
