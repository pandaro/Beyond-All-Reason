shard_include("openings")

--the level 2 of the team (the user, 7-8 December 2026): the option lab:t2 of TacticTM, on events, makes one advanced lab,
--the one of the kind of our first lab (T2Lab); it makes one advanced builder first, that upgrades the closest safe
--extractors of ours (Openings.T2_FIRST_MEX), then another one (Openings.T2_LAB_QUEUE), then the utility. The advanced
--builders do the options mex2, fusion and aconverter, in cells of their own next to the base (decision 79: no fixed
--layouts); the T1 labs are reclaimed when the metal is short while the advanced lab makes something (LabToReclaim). A
--line "[SGO t2]" at every step, always written: they are few
--TEMPORARY, all the numbers
local T2_MINUTES = 2 --@tune 1 4 the window of the metal in excess that lasts (metalHeld, metalSurplus)
--the advanced lab (t2Due; order 82, pandaro, 21 December 2026): due with a sum of four values at least T2_SUM, each
--linear from 0 to 1 between its limits, plus T2_BASE: the metal income (T2_INCOME_LOW to T2_INCOME_HIGH), the metal
--stored over the storage (empty to full), the nano turrets of the base (INPUTS.nanos, not the ones of the front: 0 to
--T2_NANOS) and the advantage (T2_ARMY_LOW to T2_ARMY_HIGH). The T2_BASE of each is there so that no value at 0 blocks
--it alone. With 3 nano turrets and our army as the enemy's it starts earlier than the rule before (32 - 7 x the metal
--stored over the storage: 28 of income with the storage empty, not 32); with the army at 0.66 (ours at minute 10 in
--the base of order 81) it wants 35 of income with the storage empty, or 30 at half. While it is under way, no attack
--(t2Building vetoes military:attack) and the T1 labs wait while the metal stored is under T1_HOLD_LEVEL of the storage
--(T1LabsHeld, LabsTM:hold)
local T2_INCOME_LOW = 25 --@tune 15 35
local T2_INCOME_HIGH = 35 --@tune 25 50
local T2_NANOS = 3 --@tune 1 6
local T2_ARMY_LOW = 0.5 --@tune 0.25 0.75
local T2_ARMY_HIGH = 1 --@tune 0.75 1.5
local T2_BASE = 0.1 --@tune 0 0.25 added to each of the four
local T2_SUM = 2.7 --@tune 2 3.5
local T1_HOLD_LEVEL = 0.75 --@tune 0.5 0.9
local BASE_SAFE = 100 --@tune 50 200 the threat on the base under which it is not in danger at all (baseDanger)
local BASE_DANGER_MAX = 10 --@tune 5 20 baseDanger without a force, or over it: a veto all the same
local FUSIONS_BEFORE_AFUS = 3 --@tune 2 4 fusions of ours finished before the advanced one (the user: 2 to 4)
local RECLAIM_LEVEL = 0.05 --@tune 0.025 0.1 part of the metal storage under which the metal is short, now and over RECLAIM_MINUTES
local RECLAIM_MINUTES = 1 --@tune 1 2
local GIFT_GRACE = 90 --@tune 45 180 frames for a builder given to an ally to leave the team: later the gift failed, and it is ours
--the command of BAR that gives a unit to an ally (cmd_share_unit.lua: Spring.TransferUnit in the synced code)
local CMD_SHARE_UNIT = GameCMD and GameCMD.SHARE_UNIT

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitIsBuilding = Spring.GetUnitIsBuilding
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt
local spGetUnitPosition = Spring.GetUnitPosition
local spGetTeamInfo = Spring.GetTeamInfo
local spGetTeamStartPosition = Spring.GetTeamStartPosition
local spGetTeamUnits = Spring.GetTeamUnits
local spGetUnitDefID = Spring.GetUnitDefID

local INPUTS = TacticTM.INPUTS
local NONE = {} ---@type table[]

