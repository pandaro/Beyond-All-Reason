--the front of the alliance (order 39, pandaro): one line for the alliance, from edge to edge of the map, cut in
--sections, one a team. Every team of SGO makes the same line from the same data, but for the points of its own
--commander and of its own push (order 95): the ones of an ally move the line of the ally only. The enemy
--is the way from the middle of the bases of the teams of the alliance alive to the middle of the bases of the enemy
--teams alive (ControlAM:EnemyWay); without them, the mirror of the first through the middle of the map. Across is
--square to it. The points are the extractors finished and the armed buildings of the ground finished (category turret, a range on the
--ground) of every team of the alliance alive (AlliesAM), of SGO or not; and (order 49) the commander of the team if
--it expands or is the static, ahead of the line made without it and before the middle (commanderPoints, order 75); and (order 53)
--the place won by the push of the team till its end (order 104, SignalsAM:PushAt), ahead of the line too. A point of the
--line of the alliance that is destroyed stays one as long as the team that had it holds there (order 138, pandaro): the
--metal of its army, as if it were there, with our towers and allies there, over the enemy that may fire there within the
--seconds the army takes to come, not under holdRatio (fallenLook, once a turn). Under it the point is out for good. All
--the teams read the same answer (SignalsAM.FALLEN). Not one reclaimed, given or upgraded, nor one of an ally not of SGO.
--The algorithm is of FrontLine, the same for the line of the enemy (order 150). A point is on
--the line if no other point is ahead of it within a cone of 45 degrees toward the enemy: every other point that is a
--ahead of it is at least a across. The line joins them in order across, and its two ends go on across to the edge of
--the map. It is cut across, a section a team (order 43; order 88, makeCuts): a team on a side has the line up to the
--edge.
--The section of the team is the cells of GridGM that its part of the line goes through, in order; Line gives their
--centres. Made again when an extractor or an armed building of the alliance is finished or dies, and at every round of
--AlliesAM (a team dead, a unit of an ally), and when a commander changes cell: at the turn of TacticTM (lineTurn), or
--before it by the first who asks for the line (lineCheck). Drawn: the section on the channel of
--TacticTM, and the part of the line of the team and its cuts with markers on the map (DebugGM.LINES.front); a line
--line in the black box at every change.
--The territory of the team (order 83, pandaro; ControlAM, control_quota.lua: the team of the closest building of the
--alliance to every cell, held if closer than the enemy): its lane (InLane) is its cells and the cells of its border with
--another team of the alliance (of both: the overlaps are wanted); its area (InArea) the cells of its lane that are held.
--It works where MayWork says: in the lane, and in the area or behind the line; a cell of nobody (the enemy closer) goes by
--the rules of the boldness (BehindLine, BoldReach, MexMayWork). A line area in the black box a minute: the cells of the
--territory, of its border, and the spots in it.
--The section of the team (order 88, pandaro: from an extractor to an extractor), by two cuts made
--with the line (makeCuts, in place of the cells of its lane). The teams alive in order across, by their start; between
--two next to each other only the extractors on the line (ON) of the two, between the two starts: the section of the
--first ends at the first extractor of the second after its last one (after its start without one; at the start of the
--second if there is none), the section of the second begins, the same way, at the last extractor of the first before
--its first one. So the two overlap, and no stretch is of nobody; where both have a point of their own ahead (their
--lines are not the same there) each has at least the section it has without the points (makeLine). The first team
--begins at the edge of the map, the last one ends there
--Order 155 (pandaro): where the map has more than one front (FrontsAM) there is a line for each, all made here, with one
--more of every point (ALL_POINTS), the one of before. The points of a line are the ones on its front (the commander and the
--place won too), so a point of a front neither moves nor hides the line of another. A front with no point has no line.
--The team has one front (FrontsAM:OfTeam): the line of it is the one of the fields of TacticTM, and its section is cut
--between the teams of that front, of the cells on it alone. Who asks for the section (Line, LineCells, HomeLine,
--ClosestFront) has that one. Who asks about a place (Ahead, BehindLine, Beyond, InPart, LineDistance, ClosestAt) has the
--line of the front of the place (lineAt), and with none there the one of every point; the sections of a front with no team
--are of that one too. With one front nothing of this is made

shard_include("front_line")

local spGetUnitDefID = Spring.GetUnitDefID
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitHealth = Spring.GetUnitHealth

local ALL_POINTS = 0 --the key of the line of every point in FRONT_LINES

