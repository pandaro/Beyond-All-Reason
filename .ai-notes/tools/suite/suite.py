"""Night suite of SGO games against BARb hard: data collection only.

Commands:
  suite.py avvia [--aggiorna [--commit REF]] [--giri N] [--gruppi 1v1,8v8,...]
                 [--insieme 1] [--partite N] [--ram-libera 10]           run rounds until stopped
  suite.py stop                                                    stop now (running games end as interrotta)
  suite.py guarda [gruppo]                                         next game (of that group) with graphics
  suite.py stato                                                   what is running

A round is one game per group, map drawn at random without repeats until the group is used up.
Everything lives in ~/.spring/sgo-suite; the game repository is only read (git archive), once:
the copy is reused until --aggiorna.
"""
import argparse
import datetime
import glob
import gzip
import json
import os
import random
import shutil
import signal
import subprocess
import sys
import time
import uuid

HOME = os.path.expanduser("~")
SPRING = os.path.join(HOME, ".spring")
SUITE = os.path.join(SPRING, "sgo-suite")
TOOLS = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(SPRING, "games", "BAR.sdd")
STATE_FILE = os.path.join(SUITE, "stato.json")
STOP_FILE = os.path.join(SUITE, "stop")
WATCH_FILE = os.path.join(SUITE, "guarda")
RUNNING_FILE = os.path.join(SUITE, "in_corso.json")
STOPPED_FILE = os.path.join(SUITE, "fermata.json")  # why the suite stopped by itself; removed at the next start

GROUPS = ("1v1", "2v2", "3v3", "4v4", "5v5", "8v8", "ffa")
FFA_SIZES = (3, 5, 8, 16)
FACTIONS = ("Armada", "Cortex", "Legion")
BARB_PROFILE = "hard"
MAX_GAMES = 1  # hard ceiling for --insieme: one game at a time (user: the PC is used for other work too)
RAM_GUESS_MB = dict.fromkeys(GROUPS, 6000)  # 8v8 measured at 5.8 GB, 1v1 at 5.6 GB: mostly the engine itself; the largest peak measured per group raises it
LOAD_SECONDS = 120  # a new game starts only after the others have loaded (or this long has passed)
STALL_SECONDS = 300  # no new snapshot data for this long: the game is stuck
POLL_SECONDS = 2
FREE_GB = 10  # a game starts only with this much memory available and no other engine running
FRAMES_PER_MINUTE = 1800
SPEED_COMMANDS = "2:setmaxspeed 100|3:setminspeed 100|"


def now():
    return datetime.datetime.now()


def log(text):
    line = f"{now():%Y-%m-%d %H:%M:%S} {text}"
    try:
        print(line, flush=True)
    except OSError:  # the terminal may be gone; the log file is enough
        pass
    with open(os.path.join(SUITE, "suite.log"), "a") as file:
        file.write(line + "\n")


def load_json(path, default):
    try:
        with open(path) as file:
            return json.load(file)
    except (OSError, ValueError):
        return default


def save_json(path, data):
    temporary = path + ".tmp"
    with open(temporary, "w") as file:
        json.dump(data, file, indent=1)
    os.replace(temporary, path)


def stopped(reason):
    """The suite stops by itself: the reason goes to the log and to fermata.json."""
    log(f"suite ferma: {reason}")
    save_json(STOPPED_FILE, {"motivo": reason, "ora": now().isoformat(timespec="seconds")})


def engine_running():
    return subprocess.run(["pgrep", "-x", "spring|spring-headless"], stdout=subprocess.DEVNULL).returncode == 0


def engine_dir():
    return sorted(glob.glob(os.path.join(SPRING, "engine", "*", "")))[-1]


def memory_mb():
    """Returns (available, total) memory in MB."""
    values = {}
    with open("/proc/meminfo") as file:
        for line in file:
            key, value = line.split(":", 1)
            values[key] = int(value.split()[0]) // 1024
    return values.get("MemAvailable", 0), values.get("MemTotal", 1)


# ---------- game copy per commit (repository only read) ----------

