#!/usr/bin/env python3
"""Il banco di prova di SGO: i numeri delle scene (run_sgo_scene.sh), una riga per partita e mediana, minimo, massimo.

Uso: .ai-notes/tools/sgo_scene.py <infolog> [<infolog> ...]

Legge la riga "[SGO scene] result" di sgo_scene_gadget.lua (metallo perso e ucciso, morti, vivi, quante unità nostre al
più erano nel combattimento insieme, distanza media dal nemico più vicino sotto i 1200 elmos) e le righe della scatola
nera di SGO: linefight (scontri di linea), fallen (morti dell'esercito), push (spinte e quante unità), leak (gruppi
entrati, a quanti è andato qualcuno, quelli uccisi; nei log vecchi hunt), airstrike (bombardamenti e come sono finiti),
stepback (arretramenti dal
tiro del nemico). Nella scena metallo (costruzione su una metal
map) le righe "[SGO scene] economy" danno estrattori finiti ed entrata di metallo ai minuti 3 e 5 e gli spot della
mappa, la riga "[SGO] metal map" di MapGM quelli tenuti (senza: non è una metal map per SGO, li tiene tutti).
"""

import os
import re
import statistics
import sys
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blackbox  # noqa: E402

BB = re.compile(r"\[SGO bb\] (\d+) (-?\d+) (\w+) ?(.*)$")
SCENE = re.compile(r"\[SGO scene\] (\w+) ?(.*)$")
METAL_MAP = re.compile(r"\[SGO\] metal map: (\d+) spots, (\d+) cells chosen, (\d+) spots kept")


def fields(text):
    out = {}
    for token in text.split():
        if "=" in token:
            key, value = token.split("=", 1)
            out[key] = value
    return out


def num(value, default=0.0):
    try:
        return float(value)
    except (TypeError, ValueError):
        return default


def read(path):
    run = {"path": path, "result": None, "bb": [], "economy": {}, "metal_map": None}
    with open(path, errors="replace") as handle:
        for line in handle:
            match = BB.search(line)
            if match:
                run["bb"].append((int(match.group(1)), int(match.group(2)), match.group(3), fields(match.group(4))))
                continue
            match = SCENE.search(line)
            if match:
                kind, data = match.group(1), fields(match.group(2))
                if kind == "result":
                    run["result"] = data
                elif kind == "economy":
                    run["economy"][int(num(data.get("minute")))] = data
                continue
            match = METAL_MAP.search(line)
            if match and run["metal_map"] is None:
                run["metal_map"] = [int(g) for g in match.groups()]
    return run


def numbers(run):
    """the numbers of one game: name -> value"""
    R = run["result"] or {}
    out = {
        "perso": num(R.get("lost")),
        "ucciso": num(R.get("killed")),
        "morti": num(R.get("dead")),
        "nemici morti": num(R.get("enemy_dead")),
        "insieme (unità)": num(R.get("fight_most")),
    }
    scene = R.get("scene", "?")
    ours = [(f, k, d) for f, t, k, d in run["bb"] if t == 0]
    out["scontri di linea"] = sum(1 for f, k, d in ours if k == "linefight")
    out["morti dell'esercito"] = sum(1 for f, k, d in ours if k == "fallen" and blackbox.in_army(d))
    pushes = [num(d.get("units")) for f, k, d in ours if k == "push" and d.get("event") == "start"]
    if scene == "attacco":
        out["spinte"] = len(pushes)
        out["unità alla prima spinta"] = pushes[0] if pushes else 0
        out["unità per spinta (max)"] = max(pushes, default=0)
    if scene == "caccia":
        # the prey is the only enemy of the scene: every leak and every push is on it
        leaks = [d for f, k, d in ours if k in blackbox.LEAK_KINDS]
        out["gruppi entrati"], out["entrati con qualcuno"] = blackbox.leak_counts(leaks)
        out["entrati uccisi"] = sum(1 for d in leaks if d.get("event") == "end" and d.get("how") == "killed")
        out["spinte"] = len(pushes)
    if scene == "bombe":
        strikes = [d for f, k, d in ours if k == "airstrike"]
        ended = [d for d in strikes if d.get("event") == "end"]
        out["bombardamenti"] = sum(1 for d in strikes if d.get("event") == "start")
        out["bersaglio ucciso"] = sum(1 for d in ended if d.get("dead") == "yes")
        out["bombardieri persi"] = sum(num(d.get("lost_bombers")) for d in ended)
    if scene in ("gittata", "gittata2"):
        out["distanza tenuta"] = num(R.get("keep"), -1)
    if scene == "gittata2":
        out["arretramenti"] = sum(1 for f, k, d in ours if k == "stepback")
    if scene == "metallo":
        last = run["economy"][max(run["economy"])] if run["economy"] else {}
        out["spot della mappa"] = num(last.get("spots"))
        out["spot tenuti"] = run["metal_map"][2] if run["metal_map"] else out["spot della mappa"]
        for minute in (3, 5):
            E = run["economy"].get(minute, {})
            out["estrattori min %d" % minute] = num(E.get("mex"))
            out["metallo/s min %d" % minute] = num(E.get("income"))
    return scene, out


def main(paths):
    if not paths:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    runs = [read(path) for path in paths]
    rows, scenes = [], Counter()
    for run in runs:
        if not run["result"]:
            print("senza riga result (partita fallita?): %s" % run["path"])
            continue
        scene, out = numbers(run)
        scenes[scene] += 1
        rows.append((run["path"], out))
    if not rows:
        return 1
    keys = list(rows[0][1])
    print("scena %s, %d partite" % (", ".join(scenes), len(rows)))
    print()
    print("| partita | " + " | ".join(keys) + " |")
    print("|---|" + "---|" * len(keys))
    for path, out in rows:
        name = path.rsplit("/", 1)[-1]
        print("| %s | " % name + " | ".join("%g" % out[k] for k in keys) + " |")
    print()
    print("| numero | mediana | minimo | massimo |")
    print("|---|---|---|---|")
    for key in keys:
        values = [out[key] for _, out in rows]
        print("| %s | %g | %g | %g |" % (key, statistics.median(values), min(values), max(values)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
