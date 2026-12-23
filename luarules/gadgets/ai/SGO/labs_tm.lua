--what the labs of the team make: in batches (units of one purpose of LotsGM, ordered together), the purpose an intent of
--TacticTM, or the queue of the opening for its lab. The unit and the size of a batch of the army or of the scouts are
--of labs_composition.lua (the opening gives its own sizes); a builder or a rez is the cheapest one, alone. The next batch is
--asked when the second last unit of the batch comes out, so that a lab does not stop; a batch of one when its unit goes
--in. All from events: the units that go in and come out of the labs, the units that die, the labs themselves (LabsB). A
--lab never waits: a WAIT of the engine at the head of its queue is taken away, but the one of the T1 labs while our
--advanced lab is under way, and the one of the labs of level 2 while our lab of level 3 is under way (hold)
LabsTM = class(Module)

shard_include("toolbox")
shard_include("debug_gm")

---@type table<string, boolean> the purposes that count as fighting
local FIGHTING = { scout = true, army = true }
---@type table<string, boolean> the purposes whose unit and size Choose gives (labs_composition.lua)
local COMPOSED = { scout = true, army = true }
local RETRY_FRAMES = 150 --@tune 150 600 frames between two times that the labs that had nothing to ask try again
local ORDER_GRACE = 30 --@tune 15 60 frames for an order to reach a lab: an idle lab sooner than this is the one before the order

local spGetGameFrame = Spring.GetGameFrame
local spGetFactoryCommands = Spring.GetFactoryCommands
local spGetUnitIsBuilding = Spring.GetUnitIsBuilding

function LabsTM:Name()
	return "LabsTM"
end

function LabsTM:internalName()
	return "labstm"
end

function LabsTM:Scope()
	return "team"
end

function LabsTM:Init()
	self.teamId = self.ai.id ---@type integer
	self.LABS = {} ---@type table<integer, table?> lab unit ID -> its record
	self.OF = {} ---@type table<integer, string?> unit ID -> its purpose, of the units of the team that have one
	self.MADE = {} ---@type table<integer, table?> unit ID -> its batch, of the units in a lab
	self.COUNT = {} ---@type table<string, number> the units of each purpose, alive or in a lab
	--the scouts by their kind (LotsGM.ScoutKind), alive or in a lab, and ordered
	self.SCOUT_KINDS = { ground = 0, air = 0, radar = 0 } ---@type table<string, number>
	self.SCOUT_QUEUED = { ground = 0, air = 0, radar = 0 } ---@type table<string, number>
	self.METAL = {} ---@type table<string, number> and their metal
	self.QUEUED = {} ---@type table<string, number> the units of each purpose ordered, not in a lab yet
	--the kinds: the mobility and the level of a unit (LotsGM.KindOfUnit), for the builders that a lab wants
	self.KIND_OF = {} ---@type table<integer, string?> unit ID -> its kind, of the units of the team that have a purpose
	self.FIGHTERS = {} ---@type table<string, number?> kind -> its units that fight, alive or in a lab
	self.BUILDERS = {} ---@type table<string, number?> kind -> its builders, alive or in a lab
	self.REZ = {} ---@type table<string, number?> mtype -> its rez (and layers of mines), alive or in a lab
	--the army alive or in a lab, by unit, for the returns that diminish (UNIT_INPUTS)
	self.DEF_OF = {} ---@type table<integer, integer?> unit ID -> its unit def ID, of the units that have a purpose
	self.ARMY_METAL = {} ---@type table<integer, number?> unit def ID -> the metal of its units
	self.armyMetal = 0 ---@type number of all of them
	--for the lines [SGO labs] (DebugGM.LINES.labsStats): what the labs did
	self.ORDERED = {} ---@type table<string, number> batches asked
	self.OUT = {} ---@type table<string, number> units that came out
	self.nextStats = Toolbox.MINUTE ---@type integer
	self.nextRetry = RETRY_FRAMES ---@type integer
	self.HELD = { false, false } ---@type boolean[] by level (1, 2): its labs wait (hold)
	self.HELD_FRAME = { 0, 0 } ---@type integer[] since when
	self.heldByT2 = false ---@type boolean the T1 labs wait for the advanced lab (T1LabsHeld): their release has a line
	---@type table<string, number>
	self.counts = {
		idle = 0,
		expected = 0,
		inFlight = 0,
		lost = 0,
		first = 0,
		stalls = 0,
		stallFrames = 0,
		stallMax = 0,
		waits = 0,
	}
	for _, purpose in ipairs(LotsGM.PURPOSES) do
		self.COUNT[purpose], self.QUEUED[purpose], self.METAL[purpose] = 0, 0, 0
		self.ORDERED[purpose], self.OUT[purpose] = 0, 0
	end
	self:initComposition()
	self.ai.alliesam:ClearPurposes(self.teamId)
	self:seed()
