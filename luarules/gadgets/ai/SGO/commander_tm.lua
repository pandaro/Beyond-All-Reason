shard_include("toolbox")

--the choices of the commander (order 94, rules 17 and 18: the pair of CommanderB), a card for each commander of the
--team, made with its behaviour: the step it is at and the change to another one (NextStep), and the point it gives to the
--front line (LinePoint); whether it follows the push (MayPush, order 64), its
--place with the army (ArmyPlace) and where it may work (MayWork); its job at each step (Job); when it flees
--(Flees, FleesAt) and where (Flee), and when it may hide (mayHide). It hears no event, and its one turn is the look of the dgun, whose target it chooses (LookDgun, dgunTarget);
--for the rest it answers who asks, CommanderB first, in the turn of BuildersTM. The order is given by CommanderB (Build, Wait, Fight, walkTo, hide, Shoot), told what and
--where, as BuildersTM does with a builder. What each step does is told at the top of commander_b.lua
CommanderTM = class(Module)

local STEPS = { "expansion", "front", "t2mex", "home", "t2lab", "t2eco" } --the names of the steps, for the lines
--order 64 (pandaro): behind the row of the army and in from its flanks by this part of its build distance (ArmyPlace)
local BEHIND_PART = 0.75
--order 155 (pandaro): the role whose level of the energy (ManagementTM:RoleEnergy) it has at a step; none: it only helps
local ENERGY_ROLES = { expansion = "expansion", front = "static", home = "eco" } ---@type table<string, string?>
--order 87 (pandaro: in the first minutes the cloak may choke us): the energy income of the team from which it hides
local CLOAK_INCOME = 1000 --@tune 500 2000
--pandaro: the part of its health under which it flees, with no enemy too, and always home (order 132)
local COMMANDER_HEALTH = 1 / 3

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetGameFrame = Spring.GetGameFrame
local spGetTeamResources = Spring.GetTeamResources
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spGetUnitDefID = Spring.GetUnitDefID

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
		pushing = false, ---@type boolean order 64: it follows the push (SetPush)
		--the last ArmyPlace: the middle of the base, the way to the army (a unit vector), the middle of the army from
		--the base along it (MayWork)
		baseX = 0, ---@type number
		baseZ = 0, ---@type number
		wayX = 1, ---@type number
		wayZ = 0, ---@type number
		fieldStep = 1, ---@type integer the step it goes back to after t2lab
		depth = 0, ---@type number
		--the retreat of the army (TacticTM.retreats) of its last LLT, and with which places given (BuildingsTM.choice) it
		--had none, huge once it had one (stepTower)
		stepRetreat = 0, ---@type integer
		stepChoice = 0, ---@type number
		armyX = nil, ---@type number? where its last FIGHT behind the army went (armyJob)
		armyZ = nil, ---@type number?
		--order 60: the last vote with the army that gave no tower: its place, its frame and with which places given
		--(BuildingsTM.choice) (armyTower)
		voteNoX = nil, ---@type number?
		voteNoZ = nil, ---@type number?
		voteNoFrame = 0, ---@type integer
		voteNoChoice = 0, ---@type integer
		--order 87: where its flight stops, with no job (army, home; nil: at home with the jobs of the base)
		fleeStop = nil, ---@type string?
		hideOver = false, ---@type boolean no more cloak in this flight (the income or the energy ended it: FleeTurn)
		DGUN_IN = {}, ---@type table<integer, integer> enemy in the range of the dgun -> the look it was there (dgunNo)
		dgunLook = 0, ---@type integer
	}
	self.CARDS[id] = CARD
	return CARD
end

function CommanderTM:Remove(id) --dead, or no longer ours; after BuildersTM:Remove, that still asks its step
	self.CARDS[id] = nil
end

function CommanderTM:Step(id) --1 to 6 (STEPS); nil for a unit that is no commander of ours
	local CARD = self.CARDS[id]
	return CARD and CARD.step
end

--it helps the T2 (steps 3, 5 and 6): with the advanced lab, or with the T2 of the extractors or of the economy. No victory of the army calls it
--then (order 111, pandaro: it stays there; BuildersTM:VictoryBuilder)
function CommanderTM:HelpsT2(id)
	local step = self:Step(id)
	return step == 3 or step == 5 or step == 6
