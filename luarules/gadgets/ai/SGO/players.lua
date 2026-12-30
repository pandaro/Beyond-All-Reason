shard_include("toolbox")
shard_include("debug_gm")

--the part of EnemyAM and AlliesAM that knows the players (T63a, the user, 8-9 December 2026): a card for every team, its start,
--its base and its death (Start, Base, DEAD), its commanders (COMMANDERS), and a line for every new thing (AddEvent). Not a module of its own:
--EnemyAM and AlliesAM are made from it
Players = class(Module)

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

--the kind of a lab from the movement of the units it makes (ArmyGM.mtypeOf)
local LAB_KINDS =
	{ bot = "bot", spider = "bot", veh = "vehicle", hov = "hover", air = "air", shp = "naval", sub = "naval" }
LAB_KINDS.amp = "amphibious"
local LAB_ORDER = { "bot", "vehicle", "hover", "air", "naval", "amphibious" } --of two kinds as many, the first
local ECO_CATEGORIES = { mex = true, geo = true, converter = true, wind = true, tidal = true, solar = true } ---@type table<string, boolean>
ECO_CATEGORIES.fusion, ECO_CATEGORIES.estor, ECO_CATEGORIES.mstor = true, true, true
local LAB_STATES = { deduced = 1, started = 2, finished = 3 } ---@type table<string, integer>

local spEcho = Spring.Echo
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spIsPosInLos = Spring.IsPosInLos
local spGetGroundHeight = Spring.GetGroundHeight
local spGetTeamUnitCount = Spring.GetTeamUnitCount
local spGetTeamUnitDefCount = Spring.GetTeamUnitDefCount

--in a match of more than two alliances the starts of the engine are not the ones of the game: game_initial_spawn deals
--the places again among them (game_ffa_start_setup), and tells nobody. No start is known then, but where a commander of
--ours is born (startAt), as a player would (order 145)
---@return boolean
local function startsDealt()
	return BAR ~= nil and BAR.Utilities ~= nil and BAR.Utilities.Gametype.IsFFA() == true
end

---@class PlayerFacts what a type of unit says of the player that has it
---@field level integer 1, 2 or 3
---@field LAB table? of a lab: key (kind and level, "bot1"), kind, level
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

---@class PlayerCard what is known of a team
---@field team integer
---@field LABS table<string, PlayerLab> key -> lab
---@field level integer the highest seen
---@field CLASSES table<string, integer> class -> the frame it was first seen
---@field bigProjects integer known and alive
---@field BIG table<string, integer> big project kind -> known and alive
---@field ECO table<string, integer> eco kind -> known and alive
---@field ECO_FIRST table<string, integer> eco kind -> the frame of the first
---@field energy number made by the buildings finished and alive: all of them of an ally, the ones seen of an enemy
---@field energyTier integer 0 under ENERGY_FIRST, then one more every time the energy doubles
---@field DEFS table<integer, boolean> the unit def IDs already counted
---@field HITS table<integer, boolean> unit def ID -> true, it hit us unknown (EnemyAM)
---@field side string? arm, cor or leg, as the side of ArmyGM (EnemyAM)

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

function Players.TierOf(energy) --0 under ENERGY_FIRST, 1 up to twice it, 2 up to four times...
	local tier, bound = 0, ENERGY_FIRST
	while energy >= bound do
		tier, bound = tier + 1, bound * 2
	end
	return tier
end

-- the common part of the modules, from their Init

function Players:initPlayers(TEAMS) --a card for every team
	self.PLAYERS = {} ---@type table<integer, PlayerCard>
	self.STARTS = {} ---@type table<integer, table?> team -> { x, z }, its start (Start); nil while it is not known
	self.BORN = {} ---@type table<integer, true?> team -> its start is where its commander was born (startAt)
	self.FIXED = {} ---@type table<integer, table<integer, table>> team -> unit ID -> { x, z, metal }: what Base is made of
	self.START_SEEN = {} ---@type table<integer, true?> team -> the place of its start was in our sight (lookStarts)
	self.BASES = {} ---@type table<integer, table?> team -> { x, z }, its base; nil: to be made again (Base)
	self.DEAD = {} ---@type table<integer, true?> team -> it is dead (lookDead); never false
	self.LIVING_DEF = {} ---@type table<integer, integer?> team -> the type that kept it alive at the last look (hasLiving)
	local dealt = startsDealt()
	for _, teamId in ipairs(TEAMS) do
		local x, _, z = spGetTeamStartPosition(teamId)
		self.STARTS[teamId] = not dealt and x and x >= 0 and { x = x, z = z } or nil
		self.FIXED[teamId] = {}
		self.PLAYERS[teamId] = {
			team = teamId,
			LABS = {},
			level = 1,
			CLASSES = {},
			bigProjects = 0,
			BIG = {},
			ECO = {},
			ECO_FIRST = {},
			energy = 0,
			energyTier = 0,
			DEFS = {},
			HITS = {},
		}
	end
	self.FACTS = {} ---@type table<integer, PlayerFacts|false> unit def ID -> its facts, once asked
	self.TRACKED = {} ---@type table<integer, table?> unit ID -> { team, UNIT, FACTS, finished, x, z }
	self.GIVEN = {} ---@type table<integer, true?> unit ID -> it came from another team (unitArrived)
	self:initCommanders()
