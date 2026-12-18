shard_include("toolbox")
shard_include("utility")
shard_include("faction_lists")

--the kind of the labs of the team (the user, 7 December 2026): the first lab, and another T1 lab only when no lab of
--ours reaches the targets (the option lab of TacticTM). A utility on the T1 labs that the commander builds but the ones that
--make planes (the air is a role of its own), each at the place where BuildingsTM would open it now (LabSite); a lab
--without one, as a shipyard with no water near the start, is out. The considerations, as the ones of TacticTM: vote,
--the rating of STAI (STAI/labshst.lua, factoriesRating): the part of the map and the part of the metal spots in the
--network (MapGM) of every unit of the army of the lab at its place, on average over the units, each over the best lab,
--and their mean; reach, the part of the targets that the units reach from there, on average over the units: a veto at
--0. The score is their product by the weight of the lab: HOVER_WEIGHT for a lab of hovers (the user: little efficient,
--avoided as much as possible), 1 for the others. TEMPORARY, all the numbers
local LAB_CONSIDERATIONS = {
	{ input = "vote", curve = "linear", from = 0, to = 1 },
	{ input = "reach", curve = "linear", from = 0, to = 0.5 },
}
TacticTM.LAB_CONSIDERATIONS = LAB_CONSIDERATIONS
local HOVER_WEIGHT = 0.05 --@tune 0.025 0.1
local LAB_RECHECK = 900 --@tune 450 1800 frames between two choices of another lab, while no lab of ours reaches the targets
--order 15: a lab spends at most what its units take to come out (Comet, with 34 nanos: a bot of 54 metal started every
--60-70 frames, built in 20). With the metal held (metalHeld at SPARE_HELD or more and metalSurplus at SPARE_SURPLUS or
--more) another lab of the kind of our first T1 lab of the land, while our T1 labs of the land,
--built, under way or taken by a builder, are fewer than SPARE_LABS (spareLab). Order 60 (pandaro): 1, the second T1 lab
--put off (the T2 first); the code stays, for maps with water or for the air
local SPARE_LABS = 1 --@tune 1 4
local SPARE_HELD = 0.6 --@tune 0.3 0.9
local SPARE_SURPLUS = 1.05 --@tune 1.05 1.6 1.3 (n02-n06): the storage full from minute 9, the surplus at 1.1-1.5
--order 63 (pandaro): the most builders of a lab come from the map. The road of the extractors: on the piece of the map
--the builders of the lab go on (MapGM: the component where the lab is), its spots times their mean distance from the
--closest other one. Most = BUILDERS_LEAST + (BUILDERS_TOP - BUILDERS_LEAST) * min(1, road / (2 * median)), rounded;
--BUILDERS_LEAST with fewer than 2 spots. The medians, by mtype of SGO, from the analyser of the maps of pandaro
--(~/.spring/maps/profilo_mappe.py, 236 maps), in elmos:
local ROAD_MEDIAN = { veh = 34691, bot = 36186, hov = 41200, amp = 41702, spider = 36812, shp = 13392, sub = 13327 }
local BUILDERS_LEAST = 4 --the builders of a lab at least (pandaro: the risk is to have too few)
local BUILDERS_TOP = 10
TacticTM.BUILDERS_LEAST = BUILDERS_LEAST

local spGetGameFrame = Spring.GetGameFrame
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetTeamInfo = Spring.GetTeamInfo

local INPUTS = TacticTM.INPUTS

function TacticTM:initLabs() --for NewLab
	self.newLabId = nil ---@type integer? the other lab of the last choice
	self.newLabFrame = 0 ---@type integer when it is chosen again
	self.newLabWritten = false ---@type boolean its line is written
end

