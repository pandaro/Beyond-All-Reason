shard_include("toolbox")
shard_include("debug_gm")
shard_include("schedule")

--the group of raiders of the team (order 112, pandaro; order 146: a module of its own; its units are RaiderB): who is in
--it, how many it wants, which leak it goes to, where it waits; how it goes there is in raider_hunt.lua. The leaks are of
--TacticTM (tactic_leak.lua). It is the only answer to who passes the line: no unit of the line, of a push, or on its way
--to the line goes, not even with the enemy in the base.
--The quota (guardWants, order 116, pandaro) is metal: a part of the metal that comes in, whatever the enemy has; with
--LEAK_QUOTA (order 150, pandaro), whatever comes in, two raiders of the type that the labs make now (Pair) and the leaks foretold by
--their correction (ForecastTM:LeakForecast, LeakFix). A raider of any level counts for what it costs. Under it (the dead are replaced) the labs make raiders (GuardLacks,
--LabsTM:guardLot) and the ones that come out join the group (GuardOpen, RaiderB.Takes); who is in the line never
--does. With the income down no more are made, and nobody leaves the group.
--Where it goes (guardChoose). A leak is ours if it is across in our section (InPart; where two sections overlap, of both).
--One of ours: at once, always, the closest one now, in a straight line (order 149 bis, pandaro), or with BIGGEST the one
--with the most metal when it started, even if it is stronger than the group (order 150, pandaro); what is in sight before
--what is lost (the executor); the whole group. None of ours: one of
--an ally that is closer to the base of the ally than to the line, always; one closer to the line, only if our group is
--closer to it than the group of the ally (SignalsAM: GUARD_X), from where they are. Once gone for an ally it is not
--weighed again: it leaves only when that leak is over, or for one of ours. Then back to where it waits. A leak that no unit
--of the group can get to (ships, a land apart) is skipped (guardReaches).
--Where it waits (guardWait): half of the way (order 141, pandaro: they work better there than at three quarters) from the
--middle of our base to the cell of our section with the least defence (uncoveredCell). In a row: guardPlaces.
--With RAIDS what is over the defence leaves the group for a raid while our push is out (order 150, pandaro): raider_raid.lua.
--With no line there is no post: the group is with the army (MilitaryTM:enlist), its units still of it, till there is one
--(lend). The army counts them as its own network (MilitaryTM:Muster), for its rally point, Force and RezWant.
--The black box: a line guard a minute (guardLine); a line leak event=hunt when the group
--goes to a leak, event=left when it leaves the one of an ally for one of ours; the lines intercept (forecast_raiders.lua)

RaiderTM = class(Module)

local GUARD_KEY = Toolbox.GUARD_KEY
local QUOTA_SECONDS = 15 --of the metal income, the quota: a quarter of what comes in in a minute (pandaro)
local BIGGEST_LEAK = 0 --@tune 0 1 1: of our leaks the group goes to the biggest, 0: to the closest (order 150)
local RAIDS = 1 --@tune 0 1 1: what is over the defence raids (orders 150 and 151)
local LEAK_QUOTA = 0 --@tune 0 1 1: the quota is made of the leaks; 0: of the income (order 150)
local WAIT_PART = 0.5 --of the way from the base to the front, where it waits (pandaro)

local HUGE = math.huge
local NONE = {} ---@type table[]
local spGetGameFrame = Spring.GetGameFrame

RaiderTM.BIGGEST = BIGGEST_LEAK > 0 ---@type boolean
RaiderTM.RAIDS = RAIDS > 0 ---@type boolean
RaiderTM.LEAK_QUOTA = LEAK_QUOTA > 0 ---@type boolean

function RaiderTM:Name()
	return "RaiderTM"
end

function RaiderTM:internalName()
	return "raidertm"
end

function RaiderTM:Scope()
	return "team"
end

