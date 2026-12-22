--the hunt of MilitaryTM (order 54, pandaro: intercept what is seen coming, the bases must never be reached at cost 0):
--a post of the lines (military_escort.lua) for every enemy group hunted, in place of the defense of the squad that
--forms. Hunted (order 71, pandaro): every blob of the ground of BlobsAM (seen or on the radar, one scout too) that
--passed our line (BuildingsTM:Passed), not one that comes: the line of the army does for it. The wait point is the point
--the blob goes to, never past our line (order 84, huntAim). One hunt a blob for a team. Order 84 (pandaro: one leak, and all the teams step in): a blob past the line of the
--alliance (Passed is on the line of the alliance), of every lane; the metal and the number of the hunters of all the
--teams on a blob add up (BlobsAM:SetHunters, Hunters), so that two teams do not send twice each. It ends (home) when
--the blob is no more past the line, and (killed) when all the units marked of the prey are dead (huntMark).
--Who goes (huntUnits), the units added one at a time until the metal of the hunters is HUNT_TIMES the metal of the blob
--(seen and guessed) or more and their number HUNT_TIMES its units or more (order 84), and not one more (order 65,
--pandaro: twice the metal estimated; before, an estimate a bit over 1): first the units of the army never at their
--place yet (out of the lab: inLine), the ones that wait on the line while it gathers or pushes (order 88), and all of it while it
--stands back, each only to the blob that lacks hunters closest to it (order 84, huntClosest); then the ones of the line
--behind it and away from their place, then the ones in the line and the scouts of the ground that are armed (order 71:
--not a plane, a radar plane, one with a squad or on the trip of a push), the first to arrive first (order 84: the
--distance over the speed), of at least CHASE_SPEED of the speed of the blob; a scout counts its metal
--as every hunter (order 72) and leaves its trip, to scout again when the hunt is over (huntScout; a line hunt
--event=scout). Never the units
--of the push, from the gather to its end (the army in line while it gathers, all of it while it pushes); but with the
--blob in our base (BuildersTM:InBase) and the others under the metal, the ones of the push come the same way, the
--closest first and fast enough (a line push recall with how many came back and how many stay); the push, or the
--gather, goes on with the others, and ends with none left. Under the metal all that may go, in the base or out of it,
--as many as they are (order 66).
--The gathering (order 71, pandaro: «if you cannot beat it, control it», for every hunt): its post is the control point,
--half way between the last place known of the blob and our thing closest to it that has no weapon (huntControlPoint:
--builders, extractors, labs, the economy, nanos, radars), where its units go by MOVE (order 84: never FIGHT) and stay
--(an embankment; a row of HUNT_SPACING between two units, across the way to the enemy). Order 84 (pandaro: the attack
--by a gradient, not a yes or no): the post is the control point + r x (the wait point - the control point), r the
--stake reached by the hunters assigned of the alliance (huntRatio): at 0 on the control point, at 1 on the wait point.
--With the blob lost (lost: huntNext does not find it; order 84, pandaro: in a cone of shadow the hunters stand on the
--point of their base closest to the last sight) its post is the finished building of the team closest to where it was
--last (huntBuilding). Its line fights what comes as every line. A hunt goes to the blob past the line closest to its
--hunters at every turn if that has no hunt (huntSwitch). It ends (order 84, pandaro: only with the enemy dead or out of
--our territory) when the prey is dead (killed), or not past the line (home); the reviewer: lost, when where it was last
--is in our sight or on our radar and empty (gone; it takes it again if it comes back), a fact, not a time;
--then the post goes and its units go back to the front. A blob gone with another one on the cell
--where it was last, not hunted, is the same group under another name (order 54ter): the hunt follows it. A line hunt
--in the black box at the start, at every control (event=control, why weak or lost, with r, the wait point and the
--post), and at the end (with the seconds in control). Order 68: the blob lost, a radar that reaches where it was last
--if none does (order 84: at every turn, not once; huntRadar). Order 70 (the black box only, the game does not change): at the control why=lost how many of the units of
--the prey are alive, in the los, on the radar, ghosts, in another blob; and a line huntdead when a unit of a hunt dies
--(HuntDead)
--Order 87 (pandaro: the units are the defence of the commander): the commander that flees with the army ahead of it calls
--it (HuntCall): the blob of the ground closest to it (the reviewer) is hunted as one past the line, even if it is not
--(huntWanted), by the rules above; till those end the hunt, or the flight is over (home). The lab makes nothing more
--for it (HuntGap: only past the line). In the line hunt event=start passed=call

