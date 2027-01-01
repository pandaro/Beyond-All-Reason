shard_include("utility")

--the exact place of a building in the cells of BuildingsTM: which cell opens for a role, which place of a cell. BuildingsTM
--tells what may open and what is free, and keeps the state of the places (it opens a cell, promises a place, marks one
--failed); PlacementTM chooses. A place is a key, cell * KEY_STEP + its place in the cell (BuildingsTM)

local spGetUnitPosition = Spring.GetUnitPosition

local NEAR_REACH = BuildingsTM.NEAR_REACH ---@type table<string, integer>
local KEY_STEP = BuildingsTM.KEY_STEP ---@type integer

function PlacementTM:initPlaces() --tables used again by every call
	self.NEAR_CELLS = {} ---@type integer[] the cells where PlaceNear looks
	self.FREE_PLACES = {} ---@type table[] the free places of BuildingsTM:FreePlaces and NanoPlaces: i, n, x, z, score
	self.ECO_CELLS = {} ---@type integer[] the cells that may open for EcoPlace
	self.LAB_REFUSED = {} ---@type table<integer, boolean?> cell -> refused now for the lab of freeLab
	self.LAB_NANOS = {} ---@type table[] the nano turrets of labNanos: id, x, z, reach, score
end

local function lowerKey(a, b) --of two places as close, the lower key
	return a.i * KEY_STEP + a.n < b.i * KEY_STEP + b.n
end

local function lowerId(a, b)
	return a.id < b.id
end

--the first free place of the first cell opened for the role and defID that has one, promised to builderID; its key and
--x, z, nil if none
function PlacementTM:openPlace(role, defID, builderID)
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
end

--a place for defID in a cell of the role for the builder builderID, of type UNIT, promised to it; its key and x, z. The
--one of openPlace, or of a new cell; nil if none
function PlacementTM:Place(role, defID, builderID, UNIT)
	local key, x, z = self:openPlace(role, defID, builderID)
	if key then
		return key, x, z
	end
	local buildingstm = self.ai.buildingstm
	local i = self:openCell(role, defID, UNIT)
	if i then
		return buildingstm:takePlace(i, buildingstm.OPEN:Get(i), builderID)
	end
end

--order 73 (pandaro: the economy near the nano turrets): a place for defID (of an economy building: energy, converters,
--storage, fusion) in a cell of the role, promised to builderID, the free one closest to a nano turret of ours finished
--(the ones within its build distance first), of the cells of the role opened (with same: of the building defID) and of
--the cells that may open for it (BuildingsTM:candidates), the cell opened if it is that one, one at most. A cell that gives
--none (full: FreePlaces gives the taken places of a cell of another building too) is left for the next one. Its key, x, z;
--nil without a nano turret finished, or none, or none could be taken: the caller goes on as before
function PlacementTM:EcoPlace(role, defID, builderID, UNIT, same)
	local buildingstm = self.ai.buildingstm
	local OPEN, CELLS, VIRGIN = buildingstm.OPEN, self.NEAR_CELLS, self.ECO_CELLS
	if buildingstm:firstCell() == nil then
		return nil
	end
	local count, virgin = 0, 0
	for _, i in ipairs(OPEN.LIST) do
		local CELL = OPEN:Get(i)
		if CELL.role == role and (not same or CELL.defID == defID) then
			count = count + 1
			CELLS[count] = i
		end
	end
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	local found = baseX and buildingstm:candidates(role) or 0
	if baseX and found == 0 then
		found = buildingstm:candidates(role, baseX, baseZ, true)
	end
	for k = 1, found do
		local i = buildingstm.CANDIDATES[k] --[[@as integer]]
		if buildingstm:canOpen(i, role, defID, UNIT) then
			virgin = virgin + 1
			VIRGIN[virgin] = i
		end
	end
	local best, nanoX, nanoZ, isOpen = self:ecoCell(count, virgin, defID)
	while best do
		if not isOpen then
			buildingstm:open(best, role, defID, (buildingstm:NearRole(best, role)))
			count, virgin = count + 1, 0
			CELLS[count] = best
		end
		local n = 1
		while CELLS[n] ~= best do
			n = n + 1
		end
		CELLS[n], CELLS[1] = CELLS[1], best
		local key, x, z = self:takeNearest(CELLS, 1, defID, builderID, nanoX, nanoZ)
		if key then
			return key, x, z
		end
		CELLS[1] = CELLS[count]
		count = count - 1
		best, nanoX, nanoZ, isOpen = self:ecoCell(count, virgin, defID)
	end
