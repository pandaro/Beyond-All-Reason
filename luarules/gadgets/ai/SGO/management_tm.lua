shard_include("openings")
shard_include("schedule")
shard_include("toolbox")
shard_include("debug_gm")
shard_include("chooser")

--what the team does with its economy (order 89, pandaro: "they are not tactical choices, they are merely economic ones"),
--as a utility AI (Chooser). Three roles: EconomyTM measures, ManagementTM chooses what, BuildersTM decides who and how
--(and PlacementTM where). Here: the options of the extractors, the energy, the storages, the converters and the nano
--turrets; the opening (Openings), all of it; which energy, and when a builder of level 1 makes it (RoleEnergy); the
--order of the economy of level 2 (T2EcoJobs), the advanced fusion, the big yards (YardFree); the T1 lab and the old energy to reclaim; and the
--economic part of the labs, that TacticTM decides (T2Economy, MetalSpare, T3Economy)
ManagementTM = class(Chooser)

--TEMPORARY, all the numbers: a first tuning, to be measured. The starting values of the economy come from the rules of
--STAI (STAI/taskshst.lua, startRolesParams): a threshold of STAI is the middle of a curve, an "or" of STAI a
--consideration any
--order 52 (pandaro), one rule for the energy of level 1 and the fusions: the energy asked (with what the converters may
--eat, energyAsk) at least ENERGY_ASK times the income, and the storage under ENERGY_FULL (EnergyWanted); the converters
--of both levels only over ENERGY_FULL: the converters of the game (game_energy_conversion.lua) turn only the energy over
--75% of the storage
local ENERGY_ASK = 1.1 --@tune 1 1.3
local ENERGY_FULL = 0.75 --@tune 0.5 0.9
ManagementTM.ENERGY_FULL = ENERGY_FULL
--order 58 (pandaro): with a fusion of ours finished and alive, the energy of level 1 only under FUSION_ENERGY_LOW of the
--storage (energyWanted), and only the solar; with an eco builder of level 2 alive the converters of level 1 only over
--T2_CONVERTER_FULL (converterOver)
local FUSION_ENERGY_LOW = 0.05 --@tune 0.02 0.1
local T2_CONVERTER_FULL = 0.95 --@tune 0.9 0.98
--order 83 (pandaro): an energy storage of level 1 for every STORAGE_STEP of energy income, the first at STORAGE_FIRST,
--at most STORAGE_MOST (storagesLeft); it comes with the storage over ENERGY_FULL, as the converter, and before it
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
--the energy of a builder of level 1 after the opening, by its role (RoleEnergy), before its other jobs; no cap on how
--many make it at once: every role by the rule of the energy (order 52, pandaro: EnergyWanted). And every role, the user
--(decision 61: the best metal storage is the solar panel): the metal level over WALL_METAL_LEVEL and the energy level
--under WALL_ENERGY_LEVEL
local WALL_METAL_LEVEL = 0.75 --@tune 0.5 0.9
local WALL_ENERGY_LEVEL = 0.25 --@tune 0.1 0.4
--which energy (EnergyKind): FIRST_SOLARS solars, then wind generators if the average wind of the map (EconomyTM) is over
--WIND_AVERAGE, else solars; wind generators from the start over WIND_EARLY
local WIND_AVERAGE = 7.5 --@tune 3.75 15
local WIND_EARLY = 12 --@tune 6 24
local FIRST_SOLARS = 2 --@tune 1 4
--order 89: the economic part of the sum of TacticTM:t2Sum, the advanced lab: three values, each linear from 0 to 1 between
--its limits: the metal income (T2_INCOME_LOW to T2_INCOME_HIGH), the metal stored over the storage (empty to full), the
--nano turrets of the base (INPUTS.nanos, not the ones of the front: 0 to T2_NANOS)
local T2_INCOME_LOW = 25 --@tune 15 35
local T2_INCOME_HIGH = 35 --@tune 25 50
local T2_NANOS = 3 --@tune 1 6
local T2_MINUTES = 2 --@tune 1 4 the window of the metal in excess that lasts (metalHeld, metalSurplus)
--order 15: the metal is held (MetalSpare: another T1 lab, TacticTM:spareLab): metalHeld at SPARE_HELD or more and
--metalSurplus at SPARE_SURPLUS or more
local SPARE_HELD = 0.6 --@tune 0.3 0.9
local SPARE_SURPLUS = 1.05 --@tune 1.05 1.6 1.3 (n02-n06): the storage full from minute 9, the surplus at 1.1-1.5
--order 62 (pandaro): the economy of the lab of level 3 (T3Economy), the energy income at least T3_ENERGY ("the energy you
--have counts, not where it comes from") and the metal income at least T3_INCOME - T3_STORED times the metal stored over
--the storage
local T3_ENERGY = 3000 --@tune 2000 4000
local T3_INCOME = 80 --@tune 60 100 (order 64, pandaro: 80, to put off the T3)
local T3_STORED = 10 --@tune 0 15
local FUSIONS_BEFORE_AFUS = 3 --@tune 2 4 fusions of ours finished before the advanced one (the user: 2 to 4)
--order 89 (pandaro): one big yard at a time a team. A big yard is a building of YARD_METAL of metal or more, by its cost,
--but the towers (category turret of ArmyGM): today the fusions and the lab of level 3. Open: started and not finished,
--or a builder of ours goes to make it. A second one (never a third) with the metal stored over SECOND_METAL of the
--storage and the energy over SECOND_ENERGY
local YARD_METAL = 3000 --@tune 2500 5000
local SECOND_METAL = 0.9 --@tune 0.8 0.95
local SECOND_ENERGY = 0.5 --@tune 0.4 0.8
--the economy of the radar, of STAI: E full (level over storage)
local RADAR_E_FULL = 0.5 --@tune 0.25 0.75 radar: E full over it
local RECLAIM_LEVEL = 0.05 --@tune 0.025 0.1 part of the metal storage under which the metal is short, now and over RECLAIM_MINUTES
local RECLAIM_MINUTES = 1 --@tune 1 2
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
			{ input = "energyWanted", curve = "linear", from = 0, to = 1 }, --order 52: 1 or 0, EnergyWanted (order 58)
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
		CONSIDERATIONS = { --order 52 (pandaro): the storage over ENERGY_FULL (converterOver, 1 or 0; order 58)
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
		CONSIDERATIONS = { --STAI _nano_: (E.full > 0.3 and M.full > 0.3 and M.income > 10 and E.income > 100) or
			--(no nano and M.income > 10 and E.income > 60); order 82 (pandaro): not the metal stored, and one nano
			--turret for every NANO_INCOME of metal income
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
	"energyAsk",
	"fusions", --before energyWanted (order 58)
	"energyWanted",
	"energyOver",
	"converterOver",
	"storageDue",
	"fusionWanted",
	"metalHeld",
	"metalSurplus",
} ---@type string[]
--the executors of the opening, for its lines
local EXECUTORS = { "commander", "builder1", "builder2" } ---@type string[]
--the slots of the builders of the labs in the opening: a builder out takes the lowest that no builder alive holds
local SLOTS = { "builder1", "builder2" } ---@type string[]
--the events of the opening in the order they come, for its state
local OPENING_EVENTS = { "start", "lab", "builder1", "energyUp", "builder2", "nano", "llt" } ---@type string[]
local NONE = {} ---@type table[]

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetUnitIsBuilding = Spring.GetUnitIsBuilding
local spGetUnitPosition = Spring.GetUnitPosition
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
	self.SPOTS = {} ---@type integer[] what BuildingsTM:Spots gives
	self.T2_JOBS = {} ---@type string[] what T2EcoJobs gives
	self.YARDS = {} ---@type SgoYard[] the big yards open (lookYards), the first opened first
	self.YARD_BLOCKED = {} ---@type table<string, boolean?> unit name -> its line blocked is written, since the last change
	self.reclaimId = nil ---@type integer? the T1 lab that a builder reclaims
	self.reclaimWhy = "making" ---@type string why LabToReclaim gave its last lab: making, finish
	self.NANOS = {} ---@type table<integer, table> unit ID -> NanosB of our nano turrets finished (order 62)
	self.NANO_LIST = {} ---@type table[] the nano turrets by distance (watchNanos), used again
	self.NANO_DISTANCE = {} ---@type table<integer, number> unit ID -> its distance squared to NanoCentre
	self.NANO_TAKEN = {} ---@type table<integer, integer> building -> the nano turret that reclaims it
	self.economyEntries = 0 ---@type integer the entries of the history of EconomyTM at the last line [SGO economy]
	self:initOpening()
end

function ManagementTM:Update() --the turn, right before the one of TacticTM
	self:economyLine()
	self:look()
	self:lookYards()
	self:watchOpening()
	self:watchNanos()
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

function ManagementTM:UnitDead(unit)
	local unitID = unit:ID()
	self.OPENING.SLOT_OF[unitID] = nil
	if unitID == self.reclaimId then --the T1 lab that a builder reclaimed is gone
		self.reclaimId = nil
		self.ai.tactictm:t2Line("reclaimed", string.format("lab=%d", unitID))
	end
end

-- the opening (Openings): its steps on events, the executors in slots

---@class SgoOpening
---@field STEPS table[]
---@field EVENTS table<string, boolean?>
---@field SLOT_OF table<integer, string?>
---@field builders integer
---@field DONE table<string, integer?>
---@field LAB table?
---@field over boolean
---@field pause string? the resource that stalls in the opening (watchPause)
---@field pauseFrame integer? the frame of the last change of pause

function ManagementTM:initOpening()
	---@type SgoOpening
	self.OPENING = {
		STEPS = Openings.STEPS,
		EVENTS = { start = true }, --the ones that happened
		SLOT_OF = {}, --unit ID of a builder of the lab alive -> builder1, builder2 (SLOTS)
		builders = 0, --builders of the labs out so far
		DONE = {}, --job -> the buildings of the opening started for it
		LAB = nil, --the record of LabsTM of the lab of the opening: the first one finished (OpeningLab)
		over = false,
		pause = nil, --the resource that stalls, the lab waits (OpeningPause, order 75)
		pauseFrame = 0, --when pause changed
	}
	self.JOBS = {} ---@type string[] what OpeningJobs gives
	self:openingLine("start")
end

function ManagementTM:stepOf(who) --the step of the executor: the last one whose event happened; nil if none
	local EVENTS, found = self.OPENING.EVENTS, nil ---@type table<string, boolean?>, table?
	for _, STEP in ipairs(self.OPENING.STEPS) do
		if STEP.who == who and EVENTS[STEP.on] then
			found = STEP
		end
	end
	return found
end

--the jobs of the opening that a builder (a BuildersB) is to try now, in order, and how many; none: the utility
function ManagementTM:OpeningJobs(builder)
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
	Toolbox.ClearTail(JOBS, count)
	return JOBS, count
end

function ManagementTM:OpeningSlot(builder) --builder1, builder2 or commander in the opening; nil
	if self.OPENING.over then
		return nil
	end
	return self.OPENING.SLOT_OF[builder.id] or builder.isCommander and "commander" or nil
end

local WANTS = {} ---@type table<string, fun(self: table): boolean> job -> it is wanted now

--the buildings of the kind of FactionLists, built and under way; of the nano turrets not the ones of the front (order 44:
--frontNano, in cells of the role outpost)
local function countOf(self, kind)
	local defID = self.ai.builderstm.DEFS[kind]
	return defID and self.ai.buildingstm:CountOf(defID, kind == "nano" and "outpost" or nil) or 0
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

function WANTS.energyUntilUp(self) --order 52: by the rule of the energy (EnergyWanted)
	return not self.OPENING.EVENTS.energyUp and self:EnergyWanted()
end

function WANTS.energyShort(self) --order 52: the rule of the energy
	return self:EnergyWanted()
end

function WANTS.converter(self)
	return countOf(self, "converter") < Openings.CONVERTERS and self:Input("converterOver") == 1
end

function WANTS.mstorage(self)
	return self.VALUES.mstorageDue == 1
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

function WANTS.assistRadar(self) --order 75: until the radar is finished
	return not self.OPENING.EVENTS.radar
end

function WANTS.assistLlt(self) --order 75
	return not self.OPENING.EVENTS.llt
end

--order 75: while the lab waits for the stall (OpeningPause); order 83 (pandaro: energy only when the energy is short,
--never because the metal is): only while the energy stalls
function WANTS.energyStall(self)
	return self.OPENING.pause == "energy"
end

local function always()
	return true
end
WANTS.assistLab, WANTS.expand, WANTS.eco = always, always, always

function ManagementTM:wantsJob(job)
	self:refresh(false)
	local wants = WANTS[job]
	return wants ~= nil and wants(self)
end

--a builder of the labs is out: it takes the lowest slot free (SLOTS), each its event; a slot is free again when its
--builder dies, and the next one out takes its jobs. True if it took one: then BuildersTM gives it its job before the
--others look again (OpeningChanged)
function ManagementTM:BuilderOut(builder)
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

function ManagementTM:freeSlot() --the lowest of SLOTS that no builder alive holds; nil if none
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
function ManagementTM:NanoLost()
	if not self.OPENING.EVENTS.nano then
		self:EndOpening("nano lost")
	end
end

--a building of the opening was started for the job
function ManagementTM:OpeningBuilt(job)
	local DONE = self.OPENING.DONE
	DONE[job] = (DONE[job] or 0) + 1
end

--an event of the opening (lab, energyUp, nano, radar, llt): the steps after it start, and the builders that help or wait look
--again. The opening is over with the nano and the light laser tower
function ManagementTM:OpeningEvent(name)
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

function ManagementTM:EndOpening(reason) --the utility decides from now on
	local OPENING = self.OPENING
	if OPENING.over then
		return
	end
	OPENING.over = true
	self:openingLine(reason)
	self.ai.builderstm:OpeningChanged()
end

function ManagementTM:OpeningOver()
	return self.OPENING.over
end

function ManagementTM:OpeningLab(rec) --a lab is finished: the first is the one of the opening, over if it dies (LabGone)
	self.OPENING.LAB = self.OPENING.LAB or rec
end

function ManagementTM:LabGone(rec) --a lab is dead: with the one of the opening, the opening is over
	if rec == self.OPENING.LAB then
		self:EndOpening("lab lost")
	end
end

function ManagementTM:watchOpening() --in the turn: the energy that grows again after the lab; the stall (watchPause)
	local OPENING = self.OPENING
	local up = OPENING.EVENTS.lab and not OPENING.EVENTS.energyUp
	if up and not OPENING.over and self:EnergyUp() then
		self:OpeningEvent("energyUp")
	end
	self:watchPause()
end

--the storage of the resource does not last a turn of SGO: level < (expense - income) * the seconds of a turn
--(Schedule.STEP), of EconomyTM now
local function stalls(economytm, resource)
	local spent = economytm:Now(resource, "expense") - economytm:Now(resource, "income")
	return economytm:Now(resource, "level") < spent * Schedule.STEP / Toolbox.SECOND
end

--order 75 (pandaro): only in the opening, while metal or energy stalls (stalls) the lab waits (LabsTM:hold) and the
--commander makes energy (energyStall); then the lab goes on. The builders that help or wait look again. The black box:
--"[SGO bb] <frame> <team> openpause event=pause res=metal level=12 expense=9.5 income=4.0" when the lab waits,
--"event=resume res=metal ... seconds=14" when it goes on, of the resource that stalled
function ManagementTM:watchPause()
	local OPENING, economytm = self.OPENING, self.ai.economytm
	local pause = nil ---@type string?
	if not OPENING.over then
		pause = stalls(economytm, "metal") and "metal" or stalls(economytm, "energy") and "energy" or nil
	end
	if pause == OPENING.pause then
		return
	end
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

--the resource that stalls in the opening (watchPause), nil if none: the lab waits (LabsTM:hold)
function ManagementTM:OpeningPause()
	return self.OPENING.pause
end

--the energy income over what is asked, with what the labs that build nothing now ask when they build and what the
--commander asks when it helps the lab (its next job), is at least ENERGY_UP, and the energy storage is at least
--ENERGY_UP_LEVEL full
function ManagementTM:EnergyUp()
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

local INPUTS = {} ---@type table<string, fun(self: table): number>

function INPUTS.spots(self) --the spots free and safe for the T1 builder of the team from the start
	local FACTION = self.ai.builderstm.FACTION
	local UNIT = FACTION and self.ai.armygm.UNITS[FACTION.builder]
	return UNIT and self.ai.buildingstm:StartSpots(UNIT, self.SPOTS) or 0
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

--the part of the energy income that the converters, of level 1 and 2, turn into metal, with one more of level 1; huge
--without income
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
--ENERGY_FULL; with a fusion of ours finished (order 58), only the storage under FUSION_ENERGY_LOW. Else 0
function INPUTS.energyWanted(self)
	if self:Input("fusions") > 0 then
		return self:Input("energyLevel") < FUSION_ENERGY_LOW and 1 or 0
	end
	return self:Input("energyAsk") >= ENERGY_ASK and self:Input("energyLevel") < ENERGY_FULL and 1 or 0
end

function INPUTS.energyOver(self) --1 if the storage is over ENERGY_FULL (the converters), else 0
	return self:Input("energyLevel") > ENERGY_FULL and 1 or 0
end

--1 while an energy storage is due (order 83): one more allowed by the income and the storage over ENERGY_FULL; the
--converters wait for it. Else 0
function INPUTS.storageDue(self)
	return self:Input("storagesLeft") > 0 and self:Input("energyOver") == 1 and 1 or 0
end

--1 if the storage is over the level of the converters of level 1 (order 58): T2_CONVERTER_FULL with an eco builder of
--level 2 alive, else ENERGY_FULL; else 0
function INPUTS.converterOver(self)
	local full = self.ai.builderstm:holder(2, "eco") and T2_CONVERTER_FULL or ENERGY_FULL
	return self:Input("energyLevel") > full and 1 or 0
end

--1 if a fusion is wanted (order 52): the rule of the energy, the storage under ENERGY_FULL or the converters that eat
--less than they may (the storage held there by them); else 0
function INPUTS.fusionWanted(self)
	local capacity, use = self:Converters()
	local under = self:Input("energyLevel") < ENERGY_FULL or use < capacity
	return self:Input("energyAsk") >= ENERGY_ASK and under and 1 or 0
end

function ManagementTM:EnergyWanted() --the energy of level 1 by the rule of order 52 (energyWanted)
	self:refresh(false)
	return self.VALUES.energyWanted == 1
end

local function finished(self, kind) --the buildings of the kind of FactionLists, finished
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

function INPUTS.metalHeld(self) --the average part of the metal storage full over the last T2_MINUTES; 0 without
	return self.ai.economytm:LevelPart("metal", T2_MINUTES) or 0
end

function INPUTS.metalSurplus(self) --the metal made over spent in the last T2_MINUTES; 0 without, 2 with nothing spent
	return math.min(self.ai.economytm:MetalRatio(T2_MINUTES) or 0, 2)
end

ManagementTM.OPTIONS, ManagementTM.WEIGHTS = OPTIONS, WEIGHTS
ManagementTM.INPUTS, ManagementTM.INPUT_ORDER = INPUTS, INPUT_ORDER
ManagementTM.OTHER = "tactictm" --the decider asked for the inputs that are not here (advantage)
ManagementTM.lineFamily = "management"

-- the energy

--the builder of level 1, of role (BuildersTM:BuilderRole), makes energy now: by the rule of the energy (energyWanted, order 52),
--or with the metal high and the energy low. Never an advanced builder: its energy is the option energy. With a fusion
--of ours finished, only by the rule of the energy (order 58: the storage under FUSION_ENERGY_LOW, as the option energy)
function ManagementTM:RoleEnergy(role)
	if role == "advanced" then
		return false
	elseif self:Input("fusions") > 0 then
		return self:Input("energyWanted") == 1
	elseif self:Input("metalLevel") > WALL_METAL_LEVEL and self:Input("energyLevel") < WALL_ENERGY_LEVEL then
		return true
	end
	return self:Input("energyWanted") == 1
end

--what makes the energy of the team on land now: solar or wind (FIRST_SOLARS, WIND_AVERAGE, WIND_EARLY)
function ManagementTM:EnergyKind()
	local wind = self.ai.economytm.wind
	if wind > WIND_EARLY then
		return "wind"
	elseif wind <= WIND_AVERAGE then
		return "solar"
	end
	return countOf(self, "solar") < FIRST_SOLARS and "solar" or "wind"
end

-- the economy of level 2

function ManagementTM:EnergyNeeded() --the rule of the fusion (fusionWanted, order 52)
	self:refresh(false)
	return self.VALUES.fusionWanted == 1
end

--an advanced fusion of ours finished and alive, wherever it stands (given to us too)
function ManagementTM:AdvancedAlive()
	local defID = self.ai.builderstm.DEFS.afusion
	for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, "fusion")) do
		if CARD.finished and CARD.defId == defID then
			return true
		end
	end
	return false