end

function CommanderTM:StepName(id)
	return STEPS[self.CARDS[id].step]
end

--the turn of the dgun (SCHEDULE of ai.lua), more often than the one of BuildersTM: a target, with no shot under way
function CommanderTM:LookDgun()
	local B = self.ai.builderstm:Commander() ---@type table?
	if not B or not B.ready then
		return
	end
	local CARD, frame = self.CARDS[B.id], spGetGameFrame()
	if B:Shooting(frame) then
		self:dgunNo(CARD, frame, "pending", 0, 0)
		return
	end
	local ENEMY, metal, allies, energy, near, why = self:dgunTarget(CARD)
	if ENEMY then
		B:Shoot(ENEMY, metal, allies, energy, frame)
	end
	self:dgunNo(CARD, frame, why, energy, near)
end

--the target of the dgun (order 52, pandaro), with more energy stored than a shot costs: the
--known enemy of the ground (EnemyAM LIST with its type: not of the air, not under the water, not a commander, to whom
--the dgun does no harm) within the range of the dgun of the most metal whose strip (AlliesAM:StripMetal) has no more metal of the
--alliance than it; the first of two. Where it is now (EnemyAM:Where): its place in LIST is of the last turn of EnemyAM,
--and says only whose place to ask (MayBeNear). The allies are looked at with the first enemy in range.
--It (nil: none), its metal, the one of the alliance in its strip, the energy stored, the allies near (AlliesAM:Near), why
--none: energy, water, look. None with the commander under the water (Toolbox.LayerAt): there its dgun does not fire
--(firesubmersed), and the shot would hold it still (order 147, pandaro)
function CommanderTM:dgunTarget(CARD)
	local enemyam, alliesam, UNIT = self.ai.enemyam, self.ai.alliesam, CARD.B.UNIT
	local range, half, cost = UNIT.dgunRange or 0, UNIT.dgunHalf or 0, UNIT.dgunCost or 0
	local energy = range > 0 and spGetTeamResources(self.ai.id, "energy") or 0
	local x, _, z = spGetUnitPosition(CARD.id)
	if energy <= cost or not x then
		return nil, 0, 0, energy, 0, "energy"
	elseif Toolbox.LayerAt(UNIT, -Spring.GetGroundHeight(x, z)) == "S" then
		return nil, 0, 0, energy, 0, "water"
	end
	local near = nil ---@type integer?
	local BEST, most, allies = nil, 0, 0 ---@type table?, number, number
	for _, ENEMY in ipairs(enemyam.LIST) do
		local TARGET = ENEMY.UNIT
		local can = TARGET and TARGET.mtype ~= "air" and TARGET.mtype ~= "sub"
		local dearer = can and TARGET.category ~= "commander" and (TARGET.metalCost or 0) > most
		if dearer and enemyam:MayBeNear(ENEMY, x, z, range) then
			local enemyX, enemyZ = enemyam:Where(ENEMY.id)
			if enemyX and (enemyX - x) ^ 2 + (enemyZ - z) ^ 2 <= range * range then
				near = near or alliesam:Near(x, z, range + half, CARD.id)
				local metal = alliesam:StripMetal(near, x, z, enemyX, enemyZ, range, half)
				if metal <= TARGET.metalCost then
					BEST, most, allies = ENEMY, TARGET.metalCost, metal
				end
			end
		end
	end
	return BEST, most, allies, energy, near or 0, not BEST and "look" or nil
end

