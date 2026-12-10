---@diagnostic disable: undefined-field, need-check-nil, inject-field, param-type-mismatch, redundant-parameter
---@diagnostic disable: missing-return, missing-return-value, missing-fields, call-non-callable

local newVFS = require("spec/support/fake_vfs")

local LOADER_PATH = "luarules/gadgets/ai_shard_loader.lua"
local CODEC_PATH = "luarules/gadgets/ai/shard_runtime/ordercodec.lua"

local CMD_STOP = 0
local CMD_MOVE = 10
local CMD_GUARD = 25
local OPT_SHIFT = 32

-- Teams 0 and 1 are STAI in ally team 0, team 2 is STAI in ally team 1, team 3 is a human in ally team 0.
-- Lobby hosts: player 0 added teams 0 and 1, player 1 added team 2.
local function defaultWorld()
	return {
		frame = 1000,
		teams = {
			[0] = { allyId = 0, luaAI = "STAI", host = 0 },
			[1] = { allyId = 0, luaAI = "STAI", host = 0 },
			[2] = { allyId = 1, luaAI = "STAI", host = 1 },
			[3] = { allyId = 0 },
		},
		players = {
			[0] = { active = true, spectator = false, allyId = 0 },
			[1] = { active = true, spectator = false, allyId = 1 },
			[2] = { active = true, spectator = false, allyId = 0 },
			[5] = { active = true, spectator = true, allyId = 0 },
		},
		units = { [100] = 0, [101] = 0, [200] = 1, [300] = 2 },
	}
end

