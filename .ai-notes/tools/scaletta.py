#!/usr/bin/env python3
"""La scaletta di costruzione di SGO (ordine SGO 4, §4 e B0): per ogni squadra SGO di ogni partita il frame del primo
laboratorio, del primo e del quinto estrattore, della prima nano, della prima torre e del primo laboratorio di livello 2;
gli edifici finiti per classe ai minuti 5, 10 e 15; il metallo prodotto al minuto 10 (riga team della scatola nera); per
partita i tempi di TacticTM, BuildersTM, LabsTM, StaticTM (o PlacementTM), CompositionTM e BuildingsTM dal riepilogo dei
timer del framework. Per la serie: mediana, minimo e massimo (le squadre di tutte le partite insieme per la scaletta, le
partite per i tempi). Con due serie separate da --, per ogni numero «dentro» o «fuori» dall'intervallo della prima.

Uso: .ai-notes/tools/scaletta.py <infolog> ... [-- <infolog> ...]

Le righe sono quelle di engine_game_gadget.lua (partite di run_engine_game.sh) o di sgo_scene_gadget.lua (scena
«costruzione» del banco): «[SHARD-GAME] built frame=F team=T ai=A class=C def=D» e «[SHARD-GAME] buildings minute=M
team=T ai=A def=n ...». Un numero che una squadra non raggiunge (nessuna torre) è vuoto e non entra nella mediana; quante
squadre lo raggiungono è nella colonna «squadre».
"""

import os
import re
import statistics
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blackbox  # noqa: E402
import termometro  # noqa: E402

BUILT = re.compile(r"\[SHARD-GAME\] built frame=(\d+) team=(\d+) ai=(\S+) class=(\w+) def=(\S+)")
BUILDINGS = re.compile(r"\[SHARD-GAME\] buildings minute=(\d+) team=(\d+) ai=(\S+) ?(.*)$")
CLASSES = ("lab", "lab2", "mex", "nano", "tower", "other")
MODULES = ("TacticTM", "BuildersTM", "LabsTM", "StaticTM", "PlacementTM", "CompositionTM", "BuildingsTM")
MINUTES = (5, 10, 15)
KEYS = [
    "frame primo laboratorio",
    "frame primo estrattore",
    "frame quinto estrattore",
    "frame prima nano",
    "frame prima torre",
    "frame primo laboratorio di livello 2",
] + ["%s min %d" % (c, m) for m in MINUTES for c in CLASSES] + ["metallo prodotto min 10"]


def classify(name, CLASS_OF):
    return CLASS_OF.get(name, "other")


def game_numbers(path):
    """team -> numbers of the ladder; the timers of the game (name -> seconds, max ms)"""
    FIRSTS, COUNTS, CLASS_OF, timers = {}, {}, {}, {}
    with open(path, errors="replace") as handle:
        for line in handle:
            match = BUILT.search(line)
            if match and match.group(3) == "SGO":
                frame, team, cls, name = int(match.group(1)), int(match.group(2)), match.group(4), match.group(5)
                CLASS_OF[name] = cls
                FIRSTS.setdefault(team, {}).setdefault(cls, []).append(frame)
                continue
            match = BUILDINGS.search(line)
            if match and match.group(3) == "SGO":
                minute, team = int(match.group(1)), int(match.group(2))
                counts = {}
                for token in match.group(4).split():
                    name, count = token.split("=")
                    counts[name] = int(count)
                COUNTS.setdefault(team, {})[minute] = counts
                continue
            match = termometro.TIMER.search(line)
            if match and match.group(1) not in timers:
                timers[match.group(1)] = (float(match.group(3)) / 1000, float(match.group(2)))
    game = blackbox.Game(path)
    out = {}
    for team in sorted(set(FIRSTS) | set(COUNTS)):
        FIRST = FIRSTS.get(team, {})

        def nth(cls, n):
            frames = sorted(FIRST.get(cls, []))
            return frames[n - 1] if len(frames) >= n else None

        numbers = {
            "frame primo laboratorio": nth("lab", 1),
            "frame primo estrattore": nth("mex", 1),
            "frame quinto estrattore": nth("mex", 5),
            "frame prima nano": nth("nano", 1),
            "frame prima torre": nth("tower", 1),
            "frame primo laboratorio di livello 2": nth("lab2", 1),
        }
        for minute in MINUTES:
            counts = COUNTS.get(team, {}).get(minute)
            for cls in CLASSES:
                key = "%s min %d" % (cls, minute)
                if counts is None:
                    numbers[key] = None
                else:
                    numbers[key] = sum(n for name, n in counts.items() if classify(name, CLASS_OF) == cls)
        data = game.team_at(team, 10)
        numbers["metallo prodotto min 10"] = blackbox.num(data["metal_produced"]) if data else None
        out[team] = numbers
    return out, timers


def series(paths):
    teams, timers = [], []
    for path in paths:
        numbers, times = game_numbers(path)
        teams += list(numbers.values())
        timers.append(times)
    ladder = {key: ([t[key] for t in teams if t.get(key) is not None], len(teams)) for key in KEYS}
    times = {}
    for name in MODULES:
        seconds = [t[name][0] for t in timers if name in t]
        peaks = [t[name][1] for t in timers if name in t]
        if seconds:
            times[name + " s"] = seconds
            times[name + " max ms"] = peaks
    return ladder, times, len(paths)


def triple(values):
    s = termometro.stats(values)
    return termometro.triple(s)


def inside(before, after):
    b, a = termometro.stats(before), termometro.stats(after)
    if b is None or a is None:
        return "–"
    if b[1] <= a[0] <= b[2]:
        return "dentro"
    return "sopra" if a[0] > b[2] else "sotto"


def main(args):
    if not args:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    first, second = (args[: args.index("--")], args[args.index("--") + 1 :]) if "--" in args else (args, [])
    ladder, times, games = series(first)
    if not second:
        print("Scaletta di costruzione: %d partite, squadre SGO di tutte insieme" % games)
        print()
        print("| numero | mediana (min–max) | squadre |")
        print("|---|---|---|")
        for key in KEYS:
            values, total = ladder[key]
            print("| %s | %s | %d/%d |" % (key, triple(values), len(values), total))
        print()
        print("| tempo | mediana (min–max) delle partite |")
        print("|---|---|")
        for key, values in times.items():
            print("| %s | %s |" % (key, triple(values)))
        return 0
    ladder2, times2, games2 = series(second)
    print("Scaletta di costruzione: %d partite prima, %d dopo" % (games, games2))
    print()
    print("| numero | prima | dopo | giudizio |")
    print("|---|---|---|---|")
    for key in KEYS:
        print("| %s | %s | %s | %s |" % (key, triple(ladder[key][0]), triple(ladder2[key][0]), inside(ladder[key][0], ladder2[key][0])))
    for key in sorted(set(times) | set(times2)):
        print("| %s | %s | %s | %s |" % (key, triple(times.get(key, [])), triple(times2.get(key, [])), inside(times.get(key, []), times2.get(key, []))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