--order 53, the black box only: a line dgunno for every real enemy (the engine, not EnemyAM) mobile of the ground, not
--a commander, that comes within the range of the dgun (it was not there at the look before) while no shot is given:
--why (pending: a shot waits for its command; energy: not more than a shot costs; water: it is under the water; with look, of the enemy: type, EnemyAM
--does not know its type; allies, the metal of the alliance in its strip is more than its own; other). why nil: a shot
--is given, no line; near: the allies of AlliesAM:Near
function CommanderTM:dgunNo(CARD, frame, why, energy, near)
	local range = CARD.B.UNIT.dgunRange or 0
	local x, _, z = spGetUnitPosition(CARD.id)
	if not DebugGM.BLACKBOX or range <= 0 or not x then
		return
	end
	CARD.dgunLook = CARD.dgunLook + 1
	local IN, look, allyId, DEFS = CARD.DGUN_IN, CARD.dgunLook, self.ai.allyId, self.ai.armygm.DEFS
	for _, id in ipairs(spGetUnitsInCylinder(x, z, range) or {}) do --CAUTION: a table, the black box only
		local TARGET = spGetUnitAllyTeam(id) ~= allyId and DEFS[spGetUnitDefID(id) or 0] ---@type table|false
		local ground = TARGET and not TARGET.isImmobile and TARGET.mtype ~= "air" and TARGET.mtype ~= "sub"
		if ground and TARGET.category ~= "commander" then
			local enters = IN[id] ~= look - 1
			IN[id] = look
			if enters and why then
				self:dgunNoLine(CARD, frame, id, TARGET, why, energy, near, x, z)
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
function CommanderTM:dgunNoLine(CARD, frame, id, TARGET, why, energy, near, x, z)
	local targetX, _, targetZ = spGetUnitPosition(id)
	local ENEMY = self.ai.enemyam.ENEMIES[id]
	local allies = 0
	if why == "look" then
		why = "other"
		if not ENEMY or not ENEMY.UNIT then
			why = "type"
		elseif targetX then
			local UNIT = CARD.B.UNIT
			allies = self.ai.alliesam:StripMetal(near, x, z, targetX, targetZ, UNIT.dgunRange, UNIT.dgunHalf)
			why = allies > (TARGET.metalCost or 0) and "allies" or why
		end
	end
	local distance = targetX and math.sqrt((targetX - x) ^ 2 + (targetZ - z) ^ 2) or 0
	local text = string.format(
		"unit=%d target=%d def=%s metal=%d distance=%d why=%s allies=%d energy=%d",
		CARD.id,
		id,
		TARGET.name,
		TARGET.metalCost or 0,
		distance,
		why,
		allies,
		energy
	)
	DebugGM.BB(frame, self.teamId, "dgunno", text)
end

--the step that can be now, and why it changes (see the top of commander_b.lua): t3 (order 124, pandaro: from the first
--enemy of level 3 seen to the end of the match, the T2 of the economy, home while there is none); t2mex; none (no T2 of
--the extractors to follow). Order 87 (pandaro): t3 and t2mex from the
--expansion too, while that T2 leads (BuildersTM:leads: alive, not fled, with a job; block 2, pandaro: not beside one that
--waits), whatever is open in the line (order 108, pandaro). t2lab (pandaro, 26 December 2026): with no T2 of the extractors, our advanced lab to help (t2LabWork),
--from any step but t3; over with none, the step it had
function CommanderTM:NextStep(id, frame)
	local CARD = self.CARDS[id]
	if self.ai.enemyam:T3Seen() then
		return self.ai.builderstm.t2Eco and 6 or 4, "t3"
	end
	if self.ai.builderstm:leads(self.ai.builderstm.t2Mex) then
		return 3, "t2mex"
	elseif self:t2LabWork() then
		return 5, "t2lab"
	end
	if CARD.step == 5 then
		return CARD.fieldStep, "none"
	end
	return CARD.step == 2 and 2 or 1, "none"
end

--what it helps to have the first advanced builder (step 5), its unit ID, and true if it is a builder: the builder of ours
--that took the advanced lab, from the order to the lab finished; the lab under way whose builder is gone; the lab
--finished, till its first advanced builder is out (BuildersTM.T2_OUT). nil with none, or with a T2 of the extractors
--(BuildersTM.t2Mex), ours or given: that one is followed
function CommanderTM:t2LabWork()
	local builderstm, alliesam = self.ai.builderstm, self.ai.alliesam
	local defId = not builderstm.t2Mex and self.ai.labstm:T2Lab()
	if not defId then
		return nil
	end
	for _, builder in ipairs(builderstm.LIST) do
		local takes = builder.job == "lab" and builder.defID == defId and not builder.isCommander
		if takes and not alliesam:Fled(builder.id) then
			return builder.id, true
		end
	end
	for _, CARD in ipairs(alliesam:List(self.teamId, "factory")) do
		if CARD.UNIT.defId == defId and not (CARD.finished and builderstm.T2_OUT[1]) then
			return CARD.id, false
		end
	end
	return nil
