shard_include("toolbox")
shard_include("debug_gm")

--the zones of the map (the user, 8 December 2026): open spaces closed by obstacles, joined by chokes, the narrow necks
--between two zones. Read once a game on the squares of FINE (MapGM) where the commander passes, the same for everyone.
--How: the distance of every square from the closest obstacle or edge of the map (chamfer, two scans); then the squares
--from the widest to the narrowest, a level at a time: a square next to no zone starts one, next to one zone joins it,
--next to two zones is a point of their neck, and the first one seen is the widest. Then the zones under MIN_ZONE join
--the neighbour with the widest neck, two zones with a neck over MERGE_WIDTH are one, a neck under LEAST_CHOKE is no choke
ZonesGM = class(Module)

local MTYPE = "com" ---@type string of FINE: the commander passes where almost every land unit passes
local MIN_ZONE = 4 --cells: a smaller zone joins the neighbour with the widest neck. TEMPORARY
local MERGE_WIDTH = 512 --elmos: two zones with a wider neck are one. TEMPORARY
local LEAST_CHOKE = 32 --elmos: a narrower neck is a crack between obstacles, no choke. TEMPORARY
--a square at most this far from a zone, in squares, gives its zone to a metal spot on an obstacle square
local SPOT_REACH = 2
local MAX_SHAPES = 2000 --of the drawings: with more, the chokes and the centres only
local CHANNEL = DebugGM.CHANNELS.zonesgm ---@type integer of the drawings
--a line "[SGO zones]" when they are made: set it to true, the line is in the infolog
local STATS = false ---@type boolean

--the cost of a step to a square next on a side and on a corner, in the distances: about 10 times the squares
local STRAIGHT, DIAGONAL = 10, 14
local FAR = 2 ^ 30 --the distance of a passable square before the scans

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
	self:EchoDebug("ZonesGM START")
	--ZONE: id; x, z, its widest point; width there, elmos; squares, of FINE; cells, its area in cells; METALS, the
	--places in MapGM.METALS of its metal spots; NEIGHBOURS, { zone = id, choke = id } of the zones next to it by a choke
	self.ZONES = {} ---@type table[]
	--CHOKE: id; x, z, the point of the neck; width, elmos; a, b, its two zones; x1, z1, x2, z2, its ends on the obstacles
	self.CHOKES = {} ---@type table[]
	self.ZONE = {} ---@type integer[] square of FINE, fz * sideX + fx + 1 (from 0) -> its zone, 0 if none
	self.CELL_ZONE = nil ---@type table<integer, integer>? cell -> the zone of its colour in the drawings
	local FINE = self.ai.mapgm and self.ai.mapgm.FINE
	local bit = FINE and FINE.BIT[MTYPE]
	if not bit then
		self:Warn("no squares of FINE for", MTYPE, "in MapGM: no zones")
		return
	end
	self.FINE = FINE
	local WORK = self:distances(FINE, bit)
	self:flood(WORK)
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

function ZonesGM:Zone(id) --the ZONE with this id, nil if none
	return self.ZONES[id]
end

function ZonesGM:Neighbours(id) --the zones next to the zone id by a choke: { zone = id, choke = id }...; empty if none
	local ZONE = self.ZONES[id]
	return ZONE and ZONE.NEIGHBOURS or {}
end

function ZonesGM:Chokes() --every CHOKE, by id
	return self.CHOKES
end

-- the distances

