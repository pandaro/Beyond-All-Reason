--the home of the alliance and where it is closed (order 57, pandaro: first the home). Methods of StaticAM (static_am.lua).
--Home: the cells with economic buildings of the teams of SGO of the alliance (energy, converters, storages, nano turrets,
--labs: not the extractors, the geothermals, the towers), finished or under way, in the area of a team of the alliance
--(BuildingsTM:InArea), and the 8 cells around each; the nano turrets of the front (BuildersTM.FRONT_NANOS) do not count.
--On the ground of a bot: closed cells, the ones with the centre in the range on the ground of a tower of the alliance,
--finished, under way or promised (as closedChanged, without the exception of InBases); a cell of the home is never
--closed. From the starts of the enemy teams alive known (without them, the mirror of ours through the middle of the
--map, as the line), the cells a bot reaches without entering a closed cell: reached (Reached, the light of a spot). The
--home is open if a cell of it is reached. Open, the hole: the minimum cut of cells between the enemy starts and the
--home, by a maximum flow with capacity 1 a cell (one search on foot a cell of the cut). Only cells of our half (the area
--of a team of the alliance, or behind its line: BuildingsTM:Passed) out of the home may be cut; the others have no
--limit. Of two cuts as small, the closest to the home. The entrances: the groups of cells of the hole that touch. No
--finite cut (a way of cells that may not be cut): the home is taken as closed, written in the black box. Made again
--only when the closed cells, the home or the enemy starts alive change. A line home of the black box at every change
--and once a minute

local HOME_KINDS = { "converter", "wind", "tidal", "solar", "fusion", "estor", "mstor", "nano", "factory" } ---@type string[]
local TURRET_KEY = "turret"
local OPEN, SINK, ENDLESS = 1, 2, 3 --a reached cell that may be cut, of the home, that may not be cut
local MINUTE = 1800 --frames between two lines home

local spGetGameFrame = Spring.GetGameFrame

function StaticAM:initHome()
	local grid = self.ai.gridgm
	self.HOME, self.HOME_LIST = grid:NewDense(), {} ---@type table, integer[]
	self.SHUT, self.SHUT_LIST = grid:NewDense(), {} ---@type table, integer[] the closed cells of the home
	self.HOME_FROM = {} ---@type integer[] the enemy starts, cells of the ground
	self.OLD_HOME, self.OLD_SHUT, self.OLD_FROM = {}, {}, {} ---@type integer[], integer[], integer[] of the last look
	self.REACHED, self.REACHED_LIST = grid:NewDense(), {} ---@type table, integer[]
	self.HOLE, self.HOLE_LIST = grid:NewDense(), {} ---@type table, integer[] cell -> its entrance; the cells of the hole
	self.entrances = 0 ---@type integer
	self.homeOpen, self.homeCut = false, true ---@type boolean, boolean the home is open; a finite cut exists
	self.homeVersion = 0 ---@type integer another number at every change
	self.homeMs, self.homeFrame = 0, -MINUTE ---@type number, integer the last look; the frame of the last line
	--the flow: by cell its kind (OPEN, SINK, ENDLESS, nil out), how much goes through it, and to the cell next to it
	self.KIND, self.THROUGH, self.FLOW = {}, {}, {} ---@type table<integer, integer?>, table<integer, integer>, table<integer, table<integer, integer>>
	--the searches: by state (2 * cell its entry, 2 * cell + 1 its exit) the stamp and the state before
	self.STATE_SEEN, self.STATE_FROM, self.STATES = {}, {}, {} ---@type table<integer, integer>, table<integer, integer>, integer[]
	self.stateStamp = 0 ---@type integer
end

-- what the others ask

--the home is open (see the top) and has a hole: false while closed, or with no finite cut
function StaticAM:HomeOpen()
	return self.homeOpen and self.homeCut
end

--a bot comes to the cell i from the enemy starts without entering a closed cell (see the top)
function StaticAM:Reached(i)
	return self.REACHED:Get(i) > 0
end

--the cells of the hole (see the top) and how many; 0 while closed
function StaticAM:Hole()
	if not self:HomeOpen() then
		return self.HOLE_LIST, 0
	end
	return self.HOLE_LIST, #self.HOLE_LIST
end

function StaticAM:Entrance(i) --the entrance of the cell i of the hole, 0 if i is not in it
	return self.HOLE:Get(i)
end

function StaticAM:InHome(i)
	return self.HOME:Get(i) > 0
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

