--the target of the army (order 104, pandaro; the rules of the builders as before: order 110), methods of TacticTM.
--In the race (raceCells, once a frame): all the cells of the grid past our line (BehindLine false), empty ones too, that the
--builder of the faction reaches from the middle of our base (MapGM:Reachable) and seen once at least (ScoutedAM:Seen; one
--with an enemy known always). The lane of the team does not count for the army: two teams may choose the same cell. In it
--anyway: the cell of a building order beyond the line (callCandidates, order 90) and, the push arrived, the one of its
--target (raceHeld, order 72).
--The vote (voteCells) is the sum of the items of ITEMS, each from 0 to 1, all of weight 1; the farthest and the highest are
--always among the cells voted together:
--  near     near the army: 1 - the distance / the farthest
--  line     near our section of the line: the same
--  half     half way from the army to the goal: 1 - |2r - 1|, r the distance from the army over it and the one from the
--           goal. The goal: the enemy of the line (enemyX, enemyZ: their base)
--  choke    an open choke in it (StaticAM:OpenChokes, of all the teams of the alliance): near the army, over the farthest
--           open choke; 1 if it is the only one
--  breach   a cell of an open breach (OpenBreach, the same): near the army, over the farthest one; 1 if the only one
--  cover    it covers an extractor spot not ours: near the army, over the farthest one covered; 1 if the only one. It
--           covers the ones in it and in the cells next to it that are not closer than it to the goal
--  traffic  where the enemy passes (StaticAM:Traffic)
--  nano     1 under a nano turret of ours (StaticTM:nanoItem)
--  away     far from the closest blob of the enemy of the ground: the distance / the most; 1 with none known
--  holds    1 with a spot of metal or a geothermal one not ours in it
--  safe     no fire of the enemy buildings known: 1 - THREAT_STATIC of the ground / the most
--  armed    the metal of the armed enemies known in it (buildings, mobile, remembered; no planes) / the most, * the boldness, 1
--           at most
--  unarmed  the metal of the unarmed ones / the most
--  home     near the middle of our base: 1 - the distance / the farthest
--First the vote, then the look (pushVote): a cell with a call goes before the others, with no look; else from the highest
--vote the first cell that the army wins (targetWins), not ours already (isHeld, order 109), not the one of the last push
--ended with no builder (pushSkip) and, where there is something to build, with a builder that may go (pushBuilder), is
--the target (mayTake). The ones after it are not looked at; none: no push. Not the target of a push arrived with nothing to
--do (empty).
--On the march (marchVote, order 104, 4) only the cells of the race that come in our sight now are voted, together with the
--target, and only among themselves: the first with a higher vote than the target that the army may take is the new target. A
--cell is looked at once in a push, when it comes in sight; the ones in sight at the start are not. Not one with a call: it
--waits for the end of the push (order 90)
--targetWins: localRatio there times the trust (targetRatio) over twice holdRatio (order 102: tactic_push.lua). The trust in
--what we know of the cell, from 0 to 1 (Trust): 1 - the age of it (ScoutedAM:SeenAge; 0 if its centre is in our sight or
--radar now, as ScoutedAM:Known: order 68) over the time of the game, times arrival / (arrival + age) (order 73, pandaro;
--arrival = the seconds the closest enemy army takes to come there: the closest blob of the ground that hits the ground, its
--distance over its speed; 1 with none known, or its speed not known); 1 with an enemy building known there (order 95):
--it does not expire. It is for the start and the gather only: after it the push goes by localRatio alone
--The black box: a line pushvote at every choice (pushVoteLine)

local mathMax, mathMin, mathSqrt, mathAbs = math.max, math.min, math.sqrt, math.abs
local HUGE = math.huge

local ITEMS = {
	"near",
	"line",
	"half",
	"choke",
	"breach",
	"cover",
	"traffic",
	"nano",
	"away",
	"holds",
	"safe",
	"armed",
	"unarmed",
	"home",
}
TacticTM.TARGET_ITEMS = ITEMS

