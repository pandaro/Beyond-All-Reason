--the purpose of every unit that a lab makes, from its data (ArmyGM), and for every lab the units of each purpose that it
--can build, the cheapest first. They depend only on the unit data, so they are made once for the game; which unit to
--make is for CompositionTM, when to make it for TacticTM
LotsGM = class(Module)

LotsGM.PURPOSES = { "builder", "rez", "scout", "army" } ---@type string[]

--TEMPORARY, the thresholds of a scout: a first tuning on the T1 units. Fast, far sighted and with little dps (the dps per
--metal does not tell: armflea has the most of armlab)
local SCOUT_SPEED = 120 --elmos a second at least: armflea 132, armfav 168, corfav 153, legscout 160; armpw 87
local SCOUT_SIGHT = 550 --elmos at least: armflea 600, armfav 635, armpeep 865; corak 520
local SCOUT_DPS = 50 --at most, on the layer it hits the most: armflea 40, armfav 35; armpw 90
--the categories of ArmyGM of the mobile units that never make an army, even if armed
---@type table<string, boolean>
local NOT_ARMY = {
	object = true,
	commander = true,
	decoy = true,
	drone = true,
	con = true,
	rez = true,
	engineer = true,
	spy = true,
	transport = true,
	crawler = true,
	carrier = true,
}

function LotsGM:Name()
	return "LotsGM"
end

function LotsGM:internalName()
	return "lotsgm"
end

function LotsGM:Scope()
	return "global"
end

function LotsGM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("LotsGM START")
	self.PURPOSE_OF = {} ---@type table<integer, string?> unit def ID -> its purpose; nil if it has none
	self.CANDIDATES = {} ---@type table<integer, table<string, integer[]>> lab def ID -> purpose -> unit def IDs by cost
	self:classify()
	self:candidates()
	self:EchoDebug("LotsGM STOP")
end

--builder, rez, scout, army or nil: builders and rez from the category, scouts from speed, sight and dps, the army is
--what else moves and shoots by itself (antiair too)
function LotsGM.PurposeOfUnit(UNIT)
	if UNIT.isImmobile then
		return nil
	elseif UNIT.category == "con" then
		return "builder"
	elseif UNIT.category == "rez" then
		return "rez"
	elseif NOT_ARMY[UNIT.category] then
		return nil
	end
	local DPS = UNIT.DPS
	local dps = math.max(DPS.G, DPS.A, DPS.S)
	if UNIT.speed >= SCOUT_SPEED and UNIT.sightDistance >= SCOUT_SIGHT and dps <= SCOUT_DPS then
		return "scout"
	elseif dps > 0 then
		return "army"
	end
	return nil
end

function LotsGM:classify()
	for defId, UNIT in ipairs(self.ai.armygm.DEFS) do
		self.PURPOSE_OF[defId] = LotsGM.PurposeOfUnit(UNIT)
	end
end

function LotsGM:candidates() --for every lab (a factory of ArmyGM): what it builds of each purpose, by metal cost
	local armygm = self.ai.armygm
	local function cheaper(a, b)
		local costA, costB = armygm.DEFS[a].metalCost, armygm.DEFS[b].metalCost
		return costA < costB or costA == costB and a < b
	end
	for defId, UNIT in ipairs(armygm.DEFS) do
		if UNIT.isFactory then
			local LISTS = {} ---@type table<string, integer[]>
			for _, name in ipairs(UNIT.BUILDS) do
				local built = armygm.UNITS[name] ---@type table?
				local purpose = built and self.PURPOSE_OF[built.defId]
				if built and purpose then
					LISTS[purpose] = LISTS[purpose] or {}
					table.insert(LISTS[purpose], built.defId)
				end
			end
			for _, LIST in pairs(LISTS) do
				table.sort(LIST, cheaper)
			end
			self.CANDIDATES[defId] = LISTS
		end
	end
end

function LotsGM:PurposeOf(defId) --the purpose of the unit, nil if it has none
	return self.PURPOSE_OF[defId]
end

--the unit def IDs of the purpose that the lab builds, the cheapest first; nil if none
function LotsGM:Candidates(labDefId, purpose)
	local LISTS = self.CANDIDATES[labDefId]
	return LISTS and LISTS[purpose]
end

--the raider of a side: of the army of its labs of level 1, the cheapest that hits the ground; nil if none. Made once
function LotsGM:Raider(side)
	self.RAIDERS = self.RAIDERS or {} ---@type table<string, table|false>
	local RAIDER = self.RAIDERS[side]
	if RAIDER == nil then
		RAIDER = false
		local DEFS = self.ai.armygm.DEFS
		for labDefId, LISTS in pairs(self.CANDIDATES) do
			local LAB = DEFS[labDefId]
			if LAB.side == side and LAB.techLevel < 2 then
				for _, defId in ipairs(LISTS.army or {}) do
					local UNIT = DEFS[defId]
					if UNIT.DPS.G > 0 and (not RAIDER or UNIT.metalCost < RAIDER.metalCost) then
						RAIDER = UNIT
					end
				end
			end
		end
		self.RAIDERS[side] = RAIDER
	end
	return RAIDER or nil
end
