--the scouts of the team that see a leak, methods of ScoutTM.
--A scout of the ground that is armed (order 71: not a plane, a radar plane, one on the trip of a push) goes to every leak
--in our section, whatever shoots there, but to see it (pandaro, 24 December: a scout does one job, it scouts): one a
--leak (leakScout), that stays in front of it, on the side where it goes, where it sees it from (scoutLeak; order 134,
--pandaro), flees as every scout when one of them is about to have it in range (scoutFlees, scout_tm.lua), and scouts
--again when the leak is over. It is not of the group, in no line, and it attacks nobody.

local HUGE = math.huge
local EIGHTH = math.cos(math.pi / 4) --the cosine and the sine of an eighth of a turn

--at every turn: one goes to see every leak across in our section (TacticTM:InPart) that has an enemy in sight
function ScoutTM:lookLeaks(frame)
	local tactictm = self.ai.tactictm
	for _, LEAK in ipairs(tactictm.LEAKS) do
		if LEAK.control == "attack" and tactictm:InPart(LEAK.blobX, LEAK.blobZ) then
			self:leakScout(LEAK, frame)
		end
	end
end

--a scout of the ground that may go to a leak (order 71, pandaro): armed, not a plane, a radar plane, one on the trip of
--a push, nor one already on a leak
function ScoutTM:leakScoutFree(scout)
	local free = scout.armed and not scout.leak and not scout.radarPlane and not scout.pushTrip
	return free and scout.UNIT.mtype ~= "air"
end

function ScoutTM:scoutOn(blobId) --a scout of the team is on the leak of the blob
	for _, scout in ipairs(self.SCOUTS) do
		if scout.leak and scout.leak.blobId == blobId then
			return true
		end
	end
	return false
end

function ScoutTM:ScoutLeaves(LEAK) --the leak is over: its scout scouts again (order 71)
	for _, scout in ipairs(self.SCOUTS) do
		if scout.leak == LEAK then
			scout.leak = false
		end
	end
end

--a scout goes to see the blob of the leak (see the top), if none is on it: of the free ones that reach it, the first to
--arrive. It leaves its attack and its trip
function ScoutTM:leakScout(LEAK, frame)
	if self:scoutOn(LEAK.blobId) then
		return
	end
	local best, least = nil, HUGE ---@type table?, number
	for _, scout in ipairs(self.SCOUTS) do
		local x, z = scout:Position()
		if x and self:leakScoutFree(scout) then
			local secs = scout:SecondsFor(Toolbox.DistanceSquared(x, z, LEAK.blobX, LEAK.blobZ))
			if secs < least and self.ai.mapgm:Reachable(scout.UNIT.mtype, x, z, LEAK.blobX, LEAK.blobZ) then
				best, least = scout, secs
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
	self.ai.tactictm:leakGo(LEAK, best, "scout", least, frame)
end

--the scout at x, z on a leak, at every turn, and as soon as it does not flee any more: a MOVE in front of the blob, or of
--where it was last if it is lost (leakFront), at its sight less LINE_MOVE, that a blob that stands may move before the next
--MOVE (linePlace); one that goes on comes closer by its road of a turn, and the MOVE is given again at every turn. Farther
--where that is within the reach of an enemy in sight (pastReach). It stops where no enemy tower may fire at it (outOfTowers)
function ScoutTM:scoutLeak(scout, x, z, frame)
	if scout.FLIGHT.on then
		return
	end
	local blobX, blobZ = scout.leak.blobX, scout.leak.blobZ
	local wayX, wayZ, speed = self:leakFront(scout.leak, x, z)
	local closer = math.min(MilitaryTM.LINE_MOVE, speed * Schedule.STEP / Toolbox.SECOND)
	local far = math.max(0, (scout.UNIT.sightDistance or 0) - MilitaryTM.LINE_MOVE + closer)
	far = self:pastReach(blobX, blobZ, wayX, wayZ, far)
	local toX, toZ = self:outOfTowers(scout.UNIT, x, z, blobX + far * wayX, blobZ + far * wayZ)
	self.ai.militarytm:linePlace(scout, toX, toZ, frame, speed > 0)
end

--the way from the middle of the leak to the place of its scout at x, z, of length 1: where its blob goes, or the closest of
--its units if they are not all of the blob (inside); the side of the scout with one that stands or is lost. From another
--side an eighth of a turn at a time: it goes around them, not through. And how fast they go, in elmos a second
function ScoutTM:leakFront(LEAK, x, z)
	local enemyam, distance = self.ai.enemyam, Toolbox.Distance(x, z, LEAK.blobX, LEAK.blobZ)
	local sideX, sideZ = 0, 0 ---@type number, number
	if distance > 0 then
		sideX, sideZ = (x - LEAK.blobX) / distance, (z - LEAK.blobZ) / distance
	end
	local GROUP = nil ---@type table?
	if LEAK.inside then
		GROUP = enemyam:ClosestOf(LEAK.IDS, LEAK.idCount, LEAK.blobX, LEAK.blobZ)
	else
		GROUP = enemyam:BlobByID(LEAK.blobId)
	end
	local speed = GROUP and Toolbox.Distance(GROUP.VELOCITY.x, GROUP.VELOCITY.z, 0, 0) or 0
	if not GROUP or speed <= 0 then
		return sideX, sideZ, 0
	end
	local wayX, wayZ = GROUP.VELOCITY.x / speed, GROUP.VELOCITY.z / speed
	if distance <= 0 or sideX * wayX + sideZ * wayZ >= EIGHTH then
		return wayX, wayZ, speed
	end
	local turn = sideX * wayZ >= sideZ * wayX and EIGHTH or -EIGHTH
	return sideX * EIGHTH - sideZ * turn, sideX * turn + sideZ * EIGHTH, speed
end

--the last point of the straight way of a scout of type UNIT from x, z to toX, toZ before an enemy tower may fire at it
--(EnemyAM:TowerMayCover), looked at every half cell. Who starts where one may leaves it, on its way or, if that never does, to clearOfTowers
function ScoutTM:outOfTowers(UNIT, x, z, toX, toZ)
	local enemyam = self.ai.enemyam
	local steps = math.max(1, math.ceil(Toolbox.Distance(x, z, toX, toZ) / self.ai.gridgm.gridSizeHalf))
	local out, lastX, lastZ = false, nil, nil ---@type boolean, number?, number?
	for s = 0, steps do
		local px, pz = x + (toX - x) * s / steps, z + (toZ - z) * s / steps
		if not enemyam:TowerMayCover(px, pz, UNIT) then
			out, lastX, lastZ = true, px, pz
		elseif out then
			break
		end
	end
	if lastX and lastZ then
		return lastX, lastZ
	end
	return self.ai.militarytm:clearOfTowers(x, z)
end