end

--the start of the team, the one place that says it: x, z; nil while it is not known
function Players:Start(team)
	local START = self.STARTS[team]
	if START then
		return START.x, START.z
	end
end

--a commander of the team, of ours, is there at x, z: its first one, at the start of the game or while no start is known,
--says where the team starts (order 145)
function Players:startAt(team, x, z)
	if x and not self.BORN[team] and (self.game:Frame() < 1 or not self.STARTS[team]) then
		self.BORN[team] = true
		self.STARTS[team] = { x = x, z = z }
		self.BASES[team] = nil
	end
end

-- the commanders (order 142, pandaro): the ones of the teams of PLAYERS, by the events alone; a decoy is not one

function Players:initCommanders()
	self.COMMANDERS = {} ---@type table<integer, integer?> unit ID -> its team, alive
	self.commandersAlive = 0 ---@type integer
	self.commandersStart = 0 ---@type integer the ones at the start of the game (countStart)
	self.FALLEN = {} ---@type table[] the ones dead, in order: id, team, frame
end

function Players:commanderBorn(unitID, unitDefId, team)
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	if UNIT and UNIT.category == "commander" and not self.COMMANDERS[unitID] then
		self.COMMANDERS[unitID], self.commandersAlive = team, self.commandersAlive + 1
	end
end

