shard_include("openings")
shard_include("schedule")
shard_include("toolbox")
shard_include("debug_gm")
shard_include("chooser")
shard_include("faction_lists")
shard_include("build_priority")

--what the team does with its economy (order 89, pandaro: "they are not tactical choices, they are merely economic ones"),
--as a utility AI (Chooser). The economy is split in three: EconomyTM measures, ManagementTM chooses what, BuildersTM decides who
--and how (and PlacementTM where). Here: the options of the extractors, the energy, the storages, the converters and the nano
--turrets; the opening (Openings), all of it; which energy, and when a builder of level 1 makes it (RoleEnergy); the
--order of the economy of level 2 (T2EcoJobs), the advanced fusion and the big yards (YardFree); who builds first
--when the metal is short (management_priority.lua). The old energy to reclaim: NanosTM
ManagementTM = class(Chooser)

--TEMPORARY, all the numbers: a first tuning, to be measured. The starting values of the economy come from the rules of
--STAI (STAI/taskshst.lua, startRolesParams): a threshold of STAI is the middle of a curve, an "or" of STAI a
--consideration any
--order 109 (pandaro): the storage of the energy under ENERGY_ENOUGH, energy; over it, converters, of both levels. The
--converters of the game (game_energy_conversion.lua) turn only the energy over 75% of the storage, so while they are
--enough they hold it there, and energy is what is needed: it goes over ENERGY_ENOUGH only when they are too few. The
--energy of level 1 also asks (order 52) that the energy asked (with what the converters may eat, energyAsk) is at least
--ENERGY_ASK times the income (energyWanted)
local ENERGY_ASK = 1.1 --@tune 1 1.3
local ENERGY_ENOUGH = 0.8 --@tune 0.76 0.95
--the storage is full for who only wants the energy to be there: the energy storages, the nano turrets that reclaim
--(NanosTM), the units of the list that ask it (LabsTM). Over ENERGY_ENOUGH the converters would keep them off
local ENERGY_FULL = 0.75 --@tune 0.5 0.9
ManagementTM.ENERGY_FULL = ENERGY_FULL
--order 58 (pandaro): with a fusion of ours finished and alive, the energy of level 1 only under FUSION_ENERGY_LOW of the
--storage (energyWanted), and only the solar; with an eco builder of level 2 alive the converters of level 1 only over
--T2_CONVERTER_FULL (converterOver)
local FUSION_ENERGY_LOW = 0.05 --@tune 0.02 0.1
local T2_CONVERTER_FULL = 0.95 --@tune 0.9 0.98
--order 83 (pandaro): an energy storage of level 1 for every STORAGE_STEP of energy income, the first at STORAGE_FIRST,
--at most STORAGE_MOST (storagesLeft); it comes with the storage over ENERGY_FULL, before the converter
--(storageDue)
local STORAGE_FIRST = 250
local STORAGE_STEP = 500
local STORAGE_MOST = 2
--a metal storage, of STAI (_mstor_, decision 60): the metal level over MSTORAGE_METAL_LEVEL, its income over
--MSTORAGE_METAL_INCOME and the energy income over MSTORAGE_ENERGY_INCOME, while fewer than MSTORAGE_MOST: no curve
local MSTORAGE_METAL_LEVEL = 0.9 --@tune 0.5 0.9
local MSTORAGE_METAL_INCOME = 20 --@tune 10 40
local MSTORAGE_ENERGY_INCOME = 200 --@tune 100 400
local MSTORAGE_MOST = 1 --@tune 1 2
--order 82 (pandaro): one nano turret of the base for every NANO_INCOME of metal income, the same for every side (nanoRoom)
local NANO_INCOME = 10 --@tune 5 20
--order 141 (pandaro): or, whatever comes in, one with the metal and the energy both stored over this part (nanoStored)
local NANO_STORED = 0.25
--the first of the two rules of the nano turrets, by what comes in. STAI _nano_: (E.full > 0.3 and M.full > 0.3 and
--M.income > 10 and E.income > 100) or (no nano and M.income > 10 and E.income > 60); order 82 (pandaro): not the metal
--stored, and one nano turret for every NANO_INCOME of metal income
local NANO_BY_INCOME = {
	all = {
		{ input = "metalIncome", curve = "soft", from = 8, to = 12 },
		{ input = "nanoRoom", curve = "linear", from = 0, to = 1 },
		{
			any = {
				{
					all = {
						{ input = "energyLevel", curve = "linear", from = 0.25, to = 0.35 },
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
	},
}
--the energy of a builder of level 1 after the opening, by its role (RoleEnergy), before its other jobs; no cap on how
--many make it at once: every role by the rule of the energy (order 52, pandaro: energyWanted). And every role, the user
--(decision 61: the best metal storage is the solar panel): the metal level over WALL_METAL_LEVEL and the energy level
--under WALL_ENERGY_LEVEL. Only with ENERGY_LEVELS off
local WALL_METAL_LEVEL = 0.75 --@tune 0.5 0.9
local WALL_ENERGY_LEVEL = 0.25 --@tune 0.1 0.4
--order 155 (pandaro): after the opening a level of the storage of the energy for every role, so they do not all make energy
--at once. The eco, of level 1 and 2 (ecoEnergy): under ECO_ENERGY_LOW always, up to ENERGY_ENOUGH only with the energy asked
--at least ENERGY_ASK times the income. Who expands under EXPANSION_ENERGY_LOW and a static under STATIC_ENERGY_LOW, only the
--solar and with the metal over ROLE_METAL_LEAST. A helper never, nor one of level 2 that is not the eco
local ENERGY_LEVELS = 1 --@tune 0 1 1: on; off every role by energyWanted, and the metal high with the energy low
local ECO_ENERGY_LOW = 0.5 --@tune 0.3 0.7
local EXPANSION_ENERGY_LOW = 0.1 --@tune 0.05 0.25
local STATIC_ENERGY_LOW = 0.05 --@tune 0.02 0.15
local ROLE_METAL_LEAST = 0.05 --@tune 0.02 0.2
local ROLE_ENERGY_LOW = { expansion = EXPANSION_ENERGY_LOW, static = STATIC_ENERGY_LOW } ---@type table<string, number?>
--which energy (EnergyKind): FIRST_SOLARS solars, then wind generators if the average wind of the map (EconomyTM) is over
--WIND_AVERAGE, else solars; wind generators from the start over WIND_EARLY
local WIND_AVERAGE = 7.5 --@tune 3.75 15
local WIND_EARLY = 12 --@tune 6 24
local FIRST_SOLARS = 2 --@tune 1 4
local FUSIONS_BEFORE_AFUS = 3 --@tune 2 4 fusions of ours finished before the advanced one (the user: 2 to 4)
--order 89 (pandaro): one big yard at a time a team. A big yard is a building of YARD_METAL of metal or more, by its cost,
--but the towers (category turret of ArmyGM) and the guns of LongGuns: today the fusions and the lab of level 3. Open, of any kind: started and not
--finished, or a builder of ours goes to make it (pandaro, 23 December 2026: taken holds back as started does), until it
--dies, flees or takes another job (lookYards). A second one with the metal stored over SECOND_METAL of the storage and the
--energy over SECOND_ENERGY, never a third
local YARD_METAL = 3000 --@tune 2500 5000
local SECOND_METAL = 0.9 --@tune 0.8 0.95
local SECOND_ENERGY = 0.5 --@tune 0.4 0.8
local SPOTS_COUNTED = 2 --where the curve of the input spots ends (mex): more is the same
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
		CONSIDERATIONS = {
			{ input = "energyWanted", curve = "linear", from = 0, to = 1 }, --order 52: 1 or 0 (order 58)
			{ input = "metalLevel", curve = "linear", from = 0.1, to = 0.6, floor = 0.5 },
		},
	},
	{
		name = "storage",
		family = "build",
		job = "storage",
		pending = 1,
		CONSIDERATIONS = { --order 83 (pandaro): the storage over ENERGY_FULL, while the income allows one more
			{ input = "energyOver", curve = "linear", from = 0, to = 1 },
			{ input = "storagesLeft", curve = "linear", from = 0, to = 1 },
		},
	},
	{
		name = "mstorage",
		family = "build",
		job = "mstorage",
		pending = 1,
		CONSIDERATIONS = { --1 or 0: see MSTORAGE_METAL_LEVEL
			{ input = "mstorageDue", curve = "linear", from = 0, to = 1 },
		},
	},
	{
		name = "converter",
		family = "build",
		job = "converter",
		pending = 1,
		CONSIDERATIONS = { --the storage over ENERGY_ENOUGH (converterOver, 1 or 0; order 58)
			{ input = "converterOver", curve = "linear", from = 0, to = 1 },
			--the user: no converter that turns more than 80% of the energy made
			{ input = "converted", curve = "inverse", from = 0.7, to = 0.8 },
			--order 83 (pandaro): the energy storage first, while it is due
			{ input = "storageDue", curve = "inverse", from = 0, to = 1 },
		},
	},
	{
		name = "buildpower",
		family = "build",
		job = "buildpower",
		pending = 2,
		CONSIDERATIONS = {
			{ any = { NANO_BY_INCOME, { input = "nanoStored", curve = "linear", from = 0, to = 1 } } },
			{ input = "nanos", curve = "inverse", from = 0, to = 16, floor = 0.3 },
			{ input = "advantage", curve = "inverse", from = 0.8, to = 1.5, floor = 0.7 },
		},
	},
}

--the weight of every option (an option without one is not done). TEMPORARY
local WEIGHTS = {
	mex = 0.8,
	energy = 1,
	storage = 0.7,
	mstorage = 0.6,
	converter = 0.6,
	buildpower = 0.9,
}

--the inputs in the order they are worked out (Chooser)
local INPUT_ORDER = {
	"spots",
	"energyLevel",
	"metalLevel",
	"energyIncome",
	"metalIncome",
	"storages",
	"storagesLeft",
	"mstorages",
	"mstorageDue",
	"converted",
	"nanos",
	"nanoRoom",
	"nanoStored",
	"energyAsk",
	"fusions", --before energyWanted (order 58)
	"energyWanted",
	"energyOver",
	"converterOver",
	"storageDue",
} ---@type string[]
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitResources = Spring.GetUnitResources

function ManagementTM:Name()
	return "ManagementTM"
end

function ManagementTM:internalName()
	return "managementtm"
end

function ManagementTM:Scope()
	return "team"
end

function ManagementTM:Init()
	self:initChoices()
	self.ENERGY_LEVELS = ENERGY_LEVELS > 0 ---@type boolean
	self.T2_JOBS = {} ---@type string[] what T2EcoJobs gives
	self.YARDS = {} ---@type SgoYard[] the big yards open (lookYards), the first opened first
	self.YARD_BLOCKED = {} ---@type table<string, boolean?> unit name -> its line blocked is written, since the last change
	self.economyEntries = 0 ---@type integer the entries of the history of EconomyTM at the last line [SGO economy]
	self:initOpening()
	self:initPriorities() --management_priority.lua
end

function ManagementTM:Update() --the turn, right before the one of TacticTM
	self:economyLine()
	self:look()
	self:lookYards()
	self:watchOpening()
	self.ai.nanostm:Watch()
	self:priorityTurn()
end

--the line [SGO economy], once when the history has new entries: asked here, as it says what the deciders do too, and
--EconomyTM reads none of them
function ManagementTM:economyLine()
	local economytm, builderstm = self.ai.economytm, self.ai.builderstm ---@type table, table
	if DebugGM.LINES.economyStats and #economytm.HISTORY ~= self.economyEntries then
		self.economyEntries = #economytm.HISTORY
		economytm:WriteStats(builderstm:Waiting(), self:EnergyKind(), builderstm:NeedStats())
	end
end

-- the opening (Openings): its factors, and its jobs by their scores

---@class SgoOpening
---@field MISSING table<string, boolean?>
---@field NO_PLACE table<string, boolean?>
---@field over boolean
---@field again boolean open again, with no lab (LookOpening)
---@field pause string? why the lab waits in the opening (watchPause)
---@field crew integer the builders of level 1 out, up to Openings.FIRST_BUILDERS (watchPause)
---@field mayLeave boolean one was out since there is a lab
---@field pauseFrame integer? the frame of the last change of pause

--what a team out of its opening has (order 95, pandaro), in the order of the lines: a lab and a tower that fires at the
--ground, any, wherever, finished; the energy income at Openings.ENERGY; its first builders all out (crew)
local FACTORS = { "lab", "energy", "tower", "crew" } ---@type string[]
local HAS = {
	lab = function(self)
		return self.ai.alliesam:HasFinished(self.teamId, "factory")
	end,
	energy = function(self)
		return self.ai.economytm:Now("energy", "income") >= Openings.ENERGY
	end,
	tower = function(self)
		return self.ai.alliesam:HasFinished(self.teamId, "turret", "G")
	end,
	crew = function(self) --out together once: the ones that die later do not take it away
		return not self.OPENING.MISSING.crew or self.ai.builderstm:Crew() >= Openings.FIRST_BUILDERS
	end,
} ---@type table<string, fun(self: table): boolean>
--the buildings of FactionLists that make a factor of FACTOR_OF
local KINDS_OF = {
	energy = { "solar", "advsol", "wind", "tide" },
	tower = { "llt" },
} ---@type table<string, string[]>
--the factor that a job of Openings.OPTIONS makes; not the lab, always waited for (D95-45)
local FACTOR_OF = {
	startEnergy = "energy",
	thirdEnergy = "energy",
	energyStall = "energy",
	energyShort = "energy",
	llt = "tower",
} ---@type table<string, string?>

function ManagementTM:initOpening()
	---@type SgoOpening
	self.OPENING = {
		MISSING = {}, --factor -> the team lacks it (LookOpening)
		NO_PLACE = {}, --factor -> it has no place: it does not keep the opening open
		over = false,
		again = false,
		pause = nil, --why the lab waits: metal or energy, the one that stalls (OpeningPause, order 75)
		crew = 0, --the builders of level 1 out, up to Openings.FIRST_BUILDERS
		mayLeave = false, --a builder was out since there is a lab: the commander goes and does not come back
		pauseFrame = 0, --when pause changed
	}
	for _, name in ipairs(FACTORS) do
		self.OPENING.MISSING[name] = true
	end
	self.JOBS = {} ---@type string[] what OpeningJobs gives
	self.RECORDS = {} ---@type table[] the options of the opening, by their scores for the last builder that asked
	for rank, OPTION in ipairs(Openings.OPTIONS) do
		self.RECORDS[rank] = self:newRecord(OPTION, rank)
	end
	self:openingLine("start")
end

--the jobs of the opening that a builder (a BuildersB) is to try now, the highest score first, and how many; none: the
--utility. No job but the ones of the base for one that fled; one far from the base, with another builder there, makes
--the ones of the base last (Openings.FAR)
function ManagementTM:OpeningJobs(builder)
	local JOBS, RECORDS, count = self.JOBS, self.RECORDS, 0
	if not self.OPENING.over and (builder.isCommander or not LotsGM.IsAdvanced(builder.UNIT)) then
		self:refresh(false)
		local who = builder.isCommander and "commander" or "builder"
		local fled = self.ai.alliesam:Fled(builder.id)
		local far = not fled and self.ai.builderstm:FarFromBase(builder)
		for _, RECORD in ipairs(RECORDS) do
			local OPTION = RECORD.OPTION
			local weight = (OPTION.home or not fled) and OPTION.WEIGHT[who] or 0
			weight = OPTION.home and far and weight * Openings.FAR or weight
			RECORD.score = weight > 0
					and Utility.Score(RECORD, OPTION.CONSIDERATIONS, weight, Chooser.ReadInput, self, builder)
				or 0
			count = count + (RECORD.score > 0 and 1 or 0)
		end
		self:sort(RECORDS)
		for n = 1, count do
			JOBS[n] = RECORDS[n].job
		end
	end
	Toolbox.ClearTail(JOBS, count)
	return JOBS, count
end

--the buildings of the kind of FactionLists, of any side, built and under way; of the nano turrets not the ones of the
--front (order 44: frontNano, in cells of the role outpost)
local function countOf(self, kind)
	local defID = self.ai.builderstm.DEFS[kind]
	return defID and self.ai.buildingstm:CountOf(defID, kind == "nano" and "outpost" or nil) or 0
end

function ManagementTM:CrewOut() --the first builders were all out together once (the factor crew)
	return not self.OPENING.MISSING.crew
end

function ManagementTM:OpeningOver()
	return self.OPENING.over
end

local function underWay(self, name) --the buildings of a factor not finished, promised or under way
	local DEFS, pending = self.ai.builderstm.DEFS, 0
	for _, kind in ipairs(KINDS_OF[name]) do
		if DEFS[kind] then
			local _, waiting = self.ai.buildingstm:CountOf(DEFS[kind])
			pending = pending + waiting
		end
	end
	return pending
end

--for BuildersTM: the search of a place for a job of the opening found none (D95-46 of pandaro; not one closed by a threat
--of now: BuildersTM:openingJob): its factor has no place, until one of its buildings is promised or made (LookOpening);
--not while one is. LookOpening reads it at the next turn: from here it would give jobs to the builders while one takes
--its own
function ManagementTM:OpeningRefused(job)
	local name, OPENING = FACTOR_OF[job], self.OPENING
	if not name or OPENING.NO_PLACE[name] or underWay(self, name) > 0 then
		return
	end
	OPENING.NO_PLACE[name] = true
	self:openingLine("noplace:" .. name)
end

--the factors of the opening again (HAS), in the turn and when a building of ours is finished: with all of them it is over,
--and the utility decides from then on. S8 (pandaro): the lab says if the start lacks. With no lab at all (LabsTM:T1Again)
--and no builder that can make it (BuildersTM:MakesLab) it is open again, until a lab is finished, while somebody can play
--it: the commander or a builder of level 1; if a builder can, it stays over and one makes it (BuildersTM:LabGone). The
--first opening does not ask: its lab makes them. A factor without a place (OpeningRefused) is not waited for, until it is
--made or promised; the lab always is (D95-45 of pandaro): without a place for it the commander makes the intents of the
--economy and tries it again at every job. At a change the builders that help or wait look again
function ManagementTM:LookOpening()
	local OPENING, changed, missing = self.OPENING, false, 0
	for _, name in ipairs(FACTORS) do
		local gone = not HAS[name](self)
		changed = changed or gone ~= OPENING.MISSING[name]
		OPENING.MISSING[name] = gone
		if OPENING.NO_PLACE[name] and (not gone or underWay(self, name) > 0) then --it has a place
			OPENING.NO_PLACE[name] = nil
		end
		missing = missing + ((gone and not OPENING.NO_PLACE[name]) and 1 or 0)
	end
	local builderstm = self.ai.builderstm
	local noLab = OPENING.MISSING.lab and select(2, self.ai.labstm:T1Again()) == "nolab"
	local was, over = OPENING.over, missing == 0
	if not over and (was or OPENING.again) then
		local _, alive = builderstm:LegalBuilders()
		local nobody = alive == 0 and not builderstm:Commander()
		over = nobody or was and (not noLab or builderstm:MakesLab()) or OPENING.again and not OPENING.MISSING.lab
	end
	OPENING.again = not over and (was or OPENING.again)
	if over ~= was or changed and not over then
		OPENING.over = over
		self:openingLine(over and "over" or was and "again" or "factors")
		builderstm:OpeningChanged()
	elseif noLab then
		builderstm:LabGone()
	end
end

--in the turn: the stall (watchPause), before the factors, as the energy that is missing waits while the metal stalls
--(energyMissing)
function ManagementTM:watchOpening()
	self:watchPause()
	self:LookOpening()
end

--the storage of the resource does not last a turn of SGO: level < (expense - income) * the seconds of a turn
--(Schedule.STEP), of EconomyTM now
local function stalls(economytm, resource)
	local spent = economytm:Now(resource, "expense") - economytm:Now(resource, "income")
	return economytm:Now(resource, "level") < spent * Schedule.STEP / Toolbox.SECOND
end

--order 75 (pandaro): only in the opening, while metal or energy stalls (stalls) the lab waits (LabsTM:hold); then the
--lab goes on. The energy is made by the storages, not by the stall (energyMissing). The builders that help or wait look
--again. The black box:
--"[SGO bb] <frame> <team> openpause event=pause res=metal level=12 expense=9.5 income=4.0" when the lab waits,
--"event=resume res=metal ... seconds=14" when it goes on, of the resource that stalled. Order 114: they look
--again also when one more builder is out (crew)
function ManagementTM:watchPause()
	local OPENING, economytm = self.OPENING, self.ai.economytm
	local pause = nil ---@type string?
	if not OPENING.over then
		pause = stalls(economytm, "metal") and "metal" or stalls(economytm, "energy") and "energy" or nil
	end
	local crew = math.min(self.ai.builderstm:Crew(), Openings.FIRST_BUILDERS)
	local more = not OPENING.over and crew > OPENING.crew
	OPENING.crew = crew
	OPENING.mayLeave = not OPENING.MISSING.lab and (OPENING.mayLeave or crew > 0)
	if pause ~= OPENING.pause then
		self:setPause(pause)
	elseif more then
		self.ai.builderstm:OpeningChanged()
	end
end

function ManagementTM:setPause(pause)
	local OPENING, economytm = self.OPENING, self.ai.economytm
	local frame, was = spGetGameFrame(), OPENING.pause
	if DebugGM.BLACKBOX then
		local res = pause or was --[[@as string]]
		local text = string.format(
			"event=%s res=%s level=%d expense=%.1f income=%.1f",
			pause and "pause" or "resume",
			res,
			economytm:Now(res, "level"),
			economytm:Now(res, "expense"),
			economytm:Now(res, "income")
		)
		text = was and string.format("%s seconds=%d", text, (frame - OPENING.pauseFrame) / Toolbox.SECOND) or text
		DebugGM.BB(frame, self.teamId, "openpause", text)
	end
	OPENING.pause, OPENING.pauseFrame = pause, frame
	self.ai.builderstm:OpeningChanged()
end

--why the lab waits in the opening (watchPause, LabsTM:hold): metal or energy; nil: it does not
function ManagementTM:OpeningPause()
	return self.OPENING.pause
end

-- the inputs: one small function each, a number

local INPUTS = {} ---@type table<string, fun(self: table): number>

--the spots free and safe for the T1 builder of the team from the start, SPOTS_COUNTED at most
function INPUTS.spots(self)
	local FACTION = self.ai.builderstm.FACTION
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder]
	return UNIT and self.ai.buildingstm:StartSpots(UNIT, SPOTS_COUNTED) or 0
end

function INPUTS.energyLevel(self) --the part of the storage that is full; 1 before the storage is known
	return self.ai.economytm:Part("energy", 1)
end

function INPUTS.metalLevel(self)
	return self.ai.economytm:Part("metal", 1)
end

function INPUTS.energyIncome(self)
	return self.ai.economytm:Now("energy", "income")
end

function INPUTS.metalIncome(self)
	return self.ai.economytm:Now("metal", "income")
end

function INPUTS.storages(self)
	return countOf(self, "storage")
end

--the energy storages that the energy income allows (order 83: one at STORAGE_FIRST, one more every STORAGE_STEP, at
--most STORAGE_MOST) but the ones built and under way; 0 or more
function INPUTS.storagesLeft(self)
	local allowed = math.floor((self:Input("energyIncome") - STORAGE_FIRST) / STORAGE_STEP) + 1
	allowed = math.min(math.max(allowed, 0), STORAGE_MOST)
	return math.max(allowed - self:Input("storages"), 0)
end

function INPUTS.mstorages(self)
	return countOf(self, "mstorage")
end

function INPUTS.mstorageDue(self) --1 if a metal storage is due (see MSTORAGE_METAL_LEVEL), else 0
	local due = self:Input("mstorages") < MSTORAGE_MOST
		and self:Input("metalLevel") > MSTORAGE_METAL_LEVEL
		and self:Input("metalIncome") > MSTORAGE_METAL_INCOME
		and self:Input("energyIncome") > MSTORAGE_ENERGY_INCOME
	return due and 1 or 0
end

function INPUTS.nanos(self)
	return countOf(self, "nano")
end

function INPUTS.nanoRoom(self) --the nano turrets of the base that the metal income still wants (NANO_INCOME)
	return self:Input("metalIncome") / NANO_INCOME - self:Input("nanos")
end

function INPUTS.nanoStored(self) --1 with the metal and the energy both stored over NANO_STORED, else 0
	return self:Input("metalLevel") > NANO_STORED and self:Input("energyLevel") > NANO_STORED and 1 or 0
end

function ManagementTM:NanoWhy() --the rule that wants a nano turret now, income before stored: the black box
	self:refresh(false)
	return Utility.Consider(NANO_BY_INCOME, Chooser.ReadInput, self) > 0 and "income" or "stored"
end

--the inputs of the opening (Openings.OPTIONS), worked out at every question, not once a frame: two builders that choose in
--the same frame see what the first one was promised
ManagementTM.GROUP_INPUTS = {
	labs = true,
	labMaker = true,
	mexes = true,
	generators = true,
	labMade = true,
	metalStalls = true,
	energyUnderWay = true,
	crewOut = true,
	towers = true,
	energyMissing = true,
	energyLacks = true,
	mayLeave = true,
}

function ManagementTM:LabCount() --the labs of ours, promised, under way and given too
	local LIST = self.ai.alliesam:List(self.teamId, "factory") ---@type table[]
	return math.max((self.ai.buildingstm:Count("lab")), #LIST)
end

function INPUTS.labs(self)
	return self:LabCount()
end

function INPUTS.labMaker(self) --S8: 1 if the lab is of a builder: one can make it, or there is no commander; else 0
	local builderstm = self.ai.builderstm
	return (builderstm:MakesLab() or not builderstm:Commander()) and 1 or 0
end

function INPUTS.mexes(self) --the extractors, promised too
	return (self.ai.buildingstm:Count())
end

function INPUTS.labMade(self) --one finished
	return HAS.lab(self) and 1 or 0
end

function INPUTS.metalStalls(self) --in the opening (watchPause)
	return self.OPENING.pause == "metal" and 1 or 0
end

function INPUTS.generators(self) --promised and under way too
	return countOf(self, "solar") + countOf(self, "wind") + countOf(self, "tide")
end

function INPUTS.crewOut(self)
	return self:CrewOut() and 1 or 0
end

function INPUTS.towers(self, builder) --one near the lab of the builder, promised too
	return self.ai.builderstm:HomeHas(builder, "llt") and 1 or 0
end

--1 with the storage of the energy emptier than the one of the metal, and the metal does not stall; order 83 (pandaro):
--energy only when the energy is short, never because the metal is
function INPUTS.energyMissing(self)
	local economytm = self.ai.economytm
	local out = economytm:Part("energy", 1) < economytm:Part("metal", 1)
	return out and self.OPENING.pause ~= "metal" and 1 or 0
end

function INPUTS.energyLacks(self) --the energy income is under Openings.ENERGY, and the metal does not stall
	local OPENING = self.OPENING
	return OPENING.MISSING.energy and OPENING.pause ~= "metal" and 1 or 0
end

function INPUTS.mayLeave(self) --the commander: a builder was out
	return self.OPENING.mayLeave and 1 or 0
end

function INPUTS.energyUnderWay(self, builder) --an energy building of ours not finished, or that another builder goes to make
	return self.ai.builderstm:ToAssist(builder, "energy") and 1 or 0
end

--the part of the energy income that the converters, of level 1 and 2, turn into metal, with one more of level 1; huge
--without income. A converter of a level eats as much in every side
function INPUTS.converted(self)
	local DEFS = self.ai.builderstm.DEFS ---@type table<string, integer>
	local buildingstm = self.ai.buildingstm
	local income = self.ai.economytm:Now("energy", "income")
	local ADDED = DEFS.converter and self.ai.armygm.DEFS[DEFS.converter] ---@type table?
	if not ADDED or income <= 0 then
		return math.huge
	end
	local turned = ADDED.energyConv or 0
	for _, other in ipairs({ "converter", "aconverter" }) do
		local defId = DEFS[other] ---@type integer?
		if defId then
			turned = turned + buildingstm:CountOf(defId) * (self.ai.armygm.DEFS[defId].energyConv or 0)
		end
	end
	return turned / income
end

--the converters of ours finished: the energy they may eat in a second (energyconv_capacity, ArmyGM.energyConv) and the
--energy they eat now (Spring.GetUnitResources: the game sets it, game_energy_conversion.lua)
function ManagementTM:Converters()
	local capacity, use = 0, 0
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "converter")) do
		if CARD.finished then
			capacity = capacity + (CARD.UNIT.energyConv or 0)
			local _, _, _, energyUse = spGetUnitResources(CARD.id)
			use = use + (energyUse or 0)
		end
	end
	return capacity, use