end

function CommanderTM:T2LabNew(id) --at step 5, what it helps is not what it is to help now (t2LabWork)
	local B, target = self.CARDS[id].B, self:t2LabWork()
	return target ~= nil and target ~= (B.job == "follow" and B.leaderID or B.job == "assist" and B.buildingID)
end

function CommanderTM:t2LabJob(CARD) --step 5: it guards what t2LabWork says, nothing else; true
	local B, builderstm = CARD.B, self.ai.builderstm ---@type table, table
	local target, isBuilder = self:t2LabWork()
	if isBuilder then
		builderstm:follow(B, builderstm.BUILDERS[target])
	elseif target and self:T2LabNew(CARD.id) then
		builderstm:release(B)
		B:Assist(target, false) --not as a lab: it stays between two batches too (BuildersTM:check)
	end
	B.need = "commander:t2lab"
	return true
end

--it changes to the step of NextStep (CommanderB:stepTurn, Job), with its line; its FIGHT behind the army is given again
--when it is back there
function CommanderTM:SetStep(id, frame, step, why)
	local CARD = self.CARDS[id]
	self:stepLine(CARD, frame, step, why)
	if step == 5 then
		CARD.fieldStep = CARD.step == 2 and 2 or 1
	end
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
--(order 95: it begins with its strength SAFE_ENTER times the enemies at its place, it goes on until it would flee there)
function CommanderTM:MayPush(id)
	local CARD = self.CARDS[id]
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
	local flees, ratio = self:FleesAt(id, x, z)
	if flees or ratio and not CARD.pushing and ratio < ControlAM.SAFE_ENTER then
		return false, "unsafe"
	end
	return true, nil
end

--the middle of the units of the army (MilitaryTM.LINES) and how many; nil without one
function CommanderTM:ArmyMiddle()
	local LINE = self.ai.militarytm.LINES[Toolbox.FRONT_KEY]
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
	local LINE = self.ai.militarytm.LINES[Toolbox.FRONT_KEY]
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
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
--(tryT1Again), out of the expansion without an eco (order 60), then the energy (energyJob); with no lab of ours at all it is of a builder, or the
--opening is open again and the commander plays it (S8, ManagementTM:LookOpening).
--Expander its extractor (BuildersTM:expanderMex), else the towers of the line as before (order 44: frontNano,
--frontTower); t2mex it follows the T2 of
--the extractors, t2eco the T2 of the economy; t2lab it helps the advanced lab (t2LabJob); home its jobs there (homeJob); front its jobs with the army (armyJob); else to the cell of its section
--of the line closest to it (TacticTM:ClosestFront) if it is not in it, where it waits; where it is if it is lost there
--(mayGo). Block 2: free, the step is looked at first (NextStep), so no job is taken at a step that is over, to be left
--at the next turn; the posts of the builders do not read its step, they stay
function CommanderTM:Job(id)
	local CARD = self.CARDS[id]
	local B = CARD.B ---@type table
	local frame = spGetGameFrame()
	local next, why = self:NextStep(id, frame)
	if next ~= CARD.step then
		self:SetStep(id, frame, next, why)
	end
	local builderstm, step = self.ai.builderstm, CARD.step
	if step ~= 1 and not builderstm:EcoAlive() and builderstm:tryT1Again(B, false) then
		CARD.armyX = nil
		return true
	elseif self:energyJob(B, STEPS[step]) then
		CARD.armyX = nil
		return true
	elseif step == 1 then
		if builderstm:expanderMex(B) then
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
	elseif step == 6 then
		builderstm:follow(B, builderstm.t2Eco)
		B.need = "commander:t2eco"
		return true
	elseif step == 4 then
		return self:homeJob(CARD)
	elseif step == 5 then
		return self:t2LabJob(CARD)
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

--order 155 (pandaro): the energy by the role of its step (ENERGY_ROLES), before the other jobs of it: true if taken
function CommanderTM:energyJob(B, name)
	local role = self.ai.managementtm.ENERGY_LEVELS and ENERGY_ROLES[name]
	return role and self.ai.builderstm:energyJob(B, role) or false
