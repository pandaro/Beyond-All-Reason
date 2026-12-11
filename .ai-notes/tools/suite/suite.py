"""The SGO suite: games of SGO against BARb, data collection only. It never changes the code of SGO.

Commands (the launcher `suite` runs this file with the Python of ~/.spring/sgo-suite/venv):
  suite corri [--profilo easy] [--gruppi 1v1,2v2,...] [--giri N] [--specchio] [--riferimento]
                     the loop, one game at a time, until stopped
  suite stop [ora]   stop after the game running ("ora": now, the game running is lost and played again)
  suite stato        what runs, what was played last
  suite guarda [gruppo]   the next game (of that group) with graphics, at normal speed

A free round is one game per group (1v1, 2v2, 3v3, 4v4, 5v5, 8v8, FFA), the map drawn from the pool without repeats,
sides alternated, factions in turn, SGO against BARb of the profile given. The commit is the one of the branch sgo1
of the real repository when the suite starts.

Everything lives in ~/.spring/sgo-suite. An engine plays only the clone giochi/games/BAR.sdd: before every game the
clone is fetched from the real repository (remote "vero") and checked out at the commit of the game; the observer
(suite_observer.lua), the control gadget (engine_game_gadget.lua) and the black box on are changes of its working
tree, undone after the game. The engine runs isolated (--isolation --write-dir), its games/ holds only the clone.
"""
import argparse
import datetime
import fcntl
import glob
import gzip
import json
import os
import random
import re
import shutil
import signal
import subprocess
import sys
import time
import uuid

HOME = os.path.expanduser("~")
SPRING = os.path.join(HOME, ".spring")
SUITE = os.path.join(SPRING, "sgo-suite")
SUITE_TOOLS = os.path.dirname(os.path.abspath(__file__))
TOOLS = os.path.dirname(SUITE_TOOLS)  # .ai-notes/tools of the real repository
REPO = os.path.join(SPRING, "games", "BAR.sdd")
GAMES = os.path.join(SUITE, "giochi", "games")
CLONE = os.path.join(GAMES, "BAR.sdd")
CLONE_LOCK = os.path.join(SUITE, "giochi", "clone.lock")  # held by whoever runs an engine on the clone
REMOTE = "vero"  # the remote of the clone that is the real repository
BRANCH = "sgo1"
STATE_FILE = os.path.join(SUITE, "stato.json")
STOP_FILE = os.path.join(SUITE, "stop")  # "fine": after the game running; "ora": now
WATCH_FILE = os.path.join(SUITE, "guarda")
RUNNING_FILE = os.path.join(SUITE, "in_corso.json")
STOPPED_FILE = os.path.join(SUITE, "fermata.json")  # why the suite stopped; removed at the next start
SUITE_LOCK = os.path.join(SUITE, "suite.lock")  # held by the loop while it lives
JOURNAL = os.path.join(SUITE, "partite.jsonl")  # one line per game played, every attempt
# the changes of the clone's working tree, undone after every game
OBSERVER = "luarules/gadgets/suite_observer.lua"
CONTROL = "luarules/gadgets/dbg_shard_engine_game.lua"
DEBUG_GM = "luarules/gadgets/ai/SGO/debug_gm.lua"

GROUPS = ("1v1", "2v2", "3v3", "4v4", "5v5", "8v8", "ffa")
FFA_SIZES = (3, 5, 8, 16)
FACTIONS = ("Armada", "Cortex", "Legion")
BARB_PROFILE = "easy"  # the measure chosen by the user
STALL_SECONDS = 300  # no new snapshot data for this long: the game is stuck
POLL_SECONDS = 2
WAIT_SECONDS = 10
FRAMES_PER_MINUTE = 1800
SPEED_COMMANDS = "2:setmaxspeed 100|3:setminspeed 100|"
FREE_GB = 10  # a game starts only with this much memory available and no other engine running
RAM_FREE_SHARE = 0.10  # memory always left free while a game runs; below it the game is stopped, and the suite
# outcomes of a game that played to its end
PLAYED = ("vittoria_sgo", "vittoria_barb", "vittoria_ally", "pari", "limite")


class SuiteError(Exception):
    """A problem that stops the suite, with its reason."""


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
        json.dump(data, file, indent=1, ensure_ascii=False)
    os.replace(temporary, path)


