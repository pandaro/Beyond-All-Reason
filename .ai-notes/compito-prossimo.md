### T82 — composizione contro BARb e unità ferme in base che non intervengono (Opus 5.5, impegno high)

*Perché opus alto*: diagnosi su più partite e correzioni in produzione (`CompositionTM`) e in `MilitaryTM`; lungo e **senza l'utente**.

**Regole come T74–T81: niente domande** (scelta più coerente con `decisioni.md` e `.ai-notes/attuatori.md` §11–12, scritta con il perché in una riga); parte bloccata → spenta o tornata indietro, perché, avanti; **risultati e push dopo ogni parte**; priorità se manca tempo: D1, D2, 1, 2. Branch **`sgo1`**. Prima riga: il modello. **Risultati corti.** Framework e STAI non si toccano. Numeri nuovi in cima con `--@tune`. Infolog in `~/.spring/infologs/sgo/` con `SGO_TASK=T82`. **Al più due partite.** La concentrazione fra alleati è **sospesa** (utente: due SGO lontane attraverserebbero la mappa per lo stesso bersaglio; la ripensa lui).

**Perché**: da T74 il combattimento resta **1 : 3** in metallo ucciso/perso, anche negli ingaggi scelti (stima ≥ 1,2) siamo solo in pari; e l'utente vede **unità ferme in base che stentano a intervenire** (`attuatori.md` §11).

**D1. Diagnosi della composizione** (sugli infolog di T78–T81 in `~/.spring/infologs/sgo/`, righe `fallen`, `engage`, `composition`; aggiungi righe se mancano): per fazione e livello, **cosa produciamo** (tipi, metallo, quote: raider, pesanti, antiaerea, artiglieria, supporto) e **cosa produce BARb** (dai nemici visti, `EnemyAM`), e per tipo nostro: metallo perso, metallo ucciso negli ingaggi in cui c'era, dps e hp per metallo (`ArmyGM`). Domande: produciamo unità che valgono meno a parità di metallo? troppe leggere o troppo poco varie? rispondiamo a ciò che schiera il nemico (contro-unità)? Tabella corta e tre righe di lettura.

**D2. Diagnosi delle unità ferme**: per ogni nemico visto entro `BASE_REACT` (in cima, per esempio 2000) dalla nostra roba, quante nostre unità armate libere (in formazione, all'ancora, al rally) erano entro quella distanza, **quanto ci hanno messo a muoversi** e perché non si sono mosse (stato della squadra, `Need` non raggiunto, turno, `mayOrder`, fuori dal raggio dell'ancora `ANCHOR_RADIUS`, nessun evento). Tabella corta.

**1. Correzione della composizione**, la più chiara dalla diagnosi D1 (per esempio: valore per metallo nella scelta delle unità, contro-unità a ciò che il nemico schiera, quote fra tipi); scrivi cosa e perché.

**2. Unità pronte a intervenire**, la correzione più chiara dalla D2 (per esempio: **ogni unità armata libera** — in formazione, all'ancora, al rally — reagisce **a evento** a un nemico visto vicino alla nostra roba entro `BASE_REACT`, se la stima locale lo regge, senza aspettare il `Need` della squadra né il turno; poi torna); scrivi cosa e perché.

**3. Partite**: **All That Glitters a** (confronto con T81) e **Eight Horses a** (confronto con T80), 8 SGO contro 8 BARb easy, 30 minuti. Tabella: composizione nostra contro BARb (quote), metallo ucciso/perso per tipo, tempo di reazione delle unità ferme (mediana), ingaggi sotto 0,8, metallo ucciso/perso al 10, 20, 30, esito. Due righe di lettura.

**4. Controlli** dopo ogni parte con codice: `lx test` nei due ordini e con `--shuffle`, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.