---@class SgoT2
---@field LAB table? the record of LabsTM of the advanced lab that asked first
---@field batch integer the batches of Openings.T2_LAB_QUEUE asked
---@field BUILDERS integer[] the unit IDs of the advanced builders out, in order
---@field firstMex integer the advanced extractors started by the first advanced builder
---@field STARTED table<string, integer> kind (lab, mex2, fusion, aconverter) -> started
---@field DONE table<string, integer> and finished
---@field written boolean the line of the choice is written
---@field due integer? t2Due the last time, for its line
---@field reclaimId integer? the T1 lab that a builder reclaims
---@field reclaimWhy string why LabToReclaim gave its last lab: making, finish
---@field GIFT table the advanced builders for the allies (the user, T63c): TEAMS (the plan, once), asked (the batches),
---GIVEN (team -> unit ID), unitID and frame of the last one given, until it leaves

function TacticTM:initT2()
	---@type SgoT2
	self.T2 = {
		LAB = nil,
		batch = 0,
		BUILDERS = {},
		firstMex = 0,
		STARTED = { lab = 0, mex2 = 0, fusion = 0, afusion = 0, aconverter = 0 },
		DONE = { lab = 0, mex2 = 0, fusion = 0, afusion = 0, aconverter = 0 },
		written = false,
		reclaimId = nil,
		reclaimWhy = "making",
		GIFT = { TEAMS = nil, asked = 0, GIVEN = {}, unitID = nil, frame = 0 },
	}
	self.T2_LABS = {} ---@type table<integer, integer|false> builder def ID -> its advanced lab, false if none
	self.T3_LABS = {} ---@type table<integer, integer|false> builder def ID -> its lab of level 3, false if none
	self.T3 = { due = false, cell = 0, touches = false } ---@type table the lab of level 3 (order 62): due once written
	self.NANOS = {} ---@type table<integer, table> unit ID -> NanosB of our nano turrets finished (order 62)
	self.NANO_LIST = {} ---@type table[] the nano turrets by distance (watchNanos), used again
	self.NANO_DISTANCE = {} ---@type table<integer, number> unit ID -> its distance squared to NanoCentre
	self.NANO_TAKEN = {} ---@type table<integer, integer> building -> the nano turret that reclaims it
end

--the unit def ID of the advanced lab of the team: of the labs that the builder of our first lab builds, the cheapest of
--level 2 or more that makes no planes (armck: armalab, armcv: armavp, armcs: armasy); nil if none, or before the side
function TacticTM:T2Lab()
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

function TacticTM.IsAdvanced(UNIT) --a unit of level 2 or more
	return (UNIT.techLevel or 1) >= 2
end

-- the inputs

function INPUTS.t2Labs(self) --our advanced labs, built, under way or promised to a builder
	local defId = self:T2Lab()
	return defId and self.ai.buildingstm:CountOf(defId) or 0
end

local function ramp(value, low, high) --linear from 0 at low to 1 at high, 0 and 1 outside
	return math.min(math.max((value - low) / (high - low), 0), 1)
end

--the sum of t2Due, and "income=32.0:0.70 stored=0.00:0.00 nanos=3:1.00 army=1.00:1.00 sum=3.10" (each value and its
--part, without T2_BASE) if text
function TacticTM:t2Sum(text)
	local economytm = self.ai.economytm
	local storage = economytm:Now("metal", "storage")
	local stored = storage > 0 and economytm:Now("metal", "level") / storage or 0
	local income, nanos, army = economytm:Now("metal", "income"), self:Input("nanos"), self:Input("advantage")
	local incomePart, nanosPart = ramp(income, T2_INCOME_LOW, T2_INCOME_HIGH), ramp(nanos, 0, T2_NANOS)
	local armyPart = ramp(army, T2_ARMY_LOW, T2_ARMY_HIGH)
	local sum = incomePart + stored + nanosPart + armyPart + 4 * T2_BASE
	if not text then
		return sum
	end
	local form = "income=%.1f:%.2f stored=%.2f:%.2f nanos=%d:%.2f army=%.2f:%.2f sum=%.2f"
	return sum, string.format(form, income, incomePart, stored, stored, nanos, nanosPart, army, armyPart, sum)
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
	return started or 0 --a CountOf of the specs gives one value
end

