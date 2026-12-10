PathGM = class(Module) --the shortest paths on the cells: from some cells to all the others, and from a point to another

--the length of a step between two cells, straight and diagonal: integers, 17 / 12 is the root of 2 but for 2 parts in 1000
local STRAIGHT, DIAGONAL = 12, 17
local FAR = 16777215 --CAUTION: the engine's numbers are floats, integers are exact up to 2^24
local SQUARE = Game.squareSize --elmos: the squares where the engine tells whether a unit can go
local MARGIN = 3 --@tune 2 6 squares a waypoint keeps from the ends of a stretch of a portal, if the stretch has room
local PASSES = 4 --@tune 2 8 times the points on the portals are pulled, one way and the other
local TURN = 32 --@tune 16 64 elmos a path of turns only may stay away from the waypoints it leaves out

function PathGM:Name()
	return "PathGM"
end

function PathGM:internalName()
	return "pathgm"
end

function PathGM:Scope()
	return "global"
end

--the tables of a search are made here and used again by every search: DISTANCE, FROM and ORDER are what the others read
function PathGM:Init()
	self.DebugEnabled = false ---@type boolean
	local grid = self.ai.gridgm
	self.sideZ = grid.gridSideZ ---@type integer a step of this many indexes is a straight one on X
	self.DISTANCE = {} ---@type table<integer, number> index -> the length of the path from the sources, FAR if there is none
	self.FROM = {} ---@type table<integer, integer> index -> the cell before in the path, 0 in the sources
	self.ORDER = {} ---@type table<integer, integer> the cells reached by Dijkstra, the closest first
	self.ESTIMATE = {} ---@type table<integer, number> index -> what A* reckons is left to the end, for the cells it reached
	self.TOUCHED = {} ---@type table<integer, integer> the cells with a distance, back to FAR at the next search
	self.touched = 0 ---@type integer how many
	--the cells to look at by their distance (Dijkstra) or their distance and estimate (A*), in a circle of ring buckets
	self.BUCKETS, self.COUNTS = {}, {} ---@type table<number, table<integer, integer>>, table<number, integer>
	self.ring = 0 ---@type integer
	local nodes = grid.gridArea --the most nodes of a search: cells, or the parts of a class
	for _, CLASS in pairs(self.ai.mapgm and self.ai.mapgm.CLASSES or {}) do
		nodes = math.max(nodes, CLASS.nodes or 0)
	end
	for i = 1, nodes do
		self.DISTANCE[i], self.FROM[i], self.ESTIMATE[i] = FAR, 0, 0
	end
	self.CHAIN = {} ---@type integer[] the parts of a path, from its start
	--the portals of a path, in a row: whether the border runs along Z, where it is in elmos, the step across it (1 or
	---1), the squares before it on the other axis, its stretches, and the point pulled on it
	self.ALONG_Z, self.AT, self.SIGN, self.BASE, self.STRETCHES = {}, {}, {}, {}, {}
	self.XS, self.ZS = {}, {} ---@type number[], number[]
	self.ENTRY = {} ---@type integer[] place in CHAIN -> the portal that enters its cell
	self.LABS = {} ---@type number[] the footprints of the labs: x1, z1, x2, z2 in a row
	self.labs = 0 ---@type number
	self:factoryDefs()
end

-- the searches

--no step is longer than ring - 1, and the buckets are empty: the ones of a search that stopped at its end are not
---@param ring integer
function PathGM:reset(ring)
	local DISTANCE, TOUCHED = self.DISTANCE, self.TOUCHED
	for k = 1, self.touched do
		DISTANCE[TOUCHED[k]] = FAR
	end
	self.touched = 0
	for slot = self.ring, ring - 1 do
		self.BUCKETS[slot] = {}
	end
	if ring > self.ring then
		self.ring = ring
	end
	for slot = 0, self.ring - 1 do
		self.COUNTS[slot] = 0
	end
end

function PathGM:push(i, key, distance, from) --in the bucket of key, with its distance and the cell before
	local slot = key % self.ring
	local count = self.COUNTS[slot] + 1
	self.COUNTS[slot] = count
	self.BUCKETS[slot][count] = i
	if self.DISTANCE[i] == FAR then
		local touched = self.touched + 1
		self.touched = touched
		self.TOUCHED[touched] = i
	end
	self.DISTANCE[i], self.FROM[i] = distance, from
end

