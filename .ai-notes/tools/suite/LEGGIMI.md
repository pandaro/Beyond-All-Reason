# La suite di SGO

Partite di SGO contro BARb, una alla volta, senza nessuno al PC. **Raccoglie dati e basta**: non modifica il codice
di SGO e non decide niente sul gioco. Prima gioca i lavori in coda (le schede), poi i giri liberi sul pool di mappe.
Rigioca anche i replay delle partite dei giocatori veri, con lo stesso osservatore e le stesse tabelle.

Il codice sta qui, in `.ai-notes/tools/suite/`; il comando `suite` è il link `~/.local/bin/suite` → `suite` di questa
cartella. I dati stanno in `~/.spring/sgo-suite/`.

## I comandi

| comando | cosa fa |
|---|---|
| `suite via` | avvia la suite nella sessione tmux `suite` (finestra `corsa`) e il controllore (finestra `controllore`); prima controlla le schede in coda e non parte se una è sbagliata |
| `suite stop` | finisce la partita in corso, poi si ferma |
| `suite stop ora` | taglia subito; la partita in corso è persa e verrà rigiocata |
| `suite stato` | cosa gira, cosa c'è in coda, cosa è stato saltato, le ultime partite |
| `suite guarda [gruppo] [--muto]` | la prossima partita (di quel gruppo, se detto) con la grafica, a velocità normale; `--muto`: senza audio (`snd_volmaster = 0` nella copia di `springsettings.cfg`) |
| `suite scena <nome> [corse] [commit]` | una scena del banco (`run_sgo_scene.sh`) nel clone, una corsa alla volta; di norma 4 corse sull'HEAD del repository vero; aspetta la partita della suite in corso |
| `suite replay <file.sdfz \| cartella> ...` | mette in coda i replay (una cartella: tutti i `.sdfz` dentro) come una scheda di tipo `replay`; li copia in `replay/<scheda>/` e dice per ognuno formato, mappa, durata, motore e gioco |

Opzioni di `suite via` (e di `suite corri`, il ciclo stesso in questo terminale):

- `--profilo easy` il profilo di BARb nei giri liberi (di norma `easy`, il metro deciso);
- `--branca NOME` la branca (o il commit) del repository vero nei giri liberi (di norma `sgo1`);
- `--gruppi 1v1,2v2,...` i gruppi di un giro libero (di norma tutti: 1v1, 2v2, 3v3, 4v4, 5v5, 8v8, ffa);
- `--giri N` si ferma dopo N giri liberi;
- `--specchio` ogni partita libera seguita dalla sua a specchio (stessa mappa, lati scambiati);
- `--riferimento` giri liberi di BARb contro BARb;
- `--solo-coda` si ferma a coda vuota, niente giri liberi;
- `--senza-comandi` niente tabella `comandi` nei giri liberi (di norma c'è: vedi sotto);
- `--senza-controllore`, `--controllo SECONDI` (di norma 300: ogni quanto guarda lo script del controllore).

Comandi del controllore (servono a lui, si possono usare a mano): `suite sorveglia`, `suite controllo`,
`suite rilancia`, `suite nota <testo>`, `suite vivo`.

## Una partita

- **Il clone.** Un motore gioca solo il clone `~/.spring/sgo-suite/giochi/games/BAR.sdd`. Prima di ogni lavoro la
  suite fa `git fetch` dal repository vero (il remoto `vero` del clone) e, prima di ogni partita, `git checkout` del
  commit che serve. L'osservatore (il gadget `suite_observer.lua` con dentro `observer_core.lua`), il gadget di
  controllo (`../engine_game_gadget.lua`) e la scatola nera accesa sono modifiche dell'albero di lavoro del clone,
  rimesse a posto dopo la partita. Il motore parte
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

- **La velocità.** La mette l'osservatore (`setmaxspeed 100`, `setminspeed 100` al frame 1) solo in una partita
  senza grafica che non è un replay; lo startscript non la mette più tra i comandi di debug, che il replay rieseguiva:
  il replay di una partita della suite si apre a velocità normale e si rallenta.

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
- `"estrai": true` (di una serie con un elenco di startscript): a ogni ripetizione uno startscript estratto a caso,
  senza ripetizioni finché non sono usciti tutti, poi si ricomincia; il seme è fisso per scheda e serie, così una
  scheda ripresa rifà le stesse partite, e con `alterna_commit` prima e dopo dello stesso giro hanno lo stesso
  startscript. Senza la chiave si prendono a turno.
- **Le prove su Comet** (ordine 82) usano sempre i 9 startscript `comet_*`: Comet Catcher Remake 1.8, SGO
  nell'alleanza 0 a ovest, BARb `hard` a est, posizioni fisse e specchiate nel centro della mappa (BARb ha la stessa
  fazione nel posto speculare). 3v3: `comet_3v3_lac`, `_lca`, `_acl`, `_alc`, `_cal`, `_cla` (le fazioni a = Armada,
  c = Cortex, l = Legion sui posti nord, mezzo, sud); 1v1: `comet_1v1_a`, `_c`, `_l` (le due squadre al mezzo, stessa
  fazione). Per una serie che ne usa meno di quanti sono, `"estrai": true`.
