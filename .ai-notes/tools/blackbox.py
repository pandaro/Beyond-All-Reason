#!/usr/bin/env python3
"""La scatola nera di SGO: una pagina per partita dalle righe "[SGO bb]" di un infolog.

Uso: .ai-notes/tools/blackbox.py <infolog> [<infolog> ...]

Le righe le scrive SGO con DebugGM.BLACKBOX = true (luarules/gadgets/ai/SGO/debug_gm.lua):
"[SGO bb] <frame> <team> <tipo> chiave=valore ..."; qui si leggono i tipi hit, lost, kill, aakill, intruder, response,
tower, military, fallen, leak (hunt nei log vecchi), know, scout, air, radar, bdead, team. L'esito viene dalla riga "[SHARD-GAME] GAME OVER"
di engine_game_gadget.lua, se c'è; senza, la partita è "aperta" e conta quanti team sono vivi per parte (dead= delle
righe team).

Per ogni team SGO: minuto della prima torre; mex, energia e costruttori persi entro il minuto 10 (e dove: base,
zona nostra, fuori); intrusi entro il minuto 10 e quanti con risposta; mediana dei secondi di risposta; reddito di
metallo al minuto 10 e 20 (metallo/s nel minuto prima) contro la media dei nemici; metallo ucciso/perso ai minuti
10, 20, 30 (il perso senza gli edifici che nessun nemico ha ucciso: riciclati da noi, estrattori sostituiti); feriti,
riparati e non riparati (ultima riga military). Poi i gruppi nemici entrati nella nostra terra, a quanti è andato
qualcuno e come sono finiti (righe leak; nei log vecchi hunt, le cacce iniziate), i mex nemici uccisi
e il metallo dell'esercito morto per posto, e quanto in uno scontro (righe fallen). Ultima riga: la partita intera.
Gli scout e i radar (righe know, scout, fallen; T79): per minuto area vista, comandanti e lab visti, scout vivi, voluti e
prodotti, perdita, radar e copertura; scout morti e il loro metallo, viaggi a una cella e aggressioni con i loro esiti.
T81: l'aria per partita (righe air, lost, kill, aakill, radar).
Con --perso come primo argomento (SGO 4, A1): dove va il metallo perso, di tutte le partite: per classe ai minuti 10 e 20
(mediana e intervallo), l'esercito per dove è morto, i costruttori (dove, quando, con quale lavoro, uccisi da cosa;
righe lost e bdead).
"""

import re
import statistics
import sys
from collections import Counter, defaultdict

FRAMES_PER_MINUTE = 1800
BB = re.compile(r"\[SGO bb\] (\d+) (-?\d+) (\w+) ?(.*)$")
OVER = re.compile(r"\[SHARD-GAME\] GAME OVER frame (\d+) minute ([\d.]+) winning ally teams: ?(.*)$")
# the summary of the framework's timers at the end of a game, one line per module or behaviour
TIMER = re.compile(r"\[Shard timer summary\] (name=.*)$")
LOST_CLASSES = ("mex", "energy", "builder")
WHERES = ("base", "zone", "out")

# T81: the planes and the antiair by name (from the engine, partita da 0 minuti)
FIGHTERS = set("armfig corveng legfig armsfig corsfig armhawk corvamp legvenator legionnaire".split())
BOMBERS = set("armthund corshad armsb corsb legkam legspbomber armpnix corhurc armliche legphoenix legnap".split())
GUNSHIPS = set("armkam corcut armsaber legmos armbrawl corape armblade corcrwh legfort".split())
LEAK_KINDS = ("leak", "hunt")  # the kind of the lines, and the one of the old logs
AIR_SCOUTS = set("armpeep corfink armsehak corhunt legspradarsonarplane armawac corawac legwhisper".split())
PLANES = FIGHTERS | BOMBERS | GUNSHIPS | AIR_SCOUTS
ANTIAIR = set(
    "armjeth corcrash legaabot armah corah legah armaak coraak armyork corsent legvflak armrl corrl legrl cormadsam"
    " armferret legrhapsis armcir corerad leglupara armflak corflak legflak armmercury corscreamer leglraa".split()
)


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