--the shortest paths from the cells SOURCES to all the others, on the steps of LINKS (index -> the cells one step from it),
--with COSTS (a dense layer of integers from 0, nil for none) added to every step into a cell; of two paths as long, the
--one by the lowest index. How many cells it reached: they are the first ones of ORDER
function PathGM:Dijkstra(LINKS, SOURCES, COSTS)
	local VALUES = COSTS and COSTS.VALUES
	self:reset(DIAGONAL + 1 + (COSTS and COSTS:Max() or 0))
	for _, i in ipairs(SOURCES) do
		if self.DISTANCE[i] == FAR then --a source can be there twice
			self:push(i, 0, 0, 0)
		end
	end
	local n, distance, empty = 0, 0, 0
	while empty < self.ring do --after as many empty buckets in a row there is nothing: no step is longer
		local before = n
		n = self:lookBucket(LINKS, distance, n, VALUES)
		empty = n > before and 0 or empty + 1
		distance = distance + 1
	end
	return n
end

function PathGM:lookBucket(LINKS, distance, n, COSTS) --the cells at this distance, in order after the n-th; return the last
	local slot = distance % self.ring
	local bucket, count = self.BUCKETS[slot], self.COUNTS[slot]
	local DISTANCE, ORDER = self.DISTANCE, self.ORDER
	self.COUNTS[slot] = 0
	for k = 1, count do
		local i = bucket[k]
		if DISTANCE[i] == distance then --not if a shorter path was found after
			n = n + 1
			ORDER[n] = i
			self:relax(i, LINKS[i], distance, COSTS)
		end
	end
	return n
end

--a step of j - i indexes is straight if it is 1 or sideZ: the cells are next to each other
function PathGM:relax(i, list, distance, COSTS)
	local DISTANCE, FROM, sideZ = self.DISTANCE, self.FROM, self.sideZ
	for k = 1, #list do
		local j = list[k]
		local step = j - i
		local straight = step == 1 or step == -1 or step == sideZ or step == -sideZ
		local next = distance + (straight and STRAIGHT or DIAGONAL) + (COSTS and COSTS[j] or 0)
		if next < DISTANCE[j] then
			self:push(j, next, next, i)
		elseif next == DISTANCE[j] and i < FROM[j] then --of two paths as long, the one by the lowest index
			FROM[j] = i
		end
	end
end

--the shortest path from the node from to the node to on the steps of NEAR (node -> the nodes one step from it), with
--COSTS as Dijkstra: its length, nil if there is none. CELL gives the cell of every node, nil if the nodes are cells;
--no step stays in a cell. FROM gives its nodes back from to.
--The estimate is the path on a grid with no walls: never longer than the true one, and it changes by no more than a step
--at a step. So a node is done when it leaves its bucket, and from a node to the next one distance and estimate together
--grow by two steps and the cost at most: the buckets of the circle
---@return number?
function PathGM:AStar(NEAR, from, to, COSTS, CELL)
	local VALUES = COSTS and COSTS.VALUES
	self:reset(2 * DIAGONAL + 1 + (COSTS and COSTS:Max() or 0))
	self.endX, self.endZ = self.ai.gridgm:IndexToGrid(CELL and CELL[to] or to)
	local estimate = self:estimate(CELL and CELL[from] or from)
	self.ESTIMATE[from] = estimate
	self:push(from, estimate, 0, 0)
	local key, empty, ring, COUNTS = estimate, 0, self.ring, self.COUNTS
	while empty < ring do
		local slot = key % ring
		local done = COUNTS[slot] > 0 and self:lookStar(NEAR, key, to, VALUES, CELL) or 0
		if done < 0 then
			return self.DISTANCE[to]
		end
		empty = done > 0 and 0 or empty + 1
		key = key + 1
	end
end

function PathGM:estimate(i) --of the path from the cell i to the end of A*
	local X, Z = self.ai.gridgm:IndexToGrid(i)
	local dX, dZ = math.abs(X - self.endX), math.abs(Z - self.endZ)
	return STRAIGHT * math.max(dX, dZ) + (DIAGONAL - STRAIGHT) * math.min(dX, dZ)
end

