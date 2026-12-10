---@diagnostic disable: undefined-field, need-check-nil, inject-field, call-non-callable, param-type-mismatch
---@diagnostic disable: assign-type-mismatch, unnecessary-if

local RUNTIME_PATH = "luarules/gadgets/ai/shard_runtime/"
local CODEC_PATH = RUNTIME_PATH .. "ordercodec.lua"

local newVFS = require("spec/support/fake_vfs")

local CMD = {
	STOP = 0,
	WAIT = 5,
	MOVE = 10,
	FIGHT = 16,
	ATTACK = 20,
	GUARD = 25,
	OPT_META = 4,
	OPT_RIGHT = 16,
	OPT_SHIFT = 32,
	OPT_CTRL = 64,
	OPT_ALT = 128,
}

-- The runtime's class, outbox and codec, and game.lua, over the fake VFS, with Spring.Echo kept in `echoes`.
local function loadOrders()
	local world = { echoes = {} }
	local env = setmetatable({ CMD = CMD }, { __index = _G })
	env.VFS = newVFS(env)
	env.Spring = {
		Echo = function(text)
			world.echoes[#world.echoes + 1] = text
		end,
	}
	env.VFS.Include(RUNTIME_PATH .. "class.lua")
	env.VFS.Include(RUNTIME_PATH .. "spring_lua/outbox.lua")
	world.codec = env.VFS.Include(CODEC_PATH)
	world.game = env.VFS.Include(RUNTIME_PATH .. "spring_lua/game.lua")
	world.env = env
	world.VFS = env.VFS
	return world
end

-- Reads a whole message back into tables, with the codec and the fake VFS.
local function decode(world, message)
	local codec = world.codec
	assert.is_true(codec.IsOrderMessage(message))
	local version, teamID, seq, frame, count, position = codec.UnpackHeader(message)
	local decoded = { version = version, teamID = teamID, seq = seq, frame = frame, orders = {} }
	for i = 1, count do
		local unitID, cmdID, options, paramCount, paramsPosition, nextPosition, timeout =
			codec.UnpackOrder(message, position)
		assert.is_not_nil(unitID, "order " .. i .. " runs past the message")
		local params = {}
		if paramCount > 0 then
			params = world.VFS.UnpackF32(message, paramsPosition, paramCount)
			params.n = nil
		end
		decoded.orders[i] = { unit = unitID, cmd = cmdID, options = options, params = params }
		if timeout ~= 0 then
			decoded.orders[i].timeout = timeout
		end
		if unitID == codec.GROUP_UNIT then
			local unitCount, unitsPosition, afterGroup = codec.UnpackGroupUnits(message, nextPosition)
			assert.is_not_nil(unitCount, "group " .. i .. " runs past the message")
			local groupUnits = {}
			if unitCount > 0 then
				groupUnits = world.VFS.UnpackU16(message, unitsPosition, unitCount)
				groupUnits.n = nil
			end
			decoded.orders[i].units = groupUnits
			nextPosition = afterGroup
		end
		position = nextPosition
	end
	assert.equal(#message + 1, position)
	return decoded
end

-- Flushes once and returns the decoded message, or nil when nothing was sent.
local function flush(world, outbox, frame)
	local sent
	local result = outbox:Flush(frame or 300, function(message)
		sent = message
	end)
	assert.equal(sent ~= nil, result)
	return sent and decode(world, sent)
end

local function units(decoded)
	local list = {}
	for i, order in ipairs(decoded.orders) do
		list[i] = order.unit
	end
	return list
end

local function range(first, last)
	local list = {}
	for unitID = first, last do
		list[#list + 1] = unitID
	end
	return list
end

local function echoesWith(world, text)
	local count = 0
	for _, line in ipairs(world.echoes) do
		if string.find(line, text, 1, true) then
			count = count + 1
		end
	end
	return count
end

-- Within half a unit in the last place of F32: 24 significant bits.
local function assertF32(expected, actual)
	assert.is_true(math.abs(actual - expected) <= math.abs(expected) * 2 ^ -24, expected .. " read as " .. actual)
end

describe("the fake VFS", function()
	it("writes the bytes Recoil writes", function()
		local VFS = loadOrders().VFS

		assert.equal("\0\0\128\63", VFS.PackF32(1))
		assert.equal("\0\0\0\192", VFS.PackF32(-2))
		assert.equal("\255\255\255\255", VFS.PackS32(-1))
		assert.equal("\2\1", VFS.PackU16(258))
		assert.equal("\1\2", VFS.PackU8({ 1, 2 }))
		assert.is_nil(VFS.PackF32({}))
	end)

	it("reads nothing at a position equal to the length", function()
		local VFS = loadOrders().VFS

		assert.is_nil(VFS.UnpackU8("\1\2", 2))
		assert.equal(2 * 256 + 1, VFS.UnpackU16("\1\2", 1))
	end)
end)

describe("OrderCodec", function()
	it("reads back every field of the orders it wrote", function()
		local world = loadOrders()
		local codec = world.codec
		local message = codec.PackHeader(7, 123456, 9000, 3)
			.. codec.PackOrder(65534, -2147483648, 255, { -1234.5678, 0.1, 40960 }, 3)
			.. codec.PackOrder(42, 2147483647, 0, { 3.25 }, 1)
			.. codec.PackOrder(0, -250, 96, { 1e-3, -7.75 }, 2)

		local decoded = decode(world, message)

		assert.equal(3, decoded.version)
		assert.equal(7, decoded.teamID)
		assert.equal(123456, decoded.seq)
		assert.equal(9000, decoded.frame)
		local expected = {
			{ unit = 65534, cmd = -2147483648, options = 255, params = { -1234.5678, 0.1, 40960 } },
			{ unit = 42, cmd = 2147483647, options = 0, params = { 3.25 } },
			{ unit = 0, cmd = -250, options = 96, params = { 1e-3, -7.75 } },
		}
		for i, order in ipairs(expected) do
			local got = decoded.orders[i]
			assert.equal(order.unit, got.unit)
			assert.equal(order.cmd, got.cmd)
			assert.equal(order.options, got.options)
			assert.equal(#order.params, #got.params)
			for k, value in ipairs(order.params) do
				assertF32(value, got.params[k])
			end
		end
	end)

	it("reads an order without params at the end of the message", function()
		local world = loadOrders()
		local codec = world.codec
		local message = codec.PackHeader(1, 1, 1, 2)
			.. codec.PackOrder(5, CMD.MOVE, 0, { 1, 2, 3 }, 3)
			.. codec.PackOrder(5, CMD.STOP, CMD.OPT_SHIFT, nil, 0)

		local decoded = decode(world, message)

		assert.is_nil(world.VFS.UnpackU8(message, #message))
		assert.same({ unit = 5, cmd = CMD.STOP, options = CMD.OPT_SHIFT, params = {} }, decoded.orders[2])
	end)

	it("reads back a group of 0, 1 and 255 units, with its params, between orders", function()
		local world = loadOrders()
		local codec = world.codec
		local all = range(1000, 1254)
		local message = codec.PackHeader(1, 1, 1, 5)
			.. codec.PackOrder(5, CMD.STOP, 0, nil, 0)
			.. codec.PackGroup(CMD.MOVE, CMD.OPT_SHIFT, { 1, 2, 3 }, 3, all, 255)
			.. codec.PackGroup(CMD.STOP, 0, nil, 0, nil, 0)
			.. codec.PackGroup(CMD.GUARD, 0, { 77 }, 1, { 65534 }, 1)
			.. codec.PackOrder(6, CMD.STOP, 0, nil, 0)

		local decoded = decode(world, message)

		assert.same({ 5, 65535, 65535, 65535, 6 }, units(decoded))
		assert.equal(CMD.MOVE, decoded.orders[2].cmd)
		assert.equal(CMD.OPT_SHIFT, decoded.orders[2].options)
		assert.same({ 1, 2, 3 }, decoded.orders[2].params)
		assert.same(all, decoded.orders[2].units)
		assert.same({}, decoded.orders[3].units)
		assert.same({ 65534 }, decoded.orders[4].units)
		assert.same({ 77 }, decoded.orders[4].params)
		assert.equal(255, codec.MAX_UNITS_PER_GROUP)
		assert.equal(14 + 12 + 2 * 255, #codec.PackGroup(CMD.MOVE, 0, { 1, 2, 3 }, 3, all, 255))
	end)

	it("reads nothing from a group whose count or units run past the end of the message", function()
		local world = loadOrders()
		local codec = world.codec
		local header = codec.PackHeader(1, 1, 1, 1)
		local group = codec.PackGroup(CMD.MOVE, 0, { 1, 2, 3 }, 3, { 10, 11, 12 }, 3)
		local function groupUnits(text)
			local _, _, _, _, _, nextPosition = codec.UnpackOrder(header .. text, 17)
			return codec.UnpackGroupUnits(header .. text, nextPosition)
		end

		assert.equal(3, groupUnits(group))
		assert.is_nil(groupUnits(string.sub(group, 1, #group - 1)))
		assert.is_nil(groupUnits(string.sub(group, 1, #group - 6)))
		assert.is_nil(groupUnits(string.sub(group, 1, 25)))
		assert.is_nil(groupUnits(string.sub(group, 1, 24)))
		assert.is_nil(codec.UnpackOrder(header .. string.sub(group, 1, 23), 17))
	end)

	it("reads back the timeout of orders and groups, 0 when none is given", function()
		local world = loadOrders()
		local codec = world.codec
		local message = codec.PackHeader(1, 1, 1, 4)
			.. codec.PackOrder(5, CMD.MOVE, 0, { 1, 2, 3 }, 3, 16777216)
			.. codec.PackGroup(CMD.STOP, 0, nil, 0, { 7, 8 }, 2, 90)
			.. codec.PackGroup(CMD.STOP, 0, nil, 0, { 7, 8 }, 2)
			.. codec.PackOrder(6, CMD.STOP, 0, nil, 0)

		local decoded = decode(world, message)

		assert.equal(16777216, decoded.orders[1].timeout)
		assert.same({ 1, 2, 3 }, decoded.orders[1].params)
		assert.equal(90, decoded.orders[2].timeout)
		assert.same({ 7, 8 }, decoded.orders[2].units)
		assert.is_nil(decoded.orders[3].timeout)
		assert.is_nil(decoded.orders[4].timeout)
	end)

	it("reads nothing from a short header or an order cut short", function()
		local world = loadOrders()
		local codec = world.codec
		local header = codec.PackHeader(1, 1, 1, 1)
		local order = codec.PackOrder(5, CMD.MOVE, 0, { 1, 2, 3 }, 3)

		assert.is_nil(codec.UnpackHeader(string.sub(header, 1, 15)))
		assert.is_nil(codec.UnpackOrder(header .. string.sub(order, 1, 11), 17))
		assert.is_nil(codec.UnpackOrder(header .. string.sub(order, 1, #order - 1), 17))
		assert.is_false(codec.IsOrderMessage("@Shard[STGO]"))
	end)
end)

describe("ShardOutbox", function()
	it("turns options given as names, masks or arrays of masks into one byte", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(3)

		outbox:Queue(1, CMD.MOVE, nil, { "shift", "ctrl" })
		outbox:Queue(2, CMD.MOVE, nil, { "shift", "shift", "alt", "meta", "right" })
		outbox:Queue(3, CMD.MOVE, nil, { 0 })
		outbox:Queue(4, CMD.MOVE, nil, 64)
		outbox:Queue(5, CMD.MOVE, nil, nil)
		assert.is_false(outbox:Queue(6, CMD.MOVE, nil, { "bogus" }))
		assert.is_false(outbox:Queue(7, CMD.MOVE, nil, 256))
		local decoded = flush(world, outbox)

		local options = {}
		for i, order in ipairs(decoded.orders) do
			options[i] = order.options
		end
		assert.same({ 96, 180, 0, 64, 0 }, options)
		assert.equal(2, echoesWith(world, "dropped"))
	end)

	it("takes params as nothing, a number, an array or a position, up to 255 of them", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(3)
		local tooMany = {}
		for i = 1, 256 do
			tooMany[i] = i
		end

		outbox:Queue(1, CMD.STOP, nil, 0)
		outbox:Queue(2, CMD.GUARD, 77, 0)
		outbox:Queue(3, CMD.MOVE, { 1, 2, 3 }, 0)
		outbox:Queue(4, CMD.MOVE, { x = 10, y = 20, z = 30 }, 0)
		outbox:Queue(5, -300, { x = 10, y = 20, z = 30, 2 }, 0)
		assert.is_false(outbox:Queue(6, CMD.MOVE, { x = 10, z = 30 }, 0))
		assert.is_false(outbox:Queue(7, CMD.MOVE, tooMany, 0))
		assert.is_false(outbox:Queue(9, 2 ^ 31, nil, 0))
		assert.is_false(outbox:Queue(2 ^ 16, CMD.STOP, nil, 0))
		assert.is_false(outbox:Queue(65535, CMD.STOP, nil, 0))
		tooMany[256] = nil
		outbox:Queue(8, CMD.MOVE, tooMany, 0)
		local decoded = flush(world, outbox)

		assert.same({ 1, 2, 3, 4, 5, 8 }, units(decoded))
		assert.same({}, decoded.orders[1].params)
		assert.same({ 77 }, decoded.orders[2].params)
		assert.same({ 1, 2, 3 }, decoded.orders[3].params)
		assert.same({ 10, 20, 30 }, decoded.orders[4].params)
		assert.same({ 10, 20, 30, 2 }, decoded.orders[5].params)
		assert.equal(255, #decoded.orders[6].params)
		assert.equal(5, echoesWith(world, "dropped"))
	end)

	it("drops an order with a param that is not a number or is infinite, with a warning", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)

		assert.is_false(outbox:Queue(1, CMD.MOVE, { 1, 0 / 0, 3 }, 0))
		assert.is_false(outbox:Queue(2, CMD.MOVE, math.huge, 0))
		assert.is_false(outbox:QueueGroup({ 3, 4 }, CMD.MOVE, { x = 1, y = -math.huge, z = 3 }, 0))

		assert.is_nil(flush(world, outbox))
		assert.equal(3, echoesWith(world, "is not finite"))
	end)

	it("sends at most 20 orders a message, in order, without losing or repeating any", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)
		for unitID = 1, 21 do
			outbox:Queue(unitID, CMD.MOVE, { unitID, 0, -unitID }, 0)
		end

		local messages = { flush(world, outbox, 30), flush(world, outbox, 31) }

		assert.is_nil(flush(world, outbox, 32))
		local all = {}
		for i, decoded in ipairs(messages) do
			assert.equal(i, decoded.seq)
			assert.equal(29 + i, decoded.frame)
			assert.equal(4, decoded.teamID)
			for _, order in ipairs(decoded.orders) do
				all[#all + 1] = order.unit
				assert.same({ order.unit, 0, -order.unit }, order.params)
			end
		end
		assert.equal(20, #messages[1].orders)
		assert.equal(1, #messages[2].orders)
		for unitID = 1, 21 do
			assert.equal(unitID, all[unitID])
		end
	end)

	it("keeps the orders of a group in one message", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)
		for unitID = 1, 15 do
			outbox:Queue(unitID, CMD.MOVE, nil, 0)
		end
		outbox:BeginGroup()
		for _ = 1, 6 do
			outbox:Queue(99, -300, 0, 0)
		end
		assert.is_true(outbox:EndGroup())
		outbox:Queue(100, CMD.STOP, nil, 0)

		local first = flush(world, outbox)
		local second = flush(world, outbox)

		assert.equal(15, #first.orders)
		assert.equal(7, #second.orders)
		assert.equal(99, second.orders[6].unit)
		assert.equal(100, second.orders[7].unit)
	end)

	it("drops a group of more than 20 records whole, with a warning, and leaves the queue as before it", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)
		outbox:Queue(100, CMD.STOP, nil, 0)
		outbox:BeginGroup()
		for _ = 1, 21 do
			outbox:Queue(99, -300, 0, 0)
		end

		assert.is_false(outbox:EndGroup())

		assert.equal(1, echoesWith(world, "group of 21 records"))
		assert.same({ 100 }, units(flush(world, outbox)))
		assert.is_nil(flush(world, outbox))
	end)

	it("drops a whole group when one of its orders is dropped", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)
		outbox:Queue(1, CMD.STOP, nil, 0)
		outbox:BeginGroup()
		outbox:Queue(2, CMD.MOVE, { 1, 2, 3 }, 0)
		outbox:Queue(2, CMD.MOVE, { x = 1 }, 0)
		outbox:Queue(2, CMD.MOVE, { 4, 5, 6 }, 0)
		assert.is_false(outbox:EndGroup())
		outbox:Queue(3, CMD.STOP, nil, 0)

		assert.same({ 1, 3 }, units(flush(world, outbox)))
		assert.equal(1, echoesWith(world, "dropped"))
	end)

	it("queues one command for several units as one group record", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)

		assert.is_true(outbox:QueueGroup({ 9, 3, 7 }, CMD.MOVE, { x = 1, y = 2, z = 3 }, { "shift" }))
		local decoded = flush(world, outbox)

		assert.equal(1, #decoded.orders)
		assert.same({
			unit = 65535,
			cmd = CMD.MOVE,
			options = CMD.OPT_SHIFT,
			params = { 1, 2, 3 },
			units = { 9, 3, 7 },
		}, decoded.orders[1])
	end)

	it("queues a group of one unit as an order, and nothing for no unit", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)

		assert.is_true(outbox:QueueGroup({ 9 }, CMD.STOP, nil, 0))
		assert.is_true(outbox:QueueGroup({}, CMD.STOP, nil, 0))
		local decoded = flush(world, outbox)

		assert.same({ { unit = 9, cmd = CMD.STOP, options = 0, params = {} } }, decoded.orders)
		assert.is_nil(flush(world, outbox))
	end)

	it("splits more than 255 units into records of 255, in order", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)

		assert.is_true(outbox:QueueGroup(range(1, 510), CMD.MOVE, { 5, 6, 7 }, 0))
		assert.is_true(outbox:QueueGroup(range(1000, 1254), CMD.STOP, nil, 0))
		local decoded = flush(world, outbox)

		assert.same({ 65535, 65535, 65535 }, units(decoded))
		assert.same(range(1, 255), decoded.orders[1].units)
		assert.same(range(256, 510), decoded.orders[2].units)
		assert.same({ 5, 6, 7 }, decoded.orders[2].params)
		assert.same(range(1000, 1254), decoded.orders[3].units)
		assert.is_nil(flush(world, outbox))
	end)

	it("counts a group as one record of the 20 in a message, and keeps the units of the ones that wait", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)
		for i = 1, 19 do
			outbox:Queue(i, CMD.STOP, nil, 0)
		end
		outbox:QueueGroup({ 21, 22, 23 }, CMD.MOVE, { 1, 2, 3 }, 0)
		outbox:QueueGroup({ 31, 32 }, CMD.MOVE, { 4, 5, 6 }, 0)
		outbox:Queue(40, CMD.STOP, nil, 0)

		local first = flush(world, outbox)
		local second = flush(world, outbox)

		assert.equal(20, #first.orders)
		assert.same({ 21, 22, 23 }, first.orders[20].units)
		assert.same({ { 65535, { 31, 32 }, { 4, 5, 6 } }, { 40 } }, {
			{ second.orders[1].unit, second.orders[1].units, second.orders[1].params },
			{ second.orders[2].unit },
		})
	end)

	it("writes only the units of the group, whatever the queue slot held before", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)
		outbox:QueueGroup({ 1, 2, 3, 4, 5 }, CMD.MOVE, { 1, 2, 3 }, 0)
		flush(world, outbox)

		outbox:QueueGroup({ 7, 8 }, CMD.STOP, nil, 0)
		local decoded = flush(world, outbox)

		assert.same({ 7, 8 }, decoded.orders[1].units)
	end)

	it("drops a unit ID that is not valid alone, with one warning, and a bad command whole", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)

		assert.is_false(outbox:QueueGroup({ 1, -1, 2, 65535, 3, 1.5 }, CMD.MOVE, nil, 0))
		assert.equal(1, echoesWith(world, "dropped"))
		assert.is_false(outbox:QueueGroup({ 4, 5 }, CMD.MOVE, { x = 1 }, 0))
		assert.is_false(outbox:QueueGroup({ 4, 5 }, 2 ^ 31, nil, 0))
		assert.equal(3, echoesWith(world, "dropped"))
		local decoded = flush(world, outbox)

		assert.same({ 1, 2, 3 }, decoded.orders[1].units)
		assert.equal(1, #decoded.orders)
	end)

	it("queues the 256th unit of a group as an order of its own", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)

		outbox:QueueGroup(range(1, 256), CMD.STOP, nil, 0)
		local decoded = flush(world, outbox)

		assert.same({ 65535, 256 }, units(decoded))
		assert.same(range(1, 255), decoded.orders[1].units)
	end)

	it("keeps a group inside BeginGroup and EndGroup together, and drops it whole with its bad command", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)
		for i = 1, 19 do
			outbox:Queue(i, CMD.STOP, nil, 0)
		end
		outbox:BeginGroup()
		outbox:QueueGroup({ 21, 22 }, CMD.MOVE, nil, 0)
		outbox:QueueGroup({ 23, 24 }, CMD.MOVE, nil, 0)
		assert.is_true(outbox:EndGroup())
		outbox:BeginGroup()
		outbox:Queue(30, CMD.STOP, nil, 0)
		outbox:QueueGroup({ 31, 32 }, CMD.MOVE, { x = 1 }, 0)
		assert.is_false(outbox:EndGroup())

		assert.equal(19, #flush(world, outbox).orders)
		assert.same({ 65535, 65535 }, units(flush(world, outbox)))
		assert.is_nil(flush(world, outbox))
	end)

	it("starts again from seq 1 with an empty queue after Reset", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)
		for unitID = 1, 30 do
			outbox:Queue(unitID, CMD.STOP, nil, 0)
		end
		flush(world, outbox)

		outbox:Reset()

		assert.is_nil(flush(world, outbox))
		outbox:Queue(5, CMD.STOP, nil, 0)
		local decoded = flush(world, outbox)
		assert.equal(1, decoded.seq)
		assert.same({ 5 }, units(decoded))
	end)

	it("sends nothing while the queue is empty", function()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(4)
		local sends = 0

		local result = outbox:Flush(1, function()
			sends = sends + 1
		end)

		assert.is_false(result)
		assert.equal(0, sends)
	end)
end)

describe("game:GiveOrder", function()
	local world, game, outbox, warnings

	before_each(function()
		world = loadOrders()
		game = world.game
		outbox = world.env.ShardOutbox(2)
		warnings = {}
		game.ai = {
			outbox = outbox,
			Warn = function(_, text)
				warnings[#warnings + 1] = text
			end,
		}
	end)

	it("'1-1' queues one command for one unit", function()
		assert.is_true(game:GiveOrder(11, CMD.GUARD, 12, 0, "1-1"))

		assert.same({ { unit = 11, cmd = CMD.GUARD, options = 0, params = { 12 } } }, flush(world, outbox).orders)
	end)

	it("'2-1' queues the commands of one unit together", function()
		for unitID = 1, 19 do
			outbox:Queue(unitID, CMD.STOP, nil, 0)
		end

		assert.is_true(game:GiveOrder(7, { -101, -101, -102 }, { 0, 0, 0 }, { 0, 0, { "shift" } }, "2-1"))

		assert.equal(19, #flush(world, outbox).orders)
		assert.same({
			{ unit = 7, cmd = -101, options = 0, params = { 0 } },
			{ unit = 7, cmd = -101, options = 0, params = { 0 } },
			{ unit = 7, cmd = -102, options = CMD.OPT_SHIFT, params = { 0 } },
		}, flush(world, outbox).orders)
	end)

	it("'1-2' queues one record for one command to every unit", function()
		assert.is_true(game:GiveOrder({ 3, 1, 2 }, CMD.MOVE, { x = 5, y = 6, z = 7 }, 0, "1-2"))

		assert.same(
			{ { unit = 65535, cmd = CMD.MOVE, options = 0, params = { 5, 6, 7 }, units = { 3, 1, 2 } } },
			flush(world, outbox).orders
		)
	end)

	it("'1-2' sends a call with more than 20 units whole, in one message", function()
		assert.is_true(game:GiveOrder(range(1, 40), CMD.STOP, nil, 0, "1-2"))

		local decoded = flush(world, outbox)

		assert.same(range(1, 40), decoded.orders[1].units)
		assert.is_nil(flush(world, outbox))
	end)

	it("'2-1' sends 20 commands in one message and drops 21 whole, with one warning", function()
		local commands = {}
		for i = 1, 21 do
			commands[i] = CMD.STOP
		end
		outbox:Queue(100, CMD.STOP, nil, 0)

		assert.is_false(game:GiveOrder(7, commands, nil, nil, "2-1"))
		assert.equal(1, echoesWith(world, "group of 21 records"))
		assert.same({ 100 }, units(flush(world, outbox)))
		assert.is_nil(flush(world, outbox))

		commands[21] = nil
		assert.is_true(game:GiveOrder(7, commands, nil, nil, "2-1"))
		assert.equal(20, #flush(world, outbox).orders)
		assert.is_nil(flush(world, outbox))
	end)

	it("'1-2' sends 5100 units as 20 records in one message and drops 5101 whole", function()
		assert.is_true(game:GiveOrder(range(1, 5100), CMD.STOP, nil, 0, "1-2"))
		local decoded = flush(world, outbox)
		assert.equal(20, #decoded.orders)
		assert.same(range(4846, 5100), decoded.orders[20].units)
		assert.is_nil(flush(world, outbox))

		assert.is_false(game:GiveOrder(range(1, 5101), CMD.STOP, nil, 0, "1-2"))
		assert.equal(1, echoesWith(world, "group of 21 records"))
		assert.is_nil(flush(world, outbox))
	end)

	it("'1-2' drops the units that are not valid and says so", function()
		assert.is_false(game:GiveOrder({ 3, 65535, 2 }, CMD.MOVE, nil, 0, "1-2"))

		assert.same({ 3, 2 }, flush(world, outbox).orders[1].units)
	end)

	it("'2-2' gives the i-th command to the i-th unit, up to the shorter array", function()
		local commands = { CMD.FIGHT, CMD.ATTACK, CMD.MOVE }

		assert.is_true(game:GiveOrder({ 1, 2 }, commands, { { 1, 2, 3 }, 9 }, { 0, { "shift" } }, "2-2"))

		assert.same({
			{ unit = 1, cmd = CMD.FIGHT, options = 0, params = { 1, 2, 3 } },
			{ unit = 2, cmd = CMD.ATTACK, options = CMD.OPT_SHIFT, params = { 9 } },
		}, flush(world, outbox).orders)
	end)

	it("drops a '1-2' call with an array of commands, with a warning", function()
		assert.is_false(game:GiveOrder({ 1, 2 }, { CMD.FIGHT, CMD.FIGHT }, { 1, 2 }, { 0, 0 }, "1-2"))

		assert.is_nil(flush(world, outbox))
		assert.equal(1, #warnings)
	end)

	it("warns about an unknown method", function()
		assert.is_false(game:GiveOrder(1, CMD.STOP, nil, 0, "3-1"))

		assert.is_nil(flush(world, outbox))
		assert.equal(1, #warnings)
	end)

	it("warns once and queues nothing without an outbox", function()
		game.ai.outbox = nil

		assert.is_false(game:GiveOrder(1, CMD.STOP, nil, 0, "1-1"))
		assert.is_false(game:GiveOrder(2, CMD.STOP, nil, 0, "1-1"))

		assert.equal(1, #warnings)
	end)
end)

describe("game:GiveOrder timeout", function()
	local function setup()
		local world = loadOrders()
		local outbox = world.env.ShardOutbox(2)
		world.game.ai = { outbox = outbox }
		return world, outbox
	end

	local function timeouts(decoded)
		local list = {}
		for i, order in ipairs(decoded.orders) do
			list[i] = order.timeout or 0
		end
		return list
	end

	it("sends the timeout of one order and of one command for several units", function()
		local world, outbox = setup()

		assert.is_true(world.game:GiveOrder(5, CMD.MOVE, { 1, 2, 3 }, 0, "1-1", 900))
		assert.is_true(world.game:GiveOrder({ 6, 7 }, CMD.STOP, nil, 0, "1-2", 901))
		assert.is_true(world.game:GiveOrder(8, CMD.STOP, nil, 0, "1-1"))

		assert.same({ 900, 901, 0 }, timeouts(flush(world, outbox)))
	end)

	it("takes with '2-1' and '2-2' one timeout for all or one per command", function()
		local world, outbox = setup()

		assert.is_true(world.game:GiveOrder(5, { CMD.STOP, CMD.STOP }, nil, nil, "2-1", 900))
		assert.is_true(world.game:GiveOrder(5, { CMD.STOP, CMD.STOP }, nil, nil, "2-1", { 901, 902 }))
		assert.is_true(world.game:GiveOrder({ 6, 7 }, { CMD.STOP, CMD.STOP }, nil, nil, "2-2", 903))
		assert.is_true(world.game:GiveOrder({ 6, 7 }, { CMD.STOP, CMD.STOP }, nil, nil, "2-2", { [2] = 904 }))

		assert.same({ 900, 900, 901, 902, 903, 903, 0, 904 }, timeouts(flush(world, outbox)))
	end)

	it("keeps the timeouts of every record of a large group and of the orders that wait", function()
		local world, outbox = setup()

		world.game:GiveOrder(range(1, 300), CMD.STOP, nil, 0, "1-2", 900)
		for unitID = 1, 20 do
			world.game:GiveOrder(unitID, CMD.STOP, nil, 0, "1-1", 1000 + unitID)
		end

		local first, second = flush(world, outbox), flush(world, outbox)
		assert.equal(900, first.orders[1].timeout)
		assert.equal(900, first.orders[2].timeout)
		assert.same({ 1019, 1020 }, timeouts(second))
	end)

	it("drops an order whose timeout is not a game frame", function()
		local world, outbox = setup()

		assert.is_false(world.game:GiveOrder(5, CMD.STOP, nil, 0, "1-1", -1))
		assert.is_false(world.game:GiveOrder(5, CMD.STOP, nil, 0, "1-1", 1.5))
		assert.is_false(world.game:GiveOrder({ 6, 7 }, CMD.STOP, nil, 0, "1-2", { 900 }))
		assert.is_false(world.game:GiveOrder(5, { CMD.STOP, CMD.STOP }, nil, nil, "2-1", { 900, "x" }))

		assert.is_nil(flush(world, outbox))
		assert.equal(4, echoesWith(world, "dropped"))
	end)

	it("takes a timeout up to the last frame the engine can name, and drops one past it", function()
		local world, outbox = setup()

		assert.is_false(world.game:GiveOrder(5, CMD.STOP, nil, 0, "1-1", 2 ^ 31))
		assert.equal(1, echoesWith(world, "is not a game frame"))
		assert.is_true(world.game:GiveOrder(5, CMD.STOP, nil, 0, "1-1", 2 ^ 31 - 1))

		assert.equal(2 ^ 31 - 1, flush(world, outbox).orders[1].timeout)
	end)
end)
