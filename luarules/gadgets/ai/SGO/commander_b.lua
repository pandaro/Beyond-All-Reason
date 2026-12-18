shard_include("builders_b")

--the commander (order 49, pandaro): a BuildersB (its orders and events), here only what it does after the opening.
--Its steps (nextStep), with a line commander at every change:
--1 expander (order 51): among the free and safe extractors of its lane, of the ones ahead of it (a shorter road to the
--centre of the lane than its own; the centre: the cell of the lane with the highest BuildingsTM:Middle) the one with
--the shortest road from it; with none ahead, the one with the shortest road (expand); without one, the towers of the
--line as before (frontNano, frontTower). It leaves the expansion, never to come back, at the first of: the expanders of
--level 1 all there (BuildersTM:ExpandersFull); an enemy tower between it and the advance: in expand, the first
--extractor in that order not stopped by a mobile enemy is under the fire of a known enemy tower of the ground, or its
--road is (PlacementTM:SafeRoad, static; towerAhead)
--2 army (order 59, pandaro: its job is to stay with its units): its place behind the army (MilitaryTM:Behind), never
--farther than its build distance from the unit of the army closest to it (armyPlace), by FIGHT; its jobs only in the
--area of the army from there (its radius), the first it can do (armyJob): with the army arrived at the goal of the
--push the extractor of the spot, if no builder of level 1 goes with the push nor is in the area (that one makes it);
--an LLT by the vote, only the cells of the area (armyTower); the radar of RadarPlace; else FIGHT at its place. A construction started is
--finished, but not with the army back (it leaves it). With the army back or no unit of it: the jobs of the static
--(BuildersTM:staticJob).
--A point of the front line of the alliance as expander (AlliesAM:CommanderAt, BuildingsTM:makeLine).
--It flees as every builder (BuildersTM:flee, order 50)
--The dgun (order 52, pandaro), at every turn, at any step and fleeing too (dgun): see there; why it does not fire, in
--the black box (order 53, dgunNo)
CommanderB = class(BuildersB)

local STEPS = { "expansion", "army" } --the names of the steps, for the lines

local spGetUnitPosition = Spring.GetUnitPosition
local spGetTeamResources = Spring.GetTeamResources
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spGetUnitDefID = Spring.GetUnitDefID
local spGetGameFrame = Spring.GetGameFrame

function CommanderB:Name()
	return "CommanderB"
end

function CommanderB:internalName()
	return "commanderb"
end

function CommanderB:Init()
	self.step = 1 ---@type integer its step (see the top)
	self.SPOTS, self.COST = {}, {} ---@type integer[], (number|false)[] the spots of its lane and their roads (expand)
	self.AHEAD = {} ---@type boolean[] the spot is ahead of it (expand)
	self.towerAhead = false ---@type boolean expand found an enemy tower between it and its next extractor
	--the dgun: the allies by it (x, z, metal; stripMetal), and the shot given, for its line (dgunLine)
	self.NEAR_X, self.NEAR_Z, self.NEAR_M = {}, {}, {} ---@type number[], number[], number[]
	self.DGUN_PARAMS = { 0, CMD.MANUALFIRE, 0, 0 } ---@type number[] of CMD.INSERT: first, the command, no option, target
	self.dgunID = nil ---@type integer? the target of the shot given
	self.dgunFrame, self.dgunSeen = 0, false ---@type integer, boolean when given, and its command seen
	self.dgunName, self.dgunMetal, self.dgunAllies, self.dgunEnergy = "", 0, 0, 0 ---@type string, number, number, number
	self.DGUN_IN = {} ---@type table<integer, integer> enemy in the range of the dgun -> the look it was there (dgunNo)
	self.dgunLook = 0 ---@type integer
	self.armyX, self.armyZ = nil, nil ---@type number?, number? where its last FIGHT behind the army went (armyFight)
	self.withArmy = false ---@type boolean its job was taken with the army (armyJob)
	--order 60: the last vote with the army that gave no tower: its place and frame (armyTower); the last staticJob that
	--gave nothing, its frame (staticDue)
	self.voteNoX, self.voteNoZ, self.voteNoFrame = nil, nil, 0 ---@type number?, number?, integer
	self.staticNoFrame = nil ---@type integer?
	BuildersB.Init(self)