def stopped(reason, by_hand=False):
    """The suite stops: the reason goes to the log and to fermata.json."""
    log(f"suite ferma: {reason}")
    save_json(STOPPED_FILE, {"motivo": reason, "a_mano": by_hand, "ora": now().isoformat(timespec="seconds")})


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


def stop_request():
    """None, "fine" (after the game running) or "ora"."""
    if not os.path.exists(STOP_FILE):
        return None
    return "ora" if open(STOP_FILE).read().strip() == "ora" else "fine"


# ---------- the clone ----------

def git(*args):
    return subprocess.run(["git", "-C", CLONE, *args], capture_output=True, text=True, check=True).stdout.strip()


def fetch_clone():
    """The clone, fetched from the real repository; made with git clone if it is not there."""
    if not os.path.isdir(os.path.join(CLONE, ".git")):
        log(f"il clone non c'è: git clone {REPO}")
        os.makedirs(GAMES, exist_ok=True)
        subprocess.run(["git", "clone", "-q", REPO, CLONE], check=True)
    if REMOTE not in git("remote").split():
        git("remote", "add", REMOTE, REPO)
    git("fetch", "-q", REMOTE)


def resolve(ref):
    """The full sha of a commit, a branch of the real repository or a sha, in the clone (fetched before)."""
    for name in (f"{REMOTE}/{ref}", ref):
        try:
            return git("rev-parse", "--verify", "-q", name + "^{commit}")
        except subprocess.CalledProcessError:
            continue
    raise SuiteError(f"commit {ref} non trovato nel repository vero")


def take_clone(control):
    """Waits until no one else runs an engine on the clone (a scene); returns the open lock, None if stopped."""
    handle = open(CLONE_LOCK, "w")
    said = False
    while True:
        try:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return handle
        except BlockingIOError:
            if not said:
                log("il clone è occupato (una scena): aspetto")
                said = True
        if control["stop_now"] or stop_request():
            handle.close()
            return None
        time.sleep(WAIT_SECONDS)


def restore_clone():
    git("checkout", "-q", "-f")
    git("clean", "-fdq", "--", "luarules")


def prepare_clone(sha, blackbox, end_frame):
    """The clone at the commit, with the observer, the control gadget and, if asked, the black box on."""
    git("checkout", "-q", "-f", "--detach", sha)
    git("clean", "-fdq", "--", "luarules")
    shutil.copy(os.path.join(SUITE_TOOLS, "suite_observer.lua"), os.path.join(CLONE, OBSERVER))
    control = open(os.path.join(TOOLS, "engine_game_gadget.lua")).read()
    control = re.sub(r"(?m)^local END_FRAME = .*$", f"local END_FRAME = {end_frame}", control)
    with open(os.path.join(CLONE, CONTROL), "w") as file:
        file.write(control)
    if blackbox:
        path = os.path.join(CLONE, DEBUG_GM)
        text = open(path).read() if os.path.exists(path) else ""
        text = re.sub(r"(?m)^DebugGM.BLACKBOX = false", "DebugGM.BLACKBOX = true", text)
        if not re.search(r"(?m)^DebugGM.BLACKBOX = true", text):
            restore_clone()
            raise SuiteError(f"la scatola nera non si accende al commit {sha[:10]}")
        with open(path, "w") as file:
            file.write(text)


def constants_hash():
    digest = subprocess.run(
        f"grep -rh -- '--@tune' '{CLONE}/luarules/gadgets/ai' | sha1sum",
        shell=True, capture_output=True, text=True).stdout.split()
    return digest[0][:12] if digest else ""


# ---------- free rounds ----------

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


def teams_for(group, sgo_side, turn, profile, rng):
    """The teams of a generated game: SGO on the ally team sgo_side (in FFA: the slots of that parity), factions of
    SGO in turn, of BARb drawn."""
    teams = []
    if group.startswith("ffa"):
        size = int(group[3:])
        sgo_left = size // 2 + (size % 2 if sgo_side == 0 else 0)
        for index in range(size):
            use_sgo = sgo_left > 0 and ((index + sgo_side) % 2 == 0 or size - index <= sgo_left)
            if use_sgo:
                sgo_left -= 1
            teams.append({"team": index, "ally": index, "ai": "SGO" if use_sgo else "BARb"})
    else:
        per_side = int(group[0])
        for index in range(per_side):
            teams.append({"team": index, "ally": sgo_side, "ai": "SGO"})
        for index in range(per_side):
            teams.append({"team": per_side + index, "ally": 1 - sgo_side, "ai": "BARb"})
    sgo_index = 0
    for t in teams:
        if t["ai"] == "SGO":
            t["fazione"] = FACTIONS[(turn + sgo_index) % len(FACTIONS)]
            t["profilo"] = ""
            sgo_index += 1
        else:
            t["fazione"] = rng.choice(FACTIONS)
            t["profilo"] = profile
    return teams