def game_copy(commit, refresh):
    """One copy of the game, made once and reused; --aggiorna replaces it with the commit given."""
    root = os.path.join(SUITE, "giochi", "corrente")
    game = os.path.join(root, "games", "BAR.sdd")
    if refresh or not os.path.exists(os.path.join(root, "commit")):
        sha = subprocess.check_output(["git", "-C", REPO, "rev-parse", commit], text=True).strip()
        log(f"copia del gioco al commit {sha[:12]}")
        shutil.rmtree(root, ignore_errors=True)
        os.makedirs(game)
        archive = subprocess.Popen(["git", "-C", REPO, "archive", sha], stdout=subprocess.PIPE)
        subprocess.check_call(["tar", "-x", "-C", game], stdin=archive.stdout)
        if archive.wait() != 0:
            raise RuntimeError("git archive failed")
        shutil.copy(os.path.join(TOOLS, "suite_observer.lua"), os.path.join(game, "luarules", "gadgets", "suite_observer.lua"))
        with open(os.path.join(root, "commit"), "w") as file:
            file.write(sha)
    sha = open(os.path.join(root, "commit")).read().strip()
    # the observer may have changed since the copy was made
    shutil.copy(os.path.join(TOOLS, "suite_observer.lua"), os.path.join(game, "luarules", "gadgets", "suite_observer.lua"))
    return sha, root


def constants_hash(root):
    digest = subprocess.run(
        f"grep -rh -- '--@tune' '{root}/games/BAR.sdd/luarules/gadgets/ai' | sha1sum",
        shell=True, capture_output=True, text=True).stdout.split()
    return digest[0][:12] if digest else ""


# ---------- drawing games ----------

def draw(state, pool, group):
    bags = state.setdefault("sacchi", {})
    if not bags.get(group):
        if group == "ffa":
            entries = [{"gruppo": f"ffa{n}", **e} for n in FFA_SIZES for e in pool["groups"][f"ffa{n}"]]
        else:
            entries = [{"gruppo": group, **e} for e in pool["groups"][group]]
        random.shuffle(entries)
        bags[group] = entries
    return bags[group].pop()


def team_blocks(teams, boxes):
    lines = []
    allies = sorted({t["ally"] for t in teams})
    for ally in allies:
        lines += [f"\t[ALLYTEAM{ally}]", "\t{", "\t\tNumAllies=0;"]
        if boxes:
            left, top, right, bottom = boxes[ally]
            lines += [f"\t\tStartRectLeft={left:g};", f"\t\tStartRectTop={top:g};",
                      f"\t\tStartRectRight={right:g};", f"\t\tStartRectBottom={bottom:g};"]
        lines += ["\t}", ""]
    for t in teams:
        lines += [f"\t[TEAM{t['team']}]", "\t{", f"\t\tSide={t['fazione']};", "\t\tHandicap=0;",
                  f"\t\tAllyTeam={t['ally']};", "\t\tTeamLeader=0;", "\t}", ""]
    for t in teams:
        lines += [f"\t[AI{t['team']}]", "\t{", "\t\tHost=0;", "\t\tIsFromDemo=0;",
                  f"\t\tName={t['ai']}({t['team']});", f"\t\tShortName={t['ai']};", f"\t\tTeam={t['team']};"]
        if t["ai"] == "BARb":
            lines += ["\t\tVersion=stable;", "\t\t[OPTIONS]", "\t\t{", f"\t\t\tprofile={t['profilo']};", "\t\t}"]
        lines += ["\t}", ""]
    lines += ["\t[PLAYER0]", "\t{", "\t\tIsFromDemo=0;", "\t\tName=ShardRunner;", "\t\tTeam=0;",
              "\t\tSpectator=1;", "\t\tRank=0;", "\t}"]
    return "\n".join(lines)


def plan_game(state, pool, group, live):
    entry = draw(state, pool, group)
    counters = state.setdefault("contatori", {})
    turn = counters.get(group, 0)
    counters[group] = turn + 1
    teams = []
    if entry["gruppo"].startswith("ffa"):
        size = int(entry["gruppo"][3:])
        sgo_count = size // 2 + (size % 2 if turn % 2 == 0 else 0)
        sgo_left = sgo_count
        for index in range(size):
            use_sgo = sgo_left > 0 and (index % 2 == 0 or size - index <= sgo_left)
            if use_sgo:
                sgo_left -= 1
            teams.append({"team": index, "ally": index, "ai": "SGO" if use_sgo else "BARb"})
        start_type, boxes = 1, None
    else:
        per_side = int(group[0])
        sgo_ally = turn % 2
        for index in range(per_side):
            teams.append({"team": index, "ally": sgo_ally, "ai": "SGO"})
        for index in range(per_side):
            teams.append({"team": per_side + index, "ally": 1 - sgo_ally, "ai": "BARb"})
        start_type, boxes = 2, entry["boxes"]
    sgo_index = 0
    for t in teams:
        if t["ai"] == "SGO":
            t["fazione"] = FACTIONS[(turn + sgo_index) % len(FACTIONS)]
            t["profilo"] = ""
            sgo_index += 1
        else:
            t["fazione"] = random.choice(FACTIONS)
            t["profilo"] = BARB_PROFILE
        t["box"] = boxes[t["ally"]] if boxes else None
    cap = pool["caps_minutes"][entry["gruppo"]]
    return {
        "partita_id": f"{now():%Y%m%d-%H%M%S}-{entry['gruppo']}-{uuid.uuid4().hex[:6]}",
        "gruppo": entry["gruppo"], "mappa": entry["map"], "start_pos_type": start_type,
        "partenze_ffa": entry.get("starts"), "limite_min": cap, "dal_vivo": live,
        "squadre": teams, "boxes": boxes,
    }