end

function LabsTM:seed() --the units of the team that are there when the AI starts
	local lotsgm = self.ai.lotsgm
	for _, unitID in ipairs(Spring.GetTeamUnits(self.teamId) or {}) do
		local defId = Spring.GetUnitDefID(unitID)
		local purpose = lotsgm:PurposeOf(defId)
		if purpose then
			self:count(unitID, defId, purpose, 1)
		end
	end
end

--the unit of the purpose is there (change 1) or not any more (-1): its purpose and its kind. TEMPORARY (order 94, 7):
--the counts are going to AlliesAM, that is told here; until then the ones of this module count, and probe holds the two
--against each other in every reader
function LabsTM:count(unitID, defId, purpose, change)
	local kind = change > 0 and LotsGM.KindOfUnit(self.ai.armygm.DEFS[defId]) or self.KIND_OF[unitID]
	defId = defId or self.DEF_OF[unitID]
	local UNIT = defId and self.ai.armygm.DEFS[defId] ---@type table?
	self.OF[unitID] = change > 0 and purpose or nil
	self.KIND_OF[unitID] = change > 0 and kind or nil
	self.DEF_OF[unitID] = change > 0 and defId or nil
	self.COUNT[purpose] = self.COUNT[purpose] + change
	if purpose == "scout" and UNIT then
		local scoutKind = LotsGM.ScoutKind(UNIT)
		self.SCOUT_KINDS[scoutKind] = self.SCOUT_KINDS[scoutKind] + change
	end
	self.METAL[purpose] = self.METAL[purpose] + change * (UNIT and UNIT.metalCost or 0)
	local KINDS = purpose == "builder" and self.BUILDERS or FIGHTING[purpose] and self.FIGHTERS
	if KINDS and kind then
		KINDS[kind] = (KINDS[kind] or 0) + change
	end
	if purpose == "rez" and UNIT then
		self.REZ[UNIT.mtype] = (self.REZ[UNIT.mtype] or 0) + change
	end
	if purpose == "army" and UNIT then
		self.ARMY_METAL[defId] = (self.ARMY_METAL[defId] or 0) + change * UNIT.metalCost
		self.armyMetal = self.armyMetal + change * UNIT.metalCost
	end
	if change > 0 then
		self.ai.alliesam:SetPurpose(self.teamId, unitID, defId, purpose)
	else
		self.ai.alliesam:PurposeGone(self.teamId, unitID)
	end
	self:probe("Alive", purpose, self.COUNT[purpose], self.METAL[purpose])
end

--TEMPORARY (order 94, 7): old and oldSecond, what a reader of this module gives for the argument, against the reader of
--the same name of AlliesAM
function LabsTM:probe(reader, argument, old, oldSecond)
	if not DebugGM.LINES.probe then
		return
	end
	local alliesam = self.ai.alliesam
	local new, newSecond = alliesam[reader](alliesam, self.teamId, argument)
	local same = old == new and oldSecond == newSecond
	local detail = nil ---@type string?
	if not same then
		local text = "of=%s old=%s,%s new=%s,%s"
		detail = string.format(
			text,
			tostring(argument),
			tostring(old),
			tostring(oldSecond),
			tostring(new),
			tostring(newSecond)
		)
	end
	DebugGM.Probe(reader, self.teamId, same, detail)
end

--the metal of the army of the team, alive or in a lab: of the units of defId, and of all of them
function LabsTM:ArmyMetal(defId)
	self:probe("ArmyMetal", defId, self.ARMY_METAL[defId] or 0, self.armyMetal)
	return self.ARMY_METAL[defId] or 0, self.armyMetal
end

