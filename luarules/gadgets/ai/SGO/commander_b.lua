shard_include("builders_b")

--the commander (order 49, pandaro): a BuildersB (its orders and events), here only what it does after the opening.
--Order 64 (pandaro): the commander is managed only here; the other modules give it no job, they answer its questions
--(the push and its estimate: MilitaryTM:PushAdvantage; the army; the level of the enemy army: EnemyAM:ArmyLevel; the
--open breach of the vote of the towers: BuildersTM:openBreach; the T2 of the extractors: BuildersTM.t2Mex). Order 65 (pandaro): it never leaves a job half done: a change of
--step, or of following the push, waits while a building of its own is under way, or the other one of its pair of
--extractor and tower (BuildersTM:pairStart) is still to make (busy); only its flight leaves it. Its steps (nextStep),
--with a line commander at every change:
--1 expander (order 51): among the free and safe extractors of its lane, of the ones ahead of it (a shorter road to the
--centre of the lane than its own; the centre, order 66 (pandaro): half way straight ahead of its start, toward the
--enemy start in front, the cell of the lane within a cell of that line that it reaches with the highest
--BuildingsTM:Middle, laneCentre) the one with the shortest road from it; with none ahead, the one with the shortest road (expand); without one, the towers of the
--line as before (frontNano, frontTower). Order 87 (pandaro: «put the limits back»): only the extractors before the
--middle (BuildingsTM:FootPart of the spot under 0.5, as commanderPoints; with none it stays here, the towers of the
--line). It leaves the expansion for the front, never to come back, at an enemy tower between
--it and the advance (order 65, pandaro: the expanders all there no more): in expand, the first extractor in that order
--not stopped by a mobile enemy is under the fire of a known enemy tower of the ground, or its road is
--(PlacementTM:SafeRoad, static; towerAhead). Order 87: for home (4) and for the T2 of the extractors (3) as from any
--other step
--2 front: its place with the army (armyPlace), by FIGHT; its jobs only in the area of the army from there (its radius),
--the first it can do (armyJob): with the army arrived at the goal of the push the extractor of the spot, if no builder
--of level 1 goes with the push nor is in the area (that one makes it); an LLT by the vote, only the cells of the area
--(armyTower); the nano turret of the line in the area (BuildersTM:frontNano); the radar of RadarPlace. Never past the
--line (BuildingsTM:Passed) but when it follows a push: it follows one only by itself (pushTurn), with the army in
--advantage (the estimate at the spot of the push over the one of its start), no enemy unit of level 2 in the field,
--and safe at its place (BuildersTM:fleesAt); then its place and its jobs never farther from our base than the middle
--of the army (notPast). Out of a push it does not follow: it waits at the cell of its section of the line closest to it
--3 t2mex: it follows the T2 of the extractors (BuildersTM.t2Mex) that leads, while the breach of the vote of the towers
--is closed (openBreach, looked at every HELP_RECHECK); with none to follow any more back to 1 (order 87, the reviewer),
--or to 2 if an enemy tower took it out of the expansion
--4 home: the jobs of the eco in the base, as when it flees home (BuildersTM:limitOf home), with an enemy unit of level
--3 seen (EnemyAM:ArmyLevel); then to 2 or 3 again. Order 68 (pandaro): no more home with the army back: at the front,
--with the army back it makes an LLT on its line once a retreat (stepTower, order 88), behind the army at its place as
--always.
--A point of the front line of the alliance as expander (AlliesAM:CommanderAt, BuildingsTM:makeLine).
--It flees when every builder does (BuildersTM:flee, order 50). Where (order 87, pandaro: the units are its defence; Flee),
--by the distance from the middle of the base, its own and that of the middle of the army (armyMiddle): with the army
--ahead of it the army is called on the enemy that threatens it, as for a raid (MilitaryTM:HuntCall), and it goes home;
--with the army behind it it goes into the middle of the army, and stops there; with none, home. In the army, with no
--known enemy that may fire where it stands (fleeRatio nil) and its health not full, home to be repaired (fleeArmy).
--Stopped, in the army or at home, it hides (fleeTurn, order 87, pandaro): cloaked till the flight is over, only with an
--energy income of the team of CLOAK_INCOME or more, and at once no more under it or with the energy over, not again
--in that flight. Home to hide it takes no job (hidden it cannot work: the engine shows who builds); with less
--income the jobs of the base, as every builder
--The dgun (order 52, pandaro), at every turn, at any step and fleeing too (dgun): see there; why it does not fire, in
--the black box (order 53, dgunNo)
CommanderB = class(BuildersB)

