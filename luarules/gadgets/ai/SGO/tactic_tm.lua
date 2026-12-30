shard_include("toolbox")
shard_include("debug_gm")

--the state that ties the builders and the army of the team: the front line (tactic_line.lua), the push (tactic_push.lua),
--the leaks (tactic_leak.lua). What is built and what the labs make is not here: the economy is of ManagementTM (order 89), the armed towers of StaticTM (order 91), the labs and their lots of
--LabsTM (order 94), called in this turn (ChoiceTurn)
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
	self:initStack()
	self:initCover()
	self:initCommander()
	self:initVictory()
	self:initForecast()
	self:initIncoming()
	self:initReinforce()
	self:initLeaks()
end

-- the turn

function TacticTM:Update()
	self:lineTurn()
	self.ai.labstm:ChoiceTurn()
	self:DrawDebug()
end

-- the events: the units finished

--a unit of ours finished, built or given (AIBase:UnitGiven tells a unit given as created, and built if it is
--finished): it is there; what it cost is spent only if the team built it, as its card says: not given,
--nor there whole (resurrected)
function TacticTM:UnitBuilt(unit, unitDefId, teamId)
	if teamId ~= self.teamId then
		return
	end
	local unitID = unit:ID()
	local UNIT = DebugGM.BLACKBOX and self.ai.armygm.DEFS[unitDefId] ---@type table?
	if UNIT and UNIT.isImmobile and StaticTM.IsTower(UNIT) then
		self:bbTower(unitID, UNIT)
	end
	local CARD = self.ai.alliesam:Unit(unitID) ---@type table?
	if not (CARD and (CARD.given or CARD.whole)) then
		self.ai.labstm:CountSpent(unitDefId) --before BuildersTM hears the event (CountSpent)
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
	local baseX, baseZ = self.ai.alliesam:Base(self.teamId)
	if baseX then
		local POS = self.DRAW_POS
		POS.x, POS.z = baseX, baseZ
		self.map:DrawPoint(POS, COLOURS.white, self:stateText(), CHANNEL)
	end
end

--"opening missing tower+crew | build mex 0.80 | advantage 1.20"
function TacticTM:stateText()
	local managementtm, labstm = self.ai.managementtm, self.ai.labstm
	managementtm:Intents() --worked out in this frame, for firstBuild
	labstm:Intents()
	local first, other = managementtm:firstBuild(), labstm:firstBuild()
	if not first or other and other.score > first.score then
		first = other
	end
	return string.format(
		"opening %s | build %s %.2f | advantage %.2f",
		managementtm:StateText(),
		first and first.name or "-",
		first and first.score or 0,
		labstm:Input("advantage")
	)
end

shard_include("tactic_push")
shard_include("tactic_target")
shard_include("tactic_stack")
shard_include("tactic_cover")
shard_include("tactic_commander")
shard_include("tactic_victory")
shard_include("tactic_forecast")
shard_include("tactic_incoming")
shard_include("tactic_reinforce")
shard_include("tactic_leak")
shard_include("tactic_line")
