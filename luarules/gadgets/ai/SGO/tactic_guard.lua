--the group of raiders of the team (order 112, pandaro), methods of TacticTM: how many it wants, which leak it goes to,
--where it waits. It is the only answer to who passes the line (tactic_leak.lua): no unit of the line, of a push, or on its
--way to the line goes, not even with the enemy in the base.
--The quota (guardWants, order 116, pandaro) is metal: a part of the metal that comes in, whatever the enemy has; a raider
--of any level counts for what it costs. Under it (the dead are replaced) the labs make raiders (GuardLacks,
--LabsTM:guardLot) and the ones that come out join the group (GuardOpen, MilitaryTM:guardJoin); who is in the line never
--does. With the income down no more are made, and nobody leaves the group.
--Where it goes (guardChoose). A leak is ours if it is across in our section (InPart; where two sections overlap, of both).
--One of ours: at once, always, the closest one, what is in sight before what is lost (the executor). None of ours: one of
--an ally that is closer to the base of the ally than to the line, always; one closer to the line, only if our group is
--closer to it than the group of the ally (SignalsAM: GUARD_X), from where they are. Once gone for an ally it is not
--weighed again: it leaves only when that leak is over, or for one of ours. Then back to where it waits. A leak that no unit
--of the group can get to (ships, a land apart) is skipped (guardReaches).
--Where it waits (guardWait): half of the way (order 141, pandaro: they work better there than at three quarters) from the middle of our base to the cell of our
--section with the least defence (uncoveredCell). In a row: MilitaryTM:guardPlaces.
--The black box: a line guard a minute (guardLine); a line leak event=hunt when the group
--goes to a leak, event=left when it leaves the one of an ally for one of ours

local GUARD_KEY = Toolbox.GUARD_KEY
local QUOTA_SECONDS = 15 --of the metal income, the quota: a quarter of what comes in in a minute (pandaro)
local WAIT_PART = 0.5 --of the way from the base to the front, where it waits (pandaro)

local HUGE = math.huge

function TacticTM:initGuard()
	self.guardTarget, self.guardWhy = nil, nil ---@type table?, string? the leak it is on, and why: mine, closer, inbase
	self.guardX, self.guardZ = nil, 0 ---@type number?, number its post: of its leak, or where it waits; nil without a line
	self.waitX, self.waitZ, self.waitCell = nil, 0, 0 ---@type number?, number, integer where it waits, for which cell
	self.waitDefence = 0 ---@type number the defence of that cell
	self.guardFrame = 0 ---@type integer the frame of the last line guard of the minute
end

-- the quota

function TacticTM:guardWants() --the metal of raiders wanted, and the metal income a second that it comes from
	local income = self.ai.economytm:Now("metal", "income")
	return income * QUOTA_SECONDS, income
end

function TacticTM:GuardOpen() --the group is under its quota: a raider out of a lab joins it
	return self.ai.militarytm:GuardForce() < self:guardWants()
end

--the metal of raiders that the group lacks, with the ones that our labs make already; not over 0: it lacks none
function TacticTM:GuardLacks()
	local metal, making = self.ai.militarytm:GuardForce(), self.ai.labstm:RaidersMade()
	return self:guardWants() - metal - making
end

-- which leak

function TacticTM:nearBase(team, x, z) --x, z is closer to the base of the team than to the line
	local baseX, baseZ = self.ai.alliesam:Base(team)
	return baseX ~= nil and Toolbox.DistanceSquared(x, z, baseX, baseZ) < self:LineDistance(x, z)
end

--why the group, whose middle is at the squared distance from the leak of an ally, goes to it: inbase, closer; nil: it
--does not. Of two allies one is enough for inbase, and it has to be closer than the group of each
function TacticTM:helpWhy(LEAK, distance)
	local x, z, signalsam = LEAK.blobX, LEAK.blobZ, self.ai.signalsam
	local closer = nil ---@type boolean?
	for _, team in ipairs(self.ai.alliesam.TEAMS) do
		if team ~= self.teamId and self:InPartOf(team, x, z) then
			if self:nearBase(team, x, z) then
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
function TacticTM:guardReaches(LEAK)
	local mapgm, enemyam, GUARDS = self.ai.mapgm, self.ai.enemyam, self.ai.militarytm.GUARDS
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