local CHASE_SPEED = 0.95 --@tune 0.8 1.1 part of the speed of the blob from which a unit in the line hunts it past the line (order 40)
local HUNT_TIMES = 2 --the metal of the hunters, times the one of the blob, from which no more go (order 65, pandaro), and the hunt goes (order 71)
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

local function blobUnits(BLOB) --the units of the blob, seen and dots (as the line start)
	return BLOB.KNOWN.count + BLOB.GUESS.count
end

function MilitaryTM:initHunt()
	self.HUNTS = {} ---@type table[] the hunts going, in order of start
	self.nextHunt = FIRST_KEY ---@type integer the post of the next hunt
	self.HUNT_LACK = {} ---@type table<integer, true?> blob id -> its hunters of the alliance are not enough (order 84)
	self.CALLS = {} ---@type table<integer, integer?> commander that flees -> the blob it calls the army on (order 87)
end

function MilitaryTM:initHunters()
	--the units of a hunt and their metal (huntKinds), and the metal and the number of the hunters of the other teams of
	--the alliance on its blob (order 84, BlobsAM:Hunters)
	self.HUNTERS = { MEMBERS = {}, force = 0, others = 0, otherCount = 0 } ---@type table
	self.HUNT_LAB, self.HUNT_LINE, self.HUNT_PUSH = {}, {}, {} ---@type table[], table[], table[] the units by kind
	self.HUNT_BEHIND = {} ---@type table[] the units of the line behind it and away from their place (order 84)
	self.HUNT_LISTS = { self.HUNT_LAB, self.HUNT_BEHIND, self.HUNT_LINE } ---@type table[][] in the order they go
end

-- the target

--order 87: the commander unitID, that flees at x, z, calls the army on the blob of the ground closest to it: true, false
--without a blob; without x its flight is over, no more call
function MilitaryTM:HuntCall(unitID, x, z)
	local best, least = nil, HUGE ---@type integer?, number
	for _, BLOB in ipairs(x and self.ai.blobsam:Blobs("G") or NONE) do
		local distance = Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z)
		if distance < least then
			best, least = BLOB.id, distance
		end
	end
	self.CALLS[unitID] = best
	return best ~= nil
end

function MilitaryTM:huntCalled(blobId) --a commander that flees calls the army on the blob (order 87)
	for _, id in pairs(self.CALLS) do
		if id == blobId then
			return true
		end
	end
	return false
end

--the blob is one to hunt: past our line, or called (order 87); as BuildingsTM:Passed, nil or false if not
function MilitaryTM:huntWanted(BLOB)
	return self.ai.buildingstm:Passed(BLOB.POS.x, BLOB.POS.z) or self:huntCalled(BLOB.id)
end

--the hunt goes to BLOB (its own, or the one with a new name, huntNext): the call follows it (order 87); its place, and
--whether it is hunted only for the call
function MilitaryTM:huntBlob(HUNT, BLOB)
	for unitID, id in pairs(self.CALLS) do
		if id == HUNT.blobId then
			self.CALLS[unitID] = BLOB.id
		end
	end
	local x, z = BLOB.POS.x, BLOB.POS.z
	HUNT.blobId, HUNT.blobX, HUNT.blobZ, HUNT.x, HUNT.z = BLOB.id, x, z, x, z
	HUNT.passed = self:huntWanted(BLOB)
	HUNT.called = HUNT.passed and not self.ai.buildingstm:Passed(x, z)
	HUNT.aimX, HUNT.aimZ = self.ai.tactictm:MayGo(nil, self:huntAim(BLOB)) --never beyond the line (order 90)
end

--the speed of the fastest unit seen in the cells of the blob (0 if none seen)
function MilitaryTM:blobSpeed(BLOB)
	local enemyam, blobsam, grid, speed = self.ai.enemyam, self.ai.blobsam, self.ai.gridgm, 0
	local SIGHT = enemyam.SIGHT
	for n = 1, enemyam:InSight() do
		local SEEN = SIGHT[n]
		local i = grid:RawPosToIndex(SEEN.x, SEEN.z)
		if i and not SEEN.UNIT.isImmobile and blobsam:BlobAt("G", i) == BLOB then
			speed = math.max(speed, SEEN.UNIT.speed or 0)
		end
	end
	return speed
