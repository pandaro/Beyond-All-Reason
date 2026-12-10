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

### T73b + T74 — `MilitaryTM` (feriti, divisione, supporto, ancore), scatola nera, torri dei primi minuti prima e dopo, pulizia (Opus 5.5, impegno high)

*Perché opus alto*: lavoro lungo (3 ore o più) su più moduli e sul framework, **senza l'utente**.

**L'utente non c'è: non fare domande.** Quando c'è una scelta, prendi quella più coerente con `decisioni.md` (tema «Attuatori e combattimento», 9–10 dicembre 2026) e con il piano globale **`.ai-notes/attuatori.md`**, e scrivila nei risultati con il perché in una riga. Se una parte si blocca dopo un tentativo ragionevole, lasciala spenta o tornala indietro, scrivi perché e **passa alla successiva**. **Scrivi i risultati e pusha dopo ogni parte** (il coordinatore non lavora intanto), così il lavoro fatto resta anche se ti fermi. Se il tempo o i token non bastano, l'ordine di priorità è: 0, 1, 2, 4, 3, 5, 6, 7.

Branch **`sgo1`** (parte 0 su **`shardST1`**, poi merge). Prima riga dei risultati: il modello usato. **Risultati corti**: tabelle e righe, niente racconto. Un commit per parte («SGO …», «Shard …»). STAI non si tocca; il framework solo nella parte 0. La parte 0 di T73b (chiudere T73a) è fatta.

**0. Framework, limite delle AI per tipo** (`shardST1`, poi `git merge shardST1` in `sgo1`): `MAX_INSTANCES_PER_AI_TYPE` di `loader/admission.lua` da 4 a **16** (prove 8v8 e prove con sole SGO sulle mappe da 16; utente: «metti il limite dove ti pare»); commento e spec.

**1. `MilitaryTM`, il resto di T73b** (niente partite qui: le misura la parte 4):
- **Feriti** (micro livello 1): `MilitaryB:OwnerDamaged` → salute sotto `RETREAT_HEALTH` (0,5, il valore base di BARb `behaviour.json`) → l'unità esce dalla squadra e va con MOVE (timeout) alla **torretta nano nostra più vicina** (in PATROL ripara da sola), senza nano al rally; lista corta delle unità in riparazione guardata a turni; sopra `REPAIRED_HEALTH` (0,9) torna nella squadra in formazione del suo `mtype`.
- **Divisione per need**: all'`Accept`, le unità oltre `SPLIT` × `need` (1,5) restano in formazione (squadra nuova), prima le più economiche.
- **Supporto agganciato**: radar, jammer, scudo, targeting e antiaerea mobili (categorie di `ArmyGM`) non fanno squadra: si agganciano alla squadra attiva dello stesso `mtype` più vicina e la seguono (GUARD sul capo o FIGHT con la squadra: scegli tu). **Antiaerea nelle squadre d'attacco** (utente): solo se `StrategyAM` sa che c'è aria nemica **e** le squadre d'attacco hanno preso danni dall'aria, 1–2 per squadra (`AA_PER_ATTACK`). La produzione non si tocca.
- **Ancore della defense**: i punti tenuti di `StaticTM` più la zona della base (`ZonesGM:BaseZone`); le squadre di defense restano all'ancora e fanno FIGHT a evento quando un nemico entra in vista (`UnitEnteredLos`) entro `ANCHOR_RADIUS` dall'ancora, poi tornano all'ancora. Togli il `Pick` a ogni turno dell'hold (scelta (2) di T73a) se le ancore lo rendono inutile.
- `MilitaryTM:Update` passa oggi **tutte** le squadre a ogni chiamata: se il framework la chiama a ogni frame, passa a una squadra per turno (o al turno dello scheduler: guarda `MScheduler` in `shardai.lua`) e scrivi cosa hai fatto.
- Spec per ogni punto.

**2. Scatola nera** (utente: «non debug visivi, ma debug scritti»):
- Un solo interruttore `DebugGM.BLACKBOX` (in cima a `debug_gm.lua`, **false nel commit**). Righe a formato fisso `[SGO bb] frame team tipo chiave=valore …` (saranno anche le misure della taratura, `.ai-notes/taratura.md`):
  - `hit` (`DamageAM`): nostra unità colpita: def, x, z, attaccante (def o `?`), danno; al più una riga per unità ogni `BB_HIT_FRAMES` (90);
  - `intruder` (`EnemyAM`): nemico visto la prima volta (vista o radar) in una zona nostra (`ZonesGM`), nella zona della base o entro `BB_NEAR` da un nostro costruttore: def o `radar`, x, z, dove;
  - `lost`: nostra unità distrutta: def, classe (`mex`, `energy`, `builder`, `tower`, `army`, `other`), x, z, attaccante;
  - `response`: frame fra `intruder` e il primo danno che gli facciamo (o la sua morte per mano nostra): scrivi quale evento hai potuto usare;
  - `mission`: le righe dei viaggi di `MilitaryTM` (oggi `STATS`) nello stesso formato;
  - `team`: ogni minuto, per **tutti** i team (anche BARb), dalle statistiche dell'engine leggibili dal lato sincronizzato (verifica cosa si può): metallo prodotto e usato, unità uccise e perse, metallo dell'esercito se c'è.
