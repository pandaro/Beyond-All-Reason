shard_include("toolbox")
shard_include("faction_lists")

--where a building of a role may stand in a cell of GridGM, the same for every team: the places of a cell in a row, made
--once for the game from the terrain (BuildGM), the metal and geo spots (MapGM) and the footprints (ArmyGM). Who takes
--a place is the business of BuildingsTM
PlacesGM = class(Module)

--a cell opened for a role is a block filled without gaps, with a corridor of CORRIDOR elmos on every side that nothing
--is built on: two cells side by side leave 2 * CORRIDOR between their blocks. The user: 16 is little, but try it; if
--the builders get stuck, 24. TEMPORARY
PlacesGM.CORRIDOR = 16 --@tune 8 32
PlacesGM.SQUARE = 16 --elmos: the squares of the places, the grid of the footprints
PlacesGM.FACING = 0 --south: of every building but the labs, whose door faces the middle of the map (FacingOf)
--the sides of a cell, the bits of a mask of the sides that are open: no corridor there, the block goes on in the cell
--next to it (cells of the energy of the same block, BuildingsTM)
PlacesGM.WEST, PlacesGM.EAST, PlacesGM.NORTH, PlacesGM.SOUTH = 1, 2, 4, 8
--the side of the door for each facing (south, east, north, west), as a step on x and on z
PlacesGM.DOOR_X = { [0] = 0, 1, 0, -1 } ---@type table<integer, integer>
PlacesGM.DOOR_Z = { [0] = 1, 0, -1, 0 } ---@type table<integer, integer>
--role -> the building of FactionLists that its places are for, made in Init for every cell without open sides. The
--places of a role that is not here (lab, mix: single buildings of BuildingsTM, of any footprint), of open sides or with
--a nano turret are made the first time asked for
PlacesGM.ROLES = { solar = "solar", wind = "wind", nano = "nano" } ---@type table<string, string>
local NANO_DROPS = 2 --@tune 1 4 places of the energy that a block may give up to make room for a nano turret

local CORRIDOR, SQUARE, FACING = PlacesGM.CORRIDOR, PlacesGM.SQUARE, PlacesGM.FACING
local WEST, EAST, NORTH, SOUTH = PlacesGM.WEST, PlacesGM.EAST, PlacesGM.NORTH, PlacesGM.SOUTH
local DOOR_X, DOOR_Z = PlacesGM.DOOR_X, PlacesGM.DOOR_Z

local function isOpen(mask, side) --the bit of the side is in the mask
	return math.floor(mask / side) % 2 == 1
end
PlacesGM.IsOpen = isOpen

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
	local grid = self.ai.gridgm
	self.side = grid.gridSize / SQUARE ---@type number squares on a side of a cell
	self.edge = CORRIDOR / SQUARE ---@type integer squares of the corridor
	--role -> class of BuildGM -> key of the cell, its open sides and withNano (Places) -> places
	self.PLACES = {} ---@type table<string, table<table, table<integer, number[]>>>
	self.NANOS = {} ---@type table<string, table<table, table<integer, number[]|false>>> the same -> x, z of the nano
	self.HALF = {} ---@type table<integer, number[]> unit def ID -> half of the footprint facing south, x and z, elmos
	self.SITES = {} ---@type number[] what BuildGM:SitesIn gives
	self.NANO_SITES = {} ---@type number[] the same, of a nano turret
	self.ORDER = {} ---@type integer[] the sites of a lab, the ones by its door first
	self.TAKEN = {} ---@type boolean[] the squares of the cell that the places made so far fill
	for k = 1, self.side * self.side do
		self.TAKEN[k] = false
	end
	self:clearOfSpots()
	self:allCells()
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

--half of the footprint facing (south if not given), x and z, in elmos
function PlacesGM:HalfOf(defID, facing)
	local HALF = self.HALF[defID]
	if not HALF then
		local UNIT = self.ai.armygm.DEFS[defID] ---@type table
		HALF = { UNIT.xsize * 4, UNIT.zsize * 4 } --the sizes are in squares of 8
		self.HALF[defID] = HALF
	end
	if (facing or FACING) % 2 == 1 then
		return HALF[2], HALF[1]
	end
	return HALF[1], HALF[2]
end

function PlacesGM:CornerOf(i) --x, z of the corner up and left of the cell i
	local CELL = self.ai.gridgm.CELLS[i] ---@type table
	local size = self.ai.gridgm.gridSize ---@type number
	return (CELL.X - 1) * size, (CELL.Z - 1) * size
end

