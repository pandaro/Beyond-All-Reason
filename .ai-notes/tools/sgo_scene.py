#!/usr/bin/env python3
"""Il banco di prova di SGO: i numeri delle scene (run_sgo_scene.sh), una riga per partita e mediana, minimo, massimo.

Uso: .ai-notes/tools/sgo_scene.py <infolog> [<infolog> ...]

Legge la riga "[SGO scene] result" di sgo_scene_gadget.lua (metallo perso e ucciso, morti, vivi, quante unità nostre al
più erano nel combattimento insieme, distanza media dal nemico più vicino sotto i 1200 elmos) e le righe della scatola
nera di SGO: engage (squadre che hanno combattuto), fallen (morti in formazione), mission (unità per viaggio
d'attacco), hunt (cacce sulla preda della scena), mission ed engage nella caccia (attacchi e inseguimenti sulla preda,
l'unico nemico della scena), bomb (bombardamenti e come sono finiti). Nella scena metallo (costruzione su una metal
map) le righe "[SGO scene] economy" danno estrattori finiti ed entrata di metallo ai minuti 3 e 5 e gli spot della
mappa, la riga "[SGO] metal map" di MapGM quelli tenuti (senza: non è una metal map per SGO, li tiene tutti).
"""

import re
import statistics
import sys
from collections import Counter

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
    run = {"path": path, "result": None, "prey": set(), "bb": [], "economy": {}, "metal_map": None}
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
                elif kind == "prey":
                    run["prey"].add(data.get("id"))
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
    engage = [d for f, k, d in ours if k == "engage" and d.get("mission") != "scout"]
    out["squadre ingaggiate"] = len({d.get("squad") for d in engage})
    out["morti in formazione"] = sum(1 for f, k, d in ours if k == "fallen" and d.get("place") == "forming")
    if scene == "attacco":
        attacks = [d for f, k, d in ours if k == "mission" and d.get("mission") == "attack"]
        units = [num(d.get("units")) for d in attacks]
        out["viaggi d'attacco"] = len(attacks)
        out["unità al primo attacco"] = units[0] if units else 0
        out["unità per attacco (max)"] = max(units) if units else 0
    if scene == "caccia":
        # the prey is the only enemy of the scene: every attack and every chase of a garrison is on it
        hunts = [d for f, k, d in ours if k == "hunt" and d.get("prey") in run["prey"]]
        out["cacce sulla preda"] = len(hunts)
        out["cacce scadute"] = sum(1 for d in hunts if d.get("how") == "timeout")
        out["attacchi sulla preda"] = sum(1 for f, k, d in ours if k == "mission" and d.get("mission") == "attack")
        out["inseguimenti"] = sum(1 for d in engage if d.get("place") == "chase")
    if scene == "bombe":
        bombs = [d for f, k, d in ours if k == "bomb"]
        out["bombardamenti"] = len(bombs)
        out["bersaglio ucciso"] = sum(1 for d in bombs if d.get("killed") == "yes")
        out["bombardieri persi"] = sum(num(d.get("lost")) for d in bombs)
    if scene in ("gittata", "gittata2"):
        out["distanza tenuta"] = num(R.get("keep"), -1)
    if scene == "gittata2":
        military = [d for f, k, d in ours if k == "military"]
        out["kiting (turni)"] = num(military[-1].get("kites")) if military else 0
        out["arretramenti"] = num(military[-1].get("kite_backs")) if military else 0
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