end

--the advanced fusion rather than the fusion fusionDefID (nil: none): the energy is needed (EnergyNeeded) and
--FUSIONS_BEFORE_AFUS fusions are finished; or an advanced one is alive: order 89 (pandaro), no more normal ones then,
--with the storage full too (BuildersTM:tryFusion)
function ManagementTM:AdvancedFusion(fusionDefID)
	if not self:EnergyNeeded() then
		return false
	elseif not fusionDefID or self:AdvancedAlive() then
		return true
	end
	local fusions, pending = self.ai.buildingstm:CountOf(fusionDefID)
	return fusions - pending >= FUSIONS_BEFORE_AFUS
end

--what the eco of level 2 makes (order 72, pandaro), in this order: the advanced converter if the energy is not needed
--because the storage is enough (fusionWanted 0, energyOver 1); energy, if the converters eat (Converters) and it does not
--overflow (EconomyTM: excess 0): the fusion (or the advanced one, AdvancedFusion; with the yard free, YardFree), else the
--advanced geothermal; the advanced extractors. BuildersTM:t2EcoJob tries them. The list, how many, and why: stored, converting, overflow
function ManagementTM:T2EcoJobs()
	local JOBS, count = self.T2_JOBS, 0
	local stored = self:Input("fusionWanted") == 0 and self:Input("energyOver") == 1
	local _, use = self:Converters()
	local overflow = self.ai.economytm:Now("energy", "excess") > 0
	if stored then
		count = count + 1
		JOBS[count] = "aconverter"
	end
	if use > 0 and not overflow then
		JOBS[count + 1], JOBS[count + 2] = "fusion", "ageo"
		count = count + 2
	end
	count = count + 1
	JOBS[count] = "mex2"
	return JOBS, count, stored, use > 0, overflow
