### T81 — aria da tutte le parti: caccia, bombardieri, gunship, antiaerea (mobile, fissa, produzione), stop dell'aria, sweep (Opus 5.5, impegno high)

*Perché opus alto*: missioni nuove dell'aria, produzione e antiaerea su più moduli; lungo e **senza l'utente**.

**Regole come T74–T80: niente domande** (scelta più coerente con `decisioni.md` — «Attuatori e combattimento», «Idee dal panorama» n. 12, decisioni sull'aria di T63c — e con `.ai-notes/attuatori.md` §3 e §12, scritta con il perché in una riga); parte bloccata → spenta o tornata indietro, perché, avanti; **risultati e push dopo ogni parte**; priorità se manca tempo: D, 1, 4, 2, 5, 3, 6. Branch **`sgo1`**. Prima riga: il modello. **Risultati corti.** Framework e STAI non si toccano. Numeri nuovi in cima con `--@tune`. Infolog in `~/.spring/infologs/sgo/` con `SGO_TASK=T81`. **Al più due partite** (regola dell'utente).

**Cosa c'è**: ruolo `air` di `StrategyAM` (bandiere) e lab aerei che fanno per lo più caccia (`CompositionTM:fighters`, utente in T63c); ordini `antiair` (light/heavy) → `StaticTM:SetAir`; ordini `bomb` aperti da `strategy_reactions.lua` se una squadra SGO ha l'aria, **ma nessuno li esegue**; in `MilitaryTM` gli aerei fanno squadre d'esercito per `mtype` aria con attack e defense (decisione del 10 dicembre, «fino alle loro missioni»); antiaerea mobile agganciata alle squadre d'attacco (T73b, `AA_PER_ATTACK`); scout aerei con la missione scout (T79).

**D. Diagnosi** (prima di cambiare, sugli infolog di T78–T80 se ci sono righe utili, altrimenti dalle prime partite di questo compito): quanti aerei facciamo e di che tipo, cosa fanno, come muoiono (antiaerea fissa, caccia nemici), quanta aria nemica vediamo e cosa ci distrugge, quanto uccide la nostra antiaerea. Tabella corta.

**1. Caccia, missione `airpatrol`** (`military_airpatrol.lua`): i caccia (aerei che colpiscono l'aria più della terra, come `CompositionTM:fighters`) in PATROL sopra ciò che va protetto (base, ancore, squadre nostre che prendono danni dall'aria, fronte), dove la minaccia aerea nemica vista è più alta; **reazione a evento** all'aria nemica vista (intercetto, poi di nuovo in pattuglia); non attaccano la terra; evitano l'antiaerea nemica (strato A di `ThreatAM`).

**1b. Caccia, regole dell'utente** (10 dicembre 2026): intercettano l'aria nemica **puntando su bombardieri e gunship, non sui caccia** (innocui per noi); **scortano i bombardieri** restandogli intorno (GUARD sul capo della squadra di bombardieri o PATROL intorno a lei) per tutto il viaggio.

**2. Bombardieri, missione `bomb`** (`military_bomb.lua`): gli ordini `bomb` di `StrategyAM` (concentrazione di eco nemica) e, senza ordine, eco nemica preziosa lontana dall'antiaerea; squadre di **unità uguali** partite insieme (come i raid, T80); percorso che evita l'antiaerea (COSTS dallo strato A), ATTACK sull'edificio **che fa più «boom»** (utente): la scelta del bersaglio usa l'esplosione alla morte degli edifici (dai dati delle unità, `ArmyGM`: danno e raggio dell'esplosione) **e la reazione a catena** (gli edifici vicini dentro il raggio che a loro volta esplodono): fusion, advanced fusion, geotermiche di livello 1 e 2, convertitori; **una concentrazione di fusion e advanced fusion è il bersaglio migliore**; le fabbriche sono bersagli buoni ma non i migliori; poi ritorno; con la scorta dei caccia se la minaccia aerea nemica lungo la strada è alta (se facile). Numeri dai dati e dai layer (decisione: non quelli di STAI).

**2b. Scout aerei** (utente): quelli di **livello 1** fanno la missione scout (T79) e **ne servono la metà di quelli di terra** (voluti aerei = 0,5 × voluti di terra); al **livello 2** si usano gli aerei radar/sonar, **che costano**: pochi, come radar volanti sopra il fronte, lontani dall'antiaerea, non per esplorare a caso. Scrivi quali unità sono per fazione.

**3. Gunship**: aerei che colpiscono la terra e non sono bombardieri: squadre come l'esercito (attack, defense) **o raid** se veloci (stesse regole del raid di T80); scegli e motiva.

**4. Antiaerea**: (a) **produzione** in `CompositionTM`: domanda di antiaerea mobile come `RaidWant` (aria nemica vista, danni presi dall'aria dalle nostre squadre, `DamageAM`), curva scritta; (b) agganciata alle squadre d'attacco come in T73b, e anche alle guarnigioni delle ancore che prendono danni dall'aria; (c) **fissa**: `StaticTM` mette l'antiaerea dove ci colpiscono dall'aria (danni aerei per cella) oltre che per gli ordini `antiair`; controlla che le due cose non si contraddicano.

**5. Stop dell'aria** (BARb `aa_threat`): quando l'antiaerea nemica (metallo delle statiche e mobili che colpiscono l'aria, visto o ricordato) supera una quota della nostra aria, la produzione d'aria cala (peso del ruolo `air` e dei lab aerei in `TacticTM`, `CompositionTM`); si riprende quando scende. Curva scritta.

**6. Sweep** (decisione: sweep = scout): gli ordini `sweep` di `StrategyAM` (zone con mine) li esegue la missione scout con l'unità più economica che passa sopra la zona (qualche MOVE che la attraversa); riga `sweep`.

**7. Scatola nera e partite**: righe `air` (missione, bersaglio, esito), `bomb`, `airpatrol` (intercetti), antiaerea prodotta e uccisioni; `blackbox.py`: aerei per tipo, morti e cause, aria nemica vista, uccisioni della nostra antiaerea, bombe e metallo eco ucciso. **Due partite**: **Eight Horses a** e **All That Glitters a** (confronto con T80), 8 SGO contro 8 BARb easy, 30 minuti. Tabella e due righe di lettura.

**8. Controlli** dopo ogni parte con codice: `lx test` nei due ordini e con `--shuffle`, StyLua, luacheck, EmmyLua sui file toccati, `run_engine_tests.sh`.
