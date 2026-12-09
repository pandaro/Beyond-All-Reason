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

### T67 — parametri di `ZonesGM` dal profilo della mappa (Opus 5.5, impegno medium)

*Perché opus medio*: logica fra due moduli (`MapGM`, `ZonesGM`) con il disegno già deciso; serve attenzione a costo e memoria dell'Init.

Branch **`sgo1`**. Prima riga dei risultati: il modello usato. **Risultati corti.** Commit «SGO MapGM: …», «SGO ZonesGM: …». Piano e motivi: `decisioni.md`, tema «Terreno», prima voce (leggi solo quella). **Non leggere il CSV delle mappe**: i riferimenti sono qui sotto.

**Idea dell'utente**: i parametri delle zone emergono dal rapporto fra la mappa attuale e le mappe in generale (mediane di 218 mappe). Ogni numero va in variabili **in cima ai file**, perché l'utente ci giocherà.

1. **`MapGM`**, nella lettura delle pendenze che fa già (`readSlopes`, un valore per quadratino da 16 = quadratino di FINE):
   - la pendenza di ogni quadratino di FINE in **gradi veri** (`acos(1 − slope)`, slope dal 4° valore di `GetGroundNormal`, come ora), **impacchettata in `FINE.PASS`** sopra i bit: `PASS = bit + gradi × 2^(numero dei bit)`. Niente tabella nuova (0,4–1 milione di numeri); le letture `% (2*bit) >= bit` restano giuste. Una funzione `MapGM:FineSlope(k)` per leggerla. Se impacchettare si rivela un problema, fermati e scrivi;
   - il **profilo** (`MapGM.PROFILE`): `steep` = % della terra asciutta (altezza ≥ 0) con pendenza oltre `SLOPE_BANDS[1]` (27); `area` = elmo² della mappa. Le fasce `SLOPE_BANDS = { 27, 54 }` in cima (veicoli, bot, all-terrain: gradi veri, `movedefs.lua` divide per 1,5 e l'engine rimoltiplica).
2. **`ZonesGM`**, in cima al file:
   ```
   REF = { steep = 14.3, width = 349, area = 67.1e6 }  -- mediane di 218 mappe (profilo_mappe.py, 9 dicembre 2026)
   PARAMS = {
     slope   = { base = 27,   from = "steep", exp = 0.5, min = 27,  max = 54   }, -- gradi: limite della maschera
     merge   = { base = 0.75, from = "width", exp = 0.5, min = 0.5, max = 0.95 }, -- MERGE_RATIO
     minZone = { base = 4,    from = "area",  exp = 0.5, min = 2,   max = 12   }, -- MIN_ZONE, celle
   }
   valore = limita(base * (mappa / REF) ^ exp, min, max)   -- exp = 0: il numero fisso di oggi
   ```
   `LEAST_CHOKE` resta fisso. Ordine nell'Init:
   1. `slope` da `steep`;
   2. **larghezza della mappa** = mediana di `widthOf(d)` sui quadratini della maschera a **27°** (`com` passa, non mare, pendenza ≤ 27), con la stessa `distances`: è la misura del profilatore (`veh_larghezza_mediana`: `(2d − 1) × 16`, bordo della mappa = ostacolo, mediana su tutti i quadratini percorribili); riporta il costo in ms di questo passaggio in più;
   3. `merge` dalla larghezza, `minZone` dall'area;
   4. **maschera delle zone** = `com` passa **e** pendenza ≤ `slope` (il mare come oggi); poi flood, merge e risultati come oggi.
3. **Riga** `[SGO zones] profile steep=… width=… area=… -> slope=… merge=… minZone=…` una volta per partita; `STATS` acceso (fase di sviluppo).
4. **Spec**: la formula (limiti, `exp = 0` dà `base`), l'impacchettamento (bit e gradi si leggono giusti, anche con pendenza 0 e 90), la maschera con un limite di pendenza.
5. **Prova**: partite da **1 minuto** con gli startscript che ci sono, su **DSD, Comet, Isthmus, Pentos**. Una tabella, una riga per mappa:
   - `steep`, `width` e i tre parametri;
   - zone di terra e di mare, choke;
   - **controllo con le partenze**: quante partenze stanno in zone diverse e quante condividono una zona (l'utente vorrebbe su DSD una zona centrale e un settore per base);
   - tempi dell'Init di `MapGM` e di `ZonesGM` prima e dopo, e heap.

   Confronta `width` con il profilatore (DSD 336, Comet 411, Isthmus 602, Pentos 330): devono essere vicini, se non lo sono dillo. Il disegno delle zone non serve nei risultati.
6. Controlli soliti: `lx test` nei due ordini, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.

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