--the leak the group goes to and why (see the top), from x, z, the middle of its guards units; nil if none
function TacticTM:guardChoose(x, z, guards)
	local BEST, least, seen = nil, HUGE, false ---@type table?, number, boolean
	for _, LEAK in ipairs(self.LEAKS) do
		if self:InPart(LEAK.blobX, LEAK.blobZ) then
			local distance, attack = Toolbox.DistanceSquared(x, z, LEAK.blobX, LEAK.blobZ), LEAK.control == "attack"
			if (attack and not seen or attack == seen and distance < least) and self:guardReaches(LEAK) then
				BEST, least, seen = LEAK, distance, attack
			end
		end
	end
	if BEST then
		return BEST, "mine"
	elseif guards == 0 then
		return nil, nil
	elseif self.guardTarget and self.guardWhy ~= "mine" then
		return self.guardTarget, self.guardWhy
	end
	local bestWhy = nil ---@type string?
	for _, LEAK in ipairs(self.LEAKS) do
		local distance = Toolbox.DistanceSquared(x, z, LEAK.blobX, LEAK.blobZ)
		local why = LEAK.control == "attack" and distance < least and self:helpWhy(LEAK, distance)
		if why and self:guardReaches(LEAK) then
			BEST, least, bestWhy = LEAK, distance, why
		end
	end
	return BEST, bestWhy
end

--at every turn, once the leaks are looked at: where the group is, for the allies; where it waits; its leak, its post
function TacticTM:guardLook(fronts, frame)
	local militarytm = self.ai.militarytm
	local x, z, guards = militarytm:GuardMiddle()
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
		self:guardLeave()
	end
	local new = LEAK and (LEAK ~= OLD or why ~= self.guardWhy)
	self.guardTarget, self.guardWhy = LEAK, why
	self.guardX, self.guardZ = self.waitX, self.waitZ
	if LEAK then
		self.guardX, self.guardZ = LEAK.controlX, LEAK.controlZ
		if new then
			self:huntLine(LEAK, guards, frame)
		end
		militarytm:GuardGo(LEAK, why, frame)
	end
	for _, MINE in ipairs(self.LEAKS) do
		if MINE.control == "attack" and self:InPart(MINE.blobX, MINE.blobZ) then
			militarytm:interceptScout(MINE, frame)
		end
	end
	if frame >= self.guardFrame + Toolbox.MINUTE then
		self.guardFrame = frame
		self:guardLine(frame)
	end
end

--the group leaves its leak, if any: what its line killed and lost is of the leak, its units take a new place
function TacticTM:guardLeave()
	local LEAK = self.guardTarget
	local killed, lost = self.ai.militarytm:GuardFree()
	if LEAK then
		LEAK.killed, LEAK.lost = LEAK.killed + killed, LEAK.lost + lost
	end
	self.guardTarget, self.guardWhy = nil, nil
end

function TacticTM:GuardWaits(key) --the units of the post key are the group, and it is on no leak
	return key == GUARD_KEY and not self.guardTarget
end

-- where it waits

--the cell of our section with the least defence of the ground (AlliesAM:CellDefence); of two the farthest from the middle
--of the section: its centre, its index and its defence
function TacticTM:uncoveredCell()
	local XS, ZS, count = self:Line()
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

function TacticTM:guardWait() --WAIT_PART of the way from the middle of our base to that cell; without a base, at the cell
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
function TacticTM:guardLine(frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local metal, count = self.ai.militarytm:GuardForce()
	local making, units = self.ai.labstm:RaidersMade()
	local want, income = self:guardWants()
	local text = "event=minute income=%.1f want=%.0f metal=%d units=%d making=%d makingunits=%d"
		.. " x=%d z=%d cell=%d defence=%d leak=%d"
	local line = string.format(
		text,
		income,
		want,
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

--"[SGO bb] <frame> <team> leak event=hunt key=-3 blob=12 why=mine units=3 metal=162 secs=7.4 frames=0": the group goes to
--the leak, or goes on for another why; the seconds till the first of its units meets it (never: none does), and how long
--after the start of the leak
function TacticTM:huntLine(LEAK, guards, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local secs = self.ai.militarytm:GuardMeets(LEAK)
	local text = "event=hunt key=%d blob=%d why=%s units=%d metal=%d secs=%s frames=%d"
	local time = secs and string.format("%.1f", secs) or "never"
	local metal = self.ai.militarytm:GuardForce()
	local line = string.format(text, LEAK.key, LEAK.blobId, self.guardWhy, guards, metal, time, frame - LEAK.frame)
	DebugGM.BB(frame, self.teamId, "leak", line)
end