local STEPS = { "expansion", "front", "t2mex", "home" } --the names of the steps, for the lines
--order 64 (pandaro): behind the row of the army and in from its flanks by this part of its build distance (armyPlace)
local BEHIND_PART = 0.75
--order 87 (pandaro: in the first minutes the cloak may choke us): the energy income of the team from which it hides
local CLOAK_INCOME = 1000 --@tune 500 2000
--the cloak of BAR (luarules/gadgets/unit_cloak.lua): it refuses CMD.CLOAK, the one of ShardUnit:Cloak
local CMD_WANT_CLOAK = GameCMD and GameCMD.WANT_CLOAK
local CLOAK, UNCLOAK = { 1 }, { 0 } ---@type number[], number[] its parameters

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitHealth = Spring.GetUnitHealth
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
	--order 66: the centre of the expansion (laneCentre), and BuildingsTM.areaDead when it was made
	self.centreX, self.centreZ, self.centreDead = nil, nil, nil ---@type number?, number?, integer?
	--the dgun: the allies by it (x, z, metal; stripMetal), and the shot given, for its line (dgunLine)
	self.NEAR_X, self.NEAR_Z, self.NEAR_M = {}, {}, {} ---@type number[], number[], number[]
	self.DGUN_PARAMS = { 0, CMD.MANUALFIRE, 0, 0 } ---@type number[] of CMD.INSERT: first, the command, no option, target
	self.dgunID = nil ---@type integer? the target of the shot given
	self.dgunFrame, self.dgunSeen = 0, false ---@type integer, boolean when given, and its command seen
	self.dgunName, self.dgunMetal, self.dgunAllies, self.dgunEnergy = "", 0, 0, 0 ---@type string, number, number, number
	self.DGUN_IN = {} ---@type table<integer, integer> enemy in the range of the dgun -> the look it was there (dgunNo)
	self.dgunLook = 0 ---@type integer
	self.armyX, self.armyZ = nil, nil ---@type number?, number? where its last FIGHT behind the army went (armyFight)
	--order 60: the last vote with the army that gave no tower: its place and frame (armyTower)
	self.voteNoX, self.voteNoZ, self.voteNoFrame = nil, nil, 0 ---@type number?, number?, integer
	self.pushing = false ---@type boolean order 64: it follows the push (pushTurn)
	self.walkX, self.walkZ = nil, nil ---@type number?, number? where its last MOVE went (walkTo)
	self.breachNext, self.breachOpen = 0, false ---@type integer, boolean the breach looked at (t2MexLeader)
	self.withPush = false ---@type boolean it follows the push, or comes back from it with the army (order 88, pushTurn)
	self.stepRetreat = 0 ---@type integer the retreat of the army (MilitaryTM.retreats) of its last LLT (stepTower)
	--the last armyPlace: the middle of the base, the way to the army (a unit vector), the middle of the army from the base
	--along it (notPast)
	self.baseX, self.baseZ, self.wayX, self.wayZ, self.depth = 0, 0, 1, 0, 0 ---@type number, number, number, number, number
	--order 87, of the flight (Flee): where it stops, with no job (army, home; nil: at home with the jobs of the base),
	--the cloak on, and no more cloak in this flight (the income or the energy ended it)
	self.fleeStop = nil ---@type string?
	self.hidden, self.hideOver = false, false ---@type boolean, boolean
	BuildersB.Init(self)
	local DEF = UnitDefs[self.UNIT.defId]
	self.cloakCost = DEF and DEF.cloakCost or 0 ---@type number the energy a second of the cloak, standing