function TacticTM:initLine()
	self.front = nil ---@type integer? the front of the team, with a line for each (order 155); nil: one line for the map
	self.frontBefore = nil ---@type integer? the last front of the team (frontLines): its line has our tables
	self.lineFronts = 0 ---@type integer the frontVersion of FrontsAM the line was made at
	self.frontsChanged = false ---@type boolean the cells of a line of a front changed since the last drawing
	self.FRONT_LINES = {} ---@type table<integer, table> front, or ALL_POINTS -> its line (newFrontLine), with self.front
	self.lineDirty = true ---@type boolean an extractor or an armed building of the alliance came or went
	self.lineRound = nil ---@type integer? the round of AlliesAM the line was made at
	self.lineCommanders = nil ---@type integer? the commanderVersion of SignalsAM the line was made at
	self.POINT_X, self.POINT_Z = {}, {} ---@type number[], number[] the points, then the ones on the line
	self.POINT_TEAM = {} ---@type (integer|false)[] the team of the point, if it is an extractor (makeCuts)
	self.POINT_ID = {} ---@type (integer|false)[] its unit ID, false for one destroyed
	self.ON_LINE = {} ---@type table<integer, boolean?> unit ID -> its point is on the line of the alliance
	self.ON = {} ---@type integer[] the points on the line, by place in POINT_X, in order across
	self.ACROSS = {} ---@type number[] point -> how far across
	self.LINE_X, self.LINE_Z = {}, {} ---@type number[], number[] the line with its ends on the edge, in order across
	self.lineCount, self.pointCount = 0, 0 ---@type integer, integer
	self.FRONT_X, self.FRONT_Z = {}, {} ---@type number[], number[] the centres of the cells of the section, in order
	self.FRONT_CELLS = {} ---@type integer[] the cells of the section, in order
	self.frontCount = 0 ---@type integer
	self.lineChanges = 0 ---@type integer the times the section changed so far
	--the same three of the line without the points ahead, while the place won by the push is one (HomeLine); else none
	self.HOME_CELLS, self.HOME_X, self.HOME_Z = {}, {}, {} ---@type integer[], number[], number[]
	self.homeCount = 0 ---@type integer
	self.STAMP = {} ---@type table<integer, integer> cell -> the stamp of the last section it was in
	self.stamp = 0 ---@type integer
	self.cutLow, self.cutHigh = -math.huge, math.huge ---@type number, number the section, across
	self.enemyX, self.enemyZ, self.enemyKnown = 0, 0, false ---@type number, number, boolean the enemy of the line
	self.wayX, self.wayZ = 1, 0 ---@type number, number toward the enemy, of length 1; across is -wayZ, wayX
	self.MARKS = {} ---@type number[] x, y, z of the markers of the front drawn, in a row (TO DELETE)
	self.cutWayX, self.cutWayZ = 1, 0 ---@type number, number the way of the line when the cuts were made
	--the sections of the other teams of the alliance alive, across, on the line without the points ahead (allyCuts)
	self.PART_LOW, self.PART_HIGH = {}, {} ---@type table<integer, number?>, table<integer, number?>
	self.areaFrame = 0 ---@type integer the frame of the last line area
	self.PUSH_MARKS = {} ---@type number[] x, y, z of the markers drawn (TO DELETE)
end

-- the territory (order 83)

--x, z is in the area of the team: in its territory, a cell of its lane held (ControlAM)
function TacticTM:InArea(x, z)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local controlam = self.ai.controlam
	return i ~= nil and controlam:LaneCode(self.teamId, i) > 0 and controlam:Held(i)
end

--x, z is in the lane of the team: its cells by the closest building, and its border (ControlAM:LaneCode)
function TacticTM:InLane(x, z)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	return i ~= nil and self.ai.controlam:LaneCode(self.teamId, i) > 0
end

--order 155: the line that says of the place x, z, with a line for each front (see the top)
function TacticTM:lineAt(x, z)
	local L = self.FRONT_LINES[self.ai.frontsam:At(nil, x, z)]
	return L and L.count > 0 and L or self.FRONT_LINES[ALL_POINTS]
end

--order 155: x, z is on the front of the team; always with one line for the map
function TacticTM:OnFront(x, z)
	return not self.front or self.ai.frontsam:At(nil, x, z) == self.front
end

function TacticTM:frontPart(team, x, z) --InPartOf with a line for each front
	local L = self:lineAt(x, z)
	if not next(L.LOW) then
		L = self.FRONT_LINES[ALL_POINTS]
	end
	local across, low = z * self.cutWayX - x * self.cutWayZ, L.LOW[team]
	return L.count > 0 and low ~= nil and across >= low and across <= L.HIGH[team]
end

--order 88: x, z falls across in the section of the team, between its cuts; false without a line
function TacticTM:InPart(x, z)
	if self.front then
		return self:frontPart(self.teamId, x, z)
	end
	local across = z * self.cutWayX - x * self.cutWayZ
	return self.frontCount > 0 and across >= self.cutLow and across <= self.cutHigh
end

--order 112: x, z falls across in the section of the team of the alliance (InPart, allyCuts); false without a line
function TacticTM:InPartOf(team, x, z)
	if team == self.teamId then
		return self:InPart(x, z)
	elseif self.front then
		return self:frontPart(team, x, z)
	end
	local across, low = z * self.cutWayX - x * self.cutWayZ, self.PART_LOW[team]
	return self.frontCount > 0 and low ~= nil and across >= low and across <= self.PART_HIGH[team]
end

