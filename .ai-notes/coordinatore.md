# Passaggio di chat del coordinatore

**Stato dei branch (5 dicembre 2026): si lavora su `sgo1` (SGO, la AI nuova); `shardST1` resta per il framework e STAI, che non si toccano.** Dal 26 novembre 2026 un solo coordinatore: fino ad allora un solo branch, `shardST1` (unione di `shard/fase1` e `stai/porting`, che restano come archivio e non si aggiornano più). Dove le note vecchie dicono `shard/fase1` o `stai/porting`, leggi `shardST1`. Push: `git -c push.negotiate=true push origin shardST1`.

Questo file serve a riprendere il lavoro in una chat nuova di claude.ai senza perdere niente. Va letto per intero (le sezioni 1–7; la sezione 5 è compatta). La storia dei compiti è in `coordinatore-archivio.md`, da leggere solo con `grep` quando serve un dettaglio. Le note di `.ai-notes/stai/` sono archivio del porting: si leggono solo se serve un dettaglio di un compito passato (S1–S27), salvo lo stile di STAI e `codice-tolto.md`, che valgono ancora (§3).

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

## 5. Compiti (compatta; il testo integrale è in `coordinatore-archivio.md`)

Aggiornata il 5 dicembre 2026 (durante T51). Sotto: la tabella dei compiti, poi **solo le decisioni dell'utente ancora in vigore** e le bozze in corso (T51, T52). Il resto (risposte, misure, errori passati) è nell'archivio: `grep -n "T<n>" .ai-notes/coordinatore-archivio.md`.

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
| T52 | le aperture: bozza sotto, **pronta da copiare in `handoff.md`** dopo le domande all'utente (sotto «Passaggio del 5 dicembre») |

Dopo T52: `StrategyAM`; poi dati delle unità nelle considerazioni (dps di `ArmyGM`, hp, gittata, velocità); poi T2 e grande progetto, `AttackTM` a più gruppi, taratura contro avversari più forti.