def recycled(data):
    """a line lost of a building that no enemy killed: reclaimed by us, or an extractor replaced. By the field hit
    (frames since the last hit; order 95), else, in the older logs, one that nobody ever hit"""
    if data.get("class") in ("army", "builder"):
        return False
    if "hit" in data:
        return not 0 <= num(data["hit"], -1) <= 30
    return data.get("by") == "?"


def in_army(data):
    """a line fallen of a unit of the army: not a scout, one sent to the repair, one that goes with the army, or none"""
    return data.get("place") not in ("scout", "wounded", "support", "none")


class Game:
    def __init__(self, path):
        self.path = path
        self.lines = defaultdict(lambda: defaultdict(list))  # team -> kind -> [(frame, fields)]
        self.team_lines = defaultdict(list)  # team -> [(frame, fields)], every team
        self.last_frame = 0
        self.over = None  # (frame, [winning ally teams])
        self.timers = []  # the fields of every line of the timers' summary, name= first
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
                    continue
                match = TIMER.search(line)
                if match:
                    self.timers.append(fields(match.group(1)))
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
            if data.get("class") in out and not recycled(data):
                out[data["class"]][data.get("where", "?")] += 1
        return out

    def intruders(self, team, minute):
        """intruders by minute, how many of them had a response, the seconds of every response of the team"""
        seen = {d["unit"]: f for f, d in self.rows(team, "intruder", minute)}
        answered = {d["unit"]: num(d.get("frames")) / 30 for _, d in self.rows(team, "response")}
        early = [u for u in seen if u in answered]
        return len(seen), len(early), list(answered.values())

    def metal(self, team, kind, minute):
        rows = self.rows(team, kind, minute)
        return sum(num(d.get("metal")) for _, d in rows if kind != "lost" or not recycled(d))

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


def leak_counts(rows):
    """of the rows leak (hunt in the old logs) of a team: the leaks, and the ones that at least one unit went to. An old
    log has no event=go nor none: there a hunt started only with units, so every start counts. Not a go from=scout: it
    goes to see the group, and answers nothing"""
    started = sum(d.get("event") == "start" for d in rows)
    told = any(d.get("event") in ("go", "none") for d in rows)
    gone = {d.get("key") for d in rows if d.get("event") == "go" and d.get("from") != "scout"}
    return started, len(gone) if told else started


def leak_steps(*games):
    """T77: the leaks, how many had at least one unit sent, and how the ended ones ended"""
    started, answered, ended = 0, 0, Counter()
    for game in games:
        for team in game.sgo:
            rows = [d for kind in LEAK_KINDS for _, d in game.rows(team, kind)]
            starts, gone = leak_counts(rows)
            started, answered = started + starts, answered + gone
            ended.update(d.get("how", "?") for d in rows if d.get("event") == "end")
    how = ", ".join("%s %d" % kv for kv in ended.most_common()) or "-"
    text = "Gruppi nemici entrati: %d, con almeno un'unità andata %d, senza nessuno %d; finiti: %d (%s)"
    return [text % (started, answered, started - answered, sum(ended.values()), how), ""]


def army_steps(*games):
    """the enemy mex killed; the army metal dead, by place, and how much of it in a fight of the line"""
    out = []
    mex = sum(d.get("class") == "mex" for game in games for team in game.sgo for _, d in game.rows(team, "kill"))
    out.append("Mex nemici uccisi: %d" % mex)
    fallen = fallen_of(*games)
    metal = sum(num(d.get("metal")) for d in fallen)
    if metal:
        by = defaultdict(float)
        for d in fallen:
            by[d.get("place", "?")] += num(d.get("metal"))
        out.append(
            "Metallo dell'esercito morto: %d (%s), di cui in uno scontro %d"
            % (
                metal,
                ", ".join("%s %d (%.0f%%)" % (k, v, 100 * v / metal) for k, v in sorted(by.items(), key=lambda kv: -kv[1])),
                sum(num(d.get("metal")) for d in fallen if d.get("engaged") == "1"),
            )
        )
    out.append("")
    return out