end

--the energy asked over the income (order 52): what is asked (pull) but what the converters eat, with what they may eat
--(their capacity); 2 with nothing made and something asked, 1 with neither
function INPUTS.energyAsk(self)
	local economytm = self.ai.economytm
	local capacity, use = self:Converters()
	local asked = economytm:Now("energy", "pull") - use + capacity
	local income = economytm:Now("energy", "income")
	if income <= 0 then
		return asked > 0 and 2 or 1
	end
	return asked / income
end

--1 if the energy of level 1 is wanted (order 52): asked at least ENERGY_ASK times the income, the storage under
--ENERGY_ENOUGH; with a fusion of ours finished (order 58), only the storage under FUSION_ENERGY_LOW. Else 0
function INPUTS.energyWanted(self)
	if self:Input("fusions") > 0 then
		return self:Input("energyLevel") < FUSION_ENERGY_LOW and 1 or 0
	end
	return self:Input("energyAsk") >= ENERGY_ASK and self:Input("energyLevel") < ENERGY_ENOUGH and 1 or 0
end

function INPUTS.energyOver(self) --1 if the storage is over ENERGY_FULL (the energy storages), else 0
	return self:Input("energyLevel") > ENERGY_FULL and 1 or 0
end

--1 while an energy storage is due (order 83): one more allowed by the income and the storage over ENERGY_FULL; the
--converters wait for it. Else 0
function INPUTS.storageDue(self)
	return self:Input("storagesLeft") > 0 and self:Input("energyOver") == 1 and 1 or 0
