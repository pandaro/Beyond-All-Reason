shard_include("toolbox")
shard_include("debug_gm")
shard_include("faction_lists")
shard_include("places_gm")

--the register of the places of the team, of the family of PlacementTM (a decider, not a perceiver): the cells it opens for
--a role, the places of each cell in a row, the metal and geo spots, whether each place is free, promised to a builder or
--taken by a building of ours (one number for the three: SPOT_STATE, GEO_STATE, STATE), where an order failed, and where a
--building of ours was destroyed as it was made (buildings_deadly.lua). It
--answers which spots a builder may take (Spots, OpenSpots, OpenGeos, FreeGeo); the place in a cell is chosen by
--PlacementTM. The buildings that exist, of the whole alliance, are the cards of AlliesAM. The front line is read from TacticTM, the
--cells taken by a team of the alliance are in SignalsAM (Claim)
BuildingsTM = class(Module)

--the cells of GridGM opened for a role are blocks of PlacesGM: the corridor, the squares and the facing are its
local CORRIDOR, SQUARE, FACING = PlacesGM.CORRIDOR, PlacesGM.SQUARE, PlacesGM.FACING
local WEST, EAST, NORTH, SOUTH = PlacesGM.WEST, PlacesGM.EAST, PlacesGM.NORTH, PlacesGM.SOUTH
local isOpen = PlacesGM.IsOpen
--the roles of the energy: cells of the same building side by side are one block, with the corridor only around it, and
--every cell has a place for a nano turret unless one of another cell reaches it (nanoCovers)
local ECO = { solar = true, wind = true } ---@type table<string, boolean>
--TEMPORARY: a nano turret reaches a cell when the middle of the cell is within its build distance less this part of a
--cell: most of the cell, not only its middle
local NANO_COVER = 0.5 --@tune 0.25 1
--the cells next to a cell that join it in a block: the step on X and Z, the side of the cell open to it, and its side
--open to the cell
local JOINS = {
	{ -1, 0, WEST, EAST },
	{ 1, 0, EAST, WEST },
	{ 0, -1, NORTH, SOUTH },
	{ 0, 1, SOUTH, NORTH },
}
--decision 78 (the user): the cells are given one at a time, when needed, among the free ones next to the base (a side
--in common with a cell of ours); the first one around the start
local LAB_FREE = 1 --@tune 1 3 free cells next to a lab: its way out. The last ones are given to nobody
--order 58 (pandaro): at most this part of the cells of a square of 2 x 2 cells with a nano turret (NanoCrowded)
local NANO_SHARE = 0.5 --@tune 0.25 0.75
local START_REACH = 2 --@tune 1 4 cells around the start where the first cell opens, and around the middle of the base
--where one opens when none next to the base may
--the roles of the cells next to it that a role prefers, the first first: "first" the first cell of the energy, "eco" one of
--ECO, "base" any. A preference, not a veto: without any, the free cell closest to the middle of the base
local PREFER = {
	lab = { "base" },
	nano = { "lab", "eco" },
	mix = { "nano", "mix" },
	fusion = { "nano" },
	aconverter = { "nano", "mix" },
	solar = { "nano", "first" },
	wind = { "nano", "first" },
} ---@type table<string, string[]>
local NONE = {} ---@type string[]
local NANO_PER_CELL = 16 --@tune 8 32 nano turrets at most in a cell of the role nano
--cells around a point where a cell of the role may open, and where its cells opened count, for PlacementTM:PlaceNear: the role
--outpost holds the buildings out of the base (radars, towers near the front)
local NEAR_REACH = { outpost = 1 } ---@type table<string, integer>
local AWAY = { outpost = true } ---@type table<string, boolean> roles not in the base: no cell grows next to them
--the own places used of a cell of the role: one lab a cell, so that no other lab is before its door
local ROLE_LIMIT = { nano = NANO_PER_CELL, lab = 1 } ---@type table<string, integer>
local EXTRA_ROLE = "mix" --the role of PlacesGM whose places a building takes in a cell of another building
local BASE_MEX_REACH = 600 --@tune 300 1200 elmos from the start: the extractors there are the commander's, the energy goes near them
local SPOT_REACH = 48 --@tune 24 96 elmos from a spot to the extractor that takes it
local PUSH = 4 --@tune 2 8 squares a unit under a new footprint may be pushed by the engine (BuggerOffRectangle) to get out
local KEY_STEP = 256 --a place is a number, cell * KEY_STEP + its place in the cell; an extractor is minus its spot
local GEO_KEY = 1000000 --and a geothermal minus GEO_KEY and its geo spot
local CHANNEL = DebugGM.CHANNELS.buildingstm ---@type integer of the drawings
local NO_PLACES = {} --of a cell where PlacesGM has none for a building
--for PlacementTM, that chooses the cell and the place
BuildingsTM.NEAR_REACH, BuildingsTM.ECO, BuildingsTM.KEY_STEP = NEAR_REACH, ECO, KEY_STEP

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitBuildFacing = Spring.GetUnitBuildFacing
local spGetUnitsInRectangle = Spring.GetUnitsInRectangle
local spTestBuildOrder = Spring.TestBuildOrder
local spGetGroundHeight = Spring.GetGroundHeight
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
--buildings, added when taken: STATE holds both, the own ones first. A cell of the energy also has the place of its nano
--turret among the extra places, and the places of the building it was opened for that a new layout added (relayout); a
--place of an old layout that the new one does not keep is dropped, never given again
local function resetCell(CELL)
	CELL.role = nil ---@type string?
	CELL.defID = nil ---@type integer? the building of its own places
	CELL.PLACES = nil ---@type number[]? x, z of every own place, in a row
	CELL.base = 0 ---@type integer the own places used: the first ones of STATE
	CELL.facing = FACING ---@type integer of its own places
	CELL.mask = 0 ---@type integer the sides open to a cell of the same block (PlacesGM.WEST...)
	CELL.nanoWanted = false ---@type boolean laid out with a place for a nano turret
	CELL.nanoLaid = false ---@type boolean and it had room for it
	CELL.EXTRAS = CELL.EXTRAS or {} ---@type number[] x, z, defID of every extra place, in a row
	CELL.STATE = CELL.STATE or {} ---@type integer[] place -> 0 free, the ID of the building on it, minus the builder that has it
	CELL.DROPPED = CELL.DROPPED or {} ---@type table<integer, boolean?> place -> never given again
	Toolbox.ClearTail(CELL.STATE, 0)
	Toolbox.ClearTail(CELL.EXTRAS, 0)
	for n in pairs(CELL.DROPPED) do
		CELL.DROPPED[n] = nil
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

local function facingAt(CELL, n) --of the building of the place n: an own place faces as the cell, an extra one south
	return n <= CELL.base and CELL.facing or FACING
end

--the place n is of the building the cell was opened for: an own place, or one that a new layout added
local function isOwnKind(CELL, n)
	return n <= CELL.base or CELL.EXTRAS[3 * (n - CELL.base)] == CELL.defID
end

function BuildingsTM:Init()
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	local grid = self.ai.gridgm
	self.teamId = self.ai.id ---@type integer
	self.side = self.ai.placesgm.side ---@type number squares on a side of a cell
	self.edge = self.ai.placesgm.edge ---@type integer squares of the corridor
	self.OPEN = grid:NewLayer(resetCell) --the cells opened for a role, in the order they were opened
	self.BY_UNIT = {} ---@type table<integer, integer?> unit ID of a building of ours on a place -> its place
	self.FINISHED = {} ---@type table<integer, boolean?> the same, built
	self.FAILED = {} ---@type table<integer, table?> place -> an order failed there (Failed): the builder and its x, z
	--the places of FAILED that are given (LastChoice): 0 none, 1 the ones not in TRIED, 2 all
	self.choice, self.TRIED = 0, nil ---@type integer, table<integer, true?>?
	self.forgiven = 0 ---@type integer how many times places of FAILED were as the others again (StaticTM:airOpen)
	self.NANOS = {} ---@type table<integer, number?> unit def ID of a nano turret of FactionLists, or its twin -> its build distance
	for _, FACTION in pairs(FactionLists) do
		for _, name in ipairs({ FACTION.nano, WaterTwins[FACTION.nano] }) do
			local UNIT = self.ai.armygm.UNITS[name] ---@type table?
			if UNIT then
				self.NANOS[UNIT.defId] = UNIT.buildDistance or 0
			end
		end
	end
	self.KINDS = {} ---@type table<integer, string?> unit def ID -> its kind in FactionLists, of every side (countIn)
	for name, kind in pairs(BuildingKinds) do
		local UNIT = self.ai.armygm.UNITS[name] ---@type table?
		if UNIT then
			self.KINDS[UNIT.defId] = kind
		end
	end
	self:spots()
	self:scratch()
	self:initDeadly()
	self.stats = { floods = 0, skipped = 0, ms = 0 } ---@type table<string, number> of the trap test
	self.LAB_EXITS = {} ---@type table<table, table<integer, boolean[]>> places of PlacesGM -> lab -> its exits (labExits)
	self.threatened = 0 ---@type integer how many times canOpen left a cell for a threat (BuildersTM:openingJob)
