shard_include("openings")
shard_include("toolbox")
shard_include("debug_gm")

--what the team does, as a utility AI: every option (a building, a lot of the labs, what the army does) has a few
--considerations, each a datum passed through a curve from 0 to 1; its score is their product by the weight of the
--option in the profile of the team, and a consideration at 0 is a veto. The intents are the options by score. The
--executors do them and do not decide: a builder takes the first intent to build that it can do (BuildersTM), a lab
--(LabsTM) and a squad of the army (MilitaryTM) pick theirs here; a lab keeps it while it is not beaten by more than
--COMMIT, a squad until its mission is over
TacticTM = class(Module)

--TEMPORARY, all the numbers: a first tuning, to be measured. The starting values of the economy come from the rules of
--STAI (STAI/taskshst.lua, startRolesParams; STAI/labsbst.lua, countCheck): a threshold of STAI is the middle of a curve,
--an "or" of STAI a consideration any
local COMMIT = 0.3 --@tune 0.15 0.6 an intent of a lab or of a group is left for another whose score is this part over it
local ARMY_MINUTES = 3 --@tune 2 6 the window of the shares of the metal spent and of the energy a metal, in minutes of game
local ENERGY_PER_METAL = 10 --@tune 5 20 the energy a metal of what is built, before anything is finished
local AIR_SCOUT_SHARE = 0.5 --@tune 0.25 1 the scouts of the air wanted over the ones of the ground (T81, the user: 0.5)
local RADAR_PLANES = 1 --@tune 1 3 the radar planes wanted (T81, the user: few)
--energy storages at most: STORAGE_LEAST, and one more for every 1 / STORAGE_PER_WIND of the spread of the wind of the
--map (Game.windMax - Game.windMin): the wind makes the energy go up and down
local STORAGE_LEAST = 1 --@tune 1 2
local STORAGE_PER_WIND = 0.1 --@tune 0.05 0.2
local MSTORAGE_MOST = 1 --@tune 1 2 metal storages at most (STAI _mstor_: 1)
--builders wanted for a lab: the units that fight of the mobility and of the level of its builders over K, between
--BUILDERS_MIN and BUILDERS_MAX (STAI: techs, numeric min 1, mtype 5, max 3; the user: 3 to 7, more than 10 is wrong)
local K_T1 = 5 --@tune 3 10
local K_T2 = 7 --@tune 4 14
local BUILDERS_MIN = 1 --@tune 1 2
local BUILDERS_MAX = 7 --@tune 4 10
local RADAR_LEAST = 1000 --@tune 500 2000 elmos of radar from which a building of ours is a radar for the cover of the extractors
--the energy level of the radar is this more while we know little (T79, the user: "more radars"; a radar costs little,
--and the interposition, the hunts, the scouts and the raids live on what we see): radarEnergy
local RADAR_EARLY = 0.3 --@tune 0.1 0.5
--the advantage: the metal of our army, alive or in a lab, over the metal of the mobile enemies that shoot, seen or
--guessed on the radar, and of the ones seen before that the memory of EnemyAM still holds (RememberedMetal), both with
--ADVANTAGE_EVEN more: about 1 while both are small. The user: ahead, no towers; behind, towers, and the eco before the
--army
local ADVANTAGE_EVEN = 300 --@tune 150 600
--curves from 0 to 1 of a datum x. linear: 0 at from, 1 at to; inverse: the other way; soft: as linear, smooth at both
--ends; logistic: 1/2 at mid, slope the steepness. floor (optional) is the least a curve gives: over 0, it is no veto;
--ceiling (optional, 1 if not given) the most, for an option inside another (the hold in military:defense).
--A consideration any is the most of its considerations (an "or"), all is their product (an "and"); both with a floor
--the metal in excess that lasts, the strong consideration of the level 2 (the user, T57c): it stays high in the
--storage and more is made than spent; either alone is the metal of the start, or noise on an empty storage (Comet,
--T57c). Of lab:t2 and of the advanced nuclei (tactic_t2.lua)
local METAL_HELD = {
	all = {
		{ input = "metalHeld", curve = "linear", from = 0.3, to = 0.6 },
		{ input = "metalSurplus", curve = "linear", from = 1.05, to = 1.3 },
	},
}
--the energy is needed (STAI _fus_: E.income < E.usage * 1.25 or E.full < 0.5; the user: under the use or under 25%)
local ENERGY_NEEDED = {
	any = {
		{ input = "energyFlow", curve = "inverse", from = 0.95, to = 1.1 },
		{ input = "energyLevel", curve = "inverse", from = 0.2, to = 0.3 },
	},
}
TacticTM.METAL_HELD, TacticTM.ENERGY_NEEDED = METAL_HELD, ENERGY_NEEDED
--the options: family build (job: what BuildersTM builds, pending: how many may be under way at once, pendingShort
--while the energy is short), batch (type: the purpose of LotsGM; which unit is for CompositionTM). The family military
--(mode: the mission of MilitaryTM) is added by the files of the missions (AddOption), with their inputs (AddInput)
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
			{ input = "metalIncome", curve = "soft", from = 12, to = 18 }, --DSD (T57b): 8-25 by minute 10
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
			{ input = "energyIncome", curve = "soft", from = 250, to = 350 }, --DSD (T57b): at most 410 by minute 15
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
		--STAI _radar_: E.full > 0.5, near the extractors, away from the other radars. T79: the gaps are the anchors and
		--the entries too, and the energy asked is less while we know little (radarEnergy)
		CONSIDERATIONS = {
			{ input = "radarGaps", curve = "linear", from = 0, to = 3 },
			{ input = "radarEnergy", curve = "linear", from = 0.4, to = 0.6 },
		},
	},
	{
		name = "defence",
		family = "build",
		job = "defence",
		pending = 2,
		CONSIDERATIONS = {
			--the share of the defence over its target: a veto from 1.4 on, and with no target
			{ input = "defenceQuota", curve = "inverse", from = 0.6, to = 1.4 },
			{ input = "defenceNeed", curve = "linear", from = 0, to = 0.3 }, --the score of the best point
			{ input = "metalLevel", curve = "linear", from = 0, to = 0.2, floor = 0.3 },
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
		name = "lab:role",
		family = "build",
		job = "rolelab",
		pending = 1,
		CONSIDERATIONS = { --the lab of a role whose flag is at its LAB_MIN and that has none (tactic_roles.lua)
			{ input = "roleLab", curve = "linear", from = 0, to = 1 },
		},
	},
	{
		name = "lab:t2",
		family = "build",
		job = "t2lab",
		pending = 1,
		CONSIDERATIONS = { --the user: on the metal in excess that lasts; the incomes only lower it (STAI labshst.lua:
			--E.income 600 over the one of the last lab; needT2: M.income > 20 and E.income > 800)
			{ input = "t2Labs", curve = "inverse", from = 0, to = 1 }, --one advanced lab, once for now
			METAL_HELD,
			{ input = "metalIncome", curve = "soft", from = 8, to = 14, floor = 0.7 }, --DSD (T57b): 8-25 by minute 10
			{ input = "energyIncome", curve = "soft", from = 150, to = 300, floor = 0.7 }, --DSD: at most 410 by 15
			--the user: no T2 when the base is about to fall, the threat on it over our force; a bit behind but safe, T2
			{ input = "baseDanger", curve = "inverse", from = 1, to = 1.5 },
		},
	},
	{
		name = "mex2",
		family = "build",
		job = "mex2",
		pending = 2,
		CONSIDERATIONS = { --the advanced builders put advanced extractors on ours, the closest and safest first
			{ input = "upgrades", curve = "linear", from = 0, to = 2 },
			{ input = "energyLevel", curve = "linear", from = 0.1, to = 0.3, floor = 0.4 },
		},
	},
	{
		name = "fusion",
		family = "build",
		job = "fusion",
		pending = 1,
		CONSIDERATIONS = { --the energy is needed, or the advanced nucleus that we fill wants its first fusions
			{ input = "t2Builders", curve = "linear", from = 0, to = 1 }, --only the advanced builders make it
			{ any = { ENERGY_NEEDED, { input = "nucleusFusion", curve = "linear", from = 0, to = 1 } } },
			{ input = "metalLevel", curve = "linear", from = 0.05, to = 0.3, floor = 0.5 },
		},
	},
	{
		name = "aconverter",
		family = "build",
		job = "aconverter",
		pending = 1,
		CONSIDERATIONS = { --the rule of the converters of level 1, on the converters of both levels
			{ input = "t2Builders", curve = "linear", from = 0, to = 1 },
			{ input = "energyFlow", curve = "linear", from = 1.15, to = 1.35 },
			{ input = "energyLevel", curve = "linear", from = 0.85, to = 0.95 },
			{ input = "energyIncome", curve = "soft", from = 250, to = 350 }, --DSD (T57b): at most 410 by minute 15
			{ input = "aconverted", curve = "inverse", from = 0.7, to = 0.8 },
			--the coordinator: in the C cells of the advanced nucleus that we fill, once its nanos are all there
			{ input = "nucleusConverters", curve = "linear", from = 0, to = 1 },
		},
	},
	{
		name = "nucleus:nano",
		family = "build",
		job = "anano",
		pending = 2,
		CONSIDERATIONS = { --the cell N of the advanced nucleus that we fill, after its fusions, while the energy holds
			{ input = "nucleusNanos", curve = "linear", from = 0, to = 1 },
			{ input = "energyLevel", curve = "linear", from = 0.25, to = 0.35 }, --as buildpower
		},
	},
	{
		name = "order",
		family = "build",
		job = "order",
		pending = 1,
		CONSIDERATIONS = { --an order of StrategyAM or of the role that a builder may do (tactic_orders.lua); its weight is
			--of the level of the first one (ORDER_WEIGHTS), not of the profile
			{ input = "orders", curve = "linear", from = 0, to = 1 },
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
			--the army of the labs of the role of the lab that asks over its part of the flags (tactic_roles.lua)
			{ input = "labRoleQuota", curve = "inverse", from = 1, to = 1.5 },
		},
	},
	{
		name = "batch:scout",
		family = "batch",
		type = "scout",
		CONSIDERATIONS = {
			--the scouts over the ones wanted (MilitaryTM:ScoutWant, T79: more while we know little); before T79, scouts from
			--0 to 3
			{ input = "scoutRatio", curve = "inverse", from = 0, to = 1 },
			{ input = "unscouted", curve = "linear", from = 0, to = 0.3, floor = 0.2 },
			{ input = "armyQuota", curve = "inverse", from = 0.6, to = 1.4, floor = 0.5 },
		},
	},
}

