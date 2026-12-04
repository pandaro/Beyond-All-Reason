shard_include("toolbox")
shard_include("faction_lists")

--where a building of a role may stand in a cell of GridGM, the same for every team: the places of a cell in a row, made
--once for the game from the terrain (BuildGM), the metal and geo spots (MapGM) and the footprints (ArmyGM). Who takes
--a place is the business of BuildingsTM
PlacesGM = class(Module)

--a cell opened for a role is a block filled without gaps, with a corridor of CORRIDOR elmos on every side that nothing
--is built on: two cells side by side leave 2 * CORRIDOR between their blocks
PlacesGM.CORRIDOR = 32
PlacesGM.SQUARE = 16 --elmos: the squares of the places, the grid of the footprints
PlacesGM.FACING = 0 --south
--role -> the building of FactionLists that its places are for, made in Init for every cell. The places of a role that
--is not here (mix: single buildings of BuildingsTM, of any footprint) are made the first time asked for
PlacesGM.ROLES = { lab = "lab", solar = "solar", wind = "wind", nano = "nano" } ---@type table<string, string>
--the roles whose places start from the south row: the door of a lab faces south (FACING), onto the corridor
local FROM_SOUTH = { lab = true } ---@type table<string, boolean?>

local CORRIDOR, SQUARE, FACING = PlacesGM.CORRIDOR, PlacesGM.SQUARE, PlacesGM.FACING

function PlacesGM:Name()
	return "PlacesGM"
end

function PlacesGM:internalName()
	return "placesgm"
end

function PlacesGM:Scope()
	return "global"
end

function PlacesGM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("PlacesGM START")
	local grid = self.ai.gridgm
	self.side = grid.gridSize / SQUARE ---@type number squares on a side of a cell
	self.edge = CORRIDOR / SQUARE ---@type integer squares of the corridor
	self.PLACES = {} ---@type table<string, table<table, table<integer, number[]>>> role -> class of BuildGM -> cell -> places
	self.HALF = {} ---@type table<integer, number[]> unit def ID -> half of the footprint facing south, x and z, elmos
	self.SITES = {} ---@type number[] what BuildGM:SitesIn gives
	self.TAKEN = {} ---@type boolean[] the squares of the cell that the places made so far fill
	for k = 1, self.side * self.side do
		self.TAKEN[k] = false
	end
	self:clearOfSpots()
	self:allCells()
	self:EchoDebug("PlacesGM STOP")
end

function PlacesGM:clearOfSpots()
	self.SPOT_CLEAR = 0 ---@type number elmos around a spot that the places keep free: half the widest extractor
	for _, FACTION in pairs(FactionLists) do
		local UNIT = self.ai.armygm.UNITS[FACTION.mex] ---@type table?
		if UNIT then
			self.SPOT_CLEAR = math.max(self.SPOT_CLEAR, UNIT.xsize * 4, UNIT.zsize * 4)
		end
	end
end

function PlacesGM:allCells() --the places of every cell, for the buildings of every side
	for role, kind in pairs(PlacesGM.ROLES) do
		for _, FACTION in pairs(FactionLists) do
			local UNIT = self.ai.armygm.UNITS[FACTION[kind]] ---@type table?
			if UNIT then
				for i = 1, self.ai.gridgm.gridArea do
					self:Places(role, UNIT.defId, i)
				end
			end
		end
	end
end

function PlacesGM:HalfOf(defID) --half of the footprint facing south, x and z, in elmos
	local HALF = self.HALF[defID]
	if not HALF then
		local UNIT = self.ai.armygm.DEFS[defID] ---@type table
		HALF = { UNIT.xsize * 4, UNIT.zsize * 4 } --the sizes are in squares of 8
		self.HALF[defID] = HALF
	end
	return HALF[1], HALF[2]
end

function PlacesGM:CornerOf(i) --x, z of the corner up and left of the cell i
	local CELL = self.ai.gridgm.CELLS[i] ---@type table
	local size = self.ai.gridgm.gridSize ---@type number
	return (CELL.X - 1) * size, (CELL.Z - 1) * size
end

--the places of defID in the cell i for the role, nil if defID has no class: x, z in a row. The centres where the terrain
--lets it stand (BuildGM:SitesIn) with the footprint in the block, off the metal and geo spots, taken row after row when
--they do not overlap the ones taken before: a block fills in rows without gaps. Made the first time asked for, and
--kept: do not change the list
function PlacesGM:Places(role, defID, i)
	local CLASS = self.ai.buildgm:ClassOf(defID)
	if not CLASS then
		return
	end
	local BY_CLASS = self.PLACES[role] or {}
	self.PLACES[role] = BY_CLASS
	local BY_CELL = BY_CLASS[CLASS] or {}
	BY_CLASS[CLASS] = BY_CELL
	if not BY_CELL[i] then
		BY_CELL[i] = self:makePlaces(role, defID, i)
	end
	return BY_CELL[i]
end

function PlacesGM:makePlaces(role, defID, i)
	local SITES, TAKEN = self.SITES, self.TAKEN
	local count = self.ai.buildgm:SitesIn(defID, i, FACING, SITES)
	local left, top = self:CornerOf(i)
	local halfX, halfZ = self:HalfOf(defID)
	local wide, deep = 2 * halfX / SQUARE, 2 * halfZ / SQUARE
	local side, edge = self.side, self.edge
	for k = 1, side * side do
		TAKEN[k] = false
	end
	local PLACES = {}
	local first, last, step = 1, count, 1
	if FROM_SOUTH[role] then
		first, last, step = count, 1, -1
	end
	for k = first, last, step do
		local x = SITES[2 * k - 1] --[[@as number]]
		local z = SITES[2 * k] --[[@as number]]
		local column = math.floor((x - halfX - left) / SQUARE + 0.5)
		local row = math.floor((z - halfZ - top) / SQUARE + 0.5)
		local inBlock = column >= edge and row >= edge and column + wide <= side - edge and row + deep <= side - edge
		if
			inBlock
			and not self:onSpot(i, x, z, halfX, halfZ)
			and Toolbox.IsClear(TAKEN, side, column, row, wide, deep)
		then
			Toolbox.Fill(TAKEN, side, column, row, wide, deep)
			PLACES[#PLACES + 1] = x
			PLACES[#PLACES + 1] = z
		end
	end
	return PLACES
end

function PlacesGM:onSpot(i, x, z, halfX, halfZ) --the footprint at x, z is on the extractor of a spot of the cell
	local CELL = self.ai.mapgm.RESOURCES:GetMarked(i)
	if not CELL then
		return false
	end
	return self:nearSpot(CELL.METALS, x, z, halfX, halfZ) or self:nearSpot(CELL.GEOS, x, z, halfX, halfZ)
end

function PlacesGM:nearSpot(SPOTS, x, z, halfX, halfZ)
	local clear = self.SPOT_CLEAR
	for _, spot in ipairs(SPOTS) do
		if math.abs(spot.x - x) < halfX + clear and math.abs(spot.z - z) < halfZ + clear then
			return true
		end
	end
	return false
end
