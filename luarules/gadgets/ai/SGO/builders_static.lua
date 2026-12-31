shard_include("utility")

--the jobs of a static builder (BuildersTM:BuilderRole, order 25): what the role support of STAI did (STAI/taskshst.lua,
--self.roles.support), not where it put it: the places are of SGO. Methods of BuildersTM (builders_tm.lua)

--the nano turret where there are many towers (order 52, frontNano): the energy full over it
local FRONT_NANO_E = 0.1 --@tune 0.05 0.3
local FRONT_NANO_M = 1 / 20 --@tune 0.02 0.1 the metal income over its metal cost that it asks
local NANO_KEY = "nano" --the category of ArmyGM of a nano turret, and its key in the lists of AlliesAM
local TURRET_KEY = "turret" --the same of a tower
local NANO_CELLS = {} ---@type table[] the cells of nanoCells (i, score: the metal covered), reused
local NANO_SEEN = {} ---@type table<integer, true?> the cells looked at by nanoCells

local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame
local spGetTimerMicros, spDiffTimers = Spring.GetTimerMicros, Spring.DiffTimers

--the job of a static: the nano turret of the towers (frontNano); an urgent tower of the line (frontTower), but after one
--the radar first (order 54: with the breach open almost always it would do nothing else); the radar, whatever the
--energy stored (block 2: pandaro took the limit away); an urgent tower, if not looked at already; the tower of the line
--with the best vote. Order 108: after each of them, with a breach open too, an antiair tower if one lacks (AntiairJob).
--A line staticjob. True if taken
function BuildersTM:staticJob(builder)
	if self:AntiairJob(builder) then
		self:staticLine(builder, "antiair")
		return true
	end
	local start = self:clock()
	local nano = self:frontNano(builder)
	self:lap("nano", start)
	if nano then
		self:staticLine(builder, "frontnano")
		return true
	end
	local HOLE = self.STATIC_HOLE
	local afterHole = HOLE[builder.id]
	HOLE[builder.id] = nil
	if not afterHole and self:staticHole(builder) then
		return true
	elseif self:staticRadar(builder) then
		builder.need = builder.need or "static:radar"
		self:staticLine(builder, "radar")
		return true
	elseif afterHole and self:staticHole(builder) then
		return true
	elseif self:frontTower(builder, false) then
		self:staticLine(builder, "tower")
		return true
	end
	return false
end

function BuildersTM:staticHole(builder) --an urgent tower of the line, true if taken: the next job of the static is the radar
	if not self:frontTower(builder, true) then
		return false
	end
	self.STATIC_HOLE[builder.id] = true
	self:staticLine(builder, "hole")
	return true
end

--the nano turret where there are many towers (order 52, pandaro; order 44 before): of the cells around our towers of
--the ground finished (nanoCells), the first that passes, from the one with the most metal covered: the builder may work
--there (mayDefend), and the free place closest to the middle of the cell (PlaceNear with a layer, TowerRoom) still covers
--more than the cost, and is safe for the builder (ControlAM:SafeTo). One under way at a time for the team; only if the
--metal income is FRONT_NANO_M of the cost of the nano and the energy full over FRONT_NANO_E. areaX, areaZ, areaR:
--nanoCells. A line frontnano, tried: the cells looked at, the one taken too. True if taken
function BuildersTM:frontNano(builder, areaX, areaZ, areaR)
	local defID = self:DefOf(builder, "nano")
	local x = spGetUnitPosition(builder.id)
	if not defID or not x then
		return false
	end
	local NANO, economytm = self.ai.armygm.DEFS[defID], self.ai.economytm
	local income = economytm:Now("metal", "income")
	if income < NANO.metalCost * FRONT_NANO_M or economytm:Part("energy", 0) <= FRONT_NANO_E then
		return false
	end
	for _, other in ipairs(self.LIST) do
		if other.job == "frontnano" then
			return false
		end
	end
	local reach, CELLS = NANO.buildDistance or 0, self.ai.gridgm.CELLS
	local placementtm, buildingstm, controlam = self.ai.placementtm, self.ai.buildingstm, self.ai.controlam
	for tried = 1, self:nanoCells(builder.UNIT, NANO.metalCost, reach, areaX, areaZ, areaR) do
		local POS = CELLS[NANO_CELLS[tried].i].POS
		defID = self:DefOf(builder, "nano", POS.x, POS.z) --[[@as integer]]
		local key, placeX, placeZ = nil, nil, nil ---@type integer?, number?, number?
		if self:mayDefend(builder, defID, POS.x, POS.z) then
			key, placeX, placeZ = placementtm:PlaceNear("outpost", defID, builder.id, builder.UNIT, POS.x, POS.z, "G")
		end
		if key then
			local metal, towers = self:coverMetal(placeX, placeZ, reach)
			if metal > NANO.metalCost and controlam:SafeTo(builder.UNIT, builder.id, placeX, placeZ) then
				builder:Build("frontnano", key, defID, placeX, placeZ)
				builder.need = "frontnano"
				if DebugGM.BLACKBOX then
					local text = "towers=%d metal=%d x=%d z=%d income=%.1f tried=%d"
					text = string.format(text, towers, metal, placeX, placeZ, income, tried)
					DebugGM.BB(spGetGameFrame(), self.teamId, "frontnano", text)
				end
				return true
			end
			buildingstm:Release(key, builder.id)
		end
	end
	return false