def generated_plan(group, map_name, boxes, cap, sgo_side, turn, profile, rng):
    teams = teams_for(group, sgo_side, turn, profile, rng)
    return {"tipo": "generata", "gruppo": group, "mappa": map_name, "start_pos_type": 1 if group.startswith("ffa") else 2,
            "boxes": boxes, "limite_min": cap, "squadre": teams}


def mirror(plan):
    """The same game with the sides swapped: in a team game SGO takes the other start box, in FFA SGO and BARb swap
    slots; every AI keeps its factions in order."""
    game = json.loads(json.dumps(plan))
    teams = game["squadre"]
    if game["gruppo"].startswith("ffa"):
        sgo = [t["fazione"] for t in teams if t["ai"] == "SGO"]
        barb = [(t["fazione"], t["profilo"]) for t in teams if t["ai"] == "BARb"]
        for t in teams:
            if t["ai"] == "SGO" and barb:
                t["ai"], (t["fazione"], t["profilo"]) = "BARb", barb.pop(0)
            elif t["ai"] == "BARb" and sgo:
                t["ai"], t["fazione"], t["profilo"] = "SGO", sgo.pop(0), ""
    else:
        for t in teams:
            t["ally"] = 1 - t["ally"]
    game["modo"] = "specchio"
    return game


def free_plan(state, pool, group, options):
    entry = draw(state, pool, group)
    counters = state.setdefault("contatori", {})
    turn = counters.get(group, 0)
    counters[group] = turn + 1
    plan = generated_plan(entry["gruppo"], entry["map"], entry.get("boxes"), pool["caps_minutes"][entry["gruppo"]],
                          turn % 2, turn, options["profilo"], random)
    plan["modo"] = "normale"
    if options["riferimento"]:
        for t in plan["squadre"]:
            t["ai"], t["profilo"] = "BARb", options["profilo"]
        plan["modo"] = "riferimento"
    plan.update({"tipo": "libera", "giro": state.get("giri", 0), "scatola_nera": True, "profilo_barb": options["profilo"]})
    return plan


def next_free_plan(state, pool, options):
    """The next game of the free rounds: a game left halfway first, then the mirror of the last one if asked, then
    the next group of the round (a new round when this one is over); None when the rounds asked are over."""
    if state.get("libera"):
        return state["libera"]
    if state.get("specchio_dopo"):
        plan = state.pop("specchio_dopo")
    else:
        round_left = state.setdefault("giro_gruppi", [])
        if not round_left:
            if options["giri"] and state.get("giri_fatti", 0) >= options["giri"]:
                return None
            state["giri"] = state.get("giri", 0) + 1
            state["giri_fatti"] = state.get("giri_fatti", 0) + 1
            state["giro_gruppi"] = round_left = list(options["gruppi"])
            log(f"giro {state['giri']}")
        plan = free_plan(state, pool, round_left.pop(0), options)
        if options["specchio"] and plan["modo"] != "riferimento":
            state["specchio_dopo"] = mirror(plan) | {"giro": plan["giro"]}
    plan["commit"] = state["libera_commit"]
    plan["blocco"] = state["blocco"]
    state["libera"] = plan
    return plan


# ---------- a game ----------

def write_script(game, path):
    quit_frame = game["limite_min"] * FRAMES_PER_MINUTE + 30
    if not game.get("startscript"):
        base = open(os.path.join(SUITE_TOOLS, "base_script.txt")).read()
        script = (base.replace("@MAP@", game["mappa"])
                  .replace("@STARTPOSTYPE@", str(game["start_pos_type"]))
                  .replace("@SQUADRE@", team_blocks(game["squadre"], game["boxes"])))
    else:
        script = open(os.path.join(TOOLS, "startscripts", game["startscript"] + ".txt")).read()
    script = script.replace("@QUIT_FRAME@", str(quit_frame))
    if game.get("dal_vivo"):
        script = script.replace(SPEED_COMMANDS, "")
    with open(path, "w") as file:
        file.write(script)


