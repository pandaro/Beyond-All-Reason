shard_include("toolbox")
shard_include("debug_gm")

MapGM = class(Module)

local SAMPLE_STEP = 32 --@tune 16 64 elmos between two samples of the ground of a cell: about the narrowest building
local PASSABLE_FRACTION = 0.5 --@tune 0.25 1 a cell is in the network of its main component where more than this part of it passes
local MAX_METALS = 1024 --@tune 512 2048 with more metal spots the map is a metal map, to simplify
--the extractor whose footprint is the step of the places of the extractors on a metal map where the spot finder gives
--no spots (fillMetals)
local MEX_EXAMPLE = "armmex"
--elmos: two spots no farther than this are in the same group, and so are the spots linked by a chain of them.
--CAUTION: not under the diagonal of a cell (363), or the spots of one cell could fall in two groups
local SPOT_LINK = 512 --@tune 363 1024
--squares of 8 elmos on a side of a square of FINE: 16 elmos, the footprint of a small bot. TEMPORARY
local FINE_SQUARES = 2 --@tune 1 4
local FINE_MTYPES = { "com" } ---@type string[] the mtypes of FINE: bit 1, 2... of its codes
--the mtypes of FINE alone, scanned for FINE with no components and no networks, and their example. com: the commander,
--amphibious, goes where almost every land unit goes; COMMANDERBOT is the moveDef of the commanders of every faction.
--A mtype with the rules of a class already scanned is read from its rows
local FINE_EXAMPLES = { com = "armcom" } ---@type table<string, string>
--SEA_DEPTH, elmos: water deeper than this is sea in FINE, the depth of the moveDef of this unit: where a bot walks the
--water is still land for the war on land
local SEA_EXAMPLE = "armck"
--true degrees: the bands of the slopes, vehicles up to the first, bots up to the second, all-terrain over it (the user,
--9 December 2026; movedefs.lua divides maxslope by 1.5 and the engine multiplies it again). PROFILE.steep: the part of
--the dry land steeper than the first
local SLOPE_BANDS = { 27, 54 } ---@type number[]
local SLOPE_STEPS = 10 --of a degree: the slope of a square of FINE is kept in PASS as a whole number of these steps

local MTYPES = { "veh", "bot", "amp", "spider", "hov", "shp", "sub", "air" }
local MTYPE_EXAMPLES = { --mtype -> the unit that says where the mtype can go; air has none, it passes everywhere
	veh = "armcv",
	bot = "armck",
	amp = "armbeaver",
	spider = "armspid",
	hov = "armch",
	shp = "armcs",
	sub = "armacsub",
}
local BUILD_EXAMPLE = "armshltx" --the footprint of BUILDABLE: a T3 lab, 192 elmos wide, land only
local BUILD_SUB_EXAMPLE = "armshltxuw" --the footprint of BUILDABLE_SUB: the T3 lab under water, as wide

--the points tried in a cell for BUILDABLE: X and Z from its centre, in cells
local BUILD_OFFSETS = { --the centre and the centres of the quarters
	{ 0, 0 },
	{ -1 / 4, -1 / 4 },
	{ -1 / 4, 1 / 4 },
	{ 1 / 4, -1 / 4 },
	{ 1 / 4, 1 / 4 },
}

function MapGM:Name()
	return "MapGM"
end

function MapGM:internalName()
	return "mapgm"
end

function MapGM:Scope()
	return "global"
end

function MapGM:Init()
	self.DebugEnabled = false ---@type boolean
	--to see the grids: switch on the widget "Shard Help: Draw and timer" (shard_help_draw.lua, off by default), then
	--/luarules sgodebug mapgm on (DebugGM), or set drawDebug to true here
	self.drawDebug = false ---@type boolean
	self:drawLayers()
	self:EchoDebug("MapGM START")
	self.EXAMPLES = MTYPE_EXAMPLES
	self:terrain()
	self:passable()
	self:buildable() --before the resources: on a metal map the spots are chosen among the cells to build on
	self:resources()
	self:spotGroups()
	self:networks()
	self:DrawDebug()
	self:EchoDebug("MapGM STOP")
end

MapGM.SLOPE_BANDS = SLOPE_BANDS

-- points of a cell

local function canBuild(defID, x, y, z) --units and reclaimable features in the way do not count
	return Spring.TestBuildOrder(defID, x, y, z, 0) ~= 0
end

function MapGM:cellPoints(CELL, OFFSETS, POINTS) --the positions at OFFSETS in the cell, on the ground, in POINTS as x, y, z in a row
	local gridSize = self.ai.gridgm.gridSize ---@type number
	for n, OFFSET in ipairs(OFFSETS) do
		local x = CELL.POS.x + OFFSET[1] * gridSize
		local z = CELL.POS.z + OFFSET[2] * gridSize
		POINTS[3 * n - 2] = x
		POINTS[3 * n - 1] = self.map:GetGroundHeight(x, z)
		POINTS[3 * n] = z
	end
end

function MapGM:fraction(POINTS, test, defID) --the part of POINTS where test(defID, x, y, z) is true, from 0 to 1; 0 with no point
	if #POINTS == 0 then
		return 0
	end
	local good = 0
	for k = 1, #POINTS, 3 do
		if test(defID, POINTS[k], POINTS[k + 1], POINTS[k + 2]) then
			good = good + 3
		end
	end
	return good / #POINTS
end

function MapGM:exampleID(unitName) --the unit def ID of an example unit
	local unitType = self.game:GetTypeByName(unitName)
	if not unitType then
		self:Warn("no unit type for the example", unitName)
		return
	end
	return unitType:ID()
end

-- TERRAIN

function MapGM:terrain() --heights, water and slope of every cell
	local grid = self.ai.gridgm
	self.TERRAIN = {}
	self.TERRAIN.LOWEST = grid:NewDense() --the lowest ground
	self.TERRAIN.HIGHEST = grid:NewDense() --the highest ground
	self.TERRAIN.DEPTH = grid:NewDense() --the deepest water, 0 on land
	self.TERRAIN.SLOPE = grid:NewDense() --the steepest ground, 0 flat and 1 vertical
	for i = 1, grid.gridArea do
		local lowest, highest, slope = self:cellGround(grid.CELLS[i])
		self.TERRAIN.LOWEST:Set(i, lowest)
		self.TERRAIN.HIGHEST:Set(i, highest)
		self.TERRAIN.DEPTH:Set(i, math.max(0, -lowest))
		self.TERRAIN.SLOPE:Set(i, slope)
	end
end

function MapGM:cellGround(CELL) --the lowest and highest ground height and the steepest slope of a cell, every SAMPLE_STEP elmos
	local grid = self.ai.gridgm
	local reach = grid.gridSizeHalf - SAMPLE_STEP / 2
	local lowest, highest = math.huge, -math.huge
	local steepest = 0 ---@type number
	for x = CELL.POS.x - reach, CELL.POS.x + reach, SAMPLE_STEP do
		for z = CELL.POS.z - reach, CELL.POS.z + reach, SAMPLE_STEP do
			local y = self.map:GetGroundHeight(x, z)
			local _, _, _, slope = Spring.GetGroundNormal(x, z) --the slope the engine checks against a unit's maxslope
			lowest = math.min(lowest, y)
			highest = math.max(highest, y)
			steepest = math.max(steepest, slope)
		end
	end
	return lowest, highest, steepest
end

-- PASSABLE: the rule of the engine on its squares, and the components it makes for every mtype

local SQUARE = Game.squareSize --elmos: the squares where the engine tells whether a unit can go (CMoveMath::GetPosSpeedMod)
local SLOPE_SQUARES = 2 --squares on a side of a square of its slope map and of its terrain types
local SLOPE_SQUARE = SLOPE_SQUARES * SQUARE --elmos
local TERRAIN_TYPES = 256 --of every map, from 0
local GROUND, HOVER, SHIP = 1, 2, 3 --how a class goes
local KINDS = { [0] = GROUND, [1] = GROUND, [2] = HOVER, [3] = SHIP } --by the smClass of a moveDef: Tank, KBot, Hover, Ship
--a part is a set of squares of a cell that pass and touch by a side inside the cell: a node of the paths. A kept run
--is 5 bytes: its row, first and last square in the cell, and the place of its part in the parts of the cell, on 2
--bytes. CAUTION: a cell of 256 squares on a side at most
local BYTE = 256

--CMoveMath::GetPosSpeedMod with the speed 0 or not: height is the highest corner of the square, slope the one of the slope map
local function passes(CLASS, height, slope, terrainType)
	local kind, can = CLASS.kind, nil
	if kind == GROUND then
		can = slope <= CLASS.maxSlope and -height <= CLASS.depth
	elseif kind == HOVER then
		can = height < 0 or slope <= CLASS.maxSlope
	else
		can = -height >= CLASS.depth
	end
	return can and not (CLASS.STOPS and CLASS.STOPS[terrainType])
end

local find, union = Toolbox.Find, Toolbox.Union

