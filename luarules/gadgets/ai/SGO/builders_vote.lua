shard_include("utility")

--the towers of the ground of the line by a vote (order 44, pandaro): every pair of a cell and a tower gets a vote, and
--the best is made.
--The home (order 57, pandaro: first the home): while the hole of StaticAM (static_home.lua) has cells in our lane, the
--only tower is the light laser tower of the faction (the first metal not in big towers), the candidates only the cells
--from which it covers a cell of the hole, the item home the cells of the hole it covers over all of them in our lane
--(W_HOME), and the first is the one that covers the most of the hole, of two as many the one with the best vote. The
--statics and the commander make it first (homeJob); when the home opens again the builder closest to every entrance in
--our lane, but the eco and the fled ones, goes to close it (homeTurn).
--One vote (order 57, pandaro): two items more, mex and last. mex: the extractors and geothermals of ours not covered
--(PlacementTM:groundCovered) and red (StaticAM:Reached: a bot of the enemy comes there) that the tower covers, over the
--most of the pairs voted. last: the open ways the tower closes (the free paths of the open breach, one a road, closed if
--it covers a cell of it; the open chokes, closed if it covers their whole width) over the open ways of our lane: one of
--twenty is worth little, one of two much. A choke counts only while open: a cell of it reached (StaticAM:Reached), so
--one closed farther on does not count. The tower of an extractor (mexTower, in place of the group tower of order 53)
--is voted too, only the LLT and only the cells from which it covers the extractor. Methods of BuildersTM (builders_tm.lua), for the statics and the commander (frontTower) and the
--defence of the ground (tryDefence: voteCell).
--The candidates, made again when a builder asks: the cells of our lane (BuildingsTM:InLane) within the longest range of
--the towers of the builder from our section of the line (BuildingsTM:LineCells), behind or ahead (order 50); and the
--cells where the team may work
--(BuildingsTM:MayWork) from which a tower closes a breach or covers a choke. For every cell every tower of the ground of
--level 1 the builder makes (CompositionTM:byCost), but a big one while another is under way (bigBlocked).
--vote = line + breach + choke + middle + fort + near + nano + tread, every item from 0 to 1 times its weight, none a veto:
--line (order 50, pandaro): 1 - the distance from the section / the range of the tower voted, at least 0: 1 on the
--line, 0.5 at half its range; breach: 1 if the tower from the cell covers a cell of the
--open breach; choke: of the chokes of the land with their neck in our lane that no tower of the alliance covers, the
--best part of the width the tower covers, 2 * range / width up to 1, if the neck is in range; middle:
--BuildingsTM:Middle; fort (order 49, where we fortified): the metal of the towers of the ground of ours finished that
--may fire at the centre of the cell (fortMetal) over the most of the candidate cells, 0 if that is 0; near: as the
--line, of the distance from the cell of the builder (order 46: no crossing of the lane between two towers); nano
--(order 51, pandaro): 1 if a nano turret of ours finished covers the centre of the cell (within its build distance),
--else 0, two or more 1 too (nanoItem); tread (order 54, pandaro: where the enemy was seen passing helps to close): of
--the cells of our section of the line not covered (coveredAt), the traffic in metal of StaticAM (TrafficMetal: the
--armed enemies seen entering, halved in 5 minutes, and the hits taken there) over the most of those cells, the best of
--the ones the tower covers from the cell; 0 with no traffic. The distances by cells, of their centres.
--The breach (order 54, pandaro: the bases must never be reached at cost 0): the free paths of StaticAM from the entries
--to the bases of every team of the alliance (FreePath: no cell covered out of the bases), in their part out of the bases
--(StaticAM:InBases) and in our lane; a path with a cell of that part covered now (coveredAt: a tower promised since)
--is closed. The cells of the open breach are the ones of those parts. Of two as voted (order 46) first the towers the
--income holds (metal income at least cost * TOWER_INCOME), the dearer first; then the others, the cheaper first; then the
--cell closer to the builder.
--Who may fire there (order 50, pandaro, in place of BALANCE_REACH): a unit or a tower is worth its whole metal at a point
--within its range on the ground, then less in a straight line, to 0 at its range times REACH_FADE (reachPart). The
--balance of a cell (order 46, pandaro): the metal of the enemies that may fire at its centre, the mobile ones of the
--ground known (EnemyAM, the dots of the radar too, as in PlacementTM:Outweighs, with the range ThreatAM.UNKNOWN_RANGE)
--and the known enemy towers of the ground, over ours (the army of the ground of the alliance, finished, and its towers
--of the ground finished; balanceParts); 0 with no enemy, huge with enemies and none of ours. Under
--BALANCE_BIG every tower; up to BALANCE_TOP the special one of the side (FactionLists) and the light ones (not big,
--builders_big.lua); over it none: the cell is left, and only that cell (order 46, rapporto-solo-cella: the cells
--farther toward the enemy than it are voted as the others)

