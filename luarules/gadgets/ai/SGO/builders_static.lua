--the jobs of a static builder (TacticTM:BuilderRole, order 25): what the role support of STAI did (STAI/taskshst.lua,
--self.roles.support), not where it put it: the places are of SGO. Methods of BuildersTM (builders_tm.lua)

--the economy of the radar and of the antiair, of STAI: E and M income (EconomyTM:Now, a second) and full (level over
--storage)
local RADAR_E_FULL = 0.5 --@tune 0.25 0.75 radar: E full over it
local AA1_E_FULL = 0.1 --@tune 0.05 0.3 light antiair: E full over it
local AA1_E_INCOME = 500 --@tune 300 800 E income under it
local AA2_E_INCOME = 500 --@tune 300 800 heavy antiair: E income over it
local AA2_M_INCOME = 25 --@tune 15 40 M income over it
local AA2_E_FULL = 0.5 --@tune 0.25 0.75 E full over it
local AA2_M_FULL = 0.1 --@tune 0.05 0.3 M full over it
local FLAK_E_FULL_LOW = 0.1 --@tune 0.05 0.3 flak: E full over it
local FLAK_E_FULL_HIGH = 0.5 --@tune 0.3 0.75 and under it
--the nano turret where there are many towers (order 52, frontNano): the energy full over it
local FRONT_NANO_E = 0.1 --@tune 0.05 0.3
local NANO_KEY = "nano" --the category of ArmyGM of a nano turret, and its key in the lists of AlliesAM
local TURRET_KEY = "turret" --the same of a tower
--the jobs of a static (order 39): a tower of the ground first, if the vote has one urgent (order 44, frontTower), but
--not twice in a row while the round gives a job (order 54); then these in the order of STAI, going round (as
--BuildersBST:ProgressQueue): a free static looks from the job after its last one taken, the first it can do; then the
--tower of the ground with the best vote
local STATIC_JOBS = { "radar", "aa1", "aa2", "flak" } ---@type string[]
--the antiair: the kind of CompositionTM:TowerOf. Of level 1, so for the heavy antiair and the flak of STAI (of level 2)
--the dearest and the middle of the air
---@type table<string, string>
local TOWER_OF = { aa1 = "cheapest", aa2 = "dearest", flak = "middle" }
local RADAR_KEY = "radar" --the category of ArmyGM of a radar, and its key in the lists of AlliesAM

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
	elseif job == "aa1" then
		return eFull > AA1_E_FULL and eIncome < AA1_E_INCOME
	elseif job == "aa2" then
		return eIncome > AA2_E_INCOME and mIncome > AA2_M_INCOME and eFull > AA2_E_FULL and mFull > AA2_M_FULL
	end
	return eFull > FLAK_E_FULL_LOW and eFull < FLAK_E_FULL_HIGH --flak
end

--the job of a static: a tower on the hole of the home while it is open (homeJob, order 57); the nano turret of the
--towers (frontNano); an urgent tower of the line (frontTower), but after one
--the round first (order 54: with the breach open almost always it would do nothing else); the first of STATIC_JOBS from
--the one after its last, that the economy lets it do and that it can do; an urgent tower, if not looked at already; the
--tower of the line with the best vote. A line staticjob. True if taken
function BuildersTM:staticJob(builder)
	if self:homeJob(builder) then
		self:staticLine(builder, "home")
		return true
	elseif self:frontNano(builder) then
		self:staticLine(builder, "frontnano")
		return true
	end
	local HOLE = self.STATIC_HOLE
	local afterHole = HOLE[builder.id]
	HOLE[builder.id] = nil
	if not afterHole and self:staticHole(builder) then
		return true
	elseif self:staticRound(builder) then
		return true
	elseif afterHole and self:staticHole(builder) then
		return true
	elseif self:frontTower(builder, false) then
		self:staticLine(builder, "tower")
		return true
	end
	return false
end

function BuildersTM:staticHole(builder) --an urgent tower of the line, true if taken: the next job of the static is the round
	if not self:frontTower(builder, true) then
		return false
	end
	self.STATIC_HOLE[builder.id] = true
	self:staticLine(builder, "hole")
	return true
end