end

--of the first count cells opened of NEAR_CELLS (by their places of FreePlaces) and the first virgin ones that may open of
--ECO_CELLS (by their middle), the one closest to a nano turret finished, the ones within its build distance first; x, z of
--that nano turret, and true if the cell is opened; nil if none
function PlacementTM:ecoCell(count, virgin, defID)
	local buildingstm, grid = self.ai.buildingstm, self.ai.gridgm
	local CELLS, PLACES, VIRGIN = self.NEAR_CELLS, self.FREE_PLACES, self.ECO_CELLS
	local best, bestX, bestZ, bestIn, bestScore = nil, nil, nil, false, math.huge ---@type integer?, number?, number?, boolean, number
	local isOpen = false
	for _, NANO in ipairs(self.ai.alliesam:List(self.teamId, "nano")) do
		local x, z = NANO.x, NANO.z
		if NANO.finished and x and z then
			local reach = NANO.UNIT.buildDistance or 0
			local free = count > 0 and buildingstm:FreePlaces(CELLS, count, defID, x, z, PLACES) or 0
			for k = 1, free do
				local distance = -PLACES[k].score
				local within = distance <= reach * reach
				if within and not bestIn or within == bestIn and distance < bestScore then
					best, bestX, bestZ, bestIn, bestScore, isOpen = PLACES[k].i, x, z, within, distance, true
				end
			end
			for k = 1, virgin do
				local POS = grid.CELLS[VIRGIN[k]].POS
				local distance = (POS.x - x) ^ 2 + (POS.z - z) ^ 2
				local within = distance <= reach * reach
				if within and not bestIn or within == bestIn and distance < bestScore then
					best, bestX, bestZ, bestIn, bestScore, isOpen = VIRGIN[k], x, z, within, distance, false
				end
			end
		end
	end
	return best, bestX, bestZ, isOpen
end

--x, z of the first place of the cell where a lab of defID would open now for the builder of type UNIT whose door opens
--on a way out (labDoor), nil if none: nothing is taken
function PlacementTM:LabSite(defID, UNIT)
	local i = self:bestCandidate("lab", defID, UNIT)
	if i then
		return self:labDoor(i, defID)
	end
end

--x, z of the first place for the lab defID in the cell i whose door opens on a way out (BuildingsTM:labOpens),
--the one that BuildingsTM:open gives; nil if none
function PlacementTM:labDoor(i, defID)
	local n = self.ai.buildingstm:labOpens(i, defID)
	local PLACES = n and self.ai.placesgm:Places("lab", defID, i)
	if PLACES then
		return PLACES[2 * n - 1], PLACES[2 * n]
	end
end