--the metal of the mobile antiair of the army of the team (category antiair of ArmyGM), alive or in a lab, and of all
--the army
function LabsTM:AntiairMetal()
	local DEFS, metal = self.ai.armygm.DEFS, 0 ---@type table, number
	for defId, part in pairs(self.ARMY_METAL) do
		if DEFS[defId].category == "antiair" then
			metal = metal + part
		end
	end
	self:probe("AntiairMetal", nil, metal, self.armyMetal)
	return metal, self.armyMetal
end

--the metal of the planes of the army of the team, alive or in a lab, and of its bombers (with damage on the ground)
function LabsTM:AirMetal()
	local DEFS, air, bombers = self.ai.armygm.DEFS, 0, 0 ---@type table, number, number
	for defId, part in pairs(self.ARMY_METAL) do
		local UNIT = DEFS[defId] ---@type table
		if UNIT.mtype == "air" then
			air = air + part
			if UNIT.category == "bomber" and UNIT.DPS.G > 0 then
				bombers = bombers + part
			end
		end
	end
	self:probe("AirMetal", nil, air, bombers)
	return air, bombers
end

function LabsTM:Scouts(kind) --the scouts of the kind, alive, in a lab or ordered
	self:probe("Scouts", kind, self.SCOUT_KINDS[kind])
	return self.SCOUT_KINDS[kind] + self.SCOUT_QUEUED[kind]
end

function LabsTM:ScoutKindOfLab(rec) --of the scouts that the lab makes: of the first of its candidates
	local CANDIDATES = self:Candidates(rec.UNIT.defId, "scout")
	local UNIT = CANDIDATES and CANDIDATES[1] and self.ai.armygm.DEFS[CANDIDATES[1]] ---@type table?
	return UNIT and LotsGM.ScoutKind(UNIT) or "ground"
end

function LabsTM:queueScouts(typeName, defId, change) --the scouts ordered, by their kind
	local UNIT = typeName == "scout" and self.ai.armygm.DEFS[defId] ---@type table?
	if UNIT then
		local kind = LotsGM.ScoutKind(UNIT)
		self.SCOUT_QUEUED[kind] = self.SCOUT_QUEUED[kind] + change
	end
end

--the purpose of a unit of the team, alive or in a lab: of its batch (a unit of the army made for a lot of scouts is a
--scout), else of LotsGM; nil if none
function LabsTM:PurposeOfUnit(unitID)
	self:probe("PurposeOfUnit", unitID, self.OF[unitID])
	return self.OF[unitID]
end

function LabsTM:Alive(purpose) --the units of the purpose, alive or in a lab
	self:probe("Alive", purpose, self.COUNT[purpose] or 0, self.METAL[purpose] or 0)
	return self.COUNT[purpose] or 0
end

function LabsTM:Queued(purpose) --the units of the purpose ordered, not in a lab yet
	return self.QUEUED[purpose] or 0
end

function LabsTM:Labs() --lab unit ID -> its record (ready: built): do not change them
	return self.LABS
end

--the kind of the builders of the lab (of the cheapest that it makes) and its level; nil if it makes none
function LabsTM:KindOf(rec)
	local CANDIDATES = self.ai.lotsgm:Candidates(rec.UNIT.defId, "builder")
	if not CANDIDATES or #CANDIDATES == 0 then
		return nil, 1
	end
	return LotsGM.KindOfUnit(self.ai.armygm.DEFS[CANDIDATES[1]])
end

function LabsTM:Fighters(kind) --the units that fight of the kind, alive or in a lab
	self:probe("Fighters", kind, self.FIGHTERS[kind] or 0)
	return self.FIGHTERS[kind] or 0
end

function LabsTM:Rez(mtype) --the rez of the mtype (ArmyGM), alive or in a lab, and the ones ordered to the labs
	local count, DEFS = self.REZ[mtype] or 0, self.ai.armygm.DEFS
	self:probe("Rez", mtype, count)
	for _, rec in pairs(self.LABS) do
		for _, batch in ipairs(rec.BATCHES) do
			if batch.type == "rez" and DEFS[batch.defId].mtype == mtype then
				count = count + batch.size - batch.entered
			end
		end
	end
	return count
end

