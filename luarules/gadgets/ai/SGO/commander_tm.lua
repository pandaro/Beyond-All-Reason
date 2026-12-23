shard_include("toolbox")

--the choices of the commander (order 94, rules 17 and 18: the pair of CommanderB), a card for each commander of the
--team, made with its behaviour: the step it is at and the change to another one (NextStep), and the point it gives to the
--front line (LinePoint); the extractor of its expansion (Expand); whether it follows the push (MayPush, order 64), its
--place with the army (ArmyPlace) and where it may work (MayWork); its job at each step (Job); where it flees (Flee;
--when, BuildersTM:fleesAt, as every builder, its own metal with ours). It hears no event, and its one turn is the look of the dgun (LookDgun);
--for the rest it answers who asks, CommanderB first, in the turn of BuildersTM. The order is given by CommanderB (Build, Wait, Fight, walkTo, hide), told what and
--where, as BuildersTM does with a builder. What each step does is told at the top of commander_b.lua
CommanderTM = class(Module)

local STEPS = { "expansion", "front", "t2mex", "home" } --the names of the steps, for the lines
--order 64 (pandaro): behind the row of the army and in from its flanks by this part of its build distance (ArmyPlace)
local BEHIND_PART = 0.75
--order 95, a trial: home while a lab of level 2 of ours is under way, to help it; false: home only for t3
CommanderTM.T2_YARD_HOME = true --@tune false true

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetGameFrame = Spring.GetGameFrame

function CommanderTM:Name()
	return "CommanderTM"
end

function CommanderTM:internalName()
	return "commandertm"
end

function CommanderTM:Scope()
	return "team"
end

function CommanderTM:Init()
	self.teamId = self.ai.id ---@type integer
	self.CARDS = {} ---@type table<integer, table?> unit ID of the commander -> its card (Add)
end

--the card of the commander id, with its behaviour; before BuildersB.Init, that adds it to BuildersTM: who gets it from
--there finds its step
function CommanderTM:Add(id, commander)
	local CARD = {
		id = id, ---@type integer
		B = commander, ---@type table its CommanderB
		step = 1, ---@type integer its step (NextStep)
		fieldStep = nil, ---@type integer? home for the lab of level 2 (t2Yard): the step it goes back to
		towerAhead = false, ---@type boolean an enemy tower between it and its next extractor (Expand)
		breachNext = 0, ---@type integer when the breach is looked at again (t2MexLeader)
		breachOpen = false, ---@type boolean the breach looked at
		pushing = false, ---@type boolean order 64: it follows the push (SetPush)
		--the last ArmyPlace: the middle of the base, the way to the army (a unit vector), the middle of the army from
		--the base along it (MayWork)
		baseX = 0, ---@type number
		baseZ = 0, ---@type number
		wayX = 1, ---@type number
		wayZ = 0, ---@type number
		depth = 0, ---@type number
		SPOTS = {}, ---@type integer[] the spots of its lane (Expand)
		COST = {}, ---@type (number|false)[] their roads
		AHEAD = {}, ---@type boolean[] the spot is ahead of it
		--order 66: the centre of the expansion (laneCentre), and TacticTM.areaDead when it was made
		centreX = nil, ---@type number?
		centreZ = nil, ---@type number?
		centreDead = nil, ---@type integer?
		stepRetreat = 0, ---@type integer the retreat of the army (TacticTM.retreats) of its last LLT (stepTower)
		armyX = nil, ---@type number? where its last FIGHT behind the army went (armyJob)
		armyZ = nil, ---@type number?
		--order 60: the last vote with the army that gave no tower: its place and frame (armyTower)
		voteNoX = nil, ---@type number?
		voteNoZ = nil, ---@type number?
		voteNoFrame = 0, ---@type integer
		--order 87: where its flight stops, with no job (army, home; nil: at home with the jobs of the base)
		fleeStop = nil, ---@type string?
	}
	self.CARDS[id] = CARD
	return CARD
end

function CommanderTM:Remove(id) --dead, or no longer ours; after BuildersTM:Remove, that still asks its step
	self.CARDS[id] = nil
end

function CommanderTM:Step(id) --1 to 4 (STEPS); nil for a unit that is no commander of ours
	local CARD = self.CARDS[id]
	return CARD and CARD.step
end

function CommanderTM:StepName(id)
	return STEPS[self.CARDS[id].step]
end

--the turn of the dgun (SCHEDULE of ai.lua), more often than the one of BuildersTM: the commander looks for a target
function CommanderTM:LookDgun()
	local commander = self.ai.builderstm:Commander()
	if commander and commander.ready then
		commander:dgun(spGetGameFrame())
	end
