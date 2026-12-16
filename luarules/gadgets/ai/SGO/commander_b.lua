shard_include("builders_b")

--the commander (order 49, pandaro): a BuildersB (its orders and events), here only what it does after the opening.
--Its steps, the highest one that can be (nextStep), with a line commander at every change:
--1 expander: among the free and safe extractors of its lane the one with the shortest road from it, then to the
--centre of the lane (the cell of the lane with the highest BuildingsTM:Middle), so it goes toward the centre without
--passing an extractor (expand); without one, the towers of the line as before (frontNano, frontTower). It leaves the
--expansion, never to come back, at the first of (order 50, pandaro): one expander wanted (BuildersTM.wanted) and a
--builder of level 1 that may take the post (oneWanted); an enemy tower between it and the advance: in expand, the first
--extractor in the order of the roads not stopped by a mobile enemy is under the fire of a known enemy tower of the
--ground, or its road is (PlacementTM:SafeRoad, static; towerAhead)
--2 static: the jobs of the static (BuildersTM:staticJob), when there is no static of level 1 to help
--3 it helps (follows) the static of level 1; 4 the builder of level 2 of the extractors; 5 the static of level 2
--6 the helpers of the static of level 2, of level 1 and 2 together, have at least its buildpower: it leaves the front
--and helps the builder of level 2 of the eco; it stays while the two of level 2 are there
--The one it follows dead, fled or without a job: the highest step that can be, else 2 (the static).
--A point of the front line of the alliance as expander or static (AlliesAM:CommanderAt, BuildingsTM:makeLine).
--It flees (Flee) when the enemy is stronger around it, back with its health full and the place it left no more lost
CommanderB = class(BuildersB)

local STEPS = { "expansion", "static", "static1", "t2mex", "t2static", "t2eco" } --the names of the steps, for the lines

local spGetUnitPosition = Spring.GetUnitPosition

function CommanderB:Name()
	return "CommanderB"
end

function CommanderB:internalName()
	return "commanderb"
end

function CommanderB:Init()
	self.step = 1 ---@type integer its step (see the top)
	self.fleeX, self.fleeZ = nil, nil ---@type number?, number? where it fled from
	self.fleeRatio = -1 ---@type number the enemy over ours when it fled, or came back
	self.SPOTS, self.COST = {}, {} ---@type integer[], (number|false)[] the spots of its lane and their roads (expand)
	self.towerAhead = false ---@type boolean expand found an enemy tower between it and its next extractor
	BuildersB.Init(self)
end

function CommanderB:OwnerDead() --no more a point of the front line
	self.ai.alliesam:CommanderAt(self.ai.builderstm.teamId, nil, nil)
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
		local why = self.towerAhead and "tower" or self:oneWanted() and "expanders" or nil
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

--one expander wanted, and a builder of level 1 that may take the post: counted, a helper or an expander
function CommanderB:oneWanted()
	local builderstm = self.ai.builderstm
	if builderstm.wanted ~= 1 then
		return false
	end
	for _, builder in ipairs(builderstm.LIST) do
		local free = builder.post == nil or builder.post == "expansion"
		if free and builderstm:counted(builder) and not TacticTM.IsAdvanced(builder.UNIT) then
			return true
		end
	end
	return false
end

--its turn (BuildersTM:Update), after the opening: out of home its step, a new step or another one to follow a new job;
--then its point of the front line
function CommanderB:Turn(frame)
	if not self.ready or not self.ai.tactictm:OpeningOver() then
		return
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
		builderstm:posts(nil) --out of the expansion, one more expander of level 1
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

--the extractor of the expander (see the top): of the free spots of its lane (BuildingsTM:Spots) the shortest road, it
--to the spot to the centre, that has a road with no threat (PlacementTM:SafeRoad); one stopped by a mobile enemy is left
--for the next, one by an enemy tower ends the expansion (towerAhead, false). Before the areas the next extractor of the
--others (BuildersTM:expanderMex). True if taken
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
	local SPOTS, COST, count = self.SPOTS, self.COST, 0
	local pathgm, mtype, allyId = self.ai.pathgm, self.UNIT.mtype, self.ai.allyId
	local threatam, grid = self.ai.threatam, self.ai.gridgm
	for n = 1, buildingstm:Spots(self.UNIT, x, z, SPOTS, nil, nil, nil, true) do
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
		if buildingstm:InLane(spotX, spotZ) then
			count = count + 1
			SPOTS[count] = SPOTS[n]
			COST[count] = pathgm:RoadLength(mtype, allyId, x, z, spotX, spotZ)
				+ pathgm:RoadLength(mtype, allyId, spotX, spotZ, centreX, centreZ)
		end
	end
	for _ = 1, count do --the shortest first; one tried is false
		local best = 0
		for n = 1, count do
			if COST[n] and (best == 0 or COST[n] < COST[best]) then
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

--its flight (pandaro, order 49), at every turn of BuildersTM: the enemy over ours (BuildersTM:balanceParts) within the
--reach of the balance, ours with its metal times the part of its health it has: over BuildersTM.BALANCE_TOP it leaves
--its job and goes home (BuildersTM:leave). Back with its health full when the enemy over ours at the place it left, its
--health full, is no more over it (BuildersTM:FleeEnd). The lines bflee with the ratio
function CommanderB:Flee(part, frame)
	local x, _, z = spGetUnitPosition(self.id)
	if self.home then
		x, z = self.fleeX, self.fleeZ
	end
	if not x or self.home and part < 1 then
		return
	end
	local builderstm = self.ai.builderstm
	builderstm:balanceUnits()
	local foes, ours = builderstm:balanceParts(x, z)
	local ratio = foes > 0 and foes / (ours + (self.UNIT.metalCost or 0) * (self.home and 1 or part)) or 0
	if not self.home and ratio > BuildersTM.BALANCE_TOP then
		self.fleeX, self.fleeZ, self.fleeRatio = x, z, ratio
		builderstm:leave(self, part, frame)
	elseif self.home and ratio <= BuildersTM.BALANCE_TOP then
		self.fleeRatio = ratio
		builderstm:FleeEnd(self, "back", frame)
		builderstm:release(self)
		self:Wait()
	end
end
