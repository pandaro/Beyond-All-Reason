shard_include("faction_lists")

--what a thing is worth as a target, in metal (order 67, pandaro), methods of EnemyAM.
--A building (BuildingValue): its metal + its build power + its production * the time to build it again (its build time
--over the build power of the enemy builder of its level: the T1 builder of its side, FactionLists, or for level 2 and
--more the con of the first advanced lab that one makes: BuildPower); the production, metal a second: its energy
--(Players.EnergyOf) over ENERGY_METAL + the metal it extracts at its spot. A radar its radar range * RADAR_PART more, a
--jammer its jamming range * JAMMER_PART (pandaro).
--A builder (builderValue): (metal + build power) * BUILDER_PART of its level, a commander * COMMANDER_PART.
local ENERGY_METAL = 65 --energy for a metal (pandaro: energy / 65)
local RADAR_PART = 0.01 --of the radar range, in metal (pandaro)
local JAMMER_PART = 0.02 --of the jamming range, in metal (pandaro)
local BUILDER_PART = { 0.75, 0.5 } --of an enemy builder of level 1, of level 2 or more (pandaro)
local COMMANDER_PART = 1

function EnemyAM:initWorth()
	self.BUILD_POWER = {} ---@type table<string, number> side and level -> build power (BuildPower)
end

local function levelOf(UNIT) --1, 2, 3...
	return math.max(1, math.floor(UNIT.techLevel or 1))
end

--the value of a building, ours too (see the top): with an extraction at a spot of spotMetal (the metal of the spot of
--MapGM), and the build power of the builder that would make it again (0: no production counted)
function EnemyAM.BuildingValue(UNIT, spotMetal, buildPower)
	local production = Players.EnergyOf(UNIT) / ENERGY_METAL + (UNIT.extractsMetal or 0) * (spotMetal or 0)
	local rebuild = buildPower > 0 and (UNIT.buildTime or 0) / buildPower or 0
	local value = UNIT.metalCost + (UNIT.buildSpeed or 0) + production * rebuild
	return value + (UNIT.radarDistance or 0) * RADAR_PART + (UNIT.radarDistanceJam or 0) * JAMMER_PART
end

local function builderValue(UNIT) --the value of an enemy builder (see the top)
	local part = UNIT.category == "commander" and COMMANDER_PART or BUILDER_PART[math.min(levelOf(UNIT), 2)]
	return (UNIT.metalCost + (UNIT.buildSpeed or 0)) * part
end

--the build power of the enemy builder of the level of UNIT (see the top), kept by side and level; 0 if none
function EnemyAM:BuildPower(UNIT)
	local level = math.min(levelOf(UNIT), 2)
	local key = tostring(UNIT.side) .. level
	local power = self.BUILD_POWER[key]
	if power then
		return power
	end
	local UNITS, FACTION = self.ai.armygm.UNITS, FactionLists and FactionLists[UNIT.side] ---@type table, table?
	local BUILDER = FACTION and UNITS[FACTION.builder] ---@type table?
	if BUILDER and level >= 2 then
		local ADVANCED = nil ---@type table?
		for _, name in ipairs(BUILDER.BUILDS) do
			local LAB = UNITS[name]
			if not ADVANCED and LAB and LAB.isFactory and levelOf(LAB) >= 2 then
				for _, made in ipairs(LAB.BUILDS) do
					local CON = UNITS[made]
					if not ADVANCED and CON and CON.category == "con" and not CON.isImmobile then
						ADVANCED = CON
					end
				end
			end
		end
		BUILDER = ADVANCED
	end
	power = BUILDER and BUILDER.buildSpeed or 0
	self.BUILD_POWER[key] = power
	return power
end

--what an enemy thing of type UNIT is worth: a building, made again by the enemy builder of its level, with spotMetal the
--metal of its spot (0 out of one); else a builder
function EnemyAM:Worth(UNIT, spotMetal)
	if UNIT.isImmobile then
		return EnemyAM.BuildingValue(UNIT, spotMetal, self:BuildPower(UNIT))
	end
	return builderValue(UNIT)
end
