---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local ORDER_GRACE = 30
local WAIT_GRACE = 90
local CORRIDOR = 32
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

	-- the lab of the team, being built; finished with finishLab
	local function newLab()
		local lab = SgoTeam.place(world, LAB_ID, "armlab", cell(2, 2), 432, 432)
		lab.beingBuilt = true
		labB = SgoTeam.behaviour(world, LAB_ID, "LabsB")
	end

	local function finishLab()
		world.units[LAB_ID].beingBuilt = nil
		labB:OwnerBuilt()
	end

	before_each(function()
		world = SgoTeam.new({})
		ids = world.ids
		nextID = 1000
		SgoTeam.load(world)
		labstm = SgoTeam.loadLabs(world)
		newLab()
	end)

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

	-- TacticTM picks the first of the types that the lab accepts, as Pick does without its scores
	local function wants(...)
		local TYPES = { ... }
		world.ai.tactictm.Pick = function(_, who, _, executor)
			for _, typeName in ipairs(TYPES) do
				local INTENT = { type = typeName }
				if executor:Accept(INTENT, who) then
					return INTENT
				end
			end
		end
	end

	-- TacticTM wants builders while the lab has fewer than count, alive, in it or ordered; then nothing
	local function buildersUpTo(count)
		world.ai.tactictm.Pick = function(_, who, _, executor)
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
			assert.are.same({ { 432, 10, 432 + 12 * 4 + CORRIDOR / 2 } }, ORDERS[1].params)
			assert.are.same({ -ids.armck }, ORDERS[2].commands)
			assert.are.equal("2-1", ORDERS[2].method)
			labB:OwnerBuilt()
			assert.are.equal(2, #ordersOf(LAB_ID))
		end)

		it("is the rally point of a lab that faces another way, on the side of its door", function()
			world.units[LAB_ID].facing = 1 -- east
			finishLab()
			assert.are.same({ { 432 + 12 * 4 + CORRIDOR / 2, 10, 432 } }, ordersOf(LAB_ID)[1].params)
		end)

		it("is noted in LabsTM from the start, and ready when it is built", function()
			assert.is_false(labstm.LABS[LAB_ID].ready)
			finishLab()
			assert.is_true(labstm.LABS[LAB_ID].ready)
		end)

		it("is ready at once when it was there before the AI", function()
			SgoTeam.place(world, 601, "armlab", cell(3, 2))
			SgoTeam.behaviour(world, 601, "LabsB")
			assert.is_true(labstm.LABS[601].ready)
			assert.are.equal(2, #ordersOf(601)) -- the rally point and a batch
		end)
	end)

	describe("a batch of one builder", function()
		it("asks the next when its unit goes in, not when it comes out: with no fighters, units that fight", function()
			finishLab()
			assert.are.equal(1, #batches())
			produce("armck")
			assert.are.equal(2, #batches())
			assert.are.equal(-ids.armpw, batches()[2][1])
		end)

		it("counts the builders and the fighters of the kind of the lab, alive, in a lab or ordered", function()
			wants("builder")
			finishLab()
			for _ = 1, 3 do
				produce("armck", true)
			end
			local kind = labstm:KindOf(labstm.LABS[LAB_ID])
			assert.are.equal(4, #batches()) -- the batch of the next one is asked as the one before goes in
			assert.are.equal(3, labstm:Alive("builder"))
			assert.are.equal(4, labstm:Builders(kind))
			assert.are.equal(0, labstm:Fighters(kind))
			local fighter = produce("armpw")
			assert.are.equal(1, labstm:Fighters(kind))
			SgoTeam.dead(world, fighter)
			assert.are.equal(0, labstm:Fighters(kind))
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
			assert.are.equal(3, labstm:Alive("builder") + labstm.QUEUED.builder)
		end)

		it("asks again for a builder that dies in the lab, before it is out", function()
			finishLab()
			local first = produce("armck")
			assert.are.equal(2, #batches())
			SgoTeam.dead(world, first)
			assert.are.equal(0, labstm:Alive("builder"))
			assert.is_nil(labstm.MADE[first])
			-- the batch of the dead one is out: only the one asked when it went in is left
			assert.are.equal(1, #labstm.LABS[LAB_ID].BATCHES)
		end)

		it("does not count the commander, or a builder of another team", function()
			SgoTeam.place(world, 10, "armcom", cell(2, 2))
			SgoTeam.created(world, 10)
			finishLab()
			SgoTeam.place(world, 900, "armck", cell(3, 3), nil, nil, 2)
			SgoTeam.created(world, 900)
			assert.are.equal(0, labstm:Alive("builder"))
		end)

		it("counts the builders that were there when the AI started", function()
			world = SgoTeam.new({})
			ids = world.ids
			SgoTeam.load(world)
			SgoTeam.place(world, 20, "armck", cell(3, 3))
			SgoTeam.place(world, 10, "armcom", cell(2, 2))
			labstm = SgoTeam.loadLabs(world)
			assert.are.equal(1, labstm:Alive("builder"))
		end)
	end)

	describe("a batch of more than one unit", function()
		before_each(function()
			labstm.nextBatch = function()
				return "light"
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

		it("counts a unit that dies in the lab as out", function()
			for _ = 1, 3 do
				produce("armpw", true)
			end
			local fourth = produce("armpw")
			SgoTeam.dead(world, fourth)
			assert.are.equal(2, #batches())
		end)

		it("is the batch of its type: the size of BATCH, and the unit that the lab builds", function()
			labstm.nextBatch = function()
				return "medium"
			end
			for _ = 1, 4 do
				produce("armpw", true)
			end
			assert.are.equal(2, #batches())
			assert.are.same({ -ids.armrock, -ids.armrock, -ids.armrock }, batches()[2])
		end)

		it("asks nothing for a type that the lab does not build", function()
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
			assert.are.equal(4, labstm.QUEUED.light)
		end)
	end)

	describe("the unit that is asked", function()
		it(
			"is the most expensive of the type with the metal over half of the storage, the cheapest otherwise",
			function()
				finishLab()
				local rec = labstm.LABS[LAB_ID]
				world.metal = 501
				assert.are.equal(ids.armham, labstm:pick(rec, "medium"))
				world.metal = 500
				assert.are.equal(ids.armrock, labstm:pick(rec, "medium"))
				world.metal = 0
				assert.are.equal(ids.armrock, labstm:pick(rec, "medium"))
			end
		)

		it("is the only one of a type that has one", function()
			finishLab()
			world.metal = 1000
			assert.are.equal(ids.armpw, labstm:pick(labstm.LABS[LAB_ID], "light"))
			world.metal = 0
			assert.are.equal(ids.armpw, labstm:pick(labstm.LABS[LAB_ID], "light"))
		end)

		it("is none of a type that the lab does not build", function()
			finishLab()
			assert.is_nil(labstm:pick(labstm.LABS[LAB_ID], "nada"))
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

		it("leaves the units that were in it to count as out, and asks nothing more", function()
			labstm.nextBatch = function()
				return "light"
			end
			finishLab()
			local first = produce("armpw")
			labB:OwnerDead()
			local count = #batches()
			SgoTeam.dead(world, first)
			assert.are.equal(count, #batches())
			assert.are.equal(0, labstm.QUEUED.light)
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
				return "light"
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
		local wanted ---@type boolean

		local function waitsSent()
			local count = 0
			for _, order in ipairs(ordersOf(LAB_ID)) do
				if order.commands[1] == CMD.WAIT then
					count = count + 1
				end
			end
			return count
		end

		local function step(frames)
			world.frame = world.frame + frames
			labstm:Update()
		end

		before_each(function()
			wanted = false
			world.ai.tactictm.LabWait = function()
				return wanted
			end
			finishLab()
			world.units[LAB_ID].queue = { { id = -ids.armck } }
		end)

		it("is sent once when it is wanted, and not again while it is on its way", function()
			wanted = true
			step(1)
			assert.are.equal(1, waitsSent())
			step(WAIT_GRACE - 1)
			assert.are.equal(1, waitsSent())
			world.units[LAB_ID].queue = { { id = CMD.WAIT } }
			step(1)
			step(WAIT_GRACE * 3)
			assert.are.equal(1, waitsSent())
		end)

		it("is sent again when it was lost: not at the head of the queue after WAIT_GRACE", function()
			wanted = true
			step(1)
			step(WAIT_GRACE + 1)
			assert.are.equal(2, waitsSent())
			assert.are.equal(2, labstm.counts.waits)
		end)

		it("is taken away when it is no longer wanted, once", function()
			wanted = true
			step(1)
			world.units[LAB_ID].queue = { { id = CMD.WAIT } }
			step(1)
			wanted = false
			step(1)
			step(1)
			assert.are.equal(2, waitsSent())
			world.units[LAB_ID].queue = { { id = -ids.armck } }
			step(1)
			step(WAIT_GRACE * 3)
			assert.are.equal(2, waitsSent())
		end)

		it("is not sent to a lab with an empty queue", function()
			wanted = true
			world.units[LAB_ID].queue = {}
			step(1)
			assert.are.equal(0, waitsSent())
		end)
	end)

	describe("the queue of the opening", function()
		it("is the batches of LAB_QUEUE in order, with their sizes, then the intents of TacticTM", function()
			world = SgoTeam.new({})
			world.opening = true
			ids = world.ids
			SgoTeam.load(world)
			labstm = SgoTeam.loadLabs(world)
			newLab()
			finishLab()
			local SIZES = {}
			for _, BATCH in ipairs(world.env.Openings.LAB_QUEUE) do
				local COMMANDS = batches()[#batches()]
				SIZES[#SIZES + 1] = #COMMANDS
				assert.are.equal(BATCH.type == "builder" and -ids.armck or -ids.armpw, COMMANDS[1])
				for _ = 1, #COMMANDS do
					produce(BATCH.type == "builder" and "armck" or "armpw", true)
				end
			end
			assert.are.same({ 1, 3, 1, 5, 1 }, SIZES)
			assert.are.equal(#world.env.Openings.LAB_QUEUE + 1, #batches())
		end)
	end)

	describe("the stats", function()
		it("are a line with what was asked, what came out and what is alive, for every type", function()
			finishLab()
			produce("armck", true)
			world.frame = 1800
			labstm:writeStats(1800)
			assert.matches(
				"^%[SGO labs%] team=1 frame=1800 labs=1 asked=builder=1,rez=0,scout=0,light=1,medium=0,heavy=0,antiair=0"
					.. " out=builder=1,rez=0",
				world.echoes[1]
			)
			assert.matches("out=builder=1,rez=0", world.echoes[1])
			assert.matches("alive=builder=1,rez=0", world.echoes[1])
			assert.matches(
				"first=0 stalls=0 stall_frames=0 stall_max=0 idle=0 expected=0 in_flight=0 lost=0 waits=0 kinds=bot1=1/0$",
				world.echoes[1]
			)
		end)
	end)

	describe("the intents of TacticTM", function()
		local function builders(count) -- a frame each: TacticTM reads its inputs once a frame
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
			assert.are.equal(-ids.armpw, asked[#asked])
			assert.are.equal("batch:light", world.ai.tactictm.CHOSEN[labstm.LABS[LAB_ID]].name)
		end)

		it("are lots of the most expensive unit of the type when the team is rich", function()
			world.metal = 600
			wants("medium")
			finishLab()
			assert.are.equal(-ids.armham, typesAsked()[1])
		end)

		it(
			"are a builder again only when the fighters of the kind of the lab are over K_T1 for every builder",
			function()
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
				fighters(5) -- one builder for five: the one there is enough
				assert.are.equal(1, buildersAsked())
				fighters(5)
				assert.are.equal(2, buildersAsked())
			end
		)

		it("are asked again when the labs retry, every RETRY_FRAMES", function()
			wants()
			finishLab()
			assert.are.equal(0, #batches())
			wants("light")
			labstm:Update() -- too soon
			assert.are.equal(0, #batches())
			world.frame = 300
			labstm:Update()
			assert.are.equal(1, #batches())
		end)

		it("are let go when the lab dies", function()
			finishLab()
			local rec = labstm.LABS[LAB_ID]
			assert.is_not_nil(world.ai.tactictm.CHOSEN[rec])
			labB:OwnerDead()
			assert.is_nil(world.ai.tactictm.CHOSEN[rec])
		end)
	end)
end)
