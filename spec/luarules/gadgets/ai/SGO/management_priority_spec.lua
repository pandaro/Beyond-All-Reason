---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local PRIORITY, SHARE_UNIT = 34571, 30102
local LOW, HIGH = 0, 1

-- order 152 (pandaro): who builds first when the metal is not enough for all (management_priority.lua), the command
-- (build_priority.lua), the extractors left for a builder (placement_left.lua)
describe("SGO ManagementTM, the priority of who builds (order 152)", function()
	local world ---@type table
	local ids ---@type table<string, integer>
	local managementtm, labstm, buildingstm ---@type table, table, table
	local army, economy ---@type number, number the metal alive of the team
	local eco, expander, advanced, static, commander, lab ---@type table, table, table, table, table, table

	local SPOTS = { { x = 300, y = 10, z = 300 }, { x = 500, y = 10, z = 300 } }

	local function builder(unitID, name, post) -- of the team, finished, with no job
		SgoTeam.place(world, unitID, name, 1, 400, 400)
		local behaviour = SgoTeam.behaviour(world, unitID)
		behaviour.ready, behaviour.post, behaviour.exit = true, post, unitID
		return behaviour
	end

	local function labOf(unitID, name, beingBuilt)
		SgoTeam.place(world, unitID, name, world.grid:GridToIndex(3, 3)).beingBuilt = beingBuilt
		return SgoTeam.arrived(world, unitID, "LabsB")
	end

	-- the orders of priority of a turn: "unit=value", by unit
	local function turn()
		world.orders = {}
		managementtm:priorityTurn()
		local GIVEN = {}
		for _, order in ipairs(world.orders) do
			assert.same({ { PRIORITY }, 1, 1 }, { order.commands, #order.params, #order.params[1] })
			GIVEN[#GIVEN + 1] = order.unit .. "=" .. order.params[1][1]
		end
		table.sort(GIVEN)
		return table.concat(GIVEN, " ")
	end

	local function low(...) -- the units with the low priority now, of the ones given
		local IDS = {}
		for _, behaviour in ipairs({ ... }) do
			IDS[#IDS + 1] = behaviour.lowPriority and behaviour.id or nil
		end
		return table.concat(IDS, " ")
	end

	local function noSpot() -- both spots of an ally: no extractor to make
		world.spotStates[SPOTS[1]], world.spotStates[SPOTS[2]] = "ally", "ally"
	end

	-- an extractor of the team, finished, on the spot k
	local function mexOn(unitID, k)
		world.spotStates[SPOTS[k]] = nil
		SgoTeam.place(world, unitID, "armmex", 1, SPOTS[k].x, SPOTS[k].z).beingBuilt = true
		SgoTeam.created(world, unitID)
		SgoTeam.finished(world, unitID)
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		ids = world.ids
		world.env.GameCMD = { PRIORITY = PRIORITY, SHARE_UNIT = SHARE_UNIT }
		SgoTeam.load(world)
		labstm = SgoTeam.loadLabs(world)
		managementtm, buildingstm = world.ai.managementtm, world.ai.buildingstm
		managementtm.PRIORITIES = true -- off in the game since order 154
		world.ai.alliesam.LivingMetal = function()
			return army, economy
		end
		commander = builder(10, "armcom", nil)
		eco, expander = builder(21, "armck", "eco"), builder(22, "armck", "expansion")
		static, advanced = builder(23, "armck", "static"), builder(24, "armack", "eco")
		lab = labOf(600, "armlab")
		army, economy = 500, 500
	end)

	it("as much army as economy: every one stays high, no order", function()
		assert.equal("", turn())
	end)

	it("with more economy the eco are low and the lab is high, with more army the contrary", function()
		local second = builder(25, "armck", "eco")
		army, economy = 499, 500
		assert.equal("21=0 25=0", turn())
		army, economy = 501, 500
		assert.equal("21=1 25=1 600=0", turn())
		assert.equal("600", low(commander, eco, second, expander, static, advanced, lab))
		army, economy = 500, 500
		assert.equal("600=1", turn())
	end)

	it("one order, only when the priority changes", function()
		army, economy = 100, 500
		assert.equal("21=0", turn())
		assert.equal("", turn())
		army = 200
		assert.equal("", turn())
	end)

	it("an order that the outbox refuses is given again", function()
		army = 100
		world.refuseOrders = true
		assert.equal("", turn())
		world.refuseOrders = nil
		assert.equal("21=0", turn())
	end)

	it("an expander and an advanced builder with no extractor left are low; one left, high again", function()
		noSpot()
		assert.equal("22=0 24=0", turn())
		world.spotStates[SPOTS[2]] = nil
		assert.equal("22=1 24=1", turn())
		noSpot()
		turn()
		expander.job = "mex" -- it makes the last one
		assert.equal("22=1", turn())
	end)

	it("an empty spot not safe is no extractor left", function()
		world.ai.controlam.SafeRoad = function()
			return nil
		end
		assert.equal("22=0 24=0", turn())
	end)

	it("an empty spot that the engine refuses: an expander goes to see it, an advanced builder does not", function()
		world.blocked = function()
			return true
		end
		assert.equal("24=0", turn())
		assert.is_truthy(world.ai.placementtm:nextMex(expander, ids.armmex))
		assert.is_nil((world.ai.placementtm:Mex2(advanced, ids.armmoho, 400, 400)))
	end)

	it("an advanced builder with an extractor to upgrade is high, also with too much economy", function()
		army = 100
		noSpot()
		mexOn(700, 1)
		assert.equal("21=0 22=0", turn())
		assert.is_truthy(buildingstm:TakeUpgrade(1, ids.armmoho, 99)) -- another one goes to it
		assert.equal("24=0", turn())
		advanced.job = "mex2"
		assert.equal("24=1", turn())
	end)

	it("an extractor to upgrade that the engine refuses is not left", function()
		noSpot()
		mexOn(700, 1)
		world.blocked = function()
			return true
		end
		assert.equal("22=0 24=0", turn())
	end)

	it("with more army or no extractor the commander, the static, the helpers and the engineers stay high", function()
		noSpot()
		local helper, engineer = builder(26, "armck", nil), builder(27, "armack", nil)
		engineer.engineer = true
		for _, metal in ipairs({ 100, 900 }) do
			army = metal
			turn()
			assert.equal("", low(commander, static, helper, engineer))
		end
	end)

	describe("with a lab of level 2 under way", function()
		local yard ---@type table

		before_each(function()
			yard = labOf(601, "armalab", true)
			army = 100
		end)

		it("who builds it and who helps it is high, the others have their rule", function()
			eco.job, eco.buildingID = "lab", 601
			local guard, helper = builder(26, "armck", "eco"), builder(27, "armck", "eco")
			guard.job, guard.leaderID = "follow", 21
			helper.job, helper.buildingID = "assist", 601
			local other = builder(28, "armck", "eco")
			other.job, other.leaderID = "follow", 22
			assert.equal("28=0", turn())
			noSpot()
			assert.equal("22=0 24=0", turn())
		end)

		it("who leaves it has its rule again, and so does the one that helped it", function()
			local helper = builder(26, "armck", "eco")
			eco.job, eco.buildingID = "lab", 601
			helper.job, helper.leaderID = "follow", 21
			assert.equal("", turn())
			eco.job, eco.buildingID = nil, nil
			assert.equal("21=0 26=0", turn())
			helper.job, helper.leaderID, helper.buildingID = "assist", nil, 601
			assert.equal("26=1", turn())
		end)

		it("with nobody at it nothing changes for the others", function()
			assert.equal("21=0", turn())
			army = 900
			assert.equal("21=1 600=0", turn())
		end)

		it("finished or dead, who built it has its rule again", function()
			eco.job, eco.buildingID = "lab", 601
			assert.equal("", turn())
			yard:OwnerDead()
			world.units[601] = nil
			assert.equal("21=0", turn())
		end)
	end)

	it("who builds a lab of level 3 is high too; one of level 1 not", function()
		army = 100
		world.ai.armygm.UNITS.armlab.techLevel = 1
		labOf(602, "armlab", true)
		eco.job, eco.buildingID = "lab", 602
		assert.equal("21=0", turn())
		world.ai.armygm.UNITS.armlab.techLevel = 3
		assert.equal("21=1", turn())
	end)

	it("with the opening open no order; open again, every one is high", function()
		army = 100
		noSpot()
		managementtm.OPENING.over = false
		labOf(601, "armalab", true)
		assert.equal("", turn())
		managementtm.OPENING.over = true
		turn()
		managementtm.OPENING.over = false
		assert.equal("21=1 22=1 24=1", turn())
	end)

	it("a unit not finished gets no order, and a nano turret never", function()
		noSpot()
		SgoTeam.place(world, 30, "armnanotc", 1, 420, 420)
		SgoTeam.arrived(world, 30, "NanosB")
		expander.ready = false
		labOf(601, "armalab", true)
		for _, metal in ipairs({ 100, 900 }) do
			army = metal
			local given = turn()
			assert.is_nil(given:find("30=", 1, true) or given:find("22=", 1, true) or given:find("601=", 1, true))
		end
	end)

	it("one given to an ally is high first, and is not looked at any more", function()
		army = 100
		turn()
		world.orders = {}
		eco:GiveTo(4)
		assert.same({ PRIORITY, HIGH }, { world.orders[1].commands[1], world.orders[1].params[1][1] })
		assert.same({ SHARE_UNIT, 4 }, { world.orders[2].commands[1], world.orders[2].params[1][1] })
		labstm.T2.GIFT.unitID = 21
		assert.equal("", turn())
		world.orders = {}
		static:GiveTo(4) -- high already
		assert.equal(1, #world.orders)
	end)

	it("one that an ally gives us has the priority that it had", function()
		world.units[31] = { name = "armck", team = 1, x = 400, z = 400, RULES = { builderPriority = LOW } }
		local given = SgoTeam.behaviour(world, 31)
		given.ready, given.exit = true, 31
		assert.equal("31=1", turn())
	end)

	it("is off in the game: no order and no look for an extractor left, with the black box too (order 154)", function()
		managementtm:initPriorities()
		assert.is_false(managementtm.PRIORITIES)
		local asked = 0
		world.ai.placementtm.MexLeft = function()
			asked = asked + 1
			return false
		end
		for _, blackbox in ipairs({ false, true }) do
			world.env.DebugGM.BLACKBOX = blackbox
			army, economy = 100, 500
			assert.equal("", turn())
			army = 900
			assert.equal("", turn())
		end
		assert.equal(0, asked)
	end)

	it("switched off gives no order", function()
		managementtm.PRIORITIES = false
		army = 100
		noSpot()
		labOf(601, "armalab", true)
		assert.equal("", turn())
	end)

	it("is looked at in the turn of ManagementTM", function()
		army, world.orders = 100, {}
		managementtm:Update()
		assert.is_true(eco.lowPriority)
	end)

	describe("in the black box", function()
		local function lines(kind) -- the lines of the kind since the last call, without the frame and the team
			local FOUND = {}
			for _, line in ipairs(world.echoes) do
				FOUND[#FOUND + 1] = line:match("^%[SGO bb%] %d+ 1 (" .. kind .. " .*)$")
			end
			world.echoes = {}
			return FOUND
		end

		before_each(function()
			world.env.DebugGM.BLACKBOX = true
			world.frame, world.echoes = 1800, {}
		end)

		it("a line a minute: the metal alive, the low ones of each group, the lab under way", function()
			army, economy = 300, 700
			turn()
			assert.same({
				"priority army=300 economy=700 share=0.30 eco=1/1 expansion=0/1 t2=0/1 labs=0/1 other=0/2 lab=0",
			}, lines("priority"))
			world.frame = 3599
			turn()
			assert.same({}, lines("priority"))
			world.frame = 3600
			labOf(601, "armalab", true)
			turn()
			assert.same({
				"priority army=300 economy=700 share=0.30 eco=1/1 expansion=0/1 t2=0/1 labs=0/1 other=0/2 lab=2",
			}, lines("priority"))
		end)

		it("that line with the priorities off too, with nobody low and no line of a change", function()
			managementtm.PRIORITIES = false
			army, economy = 0, 0
			turn()
			assert.same({
				"priority army=0 economy=0 share=0.50 eco=0/1 expansion=0/1 t2=0/1 labs=0/1 other=0/2 lab=0",
			}, lines("priority"))
			army, economy = 300, 700
			turn()
			assert.same({}, lines("prioritychange"))
		end)

		it("a line at every change of a group: which, from what to what, why", function()
			army, economy = 300, 700
			turn()
			assert.same({
				"prioritychange group=eco from=high to=low why=economy low=1/1 army=300 economy=700",
			}, lines("prioritychange"))
			turn()
			assert.same({}, lines("prioritychange"))
			army = 800
			turn()
			assert.same({
				"prioritychange group=eco from=low to=high why=army low=0/1 army=800 economy=700",
				"prioritychange group=labs from=high to=low why=army low=1/1 army=800 economy=700",
			}, lines("prioritychange"))
			army = 700
			noSpot()
			turn()
			assert.same({
				"prioritychange group=expansion from=high to=low why=mex low=1/1 army=700 economy=700",
				"prioritychange group=t2 from=high to=low why=mex low=1/1 army=700 economy=700",
				"prioritychange group=labs from=low to=high why=even low=0/1 army=700 economy=700",
			}, lines("prioritychange"))
			army = 300
			builder(25, "armck", "eco")
			labOf(601, "armalab", true)
			eco.job, eco.buildingID = "lab", 601
			turn()
			assert.same({
				"prioritychange group=eco from=high to=part why=economy low=1/2 army=300 economy=700",
			}, lines("prioritychange"))
		end)

		it("a line at the end of a lab of level 2 or 3: finished or dead, its seconds", function()
			local first, second = labOf(601, "armalab", true), labOf(602, "armalab", true)
			local small = labOf(603, "armlab", true)
			world.frame = world.frame + 95 * 30
			first:OwnerBuilt()
			small:OwnerBuilt()
			assert.same({ "labyard unit=601 name=armalab level=2 end=finished seconds=95" }, lines("labyard"))
			world.frame = world.frame + 30
			second:OwnerDead()
			first:OwnerDead() -- it was finished
			assert.same({ "labyard unit=602 name=armalab level=2 end=dead seconds=96" }, lines("labyard"))
			labOf(604, "armalab", nil) -- given, finished
			assert.same({}, lines("labyard"))
			world.ai.armygm.UNITS.armalab.techLevel = 3
			local third = labOf(605, "armalab", true)
			world.frame = world.frame + 60
			third:OwnerBuilt()
			assert.same({ "labyard unit=605 name=armalab level=3 end=finished seconds=2" }, lines("labyard"))
		end)
	end)
end)
