shard_include("unit_roles")

--the units of each team of SGO by purpose (LotsGM.PURPOSES), methods of AlliesAM: what each was ordered for, alive or in
--a lab, on its card, and the counts of each team. The purpose is decided when the unit is ordered (a unit of the army
--made for a lot of scouts is a scout), so it is a fact: LabsTM of its team tells it when the unit goes in a lab and when
--it dies, and the counts change then and nowhere else: a card that goes (remove) does not touch them. The units ordered
--and not in a lab yet are of LabsTM

---@type table<string, boolean> the purposes that count as fighting
local FIGHTING = { scout = true, army = true }
---@type table<string, boolean> the categories of ArmyGM of the economy (LivingMetal)
local ECONOMY = {
	mex = true,
	solar = true,
	wind = true,
	tidal = true,
	fusion = true,
	geo = true,
	estor = true,
	mstor = true,
	converter = true,
}
---@type table<string, boolean> the mobile units that shoot and are no army (LivingMetal): a drone lives by its carrier
local NO_ARMY = { commander = true, drone = true }

function AlliesAM:initPurposes()
	self.PURPOSES = {} ---@type table<integer, table> team -> its counts
	for _, teamId in ipairs(self.TEAMS) do
		self:ClearPurposes(teamId)
	end
end

--the counts of the team from 0, and no card with a purpose of it: LabsTM asks it when it starts (this module lives
--longer than the AI of a team)
function AlliesAM:ClearPurposes(teamId)
	for _, CARD in ipairs(self.ALL) do
		if CARD.purposeTeam == teamId then
			CARD.purpose, CARD.purposeTeam = nil, nil
		end
	end
	self.PURPOSES[teamId] = {
		COUNT = {}, ---@type table<string, number?> purpose -> its units
		METAL = {}, ---@type table<string, number?> purpose -> their metal
		SCOUT_KINDS = { ground = 0, air = 0, radar = 0 }, ---@type table<string, number> of LotsGM.ScoutKind
		FIGHTERS = {}, ---@type table<string, number?> kind (LotsGM.KindOfUnit) -> its units that fight
		BUILDERS = {}, ---@type table<string, number?> kind -> its builders
		REZ = {}, ---@type table<string, number?> mtype -> its rez (and layers of mines)
		ARMY_METAL = {}, ---@type table<integer, number?> unit def ID -> the metal of its units of the army
		armyMetal = 0, ---@type number of all of them
	}
end

--the unit of the team has the purpose (told by its LabsTM), on its card: made here if the unit is there before its
--event. Told again (an AI that starts late hears the events of the units that its LabsTM found), it counts once, for the
--last purpose and team
function AlliesAM:SetPurpose(teamId, unitID, defId, purpose)
	local CARD = self:entered(unitID, defId, teamId, false)
	if CARD then
		if CARD.purpose then
			self:countPurpose(CARD, -1)
		end
		CARD.purpose, CARD.purposeTeam = purpose, teamId
		self:countPurpose(CARD, 1)
	end
end

--the unit is dead for the team (told by its LabsTM, while the card can still be read): nothing if the purpose is not of
--this team
function AlliesAM:PurposeGone(teamId, unitID)
	local CARD = self:Unit(unitID)
	if CARD and CARD.purpose and CARD.purposeTeam == teamId then
		self:countPurpose(CARD, -1)
		CARD.purpose, CARD.purposeTeam = nil, nil
	end
end

function AlliesAM:countPurpose(CARD, change) --one more (1) or one less (-1) in the counts of the team that told it
	local COUNTS, UNIT, purpose = self.PURPOSES[CARD.purposeTeam], CARD.UNIT, CARD.purpose
	local COUNT, METAL, metal = COUNTS.COUNT, COUNTS.METAL, change * UNIT.metalCost
	COUNT[purpose] = (COUNT[purpose] or 0) + change
	METAL[purpose] = (METAL[purpose] or 0) + metal
	if purpose == "scout" then
		local scoutKind = LotsGM.ScoutKind(UNIT)
		COUNTS.SCOUT_KINDS[scoutKind] = COUNTS.SCOUT_KINDS[scoutKind] + change
	end
	local KINDS = purpose == "builder" and COUNTS.BUILDERS or FIGHTING[purpose] and COUNTS.FIGHTERS
	if KINDS then
		local kind = LotsGM.KindOfUnit(UNIT)
		KINDS[kind] = (KINDS[kind] or 0) + change
	end
	if purpose == "rez" then
		COUNTS.REZ[UNIT.mtype] = (COUNTS.REZ[UNIT.mtype] or 0) + change
	elseif purpose == "army" then
		COUNTS.ARMY_METAL[CARD.defId] = (COUNTS.ARMY_METAL[CARD.defId] or 0) + metal
		COUNTS.armyMetal = COUNTS.armyMetal + metal
	end
end