def write_script(game, path):
    base = open(os.path.join(TOOLS, "base_script.txt")).read()
    script = (base.replace("@MAP@", game["mappa"])
              .replace("@STARTPOSTYPE@", str(game["start_pos_type"]))
              .replace("@QUIT_FRAME@", str(game["limite_min"] * FRAMES_PER_MINUTE))
              .replace("@SQUADRE@", team_blocks(game["squadre"], game["boxes"])))
    if game["dal_vivo"]:
        script = script.replace(SPEED_COMMANDS, "")
    with open(path, "w") as file:
        file.write(script)


# ---------- running games ----------

def launch(game, sha, root, block):
    day = now().strftime("%Y-%m-%d")
    write_dir = os.path.join(SUITE, "lavoro", game["partita_id"])
    os.makedirs(write_dir)
    for link in ("maps", "packages", "pool", "rapid", "engine"):
        if os.path.exists(os.path.join(SPRING, link)):
            os.symlink(os.path.join(SPRING, link), os.path.join(write_dir, link))
    os.symlink(os.path.join(root, "games"), os.path.join(write_dir, "games"))
    if game["dal_vivo"] and os.path.exists(os.path.join(SPRING, "springsettings.cfg")):
        shutil.copy(os.path.join(SPRING, "springsettings.cfg"), write_dir)
    else:
        shutil.copy(os.path.join(root, "games", "BAR.sdd", "tools", "headless_testing", "springsettings.cfg"), write_dir)
    write_script(game, os.path.join(write_dir, "script.txt"))
    game.update({"blocco_id": block, "commit": sha, "costanti_hash": constants_hash(root),
                 "engine": os.path.basename(os.path.normpath(engine_dir())), "inizio": now().isoformat(timespec="seconds"),
                 "giorno": day})
    save_json(os.path.join(write_dir, "manifest.json"), game)
    binary = "spring" if game["dal_vivo"] else "spring-headless"
    console = open(os.path.join(write_dir, "console.txt"), "w")
    process = subprocess.Popen([os.path.join(engine_dir(), binary), "--isolation", "--write-dir", write_dir, "script.txt"],
                               cwd=write_dir, stdout=console, stderr=subprocess.STDOUT, start_new_session=True)
    log(f"avvio {game['partita_id']} {game['mappa']}{' (dal vivo)' if game['dal_vivo'] else ''}")
    return {"game": game, "process": process, "dir": write_dir, "started": time.time(),
            "last_size": 0, "last_growth": time.time(), "ram_mb": 0, "cpu_s": 0.0}


def kill(run):
    try:
        os.killpg(run["process"].pid, signal.SIGTERM)
        run["process"].wait(timeout=20)
    except (ProcessLookupError, subprocess.TimeoutExpired):
        try:
            os.killpg(run["process"].pid, signal.SIGKILL)
        except ProcessLookupError:
            pass


def whole_lines(path):
    """The lines of a file that end with a newline: a game stopped halfway leaves the last one cut."""
    try:
        with open(path) as file:
            text = file.read()
    except OSError:
        return []
    return text[: text.rfind("\n") + 1].splitlines()


def outcome(run, returncode, forced):
    if forced:
        return forced
    end_file = os.path.join(run["dir"], "suite_fine.csv")
    teams_file = os.path.join(run["dir"], "suite_squadre_oss.csv")
    reason, frame = None, 0
    rows = whole_lines(end_file)
    if len(rows) > 1:
        frame, reason = int(rows[1].split(",")[0]), rows[1].split(",")[1]
    if reason == "gameover":
        winners = [r.split(",") for r in whole_lines(teams_file)[1:]]
        won = {r[2] for r in winners if r[7] == "1"}
        if "SGO" in won and "BARb" not in won:
            return "vittoria_sgo"
        if "BARb" in won and "SGO" not in won:
            return "vittoria_barb"
        return "pari"
    if reason and frame >= run["game"]["limite_min"] * FRAMES_PER_MINUTE - 30:
        return "limite"
    if returncode != 0 or reason is None:
        return "crash"
    return "interrotta"