--of every role: the weight of every option (an option without one is not done); the shares of the metal spent that
--the team aims at, in the opening and after it (the user, 7, 9 and 10 December 2026: eco, defence, army). The one of
--the defence is a target to spend (the user: "if you have a budget of 20%, use it in the best place"): the option
--defence is wanted fully under 0.6 of it, half at it, never from 1.4 of it (defenceQuota), where the points of StaticTM
--want towers. The layer of the threat that is never under its least. The team mixes them by its flags (tactic_roles.lua).
--The weights of a role are the ones of generalist with its own options up (TEMPORARY, to be measured):
--front: the army and the lots of the army 1.3, the towers 1.2 (it holds the lane), lab:t2 2 (its army comes first);
--air: the lots 1.3 (they go to the lab of planes, split by the flags), lab:role 2 (the lab of planes), the towers 0.8;
--eco: the economy 1.2 to 1.3, lab:t2 3 and its builders 1.3, the army 0.6, the towers 0.8 (its defence is its share);
--water: as front, lab:role 2 (the shipyard)
local GENERALIST = {
	mex = 0.8,
	energy = 1,
	storage = 0.7,
	mstorage = 0.6,
	converter = 0.6,
	buildpower = 0.9,
	radar = 0.8, --T79: more radars (0.5 before)
	defence = 1,
	lab = 1,
	["lab:role"] = 1,
	["lab:t2"] = 2.5,
	mex2 = 0.9,
	fusion = 1,
	aconverter = 0.6,
	["nucleus:nano"] = 0.9,
	order = 1,
	["batch:builder"] = 1,
	["batch:army"] = 1,
	["batch:scout"] = 1,
	["military:attack"] = 1,
	["military:defense"] = 1.2,
	["military:raid"] = 1.5, --T78: the raiders raid while there is a target or a builder to escort
	["military:airpatrol"] = 2, --T81: the fighters and the bombers have missions of their own, first
	["military:bomb"] = 2,
}
local OPENING_SHARES = { eco = 0.4, defence = 0.2, army = 0.4 } --the same for every role (the user)

