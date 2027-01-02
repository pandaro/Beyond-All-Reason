-- A team AI of SGO to run BuildingsTM, EconomyTM, PlacementTM, ManagementTM, NanosTM, ForecastTM, TacticTM, StaticTM, BuildersTM, CommanderTM, BuildersB, LabsTM and LabsB
-- (and LotsGM) on: 4 x 3 cells of the real GridGM, flat and all buildable, invented units of Armada, and fakes of the
-- modules they ask (BuildGM, MapGM, EcoAM, PathGM, ControlAM, ScoutedAM, EnemyAM;
-- LotsGM, LabsTM and MilitaryTM until they are loaded). Everything runs in an environment of its own, so no global of the suite changes.
local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local ROOT = "luarules/gadgets/ai/"
local TEAM_MODULES = { "buildingstm", "statictm", "builderstm", "labstm", "placementtm", "managementtm", "tactictm" } -- the modules that hear the events of units
local SQUARE = 8

local SgoTeam = {
	TEAM = 1, -- the team of the AI, in ally team 1
	ALLY = 1,
	ENEMY_TEAM = 0,
	CMD = {
		WAIT = 5,
		MOVE = 10,
		FIGHT = 16,
		PATROL = 15,
		GUARD = 25,
		ATTACK = 20,
		REPAIR = 40,
		RECLAIM = 90,
		INSERT = 1,
		MANUALFIRE = 105,
		MOVE_STATE = 50,
		REMOVE = 2,
		OPT_SHIFT = 32,
		OPT_ALT = 128,
	},
	-- the constants the specs are written with, whatever the files have (the --@tune ones are tuned): file -> name ->
	-- value, for the line local NAME = value of the file. A spec can add its own before SgoTeam.military() (and take it
	-- out after).
	-- The lab of planes (AIR_LAB false, order 79) is off in the game: the specs keep the code suspended, switched on
	PINNED = {
		["labs_choice.lua"] = { AIR_LAB = true },
	},
}

-- name -> the fields of ArmyGM's UNIT; the index of a name is its unit def ID. What armlab makes has the data of the
-- game: see army() for the fields of a unit that fights
local UNITS = {
	{
		name = "armcom",
		category = "commander",
		mtype = "amp",
		metalCost = 2700,
		speed = 40,
		xsize = 4,
		zsize = 4,
		BUILDS = {
			"armmex",
			"armsolar",
			"armlab",
			"armllt",
			"armwin",
			"armestor",
			"armtide",
			"armrad",
			"armmstor",
			"armmakr",
		},
	},
	{
		name = "armck",
		category = "con",
		isBuilder = true,
		mtype = "bot",
		speed = 40,
		metalCost = 110,
		energyCost = 1600,
		xsize = 4,
		zsize = 4,
		BUILDS = {
			"armmex",
			"armsolar",
			"armadvsol",
			"armwin",
			"armestor",
			"armnanotc",
			"armllt",
			"armmstor",
			"armmakr",
			"armrad",
			"armbeamer",
			"armhlt",
			"armrl",
			"armalab",
			"armgeo",
			"armguard",
		},
	},
	{ name = "armmex", category = "mex", isImmobile = true, xsize = 4, zsize = 4 },
	{ name = "armsolar", category = "solar", isImmobile = true, xsize = 10, zsize = 10 },
	{
		name = "armlab",
		category = "factory",
		isImmobile = true,
		isFactory = true,
		buildSpeed = 100,
		xsize = 12,
		zsize = 12,
		BUILDS = { "armck", "armham", "armrectr", "armwar", "armflea", "armrock", "armpw", "armjeth", "armfark" },
	},
	{ name = "armtank", category = "attack", mtype = "veh", xsize = 4, zsize = 4 },
	-- what armlab makes, as ArmyGM classifies it, with the data of the game: the purposes of LotsGM
	{ name = "armrectr", category = "rez", isBuilder = true, mtype = "bot", metalCost = 130, xsize = 4, zsize = 4 },
	{ name = "armfark", category = "engineer", isBuilder = true, mtype = "bot", metalCost = 100, xsize = 3, zsize = 3 },
	{ name = "armllt", category = "turret", isImmobile = true, xsize = 2, zsize = 2 }, -- its weapon: see TOWERS
	{ name = "armwin", category = "wind", isImmobile = true, xsize = 6, zsize = 6 },
	{ name = "armestor", category = "estor", isImmobile = true, xsize = 8, zsize = 8 },
	{
		name = "armnanotc",
		category = "nano",
		isImmobile = true,
		metalCost = 230,
		buildDistance = 400,
		xsize = 6,
		zsize = 6,
	},
	-- the tidal generator stands only where world.water says so (TestBuildOrder)
	{ name = "armtide", category = "tidal", isImmobile = true, xsize = 6, zsize = 6 },
	{ name = "armmstor", category = "mstor", isImmobile = true, xsize = 4, zsize = 4 },
	{ name = "armmakr", category = "converter", isImmobile = true, energyConv = 70, xsize = 4, zsize = 4 },
	{ name = "armrad", category = "radar", isImmobile = true, radarDistance = 2000, xsize = 2, zsize = 2 },
}