end

function CommanderB:OwnerDead() --no more a point of the front line
	self.ai.alliesam:CommanderAt(self.ai.builderstm.teamId, nil, nil)
	if self.dgunID then
		self:dgunLine(self.game:Frame())
	end
	BuildersB.OwnerDead(self)
end

function CommanderB:StepName()
	return STEPS[self.step]
end

--the step that can be now, and why it changes: tower, expanders (out of the expansion)
function CommanderB:nextStep()
	if self.step == 1 then
		local why = self.towerAhead and "tower" or self.ai.builderstm:ExpandersFull() and "expanders" or nil
		if why then
			return 2, why
		end
	end
	return self.step, nil
end

--its turn (BuildersTM:Update), after the opening: out of home its step; with the army back it leaves a job taken with
--the army; then its point of the front line
function CommanderB:Turn(frame)
	if self.ready then
		self:dgun(frame)
	end
	if not self.ready or not self.ai.tactictm:OpeningOver() then
		return
	end
	if not self.home then
		self:stepTurn(frame)
		if self.withArmy and self.ai.militarytm.army == "back" then
			self.withArmy = false
			self.ai.builderstm:release(self)
			self:Wait()
		end
	end
	self:linePoint()
end

function CommanderB:stepTurn(frame)
	local step, why = self:nextStep()
	if step ~= self.step then
		self:stepLine(frame, step, STEPS[step], why)
		self.step = step
		local builderstm = self.ai.builderstm
		builderstm:release(self)
		builderstm:posts(nil)
		builderstm:assign(self)
	end
end

function CommanderB:linePoint() --expander, out of home: the centre of its cell a point of the line; else none
	local x, _, z = spGetUnitPosition(self.id)
	local grid = self.ai.gridgm
	local i = x and not self.home and self.step == 1 and grid:RawPosToIndex(x, z)
	local POS = i and grid.CELLS[i].POS or nil
	self.ai.alliesam:CommanderAt(self.ai.builderstm.teamId, POS and POS.x, POS and POS.z)
end

--its job after the opening, out of home (BuildersTM:roleJob): true. Expander its extractor (expand), else the towers of
--the line as before (order 44: frontNano, frontTower); with the army its jobs there (armyJob); else the jobs of the
--static (staticJob); else to the cell of its section of the line closest to it (BuildingsTM:ClosestFront) if it is not
--in it, where it waits. An enemy tower ahead (towerAhead): it waits for its turn, out of the expansion
function CommanderB:Job()
	local builderstm = self.ai.builderstm
	self.withArmy = false
	if self.step == 1 then
		if self:expand() then
			return true
		elseif self.towerAhead then
			self:Wait()
			self.need = "commander:tower"
			return true
		elseif builderstm:frontNano(self) then
			return true
		elseif builderstm:frontTower(self, true) or builderstm:frontTower(self, false) then
			return true
		end
	elseif not builderstm:EcoAlive() and builderstm:tryT1Again(self) then --order 60: the T1 lab, without an eco
		return true
	elseif self:armyJob() then
		return true
	elseif self:staticJob() then
		return true
	end
	self.armyX = nil
	local x, _, z = spGetUnitPosition(self.id)
	local frontX, frontZ = nil, nil ---@type number?, number?
	if x then
		frontX, frontZ = self.ai.buildingstm:ClosestFront(x, z)
	end
	self:Wait()
	local grid = self.ai.gridgm
	if frontX and grid:RawPosToIndex(frontX, frontZ) ~= grid:RawPosToIndex(x, z) then
		self:Move(frontX, frontZ)
	end
	self.need = "commander:wait"
	return true
end

