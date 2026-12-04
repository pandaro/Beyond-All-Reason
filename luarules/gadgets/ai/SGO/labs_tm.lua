--what the labs of the team make: in batches (units of one type, ordered together). The next batch is asked when the
--second last unit of the batch comes out, so that a lab does not stop; a batch of one when its unit goes in. All from
--events: the units that go in and come out of the labs, the units that die, the labs themselves (LabsB)
LabsTM = class(Module)

--the units of a batch of each type (scout and antiair are to be tried)
local BATCH = { builder = 1, rez = 1, scout = 5, light = 5, medium = 3, heavy = 1, antiair = 3 } ---@type table<string, integer>
--TEMPORARY, until TacticTM (with EconomyTM) says what to make and whether to spend: the units of each type that the
--team wants at the start (MoreBuilders raises the builders). A type that is not here is not asked
local WANTS = { builder = 10 } ---@type table<string, integer>
local PICK_RICH = 0.5 --TEMPORARY, see pick: part of the metal storage over which the team is rich
--TEMPORARY, until TacticTM (50% economy, 50% army): once the builders are there, and while the team is rich, the lots of
--units that fight, in a cycle, so that there are units to command. A type that the lab does not make is skipped
local COMBAT = { "light", "medium", "light", "medium", "light", "scout" } ---@type string[]
local FIGHTING = { "scout", "light", "medium", "heavy", "antiair" } ---@type string[] the types that count as fighting
local COMBAT_AFTER = 4 --builders alive from which the lots that fight take turns with the ones of the types wanted
local COMBAT_METAL = 0.2 --part of the metal storage over which the lots that fight are asked
local COMBAT_MOST = 60 --units that fight, alive or in a lab, over which none is asked
local RETRY_FRAMES = 300 --frames between two times that the labs that had nothing to ask try again
local ORDER_GRACE = 30 --frames for an order to reach a lab: an idle lab sooner than this is the one before the order
local STATS_FRAMES = 1800 --frames between two lines of STATS
--a line "[SGO labs]" every STATS_FRAMES with what the labs of the team did: set it to true, the lines are in
--infolog.txt. They come with the events, so there is none while nothing happens
local STATS = false ---@type boolean

local spGetGameFrame = Spring.GetGameFrame
local spGetTeamResources = Spring.GetTeamResources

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
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("LabsTM START")
	self.teamId = self.ai.id ---@type integer
	self.LABS = {} ---@type table<integer, table?> lab unit ID -> its record
	self.OF = {} ---@type table<integer, string?> unit ID -> its type, of the units of the team that have one
	self.MADE = {} ---@type table<integer, table?> unit ID -> its batch, of the units in a lab
	self.COUNT = {} ---@type table<string, number> the units of each type, alive or in a lab
	self.QUEUED = {} ---@type table<string, number> the units of each type ordered, not in a lab yet
	self.WANTS = {} ---@type table<string, integer> the units of each type that the team wants now
	for typeName, count in pairs(WANTS) do
		self.WANTS[typeName] = count
	end
	--for STATS: what the labs did
	self.ORDERED = {} ---@type table<string, number> batches asked
	self.OUT = {} ---@type table<string, number> units that came out
	self.nextStats = STATS_FRAMES ---@type integer
	self.nextRetry = RETRY_FRAMES ---@type integer
	self.combatAt = 0 ---@type integer the place in COMBAT of the last lot
	self.wantedLast = false ---@type boolean the last lot was of a type wanted: the next one fights, if it may
	---@type table<string, number>
	self.counts =
		{ idle = 0, expected = 0, inFlight = 0, lost = 0, first = 0, stalls = 0, stallFrames = 0, stallMax = 0 }
	for _, TYPE in ipairs(LotsGM.TYPES) do
		self.COUNT[TYPE.name], self.QUEUED[TYPE.name] = 0, 0
		self.ORDERED[TYPE.name], self.OUT[TYPE.name] = 0, 0
	end
	self:seed()
	self:EchoDebug("LabsTM STOP")