end

local function never() --of two cells as good, the one found first
	return false
end

--the cells for a nano turret of the front, the best first, in NANO_CELLS: how many. Of the cells around our towers of the
--ground finished that no nano reaches (the cell of each and the 8 next to it), the ones whose middle has within reach more
--than cost of metal of these towers (coverMetal), behind the line (TacticTM:BehindLine; any without a line) and out of the
--fire of the known enemy towers (EnemyAM, static). Order 64: with areaR, only a cell whose middle is within it of areaX,
--areaZ (the commander at the front, CommanderTM:lineNano)
function BuildersTM:nanoCells(BUILDER, cost, reach, areaX, areaZ, areaR)
	local grid, tactictm, enemyam, count = self.ai.gridgm, self.ai.tactictm, self.ai.enemyam, 0
	for cell in pairs(NANO_SEEN) do
		NANO_SEEN[cell] = nil
	end
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		local i = CARD.finished and CARD.x and Toolbox.GuardRange(CARD.UNIT) > 0 and grid:RawPosToIndex(CARD.x, CARD.z)
		if i and not self:nanoWithin(CARD.x, CARD.z, reach) then
			local NEXT = grid.NEIGHBOURS[i]
			for n = 0, #NEXT do
				local cell = n == 0 and i or NEXT[n]
				local POS = grid.CELLS[cell].POS
				local inArea = not areaR or (POS.x - areaX) ^ 2 + (POS.z - areaZ) ^ 2 <= areaR * areaR
				local metal = inArea and not NANO_SEEN[cell] and self:coverMetal(POS.x, POS.z, reach) or 0
				NANO_SEEN[cell] = true
				if metal > cost and tactictm:BehindLine(POS.x, POS.z) ~= false then
					if enemyam:ThreatParts(BUILDER, cell) <= 0 then
						count = count + 1
						local CELL = NANO_CELLS[count] or {}
						NANO_CELLS[count], CELL.i, CELL.score = CELL, cell, metal
					end
				end
			end
		end
	end
	Utility.Sort(NANO_CELLS, count, never)
	return count
end

--the metal of our towers of the ground finished within reach of x, z that no nano turret of ours reaches, and how many
function BuildersTM:coverMetal(x, z, reach)
	local metal, towers = 0, 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, TURRET_KEY)) do
		local ground = CARD.finished and CARD.x and Toolbox.GuardRange(CARD.UNIT) > 0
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

--where a builder that flees from x, z finds shelter (order 95): the nano turret of ours finished closest to it, closer
--than reach (the middle of the base), that it reaches and where it would be back (StayRatio): it repairs who guards it.
--Its card, nil if none
function BuildersTM:shelter(builder, x, z, reach)
	local mapgm, controlam = self.ai.mapgm, self.ai.controlam
	local best, least = nil, reach * reach ---@type table?, number
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, NANO_KEY)) do
		local distance = CARD.x and CARD.finished and Toolbox.DistanceSquared(x, z, CARD.x, CARD.z) or math.huge
		if distance < least and mapgm:Reachable(builder.UNIT.mtype, x, z, CARD.x, CARD.z) then
			local ratio = controlam:StayRatio(builder.UNIT, CARD.x, CARD.z, self.teamId, builder.id)
			if not ratio or ratio >= ControlAM.SAFE_ENTER then
				best, least = CARD, distance
			end
		end
	end
	return best
