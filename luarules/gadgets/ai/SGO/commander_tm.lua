--the choices of the commander (order 94, rules 17 and 18: the pair of CommanderB), a card for each commander of the
--team, made with its behaviour: the step it is at and the change to another one (NextStep), and the point it gives to the
--front line (LinePoint). It has no turn and hears no event: it answers when CommanderB asks, in the turn of BuildersTM.
--It gives no order: CommanderB leaves the job and takes the next. What each step does is told at the top of
--commander_b.lua
CommanderTM = class(Module)

local STEPS = { "expansion", "front", "t2mex", "home" } --the names of the steps, for the lines

local spGetUnitPosition = Spring.GetUnitPosition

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

--a line commander: its step changes (why: see NextStep), where it is, the middle of the army (0, 0 without one)
function CommanderTM:stepLine(CARD, frame, step, why)
	if DebugGM.BLACKBOX then
		local x, _, z = spGetUnitPosition(CARD.id)
		local armyX, armyZ = CARD.B:armyMiddle()
		local text = "unit=%d step=%d name=%s from=%d why=%s x=%d z=%d armyx=%d armyz=%d"
		local line =
			string.format(text, CARD.id, step, STEPS[step], CARD.step, why, x or 0, z or 0, armyX or 0, armyZ or 0)
		DebugGM.BB(frame, self.teamId, "commander", line)
	end
end