end

-- the big yards (see YARD_METAL)

---@class SgoYard
---@field UNIT table what is made
---@field builder table? the BuildersB that went to make it
---@field id integer? the unit ID of the building, nil until it is started
---@field second boolean opened with another one open
---@field frame integer when it was opened

function ManagementTM.IsYard(UNIT)
	return UNIT.isImmobile and (UNIT.metalCost or 0) >= YARD_METAL and UNIT.category ~= "turret"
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

--builder may start a big yard: defID is not one, or none is open (the one that it goes to make itself does not count: it
--leaves it), or one is and the storages are full enough (see YARD_METAL). The line blocked, once for every kind until
--the yards change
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

--the economy lets a radar be made now (RADAR_E_FULL): of a static, of an expander, of the commander
function ManagementTM:RadarEconomy()
	return self.ai.economytm:Part("energy", 0) > RADAR_E_FULL
end

-- the economic part of the labs (TacticTM decides them)

--the three economic values of the advanced lab, summed (see T2_INCOME_LOW), and "income=32.0:0.70 stored=0.00:0.00
--nanos=3:1.00" (each value and its part) if text
function ManagementTM:T2Economy(text)
	local economytm = self.ai.economytm
	local stored, income, nanos = economytm:Part("metal", 0), economytm:Now("metal", "income"), self:Input("nanos")
	local incomePart = Toolbox.Ramp(income, T2_INCOME_LOW, T2_INCOME_HIGH)
	local nanosPart = Toolbox.Ramp(nanos, 0, T2_NANOS)
	local sum = incomePart + stored + nanosPart
	if not text then
		return sum
	end
	local form = "income=%.1f:%.2f stored=%.2f:%.2f nanos=%d:%.2f"
	return sum, string.format(form, income, incomePart, stored, stored, nanos, nanosPart)