local function profile(eco, defence, army, MORE) --generalist with the weights of MORE instead
	local WEIGHTS = {}
	for name, weight in pairs(GENERALIST) do
		WEIGHTS[name] = MORE[name] or weight
	end
	return {
		SHARES = { opening = OPENING_SHARES, after = { eco = eco, defence = defence, army = army } },
		layer = "G",
		WEIGHTS = WEIGHTS,
	}
end

local PROFILES = {
	generalist = profile(0.4, 0.2, 0.4, {}),
	front = profile(0.3, 0.2, 0.5, {
		["batch:army"] = 1.3,
		["military:attack"] = 1.3,
		defence = 1.2,
		["lab:t2"] = 2,
	}),
	air = profile(0.3, 0.15, 0.55, { ["batch:army"] = 1.3, ["batch:scout"] = 1.2, ["lab:role"] = 2, defence = 0.8 }),
	eco = profile(0.8, 0.1, 0.1, {
		mex = 1.2,
		energy = 1.2,
		storage = 0.9,
		mstorage = 0.8,
		converter = 0.8,
		buildpower = 1.2,
		["lab:t2"] = 3,
		mex2 = 1.2,
		fusion = 1.3,
		aconverter = 0.8,
		["nucleus:nano"] = 1.2,
		["batch:builder"] = 1.3,
		["batch:army"] = 0.6,
		["military:attack"] = 0.6,
		defence = 0.8,
	}),
	water = profile(0.3, 0.15, 0.55, {
		["batch:army"] = 1.3,
		["military:attack"] = 1.3,
		defence = 1.2,
		["lab:role"] = 2,
		["lab:t2"] = 2,
	}),
}
TacticTM.PROFILES = PROFILES