--the T1 labs wait: an advanced lab of ours is under way and the metal stored is under T1_HOLD_LEVEL of the storage
function TacticTM:T1LabsHeld()
	return self:Input("t2Building") > 0 and self:Input("metalLevel") < T1_HOLD_LEVEL
end

function INPUTS.metalHeld(self) --the average part of the metal storage full over the last T2_MINUTES; 0 without
	return self.ai.economytm:LevelPart("metal", T2_MINUTES) or 0
end

function INPUTS.metalSurplus(self) --the metal made over spent in the last T2_MINUTES; 0 without, 2 with nothing spent
	return math.min(self.ai.economytm:MetalRatio(T2_MINUTES) or 0, 2)
end

--the threat on the base over the force of our strongest group: 0 under BASE_SAFE, at most BASE_DANGER_MAX, that also
--without a force
function INPUTS.baseDanger(self)
	local threat = self:Input("baseThreat")
	if threat < BASE_SAFE then
		return 0
	end
	local force = self.ai.militarytm:Force(nil)
	return force > 0 and math.min(threat / force, BASE_DANGER_MAX) or BASE_DANGER_MAX
end

function INPUTS.t2Builders(self) --our advanced builders alive
	local count, BUILDERS = 0, self.ai.builderstm.BUILDERS
	for _, unitID in ipairs(self.T2.BUILDERS) do
		count = count + (BUILDERS[unitID] and 1 or 0)
	end
	return count
end

function INPUTS.upgrades(self) --our extractors that the advanced extractor may go on, 0 without an advanced builder
	local defId = self.ai.builderstm.DEFS.mex2
	if not defId or self:Input("t2Builders") == 0 then
		return 0
	end
	return self.ai.buildingstm:UpgradeCount(defId)
end

--the part of the energy income that the converters, of level 1 and 2, turn into metal, with one more of the kind; huge
--without income
function TacticTM:convertedWith(kind)
	local DEFS = self.ai.builderstm.DEFS ---@type table<string, integer>
	local buildingstm = self.ai.buildingstm
	local income = self.ai.economytm:Now("energy", "income")
	local ADDED = DEFS[kind] and self.ai.armygm.DEFS[DEFS[kind]] ---@type table?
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

function INPUTS.converted(self)
	return self:convertedWith("converter")
end

function INPUTS.aconverted(self)
	return self:convertedWith("aconverter")
end

-- what the executors ask

function TacticTM:EnergyNeeded() --the rule of the fusion (fusionWanted, order 52)
	self:refresh(false)
	return self.VALUES.fusionWanted == 1
end

--the advanced fusion rather than the fusion fusionDefID (nil: none): the energy is needed (EnergyNeeded) and
--FUSIONS_BEFORE_AFUS fusions are finished
function TacticTM:AdvancedFusion(fusionDefID)
	if not self:EnergyNeeded() then
		return false
	elseif not fusionDefID then
		return true
	end
	local fusions, pending = self.ai.buildingstm:CountOf(fusionDefID)
	return fusions - pending >= FUSIONS_BEFORE_AFUS
end

--the next batch of Openings.T2_LAB_QUEUE for the lab, if it is the advanced lab that asked first: the first that
--executor:Accept(BATCH, rec) takes; a batch with after = "mex" waits until the first advanced builder started
--Openings.T2_FIRST_MEX extractors, or died. A builder not due by the cadence (order 63, BuildersDue) is left: the
--second comes at once by the cadence (LabsTM:nextBatch). nil: the utility
function TacticTM:T2Batch(rec, executor)
	local T2 = self.T2
	if not TacticTM.IsAdvanced(rec.UNIT) then
		return nil
	end
	T2.LAB = T2.LAB or rec
	local GIFT = T2.LAB == rec and self:giftBatch(rec, executor)
	if GIFT then
		return GIFT
	end
	local QUEUE = Openings.T2_LAB_QUEUE
	while T2.LAB == rec and T2.batch < #QUEUE do
		local BATCH = QUEUE[T2.batch + 1] --[[@as table]]
		local left = BATCH.type == "builder" and not self:BuildersDue(rec)
		if not left and BATCH.after == "mex" and T2.firstMex < Openings.T2_FIRST_MEX and not self:firstT2Lost() then
			return nil
		end
		T2.batch = T2.batch + 1
		if not left and executor:Accept(BATCH, rec) then
			self:t2Line("batch", string.format("lab=%d batch=%sx%d", rec.id, BATCH.type, BATCH.size))
			return BATCH
		end
	end
