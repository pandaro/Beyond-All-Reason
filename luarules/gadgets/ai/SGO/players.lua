shard_include("toolbox")

--the part of EnemyAM and AlliesAM that knows the players (T63a, the user, 8-9 December 2026): a card for every team, and
--a list of events, one for every new thing, for StrategyAM. Not a module of its own: EnemyAM and AlliesAM are made from it
Players = class(Module)

--TEMPORARY, all the numbers. A building that shoots by itself or by order and costs more metal is a big project
local BIG_PROJECT_METAL = 3000
--a fusion (unitgroup energy, level 2 or more) that makes this much energy or more is advanced: the fusions make 750 to
--1200, the advanced ones 3000 or more
local ADVANCED_FUSION_ENERGY = 2000
--the bounds of the energy of a player over the mean of the others: tier 1 under the first, 5 over the last, 3 is even
local ENERGY_TIERS = { 0.5, 0.8, 1.25, 2 } ---@type number[]
local TIER_MARGIN = 0.05 --a tier changes only when the ratio passes a bound by this part: no flicker
local MAX_EVENTS = 256 --kept, the oldest go
--true: a line "[SGO event]" for every event, in the infolog
local EVENT_LINES = true ---@type boolean

Players.ENERGY_TIERS = ENERGY_TIERS
Players.MAX_EVENTS = MAX_EVENTS

--the kind of a lab from the movement of the units it makes (ArmyGM.mtypeOf)
local LAB_KINDS =
	{ bot = "bot", spider = "bot", veh = "vehicle", hov = "hover", air = "air", shp = "naval", sub = "naval" }
LAB_KINDS.amp = "amphibious"
local LAB_ORDER = { "bot", "vehicle", "hover", "air", "naval", "amphibious" } --of two kinds as many, the first
local ECO_CATEGORIES = { mex = true, geo = true, converter = true, wind = true, tidal = true, solar = true } ---@type table<string, boolean>
ECO_CATEGORIES.fusion, ECO_CATEGORIES.estor, ECO_CATEGORIES.mstor = true, true, true
local LAB_STATES = { deduced = 1, started = 2, finished = 3 } ---@type table<string, integer>

local spEcho = Spring.Echo

---@class PlayerFacts what a type of unit says of the player that has it
---@field level integer 1, 2 or 3
---@field LAB table? of a lab: key (kind and level, "bot1"), kind, level
---@field CLASSES string[] T2, T3, mine, cloak, stealth, armedAir, bomber, ship, sub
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

---@class PlayerCard what is known of a team
---@field team integer
---@field LABS table<string, PlayerLab> key -> lab
---@field level integer the highest seen
---@field CLASSES table<string, integer> class -> the frame it was first seen
---@field bigProjects integer known and alive
---@field ECO table<string, integer> eco kind -> known and alive
---@field ECO_FIRST table<string, integer> eco kind -> the frame of the first
---@field energy number made by the buildings finished and alive: all of them of an ally, the ones seen of an enemy
---@field energyKnown boolean energy was more than 0 once: the others are not compared
---@field income number? of an ally, exact, at its last count (AlliesAM)
---@field energyTier integer? 1 to 5, nil while it is not known
---@field ratio number? its energy over the mean of the others at the last tier
---@field DEFS table<integer, boolean> the unit def IDs already counted
---@field HITS table<integer, boolean> unit def ID -> true, it hit us unknown (EnemyAM)
---@field side string? arm, cor or leg, as the side of ArmyGM (EnemyAM)

---@class PlayerEvent
---@field seq integer from 1, one more for every event of the module
---@field frame integer
---@field team integer
---@field kind string lab, tier, class, bigProject, eco, energyTier, ecoCluster, unknownHit, bigDamage
---@field DATA table

local function labOf(UNIT, UNITS) --the LAB of a factory, nil if it makes nothing that moves
	local COUNT, kind, most = {}, nil, 0
	for _, name in ipairs(UNIT.BUILDS) do
		local BUILT = UNITS[name]
		local built = BUILT and not BUILT.isImmobile and LAB_KINDS[BUILT.mtype]
		if built then
			COUNT[built] = (COUNT[built] or 0) + 1
		end
	end
	for _, name in ipairs(LAB_ORDER) do
		if (COUNT[name] or 0) > most then
			kind, most = name, COUNT[name]
		end
	end
	if not kind then
		return nil
	end
	local level = math.min(3, math.max(1, math.floor(UNIT.techLevel or 1)))
	return { key = kind .. level, kind = kind, level = level }
end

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