--the inputs that depend on the group of the army that asks: the others are the same for the whole team
--(or of the lab that asks: labBuilders)
---@type table<string, boolean>
local GROUP_INPUTS = { labBuilders = true, labRoleQuota = true, scoutRatio = true } --and the ones of MilitaryTM (AddInput)
--the inputs in the order they are worked out: defendRatio and baseDanger read baseThreat, storagesLeft storages,
--energyAhead the window that armyShare moves, the quotas the shares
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
	"aconverted",
	"nanos",
	"defences",
	"builders",
	"scouts",
	"scoutRatio",
	"fighters",
	"advantage",
	"armyShare",
	"defenceShare",
	"armyQuota",
	"defenceQuota",
	"energyAhead",
	"unscouted",
	"radarGaps",
	"radarEnergy",
	"defenceNeed",
	"labBuilders",
	"labRoleQuota",
	"newLab",
	"roleLab",
	"baseThreat",
	"baseDanger",
	"t2Labs",
	"t2Builders",
	"metalHeld",
	"metalSurplus",
	"nucleusStep",
	"nucleusFusion",
	"nucleusNanos",
	"nucleusConverters",
	"upgrades",
	"orders",
} ---@type string[] then the inputs of AddInput, in the order they come
---@type table<string, boolean> the purposes of LotsGM that fight
local FIGHTING = { scout = true, army = true }
local MINUTE = 1800 --frames
--frames between two summaries [SGO tactic]; with DebugGM.LINES.tacticStats, a line [SGO tactic] when the choice of an
--executor changes (the first three options, their scores, the considerations of the first) and a line [SGO opening] at
--every event of the opening and every job of its executors
local STATS_FRAMES = 1800
--the executors of the opening, for its lines
local EXECUTORS = { "commander", "builder1", "builder2", "builder3", "lab" } ---@type string[]
--the slots of the builders of the labs in the opening: a builder out takes the lowest that no builder alive holds
local SLOTS = { "builder1", "builder2", "builder3" } ---@type string[]

