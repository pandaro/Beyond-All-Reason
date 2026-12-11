shard_include("utility")

--the exact place of a building in the cells of BuildingsTM: which cell opens for a role, which place of a cell. BuildingsTM
--tells what may open and what is free, and keeps the state of the places (it opens a cell, promises a place, marks one
--failed); PlacementTM chooses. A place is a key, cell * KEY_STEP + its place in the cell (BuildingsTM)

local NEAR_REACH = BuildingsTM.NEAR_REACH ---@type table<string, integer>
local ECO = BuildingsTM.ECO ---@type table<string, boolean>
local KEY_STEP = BuildingsTM.KEY_STEP ---@type integer
--the letters of the nuclei of EcoAM (eco_lists.lua) where a cell of the role opens first, by kind of nucleus, in order:
--the lab in the L of the T1 (its INDEX), the fusions in the E of the T2
local NUCLEUS_LETTERS = {
	fusion = { { "T2", "E" } },
}

function PlacementTM:initPlaces() --tables used again by every call
	self.NEAR_CELLS = {} ---@type integer[] the cells where PlaceNear looks
	self.FREE_PLACES = {} ---@type table[] the free places of BuildingsTM:FreePlaces and NanoPlaces: i, n, score
end

local function lowerKey(a, b) --of two places as close, the lower key
	return a.i * KEY_STEP + a.n < b.i * KEY_STEP + b.n
end

--a place for defID in the cells of the letter in the nucleus of EcoAM, for the role, promised to builderID of type
--UNIT: its key and x, z. The first free place of a cell opened for it, or of a cell that may open; nil if none
function PlacementTM:PlaceInNucleus(NUCLEUS, letter, role, defID, builderID, UNIT)
	local buildingstm = self.ai.buildingstm
	for n, i in ipairs(NUCLEUS.CELLS) do
		if NUCLEUS.LETTERS[n] == letter then
			local CELL = buildingstm.OPEN:GetMarked(i)
			local opens = not CELL and buildingstm:canOpen(i, role, defID, UNIT)
			if opens then
				buildingstm:open(i, role, defID)
				CELL = buildingstm.OPEN:Get(i)
			end
			if CELL and CELL.role == role and CELL.defID == defID then
				local key, x, z = buildingstm:takePlace(i, CELL, builderID)
				if key then
					return key, x, z
				end
			end
		end
	end
end

--a place for defID in a cell of the role for the builder builderID, of type UNIT, promised to it; its key and x, z. The
--first free place of the first cell of the role opened that has one, or of a new cell; nil if none
function PlacementTM:Place(role, defID, builderID, UNIT)
	local buildingstm = self.ai.buildingstm
	local OPEN = buildingstm.OPEN
	for _, i in ipairs(OPEN.LIST) do
		local CELL = OPEN:Get(i)
		if CELL.role == role and CELL.defID == defID then
			local key, x, z = buildingstm:takePlace(i, CELL, builderID)
			if key then
				return key, x, z
			end
		end
	end
	local i = self:openCell(role, defID, UNIT)
	if i then
		return buildingstm:takePlace(i, OPEN:Get(i), builderID)
	end
end

--x, z of the first place of the cell where a lab of defID would open now for the builder of type UNIT, nil if none:
--nothing is taken
function PlacementTM:LabSite(defID, UNIT)
	local i = self:labNucleus("lab", defID, UNIT) or self:bestCandidate("lab", defID, UNIT)
	local PLACES = i and self.ai.placesgm:Places("lab", defID, i)
	if PLACES and #PLACES >= 2 then
		return PLACES[1], PLACES[2]
	end
end

--the same, on the free place closest to x, z: of the cells of the role opened (of any building: defID may take an extra
--place there), or else of the cell, among the ones that may open, that has the closest one. For a role of NEAR_REACH,
--only the cells near x, z
function PlacementTM:PlaceNear(role, defID, builderID, UNIT, x, z)
	local OPEN, CELLS, count = self.ai.buildingstm.OPEN, self.NEAR_CELLS, 0
	local reach = NEAR_REACH[role]
	local grid = self.ai.gridgm
	local here = grid:RawPosToIndex(x, z)
	if not here then --out of the grid, or on its edge: no cell to be near
		return nil
	end
	local X, Z = grid:IndexToGrid(here)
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
function PlacementTM:PlaceInLab(defID, builderID, x, z, most)
	local buildingstm = self.ai.buildingstm
	local OPEN, CELLS = buildingstm.OPEN, self.NEAR_CELLS
	for _, i in ipairs(OPEN.LIST) do
		local CELL = OPEN:Get(i)
		if CELL.role == "lab" and buildingstm:countIn(CELL, defID) < most then
			CELLS[1] = i
			local key, placeX, placeZ = self:takeNearest(CELLS, 1, defID, builderID, x, z)
			if key then
				return key, placeX, placeZ
			end
		end
	end
end