function BuildersTM:staticRound(builder) --the first of STATIC_JOBS from the one after its last (see staticJob)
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
	end
	local compositiontm = self.ai.compositiontm ---@type table?
	local defID = compositiontm and compositiontm:TowerOf(builder.UNIT, "A", TOWER_OF[job])
	return defID ~= nil and self:staticAntiair(builder, defID, job)
end

--the nano turret where there are many towers (order 52, pandaro; order 44 before): of the cells around our towers of
--the ground finished (the cell of each and the 8 next to it), the one whose middle has within the build distance of the
--nano the most metal of towers that no nano turret of ours, built or under way, reaches (coverMetal); only behind the
--line (BuildingsTM:Passed; any without a line) and out of the fire of the known enemy towers (ThreatAM, static). Only
--if that metal is more than the cost of the nano; the free place closest to the middle of the cell (PlaceNear with a
--layer, TowerRoom) must still cover more than the cost, and be safe for the builder (safeTower). One under way at a
--time for the team; only if the metal income is TOWER_INCOME of the cost of the nano and the energy full over
--FRONT_NANO_E. A line frontnano. True if taken
function BuildersTM:frontNano(builder)
	local defID = self.DEFS.nano
	local x = spGetUnitPosition(builder.id)
	if not defID or not x or not self:builds(builder, defID) then
		return false
	end
	local NANO, economytm = self.ai.armygm.DEFS[defID], self.ai.economytm
	local income = economytm:Now("metal", "income")
	if income < NANO.metalCost * self.TOWER_INCOME or full(economytm, "energy") <= FRONT_NANO_E then
		return false
	end
	for _, other in ipairs(self.LIST) do
		if other.job == "frontnano" then
			return false
		end
	end
	local reach, grid, buildingstm = NANO.buildDistance or 0, self.ai.gridgm, self.ai.buildingstm
	local threatam, best, most = self.ai.threatam, nil, NANO.metalCost ---@type table, integer?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		local i = CARD.finished and CARD.x and (CARD.UNIT.RANGE.G or 0) > 0 and grid:RawPosToIndex(CARD.x, CARD.z)
		if i and not self:nanoWithin(CARD.x, CARD.z, reach) then
			local NEXT = grid.NEIGHBOURS[i]
			for n = 0, #NEXT do
				local cell = n == 0 and i or NEXT[n]
				local POS = grid.CELLS[cell].POS
				local metal = self:coverMetal(POS.x, POS.z, reach)
				if metal > most and buildingstm:Passed(POS.x, POS.z) ~= false then
					if threatam:ThreatParts(builder.UNIT, cell) <= 0 then
						best, most = cell, metal
					end
				end
			end
		end
	end
	local POS = best and grid.CELLS[best].POS
	if not POS or not self:mayDefend(builder, defID, POS.x, POS.z) then
		return false
	end
	local placementtm = self.ai.placementtm
	local key, placeX, placeZ = placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, POS.x, POS.z, "G")
	if not key then
		return false
	end
	local metal, towers = self:coverMetal(placeX, placeZ, reach)
	if metal <= NANO.metalCost or not self:safeTower(builder, placeX, placeZ) then
		self.ai.buildingstm:Release(key, builder.id)
		return false
	end
	builder:Build("frontnano", key, defID, placeX, placeZ)
	builder.need = "frontnano"
	if DebugGM.BLACKBOX then
		local text = "towers=%d metal=%d x=%d z=%d income=%.1f"
		DebugGM.BB(
			spGetGameFrame(),
			self.teamId,
			"frontnano",
			string.format(text, towers, metal, placeX, placeZ, income)
		)
	end
	return true
end

--the metal of our towers of the ground finished within reach of x, z that no nano turret of ours reaches, and how many
function BuildersTM:coverMetal(x, z, reach)
	local metal, towers = 0, 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		local ground = CARD.finished and CARD.x and (CARD.UNIT.RANGE.G or 0) > 0
		if ground and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach * reach then
			if not self:nanoWithin(CARD.x, CARD.z, reach) then
				metal, towers = metal + CARD.UNIT.metalCost, towers + 1
			end
		end
	end
	return metal, towers
end

function BuildersTM:nanoWithin(x, z, reach) --a nano turret of ours, built or under way, within reach of x, z
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, NANO_KEY)) do
		if CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach * reach then
			return true
		end
	end
	return false
