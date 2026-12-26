--the interceptors of MilitaryTM (order 54): a post of the lines (military_escort.lua) for every leak, an enemy group in
--our land (tactic_leak.lua: which, with how much force, till when), in place of the defense of the squad that forms.
--Who goes (interceptUnits), the units added one at a time until they are enough (TacticTM:leakEnough): the units of the
--army on the line, on their way to it, or that wait there while it gathers or pushes (order 88), each only to the blob
--that lacks interceptors closest to it (order 84, closestLeak), the first to arrive first (order 84: the distance over
--the speed: the slow ones go last, none is left out). Never the units of the push, from the
--gather to its end (all the army, order 95: also who is not at its place yet, or the gather falls with its units
--sparse), nor the ones in line of an army that stands back (order 95: they are what holds the enemy); but with the blob
--in our base (BuildersTM:InBase) and the others under the metal they come the same way (from the push a line push
--recall with how many came back and how many stay); the push, or the gather, goes on with the others, and ends with
--none left (TacticTM:pushRecalled). Under the metal all that may go, in the base or out of it, as many as they are
--(order 66). Order 107 (pandaro): each on its own, by MOVE (order 84: never FIGHT), to where it meets
--the group (huntPlaces). The group lost, they stand at the post of the leak (TacticTM:leakPost), in a row, and fight what
--comes as every line.
--A scout of the ground that is armed (order 71: not a plane, a radar plane, one on the trip of a push) goes to a blob that
--lacks interceptors, whatever shoots there, but to see it (pandaro, 24 December: a scout does one job, it scouts): one a
--blob (interceptScout), that stays where it sees it from (scoutLeak) and scouts again when the leak is over. It is no
--interceptor: in no account of who answers, not in the metal nor in the number, in no line, and it attacks nobody.
--The black box: a line leak event=go for every unit that goes (interceptGo; from=scout: the one that sees), event=meet
--for every MOVE of a hunter (huntPlaces), a line
--leakdead when an interceptor dies (InterceptorDead, order 70)

local FIRST_KEY = -3 --the post of the first leak: the army 0, a building -1, who goes to the army -2
local FRONT_KEY, JOIN_KEY = 0, -2

local NONE = {} ---@type table[]
local HUGE = math.huge
local WHYS = { "push", "back", "elsewhere", "unreach", "other" } --of INTERCEPTORS.WHY, in the order of the line event=none

local function soonerFirst(a, b) --the units by interceptTime, the first to arrive first (order 84)
	return a.interceptTime < b.interceptTime
end

function MilitaryTM:initInterceptors()
	--the units on a leak and their metal (interceptKinds), and the metal and the number of the interceptors of the other
	--teams of the alliance on its blob (order 84, SignalsAM:Interceptors)
	self.INTERCEPTORS = { MEMBERS = {}, force = 0, others = 0, otherCount = 0, WHY = {} } ---@type table
	self.INTERCEPT_FREE = {} ---@type table[] who may go: free, and no blob that lacks interceptors is closer to it
	self.INTERCEPT_PUSH = {} ---@type table[] who goes only for a blob in our base: of the push, in line with the army back
end

--the interceptors of the blob are not enough, or it is ASKED (the account is of the turn before: an interceptor of it
--may be dead since; interceptAdd counts them now), and mtype reaches it from x, z (for EnemyAM:ClosestBlob)
local function lacksInterceptors(militarytm, BLOB, x, z, mtype, ASKED)
	local ai = militarytm.ai
	return (BLOB == ASKED or ai.tactictm.LEAK_LACK[BLOB.id]) and ai.mapgm:Reachable(mtype, x, z, BLOB.POS.x, BLOB.POS.z)
end

--the same for a scout: only a blob that no other one of the team sees
local function lacksScouts(militarytm, BLOB, x, z, mtype, ASKED)
	return not militarytm:scoutOn(BLOB.id) and lacksInterceptors(militarytm, BLOB, x, z, mtype, ASKED)
end

--order 84 (pandaro: every unit to the leak closest to it): of the blobs of LEAK_LACK and ASKED, that mtype reaches,
--ASKED is the closest to x, z; for a scout, of the ones without a scout
function MilitaryTM:closestLeak(mtype, x, z, ASKED, isScout)
	local Lacks = isScout and lacksScouts or lacksInterceptors
	return self.ai.enemyam:ClosestBlob("G", x, z, nil, nil, Lacks, self, mtype, ASKED) == ASKED
