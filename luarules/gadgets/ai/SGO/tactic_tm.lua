--what the team does, as a utility AI: every option (a building, a lot of the labs, what the army does) has a few
--considerations, each a datum passed through a curve from 0 to 1; its score is their product by the weight of the
--option in the profile of the team, and a consideration at 0 is a veto. The intents are the options by score. The
--executors do them and do not decide: a builder takes the first intent to build that it can do (BuildersTM), a lab
--(LabsTM) and a group of the army (AttackTM) pick theirs here and keep it while it is not beaten by more than COMMIT
TacticTM = class(Module)

--TEMPORARY, all the numbers: a first tuning, to be measured
local COMMIT = 0.3 --an intent of a lab or of a group is left for another whose score is this part over it
local ARMY_MINUTES = 3 --the window of the share of the army, in minutes of game
local ARMY_SHARE = 0.5 --the share of the metal spent on units that fight that the team aims at; with nothing spent too
local OLD = 5400 --frames: a cell not seen for longer is unscouted
local CELLS_PER_TURN = 256 --cells looked at in a turn for the unscouted ones
local PROFILE = "generalist" --the role of the team
local START_BUILDERS = 3 --builders of the labs before any other lot: the lots that fight and the scouts are vetoed

--curves from 0 to 1 of a datum x. linear: 0 at from, 1 at to; inverse: the other way; soft: as linear, smooth at both
--ends; logistic: 1/2 at mid, slope the steepness. floor (optional) is the least a curve gives: over 0, it is no veto
--the options: family build (job: what BuildersTM builds, pending: how many may be under way at once, pendingShort
--while the energy is short), batch (type: the type of LotsGM), army (mode: what AttackTM does)
local OPTIONS = {
	{
		name = "mex",
		family = "build",
		job = "mex",
		CONSIDERATIONS = {
			{ input = "spots", curve = "linear", from = 0, to = 2 },
			{ input = "energyLevel", curve = "linear", from = 0.1, to = 0.3, floor = 0.4 },
			{ input = "metalLevel", curve = "inverse", from = 0.5, to = 1, floor = 0.3 },
		},
	},
	{
		name = "energy",
		family = "build",
		job = "energy",
		pending = 1,
		pendingShort = 2,
		CONSIDERATIONS = {
			{ input = "energyLevel", curve = "inverse", from = 0.3, to = 0.9, floor = 0.3 },
			{ input = "energyFlow", curve = "inverse", from = 0.9, to = 1.4, floor = 0.2 },
			{ input = "energyTrend", curve = "inverse", from = -0.2, to = 0.2, floor = 0.7 },
			{ input = "metalLevel", curve = "linear", from = 0.1, to = 0.6, floor = 0.5 },
		},
	},
	{
		name = "storage",
		family = "build",
		job = "storage",
		pending = 1,
		CONSIDERATIONS = {
			{ input = "energyIncome", curve = "soft", from = 200, to = 300 },
			{ input = "storages", curve = "inverse", from = 0, to = 1 },
			{ input = "energyLevel", curve = "linear", from = 0.5, to = 0.9, floor = 0.3 },
		},
	},
	{
		name = "buildpower",
		family = "build",
		job = "buildpower",
		pending = 2,
		CONSIDERATIONS = {
			{ input = "metalLevel", curve = "linear", from = 0.05, to = 0.3 },
			{ input = "metalRatio", curve = "linear", from = 1, to = 1.5 },
			{ input = "energyLevel", curve = "linear", from = 0.2, to = 0.5 },
			{ input = "nanos", curve = "inverse", from = 0, to = 16, floor = 0.3 },
		},
	},
	{
		name = "defence",
		family = "build",
		job = "defence",
		pending = 1,
		CONSIDERATIONS = {
			{ input = "baseThreat", curve = "linear", from = 50, to = 300 },
			{ input = "defences", curve = "inverse", from = 0, to = 8 },
			{ input = "metalLevel", curve = "linear", from = 0, to = 0.2, floor = 0.3 },
		},
	},
	{
		name = "batch:builder",
		family = "batch",
		type = "builder",
		CONSIDERATIONS = {
			{ input = "builders", curve = "inverse", from = 4, to = 20 },
			{ input = "armyShare", curve = "linear", from = 0.3, to = 0.7, floor = 0.4 },
			{ input = "spots", curve = "linear", from = 0, to = 6, floor = 0.5 },
			{ input = "metalLevel", curve = "linear", from = 0.3, to = 0.9, floor = 0.5 },
		},
	},
	{
		name = "batch:light",
		family = "batch",
		type = "light",
		CONSIDERATIONS = {
			{ input = "builders", curve = "linear", from = START_BUILDERS - 1, to = START_BUILDERS + 4 },
			{ input = "armyShare", curve = "inverse", from = 0.3, to = 0.7, floor = 0.2 },
			{ input = "fighters", curve = "inverse", from = 0, to = 60 },
			{ input = "metalIncome", curve = "inverse", from = 10, to = 40, floor = 0.4 },
		},
	},
	{
		name = "batch:medium",
		family = "batch",
		type = "medium",
		CONSIDERATIONS = {
			{ input = "builders", curve = "linear", from = START_BUILDERS - 1, to = START_BUILDERS + 4 },
			{ input = "armyShare", curve = "inverse", from = 0.3, to = 0.7, floor = 0.2 },
			{ input = "fighters", curve = "inverse", from = 0, to = 60 },
			{ input = "metalIncome", curve = "linear", from = 5, to = 30, floor = 0.3 },
		},
	},
	{
		name = "batch:heavy",
		family = "batch",
		type = "heavy",
		CONSIDERATIONS = {
			{ input = "builders", curve = "linear", from = START_BUILDERS - 1, to = START_BUILDERS + 4 },
			{ input = "armyShare", curve = "inverse", from = 0.3, to = 0.7, floor = 0.2 },
			{ input = "fighters", curve = "inverse", from = 0, to = 60 },
			{ input = "metalIncome", curve = "linear", from = 20, to = 60 },
		},
	},
	{
		name = "batch:antiair",
		family = "batch",
		type = "antiair",
		CONSIDERATIONS = {
			{ input = "builders", curve = "linear", from = START_BUILDERS - 1, to = START_BUILDERS + 4 },
			{ input = "armyShare", curve = "inverse", from = 0.3, to = 0.7, floor = 0.2 },
			{ input = "enemyAir", curve = "linear", from = 0, to = 600 },
		},
	},
	{
		name = "batch:scout",
		family = "batch",
		type = "scout",
		CONSIDERATIONS = {
			{ input = "builders", curve = "linear", from = START_BUILDERS - 1, to = START_BUILDERS },
			{ input = "scouts", curve = "inverse", from = 0, to = 3 },
			{ input = "unscouted", curve = "linear", from = 0, to = 0.3, floor = 0.2 },
		},
	},
	{
		name = "army:attack",
		family = "army",
		mode = "attack",
		CONSIDERATIONS = {
			{ input = "armyForce", curve = "logistic", mid = 600, slope = 0.012 },
			{ input = "attackRatio", curve = "inverse", from = 0.2, to = 0.7 },
			{ input = "baseThreat", curve = "inverse", from = 100, to = 400, floor = 0.2 },
		},
	},
	{
		name = "army:defend",
		family = "army",
		mode = "defend",
		CONSIDERATIONS = {
			{ input = "baseThreat", curve = "soft", from = 150, to = 250 },
			{ input = "defendRatio", curve = "inverse", from = 0.5, to = 1.5 },
		},
	},
	{
		name = "army:hold",
		family = "army",
		mode = "hold",
		CONSIDERATIONS = {
			{ input = "armyForce", curve = "inverse", from = 400, to = 1200, floor = 0.2 },
		},
	},
}