end

function CommanderB:OwnerDead() --no more a point of the front line
	self.ai.alliesam:CommanderAt(self.ai.builderstm.teamId, nil, nil)
	if self.dgunID then
		self:dgunLine(self.game:Frame())
	end
	self.ai.militarytm:HuntCall(self.id)
	BuildersB.OwnerDead(self)
end

function CommanderB:StepName()
	return STEPS[self.step]
end

--the step that can be now, and why it changes (see the top): tower (out of the expansion); t3 (home); t2mex; line
--(home no more), none or breach (no T2 of the extractors to follow). Order 87 (pandaro): t3 and t2mex from the
--expansion too
function CommanderB:nextStep(frame)
	if self.ai.enemyam:ArmyLevel() >= 3 then
		return 4, "t3"
	end
	local leader, why = self:t2MexLeader(frame)
	if leader then
		return 3, "t2mex"
	end
	if self.step == 4 then
		return 2, "line"
	elseif self.towerAhead then
		return 2, self.step == 1 and "tower" or why
	end
	return self.step == 2 and 2 or 1, why
end

--the T2 of the extractors it follows (step 3): one that leads (BuildersTM:leads), then alive and not fled, while the
--breach is closed; else nil, and why: none, breach
function CommanderB:t2MexLeader(frame)
	local builderstm = self.ai.builderstm
	local leader = builderstm.t2Mex ---@type table?
	local alive = leader and builderstm.BUILDERS[leader.id] == leader and not leader.home
	if not alive or self.step ~= 3 and not builderstm:leads(leader) then
		return nil, "none"
	end
	if frame >= self.breachNext then
		self.breachNext, self.breachOpen = frame + BuildersTM.HELP_RECHECK, builderstm:openBreach() > 0
	end
	if self.breachOpen then
		return nil, "breach"
	end
	return leader, nil
end

--its turn (BuildersTM:Update), after the opening: out of home its step, and the push; then its point of the front line
function CommanderB:Turn(frame)
	if self.ready then
		self:dgun(frame)
	end
	if self.ready and self.home then
		self:fleeTurn(frame)
	end
	if not self.ready or not self.ai.tactictm:OpeningOver() then
		return
	end
	if not self.home and not self.recalled then
		self:stepTurn(frame)
		self:pushTurn(frame)
	end
	self:linePoint()
end

--order 65 (pandaro): a building of its own under way (begun, not helped nor reclaimed), or the extractor or the tower
--of its pair still to make or ordered (pairStart, pairJob): it finishes it before it changes (see the top)
function CommanderB:busy()
	local job = self.job
	if not job or job == "assist" or job == "reclaim" then
		return false
	end
	return self.buildingID ~= nil or self.pairNext ~= nil or self.need == "pair" or self.need == "pairTower"
end

function CommanderB:stepTurn(frame)
	local step, why = self:nextStep(frame)
	if step ~= self.step and not self:busy() then
		self:stepLine(frame, step, why)
		self.step = step
		local builderstm = self.ai.builderstm
		builderstm:release(self)
		builderstm:posts(nil)
		builderstm:assign(self)
	end
end

--order 64: at the front it follows the push or not (mayPush); at a change it leaves its job (a job at the next turns),
--a line commanderpush; order 65: not while busy. withPush: till the army is back from the push (order 88)
function CommanderB:pushTurn(frame)
	local follows, why = false, "step"
	if self.step == 2 then
		follows, why = self:mayPush()
	end
	if follows ~= self.pushing and not self:busy() then
		self.pushing = follows
		self:pushLine(frame, follows and "follow" or "leave", why or "go")
		self.ai.builderstm:release(self)
		self:Wait()
	end
	self.withPush = self.pushing or self.withPush and self.ai.militarytm.returning
