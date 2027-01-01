--whether an extractor is left for a builder (order 152, pandaro), a method of PlacementTM: for its priority
--(management_priority.lua)

---@type table<string, boolean> the jobs of a builder that goes to an extractor, or makes it (BuildersB.job)
local MEX_JOBS = { mex = true, mex2 = true, seemex = true, reclaimmex = true }
local FACING = PlacesGM.FACING

local spGetUnitPosition = Spring.GetUnitPosition
local spTestBuildOrder = Spring.TestBuildOrder

local function takes(defID, spot) --the engine takes the extractor defID on the spot
	return spTestBuildOrder(defID, spot.x, spot.y, spot.z, FACING) ~= 0
end

--one of ours that the builder at x, z may upgrade to defID, as Mex2 looks for it
local function upgradeLeft(self, builder, defID, x, z)
	local buildingstm, OURS = self.ai.buildingstm, self.SPOT_LIST
	for n = 1, buildingstm:Upgrades(defID, builder.UNIT, x, z, OURS) do
		if takes(defID, buildingstm.SPOTS[OURS[n]]) and self:safeSpot(builder, x, z, OURS[n]) then
			return true
		end
	end
	return false
end

--the builder goes to an extractor already, or there is one that it may take now, by the questions of when it takes one:
--of level 1 those of nextMex (an empty spot: mayMex), of level 2 those of Mex2 (one of ours to upgrade, or an empty
--spot that the engine takes). Nothing is promised, and the first one found ends the search: no list of the empty ones
--is made, as it is asked at every turn
function PlacementTM:MexLeft(builder)
	if MEX_JOBS[builder.job] then
		return true
	end
	local x, _, z = spGetUnitPosition(builder.id)
	local advanced = LotsGM.IsAdvanced(builder.UNIT)
	local defID = advanced and self.ai.builderstm:DefOf(builder, "mex2")
	if not x or advanced and not defID then
		return false
	elseif defID and upgradeLeft(self, builder, defID, x, z) then
		return true
	end
	local buildingstm = self.ai.buildingstm
	for k, spot in ipairs(buildingstm.SPOTS) do
		local empty = buildingstm.SPOT_STATE[k] == 0 and (not defID or takes(defID, spot))
		if empty and self:mayMex(builder, x, z, k) then
			return true
		end
	end
	return false
end
