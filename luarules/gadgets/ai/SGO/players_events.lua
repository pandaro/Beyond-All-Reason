shard_include("toolbox")
shard_include("debug_gm")

--the lines [SGO event] of the players (T63a), methods of Players (players.lua): a line for every new thing that a team has
--or shows. Nothing of it is kept but while the lines are on (Shows), and no choice reads it: switched on in the middle of
--a game, they tell what comes from then on

--TEMPORARY, all the numbers. A building that shoots by itself or by order and costs more metal is a big project
local BIG_PROJECT_METAL = 3000 --@tune 1500 6000
--a fusion (unitgroup energy, level 2 or more) that makes this much energy or more is advanced: the fusions make 750 to
--1200, the advanced ones 3000 or more
local ADVANCED_FUSION_ENERGY = 2000 --@tune 1000 4000
--the energy of the first tier; every tier after it doubles: 500, 1000, 2000, 4000... (the user, 9 December 2026).
--Under it a player is in tier 0, and is not compared with the others
local ENERGY_FIRST = 500 --@tune 250 1000
--a test game switches the lines [SGO event] on (DebugGM.LINES.event) with the mod option sgo_event_lines = 1 in the
--[MODOPTIONS] of its start script
local MOD_OPTIONS = Spring.GetModOptions and Spring.GetModOptions() or {}
local EVENT_OPTION = tostring(MOD_OPTIONS.sgo_event_lines) == "1"
--TEMPORARY: the metal of the buildings of the economy seen and alive in a zone of ZonesGM that makes a concentration of
--the enemy economy, and how much it grows for another event
local ECO_CLUSTER_METAL = 1500 --@tune 750 3000
local ECO_CLUSTER_GROWTH = 1.5 --@tune 1.1 3

local ECO_CATEGORIES = { mex = true, geo = true, converter = true, wind = true, tidal = true, solar = true } ---@type table<string, boolean>
ECO_CATEGORIES.fusion, ECO_CATEGORIES.estor, ECO_CATEGORIES.mstor = true, true, true
local LAB_STATES = { deduced = 1, started = 2, finished = 3 } ---@type table<string, integer>

local spEcho = Spring.Echo
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt

---@class EventFacts: PlayerFacts what the lines tell of a type of unit
---@field CLASSES string[] T2, T3, mine, cloak, stealth, armedAir, bomber, ship, sub, antiair
---@field bigProject string? nuke, antinuke, lrpc, tower or experimental
---@field eco string? fusion, afusion, aconverter or mex2
---@field ecoBuilding boolean a building of the economy: its metal is in the concentrations
---@field energy number what it makes, a building
---@field tracked boolean every unit of the type is followed until it dies

---@class PlayerLab
---@field kind string
---@field level integer
---@field state string deduced, started or finished: the most that is known
---@field alive integer the labs of this key that are known and alive

---@class PlayerShown what the lines told of a team
---@field team integer
---@field LABS table<string, PlayerLab> key -> lab
---@field CLASSES table<string, integer> class -> the frame it was first seen
---@field bigProjects integer known and alive
---@field BIG table<string, integer> big project kind -> known and alive
---@field ECO table<string, integer> eco kind -> known and alive
---@field ECO_FIRST table<string, integer> eco kind -> the frame of the first
---@field energy number made by the buildings finished and alive: all of them of an ally, the ones seen of an enemy
---@field energyTier integer 0 under ENERGY_FIRST, then one more every time the energy doubles
---@field HITS table<integer, boolean> unit def ID -> true, it hit us unknown (EnemyAM)