--the nodes with this distance and estimate, the ones that come in meanwhile too: how many, -1 when it is the end
function PathGM:lookStar(NEAR, key, to, COSTS, CELL)
	local slot = key % self.ring
	local bucket, COUNTS = self.BUCKETS[slot], self.COUNTS
	local DISTANCE, ESTIMATE = self.DISTANCE, self.ESTIMATE
	local done, k = 0, 1
	while k <= COUNTS[slot] do
		local i = bucket[k]
		if DISTANCE[i] + ESTIMATE[i] == key then --not if a shorter path was found after
			if i == to then
				return -1
			end
			done = done + 1
			self:relaxStar(NEAR[i], i, COSTS, CELL)
		end
		k = k + 1
	end
	COUNTS[slot] = 0
	return done
end

function PathGM:relaxStar(near, i, COSTS, CELL)
	local DISTANCE, FROM, ESTIMATE, sideZ = self.DISTANCE, self.FROM, self.ESTIMATE, self.sideZ
	local distance = DISTANCE[i]
	local cell = CELL and CELL[i] or i
	for k = 1, #near do
		local j = near[k]
		local nextCell = CELL and CELL[j] or j
		local step = nextCell - cell
		local straight = step == 1 or step == -1 or step == sideZ or step == -sideZ
		local next = distance + (straight and STRAIGHT or DIAGONAL) + (COSTS and COSTS[nextCell] or 0)
		local before = DISTANCE[j]
		if next < before then
			if before == FAR then
				ESTIMATE[j] = self:estimate(nextCell)
			end
			self:push(j, next + ESTIMATE[j], next, i)
		elseif next == before and i < FROM[j] then --of two paths as long, the one by the lowest index
			FROM[j] = i
		end
	end
end

-- the paths between two points

--the path of mtype for a unit of the ally team allyId, from x1, z1 to x2, z2, on the shortest path of parts of cells (see MapGM), with COSTS as Dijkstra:
--in OUT x and z of a waypoint for every cell after the first one, in a row, the last at x2, z2; the waypoint of a cell
--is a square on the border where the path enters it, close to the straight line. With turnsOnly only the waypoints
--where the path turns, and the last. A waypoint on the footprint of a lab of the alliance, widened by half (see
--NearestFree), goes to a free square of its cell. How many; 0 if the two points are not on the same component. Air
--goes straight
function PathGM:Path(mtype, allyId, x1, z1, x2, z2, OUT, COSTS, turnsOnly, half)
	local mapgm = self.ai.mapgm
	local CLASS = mapgm.CLASSES[mtype]
	local count = 0 ---@type number
	local c = mapgm:ComponentAt(mtype, x1, z1)
	if c == 0 or c ~= mapgm:ComponentAt(mtype, x2, z2) then
		count = 0
	elseif CLASS.everywhere then
		count = self:straight(x1, z1, x2, z2, OUT)
	else
		local from, to = mapgm:PartAt(mtype, x1, z1), mapgm:PartAt(mtype, x2, z2)
		if self:AStar(CLASS.NEAR, from, to, COSTS, CLASS.CELL) then --always, on a component
			local length = self:chain(from, to)
			local portals = self:findPortals(CLASS, length)
			self:pull(portals, x1, z1, x2, z2)
			count = self:waypoints(length, x2, z2, OUT)
		end
	end
	if count > 0 then
		if turnsOnly then
			count = self:keepTurns(x1, z1, count, OUT)
		end
		if not CLASS.everywhere then
			self:leaveLabs(mtype, allyId, c, count, OUT, half)
		end
	end
	for k = #OUT, 2 * count + 1, -1 do
		OUT[k] = nil
	end
	return count
end

function PathGM:chain(from, to) --the nodes of the last path in CHAIN, from from to to; how many
	local FROM, CHAIN = self.FROM, self.CHAIN
	local length = 1
	local node = to
	while node ~= from do
		node = FROM[node]
		length = length + 1
	end
	node = to
	for k = length, 1, -1 do
		CHAIN[k] = node
		node = FROM[node]
	end
	return length
end

function PathGM:findPortals(CLASS, length) --the portals between the parts of CHAIN, two for a diagonal step; how many
	local CHAIN, PORTALS = self.CHAIN, CLASS.PORTALS
	local n = 0
	for k = 2, length do
		local a, b = CHAIN[k - 1], CHAIN[k]
		if not PORTALS[a][b] then
			local side = self:sideOf(CLASS, a, b)
			n = n + 1
			self:setPortal(CLASS, n, a, side)
			a = side
		end
		n = n + 1
		self:setPortal(CLASS, n, a, b)
		self.ENTRY[k] = n
	end
	return n
end