end

-- the armed towers of StaticTM: the order to the builder (order 91)

--the tower of the place won by the army (StaticTM:PushTower) at x, z made by the builder (victoryTower): true if taken
function BuildersTM:mexTower(builder, x, z)
	local start = self:clock()
	local key, defID, placeX, placeZ = self.ai.statictm:PushTower(builder, x, z)
	self:lap("pair", start)
	if not key then
		return false
	end
	builder:Build("defence", key, defID, placeX, placeZ)
	return true
end

--the big tower left alone (resumeTower), else the tower of StaticTM:LineTower, made by the builder: true if taken
function BuildersTM:frontTower(builder, urgent)
	local start = self:clock()
	local resumed = self:resumeTower(builder)
	self:lap("resume", start)
	if resumed then
		return true
	end
	local key, defID, x, z = self.ai.statictm:LineTower(builder, urgent)
	if not key then
		return false
	end
	builder:Build("defence", key, defID, x, z)
	builder.need = urgent and "static:hole" or "static:tower"
	return true
end

--it is the last look for a job of assign: no place where an order failed is left to look at again, and with no job the
--builder waits
function BuildersTM:lastLook()
	local buildingstm = self.ai.buildingstm
	return buildingstm.choice == 2 or not buildingstm:HasFailed()
end

--the gun of the kind of FactionLists made by the builder in place of the wait (order 131, pandaro), at the place of
--StaticTM:GunPlace: true if taken. Never on a place where an order failed: it would be the best one again.
--"[SGO bb] <frame> <team> plasma unit=12 level=2 def=armamb x=1500 z=2300 metal=1220 ms=0.42": the metal of the known enemy
--towers in range of the place, the milliseconds of the search
function BuildersTM:gunJob(builder, kind)
	local defID = self:DefOf(builder, kind)
	if not defID then
		return false
	end
	local start = self:clock()
	self.ai.buildingstm:LastChoice(0)
	local key, x, z, metal = self.ai.statictm:GunPlace(builder, defID)
	if not key then
		return false
	end
	builder:Build("defence", key, defID, x, z)
	builder.need = "plasma"
	if start then
		local text = "unit=%d level=%d def=%s x=%d z=%d metal=%d ms=%.2f"
		local level, name = LotsGM.IsAdvanced(builder.UNIT) and 2 or 1, self.ai.armygm.DEFS[defID].name
		text = string.format(
			text,
			builder.id,
			level,
			name,
			x,
			z,
			metal,
			spDiffTimers(spGetTimerMicros(), start, true, true)
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "plasma", text)
	end
	return true
end

--the antiair tower of the builder (StaticTM:Antiair): true if taken. Order 108 (pandaro): a job of the list of its post
--(ecoJob, expansionJob, staticJob, advancedJob), after one of the others (airJobDone), never the first nor two in a row; a
--helper, the commander and one fled make none. Who expands looks once after its extractor, there
function BuildersTM:AntiairJob(builder)
	if not builder.airAfter or builder.airAfter ~= builder.post or self.ai.alliesam:Fled(builder.id) then
		return false
	end
	local where, key, defID, x, z = self.ai.statictm:Antiair(builder)
	if where or self:Expands(builder) then
		builder.airAfter = nil
	end
	if not where then
		return false
	end
	builder:Build("defence", key, defID, x, z)
	builder.need, builder.antiair = "antiair:" .. where, true
	return true
end

--the card of the building of the job of the builder, made by it (not helped nor reclaimed), finished and alive; nil if none
function BuildersTM:builtByItself(builder)
	local job = builder.job
	local own = builder.buildingID and job ~= "assist" and job ~= "reclaim"
	local CARD = own and self.ai.alliesam:Unit(builder.buildingID) ---@type table?
	return CARD and CARD.finished and not CARD.dead and CARD or nil