end

--a lab of level 2 of ours is under way (LabsTM: started, not only taken by a builder; order 95, T2_YARD_HOME)
function CommanderTM:t2Yard()
	return CommanderTM.T2_YARD_HOME and self.ai.labstm:Input("t2Building") > 0
end

--the step that can be now, and why it changes (see the top of commander_b.lua): tower (out of the expansion); t3, t2lab
--(home); t2mex; line (home no more: after t2lab to the step it had, after t3 to the front), none or breach (no T2 of the extractors to follow). Order 87 (pandaro): t3 and t2mex from
--the expansion too
function CommanderTM:NextStep(id, frame)
	local CARD = self.CARDS[id]
	if self.ai.enemyam:ArmyLevel() >= 3 then
		CARD.fieldStep = nil --after it to the front, also if it came home for the lab
		return 4, "t3"
	elseif self:t2Yard() then
		return 4, "t2lab"
	end
	local leader, why = self:t2MexLeader(CARD, frame)
	if leader then
		return 3, "t2mex"
	end
	if CARD.step == 4 then
		return CARD.fieldStep or 2, "line"
	elseif CARD.towerAhead then
		return 2, CARD.step == 1 and "tower" or why
	end
	return CARD.step == 2 and 2 or 1, why
end

--the T2 of the extractors it follows (step 3): one that leads (BuildersTM:leads), then alive and not fled, while the
--breach is closed; else nil, and why: none, breach
function CommanderTM:t2MexLeader(CARD, frame)
	local builderstm = self.ai.builderstm
	local leader = builderstm.t2Mex ---@type table?
	local alive = leader and builderstm.BUILDERS[leader.id] == leader and not self.ai.alliesam:Fled(leader.id)
	if not alive or CARD.step ~= 3 and not builderstm:leads(leader) then
		return nil, "none"
	end
	if frame >= CARD.breachNext then
		CARD.breachNext, CARD.breachOpen = frame + BuildersTM.HELP_RECHECK, self.ai.statictm:openBreach() > 0
	end
	if CARD.breachOpen then
		return nil, "breach"
	end
	return leader, nil
end

--it changes to the step of NextStep (CommanderB:stepTurn, Job), with its line; its FIGHT behind the army is given again
--when it is back there
function CommanderTM:SetStep(id, frame, step, why)
	local CARD = self.CARDS[id]
	self:stepLine(CARD, frame, step, why)
	local field = (CARD.step == 2 or CARD.towerAhead) and 2 or 1 --from t2mex as when that is over
	CARD.fieldStep = why == "t2lab" and field or nil
	CARD.step, CARD.armyX = step, nil
end

function CommanderTM:LinePoint(id) --expander, out of home: the centre of its cell a point of the line; else none
	local CARD = self.CARDS[id]
	local x, _, z = spGetUnitPosition(id)
	local grid = self.ai.gridgm
	local i = x and not self.ai.alliesam:Fled(id) and CARD.step == 1 and grid:RawPosToIndex(x, z)
	local POS = i and grid.CELLS[i].POS or nil
	self.ai.signalsam:CommanderAt(self.teamId, POS and POS.x, POS and POS.z)
end

-- the expansion (step 1)

