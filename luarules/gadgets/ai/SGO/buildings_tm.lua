shard_include("toolbox")
shard_include("faction_lists")

--where the team builds: the cells it opens for a role, the places of each cell in a row, which places are taken or
--promised to a builder, and the extractors on the metal spots
BuildingsTM = class(Module)

--a cell of GridGM opened for a role is a block filled without gaps, with a corridor of CORRIDOR elmos on every side that
--nothing is built on: two cells side by side leave 2 * CORRIDOR between their blocks
local CORRIDOR = 32
--role -> the building of FactionLists that its places are for
local ROLES = { lab = "lab", solar = "solar" } ---@type table<string, string>
--the roles whose places start from the south row: the door of a lab faces south (FACING), onto the corridor
local FROM_SOUTH = { lab = true } ---@type table<string, boolean?>
local FACING = 0
local BASE_REACH = 4 --cells around the start whose places Init makes; the others the first time they are asked for
local SOLAR_REACH = 2 --cells around the start where a cell of solars may open
local LAB_SOLAR_REACH = 1 --and around the lab
local LAB_REACH = 2 --cells around the start where the lab goes when the nucleus of EcoAM has no room for it
local BASE_MEX_REACH = 600 --elmos from the start: the extractors there are the commander's, the energy goes near them
local SPOT_REACH = 48 --elmos from a spot to the extractor that takes it
local PUSH = 4 --squares a unit under a new footprint may be pushed by the engine (BuggerOffRectangle) to get out
local SQUARE = 16 --elmos: the squares of the places and of the flood, the grid of the footprints
local FAIL_WAIT = 900 --frames a place where an order failed is not given again
local KEY_STEP = 256 --a place is a number, cell * KEY_STEP + its place in the cell; an extractor is minus its spot
local CHANNEL = 21 --CAUTION: the keys of the widget reach 9, but it starts on the first channel drawn
--how long the trap test takes: set it to true to have the milliseconds in Stats (BuildersTM writes them)
local MEASURE = false ---@type boolean

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitBuildFacing = Spring.GetUnitBuildFacing
local spGetUnitsInRectangle = Spring.GetUnitsInRectangle
local spTestBuildOrder = Spring.TestBuildOrder
local spGetGroundHeight = Spring.GetGroundHeight
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetGameFrame = Spring.GetGameFrame

function BuildingsTM:Name()
	return "BuildingsTM"
end

function BuildingsTM:internalName()
	return "buildingstm"
end

function BuildingsTM:Scope()
	return "team"
end

local function resetCell(CELL)
	CELL.role = nil ---@type string?
	CELL.defID = nil ---@type integer? the building of its places
	CELL.PLACES = nil ---@type number[]? x, z of every place, in a row
	CELL.STATE = CELL.STATE or {} ---@type integer[] place -> 0 free, the ID of the building on it, minus the builder that has it
	for n = #CELL.STATE, 1, -1 do
		CELL.STATE[n] = nil
	end
end

function BuildingsTM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean how to see the drawings: MapGM:Init
	self:EchoDebug("BuildingsTM START")
	local grid = self.ai.gridgm
	self.teamId = self.ai.id ---@type integer
	self.side = grid.gridSize / SQUARE ---@type number squares on a side of a cell
	self.edge = CORRIDOR / SQUARE ---@type integer squares of the corridor
	self.OPEN = grid:NewLayer(resetCell) --the cells opened for a role, in the order they were opened
	self.PLACES = {} ---@type table<string, table<table, table<integer, number[]>>> role -> class of BuildGM -> cell -> places
	self.HALF = {} ---@type table<integer, number[]> unit def ID -> half of the footprint facing south, x and z, elmos
	self.BY_UNIT = {} ---@type table<integer, integer?> unit ID of a building of ours on a place -> its place
	self.FINISHED = {} ---@type table<integer, boolean?> the same, built
	self.FAILED = {} ---@type table<integer, integer?> place -> the frame an order failed there
	self:spots()
	self:scratch()
	self.stats = { floods = 0, skipped = 0, ms = 0 } ---@type table<string, number> of the trap test
	self:basePlaces()
	self:EchoDebug("BuildingsTM STOP")