--its place with the army (order 59): behind it (MilitaryTM:Behind), moved toward the unit of the army closest to it
--until within its build distance of it; with a mobile antiair in the army (order 63), then toward the one closest to
--that place until within its range on the air (towards); x, z, the radius of its area (of Behind) and the distance a place moves before
--its FIGHT is given again; nil with the army back or without units
function CommanderB:armyPlace()
	local militarytm = self.ai.militarytm
	if militarytm.army == "back" then
		return nil
	end
	local x, z, radius, move = militarytm:Behind()
	local LINE = x and militarytm.LINES[0]
	if not LINE then
		return nil
	end
	x, z = self:towards(LINE, x, z, false)
	x, z = self:towards(LINE, x, z, true)
	return x, z, radius, move
end

--x, z moved toward the unit of the army LINE closest to it until within the build distance of the commander; with
--antiair, toward the closest mobile antiair until within its range on the air (order 63); as it is without one
function CommanderB:towards(LINE, x, z, antiair)
	local unitX, unitZ, least, reach = nil, nil, math.huge, self.UNIT.buildDistance or 0 ---@type number?, number?, number, number
	for n = 1, LINE.count do
		local MEMBER = LINE.MEMBERS[n]
		if not antiair or MEMBER.UNIT.category == "antiair" then
			local memberX, memberZ = MEMBER:Position()
			local distance = memberX and Toolbox.DistanceSquared(x, z, memberX, memberZ) or math.huge
			if distance < least then
				unitX, unitZ, least = memberX, memberZ, distance
				reach = antiair and MEMBER.UNIT.RANGE.A or reach
			end
		end
	end
	if unitX and least > reach * reach then
		local far = math.sqrt(least)
		x, z = unitX + (x - unitX) * reach / far, unitZ + (z - unitZ) * reach / far
	end
	return x, z
end

--its job with the army (see the top): true if it has one, FIGHT at its place too; false without the army
function CommanderB:armyJob()
	local x, z, radius, move = self:armyPlace()
	if not x then
		return false
	end
	local builderstm = self.ai.builderstm
	if self:armyMex(x, z, radius) or self:armyTower(x, z, radius, move) or self:armyRadar(x, z, radius) then
		self.withArmy, self.armyX = true, nil
		return true
	end
	self:Wait()
	self.need = "commander:army"
	local unitX, _, unitZ = spGetUnitPosition(self.id)
	local moved = not self.armyX or Toolbox.DistanceSquared(x, z, self.armyX, self.armyZ) > move * move
	if moved or unitX and self.ai.militarytm:WorkNear(self, unitX, unitZ) then
		self.armyX, self.armyZ = x, z
		self:Fight(x, z)
	end
	return true
end

--the extractor of the spot of the push, the army arrived (order 59): free, in the area, no builder of level 1 with the
--push (BuildersTM.pushExpanderID) nor in the area; true if taken
function CommanderB:armyMex(x, z, radius)
	local militarytm, buildingstm, builderstm = self.ai.militarytm, self.ai.buildingstm, self.ai.builderstm
	local k, defID = militarytm.pushArrived and militarytm.pushSpot, builderstm.DEFS.mex
	if not k or not defID or buildingstm.SPOT_STATE[k] ~= 0 or builderstm.pushExpanderID then
		return false
	end
	local spotX, spotZ = buildingstm:SpotAt(k)
	if Toolbox.DistanceSquared(x, z, spotX, spotZ) > radius * radius or not builderstm:builds(self, defID) then
		return false
	end
	for _, builder in ipairs(builderstm.LIST) do
		local builderX, _, builderZ = spGetUnitPosition(builder.id)
		local level1 = not builder.isCommander and not TacticTM.IsAdvanced(builder.UNIT) and builder.ready
		if level1 and builderX and Toolbox.DistanceSquared(x, z, builderX, builderZ) <= radius * radius then
			return false
		end
	end
	local key, placeX, placeZ = buildingstm:TakeSpot(k, defID, self.id)
	if not key then
		return false
	end
	self:Build("mex", key, defID, placeX, placeZ)
	self.need = "commander:mex"
	return true
