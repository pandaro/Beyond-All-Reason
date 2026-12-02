PathGM = class(Module) --the shortest paths on the cells: from some cells to all the others, and from a point to another

--the length of a step between two cells, straight and diagonal: integers, 17 / 12 is the root of 2 but for 2 parts in 1000
local STRAIGHT, DIAGONAL = 12, 17
local FAR = 16777215 --CAUTION: the engine's numbers are floats, integers are exact up to 2^24
local SQUARE = Game.squareSize --elmos: the squares where the engine tells whether a unit can go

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
	for i = 1, grid.gridArea do
		self.DISTANCE[i], self.FROM[i], self.ESTIMATE[i] = FAR, 0, 0
	end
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

--the shortest path from the cell from to the cell to on the cells of the component c of mtype, steps where MapGM links
--two cells by c, with COSTS as Dijkstra: its length, nil if there is none. FROM gives its cells back from to.
--The estimate is the path on a grid with no walls: never longer than the true one, and it changes by no more than a step
--at a step. So a cell is done when it leaves its bucket, and from a cell to the next one distance and estimate together
--grow by two steps and the cost at most: the buckets of the circle
---@return number?
function PathGM:AStar(mtype, from, to, c, COSTS)
	local VALUES = COSTS and COSTS.VALUES
	self:reset(2 * DIAGONAL + 1 + (COSTS and COSTS:Max() or 0))
	self.endX, self.endZ = self.ai.gridgm:IndexToGrid(to)
	local estimate = self:estimate(from)
	self.ESTIMATE[from] = estimate
	self:push(from, estimate, 0, 0)
	local key, empty, ring, COUNTS = estimate, 0, self.ring, self.COUNTS
	while empty < ring do
		local slot = key % ring
		local done = COUNTS[slot] > 0 and self:lookStar(mtype, c, key, to, VALUES) or 0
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

--the cells with this distance and estimate, the ones that come in meanwhile too: how many, -1 when it is the end
function PathGM:lookStar(mtype, c, key, to, COSTS)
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
			self:relaxStar(mtype, c, i, COSTS)
		end
		k = k + 1
	end
	COUNTS[slot] = 0
	return done
end

function PathGM:relaxStar(mtype, c, i, COSTS)
	local mapgm = self.ai.mapgm
	local DISTANCE, FROM, ESTIMATE, sideZ = self.DISTANCE, self.FROM, self.ESTIMATE, self.sideZ
	local near = self.ai.gridgm.NEIGHBOURS[i] ---@type integer[]
	local distance = DISTANCE[i]
	for k = 1, #near do
		local j = near[k]
		local step = j - i
		local straight = step == 1 or step == -1 or step == sideZ or step == -sideZ
		local next = distance + (straight and STRAIGHT or DIAGONAL) + (COSTS and COSTS[j] or 0)
		local before = DISTANCE[j]
		if next <= before and (next < before or i < FROM[j]) and mapgm:LinkedBy(mtype, i, j, c) then
			if next == before then --of two paths as long, the one by the lowest index
				FROM[j] = i
			else
				if before == FAR then
					ESTIMATE[j] = self:estimate(j)
				end
				self:push(j, next + ESTIMATE[j], next, i)
			end
		end
	end
end

-- the paths between two points

--the path of mtype from x1, z1 to x2, z2 on the shortest path of cells, with COSTS as Dijkstra: in OUT x and z of a
--waypoint for every cell after the first one, in a row, the last at x2, z2; the waypoint of a cell is the point of the
--component in it that MapGM:PointIn gives. How many; 0 if the two points are not on the same component. Air goes straight
function PathGM:Path(mtype, x1, z1, x2, z2, OUT, COSTS)
	local mapgm = self.ai.mapgm
	local CLASS = mapgm.CLASSES[mtype]
	local count = 0 ---@type number
	local c = mapgm:ComponentAt(mtype, x1, z1)
	if c == 0 or c ~= mapgm:ComponentAt(mtype, x2, z2) then
		count = 0
	elseif CLASS.everywhere then
		count = self:straight(x1, z1, x2, z2, OUT)
	else
		local grid = self.ai.gridgm
		local from, to = grid:RawPosToIndex(x1, z1), grid:RawPosToIndex(x2, z2)
		if self:AStar(mtype, from, to, c, COSTS) then --always, on a component
			count = self:waypoints(mtype, c, from, to, OUT)
			OUT[2 * count - 1], OUT[2 * count] = x2, z2
		end
	end
	for k = #OUT, 2 * count + 1, -1 do
		OUT[k] = nil
	end
	return count
end

function PathGM:waypoints(mtype, c, from, to, OUT) --of the cells before to, back from it; how many with the end
	local FROM, mapgm = self.FROM, self.ai.mapgm
	local count = 1
	local i = to
	while i ~= from do
		i = FROM[i]
		count = count + 1
	end
	count = math.max(1, count - 1)
	i = FROM[to]
	for k = count - 1, 1, -1 do
		OUT[2 * k - 1], OUT[2 * k] = mapgm:PointIn(mtype, i, c)
		i = FROM[i]
	end
	return count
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

--x, z of the point closest to x, z on a square of the component c (of any if nil) where nothing stands in the way of
--mtype, as Spring.TestMoveOrder tells with the terrain and the objects at the centre of the square: x, z themselves if
--their square is so, or the centre of the closest square, by the squares, no farther than reach elmos; nil if none
function PathGM:NearestFree(mtype, x, z, c, reach)
	local mapgm = self.ai.mapgm
	local CLASS = mapgm.CLASSES[mtype]
	if not CLASS then
		return
	elseif self:isFree(CLASS, x, z, c) then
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
				if distance < least and distance <= most and self:isFree(CLASS, centreX, centreZ, c) then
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
	if component == 0 or c and component ~= c then
		return false
	elseif CLASS.everywhere then
		return true
	end
	return Spring.TestMoveOrder(CLASS.defID, x, Spring.GetGroundHeight(x, z), z, nil, nil, nil, true, true, true)
end
