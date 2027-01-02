--the towers of the ground by a vote (order 44, pandaro): every pair of a cell and a tower gets one, and the best that can
--be made is. Methods of StaticTM (static_tm.lua), for its answers: PushTower. LineTower of a static only with STATIC_VOTE
--off: else static_post.lua; of who expands, and of the commander with the army (AreaTower), only with LIGHT_VOTE off: else
--static_light.lua. The candidates of the three are the same.
--Which towers: the classes of who builds, or the only one asked (Vote); a heavy one not while another is under way
--(heavyBlocked), nor if the income does not hold it (held: static_big.lua).
--Which cells: the ones of our lane as far from our section of the line (TacticTM:LineCells) as the longest range of those
--towers, and the ones where the team may work from which one closes an open breach or covers an open choke. Ahead of the
--line only the ones next to it by a side, but for a push or an extractor (voteFree). For a tower asked at a place (voteMexX), the cells
--from which it covers that place; for the commander with the army, only the ones of its area (voteAreaR).
--A cell is left, for the balance (balanceAt: the metal of the enemies known that may fire there over ours), over
--BALANCE_TOP; from BALANCE_BIG only the special tower of the side and the light ones (not big: towerNeed) are voted.
--The vote is the sum of eleven items, each from 0 to 1, all of weight 1 (order 96, pandaro). Four say that a tower is
--missing there: breach, choke, tread, mex; with all four at 0 the pair is voted but no tower is made of it (order 122,
--pandaro: StaticTM:covers), so a vote may end with no tower. Not so the tower of the place won by the army (PushTower):
--  line    near our section of the line: 1 - the distance / the one of the farthest place voted along the line
--  middle  toward the middle of the way to the enemy, and past it by the boldness (MiddleBold)
--  breach  1 if it covers a cell of the open breach (StaticAM:OpenBreach)
--  fort    the metal of our towers that may fire there over the most of the candidates (fortMetal)
--  tread   the best share of the enemy traffic on the cells of the section not covered that it covers (treadCells)
--  choke   the best part of the width of an open choke that it covers, the narrow ones worth more (chokeItem)
--  near    near the builder: 1 - the distance / the one of the farthest place voted
--  nano    1 if a nano turret of ours reaches the cell (nanoItem)
--  mex     1 if it covers an extractor or geothermal of ours not covered where a bot of the enemy comes (redExtractors)
--  apart   far from our towers of the same type: 0 under TOWER_APART, 1 from its range up (apartItem)
--  away    far from the closest group of the enemies of the ground known: the distance / the most of the places voted;
--          1 with none
--A tower voted in a cell of the water is the twin of the water (BuildersTM:DefAt, order 147), with its own range and cost. A
--torpedo launcher covers only what is in the water (Toolbox.Guards): on land it closes no breach nor choke
--The three metres (line, near, away) are the same for every tower. The distances of line and near are of the centres of
--the cells. Of two as voted: the cheaper, then the closer to the builder, then the lowest IDs (better)

local BALANCE_BIG = 0.5 --@tune 0.25 1 the balance from which the big towers are left, but the special one
local BALANCE_TOP = 1 --the balance over which no tower

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight

function StaticTM:initVote() --tables used again by every vote
	self.VOTE_D = {} ---@type table<integer, number?> candidate cell -> cells from the section
	--the candidates past the line too (order 59: the push; order 64: the commander that follows it, CommanderTM:Pushing;
	--order 96: the tower of an extractor)
	self.voteFree = false ---@type boolean
	self.VOTE_ALONG = {} ---@type table<integer, boolean?> the candidates along the line, not only for a breach or a choke
	--the metres of the last Vote: the farthest place voted from the line (of VOTE_ALONG), from the builder, from the
	--closest group of the enemy (0 with none)
	self.lineFar, self.nearFar, self.awayFar = 0, 0, 0 ---@type number, number, number
	self.VOTE_CELLS = {} ---@type integer[] the candidate cells
	self.VOTES = {} ---@type table[] the pairs voted, the best first: i, defID, score, cost, distance, the items
	self.voteCount = 0 ---@type integer
	self.BREACH = nil ---@type table the open breach of the last Vote (StaticAM:OpenBreach)
	self.CHOKES = nil ---@type table the open chokes of the last Vote (StaticAM:OpenChokes)
	self.VOTE_LEFT = {} ---@type table<integer, boolean?> the cells left by the last LineTower
	self.VOTE_BLOCKED, self.VOTE_BIG = {}, {} ---@type table<integer, boolean>, table<integer, boolean> by tower, of a Vote
	self.lookFrame = 0 ---@type integer the frame of the last line towerlook
	--the sums of the calls of LineTower since the last line towertry, with the black box (order 45)
	--strong (order 46): the cells left by the balance; tower, mobile, road: why unsafe (ControlAM:SafeTo)
	self.TOWER_TRY = { calls = 0, made = 0, strong = 0, reach = 0, unsafe = 0, room = 0, noplace = 0 } ---@type table<string, number>
	self.TOWER_TRY.tower, self.TOWER_TRY.mobile, self.TOWER_TRY.road = 0, 0, 0
	--its milliseconds (lap): in the vote, in the roads, in the places, and of the longest call
	self.TOWER_TRY.voteMs, self.TOWER_TRY.safeMs, self.TOWER_TRY.placeMs, self.TOWER_TRY.maxMs = 0, 0, 0, 0
	self.TOWER_TRY.staticCalls, self.TOWER_TRY.staticMs = 0, 0 --the calls of StaticVote and their milliseconds, in voteMs too
	self.voteStrong = 0 ---@type integer the cells left by the balance at the last Vote
	self.voteBold = 0 ---@type number the boldness of the team at the last Vote (ControlAM:BoldNow)
	self.VOTE_SPECIAL = {} ---@type table<integer, boolean> by tower, of a Vote
	self.VOTE_FORT = {} ---@type table<integer, number> cell -> the metal of fortMetal, of a Vote
	--the cells of the section not covered with traffic: centre and share of the most (order 54, treadCells)
	self.TREAD_X, self.TREAD_Z, self.TREAD_V = {}, {}, {} ---@type number[], number[], number[]
	self.treadCount = 0 ---@type integer
	self.MEX_X, self.MEX_Z = {}, {} ---@type number[], number[] the extractors and geothermals not covered and red (redExtractors)
	self.mexCount = 0 ---@type integer
	--the towers of ours, built, under way or promised to another builder, of a Vote (ownTowers)
	self.OWN_X, self.OWN_Z, self.OWN_DEF = {}, {}, {} ---@type number[], number[], integer[]
	self.ownCount = 0 ---@type integer
	self.voteMexX, self.voteMexZ = nil, nil ---@type number?, number? the place the tower covers (PushTower, PairTower)
	self.voteAreaX, self.voteAreaZ, self.voteAreaR = 0, 0, nil ---@type number, number, number? the area of addCell
	--for StaticVote: the part of the traffic on our section on its cells not covered (treadCells), and of the red extractors
	--the ones not covered (redExtractors)
	self.treadNeed, self.mexNeed = 0, 0 ---@type number, number
	self:initLight() --static_light.lua
	self:initPost() --static_post.lua
end

-- the candidates

