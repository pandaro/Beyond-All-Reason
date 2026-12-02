shard_include("toolbox")

ControlAM = class(Module) --the places that count: the spots, the passages of the ground, and who holds them

--of MapGM, but air, that has no passages, and spider, that goes almost everywhere: no chokes
local MTYPES = { "veh", "bot", "amp", "hov", "shp", "sub" } ---@type string[]
local LAND_BUILDERS = { "veh", "bot" } ---@type string[] the mtypes that can reach a height
local SPOT_BUILDER = "amp" --the mtype of the builder that takes a spot, on land or in the water
--the length of a step between two cells, straight and diagonal: integers, 17 / 12 is the root of 2 but for 2 parts in 1000. The
--number of the buckets of the visit is one more than the longest step
local STRAIGHT, DIAGONAL, BUCKETS = 12, 17, 18
local FAN_REACH = 6 --cells to the ring where the ways that open around a cell are counted: 1536 elmos, the size of a base
local FAN_MOST = 5 --ways: no cell has a better fan score
local HEIGHT_REACH = 3 --cells around a cell that a height is compared to
local BASE_REACH = 6 --cells: a base is on a network no farther than this, the size of a base
local LEAST_CHOKE = 0.02 --flow x narrowness of a choke
local MOST_WIDTH = 12 --cells: a wider passage is no choke, 3072 elmos are more than anyone closes
local CHOKE_REACH = 2 --cells: two chokes are farther than this, and than the width of each
local SIZES = { height = 600, link = 2400, measure = 200, countWays = 600, paths = 6000 } ---@type table<string, integer> cells, or lines, done in a turn
local ROUND = 20 --turns, as EcoAM: that is who tells the bases and the spots. More than the mtypes twice, 1 and 1
local EPSILON = 1e-6 --cells: two widths closer than this are the same, whatever the order of the sum
local FAR = 16777215 --CAUTION: the engine's numbers are floats, integers are exact up to 2^24
local CHANNEL = 20 --CAUTION: the keys of the widget reach 9, but it starts on the first channel drawn

function ControlAM:Name()
	return "ControlAM"
end

function ControlAM:internalName()
	return "controlam"
end

function ControlAM:Scope()
	return "ally"
end

function ControlAM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean how to see the drawings: MapGM:Init
	self.drawMtype = "bot" ---@type string
	self:EchoDebug("ControlAM START")
	self:resetVisit()
	self:lines()
	self:ring()
	self:grounds()
	self:resources()
	self:heights()
	self:points()
	self:jobs()
	self:bases()
	self.turn = 0 ---@type integer the place in the round of the last turn
	self:EchoDebug("ControlAM STOP")
end

function ControlAM:Update() --the scores of the ground, that never change, and then the state of the points
	if not self.ready then
		self:nextJob()
		return
	end
	self.turn = self.turn % ROUND + 1
	if self.turn == 1 then
		self:lookBases()
	elseif self.turn == ROUND then --with the paths from the bases of this round
		self:lookPoints()
		self:DrawDebug()
	else
		self:nextDistances()
	end
end

-- what the others ask: all the scores go from 0 to 1. What is of a mtype is 0 out of its networks, and until it is ready

function ControlAM:Passage(i, mtype) --the part of the paths between the starts, the groups of spots and the geos that cross the cell
	local GROUND = self:groundOf(mtype)
	return GROUND and GROUND.PASSAGE:Get(i) or 0
end

function ControlAM:Narrowness(i, mtype) --1 over the cells of the width of the passage, 1 for the ones of a cell or less
	local GROUND = self:groundOf(mtype)
	return GROUND and 1 / math.max(1, GROUND.WIDTH:Get(i)) or 0
end

function ControlAM:Flow(i, mtype) --as Passage, of all the width of the passage: where it is wide each path takes other cells
	local GROUND = self:groundOf(mtype)
	return GROUND and GROUND.FLOW:Get(i) or 0
end

function ControlAM:Ways(i, mtype) --how many ways open around the cell: 2 in a corridor, 1 in the open or in a dead end
	local GROUND = self:groundOf(mtype)
	return GROUND and GROUND.WAYS:Get(i) or 0
end

function ControlAM:Fan(i, mtype) --from the ways: 0 with one or none
	return math.max(0, math.min(1, (self:Ways(i, mtype) - 1) / (FAN_MOST - 1)))
end

function ControlAM:Height(i) --over the average around, 1 for the highest; 0 where nothing can be built, or no builder arrives by land
	return self.HEIGHT:Get(i) / self.highest
end

function ControlAM:Resources(i) --of the metal spots and geos in the cell, 1 for the richest cell
	return self.RESOURCES:Get(i) / self.richest
end

function ControlAM:Ratio(i, mtype) --the path from our base over the path from the enemy's: 1 is the frontier; nil without one of them
	local GROUND = self:groundOf(mtype)
	local ours = GROUND and GROUND.OURS:Get(i) or FAR
	local enemy = GROUND and GROUND.ENEMY:Get(i) or FAR
	if ours == FAR or enemy == FAR then
		return
	end
	return (ours + 1) / (enemy + 1) --never 0 over 0: a step is STRAIGHT long
end

function ControlAM:Position(i, mtype) --1 on the frontier, 0 in the bases
	local ratio = self:Ratio(i, mtype)
	return ratio and math.min(ratio, 1 / ratio) or 0
end

