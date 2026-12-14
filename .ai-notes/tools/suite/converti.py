"""Night suite: turns one finished game into parquet files.

Usage: converti.py <game write dir> <manifest.json> <output dir>
Reads the CSV files written by suite_observer.lua (suite_<table>.csv), the driver's
manifest and the infolog; writes one parquet file per table, each with the game id.
A CSV file is read up to its last whole line (a game stopped halfway cuts the last one).
The table of errors keeps only the lines of KEPT (AI loader, SGO and Shard, outbox, engine crashes), without the
known noise of NOISE; lines that differ only in numbers are one row, with how many times.
The lines "[SGO bb]" of SGO's black box become one table per kind (bb_<kind>.parquet) and the summary of the
framework's timers the table timer.parquet, both read with blackbox.py.
"""
import json
import os
import re
import sys

import pyarrow as pa
import pyarrow.csv as pacsv
import pyarrow.parquet as pq

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import blackbox  # noqa: E402

OBSERVER_TABLES = ("tipi", "squadre_tick", "unita_eventi", "danni_minuto", "snapshot", "comandi")
# the columns added for the replays, last in their tables: where the game comes from (suite or replay), the commands
# table on or not, the file and the real game of a replay; for every team the player of a replay, rank, skill and
# its uncertainty
NEW_GAME_KEYS = ("origine", "comandi", "replay", "partita_vera", "data_vera", "gioco", "durata_vera_s", "costanti")
# the columns of partite, in this order, in every game (null where a game has none: a replay has no commit, a free
# game no card); then any other key of the manifest; then NEW_GAME_KEYS
GAME_KEYS = ("tipo", "gruppo", "mappa", "start_pos_type", "boxes", "limite_min", "scheda", "serie", "ripetizione",
             "etichetta_commit", "ref", "startscript", "giro", "scatola_nera", "modo", "profilo_barb", "indice",
             "commit", "blocco", "dal_vivo", "partita_id", "tentativo", "giorno", "costanti_hash", "engine", "inizio",
             "esito", "durata_reale_s", "cpu_s", "ram_max_mb", "fine")
TEAM_KEYS = ("team", "ally", "ai", "fazione", "profilo")
NEW_TEAM_KEYS = ("giocatore", "grado", "abilita", "incertezza")
INFOLOG_LINE = re.compile(r"^\[t=[^\]]*\]\[f=\s*(-?\d+)\]\s*(.*)$")
# The lines kept in the table of errors, by source: everything else in the infolog is left out.
KEPT = (
    ("loader", re.compile(r"\[AI Loader\] (error|.* times, frames )")),  # errors of the AI loader, its summary at the end
    ("outbox", re.compile(r"Shard outbox team \d+ Warning")),
    ("lua_ai", re.compile(r'\[string "luarules/gadgets/(ai/|ai_shard_loader)')),  # Lua errors in the code of the AIs
    ("avviso_ai", re.compile(r", Warning: ")),  # Warn of a module or behaviour of SGO or Shard (AIBase:Warn)
    ("sgo", re.compile(r"\[SGO order\] refused|\[SGO [a-z]+\].*\b([Ee]rror|failed)\b")),
    ("shard", re.compile(r"Shard.*([Ee]rror|Warning)")),
    ("barb", re.compile(r"Skirmish ?AI.*([Cc]rash|[Ee]rror|died)")),
    ("motore", re.compile(r"Spring has crashed|Segmentation fault|SIGSEGV|SIGABRT|terminate called|Lua panic"
                          r"|\[Watchdog\]|[Hh]ang detect|[Ss]ync ?[Ee]rror|[Dd]esync")),
)
# Known noise, left out even when a line above would keep it: graphics in a headless engine, data warnings of the game.
NOISE = re.compile("|".join(re.escape(text) for text in (
    "AdvSky", "ceg_test_projectile", "groundFX texture atlas", "PBR enabler", "gui_pip", "shader error",
    "Shadows are disabled", "LoadSoundFile", "GetFeatureDef", "WeaponDefs: Unknown tag", "AS::ScanArchive",
    "ArchiveData", "IsPathOnSpinningDisk", "setfenv: cannot change this environment",
)))
NUMBERS = re.compile(r"\d+")


def complete_lines(path):
    """The text of a file up to its last whole line: a game stopped halfway leaves the last line cut."""
    if not os.path.exists(path):
        return b""
    with open(path, "rb") as file:
        data = file.read()
    return data[: data.rfind(b"\n") + 1]


def read_csv(path):
    data = complete_lines(path)
    if not data:
        return None
    return pacsv.read_csv(pa.BufferReader(data))


def with_game(table, game_id):
    return table.add_column(0, "partita_id", pa.array([game_id] * table.num_rows, pa.string()))


def error_source(text):
    """The source of a line worth keeping, None for the others."""
    if NOISE.search(text):
        return None
    for source, pattern in KEPT:
        if pattern.search(text):
            return source
    return None


def read_errors(infolog):
    groups = {}
    if not os.path.exists(infolog):
        return groups
    with open(infolog, encoding="utf-8", errors="replace") as file:
        for line in file:
            match = INFOLOG_LINE.match(line.rstrip("\n"))
            if not match:
                continue
            frame, text = int(match.group(1)), match.group(2).strip()
            source = error_source(text)
            if not source:
                continue
            key = NUMBERS.sub("#", text)
            if key in groups:
                groups[key]["volte"] += 1
            else:
                groups[key] = {"primo_frame": frame, "fonte": source, "testo": text, "volte": 1}
    return groups


def typed(value):
    for kind in (int, float):
        try:
            return kind(value)
        except ValueError:
            pass
    return value


