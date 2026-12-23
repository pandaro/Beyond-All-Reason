#!/usr/bin/env python3
"""Il termometro di una serie di partite di SGO (ordine SGO 3, §3.2): i numeri di ogni partita e, per la serie, mediana,
minimo e massimo. Con due serie niente giudizio: le coppie, la partita i della prima con la partita i della seconda (lo
stesso startscript prima e dopo), il valore prima e dopo, e in quante coppie il numero sale, scende o resta uguale (solo
quelle dove tutti e due i valori ci sono). Se le due serie non hanno lo stesso numero di partite lo dice e non fa coppie:
solo mediana, minimo e massimo di ognuna.

Uso: .ai-notes/tools/termometro.py <infolog> ...                      una serie
     .ai-notes/tools/termometro.py <infolog> ... -- <infolog> ...     la serie prima, -- , la serie dopo

Le partite sono quelle di run_engine_game.sh con DebugGM.BLACKBOX = true (righe «[SGO bb]», lette da blackbox.py).
I numeri, sommati sulle squadre SGO della partita salvo dove è detto «medio» (media per squadra SGO):
- metallo ucciso e perso ai minuti 10, 20, 30 (righe kill e lost di DamageAM);
- unità dell'esercito morte (righe fallen, senza esploratori, feriti e unità di appoggio);
- metallo prodotto e in esercito, medio, ai minuti 10, 20, 25, 30 (righe team);
- metallo perso in costruttori (righe lost, classe builder) entro il minuto 20;
- tempi di MilitaryTM e TacticTM (somma s, massimo ms, picchi) dal riepilogo dei timer del framework;
- righe [AI Loader] error, [SGO order] e avvisi dell'outbox; esito.
Una partita finita prima di un minuto non ha i numeri di quel minuto («–»).
Con due serie le somme su tutta la partita (SUMS: morti dell'esercito, secondi di MilitaryTM e TacticTM) sono al minuto
di partita giocata, perché le partite durano diversamente.
"""

import os
import re
import statistics
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blackbox  # noqa: E402

FPM = blackbox.FRAMES_PER_MINUTE
TIMER = re.compile(r"\[Shard timer summary\] name=(\w+) kind=\w+ calls=\d+ min=[\d.]+ max=([\d.]+) avg=[\d.]+ sum=([\d.]+) spikes=(\d+)")
# the numbers in the order of the tables
KEYS = [
    "ucciso min 10",
    "perso min 10",
    "ucciso min 20",
    "perso min 20",
    "ucciso min 30",
    "perso min 30",
    "morti dell'esercito",
    "metallo prodotto medio min 10",
    "metallo prodotto medio min 20",
    "metallo prodotto medio min 25",
    "metallo prodotto medio min 30",
    "esercito medio min 10",
    "esercito medio min 20",
    "esercito medio min 25",
    "esercito medio min 30",
    "perso in costruttori min 20",
    "MilitaryTM s",
    "MilitaryTM max ms",
    "MilitaryTM picchi",
    "TacticTM s",
    "[AI Loader] error",
    "[SGO order]",
    "avvisi outbox",
    "minuto di fine",
]
# the sums of the whole game: with two series they are by minute played (the name of the row, what a unit counts)
SUMS = {
    "morti dell'esercito": ("morti dell'esercito al minuto", 1),
    "MilitaryTM s": ("MilitaryTM ms al minuto", 1000),
    "TacticTM s": ("TacticTM ms al minuto", 1000),
}


def numbers(path):
    game = blackbox.Game(path)
    out = {}
    sgo = game.sgo
    end = game.over[0] if game.over else game.last_frame
    for minute in (10, 20, 30):
        if end + FPM / 2 < minute * FPM:
            out["ucciso min %d" % minute] = out["perso min %d" % minute] = None
            continue
        out["ucciso min %d" % minute] = sum(game.metal(t, "kill", minute) for t in sgo)
        out["perso min %d" % minute] = sum(game.metal(t, "lost", minute) for t in sgo)
    out["morti dell'esercito"] = sum(blackbox.in_army(d) for t in sgo for _, d in game.rows(t, "fallen"))
    for minute in (10, 20, 25, 30):
        produced, army = [], []
        for team in sgo:
            data = game.team_at(team, minute)
            if data:
                produced.append(blackbox.num(data.get("metal_produced")))
                army.append(blackbox.num(data.get("army_metal")))
        out["metallo prodotto medio min %d" % minute] = statistics.mean(produced) if produced else None
        out["esercito medio min %d" % minute] = statistics.mean(army) if army else None
    builders = 0.0
    for team in sgo:
        for frame, data in game.rows(team, "lost", 20):
            if data.get("class") == "builder":
                builders += blackbox.num(data.get("metal"))
    out["perso in costruttori min 20"] = builders
    timers, errors, orders, outbox = {}, 0, 0, 0
    with open(path, errors="replace") as handle:
        for line in handle:
            match = TIMER.search(line)
            if match and match.group(1) not in timers:
                timers[match.group(1)] = (float(match.group(3)) / 1000, float(match.group(2)), int(match.group(4)))
            elif "[AI Loader] error in " in line:
                errors += 1
            elif "[SGO order]" in line:
                orders += 1
            elif "outbox" in line.lower() and "dropped" in line.lower():
                outbox += 1
    military = timers.get("MilitaryTM", (None, None, None))
    out["MilitaryTM s"], out["MilitaryTM max ms"], out["MilitaryTM picchi"] = military
    out["TacticTM s"] = timers.get("TacticTM", (None,))[0]
    out["[AI Loader] error"], out["[SGO order]"], out["avvisi outbox"] = errors, orders, outbox
    out["minuto di fine"] = end / FPM
    if game.over:
        winners = game.over[1]
        ally = game.ally.get(sgo[0]) if sgo else None
        outcome = "vinta" if ally in winners else "persa"
        outcome += " min %.1f" % (game.over[0] / FPM)
    else:
        outcome = "aperta, SGO vive %d/%d" % (game.alive(sgo), len(sgo))
    return out, outcome