def know_at(game, team, minute):
    """the fields of the last line know of the team at or before that minute, None if none"""
    last = None
    for frame, data in game.rows(team, "know"):
        if frame > minute * FRAMES_PER_MINUTE:
            break
        last = data
    return last


def scout_steps(*games):
    """T79: the scouts and the radars. Per minute (mean of the teams of SGO, lines know): the part of the area reached
    from the base seen, commanders and labs of the enemies sighted (sight), scouts alive and wanted, radars and the part
    of the map they cover. Scouts produced by the minute (alive plus dead), scouts dead (fallen place=scout) and their
    metal against the army metal dead, the trips to a cell and how they ended, the aggressions and
    how they ended"""
    out = []
    teams = [(game, team) for game in games for team in game.sgo]
    if not any(game.rows(team, "know") for game, team in teams):
        return out
    last = max(game.last_frame for game in games) / FRAMES_PER_MINUTE
    out.append(
        "| min | area vista | comandanti+lab visti | scout vivi (voluti) | prodotti | perdita | radar | copertura radar |"
    )
    out.append("|---|---|---|---|---|---|---|---|")
    for m in range(1, int(last) + 1):
        rows, produced = [], []
        for game, team in teams:
            data = know_at(game, team, m)
            if data:
                rows.append(data)
                dead = sum(1 for _, d in game.rows(team, "fallen", m) if d.get("place") == "scout")
                produced.append(num(data.get("scouts")) + dead)
        if not rows:
            continue

        def mean(key):
            return sum(num(d.get(key)) for d in rows) / len(rows)

        out.append(
            "| %d | %.2f | %.2f | %.1f (%.1f) | %.1f | %.2f | %.1f | %.3f |"
            % (
                m,
                mean("area"),
                mean("sight"),
                mean("scouts"),
                mean("want"),
                sum(produced) / len(produced),
                mean("loss"),
                mean("radars"),
                mean("radar_cover"),
            )
        )
    out.append("")
    fallen = [d for game, team in teams for _, d in game.rows(team, "fallen")]
    scouts = [d for d in fallen if d.get("place") == "scout"]
    metal = sum(num(d.get("metal")) for d in fallen)
    scout_metal = sum(num(d.get("metal")) for d in scouts)
    trips = [d for game, team in teams for _, d in game.rows(team, "scout")]
    cells = [d for d in trips if d.get("kind") == "cell"]
    aggress = [d for d in trips if d.get("kind") == "aggress"]
    out.append(
        "Scout morti %d, metallo %d (%s del metallo dell'esercito morto, %d)"
        % (len(scouts), scout_metal, fmt(100 * scout_metal / metal if metal else None, "%.0f%%"), metal)
    )
    out.append(
        "Viaggi a una cella %d: %s"
        % (len(cells), ", ".join("%s %d" % kv for kv in Counter(d.get("how", "?") for d in cells).most_common()))
    )
    out.append(
        "Aggressioni %d: %s"
        % (len(aggress), ", ".join("%s %d" % kv for kv in Counter(d.get("how", "?") for d in aggress).most_common()))
    )
    out.append("")
    return out