--S8 (pandaro, 24 December 2026), one rule for the labs of every level: the place of the lab defID for the builder,
--promised, within the build distance of a nano turret that builds it (labNanos). The nano turrets are tried from the
--closest to the middle of them and of the base; for each the cell already open for that lab with its place free, but
--where the builder would flee (fleesAt: tryPlace lets that place go, and it would be given again at every try), else a new
--one (openLab). Without any, or with no room by any, the free place near the base (freeLab). Its key, x, z, and true if
--a nano turret reaches it; nil if none. Order 153 (pandaro): a place refused is no end, the next one is tried at once
--(freeLab)
function PlacementTM:LabPlace(defID, builder)
	local buildingstm, builderstm, LIST = self.ai.buildingstm, self.ai.builderstm, self.LAB_NANOS
	local OPEN = buildingstm.OPEN
	for k = 1, self:labNanos(builder) do
		local x, z, reach = LIST[k].x, LIST[k].z, LIST[k].reach
		for _, i in ipairs(OPEN.LIST) do
			local CELL = OPEN:Get(i)
			local place = CELL.role == "lab" and CELL.defID == defID and CELL.PLACES
			local near = place and (place[1] - x) ^ 2 + (place[2] - z) ^ 2 <= reach * reach
			if near and not builderstm:fleesAt(builder, place[1], place[2]) then
				local key, placeX, placeZ = buildingstm:takePlace(i, CELL, builder.id)
				if key then
					return key, placeX, placeZ, true
				end
			end
		end
		local i = self:openLab(defID, builder.UNIT, x, z, reach)
		if i then
			local key, placeX, placeZ = buildingstm:takePlace(i, OPEN:Get(i), builder.id)
			if key then
				return key, placeX, placeZ, true
			end
			break --one new cell at most at every try
		end
	end
	local key, x, z = self:freeLab(defID, builder)
	return key, x, z, false
end

--the nano turrets of ours finished that the builder reaches, in LAB_NANOS, and how many: the ones of the front
--(frontNano: in a cell of the role outpost) only without one in the base. The first is the closest to the middle of them
--and of the middle of the base
function PlacementTM:labNanos(builder)
	local buildingstm, mapgm, grid, LIST = self.ai.buildingstm, self.ai.mapgm, self.ai.gridgm, self.LAB_NANOS
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	if not builderX then
		return 0
	end
	local count, front, sumX, sumZ = 0, true, 0, 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "nano")) do
		local x, z = CARD.x, CARD.z
		if CARD.finished and x and mapgm:Reachable(builder.UNIT.mtype, builderX, builderZ, x, z) then
			local i = grid:RawPosToIndex(x, z)
			local CELL = i and buildingstm.OPEN:GetMarked(i)
			local outpost = CELL ~= nil and CELL.role == "outpost"
			if front and not outpost then --the first of the base: the ones of the front go
				count, front, sumX, sumZ = 0, false, 0, 0
			end
			if outpost == front then
				count = count + 1
				LIST[count] = LIST[count] or {}
				local NANO = LIST[count]
				NANO.id, NANO.x, NANO.z, NANO.reach = CARD.id, x, z, CARD.UNIT.buildDistance or 0
				sumX, sumZ = sumX + x, sumZ + z
			end
		end
	end
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	local points = count + (baseX and 1 or 0)
	local x, z = (sumX + (baseX or 0)) / points, (sumZ + (baseZ or 0)) / points
	for k = 1, count do
		LIST[k].score = -((LIST[k].x - x) ^ 2 + (LIST[k].z - z) ^ 2)
	end
	Utility.Sort(LIST, count, lowerId)
	return count
end

--of the cells that may open for the lab defID, the one whose place (labDoor) is the closest to x, z, within reach,
--opened; nil if none
function PlacementTM:openLab(defID, UNIT, x, z, reach)
	local buildingstm = self.ai.buildingstm
	local best, least = nil, reach * reach ---@type integer?, number
	for k = 1, buildingstm:candidates("lab", x, z, nil, self.ai.gridgm:RangeInCells(reach)) do
		local i = buildingstm.CANDIDATES[k] --[[@as integer]]
		if buildingstm:canOpen(i, "lab", defID, UNIT) then
			local placeX, placeZ = self:labDoor(i, defID)
			local distance = placeX and (placeX - x) ^ 2 + (placeZ - z) ^ 2 or math.huge
			if distance <= least then
				best, least = i, distance
			end
		end
	end
	if best then
		buildingstm:open(best, "lab", defID, "nano")
	end
	return best
end

