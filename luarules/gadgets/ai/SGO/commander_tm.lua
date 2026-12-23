shard_include("toolbox")

--the choices of the commander (order 94, rules 17 and 18: the pair of CommanderB), a card for each commander of the
--team, made with its behaviour: the step it is at and the change to another one (NextStep), and the point it gives to the
--front line (LinePoint); whether it follows the push (MayPush, order 64), its place with the army (ArmyPlace) and where
--it may work (MayWork). It has no turn and hears no event: it answers who asks, CommanderB first, in the turn of BuildersTM.
--It gives no order: CommanderB leaves the job and takes the next. What each step does is told at the top of
--commander_b.lua
CommanderTM = class(Module)

local STEPS = { "expansion", "front", "t2mex", "home" } --the names of the steps, for the lines
--order 64 (pandaro): behind the row of the army and in from its flanks by this part of its build distance (ArmyPlace)
local BEHIND_PART = 0.75

local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitHealth = Spring.GetUnitHealth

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
		towerAhead = false, ---@type boolean an enemy tower between it and its next extractor (TowerAhead)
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

function CommanderTM:TowerAhead(id) --CommanderB:expand found an enemy tower on its way: out of the expansion, for good
	self.CARDS[id].towerAhead = true
end

--the step that can be now, and why it changes (see the top of commander_b.lua): tower (out of the expansion); t3 (home);
--t2mex; line (home no more), none or breach (no T2 of the extractors to follow). Order 87 (pandaro): t3 and t2mex from
--the expansion too
function CommanderTM:NextStep(id, frame)
	local CARD = self.CARDS[id]
	if self.ai.enemyam:ArmyLevel() >= 3 then
		return 4, "t3"
	end
	local leader, why = self:t2MexLeader(CARD, frame)
	if leader then
		return 3, "t2mex"
	end
	if CARD.step == 4 then
		return 2, "line"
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
	local alive = leader and builderstm.BUILDERS[leader.id] == leader and not leader.home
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

function CommanderTM:SetStep(id, frame, step, why) --it changes to the step of NextStep (CommanderB:stepTurn), with its line
	local CARD = self.CARDS[id]
	self:stepLine(CARD, frame, step, why)
	CARD.step = step
end

function CommanderTM:LinePoint(id) --expander, out of home: the centre of its cell a point of the line; else none
	local CARD = self.CARDS[id]
	local x, _, z = spGetUnitPosition(id)
	local grid = self.ai.gridgm
	local i = x and not CARD.B.home and CARD.step == 1 and grid:RawPosToIndex(x, z)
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
function CommanderTM:MayPush(id)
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
	elseif self.ai.builderstm:fleesAt(self.CARDS[id].B, x, z, health / most) then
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