end

--1 if the storage is over the level of the converters of level 1 (order 58): T2_CONVERTER_FULL with an eco builder of
--level 2 alive, else ENERGY_ENOUGH; else 0
function INPUTS.converterOver(self)
	local full = self.ai.builderstm:holder(2, "eco") and T2_CONVERTER_FULL or ENERGY_ENOUGH
	return self:Input("energyLevel") > full and 1 or 0
end

local function finished(self, kind) --the buildings of the kind of FactionLists, of any side, finished
	local defID = self.ai.builderstm.DEFS[kind]
	if not defID then
		return 0
	end
	local total, pending = self.ai.buildingstm:CountOf(defID)
	return total - pending
end

function INPUTS.fusions(self) --our fusions finished, the advanced ones too (order 34: the option energy stops)
	return finished(self, "fusion") + finished(self, "afusion")
end

ManagementTM.SPOTS_COUNTED = SPOTS_COUNTED
ManagementTM.OPTIONS, ManagementTM.WEIGHTS = OPTIONS, WEIGHTS
ManagementTM.INPUTS, ManagementTM.INPUT_ORDER = INPUTS, INPUT_ORDER
ManagementTM.OTHER = "labstm" --the decider asked for the inputs that are not here (advantage)
ManagementTM.lineFamily = "management"

