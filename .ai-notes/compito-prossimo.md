### T74 — scatola nera, primi minuti (torri) prima e dopo, pulizia (Opus 5.5, impegno high)

*Perché opus alto*: lavoro lungo (2–3 ore) su più moduli e sul framework, da fare senza l'utente presente; le decisioni sono già prese (`decisioni.md`, 10 dicembre 2026; piano in `.ai-notes/attuatori.md`).

**Dopo T73b** (se T73b non è chiuso, chiudilo prima). Branch **`sgo1`** (parte 0 su **`shardST1`**, poi merge). Prima riga dei risultati: il modello usato. **Risultati corti**: tabelle e righe, niente racconto. Un commit per parte. STAI non si tocca. Se una parte si blocca, scrivi perché e passa alla successiva.

**0. Framework, limite delle AI per tipo** (`shardST1`, commit «Shard …», poi `git merge shardST1` in `sgo1`): `MAX_INSTANCES_PER_AI_TYPE` di `loader/admission.lua` da 4 a **16** (prove 8v8 e prove con tutte SGO sulle mappe da 16; utente: «metti il limite dove ti pare»); commento e spec aggiornati. Niente altro nel framework.

**1. Scatola nera** (debug scritti, regola dell'utente: «non debug visivi, ma debug scritti»).
- Un solo interruttore `DebugGM.BLACKBOX` (in cima a `debug_gm.lua`, **false nel commit**), letto dai moduli. Righe a formato fisso: `[SGO bb] frame team tipo chiave=valore …` (saranno anche le misure della taratura, `.ai-notes/taratura.md`).
- Tipi:
  - `hit` (`DamageAM`): nostra unità colpita: def, x, z, attaccante (def o `?`), danno. Al più una riga per unità ogni `BB_HIT_FRAMES` (in cima, 90) per non affogare il log;
  - `intruder` (`EnemyAM`): nemico visto la prima volta (in vista o al radar) in una zona nostra (`ZonesGM`), nella zona della base o entro `BB_NEAR` (in cima) da un nostro costruttore: def o `radar`, x, z, dove;
  - `lost`: nostra unità distrutta: def, classe (`mex`, `energy`, `builder`, `tower`, `army`, `other`), x, z, attaccante;
  - `response`: frame fra `intruder` e il primo danno che gli facciamo (o la sua morte per mano nostra); scrivi quale evento hai potuto usare;
  - `team`: ogni minuto, per **tutti** i team (anche BARb), dalle statistiche dell'engine (`Spring.GetTeamStatsHistory` o ciò che il lato sincronizzato può leggere: verifica): metallo prodotto e usato, unità uccise e perse, metallo dell'esercito se c'è.
- Script **`.ai-notes/tools/blackbox.py infolog`** → **una pagina per partita**: per ogni SGO minuto della prima torre, mex/energia/costruttori persi entro il minuto 10 (quanti e dove), intrusi entro il minuto 10 e quanti con risposta, risposta mediana in secondi, reddito al minuto 10 e 20 contro la media dei nemici, metallo ucciso/perso ai minuti 10, 20, 30, esito; in fondo una riga per tutta la partita.
- Spec per le righe (formato, classi, limite delle `hit`).

**2. Misura «prima»**: **2 partite 8v8 su DWorld** (archivio fra le mappe da 16 partenze elencate in T73a; se non c'è, la prima da 16 della lista), 8 SGO contro 8 BARb easy (fazioni a rotazione), 30 minuti, la seconda con i lati scambiati; startscript `s_dworld_8v8_a.txt` / `_b.txt` con `BLACKBOX` acceso solo in locale. Metti nei risultati la pagina dello script (corta) di ciascuna.

**3. Primi minuti, lato torri** (decisioni dell'utente del 10 dicembre 2026: «dove ne prendi 2 o 3 mettili», «se il costruttore va a fare un mex poi la deve fare una torre», «se hai un budget del 20% lo usi nel miglior posto, perdere mex all'inizio o energia è punitivo»):
- `StaticTM`: `TOWER_SPOTS` da 3 a **2**.
- `BuildersTM` (con `StaticTM` e `tactic_zones.lua`): il costruttore che fa i mex di un gruppo che vale una torre mette **la torre in coda dopo l'ultimo mex del gruppo** (la torre dai dati, come oggi `StaticTM`); niente se il gruppo ha già una torre nostra finita o in costruzione.
- `TacticTM`: `OPENING_SHARES` da `{ eco 0.5, defence 0, army 0.5 }` a **`{ eco 0.4, defence 0.2, army 0.4 }`**; la quota della difesa è **da spendere** (oggi «tetto, solo una guida»): sistema il commento e controlla che la curva di `defenceQuota` la faccia spendere fino al 20%. Togli la considerazione `advantage` dall'opzione `defence` (con il vantaggio niente torri: l'utente non lo vuole).
- `openings.lua`: il job `llt` (LLT della base) **subito dopo il lab e la prima energia**, non più dopo la nano, per chi lo fa oggi; la fine dell'apertura (nano + LLT) non cambia.
- Spec per ciascun punto.

**4. Misura «dopo»**: le stesse 2 partite (stessi startscript). **Tabella prima/dopo** per partita: minuto della prima torre (media delle SGO), mex ed energia persi entro il minuto 10, intrusi con risposta %, reddito al minuto 10, metallo ucciso/perso al 30, esito. Due righe di lettura.

**5. Pulizia** (revisione del coordinatore, 10 dicembre 2026):
- `zones_gm.lua`: `STATS` è rimasto **acceso** nel codice: false.
- `TacticTM:Keeps` non lo chiama più nessuno (le squadre tengono la meta): toglilo, con ciò che serve solo a lui. Le altre funzioni mai chiamate (`GridGM`, `MapGM`, `BuildGM`, `EcoAM:MetalZones`, `EconomyTM:History`, `players.lua: Events`, `tactic_zones: Phase`, `ZonesGM:Coasts`, `behaviourfactory: AddBehaviours`) **non toglierle**: elencale con una parola sul perché esistono (API, debug, futuro). `StaticAM:Entries` resta (servirà ai picchetti).
- **Convenzione `--@tune`** (approvata dall'utente): ogni costante numerica tarabile in cima ai file di SGO prende nel commento `--@tune min max` (es. `local EXIT = 0.8 --@tune 0.5 1.2`). Intervallo: di base metà–doppio del valore (interi arrotondati, quote e probabilità dentro 0–1), più stretto o più largo dove il significato lo chiede (scrivi i casi). **Non** si segnano: liste di dati, costanti dell'engine o del gioco, enumerazioni, interruttori. Commit a sé «SGO: @tune ranges». Nei risultati: quante segnate, quante saltate per tipo, i casi con intervallo non standard.

**6. Controlli** dopo ogni parte con codice: `lx test` nei due ordini e con `--shuffle`, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`. Push di `shardST1` e `sgo1`.
