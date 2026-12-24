---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local ORDER_GRACE = 30
local HELP_RECHECK = 150
local PERIOD = 450 -- frames between two samples of the engine

describe("SGO BuildersTM and BuildersB", function()
	local world ---@type table
	local buildingstm ---@type table
	local builderstm ---@type table
	local statictm ---@type table
	local ids ---@type table<string, integer>
	local commander ---@type table its BuildersB
	local builder ---@type table the BuildersB of a T1 builder
	local ecoBuilder ---@type table the BuildersB of the eco builder, not ready

	-- near the start, 384, 384: the first two for the commander too, the last one out of its reach
	local SPOTS = {
		{ x = 300, y = 10, z = 300 },
		{ x = 500, y = 10, z = 300 },
		{ x = 1000, y = 10, z = 700 },
	}

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function armckLabs() -- armck builds the lab too, as in the game
		local UNIT = world.ai.armygm.UNITS.armck
		UNIT.BUILDS = { "armlab", unpack(UNIT.BUILDS) }
	end

	local function hasLab() -- the team has its lab: none to make again (order 95)
		world.ai.labstm.T1Again = function()
			return nil
		end
	end

	before_each(function()
		world = SgoTeam.new(SPOTS)
		world.energy = 500 -- order 52: the storage at half, no converter (over 0.75) and no energy (not asked)
		ids = world.ids
		buildingstm, builderstm = SgoTeam.load(world)
		statictm = world.ai.statictm
		SgoTeam.place(world, 10, "armcom", cell(2, 2))
		SgoTeam.place(world, 20, "armck", cell(3, 3))
		commander = SgoTeam.behaviour(world, 10)
		builder = SgoTeam.behaviour(world, 20)
		-- the eco (order 49: a post), in the base and never ready, the first out; the builder 20 an expander
		SgoTeam.place(world, 30, "armck", cell(2, 2))
		ecoBuilder = SgoTeam.behaviour(world, 30)
		ecoBuilder.exit, builderstm.exits = 1, 1
		ecoBuilder.post, builder.post = "eco", "expansion"
		hasLab()
	end)

	-- the builder 20 is the eco (order 49): the jobs of the eco
	local function eco20()
		builder.post, ecoBuilder.post = "eco", nil
	end

	-- the builder unitID is an eco too
	local function ecoAt(unitID)
		builderstm.BUILDERS[unitID].post = "eco"
	end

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

	-- the spots taken by other builders
	local function spotsTaken()
		for k = 1, #SPOTS do
			buildingstm:TakeSpot(k, ids.armmex, 102 + k)
		end
	end

	-- a turn of EconomyTM, of ManagementTM and of TacticTM (the choices of LabsTM) at the frame: the intents again
	local function needsAt(frame)
		world.frame = frame
		world.ai.economytm:Update()
		world.ai.managementtm:Update()
		world.ai.tactictm:Update()
	end

	-- energy enough at the frame: its income over what is asked, the storage at half
	local function energyFine(frame)
		world.flows.energy.income, world.flows.energy.pull = 100, 50
		needsAt(frame or 0)
	end

	-- order 52: the energy asked ask times the income (100), the storage at level (of 1000), at the frame
	local function energyAsked(ask, level, frame)
		world.flows.energy.income, world.flows.energy.pull = 100, 100 * ask
		world.energy = 1000 * level
		needsAt(frame or 0)
	end

	-- two solars promised to other builders: the energy is not short, there are two under way
	local function twoSolars()
		world.ai.placementtm:Place("solar", ids.armsolar, 101, world.ai.armygm.UNITS.armck)
		world.ai.placementtm:Place("solar", ids.armsolar, 102, world.ai.armygm.UNITS.armck)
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
			assert.are.equal(9, #world.lines) -- armsolar, armwin, armestor, armnanotc, armmstor, armmakr, armrad, armllt, armadvsol
		end)
	end)

	describe("the intents of LabsTM", function()
		it("are taken in order: the first one the builder can do", function()
			energyFine()
			builder:OwnerBuilt()
			assert.are.same({ -ids.armmex, 1000, 700 }, { orderOf(20) }) -- its first extractor: the closest to it (order 42)
			assert.are.equal("expansion", builder.need) -- a builder alone is of the expansion: the spots first
		end)

		it("are never an extractor for the eco of level 1, with the free spots there", function()
			energyFine()
			eco20()
			builder:OwnerBuilt()
			assert.are_not.equal(-ids.armmex, (orderOf(20)))
		end)

		-- order 52: the energy of level 1 by one rule, for every role
		it("are left for the energy by the rule: asked 1.2 times the income, the storage at half", function()
			energyAsked(1.2, 0.5)
			builder:OwnerBuilt()
			assert.are.same({ -ids.armsolar }, { (orderOf(20)) })
			assert.are.equal("energy:expansion", builder.need)
			-- where it is, not in the base (order 15)
			assert.are.equal("outpost", buildingstm.OPEN:Get(math.floor(builder.key / 256)).role)
		end)

		it("are not the energy for a builder of level 1: asked 1.2 times the income, the storage at 0.9", function()
			energyAsked(1.2, 0.9)
			spotsTaken()
			builder:OwnerBuilt()
			assert.are_not.equal(-ids.armsolar, (orderOf(20)))
			assert.are_not.equal("energy", builder.need)
		end)

		it("are left for solars by every builder of level 1 with the metal high and the energy low, no cap", function()
			world.energy, world.metal = 200, 900
			needsAt(0)
			builder:OwnerBuilt()
			commander:OwnerBuilt() -- order 43: the commander has its own jobs
			SgoTeam.place(world, 21, "armck", cell(3, 3))
			SgoTeam.behaviour(world, 21):OwnerBuilt()
			assert.are.same({ -ids.armsolar, -ids.armsolar }, {
				(orderOf(20)),
				(orderOf(21)),
			})
			assert.are_not.equal(-ids.armsolar, (orderOf(10)))
		end)

		it("are left for the energy by every builder of level 1 by the rule, the eco and the expansion", function()
			energyAsked(1.2, 0.5)
			ecoBuilder:OwnerDead()
			builder.post = nil -- order 49: the eco is the first out
			for unitID = 21, 22 do -- three builders of level 1 as close to the base: the first one is eco
				SgoTeam.place(world, unitID, "armck", cell(3, 3))
				SgoTeam.behaviour(world, unitID)
			end
			builder:OwnerBuilt()
			assert.are.same({ -ids.armsolar }, { (orderOf(20)) })
			assert.are.equal("energy:eco", builder.need)
			builderstm.BUILDERS[21]:OwnerBuilt()
			assert.are.same({ -ids.armsolar, "energy:expansion" }, { (orderOf(21)), builderstm.BUILDERS[21].need })
		end)

		-- the economy of the advanced solar of Armada (350 metal, 5000 energy) over ADVSOL_SECONDS 30: incomes 167 and
		-- 11.7 (the stores weigh nothing, order 34); one field changed by CHANGE
		local setEconomy

		local function advsolEconomy(CHANGE)
			world.ai.economytm.EnergyKind = function() -- on a windy map too: the wind falls for minutes
				return "wind"
			end
			ecoBuilder:OwnerDead()
			builder.post = nil -- order 49: the eco is the first out
			for unitID = 21, 22 do -- three builders of level 1: the first one is eco
				SgoTeam.place(world, unitID, "armck", cell(3, 3))
				SgoTeam.behaviour(world, unitID)
			end
			setEconomy(CHANGE)
			builder:OwnerBuilt() -- the eco builder
		end

		setEconomy = function(CHANGE) -- after 1800 frames: the short average of EconomyTM forgets the one of before
			world.energy, world.metal = 600, 400
			world.flows.energy.income, world.flows.energy.expense = 250, 250
			world.flows.metal.income = 20
			for field, value in pairs(CHANGE or {}) do
				if field == "energyIncome" then
					world.flows.energy.income = value
				elseif field == "metalIncome" then
					world.flows.metal.income = value
				else
					world[field] = value
				end
			end
			world.flows.energy.pull = 1.2 * world.flows.energy.income -- order 52: the energy wanted
			needsAt(world.frame + 1800)
		end

		it(
			"give an eco builder the advanced solar with the economy able to pay it, not one of the expansion",
			function()
				advsolEconomy()
				assert.are.same({ -ids.armadvsol }, { (orderOf(20)) })
				assert.is_false(builderstm:advancedSolar(builderstm.BUILDERS[21])) -- of the expansion
			end
		)

		it("leave the advanced solar with the energy income under its energy in 30 seconds", function()
			advsolEconomy({ energyIncome = 5000 / 30 })
			assert.is_true(builderstm:advancedSolar(builder))
			setEconomy({ energyIncome = 160 })
			assert.is_false(builderstm:advancedSolar(builder))
		end)

		it("leave the advanced solar with the metal income under its metal in 30 seconds", function()
			advsolEconomy({ metalIncome = 350 / 30 })
			assert.is_true(builderstm:advancedSolar(builder))
			setEconomy({ metalIncome = 11 })
			assert.is_false(builderstm:advancedSolar(builder))
		end)

		it("give the advanced solar whatever is stored (order 34)", function()
			advsolEconomy({ energy = 0, metal = 0 })
			assert.is_true(builderstm:advancedSolar(builder))
		end)

		-- block 2, pandaro on 22 December: advanced panels while the T2 is made are not intelligent
		it("make no advanced solar while an advanced lab is under way", function()
			world.ai.labstm.T2Lab = function()
				return ids.armalab
			end
			SgoTeam.place(world, 40, "armack", cell(3, 3))
			local _, x, z = world.ai.placementtm:Place("lab", ids.armalab, 40, world.ai.armygm.UNITS.armack)
			advsolEconomy()
			assert.is_true(builderstm:advancedSolar(builder)) -- only taken
			SgoTeam.place(world, 60, "armalab", world.grid:RawPosToIndex(x, z), x, z)
			SgoTeam.created(world, 60, 40)
			world.frame = world.frame + 1 -- an input is read once a frame
			assert.is_false(builderstm:advancedSolar(builder))
			ecoAt(21)
			builderstm.BUILDERS[21]:OwnerBuilt()
			assert.are.same({ -ids.armsolar }, { (orderOf(21)) })
			SgoTeam.finished(world, 60)
			world.frame = world.frame + 1
			assert.is_true(builderstm:advancedSolar(builder))
		end)

		it("make two solars, then wind generators in cells of their own, on a windy map", function()
			world = SgoTeam.new(SPOTS)
			world.env.Game.windMin, world.env.Game.windMax = 3, 10
			ids = world.ids
			buildingstm, builderstm = SgoTeam.load(world)
			statictm = world.ai.statictm
			SgoTeam.place(world, 20, "armck", cell(3, 3))
			builder = SgoTeam.behaviour(world, 20)
			energyAsked(1.2, 0.5) -- the energy wanted
			spotsTaken()
			builder:OwnerBuilt()
			assert.are.same({ -ids.armsolar }, { (orderOf(20)) })
			for unitID = 501, 502 do -- two solars of another builder, finished
				local _, x, z = world.ai.placementtm:Place("solar", ids.armsolar, 101, world.ai.armygm.UNITS.armck)
				create(unitID, "armsolar", x, z, 101)
				SgoTeam.finished(world, unitID)
			end
			world.ai.builderstm:Ready(builder)
			assert.are.same({ -ids.armwin }, { (orderOf(20)) })
			assert.are.equal("wind", buildingstm.OPEN:Get(math.floor(builder.key / 256)).role)
		end)

		it("of the base are left by a builder far from it to the builders near it: the extractors are not", function()
			energyFine()
			world.units[20].x, world.units[20].z = 1950, 1950
			builder:OwnerBuilt()
			assert.are.same({ -ids.armmex, 1000, 700 }, { orderOf(20) }) -- its first extractor: the closest to it
			SgoTeam.place(world, 21, "armck", cell(3, 3), 1950, 1950)
			local far = SgoTeam.behaviour(world, 21)
			spotsTaken()
			far:OwnerBuilt()
			assert.are_not.equal(-ids.armsolar, (orderOf(21)))
			assert.are_not.equal("energy", far.need)
		end)

		it("of the base are taken by an eco builder far from it: it goes back", function()
			eco20()
			world.flows.energy.income, world.energy = 450, 1000
			needsAt(0)
			world.units[20].x, world.units[20].z = 1950, 1950
			world.units[10].x, world.units[10].z = 1950, 1900
			spotsTaken()
			builder:OwnerBuilt()
			assert.are.same({ -ids.armestor }, { (orderOf(20)) })
			assert.are.equal("storage", builder.need)
		end)

		-- order 83 (pandaro): one builder, the energy over 0.75 at 250 of income: the storage, then the converter
		it("make the energy storage before the converter, with one builder", function()
			eco20()
			world.flows.energy.income, world.energy = 250, 800
			needsAt(0)
			spotsTaken()
			builder:OwnerBuilt()
			assert.are.same({ -ids.armestor }, { (orderOf(20)) })
			local _, x, z = orderOf(20)
			create(700, "armestor", x, z, 20)
			needsAt(16 * 30) -- the intents again, the storage under way
			SgoTeam.finished(world, 700) -- the energy still over 0.75
			assert.are.same({ -ids.armmakr }, { (orderOf(20)) })
			assert.are.equal("converter", builder.need)
		end)

		it("make the first energy storage in a cell of the role mix", function()
			eco20()
			world.flows.energy.income, world.energy = 450, 1000
			needsAt(0)
			spotsTaken()
			builder:OwnerBuilt()
			assert.are.same({ -ids.armestor }, { (orderOf(20)) })
			assert.are.equal("storage", builder.need)
			assert.are.equal("mix", buildingstm.OPEN:Get(math.floor(builder.key / 256)).role)
		end)

		describe("of buildpower", function()
			local LAB = 600

			before_each(function()
				world.ai.labstm.WEIGHTS["lab:t2"] = 0 -- the metal in excess wants the advanced lab first
				-- metal spent too slowly in the last minute, the incomes for the first nano, and the lab under way
				world.flows.metal.income, world.flows.energy.income = 15, 120
				table.insert(world.history, 1, { frame = 0 })
				needsAt(0)
				table.insert(world.history, 2, { frame = 4 * PERIOD, metalProduced = 150, metalUsed = 100 })
				needsAt(4 * PERIOD + 10)
				spotsTaken()
				local _, x, z = world.ai.placementtm:Place("lab", ids.armlab, 99, world.ai.armygm.UNITS.armck)
				create(LAB, "armlab", x, z, 99)
				commander.job, commander.buildingID = "lab", LAB -- it works on it (order 95, resumeLab)
			end)

			it("make two nano turrets in the cell of the lab, then in a cell of nano turrets", function()
				eco20()
				builder:OwnerBuilt()
				assert.are.equal(-ids.armnanotc, (orderOf(20)))
				assert.are.equal("buildpower", builder.need)
				local i = math.floor(builder.key / 256)
				assert.are.equal("lab", buildingstm.OPEN:Get(i).role)
				local _, x, z = orderOf(20)
				create(700, "armnanotc", x, z, 20)
				SgoTeam.finished(world, 700)
				assert.are.equal(-ids.armnanotc, (orderOf(20)))
				assert.are.equal("lab", buildingstm.OPEN:Get(math.floor(builder.key / 256)).role) -- LAB_NANOS 2
				_, x, z = orderOf(20)
				create(701, "armnanotc", x, z, 20)
				SgoTeam.finished(world, 701)
				assert.are.equal(-ids.armnanotc, (orderOf(20)))
				assert.are.equal("nano", buildingstm.OPEN:Get(math.floor(builder.key / 256)).role)
			end)

			it("are taken by an eco builder after the energy of its role (order 14: no energy, no nano)", function()
				eco20()
				world.ai.managementtm.VALUES.energyWanted = 1 -- in the frame: the rule of the energy (order 52)
				assert.is_true(world.ai.managementtm:RoleEnergy("eco"))
				builder:OwnerBuilt()
				assert.are.equal("energy:eco", builder.need)
			end)

			it("are after another lab wanted, for an eco builder (order 15: a lab spends more)", function()
				eco20()
				local labstm = world.ai.labstm
				needsAt(4 * PERIOD + 20)
				labstm.NewLab = function()
					return ids.armalab -- a lab that armck builds
				end
				labstm.WEIGHTS.lab = 5
				needsAt(4 * PERIOD + 30)
				builder:OwnerBuilt()
				assert.are.same({ -ids.armalab, "lab" }, { (orderOf(20)), builder.need })
			end)

			it("make two nano turrets at a time", function()
				eco20()
				builder:OwnerBuilt()
				SgoTeam.place(world, 21, "armck", cell(3, 3))
				local second = SgoTeam.behaviour(world, 21)
				ecoAt(21)
				second:OwnerBuilt()
				assert.are.same({ -ids.armnanotc }, { (orderOf(21)) })
				SgoTeam.place(world, 22, "armck", cell(3, 3))
				local third = SgoTeam.behaviour(world, 22)
				ecoAt(22)
				third:OwnerBuilt()
				assert.are_not.equal(-ids.armnanotc, (orderOf(22)))
			end)

			it("go on to the next intent when no nano turret has a place", function()
				world.blocked = function(defID, _, _)
					return defID == ids.armnanotc
				end
				builder:OwnerBuilt()
				assert.are_not.equal(-ids.armnanotc, (orderOf(20)))
				assert.are_not.equal("buildpower", builder.need)
			end)

			it("are not a nano turret for the commander, that does not build it", function()
				commander:OwnerBuilt()
				assert.are_not.equal("buildpower", commander.need)
			end)
		end)
	end)

	it("the retries go on from the last one tried: two that find nothing do not stop the others (order 95)", function()
		local CALLS = { [41] = 0, [42] = 0, [43] = 0, [44] = 0 }
		local function called(_, unit) -- it finds nothing
			CALLS[unit.id] = CALLS[unit.id] + 1
		end
		builderstm.assign, builderstm.recheck = called, called
		for unitID = 41, 44 do
			SgoTeam.place(world, unitID, "armck", cell(2, 2))
			local waits = SgoTeam.behaviour(world, unitID)
			waits.ready, waits.waiting, waits.helping = true, unitID < 44, unitID == 44
		end
		world.frame = 1000
		builderstm:Update()
		CALLS[41], CALLS[42], CALLS[43], CALLS[44] = 0, 0, 0, 0
		for _ = 1, 10 do -- two in a turn
			world.frame = world.frame + world.env.Schedule.STEP
			builderstm:Update()
		end
		assert.same({ [41] = 5, [42] = 5, [43] = 5, [44] = 5 }, CALLS)
	end)

	describe("a builder with no need it can do", function()
		local LAB = 600

		before_each(function()
			spotsTaken()
			world.ai.placementtm:Place("solar", ids.armsolar, 101, world.ai.armygm.UNITS.armck) -- the energy to grow is under way
			commander:OwnerDead() -- no other builder to help
			world.units[10] = nil
			eco20() -- the lab and the constructions are in the base
			energyFine()
		end)

		-- the lab of the team, finished, making a unit when making is true
		local function lab(making)
			local _, x, z = world.ai.placementtm:Place("lab", ids.armlab, 99, world.ai.armygm.UNITS.armck)
			create(LAB, "armlab", x, z, 99)
			SgoTeam.finished(world, LAB)
			world.units[LAB].building = making and 999 or nil
		end

		it("helps the lab that makes something", function()
			lab(true)
			builder:OwnerBuilt()
			assert.are.same({ CMD.GUARD, LAB }, { orderOf(20) })
			assert.is_true(builder.helping)
			assert.are.equal("help", builder.need)
		end)

		it("else helps the construction closest by road", function()
			lab(false)
			create(500, "armsolar", 900, 600, 99) -- the closest in a straight line, far by road
			create(501, "armsolar", 640, 900, 99)
			world.paths["900 600"] = { 640, 2000 }
			builder:OwnerBuilt()
			assert.are.same({ CMD.GUARD, 501 }, { orderOf(20) })
			assert.is_true(builder.helping)
		end)

		it("else helps the builder closest by road that goes to build something", function()
			energyFine() -- the first builder is eco: no energy for it
			lab(false)
			SgoTeam.place(world, 21, "armck", cell(1, 3))
			local walker = SgoTeam.behaviour(world, 21)
			walker:Build("solar", 0, ids.armsolar, 100, 700) -- on its way to the place
			SgoTeam.place(world, 22, "armck", cell(4, 3)) -- closer, with no building to make
			SgoTeam.behaviour(world, 22):Wait()
			builder:OwnerBuilt()
			assert.are.same({ CMD.GUARD, 21 }, { orderOf(20) })
			assert.is_true(builder.helping)
		end)

		-- order 57 (pandaro): the T1 help the T2, not the other way
		it("of level 2 does not help a builder of level 1", function()
			lab(false)
			SgoTeam.place(world, 21, "armck", cell(1, 3))
			SgoTeam.behaviour(world, 21):Build("solar", 0, ids.armsolar, 100, 700)
			SgoTeam.place(world, 40, "armack", cell(3, 3))
			local advanced = SgoTeam.behaviour(world, 40)
			assert.is_nil(builderstm:builderToHelp(advanced, 640, 640))
			assert.are.equal(21, builderstm:builderToHelp(builder, 640, 640))
		end)

		it("with nothing to help, waits and is written once", function()
			builder:OwnerBuilt()
			assert.is_true(builder.waiting)
			assert.are.equal(0, #world.orders)
			builderstm:Update()
			local IDLE = {}
			for _, line in ipairs(world.echoes) do
				IDLE[#IDLE + 1] = line:find("^%[SGO idle%]") and line or nil
			end
			assert.are.equal(1, #IDLE)
			assert.matches("^%[SGO idle%] builder team=1 unit=20 name=armck job=nil last=none frame=0", IDLE[1])
			assert.matches(
				"reason=nothing to do: 0 intents to build, none it can do; no lab making, no construction, no builder$",
				IDLE[1]
			)
			assert.are.equal(1, builderstm.counts.idleLines)
			assert.are.equal(1, builderstm:Waiting())
		end)

		it("that helps looks at the needs again after a while, and takes one it can do", function()
			lab(true)
			builder:OwnerBuilt()
			world.units[20].cmd = CMD.GUARD
			world.flows.energy.income, world.energy = 450, 1000 -- more jobs of the base are wanted
			needsAt(HELP_RECHECK)
			builderstm:Update()
			assert.are.same({ CMD.GUARD, LAB }, { orderOf(20) })
			needsAt(HELP_RECHECK + 1) -- due, but the retries of this step are spent
			builderstm:Update()
			assert.are.same({ CMD.GUARD, LAB }, { orderOf(20) })
			needsAt(HELP_RECHECK + world.env.Schedule.STEP) -- the retries of the next step
			builderstm:Update()
			assert.is_true(orderOf(20) < 0) -- a building of the base
			assert.is_false(builder.helping)
			assert.are.equal(1, builderstm.counts.leftHelp)
		end)

		it("that helps goes on helping when there is still no need it can do", function()
			lab(true)
			builder:OwnerBuilt()
			world.units[20].cmd = CMD.GUARD
			local order = lastOrder()
			needsAt(HELP_RECHECK + 1)
			builderstm:Update() -- the commander gets its first job too
			for n = #world.orders, 1, -1 do
				assert.is_true(world.orders[n] == order or world.orders[n].unit ~= 20)
			end
			assert.is_true(builder.helping)
			assert.are.equal(HELP_RECHECK + 1, builder.checkFrame)
		end)

		it("that helps the lab takes the next job when the lab stops", function()
			lab(true)
			builder:OwnerBuilt()
			world.units[20].cmd = CMD.GUARD
			world.units[LAB].building = nil
			world.frame = ORDER_GRACE + 1
			builderstm:Update()
			assert.is_true(builder.waiting)
		end)
	end)

	describe("who goes where", function()
		before_each(function()
			energyFine()
		end)

		it("sends a builder to the closest spot", function()
			commander:OwnerBuilt()
			assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(10) })
			assert.are.equal(-1, commander.key)
		end)

		it("takes the closest spot in a straight line: the road does not weigh (order 14bis)", function()
			world.paths["300 300"] = { 1000, 300 } -- around: much longer
			commander:OwnerBuilt()
			assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(10) })
			assert.are.equal(0, world.ai.placementtm.ROAD_COUNTS.roadDiffers)
		end)

		it("sends two builders in the base to the two spots closest to the base, not the same (order 14bis)", function()
			SgoTeam.place(world, 21, "armck", 1, 384, 384)
			world.units[20].x, world.units[20].z = 384, 384
			local other = SgoTeam.behaviour(world, 21)
			builder:OwnerBuilt()
			other:OwnerBuilt()
			assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(20) })
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(21) })
		end)

		it(
			"sends a builder by a spot taken to the free spot closest to it, not back to the base (order 14bis)",
			function()
				buildingstm:TakeSpot(3, ids.armmex, 103) -- the spot by the builder: its extractor, just made
				world.units[20].x, world.units[20].z = 1000, 650 -- 2 is closer to it than 1, 1 closer to the base
				builder:OwnerBuilt()
				assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(20) })
			end
		)

		it("takes the spot closest to it, not the one closest to the base (order 42)", function()
			world.units[20].x, world.units[20].z = 1000, 650 -- just out, by the spot 3
			builder:OwnerBuilt()
			assert.are.same({ -ids.armmex, 1000, 700 }, { orderOf(20) })
		end)

		it("the closest spot not free or not safe: no extractor, not the next one (order 42)", function()
			world.units[20].x, world.units[20].z = 1000, 650
			world.threat[world.grid:RawPosToIndex(1000, 700)] = 10 -- threat at the spot 3
			builder:OwnerBuilt()
			assert.are_not.equal(-ids.armmex, (orderOf(20)))
			world.ai.placementtm.safeFrame = -1 -- SafeSpots counts all the free and safe ones: 1 and 2
			assert.are.same({ 2 }, { world.ai.placementtm:SafeSpots() })
			world.threat = {}
			world.spotStates[buildingstm.SPOTS[3]] = "enemy" -- an enemy extractor on it
			world.ai.builderstm:Ready(builder)
			assert.are_not.equal(-ids.armmex, (orderOf(20)))
		end)

		it("sends a builder to any spot it reaches, and so the commander after the opening", function()
			buildingstm:TakeSpot(1, ids.armmex, 103)
			buildingstm:TakeSpot(2, ids.armmex, 104)
			world.ai.enemyam.DEAD[SgoTeam.ENEMY_TEAM] = true -- the spot is closer to its start
			commander:OwnerBuilt()
			assert.are.same({ -ids.armmex, 1000, 700 }, { orderOf(10) })
		end)

		it("weighs the mobile enemies at a spot against our army there (orders 43, 95)", function()
			builderstm.helpJob = function() -- no extractor: it helps nobody here
				return false
			end
			buildingstm:TakeSpot(1, ids.armmex, 103)
			buildingstm:TakeSpot(2, ids.armmex, 104)
			world.units[20].x, world.units[20].z = 600, 650 -- 400 elmos from the spot 3
			local UNITS = world.ai.armygm.UNITS
			world.enemies[1] = { id = 900, UNIT = UNITS.armwar, x = 1000, z = 800, INDEX = 1 } -- 270 of metal
			builder:OwnerBuilt()
			assert.are_not.equal(-ids.armmex, (orderOf(20))) -- none of ours
			SgoTeam.place(world, 40, "armwar", 1, 1000, 600) -- 100 elmos away: it may fire there
			world.ai.alliesam.ALL = { world.ai.alliesam:Unit(40) }
			world.ai.builderstm:Ready(builder)
			assert.are_not.equal(-ids.armmex, (orderOf(20))) -- 270 against 270: not 1.2 times
			SgoTeam.place(world, 41, "armwar", 1, 950, 600)
			SgoTeam.place(world, 42, "armwar", 1, 100, 100) -- too far to fire there: it does not count
			world.ai.alliesam.ALL[2] = world.ai.alliesam:Unit(41)
			world.ai.alliesam.ALL[3] = world.ai.alliesam:Unit(42)
			world.ai.builderstm:Ready(builder)
			assert.are.same({ -ids.armmex, 1000, 700 }, { orderOf(20) })
		end)

		it("takes only the spots where the team may work, and counts only them (order 43)", function()
			world.ai.tactictm.MayWork = function(_, x)
				return x < 768
			end
			world.units[20].x, world.units[20].z = 1000, 650 -- by the spot 3: not where it may work
			builder:OwnerBuilt()
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(20) })
			world.ai.placementtm.safeFrame = -1
			assert.are.same({ 1 }, { world.ai.placementtm:SafeSpots() }) -- 1; 2 is promised
		end)

		it(
			"sends the commander with no spot nor tower to the cell of its section closest to it, to wait (order 43)",
			function()
				buildingstm:TakeSpot(1, ids.armmex, 103)
				buildingstm:TakeSpot(2, ids.armmex, 104)
				buildingstm:TakeSpot(3, ids.armmex, 105)
				world.ai.tactictm.ClosestFront = function()
					return 896, 384, 512 * 512
				end
				commander:OwnerBuilt()
				assert.are.same({ CMD.MOVE, 896, 384 }, { orderOf(10) })
				assert.are.same({ true, "commander:wait" }, { commander.waiting, commander.need })
			end
		)

		it("makes a builder in a block of ours leave it by the corridor before it goes to another cell", function()
			world.ai.placementtm:Place("solar", ids.armsolar, 101, world.ai.armygm.UNITS.armck)
			buildingstm:TakeSpot(1, ids.armmex, 102)
			buildingstm:TakeSpot(2, ids.armmex, 103)
			world.units[20].x, world.units[20].z = 470, 300 -- in the block of the cell 2, 2, close to its east side
			builder:OwnerBuilt()
			local order = lastOrder()
			assert.are.same({ CMD.MOVE, -ids.armmex }, order.commands)
			assert.are.same({ 504, 10, 300 }, order.params[1])
			assert.are.same({ 0, CMD.OPT_SHIFT }, order.options)
			assert.are.equal(1, builderstm.counts.exits)
		end)

		it("helps the closest construction when it has no job, by guarding it", function()
			eco20() -- both in the base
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
			builderstm.helpJob = function() -- no extractor: it helps nobody here
				return false
			end
			commander:OwnerDead()
			world.units[10] = nil
			twoSolars()
			spotsTaken()
			builder:OwnerBuilt()
			assert.is_true(builder.waiting)
			assert.are.equal(0, #world.orders)
			buildingstm:Release(-3, 105)
			needsAt(0)
			builderstm:Update()
			assert.are.same({ -ids.armmex, 1000, 700 }, { orderOf(20) })
			assert.is_false(builder.waiting)
		end)
	end)

	describe("the roles (decision 66)", function()
		it("make a builder that becomes eco leave its tower and take a job of the eco (order 14bis)", function()
			energyFine()
			builder.ready = true
			builder:Build("defence", -9, ids.armllt, 1000, 700) -- taken while of the expansion
			eco20()
			world.frame = ORDER_GRACE + 1
			builderstm:Update()
			assert.are_not.equal("defence", builder.job)
			assert.are.equal(1, builderstm.counts.ecoDrop)
			builder.post = "expansion" -- of the expansion: it keeps a job of its own
			builder:Build("defence", -9, ids.armllt, 1000, 700)
			builderstm:Update()
			assert.are.equal("defence", builder.job)
		end)

		it("let an eco builder help its kinds anywhere (order 14), the expansion only out of the base", function()
			local x, z = world.units[20].x, world.units[20].z
			local UNITS = world.ai.armygm.UNITS
			assert.are.same({ false, true }, {
				builderstm:mayHelp(builder, x, z, 384, 384, UNITS.armsolar),
				builderstm:mayHelp(builder, x, z, 1950, 1950, UNITS.armsolar),
			})
			eco20()
			assert.are.same({ true, true, false, false, false }, {
				builderstm:mayHelp(builder, x, z, 384, 384, UNITS.armsolar),
				builderstm:mayHelp(builder, x, z, 1950, 1950, UNITS.armestor),
				builderstm:mayHelp(builder, x, z, 384, 384, UNITS.armllt),
				builderstm:mayHelp(builder, x, z, 384, 384, UNITS.armmex),
				builderstm:mayHelp(builder, x, z, 384, 384, UNITS.armrad),
			})
		end)

		it(
			"send a builder where the enemies are stronger to guard our nano turret closer than the base, else home",
			function()
				local alliesam = world.ai.alliesam
				world.env.DebugGM.BLACKBOX = true
				energyFine()
				builder:OwnerBuilt()
				world.units[20].x, world.units[20].z = 1500, 1500
				local LIST = world.ai.enemyam.LIST
				local WAR = { UNIT = world.DEFS[ids.armwar], x = 1900, z = 1500 }
				LIST[1] = WAR
				SgoTeam.place(world, 500, "armnanotc", 1, 1300, 1300)
				-- a tower closer: not a shelter
				world.turrets[1] = { id = 501, x = 1400, z = 1400, UNIT = world.DEFS[ids.armllt], INDEX = cell(2, 2) }
				builderstm:flee(world.frame)
				assert.same(
					{ true, "nano", 500, CMD.GUARD },
					{ alliesam:Fled(20), builder.fleeTo, builder.shelterID, (orderOf(20)) }
				)
				assert.same({ 1500, 1500, world.frame }, { alliesam:FledFrom(20) })
				assert.is_nil(builder.job)
				-- the nano turret gone, the order over: home
				world.units[500] = nil
				world.frame = world.frame + ORDER_GRACE + 1
				world.units[20].cmd = nil
				builderstm:flee(world.frame)
				assert.is_nil(builder.shelterID)
				assert.equal("home", builderstm:limitOf(builder))
				LIST[1] = nil
				builderstm:flee(world.frame)
				assert.is_false(alliesam:Fled(20))
				-- no nano turret closer than the base: home
				SgoTeam.place(world, 500, "armnanotc", 1, 4000, 4000)
				world.units[20].health = 10 -- no enemy: it stays
				builderstm:flee(world.frame)
				assert.is_false(alliesam:Fled(20))
				LIST[1] = WAR
				builderstm:flee(world.frame)
				assert.same({ true, "home" }, { alliesam:Fled(20), builder.fleeTo })
				builder:OwnerDead()
				assert.is_false(alliesam:Fled(20))
				local events = {}
				for _, line in ipairs(world.echoes) do
					events[#events + 1] = line:match("bflee unit=20 .*event=(%a+)")
				end
				assert.same({ "leave", "back", "leave", "dead" }, events)
			end
		)

		-- order 95: a tower does not go away, so it does not keep the builder in flight; it counts to flee
		it("comes back with its health full to a place under an enemy tower, not under a mobile enemy", function()
			local alliesam, enemyam = world.ai.alliesam, world.ai.enemyam
			energyFine()
			builder:OwnerBuilt()
			local x, z = 900, 600
			world.units[20].x, world.units[20].z, world.units[20].health = x, z, 50
			enemyam.STATICS[801] = { UNIT = world.DEFS[ids.armllt], POS = { x = x, z = z } }
			world.threat[world.grid:RawPosToIndex(x, z)] = 85
			builderstm:flee(world.frame)
			assert.is_true(alliesam:Fled(20)) -- the tower counted: ours over it 0
			world.units[20].x, world.units[20].z, world.units[20].health = 384, 384, 100
			enemyam.LIST[1] = { UNIT = world.DEFS[ids.armwar], x = x, z = z }
			builderstm:flee(world.frame)
			assert.is_true(alliesam:Fled(20))
			enemyam.LIST[1] = nil
			enemyam.MEMORY[802] = -- remembered there: it does not go away by itself, nor does it count to flee or be back
				{ UNIT = world.DEFS[ids.armwar], metal = 270, layer = "G", x = x, z = z }
			builderstm:flee(world.frame)
			assert.is_false(alliesam:Fled(20))
			local controlam = world.ai.controlam
			assert.same({ nil, 0 }, { controlam:RatioAt(x, z, "mobile"), controlam:RatioAt(x, z) })
			enemyam.STATICS[801] = nil
			world.units[20].x, world.units[20].z, world.units[20].health = x, z, 50
			builderstm:flee(world.frame)
			assert.is_false(alliesam:Fled(20))
		end)

		-- order 95: the flight, the way back and the road count a tower in the same cells
		it("flees from an enemy tower only in a cell that it covers, never from one that reaches our base", function()
			local alliesam, STATICS = world.ai.alliesam, world.ai.enemyam.STATICS
			local tower = cell(4, 3) -- 896, 640
			local function flees(x, z, health)
				world.units[20].x, world.units[20].z, world.units[20].health = x, z, health
				builderstm:flee(world.frame)
				return alliesam:Fled(20)
			end
			energyFine()
			builder:OwnerBuilt()
			STATICS[801] = { UNIT = world.DEFS[ids.armllt], POS = { x = 1000, z = 640 } }
			assert.is_false(flees(700, 640, 50)) -- 300 from it, its cell not covered
			world.threat[tower] = 85
			assert.is_true(flees(896, 640, 50))
			assert.is_true(flees(896, 640, 100)) -- whole, still under it
			assert.is_false(flees(384, 384, 100))
			local baseX, baseZ = buildingstm:BaseCentre()
			STATICS[801].UNIT = { category = "turret", metalCost = 5000, RANGE = { G = 4650 } } -- a long cannon
			world.threat[world.grid:RawPosToIndex(baseX, baseZ)] = 5000
			assert.is_false(flees(896, 640, 50)) -- nowhere to go from it
			SgoTeam.fled(world, 20, true)
			assert.is_false(flees(baseX, baseZ, 100)) -- one in flight is back
		end)

		it("comes back only from where it stands safe, SAFE_ENTER times the enemy there too (order 95)", function()
			local alliesam, LIST = world.ai.alliesam, world.ai.enemyam.LIST
			local WAR, ALL = world.DEFS[ids.armwar], world.ai.alliesam.ALL
			energyFine()
			builder:OwnerBuilt()
			world.units[20].x, world.units[20].z, world.units[20].health = 384, 384, 100
			SgoTeam.fled(world, 20, true)
			LIST[1] = { UNIT = WAR, x = 384, z = 384 }
			SgoTeam.place(world, 801, "armwar", 1, 384, 384)
			ALL[#ALL + 1] = { id = 801, team = SgoTeam.TEAM, UNIT = WAR, finished = true }
			builderstm:flee(world.frame)
			assert.is_true(alliesam:Fled(20)) -- 1: it does not flee, it is not back
			SgoTeam.place(world, 802, "armpw", 1, 384, 384)
			ALL[#ALL + 1] = { id = 802, team = SgoTeam.TEAM, UNIT = world.DEFS[ids.armpw], finished = true }
			builderstm:flee(world.frame)
			assert.is_false(alliesam:Fled(20)) -- 324 over 270: 1.2
		end)

		-- the round trip: hit under a tower, home, healed, back, and the next job is not there
		it("is not sent again under the tower it fled from, and does not flee again (order 95)", function()
			local alliesam = world.ai.alliesam
			energyFine()
			spotsTaken()
			buildingstm:Release(-3, 105)
			local under = world.grid:RawPosToIndex(1000, 700)
			world.ai.enemyam.STATICS[801] = { UNIT = world.DEFS[ids.armllt], POS = { x = 1000, z = 750 } }
			world.threat[under] = 85
			builder:OwnerBuilt()
			world.units[20].x, world.units[20].z, world.units[20].health = 1000, 650, 100 -- whole too
			builderstm:flee(world.frame)
			assert.is_true(alliesam:Fled(20))
			world.units[20].x, world.units[20].z, world.units[20].health = 384, 384, 100
			for _ = 1, 4 do
				world.frame = world.frame + 60
				builderstm:Update()
				assert.is_false(alliesam:Fled(20))
				assert.are_not.equal(1000, builder.x)
			end
		end)

		it("says in the line bflee what fires where it leaves, and how far it goes (order 95)", function()
			world.env.DebugGM.BLACKBOX = true
			energyFine()
			builder:OwnerBuilt()
			world.units[20].x, world.units[20].z, world.units[20].health = 900, 600, 15
			SgoTeam.place(world, 500, "armnanotc", 1, 900, 400)
			local baseX, baseZ = buildingstm:BaseCentre()
			local home = math.floor(math.sqrt((900 - baseX) ^ 2 + (600 - baseZ) ^ 2))
			local static, mobile = 0, 0
			world.ai.enemyam.ThreatParts = function()
				return static, mobile
			end
			local function leaves() -- the end of its line when it leaves
				local first = #world.echoes + 1
				builderstm:leave(builder, 0.15, world.frame)
				for n = first, #world.echoes do
					local tail = world.echoes[n]:match(" bflee unit=20 .*event=leave .*(danger=.*)$")
					if tail then
						return tail
					end
				end
			end
			assert.equal("danger=none far=200", leaves())
			mobile = 10
			assert.equal("danger=mobile far=200", leaves())
			static, world.units[500] = 10, nil
			assert.equal("danger=tower far=" .. home, leaves())
		end)

		it("does not flee when its behaviour is made again on a card still in flight (the AI started again)", function()
			world.ai.alliesam:SetFled(SgoTeam.TEAM, 20, ids.armck, 1500, 1500, 0)
			assert.is_true(world.ai.alliesam:Fled(20))
			SgoTeam.behaviour(world, 20)
			assert.is_false(world.ai.alliesam:Fled(20))
		end)

		-- order 95: whatever its health
		it("flee with ours under the enemy, 0, 0.5, not 1, 2, at any health; not with no enemy", function()
			builder:OwnerBuilt()
			local GOT = {}
			for _, ratio in ipairs({ 0, 0.5, 1, 2 }) do
				world.ai.controlam.RatioAt = function()
					return ratio
				end
				for _, health in ipairs({ 1, 0.6, 0.4, 0.1 }) do
					GOT[#GOT + 1] = builderstm:fleesAt(builder, 384, 384, health) and 1 or 0
				end
			end
			assert.same({ 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0 }, GOT)
			world.ai.controlam.RatioAt = function()
				return nil
			end
			local flees, ratio = builderstm:fleesAt(builder, 384, 384, 0.1)
			assert.same({ false, nil }, { flees, ratio })
		end)

		it("flee whole before the hits: from an enemy 2 seconds from its range, not farther (order 95)", function()
			local LIST = world.ai.enemyam.LIST
			local reach = (325 + 45 * 2) * 1.2 -- armwar: its range, its speed, and what fades past it
			builder:OwnerBuilt()
			world.units[20].x, world.units[20].z = 900, 600
			LIST[1] = { UNIT = world.DEFS[ids.armwar], x = 900 + reach + 2, z = 600 }
			builderstm:flee(world.frame)
			assert.is_false(world.ai.alliesam:Fled(20))
			LIST[1].x = 900 + reach - 2
			builderstm:flee(world.frame)
			assert.is_true(world.ai.alliesam:Fled(20))
		end)

		it("do not flee within FLEE_HOME, 500, of the middle of the base; the commander does (order 95)", function()
			local alliesam = world.ai.alliesam
			buildingstm.BaseCentre = function()
				return 300, 600
			end
			builder:OwnerBuilt()
			commander:OwnerBuilt()
			world.units[10].x, world.units[10].z = 300, 600
			world.units[20].x, world.units[20].z = 300 + 499, 600
			for n = 1, 11 do
				world.ai.enemyam.LIST[n] = { UNIT = world.DEFS[ids.armwar], x = 550, z = 600 }
			end
			builderstm:flee(world.frame)
			assert.same({ false, true }, { alliesam:Fled(20), alliesam:Fled(10) })
			world.units[20].x = 300 + 501
			builderstm:flee(world.frame)
			assert.is_true(alliesam:Fled(20))
		end)

		it("take no job of the base, and help nobody, where they would flee (order 95)", function()
			local x, z = world.units[20].x, world.units[20].z
			local FIELDS = world.ai.armygm.UNITS.armsolar
			local flees = true
			builderstm.fleesAt = function(_, unit, _, _, health)
				assert.same({ builder, 1 }, { unit, health })
				return flees
			end
			eco20()
			local before = buildingstm:Count()
			assert.is_false(builderstm:tryPlace(builder, "solar", ids.armsolar))
			assert.is_false(builderstm:mayHelp(builder, x, z, 384, 384, FIELDS))
			assert.same({ before, nil, 0 }, { buildingstm:Count(), builder.key, #world.orders })
			local _, pending = buildingstm:CountOf(ids.armsolar)
			assert.equal(0, pending) -- the place is free again
			flees = false
			assert.is_true(builderstm:mayHelp(builder, x, z, 384, 384, FIELDS))
			assert.is_true(builderstm:tryPlace(builder, "solar", ids.armsolar))
		end)

		it("go to build by the road with no threat when the shortest one crosses a threat (order 31)", function()
			world.threat[cell(2, 2)] = 10
			world.costPaths["128 128"] = { 128, 640 }
			builder:Build("mex", -1, ids.armmex, 128, 128)
			assert.same({ CMD.MOVE, 128, 640 }, { orderOf(20, 1) })
			assert.same({ -ids.armmex, 128, 128 }, { orderOf(20, 2) })
			world.threat = {}
			builder:Build("mex", -1, ids.armmex, 128, 128)
			assert.same({ -ids.armmex, 128, 128 }, { orderOf(20, 1) })
		end)

		it("flee to the closest nano turret finished where no enemy is stronger (order 95)", function()
			local LIST = world.ai.enemyam.LIST
			local function shelter()
				local CARD = builderstm:shelter(builder, 900, 600, 600)
				return CARD and CARD.id
			end
			assert.is_nil(shelter())
			SgoTeam.place(world, 500, "armnanotc", 1, 900, 400)
			SgoTeam.place(world, 501, "armnanotc", 1, 600, 600)
			assert.equal(500, shelter())
			world.units[500].beingBuilt = true
			assert.equal(501, shelter())
			world.units[500].beingBuilt = nil
			LIST[1] = { UNIT = { metalCost = 100, mtype = "bot", RANGE = { G = 200 } }, x = 1000, z = 400 }
			assert.equal(501, shelter()) -- the first under fire
			LIST[1].x = 750
			LIST[1].z = 500
			assert.is_nil(shelter()) -- both
			LIST[1] = nil
			world.unreachable["900 400"], world.unreachable["600 600"] = true, true
			assert.is_nil(shelter())
		end)

		describe("on the way to an extractor (order 95)", function()
			local LIST ---@type table[]

			before_each(function()
				world.env.DebugGM.BLACKBOX = true
				LIST = world.ai.enemyam.LIST
				energyFine()
				spotsTaken()
				buildingstm:Release(-3, 105)
				builder:OwnerBuilt()
				world.units[20].x, world.units[20].z = 384, 384 -- far from the spot 3, at 1000, 700
				builderstm:release(builder)
				local key, x, z = buildingstm:TakeSpot(3, ids.armmex, 20)
				builder:Build("mex", key, ids.armmex, x, z)
				world.frame = world.frame + 60
				world.orders = {}
			end)

			local function flee()
				builderstm:flee(world.frame)
				return builder.job
			end

			it("leave it once the enemies there are more: the place free, the old order gone", function()
				local assigned = 0
				builderstm.assign = function(_, unit) -- no other job
					assigned = assigned + 1
					unit:Wait()
				end
				assert.equal("mex", flee())
				LIST[1] = { UNIT = world.DEFS[ids.armwar], x = 1000, z = 760 }
				assert.is_nil(flee())
				assert.same({ 1, 0, false }, { assigned, buildingstm.SPOT_STATE[3], world.ai.alliesam:Fled(20) })
				assert.same({ CMD.MOVE, 384, 384 }, { orderOf(20) }) -- it stops where it is
				local count = 0
				for _, line in ipairs(world.echoes) do
					count = count + (line:find("bdrop unit=20 job=mex ratio=0.00", 1, true) and 1 or 0)
				end
				assert.equal(1, count)
				flee()
				assert.same({ 1, 1 }, { assigned, #world.orders }) -- once
			end)

			it("take another job at once, not the same extractor", function()
				LIST[1] = { UNIT = world.DEFS[ids.armwar], x = 1000, z = 760 }
				flee()
				assert.are_not.equal(1000, builder.x)
				local cmdID, x = orderOf(20)
				assert.is_false(cmdID == -ids.armmex and x == 1000)
				assert.is_true(#world.orders > 0)
			end)

			it("leave it for an enemy remembered there, not for one that ours are even with", function()
				local MEMORY = world.ai.enemyam.MEMORY
				local WAR = world.DEFS[ids.armwar]
				MEMORY[802] = { UNIT = WAR, metal = 270, layer = "G", x = 1000, z = 760 }
				SgoTeam.place(world, 803, "armwar", 1, 1000, 760)
				local ALL = world.ai.alliesam.ALL
				ALL[#ALL + 1] = { id = 803, team = SgoTeam.TEAM, UNIT = WAR, finished = true }
				assert.equal("mex", flee()) -- 1: under SAFE_ENTER it would not take it, but it goes on
				world.units[803].x = 200
				flee()
				assert.are_not.equal(1000, builder.x)
			end)

			it("keep it once begun, or if it is of the push", function()
				LIST[1] = { UNIT = world.DEFS[ids.armwar], x = 1000, z = 760 }
				builder.buildingID = 900
				assert.equal("mex", flee())
				builder.buildingID, builder.need = nil, "push"
				assert.equal("mex", flee())
				builder.need, builder.pairPush = "pair", true
				assert.equal("mex", flee())
				builder.need = "pairTower" -- the tower of the push too
				builder.job = "defence"
				assert.equal("defence", flee())
				builder.job, builder.need = "nano", nil -- a job that does not ask
				assert.equal("nano", flee())
			end)
		end)

		-- StaticTM asks at the middle of the cell: from another point the tower would be left and taken at every turn
		it("leave a tower by the middle of its cell, where it was asked, not by its place (order 95)", function()
			local POS = world.grid.CELLS[cell(4, 3)].POS
			energyFine()
			builder:OwnerBuilt()
			world.units[20].x, world.units[20].z = 384, 384
			builderstm:release(builder)
			builder:Build("defence", 1, ids.armllt, POS.x + 40, POS.z)
			world.frame = world.frame + 60
			local asked = 1
			local RatioAt = world.ai.controlam.RatioAt
			world.ai.controlam.RatioAt = function(this, x, z, which, margin, own)
				if x == POS.x and z == POS.z then
					return asked
				elseif x == POS.x + 40 then
					return 0.85
				end
				return RatioAt(this, x, z, which, margin, own)
			end
			local left = 0
			builderstm.assign = function()
				left = left + 1
			end
			builderstm:flee(world.frame)
			assert.equal(0, left)
			asked = 0.9
			builderstm:flee(world.frame)
			assert.equal(1, left)
		end)

		it("in flight go by the road with the least threat, with none without (order 95)", function()
			for i = 1, world.grid.gridArea do
				world.threat[i] = 10
			end
			world.costPaths["128 128"] = { 128, 640 }
			builder:Move(128, 128, "return") -- not in flight: as it was
			assert.same({ CMD.MOVE, 128, 128 }, { orderOf(20, 1) })
			SgoTeam.fled(world, 20, true)
			builder:Move(128, 128, "flee")
			assert.same({ CMD.MOVE, 128, 640 }, { orderOf(20, 1) })
			assert.same({ CMD.MOVE, 128, 128 }, { orderOf(20, 2) })
			SgoTeam.place(world, 500, "armnanotc", 1, 128, 128)
			builder:Guard(500)
			assert.same({ CMD.MOVE, 128, 640 }, { orderOf(20, 1) })
			assert.same({ CMD.GUARD, 500 }, { orderOf(20, 2) })
			world.threat = {}
			builder:Move(128, 128, "flee")
			assert.same({ CMD.MOVE, 128, 128 }, { orderOf(20, 1) })
		end)

		it("keep a builder of the expansion from the intents of the base", function()
			world.flows.energy.income = 450
			needsAt(0)
			spotsTaken()
			builder:OwnerBuilt()
			assert.are_not.equal(-ids.armestor, (orderOf(20)))
			assert.are_not.equal("storage", builder.need)
		end)
	end)

	describe("the events of the building", function()
		before_each(function()
			energyFine()
			commander:OwnerBuilt() -- the extractor on the spot 1
		end)

		it("bind the builder to its building, and the next job comes when it is finished", function()
			buildingstm:TakeSpot(2, ids.armmex, 104) -- no other spot for the commander
			buildingstm:TakeSpot(3, ids.armmex, 105)
			create(500, "armmex", 300, 300, 10)
			assert.are.equal(500, commander.buildingID)
			local orders = #world.orders
			SgoTeam.finished(world, 500)
			-- order 43: no spot nor tower nor section, the commander waits
			assert.are.same({ orders, "commander:wait" }, { #world.orders, commander.need })
			assert.are.same({ 3, 2 }, { buildingstm:Count() })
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
			assert.are.equal(2, #builderstm.LIST) -- 20 and the eco
		end)

		it("end the promise of the place to the alliance: when the building is there, or the builder dies", function()
			local PROMISE, UNIT = world.promises[10], world.units[10]
			assert.are.same({ SgoTeam.TEAM, 300, 300 }, { PROMISE.team, PROMISE.x, PROMISE.z })
			assert.is_true(PROMISE.halfX > 0 and PROMISE.halfZ > 0)
			local seconds = math.sqrt((300 - UNIT.x) ^ 2 + (300 - UNIT.z) ^ 2) / commander.UNIT.speed
			assert.near(world.frame + seconds * 30, PROMISE.arrive, 1e-9) -- when it arrives, in a straight line
			create(500, "armmex", 300, 300, 10)
			assert.is_nil(world.promises[10])
			commander:Build("mex", 2, ids.armmex, 500, 300)
			assert.is_not_nil(world.promises[10])
			commander:OwnerDead()
			assert.is_nil(world.promises[10])
		end)

		it("tell the alliance the tower they go to make: of the defence and of the base, until it is there", function()
			for _, job in ipairs({ "defence", "llt" }) do
				commander:Build(job, 2, ids.armllt, 500, 300)
				assert.equal(ids.armllt, world.promises[10].tower)
			end
			assert.equal(ids.armllt, world.promises[10].defID)
			commander:Build("mex", 2, ids.armmex, 500, 300)
			assert.is_nil(world.promises[10].tower)
			commander:Build("radar", 2, ids.armrad, 500, 300)
			assert.same({ nil, ids.armrad }, { world.promises[10].tower, world.promises[10].defID }) -- what it makes, always
			commander:Build("llt", 2, ids.armllt, 500, 300)
			commander:Bind(500)
			assert.is_nil(world.promises[10])
		end)

		it("write a line bdead of a builder that dies: job, need, role, base, step", function()
			world.env.DebugGM.BLACKBOX = true
			world.frame = 77
			local job, need = commander.job, commander.need
			local x, z = world.units[10].x, world.units[10].z
			local baseX, baseZ = buildingstm:BaseCentre()
			local base = math.sqrt((x - baseX) ^ 2 + (z - baseZ) ^ 2)
			local diagonal = math.sqrt(world.grid.elmoMapSizeX ^ 2 + world.grid.elmoMapSizeZ ^ 2)
			commander:OwnerDead()
			local line = string.format(
				"[SGO bb] 77 %d bdead unit=10 def=armcom job=%s need=%s role=expansion base=%d part=%.3f step=1 fled=no",
				SgoTeam.TEAM,
				job,
				need,
				base,
				base / diagonal
			)
			assert.equal("mex", job)
			assert.same({ line }, world.echoes)
		end)

		it("say in the line bdead that it fled (order 95)", function()
			world.env.DebugGM.BLACKBOX = true
			SgoTeam.fled(world, 10, true)
			commander:OwnerDead()
			assert.truthy(world.echoes[#world.echoes]:find(" bdead unit=10 .* step=1 fled=yes$"))
		end)

		it("of another building of the builder do not bind it", function()
			create(500, "armsolar", 328, 328, 10)
			assert.is_nil(commander.buildingID)
		end)
	end)

	describe("an order", function()
		before_each(function()
			energyFine()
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

		-- order 95, 6c: a refused order never left, the place has no fault
		describe("that the outbox refused", function()
			local key, orders

			before_each(function()
				key = commander.key
				world.refuseOrders = true
				commander:Build("mex", key, ids.armmex, 300, 300)
				commander.need = "mex"
				orders = #world.orders
			end)

			it("is given again once, its place not failed, its job kept, whatever it does meanwhile", function()
				world.refuseOrders = false
				world.units[10].cmd = CMD.MOVE -- the order before
				world.frame = ORDER_GRACE
				builderstm:Update()
				assert.are.equal(orders, #world.orders) -- not before the time of an order
				world.frame = ORDER_GRACE + 1
				builderstm:Update()
				assert.are.equal(orders + 1, #world.orders)
				assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(10) })
				assert.are.same({ "mex", "mex", key }, { commander.job, commander.need, commander.key })
				assert.are.equal(0, builderstm.counts.failed)
				world.units[10].cmd = nil -- taken by the outbox, dropped by the engine: the place failed, as ever
				world.frame = 2 * ORDER_GRACE + 2
				builderstm:Update()
				assert.are.equal(1, builderstm.counts.failed)
				assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
			end)

			it("and refused again: failed, the next job", function()
				world.frame = ORDER_GRACE + 1
				builderstm:Update()
				assert.are.same({ 0, 2, 300 }, { builderstm.counts.failed, commander.refused, commander.x })
				world.refuseOrders = false
				world.frame = 2 * ORDER_GRACE + 2
				builderstm:Update()
				assert.are.equal(1, builderstm.counts.failed)
				assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
			end)
		end)

		-- order 53: the engine puts a RECLAIM of the wreck on the place in front of the build, from afar too
		it("waits while the engine reclaims the wreck on the place; another command or none: failed", function()
			world.units[10].cmd = CMD.RECLAIM
			world.frame = ORDER_GRACE + 1
			builderstm:Update()
			assert.are.same({ "mex", 0 }, { commander.job, builderstm.counts.failed })
			assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(10) })
			world.units[10].cmd = SgoTeam.CMD.GUARD -- another command
			builderstm:Update()
			assert.are.equal(1, builderstm.counts.failed)
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
			world.units[10].cmd = nil -- gone
			world.frame = 2 * ORDER_GRACE + 2
			builderstm:Update()
			assert.are.equal(2, builderstm.counts.failed)
		end)

		it("to a place where a building of another team now stands is dropped on the way, and written", function()
			world.units[10].cmd = -ids.armmex -- on its way to 300, 300
			world.frame = ORDER_GRACE + 1
			SgoTeam.place(world, 600, "armmex", 1, 300, 300, SgoTeam.TEAM + 1)
			builderstm:Update()
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
			assert.are.same({ 1, 0 }, { builderstm.counts.taken, builderstm.counts.failed })
			assert.matches(
				"job=mex .* reason=job mex dropped, the place is taken by=armmex team=ally$",
				world.echoes[1]
			)
		end)

		it("is given time to arrive", function()
			world.frame = ORDER_GRACE
			builderstm:Update()
			assert.are.equal(0, builderstm.counts.failed)
		end)

		-- order 57: a builder with its order there that never gets to the place (56-guarda: it turns on itself)
		describe("stuck", function()
			local function lookAt(frame, dx)
				world.frame = frame
				world.units[10].x = world.units[10].x + (dx or 0)
				builderstm:Update()
			end

			before_each(function()
				world.env.DebugGM.BLACKBOX = true
				world.units[10].cmd = -ids.armmex
			end)

			it("past its arrival, not moved: the place failed, the next job, a line stuck", function()
				lookAt(math.max(commander.arrivalFrame, HELP_RECHECK) + 1)
				assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
				assert.are.same({ 1, 0 }, { builderstm.counts.stuck, builderstm.counts.failed })
				local found = false
				for _, line in ipairs(world.echoes) do
					found = found or line:find("stuck unit=10 def=armcom job=mex place=300,300", 1, true) ~= nil
				end
				assert.is_true(found)
			end)

			it("turning on its place is not moving: less than its footprint", function()
				lookAt(math.max(commander.arrivalFrame, HELP_RECHECK) + 1, 8)
				assert.are.equal(1, builderstm.counts.stuck)
			end)

			it("slow but on its way is not stuck, past its arrival too", function()
				local frame = math.max(commander.arrivalFrame, HELP_RECHECK) + 1
				for k = 0, 3 do
					lookAt(frame + k * HELP_RECHECK, -40)
				end
				assert.are.same({ 0, "mex" }, { builderstm.counts.stuck, commander.job })
			end)

			it("is not stuck before the arrival by the whole road, with its turns", function()
				local straight = commander.arrivalFrame
				world.ai.controlam.SafeRoad = function(controlam)
					local ROAD = controlam.ROAD
					ROAD[1], ROAD[2], ROAD[3], ROAD[4] = 3000, 3000, 300, 300
					return 2
				end
				commander:order(-ids.armmex, commander.BUILD_PARAMS, 300, 300)
				assert.is_true(commander.arrivalFrame > straight + HELP_RECHECK)
				lookAt(math.max(straight, HELP_RECHECK) + 1)
				assert.are.equal(0, builderstm.counts.stuck)
				lookAt(commander.arrivalFrame + 1)
				assert.are.equal(1, builderstm.counts.stuck)
			end)

			it("waits while the engine reclaims a wreck on the place", function()
				world.units[10].cmd = CMD.RECLAIM
				lookAt(math.max(commander.arrivalFrame, HELP_RECHECK) + 1)
				assert.are.same({ 0, "mex" }, { builderstm.counts.stuck, commander.job })
			end)
		end)

		it("of a builder that stopped on its building goes on with it", function()
			create(500, "armmex", 300, 300, 10)
			world.frame = ORDER_GRACE + 1
			builderstm:Update()
			assert.are.same({ CMD.GUARD, 500 }, { orderOf(10) })
			assert.are.equal(-1, commander.key)
			assert.are.same({ "mex", 500 }, { commander.job, commander.buildingID }) -- still its job
			assert.are.equal(1, builderstm.counts.stalled)
		end)
	end)

	describe("an idle builder", function()
		it("gets no job, and is written with the reason", function()
			energyFine()
			commander:OwnerBuilt()
			local orders = #world.orders
			commander:OwnerIdle()
			world.frame = ORDER_GRACE + 1
			commander:OwnerIdle()
			assert.are.equal(orders, #world.orders)
			assert.are.equal(2, builderstm.counts.idle)
			assert.are.equal(1, builderstm.counts.inFlight)
			assert.matches(
				"^%[SGO idle%] builder team=1 unit=10 name=armcom job=mex last=mex 300,300 frame=0 reason=order on its way",
				world.echoes[1]
			)
			assert.matches("reason=job mex stopped$", world.echoes[2])
		end)

		it("on a place that is blocked now says so", function()
			energyFine()
			commander:OwnerBuilt()
			world.frame = ORDER_GRACE + 1
			world.blocked = function()
				return true
			end
			commander:OwnerIdle()
			assert.matches("reason=job mex stopped, the place is blocked cause=terrain fits=true$", world.echoes[1])
		end)

		-- the place of the mex is 300, 300: its footprint is 300 +- 16
		it("on a place that is blocked now says what blocks it", function()
			energyFine()
			commander:OwnerBuilt()
			world.frame = ORDER_GRACE + 1
			world.blocked = function()
				return true
			end
			local function cause()
				world.echoes = {}
				commander:OwnerIdle()
				return world.echoes[1]:match("the place is blocked (.*)$")
			end
			world.badSites["300 300"] = true
			assert.are.equal("cause=terrain fits=false", cause())
			world.units[900] = { name = "armtank", team = SgoTeam.ENEMY_TEAM, x = 310, z = 290 }
			assert.are.equal("cause=mobile by=armtank team=" .. SgoTeam.ENEMY_TEAM, cause())
			world.units[901] = { name = "armllt", team = SgoTeam.ENEMY_TEAM, x = 316, z = 300 }
			assert.are.equal("cause=fixed by=armllt team=enemy", cause())
			world.units[901].team = SgoTeam.TEAM
			assert.are.equal("cause=fixed by=armllt team=ours", cause())
			world.units[901].team = SgoTeam.TEAM + 1 -- another team of the alliance
			assert.are.equal("cause=fixed by=armllt team=ally", cause())
			world.units[900], world.units[901] = nil, nil
			world.features[1] = { name = "smudge", x = 300, z = 300, blocking = false }
			world.features[2] = { name = "armtank_dead", x = 300, z = 284, blocking = true }
			assert.are.equal("cause=fixed by=armtank_dead team=feature", cause())
			world.features[1], world.features[2] = nil, nil
			world.units[902] = { name = "armllt", team = SgoTeam.ENEMY_TEAM, x = 317, z = 300 }
			assert.are.equal("cause=terrain fits=false", cause())
		end)
	end)

	describe("the opening", function()
		local managementtm ---@type table
		local nextID ---@type integer
		local LAB = 600
		-- a contested point of ControlAM: the front, with the spot at 1000, 700 near it
		local POINTS = { { POS = { x = 900, z = 600 }, territory = "contested", threat = 0 } }

		-- the command and the x, z of the last order of a unit, after the move out of a block if there is one
		local function jobOf(unitID)
			local command = orderOf(unitID)
			return orderOf(unitID, command == CMD.MOVE and 2 or 1)
		end

		-- the team in its opening, with the spots or SPOTS, the energy enough and not overflowing, the metal of two extractors
		local function start(spots)
			world = SgoTeam.new(spots or SPOTS)
			world.opening = true
			ids = world.ids
			buildingstm, builderstm = SgoTeam.load(world)
			statictm = world.ai.statictm
			managementtm = world.ai.managementtm
			hasLab()
			world.ai.controlam.Points = function()
				return POINTS
			end
			world.energy = 500
			world.flows.energy.income, world.flows.energy.pull = 100, 120 -- order 52: the energy wanted
			world.flows.metal.income = 6.6
			needsAt(0)
			SgoTeam.place(world, 10, "armcom", cell(2, 2))
			commander = SgoTeam.behaviour(world, 10)
			nextID = 500
		end

		-- the building of the last order of the builder, started and finished: its unit ID
		local function done(builderID, unitID)
			local cmdID, x, z = jobOf(builderID)
			if not unitID then
				nextID = nextID + 1
				unitID = nextID
			end
			create(unitID, world.DEFS[-cmdID].name, x, z, builderID)
			SgoTeam.finished(world, unitID)
			return unitID
		end

		-- HELP_RECHECK frames later: the builders that help look at their jobs again
		local function recheck()
			needsAt(world.frame + HELP_RECHECK + 1)
			builderstm:Update()
		end

		-- a builder of the lab out
		local function out(unitID)
			SgoTeam.place(world, unitID, "armck", cell(2, 3)).beingBuilt = true
			local behaviour = SgoTeam.behaviour(world, unitID)
			world.units[unitID].beingBuilt = nil
			behaviour:OwnerBuilt()
			return behaviour
		end

		-- the start: two extractors, two solars, the lab, the radar of the base, then the lab helped; the spot
		-- left is of another builder, that lets it go at the end if free
		local function throughStart(free)
			buildingstm:TakeSpot(3, ids.armmex, 103)
			commander:OwnerBuilt()
			for _ = 1, 4 do
				done(10)
			end
			done(10, LAB)
			world.flows.energy.pull = 50
			needsAt(30) -- the income of energy is over what is asked: no more is wanted
			done(10)
			if free then
				buildingstm:Release(-3, 103)
			end
		end

		-- after the first builder 21 is out: the nano by it, the tower of the base by the commander; the unit ID of
		-- the tower
		local function throughBase()
			done(21)
			return done(10)
		end

		it("starts with the extractors a short walk away, two energy buildings and the lab", function()
			start()
			commander:OwnerBuilt()
			assert.are.same({ -ids.armmex, 300, 300 }, { jobOf(10) })
			assert.are.equal("startMex", commander.need)
			done(10)
			assert.are.same({ -ids.armmex, 500, 300 }, { jobOf(10) })
			done(10) -- the spot at 1000, 700 is more than MEX_WALK away
			assert.are.same({ -ids.armsolar }, { (jobOf(10)) })
			assert.are.equal("startEnergy", commander.need)
			done(10)
			assert.are.same({ -ids.armsolar }, { (jobOf(10)) })
			done(10)
			assert.are.same({ -ids.armlab }, { (jobOf(10)) })
			assert.are.equal("lab", commander.need)
		end)

		-- order 95: the weights keep the order of the start: a third extractor a short walk away is before the energy
		it("takes a third extractor before the energy, if it is a short walk away", function()
			start({ SPOTS[1], SPOTS[2], { x = 700, y = 10, z = 300 } })
			commander:OwnerBuilt()
			local JOBS = {}
			for n = 1, 6 do
				JOBS[n] = commander.need
				done(10)
			end
			assert.are.same({ "startMex", "startMex", "startMex", "startEnergy", "startEnergy", "lab" }, JOBS)
		end)

		it("without an extractor in reach makes the two energy buildings and the lab", function()
			start({})
			commander:OwnerBuilt()
			local JOBS = {}
			for n = 1, 3 do
				JOBS[n] = commander.need
				done(10)
			end
			assert.are.same({ "startEnergy", "startEnergy", "lab" }, JOBS)
		end)

		it("makes the radar after the lab, energy while it is wanted, then helps the lab: no tower", function()
			start()
			buildingstm:TakeSpot(3, ids.armmex, 103) -- no spot for the commander
			commander:OwnerBuilt()
			for _ = 1, 4 do
				done(10)
			end
			done(10, LAB)
			assert.are.same({ -ids.armrad, "baseRadar" }, { (jobOf(10)), commander.need })
			done(10)
			assert.are.same({ -ids.armsolar }, { (jobOf(10)) })
			assert.are.equal("energyShort", commander.need)
			world.flows.energy.pull = 50
			needsAt(30)
			done(10)
			assert.are.same({ CMD.GUARD, LAB }, { jobOf(10) })
			assert.are.equal("assistLab", commander.need)
			assert.are.same({ 0, 1 }, { (buildingstm:CountOf(ids.armllt)), (buildingstm:CountOf(ids.armrad)) })
		end)

		-- order 52: the two energy buildings before the lab always; after it the rule of the energy
		it("with the storage full makes no energy after the lab and the radar: it helps the lab", function()
			start()
			buildingstm:TakeSpot(3, ids.armmex, 103)
			world.energy = 990
			needsAt(20 * 30) -- the short average of EconomyTM has only the high reading
			commander:OwnerBuilt()
			done(10)
			done(10)
			assert.are.same({ -ids.armsolar, "startEnergy" }, { (jobOf(10)), commander.need })
			done(10)
			assert.are.same({ -ids.armsolar }, { (jobOf(10)) })
			done(10)
			done(10, LAB)
			assert.are.equal("baseRadar", commander.need)
			done(10)
			assert.are.same({ CMD.GUARD, LAB }, { jobOf(10) })
			assert.are.equal("assistLab", commander.need)
		end)

		it("the first builder makes the nano with the commander, that then makes the tower of the base", function()
			start()
			throughStart()
			local first = out(21)
			assert.are.same({ -ids.armnanotc }, { (jobOf(21)) })
			assert.are.equal("nano", first.need)
			recheck()
			assert.are.same({ CMD.GUARD, 21 }, { jobOf(10) }) -- it helps the builder that goes to the nano
			assert.are.equal("assistNano", commander.need)
			done(21)
			assert.are.same({ -ids.armllt, "llt" }, { (jobOf(10)), commander.need })
			assert.is_false(managementtm:OpeningOver())
			done(10)
			assert.is_true(managementtm:OpeningOver())
			assert.is_false(commander.opening) -- the utility: it expands
		end)

		it("has the commander make energy by the rule, while the first builder goes to the nano", function()
			start()
			throughStart()
			world.energy, world.flows.energy.pull = 100, 120 -- the rule of the energy (order 52)
			needsAt(20 * 30) -- the short average of EconomyTM has only the low reading
			out(21)
			builderstm:Update() -- it helped the lab
			assert.are.same({ -ids.armsolar }, { (jobOf(10)) })
			assert.are.equal("energyShort", commander.need)
		end)

		-- order 95 (pandaro): the commander to the extractors after the lab and the radar; the base is of the builders
		it("has the commander make the radar once the lab is finished, with no nano, then the extractors", function()
			start()
			commander:OwnerBuilt()
			for _ = 1, 4 do
				done(10)
			end
			world.env.DebugGM.BLACKBOX = true
			done(10, LAB) -- the energy is wanted, but it is not missing
			assert.are.same({ -ids.armrad, "baseRadar" }, { (jobOf(10)), commander.need })
			assert.matches("radar who=opening:commander kind=base unit=10 ", world.echoes[#world.echoes])
			done(10)
			assert.are.same({ -ids.armmex, 1000, 700 }, { jobOf(10) })
			assert.are.equal("expand", commander.need)
			local first, second = out(21), out(22)
			assert.are.same({ "nano", "energyShort" }, { first.need, second.need })
			done(21)
			assert.are.equal("llt", first.need)
			assert.are.equal("expand", commander.need)
		end)

		it("has the commander go to the extractors if the radar has no place: not a factor of the opening", function()
			start()
			local tryPlace = builderstm.tryPlace
			builderstm.tryPlace = function(self, who, kind, ...)
				return kind ~= "radar" and tryPlace(self, who, kind, ...)
			end
			commander:OwnerBuilt()
			for _ = 1, 4 do
				done(10)
			end
			done(10, LAB)
			assert.are.equal("expand", commander.need)
			assert.are.same({}, managementtm.OPENING.NO_PLACE)
			out(21)
			done(21) -- the nano
			assert.is_false(managementtm:OpeningOver())
			done(21) -- the tower
			assert.is_true(managementtm:OpeningOver())
			assert.are.equal(0, buildingstm:CountOf(ids.armrad))
		end)

		it("has the commander make the energy that is missing before the extractors", function()
			start()
			commander:OwnerBuilt()
			for _ = 1, 4 do
				done(10)
			end
			world.flows.energy.income = 30
			needsAt(20 * 30)
			done(10, LAB)
			assert.are.same({ -ids.armsolar, "energyStall" }, { (jobOf(10)), commander.need })
			world.flows.energy.income = 40
			needsAt(40 * 30)
			done(10)
			assert.are.equal("baseRadar", commander.need)
		end)

		it("over while the commander builds an extractor leaves it to finish it", function()
			start()
			throughStart(true)
			builderstm:Ready(commander)
			assert.are.equal("expand", commander.need)
			create(700, "armmex", 1000, 700, 10)
			for unitID, name in pairs({ [701] = "armnanotc", [702] = "armllt" }) do
				create(unitID, name, 600, 500)
				SgoTeam.finished(world, unitID)
			end
			assert.is_true(managementtm:OpeningOver())
			assert.are.same({ "mex", 700 }, { commander.job, commander.buildingID })
		end)

		it("has every builder take a job, however many: one nano turret, by the next one if the first died", function()
			start()
			throughStart(true)
			local first, second = out(21), out(22) -- in the same frame
			assert.are.same({ "nano", "expand" }, { first.need, second.need })
			first:OwnerDead()
			SgoTeam.dead(world, 21) -- before the nano is started
			local third, fourth = out(23), out(24)
			assert.are.same({ "nano", "assistNano" }, { third.need, fourth.need }) -- no spot left
		end)

		it("has the first builder expand before the nano with little metal, if there is a spot", function()
			start()
			world.flows.metal.income = 4
			throughStart(true)
			local first, second = out(21), out(22)
			assert.are.same({ "expand", "nano" }, { first.need, second.need })
		end)

		it("has a nano turret left under way finished before a builder expands", function()
			start()
			throughStart(true)
			local first = out(21)
			local cmdID, x, z = jobOf(21)
			create(700, world.DEFS[-cmdID].name, x, z, 21)
			first:OwnerDead()
			SgoTeam.dead(world, 21)
			assert.are.equal("assistNano", out(22).need)
			assert.are.equal("expand", out(23).need) -- somebody is on it
		end)

		it("has a builder far from the base expand, and make the jobs of the base only without a spot", function()
			start()
			throughStart(true)
			builderstm.FarFromBase = function(_, other)
				return not other.isCommander
			end
			assert.are.same({ "expand", "nano" }, { out(21).need, out(22).need })
		end)

		it("makes the tower without a place for the nano turret", function()
			start()
			throughStart(true)
			builderstm.tryBuildpower = function()
				return false
			end
			local first = out(21)
			assert.are.equal("expand", first.need)
			done(21)
			assert.are.equal("llt", first.need)
		end)

		-- order 95, after the close: a factor without a place does not keep the opening open
		it("is not over without a place for the lab: the economy, and the lab once there is one (D95-45)", function()
			start({})
			local tryPlace, room = builderstm.tryPlace, false
			builderstm.tryPlace = function(self, who, kind, ...)
				return (room or kind ~= "lab") and tryPlace(self, who, kind, ...)
			end
			commander:OwnerBuilt()
			done(10)
			done(10) -- the two energy buildings: then the lab, refused
			local first = world.frame
			world.energy = 0 -- the energy is wanted
			for second = 20, 100, 20 do
				needsAt(first + second * 30)
				assert.is_false(managementtm:OpeningOver())
				done(10)
				assert.are.same({ -ids.armsolar, "energy" }, { (jobOf(10)), commander.need })
			end
			room = true
			done(10)
			assert.are.same({ -ids.armlab, "lab" }, { (jobOf(10)), commander.need })
		end)

		-- order 95: the opening goes by its factors
		it("goes on when the nano dies while it is built: the first builder makes it again", function()
			start()
			throughStart()
			out(21)
			local cmdID, x, z = jobOf(21)
			create(700, world.DEFS[-cmdID].name, x, z, 21) -- started, nobody helps it: it decays
			assert.is_false(managementtm:OpeningOver())
			SgoTeam.dead(world, 700)
			assert.is_false(managementtm:OpeningOver())
			assert.are.same({ -ids.armnanotc }, { (jobOf(21)) })
			throughBase()
			assert.is_true(managementtm:OpeningOver())
		end)

		it("goes on when the lab is lost: the commander makes it again, a builder without the commander", function()
			start()
			armckLabs()
			throughStart()
			SgoTeam.dead(world, LAB)
			assert.is_false(managementtm:OpeningOver())
			assert.are.same({ -ids.armlab, "lab" }, { (jobOf(10)), commander.need })
			local other = done(10)
			local first = out(21)
			commander:OwnerDead()
			SgoTeam.dead(world, 10)
			SgoTeam.dead(world, other)
			done(21) -- the nano, that it was making
			assert.are.same({ -ids.armlab, "lab" }, { (jobOf(21)), first.need })
		end)

		it("goes on when the tower is lost before the nano: it is made again", function()
			start()
			throughStart()
			out(21)
			create(650, "armllt", 600, 500)
			SgoTeam.finished(world, 650)
			SgoTeam.dead(world, 650)
			done(21) -- the nano
			assert.is_false(managementtm:OpeningOver())
			assert.are.same({ -ids.armllt, "llt" }, { (jobOf(10)), commander.need })
			done(10)
			assert.is_true(managementtm:OpeningOver())
		end)

		it("has the commander make energy with its income under 40, but while the metal stalls", function()
			start()
			throughStart()
			out(21)
			world.flows.energy.income, world.flows.energy.pull = 30, 10
			world.metal, world.flows.metal.income, world.flows.metal.expense = 5, 4, 10
			needsAt(20 * 30)
			assert.equal("metal", managementtm:OpeningPause())
			assert.equal("assistNano", commander.need)
			world.metal = 500
			needsAt(40 * 30)
			assert.is_nil(managementtm:OpeningPause())
			assert.are.same({ -ids.armsolar, "energyStall" }, { (jobOf(10)), commander.need })
		end)

		it("goes on when the builder of the nano dies but the nano is finished", function()
			start()
			throughStart()
			local first = out(21)
			local cmdID, x, z = jobOf(21)
			create(700, world.DEFS[-cmdID].name, x, z, 21)
			first:OwnerDead()
			SgoTeam.dead(world, 21) -- the commander helped: the nano is finished
			assert.is_false(managementtm:OpeningOver())
			SgoTeam.finished(world, 700)
			assert.is_false(managementtm.OPENING.MISSING.nano)
			assert.is_false(managementtm:OpeningOver()) -- the tower of the base is still to come
			assert.are.same({ -ids.armllt }, { (jobOf(10)) })
		end)

		-- order 75 (pandaro): in the opening, while metal or energy stalls, the lab waits; order 83: the commander makes
		-- energy only while the energy stalls
		it("has the commander not make energy while the metal stalls, with a line openpause", function()
			start()
			throughStart()
			out(21)
			world.env.DebugGM.BLACKBOX = true
			local function bb(text) -- the lines of the black box with text
				local count = 0
				for _, line in ipairs(world.echoes) do
					count = count + (line:find("[SGO bb]", 1, true) and line:find(text, 1, true) and 1 or 0)
				end
				return count
			end
			world.metal, world.flows.metal.income, world.flows.metal.expense = 5, 4, 10 -- 6 a second over: 2 s
			needsAt(20 * 30) -- the short average of EconomyTM has only these readings
			assert.equal("metal", managementtm:OpeningPause())
			done(21) -- the nano: the commander goes to the tower, not to energy
			assert.are_not.equal("energyStall", commander.need)
			assert.are_not.equal(-ids.armsolar, (jobOf(10)))
			assert.equal(1, bb("openpause event=pause res=metal level=5 expense=10.0 income=4.0"))
			world.metal = 500 -- enough for the turn
			needsAt(40 * 30)
			assert.is_nil(managementtm:OpeningPause())
			assert.equal(1, bb("openpause event=resume res=metal"))
		end)

		it("has the commander make energy while the energy stalls (order 83)", function()
			start()
			throughStart()
			out(21)
			world.energy, world.flows.energy.income, world.flows.energy.expense = 5, 4, 10
			needsAt(20 * 30)
			assert.equal("energy", managementtm:OpeningPause())
			done(21)
			assert.are.same({ -ids.armsolar, "energyStall" }, { (jobOf(10)), commander.need })
		end)

		it("has the second builder expand: the next extractor, as nextMex gives it (order 40)", function()
			start()
			throughStart(true)
			out(21)
			local second = out(22)
			assert.are.same({ -ids.armmex }, { (jobOf(22)) })
			assert.are.equal("expand", second.need)
		end)

		it("is over with the nano and the tower: every builder takes the intents of the utility", function()
			start()
			throughStart()
			out(21)
			throughBase()
			assert.is_true(managementtm:OpeningOver())
			assert.are.equal(0, select(2, managementtm:OpeningJobs(commander)))
			assert.is_false(commander.opening)
		end)

		-- S8 (pandaro): the lab lost is of a builder, if one can make it; else of the commander, that goes back to the start
		describe("over, the lab lost,", function()
			local first ---@type table the builder 21
			before_each(function()
				start()
				armckLabs()
				throughStart()
			end)

			local function lost(nanos) -- the lab dies, the nano turrets too without nanos; a turn after
				first = out(21)
				throughBase()
				assert.is_true(managementtm:OpeningOver())
				world.ai.labstm.T1Again = nil -- the one of LabsTM
				for unitID, unit in pairs(world.units) do
					if unitID == LAB or unit.name == "armnanotc" and not nanos then
						SgoTeam.dead(world, unitID)
					end
				end
				needsAt(world.frame + 60)
			end

			it("is made again by the builder that helps, where the nano turret reaches it", function()
				lost(true)
				assert.is_true(managementtm:OpeningOver())
				assert.are.same({ "lab", ids.armlab, "t1lab" }, { first.job, first.defID, first.need })
				local _, x, z = jobOf(21)
				assert.is_true(world.ai.alliesam:NanoDistance(SgoTeam.TEAM, x, z) <= 400)
				assert.are_not.equal("lab", commander.job)
			end)

			it("is made by a builder with a building of its own only when that is done", function()
				first = out(21)
				throughBase()
				first:Clear()
				first.job, first.buildingID = "mex", 999
				world.ai.labstm.T1Again = nil
				SgoTeam.dead(world, LAB)
				needsAt(world.frame + 60)
				assert.is_true(managementtm:OpeningOver())
				assert.are.equal("mex", first.job)
				builderstm:Ready(first)
				assert.are.equal("t1lab", first.need)
			end)

			it("without a nano turret opens the opening again: the commander makes it, not the builder", function()
				lost(false)
				assert.is_false(managementtm:OpeningOver())
				assert.are_not.equal("lab", first.job)
				builderstm:Ready(commander)
				assert.are.same({ -ids.armlab, "lab" }, { (jobOf(10)), commander.need })
				done(10)
				needsAt(world.frame + 60)
				assert.is_true(managementtm:OpeningOver()) -- the lab is there, not the nano turret
			end)
		end)

		it("open again takes who follows and the point of the commander, and leaves the posts as they are", function()
			start()
			armckLabs()
			throughStart()
			local first = out(21)
			local tower = throughBase()
			assert.is_true(managementtm:OpeningOver())
			first.post, first.job, first.leaderID, first.waiting = "eco", "follow", 10, false
			world.ai.signalsam:CommanderAt(SgoTeam.TEAM, 384, 384)
			for unitID, unit in pairs(world.units) do
				if unitID == tower or unitID == LAB or unit.name == "armnanotc" then
					SgoTeam.dead(world, unitID)
				end
			end
			world.ai.labstm.T1Again = nil -- the one of LabsTM: no lab at all
			needsAt(world.frame + 60)
			assert.is_false(managementtm:OpeningOver())
			assert.are.same({ true, "eco" }, { first.opening, first.post })
			assert.is_nil(first.leaderID)
			commander:Turn(world.frame)
			assert.is_nil(world.ai.signalsam.COMMANDER_X[SgoTeam.TEAM])
		end)

		it("open again, a builder of level 2 has a post; over when the last that can play it dies", function()
			start()
			throughStart()
			local first = out(21)
			local tower = throughBase()
			commander:OwnerDead()
			SgoTeam.dead(world, 10)
			for unitID, unit in pairs(world.units) do
				if unitID == tower or unitID == LAB or unit.name == "armnanotc" then
					SgoTeam.dead(world, unitID)
				end
			end
			world.ai.labstm.T1Again = nil -- the one of LabsTM: no lab at all
			needsAt(world.frame + 60)
			assert.is_false(managementtm:OpeningOver())
			SgoTeam.place(world, 40, "armack", cell(2, 2))
			local advanced = SgoTeam.behaviour(world, 40)
			advanced:OwnerBuilt()
			assert.are.equal("mex", advanced.post) -- at once: it does not play the opening
			local second = out(22)
			assert.is_nil(second.post) -- of level 1: not while it is open
			for unitID, dying in pairs({ [21] = first, [22] = second }) do
				dying:OwnerDead()
				SgoTeam.dead(world, unitID)
			end
			needsAt(world.frame + 60)
			assert.is_true(managementtm:OpeningOver())
		end)

		it("open again, the post of a builder of level 2 dead or fled is taken, of level 1 not (order 95)", function()
			start()
			throughStart()
			local first = out(21)
			throughBase()
			local ADVANCED = {}
			for unitID = 40, 43 do
				SgoTeam.place(world, unitID, "armack", cell(2, 2))
				ADVANCED[unitID] = SgoTeam.behaviour(world, unitID)
				ADVANCED[unitID]:OwnerBuilt()
			end
			assert.are.same({ "mex", "eco", "mex" }, { ADVANCED[40].post, ADVANCED[41].post, ADVANCED[43].post })
			managementtm.OpeningOver = function()
				return false
			end
			local post = first.post
			assert.is_not_nil(post)
			SgoTeam.fled(world, 21, true)
			SgoTeam.fled(world, 41, true)
			builderstm:posts(nil)
			assert.are.same({ post, nil }, { first.post, ADVANCED[41].post })
			SgoTeam.fled(world, 41, false)
			builderstm:posts(nil)
			assert.are.equal("eco", ADVANCED[41].post)
		end)

		it("is followed by the commander taking the closest spot where the team may work (order 43)", function()
			start()
			world.ai.tactictm.MayWork = function(_, x)
				return x < 768 -- not the spot at 1000, 700
			end
			throughStart()
			out(21)
			throughBase()
			assert.is_true(managementtm:OpeningOver())
			assert.are_not.equal(-ids.armmex, (jobOf(10)))
			world.ai.tactictm.MayWork = nil -- of the class again: everywhere, with no areas
			local state = buildingstm.SPOT_STATE[3] -- the spot may have gone to the builder
			if state < 0 then
				buildingstm:Release(-3, -state)
			end
			builderstm:Ready(commander)
			assert.are.same({ -ids.armmex, 1000, 700 }, { jobOf(10) })
			assert.are.equal("expansion", commander.need)
		end)
	end)

	describe("the nano turrets of the energy", function()
		local BUILDPOWER = { job = "buildpower", pending = 2 }

		-- the places of the cell i: the extra ones of the nano turret, not dropped
		local function nanoPlaces(i)
			local CELL, list = buildingstm.OPEN:Get(i), {}
			for n = CELL.base + 1, #CELL.STATE do
				if CELL.EXTRAS[3 * (n - CELL.base)] == ids.armnanotc and not CELL.DROPPED[n] then
					list[#list + 1] = n
				end
			end
			return CELL, list
		end

		it("are built on the place kept in a cell of the energy, before a cell of nano turrets", function()
			buildingstm:open(cell(2, 2), "solar", ids.armsolar)
			builder.ready = true
			assert.is_true(builderstm:tryBuildpower(builder, BUILDPOWER))
			assert.are.same({ -ids.armnanotc, 456, 376 }, { orderOf(20) }) -- off the spots at 300, 300 and 500, 300
		end)

		it("in a full cell that none reaches, reclaim a panel and are built on its place", function()
			buildingstm:open(cell(2, 2), "solar", ids.armsolar)
			buildingstm:open(cell(3, 2), "solar", ids.armsolar) -- reached by the nano turret of 2, 2: no place
			local FIRST, KEPT = nanoPlaces(cell(2, 2))
			for _, n in ipairs(KEPT) do
				FIRST.DROPPED[n] = true
			end
			local n = buildingstm:keepPlace(FIRST, 296, 456, ids.armnanotc) -- one that does not reach 3, 2
			FIRST.STATE[n] = -999 -- and another builder goes to make it
			local CELL = buildingstm.OPEN:Get(cell(3, 2))
			for k = 1, CELL.base do
				create(500 + k, "armsolar", CELL.PLACES[2 * k - 1], CELL.PLACES[2 * k], 99)
				SgoTeam.finished(world, 500 + k)
			end
			builder.ready = true
			assert.is_true(builderstm:tryBuildpower(builder, BUILDPOWER))
			local cmdID, panel = orderOf(20)
			assert.are.same({ CMD.RECLAIM, "reclaim" }, { cmdID, builder.job })
			assert.matches(
				"^%[SGO reclaim%] team=1 frame=0 cell=8 room=reclaim why=covered when laid out",
				world.echoes[#world.echoes]
			)
			local x, z = world.units[panel].x, world.units[panel].z
			SgoTeam.dead(world, panel)
			assert.are.same({ -ids.armnanotc, x, z }, { orderOf(20) })
			assert.are.equal("buildpower", builder.need)
		end)
	end)

	-- order 58 (pandaro): the lab first, where the nano turret reaches it; then the cells of the energy, at most half of
	-- every square of 2 x 2 cells; else none
	describe("the nano turrets of the lab", function()
		local BUILDPOWER = { job = "buildpower", pending = 2 }
		local REACH = 400 -- the buildDistance of armnanotc

		-- a lab of name in a cell of its own, finished: its x, z
		local function labOf(unitID, name)
			local _, x, z = world.ai.placementtm:Place("lab", ids[name], 90 + unitID % 10, world.ai.armygm.UNITS.armck)
			create(unitID, name, x, z, 90 + unitID % 10)
			SgoTeam.finished(world, unitID)
			return x, z
		end

		local function nanoCells() -- the cells of the role nano opened
			local count = 0
			for _, i in ipairs(buildingstm.OPEN.LIST) do
				count = count + (buildingstm.OPEN:Get(i).role == "nano" and 1 or 0)
			end
			return count
		end

		-- a nano turret promised in the cell i of the energy, opened for it
		local function nanoIn(i)
			buildingstm:open(i, "solar", ids.armsolar)
			local CELL = buildingstm.OPEN:Get(i)
			local POS = world.grid.CELLS[i].POS
			local n = buildingstm:keepPlace(CELL, POS.x, POS.z, ids.armnanotc)
			CELL.STATE[n] = -999
		end

		before_each(function()
			builder.ready = true
			world.env.DebugGM.BLACKBOX = true
		end)

		it("goes around the lab of the highest level finished, where it reaches it", function()
			labOf(600, "armlab")
			local x, z = labOf(601, "armalab")
			assert.is_true(builderstm:tryBuildpower(builder, BUILDPOWER))
			local cmdID, placeX, placeZ = orderOf(20)
			assert.are.equal(-ids.armnanotc, cmdID)
			assert.is_true((placeX - x) ^ 2 + (placeZ - z) ^ 2 <= REACH * REACH)
			assert.matches("nanoplace unit=20 where=lab .* reaches=true", world.echoes[#world.echoes])
		end)

		it("out of reach of the lab: no cell of nano turrets, nor one near the middle of the base; none", function()
			labOf(600, "armlab")
			world.ai.armygm.DEFS[ids.armnanotc].buildDistance = 1
			assert.is_false(builderstm:tryBuildpower(builder, BUILDPOWER))
			assert.are.equal(0, nanoCells())
		end)

		it("with no place around the lab, in a cell of the energy", function()
			labOf(600, "armlab")
			world.ai.armygm.DEFS[ids.armnanotc].buildDistance = 1
			buildingstm:open(cell(2, 2), "solar", ids.armsolar)
			assert.is_true(builderstm:tryBuildpower(builder, BUILDPOWER))
			assert.are.equal(-ids.armnanotc, (orderOf(20)))
			assert.matches("nanoplace unit=20 where=eco .* reaches=false", world.echoes[#world.echoes])
		end)

		it(
			"in a cell of the energy only if its squares of 2 x 2 have at most 2 cells with one, this one too",
			function()
				nanoIn(cell(2, 2))
				assert.is_false(buildingstm:NanoCrowded(cell(2, 3), ids.armnanotc)) -- one of four, with it two
				nanoIn(cell(3, 2))
				assert.is_true(buildingstm:NanoCrowded(cell(3, 3), ids.armnanotc)) -- two of four, with it three
				assert.is_true(buildingstm:NanoCrowded(cell(2, 3), ids.armnanotc))
				assert.is_false(buildingstm:NanoCrowded(cell(2, 2), ids.armnanotc)) -- it has one already
				assert.is_false(buildingstm:NanoCrowded(cell(4, 3), ids.armnanotc)) -- one of four, with it two
			end
		)

		it("with no lab and no cell of the energy: none", function()
			assert.is_false(builderstm:tryBuildpower(builder, BUILDPOWER))
			assert.are.equal(0, nanoCells())
		end)

		it("is never made by an expander nor by a helper", function()
			labOf(600, "armlab")
			local managementtm = world.ai.managementtm
			world.ai.labstm.Intents = function()
				return {}, 0
			end
			managementtm.Intents = function()
				return { { name = "buildpower", job = "buildpower", family = "build", pending = 2 } }, 1
			end
			managementtm.OpeningOver = function()
				return true
			end
			builder.post = "expansion"
			builderstm:roleJob(builder)
			assert.are_not.equal("nano", builder.job)
			builder.post = nil -- a helper
			builderstm:roleJob(builder)
			assert.are_not.equal("nano", builder.job)
		end)

		it("an eco builder of level 1 with no job of its own follows the eco of level 2", function()
			local managementtm = world.ai.managementtm
			for _, module in ipairs({ world.ai.labstm, managementtm }) do
				module.Intents = function()
					return {}, 0
				end
			end
			managementtm.OpeningOver = function()
				return true
			end
			SgoTeam.place(world, 40, "armack", cell(2, 2))
			local advanced = SgoTeam.behaviour(world, 40)
			advanced.post, advanced.job, advanced.ready = "eco", "assist", true
			eco20()
			builderstm:leaders()
			assert.is_true(builderstm:roleJob(builder))
			assert.are.same({ "follow", 40 }, { builder.job, builder.leaderID })
		end)

		-- order 60 (pandaro): the engineers of level 2, as rez only for the reclaim; order 72: they never help
		it("an engineer: RECLAIM on its cell of wrecks; none, it waits (t2idle); wrecks again, it reclaims", function()
			local CELL = cell(2, 3) ---@type integer?
			world.ai.militarytm.RezCell = function()
				return CELL
			end
			world.ai.managementtm.OpeningOver = function()
				return true
			end
			SgoTeam.place(world, 40, "armack", cell(2, 2))
			local advanced = SgoTeam.behaviour(world, 40)
			advanced.post, advanced.job, advanced.ready = "eco", "assist", true
			world.units[40].cmd = CMD.GUARD
			builderstm:leaders()
			SgoTeam.place(world, 50, "armfark", cell(3, 3))
			local engineer = SgoTeam.behaviour(world, 50)
			engineer.engineer, engineer.ready = true, true
			builderstm:assign(engineer)
			local POS = world.grid.CELLS[cell(2, 3)].POS
			assert.are.same({ CMD.RECLAIM, POS.x, POS.z }, { orderOf(50) })
			assert.are.same({ "wrecks", cell(2, 3) }, { engineer.job, engineer.rezCell })
			CELL, world.units[50].cmd, world.frame = nil, nil, 100 -- the area reclaimed, no more wrecks
			world.env.DebugGM.BLACKBOX = true
			builderstm:Update()
			assert.are.same({ true, nil, nil }, { engineer.waiting, engineer.job, engineer.rezCell })
			local idle = 0
			for _, line in ipairs(world.echoes) do
				idle = idle + (line:find("t2idle unit=50 post=engineer why=nowrecks", 1, true) and 1 or 0)
			end
			assert.are.equal(1, idle)
			CELL, world.frame = cell(2, 3), 100 + world.env.Schedule.STEP -- wrecks again
			builderstm:Update()
			assert.are.same({ "wrecks", CMD.RECLAIM }, { engineer.job, (orderOf(50)) })
			assert.is_nil(builderstm:counted(engineer) or nil) -- no post
		end)

		-- order 60 (pandaro): the T2 first
		it("an eco with the T2 due and the nano wanted: the T2", function()
			labOf(600, "armlab")
			local labstm, managementtm = world.ai.labstm, world.ai.managementtm
			local NANO = { name = "buildpower", job = "buildpower", family = "build", pending = 2, score = 2 }
			local T2 = { name = "lab:t2", job = "t2lab", family = "build", pending = 1, score = 1 }
			managementtm.Intents = function()
				return { NANO }, 1
			end
			labstm.Intents = function()
				return { T2 }, 1
			end
			labstm.T2LabTaken = function() end
			managementtm.OpeningOver = function()
				return true
			end
			eco20()
			assert.is_true(builderstm:roleJob(builder))
			assert.are.same({ "lab", "lab:t2", -ids.armalab }, { builder.job, builder.need, (orderOf(20)) })
			labstm.Intents = function() -- under way: not due, the nano again
				return {}, 0
			end
			builderstm:release(builder)
			assert.is_true(builderstm:roleJob(builder))
			assert.are.same({ "nano", -ids.armnanotc }, { builder.job, (orderOf(20)) })
		end)

		-- order 60: the eco that follows looks at its jobs again every HELP_RECHECK
		it(
			"an eco that follows: nothing to do, no new order; buildpower on, it leaves and makes the nano by the T2",
			function()
				local INTENTS = {}
				local managementtm = world.ai.managementtm
				world.ai.labstm.Intents = function()
					return {}, 0
				end
				managementtm.Intents = function()
					return INTENTS, #INTENTS
				end
				managementtm.OpeningOver = function()
					return true
				end
				labOf(600, "armlab")
				SgoTeam.place(world, 40, "armack", cell(2, 2))
				local advanced = SgoTeam.behaviour(world, 40)
				advanced.post, advanced.job, advanced.ready = "eco", "assist", true
				world.units[40].cmd = CMD.GUARD
				eco20()
				builderstm:leaders()
				assert.is_true(builderstm:roleJob(builder))
				world.units[20].cmd = CMD.GUARD
				local orders = #world.orders
				world.frame = HELP_RECHECK + 1 -- nothing to do: it goes on following
				builderstm:Update()
				for n = orders + 1, #world.orders do
					assert.are_not.equal(20, world.orders[n].unit)
				end
				assert.are.same({ "follow", HELP_RECHECK + 1 }, { builder.job, builder.checkFrame })
				INTENTS[1] = { name = "buildpower", job = "buildpower", family = "build", pending = 2 }
				local x, z = labOf(601, "armalab") -- the lab of level 2 finished since
				world.frame = HELP_RECHECK + 1 + world.env.Schedule.STEP -- not yet
				builderstm:Update()
				assert.are.equal("follow", builder.job)
				world.frame = 2 * HELP_RECHECK + 2
				builderstm:Update()
				local cmdID, placeX, placeZ = orderOf(20)
				assert.are.same({ "nano", -ids.armnanotc }, { builder.job, cmdID })
				assert.is_true((placeX - x) ^ 2 + (placeZ - z) ^ 2 <= REACH * REACH)
				assert.are.equal(1, builderstm.counts.leftHelp)
				local leave = false
				for _, line in ipairs(world.echoes) do
					leave = leave or line:find("ecoleave unit=20 leader=40 need=buildpower", 1, true) ~= nil
				end
				assert.is_true(leave)
			end
		)
	end)

	-- block 2 (pandaro): none closer than half the reach to another; of the places, the farthest from them; the base first
	describe("the radars", function()
		local MEXES ---@type number[] x, z of our extractors, in a row

		before_each(function()
			world.env.DebugGM.BLACKBOX = true
			world.ai.armygm.DEFS[ids.armrad].radarDistance = 200
			buildingstm.BaseCentre = function()
				return 300, 300
			end
			MEXES = { 550, 300, 650, 300 } -- d 250 and 350 from the radar of the base
			buildingstm.SpotCount = function()
				return #MEXES / 2
			end
			buildingstm.Extractor = function(_, k)
				return MEXES[2 * k - 1], MEXES[2 * k], true
			end
			world.ai.placementtm.pushRadar = function()
				return nil
			end
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
			create(70, "armrad", 300, 300, 99)
			SgoTeam.finished(world, 70)
		end)

		local function first() -- of the places of the next radar: kind, x, z, how far the closest radar is
			local PLACE = world.ai.placementtm:RadarPlaces(ids.armrad)[1]
			if PLACE then
				return PLACE.kind, PLACE.x, PLACE.z, PLACE.distance
			end
		end

		it("a place at half the reach from the closest radar or more, however far; none closer", function()
			local function at(d) -- the only extractor at d from the radar of the base
				MEXES = { 300 + d, 300 }
				return (first())
			end
			assert.same({ nil, "mex", "mex", "mex" }, { at(99), at(100), at(200), at(600) })
		end)

		it("an extractor under way is no place, its builder makes the radar once it is done", function()
			buildingstm.Extractor = function(_, k)
				return MEXES[2 * k - 1], MEXES[2 * k], k == 1 -- the second, farther, under way
			end
			assert.are.same({ "mex", 550, 300, 250 }, { first() })
		end)

		it("two places: the farthest from every radar wins", function()
			assert.are.same({ "mex", 650, 300, 350 }, { first() })
			MEXES = { 650, 300, 550, 300 }
			assert.are.same({ "mex", 650, 300, 350 }, { first() })
		end)

		-- the critique: what limits how many. Extractors in a row at 0.4 of the reach: one in two, no more
		it("extractors in a row at 0.4 of the reach: a radar at one in two, then none", function()
			MEXES = { 380, 300, 460, 300, 540, 300, 620, 300, 700, 300 }
			local MADE = {}
			for n = 1, 9 do
				local kind, x, z = first()
				if not kind then
					break
				end
				MADE[n] = x
				create(70 + n, "armrad", x, z, 99)
			end
			assert.same({ 700, 460 }, MADE)
		end)

		it("the place free too close to a radar: why=near, the place let go", function()
			world.ai.placementtm.PlaceNear = function()
				return 7, 390, 300
			end
			local FREED = {}
			buildingstm.Release = function(_, key, id)
				FREED[#FREED + 1] = { key, id }
			end
			assert.same({ false, "near" }, { builderstm:tryOutpost(builder, "radar", 400, 300) })
			assert.same({ { 7, 20 } }, FREED)
		end)

		it("two builders: only one makes it", function()
			assert.is_true(builderstm:staticRadar(builder))
			assert.matches("radar who=static kind=mex unit=20 .* d=350$", world.echoes[#world.echoes])
			SgoTeam.place(world, 21, "armck", cell(2, 2))
			assert.is_false(builderstm:staticRadar(SgoTeam.behaviour(world, 21)))
		end)

		it("not where an enemy may fire at the builder: the place not promised (order 95)", function()
			world.enemies[1] = { UNIT = world.DEFS[ids.armwar], x = 550, z = 300 }
			assert.is_false(builderstm:staticRadar(builder))
			assert.is_nil(builder.job)
			local FREED = {}
			world.ai.placementtm.PlaceNear = function()
				return 7, 550, 300
			end
			buildingstm.Release = function(_, key, id)
				FREED[#FREED + 1] = { key, id }
			end
			assert.is_false(builderstm:tryOutpost(builder, "radar", 550, 300))
			assert.same({}, FREED) -- refused before a place is taken
			world.enemies[1] = nil
			local SafeRoad = world.ai.controlam.SafeRoad
			world.ai.controlam.SafeRoad = function() end
			assert.same({ false, "road" }, { builderstm:tryOutpost(builder, "radar", 550, 300) })
			assert.same({ { 7, 20 } }, FREED)
			world.ai.controlam.SafeRoad = SafeRoad
			assert.is_true(builderstm:tryOutpost(builder, "radar", 550, 300))
		end)

		-- RAD-1 (pandaro: «or we find out what stops the radars»): a place refused says why, once
		describe("a place refused", function()
			before_each(function()
				MEXES = { 550, 300 } -- only one
			end)

			local function lines() -- the lines radarno of the black box
				local LINES = {}
				for _, line in ipairs(world.echoes) do
					LINES[#LINES + 1] = string.match(line, "radarno (.*)")
				end
				return LINES
			end

			it("not safe there: the reason of SafeAt, no cell opened; the cell shut: why=cell; once", function()
				local asked = 0
				world.ai.placementtm.PlaceNear = function()
					asked = asked + 1
				end
				world.enemies[1] = { UNIT = world.DEFS[ids.armwar], x = 550, z = 300 }
				assert.is_false(builderstm:staticRadar(builder))
				assert.same({ "who=static kind=mex unit=20 x=550 z=300 d=250 why=mobile" }, lines())
				assert.is_false(builderstm:staticRadar(builder)) -- the same place, the same reason: no new line
				assert.same({ 1, 0 }, { #lines(), asked })
				world.enemies[1] = nil
				world.ai.controlam.IsHostile = function()
					return true
				end
				assert.is_false(builderstm:staticRadar(builder)) -- the reason changed
				assert.same("who=static kind=mex unit=20 x=550 z=300 d=250 why=cell", lines()[2])
			end)

			-- RAD-4 (pandaro: if the place is refused, the next)
			it("the next one; a line of the first only; all refused: none, each asked once", function()
				MEXES = { 550, 300, 650, 300 }
				local least, ASKED = 600, {} ---@type number, number[]
				world.ai.controlam.SafeAt = function(_, _, x)
					ASKED[#ASKED + 1] = x
					return x < least, "tower"
				end
				world.ai.controlam.SafeTo = function()
					return true
				end
				assert.is_true(builderstm:staticRadar(builder))
				assert.is_true(builder.x < 600)
				assert.same({ "who=static kind=mex unit=20 x=650 z=300 d=350 why=tower" }, lines())
				builderstm:release(builder)
				least, ASKED = 0, {}
				assert.is_false(builderstm:staticRadar(builder))
				assert.same({ 650, 550 }, ASKED)
				assert.equal(1, #lines())
			end)

			it("no radar at all and no place in the base: the extractors, in the order found", function()
				SgoTeam.dead(world, 70)
				MEXES = { 550, 300, 650, 300 }
				builderstm.tryPlace = function()
					return false
				end
				assert.is_true(builderstm:staticRadar(builder))
				assert.is_true(builder.x < 600)
				assert.same({ "who=base kind=base unit=20 x=300 z=300 d=99999 why=place" }, lines())
			end)

			-- pandaro, block 2: «if it is fixed it is made behind the line»
			it("beyond the line: why=line, the place let go, no order that would call a push", function()
				local FREED = {}
				local Release = buildingstm.Release
				buildingstm.Release = function(self, key, id)
					FREED[#FREED + 1] = id
					return Release(self, key, id)
				end
				world.ai.tactictm.Beyond = function(_, x)
					return x > 500
				end
				assert.is_false(builderstm:staticRadar(builder))
				assert.same({ nil, { 20 } }, { builder.job, FREED })
				assert.same({ "who=static kind=mex unit=20 x=550 z=300 d=250 why=line" }, lines())
				world.ai.tactictm.Beyond = nil -- of the class again: no line, nothing is beyond
				assert.is_true(builderstm:staticRadar(builder))
				assert.is_false(builder.beyond)
			end)

			it("no place free: why=place; out of its reach: why=reach; taken: no line", function()
				local PlaceNear = world.ai.placementtm.PlaceNear
				world.ai.placementtm.PlaceNear = function() end
				assert.same({ false, "place" }, { builderstm:tryOutpost(builder, "radar", 550, 300) })
				assert.is_false(builderstm:staticRadar(builder))
				assert.same({ "who=static kind=mex unit=20 x=550 z=300 d=250 why=place" }, lines())
				world.ai.placementtm.PlaceNear = PlaceNear
				world.unreachable["550 300"] = true
				assert.is_false(builderstm:staticRadar(builder))
				assert.same("who=static kind=mex unit=20 x=550 z=300 d=250 why=reach", lines()[2])
				world.unreachable["550 300"] = nil
				assert.is_true(builderstm:staticRadar(builder))
				assert.equal(2, #lines())
			end)
		end)

		-- the energy of an expander in an outpost already open, that an enemy tower covers after
		it("no building in an outpost where the builder would flee: the place not promised (order 95)", function()
			local FREED = {}
			world.ai.placementtm.PlaceNear = function()
				return 7, 1000, 700
			end
			buildingstm.Release = function(_, key, id)
				FREED[#FREED + 1] = { key, id }
			end
			local STATICS, i = world.ai.enemyam.STATICS, world.grid:RawPosToIndex(1000, 700)
			STATICS[801] = { UNIT = world.DEFS[ids.armllt], POS = { x = 1000, z = 750 } }
			world.threat[i] = 85
			assert.is_false(builderstm:tryOutpost(builder, "solar", 1000, 700))
			assert.same({ { 7, 20 } }, FREED)
			assert.is_nil(builder.job)
			STATICS[801], world.threat[i] = nil, nil
			assert.is_true(builderstm:tryOutpost(builder, "solar", 1000, 700))
		end)

		it("the radar of the base dead: that one first", function()
			SgoTeam.dead(world, 70)
			assert.are.equal("base", (first()))
			assert.is_true(builderstm:staticRadar(builder))
			assert.are.same({ "radar", -ids.armrad }, { builder.job, (orderOf(20)) })
			assert.matches("radar who=base kind=base unit=20", world.echoes[#world.echoes])
		end)

		-- order 68 (pandaro: «if they vanish, cover the area with a radar»): the radar of a leak that is lost
		describe("of a leak", function()
			before_each(function()
				builder.ready, builder.waiting = true, true
				ecoBuilder.ready, ecoBuilder.waiting = true, true
				commander.ready, commander.waiting = true, true
			end)

			it("the point not covered: the free builder of level 1 makes it, not the eco nor the commander", function()
				local taken, covered = builderstm:LeakRadar(550, 300)
				assert.same({ builder, false }, { taken, covered })
				assert.are.same({ "radar", -ids.armrad }, { builder.job, (orderOf(20)) })
				assert.matches("radar who=leak kind=leak unit=20", world.echoes[#world.echoes])
			end)

			-- order 84: near our building of the post, its reach to the last sight
			it("near our building: on the way to it, at most the reach from the point", function()
				local reach = world.DEFS[ids.armrad].radarDistance
				local nearX = 550 + 2 * reach
				assert.same({ builder, false }, { builderstm:LeakRadar(550, 300, nearX, 300) })
				local x, z = builder.x, builder.z
				assert.is_true((x - 550) ^ 2 + (z - 300) ^ 2 < reach * reach)
				assert.is_true(x > 550 + reach / 2) -- toward the building
			end)

			it("the point covered by a radar: nothing", function()
				assert.same({ nil, true }, { builderstm:LeakRadar(400, 300) })
				assert.is_nil(builder.job)
			end)

			it("a place beyond the line: nothing, as every fixed radar", function()
				world.ai.tactictm.Beyond = function(_, x)
					return x > 450
				end
				assert.same({ nil, false }, { builderstm:LeakRadar(550, 300) })
				assert.same({ true, nil }, { builder.waiting, builder.job })
				assert.is_nil(world.promises[20])
			end)

			it("a place not safe: nothing, the builder goes on helping, the place free (order 95)", function()
				local orders = #world.orders
				world.ai.controlam.SafeTo = function(_, UNIT, unitID)
					assert.same({ builder.UNIT, 20 }, { UNIT, unitID })
					return false, "mobile"
				end
				assert.same({ nil, false }, { builderstm:LeakRadar(550, 300) })
				assert.same({ true, nil, orders }, { builder.waiting, builder.job, #world.orders })
				assert.is_nil(world.promises[20])
			end)

			it("no builder free: nothing", function()
				builder.waiting = false
				builder.job = "mex"
				assert.same({ nil, false }, { builderstm:LeakRadar(550, 300) })
				assert.is_nil(orderOf(30))
				assert.is_nil(orderOf(10))
			end)
		end)
	end)

	it("on its way to make a tower covers the place, of the defence or of the base, until it is there", function()
		local function covered(x, z)
			local alliesam = world.ai.alliesam
			return { alliesam:Covered(SgoTeam.TEAM, "G", x, z), alliesam:Covered(SgoTeam.TEAM, "G", x, z, true) }
		end
		for _, job in ipairs({ "defence", "llt" }) do
			builder:Clear()
			assert.same({ false, false }, covered(1000, 700))
			builder:Build(job, 2, ids.armllt, 1000, 600)
			assert.same({ true, true }, covered(1000, 700))
			assert.same({ false, false }, covered(1000, 1100)) -- out of its range
			builder:Bind(900)
			assert.same({ false, false }, covered(1000, 700))
		end
	end)

	it("the geothermal of a push waits while an enemy tower covers its place (order 95)", function()
		buildingstm.GEOS, buildingstm.GEO_STATE = { { x = 1000, y = 10, z = 700 } }, { 0 }
		builderstm.DEFS.geo = ids.armsolar -- a building that armck makes
		builderstm.mexTower = function() -- no tower
			return false
		end
		world.threat[cell(4, 3)] = 85
		assert.is_true(builderstm:pushGeo(builder, 1))
		assert.same({ true, nil, 0 }, { builder.waiting, builder.job, buildingstm.GEO_STATE[1] })
		world.threat = {}
		assert.is_true(builderstm:pushGeo(builder, 1))
		assert.same({ "geo", "push", -20 }, { builder.job, builder.need, buildingstm.GEO_STATE[1] })
	end)

	it("the tower of a push arrived does not ask the balance, only for an enemy tower (order 95)", function()
		statictm.VOTES[1] = { i = cell(4, 3), breach = 1, choke = 0 }
		statictm.Vote = function()
			return 1
		end
		statictm.voteLine = function() end
		builderstm.mayDefend = function()
			return true
		end
		local POS = world.grid.CELLS[cell(4, 3)].POS
		world.ai.enemyam.MEMORY[802] = { UNIT = world.DEFS[ids.armwar], metal = 270, layer = "G", x = POS.x, z = POS.z }
		assert.is_false((world.ai.controlam:SafeTo(builder.UNIT, 20, POS.x, POS.z)))
		world.threat[cell(4, 3)] = 85
		assert.is_true(builderstm:pushTower(builder, 1000, 700))
		assert.same({ true, nil }, { builder.waiting, builder.job })
		world.threat = {}
		assert.is_true(builderstm:pushTower(builder, 1000, 700))
		assert.same({ "defence", "pairTower" }, { builder.job, builder.need })
	end)

	-- the layer is the one of the builder of the faction, also where a commander makes the tower
	it("the enemy towers over the base and the places of the push: for the builder of the faction", function()
		local enemyam, tactictm, ASKED = world.ai.enemyam, world.ai.tactictm, {}
		local BUILDER = world.ai.armygm.UNITS[builderstm.FACTION.builder]
		enemyam.TowersAt = function(_, x, z, UNIT)
			ASKED[#ASKED + 1] = { x, z, UNIT and UNIT.name }
			return 85
		end
		builderstm.homeX, builderstm.homeZ = 300, 200
		assert.is_true(builderstm:homeUnderFire())
		assert.is_true(world.env.TacticTM.towerOn(tactictm, 1))
		buildingstm.GEOS, buildingstm.GEO_STATE = { { x = 1000, y = 10, z = 700 } }, { 0 }
		builderstm.DEFS.geo = ids.armsolar -- a building that armck makes
		assert.is_true(builderstm:pushGeo(builder, 1))
		local POS = world.grid.CELLS[cell(4, 3)].POS
		statictm.VOTES[1] = { i = cell(4, 3), breach = 1, choke = 0 }
		statictm.Vote = function()
			return 1
		end
		statictm.voteLine = function() end
		builderstm.mayDefend = function()
			return true
		end
		builder.pairPush = true
		builder.UNIT = world.ai.armygm.UNITS.armcom
		assert.is_nil(statictm:PushTower(builder, 1000, 700))
		assert.same({
			{ 300, 200, BUILDER.name },
			{ SPOTS[1].x, SPOTS[1].z, BUILDER.name },
			{ 1000, 700, BUILDER.name },
			{ POS.x, POS.z, BUILDER.name },
		}, ASKED)
		builderstm.BUILDER = nil -- no builder yet: no base under fire
		assert.is_false(builderstm:homeUnderFire())
	end)

	describe("the tower of the push", function()
		before_each(function()
			statictm.byCost = function()
				return { ids.armllt }
			end
			builder.ready = true
			world.metal, world.metalStorage = 50, 1000 -- under GROUP_TOWER_METAL (0.1): the extractor first
			needsAt(0)
		end)

		-- an extractor of ours on the spot k, under way or finished
		local function extractor(unitID, k, finished)
			create(unitID, "armmex", SPOTS[k].x, SPOTS[k].z, 99)
			if finished then
				SgoTeam.finished(world, unitID)
			end
		end

		-- the builder has just made the extractor of the spot k: its next job
		local function madeMex(k, need)
			builder.job, builder.need, builder.x, builder.z = "mex", need or "expansion", SPOTS[k].x, SPOTS[k].z
			builder.key, builder.defID = -k, ids.armmex
			builderstm:pairStart(builder)
			builder.job, builder.need, builder.x, builder.z = "mex", need or "expansion", SPOTS[k].x, SPOTS[k].z
			builder.buildingID = builder.buildingID or 500 + k -- the extractor of the spot k (extractor)
			builderstm:Ready(builder)
		end

		it("of another extractor none with it: its place for the radar, and no limit left out", function()
			builder.pairNext, builder.pairPush = "tower", true -- of a push before
			world.metal = 500
			needsAt(1800)
			builder:Build("mex", -2, ids.armmex, SPOTS[2].x, SPOTS[2].z)
			builderstm:pairStart(builder)
			assert.equal("mex", builder.job)
			assert.is_nil(builder.pairNext)
			assert.same({ false, 500, 300, -2 }, { builder.pairPush, builder.pairX, builder.pairZ, builder.pairKey })
		end)

		-- order 57: the push always, the extractor not red
		it("of the push always, by the vote, within the range of the LLT", function()
			world.env.DebugGM.BLACKBOX = true
			world.reached[world.grid:RawPosToIndex(500, 300)] = false
			extractor(502, 2, false)
			madeMex(2, "push")
			local cmdID, x, z = orderOf(20)
			assert.are.same({ -ids.armllt, "pairTower", "defence" }, { cmdID, builder.need, builder.job })
			assert.is_true((x - 500) ^ 2 + (z - 300) ^ 2 <= 430 * 430) -- the range of armllt
			assert.truthy(string.find(world.echoes[#world.echoes], "towervote def=armllt", 1, true))
		end)

		-- order 53 (pandaro): the extractor and its tower together, the order by the metal stored
		describe("with its extractor", function()
			before_each(function()
				world.metal = 50
				needsAt(1800)
				builderstm.tryMex = function(_, unit) -- the extractor of the spot 2
					local key, x, z = buildingstm:TakeSpot(2, ids.armmex, unit.id)
					if not key then
						return false
					end
					unit:Build("mex", key, ids.armmex, x, z)
					return true
				end
				extractor(501, 1, true)
			end)

			local function take(part) -- the metal stored at part of the storage, then the extractor of a push
				world.metal = 1000 * part
				needsAt(world.frame + 1800)
				builder:Clear()
				assert.is_true(builderstm:tryMex(builder))
				builder.need = "push"
				builderstm:pairStart(builder)
			end

			local function done() -- the job of the builder done: its building there and finished
				if builder.job == "mex" then
					create(502, "armmex", builder.x, builder.z, 20)
					SgoTeam.finished(world, 502)
				else
					builderstm:Ready(builder)
				end
			end

			it("at 5% the extractor, then the tower; at 0% the same", function()
				for _, part in ipairs({ 0.05, 0 }) do
					take(part)
					assert.same({ "mex", "tower", ids.armmex }, { builder.job, builder.pairNext, builder.defID }) -- (the tower of before is a block: out of it first)
					done()
					assert.same({ "defence", "pairTower", -ids.armllt }, { builder.job, builder.need, (orderOf(20)) })
					SgoTeam.dead(world, 502)
					builder:Clear()
					builder.pairNext = nil
				end
			end)

			it("at 15% the tower, then the extractor, on its place", function()
				take(0.15)
				assert.same({ "defence", "mex", -ids.armllt }, { builder.job, builder.pairNext, (orderOf(20)) })
				done()
				local cmdID, x, z = orderOf(20)
				assert.same({ "mex", "pair", -ids.armmex, 500, 300 }, { builder.job, builder.need, cmdID, x, z })
				assert.is_nil(builder.pairNext)
			end)

			it("at 15% the tower, then the extractor where an enemy came too (order 95)", function()
				take(0.15)
				assert.same({ "defence", "mex" }, { builder.job, builder.pairNext })
				world.enemies[1] = { UNIT = world.DEFS[ids.armwar], x = 500, z = 300 }
				assert.is_true(builderstm:pairJob(builder))
			end)

			it("at 15% the tower, then no extractor past the line with the army back (order 95)", function()
				local tactictm = world.ai.tactictm
				local function pair(army, behind) -- the extractor taken after the tower, the army and the line so by then
					tactictm.BehindLine = function() end -- no line when the tower is taken
					take(0.15)
					assert.same({ "defence", "mex" }, { builder.job, builder.pairNext })
					tactictm.army = army
					tactictm.BehindLine = function()
						return behind
					end
					local taken = builderstm:pairJob(builder)
					builderstm:release(builder)
					builder.pairNext, tactictm.army = nil, "line"
					return taken
				end
				assert.is_false(pair("back", false))
				assert.is_true(pair("line", false))
				assert.is_true(pair("back", true))
			end)

			it("the tower without a place, all under an enemy tower: the extractor alone, one try", function()
				world.ai.enemyam.TowersAt = function()
					return 85
				end
				take(0.15)
				assert.same({ "mex", -ids.armmex }, { builder.job, (orderOf(20)) })
				assert.is_nil(builder.pairNext)
			end)

			it("fled after the tower: back, it makes the extractor; its place taken meanwhile: none", function()
				take(0.15)
				SgoTeam.fled(world, 20, true)
				builderstm:Ready(builder) -- a job of the base while it flees
				assert.are_not.equal("pair", builder.need)
				assert.equal("mex", builder.pairNext)
				SgoTeam.fled(world, 20, false)
				builderstm:assign(builder)
				assert.same({ "mex", "pair" }, { builder.job, builder.need })
				builder:Clear() -- again, the place taken by another
				builderstm:release(builder)
				builder.pairNext = "mex"
				buildingstm:TakeSpot(2, ids.armmex, 99)
				builderstm:assign(builder)
				assert.are_not.equal("pair", builder.need)
			end)

			it("fled from its extractor that dies: back, no tower", function()
				take(0.05)
				create(502, "armmex", 500, 300, 20) -- begun
				builderstm:leave(builder, 0.1, world.frame)
				assert.same({ "tower", 502 }, { builder.pairNext, builder.pairID })
				SgoTeam.dead(world, 502)
				SgoTeam.fled(world, 20, false)
				builder:Clear()
				builderstm:assign(builder)
				assert.are_not.equal("pairTower", builder.need)
			end)

			it("its extractor dead by its card, the unit still in the engine: no tower; alive, the tower", function()
				take(0.05)
				create(502, "armmex", 500, 300, 20) -- begun
				world.units[502].dead = true -- its card says it, GetUnitDefID still gives it
				builderstm:Ready(builder)
				assert.are_not.equal("pairTower", builder.need)
				world.units[502].dead = nil
				builder.pairNext, builder.pairID = "tower", 502
				builderstm:assign(builder)
				assert.equal("pairTower", builder.need)
			end)

			it("the extractor stopped under way and gone on with: finished, the tower", function()
				take(0.05)
				create(502, "armmex", 500, 300, 20) -- begun
				world.units[20].cmd = nil
				world.frame = world.frame + ORDER_GRACE + 1
				builderstm:Update()
				assert.same({ "mex", CMD.GUARD, 502 }, { builder.job, orderOf(20) })
				SgoTeam.finished(world, 502)
				assert.same({ "defence", "pairTower" }, { builder.job, builder.need })
			end)
		end)
	end)

	-- block 2, RAD-6 (pandaro: expander and commander, at once on their extractor, in the opening too)
	describe("the radar on the extractor just made", function()
		before_each(function()
			world.env.DebugGM.BLACKBOX = true
			world.energy = 0
			world.ai.armygm.DEFS[ids.armrad].radarDistance = 400
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
			create(70, "armrad", 200, 300, 99) -- at 300 from the spot 2, half the reach is 200
			SgoTeam.finished(world, 70)
			builder.ready, commander.ready = true, true
			builder.UNIT.buildDistance, commander.UNIT.buildDistance = 130, 145
			needsAt(0)
		end)

		-- who makes the extractor of the spot k and stands beside it; not finished: it leaves it under way
		local function makes(who, k, unfinished)
			local key, x, z = buildingstm:TakeSpot(k, ids.armmex, who.id)
			who:Build("mex", key, ids.armmex, x, z)
			who.need = "expansion"
			builderstm:pairStart(who)
			world.units[who.id].x, world.units[who.id].z = x + 40, z
			create(500 + k, "armmex", x, z, who.id)
			if unfinished then
				builderstm:Ready(who)
			else
				SgoTeam.finished(world, 500 + k)
			end
		end

		local function radarThere(who, x, z) -- its job is the radar near x, z
			assert.same({ "radar", "radar", -ids.armrad }, { who.job, who.need, (orderOf(who.id)) })
			assert.is_true((who.x - x) ^ 2 + (who.z - z) ^ 2 <= 256 ^ 2)
		end

		it("of an expander: before the energy, the tower owed and a farther place; the next job after it", function()
			builderstm.roleJob = function()
				error("the radar comes first")
			end
			create(599, "armmex", 1000, 700, 99) -- farther from the radar
			SgoTeam.finished(world, 599)
			makes(builder, 2)
			radarThere(builder, 500, 300)
			assert.matches("radar who=expander kind=mex unit=20 .* d=300$", world.echoes[#world.echoes])
			builderstm.roleJob = nil
			create(71, "armrad", builder.x, builder.z, 20)
			SgoTeam.finished(world, 71)
			assert.are_not.equal("radar", builder.job)
		end)

		it("of an expander that helped and was given an extractor again (expandAgain) too", function()
			builder.post, builder.job, builder.waiting = "expansion", "follow", false
			builderstm.expanderMex = function(self, unit)
				local key, x, z = buildingstm:TakeSpot(2, ids.armmex, unit.id)
				unit:Build("mex", key, ids.armmex, x, z)
				unit.need = "expansion"
				return true
			end
			builderstm:expandAgain()
			builderstm.expanderMex = nil
			assert.equal("mex", builder.job)
			world.units[20].x, world.units[20].z = builder.x + 40, builder.z
			create(502, "armmex", builder.x, builder.z, 20)
			SgoTeam.finished(world, 502)
			radarThere(builder, 500, 300)
		end)

		it("under half the reach from a radar: none", function()
			create(71, "armrad", 700 - 1, 300, 99)
			makes(builder, 2)
			assert.are_not.equal("radar", builder.job)
		end)

		it("refused: a line radarno, its other jobs, and not asked again", function()
			local SafeTo = world.ai.controlam.SafeTo
			world.ai.controlam.SafeTo = function()
				return false, "road"
			end
			makes(builder, 2)
			assert.are_not.equal("radar", builder.job)
			local said = false
			for _, line in ipairs(world.echoes) do
				said = said
					or string.find(line, "radarno who=expander kind=mex unit=20 x=500 z=300 d=300 why=road", 1, true)
			end
			assert.is_truthy(said)
			world.ai.controlam.SafeTo = SafeTo
			builderstm:release(builder)
			assert.is_false(builderstm:expanderRadar(builder))
		end)

		it("no more there: none, nobody walks for it; nor with the extractor left under way or dead", function()
			local far = world.units[20]
			local assign = builderstm.assign
			builderstm.assign = function() end -- another job came first
			makes(builder, 2)
			builderstm.assign = assign
			far.x, far.z = 1000, 700
			assert.is_false(builderstm:expanderRadar(builder))
			SgoTeam.dead(world, 502)
			buildingstm.SPOT_STATE[2] = 0
			makes(builder, 2, true)
			assert.are_not.equal("radar", builder.job)
			assert.is_false(builderstm:expanderRadar(ecoBuilder)) -- of one that made none
		end)

		it("of the commander: in the opening, and after it before the jobs of its step", function()
			makes(commander, 2)
			radarThere(commander, 500, 300)
			assert.matches("radar who=commander kind=mex unit=10 ", world.echoes[#world.echoes])
			builderstm:release(commander)
			world.ai.managementtm.OpeningOver = function()
				return true
			end
			commander.Job = function()
				error("the radar comes first")
			end
			makes(commander, 3)
			radarThere(commander, 1000, 700)
		end)

		it("of a push: its tower first, then the radar", function()
			world.metal, world.metalStorage = 50, 1000
			needsAt(1800)
			statictm.byCost = function()
				return { ids.armllt }
			end
			local start = builderstm.pairStart
			builderstm.pairStart = function(self, who)
				who.need = who.job == "mex" and "push" or who.need
				start(self, who)
			end
			makes(builder, 2)
			assert.same({ "defence", "pairTower" }, { builder.job, builder.need })
			builderstm:Ready(builder)
			radarThere(builder, 500, 300)
		end)
	end)

	-- the raids: an extractor with no light tower close enough has one owed (StaticAM:Exposed), until it is there
	describe("the tower owed to an extractor exposed", function()
		local NEAR = 430 - 261 -- the range of armllt less raidRange
		local tactictm ---@type table

		before_each(function()
			tactictm = world.ai.tactictm
			world.ai.controlam.GROUNDS.bot = { -- the enemy walks everywhere
				ready = true,
				NETWORKS = {
					Get = function()
						return 1
					end,
				},
			}
			world.ai.staticam.REACH_FROM = { 1 }
			world.ai.controlam.FootPart = function(_, i) -- the more to the east, the more toward the enemy
				return world.grid:IndexToGrid(i) / 100
			end
			world.ai.controlam.EnemyWay = function()
				return 1, 0
			end
			builder.ready, commander.ready = true, true
			needsAt(0)
		end)

		local function extractor(unitID, k)
			create(unitID, "armmex", SPOTS[k].x, SPOTS[k].z, 99)
			SgoTeam.finished(world, unitID)
			buildingstm.SPOT_STATE[k] = unitID
		end

		local function distance(k, who) -- from the place of the builder to the spot
			return math.sqrt((who.x - SPOTS[k].x) ^ 2 + (who.z - SPOTS[k].z) ^ 2)
		end

		local function owed(who) -- it is asked: the spot closest to the tower it takes, nil if none
			who = who or builder
			builderstm:release(who)
			if not builderstm:owedTower(who) then
				return nil
			end
			assert.same({ "defence", "owedTower", ids.armllt }, { who.job, who.need, who.defID })
			local best = 1
			for k = 2, #SPOTS do
				best = distance(k, who) < distance(best, who) and k or best
			end
			assert.is_true(distance(best, who) <= NEAR)
			return best
		end

		it("is made before the next extractor by who expands, of the start too, toward the enemy", function()
			extractor(501, 1)
			for _, ask in ipairs({
				function()
					return builderstm:tryOpening(builder, "expand"), builder
				end,
				function()
					return builderstm:expansionJob(builder), builder
				end,
				function()
					builder.job = "follow"
					builderstm:expandAgain()
					return true, builder
				end,
			}) do
				local took, who = ask()
				assert.is_true(took)
				assert.same({ "defence", "owedTower" }, { who.job, who.need })
				assert.is_true(distance(1, who) <= NEAR and who.x > SPOTS[1].x)
				builderstm:release(who)
			end
			create(503, "armllt", SPOTS[1].x + 100, SPOTS[1].z, 99) -- there: no more owed
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM } -- with it the fake has its towers counted
			assert.is_nil(owed(commander))
			SgoTeam.dead(world, 503) -- begun and left, or destroyed: owed again
			assert.equal(1, owed(commander))
		end)

		-- block 2: of the commander the extractor first; the builders as above
		it("is made by the commander only with no extractor to take, in the opening and after it", function()
			extractor(501, 1)
			local placementtm = world.ai.placementtm
			local Mex = placementtm.Mex
			for _, ask in ipairs({
				function()
					return builderstm:tryOpening(commander, "expand")
				end,
				function()
					commander.CARD.step = 1
					return commander:Job()
				end,
			}) do
				placementtm.Mex = Mex
				assert.is_true(ask())
				assert.equal("mex", commander.job)
				builderstm:release(commander)
				placementtm.Mex = function()
					return nil
				end
				assert.is_true(ask())
				assert.same({ "defence", "owedTower" }, { commander.job, commander.need })
				assert.is_true(distance(1, commander) <= NEAR and commander.x > SPOTS[1].x)
				builderstm:release(commander)
			end
		end)

		it("is not in the intent of an extractor", function()
			extractor(501, 1)
			assert.is_true(builderstm:tryIntent(builder, { job = "mex" }))
			assert.equal("mex", builder.job)
		end)

		it("one at a time for the team, until the one who makes it is done, dead or fled", function()
			extractor(501, 1)
			extractor(503, 3)
			assert.equal(3, owed(builder)) -- the most toward the enemy
			assert.is_nil(owed(commander))
			builder:Clear() -- done
			assert.equal(3, owed(commander))
			assert.is_nil(owed(builder))
			builderstm:leave(commander, 1, world.frame)
			assert.equal(3, owed(builder))
			builderstm:Remove(builder)
			SgoTeam.fled(world, 10, false)
			assert.equal(3, owed(commander))
		end)

		it("without a place for the first, the second; for none, the next extractor; the debt stays", function()
			extractor(501, 1)
			extractor(503, 3)
			local placementtm, shutNear, shutFar = world.ai.placementtm, false, true
			local real = placementtm.PlaceNear
			placementtm.PlaceNear = function(self, role, defID, id, UNIT, x, z, ...)
				if shutFar and x >= 700 or shutNear and x < 700 then
					return nil
				end
				return real(self, role, defID, id, UNIT, x, z, ...)
			end
			assert.equal(1, owed())
			shutNear = true
			builderstm:release(builder)
			assert.is_true(builderstm:expansionJob(builder))
			assert.equal("mex", builder.job)
			shutNear, shutFar = false, false
			assert.equal(3, owed())
		end)

		it("only within the walk of an extractor, 25 seconds of the builder", function()
			extractor(501, 1)
			builder.UNIT.speed = 1
			assert.is_nil(owed())
			builder.UNIT.speed = 40
			assert.equal(1, owed())
		end)

		it("closer to the extractor the longer the range of the raiders, from the units of the game", function()
			extractor(501, 1)
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM } -- with it the fake has its towers counted
			create(503, "armllt", SPOTS[1].x + NEAR, SPOTS[1].z, 99)
			assert.is_nil(owed())
			world.ai.armygm.raidRange = 262
			local asked ---@type number?
			world.ai.placementtm.PlaceNear = function(_, _, _, _, _, _, _, _, range)
				asked = range
			end
			assert.is_nil(owed())
			assert.equal(430 - 262, asked)
		end)

		it("not where it is not safe, nor where the army back takes no extractor", function()
			extractor(501, 1)
			local real = world.ai.controlam.SafeTo
			world.ai.controlam.SafeTo = function()
				return false
			end
			assert.is_nil(owed())
			assert.is_nil(next(world.promises)) -- the place is let go
			world.ai.controlam.SafeTo = real
			tactictm.army = "back"
			tactictm.BehindLine = function()
				return false
			end
			assert.is_nil(owed())
			tactictm.army = "line"
			assert.equal(1, owed())
		end)

		it("of the commander only in its lane and before the middle, as its extractors", function()
			extractor(501, 1)
			world.ai.controlam.FootPart = function()
				return 0.5
			end
			assert.is_nil(owed(commander))
			assert.equal(1, owed(builder))
			builderstm:release(builder)
			world.ai.controlam.FootPart = function()
				return 0.4
			end
			tactictm.InLane = function()
				return false
			end
			assert.is_nil(owed(commander))
			tactictm.InLane = function()
				return true
			end
			assert.equal(1, owed(commander))
		end)

		it("never beyond the line, where it would call a push: around the extractor", function()
			extractor(501, 1)
			tactictm.Beyond = function(_, x)
				return x > SPOTS[1].x + 60
			end
			assert.equal(1, owed())
			assert.is_true(builder.x <= SPOTS[1].x + 60)
			assert.is_false(builder.beyond)
			tactictm.Beyond = function()
				return true
			end
			assert.is_nil(owed())
		end)

		it("a place too far, of a cell just opened, is let go", function()
			extractor(501, 1)
			local RELEASED = {}
			world.ai.placementtm.PlaceNear = function()
				return 77, SPOTS[1].x + NEAR + 1, SPOTS[1].z
			end
			buildingstm.Release = function(_, key, id)
				RELEASED[#RELEASED + 1] = { key, id }
			end
			assert.is_false(builderstm:owedTower(builder))
			assert.same({ { 77, 20 }, { 77, 20 } }, RELEASED)
		end)

		it("without a place is a line towerno of the black box, once for each why until it has one", function()
			local controlam, placementtm = world.ai.controlam, world.ai.placementtm
			local PlaceNear, SafeTo = placementtm.PlaceNear, controlam.SafeTo
			local function none()
				return nil
			end
			extractor(501, 1)
			local function lines() -- the whys written since the last call
				local WHY = {}
				for _, line in ipairs(world.echoes) do
					local head = string.format(" towerno unit=501 x=%d z=%d why=", SPOTS[1].x, SPOTS[1].z)
					local _, last = line:find(head, 1, true)
					WHY[#WHY + 1] = last and line:sub(last + 1) or nil
				end
				world.echoes = {}
				return WHY
			end
			for _, bb in ipairs({ false, true }) do
				world.env.DebugGM.BLACKBOX = bb
				placementtm.PlaceNear = none
				assert.is_nil(owed())
				assert.is_nil(owed(commander)) -- in turns: one line
				assert.is_nil(owed())
				assert.same(bb and { "noplace" } or {}, lines())
				placementtm.PlaceNear, controlam.SafeTo = PlaceNear, none
				assert.is_nil(owed())
				placementtm.PlaceNear = none
				assert.is_nil(owed())
				assert.same(bb and { "unsafe" } or {}, lines())
				placementtm.PlaceNear, controlam.SafeTo = PlaceNear, SafeTo
				assert.equal(1, owed())
				assert.same({}, lines())
			end
			placementtm.PlaceNear = none -- it had one: it is written again
			assert.is_nil(owed())
			assert.same({ "noplace" }, lines())
			builder.UNIT.speed = 1 -- too far for this one: not asked, no line
			placementtm.PlaceNear, controlam.SafeTo = PlaceNear, none
			assert.is_nil(owed())
			assert.same({}, lines())
		end)

		it("comes after the energy that is missing in the opening", function()
			extractor(501, 1)
			world.ai.managementtm.OpeningJobs = function()
				return { "energyStall", "expand" }, 2
			end
			assert.is_true(builderstm:openingJob(builder, nil))
			assert.equal("energyStall", builder.need)
			builderstm:release(builder)
			world.ai.managementtm.OpeningJobs = function()
				return { "expand" }, 1
			end
			assert.is_true(builderstm:openingJob(builder, nil))
			assert.equal("owedTower", builder.need)
		end)
	end)

	describe("a nano turret", function()
		it("patrols where it stands when it is built, to a point 32 away, and again when it is idle", function()
			local unit = SgoTeam.place(world, 700, "armnanotc", 1, 400, 360)
			unit.beingBuilt = true
			local nano = SgoTeam.behaviour(world, 700, "NanosB")
			assert.is_nil(orderOf(700))
			unit.beingBuilt = nil
			nano:OwnerBuilt()
			assert.are.same({ CMD.PATROL, 368, 360 }, { orderOf(700) })
			nano:OwnerIdle()
			assert.are.equal(2, #world.orders)
			assert.matches("^%[SGO idle%] nano team=1 unit=700 name=armnanotc frame=0$", world.echoes[1])
		end)

		it("that was there before the AI, or given, patrols when the framework says it is built", function()
			SgoTeam.place(world, 700, "armnanotc", 1, 400, 360)
			local nano = SgoTeam.behaviour(world, 700, "NanosB")
			assert.are.equal(0, #world.orders) -- one way for all: OwnerBuilt
			nano:OwnerBuilt()
			assert.are.same({ CMD.PATROL, 368, 360 }, { orderOf(700) })
		end)
	end)

	describe("the lab", function()
		it("is noted when it is finished, with no order: LabsTM makes the builders", function()
			commander:OwnerBuilt()
			create(600, "armlab", 432, 432, 10)
			local orders = #world.orders
			SgoTeam.finished(world, 600)
			assert.are.equal(orders, #world.orders)
			assert.equal(600, builderstm:closestLab(true, 0, 0))
			assert.is_not_nil(builderstm.labFrame)
		end)

		it("given finished is among the labs, not noted; given unfinished, once finished", function()
			commander:OwnerBuilt()
			SgoTeam.place(world, 600, "armlab", 1, 432, 432).given = true
			SgoTeam.given(world, 600, SgoTeam.TEAM + 1)
			assert.equal(600, builderstm:closestLab(true, 0, 0))
			assert.is_nil(builderstm.labFrame)
			local LAB = SgoTeam.place(world, 601, "armlab", 1, 632, 432)
			LAB.given, LAB.beingBuilt = true, true
			SgoTeam.given(world, 601, SgoTeam.TEAM + 1)
			assert.equal(601, builderstm:closestLab(false, 632, 432))
			SgoTeam.finished(world, 601)
			assert.equal(601, builderstm:closestLab(true, 632, 432))
			assert.is_nil(builderstm.labFrame)
		end)
	end)

	describe("the buildings of ours under way, from the register", function()

		it("place the nano turret by the lab finished first, else by the one under way, else the base", function()
			local baseX, baseZ = world.ai.buildingstm:BaseCentre()
			local function centre()
				return { world.ai.alliesam:NanoCentre(SgoTeam.TEAM, baseX, baseZ) }
			end
			assert.same({ baseX, baseZ, false }, centre())
			create(600, "armlab", 900, 600)
			assert.same({ 900, 600, true }, centre())
			create(601, "armlab", 1200, 600)
			SgoTeam.finished(world, 601)
			assert.same({ 1200, 600, true }, centre())
		end)
	end)

	describe("a builder given", function()
		it("gets a job when the framework says it is built, as one of ours", function()
			energyFine()
			commander:OwnerBuilt()
			SgoTeam.place(world, 20, "armck", 1, 200, 200).given = true
			local given = SgoTeam.behaviour(world, 20)
			SgoTeam.given(world, 20, SgoTeam.TEAM + 1)
			assert.is_nil(orderOf(20))
			given:OwnerBuilt()
			assert.is_not_nil(given.job)
			assert.is_not_nil(orderOf(20))
		end)
	end)

	describe("the places of the jobs, one builder after the other", function()
		local GOT ---@type table[]

		-- a new builder at the cell X, Z tries the job: what it took, and its last order
		local function job(unitID, X, Z, try, ...)
			SgoTeam.place(world, unitID, "armck", cell(X, Z))
			local other = SgoTeam.behaviour(world, unitID)
			local took = builderstm[try](builderstm, other, ...)
			GOT[#GOT + 1] = { try, took, other.key or "none", orderOf(unitID) }
		end

		it("are these, of every kind of try", function()
			energyFine()
			GOT = {}
			job(30, 3, 3, "tryMex")
			job(31, 1, 1, "tryMex", 300, 300, 400)
			job(32, 3, 1, "tryMex")
			job(33, 3, 3, "tryMex")
			job(34, 3, 3, "tryTower")
			job(35, 2, 3, "tryPlace", "llt", ids.armllt, "mix")
			job(36, 2, 3, "tryBuildpower", {})
			job(37, 1, 2, "tryBuildpower", {})
			assert.are.same({
				{ "tryMex", true, -3, -ids.armmex, 1000, 700 }, -- the free spot closest to each (order 42)
				{ "tryMex", true, -1, -ids.armmex, 300, 300 }, -- the opening: by 300, 300
				{ "tryMex", true, -2, -ids.armmex, 500, 300 },
				{ "tryMex", false, "none" },
				{ "tryTower", true, 1359, -ids.armllt, 376, 376 },
				{ "tryPlace", true, 1360, -ids.armllt, 392, 376 },
				{ "tryBuildpower", false, "none" }, -- order 58: no lab, no cell of the energy: none
				{ "tryBuildpower", false, "none" },
			}, GOT)
		end)
	end)

	describe("the jobs of the intents and of the opening, one builder after the other", function()
		local GOT, CALLS ---@type table[], string[]

		-- the questions to PlacementTM, StaticTM and LabsTM are written in CALLS: the name, the numbers and the strings
		local function spy(module, NAMES)
			for _, name in ipairs(NAMES) do
				local original = module[name]
				module[name] = function(self, ...)
					local ARGS = {}
					for k = 1, select("#", ...) do
						local value = select(k, ...)
						local kind = type(value)
						ARGS[k] = (kind == "number" or kind == "string") and tostring(value) or kind
					end
					CALLS[#CALLS + 1] = name .. "(" .. table.concat(ARGS, ",") .. ")"
					return original(self, ...)
				end
			end
		end

		-- a new builder at the cell X, Z tries the job (of an intent, or of the opening with opening): what it took,
		-- its last order and the questions it asked
		local function try(unitID, X, Z, job, opening)
			CALLS = {}
			SgoTeam.place(world, unitID, "armck", cell(X, Z))
			local other = SgoTeam.behaviour(world, unitID)
			local took ---@type boolean
			if opening then
				took = builderstm:tryOpening(other, job)
			else
				local INTENT ---@type table?
				for _, module in ipairs({ world.ai.managementtm, world.ai.labstm }) do
					for _, RECORD in ipairs(module:Intents()) do
						INTENT = INTENT or RECORD.job == job and RECORD or nil
					end
				end
				took = builderstm:tryIntent(other, INTENT)
			end
			local command, x, z = orderOf(unitID)
			GOT[#GOT + 1] =
				{ job, took and true or false, other.key or "none", command, x, z, table.concat(CALLS, " ") }
		end

		it("are these, of every job", function()
			armckLabs()
			energyFine()
			GOT = {}
			spy(world.ai.placementtm, {
				"Place",
				"LabPlace",
				"PlaceNear",
				"Mex",
				"Mex2",
				"NearBase",
			})
			spy(world.ai.alliesam, { "NanoCentre" })
			spy(statictm, { "BaseTower", "PlaceWithin" })
			spy(world.ai.labstm, { "NewLab", "T2Lab", "T2LabTaken" })
			local INTENT_JOBS = {
				"mex",
				"buildpower",
				"energy",
				"lab",
				"t2lab",
				"storage",
				"mstorage",
				"converter",
			}
			local OPENING_JOBS = {
				"startMex",
				"startEnergy",
				false, -- gone, as in the other list
				"energyShort",
				false,
				false,
				"nano",
				"lab",
				"assistLab",
				"assistNano",
				"expand",
				"llt",
				"baseRadar",
			}
			local unitID = 40
			for _, job in ipairs(INTENT_JOBS) do
				-- the ones gone keep their numbers, so the others their places: the defence before the lab (order 91), the
				-- three of level 2 before the storage (order 89)
				unitID = unitID + (job == "storage" and 4 or job == "lab" and 2 or 1)
				local n = unitID - 40
				try(unitID, 1 + n % 3, 1 + math.floor(n / 3) % 3, job, false)
			end
			for n, job in ipairs(OPENING_JOBS) do
				unitID = unitID + 1
				if job then
					try(unitID, 1 + n % 3, 1 + math.floor(n / 3) % 3, job, true)
				end
			end
			assert.are.same({
				{ "mex", true, -1, -3, 300, 300, "Mex(table,3,nil,nil,nil)" },
				{ "buildpower", false, "none", nil, nil, nil, "NanoCentre(1,384,384)" }, -- order 58: no lab, no cell of the energy
				{ "energy", true, 1281, -4, 360, 312, "Place(solar,4,43,table)" }, -- a helper (order 49): a cell of its own (order 58: no nano cell before it)
				{ "lab", false, "none", nil, nil, nil, "NewLab()" },
				{
					"t2lab",
					true,
					257,
					-26,
					168,
					88,
					"T2Lab() LabPlace(26,table) Place(lab,26,46,table) T2LabTaken(table,26,table)",
				},
				{ "storage", true, 518, -11, 176, 368, "NearBase(mix,11,table) PlaceNear(mix,11,50,table,384,384)" },
				{ "mstorage", true, 522, -14, 224, 384, "NearBase(mix,14,table) PlaceNear(mix,14,51,table,384,384)" },
				{ "converter", true, 523, -15, 224, 416, "NearBase(mix,15,table) PlaceNear(mix,15,52,table,384,384)" },
				{ "startMex", true, -2, -3, 500, 300, "Mex(table,3,384,128,1000)" },
				{ "startEnergy", true, 1282, -4, 440, 312, "Place(solar,4,54,table)" },
				{ "energyShort", false, "none", nil, nil, nil, "" },
				{ "nano", true, 1285, -12, 456, 376, "NanoCentre(1,384,384)" }, -- order 58: a cell of the energy
				{ "lab", true, 769, -5, 192, 576, "LabPlace(5,table) Place(lab,5,60,table)" },
				{ "assistLab", false, "none", nil, nil, nil, "" },
				{ "assistNano", true, "none", 25, 59, nil, "" },
				{ "expand", true, -3, -3, 1000, 700, "Mex(table,3,nil,nil,nil)" },
				{ "llt", true, 258, 10, 8, 384, "BaseTower(table)" },
				{ "baseRadar", true, 524, 10, 264, 384, "NearBase(mix,16,table) PlaceNear(mix,16,65,table,384,384)" },
			}, GOT)
		end)
	end)

	describe("the enemy and the front of the static (orders 33, 36, 39)", function()
		it("pushRadar: just behind the front point closest to the next spot not known, if it covers it", function()
			local tactictm = world.ai.tactictm
			world.ai.enemyam.STARTS = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }
			world.unknown = { [world.grid:RawPosToIndex(1000, 700)] = true } -- the spot 3, past our side
			tactictm.Line = function()
				return { 700 }, { 600 }, 1
			end
			local x, z = world.ai.placementtm:pushRadar(ids.armrad, 1000)
			assert.is_true(x <= 700 and z <= 600 and x > 600) -- toward the base, by the radius
			assert.is_nil(world.ai.placementtm:pushRadar(ids.armrad, 200)) -- it does not cover the spot from there
			world.unknown = {}
			assert.is_nil(world.ai.placementtm:pushRadar(ids.armrad, 1000)) -- known: no radar of the push
			local seen = 0 -- block 2: how many frames ago
			world.ai.scoutedam.Known = function(_, i, age)
				return i ~= world.grid:RawPosToIndex(1000, 700) or seen <= age
			end
			assert.is_nil(world.ai.placementtm:pushRadar(ids.armrad, 1000))
			seen = 1
			assert.equal(x, (world.ai.placementtm:pushRadar(ids.armrad, 1000))) -- no more in sight: a place at once
		end)

		-- order 91 (pandaro): the antiair in the base and at the front, from the first plane seen, by every builder
		describe("AntiairJob", function()
			local inBase, AIR ---@type boolean, table
			before_each(function()
				inBase = true
				AIR = world.DEFS[ids.armrl]
				AIR.RANGE.A = 300
				statictm.byCost = function(_, _, layer)
					return layer == "A" and { ids.armrl } or {}
				end
				builderstm.InBase = function()
					return inBase
				end
				world.ai.tactictm.Line = function() -- 300 behind it toward the base (384, 384): 600, 384
					return { 900 }, { 384 }, 1
				end
				world.ai.tactictm.BehindLine = function()
					return true
				end
			end)

			local function within(x, z)
				return (builder.x - x) ^ 2 + (builder.z - z) ^ 2 <= AIR.RANGE.A ^ 2
			end

			it("no plane ever seen: no tower", function()
				assert.is_false(builderstm:AntiairJob(builder))
				inBase = false
				assert.is_false(builderstm:AntiairJob(builder))
				builderstm:assign(builder)
				assert.are_not.equal(ids.armrl, builder.defID)
			end)

			it("a plane seen and then gone: the tower of the base anyway, before the other jobs", function()
				world.airThreat, world.airThreatWhy, world.enemies = 50, "plane", {}
				world.frame = 9000
				assert.equal(0, (world.ai.enemyam:GunshipMetal()))
				builderstm:assign(builder)
				assert.same({ "defence", ids.armrl, "antiair:base" }, { builder.job, builder.defID, builder.need })
				assert.is_true(within(384, 384))
				assert.is_nil(statictm:airBase(ecoBuilder)) -- its builder goes there
			end)

			it("a plane seen and then gone: the tower of the front anyway, its range behind the line", function()
				world.airThreat, world.airThreatWhy, world.enemies = 50, "plane", {}
				world.frame, inBase = 9000, false
				builderstm:assign(builder)
				assert.same({ "defence", ids.armrl, "antiair:line" }, { builder.job, builder.defID, builder.need })
				assert.is_true(within(600, 384))
			end)

			it("a builder of the base with nothing to do there goes to the front; not the eco", function()
				world.airThreat = 50
				SgoTeam.place(world, 80, "armrl", cell(2, 2)) -- 384, 384: 216 from the point of the front
				AIR.RANGE.A = 200 -- 700, 384
				assert.equal("line", (statictm:Antiair(builder)))
				builder.post = "eco"
				assert.is_nil(statictm:Antiair(builder))
			end)

			it("in the base the next dearer one, if the income holds it; the light one always", function()
				local BIG = 9999
				world.DEFS[BIG] =
					{ defId = BIG, name = "big", metalCost = 400, techLevel = 1, RANGE = { A = 500, G = 0 } }
				world.ai.armygm.DEFS[BIG] = world.DEFS[BIG]
				statictm.byCost = function()
					return { ids.armrl, BIG }
				end
				builderstm.mayDefend = function()
					return true
				end
				local income = 0
				world.ai.economytm.Now = function()
					return income
				end
				assert.equal(ids.armrl, (statictm:airBase(builder)))
				SgoTeam.place(world, 80, "armrl", cell(2, 2))
				assert.is_nil(statictm:airBase(builder))
				income = 20 -- a twentieth of its cost
				assert.equal(BIG, (statictm:airBase(builder)))
				ecoBuilder.job, ecoBuilder.defID, ecoBuilder.x, ecoBuilder.z = "defence", BIG, 400, 400
				assert.is_nil(statictm:airBase(builder))
			end)

			it(
				"at the front the point closest to the builder without one, a point with no place left a minute",
				function()
					world.airThreat, inBase = 50, false
					world.ai.tactictm.Line = function()
						return { 900, 384 }, { 384, 900 }, 2 -- the points 600, 384 and 384, 600
					end
					local x, z = select(2, statictm:airFront(builder, 384, 700))
					assert.same({ 384, 600 }, { x, z })
					statictm.PlaceWithin = function() end
					assert.is_nil(statictm:Antiair(builder)) -- from 640, 640: as close, the first, no place
					x, z = select(2, statictm:airFront(builder, 600, 384))
					assert.same({ 384, 600 }, { x, z }) -- the other
					world.frame = world.frame + 1800
					x, z = select(2, statictm:airFront(builder, 600, 384))
					assert.same({ 600, 384 }, { x, z })
				end
			)

			it("ahead of the line none", function()
				world.airThreat, inBase = 50, false
				world.ai.tactictm.BehindLine = function()
					return false
				end
				assert.is_nil(statictm:Antiair(builder))
			end)

			it(
				"none where the builder would flee, in a cell open already too: the point left a minute (order 95)",
				function()
					world.airThreat, inBase = 50, false
					world.ai.tactictm.Line = function()
						return { 1200 }, { 900 }, 1
					end
					SgoTeam.place(world, 80, "armllt", 1, 936, 600) -- its cell is of the outposts
					local where, key, _, x, z = statictm:Antiair(builder)
					assert.equal("line", where)
					buildingstm:Release(key, 20)
					local TOWER = { category = "turret", metalCost = 5000, RANGE = { G = 300 } }
					world.ai.enemyam.STATICS[801] = { UNIT = TOWER, POS = { x = x, z = z } }
					world.threat[world.grid:RawPosToIndex(x, z)] = 85
					builderstm:flee(world.frame) -- the base looked at
					assert.same({ false, true }, { builderstm.homeFired, (builderstm:fleesAt(builder, x, z, 1)) })
					local orders = #world.orders
					assert.is_false(builderstm:AntiairJob(builder))
					world.ai.enemyam.STATICS[801], world.threat = nil, {}
					assert.is_false(builderstm:AntiairJob(builder))
					assert.equal(orders, #world.orders)
					world.frame = world.frame + 1800
					assert.is_true(builderstm:AntiairJob(builder))
					assert.same({ key, x, z }, { builder.key, builder.x, builder.z }) -- the place was free
				end
			)

			it("an eco keeps it (order 14bis: it leaves the other towers)", function()
				world.airThreat = 50
				eco20()
				assert.is_true(builderstm:AntiairJob(builder))
				assert.is_false(builderstm:ecoDrop(builder))
				builder:Build("defence", -9, ids.armllt, 1000, 700)
				assert.is_false(builder.antiair)
			end)
		end)

		-- order 54: with the breach open almost always, a static looks at the radar between two urgent towers
		it("staticJob: after an urgent tower the radar first, the urgent again without a radar to make", function()
			local CALLS, radar = {}, true
			builderstm.frontNano = function()
				return false
			end
			builderstm.frontTower = function(_, _, urgent)
				CALLS[#CALLS + 1] = urgent and "hole" or "tower"
				return urgent
			end
			world.energy = 0 -- block 2, RAD-2: no limit of energy on a radar
			builderstm.staticRadar = function()
				CALLS[#CALLS + 1] = "radar"
				return radar
			end
			for _ = 1, 3 do
				assert.is_true(builderstm:staticJob(builder))
			end
			radar = false
			assert.is_true(builderstm:staticJob(builder))
			assert.same({ "hole", "radar", "hole", "radar", "hole" }, CALLS)
		end)

		-- order 39: the towers of the ground of a static on the cells of our section of the front
		describe("frontTower", function()
			local income
			before_each(function()
				income = 22 -- 440 / 20: it holds every one
				world.ai.economytm.Now = function(_, resource, what)
					return resource == "metal" and what == "income" and income or 0
				end
				statictm.byCost = function()
					return { ids.armllt, ids.armbeamer, ids.armhlt }
				end
				world.env.DebugGM.BLACKBOX = true
				world.ai.tactictm.LineCells = function()
					return { cell(3, 2), cell(3, 3) }, 2
				end
				world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
				builder.ready = true
			end)

			local function placed()
				return { builder.defID, world.grid:RawPosToIndex(builder.x, builder.z), builder.need }
			end

			it(
				"puts the cheapest in the hole of the builder, inside the cell; a hole covered is no more one; the longest near",
				function()
					income = 5 -- it holds only the armllt
					assert.is_true(builderstm:frontTower(builder, true))
					assert.same({ ids.armllt, cell(3, 3), "static:hole" }, placed())
					-- the tower that the builder goes to make covers its cell: the next hole
					assert.equal(85, world.ai.alliesam:CellDefence(SgoTeam.TEAM, cell(3, 3)))
					builder:Clear()
					world.cover[cell(3, 3)] = 100
					builder.defID, builder.x = nil, nil
					income = 22
					assert.is_true(builderstm:frontTower(builder, true))
					-- order 50: a cell from the builder, near by the range of the tower: the armhlt the nearest
					assert.same({ ids.armhlt, cell(3, 2), "static:hole" }, placed())
				end
			)

			-- order 44: the vote
			local function voted(defID, i) -- the pair voted, nil if none
				for n = 1, statictm.voteCount do
					local V = statictm.VOTES[n]
					if V.defID == defID and V.i == i then
						return V
					end
				end
			end

			it(
				"with no urgent pair none first; then the best vote: of two as voted the dearest the income holds",
				function()
					world.cover[cell(3, 3)], world.cover[cell(3, 2)] = 300, 100
					assert.is_false(builderstm:frontTower(builder, true))
					assert.is_true(builderstm:frontTower(builder, false))
					assert.same({ ids.armhlt, cell(3, 3), "static:tower" }, placed())
					local LINE = world.echoes[#world.echoes]
					local text = "towervote def=armhlt cell=%d line=1.00 breach=0 choke=0.00 middle=0.00 fort=0.00"
						.. " near=1.00 nano=0 tread=0.00 balance=0.00 mex=0.00 last=0.00 post=expansion vote=2.00 urgent=false second=armbeamer:%d:2.00"
					assert.truthy(string.find(LINE, string.format(text, cell(3, 3), cell(3, 3)), 1, true))
					-- the line (order 50): 1 on the section, 1 - 256 / range a cell away; near the same from the builder, in 3, 3
					income = 11 -- it holds the armbeamer, not the armhlt
					builder.job, builder.defID, builder.x = nil, nil, nil -- no big one under way (bigBlocked)
					statictm:Vote(builder)
					assert.near(1 - 256 / 430, voted(ids.armllt, cell(2, 3)).line, 1e-9)
					assert.near(1 - 256 / 430, voted(ids.armllt, cell(2, 3)).near, 1e-9)
					assert.near(2 - 512 / 430, voted(ids.armllt, cell(2, 3)).score, 1e-9)
					local ORDER = {} -- of the same vote: the dearer it holds
					for n = 1, 2 do
						ORDER[n] = statictm.VOTES[n].defID
					end
					assert.same({ ids.armbeamer, ids.armllt }, ORDER)
					assert.is_nil(voted(ids.armhlt, cell(3, 3)))
				end
			)

			it("a tower that the income does not hold is not voted if a cheaper one is held (order 95)", function()
				local function types(onlyDefID) -- the towers voted, the cheapest first
					statictm:Vote(builder, onlyDefID)
					local IN = {}
					for n = 1, statictm.voteCount do
						IN[statictm.VOTES[n].defID] = true
					end
					return { IN[ids.armllt] == true, IN[ids.armbeamer] == true, IN[ids.armhlt] == true }
				end
				income = 5
				assert.same({ true, false, false }, types())
				assert.same({ false, false, true }, types(ids.armhlt)) -- asked alone: no other is held
				income = 10
				assert.same({ true, true, false }, types())
				income = 22
				assert.same({ true, true, true }, types())
				income = 4 -- it holds none: every one, the cheaper first of two as voted
				assert.same({ true, true, true }, types())
				assert.is_false(statictm.VOTES[1].holds)
				income = 22
				statictm.BIG[1] = { id = 700, need = 5, defID = ids.armhlt } -- one under way: held, but not to be made
				assert.same({ true, false, false }, types())
				statictm.BIG[1] = nil
			end)

			-- order 50: the line and near, 1 on the line, 0.5 at half the range of the tower voted, 0 at its range
			it("line and near: 1, 0.5 at half the range, 0 at the range, by the range of the tower voted", function()
				local LLT, HLT = world.DEFS[ids.armllt].RANGE, world.DEFS[ids.armhlt].RANGE -- shared: given back at the end
				local llt, hlt = LLT.G, HLT.G
				LLT.G, HLT.G = 512, 1024
				statictm:Vote(builder) -- the builder in 3, 3, on the section
				assert.same({ 1, 1, 1, 1 }, {
					voted(ids.armllt, cell(3, 3)).line,
					voted(ids.armllt, cell(3, 3)).near,
					voted(ids.armhlt, cell(3, 3)).line,
					voted(ids.armhlt, cell(3, 3)).near,
				})
				assert.same({ 0.5, 0.5, 0.75, 0.75 }, { -- a cell away
					voted(ids.armllt, cell(2, 3)).line,
					voted(ids.armllt, cell(2, 3)).near,
					voted(ids.armhlt, cell(2, 3)).line,
					voted(ids.armhlt, cell(2, 3)).near,
				})
				assert.same({ 0, 0, 0.5, 0.5 }, { -- two cells away
					voted(ids.armllt, cell(1, 3)).line,
					voted(ids.armllt, cell(1, 3)).near,
					voted(ids.armhlt, cell(1, 3)).line,
					voted(ids.armhlt, cell(1, 3)).near,
				})
				HLT.G = 256 -- the candidates within the longest range: a cell from the section
				statictm.byCost = function()
					return { ids.armhlt }
				end
				statictm:Vote(builder)
				local voted2, voted1 = voted(ids.armhlt, cell(2, 3)) ~= nil, voted(ids.armhlt, cell(1, 3)) ~= nil
				if not voted2 or voted1 then
					LLT.G, HLT.G = llt, hlt
				end
				assert.same({ true, false }, { voted2, voted1 })
				local LINE = voted(ids.armhlt, cell(2, 3))
				LLT.G, HLT.G = llt, hlt
				assert.same({ 0, 0 }, { LINE.line, LINE.near })
			end)

			-- order 59 (pandaro): at most a cell ahead of the line
			it("a cell past the line only on it or next to it by a side; behind any; the push as before", function()
				world.ai.tactictm.LineCells = function() -- the section on 2, 2; behind the column 1
					return { cell(2, 2) }, 1
				end
				world.ai.tactictm.BehindLine = function(_, x)
					return x < 256
				end
				statictm.byCost = function()
					return { ids.armhlt }
				end
				local HLT = world.DEFS[ids.armhlt].RANGE
				local hlt = HLT.G
				HLT.G = 1024
				local function candidates()
					statictm:Vote(builder)
					local IN = {}
					for _, i in ipairs(statictm.VOTE_CELLS) do
						IN[i] = true
					end
					return { IN[cell(2, 2)], IN[cell(3, 2)], IN[cell(4, 2)], IN[cell(3, 3)], IN[cell(1, 3)] }
				end
				local limited = candidates()
				builder.pairPush = true -- the tower of the push
				local free = candidates()
				builder.pairPush, HLT.G = false, hlt
				-- on it, a side ahead, two ahead, across a corner, behind
				assert.same({ true, true, nil, nil, true }, limited)
				assert.same({ true, true, true, true, true }, free)
			end)

			-- order 60: the commander with the army, only the cells of its area
			it("with an area, the cells whose middle is out of it are never candidates", function()
				world.ai.tactictm.LineCells = function()
					return { cell(2, 2) }, 1
				end
				statictm.byCost = function()
					return { ids.armhlt }
				end
				local HLT = world.DEFS[ids.armhlt].RANGE
				local hlt = HLT.G
				HLT.G = 1024
				builder.pairPush = true -- no limit of the line
				local POS = world.grid.CELLS[cell(2, 2)].POS
				statictm.voteAreaX, statictm.voteAreaZ, statictm.voteAreaR = POS.x, POS.z, 300
				statictm:Vote(builder)
				statictm.voteAreaR, builder.pairPush, HLT.G = nil, false, hlt
				local IN, VOTED = {}, {}
				for _, i in ipairs(statictm.VOTE_CELLS) do
					IN[i] = true
				end
				for n = 1, statictm.voteCount do
					VOTED[statictm.VOTES[n].i] = true
				end
				-- on it, a side (256), two sides (512), across a corner (362)
				assert.same({ true, true }, { IN[cell(2, 2)], IN[cell(3, 2)] })
				assert.same({ nil, nil, nil }, { IN[cell(4, 2)], IN[cell(3, 3)], IN[cell(1, 1)] })
				assert.same({ nil, nil }, { VOTED[cell(4, 2)], VOTED[cell(3, 3)] })
			end)

			-- order 49: where we fortified, for every tower; order 50: by who may fire there
			it(
				"fort: the metal of our towers that may fire at the cell over the most of the candidates; 0 without",
				function()
					statictm:Vote(builder)
					assert.same({ 0, 0 }, { voted(ids.armllt, cell(3, 3)).fort, voted(ids.armhlt, cell(4, 3)).fort })
					SgoTeam.place(world, 901, "armllt", 1, 640, 640) -- 85, range 430, on the centre of 3, 3
					statictm:Vote(builder)
					assert.same({ 1, 1, 1 }, {
						voted(ids.armllt, cell(3, 3)).fort,
						voted(ids.armhlt, cell(3, 3)).fort,
						voted(ids.armllt, cell(2, 3)).fort, -- 256 away
					})
					assert.near((516 - 512) / 86, voted(ids.armllt, cell(1, 3)).fort, 1e-9) -- 512 away, 1.2 times the range 430 is 516
					SgoTeam.place(world, 902, "armhlt", 1, 128, 640) -- 440, range 620, on the centre of 1, 3
					statictm:Vote(builder)
					local most = 85 + 440 -- in 2, 3 and 3, 3, within both ranges
					assert.near(1, voted(ids.armllt, cell(3, 3)).fort, 1e-9)
					assert.near(85 / most, voted(ids.armllt, cell(4, 3)).fort, 1e-9) -- 768 from the armhlt: past 744
					assert.near((440 + 85 * (516 - 512) / 86) / most, voted(ids.armllt, cell(1, 3)).fort, 1e-9)
				end
			)

			-- order 51: a nano turret of ours finished within its build distance (400) of the centre of the cell
			it("nano: 1 with a nano turret in reach, 0 out of it or under way; two count 1", function()
				local nanos = function() -- the item nano of the armllt in the cells 3, 3, 2, 3 and 1, 3
					statictm:Vote(builder)
					return {
						voted(ids.armllt, cell(3, 3)).nano,
						voted(ids.armllt, cell(2, 3)).nano,
						voted(ids.armllt, cell(1, 3)).nano,
					}
				end
				assert.same({ 0, 0, 0 }, nanos())
				SgoTeam.place(world, 901, "armnanotc", 1, 640, 640).beingBuilt = true -- under way
				assert.same({ 0, 0, 0 }, nanos())
				world.units[901].beingBuilt = nil -- finished: 0, 256 and 512 away
				assert.same({ 1, 1, 0 }, nanos())
				local before = voted(ids.armllt, cell(3, 3)).score
				SgoTeam.place(world, 902, "armnanotc", 1, 128, 640) -- two
				assert.same({ 1, 1, 1 }, nanos())
				assert.equal(before, voted(ids.armllt, cell(3, 3)).score)
			end)

			-- order 50: who may fire there (reachPart, MetalAt)
			it(
				"who may fire: within the range, at 1.1, at 1.2 times and past it; an enemy tower; a dot of the radar",
				function()
					local part = statictm.ReachPart
					assert.same(
						{ 1, 0.5, 0, 0 },
						{ part(400, 300 ^ 2), part(400, 440 ^ 2), part(400, 480 ^ 2), part(400, 600 ^ 2) }
					)
					assert.equal(0, part(0, 0))
					local LIST, STATICS = world.ai.enemyam.LIST, world.ai.enemyam.STATICS
					STATICS[801] = { UNIT = world.DEFS[ids.armllt], POS = { x = 640, z = 640 } } -- an enemy tower, 85, range 430
					LIST[1] = { x = 640, z = 1540, layer = "G" } -- a dot: 50, range 600
					STATICS[802] = { UNIT = world.DEFS[ids.armllt], POS = { x = 3000, z = 3000 } } -- too far
					STATICS[803] = { UNIT = world.DEFS[ids.armrl], POS = { x = 640, z = 640 } } -- only against the air
					STATICS[804] = { UNIT = world.DEFS[ids.armmex], POS = { x = 640, z = 640 } } -- no weapon
					local foes, ours = world.ai.controlam:MetalAt(640, 640)
					assert.same({ 85, 0 }, { foes, ours }) -- the dot 900 away: past 1.2 times 600
					SgoTeam.place(world, 901, "armhlt", 1, 640 + 682, 640) -- of ours, 440, range 620: 1.1 times
					world.ai.alliesam.ALL[#world.ai.alliesam.ALL + 1] = {
						id = 901,
						team = SgoTeam.TEAM,
						UNIT = world.DEFS[ids.armhlt],
						x = 640 + 682,
						z = 640,
						finished = true,
					}
					foes, ours = world.ai.controlam:MetalAt(640, 640)
					assert.near(220, ours, 1e-9)
				end
			)

			-- order 63: the gunships enter the balance of the flight of the builders
			it("who may fire: a gunship by its range on the ground and its metal, not a fighter", function()
				local LIST = world.ai.enemyam.LIST
				LIST[1] = { UNIT = world.DEFS[ids.armthund], x = 640, z = 640 } -- 145, range 180 on the ground
				LIST[2] = { UNIT = world.DEFS[ids.armfig], x = 640, z = 640 }
				assert.equal(145, (world.ai.controlam:MetalAt(640, 640)))
			end)

			it("fort: an advanced zone fortified wins over an empty wing, the rest the same", function()
				world.ai.tactictm.LineCells = function()
					return { cell(4, 2), cell(1, 3) }, 2
				end
				world.units[20].x, world.units[20].z = 384, 128 -- the builder as far from both: 2, 1
				SgoTeam.place(world, 901, "armllt", 1, 1000, 300) -- 936 from the centre of 1, 3
				statictm:Vote(builder)
				local fortified, wing = voted(ids.armllt, cell(4, 2)), voted(ids.armllt, cell(1, 3))
				assert.same({ 1, 0, wing.line }, { fortified.fort, wing.fort, fortified.line })
				assert.near(wing.near, fortified.near, 1e-9)
				assert.equal(1, fortified.score - wing.score)
			end)

			it(
				"the breach: the path of StaticAM to our base out of it, open while no tower covers it; urgent",
				function()
					world.cover[cell(3, 3)], world.cover[cell(3, 2)] = 300, 300 -- no cell of the section without defence
					world.ai.controlam.groundOf = function() -- the ground of a bot linked, every cell on its network
						return { mtype = "bot" }
					end
					world.ai.controlam.NearNetwork = function(_, _, i)
						return i
					end
					world.breaches[cell(2, 2)] = { cell(4, 1), cell(4, 2), cell(3, 2), cell(2, 2) }
					world.inBases = function(x)
						return x < 512
					end
					assert.is_true(builderstm:frontTower(builder, true))
					assert.equal("static:hole", builder.need)
					assert.truthy(string.find(world.echoes[#world.echoes], "breach=1 choke", 1, true))
					assert.equal(3, statictm.BREACH.count)
					statictm:lookLine(1800) -- the tower promised covers it now
					assert.truthy(
						string.find(
							world.echoes[#world.echoes - 1],
							"towerlook path=1 breach=0 chokes=0 open=0",
							1,
							true
						)
					)
					builder.job, builder.defID, builder.x = nil, nil, nil
					SgoTeam.place(world, 904, "armllt", 1, 896, 128) -- covers the first cell: closed
					assert.is_false(builderstm:frontTower(builder, true))
					assert.equal(0, statictm.BREACH.count)
					world.breaches[cell(2, 2)] = nil
					statictm:lookLine(3600)
					assert.truthy(string.find(world.echoes[#world.echoes - 1], "towerlook path=0 breach=0", 1, true))
				end
			)

			-- order 54: the free paths to every base of the alliance, each team its part in its lane
			it(
				"the breach: the part in our lane of a free path to the base of an ally; a path covered now is closed",
				function()
					world.inBases = function(x)
						return x > 900 -- the base of the ally at the east
					end
					world.lanes = {}
					for X = 1, 4 do
						world.lanes[cell(X, 3)] = 0 -- our lane: the first two rows
					end
					local staticam = world.ai.staticam
					local function breach()
						return staticam:OpenBreach(SgoTeam.TEAM)
					end
					world.breaches[cell(4, 3)] = { cell(1, 1), cell(2, 2), cell(3, 3), cell(4, 3) } -- to the ally
					world.breaches[cell(4, 1)] = { cell(1, 1), cell(2, 1), cell(3, 1), cell(4, 1) } -- to us
					assert.equal(5, breach().count) -- 1, 1 once, 2, 2, 2, 1, 3, 1, 4, 1; not 3, 3
					SgoTeam.place(world, 904, "armllt", 1, 1152, 128) -- covers 4, 1 only: the path to us is closed
					assert.equal(2, breach().count)
					assert.same({ 128, 384 }, { breach().X[1], breach().X[2] })
					assert.is_true(breach().free)
					world.breaches = {}
					assert.same({ 0, false }, { breach().count, breach().free })
				end
			)

			-- order 54: the cells of the section where the enemy was seen passing, not covered
			it("tread: the best share of the most of the cells of the section not covered the tower covers", function()
				world.ai.tactictm.LineCells = function()
					return { cell(1, 2), cell(4, 2) }, 2
				end
				world.treads[cell(1, 2)], world.treads[cell(4, 2)] = 100, 50
				statictm:Vote(builder)
				assert.same({ 1, 0.5, 1 }, {
					voted(ids.armllt, cell(2, 2)).tread, -- 1, 2 only
					voted(ids.armllt, cell(3, 2)).tread, -- 4, 2 only
					voted(ids.armhlt, cell(3, 2)).tread, -- both: the best
				})
				local V = voted(ids.armllt, cell(2, 2))
				assert.near(V.line + V.breach + V.choke + V.middle + V.fort + V.near + V.nano + 1, V.score, 1e-9)
				SgoTeam.place(world, 905, "armllt", 1, 128, 640) -- covers 1, 2: it counts no more
				statictm:Vote(builder)
				assert.same({ 0, 1 }, { voted(ids.armllt, cell(2, 2)).tread, voted(ids.armllt, cell(3, 2)).tread })
				world.treads = {}
				statictm:Vote(builder)
				assert.equal(0, voted(ids.armhlt, cell(3, 2)).tread)
			end)

			it("the choke: the part of the width of a neck of our lane in range, while no tower covers it", function()
				SgoTeam.zones(world, { { x = 384, z = 384 }, { x = 896, z = 384 } }, {
					{ x = 768, z = 400, a = 1, b = 2, width = 1720 },
				}, function(x)
					return x < 768 and 1 or 2
				end)
				statictm:Vote(builder)
				assert.equal(0.5, voted(ids.armllt, cell(3, 2)).choke) -- 2 * 430 / 1720
				assert.equal(0, voted(ids.armllt, cell(1, 1)).choke) -- out of range
				SgoTeam.place(world, 905, "armllt", 1, 700, 400)
				statictm:Vote(builder)
				assert.equal(0, voted(ids.armbeamer, cell(3, 2)).choke) -- covered
			end)

			-- order 57: an open choke only, a cell of it reached; one closed farther on does not count
			it("the choke: only while open, a cell of its neck reached by the enemy", function()
				SgoTeam.zones(world, { { x = 384, z = 384 }, { x = 896, z = 384 } }, {
					{ x = 768, z = 400, a = 1, b = 2, width = 1720 },
				}, function(x)
					return x < 768 and 1 or 2
				end)
				world.reached[world.grid:RawPosToIndex(768, 400)] = false
				statictm:Vote(builder)
				assert.equal(0, voted(ids.armllt, cell(3, 2)).choke)
			end)

			-- order 83 (pandaro): the value of a choke goes inversely with its width: the narrowest is 1
			it("the choke: times the narrowest width over its width; one twice as wide is worth half", function()
				SgoTeam.zones(world, { { x = 384, z = 384 }, { x = 896, z = 384 } }, {
					{ x = 700, z = 384, a = 1, b = 2, width = 400 }, -- the narrowest
					{ x = 128, z = 128, a = 1, b = 2, width = 800 },
				}, function(x)
					return x < 768 and 1 or 2
				end)
				statictm:Vote(builder)
				local narrow, wide = voted(ids.armllt, cell(3, 2)), voted(ids.armllt, cell(1, 1))
				assert.equal(1, narrow.choke) -- 400 / 400 * min(2 * 430 / 400, 1)
				assert.equal(0.5, wide.choke) -- 400 / 800 * min(2 * 430 / 800, 1)
			end)

			-- order 57: the next choke, not the farthest: the item line already does it
			it("of two open chokes as wide, the one on the line first: the item line", function()
				SgoTeam.zones(world, { { x = 384, z = 384 }, { x = 896, z = 384 } }, {
					{ x = 700, z = 384, a = 1, b = 2, width = 400 }, -- on the section
					{ x = 128, z = 128, a = 1, b = 2, width = 400 }, -- two cells behind it
				}, function(x)
					return x < 768 and 1 or 2
				end)
				statictm:Vote(builder)
				local near, far = voted(ids.armllt, cell(3, 2)), voted(ids.armllt, cell(1, 1))
				assert.same({ 1, 1 }, { near.choke, far.choke })
				assert.is_true(near.line > far.line and near.vote > far.vote)
			end)

			-- order 57: the item mex, the red extractors of ours not covered, over the most
			it("the mex: the red extractors not covered it covers over the most; a green one does not count", function()
				for unitID, x in pairs({ [601] = 300, [602] = 500 }) do
					create(unitID, "armmex", x, 300, 99)
					SgoTeam.finished(world, unitID)
				end
				statictm:Vote(builder)
				assert.same({ 1, 0.5 }, { voted(ids.armllt, cell(2, 3)).mex, voted(ids.armllt, cell(3, 3)).mex })
				world.reached[world.grid:RawPosToIndex(300, 300)] = false -- both green: their cell is not reached
				statictm:Vote(builder)
				assert.same({ 0, 0 }, { voted(ids.armllt, cell(2, 3)).mex, voted(ids.armllt, cell(3, 3)).mex })
			end)

			-- order 57: the item last, the open ways it closes over the open ways of the lane
			it("the last: the free paths it closes over the open ones", function()
				world.breaches[1001], world.breaches[1002] = { cell(1, 1) }, { cell(4, 3) }
				statictm:Vote(builder)
				assert.equal(0.5, voted(ids.armllt, cell(2, 2)).last)
				world.breaches[1002] = nil
				statictm:Vote(builder)
				assert.equal(1, voted(ids.armllt, cell(2, 2)).last)
			end)

			it("the part of the way to the enemy: by the lengths on foot from the starts, 0.5 half way", function()
				local controlam = world.ai.controlam
				controlam.FOOT_OURS[cell(3, 2)], controlam.FOOT_ENEMY[cell(3, 2)] = 300, 300
				controlam.FOOT_OURS[cell(2, 2)], controlam.FOOT_ENEMY[cell(2, 2)] = 100, 300
				assert.same({ 0.5, 0.25 }, { controlam:FootPart(cell(3, 2)), controlam:FootPart(cell(2, 2)) })
			end)

			it("with every cell left (not safe, order 43): none, every cell looked at once", function()
				for i = 1, world.grid.gridArea do
					world.threat[i] = 10 -- an enemy tower over every cell: not safe
				end
				local tried, count = {}, 0
				local controlam = world.ai.controlam
				local SafeTo = controlam.SafeTo
				controlam.SafeTo = function(self, UNIT, unitID, x, z)
					local i = world.grid:RawPosToIndex(x, z)
					assert.is_nil(tried[i], "a cell given again")
					tried[i], count = true, count + 1
					return SafeTo(self, UNIT, unitID, x, z)
				end
				assert.is_false(builderstm:frontTower(builder, false))
				assert.is_nil(builder.job)
				assert.equal(world.grid.gridArea, count) -- every cell of the map is a candidate here
				statictm:lookLine(1800)
				local text =
					"towertry calls=1 made=0 strong=0 reach=0 unsafe=%d room=0 noplace=0 tower=%d mobile=0 road=0"
				assert.truthy(string.find(world.echoes[#world.echoes], string.format(text, count, count), 1, true))
			end)

			it("why a place is not safe: a tower, the mobile enemies, the road (order 95)", function()
				local static, controlam = 0, world.ai.controlam
				world.ai.enemyam.ThreatParts = function()
					return static, 0
				end
				local road = 1 ---@type number?
				controlam.SafeRoad = function()
					return road
				end
				local POS = world.grid.CELLS[cell(2, 2)].POS
				local function safe()
					return { controlam:SafeTo(builder.UNIT, 20, POS.x, POS.z) }
				end
				assert.same({ true }, safe())
				local WAR, ALL = world.ai.armygm.UNITS.armwar, world.ai.alliesam.ALL
				world.ai.enemyam.LIST[1] = { UNIT = WAR, x = POS.x, z = POS.z }
				assert.same({ false, "mobile" }, safe())
				for n = 1, 2 do
					SgoTeam.place(world, 800 + n, "armwar", 1, POS.x, POS.z)
					ALL[#ALL + 1] = { id = 800 + n, team = SgoTeam.TEAM, UNIT = WAR, finished = true }
				end
				road = nil
				assert.same({ false, "road" }, safe())
				static = 10
				assert.same({ false, "tower" }, safe())
				assert.same({ false, "road" }, { controlam:SafeTo(builder.UNIT, 20, -500, -500) }) -- out of the map
				assert.same({ false, "road" }, { controlam:SafeTo(builder.UNIT, 999, POS.x, POS.z) }) -- the builder gone
			end)

			it("the line towertry (order 45): the sums of frontTower in the minute, by reason, then zero", function()
				statictm.TowerRoom = function() -- no place with room
					return false
				end
				assert.is_false(builderstm:frontTower(builder, false))
				local tried = statictm.voteCount
				statictm.TowerRoom = nil
				assert.is_true(builderstm:frontTower(builder, false))
				statictm:lookLine(1800)
				local LINE = world.echoes[#world.echoes]
				assert.truthy(string.find(LINE, "towertry calls=2 made=1 strong=0 reach=0 unsafe=0 room=", 1, true))
				local room, noplace = string.match(LINE, "room=(%d+) noplace=(%d+)")
				assert.is_true(tonumber(room) > 0) -- the others: a cell with no free place, or that does not open
				assert.equal(tried, tonumber(room) + tonumber(noplace))
				builder.job, builder.defID, builder.x = nil, nil, nil
				world.env.DebugGM.BLACKBOX = false -- switched off: nothing counted
				builderstm:frontTower(builder, false)
				world.env.DebugGM.BLACKBOX = true
				statictm:lookLine(3600)
				local text = "towertry calls=0 made=0 strong=0 reach=0 unsafe=0 room=0 noplace=0"
				assert.truthy(string.find(world.echoes[#world.echoes], text, 1, true))
			end)

			-- order 46: the balance of a cell, the metal of the enemies of the ground over ours within 900
			local function foe(name, x, z) -- a mobile enemy known at x, z
				local LIST = world.ai.enemyam.LIST
				LIST[#LIST + 1] = { UNIT = world.DEFS[ids[name]], x = x, z = z }
			end

			local function ours(unitID, name, x, z) -- a unit of ours finished at x, z, in the cards of the alliance
				SgoTeam.place(world, unitID, name, 1, x, z)
				local ALL = world.ai.alliesam.ALL
				local UNIT = world.DEFS[ids[name]]
				ALL[#ALL + 1] = { id = unitID, team = SgoTeam.TEAM, UNIT = UNIT, x = x, z = z, finished = true }
			end

			-- order 73: beyond the middle the voice follows the boldness
			it("middle: 2 p up to 0.5, beyond it 1 - (2 p - 1) * (1 - boldness); the boldness now, target 0", function()
				local middle = statictm.MiddleBold
				assert.same({ 0, 0.5, 1, 0 }, { middle(nil, 0.5), middle(0.25, 0.9), middle(0.5, 0), middle(1, 0) })
				assert.near(0.5, middle(0.75, 0), 1e-9) -- the same as 0.25
				assert.same({ 1, 0.5, 0.75 }, { middle(1, 1), middle(1, 0.5), middle(0.75, 0.5) })
				local controlam, TEAM = world.ai.controlam, SgoTeam.TEAM
				controlam.BOLD[TEAM] = { mex = 0.5, advantage = 0.4, area = 0.3, cover = 0.6, tech = 0 }
				world.env.ControlAM.Boldness = function(mex, advantage, area, cover, target, tech)
					assert.equal(0, target)
					return (mex + advantage + area + cover + tech) / 4
				end
				assert.near(0.45, controlam:BoldNow(TEAM), 1e-9)
				statictm:Vote(builder)
				assert.near(0.45, statictm.voteBold, 1e-9)
				controlam.BOLD[TEAM] = nil -- no signals yet
				assert.equal(0, controlam:BoldNow(TEAM))
			end)

			it("the balance: from 0.5 to 1 the special one and the light ones; under 0.5 every one", function()
				income = 22 -- it holds every one
				statictm.byCost = function()
					return { ids.armllt, ids.armbeamer, ids.armclaw, ids.armhlt }
				end
				local builds = builderstm.builds
				builderstm.builds = function(self, unit, defID) -- armck builds armclaw in the game
					return defID == ids.armclaw or builds(self, unit, defID)
				end
				foe("armwar", 640, 640) -- 270, within 900 of every cell
				ours(801, "armwar", 640, 640)
				ours(804, "armrock", 640, 640) -- 390: 0.69
				assert.is_true(builderstm:frontTower(builder, false))
				assert.same({ ids.armclaw, cell(3, 3), "static:tower" }, placed()) -- the dearer it holds
				assert.truthy(
					string.find(
						world.echoes[#world.echoes],
						"balance=0.69 mex=0.00 last=0.00 post=expansion vote=2.00",
						1,
						true
					)
				)
				assert.is_nil(voted(ids.armhlt, cell(3, 3)))
				assert.is_nil(voted(ids.armbeamer, cell(3, 3)))
				assert.truthy(voted(ids.armllt, cell(3, 3)))
				builder.job, builder.defID, builder.x = nil, nil, nil
				ours(802, "armhlt", 400, 384) -- a tower finished: 830, 0.33
				ours(803, "armck", 640, 640) -- a builder: not counted
				statictm:Vote(builder)
				assert.same({ ids.armhlt, cell(3, 3) }, { statictm.VOTES[1].defID, statictm.VOTES[1].i })
				assert.near(270 / 830, statictm.VOTES[1].balance, 1e-9)
				assert.equal(0, statictm.voteStrong)
			end)

			it(
				"the balance over 1 (order 46, rapporto-solo-cella): no tower there; the cells farther toward the enemy are voted",
				function()
					foe("armwar", 640, 900) -- range 325: may fire within 390, at the the cells near it only; none of ours
					statictm:Vote(builder)
					local count, kept, ahead = #statictm.VOTE_CELLS, {}, false
					for n = 1, statictm.voteCount do
						local POS = world.grid.CELLS[statictm.VOTES[n].i].POS
						assert.is_true((POS.x - 640) ^ 2 + (POS.z - 900) ^ 2 > 390 * 390) -- only the cells over 1 left
						ahead = ahead or POS.x > 384 -- toward the enemy: x, from the way 1, 0; the cell 2, 3 is left
						kept[statictm.VOTES[n].i] = true
					end
					local cells, within = 0, 0
					for _ in pairs(kept) do
						cells = cells + 1
					end
					for _, i in ipairs(statictm.VOTE_CELLS) do
						local POS = world.grid.CELLS[i].POS
						within = within + ((POS.x - 640) ^ 2 + (POS.z - 900) ^ 2 < 390 * 390 and 1 or 0)
					end
					assert.is_true(cells > 0 and within > 0)
					assert.is_true(ahead)
					assert.equal(within, statictm.voteStrong)
					assert.equal(count, cells + statictm.voteStrong) -- every candidate kept or left
					assert.is_true(builderstm:frontTower(builder, false)) -- 3, 2: on the section, the cell 3, 3 left
					assert.same(
						{ ids.armhlt, cell(3, 2) }, -- order 50: the nearest by its range
						{ builder.defID, world.grid:RawPosToIndex(builder.x, builder.z) }
					)
					statictm:lookLine(1800)
					local text = "towertry calls=1 made=1 strong=%d reach=0"
					assert.truthy(string.find(world.echoes[#world.echoes], string.format(text, count - cells), 1, true))
				end
			)

			-- order 72 (the black box only): the cells left by the balance, the most advanced, the boldness
			it("a vote that leaves cells by the balance writes a line towerveto; none without", function()
				world.env.DebugGM.BLACKBOX = true
				local BOLD = { mex = 0.5, advantage = 0.4, area = 0.3, cover = 0.6, tech = 0 }
				world.ai.controlam.BOLD[SgoTeam.TEAM] = BOLD
				local function vetoes()
					local LINES = {}
					for _, line in ipairs(world.echoes) do
						LINES[#LINES + 1] = line:find("towerveto", 1, true) and line or nil
					end
					return LINES
				end
				statictm:Vote(builder)
				assert.equal(0, #vetoes())
				foe("armwar", 640, 900) -- 270, none of ours: the cells within 390 left
				statictm:Vote(builder)
				local LINES = vetoes()
				assert.equal(1, #LINES)
				local strong, voted = statictm.voteStrong, #statictm.VOTE_CELLS - statictm.voteStrong
				local text = "towerveto unit=%d post=expansion cells=%d voted=%d cell="
				assert.truthy(LINES[1]:find(string.format(text, builder.id, strong, voted), 1, true))
				local i, p = LINES[1]:match("cell=(%d+) p=(%d+%.%d+)")
				i = tonumber(i)
				local POS = world.grid.CELLS[i].POS
				assert.is_true((POS.x - 640) ^ 2 + (POS.z - 900) ^ 2 < 390 * 390) -- a cell left
				local most = -1
				for _, cellI in ipairs(statictm.VOTE_CELLS) do
					local CELL = world.grid.CELLS[cellI].POS
					if (CELL.x - 640) ^ 2 + (CELL.z - 900) ^ 2 < 390 * 390 then
						most = math.max(most, world.ai.controlam:FootPart(cellI) or 0)
					end
				end
				assert.equal(string.format("%.2f", most), p) -- the most toward the enemy
				local bold =
					"balance=99%.00 enemy=%d+ ours=0 bold=0%.36 mex=0%.50 advantage=0%.40 area=0%.30 cover=0%.60"
				assert.truthy(LINES[1]:find(bold .. " tech=0%.00 target=%-$"))
			end)

			it("with every cell over 1 (order 46): none, every cell counted once", function()
				for x = 256, 1280, 512 do -- range 325, 1.2 times: 390 (order 73); a net within 390 of every cell, none of ours
					for z = 256, 1280, 512 do
						foe("armwar", x, z)
					end
				end
				assert.is_false(builderstm:frontTower(builder, false))
				assert.is_nil(builder.job)
				assert.equal(0, statictm.voteCount)
				assert.equal(world.grid.gridArea, statictm.voteStrong) -- every cell of the map is a candidate here
				statictm:lookLine(1800)
				local text = "towertry calls=1 made=0 strong=%d reach=0 unsafe=0 room=0 noplace=0"
				assert.truthy(
					string.find(world.echoes[#world.echoes], string.format(text, world.grid.gridArea), 1, true)
				)
			end)

			it("a place without room (order 44): another of the same cell", function()
				income = 5 -- it holds only the armllt
				local POS = world.grid.CELLS[cell(3, 3)].POS
				SgoTeam.place(world, 900, "armrl", cell(3, 3)) -- another type on the centre of the hole
				assert.is_true(builderstm:frontTower(builder, true))
				assert.same({ ids.armllt, cell(3, 3), "static:hole" }, placed())
				assert.is_true((builder.x - POS.x) ^ 2 + (builder.z - POS.z) ^ 2 > 130 * 130)
			end)

			-- order 52: the nano where there are many towers (armnanotc 230 of metal, 400 of build distance)
			-- block 2, after the check: out for an open breach the first tower is one that covers it, no other urgent one
			it("of the commander out for a breach: the one that covers it, or its extractor", function()
				income = 5 -- only the armllt
				world.ai.controlam.groundOf = function()
					return { mtype = "bot" }
				end
				world.ai.controlam.NearNetwork = function(_, _, i)
					return i
				end
				world.ai.controlam.FootPart = function()
					return 0.2
				end
				world.breaches[cell(2, 2)] = { cell(4, 1) }
				world.ai.tactictm.LineCells = function()
					return { cell(1, 3), cell(2, 3) }, 2 -- its section, with no defence: urgent too
				end
				world.units[10].x, world.units[10].z = 128, 640 -- the commander in 1, 3
				SgoTeam.place(world, 41, "armack", 1, 384, 384)
				local t2 = SgoTeam.behaviour(world, 41)
				t2.ready, t2.waiting, t2.job, t2.post = true, false, "mex2", "mex"
				builderstm.t2Mex = t2
				commander.ready, commander.CARD.step = true, 1
				builderstm.expanderMex = function(_, unit)
					unit:Build("mex", -1, ids.armmex, 300, 300)
					return true
				end
				local function votes()
					world.echoes = {}
					builderstm:release(commander)
					commander:Job()
					return table.concat(world.echoes, "\n"):match("towervote .- breach=(%d)")
				end
				assert.same({ "1", "defence" }, { votes(), commander.job })
				for X = 2, 4 do
					for Z = 1, 3 do
						world.threat[cell(X, Z)] = 85 -- no cell that covers it is safe
					end
				end
				world.frame = world.frame + 200
				assert.is_nil(votes())
				assert.equal("mex", commander.job)
			end)

			describe("the nano of the towers", function()
				local level
				before_each(function()
					level = 500
					world.ai.economytm.Now = function(_, resource, what)
						if resource == "metal" then
							return what == "income" and income or 0
						end
						return what == "storage" and 1000 or what == "level" and level or 0
					end
					builderstm.DEFS.nano = ids.armnanotc
					income = 12 -- 230 x TOWER_INCOME 0.05: 11.5
				end)

				local made = 900
				local function towers(name, ...) -- towers of ours finished at x, z, x, z...
					local XZ = { ... }
					for n = 1, #XZ, 2 do
						made = made + 1
						SgoTeam.place(world, made, name, 1, XZ[n], XZ[n + 1])
					end
				end

				local function nanoAt() -- where the builder goes to make it
					assert.same({ "frontnano", ids.armnanotc }, { builder.job, builder.defID })
					return builder.x, builder.z
				end

				it(
					"a light tower alone: none; a group of light ones over the cost: one, with metal and energy",
					function()
						towers("armllt", 640, 400)
						assert.is_false(builderstm:frontNano(builder)) -- 85
						towers("armllt", 640, 460, 700, 400)
						level = 100 -- energy 10%: not enough
						assert.is_false(builderstm:frontNano(builder))
						level, income = 500, 11
						assert.is_false(builderstm:frontNano(builder))
						income = 12
						assert.is_true(builderstm:frontNano(builder))
						local x, z = nanoAt()
						assert.is_true(
							(x - 640) ^ 2 + (z - 460) ^ 2 <= 400 * 400 and (x - 700) ^ 2 + (z - 400) ^ 2 <= 400 * 400
						)
						assert.truthy(string.find(world.echoes[#world.echoes], "frontnano towers=3 metal=255", 1, true))
						SgoTeam.place(world, 22, "armck", cell(3, 3))
						local other = SgoTeam.behaviour(world, 22)
						other.ready = true
						assert.is_false(builderstm:frontNano(other)) -- one under way at a time
					end
				)

				it("a heavy tower alone: one", function()
					towers("armhlt", 640, 400)
					assert.is_true(builderstm:frontNano(builder))
					assert.truthy(string.find(world.echoes[#world.echoes], "frontnano towers=1 metal=440", 1, true))
				end)

				it("a group a nano of ours reaches already: none", function()
					towers("armllt", 640, 400, 640, 460, 700, 400)
					SgoTeam.place(world, 950, "armnanotc", 1, 500, 400)
					assert.is_false(builderstm:frontNano(builder))
				end)

				it("of two groups apart the one of more metal", function()
					towers("armllt", 900, 400, 900, 460, 960, 400) -- 255
					towers("armhlt", 128, 400) -- 440: no middle of a cell within 400 of both
					assert.is_true(builderstm:frontNano(builder))
					local x, z = nanoAt()
					assert.is_true((x - 128) ^ 2 + (z - 400) ^ 2 <= 400 * 400)
				end)

				it("under the fire of an enemy tower: none", function()
					towers("armhlt", 640, 400)
					for i = 1, world.grid.gridArea do
						world.threat[i] = 100
					end
					assert.is_false(builderstm:frontNano(builder))
				end)
			end)

			it("a big tower: the lines start and done (order 40; nobody is called to it, order 46)", function()
				builder.job, builder.key, builder.defID = "defence", 1, ids.armhlt
				create(700, "armhlt", 600, 600, 20)
				assert.equal(5, statictm.BIG[1].need)
				local text = "bigtower event=start tower=700 def=armhlt need=5"
				assert.truthy(string.find(world.echoes[#world.echoes], text, 1, true))
				SgoTeam.finished(world, 700)
				assert.is_nil(statictm.BIG[1])
				text = "bigtower event=done tower=700 progress=1.00 workers=1"
				assert.truthy(string.find(table.concat(world.echoes, "\n"), text, 1, true))
			end)

			it("a big tower that nobody works on is taken up again before the vote (order 95)", function()
				SgoTeam.place(world, 21, "armck", cell(3, 3))
				local maker = SgoTeam.behaviour(world, 21)
				maker.job, maker.key, maker.defID = "defence", 1, ids.armhlt
				create(700, "armhlt", 600, 600, 21)
				assert.is_false(builderstm:resumeTower(builder)) -- its maker works on it
				SgoTeam.dead(world, 21)
				maker:OwnerDead()
				SgoTeam.fled(world, 20, true)
				assert.is_false(builderstm:resumeTower(builder))
				SgoTeam.fled(world, 20, false)
				local here = world.grid:RawPosToIndex(600, 600)
				world.threat[here] = 10
				assert.is_false(builderstm:resumeTower(builder)) -- not under an enemy tower
				world.threat[here] = 0
				local controlam, builds = world.ai.controlam, builderstm.builds
				local SafeRoad = controlam.SafeRoad
				controlam.SafeRoad = function() -- only a longer road is safe: a guard goes straight
					return 3
				end
				assert.is_false(builderstm:resumeTower(builder))
				controlam.SafeRoad = SafeRoad
				builderstm.builds = function() -- it does not make that tower
					return false
				end
				assert.is_false(builderstm:resumeTower(builder))
				builderstm.builds = builds
				ecoBuilder:Assist(700, false)
				assert.is_false(builderstm:resumeTower(builder)) -- one goes already
				ecoBuilder:Clear()
				assert.is_true(builderstm:frontTower(builder, true))
				assert.same({ "assist", 700, "resumetower" }, { builder.job, builder.buildingID, builder.need })
				assert.truthy(
					string.find(world.echoes[#world.echoes], "bigtower event=resume tower=700 by=20", 1, true)
				)
				SgoTeam.finished(world, 700)
				assert.is_nil(statictm.BIG[1])
				assert.are_not.equal(700, builder.buildingID)
			end)

			-- order 48: the tower of level 2 of the defence of level 2
			local function advanced() -- a builder of level 2 in 3, 3; the byCost of the game, armpb for it
				SgoTeam.place(world, 40, "armack", cell(3, 3))
				local t2 = SgoTeam.behaviour(world, 40)
				t2.ready = true
				statictm.byCost = function(_, UNIT)
					return UNIT.techLevel >= 2 and { ids.armpb } or { ids.armllt, ids.armbeamer, ids.armhlt }
				end
				return t2
			end

			it("the tower of level 2: always big; with the balance 0.4 voted, with 0.7 and 1.2 none", function()
				local t2 = advanced()
				income = 34 -- 680 / 20: it holds it
				assert.same({ 2, 8 }, { statictm:towerNeed(t2, ids.armpb), statictm:towerNeed(builder, ids.armpb) })
				foe("armwar", 640, 640) -- 270, within 900 of every cell
				ours(801, "armwar", 640, 640)
				ours(802, "armhlt", 400, 384) -- 270 / 710: 0.38
				assert.is_true(builderstm:frontTower(t2, false))
				assert.same({ ids.armpb, cell(3, 3) }, { t2.defID, world.grid:RawPosToIndex(t2.x, t2.z) })
				assert.near(270 / 710, statictm.VOTES[1].balance, 1e-9)
				assert.is_true(statictm.VOTE_BIG[ids.armpb])
				assert.equal(1, statictm.VOTES[1].fort) -- the armhlt within 900, of every candidate
				t2:Clear()
				world.ai.alliesam.ALL = {}
				ours(803, "armwar", 640, 640)
				ours(804, "armrock", 640, 640) -- 270 / 390: 0.69 in 3, 3; voted only where the enemy is weaker (order 50)
				statictm:Vote(t2)
				assert.same({ true, 0 }, { voted(ids.armpb, cell(3, 3)) == nil, statictm.voteStrong })
				for n = 1, statictm.voteCount do
					assert.is_true(statictm.VOTES[n].balance < 0.5)
				end
				world.ai.alliesam.ALL = {}
				ours(805, "armwar", 640, 640)
				foe("armpw", 640, 640) -- 324 / 270: 1.2 in 3, 3, left
				statictm:Vote(t2)
				assert.same({ true, true }, { voted(ids.armpb, cell(3, 3)) == nil, statictm.voteStrong > 0 })
			end)

			-- order 95: with every tower closed no cell is counted; the vote itself, counted whole, is the one of before
			describe("the vote with every tower closed", function()
				it("gives the same pairs, in the same order, as counted whole: cases by chance", function()
					local t2, nothingToVote = advanced(), statictm.nothingToVote
					local random, NAMES = math.random, { "armwar", "armpw", "armrock", "armllt" }
					math.randomseed(31)
					local function pairsOf(unit)
						local OUT = { statictm:Vote(unit) }
						for n = 1, statictm.voteCount do
							local V = statictm.VOTES[n]
							OUT[n + 1] = string.format("%d:%d:%.17g", V.i, V.defID, V.vote)
						end
						return OUT
					end
					local none, some, early = 0, 0, 0
					for case = 1, 300 do
						world.ai.enemyam.LIST, world.ai.alliesam.ALL = {}, {}
						for _ = 1, random(0, 3) do
							foe(NAMES[random(3)], random(1, 1000), random(1, 760))
						end
						for n = 1, random(0, 4) do
							ours(800 + n, NAMES[random(4)], random(1, 1000), random(1, 760))
						end
						statictm.BIG[1] = random() < 0.5 and { id = 700, need = 5, defID = ids.armhlt } or nil
						statictm.BIG[2] = random() < 0.6 and { id = 701, need = 2, defID = ids.armpb } or nil
						income = random(0, 40)
						local unit = random() < 0.6 and t2 or builder
						world.units[unit.id].x, world.units[unit.id].z = random(1, 1000), random(1, 760)
						statictm.nothingToVote = function()
							return false
						end
						local WHOLE = pairsOf(unit)
						statictm.nothingToVote = function(self)
							early = early + 1
							return nothingToVote(self)
						end
						assert.same(WHOLE, pairsOf(unit), "case " .. case)
						none, some = none + (WHOLE[1] == 0 and 1 or 0), some + (WHOLE[1] > 0 and 1 or 0)
					end
					statictm.nothingToVote = nil
					assert.is_true(none >= 50 and some >= 50 and early >= 50)
				end)

				it("asks the line, the lane and the balance once, as the vote did; else it is counted whole", function()
					local t2, ASKED = advanced(), {}
					local function count(module, name)
						local real = module[name]
						module[name] = function(...)
							ASKED[name] = (ASKED[name] or 0) + 1
							return real(...)
						end
					end
					count(world.ai.tactictm, "LineCells")
					count(world.ai.tactictm, "InLane")
					count(statictm, "balanceAt")
					count(statictm, "treadCells")
					statictm.BIG[2] = { id = 701, need = 2, defID = ids.armpb }
					assert.equal(0, statictm:Vote(t2))
					assert.same({ LineCells = 1, InLane = 1, balanceAt = 1 }, ASKED)
					local function whole()
						ASKED.treadCells = nil
						return statictm:Vote(t2) == 0 and ASKED.treadCells == 1
					end
					statictm.voteAreaX, statictm.voteAreaZ, statictm.voteAreaR = 640, 640, 300
					assert.is_true(whole())
					statictm.voteAreaR = nil
					statictm.voteMexX, statictm.voteMexZ = 640, 640
					assert.is_true(whole())
					statictm.voteMexX, statictm.voteMexZ = nil, nil
					assert.is_false(whole())
					world.lanes = {}
					for i = 1, world.grid.gridArea do -- the section out of the lane: the vote would ask no balance
						world.lanes[i] = 0
					end
					assert.is_true(whole())
				end)
			end)

			it("a big one of level 1 and one of level 2 under way together; two of level 2 not", function()
				local t2 = advanced()
				builder.job, builder.key, builder.defID = "defence", 1, ids.armhlt -- it goes to make a big one
				assert.is_false(statictm:bigBlocked(t2, ids.armpb))
				assert.is_true(statictm:bigBlocked(builder, ids.armhlt))
				create(700, "armhlt", 600, 600, 20)
				t2.job, t2.key, t2.defID = "defence", 2, ids.armpb
				assert.is_true(statictm:bigBlocked(t2, ids.armpb)) -- it goes to make one
				create(701, "armpb", 640, 640, 40)
				assert.same({ 700, 701 }, { statictm.BIG[1].id, statictm.BIG[2].id })
				t2.buildingID = nil
				t2:Clear()
				assert.is_true(statictm:bigBlocked(t2, ids.armpb)) -- started
				SgoTeam.finished(world, 700)
				assert.same({ false, true }, {
					statictm:bigBlocked(builder, ids.armhlt),
					statictm:bigBlocked(t2, ids.armpb),
				})
				SgoTeam.finished(world, 701)
				assert.is_false(statictm:bigBlocked(t2, ids.armpb))
			end)

			it(
				"a big tower: its builders by its cost over the cheapest; one at a time for the team (order 40)",
				function()
					assert.same({ 1, 2, 5 }, {
						statictm:towerNeed(builder, ids.armllt),
						statictm:towerNeed(builder, ids.armbeamer),
						statictm:towerNeed(builder, ids.armhlt),
					})
					income = 22
					SgoTeam.place(world, 901, "armllt", 1, 400, 384) -- a tower of ours: fort
					SgoTeam.place(world, 21, "armck", cell(3, 3))
					local other = SgoTeam.behaviour(world, 21)
					other.job, other.defID = "defence", ids.armhlt -- it goes to make a big one
					assert.is_true(builderstm:frontTower(builder, false))
					assert.same({ ids.armllt, cell(3, 3), "static:tower" }, placed())
					assert.is_nil(voted(ids.armbeamer, cell(3, 3))) -- armbeamer is big too
				end
			)
		end)
	end)

	describe("the stopwatch of the turn (order 95)", function()
		local KEYS = { "flee", "posts", "push", "commander", "loop", "assign", "mex", "pair", "resume", "nano" }

		-- a new game of 63 turns, a little over a minute, with a builder that looks for a job and one that expands: the
		-- orders, the readings of the clock, a millisecond more at every one, and the lines buildms
		local function play(blackbox)
			world = SgoTeam.new(SPOTS)
			local reads = 0
			world.env.Spring.GetTimerMicros = function()
				reads = reads + 1
				return reads
			end
			world.env.Spring.DiffTimers = function(now, start)
				return now - start
			end
			world.energy = 500
			ids = world.ids
			buildingstm, builderstm = SgoTeam.load(world)
			hasLab()
			world.env.DebugGM.BLACKBOX = blackbox
			SgoTeam.place(world, 10, "armcom", cell(2, 2))
			SgoTeam.behaviour(world, 10)
			for unitID, post in pairs({ [20] = "static", [21] = "expansion" }) do
				SgoTeam.place(world, unitID, "armck", cell(3, 3))
				local unit = SgoTeam.behaviour(world, unitID)
				unit.ready, unit.waiting, unit.post = true, true, post
			end
			reads = 0
			for n = 1, 63 do
				world.frame = n * 30
				builderstm:Update()
			end
			local LINES = {}
			for _, line in ipairs(world.echoes) do
				LINES[#LINES + 1] = line:find(" buildms ", 1, true) and line or nil
			end
			return world.orders, reads, LINES
		end

		it("writes a line buildms a minute with the sums, then they start from zero", function()
			local _, _, LINES = play(true)
			assert.equal(1, #LINES)
			local FIELDS = {}
			for key, value in LINES[1]:gmatch("(%w+)=(%d+%.?%d*)") do
				FIELDS[key] = tonumber(value)
			end
			assert.equal(60, FIELDS.turns)
			assert.is_true(FIELDS.tries > 0 and FIELDS.assign >= FIELDS.tries)
			assert.is_true(FIELDS.loop >= FIELDS.assign)
			assert.is_true(FIELDS.max > 0 and FIELDS.max < FIELDS.turn)
			local parts = 0
			for n, key in ipairs(KEYS) do
				parts = parts + (n <= 5 and FIELDS[key] or 0)
				assert.is_not_nil(FIELDS[key], key)
			end
			assert.is_true(parts > 0 and parts <= FIELDS.turn)
			assert.equal(3, builderstm.TURN_MS.turns) -- of the 3 turns after the line
			assert.is_true(builderstm.TURN_MS.turn < FIELDS.turn)
		end)

		it("sums the spot, the tower of the push, the big tower and the nano turret, whoever asks", function()
			play(true)
			builder = builderstm.BUILDERS[20]
			local SUM = builderstm.TURN_MS
			local ASKS = {
				mex = function()
					builderstm:tryMex(builder)
				end,
				pair = function()
					builderstm:mexTower(builder, 1000, 700)
				end,
				resume = function()
					builderstm:frontTower(builder, true)
				end,
				nano = function()
					builderstm:staticJob(builder)
				end,
			}
			for key, ask in pairs(ASKS) do
				SUM[key] = 0
				ask()
				assert.is_true(SUM[key] > 0, key)
			end
		end)

		it("is not read with the black box off, and the orders are the same", function()
			local OFF, read, NONE = play(false)
			assert.same({ 0, 0 }, { read, #NONE })
			assert.is_true(#OFF > 0)
			local ON, reads = play(true)
			assert.is_true(reads > 0)
			assert.same(OFF, ON)
		end)
	end)
end)