function LabsTM:Builders(kind) --the builders of the kind, alive or in a lab, and the ones ordered to the labs
	local count, DEFS = self.BUILDERS[kind] or 0, self.ai.armygm.DEFS
	self:probe("Builders", kind, count)
	for _, rec in pairs(self.LABS) do
		for _, batch in ipairs(rec.BATCHES) do
			if batch.type == "builder" and LotsGM.KindOfUnit(DEFS[batch.defId]) == kind then
				count = count + batch.size - batch.entered
			end
		end
	end
	return count
end

--energy a second that the labs that are ready and build nothing now would ask when they build: the unit of their first
--batch, else the cheapest builder they make
function LabsTM:IdleDrain()
	local DEFS = self.ai.armygm.DEFS ---@type table<integer, table>
	local drain = 0 ---@type number
	for _, rec in pairs(self.LABS) do
		if rec.ready and not spGetUnitIsBuilding(rec.id) then
			local BATCH = rec.BATCHES[1]
			local CANDIDATES = self.ai.lotsgm:Candidates(rec.UNIT.defId, "builder")
			local defId = BATCH and BATCH.defId or CANDIDATES and CANDIDATES[1]
			local UNIT = defId and DEFS[defId] ---@type table?
			if UNIT and UNIT.buildTime > 0 then
				drain = drain + UNIT.energyCost * rec.UNIT.buildSpeed / UNIT.buildTime
			end
		end
	end
	return drain
end

--energy a second that a builder of buildSpeed asks when it helps a lab: on the unit of the first batch of the ready lab
--with the lowest ID, else on the cheapest builder that it makes; 0 without a lab
function LabsTM:AssistDrain(buildSpeed)
	local first = nil ---@type table?
	for _, rec in pairs(self.LABS) do
		if rec.ready and (not first or rec.id < first.id) then
			first = rec
		end
	end
	if not first then
		return 0
	end
	local BATCH = first.BATCHES[1]
	local CANDIDATES = self.ai.lotsgm:Candidates(first.UNIT.defId, "builder")
	local defId = BATCH and BATCH.defId or CANDIDATES and CANDIDATES[1]
	local UNIT = defId and self.ai.armygm.DEFS[defId] ---@type table?
	if not UNIT or UNIT.buildTime <= 0 then
		return 0
	end
	return UNIT.energyCost * buildSpeed / UNIT.buildTime
end

--the labs that had nothing to ask try again now and then: the intents of TacticTM change. Then the labs are looked at
--for a WAIT
function LabsTM:Update()
	local frame = spGetGameFrame()
	self:hold(frame)
	if frame < self.nextRetry then
		return
	end
	self.nextRetry = frame + RETRY_FRAMES
	self:retry()
	for _, rec in pairs(self.LABS) do
		if rec.ready and not rec.held then
			self:unwait(rec)
		end
	end
end

local function waits(rec) --a WAIT at the head of the queue of the lab
	local COMMANDS = spGetFactoryCommands(rec.id, 1)
	local HEAD = COMMANDS and COMMANDS[1]
	return HEAD ~= nil and HEAD.id == CMD.WAIT
end

--the user (order 32, an exception to decision 62): while TacticTM:T1LabsHeld, our T1 labs that are ready wait (a WAIT at
--the head of their queue, that unwait leaves), then they go on: unwait takes the WAIT away at once, in this turn (one
--switch: the order reaches the lab later); in every turn, not on the events. The lines [SGO t2] hold and release, with
--level=1. Order 72 (pandaro): the same for our labs of level 2 but the ones of planes while TacticTM:T2LabsHeld (our lab
--of level 3 under way), level=2. Order 75 (pandaro): the T1 labs wait too in the opening while the team stalls
--(ManagementTM:OpeningPause), with no line t2 (ManagementTM writes openpause); the release after a hold for the level 2 has
--its line (order 82)
function LabsTM:hold(frame)
	local tactictm = self.ai.tactictm
	local t2 = tactictm:T1LabsHeld()
	self:holdLevel(frame, 1, t2 or self.ai.managementtm:OpeningPause() ~= nil, not (t2 or self.heldByT2))
	self.heldByT2 = t2
	self:holdLevel(frame, 2, tactictm:T2LabsHeld())
end