end

--it may follow the push (see the top): true; else false and why: nopush, estimate, t2, place, unsafe
function CommanderB:mayPush()
	local k, ahead = self.ai.militarytm:PushAdvantage()
	if not k then
		return false, "nopush"
	elseif not ahead then
		return false, "estimate"
	elseif self.ai.enemyam:ArmyLevel() >= 2 then
		return false, "t2"
	end
	local x, z = self:armyPlace()
	local health, most = spGetUnitHealth(self.id)
	if not x or not health or most <= 0 then
		return false, "place"
	elseif self.ai.builderstm:fleesAt(self, x, z, health / most) then
		return false, "unsafe"
	end
	return true, nil
end

function CommanderB:linePoint() --expander, out of home: the centre of its cell a point of the line; else none
	local x, _, z = spGetUnitPosition(self.id)
	local grid = self.ai.gridgm
	local i = x and not self.home and self.step == 1 and grid:RawPosToIndex(x, z)
	local POS = i and grid.CELLS[i].POS or nil
	self.ai.alliesam:CommanderAt(self.ai.builderstm.teamId, POS and POS.x, POS and POS.z)
end

--its job after the opening, out of home (BuildersTM:assign): true. Expander its extractor (expand), else the towers of
--the line as before (order 44: frontNano, frontTower); an enemy tower ahead (towerAhead): it waits for its turn, out of
--the expansion. Then the T1 lab without an eco (order 60); t2mex it follows the T2 of the extractors; home its jobs
--there (homeJob); front its jobs with the army (armyJob); else to the cell of its section of the line closest to it
--(BuildingsTM:WorkPoint) if it is not in it, where it waits
function CommanderB:Job()
	local builderstm = self.ai.builderstm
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
	elseif self.step == 3 and builderstm.t2Mex then
		builderstm:follow(self, builderstm.t2Mex)
		self.need = "commander:t2mex"
		return true
	elseif self.step == 4 then
		return self:homeJob()
	elseif self:stepTower() or self:armyJob() then
		return true
	end
	self.armyX = nil
	local x, _, z = spGetUnitPosition(self.id)
	local frontX, frontZ = nil, nil ---@type number?, number?
	if x then
		frontX, frontZ = self.ai.buildingstm:WorkPoint(x, z)
	end
	self:Wait()
	local grid = self.ai.gridgm
	if frontX and grid:RawPosToIndex(frontX, frontZ) ~= grid:RawPosToIndex(x, z) then
		self:walkTo(frontX, frontZ, "place")
	end
	self.need = "commander:wait"
	return true
end

--home (step 4): a job of the eco in the base or it helps there (limitOf home), else it walks to the middle of the base
--and waits there; true
function CommanderB:homeJob()
	local builderstm = self.ai.builderstm
	if builderstm:intentJob(self, true) or builderstm:tryHelp(self) then
		return true
	end
	self.armyX = nil
	self:Wait()
	self.need = "commander:home"
	local x, _, z = spGetUnitPosition(self.id)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if x and baseX and not builderstm:InBase(x, z) then
		self:walkTo(baseX, baseZ, "place")
	end
	return true
end

--order 68 (pandaro): at the front, the army back, an LLT once a retreat (order 88, the reviewer), at the point of the
--line back (MilitaryTM:backPoints) closest to it: on the free place of the role outpost closest to that
--(BuildersTM:tryOutpost); true if taken
function CommanderB:stepTower()
	local militarytm = self.ai.militarytm
	local x, _, z = spGetUnitPosition(self.id)
	if militarytm.army ~= "back" or not x or self.stepRetreat == militarytm.retreats then
		return false
	end
	self.stepRetreat = militarytm.retreats
	local XS, ZS, points = militarytm:backPoints()
	local best, least = 0, math.huge
	for k = 1, points do
		local distance = Toolbox.DistanceSquared(XS[k], ZS[k], x, z)
		if distance < least then
			best, least = k, distance
		end
	end
	if best == 0 or not self.ai.builderstm:tryOutpost(self, "llt", XS[best], ZS[best]) then
		return false
	end
	self.need = "commander:steptower"
	return true