end

function BuildingsTM:scratch() --tables used again by every call
	self.CANDIDATES = {} ---@type integer[] the cells that may open
	self.SEEN = {} ---@type table<integer, boolean?> the cells already in CANDIDATES

	self.AREA_CELLS = {} ---@type integer[] the cells near one (addArea)
	self.BLOCKED = {} ---@type boolean[] the squares of a cell with a building on them, or that will have one
	self.FITS = {} ---@type boolean[] the squares where the top left of a unit fits
	self.REACHED = {} ---@type integer[] square -> the stamp of the last flood that reached it
	self.QUEUE = {} ---@type number[]
	self.fillStamp = 0 ---@type integer
	for k = 1, self.side * self.side do
		self.BLOCKED[k], self.FITS[k], self.REACHED[k] = false, false, 0
	end
end

function BuildingsTM:spots() --the metal spots of MapGM: who has each one
	self.SPOTS = self.ai.mapgm.METALS ---@type table[] on a metal map, the ones chosen (MapGM:simplifyMetals)
	self.SPOT_STATE = {} ---@type integer[] spot -> 0 free, the ID of our extractor, minus the builder that has it
	self.UPGRADING = {} ---@type table<integer, integer?> spot -> the builder promised an advanced extractor on ours there
	for k = 1, #self.SPOTS do
		self.SPOT_STATE[k] = 0
	end
	self.GEOS = self.ai.mapgm.GEOS or {} ---@type table[] the geo spots of MapGM
	self.GEO_STATE = {} ---@type integer[] geo spot -> 0 free, the ID of our geothermal, minus the builder that has it
	for g = 1, #self.GEOS do
		self.GEO_STATE[g] = 0
	end
end

function BuildingsTM:isClear(SQUARES, column, row, wide, deep)
	return Toolbox.IsClear(SQUARES, self.side, column, row, wide, deep)
end

function BuildingsTM:fill(SQUARES, column, row, wide, deep)
	Toolbox.Fill(SQUARES, self.side, column, row, wide, deep)
end

-- what the others ask

--of the cells of the energy of ours that no nano turret reaches (NanoReach over 1) and that have no place for one, the
--one that they reach the least; nil if none. Not a cell crowded for the nano turret defID (NanoCrowded, order 58)
function BuildingsTM:NanoGap(defID)
	local worst, most = nil, 1 ---@type integer?, number
	for _, i in ipairs(self.OPEN.LIST) do
		local CELL = self.OPEN:Get(i)
		if ECO[CELL.role] and not self:hasNanoPlace(CELL) and not self:NanoCrowded(i, defID) then
			local reach = self:NanoReach(i)
			if reach > most then
				worst, most = i, reach
			end
		end
	end
	return worst
end

function BuildingsTM:hasNano(i, defID) --the cell i of ours has a nano turret defID: finished, under way or promised
	local CELL = self.OPEN:GetMarked(i)
	return CELL ~= nil and self:countIn(CELL, defID) > 0
end

--order 58 (pandaro): a nano turret defID in the cell i, that has none, would make one of the squares of 2 x 2 cells
--that hold it have more than NANO_SHARE of its cells with a nano turret (hasNano, of any role)
function BuildingsTM:NanoCrowded(i, defID)
	if self:hasNano(i, defID) then
		return false
	end
	local grid = self.ai.gridgm
	local X, Z = grid:IndexToGrid(i)
	for cornerX = X - 1, X do
		for cornerZ = Z - 1, Z do
			local count = 1
			for otherX = cornerX, cornerX + 1 do
				for otherZ = cornerZ, cornerZ + 1 do
					local other = (otherX ~= X or otherZ ~= Z) and grid:IsCellInGrid(otherX, otherZ)
					if other and self:hasNano(grid:GridToIndex(otherX, otherZ), defID) then
						count = count + 1
					end
				end
			end
			if count > 4 * NANO_SHARE then
				return true
			end
		end
	end
	return false
end

function BuildingsTM:hasNanoPlace(CELL) --a place of a nano turret, not dropped
	for n = 1, #CELL.STATE do
		local _, _, defID = placeAt(CELL, n)
		if self.NANOS[defID] and not CELL.DROPPED[n] then
			return true
		end
	end
	return false
end

--room for the nano turret nanoID in the cell i of the energy (NanoGap): a free place of the energy becomes its place
--("place"); in a full cell, a panel is to be reclaimed ("reclaim", the panel, and the key and x, z of the place of the
--nano turret there, promised to builderID); nil if none. And why the cell has no place for one: covered when it was laid
--out, or no room then. Without a reason it is an error, written in the log, and nothing is done
function BuildingsTM:NanoRoom(i, nanoID, builderID)
	local CELL = self.OPEN:GetMarked(i)
	if not CELL then
		return
	end
	local why = not CELL.nanoWanted and "covered when laid out" or not CELL.nanoLaid and "no room when laid out" or nil
	if not why then
		self:Warn("no place for a nano turret without a reason: team", self.teamId, "cell", i)
		return
	end
	local POS = self.ai.gridgm.CELLS[i].POS ---@type table
	local panel, panelN, least = nil, nil, math.huge ---@type integer?, integer?, number
	for n, state in ipairs(CELL.STATE) do
		if isOwnKind(CELL, n) and not CELL.DROPPED[n] then
			local x, z = placeAt(CELL, n)
			if state == 0 and self:keepPlace(CELL, x, z, nanoID, true) then
				CELL.DROPPED[n] = true
				self:DrawDebug()
				return "place", why
			end
			local distance = (x - POS.x) ^ 2 + (z - POS.z) ^ 2
			if state > 0 and self.FINISHED[state] and distance < least then
				panel, panelN, least = state, n, distance
			end
		end
	end
	local x, z = placeAt(CELL, panelN or 0)
	local n = panelN and self:keepPlace(CELL, x, z, nanoID, true)
	if not panel or not panelN or not n then
		return
	end
	CELL.DROPPED[panelN] = true
	CELL.STATE[n] = -builderID
	self:DrawDebug()
	return "reclaim", why, panel, i * KEY_STEP + n, x, z
end

--the panel of NanoRoom was not reclaimed: the place of the nano turret there is dropped, the panel keeps its place
function BuildingsTM:ReclaimFailed(key, builderID, panel)
	local STATE, n = self:stateOf(key)
	local CELL = self.OPEN:GetMarked(math.floor(key / KEY_STEP))
	if not STATE or not CELL or STATE[n] ~= -builderID then
		return
	end
	STATE[n], CELL.DROPPED[n] = 0, true
	for other, state in ipairs(STATE) do
		if state == panel then
			CELL.DROPPED[other] = nil
		end
	end
	self:DrawDebug()
end

function BuildingsTM:FacingOf(key) --of the building of the place of key: of a lab, its door to the middle of the map
	local i = key > 0 and math.floor(key / KEY_STEP)
	local CELL = i and self.OPEN:GetMarked(i)
	return CELL and facingAt(CELL, key % KEY_STEP) or FACING
end

--the places in our cells, own or extra, of defID or of its kind of another side (countIn): how many have a building or a
--builder, how many of them are not built yet, and of these how many are started (a building there, not finished); not in the cells of skipRole
function BuildingsTM:CountOf(defID, skipRole)
	local total, pending, started = 0, 0, 0
	for _, i in ipairs(self.OPEN.LIST) do
		local CELL = self.OPEN:Get(i)
		if CELL.role ~= skipRole then
			local cellTotal, cellPending, cellStarted = self:countIn(CELL, defID)
			total, pending, started = total + cellTotal, pending + cellPending, started + cellStarted
		end
	end
	return total, pending, started
end

--the same in a cell: its own places only if they are of the kind of defID, its extra places one by one (placeAt). Of a
--building of FactionLists the ones of every side count: a builder of another side makes its own (BuildersTM:DefOf)
function BuildingsTM:countIn(CELL, defID)
	local KINDS = self.KINDS
	local kind = KINDS[defID] or defID
	local STATE, EXTRAS, base = CELL.STATE, CELL.EXTRAS, CELL.base
	local total, pending, started = 0, 0, 0
	for n = (KINDS[CELL.defID] or CELL.defID) == kind and 1 or base + 1, #STATE do
		local state = STATE[n]
		local extraID = n > base and EXTRAS[3 * (n - base)]
		if state ~= 0 and (n <= base or (KINDS[extraID] or extraID) == kind) then
			local building = state > 0 and not self.FINISHED[state]
			total = total + 1
			pending = pending + ((state < 0 or building) and 1 or 0)
			started = started + (building and 1 or 0)
		end
	end
	return total, pending, started