function PathGM:sideOf(CLASS, a, b) --a part with a portal to both a and b, diagonal to each other
	local PORTALS = CLASS.PORTALS
	for _, side in ipairs(CLASS.NEAR[a]) do
		if PORTALS[a][side] and PORTALS[side][b] then
			return side
		end
	end
	error("no part between two diagonal ones")
end

function PathGM:setPortal(CLASS, n, a, b) --the portal n, from the part a to the part b of a cell next on X or Z
	local grid = self.ai.gridgm
	local X, Z = grid:IndexToGrid(CLASS.CELL[a])
	local nextX, nextZ = grid:IndexToGrid(CLASS.CELL[b])
	local alongZ = X ~= nextX
	self.ALONG_Z[n] = alongZ
	self.AT[n] = (alongZ and math.max(X, nextX) - 1 or math.max(Z, nextZ) - 1) * grid.gridSize
	self.SIGN[n] = alongZ and nextX - X or nextZ - Z
	self.BASE[n] = ((alongZ and Z or X) - 1) * grid.gridSize / SQUARE
	self.STRETCHES[n] = CLASS.PORTALS[a][b]
end

--the points on the n portals: from the middle of their widest stretch, then every one in turn closest to the line
--between the ones before and after it
function PathGM:pull(n, x1, z1, x2, z2)
	local XS, ZS = self.XS, self.ZS
	for k = 1, n do
		local STRETCH = self.STRETCHES[k] --[[@as integer[] ]]
		local first = STRETCH[1] --[[@as integer]]
		local last = STRETCH[2] --[[@as integer]]
		for m = 3, #STRETCH, 2 do
			local from = STRETCH[m] --[[@as integer]]
			local to = STRETCH[m + 1] --[[@as integer]]
			if to - from > last - first then
				first, last = from, to
			end
		end
		local along = (self.BASE[k] + (first + last + 1) / 2) * SQUARE
		if self.ALONG_Z[k] then
			XS[k], ZS[k] = self.AT[k], along
		else
			XS[k], ZS[k] = along, self.AT[k]
		end
	end
	for pass = 1, PASSES do
		local first, last, step = 1, n, 1
		if pass % 2 == 0 then
			first, last, step = n, 1, -1
		end
		for k = first, last, step do
			local beforeX, beforeZ = x1, z1
			if k > 1 then
				beforeX, beforeZ = XS[k - 1], ZS[k - 1]
			end
			local afterX, afterZ = x2, z2
			if k < n then
				afterX, afterZ = XS[k + 1], ZS[k + 1]
			end
			if self.ALONG_Z[k] then
				ZS[k] = self:pointOn(k, beforeX, beforeZ, afterX, afterZ)
			else
				XS[k] = self:pointOn(k, beforeZ, beforeX, afterZ, afterX)
			end
		end
	end
end

--where on the portal k, along its border, the line from a to b meets it: p across the border, q along it. In a stretch,
--MARGIN squares from its ends; a stretch with less room counts as farther
function PathGM:pointOn(k, ap, aq, bp, bq)
	local t = 0.5
	if bp ~= ap then
		t = math.max(0, math.min(1, (self.AT[k] - ap) / (bp - ap)))
	end
	local want = aq + (bq - aq) * t
	local STRETCH = self.STRETCHES[k] --[[@as integer[] ]]
	local base = self.BASE[k] --[[@as number]]
	local best, least = want, math.huge
	for m = 1, #STRETCH, 2 do
		local from = STRETCH[m] --[[@as integer]]
		local to = STRETCH[m + 1] --[[@as integer]]
		local low, high = (base + from + 0.5) * SQUARE, (base + to + 0.5) * SQUARE
		local margin = math.min(MARGIN * SQUARE, (high - low) / 2) ---@type number
		local point = math.max(low + margin, math.min(high - margin, want))
		local cost = math.abs(point - want) + 2 * (MARGIN * SQUARE - margin)
		if cost < least then
			best, least = point, cost
		end
	end
	return best
end

--a waypoint for every part of CHAIN after the first, on the square inside its cell at the point pulled on the portal
--that enters it, and the last at x2, z2; how many
function PathGM:waypoints(length, x2, z2, OUT)
	local count = math.max(1, length - 1)
	for k = 1, count - 1 do
		local n = self.ENTRY[k + 1] --[[@as integer]]
		local x = self.XS[n] --[[@as number]]
		local z = self.ZS[n] --[[@as number]]
		local across = self.AT[n] + self.SIGN[n] * SQUARE / 2
		if self.ALONG_Z[n] then
			x, z = across, (math.floor(z / SQUARE) + 0.5) * SQUARE
		else
			x, z = (math.floor(x / SQUARE) + 0.5) * SQUARE, across
		end
		OUT[2 * k - 1], OUT[2 * k] = x, z
	end
	OUT[2 * count - 1], OUT[2 * count] = x2, z2
	return count
