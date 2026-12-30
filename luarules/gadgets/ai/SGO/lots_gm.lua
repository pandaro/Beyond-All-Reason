--the purpose of every unit that a lab makes, from its data (ArmyGM), and for every lab the units of each purpose that it
--can build, the cheapest first, and the mobility that tells if they get out of it (ExitMtype), and how wide their way out is (ExitWidth); the kind of a unit (KindOfUnit) and of a scout (ScoutKind), and if a unit is of level 2
--(IsAdvanced) or a lab of level 3 (IsT3). They depend only on the unit data; which unit to make, and when, is
--for LabsTM
LotsGM = class(Module)

LotsGM.PURPOSES = { "builder", "rez", "scout", "army", "engineer", "radar" } ---@type string[]

--TEMPORARY, the thresholds of a scout: a first tuning on the T1 units. Fast, far sighted and with little dps (the dps per
--metal does not tell: armflea has the most of armlab)
local SCOUT_SPEED = 120 --@tune 60 240 elmos a second at least: armflea 132, armfav 168, corfav 153, legscout 160; armpw 87
local SCOUT_SIGHT = 550 --@tune 275 1100 elmos at least: armflea 600, armfav 635, armpeep 865; corak 520
local SCOUT_DPS = 50 --@tune 25 100 at most, on the layer it hits the most: armflea 40, armfav 35; armpw 90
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
--a scout that flies with this radar or more is a radar plane (T81: armawac, corawac, legwhisper; the seaplanes armsehak
--and corhunt): ScoutKind
local RADAR_PLANE = 2000 --@tune 1500 2400 elmos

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
	self.PURPOSE_OF = {} ---@type table<integer, string?> unit def ID -> its purpose; nil if it has none
	self.CANDIDATES = {} ---@type table<integer, table<string, integer[]>> lab def ID -> purpose -> unit def IDs by cost
	self.EXIT_MTYPES = {} ---@type table<integer, string|false> lab def ID -> what ExitMtype gives, false for nil
	self.EXIT_WIDTHS = {} ---@type table<integer, number?> lab def ID -> what ExitWidth gives
	self:classify()
	self:candidates()
end

--builder, rez, scout, army, engineer, radar or nil: builders, rez and radars from the category, scouts from speed, sight
--and dps, the army is what else moves and shoots by itself (antiair too). A layer of mines (UNITS: ArmyGM.UNITS, to read what it builds) is
--a rez too (order 30, the user): for now it lays no mine, it repairs and reclaims behind a squad of vehicles
function LotsGM.PurposeOfUnit(UNIT, UNITS)
	if UNIT.isImmobile then
		return nil
	elseif LotsGM.IsEngineer(UNIT, UNITS) then
		return "engineer"
	elseif UNIT.category == "con" then
		return "builder"
	elseif UNIT.category == "rez" or LotsGM.LaysMines(UNIT, UNITS) then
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
	elseif UNIT.category == "radar" then --the mobile radars of level 2: armmark, armseer, corvoyr, corvrad, legaradk, legavrad
		return "radar"
	end
	return nil
end

function LotsGM:classify()
	local armygm = self.ai.armygm
	for defId, UNIT in ipairs(armygm.DEFS) do
		self.PURPOSE_OF[defId] = LotsGM.PurposeOfUnit(UNIT, armygm.UNITS)
	end
end

--order 60: an engineer of level 2 (armfark, corfast, legaceb): a mobile builder (con or engineer of ArmyGM) of level 2
--or more that builds something, but no extractor of level 2 or more (UNITS: ArmyGM.UNITS). Order 62 (pandaro): and
--without weapons (Armed: leginfestor is not one)
function LotsGM.IsEngineer(UNIT, UNITS)
	if UNIT.category ~= "con" and UNIT.category ~= "engineer" or (UNIT.techLevel or 1) < 2 or not UNITS then
		return false
	elseif #(UNIT.BUILDS or {}) == 0 or LotsGM.Armed(UNIT) then
		return false
	end
	for _, name in ipairs(UNIT.BUILDS) do
		local BUILT = UNITS[name] ---@type table?
		if BUILT and BUILT.category == "mex" and (BUILT.techLevel or 1) >= 2 then
			return false
		end
	end
	return true
end

function LotsGM.Armed(UNIT) --a weapon that shoots by itself or by order (ArmyGM: DPS, strikeRange)
	local DPS = UNIT.DPS
	return DPS ~= nil and (DPS.G > 0 or DPS.A > 0 or DPS.S > 0 or DPS.W > 0) or (UNIT.strikeRange or 0) > 0
end

--a mobile builder of no lab (engineer of ArmyGM), without weapons (Armed: their own only sweeps mines), that builds a mine:
--armmlv, cormlv, legmlv; not the commando, cormando
function LotsGM.LaysMines(UNIT, UNITS)
	if UNIT.category ~= "engineer" or LotsGM.Armed(UNIT) or not UNITS then
		return false
	end
	for _, name in ipairs(UNIT.BUILDS) do
		local BUILT = UNITS[name] ---@type table?
		if BUILT and BUILT.category == "mine" then
			return true
		end
	end
	return false
end

