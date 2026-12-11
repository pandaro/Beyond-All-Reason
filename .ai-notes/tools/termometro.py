#!/usr/bin/env python3
"""Il termometro di una serie di partite di SGO (ordine SGO 3, §3.2): i numeri di ogni partita e, per la serie, mediana,
minimo e massimo. Con due serie, per ogni numero il giudizio del §3.3: «migliorato» o «peggiorato» solo se la mediana
della serie dopo sta fuori dall'intervallo minimo–massimo della serie prima, altrimenti «non distinguibile».

Uso: .ai-notes/tools/termometro.py <infolog> ...                      una serie
     .ai-notes/tools/termometro.py <infolog> ... -- <infolog> ...     la serie prima, -- , la serie dopo

Le partite sono quelle di run_engine_game.sh con DebugGM.BLACKBOX = true (righe «[SGO bb]», lette da blackbox.py).
I numeri, sommati sulle squadre SGO della partita salvo dove è detto «medio» (media per squadra SGO):
- unità per viaggio, mediana: attacco (missione attack), difesa (missioni defense e hold);
- metallo ucciso e perso ai minuti 10, 20, 30 (righe kill e lost di DamageAM);
- metallo perso dalla difesa nei minuti 10–20: il perso delle righe engage di missione defense finite in quei minuti
  (metallo della nostra alleanza morto vicino all'ingaggio, come nel controllo del blocco 2); a parte, il metallo delle
  sole unità nostre morte in quei minuti con missione defense o hold (righe fallen);
- ingaggi di difesa: quanti, mediana delle unità, ucciso/perso; unità morte in formazione (righe fallen);
- ingaggi per fascia della stima d'ingresso (righe engage): quanti, metallo ucciso e perso vicino;
- metallo prodotto e in esercito, medio, ai minuti 10, 20, 25, 30 (righe team);
- metallo perso in costruttori (righe lost, classe builder) entro il minuto 20;
- tempi di MilitaryTM e TacticTM (somma s, massimo ms, picchi) dal riepilogo dei timer del framework;
- righe [AI Loader] error, [SGO order] e avvisi dell'outbox; esito.
Una partita finita prima di un minuto non ha i numeri di quel minuto (vuoto).
"""

import os
import re
import statistics
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blackbox  # noqa: E402

FPM = blackbox.FRAMES_PER_MINUTE
DEFENSE = ("defense", "hold")
TIMER = re.compile(r"\[Shard timer summary\] name=(\w+) kind=\w+ calls=\d+ min=[\d.]+ max=([\d.]+) avg=[\d.]+ sum=([\d.]+) spikes=(\d+)")
# the numbers in the order of the tables; better: "up" if a higher number is better, "down" if lower, None if neither
KEYS = [
    ("unità per attacco (mediana)", "up"),
    ("unità per difesa (mediana)", "up"),
    ("viaggi d'attacco", None),
    ("viaggi di difesa", None),
    ("ucciso min 10", "up"),
    ("perso min 10", "down"),
    ("ucciso min 20", "up"),
    ("perso min 20", "down"),
    ("ucciso min 30", "up"),
    ("perso min 30", "down"),
    ("perso dalla difesa min 10–20", "down"),
    ("unità di difesa morte min 10–20 (metallo)", "down"),
    ("ingaggi di difesa", None),
    ("unità per ingaggio di difesa (mediana)", "up"),
    ("ucciso/perso negli ingaggi di difesa", "up"),
    ("morti in formazione", "down"),
    ("ucciso/perso negli ingaggi", "up"),
    ("ingaggi sotto 0,8", None),
    ("ucciso/perso sotto 0,8", "up"),
    ("ingaggi 0,8–2", None),
    ("ucciso/perso 0,8–2", "up"),
    ("ingaggi ≥ 2", None),
    ("ucciso/perso ≥ 2", "up"),
    ("metallo prodotto medio min 10", "up"),
    ("metallo prodotto medio min 20", "up"),
    ("metallo prodotto medio min 25", "up"),
    ("metallo prodotto medio min 30", "up"),
    ("esercito medio min 10", "up"),
    ("esercito medio min 20", "up"),
    ("esercito medio min 25", "up"),
    ("esercito medio min 30", "up"),
    ("perso in costruttori min 20", "down"),
    ("MilitaryTM s", "down"),
    ("MilitaryTM max ms", "down"),
    ("MilitaryTM picchi", "down"),
    ("TacticTM s", "down"),
    ("[AI Loader] error", "down"),
    ("[SGO order]", "down"),
    ("avvisi outbox", "down"),
    ("minuto di fine", None),
]


def ratio(killed, lost):
    return killed / lost if lost else None


