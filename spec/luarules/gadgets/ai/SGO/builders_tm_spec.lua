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
		world.ai.placementtm.commanderRule = "closest" -- not the default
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
	local function homeMade() -- the tower and the radar of the eco near its lab are there (order 114)
		builderstm.HomeHas = function()
			return true
		end
	end

	local function eco20()
		builder.post, ecoBuilder.post = "eco", nil
		homeMade()
	end

	-- the builder unitID is an eco too
	local function ecoAt(unitID)
		builderstm.BUILDERS[unitID].post = "eco"
		homeMade()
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
			world.ai.managementtm.ENERGY_LEVELS = false -- the rule of before order 155: energy_levels_spec.lua has the one of now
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
			world.ai.managementtm.ENERGY_LEVELS = false -- the rule of before order 155: energy_levels_spec.lua has the one of now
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
			world.ai.managementtm.ENERGY_LEVELS = false -- the rule of before order 155: energy_levels_spec.lua has the one of now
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
				assert.is_nil(builderstm:advancedSolar(builderstm.BUILDERS[21])) -- of the expansion
			end
		)

		it("leave the advanced solar with the energy income under its energy in 30 seconds", function()
			advsolEconomy({ energyIncome = 5000 / 30 })
			assert.equal(ids.armadvsol, builderstm:advancedSolar(builder))
			setEconomy({ energyIncome = 160 })
			assert.is_nil(builderstm:advancedSolar(builder))
		end)

		it("leave the advanced solar with the metal income under its metal in 30 seconds", function()
			advsolEconomy({ metalIncome = 350 / 30 })
			assert.equal(ids.armadvsol, builderstm:advancedSolar(builder))
			setEconomy({ metalIncome = 11 })
			assert.is_nil(builderstm:advancedSolar(builder))
		end)

		it("give the advanced solar whatever is stored (order 34)", function()
			advsolEconomy({ energy = 0, metal = 0 })
			assert.equal(ids.armadvsol, builderstm:advancedSolar(builder))
		end)

		-- block 2, pandaro on 22 December: advanced panels while the T2 is made are not intelligent
		it("make no advanced solar while an advanced lab is under way", function()
			world.ai.labstm.T2Lab = function()
				return ids.armalab
			end
			SgoTeam.place(world, 40, "armack", cell(3, 3))
			local _, x, z = world.ai.placementtm:Place("lab", ids.armalab, 40, world.ai.armygm.UNITS.armack)
			advsolEconomy()
			assert.equal(ids.armadvsol, builderstm:advancedSolar(builder)) -- only taken
			SgoTeam.place(world, 60, "armalab", world.grid:RawPosToIndex(x, z), x, z)
			SgoTeam.created(world, 60, 40)
			world.frame = world.frame + 1 -- an input is read once a frame
			assert.is_nil(builderstm:advancedSolar(builder))
			ecoAt(21)
			builderstm.BUILDERS[21]:OwnerBuilt()
			assert.are.same({ -ids.armsolar }, { (orderOf(21)) })
			SgoTeam.finished(world, 60)
			world.frame = world.frame + 1
			assert.equal(ids.armadvsol, builderstm:advancedSolar(builder))
		end)

		it("make two solars, then wind generators in cells of their own, on a windy map", function()
			world = SgoTeam.new(SPOTS)
			world.env.Game.windMin, world.env.Game.windMax = 3, 10
			ids = world.ids
			buildingstm, builderstm = SgoTeam.load(world)
			world.ai.placementtm.commanderRule = "closest" -- not the default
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

		-- order 83 (pandaro): one builder, the energy over 0.8 at 250 of income: the storage, then the converter
		it("make the energy storage before the converter, with one builder", function()
			eco20()
			world.flows.energy.income, world.energy = 250, 810
			needsAt(0)
			spotsTaken()
			builder:OwnerBuilt()
			assert.are.same({ -ids.armestor }, { (orderOf(20)) })
			local _, x, z = orderOf(20)
			create(700, "armestor", x, z, 20)
			needsAt(16 * 30) -- the intents again, the storage under way
			SgoTeam.finished(world, 700) -- the energy still over 0.8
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
				world.ai.managementtm.ENERGY_LEVELS = false -- the rule of before order 155: energy_levels_spec.lua has the one of now
				eco20()
				world.ai.managementtm:Intents()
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

		-- order 129 (K5-06): the framework tells the modules of a death before the behaviour of who died
		it("that helped a builder dead does not choose it again; one line bdead, with its job", function()
			world.env.DebugGM.BLACKBOX = true
			lab(false)
			SgoTeam.place(world, 21, "armck", cell(1, 3))
			local walker = SgoTeam.behaviour(world, 21)
			walker:Build("solar", 0, ids.armsolar, 100, 700)
			builder:OwnerBuilt()
			assert.are.equal(21, builder.buildingID)
			SgoTeam.dead(world, 21)
			walker:OwnerDead()
			assert.is_nil(builderstm.BUILDERS[21])
			assert.is_nil(world.promises[21])
			assert.is_nil(builder.buildingID)
			local LINES = {}
			for _, line in ipairs(world.echoes) do
				LINES[#LINES + 1] = line:find(" bdead unit=21 .* job=solar ") and line or nil
			end
			assert.are.equal(1, #LINES)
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

		it("the first spot not free or not safe: the next one (order 111)", function()
			world.units[20].x, world.units[20].z = 1000, 650
			world.threat[world.grid:RawPosToIndex(1000, 700)] = 10 -- threat at the spot 3
			builder:OwnerBuilt()
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(20) })
			buildingstm:Release(builder.key, 20)
			world.ai.placementtm.safeFrame = -1 -- SafeSpots counts all the free and safe ones: 1 and 2
			assert.are.same({ 2 }, { world.ai.placementtm:SafeSpots() })
			world.threat = {}
			world.spotStates[buildingstm.SPOTS[3]] = "enemy" -- an enemy extractor on it
			world.ai.builderstm:Ready(builder)
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(20) })
		end)

		-- order 135, 133 item 2 (pandaro: «if there is an extractor of an enemy, I reclaim it»)
		describe("the closest spot refused by the engine", function()
			local THIRD, FOE = SPOTS[3], 810
			local refused ---@type boolean

			local function lineOf(kind) -- the last line of the kind in the black box, after its name
				for n = #world.echoes, 1, -1 do
					local text = type(world.echoes[n]) == "string" and world.echoes[n]:match(" " .. kind .. " (.*)$")
					if text then
						return text
					end
				end
			end

			local function foeMex() -- an extractor of the enemy on the spot, in sight
				SgoTeam.place(world, FOE, "armmex", 1, THIRD.x, THIRD.z, SgoTeam.ENEMY_TEAM)
				world.statics[FOE] = { id = FOE, UNIT = world.DEFS[ids.armmex], POS = { x = THIRD.x, z = THIRD.z } }
			end

			local function turn(cmdID, x, z) -- a turn later, with the command cmdID, at x, z if given
				local unit = world.units[20]
				unit.cmd, unit.x, unit.z = cmdID, x or unit.x, z or unit.z
				world.frame = world.frame + 60
				builderstm:Update()
			end

			before_each(function()
				world.env.DebugGM.BLACKBOX = true
				energyFine()
				world.DEFS[ids.armck].buildDistance = 130
				refused = true
				world.blocked = function(defID, x)
					return refused and defID == ids.armmex and x == THIRD.x
				end
				world.units[20].x, world.units[20].z = 1000, 350
				builder:OwnerBuilt()
			end)

			it("is promised to the builder, that goes there; the others choose another", function()
				assert.are.same({ CMD.MOVE, THIRD.x, THIRD.z }, { orderOf(20) })
				assert.are.same(
					{ "seemex", "expansion", -20 },
					{ builder.job, builder.need, buildingstm.SPOT_STATE[3] }
				)
				assert.is_truthy(lineOf("nextmex"):find("^unit=20 level=1 spot=3 .* refused=yes "))
				assert.equal(20, world.ai.alliesam:PromiseOn(THIRD.x, THIRD.z, 0, 0, SgoTeam.TEAM + 1).builder)
				SgoTeam.place(world, 21, "armck", cell(4, 2), 1000, 350)
				local other = SgoTeam.behaviour(world, 21)
				other.post = "expansion"
				other:OwnerBuilt()
				assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(21) })
				assert.is_truthy(lineOf("nextmex"):find("^unit=21 level=1 spot=2 .* refused=no "))
			end)

			it("with an extractor of the enemy there: reclaimed, then ours", function()
				local orders = #world.orders
				turn(CMD.MOVE)
				assert.are.same({ "seemex", orders }, { builder.job, #world.orders }) -- on its way
				foeMex()
				turn(CMD.MOVE, 1000, 640)
				assert.are.same({ CMD.RECLAIM, FOE }, { orderOf(20) })
				assert.are.same({ "reclaimmex", -20 }, { builder.job, buildingstm.SPOT_STATE[3] })
				orders = #world.orders
				turn(CMD.RECLAIM)
				assert.are.same({ "reclaimmex", orders }, { builder.job, #world.orders })
				refused, world.statics[FOE] = false, nil
				SgoTeam.dead(world, FOE)
				assert.are.same({ -ids.armmex, THIRD.x, THIRD.z }, { orderOf(20) })
				assert.are.same({ "mex", "expansion", -20 }, { builder.job, builder.need, buildingstm.SPOT_STATE[3] })
				assert.equal("unit=20 spot=3 end=reclaimed why=- seconds=6", lineOf("mexreclaim"))
			end)

			it("found free: ours at once", function()
				refused = false
				turn(CMD.MOVE, 1000, 640)
				assert.are.same({ -ids.armmex, THIRD.x, THIRD.z }, { orderOf(20) })
				assert.equal("unit=20 spot=3 end=free why=- seconds=2", lineOf("mexreclaim"))
			end)

			it("found free with a breach near and the metal of a tower: the extractor first, then it", function()
				statictm.byCost = function()
					return { ids.armllt }
				end
				world.metal, world.metalStorage = 500, 1000
				needsAt(world.frame)
				world.breaches[1001] = { cell(4, 2) }
				refused = false
				turn(CMD.MOVE, 1000, 640)
				assert.are.same({ -ids.armmex, THIRD.x, THIRD.z }, { orderOf(20) })
				assert.are.same({ "mex", "tower", -20 }, { builder.job, builder.pairNext, buildingstm.SPOT_STATE[3] })
			end)

			it("still refused with no extractor of the enemy: the place failed, the next one", function()
				turn(CMD.MOVE, 1000, 640)
				assert.is_truthy(buildingstm.FAILED[-3])
				assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(20) })
				assert.equal("unit=20 spot=3 end=nothing why=- seconds=2", lineOf("mexreclaim"))
				assert.is_nil((buildingstm:TakeSpot(3, ids.armmex, 21, true))) -- failed: not gone to again
			end)

			it("the reclaim stopped: the place failed", function()
				foeMex()
				turn(CMD.MOVE, 1000, 640)
				turn(nil)
				assert.equal("reclaimmex", builder.job) -- its order may be on its way
				SgoTeam.markerArrived(world, 20)
				turn(nil)
				assert.is_truthy(buildingstm.FAILED[-3])
				assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(20) })
			end)

			it("fled or dead: free again, on its way and while it reclaims", function()
				foeMex()
				turn(CMD.MOVE, 1000, 640)
				assert.equal("reclaimmex", builder.job)
				world.ai.enemyam.LIST[1] = { UNIT = world.DEFS[ids.armwar], x = 1000, z = 660 }
				builderstm:flee(world.frame)
				assert.are.same({ true, 0 }, { world.ai.alliesam:Fled(20), buildingstm.SPOT_STATE[3] })
				assert.equal("unit=20 spot=3 end=lost why=fled seconds=2", lineOf("mexreclaim"))
				world.ai.enemyam.LIST[1], world.statics[FOE] = nil, nil
				builderstm:flee(world.frame) -- back
				builderstm:assign(builder)
				assert.are.same({ "seemex", -20 }, { builder.job, buildingstm.SPOT_STATE[3] })
				SgoTeam.dead(world, 20)
				assert.equal(0, buildingstm.SPOT_STATE[3])
				assert.equal("unit=20 spot=3 end=lost why=dead seconds=0", lineOf("mexreclaim"))
			end)

			it("lost to the enemy on its way: left, as every extractor", function()
				world.units[20].x, world.units[20].z = 384, 384
				world.ai.enemyam.LIST[1] = { UNIT = world.DEFS[ids.armwar], x = 1000, z = 760 }
				builderstm:flee(world.frame)
				assert.are.same({ false, 0 }, { world.ai.alliesam:Fled(20), buildingstm.SPOT_STATE[3] })
				assert.is_truthy(lineOf("mexreclaim"):find("end=lost why=left"))
			end)

			it("with an extractor of the enemy already seen is not chosen, as before", function()
				assert.equal("seemex", builder.job) -- not seen yet
				builderstm:release(builder)
				foeMex()
				builderstm:assign(builder)
				assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(20) })
			end)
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
				world.ai.alliesam.Base = function()
					return 384, 384
				end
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

		-- order 135, 132 item 2 (pandaro: it goes home and takes no job)
		it("of level 2 goes home with no job, an advanced extractor free or not; back, it takes one", function()
			energyFine()
			world.ai.managementtm.OpeningOver = function()
				return true
			end
			world.ai.alliesam.Base = function()
				return 384, 384
			end
			SgoTeam.place(world, 40, "armack", cell(4, 3), 1000, 650)
			local advanced = SgoTeam.behaviour(world, 40)
			advanced:OwnerBuilt()
			assert.same({ "mex", "mex2" }, { advanced.post, advanced.job })
			world.ai.enemyam.LIST[1] = { UNIT = world.DEFS[ids.armwar], x = 1000, z = 760 }
			world.orders = {}
			builderstm:flee(world.frame)
			assert.same({ true, "home" }, { world.ai.alliesam:Fled(40), advanced.fleeTo })
			for frame = 60, 180, 60 do -- the turns look for a job again
				world.frame = frame
				builderstm:Update()
			end
			local count = 0
			for _, order in ipairs(world.orders) do
				count = count + (order.unit == 40 and 1 or 0)
			end
			assert.same({ 1, CMD.MOVE, 384, 384 }, { count, orderOf(40) })
			assert.same({ nil, true }, { advanced.job, advanced.waiting })
			world.ai.enemyam.LIST[1] = nil
			world.frame = 240
			builderstm:Update()
			assert.same({ false, "mex2" }, { world.ai.alliesam:Fled(40), advanced.job })
		end)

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
			assert.same({ nil, 0 }, { controlam:RatioAt(x, z, "mobile"), (controlam:RatioAt(x, z)) })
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
			local baseX, baseZ = world.ai.alliesam:Base(SgoTeam.TEAM)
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

		-- order 125
		describe("back from a flight", function()
			local assigned ---@type integer

			before_each(function()
				energyFine()
				builder:OwnerBuilt()
				world.units[20].x, world.units[20].z = 900, 600
				builderstm:release(builder)
				local key, x, z = buildingstm:TakeSpot(3, ids.armmex, 20)
				builder:Build("mex", key, ids.armmex, x, z)
				builder.need = "expansion"
				create(502, "armmex", x, z, 20)
				assigned = 0
				builderstm.assign = function(_, unit) -- no other job
					assigned = assigned + 1
					unit:Wait()
				end
				builderstm:leave(builder, 1, world.frame, nil, nil, "enemy")
				assert.is_nil(builder.buildingID)
			end)

			local function back()
				builderstm:flee(world.frame)
				assert.is_false(world.ai.alliesam:Fled(20))
				return builder.job, builder.buildingID
			end

			it("it goes on with the building it had begun, with its job as it was", function()
				assert.same({ "mex", 502 }, { back() })
				assert.same({ CMD.GUARD, 502 }, { orderOf(20) })
				assert.same({ "expansion", false }, { builder.need, builder.waiting })
				builderstm:leave(builder, 1, world.frame, nil, nil, "enemy") -- it flees again
				assert.same({ "mex", 502 }, { back() })
				assigned = 0
				SgoTeam.finished(world, 502)
				assert.same({ 1, true }, { assigned, builder.waiting })
			end)

			it("not with one dead, finished, or where the place or the road is not safe", function()
				local controlam = world.ai.controlam
				local SafeAt, SafeRoad = controlam.SafeAt, controlam.SafeRoad
				controlam.SafeAt = function()
					return false
				end
				assert.is_nil(back())
				assert.is_true(builder.waiting)
				controlam.SafeAt = SafeAt
				local function again() -- it flees from the same building once more
					builder:Build("mex", -3, ids.armmex, 1000, 700)
					builder:Bind(502)
					builderstm:leave(builder, 1, world.frame, nil, nil, "enemy")
				end
				again()
				controlam.SafeRoad = function()
					return 2
				end
				assert.is_nil(back())
				controlam.SafeRoad = SafeRoad
				again()
				world.units[502].beingBuilt = nil
				assert.is_nil(back())
				world.units[502].beingBuilt = true
				again()
				assert.same({ "mex", 502 }, { back() })
				again()
				SgoTeam.dead(world, 502)
				assert.is_nil(back())
			end)

			it("the posts are given again at once: the empty one is taken", function()
				SgoTeam.dead(world, 502)
				world.ai.managementtm.OpeningOver = function()
					return true
				end
				builder.post = "static"
				builderstm:posts(nil)
				builder.post = nil
				SgoTeam.fled(world, 20, true)
				builderstm:posts(nil)
				assert.is_nil(builder.post)
				back()
				assert.is_string(builder.post)
			end)
		end)

		it("says in the line bflee what fires where it leaves, and how far it goes (order 95)", function()
			world.env.DebugGM.BLACKBOX = true
			energyFine()
			builder:OwnerBuilt()
			world.units[20].x, world.units[20].z, world.units[20].health = 900, 600, 15
			SgoTeam.place(world, 500, "armnanotc", 1, 900, 400)
			local baseX, baseZ = 384, 384
			world.ai.alliesam.Base = function()
				return baseX, baseZ
			end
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
		it("flee with ours under the enemy, 0, 0.5, not 1, 2; not with no enemy", function()
			builder:OwnerBuilt()
			local GOT = {}
			for _, ratio in ipairs({ 0, 0.5, 1, 2 }) do
				world.ai.controlam.RatioAt = function()
					return ratio
				end
				GOT[#GOT + 1] = builderstm:fleesAt(builder, 384, 384) and 1 or 0
			end
			assert.same({ 1, 1, 0, 0 }, GOT)
			world.ai.controlam.RatioAt = function()
				return nil
			end
			local flees, ratio = builderstm:fleesAt(builder, 384, 384)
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
			world.ai.alliesam.Base = function()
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
			builderstm.fleesAt = function(_, unit)
				assert.equal(builder, unit)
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

			it("keep it once begun", function()
				LIST[1] = { UNIT = world.DEFS[ids.armwar], x = 1000, z = 760 }
				builder.buildingID = 900
				assert.equal("mex", flee())
				builder.buildingID, builder.job = nil, "nano" -- a job that does not ask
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
			world.ai.controlam.RatioAt = function(this, x, z, which, margin)
				if x == POS.x and z == POS.z then
					return asked
				elseif x == POS.x + 40 then
					return 0.85
				end
				return RatioAt(this, x, z, which, margin)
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

		-- order 147 (pandaro): a flight home goes home
		it("in flight help no builder, that leaves the base with it: a construction there, else home", function()
			builder:OwnerBuilt()
			local x, z = world.units[20].x, world.units[20].z
			SgoTeam.place(world, 21, "armck", 1, x + 50, z)
			local other = SgoTeam.behaviour(world, 21)
			other.ready, other.job, other.defID, other.x, other.z = true, "solar", ids.armsolar, x + 60, z
			SgoTeam.fled(world, 20, true)
			assert.is_false(builderstm:tryHelp(builder))
			SgoTeam.place(world, 500, "armsolar", 1, x + 60, z).beingBuilt = true
			assert.is_true(builderstm:tryHelp(builder))
			assert.equal(500, builder.buildingID)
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
			local baseX, baseZ = world.ai.alliesam:Base(SgoTeam.TEAM)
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

		it("end its flight, with the black box and without it; the line of its end has its seconds", function()
			local alliesam = world.ai.alliesam
			for _, on in ipairs({ true, false }) do
				world.env.DebugGM.BLACKBOX = on
				SgoTeam.place(world, 20, "armck", 1, 300, 300)
				local builder = SgoTeam.behaviour(world, 20)
				SgoTeam.fled(world, 20, true)
				world.frame, world.echoes = world.frame + 90, {}
				builder:OwnerDead()
				assert.same({ false, {} }, { alliesam:Fled(20), { alliesam:FledFrom(20) } })
				assert.equal(on, world.echoes[1] ~= nil)
				if on then
					assert.truthy(world.echoes[1]:find(" bflee unit=20 def=armck event=dead .* seconds=3 "))
					assert.truthy(world.echoes[2]:find(" bdead unit=20 .* fled=yes$"))
				end
			end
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

		-- the engine dropped the order of the commander: its marker arrives, the build is not there
		local function dropped()
			builderstm:Update()
			assert.is_true(SgoTeam.markerArrived(world, 10))
			builderstm:Update()
		end

		it("that the engine dropped failed: another place, the next job", function()
			world.units[10].cmd = -ids.armmex
			world.frame = ORDER_GRACE + 1
			builderstm:Update()
			assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(10) })
			world.units[10].cmd = nil
			dropped()
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
			assert.are.equal(1, builderstm.counts.failed)
		end)

		-- order 124: the lag grows with the speed of the game, and an order not there yet looks like one dropped
		describe("still on its way", function()
			local orders

			before_each(function()
				orders = #world.orders
				world.frame = ORDER_GRACE + 1
				builderstm:Update()
			end)

			it("does not fail, however late: a marker behind it, once", function()
				assert.are.equal(orders + 1, #world.orders)
				local MARK = lastOrder()
				assert.are.same({ CMD.REMOVE, CMD.WAIT }, MARK.commands)
				assert.are.same({ { CMD.WAIT }, { commander.orderFrame } }, MARK.params)
				assert.are.same({ CMD.OPT_ALT, CMD.OPT_SHIFT }, MARK.options)
				world.frame = 100 * ORDER_GRACE
				builderstm:Update()
				assert.are.same({ orders + 1, 0 }, { #world.orders, builderstm.counts.failed })
				assert.are.same({ "mex", 300, 300 }, { commander.job, commander.x, commander.z })
			end)

			it("goes on when it arrives, its marker behind it, another command in front too", function()
				SgoTeam.markerArrived(world, 10)
				world.units[10].cmd = -ids.armmex
				builderstm:Update()
				world.units[10].cmd, world.units[10].lastCmd = 40, -ids.armmex -- a REPAIR of the engine
				builderstm:Update()
				assert.are.same({ orders + 1, 0, "mex" }, { #world.orders, builderstm.counts.failed, commander.job })
			end)

			it("behind an order before it that goes on: failed only once its marker is there", function()
				world.units[10].cmd = CMD.GUARD
				builderstm:Update()
				assert.are.equal(0, builderstm.counts.failed)
				SgoTeam.markerArrived(world, 10)
				builderstm:Update()
				assert.are.equal(1, builderstm.counts.failed)
			end)

			it("the marker of an order before says nothing of it", function()
				SgoTeam.markerArrived(world, 10)
				commander:Build("mex", commander.key, ids.armmex, 300, 300)
				world.frame = 2 * ORDER_GRACE + 2
				builderstm:Update()
				builderstm:Update()
				assert.are.equal(0, builderstm.counts.failed)
				SgoTeam.markerArrived(world, 10)
				builderstm:Update()
				assert.are.equal(1, builderstm.counts.failed)
			end)

			it("in a queue of more parts, no marker before the last part is sent", function()
				commander:Build("mex", commander.key, ids.armmex, 300, 300)
				commander.REST_QUEUE = { count = 21, next = 21 }
				orders, world.frame = #world.orders, 2 * ORDER_GRACE + 2
				builderstm:Update()
				assert.are.same({ orders, 0 }, { #world.orders, builderstm.counts.failed })
			end)

			it("the marker refused by the outbox is given again", function()
				commander:Build("mex", commander.key, ids.armmex, 300, 300)
				orders, world.frame = #world.orders, 2 * ORDER_GRACE + 2
				world.refuseOrders = true
				builderstm:Update()
				world.refuseOrders = false
				builderstm:Update()
				assert.are.same({ orders + 1, 0 }, { #world.orders, builderstm.counts.failed })
			end)
		end)

		-- order 129 (K5-04): only an order that is not valid is refused, the same one again would be too
		it("that the outbox refused is not given again: a line of the error, and the place failed", function()
			world.refuseOrders = true
			commander:Build("mex", commander.key, ids.armmex, 300, 300)
			assert.matches("^%[SGO order%] refused .* id=10 ", world.echoes[#world.echoes])
			world.refuseOrders = false
			world.frame = ORDER_GRACE + 1
			dropped()
			assert.are.equal(1, builderstm.counts.failed)
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
		end)

		-- order 53: the engine puts a RECLAIM of the wreck on the place in front of the build, from afar too
		it("waits while the engine reclaims the wreck on the place; another command or none: failed", function()
			world.units[10].cmd = CMD.RECLAIM
			world.frame = ORDER_GRACE + 1
			builderstm:Update()
			assert.are.same({ "mex", 0 }, { commander.job, builderstm.counts.failed })
			assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(10) })
			world.units[10].cmd = SgoTeam.CMD.GUARD -- another command
			dropped()
			assert.are.equal(1, builderstm.counts.failed)
			assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
			world.units[10].cmd = nil -- gone
			world.frame = 2 * ORDER_GRACE + 2
			dropped()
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

		-- order 129 (K6-05): the race for a metal spot, while they walk
		describe("to a metal spot promised to a builder of an ally too", function()
			local THIRD = SPOTS[3]
			local mine ---@type integer the frame when the builder 20 arrives, from where it is

			local function turn(arrive, who) -- the job of who is still there
				world.promises[60] = { team = SgoTeam.TEAM + 1, x = THIRD.x, z = THIRD.z, halfX = 16, halfZ = 16 }
				world.promises[60].arrive = arrive
				builderstm.counts.taken = 0
				builderstm:check(who)
				return builderstm.counts.taken == 0
			end

			before_each(function()
				world.frame = ORDER_GRACE + 1
				for _, unitID in ipairs({ 10, 20 }) do
					SgoTeam.place(world, unitID, world.units[unitID].name, 1, 700, 700)
					world.units[unitID].cmd = -ids.armmex
				end
				mine = world.frame + 300 / builder.UNIT.speed * 30
				buildingstm:TakeSpot(3, ids.armmex, 20)
				builder:Build("mex", -3, ids.armmex, THIRD.x, THIRD.z)
			end)

			it("is dropped if the other one arrives first, and written", function()
				assert.is_false(turn(mine - 2, builder))
				assert.is_not.equal(THIRD.x, builder.x)
				assert.matches("job mex dropped, the place is taken by=promise team=ally$", world.echoes[1])
			end)

			it("is kept if both arrive together, or the other one later, or if it is late", function()
				assert.is_true(turn(mine, builder))
				assert.is_true(turn(mine + 2, builder))
				assert.is_true(turn(world.frame - 1, builder))
				assert.equal(THIRD.x, builder.x)
			end)

			it("is kept by the commander, and on a place that is not a metal spot", function()
				commander:Build("mex", -3, ids.armmex, THIRD.x, THIRD.z)
				assert.is_true(turn(mine - 100, commander))
				builder:Build("solar", 9, ids.armsolar, THIRD.x, THIRD.z)
				assert.is_true(turn(mine - 2, builder))
			end)
		end)

		-- T8a: how many build orders fail, where and why, in the black box
		describe("that failed on its place writes a line buildfail", function()
			local function failLines(why)
				local count = 0
				for _, line in ipairs(world.echoes) do
					if line:find(" buildfail ", 1, true) then
						count = count + 1
						assert.matches(
							"buildfail unit=10 def=armcom job=mex what=armmex place=300,300 key=%S+ why="
								.. why
								.. " cause=",
							line
						)
					end
				end
				return count
			end

			before_each(function()
				world.env.DebugGM.BLACKBOX = true
			end)

			it("dropped by the engine", function()
				world.units[10].cmd = nil
				world.frame = ORDER_GRACE + 1
				dropped()
				assert.are.equal(1, failLines("dropped"))
			end)

			it("stuck on its way", function()
				world.units[10].cmd = -ids.armmex
				world.frame = math.max(commander.arrivalFrame, HELP_RECHECK) + 1
				builderstm:Update()
				assert.are.equal(1, failLines("stuck"))
			end)

			it("only with the black box on", function()
				world.env.DebugGM.BLACKBOX = false
				world.units[10].cmd = nil
				world.frame = ORDER_GRACE + 1
				dropped()
				assert.are.same({ 1, 0 }, { builderstm.counts.failed, failLines("dropped") })
			end)
		end)

		-- T8: a place where an order failed is the last choice of every builder
		describe("that failed on its place", function()
			before_each(function()
				world.env.DebugGM.BLACKBOX = true
			end)

			-- the only job is the extractor, of the spots free
			local function onlyMex()
				builderstm.giveJob = function(self, who)
					if not self:tryMex(who) then
						who:Wait()
					end
				end
			end

			local function linesOf(kind)
				local LINES = {}
				for _, line in ipairs(world.echoes) do
					LINES[#LINES + 1] = line:find(" " .. kind .. " ", 1, true) and line or nil
				end
				return LINES
			end

			local function fail() -- the commander, on the spot 1
				world.units[10].cmd = nil
				world.frame = world.frame + ORDER_GRACE + 1
				dropped()
			end

			it("leaves the place to nobody while there is another", function()
				onlyMex()
				fail()
				assert.are.same({ -ids.armmex, 500, 300 }, { orderOf(10) })
				builder.ready = true
				builderstm:assign(builder)
				assert.are.same({ -ids.armmex, 1000, 700 }, { orderOf(20) })
				assert.are.equal(0, #linesOf("buildlast"))
			end)

			it("leaves it to nobody with another job", function()
				buildingstm:TakeSpot(2, ids.armmex, 102)
				buildingstm:TakeSpot(3, ids.armmex, 103)
				buildingstm:Release(-1, 10)
				buildingstm:Failed(-1, 10)
				ecoBuilder:Build("solar", 0, ids.armsolar, 100, 700)
				builderstm.eco1, builder.ready = ecoBuilder, true
				builderstm:assign(builder)
				assert.are.same({ "follow", 30 }, { builder.job, builder.leaderID })
				ecoBuilder:Wait() -- nobody to help
				builderstm:assign(builder)
				assert.are.same({ "mex", -1 }, { builder.job, builder.key })
			end)

			it("gives it with nothing else, the last choice off after, with its lines", function()
				onlyMex()
				buildingstm:TakeSpot(2, ids.armmex, 102)
				buildingstm:TakeSpot(3, ids.armmex, 103)
				fail()
				assert.are.same({ -ids.armmex, 300, 300 }, { orderOf(10) })
				assert.are.equal(0, buildingstm.choice)
				assert.is_true(buildingstm:isFailed(-1))
				local LAST = linesOf("buildlast")
				assert.are.equal(1, #LAST)
				assert.matches("buildlast unit=10 def=armcom job=mex what=armmex place=300,300 key=%-1$", LAST[1])
				fail()
				local FAILS = linesOf("buildfail")
				assert.are.equal(2, #FAILS)
				assert.matches(" last=0$", FAILS[1])
				assert.matches(" last=1$", FAILS[2])
			end)

			it("with nothing else but places that failed, it tries them in turn, not the closest for ever", function()
				onlyMex()
				local KEYS = {}
				for n = 1, 6 do -- the three spots, twice
					fail()
					KEYS[n] = commander.key
				end
				assert.are.same({ -2, -3, -1, -2, -3, -1 }, KEYS)
			end)

			it("gives it again to all when who failed finishes a building of its own, not when it helps", function()
				onlyMex()
				fail()
				create(500, "armsolar", 900, 900, 99)
				commander:Assist(500, false)
				SgoTeam.finished(world, 500)
				assert.is_true(buildingstm:isFailed(-1))
				commander:Build("mex", -3, ids.armmex, 1000, 700)
				create(501, "armmex", 1000, 700, 10)
				assert.is_true(buildingstm:isFailed(-1))
				SgoTeam.finished(world, 501)
				assert.is_false(buildingstm:isFailed(-1))
			end)

			it("gives it again to all when who failed dies", function()
				fail()
				assert.is_true(buildingstm:isFailed(-1))
				commander:OwnerDead()
				assert.is_false(buildingstm:isFailed(-1))
			end)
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

		it("of a builder that stopped on its building goes on with it, the marker still there too", function()
			create(500, "armmex", 300, 300, 10)
			world.units[10].mark = commander.orderFrame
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
			assert.matches("reason=job mex stopped, the place is blocked cause=none fits=true$", world.echoes[1])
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
			assert.are.equal("cause=mobile by=armtank whose=enemy", cause())
			world.units[901] = { name = "armllt", team = SgoTeam.ENEMY_TEAM, x = 316, z = 300 }
			assert.are.equal("cause=fixed by=armllt whose=enemy", cause())
			world.units[901].team = SgoTeam.TEAM
			assert.are.equal("cause=fixed by=armllt whose=ours", cause())
			world.units[901].team = SgoTeam.TEAM + 1 -- another team of the alliance
			assert.are.equal("cause=fixed by=armllt whose=ally", cause())
			world.units[900], world.units[901] = nil, nil
			world.features[1] = { name = "smudge", x = 300, z = 300, blocking = false }
			world.features[2] = { name = "armtank_dead", x = 300, z = 284, blocking = true }
			assert.are.equal("cause=fixed by=armtank_dead whose=feature", cause())
			world.features[1], world.features[2] = nil, nil
			world.units[902] = { name = "armllt", team = SgoTeam.ENEMY_TEAM, x = 317, z = 300 }
			assert.are.equal("cause=terrain fits=false", cause())
		end)
	end)

	-- order 145, S4: api_build_blocking.lua publishes what the game forbids in the rules params of the team
	describe("a building that the game forbids", function()
		before_each(function()
			world.water = function() -- the whole map: a tidal generator has a place anywhere
				return true
			end
			world.ai.economytm.tidal = 20
		end)

		local function energy() -- what the commander makes for the energy
			builderstm:release(commander)
			assert.is_true(builderstm:tryEnergy(commander, {}))
			return world.DEFS[commander.defID].name
		end

		it("is not made: with the tides high, the solar", function()
			assert.are.equal("armtide", energy())
			world.forbidden["unitdef_blocked_" .. ids.armtide] = "terrain_water"
			assert.is_nil(builderstm:DefOf(commander, "tide"))
			assert.are.equal("armsolar", energy())
			world.forbidden = {}
			assert.are.equal("armtide", energy())
		end)

		it("for a kind of builder is made by the others", function()
			world.forbidden["builder_blocked_" .. ids.armcom .. "_" .. ids.armsolar] = "mission_limit"
			assert.is_nil(builderstm:DefOf(commander, "solar"))
			assert.are.equal(ids.armsolar, builderstm:DefOf(builder, "solar"))
		end)

		it("is not the energy of the team: the solar for the wind", function()
			world.ai.economytm.wind = 20
			assert.are.equal("wind", world.ai.managementtm:EnergyKind())
			world.forbidden["unitdef_blocked_" .. ids.armwin] = "terrain_wind"
			assert.are.equal("solar", world.ai.managementtm:EnergyKind())
		end)

		it("is no first lab of the team", function()
			assert.are.equal(ids.armlab, world.ai.labstm:labKinds(world.DEFS[ids.armcom])[1].defId)
			world.forbidden["unitdef_blocked_" .. ids.armlab] = "modoption_blocked"
			for _, UNIT in ipairs(world.ai.labstm:labKinds(world.DEFS[ids.armcom])) do
				assert.are_not.equal(ids.armlab, UNIT.defId)
			end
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
			world.ai.placementtm.commanderRule = "closest" -- not the default
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM } -- for the towers and the radars there (HomeHas)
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

		-- the start: two extractors, two solars, the lab, the third solar, then the lab helped; the spot
		-- left is of another builder, that lets it go at the end if free
		local function throughStart(free)
			buildingstm:TakeSpot(3, ids.armmex, 103)
			commander:OwnerBuilt()
			for _ = 1, 4 do
				done(10)
			end
			done(10, LAB)
			done(10)
			world.flows.energy.pull = 50
			needsAt(30) -- the income of energy is over what is asked: no more is wanted
			if free then
				buildingstm:Release(-3, 103)
			end
		end

		-- the first builders out together (Openings.FIRST_BUILDERS), 21 the last
		local function crew()
			out(22)
			out(23)
			local last = out(21)
			needsAt(world.frame + 30)
			return last
		end

		local function throughBase() -- after crew: the tower by the commander, its unit ID
			return done(10)
		end

		local function alone() -- after crew: the builders but 21 die
			for unitID = 22, 23 do
				builderstm.BUILDERS[unitID]:OwnerDead()
				SgoTeam.dead(world, unitID)
			end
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

		-- order 153 (pandaro): the road on foot counts, not the straight line
		it("makes the energy and the first lab where the road is the shortest", function()
			start()
			world.env.DebugGM.BLACKBOX = true
			commander:OwnerBuilt()
			done(10)
			local x, z ---@type number?, number? the first place asked, behind a wall
			world.ai.pathgm.RoadLength = function(_, _, _, fromX, fromZ, toX, toZ)
				x, z = x or toX, z or toZ
				return math.sqrt((toX - fromX) ^ 2 + (toZ - fromZ) ^ 2) + (toX == x and toZ == z and 5000 or 0)
			end
			done(10)
			for _, name in ipairs({ "armsolar", "armsolar", "armlab" }) do
				local cmdID, placeX, placeZ = jobOf(10)
				assert.are.equal(-ids[name], cmdID)
				assert.matches("placeroad def=" .. name .. " unit=10 ", table.concat(world.echoes, "\n"))
				assert.is_false(placeX == x and placeZ == z)
				x, z, world.echoes = nil, nil, {}
				done(10)
			end
		end)

		-- order 145, S6: the order of the lab is given for failed, then its yard is there all the same (7b8438)
		it("makes the lab again when the yard of an order given for failed dies", function()
			start()
			commander:OwnerBuilt()
			for _ = 1, 4 do
				done(10)
			end
			local _, x, z = jobOf(10)
			builderstm:buildFailed(commander, "stuck")
			local cmdID, nextX, nextZ = jobOf(10)
			assert.are.equal(-ids.armlab, cmdID)
			assert.is_false(x == nextX and z == nextZ)
			create(LAB, "armlab", x, z, 10)
			assert.is_nil(commander.buildingID) -- it goes to the other place
			SgoTeam.dead(world, LAB)
			assert.are.same({ "lab", 1 }, { commander.need, (buildingstm:Count("lab")) })
			builderstm:buildFailed(commander, "stuck")
			assert.are.same({ -ids.armlab, "lab" }, { (jobOf(10)), commander.need })
			create(LAB + 1, "armlab", commander.x, commander.z, 10)
			assert.are.equal(LAB + 1, commander.buildingID)
			SgoTeam.dead(world, LAB + 1) -- the yard of its job too
			assert.are.same({ -ids.armlab, "lab" }, { (jobOf(10)), commander.need })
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

		-- order 114 (pandaro): the commander helps the lab with a spot free too: no tower, no radar
		it("helps the lab after it and the third energy building, whatever energy is wanted", function()
			start()
			commander:OwnerBuilt()
			for _ = 1, 4 do
				done(10)
			end
			done(10, LAB)
			done(10)
			assert.are.same({ CMD.GUARD, LAB }, { jobOf(10) })
			assert.are.equal("assistLab", commander.need)
			recheck()
			assert.are.equal("assistLab", commander.need)
		end)

		-- order 153 (pandaro): one more energy building as soon as the lab is finished
		describe("the third energy building", function()
			local function lab() -- two extractors, two solars, the lab under way
				start()
				buildingstm:TakeSpot(3, ids.armmex, 103)
				world.energy = 990 -- full
				needsAt(20 * 30)
				commander:OwnerBuilt()
				for _ = 1, 4 do
					done(10)
				end
				local _, x, z = jobOf(10)
				create(LAB, "armlab", x, z, 10)
			end

			it("is of the commander once the lab is finished, with the storage full too, and only one", function()
				lab()
				assert.are.equal("lab", commander.need)
				SgoTeam.finished(world, LAB)
				assert.are.same({ -ids.armsolar, "thirdEnergy" }, { (jobOf(10)), commander.need })
				done(10)
				assert.are.same({ CMD.GUARD, LAB }, { jobOf(10) })
			end)

			it("is not made with a third one promised", function()
				lab()
				world.ai.placementtm:Place("solar", ids.armsolar, 99, world.ai.armygm.UNITS.armck)
				SgoTeam.finished(world, LAB)
				assert.are.equal("assistLab", commander.need)
			end)

			it("waits while the metal stalls", function()
				lab()
				managementtm.OPENING.pause = "metal"
				SgoTeam.finished(world, LAB)
				assert.are.equal("assistLab", commander.need)
				recheck() -- the metal does not stall: the turn of ManagementTM sees it
				assert.are.same({ -ids.armsolar, "thirdEnergy" }, { (jobOf(10)), commander.need })
			end)

			it("is before the tower, with a builder out too", function()
				lab()
				managementtm.OPENING.mayLeave = true
				SgoTeam.finished(world, LAB)
				assert.are.equal("thirdEnergy", commander.need)
				done(10)
				assert.are.equal("llt", commander.need)
			end)
		end)

		-- order 114, second trial (pandaro)
		it("has the commander make the tower once a builder is out, then go to the extractors, for good", function()
			start()
			throughStart(true)
			assert.are.equal("assistLab", commander.need)
			local first = out(21)
			needsAt(world.frame + 30)
			assert.are.same({ -ids.armllt, "llt" }, { (jobOf(10)), commander.need })
			assert.are.same({ CMD.GUARD, LAB }, { jobOf(21) })
			assert.are.equal("assistLab", first.need)
			done(10)
			assert.are.same({ -ids.armmex, "expand" }, { (jobOf(10)), commander.need })
			first:OwnerDead()
			SgoTeam.dead(world, 21)
			needsAt(world.frame + 30)
			assert.are.equal(1, managementtm.INPUTS.mayLeave(managementtm))
		end)

		it("the first two builders make the energy that is missing together, else they help the lab", function()
			start()
			throughStart()
			world.energy = 150 -- of 1000, as the metal, at 200
			needsAt(world.frame + 20 * 30)
			local first, second = out(22), out(23)
			assert.are.same({ -ids.armsolar, "energyStall" }, { (jobOf(22)), first.need })
			assert.are.same({ CMD.GUARD, 22 }, { jobOf(23) })
			assert.are.equal("assistEnergy", second.need)
			world.energy = 500
			needsAt(world.frame + 20 * 30)
			assert.are.equal("energyStall", first.need) -- it is finished
			done(22)
			recheck()
			assert.are.same({ "assistLab", "assistLab" }, { first.need, second.need })
		end)

		it("the eco makes the tower then the radar, within the range of the tower from its lab", function()
			start()
			throughStart(true)
			world.env.DebugGM.BLACKBOX = true
			local lab = world.units[LAB]
			create(650, "armllt", lab.x + 1200, lab.z) -- the tower of an extractor: not of the base
			SgoTeam.finished(world, 650)
			commander:OwnerDead() -- it makes no tower
			SgoTeam.dead(world, 10)
			SgoTeam.place(world, 21, "armck", cell(2, 3)).beingBuilt = true
			local first = SgoTeam.behaviour(world, 21)
			world.ai.labstm.LABS[LAB] = { id = LAB, UNIT = world.DEFS[ids.armlab] }
			first:OwnerCreated(nil, nil, nil, LAB)
			assert.are.same({ lab.x, lab.z }, { first.labX, first.labZ })
			world.units[21].beingBuilt = nil
			first:OwnerBuilt()
			out(22)
			out(23)
			managementtm:LookOpening() -- the opening is over, with the tower of the extractor
			assert.are.equal("eco", first.post)
			builderstm:Ready(first)
			assert.is_true(managementtm:OpeningOver())
			local range = world.ai.armygm.UNITS.armllt.RANGE.G
			for _, WANTED in ipairs({ { -ids.armllt, "home:llt" }, { -ids.armrad, "home:radar" } }) do
				local cmdID, x, z = jobOf(21)
				assert.are.same(WANTED, { cmdID, first.need })
				assert.is_true((x - lab.x) ^ 2 + (z - lab.z) ^ 2 <= range ^ 2)
				if first.need == "home:radar" then
					assert.matches("radar who=eco kind=base unit=21 ", table.concat(world.echoes, "\n"))
				end
				done(21)
			end
			assert.are_not.equal("mex", first.job)
		end)

		it("the eco after the opening makes them again if they are lost, and keeps the job", function()
			start()
			throughStart()
			crew()
			local first = builderstm.BUILDERS[22]
			local tower = throughBase()
			assert.is_true(managementtm:OpeningOver())
			SgoTeam.dead(world, tower)
			builderstm:Ready(first)
			assert.are.same({ "eco", "llt", "home:llt" }, { first.post, first.job, first.need })
			assert.is_false(builderstm:ecoDrop(first))
		end)

		it("a builder just out of a lab leaves its yard, to build in the same cell too", function()
			start()
			local x, z = 600, 500
			buildingstm.BlockAt = function()
				return world.grid:RawPosToIndex(x, z)
			end
			buildingstm.Corridor = function()
				return 300, 300
			end
			world.ai.pathgm.NearestFree = function()
				return 300, 300
			end
			SgoTeam.place(world, 21, "armck", cell(2, 3), x, z)
			local other = SgoTeam.behaviour(world, 21)
			other.leaving = true
			other:Build("solar", 1, ids.armsolar, x + 8, z)
			assert.are.same({ CMD.MOVE, 300, 300 }, { orderOf(21) })
			assert.are.same({ -ids.armsolar }, { (orderOf(21, 2)) })
			other:Build("solar", 1, ids.armsolar, x + 8, z)
			assert.are.same({ -ids.armsolar }, { (orderOf(21)) })
			-- order 147: one that flies goes at once
			local WALKS = other.UNIT
			other.UNIT = setmetatable({ mtype = "air" }, { __index = WALKS })
			other.leaving = true
			other:Build("solar", 1, ids.armsolar, x + 8, z)
			assert.are.same({ -ids.armsolar }, { (orderOf(21)) })
		end)

		-- order 52: the two energy buildings before the lab always; after it the rule of the energy
		it("with the storage full makes no energy after the third building: it helps the lab", function()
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
			done(10)
			assert.are.same({ CMD.GUARD, LAB }, { jobOf(10) })
			assert.are.equal("assistLab", commander.need)
		end)

		-- pandaro, 27 December: the crew ends the opening, not a nano turret
		it("is over once the third builder is out, with no nano turret, and stays over when they die", function()
			start()
			throughStart(true) -- with a spot free: no builder expands
			local first, second = out(22), out(23)
			needsAt(world.frame + 30)
			assert.are.same({ "assistLab", "assistLab" }, { first.need, second.need })
			done(10) -- the tower of the commander
			needsAt(world.frame + 30)
			assert.is_false(managementtm:OpeningOver())
			assert.is_true(managementtm.OPENING.MISSING.crew)
			out(21)
			needsAt(world.frame + 30)
			assert.is_true(managementtm:OpeningOver())
			done(10) -- its extractor
			assert.is_false(commander.opening) -- the utility: it expands
			assert.are.equal(0, buildingstm:CountOf(ids.armnanotc))
			alone()
			needsAt(world.frame + 30)
			assert.are.equal(1, builderstm:Crew())
			assert.is_false(managementtm.OPENING.MISSING.crew)
			assert.is_true(managementtm:OpeningOver())
		end)

		it("is not over with three builders one after the other, never out together", function()
			start()
			throughStart()
			for unitID = 21, 23 do
				local builder = out(unitID)
				needsAt(world.frame + 30)
				if unitID == 21 then
					done(10) -- the tower of the commander
				end
				builder:OwnerDead()
				SgoTeam.dead(world, unitID)
			end
			needsAt(world.frame + 30)
			assert.is_true(managementtm.OPENING.MISSING.crew)
			assert.is_false(managementtm:OpeningOver())
		end)

		it("is over without a place for the radar: not a factor of the opening", function()
			start()
			throughStart()
			local tryHome = builderstm.tryHome
			builderstm.tryHome = function(self, who, kind)
				return kind ~= "radar" and tryHome(self, who, kind)
			end
			crew()
			throughBase()
			assert.is_true(managementtm:OpeningOver())
			assert.are.equal(0, buildingstm:CountOf(ids.armrad))
		end)

		it("has the commander make the energy that is missing before the extractors", function()
			start()
			commander:OwnerBuilt()
			for _ = 1, 4 do
				done(10)
			end
			world.energy = 50
			needsAt(20 * 30)
			done(10, LAB)
			assert.are.equal("thirdEnergy", commander.need)
			done(10)
			assert.are.same({ -ids.armsolar, "energyStall" }, { (jobOf(10)), commander.need })
			world.energy = 500
			needsAt(40 * 30)
			done(10)
			assert.are.equal("assistLab", commander.need)
		end)

		it("over while the commander builds an extractor leaves it to finish it", function()
			start()
			throughStart(true)
			out(22)
			needsAt(world.frame + 30)
			done(10) -- the tower
			assert.are.equal("expand", commander.need)
			create(700, "armmex", 1000, 700, 10)
			out(23)
			out(21)
			needsAt(world.frame + 30)
			assert.is_true(managementtm:OpeningOver())
			assert.are.same({ "mex", 700 }, { commander.job, commander.buildingID })
		end)

		it("has no builder expand far from the base too, until it is over", function()
			start()
			throughStart(true)
			builderstm.FarFromBase = function(_, other)
				return not other.isCommander
			end
			crew()
			assert.is_false(managementtm:OpeningOver()) -- the tower is still to come
			local NEEDS = {}
			for unitID = 21, 23 do
				NEEDS[#NEEDS + 1] = builderstm.BUILDERS[unitID].need
			end
			assert.are.same({ "assistLab", "assistLab", "assistLab" }, NEEDS)
		end)

		it("has one builder make the tower without the commander, once the third is out", function()
			start()
			throughStart(true)
			commander:OwnerDead() -- else the tower is of the commander
			SgoTeam.dead(world, 10)
			local function towers() -- how many builders go to make it
				local count = 0
				for unitID = 21, 23 do
					local builder = builderstm.BUILDERS[unitID]
					count = count + (builder and builder.need == "llt" and 1 or 0)
				end
				return count
			end
			out(22)
			out(23)
			recheck()
			assert.are.equal(0, towers())
			out(21)
			recheck()
			assert.are.equal(1, towers()) -- one of them, the others not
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
			needsAt(world.frame + 30)
			builderstm:Ready(first)
			assert.are.same({ -ids.armlab, "lab" }, { (jobOf(21)), first.need })
		end)

		it("goes on when the tower is lost before the third builder: it is made again", function()
			start()
			throughStart()
			out(22)
			needsAt(world.frame + 30)
			SgoTeam.dead(world, done(10))
			out(23)
			out(21)
			needsAt(world.frame + 30)
			assert.is_false(managementtm:OpeningOver())
			builderstm:Ready(commander)
			assert.are.same({ -ids.armllt, "llt" }, { (jobOf(10)), commander.need })
			done(10)
			assert.is_true(managementtm:OpeningOver())
		end)

		it("has the commander make energy when it is emptier than the metal, but while the metal stalls", function()
			start()
			throughStart()
			world.energy, world.flows.energy.income, world.flows.energy.pull = 4, 30, 10
			world.metal, world.flows.metal.income, world.flows.metal.expense = 5, 4, 10
			needsAt(world.frame + 20 * 30)
			assert.equal("metal", managementtm:OpeningPause())
			assert.equal("assistLab", commander.need)
			world.energy, world.metal = 400, 500
			needsAt(world.frame + 20 * 30)
			assert.is_nil(managementtm:OpeningPause())
			assert.are.same({ -ids.armsolar, "energyStall" }, { (jobOf(10)), commander.need })
		end)

		-- order 75 (pandaro): in the opening, while metal or energy stalls, the lab waits; order 83: the commander makes
		-- energy only while the energy stalls
		it("has the commander not make energy while the metal stalls, with a line openpause", function()
			start()
			throughStart()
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
			world.energy, world.flows.energy.income, world.flows.energy.expense = 5, 4, 10
			needsAt(20 * 30)
			assert.equal("energy", managementtm:OpeningPause())
			assert.are.same({ -ids.armsolar, "energyStall" }, { (jobOf(10)), commander.need })
		end)

		it("is over with the three builders and the tower: every builder takes the intents of the utility", function()
			start()
			throughStart()
			crew()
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

			-- the opening over with the builder 21 left, an eco; then the lab dies: a turn after. nano: we have a nano turret
			local function lost(nano)
				first = crew()
				alone()
				homeMade()
				first.post = "eco"
				create(650, "armllt", 600, 500)
				SgoTeam.finished(world, 650)
				if nano then
					create(651, "armnanotc", 600, 400)
					SgoTeam.finished(world, 651)
				end
				assert.is_true(managementtm:OpeningOver())
				world.ai.labstm.T1Again = nil -- the one of LabsTM
				SgoTeam.dead(world, LAB)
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
				first = crew()
				throughBase()
				alone()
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

			it("is made by the builder without a nano turret too: the first builders were all out", function()
				lost(false)
				assert.is_false(world.ai.alliesam:HasFinished(SgoTeam.TEAM, "nano"))
				assert.are.equal(1, builderstm:Crew())
				assert.is_true(builderstm:MakesLab())
				assert.is_true(managementtm:OpeningOver())
				assert.are.same({ "lab", "t1lab" }, { first.job, first.need })
				assert.are_not.equal("lab", commander.job)
			end)

			it("without a builder opens the opening again: the commander makes it", function()
				lost(false)
				first:OwnerDead()
				SgoTeam.dead(world, 21)
				needsAt(world.frame + 60)
				assert.is_false(builderstm:MakesLab())
				assert.is_false(managementtm:OpeningOver())
				builderstm:Ready(commander)
				assert.are.same({ -ids.armlab, "lab" }, { (jobOf(10)), commander.need })
				done(10)
				needsAt(world.frame + 60)
				assert.is_true(managementtm:OpeningOver()) -- the lab is there, not the builders
			end)
		end)

		it("open again takes who follows and the point of the commander, and leaves the posts as they are", function()
			start() -- armck does not build the lab here: no builder can make it again
			throughStart()
			local first = crew()
			local tower = throughBase()
			assert.is_true(managementtm:OpeningOver())
			first.post, first.job, first.leaderID, first.waiting = "eco", "follow", 10, false
			world.ai.signalsam:CommanderAt(SgoTeam.TEAM, 384, 384)
			SgoTeam.dead(world, tower)
			SgoTeam.dead(world, LAB)
			world.ai.labstm.T1Again = nil -- the one of LabsTM: no lab at all
			needsAt(world.frame + 60)
			assert.is_false(managementtm:OpeningOver())
			assert.are.same({ "lab", "assist", "eco" }, { commander.job, first.job, first.post })
			assert.is_nil(first.leaderID)
			commander:Turn(world.frame)
			assert.is_nil(world.ai.signalsam.COMMANDER_X[SgoTeam.TEAM])
		end)

		it("open again, a builder of level 2 has a post; over when the last that can play it dies", function()
			start()
			throughStart()
			local first = crew()
			local tower = throughBase()
			commander:OwnerDead()
			SgoTeam.dead(world, 10)
			SgoTeam.dead(world, tower)
			SgoTeam.dead(world, LAB)
			world.ai.labstm.T1Again = nil -- the one of LabsTM: no lab at all
			needsAt(world.frame + 60)
			assert.is_false(managementtm:OpeningOver())
			SgoTeam.place(world, 40, "armack", cell(2, 2))
			local advanced = SgoTeam.behaviour(world, 40)
			advanced:OwnerBuilt()
			assert.are.equal("mex", advanced.post) -- at once: it does not play the opening
			local second = out(24)
			assert.is_nil(second.post) -- of level 1: not while it is open
			local BUILDERS =
				{ [21] = first, [22] = builderstm.BUILDERS[22], [23] = builderstm.BUILDERS[23], [24] = second }
			for unitID, dying in pairs(BUILDERS) do
				dying:OwnerDead()
				SgoTeam.dead(world, unitID)
			end
			needsAt(world.frame + 60)
			assert.is_true(managementtm:OpeningOver())
		end)

		it("open again, the post of a builder of level 2 dead or fled is taken, of level 1 not (order 95)", function()
			start()
			throughStart()
			local first = crew()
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
			local last = crew()
			throughBase()
			assert.is_true(managementtm:OpeningOver())
			alone()
			last:OwnerDead() -- no expander takes the spot first
			SgoTeam.dead(world, 21)
			assert.are_not.equal(-ids.armmex, (jobOf(10)))
			world.ai.tactictm.MayWork = nil -- of the class again: everywhere, with no areas
			buildingstm:Release(-3, 103)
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
			assert.matches("nanoplace unit=20 where=lab .* reaches=true why=%a+$", world.echoes[#world.echoes])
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
			assert.matches("nanoplace unit=20 where=eco .* reaches=false why=%a+$", world.echoes[#world.echoes])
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
			SgoTeam.fled(world, 50, true) -- in flight no job, the wrecks still there (order 135)
			builderstm:release(engineer)
			builderstm:assign(engineer)
			assert.are.same({ nil, true }, { engineer.job, engineer.waiting })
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
			world.ai.alliesam.Base = function()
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

		it("a place at two thirds of the reach from the closest radar or more, however far; none closer", function()
			local function at(d) -- the only extractor at d from the radar of the base
				MEXES = { 300 + d, 300 }
				return (first())
			end
			assert.same({ false, false, "mex", "mex", "mex" }, {
				at(100) or false,
				at(133) or false,
				at(134),
				at(200),
				at(600),
			})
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

		-- order 153 (pandaro): the one of the home goes by the same limit, not by the range of the tower
		describe("of the home", function()
			local lab = { x = 500, z = 500 } -- where its lab was
			before_each(function()
				SgoTeam.dead(world, 70)
				world.ai.armygm.DEFS[ids.armrad].radarDistance = 2000
				builder.labX, builder.labZ = lab.x, lab.z
			end)

			it("one at 800 from the lab, beyond the range of the tower: none", function()
				create(71, "armrad", lab.x + 800, lab.z, 99)
				assert.is_true(800 > world.ai.armygm.UNITS.armllt.RANGE.G)
				assert.is_true(builderstm:HomeHas(builder, "radar"))
				assert.is_false(builderstm:tryHome(builder, "radar")) -- asked all the same: no place promised
				assert.is_nil(builder.key)
			end)

			it("no radar: near the lab; the one that covered it dead: made", function()
				create(71, "armrad", lab.x + 800, lab.z, 99)
				assert.is_true(builderstm:HomeHas(builder, "radar"))
				SgoTeam.dead(world, 71)
				assert.is_false(builderstm:HomeHas(builder, "radar"))
				assert.is_true(builderstm:tryHome(builder, "radar"))
				local range = world.ai.armygm.UNITS.armllt.RANGE.G
				assert.is_true((builder.x - lab.x) ^ 2 + (builder.z - lab.z) ^ 2 <= range ^ 2)
			end)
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

			it("no place: nothing, the builder goes on helping with no new order", function()
				builder.waiting, builder.helping, builder.job = false, true, "assist"
				local orders = #world.orders
				world.ai.placementtm.PlaceNear = function() end
				assert.same({ nil, false }, { builderstm:LeakRadar(550, 300) })
				assert.same({ true, "assist", false }, { builder.helping, builder.job, builder.waiting })
				assert.equal(orders, #world.orders)
			end)

			it("the first place does not reach the point: let go before the second one is asked", function()
				local STEPS = {}
				world.ai.placementtm.PlaceNear = function(_, _, _, _, _, x)
					STEPS[#STEPS + 1] = "place " .. x
					return #STEPS == 1 and 7 or 8, #STEPS == 1 and 9000 or 550, 300
				end
				buildingstm.Release = function(_, key, id)
					STEPS[#STEPS + 1] = "release " .. key .. " " .. id
				end
				assert.same({ builder, false }, { builderstm:LeakRadar(550, 300, 560, 300) })
				assert.same({ "place 560", "release 7 20", "place 550" }, STEPS)
				assert.equal(8, builder.key)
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

	it("the tower of a place won does not ask the balance, only for an enemy tower (order 95)", function()
		statictm.VOTES[1] = { i = cell(4, 3), defID = ids.armllt, breach = 1, choke = 0 }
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
		assert.is_false(builderstm:mexTower(builder, 1000, 700))
		assert.is_nil(builder.job)
		world.threat = {}
		assert.is_true(builderstm:mexTower(builder, 1000, 700))
		assert.equal("defence", builder.job)
	end)

	-- the layer is the one of the builder of the faction, also where a commander makes the tower
	it("the enemy towers over the base and the place of a tower: for the builder of the faction", function()
		local enemyam, ASKED = world.ai.enemyam, {}
		local BUILDER = world.ai.armygm.UNITS[builderstm.FACTION.builder]
		enemyam.TowersAt = function(_, x, z, UNIT)
			ASKED[#ASKED + 1] = { x, z, UNIT and UNIT.name }
			return 85
		end
		local HOME_FIRED = world.ai.controlam.HOME_FIRED
		world.ai.alliesam.Base = function()
			return 300, 200
		end
		builderstm.LIST = {} -- nobody to flee: only the base is looked at
		builderstm:flee(world.frame)
		assert.is_true(HOME_FIRED[SgoTeam.TEAM])
		local POS = world.grid.CELLS[cell(4, 3)].POS
		statictm.VOTES[1] = { i = cell(4, 3), breach = 1, choke = 0 }
		statictm.Vote = function()
			return 1
		end
		statictm.voteLine = function() end
		builderstm.mayDefend = function()
			return true
		end
		builder.UNIT = world.ai.armygm.UNITS.armcom
		assert.is_nil(statictm:PushTower(builder, 1000, 700))
		assert.same({
			{ 300, 200, BUILDER.name },
			{ POS.x, POS.z, BUILDER.name },
		}, ASKED)
		builderstm.BUILDER = nil -- no builder yet: no base under fire
		builderstm:flee(world.frame)
		assert.is_false(HOME_FIRED[SgoTeam.TEAM])
	end)

	describe("the tower of an extractor", function()
		before_each(function()
			statictm.byCost = function()
				return { ids.armllt }
			end
			builder.ready = true
			world.metal, world.metalStorage = 50, 1000 -- under the 85 of the armllt: the extractor first
			needsAt(0)
		end)

		-- an extractor of ours on the spot k, under way or finished
		local function extractor(unitID, k, finished)
			create(unitID, "armmex", SPOTS[k].x, SPOTS[k].z, 99)
			if finished then
				SgoTeam.finished(world, unitID)
			end
		end

		it(
			"of an extractor that closes nothing none with it: its place for the radar, and no limit left out",
			function()
				builder.pairNext = "tower" -- of one before
				world.metal = 500
				needsAt(1800)
				builder:Build("mex", -2, ids.armmex, SPOTS[2].x, SPOTS[2].z)
				builderstm:pairStart(builder)
				assert.equal("mex", builder.job)
				assert.is_nil(builder.pairNext)
				assert.same({ 500, 300, -2 }, { builder.pairX, builder.pairZ, builder.pairKey })
			end
		)

		-- order 96 (pandaro): who expands makes it only where it closes a breach or a choke
		describe("of who expands", function()
			before_each(function()
				world.env.DebugGM.BLACKBOX = true
				world.metal = 500
				needsAt(1800)
				builder.post = "expansion"
				world.breaches[1001] = { cell(3, 1) } -- 640, 128: 220 from the spot 2, at 500, 300
			end)

			local function takes(who, k, need) -- who takes the extractor of the spot k
				local key, x, z = buildingstm:TakeSpot(k, ids.armmex, who.id)
				who:Build("mex", key, ids.armmex, x, z)
				who.need = need or "expansion"
				builderstm:pairStart(who)
			end

			local function told() -- the last line mextower
				for n = #world.echoes, 1, -1 do
					if world.echoes[n]:find(" mextower ", 1, true) then
						return world.echoes[n]
					end
				end
			end

			it("with the metal of the tower the tower first, that covers the extractor and the breach", function()
				takes(builder, 2)
				assert.same({ "defence", "pairTower", "mex", ids.armllt }, {
					builder.job,
					builder.need,
					builder.pairNext,
					builder.defID,
				})
				local POS = world.grid.CELLS[world.grid:RawPosToIndex(builder.x, builder.z)].POS
				assert.is_true((POS.x - 500) ^ 2 + (POS.z - 300) ^ 2 <= 430 * 430)
				assert.is_true((POS.x - 640) ^ 2 + (POS.z - 128) ^ 2 <= 430 * 430)
				assert.equal(0, buildingstm.SPOT_STATE[2])
				local text = "event=taken unit=20 who=expander level=1 job=mex mex=armmex x=500 z=300 tower=yes"
					.. " why=breach first=tower def=armllt metal=500 cost=85"
				assert.truthy(told():find(text, 1, true))
				builderstm:Ready(builder)
				assert.same({ "mex", "pair", 500, 300 }, { builder.job, builder.need, builder.x, builder.z })
			end)

			it("with less the extractor first, then the tower in the cell decided", function()
				world.metal = 84
				needsAt(3600)
				takes(builder, 2)
				assert.same({ "mex", "tower" }, { builder.job, builder.pairNext })
				assert.truthy(told():find("tower=yes why=breach first=mex", 1, true))
				local decided = builder.pairCell
				world.breaches = {} -- closed meanwhile: the tower anyway
				create(502, "armmex", 500, 300, 20)
				SgoTeam.finished(world, 502)
				assert.same({ "defence", "pairTower" }, { builder.job, builder.need })
				assert.equal(decided, world.grid:RawPosToIndex(builder.x, builder.z))
			end)

			it("the extractor first, then the cell no more safe: no tower, and a line lost", function()
				world.metal = 0
				needsAt(3600)
				takes(builder, 2)
				world.threat[builder.pairCell] = 85
				create(502, "armmex", 500, 300, 20)
				SgoTeam.finished(world, 502)
				assert.are_not.equal("pairTower", builder.need)
				local lines = table.concat(world.echoes, "\n") -- and then its next extractor
				assert.truthy(lines:find("event=lost unit=20 why=unsafe", 1, true))
			end)

			it("the tower first, then the extractor no more safe: none", function()
				takes(builder, 2)
				world.threat[world.grid:RawPosToIndex(500, 300)] = 85
				assert.is_false(builderstm:pairJob(builder))
				assert.is_nil(builder.pairNext)
			end)

			it("no breach nor choke within the range from which it covers the extractor: none", function()
				world.breaches[1001] = { cell(1, 1) }
				takes(builder, 3) -- 1000, 700: over twice 430 from 128, 128
				assert.same({ "mex", nil }, { builder.job, builder.pairNext })
				assert.truthy(told():find("tower=no why=none first=- ", 1, true))
				world.breaches = {}
				takes(builder, 2)
				assert.equal("mex", builder.job)
			end)

			-- order 154 (pandaro): under the least vote no tower, and the builder goes on with its extractor alone
			it("its best vote under the least: the extractor alone, why=low", function()
				statictm.LIGHT_LEAST = 9
				takes(builder, 2)
				assert.same({ "mex", nil }, { builder.job, builder.pairNext })
				assert.truthy(told():find("tower=no why=low first=- ", 1, true))
			end)

			it("not of the eco nor of the start; of the commander that expands", function()
				builder.post = "eco"
				takes(builder, 2)
				assert.equal("mex", builder.job)
				builderstm:release(builder)
				builder.post = "expansion"
				takes(builder, 2, "startMex")
				assert.equal("mex", builder.job)
				builderstm:release(builder)
				takes(commander, 2)
				assert.same({ "defence", "pairTower" }, { commander.job, commander.need })
				assert.truthy(told():find("who=commander level=1", 1, true))
				builderstm.Expands = function() -- it changed step meanwhile
					return false
				end
				assert.is_false(builderstm:pairJob(commander))
			end)
		end)

		-- order 53 (pandaro): the extractor and its tower together, the order by the metal stored
		describe("with its extractor", function()
			before_each(function()
				world.metal = 50
				needsAt(1800)
				builder.post = "expansion"
				world.breaches[1001] = { cell(3, 1) } -- the extractor of the spot 2 closes it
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

			local function take(part) -- the metal stored at part of the storage, then the extractor of who expands
				world.metal = 1000 * part
				needsAt(world.frame + 1800)
				builder:Clear()
				assert.is_true(builderstm:tryMex(builder))
				builder.need = "expansion"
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

			it("with less metal than the tower costs the extractor, then the tower; with none the same", function()
				for _, part in ipairs({ 0.084, 0 }) do
					take(part)
					assert.same({ "mex", "tower", ids.armmex }, { builder.job, builder.pairNext, builder.defID }) -- (the tower of before is a block: out of it first)
					done()
					assert.same({ "defence", "pairTower", -ids.armllt }, { builder.job, builder.need, (orderOf(20)) })
					SgoTeam.dead(world, 502)
					builder:Clear()
					builder.pairNext = nil
				end
			end)

			it("with the metal of the tower the tower, then the extractor, on its place", function()
				take(0.085)
				assert.same({ "defence", "mex", -ids.armllt }, { builder.job, builder.pairNext, (orderOf(20)) })
				done()
				local cmdID, x, z = orderOf(20)
				assert.same({ "mex", "pair", -ids.armmex, 500, 300 }, { builder.job, builder.need, cmdID, x, z })
				assert.is_nil(builder.pairNext)
			end)

			it("the tower first, then no extractor past the line with the army back (order 95)", function()
				local tactictm = world.ai.tactictm
				local function pair(army, behind) -- the extractor taken after the tower, the army and the line so by then
					tactictm.BehindLine = function() end -- no line when the tower is taken
					take(0.15)
					assert.same({ "defence", "mex" }, { builder.job, builder.pairNext })
					SgoTeam.armyIs(tactictm, army)
					tactictm.BehindLine = function()
						return behind
					end
					local taken = builderstm:pairJob(builder)
					builderstm:release(builder)
					SgoTeam.armyIs(tactictm, "line")
					builder.pairNext = nil
					return taken
				end
				assert.is_false(pair("back", false))
				assert.is_true(pair("line", false))
				assert.is_true(pair("back", true))
			end)

			it("the tower without a place it may go to: the extractor alone, one try", function()
				builderstm.mayDefend = function()
					return false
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
			create(70, "armrad", 200, 300, 99) -- at 300 from the spot 2, two thirds of the reach are 267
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

		it("of an expander: before the energy and a farther place; the next job after it", function()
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

		it("under two thirds of the reach from a radar: none", function()
			create(71, "armrad", 700 + 60, 300, 99) -- at 260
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

		it("of one with a tower: the tower first, then the radar", function()
			world.metal, world.metalStorage = 50, 1000
			needsAt(1800)
			statictm.byCost = function()
				return { ids.armllt }
			end
			builder.post = "expansion"
			world.breaches[1001] = { cell(3, 1) }
			makes(builder, 2)
			assert.same({ "defence", "pairTower" }, { builder.job, builder.need })
			builderstm:Ready(builder)
			radarThere(builder, 500, 300)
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
			local baseX, baseZ = world.ai.alliesam:Base(SgoTeam.TEAM)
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
			job(34, 3, 3, "tryHome", "llt")
			job(35, 2, 3, "tryPlace", "llt", ids.armllt, "mix")
			job(36, 2, 3, "tryBuildpower", {})
			job(37, 1, 2, "tryBuildpower", {})
			assert.are.same({
				{ "tryMex", true, -3, -ids.armmex, 1000, 700 }, -- the free spot closest to each (order 42)
				{ "tryMex", true, -1, -ids.armmex, 300, 300 }, -- the opening: by 300, 300
				{ "tryMex", true, -2, -ids.armmex, 500, 300 },
				{ "tryMex", false, "none" },
				{ "tryHome", true, 1359, -ids.armllt, 376, 376 },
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
			world.ai.managementtm:Intents() -- of this frame: their questions are not of a job
			world.ai.labstm:Intents()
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
				false,
				"lab",
				"assistLab",
				false,
				"expand",
				"llt",
				"assistEnergy",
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
					"T2Lab() LabPlace(26,table) T2LabTaken(table,26,table)",
				},
				{ "storage", true, 518, -11, 176, 368, "NearBase(mix,11,table) PlaceNear(mix,11,50,table,384,384)" },
				{ "mstorage", true, 522, -14, 224, 384, "NearBase(mix,14,table) PlaceNear(mix,14,51,table,384,384)" },
				{ "converter", true, 523, -15, 224, 416, "NearBase(mix,15,table) PlaceNear(mix,15,52,table,384,384)" },
				{ "startMex", true, -2, -3, 500, 300, "Mex(table,3,384,128,1000)" },
				{ "startEnergy", true, 1282, -4, 440, 312, "Place(solar,4,54,table)" },
				{ "energyShort", false, "none", nil, nil, nil, "" },
				{ "lab", true, 769, -5, 192, 576, "LabPlace(5,table)" },
				{ "assistLab", false, "none", nil, nil, nil, "" },
				{ "expand", true, -3, -3, 1000, 700, "Mex(table,3,nil,nil,nil)" },
				{ "llt", true, 258, 10, 8, 384, "NanoCentre(1,384,384) BaseTower(table,9,384,384,430)" },
				{
					"assistEnergy",
					true,
					"none",
					10,
					264,
					384,
					"",
				},
			}, GOT)
		end)
	end)

	describe("the enemy and the front of the static (orders 33, 36, 39)", function()
		it("pushRadar: just behind the front point closest to the next spot not known, if it covers it", function()
			local tactictm = world.ai.tactictm
			world.ai.enemyam.STARTS = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }
			world.unknown = { [world.grid:RawPosToIndex(1000, 700)] = true } -- the spot 3, past our side
			tactictm.ClosestAt = function()
				return 700, 600
			end
			local x, z = world.ai.placementtm:pushRadar(ids.armrad, 1000)
			assert.is_true(x <= 700 and z <= 600 and x > 600) -- toward the base, by the radius
			assert.is_nil(world.ai.placementtm:pushRadar(ids.armrad, 200)) -- it does not cover the spot from there
			world.unknown = {}
			assert.is_nil(world.ai.placementtm:pushRadar(ids.armrad, 1000)) -- known: no radar of the push
			local seen = 0 -- block 2: how many frames ago
			world.ai.scoutedam.Known = function(_, i)
				return i ~= world.grid:RawPosToIndex(1000, 700) or seen <= 0
			end
			assert.is_nil(world.ai.placementtm:pushRadar(ids.armrad, 1000))
			seen = 1
			assert.equal(x, (world.ai.placementtm:pushRadar(ids.armrad, 1000))) -- no more in sight: a place at once
		end)

		-- order 91 (pandaro): the antiair in the base and at the front, from the first plane seen; order 108: by post
		describe("AntiairJob", function()
			local inBase, AIR ---@type boolean, table
			-- the builder has the post and has just done a job of it, at x, z
			local function after(post, x, z)
				builder.post, builder.airAfter, builder.airX, builder.airZ = post, post, x or 500, z or 300
				if ecoBuilder.post == post then
					ecoBuilder.post = nil
				end
			end

			before_each(function()
				inBase = true
				AIR = world.DEFS[ids.armrl]
				AIR.RANGE.A = 300
				statictm.byCost = function(_, _, layer)
					return layer == "A" and { ids.armrl } or {}
				end
				world.ai.alliesam.InBase = function()
					return inBase
				end
				world.ai.tactictm.Line = function() -- 300 behind it toward the base (384, 384): 600, 384
					return { 900 }, { 384 }, 1
				end
				world.ai.tactictm.BehindLine = function()
					return true
				end
				after("static")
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

			it("a plane seen and then gone: the tower of the base anyway, by the eco", function()
				world.airThreat, world.airThreatWhy, world.enemies = 50, "plane", {}
				world.frame = 9000
				assert.equal(0, (world.ai.enemyam:GunshipMetal()))
				after("eco")
				assert.is_true(builderstm:AntiairJob(builder))
				assert.same({ "defence", ids.armrl, "antiair:base" }, { builder.job, builder.defID, builder.need })
				assert.is_true(within(384, 384))
				assert.is_nil(statictm:airBase(ecoBuilder)) -- its builder goes there
			end)

			it("a plane seen and then gone: the tower of the front anyway, its range behind the line", function()
				world.airThreat, world.airThreatWhy, world.enemies = 50, "plane", {}
				world.frame, inBase = 9000, false
				assert.is_true(builderstm:AntiairJob(builder))
				assert.same({ "defence", ids.armrl, "antiair:line" }, { builder.job, builder.defID, builder.need })
				assert.is_true(within(600, 384))
			end)

			it("a static in the base too goes to the front; not the eco", function()
				world.airThreat = 50
				SgoTeam.place(world, 80, "armrl", cell(2, 2)) -- 384, 384
				AIR.RANGE.A = 120 -- the point of the front: 780, 384
				assert.equal("line", (statictm:Antiair(builder)))
				builder.post = "eco"
				assert.is_nil(statictm:Antiair(builder))
			end)

			-- order 108 (pandaro)
			it("who expands: its light one beside the extractor just made, also in the base; looked at once", function()
				world.airThreat = 50
				after("expansion", 1000, 700)
				world.env.DebugGM.BLACKBOX = true
				world.echoes = {}
				assert.is_true(builderstm:AntiairJob(builder))
				assert.same({ "defence", ids.armrl, "antiair:mex" }, { builder.job, builder.defID, builder.need })
				assert.is_true(within(1000, 700))
				assert.matches(
					"aatower event=start where=mex name=armrl cell=%d+ unit=20 role=expansion level=1",
					table.concat(world.echoes, "\n")
				)
				builderstm:release(builder)
				local AirThreat = world.ai.enemyam.AirThreat
				world.ai.enemyam.AirThreat = function()
					return false
				end
				after("expansion", 1000, 700)
				assert.is_false(builderstm:AntiairJob(builder))
				world.ai.enemyam.AirThreat = AirThreat -- it went on: no way back to that extractor
				assert.is_false(builderstm:AntiairJob(builder))
			end)

			it("never first, never two in a row, after a job of its post; the post stays", function()
				world.airThreat = 50
				local covered = false
				statictm.Antiair = function()
					if not covered then
						return "line", -9, ids.armrl, 700, 384
					end
				end
				local function done(job, unitID, name) -- a building of the builder finished
					SgoTeam.place(world, unitID, name, 1, 700, 384)
					builder.job, builder.buildingID, builder.antiair = job, unitID, job == "defence" and name == "armrl"
					builderstm:airJobDone(builder)
					builderstm:release(builder)
				end
				builder.airAfter = nil
				assert.is_false(builderstm:AntiairJob(builder)) -- just out
				done("assist", 901, "armllt") -- helped, not its own
				assert.is_false(builderstm:AntiairJob(builder))
				done("defence", 902, "armllt")
				covered = true
				assert.is_false(builderstm:AntiairJob(builder)) -- none lacks: a static asks again
				covered = false
				assert.is_true(builderstm:AntiairJob(builder))
				assert.equal("static", builder.post)
				builderstm:posts(builder)
				assert.equal("static", builder.post)
				done("defence", 903, "armrl")
				assert.is_false(builderstm:AntiairJob(builder)) -- not two in a row
				done("radar", 904, "armrad")
				assert.is_true(builderstm:AntiairJob(builder))
				builderstm:release(builder)
				done("radar", 905, "armrad")
				builder.post = "expansion" -- another post: not after a job of that one
				assert.is_false(builderstm:AntiairJob(builder))
				done("defence", 906, "armllt") -- of who expands the tower goes with the extractor
				assert.is_false(builderstm:AntiairJob(builder))
				done("mex", 907, "armmex")
				assert.is_true(builderstm:AntiairJob(builder))
			end)

			it("a helper, the commander and one fled make none", function()
				world.airThreat = 50
				assert.is_false(builderstm:AntiairJob(commander))
				builder.post = nil
				assert.is_false(builderstm:AntiairJob(builder))
				builder.airAfter = nil
				assert.is_false(builderstm:AntiairJob(builder))
				after("static")
				world.ai.alliesam.Fled = function()
					return true
				end
				assert.is_false(builderstm:AntiairJob(builder))
			end)

			it("in the list of each post, before its next job, also with a breach open", function()
				world.airThreat = 50
				world.breaches[1001] = { cell(3, 1) }
				for post, job in pairs({ static = "staticJob", eco = "ecoJob", expansion = "expansionJob" }) do
					after(post, 700, 384)
					assert.is_true(builderstm[job](builderstm, builder))
					assert.is_true(builder.antiair)
					builderstm:release(builder)
				end
				after("static")
				assert.is_true(builderstm:advancedJob(builder))
				assert.is_true(builder.antiair)
			end)

			it("none within twice the range of one as dear, on the place taken too; one just out", function()
				local function covered(x)
					return statictm:airCovered(ids.armrl, x, 384)
				end
				SgoTeam.place(world, 80, "armrl", 1, 384, 384).beingBuilt = true
				assert.same({ true, false }, { covered(384 + 600), covered(384 + 601) })
				AIR.metalCost = AIR.metalCost + 1 -- of both: as dear
				assert.is_true(covered(984))
				ecoBuilder.job, ecoBuilder.defID, ecoBuilder.x, ecoBuilder.z = "defence", ids.armrl, 1500, 384
				assert.same({ true, false }, { covered(2100), covered(2101) })
				world.airThreat = 50
				after("expansion", 1300, 500)
				local AirOpen = statictm.airOpen
				statictm.airOpen = function() -- the point is free, the place is not
					return true
				end
				assert.is_nil(statictm:Antiair(builder))
				statictm.airOpen = AirOpen
			end)

			-- order 96 (pandaro): only the heavy one asks the income, and not held it is skipped
			it("in the base the next dearer one; a heavy one that the income does not hold is skipped", function()
				local HEAVY, FLAK = 9999, 9998
				world.DEFS[HEAVY] =
					{ defId = HEAVY, name = "armcir", metalCost = 750, techLevel = 1, RANGE = { A = 500, G = 0 } }
				world.DEFS[FLAK] =
					{ defId = FLAK, name = "armflak", metalCost = 800, techLevel = 2, RANGE = { A = 500, G = 0 } }
				world.ai.armygm.DEFS[HEAVY], world.ai.armygm.DEFS[FLAK] = world.DEFS[HEAVY], world.DEFS[FLAK]
				local LIST = { ids.armrl, HEAVY }
				statictm.byCost = function()
					return LIST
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
				LIST[3] = FLAK
				assert.equal(FLAK, (statictm:airBase(builder)))
				income = 30 -- of its cost, 1 / 25
				assert.equal(HEAVY, (statictm:airBase(builder)))
				ecoBuilder.job, ecoBuilder.defID, ecoBuilder.x, ecoBuilder.z = "defence", HEAVY, 400, 400
				assert.equal(FLAK, (statictm:airBase(builder)))
				ecoBuilder.defID = FLAK
				assert.is_nil(statictm:airBase(builder))
			end)

			it(
				"at the front the point closest to the builder without one, a point with no place left till a building is finished",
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
					SgoTeam.place(world, 90, "armsolar", 1)
					SgoTeam.finished(world, 90)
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
				"none where the builder would flee, in a cell open already too: the point left till a building is finished (order 95)",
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
					assert.same(
						{ false, true },
						{ world.ai.controlam.HOME_FIRED[SgoTeam.TEAM], (builderstm:fleesAt(builder, x, z)) }
					)
					local orders = #world.orders
					assert.is_false(builderstm:AntiairJob(builder))
					world.ai.enemyam.STATICS[801], world.threat = nil, {}
					assert.is_false(builderstm:AntiairJob(builder))
					assert.equal(orders, #world.orders)
					SgoTeam.place(world, 90, "armsolar", 1)
					SgoTeam.finished(world, 90)
					assert.is_true(builderstm:AntiairJob(builder))
					assert.same({ key, x, z }, { builder.key, builder.x, builder.z }) -- the place was free
				end
			)

			it("an eco keeps it (order 14bis: it leaves the other towers)", function()
				world.airThreat = 50
				eco20()
				after("eco")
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
				income = 18 -- over 440 / 25: it holds the armhlt
				statictm.STATIC_VOTE = false -- the vote of before order 155: static_post_spec.lua has the one of now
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
				builder.ready, builder.post = true, "static"
				-- the light one votes here too, as a medium: the items do not read the class (below, the case of the classes)
				statictm.classOf = function(self, defID)
					return defID == ids.armllt and "medium" or world.env.StaticTM.classOf(self, defID)
				end
				statictm.covers = function() -- the order of the vote, whatever a tower covers (below, the case with none)
					return true
				end
			end)

			-- order 122 (pandaro): a tower only where it covers something not covered
			it("with nothing to cover none, urgent or not; with the breach open one that covers it", function()
				statictm.covers = nil
				assert.is_false(builderstm:frontTower(builder, true))
				assert.is_false(builderstm:frontTower(builder, false))
				assert.is_nil(builder.job)
				assert.is_true(statictm.voteCount > 0) -- voted, and none made
				world.breaches[1001] = { cell(2, 2) }
				assert.is_true(builderstm:frontTower(builder, false))
				local LINE = world.echoes[#world.echoes]
				assert.truthy(string.find(LINE, "towervote", 1, true))
				assert.truthy(string.find(LINE, " breach=1 ", 1, true))
			end)

			-- order 96 (pandaro): who votes which
			it("the classes: a static never the light one; who expands only its own", function()
				statictm.classOf, statictm.byCost = nil, nil
				local function types(unit) -- the towers voted when it asks for one
					local IN = {}
					statictm:LineTower(unit, false)
					for n = 1, statictm.voteCount do
						IN[world.DEFS[statictm.VOTES[n].defID].name] = true
					end
					builderstm:release(unit)
					return IN
				end
				income = 1000
				world.breaches[1001] = { cell(3, 3) } -- who expands votes only the cells that close something (order 154)
				assert.same({ armbeamer = true, armhlt = true }, types(builder))
				SgoTeam.place(world, 40, "armack", cell(3, 3))
				local t2 = SgoTeam.behaviour(world, 40)
				local ACK = t2.UNIT
				local BUILDS = ACK.BUILDS
				ACK.BUILDS = { "armanni", unpack(BUILDS) }
				t2.ready, t2.post = true, "static"
				local static2 = types(t2)
				t2.post = "mex"
				local expander2 = types(t2)
				ACK.BUILDS = BUILDS
				assert.same({ armpb = true, armanni = true }, static2)
				assert.same({ armpb = true }, expander2)
				commander.ready = true
				assert.same({ armllt = true }, types(commander)) -- by what it does: it expands
			end)

			local function placed()
				return { builder.defID, world.grid:RawPosToIndex(builder.x, builder.z), builder.need }
			end

			local function defended(METAL) -- the defence of every cell, 0 where it is not given
				world.ai.alliesam.CellDefence = function(_, _, i)
					return METAL[i] or 0
				end
			end

			it(
				"puts the cheapest in the hole of the builder, inside the cell; a hole covered is no more one",
				function()
					income = 5 -- it does not hold the armhlt
					assert.is_true(builderstm:frontTower(builder, true))
					assert.same({ ids.armllt, cell(3, 3), "static:hole" }, placed())
					-- the tower that the builder goes to make covers its cell: the next hole
					assert.equal(85, world.ai.alliesam:CellDefence(SgoTeam.TEAM, cell(3, 3)))
					builder:Clear()
					defended({ [cell(3, 3)] = 100 })
					builder.defID, builder.x = nil, nil
					income = 18
					assert.is_true(builderstm:frontTower(builder, true))
					-- a cell from the builder; order 96: the metres are the same for every tower, so the cheaper
					assert.same({ ids.armllt, cell(3, 2), "static:hole" }, placed())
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

			it("with no urgent pair none first; then the best vote: of two as voted the cheapest (order 96)", function()
				defended({ [cell(3, 3)] = 300, [cell(3, 2)] = 100 })
				assert.is_false(builderstm:frontTower(builder, true))
				assert.is_true(builderstm:frontTower(builder, false))
				assert.same({ ids.armllt, cell(3, 3), "static:tower" }, placed())
				local LINE = world.echoes[#world.echoes]
				assert.truthy(string.find(LINE, " tie=armllt>armbeamer", 1, true))
				local text = "towervote def=armllt class=medium cell=%d line=1.00 breach=0 choke=0.00 middle=0.00 fort=0.00"
					.. " near=1.00 nano=0 tread=0.00 balance=0.00 mex=0 apart=1.00 away=1.00 post=static vote=4.00 urgent=false second=armbeamer:%d:4.00"
				assert.truthy(string.find(LINE, string.format(text, cell(3, 3), cell(3, 3)), 1, true))
				-- order 149 bis: before it the line of the small vote: here the first pair, all at 0
				local SMALL = world.echoes[#world.echoes - 1]
				assert.truthy(
					string.find(SMALL, "towersmall post=static now=armllt:640:640:430:4.00:0.00:0:0.00 light=", 1, true)
				)
				assert.is_truthy(
					SMALL:find(
						" light=%- medium=armllt:%S+ popup=%- heavy=armhlt:%S+ plight=%- pmedium=%- ppopup=%- pheavy=%- pairs=%d+ covers=%d+$"
					),
					SMALL
				)
				-- 700 metal have passed in range of the first pair: it is the best of its class by what has passed
				local staticam = world.ai.staticam
				staticam.HOT = { cell(3, 3) }
				staticam.TrafficMetal = function()
					return 700
				end
				world.ai.forecasttm:SmallVote(1, 1, "static", 60)
				LINE = world.echoes[#world.echoes]
				assert.is_truthy(
					LINE:find(" plight=%- pmedium=[%w:.]+:700:[%d.]+ ppopup=%- pheavy=%- pairs=1 covers=1$"),
					LINE
				)
				staticam.HOT = {}
				income = 17 -- it does not hold the armhlt
				builder.job, builder.defID, builder.x = nil, nil, nil -- no heavy one under way
				statictm:Vote(builder)
				local ORDER = {} -- of the same vote: the cheaper
				for n = 1, 2 do
					ORDER[n] = statictm.VOTES[n].defID
				end
				assert.same({ ids.armllt, ids.armbeamer }, ORDER)
				assert.is_nil(voted(ids.armhlt, cell(3, 3)))
			end)

			-- order 96 (pandaro): the others do not ask the income
			it("a heavy tower that the income does not hold is not voted, asked alone too", function()
				local function types(onlyDefID) -- the towers voted, the cheapest first
					statictm:Vote(builder, onlyDefID)
					local IN = {}
					for n = 1, statictm.voteCount do
						IN[statictm.VOTES[n].defID] = true
					end
					return { IN[ids.armllt] == true, IN[ids.armbeamer] == true, IN[ids.armhlt] == true }
				end
				income = 0
				assert.same({ true, true, false }, types())
				assert.same({ false, false, false }, types(ids.armhlt))
				income = 17.5
				assert.same({ true, true, false }, types())
				income = 17.6 -- 440 / 25
				assert.same({ true, true, true }, types())
				statictm.HEAVY = { id = 700, defID = ids.armhlt } -- one under way: held, but not to be made
				assert.same({ true, true, false }, types())
				statictm.HEAVY = nil
			end)

			-- order 96 (pandaro): the metre is the farthest place voted, not the range of the tower
			it("line and near: 1 there, 0 at the farthest place voted, whatever the tower", function()
				statictm:Vote(builder) -- the builder in 3, 3, on the section 3, 2 and 3, 3
				local FAR = { line = 0, near = 0 }
				for n = 1, statictm.voteCount do
					local V = statictm.VOTES[n]
					FAR.line, FAR.near = math.max(FAR.line, V.fromLine), math.max(FAR.near, V.fromBuilder)
				end
				assert.same({ FAR.line, FAR.near }, { statictm.lineFar, statictm.nearFar })
				assert.near(256 * math.sqrt(5), FAR.line, 1e-9) -- 1, 1 from 3, 2
				for _, defID in ipairs({ ids.armllt, ids.armhlt }) do
					local on, one, two = voted(defID, cell(3, 3)), voted(defID, cell(2, 3)), voted(defID, cell(1, 3))
					assert.same({ 1, 1 }, { on.line, on.near })
					assert.near(1 - 256 / FAR.line, one.line, 1e-9)
					assert.near(1 - 512 / FAR.line, two.line, 1e-9)
					assert.near(1 - 256 / FAR.near, one.near, 1e-9)
				end
			end)

			it(
				"line: a place for a breach farther behind than the metre is worth 0; a metre of 0 is worth 1",
				function()
					statictm.byCost = function()
						return { ids.armllt } -- 430: a cell from the section 4, 1
					end
					world.ai.tactictm.LineCells = function()
						return { cell(4, 1) }, 1
					end
					world.breaches[1001] = { cell(1, 3) }
					statictm:Vote(builder)
					assert.near(256 * math.sqrt(2), statictm.lineFar, 1e-9)
					local far = voted(ids.armllt, cell(1, 3))
					assert.same({ 0, 1 }, { far.line, far.breach })
					world.breaches = {}
					statictm.voteAreaX, statictm.voteAreaZ, statictm.voteAreaR = 896, 128, 10 -- only 4, 1
					statictm:Vote(builder)
					statictm.voteAreaR = nil
					assert.same({ 1, 0 }, { statictm.voteCount, statictm.lineFar })
					assert.same({ 1, 0 }, { statictm.VOTES[1].line, statictm.VOTES[1].near })
				end
			)

			-- order 59 (pandaro): at most a cell ahead of the line
			it("a cell past the line only on it or next to it by a side; behind any", function()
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
				HLT.G = hlt
				-- on it, a side ahead, two ahead, across a corner, behind
				assert.same({ true, true, nil, nil, true }, limited)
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
				world.ai.tactictm.BehindLine = function() -- no limit of the line
					return true
				end
				local POS = world.grid.CELLS[cell(2, 2)].POS
				statictm.voteAreaX, statictm.voteAreaZ, statictm.voteAreaR = POS.x, POS.z, 300
				statictm:Vote(builder)
				statictm.voteAreaR, HLT.G = nil, hlt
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

			-- order 63: the gunships enter the balance of the flight of the builders; order 126: the bombers do not
			it("who may fire: a gunship and an armed drone by their metal, not a bomber nor a fighter", function()
				local LIST, PLANE = world.ai.enemyam.LIST, world.DEFS[ids.armthund] -- 145, range 180 on the ground
				LIST[1] = { UNIT = PLANE, x = 640, z = 640 }
				LIST[2] = { UNIT = world.DEFS[ids.armfig], x = 640, z = 640 }
				for category, metal in pairs({ bomber = 0, gunship = 145, drone = 145 }) do
					PLANE.category = category
					world.frame = world.frame + 1
					assert.equal(metal, (world.ai.controlam:MetalAt(640, 640)))
				end
			end)

			it("fort: an advanced zone fortified wins over an empty wing, the rest the same", function()
				world.ai.tactictm.LineCells = function()
					return { cell(4, 2), cell(1, 3) }, 2
				end
				world.units[20].x, world.units[20].z = 384, 128 -- the builder as far from both: 2, 1
				SgoTeam.place(world, 901, "armllt", 1, 1000, 300) -- 936 from the centre of 1, 3
				statictm:Vote(builder)
				-- the armbeamer: the armllt is not far from the one there (apart)
				local fortified, wing = voted(ids.armbeamer, cell(4, 2)), voted(ids.armbeamer, cell(1, 3))
				assert.same({ 1, 0, wing.line }, { fortified.fort, wing.fort, fortified.line })
				assert.near(wing.near, fortified.near, 1e-9)
				assert.near(1, fortified.score - wing.score, 1e-9)
			end)

			it(
				"the breach: the path of StaticAM to our base out of it, open while no tower covers it; urgent",
				function()
					defended({ [cell(3, 3)] = 300, [cell(3, 2)] = 300 }) -- no cell of the section without defence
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
				assert.near(
					V.line + V.breach + V.choke + V.middle + V.fort + V.near + V.nano + V.apart + V.away + 1,
					V.score,
					1e-9
				)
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

			-- order 57: the item mex, the red extractors of ours not covered; order 96: yes or no
			it("the mex: 1 if it covers a red extractor not covered, one or two; a green one does not count", function()
				for unitID, x in pairs({ [601] = 300, [602] = 500 }) do
					create(unitID, "armmex", x, 300, 99)
					SgoTeam.finished(world, unitID)
				end
				statictm:Vote(builder)
				assert.same({ 1, 1 }, { voted(ids.armllt, cell(2, 3)).mex, voted(ids.armllt, cell(3, 3)).mex })
				assert.equal(0, voted(ids.armllt, cell(4, 3)).mex)
				world.reached[world.grid:RawPosToIndex(300, 300)] = false -- both green: their cell is not reached
				statictm:Vote(builder)
				assert.same({ 0, 0 }, { voted(ids.armllt, cell(2, 3)).mex, voted(ids.armllt, cell(3, 3)).mex })
			end)

			-- order 96 (pandaro): the breach weighs as the others, and no item for the last open way
			it("the breach is worth 1, as every item", function()
				world.breaches[1001] = { cell(1, 1) }
				statictm:Vote(builder)
				local V = voted(ids.armllt, cell(2, 2))
				local others = V.line
					+ V.choke
					+ V.middle
					+ V.fort
					+ V.near
					+ V.nano
					+ V.tread
					+ V.mex
					+ V.apart
					+ V.away
				assert.equal(1, V.breach)
				assert.near(others + 1, V.score, 1e-9)
			end)

			-- order 96 (pandaro): far from a tower of the same type
			it(
				"apart: 0 under 130 from one of its type, its part of the range, 1 from the range up and with none",
				function()
					local POS = world.grid.CELLS[cell(3, 3)].POS
					local function apart(i, defID)
						statictm:Vote(builder)
						return voted(defID or ids.armllt, i).apart
					end
					assert.equal(1, apart(cell(3, 3)))
					local CARD = SgoTeam.place(world, 905, "armllt", 1, POS.x + 129, POS.z)
					assert.equal(0, apart(cell(3, 3)))
					CARD.x = POS.x + 215 -- half its range
					assert.near(0.5, apart(cell(3, 3)), 1e-9)
					assert.equal(1, apart(cell(3, 3), ids.armbeamer)) -- of another type
					CARD.x = POS.x + 430
					assert.equal(1, apart(cell(3, 3)))
					CARD.x = 5000
					ecoBuilder.job, ecoBuilder.defID, ecoBuilder.x, ecoBuilder.z =
						"defence", ids.armllt, POS.x + 215, POS.z -- promised to another builder
					assert.near(0.5, apart(cell(3, 3)), 1e-9)
					builder.job, builder.defID, builder.x, builder.z = "defence", ids.armllt, POS.x, POS.z -- its own
					assert.near(0.5, apart(cell(3, 3)), 1e-9)
				end
			)

			-- order 96 (pandaro): the enemy known pulls the towers back
			it(
				"away: the distance from the closest enemy group of the ground over the most of the places; 1 with none",
				function()
					statictm:Vote(builder)
					assert.same({ 1, 0 }, { voted(ids.armllt, cell(3, 3)).away, statictm.awayFar })
					world.blobs.G = { { POS = { x = 1152, z = 640 } }, { POS = { x = 1152, z = 5000 } } } -- on 5, 3
					statictm:Vote(builder)
					local most = 0
					for n = 1, statictm.voteCount do
						most = math.max(most, statictm.VOTES[n].fromEnemy)
					end
					assert.equal(most, statictm.awayFar)
					assert.near(512 / most, voted(ids.armllt, cell(3, 3)).away, 1e-9)
					assert.near(512 / most, voted(ids.armhlt, cell(3, 3)).away, 1e-9)
					assert.near(1024 / most, voted(ids.armllt, cell(1, 3)).away, 1e-9)
				end
			)

			it("the part of the way to the enemy: by the lengths on foot from the starts, 0.5 half way", function()
				local controlam = world.ai.controlam
				controlam.FOOT_OURS[cell(3, 2)], controlam.FOOT_ENEMY[cell(3, 2)] = 300, 300
				controlam.FOOT_OURS[cell(2, 2)], controlam.FOOT_ENEMY[cell(2, 2)] = 100, 300
				assert.same({ 0.5, 0.25 }, { controlam:Advance(cell(3, 2)), controlam:Advance(cell(2, 2)) })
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
			it("middle: 2 p up to 0.5, beyond it 1 - (2 p - 1) * (1 - boldness); the boldness now", function()
				local middle = statictm.MiddleBold
				assert.same({ 0, 0.5, 1, 0 }, { middle(nil, 0.5), middle(0.25, 0.9), middle(0.5, 0), middle(1, 0) })
				assert.near(0.5, middle(0.75, 0), 1e-9) -- the same as 0.25
				assert.same({ 1, 0.5, 0.75 }, { middle(1, 1), middle(1, 0.5), middle(0.75, 0.5) })
				local controlam, TEAM = world.ai.controlam, SgoTeam.TEAM
				controlam.BOLD[TEAM] = { mex = 0.5, advantage = 0.4, area = 0.3, cover = 0.6, tech = 0 }
				world.env.ControlAM.Boldness = function(mex, advantage, area, cover, tech)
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
				assert.same({ ids.armllt, cell(3, 3), "static:tower" }, placed()) -- the cheaper
				assert.truthy(voted(ids.armclaw, cell(3, 3)))
				assert.truthy(
					string.find(
						world.echoes[#world.echoes],
						"balance=0.69 mex=0 apart=1.00 away=1.00 post=static vote=4.00",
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
				assert.near(270 / 830, voted(ids.armhlt, cell(3, 3)).balance, 1e-9)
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
						{ ids.armllt, cell(3, 2) }, -- order 96: the cheaper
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
				local text = "towerveto unit=%d post=static cells=%d voted=%d cell="
				assert.truthy(LINES[1]:find(string.format(text, builder.id, strong, voted), 1, true))
				local i, p = LINES[1]:match("cell=(%d+) p=(%d+%.%d+)")
				i = tonumber(i)
				local POS = world.grid.CELLS[i].POS
				assert.is_true((POS.x - 640) ^ 2 + (POS.z - 900) ^ 2 < 390 * 390) -- a cell left
				local most = -1
				for _, cellI in ipairs(statictm.VOTE_CELLS) do
					local CELL = world.grid.CELLS[cellI].POS
					if (CELL.x - 640) ^ 2 + (CELL.z - 900) ^ 2 < 390 * 390 then
						most = math.max(most, world.ai.controlam:Advance(cellI) or 0)
					end
				end
				assert.equal(string.format("%.2f", most), p) -- the most toward the enemy
				local bold =
					"balance=99%.00 enemy=%d+ ours=0 bold=0%.36 mex=0%.50 advantage=0%.40 area=0%.30 cover=0%.60"
				assert.truthy(LINES[1]:find(bold .. " tech=0%.00$"))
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
					income = 12 -- 230 x FRONT_NANO_M 0.05: 11.5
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

				it("the cells of the best group refused: the other group, the places released (order 131)", function()
					towers("armllt", 900, 400, 900, 460, 960, 400) -- 255
					towers("armhlt", 128, 400) -- 440
					local buildingstm, controlam, KEPT, refused = world.ai.buildingstm, world.ai.controlam, {}, 0
					local PlaceNear, Release = world.ai.placementtm.PlaceNear, buildingstm.Release
					world.ai.placementtm.PlaceNear = function(...)
						local key, x, z = PlaceNear(...)
						if key then
							KEPT[key] = true
						end
						return key, x, z
					end
					buildingstm.Release = function(self, key, id)
						KEPT[key] = nil
						return Release(self, key, id)
					end
					controlam.SafeTo = function(_, _, _, x)
						refused = refused + (x <= 528 and 1 or 0)
						return x > 528
					end
					assert.is_true(builderstm:frontNano(builder))
					local x, z = nanoAt()
					assert.is_true((x - 900) ^ 2 + (z - 400) ^ 2 <= 400 * 400)
					assert.is_true(refused > 0)
					assert.same({ [builder.key] = true }, KEPT)
					local line = world.echoes[#world.echoes]
					assert.truthy(string.find(line, "frontnano towers=3 metal=255", 1, true))
					assert.is_true(tonumber(string.match(line, " tried=(%d+)$")) > refused)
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
				builder.job, builder.key, builder.defID, builder.x, builder.z = "defence", 1, ids.armhlt, 600, 600
				create(700, "armhlt", 600, 600, 20)
				assert.equal(700, statictm.HEAVY.id)
				local text = "bigtower event=start tower=700 def=armhlt need=5"
				assert.truthy(string.find(world.echoes[#world.echoes], text, 1, true))
				SgoTeam.finished(world, 700)
				assert.is_nil(statictm.HEAVY)
				text = "bigtower event=done tower=700 progress=1.00 workers=1"
				assert.truthy(string.find(table.concat(world.echoes, "\n"), text, 1, true))
			end)

			it("a big tower that nobody works on is taken up again before the vote (order 95)", function()
				SgoTeam.place(world, 21, "armck", cell(3, 3))
				local maker = SgoTeam.behaviour(world, 21)
				maker.job, maker.key, maker.defID, maker.x, maker.z = "defence", 1, ids.armhlt, 600, 600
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
				assert.is_nil(statictm.HEAVY)
				assert.are_not.equal(700, builder.buildingID)
			end)

			it("a medium one left under way is taken up again too, a light one not (order 96)", function()
				statictm.classOf = nil
				create(700, "armllt", 600, 600, 99)
				assert.is_false(builderstm:resumeTower(builder))
				create(701, "armbeamer", 640, 700, 99)
				assert.is_true(builderstm:resumeTower(builder))
				assert.equal(701, builder.buildingID)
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

			it("one heavy under way for the team, of level 1 and 2 together; the others go on (order 96)", function()
				local t2 = advanced()
				statictm.byCost = function(_, UNIT)
					return UNIT.techLevel >= 2 and { ids.armpb, ids.armanni }
						or { ids.armllt, ids.armbeamer, ids.armhlt }
				end
				income = 1000
				local function heavies() -- a heavy one voted by the static of level 1, by the one of level 2; the others
					local OUT = {}
					for n, unit in ipairs({ builder, t2 }) do
						statictm:Vote(unit)
						OUT[n], OUT[n + 2] = false, false
						for k = 1, statictm.voteCount do
							local heavy = statictm:classOf(statictm.VOTES[k].defID) == "heavy"
							OUT[n], OUT[n + 2] = OUT[n] or heavy, OUT[n + 2] or not heavy
						end
					end
					return OUT
				end
				t2.post = "static"
				assert.same({ true, true, true, true }, heavies())
				builder.job, builder.key, builder.defID = "defence", 1, ids.armbeamer -- a medium one holds nobody
				builder.x, builder.z = 600, 600
				assert.is_false(statictm:heavyBlocked())
				builder.defID = ids.armhlt -- it goes to make a heavy one
				assert.is_true(statictm:heavyBlocked())
				create(700, "armhlt", 600, 600, 20) -- started
				assert.equal(700, statictm.HEAVY.id)
				assert.same({ false, false, true, true }, heavies())
				SgoTeam.finished(world, 700)
				assert.is_false(statictm:heavyBlocked())
				t2.job, t2.key, t2.defID, t2.x, t2.z = "defence", 2, ids.armpb, 640, 640
				assert.is_false(statictm:heavyBlocked())
				t2.defID = ids.armanni
				assert.is_true(statictm:heavyBlocked())
				create(701, "armanni", 640, 640, 40)
				t2:Clear()
				assert.is_true(statictm:heavyBlocked()) -- started, its builder gone
				SgoTeam.dead(world, 701)
				assert.is_false(statictm:heavyBlocked())
			end)

			it("what a tower needs: its cost over the cheapest, for the balance (order 40)", function()
				assert.same({ 1, 2, 5 }, {
					statictm:towerNeed(builder, ids.armllt),
					statictm:towerNeed(builder, ids.armbeamer),
					statictm:towerNeed(builder, ids.armhlt),
				})
			end)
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
			world.ai.placementtm.commanderRule = "closest" -- not the default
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

		it("writes a line nolab a minute while the team has no lab, and none with one", function()
			play(true)
			world.echoes, world.ai.labstm.LABS = {}, { [900] = {} }
			builderstm:noLabLine(1800)
			assert.equal(0, #world.echoes)
			world.ai.labstm.LABS = {}
			builderstm:noLabLine(1800)
			assert.equal(1, #world.echoes)
			assert.truthy(
				world.echoes[1]:find(" nolab over=%a+ missing=%S+ noplace=%S+ why=%a+ makes=%a+ builders=%d+ job=")
			)
			builderstm:writeStats(1800)
			assert.equal(2, #world.echoes)
			assert.truthy(world.echoes[2]:find("^%[SGO builders%] "))
			for _, line in ipairs(world.echoes) do
				assert.truthy(line:find(" badplaces=%d+ "))
				assert.is_nil(line:find("failed", 1, true)) -- the suite counts a line with this word as an error
			end
		end)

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
