---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- military_arc.lua: the rally point of an attack, the wait there and the arc around the target (order 32)
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local RALLY_TIMES = 2
local ARC_RANGE = 0.8
local ARC_SPACING = 3
local CIRCLE = 300

describe("SGO military_arc", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table
	local list, SQUAD ---@type table[], table
	local UNIT ---@type table armpw

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		militarytm.Circle = function()
			return CIRCLE
		end
		world.env.DebugGM.BLACKBOX = true
		list = M.army(3)
		SQUAD = M.squadOf(list[1])
		SQUAD.centreX, SQUAD.centreZ, SQUAD.timeout = 100, 100, 0
		UNIT = world.DEFS[world.ids.armpw]
		UNIT.radius = 12 -- of the unitDef in the game (ArmyGM)
	end)

	local function cell(x, z)
		return world.grid:RawPosToIndex(x, z)
	end

	local function queuesOf(unitID) -- the orders of the unit with a queue (MOVE, then FIGHT)
		local found = {}
		for _, order in ipairs(world.orders) do
			if order.unit == unitID and order.method == "2-1" then
				found[#found + 1] = order
			end
		end
		return found
	end

	describe("the rally point", function()
		it("is the first point back from the goal out of the threat and its circle from it", function()
			SQUAD.STEPS = { 900, 100 } -- straight to the goal
			world.threat[cell(900, 100)], world.threat[cell(600, 100)] = 50, 50
			local count = militarytm:Rally(SQUAD, 100, 100, 1)
			assert.equal(2, count)
			assert.near(900 - 4 * 800 / 7, SQUAD.STEPS[1], 1e-6) -- every half cell: 128 at most
			assert.same({ 100, 900, 100 }, { SQUAD.STEPS[2], SQUAD.STEPS[3], SQUAD.STEPS[4] })
		end)

		it("keeps the turns before it, and is where the squad is if every point has threat", function()
			SQUAD.STEPS = { 100, 600, 900, 600 } -- a turn, then the goal
			assert.equal(3, militarytm:Rally(SQUAD, 100, 100, 2)) -- no threat: its circle from the goal, after the turn
			assert.near(900 - 3 * 800 / 7, SQUAD.STEPS[3], 1e-6)
			assert.same(
				{ 100, 600, 600, 900, 600 },
				{ SQUAD.STEPS[1], SQUAD.STEPS[2], SQUAD.STEPS[4], SQUAD.STEPS[5], SQUAD.STEPS[6] }
			)
			for i = 1, world.grid.gridArea do
				world.threat[i] = 1
			end
			SQUAD.STEPS = { 100, 600, 900, 600 }
			assert.equal(2, militarytm:Rally(SQUAD, 100, 100, 2))
			assert.same({ 100, 100, 900, 600 }, SQUAD.STEPS)
		end)

		it("is none for the planes", function()
			SQUAD.mtype = "air"
			SQUAD.STEPS = { 900, 100 }
			assert.equal(1, militarytm:Rally(SQUAD, 100, 100, 1))
			assert.same({ 900, 100 }, SQUAD.STEPS)
		end)
	end)

	describe("the strike", function()
		before_each(function()
			SQUAD.GOAL = { x = 900, z = 600, blobId = 1 }
			SQUAD.leader = list[1]
		end)

		it("waits until all the units are within the circle from the leader, then the arc", function()
			M.moveTo(list, 500, 500, 3, 3) -- out of the circle
			local seen = #world.orders
			assert.is_true(militarytm:Strike(SQUAD))
			assert.same({ "rally", false, seen }, { SQUAD.phase, SQUAD.rallied or false, #world.orders })
			assert.is_true(SQUAD.timeout > SQUAD.rallyEnd)
			M.moveTo(list, 300, 300, 3, 3)
			world.frame = world.frame + 30
			assert.is_true(militarytm:Strike(SQUAD))
			assert.same({ "", "done" }, { SQUAD.phase, SQUAD.rallied })
			for n = 1, 3 do
				local ORDERS = queuesOf(list[n].id)
				assert.equal(1, #ORDERS)
				assert.same({ CMD.MOVE, CMD.FIGHT }, ORDERS[1].commands)
				assert.same({ 0, CMD.OPT_SHIFT }, ORDERS[1].options)
				assert.same({ 900, 600 }, { ORDERS[1].params[2][1], ORDERS[1].params[2][3] })
			end
			assert.equal(1, #M.lines("^%[SGO bb%] %d+ %d+ arc squad=%d+ units=3 .* rally=done wait=1$"))
		end)

		it("waits RALLY_TIMES the time of the slowest unit over the radius of the circle at most", function()
			M.moveTo(list, 900, 100, 3, 3)
			local moves = #M.ordersOf(CMD.MOVE)
			militarytm:Strike(SQUAD)
			local wait = math.floor(RALLY_TIMES * CIRCLE / UNIT.speed * 30)
			assert.equal(world.frame + wait, SQUAD.rallyEnd)
			world.frame = world.frame + wait - 1
			militarytm:Strike(SQUAD)
			assert.is_falsy(SQUAD.rallied)
			world.frame = world.frame + 1
			militarytm:Strike(SQUAD)
			assert.equal("expired", SQUAD.rallied)
			assert.equal(moves + 3, #M.ordersOf(CMD.MOVE))
		end)

		it("is one FIGHT for the planes", function()
			SQUAD.mtype = "air"
			assert.is_false(militarytm:Strike(SQUAD))
		end)
	end)

	describe("the arc", function()
		before_each(function()
			SQUAD.rallied = "done"
			SQUAD.GOAL = { x = 800, z = 400, blobId = 1 }
		end)

		local function placeOf(unitID) -- the MOVE of the last arc of the unit
			local ORDERS = queuesOf(unitID)
			local PARAMS = ORDERS[#ORDERS].params[1]
			return PARAMS[1], PARAMS[3]
		end

		it("is a row at ARC_RANGE of the shortest range, a step of ARC_SPACING the largest radius, by angle", function()
			M.moveTo(list, 500, 600, 1, 1) -- above the line from the target to the middle
			M.moveTo(list, 300, 400, 2, 2) -- on it
			M.moveTo(list, 500, 200, 3, 3) -- below
			SQUAD.centreX, SQUAD.centreZ = 433, 400
			assert.is_true(militarytm:Arc(SQUAD, world.frame))
			local radius, step = ARC_RANGE * UNIT.maxRange, ARC_SPACING * UNIT.radius
			local width = 2 * step / radius
			for n, angle in ipairs({ math.pi - width / 2, math.pi, math.pi + width / 2 }) do
				local x, z = placeOf(list[n].id)
				assert.near(800 + radius * math.cos(angle), x, 1e-6)
				assert.near(400 + radius * math.sin(angle), z, 1e-6)
			end
			local x1, z1 = placeOf(list[1].id)
			local x3, z3 = placeOf(list[3].id)
			assert.is_true(z3 < 400 and z1 > 400) -- nobody crosses: the unit above takes the place above
			assert.is_true(x1 < 800 and x3 < 800)
			assert.equal(radius, SQUAD.arcR)
		end)

		it("is at most a half circle: the step shrinks", function()
			for _ = 1, 22 do
				list[#list + 1] = M.unit("armpw")
			end
			SQUAD = M.squadOf(list[1])
			SQUAD.rallied, SQUAD.GOAL, SQUAD.centreX, SQUAD.centreZ = "done", { x = 800, z = 400, blobId = 1 }, 100, 400
			militarytm:Arc(SQUAD, world.frame)
			local radius = ARC_RANGE * UNIT.maxRange
			assert.is_true(24 * ARC_SPACING * UNIT.radius / radius > math.pi)
			assert.equal(1, #M.lines(" arc squad=%d+ units=25 radius=%d+ step=%d+ width=180 "))
		end)

		it("is given again only when the target moves more than half the radius, or changes", function()
			militarytm:Arc(SQUAD, world.frame)
			local seen = #world.orders
			SQUAD.GOAL.x = 800 + SQUAD.arcR / 2 - 1
			militarytm:Arc(SQUAD, world.frame)
			assert.equal(seen, #world.orders)
			SQUAD.GOAL.blobId = 2
			militarytm:Arc(SQUAD, world.frame)
			assert.equal(seen + 3, #world.orders)
			SQUAD.GOAL.x = SQUAD.GOAL.x + SQUAD.arcR / 2 + 1
			militarytm:Arc(SQUAD, world.frame)
			assert.equal(seen + 6, #world.orders)
		end)

		it("moves a place out of the map toward the target", function()
			SQUAD.GOAL.x, SQUAD.GOAL.z = 900, 40 -- by the edge: the arc goes out of the map
			SQUAD.centreX, SQUAD.centreZ = 900, 300
			militarytm:Arc(SQUAD, world.frame)
			for n = 1, 3 do
				local x, z = placeOf(list[n].id)
				assert.is_true(x > 0 and z > 0 and x < 1024 and z < 768)
			end
		end)
	end)
end)
