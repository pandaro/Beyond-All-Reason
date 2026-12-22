--the front of the alliance (order 39, pandaro): one line for the alliance, from edge to edge of the map, cut in
--sections, one a team. A perceiver of BuildingsTM; every team of SGO makes the same line from the same data. The enemy
--is the way from the middle of the starts of the teams of the alliance alive to the middle of the starts of the enemy
--teams alive known; without them, the mirror of the first through the middle of the map. Across is square to it. The
--points are the extractors finished and the armed buildings of the ground finished (category turret, a range on the
--ground) of every team of the alliance alive (AlliesAM), of SGO or not; and (order 49) a commander of SGO that expands
--or is the static, ahead of the line made without it and before the middle (commanderPoints, order 75); and (order 53)
--the spot of a push of a team of SGO from its arrive to its end (AlliesAM:PushAt), ahead of the line too. A point is on
--the line if no other point is ahead of it within a cone of 45 degrees toward the enemy: every other point that is a
--ahead of it is at least a across. The line joins them in order across, and its two ends go on across to the edge of
--the map. It is cut across, a section a team (order 43; order 88, makeCuts): a team on a side has the line up to the
--edge.
--The section of the team is the cells of GridGM that its part of the line goes through, in order; Line gives their
--centres. Made again when an extractor or an armed building of the alliance is finished or dies, and at every round of
--AlliesAM (a team dead, a unit of an ally), and when a commander changes cell. Drawn: the section on the channel of
--BuildingsTM, and the part of the line of the team and its cuts with markers on the map (DebugGM.LINES.front); a line
--line in the black box at every change.
--The areas (order 43, pandaro: "not my lane, not my problem"): made once, at the first turn with the enemy starts
--known and the ground of a bot linked (ControlAM), and again only when a team of the alliance dies; every team makes
--the same from the same data. Our half: the cells closer on foot (PathGM:Dijkstra on the ground of a bot) to the
--starts of the alliance alive than to the enemy ones, a tie is not ours; a cell where one side does not arrive on foot
--goes by the distance in a straight line. With N teams alive in order across (the way of the line when the areas are
--made), the cut k is between the starts k and k + 1, AREA_MARGIN from each: tried every AREA_STEP, the one with the
--least |share of the cells - k / N| + |share of the spots - k / N|, the shares of our half below it (a spot is of its
--cell). The area of the team: the cells of our half between its two cuts, with their spots; its lane: every cell between
--them, from edge to edge (InArea, InLane; a cell by its centre). It works where MayWork says. A line area in the black
--box when made, and one a minute.
--Suspended (pandaro, order 83): with AREAS_ON false the areas of order 43 are not made (their code stays, the specs keep
--it switched on). The territory is born from the buildings (ControlAM, control_quota.lua: the team of the closest
--building of the alliance to every cell, held if closer than the enemy): the lane of the team (InLane) is its cells and
--the cells of its border with another team of the alliance (of both: the overlaps are wanted); its area (InArea) the
--cells of its lane that are held. Where it works: MayWork (order 88: in the lane and not beyond the line). The lengths on foot from
--the starts (footFrom, for Middle) are made as when the areas were. The line area a minute has the cells of the
--territory, of its border, and the spots in it.
--The section of the team with the areas off (order 88, pandaro: from an extractor to an extractor), by two cuts made
--with the line (makeCuts, in place of the cells of its lane). The teams alive in order across, by their start; between
--two next to each other only the extractors on the line (ON) of the two, between the two starts: the section of the
--first ends at the first extractor of the second after its last one (after its start without one; at the start of the
--second if there is none), the section of the second begins, the same way, at the last extractor of the first before
--its first one. So the two overlap, and no stretch is of nobody. The first team begins at the edge of the map, the last
--one ends there

local AREAS_ON = false
BuildingsTM.AREAS_ON = AREAS_ON
local AREA_MARGIN = 128 --@tune 64 256 elmos across a cut keeps from the starts on its two sides
local AREA_STEP = 64 --@tune 32 128 elmos across between two places of a cut that are tried
local AREA_FOOT = "bot" --the mtype of the ground of ControlAM the halves are measured on
local MINUTE = 1800 --frames between two lines area

local spGetUnitDefID = Spring.GetUnitDefID
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition

function BuildingsTM:initLine()
	self.lineDirty = true ---@type boolean an extractor or an armed building of the alliance came or went
	self.lineRound = nil ---@type integer? the round of AlliesAM the line was made at
	self.lineCommanders = nil ---@type integer? the commanderVersion of AlliesAM the line was made at
	self.POINT_X, self.POINT_Z = {}, {} ---@type number[], number[] the points, then the ones on the line
	self.POINT_TEAM = {} ---@type (integer|false)[] the team of the point, if it is an extractor (makeCuts)
	self.ON = {} ---@type integer[] the points on the line, by place in POINT_X, in order across
	self.ACROSS = {} ---@type number[] point -> how far across
	self.LINE_X, self.LINE_Z = {}, {} ---@type number[], number[] the line with its ends on the edge, in order across
	self.lineCount, self.pointCount = 0, 0 ---@type integer, integer
	self.FRONT_X, self.FRONT_Z = {}, {} ---@type number[], number[] the centres of the cells of the section, in order
	self.FRONT_CELLS = {} ---@type integer[] the cells of the section, in order
	self.frontCount = 0 ---@type integer
	self.STAMP = {} ---@type table<integer, integer> cell -> the stamp of the last section it was in
	self.stamp = 0 ---@type integer
	self.cutLow, self.cutHigh = -math.huge, math.huge ---@type number, number the section, across
	self.enemyX, self.enemyZ, self.enemyKnown = 0, 0, false ---@type number, number, boolean the enemy of the line
	self.wayX, self.wayZ = 1, 0 ---@type number, number toward the enemy, of length 1; across is -wayZ, wayX
	self.MARKS = {} ---@type number[] x, y, z of the markers of the front drawn, in a row (DA CANCELLARE)
	self.areaMade = false ---@type boolean the areas are made
	self.areaDead = 0 ---@type integer the teams of the alliance dead when they were made
	self.cutWayX, self.cutWayZ = 1, 0 ---@type number, number the way of the line when the areas were made
	self.CUTS = {} ---@type number[] the cuts of the areas across, in order
	self.AREA, self.LANE = {}, {} ---@type table<integer, true?>, table<integer, true?> the cells of our area and lane
	self.areaCells, self.areaSpots = 0, 0 ---@type integer, integer
	self.areaFrame = 0 ---@type integer the frame of the last line area
	self.LANE_MARKS, self.PUSH_MARKS = {}, {} ---@type number[], number[] x, y, z of the markers drawn (DA CANCELLARE)
	--the lengths on foot of every cell from our starts and from the enemy ones when the areas were made (footFrom), for
	--Middle (order 44); false where it does not arrive
	self.FOOT_OURS, self.FOOT_ENEMY = {}, {} ---@type (number|false)[], (number|false)[]
end

-- the areas (order 43)

--x, z is in the area of the team (its cell); true everywhere until the areas are made. Order 83 (AREAS_ON false): in
--its territory, the cells of its lane held (ControlAM)
function BuildingsTM:InArea(x, z)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not AREAS_ON then
		local controlam = self.ai.controlam
		return i ~= nil and controlam:LaneCode(self.teamId, i) > 0 and controlam:Held(i)
	elseif not self.areaMade then
		return true
	end
	return i ~= nil and self.AREA[i] == true
end

--x, z is in the lane of the team (its cell); true everywhere until the areas are made. Order 83 (AREAS_ON false): its
--cells by the closest building, and its border (ControlAM:LaneCode)
function BuildingsTM:InLane(x, z)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	if not AREAS_ON then
		return i ~= nil and self.ai.controlam:LaneCode(self.teamId, i) > 0
	elseif not self.areaMade then
		return true
	end
	return i ~= nil and self.LANE[i] == true
end

--order 88: x, z falls across in the section of the team, between its cuts; false without a line
function BuildingsTM:InPart(x, z)
	local across = z * self.cutWayX - x * self.cutWayZ
	return self.frontCount > 0 and across >= self.cutLow and across <= self.cutHigh
end

--the team may work at x, z (order 88, pandaro: the builders behind the units): in its lane and not beyond the line of the
--builders (BeyondWork); without a line, or till it has had a unit that fights, in its area or behind the line, as before
function BuildingsTM:MayWork(x, z)
	if not self:InLane(x, z) then
		return false
	end
	local beyond = self:BeyondWork(x, z)
	if beyond ~= nil then
		return not beyond
	end
	return self:InArea(x, z) or self:Passed(x, z) == true
end

--order 88: x, z is where no builder of ours (the commander, an engineer and a rez too) stands or works out of a push:
--ahead of the line by more than MilitaryTM.LINE_MOVE; with the army back, of the line back (as MilitaryTM:backPoints: by
--its depth, never past the height of the middle of the base). nil without a line, or till the team has had a unit of the
--ground that fights (MilitaryTM.hadArmy): nobody would bring the line forward
function BuildingsTM:BeyondWork(x, z)
	local militarytm = self.ai.militarytm
	local ahead = militarytm and militarytm.hadArmy and self:Ahead(x, z)
	if not ahead then
		return nil
	end
	local back = 0
	if militarytm.army == "back" then
		militarytm:backPoints()
		back = militarytm.depth
		local baseX, baseZ = self:BaseCentre()
		if baseX then --the height of the line over the middle of the base
			local height = (x - baseX) * self.wayX + (z - baseZ) * self.wayZ - ahead
			back = math.min(back, math.max(0, height))
		end
	end
	return ahead + back > MilitaryTM.LINE_MOVE
end

--where a builder at x, z goes back to (order 88): the point of the line of the builders closest to it (a cell of the
--section; with the army back the ones of MilitaryTM:backPoints), on our side of it; nil without a line
function BuildingsTM:WorkPoint(x, z)
	local XS, ZS, count = self:Line()
	local militarytm = self.ai.militarytm
	local PX, PZ = XS, ZS
	if militarytm and militarytm.army == "back" then
		PX, PZ = militarytm:backPoints()
	end
	local best, least = 0, math.huge
	for n = 1, count do
		local distance = PX[n] and (PX[n] - x) ^ 2 + (PZ[n] - z) ^ 2 or math.huge
		if distance < least then
			best, least = n, distance
		end
	end
	if best == 0 then
		return nil
	end
	local ahead = math.max(0, self:Ahead(XS[best], ZS[best]) or 0) --the middle of a cell may be ahead of the line
	return PX[best] - ahead * self.wayX, PZ[best] - ahead * self.wayZ
end

