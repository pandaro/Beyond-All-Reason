shard_include("toolbox")
shard_include("debug_gm")

--the barriers of the team (the user, 7 December 2026): lines of obstacles, craters, cliffs, water, joined from edge to
--edge of the map, that close our start off the enemy starts; their holes are the chokes, where a few turrets close the
--area. On the squares of FINE (MapGM), for every mtype: the first barrier is the narrowest line between our start and
--the closest enemy start, the minimum cut, where a passable square costs its width and an obstacle almost nothing; every
--next one is the narrowest at least STAGE_STEP farther, or just farther if there is none, that also closes in the
--closest group of metal spots left out, a stage of the expansion. The sector of a choke is the enemy ally team of the
--closest start: in a FFA a barrier closes us off all our neighbours.
--How: a barrier is a shortest path on the squares from an edge of the map to an edge (a square goes to its 8
--neighbours) that crosses the segment from our start to the enemy start an odd number of times: then the two are on its
--two sides. Dijkstra with buckets, as the costs are small integers, on two copies of the squares, one for each parity of
--the crossings. The path keeps to our side, where the closest start of our ally team is no farther than SIDE times the
--closest enemy start, and out of what the barrier before closes in. A path that goes from the edge to a ring and back
--the same way is the ring alone. A ring that does not touch the edge is a path from a square of the segment back to
--it, with an odd number of crossings: from the first square out of what the barrier must close in and from where the
--segment enters an obstacle, if it costs less than the line from edge to edge.
--Per team, as the barriers depend on the start: the drawings are filed under the team, too
BarrierTM = class(Module)

local MTYPES = { "bot", "veh" } ---@type string[] of FINE: the land mtypes of our labs. TEMPORARY, the others later
local STAGES = 3 --barriers for every mtype at most, the first one included. TEMPORARY
local BASE_RADIUS = 512 --elmos around our start that every barrier closes in: the room of a base. TEMPORARY
local SPOT_ROOM = 48 --elmos around a metal spot that the barrier that closes it in leaves inside. TEMPORARY
local STAGE_STEP = 512 --elmos at least between a barrier and the next one, by the squares between them. TEMPORARY
local SIDE = 1 --see above: 1 is the line of the same distance from the two starts. TEMPORARY
--a metal spot is a stage only if it is no farther than SPOT_SIDE times from our closest start than from the closest enemy
--start: one on the line between two sides leaves no room for a barrier around it. TEMPORARY
local SPOT_SIDE = 0.8
--the cost of a step into a passable square, straight and diagonal; into an obstacle, little: of two lines as narrow
--the shorter one
local STRAIGHT, DIAGONAL, OBSTACLE = 10, 14, 1
local BUCKETS = DIAGONAL + 1 --of Dijkstra, in a ring: a step costs DIAGONAL at most
local SOURCE = 8 --the direction of the first square of a path: it has no square before
local SHIFT = 16 --VAL of a node: its distance * SHIFT + the direction of the step into it, 0 to 7, or SOURCE
local UNSEEN = 2 ^ 40 --CAUTION: not math.huge, whose remainder is not a number
local WALL = -1 --AREA of the squares around the box, and of a barrier while the area it closes in is filled
local GAP = 3 --squares at most between two squares of a path that close a ring
local LEAST_RING = 8 --squares of a path at least between the two squares that close a ring
local RING_TRIES = 2 --squares of the segment between the starts where a ring is looked for, at most
local DRAW_STEP = 8 --squares of a barrier between two points of its line in the drawings
local LEAST_CHOKE = 32 --elmos: a narrower crack between obstacles is no choke, no unit passes it. TEMPORARY
local STAGE_COLOURS = { "red", "blue", "green", "yellow", "purple", "aqua" } ---@type string[] by stage
local CHANNEL = DebugGM.CHANNELS.barriertm ---@type integer of the drawings
--a line "[SGO barrier]" for every barrier when they are made: set it to true, the lines are in the infolog
local STATS = false ---@type boolean

--the 8 neighbours of a square: X, Z and the cost of a step into a passable square
local DX = { 1, -1, 0, 0, 1, 1, -1, -1 } ---@type table<integer, integer>
local DZ = { 0, 0, 1, -1, 1, -1, 1, -1 } ---@type table<integer, integer>
local COST = { STRAIGHT, STRAIGHT, STRAIGHT, STRAIGHT, DIAGONAL, DIAGONAL, DIAGONAL, DIAGONAL } ---@type table<integer, integer>

local spGetTeamStartPosition = Spring.GetTeamStartPosition

function BarrierTM:Name()
	return "BarrierTM"
end

function BarrierTM:internalName()
	return "barriertm"
end

function BarrierTM:Scope()
	return "team"
end