end

-- the hunts, at the start of the turn (lookPosts), before the posts are made

--the hunts going are looked at (they end, or their post moves), then a hunt for every blob past the line in our lane
--with none, and the units of every hunt (huntUnits); with no line, every hunt ends and none starts
function MilitaryTM:huntLook(frame)
	local buildingstm, blobsam, HUNTS = self.ai.buildingstm, self.ai.blobsam, self.HUNTS
	local _, _, fronts = buildingstm:Line()
	self:huntLacks()
	for n = #HUNTS, 1, -1 do
		local HUNT = HUNTS[n]
		self:huntSwitch(HUNT)
		local BLOB = blobsam:BlobByID(HUNT.blobId) or self:huntNext(HUNT)
		if BLOB then
			self:huntBlob(HUNT, BLOB)
			self:huntMark(HUNT, BLOB)
		end
		local how = (fronts == 0 and "noline")
			or (not BLOB and self:huntKilled(HUNT) and "killed")
			or (not BLOB and self:huntEmpty(HUNT) and "gone")
			or (BLOB and not HUNT.passed and "home")
			or (HUNT.called and not self:huntCalled(HUNT.blobId) and "home") --lost, and the flight is over (order 87)
		if how then
			self:huntEnd(n, how, frame)
		else
			if not BLOB then
				self:huntControl(HUNT, "lost", frame)
			end
		end
	end
	if fronts == 0 then
		return
	end
	for _, BLOB in ipairs(blobsam:Blobs("G")) do
		local HUNT = self:huntOf(BLOB.id)
		if HUNT then
			self:huntUnits(HUNT, BLOB, frame) --it grows only under the metal
			self:huntControl(HUNT, "weak", frame, BLOB)
		else
			if self:huntWanted(BLOB) then --of every lane of the alliance (order 84)
				HUNT = { key = self.nextHunt, blobId = BLOB.id, frame = frame }
				self:huntBlob(HUNT, BLOB)
				HUNT.units, HUNT.killed, HUNT.lost, HUNT.started = 0, 0, 0, false
				HUNT.controlFrames, HUNT.controlFrame = 0, 0
				HUNT.IDS, HUNT.idCount = {}, 0
				self:huntMark(HUNT, BLOB)
				if self:huntUnits(HUNT, BLOB, frame) then
					self.nextHunt = self.nextHunt - 1
					HUNTS[#HUNTS + 1] = HUNT
					self:huntControl(HUNT, "weak", frame, BLOB) --every hunt gathers first (order 71)
				end
			end
		end
	end
end

--order 84: the blobs past the line whose hunters of the alliance are not enough (BlobsAM:Hunters), in HUNT_LACK
function MilitaryTM:huntLacks()
	local LACK, blobsam = self.HUNT_LACK, self.ai.blobsam
	for id in pairs(LACK) do
		LACK[id] = nil
	end
	for _, BLOB in ipairs(blobsam:Blobs("G")) do
		local metal, count = blobsam:Hunters(BLOB.id)
		local short = metal < HUNT_TIMES * BLOB.metal or count < HUNT_TIMES * blobUnits(BLOB)
		if short and self:huntWanted(BLOB) then
			LACK[BLOB.id] = true
		end
	end
end

--order 84 (pandaro: the lab makes up to fill the gap between 2 and 4 times the stake, counting the units already in the
--hunt): of the blobs past the line in our lane (BuildingsTM:InLane: the territory of the team, and its border with
--another, ControlAM), the one with the largest gap, 2 x HUNT_TIMES its metal - the metal of the hunters of the alliance
--on it - the metal of the raiders made for it (BlobsAM:Hunters). Its id, the gap and the key of our hunt of it (0 if
--none); nil, 0, 0 if no gap is over 0 (CompositionTM)
function MilitaryTM:HuntGap()
	local blobsam, buildingstm = self.ai.blobsam, self.ai.buildingstm
	local best, most = nil, 0 ---@type integer?, number
	for _, BLOB in ipairs(blobsam:Blobs("G")) do
		local x, z = BLOB.POS.x, BLOB.POS.z
		local metal, _, ordered = blobsam:Hunters(BLOB.id)
		local gap = 2 * HUNT_TIMES * BLOB.metal - metal - ordered
		if gap > most and buildingstm:Passed(x, z) and buildingstm:InLane(x, z) then
			best, most = BLOB.id, gap
		end
	end
	local HUNT = best and self:huntOf(best)
	return best, most, HUNT and HUNT.key or 0
end

--order 84 (pandaro: every unit to the leak closest to it): the id of the blob of HUNT_LACK closest to x, z that mtype
--reaches; nil if none
function MilitaryTM:huntClosest(mtype, x, z)
	local LACK, mapgm, best, least = self.HUNT_LACK, self.ai.mapgm, nil, HUGE ---@type table, table, integer?, number
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local distance = LACK[BLOB.id] and Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z) or HUGE
		if distance < least and mapgm:Reachable(mtype, x, z, BLOB.POS.x, BLOB.POS.z) then
			best, least = BLOB.id, distance
		end
	end
	return best
