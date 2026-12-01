# Passaggio di chat del coordinatore

**Dal 26 novembre 2026: un solo coordinatore, un solo branch, `shardST1`** (unione di `shard/fase1` e `stai/porting`, che restano come archivio e non si aggiornano più). Dove le note vecchie dicono `shard/fase1` o `stai/porting`, leggi `shardST1`. Push: `git -c push.negotiate=true push origin shardST1`.

Questo file serve a riprendere il lavoro in una chat nuova di claude.ai senza perdere niente. Va letto per intero prima di fare qualunque cosa. Le note di `.ai-notes/stai/` sono archivio del porting: si leggono solo se serve un dettaglio di un compito passato (S1–S27), salvo lo stile di STAI e `codice-tolto.md`, che valgono ancora (§3).

Messaggio d'avvio per la chat nuova: lo dà l'utente (l'ultimo, del 30 novembre 2026, è nella risposta finale del coordinatore di quel giorno). In breve: verificare prima gli accessi (repo su GitHub con `add_repo`, cartella `~/.spring` sul PC), poi leggere questo file per intero, `handoff.md` e la memoria, poi lo stato git.

## 1. Chi siamo e come lavoriamo

- **Utente**: pandaro (bio), autore di STAI, usa Shard da più di dieci anni. Scrive in italiano; si risponde in italiano.
- **Coordinatore** (tu, chat su claude.ai, Opus 5.5): **uno solo** per framework e STAI (dal 26 novembre 2026 non c'è più la chat separata del porting). Legge, verifica, riassume, scrive i compiti, tiene aggiornati il documento di progetto e la guida. Non scrive codice del gioco; committa solo le note.
- **Esecutore** (Claude Code nell'editor VSCodium sulla macchina Linux dell'utente, Ubuntu 24.04): esegue i compiti, i test e le partite headless.
- **Canale**: git, branch `shardST1`. Il compito sta in `.ai-notes/handoff.md` (sezione «Compito attuale»); l'esecutore scrive lì i risultati (sezione «Risultati», intestazione `### T<n> (agente locale, <data>)`).
- **Numerazione unica**: i compiti proseguono da T20 (framework e STAI insieme). S1–S27 sono del porting, in archivio.

**Ciclo di ogni compito**

1. Il coordinatore propone il compito in chat, in breve, con il motivo, l'**impegno** (low, medium, high, extra, max) e il **modello** dell'esecutore (Haiku 5.5, Sonnet 5.5, Opus 5.5).
2. L'utente approva o corregge. **Niente compito scritto, commit, push o cambio di decisioni senza il suo ok.** Framework e STAI si toccano solo con il suo ok. Il coordinatore può leggere, verificare, riassumere e registrare risultati misurati senza chiedere.
3. Il coordinatore scrive il compito in `handoff.md` (sostituendo il precedente in «Compito attuale»; impegno e modello nella prima riga), committa e fa push, poi dice con queste parole: **«T<n> pronto, assegna impegno <x>»**.
4. L'utente scrive `/clear` all'esecutore, imposta modello e impegno, e gli dice solo **«esegui»**: l'esecutore sa cosa leggere.
5. L'utente dice «fatto»; il coordinatore fa `git pull`, legge i risultati, controlla a campione i diff, segna l'intestazione come `— verificato dal coordinatore` (commit e push), riassume all'utente e dice **«concluso»**.
6. Con **«go next»** si passa al compito successivo.

**Regole del coordinatore (utente, 30 novembre 2026)**
- **Mai pushare mentre l'esecutore lavora**: si aspetta il suo «fatto».
- **A ogni chat nuova, verificare prima gli accessi** (repo su GitHub con `add_repo`, cartella `~/.spring` sul PC dell'utente) per sapere se si può lavorare direttamente: committare e pushare le note dal clone, non dal PC dell'utente.

**Push**: il token di `gh` sta nel portachiavi di sistema; dentro VSCodium l'esecutore a volte non lo legge e compare una richiesta di password. In quel caso l'utente chiude la finestra e fa push dal terminale (`git push origin shardST1`), oppure apre VSCodium dal terminale (`codium .`). Non salvare il token in chiaro.

## 2. Regole dell'utente (da rispettare sempre)

- **Lavoro sul framework**; **STAI si tocca il meno possibile**, solo il minimo indispensabile. `Shard/` è l'**AI di esempio**, allineata al framework, su cui si provano i pezzi nuovi.
- **Fedeltà a Shard**: struttura, stile, nomi, firme dei callback. Ogni scostamento va motivato.
- **Preferisce le cose esplicite ai default** (per esempio `Scope()` obbligatorio).
- **Stile**: funzioni piccole e riutilizzabili, composte in funzioni più grandi («macro») che si leggono come passi. Codice **ordinato**, non solo funzionante.
- **Tutto ciò che va nel repository è in inglese** (commit, commenti, nomi, log, test, documentazione). Le note in `.ai-notes/` sono in italiano.
- **Errori**: un errore di caricamento o di `Init` fa cadere quell'AI, mai la battle; un errore **durante la partita** si scrive e l'AI **va avanti** (servono per vedere e correggere più errori). Niente `/luarules reload`.
- **Scheduler senza budget di tempo**: un turno per frame. Il framework offre basi semplici; chi vuole altro se lo scrive.
- Le **richieste di percorso** (`Spring.RequestPath`) sono rinviate: non progettarle senza chiedere.
- **Prima la struttura globale, poi i miglioramenti locali.**
- Non riscrivere da capo: si parte dal codice esistente e si riordina.
- La segnalazione a BAR del test runner rotto la fa l'utente se e quando vuole.
- Risposte: semplici, intuitive, in italiano; quando chiede «come a mia nonna», niente gergo.

Le decisioni tecniche numerate (ambiti, host, relay, ordini, consegna, scheduler, elezione, percezione, metal spot, soglie) sono in `CLAUDE.local.md` («Decisioni da rispettare»): l'utente ne tiene una copia in `~/.spring/games/BAR.sdd/CLAUDE.local.md`; quando cambia una decisione il coordinatore aggiorna anche quel file e lo manda all'utente. Aggiornato il 28 novembre 2026 (protocollo su `shardST1`, compiti T<n>): se l'utente non l'ha ancora sostituito, la riga «Protocollo di lavoro» della sua copia punta ancora a `stai/porting`.

## 3. Dove sta ogni cosa

| Cosa | Dove |
| --- | --- |
| Repository | fork `pandaro/Beyond-All-Reason`, branch di lavoro **`shardST1`**. Mai push su master, niente PR, niente force push. `shard/fase1` e `stai/porting`: archivio. Il branch pulito per BAR si prepara a parte (vedi «Da fare»). |
| Stile di STAI (vale ancora) | `.ai-notes/stai/nuovo-stai.md` §7: da leggere prima di ogni compito che tocca STAI |
| Codice tolto da STAI (vale ancora) | `.ai-notes/stai/codice-tolto.md`: ogni compito su STAI che toglie codice lo scrive lì |
| Archivio del porting | `.ai-notes/stai/coordinatore.md`, `.ai-notes/stai/handoff.md` (S1–S27), il resto di `nuovo-stai.md` |
| Documento di progetto (proposta) | Claude Docs, progetto `5f85f536-af2f-4d89-8d7a-749ef0ff1806`, scheda `44b061b0-261b`, nodo `49784d75-2d21` (link: https://claude.ai/artifact/Co9UCbusct3QXgD2HdpyZF). Copia esportata in `.ai-notes/proposta-architettura.md` (da riesportare quando cambia). |
| Compiti e risultati | `.ai-notes/handoff.md` |
| Guida in inglese (bozza) | `.ai-notes/drafts/README.md`, aggiornata dal coordinatore a ogni compito; alla fine va in `luarules/gadgets/ai/README.md` |
| Mappa del loader | `.ai-notes/drafts/mappa-shardailoader.md` |
| Strumenti di prova | `.ai-notes/tools/` (`run_engine_tests.sh`, `run_engine_game.sh`, gadget di controllo, `startscripts/`) |
| Codice rimosso da BAR | `git show 3ad8f3fb^:<percorso>` (commit di rimozione 19 giugno 2026, PR #8004) |
| Istruzioni dell'esecutore | `CLAUDE.local.md` (non committato) |

In `.ai-notes/` sono tracciati solo `handoff.md`, `proposta-architettura.md`, `coordinatore.md`, `drafts/` e `tools/`, aggiunti con `git add -f`. Tutta `.ai-notes/` va tolta prima di una PR verso BAR.

**Commit del coordinatore**: messaggio in inglese, chiuso da

```
Co-Authored-By: <modello in uso> <noreply@anthropic.com>
Claude-Session: <link della sessione>
```

(usa le righe di attribuzione che il sistema ti indica nella chat nuova). Push con `git -c push.negotiate=true push origin shardST1`.

## 4. Il framework oggi

**Struttura**

- `luarules/gadgets/ShardAILoader.lua` (circa 300 righe): ricerca dei team AI e call-in dell'engine, ognuno una «macro» di poche righe.
- `luarules/gadgets/ai/shard_runtime/loader/`: un file per compito, ognuno restituisce una tabella, nessun globale.
  - synced: `hosts.lua` (host per ally team, successore), `relay.lua` (controllo e consegna degli ordini); `admission.lua` (quali team AI partono, letto anche dall'unsynced);
  - unsynced: `types.lua` (runtime, tipi di AI, oggetti, seme, fallimenti), `lifecycle.lua` (avvio, arresto, catch-up, cambio di host, invio ordini), `delivery.lua` (chiamate protette, elenco errori, consegna degli eventi), `unitregistry.lua` (tabelle di unità provvisorie, unità morte), `memstats.lua` (memoria per frame), `scheduler.lua` (turni).
- `shard_runtime/`: classi (`AIBase`, `ShardAI`, `ShardAlly`, `ShardGlobal`, `Module`, `Behaviour`, `Unit`), `ordercodec.lua`, `spring_lua/` (API vera, `outbox.lua`), `shard_null/` (API finta per i test).
- `shard_runtime/perceptionhandler.lua` e `shard_runtime/tablepool.lua`: moduli offerti, non obbligatori.
- `Shard/`: AI di esempio, classe `ShardBasic` (nome proposto, non ancora confermato dall'utente). `STAI/`: l'AI dell'utente.

**Cosa fa**

- Tre ambiti con `Scope()` obbligatorio: `"team"`, `"ally"`, `"global"`; dipendenze solo verso l'alto.
- Include per tipo di AI con ambiente proprio e cache (ogni file gira una volta per tipo).
- AI solo nell'unsynced del client host; un host per ally team (`aiHostPlayer`), successore deterministico.
- Ordini: `game:GiveOrder(id, cmd, params, options, method)` con i codici di STAI, coda per AI, messaggio binario (formato v1), al massimo 20 ordini per messaggio (`MAX_ORDERS_PER_MESSAGE` in `ordercodec.lua`; una chiamata con più di 20 ordini è rifiutata intera), un messaggio per frame. Relay synced con tutti i controlli (mittente, seq, frame, limiti, team delle unità).
- Eventi solo ai moduli che li ridefiniscono, ordine global → ally → team.
- Scheduler di base: con `MScheduler` nella classe, i moduli elencati a turni (un turno per frame); gli altri a ogni frame; senza liste, tutti a ogni frame. STAI tiene il suo `SchedulerHST`.
- Errori: elenco per messaggio, riepilogo a fine partita. Unità morte tenute 900 frame; ID riciclati e ID mai esistiti gestiti.
- Misura della memoria per frame: interruttore nel codice (`loader/memstats.lua`); niente più `/set ShardMemStats` né springsettings. Timer `[Shard timer]`: interruttore in `loader/timers.lua`.

**Numeri di riferimento** (STAI contro SimpleAI, 15 minuti, Comet Catcher Remake 1.8): circa 180–200 unità STAI, 30–38 mex, circa 4.000 messaggi e 12.000–17.000 ordini, una decina rifiutati (unità morte nel frattempo); memoria 0,2–0,8 KB per frame in media, heap 13–15 MB.

## 5. Compiti

| Compito | Stato |
| --- | --- |
| T1–T2b | recupero, pulizia, include per tipo con cache, StyLua |
| T3–T3b | ambiti, `ShardAlly`, `ShardGlobal`, difetti vecchi |
| T4 | codifica degli ordini e outbox |
| T5a–T5c | loader: relay synced, lato unsynced, STAI in partita |
| T6–T6b | errori contenuti, unità morte, memoria per frame, elenco errori, ID riciclati |
| T7–T7b | loader diviso in file per compito |
| T8 | Shard come AI di esempio (gioca, ma debole) |
| T10 | consegna mirata, unità `nil`, ramo `shard_null` |
| T9 | scheduler di base (EmmyLua e StyLua 2.5.2 da rifare: in T11) |
| T11 | strumenti fissati in `~/.local/bin`, elezione dei behaviour (solo priorità > 0) con `legacyElection` per STAI, turni dei behaviour (`BScheduler`) |
| T12 | percezione come modulo del framework (`shard_runtime/perceptionhandler.lua`, ambito `"ally"`), usato da `AttackHandler` di Shard; tolti `Perception()` e `omniscient` |
| T13 | `shard_null` crea anche gli oggetti d'alleanza e globale, prepara global → ally → team |
| T14 | rete di sicurezza della GC rimessa (in `memstats.lua`, stessi valori, ogni 121 frame); `MAX_INSTANCES_PER_AI_TYPE = 2` (per client; per partita da T16) |
| T15 | `collect` d'avvio rimessa; `MAX_ORDERS_PER_MESSAGE` unico in `ordercodec.lua`; `shard_runtime/tablepool.lua` |
| T16 | `maxInstances` per partita (`loader/admission.lua`, primi 2 team per tipo, per ID; il relay rifiuta gli esclusi); 20 ordini per messaggio |
| T17–T19 | timer `[Shard timer]`, campo `kb=`, ricerca del posto di `BuildingsHST` (T19 chiuso a metà) |
| T20 | `game:GetTeamStats` e `loader/teamstats.lua` (`SHARD_TEAM_STATS`, spento): una riga `[Shard stats]` al minuto per ogni team, riepilogo una volta; campione dell'engine ogni 450 frame (15 s), l'ultimo è vivo |
| T21 | verificato (30 novembre): `MAX_INSTANCES_PER_AI_TYPE = 4` e `SHARD_TEAM_STATS` acceso nel codice; `Unit:UnitDead` (errore in un `OwnerDead`, unità morta che riceve eventi) con debug e chiamate protette **temporanee** |
| T22 | verificato (30 novembre): limite dell'engine 65.528 byte per messaggio Lua (oltre: errore Lua, niente parte); caso peggiore del codec 30.816 byte, passa identico; `MAX_UNITS = 32000`, `65535` mai un'unità; banda del server per l'host: picco 32 KiB per giro, poi i pacchetti aspettano (quota di tutte le AI dell'host). Consiglio dell'esecutore: tenere `65535`. **Deciso: si tiene `65535`** |
| T23 | verificato (30 novembre): `run_engine_game.sh` in diretta (`-T`, `-a`, `-g`), riepilogo con vincitore e minuto, il gadget chiude l'engine a `GameOver`; startscript `f_stai_vs_barb.txt` (1v1) e `g_2stai_vs_2barb.txt` (2v2). Partita F: vince BARb al minuto 39,6 |
| T24 | verificato (30 novembre): `shard_runtime/unithandler.lua` (Unit solo per il proprio team, eventi solo all'unità interessata, unità `destroyed` mai ricreate); Shard lo usa (lista `inactive` nella sua factory); `UnitHST = class(UnitHandler)` con la sola cache delle posizioni. In più `spring_lua/shard.lua`: un'unità che muore resta quella segnata `destroyed` finché l'engine la dà per morta (confermato dall'utente, 30 novembre). Ipotesi del coordinatore su `RaidHST` non riprodotta. Partita F: vince BARb al minuto 36,2; `UnitHandler` `sum` 3.522 ms (T23: 9.439) |
| T25 | verificato (30 novembre): codice morto e duplicati tolti nel framework (`tracy`, `logRAM`, doppie `IsActive`/`Repair`/`CanCloak`); `GetUnitCommands(0)` spiegato; EmmyLua del framework a 0 errori e 0 warning (errori del repository da 19 a 15); `getUnitsInCylinder` non passa più il globale `team`; `Build` non scrive più il globale `timeout`. Partita F: nessun vincitore al tetto, 0 errori |
| T26 | verificato (30 novembre): CI di BAR in locale (base `50bd47b34f`). Framework pulito in tutti e cinque i controlli (corretti gli ultimi punti di EmmyLua; `AreaRepair`/`RestoreTerrain` senza la riga con il globale `unit`). Spec passano nei due ordini; runner di BAR 24 su 24. Restano fuori dal framework: vedi «Da fare» punti 13 e 14 |

**Stato (28 novembre 2026)**: tutto su `shardST1`. Framework T1–T20 verificati (T17 timer `[Shard timer]`, T18 campo `kb=`, T20 righe `[Shard stats]`); `ShardMemStats` acceso da codice, `SHARD_TEAM_STATS` spento. Porting di STAI chiuso (S1–S27). T19 chiuso a metà e tenuto nel codice. **Nessun compito in corso; il prossimo sarà T21** (candidato: crash di `RaidHST`, «Da fare» punto 6). Domande aperte all'utente: T21 subito o dopo il rifacimento; `AttackHST` dentro il rifacimento del combattimento; criterio per «battere Barb».

**Stato a fine giornata (30 novembre 2026), per il prossimo coordinatore**: framework T1–T26 verificati; **il lavoro sul framework previsto è chiuso** (T21 `UnitDead` robusto con debug, T22 limiti dell'engine e `65535` tenuto, T23 output in diretta e startscript con Barb, T24 `UnitHandler` nel runtime, T25 pulizia, T26 CI di BAR pulita per il framework). Documento di progetto riesportato, guida aggiornata a T24. **Nessun compito in corso; il prossimo, T27, è su STAI** e lo si decide con l'utente (primo candidato: il rifacimento di `BuildingsHST`/`BuildersBST`, da decidere se da `shardST2` o da zero su `shardST1`). Tutto il rapporto con BAR e lo Shard di esempio sono in attesa (vedi «Piano deciso dall'utente»).

**Stato (30 novembre 2026, inizio giornata)**: copia di lavoro riportata su `shardST1`. `shardST2` resta un branch sperimentale fuori dalla linea principale (vedi «Da fare» punto 7). Il framework si sistema un passo alla volta: **T21 verificato** (sopra; partita di prova 2 STAI contro 2 BARb, 30 minuti: zero righe `[Shard debug]`, nessun errore di `RaidHST`, STAI annientata al minuto 27; la modifica locale di `maphst.lua` chiama `buildT3`, che non esiste, e rompe `MapHST:Init`). Il crash di `RaidHST` («Da fare» punto 6a) aspetta T21, perché dipende anche da `OwnerDead`.

**SGO, la AI nuova (decisioni dell'utente, 30 novembre 2026, sera)**

STAI non si rifà sul posto: si scrive una AI nuova, **SGO** (Shard Grid Overview), partendo dalla fondazione. Il lavoro sta sul branch **`sgo1`** (creato da `shardST1`); `shardST1` resta il branch del framework e di STAI. Numerazione: le fasi di SGO si chiamano **SGO0, SGO1, …** (i compiti dell'esecutore restano T<n>).

- **STAI non si tocca**: resta com'è, avversaria e linea di base. Il codice utile (`gridhst`, `maphst`, `armyhst`, `toolbox`, `tablepool`…) si copia in `SGO/` e si riscrive. Niente migrazione dei ~20 file di STAI che usano Grid e Map.
- **Cartella e registrazione**: `luarules/gadgets/ai/SGO/` (con il suo `boot.lua`), una voce in `luaai.lua`.
- **Regole di lavoro per SGO** (sostituiscono quelle di STAI): non serve che SGO sia giocabile dopo ogni compito; non vale «non riscrivere da capo»; il codice vecchio non si tiene per forza (`.backup` o un branch, niente doppioni dentro `SGO/`). Lo stile di STAI (`nuovo-stai.md` §7) resta: funzioni piccole e riusabili composte in «macro», semplicità ed efficienza, codice nello stile dell'utente.
- **Suffissi** (ambito + tipo): modulo di team `_tm`, di alleanza `_am`, globale `_gm`; behaviour `_b` (senza ambito: `Scope()` esiste solo nei `Module`). Librerie e dati (`toolbox`, `tablepool`, liste) senza suffisso. File `builders_b.lua`, `buildings_tm.lua`, `grid_gm.lua`; classe `BuildersB`, `BuildingsTM`, `GridGM`; `internalName` tutto minuscolo (`buildersb`, `buildingstm`, `gridgm`), perché è la chiave in `self.ai.<internalName>`.
- **Roadmap (la proposta del coordinatore, scelta dall'utente)**:
  0. **SGO0**: banco di prova e linea di base (STAI contro Barb). **Saltata** (utente, 30 novembre 2026): si parte dalla fondazione, T27; la linea di base si può fare più avanti.
  1. Grid: le primitive (flood fill unico e iterativo, vicini precalcolati, area e anello, propagazione con decadimento, layer sparso e denso).
  2. Catalogo delle griglie (solo progetto): le domande dell'overview, le griglie che servono, una scheda per ognuna (contenuto, ambito, ritmo di aggiornamento, chi la usa).
  3. Griglie statiche (terreno, reti di movimento, costruibilità, strozzature a parte).
  4. ArmyHST (anche Legion), poi le griglie dinamiche (nemico, nostro e alleato, scoutato, danni).
  5. Griglie derivate (pericolo, controllo e territorio, zone d'economia, blob, punti di controllo).
  6. Overview, il pianificatore.
  7. Moduli e behaviour, uno alla volta (builder, rez, scout, raid, attacker, difesa, bomber), dopo ognuno il pool di prove contro la linea di base.
- **Decisioni su `GridGM` (T27, 30 novembre 2026)**: connettività di default a 8; `Spread` solo sul layer denso; `GetCell` prende l'indice della cella (T28); prova d'avvio di SGO con `shard_null` quando avrà dei moduli.
- **Decisioni su `MapGM` (T28, 30 novembre 2026)**: costruibilità in acqua in un secondo layer `BUILDABLE_SUB` (lab sommerso); ai bordi della mappa la frazione conta solo i punti in cui la sagoma sta nella mappa (per ora); gruppi di spot per distanza fra gli spot, non per celle adiacenti (servono a punti di controllo, espansione, difesa e bersagli); le reti di una cella restano.
- T30 scritto in `handoff.md` (30 novembre 2026). **Verificato** (30 novembre, chat successiva): `BUILDABLE_SUB` (`armshltxuw`), bordi con `keepInMap`, gruppi di spot per distanza a catena con `SPOT_LINK = 512` (sotto i 363 della diagonale due spot della stessa cella possono finire in gruppi diversi; su Comet da 640 la catena prende mezza mappa), debug: `BUILDABLE` canale 2, `BUILDABLE_SUB` canale 3, reti 4–10 (il 10, rete aerea, non si seleziona con i tasti del widget). `MapGM` Init: Comet 37–40 ms, Isthmus 103–105 ms (+25 ms dal secondo layer, una volta nel frame 0). Non rifatti: ordine inverso di `lx test` e prove di mutazione; `luacheck` non è installato sulla macchina dell'utente (usata una copia temporanea). Domanda aperta: mappe di metallo (`simplifyMetals` tiene uno spot ogni 512 elmo, uguale a `SPOT_LINK`: rischio di un solo gruppo enorme).
- **Decisioni dell'utente sulle domande di T29 (30 novembre 2026)**, tutte come proposto dal coordinatore: (1) siluri: niente quarto strato; la minaccia S dei siluri va anche in G solo sulle celle d'acqua (profondità > 0): regola delle griglie di minaccia (fase 5), `ArmyGM` non cambia; (2) strato X degli anfibi tenuto, si scioglie con la profondità della cella (regola delle griglie); (3) `armexcalibur` e `armuwgeo` corretti a mano con una tabella di eccezioni in `army_lists.lua`; (4) `leghive`/`legfhive` e portadroni: minaccia stimata dai droni più avanti, non ora; (5) i 25 mobili T3/T4 e scavenger senza ruolo: non servono ora; (6) `isBuilding` di `ArmyGM` rinominato. Nome: l'utente ha chiesto di controllare che non sia già un campo dell'engine. Verifica del coordinatore: `isImmobile` **è** un campo delle `UnitDefs` (usato da `ai_simpleai.lua`, `game_restrict_unit_sharing.lua` e altri), e `army_gm.lua:127` ne è già una copia (`UNIT.isBuilding = unitDef.isImmobile`); proposta `UNIT.isImmobile`, stesso nome e stesso valore dell'engine, con un commento. **Nome confermato dall'utente (1 dicembre 2026).** Punti 3 e 6 in **T31** (compito piccolo a parte, scelta lasciata al coordinatore), con la regola delle mappe di metallo: l'utente non è interessato ora alle speedmetal, «fai come vuoi» → su una mappa di metallo niente gruppi di spot, regola rinviata ai punti di controllo (fase 5). Le griglie dinamiche diventano **T32** (bozza sotto, ancora da approvare).
- T31 scritto in `handoff.md` (1 dicembre 2026). **Verificato** (1 dicembre): `isImmobile`; `ArmyExceptions` in `army_lists.lua` applicata in fondo a `newUnit`, anche alle copie `_scav` (la categoria di `armexcalibur` diventa `sub`); `self.metalMap` e nessun gruppo di spot sulle mappe di metallo (non provato su una mappa vera). `luacheck` ancora dalla copia temporanea.
- **Sezione 1 di `sgo-unita.md` controllata dal coordinatore** (l'utente non conosce Legion e ha delegato, 1 dicembre 2026): una sola correzione, `legkeres` da `battle` a `break` (in T32); le 8 diverse da STAI danno ragione ad `ArmyGM` (`cormadsam` 350/950 gemello di `armferret`, `corerad` 800/1200 gemello di `armcir`); `legrhapsis` `aabomb` e `leglupara` `aaheavy` confermati dai numeri; `legaheattank` resta `battle` come `armbull`.
- **T32: un modulo per fonte (4 moduli), scelta dell'utente (1 dicembre 2026)**; scritto in `handoff.md`. **Verificato** (1 dicembre; una prima partenza con Sonnet low per errore, fermata e scartata con `git restore` prima di ripartire con Opus high): `EnemyAM` (insiemi los/radar/ghost esclusivi, `ENEMY_STATIC` a eventi, `ENEMY_MOBILE[kind][layer]` denso), `AlliesAM` (`OWN[team]` e `ALLY` sparsi, un team a turno, `ALLY` scambiata a giro finito: va riletta da `self.ai.alliesam.ALLY`), `DamageAM` (×0,9 ogni 300 frame, colpi senza attaccante contano), `ScoutedAM` (128 celle a turno). `Toolbox.LayerAt`: X sommerso oltre 20 elmo d'acqua (`MAX_SHALLOW`). Costi: tutti sotto 0,1 ms di media per `Update`, picco 0,6 ms (`AlliesAM`, partita mista). Insiemi confrontati con `Spring.GetUnitLosState`: 0 differenze. Piccoli imbrogli: posizione radar esatta (accesso pieno in lettura), morte degli edifici fuori vista. Debug sui canali 11–14. **Decisioni dell'utente (1 dicembre 2026), come proposto**: `ALLY` vecchia di circa un secondo va bene per TERRITORY; edificio morto fuori vista tolto subito: si tiene; contatto radar che è un edificio contato come mobile sconosciuto: si lascia, da rivedere con THREAT (T33) se sbaglia. I due imbrogli (posizione radar esatta, morte fuori vista) per l'utente sono «accettabilissimi».
- **Decisioni dell'utente su T33 (1 dicembre 2026)**: (a) minaccia a **danno pieno fino alla gittata**, niente gradiente (il calo delle `BeamLaser`, circa 50% al limite secondo il coordinatore, è piccolo; `Spread` riceve un `edge` esplicito così il gradiente si aggiunge in un attimo); (b) minaccia dei mobili separata da quella delle torri e misurata con 1000 unità mobili (l'utente teme il costo): raggruppata per cella, strato e gittata, non per unità; (c) **siluri**: sostituisce la decisione 1 di T29 (S anche in G sulle celle d'acqua): la minaccia dei siluri resta in S e una nave legge G + S (gli hover no), in `ThreatAM:ThreatFor`; se le eccezioni crescono, avvisare l'utente; (d) `CoverAM` senza `Update`: si aggiorna solo quando una torre compare o sparisce, dalle differenze che `AlliesAM` calcola a ogni giro (le unità degli alleati umani non danno eventi di creazione). T33 scritto in `handoff.md`.
- **Appunto dell'utente (1 dicembre 2026), piano B per THREAT_MOBILE**: se la minaccia dei mobili costa troppo (prova di carico di T33 con 1000 unità), usare come sorgenti i **BLOBS** (T34) invece delle celle: un `Spread` per blob, con la minaccia totale del blob per strato colpito e una gittata rappresentativa, stesa dal centro del blob con raggio = raggio del blob + gittata. Meno sorgenti, meno precisione ai bordi. Da riprendere con i numeri di T33.
- **T33 verificato** (1 dicembre 2026): `ThreatAM` (static a eventi, mobile in tre turni, uno strato per turno, gruppi per strato e gittata), `CoverAM` (senza `Update`, differenze da `AlliesAM`), `Spread` con `edge` e `TOUCHED`, a righe. Prova di carico con 1000 mobili: `countMobiles` + `ThreatAM` circa 1–2,5 ms per turno a Isthmus sparso (picco 1,6 ms per `ThreatAM`): il piano B dei blob per ora non serve. Ricalcolo da zero contro incrementale: differenza 0. `luacheck` non eseguito (non installato). **Le eccezioni dei siluri crescono** (navi contate due volte, bombe di profondità che non colpiscono navi, edifici galleggianti, X in acqua bassa): l'utente aveva chiesto di essere avvisato. Proposta del coordinatore: al posto dell'eccezione in `ThreatFor`, una quarta **classe di bersaglio W** (in acqua: navi, galleggianti, X in acqua) calcolata in `ArmyGM` dalle categorie delle armi (superficie che colpisce navi + siluri «nothover»; bombe di profondità solo S); `ThreatFor` sceglie una classe sola per unità, senza somme. Approvata dall'utente.
- **Decisioni dell'utente su T34 (1 dicembre 2026)**: classe W approvata; un edificio nemico in costruzione è una minaccia intera («o lo distruggi o ti farà male»); unità a gittata enorme: mai calcolare celle fuori mappa; unità non di arm, cor e leg (le fazioni ufficiali): gestite ma non devono creare disastri, piuttosto si ignorano (minaccia 0). T34 scritto in `handoff.md`; TERRITORY e BLOBS slittano a T35.
- **Decisioni dell'utente su TERRITORY e BLOBS (1 dicembre 2026)**, due compiti separati («2 fatti bene»), dopo T34: **T35 TERRITORY**: l'influenza la fanno **solo le torri armate**, per classe di bersaglio (G, W, S, A): nostro dove c'è solo la nostra copertura (COVER), nemico dove c'è solo la minaccia delle torri nemiche (THREAT_STATIC), neutrale dove nessuno, conteso dove entrambi; i mobili non contano; a eventi (deriva da COVER e THREAT_STATIC, già a eventi). **T36 BLOBS**: blob mobili di **tutti** i mobili nemici (armati, non armati, sconosciuti al radar: «la roba nel radar non sai mai cos'è»), separati dai **blob statici**: ammassi di torri e ammassi di economia; la «base avversaria» si fa, ma va valutata in gioco (potrebbe essere fuorviante). Pesi: **metallo puro** per ora (l'utente ha in mente metallo × energia, ma i solari hanno metallo o energia che la annullerebbe).
- **T34 verificato** (1 dicembre 2026): `UNIT.official` (arm, cor, leg e copie `_scav`; 347 non ufficiali con minaccia e gittata a 0, `squad*` comprese), classi G, A, S, W (`THREAT_LAYERS`; chi spara in G spara anche in W; bombe di profondità solo S), `ThreatLayerAt` con una classe sola, THREAT_MOBILE in quattro turni (+25% per turno, un giro 4,5 ms su Isthmus con 1000 mobili, spalmati), `Spread` limitato a `gridSideMax`. Ricalcolo da zero contro incrementale: 0 differenze, anche con 1100 mobili e 120 edifici in cambio. Contatti radar: superficie → G e W, sommersi → S e W, aria → A (scelta dell'esecutore, proposta: ok). Casi aperti: `leganavybattleship` (`mtype = "shp"` in `army_lists.lua`) e `legfloat` (W in acqua, G a terra): proposta sì, come dati in `ArmyExceptions`, non come codice in `ThreatFor`; `armeyes`/`legvision` e simili: si lasciano. `luacheck` risultava non installato per l'esecutore, anche se l'utente ha la 1.1.2 nel sistema.
- **Decisioni dell'utente su T35 (1 dicembre 2026)**: `leganavybattleship` nave, `legfloat` W in acqua e G a terra, i sensori si lasciano (casi 1, 2, 3 di T34: ok). **Contatti radar**: in superficie sull'acqua → W; in superficie a terra → G; sonar → S e W; aria → A. T35 (TERRITORY + ritocchi) scritto in `handoff.md`, Sonnet 5.5 medium. `luacheck` 1.2.0 installato dall'utente in `~/.luarocks/bin` (1 dicembre 2026), nel `PATH`: da T35 si esegue.
- **Decisioni dell'utente su T36 BLOBS (1 dicembre 2026)**: (a) **un solo tipo di blob statico** con tutto ciò che è immobile (torri, eco, fabbriche, radar): macro target, con dentro il dettaglio (metallo armato e non armato, gittata massima per classe, fabbrica sì/no, edifici noti); (b) **base avversaria** = centro pesato sul metallo di tutti gli immobili nemici noti, da valutare in gioco; (c) vicinanza con la diagonale compresa, per i mobili anche una cella vuota in mezzo; (d) blob mobili **per strato** (G, A, S; lo strato di un contatto radar viene dalla quota, come in `EnemyAM`); (e) nessuna soglia; (f) ogni blob con parte **nota** (LOS, valori esatti) e parte **stimata** (contatti radar, metallo stimato di `EnemyAM` e numero di contatti) separate, e affidabilità = noto / totale; (g) **contatto radar mai mosso da quando è apparso = immobile sconosciuto**; appena si muove diventa mobile per sempre (scioglie la domanda aperta di T32). L'utente avvisa che nano e torri leggere a volte vengono trasportate: va bene così, alla prima vista in LOS si sa cos'è. Nota del coordinatore, da non toccare ora: un edificio già visto e poi trasportato resta nella cella vecchia di `ENEMY_STATIC` finché non lo si rivede o muore; se in gioco dà fastidio, eventi di carico e scarico.
- **T35 verificato** (1 dicembre 2026): `TerritoryAM` senza `Update`, stato per classe da COVER e THREAT_STATIC, aggiornato solo sulle celle che cambiano (`Spread` con `min`, `CHANGED` riusate); ricalcolo da zero contro eventi: 0 differenze; costo circa 0,008 ms per evento; contese viste solo negli spec. `legfloat`, `leganavybattleship`, contatti radar a terra o sull'acqua fatti. `luacheck` 1.2.0 eseguito: pulito. Prove di mutazione non fatte (compito medium). T36 scritto in `handoff.md`.
- **T36 verificato** (1 dicembre 2026): `BlobsAM` (mobili per strato, uno strato per turno; immobili ricalcolati solo se `staticVersion` cambia; parte nota e stimata, affidabilità, ID, velocità, `ENEMY_BASE`), immobili sconosciuti in `EnemyAM` (soglia `STILL` 0,1 elmo per frame). Carico 1000 mobili su Isthmus sparso: 0,94 ms per turno con uno strato. Ricalcolo indipendente: 0 differenze su 2639 confronti. luacheck pulito. Base: oggi fuorviante (si conosce l'1–12% del metallo immobile, centro a 1800–3100 elmo da quello vero), come temeva l'utente. Proposte del coordinatore sulle domande dell'esecutore: regola in più per gli ID (blob vecchio libero più vicino entro 2 celle): sì; blob giganti nel carico sparso: si lasciano, li filtra l'overview; velocità nel giro di un'unione o divisione: non si calcola (tiene la precedente, con un segno); contatti fermi restano in THREAT_MOBILE: sì; contatto fermo in aria: escluso dagli immobili. **Approvate dall'utente** (1 dicembre 2026). T37 (ECO_ZONES, con i ritocchi a `BlobsAM` al punto 0) scritto in `handoff.md`.
- **CONTROL_POINTS e posizioni strategiche, indicazioni dell'utente (1 dicembre 2026, durante T37)**: separare `ControlAM` (overview) da `EcoAM` (builder): sì. Posizione strategica come rapporto fra le distanze dalle basi: da provare. **Appunto per l'overview (fase 6), punto di ingaggio**: dalla velocità e dalla direzione di un blob nemico capire dove impatterà e ingaggiare dove ci conviene: **dentro la nostra copertura di torri e fuori dalla sua** (TERRITORY «nostro» per la classe giusta); le nostre artiglierie dove le coprono le nostre torri, altrimenti coperte da mobili a corto raggio («potrei continuare a lungo»). **Punti di controllo**: le risorse hanno un punteggio, il **centro** conta (chi lo controlla raggiunge molta mappa, gli altri devono aggirarlo), ma soprattutto i **punti importanti per conformazione del terreno**, come faceva l'utente con Trampled: su Supreme Isthmus (mappa di prova ideale per i territori, l'acqua al centro è nelle depressioni) c'è uno **strozzo centrale** dove deve passare tutta la terra; chi lo tiene può aprire a destra, a sinistra e al centro e raidare, chi non lo tiene affronta un fronte chiuso con più attrito. Proposta del coordinatore: **CHOKES dentro i punti di controllo**, per rete di movimento, con passaggio (quanti percorsi fra basi e risorse ci passano), strettezza e ventaglio oltre lo strozzo. **Risposte dell'utente**: punteggio di **altura** (solo celle raggiungibili e buildabili); CHOKES e CONTROL_POINTS sullo **stesso layer**, con **punteggi separati** chiedibili come somme totali o parziali (artiglieria: altura entro gittata dal bersaglio, il bersaglio può avere pochi percorsi purché raggiungibile; difese: punto che chiude molti passaggi, in valle o in alto non importa). L'utente con Trampled chiedeva i percorsi al pathfinder (comandante), da ogni cella a ogni cella: fino a 1 minuto. **Metodo proposto dal coordinatore**: niente pathfinder; visita in ampiezza sulle celle delle reti di `MapGM`, una per sorgente (partenze e gruppi di risorse, circa 20–50), percorsi verso tutte le celle in un colpo, conteggio dei passaggi risalendo verso le altre sorgenti; da ogni cella a ogni cella (Brandes) solo come opzione, spalmato su più frame. Limite: uno strozzo più stretto di una cella; strettezza più fine con punti di prova nella cella. **Ok dell'utente al metodo, con una prova da fare in T38**: confronto con il pathfinder dell'engine (`Spring.RequestPath`) su poche coppie (partenze e gruppi di risorse, per tipo di movimento): lunghezza e celle attraversate dai due percorsi. **Caso da provare apposta (utente)**: mex su alture che sembrano irraggiungibili ma lo sono, o il contrario: per **ogni** spot di metallo, raggiungibile o no dalla partenza secondo le nostre reti e secondo il pathfinder, per tipo di movimento; elenco delle discordanze nei risultati. Il coordinatore riferisce all'utente se i due calcoli sono congrui.
- **Difetto del framework da correggere quando lo si riapre (1 dicembre 2026)**: in `shard_runtime/loader/memstats.lua` il messaggio di `AIAdded` («AI n (SGO) using 200 MB RAM, adjusting limit to …») stampa `basememlimit`, una costante, come se fosse la memoria usata; il limite è solo la soglia del garbage collector (+50 MB per AI). Il messaggio di `SafetyNet` dice «STAIs» anche per SGO. L'utente si è preoccupato vedendo 400 MB con 4 SGO: va scritto in modo che non inganni (base e soglia, nome dell'AI). Infolog della partita con 4 SGO (1 dicembre 2026): heap di tutta LuaRules 75,1 MB, picco 77 MB; Init dei globali di SGO circa 12 MB allocati (`GridGM` 3,3, `ArmyGM` 6,6, `MapGM` 1,9); per frame 0,03–0,11 KB. **L'utente non vuole misure in più nei compiti: alla fine di T38 il coordinatore fa un calcolo unico della memoria di SGO e lo riferisce.**
- **T37 verificato** (1 dicembre 2026): `EcoAM` (regioni buildabili > 0,75, schemi in `eco_lists.lua` con rotazioni e riflessi, nuclei per team di SGO da `self.ai.AIs`, `LabScore`, zone di metallo con `GetTeamUnitsByDefs`), giro di 20 turni, picco 1,1 ms (il fronte, 1–2 volte in 10 minuti). Ricalcolo a forza bruta: 0 differenze su 122 scelte e 53010 confronti. Punto 0 di `BlobsAM`/`EnemyAM` fatto. **Problemi visti dal coordinatore negli schizzi**: moduli avanzati affiancati con le A che si toccano (`ANAANA` su Isthmus): esplosioni a catena, proprio ciò che l'utente voleva evitare. Domande aperte dell'esecutore (prima T2 che non trova posto, distanza minima dal fronte, partenze nemiche come fronte, raggiungibilità, orientamento delle A): proposte da portare all'utente.
- **Appunto dell'utente per dopo, comportamento avanzato (1 dicembre 2026)**: il primo alleato che va a T2 scrive in chat «player XXX is T2»; chi può ricevere il costruttore T2 da lui non va a T2 (tra AI: un'AI alleata che è già T2 fornisce il costruttore alle altre).
- **Decisioni dell'utente su T37 (1 dicembre 2026)**: moduli che si toccano, anche con le A: vanno bene («meglio "non esplodo, vinco" che "perderò e quindi meglio esplodere poco"»; i giocatori ottimizzano lo spazio); prima T2: la N può prendere una E del T1, si prova e si costruisce dove si riesce; moduli dietro il lab: preferenza («se stai spingendo te ne sbatti… se non riesci amen»); partenze nemiche come fronte finché non si conosce un edificio: sì; stessa rete dell'ancora: sì; orientamento del modulo: ininfluente (le C sono fragili ed esplodono in un lampo, le A fanno un grande boom). T38 scritto in `handoff.md` (CONTROL_POINTS + CHOKES uniti, con i ritocchi a `EcoAM` al punto 0).
- **ECO_ZONES, indicazioni dell'utente (1 dicembre 2026, discussione di T37, durante T36)**: **blobbare le zone buildabili** (regioni contigue di `BUILDABLE`); **nota da riprendere**: `BUILDABLE` forse meglio con più prove di sagome più piccole per cella, buildabile se passa una soglia (es. 75%). **Eco T1**: un blocco di 6–9 celle (9 il massimo) attorno alla **cella del lab**, che contiene **solo nano** (a T1 4–5, raramente fino a 20); tutto si costruisce intorno alle nano; nelle 9 celle sta anche il **primo fusion**; una cella adiacente si può già riservare all'eco. **Eco T2**: anche un po' più distante, fino a circa 100 nano. **Distanza**: la cella più vicina alla base fra quelle più lontane (quindi protette) dal fronte. **Mappe di metallo**: lasciate al coordinatore. Verifiche del coordinatore: `armnanotc` raggio 400 elmo, `armnanotct2` 500: dalla cella del lab le nano coprono il blocco 3 × 3 di celle da 256 (coerente con le 9 celle); guide di BAR: fusion nelle retrovie, afus con più di 20 nano, distanziare gli edifici contro le esplosioni a catena.
- **ECO_ZONES, schemi dell'utente (1 dicembre 2026)** (L = lab, N = nano, E = eco, X = libero, A = advanced fusion, C = convertitore T2). **La cella del lab contiene solo nano**, nient'altro. **Eco T1** attorno al lab, anche meno di 9 celle, per esempio `EXE / ELE / EEE` («sempre ottimo»; i mex in mezzo, pazienza). **Prima eco T2, semplice**, con nano in condivisione con il lab: `L N E` oppure `LN / NE`; lì si fanno 3–4 fusion. **Eco avanzata**: una cella di nano (25) con intorno 4–8 celle di eco; la fila `ANC` ripetuta (nano in fila, afus da un lato e convertitori dall'altro) si usa ma è pericolosa (una miccia e salta tutto); l'utente **preferisce moduli** `CCC / ANA / CCC`, quanti ne entrano: trovare le celle e occuparle. Proposta del coordinatore: gli schemi come **dati** (stringhe, con rotazioni e un punteggio), cercati sulle celle buildabili. **Lab (1 dicembre 2026)**: il primo lab va dove ci sono il comandante e i mex («fondamentale non camminare»); in STAI il lab aveva un modulo di team e un behaviour a sé. **Non si decide ora chi sceglie il lab** (overview o modulo apposito, da progettare con la fase 7: proposta `labs_tm` + `labs_b`). `EcoAM` **legge** la cella del lab (o, prima che esista, quella del comandante) e offre il punteggio eco di una cella come possibile cella di lab. **Da chiedere all'utente quando si progetta il modulo dei lab: le insidie della scelta del lab (dove, come, quando, perché e soprattutto chi).**
- **Stato a fine chat (30 novembre 2026, sera)**: T27, T28, T29 verificati su `sgo1`; T30 in `handoff.md` (da eseguire); T31 preparato sotto. **L'utente deve controllare `.ai-notes/sgo-unita.md`** (classificazioni di `ArmyGM`, sezione 1 per prima). **Domande aperte di T29**, con la proposta del coordinatore: (1) siluri e navi: niente quarto strato, la minaccia dei siluri va in S e anche in G solo sulle celle d'acqua (profondità della cella > 0); (2) strato X degli anfibi: va bene, si scioglie con la profondità della cella; (3) `armexcalibur` e `armuwgeo`: correzioni a mano in `army_lists.lua` (tabella di eccezioni); (4) `leghive`/`legfhive` e le portadroni: minaccia stimata dai droni più avanti, non ora; (5) i 25 mobili T3/T4 e scavenger senza ruolo: non servono ora; (6) `isBuilding` che vuol dire «immobile»: rinominarlo `isImmobile`. Da far decidere all'utente.
- **Bozza di T32 (storia; il testo valido è in `handoff.md`)** — *T32, griglie dinamiche (fase 4) (Opus 5.5, impegno high)*, sopra `GridGM` e `ArmyGM`; ogni modulo con le sue griglie, `DrawDebug` spento con `Toolbox.COLOURS`, nel `MScheduler` di SGO:
  1. `enemy_am.lua` (`EnemyAM`, ally): insiemi LOS, radar e «fantasmi» dagli eventi (come `LosHST`), ma un'unità vista solo al radar conta una volta, in un campo «sconosciuto», non in tutti i gruppi. **ENEMY_STATIC** (layer sparso, a eventi: un edificio entra in LOS → si aggiunge con la sua posizione fissa, gittata e metallo per strato, fabbrica sì/no; muore → si toglie; niente ricalcolo a ogni giro). **ENEMY_MOBILE** (layer densi per strato: metallo armato, non armato, sconosciuto; ricostruito a turni).
  2. `allies_am.lua` (`AlliesAM`, ally): **ALLY** e **OWN** (le unità della nostra alleanza, umani compresi, e per ogni team le sue), metallo armato e non armato per strato, edifici; a turni con `Spring.GetTeamUnits` (gli eventi di creazione arrivano solo al proprietario dell'unità).
  3. `damage_am.lua` (`DamageAM`, ally): **DAMAGE** come `DamageHST` (eventi + decadimento), sopra le primitive.
  4. `scouted_am.lua` (`ScoutedAM`, ally): **SCOUTED**, layer denso con l'ultimo frame in cui il centro della cella era in vista (`Spring.IsPosInLos` per la nostra alleanza), poche celle a ogni turno; misura del costo.
  Prove: spec con eventi finti; partita di 10 minuti contro Barb: ms per `Update` di ogni modulo, celle marcate, nessun errore. Da decidere con l'utente: un modulo per sorgente (come sopra) o uno per griglia.
- **Catalogo delle griglie**: `.ai-notes/sgo-griglie.md` (fase 2, con le risposte dell'utente).
- **Ritmo di aggiornamento** di ogni griglia: statica (una volta), a eventi (torri nemiche viste o morte), periodica (unità mobili, zone scoutate).
- **Da decidere**: la scadenza dell'8 gennaio per le PR (oggi STAI non batte Barb e il guadagno di SGO arriva dalle fasi 6 e 7); quale AI andrà nella PR verso BAR.

**Decisioni dell'utente sul framework (30 novembre 2026)**

- `maxInstances`: **4** per partita (era 2); per gli stress test si alza a mano nel codice (`loader/admission.lua`), basta così (sostituisce la richiesta del 25 novembre in «In sospeso»).
- `SHARD_TEAM_STATS` acceso nel codice.
- Interruttori di debug (`SHARD_MEM_STATS`, `TIMERS_ON`, `SHARD_TEAM_STATS`): **per ora restano accesi**, servono per il debug; si spengono nel branch per BAR.
- Difetto di `OwnerDead` (punto 4 sotto): va sistemato, con un debug (T21). Le chiamate protette per singolo `OwnerDead` sono **temporanee**: si tolgono quando il lavoro è finito (Da fare, punto 8).
- Shard di esempio (punto 3 sotto): rinviato a quando il framework è finito e definito.
- Latenza in multiplayer (punto 1 sotto): rinviata a quando STAI e framework sono quasi finiti; l'utente deve preparare un ambiente apposito.
- Scheduler: **senza budget**, per ora (corretta anche la decisione 8 di `CLAUDE.local.md`).
- «Batte Barb»: **lo decide l'utente**, sì o no, guardando i risultati del pool di prove una volta impostato (sostituisce un criterio numerico fissato a priori; l'8 su 10 resta il suo riferimento).
- `UnitTaken` consegnato come `UnitDead`: per ora va bene così.
- `UnitHandler` sul modello di `UnitHST`: **sì, da fare** (Da fare, punto 10).
- Crash di `RaidHST`: **messo da parte** (utente, 30 novembre); il debug di T21 resta acceso e raccoglie dati.
- Dopo T22 si fa **T23, gli output in diretta** (utente, 30 novembre).
- `CLAUDE.local.md` corretto il 30 novembre (decisioni 2, 6, 8; regole su percorsi, API, errori) e scritto nella copia dell'utente.
- Ordine dei prossimi compiti: T21 (in corso) → **T22 `ordercodec`, limiti dell'engine** → **T23 debug in diretta**. Testi preparati sotto, in «Compiti preparati».
- `ordercodec`, marcatore `65535` o byte di tipo: **deciso il 30 novembre: si tiene `65535`** (l'utente ha lasciato la scelta al coordinatore, criterio «semplicità»; misure in T22). Non blocca più la PR di STAI. Storia: Valutazione del coordinatore: `65535` funziona ed è provato; il byte di tipo serve solo se si prevedono altri tipi di record; da verificare il limite dell'engine sulla lunghezza di un messaggio (caso peggiore del codec: 20 record da 255 parametri e 255 unità, 16 + 20 × 1540 = 30.816 byte). **Prossimo punto (T22)**.

**Prossimi passi del framework** (nessuno urgente)

1. **Latenza in multiplayer**: rinviata finché l'utente non vuole montare SkyLobby; poi la scelta synced/unsynced come modalità predefinita.
2. **Chiusura verso BAR**: vedi «Da fare» punto 2. In più: guida da spostare in `luarules/gadgets/ai/README.md`; per `AI_POLICY.md` qualche partita guardata dall'utente, con screenshot, più i numeri headless.
4. **Errori dentro `UnitDead`** (trovato il 28 novembre, da valutare con l'utente): la `xpcall` di `loader/delivery.lua` avvolge tutto l'evento del modulo; in `Unit:UnitDead` (`shard_runtime/unit.lua`) un errore nell'`OwnerDead` di un behaviour salta gli `OwnerDead` successivi e lascia `self.behaviours` pieno.
3. **Shard di esempio** (bassa priorità, impegno basso): non costruisce mex, non arriva mai ad attaccare, `PlacementHandler:GenerateSpiral` alloca circa 6 MB in un frame.

**Decisioni dell'utente (24 novembre 2026)**

- Nomi confermati: `ShardBasic`, `UnitHandler`.
- `QueueActivation` e `Job` eliminati dalla proposta: idee da riprendere solo se servissero.
- La `collect` del vecchio loader (rete di sicurezza ogni 121 frame e quella d'avvio) è rimessa esattamente com'era: **non riproporre di toglierla**.
- `maxInstances`: un numero nostro, per partita, ora 2 (alla release 1 o 2).
- Ordini: 20 per messaggio; niente spezzatura dei gruppi; oltre 20 in una chiamata l'ordine si perde (in teoria `GiveOrderArrayToUnitArray` lo evita, non verificato).
- Pool di tabelle: nel framework (`tablepool.lua`), facoltativo.
- Percezione: il framework non filtra; `PerceptionHandler` facoltativo; un'AI che bara è ammessa.

**Da fare (ordine deciso dall'utente, 26 novembre 2026)**

1. ~~Note per il metodo nuovo~~ (fatto il 26 novembre).
2. **Branch per BAR** (decisione dell'utente, 26 novembre 2026, da confermare): due PR, una per il framework e una per STAI, a tempo debito. Senza `.ai-notes/`, commit riordinati; T19 dentro. `shardST1` resta il branch di lavoro. La PR di STAI (S20) non parte prima del 2 dicembre 2026 **e solo se STAI batte Barb: condizione imprescindibile (decisione dell'utente, 27 novembre 2026); senza, l'utente non chiede nessuna PR su BAR**. Criterio di «battere Barb» (modalità, mappe, numero di partite): da definire con l'utente, e si misura con il banco di prova headless (area 6 delle osservazioni).
3. **Debug dell'esecutore in diretta**: output nel terminale durante la partita, righe `[Shard timer]` e `[AI Loader]` evidenziate, riepilogo a fine partita; con `run_engine_game.sh` e `.ai-notes/tools/` (oggi lo script filtra solo a partita finita e delle righe `[Shard timer]` stampa solo il numero).
4. **Raddrizzare STAI un modulo alla volta**, ogni modulo con il suo behaviour. Primo: `BuildingsHST` + `BuildersBST` da zero; l'utente lo studia dalla settimana del 30 novembre; **non iniziare senza il suo ok esplicito**. Idea da valutare: modulo dei posti per alleanza (mappa delle celle libere) a cui i costruttori chiedono «costruisci questo lì».
5. **Aperti dal porting, da decidere con l'utente**: ~~tetto di unità per messaggio e marcatore 65535 o byte di tipo in `ordercodec.lua`~~ (chiuso il 30 novembre: `65535`, tetti attuali, misure in T22); `UnitHandler` sul modello di `UnitHST`; latenza in multiplayer (rinviata finché non c'è SkyLobby).
6. **Compiti candidati dalle diagnosi del 28 novembre** (area 6 delle osservazioni; si scrivono solo con l'ok dell'utente): (a) crash di `RaidHST:SquadsTargetPrevent` con posizione `nil`, più `frontDist` mai aggiornato e lo stesso controllo mancante in `AttackHST:SquadsTargetPrevent`: low, Sonnet 5.5; (b) costo di `AttackHST:SquadsTargetAttack` (un `PathTest` per squadra e per blob) e il confronto ID/booleano: dentro il rifacimento del combattimento.

7. **`shardST2`, branch sperimentale (decisione dell'utente, 30 novembre 2026)**: resta dov'è, fuori dalla linea principale. Un commit sopra `shardST1`: `fea360e36b` («economy zone on the grid, search budget, next job at UnitFinished, assist constructions», `BuildingsHST` e `BuildersBST`). Risultati e idee si registrano qui **solo quando l'utente lo dice**. **Prima di ogni «esegui» la copia di lavoro dev'essere su `shardST1`** (il 30 novembre era rimasta su `shardST2`, e `shardST1` locale era indietro di 8 commit).
8. **Togliere le chiamate protette temporanee di T21** in `Unit:UnitDead` quando il lavoro sul framework è finito (richiesta dell'utente, 30 novembre 2026). Il debug resta, disattivato secondo la regola dell'utente.
9. ~~Modifica locale non committata in `STAI/maphst.lua`~~: era una prova dell'utente (`self:buildT3()`); tolta il 30 novembre dal coordinatore su richiesta dell'utente, file tornato uguale a `shardST1`.
10. **`UnitHandler` sul modello di `UnitHST`** (ok dell'utente, 30 novembre 2026): T24. Decisioni dell'utente: a) niente broadcast degli eventi, solo all'unità interessata; b) `Unit` solo per le unità del proprio team; c) cache delle posizioni in STAI (`UnitHST` sottoclasse); d) lista `inactive` nella `BehaviourFactory` di Shard. Ipotesi del coordinatore: `UnitHST` ricrea un'unità morta se arriva un evento dopo `UnitDead`, possibile causa del crash di `RaidHST`.
12. **Nota eventuale, non un compito (utente, 30 novembre 2026)**: partite con la grafica e debug visibile in diretta. Idea: l'esecutore chiede prima di ogni partita «headless o con grafica?»; `run_engine_game.sh` con un'opzione per `spring` (grafica, velocità normale) e una per scrivere l'output in diretta anche su file, che l'utente segue con `tail -f` in un terminale integrato di VSCodium (l'esecutore non mostra l'output mentre gira). Da riprendere solo se l'utente lo chiede.
13. **Widget `luaui/Widgets/shard_help_draw.lua`** (nota, utente 30 novembre): widget di disegno di Shard del 2016, recuperato com'era (`enabled = false`, comandi `ShardDraw*`), usato da `map:Draw*`. In T26: 79 warning EmmyLua, nessun avviso di StyLua e luacheck. Da decidere più avanti: tenerlo, sistemarlo o toglierlo dal branch per BAR. Senza quei warning la PR starebbe sotto il massimo di EmmyLua (stima di T26: circa 443 su 460).
14. **CI di BAR, punti fuori dal framework (T26), per quando si prepara la PR di STAI**: StyLua `STAI/taskshst.lua` 814-817 e 1050; luacheck `STAI/scoutbst.lua:252` (W582); EmmyLua errori `undefined-global` in `STAI/buildersbst.lua` 360, 361, 375, 376 (`minDist`, `maxDist`) e `Shard/taskqueuebehaviour.lua:225` (`value`); circa 350 warning in STAI e 80 in `Shard/`. In `.ai-notes/` altri punti StyLua ed EmmyLua, irrilevanti (la cartella non va nella PR).
11. **Errore di `STAI/cleanhst.lua:28`** (visto in T23, partita F, frame 71240, una volta a fine partita): in `CleanHST:UnitDead` `GetUnitByID` del pulitore (`self.dirt[unit:ID()]`) restituisce `nil` e la riga dopo lo usa (`attempt to index local 'executer'`). Ipotesi dell'esecutore: il pulitore è morto prima dell'unità da pulire e la voce in `dirt` è rimasta. **Solo registrato** (utente, 30 novembre): non occuparsene ora.

**Piano deciso dall'utente (30 novembre 2026)**: si arriva a T26 sul framework e si riesporta il documento di progetto (fatto il 30 novembre, con le decisioni di T22, T24 e lo stato). Poi **si passa a STAI**, lavorando in modo deciso: STAI potrebbe chiedere altro lavoro sul framework. **In attesa**, finché il framework non è chiuso con certezza: tutto il rapporto con BAR (branch pulito, PR, prove per `AI_POLICY.md`, guida in `luarules/gadgets/ai/README.md`, chiamate protette temporanee di T21, interruttori di debug spenti) e lo Shard di esempio.

**Compiti preparati (30 novembre 2026, da copiare in `handoff.md` quando tocca)**

*T25 — pulizia del framework (Sonnet 5.5, impegno medium).* Solo framework (`shard_runtime/`, `ShardAILoader.lua`); STAI e `Shard/` non si toccano; commit «Shard …».
1. `shard_runtime/unit.lua`: codice morto (`if tracy and not tracy`, i `tracyZoneBeginMem`/`tracyZoneEndMem` vuoti e le loro chiamate, `logRAM`/`lastGCinfo`, i 2 errori EmmyLua). Le righe di debug commentate restano (stile dell'utente). Il blocco `TEMPORARY (T21)` e `SHARD_DEBUG_UNIT` restano.
2. `shard_runtime/spring_lua/unit.lua:220` (`FIXME: Why am I receiving 0 count?`): capire, correggere o spiegare in un commento.
3. `shard_runtime/shard_null/game.lua:33, 37` (`@TODO: Implement core lua IO`): implementare se serve ai test, altrimenti un commento che dice che `shard_null` non lo fa.
4. EmmyLua 0.24.0: elenco degli errori e dei warning nei file del framework (non di STAI né di Shard), corretti; quelli di STAI e Shard solo contati nei risultati.
5. Altro codice morto o duplicato trovato nel framework: elencalo nei risultati, togli solo ciò che è chiaramente morto.
6. Prove: `lx test`, `run_engine_tests.sh`, StyLua, EmmyLua; una partita `f_stai_vs_barb.txt` (tetto 40 minuti): nessun errore nuovo.

*T26 — controlli della CI di BAR in locale (Sonnet 5.5, impegno medium).* Come girano in `.github/workflows/`, sul diff fra `shardST1` e la sua base su `master`:
1. `format_check.yml`: StyLua 2.5.2 sulle righe cambiate;
2. `lint.yml`: luacheck 1.2.0 sulle righe cambiate, con `.luacheckrc`;
3. `test_unit.yml`: `lx --lua-version 5.1 test`, **anche in ordine di file inverso** come fa la CI;
4. `type_check.yml`: EmmyLua 0.24.0, diagnostiche nuove rispetto alla base;
5. `test_integration.yml`: il runner headless di BAR (`tools/headless_testing/`, senza Docker, come in `CLAUDE.local.md`), per vedere che i nostri `luaui/Tests/shard/*` non rompono la sua suite.
Correggi solo il framework (commit «Shard …»); per STAI e `Shard/` un elenco nei risultati, file e riga, senza toccarli. Risultati: una tabella per controllo, passa/non passa, e cosa resta.

**STAI: osservazioni e idee dalle run dell'utente (26–27 novembre 2026)**

Raccolte dall'utente guardando replay e partite di prova. Sono **constatazioni** (cosa si vede) e **idee** (cosa si potrebbe fare): nessuna è un compito, nessuna si implementa senza il suo ok. Ordinate per area, nell'ordine in cui si pensa di raddrizzare STAI (un modulo alla volta, ognuno con il suo behaviour). Le righe «Nota del coordinatore» sono collegamenti fra le idee, non decisioni.

*0. Principi*
- Precedenza alle prestazioni di calcolo; prima un'AI giocabile, poi un'AI che vince.
- Soluzioni smart più che numero e forza bruta: unità all terrain, stealth, invisibili, con moduli e behaviour dedicati a quelle unità; spam moderato di tick e unità leggere.
- Il riferimento è **Barb**, non SimpleAI.

*Idea trasversale (dell'utente, 28 novembre 2026): un coordinatore interno a STAI, un **supervisor**, che dia una visione d'insieme* (economia, territorio, pericolo, combattimento) e orienti i moduli invece di lasciarli decidere ognuno per sé. Da progettare; collegato alle aree 1, 3 e 4 e alla voce «Un solo cervello per alleanza» in «In sospeso».

*1. Economia e costruzione (`BuildingsHST` + `BuildersBST`, `assisthandler`) — primo modulo da rifare*
- Constatazione: STAI ha in generale un'economia migliore di Barb **finché trova dove mettere le cose**. Nella partita di prova del 26 novembre (sotto, §6) produce però circa il 33% di metallo in meno dei due Barb, con energia alla pari, e spende tutto quello che produce.
- Constatazione: le tecniche tipo «place near category» servono a tenere l'economia raccolta in aree. Se la ricerca va in giro per la mappa mette roba dappertutto, e la roba sparsa è lenta da costruire ed esposta.
- Constatazione: gli assistenti (`assisthandler`) non lavorano, almeno quelli dei veicoli; molti costruttori T2 restano fermi.
- Idea, **zone di economia**: un `BuildingsHST` nuovo (o quello di oggi integrato, o un altro nome) con un layer di griglia; a ogni cella un posto costruibile sì/no, calcolato provando un'unità che occupa davvero l'area (un lab T3, oppure quattro edifici); poi blobbing in zone contigue dove fare economia; si costruisce in una zona e, quando è esaurita, si chiude e si apre la successiva.
- Snippet di prova dell'utente (27 novembre, da discutere, non eseguito): `MapHST:buildT3()` scorre `gridhst.CELLS`, chiama `Spring.TestBuildOrder` per `armshltx` in ogni punto e segna le celle buone con `Spring.MarkerAddPoint`. Da decidere: togliere il `print` nel ciclo, costo di `TestBuildOrder` su tutte le celle (una volta sola, non per frame), marcatore o dato salvato.
- Idea già annotata: modulo dei posti per alleanza a cui i costruttori chiedono «costruisci questo lì» (Da fare, punto 4).
- Storia: T19 (chiuso a metà, tenuto nel codice; vedi «In sospeso») e il piano del 25 novembre per `FindClosestBuildSite` (budget di ricerche per frame, memoria dei posti bloccati per circa 600 frame, celle di `GridHST` invece dei raggi a caso): restano come spunti per il rifacimento.
- Nota del coordinatore: l'idea delle zone e la mappa dei pericoli (§3) usano la stessa base, un layer sulla griglia più blobbing. Conviene progettarle insieme.

*2. Riparare, rezzare, reclamare*
- Idea: l'ordine è **ripara, rezza, reclama**. Un behaviour scritto bene per il rez è una marcia in più.
- Constatazione su Barb: ritira le unità danneggiate sopra una certa soglia e le fa riparare.

*3. Territorio e pericolo*
- Constatazione: i dati sul pericolo li raccogliamo molto bene (e si può migliorare), ma non è chiaro se li usiamo bene.
- Idea, **aree**: un meccanismo che dica a STAI l'area del team, dell'alleanza, dei team e delle alleanze nemiche, e quale area è **neutrale**, cioè dove ci si può espandere. Per alleanza, non per team.
- Idea, **mappa dei pericoli delle statiche**: solo torri, non unità mobili; 3–4 strati (surface, sky, submerged; nomi da vedere); in ogni cella il danno possibile **in metallo**, che parte dalla cella della torre e cala con la distanza fino a 0 fuori dal raggio. Poi blobbing in aree con pericolo comparabile. Fatta anche per l'alleanza amica (area coperta dalle nostre statiche), dà aree friendly, enemy e neutral.
- Problemi aperti: l'area oltre i radar; il costo di calcolo.

*4. Combattimento (`AttackHST`, `RaidHST`, `CommanderBST`)*
- Constatazione: l'attacco è nudo e crudo, il gruppo parte e si suicida contro un muro di torri e unità.
- Idea: i raid aggirano i pericoli e arrivano dietro (stessa cosa per i bombardieri, §5).
- Constatazione su Barb: trova i varchi, prova un passaggio e, se passa senza danni o con pochi, torna da lì finché gli conviene. Fa blob grandi, non sempre un vantaggio.
- Idea, `CommanderBST` da ristrutturare un po': più aggressivo nei primi minuti, poi sempre meno; torna indietro se corre rischi.
- Nota del coordinatore: varchi, raid alle spalle e ritirata del comandante dipendono tutti dalla mappa dei pericoli (§3).

*5. Produzione e unità speciali (`LabsHST` e simili)*
- Idea: produzione di unità mobili dal lab con tabelle fisse, integrata con quello che succede fuori.
- Constatazione su Barb: costruisce unità situazionali in risposta a quello che succede intorno.
- Idee: long-range plasma cannon in posizioni strategiche; un solo nuke, poi gestire il targeting.
- Aria (si discute dopo): scouting aereo, a un certo punto massiccio; bombardieri scortati che puntano dietro.

*6. Prestazioni e misure*
- Constatazione: lo scheduler va a volte sopra i 10 ms, tanto per un distributore di turni. Nella partita di prova la riga misurata è `AttackHST` `ScheduledUpdate`: circa 11 ms ogni 18 frame, circa 22 ms dopo che i Barb sono spariti. Da capire se il timer misura lo scheduler o il modulo, e perché raddoppia.
- Constatazione: `BuildersBST` resta il più costoso (partita di prova: 328 picchi, max 489 ms, somma 59 s; il team 1 fino a 3,0–3,4 MB in un frame). Conferma il rifacimento (§1).
- Partita di prova del 26 novembre (FFA 4 alleanze, STAI 0 e 1, Barb 2 e 3, 49 minuti, god mode dal minuto 42): team 1 annientato al frame 79335. Al frame 79200: team 0 171 unità vive, 174k metallo, 273 uccisioni; Barb circa 300 vive, 256–259k metallo, circa 325 uccisioni. `ai=BARb` confermato, `ai=human` da provare.
- Fatto: le statistiche di partita per tutti i team sono T20 (`Spring.GetTeamStatsHistory`, righe `[Shard stats]`).
- Diagnosi del coordinatore (28 novembre, solo lettura, da verificare con l'utente prima di farne un compito):
  - **Crash di `RaidHST`** (partita del 27 novembre, 489 errori fra i frame 98004 e 110946, `gridhst.lua:123`, `pos` nil): `RaidHST:SquadsTargetPrevent` scorre `buildingshst.roles` e chiama `game:GetUnitByID(id):GetPosition()` senza controllo. `GetPosition` restituisce `nil` se l'engine non dà la posizione (unità morta o non più nostra), e la voce in `roles` si toglie solo in `BuildersBST:OwnerDead`. Da capire quale caso lascia la voce. Verifica del 28 novembre: `OwnerDead` arriva solo da `Unit:UnitDead` (`shard_runtime/unit.lua`), che chiama `OwnerDead` di tutti i behaviour dell'unità in un ciclo; ipotesi da provare: (1) un errore nell'`OwnerDead` di un behaviour precedente interrompe il ciclo prima di `BuildersBST`, se la chiamata protetta avvolge tutto `UnitDead`; (2) l'evento di morte non arriva a quell'unità perché non è nelle tabelle di `UnitHST`; (3) `SetRole` ripetuto (`buildersbst.lua:444`) per un'unità già morta. Controllo successivo: la chiamata protetta (`xpcall` in `loader/delivery.lua`) avvolge tutto l'evento del modulo, non il singolo behaviour, quindi l'ipotesi (1) è possibile in generale; ma nella partita del 27 novembre il riepilogo dice «1 different» (solo l'errore di `RaidHST`), quindi lì non è successo: restano (2) e (3); la (3) è poco probabile: il secondo `SetRole` vale solo per il comandante, dentro `ProgressQueue`, che gira mentre l'unità è viva. Ipotesi principale: (2), da verificare con una sonda (costruttore in `roles` senza posizione: chi è, quando è morto, se `UnitHST` lo conosceva). A parte: un errore in un `OwnerDead` lascia anche `self.behaviours` non svuotato (difetto del framework da valutare). Nella stessa funzione `frontDist` non si aggiorna mai, quindi sceglie l'ultimo costruttore e non il più vicino. `AttackHST:SquadsTargetPrevent` ha la stessa chiamata senza controllo, ma aggiorna `frontDist`.
  - **`AttackHST` 11–22 ms**: `SquadsTargetAttack` fa un `map:PathTest` per ogni squadra e per ogni blob immobile nemico. Il costo cresce con squadre per blob, probabile causa dei picchi regolari. Nella stessa funzione `squad.squadID == not self:SquadsTargetHandled(CELL)` confronta un ID con un booleano: è sempre falso.
- Idea, **banco di prova headless**: le mappe più usate su BAR, nelle modalità più usate (1v1, 2v2, 3v3, 4v4, FFA, 8v8…); 50–100 partite lanciate da un comando temporizzato, con raccolta dati; Barb e STAI mescolati, a volte alleati a volte avversari; i problemi si leggono dagli snapshot della situazione.

**In sospeso o rinviato**

- `UnitTaken` arriva ai moduli come `UnitDead` (un nemico che cambia squadra sparisce da `los`/`radar`).
- Richieste di percorso (`Spring.RequestPath`).
- «Un solo cervello per alleanza».
- Banco di prova intensivo ed estensivo (progetto nell'area 6 delle osservazioni).
- **T19 chiuso a metà (decisione dell'utente, 26 novembre 2026)**: i 4 punti sono su `shardST1` (`60856bd1`, `1256d068`, `1581d462`, `ff3869d3`; risultati in `handoff.md`). I tempi sono risolti (picco di `BuildersBST` da 4870 a 208 ms in 60 minuti), ma su A il team 0 finisce con meno unità (media 153 contro 189). **T19 resta nel codice, anche nel branch per BAR** (ok dell'utente, 26 novembre 2026). Si sa dove è il problema (il punto 2, più punti per anello = base più fitta, e il ciclo sui `dontBuildRects` per ogni punto) e **non lo si cura**: restano da fare mutazioni, EmmyLua, `run_engine_tests.sh` e le domande aperte dell'agente. L'utente rifarà `BuildingsHST` e `BuildersBST` da zero con un progetto studiato dalla settimana del 30 novembre 2026 (area 1 delle osservazioni); fino ad allora non si investe altro tempo qui.
- **`maxInstances` forzabile in prova**: chiuso il 30 novembre 2026, basta cambiare a mano il valore nel codice (vedi «Decisioni dell'utente sul framework»). Testo originale: **(richiesta dell'utente, 25 novembre 2026)**: quando il gioco gira da `.sdd` (versione `$VERSION`, prove locali) deve essere possibile alzare `MAX_INSTANCES_PER_AI_TYPE` (`loader/admission.lua`) per gli stress test con tante AI. Nella release resta il limite fisso.

## 6. Cose imparate (non ripetere gli errori)

- `return VFS.Include(file)` è una chiamata in coda: l'engine perde l'ambiente del chiamante. Salvare il risultato in una variabile e poi restituirlo.
- I numeri Lua in Recoil sono float a 32 bit: interi esatti solo fino a 2^24.
- `VFS.Unpack*` non restituisce niente se la posizione è uguale alla lunghezza del messaggio: le coppie di U8 si leggono come un U16.
- Il test runner di BAR oggi non esegue davvero i test (`setfenv` non può cambiare l'ambiente dei widget): conta solo `run_engine_tests.sh`.
- Headless con AI: giocatore spettatore e pronto, velocità alta, output scritto riga per riga; con un giocatore nello stesso team di un'AI la partita resta bloccata (lasciato perdere: le prove con giocatori le fa l'utente).
- `lx test` riscrive `.emmyrc.json`: va ripristinato, mai committato.
- L'engine, nelle partite provate, non ha mai riciclato un ID di unità entro un'ora di gioco.
- In SkyLobby, per accelerare da spettatore: `/setmaxspeed 10` e `/setminspeed 10`.

## 7. Documento di progetto: come modificarlo

Si usa lo strumento dei documenti di claude.ai (prima `guide` con `topic.index`, poi `read` per cercare un blocco con `{"kind":"search","text":"…"}`, poi `update` con `engine: "prose"`). Gli appunti dell'utente vanno vicino a quelli esistenti (stato della Roadmap, sezione garbage collection, decisione sullo scheduler). Dopo modifiche importanti si riesporta il documento in markdown in `.ai-notes/proposta-architettura.md`. Una decisione cambiata va scritta come «Decisione del <data> (utente)» accanto al testo vecchio, che resta come storia.
