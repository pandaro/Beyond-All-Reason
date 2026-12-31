shard_include("toolbox")
shard_include("army_exceptions")
shard_include("unit_roles")

local WeaponInfo = VFS.Include("common/weapons.lua")

ArmyGM = class(Module)

local SCAV_SUFFIX = "_scav" --the scavenger copy of a unit
local SIDES = { --start of the name -> side, the first that matches
	{ "armscavengerboss", "scav" },
	{ "scav", "scav" },
	{ "raptor", "raptor" },
	{ "arm", "arm" },
	{ "cor", "cor" },
	{ "leg", "leg" },
	{ "babyleg", "leg" },
	{ "leegmech", "leg" },
}
local OFFICIAL = { arm = true, cor = true, leg = true } --the sides of a normal game
local MTYPES = { --part of the name of the movement class -> mtype, the first that matches
	{ "epicsubmarine", "sub" },
	{ "epicship", "shp" },
	{ "epic", "amp" }, --the other epic classes walk at any depth
	{ "tbot", "spider" }, --the all terrain bots, TBOT3 and HTBOT6
	{ "abot", "amp" },
	{ "commanderbot", "amp" },
	{ "vbot", "amp" },
	{ "atank", "amp" },
	{ "uboat", "sub" },
	{ "hover", "hov" },
	{ "boat", "shp" },
	{ "tank", "veh" },
	{ "bot", "bot" },
}
local LAYERS = Toolbox.THREAT_LAYERS ---@type string[]
local SURFACE_TARGETS = { "surface", "notsub", "notair", "notship", "empable" } --a weapon for one of these hits the surface
local AFLOAT_TARGETS = { "surface", "notsub", "notair", "nothover", "empable" } --and for one of these what floats
local MIN_DAMAGE = 1 --the weapons that only spawn, aim or scan do 1 or less
--of the units that UnitRoles does not know: a raider is fast and cheap among the army of its level and network
local RAIDER_SPEED = 1.2 --@tune 1 1.5 speed over the median of the army of its level and mtype from which a unit is fast
local RAIDER_COST = 1 --@tune 0.6 1.5 metal over the median of the army of its level and mtype up to which a unit is cheap
--TEMPORARY (order 110, pandaro): over the range of the popup towers of level 2 (730); the artillery of level 1 has 710
local ARTILLERY_RANGE = 750 --elmos on the ground over which a unit of the army that does not fire straight is artillery

function ArmyGM:Name()
	return "ArmyGM"
end

function ArmyGM:internalName()
	return "armygm"
end

function ArmyGM:Scope()
	return "global"
end

function ArmyGM:Init()
	self:units()
	self:builds()
	self:classify()
	self:living()
	self:threats()
	self:raiders()
	self:features()
end

-- UNITS

function ArmyGM:units() --what we know of every unit, by name and by unit def ID
	self.UNITS = {} ---@type table<string, table>
	self.DEFS = {} ---@type table<integer, table>
	for defId = 1, #UnitDefs do
		local UNIT = self:newUnit(defId, UnitDefs[defId])
		self.UNITS[UNIT.name] = UNIT
		self.DEFS[defId] = UNIT
	end
end

--the explosion at its death (T81, the targets of the bombers): its damage (the default one), its radius and how much of
--the damage is left at the edge (edgeEffectiveness); 0 without one
local function deathBoom(UNIT, unitDef)
	local name = unitDef.deathExplosion
	local weaponDef = name and WeaponDefNames and WeaponDefNames[name] ---@type table?
	local DAMAGES = weaponDef and weaponDef.damages
	UNIT.boomDamage = DAMAGES and DAMAGES[0] or 0
	UNIT.boomRadius = weaponDef and weaponDef.damageAreaOfEffect or 0
	UNIT.boomEdge = weaponDef and weaponDef.edgeEffectiveness or 0
end

function ArmyGM:newUnit(defId, unitDef)
	local UNIT = {}
	UNIT.name = unitDef.name
	UNIT.defId = defId
	UNIT.side = self:sideOf(unitDef.name)
	UNIT.official = self:isOfficial(unitDef.name) --the others are never a threat
	local PARAMS = unitDef.customParams --the engine makes a new table every time: read it once
	self:body(UNIT, unitDef, PARAMS)
	self:movement(UNIT, unitDef)
	self:builder(UNIT, unitDef)
	self:economy(UNIT, unitDef, PARAMS)
	self:sensors(UNIT, unitDef)
	self:weapons(UNIT, unitDef)
	deathBoom(UNIT, unitDef)
	self:exceptions(UNIT)
	return UNIT