end

--how many spots are free (SpotFree) for a builder of type UNIT at the start position of the team, counted up to most; 0
--without one
function BuildingsTM:StartSpots(UNIT, most)
	local x, z = self.ai.alliesam:Start(self.teamId)
	local count = 0
	for k = 1, x and #self.SPOTS or 0 do
		if count >= most then
			break
		elseif self:SpotFree(k, UNIT, x, z) then
			count = count + 1
		end
	end
	return count
end

--the spot k is free for the builder unitID (nil: any one) of type UNIT at x, z: free for EcoAM and for us, safe for it
--(ControlAM:SafeAt), behind the line if it flies (TacticTM:FlyerMay), with no building of another team on it nor promised to a builder of another team that arrives first
--(EcoAM:SpotTaken), where it arrives, and not before the door of a lab (spotAtDoor). The cheap questions first: the registers of the buildings are asked only for a safe
--spot
function BuildingsTM:SpotFree(k, UNIT, x, z, unitID)
	local spot, ecoam = self.SPOTS[k], self.ai.ecoam ---@type table, table
	return self.SPOT_STATE[k] == 0
		and ecoam:SpotState(spot) == "free"
		and not self:isFailed(-k)
		and self.ai.tactictm:FlyerMay(UNIT, spot.x, spot.z)
		and self.ai.controlam:SafeAt(UNIT, spot.x, spot.z, unitID)
		and not ecoam:SpotTaken(self.teamId, UNIT, x, z, spot, spGetGameFrame())
		and self.ai.mapgm:Reachable(UNIT.mtype, x, z, spot.x, spot.z)
		and not self:spotAtDoor(spot)
end

function BuildingsTM:spotAtDoor(spot) --an extractor on the spot would be before the door of a lab of the alliance
	local clear = self.ai.placesgm.SPOT_CLEAR
	return self.ai.alliesam:BeforeDoor(spot.x, spot.z, clear, clear)
end

local DISTANCES = {} ---@type table<integer, number> spot -> its distance squared, of the spots that sortSpots sorts

local function closer(a, b) --of two spots as far, the first of SPOTS first
	local first, second = DISTANCES[a], DISTANCES[b]
	return first < second or first == second and a < b
end

local function sortSpots(OUT, count) --the first count spots of OUT by DISTANCES, the closest first; no others are left
	Toolbox.ClearTail(OUT, count)
	table.sort(OUT, closer)
end

--the spots free (SpotFree) for the builder unitID (nil: any one) of type UNIT at x, z, within reach elmos of cx, cz when
--given. In OUT by their distance from x, z, the closest first; how many
function BuildingsTM:Spots(UNIT, x, z, OUT, cx, cz, reach, unitID)
	local count = 0
	for k, spot in ipairs(self.SPOTS) do
		local near = not cx or (spot.x - cx) ^ 2 + (spot.z - cz) ^ 2 <= reach * reach
		if near and self:SpotFree(k, UNIT, x, z, unitID) then
			count = count + 1
			OUT[count], DISTANCES[k] = k, (spot.x - x) ^ 2 + (spot.z - z) ^ 2
		end
	end
	sortSpots(OUT, count)
	return count
end

--the spots of PLACES not ours (the target of the army, TacticTM:raceCells; the next extractor, PlacementTM:nextMex), in OUT by
--their key; how many: free or of the enemy, not before the door of a lab (spotAtDoor), not promised to a builder of ours (STATE), with nothing of an ally on them, reached by UNIT from x, z.
--Wherever they are: the lane and the line do not count
local function openPlaces(self, PLACES, STATE, UNIT, x, z, OUT)
	local ecoam, mapgm, count = self.ai.ecoam, self.ai.mapgm, 0
	for k, spot in ipairs(PLACES) do
		local state = STATE[k] == 0 and ecoam:SpotState(spot)
		if (state == "free" or state == "enemy") and mapgm:Reachable(UNIT.mtype, x, z, spot.x, spot.z) then
			local _, whose = ecoam:TakenBy(self.teamId, spot.x, spot.z)
			if whose ~= "ally" and not self:spotAtDoor(spot) then
				count = count + 1
				OUT[count] = k
			end
		end
	end
	Toolbox.ClearTail(OUT, count)
	return count
end

function BuildingsTM:OpenSpots(UNIT, x, z, OUT) --the metal spots not ours (openPlaces)
	return openPlaces(self, self.SPOTS, self.SPOT_STATE, UNIT, x, z, OUT)
end

function BuildingsTM:OpenGeos(UNIT, x, z, OUT) --the geo spots not ours (openPlaces)
	return openPlaces(self, self.GEOS, self.GEO_STATE, UNIT, x, z, OUT)
end

--the geo spot free for the builder unitID of type UNIT at x, z, as the metal spots of Spots, where the team may work (MayWork)
--and behind the line (BehindLine, order 53; any without a line): the closest, its place and x, z; nil if none, or if the road to it is not safe (SafeRoad)
function BuildingsTM:FreeGeo(UNIT, x, z, unitID)
	local ecoam, mapgm, controlam = self.ai.ecoam, self.ai.mapgm, self.ai.controlam ---@type table, table, table
	local tactictm, frame = self.ai.tactictm, spGetGameFrame() ---@type table, integer
	local best, least = nil, math.huge ---@type integer?, number
	for g, spot in ipairs(self.GEOS) do
		local distance = (spot.x - x) ^ 2 + (spot.z - z) ^ 2
		local free = distance < least and self.GEO_STATE[g] == 0 and ecoam:SpotState(spot) == "free"
		free = free and not self:isFailed(-GEO_KEY - g)
		local behind = free and tactictm:MayWork(spot.x, spot.z) and tactictm:BehindLine(spot.x, spot.z) ~= false
		if behind and controlam:SafeAt(UNIT, spot.x, spot.z, unitID) then
			local taken = ecoam:SpotTaken(self.teamId, UNIT, x, z, spot, frame)
			if not taken and mapgm:Reachable(UNIT.mtype, x, z, spot.x, spot.z) and not self:spotAtDoor(spot) then
				best, least = g, distance
			end
		end
	end
	local spot = self.GEOS[best]
	if spot and controlam:SafeRoad(UNIT, x, z, spot.x, spot.z, unitID) then
		return best, spot.x, spot.z
	end
end

--the geo spot g promised to builderID for the geothermal defID; its key and x, z, nil if the engine says no (then
--it is the last choice: Failed)
function BuildingsTM:TakeGeo(g, defID, builderID)
	local spot = self.GEOS[g] ---@type table
	if self.GEO_STATE[g] ~= 0 or self:isDeadly(-GEO_KEY - g) then
		return
	elseif spTestBuildOrder(defID, spot.x, spot.y, spot.z, FACING) == 0 then
		self:Failed(-GEO_KEY - g, builderID)
		return
	end
	self.GEO_STATE[g] = -builderID
	return -GEO_KEY - g, spot.x, spot.z
end

function BuildingsTM:GeoCount() --the geo spots, the ones of Geo
	return #self.GEOS
end

function BuildingsTM:Geo(g) --x, z of the geo spot g if a geothermal of ours is on it, built or under way; nil if not
	if self.GEO_STATE[g] > 0 then
		local spot = self.GEOS[g] ---@type table
		return spot.x, spot.z
	end
end

function BuildingsTM:SpotCount() --the metal spots, the ones of Extractor
	return #self.SPOTS
end

--x, z of the spot k if an extractor of ours is on it, built or under way, and whether it is finished; nil if not
function BuildingsTM:Extractor(k)
	local state = self.SPOT_STATE[k]
	if state > 0 then
		local x, z = self:SpotAt(k)
		return x, z, self.FINISHED[state] == true
	end
end

function BuildingsTM:SpotAt(k) --x, z of the spot k
	local spot = self.SPOTS[k] ---@type table
	return spot.x, spot.z
end

function BuildingsTM:GeoAt(g) --x, z of the geo spot g
	local spot = self.GEOS[g] ---@type table
	return spot.x, spot.z
end

