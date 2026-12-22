--the jobs of a static builder (BuildersTM:BuilderRole, order 25): what the role support of STAI did (STAI/taskshst.lua,
--self.roles.support), not where it put it: the places are of SGO. Methods of BuildersTM (builders_tm.lua)

--the economy of the radar, of STAI: E full (level over storage)
local RADAR_E_FULL = 0.5 --@tune 0.25 0.75 radar: E full over it
--the nano turret where there are many towers (order 52, frontNano): the energy full over it
local FRONT_NANO_E = 0.1 --@tune 0.05 0.3
local NANO_KEY = "nano" --the category of ArmyGM of a nano turret, and its key in the lists of AlliesAM
local TURRET_KEY = "turret" --the same of a tower
--the jobs of a static (order 39): a tower of the ground first, if the vote has one urgent (order 44, frontTower), but
--not twice in a row while the round gives a job (order 54); then these in the order of STAI, going round (as
--BuildersBST:ProgressQueue): a free static looks from the job after its last one taken, the first it can do; then the
--tower of the ground with the best vote. aa: the antiair towers, only with a threat of the air (order 63, AntiairJob)
local STATIC_JOBS = { "radar", "aa" } ---@type string[]
local RADAR_KEY = "radar" --the category of ArmyGM of a radar, and its key in the lists of AlliesAM

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame

local function full(economytm, resource) --level over storage, 0 without storage
	local storage = economytm:Now(resource, "storage")
	return storage > 0 and economytm:Now(resource, "level") / storage or 0
end

--the economy lets the job be done now: the radar by the number of STAI at the top; the antiair always (order 63: by the
--threat of the air only)
function BuildersTM:staticEconomy(job)
	if job == "radar" then
		return full(self.ai.economytm, "energy") > RADAR_E_FULL
	end
	return true
end

--the job of a static: the nano turret of the towers (frontNano); an urgent tower of the line (frontTower), but after one
--the round first (order 54: with the breach open almost always it would do nothing else); the first of STATIC_JOBS from
--the one after its last, that the economy lets it do and that it can do; an urgent tower, if not looked at already; the
--tower of the line with the best vote. A line staticjob. True if taken
function BuildersTM:staticJob(builder)
	if self:frontNano(builder) then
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
	return self:AntiairJob(builder)
end

--the nano turret where there are many towers (order 52, pandaro; order 44 before): of the cells around our towers of
--the ground finished (the cell of each and the 8 next to it), the one whose middle has within the build distance of the
--nano the most metal of towers that no nano turret of ours, built or under way, reaches (coverMetal); only behind the
--line (BuildingsTM:Passed; any without a line) and out of the fire of the known enemy towers (ThreatAM, static). Only
--if that metal is more than the cost of the nano; the free place closest to the middle of the cell (PlaceNear with a
--layer, TowerRoom) must still cover more than the cost, and be safe for the builder (safeTower). One under way at a
--time for the team; only if the metal income is TOWER_INCOME of the cost of the nano and the energy full over
--FRONT_NANO_E. Order 64: with areaR, only a cell whose middle is within it of areaX, areaZ (the commander at the front,
--CommanderB:lineNano). A line frontnano. True if taken
function BuildersTM:frontNano(builder, areaX, areaZ, areaR)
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
				local inArea = not areaR or (POS.x - areaX) ^ 2 + (POS.z - areaZ) ^ 2 <= areaR * areaR
				if metal > most and inArea and buildingstm:Passed(POS.x, POS.z) ~= false then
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

-- the antiair towers (order 63, pandaro): only with a threat of the air (EnemyAM:GunshipMetal over 0)