--the extractor of the expander (see the top of commander_b.lua): of the free spots of its lane (BuildingsTM:Spots) the
--ones ahead first, then the others, of each the shortest road from it first, that has a road with no threat
--(ControlAM:SafeRoad); order 87: only before the middle (FootPart under 0.5; with p nil any, as commanderPoints); one
--stopped by a mobile enemy is left for the next, one by an enemy tower ends the expansion (towerAhead, false). Before
--the areas the next extractor of the others (BuildersTM:expanderMex). True if taken: the place promised, and its
--behaviour builds there
function CommanderTM:Expand(id)
	local CARD = self.CARDS[id]
	local commander = CARD.B ---@type table
	local builderstm, buildingstm, tactictm = self.ai.builderstm, self.ai.buildingstm, self.ai.tactictm
	local defID = builderstm.DEFS.mex
	local x, _, z = spGetUnitPosition(id)
	if not defID or not x or not builderstm:builds(commander, defID) then
		return false
	end
	local centreX, centreZ = self:laneCentre(CARD)
	if not centreX then
		return builderstm:expanderMex(commander)
	end
	local SPOTS, COST, AHEAD, count = CARD.SPOTS, CARD.COST, CARD.AHEAD, 0
	local pathgm, mtype, LAB_LIST = self.ai.pathgm, commander.UNIT.mtype, self.ai.alliesam.LAB_LIST
	local enemyam, grid = self.ai.enemyam, self.ai.gridgm
	local mine = pathgm:RoadLength(mtype, LAB_LIST, x, z, centreX, centreZ)
	for n = 1, buildingstm:Spots(commander.UNIT, x, z, SPOTS, nil, nil, nil, true) do
		local spotX, spotZ = buildingstm:SpotAt(SPOTS[n])
		local p = tactictm:FootPart(grid:RawPosToIndex(spotX, spotZ))
		if tactictm:MexMayWork(spotX, spotZ) and not (p and p >= 0.5) then
			count = count + 1
			SPOTS[count] = SPOTS[n]
			COST[count] = pathgm:RoadLength(mtype, LAB_LIST, x, z, spotX, spotZ)
			AHEAD[count] = pathgm:RoadLength(mtype, LAB_LIST, spotX, spotZ, centreX, centreZ) < mine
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
		local static = enemyam:ThreatParts(commander.UNIT, grid:RawPosToIndex(spotX, spotZ))
		local road, threat = nil, static > 0 and "static" or nil ---@type integer?, string?
		if not threat then
			road, threat = self.ai.controlam:SafeRoad(commander.UNIT, x, z, spotX, spotZ)
		end
		if threat == "static" then
			CARD.towerAhead = true --out of the expansion, for good (NextStep)
			return false
		elseif road then
			local key
			key, spotX, spotZ = buildingstm:TakeSpot(SPOTS[best], defID, id)
			if key then
				commander:Build("mex", key, defID, spotX, spotZ)
				commander.need = "expansion"
				return true
			end
		end
	end
	return false
end

--order 66 (pandaro): the centre of the expansion, half way straight ahead of its start (straightCentre); made once,
--and again only when the areas are made again (TacticTM.areaDead), with a line commander event=centre; nil before
--the areas, or without one
function CommanderTM:laneCentre(CARD)
	local tactictm = self.ai.tactictm
	if not tactictm.areaMade then
		return nil
	end
	if CARD.centreDead ~= tactictm.areaDead then
		CARD.centreDead = tactictm.areaDead
		CARD.centreX, CARD.centreZ = self:straightCentre(CARD)
		self:centreLine(CARD)
	end
	return CARD.centreX, CARD.centreZ
end

--the line from our start to the enemy one in front (the one alive in our lane, the closest of them; else the closest
--alive): of the cells of the lane whose centre is within a cell of it and that the commander reaches from our start
--(MapGM:Reachable) the one with the highest Middle, the first of two; with none, the cell of the lane it reaches closest
--to the middle of the line. Its centre; nil without the starts or such a cell
function CommanderTM:straightCentre(CARD)
	local tactictm, grid, mapgm = self.ai.tactictm, self.ai.gridgm, self.ai.mapgm
	local START = self.ai.alliesam.STARTS[self.teamId]
	if not START then
		return nil
	end
	local fromX, fromZ = START.x, START.z
	local enemyam, ENEMY, lane, closest = self.ai.enemyam, nil, false, math.huge ---@type table, table?, boolean, number
	for team, OTHER in pairs(enemyam.STARTS) do
		if not enemyam.DEAD[team] then
			local inLane = tactictm:InLane(OTHER.x, OTHER.z)
			local distance = Toolbox.DistanceSquared(fromX, fromZ, OTHER.x, OTHER.z)
			if inLane and not lane or inLane == lane and distance < closest then
				ENEMY, lane, closest = OTHER, inLane, distance
			end
		end
	end
	if not ENEMY then
		return nil
	end
	local toX, toZ = ENEMY.x, ENEMY.z
	local wayX, wayZ = toX - fromX, toZ - fromZ
	local length2 = wayX * wayX + wayZ * wayZ
	local halfX, halfZ = (fromX + toX) / 2, (fromZ + toZ) / 2
	local reach2, mtype = grid.gridSize * grid.gridSize, CARD.B.UNIT.mtype
	local best, most, near, nearest = nil, -1, nil, math.huge ---@type integer?, number, integer?, number
	for i = 1, grid.gridArea do
		local POS = tactictm.LANE[i] and grid.CELLS[i].POS
		if POS and mapgm:Reachable(mtype, fromX, fromZ, POS.x, POS.z) then
			local along = length2 > 0 and ((POS.x - fromX) * wayX + (POS.z - fromZ) * wayZ) / length2 or 0
			along = math.max(0, math.min(1, along))
			if Toolbox.DistanceSquared(POS.x, POS.z, fromX + along * wayX, fromZ + along * wayZ) <= reach2 then
				local middle = tactictm:Middle(i)
				if middle > most then
					best, most = i, middle
				end
			end
			local distance = Toolbox.DistanceSquared(POS.x, POS.z, halfX, halfZ)
			if distance < nearest then
				near, nearest = i, distance
			end
		end
	end
	best = best or near
	if not best then
		return nil
	end
	local POS = grid.CELLS[best].POS
	return POS.x, POS.z