--the purpose of a unit of the team, alive or in a lab: of its batch (a unit of the army made for a lot of scouts is a
--scout), else of LotsGM; nil if none
function AlliesAM:PurposeOfUnit(teamId, unitID)
	local CARD = self:Unit(unitID)
	return CARD and CARD.purposeTeam == teamId and CARD.purpose or nil
end

function AlliesAM:Alive(teamId, purpose) --the units of the purpose, alive or in a lab, and their metal
	local COUNTS = self.PURPOSES[teamId]
	return COUNTS.COUNT[purpose] or 0, COUNTS.METAL[purpose] or 0
end

function AlliesAM:Scouts(teamId, kind) --the scouts of the kind (LotsGM.ScoutKind), alive or in a lab
	return self.PURPOSES[teamId].SCOUT_KINDS[kind]
end

function AlliesAM:Fighters(teamId, kind) --the units that fight of the kind (LotsGM.KindOfUnit), alive or in a lab
	return self.PURPOSES[teamId].FIGHTERS[kind] or 0
end

function AlliesAM:Builders(teamId, kind) --the builders of the kind, alive or in a lab
	return self.PURPOSES[teamId].BUILDERS[kind] or 0
end

function AlliesAM:Rez(teamId, mtype) --the rez of the mtype (ArmyGM), alive or in a lab
	return self.PURPOSES[teamId].REZ[mtype] or 0
end

--the metal of the army of the team, alive or in a lab: of the units of defId, and of all of them
function AlliesAM:ArmyMetal(teamId, defId)
	local COUNTS = self.PURPOSES[teamId]
	return COUNTS.ARMY_METAL[defId] or 0, COUNTS.armyMetal
end

--the metal of the units of the army of the team of that level (LotsGM.KindOfUnit), alive: not the ones in a lab
function AlliesAM:ArmyOfLevel(teamId, level)
	local metal = 0
	for _, CARD in ipairs(self.ALL) do
		if CARD.purposeTeam == teamId and CARD.purpose == "army" and CARD.finished then
			local _, unitLevel = LotsGM.KindOfUnit(CARD.UNIT)
			metal = metal + (unitLevel == level and CARD.UNIT.metalCost or 0)
		end
	end
	return metal
end

--the metal alive of the team, finished and not dead, whoever made it (order 152, pandaro): of its army, the mobile units
--that shoot but the commander, and of its economy, the extractors, the energy, the storages and the converters
function AlliesAM:LivingMetal(teamId)
	local army, economy = 0, 0
	for _, CARD in ipairs(self.ALL) do
		if CARD.team == teamId and CARD.finished then
			local UNIT = CARD.UNIT
			if ECONOMY[UNIT.category] then
				economy = economy + UNIT.metalCost
			elseif not UNIT.isImmobile and UNIT.maxRange > 0 and not NO_ARMY[UNIT.category] then
				army = army + UNIT.metalCost
			end
		end
	end
	return army, economy
end

--unit def ID -> the metal of the units of the army of the team, alive or in a lab (0 when they are all dead). Read only,
--and in no order: for sums and counts
function AlliesAM:ArmyByUnit(teamId)
	return self.PURPOSES[teamId].ARMY_METAL
end

--the metal of the mobile antiair of the army of the team (category antiair of ArmyGM, or role aa of UnitRoles), alive or in a lab, and of all
--the army
function AlliesAM:AntiairMetal(teamId)
	local COUNTS, DEFS, metal = self.PURPOSES[teamId], self.ai.armygm.DEFS, 0 ---@type table, table, number
	for defId, part in pairs(COUNTS.ARMY_METAL) do
		if DEFS[defId].category == "antiair" or UnitRoles.Sign(DEFS[defId], "aa") then
			metal = metal + part
		end
	end
	return metal, COUNTS.armyMetal
end

--the metal of the mobile artillery of the army of the team (UNIT.artillery of ArmyGM), alive or in a lab, and of all the
--army
function AlliesAM:ArtilleryMetal(teamId)
	local COUNTS, DEFS, metal = self.PURPOSES[teamId], self.ai.armygm.DEFS, 0 ---@type table, table, number
	for defId, part in pairs(COUNTS.ARMY_METAL) do
		if DEFS[defId].artillery then
			metal = metal + part
		end
	end
	return metal, COUNTS.armyMetal
end

--the metal of the planes of the army of the team, alive or in a lab, and of its bombers (with damage on the ground)
function AlliesAM:AirMetal(teamId)
	local DEFS, air, bombers = self.ai.armygm.DEFS, 0, 0 ---@type table, number, number
	for defId, part in pairs(self.PURPOSES[teamId].ARMY_METAL) do
		local UNIT = DEFS[defId] ---@type table
		if UNIT.mtype == "air" then
			air = air + part
			if UNIT.category == "bomber" and UNIT.DPS.G > 0 then
				bombers = bombers + part
			end
		end
	end
	return air, bombers
end
