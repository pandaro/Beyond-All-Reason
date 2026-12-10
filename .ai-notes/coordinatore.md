# Passaggio di chat del coordinatore

**Stato dei branch (5 dicembre 2026): si lavora su `sgo1` (SGO, la AI nuova); `shardST1` resta per il framework e STAI, che non si toccano.** Dal 26 novembre 2026 un solo coordinatore: fino ad allora un solo branch, `shardST1` (unione di `shard/fase1` e `stai/porting`, che restano come archivio e non si aggiornano più). Dove le note vecchie dicono `shard/fase1` o `stai/porting`, leggi `shardST1`. Push: `git -c push.negotiate=true push origin shardST1`.

Questo file serve a riprendere il lavoro in una chat nuova di claude.ai senza perdere niente. Va letto per intero (le sezioni 1–7; la sezione 5 è compatta). La storia dei compiti è in `coordinatore-archivio.md`, da leggere solo con `grep` quando serve un dettaglio. Le note di `.ai-notes/stai/` sono archivio del porting: si leggono solo se serve un dettaglio di un compito passato (S1–S27), salvo lo stile di STAI e `codice-tolto.md`, che valgono ancora (§3).

**Avvio di una chat nuova, leggero (utente, 9 dicembre 2026: «ti pago profumatamente»; l'avvio costava ~80k token)**: verificare gli accessi (`add_repo`; la cartella `~/.spring` con `device_list_dir` **solo sulla radice**, mai su cartelle grandi come `maps/` o `output_profilo_mappe/`); leggere questo file; di `handoff.md` basta il compito attuale e l'ultimo risultato (contiene solo quelli: i risultati verificati vanno in `handoff-archivio.md` a ogni verifica); di `decisioni.md` l'indice (`grep -n '^## '`) e un tema solo quando serve; la memoria è corta e rimanda alle note; `git status`/`git log -3`. **Token**: letture con `limit`/`grep`, mai file grandi interi; mai allegare all'utente file grandi con l'@ (il sistema li fa leggere tutti): si prendono dal PC e si riassumono con uno script.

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

- **Impegno giusto, token contati** (7 dicembre 2026: «con i token di una settimana lavoro 1 giorno»): scegliere modello e impegno sul compito, senza alzare per sicurezza. Guida: **Sonnet 5.5 medium** per compiti meccanici (rinomine, parametri, note, startscript, log); **Sonnet 5.5 high** per logica piccola e locale in un modulo; **Opus 5.5 medium** per logica fra più moduli già disegnata; **Opus 5.5 high** solo per geometria, nuove strutture o disegni nuovi; **extra/max** mai senza chiedere. Dividere un compito quando una parte è meccanica e l'altra difficile, se il risparmio vale il secondo avvio. Nei compiti chiedere risultati **corti** (tabelle essenziali, niente ripetizioni) e partite solo quando servono.
- **Mantenere una roadmap** (7 dicembre 2026): il coordinatore tiene aggiornata la sezione «Roadmap» qui sotto (ordine dei compiti, cosa resta, note da collocare) a ogni compito verificato e a ogni decisione che la cambia.
- **Infolog delle prove** (utente, 10 dicembre 2026): in `~/.spring/infologs/sgo/<compito>_<startscript>_<data-ora>.txt` (da T77, parte L); il coordinatore li legge con gli strumenti del dispositivo (`~/.spring` è connessa).
- **Partite dei compiti: al più due** (utente, 10 dicembre 2026: «con mappe così grandi… max una eight horses e una glitters, altrimenti sono 60 minuti e più di partite»); **le prove estese girano di notte** («i test li runniamo per esteso da stanotte, mentre dormo tu lavori tranquillo»).
- **Elenco delle mappe 8v8: `.ai-notes/mappe-8v8.md`** (dal sito di BAR filtrato 8V8, incollato dall'utente il 10 dicembre 2026; 90 voci, 72 a due squadre presenti sul PC).
- **Mappe controllate sul sito prima di sceglierle** (utente, 10 dicembre 2026: «prima di scegliere le mappe consulta il sito e controlla che vadano bene: dworld è per ffa da tanti giocatori»). Controllo del coordinatore su beyondallreason.info/map/…: **DWorld solo FFA** (16 squadre, 28×28: non va per l'8v8); **8v8**: Supreme Isthmus (5v5–8v8, 24×24, acqua), All That Glitters (6v6–8v8, 12×20, choke), The Tartar Steppe (6v6–8v8 e 4v4v4v4, 24×24, palude piatta), Forge (6v6–8v8 e FFA, 18×18, lava), Melting Glacier (5v5–8v8, 20×20, isole asimmetriche); Tabula Remake: pagina non letta. Le partite DWorld di T74 e T75 restano come dato, ma non rappresentano l'8v8.
- **Partite di prova, attuatori** (10 dicembre 2026, utente: «usa anche altre mappe… cambiale spesso, ma fanne sempre poche, mai 10 partite»): **2 partite per compito** (1 se il compito è piccolo), **mappa diversa a ogni compito**, a rotazione fra **mappe 8v8 (16 giocatori)** (Supreme Isthmus, All That Glitters e le altre da 16 partenze che l'utente ha in `~/.spring/maps`); formato a squadre: **8 SGO alleate contro 8 BARb easy** (fazioni a rotazione; utente, 10 dicembre 2026: «intendevo da 8v8, quindi 16 giocatori»), 30 minuti, la seconda partita con i lati scambiati. Sostituisce per gli attuatori la regola qui sotto.
- **Partite di prova, fase attuale** (7 dicembre 2026, dopo T55): **solo DSD 8 Way** (`dsd_8_way_1.1`; prima Pentos, Comet scartata), **30 minuti poi stop**, **velocità di simulazione massima** (`setmaxspeed`/`setminspeed` nello startscript); **una sola partita** che dia il massimo dei dati: **FFA a 8** (3 SGO una per fazione, 3 BARb easy, 2 STAI, SGO mai vicine); vale finché l'utente non dice altro (sostituisce per ora Pentos e la rotazione qui sotto).
- **Partite di prova, sospese per questa fase** (7 dicembre 2026): niente più SimpleAI; quando l'utente lo dirà, si torna a 2 partite (1 se il compito è piccolo): FFA a 5 su Pentos (`Pentos_v1`: 3 SGO, 1 STAI, 1 BARb easy, 30 min) e 1v1 contro BARb easy a rotazione (`eye_of_horus_1.7.1`, `isidis_crack_1.1`, `comet_catcher_remake_1.8`, `altored_divide_bar_remake_1.6.2`). Startscript in `.ai-notes/tools/startscripts/` (`l_pentos_ffa5.txt`, `m_sgo_vs_barb_horus.txt`, `n_dsd8_ffa8.txt`, `o_labs_*.txt`).

Le decisioni tecniche numerate (ambiti, host, relay, ordini, consegna, scheduler, elezione, percezione, metal spot, soglie) sono in `CLAUDE.local.md` («Decisioni da rispettare»): l'utente ne tiene una copia in `~/.spring/games/BAR.sdd/CLAUDE.local.md`; quando cambia una decisione il coordinatore aggiorna anche quel file e lo manda all'utente. Aggiornato il 28 novembre 2026 (protocollo su `shardST1`, compiti T<n>): se l'utente non l'ha ancora sostituito, la riga «Protocollo di lavoro» della sua copia punta ancora a `stai/porting`.

## Roadmap (aggiornata il 9 dicembre 2026; la tiene il coordinatore)

Lavagna: https://claude.ai/artifact/5FQGmB3VeNRpwkTYzrgDZx. Fatti fino a T64: i moduli che **sanno** e che **decidono** sono chiusi (zone, statiche, espansione, T2 e nucleo, `StrategyAM` con flag, lane e reazioni).

1. ~~**Documenti**~~ fatto (T65): README di SGO in inglese nel repository, guida del framework completata (`loader/`); note riordinate (fatto: `decisioni.md`, archivi).
2. **Attuatori e combattimento**: **piano globale in `.ai-notes/attuatori.md`** (10 dicembre 2026, da approvare: chi fa cosa, file di `MilitaryTM`, interfaccia delle missioni, vita di una squadra, difesa a scala, debug scritti, ordine dei compiti); decisioni in `decisioni.md`, tema «Attuatori e combattimento». Fatti: T70–T72 (prove del movimento, stessa minaccia, timeout negli ordini), T73a (scheletro di `MilitaryTM`). Ordine (riordinato il 10 dicembre 2026):
   - **T73b** feriti e riparazione, divisione per need, supporto e antiaerea nelle squadre d'attacco, ancore della defense, defense a eventi LOS, diagnosi degli attacchi brevi (opus medio; in handoff);
   - **T73c «primi minuti»** (piano in `decisioni.md`, 10 dicembre): torre per gruppi di 2+ mex fatta dal costruttore dei mex, difesa 20% spesa anche in apertura, LLT anticipata, soglia della difesa relativa, picchetti a raggiera sugli ingressi, caccia agli intrusi (opus medio);
   - **T74** framework (`shardST1`, poi merge): limite di AI per tipo in `admission.lua` più alto o configurabile, per le prove 8v8 (sonnet medio; serve l'ok dell'utente);
   - **T74b–T74d «ingaggio»** (piano in `decisioni.md`, «Idee dal panorama», da approvare): T74b stima alla Lanchester, somme dps/hp in `BlobsAM`, stato engaged con isteresi, registro `[SGO engage]` e script (opus alto); T74c ritirata in ordine, scorciatoie, coraggio, `need` dalla stima (opus medio); T74d taratura sui registri (sonnet medio);
   - **T75** **concentrazione** in `StrategyAM` e richiesta di bomb/lrpc contro le statiche (la difesa sotto il tiro delle statiche passa all'ingaggio) (opus medio);
   - **T76** movimento a percorso pesato con la minaccia + **raid** (eco debole, con ordine o da soli, scorta ai costruttori mentre aspettano), confronto escort/steps/fight lì (opus alto);
   - **T77** bomb, airpatrol, scout con sweep (opus medio);
   - **T78** **rez** (FIGHT con ALT secondo le regole dell'utente, luoghi degli scontri, numero dalla fase e dai relitti, uno dietro ogni attacco) + produzione delle antiaeree mobili in `CompositionTM` (opus medio). Domanda aperta: protezione dei rez (proposta: dietro la squadra, si ritirano per primi; liberi solo dove la minaccia è bassa).
   - Prove: 8v8, 2 partite, mappa nuova a ogni compito (Isthmus fatta; ATG in T73b; poi DWorld, Tartar, Forge, Tabula, Melting Glacier).
3. **Eco** (dopo gli attuatori, discussione estesa): energia lenta (Comet: 320 al minuto 10, 980 al 20), mex sicuri (l'utente: niente vincoli eccessivi), metallo fermo, stalli del ruolo eco.
4. **Taratura**: zone per parametri con il profilo delle mappe; comandante su DSD; canale 2 di debug; `DrawDisplay`; algoritmo stimolo → risposta per le flag.
5. Chiusura e **PR verso BAR** (~8 gennaio 2027).

**Prossimo**: passaggio a un nuovo coordinatore (10 dicembre 2026). L'utente fa il merge della revisione del framework, poi si riparte puliti. In handoff è pronto **T82** (composizione contro BARb e unità ferme in base; una partita): assegnarlo dopo il merge. Criticità aperte, in ordine d'urgenza, nella sezione «Criticità aperte» qui sotto.

## Criticità aperte (10 dicembre 2026, fine giornata; per il nuovo coordinatore)

**Urgenti** (dicono se SGO può battere BARb):
1. **Combattimento 1 : 3** in metallo ucciso/perso da T74 a T81, in quasi tutte le partite; anche negli ingaggi scelti (stima ≥ 1,2) solo in pari. Causa da trovare: composizione (cosa produciamo contro cosa produce BARb), qualità per metallo, dispersione. → **T82, parte D1**.
2. **Unità ferme in base che non intervengono** (visto dall'utente, `attuatori.md` §11). → **T82, parte D2**.
3. **Partite perse su All That Glitters** (T78 al 29,6, T80 al 23,3, T81 al 23,7): la difesa cede vicino alla base (T80: 180 ingaggi sotto 0,8, ucciso/perso 20 k / 144 k).
4. **Bombardieri** (T81): 6 su 6 persi senza uccidere il bersaglio: antiaerea nemica non vista (rischio 0), stesso bersaglio ripreso dopo una squadra morta, scorta di 1 caccia. Correggere: memoria del bersaglio fallito, rischio stimato anche per l'antiaerea non vista, scorta solo con abbastanza caccia.

**Importanti**:
5. **Ritirata e ritorni a casa**: 23–27% del metallo dell'esercito morto fuori ingaggio (T80); T81 R(b) ha aggiunto i punti sicuri lungo la strada: da misurare.
6. **Raid**: in T80 non arrivavano (escono per strada); T81 R(a) li fa uscire solo per chi li raggiunge: da misurare. Ordini `raid` di `StrategyAM` mai nati (solo dall'evento `cluster`).
7. **Scout**: ancora 16–31% del morto fuori ingaggio (T80); lab nemici in fondo alle basi mai visti (avvistamenti ~0,44).
8. **Costo di `MilitaryTM`**: 0,075–0,13 ms a chiamata in T77, **0,31 ms (max 47,6) in T81**: guardarlo prima che cresca ancora.
9. **Difesa di un punto** con 6+ unità che parte sotto 0,8 (26% in T77): T78 C2 usa la stima, da misurare.

**In sospeso (decisioni dell'utente)**:
10. **Concentrazione fra alleati**: sospesa, la ripensa l'utente (§13 di `attuatori.md`).
11. **Rez**: nessun behaviour; prima una discussione estesa con l'utente (decisioni in `decisioni.md`, «Rez»).
12. **Suite di taratura** (`taratura.md`): dopo le integrazioni, di notte; ~180 costanti `--@tune` da rivedere con l'utente.

**Igiene**:
13. Branch remoto `sgo1-coord-notes` da cancellare (il proxy del coordinatore non può); `.ai-notes/prompt-revisione-framework.md` usato dall'altro agente (tenere o togliere dopo il merge).
14. Funzioni mai chiamate elencate in T74 (`GridGM`, `MapGM`, `BuildGM`, …): decidere prima della PR.
15. **PR verso BAR** (obiettivo ~8 gennaio 2027): dopo il merge della revisione del framework, branch pulito senza `.ai-notes/`, prima il framework.

**Come si lavora** (riassunto per chi arriva): bozze del compito dopo nel clone del coordinatore (`compito-prossimo.md`), in handoff solo al «fatto»; compiti lunghi per l'esecutore senza l'utente (regole d'autonomia in testa a ogni compito), **una o al più due partite** per compito su mappe 8v8 già sul PC (`mappe-8v8.md`), infolog in `~/.spring/infologs/sgo/` (il coordinatore li legge con gli strumenti del dispositivo, `~/.spring` connessa), verifiche dai risultati e a campione nel codice.

**Rimandata**: la «misura contro Barb» come compito a sé, quando lo dice l'utente.

## 3. Dove sta ogni cosa

| Cosa | Dove |
| --- | --- |
| Repository | fork `pandaro/Beyond-All-Reason`, branch di lavoro **`sgo1`** per SGO (`shardST1` per framework e STAI). Mai push su master, niente PR, niente force push. `shard/fase1` e `stai/porting`: archivio. Il branch pulito per BAR si prepara a parte (vedi «Da fare»). |
| Stile di STAI (vale ancora) | `.ai-notes/stai/nuovo-stai.md` §7: da leggere prima di ogni compito che tocca STAI |
| Codice tolto da STAI (vale ancora) | `.ai-notes/stai/codice-tolto.md`: ogni compito su STAI che toglie codice lo scrive lì |
| Archivio del porting | `.ai-notes/stai/coordinatore.md`, `.ai-notes/stai/handoff.md` (S1–S27), il resto di `nuovo-stai.md` |
| Documento di progetto (proposta) | Claude Docs, progetto `5f85f536-af2f-4d89-8d7a-749ef0ff1806`, scheda `44b061b0-261b`, nodo `49784d75-2d21` (link: https://claude.ai/artifact/Co9UCbusct3QXgD2HdpyZF). Copia esportata in `.ai-notes/proposta-architettura.md` (da riesportare quando cambia). |
| Profilo delle mappe (pagina con tabella e mediane; CSV sul PC in `~/.spring/maps/output_profilo_mappe/profilo_mappe.csv`, script `~/.spring/maps/profilo_mappe.py`) | https://claude.ai/artifact/7WTJxHXTF1feGh2A5miBh1 (9 dicembre 2026; da ripubblicare col CSV finale) |
| Lavagna del progetto (mappa dei moduli, nodi, roadmap) | https://claude.ai/artifact/5FQGmB3VeNRpwkTYzrgDZx (8 dicembre 2026; da tenere aggiornata con la roadmap) |
| Compiti e risultati | `.ai-notes/handoff.md` (risultati vecchi in `handoff-archivio.md`) |
| Decisioni dell'utente e note di progetto, per tema | `.ai-notes/decisioni.md` |
| Codice di SGO | `luarules/gadgets/ai/SGO/`: sanno (gm: `GridGM`, `MapGM`, `ZonesGM`, `PathGM`, `ArmyGM`, `BuildGM`, `PlacesGM`, `LotsGM`; am: `EnemyAM`, `AlliesAM` con la base `players.lua`, `ThreatAM`, `DamageAM`, `ScoutedAM`, `CoverAM`, `BlobsAM`, `EcoAM`, `ControlAM`, `StaticAM`), decidono (`StrategyAM` con `strategy_lanes.lua` e `strategy_reactions.lua`; `TacticTM` con `tactic_*.lua`, `CompositionTM`, `StaticTM`, `BuildingsTM`, `EconomyTM`), fanno (`BuildersTM`/`BuildersB`, `LabsTM`/`LabsB`, `AttackTM`/`AttackB`, `NanosB`); `DebugGM` strumento |
| Classificazione delle unità, griglie (riferimento) | `.ai-notes/sgo-unita.md` (generata da `ArmyGM`); `.ai-notes/sgo-griglie.md` (piano del 30 novembre, superato in parte: va nel README di SGO) |
| Guida in inglese (bozza) | `.ai-notes/drafts/README.md`, aggiornata dal coordinatore a ogni compito; alla fine va in `luarules/gadgets/ai/README.md` |
| Mappa del loader (archivio, loader di T6) | `.ai-notes/drafts/mappa-shardailoader.md` |
| Strumenti di prova | `.ai-notes/tools/` (`run_engine_tests.sh`, `run_engine_game.sh`, gadget di controllo, `startscripts/`) |
| Codice rimosso da BAR | `git show 3ad8f3fb^:<percorso>` (commit di rimozione 19 giugno 2026, PR #8004) |
| Istruzioni dell'esecutore | `CLAUDE.local.md` (non committato) |

In `.ai-notes/` sono tracciati `handoff.md`, `coordinatore.md`, `decisioni.md`, gli archivi, `proposta-architettura.md` (archivio), `sgo-*.md`, `stai/`, `drafts/` e `tools/`, aggiunti con `git add -f`. Tutta `.ai-notes/` va tolta prima di una PR verso BAR.

**Commit del coordinatore**: messaggio in inglese, chiuso da

```
Co-Authored-By: <modello in uso> <noreply@anthropic.com>
Claude-Session: <link della sessione>
```

(usa le righe di attribuzione che il sistema ti indica nella chat nuova). Push con `git -c push.negotiate=true push origin sgo1`.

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

## 5. Compiti (compatta; il testo integrale è in `coordinatore-archivio.md`)

Aggiornata l'8 dicembre 2026. Sotto: la tabella dei compiti, poi **solo le decisioni dell'utente ancora in vigore**, le note da discutere (1–15) e le bozze in corso (T57b). Il resto (risposte, misure, errori passati) è nell'archivio: `grep -n "T<n>" .ai-notes/coordinatore-archivio.md`.

| Compito | Stato |
| --- | --- |
| T1–T26 | framework Shard (include, ambiti, ordini, loader, scheduler, percezione, elezione, memoria, statistiche, unità, CI locale): tutti verificati, branch `shardST1` |
| T27–T32 | `GridGM`, `MapGM`, dati unità (`ArmyGM`, `sgo-unita.md`) e prime griglie di alleanza: verificati (dettagli nell'archivio) |
| T33 | `ThreatAM`, `CoverAM`, `Spread` |
| T34 | `UNIT.official`, classi G/A/S/W |
| T35–T36 | `TerritoryAM`, `BlobsAM` |
| T37 | `EcoAM` (regioni, schemi, zone di metallo) |
| T38–T42 | `ControlAM`, regola dei quadretti, strettezza, `PathGM`, `Path` sui pezzi delle celle |
| T43–T44 | `NearestFree`/`Path` per alleanza; `BuildGM` (81 classi, 20 finestre) |
| T45 | `BuildingsTM`, `BuildersTM`, `BuildersB` (primo esecutore) |
| T46 | `Toolbox.Corner` (bordi), posti in fila globali, comando `/luarules sgodebug` |
| T47 | `LotsGM`, `LabsTM`, `LabsB` (lotti per tipo, WAIT) |
| T48 | `EconomyTM` (media, storico, trend) |
| T49 | `EconomyTM:Needs`, costruttori mai fermi, nano a PATROL, posti extra |
| T50 | `AttackTM`, `AttackB` (esercito semplice) |
| T51 | `TacticTM` utility AI e intenti: verificato |
| T52 | aperture (tre strade a eventi, `WAIT`), valori di partenza da STAI, curva `any` |
| T53 | composizione dai dati delle unità (`CompositionTM`, dps da `common/weapons.lua`, scopi, lotti dal costo, raggiungibilità) |
| T54 | difesa (quote 40/20/40, minimo per strato, torre e punto dai dati, `army:hold`) |
| T55 | debug a canali 1–9, `advantage`, torri che valgono un posto, aria dalla minaccia vista, scout di ripiego |
| T56 | blocchi eco con corridoio 16, lab verso il centro, nano per cella, reclaim, radar e torretta in base, comandante nella sua metà, memoria del nemico |
| T57a | tipo di lab dai dati (`tactic_labs.lua`), opzione `lab` quando nessun lab arriva |
| T58a | barriere e choke fini: `BarrierTM` (taglio minimo su griglia fine a 16 elmo, 3 tappe, choke con larghezza e settore): verificato; ~1 s per team e serve un nemico: superato da T58b |
| T58b | zone del terreno, `ZonesGM` (mobilità `com` solo sulla griglia fine, pozze a livelli, choke fra zone): verificato; a 512 di `MERGE_WIDTH` Comet e DSD una zona sola, Isthmus mare e coste insieme |
| T58d | zone di terra e di mare (coste), unione relativa 0,75, `ZonesGM` 426→340 ms su DSD, `com` +40 ms invece di +150; causa del widget: `ShardAI:Init` chiama `DrawDisplay(false)` (framework, non corretta): verificato |
| T59 | pulizia: `ControlAM` 919→508 righe (cosa controlliamo, choke da `ZonesGM`, `TerritoryAM` dentro, pronto al frame 140–310 invece di 2000–6200), `EconomyTM` senza `Needs`, `ZonesGM` sul canale 2 (colori su Isthmus: oltre 2000 forme, ora un rettangolo per tratto); FFA a 8: tutte le squadre vive al 30: verificato |
| T60 | `StaticAM` (traffico, ingressi, un Dijkstra di terra, `Weak`, `Breach`, canale 4; 0,35 ms): verificato; domande: ingressi dentro la zona della base, tetto del traffico, tempo |
| T61a | `StaticTM` (537 righe), `TacticTM` da 1922 a 1457, `HoldPoint` in `AttackTM`; FFA: 40 difese su choke, 11 su gruppi: verificato |
| T57c | T2 sul metallo fermo («and» held e surplus, peso 2,5) + nucleo ADVANCED: verificato (controlli ridotti); Comet: T2 al 9,1, nucleo con 16 nano al 27, sconfitta al 29,8; DSD: T2 mai finito; metallo resta fermo dopo il minuto 9; domande: nucleo lento, veto `baseDanger` senza forza |
| T57b | T2 (`tactic_t2.lua`, lab T2, coda, mex2, fusion, convertitori avanzati, reclaim del T1) e regola provvisoria del comandante: verificato; in partita su DSD il T2 non parte (redditi bassi, basi cadute al 12–17); comandanti morti all'11–16 invece del 5–8; metallo in eccesso fra i minuti 7 e 11 |
| T62 | espansione per zone (`tactic_zones.lua`, 1/3 eco, 2/3 espansione), comandante nelle zone nostre: verificato; Comet ok, su DSD la zona 1 copre tutto e il comandante muore al 5–8 |
| T61b | `StaticTM` sceglie con `StaticAM` (vulnerabilità, buchi, 1 LLT per choke), a eventi (36–118 sguardi su 856 turni; `StaticTM` 0,014 ms); correzioni di `StaticAM`: verificato (eseguito con Sonnet 5.5). Aperti: in 3+3 partite le SGO muoiono prima (mediana 14 contro 20, forse il caso); su DSD la zona 1 contiene basi nostre e nemiche e gli ingressi finiscono nel ripiego |
| T63a–T63c | `Players` (schede ed eventi), `StrategyAM` (flag dei ruoli, lane con simmetria globale, reazioni, grandi progetti), `TacticTM` esegue flag e ordini, regalo del T2: verificato |
| T65 | `SGO/README.md` (inglese, ~225 righe) e guida del framework con `loader/`: verificato; i `.backup` di `BarrierTM` da togliere prima della PR |
| T73a | `MilitaryTM`/`MilitaryB` (rinomina), squadre forming/active/retreating, missioni attack/defense(+hold)/scout in file propri, famiglia `military` (`TacticTM.AddOption`/`AddInput`), timeout su ogni ordine: verificato e chiuso. Isthmus 8v8: arrivi in attacco 61% (a) e 26% (b) (T71: 9%), 792 attacchi brevi, kill/perdite 437/2127 (a) e 375/1756 (b), nessun vincitore; 8v8 = 438 s reali; `admission.lua` ammette 4 AI per tipo (alzato solo in locale) |
| T81 | resti di T80 (raid esce per strada solo per chi lo raggiunge; `RetreatPoint` con i punti della strada); aria: `military_air.lua` (airpatrol, intercetti di bombardieri e gunship, scorta), `military_bomb.lua` («boom» a catena dai dati), gunship nell'esercito, antiaerea mobile su domanda (`AAWant`) agganciata a squadre e guarnigioni colpite, torri dove l'aria colpisce, stop dell'aria (`AirGo`), bombardieri dai lab aerei, scout aerei (metà di quelli di terra) e aerei radar sul fronte, sweep: verificato. ATG a persa al 23,7; caccia morti 15 (erano 115); **bombardieri: 6 su 6 persi senza uccidere il bersaglio** (antiaerea non vista, stesso bersaglio ripreso) |
| T80 | raid di un tipo, isolato e gratis, partenza insieme, sorpresa e uscita; scout per area sicura e perdite; niente ritirata da un nemico più veloce: verificato. Scout dimezzati; raid escono per strada (arrivi ~0%); ritirata 23–27%, morti verso il rally; Eight Horses aperta, ATG persa al 23,3 |
| T79 | scout per valore delle celle, attorno al pericolo, aggressione a ciò che è indifeso; scout voluti dalla quota d'area raggiungibile vista e da comandanti/lab visti (7 → 3), `heavy` in `CompositionTM`; più radar (ancore, ingressi, meno energia all'inizio, radar dopo la LLT): verificato. Hellas a persa al 29; area vista ferma a 0,60, avvistamenti 0,44; **scout morti 26% del morto fuori ingaggio** (si rifanno di continuo); radar 5 a team al 20, copertura 27% |
| T78 | correzioni (feriti con la squadra, difesa con la stima, caccia raggiungibile, ritirata prima e più corta) e primo raid (raider dai dati: armpw, corak, leggob; `military_raid.lua`, scorte, `RAID_SHARE` 0,3, `RaidWant` in `CompositionTM`, tre modi a turno): verificato. Fuori ingaggio 58–67% (era 80%), feriti 3–11% (era 40%), prima causa ora la ritirata 22–28%; raid: arrivi 1%, lasciati per un esercito 52%, `steps` migliore (ucciso/perso 2,43); ATG a persa al 29,6, Ascendancy a e b aperte |
| T77 | infolog delle prove in `~/.spring/infologs/sgo/`; diagnosi (ingaggi sotto 0,8: hold 55%, defense 39%, attack 6%, 67% vicino alla base; **80% del metallo muore fuori ingaggio: feriti 40%**, scout 19%, ritirata 14%); traffico in quota; ancore breach/zone/radial (`military_anchors.lua`), formazione sull'ancora, forza minima delle guarnigioni, `DefendThreat` relativa; caccia e interposizione: verificato. ATG a aperta (0,35, era persa al 25,4), Tartar a persa al 29,6, b aperta; cacce poco efficaci (killed 3 su 95 su ATG) |
| T76 | need dalla strada, concentrazione (`StrategyAM:Concentration`), unioni, guarnigioni negli attacchi, contatti evitati in viaggio, attaccante non visto dai danni, feriti solo con nano vicina: verificato. ATG a persa al 25,4, ATG b aperta, Isthmus a aperta; **combattimento invariato**: 72% degli ingaggi sotto 0,8, arrivi 2–6%, strade evitate 49 e attese 117 su 1840 viaggi |
| T75 | ingaggio: un ordine per squadra per turno (`mayOrder`), engaged, `BlobsAM` dps/hp (`ARMED_HP`), `Toolbox.Lanchester`, coraggio, muro, banzai, `RetreatPoint`, `Need` dalla stima, feriti solo con nano entro 1500, riga `engage` e «stima contro esito»: verificato. DWorld a 92611/143357 (meglio), b persa al 24,3, ATG persa al 26; ingaggi con stima ≥ 1,2 in pari, **78% degli ingaggi parte sotto 0,8** (contatti subiti), squadre di 1–2 unità, arrivi 3,5%, feriti ritirati morti in strada 1110 su 1599 |
| T73b+T74 | feriti, divisione, supporto, ancore (`military_squads.lua`, `military_repair.lua`); limite 16 AI (framework); scatola nera (`DebugGM.BLACKBOX`, `blackbox.py`); torri dei primi minuti (`TOWER_SPOTS` 2, torre del gruppo, difesa 0,2 in apertura, LLT dopo il lab); pulizia, 178 `@tune`: verificato. DWorld 8v8: 1ª torre 5,4/4,3 → 1,3/1,5 min, mex/energia persi ≤10 46/153 → 26/58, reddito al 20 sopra i nemici, b non più persa; **combattimento invariato 1 : 3**; diagnosi: 1 unità per viaggio, giro di un ordine a frame (`endsOnArrival`) |
| T72 | timeout negli ordini (framework, `shardST1` → merge in `sgo1`): `game:GiveOrder(…, timeout)`, formato v3 (U32 per record), relay rifiuta i timeout scaduti; prova nell'engine: idle ~11 frame dopo il timeout: verificato |
| T71 | stessa minaccia per scelta e ritirata (`blobRisk`, anche in difesa): verificato; 3 SGO contro 3 BARb easy su DSD: BARb vince al 14; ritirate da 128 a 30/6, arrivi 7 su 75 (le mete cambiano prima: nuovo attacco 33, hold 16, difesa 11); escort: capo–scorta ~77 di media, capo mai morto per primo (0 su 2), dispersione 226–286; fight 264–1988; steps 69 ma più perdite; loop dei «defend» (174–191 per SGO) da T70 |
| T70 | prova del movimento (fight, tappe, capo e scorta; arrivo dagli idle): verificato, dati non conclusivi (4 arrivi su 57: ciclo attacco → ritirata, `chooseAttack` e `mustRetreat` guardano minacce diverse; SGO morte fra il minuto 8 e il 18); capo–scorta 150–170 elmo di media |
| T69 | partenze come àncore (solo con una squadra entro il `builddistance` del comandante; zona dai mex pesati 1/distanza entro metà della distanza dalla partenza più vicina; niente fusioni che mettono insieme i mex di due àncore), `merge.base` 0,70; **bug di `MapGM`**: `GetGroundInfo` letto male, il tipo di terreno era il metallo (TMA20X da 0 a 18/10 zone): verificato. DSD: 8 àncore in 8 crateri; aperti: Isthmus asimmetrico (ordine delle fusioni), Asteroid Mines senza mex letti |
| T68 | zone fuse per area (diametro equivalente, `MERGE_SIZE`), `BaseZone`, 11 startscript `t_zones_*` da 10 s: verificato. DSD: 8 crateri separati, ma la partenza sta sulla porta e `BaseZone` dà il centro; `area` dà più zone quasi ovunque (Tartar 54); TMA20X nessuna zona (`com` su quadratini isolati: `MapGM`, forse i tipi di terreno, 41% fermi nel profilatore) |
| T67 | parametri di `ZonesGM` dal profilo della mappa (`REF`/`PARAMS`, pendenza in `PASS` in decimi di grado, `MapGM.PROFILE`, larghezza sulla maschera a 27°, +45–100 ms): verificato. DSD: 19 zone di terra ma 8 partenze su 8 in una zona (`merge` 0,75: larghezza nella mediana); Comet 27 zone (13 prima), Isthmus 26/29 (15/13): da tarare con l'utente |
| T66 | merge di `beyond-all-reason/master` in `sgo1` (170 commit, bilanciamento di dicembre, BARb nuovo): test ok, nessuna classe di unità cambiata, 24 tipi tolti e mai citati; DSD: SGO a zero unità al 14–15: verificato |
| T64 | rifinitura: ruoli dal tipo della lane, 3 fusion prima dell'avanzata, lab dedotti senza resuscitate, diagnosi dell'energia: verificato; **moduli che decidono chiusi** |

Ordine dei compiti: vedi «Roadmap» (dopo §2).

Le decisioni dell'utente e le note di progetto stanno in **`.ai-notes/decisioni.md`**, per tema (spostate da qui il 9 dicembre 2026).

## 6. Cose imparate (non ripetere gli errori)

- `return VFS.Include(file)` è una chiamata in coda: l'engine perde l'ambiente del chiamante. Salvare il risultato in una variabile e poi restituirlo.
- I numeri Lua in Recoil sono float a 32 bit: interi esatti solo fino a 2^24.
- `VFS.Unpack*` non restituisce niente se la posizione è uguale alla lunghezza del messaggio: le coppie di U8 si leggono come un U16.
- Il test runner di BAR oggi non esegue davvero i test (`setfenv` non può cambiare l'ambiente dei widget): conta solo `run_engine_tests.sh`.
- Headless con AI: giocatore spettatore e pronto, velocità alta, output scritto riga per riga; con un giocatore nello stesso team di un'AI la partita resta bloccata (lasciato perdere: le prove con giocatori le fa l'utente).
- `lx test` riscrive `.emmyrc.json`: va ripristinato, mai committato.
- L'engine, nelle partite provate, non ha mai riciclato un ID di unità entro un'ora di gioco.
- In SkyLobby, per accelerare da spettatore: `/setmaxspeed 10` e `/setminspeed 10`.

- **(5–8 dicembre 2026)** Prima di proporre rileggere il piano (roadmap, studio in Claude Docs https://claude.ai/artifact/9Yhd7stTzSjKtmM8YDnkqL): una proposta deve dire quale passo del piano realizza. Non chiedere all'utente numeri che stanno già in STAI (`taskshst.lua`, `labshst.lua`) o in BARb (`luarules/configs/BARb/`): sono valori di partenza da leggere. Mai schemi fissi nuovi (quote per tipo, liste a mano): dati e curve. Le idee emerse in discussione vanno in nota, non nel compito, salvo richiesta. Impegno dell'esecutore scelto sul compito (§2), non alto per sicurezza. La risoluzione conta: a celle da 256 elmo i choke fra i crateri non si vedono (T58a). Quando l'utente dice «fatto», pull e verifica prima di scrivere il compito dopo; mai push mentre l'esecutore lavora.

- **(8 dicembre 2026, T58a: 35% dei token della sessione dell'utente in un compito)** Correzione dell'utente: **lo studio si fa insieme, coordinatore e utente, prima del compito** («io valgo qualche token»): il coordinatore legge codice ed engine, propone un piano e ne spiega le scelte; l'utente le capisce e le approva. **L'esecutore può fare scelte motivate**, ma le situazioni di scelta si motivano prima, nel piano («l'esecutore deciderà X perché y e z»). Un compito può avere più argomenti; se le cose sono complesse e vanno accorpate, spiegare prima il perché e studiare il piano. Non correre.

## 7. Documento di progetto: come modificarlo

Si usa lo strumento dei documenti di claude.ai (prima `guide` con `topic.index`, poi `read` per cercare un blocco con `{"kind":"search","text":"…"}`, poi `update` con `engine: "prose"`). Gli appunti dell'utente vanno vicino a quelli esistenti (stato della Roadmap, sezione garbage collection, decisione sullo scheduler). Dopo modifiche importanti si riesporta il documento in markdown in `.ai-notes/proposta-architettura.md`. Una decisione cambiata va scritta come «Decisione del <data> (utente)» accanto al testo vecchio, che resta come storia.