end

--order 64: a MOVE to x, z, not given again while it walks there (its job looked at again at every turn)
function CommanderB:walkTo(x, z, why)
	if spGetUnitCurrentCommand(self.id) ~= CMD.MOVE or self.walkX ~= x or self.walkZ ~= z then
		self.walkX, self.walkZ = x, z
		self:Move(x, z, why)
	end
end

--the middle of the units of the army (MilitaryTM LINES[0]) and how many; nil without one
function CommanderB:armyMiddle()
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
function CommanderB:armyPlace()
	local LINE = self.ai.militarytm.LINES[0]
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local x, _, z = spGetUnitPosition(self.id)
	local middleX, middleZ = self:armyMiddle()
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
	local inset = BEHIND_PART * (self.UNIT.buildDistance or 0)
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
	self.baseX, self.baseZ, self.wayX, self.wayZ, self.depth = baseX, baseZ, wayX, wayZ, depth
	return placeX, placeZ, radius, self.ai.militarytm.LINE_MOVE
end

--x, z moved toward the closest mobile antiair of the army LINE until within its range on the air (order 63); as it is
--without one
function CommanderB:towards(LINE, x, z)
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
--way to it (of the last armyPlace); else not beyond the line (order 88: BuildingsTM:BeyondWork; before that rule holds,
--not past the line, Passed)
function CommanderB:mayWork(x, z)
	if self.pushing then
		return (x - self.baseX) * self.wayX + (z - self.baseZ) * self.wayZ <= self.depth
	end
	local buildingstm = self.ai.buildingstm
	local beyond = buildingstm:BeyondWork(x, z)
	if beyond == nil then
		return buildingstm:Passed(x, z) ~= false
	end
	return not beyond
end

--its job at the front (see the top): true if it has one, FIGHT at its place too; false without the army, or with the
--army in a push it does not follow, or its place beyond the line (order 88) if it did not follow the push that comes back
function CommanderB:armyJob()
	if self.ai.militarytm.army == "push" and not self.pushing then
		return false
	end
	local x, z, radius, move = self:armyPlace()
	if not x or not self.withPush and self.ai.buildingstm:BeyondWork(x, z) then
		return false
	end
	local mexOrTower = self:armyMex(x, z, radius) or self:armyTower(x, z, radius, move)
	if mexOrTower or self:lineNano(x, z, radius) or self:armyRadar(x, z, radius) then
		self.armyX = nil
		return true
	end
	self:Wait()
	self.need = "commander:army"
	local unitX, _, unitZ = spGetUnitPosition(self.id)
	local moved = not self.armyX or Toolbox.DistanceSquared(x, z, self.armyX, self.armyZ) > move * move
	if moved or unitX and self.ai.militarytm:WorkNear(self, unitX, unitZ) then
		self.armyX, self.armyZ = x, z
		self:Fight(x, z, self.withPush and self.ai.militarytm:armyWhy() or "place")
	end
	return true
end

--order 64: the nano turret of the line (BuildersTM:frontNano) in the area, not following a push; true if taken
function CommanderB:lineNano(x, z, radius)
	return not self.pushing and self.ai.builderstm:frontNano(self, x, z, radius)
end

