--the hunters of MilitaryTM (order 54): a post of the lines (military_escort.lua) for every enemy group that TacticTM hunts
--(tactic_hunt.lua: which, with how much force, till when), in place of the defense of the squad that forms.
--Who goes (huntUnits), the units added one at a time until they are enough (TacticTM:huntEnough): first the units of the
--army never at their place yet (out of the lab: inLine), the ones that wait on the line while it gathers or pushes (order
--88), each only to the blob that lacks hunters closest to it (order 84, huntClosest); then the ones of the line
--behind it and away from their place, then the ones in the line (neither while the army stands back, order 95: they are
--what holds the enemy) and the scouts of the ground that are armed (order 71: not a plane, a radar plane, one with a
--squad or on the trip of a push), the first to arrive first (order 84: the distance over the speed), of at least
--CHASE_SPEED of the speed of the blob; a scout counts its metal as every hunter (order 72) and leaves its trip, to
--scout again when the hunt is over (huntScout; a line hunt event=scout). Never the units of the push, from the
--gather to its end (all the army, order 95: also who is not at its place yet, or the gather falls with its units
--sparse); but with the blob in our base (BuildersTM:InBase) and the others under the metal, the ones of the push
--come the same way, the closest first and fast enough (a line push recall
--with how many came back and how many stay); the push, or the gather, goes on with the others, and ends with none left
--(TacticTM:pushRecalled). Under the metal all that may go, in the base or out of it, as many as they are (order 66).
--Where they stand (huntPost): the wait point is the point the blob goes to, never past our line (order 84, huntAim). The
--control point, half way between the last place known of the blob and our thing closest to it that has no weapon
--(huntControlPoint: builders, extractors, labs, the economy, nanos, radars), where its units go by MOVE (order 84: never
--FIGHT) and stay (an embankment; a row of HUNT_SPACING between two units, across the way to the enemy). Order 84: the post
--is the control point + r x (the wait point - the control point), r the stake reached (TacticTM:huntRatio). With the blob
--lost (order 84, pandaro: in a cone of shadow the hunters stand on the point of their base closest to the last sight) its
--post is the finished building of the team closest to where it was last (huntBuilding). Its line fights what comes as
--every line. The black box: a line hunt event=go for every unit that goes (huntGo), a line huntdead when a unit of a hunt
--dies (HuntDead, order 70)

local CHASE_SPEED = 0.95 --@tune 0.8 1.1 part of the speed of the blob from which a unit in the line hunts it past the line (order 40)
local FIRST_KEY = -3 --the post of the first hunt: the army 0, a building -1, who goes to the army -2
local FRONT_KEY, JOIN_KEY = 0, -2

local NONE = {} ---@type table[]
local HUGE = math.huge
local WHYS = { "push", "back", "slow", "elsewhere", "unreach", "other" } --of HUNTERS.WHY, in the order of the line event=none

local function closerFirst(a, b) --the units by huntDistance, the closest first
	return a.huntDistance < b.huntDistance
end

local function soonerFirst(a, b) --the units by huntTime, the first to arrive first (order 84)
	return a.huntTime < b.huntTime
end

function MilitaryTM:initHunters()
	--the units of a hunt and their metal (huntKinds), and the metal and the number of the hunters of the other teams of
	--the alliance on its blob (order 84, SignalsAM:Hunters)
	self.HUNTERS = { MEMBERS = {}, force = 0, others = 0, otherCount = 0, WHY = {} } ---@type table
	self.HUNT_LAB, self.HUNT_LINE, self.HUNT_PUSH = {}, {}, {} ---@type table[], table[], table[] the units by kind
	self.HUNT_BEHIND = {} ---@type table[] the units of the line behind it and away from their place (order 84)
	self.HUNT_LISTS = { self.HUNT_LAB, self.HUNT_BEHIND, self.HUNT_LINE } ---@type table[][] the lists, in the order they go
end

--the hunters of the blob are not enough, and mtype reaches it from x, z (for EnemyAM:ClosestBlob)
local function lacksHunters(militarytm, BLOB, x, z, mtype)
	local ai = militarytm.ai
	return ai.tactictm.HUNT_LACK[BLOB.id] and ai.mapgm:Reachable(mtype, x, z, BLOB.POS.x, BLOB.POS.z)
end