--the squared distance from x, z to the line of the alliance; huge without a line
function TacticTM:LineDistance(x, z)
	local LX, LZ, count, least = self.LINE_X, self.LINE_Z, self.lineCount, math.huge
	if self.front then
		local L = self:lineAt(x, z)
		LX, LZ, count = L.X, L.Z, L.count
	end
	for n = 1, count - 1 do
		local ax, az = LX[n], LZ[n]
		local dx, dz = LX[n + 1] - ax, LZ[n + 1] - az
		local length = dx * dx + dz * dz
		local s = length > 0 and math.max(0, math.min(1, ((x - ax) * dx + (z - az) * dz) / length)) or 0
		least = math.min(least, Toolbox.DistanceSquared(x, z, ax + s * dx, az + s * dz))
	end
	return least
end

--the team may work at x, z: in its lane, and in its area or behind the front line (BehindLine); behind the line it builds
--always, past the middle of the map too
function TacticTM:MayWork(x, z)
	return self:InLane(x, z) and (self:InArea(x, z) or self:BehindLine(x, z) == true)
end

--order 74 (pandaro: the extractors past the line go with the boldness): x, z is a spot of our lane on the line or ahead
--of it (BehindLine false) that the boldness lets us take: (p of the spot - p of the line there) / (1 - p of the line)
--<= the boldness of the team (ControlAM:BoldNow), p as ControlAM:Advance, the one of the line that of the cell of its closest
--point (ClosestAt). With the boldness 0, and without a line, never: as before
function TacticTM:BoldReach(x, z)
	if not self:InLane(x, z) or self:BehindLine(x, z) ~= false then
		return false
	end
	return self:boldPast(x, z, self:ClosestAt(x, z))
end

function TacticTM:boldPast(x, z, lineX, lineZ) --the boldness lets us take x, z, past the line at lineX, lineZ (BoldReach)
	local grid = self.ai.gridgm
	local line = lineX and grid:RawPosToIndex(lineX, lineZ)
	local here = grid:RawPosToIndex(x, z)
	local controlam = self.ai.controlam
	local pLine, pHere = line and controlam:Advance(line), here and controlam:Advance(here)
	if not (pLine and pHere) or pLine >= 1 then
		return false
	end
	local bold = controlam:BoldNow(self.teamId)
	return bold > 0 and (pHere - pLine) / (1 - pLine) <= bold
end

--order 95: the army stands back, and x, z is on the line or ahead of it: no extractor is taken there, whatever the
--boldness and in our territory too, or the builder goes where the army does not
function TacticTM:MexShut(x, z)
	return self.behind and self:BehindLine(x, z) == false
end

--where an extractor may be taken (order 74): MayWork, or past the line by the boldness (BoldReach); not where MexShut
function TacticTM:MexMayWork(x, z)
	return not self:MexShut(x, z) and (self:MayWork(x, z) or self:BoldReach(x, z))
end

--"[SGO bb] <frame> <team> area event=minute mex=5 spots=14 in=12 out=3 cells=96 border=12" a minute: our extractors and
--the spots of the territory (InArea), the units of the army of the team (finished, mobile, armed, of the ground, not
--builders) in its lane and out of it, the cells of the territory and of its border that a bot reaches
--(ControlAM:TerritoryCells)
function TacticTM:areaLine()
	if not DebugGM.BLACKBOX then
		return
	end
	local buildingstm, mex, spots = self.ai.buildingstm, 0, 0
	for k, spot in ipairs(buildingstm.SPOTS) do
		local inside = self:InArea(spot.x, spot.z)
		mex = mex + ((inside and buildingstm.SPOT_STATE[k] > 0) and 1 or 0)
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
	local cells, border = self.ai.controlam:TerritoryCells(self.teamId)
	local text = "event=minute mex=%d spots=%d in=%d out=%d cells=%d border=%d"
	DebugGM.BB(spGetGameFrame(), self.teamId, "area", string.format(text, mex, spots, inside, out, cells, border))
end

--the centres of the cells of the section of the team in order, x and z in two lists, and how many; 0 without a line.
--Do not change them
function TacticTM:Line()
	self:lineCheck()
	return self.FRONT_X, self.FRONT_Z, self.frontCount
end

--the cells of the section of the team in order, and how many. Do not change them
function TacticTM:LineCells()
	self:lineCheck()
	return self.FRONT_CELLS, self.frontCount
end

--as Line, but without the place won by the push of the team, where the army is: the line of who waits (JOIN_KEY)
function TacticTM:HomeLine()
	local XS, ZS, count = self:Line()
	if self.homeCount > 0 then
		return self.HOME_X, self.HOME_Z, self.homeCount
	end
	return XS, ZS, count
end

--of the count cells with their centres in XS, ZS, the centre of the closest to x, z, and the distance squared; nil with none
local function closestCell(x, z, XS, ZS, count)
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

--the centre of the cell of the section closest to x, z: its x, z and the distance squared; nil without a line
function TacticTM:ClosestFront(x, z)
	return closestCell(x, z, self:Line())
end

--the same of the line that says of the place x, z: with one line for the map the section
function TacticTM:ClosestAt(x, z)
	self:lineCheck()
	return self:ClosestNow(x, z)
end

function TacticTM:ClosestNow(x, z) --so of the line as it is, never made again: for the black box (AheadNow)
	local L = self.front and self:lineAt(x, z)
	if not L or L == self.FRONT_LINES[self.front] then
		return closestCell(x, z, self.FRONT_X, self.FRONT_Z, self.frontCount)
	end
	return closestCell(x, z, L.CELL_X, L.CELL_Z, L.cells)
