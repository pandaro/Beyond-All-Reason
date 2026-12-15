--the big tower (order 40, pandaro: every builder that can get to a big tower goes to finish it, the commander too if it
--is at the front). Methods of BuildersTM (builders_tm.lua). A tower of the ground needs builders: its metal cost over the
--one of the cheapest tower of the ground of the same builder (CompositionTM:byCost), rounded; who started it counts. Big:
--it needs at least 2. One at a time for the team: while one of ours is started and not finished, or a builder goes to
--make one, no other is ordered (bigBlocked). Once it is started (UnitCreated), at every turn (bigTurn): first every
--builder with nothing to do (waiting, or helping) goes, even past the need; then, while they are fewer than the need, the
--ones with a job not started yet (on their way), the closest first. Not the eco builders, the advanced ones, the ones that
--fled (home: the flight stays), the ones of the opening, the commander only if it is closer to the tower than to the middle of the base. One goes
--if it reaches it and its walk is shorter than the time left to finish it with who works on it now. It helps (Assist)
--until the tower is finished or dead (freeBound); the recheck of the help does not take it away (helping false)

local BIG_NEED = 2 --builders that make a tower big
BuildersTM.BIG_NEED = BIG_NEED --for the nucleus of the vote (builders_vote.lua)

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetGameFrame = Spring.GetGameFrame

--the builders that the tower defID needs, by the cheapest tower of the ground of the builder (rounded); 0 if it is not
--a tower of the ground it makes
function BuildersTM:towerNeed(builder, defID)
	local UNIT = defID and self.ai.armygm.DEFS[defID] ---@type table?
	local compositiontm = self.ai.compositiontm ---@type table?
	if not UNIT or not compositiontm or not PlacementTM.IsTower(UNIT) or (UNIT.RANGE.G or 0) <= 0 then
		return 0
	end
	local cheapest = compositiontm:byCost(builder.UNIT, "G").ALL[1]
	local cost = cheapest and self.ai.armygm.DEFS[cheapest].metalCost or 0
	return cost > 0 and math.floor(UNIT.metalCost / cost + 0.5) or 0
end

--defID is a big tower for the builder and one of ours is started, or a builder of ours goes to make one: no other
function BuildersTM:bigBlocked(builder, defID)
	if self:towerNeed(builder, defID) < BIG_NEED then
		return false
	elseif self.BIG then
		return true
	end
	for _, other in ipairs(self.LIST) do
		if other.job == "defence" and not other.buildingID and self:towerNeed(other, other.defID) >= BIG_NEED then
			return true
		end
	end
	return false
end

--a building of ours started by the builder: if it is a big tower, it is the one (a line start)
function BuildersTM:bigStarted(builder, unitID)
	local need = builder.job == "defence" and not self.BIG and self:towerNeed(builder, builder.defID) or 0
	if need < BIG_NEED then
		return
	end
	self.BIG = { id = unitID, need = need, defID = builder.defID }
	self:bigLine("start", string.format("def=%s need=%d", self.ai.armygm.DEFS[builder.defID].name, need))
end

--the big tower finished (done) or dead: over, a line with its progress and who worked on it
function BuildersTM:bigOver(unitID, how)
	local BIG = self.BIG
	if not BIG or BIG.id ~= unitID then
		return
	end
	local _, progress = spGetUnitIsBeingBuilt(unitID)
	local workers = 0
	for _, builder in ipairs(self.LIST) do
		workers = workers + (builder.buildingID == unitID and 1 or 0)
	end
	self:bigLine(how, string.format("progress=%.2f workers=%d", how == "done" and 1 or progress or 0, workers))
	self.BIG = nil
end

--the seconds left to finish the big tower with the builders of ours on it now; huge without any
function BuildersTM:bigLeft(unitID, UNIT)
	local speed = 0
	for _, builder in ipairs(self.LIST) do
		speed = speed + (builder.buildingID == unitID and builder.UNIT.buildSpeed or 0)
	end
	local _, progress = spGetUnitIsBeingBuilt(unitID)
	return speed > 0 and (1 - (progress or 0)) * UNIT.buildTime / speed or math.huge
end

--the distance of the builder to the tower at x, z if it may go: not eco, advanced, fled; the commander only closer to it
--than to the middle of the base; it reaches it and its walk is shorter than left seconds. nil if not
function BuildersTM:bigReach(builder, x, z, left)
	if
		not builder.ready
		or builder.home
		or builder.opening
		or self:limitOf(builder) == "eco"
		or TacticTM.IsAdvanced(builder.UNIT)
	then
		return nil
	end
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	if not builderX then
		return nil
	end
	local distance = math.sqrt((x - builderX) ^ 2 + (z - builderZ) ^ 2)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if builder.isCommander and baseX and (builderX - baseX) ^ 2 + (builderZ - baseZ) ^ 2 <= distance * distance then
		return nil
	end
	local speed = builder.UNIT.speed or 0
	if speed <= 0 or distance / speed >= left then
		return nil
	end
	return self.ai.mapgm:Reachable(builder.UNIT.mtype, builderX, builderZ, x, z) and distance or nil
end

function BuildersTM:bigJoin(builder, unitID, distance) --the builder goes to help the big tower: a line join
	self:release(builder)
	builder:Assist(unitID, false)
	builder.need, builder.waiting = "bigtower", false
	self:bigLine("join", string.format("unit=%d distance=%d", builder.id, distance))
end

--the turn of the big tower: who has nothing to do goes; then the ones on their way, the closest first, to the need
function BuildersTM:bigTurn()
	local BIG = self.BIG
	if not BIG then
		return
	end
	local CARD = self.ai.alliesam:Unit(BIG.id) ---@type table?
	if not CARD or CARD.dead or CARD.finished then --its event lost: over without a line
		self.BIG = nil
		return
	elseif not CARD.x then
		return
	end
	local unitID, x, z = BIG.id, CARD.x, CARD.z
	local left = self:bigLeft(unitID, CARD.UNIT)
	local count = 0
	for _, builder in ipairs(self.LIST) do
		if builder.buildingID == unitID then
			builder.helping = false --a help of before: the recheck no longer takes it away
			count = count + 1
		elseif builder.waiting or builder.job == "assist" then
			local distance = self:bigReach(builder, x, z, left)
			if distance then
				self:bigJoin(builder, unitID, distance)
				count = count + 1
			end
		end
	end
	while count < BIG.need do
		local best, least = nil, math.huge ---@type table?, number
		for _, builder in ipairs(self.LIST) do
			local onWay = builder.job
				and builder.job ~= "assist"
				and builder.job ~= "reclaim"
				and not builder.buildingID
			local distance = onWay and self:bigReach(builder, x, z, left)
			if distance and distance < least then
				best, least = builder, distance
			end
		end
		if not best then
			return
		end
		self:bigJoin(best, unitID, least)
		count = count + 1
	end
end

--"[SGO] bigtower team=1 frame=9000 event=start def=armhlt need=5" in the black box
function BuildersTM:bigLine(event, text)
	if DebugGM.BLACKBOX then
		local id = self.BIG and self.BIG.id or 0
		DebugGM.BB(spGetGameFrame(), self.teamId, "bigtower", string.format("event=%s tower=%d %s", event, id, text))
	end
end