end

-- the push and the place with the army (order 64)

function CommanderTM:Pushing(id) --it follows the push
	return self.CARDS[id].pushing
end

function CommanderTM:SetPush(id, frame, follows, why) --it follows the push or leaves it (CommanderB:pushTurn), with its line
	local CARD = self.CARDS[id]
	CARD.pushing = follows
	self:pushLine(CARD, frame, follows and "follow" or "leave", why)
end

--it may follow the push (see the top of commander_b.lua): true; else false and why: nopush, estimate, t2, place, unsafe
--(order 95: it begins with ours SAFE_ENTER times the enemies at its place, it goes on until it would flee there)
function CommanderTM:MayPush(id)
	local CARD, builderstm = self.CARDS[id], self.ai.builderstm
	local k, ahead = self.ai.tactictm:PushAdvantage()
	if not k then
		return false, "nopush"
	elseif not ahead then
		return false, "estimate"
	elseif self.ai.enemyam:ArmyLevel() >= 2 then
		return false, "t2"
	end
	local x, z = self:ArmyPlace(id)
	local health, most = spGetUnitHealth(id)
	if not x or not health or most <= 0 then
		return false, "place"
	end
	local ratio = builderstm:stayRatio(CARD.B, x, z, health / most)
	if ratio and ratio < (CARD.pushing and 1 or ControlAM.SAFE_ENTER) then
		return false, "unsafe"
	end
	return true, nil
end

--the middle of the units of the army (MilitaryTM LINES[0]) and how many; nil without one
function CommanderTM:ArmyMiddle()
	local LINE = self.ai.militarytm.LINES[0]
	local count, x, z = 0, 0, 0
	for n = 1, LINE and LINE.count or 0 do
		local unitX, unitZ = LINE.MEMBERS[n]:Position()
		if unitX then
			count, x, z = count + 1, x + unitX, z + unitZ
		end
	end
	if count == 0 then
		return nil
	end
	return x / count, z / count, count
end

--its place with the army (order 64, pandaro): the row of the units of the army across the way from the middle of the
--base to their middle (from the first to the last on the flanks); a stretch parallel to it, behind its middle by
--BEHIND_PART of the build distance of the commander, and in from each end by as much (the middle of the row, if the row
--is narrower than twice that): the point of it closest to the commander. Then with a mobile antiair in the army (order
--63), toward the one closest to that place until within its range on the air (towards). x, z, the radius of its area
--(the distance to the unit of the army farthest from it) and the distance a place moves before its FIGHT is given again
--(MilitaryTM.LINE_MOVE); nil without units or a base
function CommanderTM:ArmyPlace(id)
	local CARD = self.CARDS[id]
	local LINE = self.ai.militarytm.LINES[0]
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local x, _, z = spGetUnitPosition(id)
	local middleX, middleZ = self:ArmyMiddle()
	if not middleX or not baseX or not x then
		return nil
	end
	local depth = Toolbox.Distance(baseX, baseZ, middleX, middleZ)
	local wayX, wayZ = 1, 0
	if depth > 0 then
		wayX, wayZ = (middleX - baseX) / depth, (middleZ - baseZ) / depth
	end
	local least, most = math.huge, -math.huge
	for n = 1, LINE.count do
		local unitX, unitZ = LINE.MEMBERS[n]:Position()
		if unitX then
			local across = (unitZ - middleZ) * wayX - (unitX - middleX) * wayZ
			least, most = math.min(least, across), math.max(most, across)
		end
	end
	local inset = BEHIND_PART * (CARD.B.UNIT.buildDistance or 0)
	local across = (least + most) / 2
	if most - least > 2 * inset then
		across = (z - middleZ) * wayX - (x - middleX) * wayZ
		across = math.max(least + inset, math.min(most - inset, across))
	end
	local placeX, placeZ = middleX - wayX * inset - wayZ * across, middleZ - wayZ * inset + wayX * across
	placeX, placeZ = self:towards(LINE, placeX, placeZ)
	local radius = 0
	for n = 1, LINE.count do
		local unitX, unitZ = LINE.MEMBERS[n]:Position()
		if unitX then
			radius = math.max(radius, Toolbox.Distance(placeX, placeZ, unitX, unitZ))
		end
	end
	CARD.baseX, CARD.baseZ, CARD.wayX, CARD.wayZ, CARD.depth = baseX, baseZ, wayX, wayZ, depth
	return placeX, placeZ, radius, self.ai.militarytm.LINE_MOVE
