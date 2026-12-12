# La suite di SGO

Partite di SGO contro BARb, una alla volta, senza nessuno al PC. **Raccoglie dati e basta**: non modifica il codice
di SGO e non decide niente sul gioco. Prima gioca i lavori in coda (le schede), poi i giri liberi sul pool di mappe.

Il codice sta qui, in `.ai-notes/tools/suite/`; il comando `suite` è il link `~/.local/bin/suite` → `suite` di questa
cartella. I dati stanno in `~/.spring/sgo-suite/`.

## I comandi

| comando | cosa fa |
|---|---|
| `suite via` | avvia la suite nella sessione tmux `suite` (finestra `corsa`) e il controllore (finestra `controllore`); prima controlla le schede in coda e non parte se una è sbagliata |
| `suite stop` | finisce la partita in corso, poi si ferma |
| `suite stop ora` | taglia subito; la partita in corso è persa e verrà rigiocata |
| `suite stato` | cosa gira, cosa c'è in coda, cosa è stato saltato, le ultime partite |
| `suite guarda [gruppo]` | la prossima partita (di quel gruppo, se detto) con la grafica, a velocità normale |
| `suite scena <nome> [corse] [commit]` | una scena del banco (`run_sgo_scene.sh`) nel clone, una corsa alla volta; di norma 4 corse sull'HEAD del repository vero; aspetta la partita della suite in corso |

Opzioni di `suite via` (e di `suite corri`, il ciclo stesso in questo terminale):

- `--profilo easy` il profilo di BARb nei giri liberi (di norma `easy`, il metro deciso);
- `--gruppi 1v1,2v2,...` i gruppi di un giro libero (di norma tutti: 1v1, 2v2, 3v3, 4v4, 5v5, 8v8, ffa);
- `--giri N` si ferma dopo N giri liberi;
- `--specchio` ogni partita libera seguita dalla sua a specchio (stessa mappa, lati scambiati);
- `--riferimento` giri liberi di BARb contro BARb;
- `--solo-coda` si ferma a coda vuota, niente giri liberi;
- `--senza-controllore`, `--controllo SECONDI` (di norma 900).

Comandi del controllore (servono a lui, si possono usare a mano): `suite controllo`, `suite rilancia`,
`suite nota <testo>`, `suite vivo`.

## Una partita

- **Il clone.** Un motore gioca solo il clone `~/.spring/sgo-suite/giochi/games/BAR.sdd`. Prima di ogni lavoro la
  suite fa `git fetch` dal repository vero (il remoto `vero` del clone) e, prima di ogni partita, `git checkout` del
  commit che serve. L'osservatore (`suite_observer.lua`), il gadget di controllo (`../engine_game_gadget.lua`) e la
  scatola nera accesa sono modifiche dell'albero di lavoro del clone, rimesse a posto dopo la partita. Il motore parte
  con `--isolation --write-dir`, e la sua cartella `games` contiene solo il clone. Il repository vero non lo vede mai.
- **Una alla volta.** Una partita parte solo se non gira nessun `spring` o `spring-headless` e ci sono almeno 10 GB
  di memoria libera; altrimenti aspetta. Se durante la partita la memoria libera scende sotto il 10%, la partita si
  ferma e **la suite si ferma** (con il motivo in `fermata.json`). Si ferma anche con meno di 5 GB di disco.
- **Crash.** Una partita che crasha, si blocca (niente dati nuovi per 5 minuti) o finisce senza dati si rigioca
  uguale (stessa mappa, formato, lati, fazioni). Se crasha di nuovo si salta: una riga in `saltate.json` con mappa,
  formato, lati, squadre, commit e le righe d'errore e le ultime dell'infolog; nei giri liberi quella coppia
  mappa-formato non si estrae più finché la riga non si toglie a mano. Tre partite saltate di fila: la suite si ferma.
- **Giri liberi.** Un giro è una partita per gruppo, mappa estratta dal pool (`pool.json`) senza ripetizioni, lati
  alternati, fazioni di SGO a rotazione, SGO contro BARb; commit: la branca `sgo1` del repository vero quando la suite
  parte; scatola nera accesa.

## Una scheda

Un lavoro è un file JSON in `~/.spring/sgo-suite/coda/`; le schede si fanno in ordine di nome (`01-…`, `02-…`). Una
scheda lasciata a metà riprende dalla partita dopo l'ultima finita. Finita una scheda, i riassunti vanno in
`dati/<scheda>/` e la scheda passa in `coda/fatte/`. Una scheda che non si legge, o con un commit che non c'è, passa
in `coda/scartate/` con il perché.

