--the cost of every function of SGO, for a game of measure: a tool out of the three roles, as DebugGM. On, it wraps
--every function of the tables of SGO (the classes of the modules and of the behaviours, and the tables of helpers, two
--levels down too: MilitaryTM.MISSIONS.attack) and counts for each the calls, the time of its own (without the wrapped
--functions it calls), the time in all and the longest call. The local functions of a file are not wrapped: their time
--is the own time of the wrapped function that calls them.
--
--For the functions of WATCHED the calls are counted by caller too: the wrapped function under them in the stack of the
--tool (a local function between the two is part of its caller), "-" if none.
--
--The calls to the engine are counted by function of the engine and by the wrapped function that runs when they happen.
--The files keep the functions of the engine in locals taken when they are read, so the count starts before them: this
--file is the first one that SGO reads (ai.lua), and on it puts in the environment of SGO a table Spring of its own,
--whose functions count and then call those of the engine. The table Spring of the engine, that the framework uses, is
--not touched; the files of the framework that SGO reads with shard_include into its environment (unit.lua, module.lua)
--count too, out of a wrapped function under "-". The functions of game and map are not counted: they are of the
--framework.
--
--Off, nothing is installed: no wrapper and no table Spring, the cost is zero.
--
--The table goes out as lines "[SGO profile]" at minutes 10 and 20, LAST_FRAMES before the frame where the game quits
--(the timed games end with quitforce and give no event to the modules) and at the end of the game, if it comes. The
--clock is the one of the timers of the framework (GetTimerMicros): its step grows with the time the process has run (2
--us at the start, 256 us after 45 minutes), so for short functions the calls are the number to trust, not the ms
Profile = {}

local PROFILE = false ---@type boolean
local REPORT_FRAMES = { 18000, 36000 } --minutes 10 and 20
local LAST_FRAMES = 100 --before the frame of quitforce
local TOP_OWN = 60 --functions in the lines by own time
local TOP_ENGINE = 30 --functions in the lines by calls to the engine, and functions of the engine
local TOP_PAIRS = 3 --functions of the engine in the line of a function of SGO
local TOP_CALLERS = 10 --callers in the lines of a function of WATCHED
--the functions whose calls are counted by caller, by the name of their wrapper
local WATCHED = {
	"PathGM.Path",
	"MapGM.Reachable",
	"MilitaryTM.Estimate",
	"TacticTM.refresh",
	"BuildingsTM.Spots",
	"BuildingsTM.BaseCentre",
	"PlacementTM.Covered",
}
local DEPTH = 3 --levels of tables from the environment: MilitaryTM, its MISSIONS, a mission
local OUTSIDE = "-" --the name of the calls to the engine out of a wrapped function
local STEP_READS = 1000000 --reads of the clock at most, to see its step
--the numbers of the engine are floats, exact up to 2^24: every sum keeps its part from CARRY on in another table, by
--CARRY (calls, or ms)
local CARRY = 1024

local ENV = getfenv(1)
local spEcho = Spring.Echo
local spGetGameFrame = Spring.GetGameFrame
local spGetModOptions = Spring.GetModOptions
local now = Spring.GetTimerMicros
local diff = Spring.DiffTimers

Profile.installed = false
Profile.wrapped = 0 --functions wrapped

local HIGH = {} ---@type table<table, table> of a table of sums: the parts of its sums from CARRY on, by CARRY
local function sums() --a new table of sums
	local T = {}
	HIGH[T] = {}
	return T
end

local function add(T, key, value) --value added to the sum key of T
	local low = (T[key] or 0) + value
	if low >= CARRY then
		local whole = math.floor(low / CARRY)
		local H = HIGH[T]
		H[key] = (H[key] or 0) + whole
		low = low - whole * CARRY
	end
	T[key] = low
end

local function sum(T, key) --the sum key of T
	return (HIGH[T][key] or 0) * CARRY + (T[key] or 0)
end

