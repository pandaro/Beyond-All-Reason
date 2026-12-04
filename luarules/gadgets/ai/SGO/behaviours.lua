shard_include("builders_b")
shard_include("labs_b")
shard_include("nanos_b")
shard_include("attack_b")
shard_include("faction_lists")

-- the behaviours of a unit, by unit name: BuildersB on the commanders and on the T1 bot builders of every side, LabsB on
-- their T1 bot labs, NanosB on their nano turrets
local BEHAVIOURS = {} ---@type table<string, table[]>
for _, FACTION in pairs(FactionLists) do
	BEHAVIOURS[FACTION.commander] = { BuildersB }
	BEHAVIOURS[FACTION.builder] = { BuildersB }
	BEHAVIOURS[FACTION.lab] = { LabsB }
	BEHAVIOURS[FACTION.nano] = { NanosB }
end

--AttackB on the mobile units that fight: the types of LotsGM that are not builders
local FIGHTING = { scout = true, light = true, medium = true, heavy = true, antiair = true } ---@type table<string, boolean>
for defId, typeName in pairs(ai.lotsgm.TYPE_OF) do
	local name = ai.armygm.DEFS[defId].name
	if FIGHTING[typeName] == true then
		BEHAVIOURS[name] = BEHAVIOURS[name] or {}
		table.insert(BEHAVIOURS[name], AttackB)
	end
end
return BEHAVIOURS
