shard_include("toolbox")
shard_include("debug_gm")

--the zones of the map (the user, 8 December 2026): open spaces closed by obstacles, joined by chokes, the narrow necks
--between two zones. Read once a game on the squares of FINE (MapGM) where the commander passes, the same for everyone.
--A square is land or sea (MapGM: sea is water too deep for a bot); a zone is all land or all sea, and a land zone meets a
--sea zone on a coast, never by a choke. Three areas come from them: the land, the land zones and their chokes; the sea,
--the sea zones and their straits; the amphibious one, every zone, joined by the coasts too.
--How: the distance of every square from the closest obstacle, edge of the map or square of the other kind (chamfer, two
--scans); then the squares from the widest to the narrowest, a level at a time: a square next to no zone of its kind
--starts one, next to one zone joins it, next to two zones is a point of their neck, and the first one seen is the
--widest. Then two zones are one if their neck is at least merge (PARAMS) of the size of the smaller of the two
--(MERGE_SIZE), the zones under minZone join the neighbour with the widest neck, a neck under LEAST_CHOKE is no choke.
--A land square steeper than slope (PARAMS) is an obstacle: a slope a vehicle does not climb is a wall for an army.
--Anchors (the user, 9 December 2026: "better many small right ones than a wrong one"): a start of the map where a team
--starts within the build distance of a commander holds a zone, the one where its metal spots weigh most, 1 / distance,
--within half the distance to the closest other start of the map; two zones never become one if then it would have
--metal spots of two anchors
ZonesGM = class(Module)

--the parameters come from the map against the maps in general (the user, 9 December 2026): a parameter is
--base * (the value of the map / its value in REF) ^ exp, kept from min to max; exp = 0 gives base. The values of the map:
--steep, the percent of the dry land steeper than 27 degrees, and area, elmos squared (MapGM.PROFILE); width, elmos, the
--median width of the squares where the commander passes on land up to WIDTH_SLOPE (widthOf)
local REF = { steep = 14.3, width = 349, area = 67.1e6 } --medians of 218 maps (profilo_mappe.py, 9 December 2026)
local PARAMS = {
	slope = { base = 27, from = "steep", exp = 0.5, min = 27, max = 54 }, --degrees: the steepest land square of a zone
	--two zones with a neck at least this part of the size of the smaller of the two are one (the user, 8 December
	--2026; MERGE_SIZE)
	merge = { base = 0.70, from = "width", exp = 0.5, min = 0.5, max = 0.95 },
	minZone = { base = 4, from = "area", exp = 0.5, min = 2, max = 12 }, --cells: a smaller zone joins a neighbour
}
--the size of a zone for merge (the user, 9 December 2026): "area", the diameter of a circle of its area, 2 * sqrt(area /
--pi), the area at the end of the flood and the sum of the two after a merge: a room full of rocks with a narrow door
--stays apart, as the craters of the bases on DSD 8 Way; "width", its widest point, the larger of the two after a merge
local MERGE_SIZE = "area" ---@type "area"|"width"
--the commanders of the start: a start of the map is an anchor if a team starts within their build distance from it
local COMMANDERS = { "armcom", "corcom", "legcom" }
local WIDTH_SLOPE = 27 --@tune 14 54 degrees: the steepest square of the width of the map, as the maps of REF have it
local MTYPE = "com" ---@type string of FINE: the commander passes where almost every land unit passes
local LEAST_CHOKE = 32 --@tune 16 64 elmos: a narrower neck is a crack between obstacles, no choke. TEMPORARY
--a square at most this far from a zone, in squares, gives its zone to a metal spot on an obstacle square
local SPOT_REACH = 2 --@tune 1 4
local MAX_SHAPES = 2000 --of the drawings: with more, the chokes and the centres only
local CHANNEL = DebugGM.CHANNELS.zonesgm ---@type integer of the drawings

--the cost of a step to a square next on a side and on a corner, in the distances: about 10 times the squares
local STRAIGHT, DIAGONAL = 10, 14
local FAR = 2 ^ 30 --the distance of a passable square before the scans
local LAND, SEA = 1, 2 --the kinds of the squares and of the zones
local KIND_NAMES = { "land", "sea" }

ZonesGM.REF, ZonesGM.PARAMS, ZonesGM.MERGE_SIZE = REF, PARAMS, MERGE_SIZE

--the parameter name for the values of a map in PROFILE
local function parameter(name, PROFILE)
	local PARAM = PARAMS[name]
	local value = PARAM.base * (PROFILE[PARAM.from] / REF[PARAM.from]) ^ PARAM.exp
	return value < PARAM.min and PARAM.min or value > PARAM.max and PARAM.max or value
end

local function commanderReach() --elmos: the largest build distance of COMMANDERS, 0 without UnitDefNames
	local reach = 0
	for _, name in ipairs(COMMANDERS) do
		local def = UnitDefNames and UnitDefNames[name]
		reach = def and def.buildDistance and def.buildDistance > reach and def.buildDistance or reach
	end
	return reach
end

local function distance(x1, z1, x2, z2)
	return math.sqrt((x1 - x2) ^ 2 + (z1 - z2) ^ 2)
end

function ZonesGM:Name()
	return "ZonesGM"
end

function ZonesGM:internalName()
	return "zonesgm"
end

function ZonesGM:Scope()
	return "global"
end