local spGetGameFrame = Spring.GetGameFrame
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetUnitPosition = Spring.GetUnitPosition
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
	return floor + ((C.ceiling or 1) - floor) * CURVES[C.curve](C, x)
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
	self:initRoles()
	self.VALUES = {} ---@type table<string, number> input -> its value for the team, at valuesFrame
	self.valuesFrame = -1 ---@type integer
	self.INPUT_FRAME = {} ---@type table<string, integer?> input -> the frame it was worked out alone at (Input)
	self.INTENTS = {} ---@type table[] the options scored for the team, the highest first
	self.intentCount = 0 ---@type integer the ones over 0
	self.FAMILIES = {} ---@type table<string, table[]> family -> its options, scored for who picks
	for rank, OPTION in ipairs(OPTIONS) do
		self.INTENTS[#self.INTENTS + 1] = self:newRecord(OPTION, rank)
		local LIST = self.FAMILIES[OPTION.family] or {}
		self.FAMILIES[OPTION.family] = LIST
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
	self.GAPS = {} ---@type number[] x, z of the extractors and points of ours out of radar, in a row
	self.gapCount = 0 ---@type integer
	self.BUILDERS = { who = "builders" } --who the line of the builders is about
	self.nextStats = STATS_FRAMES ---@type integer
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.DRAW_POS = { x = 0, z = 0 } ---@type table
	local wind = (Game.windMax or 0) - (Game.windMin or 0)
	self.storageMost = STORAGE_LEAST + math.floor(wind * STORAGE_PER_WIND) ---@type integer energy storages at most
	self:initOpening()
	self:initLabs()
	self:initZones()
	self:initT2()
	self:initOrders()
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

function TacticTM:Release(who) --its intent is over (done or failed), or who is dead: the next pick is a new one
	self.CHOSEN[who], self.FAILED[who] = nil, nil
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
	self:watchRoles()
	self:watchOrders()
	local first = self:firstBuild()
	self:refresh(true)
	local now = self:firstBuild()
	if DebugGM.LINES.tacticStats and now ~= first and now then
		self:writeLine(self.BUILDERS, now, self.INTENTS, "build")
	end
	self:watchOpening()
	self:watchNuclei()
	self:watchGift()
	self:lookZones()
	self:DrawDebug()
	if DebugGM.LINES.tacticStats and self.valuesFrame >= self.nextStats then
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

--the inputs of the team and the intents, once a frame unless forced
function TacticTM:refresh(force)
	local frame = spGetGameFrame()
	if not force and frame == self.valuesFrame then
		return
	end
	self.valuesFrame = frame
	local VALUES, INPUTS, AT = self.VALUES, self.INPUTS, self.INPUT_FRAME
	for _, name in ipairs(INPUT_ORDER) do --but the ones worked out alone in the frame (Input), unless forced
		if force or AT[name] ~= frame then
			VALUES[name] = (INPUTS[name] --[[@as fun(self: table): number]])(self)
		end
	end
	local short = self.ai.economytm:EnergyShort()
	self.WEIGHTS.order = self:OrderWeight()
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

--the value of an input of the team, worked out once a frame: of the refresh of the frame if there was one, else of
--this input alone, that the refresh of the frame does not work out again. For who reads one input and needs no intent
--(an input with no effect on the others: not armyShare)
function TacticTM:Input(name)
	local frame = spGetGameFrame()
	if frame ~= self.valuesFrame and frame ~= self.INPUT_FRAME[name] then
		self.VALUES[name] = (self.INPUTS[name] --[[@as fun(self: table): number]])(self)
		self.INPUT_FRAME[name] = frame
	end
	return self.VALUES[name]
end

function TacticTM:scoreFamily(family, CONTEXT) --its records scored for CONTEXT, the highest first
	self:refresh(false)
	local LIST = self.FAMILIES[family]
	if not LIST then --no option of the family is there
		LIST = {}
		self.FAMILIES[family] = LIST
	end
	for n = 1, #LIST do
		self:score(LIST[n], CONTEXT)
	end
	self:sort(LIST)
	return LIST
end

--the product of the considerations by the weight of the profile; the inputs of a group or a lab from CONTEXT. 0 for
--what an urgent order stops (EconomyTM:Blocked) and what a drastic action leaves out (RoleVeto)
function TacticTM:score(RECORD, CONTEXT)
	local score = self.WEIGHTS[RECORD.name] or 0
	if self:Stopped(RECORD) then
		score = 0
	end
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
		if DebugGM.LINES.tacticStats then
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
		SLOT_OF = {}, --unit ID of a builder of the lab alive -> builder1, builder2, builder3 (SLOTS)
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

--a builder of the labs is out: it takes the lowest slot free (SLOTS), each its event; a slot is free again when its
--builder dies, and the next one out takes its jobs. True if it took one: then BuildersTM gives it its job before the
--others look again (OpeningChanged)
function TacticTM:BuilderOut(builder)
	local OPENING = self.OPENING
	if OPENING.over or builder.isCommander or OPENING.SLOT_OF[builder.id] then
		return false
	end
	local slot = self:freeSlot()
	if not slot then
		return false
	end
	OPENING.builders = OPENING.builders + 1
	OPENING.SLOT_OF[builder.id] = slot
	OPENING.EVENTS[slot] = true
	self:openingLine(slot)
	return true
end

function TacticTM:freeSlot() --the lowest of SLOTS that no builder alive holds; nil if none
	for _, slot in ipairs(SLOTS) do
		local held = false
		for _, other in pairs(self.OPENING.SLOT_OF) do
			held = held or other == slot
		end
		if not held then
			return slot
		end
	end
	return nil
end

--a nano turret of ours died before it was finished: nobody helped it, it decayed or it was killed. Without the event
--nano the opening is over; the utility asks for the nano
function TacticTM:NanoLost()
	if not self.OPENING.EVENTS.nano then
		self:EndOpening("nano lost")
	end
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
		local BATCH = QUEUE[OPENING.batch] --[[@as table]]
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

function TacticTM:LabStopped(rec) --the lab waits: as LabWait, or while an urgent order stops every other spending
	return self:LabWait(rec) or self.ai.economytm:Blocked()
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

--the scouts over the ones wanted (MilitaryTM:ScoutWant); of the lab that asks, of the kind it makes (T81, LabsTM:
--ScoutKind): of the ground over the ones wanted, of the air over AIR_SCOUT_SHARE of them, radar planes over RADAR_PLANES
function INPUTS.scoutRatio(self, rec)
	local want = math.max(self.ai.militarytm:ScoutWant(), 1)
	if not (rec and rec.BATCHES) then
		return self.VALUES.scouts / want
	end
	local labstm = self.ai.labstm
	local kind = labstm:ScoutKindOfLab(rec)
	if kind == "air" then
		return labstm:Scouts("air") / (AIR_SCOUT_SHARE * want)
	elseif kind == "radar" then
		return labstm:Scouts("radar") / RADAR_PLANES
	end
	return labstm:Scouts("ground") / want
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

function INPUTS.unscouted(self) --the part of the cells not seen for a while, at the last sweep of ScoutedAM
	return self.ai.scoutedam:Unscouted()
end

--a radar of ours, built or under way (the buildings of the team with RADAR in the register of AlliesAM, with a reach
--of RADAR_LEAST or more), reaches x, z
function TacticTM:InRadar(x, z)
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "RADAR")) do
		local reach = CARD.UNIT.radarDistance
		if reach >= RADAR_LEAST and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach * reach then
			return true
		end
	end
	return false