end

--an LLT by the vote in the area (order 59): the pairs from the best (BuildersTM:Vote, only the LLT) of the cells whose
--middle is within radius of x, z (order 60: the others never voted, BuildersTM:addCell); as frontTower, a cell it may
--make (mayDefend), safe (safeTower), with a free place (PlacementTM:PlaceInCell); true if taken, a line towervote.
--Order 60: a vote with no tower is not made again before the place moved more than move or HELP_RECHECK passed
function CommanderB:armyTower(x, z, radius, move)
	local builderstm, placementtm, grid = self.ai.builderstm, self.ai.placementtm, self.ai.gridgm
	local defID = builderstm.DEFS.llt
	if not defID or not builderstm:builds(self, defID) then
		return false
	end
	local frame = spGetGameFrame()
	local noX, noZ = self.voteNoX, self.voteNoZ
	local recent = frame - self.voteNoFrame < BuildersTM.HELP_RECHECK
	if noX and recent and Toolbox.DistanceSquared(x, z, noX, noZ) <= move * move then
		return false
	end
	self.voteNoX, self.voteNoZ, self.voteNoFrame = x, z, frame
	builderstm.voteAreaX, builderstm.voteAreaZ, builderstm.voteAreaR = x, z, radius
	local count = builderstm:Vote(self, defID)
	builderstm.voteAreaR = nil
	for n = 1, count do
		local i = builderstm.VOTES[n].i
		local POS = grid.CELLS[i].POS
		if builderstm:mayDefend(self, defID, POS.x, POS.z) and builderstm:safeTower(self, POS.x, POS.z) then
			local key, placeX, placeZ = placementtm:PlaceInCell("outpost", defID, self.id, self.UNIT, i, "G")
			if key then
				self:Build("defence", key, defID, placeX, placeZ)
				self.need = "commander:llt"
				placementtm:Taken()
				builderstm:voteLine(n, count, false, self)
				self.voteNoX = nil
				return true
			end
		end
	end
	return false
end

--the jobs of the static (BuildersTM:staticJob), with the army back or no unit of it; order 60: after one look with
--nothing (two votes of the towers), not again before HELP_RECHECK. True if taken
function CommanderB:staticJob()
	local frame = spGetGameFrame()
	if self.staticNoFrame and frame - self.staticNoFrame < BuildersTM.HELP_RECHECK then
		return false
	elseif self.ai.builderstm:staticJob(self) then
		self.staticNoFrame = nil
		return true
	end
	self.staticNoFrame = frame
	return false
end

--the radar of RadarPlace in the area (order 59), with the economy of the radar of the static; true if taken
function CommanderB:armyRadar(x, z, radius)
	local builderstm = self.ai.builderstm
	local defID = builderstm.DEFS.radar
	if not defID or not builderstm:builds(self, defID) or not builderstm:staticEconomy("radar") then
		return false
	end
	local kind, placeX, placeZ, distance, value = builderstm:RadarPlace(defID)
	if not kind or Toolbox.DistanceSquared(x, z, placeX, placeZ) > radius * radius then
		return false
	elseif not builderstm:tryOutpost(self, "radar", placeX, placeZ) then
		return false
	end
	self.need = "commander:radar"
	builderstm:radarLine(self, "commander", kind, distance, value)
	return true
end

