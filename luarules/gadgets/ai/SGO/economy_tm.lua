--how the economy of the team goes: now (a short average of what the engine says every second), the history (one entry
--for every sample of the statistics of the engine, with the average level of the storage, that the engine does not
--keep) and the trends (the slope of the history over a few windows); and from them what the economy needs, that the
--builders do
EconomyTM = class(Module)

local SHORT_SECONDS = 15 --the readings of the short average: the last seconds of game
local TREND_MINUTES = { 1, 5, 10, 0 } ---@type integer[] the windows of the trends, in minutes of game; 0 the whole game
local ENERGY_SHORT = 0.25 --part of the storage under which the average level of the energy is short
--the needs, TEMPORARY until TacticTM weighs them: the priority of each (the highest first) and how many of its buildings
--may be under way at once (none: no limit). energy: short (EnergyShort), for the buildpower (the metal is there, the
--energy is not), and always a little to grow
---@type table<string, {priority: number, pending: integer?}>
local NEEDS = {
	energyShort = { priority = 90, pending = 2 },
	mex = { priority = 80 },
	storage = { priority = 70, pending = 1 },
	buildpower = { priority = 60, pending = 1 },
	energyBuildpower = { priority = 60, pending = 1 },
	energyGrow = { priority = 10, pending = 1 },
}
local STORAGE_INCOME = 250 --energy a second of income over which the first energy storage is due
local STORAGES = 1 --energy storages at most, for now
local BUILDPOWER_METAL = 0.1 --part of the metal storage over which the average level asks for more buildpower
local BUILDPOWER_RATIO = 1.1 --and metal produced over spent in the last BUILDPOWER_MINUTES of the history over which
local BUILDPOWER_MINUTES = 1
local BUILDPOWER_ENERGY = 0.5 --and part of the energy storage over which the average level is enough for it
--which energy: FIRST_SOLARS solars, then wind generators if the average wind of the map is over WIND_AVERAGE, else
--solars; wind generators from the start over WIND_EARLY. Tidal generators in the water, for a builder that makes them, if
--the tides of the map (Game.tidal) are TIDAL_LEAST or more
local WIND_AVERAGE = 7.5
local WIND_EARLY = 12
local FIRST_SOLARS = 2
local TIDAL_LEAST = 15
local STATS_TREND = "income" --the field whose trends the line of STATS writes, with the level's
--a line "[SGO economy]" for every entry of the history, with the short average, the trends, the needs and the need of
--each builder: set it to true, the lines are in infolog.txt
local STATS = false ---@type boolean

local RESOURCES = { "metal", "energy" } ---@type ResourceName[]
--what GetTeamResources gives that the short average keeps
local NOW_FIELDS = { "level", "pull", "income", "expense", "excess" } ---@type string[]
--the fields of an entry of the history, and the ones of a sample of the engine they come from (after the resource)
local HISTORY_FIELDS = { "income", "expense", "excess", "sent", "received" } ---@type string[]
local SAMPLE_FIELDS = { income = "Produced", expense = "Used", excess = "Excess", sent = "Sent", received = "Received" }
local TREND_FIELDS = { "income", "expense", "excess", "level" } ---@type string[]
local SECOND = 30 --frames: the engine sums income, expense, pull and excess over this, then starts again
local MINUTE = 1800 --frames
local NEED_KINDS = { "energyShort", "mex", "storage", "buildpower", "energyBuildpower", "energyGrow" } ---@type string[]
--need -> what the builders build for it: energy is the solar or the wind generator (EnergyKind)
local NEED_JOBS = {
	energyShort = "energy",
	mex = "mex",
	storage = "storage",
	buildpower = "buildpower",
	energyBuildpower = "energy",
	energyGrow = "energy",
}

local spGetGameFrame = Spring.GetGameFrame
local spGetTeamResources = Spring.GetTeamResources
local spGetTeamStatsHistory = Spring.GetTeamStatsHistory
local spGetTeamStartPosition = Spring.GetTeamStartPosition

function EconomyTM:Name()
	return "EconomyTM"
end

function EconomyTM:internalName()
	return "economytm"
end

function EconomyTM:Scope()
	return "team"
end