end

--our radars, built or under way, that count for InRadar
function TacticTM:Radars()
	local count = 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "RADAR")) do
		if CARD.UNIT.radarDistance >= RADAR_LEAST then
			count = count + 1
		end
	end
	return count
end

local function addGap(self, x, z)
	if not self:InRadar(x, z) then
		local GAPS, n = self.GAPS, self.gapCount + 1
		GAPS[2 * n - 1], GAPS[2 * n], self.gapCount = x, z, n
	end
end

--our extractors, the points of ControlAM ours or contested, the anchors of the defence (MilitaryTM: the base, the points
--held, the holes of the traffic, the zones, the radials) and the entries of StaticAM in our territory or contested
--(toward the enemy) that no radar of ours reaches: their places in GAPS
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
	local militarytm = self.ai.militarytm
	local ANCHORS = militarytm.ANCHORS
	for k = 1, ANCHORS and militarytm:Anchors() or 0 do
		addGap(self, ANCHORS[k].x, ANCHORS[k].z)
	end
	local staticam, controlam, CELLS = self.ai.staticam, self.ai.controlam, self.ai.gridgm.CELLS
	for _, i in ipairs(staticam.Entries and staticam:Entries() or {}) do
		local territory = controlam:TerritoryAt("G", i)
		if territory == "ours" or territory == "contested" then
			addGap(self, CELLS[i].POS.x, CELLS[i].POS.z)
		end
	end
	return self.gapCount
