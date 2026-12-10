local Shard = {}

Shard.resourceIds = { "metal", "energy" }
Shard.unitsByID = {}
Shard.unittypesByID = {}
Shard.featuresByID = {}
-- A unit that died stays a while, marked destroyed, as the loader keeps it; once the engine gives its ID to a new
-- unit, the new one takes its place. The ID of a dying unit stays valid, and events still name it (as an attacker):
-- it keeps the marked one. An ID that is neither cached nor valid has no unit.
function Shard:shardify_unit(unitID)
	if not unitID then
		return
	end
	local unit = self.unitsByID[unitID] ---@type table?
	if unit ~= nil and not unit.destroyed then
		return unit
	end
	if not Spring.ValidUnitID(unitID) or (unit ~= nil and Spring.GetUnitIsDead(unitID)) then
		return unit
	end
	---@diagnostic disable-next-line: call-non-callable
	unit = ShardUnit(unitID)
	self.unitsByID[unitID] = unit
	return unit
end

function Shard:unshardify_unit(unitID)
	if not unitID then
		return
	end
	self.unitsByID[unitID] = nil
end

--- Forgets every cached unit and feature: the next call asks the engine again
function Shard:ForgetUnitsAndFeatures()
	self.unitsByID = {}
	self.featuresByID = {}
end

function Shard:shardify_unittype(unitDefID)
	if not unitDefID then
		Spring.Echo(
			'shard: error: shardify_unittype received "'
				.. tostring(unitDefID)
				.. '" of type "'
				.. type(unitDefID)
				.. '"'
		)
		return nil
	end
	if not self.unittypesByID[unitDefID] then
		---@diagnostic disable-next-line: call-non-callable
		local unittype = ShardUnitType(unitDefID)
		self.unittypesByID[unitDefID] = unittype
	end
	return self.unittypesByID[unitDefID]
end

--- The damage of the current UnitDamaged event: the same object for every event, valid only during the event
function Shard:shardify_damage(damage, weaponDefID, paralyzer, projectileID, engineAttacker)
	local sharddamage = self.damage
	if sharddamage == nil then
		---@diagnostic disable-next-line: call-non-callable
		sharddamage = ShardSpringDamage()
		self.damage = sharddamage
	end
	sharddamage:Init(damage, weaponDefID, paralyzer, projectileID, engineAttacker)
	return sharddamage
end

function Shard:shardify_feature(featureID)
	if not featureID then
		return
	end
	if not self.featuresByID[featureID] then
		---@diagnostic disable-next-line: call-non-callable
		local shardfeature = ShardSpringFeature()
		shardfeature:Init(featureID)
		self.featuresByID[featureID] = shardfeature
	end
	return self.featuresByID[featureID]
end

function Shard:unshardify_feature(featureID)
	if not featureID then
		return
	end
	self.featuresByID[featureID] = nil
end

return Shard