-- the energy

--the builder of level 1, of role (BuildersTM:BuilderRole), makes energy now: by the rule of the energy (energyWanted, order 52),
--or with the metal high and the energy low. Never an advanced builder: its energy is the option energy. With a fusion
--of ours finished, only by the rule of the energy (order 58: the storage under FUSION_ENERGY_LOW, as the option energy)
--With ENERGY_LEVELS by the level of its role instead (roleLevel); of the commander the role of its step (CommanderTM).
--And the rule that wants it, for the line energybuild
function ManagementTM:RoleEnergy(role)
	if self.ENERGY_LEVELS then
		local rule = self:roleLevel(role)
		return rule ~= nil, rule
	elseif role == "advanced" or role == "static" then
		return false
	elseif self:Input("fusions") > 0 then
		return self:Input("energyWanted") == 1, "fusion"
	elseif self:Input("metalLevel") > WALL_METAL_LEVEL and self:Input("energyLevel") < WALL_ENERGY_LEVEL then
		return true, "wall"
	end
	return self:Input("energyWanted") == 1, "ask"
end

--the rule by which a builder of level 1 of the role makes energy now (see ENERGY_LEVELS), nil if none: low or ask of the eco
--(ecoEnergy), level of the others; fusion, with one of ours finished: never over FUSION_ENERGY_LOW, whatever the role
function ManagementTM:roleLevel(role)
	local energy, fusion = self:Input("energyLevel"), self:Input("fusions") > 0
	if fusion and energy >= FUSION_ENERGY_LOW then
		return nil
	elseif role == "eco" then
		return fusion and "fusion" or self:ecoEnergy()
	end
	local low = ROLE_ENERGY_LOW[role]
	if not low or energy >= low or self:Input("metalLevel") <= ROLE_METAL_LEAST then
		return nil
	end
	return fusion and "fusion" or "level"
