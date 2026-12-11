Schedule = {} --the calendar of the modules of SGO: which method of which module runs in which frame; out of the three
--roles, as Toolbox and Utility

--SGO does not use the turns of the scheduler of the framework (its MScheduler is empty): every module gets Update in
--every frame. Install gives to each module of the table of the periods (SGO.SCHEDULE, ai.lua) an Update that runs each
--of its entries in the frames of the entry and leaves at once in the others. An entry is the module, the method to run
--and the period in frames; a module can have more entries. An entry runs whole in the frame where
--(frame + phase) % period == 0: the calendar measures no time and moves nothing.
--
--The phases of a period are given 0, -1, -2... to the entries of that period in the order they first come: the objects
--in the order of the loader (the ally team, then the teams by number), and in an object its entries in the order of the
--table. So the k-th entry of a period runs in the frames k, k + period...: two entries of a period, of one object or of
--two teams, never fall in the same frame while they are no more than the period.
--
--With measure on, one line a minute "[SGO schedule]": the most turns run in a frame, and the most milliseconds of the
--turns in a frame, of all the objects of SGO of this client; the turns and the milliseconds of the minute

--A module that splits its work in steps (a layer, a team, a nucleus a step) does a step every STEP frames, whatever
--the period of its turns: a turn does the steps owed since the last one, none or more. STEP is the turn of the 8v8 when
--the turns went one module a frame (9 modules of the ally team and 6 of every team, 8 teams), so the 8v8 keeps its pace
Schedule.STEP = 57 --frames
local MAX_STEPS = 20 --steps at most in a turn: after a long stop the clock starts again from the frame

--the steps owed at frame to the clock in the field key of object, a step every `every` frames (STEP if nil): the
--frames since the frame the clock reached, the rest kept for the next turn. The first turn owes one step
function Schedule.Steps(object, key, frame, every)
	every = every or Schedule.STEP
	local reached = object[key]
	if reached == nil then
		object[key] = frame
		return 1
	end
	local steps = math.floor((frame - reached) / every)
	if steps <= 0 then
		return 0
	elseif steps > MAX_STEPS then
		object[key] = frame
		return MAX_STEPS
	end
	object[key] = reached + steps * every
	return steps
end

Schedule.installed = false ---@type boolean
local MIN_PERIOD = 15 --frames: no entry runs more often
local LINE_FRAMES = 1800 --a line every minute

local spEcho = Spring.Echo
local stringFormat = string.format

local ENV = getfenv(1)

local PHASES = setmetatable({}, { __mode = "k" }) ---@type table<table, integer[]> object -> phase of each of its entries
local NEXT = {} ---@type table<integer, integer> period -> the entries of the period that have a phase

local measure = false
local now, diff ---@type function, function
--the frame whose turns are being counted, its turns and ms; the most of the closed frames, and their sums
local frameNow, turnsNow, msNow = -1, 0, 0
local turnsMax, msMax, turnsSum, msSum = 0, 0, 0, 0
local lineFrame = LINE_FRAMES

local function phasesOf(object, ENTRIES) --the phases of the entries of the object, given at its first Update
	local phases = {}
	for i = 1, #ENTRIES do
		local period = ENTRIES[i].period
		local given = NEXT[period] or 0
		phases[i] = (period - given % period) % period
		NEXT[period] = given + 1
	end
	PHASES[object] = phases
	return phases
end

local function closeFrame()
	if turnsNow > turnsMax then
		turnsMax = turnsNow
	end
	if msNow > msMax then
		msMax = msNow
	end
	turnsSum, msSum = turnsSum + turnsNow, msSum + msNow
	turnsNow, msNow = 0, 0
end

local function line(frame)
	spEcho(
		stringFormat(
			"[SGO schedule] frame=%d turns_max=%d ms_max=%.2f turns=%d ms=%.1f",
			frame,
			turnsMax,
			msMax,
			turnsSum,
			msSum
		)
	)
	turnsMax, msMax, turnsSum, msSum = 0, 0, 0, 0
	while lineFrame <= frame do
		lineFrame = lineFrame + LINE_FRAMES
	end
end

local function measured(object, run, frame) --a turn, with its time
	if frame ~= frameNow then
		closeFrame()
		frameNow = frame
		if frame >= lineFrame then
			line(frame)
		end
	end
	local start = now()
	run(object)
	msNow = msNow + diff(now(), start, true, true)
	turnsNow = turnsNow + 1
end

local function wrap(class, ENTRIES) --the Update of the class runs its entries in their frames
	class.Update = function(self)
		local frame = self.game:Frame()
		local phases = PHASES[self] or phasesOf(self, ENTRIES)
		for i = 1, #ENTRIES do
			local E = ENTRIES[i]
			if
				(
					frame + phases[i] --[[@as integer]]
				) % E.period == 0
			then
				if measure then
					measured(self, E.run, frame)
				else
					E.run(self)
				end
			end
		end
	end
end

--the table of the periods: { module name, method, period in frames } each; with measure, the line every minute. Once,
--after the classes of the modules are read: a second call changes nothing
function Schedule.Install(TABLE, withMeasure)
	if Schedule.installed then
		return
	end
	local byClass, classes = {}, {}
	for position = 1, #TABLE do
		local name, method, period = TABLE[position][1], TABLE[position][2], TABLE[position][3]
		local class = ENV[name]
		assert(type(class) == "table", "Schedule: no module " .. tostring(name))
		local run = class[method]
		assert(type(run) == "function", "Schedule: no method " .. tostring(name) .. ":" .. tostring(method))
		assert(
			type(period) == "number" and period >= MIN_PERIOD and period % 1 == 0,
			"Schedule: the period of " .. name .. ":" .. method .. " is not a whole number of frames from 15 up"
		)
		local ENTRIES = byClass[class]
		if not ENTRIES then
			ENTRIES = {}
			byClass[class] = ENTRIES
			classes[#classes + 1] = class
		end
		ENTRIES[#ENTRIES + 1] = { run = run, period = period, position = position }
	end
	for i = 1, #classes do
		wrap(classes[i], byClass[classes[i]])
	end
	Schedule.installed = true
	measure = withMeasure == true
	if measure then
		now, diff = Spring.GetTimerMicros, Spring.DiffTimers
	end
end

Schedule.MIN_PERIOD = MIN_PERIOD