end

local function startsWith(name, start)
	return string.sub(name, 1, #start) == start
end

local function isScavCopy(name)
	return string.sub(name, -#SCAV_SUFFIX) == SCAV_SUFFIX
end

local function copiedName(name) --of the unit that a scavenger copy copies, or the name itself
	if isScavCopy(name) then
		return string.sub(name, 1, -#SCAV_SUFFIX - 1)
	end
	return name
end

function ArmyGM:exceptions(UNIT) --the fields that the data of a unit gets wrong, for its scavenger copy too
	for field, value in pairs(ArmyExceptions[copiedName(UNIT.name)] or {}) do
		UNIT[field] = value
	end
end

function ArmyGM:sideOf(name) --arm, cor, leg, raptor, scav or unknown
	if isScavCopy(name) then
		return "scav"
	end
	for _, SIDE in ipairs(SIDES) do
		if startsWith(name, SIDE[1]) then
			return SIDE[2]
		end
	end
	return "unknown"
end

function ArmyGM:isOfficial(name) --of arm, cor or leg, or a scavenger copy of one of them
	return OFFICIAL[self:sideOf(copiedName(name))] == true
end

function ArmyGM:body(UNIT, unitDef, PARAMS)
	UNIT.techLevel = tonumber(PARAMS.techlevel) or 1 --1, 1.5, 2, 3, 4
	UNIT.unitGroup = PARAMS.unitgroup --builder, weapon, aa, energy, metal... nil if BAR gives none
	UNIT.metalCost = unitDef.metalCost
	UNIT.energyCost = unitDef.energyCost
	UNIT.hp = unitDef.health
	UNIT.xsize = unitDef.xsize --the footprint, in squares of 8 elmos
	UNIT.radius = unitDef.radius or (unitDef.xsize or 2) * 4 --elmos (the arc of a push, military_escort.lua)
	UNIT.zsize = unitDef.zsize
	UNIT.isImmobile = unitDef.isImmobile --UnitDef.isImmobile of the engine, same meaning: nano turrets, mines and walls too
	UNIT.canCloak = unitDef.canCloak
	UNIT.stealth = unitDef.stealth --not seen by radars
	UNIT.isTransport = unitDef.isTransport
	UNIT.isLRPC = PARAMS.islrpc ~= nil --long range plasma cannon
	UNIT.drone = PARAMS.drone ~= nil --it lives by its carrier; the assist drones by ArmyExceptions
end

function ArmyGM:movement(UNIT, unitDef)
	UNIT.speed = unitDef.speed
	UNIT.mclass = unitDef.moveDef.name --nil for buildings and aircraft
	UNIT.minWaterDepth = unitDef.minWaterDepth --where it can be built, or can go
	UNIT.needsWater = unitDef.minWaterDepth >= 0 --far below 0 if it can stay on land
	UNIT.mtype = self:mtypeOf(UNIT, unitDef)
	UNIT.floats = false --on the ground, and the weapons that hit the ships hit it in the water: only ArmyExceptions says
	UNIT.LAYER = self:layerOf(UNIT, unitDef)
end

function ArmyGM:mtypeOf(UNIT, unitDef) --veh, bot, amp, spider, hov, shp, sub or air
	if unitDef.canFly then
		return "air"
	elseif UNIT.isImmobile then
		return UNIT.needsWater and "sub" or "veh"
	end
	for _, MTYPE in ipairs(MTYPES) do
		if UNIT.mclass and string.find(UNIT.mclass, MTYPE[1], 1, true) then
			return MTYPE[2]
		end
	end
	return "veh"
end

function ArmyGM:layerOf(UNIT, unitDef) --G surface, A air, S submerged, X surface on land and submerged in deep water
	local CATEGORIES = unitDef.modCategories
	if UNIT.mtype == "air" then
		return "A"
	elseif CATEGORIES.canbeuw then
		return "X"
	elseif CATEGORIES.underwater then
		return "S"
	end
	return "G"
end

function ArmyGM:builder(UNIT, unitDef)
	UNIT.isBuilder = unitDef.isBuilder
	UNIT.buildSpeed = unitDef.buildSpeed
	UNIT.buildDistance = unitDef.buildDistance --elmos
	UNIT.canAssist = unitDef.canAssist
	UNIT.canResurrect = unitDef.canResurrect
	UNIT.BUILDS = {} --the names of what it builds
	for _, defId in ipairs(unitDef.buildOptions) do
		UNIT.BUILDS[#UNIT.BUILDS + 1] = UnitDefs[defId].name
	end
	UNIT.isFactory = UNIT.isImmobile and unitDef.isFactory and #UNIT.BUILDS > 0
end

function ArmyGM:economy(UNIT, unitDef, PARAMS)
	UNIT.extractsMetal = unitDef.extractsMetal
	UNIT.needGeo = unitDef.needGeo
	UNIT.energyMake = unitDef.energyMake + math.max(0, -unitDef.energyUpkeep) --a solar has a negative upkeep
	UNIT.windGenerator = unitDef.windGenerator --the most energy from the wind
	UNIT.tidalGenerator = unitDef.tidalGenerator --times the tides of the map
	UNIT.energyStorage = unitDef.energyStorage
	UNIT.metalStorage = unitDef.metalStorage
	UNIT.energyConv = tonumber(PARAMS.energyconv_capacity) or 0 --the energy turned in metal
end

function ArmyGM:sensors(UNIT, unitDef)
	UNIT.sightDistance = unitDef.sightDistance
	UNIT.radarDistance = unitDef.radarDistance
	UNIT.sonarDistance = unitDef.sonarDistance
	UNIT.radarDistanceJam = unitDef.radarDistanceJam
	UNIT.seismicDistance = unitDef.seismicDistance
end

-- weapons

local function hitsAir(targets)
	return targets.vtol and not targets.notair and not targets.surface
end

local function hitsSubmerged(weaponDef, targets)
	return weaponDef.waterWeapon and (targets.notair or targets.nothover or targets.underwater)
end

local function isFor(targets, LIST)
	for _, target in ipairs(LIST) do
		if targets[target] then
			return true
		end
	end
	return false
end

local function hitsSurface(weaponDef, targets)
	return weaponDef.type ~= "TorpedoLauncher" and not hitsAir(targets) and isFor(targets, SURFACE_TARGETS)
end

local function hitsAfloat(targets) --the torpedoes too, not the depth charges: those only hit what can be submerged
	return not hitsAir(targets) and isFor(targets, AFLOAT_TARGETS)
end

local function hits(layer, weaponDef, targets) --does this weapon shoot by choice at this layer?
	if layer == "A" then
		return hitsAir(targets)
	elseif layer == "S" then
		return hitsSubmerged(weaponDef, targets)
	elseif layer == "W" then
		return hitsAfloat(targets)
	end
	return hitsSurface(weaponDef, targets)
end

local function damageAt(layer, weaponDef, PARAMS) --of a shot, with a second of the fire or acid it leaves
	local armorTypes = Game.armorTypes
	local armor = layer == "A" and armorTypes.vtol or layer == "S" and armorTypes.subs or armorTypes.default
	return (weaponDef.damages[armor] or 0) + (tonumber(PARAMS.area_onhit_damage) or 0)
end

--at point blank, with the firing cycle of BAR: the salvo, the frames of a beam, the sweeps
local function dpsOf(damage, weaponDef)
	if weaponDef.paralyzer then
		return 0
	end
	local _, dps = WeaponInfo.GetDamagePerSecond(weaponDef, damage)
	return dps
end

local function perMetal(UNIT) --what a metal of the unit buys: dps of every layer and hp; 0 for what costs no metal
	local metal = UNIT.metalCost > 0 and UNIT.metalCost or math.huge
	UNIT.DPS_METAL = {}
	for _, layer in ipairs(LAYERS) do
		UNIT.DPS_METAL[layer] = UNIT.DPS[layer] / metal
	end
	UNIT.hpMetal = UNIT.hp / metal
end

function ArmyGM:weapons(UNIT, unitDef)
	UNIT.RANGE = { G = 0, A = 0, S = 0, W = 0 } --of the weapons that shoot by themselves
	UNIT.arcRange = 0 --on the ground, of the ones that do not fire straight (arcs)
	UNIT.DPS = { G = 0, A = 0, S = 0, W = 0 } --without paralyzers
	UNIT.paralyzer = false --some weapon that shoots by itself paralyzes
	UNIT.strikeRange = 0 --of the weapons that shoot only by order: nuke, tactical missile, dgun
	UNIT.strikeDamage = 0
	--the dgun (order 52, CommanderTM:dgunTarget): of the weapon fired by order (manualFire) of the longest range, its range,
	--its radius (damageAreaOfEffect: half the areaofeffect of the unit, so half the width of its strip) and the energy of
	--a shot, and its number among the weapons of the unit, from 1; 0 without one
	UNIT.dgunRange, UNIT.dgunHalf, UNIT.dgunCost = 0, 0, 0
	UNIT.dgunWeapon = 0
	UNIT.antiNuke = false
	UNIT.shieldRadius = 0
	UNIT.carries = false --it launches drones or units
	local SETS = {} --the weapons of a unit that changes weapons: layer -> number of the set -> dps
	--the same, of a plane: the damage of a pass, each weapon its salvo once. A bomber turns back long after it reloads
	local PASS_SETS = unitDef.canFly and {} or nil ---@type table?
	for number, weapon in ipairs(unitDef.weapons) do
		self:weapon(UNIT, weapon, WeaponDefs[weapon.weaponDef], SETS, number, PASS_SETS)
	end
	for _, layer in ipairs(LAYERS) do
		UNIT.DPS[layer] = self:dpsOfSets(SETS[layer])
	end
	--what it does to us, the higher of its dps and of a pass: on the land or the water, the layer it hurts the most, and in
	--the air (order 148, pandaro: EnemyAM:Harm)
	local function harmAt(layer)
		return math.max(UNIT.DPS[layer], self:dpsOfSets(PASS_SETS and PASS_SETS[layer]))
	end
	UNIT.harm, UNIT.airHarm = math.max(harmAt("G"), harmAt("S"), harmAt("W")), harmAt("A")
	UNIT.maxRange = math.max(UNIT.RANGE.G, UNIT.RANGE.A, UNIT.RANGE.S, UNIT.RANGE.W)
	perMetal(UNIT)
end

function ArmyGM:weapon(UNIT, weapon, weaponDef, SETS, number, PASS_SETS)
	local PARAMS = weaponDef.customParams
	local set = tonumber(PARAMS.weapons_group) or 0 --0 always on, less never, more only when the unit chooses that set
	if PARAMS.carried_unit then
		UNIT.carries = true
	end
	if weaponDef.shieldRadius > 0 then
		UNIT.shieldRadius = math.max(UNIT.shieldRadius, weaponDef.shieldRadius)
	elseif weaponDef.interceptor > 0 then
		UNIT.antiNuke = true
	elseif PARAMS.bogus or set < 0 then
		return
	elseif weaponDef.manualFire or weaponDef.targetable > 0 then
		if weaponDef.manualFire and weaponDef.range > UNIT.dgunRange then
			UNIT.dgunRange, UNIT.dgunHalf = weaponDef.range, weaponDef.damageAreaOfEffect
			UNIT.dgunCost, UNIT.dgunWeapon = weaponDef.energyCost, number
		end
		UNIT.strikeRange = math.max(UNIT.strikeRange, weaponDef.range)
		UNIT.strikeDamage = math.max(UNIT.strikeDamage, damageAt("G", weaponDef, PARAMS))
	else
		self:armament(UNIT, weapon, weaponDef, PARAMS, set, SETS, PASS_SETS)
	end
end

--the weapon does not fire straight: a rocket that goes up first, a missile that flies on an arc, a shell; not a beam, a
--laser, nor a shell that hurts only what it touches (impactOnly: the bullet of armsnipe is a Cannon too)
local function arcs(weaponDef)
	return weaponDef.type == "StarburstLauncher"
		or weaponDef.type == "MissileLauncher" and weaponDef.trajectoryHeight > 0
		or weaponDef.type == "Cannon" and not weaponDef.impactOnly
end

local function addTo(SETS, layer, set, amount)
	SETS[layer] = SETS[layer] or {}
	SETS[layer][set] = (SETS[layer][set] or 0) + amount
end

function ArmyGM:armament(UNIT, weapon, weaponDef, PARAMS, set, SETS, PASS_SETS) --a weapon that shoots by itself
	local targets = weapon.onlyTargets or {}
	for _, layer in ipairs(LAYERS) do
		local damage = hits(layer, weaponDef, targets) and damageAt(layer, weaponDef, PARAMS) or 0
		if damage > MIN_DAMAGE then
			UNIT.RANGE[layer] = math.max(UNIT.RANGE[layer], weaponDef.range)
			if layer == "G" and arcs(weaponDef) then
				UNIT.arcRange = math.max(UNIT.arcRange, weaponDef.range)
			end
			UNIT.paralyzer = UNIT.paralyzer or weaponDef.paralyzer
			addTo(SETS, layer, set, dpsOf(damage, weaponDef))
			if PASS_SETS and not weaponDef.paralyzer then
				local shots = WeaponInfo.GetFiringCycle(weaponDef)
				addTo(PASS_SETS, layer, set, damage * shots)
			end
		end
	end
end

function ArmyGM:dpsOfSets(SET) --the weapons always on, and the best of the sets
	local best = 0
	for set, dps in pairs(SET or {}) do
		if set > 0 then
			best = math.max(best, dps)
		end
	end
	return (SET and SET[0] or 0) + best
end

-- what a unit knows only when all the units are there

function ArmyGM:builds() --the factories among what every mobile builder builds
	for _, UNIT in ipairs(self.DEFS) do
		UNIT.FACTORIES = {}
		for _, name in ipairs(UNIT.BUILDS) do
			local BUILT = self.UNITS[name]
			if BUILT and BUILT.isFactory and not UNIT.isImmobile then
				UNIT.FACTORIES[#UNIT.FACTORIES + 1] = name
			end
		end
	end
end

-- the category of a unit: the first test that passes

local function isObject(UNIT, PARAMS, CATEGORIES) --things that nobody fights or builds
	return CATEGORIES.object
		or PARAMS.decoration
		or PARAMS.iscritter
		or PARAMS.iseffigy
		or startsWith(UNIT.name, "loot")
end

local function anyCategory(UNIT, PARAMS, unitDef) --nil if it is none of these; a drone also by ArmyExceptions
	if isObject(UNIT, PARAMS, unitDef.modCategories) then
		return "object"
	elseif PARAMS.iscommander then
		return "commander"
	elseif PARAMS.isdecoycommander then
		return "decoy"
	elseif UNIT.drone then
		return "drone"
	end
end

local function economyCategory(UNIT, PARAMS) --buildings that make, turn or keep metal and energy
	if UNIT.extractsMetal > 0 then
		return "mex"
	elseif UNIT.needGeo then
		return "geo"
	elseif UNIT.energyConv > 0 then
		return "converter"
	elseif UNIT.windGenerator > 0 then
		return "wind"
	elseif UNIT.tidalGenerator > 0 then
		return "tidal"
	elseif PARAMS.solar then
		return "solar"
	elseif UNIT.unitGroup == "energy" and UNIT.energyMake > 0 then
		return "fusion"
	elseif UNIT.unitGroup == "energy" and UNIT.energyStorage > 0 then
		return "estor"
	elseif UNIT.unitGroup == "metal" and UNIT.metalStorage > 0 then
		return "mstor"
	end
end

local function strategicCategory(UNIT) --buildings that shoot across the map, or stop what does
	if UNIT.unitGroup == "nuke" then
		return "nuke"
	elseif UNIT.antiNuke then
		return "antinuke"
	elseif UNIT.isLRPC then
		return "lrpc"
	elseif UNIT.strikeDamage > MIN_DAMAGE then
		return "tactical"
	elseif UNIT.strikeRange > 0 then
		return "juno"
	elseif UNIT.shieldRadius > 0 then
		return "shield"
	end
end

local function sensorCategory(UNIT, unitDef) --unarmed, buildings and mobiles
	if unitDef.targfac then
		return "targeting" --less radar wobble
	elseif UNIT.seismicDistance > 0 then
		return "intrusion"
	elseif UNIT.radarDistanceJam > 0 then
		return "jammer"
	elseif UNIT.radarDistance > 0 then
		return "radar"
	elseif UNIT.sonarDistance > 0 then
		return "sonar"
	end
end

local function buildingCategory(UNIT, PARAMS)
	if UNIT.isFactory then
		return "factory"
	elseif PARAMS.mine then
		return "mine"
	elseif PARAMS.objectify then
		return "wall"
	elseif UNIT.isBuilder and UNIT.extractsMetal == 0 then
		return "nano"
	end
end

local function weaponCategory(UNIT) --armed buildings
	if UNIT.maxRange > 0 then
		return "turret"
	elseif UNIT.carries then
		return "hive" --its weapons are its drones
	end
end

local function builderCategory(UNIT) --mobile
	local armed = UNIT.maxRange > 0
	if UNIT.canResurrect and #UNIT.BUILDS == 0 and not armed then
		return "rez"
	elseif UNIT.isBuilder and #UNIT.FACTORIES > 0 then
		return "con"
	elseif UNIT.isBuilder and #UNIT.BUILDS > 0 then
		return "engineer" --it builds, but no factories
	elseif UNIT.isBuilder and UNIT.canCloak and not armed then
		return "spy"
	end
end

local function supportCategory(UNIT, unitDef) --mobile
	if UNIT.antiNuke then
		return "antinuke"
	elseif UNIT.unitGroup == "nuke" then
		return "nuke"
	elseif UNIT.isTransport then
		return "transport"
	elseif UNIT.unitGroup == "explo" or unitDef.canKamikaze then
		return "crawler" --it explodes
	elseif UNIT.carries and UNIT.RANGE.G == 0 then
		return "carrier"
	end
end

local function isOnly(UNIT, layer) --it shoots only at this layer: W goes with G or with S
	return UNIT.RANGE[layer] > 0 and UNIT.RANGE.G + UNIT.RANGE.A + UNIT.RANGE.S == UNIT.RANGE[layer]
end

local function airCategory(UNIT, PARAMS, unitDef)
	if PARAMS.fighter or isOnly(UNIT, "A") then
		return "fighter"
	elseif isOnly(UNIT, "S") then
		return "torpedoer" --bombers and gunships with torpedoes
	elseif unitDef.isBomberAirUnit or unitDef.isFighterAirUnit then
		return "bomber" --the planes that shoot while they pass are fighters for the engine
	elseif UNIT.maxRange > 0 then
		return "gunship"
	end
	return "airscout"
end

local function armedCategory(UNIT) --mobile, not air
	if isOnly(UNIT, "A") then
		return "antiair"
	elseif UNIT.mtype == "sub" and UNIT.maxRange > 0 then
		return "sub"
	elseif UNIT.maxRange > 0 then
		return "attack"
	end
end

function ArmyGM:categoryOf(UNIT, unitDef)
	local PARAMS = unitDef.customParams
	local category = anyCategory(UNIT, PARAMS, unitDef)
	if UNIT.isImmobile then
		category = category or buildingCategory(UNIT, PARAMS) or economyCategory(UNIT, PARAMS)
		category = category or strategicCategory(UNIT) or weaponCategory(UNIT)
	else
		category = category or builderCategory(UNIT) or supportCategory(UNIT, unitDef)
		category = category or UNIT.mtype == "air" and airCategory(UNIT, PARAMS, unitDef) or armedCategory(UNIT)
	end
	return category or sensorCategory(UNIT, unitDef) or "other"
end

function ArmyGM:classify() --the category, from the data
	for defId, UNIT in ipairs(self.DEFS) do
		UNIT.category = self:categoryOf(UNIT, UnitDefs[defId])
	end
end

--the types that keep a team alive (pandaro, 24 December; Players:lookDead): the mobile units, builders or army, and the
--labs. Not the things that nobody fights (object), nor the drones, that live by a carrier that may be a tower (hive),
--nor any other building: towers, extractors, nano turrets, walls, mines
--commanderMetal: of the cheapest commander, the one that a team starts with (Players:Base)
function ArmyGM:living()
	self.LIVING = {} ---@type integer[] unit def IDs
	self.commanderMetal = math.huge ---@type number
	for defId, UNIT in ipairs(self.DEFS) do
		local own = not UNIT.isImmobile and UNIT.category ~= "object" and UNIT.category ~= "drone"
		if UNIT.isFactory or own then
			self.LIVING[#self.LIVING + 1] = defId
		end
		if UNIT.category == "commander" then
			self.commanderMetal = math.min(self.commanderMetal, UNIT.metalCost)
		end
	end
end

-- threat

--a unit of the army of the ground (category attack, official) that shoots from afar (ARTILLERY_RANGE) and not straight;
--not a ship, nor one of level 3, that fights in front
local function isArtillery(UNIT)
	return UNIT.official
		and UNIT.category == "attack"
		and UNIT.mtype ~= "shp"
		and UNIT.techLevel < 3
		and UNIT.arcRange > ARTILLERY_RANGE
end

function ArmyGM:threats() --the threat of every unit, in metal, for every layer it shoots at
	for _, UNIT in ipairs(self.DEFS) do
		if not UNIT.official then
			self:disarm(UNIT)
		end
		local harmless = UNIT.isLRPC or UNIT.category == "object" --a gun that reaches everywhere says nothing of a place
		local threat = harmless and 0 or UNIT.metalCost
		UNIT.THREAT = {}
		for _, layer in ipairs(LAYERS) do
			UNIT.THREAT[layer] = UNIT.RANGE[layer] > 0 and threat or 0
		end
		UNIT.threat = UNIT.maxRange > 0 and threat or 0
		UNIT.artillery = isArtillery(UNIT)
		--where it fights, for the circle of a squad (MilitaryTM:Circle): the farthest of its range, its sight and its
		--radar; 0 unarmed (a radar on wheels), it counts for nothing. The range of an artillery is left out: it fires from
		--behind, and must not make the fight of the others wider (MilitaryTM.ArmyRange)
		local range = UNIT.artillery and 0 or UNIT.maxRange
		UNIT.engage = UNIT.maxRange > 0 and math.max(range, UNIT.sightDistance, UNIT.radarDistance) or 0
	end
end

function ArmyGM:disarm(UNIT) --raptors, meteors, test units...: no range, no threat. Their category needed their weapons
	for _, layer in ipairs(LAYERS) do
		UNIT.RANGE[layer] = 0
	end
	UNIT.maxRange = 0
end

-- raiders

local function median(LIST) --of the numbers, sorted here; 0 if none
	local count = #LIST
	if count == 0 then
		return 0
	end
	table.sort(LIST)
	local half = math.floor(count / 2)
	return count % 2 == 1 and LIST[half + 1] or (LIST[half] + LIST[half + 1]) / 2
end

local function armyGroup(UNIT) --the level and the network of a unit of the army of the ground, nil for the others
	if UNIT.official and UNIT.category == "attack" and UNIT.mtype ~= "air" then
		return math.floor(UNIT.techLevel) .. ":" .. UNIT.mtype
	end
	return nil
end

--the raiders (UNIT.raider): the units of the army of the ground (category attack, not of the air, official) that hit the
--ground, with speed RAIDER_SPEED times the median of the army of their level (1, 1.5 with 1, 2...) and mtype or more,
--and metal RAIDER_COST times its median or less. The scavenger copies are not in the medians. For a unit of UnitRoles
--its role says it, not the data
function ArmyGM:raiders()
	local SPEEDS, COSTS = {}, {} ---@type table<string, number[]>, table<string, number[]>
	for _, UNIT in ipairs(self.DEFS) do
		local group = armyGroup(UNIT)
		UNIT.raider = false
		if group and not isScavCopy(UNIT.name) then
			SPEEDS[group] = SPEEDS[group] or {}
			COSTS[group] = COSTS[group] or {}
			table.insert(SPEEDS[group], UNIT.speed)
			table.insert(COSTS[group], UNIT.metalCost)
		end
	end
	local SPEED, COST = {}, {} ---@type table<string, number>, table<string, number>
	for group, LIST in pairs(SPEEDS) do
		SPEED[group], COST[group] = median(LIST), median(COSTS[group])
	end
	for _, UNIT in ipairs(self.DEFS) do
		local group = armyGroup(UNIT)
		if group and SPEED[group] and UNIT.DPS.G > 0 then
			UNIT.raider = UNIT.speed >= RAIDER_SPEED * SPEED[group] and UNIT.metalCost <= RAIDER_COST * COST[group]
		end
		local ROLES = UnitRoles.UNITS[copiedName(UNIT.name)]
		if ROLES then
			UNIT.raider = ROLES.raider ~= nil
		end
	end
end

-- FEATURES

function ArmyGM:features() --the metal and the energy of every feature
	self.FEATURES = {} ---@type table<string, table>
	for _, featureDef in pairs(FeatureDefs) do
		local FEATURE = {}
		FEATURE.name = featureDef.name
		FEATURE.metal = featureDef.metal
		FEATURE.energy = featureDef.energy
		FEATURE.blocking = featureDef.blocking
		self.FEATURES[featureDef.name] = FEATURE
	end
end