end

function TacticTM:ClosestHome(x, z) --so of HomeLine
	return closestCell(x, z, self:HomeLine())
end

--how far x, z is ahead of the line (order 88): toward the enemy along the way of the line, from the point of the line at
--the same across (past an end of it, from that end); negative on our side; nil without a line
function TacticTM:Ahead(x, z)
	self:lineCheck()
	return self:AheadNow(x, z)
end

--so of the line as it is, never made again: for who asks only to write a line of the black box, or the game would have
--its line at another moment than without it
function TacticTM:AheadNow(x, z)
	if self.front then
		local L = self:lineAt(x, z)
		return L.count > 0 and FrontLine.Ahead(L.X, L.Z, L.count, self.wayX, self.wayZ, x, z) or nil
	elseif self.frontCount == 0 then
		return nil
	end
	return self:aheadOfLine(x, z)
end

function TacticTM:aheadOfLine(x, z) --of the line as it is now (Ahead), of our front
	return FrontLine.Ahead(self.LINE_X, self.LINE_Z, self.lineCount, self.wayX, self.wayZ, x, z)
end

--x, z is behind the line of the alliance (order 41), at the same across: true on our side of it (toward our starts),
--false on it or ahead of it (toward the enemy), nil without a line
function TacticTM:BehindLine(x, z)
	local ahead = self:Ahead(x, z)
	if not ahead then
		return nil
	end
	return ahead < 0
end

--order 148 (pandaro): a builder of type UNIT that flies (AirSwitch.Flies) works only behind the line: it may at x, z; any other
--type may as far as this goes, and all of them without a line
function TacticTM:FlyerMay(UNIT, x, z)
	return not AirSwitch.Flies(UNIT) or self:BehindLine(x, z) ~= false
end

--order 88 (pandaro), one rule for all: out of a push nothing of ours stands or works beyond the line, but the scouts.
--x, z is beyond it: ahead of it by more than MilitaryTM.LINE_MOVE (on the line one stands and builds); false without a
--line
function TacticTM:Beyond(x, z)
	local ahead = self:Ahead(x, z)
	return ahead ~= nil and ahead > MilitaryTM.LINE_MOVE
end

--the line made again if what it is made from changed. Who asks for the line looks here too, and does not wait for the
--turn: pushEnd takes the spot of its push away and asks at once if the army is beyond the line without it
function TacticTM:lineCheck()
	local round, commanders = self.ai.alliesam.round, self.ai.signalsam.commanderVersion
	local frontsam = self.ai.frontsam ---@type table? none in some specs
	local fronts = frontsam and frontsam.frontVersion or 0
	if self.lineDirty or round ~= self.lineRound or commanders ~= self.lineCommanders or fronts ~= self.lineFronts then
		self.lineRound, self.lineCommanders, self.lineFronts = round, commanders, fronts
		self:makeLine()
	end
end

--the line at the turn of TacticTM, before the inputs of LabsTM
function TacticTM:lineTurn()
	self:fallenTurn()
	self:lineCheck()
	local frame = spGetGameFrame()
	if frame >= self.areaFrame + Toolbox.MINUTE then
		self.areaFrame = frame
		self:areaLine()
	end
end

--an extractor or an armed building of the alliance finished or dead (BuildingsTM tells it): the line is made again at
--the next turn, or when someone asks for it; one of ours destroyed may still be a point (pointFalls)
function TacticTM:LineEvent(unit)
	if unit:AllyTeam() ~= self.ai.allyId then
		return
	end
	local UNIT = self.ai.armygm.DEFS[spGetUnitDefID(unit:ID()) or 0] ---@type table?
	if UNIT and UNIT.isImmobile and (UNIT.category == "mex" or UNIT.category == "turret") then
		self.lineDirty = true
		self:pointFalls(unit:ID())
	end
end

local function isPoint(CARD) --a building of the alliance is a point of the line
	return CARD.finished and CARD.x and FrontLine.IsPoint(CARD.UNIT)
end

--a building of the team is dead, if it was a point on the line of the alliance and was destroyed: with no health left,
--and whole (a reclaim takes its progress away; one given or upgraded has its health)
function TacticTM:pointFalls(unitID)
	local CARD = self.ON_LINE[unitID] and self.ai.alliesam:Unit(unitID) ---@type table?
	if not CARD or CARD.team ~= self.teamId then
		return
	end
	local health, _, _, _, progress = spGetUnitHealth(unitID)
	if health and health <= 0 and progress >= 1 then
		self.ai.signalsam:PointFalls({
			team = self.teamId,
			mex = CARD.UNIT.category == "mex",
			x = CARD.x,
			z = CARD.z,
			halfX = CARD.halfX,
			halfZ = CARD.halfZ,
			frame = spGetGameFrame(),
		})
	end
end

function TacticTM:fallenTurn() --the points destroyed that the team had: it holds there still, or they are out
	local FALLEN = self.ai.signalsam.FALLEN
	for n = #FALLEN, 1, -1 do
		if FALLEN[n].team == self.teamId then
			self:fallenLook(FALLEN[n])
		end
	end