def air_page(game):
    """T81: the air of the teams of SGO (summed): the most planes by kind at a minute (lines air), our planes dead by
    kind and who killed them (lines lost), the most metal of planes of the enemy in sight and of its antiair, the planes
    of the enemy killed and the ones by our antiair (lines kill, aakill), the economy killed by our bombers, the least
    AirGo, our antiair (mobile metal, towers) and the radar planes"""
    teams = game.sgo
    if not any(game.rows(t, "air") for t in teams):
        return []

    def most(key):
        return sum(max((num(d.get(key)) for _, d in game.rows(t, "air")), default=0) for t in teams)

    def top(key):
        return max((num(d.get(key)) for t in teams for _, d in game.rows(t, "air")), default=0)

    lost = [d for t in teams for _, d in game.rows(t, "lost") if d.get("def") in PLANES]

    def kind_of(name):
        return (
            "caccia" if name in FIGHTERS else "bombardieri" if name in BOMBERS else "gunship" if name in GUNSHIPS
            else "scout" if name in AIR_SCOUTS else "altro"
        )

    def cause(name):
        name = (name or "?").split(":")[0]
        return "antiaerea" if name in ANTIAIR else "caccia" if name in FIGHTERS else "?" if name == "?" else "altro"

    kills = [d for t in teams for _, d in game.rows(t, "kill")]
    planes_killed = [d for d in kills if d.get("def") in PLANES]
    aakills = [d for t in teams for _, d in game.rows(t, "aakill")]
    eco = [d for d in kills if d.get("killer") in BOMBERS and d.get("class") in ("mex", "energy")]
    # the builders write lines radar too, of a radar ordered (who=, kind=): only a radar plane that moves has back=
    radars = [d for t in teams for _, d in game.rows(t, "radar") if "back" in d]
    go = min((num(d.get("go"), 1) for t in teams for _, d in game.rows(t, "air")), default=1)

    def by(rows, key, f=lambda v: v):
        return ", ".join("%s %d" % kv for kv in Counter(f(d.get(key)) for d in rows).most_common()) or "-"

    def metal(rows):
        return sum(num(d.get("metal")) for d in rows)

    return [
        "**Aria** (T81): aerei al massimo caccia %d, bombardieri %d, gunship %d, scout aerei %d, aerei radar %d;"
        % (most("fighters"), most("bombers"), most("gunships"), most("air_scouts"), most("radar_planes")),
        "nostri aerei morti %d (%d metallo): %s; uccisi da %s;" % (len(lost), metal(lost), by(lost, "def", kind_of), by(lost, "attacker", cause)),
        "aria nemica in vista al massimo %d metallo, antiaerea nemica al massimo %d; AirGo minimo %.2f;"
        % (top("enemy_air"), top("enemy_aa"), go),
        "aerei nemici uccisi %d (%d metallo), dalla nostra antiaerea %d (%d metallo; fissa %d, mobile %d);"
        % (
            len(planes_killed), metal(planes_killed), len(aakills), metal(aakills),
            sum(d.get("static") == "yes" for d in aakills), sum(d.get("static") == "no" for d in aakills),
        ),
        "antiaerea nostra al massimo mobile %d metallo, torri %d;" % (most("aa_mobile"), most("aa_towers")),
        "eco uccisa dai bombardieri %d (%d metallo); spostamenti degli aerei radar %d." % (len(eco), metal(eco), len(radars)),
        "",
    ]


def fallen_of(*games):
    return [data for game in games for team in game.sgo for _, data in game.rows(team, "fallen")]


