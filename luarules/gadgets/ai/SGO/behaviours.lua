shard_include("builders_b")
shard_include("faction_lists")

-- the behaviours of a unit, by unit name: BuildersB on the commanders and on the T1 bot builders of every side
local BEHAVIOURS = {} ---@type table<string, table[]>
for _, FACTION in pairs(FactionLists) do
	BEHAVIOURS[FACTION.commander] = { BuildersB }
	BEHAVIOURS[FACTION.builder] = { BuildersB }
end
return BEHAVIOURS
