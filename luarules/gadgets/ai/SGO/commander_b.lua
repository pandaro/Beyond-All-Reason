shard_include("builders_b")

--the commander (order 49, pandaro): a BuildersB (its orders and events), here only what it does after the opening.
--Its steps, the highest one that can be (nextStep), with a line commander at every change:
--1 expander (order 51), after a tower on the hole of the home while it is open (BuildersTM:homeJob, order 57): among the free and safe extractors of its lane, of the ones ahead of it (a shorter road to the
--centre of the lane than its own; the centre: the cell of the lane with the highest BuildingsTM:Middle) the one with
--the shortest road from it; with none ahead, the one with the shortest road (expand); without one, the towers of the
--line as before (frontNano, frontTower). It leaves the expansion, never to come back, at the first of: the expanders of
--level 1 all there (BuildersTM:ExpandersFull); an enemy tower between it and the advance: in expand, the first
--extractor in that order not stopped by a mobile enemy is under the fire of a known enemy tower of the ground, or its
--road is (PlacementTM:SafeRoad, static; towerAhead)
--2 static: the jobs of the static (BuildersTM:staticJob), when there is no static of level 1 to help
--3 it helps (follows) the static of level 1; 4 the builder of level 2 of the extractors; 5 the static of level 2
--6 the helpers of the static of level 2, of level 1 and 2 together, have at least its buildpower: it leaves the front
--and helps the builder of level 2 of the eco; it stays while the two of level 2 are there
--The one it follows dead, fled or without a job: the highest step that can be, else 2 (the static).
--A point of the front line of the alliance as expander or static (AlliesAM:CommanderAt, BuildingsTM:makeLine).
--It flees as every builder (BuildersTM:flee, order 50)
--The dgun (order 52, pandaro), at every turn, at any step and fleeing too (dgun): see there; why it does not fire, in
--the black box (order 53, dgunNo)
--It repairs an area (order 52, pandaro; repairCase): with the push, behind its group; wounded, with wounded units of
--ours around; fled home, arrived, with wounded units around. Not fleeing, not expander
CommanderB = class(BuildersB)

local STEPS = { "expansion", "static", "static1", "t2mex", "t2static", "t2eco" } --the names of the steps, for the lines

local spGetUnitPosition = Spring.GetUnitPosition
local spGetTeamResources = Spring.GetTeamResources
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spGetUnitDefID = Spring.GetUnitDefID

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
	self.repairing = nil ---@type string? the case of its repair: push, wounded, back (repairCase)
	self.repairX, self.repairZ = nil, nil ---@type number?, number? where its last order of repair went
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

--the builder that it follows at the step, if it leads; nil
function CommanderB:leaderAt(step)
	local builderstm = self.ai.builderstm
	local leader = nil ---@type table?
	if step == 3 then
		leader = builderstm.static1
	elseif step == 4 then
		leader = builderstm.t2Mex
	elseif step == 5 then
		leader = builderstm.t2Static
	elseif step == 6 then
		leader = builderstm.t2Eco
	end
	return builderstm:leads(leader) and leader or nil
end

--the step that can be now, and why it changes: tower, expanders (out of the expansion), up, down
function CommanderB:nextStep()
	local builderstm = self.ai.builderstm
	if self.step == 1 then
		local why = self.towerAhead and "tower" or builderstm:ExpandersFull() and "expanders" or nil
		if not why then
			return 1, nil
		end
		return self:highestStep(), why
	end
	local step = self:highestStep()
	local t2Static = builderstm.t2Static
	if self.step == 6 and t2Static and builderstm.BUILDERS[t2Static.id] == t2Static and self:leaderAt(6) then
		step = 6 --it stays while the two of level 2 are there
	end
	return step, step > self.step and "up" or "down"
end

function CommanderB:highestStep() --the highest of the steps 2 to 6 that can be
	local builderstm = self.ai.builderstm
	local t2Static = self:leaderAt(5)
	local power = t2Static and builderstm:helpPower(t2Static, self) or 0
	if t2Static and self:leaderAt(6) and power >= (t2Static.UNIT.buildSpeed or 0) then
		return 6
	end
	for step = 5, 3, -1 do
		if self:leaderAt(step) then
			return step
		end
	end
	return 2
end

--its turn (BuildersTM:Update), after the opening: out of home its step, a new step or another one to follow a new job;
--then its point of the front line
function CommanderB:Turn(frame)
	if self.ready then
		self:dgun(frame)
	end
	if not self.ready or not self.ai.tactictm:OpeningOver() then
		return
	end
	local case, x, z, radius, move = self:repairCase()
	if case then
		self:repair(frame, case, x, z, radius, move)
	elseif self.repairing then
		self:repairEnd(frame)
	elseif not self.home then
		self:stepTurn(frame)
	end
	self:linePoint()
end

function CommanderB:stepTurn(frame)
	local step, why = self:nextStep()
	local builderstm = self.ai.builderstm
	if step ~= self.step then
		if DebugGM.BLACKBOX then
			local leader = self:leaderAt(step)
			local text = string.format(
				"unit=%d step=%d name=%s from=%d why=%s leader=%d",
				self.id,
				step,
				STEPS[step],
				self.step,
				why,
				leader and leader.id or 0
			)
			DebugGM.BB(frame, builderstm.teamId, "commander", text)
		end
		self.step = step
		builderstm:release(self)
		builderstm:posts(nil)
		builderstm:assign(self)
	elseif step >= 3 and (self.job ~= "follow" or self.leaderID ~= self:leaderAt(step).id) then
		builderstm:release(self)
		builderstm:assign(self)
	end
