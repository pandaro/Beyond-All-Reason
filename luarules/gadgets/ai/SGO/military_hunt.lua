--the hunters of MilitaryTM (order 54): a post of the lines (military_escort.lua) for every enemy group that TacticTM hunts
--(tactic_hunt.lua: which, with how much force, till when), in place of the defense of the squad that forms.
--Who goes (huntUnits), the units added one at a time until they are enough (TacticTM:huntEnough): first the units of the
--army never at their place yet (out of the lab: inLine), the ones that wait on the line while it gathers or pushes (order
--88), and all of it while it stands back, each only to the blob that lacks hunters closest to it (order 84,
--huntClosest); then the ones of the line behind it and away from their place, then the ones in the line and the scouts of
--the ground that are armed (order 71: not a plane, a radar plane, one with a squad or on the trip of a push), the first to
--arrive first (order 84: the distance over the speed), of at least CHASE_SPEED of the speed of the blob; a scout counts
--its metal as every hunter (order 72) and leaves its trip, to scout again when the hunt is over (huntScout; a line hunt
--event=scout). Never the units of the push, from the gather to its end (the army in line while it gathers, all of it while
--it pushes); but with the blob in our base (BuildersTM:InBase) and the others under the metal, the ones of the push come
--the same way, the closest first and fast enough (a line push recall with how many came back and how many stay); the push,
--or the gather, goes on with the others, and ends with none left (TacticTM:pushRecalled). Under the metal all that may go,
--in the base or out of it, as many as they are (order 66).
--Where they stand (huntPost): the wait point is the point the blob goes to, never past our line (order 84, huntAim). The
--control point, half way between the last place known of the blob and our thing closest to it that has no weapon
--(huntControlPoint: builders, extractors, labs, the economy, nanos, radars), where its units go by MOVE (order 84: never
--FIGHT) and stay (an embankment; a row of HUNT_SPACING between two units, across the way to the enemy). Order 84: the post
--is the control point + r x (the wait point - the control point), r the stake reached (TacticTM:huntRatio). With the blob
--lost (order 84, pandaro: in a cone of shadow the hunters stand on the point of their base closest to the last sight) its
--post is the finished building of the team closest to where it was last (huntBuilding). Its line fights what comes as
--every line. The black box: a line huntdead when a unit of a hunt dies (HuntDead, order 70)

local CHASE_SPEED = 0.95 --@tune 0.8 1.1 part of the speed of the blob from which a unit in the line hunts it past the line (order 40)
local FIRST_KEY = -3 --the post of the first hunt: the army 0, a building -1, who goes to the army -2
local FRONT_KEY, JOIN_KEY = 0, -2

local NONE = {} ---@type table[]
local HUGE = math.huge

local function closerFirst(a, b) --the units by huntDistance, the closest first
	return a.huntDistance < b.huntDistance
end

local function soonerFirst(a, b) --the units by huntTime, the first to arrive first (order 84)
	return a.huntTime < b.huntTime
end

function MilitaryTM:initHunters()
	--the units of a hunt and their metal (huntKinds), and the metal and the number of the hunters of the other teams of
	--the alliance on its blob (order 84, BlobsAM:Hunters)
	self.HUNTERS = { MEMBERS = {}, force = 0, others = 0, otherCount = 0 } ---@type table
	self.HUNT_LAB, self.HUNT_LINE, self.HUNT_PUSH = {}, {}, {} ---@type table[], table[], table[] the units by kind
	self.HUNT_BEHIND = {} ---@type table[] the units of the line behind it and away from their place (order 84)
	self.HUNT_LISTS = { self.HUNT_LAB, self.HUNT_BEHIND, self.HUNT_LINE } ---@type table[][] in the order they go
end

--order 84 (pandaro: every unit to the leak closest to it): the id of the blob of HUNT_LACK closest to x, z that mtype
--reaches; nil if none
function MilitaryTM:huntClosest(mtype, x, z)
	local LACK, mapgm, best, least = self.ai.tactictm.HUNT_LACK, self.ai.mapgm, nil, HUGE ---@type table, table, integer?, number
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local distance = LACK[BLOB.id] and Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z) or HUGE
		if distance < least and mapgm:Reachable(mtype, x, z, BLOB.POS.x, BLOB.POS.z) then
			best, least = BLOB.id, distance
		end
	end
	return best
end