--the weight of every option for a role: an option without one is not done
---@type table<string, table<string, number>>
local PROFILES = {
	generalist = {
		mex = 0.8,
		energy = 1,
		storage = 0.7,
		buildpower = 0.9,
		defence = 0.6,
		["batch:builder"] = 1,
		["batch:light"] = 1,
		["batch:medium"] = 1,
		["batch:heavy"] = 0.8,
		["batch:antiair"] = 1,
		["batch:scout"] = 1,
		["army:attack"] = 1,
		["army:defend"] = 1.2,
		["army:hold"] = 0.5,
	},
}

--the inputs that depend on the group of the army that asks: the others are the same for the whole team
local GROUP_INPUTS = { armyForce = true, attackRatio = true, defendRatio = true } ---@type table<string, boolean>
--the inputs in the order they are worked out: defendRatio reads baseThreat
local INPUT_ORDER = {
	"spots",
	"energyLevel",
	"metalLevel",
	"energyFlow",
	"energyTrend",
	"energyIncome",
	"metalIncome",
	"metalRatio",
	"storages",
	"nanos",
	"defences",
	"builders",
	"scouts",
	"fighters",
	"armyShare",
	"unscouted",
	"baseThreat",
	"enemyAir",
	"armyForce",
	"attackRatio",
	"defendRatio",
} ---@type string[]
local FAMILIES = { "build", "batch", "army" } ---@type string[]
---@type table<string, boolean> the types of LotsGM that fight
local FIGHTING = { scout = true, light = true, medium = true, heavy = true, antiair = true }
local MINUTE = 1800 --frames
local STATS_FRAMES = 1800 --frames between two summaries of STATS
--a line "[SGO tactic]" when the choice of an executor changes: the first three options, their scores and the
--considerations of the first; and a summary of the inputs every STATS_FRAMES. Set it to true, the lines are in
--infolog.txt
local STATS = false ---@type boolean

