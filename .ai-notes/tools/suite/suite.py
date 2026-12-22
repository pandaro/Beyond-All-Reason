"""The SGO suite: games of SGO against BARb, data collection only. It never changes the code of SGO.

Commands (the launcher `suite` runs this file with the Python of ~/.spring/sgo-suite/venv):
  suite via [--profilo easy] [--gruppi 1v1,2v2,...] [--giri N] [--specchio] [--riferimento] [--solo-coda]
            [--senza-controllore] [--controllo SECONDI]
                     the loop in tmux (session "suite", window "corsa") and its controller (window "controllore"):
                     first the cards of the queue, then the free rounds
  suite corri [the same options of the loop]   the loop itself, in this terminal
  suite stop [ora]   stop after the game running ("ora": now, the game running is lost and played again)
  suite stato        what runs, what was played last
  suite guarda [gruppo]   the next game (of that group) with graphics, at normal speed
  suite controllo    for the controller: the suite alive or not, the games since the last check, memory and disk
  suite rilancia     for the controller: starts the loop again if it died without a written reason (not a third
                     time in a row)
  suite nota <testo|->   a line in note/<day>.md ("-": the lines of stdin; controllore.sh files so the controller's
                     answer)
  suite vivo         exit status 0 if the loop runs, 2 if it stopped with a reason, 1 if it died without one
  suite scena <nome> [corse] [commit]   a scene of the test bench (run_sgo_scene.sh) on the clone, one run at a time
                     (default 4 runs, HEAD of the real repository); it waits for the game of the suite in progress
  suite replay <file.sdfz | cartella> ...   replays of real games in the queue, as a card of kind replay: played
                     again by their own engine and game with the observer as a widget (replay.py)

A card is a JSON file in coda/ (see LEGGIMI.md): its games, played in order, a card after the other in order of
name; a card left halfway goes on from the game after the last one finished. When its games are over, its
summaries go to dati/<card>/ and the card to coda/fatte/.

A game that crashes (or hangs, or ends with no data) is played again the same; if it crashes again it is left out,
with a line in saltate.json; three games left out in a row stop the suite.

A free round is one game per group (1v1, 2v2, 3v3, 4v4, 5v5, 8v8, FFA), the map drawn from the pool without repeats,
sides alternated, factions in turn, SGO against BARb of the profile given. The commit is the one of the branch sgo1
of the real repository when the suite starts.

Everything lives in ~/.spring/sgo-suite. An engine plays only the clone giochi/games/BAR.sdd: before every game the
clone is fetched from the real repository (remote "vero") and checked out at the commit of the game; the observer
(suite_observer.lua), the control gadget (engine_game_gadget.lua) and the black box on are changes of its working
tree, undone after the game. The engine runs isolated (--isolation --write-dir), its games/ holds only the clone.
"""
import argparse
import collections
import datetime
import fcntl
import glob
import gzip
import json
import os
import random
import re
import shlex
import shutil
import signal
import subprocess
import sys
import time
import uuid

import replay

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
QUEUE = os.path.join(SUITE, "coda")  # the cards of the jobs, played in order of name
DONE = os.path.join(QUEUE, "fatte")
DISCARDED = os.path.join(QUEUE, "scartate")  # cards that cannot be read or played, with the reason
OPTIONS_FILE = os.path.join(SUITE, "opzioni.json")  # the options of the last `suite via`, for `suite rilancia`
ERRORS_FILE = os.path.join(SUITE, "suite.err")  # what the loop writes on stderr
SESSION = "suite"  # the tmux session: window "corsa" (the loop) and "controllore"
SUMMARY_KINDS = ("termometro", "scaletta", "perso", "tempi")
CHECK_FILE = os.path.join(SUITE, "controllore.json")  # when the controller looked last
WATCH_STATE = os.path.join(SUITE, "sorveglia.json")  # when the script of the controller looked last
QUIET_BEAT_SECONDS = 900  # the loop gives no sign for this long: something happened
NOTES = os.path.join(SUITE, "note")  # the controller's note, one a day
RELAUNCHES = 2  # relaunches in a row of a suite dead without a reason; the next one is not done
DISK_GB = 5  # less free disk than this: the suite stops before the next game
SKIPPED_FILE = os.path.join(SUITE, "saltate.json")  # games left out after two crashes; their map and group are not
# drawn again in the free rounds until the line is removed by hand
# the changes of the clone's working tree, undone after every game
OBSERVER = "luarules/gadgets/suite_observer.lua"
CONTROL = "luarules/gadgets/dbg_shard_engine_game.lua"
DEBUG_GM = "luarules/gadgets/ai/SGO/debug_gm.lua"
CORE_MARK = "local newObserver --@CORE@"  # the line of a wrapper of the observer that gets observer_core.lua
# the columns of a game and of its teams that only a replay fills (null in the games of the suite)
REPLAY_GAME_KEYS = ("partita_vera", "data_vera", "gioco", "durata_vera_s")
REPLAY_TEAM_KEYS = ("giocatore", "grado", "abilita", "incertezza")

GROUPS = ("1v1", "2v2", "3v3", "4v4", "5v5", "8v8", "ffa")
FFA_SIZES = (3, 5, 8, 16)
FACTIONS = ("Armada", "Cortex", "Legion")
BARB_PROFILE = "easy"  # the measure chosen by the user
STALL_SECONDS = 300  # no new snapshot data for this long: the game is stuck
POLL_SECONDS = 2
WAIT_SECONDS = 10
FRAMES_PER_MINUTE = 1800
SPEED_COMMANDS = "2:setmaxspeed 100|3:setminspeed 100|"  # taken out of every startscript: the observer sets the speed
FREE_GB = 10  # a game starts only with this much memory available and no other engine running
RAM_FREE_SHARE = 0.10  # memory always left free while a game runs; below it the game is stopped, and the suite
# outcomes of a game that played to its end
PLAYED = ("vittoria_sgo", "vittoria_barb", "vittoria_ally", "pari", "limite", "replay_finita")
# outcomes of a crash (also a game with no data): played again once, then left out
CRASHED = ("crash", "bloccata", "uscita_anticipata")
ATTEMPTS = 2  # a game that crashes this many times is left out
BUILD_ALARM_MIN = 5  # "SGO does not build" only in a game that lasted this long
ARMY_ALARM_MIN = 10  # "SGO makes no army" the same
SKIPPED_IN_A_ROW = 3  # games left out one after the other: the suite stops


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


def observer_source(wrapper, commands=False):
    """The observer as the engine reads it: a wrapper (the gadget suite_observer.lua or the widget
    suite_observer_widget.lua) with observer_core.lua pasted where it says --@CORE@, the commands on if asked."""
    text = open(os.path.join(SUITE_TOOLS, wrapper)).read()
    core = open(os.path.join(SUITE_TOOLS, "observer_core.lua")).read()
    if CORE_MARK not in text:
        raise SuiteError(f"{wrapper}: manca {CORE_MARK}")
    text = text.replace(CORE_MARK, "local newObserver = (function()\n" + core + "\nend)()")
    return re.sub(r"(?m)^local COMMANDS = .*$", f"local COMMANDS = {'true' if commands else 'false'}", text)


TUNE_DIR = "luarules/gadgets/ai/SGO"


def number_text(value):
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise SuiteError(f"costante non numerica: {value!r}")
    return str(int(value)) if float(value).is_integer() else repr(float(value))


