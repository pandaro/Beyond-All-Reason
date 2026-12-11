#!/usr/bin/env python3
"""I numeri di tempo e di ordini di partite di SGO (ordine dello scheduler di SGO), da infolog o da uscite di
run_engine_game.sh.

Uso: tempi.py <file> ...            una riga per partita, poi mediana (min-max) di ogni colonna

Colonne:
- tot_s: somma dei tempi di tutti i moduli e behaviour (riepilogo dei timer del framework), secondi per partita;
- mil_s, tac_s: MilitaryTM e TacticTM, secondi; mil_max: la chiamata più lunga di MilitaryTM, ms;
- sched_turns, sched_ms: i massimi delle righe «[SGO schedule]» (turni del calendario in un frame, ms in un frame);
- orders, same: ordini a squadre intere e ordini uguali non dati di nuovo (ultima riga del riepilogo militare di ogni
  squadra, sommata), se le righe ci sono;
- outbox: avvisi dell'outbox; loader_err: righe «[AI Loader] error in».
"""

import re
import statistics
import sys

TIMER = re.compile(r"\[Shard timer summary\] name=(\w+) kind=\w+ calls=\d+ min=[\d.]+ max=([\d.]+) avg=[\d.]+ sum=([\d.]+)")
SCHED = re.compile(r"\[SGO schedule\] frame=\d+ turns_max=(\d+) ms_max=([\d.]+)")
TEAM = re.compile(r"\[SGO (?:military\] team=(\d+) frame=\d+ summary|bb\] \d+ (\d+) military) ")
ORDERS = re.compile(r" orders=(\d+)(?: same_orders=(\d+))?")


def read(path):
	tot, mods, sched_turns, sched_ms = 0.0, {}, 0, 0.0
	last = {}
	outbox = loader = 0
	with open(path, errors="replace") as f:
		for line in f:
			m = TIMER.search(line)
			if m:
				name, mx, s = m.group(1), float(m.group(2)), float(m.group(3))
				if name not in mods:
					mods[name] = (s, mx)
					tot += s
				continue
			m = SCHED.search(line)
			if m:
				sched_turns = max(sched_turns, int(m.group(1)))
				sched_ms = max(sched_ms, float(m.group(2)))
				continue
			if "Shard outbox team" in line and "Warning" in line:
				outbox += 1
			if "[AI Loader] error in" in line:
				loader += 1
			t = TEAM.search(line)
			if t:
				o = ORDERS.search(line)
				if o:
					last[t.group(1) or t.group(2)] = (int(o.group(1)), int(o.group(2) or 0))
	orders = sum(v[0] for v in last.values()) if last else None
	same = sum(v[1] for v in last.values()) if last else None
	mil = mods.get("MilitaryTM", (0.0, 0.0))
	return {
		"tot_s": tot / 1000,
		"mil_s": mil[0] / 1000,
		"tac_s": mods.get("TacticTM", (0.0, 0.0))[0] / 1000,
		"mil_max": mil[1],
		"sched_turns": sched_turns,
		"sched_ms": sched_ms,
		"orders": orders,
		"same": same,
		"outbox": outbox,
		"loader_err": loader,
	}


def main():
	rows = [(p, read(p)) for p in sys.argv[1:]]
	if not rows:
		print(__doc__)
		return
	keys = list(rows[0][1].keys())
	print("partita\t" + "\t".join(keys))
	for p, r in rows:
		print(p.rsplit("/", 1)[-1] + "\t" + "\t".join("" if r[k] is None else f"{r[k]:.1f}" for k in keys))
	cells = []
	for k in keys:
		v = [r[k] for _, r in rows if r[k] is not None]
		cells.append(f"{statistics.median(v):.1f} ({min(v):.1f}-{max(v):.1f})" if v else "")
	print("mediana (min-max)\t" + "\t".join(cells))


main()
