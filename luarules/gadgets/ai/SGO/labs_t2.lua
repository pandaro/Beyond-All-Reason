shard_include("openings")

--the levels 2 and 3 of the labs of the team, the gifts and the T1 lab made again, methods of LabsTM.
--the level 2 of the team (the user, 7-8 December 2026): the option lab:t2 (labs_score.lua), on events, makes one advanced lab,
--the one of the kind of our first lab (T2Lab); it makes one advanced builder first, that upgrades the closest safe
--extractors of ours (Openings.T2_FIRST_MEX), and at once another one by the cadence (BuildersDue), then the utility. The advanced
--builders do their own jobs (BuildersTM:t2Job), in cells of their own next to the base (decision 79: no fixed
--layouts). A line "[SGO t2]" at every step (DebugGM.LINES.t2, on in the commit: they are few)
--TEMPORARY, all the numbers
--the advanced lab (t2Due; order 82, pandaro, 21 December 2026): due with a sum of four values at least T2_SUM, each
--linear from 0 to 1 between its limits, plus T2_BASE: the metal income over the metal due to the team
--(ControlAM:MetalDue: T2_INCOME_LOW to T2_INCOME_HIGH), the metal stored over the storage, the nano
--turrets of the base (INPUTS.nanos of ManagementTM, not the ones of the front: 0 to T2_NANOS) and our army over ours and
--theirs (ControlAM:ArmyShare: half of theirs 0, par 0.5, double 1; order 119, pandaro; theirs grows with the part of the
--map and of their army that we do not see, order 143). The T2_BASE of each is there so
--that no value at 0 blocks it alone. With 3 nano turrets, our army as the enemy's and the storage empty it wants 1.12 of
--the metal due; with the income and the nano turrets full, 0.3 of the storage whatever the army. While it is under way, no push
--starts (t2Building: pushBlock) and the T1 labs wait while the metal stored is less than what it lacks to be finished
--(T1LabsHeld, hold; pandaro, 24 December 2026: no threshold of ours, "if we have all the metal that builds it, the rest
--we may spend"): there the metal is what limits the advanced lab, over it the build power is
local T2_INCOME_LOW = 0.8 --@tune 0.6 1
local T2_INCOME_HIGH = 1.2 --@tune 1 1.5
local T2_NANOS = 3 --@tune 1 6
local T2_ARMY_LOW = 1 / 3 --half of theirs
local T2_ARMY_HIGH = 2 / 3 --double
local T2_BASE = 0.1 --@tune 0 0.25 added to each of the four
local T2_SUM = 2.7 --@tune 2 3.5
local BASE_SAFE = 100 --@tune 50 200 the threat on the base under which it is not in danger at all (baseDanger)
local BASE_DANGER_MAX = 10 --@tune 5 20 baseDanger without a force, or over it: a veto all the same
local GIFT_GRACE = 90 --@tune 45 180 frames for a builder given to an ally to leave the team: later the gift failed, and it is ours
--the command of BAR that gives a unit to an ally (cmd_share_unit.lua: Spring.TransferUnit in the synced code)
local CMD_SHARE_UNIT = GameCMD and GameCMD.SHARE_UNIT

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition
local spGetTeamUnits = Spring.GetTeamUnits
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt

local T2_FIRST = { type = "builder", size = 1 } ---@type table the first batch of the advanced lab (T2Batch)
local INPUTS = LabsTM.INPUTS --of the options (labs_score.lua)
local NONE = {} ---@type table[]

---@class SgoT2
---@field LAB table? the record of the advanced lab that asked first
---@field asked boolean its first builder, that is ours, was asked (T2Batch)
---@field STARTED table<string, integer> kind (lab, mex2, fusion, aconverter) -> started
---@field DONE table<string, integer> and finished
---@field written boolean the line of the choice is written
---@field due integer? t2Due the last time, for its line
---@field GIFT table the advanced builders for the allies (the user, T63c): TEAMS (the plan, once), asked (the batches),
---GIVEN (team -> unit ID, 0: it wants none any more), kept (our first one is out: it is ours), unitID and frame of the last one given, until it leaves

function LabsTM:initT2() --at the Init of LabsTM
	---@type SgoT2
	self.T2 = {
		LAB = nil,
		asked = false,
		STARTED = { lab = 0, mex2 = 0, fusion = 0, afusion = 0, aconverter = 0 },
		DONE = { lab = 0, mex2 = 0, fusion = 0, afusion = 0, aconverter = 0 },
		written = false,
		GIFT = { TEAMS = nil, asked = 0, GIVEN = {}, kept = false, unitID = nil, frame = 0 },
	}
	self.T2_LABS = {} ---@type table<integer, integer|false> builder def ID -> its advanced lab, false if none
	self.T3_LABS = {} ---@type table<integer, integer|false> builder def ID -> its lab of level 3, false if none
	self.T3 = { due = false, cell = 0, reached = false } ---@type table the lab of level 3 (order 62): due once written
end

--the unit def ID of the advanced lab of the team: of the labs that the builder of our first lab builds, the cheapest of
--level 2 or more that makes no planes (armck: armalab, armcv: armavp, armcs: armasy); nil if none, or before the side
function LabsTM:T2Lab()
	local builderId = self.ai.builderstm.DEFS.builder
	if not builderId then
		return nil
	end
	local found = self.T2_LABS[builderId]
	if found == nil then
		local UNITS, DEFS = self.ai.armygm.UNITS, self.ai.armygm.DEFS
		local BEST = nil ---@type table?
		for _, name in ipairs(DEFS[builderId].BUILDS) do
			local LAB = UNITS[name] ---@type table?
			if LAB and LAB.isFactory and (LAB.techLevel or 1) >= 2 and not Toolbox.MakesAir(LAB, UNITS) then
				BEST = (not BEST or LAB.metalCost < BEST.metalCost) and LAB or BEST
			end
		end
		found = BEST and BEST.defId or false
		self.T2_LABS[builderId] = found
	end
	return found or nil
end

-- the inputs

function INPUTS.t2Labs(self) --our advanced labs, built, under way or promised to a builder
	local defId = self:T2Lab()
	return defId and self.ai.buildingstm:CountOf(defId) or 0
end

--the sum of t2Due, and "income=30.6:0.50 stored=0.00:0.00 nanos=3:1.00 army=0.50:0.50 sum=2.40 owed=30.6" (each value and
--its part, without T2_BASE, and the metal due) if text. With nothing due every income is enough
function LabsTM:t2Sum(text)
	local controlam, economytm = self.ai.controlam, self.ai.economytm
	local owed, income, stored = controlam:MetalDue(), economytm:Now("metal", "income"), economytm:Part("metal", 0)
	local nanos = self.ai.managementtm:Input("nanos")
	local army, knownShare, cover, certainty = controlam:ArmyShare(self.teamId)
	local incomePart = Toolbox.Ramp(owed > 0 and income / owed or math.huge, T2_INCOME_LOW, T2_INCOME_HIGH)
	local nanosPart = Toolbox.Ramp(nanos, 0, T2_NANOS)
	local armyPart = Toolbox.Ramp(army, T2_ARMY_LOW, T2_ARMY_HIGH)
	local sum = incomePart + stored + nanosPart + armyPart + 4 * T2_BASE
	if not text then
		return sum
	end
	local form = "income=%.1f:%.2f stored=%.2f:%.2f nanos=%d:%.2f army=%.2f:%.2f sum=%.2f owed=%.1f"
	form = string.format(form, income, incomePart, stored, stored, nanos, nanosPart, army, armyPart, sum, owed)
	return sum, form .. string.format(" knownshare=%.2f cover=%.2f certainty=%.2f", knownShare, cover, certainty)
end

--1 if the advanced lab may be asked (see T2_SUM), else 0. The line "[SGO t2] ... event=due due=1 income=..." (t2Sum)
--when it changes
function INPUTS.t2Due(self)
	local due = self:t2Sum(false) >= T2_SUM and 1 or 0
	if due ~= (self.T2.due or 0) then
		self.T2.due = due
		local _, text = self:t2Sum(true)
		self:t2Line("due", string.format("due=%d %s", due, text))
	end
	return due
end

function INPUTS.t2Building(self) --our advanced labs started and not finished
	local defId = self:T2Lab()
	if not defId then
		return 0
	end
	local _, _, started = self.ai.buildingstm:CountOf(defId)
	return started
end

--the metal stored (EconomyTM: its short average) is less than what our labs of the level under way lack to be finished,
--the metal cost of each x its part not built yet (pandaro, 24 December 2026); false with none under way. Level 2: the
--advanced lab of the team (T2Lab, the one of t2Building); level 3: the ones of T3Labs
function LabsTM:yardLacksMetal(level)
	local left, t2 = 0, level == 2 and self:T2Lab()
	for _, rec in pairs(self.LABS) do
		local UNIT = rec.UNIT
		if not rec.ready and (UNIT.defId == t2 or level == 3 and LotsGM.IsT3(UNIT)) then
			local _, progress = spGetUnitIsBeingBuilt(rec.id)
			left = left + UNIT.metalCost * (1 - (progress or 0))
		end
	end
	return left > 0 and self.ai.economytm:Now("metal", "level") < left
end

--the T1 labs wait: the metal stored does not finish the advanced lab of ours under way (yardLacksMetal)
function LabsTM:T1LabsHeld()
	return self:yardLacksMetal(2)
end

--the threat on the base over the force of our strongest group: 0 under BASE_SAFE, at most BASE_DANGER_MAX, that also
--without a force
function INPUTS.baseDanger(self)
	local threat = self:Input("baseThreat")
	if threat < BASE_SAFE then
		return 0
	end
	local force = self.ai.militarytm:Force()
	return force > 0 and math.min(threat / force, BASE_DANGER_MAX) or BASE_DANGER_MAX
end

-- what the executors ask

--of the advanced lab that asked first, the first builder, that is ours whatever the cadence (pandaro, 26 December 2026),
--if executor:Accept(BATCH, rec) takes it, then the gifts (giftBatch). nil: the others, the second builder at once by the
--cadence (nextBatch, BuildersDue)
function LabsTM:T2Batch(rec, executor)
	local T2 = self.T2
	if not LotsGM.IsAdvanced(rec.UNIT) then
		return nil
	end
	T2.LAB = T2.LAB or rec
	if T2.LAB ~= rec then
		return nil
	elseif T2.asked then
		return self:giftBatch(rec, executor)
	end
	T2.asked = true
	if executor:Accept(T2_FIRST, rec) then
		self:t2Line("batch", string.format("lab=%d batch=%sx%d", rec.id, T2_FIRST.type, T2_FIRST.size))
		return T2_FIRST
	end
end

--order 60 (pandaro): the T1 lab again. With an advanced lab of ours finished (T2Finished) a T1 lab, of any one, makes
--builders up to the legal number (BuildersTM:LegalBuilders), then light scouts while the team has fewer than
--T1_SCOUTS_LEAST (alive, in a lab or ordered, of any lab), up to T1_SCOUTS_MOST, then the rez it lacks (RezLack); no
--army (T1Batch). A T1 lab is made again (T1Again) when it is wanted (T1Want: the builders of level 1 under the legal
--number, or a fusion of ours finished) and none of ours, not of planes but the first one of the team, is alive, under way or taken by a builder. Order 95:
--with no lab at all, before level 2 too, it is made again whether wanted or not, or the team makes no more units (S8: by a builder, BuildersTM:makeLab, or by the
--commander in the opening open again); an advanced one under way is waited for
local T1_SCOUTS_LEAST = 2
local T1_SCOUTS_MOST = 3
local T1_BATCH = { type = "builder", size = 1 } ---@type table the batch of T1Batch, used again
local T1_PURPOSES = { "builder", "scout", "rez" } ---@type string[] the order counts

function LabsTM:T2Finished() --an advanced lab of ours finished
	for _, rec in pairs(self:Labs()) do
		if rec.ready and LotsGM.IsAdvanced(rec.UNIT) then
			return true
		end
	end
	return false
end

--why a T1 lab is wanted (see T1_SCOUTS_LEAST): "builders" or "fusion"; nil if not
function LabsTM:T1Want()
	local legal, alive = self.ai.builderstm:LegalBuilders()
	if alive < legal then
		return "builders"
	elseif self.ai.managementtm:Input("fusions") > 0 then
		return "fusion"
	end
	return nil
end

--the T1 lab to make again (see T1_SCOUTS_LEAST), of the kind of our first lab, and why: "nolab" with no lab at all, else
--the one of T1Want; nil if none
function LabsTM:T1Again()
	local builderstm, UNITS, DEFS = self.ai.builderstm, self.ai.armygm.UNITS, self.ai.armygm.DEFS
	local defId = builderstm.DEFS.lab
	if not defId then
		return nil
	end
	local advanced = false
	for _, rec in pairs(self:Labs()) do
		if LotsGM.IsAdvanced(rec.UNIT) then
			advanced = true
		elseif rec.UNIT.defId == defId or not Toolbox.MakesAir(rec.UNIT, UNITS) then
			return nil
		end
	end
	if advanced and not self:T2Finished() then
		return nil
	end
	for _, builder in ipairs(builderstm.LIST) do
		local UNIT = builder.job == "lab" and builder.defID and DEFS[builder.defID]
		local own = UNIT and (UNIT.defId == defId or not Toolbox.MakesAir(UNIT, UNITS))
		if own and not LotsGM.IsAdvanced(UNIT) then
			return nil
		end
	end
	local why = "nolab" ---@type string?
	if advanced then
		why = self:T1Want()
	end
	if not why then
		return nil
	end
	return defId, why
end

--the batch of a T1 lab with an advanced lab of ours finished (see T1_SCOUTS_LEAST): the first of T1_PURPOSES wanted
--that executor:Accept(BATCH, rec) takes, false if none; nil for an advanced lab or without an advanced lab finished
function LabsTM:T1Batch(rec, executor)
	if LotsGM.IsAdvanced(rec.UNIT) or not self:T2Finished() then
		return nil
	end
	local legal, alive = self.ai.builderstm:LegalBuilders()
	local scouts = self.ai.alliesam:Alive(self.teamId, "scout") + self:Queued("scout")
	local BATCH = T1_BATCH
	for _, purpose in ipairs(T1_PURPOSES) do
		local size = 0
		if purpose == "builder" then
			size = alive < legal and 1 or 0
		elseif purpose == "scout" then
			size = scouts < T1_SCOUTS_LEAST and T1_SCOUTS_MOST - scouts or 0
		elseif self.ai.militarytm:RezLack(rec) > 0 then
			size = 1
		end
		BATCH.type, BATCH.size = purpose, size
		if size > 0 and executor:Accept(BATCH, rec) then
			return BATCH
		end
	end
	return false
end

--order 60 (pandaro: "better some T2 engineers than none, treated as rez but only for the reclaim"): with no T1 lab of
--ours finished (not of planes) the advanced lab makes engineers (LotsGM: armfark, corfast, legaceb) while the ones alive
--or ordered are fewer than the rez wanted on their mobility (MilitaryTM:RezWant, whatever the labs make), ENGINEERS_MOST
--at most (EngineerBatch); a line engineer of the black box a batch
local ENGINEERS_MOST = 3
local ENGINEER_BATCH = { type = "engineer", size = 1 } ---@type table

function LabsTM:T1Ready() --a T1 lab of ours finished, not of planes
	local UNITS = self.ai.armygm.UNITS
	for _, rec in pairs(self:Labs()) do
		if rec.ready and not LotsGM.IsAdvanced(rec.UNIT) and not Toolbox.MakesAir(rec.UNIT, UNITS) then
			return true
		end
	end
	return false
end

--the batch of engineers of the advanced lab rec (see ENGINEERS_MOST) that executor:Accept takes; nil if none
function LabsTM:EngineerBatch(rec, executor)
	if not LotsGM.IsAdvanced(rec.UNIT) or self:T1Ready() then
		return nil
	end
	local defId = self:Builder(rec.UNIT.defId, "engineer")
	if not defId then
		return nil
	end
	local want = math.min(ENGINEERS_MOST, self.ai.militarytm:RezWant(self.ai.armygm.DEFS[defId].mtype))
	local have = self.ai.alliesam:Alive(self.teamId, "engineer") + self:Queued("engineer")
	if have >= want or not executor:Accept(ENGINEER_BATCH, rec) then
		return nil
	end
	if DebugGM.BLACKBOX then
		local text =
			string.format("lab=%d name=%s have=%d want=%d", rec.id, self.ai.armygm.DEFS[defId].name, have, want)
		DebugGM.BB(spGetGameFrame(), self.teamId, "engineer", text)
	end
	return ENGINEER_BATCH
end

--order 105 (pandaro): the mobile radar behind the army (MilitaryTM:radarBehind), one a team at most, alive, in a lab or
--ordered: the next batch of a lab that makes it, while the army of level 2 alive (AlliesAM:ArmyOfLevel) is worth at least
--RADAR_ARMY times its cost. Dead, it is made again by the same rule
local RADAR_ARMY = 20
local RADAR_BATCH = { type = "radar", size = 1 } ---@type table

function LabsTM:RadarBatch(rec, executor) --RADAR_BATCH if it is due and executor:Accept takes it, else nil
	local defId = self:Builder(rec.UNIT.defId, "radar")
	if not defId or self.ai.alliesam:Alive(self.teamId, "radar") + self:Queued("radar") > 0 then
		return nil
	end
	local due = self.ai.alliesam:ArmyOfLevel(self.teamId, 2) >= RADAR_ARMY * self.ai.armygm.DEFS[defId].metalCost
	if not due or not executor:Accept(RADAR_BATCH, rec) then
		return nil
	end
	self:radarLine("ordered", defId, -1)
	return RADAR_BATCH
end

--"[SGO bb] <frame> <team> mobileradar event=ordered unit=-1 def=armmark cost=100 army2=2150": the mobile radar ordered to
--a lab (no unit yet), out of it, or dead (in the lab too); army2: the metal of the army of level 2 alive now
function LabsTM:radarLine(event, defId, unitID)
	if DebugGM.BLACKBOX then
		local UNIT, army = self.ai.armygm.DEFS[defId], self.ai.alliesam:ArmyOfLevel(self.teamId, 2)
		local text =
			string.format("event=%s unit=%d def=%s cost=%d army2=%d", event, unitID, UNIT.name, UNIT.metalCost, army)
		DebugGM.BB(spGetGameFrame(), self.teamId, "mobileradar", text)
	end
end

--a builder took the intent lab:t2 for the lab defId: its line, with the considerations, once
function LabsTM:T2LabTaken(builder, defId, INTENT)
	if self.T2.written then
		return
	end
	self.T2.written = true
	if not DebugGM.LINES.t2 then
		return
	end
	local UNIT = self.ai.armygm.DEFS[defId] ---@type table
	local _, sum = self:t2Sum(true)
	local more = "event=chose " .. sum
	local CONSIDERATIONS, frame = INTENT.OPTION.CONSIDERATIONS, spGetGameFrame()
	local who = builder.id .. ":" .. builder.UNIT.name
	Spring.Echo(
		Utility.ChoiceLine("t2", self.teamId, frame, who, UNIT.name, INTENT, CONSIDERATIONS, {}, 0, nil, nil, more)
	)
end

-- the gifts: the first advanced builder of our lab is ours; right after it (pandaro, 26 December 2026) the lab makes one
-- for every ally (of SGO, BARb or human) without level 2, nor a lab of it ordered (SignalsAM:HasT2Lab), that has an extractor the builder reaches from its start;
-- each is given to its ally as it comes out (GiftOut says to whom, BuildersTM:Ready gives it), once an ally

local GIFT_BATCH = { type = "builder", size = 1 }

--the ally has level 2 (AlliesAM): a lab of level 2 or more, known and alive, or a unit of level 2 ever seen, as the
--builder that another team of ours gave it; or a builder of it took the advanced lab (known of a team of SGO only)
function LabsTM:hasAdvanced(team)
	local CARD = self.ai.alliesam:Player(team)
	if CARD and CARD.level >= 2 or self.ai.signalsam:HasT2Lab(team) then
		return true
	end
	for _, LAB in pairs(CARD and CARD.LABS or NONE) do
		if LAB.level >= 2 and LAB.alive > 0 then
			return true
		end
	end
	return false
end

--an extractor of the team that a unit of mtype reaches from its start, and the start from x, z (MapGM:Reachable: the
--networks of the mobility of the map, the same that the builders use, without a path)
function LabsTM:reachesExtractor(team, mtype, x, z)
	local startX, startZ = self.ai.alliesam:Start(team)
	local DEFS = self.ai.armygm.DEFS
	if not startX or not self.ai.mapgm:Reachable(mtype, x, z, startX, startZ) then
		return false
	end
	for _, unitID in ipairs(spGetTeamUnits(team) or NONE) do
		local UNIT = DEFS[spGetUnitDefID(unitID) or 0]
		if UNIT and (UNIT.extractsMetal or 0) > 0 then
			local mexX, _, mexZ = spGetUnitPosition(unitID)
			if mexX and self.ai.mapgm:Reachable(mtype, startX, startZ, mexX, mexZ) then
				return true
			end
		end
	end
	return false
end

--the allies that want an advanced builder, once: alive, without level 2, with an extractor that the builder of
--the lab reaches. The line "[SGO t2] ... event=gift plan teams=0,4"
function LabsTM:giftPlan(rec)
	local GIFT = self.T2.GIFT
	GIFT.TEAMS = {}
	local BUILDERS = self.ai.lotsgm:Candidates(rec.UNIT.defId, "builder")
	local BUILDER = BUILDERS and BUILDERS[1] and self.ai.armygm.DEFS[BUILDERS[1]] ---@type table?
	local mtype, x, _, z = BUILDER and BUILDER.mtype, spGetUnitPosition(rec.id)
	for _, team in ipairs(mtype and x and CMD_SHARE_UNIT and self.ai.alliesam.TEAMS or NONE) do
		local wants = team ~= self.teamId and not self.ai.alliesam.DEAD[team] and not self:hasAdvanced(team)
		if wants and self:reachesExtractor(team, mtype, x, z) then
			GIFT.TEAMS[#GIFT.TEAMS + 1] = team
		end
	end
	self:t2Line("gift", "plan teams=" .. (#GIFT.TEAMS > 0 and table.concat(GIFT.TEAMS, ",") or "none"))
end

--a batch of one advanced builder for the next ally of the plan that still wants it; nil else
function LabsTM:giftBatch(rec, executor)
	local GIFT = self.T2.GIFT
	if not GIFT.TEAMS then
		self:giftPlan(rec)
	end
	while GIFT.asked < #GIFT.TEAMS do
		local team = GIFT.TEAMS[GIFT.asked + 1]
		if not GIFT.GIVEN[team] and not self.ai.alliesam.DEAD[team] and not self:hasAdvanced(team) then
			break
		end
		GIFT.GIVEN[team], GIFT.asked = GIFT.GIVEN[team] or 0, GIFT.asked + 1
	end
	if GIFT.asked < #GIFT.TEAMS and executor:Accept(GIFT_BATCH, rec) then
		GIFT.asked = GIFT.asked + 1
		self:t2Line("batch", string.format("lab=%d batch=builderx1 gift=%d", rec.id, GIFT.asked))
		return GIFT_BATCH
	end
end

--an advanced builder is out (BuildersTM:Ready, that gives it): none for the first of our lab (kept), else the team it goes to, the first ally of the plan
--that has had none and still has no level 2 (an ally that made its own, or had a builder of another team of ours, is
--left out), nil if none; the line "[SGO tactic] gift armack 1234 -> team 4"
function LabsTM:GiftOut(builder)
	local GIFT = self.T2.GIFT
	if not GIFT.kept then
		GIFT.kept = self:T2Finished()
		return nil
	end
	for _, team in ipairs(GIFT.TEAMS or NONE) do
		if not GIFT.GIVEN[team] then
			GIFT.GIVEN[team] = builder.id
			if not self.ai.alliesam.DEAD[team] and not self:hasAdvanced(team) then
				GIFT.unitID, GIFT.frame = builder.id, spGetGameFrame()
				self:roleLine("gift", string.format("%s %d -> team %d", builder.UNIT.name, builder.id, team))
				return team
			end
			self:t2Line("gift", string.format("skip team=%d", team))
		end
	end
	return nil
end

function LabsTM:roleLine(event, text) --"[SGO tactic] team=1 frame=900 gift armack 5012 -> team 4"
	if DebugGM.LINES.tactic then
		Spring.Echo(string.format("[SGO tactic] team=%d frame=%d %s %s", self.teamId, spGetGameFrame(), event, text))
	end
end

--in the turn: whether we have an advanced lab, or one is ordered, told to the allies (SignalsAM); a builder given that is still ours after GIFT_GRACE was not taken: it works for us
function LabsTM:watchGift()
	local GIFT = self.T2.GIFT
	self.ai.signalsam:SetT2Lab(self.teamId, self:Input("t2Labs") > 0)
	if not GIFT.unitID or spGetGameFrame() - GIFT.frame <= GIFT_GRACE then
		return
	end
	local builder = self.ai.builderstm.BUILDERS[GIFT.unitID] ---@type table?
	GIFT.unitID = nil
	if builder then
		self:t2Line("gift", string.format("failed unit=%d", builder.id))
		self.ai.builderstm:T2BuilderOut(builder)
		self.ai.builderstm:Ready(builder)
	end
end

-- the events: the advanced buildings of ours

local T2_KINDS = { "mex2", "fusion", "afusion", "aconverter" } ---@type string[] the buildings of the level 2 but the lab

function LabsTM:t2KindOf(defId) --lab, mex2, fusion, afusion, aconverter, of any side; nil if none
	if defId == self:T2Lab() then
		return "lab"
	end
	local UNIT = self.ai.armygm.DEFS[defId] ---@type table?
	for _, kind in ipairs(T2_KINDS) do
		if UNIT and BuildingKinds[UNIT.name] == kind then
			return kind
		end
	end
end

function LabsTM:t2Created(defId) --a building of ours started: of the level 2, its line "started"
	self:t3Line(defId, "start")
	local kind = self:t2KindOf(defId)
	if kind then
		self.T2.STARTED[kind] = self.T2.STARTED[kind] + 1
		self:t2Line("started", self:t2Counts(kind))
		self.ai.forecasttm:GapStart(defId)
	end
end

function LabsTM:t2Built(defId) --a building of ours finished
	self:t3Line(defId, "finished")
	local kind = self:t2KindOf(defId)
	if kind then
		self.T2.DONE[kind] = self.T2.DONE[kind] + 1
		self:t2Line("finished", self:t2Counts(kind))
	end
end

function LabsTM:t2Counts(kind) --"kind=mex2 lab=1/1 mex2=3/2 fusion=0/0 afusion=0/0 aconverter=0/0": started/finished
	local T2, PARTS = self.T2, { "kind=" .. kind }
	for _, name in ipairs({ "lab", "mex2", "fusion", "afusion", "aconverter" }) do
		PARTS[#PARTS + 1] = string.format("%s=%d/%d", name, T2.STARTED[name], T2.DONE[name])
	end
	return table.concat(PARTS, " ")
end

--"[SGO t2] team=1 frame=18000 event=chose lab=armalab builder=12 ...": a step of the level 2
function LabsTM:t2Line(event, text)
	if DebugGM.LINES.t2 then
		Spring.Echo(string.format("[SGO t2] team=%d frame=%d event=%s %s", self.teamId, spGetGameFrame(), event, text))
	end
end

-- order 62 (pandaro): the lab of level 3. One a team, with an advanced lab of ours finished and the economy for it
-- (EconomyTM:T3Economy); made by a builder of level 2 that builds it, the eco of level 2 first (BuildersTM:tryT3), in
-- the place of every lab (PlacementTM:LabPlace). Order 68 (pandaro): it has LabsB
-- (behaviours.lua), so it is among our labs, built and finished (T3Labs: one a team). Under way it stops no push
-- (pandaro, 24 December; it did in order 62 and from order 72), only the labs of level 2 (T2LabsHeld). Its
-- army: the roles (fromRoles). Lines t3 of the black box: due, start, finished

--the unit def ID of the lab of level 3 that the builder builds: the cheapest of level 3 or more that makes no planes;
--nil if none
function LabsTM:T3Lab(builder)
	local builderId = builder.UNIT.defId
	local found = self.T3_LABS[builderId]
	if found == nil then
		local UNITS = self.ai.armygm.UNITS
		local BEST = nil ---@type table?
		for _, name in ipairs(builder.UNIT.BUILDS or NONE) do
			local LAB = UNITS[name] ---@type table?
			if LAB and LotsGM.IsT3(LAB) and not Toolbox.MakesAir(LAB, UNITS) then
				BEST = (not BEST or LAB.metalCost < BEST.metalCost) and LAB or BEST
			end
		end
		found = BEST and BEST.defId or false
		self.T3_LABS[builderId] = found
	end
	return found or nil
end

--how many are our labs of level 3, alive or under way, and the ones a builder of ours is taking
function LabsTM:T3Labs()
	local count, DEFS = 0, self.ai.armygm.DEFS
	for _, rec in pairs(self:Labs()) do
		if LotsGM.IsT3(rec.UNIT) then
			count = count + 1
		end
	end
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		local UNIT = builder.job == "lab" and not builder.buildingID and builder.defID and DEFS[builder.defID]
		if UNIT and LotsGM.IsT3(UNIT) then
			count = count + 1
		end
	end
	return count
end

--the labs of level 2 wait (order 72, pandaro: hold, as the T1 ones for the T2; 24 December 2026: by the same rule): the
--metal stored does not finish the lab of level 3 of ours under way (yardLacksMetal)
function LabsTM:T2LabsHeld()
	return self:yardLacksMetal(3)
end

--the lab of level 3 is due (see above); the first time a line t3 due. With builder, who would make it, also the big yard
--must be free (order 89, ManagementTM:YardFree)
function LabsTM:T3Due(builder)
	local ok, energy, metal, stored = self.ai.economytm:T3Economy()
	if not ok or not self:T2Finished() then
		return false
	elseif self:T3Labs() > 0 then
		return false
	end
	if not self.T3.due and DebugGM.BLACKBOX then
		local text = string.format("event=due energy=%d metal=%.1f stored=%.2f", energy, metal, stored)
		DebugGM.BB(spGetGameFrame(), self.teamId, "t3", text)
	end
	self.T3.due = true
	local defId = builder and self:T3Lab(builder)
	return not defId or self.ai.managementtm:YardFree(defId, builder)
end

function LabsTM:T3Taken(cell, reached) --a builder took the lab of level 3, in the cell; a nano turret reaches it
	self.T3.cell, self.T3.reached = cell, reached
end

--"[SGO bb] <frame> <team> labyard unit=12 name=armalab level=2 end=finished seconds=95" when a lab of ours of level 2 or
--3 under way is finished, or dead (given away too): the seconds since it was begun (order 152, pandaro). Not of one that
--came to us finished
function LabsTM:yardOver(rec, how)
	local frame = spGetGameFrame()
	if not DebugGM.BLACKBOX or rec.ready or frame == rec.startFrame or not LotsGM.IsAdvanced(rec.UNIT) then
		return
	end
	local level, seconds = LotsGM.IsT3(rec.UNIT) and 3 or 2, (frame - rec.startFrame) / Toolbox.SECOND
	local text = "unit=%d name=%s level=%d end=%s seconds=%d"
	DebugGM.BB(frame, self.teamId, "labyard", string.format(text, rec.id, rec.UNIT.name, level, how, seconds))
end

function LabsTM:t3Line(defId, event) --the lab of level 3 started or finished: a line t3 of the black box
	local UNIT = self.ai.armygm.DEFS[defId] ---@type table?
	if UNIT and LotsGM.IsT3(UNIT) and DebugGM.BLACKBOX then
		local text = string.format(
			"event=%s name=%s cell=%d nanos=%s",
			event,
			UNIT.name,
			self.T3.cell,
			self.T3.reached and "yes" or "no"
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "t3", text)
	end
end
