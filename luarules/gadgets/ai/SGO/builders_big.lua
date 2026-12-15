--the big tower (order 40). Methods of BuildersTM (builders_tm.lua). A tower of the ground needs builders: its metal
--cost over the one of the cheapest tower of the ground of the same builder (CompositionTM:byCost), rounded. Big: it
--needs at least 2. One at a time for the team: while one of ours is started and not finished, or a builder goes to make
--one, no other is ordered (bigBlocked). Lines bigtower start, done, dead. Who helps it: the group of the towers (order
--46, builders_group.lua; the help tower by tower, bigTurn, is gone)

local BIG_NEED = 2 --builders that make a tower big
BuildersTM.BIG_NEED = BIG_NEED --for the nucleus of the vote (builders_vote.lua)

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

--"[SGO] bigtower team=1 frame=9000 event=start def=armhlt need=5" in the black box
function BuildersTM:bigLine(event, text)
	if DebugGM.BLACKBOX then
		local id = self.BIG and self.BIG.id or 0
		DebugGM.BB(spGetGameFrame(), self.teamId, "bigtower", string.format("event=%s tower=%d %s", event, id, text))
	end
end
