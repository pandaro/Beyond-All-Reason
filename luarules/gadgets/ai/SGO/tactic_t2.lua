shard_include("openings")

--the level 2 of the team (the user, 7-8 December 2026): the option lab:t2 of TacticTM, on events, makes one advanced lab,
--the one of the kind of our first lab (T2Lab); it makes one advanced builder first, that upgrades the closest safe
--extractors of ours (Openings.T2_FIRST_MEX), then another one (Openings.T2_LAB_QUEUE), then the utility. The advanced
--builders do the options mex2, fusion and aconverter; the T1 labs are reclaimed when the metal is short while the
--advanced lab makes something (LabToReclaim). With an advanced builder and the metal in excess that lasts, an advanced
--nucleus of EcoAM opens (watchNuclei, "CCC / ANA / CCC"), filled in order (the coordinator, T57c): the fusions of its A
--cells, then its cell N full of nano turrets, then the advanced converters of its C cells; with it full and the metal
--still in excess, another one. A line "[SGO t2]" at every step, always written: they are few
--TEMPORARY, all the numbers
local T2_MINUTES = 2 --the window of the metal in excess that lasts (metalHeld, metalSurplus)
local BASE_SAFE = 100 --the threat on the base under which it is not in danger at all (baseDanger)
local BASE_DANGER_MAX = 10 --baseDanger without a force, or over it: a veto all the same
local MAX_ADVANCED = 2 --advanced nuclei opened at most
local NUCLEUS_HELD = 0.5 --the least of the metal in excess (TacticTM.METAL_HELD) for an advanced nucleus to open
local NUCLEUS_FUSIONS = 1 --fusions in the A cells of a nucleus before its nano turrets
--the steps of an advanced nucleus: none open or all full, its fusions, its nano turrets, its converters, full
local STEP_NONE, STEP_FUSION, STEP_NANO, STEP_CONVERTER, STEP_FULL = 0, 1, 2, 3, 4
local RECLAIM_LEVEL = 0.05 --part of the metal storage under which the metal is short, now and over RECLAIM_MINUTES
local RECLAIM_MINUTES = 1

local spGetGameFrame = Spring.GetGameFrame
local spGetUnitIsBuilding = Spring.GetUnitIsBuilding
local spGetUnitPosition = Spring.GetUnitPosition

local INPUTS = TacticTM.INPUTS
local NONE = {} ---@type table[]

local function contains(LIST, value)
	for _, other in ipairs(LIST) do
		if other == value then
			return true
		end
	end
	return false
end

---@class SgoT2
---@field LAB table? the record of LabsTM of the advanced lab that asked first
---@field batch integer the batches of Openings.T2_LAB_QUEUE asked
---@field BUILDERS integer[] the unit IDs of the advanced builders out, in order
---@field firstMex integer the advanced extractors started by the first advanced builder
---@field STARTED table<string, integer> kind (lab, mex2, fusion, aconverter) -> started
---@field DONE table<string, integer> and finished
---@field written boolean the line of the choice is written
---@field reclaimId integer? the T1 lab that a builder reclaims
---@field NUCLEI table[] the advanced nuclei of EcoAM opened, in order
---@field FULL table<table, boolean?> nucleus -> its line "full" is written
---@field CURRENT table? the first of NUCLEI not full, at the last refresh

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
		NUCLEI = {},
		FULL = {},
		CURRENT = nil,
	}
	self.T2_LABS = {} ---@type table<integer, integer|false> builder def ID -> its advanced lab, false if none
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

function INPUTS.metalHeld(self) --the average part of the metal storage full over the last T2_MINUTES; 0 without
	return self.ai.economytm:LevelPart("metal", T2_MINUTES) or 0
end

function INPUTS.metalSurplus(self) --the metal made over spent in the last T2_MINUTES; 0 without, 2 with nothing spent
	return math.min(self.ai.economytm:MetalRatio(T2_MINUTES) or 0, 2)
