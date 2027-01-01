AIBase = class(function(a)
	--
end)

function AIBase:Name()
	return "error no name defined"
end

-- overriding this is mandatory
function AIBase:internalName()
	return "error"
end

function AIBase:Init() end

function AIBase:Update() end

function AIBase:GameEnd() end

function AIBase:GameMessage(text) end

function AIBase:UnitCreated(unit, unitDefId, teamId, builderId) end

-- sorts the unit by the object's team and ally team: a global object has neither, and hears none of the four
function AIBase:UnitBuilt(engineunit, unitDefId, teamId)
	local teamID = self.game:GetTeamID()
	if teamID ~= nil and engineunit:IsMine(teamID) then
		self:MyUnitBuilt(engineunit)
		return
	end
	local allyTeamID = self.game:GetAllyTeamID()
	if allyTeamID == nil then
		return
	end
	if engineunit:IsFriendly(allyTeamID) then
		self:FriendlyUnitBuilt(engineunit)
	elseif engineunit:IsEnemy(allyTeamID) then
		self:EnemyUnitBuilt(engineunit)
	elseif engineunit:isNeutral() then
		self:NeutralUnitBuilt(engineunit)
	end
end

function AIBase:MyUnitBuilt(engineunit) end

function AIBase:FriendlyUnitBuilt(engineunit) end

function AIBase:EnemyUnitBuilt(engineunit) end

function AIBase:NeutralUnitBuilt(engineunit) end

-- a unit that changed team is new to every AI: created, and built when it is finished
function AIBase:UnitGiven(engineunit, unitDefId, teamId, oldTeamId)
	self:UnitCreated(engineunit, unitDefId, teamId)
	if not engineunit:IsBeingBuilt() then
		self:UnitBuilt(engineunit, unitDefId, teamId)
	end
end

function AIBase:UnitDead(engineunit) end

function AIBase:UnitIdle(engineunit) end

function AIBase:UnitDamaged(engineunit, engineattacker, enginedamage) end

function AIBase:UnitEnteredLos(unitID, unitTeam, allyTeam, unitDefID) end

function AIBase:UnitLeftLos(unitID, unitTeam, allyTeam, unitDefID) end

function AIBase:UnitEnteredRadar(unitID, unitTeam, allyTeam, unitDefID) end

function AIBase:UnitLeftRadar(unitID, unitTeam, allyTeam, unitDefID) end

function AIBase:FeatureCreated(featureID, allyTeam, sourceID) end

function AIBase:FeatureDestroyed(featureID, allyTeam) end

function AIBase:SetAI(ai)
	self.ai = ai
	self.game = ai.game
	self.map = ai.map
end

-- Who a console line speaks for: the team ID, or "ally <allyId>" and "global" for the shared scopes, which have no team.
function AIBase:ConsoleOwner()
	local owner = self.ai or self
	local scope = owner.Scope and owner:Scope()
	if scope == "ally" then
		return "ally " .. tostring(owner.allyId)
	elseif scope == "global" then
		return "global"
	end
	return self.game:GetTeamID()
end

function AIBase:Warn(...)
	self.game:SendToConsole(self:ConsoleOwner(), self:Name(), "Warning: ", ...)
end

function AIBase:Info(...)
	self.game:SendToConsole(self:ConsoleOwner(), self:Name(), "Info: ", ...)
end

function AIBase:EchoDebug(...)
	if self.DebugEnabled then
		self.game:SendToConsole(self:ConsoleOwner(), self:Name(), "Debug: ", ...)
	end
end