end

--order 71 (pandaro): the hunt goes to the blob past the line that is closest to its hunters, if that is not its own and
--none hunts it: its blob changes (the hunt of a blob is one). Order 84: of every lane, and only one whose hunters of the
--alliance are not enough (HUNT_LACK); ours leave the account of the old one
function MilitaryTM:huntSwitch(HUNT)
	local LINE = self.LINES[HUNT.key]
	if not LINE or LINE.count == 0 then
		return
	end
	local best, closest = nil, Toolbox.DistanceSquared(LINE.x, LINE.z, HUNT.blobX, HUNT.blobZ) ---@type table?, number
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("G")) do
		local x, z = BLOB.POS.x, BLOB.POS.z
		local distance = Toolbox.DistanceSquared(LINE.x, LINE.z, x, z)
		if distance < closest and not self:huntOf(BLOB.id) and self.HUNT_LACK[BLOB.id] and self:huntWanted(BLOB) then
			best, closest = BLOB, distance
		end
	end
	if best then
		self.ai.blobsam:SetHunters(self.teamId, HUNT.blobId, 0, 0)
		HUNT.blobId, HUNT.blobX, HUNT.blobZ = best.id, best.POS.x, best.POS.z
		HUNT.IDS, HUNT.idCount = HUNT.IDS, 0
	end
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

--order 71: all the units marked of the prey are dead (none marked: no)
function MilitaryTM:huntKilled(HUNT)
	if HUNT.idCount == 0 then
		return false
	end
	local enemyam = self.ai.enemyam
	for n = 1, HUNT.idCount do
		if enemyam:Alive(HUNT.IDS[n]) then
			return false
		end
	end
	return true
end

--the blob on the cell where the blob of the hunt was last, if no hunt has it (the same group under another name); nil
function MilitaryTM:huntNext(HUNT)
	local i = self.ai.gridgm:RawPosToIndex(HUNT.blobX, HUNT.blobZ)
	local BLOB = i and self.ai.blobsam:BlobAt("G", i)
	if BLOB and not self:huntOf(BLOB.id) then
		return BLOB
	end
	return nil
end

--the enemy units of the ground in the cells of the blob, their IDs in HUNT.IDS (used again), HUNT.idCount of them:
--what the hunt hunts, to see if the blob lost is its units dead (huntKilled, order 71), gone or only the blob made again
function MilitaryTM:huntMark(HUNT, BLOB)
	local IDS, count, blobsam = HUNT.IDS, 0, self.ai.blobsam
	for _, ENEMY in ipairs(self.ai.enemyam.LIST) do
		if
			ENEMY.INDEX
			and ENEMY.layer == "G"
			and not ENEMY.unknownPlace
			and blobsam:BlobAt("G", ENEMY.INDEX) == BLOB
		then
			count = count + 1
			IDS[count] = ENEMY.id
		end
	end
	HUNT.idCount = count
end

