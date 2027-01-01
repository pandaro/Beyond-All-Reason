--the raid (orders 150 and 151, pandaro), methods of RaiderTM: with RAIDS, what the team has over its defence goes for
--what the enemy leaves undefended while the army holds them. The defence (raidKeep): two raiders and the metal of the
--leaks open now. Nothing makes more raiders for a raid: under what it needs they stay in defence and pile up.
--When (raidMay): our team has a push out (TacticTM:Out), there are at least RAID_LEAST raiders over the defence, and a
--target. One raid at a time, its units (raidPick) of one network, the ones most ahead first: no more of the group, for
--good.
--The enemy expected, in metal, is the most of three: there, what is known that may fire at the target (raidFoes); road,
--the same at the worst point of the road; guess, the memory of the raids over the army of the enemy known (raidGuess).
--A raid starts with at least RAID_BAR times that. Out, it goes by what is known, there and road alone, as the army on
--the march.
--The memory (raidLearns), one for the alliance (SignalsAM), is the one of the pushes (TacticTM:pushLearns): when a raid
--is over, the metal of all the enemies that hit it, each once, over the army of the enemy known, half with what it was.
--Where (raidVote): the cells of the enemy known with buildings that do not shoot, but the ones in the stack of the army
--of a team of ours, and only where the raid wins:
--  inside = 1 - from the raid to their base
--  vote = undefended / (undefended + there) * ((1 - inside) * close to us + inside * close to their base) * from the
--  closest army, of ours or of the enemy * share
--share is dealt / (dealt + hurt), the metal of the damage of all the raids of the alliance while that cell was their
--target, wherever they were, that never fades (SignalsAM:RaidShare); 1 with neither. A vote of 0 is the last, not none.
--Every distance over the one between the bases, at most 1; close to us is the road with the costs of the scouts, that
--goes around the towers, one search for all (PathGM:Fan). Of the best votes the first whose road it wins on. It is
--voted at the start, and when the target is over: nothing of it left (done), not won any more (loses), or the raid had
--to flee (flees); never at every turn. A raid that could not start is voted again only when what it has or what is
--known of the buildings of the enemy changes (raidNews), but where armies that move may have been why (MOVES).
--How (raidMove): along the road voted, all together, by MOVE, never FIGHT: they fire on their own. It may pass the line
--(TacticTM:mayPass). It does not come back, for a leak nor with the push over.
--Flight (raidDanger), before it is hit: the enemies known that may fire where it is (here), or where it is about to be
--(ahead), by its next turn, are over its metal / RAID_BAR. Ahead, it votes again at once, and the road goes around;
--here, it goes to the closest place where it wins (raidAway), and votes again there. It is looked at in every turn, and
--in the turns of the hunt too while it flees or when an enemy that fires came in sight close to it or it was hit
--(alarm).
--With no target (raidExplore): of the cells behind the line of the enemy (ControlAM:EnemyAhead) that it reaches, out of
--the fire of the towers known and not in sight, the one not seen for longest and close to their base; till it is in
--sight, or a target is known.
--The black box: lines raid (raidLine, raidNo, fleeLine), and raidleak for every leak (RaidLeak)

local RAID_BAR = 5 --@tune 1 10 times the enemy expected a raid needs, and under it flees (pandaro)
local RAID_LEAST = 2 --raiders, whatever it expects (pandaro)
local EXPLORE_ROADS = 6 --@tune 3 12 the cells to look at whose road is looked at, as the scouts do

local MOVES = { loses = true, road = true, stacks = true } ---@type table<string, true?> see raidTargets
local HUGE = math.huge
local AHEAD = Schedule.STEP / Toolbox.SECOND --seconds: the enemies that may be there by the next turn of the raid count
local BARE_NOT = { wall = true, mine = true, hive = true, object = true } ---@type table<string, true?> no shot, and no target

function RaiderTM:initRaid()
	self.RAID = nil ---@type table? the one that is out: see raidPick
	self.raids = 0 ---@type integer the ones so far
	self.raidOver, self.raidVersion = nil, nil ---@type number?, integer? what the last vote for a start was made with (raidNews)
	self.raidWhy = nil ---@type string? why that vote gave none
	self.raidFrame = -Toolbox.MINUTE ---@type integer the frame of the last line event=no
	self.TRY_ROAD = {} ---@type number[] the road of the last target looked at (raidRoad)
	self.LOOK, self.LOOK_VOTE, self.LOOK_ROAD = {}, {}, {} ---@type integer[], number[], number[] of raidExplore: cells, by cell
end

function RaiderTM:raidKeep() --the metal that stays for the defence while a raid leaves or is out
	local _, open = self.ai.forecasttm:LeakForecast()
	return self:Pair() + open
end

function RaiderTM:RaidForce() --the metal and the number of the raid that is out
	local RAID = self.RAID
	return RAID and RAID.metal or 0, RAID and #RAID.UNITS or 0
end

--at every turn of RaiderTM, before the group is looked at; fronts: no line, no start
function RaiderTM:raidTurn(frame, fronts)
	if self.RAID then
		self:raidOn(self.RAID, frame)
	elseif self.RAIDS and fronts > 0 and self.ai.tactictm:Out() then
		self:raidMay(frame)
	else
		self.raidOver = nil
	end
