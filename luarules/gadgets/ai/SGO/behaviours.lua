shard_include("builders_b")
shard_include("labs_b")
shard_include("nanos_b")
shard_include("attack_b")
shard_include("faction_lists")
shard_include("toolbox")

-- the behaviours of a unit, by unit name: BuildersB on the commanders of every side and on the builders of the labs that
-- they build but the ones of planes (TacticTM chooses the kind), LabsB on those labs, NanosB on their nano turrets
local BEHAVIOURS = {} ---@type table<string, table[]>
for _, FACTION in pairs(FactionLists) do
	BEHAVIOURS[FACTION.commander] = { BuildersB }
	BEHAVIOURS[FACTION.builder] = { BuildersB }
	BEHAVIOURS[FACTION.lab] = { LabsB }
	BEHAVIOURS[FACTION.nano] = { NanosB }
	local COMMANDER = ai.armygm.UNITS[FACTION.commander]
	for _, name in ipairs(COMMANDER and COMMANDER.BUILDS or {}) do
		local LAB = ai.armygm.UNITS[name]
		if LAB and LAB.isFactory and not Toolbox.MakesAir(LAB, ai.armygm.UNITS) then
			BEHAVIOURS[name] = { LabsB }
			for _, defId in ipairs(ai.lotsgm:Candidates(LAB.defId, "builder") or {}) do
				BEHAVIOURS[ai.armygm.DEFS[defId].name] = { BuildersB }
			end
		end
	end
end

--AttackB on the mobile units that fight: the scouts and the army of LotsGM
local FIGHTING = { scout = true, army = true } ---@type table<string, boolean>
for defId, purpose in pairs(ai.lotsgm.PURPOSE_OF) do
	local name = ai.armygm.DEFS[defId].name
	if FIGHTING[purpose] == true then
		BEHAVIOURS[name] = BEHAVIOURS[name] or {}
		table.insert(BEHAVIOURS[name], AttackB)
	end
end
return BEHAVIOURS