--the T1 labs that COMMANDER builds (the hovers are 1.5), but the ones that make planes: their UNITs
function TacticTM:labKinds(COMMANDER)
	local UNITS = self.ai.armygm.UNITS
	local LIST = {}
	for _, name in ipairs(COMMANDER.BUILDS) do
		local UNIT = UNITS[name] ---@type table?
		if UNIT and UNIT.isFactory and UNIT.techLevel < 2 and not Toolbox.MakesAir(UNIT, UNITS) then
			LIST[#LIST + 1] = UNIT
		end
	end
	return LIST
end

--x, z of the targets in a row and their count: the ones of the last choice of CompositionTM, else the starts of the
--living enemies
function TacticTM:labTargets()
	local TARGETS, count = {}, 0
	local compositiontm = self.ai.compositiontm
	if compositiontm and compositiontm.targetCount > 0 then
		for k = 1, 2 * compositiontm.targetCount do
			TARGETS[k] = compositiontm.TARGETS[k]
		end
		return TARGETS, compositiontm.targetCount
	end
	for teamId in pairs(self.ai.enemyam.ENEMY_TEAMS) do
		local x, _, z = spGetTeamStartPosition(teamId)
		local _, _, isDead = spGetTeamInfo(teamId, false)
		if x and x >= 0 and not isDead then
			count = count + 1
			TARGETS[2 * count - 1], TARGETS[2 * count] = x, z
		end
	end
	return TARGETS, count
end

---@class LabRecord
---@field UNIT table the lab
---@field area number
---@field spots number
---@field reach number
---@field weight number
---@field score number
---@field vote number
---@field VALUES number[] of the considerations
---@field RESULTS number[] what their curves gave
---@field x number? its place
---@field z number?
---@field out string? why it is out

--the data of a lab at its place: the means over its army of the part of the map, of the spots and of the targets
--reached; its weight; why it is out ("place", "army"), nil if it is not
function TacticTM:rateLab(UNIT, COMMANDER, TARGETS, count)
	local mapgm = self.ai.mapgm
	local DEFS = self.ai.armygm.DEFS
	---@type LabRecord
	local REC = {
		UNIT = UNIT,
		area = 0,
		spots = 0,
		reach = 0,
		weight = 1,
		score = 0,
		vote = 0,
		VALUES = {},
		RESULTS = {},
	}
	REC.x, REC.z = self.ai.placementtm:LabSite(UNIT.defId, COMMANDER)
	local ARMY = self.ai.lotsgm:Candidates(UNIT.defId, "army") or {}
	if not REC.x then
		REC.out = "place"
		return REC
	elseif #ARMY == 0 then
		REC.out = "army"
		return REC
	end
	local hovers = 0
	for _, defId in ipairs(ARMY) do
		local mtype = DEFS[defId].mtype
		local area, spots = mapgm:NetworkShare(mtype, REC.x, REC.z)
		local reached = 0
		for n = 1, count do
			if mapgm:Reachable(mtype, REC.x, REC.z, TARGETS[2 * n - 1], TARGETS[2 * n]) then
				reached = reached + 1
			end
		end
		REC.area, REC.spots = REC.area + area, REC.spots + spots
		REC.reach = REC.reach + (count > 0 and reached / count or 0)
		hovers = hovers + (mtype == "hov" and 1 or 0)
	end
	REC.area, REC.spots, REC.reach = REC.area / #ARMY, REC.spots / #ARMY, REC.reach / #ARMY
	REC.weight = hovers * 2 > #ARMY and HOVER_WEIGHT or 1
	return REC
end

local function lowerDefId(a, b) --of two labs as high, the lower unit def ID first
	return a.UNIT.defId < b.UNIT.defId
end

--the lab of side to build: its unit def ID, nil if none reaches a target (with fallback, the best vote then: a team
--needs a lab), and the records of the labs scored, the best first. EXCEPT: unit def IDs left out
function TacticTM:ChooseLab(side, EXCEPT, fallback)
	local FACTION = FactionLists[side]
	local COMMANDER = FACTION and self.ai.armygm.UNITS[FACTION.commander] ---@type table?
	if not COMMANDER then
		return nil, {}
	end
	local TARGETS, count = self:labTargets()
	local RECORDS = {} ---@type LabRecord[]
	local bestArea, bestSpots = 0, 0 ---@type number, number
	for _, UNIT in ipairs(self:labKinds(COMMANDER)) do
		if not (EXCEPT and EXCEPT[UNIT.defId]) then
			local REC = self:rateLab(UNIT, COMMANDER, TARGETS, count)
			RECORDS[#RECORDS + 1] = REC
			bestArea, bestSpots = math.max(bestArea, REC.area), math.max(bestSpots, REC.spots)
		end
	end
	for _, REC in ipairs(RECORDS) do
		REC.vote = (Utility.OverBest(REC.area, bestArea) + Utility.OverBest(REC.spots, bestSpots)) / 2
		REC.VALUES[1], REC.VALUES[2] = REC.vote, REC.reach
		REC.score = Utility.Score(REC, LAB_CONSIDERATIONS, REC.out and 0 or REC.weight)
	end
	Utility.Sort(RECORDS, #RECORDS, lowerDefId)
	local BEST = RECORDS[1]
	if BEST and BEST.score > 0 then
		return BEST.UNIT.defId, RECORDS
	elseif not fallback then
		return nil, RECORDS
	end
	local chosen, most = nil, 0 ---@type integer?, number
	for _, REC in ipairs(RECORDS) do
		if not REC.out and REC.vote * REC.weight > most then
			chosen, most = REC.UNIT.defId, REC.vote * REC.weight
		end
	end
	return chosen, RECORDS
end

--the first lab of the team, for BuildersTM when the side is known: the lab of FactionLists if no lab is placed. Its
--line is written always
function TacticTM:FirstLab(side)
	local defId, RECORDS = self:ChooseLab(side, nil, true)
	local FACTION = FactionLists[side]
	local DEFAULT = FACTION and self.ai.armygm.UNITS[FACTION.lab] ---@type table?
	defId = defId or DEFAULT and DEFAULT.defId
	self:labLine("first", defId, RECORDS)
	return defId
end

--the unit def ID of another T1 lab to build: when every lab of ours that is ready has no army that reaches a target or
--hits the enemies (CompositionTM: the lines "none reaches" and "none hits"), the best of the other kinds that reaches;
--nil if none. Chosen again every LAB_RECHECK; its line is written when the choice changes. Else the spare lab
function TacticTM:NewLab()
	local HAVE = self:labsUnreached()
	if not HAVE then
		self.newLabId, self.newLabWritten = nil, false
		return self:spareLab()
	end
	local frame = spGetGameFrame()
	if frame >= self.newLabFrame then
		self.newLabFrame = frame + LAB_RECHECK
		local before, RECORDS = self.newLabId, nil
		self.newLabId, RECORDS = self:ChooseLab(self.ai.builderstm.side, HAVE, false)
		if self.newLabId ~= before or not self.newLabWritten then
			self.newLabWritten = true
			self:labLine("none reaches", self.newLabId, RECORDS)
		end
	end
	return self.newLabId
end

--the unit def IDs of our labs if there is one ready and none of the ready ones has army for CompositionTM; nil else
function TacticTM:labsUnreached()
	local compositiontm = self.ai.compositiontm
	local HAVE, ready = {}, false
	for _, rec in pairs(self.ai.labstm:Labs()) do
		local LAB = compositiontm and compositiontm.UNREACHED[rec.id]
		if rec.ready and not (LAB and LAB.army) then
			return nil
		end
		ready = ready or rec.ready
		HAVE[rec.UNIT.defId] = true
	end
	return ready and HAVE or nil
end

--the unit def ID of our first T1 lab of the land ready, with the metal held and fewer such labs than SPARE_LABS; nil
function TacticTM:spareLab()
	if self:Input("metalHeld") < SPARE_HELD or self:Input("metalSurplus") < SPARE_SURPLUS then
		return nil
	end
	local DEFS, first, count = self.ai.armygm.DEFS, nil, 0 ---@type table, table?, integer
	local function land(defId)
		local UNIT = defId and DEFS[defId]
		return UNIT ~= nil and UNIT.isFactory and (UNIT.techLevel or 1) < 2 and self:LabKind(defId) == "land"
	end
	for id, rec in pairs(self.ai.labstm:Labs()) do
		if land(rec.UNIT.defId) then
			count = count + 1
			first = rec.ready and (not first or id < first.id) and rec or first
		end
	end
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		count = count + ((builder.job == "lab" and not builder.buildingID and land(builder.defID)) and 1 or 0)
	end
	return first and count < SPARE_LABS and first.UNIT.defId or nil
end

function INPUTS.newLab(self) --1 if another T1 lab is wanted (NewLab), else 0
	return self:NewLab() and 1 or 0
end

local NO_LAB = { score = 0, VALUES = {}, RESULTS = {}, weight = 0 } --the record of no lab chosen, for its line

local function labName(REC)
	return REC.UNIT.name
end

--"[SGO lab] team=1 frame=0 who=team chose=armlab score=0.62 top=armlab:0.62,armsy:0.00 why=vote:0.80>0.80,reach:1.00>1.00
--choice=first weight=1.00 out=armsy:place": the line of the choice (Utility.ChoiceLine), the kinds of lab scored the best
--first, the ones left out with why
function TacticTM:labLine(why, defId, RECORDS)
	if not DebugGM.LINES.lab then
		return
	end
	local CHOSEN, OUT = NO_LAB, {}
	for _, REC in ipairs(RECORDS) do
		CHOSEN = REC.UNIT.defId == defId and REC or CHOSEN
		OUT[#OUT + 1] = REC.out and REC.UNIT.name .. ":" .. REC.out or nil
	end
	local more = string.format("choice=%s weight=%.2f out=%s", why, CHOSEN.weight, table.concat(OUT, ","))
	local UNIT = defId and self.ai.armygm.DEFS[defId] ---@type table?
	local chose = UNIT and UNIT.name or "none"
	local CONSIDERATIONS = CHOSEN == NO_LAB and {} or LAB_CONSIDERATIONS
	Spring.Echo(
		Utility.ChoiceLine(
			"lab",
			self.teamId,
			spGetGameFrame(),
			"team",
			chose,
			CHOSEN,
			CONSIDERATIONS,
			RECORDS,
			#RECORDS,
			labName,
			nil,
			more
		)
	)
end

-- the most builders of a lab (order 63, see the top)

--the most builders for count spots at a mean distance from the closest other one, of the mtype
function TacticTM.BuildersMostOf(count, distance, mtype)
	local median = ROAD_MEDIAN[mtype] or ROAD_MEDIAN.bot
	if count < 2 then
		return BUILDERS_LEAST
	end
	local part = math.min(1, count * distance / (2 * median))
	return math.floor(BUILDERS_LEAST + (BUILDERS_TOP - BUILDERS_LEAST) * part + 0.5)
end

--the most builders of the kind of the lab rec, once it is finished (kept in rec): the spots of BuildingsTM in the
--component of the mtype of its builders where the lab is; a line buildersmost. BUILDERS_LEAST without a builder or a place
function TacticTM:LabBuildersMost(rec)
	if rec.buildersMost then
		return rec.buildersMost
	end
	local CANDIDATES = self.ai.lotsgm:Candidates(rec.UNIT.defId, "builder")
	local BUILDER = CANDIDATES and CANDIDATES[1] and self.ai.armygm.DEFS[CANDIDATES[1]] ---@type table?
	local x, _, z = Spring.GetUnitPosition(rec.id)
	if not rec.ready or not BUILDER or not x then
		return BUILDERS_LEAST
	end
	local mapgm, mtype = self.ai.mapgm, BUILDER.mtype
	local component = mapgm:ComponentAt(mtype, x, z)
	local XS, ZS, count = {}, {}, 0
	for _, spot in ipairs(self.ai.buildingstm.SPOTS) do
		if component > 0 and mapgm:ComponentAt(mtype, spot.x, spot.z) == component then
			count = count + 1
			XS[count], ZS[count] = spot.x, spot.z
		end
	end
	local sum = 0
	for a = 1, count do
		local least = math.huge
		for b = 1, count do
			if a ~= b then
				least = math.min(least, (XS[a] - XS[b]) ^ 2 + (ZS[a] - ZS[b]) ^ 2)
			end
		end
		sum = sum + (count > 1 and math.sqrt(least) or 0)
	end
	local distance = count > 0 and sum / count or 0
	rec.buildersMost = TacticTM.BuildersMostOf(count, distance, mtype)
	if DebugGM.BLACKBOX then
		local text = "lab=%d mtype=%s mex=%d distance=%d road=%d most=%d"
		text = string.format(text, rec.id, mtype, count, distance, count * distance, rec.buildersMost)
		DebugGM.BB(spGetGameFrame(), self.teamId, "buildersmost", text)
	end
	return rec.buildersMost
end

-- the cadence of the builders (order 63, pandaro)

local BUILDER_BATCH = { type = "builder", size = 1 }
local BUILDERS_FIRST = 2 --the first builders of a kind, out at once, before any unit
local BUILDERS_EVERY = 6 --then a builder every 1 + BUILDERS_EVERY * alive / most units of the lab

--a builder is due for the lab rec: the builders of its kind alive or ordered (LabsTM:Builders) under the most of the map
--(LabBuildersMost), and fewer than BUILDERS_FIRST, or the lab started 1 + BUILDERS_EVERY * alive / most units (rounded)
--since its last builder; with the alive, the most and that count
function TacticTM:BuildersDue(rec)
	local labstm = self.ai.labstm
	local kind = labstm:KindOf(rec)
	if not kind then
		return false, 0, 0, 0
	end
	local alive, most, since = labstm:Builders(kind), self:LabBuildersMost(rec), rec.sinceBuilder or 0
	if alive >= most then
		return false, alive, most, since
	end
	local every = math.floor(1 + BUILDERS_EVERY * alive / most + 0.5)
	return alive < BUILDERS_FIRST or since >= every, alive, most, since
end

--a batch of one builder if one is due (BuildersDue) and executor:Accept takes it; a line builder (alive, most, units
--since the last); nil else
function TacticTM:BuilderBatch(rec, executor)
	local due, alive, most, since = self:BuildersDue(rec)
	if not due or not executor:Accept(BUILDER_BATCH, rec) then
		return nil
	end
	rec.sinceBuilder = 0
	if DebugGM.BLACKBOX then
		local text = string.format("lab=%d alive=%d most=%d since=%d", rec.id, alive, most, since)
		DebugGM.BB(spGetGameFrame(), self.teamId, "builder", text)
	end
	return BUILDER_BATCH
end