end

--POINT is out if the army does not hold there (see the top), or if there is a point again. "[SGO bb] <frame> <team>
--pointfall event=hold why=holds kind=mex x=3000 z=2500 frames=40 ours=1200 theirs=900 ratio=1.33 holdRatio=0.80 secs=12.0":
--at its first turn, if it stays; and event=out, why lost or rebuilt. frames: since it fell
function TacticTM:fallenLook(POINT)
	local militarytm = self.ai.militarytm
	local ARMY = militarytm.LINES[Toolbox.FRONT_KEY]
	local force, seconds = 0, 0
	if ARMY and ARMY.count > 0 then
		local speed = Toolbox.SlowestSpeed(ARMY.MEMBERS)
		force = MilitaryTM.LineMetal(ARMY)
		seconds = speed > 0 and Toolbox.Distance(ARMY.x, ARMY.z, POINT.x, POINT.z) / speed or 0
	end
	local ratio, ours, theirs = self.ai.controlam:LocalRatio(POINT.x, POINT.z, self.teamId, force, seconds)
	local holdRatio = self:holdAt(POINT.x, POINT.z)
	local CARD = self.ai.alliesam:BuildingOn(POINT.x, POINT.z, POINT.halfX, POINT.halfZ) ---@type table?
	local why = CARD and isPoint(CARD) and "rebuilt" or ratio < holdRatio and "lost" or "holds"
	if why ~= "holds" then
		self.ai.signalsam:PointOut(POINT)
	elseif POINT.told then
		return
	end
	POINT.told = true
	if DebugGM.BLACKBOX then
		local frame = spGetGameFrame()
		local text = "event=%s why=%s kind=%s x=%d z=%d frames=%d ours=%d theirs=%d ratio=%.2f holdRatio=%.2f secs=%.1f"
		text = string.format(
			text,
			why == "holds" and "hold" or "out",
			why,
			POINT.mex and "mex" or "tower",
			POINT.x,
			POINT.z,
			frame - POINT.frame,
			ours,
			theirs,
			math.min(ratio, 99),
			holdRatio,
			seconds
		)
		DebugGM.BB(frame, self.teamId, "pointfall", text)
	end
end

--the way toward the enemy (wayX, wayZ) and the enemy (enemyX, enemyZ, enemyKnown), of the alliance (ControlAM:EnemyWay);
--false, and they stay as they were, without allies alive
function TacticTM:lineWay()
	local wayX, wayZ, enemyX, enemyZ, known = self.ai.controlam:EnemyWay()
	if not wayX then
		return false
	end
	self.wayX, self.wayZ = wayX, wayZ
	self.enemyX, self.enemyZ, self.enemyKnown = enemyX, enemyZ, known
	return true
end

function TacticTM:isOn(front, x, z) --a point of the line of front: any without one, and of ALL_POINTS
	return not front or front == ALL_POINTS or self.ai.frontsam:At(nil, x, z) == front
end

--the points: the extractors finished and the armed buildings of the ground finished of the teams of the alliance alive, and
--the ones destroyed that are still held (fallenLook); with a front the ones on it
function TacticTM:linePoints(front)
	local alliesam = self.ai.alliesam
	local XS, ZS, TEAMS, IDS, count = self.POINT_X, self.POINT_Z, self.POINT_TEAM, self.POINT_ID, 0
	for _, team in ipairs(alliesam.TEAMS) do
		if not alliesam.DEAD[team] then
			for _, CARD in ipairs(alliesam:List(team, "mex")) do
				if isPoint(CARD) and self:isOn(front, CARD.x, CARD.z) then
					count = count + 1
					XS[count], ZS[count], TEAMS[count], IDS[count] = CARD.x, CARD.z, team, CARD.id
				end
			end
			for _, CARD in ipairs(alliesam:List(team, "turret")) do
				if isPoint(CARD) and self:isOn(front, CARD.x, CARD.z) then
					count = count + 1
					XS[count], ZS[count], TEAMS[count], IDS[count] = CARD.x, CARD.z, false, CARD.id
				end
			end
		end
	end
	for _, POINT in ipairs(self.ai.signalsam.FALLEN) do
		if not alliesam.DEAD[POINT.team] and self:isOn(front, POINT.x, POINT.z) then
			count = count + 1
			XS[count], ZS[count], TEAMS[count], IDS[count] = POINT.x, POINT.z, POINT.mex and POINT.team, false
		end
	end
	Toolbox.ClearTail(XS, count)
	Toolbox.ClearTail(ZS, count)
	return count
end

--the commander of the team is a point of its line (commanderPoints): ahead of the line as it is now, before the middle
function TacticTM:commanderAhead(team, front)
	local signalsam = self.ai.signalsam
	local x, z = signalsam.COMMANDER_X[team], signalsam.COMMANDER_Z[team]
	if not x or not self:isOn(front, x, z) or self:aheadOfLine(x, z) < 0 then
		return false
	end
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local p = i and self.ai.controlam:Advance(i)
	return not (p and p >= 0.5)
end