def stats(values):
    values = [v for v in values if v is not None]
    if not values:
        return None
    return statistics.median(values), min(values), max(values)


def fmt(value):
    if value is None:
        return "–"
    if abs(value) >= 100:
        return "{:,.0f}".format(value).replace(",", ".")
    return ("%.2f" % value).rstrip("0").rstrip(".").replace(".", ",")


def triple(s):
    return "–" if s is None else "%s (%s–%s)" % (fmt(s[0]), fmt(s[1]), fmt(s[2]))


def series(paths):
    games = [numbers(p) for p in paths]
    return games, {key: stats([g[0].get(key) for g in games]) for key in KEYS}


def by_minute(games):
    """the games for the comparison: the sums of the whole game (SUMS) by minute played"""
    out = []
    for values, _ in games:
        values = dict(values)
        for key, (_, scale) in SUMS.items():
            if values[key] is not None:
                values[key] = values[key] * scale / values["minuto di fine"] if values["minuto di fine"] else None
        if values["ucciso min 20"] is None:  # finished before the minute 20: neither this sum is there
            values["perso in costruttori min 20"] = None
        out.append(values)
    return out


def compare(first, second):
    """two series: the games in pairs, the one i of the first with the one i of the second; no judgement"""
    before_games, after_games = [numbers(p) for p in first], [numbers(p) for p in second]
    before, after = by_minute(before_games), by_minute(after_games)
    names = {key: SUMS[key][0] if key in SUMS else key for key in KEYS}
    if len(first) != len(second):
        print("Niente coppie: %d partite prima, %d dopo" % (len(first), len(second)))
        print()
        print("| partita | esito |")
        print("|---|---|")
        for path, (_, outcome) in zip(first + second, before_games + after_games):
            print("| %s | %s |" % (os.path.basename(path), outcome))
        print()
        print("| numero | prima: mediana (min–max) | dopo: mediana (min–max) |")
        print("|---|---|---|")
        for key in KEYS:
            print("| %s | %s | %s |" % (names[key], *(triple(stats([g[key] for g in games])) for games in (before, after))))
        return
    print("Coppie: %d" % len(first))
    print()
    print("| coppia | prima | esito | dopo | esito |")
    print("|---|---|---|---|---|")
    for n, (path, path2, game, game2) in enumerate(zip(first, second, before_games, after_games), 1):
        print("| c%d | %s | %s | %s | %s |" % (n, os.path.basename(path), game[1], os.path.basename(path2), game2[1]))
    print()
    print("| numero | sale | scende | uguale | " + " | ".join("c%d" % (n + 1) for n in range(len(first))) + " |")
    print("|---|---|---|---|" + "---|" * len(first))
    for key in KEYS:
        pairs = [(b[key], a[key]) for b, a in zip(before, after)]
        both = [(b, a) for b, a in pairs if b is not None and a is not None]
        same = sum(fmt(b) == fmt(a) for b, a in both)  # equal as the table shows them
        up = sum(a > b and fmt(b) != fmt(a) for b, a in both)
        counts = (up, len(both) - up - same, same)
        cells = " | ".join("%s → %s" % (fmt(b), fmt(a)) for b, a in pairs)
        print("| %s | %d | %d | %d | %s |" % (names[key], *counts, cells))


def main(args):
    if not args:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    if "--" in args:
        cut = args.index("--")
        compare(args[:cut], args[cut + 1 :])
        return 0
    games, all_stats = series(args)
    print("Serie: %d partite" % len(args))
    print()
    print("| partita | esito |")
    print("|---|---|")
    for path, (_, outcome) in zip(args, games):
        print("| %s | %s |" % (os.path.basename(path), outcome))
    print()
    print("| numero | mediana (min–max) | " + " | ".join("p%d" % (n + 1) for n in range(len(args))) + " |")
    print("|---|---|" + "---|" * len(args))
    for key in KEYS:
        print("| %s | %s | " % (key, triple(all_stats[key])) + " | ".join(fmt(g[0].get(key)) for g in games) + " |")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