end

--the job of the builder is over (Ready): if it is a job of its post, a building made by it, an antiair tower may be next
--(AntiairJob). Of who expands only an extractor or a geothermal: its towers and its radar go with it
function BuildersTM:airJobDone(builder)
	local job, CARD = builder.job, self:builtByItself(builder)
	if not CARD or builder.antiair then
		return
	elseif not self:Expands(builder) or job == "mex" or job == "mex2" or job == "geo" then
		builder.airAfter, builder.airX, builder.airZ = builder.post, CARD.x, CARD.z
	end
end

--the radar of the static (order 58): the first of PlacementTM:RadarPlaces that it reaches and can take (block 2: one
--refused, the next); the radar of the base in a cell of the role mix near the middle of the base, the others in a cell
--of the role outpost (tryOutpost). A line radar; if the first is refused, a line radarno with why (RadarNo)
function BuildersTM:staticRadar(builder)
	local defID = self:DefOf(builder, "radar")
	local x, _, z = spGetUnitPosition(builder.id)
	if not defID or not x then
		return false
	end
	for n, PLACE in ipairs(self.ai.placementtm:RadarPlaces(defID)) do
		local kind, placeX, placeZ = PLACE.kind, PLACE.x, PLACE.z
		local who = kind == "base" and "base" or "static"
		local taken, why = false, "reach" ---@type boolean, string?
		local reached = self.ai.mapgm:Reachable(builder.UNIT.mtype, x, z, placeX, placeZ)
		if reached and kind == "base" then
			local baseID = self:DefOf(builder, "radar", placeX, placeZ) --[[@as integer]]
			taken, why = self:tryPlace(builder, "radar", baseID, "mix"), "place"
		elseif reached then
			taken, why = self:tryOutpost(builder, "radar", placeX, placeZ)
		end
		if taken then
			self:radarLine(builder, who, kind, PLACE.distance)
			return true
		elseif n == 1 then
			self:RadarNo(builder, who, kind, placeX, placeZ, PLACE.distance, why)
		end
	end
	return false
end

--the radar of who has just made an extractor (pairStart), an expander or the commander, in the opening too (block 2,
--pandaro: at once on their extractor), before its other jobs (assign): there, if the extractor is far enough from every
--radar (PlacementTM:RadarGap). Asked once, after its tower if it has one (pairJob), and only while it is still
--there, within its build distance: nobody walks for it. Refused (a line radarno), or left by who fled, it is a place for
--the others (RadarPlaces). A line radar. True if taken
function BuildersTM:expanderRadar(builder)
	local alliesam, defID = self.ai.alliesam, self:DefOf(builder, "radar")
	if not builder.pairID or builder.pairNext or alliesam:Fled(builder.id) then
		return false
	end
	local CARD = alliesam:Unit(builder.pairID) ---@type table?
	builder.pairID = false
	local made = CARD and CARD.finished and not CARD.dead and builder.pairJob == "mex"
	local x, _, z = spGetUnitPosition(builder.id)
	if not CARD or not made or not x or not defID then
		return false
	end
	local mexX, mexZ = CARD.x, CARD.z
	local there = Toolbox.Distance(x, z, mexX, mexZ) <= (builder.UNIT.buildDistance or 0) + (CARD.UNIT.radius or 0)
	local distance = there and self.ai.placementtm:RadarGap(defID, mexX, mexZ)
	if not distance then
		return false
	end
	local who = builder.isCommander and "commander" or "expander"
	local taken, why = self:tryOutpost(builder, "radar", mexX, mexZ)
	if not taken then
		self:RadarNo(builder, who, "mex", mexX, mexZ, distance, why)
		return false
	end
	builder.need = "radar"
	self:radarLine(builder, who, "mex", distance)
	return true
end

