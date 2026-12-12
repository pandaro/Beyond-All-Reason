--the road of a squad of MilitaryTM, and the fights along it. The need of an attack is the highest of the need at its
--target and the needs of the fights along its road: at every point of the road (the turns of the path of PathGM, and
--a point every ROUTE_STEP elmos between them) with a blob of the enemy in its fight (within the circle of the squad,
--seen or as dots of the radar), the force with which the estimate there is ENTER (military_engage.lua). So a weak target behind a
--strong blob needs the force of the strong blob. The needs of a squad are kept for NEEDS_FRAMES while it stays within
--REACHED of where they were measured: the inputs of TacticTM ask them at every frame. A squad that joins an attack
--needs at the target only what the attack lacks, but all the need of its road.
--On the way (the missions that avoid: attack), every AVOID_FRAMES the rest of the road is looked at: a point of it with
--a blob of the enemy within AVOID_RADIUS, but the target and the blobs in its fight, where the estimate is under EXIT
--is a bad contact. The squad does not go there: it takes a road where every step into a cell within AVOID_RADIUS of
--those blobs costs AVOID_COST more (PathGM with COSTS: the blobs, which the estimate counts, not ThreatAM, which does not
--know their health), as steps, if that road has no bad contact; else it waits at a safe place (RetreatPoint, but where
--it is instead of the rally point) for its force to be enough (joins, military_squads.lua), and goes on once its road
--has no bad contact; after WAIT_FRAMES it gives up (timeout)

--TEMPORARY: the numbers of the road
local ROUTE_STEP = 400 --@tune 200 800 elmos between two points of a road where the fight is estimated
local NEEDS_FRAMES = 30 --frames the needs of a squad are kept (a cost, not a choice)
local AVOID_RADIUS = 800 --@tune 400 1600 elmos from a point of the road within which a blob is a contact on the way
local AVOID_FRAMES = 90 --@tune 45 180 frames between two looks at the road of a squad on its way
local AVOID_COST = 60 --@tune 24 240 added to a step into a cell near a bad contact (a straight step is 12)
local WAIT_FRAMES = 1800 --@tune 900 3600 frames a squad waits for its force to be enough before it gives up
MilitaryTM.AVOID_RADIUS = AVOID_RADIUS
local MEMO_KEY = 65536 --x times this plus z: the hash of a point of a road (an elmo of x is more than a map of z)

local mathMax = math.max
local mathCeil = math.ceil

--the blobs of BlobsAM on a road: not the planes, which go anywhere (the engagement and the antiair answer them)
local KINDS = { "STATIC", "G", "S" }

--the points of the road from x, z to toX, toZ (PathGM, the turns only), at every turn and every ROUTE_STEP elmos
--between them, the last at toX, toZ: in ROUTE as x, z in a row, used again. How many; 0 without a path
function MilitaryTM:RoutePoints(mtype, x, z, toX, toZ)
	local count = self.ai.pathgm:Path(mtype, self.ai.allyId, x, z, toX, toZ, self.PATH, nil, true)
	return self:routeOf(x, z, self.PATH, 1, count)
end

--the points of the road from x, z along the waypoints first to last of PATH (x, z in a row), as RoutePoints
function MilitaryTM:routeOf(x, z, PATH, first, last)
	local ROUTE = self.ROUTE
	local n, lastX, lastZ = 0, x, z ---@type integer, number, number
	for k = first, last do
		local pointX = PATH[2 * k - 1] --[[@as number]]
		local pointZ = PATH[2 * k] --[[@as number]]
		local length = Toolbox.Distance(pointX, pointZ, lastX, lastZ)
		local steps = mathMax(1, mathCeil(length / ROUTE_STEP))
		for s = 1, steps do
			n = n + 1
			ROUTE[2 * n - 1] = lastX + (pointX - lastX) * s / steps
			ROUTE[2 * n] = lastZ + (pointZ - lastZ) * s / steps
		end
		lastX, lastZ = pointX, pointZ
	end
	Toolbox.ClearTail(ROUTE, 2 * n)
	return n
end

--a blob of the enemy on the ground or at sea but BUT is in the fight at x, z (military_engage.lua: within circle and
--its radius)
function MilitaryTM:blobInFight(x, z, BUT, circle)
	local blobsam = self.ai.blobsam
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			if BLOB ~= BUT and self:inFight(BLOB, x, z, circle) then
				return true
			end
		end
	end
	return false
end

--the highest need of the fights at the first count points of ROUTE with a blob in them but the target (its fight is
--counted at the target); 0 if none
function MilitaryTM:routeNeed(SQUAD, TARGET, count)
	local ROUTE, need, frame, circle = self.ROUTE, 0, Spring.GetGameFrame(), self:Circle(SQUAD)
	for n = 1, count do
		local x, z = ROUTE[2 * n - 1], ROUTE[2 * n]
		if self:blobInFight(x, z, TARGET, circle) then
			need = mathMax(need, self:roadPointNeed(SQUAD, x, z, frame))
		end
	end
	return need
end