end

--the threat on the base over the force of our strongest group: 0 under BASE_SAFE, at most BASE_DANGER_MAX, that also
--without a force
function INPUTS.baseDanger(self)
	local threat = self.VALUES.baseThreat
	if threat < BASE_SAFE then
		return 0
	end
	local force = self.ai.attacktm:Force(nil)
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
	if not defId or self.VALUES.t2Builders == 0 then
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
		local defId = DEFS[other]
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

--the step of the first advanced nucleus opened that is not full (STEP_FUSION, STEP_NANO, STEP_CONVERTER); STEP_NONE
--without one. That nucleus is the one that CurrentNucleus gives
function INPUTS.nucleusStep(self)
	local T2 = self.T2
	T2.CURRENT = nil
	for _, NUCLEUS in ipairs(T2.NUCLEI) do
		local step = self:nucleusStep(NUCLEUS)
		if step ~= STEP_FULL then
			T2.CURRENT = NUCLEUS
			return step
		end
	end
	return STEP_NONE
end

function INPUTS.nucleusFusion(self)
	return self.VALUES.nucleusStep == STEP_FUSION and 1 or 0
end

function INPUTS.nucleusNanos(self)
	return self.VALUES.nucleusStep == STEP_NANO and 1 or 0
end

function INPUTS.nucleusConverters(self)
	return self.VALUES.nucleusStep == STEP_CONVERTER and 1 or 0
end

--of an advanced nucleus: STEP_FUSION while its A cells have fewer than NUCLEUS_FUSIONS fusions, of either level, and
--room for one; then STEP_NANO while its cell N has room for a nano turret; then STEP_CONVERTER while its C cells have
--room for an advanced converter; then STEP_FULL
function TacticTM:nucleusStep(NUCLEUS)
	local DEFS = self.ai.builderstm.DEFS ---@type table<string, integer>
	local buildingstm = self.ai.buildingstm
	local fusions, room = buildingstm:InNucleus(NUCLEUS, "A", "fusion", DEFS.fusion or 0, DEFS.afusion)
	if fusions < NUCLEUS_FUSIONS and room then
		return STEP_FUSION
	end
	local _, nanoRoom = buildingstm:InNucleus(NUCLEUS, "N", "nano", DEFS.nano or 0, nil)
	if nanoRoom then
		return STEP_NANO
	end
	local _, converterRoom = buildingstm:InNucleus(NUCLEUS, "C", "aconverter", DEFS.aconverter or 0, nil)
	return converterRoom and STEP_CONVERTER or STEP_FULL
end

-- what the executors ask

function TacticTM:OpenNuclei() --the advanced nuclei of EcoAM opened, in order: do not change the list
	return self.T2.NUCLEI
end

function TacticTM:CurrentNucleus() --the advanced nucleus that is filled now (nucleusStep), nil if none
	self:refresh(false)
	return self.T2.CURRENT
end

function TacticTM:EnergyNeeded() --the energy rule of the fusion (TacticTM.ENERGY_NEEDED) is over 0
	self:refresh(false)
	return (self:Consider(TacticTM.ENERGY_NEEDED, nil)) > 0
end

