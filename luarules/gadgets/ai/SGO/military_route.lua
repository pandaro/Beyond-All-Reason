--the road of a squad of MilitaryTM, and the fights along it. The need of an attack is the highest of the need at its
--target and the needs of the fights along its road: at every point of the road (the turns of the path of PathGM, and
--a point every ROUTE_STEP elmos between them) with a blob of the enemy in its fight (within ENGAGE_RADIUS, seen or as
--dots of the radar), the force with which the estimate there is ENTER (military_engage.lua). So a weak target behind a
--strong blob needs the force of the strong blob. The needs of a squad are kept for NEEDS_FRAMES while it stays within
--REACHED of where they were measured: the inputs of TacticTM ask them at every frame. A squad that joins an attack
--needs at the target only what the attack lacks, but all the need of its road

--TEMPORARY: the numbers of the road
local ROUTE_STEP = 400 --@tune 200 800 elmos between two points of a road where the fight is estimated
local NEEDS_FRAMES = 30 --frames the needs of a squad are kept (a cost, not a choice)

local mathSqrt = math.sqrt
local mathMax = math.max
local mathCeil = math.ceil

local KINDS = { "STATIC", "G", "A", "S" } --of BlobsAM

--the points of the road from x, z to toX, toZ (PathGM, the turns only), at every turn and every ROUTE_STEP elmos
--between them, the last at toX, toZ: in ROUTE as x, z in a row, used again. How many; 0 without a path
function MilitaryTM:RoutePoints(mtype, x, z, toX, toZ)
	local PATH, ROUTE = self.PATH, self.ROUTE
	local count = self.ai.pathgm:Path(mtype, self.ai.allyId, x, z, toX, toZ, PATH, nil, true)
	local n, lastX, lastZ = 0, x, z ---@type integer, number, number
	for k = 1, count do
		local pointX = PATH[2 * k - 1] --[[@as number]]
		local pointZ = PATH[2 * k] --[[@as number]]
		local length = mathSqrt((pointX - lastX) ^ 2 + (pointZ - lastZ) ^ 2)
		local steps = mathMax(1, mathCeil(length / ROUTE_STEP))
		for s = 1, steps do
			n = n + 1
			ROUTE[2 * n - 1] = lastX + (pointX - lastX) * s / steps
			ROUTE[2 * n] = lastZ + (pointZ - lastZ) * s / steps
		end
		lastX, lastZ = pointX, pointZ
	end
	for k = #ROUTE, 2 * n + 1, -1 do
		ROUTE[k] = nil
	end
	return n
end

--a blob of the enemy but BUT is in the fight at x, z (military_engage.lua: within ENGAGE_RADIUS and its radius)
function MilitaryTM:blobInFight(x, z, BUT)
	local blobsam = self.ai.blobsam
	for _, kind in ipairs(KINDS) do
		for _, BLOB in ipairs(blobsam:Blobs(kind)) do
			if BLOB ~= BUT and self:inFight(BLOB, x, z) then
				return true
			end
		end
	end
	return false
end

--the highest need of the fights at the first count points of ROUTE with a blob in them but the target (its fight is
--counted at the target); 0 if none
function MilitaryTM:routeNeed(SQUAD, TARGET, count)
	local ROUTE, need = self.ROUTE, 0
	for n = 1, count do
		local x, z = ROUTE[2 * n - 1], ROUTE[2 * n]
		if self:blobInFight(x, z, TARGET) then
			self:Estimate(SQUAD, x, z, nil)
			need = mathMax(need, self:NeedOfFight(SQUAD))
		end
	end
	return need
end

--the needs of the squad kept are still good for it at x, z: else they are forgotten
function MilitaryTM:keptNeeds(SQUAD, x, z)
	local frame = Spring.GetGameFrame()
	local near = self:distanceSquared(x, z, SQUAD.needsX, SQUAD.needsZ) <= MilitaryTM.REACHED * MilitaryTM.REACHED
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