def keep_infolog(write_dir, game):
    """Every infolog is kept, compressed: infolog/<day>/<game id>.txt.gz."""
    infolog = os.path.join(write_dir, "infolog.txt")
    if not os.path.exists(infolog):
        return
    keep = os.path.join(SUITE, "infolog", game["giorno"])
    os.makedirs(keep, exist_ok=True)
    with open(infolog, "rb") as source, gzip.open(os.path.join(keep, game["partita_id"] + ".txt.gz"), "wb") as target:
        shutil.copyfileobj(source, target)


def finalize(run, returncode, forced=None):
    game = run["game"]
    result = outcome(run, returncode, forced)
    game.update({"esito": result, "durata_reale_s": round(time.time() - run["started"]),
                 "cpu_s": round(run["cpu_s"]), "ram_max_mb": run["ram_mb"]})
    save_json(os.path.join(run["dir"], "manifest.json"), game)
    out = os.path.join(SUITE, "dati", game["giorno"], game["partita_id"])
    try:
        subprocess.check_call([sys.executable, os.path.join(TOOLS, "converti.py"), run["dir"],
                               os.path.join(run["dir"], "manifest.json"), out], stdout=subprocess.DEVNULL)
    except subprocess.CalledProcessError:
        result = game["esito"] = result + "_senza_dati"
    demos = glob.glob(os.path.join(run["dir"], "demos", "*.sdfz"))
    if demos:
        target = os.path.join(SUITE, "demo", game["giorno"])
        os.makedirs(target, exist_ok=True)
        shutil.move(demos[0], os.path.join(target, game["partita_id"] + ".sdfz"))
    keep_infolog(run["dir"], game)
    shutil.rmtree(run["dir"], ignore_errors=True)
    log(f"fine {game['partita_id']}: {result}, {game['durata_reale_s']} s, {run['ram_mb']} MB")
    return game


