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

### T68 — zone misurate per area, zona della base, taratura su 11 mappe (Opus 5.5, impegno medium)

*Perché opus medio*: cambio locale in `ZonesGM` con il disegno deciso, più una prova su molte mappe.

Branch **`sgo1`**. Prima riga dei risultati: il modello usato. **Risultati corti.** Commit «SGO ZonesGM: …». Solo `zones_gm.lua`, la sua spec e gli startscript.

**Perché** (studio del coordinatore sul terreno vero di DSD, stessa slope map dell'engine):
- i crateri delle basi sono stanze piene di sassi (gobbe fra 27 e 54°), con una porta verso il centro: misurato col punto più largo, il cratere è largo 723 e la porta 474; la parte più larga della porta è solo un triangolo di 0,08 M elmo², sotto `MIN_ZONE`, quindi il cratere finisce nel centro;
- le partenze di DSD stanno **esattamente sulla porta** (larghezza locale 470–530): il controllo «partenza → zona» di T67 non dice niente.

1. **Grandezza di una zona per area** (parametro in cima, `MERGE_SIZE = "area"`; `"width"` = il criterio di oggi, per confronto):
   - due zone si fondono se il collo è almeno `merge` × il **diametro equivalente** della più piccola, `2·√(area/π)`, con l'area **a fine flood** (i quadratini che la zona ha preso, che `ZonesGM` conta già);
   - una zona fatta da una fusione ha come area la somma; `MIN_ZONE` resta sull'area come oggi;
   - riporta per DSD l'area delle zone dei crateri: se il centro, entrando dalla porta larga, si prende il cratere durante il flood, il criterio non basta: fermati e scrivi i numeri.
2. **Zona della base**: `ZonesGM:BaseZone(x, z)` = la zona con più quadratini entro `BASE_RADIUS` (in cima, partenza 512 elmo) da x, z. Riga `[SGO zones] base team=… zone=… share=…%` per ogni partenza (con `STATS`).
3. **Spec**: criterio per area (una stanza con una porta stretta rispetto all'area resta separata; due campi aperti con un collo largo si fondono), `MERGE_SIZE = "width"` dà il comportamento di oggi, `BaseZone`.
4. **Taratura**: startscript nuovi in `.ai-notes/tools/startscripts/` (`t_zones_<mappa>.txt`), **10 secondi**, tante squadre quante le partenze della mappa (al più 8), tutte SGO. Mappe (nome dell'archivio; il nome per lo startscript ricavalo tu):
   `dsd_8_way_1.1`, `comet_catcher_remake_1.8`, `supreme_isthmus_v2.1`, `Pentos_v1`, `dworld_v4`, `tma20x_1.8`, `the_halite_maze_v1.4`, `glacier_pass_1.2`, `sailaway_2`, `eye_of_horus_1.7.1`, `the_tartar_steppe_v1.1`.
   Ogni mappa due volte, con `MERGE_SIZE` `"area"` e `"width"`. Tabella, una riga per mappa e criterio:
   - `steep`, `width`, `slope`, `merge`, `minZone`;
   - zone di terra e di mare, choke;
   - basi: in quante zone diverse stanno le partenze (con `BaseZone`) e la `share` più bassa;
   - Init di `ZonesGM` in ms.
   Niente commenti lunghi: l'utente guarda i disegni in partita sulle mappe che conosce.
5. Controlli soliti: `lx test` nei due ordini, StyLua, luacheck, EmmyLua sul file, `run_engine_tests.sh`.

## Risultati

### T68 (agente locale, 9 dicembre 2026)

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