--the labs of the level (rec.holdLevel) wait if held, else go on (hold); quiet: no line t2
function LabsTM:holdLevel(frame, level, held, quiet)
	local HELD = self.HELD
	if not held and not HELD[level] then
		return
	end
	local labs = 0
	for _, rec in pairs(self.LABS) do
		if rec.ready and rec.holdLevel == level and (rec.held or false) ~= held then
			rec.held = held
			labs = labs + 1
			if not held then
				self.nextRetry = frame
			elseif not waits(rec) then
				rec.b:Wait()
			end
		end
	end
	if held ~= HELD[level] then
		local metal = self.ai.managementtm:Input("metalLevel")
		local text = held and string.format("level=%d labs=%d metal_level=%.2f", level, labs, metal)
			or string.format(
				"level=%d labs=%d metal_level=%.2f seconds=%d",
				level,
				labs,
				metal,
				(frame - self.HELD_FRAME[level]) / 30
			)
		HELD[level], self.HELD_FRAME[level] = held, frame
		if not quiet then
			self.ai.tactictm:t2Line(held and "hold" or "release", text)
		end
	end
end

--a lab never waits: a WAIT at the head of its queue (WAIT is a switch of the engine) is taken away with another. One
--that was lost is sent again the next time the lab is looked at
function LabsTM:unwait(rec)
	local COMMANDS = spGetFactoryCommands(rec.id, 1)
	local HEAD = COMMANDS and COMMANDS[1]
	if HEAD ~= nil and HEAD.id == CMD.WAIT then
		self.counts.waits = self.counts.waits + 1
		rec.b:Wait()
	end
end

--of a lab, the level of the labs that wait with it (hold): 1 of level 1, 2 of level 2 but of planes (order 72), else 0
function LabsTM:holdLevelOf(UNIT)
	if not TacticTM.IsAdvanced(UNIT) then
		return 1
	elseif (UNIT.techLevel or 1) < 3 and not Toolbox.MakesAir(UNIT, self.ai.armygm.UNITS) then
		return 2
	end
	return 0
end

-- what the behaviours of the labs say

function LabsTM:Add(behaviour) --a LabsB, made with its unit
	self.LABS[behaviour.id] = {
		b = behaviour,
		id = behaviour.id,
		UNIT = behaviour.UNIT,
		ready = false, --built
		held = false, --it waits for the advanced lab, or for the one of level 3 (hold)
		holdLevel = self:holdLevelOf(behaviour.UNIT), --the level of the labs that wait with it (hold)
		dead = false,
		nothing = false, --nothing was asked: it is expected to stop
		BATCHES = {}, --the batches in the lab, the oldest first
		orderFrame = -ORDER_GRACE, --when the last batch was ordered
		stallFrom = nil, --when a batch was ordered to a lab with none: until its first unit goes in
		started = false, --its first batch is in
		chosen = nil, --the purpose of the unit that Accept chose, for the batch asked next
		chosenDefId = nil,
		chosenCount = nil,
		chosenHunt = nil, --and the blob of the hunt it is for (order 84)
		sinceBuilder = 0, --the units it started since its last builder ordered (order 63, nextBatch)
		who = "lab:" .. behaviour.id, --for the lines of TacticTM
	}
end

function LabsTM:Ready(behaviour) --built: the first batch
	local rec = self.LABS[behaviour.id]
	if rec then
		rec.ready = true
		self.ai.managementtm:OpeningLab(rec)
		self:ask(rec)
	end
end

function LabsTM:Remove(behaviour) --dead: what was in its queue is gone
	local rec = self.LABS[behaviour.id]
	if rec then
		rec.dead = true
		self:clear(rec)
		self.LABS[rec.id] = nil
		self.ai.tactictm:Release(rec)
		self.ai.managementtm:LabGone(rec)
		self.UNREACHED[rec.id] = nil
	end
end

--an idle lab: why, for the line of LabsB (nil if it was expected). With a batch that should be there, the queue is lost
--and the lab asks again
function LabsTM:Idle(behaviour)
	local rec = self.LABS[behaviour.id]
	local counts = self.counts
	if not rec or not rec.ready then
		return nil
	end
	counts.idle = counts.idle + 1
	if rec.nothing then
		counts.expected = counts.expected + 1
		return nil
	elseif spGetGameFrame() - rec.orderFrame <= ORDER_GRACE then
		counts.inFlight = counts.inFlight + 1
		return "order on its way"
	end
	counts.lost = counts.lost + 1
	local reason = #rec.BATCHES > 0 and "queue lost" or "no batch"
	self:clear(rec)
	self:ask(rec)
	return reason