end

--order 95: it may go to wait at x, z: its strength over the enemies there is SAFE_ENTER or more (it would flee at 1,
--FleesAt): else, back from a flight, it would go again to the place it lost
function CommanderTM:mayGo(CARD, x, z)
	local ratio = self.ai.controlam:StayRatio(CARD.B.UNIT, x, z, self.teamId, CARD.id)
	return not ratio or ratio >= ControlAM.SAFE_ENTER
end

function CommanderTM:halt(CARD) --it stops where it is, if an order is still under way (but a shot of the dgun)
	local cmdID, x, _, z = spGetUnitCurrentCommand(CARD.id), spGetUnitPosition(CARD.id)
	if x and cmdID and cmdID ~= CMD.MANUALFIRE then
		CARD.B:Move(x, z, "place")
	end
end

--home (step 4): a job of the eco in the base, or it helps there (limitOf home), else it walks to the middle of the base
--and waits there; true
function CommanderTM:homeJob(CARD)
	local B = CARD.B ---@type table
	local builderstm = self.ai.builderstm
	if builderstm:intentJob(B, true) then
		return true
	elseif builderstm:tryHelp(B) then
		return true
	end
	CARD.armyX = nil
	B:Wait()
	B.need = "commander:home"
	local x, _, z = spGetUnitPosition(CARD.id)
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if x and baseX and not self.ai.alliesam:InBase(self.teamId, x, z) then
		B:walkTo(baseX, baseZ, "place")
	end
	return true
end

--order 68 (pandaro): at the front, the army back, an LLT once a retreat (order 88, the reviewer), the one of
--StaticTM:RetreatTower; true if taken. With no place, again only with more places given (BuildingsTM:LastChoice)
function CommanderTM:stepTower(CARD)
	local B = CARD.B ---@type table
	local tactictm, choice = self.ai.tactictm, self.ai.buildingstm.choice
	local looked = CARD.stepRetreat == tactictm.retreats and CARD.stepChoice >= choice
	if not tactictm.behind or not spGetUnitPosition(CARD.id) or looked then
		return false
	end
	CARD.stepRetreat, CARD.stepChoice = tactictm.retreats, choice
	local key, defID, x, z = self.ai.statictm:RetreatTower(B)
	if not key then
		return false
	end
	CARD.stepChoice = math.huge
	B:Build("llt", key, defID, x, z)
	B.need = "commander:steptower"
	return true
end

--its job at the front (see the top of commander_b.lua): true if it has one, FIGHT at its place too; false without the army, or with the
--army in a push it does not follow. Not following a push, with its place lost (mayGo, order 95) it waits where it is
function CommanderTM:armyJob(CARD)
	local B = CARD.B ---@type table
	if self.ai.tactictm:Out() and not CARD.pushing then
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
	local tower = self:armyTower(CARD, x, z, radius, move)
	if tower or self:lineNano(CARD, x, z, radius) or self:armyRadar(CARD, x, z, radius) then
		CARD.armyX = nil
		return true
	end
	B:Wait()
	B.need = "commander:army"
	local unitX, _, unitZ = spGetUnitPosition(CARD.id)
	local moved = not CARD.armyX or Toolbox.DistanceSquared(x, z, CARD.armyX, CARD.armyZ) > move * move
	if moved or unitX and self.ai.ecoam:WorkNear(self.teamId, B.id, B.UNIT, unitX, unitZ) then
		CARD.armyX, CARD.armyZ = x, z
		B:Fight(x, z, CARD.pushing and self.ai.tactictm:armyWhy() or "place")
	end
	return true
end

--order 64: the nano turret of the line (BuildersTM:frontNano) in the area, not following a push; true if taken
function CommanderTM:lineNano(CARD, x, z, radius)
	return not CARD.pushing and self.ai.builderstm:frontNano(CARD.B, x, z, radius)
end