end

--keep in OUT only the waypoints needed for the line from one kept to the next to pass within TURN of the ones left out,
--and the last; how many
function PathGM:keepTurns(x1, z1, count, OUT)
	local kept = 0
	local x, z = x1, z1 --the last kept
	local first = 1 --the first after it
	for k = 2, count do
		if not self:isNearLine(OUT, first, k - 1, x, z, OUT[2 * k - 1], OUT[2 * k]) then
			kept = kept + 1
			x, z = OUT[2 * k - 3], OUT[2 * k - 2]
			OUT[2 * kept - 1], OUT[2 * kept] = x, z
			first = k
		end
	end
	kept = kept + 1
	OUT[2 * kept - 1], OUT[2 * kept] = OUT[2 * count - 1], OUT[2 * count]
	return kept
end

function PathGM:isNearLine(OUT, first, last, ax, az, bx, bz) --the waypoints first to last are within TURN of a - b
	local dx, dz = bx - ax, bz - az
	local square = dx * dx + dz * dz
	for k = first, last do
		local px, pz = OUT[2 * k - 1] - ax, OUT[2 * k] - az
		local t = square > 0 and math.max(0, math.min(1, (px * dx + pz * dz) / square)) or 0
		local offX, offZ = px - t * dx, pz - t * dz
		if offX * offX + offZ * offZ > TURN * TURN then
			return false
		end
	end
	return true
end

function PathGM:straight(x1, z1, x2, z2, OUT) --a waypoint for every cell on the line, the last at x2, z2; how many
	local size = self.ai.gridgm.gridSize
	local cells = math.max(
		math.abs(math.floor(x2 / size) - math.floor(x1 / size)),
		math.abs(math.floor(z2 / size) - math.floor(z1 / size))
	)
	local count = math.max(1, cells)
	for k = 1, count do
		OUT[2 * k - 1], OUT[2 * k] = x1 + (x2 - x1) * k / count, z1 + (z2 - z1) * k / count
	end
	return count
end

-- labs: a unit standing on the footprint of a lab is in the way of its production, even where TestMoveOrder says free