end

-- the batches

function LabsTM:clear(rec) --no batch in the lab
	local BATCHES = rec.BATCHES
	for n = #BATCHES, 1, -1 do
		local batch = BATCHES[n]
		self.QUEUED[batch.type] = self.QUEUED[batch.type] - (batch.size - batch.entered)
		self:queueScouts(batch.type, batch.defId, batch.entered - batch.size)
		BATCHES[n] = nil
		if batch.hunt then
			self:huntAccount(batch.hunt)
		end
	end
end

--order 84: the metal of the raiders of the team made for the blob id (batches of a hunt, huntLot), not out
--of a lab yet, to its account of the alliance (SignalsAM:SetOrdered): out, they are free units and go to the hunts
function LabsTM:huntAccount(id)
	local DEFS, metal = self.ai.armygm.DEFS, 0
	for _, rec in pairs(self.LABS) do
		for _, batch in ipairs(rec.BATCHES) do
			metal = metal + (batch.hunt == id and (batch.size - batch.out) * DEFS[batch.defId].metalCost or 0)
		end
	end
	self.ai.signalsam:SetOrdered(self.teamId, id, metal)
end

--the purpose of the next batch of the lab, nil if there is none to ask, and its size if it is given: of the advanced lab
--(TacticTM:T2Batch; order 60: its engineers, EngineerBatch), or of a lab of planes (AirBatch, order 77: what the air
--wants, else nothing), or of a T1 lab with an advanced lab of ours finished (T1Batch, order 60: no army), or a builder by
--the cadence, or the soldier before one of the first (BuilderBatch, orders 63, 89), else the intent that TacticTM picks
--for it
function LabsTM:nextBatch(rec)
	local tactictm = self.ai.tactictm
	local BATCH = tactictm:T2Batch(rec, self) or tactictm:EngineerBatch(rec, self)
	if BATCH then
		return BATCH.type, BATCH.size
	end
	local AIR = tactictm:AirBatch(rec, self)
	if AIR ~= nil then
		return AIR and AIR.type or nil, AIR and AIR.size or nil
	end
	local T1 = tactictm:T1Batch(rec, self)
	if T1 ~= nil then
		return T1 and T1.type or nil, T1 and T1.size or nil
	end
	local BUILDER = tactictm:BuilderBatch(rec, self)
	if BUILDER then
		if BUILDER.type == "builder" then --not the soldier before it
			rec.sinceBuilder = 0
		end
		return BUILDER.type, BUILDER.size
	end
	local INTENT = tactictm:Pick(rec, "batch", self, rec)
	return INTENT and INTENT.type, nil
end

--the lab takes a batch (an intent of TacticTM, or one of its batches) if it makes its purpose, and for the army and the
--scouts if Choose finds a unit (a lab without scouts makes them of its army): true if so. The choice is kept for
--the batch that is asked next. A lab of level 2 or more makes no scouts (order 34)
function LabsTM:Accept(INTENT, rec)
	local purpose = INTENT.type
	if purpose == "builder" and Toolbox.MakesAir(rec.UNIT, self.ai.armygm.UNITS) then
		return false --a lab of planes makes the army of the role of the air, its builders have no behaviour
	elseif purpose == "scout" and (rec.UNIT.techLevel or 1) >= 2 then
		return false
	elseif not COMPOSED[purpose] then
		return self:Builder(rec.UNIT.defId, purpose) ~= nil
	end
	local defId, count, hunt = self:Choose(rec, purpose)
	rec.chosen, rec.chosenDefId, rec.chosenCount, rec.chosenHunt = defId and purpose, defId, count, hunt
	return defId ~= nil
end

--the unit def ID of a batch of the purpose for the lab and its size; nil if there is none: the choice of Accept, else of
--Choose (Builder for a builder or a rez); and the blob of the hunt the batch is for (order 84), nil if none
function LabsTM:unitOf(rec, purpose)
	if not COMPOSED[purpose] then
		return self:Builder(rec.UNIT.defId, purpose)
	elseif rec.chosen == purpose then
		return rec.chosenDefId, rec.chosenCount, rec.chosenHunt
	end
	return self:Choose(rec, purpose)
