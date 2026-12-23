--the hunters of MilitaryTM (order 54): a post of the lines (military_escort.lua) for every enemy group that TacticTM hunts
--(tactic_hunt.lua: which, with how much force, till when), in place of the defense of the squad that forms.
--Who goes (huntUnits), the units added one at a time until they are enough (TacticTM:huntEnough): the units of the army
--on the line, on their way to it, or that wait there while it gathers or pushes (order 88), and the scouts of the ground
--that are armed (order 71: not a plane, a radar plane, one with a squad or on the trip of a push), each only to the blob
--that lacks hunters closest to it (order 84, huntClosest), the first to arrive first (order 84: the distance over the
--speed: the slow ones go last, none is left out). A scout counts its metal as every hunter (order 72) and leaves its
--trip, to scout again when the hunt is over (huntScout; a line hunt event=scout). Never the units of the push, from the
--gather to its end (all the army, order 95: also who is not at its place yet, or the gather falls with its units
--sparse), nor the ones in line of an army that stands back (order 95: they are what holds the enemy); but with the blob
--in our base (BuildersTM:InBase) and the others under the metal they come the same way (from the push a line push
--recall with how many came back and how many stay); the push, or the gather, goes on with the others, and ends with none
--left (TacticTM:pushRecalled). Under the metal all that may go, in the base or out of it, as many as they are (order 66).
--Where they stand (huntPost): the wait point is the point the blob goes to, never past our line (order 84, huntAim). The
--control point, half way between the last place known of the blob and our thing closest to it that has no weapon
--(huntControlPoint: builders, extractors, labs, the economy, nanos, radars), where its units go by MOVE (order 84: never
--FIGHT) and stay (an embankment; a row of HUNT_SPACING between two units, across the way to the enemy). Order 84: the post
--is the control point + r x (the wait point - the control point), r the stake reached (TacticTM:huntRatio). With the blob
--lost (order 84, pandaro: in a cone of shadow the hunters stand on the point of their base closest to the last sight) its
--post is the finished building of the team closest to where it was last (huntBuilding). Its line fights what comes as
--every line. The black box: a line hunt event=go for every unit that goes (huntGo), a line huntdead when a unit of a hunt
--dies (HuntDead, order 70)

local FIRST_KEY = -3 --the post of the first hunt: the army 0, a building -1, who goes to the army -2
local FRONT_KEY, JOIN_KEY = 0, -2

local NONE = {} ---@type table[]
local HUGE = math.huge
local WHYS = { "push", "back", "elsewhere", "unreach", "other" } --of HUNTERS.WHY, in the order of the line event=none

local function soonerFirst(a, b) --the units by huntTime, the first to arrive first (order 84)
	return a.huntTime < b.huntTime
end

function MilitaryTM:initHunters()
	--the units of a hunt and their metal (huntKinds), and the metal and the number of the hunters of the other teams of
	--the alliance on its blob (order 84, SignalsAM:Hunters)
	self.HUNTERS = { MEMBERS = {}, force = 0, others = 0, otherCount = 0, WHY = {} } ---@type table
	self.HUNT_FREE = {} ---@type table[] who may go: free, and no blob that lacks hunters is closer to it
	self.HUNT_PUSH = {} ---@type table[] who goes only for a blob in our base: of the push, in line with the army back
end

--the hunters of the blob are not enough, or it is ASKED (the account is of the turn before: a hunter of it may be dead
--since; huntAdd counts them now), and mtype reaches it from x, z (for EnemyAM:ClosestBlob)
local function lacksHunters(militarytm, BLOB, x, z, mtype, ASKED)
	local ai = militarytm.ai
	return (BLOB == ASKED or ai.tactictm.HUNT_LACK[BLOB.id]) and ai.mapgm:Reachable(mtype, x, z, BLOB.POS.x, BLOB.POS.z)
end

--order 84 (pandaro: every unit to the leak closest to it): of the blobs of HUNT_LACK and ASKED, that mtype reaches, ASKED
--is the closest to x, z
function MilitaryTM:huntClosest(mtype, x, z, ASKED)
	return self.ai.enemyam:ClosestBlob("G", x, z, nil, nil, lacksHunters, self, mtype, ASKED) == ASKED
end