--the scores that Score knows, in order, and the method of each
local SCORES = { "passage", "narrowness", "flow", "fan", "height", "resources", "position" } ---@type string[]
---@type table<string, string>
local METHODS = {
	passage = "Passage",
	narrowness = "Narrowness",
	flow = "Flow",
	fan = "Fan",
	height = "Height",
	resources = "Resources",
	position = "Position",
}

function ControlAM:Score(i, WEIGHTS, mtype) --the sum of the scores of the cell that are in WEIGHTS, by the weight of each
	local sum = 0 ---@type number
	for _, name in ipairs(SCORES) do
		local weight = WEIGHTS[name]
		if weight then
			local method = self[METHODS[name]] --[[@as function]]
			sum = sum + weight * method(self, i, mtype)
		end
	end
	return sum
end

local NONE = {} ---@type table[]

function ControlAM:Chokes(mtype) --the points of kind choke of a mtype, the one with more flow x narrowness (value) first
	local GROUND = self:groundOf(mtype)
	return GROUND and GROUND.CHOKES or NONE
end

--the groups of spots, the geos and the chokes: kind (group, geo or choke), INDEX, POS, CELLS, SPOTS and what they give: GROUP,
--of MapGM, for a group; mtype, value, width in cells and ORIGIN for a choke, and its CELLS are the ones from side to side
--SCORES: mtype -> the scores, for the mtypes that get there, when they are ready
--The state: territory (ours, enemy, contested, neutral), threat (for who builds or passes there), COUNT of its spots by who has
--them (free, ours, ally, enemy)
function ControlAM:Points()
	return self.POINTS
end

-- the grounds: for every mtype the cells of its networks, the passages between them and the scores

function ControlAM:grounds()
	self.GROUNDS = {} ---@type table<string, any>
	for _, mtype in ipairs(MTYPES) do
		self.GROUNDS[mtype] = self:newGround(mtype)
	end
end

function ControlAM:groundOf(mtype) --nil for a mtype without passages, or until its scores are made
	local GROUND = self.GROUNDS[mtype]
	return GROUND and GROUND.ready and GROUND or nil
end

