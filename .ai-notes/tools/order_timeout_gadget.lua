-- Control of the order timeout in the engine (T72): real binary messages go through a relay of its own, then the
-- frames of UnitIdle are watched. Copied to luarules/gadgets/ by run_order_timeout.sh, never committed there.

local gadget = gadget ---@type Gadget

function gadget:GetInfo()
	return {
		name = "Shard order timeout",
		desc = "Checks the timeout of the orders of the relay",
		author = "Shard",
		date = "December 2026",
		license = "GNU GPL, v2 or later",
		layer = 0,
		enabled = true,
	}
end

local TAG = "[SHARD-TIMEOUT]"

if not gadgetHandler:IsSyncedCode() then
	function gadget:GameFrame(frame)
		if frame >= 320 then
			Spring.SendCommands("quitforce")
		end
	end
	return
end

local RUNTIME_PATH = "luarules/gadgets/ai/shard_runtime/"
local OrderCodec = VFS.Include(RUNTIME_PATH .. "ordercodec.lua")
local Relay = VFS.Include(RUNTIME_PATH .. "loader/relay.lua")

local START, CHECK = 30, 300
local units, idle, popped = {}, {}, {}

local function far(offset)
	return { Game.mapSizeX / 2 + offset, 0, Game.mapSizeZ / 2 + offset }
end

local function move(unitID, offset, timeout, options)
	return OrderCodec.PackOrder(unitID, CMD.MOVE, options or 0, far(offset), 3, timeout)
end

local function setup(frame)
	local x, _, z = Spring.GetTeamStartPosition(0)
	---@cast x number
	---@cast z number
	for i, name in ipairs({ "single", "array", "group1", "group2", "none", "expired", "queue" }) do
		local px, pz = x + 80 * i, z
		units[name] = Spring.CreateUnit("armpw", px, Spring.GetGroundHeight(px, pz), pz, 0, 0)
	end
	local limit = frame + 60
	local records = {
		move(units.single, 0, limit),
		move(units.array, 0, limit),
		move(units.array, 200, limit + 30, CMD.OPT_SHIFT),
		OrderCodec.PackGroup(CMD.MOVE, 0, far(0), 3, { units.group1, units.group2 }, 2, limit),
		move(units.none, 0, nil),
		move(units.expired, 0, frame),
		move(units.queue, 0, limit),
		move(units.queue, 200, nil, CMD.OPT_SHIFT),
	}
	Relay.Setup(function()
		return 0
	end, { [0] = true })
	Relay.Receive(OrderCodec.PackHeader(0, 1, frame, #records) .. table.concat(records), 0)
	for name, unitID in pairs(units) do
		Spring.Echo(TAG, name, "commands", Spring.GetUnitCommandCount(unitID))
	end
	Spring.Echo(TAG, "sent at frame", frame, "timeout", limit)
end

function gadget:UnitIdle(unitID)
	for name, id in pairs(units) do
		if id == unitID and idle[name] == nil then
			idle[name] = Spring.GetGameFrame()
		end
	end
end

local function check()
	local failed = 0
	local function expect(name, limit)
		local frame = idle[name]
		local ok
		if limit == nil then
			ok = frame == nil
		else
			ok = frame ~= nil and frame > limit and frame <= limit + 32
		end
		failed = failed + (ok and 0 or 1)
		Spring.Echo(TAG, ok and "ok" or "FAILED", name, "timeout", tostring(limit), "idle at", tostring(frame))
	end
	expect("single", START + 60)
	expect("array", START + 90)
	expect("group1", START + 60)
	expect("group2", START + 60)
	expect("none", nil)
	expect("expired", nil)
	local ok = popped.queue ~= nil and popped.queue > START + 60 and popped.queue <= START + 92 and idle.queue == nil
	failed = failed + (ok and 0 or 1)
	Spring.Echo(TAG, ok and "ok" or "FAILED", "queue goes on at", tostring(popped.queue))
	Spring.Echo(TAG, "SUMMARY", failed, "failed")
	Relay.WriteCounters()
end

function gadget:GameFrame(frame)
	if frame == START then
		setup(frame)
	elseif frame > START and popped.queue == nil and Spring.GetUnitCommandCount(units.queue) == 1 then
		popped.queue = frame
	end
	if frame == CHECK then
		check()
	end
end