function EconomyTM:Init()
	self.DebugEnabled = false ---@type boolean
	self:EchoDebug("EconomyTM START")
	self.teamId = self.ai.id ---@type integer
	self.second = -1 ---@type integer the second of game of the last reading
	self.slots = SHORT_SECONDS + 1 --the readings kept: one more than the window, which may hold its two ends
	self.slot = 0 ---@type integer the place of the last reading
	self.FRAMES = {} ---@type number[] slot -> the frame of its reading, -math.huge none
	self.READINGS = {} ---@type table<string, table<string, number[]>> resource -> field -> slot -> value
	self.NOW = {} ---@type table<string, table<string, number>> resource -> field -> its short average, and more
	self.PERIOD = {} ---@type table<string, {sum: number, count: integer}> resource -> the levels read since the sample
	self.TRENDS = {} ---@type table<string, table<string, number[]>> resource -> field -> window -> slope, a minute
	self.WINDOW_OF = {} ---@type table<integer, integer> minutes -> the window
	for slot = 1, self.slots do
		self.FRAMES[slot] = -math.huge
	end
	for _, resource in ipairs(RESOURCES) do
		self:initResource(resource)
	end
	for w, minutes in ipairs(TREND_MINUTES) do
		self.WINDOW_OF[minutes] = w
	end
	self.HISTORY = {} ---@type table[] the entries, the oldest first: frame, seconds, metal and energy (field -> value)
	self.read = 0 ---@type integer the samples of the engine read
	self.LAST = nil ---@type table? the totals of the last sample read: a sample of the engine
	self.readings = 0 ---@type integer
	--the needs: a record for every kind, the ones that are due in NEED_LIST, the highest priority first
	self.NEED_OF = {} ---@type table<string, table>
	self.NEED_LIST = {} ---@type table[]
	for _, kind in ipairs(NEED_KINDS) do
		local NEED = NEEDS[kind]
		self.NEED_OF[kind] = { kind = kind, job = NEED_JOBS[kind], priority = NEED.priority, pending = NEED.pending }
	end
	self.needCount = 0 ---@type integer
	self.needsMade = false ---@type boolean
	self.SPOTS = {} ---@type integer[] what BuildingsTM:Spots gives
	self.wind = VFS.Include("common/wind_functions.lua").getAverageWind() ---@type number
	self.tidal = Game.tidal or 0 ---@type number
	self:EchoDebug("EconomyTM STOP")
end

function EconomyTM:initResource(resource)
	local READINGS, NOW, TRENDS = {}, { storage = 0, levelMin = 0, levelMax = 0 }, {}
	for _, field in ipairs(NOW_FIELDS) do
		READINGS[field], NOW[field] = {}, 0
		for slot = 1, self.slots do
			READINGS[field][slot] = 0
		end
	end
	for _, field in ipairs(TREND_FIELDS) do
		TRENDS[field] = {}
		for w = 1, #TREND_MINUTES do
			TRENDS[field][w] = 0
		end
	end
	self.READINGS[resource], self.NOW[resource], self.TRENDS[resource] = READINGS, NOW, TRENDS
	self.PERIOD[resource] = { sum = 0, count = 0 }
end

-- what the others ask

--the short average of a field of GetTeamResources (level, pull, income, expense, excess), or storage (the last read),
--levelMin and levelMax (of the readings of the average); 0 before the first reading
function EconomyTM:Now(resource, field)
	return self.NOW[resource][field]
end

function EconomyTM:History() --the entries, the oldest first: do not change them
	return self.HISTORY
end

--the slope of a field of the history (income, expense, excess, level) over the last minutes (one of TREND_MINUTES, 0
--the whole game): how much it grows in a minute; 0 with fewer than two entries
function EconomyTM:Trend(resource, field, minutes)
	return self.TRENDS[resource][field][self.WINDOW_OF[minutes]]
end

function EconomyTM:EnergyShort() --the average level of the energy is under ENERGY_SHORT of the storage
	local NOW = self.NOW.energy
	return self.readings > 0 and NOW.level < ENERGY_SHORT * NOW.storage
end

function EconomyTM:Idle() --the builders of the team without a job
	return self.ai.builderstm:Waiting()