--the next batch of Openings.T2_LAB_QUEUE for the lab, if it is the advanced lab that asked first: the first that
--executor:Accept(BATCH, rec) takes; a batch with after = "mex" waits until the first advanced builder started
--Openings.T2_FIRST_MEX extractors, or died. nil: the utility
function TacticTM:T2Batch(rec, executor)
	local T2 = self.T2
	if not TacticTM.IsAdvanced(rec.UNIT) then
		return nil
	end
	T2.LAB = T2.LAB or rec
	local QUEUE = Openings.T2_LAB_QUEUE
	while T2.LAB == rec and T2.batch < #QUEUE do
		local BATCH = QUEUE[T2.batch + 1] --[[@as table]]
		if BATCH.after == "mex" and T2.firstMex < Openings.T2_FIRST_MEX and not self:firstT2Lost() then
			return nil
		end
		T2.batch = T2.batch + 1
		if executor:Accept(BATCH, rec) then
			self:t2Line("batch", string.format("lab=%d batch=%sx%d", rec.id, BATCH.type, BATCH.size))
			return BATCH
		end
	end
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
	local WHY = {}
	for n = 1, #INTENT.OPTION.CONSIDERATIONS do
		WHY[n] = string.format("%s=%.2f>%.2f", INTENT.NAMES[n], INTENT.VALUES[n], INTENT.RESULTS[n])
	end
	local UNIT = self.ai.armygm.DEFS[defId] ---@type table
	local text = "lab=%s builder=%d score=%.2f advantage=%.2f why=%s"
	self:t2Line(
		"chose",
		string.format(text, UNIT.name, builder.id, INTENT.score, self.VALUES.advantage, table.concat(WHY, ","))
	)
end

--the unit ID of a T1 lab of ours to reclaim: the metal is short (RECLAIM_LEVEL, now and over RECLAIM_MINUTES) while an
--advanced lab of ours makes something; of the ready ones, the lowest ID. nil if none
function TacticTM:LabToReclaim()
	self:refresh(false)
	if self.VALUES.metalLevel >= RECLAIM_LEVEL then
		return nil
	end
	local held = self.ai.economytm:LevelPart("metal", RECLAIM_MINUTES)
	if not held or held >= RECLAIM_LEVEL then
		return nil
	end
	local making, found = false, nil ---@type boolean, integer?
	for _, rec in pairs(self.ai.labstm:Labs()) do
		if rec.ready and TacticTM.IsAdvanced(rec.UNIT) then
			making = making or spGetUnitIsBuilding(rec.id) ~= nil
		elseif rec.ready and (not found or rec.id < found) then
			found = rec.id
		end
	end
	return making and found or nil
end

function TacticTM:ReclaimStarted(builder, labId) --a builder goes to reclaim the T1 lab
	if self.T2.reclaimId ~= labId then
		self.T2.reclaimId = labId
		local text = "lab=%d builder=%d metal_level=%.2f"
		self:t2Line("reclaim", string.format(text, labId, builder.id, self.VALUES.metalLevel))
	end
end

-- the advanced nuclei: one opens on the turn, with an advanced builder of ours, the metal in excess (NUCLEUS_HELD), the
-- ones opened all full and fewer than MAX_ADVANCED; a lost one is no longer ours

