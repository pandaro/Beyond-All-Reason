shard_include("front_line")

--the line of the enemy (order 150, pandaro), methods of ControlAM: the algorithm of ours (FrontLine), turned round: the
--points are the extractors and the towers of the ground of the enemy that we have seen (EnemyAM.STATICS), ahead is
--toward us (EnemyWay). None seen: one point, the middle of their bases. One for the alliance, made again when one of
--those buildings is seen or dies (EnemyAM.pointVersion) and, with none seen, when the middle of their bases is another;
--by who asks for it. No choice of the defence reads it: the black box does (ForecastTM:CrossTurn, linesLines), and the
--raid (RaiderTM)

function ControlAM:initEnemyLine()
	self.THEIRS = { X = {}, Z = {}, ON = {}, ACROSS = {}, LX = {}, LZ = {} } ---@type table<string, number[]>
	self.theirPoints, self.theirCount = 0, 0 ---@type integer, integer the buildings seen, and the points of the line
	self.theirWayX, self.theirWayZ = -1, 0 ---@type number, number toward us, of length 1
	self.theirVersion = nil ---@type integer? the pointVersion it was made at
end

function ControlAM:enemyLineCheck()
	local version, THEIRS = self.ai.enemyam.pointVersion, self.THEIRS
	if version == self.theirVersion and self.theirPoints > 0 then
		return
	end
	local wayX, wayZ, enemyX, enemyZ = self:EnemyWay()
	if not wayX or version == self.theirVersion and THEIRS.X[1] == enemyX and THEIRS.Z[1] == enemyZ then
		return
	end
	self.theirVersion, self.theirWayX, self.theirWayZ = version, -wayX, -wayZ
	local XS, ZS, count = THEIRS.X, THEIRS.Z, 0
	for _, BUILDING in pairs(self.ai.enemyam.STATICS) do
		if FrontLine.IsPoint(BUILDING.UNIT) then
			count = count + 1
			XS[count], ZS[count] = BUILDING.POS.x, BUILDING.POS.z
		end
	end
	self.theirPoints = count
	if count == 0 then
		XS[1], ZS[1], count = enemyX, enemyZ, 1
	end
	Toolbox.ClearTail(XS, count)
	Toolbox.ClearTail(ZS, count)
	local on = FrontLine.On(XS, ZS, count, -wayX, -wayZ, THEIRS.ON, THEIRS.ACROSS)
	self.theirCount = FrontLine.Join(self.ai.gridgm, XS, ZS, THEIRS.ON, on, -wayX, -wayZ, THEIRS.LX, THEIRS.LZ)
end

--how far x, z is ahead of the line of the enemy, toward us; negative behind it, in their land; nil without a base of
--ours
function ControlAM:EnemyAhead(x, z)
	self:enemyLineCheck()
	if self.theirCount == 0 then
		return nil
	end
	local THEIRS = self.THEIRS
	return FrontLine.Ahead(THEIRS.LX, THEIRS.LZ, self.theirCount, self.theirWayX, self.theirWayZ, x, z)
end

-- the black box: how the two lines are made (order 151, pandaro), by the measures of the lines of the players

local function newLine(wayX, wayZ)
	return { X = {}, Z = {}, TOWER = {}, ON = {}, ACROSS = {}, LX = {}, LZ = {}, wayX = wayX, wayZ = wayZ }
end

--the line of the alliance as it is built: the algorithm of both on its extractors and towers of the ground finished,
--without the commanders, the pushes and the points fallen that TacticTM adds to it
function ControlAM:builtLine(wayX, wayZ)
	local alliesam, LINE, count = self.ai.alliesam, newLine(wayX, wayZ), 0
	for _, team in ipairs(alliesam.TEAMS) do
		for _, class in ipairs(alliesam.DEAD[team] and {} or { "mex", "turret" }) do
			for _, CARD in ipairs(alliesam:List(team, class)) do
				if CARD.finished and CARD.x and FrontLine.IsPoint(CARD.UNIT) then
					count = count + 1
					LINE.X[count], LINE.Z[count], LINE.TOWER[count] = CARD.x, CARD.z, class == "turret"
				end
			end
		end
	end
	return self:lineOf(LINE, count)
end