--the extractor of the spot of the push, the army arrived (order 59): free, in the area, where it may work (mayWork), no
--builder of level 1 with the push (BuildersTM.pushExpanderID) nor in the area; true if taken
function CommanderB:armyMex(x, z, radius)
	local militarytm, buildingstm, builderstm = self.ai.militarytm, self.ai.buildingstm, self.ai.builderstm
	local k, defID = militarytm.pushArrived and militarytm.pushSpot, builderstm.DEFS.mex
	if not k or not defID or buildingstm.SPOT_STATE[k] ~= 0 or builderstm.pushExpanderID then
		return false
	end
	local spotX, spotZ = buildingstm:SpotAt(k)
	if Toolbox.DistanceSquared(x, z, spotX, spotZ) > radius * radius or not builderstm:builds(self, defID) then
		return false
	elseif not self:mayWork(spotX, spotZ) then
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
--make (mayDefend), safe (safeTower), where it may work (mayWork), with a free place (PlacementTM:PlaceInCell); true if
--taken, a line towervote. Order 60: a vote with no tower is not made again before the place moved more than move or
--HELP_RECHECK passed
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
		local may = self:mayWork(POS.x, POS.z) and builderstm:mayDefend(self, defID, POS.x, POS.z)
		if may and builderstm:safeTower(self, POS.x, POS.z) then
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

--the radar of RadarPlace in the area (order 59), where it may work (mayWork), with the economy of the radar of the
--static; true if taken
function CommanderB:armyRadar(x, z, radius)
	local builderstm = self.ai.builderstm
	local defID = builderstm.DEFS.radar
	if not defID or not builderstm:builds(self, defID) or not builderstm:staticEconomy("radar") then
		return false
	end
	local kind, placeX, placeZ, distance, value = builderstm:RadarPlace(defID)
	if not kind or Toolbox.DistanceSquared(x, z, placeX, placeZ) > radius * radius then
		return false
	elseif not self:mayWork(placeX, placeZ) then
		return false
	elseif not builderstm:tryOutpost(self, "radar", placeX, placeZ) then
		return false
	end
	self.need = "commander:radar"
	builderstm:radarLine(self, "commander", kind, distance, value)
	return true
end

--the extractor of the expander (see the top): of the free spots of its lane (BuildingsTM:Spots) the ones ahead first,
--then the others, of each the shortest road from it first, that has a road with no threat (PlacementTM:SafeRoad); order
--87: only before the middle (FootPart under 0.5; with p nil any, as commanderPoints); one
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
		local p = buildingstm:FootPart(grid:RawPosToIndex(spotX, spotZ))
		if buildingstm:MayWork(spotX, spotZ) and not (p and p >= 0.5) then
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

--order 66 (pandaro): the centre of the expansion, half way straight ahead of its start (straightCentre); made once,
--and again only when the areas are made again (BuildingsTM.areaDead), with a line commander event=centre; nil before
--the areas, or without one
function CommanderB:laneCentre()
	local buildingstm = self.ai.buildingstm
	if not buildingstm.areaMade then
		return nil
	end
	if self.centreDead ~= buildingstm.areaDead then
		self.centreDead = buildingstm.areaDead
		self.centreX, self.centreZ = self:straightCentre()
		self:centreLine()
	end
	return self.centreX, self.centreZ
end

--the line from our start to the enemy one in front (the one alive in our lane, the closest of them; else the closest
--alive): of the cells of the lane whose centre is within a cell of it and that the commander reaches from our start
--(MapGM:Reachable) the one with the highest Middle, the first of two; with none, the cell of the lane it reaches closest
--to the middle of the line. Its centre; nil without the starts or such a cell
function CommanderB:straightCentre()
	local buildingstm, grid, mapgm = self.ai.buildingstm, self.ai.gridgm, self.ai.mapgm
	local START = self.ai.alliesam.STARTS[self.ai.builderstm.teamId]
	if not START then
		return nil
	end
	local fromX, fromZ = START.x, START.z
	local enemyam, ENEMY, lane, closest = self.ai.enemyam, nil, false, math.huge ---@type table, table?, boolean, number
	for team, OTHER in pairs(enemyam.STARTS) do
		if not enemyam.DEAD[team] then
			local inLane = buildingstm:InLane(OTHER.x, OTHER.z)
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
	local reach2, mtype = grid.gridSize * grid.gridSize, self.UNIT.mtype
	local best, most, near, nearest = nil, -1, nil, math.huge ---@type integer?, number, integer?, number
	for i = 1, grid.gridArea do
		local POS = buildingstm.LANE[i] and grid.CELLS[i].POS
		if POS and mapgm:Reachable(mtype, fromX, fromZ, POS.x, POS.z) then
			local along = length2 > 0 and ((POS.x - fromX) * wayX + (POS.z - fromZ) * wayZ) / length2 or 0
			along = math.max(0, math.min(1, along))
			if Toolbox.DistanceSquared(POS.x, POS.z, fromX + along * wayX, fromZ + along * wayZ) <= reach2 then
				local middle = buildingstm:Middle(i)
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