def write_dir_for(game):
    write_dir = os.path.join(SUITE, "lavoro", game["partita_id"])
    os.makedirs(write_dir)
    for link in ("maps", "packages", "pool", "rapid", "engine"):
        if os.path.exists(os.path.join(SPRING, link)):
            os.symlink(os.path.join(SPRING, link), os.path.join(write_dir, link))
    os.symlink(GAMES, os.path.join(write_dir, "games"))
    if game.get("dal_vivo") and os.path.exists(os.path.join(SPRING, "springsettings.cfg")):
        shutil.copy(os.path.join(SPRING, "springsettings.cfg"), write_dir)
    else:
        settings = open(os.path.join(CLONE, "tools", "headless_testing", "springsettings.cfg")).read()
        with open(os.path.join(write_dir, "springsettings.cfg"), "w") as file:
            file.write(re.sub(r"(?m)^ShardMemStats.*\n?", "", settings))
    write_script(game, os.path.join(write_dir, "script.txt"))
    return write_dir


def kill(process):
    try:
        os.killpg(process.pid, signal.SIGTERM)
        process.wait(timeout=20)
    except (ProcessLookupError, subprocess.TimeoutExpired):
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        process.wait()


def whole_lines(path):
    """The lines of a file that end with a newline: a game stopped halfway leaves the last one cut."""
    try:
        with open(path) as file:
            text = file.read()
    except OSError:
        return []
    return text[: text.rfind("\n") + 1].splitlines()


def outcome(write_dir, game, returncode):
    end_rows = whole_lines(os.path.join(write_dir, "suite_fine.csv"))
    reason, frame = None, 0
    if len(end_rows) > 1:
        frame, reason = int(end_rows[1].split(",")[0]), end_rows[1].split(",")[1]
    if reason == "gameover":
        rows = [r.split(",") for r in whole_lines(os.path.join(write_dir, "suite_squadre_oss.csv"))[1:]]
        won = {r[2] for r in rows if r[7] == "1"}
        if "SGO" in won and "BARb" not in won:
            return "vittoria_sgo"
        if "BARb" in won and "SGO" not in won:
            return "vittoria_barb" if any(r[2] == "SGO" for r in rows) else "vittoria_ally"
        return "pari"
    if reason and frame >= game["limite_min"] * FRAMES_PER_MINUTE - 30:
        return "limite"
    if returncode != 0 or reason is None:
        return "crash"
    return "uscita_anticipata"  # the engine quit before the limit with no winner


def keep_infolog(write_dir, game):
    """Every infolog is kept, compressed: infolog/<day>/<game id>.txt.gz."""
    infolog = os.path.join(write_dir, "infolog.txt")
    if not os.path.exists(infolog):
        return None
    keep = os.path.join(SUITE, "infolog", game["giorno"])
    os.makedirs(keep, exist_ok=True)
    target = os.path.join(keep, game["partita_id"] + ".txt.gz")
    with open(infolog, "rb") as source, gzip.open(target, "wb") as packed:
        shutil.copyfileobj(source, packed)
    return target


def last_lines(write_dir, count=25):
    lines = []
    for name in ("infolog.txt", "console.txt"):
        path = os.path.join(write_dir, name)
        if os.path.exists(path):
            with open(path, errors="replace") as file:
                lines = [line.rstrip("\n") for line in file.readlines()[-count:]]
            if lines:
                break
    return lines


def checks(summary, game):
    """What the controller looks at, as short facts: an early end, SGO that does not build or makes no army, errors."""
    facts = []
    end = summary.get("frame_fine")
    if end is not None and end < min(game["limite_min"], 5) * FRAMES_PER_MINUTE:
        facts.append(f"finita presto, al minuto {end / FRAMES_PER_MINUTE:.1f}")
    for team, seen in sorted(summary.get("squadre", {}).items(), key=lambda item: int(item[0])):
        if seen.get("ai") != "SGO":
            continue
        if not seen.get("edifici"):
            facts.append(f"SGO team {team} non costruisce")
        if not seen.get("esercito"):
            facts.append(f"SGO team {team} non fa esercito")
    errors = summary.get("errori", {})
    if errors:
        facts.append("errori: " + ", ".join(f"{source} {count}" for source, count in sorted(errors.items())))
    return facts