function ControlAM:seenLine(wayX, wayZ) --the one of the enemy, of what is seen of it
	local LINE, count = newLine(-wayX, -wayZ), 0
	for _, BUILDING in pairs(self.ai.enemyam.STATICS) do
		if FrontLine.IsPoint(BUILDING.UNIT) then
			count = count + 1
			LINE.X[count], LINE.Z[count], LINE.TOWER[count] =
				BUILDING.POS.x, BUILDING.POS.z, BUILDING.UNIT.category == "turret"
		end
	end
	return self:lineOf(LINE, count)
end

function ControlAM:lineOf(LINE, count)
	LINE.points = count
	LINE.on = FrontLine.On(LINE.X, LINE.Z, count, LINE.wayX, LINE.wayZ, LINE.ON, LINE.ACROSS)
	LINE.count =
		FrontLine.Join(self.ai.gridgm, LINE.X, LINE.Z, LINE.ON, LINE.on, LINE.wayX, LINE.wayZ, LINE.LX, LINE.LZ)
	return LINE
end

--the towers on the line, the widest stretch across between two points of it next to each other, and the part of it,
--from the first point to the last, before the first tower and after the last one (1: no tower)
local function towersOn(LINE)
	local ON, ACROSS, towers, widest, first, last = LINE.ON, LINE.ACROSS, 0, 0, nil, nil
	for n = 1, LINE.on do
		widest = n > 1 and math.max(widest, ACROSS[ON[n]] - ACROSS[ON[n - 1]]) or widest
		if LINE.TOWER[ON[n]] then
			towers, first, last = towers + 1, first or ACROSS[ON[n]], ACROSS[ON[n]]
		end
	end
	local from, to = ACROSS[ON[1]], ACROSS[ON[LINE.on]]
	local bare = not first and 1 or to > from and (first - from + to - last) / (to - from) or 0
	return towers, widest, bare
end

--the mean of how far ahead the points of LINE are of the line OTHER, by the way of OTHER
local function meanAhead(LINE, OTHER)
	local sum = 0
	for n = 1, LINE.on do
		local p = LINE.ON[n]
		sum = sum + FrontLine.Ahead(OTHER.LX, OTHER.LZ, OTHER.count, OTHER.wayX, OTHER.wayZ, LINE.X[p], LINE.Z[p])
	end
	return sum / LINE.on
end

--"[SGO bb] <frame> <team> lines side=ours points=20 on=9 towers=6 ahead=0.45 widest=0.18 bare=0.10 gap=0.21", and
--side=theirs, of what is seen of it: once a minute, by one team for the alliance: the extractors and towers of the
--ground, how many are on the line and how many of these are towers; how far the points are from the middle of their own
--bases toward the other side, their mean; the widest stretch across between two of them; the part of the line with no
--tower at its two ends (towersOn); the no man's land, the mean of how far the points of each are from the other line
--(under 0: one is past the other). The distances over the one between the bases; - with no point
function ControlAM:linesLines(frame, team)
	local wayX, wayZ, enemyX, enemyZ, _, length = self:EnemyWay()
	if not wayX then
		return
	end
	local OURS, THEIRS, gap = self:builtLine(wayX, wayZ), self:seenLine(wayX, wayZ), "-"
	if OURS.on > 0 and THEIRS.on > 0 then
		gap = string.format("%.3f", (meanAhead(OURS, THEIRS) + meanAhead(THEIRS, OURS)) / 2 / length)
	end
	for side, LINE in pairs({ ours = OURS, theirs = THEIRS }) do
		local text = string.format("side=%s points=%d on=%d", side, LINE.points, LINE.on)
		if LINE.on == 0 then
			text = text .. " towers=0 ahead=- widest=- bare=-"
		else
			local baseX = side == "ours" and enemyX - wayX * length or enemyX
			local baseZ = side == "ours" and enemyZ - wayZ * length or enemyZ
			local ahead = 0
			for n = 1, LINE.on do
				local p = LINE.ON[n]
				ahead = ahead + (LINE.X[p] - baseX) * LINE.wayX + (LINE.Z[p] - baseZ) * LINE.wayZ
			end
			local towers, widest, bare = towersOn(LINE)
			local parts = " towers=%d ahead=%.3f widest=%.3f bare=%.3f"
			text = text .. string.format(parts, towers, ahead / LINE.on / length, widest / length, bare)
		end
		DebugGM.BB(frame, team, "lines", text .. " gap=" .. gap)
	end
end