function TacticTM:pushAhead(team, front) --so the place won by its push: ahead of the line as it is now
	local signalsam = self.ai.signalsam
	local x, z = signalsam.PUSH_X[team], signalsam.PUSH_Z[team]
	return x ~= nil and self:isOn(front, x, z) and self:aheadOfLine(x, z) >= 0
end

--order 49: the commander of the team that expands or is the static (SignalsAM:CommanderAt) ahead of the line made
--without it, a point too (a commander does not take the line back); order 53: so the place won by its push
--(SignalsAM:PushAt); order 75: the commander only before the middle, p of its cell (ControlAM:Advance) under 0.5 (with p nil
--as before). Order 95: not the ones of the other teams of the alliance: they would move our section, and leave behind
--it enemies that only the ally there has passed. How many points now
function TacticTM:commanderPoints(front)
	local signalsam, team = self.ai.signalsam, self.teamId
	local XS, ZS, TEAMS, count = self.POINT_X, self.POINT_Z, self.POINT_TEAM, self.pointCount
	if self.lineCount == 0 or self.ai.alliesam.DEAD[team] then
		return count
	end
	if self:commanderAhead(team, front) then
		count = count + 1
		XS[count], ZS[count], TEAMS[count] = signalsam.COMMANDER_X[team], signalsam.COMMANDER_Z[team], false
	end
	if self:pushAhead(team, front) then
		count = count + 1
		XS[count], ZS[count], TEAMS[count] = signalsam.PUSH_X[team], signalsam.PUSH_Z[team], false
	end
	return count
end

--the line of the first count points, its two ends on the edge, and the ones on it in ON; how many points it is of
function TacticTM:joinPoints(count)
	local XS, ZS, ON, wayX, wayZ = self.POINT_X, self.POINT_Z, self.ON, self.wayX, self.wayZ
	local on = FrontLine.On(XS, ZS, count, wayX, wayZ, ON, self.ACROSS)
	return FrontLine.Join(self.ai.gridgm, XS, ZS, ON, on, wayX, wayZ, self.LINE_X, self.LINE_Z)
end

function TacticTM:markOnLine() --the buildings whose points are in ON now, in ON_LINE
	local ON_LINE = self.ON_LINE
	for _, p in ipairs(self.ON) do
		local id = self.POINT_ID[p]
		if id then
			ON_LINE[id] = true
		end
	end
end

--the edge between the section of the team and the one of other (order 88, see the top): from the start across from to the
--one across to, side 1 with other after the team (where its section ends), -1 before it (where it begins)
function TacticTM:partEdge(team, other, from, to, side)
	local ON, ACROSS, TEAMS, count = self.ON, self.ACROSS, self.POINT_TEAM, self.lineCount - 2
	local mine, edge = nil, nil ---@type number?, number? across times side, so that other is always after the team
	for n = 1, count do
		local across = ACROSS[ON[n]]
		if TEAMS[ON[n]] == team and across >= from and across <= to then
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

function TacticTM:cutsWith(team, front) --a team alive, that has a section of the line of front
	local all = not front or front == ALL_POINTS
	return not self.ai.alliesam.DEAD[team] and (all or self.ai.frontsam:OfTeam(team) == front)
end

--the cuts of the section of the team (order 88, see the top), low and high across; the teams next to it across, nil if
--none; with a front only the teams of that front count
function TacticTM:teamCuts(team, front)
	local alliesam, wayX, wayZ = self.ai.alliesam, self.wayX, self.wayZ
	local OWN = alliesam.STARTS[team]
	if not OWN or self.lineCount == 0 then
		return -math.huge, math.huge, nil, nil
	end
	local here = OWN.z * wayX - OWN.x * wayZ
	local before, after, low, high = nil, nil, -math.huge, math.huge ---@type integer?, integer?, number, number
	for _, other in ipairs(alliesam.TEAMS) do
		local START = other ~= team and self:cutsWith(other, front) and alliesam.STARTS[other]
		local across = START and START.z * wayX - START.x * wayZ
		if across and (across < here or across == here and other < team) then
			if across > low or across == low and other > before then
				before, low = other, across
			end
		elseif across and (across < high or across == high and other < after) then
			after, high = other, across
		end
	end
	low = before and self:partEdge(team, before, low, here, -1) or -math.huge
	high = after and self:partEdge(team, after, here, high, 1) or math.huge
	return low, high, before, after
end

function TacticTM:makeCuts() --of our section; the teams next to us across, nil if none
	local low, high, before, after = self:teamCuts(self.teamId, self.front)
	self.cutLow, self.cutHigh = low, high
	return before, after
end

--of the sections of the other teams of the alliance alive, to know whose leak is one (order 112, InPartOf)
function TacticTM:allyCuts()
	local alliesam, LOW, HIGH = self.ai.alliesam, self.PART_LOW, self.PART_HIGH
	for _, team in ipairs(alliesam.TEAMS) do
		LOW[team], HIGH[team] = nil, nil
		if team ~= self.teamId and self:cutsWith(team, self.front) then
			LOW[team], HIGH[team] = self:teamCuts(team, self.front)
		end
	end
end