function TacticTM:initTargets()
	self.CELL_TARGETS = {} ---@type table<integer, table> cell -> its record, made once: what raceCells found, its items, its vote
	self.RACE = {} ---@type table[] the records in the race, after pushVote by the vote
	self.raceCount = 0 ---@type integer how many in RACE
	self.raceFrame = -1 ---@type integer the frame of RACE
	self.votePass = 0 ---@type integer the voteCells so far
	self.checked = 0 ---@type integer the cells looked at by the last vote (targetWins)
	self.VOTED, self.votedCount = self.RACE, 0 ---@type table[], integer the cells of the last vote, by it, and how many
	self.MARCH, self.march = {}, 0 ---@type table[], integer the cells of marchVote; the pushes so far
	--the spots and the geos not ours (BuildingsTM:OpenSpots, OpenGeos) of the last raceCells
	self.OPEN_SPOTS, self.OPEN_GEOS = {}, {} ---@type integer[], integer[]
	self.openSpots, self.openGeos = 0, 0 ---@type integer, integer
	self.BLOB_SPEED = {} ---@type table<integer, number> blob ID -> its speed, for a vote (enemyArrival)
	self.LOOKED = {} ---@type table a cell as a target, to look at its point (isHeld)
end

local function distance(ax, az, bx, bz)
	return mathSqrt(Toolbox.DistanceSquared(ax, az, bx, bz))
end

-- the race

--the cell i in the race, but for being seen: its record, what does not go by the army looked at; nil if it is not. With
--forced (a call, the target of the push arrived) wherever it is
function TacticTM:raceCell(i, UNIT, baseX, baseZ, forced)
	local ai = self.ai
	local POS = ai.gridgm.CELLS[i].POS
	local x, z = POS.x, POS.z
	local past = forced or self:BehindLine(x, z) == false
	local open = past and ai.mapgm:Reachable(UNIT.mtype, baseX, baseZ, x, z)
	if not (open or forced) then
		return nil
	end
	local T = self.CELL_TARGETS[i]
	if not T then
		T = { i = i, x = x, z = z, centreX = x, centreZ = z, ITEMS = {} }
		self.CELL_TARGETS[i] = T
	end
	local _, _, line = self:ClosestFront(x, z)
	local BLOB, away = ai.enemyam:ClosestBlob("G", x, z)
	T.lineD, T.homeD = mathSqrt(line or 0), distance(x, z, baseX, baseZ)
	T.goalD = distance(x, z, self.enemyX, self.enemyZ)
	T.awayD = BLOB and mathSqrt(away) or nil
	T.traffic, T.nano = ai.staticam:Traffic(i), ai.statictm:nanoItem(x, z)
	T.fire = ai.enemyam.THREAT_STATIC.G:Get(i)
	T.armed, T.unarmed, T.holds, T.breach, T.choke = 0, 0, 0, false, nil
	T.open, T.built, T.known, T.call = open, false, false, self.CALL_AT[i]
	return T
end

--the cells in the race in RACE, and how many (see the top); 0 without the builder of the faction or the middle of the base
function TacticTM:raceCells()
	local ai, RACE, count = self.ai, self.RACE, 0
	local frame = Spring.GetGameFrame()
	if self.raceFrame == frame then
		return self.raceCount
	end
	self.raceFrame = frame
	for id in pairs(self.BLOB_SPEED) do
		self.BLOB_SPEED[id] = nil
	end
	local FACTION = ai.builderstm and ai.builderstm.FACTION ---@type table?
	local UNIT = FACTION and ai.armygm.UNITS[FACTION.builder] ---@type table?
	local baseX, baseZ = ai.alliesam:Base(self.teamId)
	local held = self.phase == "arrive" and self.PUSH and self.PUSH.i or nil ---@type integer?
	self:callCandidates()
	for i = 1, UNIT and baseX and ai.gridgm.gridArea or 0 do
		local T = self:raceCell(i, UNIT, baseX, baseZ, self.CALL_AT[i] ~= nil or i == held)
		if T then
			T.raceFrame, count = frame, count + 1
			RACE[count] = T
		end
	end
	if count > 0 then
		self:raceEnemies()
		self:raceOpen()
		self.openSpots = ai.buildingstm:OpenSpots(UNIT, baseX, baseZ, self.OPEN_SPOTS)
		self.openGeos = ai.buildingstm:OpenGeos(UNIT, baseX, baseZ, self.OPEN_GEOS)
		self:raceHolds(ai.buildingstm.SPOTS, self.OPEN_SPOTS, self.openSpots)
		self:raceHolds(ai.buildingstm.GEOS, self.OPEN_GEOS, self.openGeos)
		self:raceHeld(self:raceAt(held), self.PUSH)
	end
	local seen = 0
	for n = 1, count do
		local T = RACE[n]
		if T.known or T.call or T.i == held or ai.scoutedam:Seen(T.i) then
			seen = seen + 1
			RACE[seen] = T
		else
			T.raceFrame = nil
		end
	end
	Toolbox.ClearTail(RACE, seen)
	self.raceCount = seen
	return seen