--a place kept for the nano turret defID in a cell of the energy, free, the closest to x, z, promised to builderID: its
--key and x, z; nil if none. Of two as close, the first that BuildingsTM gives
function PlacementTM:PlaceNano(defID, builderID, x, z)
	local buildingstm, PLACES = self.ai.buildingstm, self.FREE_PLACES
	local best ---@type table?
	for k = 1, buildingstm:NanoPlaces(defID, x, z, PLACES) do
		local PLACE = PLACES[k] --[[@as table]]
		if not best or PLACE.score > best.score then
			best = PLACE
		end
	end
	if best then
		local key, placeX, placeZ = buildingstm:tryPlace(best.i, buildingstm.OPEN:Get(best.i), best.n, builderID)
		if not key then
			buildingstm:Failed(best.i * KEY_STEP + best.n)
		end
		return key, placeX, placeZ
	end
end

--of the free places for defID of the first count cells of CELLS (BuildingsTM:FreePlaces), the closest to x, z that is
--allowed, promised to builderID; of two as close, the lower key
function PlacementTM:takeNearest(CELLS, count, defID, builderID, x, z)
	local buildingstm, PLACES = self.ai.buildingstm, self.FREE_PLACES
	local free = buildingstm:FreePlaces(CELLS, count, defID, x, z, PLACES)
	Utility.Sort(PLACES, free, lowerKey)
	for k = 1, free do
		local i, n = PLACES[k].i, PLACES[k].n
		local key, placeX, placeZ ---@type integer?, number?, number?
		if n > 0 then
			key, placeX, placeZ = buildingstm:tryPlace(i, buildingstm.OPEN:Get(i), n, builderID)
		else
			key, placeX, placeZ = buildingstm:tryExtra(i, buildingstm.OPEN:Get(i), defID, -n, builderID)
		end
		if key then
			return key, placeX, placeZ
		end
	end
end

function PlacementTM:openCell(role, defID, UNIT) --the best cell for the role with a place for defID, opened; nil if none
	local best = self:labNucleus(role, defID, UNIT)
		or self:nucleusCell(role, defID, UNIT)
		or self:bestCandidate(role, defID, UNIT)
	if best then
		self.ai.buildingstm:open(best, role, defID)
	end
	return best
end

--of the cells that may open for the role, the one with the place for defID closest to x, z, opened; nil if none
function PlacementTM:openNear(role, defID, UNIT, x, z)
	local buildingstm = self.ai.buildingstm
	local best, least = nil, math.huge ---@type integer?, number
	for k = 1, buildingstm:candidates(role, x, z) do
		local i = buildingstm.CANDIDATES[k] --[[@as integer]]
		if buildingstm:canOpen(i, role, defID, UNIT) then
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
		buildingstm:open(best, role, defID)
	end
	return best
end

--the cell of the lab of the T1 nucleus of EcoAM, if the lab fits there
function PlacementTM:labNucleus(role, defID, UNIT)
	local buildingstm = self.ai.buildingstm
	if role ~= "lab" or buildingstm:isAdvanced(defID) then
		return
	end
	for _, NUCLEUS in ipairs(self.ai.ecoam:Nuclei(self.teamId)) do
		if NUCLEUS.kind == "T1" and buildingstm:canOpen(NUCLEUS.INDEX, role, defID, UNIT) then
			return NUCLEUS.INDEX
		end
	end
end

--the first cell of the letters of NUCLEUS_LETTERS for the role in our nuclei of EcoAM that may open; nil if none
function PlacementTM:nucleusCell(role, defID, UNIT)
	local buildingstm = self.ai.buildingstm
	local NUCLEI = self.ai.ecoam:Nuclei(self.teamId)
	for _, PAIR in ipairs(NUCLEUS_LETTERS[role] or {}) do
		for _, NUCLEUS in ipairs(NUCLEI) do
			for n, i in ipairs(NUCLEUS.kind == PAIR[1] and NUCLEUS.CELLS or {}) do
				if NUCLEUS.LETTERS[n] == PAIR[2] and buildingstm:canOpen(i, role, defID, UNIT) then
					return i
				end
			end
		end
	end
end

--the closest to the base of the cells around the start (and the lab) that may open; of two as close, the higher LabScore.
--For the energy, one next to a block of the same building first: the blocks grow
function PlacementTM:bestCandidate(role, defID, UNIT)
	local buildingstm = self.ai.buildingstm
	local count = buildingstm:candidates(role)
	local baseX, baseZ = buildingstm:basePoint()
	if not baseX or not baseZ then
		return
	end
	local CELLS = self.ai.gridgm.CELLS ---@type table<integer, table>
	local ecoam = self.ai.ecoam ---@type table
	local best, least, bestScore, bestJoins = nil, math.huge, 0, false ---@type integer?, number, number, boolean
	for k = 1, count do
		local i = buildingstm.CANDIDATES[k] --[[@as integer]]
		if buildingstm:canOpen(i, role, defID, UNIT) then
			local POS = CELLS[i].POS ---@type table
			local distance = (POS.x - baseX) ^ 2 + (POS.z - baseZ) ^ 2
			local score = (role == "lab" and ecoam:LabScore(i, self.teamId) or 0) --[[@as number]]
			local joins = ECO[role] == true and buildingstm:joined(i, role, defID) ~= nil
			local closer = distance < least or distance == least and score > bestScore
			if joins and not bestJoins or joins == bestJoins and closer then
				best, least, bestScore, bestJoins = i, distance, score, joins
			end
		end
	end
	return best
end
