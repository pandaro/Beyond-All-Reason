shard_include("toolbox")
shard_include("faction_lists")
shard_include("places_gm")

--where the team builds: the cells it opens for a role, the places of each cell in a row, which places are taken or
--promised to a builder, and the extractors on the metal spots
BuildingsTM = class(Module)

--the cells of GridGM opened for a role are blocks of PlacesGM: the corridor, the squares and the facing are its
local CORRIDOR, SQUARE, FACING = PlacesGM.CORRIDOR, PlacesGM.SQUARE, PlacesGM.FACING
local SOLAR_REACH = 2 --cells around the start where a cell of solars may open
local LAB_SOLAR_REACH = 1 --and around the lab
local LAB_REACH = 2 --cells around the start where the lab goes when the nucleus of EcoAM has no room for it
local MIX_REACH = 1 --cells around the lab where a cell of the role mix may open (single buildings of any footprint)
local NANO_REACH = 1 --cells around the lab where a cell of nano turrets may open
local NANO_PER_CELL = 16 --nano turrets at most in a cell of the role nano
--cells around a point where a cell of the role may open, and where its cells opened count, for PlaceNear: the role
--outpost holds the buildings out of the base (radars, towers near the front)
local NEAR_REACH = { outpost = 1 } ---@type table<string, integer>
local OUT_OF_BASE = { mix = true, outpost = true } ---@type table<string, boolean> roles not in the middle of the base
local ROLE_LIMIT = { nano = NANO_PER_CELL } ---@type table<string, integer> the own places used of a cell of the role
local EXTRA_ROLE = "mix" --the role of PlacesGM whose places a building takes in a cell of another building
local BASE_MEX_REACH = 600 --elmos from the start: the extractors there are the commander's, the energy goes near them
local SPOT_REACH = 48 --elmos from a spot to the extractor that takes it
local PUSH = 4 --squares a unit under a new footprint may be pushed by the engine (BuggerOffRectangle) to get out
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