- `ripetizioni` per ogni commit della serie; con `alterna_commit` (di norma sì) l'ordine è prima, dopo, prima, dopo…,
  senza prima tutte quelle del primo commit.
- `comandi` (della scheda o di una serie): `false` per non scrivere la tabella `comandi`; di norma sì.
- `costanti` (della scheda o di una serie, che vince): `{"EXIT": 0.3, "file.lua:NOME": 100}`. Prima della partita la
  suite cambia in `luarules/gadgets/ai/SGO/` il valore di `local NOME = <valore> --@tune <min> <max>` (il nome è
  `file.lua:NOME` se compare in più file). Partita non giocata, come un errore di preparazione, se il nome non c'è, è
  in più file, la riga non ha `--@tune` o il valore è fuori da `<min> <max>`. `costanti_commit`: `{"etichetta":
  {...}}` per dare costanti a un solo commit della serie (si sommano). Le costanti applicate stanno in
  `manifest.json` e nella colonna `costanti` di `partite` (testo JSON); `costanti_hash` le contiene già. Esempio:
  `"costanti_commit": {"ritirata": {"EXIT": 0.3, "MIN_ENGAGE": 150}}`.
- `riassunti`, alla fine, per serie, sulle partite giocate fino in fondo: `termometro` e `scaletta` (il primo commit
  contro ognuno degli altri, solo sulle coppie complete: la stessa ripetizione giocata con tutti e due; quelle senza
  coppia sono nominate in testa al file, e senza partite buone di uno dei due il file lo dice e non confronta; il
  termometro dà per ogni numero il valore prima e dopo di ogni coppia e in quante sale, scende o resta uguale, senza
  giudizio), `perso` (`blackbox.py --perso`) e `tempi` (`tempi.py`), uno per commit. Più `partite.tsv`, ogni tentativo di ogni partita.

## I replay

`suite replay <file o cartella>` mette i replay in coda come una scheda (`"tipo": "replay"`, `"replay": [i file]`).
Girano come le altre partite: uno alla volta, stessa guardia della memoria, dati in `dati/<giorno>/<partita>/` (la
partita si chiama `<ora>-replay-<formato>-<codice>`), riga in `partite.jsonl`.

