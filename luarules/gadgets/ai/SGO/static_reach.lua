--where a bot of the enemy comes (order 57; order 57-bis, pandaro: without the home). Methods of StaticAM (static_am.lua).
--On the ground of a bot: closed cells, the ones with the centre in the range on the ground of a tower of the alliance,
--finished, under way or promised (shutCells); the free paths take of them the ones out of the bases (closedChanged).
--From the bases of the enemy teams alive (Players:Base; without them, the mirror of our bases through the middle of the
--map, as the line), the cells a bot reaches without entering a closed cell: reached (Reached, the light of a spot).
--Made again only when the closed cells or the cells of those bases (REACH_FROM) change; the closed cells only when a tower
--or a promise of one came or went (AlliesAM.towerVersion)

local TURRET_KEY = "turret"

function StaticAM:initReach()
	local grid = self.ai.gridgm
	self.SHUT, self.SHUT_LIST = grid:NewDense(), {} ---@type table, integer[] the closed cells
	self.OLD_SHUT, self.OLD_SHUT_LIST = grid:NewDense(), {} ---@type table, integer[] before they were drawn last
	self.shutVersion = nil ---@type integer? the one of the towers they are drawn from
	self.REACH_FROM = {} ---@type integer[] the enemy bases, or the mirror of our bases, cells of the ground
	self.OLD_FROM = {} ---@type integer[] of the last look
	self.REACHED, self.REACHED_LIST = grid:NewDense(), {} ---@type table, integer[]
	self.reachVersion = 0 ---@type integer another number when they are made again
end

--a bot comes to the cell i from the enemy bases without entering a closed cell (see the top)
function StaticAM:Reached(i)
	return self.REACHED:Get(i) > 0
end

-- the look

local function sameList(A, B)
	if #A ~= #B then
		return false
	end
	for n = 1, #A do
		if A[n] ~= B[n] then
			return false
		end
	end
	return true
end

local function copy(FROM, TO)
	for n = 1, #FROM do
		TO[n] = FROM[n]
	end
	Toolbox.ClearTail(TO, #FROM)
end

local function mark(LAYER, LIST, i) --i in the layer and the list, once
	if LAYER:Get(i) == 0 then
		LAYER:Set(i, 1)
		LIST[#LIST + 1] = i
	end
end

local function unmark(LAYER, LIST)
	for n = #LIST, 1, -1 do
		LAYER:Set(LIST[n], 0)
		LIST[n] = nil
	end
end

--every turn, after reachFrom and shutCells, that says if the closed cells changed: with them or the bases changed the
--reached cells again
function StaticAM:reachLook(GROUND, shut)
	if shut or not sameList(self.REACH_FROM, self.OLD_FROM) then
		copy(self.REACH_FROM, self.OLD_FROM)
		self:reach(GROUND)
	end
end

--every turn, before closedChanged and reachLook: the closed cells in SHUT, SHUT_LIST (see the top); true if they are not
--the ones of before
function StaticAM:shutCells()
	local alliesam = self.ai.alliesam
	if alliesam.towerVersion == self.shutVersion then
		return false
	end
	self.shutVersion = alliesam.towerVersion
	local OLD, OLD_LIST, SHUT, LIST = self.SHUT, self.SHUT_LIST, self.OLD_SHUT, self.OLD_SHUT_LIST
	self.SHUT, self.SHUT_LIST, self.OLD_SHUT, self.OLD_SHUT_LIST = SHUT, LIST, OLD, OLD_LIST
	unmark(SHUT, LIST)
	for _, team in ipairs(alliesam.TEAMS) do
		for _, CARD in ipairs(alliesam:List(team, TURRET_KEY)) do
			if CARD.x then
				self:shut(CARD.x, CARD.z, CARD.UNIT.RANGE.G or 0)
			end
		end
	end
	local DEFS = self.ai.armygm.DEFS
	for _, PROMISE in pairs(alliesam.PROMISE_OF) do
		if PROMISE.tower then
			self:shut(PROMISE.x, PROMISE.z, DEFS[PROMISE.tower].RANGE.G or 0)
		end
	end
	local changed = #LIST ~= #OLD_LIST
	for n = 1, #LIST do
		changed = changed or OLD:Get(LIST[n]) == 0
	end
	return changed
end

function StaticAM:shut(x, z, range) --the cells whose centre is within range of x, z
	local grid, SHUT, LIST = self.ai.gridgm, self.SHUT, self.SHUT_LIST
	local here = range > 0 and grid:RawPosToIndex(x, z)
	if not here then
		return
	end
	local X, Z = grid:IndexToGrid(here)
	local R = math.ceil(range / grid.gridSize)
	for cellX = math.max(1, X - R), math.min(grid.gridSideX, X + R) do
		for cellZ = math.max(1, Z - R), math.min(grid.gridSideZ, Z + R) do
			local i = grid:GridToIndex(cellX, cellZ)
			local POS = grid.CELLS[i].POS
			if (POS.x - x) ^ 2 + (POS.z - z) ^ 2 <= range * range then
				mark(SHUT, LIST, i)
			end
		end
	end
end

--every turn, before entriesDue: the bases (Players:Base) of the enemy teams alive in REACH_FROM, cells of the ground;
--without them, the mirror of the ones of the alliance through the middle of the map (as ControlAM:EnemyWay)
function StaticAM:reachFrom(GROUND)
	local FROM, grid, control = self.REACH_FROM, self.ai.gridgm, self.ai.controlam
	Toolbox.ClearTail(FROM, 0)
	local enemyam, alliesam = self.ai.enemyam, self.ai.alliesam
	for team in pairs(enemyam.STARTS or {}) do
		if not enemyam.DEAD[team] then
			FROM[#FROM + 1] = grid:RawPosToIndex(enemyam:Base(team))
		end
	end
	if #FROM == 0 then
		for _, team in ipairs(alliesam.TEAMS) do
			local baseX, baseZ = alliesam:Base(team)
			if baseX and not alliesam.DEAD[team] then
				FROM[#FROM + 1] = grid:RawPosToIndex(grid.elmoMapSizeX - baseX, grid.elmoMapSizeZ - baseZ)
			end
		end
	end
	local count = 0
	for n = 1, #FROM do
		local i = control:NearNetwork(GROUND, FROM[n])
		if i then
			count = count + 1
			FROM[count] = i
		end
	end
	Toolbox.ClearTail(FROM, count)
	table.sort(FROM)
end

function StaticAM:reach(GROUND) --the cells reached from the enemy bases (see the top)
	local REACHED, LIST = self.REACHED, self.REACHED_LIST
	self.reachVersion = self.reachVersion % Toolbox.MAX_VERSION + 1
	unmark(REACHED, LIST)
	local pathgm = self.ai.pathgm
	local ORDER = pathgm.ORDER
	for k = 1, #self.REACH_FROM > 0 and pathgm:Dijkstra(GROUND.LINKS, self.REACH_FROM, nil, self.SHUT) or 0 do
		mark(REACHED, LIST, ORDER[k])
	end
end