local W_LINE = 1 --@tune 0 8
local W_BREACH = 2 --@tune 0 8
local W_CHOKE = 1 --@tune 0 8
local W_MIDDLE = 1 --@tune 0 8
local W_FORT = 1 --@tune 0 8
local W_NEAR = 1 --@tune 0 8
local W_NANO = 1 --@tune 0 8
local W_TREAD = 1 --@tune 0 8
local W_HOME = 1 --@tune 0 8
local W_MEX = 1 --@tune 0 8
local W_LAST = 1 --@tune 0 8
--the income holds a tower if the metal income is at least this part of its metal cost (order 39, pandaro): a light one
--of 85 asks 4.25, an armhlt of 440 asks 22 (order 46: only for two as voted)
local TOWER_INCOME = 1 / 20 --@tune 0.02 0.1
local REACH_FADE = 2 --@tune 1 3 pandaro: a unit may fire at a point up to its range on the ground times this
local BALANCE_BIG = 0.5 --@tune 0.25 1 the balance from which the big towers are left, but the special one
local BALANCE_TOP = 1 --the balance over which no tower
local MINUTE = 1800 --frames between two lines towerlook
local UNFINISHED_KEY = "UNFINISHED" --the key of AlliesAM of the units being built
BuildersTM.TOWER_INCOME = TOWER_INCOME

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame

function BuildersTM:initVote() --tables used again by every vote
	self.VOTE_D = {} ---@type table<integer, number?> candidate cell -> cells from the section
	self.VOTE_CELLS = {} ---@type integer[] the candidate cells
	self.VOTES = {} ---@type table[] the pairs voted, the best first: i, defID, score, cost, distance, the items
	self.voteCount = 0 ---@type integer
	self.BREACH_X, self.BREACH_Z = {}, {} ---@type number[], number[] the centres of the cells of the open breach
	self.breachCount = 0 ---@type integer
	self.breachPath = false ---@type boolean StaticAM gave a free path to a base of the alliance
	self.BREACH_SEEN = {} ---@type table<integer, boolean?> the cells of the open breach
	self.CHOKE_X, self.CHOKE_Z, self.CHOKE_W = {}, {}, {} ---@type number[], number[], number[] the chokes not covered
	self.chokeCount, self.chokesInLane = 0, 0 ---@type integer, integer not covered, and all of our lane
	self.VOTE_LEFT = {} ---@type table<integer, boolean?> the cells left by the last frontTower
	self.VOTE_BLOCKED, self.VOTE_BIG = {}, {} ---@type table<integer, boolean>, table<integer, boolean> by tower, of a Vote
	self.lookFrame = 0 ---@type integer the frame of the last line towerlook
	--the sums of the calls of frontTower since the last line towertry, with the black box (order 45)
	--strong (order 46): the cells left by the balance
	self.TOWER_TRY = { calls = 0, made = 0, strong = 0, reach = 0, unsafe = 0, room = 0, noplace = 0 } ---@type table<string, integer>
	self.voteStrong = 0 ---@type integer the cells left by the balance at the last Vote
	self.VOTE_SPECIAL = {} ---@type table<integer, boolean> by tower, of a Vote
	self.VOTE_FORT = {} ---@type table<integer, number> cell -> the metal of fortMetal, of a Vote
	--x, z, metal and range on the ground of the units of the balance, ours and the enemy ones, read again at every Vote
	self.OURS_X, self.OURS_Z, self.OURS_M, self.OURS_R = {}, {}, {}, {} ---@type number[], number[], number[], number[]
	self.FOES_X, self.FOES_Z, self.FOES_M, self.FOES_R = {}, {}, {}, {} ---@type number[], number[], number[], number[]
	self.oursCount, self.foesCount = 0, 0 ---@type integer, integer
	--the cells of the section not covered with traffic: centre and share of the most (order 54, treadCells)
	self.TREAD_X, self.TREAD_Z, self.TREAD_V = {}, {}, {} ---@type number[], number[], number[]
	self.treadCount = 0 ---@type integer
	self.HOME_X, self.HOME_Z = {}, {} ---@type number[], number[] the centres of the cells of the hole in our lane
	self.homeCount = 0 ---@type integer
	self.BREACH_P = {} ---@type integer[] the free path of every cell of the open breach (last)
	self.breachPaths = 0 ---@type integer the open free paths
	self.PATH_HIT = {} ---@type integer[] free path -> the stamp of the last pair that covers it (lastItem)
	self.hitStamp = 0 ---@type integer
	self.MEX_X, self.MEX_Z = {}, {} ---@type number[], number[] the extractors and geothermals not covered and red (mexItem)
	self.mexCount = 0 ---@type integer
	self.voteMexX, self.voteMexZ = nil, nil ---@type number?, number? the extractor of the tower voted (mexTower)
	self.votePush = false ---@type boolean the tower voted is of the push: the home not first (mexTower)
end

-- what is covered

--x, z is covered by a tower of the ground of the alliance, built or under way (AlliesAM:TeamCovers), or by one that a
--builder of ours goes to make
function BuildersTM:coveredAt(x, z)
	local alliesam, DEFS = self.ai.alliesam, self.ai.armygm.DEFS
	for _, team in ipairs(alliesam.TEAMS) do
		if alliesam:TeamCovers(team, "G", x, z) then
			return true
		end
	end
	for _, other in ipairs(self.LIST) do
		local range = other.job == "defence" and not other.buildingID and other.x and DEFS[other.defID].RANGE.G or 0
		if range > 0 and (other.x - x) ^ 2 + (other.z - z) ^ 2 <= range * range then
			return true
		end
	end
	return false