--the cells of the section of the team: along the part of the line between the cuts low and high, a step a quarter of a
--cell, in CELLS and their centres in FX, FZ; how many, and whether they changed. With a front only the cells whose centre
--is on it: the line goes from edge to edge, over the other fronts too
function TacticTM:lineCells(CELLS, FX, FZ, low, high, front)
	local grid = self.ai.gridgm
	local LX, LZ = self.LINE_X, self.LINE_Z
	local wayX, wayZ = self.cutWayX, self.cutWayZ --the cuts are across on their way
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
				local POS = i and grid.CELLS[i].POS
				if i and STAMP[i] ~= stamp and self:isOn(front, POS.x, POS.z) then
					STAMP[i] = stamp
					count = count + 1
					changed = changed or CELLS[count] ~= i
					CELLS[count] = i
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

local function newFrontLine(X, Z)
	return {
		X = X, --the line, as LINE_X, LINE_Z
		Z = Z,
		count = 0,
		points = 0, --how many it is made from
		cells = 0, --the ones on its front, whosever they are (ALL_POINTS: all), and their centres
		CELLS = {},
		CELL_X = {},
		CELL_Z = {},
		LOW = {}, --by team of its front: the cuts of its section
		HIGH = {},
	}
end

--order 155: the line of a front that is not ours, or of every point (front ALL_POINTS), in FRONT_LINES. The tables of the
--points are the ones of our line, made after it
function TacticTM:otherLine(front)
	local L = self.FRONT_LINES[front] or newFrontLine({}, {})
	self.FRONT_LINES[front] = L
	local X, Z = self.LINE_X, self.LINE_Z
	self.LINE_X, self.LINE_Z = L.X, L.Z
	self.pointCount = self:linePoints(front)
	self.lineCount = self:joinPoints(self.pointCount)
	self:markOnLine()
	for _, team in ipairs(self.ai.alliesam.TEAMS) do
		L.LOW[team], L.HIGH[team] = nil, nil
		if self:cutsWith(team, front) then
			L.LOW[team], L.HIGH[team] = self:teamCuts(team, front)
		end
	end
	local points = self:commanderPoints(front)
	if points > self.pointCount then
		self.pointCount = points
		self.lineCount = self:joinPoints(points)
	end
	L.points, L.count = self.pointCount, self.lineCount
	self:frontCells(front, L)
	self.LINE_X, self.LINE_Z = X, Z
end

function TacticTM:frontCells(front, L) --the cells of the line L of front; a line linefront if they changed
	local before, changed = L.cells, false
	L.cells, changed = self:lineCells(L.CELLS, L.CELL_X, L.CELL_Z, -math.huge, math.huge, front)
	if front ~= ALL_POINTS and (changed or L.cells ~= before) then
		self.frontsChanged = true
		self:lineFrontLine(front, L)
	end
end

--the front of the team, nil with one line for the map; then the lines of the others, made before ours
function TacticTM:frontLines()
	local frontsam = self.ai.frontsam ---@type table? none in some specs
	self.front = frontsam and frontsam:OfTeam(self.teamId) or nil
	if self.front ~= self.frontBefore then
		self.FRONT_LINES[self.frontBefore or ALL_POINTS], self.FRONT_LINES[self.front or ALL_POINTS] = nil, nil
		self.frontBefore = self.front
	end
	if self.front then
		for front = ALL_POINTS, #frontsam.FRONTS do
			if front ~= self.front then
				self:otherLine(front)
			end
		end
	end
end

function TacticTM:ownFrontLine() --our line, made, in FRONT_LINES too
	local L = self.FRONT_LINES[self.front]
	if not L then
		L = newFrontLine(self.LINE_X, self.LINE_Z)
		L.LOW, L.HIGH = self.PART_LOW, self.PART_HIGH
		self.FRONT_LINES[self.front] = L
	end
	L.LOW[self.teamId], L.HIGH[self.teamId] = self.cutLow, self.cutHigh
	L.points, L.count = self.pointCount, self.lineCount
	self:frontCells(self.front, L)
end

--the line made again; a line line in the black box and the drawings if the section changed
function TacticTM:makeLine()
	self.lineDirty = false
	local oldCount, count, changed = self.frontCount, 0, false
	self.pointCount, self.lineCount, self.homeCount = 0, 0, 0
	self.front = nil
	if self:lineWay() then
		for id in pairs(self.ON_LINE) do
			self.ON_LINE[id] = nil
		end
		self.cutWayX, self.cutWayZ = self.wayX, self.wayZ
		self:frontLines()
		local front = self.front
		self.pointCount = self:linePoints(front)
		self.lineCount = self:joinPoints(self.pointCount)
		self:markOnLine()
		local before, after = self:makeCuts() --without the points ahead: the same line for every team of the alliance
		self:allyCuts()
		if self:pushAhead(self.teamId, front) then
			local LIST = self.HOME_CELLS
			self.homeCount = self:lineCells(LIST, self.HOME_X, self.HOME_Z, self.cutLow, self.cutHigh, front)
		end
		local points = self:commanderPoints(front)
		if points > self.pointCount then
			--order 95: where the team next to us has a point ahead too, its line and ours are not the same: there our
			--section goes at least as far as without the points, or a stretch between the two may be of nobody. Asked
			--before the line is made again: ahead is measured from the one of the alliance
			local low = before and (self:commanderAhead(before, front) or self:pushAhead(before, front)) and self.cutLow
			local high = after and (self:commanderAhead(after, front) or self:pushAhead(after, front)) and self.cutHigh
			self.pointCount = points
			self.lineCount = self:joinPoints(points)
			self:makeCuts()
			self.cutLow = low and math.min(low, self.cutLow) or self.cutLow
			self.cutHigh = high and math.max(high, self.cutHigh) or self.cutHigh
		end
		local LIST = self.FRONT_CELLS
		count, changed = self:lineCells(LIST, self.FRONT_X, self.FRONT_Z, self.cutLow, self.cutHigh, front)
		if front then
			self:ownFrontLine()
		end
	end
	self.frontCount = count
	if changed or count ~= oldCount then
		self.lineChanges = self.lineChanges + 1
		self:lineLine()
		if not self.front then
			self:drawFront() --TO DELETE
		end
		self:DrawDebug()
	end
	if self.front and self.frontsChanged then
		self.frontsChanged = false
		self:drawFronts() --TO DELETE
	end