end

--order 60 (pandaro): the T1 lab again. With an advanced lab of ours finished (T2Finished) a T1 lab, of any one, makes
--builders up to the legal number (BuildersTM:LegalBuilders), then light scouts while the team has fewer than
--T1_SCOUTS_LEAST (alive, in a lab or ordered, of any lab), up to T1_SCOUTS_MOST, then the rez it lacks (RezLack); no
--army (T1Batch). A T1 lab is made again (T1Again) when it is wanted (T1Want: the builders of level 1 under the legal
--number, or a fusion of ours finished) and none of ours, not of planes, is alive, under way or taken by a builder; while
--it is wanted no T1 lab is reclaimed (LabToReclaim)
local T1_SCOUTS_LEAST = 2
local T1_SCOUTS_MOST = 3
local T1_BATCH = { type = "builder", size = 1 } ---@type table the batch of T1Batch, used again
local T1_PURPOSES = { "builder", "scout", "rez" } ---@type string[] the order counts

function TacticTM:T2Finished() --an advanced lab of ours finished
	for _, rec in pairs(self.ai.labstm:Labs()) do
		if rec.ready and TacticTM.IsAdvanced(rec.UNIT) then
			return true
		end
	end
	return false
end

--why a T1 lab is wanted (see T1_SCOUTS_LEAST): "builders" or "fusion"; nil if not
function TacticTM:T1Want()
	local legal, alive = self.ai.builderstm:LegalBuilders()
	if alive < legal then
		return "builders"
	elseif self:Input("fusions") > 0 then
		return "fusion"
	end
	return nil
end

--the T1 lab to make again (see T1_SCOUTS_LEAST), of the kind of our first lab, and why; nil if none
function TacticTM:T1Again()
	local builderstm, UNITS, DEFS = self.ai.builderstm, self.ai.armygm.UNITS, self.ai.armygm.DEFS
	local defId = builderstm.DEFS.lab
	if not defId or not self:T2Finished() then
		return nil
	end
	for _, rec in pairs(self.ai.labstm:Labs()) do
		if not TacticTM.IsAdvanced(rec.UNIT) and not Toolbox.MakesAir(rec.UNIT, UNITS) then
			return nil
		end
	end
	for _, builder in ipairs(builderstm.LIST) do
		local UNIT = builder.job == "lab" and builder.defID and DEFS[builder.defID]
		if UNIT and not TacticTM.IsAdvanced(UNIT) and not Toolbox.MakesAir(UNIT, UNITS) then
			return nil
		end
	end
	local why = self:T1Want()
	if not why then
		return nil
	end
	return defId, why
end

--the batch of a T1 lab with an advanced lab of ours finished (see T1_SCOUTS_LEAST): the first of T1_PURPOSES wanted
--that executor:Accept(BATCH, rec) takes, false if none; nil for an advanced lab or without an advanced lab finished
function TacticTM:T1Batch(rec, executor)
	if TacticTM.IsAdvanced(rec.UNIT) or not self:T2Finished() then
		return nil
	end
	local labstm = self.ai.labstm
	local legal, alive = self.ai.builderstm:LegalBuilders()
	local scouts = labstm:Alive("scout") + labstm:Queued("scout")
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

function TacticTM:T1Ready() --a T1 lab of ours finished, not of planes
	local UNITS = self.ai.armygm.UNITS
	for _, rec in pairs(self.ai.labstm:Labs()) do
		if rec.ready and not TacticTM.IsAdvanced(rec.UNIT) and not Toolbox.MakesAir(rec.UNIT, UNITS) then
			return true
		end
	end
	return false
end