-- the units of armlab that fight: name, metal, hp, speed, sight, range and dps on the ground, dps on the air
local ARMY = {
	{ "armflea", 21, 60, 132, 600, 140, 40, 0 },
	{ "armpw", 54, 370, 87, 429, 180, 90, 0 },
	{ "armrock", 120, 720, 50.7, 380, 475, 41.3, 0 },
	{ "armham", 130, 1000, 46.2, 380, 380, 60, 0 },
	{ "armwar", 270, 1590, 45, 380, 325, 183.3, 0 },
	{ "armjeth", 125, 630, 56.3, 380, 0, 0, 55 },
}
for _, ROW in ipairs(ARMY) do
	local UNIT = { name = ROW[1], category = ROW[8] > 0 and "antiair" or "attack", xsize = 2, zsize = 2 }
	UNIT.mtype = ROW[8] > 0 and "amp" or "bot"
	UNIT.metalCost, UNIT.hp, UNIT.speed, UNIT.sightDistance = ROW[2], ROW[3], ROW[4], ROW[5]
	UNIT.RANGE = { G = ROW[6], A = ROW[8] > 0 and 800 or 0, S = 0, W = ROW[6] }
	UNIT.DPS = { G = ROW[7], A = ROW[8], S = 0, W = ROW[7] }
	UNIT.DPS_METAL = { G = ROW[7] / ROW[2], A = ROW[8] / ROW[2], S = 0, W = ROW[7] / ROW[2] }
	UNIT.hpMetal = ROW[3] / ROW[2]
	UNIT.energyCost = ROW[2] * 10
	UNITS[#UNITS + 1] = UNIT
end

-- the towers of armck: name, metal, hp, range and dps on the ground, range and dps on the air; near the game
local TOWERS = {
	{ "armllt", 85, 680, 430, 56, 0, 0 },
	{ "armbeamer", 190, 1500, 475, 140, 0, 0 },
	{ "armhlt", 440, 2600, 620, 190, 0, 0 },
	{ "armrl", 80, 330, 0, 0, 765, 40 },
}
for _, ROW in ipairs(TOWERS) do
	local UNIT
	for _, FIELDS in ipairs(UNITS) do
		UNIT = FIELDS.name == ROW[1] and FIELDS or UNIT
	end
	if not UNIT then
		UNIT = { name = ROW[1], category = "turret", isImmobile = true, xsize = 2, zsize = 2 }
		UNITS[#UNITS + 1] = UNIT
	end
	UNIT.metalCost, UNIT.hp, UNIT.techLevel = ROW[2], ROW[3], 1
	UNIT.RANGE = { G = ROW[4], A = ROW[6], S = 0, W = ROW[4] }
	UNIT.DPS = { G = ROW[5], A = ROW[7], S = 0, W = ROW[5] }
	UNIT.DPS_METAL = { G = ROW[5] / ROW[2], A = ROW[7] / ROW[2], S = 0, W = ROW[5] / ROW[2] }
	UNIT.hpMetal = ROW[3] / ROW[2]
	UNIT.maxRange = math.max(ROW[4], ROW[6])
end

-- the level 2: the advanced lab that armck builds, its builder and what that builds; near the game
local ADVANCED = {
	{
		name = "armalab",
		category = "factory",
		isImmobile = true,
		isFactory = true,
		buildSpeed = 300,
		metalCost = 2600,
		xsize = 18,
		zsize = 18,
		BUILDS = { "armack", "armzeus", "armmark" },
	},
	{
		name = "armack",
		category = "con",
		mtype = "bot",
		speed = 40,
		metalCost = 470,
		energyCost = 6900,
		xsize = 4,
		zsize = 4,
		BUILDS = {
			"armmoho",
			"armfus",
			"armafus",
			"armmmkr",
			"armlab",
			"armalab",
			"armpb",
			"armageo",
			"armamb",
			"armbrtha",
		},
	},
	{ name = "armmoho", category = "mex", isImmobile = true, metalCost = 620, xsize = 8, zsize = 8 },
	{ name = "armfus", category = "fusion", isImmobile = true, metalCost = 3350, xsize = 12, zsize = 10 },
	{ name = "armafus", category = "fusion", isImmobile = true, metalCost = 9700, xsize = 14, zsize = 14 },
	{
		name = "armmmkr",
		category = "metal",
		isImmobile = true,
		energyConv = 600,
		metalCost = 380,
		xsize = 8,
		zsize = 8,
	},
}
for _, FIELDS in ipairs(ADVANCED) do ---@cast FIELDS table
	FIELDS.techLevel = 2
	UNITS[#UNITS + 1] = FIELDS
end
-- what armalab makes that fights, as the ones of armlab: name, metal, hp, speed, sight, range and dps on the ground
UNITS[#UNITS + 1] = {
	name = "armzeus",
	category = "attack",
	mtype = "bot",
	techLevel = 2,
	xsize = 2,
	zsize = 2,
	metalCost = 330,
	hp = 2900,
	speed = 49,
	sightDistance = 380,
	RANGE = { G = 220, A = 0, S = 0, W = 220 },
	DPS = { G = 230, A = 0, S = 0, W = 230 },
	DPS_METAL = { G = 230 / 330, A = 0, S = 0, W = 230 / 330 },
	hpMetal = 2900 / 330,
	energyCost = 3300,
}
-- a radar bot (support of the army) and a plane that hits the ground, near the game
UNITS[#UNITS + 1] = {
	name = "armmark",
	category = "radar",
	mtype = "bot",
	techLevel = 2,
	xsize = 2,
	zsize = 2,
	metalCost = 50,
	hp = 300,
	speed = 50,
	radarDistance = 2200,
	RANGE = { G = 0, A = 0, S = 0, W = 0 },
}
UNITS[#UNITS + 1] = {
	name = "armthund",
	category = "bomber",
	mtype = "air",
	xsize = 2,
	zsize = 2,
	metalCost = 145,
	hp = 1100,
	speed = 250,
	RANGE = { G = 180, A = 0, S = 0, W = 0 },
	DPS = { G = 300, A = 0, S = 0, W = 0 },
}

UNITS[#UNITS + 1] = { -- a fighter (T81)
	name = "armfig",
	category = "fighter",
	mtype = "air",
	xsize = 2,
	zsize = 2,
	metalCost = 73,
	hp = 300,
	speed = 290,
	RANGE = { G = 0, A = 680, S = 0, W = 0 },
	DPS = { G = 0, A = 139, S = 0, W = 0 },
}

-- the advanced solar (order 15), last: the unit def IDs before it stay
UNITS[#UNITS + 1] = {
	name = "armadvsol",
	category = "solar",
	isImmobile = true,
	metalCost = 350,
	energyCost = 5000,
	xsize = 8,
	zsize = 8,
}

-- the geothermal of the faction list (order 24), last: the unit def IDs before it stay
UNITS[#UNITS + 1] = { name = "armgeo", category = "geo", isImmobile = true, metalCost = 560, xsize = 8, zsize = 8 }
-- the special tower of Armada (FactionLists, order 46), last: the IDs before stay; armck does not build it here
UNITS[#UNITS + 1] = {
	name = "armclaw",
	category = "turret",
	isImmobile = true,
	xsize = 2,
	zsize = 2,
	metalCost = 340,
	hp = 3000,
	techLevel = 1,
	RANGE = { G = 400, A = 0, S = 0, W = 400 },
	DPS = { G = 150, A = 0, S = 0, W = 150 },
	DPS_METAL = { G = 150 / 340, A = 0, S = 0, W = 150 / 340 },
	hpMetal = 3000 / 340,
	maxRange = 400,
}

-- the tower that hides of Armada (class popup, order 48), last: the IDs before stay; armack builds it
UNITS[#UNITS + 1] = {
	name = "armpb",
	category = "turret",
	isImmobile = true,
	xsize = 2,
	zsize = 2,
	metalCost = 680,
	hp = 3000,
	techLevel = 2,
	RANGE = { G = 730, A = 0, S = 0, W = 730 },
	DPS = { G = 300, A = 0, S = 0, W = 300 },
	DPS_METAL = { G = 300 / 680, A = 0, S = 0, W = 300 / 680 },
	hpMetal = 3000 / 680,
	maxRange = 730,
}
-- the advanced geothermal of Armada (FactionLists.ageo, order 72), last: the IDs before stay; armack builds it
UNITS[#UNITS + 1] =
	{ name = "armageo", category = "geo", isImmobile = true, metalCost = 1100, xsize = 8, zsize = 8, techLevel = 2 }
-- the heavy tower of level 2 of Armada (order 96), last: the IDs before stay; armack does not build it here
UNITS[#UNITS + 1] = {
	name = "armanni",
	category = "turret",
	isImmobile = true,
	xsize = 4,
	zsize = 4,
	metalCost = 3500,
	hp = 6000,
	techLevel = 2,
	RANGE = { G = 1400, A = 0, S = 0, W = 1400 },
	DPS = { G = 400, A = 0, S = 0, W = 400 },
	DPS_METAL = { G = 400 / 3500, A = 0, S = 0, W = 400 / 3500 },
	hpMetal = 6000 / 3500,
	maxRange = 1400,
}

-- the guns of Armada (FactionLists, LongGuns, order 131), last: the IDs before stay; name, metal, range, level
for _, ROW in ipairs({ { "armguard", 1100, 1220, 1 }, { "armamb", 2500, 1380, 2 }, { "armbrtha", 4500, 4650, 2 } }) do
	local metal, range = ROW[2], ROW[3]
	UNITS[#UNITS + 1] = {
		name = ROW[1],
		category = ROW[1] == "armbrtha" and "lrpc" or "turret", -- as ArmyGM
		isImmobile = true,
		xsize = 4,
		zsize = 4,
		metalCost = metal,
		hp = 3500,
		techLevel = ROW[4],
		RANGE = { G = range, A = 0, S = 0, W = range },
		DPS = { G = 150, A = 0, S = 0, W = 150 },
		DPS_METAL = { G = 150 / metal, A = 0, S = 0, W = 150 / metal },
		hpMetal = 3500 / metal,
		maxRange = range,
	}
end

local function newDefs()
	local DEFS, ids = {}, {}
	for defId, FIELDS in ipairs(UNITS) do
		local UNIT = {
			defId = defId,
			side = "arm",
			isImmobile = false,
			BUILDS = {},
			sightDistance = 300,
			speed = 0,
			techLevel = 1,
			shieldRadius = 0,
			seismicDistance = 0,
			antiNuke = false,
			isLRPC = false,
		}
		UNIT.DPS = { G = 0, A = 0, S = 0, W = 0 }
		for field, value in pairs(FIELDS) do
			UNIT[field] = value
		end
		-- as ArmyGM: the metal as threat in every layer that it reaches
		UNIT.RANGE = UNIT.RANGE or { G = 0, A = 0, S = 0, W = 0 }
		UNIT.metalCost, UNIT.hp = UNIT.metalCost or 0, UNIT.hp or 0
		UNIT.THREAT, UNIT.maxRange = {}, UNIT.maxRange or 0
		UNIT.harm, UNIT.airHarm = UNIT.harm or math.max(UNIT.DPS.G, UNIT.DPS.S, UNIT.DPS.W), UNIT.airHarm or UNIT.DPS.A
		for layer, range in pairs(UNIT.RANGE) do
			UNIT.THREAT[layer] = range > 0 and UNIT.metalCost or 0
			UNIT.maxRange = math.max(UNIT.maxRange, range)
		end
		-- as ArmyGM: where it fights, the farthest of its range, sight and radar; 0 unarmed
		local sees = math.max(UNIT.sightDistance or 0, UNIT.radarDistance or 0)
		UNIT.engage = UNIT.maxRange > 0 and math.max(UNIT.maxRange, sees) or 0
		DEFS[defId], ids[UNIT.name] = UNIT, defId
	end
	return DEFS, ids
end

-- the keys of the register of AlliesAM that the unit has: its category, gun in its place for one of LongGuns, BUILDING,
-- ARMED, RADAR, UNFINISHED
local function hasKey(world, UNIT, unit, key)
	if key == "UNFINISHED" then
		return unit.beingBuilt == true
	elseif key == "BUILDING" or key == "ARMED" or key == "RADAR" then
		return UNIT.isImmobile == true
			and (
				key == "BUILDING"
				or key == "ARMED" and (UNIT.maxRange or 0) > 0
				or key == "RADAR" and (UNIT.radarDistance or 0) > 0
			)
	end
	return (world.env.LongGuns[UNIT.name] and "gun" or UNIT.category) == key
end

-- the card of the unit of world.units, kept for it (world.cards): given if world.units[unitID].given, dead while the
-- modules hear of its death (SgoTeam.dead); nil without one
local function cardOf(world, unitID)
	local unit = world.units[unitID]
	local UNIT = unit and world.DEFS[world.ids[unit.name]]
	if not UNIT then
		return nil
	end
	world.cards = world.cards or {}
	local CARD = world.cards[unitID] or { id = unitID }
	CARD.team, CARD.defId, CARD.UNIT = unit.team, world.ids[unit.name], UNIT
	CARD.x, CARD.z, CARD.finished, CARD.given = unit.x, unit.z, not unit.beingBuilt, unit.given == true
	CARD.whole = unit.whole == true -- as AlliesAM:UnitCreated marks it
	CARD.dead = unit.dead == true
	CARD.halfX, CARD.halfZ = (UNIT.xsize or 0) * SQUARE / 2, (UNIT.zsize or 0) * SQUARE / 2
	if (unit.facing or 0) % 2 == 1 then
		CARD.halfX, CARD.halfZ = CARD.halfZ, CARD.halfX
	end
	world.cards[unitID] = CARD
	return CARD
end

-- the functions NAMES of the class FROM of SGO on TO, a made-up module; an error for one that is not there
local function borrow(TO, FROM, NAMES)
	for _, name in ipairs(NAMES) do
		TO[name] = assert(FROM[name], "no function " .. name .. " to borrow")
	end
end

-- the units by purpose (allies_purpose.lua) and the flight of a builder of AlliesAM, the real ones, on the cards of the
-- fake alliesam
local function withCards(world, alliesam)
	borrow(alliesam, world.env.AlliesAM, {
		"ClearPurposes",
		"SetPurpose",
		"PurposeGone",
		"countPurpose",
		"PurposeOfUnit",
		"Alive",
		"Scouts",
		"Fighters",
		"Builders",
		"Rez",
		"ArmyMetal",
		"ArmyOfLevel",
		"ArmyByUnit",
		"AntiairMetal",
		"ArtilleryMetal",
		"AirMetal",
		"LivingMetal",
		"SetFled",
		"FledOver",
		"Fled",
		"FledFrom",
		"Planned",
		"Covered",
		"CellDefence",
		"RadarDistance",
		"TowerDistance",
	})
	alliesam:ClearPurposes(SgoTeam.TEAM) -- the counts are there without a LabsTM too
end

-- the cards of the units of world.units of the team with the key, by ID; not the dead ones
local function registerList(world, teamId, key)
	local IDS, LIST = {}, {}
	for unitID, unit in pairs(world.units) do
		local UNIT = world.DEFS[world.ids[unit.name]]
		if unit.team == teamId and UNIT and not unit.dead and hasKey(world, UNIT, unit, key) then
			IDS[#IDS + 1] = unitID
		end
	end
	table.sort(IDS)
	for _, unitID in ipairs(IDS) do
		LIST[#LIST + 1] = cardOf(world, unitID)
	end
	return LIST
end

-- BuildGM on flat land: every centre of the grid of 16 elmos where the footprint is in the map fits, but the ones in
-- world.badSites ("x z"), and none for a unit def ID in world.siteless
local function newBuildGM(world)
	local CLASSES = {}
	local buildgm = {}
	function buildgm.ClassOf(_, defID)
		local UNIT = world.DEFS[defID]
		if not UNIT or not UNIT.isImmobile then
			return nil
		end
		CLASSES[defID] = CLASSES[defID] or { defID = defID }
		return CLASSES[defID]
	end
	function buildgm.SitesIn(_, defID, i, _, OUT)
		local UNIT = world.DEFS[defID]
		local X, Z = world.grid:IndexToGrid(i)
		local halfX, halfZ = UNIT.xsize * SQUARE / 2, UNIT.zsize * SQUARE / 2
		local count = 0
		for z = (Z - 1) * 256, Z * 256 - 1, 8 do
			for x = (X - 1) * 256, X * 256 - 1, 8 do
				local onGrid = (x - halfX) % 16 == 0 and (z - halfZ) % 16 == 0
				local inMap = x - halfX >= 0
					and z - halfZ >= 0
					and x + halfX <= world.sideX * 256
					and z + halfZ <= world.sideZ * 256
				if onGrid and inMap and not world.badSites[x .. " " .. z] and not world.siteless[defID] then
					OUT[2 * count + 1], OUT[2 * count + 2] = x, z
					count = count + 1
				end
			end
		end
		for k = #OUT, 2 * count + 1, -1 do
			OUT[k] = nil
		end
		return count
	end
	-- the terrain of the place: false in world.badSites, else true with a class
	function buildgm.Fits(self, defID, x, z)
		return self:ClassOf(defID) ~= nil and not world.badSites[x .. " " .. z]
	end
	return buildgm
end

local function newMapGM(world)
	local mapgm = { metalMap = false, METALS = world.spots }
	mapgm.RESOURCES = world.grid:NewLayer(function(CELL)
		CELL.METALS, CELL.GEOS = {}, {}
	end)
	for _, spot in ipairs(world.spots) do
		local i = world.grid:RawPosToIndex(spot.x, spot.z)
		mapgm.RESOURCES:Mark(i)
		local CELL = mapgm.RESOURCES:Get(i)
		CELL.METALS[#CELL.METALS + 1] = spot
	end
	-- a mtype in world.stuck reaches nothing but where it is
	function mapgm.Reachable(_, mtype, x1, z1, x2, z2)
		if world.stuck[mtype] then
			return x1 == x2 and z1 == z2
		end
		return not world.unreachable[x2 .. " " .. z2]
	end
	function mapgm.Swims(_, mtype)
		return mtype == "shp" or mtype == "sub"
	end
	-- world.shore: elmos from every target to the closest water of the ships and subs
	function mapgm.InReach(self, mtype, x1, z1, x2, z2, range)
		return self:Reachable(mtype, x1, z1, x2, z2)
			or self:Swims(mtype) and world.shore ~= nil and world.shore <= range
	end
	-- world.shares[mtype]: the part of the map and of the spots of its network, else all of them
	function mapgm.NetworkShare(_, mtype)
		local SHARE = world.shares[mtype]
		if SHARE then
			return SHARE[1], SHARE[2]
		end
		return 1, 1
	end
	function mapgm.NetworkAt()
		return 1
	end
	-- every mobility passes the middle of the map (BuildingsTM:labExits), but one in world.stuck: none there
	function mapgm.ComponentAt(_, mtype)
		return world.stuck[mtype] and 0 or 1
	end
	return mapgm
end

local function newSpring(world)
	return {
		GetGameFrame = function() -- two values, as the engine
			return world.frame, 0
		end,
		GetGroundHeight = function()
			return 10
		end,
		-- order 67: the cells of world.covered (cell -> true) in our sight, none in our radar
		IsPosInLos = function(x, _, z)
			return world.covered ~= nil and world.covered[world.grid:RawPosToIndex(x, z)] == true
		end,
		IsPosInRadar = function()
			return false
		end,
		-- the side of a team in the lobby: world.sides, else random
		GetTeamInfo = function(teamId)
			return teamId, 0, false, true, world.sides[teamId] or "random", 0
		end,
		GetTeamRulesParam = function(_, name) -- what the game forbids: world.forbidden, name -> why
			return world.forbidden[name]
		end,
		GetTeamStartPosition = function(teamId)
			local POS = world.starts[teamId]
			if POS then
				return POS.x, 10, POS.z
			end
		end,
		-- level, storage, pull, income, expense, share, sent, received, excess
		GetTeamResources = function(_, resource)
			local FLOW = world.flows[resource]
			local level, storage = world.energy, world.storage
			if resource == "metal" then
				level, storage = world.metal, world.metalStorage
			end
			return level, storage, FLOW.pull, FLOW.income, FLOW.expense, 0, FLOW.sent, FLOW.received, FLOW.excess
		end,
		-- as the engine: the count, or copies of the samples from start to finish (the last one's frame is now)
		GetTeamStatsHistory = function(_, start, finish)
			local HISTORY = world.history
			if not start then
				return #HISTORY
			end
			local list = {}
			for n = start, finish or start do
				local SAMPLE = {}
				for key, value in pairs(HISTORY[n]) do
					SAMPLE[key] = value
				end
				SAMPLE.frame = n == #HISTORY and world.frame or SAMPLE.frame
				list[#list + 1] = SAMPLE
			end
			return list
		end,
		GetTeamUnitCount = function(teamId) -- not the ones with dead
			local count = 0
			for _, unit in pairs(world.units) do
				count = count + (unit.team == teamId and not unit.dead and 1 or 0)
			end
			return count
		end,
		GetTeamUnitDefCount = function(teamId, defID) -- the same, of one type
			local count = 0
			for _, unit in pairs(world.units) do
				local counts = unit.team == teamId and not unit.dead and world.ids[unit.name] == defID
				count = count + (counts and 1 or 0)
			end
			return count
		end,
		GetTeamUnits = function(teamId)
			local list = {}
			for unitID, unit in pairs(world.units) do
				if unit.team == teamId then
					list[#list + 1] = unitID
				end
			end
			table.sort(list)
			return list
		end,
		GetUnitPosition = function(unitID)
			local unit = world.units[unitID]
			if unit then
				return unit.x, 10, unit.z
			end
		end,
		GetUnitDefID = function(unitID)
			local unit = world.units[unitID]
			return unit and world.ids[unit.name]
		end,
		-- elmos a frame: world.units[id].vx, vz (0 if not set)
		GetUnitVelocity = function(unitID)
			local unit = world.units[unitID]
			if unit then
				local vx, vz = unit.vx or 0, unit.vz or 0
				return vx, 0, vz, math.sqrt(vx * vx + vz * vz)
			end
		end,
		-- the rules params of the unit: world.units[unitID].RULES (name -> value), none without
		GetUnitRulesParam = function(unitID, name)
			local unit = world.units[unitID]
			return unit and unit.RULES and unit.RULES[name]
		end,
		-- nil for a unit that is not there, true while it dies (world.units[id].dying), else false
		GetUnitIsDead = function(unitID)
			local unit = world.units[unitID]
			if unit then
				return unit.dying == true
			end
		end,
		GetUnitTeam = function(unitID)
			local unit = world.units[unitID]
			return unit and unit.team
		end,
		-- the units of world.units within radius of x, z (by their middle), by their IDs (order 53)
		GetUnitsInCylinder = function(x, z, radius)
			local OUT = {}
			for id, unit in pairs(world.units) do
				if unit.x and (unit.x - x) ^ 2 + (unit.z - z) ^ 2 <= radius * radius then
					OUT[#OUT + 1] = id
				end
			end
			table.sort(OUT)
			return OUT
		end,
		-- the enemy team is of another ally team, every other of ours
		GetUnitAllyTeam = function(unitID)
			local unit = world.units[unitID]
			return unit and (unit.team == SgoTeam.ENEMY_TEAM and SgoTeam.ALLY + 1 or SgoTeam.ALLY)
		end,
		IsUnitInLos = function(unitID) -- but the ones with hidden
			return world.units[unitID] ~= nil and world.units[unitID].hidden ~= true
		end,
		-- health and the most: world.units[unitID].health, 100 without; nil if it is gone
		GetUnitHealth = function(unitID)
			local unit = world.units[unitID]
			if unit then
				return unit.health or 100, 100, 0, 0, unit.progress or unit.beingBuilt and 0.5 or 1
			end
		end,
		GetUnitBuildFacing = function(unitID)
			return world.units[unitID].facing or 0
		end,
		-- and its progress: world.units[unitID].progress
		GetUnitIsBeingBuilt = function(unitID)
			local unit = world.units[unitID]
			return unit.beingBuilt == true, unit.progress
		end,
		GetUnitIsBuilding = function(unitID)
			return world.units[unitID].building
		end,
		-- order 64: the fire state 2 and the move state world.units[unitID].moveState, 0 (hold position) without
		GetUnitStates = function(unitID)
			local unit = world.units[unitID]
			if unit then
				return 2, unit.moveState or 0
			end
		end,
		-- the first command, or the last ones (index -1, -2), and the first parameter: world.units[unitID].cmd and
		-- cmdParam, then lastCmd if there is another, then a WAIT with the parameter mark (SgoTeam.markerArrived)
		GetUnitCurrentCommand = function(unitID, index)
			local unit = world.units[unitID]
			local last = (index or 1) < 0
			if unit.mark and (index == -1 or not last and unit.cmd == nil) then
				return SgoTeam.CMD.WAIT, nil, nil, unit.mark
			elseif last and unit.lastCmd then
				return unit.lastCmd
			end
			return unit.cmd, nil, nil, unit.cmdParam
		end,
		GetUnitWeaponState = function(unitID, weapon, state) -- world.units[unitID].RELOADS: weapon -> its reloadFrame
			local RELOADS = state == "reloadFrame" and world.units[unitID].RELOADS
			return RELOADS and RELOADS[weapon] or 0
		end,
		-- the head of the queue of a lab: world.units[unitID].queue, a list of commands { id = ... }
		GetFactoryCommands = function(unitID)
			return { (world.units[unitID].queue or {})[1] }
		end,
		GetUnitsInRectangle = function(x1, z1, x2, z2, teamId)
			local list = {}
			for unitID, unit in pairs(world.units) do
				local inside = unit.x >= x1 and unit.x <= x2 and unit.z >= z1 and unit.z <= z2
				if inside and (teamId == nil or unit.team == teamId) then
					list[#list + 1] = unitID
				end
			end
			table.sort(list)
			return list
		end,
		-- the features: world.features[featureID] = { name =, x =, z =, blocking = }, its own feature def
		GetFeaturesInRectangle = function(x1, z1, x2, z2)
			local list = {}
			for featureID, FEATURE in pairs(world.features) do
				if FEATURE.x >= x1 and FEATURE.x <= x2 and FEATURE.z >= z1 and FEATURE.z <= z2 then
					list[#list + 1] = featureID
				end
			end
			table.sort(list)
			return list
		end,
		GetFeatureDefID = function(featureID)
			return featureID
		end,
		-- 0 where world.blocked says so, and for a tidal generator out of world.water; 2 elsewhere (free, or with
		-- something the engine moves or reclaims)
		TestBuildOrder = function(defID, x, _, z)
			local dry = defID == world.ids.armtide and not world.water(x, z)
			return (world.blocked(defID, x, z) or dry) and 0 or 2
		end,
		GetTimerMicros = function()
			return 0
		end,
		DiffTimers = function()
			return 0
		end,
		-- the lines of the choice of the lab (LabsTM) apart, in world.labLines
		-- a line of the black box with the black box off is an error
		Echo = function(line)
			if string.find(line, "^%[SGO bb%]") and not world.env.DebugGM.BLACKBOX then
				error("a line of the black box with the black box off: " .. line, 2)
			end
			local LINES = string.find(line, "^%[SGO lab%] team=%d+ frame=%d+ who=") and world.labLines or world.echoes
			LINES[#LINES + 1] = line
		end,
	}
end

-- the part of ControlAM that says where a place is for a team of SGO (WhereFor), the count of the armies (Armies,
-- ArmyRatio, ArmyShare), the balance (MetalAt, FoesAt, MayFire, LocalRatio, RatioAt), if a place is safe and a builder holds there (SafeAt, SafeTo,
-- SafeRoad, RoadLost, LookHome, StayRatio, Strength), the boldness (lookBold), how much we know of the enemy (KnownPart) and the lengths on foot
-- (FootFrom, Advance), the real ones, on CONTROL, a made-up ControlAM of ai
local PLACES = {
	"WhereFor",
	"Armies",
	"ArmyRatio",
	"ArmyShare",
	"EnemyWay",
	"FootFrom",
	"Advance",
	"MetalAt",
	"FoesAt",
	"MayFire",
	"LocalRatio",
	"RatioAt",
	"LookHome",
	"StayRatio",
	"Strength",
	"SafeAt",
	"SafeTo",
	"SafeRoad",
	"BaseThreat",
	"roadThreat",
	"RoadLost",
	"lostAlong",
	"initSafe",
	"initKnown",
	"KnownPart",
	"Estimate",
	"CloserEnemies",
	"BoldOf",
	"lookBold",
	"BoldNow",
}
local function withPlaces(world, ai, CONTROL)
	if not world.env.ControlAM then
		world.env.VFS.Include(ROOT .. "SGO/control_am.lua")
	end
	borrow(CONTROL, world.env.ControlAM, PLACES)
	CONTROL.ai, CONTROL.game = ai, world.game
	CONTROL.FOOT_KEPT, CONTROL.BOLD = {}, {}
	CONTROL.FOOT_OURS, CONTROL.FOOT_ENEMY = {}, {} -- not taken: a spec writes its cells
	CONTROL:initSafe()
	CONTROL:initKnown()
	CONTROL.BALANCE = world.env.ControlAM.NewBalance({})
	-- read at every call, not once a frame: a spec moves the units within a frame
	function CONTROL.cellUnsafe(_, i, strength, air)
		CONTROL.UNSAFE_FRAME[air and -i or i] = nil
		return world.env.ControlAM.cellUnsafe(CONTROL, i, strength, air)
	end
	function CONTROL.lostAlong(_, ...) -- nothing lost in a world with no DamageAM
		if ai.damageam then
			world.env.ControlAM.lostAlong(CONTROL, ...)
		end
	end
	function CONTROL.MetalDue() -- a second, to the team
		return world.metalDue or 30
	end
	function CONTROL.balance(_, air)
		world.env.ControlAM.BalanceUnits(ai, CONTROL.BALANCE, air)
		return CONTROL.BALANCE
	end
	function CONTROL.SafeCells(_, _, _, x, z, OUT) -- every cell, the closest first: the real one is in control_am_spec.lua
		local CELLS = world.grid.CELLS
		for i in ipairs(CELLS) do
			OUT[i] = i
		end
		table.sort(OUT, function(a, b)
			local A, B = CELLS[a].POS, CELLS[b].POS
			local toA, toB = (A.x - x) ^ 2 + (A.z - z) ^ 2, (B.x - x) ^ 2 + (B.z - z) ^ 2
			return toA < toB or toA == toB and a < b
		end)
		return #CELLS
	end
	CONTROL.LANE_CODE, CONTROL.HELD = {}, {} -- the territory, not made: a spec writes its cells
	return CONTROL
end

-- what stands on a place, who arrives at a spot first and the work near a unit, the real ones of EcoAM, on ECO, a
-- made-up EcoAM of ai
local ECO_ASKS = { "TakenBy", "PromisedFirst", "SpotTaken", "WorkNear" }
local function withEco(world, ai, ECO)
	if not world.env.EcoAM then
		world.env.VFS.Include(ROOT .. "SGO/eco_am.lua")
	end
	borrow(ECO, world.env.EcoAM, ECO_ASKS)
	ECO.ai = ai
	return ECO
end

-- ScoutedAM:Covered on SCOUTED, a made-up ScoutedAM: the part of the cells in world.covered
local function withCovered(world, SCOUTED)
	SCOUTED.Covered = function()
		local covered = 0
		for _, seen in pairs(world.covered or {}) do
			covered = covered + (seen and 1 or 0)
		end
		return covered / world.grid.gridArea
	end
	return SCOUTED
end

-- what is open in the lane of a team (static_open.lua), the real one, on STATIC, a made-up StaticAM of ai
local function withOpen(world, ai, STATIC)
	if not world.env.StaticAM then
		world.env.VFS.Include(ROOT .. "SGO/static_am.lua")
	end
	borrow(STATIC, world.env.StaticAM, { "initOpen", "OpenBreach", "breachPart", "OpenChokes" })
	STATIC.ai = ai
	STATIC.kept, STATIC.keep = world.env.StaticAM.kept, world.env.StaticAM.keep
	STATIC:initOpen()
	return STATIC
end

-- EnemyAM made up, ENEMIES, of ai; the real one is loaded too, for its functions that need no object (Gunship)
local function withEnemies(world, ai, ENEMIES)
	if not world.env.EnemyAM then
		world.env.VFS.Include(ROOT .. "SGO/enemy_am.lua")
	end
	ENEMIES.ai = ai
	return ENEMIES
end

local function newAI(world)
	local ai = {
		id = SgoTeam.TEAM,
		allyId = SgoTeam.ALLY,
		gridgm = world.grid,
		armygm = { DEFS = world.DEFS, UNITS = {}, LIVING = {}, FEATURES = world.FEATURES, raidRange = 261 }, -- of leggob
		Name = function()
			return "SGO"
		end,
		Scope = function()
			return "team"
		end,
	}
	for _, UNIT in ipairs(world.DEFS) do
		ai.armygm.UNITS[UNIT.name] = UNIT
	end
	for defId, UNIT in ipairs(world.DEFS) do -- as ArmyGM:living
		local own = not UNIT.isImmobile and UNIT.category ~= "object" and UNIT.category ~= "drone"
		if UNIT.isFactory or own then
			ai.armygm.LIVING[#ai.armygm.LIVING + 1] = defId
		end
	end
	ai.buildgm = newBuildGM(world)
	ai.mapgm = newMapGM(world)
	ai.ecoam = withEco(world, ai, {
		isOurs = function(_, team)
			return team == SgoTeam.TEAM
		end,
		StartOf = function(_, teamId)
			local POS = world.starts[teamId]
			return POS and world.grid:RawPosToIndex(POS.x, POS.z)
		end,
		SpotState = function(_, spot)
			return world.spotStates[spot] or "free"
		end,
		-- the metal in the wrecks of the map: world.wreckRez, world.wreckReclaim
		WreckMetal = function()
			return world.wreckRez or 0, world.wreckReclaim or 0
		end,
		-- the objects of the map that are no wrecks: world.objects[i] = { metal, energy }
		Ground = function(_, i)
			local OBJECT = world.objects and world.objects[i] or { 0, 0 }
			return OBJECT[1], OBJECT[2]
		end,
		GroundSum = function()
			local metal, energy = 0, 0
			for _, OBJECT in pairs(world.objects or {}) do
				metal, energy = metal + OBJECT[1], energy + OBJECT[2]
			end
			return metal, energy
		end,
		-- the metal in the wrecks of a cell: world.wrecks[i] = { rez, reclaim }
		Wrecks = function(_, i)
			local WRECK = world.wrecks and world.wrecks[i]
			if not WRECK then
				return 0, 0
			end
			return WRECK[1], WRECK[2]
		end,
	})
	-- StaticAM: world.breaches (base target cell -> the cells of its path, free too);
	-- world.inBases (x, z -> in a base of the alliance, none without it)
	ai.staticam = withOpen(world, ai, {
		HOT = {},
		Targets = function()
			local TARGETS = {}
			for i in pairs(world.breaches) do
				TARGETS[#TARGETS + 1] = { kind = "base", INDEX = i }
			end
			return TARGETS
		end,
		Breach = function(_, i)
			return 0, world.breaches[i]
		end,
		FreePath = function(_, i)
			return world.breaches[i]
		end,
		Entries = function()
			return {}
		end,
		InBases = function(_, x, z)
			return world.inBases ~= nil and world.inBases(x, z)
		end,
		-- world.treads: cell -> the traffic there in metal
		TrafficMetal = function(_, i)
			return world.treads[i] or 0
		end,
		-- world.traffic: cell -> the traffic there
		Traffic = function(_, i)
			return world.traffic[i] or 0
		end,
		-- order 57: world.reached (cell -> false if not reached from the enemy)
		Reached = function(_, i)
			return world.reached[i] ~= false
		end,
	})
	ai.controlam = {
		VERSION = { G = 0 },
		GROUNDS = {}, -- not ready: no extractor exposed
		IsHostile = function()
			return false
		end,
		Points = function()
			return world.points
		end,
		-- world.territory: cell -> its state, neutral if none
		TerritoryAt = function(_, _, i)
			return world.territory[i] or "neutral"
		end,
		-- order 83: the territory of ControlAM (control_quota.lua): world.lanes (cell -> LaneCode, 1 if none),
		-- world.held (cell -> false if not held), world.territoryCells (cells, border)
		LaneCode = function(_, _, i)
			return world.lanes and world.lanes[i] or 1
		end,
		Held = function(_, i)
			return not (world.held and world.held[i] == false)
		end,
		TerritoryCells = function()
			local CELLS = world.territoryCells or { 0, 0 }
			return CELLS[1], CELLS[2]
		end,
		-- world.quotas: team -> { mex, area, allyMex, allyArea }, 0 if none
		Quotas = function(_, team)
			local Q = world.quotas and world.quotas[team] or { 0, 0, 0, 0 }
			return Q[1], Q[2], Q[3], Q[4]
		end,
		Alliances = function()
			return world.alliances or 2
		end,
		EnemyAhead = function(_, x, z) -- the line of the enemy (control_line.lua): world.enemyAhead(x, z), nil with no line
			return world.enemyAhead and world.enemyAhead(x, z)
		end,
	}
	-- the turrets of the alliance (TURRET: id, UNIT) and whether an ally makes planes
	ai.alliesam = {
		-- the cover of the land of the turrets of the alliance: world.cover (cell -> metal)
		coverVersion = 0,
		towerVersion = 0 / 0, -- equal to nothing: the specs change the towers with no event
		BaseVersion = function()
			return 0
		end,
		COVER = {
			G = {
				Get = function(_, i)
					return world.cover[i] or 0
				end,
			},
		},
		TEAMS = {}, -- the teams of the alliance, their starts and the dead ones (Players)
		STARTS = {},
		DEAD = {},
		Start = function(_, team)
			local START = world.starts[team]
			if START then
				return START.x, START.z
			end
		end,
		-- its own (Players:Base), on the buildings of world.units and on the start that the engine says
		Base = function(self, team)
			local STARTS, START = self.STARTS, world.starts[team]
			self.BASES, self.FIXED, self.START_SEEN = {}, { [team] = {} }, { [team] = true }
			for _, CARD in ipairs(registerList(world, team, "BUILDING")) do
				world.env.AlliesAM.toBase(self, team, CARD.id, CARD.UNIT, CARD.x, CARD.z)
			end
			self.STARTS = { [team] = STARTS[team] or START }
			local x, z = world.env.AlliesAM.Base(self, team)
			self.STARTS = STARTS
			return x, z
		end,
		ClosestBase = function(self, x, z) -- its own (Players), on STARTS and DEAD
			return world.env.EnemyAM.ClosestBase(self, x, z)
		end,
		MiddleBase = function(self)
			return world.env.EnemyAM.MiddleBase(self)
		end,
		InBase = function(self, ...)
			return world.env.AlliesAM.InBase(self, ...)
		end,
		TURRET_LIST = world.turrets,
		ALL = {}, -- the cards in a row: a spec puts there the ones it needs
		LAB_LIST = world.labList, -- the labs of the alliance (LAB: x, z, halfX, halfZ)
		FACTS = {},
		factsOf = function(self, defId)
			self.ai = world.ai
			return world.env.AlliesAM.factsOf(self, defId)
		end,
		-- the register: a card (id, team, defId, UNIT, x, z, finished) for every unit of world.units, by team and key
		List = function(_, teamId, key)
			return registerList(world, teamId, key)
		end,
		Unit = function(_, unitID)
			return cardOf(world, unitID)
		end,
		-- the ones of AlliesAM, on these lists
		TeamCovers = function(self, ...)
			return world.env.AlliesAM.TeamCovers(self, ...)
		end,
		HoldsPlace = function(self, ...)
			return world.env.AlliesAM.HoldsPlace(self, ...)
		end,
		HasFinished = function(self, ...)
			return world.env.AlliesAM.HasFinished(self, ...)
		end,
		FusionAlive = function(self, ...)
			return world.env.AlliesAM.FusionAlive(self, ...)
		end,
		NanoCentre = function(self, ...)
			return world.env.AlliesAM.NanoCentre(self, ...)
		end,
		NanoDistance = function(self, ...)
			return world.env.AlliesAM.NanoDistance(self, ...)
		end,
		InRadar = function(self, ...)
			return world.env.AlliesAM.InRadar(self, ...)
		end,
		Radars = function(self)
			return world.env.AlliesAM.Radars(self)
		end,
		NEAR_X = {}, -- of Near, for StripMetal
		NEAR_Z = {},
		NEAR_M = {},
		NEAR_HX = {},
		NEAR_HZ = {},
		Near = function(self, ...)
			return world.env.AlliesAM.Near(self, ...)
		end,
		StripMetal = function(self, ...)
			return world.env.AlliesAM.StripMetal(self, ...)
		end,
		ai = ai, -- for the ones of AlliesAM that read MapGM or ArmyGM
		PURPOSES = {}, -- the units by purpose (withCards)
		entered = function(_, unitID)
			return cardOf(world, unitID)
		end,
		-- the card of a building of world.units of the alliance (not of the enemy team, nor of skipTeam) under the
		-- footprint, as it faces (world.units[id].facing)
		BuildingOn = function(_, x, z, halfX, halfZ, skipTeam)
			for _, teamId in ipairs({ SgoTeam.TEAM, SgoTeam.TEAM + 1 }) do
				for _, CARD in ipairs(teamId ~= skipTeam and registerList(world, teamId, "BUILDING") or {}) do
					local otherX, otherZ = CARD.UNIT.xsize * SQUARE / 2, CARD.UNIT.zsize * SQUARE / 2
					if (world.units[CARD.id].facing or 0) % 2 == 1 then
						otherX, otherZ = otherZ, otherX
					end
					if math.abs(CARD.x - x) < otherX + halfX and math.abs(CARD.z - z) < otherZ + halfZ then
						return CARD
					end
				end
			end
			return nil
		end,
		-- its own, on the labs of world.units (they face south, or as world.units[id].facing says) and on world.promises
		BeforeDoor = function(self, ...)
			local LABS = {}
			for _, teamId in ipairs({ SgoTeam.TEAM, SgoTeam.TEAM + 1 }) do
				for _, CARD in ipairs(registerList(world, teamId, "factory")) do
					LABS[#LABS + 1] = CARD
				end
			end
			return world.env.AlliesAM.BeforeDoor({ ai = ai, LAB_LIST = LABS, PROMISE_OF = self.PROMISE_OF }, ...)
		end,
		-- the places promised to the builders of the alliance: world.promises, builder unit ID -> PROMISE
		PROMISE_OF = world.promises,
		Promise = function(_, teamId, builderID, x, z, halfX, halfZ, arrive, tower, defID)
			world.promises[builderID] =
				{ team = teamId, builder = builderID, x = x, z = z, halfX = halfX, halfZ = halfZ, arrive = arrive }
			local gun = tower and world.env.LongGuns[world.DEFS[tower].name] -- as the real one
			world.promises[builderID].tower, world.promises[builderID].defID = not gun and tower or nil, defID
			world.promises[builderID].INDEX = world.grid:RawPosToIndex(x, z)
		end,
		Unpromise = function(_, builderID)
			world.promises[builderID] = nil
		end,
		PromiseOn = function(_, x, z, halfX, halfZ, skipTeam, by)
			for _, PROMISE in pairs(world.promises) do
				local apart = math.abs(PROMISE.x - x) >= PROMISE.halfX + halfX
					or math.abs(PROMISE.z - z) >= PROMISE.halfZ + halfZ
				local late = by and PROMISE.arrive > by
				if not apart and not late and PROMISE.team ~= skipTeam then
					return PROMISE
				end
			end
			return nil
		end,
	}
	withCards(world, ai.alliesam)
	ai.scoutedam = withCovered(world, {
		Age = function()
			return 0
		end,
		SeenAge = function()
			return 0
		end,
		-- order 67: every cell was seen, but the ones of world.unseen
		Seen = function(_, i)
			return not (world.unseen and world.unseen[i])
		end,
		-- we know a cell (radar, sight, seen of late): but the cells of world.unknown
		Known = function(_, i)
			return not (world.unknown and world.unknown[i])
		end,
		SeenShare = function()
			return 0
		end,
		MeanAge = function()
			return 0
		end,
		Unscouted = function()
			return 0
		end,
	})
	-- the enemies seen: world.enemies (ENEMY: UNIT or metal, layer, INDEX) and world.statics (unit ID -> BUILDING)
	ai.enemyam = withEnemies(world, ai, {
		UNKNOWN_RANGE = 600,
		Blobs = function(_, kind) -- world.blobs: kind -> the blobs
			return world.blobs[kind] or {}
		end,
		-- the layer G of the turrets: world.threat
		THREAT_STATIC = {
			G = {
				Get = function(_, i)
					return world.threat[i] or 0
				end,
			},
		},
		ThreatFor = function(_, _, i)
			return (world.threat[i] or 0) + (world.mobileThreat[i] or 0)
		end,
		-- world.threat of the turrets, world.mobileThreat of the mobile enemies (order 43)
		ThreatParts = function(_, _, i)
			return world.threat[i] or 0, world.mobileThreat[i] or 0
		end,
		-- world.threat as the metal of the turrets that cover the cell
		RoadCosts = function()
			local COSTS = world.grid:NewDense(0)
			for i, threat in pairs(world.threat) do
				COSTS:Set(i, math.floor(threat))
			end
			return COSTS
		end,
		Where = function(self, unitID) -- its own, on world.units
			return world.env.EnemyAM.Where(self, unitID)
		end,
		PlaceOf = function(self, unitID) -- its own, on the tables below
			return world.env.EnemyAM.PlaceOf(self, unitID)
		end,
		-- order 142: the commanders of the enemy (Players: ID -> team, how many are alive and were at the start, the dead
		-- ones in order); where one is, its own on the tables of here: the ones seen in ENEMIES, else COMMANDERS_GONE
		COMMANDERS = {},
		COMMANDERS_GONE = {},
		FALLEN = {},
		commandersAlive = 0,
		commandersStart = 0,
		CommanderAt = function(self, unitID)
			return world.env.EnemyAM.CommanderAt(self, unitID)
		end,
		InLos = function(self, unitID)
			return world.env.EnemyAM.InLos(self, unitID)
		end,
		GroundRange = function(ENEMY) -- its own: EnemyAM is loaded after this table
			return world.env.EnemyAM.GroundRange(ENEMY)
		end,
		BackDepth = function(self, ...) -- its own, on LIST and MEMORY
			return world.env.EnemyAM.BackDepth(self, ...)
		end,
		MobileMayFire = function(self, ...) -- its own, on LIST and MEMORY
			return world.env.EnemyAM.MobileMayFire(self, ...)
		end,
		ClosestBlob = function(self, ...) -- its own, on Blobs
			return world.env.EnemyAM.ClosestBlob(self, ...)
		end,
		Side = function(self, x, z) -- its own, on Blobs and STARTS
			return world.env.EnemyAM.Side(self, x, z)
		end,
		MayBeNear = function(self, ...)
			return world.env.EnemyAM.MayBeNear(self, ...)
		end,
		Alive = function(self, unitID)
			return world.env.EnemyAM.Alive(self, unitID)
		end,
		Health = function(self, unitID)
			return world.env.EnemyAM.Health(self, unitID)
		end,
		UnderWay = function(self, unitID)
			return world.env.EnemyAM.UnderWay(self, unitID)
		end,
		YardThreat = function(self, ...)
			return world.env.EnemyAM.YardThreat(self, ...)
		end,
		YardFire = function(self)
			return world.env.EnemyAM.YardFire(self)
		end,
		REACH_CELLS = {},
		fireCells = function(self, BUILDING, layer)
			return world.env.EnemyAM.fireCells(self, BUILDING, layer)
		end,
		LIST = world.enemies,
		MEMORY = {}, -- the enemies out of the sight and the radar: a spec puts there the ones it needs
		STATICS = world.statics,
		towerChanges = 0, -- the spec that puts a tower in world.statics adds 1
		ENEMIES = world.enemyUnits, -- unit ID -> ENEMY (set, UNIT), the mobile ones: world.enemyUnits
		ENEMY_TEAMS = { [SgoTeam.ENEMY_TEAM] = true },
		ENEMY_LIST = { SgoTeam.ENEMY_TEAM },
		STARTS = {}, -- the starts of the enemy teams and the dead ones (Players)
		DEAD = {},
		Base = function(self, team) -- its own (Players), on STARTS
			self.BASES, self.FIXED, self.START_SEEN = {}, { [team] = {} }, { [team] = true }
			return world.env.EnemyAM.Base(self, team)
		end,
		ClosestBase = function(self, x, z) -- its own (Players), on STARTS and DEAD
			return world.env.EnemyAM.ClosestBase(self, x, z)
		end,
		MiddleBase = function(self)
			return world.env.EnemyAM.MiddleBase(self)
		end,
		Sighted = function() -- no commander seen, no lab
			return false, false
		end,
		SightedShare = function(self) -- its own, on Sighted
			return world.env.EnemyAM.SightedShare(self)
		end,
		-- order 77: the threat of the air seen (frame, why): world.airThreat, world.airThreatWhy; none if not set
		AirThreat = function()
			return world.airThreat, world.airThreatWhy
		end,
		MOBILE_CELLS = { LIST = {} }, -- the cells of the mobile enemies and of the buildings, by their index
		ENEMY_STATIC = { LIST = {} },
		-- order 64: the highest level of the armed mobile enemies seen (EnemyAM:ArmyLevel): world.armyLevel, 0 if not set
		ArmyLevel = function()
			return world.armyLevel or 0
		end,
		KnownLevel = function() -- order 149 bis: world.knownLevel and world.knownMetal, nil and 0 if not set
			return world.knownLevel, world.knownMetal or 0
		end,
		T3Seen = function() -- order 124: an enemy of level 3 was seen, world.t3Seen
			return world.t3Seen == true
		end,
		-- the threat of the air (order 63): the metal of the gunships of world.enemies, by the rule of EnemyAM.Gunship;
		-- their middle 0, 0
		GunshipMetal = function()
			local metal = 0
			for _, ENEMY in ipairs(world.enemies) do
				local UNIT = ENEMY.UNIT
				if type(UNIT) == "table" and world.env.EnemyAM.Gunship(UNIT) then
					metal = metal + UNIT.metalCost
				end
			end
			return metal, 0, 0
		end,
		DotMetal = function()
			return 50
		end,
		LayerParts = function(self, PARTS)
			return world.env.EnemyAM.LayerParts(self, PARTS)
		end,
		TowersAt = function(self, ...) -- its own, on ThreatParts and THREAT_STATIC
			return world.env.EnemyAM.TowersAt(self, ...)
		end,
		UNKNOWN_STATIC = {}, -- the buildings of which the radar gives only the place: a spec writes them
		TowerMayCover = function(self, x, z, UNIT)
			return world.env.EnemyAM.TowerMayCover(self, x, z, UNIT)
		end,
		TowerOver = function(self, x, z, farX, farZ)
			return world.env.EnemyAM.TowerOver(self, x, z, farX, farZ)
		end,
		TowersBut = function(self, LIST, farX, farZ)
			return world.env.EnemyAM.TowersBut(self, LIST, farX, farZ)
		end,
		TowerRange = function(self)
			return world.env.EnemyAM.TowerRange(self)
		end,
		-- a BUILDING of world.statics with a place (POS) under the footprint, as the square of its longer side
		BuildingOn = function(_, x, z, halfX, halfZ)
			local IDS = {}
			for unitID, BUILDING in pairs(world.statics) do
				if BUILDING.POS then
					IDS[#IDS + 1] = unitID
				end
			end
			table.sort(IDS)
			for _, unitID in ipairs(IDS) do
				local BUILDING = world.statics[unitID]
				local half = math.max(BUILDING.UNIT.xsize or 0, BUILDING.UNIT.zsize or 0) * SQUARE / 2
				if math.abs(BUILDING.POS.x - x) < half + halfX and math.abs(BUILDING.POS.z - z) < half + halfZ then
					return BUILDING
				end
			end
			return nil
		end,
		-- the metal of the mobile enemies that shoot, and of the ones in the air: world.enemyArmy, world.enemyAir
		ArmyMetal = function()
			return world.enemyArmy or 0
		end,
		AirMetal = function()
			return world.enemyAir or 0
		end,
		-- the metal of the army of the enemy that left the los and the radar, in the pile: world.enemyPile
		PileMetal = function()
			return world.enemyPile or 0
		end,
		KnownMetal = function(self)
			return self:ArmyMetal() + self:PileMetal()
		end,
		Certainty = function() -- all known: nothing is added to their army
			return world.certainty or 1
		end,
		-- the army of an enemy team, on average, as EnemyAM:ArmyPerTeam: over the teams of ENEMY_LIST alive
		ArmyPerTeam = function(self, pile)
			return ((world.enemyArmy or 0) + (pile and world.enemyPile or 0)) / self:TeamsAlive()
		end,
		TeamsAlive = function(self)
			local alive = 0
			for _, team in ipairs(self.ENEMY_LIST) do
				alive = alive + (self.DEAD[team] and 0 or 1)
			end
			return math.max(alive, 1)
		end,
	})
	-- no purposes, no lab and no army until loadLabs and loadMilitary
	ai.lotsgm = {
		ExitWidth = function() -- of every lab, 0 for one of planes
			return world.exitWidth or 32
		end,
		PurposeOf = function()
			return nil
		end,
		Candidates = function()
			return nil
		end,
		ExitMtype = function(self, labDefId) -- its own, on the BUILDS and the Candidates of now
			local LOTS = { ai = ai, EXIT_MTYPES = {}, Candidates = self.Candidates }
			return world.env.LotsGM.ExitMtype(LOTS, labDefId)
		end,
	}
	ai.labstm = {
		UNREACHED = {}, -- no choice of a unit yet (labs_composition.lua)
		targetCount = 0,
		Input = function() -- no lab under way (t2Building)
			return 0
		end,
		Queued = function()
			return 0
		end,
		Labs = function()
			return {}
		end,
		Scouts = function()
			return 0
		end,
	}
	ai.militarytm = {
		LINES = {},
		LINE_MOVE = 150,
		OverDead = function() end,
		Behind = function()
			return nil
		end,
		Force = function()
			return 0
		end,
		-- the rez that a lab lacks (MilitaryTM:RezLack): world.rezLack
		RezLack = function()
			return world.rezLack or 0
		end,
	}
	ai.scouttm = { -- the scouts wanted, and what we know (0 to 1): the level before T79
		ScoutWant = function()
			return 3
		end,
		Known = function()
			return 0
		end,
	}
	ai.raidertm = { -- order 112: the group of raiders has no unit, and lacks none
		GUARDS = {},
		GuardLacks = function()
			return 0
		end,
		RaiderIs = function() end,
		RaidForce = function()
			return 0, 0
		end,
		RaidLeak = function() end,
		GuardForce = function()
			return 0, 0
		end,
		RaidersAlive = function()
			return 0, 0
		end,
		OnLeak = function()
			return false
		end,
		LeakEnds = function()
			return 0
		end,
		LeakTurns = function() end,
		WaitLine = function() end,
	}
	ai.airtm = {
		AirWant = function() -- order 77: no plane wanted
			return nil
		end,
		AAWant = function()
			return 0
		end,
	}
	ai.pathgm = {
		-- straight, or by the waypoints of world.paths["x z"]; with costs, of world.costPaths["x z"] if there
		Path = function(_, _, LAB_LIST, _, _, x2, z2, OUT, COSTS)
			assert(LAB_LIST == ai.alliesam.LAB_LIST, "a road is asked with the labs of the alliance")
			local key = x2 .. " " .. z2
			local WAYPOINTS = COSTS and world.costPaths[key] or world.paths[key] or {}
			for n, value in ipairs(WAYPOINTS) do
				OUT[n] = value
			end
			OUT[#WAYPOINTS + 1], OUT[#WAYPOINTS + 2] = x2, z2
			return #WAYPOINTS / 2 + 1
		end,
		Fan = function() end,
		FanOver = function() end,
		-- the lengths of the roads of the paths above, as PathGM measures them
		ROAD = {},
		RoadLength = function(...)
			return world.env.PathGM.RoadLength(...)
		end,
		ClosestByRoad = function(...)
			return world.env.PathGM.ClosestByRoad(...)
		end,
		NearestFree = function(_, _, LAB_LIST, x, z)
			assert(LAB_LIST == ai.alliesam.LAB_LIST, "a free square is asked with the labs of the alliance")
			return x, z
		end,
		-- the road of the air (AirTM:AirRoad): the cells of world.airChain, else none (a straight line)
		CHAIN = {},
		AStar = function()
			return world.airChain and #world.airChain or nil
		end,
		chain = function(self)
			for n, i in ipairs(world.airChain) do
				self.CHAIN[n] = i
			end
			return #world.airChain
		end,
		HalfFootprint = function()
			return 16
		end,
	}
	withPlaces(world, ai, ai.controlam)
	return ai
end

local function newModule(world, className)
	local module = world.env[className]()
	module.ai = world.ai
	module.game = world.game
	module.map = {}
	for _, name in ipairs({ "DrawRectangle", "DrawPoint", "DrawCircle", "EraseAll" }) do
		module.map[name] = function(_, ...)
			world.drawings[#world.drawings + 1] = { name, ... }
		end
	end
	return module
end

-- The world: world.frame, world.units (unitID -> name, team, x, z, facing, beingBuilt, building, cmd), world.spots
-- (the metal spots, given to new), world.starts, world.owners (cell -> team, the CLAIM of SignalsAM), world.threat
-- (cell -> threat), world.spotStates, world.unreachable and world.badSites ("x z" -> true), world.paths ("x z" -> the
-- waypoints before it), world.blocked(defID, x, z), world.energy and world.storage, world.metal and
-- world.metalStorage, world.flows (resource -> the rest of GetTeamResources), world.history (the samples of
-- GetTeamStatsHistory: frame, metalProduced...), the enemies seen (world.enemies, world.statics: see ai.enemyam),
-- world.blobs (kind -> the blobs of EnemyAM) and world.points (of ControlAM); what the AI ordered
-- (world.orders: unit, commands, params, options; none, and GiveOrder false, while world.refuseOrders) and echoed. The modules are made with load.
---@param spots table[]? the metal spots: x, y, z
---@param sideX integer? the cells of the map in X, 4 if nil
---@param sideZ integer? and in Z, 3 if nil
---@return table world
function SgoTeam.new(spots, sideX, sideZ)
	local world = { frame = 0, units = {}, orders = {}, echoes = {}, labLines = {}, lines = {}, drawings = {} }
	world.sideX, world.sideZ = sideX or 4, sideZ or 3
	world.spots = spots or {}
	world.starts = { [SgoTeam.TEAM] = { x = 128 + 256, z = 128 + 256 } } -- cell 2, 2
	world.starts[SgoTeam.ENEMY_TEAM] = { x = 128 + 3 * 256, z = 128 + 2 * 256 } -- cell 4, 3
	world.owners, world.threat, world.spotStates = {}, {}, {}
	world.mobileThreat = {} ---@type table<integer, number> cell -> the threat of the mobile enemies there
	world.unreachable, world.badSites, world.paths, world.costPaths = {}, {}, {}, {}
	world.enemies, world.statics, world.blobs, world.points = {}, {}, {}, {}
	world.enemyUnits = {} ---@type table<integer, table?> unit ID -> ENEMY of EnemyAM (set, UNIT)
	world.turrets, world.sides = {}, {}
	world.labList = {}
	world.stuck, world.siteless, world.forbidden = {}, {}, {}
	world.promises = {} ---@type table<integer, table?> builder unit ID -> the place promised to it (AlliesAM:Promise)
	world.cover, world.traffic, world.territory, world.treads = {}, {}, {}, {}
	world.breaches = {} ---@type table<integer, integer[]?>
	world.reached = {} ---@type table<integer, boolean?> order 57
	world.shares = {} ---@type table<string, number[]>
	world.energy, world.storage = 1000, 1000 ---@type number, number
	world.metal, world.metalStorage = 200, 1000
	world.flows = {}
	for _, resource in ipairs({ "metal", "energy" }) do
		world.flows[resource] = { pull = 0, income = 0, expense = 0, sent = 0, received = 0, excess = 0 }
	end
	world.history = { { frame = 0 } } -- the samples of the engine's statistics, the last one still summing
	world.blocked = function()
		return false
	end
	world.water = function()
		return false
	end
	world.DEFS, world.ids = newDefs()
	world.features = {}
	-- ArmyGM's FEATURES: by name, of world.features
	world.FEATURES = setmetatable({}, {
		__index = function(_, name)
			for _, FEATURE in pairs(world.features) do
				if FEATURE.name == name then
					return FEATURE
				end
			end
		end,
	})
	-- the wind of the map: change world.env.Game before load
	local env
	local includes = {}
	for file, VALUES in pairs(SgoTeam.PINNED) do
		includes[ROOT .. "SGO/" .. file] = function(path, childEnv)
			local source = io.open(path, "r"):read("*a")
			for name, value in pairs(VALUES) do
				local count
				source, count = source:gsub(
					"\nlocal " .. name .. " = [^\n%-]*",
					"\nlocal " .. name .. " = " .. tostring(value) .. " "
				)
				assert(count == 1, "no line local " .. name .. " = ... in " .. path)
			end
			local chunk = assert(loadstring(source, "@" .. path))
			setfenv(chunk, childEnv or env)
			return chunk()
		end
	end
	env = SpecEnv.new({
		Spring = newSpring(world),
		UnitDefs = {},
		CMD = SgoTeam.CMD,
		Game = { windMin = 0, windMax = 3, squareSize = 8 },
		FeatureDefs = world.features,
		includes = includes,
	})
	env.shard_include = function(name)
		env.VFS.Include(ROOT .. "SGO/" .. name .. ".lua")
	end
	for _, name in ipairs({ "class", "aibase", "module", "behaviour" }) do
		env.VFS.Include(ROOT .. "shard_runtime/" .. name .. ".lua")
	end
	env.VFS.Include(ROOT .. "SGO/grid_gm.lua")
	env.VFS.Include(ROOT .. "SGO/path_gm.lua") -- its road lengths, on the paths of the fake PathGM
	env.VFS.Include(ROOT .. "SGO/allies_am.lua") -- its readers of the cover, on the fake register
	env.VFS.Include(ROOT .. "SGO/enemy_am.lua") -- its readers of the enemies seen, on the fake lists
	world.grid = env.GridGM()
	world.grid.map = {
		MapDimensions = function()
			return { x = world.sideX * 256 / 8, y = 0, z = world.sideZ * 256 / 8 }
		end,
		GetGroundHeight = function()
			return 10
		end,
	}
	world.grid:Init()
	world.env = env
	world.game = {
		Frame = function()
			return world.frame
		end,
		-- as the framework: the last sample of GetTeamStatsHistory, nil without one
		GetTeamStats = function(_, teamID)
			local count = world.env.Spring.GetTeamStatsHistory(teamID)
			if not count or count < 1 then
				return nil
			end
			return world.env.Spring.GetTeamStatsHistory(teamID, count)[1]
		end,
		GetTeamID = function()
			return SgoTeam.TEAM
		end,
		SendToConsole = function(_, ...)
			world.lines[#world.lines + 1] = { ... }
		end,
		GiveOrder = function(_, unitID, cmd, params, options, method, timeout)
			if world.refuseOrders then -- the outbox refuses every order
				return false
			end
			local order = { unit = unitID, method = method, timeout = timeout }
			if method == "1-2" then --the same command to an array of units: an order for each
				for _, id in ipairs(unitID) do
					world.orders[#world.orders + 1] = {
						unit = id,
						method = method,
						commands = { cmd },
						params = { { table.unpack(params) } },
						options = { options },
						timeout = timeout,
					}
				end
				return true
			end
			if method == "2-1" then
				order.commands, order.params, order.options = {}, {}, {}
				for n = 1, #cmd do
					order.commands[n] = cmd[n]
					order.params[n] = type(params) == "table" and params[n] and { table.unpack(params[n]) } or nil
					order.options[n] = type(options) == "table" and options[n] or nil
				end
			else
				order.commands, order.params, order.options = { cmd }, { { table.unpack(params) } }, { options }
			end
			world.orders[#world.orders + 1] = order
			return true
		end,
	}
	world.ai = newAI(world)
	world.ai.game, world.ai.map = world.game, {}
	env.VFS.Include(ROOT .. "SGO/signals_am.lua") -- the real one, on world.owners
	local signalsam = newModule(world, "SignalsAM")
	signalsam:Init()
	signalsam.CLAIM = world.owners
	world.ai.signalsam = signalsam
	return world
end

-- what TacticTM says of the army without the military world (load): SgoTeam.loadMilitary takes it away
local function armyFakes(world)
	return {
		armyWhy = function() -- order 88: who sends a unit where the army goes, for the black box
			return "place"
		end,
		-- order 64: the push for the commander (TacticTM:PushAdvantage): world.pushAdvantage { spot, ahead }, nil out of
		-- a push
		PushAdvantage = function()
			local PUSH = world.pushAdvantage
			if PUSH then
				return PUSH[1], PUSH[2]
			end
			return nil, false
		end,
		roadStart = function(_, _, baseX, baseZ) -- order 124: the roads start from the base
			return baseX, baseZ
		end,
	}
end

-- PlacesGM, BuildingsTM, EconomyTM, PlacementTM, ManagementTM, NanosTM, ForecastTM, TacticTM, StaticTM, BuildersTM, CommanderTM and LabsTM, with their Init done on the world as it is. The opening is
-- over at once unless world.opening is true
function SgoTeam.load(world)
	local env = world.env
	env.VFS.Include(ROOT .. "SGO/lots_gm.lua") -- its functions on a unit; world.ai.lotsgm is the fake until loadLabs
	env.VFS.Include(ROOT .. "SGO/places_gm.lua")
	local placesgm = newModule(world, "PlacesGM")
	world.ai.placesgm = placesgm
	placesgm:Init()
	env.VFS.Include(ROOT .. "SGO/buildings_tm.lua")
	env.VFS.Include(ROOT .. "SGO/economy_tm.lua")
	env.VFS.Include(ROOT .. "SGO/placement_tm.lua")
	env.VFS.Include(ROOT .. "SGO/management_tm.lua")
	env.VFS.Include(ROOT .. "SGO/nanos_tm.lua")
	env.VFS.Include(ROOT .. "SGO/forecast_tm.lua")
	env.VFS.Include(ROOT .. "SGO/tactic_tm.lua")
	env.VFS.Include(ROOT .. "SGO/labs_tm.lua") -- with the fake lotsgm: no lab, no purpose until loadLabs
	env.VFS.Include(ROOT .. "SGO/military_tm.lua") -- the rez adds its option to LabsTM before its Init
	env.VFS.Include(ROOT .. "SGO/static_tm.lua")
	env.VFS.Include(ROOT .. "SGO/builders_tm.lua")
	env.VFS.Include(ROOT .. "SGO/commander_tm.lua")
	env.VFS.Include(ROOT .. "SGO/builders_b.lua")
	env.VFS.Include(ROOT .. "SGO/commander_b.lua")
	env.VFS.Include(ROOT .. "SGO/nanos_b.lua")
	for _, className in ipairs({
		"BuildingsTM",
		"EconomyTM",
		"PlacementTM",
		"ManagementTM",
		"NanosTM",
		"ForecastTM",
		"TacticTM",
		"StaticTM",
		"BuildersTM",
		"CommanderTM",
		"LabsTM",
	}) do
		local module = newModule(world, className)
		world.ai[module:internalName()] = module
		module:Init()
	end
	for name, fake in pairs(armyFakes(world)) do
		world.ai.tactictm[name] = fake
	end
	-- no armed tower to choose until loadLabs, or a byCost of the spec: the builders do their other jobs
	world.ai.statictm.byCost = function()
		return {}
	end
	if not world.opening then
		world.ai.managementtm.OPENING.over = true
		world.ai.managementtm.LookOpening = function() end -- the worlds of the specs have no lab: it would be open again
	end
	return world.ai.buildingstm, world.ai.builderstm
end

-- LotsGM and LabsTM, with their Init done on the world as it is (after load, that reads labs_tm.lua: read again, the class
-- would be without the option of the rez)
function SgoTeam.loadLabs(world)
	local env = world.env
	env.VFS.Include(ROOT .. "SGO/lots_gm.lua")
	env.VFS.Include(ROOT .. "SGO/labs_b.lua")
	for _, className in ipairs({ "LotsGM", "LabsTM" }) do
		local module = newModule(world, className)
		world.ai[module:internalName()] = module
		module:Init()
	end
	world.ai.statictm.byCost = nil -- the one of StaticTM
	return world.ai.labstm
end

-- LotsGM, RaiderTM, MilitaryTM, AirTM and ScoutTM, with their Init done on the world as it is (after load); the modules that MilitaryTM asks are the
-- fakes the spec puts in world.ai
function SgoTeam.loadMilitary(world)
	local env = world.env
	env.VFS.Include(ROOT .. "SGO/lots_gm.lua")
	env.VFS.Include(ROOT .. "SGO/raider_tm.lua")
	env.VFS.Include(ROOT .. "SGO/military_tm.lua")
	env.VFS.Include(ROOT .. "SGO/air_tm.lua")
	env.VFS.Include(ROOT .. "SGO/scout_tm.lua")
	env.VFS.Include(ROOT .. "SGO/military_b.lua")
	env.VFS.Include(ROOT .. "SGO/air_b.lua")
	env.VFS.Include(ROOT .. "SGO/scout_b.lua")
	env.VFS.Include(ROOT .. "SGO/raider_b.lua")
	env.MilitaryB.ROLES = { env.AirB, env.ScoutB, env.RaiderB } -- as behaviours.lua
	-- what the military reads of the enemies (SGO 3, task 3.4): the methods of EnemyAM on the fake, on the world
	env.VFS.Include(ROOT .. "SGO/enemy_am.lua")
	local enemyam = world.ai.enemyam
	borrow(enemyam, env.EnemyAM, {
		"military",
		"DeadWorth",
		"Where",
		"Harm",
		"Alive",
		"Health",
		"InSight",
		"Antiair",
	})
	enemyam.game = world.game
	enemyam:military()
	-- the specs change the enemies at any time, without the events of EnemyAM: read again at every call
	enemyam.InSight = function(self)
		self.sightFrame = -1
		return env.EnemyAM.InSight(self)
	end
	enemyam.Antiair = function(self, forLine)
		self.antiairFrame = -1
		return env.EnemyAM.Antiair(self, forLine)
	end
	for name in pairs(armyFakes(world)) do
		world.ai.tactictm[name] = nil
	end
	for _, className in ipairs({ "LotsGM", "RaiderTM", "MilitaryTM", "AirTM", "ScoutTM" }) do
		local module = newModule(world, className)
		world.ai[module:internalName()] = module
		module:Init()
	end
	return world.ai.militarytm
end

-- ZonesGM, with the zones ZONES (by id: x, z, METALS, the places of their spots in world.spots; kind land unless given)
-- and the chokes CHOKES (by id: x, z, a, b, its two zones); zoneAt(x, z) the zone there, the zone of a cell at its middle
function SgoTeam.zones(world, ZONES, CHOKES, zoneAt)
	for id, ZONE in ipairs(ZONES) do
		ZONE.id, ZONE.kind = id, ZONE.kind or "land"
		ZONE.METALS = ZONE.METALS or {}
	end
	for id, CHOKE in ipairs(CHOKES) do
		CHOKE.id = id
	end
	world.ai.zonesgm = {
		ZoneAt = function(_, x, z)
			return zoneAt(x, z)
		end,
		CellZone = function(_, i)
			local POS = world.grid.CELLS[i].POS
			return zoneAt(POS.x, POS.z)
		end,
		ZoneOf = function(self, x, z) -- as ZonesGM: of the cell on an obstacle
			local zone = zoneAt(x, z)
			local i = zone == 0 and world.grid:RawPosToIndex(x, z)
			return i and self:CellZone(i) or zone
		end,
		Zone = function(_, id)
			return ZONES[id]
		end,
		Zones = function(_, kind)
			local LIST = {}
			for _, ZONE in ipairs(ZONES) do
				if not kind or ZONE.kind == kind then
					LIST[#LIST + 1] = ZONE
				end
			end
			return LIST
		end,
		Chokes = function()
			return CHOKES
		end,
	}
end

-- a point of ControlAM of ours at x, z, a group unless fields say else, with fields.spots metal spots there (3
-- without) in world.ai.mapgm.METALS
function SgoTeam.point(world, x, z, fields)
	local METALS = world.ai.mapgm.METALS
	for _ = 1, fields and fields.spots or 3 do
		METALS[#METALS + 1] = { x = x, y = 10, z = z }
	end
	local POINT = {
		kind = "group",
		POS = { x = x, z = z },
		INDEX = world.grid:RawPosToIndex(x, z),
		threat = 0,
		territory = "ours",
		COUNT = { ours = 1 },
	}
	for field, value in pairs(fields or {}) do
		if field ~= "spots" then
			POINT[field] = value
		end
	end
	world.points[#world.points + 1] = POINT
	return POINT
end

-- a unit of the team, or of teamId: in the middle of the cell i, or at x, z
function SgoTeam.place(world, unitID, name, i, x, z, teamId)
	local POS = world.grid.CELLS[i].POS
	world.units[unitID] = { name = name, team = teamId or SgoTeam.TEAM, x = x or POS.x, z = z or POS.z }
	return world.units[unitID]
end

-- the builder in flight on its card, from where it is now (as BuildersTM:leave), or back (yes false, as FleeEnd)
function SgoTeam.fled(world, unitID, yes)
	local unit, alliesam = world.units[unitID], world.ai.alliesam
	if yes then
		alliesam:SetFled(unit.team, unitID, world.ids[unit.name], unit.x, unit.z, world.frame)
	else
		alliesam:FledOver(unitID)
	end
end

-- the unit as the framework gives it in the events
function SgoTeam.engineUnit(world, unitID)
	local Spring = world.env.Spring
	return {
		ID = function()
			return unitID
		end,
		Type = function()
			local defID = Spring.GetUnitDefID(unitID)
			return defID and {
				ID = function()
					return defID
				end,
			}
		end,
		Team = function()
			return Spring.GetUnitTeam(unitID)
		end,
		AllyTeam = function()
			return Spring.GetUnitAllyTeam(unitID)
		end,
		GetRawPos = function()
			return Spring.GetUnitPosition(unitID)
		end,
		Name = function()
			return world.units[unitID].name
		end,
		IsBeingBuilt = function()
			return Spring.GetUnitIsBeingBuilt(unitID)
		end,
	}
end

-- a BuildersB, CommanderB on a commander (or className) on the unit, with its Init done, as BehaviourFactory makes it
function SgoTeam.behaviour(world, unitID, className)
	local engineUnit = SgoTeam.engineUnit(world, unitID)
	local UNIT = world.ai.armygm.UNITS[engineUnit:Name()]
	className = className or (UNIT and UNIT.category == "commander" and "CommanderB" or "BuildersB")
	local behaviour = world.env[className]()
	behaviour:SetAI(world.ai)
	behaviour:SetUnit({
		engineID = unitID,
		Internal = function()
			return engineUnit
		end,
	})
	behaviour.game = world.game
	behaviour:Init()
	return behaviour
end

-- the behaviour of a unit as the framework makes it when the unit comes (UnitCreated), with its OwnerBuilt at once if
-- the unit is finished (UnitBuilt: a unit given, or there before the AI)
function SgoTeam.arrived(world, unitID, className)
	local behaviour = SgoTeam.behaviour(world, unitID, className)
	if not world.units[unitID].beingBuilt then
		behaviour:OwnerBuilt()
	end
	return behaviour
end

-- the events as the framework gives them to the team modules
function SgoTeam.created(world, unitID, builderID)
	local unit = world.units[unitID]
	local engineUnit = SgoTeam.engineUnit(world, unitID)
	for _, name in ipairs(TEAM_MODULES) do
		local module = world.ai[name]
		if module and module.UnitCreated then -- as the framework: only the modules that want the event (not the fakes)
			module:UnitCreated(engineUnit, world.ids[unit.name], unit.team, builderID)
		end
	end
end

function SgoTeam.finished(world, unitID)
	local unit = world.units[unitID]
	unit.beingBuilt = nil
	local engineUnit = SgoTeam.engineUnit(world, unitID)
	for _, name in ipairs(TEAM_MODULES) do
		local module = world.ai[name]
		-- only the modules with their own: the one of AIBase asks more of a unit than engineUnit has
		if module and module.UnitBuilt and module.UnitBuilt ~= world.env.AIBase.UnitBuilt then
			module:UnitBuilt(engineUnit, world.ids[unit.name], unit.team)
		end
	end
end

-- the unit, now of its team in world.units, was of oldTeam: UnitGiven to the modules that redefine it, else what
-- AIBase:UnitGiven calls (UnitCreated, then UnitBuilt if it is finished)
function SgoTeam.given(world, unitID, oldTeam)
	local unit = world.units[unitID]
	unit.given = true -- as AlliesAM marks its card
	local engineUnit = SgoTeam.engineUnit(world, unitID)
	local AIBase = world.env.AIBase
	for _, name in ipairs(TEAM_MODULES) do
		local module = world.ai[name]
		if module and module.UnitGiven and module.UnitGiven ~= AIBase.UnitGiven then
			module:UnitGiven(engineUnit, world.ids[unit.name], unit.team, oldTeam)
		elseif module then -- the fakes want no event
			if module.UnitCreated then
				module:UnitCreated(engineUnit, world.ids[unit.name], unit.team)
			end
			if not unit.beingBuilt and module.UnitBuilt and module.UnitBuilt ~= AIBase.UnitBuilt then
				module:UnitBuilt(engineUnit, world.ids[unit.name], unit.team)
			end
		end
	end
end

-- the last marker given to the builder (BuildersB:Mark) reaches the end of its queue: true, false if none was given
function SgoTeam.markerArrived(world, unitID)
	for n = #world.orders, 1, -1 do
		local order = world.orders[n]
		if order.unit == unitID and order.commands[2] == SgoTeam.CMD.WAIT then
			world.units[unitID].mark = order.params[2][1]
			return true
		end
	end
	return false
end

-- the death, as AlliesAM has it before the team modules: out of the lists, its card dead
function SgoTeam.dead(world, unitID)
	local engineUnit = SgoTeam.engineUnit(world, unitID)
	world.units[unitID].dead = true
	for _, name in ipairs(TEAM_MODULES) do
		local module = world.ai[name]
		if module and module.UnitDead then -- as the framework: only the modules that want the event (not the fakes)
			module:UnitDead(engineUnit)
		end
	end
	world.units[unitID] = nil
end

-- the middle of the base of the team in SgoTeam.military: its start, with no buildings: the hold point
SgoTeam.BASE_X, SgoTeam.BASE_Z = 384, 384

-- the army in a state (TacticTM:State): a phase, or back, on the line and behind it
function SgoTeam.armyIs(tactictm, state)
	tactictm.phase, tactictm.behind = state == "back" and "line" or state, state == "back"
end

-- MilitaryTM on the fake world, with the modules of the ally team that it asks made up, and the helpers of its specs:
-- M.world, M.militarytm, M.raidertm, M.airtm, M.scouttm, and the functions below
function SgoTeam.military()
	local M = {}
	local world = SgoTeam.new({})
	M.world = world
	function M.cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	-- a blob as EnemyAM makes it: the metal of what it holds that hits the layer G (as armpw), and where: against a
	-- squad the estimate is its metal over threat
	function M.newBlob(id, x, z, threat)
		return {
			id = id,
			metal = threat,
			radius = 0,
			POS = { x = x, z = z },
			VELOCITY = { x = 0, z = 0 },
			KNOWN = {
				count = 1,
				armed = threat,
				unarmed = 0,
				THREAT = { G = threat, A = 0, S = 0, W = 0 },
				RANGE = { G = 0, A = 0, S = 0, W = 0 },
			},
			GUESS = { count = 0, metal = 0, THREAT = { G = 0, A = 0, S = 0, W = 0 } },
		}
	end

	SgoTeam.load(world)
	-- the modules of the ally team that MilitaryTM asks
	world.blobs, world.points, world.ages = { STATIC = {}, G = {}, A = {}, S = {} }, {}, {}
	world.env.VFS.Include(ROOT .. "SGO/enemy_am.lua")
	-- the blobs of the world, on the fake EnemyAM that is there; and its own methods for the speed and the meeting point.
	local enemyam = world.ai.enemyam
	enemyam.ai, enemyam.Speed = world.ai, world.env.EnemyAM.Speed
	enemyam.MeetPoint, enemyam.ClosestOf = world.env.EnemyAM.MeetPoint, world.env.EnemyAM.ClosestOf
	function enemyam:HitsOurs(BLOB) -- BLOB.hitsOurs, written by the spec
		return BLOB.hitsOurs == true
	end
	function enemyam:Blobs(kind)
		return world.blobs[kind]
	end
	function enemyam:BlobByID(id)
		for _, list in pairs(world.blobs) do
			for _, BLOB in ipairs(list) do
				if BLOB.id == id then
					return BLOB
				end
			end
		end
	end
	function enemyam:BlobAt(kind, i) -- a blob holds the cell of its centre
		for _, BLOB in ipairs(world.blobs[kind]) do
			if world.grid:RawPosToIndex(BLOB.POS.x, BLOB.POS.z) == i then
				return BLOB
			end
		end
	end
	world.ai.controlam = withPlaces(world, world.ai, {
		VERSION = { G = 0 },
		Points = function()
			return world.points
		end,
		IsHostile = function()
			return false
		end,
		TerritoryAt = function(_, _, i) -- world.territory: cell -> its state, neutral if none
			return world.territory and world.territory[i] or "neutral"
		end,
		-- order 83: the territory of ControlAM (control_quota.lua): world.lanes (cell -> LaneCode, 1 if none),
		-- world.held (cell -> false if not held), world.territoryCells (cells, border)
		LaneCode = function(_, _, i)
			return world.lanes and world.lanes[i] or 1
		end,
		Held = function(_, i)
			return not (world.held and world.held[i] == false)
		end,
		TerritoryCells = function()
			local CELLS = world.territoryCells or { 0, 0 }
			return CELLS[1], CELLS[2]
		end,
		-- world.quotas: team -> { mex, area, allyMex, allyArea }, 0 if none
		Quotas = function(_, team)
			local Q = world.quotas and world.quotas[team] or { 0, 0, 0, 0 }
			return Q[1], Q[2], Q[3], Q[4]
		end,
		Alliances = function()
			return world.alliances or 2
		end,
		EnemyAhead = function(_, x, z) -- the line of the enemy (control_line.lua): world.enemyAhead(x, z), nil with no line
			return world.enemyAhead and world.enemyAhead(x, z)
		end,
	})
	world.ai.scoutedam = withCovered(world, {
		Age = function(_, i)
			return world.ages[i] or 100
		end,
		SeenAge = function(_, i)
			return world.ages[i] or 100
		end,
		Seen = function(_, i) -- order 67: every cell was seen, but the ones of world.unseen
			return not (world.unseen and world.unseen[i])
		end,
		InSight = function(_, i) -- the cells of world.sight
			return world.sight ~= nil and world.sight[i] == true
		end,
		-- in our sight now: seen 0 frames ago (world.ages), or world.covered
		Known = function(_, i)
			return (world.ages[i] or 100) <= 0 or world.covered ~= nil and world.covered[i] == true
		end,
		MeanAge = function() -- world.meanAge
			return world.meanAge or 5400
		end,
		ARRIVED = {}, -- cell -> the last frame a scout arrived there
		Arrived = function(SCOUTED, i)
			SCOUTED.ARRIVED[i] = world.frame
		end,
		Unscouted = function()
			return 0
		end,
		-- the part of the area reached that was seen: world.seen; without danger too (world.Cross: what it may cross)
		SeenShare = function()
			return world.seen or 0
		end,
		SafeSeenShare = function(_, _, _, _, Cross)
			world.Cross = Cross
			return world.seen or 0
		end,
	})
	world.ai.mapgm.TERRAIN = {
		DEPTH = {
			Get = function()
				return 0
			end,
		},
	}
	SgoTeam.loadLabs(world)
	local militarytm = SgoTeam.loadMilitary(world)
	local raidertm = world.ai.raidertm
	M.militarytm, M.raidertm = militarytm, raidertm
	M.airtm, M.scouttm = world.ai.airtm, world.ai.scouttm
	world.DEFS[world.ids.armtank].metalCost = 80
	for _, UNIT in ipairs(world.DEFS) do
		UNIT.LAYER = "G"
	end
	M.nextID = 100

	-- a unit that fights, out of its lab at x, z; with its MilitaryB
	function M.unit(name, x, z)
		local id = M.newID()
		SgoTeam.place(world, id, name, 1, x or 100, z or 100)
		local behaviour = SgoTeam.arrived(world, id, "MilitaryB")
		return behaviour
	end

	-- n units of armpw (54 metal each), together at 100, 100
	function M.army(n, name)
		local list = {}
		for k = 1, n do
			list[k] = M.unit(name or "armpw")
		end
		return list
	end

	function M.ordersOf(command)
		local list = {}
		for _, order in ipairs(world.orders) do
			if order.commands[1] == command then
				list[#list + 1] = order
			end
		end
		return list
	end

	function M.turn(frames)
		world.frame = world.frame + (frames or 11)
		raidertm:Update()
		militarytm:Plan()
		militarytm:React()
		M.airtm:Update()
		M.scouttm:Update()
	end

	-- the unit is of the group of raiders, as if it came out of its lab under the quota
	function M.guard(behaviour)
		setmetatable(behaviour, world.env.RaiderB)
		behaviour.guard = true
		table.insert(raidertm.GUARDS, behaviour)
	end

	-- the turn of RaiderTM up to the posts of its units, then the posts of the army
	function M.lookPosts(frame)
		local _, _, fronts = world.ai.tactictm:Line()
		world.ai.tactictm:leakLook(frame)
		raidertm:guardLook(fronts, frame)
		raidertm:lend(fronts)
		militarytm:lookPosts()
	end

	-- the FIGHT orders to x, z
	function M.fightsTo(x, z)
		local count = 0
		for _, order in ipairs(M.ordersOf(SgoTeam.CMD.FIGHT)) do
			count = count + ((order.params[1][1] == x and order.params[1][3] == z) and 1 or 0)
		end
		return count
	end

	function M.moveTo(list, x, z, from, to)
		for n = from or 1, to or #list do
			world.units[list[n].id].x, world.units[list[n].id].z = x, z
		end
	end

	function M.idle(list, from, to)
		for n = from or 1, to or #list do
			list[n]:OwnerIdle()
		end
	end

	-- the units at the base, idle there: their squad has arrived, and picks again at its next turn
	function M.atBase(list)
		M.moveTo(list, SgoTeam.BASE_X, SgoTeam.BASE_Z)
		M.idle(list)
	end

	-- a point of ours with the threat on it
	function M.point(x, z, threat, territory)
		local POINT = { POS = { x = x, z = z }, threat = threat, territory = territory or "ours" }
		world.points[#world.points + 1] = POINT
		return POINT
	end

	function M.squadOf(behaviour)
		return behaviour.squad
	end

	function M.lines(pattern)
		local found = {}
		for _, line in ipairs(world.echoes) do
			if string.find(line, pattern) then
				found[#found + 1] = line
			end
		end
		return found
	end

	-- how many units the squad has
	function M.membersOf(SQUAD)
		return #SQUAD.MEMBERS
	end

	-- an enemy unit at x, z, that comes into the sight of the ally team
	function M.seen(unitID, name, x, z, allyTeam)
		SgoTeam.place(world, unitID, name, 1, x, z, SgoTeam.ENEMY_TEAM)
		M.scouttm:UnitEnteredLos(unitID, SgoTeam.ENEMY_TEAM, allyTeam or SgoTeam.ALLY, world.ids[name])
	end

	function M.nextTurn() -- the squads may have an order again
		militarytm.turns = militarytm.turns + 1
	end

	function M.newID() -- the ID of a new unit of ours
		M.nextID = M.nextID + 1
		return M.nextID
	end

	-- the target of a push as TacticTM:targetOf makes it, a free spot k at x, z (its cell)
	function M.spotTarget(k, x, z)
		local T = { SPOTS = { k }, GEOS = {}, spotCount = 1, geoCount = 0, breach = 0, choke = 0 }
		T.kind, T.i, T.x, T.z, T.vote, T.targetRatio = "mex", world.grid:RawPosToIndex(x, z), x, z, 1, 2
		local POS = world.grid.CELLS[T.i].POS
		T.centreX, T.centreZ, T.goX, T.goZ = POS.x, POS.z, x, z
		return T
	end
	return M
end

return SgoTeam