end

function LabsTM:seed() --the units of the team that are there when the AI starts
	local lotsgm = self.ai.lotsgm
	for _, unitID in ipairs(Spring.GetTeamUnits(self.teamId) or {}) do
		local typeName = lotsgm:TypeOf(Spring.GetUnitDefID(unitID))
		if typeName then
			self.OF[unitID] = typeName
			self.COUNT[typeName] = self.COUNT[typeName] + 1
		end
	end
end

function LabsTM:Alive(typeName) --the units of the type, alive or in a lab
	return self.COUNT[typeName] or 0
end

--one builder more wanted, up to most, when the ones wanted are all there (alive or in a lab): true if so. The labs that
--had nothing to ask ask again
function LabsTM:MoreBuilders(most)
	local wants = self.WANTS.builder or 0
	if wants >= most or self.COUNT.builder < wants then
		return false
	end
	self.WANTS.builder = wants + 1
	self:retry()
	return true
end

--the labs that had nothing to ask try again now and then: the team may be rich by now
function LabsTM:Update()
	local frame = spGetGameFrame()
	if frame >= self.nextRetry then
		self.nextRetry = frame + RETRY_FRAMES
		self:retry()
	end
end

-- what the behaviours of the labs say

function LabsTM:Add(behaviour) --a LabsB, made with its unit
	self.LABS[behaviour.id] = {
		b = behaviour,
		id = behaviour.id,
		UNIT = behaviour.UNIT,
		ready = false, --built
		dead = false,
		nothing = false, --nothing was asked: it is expected to stop
		BATCHES = {}, --the batches in the lab, the oldest first
		orderFrame = -ORDER_GRACE, --when the last batch was ordered
		stallFrom = nil, --when a batch was ordered to a lab with none: until its first unit goes in
		started = false, --its first batch is in
	}
end

function LabsTM:Ready(behaviour) --built: the first batch
	local rec = self.LABS[behaviour.id]
	if rec then
		rec.ready = true
		self:ask(rec)
	end
end

function LabsTM:Remove(behaviour) --dead: what was in its queue is gone
	local rec = self.LABS[behaviour.id]
	if rec then
		rec.dead = true
		self:clear(rec)
		self.LABS[rec.id] = nil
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
		BATCHES[n] = nil
	end
end

--TEMPORARY, until TacticTM: the type of the next batch of the lab, nil if there is none to ask. The only function that
--TacticTM replaces. Builders until the team has the ones it wants (the ones asked count)
function LabsTM:nextBatch(rec)
	local wanted = nil ---@type string?
	for _, TYPE in ipairs(LotsGM.TYPES) do
		local typeName = TYPE.name
		if self.COUNT[typeName] + self.QUEUED[typeName] < (self.WANTS[typeName] or 0) then
			wanted = typeName
			break
		end
	end
	if wanted and not (self.wantedLast and self.COUNT.builder >= COMBAT_AFTER) then
		self.wantedLast = true
		return wanted
	end
	local combat = self:nextCombat(rec)
	if combat then
		self.wantedLast = false
		return combat
	end
	return wanted
end

--TEMPORARY: the next type of COMBAT that the lab makes, if the team is rich and has fewer units that fight than the most
function LabsTM:nextCombat(rec)
	local metal, storage = spGetTeamResources(self.teamId, "metal")
	if metal <= COMBAT_METAL * storage then
		return nil
	end
	local fighting = 0 ---@type number
	for _, typeName in ipairs(FIGHTING) do
		fighting = fighting + self.COUNT[typeName]
	end
	if fighting >= COMBAT_MOST then
		return nil
	end
	for _ = 1, #COMBAT do
		self.combatAt = self.combatAt % #COMBAT + 1
		local typeName = COMBAT[self.combatAt]
		local CANDIDATES = self.ai.lotsgm:Candidates(rec.UNIT.defId, typeName)
		if CANDIDATES and #CANDIDATES > 0 then
			return typeName
		end
	end
	return nil
end