function TacticTM:watchNuclei()
	local T2, NUCLEI = self.T2, self.T2.NUCLEI
	local OURS = self.ai.ecoam:Nuclei(self.teamId)
	for n = #NUCLEI, 1, -1 do
		if not contains(OURS, NUCLEI[n]) then
			local NUCLEUS = table.remove(NUCLEI, n)
			self:t2Line("nucleus", string.format("state=lost index=%d open=%d", NUCLEUS.INDEX, #NUCLEI))
		end
	end
	for _, NUCLEUS in ipairs(NUCLEI) do
		local full = self:nucleusStep(NUCLEUS) == STEP_FULL
		if full ~= (T2.FULL[NUCLEUS] == true) then
			T2.FULL[NUCLEUS] = full
			self:t2Line("nucleus", self:nucleusText(NUCLEUS, full and "full" or "again"))
		end
	end
	local VALUES = self.VALUES
	if VALUES.t2Builders == 0 or #NUCLEI >= MAX_ADVANCED or VALUES.nucleusStep ~= STEP_NONE then
		return
	elseif (self:Consider(TacticTM.METAL_HELD, nil)) < NUCLEUS_HELD then
		return
	end
	for _, NUCLEUS in ipairs(OURS) do
		if NUCLEUS.kind == "ADVANCED" and not contains(NUCLEI, NUCLEUS) then
			NUCLEI[#NUCLEI + 1] = NUCLEUS
			self:refresh(true)
			local text = "%s metal_held=%.2f metal_surplus=%.2f"
			self:t2Line(
				"nucleus",
				string.format(text, self:nucleusText(NUCLEUS, "open"), VALUES.metalHeld, VALUES.metalSurplus)
			)
			return
		end
	end
end

--"state=open index=34 open=1 fusions=0 nanos=0 aconverters=0": the buildings of ours in its cells, built, under way or
--promised
function TacticTM:nucleusText(NUCLEUS, state)
	local DEFS = self.ai.builderstm.DEFS ---@type table<string, integer>
	local buildingstm = self.ai.buildingstm
	local fusions = buildingstm:InNucleus(NUCLEUS, "A", "fusion", DEFS.fusion or 0, DEFS.afusion)
	local nanos = buildingstm:InNucleus(NUCLEUS, "N", "nano", DEFS.nano or 0, nil)
	local converters = buildingstm:InNucleus(NUCLEUS, "C", "aconverter", DEFS.aconverter or 0, nil)
	local text = "state=%s index=%d open=%d fusions=%d nanos=%d aconverters=%d"
	return string.format(text, state, NUCLEUS.INDEX, #self.T2.NUCLEI, fusions, nanos, converters)
end

--the letter of the cell under unitID in an advanced nucleus opened, and that nucleus; nil if none
function TacticTM:nucleusAt(unitID)
	local x, _, z = spGetUnitPosition(unitID)
	local i = x and self.ai.gridgm:RawPosToIndex(x, z)
	for _, NUCLEUS in ipairs(i and self.T2.NUCLEI or NONE) do
		for n, j in ipairs(NUCLEUS.CELLS) do
			if j == i then
				return NUCLEUS.LETTERS[n], NUCLEUS
			end
		end
	end
end

-- the events: the advanced buildings of ours, and the T1 lab reclaimed

--the kinds of the buildings of the level 2 and of the advanced nuclei: the event of the nucleus for each, in the cells
--of that letter
local NUCLEUS_EVENTS = {
	fusion = { "A", "fusion" },
	afusion = { "A", "fusion" },
	aconverter = { "C", "aconverter" },
	nano = { "N", "nano" },
}

function TacticTM:t2KindOf(defId) --lab, mex2, fusion, afusion, aconverter, nano; nil if none
	if defId == self:T2Lab() then
		return "lab"
	end
	for _, kind in ipairs({ "mex2", "fusion", "afusion", "aconverter", "nano" }) do
		if self.ai.builderstm.DEFS[kind] == defId then
			return kind
		end
	end
end

--a building of ours started: of the level 2, its line "started"; in a cell of its letter of an advanced nucleus opened,
--the line of the nucleus (nano, fusion, aconverter)
function TacticTM:t2Created(unitID, defId)
	local kind = self:t2KindOf(defId)
	if kind and kind ~= "nano" then
		self.T2.STARTED[kind] = self.T2.STARTED[kind] + 1
		self:t2Line("started", self:t2Counts(kind))
	end
	local EVENT = kind and #self.T2.NUCLEI > 0 and NUCLEUS_EVENTS[kind]
	if not EVENT then
		return
	end
	local letter, NUCLEUS = self:nucleusAt(unitID)
	if letter == EVENT[1] and NUCLEUS then
		local text = "unit=%d name=%s %s"
		local name = self.ai.armygm.DEFS[defId].name
		self:t2Line(EVENT[2], string.format(text, unitID, name, self:nucleusText(NUCLEUS, "filling")))
	end
end

function TacticTM:t2Built(defId) --a building of ours finished
	local kind = self:t2KindOf(defId)
	if kind and kind ~= "nano" then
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
	Spring.Echo(string.format("[SGO t2] team=%d frame=%d event=%s %s", self.teamId, spGetGameFrame(), event, text))
end
