#!/usr/bin/env python3
"""La scatola nera di SGO: una pagina per partita dalle righe "[SGO bb]" di un infolog.

Uso: .ai-notes/tools/blackbox.py <infolog> [<infolog> ...]

Le righe le scrive SGO con DebugGM.BLACKBOX = true (luarules/gadgets/ai/SGO/debug_gm.lua):
"[SGO bb] <frame> <team> <tipo> chiave=valore ...", tipi hit, lost, kill, intruder, response, tower, mission,
military, engage, wounded_dead, fallen, anchor, interpose, hunt, raid, team. L'esito viene dalla riga "[SHARD-GAME] GAME OVER" di engine_game_gadget.lua, se c'è; senza, la
partita è "aperta" e conta quanti team sono vivi per parte (dead= delle righe team).

Per ogni team SGO: minuto della prima torre; mex, energia e costruttori persi entro il minuto 10 (e dove: base,
zona nostra, fuori); intrusi entro il minuto 10 e quanti con risposta; mediana dei secondi di risposta; reddito di
metallo al minuto 10 e 20 (metallo/s nel minuto prima) contro la media dei nemici; metallo ucciso/perso ai minuti
10, 20, 30; viaggi per missione, unità per viaggio (mediana) e come sono finiti; feriti ritirati/tornati/morti per
strada (ultima riga military). Stima contro esito: gli ingaggi (righe engage) per fascia della stima d'ingresso, e
come sono finiti (vinti: bersaglio sparito o quiete; ritirata; squadra morta; altro), con il metallo ucciso/perso
vicino; quelli sotto 0,8 e quelli con un attaccante non visto (unseen). Strade che evitano e attese per missione
(avoided, waited delle righe mission). Ultima riga: la partita intera. In fondo, per tutte le partite, la diagnosi
di T77: gli ingaggi sotto 0,8 per missione, stato della squadra, unità, distanza dalla base e chi ha iniziato, e le
unità dell'esercito morte (righe fallen) per stato, unità, missione, ingaggio e distanza. Per ogni partita le ancore
nuove per tipo, le interposizioni e le cacce con i loro esiti (righe anchor, interpose, hunt); i raid per modo di
movimento, da soli o con un ordine, e le scorte (righe raid, T78), i mex nemici uccisi e il metallo morto fuori ingaggio.
Gli scout e i radar (righe know, scout, fallen; T79): per minuto area vista, comandanti e lab visti, scout vivi, voluti e
prodotti, radar e copertura; scout morti e il loro metallo, viaggi a una cella e aggressioni con i loro esiti.
T81: l'aria per partita (righe air, lost, kill, aakill, bomb, airpatrol, sweep, radar).
Con --perso come primo argomento (SGO 4, A1): dove va il metallo perso, di tutte le partite: per classe ai minuti 10 e 20
(mediana e intervallo), l'esercito per dove è morto, i costruttori (dove, quando, con quale lavoro, uccisi da cosa;
righe lost e bdead) e gli ingaggi che partono sotto 0,5.
Con --stima come primo argomento (SGO 3, compito 6): solo la stima d'ingresso contro ucciso/perso per fascia, di
tutte le partite insieme, e perché la stima cade durante l'ingaggio (campi turrets, blobs, lturrets, lblobs, lunits,
lours, lenemy, moved, lframes, lage delle righe engage). Con --curva <data> <infolog>...: la curva misurata come
dato Lua (stima mediana di ogni fascia e ucciso/perso), con la data e il numero di ingaggi.
T80: come finiscono i raid (danno e via, scappati in tempo o con perdite, persi), i tipi di raider, e i morti in
ritirata per tempo dalla ritirata e destinazione (righe fallen con back e since); la perdita di scout nelle righe know.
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
# the bands of the estimate at the start of an engagement (99: nothing armed against it)
BANDS = ((0, 0.8), (0.8, 1.2), (1.2, 2), (2, 5), (5, 99), (99, None))

# T81: the planes and the antiair by name (from the engine, partita da 0 minuti)
FIGHTERS = set("armfig corveng legfig armsfig corsfig armhawk corvamp legvenator legionnaire".split())
BOMBERS = set("armthund corshad armsb corsb legkam legspbomber armpnix corhurc armliche legphoenix legnap".split())
GUNSHIPS = set("armkam corcut armsaber legmos armbrawl corape armblade corcrwh legfort".split())
AIR_SCOUTS = set("armpeep corfink armsehak corhunt legspradarsonarplane armawac corawac legwhisper".split())
PLANES = FIGHTERS | BOMBERS | GUNSHIPS | AIR_SCOUTS
ANTIAIR = set(
    "armjeth corcrash legaabot armah corah legah armaak coraak armyork corsent legvflak armrl corrl legrl cormadsam"
    " armferret legrhapsis armcir corerad leglupara armflak corflak legflak armmercury corscreamer leglraa".split()
)
WON = ("over", "quiet")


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
        """mission -> [trips, arrived, Counter of ends, [units of every trip], roads that avoid, waits, [units of the
        trips that did not end joined to another squad]]"""
        out = defaultdict(lambda: [0, 0, Counter(), [], 0, 0, []])
        for _, data in self.rows(team, "mission"):
            entry = out[data.get("mission", "?")]
            entry[0] += 1
            entry[1] += data.get("arrived") == "yes"
            entry[2][data.get("end", "?")] += 1
            entry[3].append(int(num(data.get("units"))))
            entry[4] += int(num(data.get("avoided")))
            entry[5] += int(num(data.get("waited")))
            if data.get("end") != "joined":
                entry[6].append(int(num(data.get("units"))))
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


def engagements(*games):
    """the engage lines of the teams of SGO of the games"""
    return [data for game in games for team in game.sgo for _, data in game.rows(team, "engage")]


def band_of(estimate):
    for low, high in BANDS:
        if high is None or estimate < high:
            return (low, high)
    return BANDS[-1]


def estimate_table(rows):
    """stima contro esito: per band of the estimate at the start, how the engagements ended and the metal near"""
    if not rows:
        return []
    table = {band: [Counter(), 0, 0] for band in BANDS}
    for data in rows:
        entry = table[band_of(num(data.get("estimate")))]
        how = data.get("how", "?")
        entry[0]["won" if how in WON else how if how in ("retreat", "dead") else "other"] += 1
        entry[1] += num(data.get("killed"))
        entry[2] += num(data.get("lost"))
    out = ["Stima contro esito (%d ingaggi)" % len(rows), ""]
    out.append("| stima | ingaggi | vinti | ritirata | morti | altro | ucciso/perso |")
    out.append("|---|---|---|---|---|---|---|")
    for band in BANDS:
        ends, killed, lost = table[band]
        total = sum(ends.values())
        if not total:
            continue
        name = "≥ %g" % band[0] if band[1] is None else "%g–%g" % band
        out.append(
            "| %s | %d | %d | %d | %d | %d | %d/%d |"
            % (name, total, ends["won"], ends["retreat"], ends["dead"], ends["other"], killed, lost)
        )
    out.append("")
    out += engage_summary(rows)
    return out


def engage_summary(rows):
    """the engagements that start under 0.8, and the ones with an attacker not seen (T76)"""
    low = [d for d in rows if num(d.get("estimate")) < 0.8]
    unseen = [d for d in rows if d.get("unseen") == "1"]

    def text(part):
        won = sum(d.get("how") in WON for d in part)
        killed = sum(num(d.get("killed")) for d in part)
        lost = sum(num(d.get("lost")) for d in part)
        return "%d, vinti %d, ucciso/perso %d/%d" % (len(part), won, killed, lost)

    return [
        "Ingaggi sotto 0,8: %s (%.0f%% degli ingaggi); con attaccante non visto (unseen): %s"
        % (text(low), 100 * len(low) / len(rows), text(unseen)),
        "",
    ]


# SGO 3, task 6: the estimate at the start against the outcome, in finer bands, and why it falls in the engagement
CALIBRATION_BANDS = ((0, 0.5), (0.5, 0.8), (0.8, 1.2), (1.2, 2), (2, 3), (3, 5), (5, 10), (10, 99), (99, None))
FALL = 0.25  # an engagement falls: its lowest estimate under this share of the one at the start


def band_name(band):
    return "≥ %g" % band[0] if band[1] is None else "%g–%g" % band


def exchange(data, clean):
    """killed and lost of an engagement: with clean the count of SGO 4 (A2: mobile and armed units only, a death
    shared among the engaged squads of the team near it: ekill, elost), else the old one (killed, lost: all the metal
    dead within ENGAGE_RADIUS, of every squad near it)"""
    if clean:
        return num(data.get("ekill")), num(data.get("elost"))
    return num(data.get("killed")), num(data.get("lost"))


def clean_count(rows):
    """True if every engagement has the clean count (SGO 4, A2), and the words that say which count is used"""
    have = sum("ekill" in d for d in rows)
    if rows and have == len(rows):
        return True, "conto pulito (ekill/elost: nemici e nostri mobili e armati, diviso fra le squadre ingaggiate vicine)"
    return False, "conto vecchio (killed/lost: tutto il metallo morto entro ENGAGE_RADIUS)%s" % (
        "; %d ingaggi su %d hanno il conto pulito: per usarlo, solo partite con i campi nuovi" % (have, len(rows)) if have else "")


def calibration_bands(rows, clean=False):
    """band -> (engagements, metal killed, metal lost) for the bands of the estimate at the start"""
    table = {band: [0, 0, 0] for band in CALIBRATION_BANDS}
    for data in rows:
        estimate = num(data.get("estimate"))
        band = next(b for b in CALIBRATION_BANDS if b[1] is None or estimate < b[1])
        entry = table[band]
        killed, lost = exchange(data, clean)
        entry[0] += 1
        entry[1] += killed
        entry[2] += lost
    return table


def calibration_table(rows, title="Stima contro esito per fascia"):
    """the bands of the estimate at the start: engagements, metal killed/lost near; where it says 1 it should trade even"""
    clean, words = clean_count(rows)
    out = ["%s (%d ingaggi; %s)" % (title, len(rows), words), "", "| stima d'ingresso | ingaggi | ucciso | perso | ucciso/perso |"]
    out.append("|---|---|---|---|---|")
    for band, (count, killed, lost) in calibration_bands(rows, clean).items():
        if count:
            ratio = "%.2f" % (killed / lost) if lost else "–"
            out.append("| %s | %d | %d | %d | %s |" % (band_name(band), count, killed, lost, ratio))
    out.append("")
    return out


def curve(rows, date):
    """the measured curve as Lua data (SGO 3, task 6): for each band of the estimate at the start with engagements,
    the median estimate in it and the killed/lost there; with the date and the number of engagements it comes from"""
    clean, words = clean_count(rows)
    out = ["-- the estimate at the start against the killed/lost measured: %s, %d engagements, %s,"
           " .ai-notes/tools/blackbox.py --curva" % (date, len(rows), "clean count" if clean else "old count"),
           "-- %s" % words, "local ESTIMATE_CURVE = {"]
    for band in CALIBRATION_BANDS:
        if band[1] is None:
            continue  # nothing armed known: no estimate to correct
        part = [d for d in rows if band[0] <= num(d.get("estimate")) < band[1]]
        lost = sum(exchange(d, clean)[1] for d in part)
        if part and lost > 0:
            killed = sum(exchange(d, clean)[0] for d in part)
            middle = statistics.median(num(d.get("estimate")) for d in part)
            out.append("\t{ %.2f, %.2f }, -- %s, %d engagements" % (middle, killed / lost, band_name(band), len(part)))
    out.append("}")
    return out


def fell(data):
    estimate = num(data.get("estimate"))
    return 0 < estimate and num(data.get("least")) < FALL * estimate


def falls(rows):
    """the engagements that start at 2 or more (under 99) and fall (FALL): what was different at the lowest estimate,
    from the fields of SGO 3 task 6 (turrets, blobs, lturrets, lblobs, lunits, lours, lenemy, moved); the drop of the
    estimate split in the part of our side (ours/lours) and the one of the enemy (lenemy/enemy)"""
    rows = [d for d in rows if 2 <= num(d.get("estimate")) < 99 and "lenemy" in d]
    fallen = [d for d in rows if fell(d)]
    out = ["Perché la stima cade (ingaggi da 2 a 99 con i campi del compito 6: %d; cadono sotto %g: %d)"
           % (len(rows), FALL, len(fallen)), ""]
    if not fallen:
        return out
    causes = Counter()
    for d in fallen:
        ours, lours = max(num(d.get("ours")), 1), max(num(d.get("lours")), 1)
        enemy, lenemy = max(num(d.get("enemy")), 1), max(num(d.get("lenemy")), 1)
        shrink, grow = ours / lours, lenemy / enemy
        causes["nemico cresciuto più del nostro calo" if grow >= shrink else "nostro calo più della crescita nemica"] += 1
        causes["blob nemici in più"] += num(d.get("lblobs")) > num(d.get("blobs"))
        causes["torrette nostre in meno"] += num(d.get("lturrets")) < num(d.get("turrets"))
        causes["unità della squadra perse"] += num(d.get("lunits")) < num(d.get("units"))
        causes["squadra spostata oltre 400 elmos"] += num(d.get("moved")) > 400
        causes["nemico non visto"] += d.get("unseen") == "1"
        if "lage" in d:  # 6b: the blobs of the ground were made again between the start and the lowest estimate
            causes["blob della terra rifatti prima del punto più basso"] += num(d.get("lframes")) > num(d.get("lage"))
    out.append("| al punto più basso | ingaggi | quota |")
    out.append("|---|---|---|")
    for name, count in causes.most_common():
        out.append("| %s | %d | %.0f%% |" % (name, count, 100 * count / len(fallen)))
    clean, words = clean_count(rows)
    killed = sum(exchange(d, clean)[0] for d in fallen)
    lost = sum(exchange(d, clean)[1] for d in fallen)
    allLost = sum(exchange(d, clean)[1] for d in rows)
    held = [d for d in rows if not fell(d)]
    heldKilled, heldLost = sum(exchange(d, clean)[0] for d in held), sum(exchange(d, clean)[1] for d in held)
    out.append("")
    out.append("Cadute (%s): ucciso/perso %d/%d; del metallo perso negli ingaggi da 2 a 99, %.0f%% è in quelli che cadono;"
               " quelli che reggono scambiano %s." % (words, killed, lost, 100 * lost / allLost if allLost else 0,
                                                       "%.2f" % (heldKilled / heldLost) if heldLost else "–"))
    out.append("")
    return out


def units_band(units):
    units = int(num(units))
    return "1" if units <= 1 else "2" if units == 2 else "3–5" if units <= 5 else "6+"


def base_band(distance):
    distance = num(distance, -1)
    if distance < 0:
        return "?"
    for high, name in ((1500, "<1500"), (3000, "1500–3000"), (5000, "3000–5000")):
        if distance < high:
            return name
    return "≥5000"


def mission_of(data):
    mission = data.get("mission", "?")
    return "hold" if mission == "defense" and data.get("hold") == "1" else mission


def starter(data):
    """who started it: hit with nothing seen in the fight (them, unseen), hit with something seen, seen, near, arrive"""
    by = data.get("by", "?")
    if by == "hit":
        return "colpo, niente visto" if data.get("known") == "0" else "colpo, nemico visto"
    return by


ASPECTS = (
    ("missione", mission_of),
    ("stato della squadra", lambda d: d.get("place", "?")),
    ("unità", lambda d: units_band(d.get("units"))),
    ("distanza dalla base", lambda d: base_band(d.get("base"))),
    ("chi ha iniziato", starter),
)


def diagnosis(rows, fallen):
    """T77 D: where the engagements under 0.8 come from, by aspect; and the units of the army lost, by place"""
    low = [d for d in rows if num(d.get("estimate")) < 0.8 and "place" in d]
    if not low:
        return []
    out = ["Diagnosi degli ingaggi sotto 0,8 (%d su %d con i campi nuovi)" % (len(low), sum("place" in d for d in rows)), ""]
    for title, key in ASPECTS:
        groups = defaultdict(list)
        every = Counter(key(d) for d in rows if "place" in d)
        for d in low:
            groups[key(d)].append(d)
        out.append("| %s | sotto 0,8 | %% di questi | %% del gruppo | vinti | ucciso/perso |" % title)
        out.append("|---|---|---|---|---|---|")
        for name, part in sorted(groups.items(), key=lambda kv: -len(kv[1])):
            won = sum(d.get("how") in WON for d in part)
            killed = sum(num(d.get("killed")) for d in part)
            lost = sum(num(d.get("lost")) for d in part)
            out.append(
                "| %s | %d | %.0f%% | %.0f%% | %d | %d/%d |"
                % (name, len(part), 100 * len(part) / len(low), 100 * len(part) / every[name], won, killed, lost)
            )
        out.append("")
    if fallen:
        metal = sum(num(d.get("metal")) for d in fallen)
        out.append("Unità dell'esercito morte: %d, metallo %d" % (len(fallen), metal))
        out.append("")
        for title, key in (
            ("stato", lambda d: d.get("place", "?")),
            ("unità nella squadra", lambda d: units_band(d.get("units")) if d.get("units") != "0" else "0"),
            ("missione", lambda d: d.get("mission", "?")),
            ("in ingaggio", lambda d: "sì" if d.get("engaged") == "1" else "no"),
            ("distanza dalla base", lambda d: base_band(d.get("base"))),
        ):
            groups = defaultdict(list)
            for d in fallen:
                groups[key(d)].append(d)
            out.append(
                "%s: " % title
                + ", ".join(
                    "%s %d (%.0f%% del metallo)" % (name, len(part), 100 * sum(num(d.get("metal")) for d in part) / metal)
                    for name, part in sorted(groups.items(), key=lambda kv: -len(kv[1]))
                )
            )
        out.append("")
    return out


def defense_steps(*games):
    """T77: anchors by kind (new ones, and their garrison when they changed), interpositions and hunts with how they
    ended"""
    anchors, garrisons = Counter(), defaultdict(list)
    interposes, inter_engaged = Counter(), 0
    hunts, hunt_why = Counter(), Counter()
    for game in games:
        for team in game.sgo:
            for _, d in game.rows(team, "anchor"):
                if d.get("event") == "new":
                    anchors[d.get("kind", "?")] += 1
                garrisons[d.get("kind", "?")].append(num(d.get("garrison")))
            for _, d in game.rows(team, "interpose"):
                interposes[d.get("how", "?")] += 1
                inter_engaged += d.get("engaged") == "1"
            for _, d in game.rows(team, "hunt"):
                hunts[d.get("how", "?")] += 1
                hunt_why[d.get("why", "?")] += 1
    out = []
    if anchors:
        out.append(
            "Ancore nuove per tipo: "
            + ", ".join(
                "%s %d (guarnigione mediana %d)" % (k, v, statistics.median(garrisons[k]) if garrisons[k] else 0)
                for k, v in anchors.most_common()
            )
        )
    total = sum(interposes.values())
    out.append(
        "Interposizioni: %d (in ingaggio %d)%s"
        % (total, inter_engaged, "; " + ", ".join("%s %d" % kv for kv in interposes.most_common()) if total else "")
    )
    total = sum(hunts.values())
    out.append(
        "Cacce: %d (%s)%s"
        % (
            total,
            ", ".join("%s %d" % kv for kv in hunt_why.most_common()) or "-",
            "; " + ", ".join("%s %d" % kv for kv in hunts.most_common()) if total else "",
        )
    )
    out.append("")
    return out


def raid_steps(*games):
    """T78: the raids (lines raid) by way of moving, alone or with an order of StrategyAM, and the escorts (mode guard):
    how many, arrived, frames per 1000 elmos, raiders lost on the way, metal killed near them and of it the enemy eco,
    killed/lost (the metal lost: raiders lost times the metal of one, force/units), how they ended, leader-escort
    distance; the enemy mex killed; the army metal dead out of an engagement, by state"""
    groups = defaultdict(list)
    mex = 0
    for game in games:
        for team in game.sgo:
            for _, d in game.rows(team, "raid"):
                mode = d.get("mode", "?")
                groups[mode].append(d)
                if mode != "guard":
                    groups["con ordine" if d.get("order", "-") != "-" else "da soli"].append(d)
            mex += sum(d.get("class") == "mex" for _, d in game.rows(team, "kill"))
    out = []
    if groups:
        out.append(
            "| raid | quanti | arrivati (%) | frame per 1000 elmo, mediana | raider persi | ucciso (eco) | ucciso/perso"
            " | capo-scorta | come finiti |"
        )
        out.append("|---|---|---|---|---|---|---|---|---|")
        order = ["fight", "steps", "escort", "route", "raid", "da soli", "con ordine", "guard"]
        for name in sorted(groups, key=lambda n: order.index(n) if n in order else 99):
            part = groups[name]
            arrived = [d for d in part if d.get("arrived") == "yes"]
            pace = [num(d.get("frames_per_1000")) for d in arrived if num(d.get("frames_per_1000"), -1) >= 0]
            lost = sum(num(d.get("lost")) for d in part)
            lost_metal = sum(num(d.get("lost")) * num(d.get("force")) / max(num(d.get("units"), 1), 1) for d in part)
            killed = sum(num(d.get("killed")) for d in part)
            eco = sum(num(d.get("eco")) for d in part)
            spread = [num(d.get("spread")) for d in part if num(d.get("spread"), -1) >= 0]
            ends = Counter(d.get("how", "?") for d in part)
            out.append(
                "| %s | %d | %d (%.0f%%) | %s | %d | %d (%d) | %s | %s | %s |"
                % (
                    "scorte (guard)" if name == "guard" else name,
                    len(part),
                    len(arrived),
                    100 * len(arrived) / len(part),
                    fmt(statistics.median(pace) if pace else None, "%.0f"),
                    lost,
                    killed,
                    eco,
                    fmt(killed / lost_metal if lost_metal else None, "%.2f"),
                    fmt(statistics.median(spread) if spread else None, "%.0f"),
                    ", ".join("%s %d" % kv for kv in ends.most_common()),
                )
            )
        out.append("")
        raids = [d for name, part in groups.items() if name not in ("guard", "da soli", "con ordine") for d in part]
        if raids:
            ends = Counter(raid_end(d) for d in raids)
            out.append(
                "Come finiscono i raid (T80): %s; dopo una sorpresa andati avanti in tempo: %d"
                % (
                    ", ".join("%s %d (%.0f%%)" % (k, v, 100 * v / len(raids)) for k, v in ends.most_common()),
                    sum(1 for d in raids if num(d.get("stayed")) > 0),
                )
            )
            kinds = Counter(d.get("def", "?") for d in raids)
            out.append("Raider per tipo: %s" % ", ".join("%s %d" % kv for kv in kinds.most_common()))
            out.append("")
    out.append("Mex nemici uccisi: %d" % mex)
    fallen = [d for d in fallen_of(*games) if d.get("engaged") != "1"]
    metal = sum(num(d.get("metal")) for d in fallen)
    if fallen:
        by = defaultdict(float)
        for d in fallen:
            by[d.get("place", "?")] += num(d.get("metal"))
        out.append(
            "Metallo dell'esercito morto fuori ingaggio: %d (%s)"
            % (metal, ", ".join("%s %d (%.0f%%)" % (k, v, 100 * v / metal) for k, v in sorted(by.items(), key=lambda kv: -kv[1])))
        )
    out.append("")
    return out


def raid_end(d):
    """T80: how a raid ended: danno e via (its target gone: chain), scappati in tempo (left, no raider lost), scappati
    con perdite, persi (the squad dead), altro"""
    how, lost, units = d.get("how", "?"), num(d.get("lost")), num(d.get("units"), 1)
    if how == "dead" or lost >= units:
        return "persi"
    if how == "chain":
        return "danno e via"
    if how == "left":
        return "scappati in tempo" if lost == 0 else "scappati con perdite"
    return "altro (%s)" % how


def retreat_steps(*games):
    """T80: the army units dead retreating (fallen place=retreating): by the seconds since the retreat started and by
    where it went (back), with their metal"""
    rows = [d for d in fallen_of(*games) if d.get("place") == "retreating"]
    if not rows:
        return []
    total = sum(num(d.get("metal")) for d in rows) or 1

    def band(d):
        since = num(d.get("since"), -1)
        if since < 0:
            return "?"
        return "entro 5 s" if since <= 150 else "5-20 s" if since <= 600 else "oltre 20 s"

    out = []
    for name, key in (("tempo dalla ritirata", band), ("verso", lambda d: d.get("back", "?"))):
        by = defaultdict(float)
        for d in rows:
            by[key(d)] += num(d.get("metal"))
        out.append(
            "Morti in ritirata per %s: %s"
            % (name, ", ".join("%s %d (%.0f%%)" % (k, v, 100 * v / total) for k, v in sorted(by.items(), key=lambda kv: -kv[1])))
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
    metal against the army metal dead out of engagement, the trips to a cell and how they ended, the aggressions and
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
    fallen = [d for game, team in teams for _, d in game.rows(team, "fallen") if d.get("engaged") != "1"]
    scouts = [d for d in fallen if d.get("place") == "scout"]
    metal = sum(num(d.get("metal")) for d in fallen)
    scout_metal = sum(num(d.get("metal")) for d in scouts)
    trips = [d for game, team in teams for _, d in game.rows(team, "scout")]
    cells = [d for d in trips if d.get("kind") == "cell"]
    aggress = [d for d in trips if d.get("kind") == "aggress"]
    out.append(
        "Scout morti %d, metallo %d (%s del metallo dell'esercito morto fuori ingaggio, %d)"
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
    of the enemy killed and the ones by our antiair (lines kill, aakill), the bombings and the economy killed by our
    bombers, the intercepts, the least AirGo, our antiair (mobile metal, towers), the sweeps and the radar planes"""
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
    bombs = [d for t in teams for _, d in game.rows(t, "bomb")]
    eco = [d for d in kills if d.get("killer") in BOMBERS and d.get("class") in ("mex", "energy")]
    patrols = [d for t in teams for _, d in game.rows(t, "airpatrol")]
    intercepts = [d for d in patrols if "intercept" in d]
    sweeps = [d for t in teams for _, d in game.rows(t, "sweep")]
    radars = [d for t in teams for _, d in game.rows(t, "radar")]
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
        "bombardamenti %d, bersaglio ucciso %d; eco uccisa dai bombardieri %d (%d metallo); intercetti %d (%s);"
        % (len(bombs), sum(d.get("killed") == "yes" for d in bombs), len(eco), metal(eco), len(intercepts), by(intercepts, "how")),
        "sweep %d (%s); spostamenti degli aerei radar %d." % (len(sweeps), by(sweeps, "how"), len(radars)),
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
    missions = defaultdict(lambda: [0, 0, Counter(), [], 0, 0, []])
    for team in game.sgo:
        for name, (trips, arrived, ends, units, avoided, waited, alone) in game.missions(team).items():
            missions[name][0] += trips
            missions[name][1] += arrived
            missions[name][2].update(ends)
            missions[name][3] += units
            missions[name][4] += avoided
            missions[name][5] += waited
            missions[name][6] += alone
    if missions:
        out.append(
            "| missione | viaggi | arrivati (%) | unità per viaggio, mediana (senza joined) | strade che evitano / attese"
            " | come finiti |"
        )
        out.append("|---|---|---|---|---|---|")
        for name in sorted(missions, key=lambda n: -missions[n][0]):
            trips, arrived, ends, units, avoided, waited, alone = missions[name]
            ends_text = ", ".join("%s %d" % (k, v) for k, v in ends.most_common())
            median = statistics.median(units) if units else None
            median_alone = statistics.median(alone) if alone else None
            out.append(
                "| %s | %d | %d (%.1f%%) | %s (%s) | %d / %d | %s |"
                % (
                    name,
                    trips,
                    arrived,
                    100 * arrived / trips,
                    fmt(median, "%g"),
                    fmt(median_alone, "%g"),
                    avoided,
                    waited,
                    ends_text,
                )
            )
        out.append("")

    out += estimate_table(engagements(game))
    out += defense_steps(game)
    out += raid_steps(game)
    out += retreat_steps(game)
    out += scout_steps(game)

    # the counts of MilitaryTM, last line military of every team, summed
    keys = ("wounded", "repaired", "unrepaired", "wounded_dead", "split", "attached", "aa_attack", "chases")
    keys += ("orders", "engagements", "joined", "garrisoned", "avoided", "waited")
    summed = Counter()
    most = 0
    for team in game.sgo:
        counts = game.counts(team)
        summed.update({k: v for k, v in counts.items() if k in keys})
        most = max(most, counts.get("orders_turn_most", 0))
    out.append(
        "Contatori MilitaryTM (somma): "
        + ", ".join("%s %d" % (k, summed[k]) for k in keys)
        + "; ordini per squadra in un turno, al massimo %d" % most
    )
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
PERSO_CLASSES = ("costruttori", "esercito", "edifici economici", "torrette", "laboratori", "comandante", "altro")
COMMANDER = re.compile(r"^(arm|cor|leg)(de)?com(lvl\d+)?$")
LAB = re.compile(r"^(arm|cor|leg)(lab|alab|vp|avp|ap|aap|sy|asy|hp|fhp|ahp|shltx|gant|gantuw|plat|amsub|apt3|jugg|veh|bot)$")
ECO_OTHER = re.compile(r"^(arm|cor|leg)(makr|mmkr|fmkr|uwmmm|eeconv|econv|adveconv|mstor|uwadvms|uwms|moho)$")
MIN_ENGAGE = 150  # frames an engaged squad stays (military_engage.lua)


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
            out[perso_class(data)] += num(data.get("metal"))
    return out