local NAMES = { [0] = OUTSIDE } ---@type table<integer, string> by the number of a wrapped function
local CALLS, OWN, TOTAL, MAX, ENGINE = sums(), sums(), sums(), {}, sums()
local PAIRS = { [0] = sums() } ---@type table<integer, table<string, integer>> calls to each function of the engine
local CALLERS = {} ---@type table<integer, table<integer, integer>> of a function of WATCHED: calls by caller
local IS_WATCHED = {} ---@type table<string, boolean>
local ENGINE_CALLS = sums() ---@type table<string, integer> by function of the engine
local STACK, CHILD = {}, {} --the wrapped functions running, and the time of the wrapped ones they called
local depth = 0
local nextReport = 1 ---@type integer the report of REPORT_FRAMES to come
local quitFrame = nil ---@type integer? the frame of quitforce, if the game has one
local lastDone = false

--the clock, for the specs
function Profile.SetClock(NOW, DIFF)
	now, diff = NOW, DIFF
end

--the functions counted by caller: WATCHED, or LIST (the specs); before the functions are wrapped
function Profile.Watch(LIST)
	for name in pairs(IS_WATCHED) do
		IS_WATCHED[name] = nil
	end
	for _, name in ipairs(LIST or WATCHED) do
		IS_WATCHED[name] = true
	end
end
Profile.Watch()

--the end of a call of the wrapped function number id begun at start: its times, and the time of its caller
local function finish(id, start, ...)
	local ms = diff(now(), start, true, true)
	local child = CHILD[depth]
	depth = depth - 1
	if depth > 0 then
		CHILD[depth] = CHILD[depth] + ms
	end
	add(CALLS, id, 1)
	add(TOTAL, id, ms)
	add(OWN, id, ms - child)
	if ms > MAX[id] then
		MAX[id] = ms
	end
	return ...
end

function Profile.wrap(name, f) --f measured under name; by caller too if WATCHED
	local id = #NAMES + 1
	NAMES[id], MAX[id], PAIRS[id] = name, 0, sums()
	Profile.wrapped = Profile.wrapped + 1
	if IS_WATCHED[name] then
		local BY_CALLER = sums()
		CALLERS[id] = BY_CALLER
		return function(...)
			add(BY_CALLER, depth > 0 and STACK[depth] or 0, 1)
			depth = depth + 1
			STACK[depth], CHILD[depth] = id, 0
			local start = now()
			return finish(id, start, f(...))
		end
	end
	return function(...)
		depth = depth + 1
		STACK[depth], CHILD[depth] = id, 0
		local start = now()
		return finish(id, start, f(...))
	end
end

function Profile.counted(name, f) --the function name of the engine, counted under the wrapped function running
	ENGINE_CALLS[name] = 0
	return function(...)
		local id = depth > 0 and STACK[depth] or 0
		add(ENGINE_CALLS, name, 1)
		add(ENGINE, id, 1)
		add(PAIRS[id], name, 1)
		return f(...)
	end
end

--a table Spring whose functions count the calls to those of SPRING, made when first read
function Profile.CountingSpring(SPRING)
	return setmetatable({}, {
		__index = function(PROXY, key)
			local value = SPRING[key]
			if type(value) == "function" then
				value = Profile.counted(key, value)
				rawset(PROXY, key, value)
			end
			return value
		end,
	})
end

--a function written in a file of SGO, not one of the classes of the framework copied into a class of SGO (the
--framework tells whether a module wants an event by comparing its function with the one of AIBase)
local function ofSGO(f, key)
	for _, BASE in pairs({ AIBase, Module, Behaviour, ShardAI }) do
		if rawget(BASE, key) == f then
			return false
		end
	end
	local info = debug and debug.getinfo and debug.getinfo(f, "S")
	return info == nil or string.find(string.lower(info.source), "/sgo/", 1, true) ~= nil
end

