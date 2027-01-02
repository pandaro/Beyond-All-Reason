--the target of the army (order 104, pandaro: the army chooses by itself where to go), methods of TacticTM.
--In the race (raceCells, once a frame): the cells of the grid past our line (BehindLine false) that the
--builder of the faction reaches from our lab (roadStart; MapGM:Reachable: the centre, or a spot in it), seen once
--at least (ScoutedAM:Seen; one with an enemy known always), with something: a spot of metal or a geothermal one not ours, an
--open breach, an open choke, an enemy known (order 142, pandaro: an empty one is no target; EMPTY). With none of them that the
--army wins it waits. The lane of the team does not count for the army: two teams may choose the same cell.
--A cell where an enemy commander is known to be is in it whatever it has, reached if he is: the target is he, not the cell
--(order 142, pandaro: tactic_commander.lua)
--The vote (voteCells) is the sum of the items of ITEMS, each from 0 to 1, all of weight 1. Near is 1 - the distance / how
--far our bases are from theirs (order 141, pandaro: ControlAM:EnemyWay, read once a vote), 0 at least: a cell is as near
--whatever is voted with it. Where the map has more than one front near is told by the road of the army, of near, line, home,
--choke, breach and cover (order 155, pandaro: tactic_roads.lua); half stays straight. The highest, and the farthest of away, are among the cells voted together:
--  near     near the army
--  line     near our section of the line
--  half     half way from the army to the goal: 1 - |2r - 1|, r the distance from the army over it and the one from the
--           goal. The goal: the enemy of the line (enemyX, enemyZ: their base)
--  choke    an open choke in it (StaticAM:OpenChokes, of all the teams of the alliance): near the army
--  breach   a cell of an open breach (OpenBreach, the same): near the army
--  cover    it covers an extractor spot not ours: near the army, the closest one. It covers the ones in it and in the cells next to it that are not closer than it to the goal
--  traffic  where the enemy passes (StaticAM:Traffic)
--  nano     1 under a nano turret of ours (StaticTM:nanoItem)
--  away     far from the closest blob of the enemy of the ground: the distance / the most; 1 with none known
--  holds    1 with a spot of metal or a geothermal one not ours in it
--  safe     no fire of the enemy buildings known: 1 - THREAT_STATIC of the ground / the most; without the fire of the ones
--           under way in our sight (EnemyAM:YardFire)
--  armed    the metal of the armed enemies known in it (buildings, mobile, remembered; no planes) / the most, * the boldness, 1
--           at most
--  unarmed  the metal of the unarmed ones / the most; an armed building under way in our sight is one (EnemyAM:UnderWay)
--  home     near the middle of our base
--  commander  an enemy commander is in it: the ones dead, and one, over the ones at the start (order 142, pandaro: of three
--           0.33, then 0.66, the last one 1; comWeight)
--First the vote, then the look (pushVote): from the highest vote the first cell that the army wins (targetWins), not ours
--already (isHeld, order 109), is the target. The ones after it are not looked at; none: no push. A push
--arrived votes so only at the place that it has won, if it wins there large (tactic_victory.lua)
--On the march there is no vote (order 141, pandaro): the cells of the race that come in our sight now (comeInSight) may go on the
--stack of the targets (tactic_stack.lua). A cell is looked at once in a march, when it comes in sight; the ones in sight at
--its start are not; a commander when he comes in sight himself. The whole race is not made for it (order 144, pandaro): of the
--cells not in sight yet in this march it is only asked if they are, and only the ones that are now are looked at
--targetWins: localRatio there times the trust (targetRatio) over twice holdRatio (order 102: tactic_push.lua), less for an
--enemy commander (order 142, pandaro: barOf). For a start,
--from the vote of the gather on, the enemy there is not the one read alone but the guess (order 139, pandaro): the
--memory, the part of the army of the enemy known that the pushes found, of the one known now, never under the one read
--(guessed, tactic_push.lua), against all of ours that would be there, with none read too; on the march only the one read.
--So no push starts that the read stops, but by a correction over 1. With START_FIX, for a start the count is also times
--the correction of the team (order 148, pandaro: ForecastTM: teamFix, how the exchanges went over what was expected; 1
--before the first one). A target that the read wins and the start does not: a line pushstop. The trust in
--what we know of the cell, from 0 to 1 (Trust): 1 - the age of it (ScoutedAM:SeenAge; 0 if its centre is in our sight or
--radar now, as ScoutedAM:Known: order 68) over the time of the game, times arrival / (arrival + age) (order 73, pandaro;
--arrival = the seconds the closest enemy army takes to come there: the closest blob of the ground that hits the ground, its
--distance over its speed; 1 with none known, or its speed not known); 1 with an enemy building known there (order 95):
--it does not expire. It is for the start and the gather only: after it the push goes by localRatio alone
--The black box: a line pushvote at every choice (pushVoteLine), and for a start one targetways, with the exchange in the
--vote (ForecastTM:TargetWays)