--order 84 (pandaro: where the enemy goes, from its place, its way and its speed only, not ours, else we never catch
--it): the point the blob goes to, its x, z. Its velocity is the one of BlobsAM, from two centres one after the other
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
	local buildingstm = self.ai.buildingstm
	if buildingstm:Passed(aimX, aimZ) then
		return aimX, aimZ
	end
	local length = math.sqrt(Toolbox.DistanceSquared(x, z, aimX, aimZ))
	local steps = math.floor(length / self.ai.gridgm.gridSize)
	local lastX, lastZ = x, z
	for k = 1, steps do
		local stepX, stepZ = x + (aimX - x) * k / steps, z + (aimZ - z) * k / steps
		if not buildingstm:Passed(stepX, stepZ) then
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
--(distance over speed: the heavy ones, slow, last); the ones of the hunt key in HUNTERS
function MilitaryTM:huntKinds(key, x, z, speed, passed, blobId)
	local tactictm = self.ai.tactictm
	local LAB, LINE, PUSH, HUNTERS = self.HUNT_LAB, self.HUNT_LINE, self.HUNT_PUSH, self.HUNTERS
	local BEHIND, behinds = self.HUNT_BEHIND, 0
	local labs, lines, pushes, hunters, force = 0, 0, 0, 0, 0
	local mapgm, buildingstm, push = self.ai.mapgm, self.ai.buildingstm, tactictm.PUSH ~= nil
	local away = MilitaryTM.LINE_MOVE * MilitaryTM.LINE_MOVE
	for _, SQUAD in ipairs(self.SQUADS) do
		for _, behaviour in ipairs(SQUAD.mtype ~= "air" and SQUAD.MEMBERS or NONE) do
			local post = behaviour.post
			local unitX, unitZ = behaviour:Position()
			if post == key then
				hunters, force = hunters + 1, force + behaviour.UNIT.metalCost
				HUNTERS.MEMBERS[hunters] = behaviour
			elseif post and unitX and not behaviour.wounded and mapgm:Reachable(SQUAD.mtype, unitX, unitZ, x, z) then
				behaviour.huntDistance = Toolbox.DistanceSquared(unitX, unitZ, x, z)
				local front = post == FRONT_KEY
				local fast = speed <= 0 or (behaviour.UNIT.speed or 0) >= CHASE_SPEED * speed
				if push and front or tactictm.gatherX and front and behaviour.inLine then
					if fast then
						pushes = pushes + 1
						PUSH[pushes] = behaviour
					end
				elseif front and not behaviour.inLine or post == JOIN_KEY then
					if self:huntClosest(SQUAD.mtype, unitX, unitZ) == blobId then
						labs = labs + 1
						LAB[labs] = behaviour
					end
				elseif front and passed and fast then
					behaviour.huntTime = self:huntTime(behaviour)
					local placeX = behaviour.lineX
					if
						placeX
						and Toolbox.DistanceSquared(unitX, unitZ, placeX, behaviour.lineZ) > away
						and buildingstm:Passed(unitX, unitZ)
					then
						behinds = behinds + 1
						BEHIND[behinds] = behaviour
					else
						lines = lines + 1
						LINE[lines] = behaviour
					end
				end
			end
		end
	end
	for _, scout in ipairs(self.SCOUTS) do --the scouts of the ground (order 71): in the hunt, or free for it
		local unitX, unitZ = scout:Position()
		if unitX and scout.hunt and scout.post == key then
			hunters, force = hunters + 1, force + scout.UNIT.metalCost
			HUNTERS.MEMBERS[hunters] = scout
		elseif unitX and self:huntScoutFree(scout) and mapgm:Reachable(scout.UNIT.mtype, unitX, unitZ, x, z) then
			scout.huntDistance = Toolbox.DistanceSquared(unitX, unitZ, x, z)
			if speed <= 0 or (scout.UNIT.speed or 0) >= CHASE_SPEED * speed then
				scout.huntTime = self:huntTime(scout)
				lines = lines + 1
				LINE[lines] = scout
			end
		end
	end
	Toolbox.ClearTail(LAB, labs)
	Toolbox.ClearTail(BEHIND, behinds)
	Toolbox.ClearTail(LINE, lines)
	Toolbox.ClearTail(PUSH, pushes)
	Toolbox.ClearTail(HUNTERS.MEMBERS, hunters)
	HUNTERS.force = force
	table.sort(LAB, closerFirst)
	table.sort(BEHIND, soonerFirst)
	table.sort(LINE, soonerFirst)
	table.sort(PUSH, closerFirst)
end