end

function BuildingsTM:scratch() --tables used again by every call
	self.SITES = {} ---@type number[] what BuildGM:SitesIn gives
	self.CANDIDATES = {} ---@type integer[] the cells that may open
	self.AREA = {} ---@type integer[]
	self.BLOCKED = {} ---@type boolean[] the squares of a cell with a building on them, or that will have one
	self.FITS = {} ---@type boolean[] the squares where the top left of a unit fits
	self.REACHED = {} ---@type integer[] square -> the stamp of the last flood that reached it
	self.QUEUE = {} ---@type number[]
	self.stamp = 0 ---@type integer
	for k = 1, self.side * self.side do
		self.BLOCKED[k], self.FITS[k], self.REACHED[k] = false, false, 0
	end
end

function BuildingsTM:spots() --the metal spots of MapGM: who has each one
	self.SPOTS = self.ai.mapgm.metalMap and {} or self.ai.mapgm.METALS ---@type table[] on a metal map, none yet
	self.SPOT_INDEX = {} ---@type table<table, integer> spot -> its place in SPOTS
	self.SPOT_STATE = {} ---@type integer[] spot -> 0 free, the ID of our extractor, minus the builder that has it
	for k, spot in ipairs(self.SPOTS) do
		self.SPOT_INDEX[spot] = k
		self.SPOT_STATE[k] = 0
	end
	self.SPOT_CLEAR = 0 ---@type number elmos around a spot that the places keep free: half the widest extractor
	for _, FACTION in pairs(FactionLists) do
		local UNIT = self.ai.armygm.UNITS[FACTION.mex] ---@type table?
		if UNIT then
			self.SPOT_CLEAR = math.max(self.SPOT_CLEAR, UNIT.xsize * 4, UNIT.zsize * 4)
		end
	end
	self.SPOT_DISTANCES = {} ---@type number[] of the spots that Spots gives, in the same order
end

function BuildingsTM:basePlaces() --the places of every role around the start, for the buildings of all the sides
	local start = self.ai.ecoam:StartOf(self.teamId)
	if not start then
		return
	end
	local grid = self.ai.gridgm
	local CELL = grid.CELLS[start]
	for n = 1, grid:AreaCells(CELL.X, CELL.Z, BASE_REACH, self.AREA) do
		for role, kind in pairs(ROLES) do
			for _, FACTION in pairs(FactionLists) do
				local UNIT = self.ai.armygm.UNITS[FACTION[kind]] ---@type table?
				if UNIT then
					self:placesOf(role, UNIT.defId, self.AREA[n])
				end
			end
		end
	end
end

-- the places of a cell, made once for every role and class of BuildGM

function BuildingsTM:halfOf(defID) --half of the footprint facing south, x and z, in elmos
	local HALF = self.HALF[defID]
	if not HALF then
		local UNIT = self.ai.armygm.DEFS[defID] ---@type table
		HALF = { UNIT.xsize * 4, UNIT.zsize * 4 } --the sizes are in squares of 8
		self.HALF[defID] = HALF
	end
	return HALF[1], HALF[2]
end

function BuildingsTM:cornerOf(i) --x, z of the corner up and left of the cell i
	local CELL = self.ai.gridgm.CELLS[i] ---@type table
	local size = self.ai.gridgm.gridSize ---@type number
	return (CELL.X - 1) * size, (CELL.Z - 1) * size
end

--the places of defID in the cell i for the role, nil if defID has no class: x, z in a row. The centres where the terrain
--lets it stand (BuildGM:SitesIn) with the footprint in the block, off the metal and geo spots, taken row after row when
--they do not overlap the ones taken before: a block fills in rows without gaps
function BuildingsTM:placesOf(role, defID, i)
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