--the same, on the free place closest to x, z: of the cells of the role opened (of any building: defID may take an extra
--place there), or else of the cell, among the ones that may open, that has the closest one. For a role of NEAR_REACH,
--only the cells near x, z. With layer, a tower: only a place with room for it (StaticTM:TowerRoom, order 44). With range
--(order 58, the nano turrets of the lab), only a place within range of x, z, in the cells within it: none else is opened
function PlacementTM:PlaceNear(role, defID, builderID, UNIT, x, z, layer, range)
	local OPEN, CELLS, count = self.ai.buildingstm.OPEN, self.NEAR_CELLS, 0
	local grid = self.ai.gridgm
	local reach = range and grid:RangeInCells(range) or NEAR_REACH[role]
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
	local key, placeX, placeZ = self:takeNearest(CELLS, count, defID, builderID, x, z, layer)
	if key and range and (placeX - x) ^ 2 + (placeZ - z) ^ 2 > range * range then --the closest out of range: none in it
		self.ai.buildingstm:Release(key, builderID)
		key = nil
	end
	if key then
		return key, placeX, placeZ
	end
	local i = self:openNear(role, defID, UNIT, x, z, range, builderID)
	if i then
		CELLS[1] = i
		return self:takeNearest(CELLS, 1, defID, builderID, x, z, layer)
	end
end

--the same, inside the cell i (order 39, the towers of the front): the free place closest to its centre, of the cell
--opened for the role or opened now if it may (canOpen, weighed too); nil if none. With layer, as PlaceNear
function PlacementTM:PlaceInCell(role, defID, builderID, UNIT, i, layer, weighed)
	local buildingstm, CELLS = self.ai.buildingstm, self.NEAR_CELLS
	local CELL = buildingstm.OPEN:GetMarked(i)
	if CELL and CELL.role ~= role or not CELL and not buildingstm:canOpen(i, role, defID, UNIT, weighed, builderID) then
		return nil
	end
	if not CELL then
		buildingstm:open(i, role, defID)
	end
	local POS = self.ai.gridgm.CELLS[i].POS
	CELLS[1] = i
	return self:takeNearest(CELLS, 1, defID, builderID, POS.x, POS.z, layer)
end

--the same, an extra place in a cell of the lab, the closest to x, z, while the cell has fewer than most of defID; with
--range (order 58), only within range of x, z
function PlacementTM:PlaceInLab(defID, builderID, x, z, most, range)
	local buildingstm = self.ai.buildingstm
	local OPEN, CELLS = buildingstm.OPEN, self.NEAR_CELLS
	for _, i in ipairs(OPEN.LIST) do
		local CELL = OPEN:Get(i)
		if CELL.role == "lab" and buildingstm:countIn(CELL, defID) < most then
			CELLS[1] = i
			local key, placeX, placeZ = self:takeNearest(CELLS, 1, defID, builderID, x, z)
			if key and range and (placeX - x) ^ 2 + (placeZ - z) ^ 2 > range * range then
				buildingstm:Release(key, builderID)
			elseif key then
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
			buildingstm:Failed(best.i * KEY_STEP + best.n, builderID)
		end
		return key, placeX, placeZ
	end
end

--of the free places for defID of the first count cells of CELLS (BuildingsTM:FreePlaces), the closest to x, z that is
--allowed, promised to builderID; of two as close, the lower key. With layer, a place without room for the tower
--(StaticTM:TowerRoom) is left for the next one (order 44), and StaticTM is told (CountRefused): asked before the tests of
--the engine, that cost more
function PlacementTM:takeNearest(CELLS, count, defID, builderID, x, z, layer)
	local buildingstm, statictm, PLACES = self.ai.buildingstm, self.ai.statictm, self.FREE_PLACES
	local free = buildingstm:FreePlaces(CELLS, count, defID, x, z, PLACES)
	Utility.Sort(PLACES, free, lowerKey)
	for k = 1, free do
		local PLACE = PLACES[k] --[[@as table]]
		local i, n = PLACE.i, PLACE.n
		local key, placeX, placeZ ---@type integer?, number?, number?
		if layer and not statictm:TowerRoom(defID, layer, PLACE.x, PLACE.z, builderID) then
			statictm:CountRefused()
		elseif n > 0 then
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
	local best, near = self:bestCandidate(role, defID, UNIT)
	if best then
		self.ai.buildingstm:open(best, role, defID, near)
	end
	return best