end

function ManagementTM:ecoEnergy() --the eco of level 1 or 2 makes energy now: low, ask, or nil (see ENERGY_LEVELS)
	local energy = self:Input("energyLevel")
	if energy < ECO_ENERGY_LOW then
		return "low"
	end
	return energy <= ENERGY_ENOUGH and self:Input("energyAsk") >= ENERGY_ASK and "ask" or nil
end

--"[SGO bb] <frame> <team> energybuild unit=12 who=commander role=opening def=armsolar rule=startEnergy energy=0.450
--metal=0.020 ask=1.20 levels=1": a generator ordered, in the opening too. role: opening, else of who builds (BuilderRole, of
--level 2 its post, of the commander its step); rule: the job of the opening, or intent (its option energy), or of RoleEnergy
--and T2EcoJobs, or spot (a geothermal of who expands); the parts of the storages full; ask, what is consumed, with what the
--converters may eat, over what is made (energyAsk)
function ManagementTM:EnergyLine(builder, role, rule)
	if not DebugGM.BLACKBOX then
		return
	end
	local level2 = LotsGM.IsAdvanced(builder.UNIT) and not builder.isCommander
	local text = "unit=%d who=%s role=%s def=%s rule=%s energy=%.3f metal=%.3f ask=%.2f levels=%d"
	text = string.format(
		text,
		builder.id,
		builder.isCommander and "commander" or level2 and "t2" or "t1",
		(self.OPENING.over or level2) and role or "opening",
		self.ai.armygm.DEFS[builder.defID].name,
		rule or "-",
		self:Input("energyLevel"),
		self:Input("metalLevel"),
		self:Input("energyAsk"),
		self.ENERGY_LEVELS and 1 or 0
	)
	DebugGM.BB(spGetGameFrame(), self.teamId, "energybuild", text)