end

--the open breach in BREACH_X, BREACH_Z (see the top): how many cells, 0 if it is closed or there is no free path
function BuildersTM:openBreach()
	self.breachCount, self.breachPath, self.breachPaths = 0, false, 0
	local staticam, SEEN = self.ai.staticam, self.BREACH_SEEN
	for i in pairs(SEEN) do
		SEEN[i] = nil
	end
	for _, TARGET in ipairs(staticam:Targets()) do
		local CELLS = TARGET.kind == "base" and staticam:FreePath(TARGET.INDEX)
		if CELLS then
			self.breachPath = true
			self:breachPart(CELLS)
		end
	end
	return self.breachCount
end

--the part of a free path out of the bases and in our lane in BREACH_X, BREACH_Z, each cell once; none if a cell of it
--is covered now
function BuildersTM:breachPart(CELLS)
	local staticam, buildingstm, grid, SEEN = self.ai.staticam, self.ai.buildingstm, self.ai.gridgm, self.BREACH_SEEN
	local XS, ZS, first, count = self.BREACH_X, self.BREACH_Z, self.breachCount, self.breachCount
	local path = self.breachPaths + 1
	for _, i in ipairs(CELLS) do
		local POS = grid.CELLS[i].POS
		if not staticam:InBases(POS.x, POS.z) and buildingstm:InLane(POS.x, POS.z) then
			if self:coveredAt(POS.x, POS.z) then
				for n = first + 1, count do
					SEEN[grid:RawPosToIndex(XS[n], ZS[n])] = nil
				end
				return
			end
			if not SEEN[i] then
				SEEN[i] = true
				count = count + 1
				XS[count], ZS[count], self.BREACH_P[count] = POS.x, POS.z, path
			end
		end
	end
	self.breachPaths = count > first and path or self.breachPaths
	self.breachCount = count
end

--the chokes of the land with their neck in our lane, the ones not covered (coveredAt) and open (order 57: its cell
--reached, StaticAM:Reached) in CHOKE_X, CHOKE_Z, CHOKE_W
function BuildersTM:laneChokes()
	self.chokeCount, self.chokesInLane = 0, 0
	local zonesgm, buildingstm = self.ai.zonesgm, self.ai.buildingstm ---@type table?, table
	if not zonesgm then
		return
	end
	for _, CHOKE in ipairs(zonesgm:Chokes()) do
		local ZONE = zonesgm:Zone(CHOKE.a)
		if ZONE and ZONE.kind == "land" and buildingstm:InLane(CHOKE.x, CHOKE.z) then
			self.chokesInLane = self.chokesInLane + 1
			local i = self.ai.gridgm:RawPosToIndex(CHOKE.x, CHOKE.z)
			if i and self.ai.staticam:Reached(i) and not self:coveredAt(CHOKE.x, CHOKE.z) then
				local n = self.chokeCount + 1
				self.CHOKE_X[n], self.CHOKE_Z[n], self.CHOKE_W[n] = CHOKE.x, CHOKE.z, math.max(CHOKE.width, 1)
				self.chokeCount = n
			end
		end
	end
end

-- the candidates