---@return PlayerFacts?
function Players.Facts(UNIT, UNITS) --nil for an object
	if UNIT.category == "object" then
		return nil
	end
	local level = math.min(3, math.max(1, math.floor(UNIT.techLevel or 1)))
	local FACTS = { level = level, CLASSES = classesOf(UNIT, level), energy = energyOf(UNIT) }
	FACTS.LAB = UNIT.isFactory and labOf(UNIT, UNITS) or nil
	FACTS.bigProject = bigProjectOf(UNIT, level)
	FACTS.eco = ecoOf(UNIT, level)
	FACTS.ecoBuilding = UNIT.isImmobile and ECO_CATEGORIES[UNIT.category] == true
	FACTS.tracked = FACTS.LAB ~= nil
		or FACTS.bigProject ~= nil
		or FACTS.eco ~= nil
		or FACTS.ecoBuilding
		or FACTS.energy > 0
	return FACTS
end

function Players.TierOf(ratio) --1 to 5
	local tier = 1
	for _, bound in ipairs(ENERGY_TIERS) do
		if ratio >= bound then
			tier = tier + 1
		end
	end
	return tier
end

function Players.NextTier(old, ratio) --the old tier while the ratio is within TIER_MARGIN of it
	local low, high = Players.TierOf(ratio / (1 + TIER_MARGIN)), Players.TierOf(ratio * (1 + TIER_MARGIN))
	if old and old >= low and old <= high then
		return old
	end
	return Players.TierOf(ratio)
end

-- the common part of the modules, from their Init

function Players:initPlayers(TEAMS) --a card for every team
	self.PLAYERS = {} ---@type table<integer, PlayerCard>
	for _, teamId in ipairs(TEAMS) do
		self.PLAYERS[teamId] = {
			team = teamId,
			LABS = {},
			level = 1,
			CLASSES = {},
			bigProjects = 0,
			ECO = {},
			ECO_FIRST = {},
			energy = 0,
			energyKnown = false,
			DEFS = {},
			HITS = {},
		}
	end
	self.FACTS = {} ---@type table<integer, PlayerFacts|false> unit def ID -> its facts, once asked
	self.TRACKED = {} ---@type table<integer, table?> unit ID -> { team, UNIT, FACTS, finished, x, z }
	self.EVENTS = {} ---@type PlayerEvent[] a ring of MAX_EVENTS, by seq
	self.lastEvent = 0 ---@type integer the seq of the last event
	self.AFTER = {} ---@type PlayerEvent[] what Events gives, the same table every time
end

---@return PlayerFacts|false
function Players:factsOf(defId)
	local FACTS = self.FACTS[defId]
	if FACTS == nil then
		local UNIT = self.ai.armygm.DEFS[defId]
		FACTS = UNIT and Players.Facts(UNIT, self.ai.armygm.UNITS) or false
		self.FACTS[defId] = FACTS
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

function Players:AddEvent(team, kind, DATA) --DamageAM gives its events here too
	self.lastEvent = self.lastEvent + 1
	local frame = self.game:Frame()
	self.EVENTS[(self.lastEvent - 1) % MAX_EVENTS + 1] =
		{ seq = self.lastEvent, frame = frame, team = team, kind = kind, DATA = DATA }
	if EVENT_LINES then
		spEcho(
			string.format(
				"[SGO event] %s team %d ally=%d frame=%d %s",
				kind,
				team,
				self.ai.allyId,
				frame,
				dataText(DATA)
			)
		)
	end
end