- Script **`.ai-notes/tools/blackbox.py infolog`** → **una pagina per partita**: per ogni SGO minuto della prima torre, mex/energia/costruttori persi entro il minuto 10 (quanti e dove), intrusi entro il minuto 10 e quanti con risposta, risposta mediana in secondi, reddito al minuto 10 e 20 contro la media dei nemici, metallo ucciso/perso ai minuti 10, 20, 30, viaggi per missione e come sono finiti, feriti ritirati/tornati, esito; in fondo una riga per tutta la partita.
- Spec per le righe (formato, classi, limite delle `hit`).

**3. Diagnosi** (dalle righe della parte 4, prima partita): perché in T73a gli attacchi erano tanti e brevi (792, 156 frame / 1000 elmo, 903 perdite in viaggio) e perché i timeout dell'hold (82 e 38). Due righe ciascuno, con i numeri. **Non correggere**: è per il prossimo compito.

**4. Misura «prima»** (codice con le parti 0–2): **2 partite 8v8 su DWorld** (archivio fra le mappe da 16 partenze; se non c'è, la prima da 16 della tua lista), 8 SGO contro 8 BARb easy (fazioni a rotazione), 30 minuti, la seconda con i lati scambiati; startscript `s_dworld_8v8_a.txt` / `_b.txt`, `BLACKBOX` acceso solo in locale. Risultati: la pagina dello script di ciascuna (corta) e una tabella di T73b (feriti ritirati / tornati, squadre divise, supporti e antiaeree agganciati, viaggi per missione).

**5. Primi minuti, lato torri** (utente, 10 dicembre 2026: «dove ne prendi 2 o 3 mettili», «se il costruttore va a fare un mex poi la deve fare una torre», «se hai un budget del 20% lo usi nel miglior posto, perdere mex all'inizio o energia è punitivo»):
- `StaticTM`: `TOWER_SPOTS` da 3 a **2**.
- `BuildersTM` (con `StaticTM` e `tactic_zones.lua`): il costruttore che fa i mex di un gruppo che vale una torre mette **la torre in coda dopo l'ultimo mex del gruppo** (la torre dai dati, come `StaticTM` oggi); niente se il gruppo ha già una torre nostra finita o in costruzione.
- `TacticTM`: `OPENING_SHARES` da `{ eco 0.5, defence 0, army 0.5 }` a **`{ eco 0.4, defence 0.2, army 0.4 }`**; la quota della difesa è **da spendere** (oggi «tetto, solo una guida»): sistema il commento e controlla che `defenceQuota` la faccia spendere fino al 20%. **Togli** la considerazione `advantage` dall'opzione `defence`.
- `openings.lua`: il job `llt` (LLT della base) **subito dopo il lab e la prima energia**, non più dopo la nano; la fine dell'apertura (nano + LLT) non cambia.
- Spec per ciascun punto.

**6. Misura «dopo»**: le stesse 2 partite (stessi startscript). **Tabella prima/dopo** per partita: minuto della prima torre (media delle SGO), mex ed energia persi entro il minuto 10, intrusi con risposta %, reddito al minuto 10, metallo ucciso/perso al 30, esito. Due righe di lettura.

**7. Pulizia** (revisione del coordinatore, 10 dicembre 2026):
- `zones_gm.lua`: `STATS` è rimasto **acceso** nel codice: false.
- `TacticTM:Keeps` non lo chiama più nessuno: toglilo, con ciò che serve solo a lui. Le altre funzioni mai chiamate (`GridGM`, `MapGM`, `BuildGM`, `EcoAM:MetalZones`, `EconomyTM:History`, `players.lua: Events`, `tactic_zones: Phase`, `ZonesGM:Coasts`, `behaviourfactory: AddBehaviours`) **non toglierle**: elencale con una parola sul perché esistono. `StaticAM:Entries` resta (servirà ai picchetti).
- **Convenzione `--@tune`** (approvata dall'utente): ogni costante numerica tarabile in cima ai file di SGO prende nel commento `--@tune min max` (es. `local EXIT = 0.8 --@tune 0.5 1.2`). Intervallo di base metà–doppio del valore (interi arrotondati, quote e probabilità dentro 0–1), diverso dove il significato lo chiede. **Non** si segnano liste di dati, costanti dell'engine o del gioco, enumerazioni, interruttori. Commit a sé «SGO: @tune ranges». Risultati: quante segnate, quante saltate per tipo, i casi con intervallo non standard.

**Controlli** dopo ogni parte con codice: `lx test` nei due ordini e con `--shuffle`, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`. Push di `shardST1` e `sgo1`.

## Risultati

### T73b + T74 (agente locale, 10 dicembre 2026)

Modello: **Opus 5.5**.

**Parte 0** — `40bbee9256` su `shardST1` («Shard loader: limit of 16 AIs per type»), merge `bb5fc48c8d` in `sgo1`.
- `MAX_INSTANCES_PER_AI_TYPE` 4 → **16** (commento: tutte le partenze delle mappe più grandi). Spec: 17 squadre dello stesso tipo, la 17ª non parte (unsynced) e il relay rifiuta i suoi messaggi (synced).
- Controlli: `lx test` 2868 ok, 0 falliti, 1 pending (normale, `SPEC_ORDER=reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`.

**Parte 1** — `606eddc6a1` («SGO MilitaryTM: wounded, split, support, anchors»). File nuovi `military_squads.lua` (divisione, supporto), `military_repair.lua` (feriti).

| punto | cosa fa | scelta (perché) |
|---|---|---|
| feriti | `MilitaryB:OwnerDamaged` → sotto 0,5 esce dalla squadra, MOVE (timeout) a metà del raggio di costruzione della nano nostra più vicina, senza nano al rally; lista guardata a ogni turno: sopra 0,9 torna nella squadra in formazione | `NanosB` avvisa `MilitaryTM` delle sue torrette (`AddNano`/`RemoveNano`); **ferma senza salute guadagnata per 450 frame → torna non riparata** (al rally senza nano non c'è riparazione: senza questo resterebbe ferma per sempre); al rally e poi nasce una nano → ci va; ultima unità di una squadra che va a riparare: fine del viaggio `repair` |
| divisione | all'`Accept` restano in formazione le unità oltre 1,5 × need, prima le più economiche; nel join la squadra entra solo con ciò che manca alla squadra lì | limite = 1,5 × **max(need, un raider)** (scelta (5) di T73a anche per l'attacco: senza, un mex = 1 unità); il resto lontano dal rally torna al rally; **un blob che le squadre d'attacco già in viaggio coprono con 1,5 × need non si sceglie più** (senza, la divisione manda una fila di squadre da 2 sullo stesso blob, un turno dopo l'altro) |
| supporto | radar, jammer, targeting, antiaerea (categorie di `ArmyGM`) e chi ha uno scudo non fanno squadra: GUARD sul capo o sulla prima unità della squadra attiva più vicina; senza squadra al rally (una volta) | **GUARD** (segue e difende il capo senza ordini nuovi a ogni turno); «stesso `mtype`» → **che la raggiunge** (`armjeth` è `amp`, le squadre `bot`); antiaerea con un attacco solo con `StrategyAM:LastAir()` e un colpo d'aereo preso da una squadra d'attacco, al più `AA_PER_ATTACK` 2, altrimenti con le altre missioni. Nota: radar e jammer mobili disarmati non hanno uno scopo in `LotsGM` e non li produce nessuno (la produzione non si tocca): il codice c'è, in partita li vedremo solo con l'antiaerea |
| ancore | ancore = centro della base (con la minaccia del punto tenuto lì, se c'è) + punti tenuti di `StaticTM`; ognuna prende fino al suo need (minaccia, almeno un raider), la più minacciata per prima, poi la più vicina; FIGHT a evento (`UnitEnteredLos` del nostro ally team, non aerei né oggetti) entro `ANCHOR_RADIUS` 700 o, per la base, nella zona di `ZonesGM:BaseZone`; ritorno all'ancora all'arrivo (STEP_SHARE ferme lì) o al timeout | **tolto il `Pick` a ogni turno dell'hold** (scelta (2) di T73a): con le guarnigioni piccole il resto dell'esercito resta in formazione e prende l'attacco da lì; la guarnigione finisce quando l'ancora non c'è più |
| turni | `MilitaryTM` è già in `MScheduler` (`ai.lua`): un turno per giro dello scheduler (8 SGO: 9 moduli ally + 6 × 8 di team ≈ 57 frame), non a ogni frame | nessun cambio: tutte le squadre a ogni turno |

- Conseguenza da guardare nella parte 4: le squadre in formazione **stanno al rally** (le ancore piene non le prendono); prima stavano tutte all'hold. È il comportamento chiesto (divisione per need), ma cambia molto il gioco.
- Spec: 30 nuovi o riscritti in `military_tm_spec.lua` (divisione, join con divisione, blob preso, ancore, caccia, zona della base, timeout della caccia, supporto, antiaerea, feriti), anchors in `static_tm_spec.lua` (al posto di `HoldPoint`, tolta).
- Controlli: `lx test` 4231 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua: nessun avviso sui file toccati (solo i soliti hint «implicit self»); `run_engine_tests.sh` `RESULT: ok`; partita di prova di 4 minuti su DWorld 8v8: 8 SGO partite, nessun errore.

**Parte 2** — `5642f83fe5` («SGO: black box»). Interruttore `DebugGM.BLACKBOX` in cima a `debug_gm.lua` (**false** nel commit). Righe `[SGO bb] <frame> <team> <tipo> chiave=valore …`:

| tipo | chi | chiavi | scelta (perché) |
|---|---|---|---|
| `hit` | `DamageAM` | def, x, z, attacker (def o `?`), damage | ≤ 1 riga per unità ogni `BB_HIT_FRAMES` 90; solo team SGO |
| `lost` | `DamageAM:UnitDead` | def, class (mex, energy, builder, tower, army, other), x, z, where (base, zone, out), attacker, metal | attacker = ultimo che l'ha colpita (anche fra righe hit saltate); niente nanoframe né oggetti |
| `kill` | `DamageAM:UnitDead` | def, class, x, z, metal | **in più**: al team SGO che ha colpito per ultimo il nemico (serve al metallo ucciso dello script) |
| `intruder` | `EnemyAM` | unit, def (o `radar`), x, z, where (base, zone, builder) | la prima volta che il nemico è visto **o trovato** (giro ogni 30 frame dei nemici mobili) nella base, in una zona nostra (`TacticTM.OURS`) o entro `BB_NEAR` 600 da un nostro costruttore; una volta per unità e team; **non gli aerei** (la misura è la risposta a terra) |
| `response` | `EnemyAM:BBResponse` | unit, def, frames, by | evento usato: **il primo danno di qualunque team del nostro ally team** (`by=damage`); la morte per mano nostra viene sempre dopo un danno |
| `tower` | `TacticTM:UnitBuilt` | def, x, z, where | **in più**: per il minuto della prima torre |
| `mission` | `MilitaryTM:endTrip` | le chiavi della riga trip di `STATS` | stesso testo; `STATS` resta a parte |
| `military` | `MilitaryTM` ogni minuto | le chiavi del summary di `STATS` (contatori T73b compresi) | **in più**: feriti/divisione/supporto dello script |
| `team` | `DebugGM` ogni minuto, tutti i team tranne gaia | ally, ai, dead, metallo e energia prodotti/usati, metal_excess, units_killed/died, damage_dealt/received, army_metal | statistiche dell'engine (`GetTeamStatsHistory`); army_metal = unità costruite con scopo `army` di `LotsGM` |

- Script `.ai-notes/tools/blackbox.py <infolog>…`: per partita una tabella per team SGO (1ª torre, persi ≤ 10 per classe e dove, intrusi ≤ 10 e con risposta, risposta mediana, reddito 10/20 contro la media dei nemici, ucciso/perso 10/20/30, viaggi, feriti), una tabella delle missioni (somma), i contatori di `MilitaryTM`, una riga della partita. Esito da `GAME OVER`; senza, «aperta» con i team vivi per parte.
- Prova: partita DWorld a di 11 minuti con la scatola accesa: 2807 righe, nessun errore Lua, pagina completa.
- Spec: 12 nuovi (formati, classi, limite hit, dove, intrusi una volta, risposta una volta, righe team ogni minuto, mission/military).
- Controlli: `lx test` 4243 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso sui file toccati; `run_engine_tests.sh` `RESULT: ok`.

**Parte 4** — misura «prima» (codice delle parti 0–2, `BLACKBOX` acceso solo in locale): DWorld 8v8, 8 SGO contro 8 BARb easy, 30 minuti; a 283 s, b 235 s di tempo reale; nessun errore Lua. Pagine di `blackbox.py` (persi ≤10 = quanti (base/zona/fuori); ucciso/perso in metallo; reddito in metallo/s nel minuto prima):

#### Partita a (SGO a ovest): 30.0 minuti, team SGO 0 3 4 6 9 11 12 14

| team | 1ª torre (min) | persi ≤10: mex · energia · costr. (base/zona/fuori) | intrusi ≤10 (risposta) | risposta mediana s | reddito 10 (nemici) | reddito 20 (nemici) | ucciso/perso 10 | 20 | 30 | viaggi | feriti/riparati/non rip. |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | 11.1 | 4 (1/3/0) · 1 (1/0/0) · 4 (0/0/4) | 48 (48) | 45 | 25.0 (16.0) | 22.6 (21.3) | 1064/3009 | 2103/12018 | 4803/25224 | 759 | 63/8/3 |
| 3 | 4.9 | 3 (3/0/0) · 24 (24/0/0) · 3 (2/0/1) | 28 (27) | 23 | 4.7 (16.0) | 0.0 (21.3) | 1921/4929 | 2441/9642 | 2441/9642 | 140 | 37/4/3 |
| 4 | 6.2 | 1 (0/1/0) · 0 (0/0/0) · 3 (0/0/3) | 91 (60) | 30 | 17.2 (16.0) | 0.1 (21.3) | 982/710 | 5515/14539 | 5515/14539 | 138 | 71/3/4 |
| 6 | 5.6 | 0 (0/0/0) · 0 (0/0/0) · 2 (0/0/2) | 49 (28) | 34 | 16.5 (16.0) | 45.8 (21.3) | 0/280 | 1078/5328 | 6994/29049 | 292 | 188/28/20 |
| 9 | 3.2 | 0 (0/0/0) · 0 (0/0/0) · 3 (0/1/2) | 55 (53) | 30 | 23.9 (16.0) | 17.1 (21.3) | 0/480 | 6715/11743 | 12609/24973 | 419 | 284/72/0 |
| 11 | 4.5 | 0 (0/0/0) · 0 (0/0/0) · 4 (0/0/4) | 55 (45) | 28 | 24.5 (16.0) | 26.3 (21.3) | 43/710 | 5889/11896 | 14063/35167 | 451 | 379/74/6 |
| 12 | 3.4 | 6 (6/0/0) · 28 (28/0/0) · 3 (0/0/3) | 34 (34) | 26 | 3.4 (16.0) | 0.7 (21.3) | 1953/4083 | 3548/13719 | 3591/13779 | 202 | 43/0/7 |
| 14 | 4.2 | 10 (7/3/0) · 36 (36/0/0) · 5 (0/1/4) | 49 (48) | 35 | 2.0 (16.0) | 0.0 (21.3) | 1286/4548 | 1581/10246 | 1581/10246 | 95 | 43/1/10 |

| missione | viaggi | arrivati | come finiti |
|---|---|---|---|
| attack | 2168 | 793 | over 1169, retreat 887, repair 71, urgent 40, timeout 1 |
| hold | 219 | 89 | retreat 182, repair 13, over 13, urgent 10, timeout 1 |
| defense | 109 | 16 | retreat 63, over 43, repair 2, timeout 1 |

Contatori MilitaryTM (somma): wounded 1108, repaired 190, unrepaired 53, split 788, attached 308, aa_attack 130, chases 81

**Partita**: 1ª torre media 5.4 min (8/8 team); persi ≤10 24 (17/7/0) · 89 (89/0/0) · 27 (2/2/23); intrusi ≤10 409, con risposta 343 (84%); risposta mediana 31 s; reddito SGO 10 14.6 (nemici 16.0), 20 14.1 (nemici 21.3); ucciso/perso 10 7249/18749, 20 28870/89131, 30 51597/162619; esito aperta al minuto 30.0, vivi SGO 8/8, nemici 8/8


#### Partita b (SGO a est): 26.7 minuti, team SGO 1 2 5 7 8 10 13 15

| team | 1ª torre (min) | persi ≤10: mex · energia · costr. (base/zona/fuori) | intrusi ≤10 (risposta) | risposta mediana s | reddito 10 (nemici) | reddito 20 (nemici) | ucciso/perso 10 | 20 | 30 | viaggi | feriti/riparati/non rip. |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 3.1 | 2 (2/0/0) · 0 (0/0/0) · 5 (0/0/5) | 47 (43) | 44 | 13.2 (16.4) | 0.0 (23.9) | 324/1173 | 3377/12470 | 3377/12675 | 106 | 44/2/1 |
| 2 | 4.8 | 2 (0/1/1) · 0 (0/0/0) · 3 (0/2/1) | 47 (45) | 29 | 20.7 (16.4) | 23.1 (23.9) | 451/589 | 1937/7552 | 6706/29813 | 372 | 242/46/14 |
| 5 | 5.3 | 1 (0/1/0) · 0 (0/0/0) · 4 (0/0/4) | 41 (40) | 17 | 22.1 (16.4) | 8.7 (23.9) | 390/600 | 3953/12215 | 5538/27203 | 372 | 226/43/15 |
| 7 | 3.2 | 6 (6/0/0) · 20 (20/0/0) · 4 (1/0/3) | 46 (41) | 37 | 9.3 (16.4) | 0.0 (23.9) | 753/3282 | 3453/8737 | 3453/8882 | 26 | 26/4/2 |
| 8 | 5.1 | 2 (2/0/0) · 19 (19/0/0) · 5 (0/0/5) | 44 (44) | 24 | 13.9 (16.4) | 11.2 (23.9) | 431/2345 | 4917/14301 | 5747/16673 | 259 | 77/16/11 |
| 10 | 3.5 | 0 (0/0/0) · 0 (0/0/0) · 2 (0/0/2) | 24 (24) | 38 | 20.8 (16.4) | 4.9 (23.9) | 150/1060 | 863/15442 | 3495/20601 | 2749 | 100/12/3 |
| 13 | 6.0 | 6 (5/1/0) · 25 (25/0/0) · 6 (3/0/3) | 38 (38) | 49 | 0.1 (16.4) | 0.0 (23.9) | 1505/7849 | 1635/7966 | 1635/7966 | 60 | 23/1/3 |
| 15 | 3.4 | 3 (2/1/0) · 0 (0/0/0) · 12 (0/9/3) | 94 (84) | 77 | 18.7 (16.4) | 31.8 (23.9) | 379/2434 | 2562/11426 | 4987/25911 | 225 | 105/12/10 |

| missione | viaggi | arrivati | come finiti |
|---|---|---|---|
| attack | 3747 | 2533 | over 2759, retreat 884, repair 69, urgent 31, timeout 4 |
| hold | 288 | 120 | retreat 242, repair 33, urgent 7, over 6 |
| defense | 134 | 32 | over 79, retreat 55 |

Contatori MilitaryTM (somma): wounded 843, repaired 136, unrepaired 59, split 748, attached 29, aa_attack 4, chases 100

**Partita**: 1ª torre media 4.3 min (8/8 team); persi ≤10 22 (17/4/1) · 64 (64/0/0) · 41 (4/11/26); intrusi ≤10 381, con risposta 359 (94%); risposta mediana 34 s; reddito SGO 10 14.9 (nemici 16.4), 20 10.0 (nemici 23.9); ucciso/perso 10 4383/19332, 20 22697/90109, 30 34938/149724; esito persa al minuto 26.7

Tabella T73b (somma degli 8 SGO, ultima riga `military`):

| partita | feriti ritirati | tornati riparati / non riparati | squadre divise | supporti agganciati | antiaeree con un attacco | cacce delle guarnigioni | viaggi attack / hold / defense |
|---|---|---|---|---|---|---|---|
| a | 1108 | 190 / 53 | 788 | 308 | 130 | 81 | 2168 / 219 / 109 |
| b | 843 | 136 / 59 | 748 | 29 | 4 | 100 | 3747 / 288 / 134 |

- I feriti che tornano sono pochi (a 22%, b 23%): gli altri muoiono mentre vanno a riparare o restano feriti a fine partita.
- Perdite in viaggio = 0 in tutti i viaggi: un'unità sotto 0,5 esce dalla squadra come ferita prima di morire, quindi la misura di T73a (903) non è più confrontabile (scelta da rivedere: contare anche i feriti morti).

**Parte 3** — diagnosi (righe `mission` della partita a; non corretto):

| domanda | perché, con i numeri |
|---|---|
| attacchi tanti e brevi | 736 viaggi d'attacco su 2168 (34%) partono con il bersaglio già entro `REACHED` (350 elmo): l'unità è ferma lì al frame dopo (arrivo mediano 1 frame), `endsOnArrival` → «over» → `afterMission` rifà `Pick` dallo stesso posto e riprende lo stesso blob, con un FIGHT nuovo. Il giro va a eventi (`Idle`), non a turni: la squadra 29 del team 0 fa 259 viaggi, uno per frame (intervallo mediano fra due viaggi della stessa squadra: 2 frame), cioè un ordine a frame. |
| | Le squadre d'attacco sono piccole (unità per viaggio mediana 1; 1268 viaggi con una sola unità: limite di divisione 1,5 × max(need, un raider)) e i viaggi lunghi non arrivano: strada mediana 5698 elmo per i non arrivati contro 62 per gli arrivati; 887 finiscono in ritirata (`mustRetreat` in viaggio). |
| timeout dell'hold (T73a 82 e 38) | Dedotto dal codice di T73a: all'hold arrivato la squadra rifaceva `Pick` a ogni turno (scelta (2)); ogni `Pick` è un viaggio nuovo con un FIGHT verso un punto entro `REACHED` e un timeout di strada × 2 / velocità + 300 frame, cioè circa 300 frame; con FIGHT le unità ingaggiano e non sono ferme (idle) entro `REACHED` per `STEP_SHARE` → nessun arrivo in 10 s → timeout. |
| | Prova a contrario: con le ancore (parte 1, `Pick` dell'hold tolto) i timeout dell'hold sono 1 su 219 (a) e 0 su 288 (b); ora l'hold finisce in ritirata (a 182 su 219): le guarnigioni sono di 1 unità (mediana) e la minaccia all'ancora le supera. |

**Parte 5** — `d6b94b2400` («SGO: towers of the first minutes»).

| punto | fatto | scelta (perché) |
|---|---|---|
| `TOWER_SPOTS` | 3 → **2** | — |
| torre del gruppo | `BuildersTM:Ready` dopo un job `mex` ricorda il posto; al job dopo (`groupTower`, prima dell'apertura e dei ruoli) `StaticTM:GroupTower`: gruppo = gli spot entro la gittata a terra della torre (`CompositionTM:ChooseTower`) dal mex fatto; torre se sono ≥ 2, **tutti** con un nostro estrattore finito o in costruzione (quindi è l'ultimo del gruppo) e nessuna torre nostra (finita, in costruzione o in viaggio: `Planned`) copre il centro; posto `outpost` più vicino al centro, entro la gittata | gruppo dalla gittata del mex appena fatto (non dai punti di `ControlAM`: un gruppo per ogni mex, senza dati nuovi); **non dopo i mex di partenza** del comandante (altrimenti la torre arriva prima del lab; la base ha la sua LLT); uno spot solo promesso non conta: la torre la fa chi finisce l'ultimo |
| quote | `OPENING_SHARES` → eco 0,4, difesa 0,2, esercito 0,4 | `defenceQuota` (inversa 0,6 → 1,4): con obiettivo 0,2 l'opzione `defence` vale 1 fino al 12% speso, 0,5 al 20%, veto dal 28%: spende fino al 20% e oltre di poco (spec) |
| `advantage` | tolta dall'opzione `defence` | commento delle quote: la difesa è un obiettivo da spendere |
| apertura | job `llt` dopo `lab` nel passo di partenza del comandante (`startMex, startEnergy, lab, llt, energyUntilUp, assistLab`) | la fine (nano + LLT) non cambia; **conseguenza**: nella strada 3 l'apertura finisce con la nano, prima del secondo costruttore, che quindi non fa più i job del fronte (spec riscritto) |

- Spec: 3 nuovi (torre del gruppo, nessuna torre con spot mancante o promesso o con torre nostra, nessuna dopo i mex di partenza) e la curva di `defenceQuota`; riscritti quelli dell'apertura (LLT dopo il lab), delle quote, dell'`advantage` (non cambia più le torri) e di `TOWER_SPOTS`.
- Controlli: `lx test` 4247 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok; EmmyLua nessun avviso nuovo (resta quello vecchio di `tryFusion`, «unnecessary-if»); `run_engine_tests.sh` `RESULT: ok`.

**Parte 6** — misura «dopo» (codice fino alla parte 5, stessi startscript, `BLACKBOX` acceso solo in locale; a 327 s, b 286 s; nessun errore Lua):

| partita | 1ª torre (min, media SGO) | mex / energia persi ≤10 | intrusi con risposta | reddito al 10 (nemici) | metallo ucciso / perso al 30 | esito |
|---|---|---|---|---|---|---|
| a prima | 5,4 | 24 / 89 | 84% | 14,6 (16,0) | 51597 / 162619 | aperta |
| a dopo | 1,3 | 14 / 29 | 91% | 17,0 (15,1) | 56248 / 155654 | aperta |
| b prima | 4,3 | 22 / 64 | 94% | 14,9 (16,4) | 34938 / 149724 (al 26,7) | persa al 26,7 |
| b dopo | 1,5 | 12 / 29 | 90% | 17,9 (16,8) | 64248 / 197036 | aperta |

- Lettura: la LLT della base dopo il lab e le torri dei gruppi (59 e 43 torri contro 29 e 25) dimezzano le perdite dell'economia entro il minuto 10 (mex 46 → 26, energia 153 → 58) e portano il reddito sopra quello dei nemici (al 20: 21,8 e 25,9 contro 14,1 e 10,0); b non è più persa.
- Il combattimento non cambia: ucciso / perso al 30 resta circa 1 : 3 (0,36 e 0,33 contro 0,32 e 0,23), le risposte agli intrusi sono simili; una partita per lato e partite non deterministiche (seme dal GameID): differenze piccole sono rumore.

**Parte 7** — `da3c35b7b9` («SGO: cleanup: ZonesGM stats off, TacticTM:Keeps removed») e `192c8cf33b` («SGO: @tune ranges»).
- `zones_gm.lua` `STATS` → false (lo spec delle ancore leggeva la riga: ora legge `zonesgm.reach`). `TacticTM:Keeps` tolta; `COMMIT` resta (lo usa `Pick`); spec: tolti gli assert su `Keeps`, restano quelli su `Pick`.
- Funzioni mai chiamate (non tolte):

| funzioni | perché esistono |
|---|---|
| `GridGM`: `Flood`, `GetCell`, `GridToRawPos`, `PosToCell`, `PosToGrid`, `RawPosToCell`, `RingCells`, `isInMap` | API generale della griglia, ereditata da STAI |
| `MapGM`: `ComponentsIn`, `FinePasses`, `FineSlope`, `LinkedBy`, `PointIn` | API della griglia fine e delle componenti, per i percorsi (rinviati) |
| `BuildGM`: `Fits`, `Height`, `Snap` | la regola di costruzione dell'engine per un punto, per i piazzamenti fuori dalle celle |
| `EcoAM:MetalZones` | i gruppi di spot di un team con stato e minaccia, per chi espande |
| `EconomyTM:History` | la storia delle letture dell'economia, per chi la vuole leggere |
| `players.lua: Events` | lettura del bus degli eventi dei giocatori (lo usano solo gli spec) |
| `tactic_zones: Phase` | la fase dell'espansione (1 spot liberi nelle nostre zone, 2 NEXT) |
| `ZonesGM:Coasts` | le coste fra zone di terra e di mare, per le zone di mare |
| `behaviourfactory: AddBehaviours` | **è chiamata**: dal framework (`shard_runtime/unithandler.lua:49`), non da SGO |

- `--@tune`: **178 costanti segnate** (base metà–doppio, interi arrotondati, quote dentro 0–1); **saltate 49**: engine 21 (frame, byte, `MAX_VERSION`/`FAR` 2^24, quadrati e mappe dell'engine), gioco 2 (`MIN_DAMAGE`, `DEEP` di `movedefs`), enumerazioni/indici/codici/costanti di calcolo 12 (`PRIORITY`, `VULNERABILITY`, `KEY_STEP`, `EDGE`, `MIN_THREAT`…), debug/statistiche/scatola nera 14 (`STATS_FRAMES`, `BB_*`, `MAX_SHAPES`, `OLD` di `ScoutedAM` che è solo del disegno, `MAX_EVENTS`); più 4 assegnazioni multiple di enumerazioni e le liste di dati, non contate. `BIG_TIER` e `BIG_HELD`: il `---@type` passa alla riga sopra.
- Intervalli non standard (13): `SPLIT` 1–3, `CHOKE_SIDE` 1–2,2, `ECO_CLUSTER_GROWTH` 1,1–3 (sotto 1 il significato si rovescia); `RETREAT_HEALTH` 0,25–0,75 e `REPAIRED_HEALTH` 0,6–1 (uno sotto l'altro); `ROLE_SHARE` e `DRASTIC` 50–100 (punti di una bandiera, 100 al più); `SPOT_LINK` 363–1024 (non sotto la diagonale di una cella, dal suo commento); `BUILDERS_MAX` 4–10, `AA_PER_ATTACK` 1–2, `TOWER_SPOTS` 2–3, `FUSIONS_BEFORE_AFUS` 2–4 (dall'utente); `Toolbox.THREAT_EDGE` 0,5–1 (un peso).
- Controlli: `lx test` 4247 ok, 0 falliti, 1 pending (normale, `reverse`, `--shuffle`); StyLua, luacheck ok (tutti i file di SGO); EmmyLua nessun avviso nuovo; `run_engine_tests.sh` `RESULT: ok`; partita DWorld a di 3 minuti senza errori.

### T73a (agente locale, 10 dicembre 2026) — verificato dal coordinatore e chiuso (partita b e `--shuffle` aggiunti il 10 dicembre; scelte (1)–(7) accettate per ora; limite di 4 AI per tipo → T74, parte 0)

Modello: **Opus 5.5**. Chiuso in anticipo per i token; partita b e `--shuffle` aggiunti dopo.

**Fatto**: `9a099f6470` (solo rinomina con `git mv`, canale `militarytm`) e `f53e7df259` (squadre, missioni, timeout). File nuovi `military_move.lua`, `military_attack.lua`, `military_defense.lua`, `military_scout.lua`; startscript `q_isthmus_8v8_a.txt` / `_b.txt`.

- **Registrazione**: `TacticTM.AddOption` / `AddInput` (con lo stesso nome sostituiscono), chiamate dai file delle missioni al caricamento; `military_tm.lua` le include in fondo e `modules.lua` lo carica dopo `tactic_tm.lua`, quindi prima di ogni `Init`. Negli spec `sgo_team.load` include `military_tm.lua` dopo `tactic_tm.lua`. Famiglie create dalle opzioni.
- **Hold dentro defense**: una sola opzione `military:defense` = `any{ defend di prima, hold }`; per tenere il peso 0,5 dell'hold ho aggiunto a `TacticTM.Curve` un `ceiling` facoltativo (gli stessi punteggi di prima).
- **Scelte non scritte nel compito** (da verificare): (1) una squadra che prende la stessa ancora di defense **si unisce** alla squadra già lì (senza questo l'esercito si spezzava in squadre da 1–2 unità in hold e non attaccava mai); (2) all'hold, una volta arrivata, la squadra rifà `Pick` a ogni turno (lì aspetta un'opzione migliore); (3) fine «over» → nuovo `Pick` da dove si trova, altrimenti torna al rally; timeout → torna al rally; (4) urgenza: `URGENT_THREAT` 400 su `baseThreat`, una sola squadra alla volta, salta il controllo di `need`; (5) `need` minimo = `StaticTM:groundLeast()`; (6) `Force(nil)` = metallo della rete di movimento più forte (tutte le sue squadre); (7) `Release` di `TacticTM` cancella anche `FAILED`.
- **Limite del framework**: `loader/admission.lua` ammette **4 AI per tipo**: alla prima partita a erano partite solo 4 SGO su 8. Per le prove l'ho portato a 8 **solo in locale** (come dice il commento del file), poi rimesso a 4: non committato. Domanda: serve un compito «Shard …» per un limite più alto o configurabile?
- **Mappe da 16 partenze** in `~/.spring/maps` (conteggio di `startPos` in `mapinfo.lua`): 71 archivi, fra cui `supreme_isthmus_v2.1.sd7`, `all_that_glitters_v2.2.3.sd7`, `dworld_v4.sd7`, `the_tartar_steppe_v1.1.sd7`, `forge_v2.3.sd7`, `tabula_remake_1.5.1.sd7`, `melting_glacier_v1.1.2.sd7` (lista completa nel conteggio, rifacibile).
- **Tempo reale** di una partita 8v8 di 30 minuti a velocità massima: **438 s** (con 4 SGO: 134 s).

Partite su Isthmus, 30 minuti, 8 SGO contro 8 BARb easy: **a** SGO sulle partenze pari, **b** sulle dispari (fazioni a rotazione).

| missione | viaggi | arrivati | frame / 1000 elmo | perdite in viaggio | come sono finiti |
|---|---|---|---|---|---|
| a: attack | 792 | 488 (61%) | 156 | 903 | over 637, ritirata 123, urgente 28, timeout 2, morte 2 |
| a: defense | 200 | 43 (21%) | 687 | 299 | over 167, ritirata 29, timeout 4 |
| a: hold | 282 | 109 (38%) | 698 | 21 | over 158, timeout 82, ritirata 21, urgente 21 |
| b: attack | 444 | 119 (26%) | 250 | 683 | over 243, ritirata 157, urgente 36, morte 7, timeout 1 |
| b: defense | 173 | 28 (16%) | 1037 | 200 | over 132, ritirata 30, timeout 11 |
| b: hold | 252 | 125 (49%) | 471 | 34 | over 168, timeout 38, ritirata 24, urgente 21, morte 1 |

Kill / perdite (unità, 8 SGO): a 437 / 2127, b 375 / 1756. Esito: nessun vincitore a 30 minuti in tutte e due. Gli arrivi in attacco salgono dal 9% di T71 al 61% (a) e 26% (b): il lato conta molto. Da guardare: molti viaggi (frame / 1000 elmo bassi = viaggi brevi, forse attacchi ripetuti a blob vicini); i timeout dell'hold (82 in a, 38 in b). Tempo reale: a 438 s, b 336 s. La correzione di `idleSerial` (un'unità che entra in una squadra non porta l'idle della vecchia) è arrivata dopo la prima prova a 4 SGO: c'è in a e in b.

- Controlli: `lx test` 4212 ok, 0 falliti, 1 pending, anche con `--shuffle`; StyLua, luacheck ok; EmmyLua nessun avviso sui file toccati; `run_engine_tests.sh` `RESULT: ok`. `STATS` torna `false`.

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