end

--the cells of the section with no defence of the ground (AlliesAM:CellDefence)
function TacticTM:uncoveredCells()
	local alliesam, uncovered = self.ai.alliesam, 0
	for n = 1, self.frontCount do
		uncovered = uncovered + (alliesam:CellDefence(self.teamId, self.FRONT_CELLS[n]) > 0 and 0 or 1)
	end
	return uncovered
end

--"[SGO bb] <frame> <team> line points=7 on=4 cells=6 uncovered=2 enemy=4100,3900 known=yes"
function TacticTM:lineLine()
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

--order 155: "[SGO bb] <frame> <team> linefront front=2 fronts=3 kind=land points=9 on=3 cells=11 own=yes": with a line for
--each front, the one of a front when its cells change, whosever they are: of our front, as we have it, and, by one team for the alliance
--(FrontsAM:Writes), of the ones of no team. points: the ones on that front
function TacticTM:lineFrontLine(front, L)
	local frontsam, own = self.ai.frontsam, front == self.front
	if not DebugGM.BLACKBOX or not own and (frontsam:HasTeam(front) or not frontsam:Writes(self.teamId)) then
		return
	end
	local text = "front=%d fronts=%d kind=%s points=%d on=%d cells=%d own=%s"
	local FRONTS, on = frontsam.FRONTS, math.max(L.count - 2, 0)
	text = string.format(text, front, #FRONTS, FRONTS[front].kind, L.points, on, L.cells, own and "yes" or "no")
	DebugGM.BB(spGetGameFrame(), self.teamId, "linefront", text)
end

--TO DELETE (pandaro, order 36): the drawing of the front with markers is only for watching the games; it goes,
--with its call in makeLine, self.MARKS and DebugGM.LINES.front, when pandaro says so
--the part of the line of the team and its cuts with markers on the map, for this client only (DebugGM.LINES.front):
--the old ones erased. The teams of SGO together draw the line
function TacticTM:drawFront()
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

function TacticTM:drawCells(front, XS, ZS, count, whose) --TO DELETE: a line through the cells of a front, but where they part
	local near = (2 * self.ai.gridgm.gridSize) ^ 2
	local label = string.format("front %d %s", front, whose)
	for n = 1, count - 1 do
		if Toolbox.DistanceSquared(XS[n], ZS[n], XS[n + 1], ZS[n + 1]) <= near then
			markLine(self.MARKS, XS[n], ZS[n], XS[n + 1], ZS[n + 1], n == 1 and label or nil)
		end
	end
end

--TO DELETE: drawFront with a line for each front: our section, and, by one team, the lines of the fronts of no team
function TacticTM:drawFronts()
	if not DebugGM.LINES.front or not Spring.MarkerAddLine then
		return
	end
	eraseMarks(self.MARKS)
	self:drawCells(self.front, self.FRONT_X, self.FRONT_Z, self.frontCount, "team " .. self.teamId)
	local frontsam = self.ai.frontsam
	for front = 1, #frontsam.FRONTS do
		local L = self.FRONT_LINES[front]
		if front ~= self.front and not frontsam:HasTeam(front) and frontsam:Writes(self.teamId) then
			self:drawCells(front, L.CELL_X, L.CELL_Z, L.cells, "no team")
		end
	end
end

--TO DELETE (order 43): a line from the group to the spot of a push while it goes (DebugGM.LINES.front); nil x
--erases it
function TacticTM:DrawPush(x, z, spotX, spotZ)
	if not DebugGM.LINES.front or not Spring.MarkerAddLine then
		return
	end
	eraseMarks(self.PUSH_MARKS)
	if x then
		markLine(self.PUSH_MARKS, x, z, spotX, spotZ, "push " .. self.teamId)
	end
end

--on the channel of TacticTM: the cells of the section
function TacticTM:drawLine()
	local grid = self.ai.gridgm
	for n = 1, self.frontCount do
		grid:DrawCell(self.map, self.FRONT_CELLS[n], Toolbox.COLOURS.red, "front " .. n, DebugGM.CHANNELS.tactictm)
	end
end