-- the flight (order 87, see the top)

--it leaves (BuildersTM:leave, its job released): where, for the line bflee: army, call (home, the army called), home
function CommanderB:Flee()
	self.fleeStop, self.hideOver = nil, false
	local x, _, z = spGetUnitPosition(self.id)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local armyX, armyZ = self:armyMiddle()
	local to = "home"
	if x and baseX and armyX then
		if self:armyBehind(x, z, armyX, armyZ) then
			self.fleeStop = "army"
			self:walkTo(armyX, armyZ, "flee")
			return "army"
		elseif self.fleeRatio >= 0 and self.ai.militarytm:HuntCall(self.id, x, z) then --an enemy that may fire at it
			to = "call"
		end
	end
	self:fleeHome()
	return to
end

--the middle of the army is not farther from the middle of our base than x, z
function CommanderB:armyBehind(x, z, armyX, armyZ)
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if not baseX then
		return false
	end
	return Toolbox.DistanceSquared(armyX, armyZ, baseX, baseZ) <= Toolbox.DistanceSquared(x, z, baseX, baseZ)
end

--home: with the energy to hide to the middle of the base, with no job, where it stops; else as every builder (goHome)
function CommanderB:fleeHome()
	local builderstm = self.ai.builderstm
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if baseX and self:mayHide() then
		builderstm:release(self)
		self.fleeStop = "home"
		self:walkTo(baseX, baseZ, "flee")
	else
		self.fleeStop = nil
		builderstm:goHome(self)
	end
end

--why it may not be cloaked now: income (the average one of the team, EconomyTM, under CLOAK_INCOME), energy (not more
--than a second of the cloak stored); nil if it may
function CommanderB:cloakNo()
	if self.ai.economytm:Now("energy", "income") < CLOAK_INCOME then
		return "income"
	elseif (spGetTeamResources(self.ai.id, "energy") or 0) <= self.cloakCost then
		return "energy"
	end
	return nil
end

function CommanderB:mayHide()
	return CMD_WANT_CLOAK ~= nil and not self.hideOver and not self:cloakNo()
end

--its turn while it flees, after BuildersTM:flee
function CommanderB:fleeTurn(frame)
	local why = self.hidden and self:cloakNo()
	if why then
		self.hideOver = true
		self:hide(frame, false, why)
	end
	if self.fleeStop == "army" then
		self:fleeArmy(frame)
	elseif self.fleeStop == "home" and not self.hidden and not self:mayHide() then
		self:fleeHome() --no more to hide: the jobs of the base
	end
	if not self.hidden and self:stopped(frame) and self:mayHide() then
		self.fleeStop = self.fleeStop or "home"
		self:Clear() --no more looked at for a job (BuildersTM:Update)
		self:hide(frame, true)
	end
end

function CommanderB:stopped(frame) --with no job, and its last order over
	local late = frame - self.orderFrame > BuildersTM.ORDER_GRACE
	return late and not self.job and not spGetUnitCurrentCommand(self.id)
end