end

function ManagementTM:MetalSpare() --the metal is held: another T1 lab would spend it (see SPARE_HELD)
	return self:Input("metalHeld") >= SPARE_HELD and self:Input("metalSurplus") >= SPARE_SURPLUS
end

--the economy is enough for the lab of level 3 (see T3_ENERGY); the incomes of energy and metal and the metal stored
function ManagementTM:T3Economy()
	local economytm = self.ai.economytm
	local stored = economytm:Part("metal", 0)
	local energy, metal = economytm:Now("energy", "income"), economytm:Now("metal", "income")
	return energy >= T3_ENERGY and metal >= T3_INCOME - T3_STORED * stored, energy, metal, stored
end

-- the T1 lab to reclaim

--the unit ID of a lab of ours to reclaim: with the metal stored under RECLAIM_LEVEL, a ready T1 lab whose cost is enough
--to finish an advanced lab of ours under way (its cost x the part left; order 34, pandaro: why=finish), or a ready T1 lab
--(not of planes: order 77) while the metal is short over RECLAIM_MINUTES too and an advanced lab of ours makes something
--(why=making); of more, the lowest ID. nil if none. Order 60: none with an advanced lab of ours finished while a T1 lab
--is wanted (TacticTM:T1Want), else it is made again and reclaimed in a round
function ManagementTM:LabToReclaim()
	local tactictm = self.ai.tactictm
	if tactictm:T2Finished() and tactictm:T1Want() then
		return nil
	end
	self:refresh(false)
	if self.VALUES.metalLevel >= RECLAIM_LEVEL then
		return nil
	end
	local LABS, making, left = self.ai.labstm:Labs(), false, 0 ---@type table, boolean, number
	for _, rec in pairs(LABS) do
		if TacticTM.IsAdvanced(rec.UNIT) and rec.ready then
			making = making or spGetUnitIsBuilding(rec.id) ~= nil
		elseif TacticTM.IsAdvanced(rec.UNIT) then
			local _, progress = spGetUnitIsBeingBuilt(rec.id)
			left = math.max(left, rec.UNIT.metalCost * (1 - (progress or 1)))
		end
	end
	local finish, found = nil, nil ---@type integer?, integer?
	local UNITS = self.ai.armygm.UNITS
	for _, rec in pairs(LABS) do
		if rec.ready and not TacticTM.IsAdvanced(rec.UNIT) and not Toolbox.MakesAir(rec.UNIT, UNITS) then
			found = (not found or rec.id < found) and rec.id or found
			local enough = left > 0 and rec.UNIT.metalCost >= left
			finish = enough and (not finish or rec.id < finish) and rec.id or finish
		end
	end
	if finish then
		self.reclaimWhy = "finish"
		return finish
	end
	local held = self.ai.economytm:LevelPart("metal", RECLAIM_MINUTES)
	if not making or not held or held >= RECLAIM_LEVEL then
		return nil
	end
	self.reclaimWhy = "making"
	return found