--order 84 (pandaro: where the enemy goes, from its place, its way and its speed only, not ours, else we never catch
--it): the point the blob goes to, its x, z. Its velocity is the one of EnemyAM, from two centres one after the other
--(a dot of the radar or a unit seen, the same; 0 for a new blob). The reviewer: the finished building of the alliance
--in front of it closest to the straight line of its way; the blob itself with the velocity 0, or nothing in front.
--Never past our line: then the last point behind it on the way from the blob to that point, a cell at a time
function MilitaryTM:huntAim(BLOB)
	local x, z = BLOB.POS.x, BLOB.POS.z
	local VELOCITY = BLOB.VELOCITY
	local wayX, wayZ = VELOCITY and VELOCITY.x or 0, VELOCITY and VELOCITY.z or 0
	local speed = math.sqrt(wayX * wayX + wayZ * wayZ)
	if speed <= 0 then
		return x, z
	end
	wayX, wayZ = wayX / speed, wayZ / speed
	local alliesam = self.ai.alliesam
	local aimX, aimZ, least = x, z, HUGE
	for _, team in ipairs(alliesam.TEAMS) do
		for _, CARD in ipairs(alliesam:List(team, "BUILDING")) do
			local dx, dz = (CARD.x or x) - x, (CARD.z or z) - z
			local aside = math.abs(dx * wayZ - dz * wayX)
			if CARD.finished and CARD.x and dx * wayX + dz * wayZ > 0 and aside < least then
				aimX, aimZ, least = CARD.x, CARD.z, aside
			end
		end
	end
	local tactictm = self.ai.tactictm
	if tactictm:BehindLine(aimX, aimZ) then
		return aimX, aimZ
	end
	local length = math.sqrt(Toolbox.DistanceSquared(x, z, aimX, aimZ))
	local steps = math.floor(length / self.ai.gridgm.gridSize)
	local lastX, lastZ = x, z
	for k = 1, steps do
		local stepX, stepZ = x + (aimX - x) * k / steps, z + (aimZ - z) * k / steps
		if not tactictm:BehindLine(stepX, stepZ) then
			break
		end
		lastX, lastZ = stepX, stepZ
	end
	return lastX, lastZ
end

--the front goes with the push: it goes, or gathers
local function held(tactictm)
	return tactictm.PUSH ~= nil or tactictm.gatherX ~= nil
end

--who may go to BLOB, the ones that reach it, the first to arrive first (huntTime): in HUNT_FREE the units of the lines and
--the scouts whose closest blob that lacks hunters it is (huntClosest), in HUNT_PUSH all the front while a push gathers or
--goes and its units in line with the army back (order 95); the ones of the hunt key in HUNTERS. How many may not go, by
--why, in HUNTERS.WHY, for the black box (huntWhyNone)
function MilitaryTM:huntKinds(key, BLOB)
	local tactictm, mapgm = self.ai.tactictm, self.ai.mapgm
	local FREE, PUSH, HUNTERS = self.HUNT_FREE, self.HUNT_PUSH, self.HUNTERS
	local x, z = BLOB.POS.x, BLOB.POS.z
	local frees, pushes, hunters, force = 0, 0, 0, 0
	local backs, elsewhere, unreach, other = 0, 0, 0, 0
	local pushing, back = held(tactictm), tactictm.army == "back"
	for _, SQUAD in ipairs(self.SQUADS) do
		for _, behaviour in ipairs(SQUAD.mtype ~= "air" and SQUAD.MEMBERS or NONE) do
			local post = behaviour.post
			local unitX, unitZ = behaviour:Position()
			if post == key then
				hunters, force = hunters + 1, force + behaviour.UNIT.metalCost
				HUNTERS.MEMBERS[hunters] = behaviour
			elseif not unitX or behaviour.wounded or post ~= FRONT_KEY and post ~= JOIN_KEY then
				other = other + 1 --no post, of a building or of another hunt too
			elseif not mapgm:Reachable(SQUAD.mtype, unitX, unitZ, x, z) then
				unreach = unreach + 1
			else
				behaviour.huntDistance = Toolbox.DistanceSquared(unitX, unitZ, x, z)
				behaviour.huntTime = self:huntTime(behaviour)
				if post == FRONT_KEY and (pushing or back and behaviour.inLine) then
					pushes, backs = pushes + 1, backs + (pushing and 0 or 1)
					PUSH[pushes] = behaviour
				elseif self:huntClosest(SQUAD.mtype, unitX, unitZ, BLOB) then
					frees = frees + 1
					FREE[frees] = behaviour
				else
					elsewhere = elsewhere + 1
				end
			end
		end
	end
	for _, scout in ipairs(self.SCOUTS) do --the scouts of the ground (order 71): in the hunt, or free for it
		local unitX, unitZ = scout:Position()
		if unitX and scout.hunt and scout.post == key then
			hunters, force = hunters + 1, force + scout.UNIT.metalCost
			HUNTERS.MEMBERS[hunters] = scout
		elseif not unitX or not self:huntScoutFree(scout) then
			other = other + (scout.hunt and 1 or 0) --the ones that never hunt are not counted
		elseif not mapgm:Reachable(scout.UNIT.mtype, unitX, unitZ, x, z) then
			unreach = unreach + 1
		elseif self:huntClosest(scout.UNIT.mtype, unitX, unitZ, BLOB) then
			scout.huntDistance = Toolbox.DistanceSquared(unitX, unitZ, x, z)
			scout.huntTime = self:huntTime(scout)
			frees = frees + 1
			FREE[frees] = scout
		else
			elsewhere = elsewhere + 1
		end
	end
	Toolbox.ClearTail(FREE, frees)
	Toolbox.ClearTail(PUSH, pushes)
	Toolbox.ClearTail(HUNTERS.MEMBERS, hunters)
	HUNTERS.force = force
	local WHY = HUNTERS.WHY
	WHY.push, WHY.back = pushes - backs, backs
	WHY.elsewhere, WHY.unreach, WHY.other = elsewhere, unreach, other
	table.sort(FREE, soonerFirst)
	table.sort(PUSH, soonerFirst)