local mathMax, mathMin, mathSqrt, mathAbs = math.max, math.min, math.sqrt, math.abs
local HUGE = math.huge
local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame

local START_FIX = 0 --@tune 0 1 1: a start is counted times the correction of the team (targetWins)
TacticTM.START_FIX = START_FIX > 0 ---@type boolean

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
	"commander",
}
TacticTM.TARGET_ITEMS = ITEMS

function TacticTM:initTargets()
	self.CELL_TARGETS = {} ---@type table<integer, table> cell -> its record, made once: what raceCells found, its items, its vote
	self.RACE = {} ---@type table[] the records in the race, after pushVote by the vote
	self.raceCount = 0 ---@type integer how many in RACE
	self.raceFrame, self.raceWhole = -1, false ---@type integer, boolean the frame of RACE; of all the cells, or of some
	self.EMPTY = {} ---@type table[] the cells kept out of RACE because they have nothing (raceCells)
	self.votePass = 0 ---@type integer the voteCells so far
	self.checked = 0 ---@type integer the cells looked at by the last vote (targetWins)
	self.VOTED, self.votedCount = self.RACE, 0 ---@type table[], integer the cells of the last vote, by it, and how many
	self.MARCH, self.march = {}, 0 ---@type table[], integer the cells of comeInSight; the marches so far
	self.UNSEEN, self.LOOK = {}, {} ---@type integer[], integer[] of comeInSight: the cells not in our sight yet in this march; the ones to look at now
	--the spots and the geos not ours (BuildingsTM:OpenSpots, OpenGeos) of the last raceCells
	self.OPEN_SPOTS, self.OPEN_GEOS = {}, {} ---@type integer[], integer[]
	self.openSpots, self.openGeos = 0, 0 ---@type integer, integer
	self.HOLDS = {} ---@type table<integer, integer> cell -> the frame of the last raceCells with a spot or a geo not ours in it
	--blob ID -> its speed, for a vote (enemyArrival). What the black box counts by itself has another one for that time: here
	--only what a choice has asked
	self.BLOB_SPEED = {} ---@type table<integer, number>
	self.LOOKED = {} ---@type table a cell as a target, to look at its point (isHeld)
end

local function distance(ax, az, bx, bz)
	return mathSqrt(Toolbox.DistanceSquared(ax, az, bx, bz))
end

-- the race

--where the roads to the cells and to the safe spots (PlacementTM:SafeSpots) start (order 124): our lab of the land ready
--closest to the middle of the base baseX, baseZ, on ground where UNIT walks; with a line for each front (order 155) and a
--UNIT that swims our shipyard, so the targets are where the ships get; without one our start. The middle of the
--base is a mean: no unit may be able to stand there
function TacticTM:roadStart(UNIT, baseX, baseZ)
	local labstm, mapgm = self.ai.labstm, self.ai.mapgm
	local START = self.ai.alliesam.STARTS[self.teamId]
	local startX, startZ, least = START.x, START.z, HUGE
	local kind = self.front and mapgm:Swims(UNIT.mtype) and "water" or "land"
	for _, rec in pairs(labstm:Labs()) do
		if rec.ready and labstm:LabKind(rec.UNIT.defId) == kind then
			local x, _, z = spGetUnitPosition(rec.id)
			local far = x and distance(x, z, baseX, baseZ)
			if far and far < least and mapgm:Reachable(UNIT.mtype, x, z, x, z) then
				startX, startZ, least = x, z, far
			end
		end
	end
	return startX, startZ