--the facing of a lab in the cell i: its door towards the middle of the map, on the axis where the cell is farther from
--it (STAI/buildingshst.lua, GetFacing)
function PlacesGM:FacingOf(i)
	local grid = self.ai.gridgm
	local POS = grid.CELLS[i].POS ---@type table
	local dx, dz = grid.elmoMapSizeX - 2 * POS.x, grid.elmoMapSizeZ - 2 * POS.z
	if math.abs(dx) > math.abs(dz) then
		return dx > 0 and 1 or 3
	end
	return dz > 0 and 0 or 2
end

function PlacesGM:Front(i) --the cell before the door of a lab in the cell i, nil out of the map
	local grid = self.ai.gridgm
	local facing = self:FacingOf(i)
	local X, Z = grid:IndexToGrid(i)
	X, Z = X + DOOR_X[facing], Z + DOOR_Z[facing]
	if grid:IsCellInGrid(X, Z) then
		return grid:GridToIndex(X, Z)
	end
end

--the way out of the lab defID at x, z with its door to the side of facing (order 145, pandaro: nothing of ours stands
--there): from the door to the far side of the cell before it (Front), as wide as the widest unit of the lab
--(LotsGM:ExitWidth). Its middle, x and z, and its half sides; nil for a lab of planes
function PlacesGM:WayOut(defID, x, z, facing)
	local half = self.ai.lotsgm:ExitWidth(defID) / 2 ---@type number
	if half == 0 then
		return
	end
	local halfX, halfZ = self:HalfOf(defID, facing)
	local size, doorX, doorZ = self.ai.gridgm.gridSize, DOOR_X[facing], DOOR_Z[facing] ---@type number, integer, integer
	if doorX ~= 0 then
		local door = x + doorX * halfX
		local far = (math.floor(x / size) + 0.5 + 1.5 * doorX) * size
		return (door + far) / 2, z, math.abs(far - door) / 2, half
	end
	local door = z + doorZ * halfZ
	local far = (math.floor(z / size) + 0.5 + 1.5 * doorZ) * size
	return x, (door + far) / 2, half, math.abs(far - door) / 2
end

--a metal or geo spot is in the way out (WayOut) of the lab defID at x, z in the cell i: its extractor would be before the door
function PlacesGM:SpotInWay(i, defID, x, z)
	local wayX, wayZ, halfX, halfZ = self:WayOut(defID, x, z, self:FacingOf(i))
	if not wayX then
		return false
	end
	local front = self:Front(i)
	return self:onSpot(i, wayX, wayZ, halfX, halfZ) or front ~= nil and self:onSpot(front, wayX, wayZ, halfX, halfZ)
end

function PlacesGM:NanoOf(defID) --the nano turret of the side of defID, nil if none
	local UNIT = self.ai.armygm.DEFS[defID] ---@type table?
	local FACTION = UNIT and FactionLists[UNIT.side]
	local NANO = FACTION and self.ai.armygm.UNITS[FACTION.nano] ---@type table?
	return NANO and NANO.defId
end

--the places of defID in the cell i for the role, nil if defID has no class: x, z in a row. The centres where the terrain
--lets it stand (BuildGM:SitesIn) with the footprint in the block, off the metal and geo spots, taken row after row when
--they do not overlap the ones taken before: a block fills in rows without gaps. The sides of the mask (WEST...) have no
--corridor. With withNano, the block keeps room for a nano turret of the side of defID, at the cost of up to NANO_DROPS
--places: its x, z after the places, nil if there is none. A lab faces the middle of the map (FacingOf), its places by
--the side of the door first. Made the first time asked for, and kept: do not change the list
function PlacesGM:Places(role, defID, i, mask, withNano)
	local CLASS = self.ai.buildgm:ClassOf(defID)
	if not CLASS then
		return
	end
	local key = ((i * 16) + (mask or 0)) * 2 + (withNano and 1 or 0)
	local BY_CLASS = self.PLACES[role] or {}
	self.PLACES[role] = BY_CLASS
	local BY_KEY = BY_CLASS[CLASS] or {}
	BY_CLASS[CLASS] = BY_KEY
	local NANO_CLASS = self.NANOS[role] or {}
	self.NANOS[role] = NANO_CLASS
	local NANO_KEY = NANO_CLASS[CLASS] or {}
	NANO_CLASS[CLASS] = NANO_KEY
	if not BY_KEY[key] then
		BY_KEY[key], NANO_KEY[key] = self:makePlaces(role, defID, i, mask or 0, withNano)
	end
	local NANO = NANO_KEY[key]
	if NANO then
		return BY_KEY[key], NANO[1], NANO[2]
	end
	return BY_KEY[key]