local function airFrom(PLAYERS, x, z) --the distance in a straight line from x, z to the closest start alive of PLAYERS
	local least = math.huge
	for team, START in pairs(PLAYERS.STARTS) do
		if not PLAYERS.DEAD[team] then
			least = math.min(least, math.sqrt((START.x - x) ^ 2 + (START.z - z) ^ 2))
		end
	end
	return least
end

--how close the cell i is to the middle (order 44): 1 - 2 |p - 0.5|, p its length on foot from our starts over the sum
--of that from ours and from the enemy ones (footFrom, kept from the areas); where one side does not arrive on foot, or
--before the areas, in a straight line; 0 without the starts
function BuildingsTM:Middle(i)
	local p = self:FootPart(i)
	return p and 1 - 2 * math.abs(p - 0.5) or 0
end

--p of Middle: how far the cell i is between us (0) and them (1); nil where Middle is 0 for want of the lengths (order 72,
--the black box: BuildersTM towerveto)
function BuildingsTM:FootPart(i)
	local ours, enemy = self.FOOT_OURS[i], self.FOOT_ENEMY[i]
	if not ours or not enemy then
		local POS = self.ai.gridgm.CELLS[i].POS
		ours, enemy = airFrom(self.ai.alliesam, POS.x, POS.z), airFrom(self.ai.enemyam, POS.x, POS.z)
	end
	local sum = ours + enemy
	if sum <= 0 or sum == math.huge then
		return nil
	end
	return ours / sum
end

local function deadIn(PLAYERS) --the teams of PLAYERS dead
	local count = 0
	for _ in pairs(PLAYERS.DEAD) do
		count = count + 1
	end
	return count
end