def apply_constants(constants):
    """Sets the constants of a game: in luarules/gadgets/ai/SGO/ the line `local NAME = <value> --@tune <min> <max>`
    changes its value only. NAME or file.lua:NAME. SuiteError if the name is not there, is in more files, the line has
    no --@tune or the value is out of its interval."""
    for key, value in constants.items():
        file_name, _, name = key.rpartition(":")
        pattern = re.compile(rf"(?m)^(local {re.escape(name)} = )(\S+)( --@tune )(\S+) (\S+)")
        loose = re.compile(rf"(?m)^local {re.escape(name)} = ")
        found = []
        for root, _, names in os.walk(os.path.join(CLONE, TUNE_DIR)):
            for entry in sorted(names):
                if entry.endswith(".lua") and (not file_name or entry == file_name):
                    path = os.path.join(root, entry)
                    text = open(path).read()
                    if loose.search(text):
                        found.append((path, text))
        if not found:
            raise SuiteError(f"costante {key}: non c'è in {TUNE_DIR}")
        if len(found) > 1:
            raise SuiteError(f"costante {key}: c'è in più file ({', '.join(os.path.basename(f[0]) for f in found)}): "
                             "serve file.lua:NOME")
        path, text = found[0]
        match = pattern.search(text)
        if len(pattern.findall(text)) != 1 or not match:
            raise SuiteError(f"costante {key}: la riga non ha --@tune, o la riga non è una sola")
        low, high = float(match.group(4)), float(match.group(5))
        number_text(value)
        if not low <= value <= high:
            raise SuiteError(f"costante {key}: {value} fuori da {match.group(4)} {match.group(5)}")
        text = text[:match.start(2)] + number_text(value) + text[match.end(2):]
        with open(path, "w") as file:
            file.write(text)


def prepare_clone(sha, blackbox, end_frame, commands=False, constants=None):
    """The clone at the commit, with the observer, the control gadget and, if asked, the black box on and the
    constants of the card."""
    git("checkout", "-q", "-f", "--detach", sha)
    git("clean", "-fdq", "--", "luarules")
    with open(os.path.join(CLONE, OBSERVER), "w") as file:
        file.write(observer_source("suite_observer.lua", commands))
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
    if constants:
        try:
            apply_constants(constants)
        except SuiteError:
            restore_clone()
            raise


def constants_hash():
    digest = subprocess.run(
        f"grep -rh -- '--@tune' '{CLONE}/luarules/gadgets/ai' | sha1sum",
        shell=True, capture_output=True, text=True).stdout.split()
    return digest[0][:12] if digest else ""


# ---------- free rounds ----------

def skipped_pairs():
    """The maps and groups left out of the free rounds: not those of a replay."""
    return {(line.get("mappa"), line.get("gruppo")) for line in load_json(SKIPPED_FILE, []) if not line.get("replay")}