--an LLT by the vote in the area within radius of x, z (StaticTM:AreaTower, order 59); true if taken. Order 60: a vote
--with no tower is not made again before the place moved more than move, or HELP_RECHECK passed: the pace of the
--work, not a rule of the game (what changes the answer has no event of its own); but at once with more places given
--(BuildingsTM:LastChoice)
function CommanderTM:armyTower(CARD, x, z, radius, move)
	local B = CARD.B ---@type table
	local frame, choice = spGetGameFrame(), self.ai.buildingstm.choice
	local noX, noZ = CARD.voteNoX, CARD.voteNoZ
	local recent = frame - CARD.voteNoFrame < BuildersTM.HELP_RECHECK and CARD.voteNoChoice >= choice
	if noX and recent and Toolbox.DistanceSquared(x, z, noX, noZ) <= move * move then
		return false
	end
	CARD.voteNoX, CARD.voteNoZ, CARD.voteNoFrame, CARD.voteNoChoice = x, z, frame, choice
	local key, defID, placeX, placeZ = self.ai.statictm:AreaTower(B, x, z, radius)
	if not key then
		return false
	end
	B:Build("defence", key, defID, placeX, placeZ)
	B.need = "commander:llt"
	CARD.voteNoX = nil
	return true
end

--the radar at the front: the first of PlacementTM:RadarPlaces in the area (order 59), where it may work (MayWork), that
--it can take (block 2: one refused, the next); true if taken. If the first of those is refused, a line radarno
--(BuildersTM:RadarNo)
function CommanderTM:armyRadar(CARD, x, z, radius)
	local B = CARD.B ---@type table
	local builderstm = self.ai.builderstm
	local defID = builderstm:DefOf(B, "radar")
	if not defID then
		return false
	end
	local refused = false
	for _, PLACE in ipairs(self.ai.placementtm:RadarPlaces(defID)) do
		local placeX, placeZ = PLACE.x, PLACE.z
		local inside = Toolbox.DistanceSquared(x, z, placeX, placeZ) <= radius * radius
		if inside and self:MayWork(CARD.id, placeX, placeZ) then
			local taken, why = builderstm:tryOutpost(B, "radar", placeX, placeZ)
			if taken then
				B.need = "commander:radar"
				builderstm:radarLine(B, "commander", PLACE.kind, PLACE.distance)
				return true
			elseif not refused then
				refused = true
				builderstm:RadarNo(B, "commander", PLACE.kind, placeX, placeZ, PLACE.distance, why)
			end
		end
	end
	return false
end

--it is behind the army by FIGHT (armyJob), for the line push (MilitaryTM:pushRepairers); false for a unit that is no
--commander
function CommanderTM:WithArmy(id)
	local CARD = self.CARDS[id]
	return CARD ~= nil and CARD.armyX ~= nil
end

-- its flight (order 87, see the top of commander_b.lua)

--it would flee at x, z (order 116, pandaro): its strength over the enemies there (ControlAM:StayRatio) is 1 or less, in the
--base too. And the ratio, ours and theirs
function CommanderTM:FleesAt(id, x, z)
	local ratio, ours, foes = self.ai.controlam:StayRatio(self.CARDS[id].B.UNIT, x, z, self.teamId, id)
	return ratio ~= nil and ratio <= 1, ratio, ours, foes
end

--it flees from x, z, where it is, with this part of its health (BuildersTM:flee asks it at its turn): why, enemy (FleesAt)
--or health (under COMMANDER_HEALTH, with no enemy too); nil: it stays. And the ratio, ours and theirs
function CommanderTM:Flees(id, x, z, part)
	local flees, ratio, ours, foes = self:FleesAt(id, x, z)
	return flees and "enemy" or part < COMMANDER_HEALTH and "health" or nil, ratio, ours, foes
end

--order 132 (pandaro): under COMMANDER_HEALTH it goes home, not to the army
local function hurt(id)
	local health, most = spGetUnitHealth(id)
	return health ~= nil and health < COMMANDER_HEALTH * most
end

--it leaves (CommanderB:Flee): where, for the line bflee: army, home
function CommanderTM:Flee(id)
	local CARD = self.CARDS[id]
	local B = CARD.B ---@type table
	CARD.fleeStop, CARD.hideOver = nil, false
	local x, _, z = spGetUnitPosition(id)
	local baseX = self.ai.alliesam:Base(self.teamId)
	local armyX, armyZ = self:ArmyMiddle()
	if x and baseX and armyX and not hurt(id) and self:armyBehind(x, z, armyX, armyZ) then
		CARD.fleeStop = "army"
		B:walkTo(armyX, armyZ, "flee")
		return "army"
	end
	self:fleeHome(CARD)
	return "home"