**Decisioni ancora in vigore (testo originale):**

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
- **Albero decisionale, decisioni dell'utente (2 dicembre 2026, durante T41)**. Il doppio capo (`CoordinatorAM` + team) non lo convince: paura di conflitti e malintesi; umani e Barb non ascolterebbero un coordinatore di SGO; il coordinamento in BAR è solo un'indicazione di massima. **Struttura decisa**: uno **stratega** d'alleanza, **`StrategyAM`** (`strategy_am.lua`; assorbe `RolesAM`), e un **tattico** di team, **`TacticTM`** (`tactic_tm.lua`; nome accorciato dall'utente, era `TacticalTM`). Lo stratega assegna solo **ruoli** e **obiettivi di massima** (punti da tenere, dove spingere), in una tabella che i team leggono; non dà ordini a unità o moduli e non decide nulla che decida il tattico. Il tattico decide tutto il resto per il suo team; il ruolo è un suo dato d'ingresso. **Nessuna sovrapposizione per costruzione**: una sola funzione assegna i ruoli come posti da riempire (posti unici al più un titolare, ogni team un posto), con la posizione rispetto al fronte (il più lontano fa aria o eco, quelli davanti unità); è una tabella in memoria sull'host, non messaggi. **Umani, Barb e altre AI si osservano**, non si comandano: un posto già coperto da un alleato (per esempio un lab aereo umano) non si assegna. Stesso codice in 1v1, FFA e con una SGO sola (ruolo generalista). **Ruoli iniziali**: fronte (tante unità), aria, eco/T2 (ECO player), generalista, **acqua**; altri più avanti se servono. **Lo stratega si aggiorna a eventi, mai a tempo** («mai niente deve essere temporizzato in questo modo»): per ora all'inizio, quando un alleato (anche umano) passa a T2, quando un team muore; l'utente cita anche una T3 nemica vista come evento che deve aggiornarlo. I ruoli non oscillano: si rivedono solo agli eventi.
- **Tattico ed esecutori (utente, 2 dicembre 2026)**: `TacticTM` sceglie *cosa* fare secondo il ruolo (lab, quando T2, quale grande progetto, quante unità o costruttori); **`EconomyTM` separato** decide *se* si spende (normale o grande progetto, con i fermi): **il grande progetto lo sceglie `TacticTM`, lo valida `EconomyTM` e lo esegue chi lo deve eseguire** (costruttori o lab; correzione dell'utente); `BuildingsTM` *dove*; `BuildersTM` + `BuildersB` *chi* e *come*; `LabsTM` + `LabsB` la produzione. Un solo proprietario per decisione: il tattico non sceglie posti né costruttori, chiede. **`StrategyAM` e `TacticTM` sono i primi candidati per diventare mini modelli** (allenati fuori dal gioco, pesi come file di dati: vedi «In sospeso»).
- **Ordine di costruzione dei moduli che decidono (proposta del coordinatore, approvata dall'utente il 2 dicembre 2026)**, dal basso verso l'alto, ognuno provabile in partita: (1) `BuildersTM` + `BuildersB` e `BuildingsTM` (comandante e costruttori fanno mex, energia e lab dove dicono le griglie); (2) `LabsTM` + `LabsB`; (3) `EconomyTM` (grande progetto); (4) `TacticTM`, all'inizio con regole semplici e il solo ruolo generalista; (5) `StrategyAM`, quando ci sono più SGO. Prima di ognuno il coordinatore fa domande all'utente.
- **REGOLA dell'utente (2 dicembre 2026): tutto ciò che si può calcolare prima va nell'`Init`.** Gli `Init` di SGO hanno molto spazio: fino a **10 s in tutto** «sono benvenuti»; se si può spostare roba nell'`Init` (tabelle, punti, cache) **farlo**. Avvisare l'utente solo se si superano i 10 s.
- **Partite di prova (utente, 2 dicembre 2026)**: 5 + 5 partite in un compito prendono troppo tempo; 3 + 3 sono già tante: nei compiti al più 3 partite per mappa, meglio meno.
- **Modello e impegno (utente, 2 dicembre 2026)**: si tengono come li sceglie il coordinatore in base al compito («se serve Opus alto serve Opus alto»), senza abbassarli per risparmiare.
- **REGOLA dell'utente (3 dicembre 2026): sui lavori grandi il coordinatore controlla prima nel codice dell'engine cosa mette a disposizione**, nel fork `pandaro/RecoilEngine` (clone di sola lettura: `GIT_LFS_SKIP_SMUDGE=1 git clone --depth 1 https://github.com/pandaro/recoilengine`, con `add_repo` in lettura).
- **REGOLA dell'utente (3 dicembre 2026): i parametri vanno in variabili assegnabili, mai scritti a mano nel codice** (larghezza del corridoio, ruoli delle celle, numeri della regola provvisoria e simili): potremmo volerci rimettere mano.
- **Partite dell'utente con SGO (3 dicembre 2026)**: da T45 SGO si muove e l'utente a volte gioca partite. **Infolog** nella cartella dell'engine `/home/p/.spring/engine/recoil_2026.07.04_amd64-linux.7z/`: l'ultima partita in `infolog.txt`, le precedenti in `log/` (`<data><ora>_infolog.txt`; l'utente l'ha chiamata «infologs»). **Non controllarli sempre**: solo se l'utente lo segnala o se serve.
- **Economia, regole dell'utente (3 dicembre 2026)**: la soglia di «costoso» in una variabile esterna, da provare in gioco; **niente 66% di metallo in magazzino**: in BAR si gioca **in stallo di metallo** (metallo a zero o quasi) e **mai in stallo di energia** se possibile; la scorta si fa solo per brevi periodi, poi si riaccendono le produzioni, altrimenti si muore. **Regoletta**: all'inizio i pannelli solari sono ottimi magazzini di metallo.
- **Debug acceso o spento (utente, 3 dicembre 2026)**: il debug acceso consuma e falsa le prove; l'utente vorrebbe accenderlo dai suoi script di lancio (riga di comando o simile). Idee del coordinatore da discutere: (a) **opzioni dell'AI nello startscript** (`[AI] … [Options] { … }`), lette da `Spring.GetAIInfo(teamID)` nell'unsynced dell'host (nel fork le restituisce per le AI locali; da verificare per le Lua AI); (b) un **comando in chat** per accendere e spegnere i disegni in partita (come i `ShardDraw*` del widget). Attenzione: contrasta con la regola «niente interruttori di debug attivabili da fuori nel codice distribuito»: da chiarire con l'utente.
- **Debug, decisione dell'utente (3 dicembre 2026)**: **comando in chat** per accendere e spegnere i `DrawDebug` in partita; nel codice una **variabile che registra o no il comando** (spenta nel branch per BAR, oppure il comando si toglie).
- **Ordini del lab, decisione dell'utente (3 dicembre 2026)**: si ordina **a lotti per tipo di unità** (non una alla volta: quei pochi frame contano), come faceva lui: **1 costruttore** (di solito basta), **5 raider o unità leggere** (meno non ha senso), **3 medie**, **1 pesante**; numeri come dati in parametri. Il repeat del lab no (proposta del coordinatore non contestata).
- **Logica economica 1 (utente, 3–4 dicembre 2026), per `EconomyTM` e `TacticTM`**: (a) **espandersi sempre se possibile**: i mex sono il modo più efficiente di produrre metallo; controllare i metalli è controllare mappa e risorse; i mex sono limitati, l'energia no; (b) **energia**: farla se in magazzino ce n'è meno di x%, ma crescere sempre, anche lentamente; (c) **buildpower** (costruttori, nano) se in magazzino c'è più di x% di energia; (d) **mai in stallo di energia** se possibile: senza energia i mex non estraggono, le armi non sparano, lab e costruttori non lavorano, il comandante non usa la d-gun; (e) **magazzini di energia** in funzione della **forbice del vento**: senza vento quasi inutili (produzione prevedibile), almeno uno si fa sempre; con vento da 0 a 30 servono molto di più (compensano l'imprevedibilità); (f) **magazzini di metallo**: al più 1 T1 e 1 T2, i pro player lavorano senza o quasi; servono soprattutto quando si reclama il lab T2 per costruire altro (tutto il metallo in un colpo: senza magazzino lo si regala ai compagni o lo si butta): magazzino, reclamo del lab, costruzione, poi si reclama anche il magazzino; quindi molta cautela: solo con il metallo in magazzino alto (circa 80%), e se si è senza metallo il magazzino è la prima cosa da reclamare se non serve; (g) **la conversione è una trappola**: mai convertire il 100% dell'energia prodotta (costruire costa energia, i convertitori resterebbero fermi); se la percentuale di conversione è all'80%, un convertitore nuovo solo se la si supera; (h) **geo**: la produzione di energia più efficiente salvo rari casi, ma costano molta energia; (i) **nano turret**: la chiave per crescere in fretta, servono anche al fronte per riparare; (j) **pannelli solari**: un magazzino di metallo che produce energia; se si è in overflow di metallo e serve energia, o si stalla di energia, si fanno quelli (**costano 0 energia**: correzione dell'utente, 4 dicembre 2026; il metallo torna reclamandoli); qualche **advanced solar** dopo un po' non guasta. **Eco T2**: i campi di **advanced fusion** sono l'obiettivo («more afus = more power»); i **convertitori T2** sono più efficienti e occupano meno spazio, ma ci mettono di più a ripagarsi; **prima di una afus, 3–4 fusion**.
- **Tipi dei lotti e scelta dell'unità: PROVVISORI (utente, 4 dicembre 2026)**: la tabella ruolo → tipo (builder, rez, scout, leggera, media, pesante, antiaerea) e la regola del 50% sul costo si segnano **per andare avanti**, ma **non bastano**: non tengono conto di **hp, velocità, gittata, dps** e di altri parametri. **Servono idee** (da riprendere con `TacticTM`; finché non si decide di rifarla, velocità e danno non si valutano). Il meccanismo resta; la scelta dell'unità dentro un tipo dev'essere **una funzione sola e sostituibile**.
- **`TacticTM`, risposte dell'utente (4 dicembre 2026, durante T49)**: (1) **utility AI: sì** (opzioni con punteggio, ruolo = profilo di pesi, impegno con margine, intenti agli esecutori); (2) **un esecutore militare insieme a `TacticTM`**, ma **semplicistico e che costi poco**, **in un compito a sé con Sonnet 5.5 medium**; (3) **opzioni della prima versione approvate**: mex, energia, buildpower (nano o costruttore), magazzino, lotto del lab di tipo X, difesa (LLT) in un punto, attacco o difesa con il gruppo; lab T2 e grande progetto dopo; (4) **generalista**: serve un minimo di **scouting** e qualche unità; **50% eco, 50% esercito**, numeri da tarare (parametri); (5) **apertura, conoscenza dell'utente**:
  - **mex**: 2 o 3 (3 è la norma), l'importante è **camminare poco**; gli spot di partenza hanno un numero ragionato di mex: se il successivo è a molti secondi di cammino, o è in acqua o lì bisogna fare la base;
  - poi **energia**: di solito si parte con **2 pannelli e il lab**; poi l'energia che conviene: **si parte sempre con il solare, almeno 2, poi si passa al vento**; **in acqua per forza tidal** (salvo restare a terra); **vento dall'inizio solo su mappe con media sopra 12** (poche). **Si costruisce energia finché non si vede che risale, poi si torna a boostare** il costruttore (il lab). Qui finisce lo start puro; poi **tre strade**:
  - **la prima nano** è un'unità pesante da costruire, ma serve **relativamente presto** per accelerare l'eco in base, altrimenti si resta indietro (a meno di abusare di costruttori o del comandante in boost);
  - **strada 1**: il primo costruttore va a **espandere**; il comandante continua a **boostare e fare energia**; se va in **overflow** può fare **un convertitore (uno solo)** fino al costruttore successivo; all'uscita del **secondo costruttore** si mette **la nano** e la si boosta con il secondo costruttore e il comandante, **spegnendo il lab se necessario**;
  - **strada 2**: all'uscita del primo costruttore il **comandante punta al fronte** costruendo **mex, qualche torretta e radar**, mentre il costruttore fa il lavoro di prima del comandante (energia e boost); uscito il secondo costruttore continuano così (boost e le 2–3 cose d'eco che servono: energia, 1 convertitore, magazzino se serve); **all'uscita del terzo tutti insieme fanno la nano** (si spegne il lab se serve); finita la nano **uno fa eco e due espansione**;
  - **strada 3**: all'uscita del primo costruttore **il costruttore mette giù una nano**, il **comandante boosta la nano** e **si spegne il lab** finché non è finita; se finisce l'energia il comandante fa un pannello o una pala; finita la nano **se ne vanno entrambi**: il comandante al fronte, il costruttore fa economia dietro.
  - **Conseguenze viste dal coordinatore**: T49 (in corso) usa il vento da subito sopra 7,5 e la nano solo per la pressione: da correggere dopo T49 con queste regole (2 solari sempre, poi vento sopra 7,5; vento da subito sopra 12; tidal in acqua; prima nano presto); serve **fermare il lab** (comando dell'engine, da verificare nel fork); **un solo convertitore** su overflow nei primi minuti; la strada 2 vuole radar e un «fronte» (punti di `ControlAM`/`TerritoryAM`).
- **Risposte dell'utente sulle aperture (4 dicembre 2026)**: (1) **spegnere il lab = `WAIT`**; attenzione: **`WAIT` è lo stesso comando per wait e unwait** (fa da interruttore). Letto dal coordinatore: nel fork (`FactoryCAI.cpp` 189, `CommandAI.cpp` `GiveWaitCommand`) un `WAIT` senza shift a una fabbrica va nella coda dei comandi: coda vuota → si mette in testa (il lab resta fermo anche con i lotti dati dopo); `WAIT` già in testa → si toglie (unwait); altrimenti ferma l'ordine in corso e mette il `WAIT`. Nel framework `ShardUnit:FactoryWait`/`FactoryUnWait` (`spring_lua/unit.lua` 171–185) guardano la testa di `GetFactoryCommands(id, 1)` prima di mandarlo; STAI (`labsbst.lua`) lo usava con `IsWaiting`. Regola per SGO: uno stato voluto per lab in `LabsTM`, si manda `WAIT` solo se la testa della coda non è già nello stato voluto, mai due `WAIT` in volo (il relay li consegna dopo). (2) **La copertura radar è fondamentale**: avere visione. (3) **Fine dell'apertura**: finita la nano, e anche la **LLT in base**. (4) **Mex di partenza «entro un tempo di cammino»**: si prova, ma all'utente **le cose a timer non piacciono un granché** (nota del coordinatore: il tempo di cammino è lunghezza del percorso / velocità, non un orologio). **Scelta della strada (utente, 4 dicembre 2026): a caso con un peso** (pesi delle tre strade come parametri in cima al file, come le aperture di BARb). **Ordine dei compiti proposto dal coordinatore**: T50 esecutore militare semplice (Sonnet 5.5 medium, compito a sé), T51 `TacticTM` utility con le aperture (e le correzioni di T49: 2 solari, vento sopra 7,5 dopo, vento da subito sopra 12, tidal in acqua, prima nano presto, `WAIT` del lab).
- **T50 verificato** (5 dicembre 2026): `AttackB` (tipi `scout`, `light`, `medium`, `heavy`, `antiair` di `LotsGM`), `AttackTM` (un gruppo per `mtype`; forza = metallo; `MIN_FORCE = 600`; difesa del punto di `ControlAM` più minacciato se la minaccia supera 150 e resta sotto 1,5 × forza; altrimenti attacco del blob raggiungibile con minaccia/forza più bassa sotto 0,7; un solo `GiveOrder` per gruppo, FIGHT; ritirata sopra 1,5; scout alla cella vista meno di recente, senza minaccia; 0,009 ms per turno), `LabsTM` `TEMPORARY`: lotti da combattimento a ciclo, alternati ai costruttori da 4 costruttori vivi, e riprova dei lab fermi ogni 300 frame. **SGO contro SimpleAI (15 minuti): nessun vincitore**, 32 unità contro 71; 18 attacchi, 1 difesa, 0 ritirate; mex SGO da 24 a 9 (SimpleAI li uccide mentre il gruppo è lontano). FFA: income al minuto 10 come T49, al minuto 5 più basso del 10–30%, nano quasi sparite (0–1). **Domande dell'esecutore, proposte del coordinatore**: alternanza costruttori/esercito → la sostituisce la quota dell'esercito di `TacticTM` (T51); obiettivo che cambia a ogni id di blob → tenerlo finché c'è un blob nella cella (`BlobAt`), piccolo, in T51; il gruppo resta dove ha combattuto → va bene; uccisioni solo per team → non ora.
- **T51 scritto** (5 dicembre 2026, «vai con 51» dell'utente, che ha visto le domande di T50 e le proposte del coordinatore): dalla bozza sotto, più l'obiettivo d'attacco tenuto finché c'è un blob nella cella; il testo valido è in `handoff.md`.
- **T51 verificato** (5 dicembre 2026): `TacticTM` (`tactic_tm.lua`, 750 righe, parametri e curve in cima, nessun timer; spec 292 righe), `BuildersTM`/`LabsTM`/`AttackTM` leggono gli intenti. Contro SimpleAI (Comet, 15 min): nessun vincitore ma **260 unità contro 93** (T50: 32 contro 71), prima nano al minuto 5 (T49: 7; T50: 0–1), eccesso di metallo 0 ai minuti 5 e 10, mex persi 4 (21→17 ai minuti 7–9), 22 attacchi, **0 difese**, 13 ritirate. FFA a 3: nessun errore, 1 ordine rifiutato. `TacticTM` 0,19 ms per turno, Init SGO 2,04 s. **Aperti (domande dell'esecutore)**: stallo d'energia ai minuti 7–10 (income = spesa); `base_threat` sempre 0 e nessuna `defence` (la minaccia non arriva ai nostri punti, o `defence` deve leggere i mex persi); **nessuno scout per `cor` e `leg`** (o lo scarta `Accept`: da verificare); metallo in eccesso dal minuto 11 coi tetti pieni; `army:hold` fermo sul posto (ritorno alla base con minaccia, da decidere).
- **Costruttori, regola dell'utente (5 dicembre 2026), da fare in T52**: il numero dei costruttori **in proporzione** alla parte di mappa che copre il lab, alla mappa intera, al numero di giocatori, ai mex, alla fase T1/T2/T3 e a ciò che resta da fare. Aperture da 1, 2, 3 fino a 5 costruttori (quasi mai di fila): 5 è già un buon numero, poi **si preferisce assistere** (concludere in fretta) a aprire cento costruzioni senza finirne una. **Più di 10 costruttori per tipo è di solito un errore** per un giocatore normale; l'utente gioca con 3–7, ma il settimo non al minuto 3: al minuto 15–20. **Il 10 fisso (e il 20 di `BUILDERS_MOST`, le curve 4..20, `START_BUILDERS = 3`) deve sparire.** Nel suo sistema: **1 costruttore ogni 5–6 unità da combattimento dalla stessa fabbrica** (con 20 unità in campo da un botlab T1: 4 costruttori; per il T2 circa 1/7); «poi si possono trovare algoritmi migliori». **All'inizio ne mette di più**: 1 costruttore, poi 3 unità, poi il secondo e 5 unità, poi il terzo e porta le unità a livello. Questa sequenza e la proporzione vanno in T52 (aperture), con il numero calcolato per fabbrica.
- **Bozze di T51 e T52 (4 dicembre 2026, durante T50; «ok» dell'utente a dividerle; testo da mostrare all'utente prima di `handoff.md`)**:

  *T51 — `TacticTM`: utility AI e intenti (Opus 5.5, impegno high).* Branch `sgo1`, solo `SGO/` e spec. Parametri e pesi **fissi in cima** a `tactic_tm.lua`; tutto `TEMPORARY` dove lo dice.
  1. **`TacticTM`** (`tactic_tm.lua`, team, in `MScheduler` dopo `EconomyTM`). Un elenco di **opzioni**: `mex`, `energy`, `storage`, `buildpower` (nano o costruttore), `batch:<tipo>` (un lotto del lab per tipo: `light`, `medium`, `heavy`, `antiair`, `scout`), `defence` (LLT in un punto), `army:attack`, `army:defend`, `army:hold`. Ogni opzione ha 1–5 **considerazioni**: un dato (da `EconomyTM`, griglie, `LabsTM`, `AttackTM`) passato in una **curva** da 0 a 1 (lineare, inversa, soglia morbida, logistica; tipo e numeri in tabella). **Punteggio** = prodotto delle considerazioni × peso del **profilo** del ruolo (oggi solo `generalist`); una considerazione a 0 è un veto.
  2. **Dati d'ingresso** (funzioni piccole): spot liberi e sicuri; livello e trend dell'energia (`EnergyShort`, `Now`, `Trend`); metallo in magazzino e rapporto prodotto/speso dell'ultimo minuto (`MetalRatio`); income d'energia (magazzino a 250); buildpower in corso; **quota dell'esercito** (metallo speso in unità da combattimento sul metallo speso in tutto, ultimi `ARMY_MINUTES`; obiettivo `ARMY_SHARE = 0.5`, utente: 50/50 da tarare); celle non viste da molto (`ScoutedAM`, minimo di scouting); minaccia sulle nostre celle (`ThreatAM`); forza dei gruppi di `AttackTM` contro i blob nemici.
  3. **Intenti**: `TacticTM:Intents()` dà le opzioni ordinate per punteggio, ognuna con il massimo in corso (come `pending` di T49: `buildpower` 2, correzione da T49). **Gli esecutori leggono gli intenti, non decidono**: `BuildersTM` prende il primo intento di costruzione che può fare (al posto di `EconomyTM:Needs()`, che resta come dato d'ingresso); `LabsTM:nextBatch` chiede a `TacticTM` il lotto (tolti `WANTS` e il ciclo provvisorio di T50, resta il tetto dei costruttori); `AttackTM` chiede a `TacticTM` se attaccare, difendere o tenere (la scelta del bersaglio resta sua).
  4. **Impegno**: un intento scelto per un esecutore resta finché è finito, fallito o superato da un altro di più del margine `COMMIT = 0.3` (30%). Niente timer.
  5. **Spiegazione**: una riga `[SGO tactic]` quando cambia la scelta, con le prime tre opzioni e i loro punteggi (e le considerazioni della prima), interruttore `STATS`.
  6. **Prove**: spec (curve, veto, profilo, impegno con margine, quota dell'esercito sopra e sotto 0,5, ogni esecutore che legge gli intenti); partite: SGO contro SimpleAI (1v1, Comet, 15 minuti) e 3 SGO FFA (10 minuti): quota dell'esercito nel tempo, prima nano, eccesso di metallo, stallo d'energia, attacchi, esito; ms di `TacticTM` per turno.

  **Utente (4 dicembre 2026)**: le considerazioni di ogni opzione e la prima taratura **le sceglie l'esecutore**; l'utente le legge nei risultati e le commenta. Finestra della quota dell'esercito: proposta del coordinatore 3 minuti (parametro `ARMY_MINUTES`), spiegata all'utente.

  *T52 — le aperture (Opus 5.5, impegno high).* Le **tre strade dell'utente** come dati (lista di intenti con condizioni a eventi: primo, secondo, terzo costruttore uscito, nano finita, LLT finita), estratte **a caso con un peso** (pesi in cima al file); durante l'apertura gli intenti vengono dall'apertura, poi decide l'utility di T51. **Fine dell'apertura**: nano finita **e** LLT in base. Correzioni da T49: **2 solari sempre**, poi vento se la media supera 7,5; **vento da subito sopra 12**; **tidal in acqua**; **mex di partenza 2–3 camminando poco** (tempo di cammino = strada / velocità, non un orologio); **un solo convertitore** sull'overflow nei primi minuti; **`WAIT` del lab** mentre si fa la nano (interruttore: uno stato voluto per lab, mai due `WAIT` in volo); strada 2: **comandante al fronte** (punto di `ControlAM` più vicino conteso o di confine) con mex, qualche torretta e **radar** (copertura radar fondamentale: radar in `FactionLists`, cella del lab o `mix`). La modalità `starter` di T48 diventa la strada 1. Prove: spec di ogni strada e della scelta a caso; 3 partite FFA (una per strada forzata) e SGO contro SimpleAI.
- **Risposte dell'utente sullo studio (4 dicembre 2026)**: (1) **dps**: in STAI c'era una buona formula in `armyhst.lua` (l'utente la recupera se serve); `ArmyGM` ha già `UNIT.DPS` per strato, più completo di `getDPS` di STAI; la versione commentata di STAI (`statsdamage`, `statsprojectiles`, `dyndamage`) è da confrontare; (2) **posti**: le mappe di BAR hanno solo i punti di partenza FFA (`luarules/configs/ffa_startpoints/`, 32 mappe), non posizioni per ruolo; l'utente preferisce comunque **un ragionamento** («sbaglierai ogni tanto, ma se migliori l'algoritmo è un guadagno che resta»); (3) **niente chat verso gli umani per ora**: le AI si parlano fra loro e basta; (4) **gli eventi che aggiornano lo stratega sono molti di più**: elenco da scrivere con l'utente; (5) **tutti i parametri e i pesi fissi in cima ai file** che li usano; **solo idea**: un leggero randomizzatore dei parametri di partenza per un minimo di variabilità; (6) la lettura gli è piaciuta, la rilegge. (7) **Nota dell'utente**: i parametri e i pesi si potrebbero **allenare con un algoritmo genetico** (partite headless, si tengono e si incrociano i migliori); dipende dalle prestazioni che raggiungiamo. Documento corretto di conseguenza.
- **Appunto dell'utente (4 dicembre 2026)**: i **ruoli dei costruttori** del suo sistema in STAI (`taskshst.lua`: `default`, `expand`, `eco`, `support`, `assist`, `nano`, `metalMaker`, `starter`) gli davano **tanta soddisfazione**: se in SGO le cose non vanno bene, **si può pensare di reintegrarli**.
- **Nota dell'utente da riprendere (3 dicembre 2026), non fare nulla e non informarsi ora**: cosa supporta nativamente l'engine per muovere le unità tutte alla stessa velocità (gruppi, formazioni).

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

## 8. Passaggio del 5 dicembre 2026 (sera)

- **Stato**: T27–T51 verificati su `sgo1` (ultimo push 390f0e19 + compattazione). Nessun esecutore al lavoro.
- **Note compattate**: `coordinatore.md` e `handoff.md` contengono solo lo stato vivo; il testo integrale è in `coordinatore-archivio.md` e `handoff-archivio.md` (da leggere solo con `grep`).
- **Prossimo passo**: T52 (aperture, Opus 5.5 high). Prima di copiarlo in `handoff.md` chiedere all'utente: (1) i problemi aperti di T51 (stallo d'energia ai minuti 7–10, nessuna `defence` perché `base_threat` è 0, nessuno scout per `cor`/`leg`, metallo in eccesso dal minuto 11, `army:hold`) vanno in T52 o in un compito a parte (proposta: in T52 solo energia e costruttori); (2) la regola dei costruttori dell'utente (sezione 5, «Costruttori, regola dell'utente») va in T52 e toglie `BUILDERS_MOST`, `START_BUILDERS` e le curve 4..20.
- **Dopo T52**: `StrategyAM` (prima la lista degli eventi con l'utente), poi dati delle unità nelle considerazioni (dps di `ArmyGM`), T2, `AttackTM` a più gruppi.
- **Risparmio di token (utente)**: risposte corte; domande in un solo blocco; verifica a strati (risultati + `git diff --stat`, diff completi solo se i numeri insospettiscono); non suggerire cambi di modello a metà discussione (ogni `/model` perde la cache).
- **Comando del debug**: `/luarules sgodebug [<modulo> [on|off]]`.