function BarrierTM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.drawMtype = "bot" ---@type string
	self:EchoDebug("BarrierTM START")
	self.teamId = self.ai.id ---@type integer
	--mtype -> the barriers, by stage. BARRIER: stage; enemy, the team of the start it closes us off; CHOKES; lane, the
	--sum of their widths, elmos; METALS, the places in MapGM.METALS of the metal spots it closes in; area, the cells it
	--closes in; ring, it does not touch the edge of the map; LINE, x, z... of its points for the drawings; leaks, the
	--enemy starts it closes in too (none on a good map); open, its area leaves the squares that were searched; cracks,
	--the passages narrower than LEAST_CHOKE it crosses.
	--CHOKE: x, z, its middle; width, elmos; enemy and sector, the team and the ally team of the closest enemy start; x1,
	--z1, x2, z2, its ends
	self.BARRIERS = {} ---@type table<string, table[]>
	self.STAGE = {} ---@type table<string, table> mtype -> dense, the first stage that closes the cell in, 0 none
	for _, mtype in ipairs(MTYPES) do
		self.BARRIERS[mtype] = {}
		self.STAGE[mtype] = self.ai.gridgm:NewDense(0)
	end
	local SEARCH = self:newSearch()
	for _, mtype in ipairs(SEARCH and MTYPES or {}) do
		self:stages(SEARCH, mtype)
	end
	self:EchoDebug("BarrierTM STOP")
end

-- what the others ask

function BarrierTM:Barriers(mtype) --the barriers of mtype, by stage; empty for a mtype without them
	return self.BARRIERS[mtype] or {}
end

function BarrierTM:StageAt(mtype, i) --the first stage of mtype whose barrier closes the cell i in (its centre), 0 if none
	local STAGE = self.STAGE[mtype]
	return STAGE and STAGE:Get(i) or 0
end

-- the squares searched