end

--the middle of the army is not farther from the middle of our base than x, z
function CommanderTM:armyBehind(x, z, armyX, armyZ)
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if not baseX then
		return false
	end
	return Toolbox.DistanceSquared(armyX, armyZ, baseX, baseZ) <= Toolbox.DistanceSquared(x, z, baseX, baseZ)
end

--why it may not be cloaked now: income (the average one of the team, EconomyTM, under CLOAK_INCOME), energy (not more
--than a second of the cloak stored); nil if it may
function CommanderTM:cloakNo(CARD)
	if self.ai.economytm:Now("energy", "income") < CLOAK_INCOME then
		return "income"
	elseif (spGetTeamResources(self.ai.id, "energy") or 0) <= CARD.B.cloakCost then
		return "energy"
	end
	return nil
end

function CommanderTM:mayHide(CARD)
	return CARD.B.canCloak and not CARD.hideOver and not self:cloakNo(CARD)
end

--home: if it may hide to the middle of the base, with no job, where it stops; else as every
--builder (BuildersTM:goHome)
function CommanderTM:fleeHome(CARD)
	local B = CARD.B ---@type table
	local builderstm = self.ai.builderstm
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if baseX and self:mayHide(CARD) then
		builderstm:release(B)
		CARD.fleeStop = "home"
		B:walkTo(baseX, baseZ, "flee")
	else
		CARD.fleeStop = nil
		builderstm:goHome(B)
	end
end

--in its turn while it flees (CommanderB:fleeTurn): no more cloak if it may not be (cloakNo); on with
--the flight; true if it stopped and hides now, where it is
function CommanderTM:FleeTurn(id, frame)
	local CARD = self.CARDS[id]
	local B = CARD.B ---@type table
	local no = B.hidden and self:cloakNo(CARD)
	if no then
		CARD.hideOver = true
		B:hide(frame, false, no)
	end
	if CARD.fleeStop == "army" then
		self:fleeArmy(CARD, frame)
	elseif CARD.fleeStop == "home" and not B.hidden and not self:mayHide(CARD) then
		self:fleeHome(CARD) --no more to hide: the jobs of the base
	end
	if B.hidden or not B:stopped(frame) or not self:mayHide(CARD) then
		return false
	end
	CARD.fleeStop = CARD.fleeStop or "home"
	return true
end

--in the army, or on its way there: home if the army is no more, if it is hurt, or if it stopped with no known enemy that
--may fire where it is and its health not full; else, not hidden, after the middle of the army once that moved more than
--LINE_MOVE, if it is not ahead of it
function CommanderTM:fleeArmy(CARD, frame)
	local B = CARD.B ---@type table
	local x, _, z = spGetUnitPosition(CARD.id)
	local armyX, armyZ = self:ArmyMiddle()
	local health, most = spGetUnitHealth(CARD.id)
	if not x or not health then
		return
	end
	local controlam = self.ai.controlam
	local alone = not controlam:RatioAt(x, z, "seen", nil, controlam:Strength(B.UNIT, CARD.id))
	local safe = B:stopped(frame) and health < most and alone
	if not armyX or safe or hurt(CARD.id) then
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

function CommanderTM:FleeOver(id) --it is back (CommanderB:FleeOver)
	local CARD = self.CARDS[id]
	CARD.fleeStop, CARD.hideOver = nil, false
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
--or step: out of the front); the cell of the target of the push (0 if none), where it is, the middle of the army (0, 0 without one)
function CommanderTM:pushLine(CARD, frame, event, why)
	if DebugGM.BLACKBOX then
		local x, _, z = spGetUnitPosition(CARD.id)
		local armyX, armyZ = self:ArmyMiddle()
		local text = "unit=%d event=%s why=%s cell=%d x=%d z=%d armyx=%d armyz=%d"
		local T = self.ai.tactictm.PUSH
		local line = string.format(text, CARD.id, event, why, T and T.i or 0, x or 0, z or 0, armyX or 0, armyZ or 0)
		DebugGM.BB(frame, self.teamId, "commanderpush", line)
	end
end