--sets of roots by index: FIRST[index] the first, MORE[index] the others in a list, each with a number in AMOUNT if given
local function addRoot(PARENT, FIRST, MORE, index, root, AMOUNT, amount)
	local first = FIRST[index]
	if first == nil then
		FIRST[index] = root
		if AMOUNT then
			AMOUNT[index] = amount
		end
		return
	end
	first = find(PARENT, first)
	FIRST[index] = first
	if first == root then
		if AMOUNT then
			AMOUNT[index] = AMOUNT[index] + amount
		end
		return
	end
	local LIST = MORE[index]
	if not LIST then
		LIST = {}
		MORE[index] = LIST
	end
	local step = AMOUNT and 2 or 1
	for k = 1, #LIST, step do
		local other = find(PARENT, LIST[k])
		LIST[k] = other
		if other == root then
			if AMOUNT then
				LIST[k + 1] = LIST[k + 1] + amount
			end
			return
		end
	end
	LIST[#LIST + 1] = root
	if AMOUNT then
		LIST[#LIST + 1] = amount
	end
end

function MapGM:passable() --the squares where every mtype can go, and the components they make
	local grid = self.ai.gridgm
	self.squaresX, self.squaresZ = grid.elmoMapSizeX / SQUARE, grid.elmoMapSizeZ / SQUARE
	self.cellSquares = grid.gridSize / SQUARE --on a side
	self:newScratch()
	self.TERRAIN.PASSABLE = {} ---@type table<string, table> mtype -> dense layer, the part of the squares that pass
	--mtype -> dense layer, the main component of the cell where enough of it passes (PASSABLE_FRACTION), 0 elsewhere
	self.NETWORKS = {} ---@type table<string, table>
	--mtype -> AREA: number of the component -> its area in cells; METALS and GEOS: number -> its spots, nil if none
	self.NETWORK_DATA = {} ---@type table<string, table>
	self.CLASSES = {} ---@type table<string, table> mtype -> how it goes and where: nil if it goes nowhere
	local SCANNED = {}
	for _, mtype in ipairs(MTYPES) do
		local unitName = MTYPE_EXAMPLES[mtype]
		local CLASS = unitName and self:newClass(mtype, unitName) or nil
		if CLASS then
			SCANNED[#SCANNED + 1] = CLASS
		elseif not unitName then
			CLASS = { mtype = mtype, everywhere = true }
		end
		self.CLASSES[mtype] = CLASS
		self.TERRAIN.PASSABLE[mtype] = grid:NewDense(unitName and 0 or 1)
		self.NETWORKS[mtype] = grid:NewDense(unitName and 0 or 1)
		self.NETWORK_DATA[mtype] = { AREA = { unitName == nil and grid.gridArea or nil }, METALS = {}, GEOS = {} }
	end
	local FINE_OF = {} ---@type table<string, table> mtype of FINE -> the class whose rows say where it passes
	for _, mtype in ipairs(FINE_MTYPES) do
		local defID = FINE_EXAMPLES[mtype] and self:exampleID(FINE_EXAMPLES[mtype])
		if defID then
			local CLASS = self:moveClass(mtype, defID)
			FINE_OF[mtype] = self:sameRules(SCANNED, CLASS)
			if not FINE_OF[mtype] then
				CLASS.fineOnly = true
				SCANNED[#SCANNED + 1] = CLASS
				FINE_OF[mtype] = CLASS
			end
		else
			FINE_OF[mtype] = self.CLASSES[mtype] and not self.CLASSES[mtype].everywhere and self.CLASSES[mtype] or nil
		end
	end
	local SEA = self:newFine(FINE_OF)
	--PROFILE: steep, the percent of the squares of FINE on dry land (height 0 or more) steeper than SLOPE_BANDS[1];
	--area, elmos squared of the map. dry, steepSquares: their counts
	self.PROFILE = { steep = 0, area = grid.elmoMapSizeX * grid.elmoMapSizeZ, dry = 0, steepSquares = 0 }
	self:scanSquares(SCANNED, SEA)
	self.FINE.seaSquares = SEA.fineSquares
	local PROFILE = self.PROFILE
	PROFILE.steep = PROFILE.dry > 0 and 100 * PROFILE.steepSquares / PROFILE.dry or 0
	for _, CLASS in ipairs(SCANNED) do
		if CLASS.fineOnly then
			CLASS.SCAN, CLASS.FINE_COUNT = nil, nil
		else
			self:components(CLASS)
			self:steps(CLASS)
		end
	end
end

local function sameKeys(A, B) --every key of A is in B
	for key in pairs(A) do
		if B[key] == nil then
			return false
		end
	end
	return true
end

function MapGM:sameRules(CLASSES, CLASS) --the first of CLASSES that passes where CLASS passes by the same rules, or nil
	for _, OTHER in ipairs(CLASSES) do
		local same = OTHER.kind == CLASS.kind and OTHER.maxSlope == CLASS.maxSlope and OTHER.depth == CLASS.depth
		if
			same
			and sameKeys(OTHER.STOPS or {}, CLASS.STOPS or {})
			and sameKeys(CLASS.STOPS or {}, OTHER.STOPS or {})
		then
			return OTHER
		end
	end
end

function MapGM:moveClass(mtype, defID) --how the example goes, from its moveDef as the engine has it
	local moveDef = UnitDefs[defID].moveDef ---@type table smClass, maxSlope and depth as the engine uses them
	local CLASS = { mtype = mtype, kind = KINDS[moveDef.smClass], maxSlope = moveDef.maxSlope, depth = moveDef.depth }
	CLASS.defID = defID
	CLASS.STOPS = self:stoppingTypes(moveDef.smClass)
	return CLASS
end

function MapGM:newClass(mtype, unitName) --the class of a mtype, with its components; nil without its example
	local defID = self:exampleID(unitName)
	if not defID then
		return
	end
	local CLASS = self:moveClass(mtype, defID)
	CLASS.CELL_COMPONENTS = {} ---@type table<integer, number[]> index -> component, squares... of the cells with more than one
	--the parts, numbered cell by cell, the ones of a cell in a row, the largest first
	CLASS.nodes = 0
	CLASS.FIRST_NODE = self:zeros() --index -> the first part of the cell, 0 if none
	CLASS.PARTS = self:zeros() --index -> how many
	CLASS.CELL = {} ---@type integer[] part -> index of its cell
	CLASS.COMP = {} ---@type integer[] part -> its component
	CLASS.SPOT = {} ---@type integer[] part -> its square closest to the centre of the cell: row * cellSquares + column
	CLASS.NEAR = {} ---@type table<integer, integer[]> part -> the parts one step from it, in the cells next to its own
	--part -> part of the cell next on X or Z -> the squares along their border where both are: first, last...
	CLASS.PORTALS = {} ---@type table<integer, table<integer, integer[]>>
	--index -> the runs of the parts that are not the first, for the cells with more than one: a string, see BYTE
	CLASS.RUNS = {} ---@type table<integer, string>
	--index -> a component that crosses its border with the next cell on X, 0 if none; and the others, if any
	CLASS.CROSS_X, CLASS.MORE_X = self:zeros(), {}
	CLASS.CROSS_Z, CLASS.MORE_Z = self:zeros(), {} --the same with the next cell on Z
	CLASS.count = 0 --of its components
	CLASS.FEW = {} ---@type table<integer, integer> index -> the main component of a cell with too little room for NETWORKS
	return CLASS
end

function MapGM:zeros() --a new list of 0 for every cell
	local LIST = {}
	for i = 1, self.ai.gridgm.gridArea do
		LIST[i] = 0
	end
	return LIST
end

function MapGM:stoppingTypes(smClass) --the terrain types where smClass has speed 0, nil if none: then no type is read
	local STOPS
	for terrainType = 0, TERRAIN_TYPES - 1 do
		local _, _, _, tank, kbot, hover, ship = Spring.GetTerrainTypeData(terrainType)
		local speed = smClass == 0 and tank or smClass == 1 and kbot or smClass == 2 and hover or ship
		if speed <= 0 then
			STOPS = STOPS or {}
			STOPS[terrainType] = true
		end
	end
	return STOPS
end

-- the scan: one pass on the rows of squares for every class, with the heights read once

--a run is a stretch of passable squares in a row; the runs that touch on a side are in the same set of a union-find,
--and a run that touches none of the row before begins a set
function MapGM:newScan(CLASS)
	CLASS.ROWS = {} ---@type table<integer, integer[]> row of squares (from 0) -> its runs, kept (keepRow)
	CLASS.SCAN = {
		PARENT = {}, --node -> its parent
		AREA = {}, --node -> the squares counted with it
		nodes = 0,
		A = {}, --the first square of every run of the row
		B = {}, --the last one
		NODE = {}, --the root of the run when the row was joined
		n = 0,
		LAST_A = {}, --the same for the row before
		LAST_B = {},
		LAST_NODE = {},
		lastN = 0,
		CELL_NODE = {}, --index -> the roots in the cell and their squares
		CELL_AREA = {},
		CELL_MORE = {},
		CROSS_X = {}, --index -> the roots across the borders
		MORE_X = {},
		CROSS_Z = {},
		MORE_Z = {},
		BAND = {}, --the runs of the row of cells being scanned: z, a, b, root...
		bandN = 0,
		PART_ROOT = {}, --part -> the root of its squares
		BELOW = {}, --X -> column -> the part on the last row of the cell above, 0 if none
	}
end

--the runs of the row qz in CLASS.ROWS[qz]: first and last square of each, in a row. squarePasses reads them
local function keepRow(CLASS, qz)
	local SCAN, ROW = CLASS.SCAN, {}
	local A, B = SCAN.A, SCAN.B
	for k = 1, SCAN.n do
		ROW[2 * k - 1], ROW[2 * k] = A[k], B[k]
	end
	CLASS.ROWS[qz] = ROW
end

function MapGM:scanSquares(CLASSES, SEA) --SEA: the runs of the sea, made from the heights, as newFine returns it
	local sideX, sideZ = self.squaresX, self.squaresZ
	local TOP, BOTTOM, HEIGHTS, SLOPES, TYPES = {}, {}, {}, {}, {} --TOP and BOTTOM: the corners, by square from 0
	local readTypes = false
	for _, CLASS in ipairs(CLASSES) do
		readTypes = readTypes or CLASS.STOPS ~= nil
		self:newScan(CLASS)
	end
	local SEA_A, SEA_B, seaLevel = SEA.SCAN.A, SEA.SCAN.B, -SEA.depth
	Toolbox.ReadCorners(TOP, TOP, 0, sideX, sideZ, 0)
	for qz = 0, sideZ - 1 do
		Toolbox.ReadCorners(BOTTOM, TOP, qz + 1, sideX, sideZ, 0)
		local left = TOP[0] > BOTTOM[0] and TOP[0] or BOTTOM[0]
		local n, open = 0, false --the runs of the sea, as rowRuns makes them
		for qx = 0, sideX - 1 do
			local top, bottom = TOP[qx + 1], BOTTOM[qx + 1]
			local right = top > bottom and top or bottom
			local height = left > right and left or right
			HEIGHTS[qx] = height
			left = right
			if (height < seaLevel) ~= open then
				open = not open
				if open then
					n = n + 1
					SEA_A[n] = qx
				else
					SEA_B[n] = qx - 1
				end
			end
		end
		if open then
			SEA_B[n] = sideX - 1
		end
		SEA.SCAN.n = n
		self:fineRow(SEA, qz)
		if qz % SLOPE_SQUARES == 0 then
			self:readSlopes(qz * SQUARE + SLOPE_SQUARE / 2, SLOPES, readTypes and TYPES)
		end
		if qz % FINE_SQUARES == 0 then
			self:fineSlopes(qz / FINE_SQUARES, HEIGHTS, SLOPES)
		end
		for _, CLASS in ipairs(CLASSES) do
			self:rowRuns(CLASS, HEIGHTS, SLOPES, TYPES)
			if CLASS.fineBit then
				self:fineRow(CLASS, qz)
			end
			if not CLASS.fineOnly then
				keepRow(CLASS, qz)
				self:joinRow(CLASS, qz)
			end
		end
		TOP, BOTTOM = BOTTOM, TOP
	end
end

--the slope and the terrain type of every square of the row of the slope map at z, by square; the types if TYPES
function MapGM:readSlopes(z, SLOPES, TYPES)
	local getNormal, getInfo = Spring.GetGroundNormal, Spring.GetGroundInfo
	local slope, terrainType
	for qx = 0, self.squaresX - 1 do
		if qx % SLOPE_SQUARES == 0 then
			local x = qx * SQUARE + SLOPE_SQUARE / 2
			slope = select(4, getNormal(x, z))
			if TYPES then
				terrainType = getInfo(x, z) --the first value: the engine drops ix, iz (its doc lists them)
			end
		end
		SLOPES[qx] = slope
		if TYPES then
			TYPES[qx] = terrainType
		end
	end
end

--the slope of every square of FINE of the row fz in PASS, over the bits, and its count in PROFILE; read on the first
--row of squares of the row of FINE, at the first square of each square of FINE (the same square of the slope map while
--FINE_SQUARES is SLOPE_SQUARES)
function MapGM:fineSlopes(fz, HEIGHTS, SLOPES)
	local FINE, PROFILE = self.FINE, self.PROFILE
	if fz >= FINE.sideZ then
		return
	end
	local PASS, unit, base = FINE.PASS, FINE.slopeUnit, fz * FINE.sideX + 1
	local acos, floor, toDegrees, band = math.acos, math.floor, 180 / math.pi, SLOPE_BANDS[1]
	local dry, steep = PROFILE.dry, PROFILE.steepSquares
	for fx = 0, FINE.sideX - 1 do
		local qx = fx * FINE_SQUARES
		local slope = SLOPES[qx] --1 - the y of the normal: from 0 to 1
		slope = slope < 0 and 0 or slope > 1 and 1 or slope
		local degrees = acos(1 - slope) * toDegrees
		PASS[base + fx] = PASS[base + fx] + floor(degrees * SLOPE_STEPS + 0.5) * unit
		if HEIGHTS[qx] >= 0 then
			dry = dry + 1
			if degrees > band then
				steep = steep + 1
			end
		end
	end
	PROFILE.dry, PROFILE.steepSquares = dry, steep
end

function MapGM:rowRuns(CLASS, HEIGHTS, SLOPES, TYPES) --the runs of a row in A and B
	local SCAN = CLASS.SCAN
	local A, B = SCAN.A, SCAN.B
	local n, open = 0, false
	local last = self.squaresX - 1
	for qx = 0, last do
		local can = passes(CLASS, HEIGHTS[qx], SLOPES[qx], TYPES[qx])
		if can ~= open then
			if can then
				n = n + 1
				A[n] = qx
			else
				B[n] = qx - 1
			end
			open = can
		end
	end
	if open then
		B[n] = last
	end
	SCAN.n = n
end

--join the runs of the row qz to the runs of the row before that share a side with them, and count them
function MapGM:joinRow(CLASS, qz)
	local SCAN, cellSquares = CLASS.SCAN, self.cellSquares
	local PARENT, AREA = SCAN.PARENT, SCAN.AREA
	local A, B, NODE = SCAN.A, SCAN.B, SCAN.NODE
	local LAST_A, LAST_B, LAST_NODE, lastN = SCAN.LAST_A, SCAN.LAST_B, SCAN.LAST_NODE, SCAN.lastN
	local cellBorder = qz > 0 and qz % cellSquares == 0
	local first = 1 --the first run of the row before that can touch the run
	for k = 1, SCAN.n do
		local a, b = A[k], B[k]
		while first <= lastN and LAST_B[first] < a do
			first = first + 1
		end
		local node = nil
		local j = first
		while j <= lastN and LAST_A[j] <= b do
			local root = find(PARENT, LAST_NODE[j])
			if not node then
				node = root
			elseif root ~= node then
				node = union(PARENT, node, root)
			end
			if cellBorder then
				self:crossZ(SCAN, math.max(a, LAST_A[j]), math.min(b, LAST_B[j]), qz, node)
			end
			j = j + 1
		end
		if not node then
			node = SCAN.nodes + 1
			SCAN.nodes = node
			PARENT[node] = node
			AREA[node] = 0
		end
		NODE[k] = node
		AREA[node] = AREA[node] + b - a + 1
		self:countRun(SCAN, qz, a, b, node)
	end
	SCAN.A, SCAN.B, SCAN.NODE, SCAN.LAST_A, SCAN.LAST_B, SCAN.LAST_NODE = LAST_A, LAST_B, LAST_NODE, A, B, NODE
	SCAN.lastN = SCAN.n
	if qz % cellSquares == cellSquares - 1 then
		self:endBand(CLASS, math.floor(qz / cellSquares) + 1)
	end
end

function MapGM:countRun(SCAN, qz, a, b, node) --the squares of a run in its cells, the borders on X it crosses, the band
	local grid = self.ai.gridgm
	local cellSquares = self.cellSquares
	local PARENT = SCAN.PARENT
	local Z = math.floor(qz / cellSquares) + 1
	for X = math.floor(a / cellSquares) + 1, math.floor(b / cellSquares) + 1 do
		local i = grid:GridToIndex(X, Z)
		local last = X * cellSquares - 1 --of the cell
		local from, to = math.max(a, last - cellSquares + 1), math.min(b, last)
		addRoot(PARENT, SCAN.CELL_NODE, SCAN.CELL_MORE, i, node, SCAN.CELL_AREA, to - from + 1)
		if b > last then
			addRoot(PARENT, SCAN.CROSS_X, SCAN.MORE_X, i, node)
		end
	end
	local BAND, bandN = SCAN.BAND, SCAN.bandN
	BAND[bandN + 1], BAND[bandN + 2], BAND[bandN + 3], BAND[bandN + 4] = qz, a, b, node
	SCAN.bandN = bandN + 4
end

function MapGM:crossZ(SCAN, from, to, qz, node) --squares from, to of the row qz touch the row before: the borders on Z
	local grid = self.ai.gridgm ---@type table
	local cellSquares = self.cellSquares
	local Z = qz / cellSquares --the cell before the border
	for X = math.floor(from / cellSquares) + 1, math.floor(to / cellSquares) + 1 do
		addRoot(SCAN.PARENT, SCAN.CROSS_Z, SCAN.MORE_Z, grid:GridToIndex(X, Z), node)
	end
end

-- FINE: the passable squares of some mtypes on a finer grid than the cells, for the passages narrower than a cell

--FINE: size, its elmos on a side; sideX, sideZ, its squares; PASS, by square fz * sideX + fx + 1 (from 0), the sum of
--the bits of the mtypes that pass on all its squares of 8 elmos, and of seaBit if they are all sea, plus its slope in
--steps of a degree times slopeUnit (FineSlope): a reading % (2 * bit) >= bit is still right; BIT, mtype -> its bit;
--seaBit, after the bits of the mtypes; slopeUnit, the bit after seaBit; slopeSteps, SLOPE_STEPS; seaDepth, SEA_DEPTH;
--seaSquares, the squares of the sea
function MapGM:newFine(FINE_OF) --FINE, and the class of the sea for scanSquares
	local sideX, sideZ = math.floor(self.squaresX / FINE_SQUARES), math.floor(self.squaresZ / FINE_SQUARES)
	self.FINE = { size = FINE_SQUARES * SQUARE, sideX = sideX, sideZ = sideZ, PASS = {}, BIT = {} }
	for k = 1, sideX * sideZ do
		self.FINE.PASS[k] = 0
	end
	for n, mtype in ipairs(FINE_MTYPES) do
		self.FINE.BIT[mtype] = 2 ^ (n - 1)
		if FINE_OF[mtype] then
			self:fineCounts(FINE_OF[mtype], 2 ^ (n - 1))
		end
	end
	local defID = self:exampleID(SEA_EXAMPLE)
	--SCAN as a class has it, for fineRow; with no example no square is sea
	local SEA = { SCAN = { A = {}, B = {}, n = 0 }, depth = defID and UnitDefs[defID].moveDef.depth or math.huge }
	self:fineCounts(SEA, 2 ^ #FINE_MTYPES)
	self.FINE.seaBit, self.FINE.seaDepth = SEA.fineBit, SEA.depth
	self.FINE.slopeUnit, self.FINE.slopeSteps = 2 ^ (#FINE_MTYPES + 1), SLOPE_STEPS
	return SEA
end

function MapGM:fineCounts(CLASS, bit) --the rows of CLASS give bit to the squares of FINE where it passes
	CLASS.fineBit = (CLASS.fineBit or 0) + bit
	CLASS.fineSquares = 0
	if not CLASS.FINE_COUNT then
		--fx -> in the row of FINE being scanned, the change at fx of the rows where a run covers all of a square of
		--FINE: their sum from 0 to fx is the number of those rows for fx
		CLASS.FINE_COUNT = {} ---@type integer[]
		for fx = 0, self.FINE.sideX do
			CLASS.FINE_COUNT[fx] = 0
		end
	end
end

--the squares of FINE all inside a run of the row qz; at the last row of a row of FINE, the squares covered so in all its
--rows pass. The runs are as long as they can be, so a square of FINE covered by two runs is not
function MapGM:fineRow(CLASS, qz)
	local CHANGE, A, B = CLASS.FINE_COUNT, CLASS.SCAN.A, CLASS.SCAN.B
	local sideX = self.FINE.sideX
	for k = 1, CLASS.SCAN.n do
		local first, after = math.ceil(A[k] / FINE_SQUARES), math.floor((B[k] + 1) / FINE_SQUARES)
		after = after < sideX and after or sideX
		if first < after then
			CHANGE[first] = CHANGE[first] + 1
			CHANGE[after] = CHANGE[after] - 1
		end
	end
	if qz % FINE_SQUARES ~= FINE_SQUARES - 1 then
		return
	end
	local fz = (qz - FINE_SQUARES + 1) / FINE_SQUARES
	if fz >= self.FINE.sideZ then
		return
	end
	local PASS, bit = self.FINE.PASS, CLASS.fineBit
	local base, squares, rows = fz * sideX + 1, CLASS.fineSquares, 0
	for fx = 0, sideX - 1 do
		rows = rows + CHANGE[fx]
		CHANGE[fx] = 0
		if rows == FINE_SQUARES then
			PASS[base + fx] = PASS[base + fx] + bit
			squares = squares + 1
		end
	end
	CHANGE[sideX] = 0
	CLASS.fineSquares = squares
end

function MapGM:FinePasses(mtype, fx, fz) --mtype passes on the square fx, fz of FINE (from 0); false out of it, or not in FINE
	local FINE = self.FINE
	local bit = FINE.BIT[mtype]
	if not bit or fx < 0 or fz < 0 or fx >= FINE.sideX or fz >= FINE.sideZ then
		return false
	end
	return FINE.PASS[fz * FINE.sideX + fx + 1] % (2 * bit) >= bit
end

function MapGM:FineSlope(k) --degrees, in steps of 1 / SLOPE_STEPS: the slope of the square k of FINE, fz * sideX + fx + 1
	local FINE = self.FINE
	return math.floor(FINE.PASS[k] / FINE.slopeUnit) / SLOPE_STEPS
end

-- the parts: made at the end of every row of cells, from its runs

function MapGM:newScratch() --the tables of the parts of a cell, made once and used again for every cell
	local cellSquares = self.cellSquares
	self.SCRATCH = {
		BY_CELL = {}, --X -> the runs of the cell: row, first, last square from its corner, root...; and n their length
		PARENT = {}, --run -> its parent
		PLACE = {}, --root run -> the place of its part in the cell
		SIZE = {}, --place -> squares
		SPOT = {}, --place -> the square closest to the centre
		LEAST = {}, --place -> its distance
		ROOT = {}, --place -> the root of the scan of its squares
		ORDER = {}, --place -> the part it becomes: the largest changes place with the first
		LEFT = {}, --row -> the part on the first column, 0 if none
		RIGHT = {}, --the same on the last column
		LAST_RIGHT = {}, --the same of the cell before on X
		TOP = {}, --column -> the part on the first row
		BOTTOM = {}, --the same on the last row
		BYTES = {}, ---@type number[] the bytes of a string of runs
	}
	for X = 1, self.ai.gridgm.gridSideX do
		self.SCRATCH.BY_CELL[X] = { n = 0 }
	end
	for k = 0, cellSquares - 1 do
		self.SCRATCH.LAST_RIGHT[k] = 0
	end
end

--at the end of a row of cells, the parts of every cell of it, and the portals to the cells before on X and on Z
function MapGM:endBand(CLASS, Z)
	local grid = self.ai.gridgm ---@type table
	local cellSquares = self.cellSquares
	local SCAN, SCRATCH = CLASS.SCAN, self.SCRATCH
	local BAND, BY_CELL = SCAN.BAND, SCRATCH.BY_CELL
	local top = (Z - 1) * cellSquares --the first row of the cell
	for k = 1, SCAN.bandN, 4 do
		local qz, a, b, node = BAND[k], BAND[k + 1], BAND[k + 2], BAND[k + 3]
		for X = math.floor(a / cellSquares) + 1, math.floor(b / cellSquares) + 1 do
			local LIST = BY_CELL[X]
			local n = LIST.n
			local left = (X - 1) * cellSquares
			LIST[n + 1], LIST[n + 4] = qz - top, node
			LIST[n + 2], LIST[n + 3] = math.max(a, left) - left, math.min(b, left + cellSquares - 1) - left
			LIST.n = n + 4
		end
	end
	SCAN.bandN = 0
	for k = 0, cellSquares - 1 do
		SCRATCH.LAST_RIGHT[k] = 0
	end
	for X = 1, grid.gridSideX do
		self:cellParts(CLASS, grid:GridToIndex(X, Z), BY_CELL[X])
		self:portals(CLASS, X)
		BY_CELL[X].n = 0
	end
end

function MapGM:joinRuns(LIST) --the runs of a cell that touch by a side in the same set of SCRATCH.PARENT
	local PARENT = self.SCRATCH.PARENT
	local first, last = 1, 0 --the runs of the row before the one of the run
	local row, start = -2, 1
	for r = 1, LIST.n / 4 do
		local k = 4 * r - 3
		PARENT[r] = r
		if LIST[k] ~= row then
			if LIST[k] == row + 1 then
				first, last = start, r - 1
			else
				first, last = 1, 0
			end
			row, start = LIST[k], r
		end
		for other = first, last do
			local m = 4 * other - 3
			if LIST[m + 1] <= LIST[k + 2] and LIST[m + 2] >= LIST[k + 1] then
				local root, otherRoot = find(PARENT, r), find(PARENT, other)
				if root ~= otherRoot then
					union(PARENT, root, otherRoot)
				end
			end
		end
	end
end

--the places of the parts of the joined runs, in the order of their first run: SIZE, SPOT and ROOT; how many
function MapGM:measureParts(LIST)
	local SCRATCH = self.SCRATCH
	local PARENT, PLACE, SIZE = SCRATCH.PARENT, SCRATCH.PLACE, SCRATCH.SIZE
	local SPOT, LEAST, ROOT = SCRATCH.SPOT, SCRATCH.LEAST, SCRATCH.ROOT
	local cellSquares = self.cellSquares
	local middle = cellSquares / 2 - 0.5 --the centre of the cell, in squares from its corner
	local before = math.floor(middle) --of two columns as close, the lower
	local count = 0
	for r = 1, LIST.n / 4 do
		local k = 4 * r - 3
		local row, from, to = LIST[k], LIST[k + 1], LIST[k + 2]
		local root = find(PARENT, r)
		if root == r then --the root is the first run of its set
			count = count + 1
			PLACE[r], SIZE[count], LEAST[count], ROOT[count] = count, 0, math.huge, LIST[k + 3]
		end
		local place = PLACE[root]
		SIZE[place] = SIZE[place] + to - from + 1
		local column = from > before and from or to < before and to or before
		local distance = (row - middle) * (row - middle) + (column - middle) * (column - middle)
		if distance < LEAST[place] then --of two squares as close, the one of the lower row
			SPOT[place], LEAST[place] = row * cellSquares + column, distance
		end
	end
	return count
end

--the parts of the cell i from its runs: new nodes, the largest first, and their runs if more than one
function MapGM:cellParts(CLASS, i, LIST)
	local SCRATCH = self.SCRATCH
	local LEFT, RIGHT, TOP, BOTTOM = SCRATCH.LEFT, SCRATCH.RIGHT, SCRATCH.TOP, SCRATCH.BOTTOM
	for k = 0, self.cellSquares - 1 do
		LEFT[k], RIGHT[k], TOP[k], BOTTOM[k] = 0, 0, 0, 0
	end
	if LIST.n == 0 then
		return
	end
	self:joinRuns(LIST)
	local count = self:measureParts(LIST)
	local SIZE, ORDER = SCRATCH.SIZE, SCRATCH.ORDER
	local largest = 1
	for place = 1, count do
		ORDER[place] = place
		if SIZE[place] > SIZE[largest] then
			largest = place
		end
	end
	ORDER[1], ORDER[largest] = largest, 1
	local base = CLASS.nodes
	CLASS.nodes = base + count
	CLASS.FIRST_NODE[i], CLASS.PARTS[i] = base + 1, count
	for place = 1, count do
		local node = base + ORDER[place] --[[@as integer]]
		CLASS.CELL[node], CLASS.SPOT[node] = i, SCRATCH.SPOT[place]
		CLASS.SCAN.PART_ROOT[node] = SCRATCH.ROOT[place]
		CLASS.NEAR[node], CLASS.PORTALS[node] = {}, {}
	end
	self:cellEdges(CLASS, i, LIST, base)
end

--the parts of the runs of the cell on its edges, and the string of the runs of the parts that are not the first
function MapGM:cellEdges(CLASS, i, LIST, base)
	local SCRATCH = self.SCRATCH
	local PARENT, PLACE, ORDER, BYTES = SCRATCH.PARENT, SCRATCH.PLACE, SCRATCH.ORDER, SCRATCH.BYTES
	local LEFT, RIGHT, TOP, BOTTOM = SCRATCH.LEFT, SCRATCH.RIGHT, SCRATCH.TOP, SCRATCH.BOTTOM
	local last = self.cellSquares - 1
	local bytes = 0
	for r = 1, LIST.n / 4 do
		local k = 4 * r - 3
		local row, from, to = LIST[k], LIST[k + 1], LIST[k + 2]
		local part = ORDER[PLACE[find(PARENT, r)]]
		if from == 0 then
			LEFT[row] = base + part
		end
		if to == last then
			RIGHT[row] = base + part
		end
		if row == 0 or row == last then
			local EDGE = row == 0 and TOP or BOTTOM
			for column = from, to do
				EDGE[column] = base + part
			end
		end
		if part > 1 then
			BYTES[bytes + 1], BYTES[bytes + 2], BYTES[bytes + 3] = row, from, to
			BYTES[bytes + 4], BYTES[bytes + 5] = math.floor((part - 1) / BYTE), (part - 1) % BYTE
			bytes = bytes + 5
		end
	end
	if CLASS.PARTS[i] > 1 then
		CLASS.RUNS[i] = string.char(unpack(BYTES, 1, bytes) --[[@as integer]])
	end
end

--the portals of the cell in the column X of the band to the cell before on X and the one above, and keep its edges
function MapGM:portals(CLASS, X)
	local SCRATCH = self.SCRATCH
	local LEFT, RIGHT, TOP, BOTTOM = SCRATCH.LEFT, SCRATCH.RIGHT, SCRATCH.TOP, SCRATCH.BOTTOM
	local LAST_RIGHT = SCRATCH.LAST_RIGHT
	local ABOVE = CLASS.SCAN.BELOW[X]
	if not ABOVE then
		ABOVE = {}
		CLASS.SCAN.BELOW[X] = ABOVE
	end
	for k = 0, self.cellSquares - 1 do
		self:portal(CLASS, LAST_RIGHT[k], LEFT[k], k)
		self:portal(CLASS, ABOVE[k] or 0, TOP[k], k)
		LAST_RIGHT[k], ABOVE[k] = RIGHT[k], BOTTOM[k]
	end
end

function MapGM:portal(CLASS, a, b, k) --the square k along the border of the cells of the parts a and b, 0 for none
	if a == 0 or b == 0 then
		return
	end
	local LIST = CLASS.PORTALS[a][b]
	if not LIST then
		LIST = { k, k }
		CLASS.PORTALS[a][b], CLASS.PORTALS[b][a] = LIST, LIST
		CLASS.NEAR[a][#CLASS.NEAR[a] + 1] = b
		CLASS.NEAR[b][#CLASS.NEAR[b] + 1] = a
	elseif LIST[#LIST] == k - 1 then
		LIST[#LIST] = k
	else
		LIST[#LIST + 1], LIST[#LIST + 2] = k, k
	end
end

--the diagonal steps of the parts, through a part of a cell at their sides, after the straight ones in NEAR
function MapGM:steps(CLASS)
	local grid = self.ai.gridgm
	local CELL, NEAR, PORTALS = CLASS.CELL, CLASS.NEAR, CLASS.PORTALS
	local SEEN = {} ---@type table<integer, integer> part -> the last part it was added to
	for node = 1, CLASS.nodes do
		local near = NEAR[node]
		local X, Z = grid:IndexToGrid(CELL[node])
		for k = 1, #near do --the straight steps: the diagonals are added after them
			local side = near[k]
			if not PORTALS[node][side] then
				break
			end
			for _, other in ipairs(NEAR[side]) do
				if PORTALS[side][other] and SEEN[other] ~= node then
					local nextX, nextZ = grid:IndexToGrid(CELL[other])
					if nextX ~= X and nextZ ~= Z then
						SEEN[other] = node
						near[#near + 1] = other
					end
				end
			end
		end
	end
end

-- the components: numbered in the order of their first square, row after row

function MapGM:components(CLASS)
	local grid = self.ai.gridgm ---@type table
	local SCAN = CLASS.SCAN
	local PARENT, AREA = SCAN.PARENT, SCAN.AREA
	local NUMBER, SQUARES = {}, {} --root -> number of the component; number -> squares
	local count = 0
	for node = 1, SCAN.nodes do
		local root = find(PARENT, node)
		if root == node then --the root is the first node of its set: numbered before the others
			count = count + 1
			NUMBER[node] = count
			SQUARES[count] = 0
		end
		local n = NUMBER[root]
		SQUARES[n] = SQUARES[n] + AREA[node]
	end
	CLASS.count = count
	local cellArea = self.cellSquares * self.cellSquares
	local AREAS = self.NETWORK_DATA[CLASS.mtype].AREA
	for n = 1, count do
		AREAS[n] = SQUARES[n] / cellArea
	end
	for i = 1, grid.gridArea do
		if SCAN.CELL_NODE[i] then
			self:cellComponents(CLASS, NUMBER, i)
		end
	end
	for node = 1, CLASS.nodes do
		CLASS.COMP[node] = NUMBER[find(PARENT, SCAN.PART_ROOT[node])]
	end
	for i = 1, grid.gridArea do
		self:borderComponents(SCAN.CROSS_X, SCAN.MORE_X, CLASS.CROSS_X, CLASS.MORE_X, PARENT, NUMBER, i)
		self:borderComponents(SCAN.CROSS_Z, SCAN.MORE_Z, CLASS.CROSS_Z, CLASS.MORE_Z, PARENT, NUMBER, i)
	end
	CLASS.SCAN = nil
	CLASS.FINE_COUNT = nil
end

function MapGM:cellComponents(CLASS, NUMBER, i) --the components of the cell i: PASSABLE, NETWORKS and their list
	local SCAN = CLASS.SCAN
	local PARENT, MORE = SCAN.PARENT, SCAN.CELL_MORE[i]
	local first, squares = NUMBER[find(PARENT, SCAN.CELL_NODE[i])], SCAN.CELL_AREA[i]
	local LIST = nil ---@type number[]? component, squares...
	for k = 1, MORE and #MORE or 0, 2 do
		LIST = LIST or { first, squares }
		self:addSquares(LIST, NUMBER[find(PARENT, MORE[k])], MORE[k + 1])
	end
	local main = first ---@type number
	if LIST and #LIST > 2 then
		self:sortPairs(LIST)
		local most = 0 ---@type number
		squares = 0
		for m = 1, #LIST, 2 do
			local area = LIST[m + 1] --[[@as number]]
			squares = squares + area
			if area > most then --the first of two as large is the lower number
				main, most = LIST[m], area
			end
		end
		CLASS.CELL_COMPONENTS[i] = LIST
	elseif LIST then
		squares = LIST[2]
	end
	self.TERRAIN.PASSABLE[CLASS.mtype]:Set(i, squares / (self.cellSquares * self.cellSquares))
	if squares / (self.cellSquares * self.cellSquares) > PASSABLE_FRACTION then
		self.NETWORKS[CLASS.mtype]:Set(i, main)
	else
		CLASS.FEW[i] = main
	end
end

function MapGM:addSquares(LIST, n, squares) --to the component n in LIST, or a new pair at the end
	for m = 1, #LIST, 2 do
		if LIST[m] == n then
			LIST[m + 1] = LIST[m + 1] + squares
			return
		end
	end
	LIST[#LIST + 1] = n
	LIST[#LIST + 1] = squares
end

function MapGM:sortPairs(LIST) --a flat list of pairs in order of their first value; it is short
	for m = 3, #LIST, 2 do
		local key, value = LIST[m], LIST[m + 1]
		local k = m - 2
		while k >= 1 and LIST[k] > key do
			LIST[k + 2], LIST[k + 3] = LIST[k], LIST[k + 1]
			k = k - 2
		end
		LIST[k + 2], LIST[k + 3] = key, value
	end
end

function MapGM:borderComponents(FIRST, MORE, OUT_FIRST, OUT_MORE, PARENT, NUMBER, i)
	if not FIRST[i] then
		return
	end
	local first = NUMBER[find(PARENT, FIRST[i])]
	OUT_FIRST[i] = first
	local LIST = nil
	for k = 1, MORE[i] and #MORE[i] or 0 do
		local n = NUMBER[find(PARENT, MORE[i][k])]
		if n ~= first and not (LIST and self:holds(LIST, n)) then
			LIST = LIST or {}
			LIST[#LIST + 1] = n
		end
	end
	OUT_MORE[i] = LIST
end

function MapGM:holds(LIST, n)
	for k = 1, LIST and #LIST or 0 do
		if LIST[k] == n then
			return true
		end
	end
	return false
end

-- reading the components

--the square qx, qz (from 0) passes: in a run of its row, as the scan in Init read the terrain. The components are of
--that terrain too: where it is deformed later both stay as they were
function MapGM:squarePasses(CLASS, qx, qz)
	local ROW = CLASS.ROWS[qz]
	if not ROW then
		return false
	end
	local low, high = 1, #ROW / 2 --the runs; the last one that begins at qx or before holds it, if any
	while low <= high do
		local mid = math.floor((low + high) / 2)
		if ROW[2 * mid - 1] > qx then
			high = mid - 1
		elseif ROW[2 * mid] < qx then
			low = mid + 1
		else
			return true
		end
	end
	return false
end

function MapGM:ComponentAt(mtype, x, z) --the number of the component of mtype on the square of x, z; 0 if it does not pass
	local grid = self.ai.gridgm
	local CLASS = self.CLASSES[mtype]
	if not CLASS or x < 0 or z < 0 or x >= grid.elmoMapSizeX or z >= grid.elmoMapSizeZ then
		return 0
	elseif CLASS.everywhere then
		return 1
	end
	local cellSquares = self.cellSquares
	local qx, qz = math.floor(x / SQUARE), math.floor(z / SQUARE)
	local i = grid:GridToIndex(math.floor(qx / cellSquares) + 1, math.floor(qz / cellSquares) + 1)
	return self:squareComponent(CLASS, i, qx, qz)
end

function MapGM:squareComponent(CLASS, i, qx, qz) --of the square qx, qz (from 0) in the cell i, 0 if it does not pass
	local node = self:squareNode(CLASS, i, qx, qz)
	return node == 0 and 0 or CLASS.COMP[node]
end

function MapGM:squareNode(CLASS, i, qx, qz) --the part of the square qx, qz (from 0) in the cell i, 0 if it does not pass
	local node = CLASS.FIRST_NODE[i]
	if node == 0 or not self:squarePasses(CLASS, qx, qz) then
		return 0
	end
	local RUNS = CLASS.RUNS[i]
	if not RUNS then
		return node
	end
	local cellSquares = self.cellSquares
	local row, column = qz % cellSquares, qx % cellSquares
	for k = 1, #RUNS, 5 do
		local runRow, from, to, high, low = string.byte(RUNS, k, k + 4)
		if runRow > row then
			break
		elseif runRow == row and from <= column and column <= to then
			return node + high * BYTE + low
		end
	end
	return node
end

function MapGM:PartAt(mtype, x, z) --the part of mtype on the square of x, z, a node of its CLASSES; 0 if none, or air
	local grid = self.ai.gridgm
	local CLASS = self.CLASSES[mtype]
	if not CLASS or CLASS.everywhere or x < 0 or z < 0 or x >= grid.elmoMapSizeX or z >= grid.elmoMapSizeZ then
		return 0
	end
	local cellSquares = self.cellSquares
	local qx, qz = math.floor(x / SQUARE), math.floor(z / SQUARE)
	local i = grid:GridToIndex(math.floor(qx / cellSquares) + 1, math.floor(qz / cellSquares) + 1)
	return self:squareNode(CLASS, i, qx, qz)
end

function MapGM:mainOf(CLASS, i) --the largest component in the cell i, 0 if none
	local main = self.NETWORKS[CLASS.mtype]:Get(i)
	return main > 0 and main or CLASS.FEW[i] or 0
end

function MapGM:Reachable(mtype, x1, z1, x2, z2) --true if mtype can go from x1, z1 to x2, z2, terrain only
	local component = self:ComponentAt(mtype, x1, z1)
	return component > 0 and component == self:ComponentAt(mtype, x2, z2)
end

function MapGM:ComponentsIn(mtype, i, OUT) --the components of mtype in the cell i, in OUT: component, squares...; their count
	local CLASS = self.CLASSES[mtype]
	local LIST = CLASS and CLASS.CELL_COMPONENTS and CLASS.CELL_COMPONENTS[i]
	local count = 0 ---@type number
	if LIST then
		for k = 1, #LIST do
			OUT[k] = LIST[k]
		end
		count = #LIST / 2
	elseif CLASS and self:mainOf(CLASS, i) > 0 then
		local cellArea = self.cellSquares * self.cellSquares
		OUT[1], OUT[2] = self:mainOf(CLASS, i), self.TERRAIN.PASSABLE[mtype]:Get(i) * cellArea
		count = 1
	end
	Toolbox.ClearTail(OUT, 2 * count)
	return count
end

function MapGM:border(CLASS, i, j) --the components that cross the border of the cells i and j, next on X or Z: first or 0, MORE
	local grid = self.ai.gridgm
	local X, Z = grid:IndexToGrid(i)
	local nextX, nextZ = grid:IndexToGrid(j)
	local low = nextX + nextZ < X + Z and j or i
	if X ~= nextX then
		return CLASS.CROSS_X[low], CLASS.MORE_X[low]
	end
	return CLASS.CROSS_Z[low], CLASS.MORE_Z[low]
end

function MapGM:throughSide(CLASS, i, side, j) --a component crosses the border of i with side and of side with j
	local first, MORE = self:border(CLASS, i, side)
	local otherFirst, OTHER_MORE = self:border(CLASS, side, j)
	if first == 0 or otherFirst == 0 then
		return false
	elseif first == otherFirst or self:holds(OTHER_MORE, first) then
		return true
	end
	for k = 1, MORE and #MORE or 0 do
		if MORE[k] == otherFirst or self:holds(OTHER_MORE, MORE[k]) then
			return true
		end
	end
	return false
end

--cells next to each other: true if a component crosses their border; for a diagonal, the same component crosses the
--borders with one of the two cells on its sides
function MapGM:Linked(mtype, i, j)
	local grid = self.ai.gridgm
	local CLASS = self.CLASSES[mtype]
	if not CLASS or not i or not j then
		return false
	end
	local X, Z = grid:IndexToGrid(i)
	local nextX, nextZ = grid:IndexToGrid(j)
	if math.abs(nextX - X) > 1 or math.abs(nextZ - Z) > 1 or i == j then
		return false
	elseif CLASS.everywhere then
		return true
	elseif X == nextX or Z == nextZ then
		return self:border(CLASS, i, j) ~= 0
	end
	return self:throughSide(CLASS, i, grid:GridToIndex(nextX, Z), j)
		or self:throughSide(CLASS, i, grid:GridToIndex(X, nextZ), j)
end

--the same for the component c: it crosses their border, or for a diagonal the borders with one of the cells on its sides
function MapGM:LinkedBy(mtype, i, j, c)
	local grid = self.ai.gridgm
	local CLASS = self.CLASSES[mtype]
	if not CLASS or not i or not j then
		return false
	end
	local X, Z = grid:IndexToGrid(i)
	local nextX, nextZ = grid:IndexToGrid(j)
	if math.abs(nextX - X) > 1 or math.abs(nextZ - Z) > 1 or i == j then
		return false
	elseif CLASS.everywhere then
		return c == 1
	elseif X == nextX or Z == nextZ then
		return self:crosses(CLASS, i, j, c)
	end
	local side, other = grid:GridToIndex(nextX, Z), grid:GridToIndex(X, nextZ)
	return self:crosses(CLASS, i, side, c) and self:crosses(CLASS, side, j, c)
		or self:crosses(CLASS, i, other, c) and self:crosses(CLASS, other, j, c)
end

function MapGM:crosses(CLASS, i, j, c) --the component c crosses the border of the cells i and j, next on X or Z
	local first, MORE = self:border(CLASS, i, j)
	return first == c or first ~= 0 and self:holds(MORE, c)
end

--x, z of the centre of the square of the component c in the cell i closest to the centre of the cell; nil if c is not
--there. Of two squares as close, the one of the lower row, and then of the lower column
function MapGM:PointIn(mtype, i, c)
	local CLASS = self.CLASSES[mtype]
	if not CLASS or not c or c <= 0 then
		return
	end
	local X, Z = self.ai.gridgm:IndexToGrid(i)
	local cellSquares = self.cellSquares
	local left, top = (X - 1) * cellSquares, (Z - 1) * cellSquares
	if CLASS.everywhere then
		if c == 1 then
			local middle = math.floor(cellSquares / 2 - 0.5)
			return (left + middle + 0.5) * SQUARE, (top + middle + 0.5) * SQUARE
		end
		return
	end
	local first = CLASS.FIRST_NODE[i]
	local middle = cellSquares / 2 - 0.5
	local best, least = nil, math.huge ---@type integer?, number
	for node = first, first + CLASS.PARTS[i] - 1 do
		if CLASS.COMP[node] == c then
			local place = CLASS.SPOT[node]
			local row, column = math.floor(place / cellSquares), place % cellSquares
			local distance = (row - middle) ^ 2 + (column - middle) ^ 2
			if distance < least or distance == least and place < best then
				best, least = place, distance
			end
		end
	end
	if best then
		return (left + best % cellSquares + 0.5) * SQUARE, (top + math.floor(best / cellSquares) + 0.5) * SQUARE
	end
end

-- RESOURCES

local function resetResources(CELL)
	CELL.METALS = {} --the metal spots of the cell
	CELL.GEOS = {} --the geo spots of the cell
	CELL.metal = 0 --the metal of all its metal spots
	CELL.group = nil --the number of its group in SPOT_GROUPS
end

function MapGM:resources() --the cells with metal or geo spots
	if Spring.GetGameRulesParam("mex_count") == -1 then --the spot finder found a metal map and gives no spots
		self.METALS = self:fillMetals()
	else
		self.METALS = self:simplifyMetals(self:metalSpots())
	end
	self.GEOS = self.map:GetGeoSpots()
	self.RESOURCES = self.ai.gridgm:NewLayer(resetResources) --never cleared: the spots stay for the whole game
	self:scanSpots(self.METALS, "METALS")
	self:scanSpots(self.GEOS, "GEOS")
end

function MapGM:metalSpots() --a new list of the metal spots, with the metal of each one
	local SPOTS = {}
	for n, spot in ipairs(self.map:GetMetalSpots()) do
		local metal = Spring.GetGameRulesParam("mex_metal" .. n) or 0 --written by api_resource_spot_finder in the same order
		SPOTS[n] = { x = spot.x, y = spot.y, z = spot.z, metal = metal }
	end
	return SPOTS
end

--a number from the GameID, the same on every client and different from game to game; 1 without one
local function gameSeed()
	local id = tostring(Game.gameID or Spring.GetGameRulesParam("GameID") or "")
	local seed = 0
	for k = 1, #id do
		seed = (seed * 31 + string.byte(id, k)) % 2147483646
	end
	return seed + 1
end

--in every square of 2 x 2 cells one cell at random among those of HAS where we build (BUILDABLE, BUILDABLE_SUB); the
--chance from the GameID (gameSeed), for the whole game. A new set of the cells chosen, and their count
function MapGM:chooseCells(HAS)
	local grid = self.ai.gridgm
	local SQUARES, ORDER = {}, {} ---@type table<integer, integer[]>, integer[] the cells of a square, the squares
	for i = 1, grid.gridArea do
		if HAS[i] and (self.BUILDABLE:Get(i) > 0 or self.BUILDABLE_SUB:Get(i) > 0) then
			local CELL = grid.CELLS[i]
			local square = math.floor((CELL.X - 1) / 2) * grid.gridSideZ + math.floor((CELL.Z - 1) / 2)
			local CELLS = SQUARES[square]
			if not CELLS then
				CELLS = {}
				SQUARES[square], ORDER[#ORDER + 1] = CELLS, square
			end
			CELLS[#CELLS + 1] = i
		end
	end
	local seed, CHOSEN = gameSeed(), {} ---@type integer, table<integer, true>
	for _, square in ipairs(ORDER) do
		local CELLS = SQUARES[square]
		seed = seed * 16807 % 2147483647 --Park and Miller
		CHOSEN[CELLS[seed % #CELLS + 1]] = true
	end
	return CHOSEN, #ORDER
end

--on a metal map (more than MAX_METALS spots) all the spots of the cells chosen among those with spots (chooseCells), in
--their order. Else SPOTS
function MapGM:simplifyMetals(SPOTS)
	self.metalMap = #SPOTS > MAX_METALS
	if not self.metalMap then
		return SPOTS
	end
	local grid = self.ai.gridgm
	local HAS = {} ---@type table<integer, true> the cells with a spot
	for _, spot in ipairs(SPOTS) do
		local i = grid:PosToIndex(spot)
		if i then
			HAS[i] = true
		end
	end
	local CHOSEN, chosen = self:chooseCells(HAS)
	local kept = {}
	for _, spot in ipairs(SPOTS) do
		if CHOSEN[grid:PosToIndex(spot) or 0] then
			kept[#kept + 1] = spot
		end
	end
	Spring.Echo("[SGO] metal map: " .. #SPOTS .. " spots, " .. chosen .. " cells chosen, " .. #kept .. " spots kept")
	return kept
end

--a metal map with no spots: the cells chosen among those with metal under the places of an extractor (chooseCells),
--filled with those places where there is metal and the extractor can be built. A new list of spots as metalSpots
function MapGM:fillMetals()
	self.metalMap = true
	local grid, defID = self.ai.gridgm, self:exampleID(MEX_EXAMPLE)
	if not defID then
		return {}
	end
	local step = UnitDefs[defID].xsize * Game.squareSize --elmos: its footprint
	local count = math.floor(grid.gridSize / step) --places on a side of a cell
	local first = (step - count * step) / 2 --from the centre of the cell (POS) to the centre of the first place
	local HAS = {} ---@type table<integer, true> the cells with metal under a place
	for i = 1, grid.gridArea do
		local POS = grid.CELLS[i].POS
		for k = 0, count * count - 1 do
			if
				self:metalUnder(POS.x + first + k % count * step, POS.z + first + math.floor(k / count) * step, step)
				> 0
			then
				HAS[i] = true
				break
			end
		end
	end
	local CHOSEN, chosen = self:chooseCells(HAS)
	local SPOTS = {}
	for i = 1, grid.gridArea do
		if CHOSEN[i] then
			local POS = grid.CELLS[i].POS
			for k = 0, count * count - 1 do
				local x, z = POS.x + first + k % count * step, POS.z + first + math.floor(k / count) * step
				local metal, y = self:metalUnder(x, z, step), self.map:GetGroundHeight(x, z)
				if metal > 0 and canBuild(defID, x, y, z) then
					SPOTS[#SPOTS + 1] = { x = x, y = y, z = z, metal = metal }
				end
			end
		end
	end
	Spring.Echo("[SGO] metal map with no spots: " .. chosen .. " cells chosen, " .. #SPOTS .. " places of extractors")
	return SPOTS
end

function MapGM:metalUnder(x, z, size) --the metal of the squares of the metal map under a square of size elmos at x, z
	local grid, square = self.ai.gridgm, Game.metalMapSquareSize
	local half = math.floor(size / square / 2) --squares of the metal map on each side of the one at the centre
	local cx, cz = math.floor(x / square), math.floor(z / square)
	local lastX, lastZ = math.floor(grid.elmoMapSizeX / square) - 1, math.floor(grid.elmoMapSizeZ / square) - 1
	local metal = 0
	for mx = math.max(cx - half, 0), math.min(cx + half, lastX) do
		for mz = math.max(cz - half, 0), math.min(cz + half, lastZ) do
			metal = metal + Spring.GetMetalAmount(mx, mz)
		end
	end
	return metal
end

function MapGM:scanSpots(SPOTS, field) --put the spots in the field list of their cells
	for _, spot in ipairs(SPOTS) do
		local i = self.ai.gridgm:PosToIndex(spot)
		if i then
			local CELL = self.RESOURCES:Get(i)
			table.insert(CELL[field], spot)
			CELL.metal = CELL.metal + (spot.metal or 0)
			self.RESOURCES:Mark(i)
		else
			self:EchoDebug("no cell for this spot", field, spot.x, spot.z) --skip only this spot
		end
	end
end

--the groups of spots near each other; on a metal map every cell with metal spots (simplifyMetals) is a group, and the
--geo spots near each other
function MapGM:spotGroups()
	self.SPOT_GROUPS = {}
	local GROUPS = self.metalMap and self:cellGroups() or self:linkSpots(self:spotsInCells(), SPOT_LINK)
	for n, SPOTS in ipairs(GROUPS) do
		self.SPOT_GROUPS[n] = self:newSpotGroup(n, SPOTS)
	end
	self:EchoDebug("metals", #self.METALS, "geos", #self.GEOS, "spot groups", #self.SPOT_GROUPS)
end

function MapGM:cellGroups() --a new list: the metal spots of every cell, in their order, then the chains of geo spots
	local grid, GROUPS, OF = self.ai.gridgm, {}, {} ---@type table, table[], table<integer, table>
	for _, spot in ipairs(self.METALS) do
		local i = grid:PosToIndex(spot)
		if i then
			local SPOTS = OF[i]
			if not SPOTS then
				SPOTS = {}
				OF[i], GROUPS[#GROUPS + 1] = SPOTS, SPOTS
			end
			SPOTS[#SPOTS + 1] = spot
		end
	end
	local GEOS = {}
	for _, spot in ipairs(self.GEOS) do
		if grid:PosToIndex(spot) then
			GEOS[#GEOS + 1] = spot
		end
	end
	for _, SPOTS in ipairs(self:linkSpots(GEOS, SPOT_LINK)) do
		GROUPS[#GROUPS + 1] = SPOTS
	end
	return GROUPS
end

function MapGM:spotsInCells() --a new list of the metal and then the geo spots that are in a cell
	local LIST = {}
	for _, SPOTS in ipairs({ self.METALS, self.GEOS }) do
		for _, spot in ipairs(SPOTS) do
			if self.ai.gridgm:PosToIndex(spot) then
				LIST[#LIST + 1] = spot
			end
		end
	end
	return LIST
end

function MapGM:linkSpots(SPOTS, reach) --SPOTS split in chains of spots within reach, ordered by their first spot
	local GROUPS, taken = {}, {}
	for first = 1, #SPOTS do
		if not taken[first] then
			local MEMBERS = {}
			for n, k in ipairs(self:chainFrom(SPOTS, first, reach, taken)) do
				MEMBERS[n] = SPOTS[k]
			end
			GROUPS[#GROUPS + 1] = MEMBERS
		end
	end
	return GROUPS
end

function MapGM:chainFrom(SPOTS, first, reach, taken) --the places in SPOTS of the chain of first, in order; they become taken
	local chain = { first }
	taken[first] = true
	local head = 1
	while head <= #chain do
		local spot = SPOTS[chain[head]]
		for k = first + 1, #SPOTS do --the spots before first belong to the chains before
			if not taken[k] then
				local dx, dz = SPOTS[k].x - spot.x, SPOTS[k].z - spot.z
				if dx * dx + dz * dz <= reach * reach then
					taken[k] = true
					chain[#chain + 1] = k
				end
			end
		end
		head = head + 1
	end
	table.sort(chain)
	return chain
end

function MapGM:newSpotGroup(n, SPOTS) --the group n: its spots, their cells and metal, the point in the middle of the spots
	local GROUP = { CELLS = {}, SPOTS = SPOTS, metal = 0 }
	for _, spot in ipairs(SPOTS) do
		local i = self.ai.gridgm:PosToIndex(spot) ---@cast i integer spotsInCells keeps only these
		local CELL = self.RESOURCES:Get(i)
		if CELL.group ~= n then
			CELL.group = n
			GROUP.CELLS[#GROUP.CELLS + 1] = i
		end
		GROUP.metal = GROUP.metal + (spot.metal or 0)
	end
	table.sort(GROUP.CELLS)
	GROUP.POS = self:middleOf(SPOTS)
	return GROUP
end

function MapGM:middleOf(SPOTS) --a new position, the average of SPOTS, on the ground
	local x, z = 0, 0
	for _, spot in ipairs(SPOTS) do
		x = x + spot.x
		z = z + spot.z
	end
	local POS = {}
	POS.x = x / #SPOTS
	POS.z = z / #SPOTS
	POS.y = self.map:GetGroundHeight(POS.x, POS.z)
	return POS
end

-- NETWORKS: the components with the spots on their squares

function MapGM:networks()
	for _, mtype in ipairs(MTYPES) do
		self:networkSpots(mtype)
		local CLASS = self.CLASSES[mtype]
		local components = #self.NETWORK_DATA[mtype].AREA
		self:EchoDebug(mtype, "components", components, "cells with more than one", self:countMixed(CLASS))
	end
end

function MapGM:countMixed(CLASS)
	local count = 0
	for _ in pairs(CLASS and CLASS.CELL_COMPONENTS or {}) do
		count = count + 1
	end
	return count
end

function MapGM:networkSpots(mtype) --give the components of a mtype the spots on their squares, in the order of the cells
	local DATA = self.NETWORK_DATA[mtype]
	for _, i in ipairs(self.RESOURCES.LIST) do
		local CELL = self.RESOURCES:Get(i)
		self:componentSpots(DATA.METALS, mtype, CELL.METALS)
		self:componentSpots(DATA.GEOS, mtype, CELL.GEOS)
	end
end

function MapGM:componentSpots(BY_COMPONENT, mtype, SPOTS)
	for _, spot in ipairs(SPOTS) do
		local n = self:ComponentAt(mtype, spot.x, spot.z)
		if n > 0 then
			local LIST = BY_COMPONENT[n] or {}
			BY_COMPONENT[n] = LIST
			LIST[#LIST + 1] = spot
		end
	end
end

--the part of the map (cells over all the cells) and the part of the metal spots of the component of mtype at x, z; 0, 0
--where it does not pass
function MapGM:NetworkShare(mtype, x, z)
	local component = self:ComponentAt(mtype, x, z)
	local DATA = self.NETWORK_DATA[mtype]
	if component == 0 or not DATA then
		return 0, 0
	elseif self.CLASSES[mtype].everywhere then
		return 1, 1
	end
	local SPOTS, total = DATA.METALS[component], #self.METALS
	local spots = total > 0 and (SPOTS and #SPOTS or 0) / total or 0
	return (DATA.AREA[component] or 0) / self.ai.gridgm.gridArea, spots
end

function MapGM:NetworkAt(mtype, i) --the main component of mtype in the cell i, 0 if none
	local LAYER = self.NETWORKS[mtype]
	return LAYER and LAYER:Get(i) or 0
end

-- BUILDABLE

function MapGM:buildable() --the room of every cell, on land and under water
	self.BUILDABLE = self:footprintRoom(BUILD_EXAMPLE)
	self.BUILDABLE_SUB = self:footprintRoom(BUILD_SUB_EXAMPLE)
end

function MapGM:footprintRoom(unitName) --a new dense layer: the part of every cell where unitName fits, from 0 to 1
	local grid = self.ai.gridgm
	local ROOM = grid:NewDense()
	local defID = self:exampleID(unitName)
	if not defID then
		return ROOM
	end
	local unitDef = UnitDefs[defID] ---@type table the ID of a unit type the game has
	local halfX, halfZ = unitDef.xsize * 4, unitDef.zsize * 4 --half the footprint in elmos: the sizes are in squares of 8
	local POINTS = {}
	for i = 1, grid.gridArea do
		self:cellPoints(grid.CELLS[i], BUILD_OFFSETS, POINTS)
		self:keepInMap(POINTS, halfX, halfZ) --a footprint out of the map says nothing about the ground
		ROOM:Set(i, self:fraction(POINTS, canBuild, defID))
	end
	return ROOM
end

function MapGM:keepInMap(POINTS, halfX, halfZ) --keep in POINTS only the positions where a footprint of this size is all in the map
	local grid = self.ai.gridgm
	local maxX, maxZ = grid.elmoMapSizeX - halfX, grid.elmoMapSizeZ - halfZ
	local kept = 0
	for k = 1, #POINTS, 3 do
		local x, y, z = POINTS[k], POINTS[k + 1], POINTS[k + 2]
		if x >= halfX and x <= maxX and z >= halfZ and z <= maxZ then
			POINTS[kept + 1], POINTS[kept + 2], POINTS[kept + 3] = x, y, z
			kept = kept + 3
		end
	end
	Toolbox.ClearTail(POINTS, kept)
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
local CYCLE = { --the colours of the groups and of the networks, in turn
	COLOURS.redGlass,
	COLOURS.greenGlass,
	COLOURS.blueGlass,
	COLOURS.aquaGlass,
	COLOURS.yellowGlass,
	COLOURS.purpleGlass,
	COLOURS.whiteGlass,
}
local CHANNEL = DebugGM.CHANNELS.mapgm ---@type integer of all the layers of the drawings

--the layers of the drawings, all on CHANNEL, each switched apart (/luarules sgodebug mapgm <layer> on|off): spots,
--buildable and buildablesub (the room to build), and the network of every mtype. Only the spots at first
function MapGM:drawLayers()
	self.DRAW_LAYER_ORDER = { "spots", "buildable", "buildablesub" } ---@type string[]
	for _, mtype in ipairs(MTYPES) do
		self.DRAW_LAYER_ORDER[#self.DRAW_LAYER_ORDER + 1] = mtype
	end
	self.DRAW_LAYERS = {} ---@type table<string, boolean>
	for _, layer in ipairs(self.DRAW_LAYER_ORDER) do
		self.DRAW_LAYERS[layer] = layer == "spots"
	end
end

function MapGM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local LAYERS = self.DRAW_LAYERS
	if LAYERS.spots then
		self:drawSpots()
	end
	if LAYERS.buildable then
		self:drawRoom(self.BUILDABLE, COLOURS.greenGlass)
	end
	if LAYERS.buildablesub then
		self:drawRoom(self.BUILDABLE_SUB, COLOURS.blueGlass)
	end
	self:drawNetworks()
end

function MapGM:drawSpots() --the spots, and the groups with their number of spots
	for _, spot in ipairs(self.METALS) do
		self.map:DrawPoint(spot, COLOURS.whiteGlass, "metal", CHANNEL)
	end
	for _, spot in ipairs(self.GEOS) do
		self.map:DrawPoint(spot, COLOURS.yellowGlass, "geo", CHANNEL)
	end
	for n, GROUP in ipairs(self.SPOT_GROUPS) do
		local colour = CYCLE[(n - 1) % #CYCLE + 1]
		for _, i in ipairs(GROUP.CELLS) do
			self:drawCell(i, colour, nil, CHANNEL)
		end
		self.map:DrawPoint(GROUP.POS, colour, "group " .. n .. ": " .. #GROUP.SPOTS, CHANNEL)
	end
end

function MapGM:drawRoom(ROOM, colour) --the cells with some room, and how much
	for i = 1, self.ai.gridgm.gridArea do
		local room = ROOM:Get(i)
		if room > 0 then
			self:drawCell(i, colour, string.format("%.1f", room), CHANNEL)
		end
	end
end

function MapGM:drawNetworks() --the networks of the mtypes whose layer is on
	for _, mtype in ipairs(MTYPES) do
		if self.DRAW_LAYERS[mtype] then
			for i = 1, self.ai.gridgm.gridArea do
				local n = self:NetworkAt(mtype, i)
				if n > 0 then
					self:drawCell(i, CYCLE[(n - 1) % #CYCLE + 1], mtype .. " " .. n, CHANNEL)
				end
			end
		end
	end
end

function MapGM:drawCell(i, colour, label, channel)
	self.ai.gridgm:DrawCell(self.map, i, colour, label, channel)
end