end

--what makes the energy of the team on land now: solar or wind (FIRST_SOLARS, WIND_AVERAGE, WIND_EARLY)
function EconomyTM:EnergyKind()
	if self.wind > WIND_EARLY then
		return "wind"
	elseif self.wind <= WIND_AVERAGE then
		return "solar"
	end
	local solar = self:defOf("solar")
	return (solar and self.ai.buildingstm:CountOf(solar) or 0) < FIRST_SOLARS and "solar" or "wind"
end

function EconomyTM:Tidal() --the tides are enough for tidal generators, where the water is
	return self.tidal >= TIDAL_LEAST
end

--the needs of the economy now, the highest priority first, and how many: records with kind, job (what builds it:
--mex, energy, storage, buildpower), priority and pending (how many of its buildings may be under way, nil no limit). Do
--not change them
function EconomyTM:Needs()
	if not self.needsMade then
		self:needs()
	end
	return self.NEED_LIST, self.needCount
end

--metal produced over spent in the entries of the history of the last minutes; nil without entries, huge with nothing
--spent
function EconomyTM:MetalRatio(minutes)
	local HISTORY = self.HISTORY
	local last = #HISTORY
	if last == 0 then
		return nil
	end
	local from = (HISTORY[last] --[[@as table]]).frame - minutes * MINUTE
	local produced, spent = 0, 0 ---@type number, number
	for n = last, 1, -1 do
		local ENTRY = HISTORY[n] --[[@as table]]
		if ENTRY.frame <= from then
			break
		end
		produced, spent = produced + ENTRY.metal.income * ENTRY.seconds, spent + ENTRY.metal.expense * ENTRY.seconds
	end
	if spent <= 0 then
		return produced > 0 and math.huge or 0
	end
	return produced / spent
end

-- the turn

function EconomyTM:Update()
	local frame = spGetGameFrame()
	self:readHistory()
	local second = math.floor(frame / SECOND)
	if second ~= self.second then
		self.second = second
		self:readNow(frame)
		self:needs()
	end
end

function EconomyTM:readNow(frame)
	local slot = self.slot % self.slots + 1
	self.slot, self.FRAMES[slot] = slot, frame
	self.readings = self.readings + 1
	for _, resource in ipairs(RESOURCES) do
		local level, storage, pull, income, expense, _, _, _, excess = spGetTeamResources(self.teamId, resource)
		local READINGS = self.READINGS[resource]
		READINGS.level[slot], READINGS.pull[slot], READINGS.income[slot] = level or 0, pull or 0, income or 0
		READINGS.expense[slot], READINGS.excess[slot] = expense or 0, excess or 0
		self.NOW[resource].storage = storage or 0
		local PERIOD = self.PERIOD[resource]
		PERIOD.sum, PERIOD.count = PERIOD.sum + (level or 0), PERIOD.count + 1
		self:average(resource, frame)
	end
end

function EconomyTM:average(resource, frame) --NOW of the resource: the readings of the last SHORT_SECONDS
	local READINGS, NOW, FRAMES = self.READINGS[resource], self.NOW[resource], self.FRAMES
	local from = frame - SHORT_SECONDS * SECOND
	local count, levelMin, levelMax = 0, math.huge, -math.huge
	for _, field in ipairs(NOW_FIELDS) do
		NOW[field] = 0
	end
	for slot = 1, self.slots do
		if FRAMES[slot] > from then
			count = count + 1
			for _, field in ipairs(NOW_FIELDS) do
				NOW[field] = NOW[field] + READINGS[field][slot] --[[@as number]]
			end
			local level = READINGS.level[slot] --[[@as number]]
			levelMin, levelMax = math.min(levelMin, level), math.max(levelMax, level)
		end
	end
	for _, field in ipairs(NOW_FIELDS) do
		NOW[field] = NOW[field] / count
	end
	NOW.levelMin, NOW.levelMax = levelMin, levelMax
end

-- the needs