--what became of the IDs marked, for the line control why=lost: " ids=N alive=N los=N radar=N ghost=N inblob=N other=ID"
--(alive: not dead; los, radar, ghost: the set of EnemyAM; inblob: in a blob of the ground now, other: the one with
--most of them, 0 if none; out: alive and in no set, the pile or gone from our sight)
function MilitaryTM:huntLostText(HUNT)
	local enemyam, blobsam = self.ai.enemyam, self.ai.blobsam
	local alive, los, radar, ghost, inblob, out = 0, 0, 0, 0, 0, 0
	local PER, other, most = {}, 0, 0 --once a hunt: a table is fine
	for n = 1, HUNT.idCount do
		local id = HUNT.IDS[n]
		if enemyam:Alive(id) then
			alive = alive + 1
			local ENEMY = enemyam.ENEMIES[id]
			local set = ENEMY and ENEMY.set
			los = los + (set == "los" and 1 or 0)
			radar = radar + (set == "radar" and 1 or 0)
			ghost = ghost + (set == "ghost" and 1 or 0)
			out = out + (ENEMY and 0 or 1)
			local BLOB = ENEMY and ENEMY.INDEX and blobsam:BlobAt("G", ENEMY.INDEX)
			if BLOB then
				inblob = inblob + 1
				PER[BLOB.id] = (PER[BLOB.id] or 0) + 1
				if PER[BLOB.id] > most then
					other, most = BLOB.id, PER[BLOB.id]
				end
			end
		end
	end
	local text = " ids=%d alive=%d los=%d radar=%d ghost=%d inblob=%d other=%d out=%d"
	return string.format(text, HUNT.idCount, alive, los, radar, ghost, inblob, other, out)
end

function MilitaryTM:huntOf(blobId) --the hunt of the blob, nil if none
	for _, HUNT in ipairs(self.HUNTS) do
		if HUNT.blobId == blobId then
			return HUNT
		end
	end
	return nil
end

function MilitaryTM:HuntAt(key) --the hunt of the post key, nil if none
	for _, HUNT in ipairs(self.HUNTS) do
		if HUNT.key == key then
			return HUNT
		end
	end
	return nil
end

--the units of the squads that form in the lines, by kind (see the top): in HUNT_LAB (order 84: only the ones whose
--closest blob that lacks hunters is blobId, huntClosest), HUNT_BEHIND and HUNT_LINE (passed: the blob past the line;
--fast enough with speed; behind: the ones behind the line and farther than LINE_MOVE from their place), HUNT_PUSH (fast
--enough), the ones that reach x, z: the lab and the push by their distance from it, the line by the time to arrive
--(distance over speed: the heavy ones, slow, last); the ones of the hunt key in HUNTERS
function MilitaryTM:huntKinds(key, x, z, speed, passed, blobId)
	local LAB, LINE, PUSH, HUNTERS = self.HUNT_LAB, self.HUNT_LINE, self.HUNT_PUSH, self.HUNTERS
	local BEHIND, behinds = self.HUNT_BEHIND, 0
	local labs, lines, pushes, hunters, force = 0, 0, 0, 0, 0
	local mapgm, buildingstm, push = self.ai.mapgm, self.ai.buildingstm, self.PUSH ~= nil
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
				if push and front or self.gatherX and front and behaviour.inLine then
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
	return self:huntEnough(BLOB, count, metal)
end

--so many hunters, of so much metal, are enough for the blob (order 84, pandaro: against a small unit one big alone does
--not do, it runs away): their metal is HUNT_TIMES the metal of the blob (seen and guessed) or more, and their number
--HUNT_TIMES its units or more, with one hunter at least
function MilitaryTM:huntEnough(BLOB, count, metal)
	return count > 0 and metal >= HUNT_TIMES * BLOB.metal and count >= HUNT_TIMES * blobUnits(BLOB)
end

--the units of the hunt (see the top), from the units of the lines: true if it has some. They take its post. Order 84:
--the ones of the other teams of the alliance on the blob count, and ours go in its account (BlobsAM:SetHunters)
function MilitaryTM:huntUnits(HUNT, BLOB, frame)
	local speed = HUNT.passed and self:blobSpeed(BLOB) or 0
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
		self:huntStart(HUNT, BLOB, labs, lines, pushes, frame)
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

--order 84 (the reviewer: the lost enemy that never dies): where the blob was last is in our sight or on our radar now
--(ScoutedAM:Known) and no blob of the ground is there: it is not there
function MilitaryTM:huntEmpty(HUNT)
	local i = self.ai.gridgm:RawPosToIndex(HUNT.blobX, HUNT.blobZ)
	return i ~= nil and self.ai.scoutedam:Known(i, 0) and not self.ai.blobsam:BlobAt("G", i)