end

function RaiderTM:raidHunt(frame) --in the turns of the hunt: only a raid that flees, or with an enemy new to it
	local RAID = self.RAID
	if RAID and (RAID.alarm or RAID.FLEE) then
		self:raidOn(RAID, frame)
	end
end

-- the enemy expected

--the metal of the enemies known that may fire at x, z by the next turn of the raid; moving: without the towers
function RaiderTM:raidFoes(x, z, moving)
	return self.ai.controlam:FoesAt(x, z, AHEAD, moving and "moving")
end

function RaiderTM:raidGuess() --what the raids before found, of the army of the enemy known now; and that army
	local known = self.ai.enemyam:KnownMetal()
	return (self.ai.signalsam.raidMemory or 0) * known, known
end

local function wins(RAID, foes)
	return RAID.metal >= RAID_BAR * foes
end

--the road of the raid to T by the last search, in TRY_ROAD, and the most enemies on it but at its end (T.onRoad); with
--every, to the end of it, else only as long as it wins. true if it wins
function RaiderTM:raidRoad(RAID, T, x, z, COSTS, every)
	local ROAD, UNIT, worst = self.TRY_ROAD, RAID.UNIT, 0
	T.count = self.ai.pathgm:Path(UNIT.mtype, self.ai.alliesam.LAB_LIST, x, z, T.x, T.z, ROAD, COSTS)
	for n = 1, T.count - 1 do
		worst = math.max(worst, self:raidFoes(ROAD[2 * n - 1], ROAD[2 * n]))
		if not every and not wins(RAID, worst) then
			break
		end
	end
	T.onRoad = worst
	return T.count > 0 and wins(RAID, worst)
end

function RaiderTM:raidTakes(RAID, count) --the road just looked at is the one it goes
	RAID.ROAD, self.TRY_ROAD = self.TRY_ROAD, RAID.ROAD
	RAID.count, RAID.at = count, 1
	for _, behaviour in ipairs(RAID.UNITS) do --a MOVE again at once (MilitaryTM:linePlace)
		behaviour.lineX = nil
	end
end

-- the start

local function byAhead(a, b)
	if a.raidAhead ~= b.raidAhead then
		return a.raidAhead > b.raidAhead
	end
	return a.id < b.id
end