function ControlAM:newGround(mtype)
	local grid = self.ai.gridgm
	local GROUND = { mtype = mtype, CELLS = {}, ready = false } ---@type table
	GROUND.NETWORKS = self.ai.mapgm.NETWORKS[mtype] --[[@as any]]
	GROUND.PASSABLE = self.ai.mapgm.TERRAIN.PASSABLE[mtype] --[[@as any]]
	for i = 1, grid.gridArea do
		if GROUND.NETWORKS:Get(i) > 0 then
			GROUND.CELLS[#GROUND.CELLS + 1] = i
		end
	end
	GROUND.LINKS = {} ---@type table<integer, integer[]> index -> the cells one step from it
	GROUND.SOURCES, GROUND.IS_SOURCE = {}, {} --the cells that the paths join
	GROUND.paths = 0 --how many there are
	GROUND.PASSAGE = grid:NewDense()
	GROUND.WIDTH = grid:NewDense(math.huge) --of the narrowest line that a path can cross there, in cells
	GROUND.LINE = grid:NewDense() --which one of AXES it is
	GROUND.FLOW = grid:NewDense()
	GROUND.WAYS = grid:NewDense()
	GROUND.OURS = grid:NewDense(FAR) --the paths from our bases and from the ones of the enemy
	GROUND.ENEMY = grid:NewDense(FAR)
	GROUND.CHOKES = {} ---@type table[]
	return GROUND
end

--a step goes to a cell of the networks where MapGM links the two cells: a component crosses their border, or for a
--diagonal the borders of a cell at the side
function ControlAM:link(GROUND, i)
	local near = self.ai.gridgm.NEIGHBOURS[i] ---@type integer[]
	local list = {} ---@type integer[]
	for _, j in ipairs(near) do
		if self:isStep(GROUND, i, j) then
			list[#list + 1] = j
		end
	end
	GROUND.LINKS[i] = #list == #near and near or list
end

function ControlAM:isStep(GROUND, i, j)
	return GROUND.NETWORKS:Get(j) > 0 and self.ai.mapgm:Linked(GROUND.mtype, i, j)
end

-- the narrowness: the lines of the grid in 4 directions, and on each the runs of linked cells of a network, from side to side

--X and Z of a step, and the length of it. The diagonal ones have the JUMPS that cross them: which ones, and the Z of their key
local AXES = {
	{ dX = 1, dZ = 0, length = 1 },
	{ dX = 0, dZ = 1, length = 1 },
	{ dX = 1, dZ = 1, length = DIAGONAL / STRAIGHT, jumps = 2, keyZ = 0 },
	{ dX = 1, dZ = -1, length = DIAGONAL / STRAIGHT, jumps = 1, keyZ = -1 },
} ---@type table<integer, table>

--where every line of the 4 directions starts, in the order of AXES: of two lines as wide, a cell takes the first
function ControlAM:lines()
	local sideX, sideZ = self.ai.gridgm.gridSideX, self.ai.gridgm.gridSideZ
	self.LINES = {} ---@type table[]
	for Z = 1, sideZ do
		self:addLine(1, 1, Z)
	end
	for X = 1, sideX do
		self:addLine(2, X, 1)
	end
	for Z = 1, sideZ do
		self:addLine(3, 1, Z)
	end
	for X = 2, sideX do
		self:addLine(3, X, 1)
	end
	for Z = 1, sideZ do
		self:addLine(4, 1, Z)
	end
	for X = 2, sideX do
		self:addLine(4, X, sideZ)
	end
	self.run = {} ---@type integer[] the cells of the run that is looked at
end

function ControlAM:addLine(axis, X, Z)
	self.LINES[#self.LINES + 1] = { axis = axis, X = X, Z = Z }
end

function ControlAM:measure(GROUND, LINE)
	self:eachRun(GROUND, LINE, self.measureRun)
end

function ControlAM:sumFlow(GROUND, LINE)
	self:eachRun(GROUND, LINE, self.sumRun)
end

function ControlAM:eachRun(GROUND, LINE, look) --look(self, GROUND, axis, n): the run is the first n cells of self.run
	local grid, NETWORKS, run = self.ai.gridgm, GROUND.NETWORKS, self.run
	local AXIS = AXES[LINE.axis]
	local X, Z, n = LINE.X, LINE.Z, 0
	while grid:IsCellInGrid(X, Z) do
		local i = grid:GridToIndex(X, Z)
		if n > 0 and not self:isSameRun(GROUND, run[n], i) then
			look(self, GROUND, LINE.axis, n)
			n = 0
		end
		if NETWORKS:Get(i) > 0 then
			n = n + 1
			run[n] = i
		end
		X, Z = X + AXIS.dX, Z + AXIS.dZ
	end
	if n > 0 then
		look(self, GROUND, LINE.axis, n)
	end
end

--a run goes on from its cell i to the next one, j: j is of the same network and MapGM links the two. Without this a run would
--cross the ground of another component, as a plateau, and count it in its width
function ControlAM:isSameRun(GROUND, i, j)
	local NETWORKS = GROUND.NETWORKS
	return NETWORKS:Get(j) == NETWORKS:Get(i) and self.ai.mapgm:Linked(GROUND.mtype, i, j)
end

--the passable part of the cells of the run and of the two that close it
function ControlAM:measureRun(GROUND, axis, n)
	local run, AXIS, PASSABLE = self.run, AXES[axis], GROUND.PASSABLE
	local width = self:passableAt(GROUND, run[1], -AXIS.dX, -AXIS.dZ)
	width = width + self:passableAt(GROUND, run[n], AXIS.dX, AXIS.dZ)
	for k = 1, n do
		width = width + PASSABLE:Get(run[k])
	end
	width = width * AXIS.length
	for k = 1, n do
		local i = run[k]
		if width < GROUND.WIDTH:Get(i) - EPSILON and self:isCrossed(GROUND, i, AXIS) then
			GROUND.WIDTH:Set(i, width)
			GROUND.LINE:Set(i, axis)
		end
	end
end

function ControlAM:passableAt(GROUND, i, dX, dZ) --the passable part of the cell so far from i, 0 out of the map
	local grid = self.ai.gridgm
	local X, Z = grid:IndexToGrid(i)
	return grid:IsCellInGrid(X + dX, Z + dZ) and GROUND.PASSABLE:Get(grid:GridToIndex(X + dX, Z + dZ)) or 0
end

--a path can cross the axis there: the ground goes on at both sides of it. Without this the corners would be the narrowest places
function ControlAM:isCrossed(GROUND, i, AXIS)
	return self:goesOn(GROUND, i, AXIS.dZ, -AXIS.dX) and self:goesOn(GROUND, i, -AXIS.dZ, AXIS.dX)
end

function ControlAM:goesOn(GROUND, i, dX, dZ) --to one of the 3 cells around i in that direction
	if self:isOpen(GROUND, i, dX, dZ) then
		return true
	elseif dX == 0 or dZ == 0 then --the two diagonals at its sides
		return self:isOpen(GROUND, i, dX + dZ, dZ + dX) or self:isOpen(GROUND, i, dX - dZ, dZ - dX)
	end
	return self:isOpen(GROUND, i, dX, 0) or self:isOpen(GROUND, i, 0, dZ)
end

function ControlAM:isOpen(GROUND, i, dX, dZ)
	local X, Z = self.ai.gridgm:IndexToGrid(i)
	return self:networkAt(GROUND, X + dX, Z + dZ) > 0
end

--the paths that cross the run: in its cells, and for a diagonal run between two of them or between an end and the side
function ControlAM:sumRun(GROUND, axis, n)
	local run, AXIS, PASSAGE = self.run, AXES[axis], GROUND.PASSAGE
	local sum = 0 ---@type number
	for k = 1, n do
		sum = sum + PASSAGE:Get(run[k])
	end
	if AXIS.jumps then
		sum = sum + self:jumpsOf(AXIS, run[1], -1)
		for k = 1, n do
			sum = sum + self:jumpsOf(AXIS, run[k], 0)
		end
	end
	for k = 1, n do
		if GROUND.LINE:Get(run[k]) == axis then
			GROUND.FLOW:Set(run[k], math.min(1, sum))
		end
	end
end

function ControlAM:jumpsOf(AXIS, i, back) --the ones between the cell i and the next of the run, or the one before with -1
	local grid = self.ai.gridgm
	local X, Z = grid:IndexToGrid(i)
	X, Z = X + back * AXIS.dX, Z + back * AXIS.dZ + AXIS.keyZ
	return grid:IsCellInGrid(X, Z) and self.JUMPS[AXIS.jumps]:Get(grid:GridToIndex(X, Z)) or 0
end

-- the ways that open around a cell: the parts of the ring at FAN_REACH that are in its network, one after the other

function ControlAM:ring() --the cells of the ring in a circle: GridGM:RingCells gives them row by row
	self.RING = {} ---@type table<integer, table<integer, integer>> X and Z from its centre
	local R = FAN_REACH
	for n = -R, R - 1 do
		self.RING[#self.RING + 1] = { n, -R }
	end
	for n = -R, R - 1 do
		self.RING[#self.RING + 1] = { R, n }
	end
	for n = R, 1 - R, -1 do
		self.RING[#self.RING + 1] = { n, R }
	end
	for n = R, 1 - R, -1 do
		self.RING[#self.RING + 1] = { -R, n }
	end
end

function ControlAM:countWays(GROUND, i)
	local RING = self.RING
	local X, Z = self.ai.gridgm:IndexToGrid(i)
	local network = GROUND.NETWORKS:Get(i)
	local LAST = RING[#RING]
	local before = self:networkAt(GROUND, X + LAST[1], Z + LAST[2]) == network
	local ways, open = 0, 0
	for n = 1, #RING do
		local now = self:networkAt(GROUND, X + RING[n][1], Z + RING[n][2]) == network
		ways = ways + (now and not before and 1 or 0)
		open = open + (now and 1 or 0)
		before = now
	end
	GROUND.WAYS:Set(i, open == #RING and 1 or ways)
end

function ControlAM:networkAt(GROUND, X, Z) --0 out of the networks and out of the map
	local grid = self.ai.gridgm
	return grid:IsCellInGrid(X, Z) and GROUND.NETWORKS:Get(grid:GridToIndex(X, Z)) or 0
end

-- the heights and the resources, the same for every mtype

function ControlAM:heights()
	self.HEIGHT = self.ai.gridgm:NewDense()
	self.highest = math.huge ---@type number elmos over the average around, of the cell with more; never 0
	self.tallest = 0 ---@type number the same, of the cells looked at
	self.area = {} ---@type integer[] the cells around one
	self.REACHED = {} ---@type table<string, table<integer, boolean?>> mtype -> the networks with a start in them
end

function ControlAM:height(_, i)
	if self.ai.mapgm.BUILDABLE:Get(i) == 0 or not self:builderArrives(i) then
		return
	end
	local over = self:groundAt(i) - self:groundAround(i)
	self.HEIGHT:Set(i, math.max(0, over))
	self.tallest = math.max(self.tallest, over)
end

function ControlAM:endHeights()
	self.highest = math.max(1, self.tallest)
end

function ControlAM:groundAt(i) --the middle height of a cell, the water counts as ground
	local TERRAIN = self.ai.mapgm.TERRAIN ---@type any
	return (math.max(0, TERRAIN.LOWEST:Get(i)) + math.max(0, TERRAIN.HIGHEST:Get(i))) / 2
end

function ControlAM:groundAround(i)
	local grid, cells = self.ai.gridgm, self.area
	local X, Z = grid:IndexToGrid(i)
	local sum, count = 0, grid:AreaCells(X, Z, HEIGHT_REACH, cells) ---@type number, integer
	for n = 1, count do
		sum = sum + self:groundAt(cells[n])
	end
	return sum / count
end

function ControlAM:builderArrives(i) --from some start
	for _, mtype in ipairs(LAND_BUILDERS) do
		if self.REACHED[mtype][self.GROUNDS[mtype].NETWORKS:Get(i)] then
			return true
		end
	end
	return false
end

function ControlAM:resources() --a geo counts as the average of the metal spots
	local mapgm = self.ai.mapgm
	self.RESOURCES = self.ai.gridgm:NewDense()
	self.richest = 1 ---@type number the cell with more, never 0
	local metal = 0 ---@type number
	for _, spot in ipairs(mapgm.METALS) do
		metal = metal + spot.metal
	end
	local geo = metal > 0 and metal / #mapgm.METALS or 1
	local most = 0 ---@type number
	for _, i in ipairs(mapgm.RESOURCES.LIST) do
		local CELL = mapgm.RESOURCES:Get(i)
		local value = CELL.metal + #CELL.GEOS * geo
		self.RESOURCES:Set(i, value)
		most = math.max(most, value)
	end
	self.richest = most > 0 and most or 1
end

-- what is done in turns, a job after the other: for every item of LIST, some in a turn

function ControlAM:jobs()
	self.ready = false ---@type boolean the scores that never change are made
	self.JOBS = {} ---@type table<integer, table>
	self.job, self.done = 1, 0 ---@type integer, number the one that is made, and the items made of it
	local ONCE = { 1 }
	self:addJob("startCells", nil, ONCE, 1)
	self:addJob("height", nil, self:allCells(), SIZES.height)
	self:addJob("endHeights", nil, ONCE, 1)
	for _, mtype in ipairs(MTYPES) do
		local GROUND = self.GROUNDS[mtype]
		self:addJob("link", GROUND, GROUND.CELLS, SIZES.link)
		self:addJob("measure", GROUND, self.LINES, SIZES.measure)
		self:addJob("countWays", GROUND, GROUND.CELLS, SIZES.countWays)
		self:addJob("findSources", GROUND, ONCE, 1)
		self:addJob("countPaths", GROUND, GROUND.SOURCES, math.ceil(SIZES.paths / math.max(1, #GROUND.CELLS)))
		self:addJob("divide", GROUND, ONCE, 1)
		self:addJob("sumFlow", GROUND, self.LINES, SIZES.measure)
		self:addJob("chokes", GROUND, ONCE, 1)
	end
end

function ControlAM:addJob(name, GROUND, LIST, size)
	self.JOBS[#self.JOBS + 1] = { name = name, GROUND = GROUND, LIST = LIST, size = size }
end

function ControlAM:allCells()
	local list = {} ---@type integer[]
	for i = 1, self.ai.gridgm.gridArea do
		list[i] = i
	end
	return list
end

function ControlAM:nextJob()
	local JOB = self.JOBS[self.job]
	local method = self[JOB.name] --[[@as function]]
	local last = math.min(self.done + JOB.size, #JOB.LIST)
	for n = self.done + 1, last do
		method(self, JOB.GROUND, JOB.LIST[n])
	end
	self.done = last
	if last < #JOB.LIST then
		return
	end
	self.job, self.done = self.job + 1, 0
	if self.job > #self.JOBS then
		self.ready = true
		self.JOBS, self.LINES = {}, nil
		self:EchoDebug("ready", #self.POINTS, "points")
	end
end

-- the sources of the paths

function ControlAM:startCells() --of every team: no more than what a player sees before the game
	self.STARTS = {} ---@type integer[]
	for _, teamId in ipairs(Spring.GetTeamList() or {}) do
		if teamId ~= Spring.GetGaiaTeamID() then
			self.STARTS[#self.STARTS + 1] = self.ai.ecoam:StartOf(teamId)
		end
	end
	for _, mtype in ipairs(LAND_BUILDERS) do
		local NUMBERS = {} ---@type table<integer, boolean?>
		for _, i in ipairs(self.STARTS) do
			local n = self.GROUNDS[mtype].NETWORKS:Get(i)
			NUMBERS[n] = n > 0 or nil
		end
		self.REACHED[mtype] = NUMBERS
	end
end

function ControlAM:findSources(GROUND)
	for _, JUMPS in ipairs(self.JUMPS) do
		JUMPS:Clear()
	end
	for _, i in ipairs(self.STARTS) do
		self:addSource(GROUND, i)
	end
	for _, POINT in ipairs(self.POINTS) do
		if POINT.kind ~= "choke" then
			self:addSource(GROUND, self:closestCell(POINT.CELLS, POINT.POS, GROUND.NETWORKS))
		end
	end
end

function ControlAM:addSource(GROUND, i) --once, if it is in a network
	if i and GROUND.NETWORKS:Get(i) > 0 and not GROUND.IS_SOURCE[i] then
		GROUND.IS_SOURCE[i] = true
		GROUND.SOURCES[#GROUND.SOURCES + 1] = i
	end
end

-- the visit of a ground: the shortest paths from some cells to all the others, with Dijkstra on buckets. The steps of a visit that
-- counts the diagonals as the straight ones would give paths in zigzag, as long as the straight one

function ControlAM:resetVisit()
	self.JUMPS = { self.ai.gridgm:NewDense(), self.ai.gridgm:NewDense() } ---@type table<integer, any> the paths of the diagonal steps, by their direction, of a ground
	self.DISTANCE = {} ---@type table<integer, integer> index -> the length of the path, FAR if there is none
	self.FROM = {} ---@type table<integer, integer> index -> the cell before in the path, 0 in the sources
	self.order = {} ---@type table<integer, integer> the cells reached, the closest first
	self.reached = 0 ---@type integer how many
	self.BUCKETS, self.COUNTS = {}, {} ---@type table<integer, table<integer, integer>>, table<integer, integer> the cells to look at by their distance, in a circle
	self.SINGLE = {} ---@type integer[] the source of the visit of countPaths
	self.THROUGH = {} ---@type table<integer, integer> index -> the paths of this visit that go on from here
	for i = 1, self.ai.gridgm.gridArea do
		self.DISTANCE[i], self.FROM[i], self.THROUGH[i] = FAR, 0, 0
	end
	for slot = 0, BUCKETS - 1 do
		self.BUCKETS[slot], self.COUNTS[slot] = {}, 0
	end
end

function ControlAM:push(i, distance, from)
	local slot = distance % BUCKETS ---@type integer
	local count = self.COUNTS[slot] + 1
	self.COUNTS[slot] = count
	self.BUCKETS[slot][count] = i
	self.DISTANCE[i], self.FROM[i] = distance, from
end

function ControlAM:visit(GROUND, SOURCES)
	local DISTANCE, order = self.DISTANCE, self.order
	for k = 1, self.reached do
		DISTANCE[order[k]] = FAR
	end
	for _, i in ipairs(SOURCES) do
		if DISTANCE[i] == FAR then --a source can be there twice
			self:push(i, 0, 0)
		end
	end
	local n, distance, empty = 0, 0, 0
	while empty < BUCKETS do --no step is longer: after as many empty buckets in a row there is nothing
		local before = n
		n = self:lookBucket(GROUND, distance, n)
		empty = n > before and 0 or empty + 1
		distance = distance + 1
	end
	self.reached = n
	return n
end

function ControlAM:lookBucket(GROUND, distance, n) --the cells at this distance, in order after the n-th; return the last
	local slot = distance % BUCKETS ---@type integer
	local bucket, count = self.BUCKETS[slot], self.COUNTS[slot]
	local DISTANCE, order, LINKS = self.DISTANCE, self.order, GROUND.LINKS
	local sideZ = self.ai.gridgm.gridSideZ
	self.COUNTS[slot] = 0
	for k = 1, count do
		local i = bucket[k]
		if DISTANCE[i] == distance then --not if a shorter path was found after
			n = n + 1
			order[n] = i
			self:relax(i, LINKS[i], distance, sideZ)
		end
	end
	return n
end

function ControlAM:relax(i, list, distance, sideZ)
	local DISTANCE, FROM = self.DISTANCE, self.FROM
	for k = 1, #list do
		local j = list[k]
		local step = j - i
		local straight = step == 1 or step == -1 or step == sideZ or step == -sideZ
		local next = distance + (straight and STRAIGHT or DIAGONAL)
		if next < DISTANCE[j] then
			self:push(j, next, i)
		elseif next == DISTANCE[j] and i < FROM[j] then --of two paths as long, the one by the lowest index
			FROM[j] = i
		end
	end
end

--the paths from a source to all the others: from the farthest cell back, each gives to the one before the paths that end
--there or go on from there. A path crosses the cells between its ends
function ControlAM:countPaths(GROUND, source)
	self.SINGLE[1] = source
	local n = self:visit(GROUND, self.SINGLE)
	local order, FROM, THROUGH = self.order, self.FROM, self.THROUGH
	local PASSAGE, IS_SOURCE = GROUND.PASSAGE.VALUES, GROUND.IS_SOURCE
	for k = n, 2, -1 do
		local i = order[k]
		local through, from = THROUGH[i], FROM[i]
		local paths = through + (IS_SOURCE[i] and 1 or 0)
		PASSAGE[i] = PASSAGE[i] + through
		THROUGH[from] = THROUGH[from] + paths
		THROUGH[i] = 0
		if paths > 0 then
			self:addJump(i, from, paths)
		end
	end
	GROUND.paths = GROUND.paths + THROUGH[source]
	THROUGH[source] = 0
end

function ControlAM:addJump(i, j, paths) --if the step between them is diagonal; the key is the cell with the lowest X and Z
	local X, Z = self.ai.gridgm:IndexToGrid(i)
	local nextX, nextZ = self.ai.gridgm:IndexToGrid(j)
	if X ~= nextX and Z ~= nextZ then
		local JUMPS = self.JUMPS[(X < nextX) == (Z < nextZ) and 1 or 2]
		JUMPS:Add(self.ai.gridgm:GridToIndex(math.min(X, nextX), math.min(Z, nextZ)), paths)
	end
end

function ControlAM:divide(GROUND) --by the paths
	local paths = math.max(1, GROUND.paths)
	for _, i in ipairs(GROUND.CELLS) do
		GROUND.PASSAGE:Set(i, GROUND.PASSAGE:Get(i) / paths)
	end
	for _, JUMPS in ipairs(self.JUMPS) do
		for i = 1, self.ai.gridgm.gridArea do
			JUMPS:Set(i, JUMPS:Get(i) / paths)
		end
	end
end

-- the chokes

function ControlAM:chokes(GROUND)
	GROUND.ready = true --all but these
	for _, POINT in ipairs(self.POINTS) do
		self:scorePoint(GROUND, POINT)
	end
	for _, i in ipairs(self:chokeCells(GROUND)) do
		if self:isFarFromChokes(GROUND, i) then
			GROUND.CHOKES[#GROUND.CHOKES + 1] = self:newChoke(GROUND, i)
		end
	end
	GROUND.LINE = nil --only the flow and the cells of the chokes read it
	self:EchoDebug(GROUND.mtype, "sources", #GROUND.SOURCES, "paths", GROUND.paths, "chokes", #GROUND.CHOKES)
end

function ControlAM:chokeCells(GROUND) --a new list of the cells that can be a choke, the best first; of two as good, the one with more paths
	local list, VALUES, PASSAGE = {}, {}, GROUND.PASSAGE
	for _, i in ipairs(GROUND.CELLS) do
		VALUES[i] = GROUND.FLOW:Get(i) / math.max(1, GROUND.WIDTH:Get(i))
		if VALUES[i] >= LEAST_CHOKE and GROUND.WIDTH:Get(i) <= MOST_WIDTH then
			list[#list + 1] = i
		end
	end
	table.sort(list, function(i, j)
		if VALUES[i] ~= VALUES[j] then
			return VALUES[i] > VALUES[j]
		elseif PASSAGE:Get(i) ~= PASSAGE:Get(j) then
			return PASSAGE:Get(i) > PASSAGE:Get(j)
		end
		return i < j
	end)
	return list
end

--it is the best of its network as far as it is wide: the others there are of the same passage
function ControlAM:isFarFromChokes(GROUND, i)
	local grid = self.ai.gridgm
	local X, Z = grid:IndexToGrid(i)
	for _, POINT in ipairs(GROUND.CHOKES) do
		local otherX, otherZ = grid:IndexToGrid(POINT.INDEX)
		local distance = math.max(math.abs(X - otherX), math.abs(Z - otherZ))
		local reach = math.max(CHOKE_REACH, POINT.width, GROUND.WIDTH:Get(i))
		if distance <= reach and GROUND.NETWORKS:Get(i) == GROUND.NETWORKS:Get(POINT.ORIGIN) then
			return false
		end
	end
	return true
end

-- the points

function ControlAM:points()
	self.POINTS = {} ---@type table[]
	local mapgm = self.ai.mapgm
	for _, GROUP in ipairs(mapgm.SPOT_GROUPS) do
		if GROUP.metal > 0 then --the ones of geos only are with the geos
			local POINT = self:newPoint("group", GROUP.POS, GROUP.CELLS, GROUP.SPOTS, SPOT_BUILDER)
			POINT.GROUP = GROUP
		end
	end
	for _, spot in ipairs(mapgm.GEOS) do
		local i = self.ai.gridgm:PosToIndex(spot)
		if i then
			self:newPoint("geo", spot, { i }, { spot }, SPOT_BUILDER)
		end
	end
end

function ControlAM:newPoint(kind, POS, CELLS, SPOTS, mtype)
	local POINT = { kind = kind, POS = POS, CELLS = CELLS, SPOTS = SPOTS } ---@type table
	POINT.INDEX = self:closestCell(CELLS, POS) --the cell closest to POS
	POINT.ENTRY = {} --mtype -> the cell of its scores
	POINT.SCORES = {} --mtype -> name of the score -> the score
	POINT.UNIT = self.ai.armygm.UNITS[self.ai.mapgm.EXAMPLES[mtype]] --the one that is threatened there
	POINT.territory = "neutral"
	POINT.threat = 0
	POINT.COUNT = { free = 0, ours = 0, ally = 0, enemy = 0 }
	self.POINTS[#self.POINTS + 1] = POINT
	return POINT
end

function ControlAM:newChoke(GROUND, i) --in the middle of the cells from side to side
	local CELLS = self:across(GROUND, i)
	local middle = CELLS[math.ceil(#CELLS / 2)]
	local POINT = self:newPoint("choke", self.ai.gridgm.CELLS[middle].POS, CELLS, NONE, GROUND.mtype)
	POINT.mtype = GROUND.mtype
	POINT.ORIGIN = i --the cell that it comes from
	POINT.width = GROUND.WIDTH:Get(i)
	POINT.value = GROUND.FLOW:Get(i) / math.max(1, POINT.width)
	self:scorePoint(GROUND, POINT, i)
	return POINT
end

function ControlAM:across(GROUND, i) --a new list of the cells of the run of its narrowest line, in a row
	local AXIS = AXES[GROUND.LINE:Get(i)]
	local first, list = i, {}
	repeat
		i, first = first, self:nextOfRun(GROUND, first, -AXIS.dX, -AXIS.dZ)
	until not first
	while i do
		list[#list + 1] = i
		i = self:nextOfRun(GROUND, i, AXIS.dX, AXIS.dZ)
	end
	return list
end

function ControlAM:nextOfRun(GROUND, i, dX, dZ) --the cell so far from i, if the run goes on there
	local grid = self.ai.gridgm
	local X, Z = grid:IndexToGrid(i)
	if not grid:IsCellInGrid(X + dX, Z + dZ) then
		return
	end
	local j = grid:GridToIndex(X + dX, Z + dZ)
	return self:isSameRun(GROUND, i, j) and j or nil
end

function ControlAM:scorePoint(GROUND, POINT, i) --the scores for a mtype, in the cell i or in the one closest to the middle
	local mtype = GROUND.mtype
	if POINT.mtype and POINT.mtype ~= mtype then
		return
	end
	i = i or self:closestCell(POINT.CELLS, POINT.POS, GROUND.NETWORKS)
	if not i then
		return
	end
	POINT.ENTRY[mtype] = i
	POINT.SCORES[mtype] = {}
	for _, name in ipairs(SCORES) do
		local method = self[METHODS[name]] --[[@as function]]
		POINT.SCORES[mtype][name] = method(self, i, mtype)
	end
end

function ControlAM:closestCell(CELLS, POS, NETWORKS) --the cell of the list closest to POS, with NETWORKS only of the ones in them
	local best ---@type integer?
	local least = math.huge ---@type number
	for _, i in ipairs(CELLS) do
		local CENTRE = self.ai.gridgm.CELLS[i].POS
		local distance = (CENTRE.x - POS.x) ^ 2 + (CENTRE.z - POS.z) ^ 2
		if distance < least and (not NETWORKS or NETWORKS:Get(i) > 0) then
			best, least = i, distance
		end
	end
	return best
end

-- the state of the points

function ControlAM:lookPoints()
	for _, POINT in ipairs(self.POINTS) do
		self:countSpots(POINT)
		self:lookCells(POINT)
		for mtype, VALUES in pairs(POINT.SCORES) do
			VALUES.position = self:Position(POINT.ENTRY[mtype], mtype)
		end
	end
end

function ControlAM:countSpots(POINT)
	local COUNT = POINT.COUNT
	COUNT.free, COUNT.ours, COUNT.ally, COUNT.enemy = 0, 0, 0, 0
	for _, spot in ipairs(POINT.SPOTS) do
		local state = self.ai.ecoam:SpotState(spot)
		COUNT[state] = COUNT[state] + 1
	end
end

function ControlAM:lookCells(POINT) --the territory, contested if some cells are ours and some of the enemy, and the worst threat
	local UNIT = POINT.UNIT
	local ours, enemy, threat = false, false, 0
	for _, i in ipairs(POINT.CELLS) do
		local class = Toolbox.ThreatLayerAt(UNIT, self.ai.mapgm.TERRAIN.DEPTH:Get(i))
		local territory = self.ai.territoryam:TerritoryAt(class, i)
		ours = ours or territory == "ours" or territory == "contested"
		enemy = enemy or territory == "enemy" or territory == "contested"
		threat = math.max(threat, self.ai.threatam:ThreatFor(UNIT, i))
	end
	POINT.threat = threat
	POINT.territory = enemy and (ours and "contested" or "enemy") or ours and "ours" or "neutral"
end

-- the bases: the paths from them are made again only when they move, a ground and a side a turn

function ControlAM:bases()
	self.BASES = { OURS = {}, ENEMY = {} } ---@type table<string, integer[]>
	self.LOOKED = {} ---@type integer[] the cells of the last look
	self.ENTRIES = {} ---@type integer[] the cells of the networks where the visit starts
	self.SIDES = {} ---@type table[]
	for _, mtype in ipairs(MTYPES) do
		self.SIDES[#self.SIDES + 1] = { GROUND = self.GROUNDS[mtype], name = "OURS", stale = false }
		self.SIDES[#self.SIDES + 1] = { GROUND = self.GROUNDS[mtype], name = "ENEMY", stale = false }
	end
end

local function clear(list)
	for n = #list, 1, -1 do
		list[n] = nil
	end
end

function ControlAM:lookBases()
	clear(self.LOOKED)
	for _, TEAM in ipairs(self.ai.ecoam.TEAM_LIST) do
		self.LOOKED[#self.LOOKED + 1] = TEAM.ANCHOR
	end
	self:moveBase("OURS")
	clear(self.LOOKED)
	if self:lookEnemy() then
		self:moveBase("ENEMY")
	end
end

function ControlAM:lookEnemy() --the cells of its base in LOOKED; false if they are not known yet
	if #self.ai.enemyam.ENEMY_STATIC.LIST == 0 then --no building of the enemies is known: where they started
		self.ai.ecoam:AddEnemyStarts(self.LOOKED)
		return true
	end
	local BASE = self.ai.blobsam.ENEMY_BASE
	self.LOOKED[1] = BASE and self.ai.gridgm:RawPosToIndex(BASE.x, BASE.z)
	return self.LOOKED[1] ~= nil
end

function ControlAM:moveBase(name) --to the cells of LOOKED, if they are not the ones it has
	local CELLS, LOOKED = self.BASES[name], self.LOOKED
	local moved = #CELLS ~= #LOOKED
	for n = 1, #LOOKED do
		moved = moved or CELLS[n] ~= LOOKED[n]
	end
	if not moved then
		return
	end
	self:EchoDebug("base", name, #LOOKED, LOOKED[1])
	self.BASES[name], self.LOOKED = LOOKED, CELLS
	for _, SIDE in ipairs(self.SIDES) do
		SIDE.stale = SIDE.stale or SIDE.name == name
	end
end

function ControlAM:nextDistances()
	for _, SIDE in ipairs(self.SIDES) do
		if SIDE.stale then
			SIDE.stale = false
			self:makeDistances(SIDE.GROUND, SIDE.name)
			return
		end
	end
end

function ControlAM:makeDistances(GROUND, name)
	clear(self.ENTRIES)
	for _, i in ipairs(self.BASES[name]) do
		self.ENTRIES[#self.ENTRIES + 1] = self:nearNetwork(GROUND, i)
	end
	local LAYER = GROUND[name]
	LAYER:Clear()
	for k = 1, self:visit(GROUND, self.ENTRIES) do
		local i = self.order[k]
		LAYER:Set(i, self.DISTANCE[i])
	end
end

function ControlAM:nearNetwork(GROUND, i) --the cell of the networks closest to i, within BASE_REACH; nil if none
	local grid, area = self.ai.gridgm, self.area
	local X, Z = grid:IndexToGrid(i)
	local best ---@type integer?
	local least = math.huge ---@type number
	for n = 1, grid:AreaCells(X, Z, BASE_REACH, area) do
		local j = area[n]
		local nextX, nextZ = grid:IndexToGrid(j)
		local distance = (nextX - X) ^ 2 + (nextZ - Z) ^ 2
		if distance < least and GROUND.NETWORKS:Get(j) > 0 then
			best, least = j, distance
		end
	end
	return best
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
local KIND_COLOURS = { group = "white", geo = "yellow", choke = "red" } ---@type table<string, string>

function ControlAM:DrawDebug() --the passage of drawMtype, and the points with their state
	if not self.drawDebug then
		return
	end
	self.map:EraseAll(CHANNEL)
	local mtype = self.drawMtype
	for i = 1, self.ai.gridgm.gridArea do
		local passage = self:Passage(i, mtype)
		if passage > 0 then
			local label = string.format("%.2f n%.2f w%d", passage, self:Narrowness(i, mtype), self:Ways(i, mtype))
			self.ai.gridgm:DrawCell(self.map, i, COLOURS.aquaGlass, label, CHANNEL)
		end
	end
	for _, POINT in ipairs(self.POINTS) do
		if not POINT.mtype or POINT.mtype == mtype then
			local label = string.format("%s %s threat %d", POINT.kind, POINT.territory, POINT.threat)
			self.map:DrawPoint(POINT.POS, COLOURS[KIND_COLOURS[POINT.kind]], label, CHANNEL)
		end
	end
end