end

function MilitaryTM:huntTime(behaviour) --seconds to arrive, from huntDistance: the distance over its speed
	local unitSpeed = behaviour.UNIT.speed or 0
	return unitSpeed > 0 and math.sqrt(behaviour.huntDistance) / unitSpeed or HUGE
end

--why nobody went to the blob huntUnits was just asked for (the black box): the why with most units, noarmy without any,
--and all of them as " push=0 back=3 elsewhere=0 unreach=0 other=2": of the front with a push or its gather, in line with
--the army back, sent to another blob closer to them, that do not reach it, and the rest (no post, wounded, at a
--building, in another hunt)
function MilitaryTM:huntWhyNone()
	local WHY, why, most, text = self.HUNTERS.WHY, "noarmy", 0, ""
	for _, name in ipairs(WHYS) do
		text = string.format("%s %s=%d", text, name, WHY[name])
		if WHY[name] > most then
			why, most = name, WHY[name]
		end
	end
	return why, text
end

--the hunters are enough with the unit added (nil: none), ours and the ones of the other teams of the alliance on the
--blob (HUNTERS.others)
function MilitaryTM:huntAdd(BLOB, behaviour)
	local HUNTERS = self.HUNTERS
	if behaviour then
		HUNTERS.MEMBERS[#HUNTERS.MEMBERS + 1] = behaviour
		HUNTERS.force = HUNTERS.force + behaviour.UNIT.metalCost
	end
	local count, metal = #HUNTERS.MEMBERS + HUNTERS.otherCount, HUNTERS.force + HUNTERS.others
	return self.ai.tactictm:huntEnough(BLOB, metal, count)
end

--the units of the hunt (see the top), from the units of the lines: they take its post; how many it has. Order 84: the ones
--of the other teams of the alliance on the blob count, and ours go in its account (SignalsAM:SetHunters)
function MilitaryTM:huntUnits(HUNT, BLOB, frame)
	local tactictm, signalsam = self.ai.tactictm, self.ai.signalsam
	self:huntKinds(HUNT.key, BLOB)
	local HUNTERS, FREE, PUSH = self.HUNTERS, self.HUNT_FREE, self.HUNT_PUSH
	local MEMBERS, old = HUNTERS.MEMBERS, #HUNTERS.MEMBERS
	HUNTERS.others, HUNTERS.otherCount = signalsam:Hunters(BLOB.id, self.teamId)
	local enough = self:huntAdd(BLOB, nil)
	local frees, pushes = 0, 0
	while not enough and frees < #FREE do
		frees = frees + 1
		enough = self:huntAdd(BLOB, FREE[frees])
	end
	local inBase = self.ai.builderstm:InBase(BLOB.POS.x, BLOB.POS.z)
	while not enough and inBase and pushes < #PUSH do
		pushes = pushes + 1
		enough = self:huntAdd(BLOB, PUSH[pushes])
	end
	signalsam:SetHunters(self.teamId, BLOB.id, HUNTERS.force, #MEMBERS)
	for n = old + 1, #MEMBERS do --in line it stays (order 54ter)
		local behaviour = MEMBERS[n]
		behaviour.post, behaviour.lineX = HUNT.key, nil
		if behaviour.isScout then
			self:huntScout(behaviour, HUNT, frame)
		end
	end
	local why = held(tactictm) and "push" or "back"
	if pushes > 0 and why == "push" then
		self:huntRecall(pushes, frame)
	end
	tactictm:HuntGrew(HUNT, BLOB, #MEMBERS - old, frame)
	self:huntGo(HUNT, old, frees, why, frame) --after the line event=start
	return #MEMBERS
end

--the black box only: the units that go to the hunt now, the ones of HUNTERS after the old ones: "[SGO bb] <frame> <team>
--hunt event=go key=-3 blob=12 unit=4021 def=armpw from=free secs=7.4": free (the first frees), called back from the push or
--the army back (why) for a blob in our base, or a scout, in the order they were added; the seconds to where the blob is,
--in a straight line (huntTime)
function MilitaryTM:huntGo(HUNT, old, frees, why, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local MEMBERS = self.HUNTERS.MEMBERS
	for n = old + 1, #MEMBERS do
		local behaviour = MEMBERS[n]
		local from = behaviour.isScout and "scout" or n - old <= frees and "free" or why
		local text = "event=go key=%d blob=%d unit=%d def=%s from=%s secs=%.1f"
		local name, secs = behaviour.UNIT.name or "?", self:huntTime(behaviour)
		local line = string.format(text, HUNT.key, HUNT.blobId, behaviour.id, name, from, secs)
		DebugGM.BB(frame, self.teamId, "hunt", line)
	end
end

--our thing closest to x, z that has no weapon (order 71, pandaro): a finished building (extractors, labs, the economy,
--nanos, radars) or a builder that is not the commander; its x, z, nil if none
function MilitaryTM:huntUnarmed(x, z)
	local bestX, bestZ, closest = nil, nil, HUGE ---@type number?, number?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "BUILDING")) do
		if CARD.finished and CARD.x and (CARD.UNIT.maxRange or 0) <= 0 then
			local distance = Toolbox.DistanceSquared(CARD.x, CARD.z, x, z)
			if distance < closest then
				bestX, bestZ, closest = CARD.x, CARD.z, distance
			end
		end
	end
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		local builderX, builderZ = builder:Position()
		if builderX and not builder.isCommander and (builder.UNIT.maxRange or 0) <= 0 then
			local distance = Toolbox.DistanceSquared(builderX, builderZ, x, z)
			if distance < closest then
				bestX, bestZ, closest = builderX, builderZ, distance
			end
		end
	end
	return bestX, bestZ
end

--order 84 (the reviewer: any, armed or not, the point is the base): the finished building of the team closest to x, z;
--its x, z, nil if none
function MilitaryTM:huntBuilding(x, z)
	local bestX, bestZ, closest = nil, nil, HUGE ---@type number?, number?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "BUILDING")) do
		if CARD.finished and CARD.x then
			local distance = Toolbox.DistanceSquared(CARD.x, CARD.z, x, z)
			if distance < closest then
				bestX, bestZ, closest = CARD.x, CARD.z, distance
			end
		end
	end
	return bestX, bestZ
