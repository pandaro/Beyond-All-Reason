-- Memory of the Lua state the AIs run in, on the hosting client: the memory allocated in each GameFrame,
-- written once a minute while SHARD_MEM_STATS is on, and the peak heap written at the end. Unsynced.
--
-- SHARD_MEM_STATS, the switch: once a minute of game
-- "[AI Loader] memory per frame: avg <KB> max <KB> over <N> frames, heap <MB>", the Lua memory the loader and
-- the AIs allocate in GameFrame. A step of the incremental garbage collector in the middle of a frame lowers
-- that frame's figure, even below zero. Off, it costs one check per frame.
--
-- The safety net, always on: every 121 frames, a full collection when the Lua memory is above
-- a limit that starts at 200 MB and grows by 50 MB for every AI.

local SHARD_MEM_STATS = true

local spEcho = Spring.Echo
local collectGarbage = collectgarbage
local gcInfo = gcinfo

local REPORT_FRAMES = 1800 -- one line a minute
local PEAK_FRAMES = 300 -- how often the peak heap is read
local SAFETY_NET_FRAMES = 121 -- how often the safety net reads the Lua memory
-- the limits of the safety net, in KB
local BASE_MEM_LIMIT = 200000
local PER_AI_MEM_LIMIT = 50000
local MAX_MEM_LIMIT = 1000000

local measuring = SHARD_MEM_STATS
local frameStart = false ---@type number|false memory at the start of the frame being measured
local sum = 0 ---@type number
local largest = 0 ---@type number
local frames = 0
local peak = 0 -- the peak heap at the end of the game, also when SHARD_MEM_STATS is off

local garbageLimit = BASE_MEM_LIMIT -- in KB, grows as needed
local numShards = 0

local function AddFrame(allocated)
	sum = sum + allocated
	frames = frames + 1
	if frames == 1 or allocated > largest then
		largest = allocated
	end
end

local function WriteMinute()
	if frames > 0 then
		spEcho(
			string.format(
				"[AI Loader] memory per frame: avg %.2f KB max %.2f KB over %d frames, heap %.1f MB",
				sum / frames,
				largest,
				frames,
				collectGarbage("count") / 1024
			)
		)
	end
	sum, largest, frames = 0, 0, 0
end

--- Called at the start of GameFrame, after the AIs started
local function BeginFrame()
	frameStart = measuring and collectGarbage("count")
end

--- Called at the end of GameFrame
local function EndFrame(n)
	if frameStart then
		AddFrame(collectGarbage("count") - frameStart)
	end
	if n > 0 and n % REPORT_FRAMES == 0 then
		WriteMinute()
	end
	if n % PEAK_FRAMES == 0 then
		peak = math.max(peak, gcInfo()) -- measured, never forced
	end
end

--- The limit grows for every AI this client runs
local function AIAdded(thisAI)
	garbageLimit = math.min(MAX_MEM_LIMIT, garbageLimit + PER_AI_MEM_LIMIT)
	spEcho(
		string.format(
			"AI %d (%s) using %d MB RAM, adjusting limit to %d MB",
			thisAI.id,
			thisAI.fullname,
			BASE_MEM_LIMIT / 1000,
			garbageLimit / 1000
		)
	)
	numShards = numShards + 1
end

--- Called in GameFrame after the AIs' Update
local function SafetyNet(n)
	if n % SAFETY_NET_FRAMES == 0 then
		local ramuse = gcInfo()
		if ramuse > garbageLimit then
			-- safety net against out-of-memory crashes
			collectGarbage("collect")
			local notgarbagemem = gcInfo()
			local newLimit = math.min(MAX_MEM_LIMIT, notgarbagemem + BASE_MEM_LIMIT + PER_AI_MEM_LIMIT * numShards)
			spEcho(
				string.format(
					"%d AIs using %d MB RAM > %d MB limit, performing garbage collection and adjusting limit to %d MB",
					numShards,
					math.floor(ramuse / 1000),
					math.floor(garbageLimit / 1000),
					math.floor(newLimit / 1000)
				)
			)
			garbageLimit = newLimit
		end
	end
end

--- For the specs: SHARD_MEM_STATS stays the switch of the game
local function SetMeasuring(on)
	measuring = on
end

local function WritePeak()
	spEcho("Shard memory record:", peak)
end

return {
	BeginFrame = BeginFrame,
	EndFrame = EndFrame,
	AIAdded = AIAdded,
	SafetyNet = SafetyNet,
	WritePeak = WritePeak,
	SetMeasuring = SetMeasuring,
}