--the need of the fight of the squad at a point of a road (Estimate with no target, NeedOfFight), kept for the frame
--(the one now) while its force is the same: the roads to several targets from where the squad is go through the same
--points. The key is a hash of the point, which is checked: another point with the same key is not kept
function MilitaryTM:roadPointNeed(SQUAD, x, z, frame)
	local MEMO = SQUAD.ROAD_MEMO
	if MEMO.frame ~= frame or MEMO.force ~= SQUAD.force then
		for key in pairs(MEMO.AT) do
			MEMO.AT[key] = nil
		end
		MEMO.frame, MEMO.force, MEMO.count = frame, SQUAD.force, 0
	end
	local key = x * MEMO_KEY + z
	local n = MEMO.AT[key]
	if n and MEMO.X[n] == x and MEMO.Z[n] == z then
		return MEMO.NEED[n]
	end
	self:Estimate(SQUAD, x, z, nil)
	local need = self:NeedOfFight(SQUAD)
	if not n then
		n = MEMO.count + 1
		MEMO.count, MEMO.AT[key] = n, n
		MEMO.X[n], MEMO.Z[n], MEMO.NEED[n] = x, z, need
	end
	return need
end

--the needs of the squad kept are still good for it at x, z: else they are forgotten
function MilitaryTM:keptNeeds(SQUAD, x, z)
	local frame = Spring.GetGameFrame()
	local near = Toolbox.DistanceSquared(x, z, SQUAD.needsX, SQUAD.needsZ) <= MilitaryTM.REACHED * MilitaryTM.REACHED
	if frame - SQUAD.needsFrame < NEEDS_FRAMES and near then
		return
	end
	SQUAD.needsFrame, SQUAD.needsX, SQUAD.needsZ = frame, x, z
	local NEEDS, ROADS, TARGETS = SQUAD.NEEDS, SQUAD.ROADS, SQUAD.TARGETS
	for id in pairs(TARGETS) do
		NEEDS[id], ROADS[id], TARGETS[id] = nil, nil, nil
	end
end

--the force (metal) that a squad like this one needs at the blob alone: the one with which the estimate of the fight
--at the blob is ENTER (MilitaryTM:Estimate, NeedOfFight). Kept in SQUAD.TARGETS if x, z are given (keptNeeds)
function MilitaryTM:targetNeed(SQUAD, BLOB, x, z)
	local TARGETS = SQUAD.TARGETS
	if x then
		self:keptNeeds(SQUAD, x, z)
		local need = TARGETS[BLOB.id]
		if need then
			return need
		end
	end
	self:Estimate(SQUAD, BLOB.POS.x, BLOB.POS.z, BLOB)
	local need = self:NeedOfFight(SQUAD)
	if x then
		TARGETS[BLOB.id] = need
	end
	return need
end

--the force that the squad at x, z needs to attack the blob: the highest of the need at the blob and along the road to
--it (routeNeed); and the need of the road alone. Kept in SQUAD.NEEDS and SQUAD.ROADS (keptNeeds)
function MilitaryTM:blobNeed(SQUAD, BLOB, x, z)
	local NEEDS, ROADS = SQUAD.NEEDS, SQUAD.ROADS
	local need = self:targetNeed(SQUAD, BLOB, x, z)
	if NEEDS[BLOB.id] then
		return NEEDS[BLOB.id], ROADS[BLOB.id]
	end
	local road = 0
	if need < math.huge then
		road = self:routeNeed(SQUAD, BLOB, self:RoutePoints(SQUAD.mtype, x, z, BLOB.POS.x, BLOB.POS.z))
		need = mathMax(need, road)
	end
	NEEDS[BLOB.id], ROADS[BLOB.id] = need, road
	return need, road
end

-- on the way

--the first count points of ROUTE but those in the fight at the goal (of the target): one with a blob of the enemy
--within AVOID_RADIUS where the estimate of the squad is under EXIT. Its x, z; nil if none
function MilitaryTM:badContact(SQUAD, count)
	local GOAL, blobsam = SQUAD.GOAL, self.ai.blobsam
	local ROUTE, circle = self.ROUTE, self:Circle(SQUAD)
	local goal = circle * circle
	for n = 1, count do
		local x, z = ROUTE[2 * n - 1], ROUTE[2 * n]
		if
			Toolbox.DistanceSquared(x, z, GOAL.x, GOAL.z) > goal and self:blobWithin(blobsam, x, z, self.AVOID_RADIUS)
		then
			if self:Estimate(SQUAD, x, z, nil) < self.EXIT then
				return x, z
			end
		end
	end
	return nil
end

--a blob of the enemy within reach of x, z, its radius too
function MilitaryTM:blobWithin(blobsam, x, z, reach)
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			local far = reach + BLOB.radius
			if Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z) <= far * far then
				return true
			end
		end
	end
	return false
end