function PathGM:factoryDefs() --the unit defs of the labs, and the teams of every alliance
	self.FACTORIES = {} ---@type integer[]
	for defID, unitDef in pairs(UnitDefs) do
		if unitDef.isFactory then
			self.FACTORIES[#self.FACTORIES + 1] = defID
		end
	end
	table.sort(self.FACTORIES)
	local TEAMS = {} ---@type table<integer, integer[]> ally team -> its teams
	for _, teamId in ipairs(Spring.GetTeamList() or {}) do
		local allyId = Spring.GetTeamAllyTeamID(teamId) or -1
		TEAMS[allyId] = TEAMS[allyId] or {}
		table.insert(TEAMS[allyId], teamId)
	end
	self.TEAMS = TEAMS
end

--the footprints of the labs of the teams of allyId in LABS, as they are now, widened by half on every side; the labs of
--the other alliances are not in the way
function PathGM:findLabs(allyId, half)
	local LABS = self.LABS
	local n = 0 ---@type number
	if #self.FACTORIES > 0 then
		for _, teamId in ipairs(self.TEAMS[allyId] or {}) do
			for _, unitID in ipairs(Spring.GetTeamUnitsByDefs(teamId, self.FACTORIES) or {}) do
				n = self:addLab(LABS, n, unitID, half)
			end
		end
	end
	self.labs = n
end

--the footprint of the unit widened by half, after the n in LABS; how many then
---@return number
function PathGM:addLab(LABS, n, unitID, half)
	local x, _, z = Spring.GetUnitPosition(unitID)
	if not x then
		return n
	end
	local unitDef = UnitDefs[Spring.GetUnitDefID(unitID)] ---@type table
	local halfX, halfZ = unitDef.xsize * SQUARE / 2, unitDef.zsize * SQUARE / 2
	if (Spring.GetUnitBuildFacing(unitID) or 0) % 2 == 1 then --facing east or west
		halfX, halfZ = halfZ, halfX
	end
	halfX, halfZ = halfX + half, halfZ + half
	local k = 4 * n
	LABS[k + 1], LABS[k + 2], LABS[k + 3], LABS[k + 4] = x - halfX, z - halfZ, x + halfX, z + halfZ
	return n + 1
end

function PathGM:onLab(x, z) --true if x, z is on one of the widened footprints of findLabs
	local LABS = self.LABS
	for k = 1, 4 * self.labs, 4 do
		if x >= LABS[k] and z >= LABS[k + 1] and x < LABS[k + 2] and z < LABS[k + 3] then
			return true
		end
	end
	return false
end

--the waypoints of OUT on a lab go to the closest free square of c in their cell, if there is one
function PathGM:leaveLabs(mtype, allyId, c, count, OUT, half)
	self:findLabs(allyId, half or 0)
	if self.labs == 0 then
		return
	end
	local size = self.ai.gridgm.gridSize
	local CLASS = self.ai.mapgm.CLASSES[mtype]
	for k = 1, count do
		local x, z = OUT[2 * k - 1], OUT[2 * k]
		if self:onLab(x, z) then
			local left, top = math.floor(x / size) * size, math.floor(z / size) * size
			local freeX, freeZ = self:search(CLASS, x, z, c, 2 * size, left, top, left + size, top + size)
			if freeX then
				OUT[2 * k - 1], OUT[2 * k] = freeX, freeZ
			end
		end
	end
end

--x, z of the point closest to x, z on a square of the component c (of any if nil) where nothing stands in the way of
--mtype, as Spring.TestMoveOrder tells with the terrain and the objects at the centre of the square, and off the
--footprint of every lab of the ally team allyId widened by half elmos (half a footprint of the unit that moves, 0 if
--nil; see HalfFootprint) on every side, those of the others are free to tread: x, z themselves if their square is so, or
--the centre of the closest square, by the squares, no farther than reach elmos; nil if none
function PathGM:NearestFree(mtype, allyId, x, z, c, reach, half)
	local CLASS = self.ai.mapgm.CLASSES[mtype]
	if not CLASS then
		return
	end
	self:findLabs(allyId, half or 0)
	return self:search(CLASS, x, z, c, reach, 0, 0, math.huge, math.huge)
end

--NearestFree with the labs already found, only on the squares with the centre in left, top, right, bottom
function PathGM:search(CLASS, x, z, c, reach, left, top, right, bottom)
	if x >= left and z >= top and x < right and z < bottom and self:isFree(CLASS, x, z, c) then
		return x, z
	end
	local qx, qz = math.floor(x / SQUARE), math.floor(z / SQUARE)
	local rings = math.floor(reach / SQUARE)
	local most = (reach / SQUARE) ^ 2
	local bestX, bestZ, least = nil, nil, math.huge ---@type number?, number?, number
	for ring = 1, rings do
		for dZ = -ring, ring do
			local edge = dZ == -ring or dZ == ring
			local dX = -ring
			while dX <= ring do
				local distance = dX * dX + dZ * dZ
				local centreX, centreZ = (qx + dX + 0.5) * SQUARE, (qz + dZ + 0.5) * SQUARE
				local inside = centreX >= left and centreZ >= top and centreX < right and centreZ < bottom
				if inside and distance < least and distance <= most and self:isFree(CLASS, centreX, centreZ, c) then
					bestX, bestZ, least = centreX, centreZ, distance
				end
				dX = edge and dX + 1 or dX + 2 * ring
			end
		end
		if least <= (ring + 1) ^ 2 then --a square of the next rings is farther
			break
		end
	end
	return bestX, bestZ
end

function PathGM:isFree(CLASS, x, z, c)
	local component = self.ai.mapgm:ComponentAt(CLASS.mtype, x, z)
	if component == 0 or c and component ~= c or self:onLab(x, z) then
		return false
	elseif CLASS.everywhere then
		return true
	end
	return Spring.TestMoveOrder(CLASS.defID, x, Spring.GetGroundHeight(x, z), z, nil, nil, nil, true, true, true)
end

function PathGM:HalfFootprint(unitDefID) --elmos, half of the larger side of the footprint of the unit def
	local unitDef = UnitDefs[unitDefID]
	return unitDef and math.max(unitDef.xsize, unitDef.zsize) * SQUARE / 2 or 0
end