def numbers(path):
    game = blackbox.Game(path)
    out = {}
    sgo = game.sgo
    attack, defense = [], []
    for team in sgo:
        for frame, data in game.rows(team, "mission"):
            units = blackbox.num(data.get("units"))
            if data.get("mission") == "attack":
                attack.append(units)
            elif data.get("mission") in DEFENSE:
                defense.append(units)
    out["unità per attacco (mediana)"] = statistics.median(attack) if attack else None
    out["unità per difesa (mediana)"] = statistics.median(defense) if defense else None
    out["viaggi d'attacco"] = len(attack)
    out["viaggi di difesa"] = len(defense)
    end = game.over[0] if game.over else game.last_frame
    for minute in (10, 20, 30):
        if end + FPM / 2 < minute * FPM:
            out["ucciso min %d" % minute] = out["perso min %d" % minute] = None
            continue
        out["ucciso min %d" % minute] = sum(game.metal(t, "kill", minute) for t in sgo)
        out["perso min %d" % minute] = sum(game.metal(t, "lost", minute) for t in sgo)
    fallen, forming = 0.0, 0
    for team in sgo:
        for frame, data in game.rows(team, "fallen"):
            if 10 * FPM <= frame < 20 * FPM and data.get("mission") in DEFENSE:
                fallen += blackbox.num(data.get("metal"))
            forming += data.get("place") == "forming"
    rows = blackbox.engagements(game)
    near, units, defense = 0.0, [], [0, 0]
    for team in sgo:
        for frame, data in game.rows(team, "engage"):
            if data.get("mission") != "defense":
                continue
            units.append(blackbox.num(data.get("units")))
            defense[0] += blackbox.num(data.get("killed"))
            defense[1] += blackbox.num(data.get("lost"))
            if 10 * FPM <= frame < 20 * FPM:
                near += blackbox.num(data.get("lost"))
    full = end >= 20 * FPM - FPM / 2
    out["perso dalla difesa min 10–20"] = near if full else None
    out["unità di difesa morte min 10–20 (metallo)"] = fallen if full else None
    out["ingaggi di difesa"] = len(units)
    out["unità per ingaggio di difesa (mediana)"] = statistics.median(units) if units else None
    out["ucciso/perso negli ingaggi di difesa"] = ratio(defense[0], defense[1])
    out["morti in formazione"] = forming
    bands = {"all": [0, 0, 0], "low": [0, 0, 0], "mid": [0, 0, 0], "high": [0, 0, 0]}
    for data in rows:
        estimate = blackbox.num(data.get("estimate"))
        band = "low" if estimate < 0.8 else "mid" if estimate < 2 else "high"
        for key in ("all", band):
            bands[key][0] += 1
            bands[key][1] += blackbox.num(data.get("killed"))
            bands[key][2] += blackbox.num(data.get("lost"))
    out["ucciso/perso negli ingaggi"] = ratio(bands["all"][1], bands["all"][2])
    for key, name in (("low", "sotto 0,8"), ("mid", "0,8–2"), ("high", "≥ 2")):
        out["ingaggi " + name] = bands[key][0]
        out["ucciso/perso " + name] = ratio(bands[key][1], bands[key][2])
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


def verdict(before, after, better):
    if before is None or after is None:
        return "–"
    median = after[0]
    if before[1] <= median <= before[2]:
        return "non distinguibile"
    if better is None:
        return "più alto" if median > before[2] else "più basso"
    up = median > before[2]
    return "migliorato" if up == (better == "up") else "peggiorato"


def series(paths):
    games = [numbers(p) for p in paths]
    return games, {key: stats([g[0].get(key) for g in games]) for key, _ in KEYS}


def main(args):
    if not args:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    if "--" in args:
        cut = args.index("--")
        first, second = args[:cut], args[cut + 1 :]
    else:
        first, second = args, []
    before_games, before = series(first)
    print("Serie: %d partite" % len(first))
    print()
    print("| partita | esito |")
    print("|---|---|")
    for path, (_, outcome) in zip(first + second, before_games + (series(second)[0] if second else [])):
        print("| %s | %s |" % (os.path.basename(path), outcome))
    print()
    if not second:
        print("| numero | mediana (min–max) | " + " | ".join("p%d" % (n + 1) for n in range(len(first))) + " |")
        print("|---|---|" + "---|" * len(first))
        for key, _ in KEYS:
            print("| %s | %s | " % (key, triple(before[key])) + " | ".join(fmt(g[0].get(key)) for g in before_games) + " |")
        return 0
    _, after = series(second)
    print("| numero | prima: mediana (min–max) | dopo: mediana (min–max) | giudizio |")
    print("|---|---|---|---|")
    for key, better in KEYS:
        print("| %s | %s | %s | %s |" % (key, triple(before[key]), triple(after[key]), verdict(before[key], after[key], better)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
