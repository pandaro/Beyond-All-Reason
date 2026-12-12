"""The header of a BAR replay (.sdfz): engine, game, map, game id, date, length, players and AIs from the script.

Usage: replay_header.py <file.sdfz>   prints the header as JSON
The file is gzip; it starts with the demo header of the engine (version 5) and the startscript in clear.
"""
import gzip
import json
import re
import struct
import sys

MAGIC = b"spring demofile\0"
# after the magic: version, headerSize, versionString[256], gameID[16], unixTime, scriptSize, demoStreamSize,
# gameTime, wallclockTime, numPlayers, playerStatSize, playerStatElemSize, numTeams, teamStatSize,
# teamStatElemSize, teamStatPeriod, winningAllyTeamsSize
FIXED = struct.Struct("<ii256s16sQiiiiiiiiiiii")


def sections(script):
    """The sections of a startscript, by their path in lower case ('game', 'game/player0', ...): key -> value."""
    found, path = {}, []
    for raw in script.splitlines():
        line = raw.strip()
        header = re.fullmatch(r"\[([^\]]+)\]", line)
        if header:
            pending = header.group(1).lower()
            continue
        if line == "{":
            path.append(pending)
            found.setdefault("/".join(path), {})
        elif line == "}":
            path.pop()
        elif "=" in line and path:
            key, value = line.split("=", 1)
            found["/".join(path)][key.strip().lower()] = value.rstrip(";").strip()
    return found


def read(path):
    with gzip.open(path, "rb") as file:
        head = file.read(16 + FIXED.size)
        if head[:16] != MAGIC:
            raise ValueError(f"{path}: non è un replay (magic {head[:16]!r})")
        (version, header_size, engine, game_id, unix_time, script_size, stream_size, game_time, wall_time,
         *_rest) = FIXED.unpack(head[16:])
        file.read(header_size - len(head))
        script = file.read(script_size).decode("utf-8", errors="replace").rstrip("\0")
    parts = sections(script)
    game = parts.get("game", {})
    teams, players, ais = {}, [], []
    for key, values in parts.items():
        found = re.fullmatch(r"game/(team|player|ai)(\d+)", key)
        if not found:
            continue
        kind, number = found.group(1), int(found.group(2))
        if kind == "team":
            teams[number] = {"team": number, "ally": int(values.get("allyteam", 0)), "lato": values.get("side", "")}
        elif kind == "player":
            players.append({"player": number, **values})
        else:
            ais.append({"ai": number, **values})
    return {
        "versione_demo": version, "engine": engine.split(b"\0")[0].decode(), "partita_vera": game_id.hex(),
        "data": unix_time, "secondi": game_time, "gioco": game.get("gametype", ""), "mappa": game.get("mapname", ""),
        "squadre": [teams[n] for n in sorted(teams)], "giocatori": players, "ai": ais, "script": script,
    }


if __name__ == "__main__":
    header = read(sys.argv[1])
    header.pop("script")
    print(json.dumps(header, indent=1, ensure_ascii=False))