--the towers of the air the builder makes: the light one (aa1: the cheapest of level 1), the big one (aa2: the dearest of
--level 1) and the flak (the cheapest tower of level 2 that hits planes); nil for one it does not make
function BuildersTM:antiairDefs(builder)
	local compositiontm = self.ai.compositiontm ---@type table?
	local aa1 = compositiontm and compositiontm:TowerOf(builder.UNIT, "A", "cheapest")
	local aa2 = compositiontm and compositiontm:TowerOf(builder.UNIT, "A", "dearest")
	local UNITS, flak, least = self.ai.armygm.UNITS, nil, math.huge ---@type table, integer?, number
	for _, name in ipairs(builder.UNIT.BUILDS or {}) do
		local UNIT = UNITS[name] ---@type table?
		local tower = UNIT and UNIT.isImmobile and UNIT.category == "turret" and (UNIT.techLevel or 1) >= 2
		if tower and UNIT.RANGE.A > 0 and (UNIT.DPS and UNIT.DPS.A or 0) > 0 and UNIT.metalCost < least then
			flak, least = UNIT.defId, UNIT.metalCost
		end
	end
	return aa1, aa2, flak
end

--the antiair tower for the builder: with a threat of the air, the base first, then the line. Where (base or line), the
--key of the place promised, the tower and x, z; nil if none
function BuildersTM:Antiair(builder)
	local threat, airX, airZ = self.ai.enemyam:GunshipMetal()
	self:antiairDone()
	if threat <= 0 then
		return nil
	end
	local aa1, aa2, flak = self:antiairDefs(builder)
	local t2 = self.ai.tactictm:T2Finished()
	local baseID, lineID = t2 and flak or not t2 and aa2 or nil, flak or aa1
	local key, x, z = self:antiairBase(builder, baseID)
	if key then
		self:antiairLineOf("base", baseID, x, z)
		return "base", key, baseID, x, z
	end
	key, x, z = self:antiairLine(builder, lineID, airX, airZ)
	if key then
		self:antiairLineOf("line", lineID, x, z)
		return "line", key, lineID, x, z
	end
	return nil
end

--the tower of Antiair made by the builder, a defence of the base or of the line (aa): true if taken
function BuildersTM:AntiairJob(builder)
	local where, key, defID, x, z = self:Antiair(builder)
	if not where then
		return false
	end
	builder:Build("defence", key, defID, x, z)
	builder.need, builder.aa = "static:aa" .. where, where
	return true
end

--an antiair tower of ours, built or under way, at x, z within reach; one in the base (InBase) if base, one out of it
--else; or a builder of ours that goes to make one there (AntiairJob: aa base or line)
function BuildersTM:antiairWithin(x, z, reach, base)
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		local air = CARD.x and CARD.UNIT.RANGE.A > 0 and (CARD.UNIT.RANGE.G or 0) == 0
		if air and self:InBase(CARD.x, CARD.z) == base and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach * reach then
			return true
		end
	end
	local where, DEFS = base and "base" or "line", self.ai.armygm.DEFS
	for _, other in ipairs(self.LIST) do
		local going = other.job == "defence" and other.aa == where and not other.buildingID and other.x
		if going and DEFS[other.defID].RANGE.A > 0 and (other.x - x) ^ 2 + (other.z - z) ^ 2 <= reach * reach then
			return true
		end
	end
	return false
end

--the base (pandaro): one medium antiair near the lab of the highest level and the nano turrets (NanoCentre), the big
--one of level 1, or the flak with a T2 of ours finished (defID); one for the team, made again if it dies. The key of
--the place promised and x, z; nil if none
function BuildersTM:antiairBase(builder, defID)
	local x, z = self.ai.placementtm:NanoCentre()
	if not defID or not x or self:antiairWithin(x, z, math.huge, true) or not self:mayDefend(builder, defID, x, z) then
		return nil
	end
	local key, placeX, placeZ = self.ai.placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, x, z, "A")
	if not key then
		return nil
	end
	if not self:InBase(placeX, placeZ) then
		self.ai.buildingstm:Release(key, builder.id)
		return nil
	end
	return key, placeX, placeZ
end