end

--the control point of a hunt (order 71): half way between the last place known of its blob and our unarmed thing
--closest to it (huntUnarmed); with the blob lost, our building closest to that place (order 84, huntBuilding); the
--wait point without one
function MilitaryTM:huntControlPoint(HUNT, why)
	local x, z ---@type number?, number?
	if why == "lost" then
		x, z = self:huntBuilding(HUNT.blobX, HUNT.blobZ)
		return x or HUNT.x, z or HUNT.z
	end
	x, z = self:huntUnarmed(HUNT.blobX, HUNT.blobZ)
	if not x then
		return HUNT.x, HUNT.z
	end
	return (HUNT.blobX + x) / 2, (HUNT.blobZ + z) / 2
end

--where the hunt in control for why stands, with r of its stake reached (huntRatio): its control point (never beyond the
--line, as the wait point: order 90) and its post (order 84: the control point + r x (the wait point - the control
--point); lost, the control point): their x, z, that TacticTM keeps in the hunt (huntControl)
function MilitaryTM:huntPost(HUNT, why, r)
	local x, z = self.ai.tactictm:MayGo(nil, self:huntControlPoint(HUNT, why))
	return x, z, x + r * (HUNT.aimX - x), z + r * (HUNT.aimZ - z)
end

--back units of the push came back for a hunt in the base (order 54ter): how many stay (the units of its line still at
--its post), to pushRecalled
function MilitaryTM:huntRecall(back, frame)
	local tactictm = self.ai.tactictm
	local LINE = self.LINES[FRONT_KEY]
	local count, metal, left = LINE and LINE.count or 0, LINE and LINE.force or 0, 0
	for n = 1, count do
		local behaviour = LINE.MEMBERS[n]
		left = left + (behaviour.post == FRONT_KEY and 1 or 0)
	end
	tactictm:pushRecalled(back, left, count, metal, frame)
