shard_include("toolbox")

MapGM = class(Module)

local SAMPLE_STEP = 32 --elmos between two samples of the ground of a cell: about the narrowest building
local PASSABLE_FRACTION = 0.5 --a cell is in a network of a mtype where more than this part of it is passable
local MAX_METALS = 1024 --with more metal spots the map is a metal map, to simplify

local MTYPES = { "veh", "bot", "amp", "hov", "shp", "sub", "air" }
local MTYPE_EXAMPLES = { --mtype -> the unit that says where the mtype can go; air has none, it passes everywhere
	veh = "armcv",
	bot = "armck",
	amp = "armbeaver",
	hov = "armch",
	shp = "armcs",
	sub = "armacsub",
}
local BUILD_EXAMPLE = "armshltx" --the footprint of BUILDABLE: a T3 lab, 192 elmos wide, land only

--the points tried in a cell: X and Z from its centre, in cells
local MOVE_OFFSETS = { --the centres of the 3 x 3 parts of the cell
	{ -1 / 3, -1 / 3 },
	{ -1 / 3, 0 },
	{ -1 / 3, 1 / 3 },
	{ 0, -1 / 3 },
	{ 0, 0 },
	{ 0, 1 / 3 },
	{ 1 / 3, -1 / 3 },
	{ 1 / 3, 0 },
	{ 1 / 3, 1 / 3 },
}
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
	--to see the grids: set drawDebug to true here and switch on the widget "Shard Help: Draw and timer"
	--(shard_help_draw.lua, off by default) before the game starts, or /luarules reload after it
	self.drawDebug = false ---@type boolean
	self:EchoDebug("MapGM START")
	self:terrain()
	self:passable()
	self:resources()
	self:spotGroups()
	self:networks()
	self:buildable()
	self:DrawDebug()
	self:EchoDebug("MapGM STOP")
end

-- points of a cell

local function canMove(defID, x, y, z) --terrain only, the centre of the unit only
	return Spring.TestMoveOrder(defID, x, y, z, nil, nil, nil, true, false, true)
end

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

function MapGM:fraction(POINTS, test, defID) --the part of POINTS where test(defID, x, y, z) is true, from 0 to 1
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

function MapGM:passable() --the part of every cell where every mtype can go
	local grid = self.ai.gridgm
	self.TERRAIN.PASSABLE = {} ---@type table<string, table> mtype -> dense layer, from 0 to 1
	local IDS = {}
	for _, mtype in ipairs(MTYPES) do
		local unitName = MTYPE_EXAMPLES[mtype]
		self.TERRAIN.PASSABLE[mtype] = grid:NewDense(unitName and 0 or 1)
		IDS[mtype] = unitName and self:exampleID(unitName)
	end
	local POINTS = {}
	for i = 1, grid.gridArea do
		self:cellPoints(grid.CELLS[i], MOVE_OFFSETS, POINTS)
		for mtype, defID in pairs(IDS) do
			self.TERRAIN.PASSABLE[mtype]:Set(i, self:fraction(POINTS, canMove, defID))
		end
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
	self.METALS = self:simplifyMetals(self:metalSpots())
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

