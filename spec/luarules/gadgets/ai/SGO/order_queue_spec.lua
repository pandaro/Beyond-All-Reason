---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- OrderQueue: a queue of commands longer than a message of the outbox goes in parts; an order that the outbox refuses
-- leaves no trace of an order given
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local RECORDS = 20 -- the records of a message of the outbox

describe("SGO OrderQueue", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, Move ---@type table, table, table
	local SQUAD, list, MISSION ---@type table, table, table

	-- the turns of a road to 900, 100 with count turns, from 110, 100 to the east and back west, one every 10 elmos
	local function road(count)
		local PATH = {}
		for k = 1, count do
			PATH[2 * k - 1], PATH[2 * k] = 100 + 10 * k, 300
		end
		return PATH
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

	-- the squad of 3 armpw and an armwar (the slowest, the leader) takes an escort to 900, 100 along PATH
	local function escort(PATH)
		world.paths["900 100"] = PATH
		MISSION.mode = "escort"
		militarytm:assign(SQUAD, MISSION, false)
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		Move = world.env.MilitaryMove
		M.noAnchors()
		world.ai.placementtm.leastGround = 1000
		list = M.army(3)
		list[4] = M.unit("armwar")
		SQUAD = M.squadOf(list[1])
		MISSION = M.mission(100, 900, 100)
	end)

	describe("a long queue", function()
		it("a road of 45 turns goes in three parts, in order, with no turn lost", function()
			escort(road(45))
			local leader = SQUAD.leader ---@type table
			assert.equal(list[4], leader)
			local ORDERS = queuesOf(leader.id)
			assert.same({ 1, RECORDS, 0 }, { #ORDERS, #ORDERS[1].commands, ORDERS[1].options[1] })
			assert.equal(SQUAD.timeout, ORDERS[1].timeout)
			local serial, phase = SQUAD.serial, SQUAD.phase
			M.moveTo({ leader }, 100 + 10 * 20, 300) -- at the end of the first part
			leader:OwnerIdle()
			M.moveTo({ leader }, 100 + 10 * 40, 300)
			leader:OwnerIdle()
			ORDERS = queuesOf(leader.id)
			assert.same(
				{ 3, RECORDS, RECORDS, 5 },
				{ #ORDERS, #ORDERS[1].commands, #ORDERS[2].commands, #ORDERS[3].commands }
			)
			local want = {}
			for k = 1, 45 do
				want[k] = 100 + 10 * k
			end
			assert.same(want, xsOf(ORDERS))
			assert.same({ SQUAD.timeout, SQUAD.timeout }, { ORDERS[2].timeout, ORDERS[3].timeout })
			assert.same({ serial, phase }, { SQUAD.serial, SQUAD.phase }) -- the squad heard of no idle
			M.moveTo({ leader }, 100 + 10 * 45, 300)
			leader:OwnerIdle() -- nothing waits: the idle is for MilitaryTM
			assert.equal(3, #queuesOf(leader.id))
			assert.equal(0, world.env.OrderQueue.Waiting(leader))
		end)

		it("a queue that fits goes whole, and nothing waits", function()
			escort(road(RECORDS))
			local ORDERS = queuesOf(list[4].id)
			assert.same({ 1, RECORDS, 0 }, { #ORDERS, #ORDERS[1].commands, world.env.OrderQueue.Waiting(list[4]) })
		end)

		it("idle away from the end of the part: the rest is dropped", function()
			escort(road(45))
			local leader = SQUAD.leader ---@type table
			M.moveTo({ leader }, 100 + 10 * 20, 300 + 300) -- more than a cell away
			leader:OwnerIdle()
			assert.same({ 1, 0 }, { #queuesOf(leader.id), world.env.OrderQueue.Waiting(leader) })
		end)

		it("past the timeout of the queue the rest is dropped", function()
			escort(road(45))
			local leader = SQUAD.leader ---@type table
			M.moveTo({ leader }, 100 + 10 * 20, 300)
			world.frame = SQUAD.timeout
			leader:OwnerIdle()
			assert.same({ 1, 0 }, { #queuesOf(leader.id), world.env.OrderQueue.Waiting(leader) })
		end)

		it("a new queue drops the rest of the old one", function()
			escort(road(45))
			local leader = SQUAD.leader ---@type table
			M.nextTurn()
			Move.escort(militarytm.squadstm, SQUAD, 44) -- two turns
			assert.equal(0, world.env.OrderQueue.Waiting(leader))
			M.moveTo({ leader }, 100 + 10 * 20, 300)
			leader:OwnerIdle()
			assert.equal(2, #queuesOf(leader.id))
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
		it("an escort refused leaves the squad with no order: no count, serial, timeout or phase", function()
			local orders, serial, timeout, phase = militarytm.squadstm.orders, SQUAD.serial, SQUAD.timeout, SQUAD.phase
			world.refuseOrders = true
			escort(road(3))
			assert.same(
				{ orders, serial, timeout, phase },
				{ militarytm.squadstm.orders, SQUAD.serial, SQUAD.timeout, SQUAD.phase }
			)
			assert.equal(0, #M.ordersOf(CMD.GUARD))
			assert.equal(1, #M.lines("%[SGO order%] refused team=1 .* who=MilitaryB id=" .. list[4].id))
		end)

		it("MilitaryTM:Order refused: false, nothing counted, a line for the squad", function()
			militarytm:assign(SQUAD, MISSION, false)
			local orders, serial, timeout = militarytm.squadstm.orders, SQUAD.serial, SQUAD.timeout
			world.refuseOrders = true
			M.nextTurn()
			assert.is_false(militarytm.squadstm:Order(SQUAD, CMD.FIGHT, 500, 500, 400))
			assert.same({ orders, serial, timeout }, { militarytm.squadstm.orders, SQUAD.serial, SQUAD.timeout })
			assert.equal(1, #M.lines("%[SGO order%] refused .* who=squad id=" .. SQUAD.id .. " cmd=" .. CMD.FIGHT))
			world.refuseOrders = false
			assert.is_true(militarytm.squadstm:Order(SQUAD, CMD.FIGHT, 500, 500, 400))
			assert.same({ orders + 1, serial + 1 }, { militarytm.squadstm.orders, SQUAD.serial })
		end)

		it("steps refused keep the step: the next turn tries the same one", function()
			world.paths["900 100"] = { 300, 100, 600, 100 }
			MISSION.mode = "steps"
			militarytm:assign(SQUAD, MISSION, false)
			assert.same({ "steps", 1 }, { SQUAD.phase, SQUAD.step })
			M.moveTo(list, 300, 100)
			world.refuseOrders = true
			M.nextTurn()
			M.idle(list)
			assert.equal(1, SQUAD.step)
			assert.equal(1, #M.lines("%[SGO order%] refused .* who=squad"))
		end)

		it("the line is off with its switch", function()
			world.env.DebugGM.LINES.order = false
			world.refuseOrders = true
			escort(road(3))
			assert.equal(0, #M.lines("%[SGO order%]"))
			world.env.DebugGM.LINES.order = true
		end)
	end)
end)