-- Loads ai_shard_loader.lua as synced code over a fake engine and returns what it did.
local function loadLoader(world)
	world = world or defaultWorld()
	local recorded = { orders = {}, groups = {}, arrays = {}, toUnsynced = {}, rulesParams = {}, echoes = {} }
	local env = setmetatable({}, { __index = _G })
	local teamIDs = {}
	for teamID in pairs(world.teams) do
		teamIDs[#teamIDs + 1] = teamID
	end
	table.sort(teamIDs)

	env.VFS = newVFS(env)
	env.VFS.FileExists = function(path)
		for _, team in pairs(world.teams) do
			if team.luaAI and path == "luarules/gadgets/ai/" .. team.luaAI .. "/boot.lua" then
				return true
			end
		end
		return false
	end
	env.Game = { maxUnits = world.maxUnits or 32000 }
	env.gadget = {}
	env.gadgetHandler = {
		IsSyncedCode = function()
			return true
		end,
	}
	env.SendToUnsynced = function(...)
		recorded.toUnsynced[#recorded.toUnsynced + 1] = { ... }
	end
	env.Spring = {
		Echo = function(...)
			recorded.echoes[#recorded.echoes + 1] = table.concat({ ... }, " ")
		end,
		GetTeamList = function()
			return teamIDs
		end,
		GetTeamLuaAI = function(teamID)
			return world.teams[teamID].luaAI or ""
		end,
		GetTeamInfo = function(teamID)
			return teamID, 0, false, world.teams[teamID].luaAI ~= nil, "arm", world.teams[teamID].allyId
		end,
		GetAIInfo = function(teamID)
			return 0, "STAI", world.teams[teamID].host
		end,
		GetPlayerList = function()
			local list = {}
			for playerID in pairs(world.players) do
				list[#list + 1] = playerID
			end
			table.sort(list)
			return list
		end,
		GetPlayerInfo = function(playerID)
			local player = world.players[playerID]
			if player == nil then
				return nil
			end
			return "player" .. playerID, player.active, player.spectator, 0, player.allyId
		end,
		GetGameFrame = function()
			return world.frame
		end,
		SetTeamRulesParam = function(teamID, name, value, access)
			recorded.rulesParams[#recorded.rulesParams + 1] = { teamID, name, value, access.public }
		end,
		ValidUnitID = function(unitID)
			return world.units[unitID] ~= nil
		end,
		GetUnitTeam = function(unitID)
			return world.units[unitID]
		end,
		GiveOrderToUnit = function(unitID, cmdID, params, options, timeout)
			recorded.orders[#recorded.orders + 1] = { unit = unitID, cmds = { { cmdID, params, options, timeout } } }
		end,
		GiveOrderToUnitArray = function(unitIDs, cmdID, params, options, timeout)
			local copy = {}
			for i, unitID in ipairs(unitIDs) do
				copy[i] = unitID
			end
			recorded.groups[#recorded.groups + 1] = {
				units = copy,
				array = unitIDs,
				cmd = cmdID,
				params = params,
				options = options,
				timeout = timeout,
				after = #recorded.orders,
			}
		end,
		GiveOrderArrayToUnit = function(unitID, array)
			local cmds = {}
			for i, cmd in ipairs(array) do
				cmds[i] = { cmd[1], cmd[2], cmd[3], cmd[4] }
			end
			recorded.orders[#recorded.orders + 1] = { unit = unitID, cmds = cmds, array = array }
		end,
	}

	local chunk = assert(loadfile(LOADER_PATH))
	setfenv(chunk, env)
	recorded.loaded = chunk()
	recorded.gadget = env.gadget
	recorded.env = env
	recorded.codec = env.VFS.Include(CODEC_PATH)
	recorded.VFS = env.VFS
	recorded.world = world
	return recorded
end

-- A message from the orders { unitID, cmdID, params, options }.
local function message(loader, teamID, seq, frame, orders)
	local codec = loader.codec
	local pieces = { codec.PackHeader(teamID, seq, frame, #orders) }
	for i, order in ipairs(orders) do
		local params = order[3] or {}
		pieces[i + 1] = codec.PackOrder(order[1], order[2], order[4] or 0, params, #params)
	end
	return table.concat(pieces)
end

-- A message from records: { unitID, cmdID, params, options } is an order, { units = {...}, cmdID, params, options }
-- a group.
local function mixedMessage(loader, teamID, seq, frame, records)
	local codec = loader.codec
	local pieces = { codec.PackHeader(teamID, seq, frame, #records) }
	for i, record in ipairs(records) do
		if record.units then
			local params = record.params or {}
			pieces[i + 1] =
				codec.PackGroup(record.cmd, record.options or 0, params, #params, record.units, #record.units)
		else
			local params = record[3] or {}
			pieces[i + 1] = codec.PackOrder(record[1], record[2], record[4] or 0, params, #params)
		end
	end
	return table.concat(pieces)
end

local function receive(loader, playerID, text)
	return loader.gadget:RecvLuaMsg(text, playerID)
end

-- The reasons the relay rejected messages for, as Shutdown reports them.
local function rejections(loader)
	loader.gadget:Shutdown()
	local reasons = {}
	for _, line in ipairs(loader.echoes) do
		local count, reason = string.match(line, "^Shard relay: (%d+) messages rejected %((%w+)%)$")
		if reason then
			reasons[reason] = tonumber(count)
		end
	end
	return reasons
end

local function started(world)
	local loader = loadLoader(world)
	loader.gadget:Initialize()
	return loader
end

describe("Shard AI loader synced relay", function()
	it("runs with as many units as the order format can name, and not with one more", function()
		local world = defaultWorld()
		world.maxUnits = 65535
		assert.is_not_false(loadLoader(world).loaded)

		world.maxUnits = 65536
		local loader = loadLoader(world)
		assert.is_false(loader.loaded)
		assert.is_truthy(loader.echoes[#loader.echoes]:find("does not fit the order format", 1, true))
	end)

	it("gives the host's orders, consecutive orders of a unit in one array call that is emptied after", function()
		local loader = started()

		local accepted = receive(
			loader,
			0,
			message(loader, 0, 1, 1000, {
				{ 100, CMD_MOVE, { 10.5, -20, 30 }, OPT_SHIFT },
				{ 100, CMD_GUARD, { 101 } },
				{ 101, CMD_MOVE, { 1, 2, 3 } },
				{ 100, CMD_STOP },
			})
		)

		assert.is_true(accepted)
		local orders = loader.orders
		assert.equal(3, #orders)
		assert.equal(100, orders[1].unit)
		assert.same({ { CMD_MOVE, { 10.5, -20, 30 }, OPT_SHIFT }, { CMD_GUARD, 101, 0 } }, orders[1].cmds)
		assert.is_nil(next(orders[1].array))
		assert.same({ unit = 101, cmds = { { CMD_MOVE, { 1, 2, 3 }, 0 } } }, orders[2])
		assert.same({ unit = 100, cmds = { { CMD_STOP, nil, 0 } } }, orders[3])
		assert.equal(0, #loader.toUnsynced)
	end)

	it("reads an order without params at the end of the message", function()
		local loader = started()

		receive(
			loader,
			0,
			message(loader, 0, 1, 1000, { { 100, CMD_MOVE, { 1, 2, 3 } }, { 100, CMD_STOP, nil, OPT_SHIFT } })
		)

		assert.same({ { CMD_MOVE, { 1, 2, 3 }, 0 }, { CMD_STOP, nil, OPT_SHIFT } }, loader.orders[1].cmds)
	end)

	it("rejects a message from a player who does not host the team", function()
		local loader = started()

		assert.is_true(receive(loader, 1, message(loader, 0, 1, 1000, { { 100, CMD_STOP } })))
		assert.is_true(receive(loader, 0, message(loader, 2, 1, 1000, { { 300, CMD_STOP } })))
		assert.is_true(receive(loader, 0, message(loader, 3, 1, 1000, { { 100, CMD_STOP } })))

		assert.equal(0, #loader.orders)
		assert.same({ sender = 3 }, rejections(loader))
	end)

	-- seventeen STAI teams (one over the limit of 16); unit 500 is of the last one, team 17, hosted by player 1
	local function seventeenTeamsWorld()
		local world = defaultWorld()
		for teamID = 4, 17 do
			world.teams[teamID] = { allyId = teamID % 2, luaAI = "STAI", host = teamID % 2 }
		end
		world.units[500] = 17
		return world
	end

	it("rejects the messages of a team beyond the limit of AIs per type in the game, from its own host", function()
		local loader = started(seventeenTeamsWorld())

		assert.is_true(receive(loader, 1, message(loader, 17, 1, 1000, { { 500, CMD_STOP } })))

		assert.equal(0, #loader.orders)
		assert.same({ excluded = 1 }, rejections(loader))
	end)

	it("counts each AI type on its own in the relay", function()
		local world = seventeenTeamsWorld()
		world.teams[17].luaAI = "OtherAI"
		local loader = started(world)

		receive(loader, 1, message(loader, 17, 1, 1000, { { 500, CMD_STOP } }))

		assert.equal(1, #loader.orders)
		assert.same({}, rejections(loader))
	end)

	it("drops only the orders for units of another team or not valid, and reports how many", function()
		local loader = started()

		receive(
			loader,
			0,
			message(loader, 0, 1, 1000, {
				{ 100, CMD_STOP },
				{ 200, CMD_STOP },
				{ 200, CMD_MOVE, { 1, 2, 3 } },
				{ 999, CMD_STOP },
				{ 101, CMD_STOP },
			})
		)

		assert.same({ 100, 101 }, { loader.orders[1].unit, loader.orders[2].unit })
		assert.equal(2, #loader.orders)
		assert.same({ { "shard_relay_rejected", 0, 3 } }, loader.toUnsynced)
	end)

	it("gives a group to its valid units in one engine call, and reports the units it dropped", function()
		local loader = started()

		receive(
			loader,
			0,
			mixedMessage(loader, 0, 1, 1000, {
				{
					units = { 100, 200, 101, 999, 300 },
					cmd = CMD_MOVE,
					params = { 10.5, -20, 30 },
					options = OPT_SHIFT,
				},
			})
		)

		assert.equal(0, #loader.orders)
		assert.equal(1, #loader.groups)
		local group = loader.groups[1]
		assert.same({ 100, 101 }, group.units)
		assert.is_nil(group.array.n)
		assert.is_nil(next(group.array, 2))
		assert.equal(CMD_MOVE, group.cmd)
		assert.same({ 10.5, -20, 30 }, group.params)
		assert.equal(OPT_SHIFT, group.options)
		assert.same({ { "shard_relay_rejected", 0, 3 } }, loader.toUnsynced)
	end)

	it("gives a group of one unit and a group without params", function()
		local loader = started()

		receive(
			loader,
			0,
			mixedMessage(loader, 0, 1, 1000, {
				{ units = { 101 }, cmd = CMD_STOP },
				{ units = { 100 }, cmd = CMD_GUARD, params = { 101 } },
			})
		)

		assert.same({ 101 }, loader.groups[1].units)
		assert.is_nil(loader.groups[1].params)
		assert.same({ 100 }, loader.groups[2].units)
		assert.equal(101, loader.groups[2].params)
		assert.equal(0, #loader.toUnsynced)
	end)

	it("calls the engine for nothing from a group without a unit of the team", function()
		local loader = started()

		receive(
			loader,
			0,
			mixedMessage(loader, 0, 1, 1000, {
				{ units = { 200, 999, 300 }, cmd = CMD_STOP },
				{ units = {}, cmd = CMD_STOP },
			})
		)

		assert.equal(0, #loader.groups)
		assert.same({ { "shard_relay_rejected", 0, 3 } }, loader.toUnsynced)
	end)

	it("gives orders and groups in the order of the message, each unit of an order checked again", function()
		local loader = started()

		receive(
			loader,
			0,
			mixedMessage(loader, 0, 1, 1000, {
				{ 100, CMD_MOVE, { 1, 2, 3 } },
				{ 100, CMD_STOP, nil, OPT_SHIFT },
				{ units = { 100, 101 }, cmd = CMD_GUARD, params = { 7 } },
				{ 100, CMD_STOP },
				{ 101, CMD_STOP },
			})
		)

		assert.equal(3, #loader.orders)
		assert.equal(2, #loader.orders[1].cmds)
		assert.same({ 100, 101 }, { loader.orders[2].unit, loader.orders[3].unit })
		assert.equal(1, loader.groups[1].after)
		assert.equal(1, #loader.groups)
	end)

	it("rejects a group of more than 255 units whole, and reads on after it", function()
		local loader = started()
		local many = {}
		for i = 1, 256 do
			many[i] = 100
		end

		receive(
			loader,
			0,
			mixedMessage(loader, 0, 1, 1000, {
				{ units = many, cmd = CMD_STOP },
				{ units = { 101 }, cmd = CMD_STOP },
			})
		)

		assert.equal(1, #loader.groups)
		assert.same({ 101 }, loader.groups[1].units)
		assert.same({ { "shard_relay_rejected", 0, 256 } }, loader.toUnsynced)
	end)

	it("gives a group of 255 units", function()
		local loader = started()
		local many = {}
		for i = 1, 255 do
			many[i] = 100 + i % 2
		end

		receive(loader, 0, mixedMessage(loader, 0, 1, 1000, { { units = many, cmd = CMD_STOP } }))

		assert.equal(255, #loader.groups[1].units)
		assert.equal(0, #loader.toUnsynced)
	end)

	it("gives the records before a group cut short and reports the rest as rejected", function()
		local loader = started()
		local text = mixedMessage(loader, 0, 1, 1000, {
			{ 100, CMD_STOP },
			{ units = { 100, 101, 100 }, cmd = CMD_MOVE, params = { 1, 2, 3 } },
			{ 101, CMD_STOP },
		})

		receive(loader, 0, string.sub(text, 1, #text - 12 - 2))

		assert.equal(1, #loader.orders)
		assert.equal(0, #loader.groups)
		assert.same({ { "shard_relay_rejected", 0, 2 } }, loader.toUnsynced)
	end)

	it("counts a group as one of the 20 records of a message, and its units as given orders", function()
		local loader = started()
		local records = {}
		for i = 1, 20 do
			records[i] = { units = { 100, 101 }, cmd = CMD_STOP }
		end
		local tooMany = {}
		for i = 1, 21 do
			tooMany[i] = records[1]
		end

		receive(loader, 0, mixedMessage(loader, 0, 1, 1000, records))
		receive(loader, 0, mixedMessage(loader, 0, 2, 1000, tooMany))

		assert.equal(20, #loader.groups)
		assert.same({ count = 1 }, rejections(loader))
		local lines = table.concat(loader.echoes, "\n")
		assert.is_not_nil(string.find(lines, "Shard relay: 2 messages, 40 orders given, 0 orders rejected", 1, true))
		assert.is_not_nil(string.find(lines, "Shard relay: 20 groups given", 1, true))
	end)

	it("rejects a seq that is not above the last accepted one", function()
		local loader = started()

		receive(loader, 0, message(loader, 0, 5, 1000, { { 100, CMD_STOP } }))
		receive(loader, 0, message(loader, 0, 5, 1000, { { 100, CMD_STOP } }))
		receive(loader, 0, message(loader, 0, 4, 999, { { 100, CMD_STOP } }))

		assert.equal(1, #loader.orders)
		assert.same({ seq = 2 }, rejections(loader))
	end)

	it("rejects an emission frame in the future or older than 900 frames", function()
		local loader = started()

		receive(loader, 0, message(loader, 0, 1, 1001, { { 100, CMD_STOP } }))
		receive(loader, 0, message(loader, 0, 2, 99, { { 100, CMD_STOP } }))
		receive(loader, 0, message(loader, 0, 3, 100, { { 100, CMD_STOP } }))

		assert.equal(1, #loader.orders)
		assert.same({ frame = 2 }, rejections(loader))
	end)

	it("accepts two messages per emission frame, and a new emission frame in the same game frame", function()
		local loader = started()

		for seq = 1, 3 do
			receive(loader, 0, message(loader, 0, seq, 999, { { 100, CMD_STOP } }))
		end
		receive(loader, 0, message(loader, 0, 4, 1000, { { 100, CMD_STOP } }))

		assert.equal(3, #loader.orders)
		assert.same({ rate = 1 }, rejections(loader))
	end)

	it("rejects a first message from the future", function()
		local loader = started()

		receive(loader, 0, message(loader, 0, 1, 1001, { { 100, CMD_STOP } }))

		assert.equal(0, #loader.orders)
		assert.same({ frame = 1 }, rejections(loader))
	end)

	it("rejects a first message older than 900 frames", function()
		local loader = started()

		receive(loader, 0, message(loader, 0, 1, 99, { { 100, CMD_STOP } }))

		assert.equal(0, #loader.orders)
		assert.same({ frame = 1 }, rejections(loader))
	end)

	it("rejects an emission frame below the last accepted one", function()
		local loader = started()

		receive(loader, 0, message(loader, 0, 1, 1000, { { 100, CMD_STOP } }))
		receive(loader, 0, message(loader, 0, 2, 999, { { 100, CMD_STOP } }))
		receive(loader, 0, message(loader, 0, 3, 1000, { { 100, CMD_STOP } }))

		assert.equal(2, #loader.orders)
		assert.same({ frame = 1 }, rejections(loader))
	end)

	it("does not count a message rejected for its size against the limit per emission frame", function()
		local loader = started()

		receive(loader, 0, message(loader, 0, 1, 1000, { { 100, CMD_STOP } }))
		receive(loader, 0, loader.codec.PackHeader(0, 2, 1000, 21))
		receive(loader, 0, message(loader, 0, 3, 1000, { { 101, CMD_STOP } }))

		assert.same({ 100, 101 }, { loader.orders[1].unit, loader.orders[2].unit })
		assert.same({ count = 1 }, rejections(loader))
	end)

	it("rejects a wrong version, a short header and more than 20 orders, and keeps all three", function()
		local loader = started()
		local VFS = loader.VFS
		local valid = message(loader, 0, 1, 1000, { { 100, CMD_STOP } })
		local wrongVersion = "AIFw" .. VFS.PackU8(2, 0) .. string.sub(valid, 7)

		assert.is_true(receive(loader, 0, wrongVersion))
		assert.is_true(receive(loader, 0, string.sub(valid, 1, 15)))
		assert.is_true(receive(loader, 0, loader.codec.PackHeader(0, 2, 1000, 21)))

		assert.equal(0, #loader.orders)
		assert.same({ version = 1, size = 1, count = 1 }, rejections(loader))
	end)

	it("accepts a message with 20 orders", function()
		local loader = started()
		local orders = {}
		for i = 1, 20 do
			orders[i] = { 100 + i % 2, CMD_STOP }
		end

		receive(loader, 0, message(loader, 0, 1, 1000, orders))

		assert.equal(20, #loader.orders)
		assert.same({}, rejections(loader))
	end)

	it("gives the orders before a cut one and reports the rest as rejected", function()
		local loader = started()
		local text =
			message(loader, 0, 1, 1000, { { 100, CMD_STOP }, { 101, CMD_MOVE, { 1, 2, 3 } }, { 101, CMD_STOP } })

		receive(loader, 0, string.sub(text, 1, #text - 13))

		assert.same({ unit = 100, cmds = { { CMD_STOP, nil, 0 } } }, loader.orders[1])
		assert.equal(1, #loader.orders)
		assert.same({ { "shard_relay_rejected", 0, 2 } }, loader.toUnsynced)
	end)

	it("passes the timeout of an order to the three engine calls, nothing for a timeout of 0", function()
		local loader = started()
		local codec = loader.codec
		local text = codec.PackHeader(0, 1, 1000, 5)
			.. codec.PackOrder(100, CMD_STOP, 0, nil, 0, 1001)
			.. codec.PackOrder(101, CMD_MOVE, 0, { 1, 2, 3 }, 3, 1060)
			.. codec.PackOrder(101, CMD_STOP, 32, nil, 0, 0)
			.. codec.PackGroup(CMD_STOP, 0, nil, 0, { 100, 101 }, 2, 1090)
			.. codec.PackGroup(CMD_STOP, 0, nil, 0, { 100, 101 }, 2)

		receive(loader, 0, text)

		assert.same({ { CMD_STOP, nil, 0, 1001 } }, loader.orders[1].cmds)
		assert.same({ { CMD_MOVE, { 1, 2, 3 }, 0, 1060 }, { CMD_STOP, nil, 32 } }, loader.orders[2].cmds)
		assert.equal(1090, loader.groups[1].timeout)
		assert.is_nil(loader.groups[2].timeout)
	end)

	it("rejects a record whose timeout is not after the current frame, and gives the others", function()
		local loader = started()
		local codec = loader.codec
		local text = codec.PackHeader(0, 1, 999, 5)
			.. codec.PackOrder(100, CMD_STOP, 0, nil, 0, 999)
			.. codec.PackGroup(CMD_STOP, 0, nil, 0, { 100, 101 }, 2, 998)
			.. codec.PackOrder(101, CMD_MOVE, 0, { 1, 2, 3 }, 3, 1000)
			.. codec.PackOrder(101, CMD_MOVE, 0, { 4, 5, 6 }, 3, 1001)
			.. codec.PackOrder(101, CMD_STOP, 0, nil, 0, 1)

		receive(loader, 0, text)

		assert.equal(1, #loader.orders)
		assert.same({ { CMD_MOVE, { 4, 5, 6 }, 0, 1001 } }, loader.orders[1].cmds)
		assert.equal(0, #loader.groups)
		assert.same({ { "shard_relay_rejected", 0, 5 } }, loader.toUnsynced)
	end)

	it("rejects a record whose timeout does not fit the engine's frame numbers", function()
		local loader = started()
		local codec = loader.codec
		local text = codec.PackHeader(0, 1, 1000, 2)
			.. codec.PackOrder(100, CMD_STOP, 0, nil, 0, 2 ^ 31)
			.. codec.PackOrder(101, CMD_STOP, 0, nil, 0, 2 ^ 31 - 1)

		receive(loader, 0, text)

		assert.same({ { unit = 101, cmds = { { CMD_STOP, nil, 0, 2 ^ 31 - 1 } } } }, loader.orders)
		assert.same({ { "shard_relay_rejected", 0, 1 } }, loader.toUnsynced)
	end)

	it("rejects an order or a group with a param that is not a number or is infinite", function()
		local loader = started()
		local codec = loader.codec
		local text = codec.PackHeader(0, 1, 1000, 5)
			.. codec.PackOrder(100, CMD_MOVE, 0, { 1, 0 / 0, 3 }, 3)
			.. codec.PackOrder(100, CMD_MOVE, 0, { math.huge }, 1)
			.. codec.PackGroup(CMD_MOVE, 0, { 1, 2, -math.huge }, 3, { 100, 101 }, 2)
			.. codec.PackOrder(101, CMD_MOVE, 0, { 1, 2, 3 }, 3)
			.. codec.PackGroup(CMD_MOVE, 0, { 4, 5, 6 }, 3, { 100, 101 }, 2)

		receive(loader, 0, text)

		assert.same({ { CMD_MOVE, { 1, 2, 3 }, 0 } }, loader.orders[1].cmds)
		assert.equal(1, #loader.orders)
		assert.equal(1, #loader.groups)
		assert.same({ 4, 5, 6 }, loader.groups[1].params)
		assert.same({ { "shard_relay_rejected", 0, 4 } }, loader.toUnsynced)
	end)

	it("leaves a message without the magic to other gadgets", function()
		local loader = started()

		assert.is_false(receive(loader, 0, "@Shard[STGO]&id:100[STGO]Shard@"))
		assert.is_false(receive(loader, 0, ""))
	end)
end)

describe("Shard AI loader host registry", function()
	local function hostParams(loader)
		local hosts = {}
		for _, param in ipairs(loader.rulesParams) do
			assert.equal("aiHostPlayer", param[2])
			assert.is_true(param[4])
			hosts[param[1]] = param[3]
		end
		return hosts
	end

	it("registers the lobby host of each ally team as a public team rules param", function()
		local loader = started()

		assert.same({ [0] = 0, [1] = 0, [2] = 1 }, hostParams(loader))
		assert.equal(0, #loader.toUnsynced)
	end)

	it("hands an ally team to its lowest active player when the host leaves, and the seq starts again", function()
		local world = defaultWorld()
		world.players[4] = { active = true, spectator = false, allyId = 0 }
		local loader = started(world)
		receive(loader, 0, message(loader, 0, 7, 1000, { { 100, CMD_STOP } }))

		world.players[0].active = false
		loader.gadget:PlayerRemoved(0, 1)

		assert.same({ [0] = 2, [1] = 2, [2] = 1 }, hostParams(loader))
		assert.same({ { "shard_host", 0, 2 }, { "shard_host", 1, 2 } }, loader.toUnsynced)
		receive(loader, 0, message(loader, 0, 8, 1000, { { 100, CMD_STOP } }))
		receive(loader, 2, message(loader, 0, 1, 1000, { { 101, CMD_STOP } }))
		assert.same({ 100, 101 }, { loader.orders[1].unit, loader.orders[2].unit })
		assert.equal(2, #loader.orders)
	end)

	it("falls back to any active player, then to a spectator, the lowest ID first", function()
		local world = defaultWorld()
		world.players = {
			[0] = { active = true, spectator = false, allyId = 0 },
			[1] = { active = true, spectator = false, allyId = 1 },
			[3] = { active = true, spectator = false, allyId = 1 },
			[7] = { active = true, spectator = true, allyId = 0 },
			[6] = { active = true, spectator = true, allyId = 1 },
		}
		local loader = started(world)

		world.players[0].active = false
		loader.gadget:PlayerRemoved(0, 1)
		assert.same({ [0] = 1, [1] = 1, [2] = 1 }, hostParams(loader))

		world.players[1].active = false
		world.players[3].active = false
		loader.gadget:PlayerRemoved(1, 1)
		assert.same({ [0] = 6, [1] = 6, [2] = 6 }, hostParams(loader))
	end)
end)

describe("Shard AI loader synced environment", function()
	it("leaves no function of the relay or the host registry in the gadget environment, nor in _G", function()
		local loader = started()
		local names = { "Relay", "Hosts", "RegisterHosts", "ChooseSuccessor", "AddOrder", "GiveOrders", "Reject" }
		for _, file in ipairs({ "relay", "hosts" }) do
			local exported = loader.VFS.Include("luarules/gadgets/ai/shard_runtime/loader/" .. file .. ".lua")
			for name in pairs(exported) do
				names[#names + 1] = name
			end
		end

		for _, name in ipairs(names) do
			assert.is_nil(loader.gadget[name], name .. " in the gadget")
			assert.is_nil(rawget(loader.env, name), name .. " in the gadget environment")
			assert.is_nil(rawget(_G, name), name .. " in _G")
		end
	end)
end)

describe("Shard AI loader start", function()
	it("deactivates itself without Shard AIs", function()
		local world = defaultWorld()
		for _, team in pairs(world.teams) do
			team.luaAI = nil
		end

		assert.is_false(loadLoader(world).loaded)
	end)
end)