- **Si rigioca, non si legge.** Il replay gira nel suo motore e nel suo gioco, senza grafica; l'osservatore è un
  widget (`suite_observer_widget.lua` con dentro `observer_core.lua`) messo in `LuaUI/Widgets` della cartella di
  lavoro: il gioco ufficiale non si tocca, un widget utente in un replay è ammesso e vede tutte le squadre. Scrive in
  `LuaUI/Config` (l'unico posto dove un widget utente scrive), porta la velocità al massimo da prima del via e chiude il
  motore alla fine della partita (o alla fine del demo, se la partita non finisce: dopo, un motore senza grafica
  andrebbe avanti per sempre). Tempi, motore e gioco già presenti: 1v1 di 13 minuti 28 s, 2v2 di 16 minuti 32 s, FFA
  da 3 di 11 minuti 26 s, 8v8 di 23 minuti 134 s; 4,6–5,6 GB di memoria.
- **Cosa serve.** L'intestazione del replay (`replay_header.py <file>`) dice motore, gioco e mappa. Prima di giocarlo
  la suite cerca il motore in `~/.spring/engine` (e nei motori del launcher di BAR) e se manca lo scarica dalle
  release di RecoilEngine (`recoil_<versione>_amd64-linux.7z`, circa 120 MB estratto); gioco e mappa li chiede a
  `pr-downloader` (quello dei motori di `~/.spring/engine`, con le impostazioni del launcher) in `~/.spring`: una
  versione del gioco costa pochi MB, il pool ha quasi tutto; una mappa da 10 a 100 MB.
- **Saltati, non crash.** Un replay illeggibile, con qualcosa che non si scarica, che si desincronizza o che finisce
  più di 20 secondi prima della sua durata senza la fine della partita è saltato con il motivo: riga in
  `saltate.json` (con `replay` e `motivo`; non toglie la mappa dai giri liberi), esito `replay_illeggibile`,
  `replay_mancano`, `replay_desync` o `replay_corta`. Non conta tra le saltate di fila. Un crash vero si riprova come
  le altre partite.
- **Da dove.** I replay si scaricano a mano dal sito dei replay di BAR (il pulsante del file su ogni replay). Un
  comando per scaricarli non c'è: il sito non ha un modo documentato per elencarli e scaricarli
  (`api.bar-rts.com` è il retro del sito, senza documentazione).

## Dove finiscono i dati

| cartella o file | cosa |
|---|---|
| `dati/<giorno>/<partita>/` | le tabelle della partita in parquet, ognuna con `partita_id`: `partite`, `squadre`, `tipi`, `squadre_tick`, `unita_eventi`, `danni_minuto`, `snapshot`, `comandi` (se accesa), `errori`, `bb_<tipo>` (le righe della scatola nera, una tabella per tipo), `timer` (il riepilogo dei timer del framework); `riassunto.json` |
| `replay/<scheda>/` | i replay messi in coda da `suite replay` |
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

### Le colonne dei replay, e cosa manca

Le tabelle sono le stesse per le partite della suite e per i replay; dove un dato non c'è la colonna resta e vale
nullo. In fondo a `partite`: `origine` (`suite` o `replay`), `comandi` (la tabella accesa o no) e, per i replay,
`partita_vera` (l'identificativo della partita, lo stesso del sito), `data_vera`, `gioco` (la versione),
`durata_vera_s`, `replay` (il file); `engine` è la cartella del motore. Tutte le partite hanno le stesse colonne in
`partite` (nulle dove non servono: un replay non ha commit, una partita libera non ha scheda). In fondo a `squadre`: `giocatore` (il nome, in una colonna sola:
chi analizza la può togliere), `grado`, `abilita` e `incertezza` (dall'intestazione). Nei replay `ai` vale `umano`
o il nome dell'AI, `profilo` è vuoto. Nei replay non ci sono `bb_*` e `timer` (sono di SGO), né `errori` di SGO.
Due differenze di misura: il gestore dei widget del gioco non passa a un widget chi ha fatto un danno, quindi in
`danni_minuto` dei replay l'attaccante è l'ultimo che ha colpito l'unità (`Spring.GetUnitLastAttacker`) e il danno
di un attaccante già morto non si conta; `ai_engine` vale `player` per un umano.

### La tabella `comandi`

Un comando dato a un'unità, una riga: `frame`, `team`, `unit_id`, `def_id` (il tipo dell'unità, come in `tipi`),
`cmd_id` e `comando` (il nome, da `CMD` e dai comandi del gioco; `build` per una costruzione), il bersaglio: un posto
(`x`, `z` in quadrati da 8 elmos, `raggio` per un'area), o un'unità o una feature (`bersaglio_id`, `bersaglio_def_id`,
`bersaglio_tipo` `unita` o `feature`), o un valore (`valore`: uno stato, un numero); `costruisce_def_id` per una
costruzione; `in_coda` (con shift), `opzioni` (le opzioni codificate del motore), `giocatore` (chi l'ha dato; -1 per
il codice), `da_lua` (dato da codice Lua). Lo stesso comando alla stessa unità sullo stesso bersaglio entro 15 frame
dall'ultima riga non si riscrive. Accesa di norma, nei replay e nelle partite della suite; si spegne con
`"comandi": false` in una scheda o `--senza-comandi` nei giri liberi. Quanto pesa, su quattro 4v4 di SGO da 30 minuti
su High Noon (due con, due senza, alternate): 185.000 e 212.000 righe (BARb ne dà sette volte più di SGO), 9,4 e
10,7 MB di CSV, 1,6 e 1,8 MB di parquet; tempo reale 158 e 166 s contro 144 e 164 senza, circa il 5% in più (il 3,5%
a parità di unità in gioco), sotto il 10% che l'avrebbe spenta di norma. Nei replay: 6.000–27.000 righe in una
1v1, una 2v2 o una FFA da 3 di 11–16 minuti (0,3–1,4 MB di CSV), 203.000 in una 8v8 di 23 minuti (10,8 MB di CSV,
1,3 MB di parquet); la 1v1 si rigioca in 23,5 s con e senza la tabella.

## Il controllore

Lo script `controllore.sh`, nella finestra tmux `controllore`, guarda da solo ogni cinque minuti (`suite sorveglia`):
la suite viva e con segni recenti, le partite finite con i dati e senza allarmi, nessuna saltata, memoria e disco (uno
stato che dura conta una volta, quando comincia). Chiama Haiku (una sessione di Claude Code, prompt fisso in
`controllore.md`) solo quando è successo qualcosa (un allarme, una partita saltata, la suite morta o ferma) e una
volta alla fine. Haiku può eseguire solo `suite controllo` e `suite rilancia`: non tocca codice, coda o file. A ogni
chiamata legge cosa è successo dalla sua chiamata precedente (suite viva o no, partite finite con esito ed errori,
partite finite troppo presto, SGO che non costruisce in una partita di almeno 5 minuti o non fa esercito in una di
almeno 10, saltate, memoria e disco) e risponde con la nota del giorno, corta e senza interpretazioni, che
`controllore.sh` scrive in `note/<giorno>.md` (`suite nota -`). Se la suite è morta senza un motivo scritto la
rilancia; la suite non si lascia rilanciare una terza volta di fila (si ferma e scrive perché). Quando la suite è
ferma con un motivo scritto Haiku scrive l'ultima nota e il controllore smette. Il diario: `controllore.log`.

Le regole meccaniche (riprova, salta, fermati, quanti rilanci) stanno nella suite, in `suite.py`: il controllore le
osserva e basta.

## Il pool

`pool.json` viene da `crea_pool.py` (start box ufficiali di BAR, punti di partenza FFA) sui file estratti da
`estrai_partenze.sh` dalle mappe di `~/.spring/maps`. Si rifà solo quando cambiano le mappe.