--order 84 (pandaro: every unit to the leak closest to it): the id of the blob of HUNT_LACK closest to x, z that mtype
--reaches; nil if none
function MilitaryTM:huntClosest(mtype, x, z)
	local BLOB = self.ai.enemyam:ClosestBlob("G", x, z, nil, nil, lacksHunters, self, mtype)
	return BLOB and BLOB.id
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

--the units of the squads that form in the lines, by kind (see the top): in HUNT_LAB (order 84: only the ones whose
--closest blob that lacks hunters is blobId, huntClosest), HUNT_BEHIND and HUNT_LINE (passed: the blob past the line;
--fast enough with speed; behind: the ones behind the line and farther than LINE_MOVE from their place), HUNT_PUSH (fast
--enough), the ones that reach x, z: the lab and the push by their distance from it, the line by the time to arrive
--(distance over speed: the heavy ones, slow, last); the ones of the hunt key in HUNTERS. Order 95: while a push gathers
--or goes all the front is in HUNT_PUSH; with the army back its units in line are in none. How many may not go, by why, in
--HUNTERS.WHY, for the black box (huntWhyNone)
function MilitaryTM:huntKinds(key, x, z, speed, passed, blobId)
	local tactictm = self.ai.tactictm
	local LAB, LINE, PUSH, HUNTERS = self.HUNT_LAB, self.HUNT_LINE, self.HUNT_PUSH, self.HUNTERS
	local BEHIND, behinds = self.HUNT_BEHIND, 0
	local labs, lines, pushes, hunters, force = 0, 0, 0, 0, 0
	local backs, slows, elsewhere, unreach, other = 0, 0, 0, 0, 0
	local mapgm, back = self.ai.mapgm, tactictm.army == "back"
	local held = tactictm.PUSH ~= nil or tactictm.gatherX ~= nil --the front goes with the push
	local away = MilitaryTM.LINE_MOVE * MilitaryTM.LINE_MOVE
	for _, SQUAD in ipairs(self.SQUADS) do
		for _, behaviour in ipairs(SQUAD.mtype ~= "air" and SQUAD.MEMBERS or NONE) do
			local post = behaviour.post
			local unitX, unitZ = behaviour:Position()
			if post == key then
				hunters, force = hunters + 1, force + behaviour.UNIT.metalCost
				HUNTERS.MEMBERS[hunters] = behaviour
			elseif not post or not unitX or behaviour.wounded then
				other = other + 1
			elseif not mapgm:Reachable(SQUAD.mtype, unitX, unitZ, x, z) then
				unreach = unreach + 1
			else
				behaviour.huntDistance = Toolbox.DistanceSquared(unitX, unitZ, x, z)
				local front = post == FRONT_KEY
				local fast = speed <= 0 or (behaviour.UNIT.speed or 0) >= CHASE_SPEED * speed
				if held and front then
					if fast then
						pushes = pushes + 1
						PUSH[pushes] = behaviour
					else
						slows = slows + 1
					end
				elseif front and not behaviour.inLine or post == JOIN_KEY then
					if self:huntClosest(SQUAD.mtype, unitX, unitZ) == blobId then
						labs = labs + 1
						LAB[labs] = behaviour
					else
						elsewhere = elsewhere + 1
					end
				elseif front and passed and fast and not back then
					behaviour.huntTime = self:huntTime(behaviour)
					local placeX = behaviour.lineX
					if
						placeX
						and Toolbox.DistanceSquared(unitX, unitZ, placeX, behaviour.lineZ) > away
						and tactictm:BehindLine(unitX, unitZ)
					then
						behinds = behinds + 1
						BEHIND[behinds] = behaviour
					else
						lines = lines + 1
						LINE[lines] = behaviour
					end
				elseif front and back then
					backs = backs + 1
				elseif front and not fast then
					slows = slows + 1
				else --of a building or of another hunt
					other = other + 1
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
		else
			scout.huntDistance = Toolbox.DistanceSquared(unitX, unitZ, x, z)
			if speed <= 0 or (scout.UNIT.speed or 0) >= CHASE_SPEED * speed then
				scout.huntTime = self:huntTime(scout)
				lines = lines + 1
				LINE[lines] = scout
			else
				slows = slows + 1
			end
		end
	end
	Toolbox.ClearTail(LAB, labs)
	Toolbox.ClearTail(BEHIND, behinds)
	Toolbox.ClearTail(LINE, lines)
	Toolbox.ClearTail(PUSH, pushes)
	Toolbox.ClearTail(HUNTERS.MEMBERS, hunters)
	HUNTERS.force = force
	local WHY = HUNTERS.WHY
	WHY.push, WHY.back, WHY.slow = pushes, backs, slows
	WHY.elsewhere, WHY.unreach, WHY.other = elsewhere, unreach, other
	table.sort(LAB, closerFirst)
	table.sort(BEHIND, soonerFirst)
	table.sort(LINE, soonerFirst)
	table.sort(PUSH, closerFirst)