end

function TacticTM:raceAt(i) --the record of the cell i if it is in the race of this frame, else nil
	local T = i and self.CELL_TARGETS[i]
	return T and T.raceFrame == self.raceFrame and T or nil
end

--an enemy known of type UNIT in the cell i: its metal, in the record of the cell
local function addEnemy(self, i, UNIT)
	local T = self:raceAt(i)
	if T and type(UNIT) == "table" and (UNIT.isImmobile or UNIT.mtype ~= "air") then
		local armed = (UNIT.maxRange or 0) > 0
		T.armed = T.armed + (armed and UNIT.metalCost or 0)
		T.unarmed = T.unarmed + (armed and 0 or UNIT.metalCost)
		T.known, T.built = true, T.built or UNIT.isImmobile or false
	end
end

--the enemies known: the buildings seen, the mobile ones with their type, the ones remembered, but where they are no more
function TacticTM:raceEnemies()
	local enemyam = self.ai.enemyam
	for _, BUILDING in pairs(enemyam.STATICS) do
		addEnemy(self, BUILDING.INDEX, BUILDING.UNIT)
	end
	for _, ENEMY in ipairs(enemyam.LIST) do
		addEnemy(self, ENEMY.INDEX, ENEMY.UNIT)
	end
	for _, GONE in pairs(enemyam.MEMORY) do
		if not GONE.out then
			addEnemy(self, GONE.INDEX, GONE.UNIT)
		end
	end
end

function TacticTM:raceOpen() --the open breaches and the open chokes of the teams of the alliance
	local staticam, grid = self.ai.staticam, self.ai.gridgm
	for _, team in ipairs(self.ai.alliesam.TEAMS) do
		local BREACH = staticam:OpenBreach(team)
		for n = 1, BREACH.count do
			local T = self:raceAt(grid:RawPosToIndex(BREACH.X[n], BREACH.Z[n]))
			if T then
				T.breach = true
			end
		end
		local CHOKES = staticam:OpenChokes(team)
		for n = 1, CHOKES.count do
			local T = self:raceAt(grid:RawPosToIndex(CHOKES.X[n], CHOKES.Z[n]))
			if T then
				T.choke, T.chokeX, T.chokeZ, T.chokeWidth = true, CHOKES.X[n], CHOKES.Z[n], CHOKES.W[n]
			end
		end
	end
end

function TacticTM:raceHolds(PLACES, OPEN, count) --the cells with a spot, or a geo, not ours
	for n = 1, count do
		local spot = PLACES[OPEN[n]]
		local T = self:raceAt(self.ai.gridgm:RawPosToIndex(spot.x, spot.z))
		if T then
			T.holds = 1
		end
	end
end

--the target PUSH of the push arrived, T its record in the race, nil if none: what it had when it was chosen counts still,
--promised to a builder or not (order 72)
function TacticTM:raceHeld(T, PUSH)
	if T then
		T.holds = PUSH.spotCount + PUSH.geoCount > 0 and 1 or T.holds
		T.breach = T.breach or PUSH.breach > 0
		if PUSH.choke > 0 then
			T.choke, T.chokeX, T.chokeZ, T.chokeWidth = true, PUSH.chokeX, PUSH.chokeZ, PUSH.chokeWidth
		end
	end