function BuildersTM:addCell(i, d) --a candidate cell, d cells from the section (the least of two)
	local D = self.VOTE_D
	if not D[i] then
		self.VOTE_CELLS[#self.VOTE_CELLS + 1] = i
		D[i] = d
	elseif d < D[i] then
		D[i] = d
	end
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
function BuildersTM:addReaching(x, z, range, CELLS, count, anywhere)
	local grid, buildingstm = self.ai.gridgm, self.ai.buildingstm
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
			local may = anywhere or buildingstm:MayWork(POS.x, POS.z)
			if (POS.x - x) ^ 2 + (POS.z - z) ^ 2 <= range * range and may then
				self:addCell(i, fromSection(grid, i, CELLS, count))
			end
		end
	end
end

function BuildersTM:candidates(longest) --the candidate cells in VOTE_CELLS, VOTE_D (see the top)
	local D, LIST = self.VOTE_D, self.VOTE_CELLS
	for n = #LIST, 1, -1 do
		D[LIST[n]], LIST[n] = nil, nil
	end
	local grid, buildingstm = self.ai.gridgm, self.ai.buildingstm
	local CELLS, count = buildingstm:LineCells()
	if self.voteMexX then --the tower of an extractor: the cells from which it covers it
		self:addReaching(self.voteMexX, self.voteMexZ, longest, CELLS, count, true)
		return
	elseif self.homeCount > 0 then
		for k = 1, self.homeCount do
			self:addReaching(self.HOME_X[k], self.HOME_Z[k], longest, CELLS, count)
		end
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
				if d <= cells and buildingstm:InLane(POS.x, POS.z) then
					self:addCell(i, d)
				end
			end
		end
	end
	for k = 1, self.breachCount do
		self:addReaching(self.BREACH_X[k], self.BREACH_Z[k], longest, CELLS, count)
	end
	for k = 1, self.chokeCount do
		self:addReaching(self.CHOKE_X[k], self.CHOKE_Z[k], longest, CELLS, count)
	end
end

-- the balance (order 46)

--the part of its metal a unit of range on the ground may fire at a point distance squared from it (order 50,
--pandaro): 1 within its range, then less in a straight line to 0 at range * REACH_FADE; 0 with no range
local function reachPart(range, distance)
	local far = range * REACH_FADE
	if range <= 0 or distance >= far * far then
		return 0
	elseif distance <= range * range then
		return 1
	end
	return (far - math.sqrt(distance)) / (far - range)
end
BuildersTM.ReachPart = reachPart

--the units of the balance in OURS_* and FOES_*: the mobile enemies of the ground known with a weapon on the ground, or
--dots not of the air (range ThreatAM.UNKNOWN_RANGE), and the known enemy towers of the ground (order 50); the army of the
--ground of the alliance finished (mobile, armed on the ground, not builders) and its towers of the ground finished
function BuildersTM:balanceUnits()
	local enemyam, OX, OZ, OM, OR, ours = self.ai.enemyam, self.OURS_X, self.OURS_Z, self.OURS_M, self.OURS_R, 0
	local FX, FZ, FM, FR, foes = self.FOES_X, self.FOES_Z, self.FOES_M, self.FOES_R, 0
	for _, ENEMY in ipairs(enemyam.LIST) do
		local UNIT = ENEMY.UNIT
		local range = UNIT and UNIT.mtype ~= "air" and UNIT.RANGE.G or 0
		local ground = range > 0 and (not UNIT.isImmobile or UNIT.category == "turret")
		if ENEMY.x and (ground or not UNIT and ENEMY.layer ~= "A") then
			foes = foes + 1
			FX[foes], FZ[foes] = ENEMY.x, ENEMY.z
			FM[foes] = UNIT and UNIT.metalCost or enemyam:DotMetal(ENEMY)
			FR[foes] = UNIT and range or self.ai.threatam.UNKNOWN_RANGE
		end
	end
	for _, CARD in ipairs(self.ai.alliesam.ALL) do
		local UNIT, x, z = CARD.UNIT, nil, nil
		if CARD.finished and (UNIT.RANGE.G or 0) > 0 then
			if UNIT.isImmobile then
				if UNIT.category == "turret" then
					x, z = CARD.x, CARD.z
				end
			elseif not UNIT.isBuilder and UNIT.mtype ~= "air" then
				x, _, z = spGetUnitPosition(CARD.id)
			end
		end
		if x then
			ours = ours + 1
			OX[ours], OZ[ours], OM[ours], OR[ours] = x, z, UNIT.metalCost, UNIT.RANGE.G
		end
	end
	self.oursCount, self.foesCount = ours, foes
end

local function metalAt(XS, ZS, MS, RS, count, x, z) --the metal of the first count units that may fire at x, z
	local metal = 0
	for n = 1, count do
		metal = metal + MS[n] * reachPart(RS[n], (XS[n] - x) ^ 2 + (ZS[n] - z) ^ 2)
	end
	return metal
end

--who may fire at x, z (order 50): the metal of the enemies and of ours, of the units of balanceUnits (see the top)
function BuildersTM:balanceParts(x, z)
	local foes = metalAt(self.FOES_X, self.FOES_Z, self.FOES_M, self.FOES_R, self.foesCount, x, z)
	return foes, metalAt(self.OURS_X, self.OURS_Z, self.OURS_M, self.OURS_R, self.oursCount, x, z)
end

function BuildersTM:balanceAt(x, z) --the balance at x, z (see the top), of the units of balanceUnits
	local foes, ours = self:balanceParts(x, z)
	if foes <= 0 then
		return 0
	end
	return ours > 0 and foes / ours or math.huge
end

-- the vote

--the cells of our section of the line not covered with traffic in TREAD_X, TREAD_Z, TREAD_V (see the top, tread)
function BuildersTM:treadCells()
	local staticam, grid, XS, ZS, VS = self.ai.staticam, self.ai.gridgm, self.TREAD_X, self.TREAD_Z, self.TREAD_V
	local CELLS, cells = self.ai.buildingstm:LineCells()
	local count, most = 0, 0
	for n = 1, cells do
		local POS = grid.CELLS[CELLS[n]].POS
		local metal = staticam:TrafficMetal(CELLS[n])
		if metal > 0 and not self:coveredAt(POS.x, POS.z) then
			count = count + 1
			XS[count], ZS[count], VS[count] = POS.x, POS.z, metal
			most = math.max(most, metal)
		end
	end
	for k = 1, count do
		VS[k] = VS[k] / most
	end
	self.treadCount = count
end

function BuildersTM:treadItem(x, z, range) --the best share of the cells of treadCells a tower of range at x, z covers
	local best, XS, ZS, VS = 0, self.TREAD_X, self.TREAD_Z, self.TREAD_V
	for k = 1, self.treadCount do
		if (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range then
			best = math.max(best, VS[k])
		end
	end
	return best
end

--the cells of the hole of the home (StaticAM:Hole) in our lane in HOME_X, HOME_Z, of the entrance if given; how many. 0
--before the end of the opening
function BuildersTM:homeHole(entrance)
	local count = 0
	if self.ai.tactictm:OpeningOver() then
		local staticam, grid, buildingstm = self.ai.staticam, self.ai.gridgm, self.ai.buildingstm
		local LIST, cells = staticam:Hole()
		for n = 1, cells do
			local i = LIST[n]
			local POS = grid.CELLS[i].POS
			if buildingstm:InLane(POS.x, POS.z) and (not entrance or staticam:Entrance(i) == entrance) then
				count = count + 1
				self.HOME_X[count], self.HOME_Z[count] = POS.x, POS.z
			end
		end
	end
	self.homeCount = count
	return count
end

function BuildersTM:homeItem(x, z, range) --the part of the cells of homeHole a tower of range at x, z covers
	local covered, XS, ZS = 0, self.HOME_X, self.HOME_Z
	for k = 1, self.homeCount do
		if (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range then
			covered = covered + 1
		end
	end
	return self.homeCount > 0 and covered / self.homeCount or 0
end

--a tower on the hole of the home (see the top), of the entrance if given: true if taken, its need home. Not the eco, not
--a fled one
function BuildersTM:homeJob(builder, entrance)
	if builder.home or self:limitOf(builder) == "eco" then
		return false
	end
	self.homeEntrance = entrance
	local taken = self:homeHole(entrance) > 0 and self:frontTower(builder, false)
	self.homeEntrance = nil
	if taken then
		builder.need = "home"
	end
	return taken
end

--every turn after the opening: the home closed at the last turn and open now (pandaro), for every entrance with a cell
--in our lane the builder closest to it, but the eco and the fled ones, one an entrance, is called (homeCall): it leaves
--what it does, but a building of its own already started, and closes it at its next job (assign)
function BuildersTM:homeTurn()
	if not self.ai.tactictm:OpeningOver() then
		self.homeClosed = false
		return
	end
	local staticam = self.ai.staticam
	local open = staticam:HomeOpen()
	if open and self.homeClosed then
		for entrance = 1, staticam.entrances do
			local builder = self:homeHole(entrance) > 0 and self:closestToHome()
			if builder then
				builder.homeCall = entrance
				local started = builder.buildingID and builder.job ~= "assist" and builder.job ~= "follow"
				if not started then
					self:release(builder)
					builder:Wait()
				end
			end
		end
		self.homeCount = 0
	end
	self.homeClosed = not open
end

function BuildersTM:closestToHome() --the builder closest to a cell of homeHole that may be called (homeTurn); nil
	local best, least = nil, math.huge ---@type table?, number
	for _, builder in ipairs(self.LIST) do
		local x, _, z = spGetUnitPosition(builder.id)
		if x and builder.ready and not builder.home and not builder.homeCall and self:limitOf(builder) ~= "eco" then
			for k = 1, self.homeCount do
				local distance = (self.HOME_X[k] - x) ^ 2 + (self.HOME_Z[k] - z) ^ 2
				if distance < least then
					best, least = builder, distance
				end
			end
		end
	end
	return best
end

--the extractors and geothermals of ours not covered and red in MEX_X, MEX_Z (see the top); how many
function BuildersTM:redExtractors()
	local buildingstm, placementtm = self.ai.buildingstm, self.ai.placementtm
	local spots, count = buildingstm:SpotCount(), 0
	for k = 1, spots + buildingstm:GeoCount() do
		local x, z ---@type number?, number?
		if k <= spots then
			x, z = buildingstm:Extractor(k)
		else
			x, z = buildingstm:Geo(k - spots)
		end
		if x and self:isRed(x, z) and not placementtm:groundCovered(x, z) then
			count = count + 1
			self.MEX_X[count], self.MEX_Z[count] = x, z
		end
	end
	self.mexCount = count
	return count
end

function BuildersTM:isRed(x, z) --a bot of the enemy comes to x, z (StaticAM:Reached)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	return i ~= nil and self.ai.staticam:Reached(i)
end

function BuildersTM:mexCovered(x, z, range) --how many of redExtractors a tower of range at x, z covers
	local covered, XS, ZS = 0, self.MEX_X, self.MEX_Z
	for k = 1, self.mexCount do
		if (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range then
			covered = covered + 1
		end
	end
	return covered
end

--the open ways a tower of range at x, z closes over the open ways of our lane (see the top, last); 0 with none
function BuildersTM:lastItem(x, z, range)
	local open = self.breachPaths + self.chokeCount
	if open == 0 then
		return 0
	end
	self.hitStamp = self.hitStamp % Toolbox.MAX_VERSION + 1
	local stamp, HIT, closed = self.hitStamp, self.PATH_HIT, 0
	local XS, ZS, PS = self.BREACH_X, self.BREACH_Z, self.BREACH_P
	for k = 1, self.breachCount do
		if HIT[PS[k]] ~= stamp and (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range then
			HIT[PS[k]], closed = stamp, closed + 1
		end
	end
	XS, ZS = self.CHOKE_X, self.CHOKE_Z
	for k = 1, self.chokeCount do
		if 2 * range >= self.CHOKE_W[k] and (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range then
			closed = closed + 1
		end
	end
	return closed / open
end

function BuildersTM:breachItem(x, z, range) --1 if a tower of range at x, z covers a cell of the open breach
	local XS, ZS = self.BREACH_X, self.BREACH_Z
	for k = 1, self.breachCount do
		if (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range then
			return 1
		end
	end
	return 0
end

function BuildersTM:chokeItem(x, z, range) --the best part of the width of a choke not covered that a tower of range covers
	local best, XS, ZS, WS = 0, self.CHOKE_X, self.CHOKE_Z, self.CHOKE_W
	for k = 1, self.chokeCount do
		if (XS[k] - x) ^ 2 + (ZS[k] - z) ^ 2 <= range * range then
			best = math.max(best, math.min(2 * range / WS[k], 1))
		end
	end
	return best
end

function BuildersTM:fortMetal(x, z) --the metal of the towers of the ground of ours finished that may fire at x, z
	local metal = 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "turret")) do
		if CARD.x and CARD.finished then
			metal = metal + CARD.UNIT.metalCost * reachPart(CARD.UNIT.RANGE.G, (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2)
		end
	end
	return metal
end

--1 if a nano turret of ours finished covers x, z (within its build distance), else 0 (order 51)
function BuildersTM:nanoItem(x, z)
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "nano")) do
		local reach = CARD.UNIT.buildDistance or 0
		if CARD.x and CARD.finished and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach * reach then
			return 1
		end
	end
	return 0
end

--of two as voted: the ones the income holds first, the dearer first; then the others, the cheaper first; then the closer.
--Order 57: the score is the item home while the home is open, then the vote
local function better(A, B)
	if A.vote ~= B.vote then
		return A.vote > B.vote
	elseif A.holds ~= B.holds then
		return A.holds
	elseif A.cost ~= B.cost then
		return A.holds and A.cost > B.cost or not A.holds and A.cost < B.cost
	end
	return A.distance < B.distance
end

--the vote of every candidate (see the top), in VOTES the best first; only defID if given. How many
function BuildersTM:Vote(builder, onlyDefID)
	self.voteCount = 0
	local compositiontm = self.ai.compositiontm ---@type table?
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	local here = builderX and self.ai.gridgm:RawPosToIndex(builderX, builderZ)
	if not compositiontm or not here then
		return 0
	end
	local ALL, DEFS = compositiontm:byCost(builder.UNIT, "G").ALL, self.ai.armygm.DEFS
	local longest, BLOCKED, BIG, SPECIAL = 0, self.VOTE_BLOCKED, self.VOTE_BIG, self.VOTE_SPECIAL
	local FACTION = FactionLists[builder.UNIT.side] ---@type FactionList?
	local home = not self.votePush and self:homeHole(self.homeEntrance) > 0
	self.homeCount = home and self.homeCount or 0
	onlyDefID = home and self.DEFS.llt or onlyDefID
	for _, defID in ipairs(ALL) do
		longest = (not home or defID == onlyDefID) and math.max(longest, DEFS[defID].RANGE.G) or longest
		BLOCKED[defID] = onlyDefID and defID ~= onlyDefID or self:bigBlocked(builder, defID)
		BIG[defID] = self:towerNeed(builder, defID) >= self.BIG_NEED
		SPECIAL[defID] = FACTION ~= nil and DEFS[defID].name == FACTION.special
	end
	self:openBreach()
	self:laneChokes()
	self:treadCells()
	self:redExtractors()
	self:candidates(longest)
	local income, grid, buildingstm = self.ai.economytm:Now("metal", "income"), self.ai.gridgm, self.ai.buildingstm
	local VOTES, count, FORT, fortMost, mexMost = self.VOTES, 0, self.VOTE_FORT, 0, 0
	local BX, BZ = grid:IndexToGrid(here)
	for _, i in ipairs(self.VOTE_CELLS) do
		local POS = grid.CELLS[i].POS
		FORT[i] = self:fortMetal(POS.x, POS.z)
		fortMost = math.max(fortMost, FORT[i])
	end
	self:balanceUnits()
	self.voteStrong = 0
	for _, i in ipairs(self.VOTE_CELLS) do
		local POS = grid.CELLS[i].POS
		local ratio = self:balanceAt(POS.x, POS.z) ---@type number?
		if ratio > BALANCE_TOP then
			self.voteStrong = self.voteStrong + 1
			ratio = nil
		end
		local X, Z = grid:IndexToGrid(i)
		local fromLine = self.VOTE_D[i] * grid.gridSize
		local fromBuilder = math.sqrt((X - BX) ^ 2 + (Z - BZ) ^ 2) * grid.gridSize
		local middle, nano = buildingstm:Middle(i), self:nanoItem(POS.x, POS.z)
		local distance = (POS.x - builderX) ^ 2 + (POS.z - builderZ) ^ 2
		for _, defID in ipairs(ALL) do
			local UNIT = DEFS[defID]
			local range = UNIT.RANGE.G
			local cover = home and self:homeItem(POS.x, POS.z, range) or 0
			local fits = not home or cover > 0
			if fits and ratio and not BLOCKED[defID] and (ratio < BALANCE_BIG or not BIG[defID] or SPECIAL[defID]) then
				local line, near = math.max(1 - fromLine / range, 0), math.max(1 - fromBuilder / range, 0)
				count = count + 1
				local V = VOTES[count] or {}
				VOTES[count] = V
				V.i, V.defID, V.cost, V.distance = i, defID, UNIT.metalCost, distance
				V.line, V.middle, V.near, V.balance, V.nano = line, middle, near, ratio, nano
				V.holds = income >= UNIT.metalCost * TOWER_INCOME
				V.breach, V.choke = self:breachItem(POS.x, POS.z, range), self:chokeItem(POS.x, POS.z, range)
				V.fort = fortMost > 0 and FORT[i] / fortMost or 0
				V.tread = self:treadItem(POS.x, POS.z, range)
				V.home, V.mexCount = cover, self:mexCovered(POS.x, POS.z, range)
				V.last = self:lastItem(POS.x, POS.z, range)
				mexMost = math.max(mexMost, V.mexCount)
				V.vote = W_LINE * line
					+ W_BREACH * V.breach
					+ W_CHOKE * V.choke
					+ W_MIDDLE * middle
					+ W_FORT * V.fort
					+ W_NEAR * near
					+ W_NANO * nano
					+ W_TREAD * V.tread
					+ W_HOME * cover
					+ W_LAST * V.last
			end
		end
	end
	for n = 1, count do --the item mex, over the most
		local V = VOTES[n]
		V.mex = mexMost > 0 and V.mexCount / mexMost or 0
		V.vote = V.vote + W_MEX * V.mex
		V.score = home and V.home or V.vote
	end
	Utility.Sort(VOTES, count, better)
	self.voteCount = count
	return count
end

--the cell with the best vote for defID (tryDefence, order 44); nil if none
function BuildersTM:voteCell(builder, defID)
	return self:Vote(builder, defID) > 0 and self.VOTES[1].i or nil
end

--the tower of the extractor or geothermal at x, z of the pair (BuildersTM:pairStart; order 57, pandaro, in place of the
--group tower): only the LLT, from the cells that cover x, z, by the vote. With the home open only if it covers the hole
--(the vote has only those); closed, only if the extractor is red and not covered, or the tower closes an open way
--(breach or choke over 0); the push (pairPush, ahead of the line) always. Of a pair allowed, as frontTower: the builder
--may make it, safe, a free place in the cell. True if taken, its need pairTower; a line towervote
function BuildersTM:mexTower(builder, x, z)
	local defID = self.DEFS.llt
	if not defID or not self:builds(builder, defID) or self:bigBlocked(builder, defID) then
		return false
	end
	self.voteMexX, self.voteMexZ, self.votePush = x, z, builder.pairPush
	local count = self:Vote(builder, defID)
	self.voteMexX, self.voteMexZ, self.votePush = nil, nil, false
	local red = self:isRed(x, z) and not self.ai.placementtm:groundCovered(x, z)
	local free = builder.pairPush or self.homeCount > 0 or red
	local placementtm, grid = self.ai.placementtm, self.ai.gridgm
	for n = 1, count do
		local V = self.VOTES[n]
		local POS = grid.CELLS[V.i].POS
		local allowed = free or V.breach > 0 or V.choke > 0
		if allowed and self:mayDefend(builder, defID, POS.x, POS.z) and self:safeTower(builder, POS.x, POS.z) then
			local key, placeX, placeZ = placementtm:PlaceInCell("outpost", defID, builder.id, builder.UNIT, V.i, "G")
			if key then
				builder:Build("defence", key, defID, placeX, placeZ)
				builder.need = "pairTower"
				placementtm:Taken()
				self:voteLine(n, count, false, builder)
				return true
			end
		end
	end
	return false
end

--a pair urgent for the first tower of a static: it covers the open breach, or a cell of the section with no defence
function BuildersTM:urgent(V)
	return V.breach > 0 or self.VOTE_D[V.i] == 0 and self:CellDefence(V.i) == 0
end

--a tower of the ground on the line by the vote (order 44): the pairs from the best, only the urgent ones with urgent; of
--a pair whose cell the builder may make (mayDefend) and is safe for it at its centre (safeTower, order 43), the free
--place of the cell closest to its centre with room (PlacementTM:PlaceInCell), else the next pair: a cell that is not
--safe or that the builder may not make is left for the other towers too. A line towervote. True if taken. With the
--black box, the sums of the line towertry: reach and unsafe by cell, room and noplace by pair (order 45)
function BuildersTM:frontTower(builder, urgent)
	local count = self:Vote(builder)
	local placementtm, grid, LEFT, TRY = self.ai.placementtm, self.ai.gridgm, self.VOTE_LEFT, self.TOWER_TRY
	local bb = DebugGM.BLACKBOX
	for i in pairs(LEFT) do
		LEFT[i] = nil
	end
	if bb then
		TRY.calls, TRY.strong = TRY.calls + 1, TRY.strong + self.voteStrong
	end
	for n = 1, count do
		local V = self.VOTES[n]
		local i, defID = V.i, V.defID
		local POS = grid.CELLS[i].POS
		if not LEFT[i] and (not urgent or self:urgent(V)) then
			local why = nil ---@type string?
			if not self:mayDefend(builder, defID, POS.x, POS.z) then
				LEFT[i], why = true, "reach"
			elseif not self:safeTower(builder, POS.x, POS.z) then
				LEFT[i], why = true, "unsafe"
			else
				placementtm.roomRefused = 0
				local key, x, z = placementtm:PlaceInCell("outpost", defID, builder.id, builder.UNIT, i, "G")
				if key then
					builder:Build("defence", key, defID, x, z)
					builder.need = urgent and "static:hole" or "static:tower"
					placementtm:Taken()
					self:voteLine(n, count, urgent, builder)
					if bb then
						TRY.made = TRY.made + 1
					end
					return true
				end
				why = placementtm.roomRefused > 0 and "room" or "noplace"
			end
			if bb then
				TRY[why] = TRY[why] + 1
			end
		end
	end
	return false
end

--"[SGO bb] <frame> <team> towervote def=armllt cell=812 line=1.00 breach=1 choke=0.40 middle=0.85 fort=0.00
--near=1.00 nano=1 tread=0.50 balance=0.30 vote=4.75 urgent=true second=armbeamer:813:3.10" (second: the next pair of
--another cell or tower, - if none)
function BuildersTM:voteLine(n, count, urgent, builder)
	if not DebugGM.BLACKBOX then
		return
	end
	local DEFS, V = self.ai.armygm.DEFS, self.VOTES[n]
	local SECOND = self.VOTES[n == 1 and 2 or 1]
	local second = "-"
	if count >= 2 then
		second = string.format("%s:%d:%.2f", DEFS[SECOND.defID].name, SECOND.i, SECOND.vote)
	end
	local text = "def=%s cell=%d line=%.2f breach=%d choke=%.2f middle=%.2f fort=%.2f near=%.2f nano=%d tread=%.2f balance=%.2f"
		.. " home=%.2f mex=%.2f last=%.2f post=%s vote=%.2f urgent=%s second=%s"
	DebugGM.BB(
		spGetGameFrame(),
		self.teamId,
		"towervote",
		string.format(
			text,
			DEFS[V.defID].name,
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
			V.home,
			V.mex,
			V.last,
			builder.isCommander and "commander" or builder.post or "helper",
			V.vote,
			tostring(urgent),
			second
		)
	)
end

--"[SGO bb] <frame> <team> towerlook path=1 breach=4 chokes=3 open=2" a minute: a path of StaticAM to the base, the cells
--of the open breach (0 if closed), the chokes of the land in our lane and the ones not covered. With it the line
--"[SGO bb] <frame> <team> towertry calls=12 made=3 strong=2 reach=4 unsafe=2 room=5 noplace=1": the sums of frontTower
--in the minute, then zero (order 45; strong by cell, order 46)
function BuildersTM:lookLine(frame)
	if not DebugGM.BLACKBOX or frame < self.lookFrame + MINUTE then
		return
	end
	self.lookFrame = frame
	self:openBreach()
	self:laneChokes()
	local text = string.format(
		"path=%d breach=%d chokes=%d open=%d",
		self.breachPath and 1 or 0,
		self.breachCount,
		self.chokesInLane,
		self.chokeCount
	)
	DebugGM.BB(frame, self.teamId, "towerlook", text)
	local TRY = self.TOWER_TRY
	text = string.format(
		"calls=%d made=%d strong=%d reach=%d unsafe=%d room=%d noplace=%d",
		TRY.calls,
		TRY.made,
		TRY.strong,
		TRY.reach,
		TRY.unsafe,
		TRY.room,
		TRY.noplace
	)
	DebugGM.BB(frame, self.teamId, "towertry", text)
	for key in pairs(TRY) do
		TRY[key] = 0
	end
end

-- the defence of a cell

local function reaching(UNIT, x, z, POS) --the metal of a tower of the ground at x, z if it reaches POS, else 0
	if not UNIT or not x or not UNIT.isImmobile or UNIT.category ~= "turret" then
		return 0
	end
	local range = UNIT.RANGE.G
	return range > 0 and (x - POS.x) ^ 2 + (z - POS.z) ^ 2 <= range * range and UNIT.metalCost or 0
end

--the defence of the ground of the cell i (order 39): the cover of the towers of the alliance (CoverAM), and the metal of
--our towers of the ground under way, or that a builder of ours goes to make, that reach its centre (so that two statics
--do not pick the same hole)
function BuildersTM:CellDefence(i)
	local POS = self.ai.gridgm.CELLS[i].POS
	local defence = self.ai.coveram.COVER.G:Get(i)
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, UNFINISHED_KEY)) do
		defence = defence + reaching(CARD.UNIT, CARD.x, CARD.z, POS)
	end
	local DEFS = self.ai.armygm.DEFS
	for _, other in ipairs(self.LIST) do
		if other.defID and not other.buildingID then
			defence = defence + reaching(DEFS[other.defID], other.x, other.z, POS)
		end
	end
	return defence
end