local function classesOf(UNIT, level)
	local CLASSES = {}
	local function add(yes, class)
		if yes then
			CLASSES[#CLASSES + 1] = class
		end
	end
	add(level == 2, "T2")
	add(level >= 3, "T3")
	add(UNIT.category == "mine", "mine")
	add(UNIT.canCloak and UNIT.category ~= "commander", "cloak")
	add(UNIT.stealth and UNIT.category ~= "mine", "stealth")
	local mobile = not UNIT.isImmobile --a tidal or a torpedo launcher has the mtype of a sub
	add(mobile and UNIT.mtype == "air" and UNIT.maxRange > 0, "armedAir")
	add(mobile and UNIT.category == "bomber", "bomber")
	add(mobile and UNIT.mtype == "shp", "ship")
	add(mobile and UNIT.mtype == "sub", "sub")
	add(UNIT.mtype ~= "air" and UNIT.RANGE.A > 0, "antiair") --a plane that shoots planes is armedAir
	return CLASSES
end

--from the fields of ArmyGM, not from the names: the silos (unitgroup nuke) and the interceptors anywhere, the long range
--plasma cannons (customParams islrpc), the buildings that shoot and cost more than BIG_PROJECT_METAL (the T1 and T2
--turrets cost less, the rapid fire cannons and the like more), the armed units of level 3
local function bigProjectOf(UNIT, level)
	if UNIT.category == "nuke" then
		return "nuke"
	elseif UNIT.antiNuke then
		return "antinuke"
	elseif UNIT.isLRPC then
		return "lrpc"
	elseif UNIT.isImmobile and (UNIT.maxRange > 0 or UNIT.strikeRange > 0) and UNIT.metalCost > BIG_PROJECT_METAL then
		return "tower"
	elseif not UNIT.isImmobile and level >= 3 and UNIT.maxRange > 0 then
		return "experimental"
	end
end

local function ecoOf(UNIT, level)
	if level < 2 then
		return nil
	elseif UNIT.category == "fusion" then
		return UNIT.energyMake >= ADVANCED_FUSION_ENERGY and "afusion" or "fusion"
	elseif UNIT.category == "converter" then
		return "aconverter"
	elseif UNIT.category == "mex" then
		return "mex2"
	end
end

local function energyOf(UNIT) --of a building, finished: the wind at its mean; tidalGenerator multiplies the tides
	if not UNIT.isImmobile then
		return 0
	end
	local energy = UNIT.energyMake or 0
	if (UNIT.windGenerator or 0) > 0 then
		energy = energy + math.min(UNIT.windGenerator, ((Game.windMin or 0) + (Game.windMax or 0)) / 2)
	end
	if (UNIT.tidalGenerator or 0) > 0 then
		energy = energy + UNIT.tidalGenerator * (Game.tidal or 0)
	end
	return energy
end

function Players.TierOf(energy) --0 under ENERGY_FIRST, 1 up to twice it, 2 up to four times...
	local tier, bound = 0, ENERGY_FIRST
	while energy >= bound do
		tier, bound = tier + 1, bound * 2
	end
	return tier
end

function Players:initEvents(TEAMS)
	self.SHOWN = {} ---@type table<integer, PlayerShown>
	for _, teamId in ipairs(TEAMS) do
		self.SHOWN[teamId] = {
			team = teamId,
			LABS = {},
			CLASSES = {},
			bigProjects = 0,
			BIG = {},
			ECO = {},
			ECO_FIRST = {},
			energy = 0,
			energyTier = 0,
			HITS = {},
		}
	end
	self.TRACKED = {} ---@type table<integer, table?> unit ID -> { team, UNIT, FACTS, finished, x, z }
	self.GIVEN = {} ---@type table<integer, true?> unit ID -> it came from another team (unitArrived)
	self.DEDUCED = nil ---@type table<integer, table|false>? of the enemies (deducedOf)
	--zone of ZonesGM -> { zone, metal, x, z of the middle by the metal, told: the metal at its last event }
	self.ZONE_ECO = {} ---@type table<integer, table?>
end

function Players.Shows() --the lines are on
	return DebugGM.LINES.event or EVENT_OPTION
end

---@return EventFacts|false
function Players:eventFacts(defId) --the ones of factsOf and what the lines tell
	local FACTS = self:factsOf(defId) ---@type EventFacts|false
	if FACTS and not FACTS.CLASSES then
		local UNIT, level = self.ai.armygm.DEFS[defId], FACTS.level
		FACTS.CLASSES, FACTS.energy = classesOf(UNIT, level), energyOf(UNIT)
		FACTS.bigProject, FACTS.eco = bigProjectOf(UNIT, level), ecoOf(UNIT, level)
		FACTS.ecoBuilding = UNIT.isImmobile and ECO_CATEGORIES[UNIT.category] == true
		FACTS.tracked = FACTS.LAB ~= nil
			or FACTS.bigProject ~= nil
			or FACTS.eco ~= nil
			or FACTS.ecoBuilding
			or FACTS.energy > 0
	end
	return FACTS
end

local function dataText(DATA) --the data of an event in a line: key=value, in the order of the keys
	local KEYS = {}
	for key in pairs(DATA) do
		KEYS[#KEYS + 1] = key
	end
	table.sort(KEYS)
	for n, key in ipairs(KEYS) do
		local value = DATA[key]
		KEYS[n] = key .. "=" .. (type(value) == "number" and string.format("%.4g", value) or tostring(value))
	end
	return table.concat(KEYS, " ")
end

--kind: lab, tier, class, bigProject, eco, energyTier, ecoCluster, unknownHit
function Players:AddEvent(team, kind, DATA)
	local text = "[SGO event] %s team %d ally=%d frame=%d %s"
	spEcho(string.format(text, kind, team, self.ai.allyId, self.game:Frame(), dataText(DATA)))
end

-- what AlliesAM and EnemyAM tell: each does nothing with the lines off

--a unit of an ally is there, before its type is counted (seeDef); given: from another team, and then finished or not
function Players:showOwn(unitID, defId, team, UNIT_CARD)
	local FACTS = Players.Shows() and self:eventFacts(defId)
	if not FACTS then
		return
	end
	local x, z ---@type number?, number?
	if UNIT_CARD and UNIT_CARD.UNIT.isImmobile then --the place of a building from its card
		x, z = UNIT_CARD.x, UNIT_CARD.z
	else
		local unitX, _, unitZ = spGetUnitPosition(unitID)
		x, z = unitX, unitZ
	end
	self:showDef(team, defId, FACTS, nil, x, z)
	if FACTS.tracked and not self.TRACKED[unitID] then --a unit given is there as it came: finished, or not
		local given = UNIT_CARD ~= nil and UNIT_CARD.given
		local verb, built = given and "given" or "placed", given and UNIT_CARD.finished
		self:unitStarted(unitID, team, FACTS, defId, verb, built, x, z)
	end
end

--an enemy is in the los, before its type is counted (seeDef)
function Players:showEnemy(unitID, defId, team)
	local FACTS = Players.Shows() and self:eventFacts(defId)
	if not FACTS then
		return
	end
	local x, _, z = spGetUnitPosition(unitID)
	self:showDef(team, defId, FACTS, self:labOfUnit(unitID, defId), x, z)
	local built = not spGetUnitIsBeingBuilt(unitID)
	if not FACTS.tracked then
		return
	elseif not self.TRACKED[unitID] then
		self:unitStarted(unitID, team, FACTS, defId, "seen", built, x, z)
	elseif built then
		self:unitFinished(unitID)
	end
end

--an enemy that we did not know hit us, before its type is counted (seeDef), once for every type of unit of a team: its type
--says its level; hit, x, z: the team of the unit hit and where it is
function Players:showHit(unitID, defId, team, hit, x, z)
	local HITS = self.SHOWN[team].HITS
	if not Players.Shows() or HITS[defId] then
		return
	end
	HITS[defId] = true
	local FACTS, UNIT = self:eventFacts(defId), self.ai.armygm.DEFS[defId] ---@type EventFacts|false, table?
	local name = UNIT and UNIT.name or "?"
	self:AddEvent(team, "unknownHit", { name = name, level = FACTS and FACTS.level or 0, hit = hit, x = x, z = z })
	if FACTS then
		self:showDef(team, defId, FACTS, self:labOfUnit(unitID, defId), x, z)
	end
end

--a unit created for an enemy team: one that is already finished after the start came from another team (given, shared,
--captured: the loader tells UnitGiven as UnitCreated), not from a lab. Forgotten with the unit (forgetGiven)
function Players:unitArrived(unitID)
	if Players.Shows() and self.game:Frame() > 0 and spGetUnitIsBeingBuilt(unitID) == false then
		self.GIVEN[unitID] = true
	end
end

function Players:forgetGiven(unitID)
	self.GIVEN[unitID] = nil
end

--the LAB that made the unit, of an enemy, if its type says one (deducedOf) and a lab of its team made it: not if it came from
--another team (unitArrived), nor if it was resurrected (the rules param resurrected of unit_resurrected.lua and of the
--zombies, seen in the los). nil if none
function Players:labOfUnit(unitID, defId)
	if self.GIVEN[unitID] or spGetUnitRulesParam(unitID, "resurrected") ~= nil then
		return nil
	end
	return self:deducedOf()[defId] or nil
end

--unit def ID -> the LAB of the factories that make it, false if they are of more than one kind or level: a unit seen
--says that such a lab is there. From the buildOptions of every factory of ArmyGM (BUILDS), at the first question
function Players:deducedOf()
	local DEDUCED = self.DEDUCED
	if DEDUCED then
		return DEDUCED
	end
	DEDUCED = {}
	self.DEDUCED = DEDUCED
	local UNITS = self.ai.armygm.UNITS
	for defId, UNIT in pairs(self.ai.armygm.DEFS) do
		local FACTS = UNIT.isFactory and self:factsOf(defId)
		local LAB = FACTS and FACTS.LAB
		for _, name in ipairs(LAB and UNIT.BUILDS or {}) do
			local BUILT = UNITS[name]
			if BUILT and not BUILT.isImmobile then
				local OTHER = DEDUCED[BUILT.defId]
				DEDUCED[BUILT.defId] = (OTHER == nil or OTHER and OTHER.key == LAB.key) and LAB or false
			end
		end
	end
	return DEDUCED
end

--what a type of unit says, the first time a team has it, or with a lab not known yet. LAB: the one that made the unit, of
--an enemy; x, z: where the unit is, or what it hit, if known
function Players:showDef(team, defId, FACTS, LAB, x, z)
	local CARD, SHOWN, UNIT = self.PLAYERS[team], self.SHOWN[team], self.ai.armygm.DEFS[defId]
	if CARD.DEFS[defId] and not (LAB and not SHOWN.LABS[LAB.key]) then
		return
	end
	if FACTS.level > CARD.level then
		self:AddEvent(team, "tier", { level = FACTS.level, name = UNIT.name })
	end
	for _, class in ipairs(FACTS.CLASSES) do
		if not SHOWN.CLASSES[class] then
			SHOWN.CLASSES[class] = self.game:Frame()
			self:AddEvent(team, "class", { class = class, name = UNIT.name, x = x, z = z })
		end
	end
	--a unit of another side was resurrected or taken: no lab of its side is there
	local otherSide = CARD.side and UNIT.side and UNIT.side ~= CARD.side
	if LAB and not otherSide and not SHOWN.LABS[LAB.key] then
		SHOWN.LABS[LAB.key] = { kind = LAB.kind, level = LAB.level, state = "deduced", alive = 0 }
		self:AddEvent(team, "lab", { kind = LAB.kind, level = LAB.level, state = "deduced", name = UNIT.name })
	end
end

-- a unit that is followed: labs, big projects, economy

function Players:labState(CARD, LAB, state) --an event when it says more than what was known
	local KNOWN = CARD.LABS[LAB.key]
	if not KNOWN then
		KNOWN = { kind = LAB.kind, level = LAB.level, state = state, alive = 0 }
		CARD.LABS[LAB.key] = KNOWN
	elseif LAB_STATES[state] > LAB_STATES[KNOWN.state] then
		KNOWN.state = state
	end
	self:AddEvent(CARD.team, "lab", { kind = LAB.kind, level = LAB.level, state = state })
end

--a unit of a team followed from now: verb is placed or given (an ally) or seen (an enemy); built, it is finished already
function Players:unitStarted(unitID, team, FACTS, defId, verb, built, x, z)
	local CARD, UNIT = self.SHOWN[team], self.ai.armygm.DEFS[defId]
	local TRACK = { team = team, UNIT = UNIT, FACTS = FACTS, finished = false, x = x, z = z }
	self.TRACKED[unitID] = TRACK
	if FACTS.LAB then
		CARD.LABS[FACTS.LAB.key] = CARD.LABS[FACTS.LAB.key]
			or { kind = FACTS.LAB.kind, level = FACTS.LAB.level, state = "started", alive = 0 }
		CARD.LABS[FACTS.LAB.key].alive = CARD.LABS[FACTS.LAB.key].alive + 1
		if not built then
			self:labState(CARD, FACTS.LAB, "started")
		end
	end
	if FACTS.bigProject then
		CARD.bigProjects = CARD.bigProjects + 1
		CARD.BIG[FACTS.bigProject] = (CARD.BIG[FACTS.bigProject] or 0) + 1
		self:AddEvent(
			CARD.team,
			"bigProject",
			{ kind = FACTS.bigProject, name = UNIT.name, state = verb, x = x, z = z }
		)
	end
	if FACTS.eco then
		CARD.ECO[FACTS.eco] = (CARD.ECO[FACTS.eco] or 0) + 1
		if not CARD.ECO_FIRST[FACTS.eco] then
			CARD.ECO_FIRST[FACTS.eco] = self.game:Frame()
			self:AddEvent(CARD.team, "eco", { eco = FACTS.eco, name = UNIT.name, state = verb })
		end
	end
	self:addEco(TRACK, UNIT.metalCost)
	if built then
		self:unitFinished(unitID)
	end
end

function Players:unitFinished(unitID) --once
	local TRACK = Players.Shows() and self.TRACKED[unitID]
	if not TRACK or TRACK.finished then
		return
	end
	TRACK.finished = true
	local CARD, FACTS = self.SHOWN[TRACK.team], TRACK.FACTS
	if FACTS.LAB then
		self:labState(CARD, FACTS.LAB, "finished")
	end
	if FACTS.energy > 0 then
		self:addEnergy(CARD, FACTS.energy)
	end
	if FACTS.bigProject then
		self:AddEvent(
			CARD.team,
			"bigProject",
			{ kind = FACTS.bigProject, name = TRACK.UNIT.name, state = "finished", x = TRACK.x, z = TRACK.z }
		)
	end
end

function Players:unitGone(unitID)
	local TRACK = self.TRACKED[unitID]
	if not TRACK then
		return
	end
	self.TRACKED[unitID] = nil
	if not Players.Shows() then
		return
	end
	local CARD, FACTS = self.SHOWN[TRACK.team], TRACK.FACTS
	if FACTS.LAB then
		CARD.LABS[FACTS.LAB.key].alive = CARD.LABS[FACTS.LAB.key].alive - 1
	end
	if FACTS.bigProject then
		CARD.bigProjects = CARD.bigProjects - 1
		CARD.BIG[FACTS.bigProject] = CARD.BIG[FACTS.bigProject] - 1
	end
	if FACTS.eco then
		CARD.ECO[FACTS.eco] = CARD.ECO[FACTS.eco] - 1
	end
	if TRACK.finished and FACTS.energy > 0 then
		self:addEnergy(CARD, -FACTS.energy)
	end
	self:addEco(TRACK, -TRACK.UNIT.metalCost)
end

-- the tiers of energy: of the buildings, so that an ally and an enemy are compared alike and the wind and the stalls do
-- not make the tiers flicker. The bounds are absolute and double: a tier depends on the player alone, and it changes only
-- when a building finishes or dies, by the whole energy of the building, so it needs no margin against flicker

function Players:addEnergy(CARD, energy)
	CARD.energy = math.max(0, CARD.energy + energy)
	local tier = Players.TierOf(CARD.energy)
	if tier ~= CARD.energyTier then
		CARD.energyTier = tier
		self:AddEvent(CARD.team, "energyTier", { tier = tier, energy = CARD.energy })
	end
end

function Players:zoneOf(x, z) --of ZonesGM, of its cell on an obstacle; 0 if none
	local zonesgm = self.ai.zonesgm
	if not zonesgm or not x then
		return 0
	end
	local zone = zonesgm:ZoneAt(x, z)
	if zone == 0 then
		local i = self.ai.gridgm:RawPosToIndex(x, z)
		zone = i and zonesgm:CellZone(i) or 0
	end
	return zone
end

--the metal of a building of the economy of the enemy, to its zone: an event for a new concentration or one grown
function Players:addEco(TRACK, metal)
	if not TRACK.FACTS.ecoBuilding or not self.ENEMY_TEAMS then
		return
	end
	TRACK.zone = TRACK.zone or self:zoneOf(TRACK.x, TRACK.z)
	if TRACK.zone == 0 then
		return
	end
	local ECO = self.ZONE_ECO[TRACK.zone]
		or { zone = TRACK.zone, metal = 0, x = 0, z = 0, told = 0, sumX = 0, sumZ = 0 }
	self.ZONE_ECO[TRACK.zone] = ECO
	ECO.metal = math.max(0, ECO.metal + metal)
	ECO.sumX, ECO.sumZ = ECO.sumX + metal * TRACK.x, ECO.sumZ + metal * TRACK.z
	if ECO.metal > 0 then
		ECO.x, ECO.z = ECO.sumX / ECO.metal, ECO.sumZ / ECO.metal
	else
		ECO.sumX, ECO.sumZ = 0, 0
	end
	if ECO.metal < ECO_CLUSTER_METAL then
		ECO.told = 0
	elseif ECO.told == 0 or ECO.metal >= ECO.told * ECO_CLUSTER_GROWTH then
		local state = ECO.told == 0 and "new" or "grown"
		ECO.told = ECO.metal
		self:AddEvent(
			TRACK.team,
			"ecoCluster",
			{ zone = ECO.zone, metal = ECO.metal, x = ECO.x, z = ECO.z, state = state }
		)
	end
end