--the extractor of the expander (see the top): of the free spots of its lane (BuildingsTM:Spots) the ones ahead first,
--then the others, of each the shortest road from it first, that has a road with no threat (PlacementTM:SafeRoad); one
--stopped by a mobile enemy is left for the next, one by an enemy tower ends the expansion (towerAhead, false). Before
--the areas the next extractor of the others (BuildersTM:expanderMex). True if taken
function CommanderB:expand()
	local builderstm, buildingstm = self.ai.builderstm, self.ai.buildingstm
	local defID = builderstm.DEFS.mex
	local x, _, z = spGetUnitPosition(self.id)
	if not defID or not x or not builderstm:builds(self, defID) then
		return false
	end
	local centreX, centreZ = self:laneCentre()
	if not centreX then
		return builderstm:expanderMex(self)
	end
	local SPOTS, COST, AHEAD, count = self.SPOTS, self.COST, self.AHEAD, 0
	local pathgm, mtype, allyId = self.ai.pathgm, self.UNIT.mtype, self.ai.allyId
	local threatam, grid = self.ai.threatam, self.ai.gridgm
	local mine = pathgm:RoadLength(mtype, allyId, x, z, centreX, centreZ)
	for n = 1, buildingstm:Spots(self.UNIT, x, z, SPOTS, nil, nil, nil, true) do
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
		if buildingstm:InLane(spotX, spotZ) then
			count = count + 1
			SPOTS[count] = SPOTS[n]
			COST[count] = pathgm:RoadLength(mtype, allyId, x, z, spotX, spotZ)
			AHEAD[count] = pathgm:RoadLength(mtype, allyId, spotX, spotZ, centreX, centreZ) < mine
		end
	end
	for _ = 1, count do --the ones ahead first, the shortest first; one tried is false
		local best = 0
		for n = 1, count do
			local before = best == 0 or AHEAD[n] and not AHEAD[best]
			if COST[n] and (before or AHEAD[n] == AHEAD[best] and COST[n] < COST[best]) then
				best = n
			end
		end
		COST[best] = false
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[best])
		local static = threatam:ThreatParts(self.UNIT, grid:RawPosToIndex(spotX, spotZ))
		local road, threat = nil, static > 0 and "static" or nil ---@type integer?, string?
		if not threat then
			road, threat = self.ai.placementtm:SafeRoad(self.UNIT, x, z, spotX, spotZ)
		end
		if threat == "static" then
			self.towerAhead = true
			return false
		elseif road then
			local key
			key, spotX, spotZ = buildingstm:TakeSpot(SPOTS[best], defID, self.id)
			if key then
				self:Build("mex", key, defID, spotX, spotZ)
				self.need = "expansion"
				return true
			end
		end
	end
	return false
end

--the centre of the cell of its lane with the highest Middle, the first of two; nil before the areas
function CommanderB:laneCentre()
	local buildingstm, grid = self.ai.buildingstm, self.ai.gridgm
	local best, most = nil, -1 ---@type integer?, number
	for i = 1, buildingstm.areaMade and grid.gridArea or 0 do
		if buildingstm.LANE[i] then
			local middle = buildingstm:Middle(i)
			if middle > most then
				best, most = i, middle
			end
		end
	end
	if not best then
		return nil
	end
	local POS = grid.CELLS[best].POS
	return POS.x, POS.z
end

