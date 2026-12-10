#!/usr/bin/env python3
"""La scatola nera di SGO: una pagina per partita dalle righe "[SGO bb]" di un infolog.

Uso: .ai-notes/tools/blackbox.py <infolog> [<infolog> ...]

Le righe le scrive SGO con DebugGM.BLACKBOX = true (luarules/gadgets/ai/SGO/debug_gm.lua):
"[SGO bb] <frame> <team> <tipo> chiave=valore ...", tipi hit, lost, kill, intruder, response, tower, mission,
military, team. L'esito viene dalla riga "[SHARD-GAME] GAME OVER" di engine_game_gadget.lua, se c'è; senza, la
partita è "aperta" e conta quanti team sono vivi per parte (dead= delle righe team).

Per ogni team SGO: minuto della prima torre; mex, energia e costruttori persi entro il minuto 10 (e dove: base,
zona nostra, fuori); intrusi entro il minuto 10 e quanti con risposta; mediana dei secondi di risposta; reddito di
metallo al minuto 10 e 20 (metallo/s nel minuto prima) contro la media dei nemici; metallo ucciso/perso ai minuti
10, 20, 30; viaggi per missione e come sono finiti; feriti ritirati/tornati (ultima riga military). Ultima riga:
la partita intera.
"""

import re
import statistics
import sys
from collections import Counter, defaultdict

FRAMES_PER_MINUTE = 1800
BB = re.compile(r"\[SGO bb\] (\d+) (-?\d+) (\w+) ?(.*)$")
OVER = re.compile(r"\[SHARD-GAME\] GAME OVER frame (\d+) minute ([\d.]+) winning ally teams: ?(.*)$")
LOST_CLASSES = ("mex", "energy", "builder")
WHERES = ("base", "zone", "out")


def fields(text):
    out = {}
    for token in text.split():
        if "=" in token:
            key, value = token.split("=", 1)
            out[key] = value
    return out


def num(value, default=0):
    try:
        return float(value)
    except (TypeError, ValueError):
        return default


