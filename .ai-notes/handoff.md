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

