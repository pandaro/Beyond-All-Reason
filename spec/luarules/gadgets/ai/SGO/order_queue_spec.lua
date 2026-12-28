---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- OrderQueue: a queue of commands longer than a message of the outbox goes in parts; an order that the outbox refuses
-- leaves no trace of an order given
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local RECORDS = 20 -- the records of a message of the outbox

describe("SGO OrderQueue", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table
	local SQUAD, unit ---@type table, table
	local TIMEOUT = 5000

	-- a queue of count MOVE to the unit, from 110, 300 to the east, one every 10 elmos: whether it was taken
	local function road(count)
		local CMDS, PARAMS, OPTS = {}, {}, {}
		for k = 1, count do
			CMDS[k], PARAMS[k], OPTS[k] = CMD.MOVE, { 100 + 10 * k, 0, 300 }, k > 1 and CMD.OPT_SHIFT or 0
		end
		return unit:GiveQueue(CMDS, PARAMS, OPTS, TIMEOUT)
	end

	-- the 2-1 orders to the unit, from the n-th on
	local function queuesOf(unitID, from)
		local found = {}
		for _, order in ipairs(world.orders) do
			if order.unit == unitID and order.method == "2-1" then
				found[#found + 1] = order
			end
		end
		return { table.unpack(found, from or 1) }
	end

	-- the x of every MOVE of the orders
	local function xsOf(ORDERS)
		local xs = {}
		for _, order in ipairs(ORDERS) do
			for n, command in ipairs(order.commands) do
				if command == CMD.MOVE then
					xs[#xs + 1] = order.params[n][1]
				end
			end
		end
		return xs
	end

	-- the commands of the queue of the unit not given yet
	local function waiting()
		local REST = unit.REST_QUEUE
		return REST and REST.count > 0 and REST.count - REST.next + 1 or 0
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		unit = M.unit("armpw")
		SQUAD = M.squadOf(unit)
	end)

	describe("a long queue", function()
		it("a road of 45 turns goes in three parts, in order, with no turn lost", function()
			assert.is_true(road(45))
			local ORDERS = queuesOf(unit.id)
			assert.same({ 1, RECORDS, 0 }, { #ORDERS, #ORDERS[1].commands, ORDERS[1].options[1] })
			assert.equal(TIMEOUT, ORDERS[1].timeout)
			local idles = 0
			militarytm.Idle = function()
				idles = idles + 1
			end
			M.moveTo({ unit }, 100 + 10 * 20, 300) -- at the end of the first part
			unit:OwnerIdle()
			M.moveTo({ unit }, 100 + 10 * 40, 300)
			unit:OwnerIdle()
			ORDERS = queuesOf(unit.id)
			assert.same(
				{ 3, RECORDS, RECORDS, 5 },
				{ #ORDERS, #ORDERS[1].commands, #ORDERS[2].commands, #ORDERS[3].commands }
			)
			local want = {}
			for k = 1, 45 do
				want[k] = 100 + 10 * k
			end
			assert.same(want, xsOf(ORDERS))
			assert.same({ TIMEOUT, TIMEOUT }, { ORDERS[2].timeout, ORDERS[3].timeout })
			assert.equal(0, idles) -- MilitaryTM heard of no idle
			M.moveTo({ unit }, 100 + 10 * 45, 300)
			unit:OwnerIdle() -- nothing waits: the idle is for MilitaryTM
			assert.same({ 3, 1 }, { #queuesOf(unit.id), idles })
			assert.equal(0, waiting())
		end)

		it("a queue that fits goes whole, and nothing waits", function()
			road(RECORDS)
			local ORDERS = queuesOf(unit.id)
			assert.same({ 1, RECORDS, 0 }, { #ORDERS, #ORDERS[1].commands, waiting() })
		end)

		it("idle away from the end of the part: the rest is dropped", function()
			road(45)
			M.moveTo({ unit }, 100 + 10 * 20, 300 + 300) -- more than a cell away
			unit:OwnerIdle()
			assert.same({ 1, 0 }, { #queuesOf(unit.id), waiting() })
		end)

		it("past the timeout of the queue the rest is dropped", function()
			road(45)
			M.moveTo({ unit }, 100 + 10 * 20, 300)
			world.frame = TIMEOUT
			unit:OwnerIdle()
			assert.same({ 1, 0 }, { #queuesOf(unit.id), waiting() })
		end)

		it("a new queue drops the rest of the old one", function()
			road(45)
			road(2)
			assert.equal(0, waiting())
			M.moveTo({ unit }, 100 + 10 * 20, 300)
			unit:OwnerIdle()
			assert.equal(2, #queuesOf(unit.id))
		end)

		it("the rest keeps every parameter of its commands, and none of an older queue", function()
			local build = -world.ids.armsolar
			local CMDS, PARAMS, OPTS = {}, {}, {}
			for k = 1, RECORDS + 1 do
				CMDS[k], PARAMS[k], OPTS[k] = CMD.MOVE, { 100 + 10 * k, 0, 300 }, k > 1 and CMD.OPT_SHIFT or 0
			end
			CMDS[RECORDS + 1], PARAMS[RECORDS + 1] = build, { 400, 0, 300, 2 }
			M.moveTo({ unit }, 100 + 10 * RECORDS, 300)
			unit:GiveQueue(CMDS, PARAMS, OPTS, TIMEOUT)
			unit:OwnerIdle()
			local ORDERS = queuesOf(unit.id)
			assert.same({ build, { 400, 10, 300, 2 } }, { ORDERS[2].commands[1], ORDERS[2].params[1] })
			road(RECORDS + 1)
			unit:OwnerIdle()
			ORDERS = queuesOf(unit.id)
			assert.same({ 100 + 10 * (RECORDS + 1), 10, 300 }, ORDERS[4].params[1])
		end)

		it("a lot of a lab beyond a message: the rest when the lab is idle", function()
			SgoTeam.place(world, 600, "armlab", M.cell(2, 2), 432, 432)
			local labB = SgoTeam.arrived(world, 600, "LabsB")
			local mark = #queuesOf(600) -- the lab ready asked a lot of its own
			labB:Order(world.ids.armpw, 25)
			labB:OwnerIdle()
			local ORDERS = queuesOf(600, mark + 1)
			assert.same({ 2, RECORDS, 5 }, { #ORDERS, #ORDERS[1].commands, #ORDERS[2].commands })
			assert.same({ -world.ids.armpw, -world.ids.armpw }, { ORDERS[1].commands[1], ORDERS[2].commands[5] })
		end)
	end)

	describe("an order refused", function()
		it("a queue refused: false, a line for the unit, nothing waits", function()
			world.refuseOrders = true
			assert.is_false(road(45))
			assert.equal(0, waiting())
			assert.equal(1, #M.lines("%[SGO order%] refused team=1 .* who=MilitaryB id=" .. unit.id))
		end)

		it("an order to a squad refused: false, nothing counted, a line for the squad", function()
			local orders, timeout = militarytm.orders, SQUAD.timeout
			world.refuseOrders = true
			M.nextTurn()
			assert.is_false(militarytm:OrderSquad(SQUAD, CMD.FIGHT, 500, 500))
			assert.same({ orders, timeout }, { militarytm.orders, SQUAD.timeout })
			assert.equal(1, #M.lines("%[SGO order%] refused .* who=squad id=" .. SQUAD.id .. " cmd=" .. CMD.FIGHT))
			world.refuseOrders = false
			assert.is_true(militarytm:OrderSquad(SQUAD, CMD.FIGHT, 500, 500))
			assert.equal(orders + 1, militarytm.orders)
		end)

		it("the line is off with its switch", function()
			world.env.DebugGM.LINES.order = false
			world.refuseOrders = true
			road(3)
			assert.equal(0, #M.lines("%[SGO order%]"))
			world.env.DebugGM.LINES.order = true
		end)
	end)
end)