def army_split(game, minute):
    """the army of ours dead (lines fallen) by that minute: in an engagement by mission, in formation, elsewhere by
    the place of its squad"""
    out = Counter()
    for team in game.sgo:
        for _, data in game.rows(team, "fallen", minute):
            metal = num(data.get("metal"))
            if data.get("engaged") == "1":
                out["ingaggio: " + data.get("mission", "?")] += metal
            elif data.get("place") == "forming":
                out["formazione"] += metal
            else:
                out["fuori ingaggio: " + data.get("place", "?")] += metal
    return out


def perso(games):
    """SGO 4, A1: the metal lost by class at minutes 10 and 20 (median and range of the games), the army split by where
    it died; the builders, where and how they die; the engagements that start under 0.5"""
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
            return None
        part = num(d.get("part"), -1)
        if part < 0:
            return "?"
        for high in (0.05, 0.1, 0.2, 0.3):
            if part < high:
                return "< %g" % high
        return "≥ 0.3"

    def job(g, team, frame, data):
        d = bdead(g, team, frame, data)
        return d and "%s/%s" % (d.get("job"), d.get("need"))

    table("dove per WhereFor (base, zona nostra, fuori)", lambda g, t, f, d: d.get("where", "?"))
    table("territorio per ControlAM (campo terr)", lambda g, t, f, d: d.get("terr"))
    table("minuto", minute_band)
    table("distanza dalla base, parti della diagonale (riga bdead)", part_band)
    table("lavoro/bisogno (riga bdead)", job)
    table("ucciso da", lambda g, t, f, d: attacker_kind(d, towers))
    table("ucciso da (nome, i primi 12)", lambda g, t, f, d: d.get("attacker", "?"), 12)
    # the engagements that start under 0.5
    rows05 = [d for d in engagements(*games) if num(d.get("estimate")) < 0.5]
    every = engagements(*games)
    lost05 = sum(num(d.get("lost")) for d in rows05)
    out.append("## Ingaggi che partono sotto 0,5: %d su %d (%.0f%%); perso vicino %d su %d (conto vecchio)"
               % (len(rows05), len(every), 100 * len(rows05) / len(every) if every else 0, lost05,
                  sum(num(d.get("lost")) for d in every)))
    out.append("")
    clean = rows05 and all("elost" in d for d in rows05)
    aspects = (
        ("missione", mission_of),
        ("stato (place)", lambda d: d.get("place", "?")),
        ("unità", lambda d: units_band(d.get("units"))),
        ("distanza dalla base", lambda d: base_band(d.get("base"))),
        ("come finisce", lambda d: d.get("how", "?")),
    )
    for title, key in aspects:
        groups = defaultdict(list)
        for d in rows05:
            groups[key(d)].append(d)
        out.append("| %s | ingaggi | perso (vecchio) | ucciso/perso (vecchio) | perso della squadra | perso nei primi %d frame |"
                   % (title, MIN_ENGAGE))
        out.append("|---|---|---|---|---|---|")
        for k, part in sorted(groups.items(), key=lambda kv: -len(kv[1])):
            lost = sum(num(d.get("lost")) for d in part)
            killed = sum(num(d.get("killed")) for d in part)
            squad = sum(num(d.get("slost")) for d in part) if all("slost" in d for d in part) else None
            if all("early" in d for d in part):
                early = "%d (pulito)" % sum(num(d.get("early")) for d in part)
            else:
                early = "%d (ingaggi più corti di %d frame, conto vecchio)" % (
                    sum(num(d.get("lost")) for d in part if num(d.get("end")) - num(d.get("start")) < MIN_ENGAGE), MIN_ENGAGE)
            out.append("| %s | %d | %d | %s | %s | %s |" % (k, len(part), lost, "%.2f" % (killed / lost) if lost else "–",
                                                         fmt(squad, "%d"), early))
        out.append("")
    if clean:
        out.append("Conto pulito (A2) sotto 0,5: ucciso/perso %d/%d, perso della squadra %d, nei primi %d frame %d"
                   % (sum(num(d.get("ekill")) for d in rows05), sum(num(d.get("elost")) for d in rows05),
                      sum(num(d.get("slost")) for d in rows05), MIN_ENGAGE, sum(num(d.get("early")) for d in rows05)))
        out.append("")
    return out


def main(paths):
    if not paths:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    if paths[0] == "--stima":  # SGO 3, task 6: only the estimate against the outcome, of all the games
        rows = engagements(*[Game(path) for path in paths[1:]])
        print("\n".join(calibration_table(rows) + falls(rows)))
        return 0
    if paths[0] == "--perso":  # SGO 4, A1: where the metal lost goes
        print("\n".join(perso([Game(path) for path in paths[1:]])))
        return 0
    if paths[0] == "--curva":  # SGO 3, task 6: the curve as Lua data, of all the games (the date first)
        rows = engagements(*[Game(path) for path in paths[2:]])
        print("\n".join(curve(rows, paths[1])))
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
        print("\n".join(["## Tutte le partite", ""] + estimate_table(engagements(*games)) + raid_steps(*games) + retreat_steps(*games) + scout_steps(*games)))
    print()
    print("\n".join(diagnosis(engagements(*games), fallen_of(*games))))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