def table_of(rows):
    """A table from dicts of strings: a column whose values are all numbers is numeric, the others text."""
    columns = {}
    for row in rows:
        for key in row:
            columns.setdefault(key, None)
    data = {}
    for key in columns:
        values = [row.get(key) for row in rows]
        numbers = [typed(v) if isinstance(v, str) else v for v in values]
        if all(v is None or isinstance(v, (int, float)) for v in numbers):
            data[key] = numbers if all(v is None or isinstance(v, int) for v in numbers) else [
                None if v is None else float(v) for v in numbers]
        else:
            data[key] = [None if v is None else str(v) for v in values]
    return pa.table(data)


def write_blackbox(infolog, game_id, out_dir):
    """The lines of SGO's black box, one table per kind (bb_<kind>.parquet), and the summary of the framework's
    timers (timer.parquet), read with blackbox.py."""
    if not os.path.exists(infolog):
        return
    game = blackbox.Game(infolog)
    kinds = {}
    for team, by_kind in game.lines.items():
        for kind, rows in by_kind.items():
            kinds.setdefault(kind, []).extend({"partita_id": game_id, "frame": f, "team": team, **d} for f, d in rows)
    for team, rows in game.team_lines.items():
        kinds.setdefault("team", []).extend({"partita_id": game_id, "frame": f, "team": team, **d} for f, d in rows)
    for kind, rows in kinds.items():
        rows.sort(key=lambda row: (row["frame"], row["team"]))
        pq.write_table(table_of(rows), os.path.join(out_dir, f"bb_{kind}.parquet"))
    if game.timers:
        pq.write_table(table_of([{"partita_id": game_id, **d} for d in game.timers]),
                       os.path.join(out_dir, "timer.parquet"))


def main(game_dir, manifest_path, out_dir):
    manifest = json.load(open(manifest_path))
    game_id = manifest["partita_id"]
    os.makedirs(out_dir, exist_ok=True)

    tables = {}
    for name in OBSERVER_TABLES:
        table = read_csv(os.path.join(game_dir, f"suite_{name}.csv"))
        if table is not None:
            tables[name] = table
            pq.write_table(with_game(table, game_id), os.path.join(out_dir, f"{name}.parquet"))

    end = read_csv(os.path.join(game_dir, "suite_fine.csv"))
    end_frame = end.column("frame")[0].as_py() if end is not None and end.num_rows else None
    game = {key: manifest.get(key) for key in GAME_KEYS}
    game.update({key: value for key, value in manifest.items() if key not in NEW_GAME_KEYS and key != "squadre"})
    game["frame_fine"] = end_frame
    for key in NEW_GAME_KEYS:  # after the columns that were there before them
        game[key] = manifest.get(key)
    if game["costanti"] is not None:  # as text: the constants of the card applied to this game
        game["costanti"] = json.dumps(game["costanti"], sort_keys=True)
    pq.write_table(pa.Table.from_pylist([game]), os.path.join(out_dir, "partite.parquet"))

    observed = {}
    teams_seen = read_csv(os.path.join(game_dir, "suite_squadre_oss.csv"))
    if teams_seen is not None:
        for row in teams_seen.to_pylist():
            observed[row["team"]] = row
    teams = []
    for team in manifest["squadre"]:
        seen = observed.get(team["team"], {})
        teams.append({
            "partita_id": game_id, **{key: team.get(key) for key in TEAM_KEYS},
            "partenza_x": seen.get("partenza_x"), "partenza_z": seen.get("partenza_z"),
            "ai_engine": seen.get("ai_engine"), "frame_eliminata": seen.get("frame_eliminata"),
            "vinto": seen.get("vinto"),
        })
        for key in NEW_TEAM_KEYS:
            teams[-1][key] = team.get(key)
    pq.write_table(pa.Table.from_pylist(teams), os.path.join(out_dir, "squadre.parquet"))

    errors = [{"partita_id": game_id, **row} for row in read_errors(os.path.join(game_dir, "infolog.txt")).values()]
    if errors:
        pq.write_table(pa.Table.from_pylist(errors), os.path.join(out_dir, "errori.parquet"))
    write_blackbox(os.path.join(game_dir, "infolog.txt"), game_id, out_dir)
    write_summary(tables, manifest, end_frame, errors, out_dir)
    return end_frame


def write_summary(tables, manifest, end_frame, errors, out_dir):
    """riassunto.json, for the suite and its controller: the last frame, the snapshot rows, for every team the units
    finished by kind (edifici: economy, factories and defences; esercito; costruttori), the errors by source."""
    kinds = {"eco": "edifici", "fabbrica": "edifici", "difesa": "edifici", "esercito": "esercito",
             "costruttore": "costruttori"}
    category = {}
    if "tipi" in tables:
        category = dict(zip(tables["tipi"].column("def_id").to_pylist(), tables["tipi"].column("categoria").to_pylist()))
    teams = {str(t["team"]): {"ai": t["ai"], "edifici": 0, "esercito": 0, "costruttori": 0} for t in manifest["squadre"]}
    if "unita_eventi" in tables:
        events = tables["unita_eventi"]
        for event, def_id, team in zip(events.column("evento").to_pylist(), events.column("def_id").to_pylist(),
                                       events.column("team").to_pylist()):
            kind = kinds.get(category.get(def_id))
            if event == "finita" and kind and str(team) in teams:
                teams[str(team)][kind] += 1
    by_source = {}
    for row in errors:
        by_source[row["fonte"]] = by_source.get(row["fonte"], 0) + row["volte"]
    summary = {"frame_fine": end_frame, "snapshot": tables["snapshot"].num_rows if "snapshot" in tables else 0,
               "squadre": teams, "errori": by_source}
    with open(os.path.join(out_dir, "riassunto.json"), "w") as file:
        json.dump(summary, file, indent=1)


if __name__ == "__main__":
    print(main(*sys.argv[1:4]))