end

--the front goes with the push: it goes, or gathers
local function held(tactictm)
	return tactictm.PUSH ~= nil or tactictm.gatherX ~= nil
end

--who may go to BLOB, the ones that reach it, the first to arrive first (interceptTime): in INTERCEPT_FREE the units of
--the lines whose closest blob that lacks interceptors it is (closestLeak), in INTERCEPT_PUSH all the
--front while a push gathers or goes and its units in line with the army back (order 95); the ones on the leak of the
--post key in INTERCEPTORS. How many may not go, by why, in INTERCEPTORS.WHY, for the black box (interceptWhyNone)
function MilitaryTM:interceptKinds(key, BLOB)
	local tactictm, mapgm = self.ai.tactictm, self.ai.mapgm
	local FREE, PUSH, INTERCEPTORS = self.INTERCEPT_FREE, self.INTERCEPT_PUSH, self.INTERCEPTORS
	local x, z = BLOB.POS.x, BLOB.POS.z
	local frees, pushes, interceptors, force = 0, 0, 0, 0
	local backs, elsewhere, unreach, other = 0, 0, 0, 0
	local pushing, back = held(tactictm), tactictm.army == "back"
	for _, SQUAD in ipairs(self.SQUADS) do
		for _, behaviour in ipairs(SQUAD.mtype ~= "air" and SQUAD.MEMBERS or NONE) do
			local post = behaviour.post
			local unitX, unitZ = behaviour:Position()
			if post == key then
				interceptors, force = interceptors + 1, force + behaviour.UNIT.metalCost
				INTERCEPTORS.MEMBERS[interceptors] = behaviour
			elseif not unitX or behaviour.wounded or post ~= FRONT_KEY and post ~= JOIN_KEY then
				other = other + 1 --no post, of a building or on another leak too
			elseif not mapgm:Reachable(SQUAD.mtype, unitX, unitZ, x, z) then
				unreach = unreach + 1
			else
				behaviour.interceptTime = self:interceptTime(behaviour, Toolbox.DistanceSquared(unitX, unitZ, x, z))
				if post == FRONT_KEY and (pushing or back and behaviour.inLine) then
					pushes, backs = pushes + 1, backs + (pushing and 0 or 1)
					PUSH[pushes] = behaviour
				elseif self:closestLeak(SQUAD.mtype, unitX, unitZ, BLOB) then
					frees = frees + 1
					FREE[frees] = behaviour
				else
					elsewhere = elsewhere + 1
				end
			end
		end
	end
	Toolbox.ClearTail(FREE, frees)
	Toolbox.ClearTail(PUSH, pushes)
	Toolbox.ClearTail(INTERCEPTORS.MEMBERS, interceptors)
	INTERCEPTORS.force = force
	local WHY = INTERCEPTORS.WHY
	WHY.push, WHY.back = pushes - backs, backs
	WHY.elsewhere, WHY.unreach, WHY.other = elsewhere, unreach, other
	table.sort(FREE, soonerFirst)
	table.sort(PUSH, soonerFirst)
end

function MilitaryTM:interceptTime(behaviour, distance) --seconds to arrive, from the distance squared: over its speed
	local unitSpeed = behaviour.UNIT.speed or 0
	return unitSpeed > 0 and math.sqrt(distance) / unitSpeed or HUGE
end

--why nobody went to the blob interceptUnits was just asked for (the black box): the why with most units, noarmy without
--any, and all of them as " push=0 back=3 elsewhere=0 unreach=0 other=2": of the front with a push or its gather, in
--line with the army back, sent to another blob closer to them, that do not reach it, and the rest (no post, wounded, at
--a building, on another leak)
function MilitaryTM:interceptWhyNone()
	local WHY, why, most, text = self.INTERCEPTORS.WHY, "noarmy", 0, ""
	for _, name in ipairs(WHYS) do
		text = string.format("%s %s=%d", text, name, WHY[name])
		if WHY[name] > most then
			why, most = name, WHY[name]
		end
	end
	return why, text
end

