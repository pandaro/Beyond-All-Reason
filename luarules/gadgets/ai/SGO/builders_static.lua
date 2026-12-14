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

--a tower defID of the layer: of the ground in front of an extractor of ours (frontMex, order 33), else (the air, or no
--extractor finished) on the point of the layer with the best score of PlacementTM (OrderPlace, only a point: not the
--base that OrderPlace gives without one); in a cell of the role outpost within the range of the tower from it
function BuildersTM:staticTower(builder, defID, layer, job)
	if not self:builds(builder, defID) then
		return false
	end
	local placementtm = self.ai.placementtm
	local x, z, mexX, mexZ, weight, distance = nil, nil, nil, nil, nil, nil ---@type number?, number?, number?, number?, number?, number?
	if layer == "G" then
		x, z, mexX, mexZ, weight, distance = self:frontMex(builder, defID)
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
	if mexX then
		local text = string.format("mex=%d,%d weight=%d distance=%d", mexX, mexZ, weight, distance)
		DebugGM.BB(spGetGameFrame(), self.teamId, "front", text)
	end
	return true
end

--the ground towers of a static (order 33, the line of pandaro in its short form): of our finished extractors that the
--builder reaches, the one with the least (metal of the turrets of the alliance that cover it, CoverAM, + metal of the
--light tower of the faction) x its distance from the enemy (frontEnemy), with room for the tower at its point
--(PlacementTM:TowerRoom, order 34). Its point on the side of the enemy, as far as the radius of the extractor and of the
--tower: x, z, and the extractor, its weight and distance; nil without one
function BuildersTM:frontMex(builder, defID)
	local buildingstm, DEFS, grid = self.ai.buildingstm, self.ai.armygm.DEFS, self.ai.gridgm
	local lightID = self.ai.compositiontm:TowerOf(builder.UNIT, "G", "light")
	local light = DEFS[lightID or defID].metalCost
	local COVER, placementtm = self.ai.coveram.COVER.G, self.ai.placementtm
	local apart = DEFS[self.DEFS.mex or defID].radius + DEFS[defID].radius
	local least, bestX, bestZ, bestDistance, pointX, pointZ = math.huge, nil, nil, 0, 0, 0 ---@type number, number?, number?, number, number, number
	for k = 1, buildingstm:SpotCount() do
		local x, z, finished = buildingstm:Extractor(k)
		if finished then
			local enemyX, enemyZ = self:frontEnemy(x, z)
			local distance = math.sqrt((enemyX - x) ^ 2 + (enemyZ - z) ^ 2)
			local weight = (COVER:Get(grid:RawPosToIndex(x, z)) + light) * distance
			local ahead = apart / math.max(distance, 1)
			local aheadX, aheadZ = x + (enemyX - x) * ahead, z + (enemyZ - z) * ahead
			if
				weight < least
				and self:mayDefend(builder, defID, x, z)
				and placementtm:TowerRoom(defID, "G", aheadX, aheadZ, builder)
			then
				least, bestX, bestZ, bestDistance, pointX, pointZ = weight, x, z, distance, aheadX, aheadZ
			end
		end
	end
	if not bestX then
		return nil
	end
	return pointX, pointZ, bestX, bestZ, least, bestDistance
end

--the enemy of an extractor at x, z: the closest of the starts of the enemy teams alive and of the enemy buildings seen
--(EnemyAM); without them, the mirror of our start through the middle of the map
function BuildersTM:frontEnemy(x, z)
	local enemyam = self.ai.enemyam
	local least, bestX, bestZ = math.huge, nil, nil ---@type number, number?, number?
	for team, START in pairs(enemyam.STARTS) do
		local distance = (START.x - x) ^ 2 + (START.z - z) ^ 2
		if distance < least and not enemyam.DEAD[team] then
			least, bestX, bestZ = distance, START.x, START.z
		end
	end
	for _, BUILDING in pairs(enemyam.STATICS) do
		local distance = (BUILDING.POS.x - x) ^ 2 + (BUILDING.POS.z - z) ^ 2
		if distance < least then
			least, bestX, bestZ = distance, BUILDING.POS.x, BUILDING.POS.z
		end
	end
	if bestX then
		return bestX, bestZ
	end
	local grid, START = self.ai.gridgm, self.ai.alliesam.STARTS[self.teamId] or { x = x, z = z }
	return grid.elmoMapSizeX - START.x, grid.elmoMapSizeZ - START.z
