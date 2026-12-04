shard_include("builders_b")
shard_include("labs_b")
shard_include("faction_lists")

-- the behaviours of a unit, by unit name: BuildersB on the commanders and on the T1 bot builders of every side, LabsB on
-- their T1 bot labs
local BEHAVIOURS = {} ---@type table<string, table[]>
for _, FACTION in pairs(FactionLists) do
	BEHAVIOURS[FACTION.commander] = { BuildersB }
	BEHAVIOURS[FACTION.builder] = { BuildersB }
	BEHAVIOURS[FACTION.lab] = { LabsB }
end
return BEHAVIOURS