end

function ManagementTM:ReclaimStarted(builder, labId) --a builder goes to reclaim the T1 lab
	if self.reclaimId ~= labId then
		self.reclaimId = labId
		local text = "lab=%d builder=%d metal_level=%.2f why=%s"
		self.ai.tactictm:t2Line(
			"reclaim",
			string.format(text, labId, builder.id, self.VALUES.metalLevel, self.reclaimWhy)
		)
	end
end

-- order 62 (pandaro): the nano turrets reclaim the old economy. After our second fusion finished (the advanced ones
-- too), with the metal stored under NANO_METAL of the storage and the energy stored over ENERGY_FULL, the nano
-- turrets closest to NanoCentre (the lab of the highest level), until their buildpower is a NANO_PART of the one of all
-- of ours (one at least), reclaim the energy of level 1 in their reach: solar, advanced solar, wind, tidal (never
-- extractors, storages, converters, towers, labs), one at a time each, the closest. Out of those conditions, or without
-- a building, back to their patrol. Lines nanoreclaim of the black box: start, target, back
local NANO_METAL = 0.5
local NANO_PART = 0.1
local OLD_ENERGY = { "solar", "wind", "tidal" } ---@type string[] the categories of ArmyGM, of level 1

local SORT_DISTANCE = {} ---@type table<integer, number> the distances of chooseNanos, for closerNano