function ZonesGM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	--the layers of the drawings, each switched apart (/luarules sgodebug zonesgm <layer> on|off): the cells in the
	--colours of their zones, and the chokes with the centres of the zones
	self.DRAW_LAYER_ORDER = { "cells", "chokes" } ---@type string[]
	self.DRAW_LAYERS = { cells = true, chokes = true } ---@type table<string, boolean>
	self:EchoDebug("ZonesGM START")
	--ZONE: id; kind, "land" or "sea"; x, z, its widest point; width there, elmos; squares, of FINE; cells, its area in
	--cells; METALS, the places in MapGM.METALS of its metal spots; NEIGHBOURS, { zone = id, choke = id } of the zones of
	--its kind next to it by a choke; COASTS, { zone = id, x = x, z = z, squares = n } of the zones of the other kind
	--next to it, with a point and the number of its squares on the coast between them
	self.ZONES = {} ---@type table[]
	self.KINDS = { land = {}, sea = {} } ---@type table<string, table[]> kind -> its ZONES, by id
	--CHOKE: id; x, z, the point of the neck; width, elmos; a, b, its two zones; x1, z1, x2, z2, its ends on the obstacles
	self.CHOKES = {} ---@type table[]
	self.ZONE = {} ---@type integer[] square of FINE, fz * sideX + fx + 1 (from 0) -> its zone, 0 if none
	self.RUNS = nil ---@type integer[]? of the drawings: first cell, last cell and zone of every run of a row of cells
	self.CELL_ZONES = {} ---@type table<integer, integer?> cell of the grid -> CellZone, once asked
	--ANCHOR: x, z, a start of the map; radius, elmos, of its metal spots; spots, how many of them; zone, its id, 0 if
	--none
	self.ANCHORS = {} ---@type table[]
	self.STARTS = {} ---@type table[] the starts of the map, { x = x, z = z }..., in the order of their teams
	self.TEAM_STARTS = {} ---@type table[] the starts of the teams but Gaia's, { team = id, x = x, z = z }...
	self.SPOT_ZONE = {} ---@type integer[] place in MapGM.METALS -> the zone of the spot, 0 if none
	self.reach = commanderReach() ---@type number elmos: a team within it from a start of the map uses it
	local FINE = self.ai.mapgm and self.ai.mapgm.FINE
	local bit = FINE and FINE.BIT[MTYPE]
	if not bit then
		self:Warn("no squares of FINE for", MTYPE, "in MapGM: no zones")
		return
	end
	self.FINE = FINE
	--PROFILE: the values of the map for PARAMS, those of REF without a profile of MapGM; slopeLimit, mergeRatio,
	--minZone: slope, merge, minZone of PARAMS
	local MAP = self.ai.mapgm.PROFILE or REF
	self.PROFILE = { steep = MAP.steep, area = MAP.area, width = 0 } ---@type table<string, number>
	self.slopeLimit = parameter("slope", self.PROFILE)
	local start = DebugGM.LINES.zonesStats and Spring.GetTimer and Spring.GetTimer()
	local WORK = self:distances(FINE, bit, WIDTH_SLOPE, true) ---@type table
	self.PROFILE.width = self:medianWidth(WORK)
	self.widthMs = start and Spring.DiffTimers(Spring.GetTimer(), start, true) or 0 ---@type number of the pass for the width
	self.mergeRatio, self.minZone = parameter("merge", self.PROFILE), parameter("minZone", self.PROFILE)
	WORK = self:distances(FINE, bit, self.slopeLimit, false, WORK.DIST)
	self:flood(WORK)
	self:anchors(WORK)
	self:merge(WORK)
	self:results(WORK)
	self:writeStats(WORK)
	if #self.ZONES == 0 then
		self:Warn("no square where", MTYPE, "passes: no zones")
	end
	self:EchoDebug("ZonesGM STOP", #self.ZONES, "zones", #self.CHOKES, "chokes")
	self:DrawDebug()
end

-- what the others ask

function ZonesGM:ZoneAt(x, z) --the zone at x, z, 0 on an obstacle or out of the map
	local FINE = self.FINE
	if not FINE or x < 0 or z < 0 then
		return 0
	end
	local fx, fz = math.floor(x / FINE.size), math.floor(z / FINE.size)
	if fx >= FINE.sideX or fz >= FINE.sideZ then
		return 0
	end
	return self.ZONE[fz * FINE.sideX + fx + 1]
end

function ZonesGM:ZoneOf(x, z) --the zone at x, z, of its cell on an obstacle; 0 if none
	local zone = self:ZoneAt(x, z)
	if zone == 0 then
		local i = self.ai.gridgm:RawPosToIndex(x, z)
		zone = i and self:CellZone(i) or 0
	end
	return zone
end

function ZonesGM:CellZone(i) --the zone of the cell i of the grid (cellZone), 0 if none
	local zone = self.CELL_ZONES[i]
	if not zone then
		local grid, FINE = self.ai.gridgm, self.FINE
		local X, Z = grid:IndexToGrid(i)
		zone = FINE and self:cellZone(X, Z, grid.gridSize / FINE.size) or 0
		self.CELL_ZONES[i] = zone
	end
	return zone
end

function ZonesGM:Zone(id) --the ZONE with this id, nil if none
	return self.ZONES[id]
end

function ZonesGM:Zones(kind) --the ZONES of a kind, "land" or "sea", in the order of their ids; every ZONE without it
	return kind and self.KINDS[kind] or self.ZONES
end

function ZonesGM:Neighbours(id) --the zones of its kind next to the zone id by a choke: { zone = id, choke = id }...
	local ZONE = self.ZONES[id]
	return ZONE and ZONE.NEIGHBOURS or {}
end

function ZonesGM:Coasts(id) --the zones of the other kind next to the zone id: { zone = id, x = x, z = z, squares = n }...
	local ZONE = self.ZONES[id]
	return ZONE and ZONE.COASTS or {}
end

function ZonesGM:Chokes() --every CHOKE, by id
	return self.CHOKES
end

--the zone of the base at x, z and its part of the weight of the metal spots there, from 0 to 1: within the reach of an
--anchor its zone; elsewhere the zone where the spots weigh most, 1 / distance, within radiusAt; with no spot the zone
--at x, z. 0, 0 if none
function ZonesGM:BaseZone(x, z)
	if not self.FINE then
		return 0, 0
	end
	local held = nil
	for _, ANCHOR in ipairs(self.ANCHORS) do
		if distance(x, z, ANCHOR.x, ANCHOR.z) <= self.reach then
			held = ANCHOR.zone
			break
		end
	end
	local radius, minimum = self:radiusAt(x, z), self.FINE.size
	local WEIGHT, best, most, all = {}, 0, 0, 0 ---@type table<integer, number>, integer, number, number
	for n, spot in ipairs(self.ai.mapgm.METALS or {}) do
		local d = distance(x, z, spot.x, spot.z)
		local zone = self.SPOT_ZONE[n] or 0
		if d <= radius and zone > 0 then
			local w = 1 / (d > minimum and d or minimum)
			WEIGHT[zone], all = (WEIGHT[zone] or 0) + w, all + w
			if WEIGHT[zone] > most or (WEIGHT[zone] == most and zone < best) then
				best, most = zone, WEIGHT[zone]
			end
		end
	end
	best = held or (all > 0 and best or self:ZoneAt(x, z))
	return best, all > 0 and (WEIGHT[best] or 0) / all or 0
end

--elmos: half the distance from x, z to the closest start of the map farther than reach from it; huge if none
function ZonesGM:radiusAt(x, z)
	local closest = math.huge
	for _, START in ipairs(self.STARTS) do
		local d = distance(x, z, START.x, START.z)
		if d > self.reach and d < closest then
			closest = d
		end
	end
	return closest / 2
end

-- the distances

--WORK: W, H, the sides of the squares of FINE with a border of obstacles one square wide; the squares are numbered
--pz * W + px + 1 from 0, so that a neighbour is a fixed step; DIST, their distance from the closest obstacle or square
--of the other kind, 0 on an obstacle. With sea on the map: KIND, LAND or SEA, 0 on an obstacle; COAST, the squares next
--to one of the other kind. A land square steeper than slope, degrees, is an obstacle, and so is the sea if noSea;
--DIST, a table of a WORK before, is filled again
function ZonesGM:distances(FINE, bit, slope, noSea, DIST)
	local W, H, sideX = FINE.sideX + 2, FINE.sideZ + 2, FINE.sideX
	local PASS, seaBit, unit = FINE.PASS, FINE.seaBit or 2 ^ 30, FINE.slopeUnit ---@type any, number, number?
	local steepest = unit and slope * FINE.slopeSteps or 0 --the steps of the slope over the bits; none without unit
	local floor = math.floor
	if not DIST then
		DIST = {}
		for k = 1, W * H do
			DIST[k] = 0
		end
	end
	for fz = 0, FINE.sideZ - 1 do
		local row, base = fz * sideX, (fz + 1) * W + 2
		for fx = 0, sideX - 1 do
			local code = PASS[row + fx + 1]
			local open = code % (2 * bit) >= bit
			if open then
				if code % (2 * seaBit) >= seaBit then
					open = not noSea
				elseif unit then
					open = floor(code / unit) <= steepest
				end
			end
			DIST[base + fx] = open and FAR or 0
		end
	end
	local WORK = { W = W, H = H, DIST = DIST, size = FINE.size, sideX = sideX, sideZ = FINE.sideZ }
	if not noSea and FINE.seaBit and (FINE.seaSquares or 0) > 0 then
		self:kinds(WORK, FINE)
	end
	for pz = 1, H - 2 do --forward: the neighbours before, on the left and above
		for k = pz * W + 2, pz * W + W - 1 do
			local d = DIST[k]
			if d > 0 then
				local up = k - W
				local e = DIST[k - 1] + STRAIGHT
				d = e < d and e or d
				e = DIST[up] + STRAIGHT
				d = e < d and e or d
				e = DIST[up - 1] + DIAGONAL
				d = e < d and e or d
				e = DIST[up + 1] + DIAGONAL
				DIST[k] = e < d and e or d
			end
		end
	end
	for pz = H - 2, 1, -1 do --back: on the right and below
		for k = pz * W + W - 1, pz * W + 2, -1 do
			local d = DIST[k]
			if d > 0 then
				local down = k + W
				local e = DIST[k + 1] + STRAIGHT
				d = e < d and e or d
				e = DIST[down] + STRAIGHT
				d = e < d and e or d
				e = DIST[down - 1] + DIAGONAL
				d = e < d and e or d
				e = DIST[down + 1] + DIAGONAL
				DIST[k] = e < d and e or d
			end
		end
	end
	return WORK
end

--KIND of every square; the squares of the sea and of the land next to each other start at the distance of an obstacle
--next to them, a side of a square is the edge of its kind; each one is in COAST once
function ZonesGM:kinds(WORK, FINE)
	local W, DIST, PASS, seaBit = WORK.W, WORK.DIST, FINE.PASS, FINE.seaBit
	local KIND, COAST = {}, {}
	WORK.KIND, WORK.COAST = KIND, COAST
	for k = 1, W * WORK.H do
		KIND[k] = 0
	end
	for fz = 0, WORK.sideZ - 1 do
		local row, base = fz * WORK.sideX, (fz + 1) * W + 2
		for fx = 0, WORK.sideX - 1 do
			if DIST[base + fx] > 0 then
				KIND[base + fx] = PASS[row + fx + 1] % (2 * seaBit) >= seaBit and SEA or LAND
			end
		end
	end
	local STEPS = { 1, -1, W, -W, W + 1, W - 1, 1 - W, -1 - W } ---@type any
	local function seed(k, d)
		if DIST[k] == FAR then
			COAST[#COAST + 1] = k
		end
		if DIST[k] > d then
			DIST[k] = d
		end
	end
	for k = W + 2, W * (WORK.H - 1) - 1 do
		if KIND[k] == SEA then
			for s = 1, 8 do --on a side, then on a corner
				local next = k + STEPS[s]
				if KIND[next] == LAND then
					local d = s <= 4 and STRAIGHT or DIAGONAL
					seed(k, d)
					seed(next, d)
				end
			end
		end
	end
end

function ZonesGM:widthOf(d) --elmos: twice the distance from the middle of the square to the edge of the obstacle
	return (2 * d / STRAIGHT - 1) * self.FINE.size
end

function ZonesGM:medianWidth(WORK) --elmos: the median of widthOf on the squares that pass in WORK, 0 if none
	local DIST, COUNT, top, count = WORK.DIST, {}, 0, 0 ---@type any, integer[], integer, integer
	for k = 1, WORK.W * WORK.H do
		local d = DIST[k]
		if d > 0 then
			COUNT[d] = (COUNT[d] or 0) + 1
			count = count + 1
			top = d > top and d or top
		end
	end
	local place, seen = math.floor((count + 1) / 2), 0
	for d = 1, top do
		seen = seen + (COUNT[d] or 0)
		if seen >= place then
			return self:widthOf(d)
		end
	end
	return 0
end

--ORDER, the passable squares from the farthest from an obstacle to the closest; LEVELS, their distances, d, first, last
--in ORDER...
local function sortSquares(WORK)
	local DIST, COUNT, top = WORK.DIST, {}, 0
	for k = 1, WORK.W * WORK.H do
		local d = DIST[k]
		if d > 0 then
			if d > top then
				for missing = top + 1, d do
					COUNT[missing] = 0
				end
				top = d
			end
			COUNT[d] = COUNT[d] + 1
		end
	end
	local LEVELS, NEXT, place = {}, {}, 1 ---@type number[], number[], number
	for d = top, 1, -1 do
		if COUNT[d] > 0 then
			LEVELS[#LEVELS + 1], LEVELS[#LEVELS + 2], LEVELS[#LEVELS + 3] = d, place, place + COUNT[d] - 1
			NEXT[d] = place
			place = place + COUNT[d]
		end
	end
	local ORDER = {}
	for k = 1, WORK.W * WORK.H do
		local d = DIST[k]
		if d > 0 then
			ORDER[NEXT[d]] = k
			NEXT[d] = NEXT[d] + 1
		end
	end
	WORK.ORDER, WORK.LEVELS = ORDER, LEVELS
end

-- the flood: the zones grow from their widest point

--LABEL, square -> its zone before the merges, -1 while it waits in the queue; PEAK, PEAK_D, AREA and ZKIND, zone -> its
--first square, its distance, its squares and its kind; contacts c: CA, CB, the zones a < b; CS, the square; CD, its
--distance; SEEN, a -> b -> the contact of the pair. A zone grows only on the squares of its kind
function ZonesGM:flood(WORK)
	sortSquares(WORK)
	local W, DIST, KIND, ORDER, LEVELS = WORK.W, WORK.DIST, WORK.KIND, WORK.ORDER, WORK.LEVELS
	local LABEL, QUEUE = {}, {} ---@type any, any
	for k = 1, W * WORK.H do
		LABEL[k] = 0
	end
	local ZKIND, AREA = {}, {} ---@type any, any
	WORK.LABEL, WORK.PEAK, WORK.PEAK_D, WORK.AREA, WORK.ZKIND = LABEL, {}, {}, AREA, ZKIND
	WORK.CA, WORK.CB, WORK.CS, WORK.CD, WORK.SEEN = {}, {}, {}, {}, {}
	local STEPS = { 1, -1, W, -W, W + 1, W - 1, 1 - W, -1 - W }
	WORK.STEPS = STEPS
	for l = 1, #LEVELS, 3 do
		local d, first, last = LEVELS[l], LEVELS[l + 1], LEVELS[l + 2]
		--a square next to one of the other kind is on the coast, at a distance of DIAGONAL at most: farther, all its
		--neighbours are of its kind, and the kinds are not read
		local one = d > DIAGONAL or not KIND
		local queued = 0
		for p = first, last do --the squares of the level next to a zone of their kind wait in the queue
			local k = ORDER[p]
			local kind = not one and KIND[k]
			for s = 1, 8 do
				local label = LABEL[k + STEPS[s]]
				if label > 0 and (one or ZKIND[label] == kind) then
					queued = queued + 1
					QUEUE[queued] = k
					LABEL[k] = -1
					break
				end
			end
		end
		local head = 1
		--they join the zone of their widest neighbour, and pass it to the squares of the level next to them; the other
		--zones next to a square meet that one there
		while head <= queued do
			local k = QUEUE[head]
			head = head + 1
			local kind = not one and KIND[k]
			local zone, best, mixed = 0, -1, false
			for s = 1, 8 do
				local next = k + STEPS[s]
				local label = LABEL[next]
				if label > 0 then
					if one or ZKIND[label] == kind then
						local distance = DIST[next]
						if zone == 0 then
							zone, best = label, distance
						else
							mixed = mixed or label ~= zone
							if distance > best then
								zone, best = label, distance
							end
						end
					end
				elseif label == 0 and DIST[next] == d and (one or KIND[next] == kind) then
					queued = queued + 1
					QUEUE[queued] = next
					LABEL[next] = -1
				end
			end
			if mixed then
				for s = 1, 8 do
					local label = LABEL[k + STEPS[s]]
					if label > 0 and label ~= zone and (one or ZKIND[label] == kind) then
						self:contact(WORK, zone, label, k, d)
					end
				end
			end
			LABEL[k] = zone
			AREA[zone] = AREA[zone] + 1
		end
		for p = first, last do --the squares left start new zones, one for every patch of them
			if LABEL[ORDER[p]] == 0 then
				self:newZone(WORK, ORDER[p], d, QUEUE, one)
			end
		end
	end
end

function ZonesGM:contact(WORK, a, b, k, d) --the first contact of a pair is its widest: the levels go down
	if a > b then
		a, b = b, a
	end
	local SEEN = WORK.SEEN[a] or {}
	WORK.SEEN[a] = SEEN
	if SEEN[b] then
		return
	end
	local c = #WORK.CA + 1
	SEEN[b] = c
	WORK.CA[c], WORK.CB[c], WORK.CS[c], WORK.CD[c] = a, b, k, d
end

--a zone for the square k and the squares of its level and kind it reaches; one: its neighbours are of its kind
function ZonesGM:newZone(WORK, k, d, QUEUE, one)
	local LABEL, DIST, KIND, STEPS = WORK.LABEL, WORK.DIST, WORK.KIND, WORK.STEPS
	local zone, kind = #WORK.PEAK + 1, KIND and KIND[k] or LAND
	WORK.PEAK[zone], WORK.PEAK_D[zone], WORK.ZKIND[zone] = k, d, kind
	LABEL[k] = zone
	local queued, head = 1, 1
	QUEUE[1] = k
	while head <= queued do
		local square = QUEUE[head]
		head = head + 1
		for s = 1, 8 do
			local next = square + STEPS[s]
			if LABEL[next] == 0 and DIST[next] == d and (one or KIND[next] == kind) then
				LABEL[next] = zone
				queued = queued + 1
				QUEUE[queued] = next
			end
		end
	end
	WORK.AREA[zone] = queued
end

-- the anchors

--STARTS and TEAM_STARTS from the engine: at the Init of the AIs, at GameStart, the teams have their real starts
function ZonesGM:starts()
	local POSITIONS = Spring.GetMapStartPositions and Spring.GetMapStartPositions() or {}
	local TEAMS = {} ---@type integer[]
	for team in pairs(POSITIONS) do
		TEAMS[#TEAMS + 1] = team
	end
	table.sort(TEAMS)
	for _, team in ipairs(TEAMS) do
		local POSITION = POSITIONS[team] ---@type any { x, y, z }
		self.STARTS[#self.STARTS + 1] = { x = POSITION[1], z = POSITION[3] }
	end
	if not (Spring.GetTeamList and Spring.GetTeamStartPosition) then
		return
	end
	local gaia = Spring.GetGaiaTeamID and Spring.GetGaiaTeamID()
	for _, team in ipairs(Spring.GetTeamList() or {}) do
		local x, _, z = Spring.GetTeamStartPosition(team)
		if team ~= gaia and x and x >= 0 then
			self.TEAM_STARTS[#self.TEAM_STARTS + 1] = { team = team, x = x, z = z }
		end
	end
end

--the ANCHORS: every start of the map with a team within reach. WEIGHT, zone before the merges -> anchor -> the weight
--of its metal spots, 1 / distance; with no spot, the zone at the start weighs 1; BEST, anchor -> the root where it
--weighs most, the zone that holds it (union keeps both up to date)
function ZonesGM:anchors(WORK)
	self:starts()
	WORK.WEIGHT, WORK.BEST = {}, {} ---@type table<integer, table<integer, number>>, table<integer, integer>
	for _, START in ipairs(self.STARTS) do
		local used = false
		for _, TEAM in ipairs(self.TEAM_STARTS) do
			used = used or distance(START.x, START.z, TEAM.x, TEAM.z) <= self.reach
		end
		if used then
			local ANCHOR = { x = START.x, z = START.z, radius = self:radiusAt(START.x, START.z), spots = 0, zone = 0 }
			self.ANCHORS[#self.ANCHORS + 1] = ANCHOR
			self:weigh(WORK, ANCHOR, #self.ANCHORS)
		end
	end
end

function ZonesGM:weigh(WORK, ANCHOR, n) --the WEIGHT of the anchor n in the zones before the merges, and its BEST
	local WEIGHT, minimum = WORK.WEIGHT, WORK.size
	local best, most = 0, 0 ---@type integer, number
	for _, spot in ipairs(self.ai.mapgm.METALS or {}) do
		local d = distance(ANCHOR.x, ANCHOR.z, spot.x, spot.z)
		local raw = d <= ANCHOR.radius and self:rawAt(WORK, spot.x, spot.z) or 0
		if raw > 0 then
			ANCHOR.spots = ANCHOR.spots + 1
			local OF_RAW = WEIGHT[raw] or {}
			WEIGHT[raw] = OF_RAW
			OF_RAW[n] = (OF_RAW[n] or 0) + 1 / (d > minimum and d or minimum)
			if OF_RAW[n] > most or (OF_RAW[n] == most and raw < best) then
				best, most = raw, OF_RAW[n]
			end
		end
	end
	local start = best == 0 and self:rawAt(WORK, ANCHOR.x, ANCHOR.z) or 0 ---@type integer
	if start > 0 then
		best, WEIGHT[start] = start, WEIGHT[start] or {}
		WEIGHT[start][n] = 1
	end
	WORK.BEST[n] = best > 0 and best or nil
end

--the zone before the merges of the square at x, z, or of the first square at most SPOT_REACH away that has one; 0 if none
function ZonesGM:rawAt(WORK, x, z)
	local W, LABEL = WORK.W, WORK.LABEL
	local fx, fz = math.floor(x / WORK.size), math.floor(z / WORK.size)
	for reach = 0, SPOT_REACH do
		for dz = -reach, reach do
			for dx = -reach, reach do
				local px, pz = fx + dx, fz + dz
				local inside = px >= 0 and pz >= 0 and px < WORK.sideX and pz < WORK.sideZ
				if inside and math.max(math.abs(dx), math.abs(dz)) == reach then
					local label = LABEL[(pz + 1) * W + px + 2]
					if label > 0 then
						return label
					end
				end
			end
		end
	end
	return 0
end

-- the merges

local function find(PARENT, zone) --the root of the zone, halving the path
	while PARENT[zone] ~= zone do
		PARENT[zone] = PARENT[PARENT[zone]]
		zone = PARENT[zone]
	end
	return zone
end

--two roots become one: the one with the widest point stays, the lowest number on a tie; its area and its WEIGHT are
--the sums, and it is the BEST of an anchor that weighs more there than in its BEST before
local function union(WORK, a, b)
	local PEAK_D = WORK.PEAK_D
	if PEAK_D[b] > PEAK_D[a] or (PEAK_D[b] == PEAK_D[a] and b < a) then
		a, b = b, a
	end
	WORK.PARENT[b] = a
	WORK.AREA[a] = WORK.AREA[a] + WORK.AREA[b]
	local WEIGHT, BEST = WORK.WEIGHT, WORK.BEST
	local OF_A, OF_B = WEIGHT[a], WEIGHT[b]
	if OF_B then
		OF_A = OF_A or {}
		WEIGHT[a], WEIGHT[b] = OF_A, nil
		for n, weight in pairs(OF_B) do
			OF_A[n] = (OF_A[n] or 0) + weight
		end
	end
	for n, weight in pairs(OF_A or {}) do
		local best = BEST[n]
		if best == a or best == b or weight > WEIGHT[best][n] then
			BEST[n] = a
		end
	end
end

--two roots with metal spots of two anchors, one in each: they never become one, so neither do two that hold one each
local function apart(WORK, a, b)
	local OF_A, OF_B = WORK.WEIGHT[a], WORK.WEIGHT[b]
	if not (OF_A and OF_B) then
		return false
	end
	for one in pairs(OF_A) do
		for other in pairs(OF_B) do
			if one ~= other then
				return true
			end
		end
	end
	return false
end

local function holds(WORK, root) --the root is the BEST of an anchor
	for n = 1, WORK.anchors do
		if WORK.BEST[n] == root then
			return true
		end
	end
	return false
end

--two zones with a neck at least merge of the size of the smaller are one, from the widest neck (the contacts are in
--that order); then the zones under minZone join the neighbour with the widest neck, again until none is left; a small zone
--with no neighbour of its kind and no anchor is no zone (DROPPED); two zones with an anchor each never join
function ZonesGM:merge(WORK)
	local PARENT = {}
	for zone = 1, #WORK.PEAK do
		PARENT[zone] = zone
	end
	WORK.PARENT, WORK.DROPPED = PARENT, {}
	WORK.WEIGHT, WORK.BEST = WORK.WEIGHT or {}, WORK.BEST or {}
	WORK.anchors = #self.ANCHORS
	local CA, CB, CD = WORK.CA, WORK.CB, WORK.CD
	for c = 1, #CA do
		local a, b = find(PARENT, CA[c]), find(PARENT, CB[c])
		if a ~= b and not apart(WORK, a, b) then
			local smaller = math.min(self:sizeOf(WORK, a), self:sizeOf(WORK, b))
			if self:widthOf(CD[c]) >= self.mergeRatio * smaller then
				union(WORK, a, b)
			end
		end
	end
	local least = self.minZone * (self.ai.gridgm.gridSize / WORK.size) ^ 2
	while self:mergeSmall(WORK, least) do
	end
end

function ZonesGM:sizeOf(WORK, root) --elmos: the size of the zone of a root for the merges, as MERGE_SIZE says
	if ZonesGM.MERGE_SIZE == "width" then
		return self:widthOf(WORK.PEAK_D[root])
	end
	return 2 * math.sqrt(WORK.AREA[root] / math.pi) * WORK.size
end

function ZonesGM:mergeSmall(WORK, least) --one round of the small zones; true if one joined another
	local PARENT, AREA, CA, CB, CD = WORK.PARENT, WORK.AREA, WORK.CA, WORK.CB, WORK.CD
	local WIDEST, OTHER = {}, {} ---@type table<integer, number>, table<integer, integer>
	local NEXT_TO = {} ---@type table<integer, boolean> root -> it has a neighbour, even one it cannot join
	for c = 1, #CA do
		local a, b = find(PARENT, CA[c]), find(PARENT, CB[c])
		if a ~= b then
			NEXT_TO[a], NEXT_TO[b] = true, true
		end
		if a ~= b and not apart(WORK, a, b) then
			for _ = 1, 2 do
				if AREA[a] < least and (WIDEST[a] or -1) < CD[c] then
					WIDEST[a], OTHER[a] = CD[c], b
				end
				a, b = b, a
			end
		end
	end
	local SMALL = {}
	for zone = 1, #WORK.PEAK do
		if PARENT[zone] == zone and AREA[zone] < least and not WORK.DROPPED[zone] then
			SMALL[#SMALL + 1] = zone
		end
	end
	table.sort(SMALL, function(a, b)
		return AREA[a] < AREA[b] or (AREA[a] == AREA[b] and a < b)
	end)
	local joined = false
	for _, zone in ipairs(SMALL) do
		if not OTHER[zone] then
			WORK.DROPPED[zone] = not NEXT_TO[zone] and not holds(WORK, zone) or nil
		elseif PARENT[zone] == zone and AREA[zone] < least then
			local other = find(PARENT, OTHER[zone])
			if other ~= zone and not apart(WORK, zone, other) then
				union(WORK, zone, other)
				joined = true
			end
		end
	end
	return joined
end

-- the results

function ZonesGM:results(WORK)
	local PARENT, PEAK, PEAK_D = WORK.PARENT, WORK.PEAK, WORK.PEAK_D
	local ROOTS = {}
	for zone = 1, #PEAK do
		if PARENT[zone] == zone and not WORK.DROPPED[zone] then
			ROOTS[#ROOTS + 1] = zone
		end
	end
	table.sort(ROOTS, function(a, b) --the widest first
		return PEAK_D[a] > PEAK_D[b] or (PEAK_D[a] == PEAK_D[b] and a < b)
	end)
	local ID = {} ---@type table<integer, integer> root -> the id of its zone
	local cellArea = (WORK.size / self.ai.gridgm.gridSize) ^ 2
	for id, root in ipairs(ROOTS) do
		ID[root] = id
		local x, z = self:squareCentre(WORK, PEAK[root])
		local kind = KIND_NAMES[WORK.ZKIND[root]] ---@type string
		self.ZONES[id] = {
			id = id,
			kind = kind,
			x = x,
			z = z,
			width = self:widthOf(PEAK_D[root]),
			squares = WORK.AREA[root],
			cells = WORK.AREA[root] * cellArea,
			METALS = {},
			NEIGHBOURS = {},
			COASTS = {},
		}
		local OF_KIND = self.KINDS[kind]
		OF_KIND[#OF_KIND + 1] = self.ZONES[id]
	end
	local FINAL = {} ---@type integer[] zone before the merges -> the id of its zone, 0 if dropped
	for zone = 1, #PEAK do
		FINAL[zone] = ID[find(PARENT, zone)] or 0
	end
	for n, ANCHOR in ipairs(self.ANCHORS) do
		ANCHOR.zone = WORK.BEST and WORK.BEST[n] and FINAL[WORK.BEST[n]] or 0
	end
	self:squareZones(WORK, FINAL)
	self:chokes(WORK, FINAL)
	self:coastsOf(WORK, FINAL)
	self:metals()
end

function ZonesGM:squareCentre(WORK, k) --x, z of the middle of the square k of WORK
	local p = k - 1
	local px, pz = p % WORK.W, math.floor(p / WORK.W)
	return (px - 0.5) * WORK.size, (pz - 0.5) * WORK.size
end

function ZonesGM:squareZones(WORK, FINAL)
	local ZONE, LABEL, W, sideX = self.ZONE, WORK.LABEL, WORK.W, WORK.sideX
	for fz = 0, WORK.sideZ - 1 do
		local row, base = fz * sideX + 1, (fz + 1) * W + 2
		for fx = 0, sideX - 1 do
			local label = LABEL[base + fx]
			ZONE[row + fx] = label > 0 and FINAL[label] or 0
		end
	end
end

--for every pair of zones the widest contact, if it is no crack: a choke, in the order of the contacts
function ZonesGM:chokes(WORK, FINAL)
	local CA, CB, CD = WORK.CA, WORK.CB, WORK.CD
	--CAUTION: no key a * n + b for a pair, the engine's numbers are floats: integers are exact up to 2^24 only
	local BEST = {} ---@type table<integer, table<integer, integer>> zone a -> zone b > a -> the widest contact
	local PAIRS = {} ---@type integer[] a, b..., in the order of their first contact
	for c = 1, #CA do
		local a, b = FINAL[CA[c]], FINAL[CB[c]]
		if a > b then
			a, b = b, a
		end
		if a > 0 and a ~= b and self:widthOf(CD[c]) >= LEAST_CHOKE then
			local OF_A = BEST[a] or {}
			BEST[a] = OF_A
			local best = OF_A[b]
			if not best then
				PAIRS[#PAIRS + 1], PAIRS[#PAIRS + 2] = a, b
			end
			if not best or CD[c] > CD[best] then
				OF_A[b] = c
			end
		end
	end
	for n = 1, #PAIRS, 2 do
		local id, a, b = (n + 1) / 2, PAIRS[n], PAIRS[n + 1]
		local c = BEST[a][b] ---@type any
		local x, z = self:squareCentre(WORK, WORK.CS[c])
		local CHOKE = { id = id, x = x, z = z, width = self:widthOf(CD[c]), a = a, b = b }
		self:ends(WORK, CHOKE, WORK.CS[c], CD[c])
		self.CHOKES[id] = CHOKE
		local ZONES = self.ZONES ---@type any
		local A_ZONE, B_ZONE = ZONES[a], ZONES[b]
		A_ZONE.NEIGHBOURS[#A_ZONE.NEIGHBOURS + 1] = { zone = b, choke = id }
		B_ZONE.NEIGHBOURS[#B_ZONE.NEIGHBOURS + 1] = { zone = a, choke = id }
	end
end

--the COASTS of every zone, from the squares of COAST: in the order of the other zone, the point is the first square
function ZonesGM:coastsOf(WORK, FINAL)
	local COAST, KIND, LABEL, STEPS = WORK.COAST, WORK.KIND, WORK.LABEL, WORK.STEPS
	if not COAST then
		return
	end
	local OF = {} ---@type table<integer, table<integer, table>> zone -> the other zone -> its entry in COASTS
	local LAST = {} ---@type table<integer, integer> the other zone -> the last square that counted it
	for _, k in ipairs(COAST) do
		local a = FINAL[LABEL[k]] or 0
		for s = 1, 8 do
			local next = k + STEPS[s]
			local kind = KIND[next]
			local b = kind > 0 and kind ~= KIND[k] and FINAL[LABEL[next]] or 0
			if a > 0 and b > 0 and LAST[b] ~= k then
				LAST[b] = k
				local OF_A = OF[a] or {}
				OF[a] = OF_A
				local ENTRY = OF_A[b]
				if not ENTRY then
					local x, z = self:squareCentre(WORK, k)
					ENTRY = { zone = b, x = x, z = z, squares = 0 }
					OF_A[b] = ENTRY
					local COASTS = self.ZONES[a].COASTS
					COASTS[#COASTS + 1] = ENTRY
				end
				ENTRY.squares = ENTRY.squares + 1
			end
		end
	end
	for _, ZONE in ipairs(self.ZONES) do
		table.sort(ZONE.COASTS, function(one, other)
			return one.zone < other.zone
		end)
	end
end

--x1, z1, x2, z2 of the choke: the closest obstacle to its square k, and the closest on the other side, on their edge
function ZonesGM:ends(WORK, CHOKE, k, d)
	local p = k - 1
	local px, pz = p % WORK.W, math.floor(p / WORK.W)
	local reach = math.ceil(d / STRAIGHT) + 2
	local ax, az = self:closestObstacle(WORK, px, pz, reach)
	local bx, bz = self:closestObstacle(WORK, px, pz, reach, ax, az)
	local x, z = CHOKE.x, CHOKE.z
	CHOKE.x1, CHOKE.z1 = self:edgePoint(WORK, x, z, ax, az)
	CHOKE.x2, CHOKE.z2 = self:edgePoint(WORK, x, z, bx, bz)
end

--the obstacle square closest to px, pz within reach squares, as a step from it; on the side away from awayX, awayZ if
--given. 0, 0 if none. A square of the other kind is an obstacle here
function ZonesGM:closestObstacle(WORK, px, pz, reach, awayX, awayZ)
	local W, H, DIST, KIND = WORK.W, WORK.H, WORK.DIST, WORK.KIND
	local kind = KIND and KIND[pz * W + px + 1]
	local bestX, bestZ, best = 0, 0, math.huge
	for dz = math.max(-reach, -pz), math.min(reach, H - 1 - pz) do
		local row = (pz + dz) * W + px + 1
		for dx = math.max(-reach, -px), math.min(reach, W - 1 - px) do
			local distance = dx * dx + dz * dz
			local obstacle = DIST[row + dx] == 0 or kind and KIND[row + dx] ~= kind
			if distance < best and obstacle and (not awayX or dx * awayX + dz * awayZ < 0) then
				bestX, bestZ, best = dx, dz, distance
			end
		end
	end
	return bestX, bestZ
end

function ZonesGM:edgePoint(WORK, x, z, dx, dz) --from x, z toward the obstacle dx, dz squares away, to its near edge
	local length = math.sqrt(dx * dx + dz * dz)
	if length == 0 then
		return x, z
	end
	local scale = (length - 0.5) / length * WORK.size
	return x + dx * scale, z + dz * scale
end

function ZonesGM:metals() --the metal spots of every zone; a spot on an obstacle takes a zone next to it
	for n, spot in ipairs(self.ai.mapgm.METALS or {}) do
		local zone = self:ZoneAt(spot.x, spot.z)
		local reach = 1
		while zone == 0 and reach <= SPOT_REACH do
			zone = self:zoneAround(spot.x, spot.z, reach)
			reach = reach + 1
		end
		self.SPOT_ZONE[n] = zone
		if zone > 0 then
			local METALS = self.ZONES[zone].METALS
			METALS[#METALS + 1] = n
		end
	end
end

function ZonesGM:zoneAround(x, z, reach) --the first zone on the ring of squares reach away from x, z, 0 if none
	local size = self.FINE.size
	for dz = -reach, reach do
		for dx = -reach, reach do
			if math.max(math.abs(dx), math.abs(dz)) == reach then
				local zone = self:ZoneAt(x + dx * size, z + dz * size)
				if zone > 0 then
					return zone
				end
			end
		end
	end
	return 0
end

local function summary(LIST, format) --"min=… mean=… median=… max=…" of the numbers of LIST, in format
	table.sort(LIST)
	local count, sum = #LIST, 0
	for _, value in ipairs(LIST) do
		sum = sum + value
	end
	local median = LIST[math.floor((count + 1) / 2)] or 0
	local line = "min=" .. format .. " mean=" .. format .. " median=" .. format .. " max=" .. format
	return string.format(line, LIST[1] or 0, count > 0 and sum / count or 0, median, LIST[count] or 0)
end

--the necks before the merges and the chokes, with their width and its part of the width of the narrower of their zones
function ZonesGM:writeStats(WORK)
	if not DebugGM.LINES.zonesStats then
		return
	end
	local NECKS, NECK_RATIOS, WIDTHS, RATIOS = {}, {}, {}, {}
	local CA, CB, CD, PEAK_D = WORK.CA, WORK.CB, WORK.CD, WORK.PEAK_D
	for c = 1, #CA do
		local narrower = math.min(PEAK_D[CA[c]], PEAK_D[CB[c]])
		NECKS[c], NECK_RATIOS[c] = self:widthOf(CD[c]), self:widthOf(CD[c]) / self:widthOf(narrower)
	end
	for n, CHOKE in ipairs(self.CHOKES) do
		WIDTHS[n] = CHOKE.width
		RATIOS[n] = CHOKE.width / math.min(self.ZONES[CHOKE.a].width, self.ZONES[CHOKE.b].width)
	end
	local coasts = 0
	for _, ZONE in ipairs(self.ZONES) do
		coasts = coasts + #ZONE.COASTS
	end
	local FORMAT =
		"[SGO zones] size=%d squares=%d seaSquares=%d raw=%d necks=%d land=%d sea=%d chokes=%d coasts=%d ratio=%.2f mergeSize=%s"
	local FINE = self.FINE ---@type table
	local squares, sea = WORK.sideX * WORK.sideZ, FINE.seaSquares or 0
	local land, seaZones = #self.KINDS.land, #self.KINDS.sea
	Spring.Echo(
		string.format(
			FORMAT,
			WORK.size,
			squares,
			sea,
			#WORK.PEAK,
			#CA,
			land,
			seaZones,
			#WIDTHS,
			coasts / 2,
			self.mergeRatio,
			ZonesGM.MERGE_SIZE
		)
	)
	local PROFILE = self.PROFILE
	Spring.Echo(
		string.format(
			"[SGO zones] profile steep=%.1f width=%d area=%.1fM -> slope=%.1f merge=%.2f minZone=%.1f widthMs=%.1f",
			PROFILE.steep,
			PROFILE.width,
			PROFILE.area / 1e6,
			self.slopeLimit,
			self.mergeRatio,
			self.minZone,
			self.widthMs
		)
	)
	Spring.Echo("[SGO zones] necks width " .. summary(NECKS, "%d") .. " ratio " .. summary(NECK_RATIOS, "%.2f"))
	Spring.Echo("[SGO zones] chokes width " .. summary(WIDTHS, "%d") .. " ratio " .. summary(RATIOS, "%.2f"))
	self:writeBases()
end

--every anchor, its metal spots and its zone; then the zone of the base of every start of a team, its part of the
--weight there and its area
function ZonesGM:writeBases()
	local area = self.FINE.size ^ 2 / 1e6
	local FORMAT = "[SGO zones] anchors=%d of %d starts, %d teams, reach=%d"
	Spring.Echo(string.format(FORMAT, #self.ANCHORS, #self.STARTS, #self.TEAM_STARTS, self.reach))
	for n, ANCHOR in ipairs(self.ANCHORS) do
		local ZONE = self.ZONES[ANCHOR.zone]
		local line = "[SGO zones] anchor=%d x=%d z=%d radius=%d spots=%d zone=%d area=%.2fM"
		local radius = ANCHOR.radius < math.huge and ANCHOR.radius or -1
		local zoneArea = ZONE and ZONE.squares * area or 0
		Spring.Echo(string.format(line, n, ANCHOR.x, ANCHOR.z, radius, ANCHOR.spots, ANCHOR.zone, zoneArea))
	end
	for _, TEAM in ipairs(self.TEAM_STARTS) do
		local zone, share = self:BaseZone(TEAM.x, TEAM.z)
		local ZONE = self.ZONES[zone]
		local line = "[SGO zones] base team=%d zone=%d share=%d%% area=%.2fM"
		local zoneArea = ZONE and ZONE.squares * area or 0
		Spring.Echo(string.format(line, TEAM.team, zone, math.floor(share * 100 + 0.5), zoneArea))
	end
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
---@type table<integer, number[]>
local CYCLE = { --the colours of the land zones, in turn
	COLOURS.redGlass,
	COLOURS.greenGlass,
	COLOURS.blueGlass,
	COLOURS.aquaGlass,
	COLOURS.yellowGlass,
	COLOURS.purpleGlass,
	COLOURS.whiteGlass,
}
---@type table<integer, number[]>
local SEA_CYCLE = { COLOURS.blueGlass, COLOURS.navyGlass, COLOURS.aquaGlass, COLOURS.skyGlass } --of the sea zones

---@param LIST table<integer, number[]>
---@param n integer
local function inTurn(LIST, n) --the colour of the zone n, from 1
	return LIST[(n - 1) % #LIST + 1]
end

--every cell in the colour of the zone that covers most of it, blue for the sea, a rectangle for every run of cells of
--a zone on a row: one for every cell were over MAX_SHAPES on Supreme Isthmus (2304 cells), and only the chokes were
--drawn. The chokes from end to end with their width, and at the centre of every zone its id, its kind and its metal
--spots. Without the cells if the shapes would still be over MAX_SHAPES
function ZonesGM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local RUNS = self:runs()
	if self.DRAW_LAYERS.cells and #RUNS / 3 + #self.CHOKES + #self.ZONES <= MAX_SHAPES then
		self:drawRuns(RUNS)
	end
	if self.DRAW_LAYERS.chokes then
		self:drawChokes()
	end
end

function ZonesGM:drawRuns(RUNS)
	local grid = self.ai.gridgm
	local half = grid.gridSizeHalf
	for n = 1, #RUNS, 3 do
		local ZONE = self.ZONES[RUNS[n + 2]] ---@type any
		local colour = inTurn(ZONE.kind == "sea" and SEA_CYCLE or CYCLE, ZONE.id)
		local FIRST, LAST = grid.CELLS[RUNS[n]].POS, grid.CELLS[RUNS[n + 1]].POS
		local corner1 = { x = FIRST.x - half, z = FIRST.z - half }
		local corner2 = { x = LAST.x + half, z = LAST.z + half }
		self.map:DrawRectangle(corner1, corner2, colour, nil, true, CHANNEL)
	end
end

function ZonesGM:drawChokes()
	for _, CHOKE in ipairs(self.CHOKES) do
		local from, to = { x = CHOKE.x1, z = CHOKE.z1 }, { x = CHOKE.x2, z = CHOKE.z2 }
		self.map:DrawLine(from, to, COLOURS.red, string.format("%d", CHOKE.width), false, CHANNEL)
	end
	for id, ZONE in ipairs(self.ZONES) do
		local label = string.format("zone %d %s: %d mex", id, ZONE.kind, #ZONE.METALS)
		self.map:DrawPoint({ x = ZONE.x, z = ZONE.z }, COLOURS.white, label, CHANNEL)
	end
end

--RUNS, made the first time: on every row of cells, the cells next to each other of the zone with most squares in them
function ZonesGM:runs()
	if self.RUNS then
		return self.RUNS
	end
	local grid, FINE = self.ai.gridgm, self.FINE
	local RUNS = {} ---@type integer[]
	self.RUNS = RUNS
	if not FINE then
		return RUNS
	end
	local side = grid.gridSize / FINE.size
	for Z = 1, grid.gridSideZ do
		local zone, first, last = 0, 0, 0
		for X = 1, grid.gridSideX + 1 do
			local next = X <= grid.gridSideX and self:cellZone(X, Z, side) or 0
			if next ~= zone then
				if zone > 0 then
					RUNS[#RUNS + 1], RUNS[#RUNS + 2], RUNS[#RUNS + 3] = first, last, zone
				end
				zone, first = next, X <= grid.gridSideX and grid:GridToIndex(X, Z) or 0
			end
			last = X <= grid.gridSideX and grid:GridToIndex(X, Z) or last
		end
	end
	return RUNS
end

function ZonesGM:cellZone(X, Z, side) --the zone with most squares of FINE in the cell X, Z (side squares a side), 0 if none
	local FINE, ZONE = self.FINE, self.ZONE ---@type table, any
	local COUNT, best, most = {}, 0, 0 ---@type any, integer, integer
	for fz = (Z - 1) * side, math.min(Z * side, FINE.sideZ) - 1 do
		for fx = (X - 1) * side, math.min(X * side, FINE.sideX) - 1 do
			local zone = ZONE[fz * FINE.sideX + fx + 1] or 0
			if zone > 0 then
				local count = (COUNT[zone] or 0) + 1
				COUNT[zone] = count
				if count > most or (count == most and zone < best) then
					best, most = zone, count
				end
			end
		end
	end
	return best
end
