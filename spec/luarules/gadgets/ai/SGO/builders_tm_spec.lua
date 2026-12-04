---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local ORDER_GRACE = 30

describe("SGO BuildersTM and BuildersB", function()
	local world ---@type table
	local buildingstm ---@type table
	local builderstm ---@type table
	local ids ---@type table<string, integer>
	local commander ---@type table its BuildersB
	local builder ---@type table the BuildersB of a T1 builder

	-- near the start, 384, 384: the first two for the commander too, the last one out of its reach
	local SPOTS = {
		{ x = 300, y = 10, z = 300 },
		{ x = 500, y = 10, z = 300 },
		{ x = 1000, y = 10, z = 700 },
	}

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		ids = world.ids
		buildingstm, builderstm = SgoTeam.load(world)
		SgoTeam.place(world, 10, "armcom", cell(2, 2))
		SgoTeam.place(world, 20, "armck", cell(3, 3))
		commander = SgoTeam.behaviour(world, 10)
		builder = SgoTeam.behaviour(world, 20)
	end)

	local function lastOrder()
		return world.orders[#world.orders]
	end

	-- the command and the x, z of the last order of a unit, or its first command with ...
	local function orderOf(unitID, place)
		for n = #world.orders, 1, -1 do
			local order = world.orders[n]
			if order.unit == unitID then
				local k = place or 1
				local params = order.params[k] or {}
				return order.commands[k], params[1], params[3]
			end
		end
	end

	local function wanted(behaviour)
		local count = builderstm:wanted(behaviour)
		return { table.unpack(builderstm.WANTED, 1, count) }
	end

	-- two solars promised to other builders: the energy is not short, there are two under way
	local function twoSolars()
		buildingstm:Place("solar", ids.armsolar, 101, world.ai.armygm.UNITS.armck)
		buildingstm:Place("solar", ids.armsolar, 102, world.ai.armygm.UNITS.armck)
	end

	-- a building of the team made by builderID at x, z, under way
	local function create(unitID, name, x, z, builderID)
		local unit = SgoTeam.place(world, unitID, name, 1, x, z)
		unit.beingBuilt = true
		SgoTeam.created(world, unitID, builderID)
	end

	describe("the faction lists", function()
		it("are checked only for the sides in the game: here Armada, without a warning", function()
			assert.are.same({}, world.lines)
		end)

		it("warn when a unit cannot build what its list says", function()
			world = SgoTeam.new(SPOTS)
			world.DEFS[world.ids.armck].BUILDS = { "armmex" }
			SgoTeam.load(world)
			assert.are.same({
				SgoTeam.TEAM,
				"SGO",
				"BuildersTM",
				"Warning:",
				"FactionLists:",
				"armck",
				"does not build",
				"armsolar",
			}, world.lines[1])
			assert.are.equal(1, #world.lines)
		end)
	end)

	describe("what to build (TEMPORARY)", function()
		it("is an extractor while the energy is enough; the commander makes solars rather than nothing", function()
			assert.are.same({ "mex", "assist", "solar" }, wanted(commander))
			assert.are.same({ "mex", "assist" }, wanted(builder))
		end)

		it("is a solar when the energy is short, unless two are under way", function()
			world.energy = 200
			assert.are.same({ "solar", "mex", "assist" }, wanted(commander))
			assert.are.same({ "solar", "mex", "assist" }, wanted(builder))
			buildingstm:Place("solar", ids.armsolar, 101, world.ai.armygm.UNITS.armck)
			buildingstm:Place("solar", ids.armsolar, 102, world.ai.armygm.UNITS.armck)
			assert.are.same({ "mex", "assist" }, wanted(builder))
		end)

		it("is a solar when there are fewer than one for two extractors", function()
			buildingstm:TakeSpot(1, ids.armmex, 101)
			assert.are.same({ "solar", "mex", "assist" }, wanted(builder))
		end)

		it("is the lab for the commander after three extractors, or when it has no more near the start", function()
			buildingstm:TakeSpot(1, ids.armmex, 101)
			assert.are.equal("solar", wanted(commander)[1])
			buildingstm:TakeSpot(2, ids.armmex, 102) -- the commander does not reach the third one
			assert.are.equal("lab", wanted(commander)[1])
			assert.are_not.equal("lab", wanted(builder)[1])
			buildingstm:Place("lab", ids.armlab, 10, world.ai.armygm.UNITS.armcom)
			assert.are_not.equal("lab", wanted(commander)[1])
		end)
	end)

	describe("who goes where", function()
		it("sends the commander to the closest spot near the start", function()
			commander:OwnerBuilt()
			assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(10) })
			assert.are.equal(-1, commander.key)
		end)

		it("takes the closest spot by road of the closest ones in a straight line", function()
			world.paths["300 300"] = { 1000, 300 } -- around: much longer
			commander:OwnerBuilt()
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
			assert.are.equal(1, builderstm.counts.roadDiffers)
		end)

		it("sends a builder to any spot it reaches, the commander only to the ones near the start", function()
			twoSolars()
			buildingstm:TakeSpot(1, ids.armmex, 103)
			buildingstm:TakeSpot(2, ids.armmex, 104)
			builder:OwnerBuilt()
			assert.are.same({ -ids.armmex, 1000, 700 }, { orderOf(20) })
			commander:OwnerBuilt() -- the lab goes to another cell: out of the block of the solars first
			assert.are.same({ CMD.MOVE, -ids.armlab }, lastOrder().commands)
		end)

		it("makes a builder in a block of ours leave it by the corridor before it goes to another cell", function()
			buildingstm:Place("solar", ids.armsolar, 101, world.ai.armygm.UNITS.armck)
			buildingstm:TakeSpot(1, ids.armmex, 102)
			buildingstm:TakeSpot(2, ids.armmex, 103)
			world.units[20].x, world.units[20].z = 470, 300 -- in the block of the cell 2, 2, close to its east side
			builder:OwnerBuilt()
			local order = lastOrder()
			assert.are.same({ CMD.MOVE, -ids.armmex }, order.commands)
			assert.are.same({ 496, 10, 300 }, order.params[1])
			assert.are.same({ 0, CMD.OPT_SHIFT }, order.options)
			assert.are.equal(1, builderstm.counts.exits)
		end)

		it("helps the closest construction when it has no job, by guarding it", function()
			twoSolars()
			buildingstm:TakeSpot(1, ids.armmex, 103)
			buildingstm:TakeSpot(2, ids.armmex, 104)
			buildingstm:TakeSpot(3, ids.armmex, 105)
			create(500, "armsolar", 328, 328, 99) -- on the place of 101
			create(501, "armsolar", 900, 600, 99)
			builder:OwnerBuilt()
			assert.are.same({ CMD.GUARD, 501 }, { orderOf(20) })
			assert.are.equal(501, builder.buildingID)
			SgoTeam.finished(world, 501)
			assert.are.same({ CMD.GUARD, 500 }, { orderOf(20) })
		end)

		it("waits without a job, and looks for one again in the turns", function()
			twoSolars()
			for k = 1, 3 do
				buildingstm:TakeSpot(k, ids.armmex, 102 + k)
			end
			builder:OwnerBuilt()
			assert.is_true(builder.waiting)
			assert.are.equal(0, #world.orders)
			buildingstm:Release(-3, 105)
			builderstm:Update()
			assert.are.same({ -ids.armmex, 1000, 700 }, { orderOf(20) })
			assert.is_false(builder.waiting)
		end)
	end)

	describe("the events of the building", function()
		before_each(function()
			commander:OwnerBuilt() -- the extractor on the spot 1
		end)

		it("bind the builder to its building, and the next job comes when it is finished", function()
			create(500, "armmex", 300, 300, 10)
			assert.are.equal(500, commander.buildingID)
			local orders = #world.orders
			SgoTeam.finished(world, 500)
			assert.are.equal(orders + 1, #world.orders)
			-- one extractor, no solar: the energy is short. The first place of the cell is off the spot at 300, 300
			assert.are.same({ -ids.armsolar, 360, 328 }, { orderOf(10) })
			assert.are.same({ 1, 0 }, { buildingstm:Count() })
		end)

		it("give the next job when the building dies before it is finished, and free its place", function()
			create(500, "armmex", 300, 300, 10)
			SgoTeam.dead(world, 500)
			assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(10) })
		end)

		it("free the place of a builder that dies before its building is there", function()
			commander:OwnerDead()
			SgoTeam.dead(world, 10)
			assert.are.same({ 0, 0 }, { buildingstm:Count() })
			assert.are.equal(1, #builderstm.LIST)
		end)

		it("of another building of the builder do not bind it", function()
			create(500, "armsolar", 328, 328, 10)
			assert.is_nil(commander.buildingID)
		end)
	end)

	describe("an order", function()
		before_each(function()
			commander:OwnerBuilt()
		end)

		it("that is not in the queue of the builder after a while failed: another place, the next job", function()
			world.units[10].cmd = -ids.armmex
			world.frame = ORDER_GRACE + 1
			builderstm:Update()
			assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(10) })
			world.units[10].cmd = nil
			builderstm:Update()
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
			assert.are.equal(1, builderstm.counts.failed)
		end)

		it("is given time to arrive", function()
			world.frame = ORDER_GRACE
			builderstm:Update()
			assert.are.equal(0, builderstm.counts.failed)
		end)

		it("of a builder that stopped on its building goes on with it", function()
			create(500, "armmex", 300, 300, 10)
			world.frame = ORDER_GRACE + 1
			builderstm:Update()
			assert.are.same({ CMD.GUARD, 500 }, { orderOf(10) })
			assert.are.equal(-1, commander.key)
			assert.are.equal(1, builderstm.counts.stalled)
		end)
	end)

	describe("an idle builder", function()
		it("gets no job, and is written with the reason", function()
			commander:OwnerBuilt()
			local orders = #world.orders
			commander:OwnerIdle()
			world.frame = ORDER_GRACE + 1
			commander:OwnerIdle()
			assert.are.equal(orders, #world.orders)
			assert.are.equal(2, builderstm.counts.idle)
			assert.are.equal(1, builderstm.counts.inFlight)
			assert.matches(
				"^%[SGO idle%] team=1 unit=10 name=armcom job=mex last=mex 300,300 frame=0 reason=order on its way",
				world.echoes[1]
			)
			assert.matches("reason=job mex stopped$", world.echoes[2])
		end)

		it("on a place that is blocked now says so", function()
			commander:OwnerBuilt()
			world.frame = ORDER_GRACE + 1
			world.blocked = function()
				return true
			end
			commander:OwnerIdle()
			assert.matches("reason=job mex stopped, the place is blocked$", world.echoes[1])
		end)
	end)

	describe("the starter (TEMPORARY)", function()
		local LAB = 600

		before_each(function()
			world.units[20].beingBuilt = true -- the builder is not out of the lab yet
			world.units[20].x, world.units[20].z = 128, 128 -- in the cell 1, 1: the spot at 300, 300 is its
		end)

		-- the command and the x, z of the last order of a unit, after the move out of a block if there is one
		local function jobOf(unitID)
			local command = orderOf(unitID)
			return orderOf(unitID, command == CMD.MOVE and 2 or 1)
		end

		-- the lab of the team on its place, under way
		local function labUnderWay()
			local _, x, z = buildingstm:Place("lab", ids.armlab, 99, world.ai.armygm.UNITS.armck)
			create(LAB, "armlab", x, z, 99)
		end

		-- the commander helps the finished lab
		local function onTheLab()
			labUnderWay()
			commander:OwnerBuilt()
			SgoTeam.finished(world, LAB)
			world.units[10].cmd = CMD.GUARD
		end

		it("helps the lab by guarding it, while it is built and when it is finished", function()
			labUnderWay()
			commander:OwnerBuilt()
			assert.are.same({ CMD.GUARD, LAB }, { jobOf(10) })
			assert.is_false(commander.assistLab)
			SgoTeam.finished(world, LAB)
			assert.are.same({ CMD.GUARD, LAB }, { jobOf(10) })
			assert.is_true(commander.assistLab)
		end)

		it("stays on the lab while it makes nothing", function()
			onTheLab()
			local orders = #world.orders
			world.frame = ORDER_GRACE + 1
			builderstm:Update()
			assert.are.equal(orders, #world.orders)
			assert.are.equal("assist", commander.job)
		end)

		it("makes a solar when the energy is short after a while on the lab, and goes back to the lab", function()
			onTheLab()
			world.energy = 100
			world.frame = 300
			world.ai.economytm:Update()
			builderstm:Update() -- short, but not on the lab for long enough
			assert.are.same({ CMD.GUARD, LAB }, { jobOf(10) })
			world.frame = 460
			builderstm:Update()
			local cmdID, x, z = jobOf(10)
			assert.are.equal(-ids.armsolar, cmdID)
			create(700, "armsolar", x, z, 10)
			SgoTeam.finished(world, 700)
			assert.are.same({ CMD.GUARD, LAB }, { jobOf(10) }) -- still short: not two solars in a row
			assert.are.same({ 460, 1 }, { builderstm.counts.labFrames, builderstm.counts.solars })
		end)

		it(
			"builds the light laser tower when the first builder is out of the lab, near the middle of the base",
			function()
				buildingstm:TakeSpot(2, ids.armmex, 101)
				create(501, "armmex", 500, 300, 101)
				onTheLab()
				twoSolars() -- in the cell 3, 2
				world.units[20].beingBuilt = nil
				builder:OwnerBuilt()
				-- the middle of the lab at 432, 432 and the extractor: 466, 366. The closest place of a cell that may open
				-- around the lab is in the block of the cell 2, 1, a cell of the role mix
				assert.are.same({ -ids.armllt, 472, 216 }, { jobOf(10) })
				assert.are.equal("mix", buildingstm.OPEN:Get(cell(2, 1)).role)
				assert.are.equal("solar", buildingstm.OPEN:Get(cell(3, 2)).role)
				assert.is_not_nil(builderstm.outFrame)
			end
		)

		it("is over when the tower is finished: a builder as the others, also far from the start", function()
			buildingstm:TakeSpot(2, ids.armmex, 101)
			create(501, "armmex", 500, 300, 101)
			onTheLab()
			twoSolars()
			world.units[20].beingBuilt = nil
			builder:OwnerBuilt() -- the spot at 300, 300
			create(800, "armllt", 472, 216, 10)
			assert.is_not_nil(builderstm.lltFrame)
			assert.is_true(commander.starter)
			SgoTeam.finished(world, 800)
			assert.is_false(commander.starter)
			assert.are.same({ -ids.armmex, 1000, 700 }, { jobOf(10) })
		end)
	end)

	describe("the lab", function()
		it("is noted when it is finished, with no order: LabsTM makes the builders", function()
			commander:OwnerBuilt()
			create(600, "armlab", 432, 432, 10)
			local orders = #world.orders
			SgoTeam.finished(world, 600)
			assert.are.equal(orders, #world.orders)
			assert.is_true(builderstm.LABS[600])
			assert.is_not_nil(builderstm.labFrame)
		end)
	end)
end)