--TEMPORARY, until the ideas for the choice of a unit (not hp, speed, range or damage): of what the lab builds of the type,
--the most expensive if the team has metal over PICK_RICH of its storage, else the cheapest. The unit def ID, nil if the
--lab builds none of the type
function LabsTM:pick(rec, typeName)
	local CANDIDATES = self.ai.lotsgm:Candidates(rec.UNIT.defId, typeName)
	if not CANDIDATES or #CANDIDATES == 0 then
		return nil
	end
	local metal, storage = spGetTeamResources(self.teamId, "metal")
	if metal > PICK_RICH * storage then
		return CANDIDATES[#CANDIDATES]
	end
	return CANDIDATES[1]
end

--ask the next batch of the lab and order it; false, and the lab is expected to stop, if there is none
function LabsTM:ask(rec)
	local typeName = self:nextBatch(rec)
	local defId = typeName and self:pick(rec, typeName)
	local size = typeName and BATCH[typeName]
	if not typeName or not defId or not size then
		if not rec.nothing then
			rec.nothing = true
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
		return false
	end
	local frame = spGetGameFrame()
	rec.nothing = false
	if #rec.BATCHES == 0 then
		rec.stallFrom = frame
	end
	rec.BATCHES[#rec.BATCHES + 1] =
		{ lab = rec, type = typeName, defId = defId, size = size, entered = 0, out = 0, chained = false }
	self.QUEUED[typeName] = self.QUEUED[typeName] + size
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
	local typeName = self.ai.lotsgm:TypeOf(unitDefId)
	if typeName then
		self.OF[unitID] = typeName
		self.COUNT[typeName] = self.COUNT[typeName] + 1
	end
	local rec = builderId and self.LABS[builderId]
	if rec then
		self:entered(rec, unitID)
	end
	self:tick()
end

function LabsTM:entered(rec, unitID) --the lab starts a unit: of the oldest batch that has units to come
	for _, batch in ipairs(rec.BATCHES) do
		if batch.entered < batch.size then
			batch.entered = batch.entered + 1
			self.QUEUED[batch.type] = self.QUEUED[batch.type] - 1
			self.MADE[unitID] = batch
			self:started(rec)
			self:chain(rec, batch)
			return
		end
	end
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
	local typeName = self.OF[unitID]
	if typeName then
		self.OF[unitID] = nil
		self.COUNT[typeName] = self.COUNT[typeName] - 1
	end
	local batch = self.MADE[unitID] --dead in a lab: it counts as out
	if batch then
		self.MADE[unitID] = nil
		self:left(batch)
	end
	if typeName then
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
end

function LabsTM:retry() --a unit of the team died: the labs that were to stop ask again
	for _, rec in pairs(self.LABS) do
		if rec.ready and rec.nothing then
			self:ask(rec)
		end
	end
end

-- the stats

function LabsTM:tick()
	if STATS then
		local frame = spGetGameFrame()
		if frame >= self.nextStats then
			self.nextStats = self.nextStats + STATS_FRAMES
			self:writeStats(frame)
		end
	end
end

function LabsTM:perType(VALUES) --"builder=1 rez=0 ...", the types in order
	local parts = {}
	for _, TYPE in ipairs(LotsGM.TYPES) do
		parts[#parts + 1] = TYPE.name .. "=" .. (VALUES[TYPE.name] or 0)
	end
	return table.concat(parts, ",")
end

function LabsTM:writeStats(frame)
	local labs, counts = 0, self.counts
	for _, rec in pairs(self.LABS) do
		labs = labs + (rec.ready and 1 or 0)
	end
	Spring.Echo(
		string.format(
			"[SGO labs] team=%d frame=%d labs=%d wants=%s asked=%s out=%s alive=%s first=%d stalls=%d stall_frames=%d"
				.. " stall_max=%d idle=%d expected=%d in_flight=%d lost=%d",
			self.teamId,
			frame,
			labs,
			self:perType(self.WANTS),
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
			counts.lost
		)
	)
end