--the line (pandaro): only the light one of level 1 or the flak (defID), one for every cell of our towers of the ground
--finished in our lane (a group), the group closest to the planes of the enemy (x, z) first; a group is covered by an
--antiair of ours out of the base within the range on the air of the tower; the place the free one closest to its
--first tower, within that range, behind the line (BuildingsTM:Passed, never ahead), in our lane, safe (safeTower). The
--key of the place promised and x, z; nil if none
function BuildersTM:antiairLine(builder, defID, airX, airZ)
	if not defID then
		return nil
	end
	local range = self.ai.armygm.DEFS[defID].RANGE.A
	local grid, buildingstm = self.ai.gridgm, self.ai.buildingstm
	local best, bestX, bestZ, least = nil, nil, nil, math.huge ---@type integer?, number?, number?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		local i = CARD.finished and CARD.x and (CARD.UNIT.RANGE.G or 0) > 0 and grid:RawPosToIndex(CARD.x, CARD.z)
		if i and i ~= best and buildingstm:InLane(CARD.x, CARD.z) and not self:InBase(CARD.x, CARD.z) then
			local distance = (CARD.x - airX) ^ 2 + (CARD.z - airZ) ^ 2
			if distance < least and not self:antiairWithin(CARD.x, CARD.z, range, false) then
				best, bestX, bestZ, least = i, CARD.x, CARD.z, distance
			end
		end
	end
	if not best or not self:mayDefend(builder, defID, bestX, bestZ) then
		return nil
	end
	local key, placeX, placeZ = self.ai.placementtm:PlaceWithin("outpost", defID, builder, bestX, bestZ, range, "A")
	if not key then
		return nil
	end
	local behind = buildingstm:Passed(placeX, placeZ) ~= false and buildingstm:InLane(placeX, placeZ)
	if not behind or not self:safeTower(builder, placeX, placeZ) then
		buildingstm:Release(key, builder.id)
		return nil
	end
	return key, placeX, placeZ
end

--a line aatower start: a tower of the air of the base or of the line (where) ordered
function BuildersTM:antiairLineOf(where, defID, x, z)
	if DebugGM.BLACKBOX then
		local i, name = self.ai.gridgm:RawPosToIndex(x, z) or 0, self.ai.armygm.DEFS[defID].name
		local text = string.format("event=start where=%s name=%s cell=%d", where, name, i)
		DebugGM.BB(spGetGameFrame(), self.teamId, "aatower", text)
	end
end

--a line aatower finished for every antiair tower of ours finished not told yet (base or line, name, cell)
function BuildersTM:antiairDone()
	if not DebugGM.BLACKBOX then
		return
	end
	local DONE = self.AA_DONE
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		local air = CARD.finished and CARD.x and CARD.UNIT.RANGE.A > 0 and (CARD.UNIT.RANGE.G or 0) == 0
		if air and not DONE[CARD.id] then
			DONE[CARD.id] = true
			local where = self:InBase(CARD.x, CARD.z) and "base" or "line"
			local i = self.ai.gridgm:RawPosToIndex(CARD.x, CARD.z) or 0
			local text = string.format("event=finished where=%s name=%s cell=%d", where, CARD.UNIT.name, i)
			DebugGM.BB(spGetGameFrame(), self.teamId, "aatower", text)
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

--the radar of the static in its round (order 58): the place of RadarPlace, if it reaches it; the radar of the base in a
--cell of the role mix near the middle of the base, the others in a cell of the role outpost (tryOutpost). A line radar
function BuildersTM:staticRadar(builder)
	local defID = self.DEFS.radar
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x or not self:builds(builder, defID) then
		return false
	end
	local kind, placeX, placeZ, distance, value = self:RadarPlace(defID)
	if not kind or not self.ai.mapgm:Reachable(builder.UNIT.mtype, x, z, placeX, placeZ) then
		return false
	end
	local taken = kind == "base" and self:tryPlace(builder, "radar", defID, "mix")
		or kind ~= "base" and self:tryOutpost(builder, "radar", placeX, placeZ)
	if taken then
		self:radarLine(builder, kind == "base" and "base" or "static", kind, distance, value)
	end
	return taken