--the events with a seq over from, oldest first, and the seq of the last one. CAUTION: the same list every time, do not
--keep it; the ones older than MAX_EVENTS are gone
---@return PlayerEvent[], integer
function Players:Events(from)
	local AFTER = self.AFTER
	for n = #AFTER, 1, -1 do
		AFTER[n] = nil
	end
	for seq = math.max(from + 1, self.lastEvent - MAX_EVENTS + 1, 1), self.lastEvent do
		AFTER[#AFTER + 1] = self.EVENTS[(seq - 1) % MAX_EVENTS + 1]
	end
	return AFTER, self.lastEvent
end

---@return PlayerCard?
function Players:Player(team) --read only
	return self.PLAYERS[team]
end

function Players:EnergyTier(team) --tier and ratio, nil while not known
	local CARD = self.PLAYERS[team] ---@type PlayerCard?
	if CARD then
		return CARD.energyTier, CARD.ratio
	end
end

-- what a type of unit says, the first time a team has it

function Players:seeDef(CARD, defId, FACTS, DEDUCED) --DEDUCED: the LAB that makes it, of an enemy
	CARD.DEFS[defId] = true
	local frame = self.game:Frame()
	if FACTS.level > CARD.level then
		CARD.level = FACTS.level
		self:AddEvent(CARD.team, "tier", { level = FACTS.level, name = self.ai.armygm.DEFS[defId].name })
	end
	for _, class in ipairs(FACTS.CLASSES) do
		if not CARD.CLASSES[class] then
			CARD.CLASSES[class] = frame
			self:AddEvent(CARD.team, "class", { class = class, name = self.ai.armygm.DEFS[defId].name })
		end
	end
	local UNIT = self.ai.armygm.DEFS[defId] ---@type table
	--a unit of another side was resurrected or taken: no lab of its side is there
	local otherSide = CARD.side and UNIT.side and UNIT.side ~= CARD.side
	if DEDUCED and not otherSide and not CARD.LABS[DEDUCED.key] then
		CARD.LABS[DEDUCED.key] = { kind = DEDUCED.kind, level = DEDUCED.level, state = "deduced", alive = 0 }
		self:AddEvent(
			CARD.team,
			"lab",
			{ kind = DEDUCED.kind, level = DEDUCED.level, state = "deduced", name = UNIT.name }
		)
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

--a unit of a team followed from now: verb is placed (an ally) or seen (an enemy); built, it is finished already
function Players:unitStarted(unitID, CARD, UNIT, FACTS, verb, built, x, z)
	local TRACK = { team = CARD.team, UNIT = UNIT, FACTS = FACTS, finished = false, x = x, z = z }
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
	self:started(TRACK)
	if built then
		self:unitFinished(unitID)
	end
end

function Players:unitFinished(unitID) --once
	local TRACK = self.TRACKED[unitID]
	if not TRACK or TRACK.finished then
		return
	end
	TRACK.finished = true
	local CARD, FACTS = self.PLAYERS[TRACK.team], TRACK.FACTS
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
	self:finished(TRACK)
end

function Players:unitGone(unitID)
	local TRACK = self.TRACKED[unitID]
	if not TRACK then
		return
	end
	self.TRACKED[unitID] = nil
	local CARD, FACTS = self.PLAYERS[TRACK.team], TRACK.FACTS
	if FACTS.LAB then
		CARD.LABS[FACTS.LAB.key].alive = CARD.LABS[FACTS.LAB.key].alive - 1
	end
	if FACTS.bigProject then
		CARD.bigProjects = CARD.bigProjects - 1
	end
	if FACTS.eco then
		CARD.ECO[FACTS.eco] = CARD.ECO[FACTS.eco] - 1
	end
	if TRACK.finished and FACTS.energy > 0 then
		self:addEnergy(CARD, -FACTS.energy)
	end
	self:gone(TRACK)
end

--what the module adds when a unit followed starts, finishes and dies
function Players:started(TRACK) end

function Players:finished(TRACK) end

function Players:gone(TRACK) end

-- the tiers of energy, of the players of both modules: of the buildings, so that an ally and an enemy are compared alike
-- and the wind and the stalls do not make the tiers flicker

function Players:addEnergy(CARD, energy)
	CARD.energy = math.max(0, CARD.energy + energy)
	CARD.energyKnown = CARD.energyKnown or CARD.energy > 0
	self:RefreshAllTiers()
end

---@return number, integer
local function addOthers(module, team, total, count) --the energy of the known players of a module but team
	for teamId, CARD in pairs(module and module.PLAYERS or {}) do
		if teamId ~= team and CARD.energyKnown then
			total, count = total + CARD.energy, count + 1
		end
	end
	return total, count
end

function Players:meanOfOthers(team) --the mean energy of the known players but team, nil if none
	local total, count = addOthers(self.ai.enemyam, team, 0, 0)
	total, count = addOthers(self.ai.alliesam, team, total, count)
	if count > 0 then
		return total / count
	end
end

function Players:refreshTiers() --of the players of this module: an event for every tier that changes
	for team, CARD in pairs(self.PLAYERS) do
		local mean = CARD.energyKnown and self:meanOfOthers(team)
		if mean then --all the others at 0: even at 0 too, else above them all
			CARD.ratio = mean > 0 and CARD.energy / mean or (CARD.energy > 0 and ENERGY_TIERS[#ENERGY_TIERS] or 1)
			local tier = Players.NextTier(CARD.energyTier, CARD.ratio)
			if tier ~= CARD.energyTier then
				CARD.energyTier = tier
				self:AddEvent(team, "energyTier", { tier = tier, ratio = CARD.ratio, energy = CARD.energy })
			end
		end
	end
end

function Players:RefreshAllTiers() --both modules, after the energy of a player changes
	if self.ai.enemyam then
		self.ai.enemyam:refreshTiers()
	end
	if self.ai.alliesam then
		self.ai.alliesam:refreshTiers()
	end
end