function MilitaryTM:huntTime(behaviour) --seconds to arrive, from huntDistance: the distance over its speed
	local unitSpeed = behaviour.UNIT.speed or 0
	return unitSpeed > 0 and math.sqrt(behaviour.huntDistance) / unitSpeed or HUGE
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
--the ones of the other teams of the alliance on the blob count, and ours go in its account (BlobsAM:SetHunters)
function MilitaryTM:huntUnits(HUNT, BLOB, frame)
	local tactictm = self.ai.tactictm
	local speed = HUNT.passed and self.ai.blobsam:Speed(BLOB) or 0
	self:huntKinds(HUNT.key, HUNT.x, HUNT.z, speed, HUNT.passed, BLOB.id)
	local HUNTERS, old, blobsam = self.HUNTERS, #self.HUNTERS.MEMBERS, self.ai.blobsam
	HUNTERS.others, HUNTERS.otherCount = blobsam:Hunters(BLOB.id, self.teamId)
	local enough = self:huntAdd(BLOB, nil)
	local labs, lines, recall = 0, 0, false
	for _, LIST in ipairs(self.HUNT_LISTS) do
		for n = 1, enough and 0 or #LIST do
			enough = self:huntAdd(BLOB, LIST[n])
			labs, lines = labs + (LIST == self.HUNT_LAB and 1 or 0), lines + (LIST == self.HUNT_LAB and 0 or 1)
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
	blobsam:SetHunters(self.teamId, BLOB.id, HUNTERS.force, #MEMBERS)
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
	HUNT.units = HUNT.units + #MEMBERS - old
	if not HUNT.started then
		HUNT.started = true
		tactictm:huntStart(HUNT, BLOB, labs, lines, pushes, frame)
	end
	return true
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
--point); lost, the control point)
function MilitaryTM:huntPost(HUNT, why, r)
	local x, z = self.ai.tactictm:MayGo(nil, self:huntControlPoint(HUNT, why))
	HUNT.pointX, HUNT.pointZ = x, z
	HUNT.controlX, HUNT.controlZ = x + r * (HUNT.aimX - x), z + r * (HUNT.aimZ - z)
end

--back units of the push came back for a hunt in the base (order 54ter): how many stay (the units of its line still at
--its post; of the front line in line, while it gathers), to pushRecalled
function MilitaryTM:huntRecall(back, frame)
	local tactictm = self.ai.tactictm
	local push = tactictm.PUSH ~= nil
	local LINE = self.LINES[FRONT_KEY]
	local count, metal, left = LINE and LINE.count or 0, LINE and LINE.force or 0, 0
	for n = 1, count do
		local behaviour = LINE.MEMBERS[n]
		left = left + ((behaviour.post == FRONT_KEY and (push or behaviour.inLine)) and 1 or 0)
	end
	tactictm:pushRecalled(back, left, count, metal, frame)
end

--the hunters of the hunt that ends: its scouts scout again (order 71), what its line killed and lost to it
function MilitaryTM:huntOver(HUNT)
	for _, scout in ipairs(self.SCOUTS) do
		if scout.hunt == HUNT then
			scout.hunt, scout.post, scout.lineX = false, nil, nil
		end
	end
	local LINE = self.LINES[HUNT.key]
	if LINE then
		HUNT.killed, HUNT.lost = HUNT.killed + LINE.killedAll, HUNT.lost + LINE.lostAll
		LINE.killedAll, LINE.lostAll = 0, 0
	end
end

--order 70 (black box only): a unit of a hunt dies: "[SGO bb] <frame> <team> huntdead key=-3 def=armpw cost=54
--by=corak x=1200 z=900 metal=800 here=450": its unit and metal, who hit it last (- if not known), where, the metal
--of the line of the hunt (its units at the post) and of those within 1.5 times its range of the place of the death
function MilitaryTM:HuntDead(behaviour)
	local key = behaviour.post
	local LINE = key and key <= FIRST_KEY and self.LINES[key]
	local x, z = behaviour:Position()
	if not LINE or not x then
		return
	end
	local reach = 1.5 * (LINE.range > 0 and LINE.range or LINE.reach)
	local here = 0
	for n = 1, LINE.count do
		local OTHER = LINE.MEMBERS[n]
		local otherX, otherZ = OTHER:Position()
		if OTHER ~= behaviour and otherX and Toolbox.DistanceSquared(x, z, otherX, otherZ) <= reach * reach then
			here = here + OTHER.UNIT.metalCost
		end
	end
	local text = "key=%d def=%s cost=%d by=%s x=%d z=%d metal=%d here=%d"
	local UNIT = behaviour.UNIT
	local line =
		string.format(text, key, UNIT.name or "?", UNIT.metalCost, behaviour.hitBy or "-", x, z, LINE.force, here)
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

--a line of a hunt with no unit left: what it killed and lost stays with the hunt
function MilitaryTM:HuntLineGone(LINE)
	local HUNT = self.ai.tactictm:HuntAt(LINE.anchor)
	if HUNT then
		HUNT.killed, HUNT.lost = HUNT.killed + LINE.killedAll, HUNT.lost + LINE.lostAll
	end
end
