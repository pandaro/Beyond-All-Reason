--the jobs of a static builder (TacticTM:BuilderRole, order 25): what the role support of STAI did (STAI/taskshst.lua,
--self.roles.support), not where it put it: the places are of SGO. Methods of BuildersTM (builders_tm.lua)

--the economy of every job, of STAI: E and M income (EconomyTM:Now, a second) and full (level over storage); not the metal
--stored for the heavy towers (order 34, pandaro)
local RADAR_E_FULL = 0.5 --@tune 0.25 0.75 radar: E full over it
local SPECIAL_E_INCOME = 350 --@tune 200 600 special tower: E income over it
local SPECIAL_M_INCOME = 25 --@tune 15 40 and M income over it
local HEAVY_E_INCOME = 500 --@tune 300 800 heavy tower: E income over it
local HEAVY_M_INCOME = 30 --@tune 15 50 M income over it
local LASER_E_INCOME = 2000 --@tune 1000 3000 heavy laser: E income over it
local LASER_M_INCOME = 50 --@tune 25 80 M income over it
local LASER_E_FULL = 0.5 --@tune 0.25 0.75 E full over it
local AA1_E_FULL = 0.1 --@tune 0.05 0.3 light antiair: E full over it
local AA1_E_INCOME = 500 --@tune 300 800 E income under it
local AA2_E_INCOME = 500 --@tune 300 800 heavy antiair: E income over it
local AA2_M_INCOME = 25 --@tune 15 40 M income over it
local AA2_E_FULL = 0.5 --@tune 0.25 0.75 E full over it
local AA2_M_FULL = 0.1 --@tune 0.05 0.3 M full over it
local FLAK_E_FULL_LOW = 0.1 --@tune 0.05 0.3 flak: E full over it
local FLAK_E_FULL_HIGH = 0.5 --@tune 0.3 0.75 and under it
--the jobs in the order of STAI. As STAI (BuildersBST:ProgressQueue) the list goes round: a free static looks from the job
--after its last one taken, the first it can do; a whole round without one, it helps a tower
local STATIC_JOBS = { "radar", "special", "light", "heavy", "laser", "aa1", "aa2", "flak", "mex" } ---@type string[]
--the towers: the layer and the kind of CompositionTM:TowerOf. Of level 1, so for the heavy laser, the heavy antiair and
--the flak of STAI (of level 2) the dearest of the ground, the dearest of the air and the middle of the air
---@type table<string, string[]>
local TOWER_OF = {
	special = { "G", "middle" },
	light = { "G", "light" },
	heavy = { "G", "heavy" },
	laser = { "G", "dearest" },
	aa1 = { "A", "cheapest" },
	aa2 = { "A", "dearest" },
	flak = { "A", "middle" },
}
local RADAR_KEY = "radar" --the category of ArmyGM of a radar, and its key in the lists of AlliesAM
local ORDER_PLACE = { G = "ground", A = "antiair" } ---@type table<string, string> the layer -> what of OrderPlace

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame

local function full(economytm, resource) --level over storage, 0 without storage
	local storage = economytm:Now(resource, "storage")
	return storage > 0 and economytm:Now(resource, "level") / storage or 0
end

--the economy lets the job be done now (the numbers of STAI, at the top)
function BuildersTM:staticEconomy(job)
	local economytm = self.ai.economytm
	local eIncome, mIncome = economytm:Now("energy", "income"), economytm:Now("metal", "income")
	local eFull, mFull = full(economytm, "energy"), full(economytm, "metal")
	if job == "radar" then
		return eFull > RADAR_E_FULL
	elseif job == "special" then
		return eIncome > SPECIAL_E_INCOME and mIncome > SPECIAL_M_INCOME
	elseif job == "heavy" then
		return eIncome > HEAVY_E_INCOME and mIncome > HEAVY_M_INCOME
	elseif job == "laser" then
		return eIncome > LASER_E_INCOME and mIncome > LASER_M_INCOME and eFull > LASER_E_FULL
	elseif job == "aa1" then
		return eFull > AA1_E_FULL and eIncome < AA1_E_INCOME
	elseif job == "aa2" then
		return eIncome > AA2_E_INCOME and mIncome > AA2_M_INCOME and eFull > AA2_E_FULL and mFull > AA2_M_FULL
	elseif job == "flak" then
		return eFull > FLAK_E_FULL_LOW and eFull < FLAK_E_FULL_HIGH
	end
	return true --light, mex
end

--the job of a static: the first of STATIC_JOBS from the one after its last, that the economy lets it do and that it can
--do; a line staticjob. True if taken
function BuildersTM:staticJob(builder)
	local NEXT = self.STATIC_NEXT
	local start, count = NEXT[builder.id] or 1, #STATIC_JOBS
	for step = 0, count - 1 do
		local n = (start + step - 1) % count + 1
		local job = STATIC_JOBS[n]
		if self:staticEconomy(job) and self:staticTry(builder, job) then
			NEXT[builder.id] = n % count + 1
			builder.need = builder.need or "static:" .. job
			self:staticLine(builder, job)
			return true
		end
	end
	return false