end

-- the vote

local function near(far, most) --1 for the closest place there is, 0 for the farthest
	return most > 0 and 1 - far / most or 1
end

local function part(value, most)
	return most > 0 and value / most or 0
end

--for a choke, a breach or a spot, far from the army, of count of them: 0 with none (far nil), 1 for the only one
local function nearOf(far, most, count)
	return far and (count == 1 and 1 or near(far, most)) or 0
end

--the spots not ours covered by the first count cells of LIST (see the top): coverD of every cell, how far from x, z the
--closest one it covers is; the farthest of them, and how many
function TacticTM:coverCells(LIST, count, x, z)
	local pass, grid, SPOTS = self.votePass + 1, self.ai.gridgm, self.ai.buildingstm.SPOTS
	self.votePass = pass
	for n = 1, count do
		LIST[n].pass, LIST[n].coverD = pass, nil
	end
	local most, covered = 0, 0
	for n = 1, self.openSpots do
		local spot = SPOTS[self.OPEN_SPOTS[n]]
		local i = grid:RawPosToIndex(spot.x, spot.z)
		local POS, NEXT = grid.CELLS[i].POS, grid.NEIGHBOURS[i]
		local goal, far = distance(POS.x, POS.z, self.enemyX, self.enemyZ), distance(x, z, spot.x, spot.z)
		local any = false
		for k = 0, #NEXT do
			local T = self.CELL_TARGETS[k == 0 and i or NEXT[k]]
			if T and T.pass == pass and T.goalD <= goal then
				T.coverD, any = mathMin(T.coverD or HUGE, far), true
			end
		end
		if any then
			most, covered = mathMax(most, far), covered + 1
		end
	end
	return most, covered
end

--the vote of the first count cells of LIST, in the race, for an army at x, z: their items and vote (see the top)
function TacticTM:voteCells(LIST, count, x, z)
	local bold = mathMin(1, self.ai.controlam:BoldNow(self.teamId))
	local armyMost, lineMost, homeMost, awayMost = 0, 0, 0, 0
	local fireMost, armedMost, unarmedMost = 0, 0, 0
	local chokeMost, chokes, breachMost, breaches = 0, 0, 0, 0
	for n = 1, count do
		local T = LIST[n]
		T.armyD = distance(x, z, T.x, T.z)
		armyMost, lineMost = mathMax(armyMost, T.armyD), mathMax(lineMost, T.lineD)
		homeMost, awayMost = mathMax(homeMost, T.homeD), mathMax(awayMost, T.awayD or 0)
		fireMost, armedMost = mathMax(fireMost, T.fire), mathMax(armedMost, T.armed)
		unarmedMost = mathMax(unarmedMost, T.unarmed)
		T.chokeD = T.choke and distance(x, z, T.chokeX, T.chokeZ) or nil
		if T.choke then
			chokeMost, chokes = mathMax(chokeMost, T.chokeD), chokes + 1
		end
		if T.breach then
			breachMost, breaches = mathMax(breachMost, T.armyD), breaches + 1
		end
	end
	local coverMost, covered = self:coverCells(LIST, count, x, z)
	for n = 1, count do
		local T = LIST[n]
		local V, way = T.ITEMS, T.armyD + T.goalD
		V.near, V.line, V.home = near(T.armyD, armyMost), near(T.lineD, lineMost), near(T.homeD, homeMost)
		V.half = way > 0 and 1 - mathAbs(2 * T.armyD / way - 1) or 0
		V.choke = nearOf(T.chokeD, chokeMost, chokes)
		V.breach = nearOf(T.breach and T.armyD, breachMost, breaches)
		V.cover = nearOf(T.coverD, coverMost, covered)
		V.traffic, V.nano, V.holds = T.traffic, T.nano, T.holds
		V.away = T.awayD and part(T.awayD, awayMost) or 1
		V.safe = 1 - part(T.fire, fireMost)
		V.armed, V.unarmed = part(T.armed, armedMost) * bold, part(T.unarmed, unarmedMost)
		local vote = 0
		for k = 1, #ITEMS do
			vote = vote + V[ITEMS[k]]
		end
		T.vote = vote
	end