function BuildingsTM:makePlaces(role, defID, i)
	local SITES, TAKEN = self.SITES, self.BLOCKED
	local count = self.ai.buildgm:SitesIn(defID, i, FACING, SITES)
	local left, top = self:cornerOf(i)
	local halfX, halfZ = self:halfOf(defID)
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
		if inBlock and not self:onSpot(i, x, z, halfX, halfZ) and self:isClear(TAKEN, column, row, wide, deep) then
			self:fill(TAKEN, column, row, wide, deep)
			PLACES[#PLACES + 1] = x
			PLACES[#PLACES + 1] = z
		end
	end
	return PLACES
end

function BuildingsTM:onSpot(i, x, z, halfX, halfZ) --the footprint at x, z is on the extractor of a spot of the cell
	local CELL = self.ai.mapgm.RESOURCES:GetMarked(i)
	if not CELL then
		return false
	end
	return self:nearSpot(CELL.METALS, x, z, halfX, halfZ) or self:nearSpot(CELL.GEOS, x, z, halfX, halfZ)
end

function BuildingsTM:nearSpot(SPOTS, x, z, halfX, halfZ)
	local clear = self.SPOT_CLEAR
	for _, spot in ipairs(SPOTS) do
		if math.abs(spot.x - x) < halfX + clear and math.abs(spot.z - z) < halfZ + clear then
			return true
		end
	end
	return false
end

--the squares of a cell from 0, column and row: index column * side + row + 1
function BuildingsTM:isClear(SQUARES, column, row, wide, deep)
	local side = self.side
	for c = math.max(0, column), math.min(side - 1, column + wide - 1) do
		for r = math.max(0, row), math.min(side - 1, row + deep - 1) do
			if SQUARES[c * side + r + 1] then
				return false
			end
		end
	end
	return true
end

function BuildingsTM:fill(SQUARES, column, row, wide, deep)
	local side = self.side
	for c = math.max(0, column), math.min(side - 1, column + wide - 1) do
		for r = math.max(0, row), math.min(side - 1, row + deep - 1) do
			SQUARES[c * side + r + 1] = true
		end
	end
end

-- what the others ask

--a place for defID in a cell of the role for the builder builderID, of type UNIT, promised to it; its key and x, z. The
--first free place of the first cell of the role opened that has one, or of a new cell; nil if none
function BuildingsTM:Place(role, defID, builderID, UNIT)
	local OPEN = self.OPEN
	for _, i in ipairs(OPEN.LIST) do
		local CELL = OPEN:Get(i)
		if CELL.role == role and CELL.defID == defID then
			local key, x, z = self:takePlace(i, CELL, builderID)
			if key then
				return key, x, z
			end
		end
	end
	local i = self:openCell(role, defID, UNIT)
	if i then
		return self:takePlace(i, OPEN:Get(i), builderID)
	end
end

--the spots free for a builder of type UNIT at x, z: free for EcoAM and for us, where it arrives, without threat for it,
--within reach elmos of cx, cz when given. In OUT by their distance from x, z, the closest first; how many
function BuildingsTM:Spots(UNIT, x, z, OUT, cx, cz, reach)
	local ecoam = self.ai.ecoam ---@type table
	local mapgm = self.ai.mapgm ---@type table
	local threatam = self.ai.threatam ---@type table
	local grid = self.ai.gridgm ---@type table
	local DISTANCES, count = self.SPOT_DISTANCES, 0
	for k, spot in ipairs(self.SPOTS) do
		local near = not cx or (spot.x - cx) ^ 2 + (spot.z - cz) ^ 2 <= reach * reach
		if near and self.SPOT_STATE[k] == 0 and not self:failedLately(-k) and ecoam:SpotState(spot) == "free" then
			local i = grid:RawPosToIndex(spot.x, spot.z)
			if i and threatam:ThreatFor(UNIT, i) <= 0 and mapgm:Reachable(UNIT.mtype, x, z, spot.x, spot.z) then
				count = count + 1
				local distance = (spot.x - x) ^ 2 + (spot.z - z) ^ 2
				local n = count
				while n > 1 and DISTANCES[n - 1] > distance do --by insertion: the list is short
					OUT[n], DISTANCES[n] = OUT[n - 1], DISTANCES[n - 1]
					n = n - 1
				end
				OUT[n], DISTANCES[n] = k, distance
			end
		end
	end
	for n = #OUT, count + 1, -1 do
		OUT[n] = nil
	end
	return count
end

function BuildingsTM:SpotAt(k) --x, z of the spot k
	local spot = self.SPOTS[k] ---@type table
	return spot.x, spot.z
end

--the spot k promised to builderID for the extractor defID; its key and x, z, nil if the engine says no
function BuildingsTM:TakeSpot(k, defID, builderID)
	local spot = self.SPOTS[k] ---@type table
	if self.SPOT_STATE[k] ~= 0 or spTestBuildOrder(defID, spot.x, spot.y, spot.z, FACING) == 0 then
		return
	end
	self.SPOT_STATE[k] = -builderID
	self:DrawDebug()
	return -k, spot.x, spot.z
end

function BuildingsTM:Failed(key) --an order failed there: the place is not given for a while
	self.FAILED[key] = spGetGameFrame()
end

function BuildingsTM:failedLately(key)
	local frame = self.FAILED[key]
	return frame ~= nil and spGetGameFrame() - frame < FAIL_WAIT
end

function BuildingsTM:Release(key, builderID) --the place is free again if builderID still has it
	local STATE, n = self:stateOf(key)
	if STATE and STATE[n] == -builderID then
		STATE[n] = 0
		self:DrawDebug()
	end
end

--the places of a role, or of the extractors without role: how many have a building or a builder, and how many of them
--are not built yet
function BuildingsTM:Count(role)
	local total, pending = 0, 0
	if role then
		for _, i in ipairs(self.OPEN.LIST) do
			local CELL = self.OPEN:Get(i)
			if CELL.role == role then
				total, pending = self:countStates(CELL.STATE, total, pending)
			end
		end
		return total, pending
	end
	return self:countStates(self.SPOT_STATE, total, pending)
end

function BuildingsTM:countStates(STATE, total, pending)
	for n = 1, #STATE do
		local state = STATE[n]
		if state ~= 0 then
			total = total + 1
			if state < 0 or not self.FINISHED[state] then
				pending = pending + 1
			end
		end
	end
	return total, pending
end

function BuildingsTM:BlockAt(x, z) --the cell opened by us with x, z in its block, nil if none
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not i or not self.OPEN:IsMarked(i) then
		return
	end
	local left, top = self:cornerOf(i)
	local size = self.ai.gridgm.gridSize ---@type number
	if x < left + CORRIDOR or x > left + size - CORRIDOR or z < top + CORRIDOR or z > top + size - CORRIDOR then
		return
	end
	return i
end

function BuildingsTM:Corridor(i, x, z) --x, z in the middle of the corridor of the cell i, on the closest side to x, z
	local left, top = self:cornerOf(i)
	local size = self.ai.gridgm.gridSize ---@type number
	local half = CORRIDOR / 2
	local west, east = x - left - CORRIDOR, left + size - CORRIDOR - x
	local north, south = z - top - CORRIDOR, top + size - CORRIDOR - z
	local least = math.min(west, east, north, south)
	if least == west then
		return left + half, z
	elseif least == east then
		return left + size - half, z
	elseif least == north then
		return x, top + half
	end
	return x, top + size - half
end

--true if a unit of ours in a block of ours, with the largest footprint of them, cannot reach the corridor: for the
--stats. No new footprint
function BuildingsTM:Trapped(x, z, unitDefID)
	local i = self:BlockAt(x, z)
	if not i then
		return false
	end
	local UNIT = self.ai.armygm.DEFS[unitDefID] ---@type table
	local size = math.ceil(math.max(UNIT.xsize, UNIT.zsize) * 8 / SQUARE)
	local left, top = self:cornerOf(i)
	self:blockSquares(i, left, top)
	self:flood(size)
	return not self:canLeave(x, z, size, left, top)
end

function BuildingsTM:Stats() --of the trap test: floods, places skipped, milliseconds (MEASURE)
	return self.stats
end

-- the places

function BuildingsTM:stateOf(key) --the STATE that holds the place of key, and its place in it
	if key < 0 then
		return self.SPOT_STATE, -key
	end
	local i, n = math.floor(key / KEY_STEP), key % KEY_STEP
	local CELL = self.OPEN:GetMarked(i)
	return CELL and CELL.STATE, n
end

function BuildingsTM:takePlace(i, CELL, builderID) --the first free place of the cell, promised to builderID
	local PLACES, STATE = CELL.PLACES, CELL.STATE
	for n = 1, #STATE do
		if STATE[n] == 0 and not self:failedLately(i * KEY_STEP + n) then
			local x, z = PLACES[2 * n - 1], PLACES[2 * n]
			if spTestBuildOrder(CELL.defID, x, spGetGroundHeight(x, z), z, FACING) ~= 0 then
				if not self:traps(i, CELL, n) then
					STATE[n] = -builderID
					self:DrawDebug()
					return i * KEY_STEP + n, x, z
				end
				self.stats.skipped = self.stats.skipped + 1
			end
		end
	end
end

-- the cells

function BuildingsTM:openCell(role, defID, UNIT) --the best cell for the role with a place for defID, opened; nil if none
	local best = self:labNucleus(role, defID, UNIT) or self:bestCandidate(role, defID, UNIT)
	if not best then
		return
	end
	local CELL = self.OPEN:Get(best)
	self.OPEN:Mark(best)
	CELL.role, CELL.defID = role, defID
	CELL.PLACES = self:placesOf(role, defID, best)
	for n = 1, #CELL.PLACES / 2 do
		CELL.STATE[n] = 0
	end
	self:EchoDebug("open", role, best, #CELL.PLACES / 2)
	return best
end

function BuildingsTM:labNucleus(role, defID, UNIT) --the cell of the lab of the T1 nucleus of EcoAM, if the lab fits there
	if role ~= "lab" then
		return
	end
	for _, NUCLEUS in ipairs(self.ai.ecoam:Nuclei(self.teamId)) do
		if NUCLEUS.kind == "T1" and self:canOpen(NUCLEUS.INDEX, role, defID, UNIT) then
			return NUCLEUS.INDEX
		end
	end
end

--the closest to the base of the cells around the start (and the lab) that may open; of two as close, the higher LabScore
function BuildingsTM:bestCandidate(role, defID, UNIT)
	local count = self:candidates(role)
	local baseX, baseZ = self:basePoint()
	if not baseX or not baseZ then
		return
	end
	local CELLS = self.ai.gridgm.CELLS ---@type table<integer, table>
	local ecoam = self.ai.ecoam ---@type table
	local best, least, bestScore = nil, math.huge, 0 ---@type integer?, number, number
	for k = 1, count do
		local i = self.CANDIDATES[k] --[[@as integer]]
		if self:canOpen(i, role, defID, UNIT) then
			local POS = CELLS[i].POS ---@type table
			local distance = (POS.x - baseX) ^ 2 + (POS.z - baseZ) ^ 2
			local score = (role == "lab" and ecoam:LabScore(i, self.teamId) or 0) --[[@as number]]
			if distance < least or distance == least and score > bestScore then
				best, least, bestScore = i, distance, score
			end
		end
	end
	return best
end

function BuildingsTM:candidates(role) --the cells around the start, and the lab for the solars, in CANDIDATES; how many
	local start = self.ai.ecoam:StartOf(self.teamId)
	local count = 0
	if start then
		count = self:addArea(start, role == "lab" and LAB_REACH or SOLAR_REACH, count)
	end
	if role == "solar" then
		for _, i in ipairs(self.OPEN.LIST) do
			if self.OPEN:Get(i).role == "lab" then
				count = self:addArea(i, LAB_SOLAR_REACH, count)
			end
		end
	end
	for k = #self.CANDIDATES, count + 1, -1 do
		self.CANDIDATES[k] = nil
	end
	return count
end

function BuildingsTM:addArea(i, reach, count)
	local grid = self.ai.gridgm
	local CELL = grid.CELLS[i]
	for n = 1, grid:AreaCells(CELL.X, CELL.Z, reach, self.AREA) do
		count = count + 1
		self.CANDIDATES[count] = self.AREA[n]
	end
	return count
end

--not opened, not of another team for EcoAM, ours, without threat for UNIT, on the network of the start for it, with a place
function BuildingsTM:canOpen(i, role, defID, UNIT)
	if self.OPEN:IsMarked(i) then
		return false
	end
	local _, owner = self.ai.ecoam:CellRole(i)
	if owner and owner ~= self.teamId or self.ai.territoryam:IsHostile("G", i) then
		return false
	elseif self.ai.threatam:ThreatFor(UNIT, i) > 0 then
		return false
	end
	local start = self.ai.ecoam:StartOf(self.teamId)
	local network = start and self.ai.mapgm:NetworkAt(UNIT.mtype, start) or 0
	if network > 0 and self.ai.mapgm:NetworkAt(UNIT.mtype, i) ~= network then
		return false
	end
	local PLACES = self:placesOf(role, defID, i)
	return PLACES ~= nil and #PLACES > 0
end

--x, z between the start and the extractors of ours near it, the commander's: the energy goes close to all of them
function BuildingsTM:basePoint()
	local startX, _, startZ = spGetTeamStartPosition(self.teamId)
	if not startX or not startZ then
		return
	end
	local x, z, count = startX, startZ, 1
	for k, state in ipairs(self.SPOT_STATE) do
		local spot = self.SPOTS[k] --[[@as table]]
		if state ~= 0 and (spot.x - startX) ^ 2 + (spot.z - startZ) ^ 2 <= BASE_MEX_REACH * BASE_MEX_REACH then
			x, z, count = x + spot.x, z + spot.z, count + 1
		end
	end
	return x / count, z / count
end

-- the trap test: a flood on the squares of the cell, from its corridor

--true if the place n of the cell would close in a unit of ours that is in the block: tried only when one is there
function BuildingsTM:traps(i, CELL, n)
	local left, top = self:cornerOf(i)
	local size = self.ai.gridgm.gridSize ---@type number
	local units = spGetUnitsInRectangle(
		left + CORRIDOR,
		top + CORRIDOR,
		left + size - CORRIDOR,
		top + size - CORRIDOR,
		self.teamId
	)
	local DEFS, largest = self.ai.armygm.DEFS, 0
	for _, unitID in ipairs(units) do
		local UNIT = DEFS[spGetUnitDefID(unitID)]
		if UNIT and not UNIT.isImmobile then
			largest = math.max(largest, UNIT.xsize, UNIT.zsize)
		end
	end
	if largest == 0 then
		return false
	end
	local start = MEASURE and Spring.GetTimerMicros() or nil
	local unitSize = math.ceil(largest * 8 / SQUARE)
	self:blockSquares(i, left, top)
	local halfX, halfZ = self:halfOf(CELL.defID)
	local x, z = CELL.PLACES[2 * n - 1], CELL.PLACES[2 * n]
	self:fill(
		self.BLOCKED,
		self:squareOf(x - halfX, left),
		self:squareOf(z - halfZ, top),
		2 * halfX / SQUARE,
		2 * halfZ / SQUARE
	)
	self:flood(unitSize)
	local trapped = false
	for _, unitID in ipairs(units) do
		local UNIT = DEFS[spGetUnitDefID(unitID)]
		if UNIT and not UNIT.isImmobile then
			local unitX, _, unitZ = spGetUnitPosition(unitID)
			trapped = trapped or not self:canLeave(unitX, unitZ, unitSize, left, top)
		end
	end
	self.stats.floods = self.stats.floods + 1
	if start then
		self.stats.ms = self.stats.ms + Spring.DiffTimers(Spring.GetTimerMicros(), start, true, true)
	end
	return trapped
end

function BuildingsTM:squareOf(coordinate, origin) --the square from 0 of a coordinate on a side of the cell
	return math.floor((coordinate - origin) / SQUARE)
end

--BLOCKED: the squares of the cell under the buildings there, of every team, and under the places promised to a builder
function BuildingsTM:blockSquares(i, left, top)
	local BLOCKED, side = self.BLOCKED, self.side
	local size = self.ai.gridgm.gridSize ---@type number
	for k = 1, side * side do
		BLOCKED[k] = false
	end
	local DEFS = self.ai.armygm.DEFS
	for _, unitID in ipairs(spGetUnitsInRectangle(left, top, left + size, top + size)) do
		local UNIT = DEFS[spGetUnitDefID(unitID)]
		if UNIT and UNIT.isImmobile then
			self:blockUnit(unitID, UNIT, left, top)
		end
	end
	local CELL = self.OPEN:GetMarked(i)
	if not CELL then
		return
	end
	local halfX, halfZ = self:halfOf(CELL.defID)
	for n, state in ipairs(CELL.STATE) do
		if state < 0 then
			local x, z = CELL.PLACES[2 * n - 1], CELL.PLACES[2 * n]
			self:fill(
				BLOCKED,
				self:squareOf(x - halfX, left),
				self:squareOf(z - halfZ, top),
				2 * halfX / SQUARE,
				2 * halfZ / SQUARE
			)
		end
	end
end

function BuildingsTM:blockUnit(unitID, UNIT, left, top) --the squares under a building in BLOCKED
	local x, _, z = spGetUnitPosition(unitID)
	if not x or not z then
		return
	end
	local halfX, halfZ = UNIT.xsize * 4, UNIT.zsize * 4
	if (spGetUnitBuildFacing(unitID) or 0) % 2 == 1 then
		halfX, halfZ = halfZ, halfX
	end
	local column, row = self:squareOf(x - halfX, left), self:squareOf(z - halfZ, top)
	local wide = self:squareOf(x + halfX - 1, left) - column + 1
	local deep = self:squareOf(z + halfZ - 1, top) - row + 1
	self:fill(self.BLOCKED, column, row, wide, deep)
end

--REACHED: the squares where the top left of a unit of unitSize squares fits, connected to the corridor
function BuildingsTM:flood(unitSize)
	local side, edge = self.side, self.edge
	local FITS, REACHED, QUEUE = self.FITS, self.REACHED, self.QUEUE
	self.stamp = self.stamp + 1
	local stamp, count = self.stamp, 0
	local last = side - unitSize
	for c = 0, side - 1 do
		for r = 0, side - 1 do
			local k = c * side + r + 1
			local fits = c <= last and r <= last and self:isClear(self.BLOCKED, c, r, unitSize, unitSize)
			FITS[k] = fits
			if fits and (c < edge or r < edge or c + unitSize > side - edge or r + unitSize > side - edge) then
				count = count + 1
				QUEUE[count], REACHED[k] = k, stamp
			end
		end
	end
	local head = 1
	while head <= count do
		local k = QUEUE[head] --[[@as number]]
		local c, r = math.floor((k - 1) / side), (k - 1) % side
		count = self:reach(c - 1, r, count, stamp)
		count = self:reach(c + 1, r, count, stamp)
		count = self:reach(c, r - 1, count, stamp)
		count = self:reach(c, r + 1, count, stamp)
		head = head + 1
	end
end

function BuildingsTM:reach(c, r, count, stamp)
	local side = self.side
	if c < 0 or r < 0 or c >= side or r >= side then
		return count
	end
	local k = c * side + r + 1
	if self.FITS[k] and self.REACHED[k] ~= stamp then
		self.REACHED[k] = stamp
		count = count + 1
		self.QUEUE[count] = k
	end
	return count
end

--the unit at x, z reaches the corridor: from where it is, or, if it stands on a footprint, from a square at most PUSH away
function BuildingsTM:canLeave(x, z, unitSize, left, top)
	local side = self.side
	local half = unitSize * SQUARE / 2
	local column = math.max(0, math.min(side - unitSize, self:squareOf(x - half, left)))
	local row = math.max(0, math.min(side - unitSize, self:squareOf(z - half, top)))
	local stamp = self.stamp
	if self:isClear(self.BLOCKED, column, row, unitSize, unitSize) then
		return self.REACHED[column * side + row + 1] == stamp
	end
	for c = math.max(0, column - PUSH), math.min(side - 1, column + PUSH) do
		for r = math.max(0, row - PUSH), math.min(side - 1, row + PUSH) do
			if self.REACHED[c * side + r + 1] == stamp then
				return true
			end
		end
	end
	return false
end

-- the events: the buildings of ours on the places and the spots

function BuildingsTM:UnitCreated(unit, unitDefId, teamId)
	if teamId ~= self.teamId then
		return
	end
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	if not UNIT or not UNIT.isImmobile then
		return
	end
	local unitID = unit:ID()
	local x, _, z = spGetUnitPosition(unitID)
	if not x then
		return
	end
	local key = UNIT.category == "mex" and self:spotKeyAt(x, z) or self:placeKeyAt(x, z, unitDefId)
	if key then
		local STATE, n = self:stateOf(key)
		STATE[n] = unitID
		self.BY_UNIT[unitID] = key
		self:DrawDebug()
	end
end

function BuildingsTM:UnitBuilt(unit)
	local unitID = unit:ID()
	if self.BY_UNIT[unitID] then
		self.FINISHED[unitID] = true
	end
end

function BuildingsTM:UnitDead(unit)
	local unitID = unit:ID()
	local key = self.BY_UNIT[unitID]
	if not key then
		return
	end
	self.BY_UNIT[unitID], self.FINISHED[unitID] = nil, nil
	local STATE, n = self:stateOf(key)
	if STATE and STATE[n] == unitID then
		STATE[n] = 0
	end
	self:DrawDebug()
end

function BuildingsTM:spotKeyAt(x, z) --of the spot within SPOT_REACH of x, z, the closest; nil if none
	local best, least = nil, SPOT_REACH * SPOT_REACH ---@type integer?, number
	for k, spot in ipairs(self.SPOTS) do
		local distance = (spot.x - x) ^ 2 + (spot.z - z) ^ 2
		if distance <= least then
			best, least = k, distance
		end
	end
	return best and -best
end

function BuildingsTM:placeKeyAt(x, z, unitDefId) --of the place at x, z of a cell of ours for unitDefId; nil if none
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local CELL = i and self.OPEN:GetMarked(i)
	if not CELL or CELL.defID ~= unitDefId then
		return
	end
	local PLACES = CELL.PLACES
	for n = 1, #CELL.STATE do
		if math.abs(PLACES[2 * n - 1] - x) < 1 and math.abs(PLACES[2 * n] - z) < 1 then
			return i * KEY_STEP + n
		end
	end
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
local ROLE_COLOURS = { lab = "whiteGlass", solar = "yellowGlass" } ---@type table<string, string>

function BuildingsTM:DrawDebug()
	if not self.drawDebug then
		return
	end
	self.map:EraseAll(CHANNEL)
	local grid = self.ai.gridgm ---@type table
	for _, i in ipairs(self.OPEN.LIST) do
		local CELL = self.OPEN:Get(i)
		grid:DrawCell(self.map, i, COLOURS[ROLE_COLOURS[CELL.role]], CELL.role .. " team " .. self.teamId, CHANNEL)
		local halfX, halfZ = self:halfOf(CELL.defID)
		for n, state in ipairs(CELL.STATE) do
			local x, z = CELL.PLACES[2 * n - 1], CELL.PLACES[2 * n]
			local colour = state == 0 and COLOURS.white or state < 0 and COLOURS.yellow or COLOURS.green
			self.map:DrawRectangle(
				{ x = x - halfX, z = z - halfZ },
				{ x = x + halfX, z = z + halfZ },
				colour,
				nil,
				false,
				CHANNEL
			)
		end
	end
	for k, state in ipairs(self.SPOT_STATE) do
		if state < 0 then
			self.map:DrawPoint(self.SPOTS[k], COLOURS.yellow, "mex for " .. -state, CHANNEL)
		end
	end
end