local function closerNano(a, b) --of two nano turrets, the closer to NanoCentre, then the lower ID
	local da, db = SORT_DISTANCE[a.id], SORT_DISTANCE[b.id]
	return da < db or da == db and a.id < b.id
end

function ManagementTM:NanoAdd(nano)
	self.NANOS[nano.id] = nano
end

function ManagementTM:NanoRemove(nano)
	self:NanoFree(nano)
	nano.reclaimID = nil
	self.NANOS[nano.id] = nil
end

function ManagementTM:NanoFree(nano) --the building that it reclaims is free for the others
	local buildingID = nano.reclaimID
	if buildingID and self.NANO_TAKEN[buildingID] == nano.id then
		self.NANO_TAKEN[buildingID] = nil
	end
end

function ManagementTM:nanoReclaimOn() --the conditions (see NANO_METAL)
	return self:Input("fusions") >= 2
		and self:Input("metalLevel") < NANO_METAL
		and self:Input("energyLevel") > ENERGY_FULL
end

--the nano turrets that reclaim (see NANO_METAL): chosen true on them, false on the others; how many and their
--buildpower, and the buildpower of all
function ManagementTM:chooseNanos()
	local LIST, DISTANCE, count, total = self.NANO_LIST, self.NANO_DISTANCE, 0, 0
	local x, z = self.ai.placementtm:NanoCentre()
	for id, nano in pairs(self.NANOS) do
		local nanoX, _, nanoZ = spGetUnitPosition(id)
		nano.chosen = false
		if nanoX and x then
			count = count + 1
			LIST[count] = nano
			DISTANCE[id] = (nanoX - x) ^ 2 + (nanoZ - z) ^ 2
			total = total + (nano.UNIT.buildSpeed or 0)
		end
	end
	Toolbox.ClearTail(LIST, count)
	SORT_DISTANCE = DISTANCE
	table.sort(LIST, closerNano)
	local chosen, power = 0, 0
	while chosen < count and (chosen == 0 or power < total * NANO_PART) do
		chosen = chosen + 1
		LIST[chosen].chosen = true
		power = power + (LIST[chosen].UNIT.buildSpeed or 0)
	end
	return chosen, power, total