--TEMPORARY, until TacticTM: the rules of the user. Extractors while there are free spots that a builder reaches without
--threat; energy when it is short, and always a little; the first energy storage over STORAGE_INCOME; more buildpower when
--the metal is there and spent too slowly, if the energy is enough for it, else energy
function EconomyTM:needs()
	self.needsMade = true
	self.needCount = 0
	local LIST = self.NEED_LIST
	for n = #LIST, 1, -1 do
		LIST[n] = nil
	end
	local metal, energy = self.NOW.metal, self.NOW.energy
	local short = self:EnergyShort()
	if short then
		self:addNeed("energyShort")
	end
	if self:freeSpots() then
		self:addNeed("mex")
	end
	local storage = self:defOf("storage")
	if energy.income > STORAGE_INCOME and storage and self.ai.buildingstm:CountOf(storage) < STORAGES then
		self:addNeed("storage")
	end
	local ratio = self:MetalRatio(BUILDPOWER_MINUTES)
	if metal.level > BUILDPOWER_METAL * metal.storage and ratio and ratio > BUILDPOWER_RATIO then
		if energy.level > BUILDPOWER_ENERGY * energy.storage then
			self:addNeed("buildpower")
		elseif not short then
			self:addNeed("energyBuildpower")
		end
	end
	if not short then
		self:addNeed("energyGrow")
	end
end

function EconomyTM:addNeed(kind) --in NEED_LIST by priority; of two as high, the first added first
	local LIST, NEED = self.NEED_LIST, self.NEED_OF[kind]
	local n = self.needCount + 1
	while
		n > 1 and (LIST[n - 1] --[[@as table]]).priority < NEED.priority
	do
		LIST[n] = LIST[n - 1]
		n = n - 1
	end
	LIST[n] = NEED
	self.needCount = self.needCount + 1
end

function EconomyTM:defOf(kind) --the unit def ID of a building of FactionLists for the team, nil before its side is known
	local DEFS = self.ai.builderstm.DEFS
	return DEFS and DEFS[kind]
end

--a spot free for the T1 builder of the team at the start: free, reached, without threat (BuildingsTM:Spots)
function EconomyTM:freeSpots()
	local builderstm = self.ai.builderstm
	local FACTION = builderstm.FACTION
	local x, _, z = spGetTeamStartPosition(self.teamId)
	if not FACTION or not x then
		return false
	end
	local UNIT = self.ai.armygm.UNITS[FACTION.builder]
	return UNIT ~= nil and self.ai.buildingstm:Spots(UNIT, x, z, self.SPOTS) > 0
end

-- the history

--the samples of the engine not read yet, all of them: the last one is still summing (its frame is now), the others are
--done. An entry for each, after the first one ever read
function EconomyTM:readHistory()
	local count = spGetTeamStatsHistory(self.teamId) --[[@as integer?]]
	local done = (count or 0) - 1
	if done <= self.read then
		return
	end
	local SAMPLES = spGetTeamStatsHistory(self.teamId, self.read + 1, done) or {}
	local levelled = false
	for _, SAMPLE in ipairs(SAMPLES) do
		if self.LAST and SAMPLE.frame > self.LAST.frame then
			--the levels read since the last entry are of the oldest new one: a later one had no turn of ours
			self:addEntry(self.LAST, SAMPLE, not levelled)
			levelled = true
		end
		self.LAST = SAMPLE
	end
	self.read = done
	if levelled then
		self:trends()
		if STATS then
			self:writeStats()
		end
	end
end

