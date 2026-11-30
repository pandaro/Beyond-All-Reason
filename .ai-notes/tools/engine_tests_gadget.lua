-- Runs test files inside the engine, synced and unsynced, while the test runner of BAR cannot run them
-- (see T4 in .ai-notes/handoff.md). Copied to luarules/gadgets/ by run_engine_tests.sh, never committed there.
--
-- A test file returns { test = function, setup = function?, cleanup = function?, skip = function? }, as for the
-- test runner. It may add network = { send = function, receive = function, done = function } for a message that has
-- to cross the engine: send() runs unsynced in a game frame; synced, receive(msg, playerID) returns true for a message
-- of the test, and done() returns true once everything has arrived. Both may raise. Every line starts with TAG; the last one of each side is "TAG SUMMARY <side>: ...".

local gadget = gadget ---@type Gadget

function gadget:GetInfo()
	return {
		name = "Shard engine tests",
		desc = "Runs luaui/Tests/shard/ in synced and unsynced code",
		author = "Shard",
		date = "November 2026",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = true,
	}
end

local TAG = "[SHARD-ENGINE-TESTS]"
local TEST_DIR = "luaui/Tests/shard/"
-- run_engine_tests.sh replaces the next line with the requested files, or leaves it to run the whole folder
local REQUESTED_FILES = nil -- @REQUESTED_FILES@

local side = gadgetHandler:IsSyncedCode() and "synced" or "unsynced"

local function echo(text)
	Spring.Echo(TAG .. " " .. side .. " " .. text)
end

local function oneLine(value)
	return (string.gsub(tostring(value), "[\r\n]+", " | "))
end

-- Runs one test table; returns true, or false and the error.
local function runTest(testTable)
	if type(testTable) ~= "table" or type(testTable.test) ~= "function" then
		return false, "the file did not return a table with a test function"
	end
	if testTable.skip then
		local ok, skip = pcall(testTable.skip)
		if not ok then
			return false, "skip: " .. tostring(skip)
		end
		if skip then
			return "skipped"
		end
	end
	if testTable.setup then
		local ok, err = pcall(testTable.setup)
		if not ok then
			return false, "setup: " .. tostring(err)
		end
	end
	local ok, err = pcall(testTable.test)
	if testTable.cleanup then
		local cleanupOk, cleanupErr = pcall(testTable.cleanup)
		if ok and not cleanupOk then
			ok, err = false, "cleanup: " .. tostring(cleanupErr)
		end
	end
	return ok, err
end

local function runFile(path)
	local text = VFS.LoadFile(path)
	if text == nil then
		return false, "file not found"
	end
	local chunk, err = loadstring(text, path)
	if chunk == nil then
		return false, err
	end
	setfenv(chunk, setmetatable({}, { __index = getfenv(1) }))
	local loaded, testTable = pcall(chunk)
	if not loaded then
		return false, testTable
	end
	local ok, testError = runTest(testTable)
	return ok, testError, type(testTable) == "table" and testTable.network or nil
end

local files = REQUESTED_FILES
if files == nil then
	files = VFS.DirList(TEST_DIR, "*.lua")
	table.sort(files)
end

local passed, failed, skipped = 0, 0, 0
local pending = {} -- network tests still waiting for a frame or a message: { path = string, network = table }

local function report(path, ok, err)
	if ok == "skipped" then
		skipped = skipped + 1
		echo("skipped " .. path)
	elseif ok then
		passed = passed + 1
		echo("ok " .. path)
	else
		failed = failed + 1
		echo("FAILED " .. path .. ": " .. oneLine(err))
	end
end

for _, path in ipairs(files) do
	local ok, err, network = runFile(path)
	if ok == true and network ~= nil then
		pending[#pending + 1] = { path = path, network = network }
	else
		report(path, ok, err)
	end
end

-- negative control: a failing test must be reported as failing
local controlOk = runTest({
	test = function()
		error("negative control")
	end,
})
local control = controlOk and "NOT DETECTED, the results above are not reliable" or "detected"

local function summary()
	echo(string.format("SUMMARY %s: %d ok, %d failed, %d skipped; negative control %s", side, passed, failed, skipped, control))
end

if #pending == 0 then
	summary()
	return false
end

local SEND_FRAME = 5
local TIMEOUT_FRAME = 40 -- the headless game of the BAR test runner ends around frame 60

local function finish(index, ok, err)
	local entry = table.remove(pending, index)
	report(entry.path, ok, err)
	if #pending == 0 then
		summary()
		gadgetHandler:RemoveGadget()
	end
end

if side == "unsynced" then
	function gadget:GameFrame(frame)
		if frame < SEND_FRAME then
			return
		end
		for index = #pending, 1, -1 do
			finish(index, pcall(pending[index].network.send))
		end
	end
else
	function gadget:RecvLuaMsg(msg, playerID)
		for index, entry in ipairs(pending) do
			local ok, mine = pcall(entry.network.receive, msg, playerID)
			if not ok then
				finish(index, false, mine)
				return true
			end
			if mine then
				local checked, done = pcall(entry.network.done)
				if not checked then
					finish(index, false, done)
				elseif done then
					finish(index, true)
				end
				return true
			end
		end
		return false
	end

	function gadget:GameFrame(frame)
		if frame >= TIMEOUT_FRAME then
			for index = #pending, 1, -1 do
				finish(index, false, "no end of the network test by frame " .. frame)
			end
		end
	end
end
