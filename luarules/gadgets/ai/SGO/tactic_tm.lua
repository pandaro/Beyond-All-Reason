shard_include("openings")
shard_include("toolbox")
shard_include("chooser")
shard_include("debug_gm")

--what the team does but its economy (ManagementTM, order 89), as a utility AI (Chooser): the army, the labs, the
--defence. The executors do the intents and do not decide: a builder takes the first intent to build that it can do, of
--the ones here and of ManagementTM together (BuildersTM:toBuild), a lab (LabsTM) and a squad of the army (MilitaryTM)
--pick theirs here; a lab keeps it while it is not beaten by more than COMMIT, a squad until its mission is over
TacticTM = class(Chooser)

--TEMPORARY, all the numbers: a first tuning, to be measured
local COMMIT = 0.3 --@tune 0.15 0.6 an intent of a lab or of a group is left for another whose score is this part over it
local ARMY_MINUTES = 3 --@tune 2 6 the window of the shares of the metal spent and of the energy a metal, in minutes of game
local AIR_SCOUT_SHARE = 0.5 --@tune 0.25 1 the scouts of the air wanted over the ones of the ground (T81, the user: 0.5)
local RADAR_PLANES = 1 --@tune 1 3 the radar planes wanted (T81, the user: few)
--order 35: without enemies in the air seen for so long, the antiair holds at its least (watchAir)
local NO_AIR_MINUTES = 10 --@tune 5 20
local RADAR_LEAST = 1000 --@tune 500 2000 elmos of radar from which a building of ours is a radar for the cover of the extractors
--the advantage: the metal of our army, alive or in a lab, over the metal of the mobile enemies that shoot, seen or
--guessed on the radar, and of the ones seen before that are in the pile of EnemyAM, without a place (PileMetal), both with
--ADVANTAGE_EVEN more: about 1 while both are small. The user: ahead, no towers; behind, towers, and the eco before the
--army
local ADVANTAGE_EVEN = 300 --@tune 150 600
--the options: family build (job: what BuildersTM builds, pending: how many may be under way at once, none if not
--given), batch (type: the purpose of LotsGM; which unit is for CompositionTM). The family military
--(mode: the mission of MilitaryTM) is added by the files of the missions (AddOption), with their inputs (AddInput)
local OPTIONS = {
	{
		name = "defence",
		family = "build",
		job = "defence",
		pending = 2,
		CONSIDERATIONS = {
			--the share of the defence over its target: a veto from 1.4 on, and with no target
			{ input = "defenceQuota", curve = "inverse", from = 0.6, to = 1.4 },
			{ input = "defenceNeed", curve = "linear", from = 0, to = 0.3 }, --the score of the best point
			--order 34 (pandaro): not the metal stored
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
		name = "lab:t2",
		family = "build",
		job = "t2lab",
		pending = 1,
		CONSIDERATIONS = { --the user (order 82): the income, the storage, the nanos and the army; the incomes only
			--lower it (STAI labshst.lua: E.income 600 over the one of the last lab; needT2: M.income > 20 and E.income > 800)
			{ input = "t2Labs", curve = "inverse", from = 0, to = 1 }, --one advanced lab, once for now
			{ input = "t2Due", curve = "linear", from = 0, to = 1 }, --a sum of four values (tactic_t2.lua)
			{ input = "metalIncome", curve = "soft", from = 8, to = 14, floor = 0.7 }, --DSD (T57b): 8-25 by minute 10
			{ input = "energyIncome", curve = "soft", from = 150, to = 300, floor = 0.7 }, --DSD: at most 410 by 15
			--the user: no T2 when the base is about to fall, the threat on it over our force; a bit behind but safe, T2
			{ input = "baseDanger", curve = "inverse", from = 1, to = 1.5 },
		},
	},
	{
		name = "batch:builder",
		family = "batch",
		type = "builder",
		CONSIDERATIONS = {
			--a builder due by the cadence of order 63 (BuildersDue)
			{ input = "labBuilders", curve = "inverse", from = -1, to = 0 },
			{ input = "spots", curve = "linear", from = 0, to = 6, floor = 0.7 },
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
			--no army from a lab not of the land while one of the land is ready (tactic_roles.lua)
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

--the weight of every option (an option without one is not done); the shares of the metal spent that the team aims at,
--in the opening and after it (the user, 7, 9 and 10 December 2026: eco, defence, army). The one of the defence is a
--target to spend (the user: "if you have a budget of 20%, use it in the best place"): the option defence is wanted fully
--under 0.6 of it, half at it, never from 1.4 of it (defenceQuota), where the points of PlacementTM want towers. TEMPORARY
local WEIGHTS = {
	defence = 1,
	lab = 1,
	["lab:t2"] = 2.5,
	["batch:builder"] = 1,
	["batch:army"] = 1,
	["batch:scout"] = 1,
	["batch:rez"] = 1, --order 30: the rez and the layers of mines (military_rez.lua)
	["military:attack"] = 1,
	["military:raid"] = 1.5, --T78: the raiders raid while there is a target or a builder to escort
}
local SHARES = {
	opening = { eco = 0.4, defence = 0.2, army = 0.4 },
	after = { eco = 0.4, defence = 0.2, army = 0.4 },
}

--the inputs that depend on the group of the army that asks: the others are the same for the whole team
--(or of the lab that asks: labBuilders)
---@type table<string, boolean>
local GROUP_INPUTS = { labBuilders = true, labRoleQuota = true, scoutRatio = true } --and the ones of MilitaryTM (AddInput)
--the inputs in the order they are worked out (Chooser): baseDanger reads baseThreat, the quotas the shares. The ones of
--the economy that the options here read (spots, metalIncome, energyIncome) are of ManagementTM
local INPUT_ORDER = {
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
	"unscouted",
	"radarGaps",
	"defenceNeed",
	"labBuilders",
	"labRoleQuota",
	"baseThreat",
	"baseDanger",
	"t2Labs",
	"t2Due",
	"t2Building",
	"newLab",
} ---@type string[] then the inputs of AddInput, in the order they come
---@type table<string, boolean> the purposes of LotsGM that fight
local FIGHTING = { scout = true, army = true }
--frames between two summaries [SGO tactic]; with DebugGM.LINES.tacticStats, a line [SGO tactic] when the choice of an
--executor changes (the first three options, their scores, the considerations of the first)
local STATS_FRAMES = 1800
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition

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
	self:initChoices()
	self.KIND_OF_LAB = {} ---@type table<integer, string?> lab def ID -> land, air or water (LabKind)
	self.airState = nil ---@type string? of the antiair for PlacementTM: hold or nil (watchAir)
	self.FAMILIES = {} ---@type table<string, table[]> family -> its options, scored for who picks
	for rank, OPTION in ipairs(OPTIONS) do
		local LIST = self.FAMILIES[OPTION.family] or {}
		self.FAMILIES[OPTION.family] = LIST
		LIST[#LIST + 1] = self:newRecord(OPTION, rank)
	end
	self.CHOSEN = {} ---@type table<table, table?> who picks (a lab, a group) -> the record of its intent
	self.REFUSED = {} ---@type table<table, table<string, boolean>> who picks -> the options it could not do at its pick
	--the metal and the energy of the units of ours finished in the last ARMY_MINUTES, the oldest first from spentFirst
	self.SPENT_FRAME, self.SPENT_METAL, self.SPENT_ARMY = {}, {}, {} ---@type integer[], number[], boolean[]
	self.SPENT_DEFENCE = {} ---@type boolean[]
	self.spentFirst, self.spentLast = 1, 0 ---@type integer, integer
	self.spentAll, self.spentArmy = 0, 0 ---@type number, number
	self.spentDefence = 0 ---@type number
	self.GAPS = {} ---@type number[] x, z of the extractors and points of ours out of radar, in a row
	self.gapCount = 0 ---@type integer
	self.frontX, self.frontZ = nil, nil ---@type number?, number? the front point, once found
	self.nextStats = STATS_FRAMES ---@type integer
	self.drawDebug = false ---@type boolean switched by /luarules sgodebug (DebugGM)
	self.DRAW_POS = { x = 0, z = 0 } ---@type table
	self:initLabs()
	self:initT2()
	self:EchoDebug("TacticTM STOP")
end

-- what the executors ask

--the intent of the family for who picks (a lab, a group; CONTEXT the lab or the group, for their own inputs), done by
--executor:Accept(record, who), that is true if it does it. The one it has, while it is not vetoed or beaten by more
--than COMMIT; else the best one that it does. nil if none
function TacticTM:Pick(who, family, executor, CONTEXT)
	local LIST = self:scoreFamily(family, CONTEXT)
	local REFUSED = self.REFUSED[who] or {}
	self.REFUSED[who] = REFUSED
	for name in pairs(REFUSED) do
		REFUSED[name] = nil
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
			REFUSED[kept.name] = true
		end
		if RECORD == current then
			current = nil
		end
		if not REFUSED[RECORD.name] then
			if executor:Accept(RECORD, who) then
				return self:chose(who, RECORD, LIST)
			end
			REFUSED[RECORD.name] = true
		end
	end
	self.CHOSEN[who] = nil
	return nil
end

function TacticTM:Release(who) --its intent is over (done or failed), or who is dead: the next pick is a new one
	self.CHOSEN[who], self.REFUSED[who] = nil, nil
end

-- the turn

function TacticTM:Update()
	self:watchAir()
	self:look()
	self:watchGift()
	self:DrawDebug()
	if DebugGM.LINES.tacticStats and self.valuesFrame >= self.nextStats then
		self.nextStats = self.nextStats + STATS_FRAMES
		self:writeSummary()
	end
end

--without enemies in the air seen for NO_AIR_MINUTES, the antiair holds at its least (PlacementTM:SetAir)
function TacticTM:watchAir()
	local airState = nil ---@type string?
	if spGetGameFrame() - self.ai.enemyam:LastAir() >= NO_AIR_MINUTES * Toolbox.MINUTE then
		airState = "hold"
	end
	if airState ~= self.airState then
		self.airState = airState
		self.ai.placementtm:SetAir(airState)
	end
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

function TacticTM:chose(who, RECORD, LIST)
	if self.CHOSEN[who] ~= RECORD then
		self.CHOSEN[who] = RECORD
		if DebugGM.LINES.tacticStats then
			self:writeLine(who, RECORD, LIST, nil)
		end
	end
	return RECORD
end

-- the front

--x, z of the front: of the points of ControlAM contested, or on the frontier and not of the enemy, the closest to the
--base. Kept once found; nil while there is none
function TacticTM:FrontPoint()
	if self.frontX then
		return self.frontX, self.frontZ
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
			least, self.frontX, self.frontZ = distance, POINT.POS.x, POINT.POS.z
		end
	end
	return self.frontX, self.frontZ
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

-- the inputs: one small function each, a number

local INPUTS = {} ---@type table<string, fun(self: table, GROUP: table?): number>

function INPUTS.defences(self)
	local defID = self.ai.builderstm.DEFS.llt
	return defID and self.ai.buildingstm:CountOf(defID) or 0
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
		return self:Input("scouts") / want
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

--the units finished before the last ARMY_MINUTES leave the window of the spending, and its sums: before any input is
--read (armyShare and defenceShare read the sums)
function TacticTM:dropOld(frame)
	local from = frame - ARMY_MINUTES * Toolbox.MINUTE
	local FRAMES = self.SPENT_FRAME
	while self.spentFirst <= self.spentLast and FRAMES[self.spentFirst] <= from do
		local n = self.spentFirst
		local metal = self.SPENT_METAL[n]
		self.spentAll = self.spentAll - metal
		self.spentArmy = self.spentArmy - (self.SPENT_ARMY[n] and metal or 0)
		self.spentDefence = self.spentDefence - (self.SPENT_DEFENCE[n] and metal or 0)
		FRAMES[n], self.SPENT_METAL[n], self.SPENT_ARMY[n] = nil, nil, nil
		self.SPENT_DEFENCE[n] = nil
		self.spentFirst = n + 1
	end
	if self.spentFirst > self.spentLast then
		self.spentFirst, self.spentLast, self.spentAll, self.spentArmy = 1, 0, 0, 0
		self.spentDefence = 0
	end
end

--the metal of the units that fight over the metal of everything finished in the last ARMY_MINUTES; its target if none
function INPUTS.armyShare(self)
	return self.spentAll > 0 and self.spentArmy / self.spentAll or self:Shares().army
end

--the metal of the towers over the metal of everything finished in the last ARMY_MINUTES; its target if none
function INPUTS.defenceShare(self)
	return self.spentAll > 0 and self.spentDefence / self.spentAll or self:Shares().defence
end

local function quota(share, target) --a share over its target; huge with no target
	return target > 0 and share / target or math.huge
end

function INPUTS.armyQuota(self)
	return quota(self:Input("armyShare"), self:Shares().army)
end

function INPUTS.defenceQuota(self)
	return quota(self:Input("defenceShare"), self:Shares().defence)
end

function INPUTS.unscouted(self) --the part of the cells not seen for a while, at the last sweep of ScoutedAM
	return self.ai.scoutedam:Unscouted()
end

--a radar of the alliance (order 43), built or under way (the buildings of every team of the alliance with RADAR in the
--register of AlliesAM, with a reach of RADAR_LEAST or more), reaches x, z
function TacticTM:InRadar(x, z)
	local alliesam = self.ai.alliesam
	for _, team in ipairs(alliesam.TEAMS) do
		for _, CARD in ipairs(alliesam:List(team, "RADAR")) do
			local reach = CARD.UNIT.radarDistance
			if reach >= RADAR_LEAST and CARD.x and (CARD.x - x) ^ 2 + (CARD.z - z) ^ 2 <= reach * reach then
				return true
			end
		end
	end
	return false
end

--the radars of the alliance, built or under way, that count for InRadar
function TacticTM:Radars()
	local alliesam, count = self.ai.alliesam, 0
	for _, team in ipairs(alliesam.TEAMS) do
		for _, CARD in ipairs(alliesam:List(team, "RADAR")) do
			if CARD.UNIT.radarDistance >= RADAR_LEAST then
				count = count + 1
			end
		end
	end
	return count
end

local function addGap(self, x, z) --only where the team may work (BuildingsTM:MayWork, order 43)
	if self.ai.buildingstm:MayWork(x, z) and not self:InRadar(x, z) then
		local GAPS, n = self.GAPS, self.gapCount + 1
		GAPS[2 * n - 1], GAPS[2 * n], self.gapCount = x, z, n
	end
end

--our extractors, the points of ControlAM ours or contested and the entries of StaticAM in our territory or contested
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
	local staticam, controlam, CELLS = self.ai.staticam, self.ai.controlam, self.ai.gridgm.CELLS
	for _, i in ipairs(staticam.Entries and staticam:Entries() or {}) do
		local territory = controlam:TerritoryAt("G", i)
		if territory == "ours" or territory == "contested" then
			addGap(self, CELLS[i].POS.x, CELLS[i].POS.z)
		end
	end
	return self.gapCount
end

--a builder is due for the lab (order 63, TacticTM:BuildersDue): -1, else 0. Without a lab that asks, -1 if one of the
--ready labs has one due; 0 without a lab, or for a lab that makes no builder
function INPUTS.labBuilders(self, rec)
	local labstm = self.ai.labstm
	if rec then
		return self:BuildersDue(rec) and -1 or 0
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

--our army over the enemy's, in metal: the army of LabsTM, alive or in a lab, over the one of an enemy team on average
--(EnemyAM:ArmyPerTeam, the mobile enemies that shoot seen or guessed and the pile), both with ADVANTAGE_EVEN
function INPUTS.advantage(self)
	local _, ours = self.ai.labstm:ArmyMetal(0)
	return (ours + ADVANTAGE_EVEN) / (self.ai.enemyam:ArmyPerTeam(true) + ADVANTAGE_EVEN)
end

--the score of the best point to defend (PlacementTM), 0 if none
function INPUTS.defenceNeed(self)
	return self.ai.placementtm:Need()
end

TacticTM.OPTIONS, TacticTM.WEIGHTS = OPTIONS, WEIGHTS
TacticTM.INPUTS, TacticTM.INPUT_ORDER, TacticTM.GROUP_INPUTS = INPUTS, INPUT_ORDER, GROUP_INPUTS
TacticTM.OTHER = "managementtm" --the decider asked for the inputs that are not here: the economy
TacticTM.lineFamily = "tactic"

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
	return self.ai.managementtm:OpeningOver() and SHARES.after or SHARES.opening
end

-- the events: the metal and the energy of the units finished, the radars

function TacticTM:UnitCreated(_, unitDefId, teamId)
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	if teamId ~= self.teamId or not UNIT or not UNIT.isImmobile then
		return
	end
	self:t2Created(unitDefId)
end

--a unit of ours finished, built or given (AIBase:UnitGiven tells a unit given as created, and built if it is
--finished): it is there; what it cost is spent only if the team built it, as its card says (not given)
function TacticTM:UnitBuilt(unit, unitDefId, teamId)
	if teamId ~= self.teamId then
		return
	end
	local unitID = unit:ID()
	self:unitArrived(unitID, unitDefId)
	local CARD = self.ai.alliesam:Unit(unitID) ---@type table?
	if not (CARD and CARD.given) then
		self:countSpent(unitID, unitDefId)
	end
end

--a unit of ours finished, built or given: the level 2, the black box
function TacticTM:unitArrived(unitID, unitDefId)
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	if UNIT and UNIT.isImmobile then
		self:t2Built(unitDefId)
		if DebugGM.BLACKBOX and PlacementTM.IsTower(UNIT) then
			self:bbTower(unitID, UNIT)
		end
	end
end

--the metal and the energy of a unit of ours built, in the window of the shares; the tower and the radar of the base
--of the opening are eco, not defence (ManagementTM:OutOfShare)
function TacticTM:countSpent(unitID, unitDefId)
	local UNIT = self.ai.armygm.DEFS[unitDefId] ---@type table?
	local metal = UNIT and UNIT.metalCost or 0
	if metal <= 0 then
		return
	end
	local n = self.spentLast + 1
	local purpose = self.ai.lotsgm:PurposeOf(unitDefId)
	local army = purpose ~= nil and FIGHTING[purpose] == true
	local defence = UNIT ~= nil and PlacementTM.IsTower(UNIT) and not self.ai.managementtm:OutOfShare(unitID)
	self.SPENT_FRAME[n], self.SPENT_METAL[n], self.SPENT_ARMY[n] = spGetGameFrame(), metal, army
	self.SPENT_DEFENCE[n] = defence
	self.spentLast = n
	self.spentAll = self.spentAll + metal
	self.spentArmy = self.spentArmy + (army and metal or 0)
	self.spentDefence = self.spentDefence + (defence and metal or 0)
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
--the state of the opening and the first option to build, of ManagementTM or of here, with the advantage, on the base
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
end

--"opening at builder1 | build mex 0.80 | advantage 1.20 | air off"
function TacticTM:stateText()
	local managementtm = self.ai.managementtm
	local first, other = managementtm:firstBuild(), self:firstBuild()
	if not first or other and other.score > first.score then
		first = other
	end
	return string.format(
		"opening %s | build %s %.2f | advantage %.2f | air %s",
		managementtm:StateText(),
		first and first.name or "-",
		first and first.score or 0,
		self.VALUES.advantage or 0,
		self.ai.placementtm.air or "off"
	)
end

-- the stats

function TacticTM:writeSummary() --the inputs that tell how the team goes
	local VALUES = self.VALUES
	local placementtm, managementtm = self.ai.placementtm, self.ai.managementtm ---@type table, table
	Spring.Echo(
		string.format(
			"[SGO tactic] team=%d frame=%d summary army_share=%.2f defence_share=%.2f defence_need=%.2f towers=%d"
				.. " advantage=%.2f least=G:%d,A:%d air=%s builders=%d fighters=%d scouts=%d nanos=%d"
				.. " defences=%d force=%d base_threat=%d unscouted=%.2f metal_level=%.2f energy_level=%.2f"
				.. " energy_ask=%.2f lab_builders=%.2f radar_gaps=%d storages=%d mstorages=%d converted=%.2f",
			self.teamId,
			self.valuesFrame,
			VALUES.armyShare,
			VALUES.defenceShare,
			VALUES.defenceNeed,
			#self.ai.alliesam:List(self.teamId, "turret"),
			VALUES.advantage,
			placementtm.LEAST.G,
			placementtm.LEAST.A,
			placementtm.air or "off",
			VALUES.builders,
			VALUES.fighters,
			VALUES.scouts,
			managementtm:Input("nanos"),
			VALUES.defences,
			VALUES.armyForce,
			VALUES.baseThreat,
			VALUES.unscouted,
			managementtm:Input("metalLevel"),
			managementtm:Input("energyLevel"),
			managementtm:Input("energyAsk"),
			VALUES.labBuilders,
			VALUES.radarGaps,
			managementtm:Input("storages"),
			managementtm:Input("mstorages"),
			math.min(managementtm:Input("converted"), 99)
		)
	)
end

shard_include("tactic_labs")
shard_include("tactic_t2")
shard_include("tactic_roles")
shard_include("tactic_push")
