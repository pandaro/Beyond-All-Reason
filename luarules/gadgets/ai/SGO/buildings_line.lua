--the front of the alliance (order 39, pandaro): one line for the alliance, from edge to edge of the map, cut in
--sections, one a team. A perceiver of BuildingsTM; every team of SGO makes the same line from the same data.
--The enemy is the way from the middle of the starts of the teams of the alliance alive to the middle of the starts of
--the enemy teams alive known; without them, the mirror of the first through the middle of the map. Across is square to
--it. The points are the extractors finished and the armed buildings of the ground finished (category turret, a range
--on the ground) of every team of the alliance alive (AlliesAM), of SGO or not. A point is on the line if no other point
--is ahead of it within a cone of 45 degrees toward the enemy: every other point that is a ahead of it is at least a
--across. The line joins them in order across, and its two ends go on across to the edge of the map. It is cut across
--half way between the starts of two teams alive next to each other: a team on a side has the line up to the edge.
--The section of the team is the cells of GridGM that its part of the line goes through, in order; Line gives their
--centres. Made again when an extractor or an armed building of the alliance is finished or dies, and at every round of
--AlliesAM (a team dead, a unit of an ally). Drawn: the section on the channel of BuildingsTM, and the part of the line
--of the team and its cuts with markers on the map (DebugGM.LINES.front); a line line in the black box at every change

local spGetUnitDefID = Spring.GetUnitDefID
local spGetGameFrame = Spring.GetGameFrame
local spGetTeamStartPosition = Spring.GetTeamStartPosition

function BuildingsTM:initLine()
	self.lineDirty = true ---@type boolean an extractor or an armed building of the alliance came or went
	self.lineRound = nil ---@type integer? the round of AlliesAM the line was made at
	self.POINT_X, self.POINT_Z = {}, {} ---@type number[], number[] the points, then the ones on the line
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
end

--the enemy of x, z: the closest of the starts of the enemy teams alive and of the enemy buildings known (EnemyAM): x, z
--and true; without them, the mirror of our start through the middle of the map, and false
function BuildingsTM:EnemyOf(x, z)
	local enemyam = self.ai.enemyam
	local least, bestX, bestZ = math.huge, nil, nil ---@type number, number?, number?
	for team, START in pairs(enemyam.STARTS or {}) do
		local distance = (START.x - x) ^ 2 + (START.z - z) ^ 2
		if distance < least and not enemyam.DEAD[team] then
			least, bestX, bestZ = distance, START.x, START.z
		end
	end
	for _, BUILDING in pairs(enemyam.STATICS or {}) do
		local distance = (BUILDING.POS.x - x) ^ 2 + (BUILDING.POS.z - z) ^ 2
		if distance < least then
			least, bestX, bestZ = distance, BUILDING.POS.x, BUILDING.POS.z
		end
	end
	if bestX then
		return bestX, bestZ, true
	end
	local grid = self.ai.gridgm
	local startX, _, startZ = spGetTeamStartPosition(self.teamId)
	startX, startZ = startX or x, startZ or z
	return grid.elmoMapSizeX - startX, grid.elmoMapSizeZ - startZ, false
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

function BuildingsTM:lineCheck()
	local round = self.ai.alliesam.round
	if self.lineDirty or round ~= self.lineRound then
		self.lineRound = round
		self:makeLine()
	end
end

function BuildingsTM:Update()
	self:lineCheck()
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
	local XS, ZS, count = self.POINT_X, self.POINT_Z, 0
	for _, team in ipairs(alliesam.TEAMS) do
		if not alliesam.DEAD[team] then
			for _, CARD in ipairs(alliesam:List(team, "mex")) do
				if CARD.finished and CARD.x then
					count = count + 1
					XS[count], ZS[count] = CARD.x, CARD.z
				end
			end
			for _, CARD in ipairs(alliesam:List(team, "turret")) do
				if CARD.finished and CARD.x and CARD.UNIT.RANGE.G > 0 then
					count = count + 1
					XS[count], ZS[count] = CARD.x, CARD.z
				end
			end
		end
	end
	Toolbox.ClearTail(XS, count)
	Toolbox.ClearTail(ZS, count)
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

--the section of the team, across: half way to the start of the team alive next to it on each side, else the edge
function BuildingsTM:lineSection()
	local alliesam = self.ai.alliesam
	local wayX, wayZ = self.wayX, self.wayZ
	local OURS = alliesam.STARTS[self.teamId]
	self.cutLow, self.cutHigh = -math.huge, math.huge
	if not OURS then
		return
	end
	local ours = OURS.z * wayX - OURS.x * wayZ
	local below, above = -math.huge, math.huge
	for team, START in pairs(alliesam.STARTS) do
		if team ~= self.teamId and not alliesam.DEAD[team] then
			local across = START.z * wayX - START.x * wayZ
			if across < ours or across == ours and team < self.teamId then
				below = math.max(below, across)
			else
				above = math.min(above, across)
			end
		end
	end
	self.cutLow = below > -math.huge and (below + ours) / 2 or -math.huge
	self.cutHigh = above < math.huge and (above + ours) / 2 or math.huge
end

--the cells of the section: along the part of the line between the cuts, a step a quarter of a cell; how many, and
--whether they changed
function BuildingsTM:lineCells()
	local grid = self.ai.gridgm
	local LX, LZ = self.LINE_X, self.LINE_Z
	local wayX, wayZ = self.wayX, self.wayZ
	local low, high = self.cutLow, self.cutHigh
	local CELLS, FX, FZ, STAMP = self.FRONT_CELLS, self.FRONT_X, self.FRONT_Z, self.STAMP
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
		self:lineSection()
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
	local wayX, wayZ, low, high = self.wayX, self.wayZ, self.cutLow, self.cutHigh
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

--on the channel of BuildingsTM: the cells of the section
function BuildingsTM:drawLine()
	local grid = self.ai.gridgm
	for n = 1, self.frontCount do
		grid:DrawCell(self.map, self.FRONT_CELLS[n], Toolbox.COLOURS.red, "front " .. n, DebugGM.CHANNELS.buildingstm)
	end
end