end

--order 84 (the reviewer): r, the stake reached by the hunters assigned of the alliance on the blob (BlobsAM:Hunters):
--the lowest of their metal over the one of the blob and of their number over its units, over HUNT_TIMES, 1 at most
function MilitaryTM:huntRatio(BLOB)
	local metal, count = self.ai.blobsam:Hunters(BLOB.id)
	local units = blobUnits(BLOB)
	local byMetal = BLOB.metal > 0 and metal / BLOB.metal or HUGE
	local byCount = units > 0 and count / units or HUGE
	return math.min(math.min(byMetal, byCount) / HUNT_TIMES, 1)
end

--where the hunt in control for why stands, with r of its stake reached (huntRatio): its control point (never beyond the
--line, as the wait point: order 90) and its post (order 84: the control point + r x (the wait point - the control
--point); lost, the control point)
function MilitaryTM:huntPost(HUNT, why, r)
	local x, z = self.ai.tactictm:MayGo(nil, self:huntControlPoint(HUNT, why))
	HUNT.pointX, HUNT.pointZ = x, z
	HUNT.controlX, HUNT.controlZ = x + r * (HUNT.aimX - x), z + r * (HUNT.aimZ - z)
end

--the hunt in control for why (weak: the blob there, BLOB; lost): its control point and its post made again at every
--turn (huntPost). At a change of why its units take their new place at once (lineX); a line hunt event=control at a change of
--why or of r (x, z the control point, why, r, the wait point, the post); the frames in control add up
function MilitaryTM:huntControl(HUNT, why, frame, BLOB)
	local old = HUNT.control
	local r = BLOB and self:huntRatio(BLOB) or 0
	self:huntPost(HUNT, why, r)
	if why == "lost" then --at every turn (order 84): till it is made
		self:huntRadar(HUNT, frame)
	end
	local text = string.format("%.2f", r)
	if why == old and text == HUNT.ratioText then
		return
	end
	HUNT.ratioText = text
	if why == old then
		self:huntControlLine(HUNT, why, text, frame)
		return
	end
	HUNT.control = why
	self:newPlaces(self.LINES[HUNT.key])
	if old then
		HUNT.controlFrames = HUNT.controlFrames + frame - HUNT.controlFrame
	end
	HUNT.controlFrame = frame
	self:huntControlLine(HUNT, why, text, frame)
end