end

--a radar of the faction near the extractor of ours closest to the builder that no radar of ours reaches (staticRadar,
--the radar of STAI: by an extractor, far from the other radars), in a cell of the role outpost (tryOutpost)
function BuildersTM:staticRadar(builder)
	local defID = self.DEFS.radar
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x or not self:builds(builder, defID) then
		return false
	end
	local reach = self.ai.armygm.DEFS[defID].radarDistance or 0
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

function BuildersTM:drawFront(frame)
	local alliesam, enemyam = self.ai.alliesam, self.ai.enemyam
	if frame < (alliesam.frontDrawn or 0) + 1800 then
		return
	end
	alliesam.frontDrawn = frame
	for _, P in ipairs(alliesam.FRONT_MARKS or {}) do
		Spring.MarkerErasePosition(P[1], P[2], P[3], nil, false, nil, true)
	end
	alliesam.FRONT_MARKS = {}
	local ox, oz, on, ex, ez, en = 0, 0, 0, 0, 0, 0
	for _, team in ipairs(alliesam.TEAMS) do
		local S = alliesam.STARTS[team]
		if S and not alliesam.DEAD[team] then
			ox, oz, on = ox + S.x, oz + S.z, on + 1
		end
	end
	for team, S in pairs(enemyam.STARTS) do
		if not enemyam.DEAD[team] then
			ex, ez, en = ex + S.x, ez + S.z, en + 1
		end
	end
	if on == 0 then
		return
	end
	local W, H = self.ai.gridgm.elmoMapSizeX, self.ai.gridgm.elmoMapSizeZ
	ox, oz = ox / on, oz / on
	if en > 0 then
		ex, ez = ex / en, ez / en
	else
		ex, ez = W - ox, H - oz
	end
	local len = math.max(math.sqrt((ex - ox) ^ 2 + (ez - oz) ^ 2), 1)
	local dx, dz = (ex - ox) / len, (ez - oz) / len
	local px, pz = -dz, dx
	local BEST = {}
	for _, team in ipairs(alliesam.TEAMS) do
		for _, CARD in ipairs(alliesam:List(team, "mex")) do
			if CARD.finished and CARD.x then
				local u = (CARD.x - ox) * dx + (CARD.z - oz) * dz
				local v = (CARD.x - ox) * px + (CARD.z - oz) * pz
				local bin = math.floor(v / 512)
				if not BEST[bin] or u > BEST[bin][1] then
					BEST[bin] = { u, CARD.x, CARD.z }
				end
			end
		end
	end
	local BINS = {}
	for bin in pairs(BEST) do
		BINS[#BINS + 1] = bin
	end
	table.sort(BINS)
	if #BINS == 0 then
		return
	end
	local function toEdge(x, z, vx, vz)
		local t = math.huge
		if vx > 0 then t = math.min(t, (W - x) / vx) elseif vx < 0 then t = math.min(t, -x / vx) end
		if vz > 0 then t = math.min(t, (H - z) / vz) elseif vz < 0 then t = math.min(t, -z / vz) end
		return x + vx * t, z + vz * t
	end
	local POINTS = {}
	local first, last = BEST[BINS[1]], BEST[BINS[#BINS]]
	POINTS[1] = { toEdge(first[2], first[3], -px, -pz) }
	for _, bin in ipairs(BINS) do
		POINTS[#POINTS + 1] = { BEST[bin][2], BEST[bin][3] }
	end
	POINTS[#POINTS + 1] = { toEdge(last[2], last[3], px, pz) }
	for n = 1, #POINTS - 1 do
		local A, B = POINTS[n], POINTS[n + 1]
		local ya, yb = Spring.GetGroundHeight(A[1], A[2]), Spring.GetGroundHeight(B[1], B[2])
		Spring.MarkerAddLine(A[1], ya, A[2], B[1], yb, B[2], true)
		alliesam.FRONT_MARKS[#alliesam.FRONT_MARKS + 1] = { A[1], ya, A[2] }
	end
end