--a cell has its own places, of the building it was opened for (PlacesGM's list), and after them the extra places of other
--buildings, added when taken: STATE holds both, the own ones first
local function resetCell(CELL)
	CELL.role = nil ---@type string?
	CELL.defID = nil ---@type integer? the building of its own places
	CELL.PLACES = nil ---@type number[]? x, z of every own place, in a row
	CELL.base = 0 ---@type integer the own places used: the first ones of STATE
	CELL.EXTRAS = CELL.EXTRAS or {} ---@type number[] x, z, defID of every extra place, in a row
	CELL.STATE = CELL.STATE or {} ---@type integer[] place -> 0 free, the ID of the building on it, minus the builder that has it
	for n = #CELL.STATE, 1, -1 do
		CELL.STATE[n] = nil
	end
	for n = #CELL.EXTRAS, 1, -1 do
		CELL.EXTRAS[n] = nil
	end
end

local function placeAt(CELL, n) --x, z and the building of the place n of the cell
	local base = CELL.base
	if n <= base then
		return CELL.PLACES[2 * n - 1], CELL.PLACES[2 * n], CELL.defID
	end
	local k = 3 * (n - base)
	return CELL.EXTRAS[k - 2], CELL.EXTRAS[k - 1], CELL.EXTRAS[k]
end

local function countIn(CELL, defID) --the places of defID in the cell with a building or a builder
	local count = 0
	for n, state in ipairs(CELL.STATE) do
		local _, _, placeDefID = placeAt(CELL, n)
		count = count + ((state ~= 0 and placeDefID == defID) and 1 or 0)
	end
	return count
end

function BuildingsTM:Init()
	self.DebugEnabled = false ---@type boolean
	self.drawDebug = false ---@type boolean how to see the drawings: MapGM:Init
	self.drawChannels = { CHANNEL } ---@type integer[] what DebugGM erases when the drawings go off
	self:EchoDebug("BuildingsTM START")
	local grid = self.ai.gridgm
	self.teamId = self.ai.id ---@type integer
	self.side = self.ai.placesgm.side ---@type number squares on a side of a cell
	self.edge = self.ai.placesgm.edge ---@type integer squares of the corridor
	self.OPEN = grid:NewLayer(resetCell) --the cells opened for a role, in the order they were opened
	self.BY_UNIT = {} ---@type table<integer, integer?> unit ID of a building of ours on a place -> its place
	self.FINISHED = {} ---@type table<integer, boolean?> the same, built
	self.FAILED = {} ---@type table<integer, integer?> place -> the frame an order failed there
	self:spots()
	self:scratch()
	self.stats = { floods = 0, skipped = 0, ms = 0 } ---@type table<string, number> of the trap test
	self:EchoDebug("BuildingsTM STOP")
end

function BuildingsTM:scratch() --tables used again by every call
	self.CANDIDATES = {} ---@type integer[] the cells that may open
	self.NEAR_CELLS = {} ---@type integer[] the cells where PlaceNear looks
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
	self.SPOT_DISTANCES = {} ---@type number[] of the spots that Spots gives, in the same order
end

function BuildingsTM:isClear(SQUARES, column, row, wide, deep)
	return Toolbox.IsClear(SQUARES, self.side, column, row, wide, deep)
end

function BuildingsTM:fill(SQUARES, column, row, wide, deep)
	Toolbox.Fill(SQUARES, self.side, column, row, wide, deep)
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

--the same, on the free place closest to x, z: of the cells of the role opened (of any building: defID may take an extra
--place there), or else of the cell, among the ones that may open, that has the closest one. For a role of NEAR_REACH,
--only the cells near x, z
function BuildingsTM:PlaceNear(role, defID, builderID, UNIT, x, z)
	local OPEN, CELLS, count = self.OPEN, self.NEAR_CELLS, 0
	local reach = NEAR_REACH[role]
	local grid = self.ai.gridgm
	local X, Z = grid:IndexToGrid(grid:RawPosToIndex(x, z) or 1)
	for _, i in ipairs(OPEN.LIST) do
		local cellX, cellZ = grid:IndexToGrid(i)
		local near = not reach or math.abs(cellX - X) <= reach and math.abs(cellZ - Z) <= reach
		if near and OPEN:Get(i).role == role then
			count = count + 1
			CELLS[count] = i
		end
	end
	local key, placeX, placeZ = self:takeNearest(CELLS, count, defID, builderID, x, z)
	if key then
		return key, placeX, placeZ
	end
	local i = self:openNear(role, defID, UNIT, x, z)
	if i then
		CELLS[1] = i
		return self:takeNearest(CELLS, 1, defID, builderID, x, z)
	end
end

--the same, an extra place in a cell of the lab, the closest to x, z, while the cell has fewer than most of defID
function BuildingsTM:PlaceInLab(defID, builderID, x, z, most)
	local OPEN, CELLS = self.OPEN, self.NEAR_CELLS
	for _, i in ipairs(OPEN.LIST) do
		local CELL = OPEN:Get(i)
		if CELL.role == "lab" and countIn(CELL, defID) < most then
			CELLS[1] = i
			local key, placeX, placeZ = self:takeNearest(CELLS, 1, defID, builderID, x, z)
			if key then
				return key, placeX, placeZ
			end
		end
	end
end

--the places of defID in our cells, own or extra: how many have a building or a builder, and how many of them are not
--built yet
function BuildingsTM:CountOf(defID)
	local total, pending = 0, 0
	for _, i in ipairs(self.OPEN.LIST) do
		local CELL = self.OPEN:Get(i)
		for n, state in ipairs(CELL.STATE) do
			local _, _, placeDefID = placeAt(CELL, n)
			if state ~= 0 and placeDefID == defID then
				total = total + 1
				pending = pending + ((state < 0 or not self.FINISHED[state]) and 1 or 0)
			end
		end
	end
	return total, pending
end

--x, z in the middle of the buildings of the base: the ones on the own places of our cells but the roles out of the base
--(OUT_OF_BASE), and our
--extractors near the start; the start if none. nil without a start
function BuildingsTM:BaseCentre()
	local startX, _, startZ = spGetTeamStartPosition(self.teamId)
	if not startX or not startZ then
		return
	end
	local x, z, count = 0, 0, 0
	for _, i in ipairs(self.OPEN.LIST) do
		local CELL = self.OPEN:Get(i)
		if not OUT_OF_BASE[CELL.role] then
			for n = 1, CELL.base do
				if CELL.STATE[n] > 0 then
					x, z, count = x + CELL.PLACES[2 * n - 1], z + CELL.PLACES[2 * n], count + 1
				end
			end
		end
	end
	for k, state in ipairs(self.SPOT_STATE) do
		local spot = self.SPOTS[k] --[[@as table]]
		if state > 0 and (spot.x - startX) ^ 2 + (spot.z - startZ) ^ 2 <= BASE_MEX_REACH * BASE_MEX_REACH then
			x, z, count = x + spot.x, z + spot.z, count + 1
		end
	end
	if count == 0 then
		return startX, startZ
	end
	return x / count, z / count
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

function BuildingsTM:SpotCount() --the metal spots, the ones of Extractor
	return #self.SPOTS
end

function BuildingsTM:Extractor(k) --x, z of the spot k if an extractor of ours is on it, built or under way; nil if not
	if self.SPOT_STATE[k] > 0 then
		return self:SpotAt(k)
	end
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

--the own places of the cells of a role, or the spots of the extractors without role: how many have a building or a
--builder, and how many of them are not built yet
function BuildingsTM:Count(role)
	local total, pending = 0, 0
	if role then
		for _, i in ipairs(self.OPEN.LIST) do
			local CELL = self.OPEN:Get(i)
			if CELL.role == role then
				total, pending = self:countStates(CELL.STATE, CELL.base, total, pending)
			end
		end
		return total, pending
	end
	return self:countStates(self.SPOT_STATE, #self.SPOT_STATE, total, pending)
end

function BuildingsTM:countStates(STATE, last, total, pending)
	for n = 1, last do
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
	local left, top = self.ai.placesgm:CornerOf(i)
	local size = self.ai.gridgm.gridSize ---@type number
	if x < left + CORRIDOR or x > left + size - CORRIDOR or z < top + CORRIDOR or z > top + size - CORRIDOR then
		return
	end
	return i
end

function BuildingsTM:Corridor(i, x, z) --x, z in the middle of the corridor of the cell i, on the closest side to x, z
	local left, top = self.ai.placesgm:CornerOf(i)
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
	local left, top = self.ai.placesgm:CornerOf(i)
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

function BuildingsTM:takePlace(i, CELL, builderID) --the first free own place of the cell, promised to builderID
	local STATE = CELL.STATE
	for n = 1, CELL.base do
		if STATE[n] == 0 and not self:failedLately(i * KEY_STEP + n) then
			local key, x, z = self:tryPlace(i, CELL, n, builderID)
			if key then
				return key, x, z
			end
		end
	end
end

--of the free places for defID of the first count cells of CELLS, the closest to x, z that is allowed, promised to
--builderID. In a cell of another building, the places of PlacesGM for defID there are extra places (minus their place in
--that list)
function BuildingsTM:takeNearest(CELLS, count, defID, builderID, x, z)
	local ORDER = {} ---@type [integer, integer, number][] cell, place, distance squared
	for k = 1, count do
		local i = CELLS[k] --[[@as integer]]
		local CELL = self.OPEN:Get(i)
		if CELL.defID == defID then
			for n = 1, CELL.base do
				if CELL.STATE[n] == 0 and not self:failedLately(i * KEY_STEP + n) then
					local placeX, placeZ = placeAt(CELL, n)
					ORDER[#ORDER + 1] = { i, n, (placeX - x) ^ 2 + (placeZ - z) ^ 2 }
				end
			end
		else
			local PLACES = self.ai.placesgm:Places(EXTRA_ROLE, defID, i) or {}
			for m = 1, #PLACES / 2 do
				ORDER[#ORDER + 1] = { i, -m, (PLACES[2 * m - 1] - x) ^ 2 + (PLACES[2 * m] - z) ^ 2 }
			end
		end
	end
	table.sort(ORDER, function(a, b)
		if a[3] ~= b[3] then
			return a[3] < b[3]
		end
		return a[1] * KEY_STEP + a[2] < b[1] * KEY_STEP + b[2]
	end)
	for _, PLACE in ipairs(ORDER) do
		local i = PLACE[1] --[[@as integer]]
		local n = PLACE[2] --[[@as integer]]
		local key, placeX, placeZ ---@type integer?, number?, number?
		if n > 0 then
			key, placeX, placeZ = self:tryPlace(i, self.OPEN:Get(i), n, builderID)
		else
			key, placeX, placeZ = self:tryExtra(i, self.OPEN:Get(i), defID, -n, builderID)
		end
		if key then
			return key, placeX, placeZ
		end
	end
end

--the place n of the cell i promised to builderID, if it is allowed: its key and x, z
function BuildingsTM:tryPlace(i, CELL, n, builderID)
	local x, z, defID = placeAt(CELL, n)
	if not self:allowed(i, CELL, n, x, z, defID) then
		return
	end
	CELL.STATE[n] = -builderID
	self:DrawDebug()
	return i * KEY_STEP + n, x, z
end

--the place m of PlacesGM for defID in the cell i, an extra place of the cell, promised to builderID if it is allowed: its
--key and x, z. The extra place that is there already when it was taken before, else a new one
function BuildingsTM:tryExtra(i, CELL, defID, m, builderID)
	local PLACES = self.ai.placesgm:Places(EXTRA_ROLE, defID, i) --[[@as number[] ]]
	local x, z = PLACES[2 * m - 1], PLACES[2 * m]
	local EXTRAS, base = CELL.EXTRAS, CELL.base
	for k = 1, #EXTRAS / 3 do
		if EXTRAS[3 * k - 2] == x and EXTRAS[3 * k - 1] == z and EXTRAS[3 * k] == defID then
			local n = base + k
			if CELL.STATE[n] ~= 0 or self:failedLately(i * KEY_STEP + n) then
				return
			end
			return self:tryPlace(i, CELL, n, builderID)
		end
	end
	local n = #CELL.STATE + 1
	if n >= KEY_STEP or not self:allowed(i, CELL, n, x, z, defID) then
		return
	end
	EXTRAS[#EXTRAS + 1], EXTRAS[#EXTRAS + 2], EXTRAS[#EXTRAS + 3] = x, z, defID
	CELL.STATE[n] = -builderID
	self:DrawDebug()
	return i * KEY_STEP + n, x, z
end

--defID may stand on the place n of the cell i at x, z: the engine says yes, it is on no other place taken of the cell,
--not before the door of a lab, and it closes in nobody
function BuildingsTM:allowed(i, CELL, n, x, z, defID)
	if spTestBuildOrder(defID, x, spGetGroundHeight(x, z), z, FACING) == 0 then
		return false
	elseif self:overlaps(CELL, n, x, z, defID) then
		return false
	elseif self:traps(i, x, z, defID) then
		self.stats.skipped = self.stats.skipped + 1
		return false
	end
	return true
end

--defID at x, z on the place n is on another place of the cell with a building or a builder, or before the door of a
--lab there. The own places never overlap: only an extra place may
function BuildingsTM:overlaps(CELL, n, x, z, defID)
	if n <= CELL.base and #CELL.EXTRAS == 0 then
		return false
	end
	local placesgm = self.ai.placesgm
	local halfX, halfZ = placesgm:HalfOf(defID)
	for other, state in ipairs(CELL.STATE) do
		if other ~= n and state ~= 0 then
			local otherX, otherZ, otherDefID = placeAt(CELL, other)
			local otherHalfX, otherHalfZ = placesgm:HalfOf(otherDefID)
			local apartX = math.abs(otherX - x) >= halfX + otherHalfX
			--the door of a lab faces south (FACING): nothing of another building in the column before it
			local beforeDoor = CELL.role == "lab" and other <= CELL.base and n > CELL.base and z > otherZ
			if (not apartX) and (beforeDoor or math.abs(otherZ - z) < halfZ + otherHalfZ) then
				return true
			end
		end
	end
	return false
end

-- the cells

function BuildingsTM:openCell(role, defID, UNIT) --the best cell for the role with a place for defID, opened; nil if none
	local best = self:labNucleus(role, defID, UNIT) or self:bestCandidate(role, defID, UNIT)
	if best then
		self:open(best, role, defID)
	end
	return best
end

--of the cells that may open for the role, the one with the place for defID closest to x, z, opened; nil if none
function BuildingsTM:openNear(role, defID, UNIT, x, z)
	local best, least = nil, math.huge ---@type integer?, number
	for k = 1, self:candidates(role, x, z) do
		local i = self.CANDIDATES[k] --[[@as integer]]
		if self:canOpen(i, role, defID, UNIT) then
			local PLACES = self.ai.placesgm:Places(role, defID, i)
			for n = 1, #PLACES / 2 do
				local distance = (PLACES[2 * n - 1] - x) ^ 2 + (PLACES[2 * n] - z) ^ 2
				if distance < least then
					best, least = i, distance
				end
			end
		end
	end
	if best then
		self:open(best, role, defID)
	end
	return best
end

--the cell i for the role, with the places of defID all free: at most ROLE_LIMIT of them
function BuildingsTM:open(i, role, defID)
	local CELL = self.OPEN:Get(i)
	self.OPEN:Mark(i)
	CELL.role, CELL.defID = role, defID
	CELL.PLACES = self.ai.placesgm:Places(role, defID, i)
	CELL.base = math.min(#CELL.PLACES / 2, ROLE_LIMIT[role] or math.huge)
	for n = 1, CELL.base do
		CELL.STATE[n] = 0
	end
	self:EchoDebug("open", role, i, CELL.base)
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

--the cells around the start, and the lab for the energy, in CANDIDATES; for the roles mix and nano around the lab, or
--the start without a lab; for a role of NEAR_REACH around x, z; how many
function BuildingsTM:candidates(role, x, z)
	local start = self.ai.ecoam:StartOf(self.teamId)
	local count = 0
	local near = NEAR_REACH[role] and x and self.ai.gridgm:RawPosToIndex(x, z)
	if near then
		count = self:addArea(near, NEAR_REACH[role], count)
		start = nil
	elseif role == "mix" then
		count = self:aroundLab(MIX_REACH, count)
	elseif role == "nano" then
		count = self:aroundLab(NANO_REACH, count)
	end
	if start and count == 0 then
		count = self:addArea(start, role == "lab" and LAB_REACH or SOLAR_REACH, count)
	end
	if role == "solar" or role == "wind" then
		count = self:aroundLab(LAB_SOLAR_REACH, count)
	end
	for k = #self.CANDIDATES, count + 1, -1 do
		self.CANDIDATES[k] = nil
	end
	return count
end

function BuildingsTM:aroundLab(reach, count)
	for _, i in ipairs(self.OPEN.LIST) do
		if self.OPEN:Get(i).role == "lab" then
			count = self:addArea(i, reach, count)
		end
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
	local PLACES = self.ai.placesgm:Places(role, defID, i)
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

--true if defID at x, z in the cell i would close in a unit of ours that is in the block: tried only when one is there
---@return boolean
function BuildingsTM:traps(i, x, z, defID)
	local left, top = self.ai.placesgm:CornerOf(i)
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
	local halfX, halfZ = self.ai.placesgm:HalfOf(defID)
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
	for n, state in ipairs(CELL.STATE) do
		if state < 0 then
			local x, z, defID = placeAt(CELL, n)
			local halfX, halfZ = self.ai.placesgm:HalfOf(defID)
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
	if not CELL then
		return
	end
	for n = 1, #CELL.STATE do
		local placeX, placeZ, defID = placeAt(CELL, n)
		if defID == unitDefId and math.abs(placeX - x) < 1 and math.abs(placeZ - z) < 1 then
			return i * KEY_STEP + n
		end
	end
end

-- debug drawing

local COLOURS = Toolbox.COLOURS
---@type table<string, string>
local ROLE_COLOURS = {
	lab = "whiteGlass",
	solar = "yellowGlass",
	wind = "blueGlass",
	nano = "aquaGlass",
	mix = "redGlass",
	outpost = "purpleGlass",
}

function BuildingsTM:DrawDebug()
	if not self.drawDebug then
		return
	end
	self.map:EraseAll(CHANNEL)
	local grid = self.ai.gridgm ---@type table
	for _, i in ipairs(self.OPEN.LIST) do
		local CELL = self.OPEN:Get(i)
		grid:DrawCell(self.map, i, COLOURS[ROLE_COLOURS[CELL.role]], CELL.role .. " team " .. self.teamId, CHANNEL)
		for n, state in ipairs(CELL.STATE) do
			local x, z, defID = placeAt(CELL, n)
			local halfX, halfZ = self.ai.placesgm:HalfOf(defID)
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