function RaiderTM:Init()
	self.teamId = self.ai.id ---@type integer
	self.GUARDS = {} ---@type table[] the RaiderB of the group
	self.LINE = nil ---@type table? its line (MilitaryTM.NewLine), nil with no unit at its post
	self.guardTarget, self.guardWhy = nil, nil ---@type table?, string? the leak it is on, and why: mine, closer, inbase
	self.guardX, self.guardZ = nil, 0 ---@type number?, number its post: of its leak, or where it waits; nil without a line
	self.waitX, self.waitZ, self.waitCell = nil, 0, 0 ---@type number?, number, integer where it waits, for which cell
	self.waitDefence = 0 ---@type number the defence of that cell
	self.RAIDER = nil ---@type table? the UNIT of the raider that the labs make now (RaiderIs); nil before the first
	self:initRaid()
	self.guardFrame = 0 ---@type integer the frame of the last line guard of the minute
end

-- its units: RaiderB tells when one is there and when it dies

function RaiderTM:Add(behaviour)
	self.GUARDS[#self.GUARDS + 1] = behaviour
	local militarytm = self.ai.militarytm
	militarytm:Muster(behaviour)
	if self.guardX then
		behaviour.post = GUARD_KEY --its place at the next turn
	else
		militarytm:toSquad(behaviour)
	end
end

function RaiderTM:Remove(behaviour) --it is dead
	local militarytm = self.ai.militarytm
	if behaviour.raid then
		militarytm:Dismiss(behaviour)
		self:raidDead(behaviour, spGetGameFrame())
		return
	elseif behaviour.squad then --with the army
		militarytm:Remove(behaviour)
	else
		if self.LINE then
			militarytm:LineLost(self.LINE, behaviour)
		end
		militarytm:Dismiss(behaviour)
	end
	local GUARDS = self.GUARDS
	for n = 1, #GUARDS do
		if GUARDS[n] == behaviour then
			table.remove(GUARDS, n)
			return
		end
	end
end

--with no line the group is with the army, in the squad of its network, at the posts of the army; with one it is back at
--its own
function RaiderTM:lend(fronts)
	local militarytm = self.ai.militarytm
	for _, behaviour in ipairs(self.GUARDS) do
		if fronts == 0 and not behaviour.squad then
			behaviour.post, behaviour.lineX = nil, nil
			militarytm:enlist(behaviour)
		elseif fronts > 0 and behaviour.squad then
			militarytm:leave(behaviour)
			behaviour.post, behaviour.lineX = GUARD_KEY, nil
		end
	end
end

-- the turn

--its turn, before the one of the army: the leaks, where the group goes, its line
function RaiderTM:Update()
	local frame, tactictm = spGetGameFrame(), self.ai.tactictm
	local _, _, fronts = tactictm:Line()
	tactictm:leakLook(frame)
	self.ai.forecasttm:NeedTurn(frame)
	self:raidTurn(frame, fronts)
	self:guardLook(fronts, frame)
	self:lend(fronts)
	self:turnLine(frame)
end

--the line of the group: who hunts a leak goes on its own (huntPlaces), who waits stands in its row (guardPlaces), both with
--no fight; with the leak lost it is a line as the others (MilitaryTM:turnLine)
function RaiderTM:turnLine(frame)
	local militarytm = self.ai.militarytm
	local LINE = militarytm:GroupLine(self.LINE, GUARD_KEY, self.GUARDS)
	if LINE and LINE.count == 0 then
		if LINE.fighting then
			militarytm:endLineFight(LINE, LINE.fallen >= LINE.units and "dead" or "over", frame)
		end
		self:leakPays(LINE.killedAll, LINE.lostAll)
		LINE = nil
	end
	self.LINE = LINE
	if LINE then
		LINE.leak, LINE.postX, LINE.postZ = true, self.guardX, self.guardZ
		self:turnGroup(LINE, frame)
	end
	self:overLook(frame)
end

function RaiderTM:turnGroup(LINE, frame)
	local militarytm, PREY = self.ai.militarytm, self:LeakPrey()
	if not PREY and self.guardTarget then
		militarytm:turnLine(LINE, frame)
	elseif militarytm:lineCentre(LINE) then
		if LINE.fighting then
			militarytm:endLineFight(LINE, "hunt", frame)
		end
		if PREY then
			self:huntPlaces(LINE, PREY, frame, true)
		else
			self:guardPlaces(LINE, frame)
		end
	end
end

function RaiderTM:overLook(frame) --the black box only: who of the group is beyond the line (military_over.lua)
	if not DebugGM.BLACKBOX then
		return
	end
	for _, behaviour in ipairs(self.GUARDS) do
		if not behaviour.squad then
			self.ai.militarytm:overUnit(behaviour, frame)
		end
	end
	for _, behaviour in ipairs(self.RAID and self.RAID.UNITS or NONE) do
		self.ai.militarytm:overUnit(behaviour, frame)
	end
end

--a unit dies, of any team: an enemy is killed for the line of the group near it
function RaiderTM:UnitDead(unit)
	local LINE = self.LINE
	if LINE then
		local UNIT, metal, x, z = self.ai.enemyam:DeadWorth(unit)
		if UNIT then
			self.ai.militarytm:LineKills(LINE, UNIT, metal, x, z)
		end
	end
end

-- what TacticTM and MilitaryTM ask

function RaiderTM:OnLeak(LEAK) --the group is on that leak, and it has a unit
	return LEAK == self.guardTarget and #self.GUARDS > 0
end

--a leak is over (TacticTM:leakEnd), and how: the group leaves it; how many were on it
function RaiderTM:LeakEnds(LEAK, how, frame)
	if LEAK ~= self.guardTarget then
		return 0
	end
	local _, _, guards = self:GuardMiddle()
	self:guardLeave(how, frame)
	return guards
end

function RaiderTM:LeakTurns(LEAK) --the enemy of the leak is lost, or there again: new places for who is on it
	if LEAK == self.guardTarget then
		self.ai.militarytm:newPlaces(self.LINE)
	end
end

--what the line of the group killed and lost is of its leak
function RaiderTM:leakPays(killed, lost)
	local LEAK = self.guardTarget
	if LEAK then
		LEAK.killed, LEAK.lost = LEAK.killed + killed, LEAK.lost + lost
	end
end

function RaiderTM:LeakPrey() --the blob that the group hunts; nil if it hunts none, or it is lost
	local LEAK = self.guardTarget
	return LEAK and LEAK.control == "attack" and self.ai.enemyam:BlobByID(LEAK.blobId) or nil
end

function RaiderTM:WaitLine() --its line while it is on no leak, nil if not
	return not self.guardTarget and self.LINE or nil
end

-- the quota

function RaiderTM:RaiderIs(UNIT) --a lab makes a lot of raiders, of that type (LabsTM:guardLot)
	self.RAIDER = UNIT
end

function RaiderTM:Pair() --the metal of two raiders of the type that the labs make now; 0 before the first
	return self.RAIDER and 2 * self.RAIDER.metalCost or 0
end

function RaiderTM:RaidersAlive() --the metal and the number of the raiders of the team, the group and the raid
	local metal, count = self:GuardForce()
	local raidMetal, raidCount = self:RaidForce()
	return metal + raidMetal, count + raidCount
end

function RaiderTM:incomeWants() --the quota by the metal income, and that income, a second
	local income = self.ai.economytm:Now("metal", "income")
	return income * QUOTA_SECONDS, income
end

function RaiderTM:ForecastQuota() --the quota by the leaks (order 150)
	local forecasttm = self.ai.forecasttm
	return self:Pair() + forecasttm:LeakForecast() * forecasttm:LeakFix()
end

--the metal of raiders wanted. With LEAK_QUOTA and no raider made yet, huge: two of a type not known, that the first lot tells
function RaiderTM:guardWants()
	if self.LEAK_QUOTA then
		return self.RAIDER and self:ForecastQuota() or HUGE
	end
	return (self:incomeWants())
end

function RaiderTM:GuardOpen() --the group is under its quota: a raider out of a lab joins it
	return self:RaidersAlive() < self:guardWants()
end

--the metal of raiders that the group lacks, with the ones that our labs make already; not over 0: it lacks none
function RaiderTM:GuardLacks()
	local metal, making = self:RaidersAlive(), self.ai.labstm:RaidersMade()
	return self:guardWants() - metal - making
end

-- which leak

--why the group, whose middle is at the squared distance from the leak of an ally, goes to it: inbase, closer; nil: it
--does not. Of two allies one is enough for inbase, and it has to be closer than the group of each
function RaiderTM:helpWhy(LEAK, distance)
	local x, z, signalsam, tactictm = LEAK.blobX, LEAK.blobZ, self.ai.signalsam, self.ai.tactictm
	local closer = nil ---@type boolean?
	for _, team in ipairs(self.ai.alliesam.TEAMS) do
		if team ~= self.teamId and tactictm:InPartOf(team, x, z) then
			if tactictm:nearBase(team, x, z) then
				return "inbase"
			end
			local theirX = signalsam.GUARD_X[team]
			local theirs = theirX and Toolbox.DistanceSquared(x, z, theirX, signalsam.GUARD_Z[team]) or HUGE
			closer = closer ~= false and distance < theirs
		end
	end
	return closer and "closer" or nil
end

--a unit of the group can get to the leak: to its middle, that may be on a slope where nobody stands, or to one of its
--units; true with no unit in the group
function RaiderTM:guardReaches(LEAK)
	local mapgm, enemyam, GUARDS = self.ai.mapgm, self.ai.enemyam, self.GUARDS
	for _, behaviour in ipairs(GUARDS) do
		local mtype, x, z = behaviour.UNIT.mtype, behaviour:Position()
		if x and mapgm:Reachable(mtype, x, z, LEAK.blobX, LEAK.blobZ) then
			return true
		end
		for n = 1, x and LEAK.idCount or 0 do
			local enemyX, enemyZ = enemyam:PlaceOf(LEAK.IDS[n])
			if enemyX and mapgm:Reachable(mtype, x, z, enemyX, enemyZ) then
				return true
			end
		end
	end
	return #GUARDS == 0
end

--for the black box: the seconds for the group to meet the leak, from x, z, at speed, elmos a second (EnemyAM:MeetPoint; of
--one never met, or lost, to where it is or was last). With no unit in the group the elmos are the seconds
function RaiderTM:leakSeconds(LEAK, x, z, speed)
	local enemyam, secs = self.ai.enemyam, nil ---@type table, number?
	local BLOB = enemyam:BlobByID(LEAK.blobId)
	if BLOB and not LEAK.inside then --inside: they are not at the middle of the blob
		local _, _, meets = enemyam:MeetPoint(BLOB, x, z, speed)
		secs = meets
	end
	return secs or Toolbox.Distance(x, z, LEAK.blobX, LEAK.blobZ) / speed
end

function RaiderTM:guardSpeed() --of its slowest unit: the whole group goes; 1 with none
	local least = HUGE
	for _, behaviour in ipairs(self.GUARDS) do
		least = math.min(least, behaviour.UNIT.speed or 0)
	end
	return least < HUGE and math.max(least, 1) or 1
end

--of the leaks in our section that the group reaches, the closest to x, z, or the biggest when it started (of two the
--oldest); what is in sight first (see the top); nil if none. With all also how many there are: the black box
function RaiderTM:ourLeak(x, z, biggest, all)
	local tactictm = self.ai.tactictm
	local BEST, least, seen, count = nil, HUGE, false, 0 ---@type table?, number, boolean, integer
	for _, LEAK in ipairs(tactictm.LEAKS) do
		if tactictm:InPart(LEAK.blobX, LEAK.blobZ) then
			local attack = LEAK.control == "attack"
			local cost = biggest and -LEAK.born or Toolbox.DistanceSquared(x, z, LEAK.blobX, LEAK.blobZ)
			local better = attack and not seen or attack == seen and cost < least
			local reached = (better or all) and self:guardReaches(LEAK)
			count = count + (reached and 1 or 0)
			if better and reached then
				BEST, least, seen = LEAK, cost, attack
			end
		end
	end
	return BEST, count
end

--the leak the group goes to and why (see the top), from x, z, the middle of its guards units; nil if none
function RaiderTM:guardChoose(x, z, guards)
	local tactictm, least = self.ai.tactictm, HUGE
	local BEST = self:ourLeak(x, z, self.BIGGEST)
	if BEST then
		return BEST, "mine"
	elseif guards == 0 then
		return nil, nil
	elseif self.guardTarget and self.guardWhy ~= "mine" then
		return self.guardTarget, self.guardWhy
	end
	local bestWhy = nil ---@type string?
	for _, LEAK in ipairs(tactictm.LEAKS) do
		local distance = Toolbox.DistanceSquared(x, z, LEAK.blobX, LEAK.blobZ)
		local why = LEAK.control == "attack" and distance < least and self:helpWhy(LEAK, distance)
		if why and self:guardReaches(LEAK) then
			BEST, least, bestWhy = LEAK, distance, why
		end
	end
	return BEST, bestWhy
end

--at every turn, once the leaks are looked at: where the group is, for the allies; where it waits; its leak, its post
function RaiderTM:guardLook(fronts, frame)
	local x, z, guards = self:GuardMiddle()
	self.ai.signalsam:GuardAt(self.teamId, x, z)
	if fronts == 0 then
		self.guardX, self.waitX = nil, nil
		return
	end
	self:guardWait()
	local LEAK, why = self:guardChoose(x or self.waitX, z or self.waitZ, guards)
	local OLD = self.guardTarget
	if LEAK ~= OLD then
		if OLD and self.guardWhy ~= "mine" and DebugGM.BLACKBOX then
			local text = "event=left key=%d blob=%d why=%s units=%d"
			local line = string.format(text, OLD.key, OLD.blobId, why or "nobody", guards)
			DebugGM.BB(frame, self.teamId, "leak", line)
		end
		self:guardLeave("left", frame)
	end
	local new = LEAK and (LEAK ~= OLD or why ~= self.guardWhy)
	self.guardTarget, self.guardWhy = LEAK, why
	self.guardX, self.guardZ = self.waitX, self.waitZ
	if LEAK then
		self.guardX, self.guardZ = LEAK.controlX, LEAK.controlZ
		if new then
			self:huntLine(LEAK, guards, frame, LEAK ~= OLD and OLD or nil)
		end
		self:GuardGo(LEAK, why, frame)
		self.ai.forecasttm:MeetStart(LEAK, why, frame)
	end
	self.ai.forecasttm:LeakVotes(LEAK, x, z, guards, frame)
	if frame >= self.guardFrame + Toolbox.MINUTE then
		self.guardFrame = frame
		self:guardLine(frame)
	end
end

--the group leaves its leak, if any, and why (ForecastTM:MeetEnd): what its line killed and lost is of the leak, its units take a new place
function RaiderTM:guardLeave(how, frame)
	local LEAK = self.guardTarget
	self.ai.forecasttm:MeetLeft(LEAK, how, frame)
	self:leakPays(self:GuardFree())
	self.guardTarget, self.guardWhy = nil, nil
end

-- where it waits

--the cell of our section with the least defence of the ground (AlliesAM:CellDefence); of two the farthest from the middle
--of the section: its centre, its index and its defence
function RaiderTM:uncoveredCell()
	local XS, ZS, count = self.ai.tactictm:Line()
	local sumX, sumZ = 0, 0
	for n = 1, count do
		sumX, sumZ = sumX + XS[n], sumZ + ZS[n]
	end
	local best, cell, least, far = 1, 0, HUGE, -1
	for n = 1, count do
		local i = self.ai.gridgm:RawPosToIndex(XS[n], ZS[n])
		local defence = i and self.ai.alliesam:CellDefence(self.teamId, i) or HUGE
		local distance = Toolbox.DistanceSquared(XS[n], ZS[n], sumX / count, sumZ / count)
		if defence < least or defence == least and distance > far then
			best, cell, least, far = n, i or 0, defence, distance
		end
	end
	return XS[best], ZS[best], cell, least
end

function RaiderTM:guardWait() --WAIT_PART of the way from the middle of our base to that cell; without a base, at the cell
	local x, z, cell, defence = self:uncoveredCell()
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	baseX, baseZ = baseX or x, baseZ or z
	self.waitX, self.waitZ = baseX + WAIT_PART * (x - baseX), baseZ + WAIT_PART * (z - baseZ)
	self.waitCell, self.waitDefence = cell, defence
end

-- the lines of the black box

--"[SGO bb] <frame> <team> guard event=minute income=14.5 want=218 metal=108 units=2 making=54 makingunits=1 x=900 z=1200
--cell=812 defence=0 leak=-5": the metal income a second and the quota in metal; the raiders there and
--made by the labs, with their metal; where it waits, for which cell and with what defence there; the key of the leak it is
--on, 0 if none
function RaiderTM:guardLine(frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local metal, count = self:GuardForce()
	local making, units = self.ai.labstm:RaidersMade()
	local _, income = self:incomeWants()
	local text = "event=minute income=%.1f want=%.0f metal=%d units=%d making=%d makingunits=%d"
		.. " x=%d z=%d cell=%d defence=%d leak=%d"
	local line = string.format(
		text,
		income,
		math.min(self:guardWants(), 99999),
		metal,
		count,
		making,
		units,
		self.waitX or 0,
		self.waitZ,
		self.waitCell,
		math.min(self.waitDefence, 99999),
		self.guardTarget and self.guardTarget.key or 0
	)
	DebugGM.BB(frame, self.teamId, "guard", line)
end

--"[SGO bb] <frame> <team> leak event=hunt key=-3 blob=12 why=mine units=3 metal=162 secs=7.4 frames=0 harm=270
--reach=8.1 worth=33.3 leaks=2 before=-4 left=-4 leftsecs=9.0": the group goes to the leak, or goes on for another why; the seconds till the
--first of its units meets it (never: none does), and how long after the start of the leak; the damage that its units may do
--(EnemyAM:Harm), the seconds of the group (leakSeconds), the one over the other; how many leaks of ours the group reaches and
--which one is the closest (the same, for one of an ally); the leak LEFT for it, still open, and the
--seconds of the group to meet that one now (0, -1.0: none)
function RaiderTM:huntLine(LEAK, guards, frame, LEFT)
	if not DebugGM.BLACKBOX then
		return
	end
	local secs = self:GuardMeets(LEAK)
	local text = "event=hunt key=%d blob=%d why=%s units=%d metal=%d secs=%s frames=%d"
	local time = secs and string.format("%.1f", secs) or "never"
	local metal = self:GuardForce()
	local line = string.format(text, LEAK.key, LEAK.blobId, self.guardWhy, guards, metal, time, frame - LEAK.frame)
	local x, z = self:GuardMiddle()
	x, z = x or self.waitX or LEAK.blobX, z or self.waitZ
	local speed, harm = self:guardSpeed(), self.ai.enemyam:Harm(LEAK.IDS, LEAK.idCount)
	local reach = self:leakSeconds(LEAK, x, z, speed)
	local worth = harm > 0 and harm / math.max(reach, 1 / Toolbox.SECOND) or 0
	local CLOSEST, count = self:ourLeak(x, z, false, true)
	local before = self.guardWhy == "mine" and CLOSEST or LEAK
	text = " harm=%d reach=%.1f worth=%.2f leaks=%d before=%d"
	line = line .. string.format(text, harm, math.min(reach, 9999), worth, count, before.key)
	local leftSeconds = LEFT and math.min(self:leakSeconds(LEFT, x, z, speed), 9999) or -1
	line = line .. string.format(" left=%d leftsecs=%.1f", LEFT and LEFT.key or 0, leftSeconds)
	DebugGM.BB(frame, self.teamId, "leak", line)
end

shard_include("raider_hunt")
shard_include("raider_raid")
