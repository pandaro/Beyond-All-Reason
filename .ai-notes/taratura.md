# Taratura complessiva di SGO: una suite di prova «come un allenamento» (utente, 10 dicembre 2026: «un testsuite da far girare al termine delle integrazioni per l'ottimizzazione complessiva, come se ti trainassi»)

Si fa **dopo** le integrazioni (punto 4 della roadmap, «Taratura»), ma alcune regole valgono **da subito**, perché la suite funzioni senza riscrivere il codice.

**Da subito (convenzioni; `--@tune` approvata dall'utente il 10 dicembre 2026)**
- Ogni numero tarabile resta in cima al suo file come `local NOME = valore` (oggi ~400 in SGO, 37 righe segnate TEMPORARY) e porta un **segno nel commento con l'intervallo**: `local EXIT = 0.8 --@tune 0.5 1.2`. Costo zero in partita, nessun interruttore esterno (regola dell'utente): la suite **riscrive le costanti in una copia di lavoro** del gioco, mai nel codice distribuito.
- Le righe scritte della scatola nera (§6) hanno un **formato fisso**: sono anche le misure della suite.
- Seme: oggi è un hash del `GameID` (`loader/types.lua`); da verificare se si fissa dallo startscript, per confrontare due tarature sulle **stesse partite** (meno rumore).

**La suite** (strumenti in `.ai-notes/tools/`, fuori dal gioco)
- *Banco*: mappe scelte per tipo (aperta, crateri e choke come DSD, acqua come Isthmus, lane come Tartar, rilievi come TMA20X, 16 giocatori), formati (1v1, 4v4, 8v8, FFA), avversari (BARb easy → medium → hard, STAI, la versione precedente di SGO). Due livelli: **rapida** (partite piccole e corte, per la ricerca) e **completa** (8v8 da 30 minuti, per la conferma).
- *Punteggio* (dalle righe scritte e dalle statistiche dell'engine, non solo vittoria o sconfitta, che è rumorosa): metallo ucciso / metallo perso, reddito al minuto 10 e 20, mex ed energia persi nei primi 10 minuti, tempo di risposta agli intrusi, sopravvivenza, vittoria; un punteggio composto con pesi decisi dall'utente.
- *Ricerca* (in tre passi, come si fa nella configurazione automatica degli algoritmi):
  1. **screening**: quali parametri contano (uno alla volta ±, o metodo di Morris), sulla suite rapida;
  2. **ottimizzazione** dei pochi che contano con un metodo che regge il rumore (CMA-ES, SPSA o una corsa a eliminazione tipo irace), su semi comuni;
  3. **conferma** sulla suite completa con **mappe tenute da parte** (per non tarare sulle mappe di prova), e regola del campione: la taratura nuova entra solo se batte la precedente.
- *Calibrazione diretta* dove i dati bastano, senza partite in più: le soglie dell'ingaggio (`ENTER`, `EXIT`, coraggio) dai registri `[SGO engage]` (stima contro esito).
- *Motore*: script che lancia N partite headless in parallelo (quante ne regge il PC), con startscript a modello (mappa, squadre, seme), riscrittura delle costanti, lettura dei log, punteggio in JSON, riepilogo corto per il coordinatore.

**Da decidere con l'utente**: pesi del punteggio; avversario di riferimento (BARb di che livello); ore di macchina per giro; quanti parametri tarare (meglio pochi e importanti).