end

--the energy level, RADAR_EARLY more while we know little (1 - MilitaryTM:Known())
function INPUTS.radarEnergy(self)
	return self.VALUES.energyLevel + RADAR_EARLY * (1 - self.ai.militarytm:Known())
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

--the score of the best point to defend (StaticTM), 0 if none
function INPUTS.defenceNeed(self)
	return self.ai.statictm:Need()
end

TacticTM.INPUTS = INPUTS

--an option of another module (the missions of MilitaryTM), before the Init of TacticTM: after the ones here, in the
--order they come; one of the same name takes its place
function TacticTM.AddOption(OPTION)
	for n, OTHER in ipairs(OPTIONS) do
		if OTHER.name == OPTION.name then
			OPTIONS[n] = OPTION
			return
		end
	end
	OPTIONS[#OPTIONS + 1] = OPTION
end

--an input of another module, worked out after the ones here, in the order they come; perGroup if it depends on who
--picks (its CONTEXT)
function TacticTM.AddInput(name, INPUT, perGroup)
	INPUTS[name] = INPUT
	GROUP_INPUTS[name] = perGroup or nil
	for _, other in ipairs(INPUT_ORDER) do
		if other == name then
			return
		end
	end
	INPUT_ORDER[#INPUT_ORDER + 1] = name
end

-- the shares

---@return table
function TacticTM:Shares() --the shares of the metal spent that the team aims at now: eco, defence, army
	return self.OPENING.over and self.PROFILE.SHARES.after or self.PROFILE.SHARES.opening
end

-- the events: the metal and the energy of the units finished, the radars

function TacticTM:UnitCreated(unit, unitDefId, teamId, builderId)
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	if teamId ~= self.teamId or not UNIT then
		return
	end
	local unitID = unit:ID()
	self:roleCreated(UNIT, builderId)
	self:orderCreated(unitID, unitDefId, builderId)
	if not UNIT.isImmobile then
		return
	end
	self:zoneCreated(UNIT)
	self:t2Created(unitID, unitDefId)
end

function TacticTM:UnitDead(unit)
	local unitID = unit:ID()
	self.OPENING.SLOT_OF[unitID] = nil
	self.OUT_OF_SHARE[unitID] = nil
	self:zoneDead(unitID)
	self:t2Dead(unitID)
	self:roleDead(unitID)
	self:orderDead(unitID)
end

--a unit of ours finished: it is there, and what it cost is spent
function TacticTM:UnitBuilt(unit, unitDefId, teamId)
	if teamId ~= self.teamId then
		return
	end
	self:unitArrived(unit:ID(), unitDefId)
	self:countSpent(unit:ID(), unitDefId)
end

--a unit that changed team is new to us, as the framework tells it (AIBase:UnitGiven); finished, it is there, but no
--metal was spent on it: it is not in the shares
function TacticTM:UnitGiven(unit, unitDefId, teamId)
	self:UnitCreated(unit, unitDefId, teamId)
	local CARD = self.ai.alliesam:Unit(unit:ID()) ---@type table?
	if CARD and CARD.team == self.teamId and CARD.finished then
		self:unitArrived(unit:ID(), unitDefId)
	end
end

--a unit of ours finished, built or given: its zone, the level 2, the black box, the order that asked for it
function TacticTM:unitArrived(unitID, unitDefId)
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	if UNIT and UNIT.isImmobile then
		self:zoneBuilt(unitID, UNIT)
		self:t2Built(unitDefId)
		if DebugGM.BLACKBOX and StaticTM.IsTower(UNIT) then
			self:bbTower(unitID, UNIT)
		end
	end
	self:orderBuilt(unitID)
end

--the metal and the energy of a unit of ours built, in the window of the shares; the tower and the radar of the base
--of the opening are eco, not defence
function TacticTM:countSpent(unitID, unitDefId)
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	local metal = UNIT and UNIT.metalCost or 0
	if metal <= 0 then
		return
	end
	local n = self.spentLast + 1
	local purpose = self.ai.lotsgm:PurposeOf(unitDefId)
	local army = purpose ~= nil and FIGHTING[purpose] == true
	local energy = UNIT and UNIT.energyCost or 0
	local defence = UNIT ~= nil and StaticTM.IsTower(UNIT) and not self.OUT_OF_SHARE[unitID]
	self.SPENT_FRAME[n], self.SPENT_METAL[n], self.SPENT_ARMY[n] = spGetGameFrame(), metal, army
	self.SPENT_ENERGY[n], self.SPENT_DEFENCE[n] = energy, defence
	self.spentLast = n
	self.spentAll = self.spentAll + metal
	self.spentArmy = self.spentArmy + (army and metal or 0)
	self.spentDefence = self.spentDefence + (defence and metal or 0)
	self.spentEnergy = self.spentEnergy + energy
end

function TacticTM:bbTower(unitID, UNIT) --the black box (DebugGM.BLACKBOX): a tower of ours finished, and where
	local x, _, z = spGetUnitPosition(unitID)
	if x then
		local where = self.ai.controlam:WhereFor(self.teamId, x, z, false) or "out"
		local text = string.format("def=%s x=%d z=%d where=%s", UNIT.name, x, z, where)
		DebugGM.BB(spGetGameFrame(), self.teamId, "tower", text)
	end
end

-- debug drawing: the decisions

local COLOURS = Toolbox.COLOURS
local CHANNEL = DebugGM.CHANNELS.tactictm ---@type integer of the drawings
--the events of the opening in the order they come, for its state
local OPENING_EVENTS = { "start", "lab", "builder1", "energyUp", "builder2", "builder3", "nano", "llt" } ---@type string[]

--the state of the opening and the first option to build, with the advantage, on the base; the zones of the expansion
function TacticTM:DrawDebug()
	if not DebugGM.Clear(self) then
		return
	end
	local baseX, baseZ = self.ai.buildingstm:BaseCentre()
	if baseX then
		local POS = self.DRAW_POS
		POS.x, POS.z = baseX, baseZ
		self.map:DrawPoint(POS, COLOURS.white, self:stateText(), CHANNEL)
	end
	self:drawZones(self.DRAW_POS)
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
		self.ai.statictm.air or "off"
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

function TacticTM:writeSummary() --the inputs that tell how the team goes
	local VALUES = self.VALUES
	local statictm = self.ai.statictm ---@type table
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
			statictm:towerCount(),
			VALUES.advantage,
			statictm.LEAST.G,
			statictm.LEAST.A,
			statictm.air or "off",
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
	if not DebugGM.LINES.tacticStats then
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
	if not DebugGM.LINES.tacticStats then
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
shard_include("tactic_zones")
shard_include("tactic_t2")
shard_include("tactic_roles")
shard_include("tactic_orders")
