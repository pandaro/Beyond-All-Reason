--the roles of the units, written by hand by pandaro and not worked out from their data. The labs choose by them
--(labs_composition.lua), ArmyGM takes the raiders from them, AlliesAM counts the antiair by them
UnitRoles = {}
UnitRoles.ON = true --false: the labs of the ground and of the water vote on the data of the units
--the signs, in the order in which a role looks for its unit: first, the choice of the role; returns, one with a special
--use, but without it the role has nobody; double, whose first role is another; standin, for want of a specialist
UnitRoles.SIGNS = { "first", "returns", "double", "standin" } ---@type string[]
--the other signs: dearer, before all of them with the metal stored over ManagementTM.ENERGY_FULL of the storage;
--occasional, now and then instead of the first; out, never made; itself, no role of the army
--the roles that share the metal of the army; submerged only with something of the enemy known under the water. Not the raider
--(order 142, pandaro): the group makes them by its quota (LabsTM:guardLot)
UnitRoles.MAIN = { "battle", "ranged", "tanky", "submerged" } ---@type string[]
--the ones that move in another way than their lab: made when no main role has a unit that gets there and is not too dear, or
--with the main ones when no first unit of those gets there
UnitRoles.MOVERS = { "all_terrain", "crosses_water", "amphibious", "hover" } ---@type string[]
--order 53 (pandaro): made with the energy stored over ManagementTM.ENERGY_FULL
UnitRoles.SNIPERS = { armsnipe = true } ---@type table<string, true?>

shard_include("unit_roles_data")

function UnitRoles.Sign(UNIT, role) --of the unit in the role; nil if it has not that role
	local ROLES = UnitRoles.UNITS[UNIT.name]
	return ROLES and ROLES[role]
end