--the dgun (order 52, pandaro). A shot given waits for its command (CMD.MANUALFIRE) to come and go, BuildersTM.ORDER_GRACE
--frames at most for it to come; then its line dgun. Else it fires with more energy stored than a shot costs, at the
--known enemy of the ground (EnemyAM LIST with its type and a place: not of the air, not under the water, not a
--commander, to whom the dgun does no harm) within the range of the dgun of the most metal whose strip (stripMetal) has no
--more metal of the alliance than it; the first of two. The shot goes in front of its orders (CMD.INSERT at 0), so after
--it the commander goes on with them: its job, its place promised and its building stay
function CommanderB:dgun(frame)
	if self.dgunID then
		local firing = spGetUnitCurrentCommand(self.id) == CMD.MANUALFIRE
		self.dgunSeen = self.dgunSeen or firing
		if firing or not self.dgunSeen and frame - self.dgunFrame <= BuildersTM.ORDER_GRACE then
			self:dgunNo(frame, "pending", 0, 0)
			return
		end
		self:dgunLine(frame)
	end
	local UNIT = self.UNIT
	local range, cost = UNIT.dgunRange or 0, UNIT.dgunCost or 0
	local energy = range > 0 and spGetTeamResources(self.ai.id, "energy") or 0
	local x, _, z = spGetUnitPosition(self.id)
	if energy <= cost or not x then
		self:dgunNo(frame, "energy", energy, 0)
		return
	end
	local near = self:nearAllies(x, z, range + (UNIT.dgunHalf or 0))
	local BEST, most, allies = nil, 0, 0 ---@type table?, number, number
	for _, ENEMY in ipairs(self.ai.enemyam.LIST) do
		local TARGET = ENEMY.UNIT
		local can = ENEMY.id and ENEMY.x and TARGET and TARGET.mtype ~= "air" and TARGET.mtype ~= "sub"
		if can and TARGET.category ~= "commander" and (TARGET.metalCost or 0) > most then
			if (ENEMY.x - x) ^ 2 + (ENEMY.z - z) ^ 2 <= range * range then
				local metal = self:stripMetal(near, x, z, ENEMY.x, ENEMY.z)
				if metal <= TARGET.metalCost then
					BEST, most, allies = ENEMY, TARGET.metalCost, metal
				end
			end
		end
	end
	if BEST then
		self.dgunID, self.dgunFrame, self.dgunSeen = BEST.id, frame, false
		self.dgunName, self.dgunMetal, self.dgunAllies, self.dgunEnergy = BEST.UNIT.name, most, allies, energy
		self.DGUN_PARAMS[4] = BEST.id
		self.game:GiveOrder(self.id, CMD.INSERT, self.DGUN_PARAMS, CMD.OPT_ALT, "1-1")
	end
	self:dgunNo(frame, not BEST and "look" or nil, energy, near)
end

--order 53, the black box only: a line dgunno for every real enemy (the engine, not EnemyAM) mobile of the ground, not
--a commander, that comes within the range of the dgun (it was not there at the look before) while no shot is given:
--why (pending: a shot waits for its command; energy: not more than a shot costs; with look, of the enemy: type, EnemyAM
--does not know its type; place, EnemyAM has no place of it, or one out of the range; allies, the metal of the alliance
--in its strip is more than its own; other). why nil: a shot is given, no line; near: the allies of nearAllies
function CommanderB:dgunNo(frame, why, energy, near)
	local range = self.UNIT.dgunRange or 0
	local x, _, z = spGetUnitPosition(self.id)
	if not DebugGM.BLACKBOX or range <= 0 or not x then
		return
	end
	self.dgunLook = self.dgunLook + 1
	local IN, look, allyId, DEFS = self.DGUN_IN, self.dgunLook, self.ai.allyId, self.ai.armygm.DEFS
	for _, id in ipairs(spGetUnitsInCylinder(x, z, range) or {}) do --CAUTION: a table, the black box only
		local TARGET = spGetUnitAllyTeam(id) ~= allyId and DEFS[spGetUnitDefID(id) or 0] ---@type table|false
		local ground = TARGET and not TARGET.isImmobile and TARGET.mtype ~= "air" and TARGET.mtype ~= "sub"
		if ground and TARGET.category ~= "commander" then
			local enters = IN[id] ~= look - 1
			IN[id] = look
			if enters and why then
				self:dgunNoLine(frame, id, TARGET, why, energy, near, x, z)
			end
		end
	end
	for id, seen in pairs(IN) do
		if seen ~= look then
			IN[id] = nil
		end
	end
end