end

local function byVote(a, b)
	if a.vote ~= b.vote then
		return a.vote > b.vote
	end
	return a.i < b.i
end

--the first count cells of LIST voted for the army of LINE, and by the vote, the best first: the last vote (VOTED)
function TacticTM:voteOn(LINE, LIST, count)
	self.VOTED, self.votedCount, self.checked = LIST, count, 0
	if count > 0 then
		self.ai.controlam:MakeBold(self.teamId, Spring.GetGameFrame())
		self:voteCells(LIST, count, LINE.x, LINE.z)
		table.sort(LIST, byVote)
	end
end

--the cell T of the race may be the target (see the top); else false, and why: estimate, or nobuilder if only that is missing
function TacticTM:mayTake(LINE, T)
	if not self:targetWins(LINE, T) or T.i == self.pushSkip or self:isHeld(T) then
		return false, "estimate"
	end
	local builds = T.holds > 0 or T.breach or T.choke
	return not builds or self:pushBuilder(), "nobuilder"
end

--the target of the army of LINE (see the top): how many cells in the race, the target, nil if none, and why (estimate,
--nobuilder). RACE by the vote, the best first
function TacticTM:pushVote(LINE)
	local count, RACE = self:raceCells(), self.RACE
	self:voteOn(LINE, RACE, count)
	if count == 0 then
		return 0, nil, nil
	end
	for n = 1, count do
		if RACE[n].call then
			self.checked = 1
			self:targetWins(LINE, RACE[n]) --its count, for the lines
			return count, RACE[n], nil
		end
	end
	local why, done = "estimate", self.phase == "arrive" and self.PUSH and self.PUSH.empty and self.PUSH.i
	for n = 1, count do
		self.checked = n
		local take, no = self:mayTake(LINE, RACE[n])
		if take and RACE[n].i ~= done then
			return count, RACE[n], nil
		elseif not take and no == "nobuilder" then
			why = no
		end
	end
	return count, nil, why
end

--the cells of the race that come in our sight now, the first time in this push, in MARCH; how many
function TacticTM:comeInSight()
	local MARCH, count = self.MARCH, 0
	for n = 1, self:raceCells() do
		local T = self.RACE[n]
		if T.march ~= self.march and not T.call and self.ai.scoutedam:InSight(T.i) then
			T.march, count = self.march, count + 1
			MARCH[count] = T
		end
	end
	Toolbox.ClearTail(MARCH, count)
	return count
end

function TacticTM:marchStart() --a push starts: the cells in our sight are looked at already
	self.march = self.march + 1
	self:comeInSight()
end

--the vote on the march (see the top): the new target, nil if it stays the one of the push, and the vote of that one. None
--with no cell that comes in sight, or with the target no more past the line
function TacticTM:marchVote(LINE)
	local count, MARCH, CURRENT = self:comeInSight(), self.MARCH, self:raceAt(self.PUSH.i)
	if count == 0 or not CURRENT or count == 1 and MARCH[1] == CURRENT then
		return nil, 0
	end
	local with, fresh = false, count
	for n = 1, count do
		with = with or MARCH[n] == CURRENT
	end
	if with then
		fresh = fresh - 1
	else
		count = count + 1
		MARCH[count] = CURRENT
	end
	self:voteOn(LINE, MARCH, count)
	local best = nil ---@type table?
	for n = 1, count do
		if best or MARCH[n].vote <= CURRENT.vote then
			break
		end
		self.checked = n
		best = self:mayTake(LINE, MARCH[n]) and MARCH[n] or nil
	end
	self:marchLine(LINE, fresh, best)
	if not best then
		self:pushVoteLine("march", Spring.GetGameFrame())
	end
	return best, CURRENT.vote
end