function MapGM:simplifyMetals(SPOTS) --on a metal map, one spot for every square of 2 x 2 cells
	if #SPOTS <= MAX_METALS then
		return SPOTS
	end
	local grid = self.ai.gridgm
	local side = grid.gridSize * 2
	local taken, kept = {}, {}
	for _, spot in ipairs(SPOTS) do
		local square = math.floor(spot.x / side) * grid.gridSideZ + math.floor(spot.z / side)
		if not taken[square] then
			taken[square] = true
			kept[#kept + 1] = spot
		end
	end
	return kept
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

function MapGM:spotGroups() --the groups of adjacent cells with spots
	local function hasSpots(i)
		return self.RESOURCES:GetMarked(i) ~= nil
	end
	self.SPOT_GROUPS = {}
	for n, cells in ipairs(self.ai.gridgm:Regions(hasSpots)) do
		self.SPOT_GROUPS[n] = self:newSpotGroup(n, cells)
	end
	self:EchoDebug("metals", #self.METALS, "geos", #self.GEOS, "spot groups", #self.SPOT_GROUPS)
end

function MapGM:newSpotGroup(n, cells) --the group n: its cells, its spots, their metal, the point in the middle of the spots
	local GROUP = { CELLS = cells, SPOTS = {}, metal = 0 }
	for _, i in ipairs(cells) do
		local CELL = self.RESOURCES:Get(i)
		CELL.group = n
		GROUP.metal = GROUP.metal + CELL.metal
		self:appendSpots(GROUP.SPOTS, CELL.METALS)
		self:appendSpots(GROUP.SPOTS, CELL.GEOS)
	end
	GROUP.POS = self:middleOf(GROUP.SPOTS)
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

function MapGM:appendSpots(LIST, SPOTS)
	for _, spot in ipairs(SPOTS) do
		LIST[#LIST + 1] = spot
	end
end

-- NETWORKS

function MapGM:networks() --where every mtype can go without leaving its cells
	self.NETWORKS = {} ---@type table<string, table> mtype -> dense layer, the number of the network or 0
	self.NETWORK_DATA = {} ---@type table<string, table[]> mtype -> number of the network -> its data
	for _, mtype in ipairs(MTYPES) do
		self:floodNetworks(mtype)
		self:networkSpots(mtype)
		self:EchoDebug(mtype, "networks", #self.NETWORK_DATA[mtype])
	end
end

function MapGM:floodNetworks(mtype) --number the networks of a mtype, in order of their lowest cell
	local grid = self.ai.gridgm
	local PASSABLE = self.TERRAIN.PASSABLE[mtype]
	local function accept(i)
		return PASSABLE:Get(i) > PASSABLE_FRACTION
	end
	local LAYER, DATA = grid:NewDense(), {}
	for n, cells in ipairs(grid:Regions(accept)) do
		DATA[n] = { area = #cells, METALS = {}, GEOS = {} } --area in cells
		for _, i in ipairs(cells) do
			LAYER:Set(i, n)
		end
	end
	self.NETWORKS[mtype] = LAYER
	self.NETWORK_DATA[mtype] = DATA
end

function MapGM:networkSpots(mtype) --give every network of a mtype the spots of its cells
	local DATA = self.NETWORK_DATA[mtype]
	for _, i in ipairs(self.RESOURCES.LIST) do
		local n = self:NetworkAt(mtype, i)
		if n > 0 then
			local network = DATA[n] ---@type table
			local CELL = self.RESOURCES:Get(i)
			self:appendSpots(network.METALS, CELL.METALS)
			self:appendSpots(network.GEOS, CELL.GEOS)
		end
	end
end

function MapGM:NetworkAt(mtype, i) --the number of the network of mtype in the cell i, 0 if none
	local LAYER = self.NETWORKS[mtype]
	return LAYER and LAYER:Get(i) or 0
end

-- BUILDABLE

function MapGM:buildable() --the part of every cell where BUILD_EXAMPLE fits
	local grid = self.ai.gridgm
	self.BUILDABLE = grid:NewDense()
	local defID = self:exampleID(BUILD_EXAMPLE)
	if not defID then
		return
	end
	local POINTS = {}
	for i = 1, grid.gridArea do
		self:cellPoints(grid.CELLS[i], BUILD_OFFSETS, POINTS)
		self.BUILDABLE:Set(i, self:fraction(POINTS, canBuild, defID))
	end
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
local CHANNEL_SPOTS = 1
local CHANNEL_BUILDABLE = 2
local CHANNEL_NETWORKS = 2 --plus the place of the mtype in MTYPES: 3 veh ... 9 air

function MapGM:DrawDebug()
	if not self.drawDebug then
		return
	end
	for channel = CHANNEL_SPOTS, CHANNEL_NETWORKS + #MTYPES do
		self.map:EraseAll(channel)
	end
	self:drawSpots()
	self:drawBuildable()
	self:drawNetworks()
end

function MapGM:drawSpots() --the spots, and the groups with their number of spots
	for _, spot in ipairs(self.METALS) do
		self.map:DrawPoint(spot, COLOURS.whiteGlass, "metal", CHANNEL_SPOTS)
	end
	for _, spot in ipairs(self.GEOS) do
		self.map:DrawPoint(spot, COLOURS.yellowGlass, "geo", CHANNEL_SPOTS)
	end
	for n, GROUP in ipairs(self.SPOT_GROUPS) do
		local colour = CYCLE[(n - 1) % #CYCLE + 1]
		for _, i in ipairs(GROUP.CELLS) do
			self:drawCell(i, colour, nil, CHANNEL_SPOTS)
		end
		self.map:DrawPoint(GROUP.POS, colour, "group " .. n .. ": " .. #GROUP.SPOTS, CHANNEL_SPOTS)
	end
end

function MapGM:drawBuildable() --the cells with some room, and how much
	for i = 1, self.ai.gridgm.gridArea do
		local room = self.BUILDABLE:Get(i)
		if room > 0 then
			self:drawCell(i, COLOURS.greenGlass, string.format("%.1f", room), CHANNEL_BUILDABLE)
		end
	end
end

function MapGM:drawNetworks() --the networks, one channel for every mtype
	for k, mtype in ipairs(MTYPES) do
		for i = 1, self.ai.gridgm.gridArea do
			local n = self:NetworkAt(mtype, i)
			if n > 0 then
				self:drawCell(i, CYCLE[(n - 1) % #CYCLE + 1], tostring(n), CHANNEL_NETWORKS + k)
			end
		end
	end
end

function MapGM:drawCell(i, colour, label, channel)
	local grid = self.ai.gridgm
	local POS, half = grid.CELLS[i].POS, grid.gridSizeHalf
	local corner1 = { x = POS.x - half, z = POS.z - half }
	local corner2 = { x = POS.x + half, z = POS.z + half }
	self.map:DrawRectangle(corner1, corner2, colour, label, true, channel)
end