--the place of key (of a spot or a geo spot, TakeSpot, TakeUpgrade, TakeGeo) promised again to builderID for defID (order 53, the
--extractor after its tower); its key and x, z, nil if it is not free
function BuildingsTM:Retake(key, defID, builderID)
	if key <= -GEO_KEY then
		return self:TakeGeo(-key - GEO_KEY, defID, builderID)
	end
	local k = -key
	local level = self.ai.armygm.DEFS[defID].techLevel or 1
	if self.SPOT_STATE[k] > 0 and level > 1 then --on the extractor of level 1 that it takes the place of
		return self:TakeUpgrade(k, defID, builderID)
	end
	return self:TakeSpot(k, defID, builderID)
end

--order 74, the black box: a spot taken past the line by the boldness: "[SGO bb] <frame> <team> mexbold spot=12 p=0.62
--line=0.55 bold=0.40 ahead=300 army=line": p of the spot and of the line there (ControlAM:Advance), the boldness of the team
--(BoldReach), how far ahead of the line the spot is and the state of the army
function BuildingsTM:boldLine(spot, k)
	local tactictm = self.ai.tactictm
	if not DebugGM.BLACKBOX or not tactictm:InLane(spot.x, spot.z) then
		return
	end
	local ahead, lineX, lineZ = tactictm:AheadNow(spot.x, spot.z), tactictm:ClosestNow(spot.x, spot.z)
	if not ahead or ahead < 0 or not tactictm:boldPast(spot.x, spot.z, lineX, lineZ) then
		return
	end
	local grid, controlam = self.ai.gridgm, self.ai.controlam
	local pHere = controlam:Advance(grid:RawPosToIndex(spot.x, spot.z))
	local pLine = controlam:Advance(grid:RawPosToIndex(lineX, lineZ))
	DebugGM.BB(
		spGetGameFrame(),
		self.teamId,
		"mexbold",
		string.format(
			"spot=%d p=%.2f line=%.2f bold=%.2f ahead=%d army=%s",
			k,
			pHere or -1,
			pLine or -1,
			controlam:BoldNow(self.teamId),
			ahead,
			tactictm:State()
		)
	)
end

--the spot k promised to builderID for the extractor defID; its key and x, z, nil if the engine says no. With anyway
--(PlacementTM:nextMex) promised also if the engine says no, but where an order failed already, and true after x, z then
function BuildingsTM:TakeSpot(k, defID, builderID, anyway)
	local spot = self.SPOTS[k] ---@type table
	if self.SPOT_STATE[k] ~= 0 or self:isDeadly(-k) then
		return
	end
	local refused = spTestBuildOrder(defID, spot.x, spot.y, spot.z, FACING) == 0
	if refused and (not anyway or self.FAILED[-k]) then
		return
	end
	self.SPOT_STATE[k] = -builderID
	self:DrawDebug()
	self:boldLine(spot, k)
	return -k, spot.x, spot.z, refused or nil
end

--the spots with an extractor of ours finished that the advanced extractor defID may go on (of a lower level, without one
--promised), safe for a builder of type UNIT at x, z and where it arrives: in OUT by their distance from x, z, the
--closest first; how many. The engine reclaims the extractor below when the one on top is finished
--(unit_mex_upgrade_reclaimer.lua)
function BuildingsTM:Upgrades(defID, UNIT, x, z, OUT)
	local DEFS, controlam, mapgm = self.ai.armygm.DEFS, self.ai.controlam, self.ai.mapgm ---@type table, table, table
	local level = DEFS[defID].techLevel or 1
	local count = 0
	for k, spot in ipairs(self.SPOTS) do
		local state = self.SPOT_STATE[k] --[[@as integer]]
		local BELOW = state > 0 and self.FINISHED[state] and DEFS[spGetUnitDefID(state) or 0] ---@type table?
		local lower = BELOW and (BELOW.techLevel or 1) < level
		local free = lower and not self.UPGRADING[k] and not self:isFailed(-k)
		free = free and self.ai.tactictm:FlyerMay(UNIT, spot.x, spot.z)
		if free and controlam:SafeAt(UNIT, spot.x, spot.z) and mapgm:Reachable(UNIT.mtype, x, z, spot.x, spot.z) then
			count = count + 1
			OUT[count], DISTANCES[k] = k, (spot.x - x) ^ 2 + (spot.z - z) ^ 2
		end
	end
	sortSpots(OUT, count)
	return count
end

--the spots with an extractor of ours finished that the advanced extractor defID may go on, anywhere
function BuildingsTM:UpgradeCount(defID)
	local DEFS, count = self.ai.armygm.DEFS, 0
	local level = DEFS[defID].techLevel or 1
	for k, state in ipairs(self.SPOT_STATE) do
		local BELOW = state > 0 and self.FINISHED[state] and DEFS[spGetUnitDefID(state) or 0] ---@type table?
		if BELOW and (BELOW.techLevel or 1) < level and not self.UPGRADING[k] then
			count = count + 1
		end
	end
	return count
end

--the spot k of Upgrades promised to builderID for the advanced extractor defID; its key and x, z, nil if the engine says no
function BuildingsTM:TakeUpgrade(k, defID, builderID)
	local spot = self.SPOTS[k] ---@type table
	if self.UPGRADING[k] or self:isDeadly(-k) or spTestBuildOrder(defID, spot.x, spot.y, spot.z, FACING) == 0 then
		return
	end
	self.UPGRADING[k] = builderID
	return -k, spot.x, spot.z
end

--an order of builderID failed on the place of key: for every builder it is the last choice (LastChoice), until who failed
--finishes a building of its own or is gone (Forgive), a building of the alliance is finished or dies near it
--(forgiveNear), or one of ours is begun on it (UnitCreated)
function BuildingsTM:Failed(key, builderID)
	local x, z ---@type number, number
	if key <= -GEO_KEY then
		x, z = self:GeoAt(-key - GEO_KEY)
	elseif key < 0 then
		x, z = self:SpotAt(-key)
	else
		x, z = placeAt(self.OPEN:Get(math.floor(key / KEY_STEP)), key % KEY_STEP)
	end
	self.FAILED[key] = { builder = builderID, x = x, z = z }
end

--an order failed there, and it is not its turn as the last choice; or a spot where a building of ours was destroyed
--(isDeadly): never its turn
function BuildingsTM:isFailed(key)
	local choice = self.choice
	return self.FAILED[key] ~= nil and (choice == 0 or choice == 1 and self.TRIED[key] ~= nil) or self:isDeadly(key)
end

function BuildingsTM:HasFailed() --a place where an order failed
	return next(self.FAILED) ~= nil
end

--which places where an order failed are given as the others (BuildersTM:assign): 0 none, 1 the ones not in TRIED, 2 all
function BuildingsTM:LastChoice(choice, TRIED)
	self.choice, self.TRIED = choice, TRIED
end

function BuildingsTM:Forgive(builderID) --the places where an order of the builder failed are as the others again
	for key, PLACE in pairs(self.FAILED) do
		if PLACE.builder == builderID then
			self.FAILED[key], self.forgiven = nil, self.forgiven + 1
		end
	end
end

--a building of the alliance finished or dead: the places where an order failed within a cell of it are as the others again
function BuildingsTM:forgiveNear(unit)
	local CARD = self:HasFailed() and self.ai.alliesam:Unit(unit:ID()) ---@type table?
	if not CARD or not CARD.UNIT.isImmobile or not CARD.x then
		return
	end
	local size = self.ai.gridgm.gridSize ---@type number
	for key, PLACE in pairs(self.FAILED) do
		if (PLACE.x - CARD.x) ^ 2 + (PLACE.z - CARD.z) ^ 2 <= size * size then
			self.FAILED[key], self.forgiven = nil, self.forgiven + 1
		end
	end
end

function BuildingsTM:PlaceFailed(k, geo) --an order failed at the spot k, or at the geo spot k (isFailed)
	return self:isFailed(geo and -GEO_KEY - k or -k)
end

function BuildingsTM:Release(key, builderID) --the place is free again if builderID still has it
	if key < 0 and self.UPGRADING[-key] == builderID then
		self.UPGRADING[-key] = nil
	end
	local STATE, n = self:stateOf(key)
	if STATE and STATE[n] == -builderID then
		STATE[n] = 0
		self:DrawDebug()
	end
end