end

--order 58 (pandaro): an expander that finished an extractor and its tower (pairStart) makes a radar there first, if
--that extractor is the place of RadarPlace, with the economy of the radar of the static (staticEconomy); once for the
--extractor. A line radar
function BuildersTM:expanderRadar(builder)
	local defID, pairX, pairZ = self.DEFS.radar, builder.pairX, builder.pairZ
	if not defID or not pairX or builder.pairRadar == builder.pairKey or builder.pairNext then
		return false
	end
	builder.pairRadar = builder.pairKey
	if not self:builds(builder, defID) or not self:staticEconomy("radar") then
		return false
	end
	local kind, x, z, distance, value = self:RadarPlace(defID)
	if kind ~= "mex" or x ~= pairX or z ~= pairZ or not self:tryOutpost(builder, "radar", x, z) then
		return false
	end
	builder.need = "radar"
	self:radarLine(builder, "expander", kind, distance, value)
	return true
end

--order 68 (pandaro: «if they vanish, cover the area with a radar»): a radar of the faction near x, z (the control point
--of a hunt whose blob was lost, TacticTM:huntRadar), if no radar of the alliance reaches it (radarWithin: built,
--under way, or one that a builder of ours goes to make). By the free builder of level 1 closest to it that reaches it
--(waiting, helping or following, as pushExpander; not the commander, an engineer, an eco builder, one fled home, the
--expander of the push nor one with the pair of its extractor), in a cell of the role outpost (tryOutpost, as
--expanderRadar). The builder, nil if none (none free, or no place); and true if a radar reaches x, z. A line radar.
--Order 84: x, z where the blob was last; the radar goes on the free place closest to nearX, nearZ (our building of the
--post of the hunt) from which its reach gets to x, z: the place of the outpost (PlacementTM:PlaceNear) closest to the
--point of the way from x, z to nearX, nearZ at the reach from x, z (nearX, nearZ itself if within it); if that place does
--not reach x, z, the one closest to x, z
function BuildersTM:HuntRadar(x, z, nearX, nearZ)
	local defID = self.DEFS.radar
	if not defID then
		return nil, false
	end
	local reach = self.ai.armygm.DEFS[defID].radarDistance or 0
	local distance = self:radarDistance(x, z)
	if distance < reach then
		return nil, true
	end
	local mapgm, best, least = self.ai.mapgm, nil, math.huge ---@type table, table?, number
	for _, builder in ipairs(self.LIST) do
		local unitX, _, unitZ = spGetUnitPosition(builder.id)
		local free = builder.waiting or builder.helping or builder.job == "follow"
		local fit = free
			and unitX
			and builder.ready
			and not builder.isCommander
			and not builder.engineer
			and not builder.home
			and builder.post ~= "eco"
			and builder.id ~= self.pushExpanderID
			and not builder.pairNext
			and not TacticTM.IsAdvanced(builder.UNIT)
		local far = fit and (unitX - x) ^ 2 + (unitZ - z) ^ 2 or math.huge
		if far < least and self:builds(builder, defID) and mapgm:Reachable(builder.UNIT.mtype, unitX, unitZ, x, z) then
			best, least = builder, far
		end
	end
	if not best then
		return nil, false
	end
	local pointX, pointZ = x, z
	if nearX then
		local far = math.sqrt((nearX - x) ^ 2 + (nearZ - z) ^ 2)
		local part = far > reach and reach / far or 1
		pointX, pointZ = x + (nearX - x) * part, z + (nearZ - z) * part
	end
	local placementtm = self.ai.placementtm
	local key, placeX, placeZ = placementtm:PlaceNear("outpost", defID, best.id, best.UNIT, pointX, pointZ)
	if key and (placeX - x) ^ 2 + (placeZ - z) ^ 2 >= reach * reach then
		key, placeX, placeZ = placementtm:PlaceNear("outpost", defID, best.id, best.UNIT, x, z)
	end
	self:release(best)
	if not key then
		best:Wait()
		return nil, false
	end
	best:Build("radar", key, defID, placeX, placeZ)
	best.need = "radar"
	self:radarLine(best, "hunt", "hunt", distance, 0)
	return best, false
