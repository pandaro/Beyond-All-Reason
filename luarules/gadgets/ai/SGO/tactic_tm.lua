shard_include("openings")
shard_include("toolbox")
shard_include("debug_gm")

--what the team does, as a utility AI: every option (a building, a lot of the labs, what the army does) has a few
--considerations, each a datum passed through a curve from 0 to 1; its score is their product by the weight of the
--option in the profile of the team, and a consideration at 0 is a veto. The intents are the options by score. The
--executors do them and do not decide: a builder takes the first intent to build that it can do (BuildersTM), a lab
--(LabsTM) and a group of the army (AttackTM) pick theirs here and keep it while it is not beaten by more than COMMIT
TacticTM = class(Module)

--TEMPORARY, all the numbers: a first tuning, to be measured. The starting values of the economy come from the rules of
--STAI (STAI/taskshst.lua, startRolesParams; STAI/labsbst.lua, countCheck): a threshold of STAI is the middle of a curve,
--an "or" of STAI a consideration any
local COMMIT = 0.3 --an intent of a lab or of a group is left for another whose score is this part over it
local ARMY_MINUTES = 3 --the window of the shares of the metal spent and of the energy a metal, in minutes of game
local ENERGY_PER_METAL = 10 --the energy a metal of what is built, before anything is finished
local OLD = 5400 --frames: a cell not seen for longer is unscouted
local CELLS_PER_TURN = 256 --cells looked at in a turn for the unscouted ones
local PROFILE = "generalist" --the role of the team
--energy storages at most: STORAGE_LEAST, and one more for every 1 / STORAGE_PER_WIND of the spread of the wind of the
--map (Game.windMax - Game.windMin): the wind makes the energy go up and down
local STORAGE_LEAST = 1
local STORAGE_PER_WIND = 0.1
local MSTORAGE_MOST = 1 --metal storages at most (STAI _mstor_: 1)
--builders wanted for a lab: the units that fight of the mobility and of the level of its builders over K, between
--BUILDERS_MIN and BUILDERS_MAX (STAI: techs, numeric min 1, mtype 5, max 3; the user: 3 to 7, more than 10 is wrong)
local K_T1 = 5
local K_T2 = 7
local BUILDERS_MIN = 1
local BUILDERS_MAX = 7
local RADAR_LEAST = 1000 --elmos of radar from which a building of ours is a radar for the cover of the extractors
--the defence of the points (fronts, chokes, groups of extractors, the base): one tower for a point and a layer, the army
--for more. The threat of a point is never under the least of the layer of the role of the team: on the ground the
--threat of a raider of the enemy (LotsGM:Raider); in the air, only without an ally of the air: once planes, or a lab
--of planes, of the enemy were seen, the threat of the air seen now (EnemyAM:AirMetal), never under AIR_SEEN_LEAST of
--the raider; else AIR_LEAST of the raider when the income of the enemy may afford planes: AIR_INCOME, or
--AIR_INCOME_UNSEEN with one of its bases not seen for AIR_UNSEEN (its extractors there are not counted). Not seen alone
--is not enough
local AIR_LEAST = 0.5
local AIR_SEEN_LEAST = 1 --with less, a point with no tower on the ground always wins over one for the air
local AIR_UNSEEN = 9000 --frames
local AIR_INCOME = 15 --metal a second of an enemy team, estimated: its extractors seen and its commander
local AIR_INCOME_UNSEEN = 10
local MEX_METAL = 2 --metal a second of an enemy extractor, for its income
local COMMANDER_METAL = 2 --and of its commander
local CHOKE_SIDE = 1.1 --a choke is ours to defend while its path from our base is at most this over the enemy's
--the mtypes of the builders that defend the chokes of ControlAM, of the land
local LAND_BUILDERS = { veh = true, bot = true, amp = true, spider = true, hov = true } ---@type table<string, boolean>
local DEFENCE_FRAMES = 30 --frames between two looks at the points to defend
local DEFENCE_RETRY = 1800 --frames a point where no tower could be placed is left out
--the user: never a tower for one extractor. A point is worth a tower if the tower covers more things, at least
--TOWER_SPOTS metal spots in its range from the point, or if it is a choke, the front or the base
local TOWER_SPOTS = 3
--the advantage: the metal of our army, alive or in a lab, over the metal of the mobile enemies that shoot, seen or
--guessed on the radar, and of the ones seen before that the memory of EnemyAM still holds (RememberedMetal), both with
--ADVANTAGE_EVEN more: about 1 while both are small. The user: ahead, no towers; behind, towers, and the eco before the
--army
local ADVANTAGE_EVEN = 300
--the considerations of a point and a layer (see INPUTS.defenceNeed): threat, the most of the threat seen and the least,
--over the least on the ground; choke, the value of the choke over the best; position, on the frontier (1) or in the base
--(0); resources, of its cell over the richest (1 for the base). Vetoes: the territory of the enemy, a point that the
--builders do not reach, a tower of ours or of an ally that covers it on the layer
local POINT_CONSIDERATIONS = {
	{ input = "threat", curve = "linear", from = 0, to = 1 },
	{ input = "choke", curve = "linear", from = 0, to = 1, floor = 0.4 },
	{ input = "position", curve = "linear", from = 0, to = 0.8, floor = 0.3 },
	{ input = "resources", curve = "linear", from = 0, to = 1, floor = 0.4 },
}
TacticTM.POINT_CONSIDERATIONS = POINT_CONSIDERATIONS
--the sides of GetTeamInfo -> the start of the names of their units (FactionLists)
local SIDES = { armada = "arm", cortex = "cor", legion = "leg" } ---@type table<string, string>