end

--the cell i in the race, but for being seen: its record, what does not go by the army looked at; nil if it is not. The road
--to it from roadX, roadZ (roadStart). With POINT, x and z in the cell: it is that place, behind the line too, if the road gets there
function TacticTM:raceCell(i, UNIT, baseX, baseZ, roadX, roadZ, POINT)
	local ai = self.ai
	local POS = POINT or ai.gridgm.CELLS[i].POS
	local x, z = POS.x, POS.z
	local T = self.CELL_TARGETS[i]
	if T and T.com then
		self:comOn(T, nil)
	end
	if not POINT and self:BehindLine(x, z) ~= false then
		return nil
	end
	local holds, open = self.HOLDS[i] == self.raceFrame, ai.mapgm:Reachable(UNIT.mtype, roadX, roadZ, x, z)
	local com = not POINT and self.COM_IN[i]
	if not open and (POINT or not holds and not com) then
		return nil
	end
	if not T then
		T = { i = i, ITEMS = {} }
		self.CELL_TARGETS[i] = T
	end
	T.x, T.z, T.centreX, T.centreZ = x, z, x, z
	local _, _, line = self:ClosestFront(x, z)
	local BLOB, away = ai.enemyam:ClosestBlob("G", x, z)
	T.lineD, T.homeD = mathSqrt(line or 0), distance(x, z, baseX, baseZ)
	T.goalD = distance(x, z, self.enemyX, self.enemyZ)
	T.awayD = BLOB and mathSqrt(away) or nil
	T.traffic, T.nano = ai.staticam:Traffic(i), ai.statictm:nanoItem(x, z)
	T.fire = ai.enemyam.THREAT_STATIC.G:Get(i)
	T.armed, T.unarmed, T.holds, T.breach, T.choke = 0, 0, holds and 1 or 0, false, nil
	T.built, T.known, T.open = false, false, open
	if com then
		self:comOn(T, com, self.COM_X[com], self.COM_Z[com])
	end
	return T
end