--the places of the building of the cells of a role (isOwnKind), or the spots of the extractors without role: how many
--have a building or a builder, and how many of them are not built yet
function BuildingsTM:Count(role)
	local total, pending = 0, 0
	if role then
		for _, i in ipairs(self.OPEN.LIST) do
			local CELL = self.OPEN:Get(i)
			if CELL.role == role then
				total, pending = self:countStates(CELL.STATE, #CELL.STATE, total, pending, CELL)
			end
		end
		return total, pending
	end
	return self:countStates(self.SPOT_STATE, #self.SPOT_STATE, total, pending, nil)
end

function BuildingsTM:countStates(STATE, last, total, pending, CELL)
	for n = 1, last do
		local state = STATE[n]
		if state ~= 0 and (not CELL or isOwnKind(CELL, n)) then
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

--x, z in the middle of the corridor of the cell i, on the closest side to x, z that has one (not open to a cell of its
--block)
function BuildingsTM:Corridor(i, x, z)
	local left, top = self.ai.placesgm:CornerOf(i)
	local size = self.ai.gridgm.gridSize ---@type number
	local half = CORRIDOR / 2
	local mask = self.OPEN:Get(i).mask or 0
	local west, east = x - left - CORRIDOR, left + size - CORRIDOR - x
	local north, south = z - top - CORRIDOR, top + size - CORRIDOR - z
	west = isOpen(mask, WEST) and math.huge or west
	east = isOpen(mask, EAST) and math.huge or east
	north = isOpen(mask, NORTH) and math.huge or north
	south = isOpen(mask, SOUTH) and math.huge or south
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

function BuildingsTM:Stats() --of the trap test: floods, places skipped, milliseconds (DebugGM.LINES.buildingsMeasure)
	return self.stats
end

-- the places

function BuildingsTM:stateOf(key) --the STATE that holds the place of key, and its place in it
	if key <= -GEO_KEY then
		return self.GEO_STATE, -key - GEO_KEY
	elseif key < 0 then
		return self.SPOT_STATE, -key
	end
	local i, n = math.floor(key / KEY_STEP), key % KEY_STEP
	local CELL = self.OPEN:GetMarked(i)
	return CELL and CELL.STATE, n
end

--the place n of the cell i, at placeX, placeZ, at the end of LIST, with its distance from x, z
local function addPlace(LIST, count, i, n, placeX, placeZ, x, z)
	count = count + 1
	local PLACE = LIST[count] or {}
	LIST[count] = PLACE
	PLACE.i, PLACE.n, PLACE.x, PLACE.z = i, n, placeX, placeZ
	PLACE.score = -((placeX - x) ^ 2 + (placeZ - z) ^ 2)
	return count
end

--the free places for defID of the first count cells of CELLS that no order failed on (isFailed), with their distance from
--x, z: in LIST from 1, each with i (the cell), n (its place), its x, z and score (minus the distance squared); how many.
--In a cell of defID, the ones that takePlace may give (isOwnKind). In a cell of another building, the places
--of PlacesGM for defID there are extra places: n is minus their place in that list
function BuildingsTM:FreePlaces(CELLS, count, defID, x, z, LIST)
	local free = 0
	for k = 1, count do
		local i = CELLS[k] --[[@as integer]]
		local CELL = self.OPEN:Get(i)
		if CELL.defID == defID then
			for n = 1, #CELL.STATE do
				local isFree = CELL.STATE[n] == 0 and not CELL.DROPPED[n] and isOwnKind(CELL, n)
				if isFree and not self:isFailed(i * KEY_STEP + n) then
					local placeX, placeZ = placeAt(CELL, n)
					free = addPlace(LIST, free, i, n, placeX, placeZ, x, z)
				end
			end
		else
			local PLACES = self.ai.placesgm:Places(EXTRA_ROLE, defID, i) or NO_PLACES
			for m = 1, #PLACES / 2 do
				free = addPlace(LIST, free, i, -m, PLACES[2 * m - 1], PLACES[2 * m], x, z)
			end
		end
	end
	return free
end

--the places kept for the nano turret defID in the cells of the energy, free, with their distance from x, z: in LIST as
--FreePlaces gives them, by cell in the order they were opened; how many. Not in a cell crowded (NanoCrowded, order 58)
function BuildingsTM:NanoPlaces(defID, x, z, LIST)
	local count = 0
	for _, i in ipairs(self.OPEN.LIST) do
		local CELL = self.OPEN:Get(i)
		local eco = ECO[CELL.role] and not self:NanoCrowded(i, defID)
		for n = CELL.base + 1, eco and #CELL.STATE or 0 do
			local placeX, placeZ, placeDefID = placeAt(CELL, n)
			local free = CELL.STATE[n] == 0 and not CELL.DROPPED[n] and not self:isFailed(i * KEY_STEP + n)
			if placeDefID == defID and free then
				count = addPlace(LIST, count, i, n, placeX, placeZ, x, z)
			end
		end
	end
	return count
end

--the first free place of the building of the cell (isOwnKind) that is not dropped, promised to builderID
function BuildingsTM:takePlace(i, CELL, builderID)
	local STATE, DROPPED = CELL.STATE, CELL.DROPPED
	for n = 1, #STATE do
		local free = STATE[n] == 0 and not DROPPED[n] and isOwnKind(CELL, n)
		if free and not self:isFailed(i * KEY_STEP + n) then
			local key, x, z = self:tryPlace(i, CELL, n, builderID)
			if key then
				return key, x, z
			end
		end
	end
end

--the place n of the cell i promised to builderID, if it is allowed: its key and x, z
function BuildingsTM:tryPlace(i, CELL, n, builderID)
	local x, z, defID = placeAt(CELL, n)
	if not self:allowed(i, CELL, n, x, z, defID) then
		return
	end
	return self:promise(i, CELL, n, builderID)
end

function BuildingsTM:promise(i, CELL, n, builderID) --the place n of the cell i to builderID: its key and x, z
	local x, z = placeAt(CELL, n)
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
			if CELL.STATE[n] ~= 0 or self:isFailed(i * KEY_STEP + n) then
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

function BuildingsTM:allowed(i, CELL, n, x, z, defID) --defID may stand on the place n of the cell i (refusal)
	local why = self:refusal(i, CELL, n, x, z, defID, facingAt(CELL, n))
	if why == "trap" then
		self.stats.skipped = self.stats.skipped + 1
	end
	return why == nil
end

--why defID may not stand on the place n of the cell i at x, z, and by what, nil if it may: not where a building of ours was destroyed by an enemy that may still
--hit it (deadly: onDeadly), the engine says yes (engine), no building of another team is there (ally, enemy: see
--EcoAM:TakenBy), it is on no other place taken of the cell (overlap), not before the door of a lab (door:
--AlliesAM:BeforeDoor), nor a lab with something before its own (way: wayClear), and it closes in nobody (trap). CELL nil:
--a cell not opened, where nothing is taken, for a lab whose way out was asked (labOpens)
---@return string? why
---@return string? by the name of what is there, or of the unit closed in
function BuildingsTM:refusal(i, CELL, n, x, z, defID, facing)
	facing = facing or FACING
	if self:onDeadly(x, z, defID, facing) then
		return "deadly"
	elseif spTestBuildOrder(defID, x, spGetGroundHeight(x, z), z, facing) == 0 then
		return "engine"
	end
	local name, whose = self.ai.ecoam:TakenBy(self.teamId, x, z, defID, facing)
	if name then
		return whose, name
	elseif CELL and self:overlaps(CELL, n, x, z, defID) then
		return "overlap"
	elseif self.ai.alliesam:BeforeDoor(x, z, self.ai.placesgm:HalfOf(defID, facing)) then
		return "door"
	elseif CELL and CELL.role == "lab" and n <= CELL.base and not self:wayClear(defID, x, z, facing) then
		return "way"
	end
	local trapped, by = self:traps(i, x, z, defID, facing)
	if trapped then
		return "trap", by
	end
end

--the way out of the lab defID at x, z (PlacesGM:WayOut) has nothing of the alliance on it, there or promised
function BuildingsTM:wayClear(defID, x, z, facing)
	local alliesam, wayX, wayZ, halfX, halfZ = self.ai.alliesam, self.ai.placesgm:WayOut(defID, x, z, facing)
	return not wayX
		or not alliesam:BuildingOn(wayX, wayZ, halfX, halfZ) and not alliesam:PromiseOn(wayX, wayZ, halfX, halfZ)
end

--defID at x, z on the place n is on another place of the cell with a building or a builder. The own places never
--overlap: only an extra place may
function BuildingsTM:overlaps(CELL, n, x, z, defID)
	if n <= CELL.base and #CELL.EXTRAS == 0 then
		return false
	end
	local placesgm = self.ai.placesgm
	local halfX, halfZ = placesgm:HalfOf(defID, facingAt(CELL, n))
	for other, state in ipairs(CELL.STATE) do
		if other ~= n and state ~= 0 then
			local otherX, otherZ, otherDefID = placeAt(CELL, other)
			local otherHalfX, otherHalfZ = placesgm:HalfOf(otherDefID, facingAt(CELL, other))
			local apartX = math.abs(otherX - x) >= halfX + otherHalfX
			local apartZ = math.abs(otherZ - z) >= halfZ + otherHalfZ
			if not apartX and not apartZ then
				return true
			end
		end
	end
	return false
end

-- the cells

--the cell i for the role, with the places of defID all free: at most ROLE_LIMIT of them. A lab faces the middle of the
--map (PlacesGM:FacingOf), on its place labPlace, or the first whose door opens on a way out (labOpens). A cell of the
--energy joins the cells of the same building next to it in one block: the sides
--between them open, and the cells next to it are laid out again. near: the role of the cell next to it that chose it
--(PlacementTM:bestCandidate), for the line
function BuildingsTM:open(i, role, defID, near, labPlace)
	local CELL = self.OPEN:Get(i)
	local placesgm = self.ai.placesgm
	self.OPEN:Mark(i)
	self.ai.signalsam:Claim(i, self.teamId, role)
	CELL.role, CELL.defID = role, defID
	CELL.facing = role == "lab" and placesgm:FacingOf(i) or FACING
	local JOINED = ECO[role] and self:joined(i, role, defID)
	local withNano = ECO[role] == true and not self:nanoCovers(i)
	CELL.mask = JOINED and JOINED.mask or 0
	local PLACES, nanoX, nanoZ = placesgm:Places(role, defID, i, CELL.mask, withNano)
	CELL.PLACES = PLACES --[[@as number[] ]]
	local n = role == "lab" and (labPlace or self:labOpens(i, defID))
	if n and n > 1 then
		CELL.PLACES = { PLACES[2 * n - 1], PLACES[2 * n] }
	end
	CELL.base = math.min(#CELL.PLACES / 2, ROLE_LIMIT[role] or math.huge)
	for n = 1, CELL.base do
		CELL.STATE[n] = 0
	end
	CELL.nanoWanted, CELL.nanoLaid = withNano == true, nanoX ~= nil
	if nanoX then
		self:keepPlace(CELL, nanoX, nanoZ, placesgm:NanoOf(defID))
	end
	for k = 1, JOINED and #JOINED or 0 do
		local j = JOINED[k]
		local OTHER = self.OPEN:Get(j)
		OTHER.mask = OTHER.mask + JOINED.SIDES[k]
		self:relayout(j, OTHER)
	end
	if DebugGM.LINES.cell then
		local text = "[SGO cell] team=%d frame=%d cell=%d role=%s near=%s free=%d"
		Spring.Echo(string.format(text, self.teamId, spGetGameFrame(), i, role, near or "none", self:freeAround(i)))
	end
end

--the cells of our blocks of the role and defID next to the cell i, in a new list with mask (the sides of i open to
--them) and SIDES (the side of each open to i); nil if none
function BuildingsTM:joined(i, role, defID)
	local grid = self.ai.gridgm
	local X, Z = grid:IndexToGrid(i)
	local JOINED ---@type table?
	for _, STEP in ipairs(JOINS) do
		local j = grid:IsCellInGrid(X + STEP[1], Z + STEP[2]) and grid:GridToIndex(X + STEP[1], Z + STEP[2])
		local OTHER = j and self.OPEN:GetMarked(j)
		if OTHER and OTHER.role == role and OTHER.defID == defID then
			JOINED = JOINED or { mask = 0, SIDES = {} }
			JOINED[#JOINED + 1] = j
			JOINED.mask = JOINED.mask + STEP[3]
			JOINED.SIDES[#JOINED] = STEP[4]
		end
	end
	return JOINED
end

--the cell i of the energy, with more open sides: a new layout from PlacesGM, with a nano turret if none of another cell
--reaches it and none of its own is there. Its free places are dropped but the one of its nano turret, that may reach the
--cells next to it; of the new ones, the ones on no place taken and not on its nano turret are added
function BuildingsTM:relayout(i, CELL)
	local placesgm = self.ai.placesgm
	local nanoID = placesgm:NanoOf(CELL.defID)
	local hasNano = false
	for n, state in ipairs(CELL.STATE) do
		local _, _, defID = placeAt(CELL, n)
		local isNano = self.NANOS[defID] ~= nil and not CELL.DROPPED[n]
		hasNano = hasNano or isNano
		if state == 0 and not isNano then
			CELL.DROPPED[n] = true
		end
	end
	local withNano = not hasNano and not self:nanoCovers(i)
	local PLACES, nanoX, nanoZ = placesgm:Places(CELL.role, CELL.defID, i, CELL.mask, withNano)
	for n = 1, #PLACES / 2 do
		self:keepPlace(CELL, PLACES[2 * n - 1], PLACES[2 * n], CELL.defID)
	end
	CELL.nanoWanted = withNano or CELL.nanoWanted
	if nanoX then
		CELL.nanoLaid = true
		self:keepPlace(CELL, nanoX, nanoZ, nanoID)
	end
end

--a place of defID at x, z in the cell, free: the one there if it was dropped, else a new extra place if it is on no
--place taken (or anyway, with force); its place in the cell, nil if none
function BuildingsTM:keepPlace(CELL, x, z, defID, force)
	local STATE = CELL.STATE
	for n = 1, #STATE do
		local placeX, placeZ, placeDefID = placeAt(CELL, n)
		if placeX == x and placeZ == z and placeDefID == defID then
			if STATE[n] ~= 0 then
				return
			end
			CELL.DROPPED[n] = nil
			return n
		end
	end
	if #STATE + 1 >= KEY_STEP or not force and self:overlapsTaken(CELL, x, z, defID) then
		return
	end
	local EXTRAS = CELL.EXTRAS
	EXTRAS[#EXTRAS + 1], EXTRAS[#EXTRAS + 2], EXTRAS[#EXTRAS + 3] = x, z, defID
	STATE[#STATE + 1] = 0
	return #STATE
end

--defID at x, z is on a place of the cell with a building or a builder, or on the place of a nano turret not dropped
function BuildingsTM:overlapsTaken(CELL, x, z, defID)
	local placesgm = self.ai.placesgm
	local halfX, halfZ = placesgm:HalfOf(defID)
	for n, state in ipairs(CELL.STATE) do
		local _, _, placeDefID = placeAt(CELL, n)
		if state ~= 0 or self.NANOS[placeDefID] and not CELL.DROPPED[n] then
			local otherX, otherZ, otherDefID = placeAt(CELL, n)
			local otherHalfX, otherHalfZ = placesgm:HalfOf(otherDefID, facingAt(CELL, n))
			if math.abs(otherX - x) < halfX + otherHalfX and math.abs(otherZ - z) < halfZ + otherHalfZ then
				return true
			end
		end
	end
	return false
end

--a nano turret of ours, built, under way or with a place kept for it, of a cell other than i reaches i (NANO_COVER).
--Its distance from the middle of i over its build distance: under 1, it reaches; the least of them, huge if none
function BuildingsTM:nanoCovers(i)
	local least = self:NanoReach(i)
	return least <= 1, least
end

function BuildingsTM:NanoReach(i)
	local grid = self.ai.gridgm
	local POS = grid.CELLS[i].POS ---@type table
	local margin = NANO_COVER * grid.gridSize
	local least = math.huge
	for _, j in ipairs(self.OPEN.LIST) do
		local CELL = self.OPEN:Get(j)
		for n = 1, j ~= i and #CELL.STATE or 0 do
			local x, z, defID = placeAt(CELL, n)
			--a free place counts only where it is kept for a nano turret: in a cell of the role nano or of the energy
			local kept = CELL.STATE[n] ~= 0 or CELL.role == "nano" or ECO[CELL.role]
			local reach = kept and not CELL.DROPPED[n] and self.NANOS[defID]
			if reach and reach > margin then
				least = math.min(least, Toolbox.Distance(x, z, POS.x, POS.z) / (reach - margin))
			end
		end
	end
	return least
end

--the cells that may open for the role in CANDIDATES: within reach cells of x, z if given (order 58); for a role of
--NEAR_REACH around x, z; with around, the cells around
--x, z (START_REACH); else the cells next to the base (a side in common with a cell of ours not AWAY), or around the start
--without them; how many
function BuildingsTM:candidates(role, x, z, around, reach)
	local grid = self.ai.gridgm ---@type table
	local near = (reach or NEAR_REACH[role] or around) and x and grid:RawPosToIndex(x, z)
	local count = 0
	if near then
		count = self:addArea(near, reach or NEAR_REACH[role] or START_REACH, count)
	elseif not around then
		for _, i in ipairs(self.OPEN.LIST) do
			for _, j in ipairs(AWAY[self.OPEN:Get(i).role] and NONE or grid.NEIGHBOURS4[i]) do
				count = self:addCandidate(j, count)
			end
		end
		local start = count == 0 and self.ai.ecoam:StartOf(self.teamId) ---@type integer?
		if start then
			count = self:addArea(start, START_REACH, count)
		end
	end
	for k = 1, count do
		self.SEEN[self.CANDIDATES[k]] = nil
	end
	Toolbox.ClearTail(self.CANDIDATES, count)
	return count
end

---@return integer
function BuildingsTM:addCandidate(i, count) --once, and not opened
	if self.SEEN[i] or self.OPEN:IsMarked(i) then
		return count
	end
	self.SEEN[i] = true
	self.CANDIDATES[count + 1] = i
	return count + 1
end

function BuildingsTM:addArea(i, reach, count)
	local grid = self.ai.gridgm
	local CELL = grid.CELLS[i]
	for n = 1, grid:AreaCells(CELL.X, CELL.Z, reach, self.AREA_CELLS) do
		count = self:addCandidate(self.AREA_CELLS[n], count)
	end
	return count
end

--the role of a cell of ours next to the cell i that the role prefers (PREFER), and its place in the preferences; nil if
--none
function BuildingsTM:NearRole(i, role)
	local grid = self.ai.gridgm
	for k, wanted in ipairs(PREFER[role] or NONE) do
		for _, j in ipairs(grid.NEIGHBOURS4[i]) do
			local OTHER = self.OPEN:GetMarked(j)
			local other = OTHER and OTHER.role
			if other and not AWAY[other] and self:matches(j, other, wanted) then
				return other, k
			end
		end
	end
end

function BuildingsTM:matches(j, other, wanted)
	if wanted == "base" or wanted == other then
		return true
	elseif wanted == "eco" then
		return ECO[other] == true
	end
	return wanted == "first" and self:firstCell(ECO) == j
end

function BuildingsTM:firstCell(ROLES) --the first cell opened of one of ROLES, or of the base without them; nil if none
	for _, i in ipairs(self.OPEN.LIST) do
		local role = self.OPEN:Get(i).role
		if ROLES and ROLES[role] or not ROLES and not AWAY[role] then
			return i
		end
	end
end

---@return boolean
function BuildingsTM:isFreeCell(i) --not opened, not of another team
	return self.OPEN:IsMarked(i) ~= true and (self.ai.signalsam:Owner(i) or self.teamId) == self.teamId
end

function BuildingsTM:MayHold(i, role) --the cell i is opened for the role, or may be: free
	local CELL = self.OPEN:GetMarked(i)
	if CELL then
		return CELL.role == role
	end
	return self:isFreeCell(i)
end

---@return integer
function BuildingsTM:freeAround(i) --the free cells next to the cell i
	local count = 0
	for _, j in ipairs(self.ai.gridgm.NEIGHBOURS4[i]) do
		count = count + (self:isFreeCell(j) and 1 or 0)
	end
	return count
end

function BuildingsTM:lastOfLab(i) --the cell i is one of the last LAB_FREE free cells next to a lab of ours
	for _, j in ipairs(self.ai.gridgm.NEIGHBOURS4[i]) do
		local OTHER = self.OPEN:GetMarked(j)
		if OTHER and OTHER.role == "lab" and self:freeAround(j) <= LAB_FREE then
			return true
		end
	end
	return false
end

--not opened, not of another team, without threat for UNIT (an outpost, out of the base: its middle safe for it, the
--builder unitID, ControlAM:SafeAt, asked last, but not with weighed: who asks looked at it, for a push), on the network of the start for it, with a place; not before
--the door of a lab of ours nor one of the last free cells next to it (LAB_FREE), and for a lab with the cell before its
--door in the map and free, and LAB_FREE free cells next to it: the way out of the units it makes; order 61, with a
--place whose door opens on a way out (labOpens)
function BuildingsTM:canOpen(i, role, defID, UNIT, weighed, unitID)
	if not self:isFreeCell(i) or self:beforeLab(i) or self:lastOfLab(i) then
		return false
	elseif role == "lab" then
		local front = self.ai.placesgm:Front(i) ---@type integer?
		local exit = front ~= nil and self:isFreeCell(front)
		if not exit or self:freeAround(i) < LAB_FREE then
			return false
		end
	end
	if self.ai.controlam:IsHostile("G", i) or role ~= "outpost" and self.ai.enemyam:ThreatFor(UNIT, i) > 0 then
		self.threatened = self.threatened + 1
		return false
	end
	local start = self.ai.ecoam:StartOf(self.teamId)
	local network = start and self.ai.mapgm:NetworkAt(UNIT.mtype, start) or 0
	if network > 0 and self.ai.mapgm:NetworkAt(UNIT.mtype, i) ~= network then
		return false
	end
	local PLACES = self.ai.placesgm:Places(role, defID, i)
	if PLACES == nil or #PLACES == 0 then
		return false
	elseif role == "outpost" then
		local POS = self.ai.gridgm.CELLS[i].POS
		return weighed or (self.ai.controlam:SafeAt(UNIT, POS.x, POS.z, unitID))
	end
	return role ~= "lab" or self:labOpens(i, defID) ~= nil
end

--order 61 (pandaro): the places of a lab defID in the cell i (PlacesGM:Places) whose door opens on a way out: from the
--point just out of the door (one square of PlacesGM past the footprint, on the side of the door) the builder of the lab
--reaches the base of an enemy that it reaches from our start, or the middle of the map if it reaches none
--(exitPoint; LotsGM:ExitMtype, order 145; MapGM:Reachable); planes always, and a mobility with no component
--at the middle of the map either (a shipyard, the middle on land); and no metal nor geo spot is before the door
--(PlacesGM:SpotInWay, order 145). By place, true if it opens: made once a cell and a lab, a line labexit in the black box
--for every place that does not (cell, place, lab, the mobility, x and z out of its door, why: spot or exit)
function BuildingsTM:labExits(i, defID)
	local placesgm, mapgm = self.ai.placesgm, self.ai.mapgm
	local PLACES = placesgm:Places("lab", defID, i)
	if not PLACES then
		return NO_PLACES
	end
	local BY_LAB = self.LAB_EXITS[PLACES] or {}
	self.LAB_EXITS[PLACES] = BY_LAB
	if BY_LAB[defID] then
		return BY_LAB[defID]
	end
	local OPENS, mtype = {}, self.ai.lotsgm:ExitMtype(defID) ---@type boolean[], string?
	BY_LAB[defID] = OPENS
	local facing = placesgm:FacingOf(i)
	local halfX, halfZ = placesgm:HalfOf(defID, facing)
	local doorX, doorZ = PlacesGM.DOOR_X[facing], PlacesGM.DOOR_Z[facing]
	local outX, outZ = self:exitPoint(mtype)
	local looked = mtype and mtype ~= "air" and mapgm:ComponentAt(mtype, outX, outZ) > 0
	for n = 1, #PLACES / 2 do
		local x = PLACES[2 * n - 1] + doorX * (halfX + SQUARE)
		local z = PLACES[2 * n] + doorZ * (halfZ + SQUARE)
		local spot = placesgm:SpotInWay(i, defID, PLACES[2 * n - 1], PLACES[2 * n])
		OPENS[n] = not spot and (not looked or mapgm:Reachable(mtype, x, z, outX, outZ))
		if not OPENS[n] and DebugGM.BLACKBOX then
			local name = self.ai.armygm.DEFS[defID].name
			local text = "cell=%d place=%d lab=%s mtype=%s x=%d z=%d why=%s"
			text = string.format(text, i, n, name, mtype or "none", x, z, spot and "spot" or "exit")
			DebugGM.BB(spGetGameFrame(), self.teamId, "labexit", text)
		end
	end
	if looked and DebugGM.BLACKBOX then
		self:labWays(i, defID, mtype, PLACES, OPENS)
	end
	return OPENS
end

--x, z where the door of a lab has to lead: the base of an enemy, the lowest team, that mtype reaches from our start; else
--the middle of the map, that may be closed on its own (Hide and Seek, Center Command: every lab of bots was refused)
function BuildingsTM:exitPoint(mtype)
	local mapgm, enemyam, grid = self.ai.mapgm, self.ai.enemyam, self.ai.gridgm
	local startX, startZ = self.ai.alliesam:Start(self.teamId)
	local first, outX, outZ = math.huge, grid.elmoMapSizeX / 2, grid.elmoMapSizeZ / 2
	for team in pairs(mtype and startX and startZ and enemyam.ENEMY_TEAMS or {}) do
		local x, z = enemyam:Base(team)
		if x and z and team < first and mapgm:Reachable(mtype, startX, startZ, x, z) then
			first, outX, outZ = team, x, z
		end
	end
	return outX, outZ
end

--order 149 bis (pandaro), the black box only: a lab with no place that opens in the cell i, though the middle of the map may be
--closed on its own: "labways cell=483 lab=leglab mtype=bot places=4 spots=0.60 middle=0.00": the places, the part of the metal
--spots of the map that its builder reaches from the best door, and the part it reaches from the middle
function BuildingsTM:labWays(i, defID, mtype, PLACES, OPENS)
	for n = 1, #PLACES / 2 do
		if OPENS[n] then
			return
		end
	end
	local mapgm, grid, placesgm, most = self.ai.mapgm, self.ai.gridgm, self.ai.placesgm, 0
	local facing = placesgm:FacingOf(i)
	local halfX, halfZ = placesgm:HalfOf(defID, facing)
	local doorX = PlacesGM.DOOR_X[facing] * (halfX + SQUARE)
	local doorZ = PlacesGM.DOOR_Z[facing] * (halfZ + SQUARE)
	for n = 1, #PLACES / 2 do
		local _, spots = mapgm:NetworkShare(mtype, PLACES[2 * n - 1] + doorX, PLACES[2 * n] + doorZ)
		most = math.max(most, spots)
	end
	local _, middle = mapgm:NetworkShare(mtype, grid.elmoMapSizeX / 2, grid.elmoMapSizeZ / 2)
	local text = "cell=%d lab=%s mtype=%s places=%d spots=%.2f middle=%.2f"
	text = string.format(text, i, self.ai.armygm.DEFS[defID].name, mtype, #PLACES / 2, most, middle)
	DebugGM.BB(spGetGameFrame(), self.teamId, "labways", text)
end

--the first place of the lab defID in the cell i, after the place after if given, that opens on a way out (labExits) with
--nothing of ours on it now (wayClear); nil if none
function BuildingsTM:labOpens(i, defID, after)
	local PLACES, facing = self.ai.placesgm:Places("lab", defID, i), self.ai.placesgm:FacingOf(i)
	for n, opens in ipairs(self:labExits(i, defID)) do
		if opens and n > (after or 0) and self:wayClear(defID, PLACES[2 * n - 1], PLACES[2 * n], facing) then
			return n
		end
	end
end

function BuildingsTM:beforeLab(i) --the cell i is before the door of a lab of ours
	for _, j in ipairs(self.OPEN.LIST) do
		if self.OPEN:Get(j).role == "lab" and self.ai.placesgm:Front(j) == i then
			return true
		end
	end
	return false
end

--x, z between the start and the extractors of ours near it, the commander's: the energy goes close to all of them
function BuildingsTM:basePoint()
	local startX, startZ = self.ai.alliesam:Start(self.teamId)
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

--true if defID at x, z in the cell i, with its facing, would close in a unit of ours that is in the block: tried only
--when one is there. And the name of the first one closed in
---@return boolean trapped
---@return string? by
function BuildingsTM:traps(i, x, z, defID, facing)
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
	local start = DebugGM.LINES.buildingsMeasure and Spring.GetTimerMicros() or nil
	local unitSize = math.ceil(largest * 8 / SQUARE)
	self:blockSquares(i, left, top)
	local halfX, halfZ = self.ai.placesgm:HalfOf(defID, facing)
	self:fill(
		self.BLOCKED,
		self:squareOf(x - halfX, left),
		self:squareOf(z - halfZ, top),
		2 * halfX / SQUARE,
		2 * halfZ / SQUARE
	)
	self:flood(unitSize)
	local trapped, by = false, nil ---@type boolean, string?
	for _, unitID in ipairs(units) do
		local UNIT = DEFS[spGetUnitDefID(unitID)]
		if UNIT and not UNIT.isImmobile and not trapped then
			local unitX, _, unitZ = spGetUnitPosition(unitID)
			trapped = not self:canLeave(unitX, unitZ, unitSize, left, top)
			by = trapped and UNIT.name or nil
		end
	end
	self.stats.floods = self.stats.floods + 1
	if start then
		self.stats.ms = self.stats.ms + Spring.DiffTimers(Spring.GetTimerMicros(), start, true, true)
	end
	return trapped, by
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
			local halfX, halfZ = self.ai.placesgm:HalfOf(defID, facingAt(CELL, n))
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
	self.fillStamp = self.fillStamp + 1
	local stamp, count = self.fillStamp, 0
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
	local stamp = self.fillStamp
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
	local key = UNIT.category == "mex" and self:spotKeyAt(x, z)
		or UNIT.category == "geo" and self:geoKeyAt(x, z)
		or self:placeKeyAt(x, z, unitDefId)
	if key then
		local STATE, n = self:stateOf(key)
		if key < 0 then
			local spot = -key --[[@as integer]]
			self.UPGRADING[spot] = nil
		end
		STATE[n] = unitID
		self.BY_UNIT[unitID] = key
		self.FAILED[key] = nil
		self:DrawDebug()
	end
end

function BuildingsTM:UnitBuilt(unit)
	local unitID = unit:ID()
	self.ai.tactictm:LineEvent(unit)
	self:forgiveNear(unit)
	if self.BY_UNIT[unitID] then
		self.FINISHED[unitID] = true
		self.HITTER[unitID], self.HITTER_UNIT[unitID] = nil, nil
	end
end

function BuildingsTM:UnitDead(unit)
	local unitID = unit:ID()
	self.ai.tactictm:LineEvent(unit)
	self:forgiveNear(unit)
	local key = self.BY_UNIT[unitID]
	if not key then
		return
	end
	if not self.FINISHED[unitID] then
		self:diedUnderWay(unitID, key)
	end
	self.BY_UNIT[unitID], self.FINISHED[unitID] = nil, nil
	local STATE, n = self:stateOf(key)
	if STATE and STATE[n] == unitID then
		STATE[n] = self:otherOn(key)
		local promised = STATE == self.SPOT_STATE and self.UPGRADING[n] ---@type integer?
		if STATE[n] == 0 and promised then --the builder of the advanced extractor is on its way: the spot stays its own
			STATE[n], self.UPGRADING[n] = -promised, nil
		end
	end
	self:DrawDebug()
end

--the lowest ID of the buildings of ours still on the place of key, 0 if none: the extractor below an advanced one that
--died before it was finished
function BuildingsTM:otherOn(key)
	local found = 0
	for unitID, other in pairs(self.BY_UNIT) do
		if other == key and (found == 0 or unitID < found) then
			found = unitID
		end
	end
	return found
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

function BuildingsTM:geoKeyAt(x, z) --of the geo spot within twice SPOT_REACH of x, z, the closest; nil if none
	local best, least = nil, 4 * SPOT_REACH * SPOT_REACH ---@type integer?, number
	for g, spot in ipairs(self.GEOS) do
		local distance = (spot.x - x) ^ 2 + (spot.z - z) ^ 2
		if distance <= least then
			best, least = g, distance
		end
	end
	return best and -GEO_KEY - best
end

function BuildingsTM:placeKeyAt(x, z, unitDefId) --of the place at x, z of a cell of ours for unitDefId; nil if none
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local CELL = i and self.OPEN:GetMarked(i)
	if not CELL then
		return
	end
	local found ---@type number?
	for n = 1, #CELL.STATE do
		local placeX, placeZ, defID = placeAt(CELL, n)
		if defID == unitDefId and math.abs(placeX - x) < 1 and math.abs(placeZ - z) < 1 then
			if not CELL.DROPPED[n] then
				return i * KEY_STEP + n
			end
			found = found or i * KEY_STEP + n
		end
	end
	return found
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
	if not DebugGM.Clear(self) then
		return
	end
	local grid = self.ai.gridgm ---@type table
	for _, i in ipairs(self.OPEN.LIST) do
		local CELL = self.OPEN:Get(i)
		grid:DrawCell(self.map, i, COLOURS[ROLE_COLOURS[CELL.role]], CELL.role .. " team " .. self.teamId, CHANNEL)
		for n, state in ipairs(CELL.STATE) do
			self:drawPlace(CELL, n, state)
		end
	end
	for k, state in ipairs(self.SPOT_STATE) do
		if state < 0 then
			self.map:DrawPoint(self.SPOTS[k], COLOURS.yellow, "mex for " .. -state, CHANNEL)
		end
	end
end

function BuildingsTM:drawPlace(CELL, n, state) --white free, yellow promised, green taken; nothing if dropped
	if CELL.DROPPED[n] then
		return
	end
	local x, z, defID = placeAt(CELL, n)
	local halfX, halfZ = self.ai.placesgm:HalfOf(defID, facingAt(CELL, n))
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

shard_include("buildings_deadly")
