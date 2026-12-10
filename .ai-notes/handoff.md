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

### T73a — `MilitaryTM`: scheletro, squadre, missioni attack, defense e scout (Opus 5.5, impegno high)

*Perché opus alto*: strutture nuove (squadre con stati, interfaccia delle missioni, famiglia di `TacticTM`) su più moduli.

Branch **`sgo1`**. Prima riga dei risultati: il modello usato. **Risultati corti.** Commit «SGO MilitaryTM: …» (più commit se aiuta a leggere). Disegno approvato dall'utente: `decisioni.md`, tema «Attuatori e combattimento» (righe del 9 e 10 dicembre). Framework e STAI non si toccano. **T73b** farà dopo: feriti e riparazione, divisione per `need`, supporto agganciato, ancore di `StaticTM` + `BaseZone`, defense a eventi LOS: qui no.

1. **Rinomina** con `git mv`: `attack_tm.lua` → `military_tm.lua` (`MilitaryTM`), `attack_b.lua` → `military_b.lua` (`MilitaryB`), spec compresa. Tutti i riferimenti: `ai.lua`, `modules.lua`, `behaviours.lua`, canale `attacktm` di `DebugGM` → `militarytm`, `tactic_tm.lua`, `tactic_t2.lua`, `tactic_zones.lua`, commenti di `static_tm.lua`, `SGO/README.md`.
2. **File nuovi**:
   - `military_move.lua`: i tre modi di T70 (`fight`, `steps`, `escort`) come funzioni sulla squadra; **la missione dice il suo modo** (parametro nel file della missione; attack e defense `fight`). Togli la prova per team (`MOVE_MODES` per indice di SGO).
   - `military_attack.lua`, `military_defense.lua` (con dentro il vecchio hold: l'ancora è il punto di difesa o il punto di hold), `military_scout.lua` (gli scout come oggi, da soli). Ogni missione è una tabella con le stesse voci: l'opzione per `TacticTM` (considerazioni), quali unità accetta, `need` (forza che serve), scelta della meta, modo di movimento, quando è finita. Codice e numeri di oggi portati così come sono (`blobRisk`, `chooseDefence`, `HoldPoint`, scout).
3. **Famiglia `military`**: le opzioni `army:attack`, `army:defend`, `army:hold` di `TacticTM` diventano `military:attack`, `military:defense` (hold dentro), e i loro ingressi (`armyForce`, `attackRatio`, `defendRatio`) vanno nei file delle missioni; `TacticTM` tiene il motore dei punteggi e le quote di produzione. Le missioni registrano opzioni e ingressi prima che `TacticTM` costruisca le famiglie: se l'ordine dei moduli non lo permette, scrivi come l'hai risolto.
4. **Squadre** (al posto del gruppo per `mtype`), più d'una per `mtype`:
   - **forming** al rally (come oggi): un'unità nuova entra nella squadra in formazione del suo `mtype`; la squadra prova `Pick(squad, "military")` a ogni unità nuova; `Accept` se forza ≥ `need`; accettata, **diventa active** e le unità che arrivano dopo fanno una squadra nuova in formazione;
   - **active**: **tiene la meta** (niente `Keeps` né nuovo `Pick` in viaggio). Finisce solo per: missione finita (`over`), ritirata (`mustRetreat` come oggi), **timeout senza arrivo** (idle lontano dalla meta), **difesa urgente della base** (la minaccia sulla base oltre `URGENT_THREAT`, in cima: la squadra attiva più vicina che arriva alla base passa a defense);
   - **retreating**: MOVE al rally, poi si unisce alla squadra in formazione che è lì.
   - L'arrivo da `UnitIdle` come in T70. Per la defense l'arrivo **non** chiude la missione (il loop dei «defend» di T70 sparisce): finisce quando la minaccia dell'ancora scende sotto `DEFEND_THREAT` o quando il punto di hold si sposta.
5. **Timeout** (T72): ogni MOVE e FIGHT di squadra e di scout con timeout = frame + strada / velocità della più lenta × `TIMEOUT_FACTOR` (2) + `TIMEOUT_MARGIN` (300 frame), in cima. Togli `GOAL_FRAMES` e `SCOUT_FRAMES`.
6. **Righe** con `STATS` (`[SGO military]`): per ogni viaggio missione, unità, forza, arrivata sì/no, frame per 1000 elmo, perdite in viaggio, **come è finito** (over, ritirata, timeout, urgente); riepilogo ogni `STATS_FRAMES` (squadre per stato).
7. **Spec**: stati della squadra (forming → active → retreating → forming), meta tenuta in viaggio, fine per timeout e per urgenza, defense che non finisce all'arrivo, registrazione delle opzioni `military`.
8. **Partite** (nuova regola dell'utente: poche, mappe diverse, **8v8**): **2 partite su Supreme Isthmus**, 30 minuti, **8 SGO alleate contro 8 BARb easy** (fazioni a rotazione), la seconda con i lati scambiati; startscript `q_isthmus_8v8_a.txt` e `_b.txt`. Scrivi: le mappe da 16 partenze che hai in `~/.spring/maps` (nome dell'archivio), il **tempo reale** di una partita. Tabella: viaggi per missione, arrivati %, come sono finiti, kill e perdite in unità, esito e minuto.
9. Controlli soliti: `lx test` nei due ordini, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.

## Risultati

### T73a (agente locale, 10 dicembre 2026)

Modello: **Opus 5.5**. **Incompleto**: chiuso in anticipo per i token; partita b non letta.

**Fatto**: `9a099f6470` (solo rinomina con `git mv`, canale `militarytm`) e `f53e7df259` (squadre, missioni, timeout). File nuovi `military_move.lua`, `military_attack.lua`, `military_defense.lua`, `military_scout.lua`; startscript `q_isthmus_8v8_a.txt` / `_b.txt`.

- **Registrazione**: `TacticTM.AddOption` / `AddInput` (con lo stesso nome sostituiscono), chiamate dai file delle missioni al caricamento; `military_tm.lua` le include in fondo e `modules.lua` lo carica dopo `tactic_tm.lua`, quindi prima di ogni `Init`. Negli spec `sgo_team.load` include `military_tm.lua` dopo `tactic_tm.lua`. Famiglie create dalle opzioni.
- **Hold dentro defense**: una sola opzione `military:defense` = `any{ defend di prima, hold }`; per tenere il peso 0,5 dell'hold ho aggiunto a `TacticTM.Curve` un `ceiling` facoltativo (gli stessi punteggi di prima).
- **Scelte non scritte nel compito** (da verificare): (1) una squadra che prende la stessa ancora di defense **si unisce** alla squadra già lì (senza questo l'esercito si spezzava in squadre da 1–2 unità in hold e non attaccava mai); (2) all'hold, una volta arrivata, la squadra rifà `Pick` a ogni turno (lì aspetta un'opzione migliore); (3) fine «over» → nuovo `Pick` da dove si trova, altrimenti torna al rally; timeout → torna al rally; (4) urgenza: `URGENT_THREAT` 400 su `baseThreat`, una sola squadra alla volta, salta il controllo di `need`; (5) `need` minimo = `StaticTM:groundLeast()`; (6) `Force(nil)` = metallo della rete di movimento più forte (tutte le sue squadre); (7) `Release` di `TacticTM` cancella anche `FAILED`.
- **Limite del framework**: `loader/admission.lua` ammette **4 AI per tipo**: alla prima partita a erano partite solo 4 SGO su 8. Per le prove l'ho portato a 8 **solo in locale** (come dice il commento del file), poi rimesso a 4: non committato. Domanda: serve un compito «Shard …» per un limite più alto o configurabile?
- **Mappe da 16 partenze** in `~/.spring/maps` (conteggio di `startPos` in `mapinfo.lua`): 71 archivi, fra cui `supreme_isthmus_v2.1.sd7`, `all_that_glitters_v2.2.3.sd7`, `dworld_v4.sd7`, `the_tartar_steppe_v1.1.sd7`, `forge_v2.3.sd7`, `tabula_remake_1.5.1.sd7`, `melting_glacier_v1.1.2.sd7` (lista completa nel conteggio, rifacibile).
- **Tempo reale** di una partita 8v8 di 30 minuti a velocità massima: **438 s** (con 4 SGO: 134 s).

Partita **a** (8 SGO sulle partenze pari, Isthmus, 30 min; la b è girata ma **non è letta**):

| missione | viaggi | arrivati | frame / 1000 elmo | perdite in viaggio | come sono finiti |
|---|---|---|---|---|---|
| attack | 792 | 488 (61%) | 156 | 903 | over 637, ritirata 123, urgente 28, timeout 2, morte 2 |
| defense | 200 | 43 (21%) | 687 | 299 | over 167, ritirata 29, timeout 4 |
| hold | 282 | 109 (38%) | 698 | 21 | over 158, timeout 82, ritirata 21, urgente 21 |

Kill / perdite (unità, 8 SGO): 437 / 2127. Esito: nessun vincitore a 30 minuti. Gli arrivi in attacco salgono dal 9% di T71 al 61%. Da guardare: 792 viaggi sono tanti (frame / 1000 elmo 156 = viaggi brevi, forse attacchi ripetuti a blob vicini); 82 timeout dell'hold.

- Controlli: `lx test` 4212 ok, 0 falliti, 1 pending (un solo ordine, `--shuffle` non rifatto); StyLua, luacheck ok; EmmyLua nessun avviso sui file toccati; `run_engine_tests.sh` `RESULT: ok`. `STATS` torna `false`. Non fatti: seconda partita (lettura), `--shuffle`.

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