--order 68 (pandaro: «if they vanish, cover the area with a radar»): a radar near x, z (the control point
--on a leak whose blob was lost, TacticTM:leakRadar), if no radar of the alliance reaches it
--(AlliesAM:RadarDistance: built, under way, or one that a builder of the alliance goes to make). By the free builder of level 1 closest to it that reaches it
--(waiting, helping or following; not the commander, an engineer, an eco builder, one fled home, nor one with the pair of
--its extractor), in a cell of the role outpost (tryOutpost, as
--expanderRadar). The builder, nil if none (none free, no place, one beyond the line (as every fixed radar: tryOutpost), or not safe for it: ControlAM:SafeTo); and true if a radar reaches x, z. A line radar.
--Order 84: x, z where the blob was last; the radar goes on the free place closest to nearX, nearZ (our building of the
--post of the leak) from which its reach gets to x, z: the place of the outpost (PlacementTM:PlaceNear) closest to the
--point of the way from x, z to nearX, nearZ at the reach from x, z (nearX, nearZ itself if within it); if that place does
--not reach x, z, the one closest to x, z
function BuildersTM:LeakRadar(x, z, nearX, nearZ)
	local defID = self.DEFS.radar --its reach is the one of every side
	if not defID then
		return nil, false
	end
	local reach = self.ai.armygm.DEFS[defID].radarDistance or 0
	local placementtm = self.ai.placementtm
	local distance = self.ai.alliesam:RadarDistance(x, z)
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
			and not self.ai.alliesam:Fled(builder.id)
			and builder.post ~= "eco"
			and not builder.pairNext
			and not LotsGM.IsAdvanced(builder.UNIT)
		local far = fit and (unitX - x) ^ 2 + (unitZ - z) ^ 2 or math.huge
		if far < least and self:DefOf(builder, "radar") and mapgm:Reachable(builder.UNIT.mtype, unitX, unitZ, x, z) then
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
	defID = self:DefOf(best, "radar", pointX, pointZ) --[[@as integer]]
	local key, placeX, placeZ = placementtm:PlaceNear("outpost", defID, best.id, best.UNIT, pointX, pointZ)
	if key and (placeX - x) ^ 2 + (placeZ - z) ^ 2 >= reach * reach then
		self.ai.buildingstm:Release(key, best.id)
		key, placeX, placeZ = placementtm:PlaceNear("outpost", defID, best.id, best.UNIT, x, z)
	end
	if not key then --it goes on with what it does, as below
		return nil, false
	end
	local beyond = self.ai.tactictm:Beyond(placeX, placeZ)
	if beyond or not self.ai.controlam:SafeTo(best.UNIT, best.id, placeX, placeZ) then
		self.ai.buildingstm:Release(key, best.id)
		return nil, false
	end
	self:release(best)
	best:Build("radar", key, defID, placeX, placeZ)
	best.need = "radar"
	self:radarLine(best, "leak", "leak", distance)
	return best, false
end

--"[SGO bb] <frame> <team> radar who=static kind=mex unit=12 x=1500 z=2300 d=2400": a radar ordered (order 58): who
--(expander, static, base, commander, leak, opening), the kind of RadarPlaces, where, and how far the closest radar was
function BuildersTM:radarLine(builder, who, kind, distance)
	if DebugGM.BLACKBOX then
		local text = string.format(
			"who=%s kind=%s unit=%d x=%d z=%d d=%d",
			who,
			kind,
			builder.id,
			builder.x or 0,
			builder.z or 0,
			math.min(distance, 99999)
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "radar", text)
	end
end

--"[SGO bb] <frame> <team> radarno who=static kind=mex unit=12 x=1500 z=2300 d=2400 why=mobile": the place x, z of
--RadarPlaces, the first of those asked, was refused for a radar. Why: reach (the builder does not get
--there), cell, place, line, near, tower, mobile, road (tryOutpost). Once for the builder while the place and the reason
--are the same
function BuildersTM:RadarNo(builder, who, kind, x, z, distance, why)
	if builder.radarNoX == x and builder.radarNoZ == z and builder.radarNoWhy == why then
		return
	end
	builder.radarNoX, builder.radarNoZ, builder.radarNoWhy = x, z, why
	if DebugGM.BLACKBOX then
		local text = "who=%s kind=%s unit=%d x=%d z=%d d=%d why=%s"
		text = string.format(text, who, kind, builder.id, x, z, math.min(distance, 99999), tostring(why))
		DebugGM.BB(spGetGameFrame(), self.teamId, "radarno", text)
	end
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
