-- The units of the AI's own team: a Unit (unit.lua) for each, with the behaviours the AI's BehaviourFactory gives
-- it. An event about a unit reaches that unit's Unit only; Update() reaches the units with behaviours.
--
-- Optional: an AI with behaviours lists UnitHandler, or a class made from it, in modules.lua. Which units get
-- behaviours is the BehaviourFactory's choice alone.
UnitHandler = class(Module)

function UnitHandler:Name()
	return "UnitHandler"
end

function UnitHandler:internalName()
	return "unithandler"
end

function UnitHandler:Scope()
	return "team"
end

function UnitHandler:Init()
	self.units = {} -- [unitID] = Unit
	self.behaviourFactory = BehaviourFactory()
	self.behaviourFactory:SetAI(self.ai)
	self.behaviourFactory:Init()
end

--- The Unit of a unit of this team, made the first time; nil for another team's unit and for a dead one
--
-- The loader marks the engine unit destroyed once its UnitDead is delivered, so a later event cannot make the
-- Unit of a dead unit again.
function UnitHandler:AIRepresentation(engineUnit)
	if engineUnit == nil or engineUnit.destroyed then
		return nil
	end
	local unitID = engineUnit:ID()
	local unit = self.units[unitID]
	if unit == nil and self:IsOwnUnit(engineUnit, unitID) then
		unit = self:NewUnit(engineUnit)
	end
	return unit
end

-- the loader's table of the team's units, kept before every event, spares asking the engine
function UnitHandler:IsOwnUnit(engineUnit, unitID)
	local ownUnitIds = self.ai.ownUnitIds
	if ownUnitIds ~= nil then
		return ownUnitIds[unitID] == true
	end
	return engineUnit:Team() == self.game:GetTeamID()
end

function UnitHandler:NewUnit(engineUnit)
	---@diagnostic disable-next-line: call-non-callable
	local unit = Unit()
	unit:SetAI(self.ai)
	self.units[engineUnit:ID()] = unit
	unit:SetEngineRepresentation(engineUnit)
	unit:Init()
	self.behaviourFactory:AddBehaviours(unit)
	return unit
end

-- the Unit to tell of an event about engineUnit: nil without behaviours
function UnitHandler:ListeningUnit(engineUnit)
	local unit = self:AIRepresentation(engineUnit)
	if unit ~= nil and unit:HasBehaviours() then
		return unit
	end
	return nil
end

function UnitHandler:Update()
	for _, unit in pairs(self.units) do
		self:UpdateUnit(unit)
	end
end

function UnitHandler:UpdateUnit(unit)
	if unit:HasBehaviours() then
		unit:Update()
	end
end

function UnitHandler:GameEnd()
	for _, unit in pairs(self.units) do
		if unit:HasBehaviours() then
			unit:GameEnd()
		end
	end
end

function UnitHandler:UnitCreated(engineUnit, unitDefId, teamId, builderId)
	local unit = self:ListeningUnit(engineUnit)
	if unit ~= nil then
		unit:UnitCreated(unit, unitDefId, teamId, builderId)
	end
end

function UnitHandler:UnitBuilt(engineUnit)
	local unit = self:ListeningUnit(engineUnit)
	if unit ~= nil then
		unit:UnitBuilt(unit)
	end
end

-- the one place that drops a Unit; it makes none, so a unit never seen alive is not told of its own death
function UnitHandler:UnitDead(engineUnit)
	local unitID = engineUnit:ID()
	local unit = self.units[unitID] ---@type table?
	if unit == nil then
		return
	end
	if unit:HasBehaviours() then
		unit:UnitDead(unit)
	end
	self.units[unitID] = nil
end

function UnitHandler:UnitDamaged(engineUnit, engineAttacker, damage)
	local unit = self:ListeningUnit(engineUnit)
	if unit ~= nil then
		unit:UnitDamaged(unit, engineAttacker, damage)
	end
end

function UnitHandler:UnitIdle(engineUnit)
	local unit = self:ListeningUnit(engineUnit)
	if unit ~= nil then
		unit:UnitIdle(unit)
	end
end