--the cells in the race in RACE, and how many (see the top); 0 without the builder of the faction or the middle of the base.
--With SOME, a list of cells, only those are looked at, without what only a vote reads (the fire of the towers under way); POINT: raceCell
function TacticTM:raceCells(SOME, POINT)
	local ai, RACE, count = self.ai, self.RACE, 0
	local frame = Spring.GetGameFrame()
	for id in pairs(self.BLOB_SPEED) do --before the return: the race of this frame may be of the black box (aloneText)
		self.BLOB_SPEED[id] = nil
	end
	if self.raceFrame == frame and self.raceWhole and not POINT then
		return self.raceCount
	end
	self.raceFrame, self.raceWhole = frame, not SOME
	local FACTION = ai.builderstm and ai.builderstm.FACTION ---@type table?
	local UNIT = FACTION and ai.armygm.UNITS[FACTION.builder] ---@type table?
	local baseX, baseZ = ai.alliesam:Base(self.teamId)
	local roadX, roadZ = nil, nil ---@type number?, number?
	if UNIT and baseX then
		roadX, roadZ = self:roadStart(UNIT, baseX, baseZ)
		self.openSpots = ai.buildingstm:OpenSpots(UNIT, roadX, roadZ, self.OPEN_SPOTS)
		self.openGeos = ai.buildingstm:OpenGeos(UNIT, roadX, roadZ, self.OPEN_GEOS)
		self:raceHolds(ai.buildingstm.SPOTS, self.OPEN_SPOTS, self.openSpots)
		self:raceHolds(ai.buildingstm.GEOS, self.OPEN_GEOS, self.openGeos)
		self:raceCommanders(UNIT, roadX, roadZ)
	end
	for n = 1, UNIT and baseX and (SOME and #SOME or ai.gridgm.gridArea) or 0 do
		local T = self:raceCell(SOME and SOME[n] or n, UNIT, baseX, baseZ, roadX, roadZ, POINT)
		if T then
			T.raceFrame, count = frame, count + 1
			RACE[count] = T
		end
	end
	if count > 0 then
		self:raceEnemies()
		self:raceOpen()
		if not SOME then
			self:raceYards(count)
		end
	end
	local EMPTY, kept, empty = self.EMPTY, 0, 0
	for n = 1, count do
		local T = RACE[n]
		local seen = T.known or ai.scoutedam:Seen(T.i)
		if seen and not self.IsEmpty(T) then
			kept = kept + 1
			RACE[kept] = T
		else
			T.raceFrame = nil
			if seen then
				empty = empty + 1
				EMPTY[empty] = T
			end
		end
	end
	Toolbox.ClearTail(RACE, kept)
	Toolbox.ClearTail(EMPTY, empty)
	self.raceCount = kept
	return kept
end

function TacticTM.IsEmpty(T) --the cell T of the race has nothing to take nor to win
	return T.holds == 0 and not (T.known or T.breach or T.choke)
end

function TacticTM:raceAt(i) --the record of the cell i if it is in the race of this frame, else nil
	local T = i and self.CELL_TARGETS[i]
	return T and T.raceFrame == self.raceFrame and T or nil
end

--an enemy of type UNIT known in a cell makes it a place of the enemy: any but a plane, or one with no type (a dot)
function TacticTM.IsFoe(UNIT)
	return type(UNIT) == "table" and (UNIT.isImmobile or UNIT.mtype ~= "air")
end

--an enemy known of type UNIT in the cell i: its metal, in the record of the cell; under way it does not shoot
local function addEnemy(self, i, UNIT, underWay)
	local T = self:raceAt(i)
	if T and TacticTM.IsFoe(UNIT) then
		local armed = (UNIT.maxRange or 0) > 0 and not underWay
		T.armed = T.armed + (armed and UNIT.metalCost or 0)
		T.unarmed = T.unarmed + (armed and 0 or UNIT.metalCost)
		T.known, T.built = true, T.built or UNIT.isImmobile or false
	end
end

--the enemies known: the buildings seen, the mobile ones with their type, the ones remembered, but where they are no more
function TacticTM:raceEnemies()
	local enemyam = self.ai.enemyam
	for _, BUILDING in pairs(enemyam.STATICS) do
		addEnemy(self, BUILDING.INDEX, BUILDING.UNIT, enemyam:UnderWay(BUILDING.id))
	end
	for _, ENEMY in ipairs(enemyam.LIST) do
		addEnemy(self, ENEMY.INDEX, ENEMY.UNIT)
	end
	for _, GONE in pairs(enemyam.MEMORY) do
		if not GONE.out then
			addEnemy(self, GONE.INDEX, GONE.UNIT)
		end
	end
	for _, GONE in pairs(enemyam.COMMANDERS_GONE) do
		if not GONE.out then
			addEnemy(self, self.ai.gridgm:RawPosToIndex(GONE.x, GONE.z), GONE.UNIT)
		end
	end
end

function TacticTM:raceYards(count) --the fire of the enemy buildings under way in our sight is none yet (YardFire)
	local FIRE = self.ai.enemyam:YardFire()
	for n = 1, FIRE and count or 0 do
		local T = self.RACE[n]
		local fire = T.fire - FIRE:Get(T.i)
		T.fire = fire >= Toolbox.MIN_THREAT and fire or 0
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
				T.choke, T.chokeX, T.chokeZ = true, CHOKES.X[n], CHOKES.Z[n]
			end
		end
	end
end

function TacticTM:raceHolds(PLACES, OPEN, count) --the cells with a spot, or a geo, not ours, in HOLDS
	for n = 1, count do
		local spot = PLACES[OPEN[n]]
		self.HOLDS[self.ai.gridgm:RawPosToIndex(spot.x, spot.z)] = self.raceFrame
	end
end

-- the vote

local function near(far, bases) --1 where it is taken from, 0 as far as the bases are from each other, or farther; far nil: 0
	return far and mathMax(0, 1 - far / bases) or 0
end

local function part(value, most)
	return most > 0 and value / most or 0
end

--the spots not ours covered by the first count cells of LIST (see the top): coverD of every cell, how far from x, z the
--closest one it covers is; by: by the road (RoadFrom)
function TacticTM:coverCells(LIST, count, x, z, by)
	local pass, grid, SPOTS = self.votePass + 1, self.ai.gridgm, self.ai.buildingstm.SPOTS
	self.votePass = pass
	for n = 1, count do
		LIST[n].pass, LIST[n].coverD = pass, nil
	end
	for n = 1, self.openSpots do
		local spot = SPOTS[self.OPEN_SPOTS[n]]
		local i = grid:RawPosToIndex(spot.x, spot.z)
		local POS, NEXT = grid.CELLS[i].POS, grid.NEIGHBOURS[i]
		local goal = distance(POS.x, POS.z, self.enemyX, self.enemyZ)
		local far = by and self:RoadFrom("near", spot.x, spot.z) or distance(x, z, spot.x, spot.z)
		for k = 0, #NEXT do
			local T = self.CELL_TARGETS[k == 0 and i or NEXT[k]]
			if T and T.pass == pass and T.goalD <= goal then
				T.coverD = mathMin(T.coverD or HUGE, far)
			end
		end
	end
end

--of the cell T, for an army at x, z: how far it is from the army (armyD straight, nearD as the vote takes it), its choke
--from the army, and it from our section and our base as the vote takes them (fromLine, fromHome); by: by the road
function TacticTM:cellFar(T, x, z, by)
	T.armyD = distance(x, z, T.x, T.z)
	if by then
		local inCell = not T.open
		T.nearD, T.fromHome = self:RoadFrom("near", T.x, T.z, inCell), self:RoadFrom("home", T.x, T.z, inCell)
		T.fromLine = self.frontCount > 0 and self:RoadFrom("line", T.x, T.z, inCell) or T.lineD
		T.chokeD = T.choke and self:RoadFrom("near", T.chokeX, T.chokeZ, true) or nil
	else
		T.nearD, T.fromLine, T.fromHome = T.armyD, T.lineD, T.homeD
		T.chokeD = T.choke and distance(x, z, T.chokeX, T.chokeZ) or nil
	end
end

--the vote of the first count cells of LIST, in the race, for the army of LINE, at its middle: their items and vote (see the top)
function TacticTM:voteCells(LIST, count, LINE)
	local x, z = LINE.x, LINE.z
	local by = self:lookRoads(LINE, x, z)
	local bold = mathMin(1, self.ai.controlam:BoldNow(self.teamId))
	local bases = select(6, self.ai.controlam:EnemyWay()) or 1 ---@type number
	local commander = self:comWeight()
	local awayMost, fireMost, armedMost, unarmedMost = 0, 0, 0, 0
	for n = 1, count do
		local T = LIST[n]
		self:cellFar(T, x, z, by)
		awayMost, fireMost = mathMax(awayMost, T.awayD or 0), mathMax(fireMost, T.fire)
		armedMost, unarmedMost = mathMax(armedMost, T.armed), mathMax(unarmedMost, T.unarmed)
	end
	self:coverCells(LIST, count, x, z, by)
	for n = 1, count do
		local T = LIST[n]
		local V, way = T.ITEMS, T.armyD + T.goalD
		V.near, V.line, V.home = near(T.nearD, bases), near(T.fromLine, bases), near(T.fromHome, bases)
		V.half = way > 0 and 1 - mathAbs(2 * T.armyD / way - 1) or 0
		V.choke, V.breach = near(T.chokeD, bases), near(T.breach and T.nearD, bases)
		V.cover = near(T.coverD, bases)
		V.traffic, V.nano, V.holds = T.traffic, T.nano, T.holds
		V.commander = T.com and commander or 0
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
TacticTM.ByVote = byVote

--the first count cells of LIST voted for the army of LINE, and by the vote, the best first: the last vote (VOTED)
function TacticTM:voteOn(LINE, LIST, count)
	self.VOTED, self.votedCount, self.checked = LIST, count, 0
	if count > 0 then
		self:voteCells(LIST, count, LINE)
		table.sort(LIST, byVote)
	end
end

function TacticTM:mayTake(LINE, T, start) --the cell T of the race may be the target (see the top; start: targetWins)
	return self:targetWins(LINE, T, start) and not self:isHeld(T)
end

--the target of the army of LINE (see the top): how many cells in the race, the target, nil if none, and why: guess if it
--wins one by the enemy read alone, else estimate. RACE by the vote, the best first
function TacticTM:pushVote(LINE)
	local count, RACE = self:raceCells(), self.RACE
	self:voteOn(LINE, RACE, count)
	if count == 0 then
		return 0, nil, nil
	end
	self:lookKnown()
	local stopped = false
	for n = 1, count do
		local T = RACE[n]
		self.checked = n
		if self:targetWins(LINE, T, true) then
			if not self:isHeld(T) then
				return count, T, nil
			end
		elseif T.readWins and not stopped and not self:isHeld(T) then
			stopped = true
			self:stopLine(LINE, T, spGetGameFrame())
		end
	end
	return count, nil, stopped and "guess" or "estimate"
end

--"[SGO bb] <frame> <team> pushstop cell=812 theirs=0 memory=0.450 known=2000 guess=900 ours=1200 trust=0.95 bar=1.40
--fix=0.860 nofix=no": the target the army would have by the enemy read alone, refused by the guess: the memory and the army
--known (memoryText), ours is what it would have there, bar twice holdRatio (barOf), the correction of the team used and if
--without it the army would go (startFixText).
--Once a cell for each memory and correction. A line pushlook with it (ForecastTM:PushLook)
function TacticTM:stopLine(LINE, T, frame)
	local memory = self.memory or -1
	if T.stopped == memory and T.stoppedFix == T.fix then
		return
	end
	T.stopped, T.stoppedFix = memory, T.fix
	if DebugGM.BLACKBOX then
		local READ = self.READS.target
		local text, known = "cell=%d theirs=%d %s guess=%d ours=%d trust=%.2f bar=%.2f", self:memoryText()
		text = string.format(text, T.i, READ.theirs, known, T.guess, READ.ours, T.trust, 2 * self:barOf(READ, T))
		DebugGM.BB(frame, self.teamId, "pushstop", text .. TacticTM.startFixText(T))
		self.ai.forecasttm:PushLook("stop", LINE, T, frame)
	end
end

--" fix=0.860 nofix=yes": of the count of a start, the correction of the team used and if it wins without it
function TacticTM.startFixText(T)
	return string.format(" fix=%.3f nofix=%s", T.fix, T.noFixWins and "yes" or "no")
end

--the cells of the race that come in our sight now, the first time in this march, in MARCH; how many. One with a commander
--when he comes in sight himself, whatever the cell (order 142, pandaro). Only of the ones not in sight yet in this march
--(UNSEEN) it is asked if they are, and only the ones that are now are looked at (order 144, pandaro: raceCells with SOME).
--One behind the line is in no race: it comes when the line leaves it ahead, if it is in sight then
function TacticTM:comeInSight()
	local scoutedam, enemyam, march = self.ai.scoutedam, self.ai.enemyam, self.march
	local UNSEEN, LOOK, MARCH, COM_MARCH = self.UNSEEN, self.LOOK, self.MARCH, self.COM_MARCH
	local CELLS, left, look, count = self.ai.gridgm.CELLS, 0, 0, 0
	for n = 1, #UNSEEN do
		local i = UNSEEN[n]
		local POS = CELLS[i].POS
		if scoutedam:InSight(i) and self:BehindLine(POS.x, POS.z) == false then
			look = look + 1
			LOOK[look] = i
		else
			left = left + 1
			UNSEEN[left] = i
		end
	end
	Toolbox.ClearTail(UNSEEN, left)
	local came = look
	for com in pairs(enemyam.COMMANDERS) do
		local x, z = nil, nil ---@type number?, number?
		if COM_MARCH[com] ~= march and enemyam:InLos(com) then
			x, z = enemyam:CommanderAt(com)
		end
		local i = x and self.ai.gridgm:RawPosToIndex(x, z)
		if i then
			look = look + 1
			LOOK[look] = i
		end
	end
	if look == 0 then
		Toolbox.ClearTail(MARCH, 0)
		return 0
	end
	for _, S in ipairs(self.STACK) do --what the ones that come are compared with, as they are now (stackEstimate)
		if not S.com then
			look = look + 1
			LOOK[look] = S.i
		end
	end
	Toolbox.ClearTail(LOOK, look)
	self:raceCells(LOOK)
	for n = 1, look do
		local T = self:raceAt(LOOK[n])
		local comes = T ~= nil and n <= came
		if T and T.com then
			comes = COM_MARCH[T.com] ~= march and enemyam:InLos(T.com)
			COM_MARCH[T.com] = comes and march or COM_MARCH[T.com]
		elseif not T and n <= came and not scoutedam:Seen(LOOK[n]) then --in sight for the first time: in the race once ScoutedAM has it
			left = left + 1
			UNSEEN[left] = LOOK[n]
		end
		if comes then
			count = count + 1
			MARCH[count] = T
		end
	end
	Toolbox.ClearTail(MARCH, count)
	return count
end

function TacticTM:marchStart() --a push starts, or goes on from a place won, or back to a target left: the cells in our sight are looked at already
	self.march = self.march + 1
	for i = 1, self.ai.gridgm.gridArea do
		self.UNSEEN[i] = i
	end
	self:comeInSight()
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
--twice holdRatio. For a start (see the top) against the guess (guess), times the correction of the team (fix, 1 with
--START_FIX off); readWins: it wins by the enemy read alone; noFixWins: it wins without the correction
function TacticTM:targetWins(LINE, T, start)
	local scoutedam = self.ai.scoutedam
	local READ = self:readTarget(LINE, T, start and (self.memory or 0) > 0)
	T.trust = 1
	if not T.built then
		local age = scoutedam:Known(T.i) and 0 or scoutedam:SeenAge(T.i) / Toolbox.SECOND --seen now: 0 (order 68)
		T.trust = TacticTM.Trust(age, self.ai.game:Frame() / Toolbox.SECOND, self:enemyArrival(T.centreX, T.centreZ))
	end
	T.targetRatio = T.trust > 0 and READ.localRatio * T.trust or 0
	local bar = 2 * self:barOf(READ, T)
	T.guess, T.readWins = READ.theirs, T.targetRatio > bar
	if start then
		T.guess = self:guessed(READ.theirs)
		T.targetRatio = T.guess > 0 and READ.ours / T.guess * T.trust or T.targetRatio
		T.noFixWins = T.targetRatio > bar
		T.fix = self.START_FIX and self.ai.forecasttm.teamFix or 1
		T.targetRatio = T.targetRatio * T.fix
	end
	return T.targetRatio > bar
end

--the place of the cell T of the race is ours already (order 109, pandaro): a tower of the alliance finished covers the
--point it would have as a target, and no enemy but a plane is known in it: seen, or remembered and not found gone; or this
--push has won it, with a tower or not (order 140, pandaro), or has left it (STACK_OUT, order 141). Never a commander:
--all that says of the place, not of him (order 142, pandaro)
function TacticTM:isHeld(T)
	if T.com then
		return false
	elseif self.WON_CELLS[T.i] or self.STACK_OUT[T.i] then
		return true
	elseif T.known then
		return false
	end
	local LOOKED = self:targetOf(T, self.LOOKED)
	return self.ai.alliesam:HoldsPlace(LOOKED.x, LOOKED.z)
end

-- the target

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
--its point: its first spot, else its first geo, else the neck of its choke, else the centre of the cell. The army goes to
--the centre (goX, goZ), to its point if that one is not reached: near an edge of the cell the army would never have
--its median point in it. With a commander in it (com) the target is he: its point and where the army goes are where he is. TO
function TacticTM:targetOf(FROM, TO)
	local grid, buildingstm = self.ai.gridgm, self.ai.buildingstm
	TO.i, TO.centreX, TO.centreZ, TO.built, TO.com = FROM.i, FROM.centreX, FROM.centreZ, FROM.built, FROM.com
	TO.vote, TO.trust, TO.targetRatio = FROM.vote, FROM.trust, FROM.targetRatio
	TO.breach, TO.choke = FROM.breach and 1 or 0, FROM.choke and 1 or 0
	TO.SPOTS, TO.GEOS = TO.SPOTS or {}, TO.GEOS or {}
	TO.spotCount = placesIn(grid, buildingstm.SPOTS, self.OPEN_SPOTS, self.openSpots, FROM.i, TO.SPOTS)
	TO.geoCount = placesIn(grid, buildingstm.GEOS, self.OPEN_GEOS, self.openGeos, FROM.i, TO.GEOS)
	local PLACE = TO.spotCount > 0 and buildingstm.SPOTS[TO.SPOTS[1]] or buildingstm.GEOS[TO.GEOS[1]]
	TO.x, TO.z = FROM.x, FROM.z
	if PLACE then
		TO.x, TO.z = PLACE.x, PLACE.z
	elseif FROM.choke then
		TO.x, TO.z = FROM.chokeX, FROM.chokeZ
	end
	TO.goX, TO.goZ = FROM.open and FROM.x or TO.x, FROM.open and FROM.z or TO.z
	if FROM.com then
		TO.x, TO.z, TO.goX, TO.goZ = FROM.centreX, FROM.centreZ, FROM.centreX, FROM.centreZ
	end
	TO.kind = TacticTM.KindOf(TO, FROM)
	return TO
end

--what the cell FROM of the target T has, as "mex+breach", for the black box: mex, geo, breach, choke, enemy; empty with none
function TacticTM.KindOf(T, FROM)
	local name = T.spotCount > 0 and "mex" or ""
	name = name .. (T.geoCount > 0 and "+geo" or "") .. (T.breach > 0 and "+breach" or "")
	name = name .. (T.choke > 0 and "+choke" or "") .. (FROM.known and "+enemy" or "")
	return name == "" and "empty" or (name:gsub("^%+", ""))
end

--" ourfront=1 front=1 firstfront=1 straightnear=0.80 straightline=0.90 straighthome=0.70 bests=1:812:8.21,3:455:5.10"
--(order 155): our front, the one of the target and of the first of the vote (0: none); of that one the three items told
--straight; of every front that has one its best cell, with its vote: front:cell:vote
function TacticTM:frontsText(T, FIRST)
	local frontsam, BESTS, LIST = self.ai.frontsam, {}, {} ---@type table, table<integer, table>, string[]
	for n = 1, self.votedCount do
		local VOTED = self.VOTED[n]
		local front = frontsam:At(nil, VOTED.x, VOTED.z)
		BESTS[front] = BESTS[front] or VOTED
	end
	for front = 0, #frontsam.FRONTS do
		local BEST = BESTS[front]
		LIST[#LIST + 1] = BEST and string.format("%d:%d:%.2f", front, BEST.i, BEST.vote) or nil
	end
	local bases = select(6, self.ai.controlam:EnemyWay()) or 1 ---@type number
	return string.format(
		" ourfront=%d front=%d firstfront=%d straightnear=%.2f straightline=%.2f straighthome=%.2f bests=%s",
		self.front,
		frontsam:At(nil, T.goX, T.goZ),
		frontsam:At(nil, FIRST.x, FIRST.z),
		near(FIRST.armyD, bases),
		near(FIRST.lineD, bases),
		near(FIRST.homeD, bases),
		table.concat(LIST, ",")
	)
end

--"[SGO bb] <frame> <team> pushvote event=gather cells=412 checked=2 winner=812 kind=mex+enemy ratio=1.60 first=813 vote=8.21
--near=0.80 line=0.90 ..." at every choice of the target (event: gather, switch, start, onward): the cells in the race, the ones
--looked at, the target, what it has and its targetRatio; the first of the vote, its vote and its items (ITEMS). With more
--than one front also frontsText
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
	DebugGM.BB(frame, self.teamId, "pushvote", text .. (self.front and self:frontsText(T, FIRST) or ""))
	local SPEEDS = self.BLOB_SPEED
	self.BLOB_SPEED = {}
	if event ~= "switch" then
		self:comVoteLines(event, frame)
	end
	if event ~= "onward" then
		self.ai.forecasttm:TargetWays(event, self.ai.militarytm.LINES[Toolbox.FRONT_KEY], T, frame)
	end
	self.BLOB_SPEED = SPEEDS
end