--the functions of SGO in T, wrapped in place under prefix; the tables in it too, down to level
function Profile.WrapTable(prefix, T, level, SEEN)
	SEEN[T] = true
	local KEYS = {}
	for key in pairs(T) do
		if type(key) == "string" and key ~= "__index" and key ~= "_base" then
			KEYS[#KEYS + 1] = key
		end
	end
	table.sort(KEYS)
	for _, key in ipairs(KEYS) do
		local value = rawget(T, key)
		if type(value) == "function" and ofSGO(value, key) then
			rawset(T, key, Profile.wrap(prefix .. "." .. key, value))
		elseif type(value) == "table" and level < DEPTH and not SEEN[value] and getmetatable(value) == nil then
			Profile.WrapTable(prefix .. "." .. key, value, level + 1, SEEN)
		end
	end
end

--the frame of "<frame>:quitforce" in the debug commands of the game, nil if none
local function quitFrameOf(MOD_OPTIONS)
	local frame = string.match(MOD_OPTIONS and MOD_OPTIONS.debugcommands or "", "(%d+):quitforce")
	return frame and tonumber(frame)
end

--after modules.lua: the behaviours are read now too, with their base class of the framework (once: their files are not
--read again; the object of the global scope reads modules.lua first, and only a team reads the behaviours), then every
--table of the environment of SGO is wrapped, and DebugGM writes the lines. Nothing with PROFILE off
function Profile.Install()
	if not PROFILE or Profile.installed then
		return
	end
	Profile.installed = true
	for _, name in ipairs({ "behaviour", "builders_b", "commander_b", "labs_b", "nanos_b", "military_b" }) do
		shard_include(name)
	end
	local SEEN = { [Profile] = true, [Spring] = true }
	local NAMES_OF = {}
	for name, value in pairs(ENV) do
		if type(name) == "string" and type(value) == "table" then
			NAMES_OF[#NAMES_OF + 1] = name
		end
	end
	table.sort(NAMES_OF)
	for _, name in ipairs(NAMES_OF) do
		if not SEEN[ENV[name]] then
			Profile.WrapTable(name, ENV[name], 1, SEEN)
		end
	end
	quitFrame = quitFrameOf(spGetModOptions and spGetModOptions())
	local update, gameEnd = DebugGM.Update, DebugGM.GameEnd
	DebugGM.Update = function(self)
		depth = 0
		Profile.Tick(spGetGameFrame())
		return update(self)
	end
	DebugGM.GameEnd = function(self, ...)
		Profile.Write(spGetGameFrame())
		return gameEnd(self, ...)
	end
end

function Profile.Tick(frame) --the lines at the frames of REPORT_FRAMES and before quitforce
	if REPORT_FRAMES[nextReport] and frame >= REPORT_FRAMES[nextReport] then
		nextReport = nextReport + 1
		Profile.Write(frame)
	end
	if quitFrame and not lastDone and frame >= quitFrame - LAST_FRAMES then
		lastDone = true
		Profile.Write(frame)
	end
end

local function step() --the step of the clock now, ms; 0 if it does not move
	local start = now()
	local ms = 0
	for _ = 1, STEP_READS do
		ms = diff(now(), start, true, true)
		if ms > 0 then
			break
		end
	end
	return ms
end

local function ranked(first, count, T) --the numbers first..count of the wrapped functions, by their sum of T down
	local ORDER, VALUE = {}, {}
	for id = first, count do
		ORDER[#ORDER + 1], VALUE[id] = id, sum(T, id)
	end
	table.sort(ORDER, function(a, b)
		return VALUE[a] > VALUE[b] or (VALUE[a] == VALUE[b] and a < b)
	end)
	return ORDER
end

local function pairsText(id) --"GetUnitPosition:120,GetUnitDefID:40": the functions of the engine it calls most
	local LIST = {}
	for name in pairs(PAIRS[id]) do
		LIST[#LIST + 1] = { name, sum(PAIRS[id], name) }
	end
	table.sort(LIST, function(a, b)
		return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1])
	end)
	local PARTS = {}
	for n = 1, math.min(TOP_PAIRS, #LIST) do
		PARTS[n] = LIST[n][1] .. ":" .. LIST[n][2]
	end
	return #PARTS > 0 and table.concat(PARTS, ",") or "-"
end

--the lines of the callers of the wrapped function id, the TOP_CALLERS that call it most
local function callerLines(LINES, frame, id)
	local BY_CALLER, LIST = CALLERS[id], {}
	for caller in pairs(BY_CALLER) do
		LIST[#LIST + 1] = { caller, sum(BY_CALLER, caller) }
	end
	table.sort(LIST, function(a, b)
		return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1])
	end)
	for rank = 1, math.min(TOP_CALLERS, #LIST) do
		LINES[#LINES + 1] = string.format(
			"[SGO profile] frame=%d caller fn=%s rank=%d from=%s calls=%d of=%d",
			frame,
			NAMES[id],
			rank,
			NAMES[LIST[rank][1]],
			LIST[rank][2],
			sum(CALLS, id)
		)
	end
end

--the lines of the table at frame: a head, the functions by own time, the functions by calls to the engine (the one
--out of a wrapped function among them, as id 0), the functions of the engine by calls, the callers of the functions of
--WATCHED
function Profile.Lines(frame, stepMs)
	local LINES = {}
	local count = #NAMES
	local engineAll = 0
	local FUNCTIONS, CALLED = {}, {}
	for name in pairs(ENGINE_CALLS) do
		FUNCTIONS[#FUNCTIONS + 1], CALLED[name] = name, sum(ENGINE_CALLS, name)
		engineAll = engineAll + CALLED[name]
	end
	local sgoMs = 0 --the own times add up to the time in SGO: no time is counted twice
	for id = 1, count do
		sgoMs = sgoMs + sum(OWN, id)
	end
	LINES[1] = string.format(
		"[SGO profile] frame=%d head functions=%d engine_calls=%d sgo_ms=%.1f clock_step_ms=%.3f note=ms of short"
			.. " functions are steps of the clock: trust the calls",
		frame,
		count,
		engineAll,
		sgoMs,
		stepMs
	)
	local BY_OWN = ranked(1, count, OWN)
	for rank = 1, math.min(TOP_OWN, count) do
		local id = BY_OWN[rank]
		LINES[#LINES + 1] = string.format(
			"[SGO profile] frame=%d own rank=%d fn=%s calls=%d own_ms=%.1f total_ms=%.1f max_ms=%.2f engine=%d",
			frame,
			rank,
			NAMES[id],
			sum(CALLS, id),
			sum(OWN, id),
			sum(TOTAL, id),
			MAX[id],
			sum(ENGINE, id)
		)
	end
	local BY_ENGINE = ranked(0, count, ENGINE)
	for rank = 1, math.min(TOP_ENGINE, #BY_ENGINE) do
		local id = BY_ENGINE[rank]
		LINES[#LINES + 1] = string.format(
			"[SGO profile] frame=%d engine rank=%d fn=%s engine=%d calls=%d top=%s",
			frame,
			rank,
			NAMES[id],
			sum(ENGINE, id),
			sum(CALLS, id),
			pairsText(id)
		)
	end
	table.sort(FUNCTIONS, function(a, b)
		return CALLED[a] > CALLED[b] or (CALLED[a] == CALLED[b] and a < b)
	end)
	for rank = 1, math.min(TOP_ENGINE, #FUNCTIONS) do
		local name = FUNCTIONS[rank]
		LINES[#LINES + 1] =
			string.format("[SGO profile] frame=%d spring rank=%d name=%s calls=%d", frame, rank, name, CALLED[name])
	end
	for id = 1, count do
		if CALLERS[id] then
			callerLines(LINES, frame, id)
		end
	end
	return LINES
end

function Profile.Write(frame) --the table now, in the log
	for _, line in ipairs(Profile.Lines(frame, step())) do
		spEcho(line)
	end
end

if PROFILE then
	Spring = Profile.CountingSpring(Spring)
end