--"[SGO bb] <frame> <team> march new=3 from=812 to=845 row=lose-win units=6 vote=7.10 best=8.02" at every vote on the march
--(order 110): the cells that came in sight, the target and the one after the vote (the same if it stays), the row of the
--table (the target won or lost: targetLost; the cells with a higher vote: win if one may be taken, lose if none, lower
--with none), the units of the army, the vote of the target and the highest one
function TacticTM:marchLine(LINE, fresh, best)
	if not DebugGM.BLACKBOX then
		return
	end
	local T = self.PUSH ---@type table
	local vote, most = self:raceAt(T.i).vote, self.VOTED[1].vote
	local row = self:targetLost(LINE, T) and "lose-" or "win-"
	row = row .. (best and "win" or most > vote and "lose" or "lower")
	local text = "new=%d from=%d to=%d row=%s units=%d vote=%.2f best=%.2f"
	text = string.format(text, fresh, T.i, best and best.i or T.i, row, LINE.count, vote, most)
	DebugGM.BB(Spring.GetGameFrame(), self.teamId, "march", text)
end

-- the look

--the trust in what we know of a cell, from 0 to 1 (order 73): (1 - age / time) * arrival / (arrival + age); age, time of
--the game and the seconds the closest enemy army takes to come (nil: none, or its speed not known: the factor is 1).
--Not asked for a cell with an enemy building known (targetWins)
function TacticTM.Trust(age, time, arrival)
	local share
	if time <= 0 then
		share = age <= 0 and 1 or 0
	else
		share = mathMin(1, mathMax(0, 1 - age / time))
	end
	if not arrival or arrival == HUGE or age <= 0 then
		return share
	end
	return share * arrival / (arrival + age)
end

--the seconds the closest enemy army (a blob of the ground that hits the ground) takes to come to x, z; nil if none, or
--if its speed is not known. The speeds of the blobs (EnemyAM:Speed) kept in BLOB_SPEED for a vote
function TacticTM:enemyArrival(x, z)
	local best, least = self.ai.enemyam:ClosestBlob("G", x, z, nil, "G")
	if not best then
		return nil
	end
	local speed = self.BLOB_SPEED[best.id]
	if not speed then
		speed = self.ai.enemyam:Speed(best)
		self.BLOB_SPEED[best.id] = speed
	end
	return speed > 0 and mathSqrt(least) / speed or nil
end

--a push may go to T, a cell in the race or the target of a gather: localRatio there times the trust (targetRatio) over
--twice holdRatio
function TacticTM:targetWins(LINE, T)
	local scoutedam, READ = self.ai.scoutedam, self:readAt("target", LINE, T.centreX, T.centreZ)
	T.trust = 1
	if not T.built then
		local age = scoutedam:Known(T.i) and 0 or scoutedam:SeenAge(T.i) / Toolbox.SECOND --seen now: 0 (order 68)
		T.trust = TacticTM.Trust(age, self.ai.game:Frame() / Toolbox.SECOND, self:enemyArrival(T.centreX, T.centreZ))
	end
	T.targetRatio = T.trust > 0 and READ.localRatio * T.trust or 0
	return T.targetRatio > 2 * READ.holdRatio
end

--the place of the cell T of the race is ours already (order 109, pandaro): a tower of the alliance finished covers the
--point it would have as a target, and no enemy but a plane is known in it: seen, or remembered and not found gone
function TacticTM:isHeld(T)
	if T.known then
		return false
	end
	local LOOKED, alliesam = self:targetOf(T, self.LOOKED), self.ai.alliesam
	for _, team in ipairs(alliesam.TEAMS) do
		if alliesam:TeamCovers(team, "G", LOOKED.x, LOOKED.z, true) then
			return true
		end
	end
	return false
end

-- the target

--we build there: a spot (free or of the enemy), a geo, the breach, a choke (the builder of the push is needed); a call,
--by who made it (order 90)
function TacticTM.TargetBuilds(T)
	return T.call ~= nil or T.spotCount + T.geoCount + T.breach + T.choke > 0
end

--the places of LIST (keys of PLACES) in the cell i, in OUT; how many
local function placesIn(grid, PLACES, LIST, count, i, OUT)
	local found = 0
	for n = 1, count do
		local spot = PLACES[LIST[n]]
		if grid:RawPosToIndex(spot.x, spot.z) == i then
			found = found + 1
			OUT[found] = LIST[n]
		end
	end
	Toolbox.ClearTail(OUT, found)
	return found