--a raid of at most metal of the units of the group, the most ahead first, of the network of the first; none of them
--leaves the group yet; nil if no unit is so cheap
function RaiderTM:raidPick(most)
	local tactictm, LIST = self.ai.tactictm, {}
	for _, behaviour in ipairs(self.GUARDS) do
		local x, z = behaviour:Position()
		if x and not behaviour.squad then
			behaviour.raidAhead = tactictm:Ahead(x, z) or 0
			LIST[#LIST + 1] = behaviour
		end
	end
	table.sort(LIST, byAhead)
	local RAID = { UNITS = {}, BY_ID = {}, metal = 0, ROAD = {}, count = 0, at = 1 }
	for _, behaviour in ipairs(LIST) do
		local UNIT = behaviour.UNIT
		if (not RAID.UNIT or RAID.UNIT.mtype == UNIT.mtype) and RAID.metal + UNIT.metalCost <= most then
			RAID.UNIT = RAID.UNIT or UNIT
			RAID.UNITS[#RAID.UNITS + 1], RAID.BY_ID[behaviour.id] = behaviour, behaviour
			RAID.metal = RAID.metal + UNIT.metalCost
		end
	end
	return RAID.UNIT and RAID or nil
end

function RaiderTM:raidMay(frame)
	local over, version = self:GuardForce() - self:raidKeep(), self.ai.enemyam.staticVersion
	local guess = self:raidGuess()
	if over > 0 and over < RAID_BAR * guess then --nowhere, without a search
		self.raidOver, self.raidWhy = nil, "memory"
	elseif over ~= self.raidOver or version ~= self.raidVersion or MOVES[self.raidWhy] then
		self.raidOver, self.raidVersion = over, version
		local RAID, T, why = self:raidPick(over), nil, "metal" ---@type table?, table?, string?
		if RAID and #RAID.UNITS < RAID_LEAST then
			why = "units"
		elseif RAID then
			T, why = self:raidVote(RAID, frame, guess)
		end
		if RAID and T then
			self:raidStart(RAID, T, frame)
			return
		end
		self.raidWhy = why
	end
	if DebugGM.BLACKBOX and frame >= self.raidFrame + Toolbox.MINUTE then
		self.raidFrame = frame
		self:raidNo(frame, over, guess)
	end
end

function RaiderTM:raidStart(RAID, T, frame)
	local GUARDS, kept = self.GUARDS, 0
	for n = 1, #GUARDS do
		local behaviour = GUARDS[n]
		if RAID.BY_ID[behaviour.id] then
			behaviour.raid, behaviour.post, behaviour.leakKey = true, nil, nil
		else
			kept = kept + 1
			GUARDS[kept] = behaviour
		end
	end
	Toolbox.ClearTail(GUARDS, kept)
	self.raids = self.raids + 1
	self.RAID, self.raidOver = RAID, nil
	RAID.id, RAID.frame, RAID.turnFrame, RAID.expect = self.raids, frame, frame, T.expect
	RAID.targets, RAID.dealt, RAID.hurt, RAID.dealtAll, RAID.hurtAll = 0, 0, 0, 0, 0
	RAID.FOUND, RAID.found, RAID.foundCount = {}, 0, 0 --the enemies that hit it, by unit ID, their metal and their number
	RAID.alarm, RAID.FLEE = false, nil
	self:raidGoes(RAID, T, "start", frame)
	self:raidMove(RAID, frame)
end

-- the vote

--where the raid is: its middle, and its unit closest to it that stands where its network passes (nil: none)
function RaiderTM:raidPlace(RAID)
	local sumX, sumZ, count = 0, 0, 0
	for _, behaviour in ipairs(RAID.UNITS) do
		local x, z = behaviour:Position()
		if x then
			sumX, sumZ, count = sumX + x, sumZ + z, count + 1
		end
	end
	if count == 0 then
		return nil
	end
	local middleX, middleZ, least, atX, atZ = sumX / count, sumZ / count, HUGE, nil, nil
	for _, behaviour in ipairs(RAID.UNITS) do
		local x, z = behaviour:Position()
		local distance = x and Toolbox.DistanceSquared(x, z, middleX, middleZ) or HUGE
		if distance < least and self.ai.mapgm:ComponentAt(RAID.UNIT.mtype, x, z) > 0 then
			atX, atZ, least = x, z, distance
		end
	end
	return middleX, middleZ, atX, atZ
end

--the metal of the buildings of the cell i that do not shoot, 0 with none, and the dearest of them that a unit of mtype
--at x, z reaches, or the dearest with none reached
function RaiderTM:raidBare(i, mtype, x, z)
	local CELL, mapgm = self.ai.enemyam.ENEMY_STATIC:GetMarked(i), self.ai.mapgm
	local metal, most, BEST, reached = 0, -1, nil, false ---@type number, number, table?, boolean
	for _, BUILDING in ipairs(CELL and CELL.BUILDINGS or {}) do
		local UNIT, POS = BUILDING.UNIT, BUILDING.POS
		if UNIT.maxRange == 0 and UNIT.metalCost > 0 and not BARE_NOT[UNIT.category] then
			local reaches = mapgm:Reachable(mtype, x, z, POS.x, POS.z)
			metal = metal + UNIT.metalCost
			if reaches and not reached or reaches == reached and UNIT.metalCost > most then
				BEST, most, reached = BUILDING, UNIT.metalCost, reaches
			end
		end
	end
	return metal, BEST
end

--how far x, z is from the closest army, of a team of ours or a group of the enemy that hits the ground, over length; at
--most 1
function RaiderTM:raidLone(x, z, length)
	local signalsam, least = self.ai.signalsam, length * length
	for team, armyX in pairs(signalsam.ARMY_X) do
		least = math.min(least, Toolbox.DistanceSquared(x, z, armyX, signalsam.ARMY_Z[team]))
	end
	local _, enemy = self.ai.enemyam:ClosestBlob("G", x, z, least, "G")
	return math.sqrt(enemy or least) / length
end

local function byVote(A, B) --the best first; of two the closest by road
	if A.vote ~= B.vote then
		return A.vote > B.vote
	elseif A.road ~= B.road then
		return A.road < B.road
	end
	return A.i < B.i
end

--the targets of the raid, the best vote first (see the top), and why there is none, the first that leaves none: target
--(none known), loses, stacks, road. any: as if it won everywhere, for the line event=no
function RaiderTM:raidTargets(RAID, x, z, any)
	local ai, mtype, LIST = self.ai, RAID.UNIT.mtype, {}
	local _, _, baseX, baseZ, _, length = ai.controlam:EnemyWay()
	local function close(distance)
		return 1 - math.min(1, distance / length)
	end
	local inside, known, won, free = close(Toolbox.Distance(x, z, baseX, baseZ)), 0, 0, 0
	for _, i in ipairs(ai.enemyam.ENEMY_STATIC.LIST) do
		local bare, BUILDING = self:raidBare(i, mtype, x, z)
		if BUILDING then
			known = known + 1
			local T = { i = i, id = BUILDING.id, x = BUILDING.POS.x, z = BUILDING.POS.z, bare = bare, inside = inside }
			T.there, T.share, T.road = self:raidFoes(T.x, T.z), ai.signalsam:RaidShare(i), HUGE
			if any or wins(RAID, T.there) then
				won = won + 1
				if not ai.signalsam:InStacks(i) then
					free, T.road = free + 1, ai.pathgm:FanLength(T.x, T.z)
				end
			end
			if T.road < HUGE then
				T.near, T.deep = close(T.road), close(Toolbox.Distance(T.x, T.z, baseX, baseZ))
				T.lone = self:raidLone(T.x, T.z, length)
				T.vote = bare / (bare + T.there) * ((1 - inside) * T.near + inside * T.deep) * T.lone * T.share
				LIST[#LIST + 1] = T
			end
		end
	end
	table.sort(LIST, byVote)
	local why = known == 0 and "target" or won == 0 and "loses" or free == 0 and "stacks" or "road"
	return LIST, why, known
end

--the target of the raid, its road in TRY_ROAD, or nil and why (raidTargets). guess: what it expects wherever it goes,
--for a start
function RaiderTM:raidVote(RAID, frame, guess)
	local _, _, x, z = self:raidPlace(RAID)
	if not (self.ai.controlam:EnemyWay() and x) then
		return nil, "road"
	elseif not wins(RAID, guess or 0) then
		return nil, "memory"
	end
	local COSTS = self.ai.scouttm:ScoutCosts(frame, RAID.UNIT)
	self.ai.pathgm:Fan(RAID.UNIT.mtype, x, z, COSTS)
	local LIST, why, known = self:raidTargets(RAID, x, z)
	for n, T in ipairs(LIST) do
		if self:raidRoad(RAID, T, x, z, COSTS) then
			local SECOND = LIST[n == 1 and 2 or 1]
			T.guess, T.expect = guess or 0, math.max(T.there, T.onRoad, guess or 0)
			T.second, T.known = SECOND and SECOND.vote or 0, known
			return T
		end
	end
	return nil, why
end

--the cell to look at (see the top), its road in TRY_ROAD; nil if none. By the search of raidVote, just before it
function RaiderTM:raidExplore(RAID, frame)
	local ai, LOOK, VOTE, LENGTH, count = self.ai, self.LOOK, self.LOOK_VOTE, self.LOOK_ROAD, 0
	local controlam, scoutedam = ai.controlam, ai.scoutedam
	local wayX, _, baseX, baseZ, _, length = controlam:EnemyWay()
	local _, _, x, z = self:raidPlace(RAID)
	if not (wayX and x) then
		return nil
	end
	local COSTS = ai.scouttm:ScoutCosts(frame, RAID.UNIT)
	local function deep(POS)
		return 1 - math.min(1, Toolbox.Distance(POS.x, POS.z, baseX, baseZ) / length)
	end
	local function age(i)
		return scoutedam:SeenAge(i) / math.max(frame, 1)
	end
	for i = 1, ai.gridgm.gridArea do
		local POS = ai.gridgm.CELLS[i].POS
		local road = ai.pathgm:FanLength(POS.x, POS.z)
		if road < HUGE and self:raidOpen(i, POS) and (controlam:EnemyAhead(POS.x, POS.z) or 0) < 0 then
			count = count + 1
			LOOK[count], VOTE[i], LENGTH[i] = i, age(i) * deep(POS), road
		end
	end
	Toolbox.ClearTail(LOOK, count)
	table.sort(LOOK, function(a, b)
		if VOTE[a] ~= VOTE[b] then
			return VOTE[a] > VOTE[b]
		elseif LENGTH[a] ~= LENGTH[b] then
			return LENGTH[a] < LENGTH[b]
		end
		return a < b
	end)
	for n = 1, math.min(count, EXPLORE_ROADS) do
		local i = LOOK[n]
		local POS = ai.gridgm.CELLS[i].POS
		local T = { explore = true, i = i, x = POS.x, z = POS.z, vote = VOTE[i], road = LENGTH[i] }
		T.age, T.deep = age(i), deep(POS)
		if self:raidRoad(RAID, T, x, z, COSTS) and wins(RAID, self:raidFoes(T.x, T.z)) then
			return T
		end
	end
	return nil
end

function RaiderTM:raidOpen(i, POS) --to look at: not in sight, nor under the fire of a tower known
	return not self.ai.scoutedam:InSight(i) and self.ai.enemyam:TowersAt(POS.x, POS.z) <= 0
end

-- the raid that is out

function RaiderTM:raidNews(RAID) --it has another metal than at its last vote, or another building of the enemy is known or gone
	return RAID.votedMetal ~= RAID.metal or RAID.votedVersion ~= self.ai.enemyam.staticVersion
end

function RaiderTM:raidOn(RAID, frame)
	RAID.alarm = false
	local how, T = self:raidFlees(RAID, frame), RAID.TARGET
	if how ~= "fleeing" then
		how = how or T and self:raidEnds(RAID, T)
		if how and T and not T.explore then
			self:raidDone(RAID, T, how, frame)
		end
		if not T or how or T.explore and self:raidNews(RAID) then
			local NEW = self:raidVote(RAID, frame)
			if NEW then
				self:raidGoes(RAID, NEW, "target", frame, how)
			elseif how or not T then
				self:raidGoes(RAID, self:raidExplore(RAID, frame), "explore", frame, how)
			end
			RAID.votedMetal, RAID.votedVersion = RAID.metal, self.ai.enemyam.staticVersion
		end
	end
	self:raidMove(RAID, frame)
	RAID.turnFrame = frame
end

--why the target T is over, nil if it is not: done, nothing there is left that does not shoot; loses; of a cell to look
--at: seen, or fire, a tower known reaches it now. With its building dead and others there, the dearest of them
function RaiderTM:raidEnds(RAID, T)
	if T.explore then
		return self.ai.scoutedam:InSight(T.i) and "seen" or not self:raidOpen(T.i, T) and "fire" or nil
	end
	if not self.ai.enemyam.STATICS[T.id] then
		local _, _, x, z = self:raidPlace(RAID)
		local _, BUILDING = self:raidBare(T.i, RAID.UNIT.mtype, x or T.x, z or T.z)
		if not BUILDING then
			return "done"
		end
		T.id, T.x, T.z = BUILDING.id, BUILDING.POS.x, BUILDING.POS.z
		for _, behaviour in ipairs(RAID.UNITS) do
			behaviour.lineX = nil
		end
	end
	return not wins(RAID, self:raidFoes(T.x, T.z)) and "loses" or nil
end

--the raid goes to T, by the road in TRY_ROAD; nil: nowhere, it stays where it is
function RaiderTM:raidGoes(RAID, T, event, frame, how)
	RAID.TARGET, RAID.targetFrame, RAID.dealt, RAID.hurt = T, frame, 0, 0
	RAID.votedMetal, RAID.votedVersion = RAID.metal, self.ai.enemyam.staticVersion
	if T then
		RAID.targets = RAID.targets + (T.explore and 0 or 1)
		self:raidTakes(RAID, T.count)
		self:raidLine(RAID, T, event, how, frame)
	end
end

--the first point of the road farther from the middle x, z of the raid than a cell and what it goes in a turn: who is
--ahead waits there for the others
function RaiderTM:raidNext(RAID, x, z, frame)
	local ROAD, n = RAID.ROAD, RAID.at
	local reach = self.ai.gridgm.gridSize + self:raidSpeed(RAID) * (frame - RAID.turnFrame) / Toolbox.SECOND
	while n < RAID.count and Toolbox.DistanceSquared(x, z, ROAD[2 * n - 1], ROAD[2 * n]) < reach * reach do
		n = n + 1
	end
	return n
end

--a MOVE to every unit of the raid, to the next point of its road (raidNext); at the end of the road, to the target, or
--to where it flees
function RaiderTM:raidMove(RAID, frame)
	local T, x, z = RAID.FLEE and RAID.FLEE.x and RAID.FLEE or RAID.TARGET, self:raidPlace(RAID)
	if not (T and x) then
		return
	end
	local ROAD, n = RAID.ROAD, self:raidNext(RAID, x, z, frame)
	RAID.at = n
	local toX, toZ = T.x, T.z
	if n < RAID.count then
		toX, toZ = ROAD[2 * n - 1], ROAD[2 * n]
	end
	for _, behaviour in ipairs(RAID.UNITS) do
		self.ai.militarytm:linePlace(behaviour, toX, toZ, frame)
	end
end

function RaiderTM:raidSpeed(RAID) --of its slowest unit
	local least = HUGE
	for _, behaviour in ipairs(RAID.UNITS) do
		least = math.min(least, behaviour.UNIT.speed or 0)
	end
	return least < HUGE and math.max(least, 1) or 1
end

-- the flight

--where the raid does not win (see the top): here, at one of its units, or ahead, on its road up to where it goes now;
--nil if it wins; then the enemies there and the place. In flight only here
function RaiderTM:raidDanger(RAID, frame)
	local most, atX, atZ = 0, nil, nil ---@type number, number?, number?
	local function look(x, z)
		local foes = self:raidFoes(x, z)
		if foes > most then
			most, atX, atZ = foes, x, z
		end
	end
	for _, behaviour in ipairs(RAID.UNITS) do
		local x, z = behaviour:Position()
		if x then
			look(x, z)
		end
	end
	if not wins(RAID, most) then
		return "here", most, atX, atZ
	end
	local T, x, z = RAID.TARGET, self:raidPlace(RAID)
	if RAID.FLEE or not (T and x) then
		return nil
	end
	for n = RAID.at, self:raidNext(RAID, x, z, frame) do
		if n < RAID.count then
			look(RAID.ROAD[2 * n - 1], RAID.ROAD[2 * n])
		end
	end
	if not wins(RAID, most) then
		return "ahead", most, atX, atZ
	end
	return nil
end

--its flight at this turn: fleeing, on its way out; flees, just over, out of their fire: it votes again; nil: it has
--none, or no place to go to: it goes on
function RaiderTM:raidFlees(RAID, frame)
	local at, foes, x, z = self:raidDanger(RAID, frame)
	if at and not RAID.FLEE then
		RAID.FLEE = { frame = frame, lookFrame = nil, x = nil, z = nil }
		self:fleeLine(RAID, at, foes, x, z, frame)
	end
	if at == "here" then
		self:raidAway(RAID, frame)
		return RAID.FLEE.x and "fleeing" or nil
	elseif RAID.FLEE then
		self:fleeOver(RAID, "out", frame)
		return "flees"
	end
	return nil
end

--where the raid flees to: the closest cell, by the road with the costs of the scouts, that leaves the fire as soon as it
--can, where it wins; another one only when it does not win there any more or is there, once a turn of Schedule.STEP
function RaiderTM:raidAway(RAID, frame)
	local FLEE, _, _, x, z = RAID.FLEE, self:raidPlace(RAID)
	if not x or FLEE.lookFrame and frame - FLEE.lookFrame < Schedule.STEP then
		return
	end
	FLEE.lookFrame = frame
	local size = self.ai.gridgm.gridSize
	local there = not FLEE.x or Toolbox.DistanceSquared(x, z, FLEE.x, FLEE.z) < size * size
	if not there and wins(RAID, self:raidFoes(FLEE.x, FLEE.z)) then
		return
	end
	FLEE.x, FLEE.z = nil, nil
	local pathgm, gridgm, COSTS = self.ai.pathgm, self.ai.gridgm, self.ai.scouttm:ScoutCosts(frame, RAID.UNIT)
	pathgm:Fan(RAID.UNIT.mtype, x, z, COSTS)
	local least = HUGE
	for i = 1, gridgm.gridArea do
		local POS = gridgm.CELLS[i].POS
		local road = pathgm:FanLength(POS.x, POS.z)
		if road < least and wins(RAID, self:raidFoes(POS.x, POS.z)) then
			FLEE.x, FLEE.z, least = POS.x, POS.z, road
		end
	end
	if FLEE.x then
		local LABS = self.ai.alliesam.LAB_LIST
		self:raidTakes(RAID, pathgm:Path(RAID.UNIT.mtype, LABS, x, z, FLEE.x, FLEE.z, self.TRY_ROAD, COSTS))
	end
end

--an enemy comes into the sight of the alliance: one that hits the ground, the raid within its range and what it goes in
--a turn
function RaiderTM:UnitEnteredLos(unitID, unitTeam, allyTeam, unitDefID)
	local RAID, enemyam = self.RAID, self.ai.enemyam
	if not RAID or RAID.alarm or allyTeam ~= self.ai.allyId or not enemyam.ENEMY_TEAMS[unitTeam] then
		return
	end
	local UNIT = self.ai.armygm.DEFS[unitDefID] ---@type table?
	local range = UNIT and UNIT.RANGE.G or 0
	local enemyX, enemyZ = enemyam:Where(unitID)
	local reach = range + self.ai.gridgm.gridSize + self:raidSpeed(RAID) * AHEAD
	for _, behaviour in ipairs(range > 0 and enemyX and RAID.UNITS or {}) do
		local x, z = behaviour:Position()
		RAID.alarm = RAID.alarm or x and Toolbox.DistanceSquared(x, z, enemyX, enemyZ) <= reach * reach or false
	end
end

-- how it went

--a hit of a unit of the raid on an enemy, or on it: its metal (DamageAM: what a hit is), of the raid and of its target,
--and who hit it
function RaiderTM:UnitDamaged(unit, attacker, damage)
	local RAID = self.RAID
	if not RAID then
		return
	end
	local unitID, damageam, dealt, hurt = unit:ID(), self.ai.damageam, 0, 0
	local OURS = RAID.BY_ID[unitID]
	if OURS then
		if not damageam:isHit(attacker, damage) then
			return
		end
		hurt, RAID.alarm = damageam:metalOf(OURS.UNIT, unitID, damage:Damage()), true
		self:raidFound(RAID, attacker)
	elseif attacker and RAID.BY_ID[attacker:ID()] and self.ai.enemyam.ENEMY_TEAMS[unit:Team()] then
		local UNIT = self.ai.armygm.DEFS[Spring.GetUnitDefID(unitID) or 0] ---@type table?
		dealt = UNIT and damageam:isHit(nil, damage) and damageam:metalOf(UNIT, unitID, damage:Damage()) or 0
	end
	RAID.hurt, RAID.hurtAll = RAID.hurt + hurt, RAID.hurtAll + hurt
	RAID.dealt, RAID.dealtAll = RAID.dealt + dealt, RAID.dealtAll + dealt
	if dealt + hurt > 0 and RAID.TARGET and not RAID.TARGET.explore then
		self.ai.signalsam:RaidHits(RAID.TARGET.i, dealt, hurt)
	end
end

function RaiderTM:raidFound(RAID, attacker) --the enemy that hit the raid, if it is known who: once
	local id = attacker and attacker:ID()
	local UNIT = id and not RAID.FOUND[id] and self.ai.armygm.DEFS[Spring.GetUnitDefID(id) or 0] ---@type table?
	if UNIT then
		RAID.FOUND[id], RAID.found, RAID.foundCount = true, RAID.found + UNIT.metalCost, RAID.foundCount + 1
	end
end

function RaiderTM:raidLearns(RAID) --the raid is over: the memory of the alliance (see the top)
	local signalsam = self.ai.signalsam
	local part = ForecastTM.PartFound(RAID.found, self.ai.enemyam:KnownMetal())
	signalsam:RaidLearns(ForecastTM.Corrected(signalsam.raidMemory, part))
end

function RaiderTM:raidDead(behaviour, frame) --a unit of the raid is dead; with the last one the raid is over
	local RAID = self.RAID
	if not RAID then
		return
	end
	RAID.BY_ID[behaviour.id] = nil
	RAID.metal = RAID.metal - behaviour.UNIT.metalCost
	for n, other in ipairs(RAID.UNITS) do
		if other == behaviour then
			table.remove(RAID.UNITS, n)
			break
		end
	end
	if #RAID.UNITS == 0 then
		if RAID.FLEE then
			self:fleeOver(RAID, "dead", frame)
		end
		if RAID.TARGET and not RAID.TARGET.explore then
			self:raidDone(RAID, RAID.TARGET, "dead", frame)
		end
		self:raidLearns(RAID)
		self:raidEnd(RAID, frame)
		self.RAID = nil
	end
end

-- the black box

local function ratioOf(metal, foes) --999 with no enemy, 0 with nobody that goes
	return metal == 0 and 0 or foes > 0 and math.min(metal / foes, 999) or 999
end

--"[SGO bb] <frame> <team> raid event=start raid=1 why=- metal=540 units=10 home=162 keep=108 x=3000 z=2500 cell=812
--tox=4100 toz=2500 secs=48.0 vote=0.420 bare=150 inside=0.55 near=0.10 deep=0.80 lone=0.90 share=1.00 second=0.310
--known=7 expect=90 there=0 road=90 guess=60 memory=0.030 army=2000 ratio=6.00": the raid starts, or goes to another
--target (event=target, why: how the last one was over); what it has, what stays for the defence and what the defence
--asks; where it is, the cell, the place and the seconds of the road; the vote and its parts, the second vote, how many
--cells with something bare are known; the enemy expected and its three parts (guess: 0 for a raid that is out), the
--memory (-1: none yet), the army of the enemy known, and what it has over what it expects (999: nobody). event=explore:
--a cell to look at, with its vote, age (over the time of the game) and deep
function RaiderTM:raidLine(RAID, T, event, how, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local _, _, x, z = self:raidPlace(RAID)
	local ROAD, length, lastX, lastZ = RAID.ROAD, 0, x, z
	for n = 1, RAID.count do
		length = length + Toolbox.Distance(lastX, lastZ, ROAD[2 * n - 1], ROAD[2 * n])
		lastX, lastZ = ROAD[2 * n - 1], ROAD[2 * n]
	end
	local text =
		"event=%s raid=%d why=%s metal=%d units=%d home=%d keep=%d x=%d z=%d cell=%d tox=%d toz=%d secs=%.1f vote=%.3f"
	text = string.format(
		text,
		event,
		RAID.id,
		how or "-",
		RAID.metal,
		#RAID.UNITS,
		(self:GuardForce()),
		self:raidKeep(),
		x,
		z,
		T.i,
		T.x,
		T.z,
		length / self:raidSpeed(RAID),
		T.vote
	)
	if T.explore then
		text = text .. string.format(" age=%.2f deep=%.2f", T.age, T.deep)
	else
		local parts = " bare=%d inside=%.2f near=%.2f deep=%.2f lone=%.2f share=%.2f second=%.3f known=%d"
		text = text .. string.format(parts, T.bare, T.inside, T.near, T.deep, T.lone, T.share, T.second, T.known)
		text = text .. self:expectText(T, RAID.metal)
	end
	DebugGM.BB(frame, self.teamId, "raid", text)
end

function RaiderTM:expectText(T, metal)
	local text = " expect=%d there=%d road=%d guess=%d memory=%.3f army=%d ratio=%.2f"
	local _, army = self:raidGuess()
	local memory = self.ai.signalsam.raidMemory or -1
	return string.format(text, T.expect, T.there, T.onRoad, T.guess, memory, army, ratioOf(metal, T.expect))
end

--"[SGO bb] <frame> <team> raid event=done raid=1 how=done cell=812 secs=61.0 dealt=150 hurt=40 metal=500 celldealt=300
--cellhurt=100 share=0.75": a target is over
--(raidEnds, flees; dead: the raid is), the seconds since it was voted, the metal of the damage done and taken since,
--what the raid has left; then of all the raids of the alliance on that cell, and its share in the next votes
function RaiderTM:raidDone(RAID, T, how, frame)
	if DebugGM.BLACKBOX then
		local text =
			"event=done raid=%d how=%s cell=%d secs=%.1f dealt=%d hurt=%d metal=%d celldealt=%d cellhurt=%d share=%.2f"
		local seconds = (frame - RAID.targetFrame) / Toolbox.SECOND
		local share, dealt, hurt = self.ai.signalsam:RaidShare(T.i)
		text = string.format(text, RAID.id, how, T.i, seconds, RAID.dealt, RAID.hurt, RAID.metal, dealt, hurt, share)
		DebugGM.BB(frame, self.teamId, "raid", text)
	end
end

--"[SGO bb] <frame> <team> raid event=flee raid=1 at=here cell=812 x=3000 z=2500 foes=430 towers=90 mobile=340
--ratio=1.26 metal=540 units=10": it flees, or takes another road (at=ahead): its target (0: none), the place where the
--enemies are the most, their metal, of the towers and of the others, its metal over theirs, what it has
function RaiderTM:fleeLine(RAID, at, foes, x, z, frame)
	if DebugGM.BLACKBOX then
		local mobile = self:raidFoes(x, z, true)
		local text =
			"event=flee raid=%d at=%s cell=%d x=%d z=%d foes=%d towers=%d mobile=%d ratio=%.2f metal=%d units=%d"
		local cell, towers, ratio =
			RAID.TARGET and RAID.TARGET.i or 0, math.max(0, foes - mobile), ratioOf(RAID.metal, foes)
		text = string.format(text, RAID.id, at, cell, x, z, foes, towers, mobile, ratio, RAID.metal, #RAID.UNITS)
		DebugGM.BB(frame, self.teamId, "raid", text)
	end
end

--"[SGO bb] <frame> <team> raid event=fled raid=1 how=out secs=3.8 metal=432 units=8": its flight is over, out of their
--fire or dead, in how long, and what it has left
function RaiderTM:fleeOver(RAID, how, frame)
	if DebugGM.BLACKBOX then
		local seconds = (frame - RAID.FLEE.frame) / Toolbox.SECOND
		local text = "event=fled raid=%d how=%s secs=%.1f metal=%d units=%d"
		DebugGM.BB(frame, self.teamId, "raid", string.format(text, RAID.id, how, seconds, RAID.metal, #RAID.UNITS))
	end
	RAID.FLEE = nil
end

--"[SGO bb] <frame> <team> raid event=end raid=1 how=dead secs=300.0 dealt=900 hurt=540 targets=4 expect=90 found=430
--foundunits=3 army=2000 memory=0.120": the whole raid; what it expected at its start, the metal and the number of the
--enemies that hit it, the army of the enemy known now, the memory from now on
function RaiderTM:raidEnd(RAID, frame)
	if DebugGM.BLACKBOX then
		local text = "event=end raid=%d how=dead secs=%.1f dealt=%d hurt=%d targets=%d expect=%d found=%d foundunits=%d"
		local seconds = (frame - RAID.frame) / Toolbox.SECOND
		text = string.format(
			text,
			RAID.id,
			seconds,
			RAID.dealtAll,
			RAID.hurtAll,
			RAID.targets,
			RAID.expect,
			RAID.found,
			RAID.foundCount
		)
		local _, army = self:raidGuess()
		text = text .. string.format(" army=%d memory=%.3f", army, self.ai.signalsam.raidMemory)
		DebugGM.BB(frame, self.teamId, "raid", text)
	end
end

--"[SGO bb] <frame> <team> raid event=no why=memory home=308 keep=108 metal=200 units=3 cell=812 expect=90 there=0
--road=90 guess=60 memory=0.030 army=2000 ratio=2.22 most=3.33": once a minute while our push is out and no raid is:
--why, the first of metal (none over the defence), units (one alone), memory (it expects too many everywhere), or of
--raidTargets; the metal of the group, what stays; what would go; the cell of the best vote as if it won everywhere,
--what it expects there and its ratio, and the highest ratio of all the targets: with a bar under it a raid goes (cell=0
--with no target)
function RaiderTM:raidNo(frame, over, guess)
	local ALL, GOES = self:raidPick(HUGE), self:raidPick(over)
	local metal, BEST, most = GOES and GOES.metal or 0, nil, 0 ---@type number, table?, number
	local x, z
	if ALL then
		_, _, x, z = self:raidPlace(ALL)
	end
	if ALL and x and self.ai.controlam:EnemyWay() then
		local COSTS = self.ai.scouttm:ScoutCosts(frame, ALL.UNIT)
		self.ai.pathgm:Fan(ALL.UNIT.mtype, x, z, COSTS)
		for _, T in ipairs(self:raidTargets(ALL, x, z, true)) do
			self:raidRoad(ALL, T, x, z, COSTS, true)
			T.guess, T.expect = guess, math.max(T.there, T.onRoad, guess)
			BEST, most = BEST or T, math.max(most, ratioOf(metal, T.expect))
		end
	end
	local text = "event=no why=%s home=%d keep=%d metal=%d units=%d cell=%d"
	local units = GOES and #GOES.UNITS or 0
	text = string.format(text, self.raidWhy, self:GuardForce(), self:raidKeep(), metal, units, BEST and BEST.i or 0)
	if BEST then
		text = text .. self:expectText(BEST, metal) .. string.format(" most=%.2f", most)
	end
	DebugGM.BB(frame, self.teamId, "raid", text)
end

--a leak is over: "[SGO bb] <frame> <team> raidleak key=-3 ours=yes raid=540 home=162 metal=300 dmetal=54": if it was of
--our section, the metal of the raid that was out when it started (0: none) and of the raiders left in defence, its
--metal then, what it destroyed
function RaiderTM:RaidLeak(LEAK, destroyed, frame)
	local text = "key=%d ours=%s raid=%d home=%d metal=%d dmetal=%d"
	local ours = LEAK.ours and "yes" or "no"
	text = string.format(text, LEAK.key, ours, LEAK.raidMetal, LEAK.homeMetal, LEAK.born, destroyed)
	DebugGM.BB(frame, self.teamId, "raidleak", text)
end