local spGetGameFrame = Spring.GetGameFrame
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local mathExp = math.exp

local function clamp(x)
	return x < 0 and 0 or x > 1 and 1 or x
end

local CURVES = {
	linear = function(C, x)
		return clamp((x - C.from) / (C.to - C.from))
	end,
	inverse = function(C, x)
		return 1 - clamp((x - C.from) / (C.to - C.from))
	end,
	soft = function(C, x)
		local t = clamp((x - C.from) / (C.to - C.from))
		return t * t * (3 - 2 * t)
	end,
	logistic = function(C, x)
		return 1 / (1 + mathExp(-C.slope * (x - C.mid)))
	end,
}

--the value from 0 to 1 of a consideration C for the datum x
function TacticTM.Curve(C, x)
	local floor = C.floor or 0
	return floor + (1 - floor) * CURVES[C.curve](C, x)
end

function TacticTM:Name()
	return "TacticTM"
end

function TacticTM:internalName()
	return "tactictm"
end

function TacticTM:Scope()
	return "team"
end

function TacticTM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("TacticTM START")
	self.teamId = self.ai.id ---@type integer
	self.WEIGHTS = PROFILES[PROFILE] ---@type table<string, number>
	self.VALUES = {} ---@type table<string, number> input -> its value for the team, at valuesFrame
	self.valuesFrame = -1 ---@type integer
	self.INTENTS = {} ---@type table[] the options scored for the team, the highest first
	self.intentCount = 0 ---@type integer the ones over 0
	self.FAMILIES = {} ---@type table<string, table[]> family -> its options, scored for who picks
	for _, family in ipairs(FAMILIES) do
		self.FAMILIES[family] = {}
	end
	for rank, OPTION in ipairs(OPTIONS) do
		self.INTENTS[#self.INTENTS + 1] = self:newRecord(OPTION, rank)
		local LIST = self.FAMILIES[OPTION.family]
		LIST[#LIST + 1] = self:newRecord(OPTION, rank)
	end
	self.CHOSEN = {} ---@type table<table, table?> who picks (a lab, a group) -> the record of its intent
	self.FAILED = {} ---@type table<table, table<string, boolean>> who picks -> the options it could not do at its pick
	self.SPOTS = {} ---@type integer[] what BuildingsTM:Spots gives
	--the metal of the units of ours finished in the last ARMY_MINUTES, the oldest first from spentFirst
	self.SPENT_FRAME, self.SPENT_METAL, self.SPENT_ARMY = {}, {}, {} ---@type integer[], number[], boolean[]
	self.spentFirst, self.spentLast = 1, 0 ---@type integer, integer
	self.spentAll, self.spentArmy = 0, 0 ---@type number, number
	self.cursor, self.oldCells, self.unscouted = 0, 0, 0 ---@type integer, integer, number
	self.threatX, self.threatZ = nil, nil ---@type number?, number? where baseThreat is
	self.BUILDERS = { who = "builders" } --who the line of the builders is about
	self.nextStats = STATS_FRAMES ---@type integer
	self:EchoDebug("TacticTM STOP")
end

function TacticTM:newRecord(OPTION, rank)
	return {
		OPTION = OPTION,
		rank = rank, --its place in OPTIONS
		name = OPTION.name,
		family = OPTION.family,
		job = OPTION.job,
		type = OPTION.type,
		mode = OPTION.mode,
		pending = OPTION.pending,
		score = 0,
		VALUES = {}, --consideration -> the datum
		RESULTS = {}, --consideration -> what its curve gave
	}
end

-- what the executors ask

--the options for the team, the highest score first: records with name, family, job, type, mode, pending (how many of
--its buildings may be under way, nil no limit) and score; and how many have a score over 0. Do not change them
function TacticTM:Intents()
	self:refresh(false)
	return self.INTENTS, self.intentCount
end

--the intent of the family for who picks (a lab, a group; CONTEXT the group of the army), done by
--executor:Accept(record, who), that is true if it does it. The one it has, while it is not vetoed or beaten by more
--than COMMIT; else the best one that it does. nil if none
function TacticTM:Pick(who, family, executor, CONTEXT)
	local LIST = self:scoreFamily(family, CONTEXT)
	local FAILED = self.FAILED[who] or {}
	self.FAILED[who] = FAILED
	for name in pairs(FAILED) do
		FAILED[name] = nil
	end
	local current = self.CHOSEN[who]
	local currentScore = current and current.score or 0
	if currentScore <= 0 then
		current = nil
	end
	for n = 1, #LIST do
		local RECORD = LIST[n]
		if RECORD.score <= 0 then
			break
		end
		if current and RECORD ~= current and RECORD.score <= (1 + COMMIT) * currentScore then
			local kept = current
			current = nil
			if executor:Accept(kept, who) then
				return self:chose(who, kept, LIST)
			end
			FAILED[kept.name] = true
		end
		if RECORD == current then
			current = nil
		end
		if not FAILED[RECORD.name] then
			if executor:Accept(RECORD, who) then
				return self:chose(who, RECORD, LIST)
			end
			FAILED[RECORD.name] = true
		end
	end
	self.CHOSEN[who] = nil
	return nil
end

--the intent of who is still good: not vetoed, and beaten by more than COMMIT by none that did not fail at its pick
function TacticTM:Keeps(who, family, CONTEXT)
	local current = self.CHOSEN[who]
	if not current then
		return false
	end
	local LIST = self:scoreFamily(family, CONTEXT)
	if current.score <= 0 then
		return false
	end
	local FAILED = self.FAILED[who]
	for n = 1, #LIST do
		local RECORD = LIST[n]
		local beats = RECORD ~= current and RECORD.score > (1 + COMMIT) * current.score
		if beats and not (FAILED and FAILED[RECORD.name]) then
			return false
		end
	end
	return true
end

function TacticTM:Release(who) --its intent is over (done or failed): the next pick is a new one
	self.CHOSEN[who] = nil
end

function TacticTM:ThreatPosition() --x, z of the most threat on the base (baseThreat), nil without any
	self:refresh(false)
	return self.threatX, self.threatZ
end

-- the turn

function TacticTM:Update()
	self:look()
	local first = self:firstBuild()
	self:refresh(true)
	local now = self:firstBuild()
	if STATS and now ~= first and now then
		self:writeLine(self.BUILDERS, now, self.INTENTS, "build")
	end
	if STATS and self.valuesFrame >= self.nextStats then
		self.nextStats = self.nextStats + STATS_FRAMES
		self:writeSummary()
	end
end

function TacticTM:firstBuild() --the record of the first intent to build, nil if none
	for n = 1, self.intentCount do
		local RECORD = self.INTENTS[n] --[[@as table]]
		if RECORD.family == "build" then
			return RECORD
		end
	end
end

--the cells not seen for OLD frames: some a turn, and their part of the map at the end of a round
function TacticTM:look()
	local area = self.ai.gridgm.gridArea ---@type integer
	local scoutedam = self.ai.scoutedam ---@type table
	for _ = 1, math.min(CELLS_PER_TURN, area) do
		self.cursor = self.cursor % area + 1
		if scoutedam:Age(self.cursor) > OLD then
			self.oldCells = self.oldCells + 1
		end
		if self.cursor == area then
			self.unscouted, self.oldCells = self.oldCells / area, 0
		end
	end
end

--the inputs of the team and the intents, once a frame unless forced
function TacticTM:refresh(force)
	local frame = spGetGameFrame()
	if not force and frame == self.valuesFrame then
		return
	end
	self.valuesFrame = frame
	local VALUES, INPUTS = self.VALUES, self.INPUTS
	for _, name in ipairs(INPUT_ORDER) do
		VALUES[name] = (INPUTS[name] --[[@as fun(self: table): number]])(self)
	end
	local short = self.ai.economytm:EnergyShort()
	local LIST, count = self.INTENTS, 0
	for n = 1, #LIST do
		local RECORD = LIST[n]
		RECORD.pending = short and RECORD.OPTION.pendingShort or RECORD.OPTION.pending
		self:score(RECORD, nil)
		count = count + (RECORD.score > 0 and 1 or 0)
	end
	self:sort(LIST)
	self.intentCount = count
end

function TacticTM:scoreFamily(family, CONTEXT) --its records scored for CONTEXT, the highest first
	self:refresh(false)
	local LIST = self.FAMILIES[family]
	for n = 1, #LIST do
		self:score(LIST[n], CONTEXT)
	end
	self:sort(LIST)
	return LIST
end

--the product of the curves of the considerations by the weight of the profile; the inputs of a group from CONTEXT
function TacticTM:score(RECORD, CONTEXT)
	local score = self.WEIGHTS[RECORD.name] or 0
	local VALUES, RESULTS = RECORD.VALUES, RECORD.RESULTS
	for n, C in ipairs(RECORD.OPTION.CONSIDERATIONS) do
		local value = self.VALUES[C.input]
		if CONTEXT and GROUP_INPUTS[C.input] then
			value = (self.INPUTS[C.input] --[[@as fun(self: table, GROUP: table): number]])(self, CONTEXT)
		end
		local result = TacticTM.Curve(C, value)
		VALUES[n], RESULTS[n] = value, result
		score = score * result
	end
	RECORD.score = score
end

local function before(a, b)
	return a.score > b.score or a.score == b.score and a.rank < b.rank
end

function TacticTM:sort(LIST) --by score, the highest first; of two as high, the first of OPTIONS first
	for n = 2, #LIST do
		local RECORD = LIST[n]
		local m = n
		while m > 1 and before(RECORD, LIST[m - 1]) do
			LIST[m] = LIST[m - 1]
			m = m - 1
		end
		LIST[m] = RECORD
	end
end

function TacticTM:chose(who, RECORD, LIST)
	if self.CHOSEN[who] ~= RECORD then
		self.CHOSEN[who] = RECORD
		if STATS then
			self:writeLine(who, RECORD, LIST, nil)
		end
	end
	return RECORD
end

-- the inputs: one small function each, a number

local INPUTS = {} ---@type table<string, fun(self: table, GROUP: table?): number>

function INPUTS.spots(self) --the spots free and safe for the T1 builder of the team from the start
	local builderstm = self.ai.builderstm
	local FACTION = builderstm.FACTION
	local x, _, z = spGetTeamStartPosition(self.teamId)
	if not FACTION or not x then
		return 0
	end
	local UNIT = self.ai.armygm.UNITS[FACTION.builder]
	return UNIT and self.ai.buildingstm:Spots(UNIT, x, z, self.SPOTS) or 0
end

local function part(self, resource) --the short average of the level over the storage; 1 before the storage is known
	local economytm = self.ai.economytm
	local storage = economytm:Now(resource, "storage")
	return storage > 0 and economytm:Now(resource, "level") / storage or 1
end

function INPUTS.energyLevel(self)
	return part(self, "energy")
end

function INPUTS.metalLevel(self)
	return part(self, "metal")
end

function INPUTS.energyFlow(self) --income over what is asked; 1 with nothing asked or made
	local economytm = self.ai.economytm
	local income, pull = economytm:Now("energy", "income"), economytm:Now("energy", "pull")
	if pull <= 0 then
		return income > 0 and 2 or 1
	end
	return income / pull
end

function INPUTS.energyTrend(self) --how much of the storage the level gains in a minute, over the last minute
	local economytm = self.ai.economytm
	local storage = economytm:Now("energy", "storage")
	return storage > 0 and economytm:Trend("energy", "level", 1) / storage or 0
end

function INPUTS.energyIncome(self)
	return self.ai.economytm:Now("energy", "income")
end

function INPUTS.metalIncome(self)
	return self.ai.economytm:Now("metal", "income")
end

function INPUTS.metalRatio(self) --metal produced over spent in the last minute, 0 without the history
	return self.ai.economytm:MetalRatio(1) or 0
end

local function buildings(self, kind) --of the building of FactionLists, built and under way
	local defID = self.ai.builderstm.DEFS[kind]
	return defID and self.ai.buildingstm:CountOf(defID) or 0
end

function INPUTS.storages(self)
	return buildings(self, "storage")
end

function INPUTS.nanos(self)
	return buildings(self, "nano")
end

function INPUTS.defences(self)
	return buildings(self, "llt")
end

local function units(self, typeName) --of the type, alive, in a lab or ordered
	local labstm = self.ai.labstm
	return labstm:Alive(typeName) + labstm:Queued(typeName)
end

function INPUTS.builders(self)
	return units(self, "builder")
end

function INPUTS.scouts(self)
	return units(self, "scout")
end

function INPUTS.fighters(self)
	local count = 0
	for typeName in pairs(FIGHTING) do
		count = count + units(self, typeName)
	end
	return count
end

--the metal of the units that fight over the metal of everything finished in the last ARMY_MINUTES; ARMY_SHARE if none
function INPUTS.armyShare(self)
	local from = spGetGameFrame() - ARMY_MINUTES * MINUTE
	local FRAMES = self.SPENT_FRAME
	while self.spentFirst <= self.spentLast and FRAMES[self.spentFirst] <= from do
		local n = self.spentFirst
		self.spentAll = self.spentAll - self.SPENT_METAL[n]
		self.spentArmy = self.spentArmy - (self.SPENT_ARMY[n] and self.SPENT_METAL[n] or 0)
		FRAMES[n], self.SPENT_METAL[n], self.SPENT_ARMY[n] = nil, nil, nil
		self.spentFirst = n + 1
	end
	if self.spentFirst > self.spentLast then
		self.spentFirst, self.spentLast, self.spentAll, self.spentArmy = 1, 0, 0, 0
	end
	return self.spentAll > 0 and self.spentArmy / self.spentAll or ARMY_SHARE
end

function INPUTS.unscouted(self) --the part of the cells not seen for OLD frames, at the last round of look
	return self.unscouted
end

--the most threat on a point of ours or contested of ControlAM, or on the middle of the base for our builder; and where
function INPUTS.baseThreat(self)
	local most, x, z = 0, nil, nil ---@type number, number?, number?
	for _, POINT in ipairs(self.ai.controlam:Points()) do
		if (POINT.territory == "ours" or POINT.territory == "contested") and POINT.threat > most then
			most, x, z = POINT.threat, POINT.POS.x, POINT.POS.z
		end
	end
	local FACTION = self.ai.builderstm.FACTION
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local i = baseX and self.ai.gridgm:RawPosToIndex(baseX, baseZ)
	if FACTION and i then
		local threat = self.ai.threatam:ThreatFor(self.ai.armygm.UNITS[FACTION.builder], i)
		if threat > most then
			most, x, z = threat, baseX, baseZ
		end
	end
	self.threatX, self.threatZ = x, z
	return most
end

function INPUTS.enemyAir(self) --the metal of the blobs of the enemy in the air
	local metal = 0
	for _, BLOB in ipairs(self.ai.blobsam:Blobs("A")) do
		metal = metal + BLOB.metal
	end
	return metal
end

function INPUTS.armyForce(self, GROUP) --the metal of the group of the army; of the strongest without one
	return self.ai.attacktm:Force(GROUP)
end

function INPUTS.attackRatio(self, GROUP) --the threat of the weakest blob that it reaches over its force
	return self.ai.attacktm:BestRatio(GROUP)
end

function INPUTS.defendRatio(self, GROUP) --the threat on the base over the force
	local force = self.ai.attacktm:Force(GROUP)
	return force > 0 and self.VALUES.baseThreat / force or math.huge
end

TacticTM.INPUTS = INPUTS

-- the events: the metal of the units finished

function TacticTM:UnitBuilt(_, unitDefId, teamId)
	if teamId ~= self.teamId then
		return
	end
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	local metal = UNIT and UNIT.metalCost or 0
	if metal <= 0 then
		return
	end
	local n = self.spentLast + 1
	local typeName = self.ai.lotsgm:TypeOf(unitDefId)
	local army = typeName ~= nil and FIGHTING[typeName] == true
	self.SPENT_FRAME[n], self.SPENT_METAL[n], self.SPENT_ARMY[n] = spGetGameFrame(), metal, army
	self.spentLast = n
	self.spentAll = self.spentAll + metal
	self.spentArmy = self.spentArmy + (army and metal or 0)
end

-- the stats

--"[SGO tactic] team=1 frame=900 who=lab:600 chose=batch:light top=batch:light:0.62,batch:builder:0.40,...
--why=builders:5>1.00,armyShare:0.31>0.95,...": the considerations of the first of LIST (of family, if given)
function TacticTM:writeLine(who, RECORD, LIST, family)
	local TOP, first = {}, RECORD
	for n = #LIST, 1, -1 do
		local OTHER = LIST[n]
		if not family or OTHER.family == family then
			first = OTHER
		end
	end
	for n = 1, #LIST do
		local OTHER = LIST[n]
		if (not family or OTHER.family == family) and #TOP < 3 then
			TOP[#TOP + 1] = string.format("%s:%.2f", OTHER.name, OTHER.score)
		end
	end
	local WHY = {}
	for n, C in ipairs(first.OPTION.CONSIDERATIONS) do
		WHY[n] = string.format("%s:%.2f>%.2f", C.input, first.VALUES[n], first.RESULTS[n])
	end
	Spring.Echo(
		string.format(
			"[SGO tactic] team=%d frame=%d who=%s chose=%s top=%s why=%s",
			self.teamId,
			spGetGameFrame(),
			who.who or "-",
			RECORD.name,
			table.concat(TOP, ","),
			table.concat(WHY, ",")
		)
	)
end

function TacticTM:writeSummary() --the inputs that tell how the team goes
	local VALUES = self.VALUES
	Spring.Echo(
		string.format(
			"[SGO tactic] team=%d frame=%d summary army_share=%.2f builders=%d fighters=%d scouts=%d nanos=%d"
				.. " defences=%d force=%d base_threat=%d unscouted=%.2f metal_level=%.2f energy_level=%.2f",
			self.teamId,
			self.valuesFrame,
			VALUES.armyShare,
			VALUES.builders,
			VALUES.fighters,
			VALUES.scouts,
			VALUES.nanos,
			VALUES.defences,
			VALUES.armyForce,
			VALUES.baseThreat,
			VALUES.unscouted,
			VALUES.metalLevel,
			VALUES.energyLevel
		)
	)
end