end

function CommanderB:linePoint() --expander or static, out of home: the centre of its cell a point of the line; else none
	local x, _, z = spGetUnitPosition(self.id)
	local grid = self.ai.gridgm
	local i = x and not self.home and self.step <= 2 and grid:RawPosToIndex(x, z)
	local POS = i and grid.CELLS[i].POS or nil
	self.ai.alliesam:CommanderAt(self.ai.builderstm.teamId, POS and POS.x, POS and POS.z)
end

--its job after the opening, out of home (BuildersTM:roleJob): true. Expander its extractor (expand), else the towers of
--the line as before (order 44: frontNano, frontTower); helper it follows the leader of its step; else the jobs of the
--static (staticJob); else to the cell of its section of the line closest to it (BuildingsTM:ClosestFront) if it is not
--in it, where it waits. An enemy tower ahead (towerAhead): it waits for its turn, out of the expansion
function CommanderB:Job()
	local builderstm = self.ai.builderstm
	local leader = self.step >= 3 and self:leaderAt(self.step)
	if self.step == 1 then
		if builderstm:homeJob(self) then --order 57: the home first
			return true
		elseif self:expand() then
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
	elseif leader then
		builderstm:follow(self, leader)
		self.need = "commander:" .. STEPS[self.step]
		return true
	elseif builderstm:staticJob(self) then
		return true
	end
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

--the case of its repair (order 52), its place, radius and the distance the place moves before the order is given
--again; nil if none. Fled (home): back, arrived (no job, no walk) with wounded units of ours within its build distance
--(woundedNear). Else, not expander (step 1): push, with a push (MilitaryTM:PushRepair; a tower of its own being built it
--finishes first); wounded, its health under the most, with wounded units of ours within its build distance
function CommanderB:repairCase()
	local x, _, z = spGetUnitPosition(self.id)
	local reach = self.UNIT.buildDistance or 0
	if not x then
		return nil
	elseif self.home then
		local arrived = self.job == "repair" or self.waiting and spGetUnitCurrentCommand(self.id) ~= CMD.MOVE
		if arrived and self:woundedNear(x, z, reach) then
			return "back", x, z, reach, 0
		end
		return nil
	elseif self.step == 1 then
		return nil
	end
	local militarytm = self.ai.militarytm
	local pushX, pushZ, radius, move = nil, nil, 0, 0 ---@type number?, number?, number, number
	if militarytm and militarytm.PushRepair then
		pushX, pushZ, radius, move = militarytm:PushRepair()
	end
	local BUILDING = self.defID and self.ai.armygm.DEFS[self.defID]
	local tower = self.buildingID and BUILDING and BUILDING.category == "turret"
	if pushX and not tower then
		return "push", pushX, pushZ, radius, move
	end
	local health, most = spGetUnitHealth(self.id)
	if not pushX and health and health < most and self:woundedNear(x, z, reach) then
		return "wounded", x, z, reach, 0
	end
	return nil
end

--a finished unit of our team but itself within reach of x, z below its most health (a building at its card, a mobile
--unit where it is now)
function CommanderB:woundedNear(x, z, reach)
	local teamId = self.ai.builderstm.teamId
	for _, CARD in ipairs(self.ai.alliesam.ALL) do
		if CARD.team == teamId and CARD.finished and CARD.id ~= self.id then
			local unitX, unitZ = CARD.x, CARD.z
			if not CARD.UNIT.isImmobile then
				unitX, _, unitZ = spGetUnitPosition(CARD.id)
			end
			if unitX and (unitX - x) ^ 2 + (unitZ - z) ^ 2 <= reach * reach then
				local health, most = spGetUnitHealth(CARD.id)
				if health and health < most then
					return true
				end
			end
		end
	end
	return false
end

--it repairs (OrderQueue.RepairArea): a new case leaves its job and its place (job repair); push walks to the place
--and is given again once the place moved more than move, the others repair where it stands, once. A line commander at
--a new case
function CommanderB:repair(frame, case, x, z, radius, move)
	if self.repairing ~= case then
		self.ai.builderstm:release(self)
		self.job, self.lastJob, self.need, self.waiting = "repair", "repair", "commander:repair", false
		self.repairing, self.repairX = case, nil
		self:repairLine(frame, "repair", case)
	end
	local moved = self.repairX and Toolbox.DistanceSquared(x, z, self.repairX, self.repairZ) > move * move
	if not self.repairX or case == "push" and moved then
		self.repairX, self.repairZ = x, z
		OrderQueue.RepairArea(self, x, z, radius, case == "push")
		self.orderFrame = frame
		self.lastOrder = "repair " .. case
	end
end

--no more to repair: back to its jobs (fled: a job of the base, BuildersTM:goHome); a line commander
function CommanderB:repairEnd(frame)
	self.repairing, self.repairX = nil, nil
	self:repairLine(frame, STEPS[self.step], "repaired")
	local builderstm = self.ai.builderstm
	if self.job == "repair" then
		builderstm:release(self)
		if self.home then
			builderstm:goHome(self)
		else
			builderstm:assign(self)
		end
	end
end

function CommanderB:repairLine(frame, name, why)
	if DebugGM.BLACKBOX then
		local text =
			string.format("unit=%d step=%d name=%s from=%d why=%s leader=0", self.id, self.step, name, self.step, why)
		DebugGM.BB(frame, self.ai.builderstm.teamId, "commander", text)
	end
end