--"[SGO bb] <frame> <team> dgunno unit=10 target=500 def=leghelios metal=160 distance=200 why=allies allies=240
--energy=1800" (dgunNo); with look, the reason of the enemy
function CommanderB:dgunNoLine(frame, id, TARGET, why, energy, near, x, z)
	local targetX, _, targetZ = spGetUnitPosition(id)
	local ENEMY = self.ai.enemyam.ENEMIES[id]
	local range, allies = self.UNIT.dgunRange, 0
	if why == "look" then
		why = "other"
		if not ENEMY or not ENEMY.UNIT then
			why = "type"
		elseif not ENEMY.x or (ENEMY.x - x) ^ 2 + (ENEMY.z - z) ^ 2 > range * range then
			why = "place"
		else
			allies = self:stripMetal(near, x, z, ENEMY.x, ENEMY.z)
			why = allies > (TARGET.metalCost or 0) and "allies" or why
		end
	end
	local distance = targetX and math.sqrt((targetX - x) ^ 2 + (targetZ - z) ^ 2) or 0
	local text = string.format(
		"unit=%d target=%d def=%s metal=%d distance=%d why=%s allies=%d energy=%d",
		self.id,
		id,
		TARGET.name,
		TARGET.metalCost or 0,
		distance,
		why,
		allies,
		energy
	)
	DebugGM.BB(frame, self.ai.builderstm.teamId, "dgunno", text)
end

--the units of the alliance but itself within reach of x, z: in NEAR_X, NEAR_Z, NEAR_M (a building at the place of its
--card, a mobile unit where it is now; its whole metal); how many
function CommanderB:nearAllies(x, z, reach)
	local NX, NZ, NM, count = self.NEAR_X, self.NEAR_Z, self.NEAR_M, 0
	for _, CARD in ipairs(self.ai.alliesam.ALL) do
		local unitX, unitZ = CARD.x, CARD.z
		if not CARD.UNIT.isImmobile then
			unitX, _, unitZ = spGetUnitPosition(CARD.id)
		end
		if CARD.id ~= self.id and unitX and (unitX - x) ^ 2 + (unitZ - z) ^ 2 <= reach * reach then
			count = count + 1
			NX[count], NZ[count], NM[count] = unitX, unitZ, CARD.UNIT.metalCost or 0
		end
	end
	return count
end

--the metal of the first near allies of nearAllies in the strip of a shot from x, z toward toX, toZ: as long as the range
--of the dgun from x, z, its half width dgunHalf on each side of the line (a unit by its middle)
function CommanderB:stripMetal(near, x, z, toX, toZ)
	local length = math.sqrt((toX - x) ^ 2 + (toZ - z) ^ 2)
	local UNIT = self.UNIT
	local alongX, alongZ = length > 0 and (toX - x) / length or 1, length > 0 and (toZ - z) / length or 0
	local metal = 0
	for n = 1, near do
		local dx, dz = self.NEAR_X[n] - x, self.NEAR_Z[n] - z
		local along = dx * alongX + dz * alongZ
		if along >= 0 and along <= UNIT.dgunRange and math.abs(dx * alongZ - dz * alongX) <= UNIT.dgunHalf then
			metal = metal + self.NEAR_M[n]
		end
	end
	return metal
end

--the line dgun of the shot given: its target, its metal, the metal of the alliance in its strip, the energy stored, the
--command seen (given) and the target dead or dying since (hit)
function CommanderB:dgunLine(frame)
	if DebugGM.BLACKBOX then
		local text = string.format(
			"unit=%d target=%d def=%s metal=%d allies=%d energy=%d given=%d hit=%d",
			self.id,
			self.dgunID,
			self.dgunName,
			self.dgunMetal,
			self.dgunAllies,
			self.dgunEnergy,
			self.dgunSeen and 1 or 0,
			spGetUnitIsDead(self.dgunID) ~= false and 1 or 0
		)
		DebugGM.BB(frame, self.ai.builderstm.teamId, "dgun", text)
	end
	self.dgunID = nil
end

--a line commander: its step changes (why: tower, expanders)
function CommanderB:stepLine(frame, step, name, why)
	if DebugGM.BLACKBOX then
		local text = "unit=%d step=%d name=%s from=%d why=%s leader=0"
		local line = string.format(text, self.id, step, name, self.step, why)
		DebugGM.BB(frame, self.ai.builderstm.teamId, "commander", line)
	end
end