--the kind of a scout (T81): ground, air (a plane) or radar (a plane with RADAR_PLANE of radar or more)
function LotsGM.ScoutKind(UNIT)
	if UNIT.mtype ~= "air" then
		return "ground"
	end
	return (UNIT.radarDistance or 0) >= RADAR_PLANE and "radar" or "air"
end

local KIND_NAMES = {} ---@type table<string, table<integer, string>> mtype -> level -> kind, made once
--the kind of a unit: its mobility and its level (the whole part of its tech level, 1 for the ones under 2); and the
--level. nil, 1 without a UNIT
function LotsGM.KindOfUnit(UNIT)
	if not UNIT then
		return nil, 1
	end
	local level = math.max(1, math.floor(UNIT.techLevel or 1))
	local mtype = UNIT.mtype or "-"
	local NAMES = KIND_NAMES[mtype] or {}
	KIND_NAMES[mtype] = NAMES
	NAMES[level] = NAMES[level] or mtype .. level
	return NAMES[level], level
end

function LotsGM.IsAdvanced(UNIT) --a unit of level 2 or more
	return (UNIT.techLevel or 1) >= 2
end

function LotsGM.IsT3(UNIT) --a lab of level 3 or more
	return UNIT.isFactory and (UNIT.techLevel or 1) >= 3
end

--for every lab (a factory of ArmyGM): what it builds of each purpose, by metal cost; of the builders, the ones that
--build an extractor of the level of the lab first (coralab: corack before corfast, that builds only the level 1)
function LotsGM:candidates()
	local armygm = self.ai.armygm
	local level = 1
	local function rank(defId) --0 for a builder of the extractors of the level, else 1
		return self:buildsMex(armygm.DEFS[defId], level) and 0 or 1
	end
	local function cheaper(a, b)
		local costA, costB = armygm.DEFS[a].metalCost, armygm.DEFS[b].metalCost
		return costA < costB or costA == costB and a < b
	end
	local function better(a, b)
		local rankA, rankB = rank(a), rank(b)
		return rankA < rankB or rankA == rankB and cheaper(a, b)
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
			level = UNIT.techLevel or 1
			for purpose, LIST in pairs(LISTS) do
				table.sort(LIST, purpose == "builder" and better or cheaper)
			end
			self.CANDIDATES[defId] = LISTS
		end
	end
end

function LotsGM:buildsMex(UNIT, level) --the builder builds an extractor of the level, or more
	for _, name in ipairs(UNIT.BUILDS) do
		local BUILT = self.ai.armygm.UNITS[name] ---@type table?
		if BUILT and BUILT.category == "mex" and (BUILT.techLevel or 1) >= level then
			return true
		end
	end
	return false
end

function LotsGM:PurposeOf(defId) --the purpose of the unit, nil if it has none
	return self.PURPOSE_OF[defId]
end

--the unit def IDs of the purpose that the lab builds, the cheapest first (the builders: see candidates); nil if none
function LotsGM:Candidates(labDefId, purpose)
	local LISTS = self.CANDIDATES[labDefId]
	return LISTS and LISTS[purpose]
end

--the side of the widest unit that the lab makes, in elmos: how wide its way out is (PlacesGM:WayOut); 0 if it makes planes only
function LotsGM:ExitWidth(labDefId)
	local width = self.EXIT_WIDTHS[labDefId]
	if not width then
		width = 0
		for _, name in ipairs(self.ai.armygm.DEFS[labDefId].BUILDS) do
			local UNIT = self.ai.armygm.UNITS[name]
			if UNIT and UNIT.mtype and UNIT.mtype ~= "air" and not UNIT.isImmobile then
				width = math.max(width, UNIT.xsize * 8, UNIT.zsize * 8) --the sizes are in squares of 8
			end
		end
		self.EXIT_WIDTHS[labDefId] = width
	end
	return width
end

--the mobility that tells if the units of the lab get out of a place (order 145, pandaro: "if the builder gets out the lab
--is all right"): the one of its own builder, the first of Candidates (armcv for armvp, not armbeaver); of a lab without
--builders, of level 3, the one of the most of its units, the first of two with as many. Once a lab; nil if it makes nothing
function LotsGM:ExitMtype(labDefId)
	local known = self.EXIT_MTYPES[labDefId]
	if known ~= nil then
		return known or nil
	end
	local DEFS, UNITS = self.ai.armygm.DEFS, self.ai.armygm.UNITS
	local BUILDERS = self:Candidates(labDefId, "builder")
	local found = BUILDERS and BUILDERS[1] and DEFS[BUILDERS[1]].mtype ---@type string?
	if not found then
		local COUNT, most = {}, 0 ---@type table<string, integer?>, integer
		for _, name in ipairs(DEFS[labDefId].BUILDS) do
			local mtype = UNITS[name] and UNITS[name].mtype ---@type string?
			if mtype then
				COUNT[mtype] = (COUNT[mtype] or 0) + 1
				most = math.max(most, COUNT[mtype])
			end
		end
		for _, name in ipairs(DEFS[labDefId].BUILDS) do
			local mtype = UNITS[name] and UNITS[name].mtype ---@type string?
			if not found and mtype and COUNT[mtype] == most then
				found = mtype
			end
		end
	end
	self.EXIT_MTYPES[labDefId] = found or false
	return found
end
