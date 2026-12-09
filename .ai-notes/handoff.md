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

