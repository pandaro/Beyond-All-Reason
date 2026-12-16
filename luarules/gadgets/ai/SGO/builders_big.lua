--the big tower (order 40). Methods of BuildersTM (builders_tm.lua). A tower of the ground needs builders: its metal
--cost over the one of the cheapest tower of the ground of the same builder (CompositionTM:byCost), rounded; one of level
--2 at least BIG_NEED (order 48: an advanced builder with only the pop-up laser would find it light). Big: it needs at
--least 2. One at a time for the team and the level (order 48: one of level 1 and one of level 2 may be under way
--together): while one of ours of the level is started and not finished, or a builder goes to make one, no other of it is
--ordered (bigBlocked). Lines bigtower start, done, dead. Who helps it: the group of the towers (order 46,
--builders_group.lua; the help tower by tower, bigTurn, is gone)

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
	local need = cost > 0 and math.floor(UNIT.metalCost / cost + 0.5) or 0
	return (UNIT.techLevel or 1) >= 2 and math.max(need, BIG_NEED) or need
end

local function levelOf(UNIT) --1 or 2, of a tower
	return (UNIT.techLevel or 1) >= 2 and 2 or 1
end

--defID is a big tower for the builder and one of ours of its level is started, or a builder of ours goes to make one:
--no other
function BuildersTM:bigBlocked(builder, defID)
	if self:towerNeed(builder, defID) < BIG_NEED then
		return false
	end
	local DEFS = self.ai.armygm.DEFS
	local level = levelOf(DEFS[defID])
	if self.BIG[level] then
		return true
	end
	for _, other in ipairs(self.LIST) do
		local going = other.job == "defence" and not other.buildingID and levelOf(DEFS[other.defID]) == level
		if going and self:towerNeed(other, other.defID) >= BIG_NEED then
			return true
		end
	end
	return false
end

--a building of ours started by the builder: if it is a big tower, it is the one of its level (a line start)
function BuildersTM:bigStarted(builder, unitID)
	if builder.job ~= "defence" then
		return
	end
	local level = levelOf(self.ai.armygm.DEFS[builder.defID])
	local need = not self.BIG[level] and self:towerNeed(builder, builder.defID) or 0
	if need < BIG_NEED then
		return
	end
	self.BIG[level] = { id = unitID, need = need, defID = builder.defID }
	self:bigLine("start", unitID, string.format("def=%s need=%d", self.ai.armygm.DEFS[builder.defID].name, need))
end

--the big tower finished (done) or dead: over, a line with its progress and who worked on it
function BuildersTM:bigOver(unitID, how)
	for level = 1, 2 do
		local BIG = self.BIG[level]
		if BIG and BIG.id == unitID then
			local _, progress = spGetUnitIsBeingBuilt(unitID)
			local workers = 0
			for _, builder in ipairs(self.LIST) do
				workers = workers + (builder.buildingID == unitID and 1 or 0)
			end
			local text = string.format("progress=%.2f workers=%d", how == "done" and 1 or progress or 0, workers)
			self:bigLine(how, unitID, text)
			self.BIG[level] = nil
		end
	end
end

--"[SGO] bigtower team=1 frame=9000 event=start tower=5012 def=armhlt need=5" in the black box
function BuildersTM:bigLine(event, unitID, text)
	if DebugGM.BLACKBOX then
		local line = string.format("event=%s tower=%d %s", event, unitID, text)
		DebugGM.BB(spGetGameFrame(), self.teamId, "bigtower", line)
	end
end