--the interceptors are enough with the unit added (nil: none), ours and the ones of the other teams of the alliance on
--the blob (INTERCEPTORS.others)
function MilitaryTM:interceptAdd(BLOB, behaviour)
	local INTERCEPTORS = self.INTERCEPTORS
	if behaviour then
		INTERCEPTORS.MEMBERS[#INTERCEPTORS.MEMBERS + 1] = behaviour
		INTERCEPTORS.force = INTERCEPTORS.force + behaviour.UNIT.metalCost
	end
	local count, metal = #INTERCEPTORS.MEMBERS + INTERCEPTORS.otherCount, INTERCEPTORS.force + INTERCEPTORS.others
	return self.ai.tactictm:leakEnough(BLOB, metal, count)
end

--the units on the leak (see the top), from the units of the lines: they take its post; how many it has. Order 84: the
--ones of the other teams of the alliance on the blob count, and ours go in its account (SignalsAM:SetInterceptors). If
--the ones there before this turn are not enough, a scout goes to see it too (interceptScout), in none of these counts
function MilitaryTM:interceptUnits(LEAK, BLOB, frame)
	local tactictm, signalsam = self.ai.tactictm, self.ai.signalsam
	self:interceptKinds(LEAK.key, BLOB)
	local INTERCEPTORS, FREE, PUSH = self.INTERCEPTORS, self.INTERCEPT_FREE, self.INTERCEPT_PUSH
	local MEMBERS, old = INTERCEPTORS.MEMBERS, #INTERCEPTORS.MEMBERS
	INTERCEPTORS.others, INTERCEPTORS.otherCount = signalsam:Interceptors(BLOB.id, self.teamId)
	local enough = self:interceptAdd(BLOB, nil)
	local lacks, frees, pushes = not enough, 0, 0
	while not enough and frees < #FREE do
		frees = frees + 1
		enough = self:interceptAdd(BLOB, FREE[frees])
	end
	local inBase = self.ai.builderstm:InBase(BLOB.POS.x, BLOB.POS.z)
	while not enough and inBase and pushes < #PUSH do
		pushes = pushes + 1
		enough = self:interceptAdd(BLOB, PUSH[pushes])
	end
	signalsam:SetInterceptors(self.teamId, BLOB.id, INTERCEPTORS.force, #MEMBERS)
	for n = old + 1, #MEMBERS do --in line it stays (order 54ter)
		local behaviour = MEMBERS[n]
		behaviour.post, behaviour.lineX = LEAK.key, nil
	end
	local why = held(tactictm) and "push" or "back"
	if pushes > 0 and why == "push" then
		self:interceptRecall(pushes, frame)
	end
	tactictm:LeakGrew(LEAK, BLOB, #MEMBERS - old, frame)
	for n = old + 1, #MEMBERS do --after the line event=start
		self:interceptGo(LEAK, MEMBERS[n], n - old <= frees and "free" or why, frame)
	end
	if lacks then
		self:interceptScout(LEAK, BLOB, frame)
	end
	return #MEMBERS
end

--the black box only: a unit that goes to the leak now: "[SGO bb] <frame> <team> leak event=go key=-3 blob=12 unit=4021
--def=armpw from=free secs=7.4": free, called back from the push or the army back (push, back) for a blob in our base, or
--scout, one that goes to see it and does not count; the seconds to where the blob is, in a straight line (interceptTime)
function MilitaryTM:interceptGo(LEAK, behaviour, from, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local text = "event=go key=%d blob=%d unit=%d def=%s from=%s secs=%.1f"
	local name, secs = behaviour.UNIT.name or "?", behaviour.interceptTime
	local line = string.format(text, LEAK.key, LEAK.blobId, behaviour.id, name, from, secs)
	DebugGM.BB(frame, self.teamId, "leak", line)
end

--back units of the push came back for a leak in the base (order 54ter): how many stay (the units of its line still at
--its post), to pushRecalled
function MilitaryTM:interceptRecall(back, frame)
	local tactictm = self.ai.tactictm
	local LINE = self.LINES[FRONT_KEY]
	local count, metal, left = LINE and LINE.count or 0, LINE and LINE.force or 0, 0
	for n = 1, count do
		local behaviour = LINE.MEMBERS[n]
		left = left + (behaviour.post == FRONT_KEY and 1 or 0)
	end
	tactictm:pushRecalled(back, left, count, metal, frame)
end

--how many units are on the leak of the post key now, not the scout that sees it; to ask before interceptOver, that takes
--their post
function MilitaryTM:interceptLeft(key)
	local left = 0
	for _, SQUAD in ipairs(self.SQUADS) do
		for _, behaviour in ipairs(SQUAD.MEMBERS) do
			left = left + (behaviour.post == key and 1 or 0)
		end
	end
	return left
end

function MilitaryTM:ArmyOnLeak() --a unit of the army, not a scout, is on a leak
	for _, SQUAD in ipairs(self.SQUADS) do
		for _, behaviour in ipairs(SQUAD.MEMBERS) do
			if behaviour.post and behaviour.post < JOIN_KEY then
				return true
			end
		end
	end
	return false
end

--the interceptors of the leak that ends: its scout scouts again (order 71); what its line killed and lost, no more of
--the line, for TacticTM (leakEnd); 0, 0 without a line
function MilitaryTM:interceptOver(LEAK)
	for _, scout in ipairs(self.SCOUTS) do
		if scout.leak == LEAK then
			scout.leak = false
		end
	end
	local LINE = self.LINES[LEAK.key]
	if not LINE then
		return 0, 0
	end
	local killed, lost = LINE.killedAll, LINE.lostAll
	LINE.killedAll, LINE.lostAll = 0, 0
	return killed, lost
end

--order 70 (black box only): a unit on a leak dies: "[SGO bb] <frame> <team> leakdead key=-3 def=armpw cost=54
--by=corak x=1200 z=900 metal=800 here=450": its unit and metal, who hit it last (- if not known), where, the metal
--of the line of the leak (its units at the post) and of those within 1.5 times its range of the place of the death (0
--and 0 if it has no line yet); it counts in its leak (TacticTM:LeakLost)
function MilitaryTM:InterceptorDead(behaviour)
	local key = behaviour.post
	if not key or key > FIRST_KEY then
		return
	end
	self.ai.tactictm:LeakLost(key)
	local x, z = behaviour:Position()
	if not x then
		return
	end
	local LINE = self.LINES[key]
	local reach = LINE and 1.5 * (LINE.range > 0 and LINE.range or LINE.reach) or 0
	local here = 0
	for n = 1, LINE and LINE.count or 0 do
		local OTHER = LINE.MEMBERS[n]
		local otherX, otherZ = OTHER:Position()
		if OTHER ~= behaviour and otherX and Toolbox.DistanceSquared(x, z, otherX, otherZ) <= reach * reach then
			here = here + OTHER.UNIT.metalCost
		end
	end
	local text = "key=%d def=%s cost=%d by=%s x=%d z=%d metal=%d here=%d"
	local UNIT = behaviour.UNIT
	local name, by, metal = UNIT.name or "?", behaviour.hitBy or "-", LINE and LINE.force or 0
	local line = string.format(text, key, name, UNIT.metalCost, by, x, z, metal, here)
	DebugGM.BB(self.game:Frame(), self.teamId, "leakdead", line)
end

--a scout of the ground that may go to a leak (order 71, pandaro): armed, not a plane, a radar plane, one on the trip of
--a push, nor one already on a leak
function MilitaryTM:interceptScoutFree(scout)
	local free = scout.armed and not scout.leak and not scout.radarPlane and not scout.pushTrip
	return free and scout.UNIT.mtype ~= "air"
end

function MilitaryTM:scoutOn(blobId) --a scout of the team is on the leak of the blob
	for _, scout in ipairs(self.SCOUTS) do
		if scout.leak and scout.leak.blobId == blobId then
			return true
		end
	end
	return false
end

--a scout goes to see the blob of the leak (see the top), if none is on it: of the free ones whose closest blob without a
--scout, of the ones that lack interceptors, it is (closestLeak), the first to arrive. It leaves its attack and its trip
function MilitaryTM:interceptScout(LEAK, BLOB, frame)
	if self:scoutOn(BLOB.id) then
		return
	end
	local best, least = nil, HUGE ---@type table?, number
	for _, scout in ipairs(self.SCOUTS) do
		local x, z = scout:Position()
		if x and self:interceptScoutFree(scout) and self:closestLeak(scout.UNIT.mtype, x, z, BLOB, true) then
			scout.interceptTime = self:interceptTime(scout, Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z))
			if scout.interceptTime < least then
				best, least = scout, scout.interceptTime
			end
		end
	end
	if not best then
		return
	end
	if best.aggress then
		self:endAggress(best, "leak", frame)
	end
	self:endScoutTrip(best, "leak", frame)
	self:release(best)
	best.leak, best.lineX = LEAK, nil
	self:interceptGo(LEAK, best, "scout", frame)
end

--order 107 (pandaro: go, and that is all): each unit of the line hunts BLOB on its own, at every turn: to where it meets it
--from where it is, at its speed (EnemyAM:MeetPoint), whoever else is there, out of the fire of the enemy towers
--(clearOfTowers) and not beyond our line (linePlace). The black box, for every MOVE: "[SGO bb] <frame> <team> leak
--event=meet key=-3 blob=12 unit=4021 bx=384 bz=384 meetx=500 meetz=384 secs=2.3 x=500 z=384": where the blob is, where
--they meet and in how many seconds (never: it is not met), and where the MOVE goes
function MilitaryTM:huntPlaces(LINE, BLOB, frame)
	for n = 1, LINE.count do
		local behaviour = LINE.MEMBERS[n]
		local unitX, unitZ = behaviour:Position()
		if unitX then
			local meetX, meetZ, secs = self.ai.enemyam:MeetPoint(BLOB, unitX, unitZ, behaviour.UNIT.speed or 0)
			local x, z = self:clearOfTowers(meetX, meetZ)
			if self:linePlace(behaviour, x, z, frame) and DebugGM.BLACKBOX then
				local text = "event=meet key=%d blob=%d unit=%d bx=%d bz=%d meetx=%d meetz=%d secs=%s x=%d z=%d"
				local time = secs and string.format("%.1f", secs) or "never"
				local X, Z = BLOB.POS.x, BLOB.POS.z
				local toX, toZ = behaviour.lineX, behaviour.lineZ
				local line = string.format(text, LINE.anchor, BLOB.id, behaviour.id, X, Z, meetX, meetZ, time, toX, toZ)
				DebugGM.BB(frame, self.teamId, "leak", line)
			end
		end
	end
end

--the scout at x, z on a leak, at every turn: a MOVE (linePlace: again only once the place moved more than LINE_MOVE) to
--where it sees the blob from, or where the blob was last if it is lost, and no closer: on its side of it, at its sight
--less LINE_MOVE, that the blob may move before the next MOVE; so it goes back in front of one that comes. It stops where
--no enemy tower may fire at it (outOfTowers)
function MilitaryTM:scoutLeak(scout, x, z, frame)
	local blobX, blobZ = scout.leak.blobX, scout.leak.blobZ
	local far = math.max(0, (scout.UNIT.sightDistance or 0) - MilitaryTM.LINE_MOVE)
	local distance = Toolbox.Distance(x, z, blobX, blobZ)
	local t = distance > 0 and far / distance or 0
	local toX, toZ = self:outOfTowers(x, z, blobX + (x - blobX) * t, blobZ + (z - blobZ) * t)
	self:linePlace(scout, toX, toZ, frame)
end

--the last point of the straight way from x, z to toX, toZ before an enemy tower may fire at it (EnemyAM:TowerMayCover),
--looked at every half cell. Who starts where one may leaves it, on its way or, if that never does, to clearOfTowers
function MilitaryTM:outOfTowers(x, z, toX, toZ)
	local enemyam = self.ai.enemyam
	local steps = math.max(1, math.ceil(Toolbox.Distance(x, z, toX, toZ) / self.ai.gridgm.gridSizeHalf))
	local out, lastX, lastZ = false, nil, nil ---@type boolean, number?, number?
	for s = 0, steps do
		local px, pz = x + (toX - x) * s / steps, z + (toZ - z) * s / steps
		if not enemyam:TowerMayCover(px, pz) then
			out, lastX, lastZ = true, px, pz
		elseif out then
			break
		end
	end
	if lastX and lastZ then
		return lastX, lastZ
	end
	return self:clearOfTowers(x, z)
end