--the costs of a road that avoids the bad contacts of the first count points of ROUTE: AVOID_COST in the cells within
--AVOID_RADIUS of the blobs near them (not in the fight at the goal); a layer of GridGM, used again
function MilitaryTM:avoidCosts(SQUAD, count)
	local gridgm, blobsam = self.ai.gridgm, self.ai.blobsam
	local COSTS = self.AVOID_COSTS or gridgm:NewDense(0)
	self.AVOID_COSTS = COSTS
	COSTS:Clear()
	local GOAL, ROUTE, CELLS = SQUAD.GOAL, self.ROUTE, self.AVOID_CELLS
	local circle = self:Circle(SQUAD)
	local goal = circle * circle
	for n = 1, count do
		local x, z = ROUTE[2 * n - 1], ROUTE[2 * n]
		if
			Toolbox.DistanceSquared(x, z, GOAL.x, GOAL.z) > goal and self:blobWithin(blobsam, x, z, self.AVOID_RADIUS)
		then
			if self:Estimate(SQUAD, x, z, nil) < self.EXIT then
				for _, kind in ipairs(KINDS) do
					for _, BLOB in ipairs(blobsam:Blobs(kind)) do
						local far = self.AVOID_RADIUS + BLOB.radius
						if Toolbox.DistanceSquared(x, z, BLOB.POS.x, BLOB.POS.z) <= far * far then
							local X, Z = gridgm:RawPosToGrid(BLOB.POS.x, 0, BLOB.POS.z)
							for k = 1, gridgm:AreaCells(X, Z, gridgm:RangeInCells(far), CELLS) do
								COSTS:Set(CELLS[k], AVOID_COST)
							end
						end
					end
				end
			end
		end
	end
	return COSTS
end

--the squad on its way to the goal of an attack, at its turn every AVOID_FRAMES: a bad contact on the rest of its road
--makes it take a road that avoids it, or wait (true: it had an order, or waits). The rest of its road: the steps left,
--on a road that avoids; else the path to the goal
function MilitaryTM:TurnOnTheRoad(SQUAD, frame)
	if not SQUAD.MISSION.avoids or SQUAD.arrived then
		return false
	end
	if frame - SQUAD.avoidFrame < AVOID_FRAMES then
		return SQUAD.waiting ~= false
	end
	SQUAD.avoidFrame = frame
	local GOAL, x, z = SQUAD.GOAL, SQUAD.centreX, SQUAD.centreZ
	local count ---@type integer
	if SQUAD.phase == "steps" and SQUAD.avoiding then
		count = self:routeOf(x, z, SQUAD.STEPS, SQUAD.step, SQUAD.steps + 1)
	else
		count = self:RoutePoints(SQUAD.mtype, x, z, GOAL.x, GOAL.z)
	end
	if not self:badContact(SQUAD, count) then
		if SQUAD.waiting then --its force is enough now: on
			SQUAD.waiting = false
			MilitaryMove.Go(self.squadstm, SQUAD, x, z)
			return true
		end
		return false
	end
	local COSTS = self:avoidCosts(SQUAD, count)
	local STEPS = SQUAD.STEPS
	local steps = self.ai.pathgm:Path(SQUAD.mtype, self.ai.allyId, x, z, GOAL.x, GOAL.z, STEPS, COSTS, true)
	if steps >= 2 and not self:badContact(SQUAD, self:routeOf(x, z, STEPS, 1, steps)) then
		self:avoid(SQUAD, x, z, steps)
		return true
	end
	if SQUAD.waiting then
		if frame - SQUAD.waiting >= WAIT_FRAMES then
			self:endMission(SQUAD, "timeout", frame)
			self:afterMission(SQUAD)
		end
		return true
	end
	self:wait(SQUAD, frame)
	return true
end

--along the road that avoids, of count waypoints in STEPS, as steps (squads_move.lua)
function MilitaryTM:avoid(SQUAD, x, z, count)
	SQUAD.waiting, SQUAD.avoiding = false, true
	self.counts.avoided = self.counts.avoided + 1
	SQUAD.LOG.TRIP.avoided = SQUAD.LOG.TRIP.avoided + 1
	MilitaryMove.Steps(self.squadstm, SQUAD, x, z, count)
end

--it waits for its force to be enough, MOVE to a safe place: the retreat point (RetreatPoint) but the rally point, where
--it is instead
function MilitaryTM:wait(SQUAD, frame)
	self:Estimate(SQUAD, SQUAD.centreX, SQUAD.centreZ, nil) --the fight that RetreatPoint is out of
	local x, z, kind = self:RetreatPoint(SQUAD)
	if kind == "rally" then
		x, z = SQUAD.centreX, SQUAD.centreZ
	end
	SQUAD.waiting, SQUAD.waitX, SQUAD.waitZ, SQUAD.phase, SQUAD.avoiding = frame, x, z, "wait", false
	self.counts.waited = self.counts.waited + 1
	SQUAD.LOG.TRIP.waited = SQUAD.LOG.TRIP.waited + 1
	self.squadstm:Order(
		SQUAD,
		CMD.MOVE,
		x,
		z,
		self.ai.pathgm:RoadLength(SQUAD.mtype, self.ai.allyId, SQUAD.centreX, SQUAD.centreZ, x, z)
	)
end