end

--the cell FROM of the race as a target, in TO (a table of its own, kept while it is one), with its spots and geos not ours;
--its point: the one of the building of its call, else its first spot, else its first geo, else the neck of its choke, else
--the centre of the cell; empty: nothing to build nor to destroy there (pushFinished). The army goes to the centre (goX,
--goZ), to its point if that one is not reached: near an edge of the cell its median point may never be in it. TO
function TacticTM:targetOf(FROM, TO)
	local grid, buildingstm = self.ai.gridgm, self.ai.buildingstm
	TO.i, TO.centreX, TO.centreZ, TO.built, TO.call = FROM.i, FROM.x, FROM.z, FROM.built, FROM.call
	TO.vote, TO.trust, TO.targetRatio = FROM.vote, FROM.trust, FROM.targetRatio
	TO.breach, TO.choke = FROM.breach and 1 or 0, FROM.choke and 1 or 0
	TO.chokeX, TO.chokeZ, TO.chokeWidth = FROM.chokeX, FROM.chokeZ, FROM.choke and FROM.chokeWidth or 0
	TO.SPOTS, TO.GEOS = TO.SPOTS or {}, TO.GEOS or {}
	TO.spotCount = placesIn(grid, buildingstm.SPOTS, self.OPEN_SPOTS, self.openSpots, FROM.i, TO.SPOTS)
	TO.geoCount = placesIn(grid, buildingstm.GEOS, self.OPEN_GEOS, self.openGeos, FROM.i, TO.GEOS)
	local PLACE = TO.spotCount > 0 and buildingstm.SPOTS[TO.SPOTS[1]] or buildingstm.GEOS[TO.GEOS[1]]
	TO.x, TO.z = FROM.x, FROM.z
	if FROM.call then
		TO.x, TO.z = FROM.call.x, FROM.call.z
	elseif PLACE then
		TO.x, TO.z = PLACE.x, PLACE.z
	elseif FROM.choke then
		TO.x, TO.z = FROM.chokeX, FROM.chokeZ
	end
	TO.goX, TO.goZ = FROM.open and FROM.x or TO.x, FROM.open and FROM.z or TO.z
	TO.kind = TacticTM.KindOf(TO, FROM)
	TO.empty = self:pushFinished(TO)
	return TO
end

--what the cell FROM of the target T has, as "mex+breach", for the black box: mex, geo, breach, choke, enemy; empty with none
function TacticTM.KindOf(T, FROM)
	local name = T.spotCount > 0 and "mex" or ""
	name = name .. (T.geoCount > 0 and "+geo" or "") .. (T.breach > 0 and "+breach" or "")
	name = name .. (T.choke > 0 and "+choke" or "") .. (FROM.known and "+enemy" or "")
	return name == "" and "empty" or (name:gsub("^%+", ""))
end

--"[SGO bb] <frame> <team> pushvote event=gather cells=412 checked=2 winner=812 kind=mex+enemy ratio=1.60 first=813 vote=8.21
--near=0.80 line=0.90 ..." at every choice of the target (event: gather, switch, start, march): the cells in the race, the ones
--looked at, the target, what it has and its targetRatio; the first of the vote, its vote and its items (ITEMS). On the
--march the cells voted: switch, or march if the target stays
function TacticTM:pushVoteLine(event, frame)
	local T, FIRST = self.PUSH or self.GATHER, self.VOTED[1]
	if not DebugGM.BLACKBOX or not FIRST then
		return
	end
	local text = "event=%s cells=%d checked=%d winner=%d kind=%s ratio=%.2f first=%d vote=%.2f"
	local ratio = mathMin(T.targetRatio or 0, 99)
	text = string.format(text, event, self.votedCount, self.checked, T.i, T.kind, ratio, FIRST.i, FIRST.vote)
	for _, item in ipairs(ITEMS) do
		text = text .. string.format(" %s=%.2f", item, FIRST.ITEMS[item])
	end
	DebugGM.BB(frame, self.teamId, "pushvote", text)
end
