# SGO — catalogo delle griglie (fase 2 della roadmap, bozza del coordinatore, 30 novembre 2026)

Solo progetto, nessun codice. Da discutere con l'utente; niente diventa compito senza il suo ok.
Le griglie usano le primitive di `GridGM` (T27): layer sparso (`GridLayer`), layer denso (`GridDense`), `Flood`/`Regions`, `AreaCells`/`RingCells`, `Spread`.

## 1. Le domande dell'overview

Ogni griglia esiste perché l'overview (o un modulo) fa una domanda. Se una griglia non risponde a nessuna domanda, non si fa.

| # | Domanda | Griglie |
| --- | --- | --- |
| D1 | Dove può andare ogni tipo di unità? | TERRAIN, NETWORKS |
| D2 | Dove si può costruire, e quanto? | BUILDABLE |
| D3 | Dove sono le risorse, quali sono libere e sicure? | RESOURCES, OWN, ENEMY_STATIC, THREAT |
| D4 | Dove è pericoloso, per strato (superficie, aria, sommerso)? | THREAT |
| D5 | Cosa controlliamo noi, cosa il nemico, cosa è neutrale, dov'è la frontiera? | INFLUENCE / TERRITORY |
| D6 | Dove sta il nemico, quanto vale, dov'è la sua base, cosa si muove? | ENEMY_MOBILE, ENEMY_STATIC, BLOBS |
| D7 | Cosa non vediamo da troppo tempo? | SCOUTED |
| D8 | Dove perdiamo unità? | DAMAGE |
| D9 | Dove espandere l'economia adesso? | ECO_ZONES |
| D10 | Quali punti contano (gruppi di risorse, passaggi stretti) e di chi sono? | CONTROL_POINTS, CHOKES |
| D11 | Cosa copre la nostra difesa? | COVER |

## 2. Schede

Ritmo: **S** statica (una volta, in `Init`), **E** a eventi, **P** periodica (a turni dello scheduler).

### Statiche (ambito global, una volta per partita)

| Griglia | Contenuto per cella | Layer | Ritmo | Chi la usa | Note |
| --- | --- | --- | --- | --- | --- |
| TERRAIN | altezza minima e massima, profondità dell'acqua, pendenza; per ogni mtype la frazione percorribile (più punti per cella, non solo il centro) | denso | S | MapGM, NETWORKS, BUILDABLE, path | da `maphst` (`cellHeights`, `moveLayerTest`) |
| NETWORKS | per ogni mtype il numero della rete connessa | denso (uno per mtype) | S | tutti i moduli che muovono unità | `Regions` sopra TERRAIN; sostituisce `TopologyFooded` |
| BUILDABLE | quanto spazio costruibile c'è (prova con una sagoma grande, idea delle zone di economia) | denso | S | ECO_ZONES, builder | costo d'`Init` da misurare |
| RESOURCES | spot di metallo e geo, metallo totale della cella; gruppi di spot (hotSpots) | sparso | S | builder, CONTROL_POINTS, ECO_ZONES | da `maphst` (`metalScan`, `geoScan`, `hotSpotter`) |
| CHOKES | passaggi stretti fra regioni, per mtype | sparso | S | CONTROL_POINTS, difesa, raid | la più difficile; voce a parte, dopo le altre |

### Dinamiche

| Griglia | Contenuto per cella | Ambito | Layer | Ritmo | Chi la usa |
| --- | --- | --- | --- | --- | --- |
| ENEMY_MOBILE | metallo delle unità mobili nemiche per strato, armate e no, velocità | ally | sparso | P | THREAT, BLOBS, overview |
| ENEMY_STATIC | edifici e torri nemiche: metallo, gittata per strato, fabbriche | ally | sparso | E (visto in LOS, morto) | THREAT, TERRITORY, bersagli |
| OWN | le nostre unità e i nostri edifici: metallo, costruttori | team | sparso | E o P | TERRITORY, ECO_ZONES, overview |
| ALLY | come OWN, per tutta l'alleanza (umani compresi) | ally | sparso | P | TERRITORY |
| SCOUTED | ultimo frame in cui la cella era in vista (età dell'informazione) | ally | denso | P | scout, overview |
| DAMAGE | danni subiti, con decadimento nel tempo | ally | sparso | E + decadimento | ritirata, pericolo dei mobili |

### Derivate

| Griglia | Da cosa | Ambito | Layer | Ritmo | Chi la usa |
| --- | --- | --- | --- | --- | --- |
| THREAT | `Spread` delle torri (ENEMY_STATIC, gittata e metallo) e dei mobili (ENEMY_MOBILE), per strato | ally | denso (uno per strato) | E per le torri, P per i mobili | raid, attacco, builder, comandante |
| COVER | come THREAT, dalle nostre torri | ally | denso (uno per strato) | E | difesa, ECO_ZONES |
| INFLUENCE / TERRITORY | influenza nostra meno influenza nemica: amico, nemico, neutrale, frontiera | ally | denso | P lento | overview, espansione |
| ECO_ZONES | `Regions` su BUILDABLE ∩ territorio amico o neutrale ∩ THREAT basso; calcolate per alleanza, assegnate ai team | ally (assegnazione per team) | sparso + lista di regioni | P lento | builder |
| BLOBS | `Regions` su ENEMY_MOBILE / ENEMY_STATIC | ally | lista di regioni | P | attacco, raid, bomber |
| CONTROL_POINTS | gruppi di risorse e strozzature, con lo stato del territorio | ally | lista | P lento | overview |

## 3. Risposte dell'utente (30 novembre 2026)

1. **Strati**: superficie, aria, sommerso (come i GAS di STAI), salvo proposte migliori. Nota del coordinatore: sono anche i tre gruppi di bersagli delle armi, quindi una griglia per strato risponde a «questa arma mi colpisce qui?».
2. **ECO_ZONES per team**; se un team muore le sue zone si spartiscono. Nota del coordinatore: le zone si calcolano per alleanza (una lista sola, niente sovrapposizioni) e si **assegnano** ai team; alla morte di un team le sue zone tornano libere e gli altri le prendono.
3. **SCOUTED**: la soluzione più economica e sicura. Proposta del coordinatore: chiedere all'engine se il centro della cella è in vista per la nostra alleanza (quello che il giocatore vede davvero, quindi niente imbrogli), poche celle a ogni turno; ricavarlo dalle nostre unità costerebbe di più e sarebbe meno esatto. Da confermare con una misura.
4. **CHOKES**: dopo le altre.

## 4. Ordine di costruzione proposto

TERRAIN → NETWORKS → RESOURCES → BUILDABLE (statiche, fase 3); poi ArmyHST; poi ENEMY_STATIC, ENEMY_MOBILE, OWN, DAMAGE, SCOUTED (fase 4); poi THREAT, COVER, TERRITORY, BLOBS, ECO_ZONES, CONTROL_POINTS (fase 5); CHOKES per ultime.

## 5. Appunti dell'utente

- **Economia avanzata, base per scalare** (1 dicembre 2026, per ECO_ZONES): una cella piena di nano (in una cella da 256 elmo ne stanno 5 × 5 = 25: footprint 48 × 48) con intorno celle di fusion o advanced fusion e convertitori avanzati.
