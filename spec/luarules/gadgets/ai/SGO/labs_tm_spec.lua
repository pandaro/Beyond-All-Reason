---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local ORDER_GRACE = 30
local RALLY = 2 * 16 + 32 -- elmos from the door: two corridors of PlacesGM and a little into the cell before it
local LAB_ID = 600

describe("SGO LabsTM and LabsB", function()
	local world ---@type table
	local labstm ---@type table
	local labB ---@type table the LabsB of the lab
	local ids ---@type table<string, integer>
	local nextID ---@type integer

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function alive(purpose) -- the units of the purpose, alive or in a lab
		return (world.ai.alliesam:Alive(SgoTeam.TEAM, purpose))
	end

	-- the lab of the team, being built; finished with finishLab
	local function newLab()
		local lab = SgoTeam.place(world, LAB_ID, "armlab", cell(2, 2), 432, 432)
		lab.beingBuilt = true
		labB = SgoTeam.arrived(world, LAB_ID, "LabsB")
	end

	local function finishLab()
		world.units[LAB_ID].beingBuilt = nil
		labB:OwnerBuilt()
	end

	before_each(function()
		world = SgoTeam.new({})
		ids = world.ids
		nextID = 1000
		world.env.math.random = function() -- Choose draws the best
			return 0
		end
		SgoTeam.load(world)
		world.ai.enemyam.STARTS[SgoTeam.ENEMY_TEAM] = world.starts[SgoTeam.ENEMY_TEAM]
		labstm = SgoTeam.loadLabs(world)
		labstm.scoutLab = false -- the scouts of the opening are over
		newLab()
		-- the cadence of the builders apart (orders 63, 89: cadence() takes it back): the first two at once, then none
		labstm.BuilderBatch = function(_, rec)
			local kind = labstm:KindOf(rec)
			return kind and labstm:Builders(kind) < 2 and { type = "builder", size = 1 } or nil
		end
	end)

	local function cadence() -- the one of LabsTM
		labstm.BuilderBatch = nil
	end

	local function ordersOf(unitID)
		local list = {}
		for _, order in ipairs(world.orders) do
			if order.unit == unitID then
				list[#list + 1] = order
			end
		end
		return list
	end

	-- the batches ordered to the lab: the lists of commands of its orders of more than one, or of one build command
	local function batches()
		local list = {}
		for _, order in ipairs(ordersOf(LAB_ID)) do
			if order.commands[1] < 0 then
				list[#list + 1] = order.commands
			end
		end
		return list
	end

	-- a unit of the lab goes in, and comes out when done is true
	local function produce(name, done)
		nextID = nextID + 1
		local unit = SgoTeam.place(world, nextID, name, 1, 432, 480)
		unit.beingBuilt = true
		SgoTeam.created(world, nextID, LAB_ID)
		if done then
			SgoTeam.finished(world, nextID)
		end
		return nextID
	end

	-- Pick gives the first of the purposes that the lab accepts, as it does without its scores
	local function wants(...)
		local PURPOSES = { ... }
		labstm.BuilderBatch = function() end
		labstm.Pick = function(_, who, _, executor)
			for _, purpose in ipairs(PURPOSES) do
				local INTENT = { type = purpose }
				if executor:Accept(INTENT, who) then
					return INTENT
				end
			end
		end
	end

	-- the options want builders while the lab has fewer than count, alive, in it or ordered; then nothing
	local function buildersUpTo(count)
		labstm.BuilderBatch = function() end
		labstm.Pick = function(_, who, _, executor)
			local INTENT = { type = "builder" }
			if labstm:Builders(labstm:KindOf(labstm.LABS[LAB_ID])) < count and executor:Accept(INTENT, who) then
				return INTENT
			end
		end
	end

	local function lines(pattern)
		local found = {}
		for _, line in ipairs(world.echoes) do
			if string.find(line, pattern) then
				found[#found + 1] = line
			end
		end
		return found
	end

	describe("the lab when it is finished", function()
		it("is not asked anything while it is built", function()
			assert.are.equal(0, #world.orders)
			assert.are.equal(0, #batches())
		end)

		it("gets the rally point of the engine in front of its door, once, and a batch of one builder", function()
			finishLab()
			local ORDERS = ordersOf(LAB_ID)
			assert.are.equal(2, #ORDERS)
			-- the door is on the south: the footprint of armlab is 12 squares of 8 deep
			assert.are.same({ CMD.MOVE }, ORDERS[1].commands)
			assert.are.same({ { 432, 10, 432 + 12 * 4 + RALLY } }, ORDERS[1].params)
			assert.are.same({ -ids.armck }, ORDERS[2].commands)
			assert.are.equal("2-1", ORDERS[2].method)
			labB:OwnerBuilt()
			assert.are.equal(2, #ordersOf(LAB_ID))
		end)

		-- order 64 (pandaro): never an aggressive move
		it(
			"holds position once finished, so its units are born so; a builder given that does not hold it too",
			function()
				world.units[LAB_ID].moveState = 1 -- manoeuvre
				finishLab()
				local ORDERS = ordersOf(LAB_ID)
				assert.are.same({ CMD.MOVE_STATE }, ORDERS[1].commands)
				assert.are.same({ { 0 } }, ORDERS[1].params)
				assert.are.same({ CMD.MOVE }, ORDERS[2].commands) -- then the rally point and the batch
				assert.are.equal(3, #ORDERS)
				SgoTeam.place(world, 700, "armck", cell(3, 3), 500, 500)
				world.units[700].moveState = 2 -- roam: given
				SgoTeam.arrived(world, 700, "BuildersB")
				SgoTeam.place(world, 701, "armck", cell(3, 3), 500, 500) -- out of the lab: it holds it
				SgoTeam.arrived(world, 701, "BuildersB")
				assert.are.same(
					{ { CMD.MOVE_STATE }, { { 0 } } },
					{ ordersOf(700)[1].commands, ordersOf(700)[1].params }
				)
				for _, ORDER in ipairs(ordersOf(701)) do
					assert.are_not.equal(CMD.MOVE_STATE, ORDER.commands[1])
				end
			end
		)

		it("is the rally point of a lab that faces another way, on the side of its door", function()
			world.units[LAB_ID].facing = 1 -- east
			finishLab()
			assert.are.same({ { 432 + 12 * 4 + RALLY, 10, 432 } }, ordersOf(LAB_ID)[1].params)
		end)

		it("is noted in LabsTM from the start, and ready when it is built", function()
			assert.is_false(labstm.LABS[LAB_ID].ready)
			finishLab()
			assert.is_true(labstm.LABS[LAB_ID].ready)
		end)

		it(
			"there before the AI, or given finished, is ready and gets a batch when the framework says it is built",
			function()
				SgoTeam.place(world, 601, "armlab", cell(3, 2))
				local lab = SgoTeam.behaviour(world, 601, "LabsB")
				assert.is_false(labstm.LABS[601].ready) -- one way for all: OwnerBuilt
				lab:OwnerBuilt()
				assert.is_true(labstm.LABS[601].ready)
				assert.are.equal(2, #ordersOf(601)) -- the rally point and a batch
			end
		)
	end)

	-- order 75 (pandaro): in the opening the lab waits while the team stalls
	describe("the pause of the opening", function()
		it("waits while ManagementTM:OpeningPause says, with no line t2, and goes on after it", function()
			finishLab()
			local pause = "metal" ---@type string?
			world.ai.managementtm.OpeningPause = function()
				return pause
			end
			local function waits() -- the WAIT orders of the lab
				local count = 0
				for _, order in ipairs(ordersOf(LAB_ID)) do
					count = count + (order.commands[1] == CMD.WAIT and 1 or 0)
				end
				return count
			end
			labstm:hold(1)
			assert.same({ true, 1 }, { labstm.LABS[LAB_ID].held, waits() })
			labstm:hold(2) -- still: no WAIT again
			assert.equal(1, waits())
			pause = nil
			labstm:hold(3)
			assert.is_false(labstm.LABS[LAB_ID].held)
			assert.equal(0, #lines("%[SGO t2%]"))
		end)
	end)

	describe("a batch of one builder", function()
		it("asks the next when its unit goes in, not when it comes out: two builders, then units that fight", function()
			finishLab()
			assert.are.equal(1, #batches())
			produce("armck")
			assert.are.equal(2, #batches())
			assert.are.equal(-ids.armck, batches()[2][1])
			produce("armck")
			assert.are.equal(3, #batches())
			assert.are.equal(-ids.armham, batches()[3][1]) -- no army yet: the first of the roles, battle
		end)

		it("counts the builders and the fighters of the kind of the lab, alive, in a lab or ordered", function()
			wants("builder")
			finishLab()
			for _ = 1, 3 do
				produce("armck", true)
			end
			local kind = labstm:KindOf(labstm.LABS[LAB_ID])
			assert.are.equal(4, #batches()) -- the batch of the next one is asked as the one before goes in
			assert.are.equal(3, alive("builder"))
			assert.are.equal(4, labstm:Builders(kind))
			assert.are.equal(0, world.ai.alliesam:Fighters(SgoTeam.TEAM, kind))
			local fighter = produce("armpw")
			assert.are.equal(1, world.ai.alliesam:Fighters(SgoTeam.TEAM, kind))
			SgoTeam.dead(world, fighter)
			assert.are.equal(0, world.ai.alliesam:Fighters(SgoTeam.TEAM, kind))
		end)

		it("stops, with a line of its own and not the one of the idle labs, when it has nothing to ask", function()
			buildersUpTo(3)
			finishLab()
			for _ = 1, 3 do
				produce("armck", true)
			end
			assert.are.equal(3, #batches())
			assert.are.equal(1, #lines("%[SGO lab%] team=1 unit=600 name=armlab frame=0 nothing to ask"))
			labB:OwnerIdle()
			assert.are.equal(0, #lines("%[SGO idle%]"))
			assert.are.equal(1, labstm.counts.expected)
		end)

		it("goes on when a builder dies: the lab that stopped asks again", function()
			buildersUpTo(3)
			finishLab()
			local builders = {}
			for _ = 1, 3 do
				builders[#builders + 1] = produce("armck", true)
			end
			assert.are.equal(3, #batches())
			SgoTeam.dead(world, builders[2])
			assert.are.equal(4, #batches())
			assert.are.equal(3, alive("builder") + labstm.QUEUED.builder)
		end)

		it("is still to come when its builder dies in the lab: the engine starts it again", function()
			finishLab()
			local first = produce("armck")
			assert.are.equal(2, #batches())
			SgoTeam.dead(world, first)
			assert.are.equal(0, alive("builder"))
			assert.is_nil(labstm.MADE[first])
			local BATCHES = labstm.LABS[LAB_ID].BATCHES
			assert.are.equal(2, #BATCHES)
			assert.are.equal(2, labstm.QUEUED.builder)
			local again = produce("armck") -- it is of the first batch, not of the second
			assert.are.equal(BATCHES[1], labstm.MADE[again])
			assert.are.equal(0, BATCHES[2].entered)
			assert.are.equal(2, #batches())
		end)

		it("does not count the commander, or a builder of another team", function()
			SgoTeam.place(world, 10, "armcom", cell(2, 2))
			SgoTeam.created(world, 10)
			finishLab()
			SgoTeam.place(world, 900, "armck", cell(3, 3), nil, nil, 2)
			SgoTeam.created(world, 900)
			assert.are.equal(0, alive("builder"))
		end)

		it("counts the builders that were there when the AI started", function()
			world = SgoTeam.new({})
			ids = world.ids
			SgoTeam.load(world)
			SgoTeam.place(world, 20, "armck", cell(3, 3))
			SgoTeam.place(world, 10, "armcom", cell(2, 2))
			labstm = SgoTeam.loadLabs(world)
			assert.are.equal(1, alive("builder"))
		end)
	end)

	describe("a batch of more than one unit", function()
		before_each(function() -- the group of raiders lacks metal: a full lot of them
			world.DEFS[ids.armpw].raider = true
			world.ai.raidertm.GuardLacks = function()
				return math.huge
			end
		end)

		before_each(function()
			labstm.nextBatch = function()
				return "army"
			end
			finishLab()
		end)

		it("is ordered all at once, as one order of five build commands", function()
			assert.are.equal(1, #batches())
			assert.are.same({ -ids.armpw, -ids.armpw, -ids.armpw, -ids.armpw, -ids.armpw }, batches()[1])
			assert.are.equal("2-1", ordersOf(LAB_ID)[2].method)
		end)

		it("asks the next when the second last unit comes out", function()
			for _ = 1, 3 do
				produce("armpw", true)
			end
			produce("armpw") -- the fourth is in the lab, not out
			assert.are.equal(1, #batches())
			SgoTeam.finished(world, nextID) -- the fourth is out: the fifth is the last
			assert.are.equal(2, #batches())
			produce("armpw", true)
			assert.are.equal(2, #batches())
		end)

		it("has a unit that dies in the lab still to come", function()
			for _ = 1, 3 do
				produce("armpw", true)
			end
			local fourth = produce("armpw")
			SgoTeam.dead(world, fourth)
			assert.are.equal(1, #batches())
			assert.are.equal(2, labstm.QUEUED.army)
			produce("armpw", true) -- the fourth, again
			assert.are.equal(2, #batches())
		end)

		it("is the unit that Choose gives, as many as it says", function()
			labstm.Choose = function(_, rec, purpose)
				return rec.id == LAB_ID and purpose == "army" and ids.armrock or nil, 2
			end
			for _ = 1, 4 do
				produce("armpw", true)
			end
			assert.are.equal(2, #batches())
			assert.are.same({ -ids.armrock, -ids.armrock }, batches()[2])
		end)

		it("asks nothing for a purpose that the lab does not build", function()
			labstm.nextBatch = function()
				return "nada"
			end
			for _ = 1, 4 do
				produce("armpw", true)
			end
			assert.are.equal(1, #batches())
			assert.is_true(labstm.LABS[LAB_ID].nothing)
		end)

		it("does not ask twice for the same batch", function()
			for _ = 1, 5 do
				produce("armpw", true)
			end
			assert.are.equal(2, #batches())
		end)

		it("goes on to the next batch: the units of it are the ones of the second", function()
			for _ = 1, 5 do
				produce("armpw", true)
			end
			assert.are.equal(1, #labstm.LABS[LAB_ID].BATCHES)
			produce("armpw")
			assert.are.equal(1, labstm.LABS[LAB_ID].BATCHES[1].entered)
			assert.are.equal(4, labstm.QUEUED.army)
		end)
	end)

	describe("a batch of scouts of a lab without scouts", function()
		it("is a unit of its army, one, that counts as a scout and not as army", function()
			local lotsgm = world.ai.lotsgm
			local candidates = lotsgm.Candidates
			lotsgm.Candidates = function(self, labDefId, purpose)
				if purpose == "scout" then
					return {}
				end
				return candidates(self, labDefId, purpose)
			end
			labstm.nextBatch = function()
				return "scout"
			end
			finishLab()
			assert.are.same({ -ids.armpw }, batches()[1])
			local unitID = produce("armpw", true)
			local alliesam = world.ai.alliesam
			assert.same({ 1, 0 }, { alive("scout"), alive("army") })
			assert.are.equal("scout", alliesam:PurposeOfUnit(SgoTeam.TEAM, unitID))
			assert.same({ 0, 0 }, { alliesam:ArmyMetal(SgoTeam.TEAM, ids.armpw) })
			assert.same({ 1, 54 }, { alliesam:Alive(SgoTeam.TEAM, "scout") })
			SgoTeam.dead(world, unitID)
			assert.same({ 0, 0 }, { alliesam:Alive(SgoTeam.TEAM, "scout") })
		end)
	end)

	describe("the unit that is asked", function()
		it("is the cheapest builder of the lab, one, for a batch of builders", function()
			finishLab()
			assert.same({ ids.armck, 1 }, { labstm:unitOf(labstm.LABS[LAB_ID], "builder") })
		end)

		it("is the one of Choose when the lab accepted the batch, without a second choice", function()
			finishLab()
			local rec, choices = labstm.LABS[LAB_ID], 0
			labstm.Choose = function()
				choices = choices + 1
				return ids.armwar, 1
			end
			assert.is_true(labstm:Accept({ type = "army" }, rec))
			assert.same({ ids.armwar, 1 }, { labstm:unitOf(rec, "army") })
			assert.are.equal(1, choices)
		end)

		it("is no scout in a lab of level 2 or more (order 34)", function()
			finishLab()
			local rec = labstm.LABS[LAB_ID]
			labstm.Choose = function()
				return ids.armpw, 1
			end
			assert.is_true(labstm:Accept({ type = "scout" }, rec))
			rec.UNIT = setmetatable({ techLevel = 2 }, { __index = rec.UNIT })
			assert.is_false(labstm:Accept({ type = "scout" }, rec))
			assert.is_true(labstm:Accept({ type = "army" }, rec))
		end)

		it("is none of a purpose that the lab does not build, or whose units reach nothing", function()
			finishLab()
			local rec = labstm.LABS[LAB_ID]
			assert.is_nil(labstm:unitOf(rec, "nada"))
			assert.is_false(labstm:Accept({ type = "nada" }, rec))
			world.unreachable["896 640"] = true -- the start of the enemy, the only target
			assert.is_false(labstm:Accept({ type = "army" }, rec))
		end)
	end)

	describe("the army alive", function()
		it("is the metal of the units of the army, by unit and in all, in a lab or out, until they die", function()
			finishLab()
			local first = produce("armpw")
			produce("armpw", true)
			produce("armwar", true)
			produce("armck", true)
			local alliesam = world.ai.alliesam
			assert.same({ 108, 378 }, { alliesam:ArmyMetal(SgoTeam.TEAM, ids.armpw) })
			assert.same({ 270, 378 }, { alliesam:ArmyMetal(SgoTeam.TEAM, ids.armwar) })
			assert.same({ 0, 378 }, { alliesam:ArmyMetal(SgoTeam.TEAM, ids.armck) })
			SgoTeam.dead(world, first)
			assert.same({ 54, 324 }, { alliesam:ArmyMetal(SgoTeam.TEAM, ids.armpw) })
		end)
	end)

	describe("the units by purpose of AlliesAM", function()
		it("are told by LabsTM: the ones there when it starts, the ones of its labs, the dead", function()
			SgoTeam.place(world, 20, "armck", cell(3, 3)) -- there when LabsTM starts
			labstm:seed()
			SgoTeam.created(world, 20) -- its event, that the framework gives again to an AI that starts late
			finishLab()
			local first = produce("armpw")
			produce("armwar", true)
			local builder = produce("armck", true)
			local alliesam = world.ai.alliesam
			assert.same({ 2, 324 }, { alliesam:Alive(SgoTeam.TEAM, "army") })
			assert.equal(2, (alliesam:Alive(SgoTeam.TEAM, "builder")))
			SgoTeam.dead(world, first)
			SgoTeam.dead(world, builder)
			assert.same({ 1, 270 }, { alliesam:Alive(SgoTeam.TEAM, "army") })
			assert.equal(1, (alliesam:Alive(SgoTeam.TEAM, "builder")))
			assert.is_nil(alliesam:PurposeOfUnit(SgoTeam.TEAM, first))
		end)
	end)

	describe("an idle lab", function()
		it("sooner than the order takes to arrive is the one before it, and does not ask again", function()
			finishLab()
			world.frame = ORDER_GRACE
			labB:OwnerIdle()
			assert.matches(
				"%[SGO idle%] lab team=1 unit=600 name=armlab frame=30 reason=order on its way",
				world.echoes[1]
			)
			assert.are.equal(1, #batches())
			assert.are.equal(1, labstm.counts.inFlight)
		end)

		it("with a batch that should be in its queue lost it: it is written, and the lab asks again", function()
			finishLab()
			world.frame = ORDER_GRACE + 1
			labB:OwnerIdle()
			assert.matches("frame=31 reason=queue lost", world.echoes[1])
			assert.are.equal(2, #batches())
			assert.are.equal(1, #labstm.LABS[LAB_ID].BATCHES)
			assert.are.equal(1, labstm.QUEUED.builder)
			assert.are.equal(1, labstm.counts.lost)
		end)

		it("with no batch is written too, and gets one", function()
			finishLab()
			local rec = labstm.LABS[LAB_ID]
			labstm:clear(rec)
			world.frame = 200
			labB:OwnerIdle()
			assert.matches("reason=no batch", world.echoes[1])
			assert.are.equal(2, #batches())
		end)

		it("is not asked anything, and not written, while it is built", function()
			labB:OwnerIdle()
			assert.are.equal(0, #world.echoes)
			assert.are.equal(0, #world.orders)
		end)
	end)

	describe("a lab that dies", function()
		it("takes with it what was ordered to it", function()
			finishLab()
			labB:OwnerDead()
			assert.is_nil(labstm.LABS[LAB_ID])
			assert.are.equal(0, labstm.QUEUED.builder)
		end)

		it("leaves nothing to come of the units that were in it, and asks nothing more", function()
			labstm.nextBatch = function()
				return "army"
			end
			finishLab()
			local first = produce("armpw")
			labB:OwnerDead()
			local count = #batches()
			SgoTeam.dead(world, first)
			assert.are.equal(count, #batches())
			assert.are.equal(0, labstm.QUEUED.army)
		end)

		it("ignores the events of a lab that it does not know", function()
			labB:OwnerDead()
			assert.has_no.errors(function()
				labB:OwnerDead()
				labB:OwnerIdle()
			end)
		end)
	end)

	describe("the time that a lab stands", function()
		it("is counted from the order of a batch to an empty lab to its first unit, and the first one apart", function()
			buildersUpTo(1)
			world.frame = 100
			finishLab()
			world.frame = 112
			produce("armck", true) -- the first batch: 12 frames after the order
			assert.are.equal(12, labstm.counts.first)
			assert.are.equal(0, labstm.counts.stalls)
			-- the lab stopped with nothing to ask, the batch comes with the death of a builder
			world.frame = 500
			SgoTeam.dead(world, nextID)
			world.frame = 509
			produce("armck", true)
			assert.are.equal(1, labstm.counts.stalls)
			assert.are.equal(9, labstm.counts.stallFrames)
			assert.are.equal(9, labstm.counts.stallMax)
		end)

		it("is none when the next batch is asked before the lab runs out", function()
			labstm.nextBatch = function()
				return "army"
			end
			finishLab()
			for _ = 1, 10 do
				world.frame = world.frame + 100
				produce("armpw", true)
			end
			assert.are.equal(0, labstm.counts.stalls)
			assert.are.equal(0, labstm.counts.stallFrames)
		end)
	end)

	describe("the WAIT of the lab", function()
		local function waitsSent()
			local count = 0
			for _, order in ipairs(ordersOf(LAB_ID)) do
				if order.commands[1] == CMD.WAIT then
					count = count + 1
				end
			end
			return count
		end

		local function look() --the next time the labs are looked at
			world.frame = labstm.nextRetry
			labstm:Update()
		end

		before_each(function()
			finishLab()
		end)

		it("is never sent, with the metal and the energy empty", function()
			local NOW = world.ai.economytm.NOW
			NOW.metal.level, NOW.metal.storage = 0, 1000
			NOW.energy.level, NOW.energy.storage = 0, 1000
			world.units[LAB_ID].queue = { { id = -ids.armck } }
			look()
			look()
			assert.are.equal(0, waitsSent())
			assert.are.equal(0, labstm.counts.waits)
		end)

		it("is taken away when the lab is found waiting, and again while the WAIT stays", function()
			world.units[LAB_ID].queue = { { id = CMD.WAIT }, { id = -ids.armck } }
			look()
			assert.are.equal(1, waitsSent())
			look()
			assert.are.equal(2, waitsSent())
			world.units[LAB_ID].queue = { { id = -ids.armck } }
			look()
			assert.are.equal(2, waitsSent())
		end)
	end)

	-- pandaro, 27 December: the first builder at once, then a soldier before each of the other two (order 89); then a
	-- builder every alive + 3
	describe("the first units of a lab", function()
		before_each(function()
			world = SgoTeam.new({})
			world.opening = true
			world.env.math.random = function()
				return 0
			end
			ids = world.ids
			SgoTeam.load(world)
			world.ai.enemyam.STARTS[SgoTeam.ENEMY_TEAM] = world.starts[SgoTeam.ENEMY_TEAM]
			labstm = SgoTeam.loadLabs(world)
			labstm.scoutLab = false -- the scouts of the opening are over
			newLab()
		end)

		-- the lab makes, one at a time, all that it was asked, until count batches were asked: the units and the size of
		-- every batch, "armham 1"
		local function asked(count)
			local NAMES, LIST, made = {}, {}, 0
			for _, name in ipairs({ "armck", "armpw", "armham", "armrock", "armflea" }) do
				NAMES[-ids[name]] = name
			end
			while #batches() < count do
				local COMMANDS = {}
				for _, BATCH in ipairs(batches()) do
					for _, command in ipairs(BATCH) do
						COMMANDS[#COMMANDS + 1] = command
					end
				end
				made = made + 1
				world.frame = world.frame + 1
				produce(NAMES[COMMANDS[made]], true)
			end
			for n = 1, count do
				LIST[n] = NAMES[batches()[n][1]] .. " " .. #batches()[n]
			end
			return LIST
		end

		it("are a builder, then twice a soldier and a builder; the fourth builder after 6 units of the army", function()
			finishLab()
			local LIST = asked(12)
			-- the roles: battle, then ranged, that has less metal
			local FIRST = { "armck 1", "armham 1", "armck 1", "armrock 1", "armck 1" }
			assert.are.same(FIRST, { unpack(LIST, 1, 5) })
			local units, n = 0, 6
			while LIST[n] ~= "armck 1" do
				units, n = units + tonumber(LIST[n]:match("%d+$")), n + 1
			end
			assert.is_true(units >= 6)
			assert.is_true(units > n - 6) -- the lots of Choose, not one at a time
		end)

		it("the raiders made: of the batches of the army of the ground, till they are out (order 112)", function()
			assert.same({ 0, 0 }, { labstm:RaidersMade() })
			world.DEFS[ids.armpw].raider = true
			world.ai.raidertm.GuardLacks = function()
				return math.huge
			end
			finishLab()
			asked(4) -- the second soldier ordered, not out
			local size, out = 0, 0
			for _, batch in ipairs(labstm.LABS[LAB_ID].BATCHES) do
				if batch.type == "army" and batch.defId == ids.armpw then
					size, out = size + batch.size, out + batch.out
				end
			end
			assert.is_true(size > out)
			local cost = world.DEFS[ids.armpw].metalCost
			assert.same({ (size - out) * cost, size - out }, { labstm:RaidersMade() })
			world.DEFS[ids.armpw].raider = false
			assert.same({ 0, 0 }, { labstm:RaidersMade() })
		end)

		-- order 129 (A7-05): the group has it only after LabsTM, in the same event
		it("the raider that comes out counts till the next batch is asked", function()
			finishLab()
			world.DEFS[ids.armpw].raider = true
			local rec, seen = labstm.LABS[LAB_ID], {}
			local batch = { type = "army", defId = ids.armpw, size = 2, entered = 2, out = 0, lab = rec }
			rec.BATCHES = { batch }
			labstm.ask = function()
				seen[#seen + 1] = select(2, labstm:RaidersMade())
			end
			labstm:left(batch)
			assert.same({ { 2 }, 1 }, { seen, (select(2, labstm:RaidersMade())) })
		end)

		it("one soldier before a builder, though Choose wants five", function()
			local Choose = labstm.Choose
			labstm.Choose = function(self, rec, purpose)
				local defId = Choose(self, rec, purpose)
				return defId, 5
			end
			finishLab()
			assert.are.same({ "armck 1", "armham 1", "armck 1", "armrock 1", "armck 1", "armrock 5" }, asked(6))
		end)

		it("hold the rez till the first three builders are out or ordered, and again when one dies", function()
			local rec = labstm.LABS[LAB_ID]
			assert.is_true(labstm:RezWaits(rec))
			finishLab()
			asked(4) -- two builders
			assert.is_true(labstm:RezWaits(rec))
			asked(5)
			assert.is_false(labstm:RezWaits(rec))
			for unitID, unit in pairs(world.units) do
				if unit.name == "armck" then
					SgoTeam.dead(world, unitID)
					break
				end
			end
			assert.is_true(labstm:RezWaits(rec))
			assert.is_false(labstm:RezWaits({ UNIT = world.DEFS[ids.armalab] })) -- an advanced lab
		end)

		it("are a soldier and then a builder again, when the builders fall from two to one", function()
			finishLab()
			asked(5)
			local rec, first = labstm.LABS[LAB_ID], nil
			for unitID, unit in pairs(world.units) do
				first = unit.name == "armck" and unitID or first
			end
			labstm:clear(rec)
			SgoTeam.dead(world, first)
			assert.are.equal(1, labstm:Builders((labstm:KindOf(rec))))
			rec.sinceBuilder = 0
			labstm:clear(rec)
			local before = #batches()
			labstm:ask(rec)
			assert.are.same({ -ids.armrock }, batches()[before + 1]) -- 120 alive, and 130 of battle
			produce("armrock", true)
			assert.are.same({ -ids.armck }, batches()[before + 2])
		end)

		it("the count since the last builder is 0 again with a builder, not with the soldier before it", function()
			finishLab()
			local rec = labstm.LABS[LAB_ID]
			rec.sinceBuilder = 1
			assert.are.same({ "builder", 1 }, { labstm:nextBatch(rec) })
			assert.are.equal(0, rec.sinceBuilder)
			assert.are.same({ "army", 1 }, { labstm:nextBatch(rec) })
			local BuilderBatch = labstm.BuilderBatch
			labstm.BuilderBatch = function(self, LAB, executor)
				local BATCH = BuilderBatch(self, LAB, executor)
				LAB.sinceBuilder = 7 -- seen after the choice of the soldier
				return BATCH
			end
			assert.are.same({ "army", 1 }, { labstm:nextBatch(rec) })
			assert.are.equal(7, rec.sinceBuilder)
		end)

		it("are builders alone for a lab that can make no soldier: its army reaches nothing", function()
			world.unreachable["896 640"] = true -- the start of the enemy, the only target
			finishLab()
			assert.are.same({ "armck 1", "armck 1", "armck 1" }, asked(3))
		end)

		-- order 120 (pandaro)
		describe("with the scouts of the opening", function()
			local FIRST = { "armck 1", "armham 1", "armck 1", "armrock 1", "armck 1" }

			local function draw(count)
				labstm.scoutLab, labstm.openingScouts = nil, count
				world.env.DebugGM.BLACKBOX = true
			end

			-- another lab, finished: the first command of its first batch, and how many
			local function secondLab()
				SgoTeam.place(world, LAB_ID + 1, "armlab", cell(3, 2))
				SgoTeam.arrived(world, LAB_ID + 1, "LabsB"):OwnerBuilt()
				for _, order in ipairs(ordersOf(LAB_ID + 1)) do
					if order.commands[1] < 0 then
						return order.commands[1], #order.commands
					end
				end
			end

			it("are from 2 to 4, each of them drawn (order 147)", function()
				world.env.math.random = math.random
				local DRAWN = {}
				for _ = 1, 500 do
					labstm:initLabs()
					DRAWN[labstm.openingScouts] = true
				end
				assert.are.same({ [2] = true, [3] = true, [4] = true }, DRAWN)
			end)

			it("are the scouts drawn, in one batch, then the units of before", function()
				for count = 2, 4 do
					world.orders, labstm.LABS = {}, {}
					world.units = {}
					world.ai.alliesam:ClearPurposes(SgoTeam.TEAM)
					draw(count)
					newLab()
					finishLab()
					local LIST = asked(6)
					assert.are.equal("armflea " .. count, LIST[1])
					assert.are.same(FIRST, { unpack(LIST, 2, 6) })
					assert.are.equal(
						1,
						#lines(
							"openscouts lab=600 name=armlab drawn=" .. count .. " asked=" .. count .. " born=" .. count
						)
					)
				end
				assert.are.equal(3, #lines("openscouts"))
			end)

			-- order 151 (pandaro)
			it("are the one of its army with that role for a lab without scouts, scouts as the others", function()
				local RolesOf = world.env.UnitRoles.Sign
				world.env.UnitRoles.Sign = function(UNIT, role)
					return role == "scout" and UNIT.name == "armpw" and "standin" or RolesOf(UNIT, role)
				end
				draw(4)
				world.DEFS[ids.armpw].raider = true
				world.ai.lotsgm.CANDIDATES[ids.armlab].scout = nil
				finishLab()
				assert.are.equal(0, (labstm:RaidersMade())) -- not in the quota of the raiders
				assert.are.same({ "armpw 1", "armck 1" }, { unpack(asked(2), 1, 2) }) -- 105 over 54: one
				assert.are.equal(1, #lines("openscouts lab=600 name=armlab drawn=4 asked=1 born=1"))
				assert.are.equal(1, (world.ai.alliesam:Alive(SgoTeam.TEAM, "scout")))
			end)

			it("cost no more than five armflea, one at least", function()
				for _, CASE in ipairs({
					{ 21, 4, 4 },
					{ 26, 4, 4 },
					{ 30, 4, 3 },
					{ 30, 2, 2 },
					{ 43, 4, 2 },
					{ 200, 3, 1 },
				}) do
					local rec = { id = LAB_ID, UNIT = world.DEFS[ids.armlab], chosenDefId = ids.armrock }
					world.DEFS[ids.armrock].metalCost = CASE[1]
					labstm.scoutLab, labstm.openingScouts = nil, CASE[2]
					local BATCH = labstm:ScoutBatch(rec, {
						Accept = function()
							return true
						end,
					})
					assert.are.same({ "scout", CASE[3] }, { BATCH.type, BATCH.size })
				end
			end)

			it("are none for a lab where nobody takes them: a builder first", function()
				draw(3)
				world.ai.lotsgm.CANDIDATES[ids.armlab].scout = nil
				labstm.standScout = function() end
				finishLab()
				assert.are.same(FIRST, asked(5))
				assert.are.equal(1, #lines("openscouts lab=600 name=armlab drawn=3 asked=0 born=0"))
			end)

			it("are none for the second lab, while the first makes them", function()
				draw(2)
				finishLab()
				assert.are.equal(-ids.armflea, batches()[1][1])
				assert.are.same({ -ids.armck, 1 }, { secondLab() })
				labB:OwnerDead()
				assert.are.equal(1, #lines("openscouts"))
			end)

			it("are over with the first lab dead halfway: the next one starts with the builder", function()
				draw(3)
				finishLab()
				produce("armflea", true)
				produce("armflea")
				assert.are.equal(0, #lines("openscouts"))
				labB:OwnerDead()
				assert.are.equal(1, #lines("openscouts lab=600 name=armlab drawn=3 asked=3 born=1"))
				assert.are.same({ -ids.armck, 1 }, { secondLab() })
				assert.are.equal(1, #lines("openscouts"))
			end)
		end)
	end)

	describe("the stats", function()
		it("are a line with what was asked, what came out and what is alive, for every purpose", function()
			finishLab()
			produce("armck", true)
			world.frame = 1800
			labstm:writeStats(1800)
			assert.matches(
				"^%[SGO labs%] team=1 frame=1800 labs=1 asked=builder=2,rez=0,scout=0,army=0,engineer=0,radar=0"
					.. " out=builder=1,rez=0",
				world.echoes[1]
			)
			assert.matches("out=builder=1,rez=0", world.echoes[1])
			assert.matches("alive=builder=1,rez=0", world.echoes[1])
			assert.matches(
				"first=0 stalls=0 stall_frames=0 stall_max=0 idle=0 expected=0 in_flight=0 lost=0 waits=0 kinds=bot1=2/0"
					.. " metal=builder=",
				world.echoes[1]
			)
		end)
	end)

	describe("the intents (labs_score.lua)", function()
		local function builders(count) -- a frame each: LabsTM reads its inputs once a frame
			for _ = 1, count do
				world.frame = world.frame + 1
				produce("armck", true)
			end
		end

		-- the unit def IDs of the lots of the lab
		local function typesAsked()
			local list = {}
			for _, commands in ipairs(batches()) do
				list[#list + 1] = commands[1]
			end
			return list
		end

		it("are the lots: builders first, then units that fight while the army is under its share", function()
			finishLab()
			assert.are.same({ -ids.armck }, typesAsked())
			builders(5) -- only builders spent: the army is under its share
			local asked = typesAsked()
			assert.are.equal(-ids.armham, asked[#asked]) -- no army yet: the first of the roles, battle
			assert.are.equal("batch:army", labstm.CHOSEN[labstm.LABS[LAB_ID]].name)
		end)

		it("are nothing for a lab whose army reaches no target, with the line of the composition", function()
			world.unreachable["896 640"] = true -- the start of the enemy, the only target
			wants("army")
			finishLab()
			assert.are.equal(0, #batches())
			assert.are.equal(
				1,
				#lines("%[SGO composition%] team=1 lab=600 name=armlab frame=0 purpose=army none reaches")
			)
			assert.are.equal(1, #lines("%[SGO lab%] team=1 unit=600 name=armlab frame=0 nothing to ask %(wants %-%)"))
		end)

		-- order 64 (pandaro): then a builder every alive + 3 units of the lab; no most
		it("are a builder again after alive + 3 units of the lab; no most", function()
			cadence()
			local function fighters(count)
				for _ = 1, count do
					world.frame = world.frame + 1
					produce("armpw", true)
				end
			end
			local function buildersAsked()
				local count = 0
				for _, defId in ipairs(typesAsked()) do
					count = count + (defId == -ids.armck and 1 or 0)
				end
				return count
			end
			finishLab()
			builders(1)
			for _ = 1, 2 do -- the other two of the first three, a soldier before each
				fighters(1)
				builders(1)
			end
			assert.are.equal(3, buildersAsked())
			fighters(5) -- 3 alive: every 6 units
			assert.are.equal(3, buildersAsked())
			while buildersAsked() < 4 do -- the lab asks again once its lot of the army is in
				fighters(1)
			end
			assert.is_true(labstm.LABS[LAB_ID].sinceBuilder == 0)
			builders(1)
			for _ = 1, 30 do
				fighters(1)
			end
			assert.is_true(buildersAsked() > 5) -- no most
		end)

		it("are asked again when the labs retry, every RETRY_FRAMES", function()
			wants()
			finishLab()
			assert.are.equal(0, #batches())
			wants("army")
			labstm:Update() -- too soon
			assert.are.equal(0, #batches())
			world.frame = 300
			labstm:Update()
			assert.are.equal(1, #batches())
		end)

		it("are let go when the lab dies", function()
			labstm.BuilderBatch = function() end
			finishLab()
			local rec = labstm.LABS[LAB_ID]
			assert.is_not_nil(labstm.CHOSEN[rec])
			labB:OwnerDead()
			assert.is_nil(labstm.CHOSEN[rec])
		end)
	end)
end)