end

function BuildersTM:staticTry(builder, job) --the job done by the builder, true if taken
	if job == "radar" then
		return self:staticRadar(builder)
	elseif job == "mex" then
		return self:tryMex(builder)
	end
	local TOWER = TOWER_OF[job] ---@type string[]
	local compositiontm = self.ai.compositiontm ---@type table?
	local defID = compositiontm and compositiontm:TowerOf(builder.UNIT, TOWER[1], TOWER[2])
	return defID ~= nil and self:staticTower(builder, defID, TOWER[1], job)
end

--a tower defID of the layer: of the ground on the front point by the entry road (entryTower, order 36), else (the air,
--or no front point) on the point of the layer with the best score of PlacementTM (OrderPlace, only a point: not the
--base that OrderPlace gives without one); in a cell of the role outpost within the range of the tower from it
function BuildersTM:staticTower(builder, defID, layer, job)
	if not self:builds(builder, defID) then
		return false
	end
	local placementtm = self.ai.placementtm
	local x, z, pointX, pointZ, cost = nil, nil, nil, nil, nil ---@type number?, number?, number?, number?, number?
	if layer == "G" then
		x, z, pointX, pointZ, cost = self:entryTower(builder, defID)
	end
	if not x then
		local role ---@type string?
		x, z, role = placementtm:OrderPlace(ORDER_PLACE[layer])
		if role ~= "outpost" or not self:mayDefend(builder, defID, x, z) then
			return false
		end
	end
	local range = self.ai.armygm.DEFS[defID].RANGE[layer]
	local key, placeX, placeZ = placementtm:PlaceWithin("outpost", defID, builder, x, z, range, layer)
	if not key then
		return false
	end
	builder:Build("defence", key, defID, placeX, placeZ)
	builder.need = "static:" .. job
	placementtm:Taken()
	if pointX then
		local text = string.format("def=%s point=%d,%d cost=%d", self.ai.armygm.DEFS[defID].name, pointX, pointZ, cost)
		DebugGM.BB(spGetGameFrame(), self.teamId, "front", text)
	end
	return true
end

--the ground tower of a static (order 36, pandaro): on the front point closest to the entry road (the least distance from
--its waypoints), on the side of the enemy as far as the radius of the tower; with no room there (PlacementTM:TowerRoom)
--or where the builder may not defend, the next closest. The entry road: the cheapest road (PathGM) from the enemy of the
--line (BuildingsTM:EnemyOf) to the middle of our base, a cell dearer by the metal of our towers that cover it (CoverAM),
--one search for every tower to place. x, z, the front point and the cost of the road (the costs of its cells); nil
--without a front point or a road
function BuildersTM:entryTower(builder, defID)
	local buildingstm, grid = self.ai.buildingstm, self.ai.gridgm
	local FX, FZ, count = buildingstm:Line()
	local baseX, baseZ = buildingstm:BaseCentre()
	if count == 0 or not baseX then
		return nil
	end
	local enemyX, enemyZ = buildingstm:EnemyOf(baseX, baseZ)
	local COSTS, COVER = self.ENTRY_COSTS or grid:NewDense(0), self.ai.coveram.COVER.G
	local ROAD, TRIED = self.ENTRY_ROAD or {}, self.ENTRY_TRIED or {}
	self.ENTRY_COSTS, self.ENTRY_ROAD, self.ENTRY_TRIED = COSTS, ROAD, TRIED
	for i = 1, COSTS.size do
		COSTS:Set(i, math.floor(COVER:Get(i)))
	end
	local steps = self.ai.pathgm:Path(builder.UNIT.mtype, self.ai.allyId, enemyX, enemyZ, baseX, baseZ, ROAD, COSTS)
	local cost = 0
	for n = 1, steps do
		cost = cost + COSTS:Get(grid:RawPosToIndex(ROAD[2 * n - 1], ROAD[2 * n]) or 1)
	end
	for n = 1, count do
		TRIED[n] = steps == 0
	end
	local apart = self.ai.armygm.DEFS[defID].radius or 0
	for _ = 1, steps > 0 and count or 0 do
		local best, least = 0, math.huge
		for n = 1, count do
			for k = 1, TRIED[n] and 0 or steps do
				local distance = (ROAD[2 * k - 1] - FX[n]) ^ 2 + (ROAD[2 * k] - FZ[n]) ^ 2
				if distance < least then
					best, least = n, distance
				end
			end
		end
		TRIED[best] = true
		local x, z = FX[best], FZ[best]
		local length = math.max(math.sqrt((enemyX - x) ^ 2 + (enemyZ - z) ^ 2), 1)
		local aheadX, aheadZ = x + (enemyX - x) * apart / length, z + (enemyZ - z) * apart / length
		local room = self.ai.placementtm:TowerRoom(defID, "G", aheadX, aheadZ, builder)
		if room and self:mayDefend(builder, defID, aheadX, aheadZ) then
			return aheadX, aheadZ, x, z, cost
		end
	end
end