end

--x, z moved toward the closest mobile antiair of the army LINE until within its range on the air (order 63); as it is
--without one
function CommanderTM:towards(LINE, x, z)
	local unitX, unitZ, least, reach = nil, nil, math.huge, 0 ---@type number?, number?, number, number
	for n = 1, LINE.count do
		local MEMBER = LINE.MEMBERS[n]
		if MEMBER.UNIT.category == "antiair" then
			local memberX, memberZ = MEMBER:Position()
			local distance = memberX and Toolbox.DistanceSquared(x, z, memberX, memberZ) or math.huge
			if distance < least then
				unitX, unitZ, least, reach = memberX, memberZ, distance, MEMBER.UNIT.RANGE.A
			end
		end
	end
	if unitX and least > reach * reach then
		local far = math.sqrt(least)
		x, z = unitX + (x - unitX) * reach / far, unitZ + (z - unitZ) * reach / far
	end
	return x, z
end

--order 64: it may work at x, z: following the push, not farther from our base than the middle of the army along the
--way to it (of the last ArmyPlace); else not past the line (TacticTM:BehindLine, anywhere without a line)
function CommanderTM:MayWork(id, x, z)
	local CARD = self.CARDS[id]
	if CARD.pushing then
		return (x - CARD.baseX) * CARD.wayX + (z - CARD.baseZ) * CARD.wayZ <= CARD.depth
	end
	return self.ai.tactictm:BehindLine(x, z) ~= false
end

-- its job (order 64)

--its job after the opening, out of home (CommanderB:Job), given to its behaviour: true. First the T1 lab
--(tryT1Again): at any step with no lab of ours at all (order 95), else out of the expansion without an eco (order 60).
--Expander its extractor (Expand), else the towers of the line as before (order 44: frontNano, frontTower); an enemy
--tower ahead (towerAhead): it waits for its turn, out of the expansion; t2mex it follows the T2 of the extractors; home
--its jobs there (homeJob); front its jobs with the army (armyJob); else to the cell of its section of the line closest
--to it (TacticTM:ClosestFront) if it is not in it, where it waits; where it is if it is lost there (mayGo). A lab of
--level 2 under way sends it home from here too (t2Yard): an expander is busy from an extractor to its tower to the next
--one, stepTurn never finds it free
function CommanderTM:Job(id)
	local CARD = self.CARDS[id]
	local B = CARD.B ---@type table
	if CARD.step ~= 4 and self:t2Yard() then
		self:SetStep(id, spGetGameFrame(), 4, "t2lab")
	end
	local builderstm, step = self.ai.builderstm, CARD.step
	if builderstm:tryT1Again(B, step == 1 or builderstm:EcoAlive()) then
		CARD.armyX = nil
		return true
	elseif step == 1 then
		if self:Expand(id) then
			return true
		elseif CARD.towerAhead then
			B:Wait()
			B.need = "commander:tower"
			return true
		elseif builderstm:frontNano(B) then
			return true
		elseif builderstm:frontTower(B, true) or builderstm:frontTower(B, false) then
			return true
		end
	elseif step == 3 and builderstm.t2Mex then
		builderstm:follow(B, builderstm.t2Mex)
		B.need = "commander:t2mex"
		return true
	elseif step == 4 then
		return self:homeJob(CARD)
	elseif self:stepTower(CARD) or self:armyJob(CARD) then
		return true
	end
	CARD.armyX = nil
	local x, _, z = spGetUnitPosition(id)
	local frontX, frontZ = nil, nil ---@type number?, number?
	if x then
		frontX, frontZ = self.ai.tactictm:ClosestFront(x, z)
	end
	B:Wait()
	local grid = self.ai.gridgm
	if frontX and grid:RawPosToIndex(frontX, frontZ) ~= grid:RawPosToIndex(x, z) then
		if self:mayGo(CARD, frontX, frontZ) then
			B:walkTo(frontX, frontZ, "place")
		else
			self:halt(CARD)
		end
	end
	B.need = "commander:wait"
	return true
end