--WORK: W, H, the sides of the squares of FINE with a border of obstacles one square wide; the squares are numbered
--pz * W + px + 1 from 0, so that a neighbour is a fixed step; DIST, their distance from the closest obstacle, 0 on one
function ZonesGM:distances(FINE, bit)
	local W, H = FINE.sideX + 2, FINE.sideZ + 2
	local DIST, PASS = {}, FINE.PASS ---@type any, any
	for k = 1, W * H do
		DIST[k] = 0
	end
	for fz = 0, FINE.sideZ - 1 do
		local row, base = fz * FINE.sideX, (fz + 1) * W + 2
		for fx = 0, FINE.sideX - 1 do
			if PASS[row + fx + 1] % (2 * bit) >= bit then
				DIST[base + fx] = FAR
			end
		end
	end
	for pz = 1, H - 2 do --forward: the neighbours before, on the left and above
		for k = pz * W + 2, pz * W + W - 1 do
			local d = DIST[k]
			if d > 0 then
				local up = k - W
				d = math.min(d, DIST[k - 1] + STRAIGHT, DIST[up] + STRAIGHT)
				DIST[k] = math.min(d, DIST[up - 1] + DIAGONAL, DIST[up + 1] + DIAGONAL)
			end
		end
	end
	for pz = H - 2, 1, -1 do --back: on the right and below
		for k = pz * W + W - 1, pz * W + 2, -1 do
			local d = DIST[k]
			if d > 0 then
				local down = k + W
				d = math.min(d, DIST[k + 1] + STRAIGHT, DIST[down] + STRAIGHT)
				DIST[k] = math.min(d, DIST[down - 1] + DIAGONAL, DIST[down + 1] + DIAGONAL)
			end
		end
	end
	return { W = W, H = H, DIST = DIST, size = FINE.size, sideX = FINE.sideX, sideZ = FINE.sideZ }
end

function ZonesGM:widthOf(d) --elmos: twice the distance from the middle of the square to the edge of the obstacle
	return (2 * d / STRAIGHT - 1) * self.FINE.size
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

--LABEL, square -> its zone before the merges, -1 while it waits in the queue; PEAK, PEAK_D and AREA, zone -> its first
--square, its distance and its squares; contacts c: CA, CB, the zones a < b; CS, the square; CD, its distance; SEEN,
--a -> b -> the contact of the pair
function ZonesGM:flood(WORK)
	sortSquares(WORK)
	local W, DIST, ORDER, LEVELS = WORK.W, WORK.DIST, WORK.ORDER, WORK.LEVELS
	local LABEL, QUEUE = {}, {}
	for k = 1, W * WORK.H do
		LABEL[k] = 0
	end
	WORK.LABEL, WORK.PEAK, WORK.PEAK_D, WORK.AREA = LABEL, {}, {}, {}
	WORK.CA, WORK.CB, WORK.CS, WORK.CD, WORK.SEEN = {}, {}, {}, {}, {}
	WORK.STEPS = { 1, -1, W, -W, W + 1, W - 1, 1 - W, -1 - W }
	local STEPS = WORK.STEPS
	for l = 1, #LEVELS, 3 do
		local d, first, last = LEVELS[l], LEVELS[l + 1], LEVELS[l + 2]
		local queued = 0
		for p = first, last do --the squares of the level next to a zone wait in the queue
			local k = ORDER[p]
			for s = 1, 8 do
				if LABEL[k + STEPS[s]] > 0 then
					queued = queued + 1
					QUEUE[queued] = k
					LABEL[k] = -1
					break
				end
			end
		end
		local head = 1
		while head <= queued do --they join their zones, and pass them to the squares of the level next to them
			local k = QUEUE[head]
			head = head + 1
			self:join(WORK, k, d)
			for s = 1, 8 do
				local next = k + STEPS[s]
				if LABEL[next] == 0 and DIST[next] == d then
					queued = queued + 1
					QUEUE[queued] = next
					LABEL[next] = -1
				end
			end
		end
		for p = first, last do --the squares left start new zones, one for every patch of them
			if LABEL[ORDER[p]] == 0 then
				self:newZone(WORK, ORDER[p], d, QUEUE)
			end
		end
	end
end

--the square k joins the zone of its widest neighbour; every other zone next to it meets that one there
function ZonesGM:join(WORK, k, d)
	local LABEL, DIST, STEPS = WORK.LABEL, WORK.DIST, WORK.STEPS
	local zone, best = 0, -1
	for s = 1, 8 do
		local next = k + STEPS[s]
		local label = LABEL[next]
		if label > 0 and DIST[next] > best then
			zone, best = label, DIST[next]
		end
	end
	for s = 1, 8 do
		local label = LABEL[k + STEPS[s]]
		if label > 0 and label ~= zone then
			self:contact(WORK, zone, label, k, d)
		end
	end
	LABEL[k] = zone
	WORK.AREA[zone] = WORK.AREA[zone] + 1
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

