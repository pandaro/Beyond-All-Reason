shard_include("toolbox")
shard_include("debug_gm")

--the state that ties the builders and the army of the team: the front line (tactic_line.lua), the push (tactic_push.lua),
--the hunt (tactic_hunt.lua), the calls of the builders (tactic_call.lua). What is built and what the labs make is not
--here: the economy is of ManagementTM (order 89), the armed towers of StaticTM (order 91), the labs and their lots of
--LabsTM (order 94), that has its choices in this turn (ChoiceTurn)
TacticTM = class(Module)

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition

function TacticTM:Name()
	return "TacticTM"
end

function TacticTM:internalName()
	return "tactictm"
end

function TacticTM:Scope()
	return "team"
end

function TacticTM:Init()
	self.teamId = self.ai.id ---@type integer
	self:initLine()
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.DRAW_POS = { x = 0, z = 0 } ---@type table
	self:initPush()
	self:initTargets()
	self:initHunt()
	self:initCalls()
end

-- the turn

function TacticTM:Update()
	self:lineTurn() --before the inputs of LabsTM: some of them ask where one may work
	self.ai.labstm:ChoiceTurn()
	self:DrawDebug()
end

-- the events: the units finished

function TacticTM:UnitCreated(_, unitDefId, teamId)
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	if teamId ~= self.teamId or not UNIT or not UNIT.isImmobile then
		return
	end
	self.ai.labstm:t2Created(unitDefId)
end

--a unit of ours finished, built or given (AIBase:UnitGiven tells a unit given as created, and built if it is
--finished): it is there; what it cost is spent only if the team built it, as its card says (not given)
function TacticTM:UnitBuilt(unit, unitDefId, teamId)
	if teamId ~= self.teamId then
		return
	end
	local unitID = unit:ID()
	self:unitArrived(unitID, unitDefId)
	local CARD = self.ai.alliesam:Unit(unitID) ---@type table?
	if not (CARD and CARD.given) then
		self.ai.labstm:CountSpent(unitDefId) --before BuildersTM hears the event (CountSpent)
	end
end

--a unit of ours finished, built or given: the level 2, the black box
function TacticTM:unitArrived(unitID, unitDefId)
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	if UNIT and UNIT.isImmobile then
		self.ai.labstm:t2Built(unitDefId)
		if DebugGM.BLACKBOX and StaticTM.IsTower(UNIT) then
			self:bbTower(unitID, UNIT)
		end
	end
end

function TacticTM:bbTower(unitID, UNIT) --the black box (DebugGM.BLACKBOX): a tower of ours finished, and where
	local x, _, z = spGetUnitPosition(unitID)
	if x then
		local where = self.ai.controlam:WhereFor(self.teamId, x, z, false) or "out"
		local text = string.format("def=%s x=%d z=%d where=%s", UNIT.name, x, z, where)
		DebugGM.BB(spGetGameFrame(), self.teamId, "tower", text)
	end
end

-- debug drawing: the decisions

local COLOURS = Toolbox.COLOURS
local CHANNEL = DebugGM.CHANNELS.tactictm ---@type integer of the drawings
--the state of the opening and the first option to build, of ManagementTM or of LabsTM, with the advantage, on the base
function TacticTM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	self:drawLine()
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if baseX then
		local POS = self.DRAW_POS
		POS.x, POS.z = baseX, baseZ
		self.map:DrawPoint(POS, COLOURS.white, self:stateText(), CHANNEL)
	end
end

--"opening at builder1 | build mex 0.80 | advantage 1.20"
function TacticTM:stateText()
	local managementtm, labstm = self.ai.managementtm, self.ai.labstm
	local first, other = managementtm:firstBuild(), labstm:firstBuild()
	if not first or other and other.score > first.score then
		first = other
	end
	return string.format(
		"opening %s | build %s %.2f | advantage %.2f",
		managementtm:StateText(),
		first and first.name or "-",
		first and first.score or 0,
		labstm.VALUES.advantage or 0
	)
end

shard_include("tactic_push")
shard_include("tactic_hunt")
shard_include("tactic_call")
shard_include("tactic_line")
