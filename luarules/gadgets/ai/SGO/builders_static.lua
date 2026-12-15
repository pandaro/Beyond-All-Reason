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
--a tower of the ground may be made if the metal income is at least this part of its metal cost (order 39, pandaro): a
--light one of 85 asks 4.25, an armhlt of 440 asks 22
local TOWER_INCOME = 1 / 20 --@tune 0.02 0.1
--the jobs of a static (order 39): a hole of the front first; then these in the order of STAI, going round (as
--BuildersBST:ProgressQueue): a free static looks from the job after its last one taken, the first it can do; then the
--biggest tower of the ground on the front
local STATIC_JOBS = { "radar", "aa1", "aa2", "flak" } ---@type string[]
--the antiair: the kind of CompositionTM:TowerOf. Of level 1, so for the heavy antiair and the flak of STAI (of level 2)
--the dearest and the middle of the air
---@type table<string, string>
local TOWER_OF = { aa1 = "cheapest", aa2 = "dearest", flak = "middle" }
local RADAR_KEY = "radar" --the category of ArmyGM of a radar, and its key in the lists of AlliesAM
local UNFINISHED_KEY = "UNFINISHED" --the key of AlliesAM of the units being built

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

--the job of a static: a hole of the front; else the first of STATIC_JOBS from the one after its last, that the economy
--lets it do and that it can do; else the biggest tower on the front; a line staticjob. True if taken
function BuildersTM:staticJob(builder)
	if self:frontTower(builder, true) then
		self:staticLine(builder, "hole")
		return true
	end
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
	if self:frontTower(builder, false) then
		self:staticLine(builder, "tower")
		return true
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

local function reaching(UNIT, x, z, POS) --the metal of a tower of the ground at x, z if it reaches POS, else 0
	if not UNIT or not x or not UNIT.isImmobile or UNIT.category ~= "turret" then
		return 0
	end
	local range = UNIT.RANGE.G
	return range > 0 and (x - POS.x) ^ 2 + (z - POS.z) ^ 2 <= range * range and UNIT.metalCost or 0
end

--the defence of the ground of the cell i (order 39): the cover of the towers of the alliance (CoverAM), and the metal of
--our towers of the ground under way, or that a builder of ours goes to make, that reach its centre (so that two statics
--do not pick the same hole)
function BuildersTM:CellDefence(i)
	local POS = self.ai.gridgm.CELLS[i].POS
	local defence = self.ai.coveram.COVER.G:Get(i)
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, UNFINISHED_KEY)) do
		defence = defence + reaching(CARD.UNIT, CARD.x, CARD.z, POS)
	end
	local DEFS = self.ai.armygm.DEFS
	for _, other in ipairs(self.LIST) do
		if other.defID and not other.buildingID then
			defence = defence + reaching(DEFS[other.defID], other.x, other.z, POS)
		end
	end
	return defence
end

--the cell of our section of the front (BuildingsTM:LineCells) for a tower of the ground: with holes, of the ones with no
--defence the closest to the builder; else the one with the least defence, of two the closer; not the ones of TRIED. The
--cell and its defence; nil if none
function BuildersTM:FrontCell(builder, holes, TRIED)
	local CELLS, count = self.ai.buildingstm:LineCells()
	local x, _, z = spGetUnitPosition(builder.id)
	if not x then
		return nil
	end
	local grid = self.ai.gridgm
	local best, bestDefence, least = nil, math.huge, math.huge ---@type integer?, number, number
	for n = 1, count do
		local i = CELLS[n]
		local tried = TRIED and TRIED[i] --never again: frontTower stops when none is left (order 43)
		local defence = not tried and self:CellDefence(i) or math.huge
		local POS = grid.CELLS[i].POS
		local distance = (POS.x - x) ^ 2 + (POS.z - z) ^ 2
		local better = defence < bestDefence or defence == bestDefence and distance < least
		if not tried and (defence == 0 or not holes) and better then
			best, bestDefence, least = i, defence, distance
		end
	end
	return best, bestDefence
end

--the tower of the ground of the builder (CompositionTM:byCost, of level 1) that the metal income lets make (TOWER_INCOME):
--the cheapest, or the dearest; not a big one while another is under way (bigBlocked, order 40); nil if none
function BuildersTM:groundTower(builder, cheapest)
	local compositiontm = self.ai.compositiontm ---@type table?
	if not compositiontm then
		return nil
	end
	local ALL = compositiontm:byCost(builder.UNIT, "G").ALL
	local income, DEFS = self.ai.economytm:Now("metal", "income"), self.ai.armygm.DEFS
	for step = 1, #ALL do
		local defID = ALL[cheapest and step or #ALL + 1 - step]
		if income >= DEFS[defID].metalCost * TOWER_INCOME and not self:bigBlocked(builder, defID) then
			return defID
		elseif cheapest then
			return nil
		end
	end
	return nil
end

--a tower of the ground on our section of the front (order 39, pandaro): with holes the cheapest in a hole (FrontCell),
--else the dearest that the income lets make in the cell with the least defence; on a free place inside the cell, safe
--for the builder (safeTower, order 43), else the next cell. A line front. True if taken
function BuildersTM:frontTower(builder, holes)
	local defID = self:groundTower(builder, holes)
	if not defID or not self:builds(builder, defID) then
		return false
	end
	local placementtm, TRIED = self.ai.placementtm, self.FRONT_TRIED
	for i in pairs(TRIED) do
		TRIED[i] = nil
	end
	while true do
		local i, defence = self:FrontCell(builder, holes, TRIED)
		if not i then
			return false
		end
		TRIED[i] = true
		local key, x, z = placementtm:PlaceInCell("outpost", defID, builder.id, builder.UNIT, i, "G")
		if key and self:mayDefend(builder, defID, x, z) and self:safeTower(builder, x, z) then
			builder:Build("defence", key, defID, x, z)
			builder.need = holes and "static:hole" or "static:tower"
			placementtm:Taken()
			if DebugGM.BLACKBOX then
				local text = "def=%s cell=%d hole=%s defence=%d"
				local name = self.ai.armygm.DEFS[defID].name
				DebugGM.BB(spGetGameFrame(), self.teamId, "front", string.format(text, name, i, tostring(defence == 0), defence))
			end
			return true
		elseif key then
			self.ai.buildingstm:Release(key, builder.id)
		end
	end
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
			DebugGM.BB(spGetGameFrame(), self.teamId, "pushradar", string.format("unit=%d x=%d z=%d", builder.id, pushX, pushZ))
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
		if i and distance < least and not buildingstm:Extractor(k) and self.ai.ecoam:SpotState(buildingstm.SPOTS[k]) == "free" then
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