end

--an antiair defID on the point of the air with the best score of PlacementTM (OrderPlace, only a point: not the base
--that OrderPlace gives without one); in a cell of the role outpost within the range of the tower from it
function BuildersTM:staticAntiair(builder, defID, job)
	if not self:builds(builder, defID) then
		return false
	end
	local placementtm = self.ai.placementtm
	local x, z, role = placementtm:OrderPlace("antiair")
	if role ~= "outpost" or not self:mayDefend(builder, defID, x, z) then
		return false
	end
	local range = self.ai.armygm.DEFS[defID].RANGE.A
	local key, placeX, placeZ = placementtm:PlaceWithin("outpost", defID, builder, x, z, range, "A")
	if not key then
		return false
	end
	builder:Build("defence", key, defID, placeX, placeZ)
	builder.need = "static:" .. job
	placementtm:Taken()
	return true
end

--order 43 (pandaro): the place x, z of a tower is safe for the builder as a spot is: no enemy tower covers it
--(ThreatAM, static), its mobile enemies outweighed by our army (PlacementTM:Outweighs), and a safe road (SafeRoad)
function BuildersTM:safeTower(builder, x, z)
	local i = self.ai.gridgm:RawPosToIndex(x, z)
	local builderX, _, builderZ = spGetUnitPosition(builder.id)
	if not i or not builderX then
		return false
	end
	local placementtm = self.ai.placementtm
	local static, mobile = self.ai.threatam:ThreatParts(builder.UNIT, i)
	if static > 0 or mobile > 0 and not placementtm:Outweighs(builder.UNIT, builderX, builderZ, x, z) then
		return false
	end
	return placementtm:SafeRoad(builder.UNIT, builderX, builderZ, x, z) ~= nil
end

--a radar of the faction near the extractor of ours closest to the builder, where the team may work (MayWork, order 43),
--that no radar of the alliance reaches (staticRadar,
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
			DebugGM.BB(
				spGetGameFrame(),
				self.teamId,
				"pushradar",
				string.format("unit=%d x=%d z=%d", builder.id, pushX, pushZ)
			)
		end
		return taken
	end
	local buildingstm, bestX, bestZ, least = self.ai.buildingstm, nil, nil, math.huge ---@type table, number?, number?, number
	for k = 1, buildingstm:SpotCount() do
		local mexX, mexZ = buildingstm:Extractor(k)
		local distance = mexX and (mexX - x) ^ 2 + (mexZ - z) ^ 2 or math.huge
		if distance < least and buildingstm:MayWork(mexX, mexZ) and not self:radarWithin(mexX, mexZ, reach) then
			bestX, bestZ, least = mexX, mexZ, distance
		end
	end
	if not bestX or not self.ai.mapgm:Reachable(builder.UNIT.mtype, x, z, bestX, bestZ) then
		return false
	end
	return self:tryOutpost(builder, "radar", bestX, bestZ)
end

--the radar of the push (order 36, pandaro: a spot stays known because a radar covers it): the next spot not known (free,
--neutral, past our side, not known, where the team may work (order 43), not covered by a radar of the alliance, the
--closest to the middle of the base); the radar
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
		if
			i
			and distance < least
			and not buildingstm:Extractor(k)
			and self.ai.ecoam:SpotState(buildingstm.SPOTS[k]) == "free"
		then
			local neutral = self.ai.controlam:TerritoryAt("G", i) == "neutral"
			local unknown = not self.ai.scoutedam:Known(i, PlacementTM.KNOWN_AGE)
			local away = neutral and unknown and not placementtm:ourSide(x, z, baseX, baseZ)
			if away and buildingstm:MayWork(x, z) and not self:radarWithin(x, z, reach) then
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

--a radar of the alliance (order 43), built or under way, or one that a builder of ours goes to make, within reach of x, z
function BuildersTM:radarWithin(x, z, reach)
	local reach2, alliesam = reach * reach, self.ai.alliesam
	for _, team in ipairs(alliesam.TEAMS) do --of the alliance (order 43)
		for _, CARD in ipairs(alliesam:List(team, RADAR_KEY)) do
			if CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 < reach2 then
				return true
			end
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
