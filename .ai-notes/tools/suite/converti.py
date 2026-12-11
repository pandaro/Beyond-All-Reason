"""Night suite: turns one finished game into parquet files.

Usage: converti.py <game write dir> <manifest.json> <output dir>
Reads the CSV files written by suite_observer.lua (suite_<table>.csv), the driver's
manifest and the infolog; writes one parquet file per table, each with the game id.
A CSV file is read up to its last whole line (a game stopped halfway cuts the last one).
"""
import json
import os
import re
import sys

import pyarrow as pa
import pyarrow.csv as pacsv
import pyarrow.parquet as pq

OBSERVER_TABLES = ("tipi", "squadre_tick", "unita_eventi", "danni_minuto", "snapshot")
INFOLOG_LINE = re.compile(r"^\[t=[^\]]*\]\[f=\s*(-?\d+)\]\s*(.*)$")
ERROR_WORD = re.compile(r"error", re.IGNORECASE)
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
    if "[AI Loader]" in text or "SGO" in text or "Shard" in text or "shard" in text:
        return "sgo"
    if "BARb" in text or "Circuit" in text:
        return "barb"
    if "[string" in text or ".lua" in text:
        return "lua"
    return "engine"


def read_errors(infolog):
    groups = {}
    if not os.path.exists(infolog):
        return groups
    with open(infolog, encoding="utf-8", errors="replace") as file:
        for line in file:
            match = INFOLOG_LINE.match(line.rstrip("\n"))
            if not match or not ERROR_WORD.search(match.group(2)):
                continue
            frame, text = int(match.group(1)), match.group(2).strip()
            key = NUMBERS.sub("#", text)
            if key in groups:
                groups[key]["volte"] += 1
            else:
                groups[key] = {"primo_frame": frame, "fonte": error_source(text), "testo": text, "volte": 1}
    return groups


def main(game_dir, manifest_path, out_dir):
    manifest = json.load(open(manifest_path))
    game_id = manifest["partita_id"]
    os.makedirs(out_dir, exist_ok=True)

    for name in OBSERVER_TABLES:
        table = read_csv(os.path.join(game_dir, f"suite_{name}.csv"))
        if table is not None:
            pq.write_table(with_game(table, game_id), os.path.join(out_dir, f"{name}.parquet"))

    end = read_csv(os.path.join(game_dir, "suite_fine.csv"))
    end_frame = end.column("frame")[0].as_py() if end is not None and end.num_rows else None
    game = dict(manifest)
    game.pop("squadre", None)
    game["frame_fine"] = end_frame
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
            "partita_id": game_id, **team,
            "partenza_x": seen.get("partenza_x"), "partenza_z": seen.get("partenza_z"),
            "ai_engine": seen.get("ai_engine"), "frame_eliminata": seen.get("frame_eliminata"),
            "vinto": seen.get("vinto"),
        })
    pq.write_table(pa.Table.from_pylist(teams), os.path.join(out_dir, "squadre.parquet"))

    errors = [{"partita_id": game_id, **row} for row in read_errors(os.path.join(game_dir, "infolog.txt")).values()]
    if errors:
        pq.write_table(pa.Table.from_pylist(errors), os.path.join(out_dir, "errori.parquet"))
    return end_frame


if __name__ == "__main__":
    print(main(*sys.argv[1:4]))