--a radar of the faction near the extractor of ours closest to the builder that no radar of ours reaches (staticRadar,
--the radar of STAI: by an extractor, far from the other radars), in a cell of the role outpost (tryOutpost); first the
--radar of the push (pushRadar, order 36)
function BuildersTM:staticRadar(builder)
	local defID = self.DEFS.radar
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x or not self:builds(builder, defID) then
		return false
	end
	local reach = self.ai.armygm.DEFS[defID].radarDistance or 0
	local pushX, pushZ = self:pushRadar(defID, reach)
	if pushX and self.ai.mapgm:Reachable(builder.UNIT.mtype, x, z, pushX, pushZ) then
		local taken = self:tryOutpost(builder, "radar", pushX, pushZ)
		if taken and DebugGM.BLACKBOX then
			DebugGM.BB(spGetGameFrame(), self.teamId, "pushradar", string.format("unit=%d x=%d z=%d", builder.id, pushX, pushZ))
		end
		return taken
	end
	local buildingstm, bestX, bestZ, least = self.ai.buildingstm, nil, nil, math.huge ---@type table, number?, number?, number
	for k = 1, buildingstm:SpotCount() do
		local mexX, mexZ = buildingstm:Extractor(k)
		local distance = mexX and (mexX - x) ^ 2 + (mexZ - z) ^ 2 or math.huge
		if distance < least and not self:radarWithin(mexX, mexZ, reach) then
			bestX, bestZ, least = mexX, mexZ, distance
		end
	end
	if not bestX or not self.ai.mapgm:Reachable(builder.UNIT.mtype, x, z, bestX, bestZ) then
		return false
	end
	return self:tryOutpost(builder, "radar", bestX, bestZ)
end

--a radar of ours, built or under way, or one that a builder of ours goes to make, within reach of x, z
--the radar of the push (order 36, pandaro: a spot stays known because a radar covers it): the next spot not known (free,
--neutral, past our side, not known, not covered by a radar of ours, the closest to the middle of the base); the radar
--just behind the line, toward the base by the radius of the radar, on the front point closest to that spot, if from
--there it covers it: its x, z; nil if not
function BuildersTM:pushRadar(defID, reach)
	local buildingstm, placementtm, grid = self.ai.buildingstm, self.ai.placementtm, self.ai.gridgm
	local baseX, baseZ = buildingstm:BaseCentre()
	if not baseX then
		return nil
	end
	local bestX, bestZ, least = nil, nil, math.huge ---@type number?, number?, number
	for k = 1, buildingstm:SpotCount() do
		local x, z = buildingstm:SpotAt(k)
		local i = grid:RawPosToIndex(x, z)
		local distance = (x - baseX) ^ 2 + (z - baseZ) ^ 2
		if i and distance < least and not buildingstm:Extractor(k) and self.ai.ecoam:SpotState(buildingstm.SPOTS[k]) == "free" then
			local neutral = self.ai.controlam:TerritoryAt("G", i) == "neutral"
			local unknown = not self.ai.scoutedam:Known(i, PlacementTM.KNOWN_AGE)
			if neutral and unknown and not placementtm:ourSide(x, z, baseX, baseZ) and not self:radarWithin(x, z, reach) then
				bestX, bestZ, least = x, z, distance
			end
		end
	end
	local frontX, frontZ = nil, nil ---@type number?, number?
	if bestX then
		frontX, frontZ = buildingstm:ClosestFront(bestX, bestZ)
	end
	if not frontX then
		return nil
	end
	local back = math.max(math.sqrt((baseX - frontX) ^ 2 + (baseZ - frontZ) ^ 2), 1)
	local apart = self.ai.armygm.DEFS[defID].radius or 0
	local x, z = frontX + (baseX - frontX) * apart / back, frontZ + (baseZ - frontZ) * apart / back
	if (x - bestX) ^ 2 + (z - bestZ) ^ 2 > reach * reach then
		return nil
	end
	return x, z
end

function BuildersTM:radarWithin(x, z, reach)
	local reach2 = reach * reach
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, RADAR_KEY)) do
		if CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 < reach2 then
			return true
		end
	end
	for _, other in ipairs(self.LIST) do
		if
			other.job == "radar"
			and other.x
			and not other.buildingID
			and (other.x - x) ^ 2 + (other.z - z) ^ 2 < reach2
		then
			return true
		end
	end
	return false
end

--"[SGO tactic] team=1 frame=9000 staticjob unit=12 job=heavy def=armhlt need=static:heavy x=1500 z=2300"
function BuildersTM:staticLine(builder, job)
	if DebugGM.LINES.tactic then
		local UNIT = builder.defID and self.ai.armygm.DEFS[builder.defID] ---@type table?
		local text = "[SGO tactic] team=%d frame=%d staticjob unit=%d job=%s def=%s need=%s x=%d z=%d"
		local name = UNIT and UNIT.name or "-"
		local x, z = builder.x or 0, builder.z or 0
		Spring.Echo(
			string.format(text, self.teamId, spGetGameFrame(), builder.id, job, name, tostring(builder.need), x, z)
		)
	end
end