function Players:commanderDies(unitID)
	local team = self.COMMANDERS[unitID]
	if team then
		self.COMMANDERS[unitID], self.commandersAlive = nil, self.commandersAlive - 1
		self.FALLEN[#self.FALLEN + 1] = { id = unitID, team = team, frame = self.game:Frame() }
	end
end

function Players:countStart() --at the first turn with one: they are there before it (GameStart)
	if self.commandersStart == 0 then
		self.commandersStart = self.commandersAlive
	end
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

--the team has a unit that keeps it alive (pandaro, 24 December): a mobile unit, builder or army, or a lab
--(ArmyGM.LIVING). Asked to the engine by type, no list of its units: first the type found at the last look, so a team
--alive costs one question; all the types only when that one is gone, and at every look for a team with only buildings
function Players:hasLiving(team)
	local last = self.LIVING_DEF[team]
	if last and spGetTeamUnitDefCount(team, last) > 0 then
		return true
	end
	self.LIVING_DEF[team] = nil
	if spGetTeamUnitCount(team) == 0 then
		return false
	end
	for _, defId in ipairs(self.ai.armygm.LIVING) do
		if spGetTeamUnitDefCount(team, defId) > 0 then
			self.LIVING_DEF[team] = defId
			return true
		end
	end
	return false
end

--which of TEAMS are dead (DEAD), at every turn: no mobile unit and no lab (hasLiving): with only towers, extractors,
--walls or mines it is dead. From the first turn: the commanders are there before it (GameStart). The one test of SGO: for
--the engine a team with nothing left is alive until its alliance falls. One that has such a unit again is alive again.
--The line teamdead of the black box: dead 1 or 0, ally the alliance that looks
function Players:lookDead(TEAMS)
	for _, team in ipairs(TEAMS) do
		local dead = not self:hasLiving(team) or nil
		if dead ~= self.DEAD[team] then
			self.DEAD[team] = dead
			if DebugGM.BLACKBOX then
				local text = string.format("dead=%d ally=%d", dead and 1 or 0, self.ai.allyId)
				DebugGM.BB(self.game:Frame(), team, "teamdead", text)
			end
		end
	end
end

--the building of type UNIT at x, z is of the base of the team, if it does not shoot: finished or not, an extractor too
function Players:toBase(team, unitID, UNIT, x, z)
	local FIXED = self.FIXED[team]
	if FIXED and x and UNIT.isImmobile and (UNIT.maxRange or 0) <= 0 and UNIT.metalCost > 0 then
		FIXED[unitID] = { x = x, z = z, metal = UNIT.metalCost }
		self.BASES[team] = nil
		if not self.STARTS[team] then --not known (startsDealt): the first building of it that we know, that weighs nothing
			self.STARTS[team], self.START_SEEN[team] = { x = x, z = z }, true
		end
	end
end

function Players:offBase(team, unitID) --that building is dead, or of another team
	local FIXED = self.FIXED[team]
	if FIXED and FIXED[unitID] then
		FIXED[unitID] = nil
		self.BASES[team] = nil
	end
end

function Players:lookStarts(TEAMS) --the starts whose place comes in our sight, at every turn: ours at the first
	for _, team in ipairs(TEAMS) do
		local START = not self.START_SEEN[team] and self.STARTS[team]
		if START and spIsPosInLos(START.x, spGetGroundHeight(START.x, START.z), START.z, self.ai.allyId) then
			self.START_SEEN[team] = true
			self.BASES[team] = nil
		end
	end
end

--the base of a team, ours or of the enemy (order 102, pandaro): x, z in the middle, by their metal, of its fixed
--buildings known that do not shoot (toBase), and of its start, worth a commander, until its place was seen; with no
--such building the start; nil without a start
function Players:Base(team)
	local START, BASE = self.STARTS[team], self.BASES[team]
	if not START then
		return nil
	elseif not BASE then
		local x, z = START.x, START.z
		local metal = self.START_SEEN[team] and 0 or self.ai.armygm.commanderMetal ---@type number
		for _, BUILDING in pairs(self.FIXED[team]) do
			metal = metal + BUILDING.metal --the middle moved one by one: a sum of metal by elmos is over what a float holds
			local part = BUILDING.metal / metal
			x, z = x + (BUILDING.x - x) * part, z + (BUILDING.z - z) * part
		end
		BASE = { x = x, z = z }
		self.BASES[team] = BASE
	end
	return BASE.x, BASE.z
end

--the base of a team alive closest to x, z: its x, z, and that distance squared; nil if none is known
function Players:ClosestBase(x, z)
	local bestX, bestZ, least = nil, nil, nil ---@type number?, number?, number?
	for team in pairs(self.STARTS) do
		if not self.DEAD[team] then
			local baseX, baseZ = self:Base(team)
			local distance = Toolbox.DistanceSquared(x, z, baseX, baseZ)
			if not least or distance < least then
				bestX, bestZ, least = baseX, baseZ, distance
			end
		end
	end
	return bestX, bestZ, least
end

function Players:MiddleBase() --the middle of the bases of the teams alive: x, z; nil without one
	local x, z, count = 0, 0, 0
	for team in pairs(self.STARTS) do
		if not self.DEAD[team] then
			local baseX, baseZ = self:Base(team)
			x, z, count = x + baseX, z + baseZ, count + 1
		end
	end
	if count == 0 then
		return nil
	end
	return x / count, z / count
end

--a new thing of a team, a line [SGO event]; kind: lab, tier, class, bigProject, eco, energyTier, ecoCluster, unknownHit
function Players:AddEvent(team, kind, DATA)
	if DebugGM.LINES.event or EVENT_OPTION then
		spEcho(
			string.format(
				"[SGO event] %s team %d ally=%d frame=%d %s",
				kind,
				team,
				self.ai.allyId,
				self.game:Frame(),
				dataText(DATA)
			)
		)
	end
end

---@return PlayerCard?
function Players:Player(team) --read only
	return self.PLAYERS[team]
end

-- what a type of unit says, the first time a team has it

--DEDUCED: the LAB that makes it, of an enemy; x, z: where the unit is, or what it hit, if known
function Players:seeDef(CARD, defId, FACTS, DEDUCED, x, z)
	CARD.DEFS[defId] = true
	local frame = self.game:Frame()
	if FACTS.level > CARD.level then
		CARD.level = FACTS.level
		self:AddEvent(CARD.team, "tier", { level = FACTS.level, name = self.ai.armygm.DEFS[defId].name })
	end
	for _, class in ipairs(FACTS.CLASSES) do
		if not CARD.CLASSES[class] then
			CARD.CLASSES[class] = frame
			self:AddEvent(CARD.team, "class", { class = class, name = self.ai.armygm.DEFS[defId].name, x = x, z = z })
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

--a unit created for a team: one that is already finished after the start came from another team (given, shared,
--captured: the loader tells UnitGiven as UnitCreated), not from a lab. Forgotten with the unit (forgetGiven)
function Players:unitArrived(unitID)
	if self.game:Frame() > 0 and spGetUnitIsBeingBuilt(unitID) == false then
		self.GIVEN[unitID] = true
	end
end

function Players:forgetGiven(unitID)
	self.GIVEN[unitID] = nil
end

--whether a lab of its team made the unit: not if it came from another team (unitArrived), nor if it was resurrected
--(the rules param resurrected of unit_resurrected.lua and of the zombies, seen in the los). Of a lab only so it says
--that the team has the lab
function Players:madeByLab(unitID)
	return not (self.GIVEN[unitID] or (unitID and spGetUnitRulesParam(unitID, "resurrected") ~= nil))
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
		CARD.BIG[FACTS.bigProject] = CARD.BIG[FACTS.bigProject] - 1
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