--every turn: the home, the closed cells and the starts; with one of them changed the reached cells and the hole again
function StaticAM:homeLook(GROUND)
	self:homeCells()
	self:shutCells()
	self:homeFrom(GROUND)
	local changed = not sameList(self.HOME_LIST, self.OLD_HOME)
		or not sameList(self.SHUT_LIST, self.OLD_SHUT)
		or not sameList(self.HOME_FROM, self.OLD_FROM)
	local frame = spGetGameFrame()
	if changed then
		copy(self.HOME_LIST, self.OLD_HOME)
		copy(self.SHUT_LIST, self.OLD_SHUT)
		copy(self.HOME_FROM, self.OLD_FROM)
		local timer = Spring.GetTimerMicros and Spring.GetTimerMicros()
		self:reach(GROUND)
		self:hole(GROUND)
		self.homeMs = timer and Spring.DiffTimers(Spring.GetTimerMicros(), timer, true, true) or 0
		self.homeVersion = self.homeVersion % Toolbox.MAX_VERSION + 1
	end
	if changed or frame >= self.homeFrame + MINUTE then
		self.homeFrame = frame
		self:homeLine(frame)
	end
end

--the cells of the home in HOME, HOME_LIST, by index (see the top)
function StaticAM:homeCells()
	local HOME, LIST, alliesam, grid = self.HOME, self.HOME_LIST, self.ai.alliesam, self.ai.gridgm
	unmark(HOME, LIST)
	local AIS = self.ai.AIs or {}
	for _, AI in ipairs(AIS) do
		local builderstm = AI.builderstm
		local FRONT = builderstm and builderstm.FRONT_NANOS or {}
		for _, kind in ipairs(HOME_KINDS) do
			for _, CARD in ipairs(builderstm and alliesam:List(builderstm.teamId, kind) or {}) do
				local i = CARD.x and not FRONT[CARD.id] and grid:RawPosToIndex(CARD.x, CARD.z)
				if i and self:inAreas(AIS, i) then
					mark(HOME, LIST, i)
					for _, j in ipairs(grid.NEIGHBOURS[i]) do
						mark(HOME, LIST, j)
					end
				end
			end
		end
	end
	table.sort(LIST)
end

function StaticAM:inAreas(AIS, i) --the cell i is in the area of a team of SGO of the alliance
	for _, AI in ipairs(AIS) do
		if AI.buildingstm and AI.buildingstm.AREA[i] then
			return true
		end
	end
	return false
end

--the closed cells of the home in SHUT, SHUT_LIST (see the top): never a cell of the home
function StaticAM:shutCells()
	local SHUT, LIST, alliesam = self.SHUT, self.SHUT_LIST, self.ai.alliesam
	unmark(SHUT, LIST)
	for _, team in ipairs(alliesam.TEAMS) do
		for _, CARD in ipairs(alliesam:List(team, TURRET_KEY)) do
			if CARD.x then
				self:shut(CARD.x, CARD.z, CARD.UNIT.RANGE.G or 0)
			end
		end
	end
	local DEFS = self.ai.armygm.DEFS
	for _, AI in ipairs(self.ai.AIs or {}) do
		for _, other in ipairs(AI.builderstm and AI.builderstm.LIST or {}) do
			if other.job == "defence" and not other.buildingID and other.x then
				self:shut(other.x, other.z, DEFS[other.defID].RANGE.G or 0)
			end
		end
	end
	table.sort(LIST)
end

function StaticAM:shut(x, z, range) --the cells out of the home whose centre is within range of x, z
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
			if (POS.x - x) ^ 2 + (POS.z - z) ^ 2 <= range * range and self.HOME:Get(i) == 0 then
				mark(SHUT, LIST, i)
			end
		end
	end
end