def draw(state, pool, group):
    """A map of the group from its bag, without repeats until the bag is empty; never a map left out in that group
    (saltate.json). None if every map of the group is left out."""
    bags = state.setdefault("sacchi", {})
    skipped = skipped_pairs()
    for _ in range(2):
        bag = bags.get(group) or []
        while bag:
            entry = bag.pop()
            if (entry["map"], entry["gruppo"]) not in skipped:
                return entry
        if group == "ffa":
            entries = [{"gruppo": f"ffa{n}", **e} for n in FFA_SIZES for e in pool["groups"][f"ffa{n}"]]
        else:
            entries = [{"gruppo": group, **e} for e in pool["groups"][group]]
        random.shuffle(entries)
        bags[group] = entries
    return None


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
    SGO in turn, of BARb drawn (in the 3v3 one a team, in an order drawn: order 43)."""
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
    sgo_index, barb_index = 0, 0
    # order 43: in the 3v3 BARb has one faction a team, in an order drawn
    barb_factions = rng.sample(FACTIONS, len(FACTIONS)) if group == "3v3" else None
    for t in teams:
        if t["ai"] == "SGO":
            t["fazione"] = FACTIONS[(turn + sgo_index) % len(FACTIONS)]
            t["profilo"] = ""
            sgo_index += 1
        else:
            t["fazione"] = barb_factions[barb_index % len(barb_factions)] if barb_factions else rng.choice(FACTIONS)
            t["profilo"] = profile
            barb_index += 1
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
    if entry is None:
        log(f"gruppo {group}: tutte le mappe sono saltate, lo lascio")
        return None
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
    plan.update({"tipo": "libera", "giro": state.get("giri", 0), "scatola_nera": True, "profilo_barb": options["profilo"],
                 "comandi": options["comandi"]})
    return plan


def draw_possible(state, pool, group):
    skipped = skipped_pairs()
    names = [f"ffa{n}" for n in FFA_SIZES] if group == "ffa" else [group]
    return any((e["map"], name) not in skipped for name in names for e in pool["groups"].get(name, []))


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
        plan = None
        while plan is None and round_left:
            plan = free_plan(state, pool, round_left.pop(0), options)
        if plan is None:
            return next_free_plan(state, pool, options) if any(draw_possible(state, pool, g) for g in options["gruppi"]) \
                else None
        if options["specchio"] and plan["modo"] != "riferimento":
            state["specchio_dopo"] = mirror(plan) | {"giro": plan["giro"]}
    plan["commit"] = state["libera_commit"]
    plan["blocco"] = state["blocco"]
    state["libera"] = plan
    return plan


# ---------- the queue ----------

def parse_startscript(name):
    """The map and the teams (team, ally, fazione, ai, profilo) of a startscript of .ai-notes/tools/startscripts."""
    text = open(os.path.join(TOOLS, "startscripts", name + ".txt")).read()
    found = re.search(r"MapName=([^;]*);", text)
    if not found or "@QUIT_FRAME@" not in text:
        raise ValueError(f"startscript {name}: senza MapName o senza @QUIT_FRAME@")
    teams = {}
    for match in re.finditer(r"\[TEAM(\d+)\]\s*\{([^}]*)\}", text):
        side, ally = re.search(r"Side=([^;]*);", match.group(2)), re.search(r"AllyTeam=(\d+);", match.group(2))
        teams[int(match.group(1))] = {"team": int(match.group(1)), "ally": int(ally.group(1)) if ally else 0,
                                      "fazione": side.group(1).strip() if side else "", "ai": "", "profilo": ""}
    headers = list(re.finditer(r"\[(AI|TEAM|ALLYTEAM|PLAYER)(\d+)\]", text))
    for index, match in enumerate(headers):
        if match.group(1) != "AI":
            continue
        segment = text[match.end(): headers[index + 1].start() if index + 1 < len(headers) else len(text)]
        team, short = re.search(r"\bTeam=(\d+);", segment), re.search(r"ShortName=([^;]*);", segment)
        profile = re.search(r"profile=([^;]*);", segment)
        if team and int(team.group(1)) in teams:
            teams[int(team.group(1))].update(ai=short.group(1).strip() if short else "",
                                             profilo=profile.group(1).strip() if profile else "")
    return found.group(1).strip(), [teams[team] for team in sorted(teams)]


def group_of(teams):
    sizes = collections.Counter(t["ally"] for t in teams)
    if len(sizes) == 2 and len(set(sizes.values())) == 1:
        size = next(iter(sizes.values()))
        return f"{size}v{size}"
    if all(count == 1 for count in sizes.values()):
        return f"ffa{len(sizes)}"
    return "v".join(str(sizes[ally]) for ally in sorted(sizes))


def pool_boxes(pool, group, map_name):
    """The start boxes of a map from the pool; a strip on the left and one on the right if the map is not there."""
    if group.startswith("ffa"):
        return None
    for entry in pool["groups"].get(group, []):
        if entry["map"] == map_name:
            return entry["boxes"]
    return [[0, 0, 0.25, 1], [0.75, 0, 1, 1]]


def card_name(path):
    return os.path.splitext(os.path.basename(path))[0]


def load_card(path, pool):
    """A card of the queue and its games in the order they are played; ValueError (or KeyError, TypeError) if it
    is wrong."""
    with open(path) as file:
        card = json.load(file)
    name = card_name(path)
    if card.get("tipo") == "replay":
        return card, replay_games(card, name)
    labels = card.get("commit")
    if not isinstance(labels, dict) or not labels:
        raise ValueError("«commit» dev'essere un oggetto: etichetta → commit")
    for kind in card.get("riassunti", []):
        if kind not in SUMMARY_KINDS:
            raise ValueError(f"riassunto sconosciuto: {kind} (si può: {', '.join(SUMMARY_KINDS)})")
    games = []
    for number, serie in enumerate(card["serie"], 1):
        serie_name = serie.get("nome", str(number))
        commits = serie.get("commit", list(labels))
        commits = [commits] if isinstance(commits, str) else commits
        for label in commits:
            if label not in labels:
                raise ValueError(f"serie {serie_name}: commit {label} non è tra quelli della scheda")
        reps, minutes = int(serie.get("ripetizioni", 1)), int(serie["minuti"])
        if serie.get("alterna_commit", True):
            order = [(n, label) for n in range(reps) for label in commits]
        else:
            order = [(n, label) for label in commits for n in range(reps)]
        alternate_sides = serie.get("alterna_lati", True)
        scripts = serie.get("startscript")
        if scripts:
            scripts = [scripts] if isinstance(scripts, str) else scripts
            parsed = {script: parse_startscript(script) for script in scripts}
            if serie.get("estrai"):  # drawn without repeats until all are out, then again; the same draw on a resumed card
                draw_rng, drawn = random.Random(f"{name}/{serie_name}/estrai"), []
                while len(drawn) < reps:
                    deck = list(scripts)
                    draw_rng.shuffle(deck)
                    drawn += deck
        else:
            group, map_name = serie["formato"], serie["mappa"]
            if group not in GROUPS[:-1] and not re.fullmatch(r"ffa\d+", group):
                raise ValueError(f"serie {serie_name}: formato sconosciuto {group}")
            boxes = serie.get("boxes") or pool_boxes(pool, group, map_name)
            profile = serie.get("profilo_barb", card.get("profilo_barb", BARB_PROFILE))
        for n, label in order:
            base = {"tipo": "scheda", "scheda": name, "serie": serie_name, "ripetizione": n + 1,
                    "etichetta_commit": label, "ref": str(labels[label]), "limite_min": minutes,
                    "scatola_nera": bool(card.get("scatola_nera", True)), "modo": "normale",
                    "comandi": bool(serie.get("comandi", card.get("comandi", True)))}
            constants = dict(serie.get("costanti", card.get("costanti", {})))
            constants.update(serie.get("costanti_commit", card.get("costanti_commit", {})).get(label, {}))
            if constants:
                base["costanti"] = constants
            if scripts:
                if serie.get("estrai"):
                    script = drawn[n]
                else:
                    script = scripts[n % len(scripts)] if alternate_sides else scripts[0]
                map_name, teams = parsed[script]
                plan = base | {"startscript": script, "mappa": map_name, "squadre": teams, "gruppo": group_of(teams),
                               "boxes": None}
            else:
                side = (int(serie.get("lato", 0)) + (n if alternate_sides else 0)) % 2
                rng = random.Random(f"{name}/{serie_name}/{n}")
                plan = generated_plan(group, map_name, boxes, minutes, side, n, profile, rng) | base
                plan["profilo_barb"] = profile
            games.append(plan)
    if not games:
        raise ValueError("nessuna partita")
    return card, games


def replay_games(card, name):
    """The games of a card of replays: one per file, in its order; a replay whose header cannot be read is a game
    left out when its turn comes, with the reason."""
    files = card.get("replay")
    if not isinstance(files, list) or not files:
        raise ValueError("una scheda di replay vuole «replay»: l'elenco dei file")
    games = []
    for number, path in enumerate(files, 1):
        try:
            plan = replay.plan(path)
        except ValueError as error:
            plan = {"tipo": "replay", "origine": "replay", "replay": path, "mappa": "?", "gruppo": "?", "squadre": [],
                    "limite_min": 1, "errore": str(error)}
        games.append(plan | {"scheda": name, "serie": "replay", "ripetizione": number, "etichetta_commit": None})
    return games


def discard(path, error):
    os.makedirs(DISCARDED, exist_ok=True)
    target = os.path.join(DISCARDED, os.path.basename(path))
    shutil.move(path, target)
    with open(target + ".perché", "w") as file:
        file.write(f"{error}\n")
    log(f"scheda {card_name(path)} scartata, in coda/scartate: {error}")


def journal():
    games = []
    if os.path.exists(JOURNAL):
        with open(JOURNAL) as file:
            for line in file:
                try:
                    games.append(json.loads(line))
                except ValueError:
                    pass
    return games


def run_tool(arguments, target, head=""):
    with open(target, "w") as file:
        file.write(head)
        file.flush()
        subprocess.run([sys.executable, "-B", *arguments], stdout=file, stderr=subprocess.STDOUT, cwd=TOOLS)


def summarize(name, card, out):
    """The summaries of a card in dati/<card>/: partite.tsv (every attempt) and, for every series, the tools asked
    (termometro and scaletta: the first commit against each other; perso and tempi: one per commit), on the
    infologs of the games that played to their end with data. A comparison takes only the complete pairs, the same
    repetition with both labels, in the same order; the repetitions without a pair are named in its first line. If
    a label has no such games its file says so, and there is no comparison."""
    os.makedirs(out, exist_ok=True)
    games = [g for g in journal() if g.get("scheda") == name]
    columns = ("indice", "serie", "ripetizione", "etichetta_commit", "commit", "startscript", "mappa", "tentativo",
               "partita_id", "esito", "dati", "durata_reale_s", "ram_max_mb", "controlli")
    with open(os.path.join(out, "partite.tsv"), "w") as file:
        file.write("\t".join(columns) + "\n")
        for g in games:
            file.write("\t".join("; ".join(g[c]) if isinstance(g.get(c), list) else
                                 "" if g.get(c) is None else str(g[c]) for c in columns) + "\n")
    usable = {g["indice"]: g for g in games if g.get("dati") and g["esito"] in PLAYED and g.get("infolog")}
    temporary = os.path.join(SUITE, "lavoro", f"riassunto-{name}")
    shutil.rmtree(temporary, ignore_errors=True)
    os.makedirs(temporary)
    files = collections.defaultdict(dict)  # (serie, label) -> repetition -> infolog
    for g in sorted(usable.values(), key=lambda g: g["indice"]):
        script = f"{g['startscript']}_" if g.get("startscript") else ""
        path = os.path.join(temporary, f"{g['serie']}-{g['etichetta_commit']}-{g['ripetizione']:02d}_{script}{g['partita_id']}.txt")
        with gzip.open(g["infolog"], "rb") as packed, open(path, "wb") as plain:
            shutil.copyfileobj(packed, plain)
        files[(g["serie"], g["etichetta_commit"])][g["ripetizione"]] = path
    for number, planned in enumerate(card.get("serie", []), 1):
        serie = planned.get("nome", str(number))
        commits = planned.get("commit", list(card["commit"]))
        commits = [commits] if isinstance(commits, str) else commits
        labels = [label for label in commits if files.get((serie, label))]
        for kind in card.get("riassunti", []):
            if kind in ("termometro", "scaletta"):
                tool = os.path.join(TOOLS, kind + ".py")
                if len(labels) == 1:
                    run_tool([tool, *files[(serie, labels[0])].values()],
                             os.path.join(out, f"{serie}-{kind}-{labels[0]}.txt"))
                for label in commits[1:]:
                    first, second = files[(serie, commits[0])], files[(serie, label)]
                    pairs = [n for n in first if n in second]
                    alone = [str(n) for n in range(1, int(planned.get("ripetizioni", 1)) + 1) if n not in pairs]
                    head = f"Ripetizioni senza coppia: {', '.join(alone)}\n\n" if alone else ""
                    target = os.path.join(out, f"{serie}-{kind}-{commits[0]}-{label}.txt")
                    if pairs:
                        run_tool([tool, *(first[n] for n in pairs), "--", *(second[n] for n in pairs)], target, head)
                        continue
                    empty = [one for one in (commits[0], label) if one not in labels]
                    reason = f"nessuna partita buona di {' e '.join(empty)}" if empty else "nessuna coppia completa"
                    with open(target, "w") as file:
                        file.write(f"Niente confronto: {reason}\n")
            else:
                tool = [os.path.join(TOOLS, "blackbox.py"), "--perso"] if kind == "perso" else [
                    os.path.join(TOOLS, "tempi.py")]
                for label in labels:
                    run_tool([*tool, *files[(serie, label)].values()], os.path.join(out, f"{serie}-{kind}-{label}.txt"))
    shutil.rmtree(temporary, ignore_errors=True)


def next_card_plan(state, pool):
    """The next game of the queue, None when the queue is empty. A card whose games are all played gets its
    summaries and moves to coda/fatte; a card that cannot be read, or whose commits are not there, to
    coda/scartate."""
    for path in sorted(glob.glob(os.path.join(QUEUE, "*.json"))):
        name = card_name(path)
        try:
            card, games = load_card(path, pool)
        except (OSError, ValueError, KeyError, TypeError) as error:
            discard(path, error)
            continue
        cards = state.setdefault("schede", {})
        progress = cards.setdefault(name, {"fatte": []})
        left = [index for index in range(len(games)) if index not in progress["fatte"]]
        if not left:
            summarize(name, card, os.path.join(SUITE, "dati", name))
            os.makedirs(DONE, exist_ok=True)
            shutil.move(path, os.path.join(DONE, os.path.basename(path)))
            state.setdefault("schede_finite", {})[name] = cards.pop(name) | {"finita": now().isoformat(timespec="seconds")}
            log(f"scheda {name} finita: riassunti in dati/{name}, la scheda in coda/fatte")
            continue
        if card.get("tipo") == "replay":
            index = left[0]
            return games[index] | {"indice": index, "commit": None, "blocco": f"scheda-{name}"}
        if progress.get("riferimenti") != card["commit"]:
            try:
                fetch_clone()
                progress["commit"] = {label: resolve(ref) for label, ref in card["commit"].items()}
            except (subprocess.CalledProcessError, SuiteError) as error:
                cards.pop(name)
                discard(path, error)
                continue
            progress.update(riferimenti=card["commit"], inizio=now().isoformat(timespec="seconds"))
            log(f"scheda {name}: {len(games)} partite, " + ", ".join(
                f"{label} {sha[:10]}" for label, sha in progress["commit"].items()))
        index = left[0]
        plan = games[index] | {"indice": index, "commit": progress["commit"][games[index]["etichetta_commit"]],
                               "blocco": f"scheda-{name}"}
        return plan
    return None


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
    # the debug commands of the startscript run again when its replay is watched: the speed is set by the observer,
    # only in a headless game that is not a replay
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
        if game.get("muto"):  # suite guarda --muto: no sound, in the copy only
            path = os.path.join(write_dir, "springsettings.cfg")
            settings = re.sub(r"(?m)^snd_volmaster.*\n?", "", open(path).read())
            with open(path, "w") as file:
                file.write(settings.rstrip("\n") + "\nsnd_volmaster = 0\n")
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


def last_lines(write_dir, count=15):
    """For saltate.json: the lines of the infolog (or of the console) that say Fatal, Error or crash, then its last
    lines."""
    for name in ("infolog.txt", "console.txt"):
        path = os.path.join(write_dir, name)
        if os.path.exists(path):
            with open(path, errors="replace") as file:
                lines = [line.rstrip("\n") for line in file]
            if lines:
                alarms = [line for line in lines if re.search(r"Fatal|[Ee]rror|crash", line)]
                return alarms[:10] + ["..."] + lines[-count:]
    return []


def checks(summary, game):
    """What the controller looks at, as short facts: an early end, SGO that does not build (in a game of at least
    BUILD_ALARM_MIN minutes) or makes no army (ARMY_ALARM_MIN), errors."""
    facts = []
    end = summary.get("frame_fine")
    minutes = (end or 0) / FRAMES_PER_MINUTE
    if game.get("origine") != "replay" and end is not None and end < min(game["limite_min"], 5) * FRAMES_PER_MINUTE:
        facts.append(f"finita presto, al minuto {end / FRAMES_PER_MINUTE:.1f}")
    for team, seen in sorted(summary.get("squadre", {}).items(), key=lambda item: int(item[0])):
        if seen.get("ai") != "SGO":
            continue
        if not seen.get("edifici") and minutes >= BUILD_ALARM_MIN:
            facts.append(f"SGO team {team} non costruisce")
        if not seen.get("esercito") and minutes >= ARMY_ALARM_MIN:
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
    game["controlli"] = checks(summary, game) if game["dati"] else []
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


def left_out(game, result, reason):
    """A replay left out before its engine starts (unreadable, or its engine, game or map missing): a line in the
    journal, with the reason."""
    game.update({"esito": result, "motivo": reason, "dati": False, "controlli": [], "durata_reale_s": 0,
                 "fine": now().isoformat(timespec="seconds")})
    with open(JOURNAL, "a") as file:
        file.write(json.dumps({k: v for k, v in game.items() if k not in ("squadre", "boxes")}, ensure_ascii=False)
                   + "\n")
    log(f"fine {game['partita_id']}: {result}: {reason}")
    return game


def play(plan, control, attempt, key):
    """Plays one game of the plan on the clone, or a replay with its own engine and game; returns the finished game
    (its esito, dati, controlli), or None if the suite was stopped before the engine started."""
    if not wait_for_room(control):
        return None
    replaying = plan["tipo"] == "replay"
    lock = None if replaying else take_clone(control)
    if lock is None and not replaying:
        return None
    try:
        game = json.loads(json.dumps(plan))
        if replaying:
            return play_replay(game, control, attempt, key)
        game.update({"partita_id": f"{now():%Y%m%d-%H%M%S}-{game['gruppo']}-{uuid.uuid4().hex[:6]}",
                     "tentativo": attempt, "giorno": now().strftime("%Y-%m-%d"), "origine": "suite",
                     "comandi": bool(game.get("comandi"))})
        game.update({key: None for key in REPLAY_GAME_KEYS})
        for team in game["squadre"]:
            team.update({key: None for key in REPLAY_TEAM_KEYS})
        prepare_clone(game["commit"], game.get("scatola_nera", True), game["limite_min"] * FRAMES_PER_MINUTE,
                      game["comandi"], game.get("costanti"))
        game.update({"costanti_hash": constants_hash(), "engine": os.path.basename(os.path.normpath(engine_dir())),
                     "inizio": now().isoformat(timespec="seconds")})
        write_dir = write_dir_for(game)
        save_json(os.path.join(write_dir, "manifest.json"), game)
        binary = "spring" if game.get("dal_vivo") else "spring-headless"
        log(f"avvio {game['partita_id']} {game['mappa']} commit {game['commit'][:10]}"
            f"{' (dal vivo)' if game.get('dal_vivo') else ''}{f' tentativo {attempt}' if attempt > 1 else ''}")
        process, forced, started, usage = run_engine(
            [os.path.join(engine_dir(), binary), "--isolation", "--write-dir", write_dir, "script.txt"], write_dir, game,
            control, key, os.path.join(write_dir, "suite_snapshot.csv"))
        result = forced or outcome(write_dir, game, process.returncode)
        return finalize(write_dir, game, result, started, usage)
    finally:
        try:
            if lock is not None:
                restore_clone()
        finally:
            if lock is not None:
                lock.close()
            save_json(RUNNING_FILE, {"pid": os.getpid(), "battito": now().isoformat(timespec="seconds")})


def run_engine(command, write_dir, game, control, key, watched):
    """Runs an engine until it ends, is stopped, hangs (the file watched does not grow for STALL_SECONDS, but not in a
    game watched live, that may be paused) or uses too much memory; returns (process, forced outcome or None, start
    time, usage)."""
    with open(os.path.join(write_dir, "console.txt"), "w") as console:
        process = subprocess.Popen(command, cwd=write_dir, stdout=console, stderr=subprocess.STDOUT,
                                   start_new_session=True)
    started = last_growth = time.time()
    last_size, usage, forced = 0, {"ram_mb": 0, "cpu_s": 0.0}, None
    live = bool(game.get("dal_vivo"))  # a game watched may stay paused: no stall (order 44)
    wall_limit = game["limite_min"] * 60 * (3 if live else 2) + 600
    while process.poll() is None:
        measure(process, usage)
        save_json(RUNNING_FILE, {"pid": os.getpid(), "battito": now().isoformat(timespec="seconds"),
                                 "partita": game["partita_id"], "mappa": game["mappa"], "gruppo": game["gruppo"],
                                 "scheda": game.get("scheda"), "secondi": round(time.time() - started),
                                 "ram_mb": usage["ram_mb"], "motore_pid": process.pid, "chiave": key})
        size = os.path.getsize(watched) if os.path.exists(watched) else 0
        if size != last_size:
            last_size, last_growth = size, time.time()
        available, total = memory_mb()
        if control["stop_now"] or stop_request() == "ora":
            forced = "interrotta_a_mano"
        elif available < total * RAM_FREE_SHARE:
            forced = "fermata_memoria"
            log(f"memoria libera sotto il {RAM_FREE_SHARE:.0%}: fermo {game['partita_id']}")
        elif not live and time.time() - last_growth > STALL_SECONDS or time.time() - started > wall_limit:
            forced = "bloccata"
        if forced:
            kill(process)
            break
        time.sleep(POLL_SECONDS)
    return process, forced, started, usage


def play_replay(game, control, attempt, key):
    """A replay played again: its engine, game and map (downloaded if missing), the observer as a widget, at the
    highest speed; left out with the reason if it cannot be read, a file is missing, it desyncs or ends early."""
    game.update({"partita_id": f"{now():%Y%m%d-%H%M%S}-replay-{game['gruppo']}-{uuid.uuid4().hex[:6]}",
                 "tentativo": attempt, "giorno": now().strftime("%Y-%m-%d"), "inizio": now().isoformat(timespec="seconds")})
    if game.get("errore"):
        return left_out(game, "replay_illeggibile", game["errore"])
    problem = replay.fetch(game, log)
    if problem:
        return left_out(game, "replay_mancano", problem)
    write_dir = os.path.join(SUITE, "lavoro", game["partita_id"])
    settings = open(os.path.join(CLONE, "tools", "headless_testing", "springsettings.cfg")).read()
    command = replay.prepare(write_dir, game, observer_source("suite_observer_widget.lua"),
                             re.sub(r"(?m)^ShardMemStats.*\n?", "", settings))
    game["engine"] = os.path.basename(os.path.dirname(command[0]))  # its folder, as for the games of the suite
    save_json(os.path.join(write_dir, "manifest.json"), game)
    log(f"avvio {game['partita_id']} replay {os.path.basename(game['replay'])}, {game['mappa']}, "
        f"motore {game['engine']}{f' tentativo {attempt}' if attempt > 1 else ''}")
    process, forced, started, usage = run_engine(command, write_dir, game, control, key,
                                                 replay.data_file(write_dir, "suite_snapshot.csv"))
    replay.collect(write_dir)
    end_rows = whole_lines(os.path.join(write_dir, "suite_fine.csv"))
    reason, frame = (end_rows[1].split(",")[1], int(end_rows[1].split(",")[0])) if len(end_rows) > 1 else (None, 0)
    result = forced or replay.outcome(write_dir, game, process.returncode, reason, frame)
    if result in replay.LEFT_OUT:
        game["motivo"] = {"replay_desync": "desincronizzato (vedi l'infolog)",
                          "replay_corta": f"finito al frame {frame}, la partita vera dura {game['durata_vera_s']} s"
                          }.get(result)
    return finalize(write_dir, game, result, started, usage)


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
    words = open(WATCH_FILE).read().split()
    os.remove(WATCH_FILE)
    mute = "muto" in words
    request = next((word for word in words if word != "muto"), "")
    if request and request not in GROUPS:
        log(f"guarda: gruppo sconosciuto {request}")
        return plan
    log(f"guarda: la prossima partita{' ' + request if request else ''} con la grafica")
    return {"guarda": request, "muto": mute}


def skip(plan, game, replay_reason=None):
    """A line of saltate.json for a game left out after its crashes, or a replay left out (with the reason: it does
    not count as a crash)."""
    lines = load_json(SKIPPED_FILE, [])
    lines.append({"replay": os.path.basename(plan["replay"]), "motivo": replay_reason} if plan["tipo"] == "replay" else {})
    lines[-1].update({
        "ora": now().isoformat(timespec="seconds"), "mappa": plan["mappa"], "gruppo": plan["gruppo"],
        "startscript": plan.get("startscript"), "scheda": plan.get("scheda"), "commit": plan.get("commit"),
        "lati": sorted({t["ally"] for t in plan["squadre"] if t["ai"] == "SGO"}),
        "squadre": [f"{t['team']} {t['ai']} {t['fazione']} ally {t['ally']}" for t in plan["squadre"]],
        "esito": game["esito"], "partita": game["partita_id"], "ultime_righe_infolog": game.get("ultime_righe", []),
    })
    save_json(SKIPPED_FILE, lines)
    if replay_reason:
        log(f"replay saltato {os.path.basename(plan['replay'])}: {replay_reason}")
    else:
        log(f"saltata {plan['gruppo']} {plan['mappa']} dopo {ATTEMPTS} crash: riga in saltate.json")


def done(state, plan):
    """The game of the plan is over (played, or left out): the next one comes after it."""
    if plan.get("scheda"):  # a game of a card, or a replay
        progress = state["schede"][plan["scheda"]]
        progress["fatte"] = sorted(set(progress["fatte"]) | {plan["indice"]})
    else:
        state.pop("libera", None)


def run_suite(args):
    os.makedirs(SUITE, exist_ok=True)
    lock = take_suite_lock()
    if lock is None:
        print("la suite gira già")
        return 1
    for path in (STOP_FILE, STOPPED_FILE):
        if os.path.exists(path):
            os.remove(path)
    left = load_json(RUNNING_FILE, {})
    if isinstance(left, dict) and left.get("motore_pid"):
        try:
            with open(f"/proc/{left['motore_pid']}/comm") as file:
                orphan = file.read().strip() in ("spring", "spring-headless")
        except OSError:
            orphan = False
        if orphan:
            log(f"il motore della partita {left.get('partita')} gira ancora, senza la suite: lo fermo")
            try:
                os.killpg(left["motore_pid"], signal.SIGKILL)
            except ProcessLookupError:
                pass
    for stale in glob.glob(os.path.join(SUITE, "lavoro", "*")):
        log(f"cartella rimasta da una suite interrotta, cancellata: {os.path.basename(stale)}")
        shutil.rmtree(stale, ignore_errors=True)
    control = {"stop_now": False}
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, lambda number, _: control.update(stop_now=signal.Signals(number).name))
    options = {"profilo": args.profilo, "gruppi": args.gruppi.split(",") if args.gruppi else list(GROUPS),
               "giri": args.giri, "specchio": args.specchio, "riferimento": args.riferimento,
               "solo_coda": args.solo_coda, "comandi": not args.senza_comandi}
    pool = json.load(open(os.path.join(SUITE_TOOLS, "pool.json")))
    state = load_json(STATE_FILE, {})
    state["giri_fatti"] = 0
    try:
        fetch_clone()
        sha = resolve(args.branca)
    except (subprocess.CalledProcessError, SuiteError) as error:
        stopped(f"il clone non si aggiorna: {error}")
        return 1
    if state.get("blocco_commit") != sha:
        state.update({"blocco": f"{now():%Y%m%d}-{sha[:8]}", "blocco_commit": sha})
    state["libera_commit"] = sha
    log(f"suite avviata: giri liberi al commit {sha[:10]} di {args.branca}, gruppi {','.join(options['gruppi'])}, "
        f"BARb {args.profilo}{', specchio' if args.specchio else ''}{', riferimento' if args.riferimento else ''}"
        f"{', solo la coda' if args.solo_coda else ''}")
    attempts = state.setdefault("tentativi", {})
    if isinstance(left, dict) and left.get("chiave") in attempts:
        attempts[left["chiave"]] -= 1  # a game cut by the death of the suite is played again as the same attempt
        log(f"la partita {left.get('partita')} è stata tagliata dalla fine della suite: la rigioco")
    try:
        while True:
            save_json(STATE_FILE, state)
            request = stop_request()
            if control["stop_now"]:
                stopped(f"fermata dal segnale {control['stop_now']}", by_hand=True)
                break
            if request == "ora":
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
                plan = next_card_plan(state, pool)
                if plan is None and options["solo_coda"]:
                    stopped("coda finita (--solo-coda)")
                    break
                plan = plan or next_free_plan(state, pool, options)
            if plan is None:
                stopped(f"giri liberi finiti: fatti i {options['giri']} giri chiesti, o tutte le mappe saltate")
                break
            plan["dal_vivo"] = bool(live)
            plan["muto"] = bool(live and live.get("muto"))
            free_disk = shutil.disk_usage(SUITE).free / 2**30
            if free_disk < DISK_GB:
                stopped(f"disco libero {free_disk:.1f} GB, meno di {DISK_GB}: non parte un'altra partita")
                break
            if plan.get("scheda"):
                key = f"scheda:{plan['scheda']}:{plan['indice']}"
            else:
                key = f"libera:{plan['giro']}:{plan['gruppo']}:{plan['mappa']}"
            attempt = attempts.get(key, 0) + 1
            attempts[key] = attempt
            save_json(STATE_FILE, state)
            game = play(plan, control, attempt, key)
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
            if result in replay.LEFT_OUT:
                skip(plan, game, replay_reason=game.get("motivo") or result)
                done(state, plan)
                attempts.pop(key, None)
                continue
            if result in CRASHED or not game["dati"]:
                if attempt < ATTEMPTS:
                    log(f"{game['partita_id']}: {result}{'' if game['dati'] else ', senza dati'}: la rigioco uguale")
                    continue
                skip(plan, game)
                done(state, plan)
                attempts.pop(key, None)
                state["saltate_di_fila"] = state.get("saltate_di_fila", 0) + 1
                if state["saltate_di_fila"] >= SKIPPED_IN_A_ROW:
                    stopped(f"{SKIPPED_IN_A_ROW} partite saltate di fila, l'ultima {plan['gruppo']} {plan['mappa']} "
                            f"({result}): vedi saltate.json")
                    break
                continue
            state["saltate_di_fila"] = 0
            state["rilanci_di_fila"] = 0
            done(state, plan)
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

def tmux(*args):
    return subprocess.run(["tmux", *args], capture_output=True, text=True)


def start_window(name, command):
    """A window of the tmux session of the suite running the command (an old window of that name goes first)."""
    if tmux("has-session", "-t", SESSION).returncode == 0:
        windows = tmux("list-windows", "-t", SESSION, "-F", "#{window_name}").stdout.split()
        if name in windows:
            tmux("kill-window", "-t", f"{SESSION}:{name}")
    if tmux("has-session", "-t", SESSION).returncode == 0:
        tmux("new-window", "-d", "-t", f"{SESSION}:", "-n", name, "-c", SUITE, command)
    else:
        tmux("new-session", "-d", "-s", SESSION, "-n", name, "-c", SUITE, command)


def start_loop(loop_args):
    command = shlex.join([os.path.join(SUITE_TOOLS, "suite"), "corri", *loop_args]) + f" 2>> {shlex.quote(ERRORS_FILE)}"
    start_window("corsa", command)


def check_queue(pool):
    """Every card of the queue read as the loop will read it: the problems, if any."""
    problems = []
    for path in sorted(glob.glob(os.path.join(QUEUE, "*.json"))):
        try:
            _, games = load_card(path, pool)
            print(f"  scheda {card_name(path)}: {len(games)} partite")
        except (OSError, ValueError, KeyError, TypeError) as error:
            problems.append(f"scheda {card_name(path)}: {error}")
    return problems


def loop_args(args):
    out = ["--profilo", args.profilo, "--branca", args.branca]
    if args.gruppi:
        out += ["--gruppi", args.gruppi]
    if args.giri:
        out += ["--giri", str(args.giri)]
    out += [flag for flag, on in (("--specchio", args.specchio), ("--riferimento", args.riferimento),
                                  ("--solo-coda", args.solo_coda), ("--senza-comandi", args.senza_comandi)) if on]
    return out


def go(args):
    if alive():
        print("la suite gira già")
        windows = tmux("list-windows", "-t", SESSION, "-F", "#{window_name}").stdout.split()
        if not args.senza_controllore and "controllore" not in windows:
            start_window("controllore", f"{shlex.quote(os.path.join(SUITE_TOOLS, 'controllore.sh'))} {args.controllo}")
            print("avviato il controllore")
        return 0
    pool = json.load(open(os.path.join(SUITE_TOOLS, "pool.json")))
    print("coda:")
    problems = check_queue(pool)
    if problems:
        print("non parto, la coda ha problemi:\n  " + "\n  ".join(problems))
        return 1
    if not args.solo_coda:
        print(f"poi giri liberi, gruppi {args.gruppi or ','.join(GROUPS)}, BARb {args.profilo}")
    save_json(OPTIONS_FILE, {"corri": loop_args(args), "controllo": args.controllo})
    state = load_json(STATE_FILE, {})
    state["rilanci_di_fila"] = 0
    state["saltate_di_fila"] = 0
    save_json(STATE_FILE, state)
    start_loop(loop_args(args))
    if not args.senza_controllore:
        start_window("controllore", f"{shlex.quote(os.path.join(SUITE_TOOLS, 'controllore.sh'))} {args.controllo}")
    print(f"partita: tmux attach -t {SESSION}; stato: suite stato; log: {os.path.join(SUITE, 'suite.log')}")
    return 0


def loop_state():
    """0: the loop runs; 2: it stopped with a written reason; 1: it died without one."""
    if alive():
        return 0
    return 2 if os.path.exists(STOPPED_FILE) else 1


def check():
    """What the controller reads: the facts since its last check, the alarms in capitals."""
    last = load_json(CHECK_FILE, {}).get("ultimo")
    moment = now()
    print(f"ora {moment:%Y-%m-%d %H:%M}; controllo precedente: {last or 'nessuno'}")
    state = load_json(STATE_FILE, {})
    code = loop_state()
    if code == 0:
        running = load_json(RUNNING_FILE, {})
        beat = running.get("battito")
        age = (moment - datetime.datetime.fromisoformat(beat)).total_seconds() if beat else None
        if running.get("partita"):
            print(f"suite: gira; partita in corso {running['partita']} ({running.get('gruppo')}, {running.get('mappa')}"
                  f"{', scheda ' + running['scheda'] if running.get('scheda') else ''}) da {running.get('secondi')} s, "
                  f"{running.get('ram_mb')} MB")
        else:
            print("suite: gira, fra due partite (o in attesa di memoria, di un motore che finisce, del clone)")
        if age is not None and age > 900:
            print(f"ALLARME: la suite non dà segni da {age / 60:.0f} minuti")
    elif code == 2:
        stop = load_json(STOPPED_FILE, {})
        print(f"suite: FERMA alle {stop.get('ora')}, motivo scritto: {stop.get('motivo')}")
    else:
        print("suite: MORTA SENZA MOTIVO: va rilanciata con `suite rilancia`")
    print(f"rilanci di fila: {state.get('rilanci_di_fila', 0)} (al più {RELAUNCHES})")
    games = [g for g in journal() if not last or g.get("fine", "") > last]
    print(f"partite finite dall'ultimo controllo: {len(games)}")
    for g in games:
        where = f"scheda {g['scheda']}, {g.get('serie')} {g.get('etichetta_commit')}" if g.get("scheda") else "giro libero"
        print(f"  - {g['partita_id']} ({where}; {g.get('gruppo')} {g.get('mappa')}): {g['esito']}"
              f"{'' if g.get('dati') else ', SENZA DATI'}, {g.get('durata_reale_s')} s, {g.get('ram_max_mb')} MB"
              + "".join(f"; {fact.upper() if fact.startswith(('SGO', 'errori', 'finita')) else fact}"
                        for fact in g.get("controlli", [])))
    skipped = [line for line in load_json(SKIPPED_FILE, []) if not last or line.get("ora", "") > last]
    print(f"partite SALTATE dall'ultimo controllo: {len(skipped)}" if skipped else "partite saltate dall'ultimo controllo: 0")
    for line in skipped:
        print(f"  - {line['gruppo']} {line['mappa']} ({line.get('scheda') or 'giro libero'}): {line['esito']}")
    available, total = memory_mb()
    disk = shutil.disk_usage(SUITE).free / 2**30
    memory_text = f"memoria disponibile {available / 1024:.1f} GB su {total / 1024:.1f}"
    if code != 0 and available < FREE_GB * 1024:
        memory_text = "MEMORIA BASSA: " + memory_text
    print(memory_text + f"; disco libero {disk:.0f} GB" + (" (DISCO BASSO)" if disk < 4 * DISK_GB else ""))
    queue = [card_name(path) for path in sorted(glob.glob(os.path.join(QUEUE, "*.json")))]
    print(f"coda: {', '.join(queue) if queue else 'vuota'}")
    save_json(CHECK_FILE, {"ultimo": moment.isoformat(timespec="seconds")})


def watch_suite():
    """`suite sorveglia`, for controllore.sh every five minutes, without Haiku: 0 if nothing happened since its last
    look (the suite runs and gives signs, the games end with data and no alarm, none left out, memory and disk fine),
    1 and the facts if something did; 2 if the suite stopped with a written reason. Its own time, apart from the
    controller's: Haiku, when called, still reads everything since its own last check. A state that lasts (no signs
    from the loop, low memory or disk) is a fact once, when it begins."""
    seen = load_json(WATCH_STATE, {})
    moment = now()
    # the first look starts from the controller's last check, or from now: not the whole history of the suite
    last = seen.get("ultimo") or load_json(CHECK_FILE, {}).get("ultimo") or moment.isoformat(timespec="seconds")
    facts, lasting = [], {}
    code = loop_state()
    if code == 1:
        facts.append("la suite è morta senza motivo")
    elif code == 2:
        facts.append(f"la suite è ferma: {load_json(STOPPED_FILE, {}).get('motivo')}")
    else:
        beat = load_json(RUNNING_FILE, {}).get("battito")
        age = (moment - datetime.datetime.fromisoformat(beat)).total_seconds() if beat else None
        if age is not None and age > QUIET_BEAT_SECONDS:
            lasting["segni"] = f"la suite non dà segni da {age / 60:.0f} minuti"
    for g in journal():
        if last and g.get("fine", "") <= last:
            continue
        if g["esito"] not in PLAYED or not g.get("dati") or g.get("controlli"):
            facts.append(f"{g['partita_id']}: {g['esito']}{'' if g.get('dati') else ', senza dati'}"
                         + "".join(f"; {fact}" for fact in g.get("controlli", [])))
    for line in load_json(SKIPPED_FILE, []):
        if not last or line.get("ora", "") > last:
            facts.append(f"saltata {line.get('gruppo')} {line.get('mappa')}: {line.get('esito')}")
    available, _ = memory_mb()
    disk = shutil.disk_usage(SUITE).free / 2**30
    if code != 0 and available < FREE_GB * 1024:
        lasting["memoria"] = f"memoria bassa: {available / 1024:.1f} GB"
    if disk < 4 * DISK_GB:
        lasting["disco"] = f"disco basso: {disk:.0f} GB"
    facts += [text for key, text in lasting.items() if key not in seen.get("in_corso", [])]
    save_json(WATCH_STATE, {"ultimo": moment.isoformat(timespec="seconds"), "in_corso": sorted(lasting)})
    print("\n".join(facts) if facts else "niente di nuovo")
    return 2 if code == 2 else (1 if facts else 0)


def relaunch():
    code = loop_state()
    if code == 0:
        print("la suite gira: niente da fare")
        return 0
    if code == 2:
        print(f"la suite è ferma con un motivo scritto ({load_json(STOPPED_FILE, {}).get('motivo')}): non la rilancio")
        return 2
    state = load_json(STATE_FILE, {})
    count = state.get("rilanci_di_fila", 0)
    if count >= RELAUNCHES:
        stopped(f"morta senza motivo dopo {count} rilanci di fila: non la rilancio più")
        print(f"NON RILANCIATA: morta senza motivo dopo {count} rilanci di fila; fermata, motivo scritto")
        return 2
    state["rilanci_di_fila"] = count + 1
    save_json(STATE_FILE, state)
    start_loop(load_json(OPTIONS_FILE, {}).get("corri", []))
    log(f"rilanciata dal controllore ({count + 1} di fila)")
    print(f"rilanciata ({count + 1} di fila)")
    return 0


def note(words):
    """Lines in note/<day>.md, each with the time: the words given, or with "-" the lines of stdin (the answer of
    the controller, filed by controllore.sh)."""
    os.makedirs(NOTES, exist_ok=True)
    path = os.path.join(NOTES, f"{now():%Y-%m-%d}.md")
    if not os.path.exists(path):
        with open(path, "w") as file:
            file.write(f"# Note del controllore, {now():%Y-%m-%d}\n\n")
    lines = sys.stdin.read().splitlines() if words == ["-"] else [" ".join(words)]
    lines = [re.sub(r"^\s*([-*•]|\d+\.)\s+", "", line).strip() for line in lines]
    with open(path, "a") as file:
        for line in lines:
            if line:
                file.write(f"- {now():%H:%M} {line}\n")
    print(f"scritto in {path}")


REPLAYS = os.path.join(SUITE, "replay")  # the replays of the cards, copied here by `suite replay`


def queue_replays(paths):
    """`suite replay`: the replays given (files, or every .sdfz in a folder) copied into replay/<card>/ and queued
    as one card of kind replay; what each needs is said, not fetched (the loop fetches it before playing)."""
    files = []
    for path in paths:
        if os.path.isdir(path):
            files += sorted(glob.glob(os.path.join(path, "**", "*.sdfz"), recursive=True))
        elif os.path.exists(path):
            files.append(path)
        else:
            print(f"non c'è: {path}")
    if not files:
        print("nessun replay")
        return 1
    name = f"replay-{now():%Y%m%d-%H%M%S}"
    target = os.path.join(REPLAYS, name)
    os.makedirs(target)
    copies = []
    for path in files:
        copy = os.path.join(target, os.path.basename(path))
        shutil.copy(path, copy)
        copies.append(copy)
        try:
            game = replay.plan(copy)
            has_engine = "sì" if replay.engine_dir(game["engine"]) else "da scaricare"
            print(f"  {os.path.basename(path)}: {game['gruppo']} {game['mappa']}, {game['durata_vera_s'] // 60} min, "
                  f"motore {game['engine']} ({has_engine}), {game['gioco']}")
        except ValueError as error:
            print(f"  {os.path.basename(path)}: {error} (sarà saltato)")
    os.makedirs(QUEUE, exist_ok=True)
    save_json(os.path.join(QUEUE, name + ".json"), {
        "tipo": "replay", "descrizione": f"{len(copies)} replay messi in coda con suite replay", "replay": copies})
    print(f"in coda: {name} ({len(copies)} replay)")
    return 0


def add_loop_options(parser):
    parser.add_argument("--profilo", default=BARB_PROFILE, help="profile of BARb in the free rounds")
    parser.add_argument("--branca", default=BRANCH, help="branch (or commit) of the real repository in the free rounds")
    parser.add_argument("--gruppi", default="", help="groups of a free round, comma separated (default all)")
    parser.add_argument("--giri", type=int, default=0, help="free rounds before stopping (0: until stopped)")
    parser.add_argument("--specchio", action="store_true", help="every free game followed by its mirror")
    parser.add_argument("--riferimento", action="store_true", help="free games of BARb against BARb")
    parser.add_argument("--solo-coda", action="store_true", help="stop when the queue is over, no free rounds")
    parser.add_argument("--senza-comandi", action="store_true",
                        help="no table of the commands in the free rounds (it costs about 5%% of the time of a game)")


def status():
    print("suite: " + ("gira" if alive() else "ferma"))
    stop = load_json(STOPPED_FILE, None)
    if stop and not alive():
        print(f"  fermata il {stop.get('ora')}: {stop.get('motivo')}")
    running = load_json(RUNNING_FILE, {})
    if isinstance(running, dict) and running.get("partita") and alive():
        print(f"  in corso: {running['partita']} {running['mappa']}, {running['secondi']} s, {running['ram_mb']} MB")
    state = load_json(STATE_FILE, {})
    print("coda:")
    for path in sorted(glob.glob(os.path.join(QUEUE, "*.json"))):
        progress = state.get("schede", {}).get(card_name(path), {})
        print(f"  {card_name(path)}: {len(progress.get('fatte', []))} partite fatte")
    if state.get("libera_commit"):
        print(f"giri liberi: commit {state['libera_commit'][:10]}, giro {state.get('giri', 0)}")
    skipped = load_json(SKIPPED_FILE, [])
    print(f"saltate: {len(skipped)}")
    for line in skipped[-5:]:
        print(f"  {line['ora']} {line['gruppo']} {line['mappa']} ({line['esito']})")
    print("ultime partite:")
    if os.path.exists(JOURNAL):
        for line in open(JOURNAL).readlines()[-8:]:
            game = json.loads(line)
            print(f"  {game['partita_id']} {game.get('mappa')}: {game['esito']}{'' if game.get('dati') else ' (senza dati)'}")


def main():
    parser = argparse.ArgumentParser(prog="suite")
    sub = parser.add_subparsers(dest="command", required=True)
    run = sub.add_parser("corri", help="the loop; usually through `suite via`")
    add_loop_options(run)
    start = sub.add_parser("via", help="the loop and its controller in tmux")
    add_loop_options(start)
    start.add_argument("--senza-controllore", action="store_true")
    start.add_argument("--controllo", type=int, default=300, help="seconds between two looks of controllore.sh")
    stop = sub.add_parser("stop")
    stop.add_argument("ora", nargs="?", default="")
    watch = sub.add_parser("guarda")
    watch.add_argument("gruppo", nargs="?", default="")
    watch.add_argument("--muto", action="store_true", help="without sound (snd_volmaster = 0 in the copy of the settings)")
    sub.add_parser("stato")
    sub.add_parser("controllo")
    sub.add_parser("rilancia")
    words = sub.add_parser("nota")
    words.add_argument("testo", nargs="+")
    sub.add_parser("vivo")
    sub.add_parser("sorveglia", help="for controllore.sh: 0 nothing happened, 1 something did, 2 stopped")
    scene = sub.add_parser("scena", help="a scene of the test bench on the clone")
    scene.add_argument("nome")
    scene.add_argument("corse", nargs="?", default="4")
    scene.add_argument("commit", nargs="?", default="HEAD")
    replays = sub.add_parser("replay", help="replays of real games in the queue")
    replays.add_argument("percorsi", nargs="+")
    args = parser.parse_args()
    os.makedirs(SUITE, exist_ok=True)
    if args.command == "corri":
        return run_suite(args)
    if args.command == "via":
        return go(args)
    if args.command == "stop":
        with open(STOP_FILE, "w") as file:
            file.write("ora" if args.ora == "ora" else "fine")
        print("la suite si ferma " + ("ora" if args.ora == "ora" else "alla fine della partita in corso"))
    elif args.command == "guarda":
        with open(WATCH_FILE, "w") as file:
            file.write(args.gruppo + (" muto" if args.muto else ""))
    elif args.command == "stato":
        status()
    elif args.command == "controllo":
        check()
    elif args.command == "rilancia":
        return relaunch()
    elif args.command == "nota":
        note(args.testo)
    elif args.command == "sorveglia":
        return watch_suite()
    elif args.command == "vivo":
        code = loop_state()
        print(("gira", "morta senza motivo", "ferma con un motivo scritto")[code])
        return code
    elif args.command == "replay":
        return queue_replays(args.percorsi)
    elif args.command == "scena":
        script = os.path.join(TOOLS, "run_sgo_scene.sh")
        os.execv(script, [script, args.nome, args.corse, args.commit])
    return 0


if __name__ == "__main__":
    sys.exit(main())