--the length on foot from the starts alive of PLAYERS to every cell, in elmos, in OUT; false where it does not arrive
function BuildingsTM:footFrom(PLAYERS, GROUND, OUT)
	local grid, pathgm, controlam = self.ai.gridgm, self.ai.pathgm, self.ai.controlam
	local SOURCES = {}
	for team, START in pairs(PLAYERS.STARTS) do
		local i = not PLAYERS.DEAD[team] and grid:RawPosToIndex(START.x, START.z)
		i = i and (GROUND.NETWORKS:Get(i) > 0 and i or controlam:NearNetwork(GROUND, i))
		if i then
			SOURCES[#SOURCES + 1] = i
		end
	end
	table.sort(SOURCES)
	for i = 1, grid.gridArea do
		OUT[i] = false
	end
	local scale = grid.gridSize / 12 --a straight step is 12 long (PathGM)
	for k = 1, #SOURCES > 0 and pathgm:Dijkstra(GROUND.LINKS, SOURCES) or 0 do
		local i = pathgm.ORDER[k]
		OUT[i] = pathgm.DISTANCE[i] * scale
	end
end

--the cut between the starts across low and high of the k-th of n: the place tried with the least error (the first of
--two), half way if there is no room. HALF, ACROSS and SPOTS of the cells of our half; cells and spots their totals
local function bestCut(low, high, k, n, HALF, ACROSS, SPOTS, cells, spots)
	local from, to = low + AREA_MARGIN, high - AREA_MARGIN
	if from > to then
		return (low + high) / 2
	end
	local best, least, want = from, math.huge, k / n
	for cut = from, to, AREA_STEP do
		local below, spotsBelow = 0, 0
		for m = 1, #HALF do
			if ACROSS[m] < cut then
				below, spotsBelow = below + 1, spotsBelow + SPOTS[m]
			end
		end
		local error = math.abs(below / cells - want) + math.abs(spots > 0 and spotsBelow / spots - want or 0)
		if error < least then
			best, least = cut, error
		end
	end
	return best
end

--the areas made again if they are not, or if a team of the alliance died since; false while the ground is not linked.
--Order 83 (AREAS_ON false): only the lengths on foot from the starts (footFrom, for Middle)
function BuildingsTM:areaCheck()
	local alliesam = self.ai.alliesam
	local dead = deadIn(alliesam)
	if self.areaMade and dead == self.areaDead or not self.enemyKnown then
		return
	end
	local controlam = self.ai.controlam
	local GROUND = controlam.groundOf and controlam:groundOf(AREA_FOOT)
	if GROUND or not controlam.groundOf then
		self.areaDead = dead
		if AREAS_ON then
			self:makeAreas(GROUND)
		elseif GROUND then
			self.areaMade = true --of the lengths on foot only: InArea and InLane do not read it
			self:footFrom(alliesam, GROUND, self.FOOT_OURS)
			self:footFrom(self.ai.enemyam, GROUND, self.FOOT_ENEMY)
		end
	end
end

function BuildingsTM:makeAreas(GROUND)
	local grid, alliesam, enemyam = self.ai.gridgm, self.ai.alliesam, self.ai.enemyam
	local wayX, wayZ = self.wayX, self.wayZ
	local OURS, ENEMY = self.FOOT_OURS, self.FOOT_ENEMY
	if GROUND then
		self:footFrom(alliesam, GROUND, OURS)
		self:footFrom(enemyam, GROUND, ENEMY)
	end
	local SPOT_CELLS = {} --cell -> its spots
	for _, spot in ipairs(self.SPOTS) do
		local i = grid:RawPosToIndex(spot.x, spot.z)
		if i then
			SPOT_CELLS[i] = (SPOT_CELLS[i] or 0) + 1
		end
	end
	local HALF, ACROSS, SPOTS, spots = {}, {}, {}, 0 --the cells of our half, across, their spots
	local CELL_ACROSS = {}
	for i = 1, grid.gridArea do
		local POS = grid.CELLS[i].POS
		CELL_ACROSS[i] = POS.z * wayX - POS.x * wayZ
		local ours, enemy = OURS[i], ENEMY[i]
		if not ours or not enemy then
			ours, enemy = airFrom(alliesam, POS.x, POS.z), airFrom(enemyam, POS.x, POS.z)
		end
		if ours < enemy then
			HALF[#HALF + 1], ACROSS[#HALF + 1], SPOTS[#HALF + 1] = i, CELL_ACROSS[i], SPOT_CELLS[i] or 0
			spots = spots + (SPOT_CELLS[i] or 0)
		end
	end
	local TEAMS = {} --the teams alive with a start, in order across
	for _, team in ipairs(alliesam.TEAMS) do
		local START = not alliesam.DEAD[team] and alliesam.STARTS[team]
		if START then
			TEAMS[#TEAMS + 1] = { team = team, across = START.z * wayX - START.x * wayZ }
		end
	end
	table.sort(TEAMS, function(a, b)
		return a.across < b.across or a.across == b.across and a.team < b.team
	end)
	local CUTS, place = self.CUTS, nil
	Toolbox.ClearTail(CUTS, 0)
	for k = 1, #TEAMS do
		place = TEAMS[k].team == self.teamId and k or place
		if k < #TEAMS then
			CUTS[k] = bestCut(TEAMS[k].across, TEAMS[k + 1].across, k, #TEAMS, HALF, ACROSS, SPOTS, #HALF, spots)
		end
	end
	self.cutLow = place and CUTS[place - 1] or -math.huge
	self.cutHigh = place and CUTS[place] or math.huge
	self.cutWayX, self.cutWayZ = wayX, wayZ
	local AREA, LANE, low, high = self.AREA, self.LANE, self.cutLow, self.cutHigh
	self.areaCells, self.areaSpots = 0, 0
	for i = 1, grid.gridArea do
		LANE[i] = CELL_ACROSS[i] >= low and CELL_ACROSS[i] < high or nil
		AREA[i] = nil
	end
	for m = 1, #HALF do
		local i = HALF[m]
		if LANE[i] then
			AREA[i] = true
			self.areaCells, self.areaSpots = self.areaCells + 1, self.areaSpots + SPOTS[m]
		end
	end
	self.areaMade = true
	self:areaLine("made")
	self:drawLanes() --DA CANCELLARE
end

--"[SGO bb] <frame> <team> area event=made cells=125 spots=14 cuts=-3000,1200 teams=3" when made;
--"... area event=minute mex=5 spots=14 in=12 out=3" a minute: our extractors on the spots of the area, the units of
--the army of the team (finished, mobile, armed, of the ground, not builders) in its lane and out of it. Order 83
--(AREAS_ON false): "... mex=5 spots=14 in=12 out=3 cells=96 border=12": the spots and our extractors of the
--territory (InArea), the cells of the territory and of its border that a bot reaches (ControlAM:TerritoryCells)
function BuildingsTM:areaLine(event)
	if not DebugGM.BLACKBOX then
		return
	end
	local text
	if event == "made" then
		local low, high = self.cutLow, self.cutHigh
		text = string.format(
			"event=made cells=%d spots=%d cuts=%s,%s teams=%d",
			self.areaCells,
			self.areaSpots,
			low > -math.huge and string.format("%d", low) or "edge",
			high < math.huge and string.format("%d", high) or "edge",
			#self.CUTS + 1
		)
	else
		local grid, mex, spots = self.ai.gridgm, 0, 0
		for k, spot in ipairs(self.SPOTS) do
			local i = grid:RawPosToIndex(spot.x, spot.z)
			local inside = i and (AREAS_ON and self.AREA[i] or not AREAS_ON and self:InArea(spot.x, spot.z))
			mex = mex + ((inside and self.SPOT_STATE[k] > 0) and 1 or 0)
			spots = spots + (inside and 1 or 0)
		end
		local inside, out = 0, 0
		for _, CARD in ipairs(self.ai.alliesam.ALL) do
			local UNIT = CARD.UNIT
			local army = CARD.team == self.teamId and CARD.finished and not UNIT.isImmobile
			local x, _, z = nil, nil, nil
			if army and UNIT.maxRange > 0 and not UNIT.isBuilder and UNIT.mtype ~= "air" then
				x, _, z = spGetUnitPosition(CARD.id)
			end
			if x then
				if self:InLane(x, z) then
					inside = inside + 1
				else
					out = out + 1
				end
			end
		end
		text = string.format(
			"event=minute mex=%d spots=%d in=%d out=%d",
			mex,
			AREAS_ON and self.areaSpots or spots,
			inside,
			out
		)
		if not AREAS_ON then
			local cells, border = self.ai.controlam:TerritoryCells(self.teamId)
			text = string.format("%s cells=%d border=%d", text, cells, border)
		end
	end
	DebugGM.BB(spGetGameFrame(), self.teamId, "area", text)
end

--the centres of the cells of the section of the team in order, x and z in two lists, and how many; 0 without a line.
--Do not change them
function BuildingsTM:Line()
	self:lineCheck()
	return self.FRONT_X, self.FRONT_Z, self.frontCount
end

--the cells of the section of the team in order, and how many. Do not change them
function BuildingsTM:LineCells()
	self:lineCheck()
	return self.FRONT_CELLS, self.frontCount
end

--the centre of the cell of the section closest to x, z: its x, z and the distance squared; nil without a line
function BuildingsTM:ClosestFront(x, z)
	local XS, ZS, count = self:Line()
	local best, least = 0, math.huge
	for n = 1, count do
		local distance = (XS[n] - x) ^ 2 + (ZS[n] - z) ^ 2
		if distance < least then
			best, least = n, distance
		end
	end
	if best == 0 then
		return nil
	end
	return XS[best], ZS[best], least
end

--how far x, z is ahead of the line (order 88): toward the enemy along the way of the line, from the point of the line at
--the same across (past an end of it, from that end); negative on our side; nil without a line
function BuildingsTM:Ahead(x, z)
	self:lineCheck()
	if self.frontCount == 0 then
		return nil
	end
	return self:aheadOfLine(x, z)
end

function BuildingsTM:aheadOfLine(x, z) --of the line as it is now (Ahead); it has a point at least
	local LX, LZ, wayX, wayZ = self.LINE_X, self.LINE_Z, self.wayX, self.wayZ
	local across, last = z * wayX - x * wayZ, self.lineCount - 1
	for n = 1, last do
		local ax, az, bx, bz = LX[n], LZ[n], LX[n + 1], LZ[n + 1]
		local from, to = az * wayX - ax * wayZ, bz * wayX - bx * wayZ
		if across <= to or n == last then
			local s = to > from and math.max(0, math.min(1, (across - from) / (to - from))) or 0
			return (x - ax - s * (bx - ax)) * wayX + (z - az - s * (bz - az)) * wayZ
		end
	end
	return 0
end

--x, z is past the line (order 41): on our side of it (toward our starts, along the way to the enemy) at the same
--across; nil without a line
function BuildingsTM:Passed(x, z)
	local ahead = self:Ahead(x, z)
	if not ahead then
		return nil
	end
	return ahead < 0
end

--order 88 (pandaro), one rule for all: out of a push nothing of ours stands or works beyond the line, but the scouts.
--x, z is beyond it: ahead of it by more than MilitaryTM.LINE_MOVE (on the line one stands and builds); false without a
--line
function BuildingsTM:Beyond(x, z)
	local ahead = self:Ahead(x, z)
	return ahead ~= nil and ahead > MilitaryTM.LINE_MOVE
end

function BuildingsTM:lineCheck()
	local alliesam = self.ai.alliesam
	local round, commanders = alliesam.round, alliesam.commanderVersion
	if self.lineDirty or round ~= self.lineRound or commanders ~= self.lineCommanders then
		self.lineRound, self.lineCommanders = round, commanders
		self:makeLine()
	end
end

function BuildingsTM:Update()
	self:lineCheck()
	local frame = spGetGameFrame()
	if (self.areaMade or not AREAS_ON) and frame >= self.areaFrame + MINUTE then
		self.areaFrame = frame
		self:areaLine("minute")
	end
end

--an extractor or an armed building of the alliance finished or dead: the line is made again at the next turn
function BuildingsTM:lineEvent(unit)
	local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unit:ID()) or 0] ---@type table?
	if UNIT and UNIT.isImmobile and (UNIT.category == "mex" or UNIT.category == "turret") then
		self.lineDirty = true
	end
end

local function middleOf(PLAYERS) --the middle of the starts of the teams alive: x, z; nil without one
	local x, z, count = 0, 0, 0
	for team, START in pairs(PLAYERS.STARTS or {}) do
		if not PLAYERS.DEAD[team] then
			x, z, count = x + START.x, z + START.z, count + 1
		end
	end
	if count == 0 then
		return nil
	end
	return x / count, z / count
end

--the way toward the enemy (wayX, wayZ) and the enemy (enemyX, enemyZ, enemyKnown); false without allies alive
function BuildingsTM:lineWay()
	local allyX, allyZ = middleOf(self.ai.alliesam)
	if not allyX then
		return false
	end
	local enemyX, enemyZ = middleOf(self.ai.enemyam)
	self.enemyKnown = enemyX ~= nil
	if not enemyX then
		local grid = self.ai.gridgm
		enemyX, enemyZ = grid.elmoMapSizeX - allyX, grid.elmoMapSizeZ - allyZ
	end
	self.enemyX, self.enemyZ = enemyX, enemyZ
	local wayX, wayZ = enemyX - allyX, enemyZ - allyZ
	local length = math.sqrt(wayX * wayX + wayZ * wayZ)
	if length < 1 then
		wayX, wayZ, length = 1, 0, 1
	end
	self.wayX, self.wayZ = wayX / length, wayZ / length
	return true
end

--the points: the extractors finished and the armed buildings of the ground finished of the teams of the alliance alive
function BuildingsTM:linePoints()
	local alliesam = self.ai.alliesam
	local XS, ZS, TEAMS, count = self.POINT_X, self.POINT_Z, self.POINT_TEAM, 0
	for _, team in ipairs(alliesam.TEAMS) do
		if not alliesam.DEAD[team] then
			for _, CARD in ipairs(alliesam:List(team, "mex")) do
				if CARD.finished and CARD.x then
					count = count + 1
					XS[count], ZS[count], TEAMS[count] = CARD.x, CARD.z, team
				end
			end
			for _, CARD in ipairs(alliesam:List(team, "turret")) do
				if CARD.finished and CARD.x and CARD.UNIT.RANGE.G > 0 then
					count = count + 1
					XS[count], ZS[count], TEAMS[count] = CARD.x, CARD.z, false
				end
			end
		end
	end
	Toolbox.ClearTail(XS, count)
	Toolbox.ClearTail(ZS, count)
	return count
end

--order 49: the commanders of the alliance that expand or are the static (AlliesAM:CommanderAt) ahead of the line made
--without them, points too (a commander does not take the line back); order 53: so the spots of the pushes arrived
--(AlliesAM:PushAt); order 75: a commander only before the middle, p of its cell (FootPart) under 0.5 (with p nil
--as before). How many points now
function BuildingsTM:commanderPoints()
	local alliesam, gridgm, XS, ZS, count =
		self.ai.alliesam, self.ai.gridgm, self.POINT_X, self.POINT_Z, self.pointCount
	local TEAMS = self.POINT_TEAM
	if self.lineCount == 0 then
		return count
	end
	for _, team in ipairs(alliesam.TEAMS) do
		local x, z = alliesam.COMMANDER_X[team], alliesam.COMMANDER_Z[team]
		local i = x and gridgm:RawPosToIndex(x, z)
		local p = i and self:FootPart(i)
		if x and not alliesam.DEAD[team] and self:aheadOfLine(x, z) >= 0 and not (p and p >= 0.5) then
			count = count + 1
			XS[count], ZS[count], TEAMS[count] = x, z, false
		end
		x, z = alliesam.PUSH_X[team], alliesam.PUSH_Z[team]
		if x and not alliesam.DEAD[team] and self:aheadOfLine(x, z) >= 0 then
			count = count + 1
			XS[count], ZS[count], TEAMS[count] = x, z, false
		end
	end
	return count
end

--the points on the line, in ON in order across: no other point ahead within 45 degrees; how many
function BuildingsTM:onLine(count)
	local XS, ZS, ON, ACROSS = self.POINT_X, self.POINT_Z, self.ON, self.ACROSS
	local wayX, wayZ = self.wayX, self.wayZ
	local on = 0
	for p = 1, count do
		local front = true
		for q = 1, count do
			local dx, dz = XS[q] - XS[p], ZS[q] - ZS[p]
			local ahead = dx * wayX + dz * wayZ
			if ahead > 0 and math.abs(dz * wayX - dx * wayZ) < ahead then
				front = false
				break
			end
		end
		if front then
			on = on + 1
			ON[on] = p
		end
		ACROSS[p] = ZS[p] * wayX - XS[p] * wayZ
	end
	Toolbox.ClearTail(ON, on)
	Toolbox.ClearTail(ACROSS, count)
	table.sort(ON, function(a, b)
		return ACROSS[a] < ACROSS[b] or ACROSS[a] == ACROSS[b] and a < b
	end)
	return on
end

--how far from x, z along dx, dz to the edge of the map (just inside it)
function BuildingsTM:toEdge(x, z, dx, dz)
	local grid = self.ai.gridgm
	local far = math.huge
	local maxX, maxZ = grid.elmoMapSizeX - 1, grid.elmoMapSizeZ - 1
	if dx > 0 then
		far = math.min(far, (maxX - x) / dx)
	elseif dx < 0 then
		far = math.min(far, (1 - x) / dx)
	end
	if dz > 0 then
		far = math.min(far, (maxZ - z) / dz)
	elseif dz < 0 then
		far = math.min(far, (1 - z) / dz)
	end
	return math.max(far, 0)
end

--the line: the points on it in order across, the two ends on the edge; how many points
function BuildingsTM:joinLine(on)
	local LX, LZ = self.LINE_X, self.LINE_Z
	local count = 0
	if on > 0 then
		local acrossX, acrossZ = -self.wayZ, self.wayX
		local first, last = self.ON[1], self.ON[on]
		local x, z = self.POINT_X[first], self.POINT_Z[first]
		local far = self:toEdge(x, z, -acrossX, -acrossZ)
		LX[1], LZ[1], count = x - far * acrossX, z - far * acrossZ, 1
		for n = 1, on do
			count = count + 1
			LX[count], LZ[count] = self.POINT_X[self.ON[n]], self.POINT_Z[self.ON[n]]
		end
		x, z = self.POINT_X[last], self.POINT_Z[last]
		far = self:toEdge(x, z, acrossX, acrossZ)
		count = count + 1
		LX[count], LZ[count] = x + far * acrossX, z + far * acrossZ
	end
	Toolbox.ClearTail(LX, count)
	Toolbox.ClearTail(LZ, count)
	return count
end

--the edge between our section and the one of other (order 88, see the top): from the start across from to the one
--across to, side 1 with other after us (where our section ends), -1 before us (where it begins)
function BuildingsTM:partEdge(other, from, to, side)
	local ON, ACROSS, TEAMS, count = self.ON, self.ACROSS, self.POINT_TEAM, self.lineCount - 2
	local mine, edge = nil, nil ---@type number?, number? across times side, so that other is always after us
	for n = 1, count do
		local across = ACROSS[ON[n]]
		if TEAMS[ON[n]] == self.teamId and across >= from and across <= to then
			mine = math.max(mine or -math.huge, across * side)
		end
	end
	mine = mine or (side > 0 and from or -to)
	for n = 1, count do
		local across = ACROSS[ON[n]]
		if TEAMS[ON[n]] == other and across >= from and across <= to and across * side > mine then
			edge = math.min(edge or math.huge, across * side)
		end
	end
	return edge and edge * side or (side > 0 and to or from)
end

--the cuts of our section with the areas off (order 88, see the top)
function BuildingsTM:makeCuts()
	local alliesam, wayX, wayZ = self.ai.alliesam, self.wayX, self.wayZ
	self.cutWayX, self.cutWayZ, self.cutLow, self.cutHigh = wayX, wayZ, -math.huge, math.huge
	local OURS = alliesam.STARTS[self.teamId]
	if not OURS or self.lineCount == 0 then
		return
	end
	local here = OURS.z * wayX - OURS.x * wayZ
	local before, after, low, high = nil, nil, -math.huge, math.huge ---@type integer?, integer?, number, number
	for _, team in ipairs(alliesam.TEAMS) do
		local START = team ~= self.teamId and not alliesam.DEAD[team] and alliesam.STARTS[team]
		local across = START and START.z * wayX - START.x * wayZ
		if across and (across < here or across == here and team < self.teamId) then
			if across > low or across == low and team > before then
				before, low = team, across
			end
		elseif across and (across < high or across == high and team < after) then
			after, high = team, across
		end
	end
	self.cutLow = before and self:partEdge(before, low, here, -1) or -math.huge
	self.cutHigh = after and self:partEdge(after, here, high, 1) or math.huge
end

--the cells of the section of the team: along the part of the line between the cuts, a step a quarter of a cell, in
--FRONT_CELLS and their centres in FRONT_X, FRONT_Z; how many, and whether they changed
function BuildingsTM:lineCells()
	local grid, CELLS, FX, FZ = self.ai.gridgm, self.FRONT_CELLS, self.FRONT_X, self.FRONT_Z
	local LX, LZ = self.LINE_X, self.LINE_Z
	local wayX, wayZ = self.cutWayX, self.cutWayZ --the cuts are across on their way
	local low, high = self.cutLow, self.cutHigh
	local STAMP = self.STAMP
	self.stamp = self.stamp + 1
	local stamp, count, step, changed = self.stamp, 0, grid.gridSize / 4, false
	for n = 1, self.lineCount - 1 do
		local ax, az, bx, bz = LX[n], LZ[n], LX[n + 1], LZ[n + 1]
		local from, to = az * wayX - ax * wayZ, bz * wayX - bx * wayZ
		if to >= low and from <= high then
			local span = to - from
			local s0 = span > 0 and math.max(0, (low - from) / span) or 0
			local s1 = span > 0 and math.min(1, (high - from) / span) or 1
			local length = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
			local steps = math.max(1, math.ceil((s1 - s0) * length / step))
			for k = 0, steps do
				local s = s0 + (s1 - s0) * k / steps
				local i = grid:RawPosToIndex(ax + s * (bx - ax), az + s * (bz - az))
				if i and STAMP[i] ~= stamp then
					STAMP[i] = stamp
					count = count + 1
					changed = changed or CELLS[count] ~= i
					CELLS[count] = i
					local POS = grid.CELLS[i].POS
					FX[count], FZ[count] = POS.x, POS.z
				end
			end
		end
	end
	Toolbox.ClearTail(CELLS, count)
	Toolbox.ClearTail(FX, count)
	Toolbox.ClearTail(FZ, count)
	return count, changed
end

--the line made again; a line line in the black box and the drawings if the section changed
function BuildingsTM:makeLine()
	self.lineDirty = false
	local oldCount, count, changed = self.frontCount, 0, false
	self.pointCount, self.lineCount = 0, 0
	if self:lineWay() then
		self.pointCount = self:linePoints()
		self.lineCount = self:joinLine(self:onLine(self.pointCount))
		local points = self:commanderPoints()
		if points > self.pointCount then
			self.pointCount = points
			self.lineCount = self:joinLine(self:onLine(points))
		end
		self:areaCheck()
		if not AREAS_ON then
			self:makeCuts()
		end
		count, changed = self:lineCells()
	end
	self.frontCount = count
	if changed or count ~= oldCount then
		self:lineLine()
		self:drawFront() --DA CANCELLARE
		self:DrawDebug()
	end
end

--the cells of the section with no defence of the ground (BuildersTM:CellDefence)
function BuildingsTM:uncoveredCells()
	local builderstm, uncovered = self.ai.builderstm, 0
	for n = 1, self.frontCount do
		uncovered = uncovered + (builderstm:CellDefence(self.FRONT_CELLS[n]) > 0 and 0 or 1)
	end
	return uncovered
end

--"[SGO bb] <frame> <team> line points=7 on=4 cells=6 uncovered=2 enemy=4100,3900 known=yes"
function BuildingsTM:lineLine()
	if not DebugGM.BLACKBOX then
		return
	end
	local text = string.format(
		"points=%d on=%d cells=%d uncovered=%d enemy=%d,%d known=%s",
		self.pointCount,
		math.max(self.lineCount - 2, 0),
		self.frontCount,
		self:uncoveredCells(),
		self.enemyX,
		self.enemyZ,
		self.enemyKnown and "yes" or "mirror"
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "line", text)
end

--DA CANCELLARE (pandaro, order 36): the drawing of the front with markers is only for watching the games; it goes,
--with its call in makeLine, self.MARKS and DebugGM.LINES.front, when pandaro says so
--the part of the line of the team and its cuts with markers on the map, for this client only (DebugGM.LINES.front):
--the old ones erased. The teams of SGO together draw the line
function BuildingsTM:drawFront()
	if not DebugGM.LINES.front or not Spring.MarkerAddLine then
		return
	end
	local MARKS = self.MARKS
	for n = 1, #MARKS, 3 do
		Spring.MarkerErasePosition(MARKS[n], MARKS[n + 1], MARKS[n + 2], nil, true, nil, true)
	end
	Toolbox.ClearTail(MARKS, 0)
	local LX, LZ = self.LINE_X, self.LINE_Z
	local wayX, wayZ, low, high = self.cutWayX, self.cutWayZ, self.cutLow, self.cutHigh
	local function mark(x, z, label)
		local y = Spring.GetGroundHeight(x, z)
		MARKS[#MARKS + 1], MARKS[#MARKS + 2], MARKS[#MARKS + 3] = x, y, z
		if label then
			Spring.MarkerAddPoint(x, y, z, label, true)
		end
		return y
	end
	local function at(n, cut) --the point of the side n -> n + 1 across at cut
		local ax, az, bx, bz = LX[n], LZ[n], LX[n + 1], LZ[n + 1]
		local from, to = az * wayX - ax * wayZ, bz * wayX - bx * wayZ
		local s = to > from and math.min(1, math.max(0, (cut - from) / (to - from))) or 0
		return ax + s * (bx - ax), az + s * (bz - az)
	end
	for n = 1, self.lineCount - 1 do
		local from, to = LZ[n] * wayX - LX[n] * wayZ, LZ[n + 1] * wayX - LX[n + 1] * wayZ
		if to >= low and from <= high then
			local ax, az = at(n, low)
			local bx, bz = at(n, high)
			local ay = mark(ax, az, from <= low and low > -math.huge and "cut " .. self.teamId or nil)
			local by = mark(bx, bz, to >= high and high < math.huge and "cut " .. self.teamId or nil)
			Spring.MarkerAddLine(ax, ay, az, bx, by, bz, true)
		end
	end
end

local function eraseMarks(MARKS) --the markers at the points of MARKS, for this client only
	for n = 1, #MARKS, 3 do
		Spring.MarkerErasePosition(MARKS[n], MARKS[n + 1], MARKS[n + 2], nil, true, nil, true)
	end
	Toolbox.ClearTail(MARKS, 0)
end

local function markLine(MARKS, ax, az, bx, bz, label) --a line from a to b, its ends in MARKS; a label at a
	local ay, by = Spring.GetGroundHeight(ax, az), Spring.GetGroundHeight(bx, bz)
	local n = #MARKS
	MARKS[n + 1], MARKS[n + 2], MARKS[n + 3], MARKS[n + 4], MARKS[n + 5], MARKS[n + 6] = ax, ay, az, bx, by, bz
	Spring.MarkerAddLine(ax, ay, az, bx, by, bz, true)
	if label then
		Spring.MarkerAddPoint(ax, ay, az, label, true)
	end
end

--DA CANCELLARE (order 43, with drawFront): the border of the lanes on the map, from edge to edge, when the areas are
--made: every team draws its high cut, so every border is drawn once (DebugGM.LINES.front)
function BuildingsTM:drawLanes()
	if not DebugGM.LINES.front or not Spring.MarkerAddLine then
		return
	end
	eraseMarks(self.LANE_MARKS)
	local cut = self.cutHigh
	if cut == math.huge then
		return
	end
	local grid, wayX, wayZ = self.ai.gridgm, self.cutWayX, self.cutWayZ
	local px, pz = -cut * wayZ, cut * wayX --across is z * wayX - x * wayZ: this point is at cut, and so is p + t * way
	local low, high = -math.huge, math.huge --t inside the map
	for _, AXIS in ipairs({ { px, wayX, grid.elmoMapSizeX }, { pz, wayZ, grid.elmoMapSizeZ } }) do
		local p, d, size = AXIS[1], AXIS[2], AXIS[3] - 1
		if math.abs(d) > 1e-9 then
			local a, b = (1 - p) / d, (size - p) / d
			low, high = math.max(low, math.min(a, b)), math.min(high, math.max(a, b))
		elseif p < 1 or p > size then
			return
		end
	end
	if low < high then
		local label = "lane " .. self.teamId
		markLine(self.LANE_MARKS, px + low * wayX, pz + low * wayZ, px + high * wayX, pz + high * wayZ, label)
	end
end

--DA CANCELLARE (order 43): a line from the group to the spot of a push while it goes (DebugGM.LINES.front); nil x
--erases it
function BuildingsTM:DrawPush(x, z, spotX, spotZ)
	if not DebugGM.LINES.front or not Spring.MarkerAddLine then
		return
	end
	eraseMarks(self.PUSH_MARKS)
	if x then
		markLine(self.PUSH_MARKS, x, z, spotX, spotZ, "push " .. self.teamId)
	end
end

--on the channel of BuildingsTM: the cells of the section
function BuildingsTM:drawLine()
	local grid = self.ai.gridgm
	for n = 1, self.frontCount do
		grid:DrawCell(self.map, self.FRONT_CELLS[n], Toolbox.COLOURS.red, "front " .. n, DebugGM.CHANNELS.buildingstm)
	end
end