def page(game):
    out = []
    minutes = game.last_frame / FRAMES_PER_MINUTE
    out.append("## %s: %.1f minuti, team SGO %s" % (game.path, minutes, " ".join(map(str, game.sgo))))
    out.append("")
    out.append(
        "| team | 1ª torre (min) | persi ≤10: mex · energia · costr. (base/zona/fuori) | intrusi ≤10 (risposta)"
        " | risposta mediana s | reddito 10 (nemici) | reddito 20 (nemici) | ucciso/perso 10 | 20 | 30"
        " | feriti/riparati/non rip. |"
    )
    out.append("|---|---|---|---|---|---|---|---|---|---|---|")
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
        c = game.counts(team)
        inc = {}
        for m in (10, 20):
            inc[m] = (game.income(team, m), game.enemy_income(team, m))
            if inc[m][0] is not None:
                incomes["sgo%d" % m].append(inc[m][0])
            if inc[m][1] is not None:
                incomes["enemy%d" % m].append(inc[m][1])
        out.append(
            "| %d | %s | %s | %d (%d) | %s | %s (%s) | %s (%s) | %s | %s | %s | %d/%d/%d |"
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

    out += leak_steps(game)
    out += army_steps(game)
    out += scout_steps(game)

    # the counts of MilitaryTM, last line military of every team, summed
    keys = ("wounded", "repaired", "unrepaired", "wounded_dead")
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


# SGO 4, A1: where the metal lost goes. Classes of a building or unit of ours by its name (the lines lost of every
# game, old ones too: the field cat is newer), and of the unit that hit it last (the field by is newer)
NO_LINE = "senza riga bdead"  # the bots that raise the wrecks are of the class builder too, and write no bdead
PERSO_CLASSES = ("costruttori", "esercito", "edifici economici", "torrette", "laboratori", "comandante", "altro")
COMMANDER = re.compile(r"^(arm|cor|leg)(de)?com(lvl\d+)?$")
LAB = re.compile(r"^(arm|cor|leg)(lab|alab|vp|avp|ap|aap|sy|asy|hp|fhp|ahp|shltx|gant|gantuw|plat|amsub|apt3|jugg|veh|bot)$")
ECO_OTHER = re.compile(r"^(arm|cor|leg)(makr|mmkr|fmkr|uwmmm|eeconv|econv|adveconv|mstor|uwadvms|uwms|moho)$")


def perso_class(data):
    """the class of A1 of a line lost"""
    name, cls = data.get("def", "?"), data.get("class", "other")
    if COMMANDER.match(name):
        return "comandante"
    if cls == "builder":
        return "costruttori"
    if cls == "army":
        return "esercito"
    if cls in ("mex", "energy") or ECO_OTHER.match(name):
        return "edifici economici"
    if cls == "tower":
        return "torrette"
    if LAB.match(name):
        return "laboratori"
    return "altro"


def attacker_kind(data, towers):
    """unit, tower, air or ?: the field by, else from the name of the attacker"""
    if "by" in data:
        return data["by"]
    name = data.get("attacker", "?")
    if name == "?":
        return "?"
    if name in PLANES:
        return "air"
    return "tower" if name in towers else "unit"


def spread(values):
    """median (min–max) of a list, for the tables"""
    values = [v for v in values if v is not None]
    if not values:
        return "–"
    return "%s (%s–%s)" % tuple(fmt(v, "%.0f") for v in (statistics.median(values), min(values), max(values)))


def lost_by_class(game, minute):
    """class -> metal lost by the teams of SGO of the game by that minute; None if the game ended before"""
    if game.last_frame < minute * FRAMES_PER_MINUTE:
        return None
    out = Counter()
    for team in game.sgo:
        for _, data in game.rows(team, "lost", minute):
            if not recycled(data):
                out[perso_class(data)] += num(data.get("metal"))
    return out


def army_split(game, minute):
    """the army of ours dead (lines fallen) by that minute: in a fight of the line or out of it, by place"""
    out = Counter()
    for team in game.sgo:
        for _, data in game.rows(team, "fallen", minute):
            where = "in scontro: " if data.get("engaged") == "1" else "fuori: "
            out[where + data.get("place", "?")] += num(data.get("metal"))
    return out


def perso(games):
    """SGO 4, A1: the metal lost by class at minutes 10 and 20 (median and range of the games), the army split by where
    it died; the builders, where and how they die"""
    towers = {d.get("def") for g in games for t in g.sgo for _, d in g.rows(t, "lost") if d.get("class") == "tower"}
    towers |= {"armllt", "corllt", "leglht", "armhlt", "corhlt", "corhllt", "armrl", "corrl", "legrl", "armbeamer",
               "armclaw", "cormaw", "armguard", "corpun", "armpb", "corvipe", "armamb", "cortoast", "armcir",
               "corerad", "armferret", "cormadsam", "armflak", "corflak", "armanni", "cordoom"}
    out = ["# Dove va il metallo perso (%d partite)" % len(games), ""]
    for minute in (10, 20):
        tables = [lost_by_class(g, minute) for g in games]
        tables = [t for t in tables if t is not None]
        out.append("## Perso per classe al minuto %d (%d partite; somma delle squadre SGO di una partita)" % (minute, len(tables)))
        out.append("")
        out.append("| classe | mediana (min–max) | quota della mediana del totale |")
        out.append("|---|---|---|")
        totals = [sum(t.values()) for t in tables]
        middle = statistics.median(totals) if totals else 0
        for cls in PERSO_CLASSES:
            values = [t[cls] for t in tables]
            share = 100 * statistics.median(values) / middle if values and middle else 0
            out.append("| %s | %s | %.0f%% |" % (cls, spread(values), share))
        out.append("| **totale** | %s | |" % spread(totals))
        out.append("")
        splits = [army_split(g, minute) for g in games if g.last_frame >= minute * FRAMES_PER_MINUTE]
        keys = sorted({k for t in splits for k in t}, key=lambda k: -statistics.median([t[k] for t in splits]))
        out.append("Esercito morto (righe fallen) al minuto %d, per dove:" % minute)
        out.append("")
        out.append("| dove | mediana (min–max) |")
        out.append("|---|---|")
        for key in keys:
            out.append("| %s | %s |" % (key, spread([t[key] for t in splits])))
        out.append("| **totale fallen** | %s |" % spread([sum(t.values()) for t in splits]))
        out.append("")
    # the builders
    rows, deads = [], {}
    for g in games:
        for team in g.sgo:
            for frame, data in g.rows(team, "bdead"):
                deads[(id(g), team, data.get("unit"), frame)] = data
            for frame, data in g.rows(team, "lost"):
                if perso_class(data) == "costruttori":
                    rows.append((g, team, frame, data))
    metal = sum(num(d.get("metal")) for _, _, _, d in rows)
    out.append("## I costruttori persi (%d, metallo %d; esclusi i comandanti)" % (len(rows), metal))
    out.append("")

    def table(title, key, limit=None):
        groups = defaultdict(lambda: [0, 0])
        for g, team, frame, data in rows:
            k = key(g, team, frame, data)
            if k is None:
                continue
            groups[k][0] += 1
            groups[k][1] += num(data.get("metal"))
        if not groups:
            return
        out.append("| %s | costruttori | metallo | quota del metallo |" % title)
        out.append("|---|---|---|---|")
        for k, (count, m) in sorted(groups.items(), key=lambda kv: -kv[1][1])[:limit]:
            out.append("| %s | %d | %d | %.0f%% |" % (k, count, m, 100 * m / metal if metal else 0))
        out.append("")

    def bdead(g, team, frame, data):
        return deads.get((id(g), team, data.get("unit"), frame))

    def minute_band(g, team, frame, data):
        m = frame / FRAMES_PER_MINUTE
        return "%02d–%02d" % (5 * int(m // 5), 5 * int(m // 5) + 5)

    def part_band(g, team, frame, data):
        d = bdead(g, team, frame, data)
        if not d:
            return NO_LINE
        part = num(d.get("part"), -1)
        if part < 0:
            return "?"
        for high in (0.05, 0.1, 0.2, 0.3):
            if part < high:
                return "< %g" % high
        return "≥ 0.3"

    def job(g, team, frame, data):
        d = bdead(g, team, frame, data)
        if not d:
            return NO_LINE
        return "in fuga" if d.get("fled") == "yes" else "%s/%s" % (d.get("job"), d.get("need"))

    table("dove per WhereFor (base, zona nostra, fuori)", lambda g, t, f, d: d.get("where", "?"))
    table("territorio per ControlAM (campo terr)", lambda g, t, f, d: d.get("terr"))
    table("minuto", minute_band)
    table("distanza dalla base, parti della diagonale (riga bdead)", part_band)
    table("lavoro/bisogno (riga bdead)", job)
    table("ucciso da", lambda g, t, f, d: attacker_kind(d, towers))
    table("ucciso da (nome, i primi 12)", lambda g, t, f, d: d.get("attacker", "?"), 12)
    return out


def main(paths):
    if not paths:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    if paths[0] == "--perso":  # SGO 4, A1: where the metal lost goes
        print("\n".join(perso([Game(path) for path in paths[1:]])))
        return 0
    games = [Game(path) for path in paths]
    for n, game in enumerate(games):
        if n:
            print()
        print(page(game))
        air = air_page(game)
        if air:
            print()
            print("\n".join(air))
    if len(games) > 1:
        print()
        print("\n".join(["## Tutte le partite", ""] + army_steps(*games) + scout_steps(*games)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