```json
{
 "descrizione": "a cosa serve",
 "commit": {"prima": "90ed0f23a9", "dopo": "4028a89189"},
 "scatola_nera": true,
 "riassunti": ["termometro", "tempi"],
 "serie": [
  {"nome": "4v4", "startscript": ["y_misto_4v4_a", "y_misto_4v4_b"], "minuti": 30, "ripetizioni": 6,
   "commit": ["prima", "dopo"], "alterna_commit": true, "alterna_lati": true},
  {"nome": "1v1", "formato": "1v1", "mappa": "Comet Catcher Remake 1.8", "lato": 0, "minuti": 20,
   "ripetizioni": 2, "commit": ["dopo"], "profilo_barb": "easy"}
 ]
}
```

- `commit`: etichetta → commit (un hash, o una branca del repository vero).
- Una serie è o uno `startscript` di `.ai-notes/tools/startscripts/` (o un elenco: con `alterna_lati` si alternano a
  ogni ripetizione, come `_a` e `_b` con i lati scambiati), o `formato` (`1v1`…`8v8`, `ffa3`…), `mappa` e `lato` di
  SGO (0 o 1; con `alterna_lati` cambia a ogni ripetizione; le start box dal pool).
- `ripetizioni` per ogni commit della serie; con `alterna_commit` (di norma sì) l'ordine è prima, dopo, prima, dopo…,
  senza prima tutte quelle del primo commit.
- `riassunti`, alla fine, per serie, sulle partite giocate fino in fondo: `termometro` e `scaletta` (il primo commit
  contro ognuno degli altri), `perso` (`blackbox.py --perso`) e `tempi` (`tempi.py`), uno per commit. Più
  `partite.tsv`, ogni tentativo di ogni partita.

## Dove finiscono i dati

| cartella o file | cosa |
|---|---|
| `dati/<giorno>/<partita>/` | le tabelle della partita in parquet, ognuna con `partita_id`: `partite`, `squadre`, `tipi`, `squadre_tick`, `unita_eventi`, `danni_minuto`, `snapshot`, `errori`, `bb_<tipo>` (le righe della scatola nera, una tabella per tipo), `timer` (il riepilogo dei timer del framework); `riassunto.json` |
| `dati/<scheda>/` | i riassunti di una scheda |
| `infolog/<giorno>/<partita>.txt.gz` | ogni infolog, compresso |
| `demo/<giorno>/<partita>.sdfz` | i replay (solo dove lo startscript li registra) |
| `partite.jsonl` | una riga per partita giocata, ogni tentativo: esito, dati sì o no, controlli |
| `saltate.json` | le partite saltate dopo due crash |
| `note/<giorno>.md` | la nota del controllore |
| `suite.log`, `suite.err` | il diario della suite e i suoi errori |
| `fermata.json` | perché la suite si è fermata |
| `stato.json` | dove è arrivata: schede, giri, sacchi di mappe, tentativi |

La tabella `errori` tiene solo le righe del loader delle AI, di SGO e di Shard, gli avvisi dell'outbox e i crash
del motore; il rumore noto della grafica in headless si scarta (elenco `NOISE` in `converti.py`). Per leggere i
parquet: `~/.spring/sgo-suite/venv/bin/python` con `duckdb`, per esempio
`duckdb.sql("select * from 'dati/*/*/partite.parquet'")`.

## Il controllore

Una sessione di Claude Code con Haiku, nella finestra tmux `controllore` (`controllore.sh`, prompt fisso in
`controllore.md`), ogni quindici minuti. Può eseguire solo `suite controllo` e `suite rilancia`: non tocca codice,
coda o file. A ogni controllo legge cosa è successo dall'ultimo (suite viva o no, partite finite con esito ed errori,
partite finite troppo presto, SGO che non costruisce o non fa esercito, saltate, memoria e disco) e risponde con la
nota del giorno, corta e senza interpretazioni, che `controllore.sh` scrive in `note/<giorno>.md` (`suite nota -`). Se la suite è morta senza un motivo scritto la rilancia; la
suite non si lascia rilanciare una terza volta di fila (si ferma e scrive perché). Il controllore smette dopo il
controllo che trova la suite ferma con un motivo scritto. Il suo diario: `controllore.log`.

Le regole meccaniche (riprova, salta, fermati, quanti rilanci) stanno nella suite, in `suite.py`: il controllore le
osserva e basta.

## Il pool

`pool.json` viene da `crea_pool.py` (start box ufficiali di BAR, punti di partenza FFA) sui file estratti da
`estrai_partenze.sh` dalle mappe di `~/.spring/maps`. Si rifà solo quando cambiano le mappe.