def finalize(write_dir, game, result, started, usage):
    """Keeps the infolog, converts the data (not of a game stopped by hand), moves the demo, writes the journal."""
    game.update({"esito": result, "durata_reale_s": round(time.time() - started), "cpu_s": round(usage["cpu_s"]),
                 "ram_max_mb": usage["ram_mb"], "fine": now().isoformat(timespec="seconds")})
    save_json(os.path.join(write_dir, "manifest.json"), game)
    game["infolog"] = keep_infolog(write_dir, game)
    game["dati"] = False
    summary = {}
    if result != "interrotta_a_mano":
        out = os.path.join(SUITE, "dati", game["giorno"], game["partita_id"])
        converted = subprocess.run([sys.executable, "-B", os.path.join(SUITE_TOOLS, "converti.py"), write_dir,
                                    os.path.join(write_dir, "manifest.json"), out], capture_output=True, text=True)
        summary = load_json(os.path.join(out, "riassunto.json"), {})
        game["dati"] = converted.returncode == 0 and summary.get("snapshot", 0) > 0
        if converted.returncode != 0:
            log(f"conversione fallita {game['partita_id']}: {converted.stderr.strip().splitlines()[-1:]}")
    demos = glob.glob(os.path.join(write_dir, "demos", "*.sdfz"))
    if demos and os.path.getsize(demos[0]) > 0 and result != "interrotta_a_mano":
        target = os.path.join(SUITE, "demo", game["giorno"])
        os.makedirs(target, exist_ok=True)
        shutil.move(demos[0], os.path.join(target, game["partita_id"] + ".sdfz"))
    game["controlli"] = checks(summary, game) if summary else []
    game["ultime_righe"] = last_lines(write_dir)
    with open(JOURNAL, "a") as file:
        file.write(json.dumps({k: v for k, v in game.items() if k not in ("squadre", "boxes", "ultime_righe")},
                              ensure_ascii=False) + "\n")
    shutil.rmtree(write_dir, ignore_errors=True)
    log(f"fine {game['partita_id']}: {result}{'' if game['dati'] else ' (senza dati)'}, "
        f"{game['durata_reale_s']} s, {usage['ram_mb']} MB" + (f"; {'; '.join(game['controlli'])}" if game["controlli"] else ""))
    return game