end

--ask the next batch of the lab and order it; false, and the lab is expected to stop, if there is none
function LabsTM:ask(rec)
	rec.chosen = nil
	local typeName, size = self:nextBatch(rec)
	local defId, count, hunt = nil, nil, nil ---@type integer?, integer?, integer?
	if typeName then
		defId, count, hunt = self:unitOf(rec, typeName)
	end
	rec.chosen = nil
	size = size or count
	if not typeName or not defId or not size then
		if not rec.nothing then
			rec.nothing = true
			if DebugGM.LINES.lab then
				Spring.Echo(
					string.format(
						"[SGO lab] team=%d unit=%d name=%s frame=%d nothing to ask (wants %s)",
						self.teamId,
						rec.id,
						rec.UNIT.name,
						spGetGameFrame(),
						typeName or "-"
					)
				)
			end
		end
		return false
	end
	local frame = spGetGameFrame()
	rec.nothing = false
	if #rec.BATCHES == 0 then
		rec.stallFrom = frame
	end
	rec.BATCHES[#rec.BATCHES + 1] =
		{ lab = rec, type = typeName, defId = defId, size = size, entered = 0, out = 0, chained = false, hunt = hunt }
	if hunt then
		self:huntAccount(hunt)
	end
	self.QUEUED[typeName] = self.QUEUED[typeName] + size
	self:queueScouts(typeName, defId, size)
	self.ORDERED[typeName] = self.ORDERED[typeName] + 1
	rec.orderFrame = frame
	rec.b:Order(defId, size)
	return true
end

--the lot is the last one of the lab, and the unit in it that makes the next one due has been there
function LabsTM:due(batch)
	if batch.size == 1 then
		return batch.entered >= 1
	end
	return batch.out >= batch.size - 1
end

function LabsTM:chain(rec, batch)
	local BATCHES = rec.BATCHES
	if not batch.chained and BATCHES[#BATCHES] == batch and self:due(batch) then
		batch.chained = true
		self:ask(rec)
	end
end

-- the events: the units that go in the labs and come out, the ones that die

function LabsTM:UnitCreated(unit, unitDefId, teamId, builderId)
	if teamId ~= self.teamId then
		return
	end
	local unitID = unit:ID()
	local rec = builderId and self.LABS[builderId]
	local batch = rec and self:entering(rec)
	local purpose = self.ai.lotsgm:PurposeOf(unitDefId)
	if purpose == "army" and batch and batch.type == "scout" then
		purpose = "scout"
	end
	if purpose then
		self:count(unitID, unitDefId, purpose, 1)
	end
	if rec then --order 63: the units since its last builder
		rec.sinceBuilder = purpose == "builder" and 0 or rec.sinceBuilder + 1
	end
	if batch then
		self:entered(rec, batch, unitID)
	end
	self:tick()
end

function LabsTM:entering(rec) --the batch of a unit that the lab starts: the oldest that has units to come; nil if none
	for _, batch in ipairs(rec.BATCHES) do
		if batch.entered < batch.size then
			return batch
		end
	end
end

function LabsTM:entered(rec, batch, unitID) --the lab starts a unit of the batch
	batch.entered = batch.entered + 1
	self.QUEUED[batch.type] = self.QUEUED[batch.type] - 1
	self:queueScouts(batch.type, batch.defId, -1)
	self.MADE[unitID] = batch
	self:started(rec)
	self:chain(rec, batch)
end

function LabsTM:started(rec) --the first unit of a batch ordered to an empty lab: how long the lab was stopped
	if not rec.stallFrom then
		return
	end
	local frames, counts = spGetGameFrame() - rec.stallFrom, self.counts
	rec.stallFrom = nil
	if not rec.started then
		rec.started = true
		counts.first = counts.first + frames
		return
	end
	counts.stalls = counts.stalls + 1
	counts.stallFrames = counts.stallFrames + frames
	counts.stallMax = math.max(counts.stallMax, frames)
end

function LabsTM:UnitBuilt(unit)
	local unitID = unit:ID()
	local batch = self.MADE[unitID]
	if batch then
		self.MADE[unitID] = nil
		self.OUT[batch.type] = self.OUT[batch.type] + 1
		self:left(batch)
	end
	self:tick()
end

function LabsTM:UnitDead(unit)
	local unitID = unit:ID()
	local purpose = self.OF[unitID]
	if purpose then
		self:count(unitID, nil, purpose, -1)
	end
	local batch = self.MADE[unitID] --dead in a lab: it counts as out
	if batch then
		self.MADE[unitID] = nil
		self:left(batch)
	end
	if purpose then
		self:retry()
	end
	self:tick()
end

function LabsTM:left(batch) --a unit of the batch is out of the lab
	local rec = batch.lab
	batch.out = batch.out + 1
	if rec.dead then
		return
	end
	self:chain(rec, batch)
	if batch.out >= batch.size then
		local BATCHES = rec.BATCHES
		for n, other in ipairs(BATCHES) do
			if other == batch then
				table.remove(BATCHES, n)
				break
			end
		end
	end
	if batch.hunt then
		self:huntAccount(batch.hunt)
	end
end

function LabsTM:retry() --the labs that were to stop ask again
	for _, rec in pairs(self.LABS) do
		if rec.ready and rec.nothing then
			self:ask(rec)
		end
	end
end

-- the stats

function LabsTM:tick() --the lines [SGO labs] come with the events: none while nothing happens
	if DebugGM.LINES.labsStats then
		local frame = spGetGameFrame()
		if frame >= self.nextStats then
			self.nextStats = self.nextStats + Toolbox.MINUTE
			self:writeStats(frame)
		end
	end
end

function LabsTM:perType(VALUES) --"builder=1,rez=0,...", the purposes in order
	local parts = {}
	for _, purpose in ipairs(LotsGM.PURPOSES) do
		parts[#parts + 1] = purpose .. "=" .. (VALUES[purpose] or 0)
	end
	return table.concat(parts, ",")
end

--"army:armpw=0.41,armham=0.22,...": the part of the metal of the army alive or in a lab of every unit, the most first
function LabsTM:perArmyUnit()
	local parts, DEFS = {}, self.ai.armygm.DEFS
	for defId, metal in pairs(self.ARMY_METAL) do
		if metal > 0 and self.armyMetal > 0 then
			parts[#parts + 1] = { DEFS[defId].name, metal / self.armyMetal }
		end
	end
	table.sort(parts, function(a, b)
		return a[2] > b[2] or a[2] == b[2] and a[1] < b[1]
	end)
	for n, PART in ipairs(parts) do
		parts[n] = string.format("%s=%.2f", PART[1], PART[2])
	end
	return #parts > 0 and table.concat(parts, ",") or "none"
end

function LabsTM:perKind() --"bot1=3/12,...": builders alive or ordered over units that fight, of every kind of a lab
	local parts = {}
	for _, rec in pairs(self.LABS) do
		local kind = self:KindOf(rec)
		if kind then
			parts[#parts + 1] = string.format("%s=%d/%d", kind, self:Builders(kind), self:Fighters(kind))
		end
	end
	table.sort(parts)
	return #parts > 0 and table.concat(parts, ",") or "none"
end

function LabsTM:writeStats(frame)
	local labs, counts = 0, self.counts
	for _, rec in pairs(self.LABS) do
		labs = labs + (rec.ready and 1 or 0)
	end
	Spring.Echo(
		string.format(
			"[SGO labs] team=%d frame=%d labs=%d asked=%s out=%s alive=%s first=%d stalls=%d stall_frames=%d"
				.. " stall_max=%d idle=%d expected=%d in_flight=%d lost=%d waits=%d kinds=%s metal=%s army_metal=%s",
			self.teamId,
			frame,
			labs,
			self:perType(self.ORDERED),
			self:perType(self.OUT),
			self:perType(self.COUNT),
			counts.first,
			counts.stalls,
			counts.stallFrames,
			counts.stallMax,
			counts.idle,
			counts.expected,
			counts.inFlight,
			counts.lost,
			counts.waits,
			self:perKind(),
			self:perType(self.METAL),
			self:perArmyUnit()
		)
	)
end

shard_include("labs_composition")
