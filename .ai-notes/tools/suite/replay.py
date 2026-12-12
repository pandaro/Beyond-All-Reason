"""The replays of real games in the suite: what suite.py needs to play one again with the observer as a widget.

- plan(path): the game of a replay, from its header (replay_header.py): map, group, teams (the AI or "umano", the
  player's name, rank, skill), the real game (id, date, length, game and engine versions);
- fetch(plan, log): the engine, the game and the map of the replay, downloaded if missing (the engine from the
  releases of RecoilEngine into ~/.spring/engine, game and map with pr-downloader into ~/.spring); None, or why not;
- prepare(write_dir, plan, widget): the write dir of the engine: the replay, the observer widget in LuaUI/Widgets,
  the folders of ~/.spring (no games: the game of a replay comes from packages);
- collect(write_dir): the CSV files of the widget (LuaUI/Config) moved where the converter reads them;
- outcome(write_dir, plan, returncode): replay_finita, or why it is left out (desync, too short), or a crash.
"""
import collections
import datetime
import glob
import os
import re
import shutil
import subprocess
import tempfile
import urllib.request

import replay_header

HOME = os.path.expanduser("~")
SPRING = os.path.join(HOME, ".spring")
ENGINES = (os.path.join(SPRING, "engine"), os.path.join(HOME, ".var", "app", "info.beyondallreason.bar", "data", "engine"))
ENGINE_URL = "https://github.com/beyond-all-reason/RecoilEngine/releases/download/{0}/recoil_{0}_amd64-linux.7z"
# the settings of pr-downloader of the launcher of BAR
DOWNLOADER_ENV = {"PRD_HTTP_SEARCH_URL": "https://files-cdn.beyondallreason.dev/find",
                  "PRD_RAPID_USE_STREAMER": "false",
                  "PRD_RAPID_REPO_MASTER": "https://repos-cdn.beyondallreason.dev/repos.gz"}
DOWNLOAD_SECONDS = 900
FRAMES_PER_SECOND = 30
END_MARGIN_S = 20  # a replay that stops more than this before its length, with no end of the game, is too short
WIDGET = "LuaUI/Widgets/suite_observer_replay.lua"
DATA = os.path.join("LuaUI", "Config")  # where the widget writes (a user widget may write only there)
# the outcomes of a replay left out without counting as a crash
LEFT_OUT = ("replay_mancano", "replay_desync", "replay_corta", "replay_illeggibile")
DESYNC = re.compile(r"[Ss]ync ?[Ee]rror|[Dd]esync")


def group_of(teams):
    sizes = collections.Counter(t["ally"] for t in teams)
    if len(sizes) == 2 and len(set(sizes.values())) == 1:
        size = next(iter(sizes.values()))
        return f"{size}v{size}"
    if all(count == 1 for count in sizes.values()):
        return f"ffa{len(sizes)}"
    return "v".join(str(sizes[ally]) for ally in sorted(sizes))


def number(text):
    """23.95 from "[23.95]", "~23", "(23)"; None if there is none."""
    found = re.search(r"-?\d+(\.\d+)?", text or "")
    return float(found.group(0)) if found else None