function ZonesGM:newZone(WORK, k, d, QUEUE) --a zone for the square k and the squares of its level it reaches
	local LABEL, DIST, STEPS = WORK.LABEL, WORK.DIST, WORK.STEPS
	local zone = #WORK.PEAK + 1
	WORK.PEAK[zone], WORK.PEAK_D[zone] = k, d
	LABEL[k] = zone
	local queued, head = 1, 1
	QUEUE[1] = k
	while head <= queued do
		local square = QUEUE[head]
		head = head + 1
		for s = 1, 8 do
			local next = square + STEPS[s]
			if LABEL[next] == 0 and DIST[next] == d then
				LABEL[next] = zone
				queued = queued + 1
				QUEUE[queued] = next
			end
		end
	end
	WORK.AREA[zone] = queued
end

-- the merges

local function find(PARENT, zone) --the root of the zone, halving the path
	while PARENT[zone] ~= zone do
		PARENT[zone] = PARENT[PARENT[zone]]
		zone = PARENT[zone]
	end
	return zone
end

--two roots become one: the one with the widest point stays, the lowest number on a tie
local function union(WORK, a, b)
	local PEAK_D = WORK.PEAK_D
	if PEAK_D[b] > PEAK_D[a] or (PEAK_D[b] == PEAK_D[a] and b < a) then
		a, b = b, a
	end
	WORK.PARENT[b] = a
	WORK.AREA[a] = WORK.AREA[a] + WORK.AREA[b]
end

--the zones with a neck over MERGE_WIDTH are one; then the zones under MIN_ZONE join the neighbour with the widest neck,
--again until none is left; a small zone with no neighbour is no zone (DROPPED)
function ZonesGM:merge(WORK)
	local PARENT = {}
	for zone = 1, #WORK.PEAK do
		PARENT[zone] = zone
	end
	WORK.PARENT, WORK.DROPPED = PARENT, {}
	local CA, CB, CD = WORK.CA, WORK.CB, WORK.CD
	for c = 1, #CA do
		if self:widthOf(CD[c]) > MERGE_WIDTH then
			local a, b = find(PARENT, CA[c]), find(PARENT, CB[c])
			if a ~= b then
				union(WORK, a, b)
			end
		end
	end
	local least = MIN_ZONE * (self.ai.gridgm.gridSize / WORK.size) ^ 2
	while self:mergeSmall(WORK, least) do
	end
end

function ZonesGM:mergeSmall(WORK, least) --one round of the small zones; true if one joined another
	local PARENT, AREA, CA, CB, CD = WORK.PARENT, WORK.AREA, WORK.CA, WORK.CB, WORK.CD
	local WIDEST, OTHER = {}, {} ---@type table<integer, number>, table<integer, integer>
	for c = 1, #CA do
		local a, b = find(PARENT, CA[c]), find(PARENT, CB[c])
		if a ~= b then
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
			WORK.DROPPED[zone] = true
		elseif PARENT[zone] == zone and AREA[zone] < least then
			local other = find(PARENT, OTHER[zone])
			if other ~= zone then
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
		self.ZONES[id] = {
			id = id,
			x = x,
			z = z,
			width = self:widthOf(PEAK_D[root]),
			squares = WORK.AREA[root],
			cells = WORK.AREA[root] * cellArea,
			METALS = {},
			NEIGHBOURS = {},
		}
	end
	local FINAL = {} ---@type integer[] zone before the merges -> the id of its zone, 0 if dropped
	for zone = 1, #PEAK do
		FINAL[zone] = ID[find(PARENT, zone)] or 0
	end
	self:squareZones(WORK, FINAL)
	self:chokes(WORK, FINAL)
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
--given. 0, 0 if none
function ZonesGM:closestObstacle(WORK, px, pz, reach, awayX, awayZ)
	local W, H, DIST = WORK.W, WORK.H, WORK.DIST
	local bestX, bestZ, best = 0, 0, math.huge
	for dz = math.max(-reach, -pz), math.min(reach, H - 1 - pz) do
		local row = (pz + dz) * W + px + 1
		for dx = math.max(-reach, -px), math.min(reach, W - 1 - px) do
			local distance = dx * dx + dz * dz
			if distance < best and DIST[row + dx] == 0 and (not awayX or dx * awayX + dz * awayZ < 0) then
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