class Game:
    def __init__(self, path):
        self.path = path
        self.lines = defaultdict(lambda: defaultdict(list))  # team -> kind -> [(frame, fields)]
        self.team_lines = defaultdict(list)  # team -> [(frame, fields)], every team
        self.last_frame = 0
        self.over = None  # (frame, [winning ally teams])
        with open(path, errors="replace") as handle:
            for line in handle:
                match = BB.search(line)
                if match:
                    frame, team, kind = int(match.group(1)), int(match.group(2)), match.group(3)
                    data = fields(match.group(4))
                    self.last_frame = max(self.last_frame, frame)
                    if kind == "team":
                        self.team_lines[team].append((frame, data))
                    else:
                        self.lines[team][kind].append((frame, data))
                    continue
                match = OVER.search(line)
                if match:
                    winners = [int(t) for t in match.group(3).split()]
                    self.over = (int(match.group(1)), winners)
        self.ally = {t: int(rows[-1][1].get("ally", -1)) for t, rows in self.team_lines.items()}
        self.ai = {t: rows[-1][1].get("ai", "?") for t, rows in self.team_lines.items()}
        self.sgo = sorted(t for t in set(self.lines) | set(self.team_lines) if self.ai.get(t) == "SGO" or t in self.lines)

    # the team lines: the totals of the engine at about every minute

    def team_at(self, team, minute):
        """the fields of the line team of that minute (the first one at or after minute * 1800), None if none"""
        for frame, data in self.team_lines.get(team, []):
            if frame >= minute * FRAMES_PER_MINUTE:
                return data if frame < (minute + 1) * FRAMES_PER_MINUTE else None
        return None

    def income(self, team, minute):
        """metal/s produced in the minute before, None if the lines are not there"""
        now, before = self.team_at(team, minute), self.team_at(team, minute - 1)
        if not now or not before:
            return None
        return (num(now["metal_produced"]) - num(before["metal_produced"])) / 60

    def enemies(self, team):
        ally = self.ally.get(team)
        return [t for t in self.team_lines if self.ally.get(t) != ally]

    def enemy_income(self, team, minute):
        values = [v for v in (self.income(t, minute) for t in self.enemies(team)) if v is not None]
        return sum(values) / len(values) if values else None

    # the lines of a team of SGO

    def rows(self, team, kind, until=None):
        rows = self.lines[team][kind]
        return [r for r in rows if until is None or r[0] <= until * FRAMES_PER_MINUTE]

    def first_tower(self, team):
        rows = self.rows(team, "tower")
        return rows[0][0] / FRAMES_PER_MINUTE if rows else None

    def lost_by(self, team, minute):
        """class -> Counter of where"""
        out = {c: Counter() for c in LOST_CLASSES}
        for _, data in self.rows(team, "lost", minute):
            if data.get("class") in out:
                out[data["class"]][data.get("where", "?")] += 1
        return out

    def intruders(self, team, minute):
        """intruders by minute, how many of them had a response, the seconds of every response of the team"""
        seen = {d["unit"]: f for f, d in self.rows(team, "intruder", minute)}
        answered = {d["unit"]: num(d.get("frames")) / 30 for _, d in self.rows(team, "response")}
        early = [u for u in seen if u in answered]
        return len(seen), len(early), list(answered.values())

    def metal(self, team, kind, minute):
        return sum(num(d.get("metal")) for _, d in self.rows(team, kind, minute))

    def missions(self, team):
        """mission -> [trips, arrived, Counter of ends]"""
        out = defaultdict(lambda: [0, 0, Counter()])
        for _, data in self.rows(team, "mission"):
            entry = out[data.get("mission", "?")]
            entry[0] += 1
            entry[1] += data.get("arrived") == "yes"
            entry[2][data.get("end", "?")] += 1
        return out

    def counts(self, team):
        rows = self.rows(team, "military")
        return {k: int(num(v)) for k, v in rows[-1][1].items() if v.lstrip("-").isdigit()} if rows else {}

    def outcome(self, team):
        ally = self.ally.get(team)
        if self.over:
            frame, winners = self.over
            if ally in winners:
                return "vinta al minuto %.1f" % (frame / FRAMES_PER_MINUTE)
            return "persa al minuto %.1f" % (frame / FRAMES_PER_MINUTE)
        return "aperta"

    def alive(self, teams):
        alive = 0
        for t in teams:
            rows = self.team_lines.get(t)
            alive += bool(rows) and rows[-1][1].get("dead") == "0"
        return alive


def fmt(value, pattern="%.1f", none="-"):
    return none if value is None else pattern % value


def lost_text(lost):
    parts = []
    for c in LOST_CLASSES:
        total = sum(lost[c].values())
        where = "/".join(str(lost[c][w]) for w in WHERES)
        parts.append("%d (%s)" % (total, where))
    return " · ".join(parts)


