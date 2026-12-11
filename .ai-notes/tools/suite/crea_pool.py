"""Builds the map pool of the night suite (pool.json).

Inputs (paths as arguments):
  1. folder made by estrai_partenze.sh (one subfolder per map archive, with mapinfo.lua)
  2. mapdetails.lua of the BAR lobby (luamenu/configs/gameconfig/byar/mapdetails.lua, from maps-metadata)
  3. luarules/configs/ffa_startpoints/ of the game
  4. output pool.json
Team groups use the official start boxes (2 ally teams, enough players per box).
FFA groups use BAR's FFA start points config when it has a layout for that size,
otherwise the map's own start positions (random order), kept only if they are all
inside the map and no two are closer than MIN_FFA_GAP of the map diagonal.
"""
import base64, glob, json, math, os, re, sys, zlib
from lupa import LuaRuntime

TEAM_SIZES = (1, 2, 3, 4, 5, 8)
FFA_SIZES = (3, 5, 8, 16)
MIN_FFA_GAP = 0.10  # share of the map diagonal; chosen by the coordinator as a first filter
CAP_MINUTES = {"1v1": 30, "2v2": 35, "3v3": 40, "4v4": 45, "5v5": 50, "8v8": 55,
               "ffa3": 40, "ffa5": 45, "ffa8": 50, "ffa16": 60}

lua = LuaRuntime(register_eval=False, unpack_returned_tuples=True)
run_mapinfo = lua.execute(r'''
local function stub() return setmetatable({}, {__index = function() return function() return {} end end}) end
return function(src)
  local env = {math = math, string = string, table = table, pairs = pairs, ipairs = ipairs, type = type,
    tonumber = tonumber, tostring = tostring, select = select, unpack = table.unpack, next = next,
    setmetatable = setmetatable, getmetatable = getmetatable, rawget = rawget, rawset = rawset,
    pcall = pcall, error = error, assert = assert, print = function() end}
  env.VFS = stub(); env.Spring = stub(); env.Game = setmetatable({}, {__index = function() return 0 end})
  env.getfenv = function() return env end; env._G = env
  local f = load(src, "mapinfo", "t", env)
  if not f then return nil end
  local n = 0
  debug.sethook(function() n = n + 1 if n > 2000 then error("too long") end end, "", 1000)
  local ok, res = pcall(f)
  debug.sethook()
  if not ok then return nil end
  if type(res) ~= "table" then res = env.mapinfo end
  if type(res) ~= "table" or type(res.teams) ~= "table" then return nil end
  local out = {}
  for k, t in pairs(res.teams) do
    local s = type(t) == "table" and (t.startPos or t.startpos)
    if type(s) == "table" then out[#out + 1] = {k, s.x or 0, s.z or 0} end
  end
  return out
end''')
run_plain = lua.execute('return function(s) local f = load(s, "x", "t", {}) if f then return f() end end')


def norm(text):
    return re.sub(r"[^a-z0-9]", "", text.lower())


def decode_boxes(text):
    return json.loads(zlib.decompress(base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))))


def main(starts_dir, mapdetails, ffa_dir, out_path):
    archives = {norm(a): a for a in os.listdir(starts_dir)}
    ffa_layouts = {}
    for path in glob.glob(os.path.join(ffa_dir, "*.lua")):
        config = run_plain(open(path).read())
        ffa_layouts[os.path.basename(path)[:-4].replace("_", " ").lower()] = {int(k) for k in config["byAllyTeamCount"].keys()}
    pool = {f"{k}v{k}": [] for k in TEAM_SIZES}
    pool.update({f"ffa{n}": [] for n in FFA_SIZES})
    rejected = []
    text = open(mapdetails).read()
    for name, body in re.findall(r"\['([^']+)'\]=\{(.*?)\},?\n", text):
        archive = archives.get(norm(name))
        if not archive:
            continue
        found = re.search(r"StartboxesSet='([^']*)'", body)
        boxes = decode_boxes(found.group(1)) if found else {}
        two = boxes.get("2")
        if two and len(two["startboxes"]) == 2:
            # left, top, right, bottom as shares of the map, like StartRect* in the startscript
            rects = [[b["poly"][0]["x"] / 200, b["poly"][0]["y"] / 200, b["poly"][1]["x"] / 200, b["poly"][1]["y"] / 200]
                     for b in two["startboxes"]]
            for k in TEAM_SIZES:
                if two["maxPlayersPerStartbox"] >= k:
                    pool[f"{k}v{k}"].append({"map": name, "boxes": rects})
        if "IsFFA=1" not in body:
            continue
        lname = name.replace("_", " ").lower()
        layouts = next((v for k, v in ffa_layouts.items() if k in lname), set())
        source = os.path.join(starts_dir, archive, "mapinfo.lua")
        points = run_mapinfo(open(source, encoding="utf-8", errors="replace").read()) if os.path.exists(source) else None
        points = [(float(p[2]), float(p[3])) for p in points.values()] if points else []
        width = int(re.search(r"Width=(\d+)", body).group(1)) * 512
        height = int(re.search(r"Height=(\d+)", body).group(1)) * 512
        diagonal = math.hypot(width, height)
        inside = all(0 <= x <= width and 0 <= z <= height for x, z in points)
        gap = min((math.dist(a, b) for i, a in enumerate(points) for b in points[i + 1:]), default=0) / diagonal
        for n in FFA_SIZES:
            if n in layouts:
                pool[f"ffa{n}"].append({"map": name, "starts": "bar_config"})
            elif len(points) >= n and inside and gap >= MIN_FFA_GAP:
                pool[f"ffa{n}"].append({"map": name, "starts": "mapinfo", "gap": round(gap, 3)})
            elif len(points) >= n:
                rejected.append({"map": name, "ffa": n, "why": "outside the map" if not inside else f"starts {gap:.0%} apart"})
    json.dump({"caps_minutes": CAP_MINUTES, "groups": pool, "rejected": rejected}, open(out_path, "w"), indent=1)
    for group, maps in pool.items():
        print(group, len(maps))
    print("rejected", len(rejected))


if __name__ == "__main__":
    main(*sys.argv[1:5])