--the enemy starts in HOME_FROM, cells of the ground: of the enemy teams alive known; without them, the mirror of the
--starts of the alliance alive through the middle of the map (as BuildingsTM:lineWay)
function StaticAM:homeFrom(GROUND)
	local FROM, grid, control = self.HOME_FROM, self.ai.gridgm, self.ai.controlam
	Toolbox.ClearTail(FROM, 0)
	local enemyam, alliesam = self.ai.enemyam, self.ai.alliesam
	for team, START in pairs(enemyam.STARTS or {}) do
		if not enemyam.DEAD[team] then
			FROM[#FROM + 1] = grid:RawPosToIndex(START.x, START.z)
		end
	end
	if #FROM == 0 then
		for team, START in pairs(alliesam.STARTS or {}) do
			if not alliesam.DEAD[team] then
				FROM[#FROM + 1] = grid:RawPosToIndex(grid.elmoMapSizeX - START.x, grid.elmoMapSizeZ - START.z)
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

--the cells reached from the enemy starts (see the top), and whether the home is open
function StaticAM:reach(GROUND)
	local REACHED, LIST = self.REACHED, self.REACHED_LIST
	unmark(REACHED, LIST)
	local pathgm = self.ai.pathgm
	local ORDER = pathgm.ORDER
	for k = 1, #self.HOME_FROM > 0 and pathgm:Dijkstra(GROUND.LINKS, self.HOME_FROM, nil, self.SHUT) or 0 do
		mark(REACHED, LIST, ORDER[k])
	end
	self.homeOpen = false
	for _, i in ipairs(self.HOME_LIST) do
		self.homeOpen = self.homeOpen or REACHED:Get(i) > 0
	end
end

-- the hole: the minimum cut by a maximum flow (see the top)

--of the reached cell i: SINK in the home, OPEN in our half, else ENDLESS
function StaticAM:kindOf(i)
	if self.HOME:Get(i) > 0 then
		return SINK
	end
	local POS = self.ai.gridgm.CELLS[i].POS
	for _, AI in ipairs(self.ai.AIs or {}) do
		local buildingstm = AI.buildingstm
		if buildingstm and (buildingstm.AREA[i] or buildingstm:Passed(POS.x, POS.z) == true) then
			return OPEN
		end
	end
	return ENDLESS
end

function StaticAM:hole(GROUND)
	local HOLE, LIST, KIND, THROUGH, FLOW = self.HOLE, self.HOLE_LIST, self.KIND, self.THROUGH, self.FLOW
	for n = #LIST, 1, -1 do
		HOLE:Set(LIST[n], 0)
		LIST[n] = nil
	end
	self.entrances, self.homeCut = 0, true
	for i in pairs(KIND) do
		KIND[i], THROUGH[i] = nil, nil
	end
	for _, NEXT in pairs(FLOW) do
		for j in pairs(NEXT) do
			NEXT[j] = nil
		end
	end
	if not self.homeOpen then
		return
	end
	for _, i in ipairs(self.REACHED_LIST) do
		KIND[i], THROUGH[i] = self:kindOf(i), 0
	end
	local LINKS = GROUND.LINKS
	if self:endless(LINKS) then
		self.homeCut = false
		return
	end
	while self:augment(LINKS) do
	end
	self:cut(LINKS)
	self:entrancesOf(LINKS)
end

function StaticAM:nextStamp()
	self.stateStamp = self.stateStamp % Toolbox.MAX_VERSION + 1
	return self.stateStamp
end

--a way from the enemy starts to the home on cells that may not be cut: no finite cut
function StaticAM:endless(LINKS)
	local KIND, SEEN, QUEUE = self.KIND, self.STATE_SEEN, self.STATES
	local stamp, count = self:nextStamp(), 0
	for _, i in ipairs(self.HOME_FROM) do
		if KIND[i] == ENDLESS and SEEN[i] ~= stamp then
			SEEN[i], count = stamp, count + 1
			QUEUE[count] = i
		end
	end
	local n = 0
	while n < count do
		n = n + 1
		for _, j in ipairs(LINKS[QUEUE[n]]) do
			if KIND[j] == SINK then
				return true
			elseif KIND[j] == ENDLESS and SEEN[j] ~= stamp then
				SEEN[j], count = stamp, count + 1
				QUEUE[count] = j
			end
		end
	end
	return false
end

local function flowOf(FLOW, i, j) --the flow from the cell i to the cell j next to it
	local NEXT = FLOW[i]
	return NEXT and NEXT[j] or 0
end

local function addFlow(FLOW, i, j, amount)
	local NEXT = FLOW[i]
	if not NEXT then
		NEXT = {}
		FLOW[i] = NEXT
	end
	NEXT[j] = (NEXT[j] or 0) + amount
end

--one more way of flow from the enemy starts to the home, by a search on the states (2 * cell the entry of the cell,
--2 * cell + 1 its exit); true if found
function StaticAM:augment(LINKS)
	local KIND, THROUGH, FLOW = self.KIND, self.THROUGH, self.FLOW
	local SEEN, BEFORE, QUEUE = self.STATE_SEEN, self.STATE_FROM, self.STATES
	local stamp, count = self:nextStamp(), 0
	for _, i in ipairs(self.HOME_FROM) do
		if KIND[i] and KIND[i] ~= SINK and SEEN[2 * i] ~= stamp then
			SEEN[2 * i], BEFORE[2 * i], count = stamp, 0, count + 1
			QUEUE[count] = 2 * i
		end
	end
	local n, found = 0, nil ---@type integer, integer?
	local function visit(state, from)
		if SEEN[state] ~= stamp then
			SEEN[state], BEFORE[state], count = stamp, from, count + 1
			QUEUE[count] = state
		end
	end
	while n < count and not found do
		n = n + 1
		local state = QUEUE[n]
		local i = math.floor(state / 2)
		if state % 2 == 0 then --the entry of i: through it, or back on a flow that came in
			if KIND[i] ~= OPEN or THROUGH[i] < 1 then
				visit(state + 1, state)
			end
			for _, j in ipairs(LINKS[i]) do
				if KIND[j] and flowOf(FLOW, j, i) > 0 then
					visit(2 * j + 1, state)
				end
			end
		else --the exit of i: to the next cells, or back through i
			if THROUGH[i] > 0 then
				visit(state - 1, state)
			end
			for _, j in ipairs(LINKS[i]) do
				if KIND[j] == SINK then
					BEFORE[2 * j], found = state, 2 * j
					break
				elseif KIND[j] then
					visit(2 * j, state)
				end
			end
		end
	end
	if not found then
		return false
	end
	local state = found
	while BEFORE[state] ~= 0 do
		local from = BEFORE[state]
		local i, j = math.floor(from / 2), math.floor(state / 2)
		if i == j then
			THROUGH[i] = THROUGH[i] + (state > from and 1 or -1)
		elseif from % 2 == 1 then --exit of i to the entry of j
			if flowOf(FLOW, j, i) > 0 then
				addFlow(FLOW, j, i, -1)
			else
				addFlow(FLOW, i, j, 1)
			end
		else --entry of i back to the exit of j
			addFlow(FLOW, j, i, -1)
		end
		state = from
	end
	return true
end

--the cut closest to the home: the cells that may be cut whose exit reaches the home in the flow left and whose entry
--does not (a search back from the home)
function StaticAM:cut(LINKS)
	local KIND, THROUGH, FLOW = self.KIND, self.THROUGH, self.FLOW
	local SEEN, QUEUE = self.STATE_SEEN, self.STATES
	local stamp, count = self:nextStamp(), 0
	local function visit(state)
		if SEEN[state] ~= stamp then
			SEEN[state], count = stamp, count + 1
			QUEUE[count] = state
		end
	end
	for _, i in ipairs(self.HOME_LIST) do
		if KIND[i] == SINK then
			visit(2 * i)
		end
	end
	local n = 0
	while n < count do
		n = n + 1
		local state = QUEUE[n]
		local i = math.floor(state / 2)
		if state % 2 == 1 then --to the exit of i: from its entry, from the entry of a cell it sends flow to
			if KIND[i] ~= OPEN or THROUGH[i] < 1 then
				visit(state - 1)
			end
			for _, j in ipairs(LINKS[i]) do
				if KIND[j] and KIND[j] ~= SINK and flowOf(FLOW, i, j) > 0 then
					visit(2 * j)
				end
			end
		elseif KIND[i] ~= SINK then --to the entry of i: from the exit of a cell next to it, from its own exit
			if THROUGH[i] > 0 then
				visit(state + 1)
			end
			for _, j in ipairs(LINKS[i]) do
				if KIND[j] and KIND[j] ~= SINK then
					visit(2 * j + 1)
				end
			end
		else
			for _, j in ipairs(LINKS[i]) do
				if KIND[j] and KIND[j] ~= SINK then
					visit(2 * j + 1)
				end
			end
		end
	end
	local LIST = self.HOLE_LIST
	for _, i in ipairs(self.REACHED_LIST) do
		if KIND[i] == OPEN and SEEN[2 * i + 1] == stamp and SEEN[2 * i] ~= stamp then
			LIST[#LIST + 1] = i
		end
	end
end

function StaticAM:entrancesOf(LINKS) --the groups of cells of the hole that touch, numbered in HOLE
	local HOLE, QUEUE = self.HOLE, self.STATES
	for _, i in ipairs(self.HOLE_LIST) do
		HOLE:Set(i, -1)
	end
	for _, first in ipairs(self.HOLE_LIST) do
		if HOLE:Get(first) < 0 then
			self.entrances = self.entrances + 1
			HOLE:Set(first, self.entrances)
			QUEUE[1] = first
			local n, count = 0, 1
			while n < count do
				n = n + 1
				for _, j in ipairs(LINKS[QUEUE[n]]) do
					if HOLE:Get(j) < 0 then
						HOLE:Set(j, self.entrances)
						count = count + 1
						QUEUE[count] = j
					end
				end
			end
		end
	end
end

--"[SGO bb] <frame> <ally> home open=yes hole=4 entrances=2 llt=1 ms=1.20 cut=yes": the home open or not, the cells of
--the hole and the entrances, the towers going to close it (the builders of SGO of the alliance with the need home), the
--milliseconds of the last look, a finite cut found
function StaticAM:homeLine(frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local towers = 0
	for _, AI in ipairs(self.ai.AIs or {}) do
		for _, other in ipairs(AI.builderstm and AI.builderstm.LIST or {}) do
			towers = towers + (other.need == "home" and 1 or 0)
		end
	end
	local text = string.format(
		"open=%s hole=%d entrances=%d llt=%d ms=%.2f cut=%s",
		self.homeOpen and "yes" or "no",
		#self.HOLE_LIST,
		self.entrances,
		towers,
		self.homeMs,
		self.homeCut and "yes" or "none"
	)
	DebugGM.BB(frame, self.ai.allyId, "home", text)
end