def page(game):
    out = []
    minutes = game.last_frame / FRAMES_PER_MINUTE
    out.append("## %s: %.1f minuti, team SGO %s" % (game.path, minutes, " ".join(map(str, game.sgo))))
    out.append("")
    out.append(
        "| team | 1ª torre (min) | persi ≤10: mex · energia · costr. (base/zona/fuori) | intrusi ≤10 (risposta)"
        " | risposta mediana s | reddito 10 (nemici) | reddito 20 (nemici) | ucciso/perso 10 | 20 | 30 | viaggi"
        " | feriti/riparati/non rip. |"
    )
    out.append("|---|---|---|---|---|---|---|---|---|---|---|---|")
    totals = defaultdict(float)
    towers, responses, incomes = [], [], defaultdict(list)
    lost_all = {c: Counter() for c in LOST_CLASSES}
    for team in game.sgo:
        tower = game.first_tower(team)
        lost = game.lost_by(team, 10)
        seen, answered, seconds = game.intruders(team, 10)
        median = statistics.median(seconds) if seconds else None
        km = []
        for m in (10, 20, 30):
            killed, died = game.metal(team, "kill", m), game.metal(team, "lost", m)
            km.append("%d/%d" % (killed, died))
            totals["killed%d" % m] += killed
            totals["lost%d" % m] += died
        trips = sum(e[0] for e in game.missions(team).values())
        c = game.counts(team)
        inc = {}
        for m in (10, 20):
            inc[m] = (game.income(team, m), game.enemy_income(team, m))
            if inc[m][0] is not None:
                incomes["sgo%d" % m].append(inc[m][0])
            if inc[m][1] is not None:
                incomes["enemy%d" % m].append(inc[m][1])
        out.append(
            "| %d | %s | %s | %d (%d) | %s | %s (%s) | %s (%s) | %s | %s | %s | %d | %d/%d/%d |"
            % (
                team,
                fmt(tower),
                lost_text(lost),
                seen,
                answered,
                fmt(median, "%.0f"),
                fmt(inc[10][0]),
                fmt(inc[10][1]),
                fmt(inc[20][0]),
                fmt(inc[20][1]),
                km[0],
                km[1],
                km[2],
                trips,
                c.get("wounded", 0),
                c.get("repaired", 0),
                c.get("unrepaired", 0),
            )
        )
        if tower is not None:
            towers.append(tower)
        responses += seconds
        totals["seen"] += seen
        totals["answered"] += answered
        for cl in LOST_CLASSES:
            lost_all[cl].update(lost[cl])
    out.append("")

    # the missions, all the teams of SGO
    missions = defaultdict(lambda: [0, 0, Counter()])
    for team in game.sgo:
        for name, (trips, arrived, ends) in game.missions(team).items():
            missions[name][0] += trips
            missions[name][1] += arrived
            missions[name][2].update(ends)
    if missions:
        out.append("| missione | viaggi | arrivati | come finiti |")
        out.append("|---|---|---|---|")
        for name in sorted(missions, key=lambda n: -missions[n][0]):
            trips, arrived, ends = missions[name]
            ends_text = ", ".join("%s %d" % (k, v) for k, v in ends.most_common())
            out.append("| %s | %d | %d | %s |" % (name, trips, arrived, ends_text))
        out.append("")

    # the counts of MilitaryTM, last line military of every team, summed
    keys = ("wounded", "repaired", "unrepaired", "split", "attached", "aa_attack", "chases")
    summed = Counter()
    for team in game.sgo:
        summed.update({k: v for k, v in game.counts(team).items() if k in keys})
    out.append("Contatori MilitaryTM (somma): " + ", ".join("%s %d" % (k, summed[k]) for k in keys))
    out.append("")

    # the whole game
    sgo_ally = game.ally.get(game.sgo[0]) if game.sgo else None
    enemies = [t for t in game.team_lines if game.ally.get(t) != sgo_ally]
    if game.over:
        frame, winners = game.over
        result = "%s al minuto %.1f" % ("vinta" if sgo_ally in winners else "persa", frame / FRAMES_PER_MINUTE)
    else:
        result = "aperta al minuto %.1f, vivi SGO %d/%d, nemici %d/%d" % (
            minutes,
            game.alive(game.sgo),
            len(game.sgo),
            game.alive(enemies),
            len(enemies),
        )

    def avg(values):
        return sum(values) / len(values) if values else None

    out.append(
        "**Partita**: 1ª torre media %s min (%d/%d team); persi ≤10 %s; intrusi ≤10 %d, con risposta %d (%s%%);"
        " risposta mediana %s s; reddito SGO 10 %s (nemici %s), 20 %s (nemici %s); ucciso/perso 10 %d/%d, 20 %d/%d,"
        " 30 %d/%d; esito %s"
        % (
            fmt(avg(towers)),
            len(towers),
            len(game.sgo),
            lost_text(lost_all),
            totals["seen"],
            totals["answered"],
            fmt(100 * totals["answered"] / totals["seen"] if totals["seen"] else None, "%.0f"),
            fmt(statistics.median(responses) if responses else None, "%.0f"),
            fmt(avg(incomes["sgo10"])),
            fmt(avg(incomes["enemy10"])),
            fmt(avg(incomes["sgo20"])),
            fmt(avg(incomes["enemy20"])),
            totals["killed10"],
            totals["lost10"],
            totals["killed20"],
            totals["lost20"],
            totals["killed30"],
            totals["lost30"],
            result,
        )
    )
    return "\n".join(out)


def main(paths):
    if not paths:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    for n, path in enumerate(paths):
        if n:
            print()
        print(page(Game(path)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