end

--order 58 (pandaro): what a radar at x, z is worth, with d the distance from the closest radar of the alliance
--(radarDistance) and R the reach of ours: 0 under R, else (2R - d) / R, 1 just out of it and 0 at twice it and over;
--and d
function BuildersTM:radarValue(x, z, reach)
	local distance = self:radarDistance(x, z)
	if distance < reach or reach <= 0 then
		return 0, distance
	end
	return math.max((2 * reach - distance) / reach, 0), distance
end

--where the next radar goes (order 58): the middle of the base if no radar covers it (base, first: else the value would
--be 0 everywhere); else, of our extractors where the team may work and the point of pushRadar, the one of the highest
--value (radarValue) over 0 (mex, push). The kind, x, z, d and the value; nil if none
function BuildersTM:RadarPlace(defID)
	local buildingstm = self.ai.buildingstm
	local reach = self.ai.armygm.DEFS[defID].radarDistance or 0
	local baseX, baseZ = buildingstm:BaseCentre()
	if baseX then
		local value, distance = self:radarValue(baseX, baseZ, reach)
		if distance >= reach then
			return "base", baseX, baseZ, distance, value
		end
	end
	local bestKind, bestX, bestZ, bestD, best = nil, nil, nil, 0, 0 ---@type string?, number?, number?, number, number
	for k = 1, buildingstm:SpotCount() do
		local x, z = buildingstm:Extractor(k)
		if x and buildingstm:MayWork(x, z) then
			local value, distance = self:radarValue(x, z, reach)
			if value > best then
				bestKind, bestX, bestZ, bestD, best = "mex", x, z, distance, value
			end
		end
	end
	local pushX, pushZ = self:pushRadar(defID, reach)
	if pushX then
		local value, distance = self:radarValue(pushX, pushZ, reach)
		if value > best then
			bestKind, bestX, bestZ, bestD, best = "push", pushX, pushZ, distance, value
		end
	end
	if bestKind then
		return bestKind, bestX, bestZ, bestD, best
	end
end

--"[SGO bb] <frame> <team> radar who=static kind=mex unit=12 x=1500 z=2300 d=2400 value=0.86": a radar ordered (order
--58): who (expander, static, base), the kind of RadarPlace, where, d and the value
function BuildersTM:radarLine(builder, who, kind, distance, value)
	if DebugGM.BLACKBOX then
		local text = string.format(
			"who=%s kind=%s unit=%d x=%d z=%d d=%d value=%.2f",
			who,
			kind,
			builder.id,
			builder.x or 0,
			builder.z or 0,
			math.min(distance, 99999),
			value
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "radar", text)
	end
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
	return self:radarDistance(x, z) < reach
end

--elmos from x, z to the closest radar of the alliance, built or under way, or one that a builder of ours goes to make;
--huge if none (order 58)
function BuildersTM:radarDistance(x, z)
	local least, alliesam = math.huge, self.ai.alliesam
	for _, team in ipairs(alliesam.TEAMS) do --of the alliance (order 43)
		for _, CARD in ipairs(alliesam:List(team, RADAR_KEY)) do
			if CARD.x then
				least = math.min(least, (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2)
			end
		end
	end
	for _, other in ipairs(self.LIST) do
		if other.job == "radar" and other.x and not other.buildingID then
			least = math.min(least, (other.x - x) ^ 2 + (other.z - z) ^ 2)
		end
	end
	return math.sqrt(least)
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