end

--of our energy of level 1 finished in the reach of the nano turret, not reclaimed by another, the closest; nil if none
function ManagementTM:oldEnergy(nano)
	local x, _, z = spGetUnitPosition(nano.id)
	local reach = nano.UNIT.buildDistance or 0
	local best, least = nil, reach * reach ---@type table?, number
	for _, key in ipairs(x and OLD_ENERGY or NONE) do
		for _, CARD in ipairs(self.ai.alliesam:List(self.teamId, key)) do
			local taken = self.NANO_TAKEN[CARD.id]
			local free = CARD.finished and not CARD.dead and (not taken or taken == nano.id)
			local distance = CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 or math.huge
			if free and not TacticTM.IsAdvanced(CARD.UNIT) and distance <= least then
				best, least = CARD, distance
			end
		end
	end
	return best
end

--in the turn (see NANO_METAL)
function ManagementTM:watchNanos()
	local on = self:nanoReclaimOn()
	local count, power, total = 0, 0, 0
	if on then
		count, power, total = self:chooseNanos()
	end
	if on ~= (self.nanosOn == true) and DebugGM.BLACKBOX then
		local text = on and string.format("event=start nanos=%d bp=%d total=%d", count, power, total) or "event=stop"
		DebugGM.BB(spGetGameFrame(), self.teamId, "nanoreclaim", text)
	end
	self.nanosOn = on
	for id, nano in pairs(self.NANOS) do
		local CARD = on and nano.chosen and self:oldEnergy(nano)
		if nano.reclaimID and (not CARD or CARD.id ~= nano.reclaimID) then
			self.NANO_TAKEN[nano.reclaimID] = nil
			if not CARD then
				self:nanoLine(nano, "back", nil)
				nano:Back()
			end
		end
		if CARD and CARD.id ~= nano.reclaimID then
			self.NANO_TAKEN[CARD.id] = id
			self:nanoLine(nano, "target", CARD)
			nano:Reclaim(CARD.id)
		end
	end