end

function PlacesGM:makePlaces(role, defID, i, mask, withNano)
	local SITES = self.SITES
	local facing = role == "lab" and self:FacingOf(i) or FACING
	local count = self.ai.buildgm:SitesIn(defID, i, facing, SITES)
	local halfX, halfZ = self:HalfOf(defID, facing)
	self:clearTaken()
	local ORDER = self:order(count, facing, role == "lab")
	local PLACES = {}
	for n = 1, count do
		local k = ORDER[n] --[[@as integer]]
		local x = SITES[2 * k - 1] --[[@as number]]
		local z = SITES[2 * k] --[[@as number]]
		if self:fits(i, mask, x, z, halfX, halfZ) then
			PLACES[#PLACES + 1] = x
			PLACES[#PLACES + 1] = z
		end
	end
	if withNano then
		return PLACES, self:nanoPlace(PLACES, defID, i, mask, halfX, halfZ) or false
	end
	return PLACES, false
end

function PlacesGM:clearTaken()
	local TAKEN = self.TAKEN
	for k = 1, self.side * self.side do
		TAKEN[k] = false
	end
end

--the footprint at x, z is in the block of the cell i with the open sides of mask, off the spots, on no square of TAKEN:
--then its squares are TAKEN
function PlacesGM:fits(i, mask, x, z, halfX, halfZ)
	local left, top = self:CornerOf(i)
	local side, edge = self.side, self.edge
	local column = math.floor((x - halfX - left) / SQUARE + 0.5)
	local row = math.floor((z - halfZ - top) / SQUARE + 0.5)
	local wide, deep = 2 * halfX / SQUARE, 2 * halfZ / SQUARE
	local west = isOpen(mask, WEST) and 0 or edge
	local east = side - (isOpen(mask, EAST) and 0 or edge)
	local north = isOpen(mask, NORTH) and 0 or edge
	local south = side - (isOpen(mask, SOUTH) and 0 or edge)
	if column < west or row < north or column + wide > east or row + deep > south then
		return false
	elseif self:onSpot(i, x, z, halfX, halfZ) or not Toolbox.IsClear(self.TAKEN, side, column, row, wide, deep) then
		return false
	end
	Toolbox.Fill(self.TAKEN, side, column, row, wide, deep)
	return true
end

local sortSites, sortX, sortZ ---@type table, integer, integer the sites and the door of the lab being sorted
local function doorFirst(a, b) --the site closer to the side of the door first; of two as close, the first of SITES
	local along = (sortSites[2 * a - 1] - sortSites[2 * b - 1]) * sortX + (sortSites[2 * a] - sortSites[2 * b]) * sortZ
	if along ~= 0 then
		return along > 0
	end
	return a < b
end

--the order in which the count sites are tried: as BuildGM gives them, row after row; of a lab, the ones by the side of
--its door first
function PlacesGM:order(count, facing, isLab)
	local ORDER = self.ORDER
	for n = 1, count do
		ORDER[n] = n
	end
	Toolbox.ClearTail(ORDER, count)
	if isLab then
		sortSites, sortX, sortZ = self.SITES, DOOR_X[facing], DOOR_Z[facing]
		table.sort(ORDER, doorFirst)
	end
	return ORDER
end

--x, z of a nano turret of the side of defID in the block of PLACES, nil if none: in the room the places leave, else in
--the room of the last places, that are taken out of PLACES (NANO_DROPS at most)
function PlacesGM:nanoPlace(PLACES, defID, i, mask, halfX, halfZ)
	local nanoID = self:NanoOf(defID)
	if not nanoID or not self.ai.buildgm:ClassOf(nanoID) then
		return
	end
	local SITES = self.NANO_SITES
	local count = self.ai.buildgm:SitesIn(nanoID, i, FACING, SITES)
	local nanoX, nanoZ = self:HalfOf(nanoID, FACING)
	for drops = 0, NANO_DROPS do
		for k = 1, count do
			local x = SITES[2 * k - 1] --[[@as number]]
			local z = SITES[2 * k] --[[@as number]]
			if self:fits(i, mask, x, z, nanoX, nanoZ) then
				return { x, z }
			end
		end
		if #PLACES == 0 or drops == NANO_DROPS then
			return
		end
		PLACES[#PLACES], PLACES[#PLACES - 1] = nil, nil
		self:clearTaken()
		for n = 1, #PLACES / 2 do
			self:fits(i, mask, PLACES[2 * n - 1], PLACES[2 * n], halfX, halfZ)
		end
	end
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