end

function MilitaryTM:huntTime(behaviour) --seconds to arrive, from huntDistance: the distance over its speed
	local unitSpeed = behaviour.UNIT.speed or 0
	return unitSpeed > 0 and math.sqrt(behaviour.huntDistance) / unitSpeed or HUGE
end

--why nobody went to the blob huntUnits was just asked for (the black box): the why with most units, noarmy without any,
--and all of them as " push=0 back=3 slow=1 elsewhere=0 unreach=0 other=2": of the front with a push or its gather, in
--line with the army back, too slow, sent to another blob closer to them, that do not reach it, and the rest (no post,
--wounded, at a building, in another hunt)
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
	return self.ai.tactictm:huntEnough(BLOB, count, metal)
end

--the units of the hunt (see the top), from the units of the lines: true if it has some. They take its post. Order 84:
--the ones of the other teams of the alliance on the blob count, and ours go in its account (SignalsAM:SetHunters)
function MilitaryTM:huntUnits(HUNT, BLOB, frame)
	local tactictm = self.ai.tactictm
	local speed = HUNT.passed and self.ai.enemyam:Speed(BLOB) or 0
	self:huntKinds(HUNT.key, HUNT.x, HUNT.z, speed, HUNT.passed, BLOB.id)
	local HUNTERS, old, signalsam = self.HUNTERS, #self.HUNTERS.MEMBERS, self.ai.signalsam
	HUNTERS.others, HUNTERS.otherCount = signalsam:Hunters(BLOB.id, self.teamId)
	local enough = self:huntAdd(BLOB, nil)
	local labs, behinds, lines, recall = 0, 0, 0, false
	for _, LIST in ipairs(self.HUNT_LISTS) do
		for n = 1, enough and 0 or #LIST do
			enough = self:huntAdd(BLOB, LIST[n])
			labs, lines = labs + (LIST == self.HUNT_LAB and 1 or 0), lines + (LIST == self.HUNT_LAB and 0 or 1)
			behinds = behinds + (LIST == self.HUNT_BEHIND and 1 or 0)
			if enough then
				break
			end
		end
	end
	local PUSH, pushes = self.HUNT_PUSH, 0
	local inBase = self.ai.builderstm:InBase(BLOB.POS.x, BLOB.POS.z)
	for n = 1, (not enough and inBase) and #PUSH or 0 do
		enough, pushes = self:huntAdd(BLOB, PUSH[n]), n
		if enough then
			break
		end
	end
	recall = pushes > 0
	local MEMBERS = HUNTERS.MEMBERS
	signalsam:SetHunters(self.teamId, BLOB.id, HUNTERS.force, #MEMBERS)
	if #MEMBERS == old then
		return old > 0
	end
	for n = old + 1, #MEMBERS do --in line it stays (order 54ter)
		local behaviour = MEMBERS[n]
		behaviour.post, behaviour.lineX = HUNT.key, nil
		if behaviour.isScout then
			self:huntScout(behaviour, HUNT, frame)
		end
	end
	if recall then
		self:huntRecall(pushes, frame)
	end
	tactictm:HuntGrew(HUNT, BLOB, #MEMBERS - old, labs, lines, pushes, frame)
	self:huntGo(HUNT, old, labs, behinds, lines, frame) --after the line event=start
	return true
end

--the black box only: the units that go to the hunt now, the ones of HUNTERS after the old ones: "[SGO bb] <frame> <team>
--hunt event=go key=-3 blob=12 unit=4021 def=armpw from=line secs=7.4": from the lab (or one that waits on the line),
--behind it and away from its place, the line, the push (a recall) or a scout, in the order they were added; the seconds to
--where the blob is, in a straight line (huntTime)
function MilitaryTM:huntGo(HUNT, old, labs, behinds, lines, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local MEMBERS = self.HUNTERS.MEMBERS
	for n = old + 1, #MEMBERS do
		local behaviour, place = MEMBERS[n], n - old
		local from = behaviour.isScout and "scout"
			or place <= labs and "lab"
			or place <= labs + behinds and "behind"
			or place <= labs + lines and "line"
			or "push"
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