--"[SGO bb] <frame> <team> hunt event=control key=-3 x=292 z=242 why=weak r=0.50 aimx=384 aimz=384 postx=338
--postz=313": the control point, why, r (order 84), the wait point and the post; why=lost with huntLostText
function MilitaryTM:huntControlLine(HUNT, why, ratio, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local text = "event=control key=%d x=%d z=%d why=%s r=%s aimx=%d aimz=%d postx=%d postz=%d"
	local line = string.format(
		text,
		HUNT.key,
		HUNT.pointX,
		HUNT.pointZ,
		why,
		ratio,
		HUNT.aimX,
		HUNT.aimZ,
		HUNT.controlX,
		HUNT.controlZ
	)
	line = why == "lost" and line .. self:huntLostText(HUNT) or line
	DebugGM.BB(frame, self.teamId, "hunt", line)
end

--order 68 (pandaro: «if they vanish, cover the area with a radar»): the blob of the hunt lost, a radar that reaches
--where it was last if none does (BuildersTM:HuntRadar; order 84: that place, not the control point; near our building
--of the post, huntBuilding), asked at every turn while it is lost: no builder free, or the builder dead, it is asked
--again. "[SGO bb] <frame> <team> hunt event=radar key=-3 x=292 z=370 cell=6 unit=20": where it was last, the builder
--that goes, none if no builder is free (once until one goes); no line if a radar reaches it
function MilitaryTM:huntRadar(HUNT, frame)
	local x, z = HUNT.blobX, HUNT.blobZ
	local builder, covered = self.ai.builderstm:HuntRadar(x, z, HUNT.pointX, HUNT.pointZ)
	local none = not covered and not builder
	if covered or none and HUNT.radarNone or not DebugGM.BLACKBOX then
		HUNT.radarNone = none
		return
	end
	HUNT.radarNone = none
	local i = self.ai.gridgm:RawPosToIndex(x, z) or 0
	local text = "event=radar key=%d x=%d z=%d cell=%d unit=%s"
	local unit = builder and tostring(builder.id) or "none"
	DebugGM.BB(frame, self.teamId, "hunt", string.format(text, HUNT.key, x, z, i, unit))
end

--back units of the push came back for a hunt in the base (order 54ter): how many stay (the units of its line still at
--its post; of the front line in line, while it gathers), to pushRecalled
function MilitaryTM:huntRecall(back, frame)
	local push = self.PUSH ~= nil
	local LINE = self.LINES[FRONT_KEY]
	local count, metal, left = LINE and LINE.count or 0, LINE and LINE.force or 0, 0
	for n = 1, count do
		local behaviour = LINE.MEMBERS[n]
		left = left + ((behaviour.post == FRONT_KEY and (push or behaviour.inLine)) and 1 or 0)
	end
	self:pushRecalled(back, left, count, metal, frame)
end

--back units of the push went to a hunt in the base, of its count units and metal, left stay (huntRecall): a line push
--recall; the push, or the gather, ends with none left
function MilitaryTM:pushRecalled(back, left, count, metal, frame)
	local T = self.PUSH or self.GATHER
	if DebugGM.BLACKBOX then
		self:pushText(T, "recall", frame, count, metal, 0, 0, 0, nil, string.format(" back=%d left=%d", back, left))
	end
	if left > 0 then
		return
	elseif self.PUSH then
		self:pushEnd(nil, "recall", frame, 0, true)
	else
		self.gatherX = nil
	end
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

--the hunt n ends (how: gone, home, killed, noline): its post goes, its units go back to the front; a line hunt, with the
--seconds it was in control (order 66)
function MilitaryTM:huntEnd(n, how, frame)
	local HUNT = table.remove(self.HUNTS, n)
	self.ai.blobsam:SetHunters(self.teamId, HUNT.blobId, 0, 0) --out of the account of the alliance (order 84)
	self:huntOver(HUNT)
	if HUNT.control then
		HUNT.controlFrames = HUNT.controlFrames + frame - HUNT.controlFrame
	end
	if DebugGM.BLACKBOX then
		local text = "event=end key=%d how=%s x=%d z=%d passed=%s units=%d frames=%d killed=%d lost=%d control=%.1f"
		local passed = HUNT.passed and "yes" or "no"
		local line = string.format(
			text,
			HUNT.key,
			how,
			HUNT.x,
			HUNT.z,
			passed,
			HUNT.units,
			frame - HUNT.frame,
			HUNT.killed,
			HUNT.lost,
			HUNT.controlFrames / Toolbox.SECOND
		)
		DebugGM.BB(frame, self.teamId, "hunt", line)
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
	local HUNT = self:HuntAt(LINE.anchor)
	if HUNT then
		HUNT.killed, HUNT.lost = HUNT.killed + LINE.killedAll, HUNT.lost + LINE.lostAll
	end
end

--"[SGO bb] <frame> <team> hunt event=start key=-2 x=1500 z=2300 enemies=2 metal=120 seen=yes passed=no lab=3 line=1
--push=0 force=270" (passed=call: hunted for a commander that flees, order 87): the units of the blob (seen and dots), its metal, seen (a unit seen) or radar, the hunt point, the
--units from the lab (and a retreat), from the line, from the push (a recall), the metal of the hunters (order 65)
function MilitaryTM:huntStart(HUNT, BLOB, labs, lines, pushes, frame)
	if not DebugGM.BLACKBOX then
		return
	end
	local text = "event=start key=%d x=%d z=%d enemies=%d metal=%d seen=%s passed=%s lab=%d line=%d push=%d force=%d"
	local line = string.format(
		text,
		HUNT.key,
		HUNT.x,
		HUNT.z,
		blobUnits(BLOB),
		BLOB.metal,
		BLOB.KNOWN.count > 0 and "yes" or "radar",
		HUNT.called and "call" or HUNT.passed and "yes" or "no",
		labs,
		lines,
		pushes,
		self.HUNTERS.force
	)
	DebugGM.BB(frame, self.teamId, "hunt", line)
end