--a candidate cell, d cells from the section (the least of two); order 59: see the top. Order 60: with an area
--(voteAreaX, voteAreaZ, voteAreaR: the commander with the army, CommanderTM:armyTower) only a cell whose middle is in it.
--along: it is along the line, or of the place of a tower asked (VOTE_ALONG)
function StaticTM:addCell(i, d, along)
	local POS = self.ai.gridgm.CELLS[i].POS
	local areaR = self.voteAreaR
	if areaR and (POS.x - self.voteAreaX) ^ 2 + (POS.z - self.voteAreaZ) ^ 2 > areaR * areaR then
		return
	end
	if d > 1 and not self.voteFree and self.ai.tactictm:BehindLine(POS.x, POS.z) == false then
		return
	end
	local D = self.VOTE_D
	if not D[i] then
		self.VOTE_CELLS[#self.VOTE_CELLS + 1] = i
		D[i] = d
	elseif d < D[i] then
		D[i] = d
	end
	self.VOTE_ALONG[i] = self.VOTE_ALONG[i] or along
end

--cells from the cell i to the closest of the section (CELLS, count); huge without a section
local function fromSection(grid, i, CELLS, count)
	local X, Z = grid:IndexToGrid(i)
	local least = math.huge
	for n = 1, count do
		local SX, SZ = grid:IndexToGrid(CELLS[n])
		least = math.min(least, math.sqrt((SX - X) ^ 2 + (SZ - Z) ^ 2))
	end
	return least
end

--the cells where the team may work (anywhere with anywhere) from which a tower of range reaches x, z, as candidates
function StaticTM:addReaching(x, z, range, CELLS, count, anywhere)
	local grid, tactictm = self.ai.gridgm, self.ai.tactictm
	local here = grid:RawPosToIndex(x, z)
	if not here then
		return
	end
	local X, Z = grid:IndexToGrid(here)
	local R = math.ceil(range / grid.gridSize)
	for cellX = math.max(1, X - R), math.min(grid.gridSideX, X + R) do
		for cellZ = math.max(1, Z - R), math.min(grid.gridSideZ, Z + R) do
			local i = grid:GridToIndex(cellX, cellZ)
			local POS = grid.CELLS[i].POS
			local may = anywhere or tactictm:MayWork(POS.x, POS.z)
			if (POS.x - x) ^ 2 + (POS.z - z) ^ 2 <= range * range and may then
				self:addCell(i, fromSection(grid, i, CELLS, count), anywhere)
			end
		end
	end
end

function StaticTM:candidates(longest) --the candidate cells in VOTE_CELLS, VOTE_D (see the top)
	local D, LIST, ALONG = self.VOTE_D, self.VOTE_CELLS, self.VOTE_ALONG
	for n = #LIST, 1, -1 do
		D[LIST[n]], ALONG[LIST[n]], LIST[n] = nil, nil, nil
	end
	local grid, tactictm = self.ai.gridgm, self.ai.tactictm
	local CELLS, count = tactictm:LineCells()
	if self.voteMexX then --a tower asked at a place: the cells from which it covers it
		self:addReaching(self.voteMexX, self.voteMexZ, longest, CELLS, count, true)
		return
	end
	local cells = longest / grid.gridSize
	local reach = math.floor(cells)
	for n = 1, count do
		local X, Z = grid:IndexToGrid(CELLS[n])
		for cellX = math.max(1, X - reach), math.min(grid.gridSideX, X + reach) do
			for cellZ = math.max(1, Z - reach), math.min(grid.gridSideZ, Z + reach) do
				local d = math.sqrt((cellX - X) ^ 2 + (cellZ - Z) ^ 2)
				local i = grid:GridToIndex(cellX, cellZ)
				local POS = grid.CELLS[i].POS
				if d <= cells and tactictm:InLane(POS.x, POS.z) then
					self:addCell(i, d, true)
				end
			end
		end
	end
	local BREACH = self.BREACH
	for k = 1, BREACH.count do
		self:addReaching(BREACH.X[k], BREACH.Z[k], longest, CELLS, count)
	end
	local CHOKES = self.CHOKES
	for k = 1, CHOKES.count do
		self:addReaching(CHOKES.X[k], CHOKES.Z[k], longest, CELLS, count)
	end
end

-- the balance (order 46)

local reachPart = ControlAM.ReachPart
StaticTM.ReachPart = reachPart

function StaticTM:balanceAt(x, z) --the balance at x, z (see the top)
	local foes, ours = self.ai.controlam:MetalAt(x, z, "seen")
	if foes <= 0 then
		return 0
	end
	return ours > 0 and foes / ours or math.huge
end

-- the vote

--the cells of our section of the line not covered with traffic in TREAD_X, TREAD_Z, TREAD_V (see the top, tread)
function StaticTM:treadCells()
	local staticam, grid, XS, ZS, VS = self.ai.staticam, self.ai.gridgm, self.TREAD_X, self.TREAD_Z, self.TREAD_V
	local CELLS, cells = self.ai.tactictm:LineCells()
	local count, most, open, all = 0, 0, 0, 0
	for n = 1, cells do
		local POS = grid.CELLS[CELLS[n]].POS
		local metal = staticam:TrafficMetal(CELLS[n])
		all = all + metal
		if metal > 0 and not self.ai.alliesam:Covered(self.teamId, "G", POS.x, POS.z, true) then
			count = count + 1
			XS[count], ZS[count], VS[count] = POS.x, POS.z, metal
			most, open = math.max(most, metal), open + metal
		end
	end
	for k = 1, count do
		VS[k] = VS[k] / most
	end
	self.treadCount, self.treadNeed = count, all > 0 and open / all or 0
end

--wet: a torpedo launcher, that covers only what is in the water; as in the items below
function StaticTM:treadItem(x, z, range, wet) --the best share of the cells of treadCells a tower of range at x, z covers
	local best, XS, ZS, VS = 0, self.TREAD_X, self.TREAD_Z, self.TREAD_V
	for k = 1, self.treadCount do
		if (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range and (not wet or spGetGroundHeight(XS[k], ZS[k]) < 0) then
			best = math.max(best, VS[k])
		end
	end
	return best
end

--the extractors and geothermals of ours not covered and red in MEX_X, MEX_Z (see the top); how many
function StaticTM:redExtractors()
	local buildingstm, alliesam = self.ai.buildingstm, self.ai.alliesam
	local spots, count, red = buildingstm:SpotCount(), 0, 0
	for k = 1, spots + buildingstm:GeoCount() do
		local x, z ---@type number?, number?
		if k <= spots then
			x, z = buildingstm:Extractor(k)
		else
			x, z = buildingstm:Geo(k - spots)
		end
		if x and self:isRed(x, z) then
			red = red + 1
			if not alliesam:Covered(self.teamId, "G", x, z) then
				count = count + 1
				self.MEX_X[count], self.MEX_Z[count] = x, z
			end
		end
	end
	self.mexCount, self.mexNeed = count, red > 0 and count / red or 0
	return count
end

--the towers of ours, built, under way or that another builder of ours (not builderID) goes to make, as TowerRoom, in
--OWN_X, OWN_Z, OWN_DEF
function StaticTM:ownTowers(builderID)
	local XS, ZS, DEFIDS, count = self.OWN_X, self.OWN_Z, self.OWN_DEF, 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		if CARD.x then
			count = count + 1
			XS[count], ZS[count], DEFIDS[count] = CARD.x, CARD.z, CARD.UNIT.defId
		end
	end
	for _, other in ipairs(self.ai.builderstm.LIST) do
		if other.id ~= builderID and Toolbox.TowerPromised(other) then
			count = count + 1
			XS[count], ZS[count], DEFIDS[count] = other.x, other.z, other.defID
		end
	end
	self.ownCount = count
end

--how far from the closest tower of the same type (ownTowers): 0 under TOWER_APART, its part of the range, 1 from the
--range up and with none (order 96, pandaro)
function StaticTM:apartItem(x, z, defID, range)
	local least, XS, ZS, DEFIDS = range * range, self.OWN_X, self.OWN_Z, self.OWN_DEF
	for k = 1, self.ownCount do
		if DEFIDS[k] == defID then
			least = math.min(least, (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2)
		end
	end
	local distance = math.sqrt(least)
	return distance >= self.TOWER_APART and distance / range or 0
end

function StaticTM:isRed(x, z) --a bot of the enemy comes to x, z (StaticAM:Reached)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	return i ~= nil and self.ai.staticam:Reached(i)
end

function StaticTM:mexItem(x, z, range, wet) --1 if a tower of range at x, z covers one of redExtractors
	local XS, ZS = self.MEX_X, self.MEX_Z
	for k = 1, self.mexCount do
		if (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range and (not wet or spGetGroundHeight(XS[k], ZS[k]) < 0) then
			return 1
		end
	end
	return 0
end

function StaticTM:breachItem(x, z, range, wet) --1 if a tower of range at x, z covers a cell of the open breach
	local XS, ZS = self.BREACH.X, self.BREACH.Z
	for k = 1, self.BREACH.count do
		if (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range and (not wet or spGetGroundHeight(XS[k], ZS[k]) < 0) then
			return 1
		end
	end
	return 0
end

--the best part of the width of a choke not covered that a tower of range covers, times the narrowest width over its
--width (order 83, see the top)
function StaticTM:chokeItem(x, z, range, wet)
	local CHOKES = self.CHOKES
	local best, XS, ZS, WS, narrowest = 0, CHOKES.X, CHOKES.Z, CHOKES.W, math.huge
	for k = 1, CHOKES.count do
		narrowest = math.min(narrowest, WS[k])
	end
	for k = 1, CHOKES.count do
		if (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range and (not wet or spGetGroundHeight(XS[k], ZS[k]) < 0) then
			best = math.max(best, narrowest / WS[k] * math.min(2 * range / WS[k], 1))
		end
	end
	return best
end

function StaticTM:fortMetal(x, z) --the metal of the towers of the ground of ours finished that may fire at x, z
	local metal = 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		if CARD.x and CARD.finished then
			metal = metal
				+ CARD.UNIT.metalCost
					* reachPart(Toolbox.GuardRange(CARD.UNIT), (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2)
		end
	end
	return metal
end

--1 if a nano turret of ours finished covers x, z (within its build distance), else 0 (order 51)
function StaticTM:nanoItem(x, z)
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "nano")) do
		local reach = CARD.UNIT.buildDistance or 0
		if CARD.x and CARD.finished and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach * reach then
			return 1
		end
	end
	return 0
end

--of two as voted: the cheaper (order 96, pandaro), then the closer to the builder, then the lowest IDs, of the tower and
--of the cell
local function better(A, B)
	if A.cost ~= B.cost then
		return A.cost < B.cost
	elseif A.distance ~= B.distance then
		return A.distance < B.distance
	elseif A.defID ~= B.defID then
		return A.defID < B.defID
	end
	return A.i < B.i
end
StaticTM.Better = better

--how close: 1 at 0, 0 at the metre far, the farthest place voted, and past it; 1 with a metre of 0 (order 96, pandaro)
local function nearItem(distance, far)
	if distance > far then
		return 0
	end
	return far > 0 and 1 - distance / far or 1
end
StaticTM.NearItem = nearItem

--from the centre of the closest group of the enemies of the ground known to x, z, whatever it carries; nil with none
function StaticTM:enemyAway(x, z)
	local BLOB, squared = self.ai.enemyam:ClosestBlob("G", x, z)
	return BLOB and math.sqrt(squared)
end

--the candidates of this vote may be past the line (voteFree): of a tower asked at a place (order 96), and of the commander
--that follows a push (order 64)
function StaticTM:lookFree(builder)
	self.voteFree = self.voteMexX ~= nil or builder.isCommander and self.ai.commandertm:Pushing(builder.id)
end

function StaticTM.PostOf(builder) --the post of who builds, for the lines
	return builder.isCommander and "commander" or builder.post or "helper"
end

--the vote of every candidate (see the top), in VOTES the best first; only defID if given, else the classes of a static,
--every one of TowerClasses of the ground it makes but the light (order 96, pandaro). How many: 0 at once with no tower to
--vote, and then no cell is counted in voteStrong
function StaticTM:Vote(builder, onlyDefID)
	self.voteCount, self.voteStrong, self.voteLight, self.voteStatic = 0, 0, false, false
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	local here = builderX and self.ai.gridgm:RawPosToIndex(builderX, builderZ)
	if not here then
		return 0
	end
	local ALL, DEFS = self:byCost(builder.UNIT, "G"), self.ai.armygm.DEFS
	local longest, BLOCKED, BIG, SPECIAL = 0, self.VOTE_BLOCKED, self.VOTE_BIG, self.VOTE_SPECIAL
	local FACTION = FactionLists[builder.UNIT.side] ---@type FactionList?
	local blocked = self:heavyBlocked() --no heavy one
	for _, defID in ipairs(ALL) do --the cheapest first
		local out = onlyDefID and defID ~= onlyDefID or not onlyDefID and self:classOf(defID) == "light" --order 96
		local heavy = self:classOf(defID) == "heavy"
		BLOCKED[defID] = out or heavy and (blocked or not self:held(DEFS[defID]))
		longest = BLOCKED[defID] and longest or math.max(longest, Toolbox.GuardRange(DEFS[defID]))
		BIG[defID] = self:towerNeed(builder, defID) >= self.BIG_NEED
		SPECIAL[defID] = FACTION ~= nil and DEFS[defID].name == FACTION.special
	end
	if longest == 0 then
		return 0
	end
	self.BREACH = self.ai.staticam:OpenBreach(self.teamId)
	self.CHOKES = self.ai.staticam:OpenChokes(self.teamId)
	self:treadCells()
	self:redExtractors()
	self:ownTowers(builder.id)
	self:lookFree(builder)
	self:candidates(longest)
	local grid = self.ai.gridgm
	local VOTES, count, FORT, fortMost = self.VOTES, 0, self.VOTE_FORT, 0
	local BX, BZ = grid:IndexToGrid(here)
	for _, i in ipairs(self.VOTE_CELLS) do
		local POS = grid.CELLS[i].POS
		FORT[i] = self:fortMetal(POS.x, POS.z)
		fortMost = math.max(fortMost, FORT[i])
	end
	local controlam = self.ai.controlam
	local bold = controlam:BoldNow(self.teamId)
	self.voteBold = bold
	local lineFar, nearFar, awayFar = 0, 0, 0
	local vetoCell, vetoP = nil, -1 ---@type integer?, number the cell left the most toward the enemy (towerVeto)
	for _, i in ipairs(self.VOTE_CELLS) do
		local POS = grid.CELLS[i].POS
		local ratio = self:balanceAt(POS.x, POS.z) ---@type number?
		if ratio > BALANCE_TOP then
			self.voteStrong = self.voteStrong + 1
			ratio = nil
			local p = controlam:Advance(i) or 0
			if p > vetoP then
				vetoCell, vetoP = i, p
			end
		end
		local p = controlam:Advance(i)
		local X, Z = grid:IndexToGrid(i)
		local fromLine = self.VOTE_D[i] * grid.gridSize
		local fromBuilder = math.sqrt((X - BX) ^ 2 + (Z - BZ) ^ 2) * grid.gridSize
		local middle, nano = StaticTM.MiddleBold(p, bold), self:nanoItem(POS.x, POS.z)
		local away = ratio and self:enemyAway(POS.x, POS.z) ---@type number?
		local distance = (POS.x - builderX) ^ 2 + (POS.z - builderZ) ^ 2
		local inWater = ratio and spGetGroundHeight(POS.x, POS.z) < 0
		for _, landID in ipairs(ALL) do
			if ratio and not BLOCKED[landID] and (ratio < BALANCE_BIG or not BIG[landID] or SPECIAL[landID]) then
				local defID = inWater and self.ai.builderstm:DefAt(builder, landID, POS.x, POS.z) or landID
				local UNIT = DEFS[defID]
				local range, wet = Toolbox.GuardRange(UNIT), (UNIT.RANGE.G or 0) <= 0
				count = count + 1
				nearFar, awayFar = math.max(nearFar, fromBuilder), math.max(awayFar, away or 0)
				if self.VOTE_ALONG[i] and fromLine < math.huge then
					lineFar = math.max(lineFar, fromLine)
				end
				local V = VOTES[count] or {}
				VOTES[count] = V
				V.i, V.defID, V.cost, V.distance = i, defID, UNIT.metalCost, distance
				V.fromLine, V.fromBuilder, V.fromEnemy = fromLine, fromBuilder, away
				V.middle, V.balance, V.nano = middle, ratio, nano
				V.breach, V.choke = self:breachItem(POS.x, POS.z, range, wet), self:chokeItem(POS.x, POS.z, range, wet)
				V.fort = fortMost > 0 and FORT[i] / fortMost or 0
				V.tread = self:treadItem(POS.x, POS.z, range, wet)
				V.mex = self:mexItem(POS.x, POS.z, range, wet)
				V.apart = self:apartItem(POS.x, POS.z, defID, range)
			end
		end
	end
	self.lineFar, self.nearFar, self.awayFar = lineFar, nearFar, awayFar
	for n = 1, count do --the items over a metre, and the vote
		local V = VOTES[n]
		V.line, V.near = nearItem(V.fromLine, lineFar), nearItem(V.fromBuilder, nearFar)
		V.away = V.fromEnemy and awayFar > 0 and V.fromEnemy / awayFar or 1
		V.vote = V.line + V.breach + V.choke + V.middle + V.fort + V.near + V.nano + V.tread + V.mex + V.apart + V.away
		V.score = V.vote
	end
	Utility.Sort(VOTES, count, better)
	self.voteCount = count
	if vetoCell and DebugGM.BLACKBOX then
		self:towerVeto(builder, vetoCell, vetoP)
	end
	return count
end

--how close the cell is to the middle for the vote (order 73, pandaro): 2 p up to p = 0.5, beyond it 1 - (2 p - 1) * (1 -
--bold): bold 0 falls to 0 at their base, bold 1 stays at 1, 0.5 is 0.5 there; 0 without p (ControlAM:Advance)
function StaticTM.MiddleBold(p, bold)
	if not p then
		return 0
	elseif p <= 0.5 then
		return 2 * p
	end
	return 1 - (2 * p - 1) * (1 - bold)
end

--order 72 (pandaro: do the towers not go forward? the black box only): a Vote that left cells by the balance
--(BALANCE_TOP): "[SGO bb] <frame> <team> towerveto unit=12 post=static cells=3 voted=14 cell=812 p=0.62
--balance=1.80 enemy=900 ours=500 bold=0.48 mex=0.50 advantage=0.40 area=0.30 cover=0.60 tech=0.00": the
--builder and its post, the cells left and the ones voted; of the one left the most toward the enemy its cell, p (its
--length on foot from us over the sum with the one from them: ControlAM:Advance), the balance and the metal that may
--fire there, theirs and ours (ControlAM:MetalAt); the boldness of the team as the line boldness, of the last signals of
--ControlAM (BoldOf)
function StaticTM:towerVeto(builder, cell, p)
	local POS = self.ai.gridgm.CELLS[cell].POS
	local controlam = self.ai.controlam
	local foes, ours = controlam:MetalAt(POS.x, POS.z, "seen")
	local B = controlam:BoldOf(self.teamId)
	local bold = string.format(
		"%.2f mex=%.2f advantage=%.2f area=%.2f cover=%.2f tech=%.2f",
		controlam:BoldNow(self.teamId),
		B.mex,
		B.advantage,
		B.area,
		B.cover,
		B.tech
	)
	local text = "unit=%d post=%s cells=%d voted=%d cell=%d p=%.2f balance=%.2f enemy=%d ours=%d bold=%s"
	local post = StaticTM.PostOf(builder)
	local balance = ours > 0 and foes / ours or 99
	local line = string.format(
		text,
		builder.id,
		post,
		self.voteStrong,
		#self.VOTE_CELLS - self.voteStrong,
		cell,
		p,
		balance,
		foes,
		ours,
		bold
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "towerveto", line)
end

--"[SGO bb] <frame> <team> towervote def=armbeamer class=medium cell=812 line=1.00 breach=1 choke=0.40 middle=0.85
--fort=0.00 near=1.00 nano=1 tread=0.50 balance=0.30 mex=1 apart=1.00 away=0.80 post=static vote=7.55 urgent=true
--second=armhlt:813:6.10 bold=0.45 tie=- line_far=430 near_far=900 away_far=2100" (second: the next pair of another cell
--or tower, - if none; urgent=breach: only of the breach; tie=armbeamer>armhlt: the first two as voted in the same cell,
--and who wins, - if not; the three last the metres of line, near and away, 0 with no enemy group)
function StaticTM:voteLine(n, count, urgent, builder)
	if not DebugGM.BLACKBOX then
		return
	elseif self.voteLight then
		return self:lightChosen(n, count, urgent, builder)
	elseif self.voteStatic then
		return self:staticChosen(n, count, urgent, builder)
	end
	local post = StaticTM.PostOf(builder)
	self.ai.forecasttm:SmallVote(n, count, post, spGetGameFrame())
	local DEFS, V = self.ai.armygm.DEFS, self.VOTES[n]
	local SECOND = self.VOTES[n == 1 and 2 or 1]
	local second, tie = "-", "-"
	if count >= 2 then
		second = string.format("%s:%d:%.2f", DEFS[SECOND.defID].name, SECOND.i, SECOND.vote)
		local FIRST, OTHER = self.VOTES[1], self.VOTES[2]
		if FIRST.vote == OTHER.vote and FIRST.i == OTHER.i then
			tie = DEFS[FIRST.defID].name .. ">" .. DEFS[OTHER.defID].name
		end
	end
	local text = "def=%s class=%s cell=%d line=%.2f breach=%d choke=%.2f middle=%.2f fort=%.2f near=%.2f nano=%d tread=%.2f"
		.. " balance=%.2f mex=%d apart=%.2f away=%.2f post=%s vote=%.2f urgent=%s second=%s bold=%.2f tie=%s"
		.. " line_far=%d near_far=%d away_far=%d"
	DebugGM.BB(
		spGetGameFrame(),
		self.teamId,
		"towervote",
		string.format(
			text,
			DEFS[V.defID].name,
			self:classOf(V.defID) or "-",
			V.i,
			V.line,
			V.breach,
			V.choke,
			V.middle,
			V.fort,
			V.near,
			V.nano,
			V.tread,
			V.balance,
			V.mex,
			V.apart,
			V.away,
			post,
			V.vote,
			tostring(urgent),
			second,
			self.voteBold,
			tie,
			self.lineFar,
			self.nearFar,
			self.awayFar
		)
	)
end

--"[SGO bb] <frame> <team> towerlook path=1 breach=4 chokes=3 open=2" a minute: a path of StaticAM to the base, the cells
--of the open breach (0 if closed), the chokes of the land in our lane and the ones not covered. With it the line
--"[SGO bb] <frame> <team> towertry calls=12 made=3 strong=2 reach=4 unsafe=2 room=5 noplace=1 tower=1
--mobile=0 road=1 vote_ms=8.1 safe_ms=3.0 place_ms=5.2 max_ms=2.4 static_calls=4 static_ms=5.0": the sums of LineTower in the minute, then zero
--(order 45; strong by cell, order 46); tower, mobile and road say why unsafe, and make it; then the milliseconds in the
--vote, in the roads and in the places, and of the longest call; the calls of StaticVote and their milliseconds, in vote_ms too
function StaticTM:lookLine(frame)
	if not DebugGM.BLACKBOX or frame < self.lookFrame + Toolbox.MINUTE then
		return
	end
	self.lookFrame = frame
	local BREACH = self.ai.staticam:OpenBreach(self.teamId)
	local CHOKES = self.ai.staticam:OpenChokes(self.teamId)
	local text = string.format(
		"path=%d breach=%d chokes=%d open=%d",
		BREACH.free and 1 or 0,
		BREACH.count,
		CHOKES.inLane,
		CHOKES.count
	)
	DebugGM.BB(frame, self.teamId, "towerlook", text)
	local TRY = self.TOWER_TRY
	text = string.format(
		"calls=%d made=%d strong=%d reach=%d unsafe=%d room=%d noplace=%d tower=%d mobile=%d road=%d"
			.. " vote_ms=%.1f safe_ms=%.1f place_ms=%.1f max_ms=%.1f static_calls=%d static_ms=%.1f",
		TRY.calls,
		TRY.made,
		TRY.strong,
		TRY.reach,
		TRY.unsafe,
		TRY.room,
		TRY.noplace,
		TRY.tower,
		TRY.mobile,
		TRY.road,
		TRY.voteMs,
		TRY.safeMs,
		TRY.placeMs,
		TRY.maxMs,
		TRY.staticCalls,
		TRY.staticMs
	)
	DebugGM.BB(frame, self.teamId, "towertry", text)
	for key in pairs(TRY) do
		TRY[key] = 0
	end
end