end

--what makes the energy of the team on land now: solar or wind (FIRST_SOLARS, WIND_AVERAGE, WIND_EARLY); solar where the
--game forbids the wind generators
function ManagementTM:EnergyKind()
	local wind, defId = self.ai.economytm.wind, self.ai.builderstm.DEFS.wind
	if defId and Toolbox.IsForbidden(self.teamId, defId) then
		return "solar"
	elseif wind > WIND_EARLY then
		return "wind"
	elseif wind <= WIND_AVERAGE then
		return "solar"
	end
	return countOf(self, "solar") < FIRST_SOLARS and "solar" or "wind"
end

-- the economy of level 2

--the advanced fusion rather than the normal one: FUSIONS_BEFORE_AFUS normal ones finished, or an advanced one alive (order
--89, pandaro: no more normal ones then). Whether one is made is by the storage alone (T2EcoJobs)
function ManagementTM:AdvancedFusion()
	return self.ai.alliesam:FusionAlive(self.teamId, "afusion") or finished(self, "fusion") >= FUSIONS_BEFORE_AFUS
end

--what the eco of level 2 makes (orders 72, 109, pandaro), by the storage of the energy and nothing else. Over
--ENERGY_ENOUGH (stored): the advanced converter. Else the fusion (or the advanced one, AdvancedFusion; with the yard free,
--YardFree), then the advanced geothermal. After either the advanced extractors. BuildersTM:t2EcoJob tries them in this
--order. With ENERGY_LEVELS under ENERGY_ENOUGH the energy only by ecoEnergy, else the advanced extractors alone. The list,
--how many, stored, and the rule of the energy
function ManagementTM:T2EcoJobs()
	local JOBS = self.T2_JOBS
	local stored = self:Input("energyLevel") > ENERGY_ENOUGH
	if stored then
		JOBS[1], JOBS[2] = "aconverter", "mex2"
		return JOBS, 2, stored
	end
	local rule = self.ENERGY_LEVELS and self:ecoEnergy() or nil
	if self.ENERGY_LEVELS and not rule then
		JOBS[1] = "mex2"
		return JOBS, 1, stored
	end
	JOBS[1], JOBS[2], JOBS[3] = "fusion", "ageo", "mex2"
	return JOBS, 3, stored, rule or "stored"