--order 95: it may go to wait at x, z: ours over the enemies there, itself too, is SAFE_ENTER or more (it would flee under
--1, BuildersTM:stayRatio): else, back from a flight, it would go again to the place it lost
function CommanderTM:mayGo(CARD, x, z)
	local health, most = spGetUnitHealth(CARD.id)
	local part = health and most > 0 and health / most or 1
	local ratio = self.ai.builderstm:stayRatio(CARD.B, x, z, part)
	return not ratio or ratio >= ControlAM.SAFE_ENTER
end

function CommanderTM:halt(CARD) --it stops where it is, if an order is still under way (but a shot of the dgun)
	local cmdID, x, _, z = spGetUnitCurrentCommand(CARD.id), spGetUnitPosition(CARD.id)
	if x and cmdID and cmdID ~= CMD.MANUALFIRE then
		CARD.B:Move(x, z, "place")
	end
end

--home (step 4): a job of the eco in the base, the lab of level 2 under way (t2Yard: before a lab of level 1 that makes
--something, that tryHelp takes first), or it helps there (limitOf home), else it walks to the middle of the base and
--waits there; true
function CommanderTM:homeJob(CARD)
	local B = CARD.B ---@type table
	local builderstm = self.ai.builderstm
	if builderstm:intentJob(B, true) then
		return true
	elseif self:t2Yard() and builderstm:resumeLab(B, true) or builderstm:tryHelp(B) then
		return true
	end
	CARD.armyX = nil
	B:Wait()
	B.need = "commander:home"
	local x, _, z = spGetUnitPosition(CARD.id)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if x and baseX and not builderstm:InBase(x, z) then
		B:walkTo(baseX, baseZ, "place")
	end
	return true
end

--order 68 (pandaro): at the front, the army back, an LLT once a retreat (order 88, the reviewer), the one of
--StaticTM:RetreatTower; true if taken
function CommanderTM:stepTower(CARD)
	local B = CARD.B ---@type table
	local tactictm = self.ai.tactictm
	if tactictm.army ~= "back" or not spGetUnitPosition(CARD.id) or CARD.stepRetreat == tactictm.retreats then
		return false
	end
	CARD.stepRetreat = tactictm.retreats
	local key, defID, x, z = self.ai.statictm:RetreatTower(B)
	if not key then
		return false
	end
	B:Build("llt", key, defID, x, z)
	B.need = "commander:steptower"
	return true
end

--its job at the front (see the top of commander_b.lua): true if it has one, FIGHT at its place too; false without the army, or with the
--army in a push it does not follow. Not following a push, with its place lost (mayGo, order 95) it waits where it is
function CommanderTM:armyJob(CARD)
	local B = CARD.B ---@type table
	if self.ai.tactictm.army == "push" and not CARD.pushing then
		return false
	end
	local x, z, radius, move = self:ArmyPlace(CARD.id)
	if not x then
		return false
	elseif not CARD.pushing and not self:mayGo(CARD, x, z) then
		B:Wait()
		B.need, CARD.armyX = "commander:army", nil
		self:halt(CARD)
		return true
	end
	local mexOrTower = self:armyMex(CARD, x, z, radius) or self:armyTower(CARD, x, z, radius, move)
	if mexOrTower or self:lineNano(CARD, x, z, radius) or self:armyRadar(CARD, x, z, radius) then
		CARD.armyX = nil
		return true
	end
	B:Wait()
	B.need = "commander:army"
	local unitX, _, unitZ = spGetUnitPosition(CARD.id)
	local moved = not CARD.armyX or Toolbox.DistanceSquared(x, z, CARD.armyX, CARD.armyZ) > move * move
	if moved or unitX and self.ai.militarytm:WorkNear(B, unitX, unitZ) then
		CARD.armyX, CARD.armyZ = x, z
		B:Fight(x, z, CARD.pushing and self.ai.tactictm:armyWhy() or "place")
	end
	return true
end

--order 64: the nano turret of the line (BuildersTM:frontNano) in the area, not following a push; true if taken
function CommanderTM:lineNano(CARD, x, z, radius)
	return not CARD.pushing and self.ai.builderstm:frontNano(CARD.B, x, z, radius)
end