end

function ManagementTM:nanoLine(nano, event, CARD) --a line nanoreclaim of the black box
	if DebugGM.BLACKBOX then
		local building = CARD and string.format(" building=%d name=%s", CARD.id, CARD.UNIT.name) or ""
		local text = string.format("event=%s unit=%d%s", event, nano.id, building)
		DebugGM.BB(spGetGameFrame(), self.teamId, "nanoreclaim", text)
	end
end

-- the lines and the state

--"[SGO opening] team=1 frame=900 event=builder1 commander=energyShort+assistNano builder1=nano+assistNano builder2=-":
--the program of every executor after an event (- none: the utility)
function ManagementTM:openingLine(event)
	if not DebugGM.LINES.tacticStats then
		return
	end
	local OPENING, PARTS = self.OPENING, {}
	for n, who in ipairs(EXECUTORS) do
		local STEP = not OPENING.over and self:stepOf(who)
		local program = "-"
		if STEP and STEP.JOBS then
			program = table.concat(STEP.JOBS, "+")
		end
		PARTS[n] = who .. "=" .. program
	end
	Spring.Echo(
		string.format(
			"[SGO opening] team=%d frame=%d event=%s over=%s %s",
			self.teamId,
			spGetGameFrame(),
			event,
			tostring(OPENING.over),
			table.concat(PARTS, " ")
		)
	)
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
	self:jobLine(self:OpeningSlot(builder) or "-", builder.id, job)
end

function ManagementTM:StateText() --"over", or "at builder1", its last event: the opening, for the drawing of TacticTM
	local OPENING, step = self.OPENING, "-"
	for _, event in ipairs(OPENING_EVENTS) do
		if OPENING.EVENTS[event] then
			step = event
		end
	end
	return OPENING.over and "over" or "at " .. step
end