end

-- the big yards (see YARD_METAL)

---@class SgoYard
---@field UNIT table what is made
---@field builder table? the BuildersB that went to make it
---@field id integer? the unit ID of the building, nil until it is started
---@field second boolean opened with another one open
---@field frame integer when it was opened

function ManagementTM.IsYard(UNIT)
	local big = UNIT.isImmobile and (UNIT.metalCost or 0) >= YARD_METAL
	return big and UNIT.category ~= "turret" and not LongGuns[UNIT.name]
end

--the builder goes to make a big yard, not started: its UNIT; nil if not
local function goesTo(self, builder)
	local UNIT = builder.defID and not builder.buildingID and self.ai.armygm.DEFS[builder.defID] ---@type table?
	return UNIT and ManagementTM.IsYard(UNIT) and UNIT or nil
end

--YARDS again, as the units and the builders are now: in the turn, and when somebody asks. A building of ours under way
--is the yard of the builder that went to make it, else a new one (given to us). One whose builder no longer goes to it is
--closed (dead, unit=0)
function ManagementTM:lookYards()
	local YARDS, alliesam = self.YARDS, self.ai.alliesam
	for _, CARD in ipairs(alliesam:List(self.teamId, "UNFINISHED")) do
		if ManagementTM.IsYard(CARD.UNIT) then
			self:yardStarted(CARD)
		end
	end
	for n = #YARDS, 1, -1 do
		local YARD = YARDS[n]
		local CARD = YARD.id and alliesam:Unit(YARD.id) ---@type table?
		local ours = CARD and not CARD.dead and CARD.team == self.teamId
		local over = not YARD.id and goesTo(self, YARD.builder) ~= YARD.UNIT or YARD.id and not ours
		if over or CARD and CARD.finished then
			table.remove(YARDS, n)
			self:yardChanged(over and "dead" or "done", YARD, nil)
		end
	end
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		local UNIT, known = goesTo(self, builder), false
		for _, YARD in ipairs(YARDS) do
			known = known or not YARD.id and YARD.builder == builder
		end
		if UNIT and not known then
			self:openYard(UNIT, builder, nil)
		end
	end
end