def plan(path):
    """The game of a replay; ValueError if its header cannot be read."""
    try:
        header = replay_header.read(path)
    except (OSError, EOFError, ValueError) as error:
        raise ValueError(f"replay illeggibile: {error}") from error
    teams = []
    for team in header["squadre"]:
        players = [p for p in header["giocatori"] if p.get("team") == str(team["team"]) and p.get("spectator") != "1"]
        ais = [a for a in header["ai"] if a.get("team") == str(team["team"])]
        ranks = [int(p["rank"]) for p in players if (p.get("rank") or "").isdigit()]
        skills = [number(p.get("skill")) for p in players if number(p.get("skill")) is not None]
        doubts = [number(p.get("skilluncertainty")) for p in players if number(p.get("skilluncertainty")) is not None]
        teams.append({
            "team": team["team"], "ally": team["ally"], "ai": (ais[0].get("shortname") or "ai") if ais else "umano",
            "fazione": team["lato"], "profilo": "",
            "giocatore": "; ".join(p.get("name", "") for p in players) or None,
            "grado": max(ranks) if ranks else None, "abilita": max(skills) if skills else None,
            "incertezza": min(doubts) if doubts else None,
        })
    if not teams:
        raise ValueError("replay senza squadre")
    seconds = header["secondi"]
    return {
        "tipo": "replay", "origine": "replay", "replay": os.path.abspath(path), "mappa": header["mappa"],
        "gruppo": group_of(teams), "squadre": teams, "boxes": None, "limite_min": max(1, -(-seconds // 60)),
        "partita_vera": header["partita_vera"], "gioco": header["gioco"], "engine": header["engine"],
        "data_vera": datetime.datetime.fromtimestamp(header["data"], datetime.timezone.utc).isoformat(
            timespec="seconds") if header["data"] else None,
        "durata_vera_s": seconds, "comandi": True, "scatola_nera": False, "modo": "replay",
    }


def engine_dir(version):
    """The folder of the engine of that version, or None."""
    for root in ENGINES:
        for folder in sorted(glob.glob(os.path.join(root, f"*{version}*", ""))):
            if os.path.exists(os.path.join(folder, "spring-headless")):
                return folder
    return None


def downloader():
    for folder in sorted(glob.glob(os.path.join(SPRING, "engine", "*", "")), reverse=True):
        if os.path.exists(os.path.join(folder, "pr-downloader")):
            return os.path.join(folder, "pr-downloader")
    return None


def fetch_engine(version, log):
    if not re.fullmatch(r"[0-9A-Za-z._-]+", version):
        return f"versione del motore strana: {version!r}"
    target = os.path.join(SPRING, "engine", f"recoil_{version}_amd64-linux.7z")
    log(f"scarico il motore {version}")
    with tempfile.TemporaryDirectory(dir=os.path.join(SPRING, "engine")) as temporary:
        archive = os.path.join(temporary, "engine.7z")
        try:
            with urllib.request.urlopen(ENGINE_URL.format(version), timeout=60) as answer, open(archive, "wb") as file:
                shutil.copyfileobj(answer, file)
        except OSError as error:
            return f"motore {version} non scaricato: {error}"
        unpacked = os.path.join(temporary, "motore")
        done = subprocess.run(["7z", "x", "-y", f"-o{unpacked}", archive], capture_output=True, text=True)
        if done.returncode != 0 or not os.path.exists(os.path.join(unpacked, "spring-headless")):
            return f"motore {version} non estratto: {done.stderr.strip()[-200:]}"
        os.rename(unpacked, target)
    return None


def run_downloader(kind, name, log):
    tool = downloader()
    if tool is None:
        return "pr-downloader non trovato"
    log(f"pr-downloader {kind} {name}")
    try:
        done = subprocess.run([tool, "--filesystem-writepath", SPRING, f"--download-{kind}", name],
                              env=os.environ | DOWNLOADER_ENV, capture_output=True, text=True,
                              timeout=DOWNLOAD_SECONDS)
    except subprocess.TimeoutExpired:
        return f"{kind} {name}: pr-downloader oltre {DOWNLOAD_SECONDS} s"
    if done.returncode != 0:
        lines = [line for line in (done.stdout + done.stderr).splitlines() if "rror" in line]
        return f"{kind} {name} non scaricato: {(lines or ['uscita ' + str(done.returncode)])[-1][-200:]}"
    return None


def fetch(game, log):
    """The engine, the game and the map of the replay; None, or why one of them is missing."""
    if engine_dir(game["engine"]) is None:
        problem = fetch_engine(game["engine"], log)
        if problem:
            return problem
    return run_downloader("game", game["gioco"], log) or run_downloader("map", game["mappa"], log)


def prepare(write_dir, game, widget, settings):
    """The write dir of the engine: the folders of ~/.spring but games, the replay, the widget, the settings."""
    os.makedirs(write_dir)
    for link in ("maps", "packages", "pool", "rapid", "engine"):
        if os.path.exists(os.path.join(SPRING, link)):
            os.symlink(os.path.join(SPRING, link), os.path.join(write_dir, link))
    shutil.copy(game["replay"], os.path.join(write_dir, "replay.sdfz"))
    os.makedirs(os.path.join(write_dir, os.path.dirname(WIDGET)))
    os.makedirs(os.path.join(write_dir, DATA))
    with open(os.path.join(write_dir, WIDGET), "w") as file:
        file.write(widget)
    with open(os.path.join(write_dir, "springsettings.cfg"), "w") as file:
        file.write(settings)
    return [os.path.join(engine_dir(game["engine"]), "spring-headless"), "--isolation", "--write-dir", write_dir,
            "replay.sdfz"]


def data_file(write_dir, name):
    """Where the widget writes a table while the replay plays."""
    return os.path.join(write_dir, DATA, name)


def collect(write_dir):
    """The CSV files of the widget, moved next to the infolog, where the converter reads them."""
    for path in glob.glob(os.path.join(write_dir, DATA, "suite_*.csv")):
        shutil.move(path, os.path.join(write_dir, os.path.basename(path)))


def outcome(write_dir, game, returncode, end_reason, end_frame):
    """replay_finita: the end of the game seen, or played up to its length; replay_desync, replay_corta; crash."""
    infolog = os.path.join(write_dir, "infolog.txt")
    if os.path.exists(infolog):
        with open(infolog, errors="replace") as file:
            if any(DESYNC.search(line) for line in file):
                return "replay_desync"
    if end_reason == "gameover":
        return "replay_finita"
    length = game.get("durata_vera_s") or 0
    if end_reason and (not length or end_frame >= (length - END_MARGIN_S) * FRAMES_PER_SECOND):
        return "replay_finita"
    if end_reason:
        return "replay_corta"
    return "crash"
