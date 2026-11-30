shard_include("unithandler")

UnitHST = class(UnitHandler)

function UnitHST:Name()
	return "UnitHandler"
end

function UnitHST:internalName()
	return "unithst"
end

function UnitHST:UpdateUnit(unit) --is before shardlua/unit
	if self:cachePosition(unit) then --without a position the behaviours do not run
		UnitHandler.UpdateUnit(self, unit)
	end
end

function UnitHST:UnitCreated(engineUnit, unitDefId, teamId, builderId)
	local unit = self:AIRepresentation(engineUnit)
	if unit then
		self:cachePosition(unit) --before the behaviours hear of the unit
	end
	UnitHandler.UnitCreated(self, engineUnit, unitDefId, teamId, builderId)
end

function UnitHST:cachePosition(unit) --keep x, y, z on the engine unit, the behaviours read them
	local engineUnit = unit:Internal()
	local x, y, z = engineUnit:GetRawPos()
	engineUnit.x = x
	engineUnit.y = y
	engineUnit.z = z
	return x
end
