-- The largest message of the order codec and the largest message the engine takes: the worst case through the relay,
-- as built here and after crossing the engine, and what SendLuaRulesMsg does past its limit.
local RUNTIME_PATH = "luarules/gadgets/ai/shard_runtime/"
local OrderCodec = VFS.Include(RUNTIME_PATH .. "ordercodec.lua")

-- RawPacket length is U16 and the engine puts 7 bytes before the Lua message (BaseNetProtocol::SendLuaMsg)
local MAX_LUA_MESSAGE = 65535 - 7
local TEAM = 0
local TAG = "SHARD-LIMITS:"

local function assertEqual(expected, actual, what)
	assert(expected == actual, ("%s: expected %s, got %s"):format(what, tostring(expected), tostring(actual)))
end

-- every value exact in F32, every unit ID under the engine's 32000
local function groupParams(group)
	local params = {}
	for i = 1, OrderCodec.MAX_PARAMS do
		params[i] = group * 1000 + i + 0.5
	end
	return params
end

local function groupUnits(group)
	local units = {}
	for i = 1, OrderCodec.MAX_UNITS_PER_GROUP do
		units[i] = (group - 1) * OrderCodec.MAX_UNITS_PER_GROUP + i
	end
	return units
end

local function worstCase(frame)
	local count = OrderCodec.MAX_ORDERS_PER_MESSAGE
	local pieces = { OrderCodec.PackHeader(TEAM, 1, frame, count) }
	for group = 1, count do
		pieces[group + 1] = OrderCodec.PackGroup(
			-group,
			group,
			groupParams(group),
			OrderCodec.MAX_PARAMS,
			groupUnits(group),
			OrderCodec.MAX_UNITS_PER_GROUP,
			frame + group
		)
	end
	return table.concat(pieces)
end

local function assertArray(expected, actual, what)
	assertEqual(#expected, #actual, what .. " length")
	for i = 1, #expected do
		assertEqual(expected[i], actual[i], what .. " " .. i)
	end
end

-- Gives the message to a relay of its own, whose engine calls are recorded, and checks what it orders
local function assertRelayed(message, playerID, gameFrame)
	local _, _, _, frame = OrderCodec.UnpackHeader(message)
	local given = {}
	local rejected = 0
	local env = setmetatable({}, { __index = getfenv(1) })
	env.Spring = setmetatable({
		GetGameFrame = function()
			return gameFrame
		end,
		ValidUnitID = function()
			return true
		end,
		GetUnitTeam = function()
			return TEAM
		end,
		GiveOrderToUnitArray = function(units, cmdID, params, options, timeout)
			local unitsCopy, paramsCopy = {}, {}
			for key, value in pairs(units) do
				unitsCopy[key] = value
			end
			for key, value in pairs(params) do
				paramsCopy[key] = value
			end
			given[#given + 1] =
				{ units = unitsCopy, cmdID = cmdID, params = paramsCopy, options = options, timeout = timeout }
		end,
	}, { __index = Spring })
	env.SendToUnsynced = function(_, _, count)
		rejected = rejected + count
	end
	local relay = VFS.Include(RUNTIME_PATH .. "loader/relay.lua", env)
	relay.Setup(function()
		return playerID
	end, { [TEAM] = true })

	assert(relay.Receive(message, playerID), "not taken as an order message")
	assertEqual(0, rejected, "rejected orders")
	assertEqual(OrderCodec.MAX_ORDERS_PER_MESSAGE, #given, "engine calls")
	for group, call in ipairs(given) do
		assertEqual(-group, call.cmdID, "cmdID of group " .. group)
		assertEqual(group, call.options, "options of group " .. group)
		assertEqual(frame + group, call.timeout, "timeout of group " .. group)
		assertArray(groupParams(group), call.params, "params of group " .. group)
		assertArray(groupUnits(group), call.units, "units of group " .. group)
	end
end

local function test()
	local message = worstCase(100)
	assertEqual(30896, #message, "worst case size")
	assert(#message <= MAX_LUA_MESSAGE, "the worst case does not fit in an engine message")
	assertRelayed(message, 0, 100)
end

-- network ---------------------------------------------------------------------------------------------------

-- all the byte values, zero included
local bytes = {}
for i = 0, 255 do
	bytes[i + 1] = string.char(i)
end
local pattern = table.concat(bytes)

local function filled(length)
	local body = string.rep(pattern, math.ceil(length / #pattern))
	return TAG .. string.sub(body, 1, length - #TAG)
end

local END = TAG .. "end"

local function expectSendError(length)
	local ok, err = pcall(Spring.SendLuaRulesMsg, filled(length))
	assert(not ok, length .. " bytes were sent")
	Spring.Echo("[SHARD-ENGINE-TESTS] " .. length .. " bytes: " .. tostring(err))
	assert(string.find(tostring(err), "maximum packet-size exceeded", 1, true), "unexpected error: " .. tostring(err))
end

local function send()
	local sentFrame = Spring.GetGameFrame()
	Spring.SendLuaRulesMsg(worstCase(sentFrame))
	Spring.SendLuaRulesMsg(filled(MAX_LUA_MESSAGE))
	expectSendError(MAX_LUA_MESSAGE + 1)
	expectSendError(65536)
	expectSendError(200000)
	-- messages keep their order, so nothing sent before this one can arrive after it
	Spring.SendLuaRulesMsg(END)
end

local received = {}

local function receive(msg, playerID)
	if OrderCodec.IsOrderMessage(msg) then
		local _, _, _, frame = OrderCodec.UnpackHeader(msg)
		assert(msg == worstCase(frame), "the worst case arrived changed, " .. #msg .. " bytes")
		assertRelayed(msg, playerID, Spring.GetGameFrame())
		received[#received + 1] = "worst"
	elseif msg == END then
		received[#received + 1] = "end"
	elseif string.sub(msg, 1, #TAG) == TAG then
		assert(msg == filled(#msg), "a long message arrived changed, " .. #msg .. " bytes")
		received[#received + 1] = tostring(#msg)
	else
		return false
	end
	Spring.Echo(("[SHARD-ENGINE-TESTS] received %d bytes at frame %d"):format(#msg, Spring.GetGameFrame()))
	return true
end

local function done()
	if received[#received] ~= "end" then
		return false
	end
	assertEqual("worst " .. MAX_LUA_MESSAGE .. " end", table.concat(received, " "), "messages received")
	return true
end

return { test = test, network = { send = send, receive = receive, done = done } }