--STARTS: x, z, ours; OURS and ENEMIES, x, z... of the starts of our ally team, ours too, and of the enemies; TEAMS, the
--team of each enemy start. nil without our start or an enemy start
function BarrierTM:starts()
	local x, _, z = spGetTeamStartPosition(self.teamId)
	if not x or x < 0 then
		return
	end
	local STARTS = { x = x, z = z, OURS = {}, ENEMIES = {}, TEAMS = {} }
	local gaia = Spring.GetGaiaTeamID()
	for _, teamId in ipairs(Spring.GetTeamList() or {}) do
		local otherX, _, otherZ = spGetTeamStartPosition(teamId)
		if teamId ~= gaia and otherX and otherX >= 0 then
			local ours = Spring.GetTeamAllyTeamID(teamId) == self.ai.allyId
			local LIST = ours and STARTS.OURS or STARTS.ENEMIES
			LIST[#LIST + 1], LIST[#LIST + 2] = otherX, otherZ
			if not ours then
				STARTS.TEAMS[#STARTS.TEAMS + 1] = teamId
			end
		end
	end
	if #STARTS.ENEMIES == 0 then
		return
	end
	return STARTS
end

local function closest(LIST, x, z) --the square of the distance to the closest point of LIST, x, z..., and its place
	local best, place = math.huge, 0 ---@type number, number
	for k = 1, #LIST, 2 do
		local dx, dz = LIST[k] - x, LIST[k + 1] - z
		local distance = dx * dx + dz * dz
		if distance < best then
			best, place = distance, (k + 1) / 2
		end
	end
	return best, place
end

local function onOurSide(STARTS, x, z, side) --our side by SIDE, or by side if given
	side = side or SIDE
	return closest(STARTS.OURS, x, z) <= side * side * closest(STARTS.ENEMIES, x, z)
end

--SEARCH: the box of the squares of FINE in the cells of our side and the cells around them, with one more square on
--every side, x0, z0 its first square, W, H its sides, n its squares; AREA, by square of the box from 1: WALL around it,
--else 1 on our side and 0 out of it, + 2 * the stamp of what a path must not cross. nil without starts or FINE
function BarrierTM:newSearch()
	local grid, FINE, STARTS = self.ai.gridgm, self.ai.mapgm.FINE, self:starts()
	if not FINE or not STARTS then
		return
	end
	local SEARCH = { STARTS = STARTS, FINE = FINE, AREA = {}, VAL = {}, INFO = {}, QUEUE = {}, BUCKETS = {} } ---@type table<string, any>
	for k = 1, BUCKETS do
		SEARCH.BUCKETS[k] = { n = 0 }
	end
	local _, place = closest(STARTS.ENEMIES, STARTS.x, STARTS.z)
	SEARCH.enemyX, SEARCH.enemyZ = STARTS.ENEMIES[2 * place - 1], STARTS.ENEMIES[2 * place]
	SEARCH.enemy = STARTS.TEAMS[place]
	local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
	for i = 1, grid.gridArea do
		local POS = grid.CELLS[i].POS
		if onOurSide(STARTS, POS.x, POS.z) then
			minX, maxX = math.min(minX, POS.x), math.max(maxX, POS.x)
			minZ, maxZ = math.min(minZ, POS.z), math.max(maxZ, POS.z)
		end
	end
	if minX > maxX then
		return
	end
	local reach, size = grid.gridSizeHalf + grid.gridSize, FINE.size
	local x0 = math.max(0, math.floor((minX - reach) / size))
	local z0 = math.max(0, math.floor((minZ - reach) / size))
	SEARCH.x0, SEARCH.z0 = x0 - 1, z0 - 1
	SEARCH.W = math.min(FINE.sideX - 1, math.floor((maxX + reach) / size)) - x0 + 3
	SEARCH.H = math.min(FINE.sideZ - 1, math.floor((maxZ + reach) / size)) - z0 + 3
	SEARCH.n = SEARCH.W * SEARCH.H
	local AREA, W, H = SEARCH.AREA, SEARCH.W, SEARCH.H
	for lz = 0, H - 1 do
		local z = (SEARCH.z0 + lz + 0.5) * size
		for lx = 0, W - 1 do
			local c = lz * W + lx + 1
			if lx == 0 or lz == 0 or lx == W - 1 or lz == H - 1 then
				AREA[c] = WALL
			else
				AREA[c] = onOurSide(STARTS, (SEARCH.x0 + lx + 0.5) * size, z) and 1 or 0
			end
		end
	end
	SEARCH.DELTA = {} ---@type number[] direction -> the step in the box
	for d = 1, 8 do
		SEARCH.DELTA[d] = DX[d] + DZ[d] * W
	end
	return SEARCH
end

local function square(SEARCH, x, z) --the square of the box at x, z, elmos; nil out of it or around it
	local lx = math.floor(x / SEARCH.FINE.size) - SEARCH.x0
	local lz = math.floor(z / SEARCH.FINE.size) - SEARCH.z0
	if lx < 1 or lz < 1 or lx >= SEARCH.W - 1 or lz >= SEARCH.H - 1 then
		return
	end
	return lz * SEARCH.W + lx + 1
end

local function squareXZ(SEARCH, c) --the column and the row of the square c in the box, from 0
	local lx = (c - 1) % SEARCH.W
	return lx, (c - 1 - lx) / SEARCH.W
end

local function centre(SEARCH, c) --x, z of the middle of the square c of the box, elmos
	local lx, lz = squareXZ(SEARCH, c)
	return (SEARCH.x0 + lx + 0.5) * SEARCH.FINE.size, (SEARCH.z0 + lz + 0.5) * SEARCH.FINE.size
end

local function passes(SEARCH, c) --mtype of the search passes on the square c of the box, not around it
	local lx, lz = squareXZ(SEARCH, c)
	local code = SEARCH.FINE.PASS[(SEARCH.z0 + lz) * SEARCH.FINE.sideX + SEARCH.x0 + lx + 1]
	return code % (2 * SEARCH.bit) >= SEARCH.bit
end

local function stamp(SEARCH, c, value) --a path no more crosses the square c
	local AREA = SEARCH.AREA
	AREA[c] = AREA[c] % 2 + 2 * value
end

local function stampOf(SEARCH, c) --0 for a square that a path crosses or out of our side, -1 around the box
	local area = SEARCH.AREA[c]
	return area == WALL and WALL or math.floor(area / 2)
end

function BarrierTM:markDisc(SEARCH, x, z, radius, value) --the squares whose middle is within radius of x, z
	local size = SEARCH.FINE.size
	for qz = math.floor((z - radius) / size), math.floor((z + radius) / size) do
		for qx = math.floor((x - radius) / size), math.floor((x + radius) / size) do
			local dx, dz = (qx + 0.5) * size - x, (qz + 0.5) * size - z
			local c = dx * dx + dz * dz <= radius * radius and square(SEARCH, (qx + 0.5) * size, (qz + 0.5) * size)
			if c then
				stamp(SEARCH, c, value)
			end
		end
	end
end

--the squares under the segment, by steps of half a square, and their 4 neighbours: no path crosses it by a diagonal
function BarrierTM:markLine(SEARCH, x1, z1, x2, z2, value)
	local size = SEARCH.FINE.size
	local steps = math.ceil(2 * math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) / size)
	for k = 0, steps do
		local t = steps > 0 and k / steps or 0
		local x, z = x1 + t * (x2 - x1), z1 + t * (z2 - z1)
		for d = 0, 4 do
			local c = square(SEARCH, x + (DX[d] or 0) * size, z + (DZ[d] or 0) * size)
			if c then
				stamp(SEARCH, c, value)
			end
		end
	end
end

-- the stages

--the stamps: 1 the room of the base; stage + 1 the area of the barrier of stage and what the next one closes in;
--STAGES + 1 + stage the squares within STAGE_STEP of it
function BarrierTM:stages(SEARCH, mtype)
	local AREA = SEARCH.AREA
	for c = 1, SEARCH.n do
		if AREA[c] ~= WALL then
			AREA[c] = AREA[c] % 2
		end
	end
	SEARCH.bit = SEARCH.FINE.BIT[mtype]
	if not SEARCH.bit then
		return
	end
	local STARTS = SEARCH.STARTS
	self:markDisc(SEARCH, STARTS.x, STARTS.z, BASE_RADIUS, 1)
	local PATH, ring = self:barrier(SEARCH)
	for stage = 1, STAGES do
		if not PATH then
			return
		end
		local BARRIER = self:newBarrier(SEARCH, PATH, ring, mtype, stage)
		self:closeIn(SEARCH, PATH, BARRIER, stage + 1)
		self.BARRIERS[mtype][stage] = BARRIER
		self:writeStats(BARRIER)
		if stage < STAGES then
			PATH, ring = self:nextCut(SEARCH, mtype, stage)
		end
	end
end

--the path of the barrier after stage: it closes in the next group of metal spots too, and it is STAGE_STEP farther if
--there is one that far on our side; nil if none
function BarrierTM:nextCut(SEARCH, mtype, stage)
	local SPOTS, STARTS = self:nextSpots(SEARCH, mtype), SEARCH.STARTS
	if not SPOTS then
		return
	end
	for _, spot in ipairs(SPOTS) do
		self:markDisc(SEARCH, spot.x, spot.z, SPOT_ROOM, stage + 1)
		self:markLine(SEARCH, STARTS.x, STARTS.z, spot.x, spot.z, stage + 1)
	end
	self:grow(SEARCH, stage + 1, STAGES + 1 + stage)
	local PATH, ring = self:barrier(SEARCH)
	if PATH then
		return PATH, ring
	end
	self:unstamp(SEARCH, STAGES + 1 + stage)
	return self:barrier(SEARCH)
end

--a metal spot out of the barriers on our side, that mtype reaches from our start
function BarrierTM:isLeft(SEARCH, mtype, spot)
	local STARTS = SEARCH.STARTS
	if not SEARCH.METAL[spot] or not onOurSide(STARTS, spot.x, spot.z, SPOT_SIDE) then
		return false
	end
	local c = square(SEARCH, spot.x, spot.z)
	return c ~= nil and SEARCH.AREA[c] == 1 and self.ai.mapgm:Reachable(mtype, STARTS.x, STARTS.z, spot.x, spot.z)
end

--the metal spots left of the group of MapGM (SPOT_GROUPS) with the spot left closest to our start; on a map without
--groups, that spot alone. nil if no spot is left
function BarrierTM:nextSpots(SEARCH, mtype)
	local mapgm, STARTS = self.ai.mapgm, SEARCH.STARTS
	if not SEARCH.METAL then
		SEARCH.METAL = {} ---@type table<table, boolean> the metal spots of MapGM: its groups have the geos too
		for _, spot in ipairs(mapgm.METALS or {}) do
			SEARCH.METAL[spot] = true
		end
	end
	local GROUPS = mapgm.SPOT_GROUPS or {}
	if #GROUPS == 0 then
		GROUPS = {}
		for n, spot in ipairs(mapgm.METALS or {}) do
			GROUPS[n] = { SPOTS = { spot } }
		end
	end
	local BEST, bestDistance = nil, math.huge
	for _, GROUP in ipairs(GROUPS) do
		for _, spot in ipairs(GROUP.SPOTS) do
			local distance = (spot.x - STARTS.x) ^ 2 + (spot.z - STARTS.z) ^ 2
			if distance < bestDistance and self:isLeft(SEARCH, mtype, spot) then
				BEST, bestDistance = GROUP, distance
			end
		end
	end
	if not BEST then
		return
	end
	local SPOTS = {}
	for _, spot in ipairs(BEST.SPOTS) do
		if self:isLeft(SEARCH, mtype, spot) then
			SPOTS[#SPOTS + 1] = spot
		end
	end
	return SPOTS
end

--the squares within STAGE_STEP of the ones of value get grown: by steps to the 4 neighbours and to the 8 in turn
function BarrierTM:grow(SEARCH, value, grown)
	local AREA, QUEUE, DELTA = SEARCH.AREA, SEARCH.QUEUE, SEARCH.DELTA
	local tail = 0
	for c = 1, SEARCH.n do
		if stampOf(SEARCH, c) == value then
			tail = tail + 1
			QUEUE[tail] = c
		end
	end
	local head = 1
	for step = 1, math.floor(STAGE_STEP / SEARCH.FINE.size) do
		local last = tail
		for k = head, last do
			local c = QUEUE[k]
			for d = 1, step % 2 == 1 and 4 or 8 do
				local b = c + DELTA[d]
				local area = AREA[b]
				if area ~= WALL and math.floor(area / 2) ~= value and math.floor(area / 2) ~= grown then
					stamp(SEARCH, b, grown)
					tail = tail + 1
					QUEUE[tail] = b
				end
			end
		end
		head = last + 1
	end
	for k = tail, 1, -1 do
		QUEUE[k] = nil
	end
end

function BarrierTM:unstamp(SEARCH, value) --the squares of value are crossed again
	for c = 1, SEARCH.n do
		if stampOf(SEARCH, c) == value then
			SEARCH.AREA[c] = SEARCH.AREA[c] % 2
		end
	end
end

-- the cut: Dijkstra on the squares of the box, twice, by the parity of the crossings of the segment between the starts

--the part of the segment from our start to the enemy start where the segment from a to b crosses it, -1 if it does not
local function crossing(SEARCH, ax, az, bx, bz)
	local sx, sz, dx, dz = SEARCH.STARTS.x, SEARCH.STARTS.z, SEARCH.dx, SEARCH.dz
	local sideA = dx * (az - sz) - dz * (ax - sx)
	local sideB = dx * (bz - sz) - dz * (bx - sx)
	if (sideA >= 0) == (sideB >= 0) then
		return -1
	end
	local t = sideA / (sideA - sideB)
	local px, pz = ax + t * (bx - ax), az + t * (bz - az)
	return ((px - sx) * dx + (pz - sz) * dz) / SEARCH.length
end

local function crosses(SEARCH, c, b) --the segment between the middles of the squares c and b crosses the one of the starts
	local ax, az = centre(SEARCH, c)
	local bx, bz = centre(SEARCH, b)
	local part = crossing(SEARCH, ax, az, bx, bz)
	return part >= 0 and part <= 1
end

--INFO of every square of the box: 0 where a path does not go, else 2 if mtype passes there and 1 if not, negative on the
--right of the segment
function BarrierTM:squareInfo(SEARCH)
	local AREA, INFO, W = SEARCH.AREA, SEARCH.INFO, SEARCH.W
	local size, sx, sz, dx, dz = SEARCH.FINE.size, SEARCH.STARTS.x, SEARCH.STARTS.z, SEARCH.dx, SEARCH.dz
	for c = 1, SEARCH.n do
		if AREA[c] == 1 then
			local lx = (c - 1) % W
			local x, z = (SEARCH.x0 + lx + 0.5) * size, (SEARCH.z0 + (c - 1 - lx) / W + 0.5) * size
			local info = passes(SEARCH, c) and 2 or 1
			INFO[c] = dx * (z - sz) - dz * (x - sx) >= 0 and info or -info
		else
			INFO[c] = 0
		end
	end
end

local function stepCost(SEARCH, before, c) --of the step from the square before, nil for none, into the square c
	local info = SEARCH.INFO[c]
	if info == 1 or info == -1 then
		return OBSTACLE
	end
	if not before then
		return STRAIGHT
	end
	local ax, az = squareXZ(SEARCH, c)
	local bx, bz = squareXZ(SEARCH, before)
	return (ax ~= bx and az ~= bz) and DIAGONAL or STRAIGHT
end

--the squares of the narrowest barrier: a line from edge to edge, a ring at its end, or a ring through the segment; and
--true for a ring. nil if none
function BarrierTM:barrier(SEARCH)
	SEARCH.dx, SEARCH.dz = SEARCH.enemyX - SEARCH.STARTS.x, SEARCH.enemyZ - SEARCH.STARTS.z
	SEARCH.length = SEARCH.dx * SEARCH.dx + SEARCH.dz * SEARCH.dz
	if SEARCH.length == 0 then
		return
	end
	self:squareInfo(SEARCH)
	local PATH, cost = self:cut(SEARCH) ---@type integer[]?, number?
	local ring = false
	if PATH then
		PATH, ring, cost = self:ringOf(SEARCH, PATH, cost)
	end
	for _, c in ipairs(self:seamSquares(SEARCH)) do
		local RING, ringCost = self:cut(SEARCH, c, cost)
		if RING then
			RING[#RING] = nil --the square c, the first and the last
			PATH, ring, cost = RING, true, ringCost
		end
	end
	return PATH, ring
end

--the squares of the segment between the starts where a ring is looked for: the first one a path crosses, and the ones
--where it enters an obstacle
function BarrierTM:seamSquares(SEARCH)
	local LIST, INFO, STARTS = {}, SEARCH.INFO, SEARCH.STARTS
	local steps = math.ceil(2 * math.sqrt(SEARCH.length) / SEARCH.FINE.size)
	local before = nil ---@type boolean? the square before is passable; nil if a path does not cross it
	for k = 0, steps do
		local c = square(SEARCH, STARTS.x + k / steps * SEARCH.dx, STARTS.z + k / steps * SEARCH.dz)
		local info = c and INFO[c] or 0
		if info ~= 0 then
			local passable = info == 2 or info == -2
			if (before == nil or (before and not passable)) and LIST[#LIST] ~= c then
				LIST[#LIST + 1] = c
				if #LIST == RING_TRIES then
					return LIST
				end
			end
			before = passable
		else
			before = nil
		end
	end
	return LIST
end

--Dijkstra: the squares of the box of the narrowest line from an edge of the map to an edge that closes our start off
--the enemy start, from the end to the start, and its cost; or, from a square, of the narrowest ring through it that
--costs less than most. nil if none
function BarrierTM:cut(SEARCH, from, most)
	local VAL, INFO, n, W = SEARCH.VAL, SEARCH.INFO, SEARCH.n, SEARCH.W
	for node = 1, 2 * n do
		VAL[node] = UNSEEN
	end
	local RING, DELTA = SEARCH.BUCKETS, SEARCH.DELTA
	for k = 1, BUCKETS do
		RING[k].n = 0
	end
	--the edges of the map, in the box; none for a ring
	local firstX, firstZ = -SEARCH.x0, -SEARCH.z0
	local lastX, lastZ = SEARCH.FINE.sideX - 1 - SEARCH.x0, SEARCH.FINE.sideZ - 1 - SEARCH.z0
	if from then
		firstX, firstZ, lastX, lastZ = -2, -2, -2, -2
	end
	local pending = 0 ---@type number
	for c = from or 1, from or n do
		local info = INFO[c]
		local lx, lz = squareXZ(SEARCH, c)
		if info ~= 0 and (c == from or lx == firstX or lz == firstZ or lx == lastX or lz == lastZ) then
			local distance = stepCost(SEARCH, nil, c)
			VAL[c] = distance * SHIFT + SOURCE
			local BUCKET = RING[distance % BUCKETS + 1]
			BUCKET.n = BUCKET.n + 1
			BUCKET[BUCKET.n] = c
			pending = pending + 1
		end
	end
	local target = from and from + n or -1
	local distance = 0
	while pending > 0 and distance < (most or UNSEEN) do
		--every step costs 1 at least: nothing is added to the bucket being read
		local BUCKET = RING[distance % BUCKETS + 1]
		local here = distance * SHIFT
		for k = 1, BUCKET.n do
			local node = BUCKET[k]
			local value = VAL[node]
			if value >= here and value < here + SHIFT then
				local odd = node > n
				local c = odd and node - n or node
				local lx = (c - 1) % W
				local lz = (c - 1 - lx) / W
				if node == target or (odd and (lx == firstX or lz == firstZ or lx == lastX or lz == lastZ)) then
					return self:pathTo(SEARCH, node), distance
				end
				local left = INFO[c] > 0
				for d = 1, 8 do
					--the squares around the box have INFO 0: no square of the box is out of it
					local b = c + DELTA[d]
					local info = INFO[b]
					if info ~= 0 then
						local nextOdd = odd
						if (info > 0) ~= left and crosses(SEARCH, c, b) then
							nextOdd = not odd
						end
						local nextDistance = distance + ((info == 1 or info == -1) and OBSTACLE or COST[d])
						local nextNode = nextOdd and b + n or b
						local nextValue = nextDistance * SHIFT
						--a shorter distance: the direction is less than SHIFT
						if nextValue + SHIFT - 1 < VAL[nextNode] then
							VAL[nextNode] = nextValue + d - 1
							local NEXT = RING[nextDistance % BUCKETS + 1]
							NEXT.n = NEXT.n + 1
							NEXT[NEXT.n] = nextNode
							pending = pending + 1
						end
					end
				end
			end
		end
		pending = pending - BUCKET.n
		BUCKET.n = 0
		distance = distance + 1
	end
end

function BarrierTM:pathTo(SEARCH, node) --the squares from node back to its source
	local VAL, n = SEARCH.VAL, SEARCH.n
	local PATH = {}
	while true do
		local odd = node > n
		local c = odd and node - n or node
		PATH[#PATH + 1] = c
		local direction = VAL[node] % SHIFT
		if direction == SOURCE then
			return PATH
		end
		local before = c - SEARCH.DELTA[direction + 1]
		node = (odd ~= crosses(SEARCH, before, c)) and before + n or before
	end
end

-- a ring: the path goes from the edge to a ring and back the same way, and the ring alone costs less

--the squares strictly between a and b, by straight and diagonal steps, in OUT from first
local function between(SEARCH, a, b, OUT, first)
	local ax, az = squareXZ(SEARCH, a)
	local bx, bz = squareXZ(SEARCH, b)
	local steps = math.max(math.abs(bx - ax), math.abs(bz - az))
	for k = 1, steps - 1 do
		local x = ax + math.floor((bx - ax) * k / steps + 0.5)
		local z = az + math.floor((bz - az) * k / steps + 0.5)
		OUT[first + k - 1] = z * SEARCH.W + x + 1
	end
	return steps - 1
end

--the cost of closing a ring from the square j of the path to the square i, and the parity of the crossings of the
--closing; nil if it crosses a square where a path does not go
function BarrierTM:closing(SEARCH, a, b, SQUARES)
	local count = between(SEARCH, a, b, SQUARES, 1)
	local cost, before = 0, a
	for k = 1, count + 1 do
		local c = k <= count and SQUARES[k] or b
		if SEARCH.INFO[c] == 0 then
			return
		end
		cost = cost + stepCost(SEARCH, before, c)
		before = c
	end
	return cost, crosses(SEARCH, a, b) and 1 or 0
end

--PATH, false and cost; or the ring in it and the squares that close it, true and its cost, if the ring closes our start
--off too and costs less
function BarrierTM:ringOf(SEARCH, PATH, cost)
	local length, W = #PATH, SEARCH.W
	local PARITY, COSTS, AT = { 0 }, { stepCost(SEARCH, nil, PATH[1]) }, {} ---@type table<integer, integer>, table<integer, number>, table<number, integer[]>
	for k = 2, length do
		PARITY[k] = (PARITY[k - 1] + (crosses(SEARCH, PATH[k - 1], PATH[k]) and 1 or 0)) % 2
		COSTS[k] = COSTS[k - 1] + stepCost(SEARCH, PATH[k - 1], PATH[k])
	end
	for k = 1, length do
		AT[PATH[k]] = AT[PATH[k]] or {}
		AT[PATH[k]][#AT[PATH[k]] + 1] = k
	end
	local best, first, last = cost, nil, nil ---@type number, integer?, integer?
	local SQUARES = {}
	for j = LEAST_RING + 1, length do
		local lx, lz = squareXZ(SEARCH, PATH[j])
		for dz = -GAP, GAP do
			for dx = -GAP, GAP do
				local x, z = lx + dx, lz + dz
				local LIST = x >= 0 and x < W and z >= 0 and z < SEARCH.H and AT[z * W + x + 1]
				for _, i in ipairs(LIST or {}) do
					if i < j - LEAST_RING and COSTS[j] - COSTS[i] < best then
						local cost, parity = self:closing(SEARCH, PATH[j], PATH[i], SQUARES)
						if cost and (PARITY[j] - PARITY[i] + parity) % 2 == 1 and COSTS[j] - COSTS[i] + cost < best then
							best, first, last = COSTS[j] - COSTS[i] + cost, i, j
						end
					end
				end
			end
		end
	end
	if not first then
		return PATH, false, cost
	end
	local RING = {}
	for k = first, last do
		RING[#RING + 1] = PATH[k]
	end
	between(SEARCH, PATH[last], PATH[first], RING, #RING + 1)
	return RING, true, best
end

-- a barrier: its chokes, and what it closes in

function BarrierTM:newBarrier(SEARCH, PATH, ring, mtype, stage)
	local BARRIER = { stage = stage, mtype = mtype, enemy = SEARCH.enemy, ring = ring }
	BARRIER.CHOKES, BARRIER.lane, BARRIER.METALS, BARRIER.LINE, BARRIER.cracks = {}, 0, {}, {}, 0
	local length = #PATH
	if ring then --from an obstacle, if any: no choke is cut in two
		for k = 1, length do
			if not passes(SEARCH, PATH[k]) then
				local ROTATED = {}
				for m = 1, length do
					ROTATED[m] = PATH[(k + m - 2) % length + 1]
				end
				PATH = ROTATED
				break
			end
		end
	end
	local size = SEARCH.FINE.size
	local first, width = nil, 0 ---@type integer?, number the first square of the choke being read, its width so far
	for k = 1, length + 1 do
		local c = PATH[k]
		if c and passes(SEARCH, c) then
			local before = PATH[k - 1] or (ring and PATH[length])
			--the step from an obstacle counts straight, as the step into an obstacle costs the same either way
			local diagonal = first and stepCost(SEARCH, before, c) == DIAGONAL
			first = first or k
			width = width + size * (diagonal and math.sqrt(2) or 1)
		elseif first then
			self:addChoke(SEARCH, BARRIER, PATH, ring, first, k - 1, width)
			first, width = nil, 0
		end
		if c and ((k - 1) % DRAW_STEP == 0 or k == length) then
			local x, z = centre(SEARCH, c)
			BARRIER.LINE[#BARRIER.LINE + 1], BARRIER.LINE[#BARRIER.LINE + 2] = x, z
		end
	end
	if ring then
		BARRIER.LINE[#BARRIER.LINE + 1], BARRIER.LINE[#BARRIER.LINE + 2] = BARRIER.LINE[1], BARRIER.LINE[2]
	end
	return BARRIER
end

--the passable squares from first to last of PATH: the ends are the obstacles on their sides, or the edge of the map
function BarrierTM:addChoke(SEARCH, BARRIER, PATH, ring, first, last, width)
	local length = #PATH
	local before = first > 1 and first - 1 or (ring and length or first)
	local after = last < length and last + 1 or (ring and 1 or last)
	local x1, z1 = centre(SEARCH, PATH[before])
	local x2, z2 = centre(SEARCH, PATH[after])
	local ax, az = centre(SEARCH, PATH[first])
	local bx, bz = centre(SEARCH, PATH[last])
	if width < LEAST_CHOKE then
		BARRIER.cracks = BARRIER.cracks + 1
		return
	end
	local x, z = (ax + bx) / 2, (az + bz) / 2
	local _, place = closest(SEARCH.STARTS.ENEMIES, x, z)
	local enemy = SEARCH.STARTS.TEAMS[place]
	local CHOKE = { x = x, z = z, width = width, enemy = enemy, x1 = x1, z1 = z1, x2 = x2, z2 = z2 }
	CHOKE.sector = Spring.GetTeamAllyTeamID(enemy)
	BARRIER.CHOKES[#BARRIER.CHOKES + 1] = CHOKE
	BARRIER.lane = BARRIER.lane + width
end

--fill the squares on the side of our start of the barrier with value: its area, its metal spots, the stage of the cells
function BarrierTM:closeIn(SEARCH, PATH, BARRIER, value)
	local AREA, QUEUE, DELTA = SEARCH.AREA, SEARCH.QUEUE, SEARCH.DELTA
	for _, c in ipairs(PATH) do
		AREA[c] = WALL
	end
	--the first and last columns and rows of the box that are not on the edge of the map, -1 for none
	local firstX, firstZ = SEARCH.x0 + 1 > 0 and 1 or -1, SEARCH.z0 + 1 > 0 and 1 or -1
	local lastX = SEARCH.x0 + SEARCH.W - 2 < SEARCH.FINE.sideX - 1 and SEARCH.W - 2 or -1
	local lastZ = SEARCH.z0 + SEARCH.H - 2 < SEARCH.FINE.sideZ - 1 and SEARCH.H - 2 or -1
	local count, open = 0, false
	local start = square(SEARCH, SEARCH.STARTS.x, SEARCH.STARTS.z) ---@cast start integer the start is on our side
	stamp(SEARCH, start, value)
	QUEUE[1] = start
	local head, tail = 1, 1
	while head <= tail do
		local c = QUEUE[head]
		head = head + 1
		count = count + 1
		local lx, lz = squareXZ(SEARCH, c)
		open = open or lx == firstX or lz == firstZ or lx == lastX or lz == lastZ
		for d = 1, 4 do
			local b = c + DELTA[d]
			local area = AREA[b]
			if area ~= WALL and math.floor(area / 2) ~= value then
				stamp(SEARCH, b, value)
				tail = tail + 1
				QUEUE[tail] = b
			end
		end
	end
	for k = tail, 1, -1 do
		QUEUE[k] = nil
	end
	for _, c in ipairs(PATH) do
		AREA[c] = 1
	end
	BARRIER.area = count * (SEARCH.FINE.size / self.ai.gridgm.gridSize) ^ 2
	BARRIER.open = open
	self:closedIn(SEARCH, BARRIER, value)
end

local function inside(SEARCH, x, z, value) --the square at x, z is in the area of the barrier just filled with value
	local c = square(SEARCH, x, z)
	return c ~= nil and stampOf(SEARCH, c) == value
end

function BarrierTM:closedIn(SEARCH, BARRIER, value) --its metal spots and the enemy starts, and the stage of the cells
	for n, spot in ipairs(self.ai.mapgm.METALS or {}) do
		if inside(SEARCH, spot.x, spot.z, value) then
			BARRIER.METALS[#BARRIER.METALS + 1] = n
		end
	end
	BARRIER.leaks = {}
	local STARTS = SEARCH.STARTS
	for k = 1, #STARTS.TEAMS do
		if inside(SEARCH, STARTS.ENEMIES[2 * k - 1], STARTS.ENEMIES[2 * k], value) then
			BARRIER.leaks[#BARRIER.leaks + 1] = STARTS.TEAMS[k]
		end
	end
	local grid, STAGE = self.ai.gridgm, self.STAGE[BARRIER.mtype]
	for i = 1, grid.gridArea do
		local POS = grid.CELLS[i].POS
		if STAGE:Get(i) == 0 and inside(SEARCH, POS.x, POS.z, value) then
			STAGE:Set(i, BARRIER.stage)
		end
	end
end

function BarrierTM:writeStats(BARRIER)
	if not STATS then
		return
	end
	local WIDTHS = {}
	for k, CHOKE in ipairs(BARRIER.CHOKES) do
		WIDTHS[k] = string.format("%d@%d,%d/%d", CHOKE.width, CHOKE.x, CHOKE.z, CHOKE.sector)
	end
	local FORMAT = "[SGO barrier] team=%d mtype=%s stage=%d enemy=%d ring=%s chokes=%d cracks=%d lane=%d metals=%d"
		.. " area=%.1f leaks=%d open=%s %s"
	Spring.Echo(
		string.format(
			FORMAT,
			self.teamId,
			BARRIER.mtype,
			BARRIER.stage,
			BARRIER.enemy,
			tostring(BARRIER.ring),
			#BARRIER.CHOKES,
			BARRIER.cracks,
			BARRIER.lane,
			#BARRIER.METALS,
			BARRIER.area,
			#BARRIER.leaks,
			tostring(BARRIER.open),
			table.concat(WIDTHS, " ")
		)
	)
end

-- debug drawing

local COLOURS = Toolbox.COLOURS

--the barriers of drawMtype: their line through the obstacles, and every choke from end to end with its width
function BarrierTM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	for _, BARRIER in ipairs(self.BARRIERS[self.drawMtype] or {}) do
		local colour = COLOURS[STAGE_COLOURS[(BARRIER.stage - 1) % #STAGE_COLOURS + 1]]
		local LINE = BARRIER.LINE
		for k = 1, #LINE - 3, 2 do
			local from, to = { x = LINE[k], z = LINE[k + 1] }, { x = LINE[k + 2], z = LINE[k + 3] }
			self.map:DrawLine(from, to, colour, nil, false, CHANNEL)
		end
		for _, CHOKE in ipairs(BARRIER.CHOKES) do
			local label = string.format("%d", CHOKE.width)
			local from, to = { x = CHOKE.x1, z = CHOKE.z1 }, { x = CHOKE.x2, z = CHOKE.z2 }
			self.map:DrawLine(from, to, colour, label, false, CHANNEL)
			self.map:DrawCircle(
				{ x = CHOKE.x, z = CHOKE.z },
				math.max(16, CHOKE.width / 2),
				colour,
				nil,
				false,
				CHANNEL
			)
		end
	end
end