--the building CARD is under way: the yard of its builder, else the one of its kind that nobody goes to any more, else new
function ManagementTM:yardStarted(CARD)
	local found = nil ---@type SgoYard?
	for _, YARD in ipairs(self.YARDS) do
		if YARD.id == CARD.id then
			return
		elseif not YARD.id and YARD.UNIT == CARD.UNIT and goesTo(self, YARD.builder) ~= YARD.UNIT then
			found = (not found or YARD.builder.buildingID == CARD.id) and YARD or found
		end
	end
	if found then
		found.id = CARD.id
	else
		self:openYard(CARD.UNIT, nil, CARD.id)
	end
end

function ManagementTM:openYard(UNIT, builder, unitID)
	local YARDS = self.YARDS
	local YARD = { UNIT = UNIT, builder = builder, id = unitID, second = #YARDS > 0, frame = spGetGameFrame() }
	YARDS[#YARDS + 1] = YARD
	self:yardChanged("open", YARD, builder)
end

--builder may start a big yard: defID is not one, or none is open (of any kind, but the one it goes to make itself), or one
--is and the storages are full enough (see YARD_METAL). The line blocked,
--once for every kind until the yards change
function ManagementTM:YardFree(defID, builder)
	local UNIT = self.ai.armygm.DEFS[defID] ---@type table
	if not ManagementTM.IsYard(UNIT) then
		return true
	end
	self:lookYards()
	local open = 0
	for _, YARD in ipairs(self.YARDS) do
		open = open + ((YARD.id or YARD.builder ~= builder) and 1 or 0)
	end
	local rich = self:Input("metalLevel") > SECOND_METAL and self:Input("energyLevel") > SECOND_ENERGY
	if open == 0 or open == 1 and rich then
		return true
	end
	if not self.YARD_BLOCKED[UNIT.name] then
		self.YARD_BLOCKED[UNIT.name] = true
		self:yardLine("blocked", UNIT, 0, open > 1, builder, "")
	end
	return false
end

function ManagementTM:Yards() --the big yards open, the first opened first (SgoYard). Do not change them
	self:lookYards()
	return self.YARDS
end

function ManagementTM:YardResumed(YARD, builder) --a builder goes to finish a yard that nobody worked on
	self:yardLine("resume", YARD.UNIT, YARD.id, YARD.second, builder, "")
end

function ManagementTM:yardChanged(event, YARD, builder) --opened, done or dead: its line; what is blocked is written again
	for name in pairs(self.YARD_BLOCKED) do
		self.YARD_BLOCKED[name] = nil
	end
	local seconds = string.format(" seconds=%d", (spGetGameFrame() - YARD.frame) / Toolbox.SECOND)
	self:yardLine(event, YARD.UNIT, YARD.id or 0, YARD.second, builder, event == "open" and "" or seconds)
end

--"[SGO bb] 18000 1 yard event=open def=armfus unit=0 by=12 second=no metal=0.45 energy=0.80": of the black box; unit the
--building, 0 while it is not started; by the builder, 0 none; metal and energy the parts of the storages full
function ManagementTM:yardLine(event, UNIT, unitID, second, builder, more)
	if DebugGM.BLACKBOX then
		local text = string.format(
			"event=%s def=%s unit=%d by=%d second=%s metal=%.2f energy=%.2f%s",
			event,
			UNIT.name,
			unitID,
			builder and builder.id or 0,
			second and "yes" or "no",
			self:Input("metalLevel"),
			self:Input("energyLevel"),
			more
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "yard", text)
	end
end

-- the lines and the state

--"[SGO opening] team=1 frame=900 event=factors over=false missing=tower+crew": the factors that the team lacks, at the
--start (event=start), at every change in the opening, when it is over (event=over) and when it is open again (event=again);
--event=noplace:tower: that factor has no place (OpeningRefused)
--in the black box "[SGO bb] <frame> <team> opening event=noplace:lab over=no missing=lab+tower noplace=lab"
function ManagementTM:openingLine(event)
	if DebugGM.BLACKBOX then
		local text = "event=%s over=%s missing=%s noplace=%s"
		local over = self.OPENING.over and "yes" or "no"
		text = string.format(text, event, over, self:missingText(), self:NoPlaceText())
		DebugGM.BB(spGetGameFrame(), self.teamId, "opening", text)
	end
	if not DebugGM.LINES.tacticStats then
		return
	end
	Spring.Echo(
		string.format(
			"[SGO opening] team=%d frame=%d event=%s over=%s missing=%s",
			self.teamId,
			spGetGameFrame(),
			event,
			tostring(self.OPENING.over),
			self:missingText()
		)
	)
end

function ManagementTM:NoPlaceText() --the factors with no place, as missingText
	local NAMES = {}
	for _, name in ipairs(FACTORS) do
		NAMES[#NAMES + 1] = self.OPENING.NO_PLACE[name] and name or nil
	end
	return #NAMES > 0 and table.concat(NAMES, "+") or "-"
end

function ManagementTM:missingText() --"tower+crew", - with none missing
	local NAMES, MISSING = {}, self.OPENING.MISSING
	for _, name in ipairs(FACTORS) do
		NAMES[#NAMES + 1] = MISSING[name] and name or nil
	end
	return #NAMES > 0 and table.concat(NAMES, "+") or "-"
end

function ManagementTM:jobLine(who, unitID, job) --what an executor of the opening does
	if not DebugGM.LINES.tacticStats then
		return
	end
	Spring.Echo(
		string.format(
			"[SGO opening] team=%d frame=%d who=%s unit=%d job=%s",
			self.teamId,
			spGetGameFrame(),
			who,
			unitID,
			job
		)
	)
end

function ManagementTM:OpeningLine(builder, job) --for BuildersTM: a builder of the opening took a job
	self:jobLine(builder.isCommander and "commander" or "builder", builder.id, job)
end

function ManagementTM:StateText() --"over", or "missing tower+crew": the opening, for the drawing of TacticTM
	return self.OPENING.over and "over" or "missing " .. self:missingText()
end

shard_include("management_priority")