end

--the black box only: how many units of the hunt are there now; to ask before huntOver, that takes the post of its scouts
function MilitaryTM:huntLeft(HUNT)
	local LINE, left = self.LINES[HUNT.key], 0
	for _, behaviour in ipairs(LINE and LINE.MEMBERS or NONE) do
		left = left + (behaviour.post == HUNT.key and behaviour:Position() and 1 or 0)
	end
	return left
end

--the hunters of the hunt that ends: its scouts scout again (order 71); what its line killed and lost, no more of the
--line, for TacticTM (huntEnd); 0, 0 without a line
function MilitaryTM:huntOver(HUNT)
	for _, scout in ipairs(self.SCOUTS) do
		if scout.hunt == HUNT then
			scout.hunt, scout.post, scout.lineX = false, nil, nil
		end
	end
	local LINE = self.LINES[HUNT.key]
	if not LINE then
		return 0, 0
	end
	local killed, lost = LINE.killedAll, LINE.lostAll
	LINE.killedAll, LINE.lostAll = 0, 0
	return killed, lost
end

--order 70 (black box only): a unit of a hunt dies: "[SGO bb] <frame> <team> huntdead key=-3 def=armpw cost=54
--by=corak x=1200 z=900 metal=800 here=450": its unit and metal, who hit it last (- if not known), where, the metal
--of the line of the hunt (its units at the post) and of those within 1.5 times its range of the place of the death (0 and
--0 if it has no line yet); it counts in its hunt (TacticTM:HuntLost)
function MilitaryTM:HuntDead(behaviour)
	local key = behaviour.post
	if not key or key > FIRST_KEY then
		return
	end
	self.ai.tactictm:HuntLost(key)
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
	DebugGM.BB(self.game:Frame(), self.teamId, "huntdead", line)
end

--a scout of the ground that may hunt (order 71, pandaro): armed, not a plane, a radar plane, one on the trip of a push,
--nor one already in a hunt
function MilitaryTM:huntScoutFree(scout)
	return scout.armed and not scout.hunt and not scout.radarPlane and not scout.pushTrip and scout.UNIT.mtype ~= "air"
end

--a scout enters the hunt (order 71): it leaves its attack and its trip, and takes the post of the hunt as the others;
--a line hunt event=scout key=-3 unit=1234
function MilitaryTM:huntScout(scout, HUNT, frame)
	if scout.aggress then
		self:endAggress(scout, "hunt", frame)
	end
	self:endScoutTrip(scout, "hunt", frame)
	self:release(scout)
	scout.hunt = HUNT
	if DebugGM.BLACKBOX then
		DebugGM.BB(frame, self.teamId, "hunt", string.format("event=scout key=%d unit=%d", HUNT.key, scout.id))
	end
end
