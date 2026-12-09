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

### T69 — partenze come àncore delle zone, zona della base dai metal spot, TMA20X (Opus 5.5, impegno medium)

*Perché opus medio*: regole nuove dentro le fusioni di `ZonesGM` con il disegno deciso, più una diagnosi in `MapGM`.

Branch **`sgo1`**. Prima riga dei risultati: il modello usato. **Risultati corti.** Commit «SGO ZonesGM: …», «SGO MapGM: …». Decisione dell'utente: `decisioni.md`, tema «Terreno», prima voce (leggi solo quella).

1. **Àncore** (`ZonesGM`):
   - partenze della mappa da `Spring.GetMapStartPositions()`; una conta **solo se** una squadra parte davvero entro il `builddistance` del suo comandante (da `UnitDefs`, oggi 145) da essa. Verifica quando sono note le partenze vere rispetto all'`Init` di `ZonesGM`: se non lo sono, scegli tu come (rifare solo le fusioni al primo frame, o altro) e motivalo nei risultati;
   - **zona dell'àncora** = la zona con il peso maggiore dei suoi metal spot, peso `1/distanza`, entro **metà della distanza dalla partenza più vicina** (nessun raggio fisso: è un dato della mappa). Su DSD le partenze stanno sulla porta del cratere: l'àncora deve finire nel cratere;
   - **due zone con un'àncora non si fondono mai** (né nelle fusioni per collo né in quelle delle zone piccole);
   - `BaseZone(x, z)` usa la stessa regola (togli `BASE_RADIUS`).
2. **`merge.base` da 0,75 a 0,70.**
3. **TMA20X**: in T68 `com` passa solo su quadratini isolati (nessuna zona), mentre il profilatore lo fa passare sul 50% della mappa in un pezzo (con i tipi di terreno: il 42% dei quadratini ha velocità 0 per `kbot`). Trova la causa in `MapGM` (tipi di terreno? lettura per quadratino? altro). Correggi solo se la causa è chiara e locale; se tocca il disegno di `MapGM`, fermati e scrivi. Altre mappe con tipi che fermano (per la prova): `asteroid_mines_v3`, `sky_isle_v1.1.1`.
4. **Spec**: àncora con e senza squadra vicina, due àncore che non si fondono, zona dell'àncora dai metal spot.
5. **Prova** (startscript `t_zones_*` di T68, 10 s; per TMA20X anche uno nuovo per `asteroid_mines_v3`): DSD, Isthmus, DWorld, Horus, Comet, TMA20X. Tabella come T68 (solo `"area"`): zone terra / mare, choke, **partenze in zone diverse**, zona di ogni àncora (cratere o centro su DSD), Init ms.
6. Controlli soliti: `lx test` nei due ordini, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.

## Risultati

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