--the extractor of the spot of the push, the army arrived (order 59): free, in the area, where it may work (MayWork), safe
--(ControlAM:SafeTo), no builder of level 1 with the push (BuildersTM.pushExpanderID) nor in the area; true if taken
function CommanderTM:armyMex(CARD, x, z, radius)
	local B = CARD.B ---@type table
	local tactictm, buildingstm, builderstm = self.ai.tactictm, self.ai.buildingstm, self.ai.builderstm
	local k, defID = tactictm.pushArrived and tactictm.pushSpot, builderstm.DEFS.mex
	if not k or not defID or buildingstm.SPOT_STATE[k] ~= 0 or builderstm.pushExpanderID then
		return false
	end
	local spotX, spotZ = buildingstm:SpotAt(k)
	if Toolbox.DistanceSquared(x, z, spotX, spotZ) > radius * radius or not builderstm:builds(B, defID) then
		return false
	elseif not self:MayWork(CARD.id, spotX, spotZ) then
		return false
	end
	for _, builder in ipairs(builderstm.LIST) do
		local builderX, _, builderZ = spGetUnitPosition(builder.id)
		local level1 = not builder.isCommander and not LotsGM.IsAdvanced(builder.UNIT) and builder.ready
		if level1 and builderX and Toolbox.DistanceSquared(x, z, builderX, builderZ) <= radius * radius then
			return false
		end
	end
	if not self.ai.controlam:SafeTo(B.UNIT, CARD.id, spotX, spotZ) then
		return false
	end
	local key, placeX, placeZ = buildingstm:TakeSpot(k, defID, CARD.id)
	if not key then
		return false
	end
	B:Build("mex", key, defID, placeX, placeZ)
	B.need = "commander:mex"
	return true
end

--an LLT by the vote in the area within radius of x, z (StaticTM:AreaTower, order 59); true if taken. Order 60: a vote
--with no tower is not made again before the place moved more than move or HELP_RECHECK passed
function CommanderTM:armyTower(CARD, x, z, radius, move)
	local B = CARD.B ---@type table
	local frame = spGetGameFrame()
	local noX, noZ = CARD.voteNoX, CARD.voteNoZ
	local recent = frame - CARD.voteNoFrame < BuildersTM.HELP_RECHECK
	if noX and recent and Toolbox.DistanceSquared(x, z, noX, noZ) <= move * move then
		return false
	end
	CARD.voteNoX, CARD.voteNoZ, CARD.voteNoFrame = x, z, frame
	local key, defID, placeX, placeZ = self.ai.statictm:AreaTower(B, x, z, radius)
	if not key then
		return false
	end
	B:Build("defence", key, defID, placeX, placeZ)
	B.need = "commander:llt"
	CARD.voteNoX = nil
	return true
end

--the radar of PlacementTM:RadarPlace in the area (order 59), where it may work (MayWork), with the economy of a radar
--(EconomyTM:RadarEconomy); true if taken
function CommanderTM:armyRadar(CARD, x, z, radius)
	local B = CARD.B ---@type table
	local builderstm = self.ai.builderstm
	local defID = builderstm.DEFS.radar
	if not defID or not builderstm:builds(B, defID) or not self.ai.economytm:RadarEconomy() then
		return false
	end
	local kind, placeX, placeZ, distance, value = self.ai.placementtm:RadarPlace(defID)
	if not kind or Toolbox.DistanceSquared(x, z, placeX, placeZ) > radius * radius then
		return false
	elseif not self:MayWork(CARD.id, placeX, placeZ) then
		return false
	elseif not builderstm:tryOutpost(B, "radar", placeX, placeZ) then
		return false
	end
	B.need = "commander:radar"
	builderstm:radarLine(B, "commander", kind, distance, value)
	return true
end

--it is behind the army by FIGHT (armyJob), for the line push (MilitaryTM:pushRepairers); false for a unit that is no
--commander
function CommanderTM:WithArmy(id)
	local CARD = self.CARDS[id]
	return CARD ~= nil and CARD.armyX ~= nil
end

-- its flight (order 87, see the top of commander_b.lua)

--it leaves (CommanderB:Flee): where, for the line bflee: army, call (home, the army called), home
function CommanderTM:Flee(id)
	local CARD = self.CARDS[id]
	local B = CARD.B ---@type table
	CARD.fleeStop = nil
	local x, _, z = spGetUnitPosition(id)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local armyX, armyZ = self:ArmyMiddle()
	local to = "home"
	if x and baseX and armyX then
		if self:armyBehind(x, z, armyX, armyZ) then
			CARD.fleeStop = "army"
			B:walkTo(armyX, armyZ, "flee")
			return "army"
		elseif B.fleeRatio >= 0 and self.ai.tactictm:HuntCall(id, x, z) then --an enemy that may fire at it
			to = "call"
		end
	end
	self:fleeHome(CARD)
	return to
end

--the middle of the army is not farther from the middle of our base than x, z
function CommanderTM:armyBehind(x, z, armyX, armyZ)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if not baseX then
		return false
	end
	return Toolbox.DistanceSquared(armyX, armyZ, baseX, baseZ) <= Toolbox.DistanceSquared(x, z, baseX, baseZ)