--curves from 0 to 1 of a datum x. linear: 0 at from, 1 at to; inverse: the other way; soft: as linear, smooth at both
--ends; logistic: 1/2 at mid, slope the steepness. floor (optional) is the least a curve gives: over 0, it is no veto.
--A consideration any is the most of its considerations (an "or"), all is their product (an "and"); both with a floor
--the options: family build (job: what BuildersTM builds, pending: how many may be under way at once, pendingShort
--while the energy is short), batch (type: the purpose of LotsGM; which unit is for CompositionTM), army (mode: what
--AttackTM does)
local OPTIONS = {
	{
		name = "mex",
		family = "build",
		job = "mex",
		CONSIDERATIONS = {
			{ input = "spots", curve = "linear", from = 0, to = 2 },
			{ input = "energyLevel", curve = "linear", from = 0.1, to = 0.3, floor = 0.4 },
			{ input = "metalLevel", curve = "inverse", from = 0.5, to = 1, floor = 0.3 },
			{ input = "advantage", curve = "inverse", from = 0.8, to = 1.5, floor = 0.7 }, --behind, the eco first
		},
	},
	{
		name = "energy",
		family = "build",
		job = "energy",
		pending = 1,
		pendingShort = 2,
		CONSIDERATIONS = {
			{
				any = { --STAI _solar_, _wind_, _tide_: E.full < 0.5 or E.income < E.usage or E.income < 30 (solar 40)
					{ input = "energyLevel", curve = "inverse", from = 0.4, to = 0.6 },
					{ input = "energyFlow", curve = "inverse", from = 0.95, to = 1.1 },
					{ input = "energyIncome", curve = "inverse", from = 30, to = 40 },
					--not of STAI: the energy that the metal income will spend, before it is asked
					{ input = "energyAhead", curve = "inverse", from = 0.9, to = 1.1 },
				},
			},
			{ input = "energyIncome", curve = "inverse", from = 2500, to = 3000 }, --STAI: E.income < 3000
			{ input = "energyTrend", curve = "inverse", from = -0.2, to = 0.2, floor = 0.7 },
			{ input = "metalLevel", curve = "linear", from = 0.1, to = 0.6, floor = 0.5 },
		},
	},
	{
		name = "storage",
		family = "build",
		job = "storage",
		pending = 1,
		CONSIDERATIONS = { --STAI _estor_: E.full > 0.9 and E.income > 400
			{ input = "energyLevel", curve = "linear", from = 0.85, to = 0.95 },
			{ input = "energyIncome", curve = "soft", from = 350, to = 450 },
			{ input = "storagesLeft", curve = "linear", from = 0, to = 1 },
		},
	},
	{
		name = "mstorage",
		family = "build",
		job = "mstorage",
		pending = 1,
		CONSIDERATIONS = { --STAI _mstor_ without the energy (the user): M.full > 0.75 and M.income > 20, one
			{ input = "metalLevel", curve = "linear", from = 0.7, to = 0.8 },
			{ input = "metalIncome", curve = "soft", from = 15, to = 25 },
			{ input = "mstorages", curve = "inverse", from = MSTORAGE_MOST - 1, to = MSTORAGE_MOST },
		},
	},
	{
		name = "converter",
		family = "build",
		job = "converter",
		pending = 1,
		CONSIDERATIONS = { --STAI _convs_: E.income > E.usage * 1.25 and E.full > 0.9 and E.income > 600
			{ input = "energyFlow", curve = "linear", from = 1.15, to = 1.35 },
			{ input = "energyLevel", curve = "linear", from = 0.85, to = 0.95 },
			{ input = "energyIncome", curve = "soft", from = 500, to = 700 },
			--the user: no converter that turns more than 80% of the energy made
			{ input = "converted", curve = "inverse", from = 0.7, to = 0.8 },
		},
	},
	{
		name = "buildpower",
		family = "build",
		job = "buildpower",
		pending = 2,
		CONSIDERATIONS = { --STAI _nano_: (E.full > 0.3 and M.full > 0.3 and M.income > 10 and E.income > 100) or
			--(no nano and M.income > 10 and E.income > 60)
			{ input = "metalIncome", curve = "soft", from = 8, to = 12 },
			{
				any = {
					{
						all = {
							{ input = "energyLevel", curve = "linear", from = 0.25, to = 0.35 },
							{ input = "metalLevel", curve = "linear", from = 0.25, to = 0.35 },
							{ input = "energyIncome", curve = "soft", from = 90, to = 110 },
						},
					},
					{
						all = {
							{ input = "nanos", curve = "inverse", from = 0, to = 1 },
							{ input = "energyIncome", curve = "soft", from = 50, to = 70 },
						},
					},
				},
			},
			{ input = "nanos", curve = "inverse", from = 0, to = 16, floor = 0.3 },
			{ input = "advantage", curve = "inverse", from = 0.8, to = 1.5, floor = 0.7 },
		},
	},
	{
		name = "radar",
		family = "build",
		job = "radar",
		pending = 1,
		CONSIDERATIONS = { --STAI _radar_: E.full > 0.5, near the extractors, away from the other radars
			{ input = "radarGaps", curve = "linear", from = 0, to = 3 },
			{ input = "energyLevel", curve = "linear", from = 0.4, to = 0.6 },
		},
	},
	{
		name = "defence",
		family = "build",
		job = "defence",
		pending = 2,
		CONSIDERATIONS = {
			--the share of the defence over its target: a veto from 1.4 on, and with no target (the opening)
			{ input = "defenceQuota", curve = "inverse", from = 0.6, to = 1.4 },
			{ input = "defenceNeed", curve = "linear", from = 0, to = 0.3 }, --the score of the best point
			{ input = "metalLevel", curve = "linear", from = 0, to = 0.2, floor = 0.3 },
			{ input = "advantage", curve = "inverse", from = 0.8, to = 1.5 }, --ahead, no towers: a veto from 1.5
		},
	},
	{
		name = "lab",
		family = "build",
		job = "lab",
		pending = 1,
		CONSIDERATIONS = { --the user: another T1 lab only when no lab of ours reaches the targets (tactic_labs.lua)
			{ input = "newLab", curve = "linear", from = 0, to = 1 },
		},
	},
	{
		name = "batch:builder",
		family = "batch",
		type = "builder",
		CONSIDERATIONS = {
			--STAI techs and countCheck: fewer builders than wanted for the lab (BUILDERS_MIN to BUILDERS_MAX)
			{ input = "labBuilders", curve = "inverse", from = -1, to = 0 },
			{ input = "spots", curve = "linear", from = 0, to = 6, floor = 0.7 },
			{ input = "advantage", curve = "inverse", from = 0.8, to = 1.5, floor = 0.6 }, --behind, the eco first
		},
	},
	{
		name = "batch:army",
		family = "batch",
		type = "army",
		CONSIDERATIONS = {
			{ input = "armyQuota", curve = "inverse", from = 0.6, to = 1.4, floor = 0.2 },
			{ input = "metalIncome", curve = "linear", from = 0, to = 20, floor = 0.5 },
			{ input = "advantage", curve = "linear", from = 0.5, to = 1, floor = 0.6 }, --behind, fewer lots of the army
		},
	},
	{
		name = "batch:scout",
		family = "batch",
		type = "scout",
		CONSIDERATIONS = {
			{ input = "scouts", curve = "inverse", from = 0, to = 3 },
			{ input = "unscouted", curve = "linear", from = 0, to = 0.3, floor = 0.2 },
			{ input = "armyQuota", curve = "inverse", from = 0.6, to = 1.4, floor = 0.5 },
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

--of every role: the weight of every option (an option without one is not done); the shares of the metal spent that
--the team aims at, in the opening and after it (the user, 7 December 2026; later moved by the events of the battle). The
--one of the defence is a ceiling, TEMPORARY and only a guide, not a target to spend: the towers come from the advantage
--and the points. The layer of the threat that is never under its least
local PROFILES = {
	generalist = {
		SHARES = {
			opening = { eco = 0.5, defence = 0, army = 0.5 },
			after = { eco = 0.4, defence = 0.2, army = 0.4 },
		},
		layer = "G",
		WEIGHTS = {
			mex = 0.8,
			energy = 1,
			storage = 0.7,
			mstorage = 0.6,
			converter = 0.6,
			buildpower = 0.9,
			radar = 0.5,
			defence = 1,
			lab = 1,
			["batch:builder"] = 1,
			["batch:army"] = 1,
			["batch:scout"] = 1,
			["army:attack"] = 1,
			["army:defend"] = 1.2,
			["army:hold"] = 0.5,
		},
	},
}

--the inputs that depend on the group of the army that asks: the others are the same for the whole team
--(or of the lab that asks: labBuilders)
---@type table<string, boolean>
local GROUP_INPUTS = { armyForce = true, attackRatio = true, defendRatio = true, labBuilders = true }
--the inputs in the order they are worked out: defendRatio reads baseThreat, storagesLeft storages, energyAhead the window
--that armyShare moves, the quotas the shares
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
	"storagesLeft",
	"mstorages",
	"converted",
	"nanos",
	"defences",
	"builders",
	"scouts",
	"fighters",
	"advantage",
	"armyShare",
	"defenceShare",
	"armyQuota",
	"defenceQuota",
	"energyAhead",
	"unscouted",
	"radarGaps",
	"defenceNeed",
	"labBuilders",
	"newLab",
	"baseThreat",
	"armyForce",
	"attackRatio",
	"defendRatio",
} ---@type string[]
local FAMILIES = { "build", "batch", "army" } ---@type string[]
---@type table<string, boolean> the purposes of LotsGM that fight
local FIGHTING = { scout = true, army = true }
local MINUTE = 1800 --frames
local STATS_FRAMES = 1800 --frames between two summaries of STATS
--a line "[SGO tactic]" when the choice of an executor changes: the first three options, their scores and the
--considerations of the first; a summary of the inputs every STATS_FRAMES; and a line "[SGO opening]" at every event of
--the opening and every job of its executors. Set it to true, the lines are in infolog.txt
local STATS = false ---@type boolean
--the executors of the opening, for its lines
local EXECUTORS = { "commander", "builder1", "builder2", "builder3", "lab" } ---@type string[]

local spGetGameFrame = Spring.GetGameFrame
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetUnitPosition = Spring.GetUnitPosition
local spGetTeamInfo = Spring.GetTeamInfo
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

--the road of the opening for a draw r from 0 to 1: each road has the part of the draws of its weight
function TacticTM.Road(WEIGHTS, r)
	local total = 0 ---@type number
	for _, weight in ipairs(WEIGHTS) do
		total = total + weight
	end
	local at = r * total
	for road, weight in ipairs(WEIGHTS) do
		if at < weight then
			return road
		end
		at = at - weight
	end
	return #WEIGHTS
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
	self.PROFILE = PROFILES[PROFILE] ---@type table
	self.WEIGHTS = self.PROFILE.WEIGHTS ---@type table<string, number>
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
	--the metal and the energy of the units of ours finished in the last ARMY_MINUTES, the oldest first from spentFirst
	self.SPENT_FRAME, self.SPENT_METAL, self.SPENT_ARMY = {}, {}, {} ---@type integer[], number[], boolean[]
	self.SPENT_ENERGY, self.SPENT_DEFENCE = {}, {} ---@type number[], boolean[]
	self.spentFirst, self.spentLast = 1, 0 ---@type integer, integer
	self.spentAll, self.spentArmy, self.spentEnergy = 0, 0, 0 ---@type number, number, number
	self.spentDefence = 0 ---@type number
	self.cursor, self.oldCells, self.unscouted = 0, 0, 0 ---@type integer, integer, number
	self.RADARS = {} ---@type table<integer, number?> unit ID of a radar of ours, built or under way -> its reach
	self.GAPS = {} ---@type number[] x, z of the extractors and points of ours out of radar, in a row
	self.gapCount = 0 ---@type integer
	self.BUILDERS = { who = "builders" } --who the line of the builders is about
	self.nextStats = STATS_FRAMES ---@type integer
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	local wind = (Game.windMax or 0) - (Game.windMin or 0)
	self.storageMost = STORAGE_LEAST + math.floor(wind * STORAGE_PER_WIND) ---@type integer energy storages at most
	self:initOpening()
	self:initDefence()
	self:initLabs()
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
		VALUES = {}, --consideration -> the datum (of an any or all, of the one that decides)
		RESULTS = {}, --consideration -> what its curve gave
		NAMES = {}, --consideration -> the input of its datum
	}
end

-- what the executors ask

--the options for the team, the highest score first: records with name, family, job, type, mode, pending (how many of
--its buildings may be under way, nil no limit) and score; and how many have a score over 0. Do not change them
function TacticTM:Intents()
	self:refresh(false)
	return self.INTENTS, self.intentCount
end

--the intent of the family for who picks (a lab, a group; CONTEXT the lab or the group, for their own inputs), done by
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

function TacticTM:Release(who) --its intent is over (done or failed), or who is dead: the next pick is a new one
	self.CHOSEN[who] = nil
	if who == self.OPENING.LAB and not self.OPENING.over then
		self:EndOpening("lab lost")
	end
end

--x, z of the extractor or point of ours out of radar closest to x, z (radarGaps); nil if none
function TacticTM:RadarGap(x, z)
	self:refresh(false)
	local GAPS = self.GAPS
	local bestX, bestZ, least = nil, nil, math.huge ---@type number?, number?, number
	for n = 1, self.gapCount do
		local gapX = GAPS[2 * n - 1] --[[@as number]]
		local gapZ = GAPS[2 * n] --[[@as number]]
		local distance = (gapX - x) ^ 2 + (gapZ - z) ^ 2
		if distance < least then
			bestX, bestZ, least = gapX, gapZ, distance
		end
	end
	return bestX, bestZ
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
	self:watchOpening()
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

--the product of the considerations by the weight of the profile; the inputs of a group or a lab from CONTEXT
function TacticTM:score(RECORD, CONTEXT)
	local score = self.WEIGHTS[RECORD.name] or 0
	local VALUES, RESULTS, NAMES = RECORD.VALUES, RECORD.RESULTS, RECORD.NAMES
	for n, C in ipairs(RECORD.OPTION.CONSIDERATIONS) do
		local result, value, input = self:Consider(C, CONTEXT)
		VALUES[n], RESULTS[n], NAMES[n] = value, result, input
		score = score * result
	end
	RECORD.score = score
end

--what a consideration gives: its curve on its input, the most of the ones of any, the product of the ones of all, with
--its floor; and the datum and the input of the one that decides (the highest of any, the lowest of all)
function TacticTM:Consider(C, CONTEXT)
	local LIST = C.any or C.all
	if not LIST then
		local value = self.VALUES[C.input]
		if CONTEXT and GROUP_INPUTS[C.input] then
			value = (self.INPUTS[C.input] --[[@as fun(self: table, CONTEXT: table): number]])(self, CONTEXT)
		end
		return TacticTM.Curve(C, value), value, C.input
	end
	local product, best, bestValue, bestInput = 1, nil, 0, "-" ---@type number, number?, number, string
	for _, SUB in ipairs(LIST) do
		local result, value, input = self:Consider(SUB, CONTEXT)
		product = product * result
		if not best or (C.any and result > best or C.all and result < best) then
			best, bestValue, bestInput = result, value, input
		end
	end
	local floor = C.floor or 0
	return floor + (1 - floor) * (C.any and best or product), bestValue, bestInput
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

-- the opening (Openings): a road drawn at the start, its steps on events, the executors in slots

---@class SgoOpening
---@field road integer
---@field STEPS table[]
---@field EVENTS table<string, boolean?>
---@field SLOT_OF table<integer, string?>
---@field builders integer
---@field DONE table<string, integer?>
---@field batch integer
---@field LAB table?
---@field over boolean
---@field frontX number?
---@field frontZ number?

function TacticTM:initOpening()
	local road = Openings.FORCE_ROAD[self.teamId] or TacticTM.Road(Openings.ROAD_WEIGHTS, math.random())
	---@type SgoOpening
	self.OPENING = {
		road = road,
		STEPS = {}, --the start, then the road
		EVENTS = { start = true }, --the ones that happened
		SLOT_OF = {}, --unit ID of a builder of the lab -> builder1, builder2, builder3
		builders = 0, --builders of the labs out so far
		DONE = {}, --job -> the buildings of the opening started for it
		batch = 0, --the batches of LAB_QUEUE asked
		LAB = nil, --the record of LabsTM of the lab of the opening: the first one that asks
		over = false,
		frontX = nil, --the front point, once found
		frontZ = nil,
	}
	for _, LIST in ipairs({ Openings.START, Openings.ROADS[road] }) do
		for _, STEP in ipairs(LIST) do
			self.OPENING.STEPS[#self.OPENING.STEPS + 1] = STEP
		end
	end
	self.JOBS = {} ---@type string[] what OpeningJobs gives
	self.OUT_OF_SHARE = {} ---@type table<integer, boolean?> unit ID of the tower or radar of the base of the opening
	self:openingLine("start")
end

function TacticTM:stepOf(who) --the step of the executor: the last one whose event happened; nil if none
	local EVENTS, found = self.OPENING.EVENTS, nil ---@type table<string, boolean?>, table?
	for _, STEP in ipairs(self.OPENING.STEPS) do
		if STEP.who == who and EVENTS[STEP.on] then
			found = STEP
		end
	end
	return found
end

--the jobs of the opening that a builder (a BuildersB) is to try now, in order, and how many; none: the utility
function TacticTM:OpeningJobs(builder)
	local OPENING, JOBS, count = self.OPENING, self.JOBS, 0
	local who = OPENING.SLOT_OF[builder.id] or builder.isCommander and "commander" or nil
	local STEP = not OPENING.over and who and self:stepOf(who)
	if STEP and STEP.JOBS then
		for _, job in ipairs(STEP.JOBS) do
			if self:wantsJob(job) then
				count = count + 1
				JOBS[count] = job
			end
		end
	end
	for n = #JOBS, count + 1, -1 do
		JOBS[n] = nil
	end
	return JOBS, count
end

function TacticTM:OpeningSlot(builder) --builder1, builder2, builder3 or commander in the opening; nil
	if self.OPENING.over then
		return nil
	end
	return self.OPENING.SLOT_OF[builder.id] or builder.isCommander and "commander" or nil
end

local WANTS = {} ---@type table<string, fun(self: table): boolean> job -> it is wanted now

local function countOf(self, kind) --the buildings of the kind of FactionLists, built and under way
	local defID = self.ai.builderstm.DEFS[kind]
	return defID and self.ai.buildingstm:CountOf(defID) or 0
end

function WANTS.startMex(self)
	local buildingstm = self.ai.buildingstm
	return buildingstm:Count("lab") == 0 and buildingstm:Count() < Openings.START_MEX
end

function WANTS.startEnergy(self)
	return countOf(self, "solar") + countOf(self, "wind") + countOf(self, "tide") < Openings.START_ENERGY
end

function WANTS.lab(self)
	return self.ai.buildingstm:Count("lab") == 0
end

function WANTS.energyUntilUp(self)
	return not self.OPENING.EVENTS.energyUp
end

function WANTS.energyShort(self)
	return self.ai.economytm:EnergyShort()
end

function WANTS.converter(self)
	return countOf(self, "converter") < Openings.CONVERTERS and self.VALUES.energyLevel > Openings.OVERFLOW
end

function WANTS.mstorage(self)
	return countOf(self, "mstorage") < MSTORAGE_MOST and self.VALUES.metalLevel > Openings.MSTORAGE_LEVEL
end

function WANTS.nano(self)
	return countOf(self, "nano") == 0
end

function WANTS.assistNano(self)
	return not self.OPENING.EVENTS.nano
end

function WANTS.llt(self)
	return not self.OPENING.EVENTS.llt
end

function WANTS.baseRadar(self)
	return (self.OPENING.DONE.baseRadar or 0) == 0
end

local function front(self, job, most)
	return (self.OPENING.DONE[job] or 0) < most and self:FrontPoint() ~= nil
end

function WANTS.frontMex(self)
	return front(self, "frontMex", Openings.FRONT_MEX)
end

function WANTS.frontTower(self)
	return front(self, "frontTower", Openings.FRONT_TOWERS)
end

function WANTS.frontRadar(self)
	return front(self, "frontRadar", Openings.FRONT_RADARS)
end

local function always()
	return true
end
WANTS.assistLab, WANTS.expand, WANTS.eco = always, always, always

function TacticTM:wantsJob(job)
	self:refresh(false)
	local wants = WANTS[job]
	return wants ~= nil and wants(self)
end

--x, z of the front: of the points of ControlAM contested, or on the frontier and not of the enemy, the closest to the
--base. Kept once found; nil while there is none
function TacticTM:FrontPoint()
	local OPENING = self.OPENING
	if OPENING.frontX then
		return OPENING.frontX, OPENING.frontZ
	end
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if not baseX then
		return
	end
	local least = math.huge
	for _, POINT in ipairs(self.ai.controlam:Points()) do
		local onFront = POINT.territory == "contested" or POINT.territory ~= "enemy" and self:onFrontier(POINT)
		local distance = (POINT.POS.x - baseX) ^ 2 + (POINT.POS.z - baseZ) ^ 2
		if onFront and distance < least then
			least, OPENING.frontX, OPENING.frontZ = distance, POINT.POS.x, POINT.POS.z
		end
	end
	return OPENING.frontX, OPENING.frontZ
end

function TacticTM:onFrontier(POINT) --its position on the frontier (ControlAM:Position) for some mtype
	if not POINT.SCORES then
		return false
	end
	for _, VALUES in pairs(POINT.SCORES) do
		if (VALUES.position or 0) >= Openings.FRONT_POSITION then
			return true
		end
	end
	return false
end

--a builder of the labs is out: the first three are the builders of the opening, each its event. True if it is one:
--then BuildersTM gives it its job before the others look again (OpeningChanged)
function TacticTM:BuilderOut(builder)
	local OPENING = self.OPENING
	if OPENING.over or builder.isCommander or OPENING.SLOT_OF[builder.id] or OPENING.builders >= 3 then
		return false
	end
	OPENING.builders = OPENING.builders + 1
	local slot = "builder" .. OPENING.builders
	OPENING.SLOT_OF[builder.id] = slot
	OPENING.EVENTS[slot] = true
	self:openingLine(slot)
	return true
end

--a building of the opening, unitID, was started for the job. The tower and the radar of the base are out of the share
--of the defence (the user)
function TacticTM:OpeningBuilt(job, unitID)
	local DONE = self.OPENING.DONE
	DONE[job] = (DONE[job] or 0) + 1
	if (job == "llt" or job == "baseRadar") and unitID then
		self.OUT_OF_SHARE[unitID] = true
	end
end

--an event of the opening (lab, energyUp, nano, llt): the steps after it start, and the builders that help or wait look
--again. The opening is over with the nano and the light laser tower
function TacticTM:OpeningEvent(name)
	local OPENING = self.OPENING
	if OPENING.over or OPENING.EVENTS[name] then
		return
	end
	OPENING.EVENTS[name] = true
	if OPENING.EVENTS.nano and OPENING.EVENTS.llt then
		OPENING.over = true
	end
	self:openingLine(name)
	self.ai.builderstm:OpeningChanged()
end

function TacticTM:EndOpening(reason) --the utility decides from now on
	local OPENING = self.OPENING
	if OPENING.over then
		return
	end
	OPENING.over = true
	self:openingLine(reason)
	self.ai.builderstm:OpeningChanged()
end

function TacticTM:OpeningOver()
	return self.OPENING.over
end

--the next batch of LAB_QUEUE for the lab, if it is the lab of the opening: the first that executor:Accept(BATCH, rec)
--takes, with type and size; nil when the queue is done, and then the utility
function TacticTM:OpeningBatch(rec, executor)
	local OPENING = self.OPENING
	OPENING.LAB = OPENING.LAB or rec
	if OPENING.over or OPENING.LAB ~= rec then
		return nil
	end
	local QUEUE = Openings.LAB_QUEUE
	while OPENING.batch < #QUEUE do
		OPENING.batch = OPENING.batch + 1
		local BATCH = QUEUE[OPENING.batch]
		if executor:Accept(BATCH, rec) then
			self:jobLine("lab", rec.id, "batch:" .. BATCH.type .. "x" .. BATCH.size)
			return BATCH
		end
	end
end

--the lab (a record of LabsTM) is to wait: the lab of the opening, while the nano is wanted and a builder makes it or it is
--under way, always or with the metal under LAB_OFF_METAL as its step says
function TacticTM:LabWait(rec)
	local OPENING = self.OPENING
	if OPENING.over or OPENING.LAB ~= rec then
		return false
	end
	local STEP = self:stepOf("lab")
	local mode = STEP and STEP.wait
	if mode ~= "always" and mode ~= "poor" or OPENING.EVENTS.nano then
		return false
	end
	local _, pending = self.ai.buildingstm:CountOf(self.ai.builderstm.DEFS.nano or 0)
	if pending == 0 and self.ai.builderstm:Doing("nano") == 0 then
		return false
	end
	self:refresh(false)
	return mode == "always" or self.VALUES.metalLevel < Openings.LAB_OFF_METAL
end

function TacticTM:watchOpening() --in the turn: the energy that grows again after the lab
	local OPENING = self.OPENING
	local up = OPENING.EVENTS.lab and not OPENING.EVENTS.energyUp
	if up and not OPENING.over and self:EnergyUp() then
		self:OpeningEvent("energyUp")
	end
end

--the energy income over what is asked, with what the labs that build nothing now ask when they build and what the
--commander asks when it helps the lab (its next job), is at least ENERGY_UP, and the energy storage is at least
--ENERGY_UP_LEVEL full
function TacticTM:EnergyUp()
	local economytm, labstm = self.ai.economytm, self.ai.labstm ---@type table, table
	local income = economytm:Now("energy", "income")
	local asked = economytm:Now("energy", "pull") + labstm:IdleDrain()
	local commander = self.ai.builderstm:Commander()
	if commander and commander.job ~= "assist" then
		asked = asked + labstm:AssistDrain(commander.UNIT.buildSpeed or 0)
	end
	local flow = asked > 0 and income / asked or income > 0 and 2 or 1
	return flow >= Openings.ENERGY_UP and self.VALUES.energyLevel >= Openings.ENERGY_UP_LEVEL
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

function INPUTS.storages(self)
	return countOf(self, "storage")
end

function INPUTS.storagesLeft(self) --the energy storages that may still be built
	return self.storageMost - self.VALUES.storages
end

function INPUTS.mstorages(self)
	return countOf(self, "mstorage")
end

--the part of the energy income that the converters turn into metal, with one more; huge without income
function INPUTS.converted(self)
	local defID = self.ai.builderstm.DEFS.converter
	local UNIT = defID and self.ai.armygm.DEFS[defID]
	local income = self.ai.economytm:Now("energy", "income")
	if not UNIT or income <= 0 then
		return math.huge
	end
	return (self.ai.buildingstm:CountOf(defID) + 1) * (UNIT.energyConv or 0) / income
end

function INPUTS.nanos(self)
	return countOf(self, "nano")
end

function INPUTS.defences(self)
	return countOf(self, "llt")
end

local function units(self, purpose) --of the purpose, alive, in a lab or ordered
	local labstm = self.ai.labstm
	return labstm:Alive(purpose) + labstm:Queued(purpose)
end

function INPUTS.builders(self)
	return units(self, "builder")
end

function INPUTS.scouts(self)
	return units(self, "scout")
end

function INPUTS.fighters(self)
	local count = 0
	for purpose in pairs(FIGHTING) do
		count = count + units(self, purpose)
	end
	return count
end

--the metal of the units that fight over the metal of everything finished in the last ARMY_MINUTES; its target if none
function INPUTS.armyShare(self)
	local from = spGetGameFrame() - ARMY_MINUTES * MINUTE
	local FRAMES = self.SPENT_FRAME
	while self.spentFirst <= self.spentLast and FRAMES[self.spentFirst] <= from do
		local n = self.spentFirst
		local metal = self.SPENT_METAL[n]
		self.spentAll = self.spentAll - metal
		self.spentArmy = self.spentArmy - (self.SPENT_ARMY[n] and metal or 0)
		self.spentDefence = self.spentDefence - (self.SPENT_DEFENCE[n] and metal or 0)
		self.spentEnergy = self.spentEnergy - self.SPENT_ENERGY[n]
		FRAMES[n], self.SPENT_METAL[n], self.SPENT_ARMY[n], self.SPENT_ENERGY[n] = nil, nil, nil, nil
		self.SPENT_DEFENCE[n] = nil
		self.spentFirst = n + 1
	end
	if self.spentFirst > self.spentLast then
		self.spentFirst, self.spentLast, self.spentAll, self.spentArmy, self.spentEnergy = 1, 0, 0, 0, 0
		self.spentDefence = 0
	end
	return self.spentAll > 0 and self.spentArmy / self.spentAll or self:Shares().army
end

--the metal of the towers over the metal of everything finished in the last ARMY_MINUTES (after armyShare); its target
--if none
function INPUTS.defenceShare(self)
	return self.spentAll > 0 and self.spentDefence / self.spentAll or self:Shares().defence
end

local function quota(share, target) --a share over its target; huge with no target
	return target > 0 and share / target or math.huge
end

function INPUTS.armyQuota(self)
	return quota(self.VALUES.armyShare, self:Shares().army)
end

function INPUTS.defenceQuota(self)
	return quota(self.VALUES.defenceShare, self:Shares().defence)
end

--the energy income over the energy that the metal income spends, at the energy a metal of what was finished in the last
--ARMY_MINUTES (ENERGY_PER_METAL before anything): under 1, the energy is short before it is asked
function INPUTS.energyAhead(self)
	local economytm = self.ai.economytm
	local perMetal = self.spentAll > 0 and self.spentEnergy / self.spentAll or ENERGY_PER_METAL
	local spent, income = economytm:Now("metal", "income") * perMetal, economytm:Now("energy", "income")
	if spent <= 0 then
		return income > 0 and 2 or 1
	end
	return income / spent
end

function INPUTS.unscouted(self) --the part of the cells not seen for OLD frames, at the last round of look
	return self.unscouted
end

--a radar of ours, built or under way, reaches x, z
local function inRadar(self, x, z)
	for unitID, reach in pairs(self.RADARS) do
		local radarX, _, radarZ = spGetUnitPosition(unitID)
		if radarX and (radarX - x) ^ 2 + (radarZ - z) ^ 2 <= reach * reach then
			return true
		end
	end
	return false
end

local function addGap(self, x, z)
	if not inRadar(self, x, z) then
		local GAPS, n = self.GAPS, self.gapCount + 1
		GAPS[2 * n - 1], GAPS[2 * n], self.gapCount = x, z, n
	end
end

--our extractors and the points of ControlAM ours or contested that no radar of ours reaches: their places in GAPS
function INPUTS.radarGaps(self)
	self.gapCount = 0
	local buildingstm = self.ai.buildingstm
	for k = 1, buildingstm:SpotCount() do
		local x, z = buildingstm:Extractor(k)
		if x then
			addGap(self, x, z)
		end
	end
	for _, POINT in ipairs(self.ai.controlam:Points()) do
		if POINT.territory == "ours" or POINT.territory == "contested" then
			addGap(self, POINT.POS.x, POINT.POS.z)
		end
	end
	return self.gapCount
end

--the builders of the mobility and level of the ones of the lab, alive or ordered, minus the ones wanted: the units that
--fight of the same mobility and level over K_T1 (level 1) or K_T2, between BUILDERS_MIN and BUILDERS_MAX. Without a lab
--that asks, of the lab that lacks the most; 0 without a lab, or for a lab that makes no builder
function INPUTS.labBuilders(self, rec)
	local labstm = self.ai.labstm
	if rec then
		local kind, level = labstm:KindOf(rec)
		if not kind then
			return 0
		end
		local wanted = labstm:Fighters(kind) / (level <= 1 and K_T1 or K_T2)
		wanted = math.min(math.max(wanted, BUILDERS_MIN), BUILDERS_MAX)
		return labstm:Builders(kind) - wanted
	end
	local least = nil ---@type number?
	for _, LAB in pairs(labstm:Labs()) do
		if LAB.ready then
			local gap = INPUTS.labBuilders(self, LAB)
			least = least and math.min(least, gap) or gap
		end
	end
	return least or 0
end

--the most threat on a point of ours or contested of ControlAM, or on the middle of the base for our builder
function INPUTS.baseThreat(self)
	local most = 0 ---@type number
	for _, POINT in ipairs(self.ai.controlam:Points()) do
		if (POINT.territory == "ours" or POINT.territory == "contested") and POINT.threat > most then
			most = POINT.threat
		end
	end
	local FACTION = self.ai.builderstm.FACTION
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	local i = baseX and self.ai.gridgm:RawPosToIndex(baseX, baseZ)
	if FACTION and i then
		most = math.max(most, self.ai.threatam:ThreatFor(self.ai.armygm.UNITS[FACTION.builder], i))
	end
	return most
end

--our army over the enemy's, in metal: the army of LabsTM, alive or in a lab, over the mobile enemies that shoot seen or
--guessed (EnemyAM:ArmyMetal) and remembered (EnemyAM:RememberedMetal), both with ADVANTAGE_EVEN
function INPUTS.advantage(self)
	local _, ours = self.ai.labstm:ArmyMetal(0)
	local enemyam = self.ai.enemyam
	return (ours + ADVANTAGE_EVEN) / (enemyam:ArmyMetal() + enemyam:RememberedMetal() + ADVANTAGE_EVEN)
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

-- the defence of the points

---@return table
function TacticTM:Shares() --the shares of the metal spent that the team aims at now: eco, defence, army
	return self.OPENING.over and self.PROFILE.SHARES.after or self.PROFILE.SHARES.opening
end

local DEFENDED_LAYERS = { "G", "A" } ---@type string[] the layers a tower defends a point on

function TacticTM:initDefence()
	self.TOWERS = {} ---@type table<integer, table?> unit ID of a tower of ours, built or under way -> UNIT, x, z
	--the point to defend with the best score: kind (base, group, geo, choke), POINT of ControlAM (nil for the base),
	--x, z, i (its cell), layer, the threat seen and the least there, score and the values of its considerations
	self.TARGET = { kind = "", POINT = nil, x = 0, z = 0, i = 0, layer = "G", seen = 0, least = 0, score = 0 } ---@type table
	self.TARGET.VALUES, self.TARGET.RESULTS = {}, {}
	self.CANDIDATE = { VALUES = {}, RESULTS = {} } ---@type table the point that is looked at
	self.hasTarget = false ---@type boolean
	self.defenceFrame = -DEFENCE_FRAMES ---@type integer when the points were last looked at
	self.FAILED_POINTS = {} ---@type table<table|string, integer?> POINT (or "base") -> when no tower could be placed
	self.leastGround = nil ---@type number? the threat of a raider of the enemy, once known
	self.raiderName = "-" ---@type string
	self.LEAST = { G = 0, A = 0 } ---@type table<string, number> the least threat of every layer, at the last look
	self.air = nil ---@type string? what turns the least of the air on now: seen, income, unseen; nil if nothing
	self.airFirst = nil ---@type integer? when it was first on
	self.airFirstWhy = "-" ---@type string
	self.bestChoke = 0 ---@type number
	self.holdX, self.holdZ = nil, nil ---@type number?, number? where the army holds: a point with a tower, or the base
	self.holdThreat, self.holdPosition = 0, 0 ---@type number, number of the point of the hold
	self.TOWER_RANGE = { G = 0, A = 0 } ---@type table<string, number> of the tower the builders make, at the last look
	---@type table<string, table<table|string, table>> layer -> POINT (or "base") -> x, z, range and the spots in it
	self.SPOTS_IN = { G = {}, A = {} }
	self.frontX, self.frontZ = nil, nil ---@type number?, number? the front point, at the last look
	--for the drawings: the points looked at, scored (kind, x, z, layer, score, spots), used again
	self.DRAWN = {} ---@type table[]
	self.drawnCount = 0 ---@type integer
	self.DRAW_POS = { x = 0, z = 0 } ---@type table
end

--the threat of a raider of the enemy (in metal, as ThreatAM): the cheapest of the raiders of the sides of the enemy
--teams, of every side in the game if one of them is not known. 0 without one
function TacticTM:groundLeast()
	if self.leastGround then
		return self.leastGround
	end
	local lotsgm = self.ai.lotsgm
	local least, name, unknown = nil, nil, false ---@type number?, string?, boolean
	local function add(side)
		local RAIDER = lotsgm:Raider(side)
		if RAIDER and (not least or RAIDER.metalCost < least) then
			least, name = RAIDER.metalCost, RAIDER.name
		end
	end
	for teamId in pairs(self.ai.enemyam.ENEMY_TEAMS) do
		local side = select(5, spGetTeamInfo(teamId, false)) ---@type string?
		local prefix = type(side) == "string" and SIDES[string.lower(side)]
		if prefix then
			add(prefix)
		else
			unknown = true
		end
	end
	if unknown or not least then
		for prefix, FACTION in pairs(FactionLists) do
			if self.ai.armygm.UNITS[FACTION.commander] then
				add(prefix)
			end
		end
	end
	self.leastGround, self.raiderName = least or 0, name or "-"
	return self.leastGround
end

--what turns the least threat of the air on: planes or a lab of planes of the enemy seen (seen), the income of an enemy
--team that may afford planes (income: AIR_INCOME), or a lower one with a start of the enemy not seen for AIR_UNSEEN
--(income+unseen: AIR_INCOME_UNSEEN); nil with none of them, or with an ally of the air. A start not seen without the
--income turns nothing on
function TacticTM:airFact()
	local ai = self.ai ---@type table
	if ai.alliesam:AirAlly(self.teamId) then
		return nil
	end
	local enemyam = ai.enemyam
	if enemyam:AirSeen() then
		return "seen"
	end
	local teams = 0
	for _ in pairs(enemyam.ENEMY_TEAMS) do
		teams = teams + 1
	end
	local income = teams > 0 and enemyam:Extractors() * MEX_METAL / teams + COMMANDER_METAL or 0
	if teams == 0 or income < AIR_INCOME_UNSEEN then
		return nil
	elseif income >= AIR_INCOME then
		return "income"
	end
	for teamId in pairs(enemyam.ENEMY_TEAMS) do
		local i = ai.ecoam:StartOf(teamId)
		if i and ai.scoutedam:Age(i) > AIR_UNSEEN then
			return "income+unseen"
		end
	end
	return nil
end

function TacticTM:lookAir() --the fact of the air now, its line when it changes
	local fact = self:airFact()
	if fact == self.air then
		return
	end
	self.air = fact
	if fact and not self.airFirst then
		local _, what = self.ai.enemyam:AirSeen()
		self.airFirst, self.airFirstWhy = spGetGameFrame(), fact == "seen" and fact .. ":" .. tostring(what) or fact
	end
	if STATS then
		Spring.Echo(
			string.format(
				"[SGO defence] team=%d frame=%d air=%s first=%s:%s",
				self.teamId,
				spGetGameFrame(),
				fact or "off",
				tostring(self.airFirst),
				self.airFirstWhy
			)
		)
	end
end

--the points to defend, once every DEFENCE_FRAMES: the best one and its score in TARGET, and where the army holds
function TacticTM:lookDefence()
	local frame = spGetGameFrame()
	if frame < self.defenceFrame + DEFENCE_FRAMES then
		return
	end
	self.defenceFrame = frame
	self.hasTarget, self.TARGET.score = false, 0
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	self.holdX, self.holdZ, self.holdThreat, self.holdPosition = baseX, baseZ, -1, -1
	local FACTION = self.ai.builderstm.FACTION
	local BUILDER = FACTION and self.ai.armygm.UNITS[FACTION.builder] ---@type table?
	if not BUILDER or not baseX or not baseZ then
		return
	end
	self:lookAir()
	local least = self:groundLeast()
	self.LEAST.G, self.LEAST.A = least, self:airLeast(least)
	for _, layer in ipairs(DEFENDED_LAYERS) do
		self.TOWER_RANGE[layer] = self:towerRange(BUILDER, layer)
	end
	self.frontX, self.frontZ = self:FrontPoint()
	self.drawnCount = 0
	local mtype, POINTS = BUILDER.mtype, self.ai.controlam:Points()
	self.bestChoke = 0
	for _, POINT in ipairs(POINTS) do
		if POINT.kind == "choke" and LAND_BUILDERS[mtype] then
			self.bestChoke = math.max(self.bestChoke, POINT.value or 0)
		end
	end
	local baseI = self.ai.gridgm:RawPosToIndex(baseX, baseZ)
	if baseI then
		self:lookPoint("base", nil, baseX, baseZ, baseI, BUILDER, baseX, baseZ)
	end
	for _, POINT in ipairs(POINTS) do
		if self:isDefended(POINT, mtype) then
			self:lookPoint(POINT.kind, POINT, POINT.POS.x, POINT.POS.z, POINT.INDEX, BUILDER, baseX, baseZ)
		end
	end
	self:DrawDebug()
end

--the least threat of the air: with planes seen the threat of the air seen now, at least AIR_SEEN_LEAST of the raider;
--AIR_LEAST of it for the income of the enemy; 0 else
function TacticTM:airLeast(raider)
	if self.air == "seen" then
		return math.max(AIR_SEEN_LEAST * raider, self.ai.enemyam:AirMetal())
	end
	return self.air and AIR_LEAST * raider or 0
end

function TacticTM:towerRange(BUILDER, layer) --of the tower that the builder makes for the layer, 0 if none
	local compositiontm = self.ai.compositiontm
	local defId = compositiontm and compositiontm:ChooseTower(BUILDER, layer)
	local UNIT = defId and self.ai.armygm.DEFS[defId] ---@type table?
	return UNIT and UNIT.RANGE[layer] or 0
end

--the metal spots in the range of the tower of the layer from x, z, counted again only when the point moves or the range
--changes; and whether the point is worth a tower: TOWER_SPOTS of them, or a choke, the front or the base
function TacticTM:worth(kind, POINT, x, z, layer)
	local range, CACHE = self.TOWER_RANGE[layer], self.SPOTS_IN[layer]
	local key = POINT or "base"
	local SEEN = CACHE[key]
	if not SEEN or SEEN.range ~= range or SEEN.x ~= x or SEEN.z ~= z then
		local count, reach = 0, range * range
		for _, spot in ipairs(range > 0 and self.ai.mapgm.METALS or {}) do
			if (spot.x - x) ^ 2 + (spot.z - z) ^ 2 <= reach then
				count = count + 1
			end
		end
		SEEN = SEEN or {}
		SEEN.range, SEEN.x, SEEN.z, SEEN.count = range, x, z, count
		CACHE[key] = SEEN
	end
	local special = kind == "base" or kind == "choke" or x == self.frontX and z == self.frontZ
	return SEEN.count, special or SEEN.count >= TOWER_SPOTS
end

--a point that the team defends: not of the enemy; a group of extractors or a geo with some of ours, or contested; a choke
--on our side of the frontier, for builders of the land
function TacticTM:isDefended(POINT, mtype)
	if POINT.territory == "enemy" then
		return false
	elseif POINT.kind == "choke" then
		if not LAND_BUILDERS[mtype] then
			return false
		end
		local ratio = self.ai.controlam:Ratio(POINT.INDEX, mtype)
		return ratio ~= nil and ratio <= CHOKE_SIDE
	elseif POINT.kind == "group" or POINT.kind == "geo" then
		return POINT.COUNT.ours > 0 or POINT.territory == "contested"
	end
	return false
end

--the threat of the air seen around the cell i: the armed planes and the dots of the radar in the air, in metal
function TacticTM:airSeenAt(i)
	local MOBILE = self.ai.enemyam.ENEMY_MOBILE
	local ARMED, UNKNOWN = MOBILE.ARMED.A, MOBILE.UNKNOWN.A
	local seen = ARMED:Get(i) + UNKNOWN:Get(i)
	for _, j in ipairs(self.ai.gridgm.NEIGHBOURS[i]) do
		seen = seen + ARMED:Get(j) + UNKNOWN:Get(j)
	end
	return seen
end

local function inRange(UNIT, layer, fromX, fromZ, x, z)
	local range = UNIT.RANGE[layer]
	return range > 0 and (fromX - x) ^ 2 + (fromZ - z) ^ 2 <= range * range
end

--a tower covers x, z on the layer: of ours, built or under way, of a builder of ours on its way to make one, or of an ally
function TacticTM:Covered(layer, x, z)
	for _, TOWER in pairs(self.TOWERS) do
		if inRange(TOWER.UNIT, layer, TOWER.x, TOWER.z, x, z) then
			return true
		end
	end
	if self.ai.builderstm:Planned(layer, x, z) then
		return true
	end
	for _, TURRET in ipairs(self.ai.alliesam.TURRET_LIST) do
		local turretX, _, turretZ = spGetUnitPosition(TURRET.id)
		if turretX and inRange(TURRET.UNIT, layer, turretX, turretZ, x, z) then
			return true
		end
	end
	return false
end

--a tower of ours covers x, z on the layer
function TacticTM:ownCover(layer, x, z)
	for _, TOWER in pairs(self.TOWERS) do
		if inRange(TOWER.UNIT, layer, TOWER.x, TOWER.z, x, z) then
			return true
		end
	end
	return false
end

--a point for every layer: its score in CANDIDATE, kept in TARGET if it is the best so far; and the hold of the army
function TacticTM:lookPoint(kind, POINT, x, z, i, BUILDER, baseX, baseZ)
	local failed = self.FAILED_POINTS[POINT or "base"]
	if failed and spGetGameFrame() - failed < DEFENCE_RETRY then
		return
	elseif not self.ai.mapgm:Reachable(BUILDER.mtype, baseX, baseZ, x, z) then
		return
	end
	local mtype = BUILDER.mtype
	local SCORES = POINT and POINT.SCORES and POINT.SCORES[mtype]
	local choke = kind == "choke" and self.bestChoke > 0 and (POINT.value or 0) / self.bestChoke or 0
	local position = SCORES and SCORES.position or 0
	local resources = POINT and self.ai.controlam:Resources(POINT.INDEX) or 1
	local seenGround = POINT and POINT.threat or self.ai.threatam:ThreatFor(BUILDER, i)
	if self:ownCover("G", x, z) and self:holdsBetter(seenGround, position) then
		self.holdX, self.holdZ, self.holdThreat, self.holdPosition = x, z, seenGround, position
	end
	local ground = self.LEAST.G
	for _, layer in ipairs(DEFENDED_LAYERS) do
		local seen = layer == "G" and seenGround or self:airSeenAt(i)
		local threat = ground > 0 and math.max(seen, self.LEAST[layer]) / ground or 0
		local spots, worth = self:worth(kind, POINT, x, z, layer)
		if threat > 0 and worth and not self:Covered(layer, x, z) then
			local C, VALUES, RESULTS = self.CANDIDATE, self.CANDIDATE.VALUES, self.CANDIDATE.RESULTS
			VALUES[1], VALUES[2], VALUES[3], VALUES[4] = threat, choke, position, resources
			local score = 1.0 ---@type number
			for n, CONSIDERATION in ipairs(POINT_CONSIDERATIONS) do
				RESULTS[n] = TacticTM.Curve(CONSIDERATION, VALUES[n])
				score = score * RESULTS[n]
			end
			C.score, C.spots = score, spots
			if score > self.TARGET.score then
				self:keepTarget(kind, POINT, x, z, i, layer, seen)
			end
			if self.drawDebug then
				self:drawn(kind, x, z, layer, score, spots)
			end
		end
	end
end

function TacticTM:holdsBetter(threat, position) --the most threat seen, of two as much the one on the frontier
	return threat > self.holdThreat or threat == self.holdThreat and position > self.holdPosition
end

function TacticTM:keepTarget(kind, POINT, x, z, i, layer, seen)
	local TARGET, C = self.TARGET, self.CANDIDATE ---@type table, table
	TARGET.kind, TARGET.POINT, TARGET.x, TARGET.z, TARGET.i = kind, POINT, x, z, i
	TARGET.layer, TARGET.seen, TARGET.least, TARGET.score = layer, seen, self.LEAST[layer], C.score
	TARGET.spots = C.spots
	for n = 1, #POINT_CONSIDERATIONS do
		TARGET.VALUES[n], TARGET.RESULTS[n] = C.VALUES[n], C.RESULTS[n]
	end
	self.hasTarget = true
end

--the point that a tower is wanted for: kind, POINT (nil for the base), x, z, layer, seen, least, score, the metal spots in
--the range of its tower; nil if none.
--Do not change it
function TacticTM:DefenceTarget()
	self:refresh(false)
	return self.hasTarget and self.TARGET or nil
end

--a builder took the point (BuildersTM): the points are looked at again at the next turn, with its tower planned
function TacticTM:DefenceTaken()
	self.hasTarget, self.defenceFrame = false, -DEFENCE_FRAMES
end

function TacticTM:DefenceFailed(TARGET) --no tower could be placed for the point: it is left out for DEFENCE_RETRY
	self.FAILED_POINTS[TARGET.POINT or "base"] = spGetGameFrame()
	self:DefenceTaken()
end

--x, z where the army holds: of the points with a tower of ours on the ground, the one with the most threat seen (of two
--as much, the one more on the frontier); else the middle of the base. nil without a base
function TacticTM:HoldPoint()
	self:refresh(false)
	return self.holdX, self.holdZ
end

--"[SGO defence] team=1 frame=9000 point=choke:1500,2300 layer=G spots=1 seen=0 least=G:43,A:0 score=0.40 why=threat:...
--tower=armllt score=0.76 builder=12:armck distance=800 share=0.05/0.20 air=off advantage=0.80"
function TacticTM:DefenceLine(builder, defId, TOWER_RECORD, TARGET, distance)
	if STATS then
		Spring.Echo(self:DefenceText(builder, defId, TOWER_RECORD, TARGET, distance))
	end
end

function TacticTM:DefenceText(builder, defId, TOWER_RECORD, TARGET, distance) --the line of DefenceLine
	local WHY = {}
	for n, C in ipairs(POINT_CONSIDERATIONS) do
		WHY[n] = string.format("%s:%.2f>%.2f", C.input, TARGET.VALUES[n], TARGET.RESULTS[n])
	end
	return string.format(
		"[SGO defence] team=%d frame=%d point=%s:%d,%d layer=%s spots=%d seen=%d least=G:%d,A:%d raider=%s score=%.2f"
			.. " why=%s tower=%s score=%.2f builder=%d:%s distance=%d share=%.2f/%.2f air=%s advantage=%.2f",
		self.teamId,
		spGetGameFrame(),
		TARGET.kind,
		TARGET.x,
		TARGET.z,
		TARGET.layer,
		TARGET.spots or 0,
		TARGET.seen,
		self.LEAST.G,
		self.LEAST.A,
		self.raiderName,
		TARGET.score,
		table.concat(WHY, ","),
		self.ai.armygm.DEFS[defId].name,
		TOWER_RECORD and TOWER_RECORD.score or 0,
		builder.id,
		builder.UNIT.name,
		distance,
		self.VALUES.defenceShare,
		self:Shares().defence,
		self.air or "off",
		self.VALUES.advantage or 0
	)
end

--the score of the best point to defend (see lookDefence), 0 if none
function INPUTS.defenceNeed(self)
	self:lookDefence()
	return self.hasTarget and self.TARGET.score or 0
end

-- the events: the metal and the energy of the units finished, the radars

local function isTower(UNIT)
	return UNIT.isImmobile and UNIT.category == "turret"
end

function TacticTM:UnitCreated(unit, unitDefId, teamId)
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	if teamId ~= self.teamId or not UNIT or not UNIT.isImmobile then
		return
	end
	local unitID = unit:ID()
	if (UNIT.radarDistance or 0) >= RADAR_LEAST then
		self.RADARS[unitID] = UNIT.radarDistance
	end
	local x, _, z = spGetUnitPosition(unitID)
	if isTower(UNIT) and x then
		self.TOWERS[unitID] = { UNIT = UNIT, x = x, z = z }
	end
end

function TacticTM:UnitDead(unit)
	local unitID = unit:ID()
	self.RADARS[unitID] = nil
	self.TOWERS[unitID] = nil
	self.OUT_OF_SHARE[unitID] = nil
end

--the metal and the energy of a unit of ours finished, in the window of the shares; the tower and the radar of the base
--of the opening are eco, not defence
function TacticTM:UnitBuilt(unit, unitDefId, teamId)
	if teamId ~= self.teamId then
		return
	end
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	local metal = UNIT and UNIT.metalCost or 0
	if metal <= 0 then
		return
	end
	local n = self.spentLast + 1
	local purpose = self.ai.lotsgm:PurposeOf(unitDefId)
	local army = purpose ~= nil and FIGHTING[purpose] == true
	local energy = UNIT and UNIT.energyCost or 0
	local defence = UNIT ~= nil and isTower(UNIT) and not self.OUT_OF_SHARE[unit:ID()]
	self.SPENT_FRAME[n], self.SPENT_METAL[n], self.SPENT_ARMY[n] = spGetGameFrame(), metal, army
	self.SPENT_ENERGY[n], self.SPENT_DEFENCE[n] = energy, defence
	self.spentLast = n
	self.spentAll = self.spentAll + metal
	self.spentArmy = self.spentArmy + (army and metal or 0)
	self.spentDefence = self.spentDefence + (defence and metal or 0)
	self.spentEnergy = self.spentEnergy + energy
end

-- debug drawing: the decisions

local COLOURS = Toolbox.COLOURS
local CHANNEL = DebugGM.CHANNELS.tactictm ---@type integer of the drawings
--the events of the opening in the order they come, for its state
local OPENING_EVENTS = { "start", "lab", "builder1", "energyUp", "builder2", "builder3", "nano", "llt" } ---@type string[]

function TacticTM:drawn(kind, x, z, layer, score, spots) --a point looked at, for the drawings
	local n = self.drawnCount + 1
	local DRAWN = self.DRAWN[n] or {}
	self.DRAWN[n], self.drawnCount = DRAWN, n
	DRAWN.kind, DRAWN.x, DRAWN.z, DRAWN.layer, DRAWN.score, DRAWN.spots = kind, x, z, layer, score, spots
end

--at every look at the points: the points scored for a tower and the one chosen, the front, where the army holds, the
--state of the opening and the first option to build, with the advantage
function TacticTM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local POS = self.DRAW_POS
	for n = 1, self.drawnCount do
		local DRAWN = self.DRAWN[n] --[[@as table]]
		POS.x, POS.z = DRAWN.x, DRAWN.z
		local label = string.format("%s %s %.2f spots %d", DRAWN.kind, DRAWN.layer, DRAWN.score, DRAWN.spots)
		self.map:DrawPoint(POS, DRAWN.layer == "A" and COLOURS.aqua or COLOURS.yellow, label, CHANNEL)
	end
	local TARGET = self.TARGET
	if self.hasTarget then
		POS.x, POS.z = TARGET.x, TARGET.z
		local label = string.format("defend %s %s %.2f", TARGET.kind, TARGET.layer, TARGET.score)
		self.map:DrawCircle(POS, 200, COLOURS.red, label, false, CHANNEL)
	end
	if self.frontX then
		POS.x, POS.z = self.frontX, self.frontZ
		self.map:DrawCircle(POS, 260, COLOURS.purple, "front", false, CHANNEL)
	end
	if self.holdX then
		POS.x, POS.z = self.holdX, self.holdZ
		self.map:DrawCircle(POS, 140, COLOURS.green, "hold", false, CHANNEL)
	end
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if baseX then
		POS.x, POS.z = baseX, baseZ
		self.map:DrawPoint(POS, COLOURS.white, self:stateText(), CHANNEL)
	end
end

--"opening road 2 at builder1 | build mex 0.80 | advantage 1.20 | air off"
function TacticTM:stateText()
	local OPENING, step = self.OPENING, "-"
	for _, event in ipairs(OPENING_EVENTS) do
		if OPENING.EVENTS[event] then
			step = event
		end
	end
	local first = self:firstBuild()
	return string.format(
		"opening road %d %s | build %s %.2f | advantage %.2f | air %s",
		OPENING.road,
		OPENING.over and "over" or "at " .. step,
		first and first.name or "-",
		first and first.score or 0,
		self.VALUES.advantage or 0,
		self.air or "off"
	)
end

-- the stats

--"[SGO tactic] team=1 frame=900 who=lab:600 chose=batch:light top=batch:light:0.62,batch:builder:0.40,...
--why=armyShare:0.31>0.95,...": the considerations of the first of LIST (of family, if given)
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
	for n = 1, #first.OPTION.CONSIDERATIONS do
		WHY[n] = string.format("%s:%.2f>%.2f", first.NAMES[n], first.VALUES[n], first.RESULTS[n])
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

function TacticTM:towerCount() --the towers of ours, built or under way
	local count = 0
	for _ in pairs(self.TOWERS) do
		count = count + 1
	end
	return count
end

function TacticTM:writeSummary() --the inputs that tell how the team goes
	local VALUES = self.VALUES
	Spring.Echo(
		string.format(
			"[SGO tactic] team=%d frame=%d summary army_share=%.2f defence_share=%.2f defence_need=%.2f towers=%d"
				.. " advantage=%.2f least=G:%d,A:%d air=%s builders=%d fighters=%d scouts=%d nanos=%d"
				.. " defences=%d force=%d base_threat=%d unscouted=%.2f metal_level=%.2f energy_level=%.2f"
				.. " energy_ahead=%.2f lab_builders=%.2f radar_gaps=%d storages=%d mstorages=%d converted=%.2f",
			self.teamId,
			self.valuesFrame,
			VALUES.armyShare,
			VALUES.defenceShare,
			VALUES.defenceNeed,
			self:towerCount(),
			VALUES.advantage,
			self.LEAST.G,
			self.LEAST.A,
			self.air or "off",
			VALUES.builders,
			VALUES.fighters,
			VALUES.scouts,
			VALUES.nanos,
			VALUES.defences,
			VALUES.armyForce,
			VALUES.baseThreat,
			VALUES.unscouted,
			VALUES.metalLevel,
			VALUES.energyLevel,
			VALUES.energyAhead,
			VALUES.labBuilders,
			VALUES.radarGaps,
			VALUES.storages,
			VALUES.mstorages,
			math.min(VALUES.converted, 99)
		)
	)
end

--"[SGO opening] team=1 road=2 frame=900 event=builder1 commander=frontMex+frontTower builder1=energyShort+assistLab
--builder2=- builder3=- lab=never/1": the program of every executor after an event (- none: the utility)
function TacticTM:openingLine(event)
	if not STATS then
		return
	end
	local OPENING, PARTS = self.OPENING, {}
	for n, who in ipairs(EXECUTORS) do
		local STEP = not OPENING.over and self:stepOf(who)
		local program = "-"
		if STEP and who == "lab" then
			program = STEP.wait .. "/" .. OPENING.batch
		elseif STEP and STEP.JOBS then
			program = table.concat(STEP.JOBS, "+")
		end
		PARTS[n] = who .. "=" .. program
	end
	Spring.Echo(
		string.format(
			"[SGO opening] team=%d road=%d frame=%d event=%s over=%s %s",
			self.teamId,
			OPENING.road,
			spGetGameFrame(),
			event,
			tostring(OPENING.over),
			table.concat(PARTS, " ")
		)
	)
end

function TacticTM:jobLine(who, unitID, job) --what an executor of the opening does
	if not STATS then
		return
	end
	Spring.Echo(
		string.format(
			"[SGO opening] team=%d road=%d frame=%d who=%s unit=%d job=%s",
			self.teamId,
			self.OPENING.road,
			spGetGameFrame(),
			who,
			unitID,
			job
		)
	)
end

function TacticTM:OpeningLine(builder, job) --for BuildersTM: a builder of the opening took a job
	self:jobLine(self:OpeningSlot(builder) or "-", builder.id, job)
end

shard_include("tactic_labs")
