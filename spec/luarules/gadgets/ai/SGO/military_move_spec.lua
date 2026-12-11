---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_move.lua: what it does today, function by function
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local REACHED = 350

describe("SGO military_move", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, Move ---@type table, table, table
	local SQUAD, list, MISSION ---@type table, table, table

	-- the squad takes the mission in this mode, to 900, 100 by the turns of PATH (none: straight)
	local function go(mode, PATH)
		world.paths["900 100"] = PATH
		MISSION.mode = mode
		militarytm:assign(SQUAD, MISSION, false)
	end

	-- the squad on the mission goes again from 100, 100, in this mode, at the next turn (assign keeps a goal taken)
	local function again(mode, PATH)
		world.paths["900 100"] = PATH
		MISSION.mode = mode
		M.nextTurn()
		Move.Go(militarytm.squadstm, SQUAD, 100, 100)
	end

	-- the orders given since the mark, of this command
	local function since(mark, command)
		local LIST = {}
		for n = mark + 1, #world.orders do
			if world.orders[n].commands[1] == command then
				LIST[#LIST + 1] = world.orders[n]
			end
		end
		return LIST
	end

	-- a squad of 3 armpw and an armwar (the slowest) forming at 100, 100, and a mission made up to 900, 100
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		Move = world.env.MilitaryMove
		M.noAnchors()
		world.ai.placementtm.leastGround = 1000 -- no squad takes the base: they stay forming
		list = M.army(3)
		list[4] = M.unit("armwar")
		SQUAD = M.squadOf(list[1])
		MISSION = M.mission(100, 900, 100)
	end)

	describe("Go", function()
		it("fight: one FIGHT to the whole squad; move: one MOVE", function()
			go("fight")
			assert.same({ 4, "" }, { M.fightsTo(900, 100), SQUAD.phase })
			local mark = #world.orders
			again("move")
			assert.equal(4, #since(mark, CMD.MOVE))
			assert.same({ 900, 10, 100 }, since(mark, CMD.MOVE)[1].params[1])
		end)

		it("the mission's own way first: nothing more if it gives the order", function()
			function MISSION.Go()
				return true
			end
			go("fight")
			assert.equal(0, M.fightsTo(900, 100))
			function MISSION.Go()
				return false
			end
			again("fight")
			assert.equal(4, M.fightsTo(900, 100))
		end)

		it("steps and escort without a turn before the goal go as fight", function()
			go("steps")
			assert.same({ 4, "" }, { M.fightsTo(900, 100), SQUAD.phase })
			again("escort") -- the same FIGHT, that the squad has: not given again
			assert.same({ 4, "", 1 }, { M.fightsTo(900, 100), SQUAD.phase, militarytm.squadstm.sameOrders })
		end)

		it("steps: MOVE to the whole squad to the first turn; steps counts the turns, not the goal", function()
			go("steps", { 300, 600, 600, 600 })
			assert.same({ "steps", 2, 1 }, { SQUAD.phase, SQUAD.steps, SQUAD.step })
			assert.equal(4, #M.ordersOf(CMD.MOVE))
			assert.same({ 300, 10, 600 }, M.ordersOf(CMD.MOVE)[1].params[1])
		end)

		it("Steps: along waypoints already there, without a leader", function()
			SQUAD.STEPS[1], SQUAD.STEPS[2], SQUAD.STEPS[3], SQUAD.STEPS[4] = 500, 500, 900, 100
			SQUAD.leader = list[4]
			Move.Steps(militarytm.squadstm, SQUAD, 100, 100, 2)
			assert.same({ "steps", 1, 1, false }, { SQUAD.phase, SQUAD.steps, SQUAD.step, SQUAD.leader })
			assert.same({ 500, 10, 500 }, M.ordersOf(CMD.MOVE)[1].params[1])
		end)
	end)

	describe("the escort", function()
		it("the slowest leads; of two as slow, the one with more health; of two the same, the first", function()
			assert.equal(list[4], Move.slowest(SQUAD))
			world.DEFS[world.ids.armwar].speed = world.DEFS[world.ids.armpw].speed
			local hp = world.DEFS[world.ids.armwar].hp
			world.DEFS[world.ids.armwar].hp = world.DEFS[world.ids.armpw].hp - 1
			assert.equal(list[1], Move.slowest(SQUAD))
			world.DEFS[world.ids.armwar].hp = hp
			assert.equal(list[4], Move.slowest(SQUAD))
		end)

		it("the leader has the turns in its queue, one timeout for all; the others GUARD it, no timeout", function()
			go("escort", { 300, 600, 600, 600 })
			local serial = SQUAD.serial
			assert.same({ "escort", list[4], 2, 1 }, { SQUAD.phase, SQUAD.leader, SQUAD.steps, SQUAD.step })
			local queue = world.orders[1]
			assert.same({ list[4].id, "2-1" }, { queue.unit, queue.method })
			assert.same({ { 300, 10, 600 }, { 600, 10, 600 } }, queue.params)
			assert.equal(SQUAD.timeout, queue.timeout)
			local GUARDS = M.ordersOf(CMD.GUARD)
			assert.equal(3, #GUARDS)
			assert.same({ { list[4].id }, nil }, { GUARDS[1].params[1], GUARDS[1].timeout })
			M.nextTurn()
			Move.escort(militarytm.squadstm, SQUAD, 2) -- from the second turn: a shorter queue
			assert.same({ { { 600, 10, 600 } }, 2, serial + 1 }, { world.orders[5].params, SQUAD.step, SQUAD.serial })
		end)

		it("a leader alone has no one to GUARD it", function()
			for n = 1, 3 do
				list[n]:OwnerDead()
			end
			go("escort", { 300, 600, 600, 600 })
			assert.equal(0, #M.ordersOf(CMD.GUARD))
		end)

		it(
			"newLeader: the slowest of the others, from the turn closest to it; none placed, FIGHT from the centre",
			function()
				go("escort", { 300, 600, 600, 600 })
				M.nextTurn()
				M.moveTo(list, 550, 600)
				local mark = #world.orders
				list[4]:OwnerDead() -- Dead: a new leader at once
				assert.equal(list[1], SQUAD.leader)
				assert.same(
					{ list[1].id, { { 600, 10, 600 } } },
					{ world.orders[mark + 1].unit, world.orders[mark + 1].params }
				)
				M.nextTurn()
				for n = 1, 3 do
					world.units[list[n].id].x = nil
				end
				Move.newLeader(militarytm.squadstm, SQUAD) -- their units are gone
				assert.equal(3, M.fightsTo(900, 100))
				assert.equal("", SQUAD.phase)
			end
		)

		it("newLeader: the slowest that has a position, not one whose unit is gone (SGO 3, task 2)", function()
			go("escort", { 300, 600, 600, 600 })
			M.nextTurn()
			M.moveTo(list, 550, 600)
			world.units[list[4].id].x = nil -- the slowest has no position
			Move.newLeader(militarytm.squadstm, SQUAD)
			assert.equal(list[1], SQUAD.leader)
			assert.equal(0, M.fightsTo(900, 100))
		end)

		it("Dead after an order in the turn: the squad has no leader till the turn (Check)", function()
			go("escort", { 300, 600, 600, 600 })
			local mark = #world.orders
			list[4]:OwnerDead()
			assert.is_false(SQUAD.leader)
			assert.equal(mark, #world.orders)
			M.nextTurn()
			Move.Check(militarytm.squadstm, SQUAD)
			assert.equal(list[1], SQUAD.leader)
		end)

		it("the leader idle within REACHED of the last turn, after its last order, sends all to FIGHT", function()
			go("escort", { 300, 600, 600, 600 })
			M.nextTurn()
			M.moveTo(list, 600 + REACHED + 1, 600)
			assert.is_true(Move.Idle(militarytm.squadstm, SQUAD, list[1])) -- a guard: the movement takes it, no order
			list[4]:OwnerIdle()
			assert.equal(0, M.fightsTo(900, 100))
			M.moveTo(list, 600 + REACHED, 600)
			list[4].idleSerial = SQUAD.serial - 1 -- idle before its last order
			Move.checkLeader(militarytm.squadstm, SQUAD)
			assert.equal(0, M.fightsTo(900, 100))
			list[4]:OwnerIdle()
			assert.equal(4, M.fightsTo(900, 100))
			assert.equal("", SQUAD.phase)
		end)
	end)

	describe("as steps", function()
		it("checkStep: nothing till STEP_SHARE is idle at the turn; the next turn, then FIGHT from the last", function()
			go("steps", { 300, 600, 600, 600 })
			M.nextTurn()
			M.moveTo(list, 300, 600)
			Move.checkStep(militarytm.squadstm, SQUAD) -- nobody idle since the order
			assert.equal(4, #M.ordersOf(CMD.MOVE))
			for n = 1, 4 do
				list[n].idleSerial = SQUAD.serial
			end
			Move.checkStep(militarytm.squadstm, SQUAD)
			assert.same({ 2, 8 }, { SQUAD.step, #M.ordersOf(CMD.MOVE) })
			assert.same({ 600, 10, 600 }, M.ordersOf(CMD.MOVE)[8].params[1])
			M.moveTo(list, 600, 600)
			for n = 1, 4 do
				list[n].idleSerial = SQUAD.serial
			end
			Move.Check(militarytm.squadstm, SQUAD)
			assert.same({ 4, "" }, { M.fightsTo(900, 100), SQUAD.phase })
		end)

		it("Idle: the movement takes the unit on steps, escort and wait; not on the way to the goal", function()
			go("fight")
			assert.is_false(Move.Idle(militarytm.squadstm, SQUAD, list[1]))
			SQUAD.phase = "wait"
			assert.is_true(Move.Idle(militarytm.squadstm, SQUAD, list[1]))
			again("steps", { 300, 600 })
			assert.is_true(Move.Idle(militarytm.squadstm, SQUAD, list[1]))
		end)
	end)

	describe("a unit that joins", function()
		-- a new unit of the squad at 200, 200: the order it is given
		local function join()
			local late = M.unit("armpw", 200, 200)
			local mark = #world.orders
			Move.Join(militarytm.squadstm, SQUAD, late)
			return world.orders[mark + 1], late
		end

		it("goes to the goal as the mission, or to the turn of the steps, with its own timeout", function()
			go("fight")
			local order = join()
			assert.same({ CMD.FIGHT, { 900, 10, 100 }, "1-1" }, { order.commands[1], order.params[1], order.method })
			assert.equal(
				militarytm.squadstm:Timeout(world.DEFS[world.ids.armpw].speed, math.sqrt(700 ^ 2 + 100 ^ 2)),
				order.timeout
			)
			MISSION.mode = "move"
			assert.equal(CMD.MOVE, join().commands[1])
			again("steps", { 300, 600 })
			order = join()
			assert.same({ CMD.MOVE, { 300, 10, 600 } }, { order.commands[1], order.params[1] })
		end)

		it("GUARDs the leader of an escort, the builder of a guard; goes where a wait or a gather is", function()
			go("escort", { 300, 600 })
			local order = join()
			assert.same({ CMD.GUARD, list[4].id }, { order.commands[1], order.params[1][1] })
			SQUAD.phase, SQUAD.GOAL.builder = "guard", 77
			assert.equal(77, join().params[1][1])
			SQUAD.phase, SQUAD.waitX, SQUAD.waitZ = "gather", 400, 500
			order = join()
			assert.same({ CMD.MOVE, { 400, 10, 500 } }, { order.commands[1], order.params[1] })
		end)

		it("has no order if it is gone, or if the mission gives it its own", function()
			go("fight")
			local late = M.unit("armpw", 200, 200)
			world.units[late.id].x = nil
			local mark = #world.orders
			Move.Join(militarytm.squadstm, SQUAD, late)
			function MISSION.Join()
				return true
			end
			Move.Join(militarytm.squadstm, SQUAD, list[1])
			assert.equal(mark, #world.orders)
		end)
	end)
end)