def measure(process, usage):
    try:
        with open(f"/proc/{process.pid}/status") as file:
            for line in file:
                if line.startswith("VmHWM:"):
                    usage["ram_mb"] = max(usage["ram_mb"], int(line.split()[1]) // 1024)
        with open(f"/proc/{process.pid}/stat") as file:
            fields = file.read().rsplit(")", 1)[1].split()
            usage["cpu_s"] = (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")
    except OSError:
        pass


def wait_for_room(control):
    """Waits until no engine runs on the machine and FREE_GB of memory is available; False if stopped meanwhile."""
    said = False
    while engine_running() or memory_mb()[0] < FREE_GB * 1024:
        if not said:
            log(f"aspetto: un motore gira già o meno di {FREE_GB} GB liberi")
            said = True
        if control["stop_now"] or stop_request():
            return False
        time.sleep(WAIT_SECONDS)
    return True


def play(plan, control, attempt):
    """Plays one game of the plan on the clone; returns the finished game (its esito, dati, controlli), or None if
    the suite was stopped before the engine started."""
    if not wait_for_room(control):
        return None
    lock = take_clone(control)
    if lock is None:
        return None
    try:
        game = json.loads(json.dumps(plan))
        game.update({"partita_id": f"{now():%Y%m%d-%H%M%S}-{game['gruppo']}-{uuid.uuid4().hex[:6]}",
                     "tentativo": attempt, "giorno": now().strftime("%Y-%m-%d")})
        prepare_clone(game["commit"], game.get("scatola_nera", True), game["limite_min"] * FRAMES_PER_MINUTE)
        game.update({"costanti_hash": constants_hash(), "engine": os.path.basename(os.path.normpath(engine_dir())),
                     "inizio": now().isoformat(timespec="seconds")})
        write_dir = write_dir_for(game)
        save_json(os.path.join(write_dir, "manifest.json"), game)
        binary = "spring" if game.get("dal_vivo") else "spring-headless"
        with open(os.path.join(write_dir, "console.txt"), "w") as console:
            process = subprocess.Popen([os.path.join(engine_dir(), binary), "--isolation", "--write-dir", write_dir,
                                        "script.txt"], cwd=write_dir, stdout=console, stderr=subprocess.STDOUT,
                                       start_new_session=True)
        log(f"avvio {game['partita_id']} {game['mappa']} commit {game['commit'][:10]}"
            f"{' (dal vivo)' if game.get('dal_vivo') else ''}{f' tentativo {attempt}' if attempt > 1 else ''}")
        started = last_growth = time.time()
        last_size, usage, forced = 0, {"ram_mb": 0, "cpu_s": 0.0}, None
        wall_limit = game["limite_min"] * 60 * (3 if game.get("dal_vivo") else 2) + 600
        snapshot = os.path.join(write_dir, "suite_snapshot.csv")
        while process.poll() is None:
            measure(process, usage)
            save_json(RUNNING_FILE, {"pid": os.getpid(), "battito": now().isoformat(timespec="seconds"),
                                     "partita": game["partita_id"], "mappa": game["mappa"], "gruppo": game["gruppo"],
                                     "scheda": game.get("scheda"), "secondi": round(time.time() - started),
                                     "ram_mb": usage["ram_mb"]})
            size = os.path.getsize(snapshot) if os.path.exists(snapshot) else 0
            if size != last_size:
                last_size, last_growth = size, time.time()
            available, total = memory_mb()
            if control["stop_now"] or stop_request() == "ora":
                forced = "interrotta_a_mano"
            elif available < total * RAM_FREE_SHARE:
                forced = "fermata_memoria"
                log(f"memoria libera sotto il {RAM_FREE_SHARE:.0%}: fermo {game['partita_id']}")
            elif time.time() - last_growth > STALL_SECONDS or time.time() - started > wall_limit:
                forced = "bloccata"
            if forced:
                kill(process)
                break
            time.sleep(POLL_SECONDS)
        result = forced or outcome(write_dir, game, process.returncode)
        return finalize(write_dir, game, result, started, usage)
    finally:
        try:
            restore_clone()
        finally:
            lock.close()
            save_json(RUNNING_FILE, {"pid": os.getpid(), "battito": now().isoformat(timespec="seconds")})


# ---------- the loop ----------

def take_suite_lock():
    handle = open(SUITE_LOCK, "w")
    try:
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        handle.close()
        return None
    return handle


def alive():
    """True if the loop runs (it holds suite.lock)."""
    handle = take_suite_lock()
    if handle is None:
        return True
    handle.close()
    return False


def watch_request(plan):
    """A request of `suite guarda` makes the next game live; with a group, a free game of that group goes first."""
    if not os.path.exists(WATCH_FILE):
        return plan
    request = open(WATCH_FILE).read().strip()
    os.remove(WATCH_FILE)
    if request and request not in GROUPS:
        log(f"guarda: gruppo sconosciuto {request}")
        return plan
    log(f"guarda: la prossima partita{' ' + request if request else ''} con la grafica")
    return {"guarda": request}


def run_suite(args):
    os.makedirs(SUITE, exist_ok=True)
    lock = take_suite_lock()
    if lock is None:
        print("la suite gira già")
        return 1
    for path in (STOP_FILE, STOPPED_FILE):
        if os.path.exists(path):
            os.remove(path)
    for stale in glob.glob(os.path.join(SUITE, "lavoro", "*")):
        log(f"cartella rimasta da una suite interrotta, cancellata: {os.path.basename(stale)}")
        shutil.rmtree(stale, ignore_errors=True)
    control = {"stop_now": False}
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, lambda *_: control.update(stop_now=True))
    options = {"profilo": args.profilo, "gruppi": args.gruppi.split(",") if args.gruppi else list(GROUPS),
               "giri": args.giri, "specchio": args.specchio, "riferimento": args.riferimento}
    pool = json.load(open(os.path.join(SUITE_TOOLS, "pool.json")))
    state = load_json(STATE_FILE, {})
    state["giri_fatti"] = 0
    try:
        fetch_clone()
        sha = resolve(BRANCH)
    except (subprocess.CalledProcessError, SuiteError) as error:
        stopped(f"il clone non si aggiorna: {error}")
        return 1
    if state.get("blocco_commit") != sha:
        state.update({"blocco": f"{now():%Y%m%d}-{sha[:8]}", "blocco_commit": sha})
    state["libera_commit"] = sha
    log(f"suite avviata: commit {sha[:10]} di {BRANCH}, gruppi {','.join(options['gruppi'])}, BARb {args.profilo}"
        f"{', specchio' if args.specchio else ''}{', riferimento' if args.riferimento else ''}")
    attempts = state.setdefault("tentativi", {})
    try:
        while True:
            save_json(STATE_FILE, state)
            request = stop_request()
            if control["stop_now"] or request == "ora":
                stopped("stop ora, a mano", by_hand=True)
                break
            if request == "fine":
                stopped("stop, a mano", by_hand=True)
                break
            live = watch_request(None)
            if live and live["guarda"]:
                plan = free_plan(state, pool, live["guarda"], options) | {
                    "commit": state["libera_commit"], "blocco": state["blocco"]}
                state["libera"] = plan
            else:
                plan = next_free_plan(state, pool, options)
            if plan is None:
                stopped(f"fatti i {options['giri']} giri chiesti")
                break
            plan["dal_vivo"] = bool(live)
            key = f"libera:{plan['giro']}:{plan['gruppo']}:{plan['mappa']}"
            attempt = attempts.get(key, 0) + 1
            attempts[key] = attempt
            save_json(STATE_FILE, state)
            game = play(plan, control, attempt)
            if game is None:
                continue
            result = game["esito"]
            if result == "interrotta_a_mano":
                attempts[key] = attempt - 1  # played again from the start, as the same attempt
                continue
            if result == "fermata_memoria":
                stopped(f"memoria libera sotto il {RAM_FREE_SHARE:.0%} durante {game['partita_id']}: "
                        "la partita è stata fermata e non ne parte un'altra")
                break
            state.pop("libera", None)
            attempts.pop(key, None)
    except SuiteError as error:
        stopped(str(error))
    except Exception as error:  # written down, so that the controller does not take it for a death without reason
        stopped(f"errore della suite: {type(error).__name__}: {error}")
        raise
    finally:
        save_json(STATE_FILE, state)
        save_json(RUNNING_FILE, {})
        lock.close()
    return 0


# ---------- commands ----------

def status():
    print("suite: " + ("gira" if alive() else "ferma"))
    stop = load_json(STOPPED_FILE, None)
    if stop and not alive():
        print(f"  fermata il {stop.get('ora')}: {stop.get('motivo')}")
    running = load_json(RUNNING_FILE, {})
    if isinstance(running, dict) and running.get("partita") and alive():
        print(f"  in corso: {running['partita']} {running['mappa']}, {running['secondi']} s, {running['ram_mb']} MB")
    print("ultime partite:")
    if os.path.exists(JOURNAL):
        for line in open(JOURNAL).readlines()[-8:]:
            game = json.loads(line)
            print(f"  {game['partita_id']} {game.get('mappa')}: {game['esito']}{'' if game.get('dati') else ' (senza dati)'}")


def main():
    parser = argparse.ArgumentParser(prog="suite")
    sub = parser.add_subparsers(dest="command", required=True)
    run = sub.add_parser("corri", help="the loop; usually through `suite via`")
    run.add_argument("--profilo", default=BARB_PROFILE, help="profile of BARb in the free rounds")
    run.add_argument("--gruppi", default="", help="groups of a free round, comma separated (default all)")
    run.add_argument("--giri", type=int, default=0, help="free rounds before stopping (0: until stopped)")
    run.add_argument("--specchio", action="store_true", help="every free game followed by its mirror")
    run.add_argument("--riferimento", action="store_true", help="free games of BARb against BARb")
    stop = sub.add_parser("stop")
    stop.add_argument("ora", nargs="?", default="")
    watch = sub.add_parser("guarda")
    watch.add_argument("gruppo", nargs="?", default="")
    sub.add_parser("stato")
    args = parser.parse_args()
    os.makedirs(SUITE, exist_ok=True)
    if args.command == "corri":
        return run_suite(args)
    if args.command == "stop":
        with open(STOP_FILE, "w") as file:
            file.write("ora" if args.ora == "ora" else "fine")
        print("la suite si ferma " + ("ora" if args.ora == "ora" else "alla fine della partita in corso"))
    elif args.command == "guarda":
        with open(WATCH_FILE, "w") as file:
            file.write(args.gruppo)
    elif args.command == "stato":
        status()
    return 0


if __name__ == "__main__":
    sys.exit(main())