end

--home: if it may hide (CommanderB:mayHide) to the middle of the base, with no job, where it stops; else as every
--builder (BuildersTM:goHome)
function CommanderTM:fleeHome(CARD)
	local B = CARD.B ---@type table
	local builderstm = self.ai.builderstm
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if baseX and B:mayHide() then
		builderstm:release(B)
		CARD.fleeStop = "home"
		B:walkTo(baseX, baseZ, "flee")
	else
		CARD.fleeStop = nil
		builderstm:goHome(B)
	end
end

--in its turn while it flees (CommanderB:fleeTurn): on with the flight; true if it stopped and hides now, where it is
function CommanderTM:FleeTurn(id, frame)
	local CARD = self.CARDS[id]
	local B = CARD.B ---@type table
	if CARD.fleeStop == "army" then
		self:fleeArmy(CARD, frame)
	elseif CARD.fleeStop == "home" and not B.hidden and not B:mayHide() then
		self:fleeHome(CARD) --no more to hide: the jobs of the base
	end
	if B.hidden or not B:stopped(frame) or not B:mayHide() then
		return false
	end
	CARD.fleeStop = CARD.fleeStop or "home"
	return true
end

--in the army, or on its way there: home if the army is no more, or if it stopped with no known enemy that may fire
--where it is and its health not full; else, not hidden, after the middle of the army once that moved more than
--LINE_MOVE, if it is not ahead of it
function CommanderTM:fleeArmy(CARD, frame)
	local B = CARD.B ---@type table
	local x, _, z = spGetUnitPosition(CARD.id)
	local armyX, armyZ = self:ArmyMiddle()
	local health, most = spGetUnitHealth(CARD.id)
	if not x or not health then
		return
	end
	local safe = B:stopped(frame) and health < most and not self.ai.controlam:RatioAt(x, z, "seen")
	if not armyX or safe then
		if B.hidden then
			B:hide(frame, false, "home") --it does not walk cloaked: ten times the energy
		end
		self:fleeHome(CARD)
		return
	end
	local move = self.ai.militarytm.LINE_MOVE
	local moved = Toolbox.DistanceSquared(armyX, armyZ, B.walkX, B.walkZ) > move * move
	if moved and not B.hidden and self:armyBehind(x, z, armyX, armyZ) then
		B:walkTo(armyX, armyZ, "flee")
	end
end

function CommanderTM:FleeOver(id) --it is back (CommanderB:FleeOver): no call
	self.CARDS[id].fleeStop = nil
	self.ai.tactictm:HuntCall(id)
end

-- the lines of the black box

--a line commander: its step changes (why: see NextStep), where it is, the middle of the army (0, 0 without one)
function CommanderTM:stepLine(CARD, frame, step, why)
	if DebugGM.BLACKBOX then
		local x, _, z = spGetUnitPosition(CARD.id)
		local armyX, armyZ = self:ArmyMiddle()
		local text = "unit=%d step=%d name=%s from=%d why=%s x=%d z=%d armyx=%d armyz=%d"
		local line =
			string.format(text, CARD.id, step, STEPS[step], CARD.step, why, x or 0, z or 0, armyX or 0, armyZ or 0)
		DebugGM.BB(frame, self.teamId, "commander", line)
	end
end

--order 64, a line commanderpush: it follows the push (event follow, why go) or leaves it (event leave, why of MayPush,
--or step: out of the front); the spot of the push (0 if none), where it is, the middle of the army (0, 0 without one)
function CommanderTM:pushLine(CARD, frame, event, why)
	if DebugGM.BLACKBOX then
		local x, _, z = spGetUnitPosition(CARD.id)
		local armyX, armyZ = self:ArmyMiddle()
		local text = "unit=%d event=%s why=%s spot=%d x=%d z=%d armyx=%d armyz=%d"
		local spot = self.ai.tactictm.pushSpot or 0
		local line = string.format(text, CARD.id, event, why, spot, x or 0, z or 0, armyX or 0, armyZ or 0)
		DebugGM.BB(frame, self.teamId, "commanderpush", line)
	end
end

--order 66, a line commander event=centre: the centre of the expansion made (laneCentre), 0, 0 without one
function CommanderTM:centreLine(CARD)
	if DebugGM.BLACKBOX then
		local line = string.format("unit=%d event=centre x=%d z=%d", CARD.id, CARD.centreX or 0, CARD.centreZ or 0)
		DebugGM.BB(spGetGameFrame(), self.teamId, "commander", line)
	end
end
