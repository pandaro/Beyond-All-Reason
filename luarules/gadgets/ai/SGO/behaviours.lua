shard_include("builders_b")
shard_include("commander_b")
shard_include("labs_b")
shard_include("nanos_b")
shard_include("military_b")
shard_include("air_b")
shard_include("scout_b")
shard_include("raider_b")
shard_include("faction_lists")
shard_include("toolbox")
shard_include("air_switch")

-- the behaviours of a unit, by unit name: CommanderB (a BuildersB) on the commanders of every side, BuildersB on the
-- builders of the labs that they build but the ones of planes (LabsTM chooses the kind), LabsB on those labs, NanosB
-- on their nano turrets. The
-- same on the advanced labs that those builders build but the ones of planes, and on their builders. LabsB on the labs
-- of planes of level 1 too, for the role of the air. Order 68 (pandaro): LabsB on the labs of level 3 that the advanced
-- builders build but the ones of planes (addT3Labs; their army LabsTM:fromRoles)
local BEHAVIOURS = {} ---@type table<string, table[]>

--the labs of level 3 that BUILDER builds but the ones of planes: LabsB (order 68)
local function addT3Labs(BUILDER)
	for _, name in ipairs(BUILDER and BUILDER.BUILDS or {}) do
		local LAB = ai.armygm.UNITS[name]
		if LAB and LAB.isFactory and (LAB.techLevel or 1) >= 3 and not Toolbox.MakesAir(LAB, ai.armygm.UNITS) then
			BEHAVIOURS[name] = { LabsB }
		end
	end
end

local function addLabs(BUILDER, advanced) --the labs that BUILDER builds, of level 2 or more if advanced, and their builders
	for _, name in ipairs(BUILDER and BUILDER.BUILDS or {}) do
		local LAB = ai.armygm.UNITS[name]
		local level = LAB and (LAB.techLevel or 1) >= 2
		if LAB and LAB.isFactory and level == advanced and not Toolbox.MakesAir(LAB, ai.armygm.UNITS) then
			BEHAVIOURS[name] = { LabsB }
			for _, defId in ipairs(ai.lotsgm:Candidates(LAB.defId, "builder") or {}) do
				BEHAVIOURS[ai.armygm.DEFS[defId].name] = { BuildersB }
				if not advanced then
					addLabs(ai.armygm.DEFS[defId], true)
				else
					addT3Labs(ai.armygm.DEFS[defId])
				end
			end
			for _, defId in ipairs(ai.lotsgm:Candidates(LAB.defId, "engineer") or {}) do --order 60
				BEHAVIOURS[ai.armygm.DEFS[defId].name] = { BuildersB }
			end
		end
	end
end

--the labs of planes of level 1 that BUILDER builds: LabsB; and BuildersB on their builders with AirSwitch.ON (order 147,
--pandaro). Off they have none: the lab makes only army and scouts
local function addAirLabs(BUILDER)
	for _, name in ipairs(BUILDER and BUILDER.BUILDS or {}) do
		local LAB = ai.armygm.UNITS[name]
		if LAB and LAB.isFactory and (LAB.techLevel or 1) < 2 and Toolbox.MakesAir(LAB, ai.armygm.UNITS) then
			BEHAVIOURS[name] = { LabsB }
			for _, defId in ipairs(AirSwitch.ON and ai.lotsgm:Candidates(LAB.defId, "builder") or {}) do
				BEHAVIOURS[ai.armygm.DEFS[defId].name] = { BuildersB }
			end
		end
	end
end

for _, FACTION in pairs(FactionLists) do
	BEHAVIOURS[FACTION.commander] = { CommanderB }
	BEHAVIOURS[FACTION.builder] = { BuildersB }
	BEHAVIOURS[FACTION.lab] = { LabsB }
	BEHAVIOURS[FACTION.nano] = { NanosB }
	BEHAVIOURS[WaterTwins[FACTION.nano]] = { NanosB }
	addLabs(ai.armygm.UNITS[FACTION.commander], false)
	addAirLabs(ai.armygm.UNITS[FACTION.commander])
	addAirLabs(ai.armygm.UNITS[FACTION.builder])
end

--MilitaryB on the mobile units that fight: the scouts and the army of LotsGM; and on the rez, a support of a squad
--(order 30: MilitaryTM, military_rez.lua); and on the mobile radar, behind the army (military_supports.lua)
--A unit made is a MilitaryB, and takes its role when it is finished (MilitaryB.ROLES, in this order)
MilitaryB.ROLES = { AirB, ScoutB, RaiderB }
local FIGHTING = { scout = true, army = true, rez = true, radar = true } ---@type table<string, boolean>
for defId, purpose in pairs(ai.lotsgm.PURPOSE_OF) do
	local name = ai.armygm.DEFS[defId].name
	if FIGHTING[purpose] == true then
		BEHAVIOURS[name] = BEHAVIOURS[name] or {}
		table.insert(BEHAVIOURS[name], MilitaryB)
	end
end
return BEHAVIOURS