--in the army, or on its way there: home if the army is no more, or if it stopped with no known enemy that may fire
--where it is and its health not full; else, not hidden, after the middle of the army once that moved more than
--LINE_MOVE, if it is not ahead of it
function CommanderB:fleeArmy(frame)
	local x, _, z = spGetUnitPosition(self.id)
	local armyX, armyZ = self:armyMiddle()
	local health, most = spGetUnitHealth(self.id)
	if not x or not health then
		return
	end
	local safe = self:stopped(frame) and health < most and not self.ai.builderstm:fleeRatio(x, z)
	if not armyX or safe then
		if self.hidden then
			self:hide(frame, false, "home") --it does not walk cloaked: ten times the energy
		end
		self:fleeHome()
		return
	end
	local move = self.ai.militarytm.LINE_MOVE
	local moved = Toolbox.DistanceSquared(armyX, armyZ, self.walkX, self.walkZ) > move * move
	if moved and not self.hidden and self:armyBehind(x, z, armyX, armyZ) then
		self:walkTo(armyX, armyZ, "flee")
	end
end

--the cloak on or off, one order; "[SGO bb] <frame> <team> commander unit=10 event=cloak to=army income=1200 energy=900
--x=300 z=420", "event=uncloak why=end": end (the flight over), income, energy, home (from the army home)
function CommanderB:hide(frame, on, why)
	self.hidden = on
	self.game:GiveOrder(self.id, CMD_WANT_CLOAK, on and CLOAK or UNCLOAK, 0, "1-1")
	if DebugGM.BLACKBOX then
		local x, _, z = spGetUnitPosition(self.id)
		local line = string.format(
			"unit=%d event=%s%s to=%s income=%d energy=%d x=%d z=%d",
			self.id,
			on and "cloak" or "uncloak",
			why and " why=" .. why or "",
			tostring(self.fleeStop),
			self.ai.economytm:Now("energy", "income"),
			spGetTeamResources(self.ai.id, "energy") or 0,
			x or 0,
			z or 0
		)
		DebugGM.BB(frame, self.ai.builderstm.teamId, "commander", line)
	end
end

function CommanderB:FleeOver(frame) --it is back (BuildersTM:flee): no cloak, no call
	if self.hidden then
		self:hide(frame, false, "end")
	end
	self.fleeStop, self.hideOver = nil, false
	self.ai.militarytm:HuntCall(self.id)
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

--a line commander: its step changes (why: see nextStep), where it is, the middle of the army (0, 0 without one)
function CommanderB:stepLine(frame, step, why)
	if DebugGM.BLACKBOX then
		local x, _, z = spGetUnitPosition(self.id)
		local armyX, armyZ = self:armyMiddle()
		local text = "unit=%d step=%d name=%s from=%d why=%s x=%d z=%d armyx=%d armyz=%d"
		local line =
			string.format(text, self.id, step, STEPS[step], self.step, why, x or 0, z or 0, armyX or 0, armyZ or 0)
		DebugGM.BB(frame, self.ai.builderstm.teamId, "commander", line)
	end
end

--order 66, a line commander event=centre: the centre of the expansion made (laneCentre), 0, 0 without one
function CommanderB:centreLine()
	if DebugGM.BLACKBOX then
		local line = string.format("unit=%d event=centre x=%d z=%d", self.id, self.centreX or 0, self.centreZ or 0)
		DebugGM.BB(spGetGameFrame(), self.ai.builderstm.teamId, "commander", line)
	end
end

--order 64, a line commanderpush: it follows the push (event follow, why go) or leaves it (event leave, why of mayPush,
--or step: out of the front); the spot of the push (0 if none), where it is, the middle of the army (0, 0 without one)
function CommanderB:pushLine(frame, event, why)
	if DebugGM.BLACKBOX then
		local x, _, z = spGetUnitPosition(self.id)
		local armyX, armyZ = self:armyMiddle()
		local text = "unit=%d event=%s why=%s spot=%d x=%d z=%d armyx=%d armyz=%d"
		local spot = self.ai.militarytm.pushSpot or 0
		local line = string.format(text, self.id, event, why, spot, x or 0, z or 0, armyX or 0, armyZ or 0)
		DebugGM.BB(frame, self.ai.builderstm.teamId, "commanderpush", line)
	end
end
