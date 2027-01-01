--the heavy towers of the ground (order 96, pandaro). Methods of StaticTM (static_tm.lua). One heavy at a time for the
--team, of level 1 and 2 together: while one of ours is started and not finished (HEAVY), or a builder goes to make one,
--no other is voted (heavyBlocked). The others wait for nobody. Lines bigtower start, done, dead, of the heavy; resume, of
--every tower left under way that a builder takes up again (BuildersTM:resumeTower).
--For the balance of the vote (static_vote.lua) a tower is big by what it costs its builder (towerNeed)

local BIG_NEED = 2 --builders that make a tower big
StaticTM.BIG_NEED = BIG_NEED --for the vote (static_vote.lua)
--the income holds a heavy tower, of the ground or of the air, if the metal income is at least this part of its metal cost
--over its level (order 96, pandaro): an armhlt of 440 asks 17.6, an armcir of 750 30. The others do not ask it
local HEAVY_INCOME = 1 / 25 --@tune 0.02 0.1

local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetGameFrame = Spring.GetGameFrame

--the builders that the tower defID needs: its metal cost over the one of the cheapest tower of the ground of the builder
--(byCost), rounded, one of level 2 at least BIG_NEED; 0 if it is not a tower of the ground (Toolbox.GuardRange)
function StaticTM:towerNeed(builder, defID)
	local UNIT = defID and self.ai.armygm.DEFS[defID] ---@type table?
	if not UNIT or not StaticTM.IsTower(UNIT) or Toolbox.GuardRange(UNIT) <= 0 then
		return 0
	end
	local cheapest = self:byCost(builder.UNIT, "G")[1]
	local cost = cheapest and self.ai.armygm.DEFS[cheapest].metalCost or 0
	local need = cost > 0 and math.floor(UNIT.metalCost / cost + 0.5) or 0
	return (UNIT.techLevel or 1) >= 2 and math.max(need, BIG_NEED) or need
end

function StaticTM:held(UNIT) --the income holds the heavy tower (HEAVY_INCOME)
	return self.ai.economytm:Now("metal", "income") >= UNIT.metalCost * HEAVY_INCOME / (UNIT.techLevel or 1)
end

--the metal income over the one that a heavy tower asks (held), 1 at most: for shadowVote
function StaticTM:incomePart(UNIT)
	local asked = UNIT.metalCost * HEAVY_INCOME / (UNIT.techLevel or 1)
	return math.min(1, self.ai.economytm:Now("metal", "income") / asked)
end

function StaticTM:heavyBlocked() --a heavy tower of ours is started, or a builder of ours goes to make one: no other
	if self.HEAVY then
		return true
	end
	for _, other in ipairs(self.ai.builderstm.LIST) do
		if other.job == "defence" and not other.buildingID and self:classOf(other.defID) == "heavy" then
			return true
		end
	end
	return false
end

function StaticTM:bigStarted(builder, unitID) --a building of ours started by the builder: if it is a heavy tower, it is the one
	if builder.job ~= "defence" or self.HEAVY or self:classOf(builder.defID) ~= "heavy" then
		return
	end
	self.HEAVY = { id = unitID, defID = builder.defID }
	local text = "def=%s need=%d"
	text = string.format(text, self.ai.armygm.DEFS[builder.defID].name, self:towerNeed(builder, builder.defID))
	self:bigLine("start", unitID, text)
end

function StaticTM:bigOver(unitID, how) --the heavy tower finished (done) or dead: over, a line with its progress and who worked on it
	local HEAVY = self.HEAVY
	if not HEAVY or HEAVY.id ~= unitID then
		return
	end
	local _, progress = spGetUnitIsBeingBuilt(unitID)
	local workers = 0
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		workers = workers + (builder.buildingID == unitID and 1 or 0)
	end
	self:bigLine(how, unitID, string.format("progress=%.2f workers=%d", how == "done" and 1 or progress or 0, workers))
	self.HEAVY = nil
end

--"[SGO bb] <frame> <team> bigtower event=start tower=5012 def=armhlt need=5" in the black box
function StaticTM:bigLine(event, unitID, text)
	if DebugGM.BLACKBOX then
		local line = string.format("event=%s tower=%d %s", event, unitID, text)
		DebugGM.BB(spGetGameFrame(), self.teamId, "bigtower", line)
	end
end