def poll(run):
    """Returns the exit code if the game ended, None if it runs; updates memory and CPU use."""
    pid = run["process"].pid
    try:
        with open(f"/proc/{pid}/status") as file:
            for line in file:
                if line.startswith("VmHWM:"):
                    run["ram_mb"] = max(run["ram_mb"], int(line.split()[1]) // 1024)
        with open(f"/proc/{pid}/stat") as file:
            fields = file.read().rsplit(")", 1)[1].split()
            run["cpu_s"] = (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")
    except OSError:
        pass
    snapshot = os.path.join(run["dir"], "suite_snapshot.csv")
    size = os.path.getsize(snapshot) if os.path.exists(snapshot) else 0
    if size != run["last_size"]:
        run["last_size"], run["last_growth"] = size, time.time()
    return run["process"].poll()


def run_suite(args):
    os.makedirs(SUITE, exist_ok=True)
    for path in (STOP_FILE, WATCH_FILE, STOPPED_FILE):
        if os.path.exists(path):
            os.remove(path)
    for stale in glob.glob(os.path.join(SUITE, "lavoro", "*")):
        log(f"cartella rimasta da una suite interrotta, cancellata: {os.path.basename(stale)}")
        shutil.rmtree(stale, ignore_errors=True)
    pool = json.load(open(os.path.join(TOOLS, "pool.json")))
    state = load_json(STATE_FILE, {})
    ram_peaks = state.setdefault("ram_mb", {})
    sha, root = game_copy(args.commit, args.aggiorna)
    block = state.get("blocco") if state.get("blocco_commit") == sha else None
    if not block:
        block = f"{now():%Y%m%d}-{sha[:8]}"
        state.update({"blocco": block, "blocco_commit": sha})
    groups = args.gruppi.split(",") if args.gruppi else list(GROUPS)
    slots = max(1, min(args.insieme, MAX_GAMES))
    ram_free_share = args.ram_libera / 100  # memory always left free; below it the newest game is stopped
    played = 0
    log(f"suite avviata: blocco {block}, gruppi {','.join(groups)}, {slots} partite insieme al massimo, "
        f"tetto {args.partite or 'nessuno'} partite, RAM libera minima {args.ram_libera}%")
    queue, running, rounds, live_request = [], [], 0, None
    stop_now = {"value": False}
    signal.signal(signal.SIGINT, lambda *_: stop_now.update(value=True))
    signal.signal(signal.SIGTERM, lambda *_: stop_now.update(value=True))
    while True:
        if stop_now["value"] or os.path.exists(STOP_FILE):
            log("segnale di stop: interrompo")
            for run in running:
                kill(run)
                finalize(run, -1, "interrotta")
            break
        for run in list(running):
            code = poll(run)
            if code is not None:
                running.remove(run)
                group = run["slot_group"]
                ram_peaks[group] = max(ram_peaks.get(group, 0), run["ram_mb"])
                finalize(run, code)
            elif time.time() - run["last_growth"] > STALL_SECONDS or time.time() - run["started"] > run["game"]["limite_min"] * 60 * (3 if run["game"]["dal_vivo"] else 1):
                kill(run)
                running.remove(run)
                finalize(run, -1, "bloccata")
        available, total = memory_mb()
        if running and available < total * ram_free_share:
            newest = running.pop()
            log(f"memoria libera sotto il {ram_free_share:.0%}: fermo {newest['game']['partita_id']}")
            kill(newest)
            finalize(newest, -1, "fermata_memoria")
            for run in running:
                kill(run)
                finalize(run, -1, "interrotta")
            stopped(f"memoria libera sotto il {ram_free_share:.0%} durante {newest['game']['partita_id']}: "
                    "la partita è stata fermata e non ne parte un'altra")
            break
        if os.path.exists(WATCH_FILE):
            request = open(WATCH_FILE).read().strip()
            os.remove(WATCH_FILE)
            request = request or (queue[0] if queue else groups[0])
            if request in GROUPS:
                live_request = request
                log(f"guarda: prossima partita {request} con la grafica")
            else:
                log(f"guarda: gruppo sconosciuto {request}")
        if args.partite and played >= args.partite and not live_request:
            if not running:
                log(f"raggiunto il tetto di {args.partite} partite")
                break
            queue = []
        elif not queue and not live_request:
            if args.giri and rounds >= args.giri:
                if not running:
                    break
            else:
                rounds += 1
                state["giri"] = state.get("giri", 0) + 1
                queue = list(groups)
                log(f"giro {state['giri']}")
        next_group = live_request or (queue[0] if queue else None)
        if next_group:
            estimate = max(ram_peaks.get(next_group, 0), RAM_GUESS_MB[next_group])
            available, total = memory_mb()
            # one engine at a time on the machine, of anyone, and FREE_GB of memory available before a game starts
            free = not running and not engine_running() and available >= FREE_GB * 1024
            if free:
                if next_group in queue:
                    queue.remove(next_group)
                game = plan_game(state, pool, next_group, bool(live_request))
                game["giro"] = state["giri"]
                live_request = None
                played += 1
                try:
                    running.append(launch(game, sha, root, block))
                    running[-1]["slot_group"] = next_group
                    running[-1]["estimate_mb"] = estimate
                except (OSError, subprocess.SubprocessError) as error:
                    log(f"avvio fallito {game['partita_id']}: {error}")
        save_json(STATE_FILE, state)
        save_json(RUNNING_FILE, [{"partita": r["game"]["partita_id"], "mappa": r["game"]["mappa"],
                                  "dal_vivo": r["game"]["dal_vivo"], "secondi": round(time.time() - r["started"]),
                                  "ram_mb": r["ram_mb"]} for r in running])
        time.sleep(POLL_SECONDS)
    save_json(STATE_FILE, state)
    save_json(RUNNING_FILE, [])
    log("suite ferma")


def main():
    parser = argparse.ArgumentParser(prog="suite")
    sub = parser.add_subparsers(dest="command", required=True)
    start = sub.add_parser("avvia")
    start.add_argument("--commit", default="HEAD", help="commit for a new copy of the game")
    start.add_argument("--aggiorna", action="store_true", help="replace the copy of the game with --commit")
    start.add_argument("--giri", type=int, default=0, help="0: until stopped")
    start.add_argument("--gruppi", default="")
    start.add_argument("--insieme", type=int, default=1, help=f"games at the same time (1 to {MAX_GAMES})")
    start.add_argument("--partite", type=int, default=0, help="stop after this many games (0: no limit)")
    start.add_argument("--ram-libera", type=float, default=10, help="percent of memory always left free")
    sub.add_parser("stop")
    watch = sub.add_parser("guarda")
    watch.add_argument("gruppo", nargs="?", default="")
    sub.add_parser("stato")
    args = parser.parse_args()
    os.makedirs(SUITE, exist_ok=True)
    if args.command == "avvia":
        run_suite(args)
    elif args.command == "stop":
        open(STOP_FILE, "w").close()
    elif args.command == "guarda":
        with open(WATCH_FILE, "w") as file:
            file.write(args.gruppo)
    elif args.command == "stato":
        print(json.dumps(load_json(RUNNING_FILE, []), indent=1))


if __name__ == "__main__":
    main()