--the batch of engineers of the advanced lab rec (see ENGINEERS_MOST) that executor:Accept takes; nil if none
function TacticTM:EngineerBatch(rec, executor)
	if not TacticTM.IsAdvanced(rec.UNIT) or self:T1Ready() then
		return nil
	end
	local defId = self.ai.compositiontm:Builder(rec.UNIT.defId, "engineer")
	if not defId then
		return nil
	end
	local labstm = self.ai.labstm
	local want = math.min(ENGINEERS_MOST, self.ai.militarytm:RezWant(self.ai.armygm.DEFS[defId].mtype))
	local have = labstm:Alive("engineer") + labstm:Queued("engineer")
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

function TacticTM:firstT2Lost() --the first advanced builder came out and died
	local first = self.T2.BUILDERS[1]
	return first ~= nil and self.ai.builderstm.BUILDERS[first] == nil
end

function TacticTM:T2BuilderOut(builder) --an advanced builder is out
	local LIST = self.T2.BUILDERS
	LIST[#LIST + 1] = builder.id
	self:t2Line("builder", string.format("unit=%d name=%s builders=%d", builder.id, builder.UNIT.name, #LIST))
end

--the builder is the first advanced one, and has started fewer than Openings.T2_FIRST_MEX advanced extractors: it makes
--them before anything else
function TacticTM:FirstT2Mex(builder)
	return self.T2.BUILDERS[1] == builder.id and self.T2.firstMex < Openings.T2_FIRST_MEX
end

function TacticTM:T2MexStarted(builder) --an advanced builder started an advanced extractor
	if self.T2.BUILDERS[1] == builder.id then
		self.T2.firstMex = self.T2.firstMex + 1
	end
end

--a builder took the intent lab:t2 for the lab defId: its line, with the considerations, once
function TacticTM:T2LabTaken(builder, defId, INTENT)
	if self.T2.written then
		return
	end
	self.T2.written = true
	if not DebugGM.LINES.t2 then
		return
	end
	local UNIT = self.ai.armygm.DEFS[defId] ---@type table
	local _, sum = self:t2Sum(true)
	local more = string.format("event=chose advantage=%.2f %s", self.VALUES.advantage, sum)
	local CONSIDERATIONS, frame = INTENT.OPTION.CONSIDERATIONS, spGetGameFrame()
	local who = builder.id .. ":" .. builder.UNIT.name
	Spring.Echo(
		Utility.ChoiceLine("t2", self.teamId, frame, who, UNIT.name, INTENT, CONSIDERATIONS, {}, 0, nil, nil, more)
	)
end

--the unit ID of a lab of ours to reclaim: with the metal stored under RECLAIM_LEVEL, a ready T1 lab whose cost is enough
--to finish an advanced lab of ours under way (its cost x the part left; order 34, pandaro: why=finish), or a ready T1 lab
--(not of planes: order 77)
--while the metal is short over RECLAIM_MINUTES too and an advanced lab of ours makes something (why=making); of more,
--the lowest ID. nil if none. Order 60: none with an advanced lab of ours finished while a T1 lab is wanted (T1Want), else it is made again and reclaimed in a round
function TacticTM:LabToReclaim()
	if self:T2Finished() and self:T1Want() then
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
		self.T2.reclaimWhy = "finish"
		return finish
	end
	local held = self.ai.economytm:LevelPart("metal", RECLAIM_MINUTES)
	if not making or not held or held >= RECLAIM_LEVEL then
		return nil
	end
	self.T2.reclaimWhy = "making"
	return found
end

function TacticTM:ReclaimStarted(builder, labId) --a builder goes to reclaim the T1 lab
	if self.T2.reclaimId ~= labId then
		self.T2.reclaimId = labId
		local text = "lab=%d builder=%d metal_level=%.2f why=%s"
		self:t2Line("reclaim", string.format(text, labId, builder.id, self.VALUES.metalLevel, self.T2.reclaimWhy))
	end
end

-- the gifts: as soon as our advanced lab is finished, before our own advanced extractors, it makes an advanced builder
-- for every ally (of SGO, BARb or human) without level 2 that has an extractor the builder reaches from its start;
-- each is given to its ally as it comes out (GiftOut), once an ally

local GIFT_BATCH = { type = "builder", size = 1 }

--the ally has level 2 (AlliesAM): a lab of level 2 or more, known and alive, or a unit of level 2 ever seen, as the
--builder that another team of ours gave it
function TacticTM:hasAdvanced(team)
	local CARD = self.ai.alliesam:Player(team)
	if CARD and CARD.level >= 2 then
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
function TacticTM:reachesExtractor(team, mtype, x, z)
	local startX, _, startZ = spGetTeamStartPosition(team)
	local DEFS = self.ai.armygm.DEFS
	if not startX or startX < 0 or not self.ai.mapgm:Reachable(mtype, x, z, startX, startZ) then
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
function TacticTM:giftPlan(rec)
	local GIFT = self.T2.GIFT
	GIFT.TEAMS = {}
	local BUILDERS = self.ai.lotsgm:Candidates(rec.UNIT.defId, "builder")
	local BUILDER = BUILDERS and BUILDERS[1] and self.ai.armygm.DEFS[BUILDERS[1]] ---@type table?
	local mtype, x, _, z = BUILDER and BUILDER.mtype, spGetUnitPosition(rec.id)
	for _, team in ipairs(mtype and x and CMD_SHARE_UNIT and self.ai.alliesam.TEAMS or NONE) do
		local _, _, dead = spGetTeamInfo(team, false)
		local wants = team ~= self.teamId and not dead and not self:hasAdvanced(team)
		if wants and self:reachesExtractor(team, mtype, x, z) then
			GIFT.TEAMS[#GIFT.TEAMS + 1] = team
		end
	end
	self:t2Line("gift", "plan teams=" .. (#GIFT.TEAMS > 0 and table.concat(GIFT.TEAMS, ",") or "none"))
end

--a batch of one advanced builder for an ally, while fewer were asked than the allies of the plan; nil else
function TacticTM:giftBatch(rec, executor)
	local GIFT = self.T2.GIFT
	if not GIFT.TEAMS then
		self:giftPlan(rec)
	end
	if GIFT.asked < #GIFT.TEAMS and executor:Accept(GIFT_BATCH, rec) then
		GIFT.asked = GIFT.asked + 1
		self:t2Line("batch", string.format("lab=%d batch=builderx1 gift=%d", rec.id, GIFT.asked))
		return GIFT_BATCH
	end
end

--an advanced builder is out (BuildersTM:Ready): true if it is given to the first ally of the plan that has had none and
--still has no level 2 (an ally that made its own, or had a builder of another team of ours, is left out); the line "[SGO tactic] gift armack 1234 -> team 4"
function TacticTM:GiftOut(builder)
	local GIFT = self.T2.GIFT
	for _, team in ipairs(GIFT.TEAMS or NONE) do
		if not GIFT.GIVEN[team] then
			local _, _, dead = spGetTeamInfo(team, false)
			GIFT.GIVEN[team] = builder.id
			if not dead and not self:hasAdvanced(team) then
				self.game:GiveOrder(builder.id, CMD_SHARE_UNIT, { team }, 0, "1-1")
				GIFT.unitID, GIFT.frame = builder.id, spGetGameFrame()
				self:roleLine("gift", string.format("%s %d -> team %d", builder.UNIT.name, builder.id, team))
				return true
			end
			self:t2Line("gift", string.format("skip team=%d", team))
		end
	end
	return false
end

--in the turn: a builder given that is still ours after GIFT_GRACE was not taken: it works for us
function TacticTM:watchGift()
	local GIFT = self.T2.GIFT
	if not GIFT.unitID or spGetGameFrame() - GIFT.frame <= GIFT_GRACE then
		return
	end
	local builder = self.ai.builderstm.BUILDERS[GIFT.unitID] ---@type table?
	GIFT.unitID = nil
	if builder then
		self:t2Line("gift", string.format("failed unit=%d", builder.id))
		self:T2BuilderOut(builder)
		self.ai.builderstm:Ready(builder)
	end
end

-- the events: the advanced buildings of ours, and the T1 lab reclaimed

local T2_KINDS = { "mex2", "fusion", "afusion", "aconverter" } ---@type string[] the buildings of the level 2 but the lab

function TacticTM:t2KindOf(defId) --lab, mex2, fusion, afusion, aconverter; nil if none
	if defId == self:T2Lab() then
		return "lab"
	end
	for _, kind in ipairs(T2_KINDS) do
		if self.ai.builderstm.DEFS[kind] == defId then
			return kind
		end
	end
end

function TacticTM:t2Created(defId) --a building of ours started: of the level 2, its line "started"
	self:t3Line(defId, "start")
	local kind = self:t2KindOf(defId)
	if kind then
		self.T2.STARTED[kind] = self.T2.STARTED[kind] + 1
		self:t2Line("started", self:t2Counts(kind))
	end
end

function TacticTM:t2Built(defId) --a building of ours finished
	self:t3Line(defId, "finished")
	local kind = self:t2KindOf(defId)
	if kind then
		self.T2.DONE[kind] = self.T2.DONE[kind] + 1
		self:t2Line("finished", self:t2Counts(kind))
	end
end

function TacticTM:t2Dead(unitID) --the T1 lab that a builder reclaimed is gone
	if unitID == self.T2.reclaimId then
		self.T2.reclaimId = nil
		self:t2Line("reclaimed", string.format("lab=%d", unitID))
	end
end

function TacticTM:t2Counts(kind) --"kind=mex2 lab=1/1 mex2=3/2 fusion=0/0 afusion=0/0 aconverter=0/0": started/finished
	local T2, PARTS = self.T2, { "kind=" .. kind }
	for _, name in ipairs({ "lab", "mex2", "fusion", "afusion", "aconverter" }) do
		PARTS[#PARTS + 1] = string.format("%s=%d/%d", name, T2.STARTED[name], T2.DONE[name])
	end
	return table.concat(PARTS, " ")
end

--"[SGO t2] team=1 frame=18000 event=chose lab=armalab builder=12 ...": a step of the level 2
function TacticTM:t2Line(event, text)
	if DebugGM.LINES.t2 then
		Spring.Echo(string.format("[SGO t2] team=%d frame=%d event=%s %s", self.teamId, spGetGameFrame(), event, text))
	end
end

-- order 62 (pandaro): the lab of level 3. One a team, with an advanced lab of ours finished, the energy income at least
-- T3_ENERGY ("the energy you have counts, not where it comes from") and the metal income at least T3_INCOME -
-- T3_STORED times the metal stored over the storage (the form of t2Due before order 82); made by a builder of level 2 that builds it,
-- the eco of level 2 first (BuildersTM:tryT3), in the cell of PlacementTM:T3Place. Order 68 (pandaro): it has LabsB
-- (behaviours.lua), so LabsTM knows it built and finished (T3Labs: one a team), and it no more stops the pushes. Its
-- army: CompositionTM:T3Unit. Lines t3 of the black box: due, start, finished
local T3_ENERGY = 3000 --@tune 2000 4000
local T3_INCOME = 80 --@tune 60 100 (order 64, pandaro: 80, to put off the T3)
local T3_STORED = 10 --@tune 0 15

function TacticTM.IsT3(UNIT) --a lab of level 3 or more
	return UNIT.isFactory and (UNIT.techLevel or 1) >= 3
end

--the unit def ID of the lab of level 3 that the builder builds: the cheapest of level 3 or more that makes no planes;
--nil if none
function TacticTM:T3Lab(builder)
	local builderId = builder.UNIT.defId
	local found = self.T3_LABS[builderId]
	if found == nil then
		local UNITS = self.ai.armygm.UNITS
		local BEST = nil ---@type table?
		for _, name in ipairs(builder.UNIT.BUILDS or NONE) do
			local LAB = UNITS[name] ---@type table?
			if LAB and TacticTM.IsT3(LAB) and not Toolbox.MakesAir(LAB, UNITS) then
				BEST = (not BEST or LAB.metalCost < BEST.metalCost) and LAB or BEST
			end
		end
		found = BEST and BEST.defId or false
		self.T3_LABS[builderId] = found
	end
	return found or nil
end

--our labs of level 3, alive or under way (LabsTM), and the ones a builder of ours is taking; and of them the ones not
--finished
function TacticTM:T3Labs()
	local count, building, DEFS = 0, 0, self.ai.armygm.DEFS
	for _, rec in pairs(self.ai.labstm:Labs()) do
		if TacticTM.IsT3(rec.UNIT) then
			count, building = count + 1, building + (rec.ready and 0 or 1)
		end
	end
	for _, builder in ipairs(self.ai.builderstm.LIST) do
		local UNIT = builder.job == "lab" and not builder.buildingID and builder.defID and DEFS[builder.defID]
		if UNIT and TacticTM.IsT3(UNIT) then
			count, building = count + 1, building + 1
		end
	end
	return count, building
end

--a lab of level 3 of ours is being built (order 72, pandaro): T3Labs has one not finished. No push (MilitaryTM:pushBlock,
--pushKeep) and the labs of level 2 wait (T2LabsHeld)
function TacticTM:T3Building()
	local _, building = self:T3Labs()
	return building > 0
end

--the labs of level 2 wait (order 72, pandaro: LabsTM:hold, as the T1 ones for the T2): while T3Building, with no
--condition on the metal stored
function TacticTM:T2LabsHeld()
	return self:T3Building()
end

--the lab of level 3 is due (see T3_ENERGY); the first time a line t3 due
function TacticTM:T3Due()
	local economytm = self.ai.economytm
	local storage = economytm:Now("metal", "storage")
	local stored = storage > 0 and economytm:Now("metal", "level") / storage or 0
	local energy, metal = economytm:Now("energy", "income"), economytm:Now("metal", "income")
	if energy < T3_ENERGY or metal < T3_INCOME - T3_STORED * stored or not self:T2Finished() then
		return false
	elseif self:T3Labs() > 0 then
		return false
	end
	if not self.T3.due and DebugGM.BLACKBOX then
		local text = string.format("event=due energy=%d metal=%.1f stored=%.2f", energy, metal, stored)
		DebugGM.BB(spGetGameFrame(), self.teamId, "t3", text)
	end
	self.T3.due = true
	return true
end

function TacticTM:T3Taken(cell, touches) --a builder took the lab of level 3, in the cell
	self.T3.cell, self.T3.touches = cell, touches
end

function TacticTM:t3Line(defId, event) --the lab of level 3 started or finished: a line t3 of the black box
	local UNIT = self.ai.armygm.DEFS[defId] ---@type table?
	if UNIT and TacticTM.IsT3(UNIT) and DebugGM.BLACKBOX then
		local text = string.format(
			"event=%s name=%s cell=%d nanos=%s",
			event,
			UNIT.name,
			self.T3.cell,
			self.T3.touches and "yes" or "no"
		)
		DebugGM.BB(spGetGameFrame(), self.teamId, "t3", text)
	end
end

-- order 62 (pandaro): the nano turrets reclaim the old economy. After our second fusion finished (the advanced ones
-- too), with the metal stored under NANO_METAL of the storage and the energy stored over TacticTM.ENERGY_FULL, the nano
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

function TacticTM:NanoAdd(nano)
	self.NANOS[nano.id] = nano
end

function TacticTM:NanoRemove(nano)
	self.NANOS[nano.id] = nil
end

function TacticTM:nanoReclaimOn() --the conditions (see NANO_METAL)
	return self:Input("fusions") >= 2
		and self:Input("metalLevel") < NANO_METAL
		and self:Input("energyLevel") > TacticTM.ENERGY_FULL
end

--the nano turrets that reclaim (see NANO_METAL): chosen true on them, false on the others; how many and their
--buildpower, and the buildpower of all
function TacticTM:chooseNanos()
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
function TacticTM:oldEnergy(nano)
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
function TacticTM:watchNanos()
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

function TacticTM:nanoLine(nano, event, CARD) --a line nanoreclaim of the black box
	if DebugGM.BLACKBOX then
		local building = CARD and string.format(" building=%d name=%s", CARD.id, CARD.UNIT.name) or ""
		local text = string.format("event=%s unit=%d%s", event, nano.id, building)
		DebugGM.BB(spGetGameFrame(), self.teamId, "nanoreclaim", text)
	end
end