function EconomyTM:addEntry(FROM, TO, levelled) --the values a second between two samples, and the level read meanwhile
	local seconds = (TO.frame - FROM.frame) / SECOND
	local ENTRY = { frame = TO.frame, seconds = seconds }
	for _, resource in ipairs(RESOURCES) do
		local VALUES = {}
		for _, field in ipairs(HISTORY_FIELDS) do
			local key = resource .. SAMPLE_FIELDS[field]
			VALUES[field] = ((TO[key] or 0) - (FROM[key] or 0)) / seconds
		end
		local PERIOD = self.PERIOD[resource]
		if levelled and PERIOD.count > 0 then
			VALUES.level = PERIOD.sum / PERIOD.count
		end
		PERIOD.sum, PERIOD.count = 0, 0
		ENTRY[resource] = VALUES
	end
	self.HISTORY[#self.HISTORY + 1] = ENTRY
end

-- the trends

function EconomyTM:trends()
	for _, resource in ipairs(RESOURCES) do
		for _, field in ipairs(TREND_FIELDS) do
			local SLOPES = self.TRENDS[resource][field]
			for w, minutes in ipairs(TREND_MINUTES) do
				SLOPES[w] = self:slope(resource, field, minutes)
			end
		end
	end
end

--least squares over the entries of the last minutes (0 all) that have the field, x in minutes: the slope, 0 with fewer
--than two. Around the means: the numbers of the engine are single precision
function EconomyTM:slope(resource, field, minutes)
	local HISTORY = self.HISTORY
	local last = HISTORY[#HISTORY].frame
	local from = minutes > 0 and last - minutes * MINUTE or -math.huge
	local count, sumX, sumY = 0, 0, 0 ---@type integer, number, number
	local first = #HISTORY
	while
		first > 1 and (HISTORY[first - 1] --[[@as table]]).frame > from
	do
		first = first - 1
	end
	for n = first, #HISTORY do
		local value = HISTORY[n][resource][field]
		if value then
			count, sumX, sumY = count + 1, sumX + HISTORY[n].frame / MINUTE, sumY + value
		end
	end
	if count < 2 then
		return 0
	end
	local meanX, meanY = sumX / count, sumY / count
	local over, under = 0, 0 ---@type number, number
	for n = first, #HISTORY do
		local value = HISTORY[n][resource][field]
		if value then
			local dx = HISTORY[n].frame / MINUTE - meanX
			over, under = over + dx * (value - meanY), under + dx * dx
		end
	end
	return under > 0 and over / under or 0
end

-- the stats

function EconomyTM:resourceStats(ENTRY, resource) --"metal=income:.. expense:.. excess:.. level:.. now=.. trends"
	local VALUES, NOW = ENTRY[resource], self.NOW[resource]
	local parts = {}
	for _, minutes in ipairs(TREND_MINUTES) do
		parts[#parts + 1] = string.format(
			"%d:%+.2f/%+.1f",
			minutes,
			self:Trend(resource, STATS_TREND, minutes),
			self:Trend(resource, "level", minutes)
		)
	end
	return string.format(
		"%s=income:%.1f expense:%.1f excess:%.1f level:%s now=level:%.0f(%.0f-%.0f)/%.0f income:%.1f expense:%.1f"
			.. " pull:%.1f excess:%.1f trend(%s/level)=%s",
		resource,
		VALUES.income,
		VALUES.expense,
		VALUES.excess,
		VALUES.level and string.format("%.0f", VALUES.level) or "-",
		NOW.level,
		NOW.levelMin,
		NOW.levelMax,
		NOW.storage,
		NOW.income,
		NOW.expense,
		NOW.pull,
		NOW.excess,
		STATS_TREND,
		table.concat(parts, ",")
	)
end

--"needs=energyShort:90,mex:80 ratio=1.25 builders=12:mex,13:help"; ratio=inf with metal made and none spent
function EconomyTM:needStats()
	local LIST, count = self:Needs()
	local parts = {}
	for n = 1, count do
		local NEED = LIST[n] --[[@as table]]
		parts[n] = NEED.kind .. ":" .. NEED.priority
	end
	local ratio = self:MetalRatio(BUILDPOWER_MINUTES)
	return string.format(
		"energy_kind=%s needs=%s ratio=%s builders=%s",
		self:EnergyKind(),
		count > 0 and table.concat(parts, ",") or "none",
		ratio == math.huge and "inf" or ratio and string.format("%.2f", ratio) or "-", --format refuses the infinite
		self.ai.builderstm:NeedStats()
	)
end

function EconomyTM:writeStats()
	local ENTRY = self.HISTORY[#self.HISTORY]
	Spring.Echo(
		string.format(
			"[SGO economy] team=%d frame=%d entries=%d seconds=%.0f idle=%d %s %s %s",
			self.teamId,
			ENTRY.frame,
			#self.HISTORY,
			ENTRY.seconds,
			self:Idle(),
			self:needStats(),
			self:resourceStats(ENTRY, "metal"),
			self:resourceStats(ENTRY, "energy")
		)
	)
end