function ZonesGM:writeStats(WORK)
	if not STATS then
		return
	end
	local WIDTHS = {}
	for n, CHOKE in ipairs(self.CHOKES) do
		WIDTHS[n] = CHOKE.width
	end
	table.sort(WIDTHS)
	local FORMAT = "[SGO zones] size=%d squares=%d raw=%d contacts=%d zones=%d chokes=%d width min=%d median=%d max=%d"
	local count = #WIDTHS
	Spring.Echo(
		string.format(
			FORMAT,
			WORK.size,
			WORK.sideX * WORK.sideZ,
			#WORK.PEAK,
			#WORK.CA,
			#self.ZONES,
			count,
			WIDTHS[1] or 0,
			WIDTHS[math.floor((count + 1) / 2)] or 0,
			WIDTHS[count] or 0
		)
	)
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
---@type table<integer, number[]>
local CYCLE = { --the colours of the zones, in turn
	COLOURS.redGlass,
	COLOURS.greenGlass,
	COLOURS.blueGlass,
	COLOURS.aquaGlass,
	COLOURS.yellowGlass,
	COLOURS.purpleGlass,
	COLOURS.whiteGlass,
}

--every cell in the colour of the zone that covers most of it, the chokes from end to end with their width, and at the
--centre of every zone its id and its metal spots. Without the cells if the shapes would be over MAX_SHAPES
function ZonesGM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local CELL_ZONE = self:cellZones()
	local cells = 0
	for _, zone in pairs(CELL_ZONE) do
		cells = cells + (zone > 0 and 1 or 0)
	end
	if cells + #self.CHOKES + #self.ZONES <= MAX_SHAPES then
		for i, zone in pairs(CELL_ZONE) do
			if zone > 0 then
				self.ai.gridgm:DrawCell(self.map, i, CYCLE[(zone - 1) % #CYCLE + 1], nil, CHANNEL)
			end
		end
	end
	for _, CHOKE in ipairs(self.CHOKES) do
		local from, to = { x = CHOKE.x1, z = CHOKE.z1 }, { x = CHOKE.x2, z = CHOKE.z2 }
		self.map:DrawLine(from, to, COLOURS.red, string.format("%d", CHOKE.width), false, CHANNEL)
	end
	for id, ZONE in ipairs(self.ZONES) do
		local label = string.format("zone %d: %d mex", id, #ZONE.METALS)
		self.map:DrawPoint({ x = ZONE.x, z = ZONE.z }, COLOURS.white, label, CHANNEL)
	end
end

function ZonesGM:cellZones() --cell -> the zone with most squares in it, 0 if none; made the first time
	if self.CELL_ZONE then
		return self.CELL_ZONE
	end
	local grid, FINE = self.ai.gridgm, self.FINE
	local CELL_ZONE = {} ---@type table<integer, integer>
	self.CELL_ZONE = CELL_ZONE
	if not FINE then
		return CELL_ZONE
	end
	local side = grid.gridSize / FINE.size
	for i = 1, grid.gridArea do
		local X, Z = grid:IndexToGrid(i)
		local COUNT, best, most = {}, 0, 0 ---@type any, integer, integer
		for fz = (Z - 1) * side, math.min(Z * side, FINE.sideZ) - 1 do
			for fx = (X - 1) * side, math.min(X * side, FINE.sideX) - 1 do
				local zone = self.ZONE[fz * FINE.sideX + fx + 1] or 0
				if zone > 0 then
					local count = (COUNT[zone] or 0) + 1
					COUNT[zone] = count
					if count > most or (count == most and zone < best) then
						best, most = zone, count
					end
				end
			end
		end
		CELL_ZONE[i] = best
	end
	return CELL_ZONE
end