end

--of the cells that may open for the role, the one with the place for defID closest to x, z, opened; nil if none. Only
--for a role of NEAR_REACH, or with range (order 58: the cells within it, and only if that place is within it): the
--others open as openCell. For the builder builderID
function PlacementTM:openNear(role, defID, UNIT, x, z, range, builderID)
	if not NEAR_REACH[role] and not range then
		return self:openCell(role, defID, UNIT)
	end
	local buildingstm = self.ai.buildingstm
	local best, least = nil, math.huge ---@type integer?, number
	local reach = range and self.ai.gridgm:RangeInCells(range)
	for k = 1, buildingstm:candidates(role, x, z, nil, reach) do
		local i = buildingstm.CANDIDATES[k] --[[@as integer]]
		if buildingstm:canOpen(i, role, defID, UNIT, false, builderID) then
			local PLACES = self.ai.placesgm:Places(role, defID, i)
			for n = 1, #PLACES / 2 do
				local distance = (PLACES[2 * n - 1] - x) ^ 2 + (PLACES[2 * n] - z) ^ 2
				if distance < least then
					best, least = i, distance
				end
			end
		end
	end
	if best and range and least > range * range then
		best = nil
	end
	if best then
		buildingstm:open(best, role, defID)
	end
	return best
end

--decision 78: of the cells next to the base that may open (BuildingsTM:candidates), the one next to the cell the role
--prefers the most (BuildingsTM:NearRole), then the closest to the middle of the base; without a cell next to one it
--prefers, the closest; without a cell next to the base that may open, the closest of the ones around the middle of the
--base. The first cell of the base, around the start, the closest to the start and its extractors. A lab of planes goes
--behind: the closest to the point as far from the base as the enemies are, on the other side of it (order 145, pandaro).
--The cell and the role of the cell next to it that chose it ("start" for the first one, nil without one). Not one of SKIP
---@param SKIP table<integer, boolean?>?
function PlacementTM:bestCandidate(role, defID, UNIT, SKIP)
	local buildingstm = self.ai.buildingstm
	local first = buildingstm:firstCell() == nil
	local baseX, baseZ ---@type number?, number?
	if first then
		baseX, baseZ = buildingstm:basePoint()
	else
		baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	end
	if not baseX or not baseZ then
		return
	end
	local x, z = baseX, baseZ
	if role == "lab" and self.ai.labstm:LabKind(defID) == "air" then
		local enemyX, enemyZ = self.ai.enemyam:MiddleBase()
		if enemyX and enemyZ then
			x, z = 2 * baseX - enemyX, 2 * baseZ - enemyZ
		end
	end
	local best, near = self:closestCandidate(role, defID, UNIT, buildingstm:candidates(role), x, z, SKIP)
	if not best and not first then
		best = self:closestCandidate(role, defID, UNIT, buildingstm:candidates(role, baseX, baseZ, true), x, z, SKIP)
	end
	return best, first and "start" or near
end

function PlacementTM:closestCandidate(role, defID, UNIT, count, baseX, baseZ, SKIP)
	local buildingstm = self.ai.buildingstm
	local CELLS = self.ai.gridgm.CELLS ---@type table<integer, table>
	local best, near, least, bestRank = nil, nil, math.huge, math.huge ---@type integer?, string?, number, number
	for k = 1, count do
		local i = buildingstm.CANDIDATES[k] --[[@as integer]]
		if not (SKIP and SKIP[i]) and buildingstm:canOpen(i, role, defID, UNIT) then
			local POS = CELLS[i].POS ---@type table
			local distance = (POS.x - baseX) ^ 2 + (POS.z - baseZ) ^ 2
			local other, rank = buildingstm:NearRole(i, role)
			rank = rank or math.huge
			if rank < bestRank or rank == bestRank and distance < least then
				best, near, least, bestRank = i, other, distance, rank
			end
		end
	end
	return best, near
end
