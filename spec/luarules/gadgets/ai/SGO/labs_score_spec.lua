---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local MINUTE = 1800

describe("SGO LabsTM: the score, and ManagementTM", function()
	local world ---@type table
	local labstm, managementtm ---@type table, table
	local ids ---@type table<string, integer>

	local SPOTS = {
		{ x = 300, y = 10, z = 300 },
		{ x = 500, y = 10, z = 300 },
		{ x = 1000, y = 10, z = 700 },
	}

	before_each(function()
		world = SgoTeam.new(SPOTS)
		ids = world.ids
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		labstm, managementtm = world.ai.labstm, world.ai.managementtm
		SgoTeam.place(world, 20, "armck", 1)
		SgoTeam.behaviour(world, 20) -- the side of the team
	end)

	-- a turn of EconomyTM, of ManagementTM and of TacticTM (the choices of LabsTM) at the frame
	local function turnAt(frame)
		world.frame = frame
		world.ai.economytm:Update()
		managementtm:Update()
		world.ai.tactictm:Update()
		managementtm:Intents() -- somebody asks
		labstm:Intents()
	end

	-- the options of both (order 89), by score, of two as high the one of ManagementTM first; and how many over 0
	local function intents()
		local LIST, PLACE, total = {}, {}, 0
		for _, module in ipairs({ managementtm, labstm }) do
			local INTENTS, count = module:Intents()
			total = total + count
			for _, RECORD in ipairs(INTENTS) do
				LIST[#LIST + 1], PLACE[RECORD] = RECORD, #LIST
			end
		end
		table.sort(LIST, function(a, b)
			return a.score > b.score or a.score == b.score and PLACE[a] < PLACE[b]
		end)
		return LIST, total
	end

	local function intent(name) -- its record, and the module it is of
		for _, module in ipairs({ managementtm, labstm }) do
			for _, RECORD in ipairs(module:Intents()) do
				if RECORD.name == name then
					return RECORD, module
				end
			end
		end
	end

	local function names()
		local INTENTS, count = intents()
		local list = {}
		for n = 1, count do
			list[n] = INTENTS[n].name
		end
		return list
	end

	it("has these scores, to the last digit, in this order, of the intents and of a family", function()
		turnAt(0)
		local LIST, count = intents()
		local SCORES = {}
		for n = 1, count do
			SCORES[n] = { LIST[n].name, LIST[n].score }
		end
		assert.same({
			{ "mex", 0.73142857142857154 },
			{ "batch:army", 0.29999999999999993 },
			{ "batch:scout", 0.15000000000000002 },
		}, SCORES)
		assert.same({ "energyWanted", "metalLevel" }, intent("energy").NAMES) -- order 52: the storage full (58)
		local NAMES = {}
		for n = count + 1, #LIST do
			NAMES[#NAMES + 1] = LIST[n].name
		end
		assert.same({
			"energy",
			"storage",
			"mstorage",
			"converter",
			"buildpower",
			"lab",
			"lab:t2",
			"batch:rez", -- no rez lacks (order 30)
		}, NAMES)
		local FAMILY = {}
		for n, RECORD in ipairs(labstm:scoreFamily("batch", nil)) do
			FAMILY[n] = { RECORD.name, RECORD.score }
		end
		assert.same({
			{ "batch:army", 0.29999999999999993 },
			{ "batch:scout", 0.15000000000000002 },
			{ "batch:rez", 0 },
		}, FAMILY)
	end)

	it("wants a lot of rez (batch:rez, order 30) when a rez lacks (MilitaryTM:RezLack), at its weight", function()
		world.rezLack = 1
		turnAt(0)
		local score = nil
		for _, RECORD in ipairs(labstm:scoreFamily("batch", nil)) do
			score = RECORD.name == "batch:rez" and RECORD.score or score
		end
		assert.equal(labstm.WEIGHTS["batch:rez"], score)
	end)

	-- order 122: the free spots are counted up to a number, over which no curve changes
	it("reads the free spots with curves that end where their count stops", function()
		local curves = 0
		for _, module in ipairs({ managementtm, labstm }) do
			for _, OPTION in ipairs(module.OPTIONS) do
				for _, C in ipairs(OPTION.CONSIDERATIONS) do
					for _, SUB in ipairs(C.any or C.all or { C }) do
						if SUB.input == "spots" then
							curves = curves + 1
							assert.is_true(SUB.to <= managementtm.SPOTS_COUNTED, OPTION.name)
						end
					end
				end
			end
		end
		assert.is_true(curves > 0)
	end)

	describe("the score", function()
		it("is the product of the considerations by the weight of the profile", function()
			-- three spots free (counted up to two), the energy full, the metal low: the considerations of mex at 1; no army on either side,
			-- an advantage of 1
			turnAt(0)
			local even = 0.7 + 0.3 * (1 - 0.2 / 0.7)
			local MEX = intent("mex") --[[@as table]]
			assert.near(0.8 * even, MEX.score, 1e-9)
			assert.are.same({ 2, 1, 0.2, 1 }, MEX.VALUES)
			assert.are.same({ 1, 1, 1 }, { MEX.RESULTS[1], MEX.RESULTS[2], MEX.RESULTS[3] })
			assert.near(even, MEX.RESULTS[4], 1e-9)
		end)

		it("is 0 with a consideration at 0, a veto: the intent is not counted", function()
			turnAt(0)
			local _, count = intents()
			for k = 1, #SPOTS do
				world.ai.buildingstm:TakeSpot(k, ids.armmex, 102 + k)
			end
			turnAt(1)
			assert.are.equal(0, intent("mex").score)
			local _, after = intents()
			assert.are.equal(count - 1, after)
		end)

		it("orders the intents: energy before extractors when the energy is wanted, else the extractors", function()
			world.energy, world.metal = 500, 600
			world.flows.energy.income, world.flows.energy.pull = 100, 120 -- order 52: the rule of the energy
			turnAt(0)
			assert.are.equal("energy", names()[1])
			assert.is_true(intent("mex").score > 0)
			world.energy, world.metal = 1000, 200 -- the metal under a quarter: no nano turret by what is stored
			world.flows.energy.income, world.flows.energy.pull = 100, 50
			turnAt(16 * 30) -- the short average of EconomyTM has only the full readings
			assert.are.equal("mex", names()[1])
			assert.is_true(intent("energy").score < intent("mex").score)
		end)

		it("let any number of energy buildings be under way, the energy short or not", function()
			world.energy = 100
			turnAt(0)
			assert.is_nil(intent("energy").pending)
			world.energy = 1000
			turnAt(16 * 30)
			assert.is_nil(intent("energy").pending)
		end)
	end)

	describe("the energy of a builder by its role", function()
		local frame = 0

		before_each(function()
			managementtm.ENERGY_LEVELS = false -- the rule of before order 155: energy_levels_spec.lua has the one of now
		end)

		-- RoleEnergy with the levels over storages of 1000, the income and what is spent of the energy (asked: spent, or
		-- pull)
		local function roleEnergy(role, energy, metal, income, expense, pull)
			world.energy, world.metal = energy, metal
			world.flows.energy.income, world.flows.energy.expense = income, expense
			world.flows.energy.pull = pull or expense
			frame = frame + 16 * 30 -- the short average of EconomyTM has only this reading
			turnAt(frame)
			return managementtm:RoleEnergy(role)
		end

		-- order 52 (pandaro): one rule for every role, asked 1.1 times the income at least and the storage under 0.75
		it(
			"is wanted by every role with 1.2 times the income asked and the storage at 0.5; not at 1.0 nor at 0.9",
			function()
				assert.is_true(roleEnergy("eco", 500, 0, 100, 50, 120))
				assert.is_false(roleEnergy("eco", 500, 0, 100, 50, 100))
				assert.is_false(roleEnergy("eco", 900, 0, 100, 50, 120))
				assert.is_false(roleEnergy("eco", 900, 0, 100, 50, 100))
				assert.is_true(roleEnergy("expansion", 500, 0, 100, 50, 120))
				assert.is_true(roleEnergy("helper", 500, 0, 100, 50, 120))
			end
		)

		it("counts in the asked the converters: what they may eat, not what they eat now", function()
			managementtm.Converters = function()
				return 70, 20 -- capacity, use
			end
			world.energy = 500
			world.flows.energy.income, world.flows.energy.pull = 100, 70 -- 50 of others and the 20 of the converters
			turnAt(16 * 30)
			assert.near(1.2, managementtm.VALUES.energyAsk, 1e-9)
			assert.equal(1, managementtm.VALUES.energyWanted)
		end)

		it(
			"is wanted by every role with the metal over 75% and the energy under 25%, never by an advanced one",
			function()
				assert.is_true(roleEnergy("expansion", 200, 800, 100, 50))
				assert.is_false(roleEnergy("expansion", 300, 800, 100, 50))
				assert.is_false(roleEnergy("expansion", 200, 700, 100, 50))
				assert.is_false(roleEnergy("advanced", 0, 800, 0, 0))
			end
		)
	end)

	-- the score of the option with the inputs of a turn at frame 0 and the ones of VALUES instead
	local function scoreWith(name, VALUES)
		turnAt(0)
		for input, value in pairs(VALUES) do
			local module = managementtm.INPUTS[input] and managementtm or labstm
			module.VALUES[input] = value
		end
		local RECORD, owner = intent(name)
		owner:score(RECORD, nil)
		return RECORD.score
	end

	describe("a consideration of more", function()
		local A = { input = "energyLevel", curve = "linear", from = 0, to = 1 }
		local B = { input = "metalLevel", curve = "linear", from = 0, to = 1 }

		-- a consideration with the inputs of the team
		local function consider(C)
			return world.env.Utility.Consider(C, world.env.LabsTM.ReadInput, labstm, nil)
		end

		before_each(function()
			turnAt(0)
			managementtm.VALUES.energyLevel, managementtm.VALUES.metalLevel = 0.5, 0.8
		end)

		it("any is the most of them, with its floor, and says the input of the most", function()
			local result, value, input = consider({ any = { A, B }, floor = 0.2 })
			assert.is_near(0.2 + 0.8 * 0.8, result, 1e-9)
			assert.are.equal(0.8, value)
			assert.are.equal("metalLevel", input)
		end)

		it("all is the product of them, and says the input of the least", function()
			local result, value, input = consider({ all = { A, B } })
			assert.is_near(0.4, result, 1e-9)
			assert.are.equal(0.5, value)
			assert.are.equal("energyLevel", input)
		end)
	end)

	describe("the energy", function()
		it("is wanted only by the rule (energyWanted, order 52)", function()
			assert.is_true(scoreWith("energy", { energyWanted = 1 }) > 0)
			assert.are.equal(0, scoreWith("energy", { energyWanted = 0, energyLevel = 0.1, energyIncome = 20 }))
		end)
	end)

	-- order 82 (pandaro): one nano turret of the base for every 10 of metal income; order 141, 4 (pandaro): or the metal and
	-- the energy both stored over a quarter
	describe("the nano turrets (buildpower)", function()
		local frame = 0
		local function wanted(metalIncome, nanos, metal, energy)
			world.ai.buildingstm.CountOf = function(_, defID)
				return defID == ids.armnanotc and nanos or 0, 0, 0
			end
			world.metal, world.energy = metal, energy or 1000
			world.flows.metal.income, world.flows.energy.income = metalIncome, 200
			frame = frame + 16 * 30 -- the short average of EconomyTM has only this reading
			turnAt(frame)
			return intent("buildpower").score > 0
		end

		it("one is wanted with 25 of income and 2 nanos", function()
			assert.is_true(wanted(25, 2, 0))
			assert.equal("income", managementtm:NanoWhy())
			assert.is_true(wanted(25, 2, 500)) -- both rules
			assert.equal("income", managementtm:NanoWhy())
		end)

		it("none with 25 of income and 3 nanos", function()
			assert.is_false(wanted(25, 3, 200))
		end)

		it(
			"one over the limit of the income with the metal and the energy at 30%, whole; not with one of the two",
			function()
				assert.is_true(wanted(25, 3, 300, 300))
				assert.equal("stored", managementtm:NanoWhy())
				assert.equal(1, intent("buildpower").RESULTS[1])
				assert.is_true(wanted(2, 3, 300, 300))
				assert.is_false(wanted(25, 3, 300, 200))
				assert.is_false(wanted(25, 3, 200, 300))
			end
		)

		it("one is wanted with the metal storage empty and the energy full", function()
			assert.is_true(wanted(25, 2, 0))
		end)
	end)

	describe("the storages and the converters", function()
		it(
			"a metal storage is due with the metal over 90%, its income over 20 and the energy income over 200, one",
			function()
				local frame = 0
				local function due(metal, metalIncome, energyIncome)
					world.metal = metal
					world.flows.metal.income, world.flows.energy.income = metalIncome, energyIncome
					frame = frame + 16 * 30 -- the short average of EconomyTM has only this reading
					turnAt(frame)
					return managementtm.VALUES.mstorageDue == 1 and intent("mstorage").score > 0
				end
				assert.is_true(due(950, 21, 201))
				assert.is_false(due(850, 21, 201))
				assert.is_false(due(950, 19, 201))
				assert.is_false(due(950, 21, 199))
				world.ai.buildingstm.CountOf = function(_, defID)
					return defID == ids.armmstor and 1 or 0, 0, 0
				end
				assert.is_false(due(950, 21, 201))
			end
		)

		-- order 109 (pandaro): over 0.8 of the storage converters, under it energy
		it(
			"a converter is wanted with the storage over 0.8, energy under it, and not over 80% of the energy converted",
			function()
				world.ai.buildingstm.CountOf = function(_, defID) -- the energy storages made (order 83)
					return defID == ids.armestor and 2 or 0, 0, 0
				end
				world.flows.energy.income, world.flows.energy.pull = 700, 840 -- one armmakr: 70 of 700 converted
				world.energy = 770
				turnAt(16 * 30)
				assert.same({ 0, 0 }, { managementtm.VALUES.converterOver, intent("converter").score })
				assert.equal(1, managementtm.VALUES.energyWanted)
				world.energy = 810
				turnAt(32 * 30)
				assert.same({ 1, 0 }, { managementtm.VALUES.converterOver, managementtm.VALUES.energyWanted })
				assert.is_true(intent("converter").score > 0)
				assert.are.equal(0, scoreWith("converter", { converterOver = 1, converted = 0.8 }))
			end
		)

		it("the part converted is the energy of the converters, with the next one, over the income", function()
			world.ai.buildingstm.CountOf = function(_, defID)
				return defID == ids.armmakr and 2 or 0, 0, 0
			end
			world.flows.energy.income = 700
			turnAt(0)
			assert.is_near(3 * 70 / 700, managementtm.VALUES.converted, 1e-9)
		end)

		-- order 83 (pandaro): an energy storage every 500 of energy income from 250, at most 2, over 0.75 of the
		-- storage as the converter, and before it
		describe("the energy storages", function()
			local frame = 0
			local storages = 0
			local function scores(energyIncome, energy)
				world.ai.buildingstm.CountOf = function(_, defID)
					return defID == ids.armestor and storages or 0, 0, 0
				end
				world.flows.energy.income, world.energy = energyIncome, energy or 810
				frame = frame + 16 * 30 -- the short average of EconomyTM has only this reading
				turnAt(frame)
				return intent("storage").score, intent("converter").score
			end

			before_each(function()
				frame, storages = 0, 0
			end)

			it("at 250 of income first the storage, then the converter", function()
				local storage, converter = scores(250)
				assert.is_true(storage > 0)
				assert.are.equal(0, converter)
				storages = 1 -- started: the energy still over 0.8
				storage, converter = scores(250)
				assert.are.equal(0, storage)
				assert.is_true(converter > 0)
			end)

			it("over 0.75, where the converter does not come yet (order 109)", function()
				local storage, converter = scores(250, 770)
				assert.is_true(storage > 0)
				assert.are.equal(0, converter)
				storages = 1
				storage, converter = scores(250, 770)
				assert.same({ 0, 0 }, { storage, converter })
				storages = 0
				assert.are.equal(0, (scores(250, 740)))
			end)

			it("at 200 the converter and no storage", function()
				local storage, converter = scores(200)
				assert.are.equal(0, storage)
				assert.is_true(converter > 0)
			end)

			it("at 800 with one storage the second", function()
				storages = 1
				local storage, converter = scores(800)
				assert.is_true(storage > 0)
				assert.are.equal(0, converter)
			end)

			it("never a third", function()
				storages = 2
				local storage = scores(5000)
				assert.are.equal(0, storage)
				assert.are.equal(0, managementtm.VALUES.storagesLeft)
			end)

			it("not under 0.75 of the storage", function()
				world.ai.buildingstm.CountOf = function()
					return 0, 0, 0
				end
				world.flows.energy.income, world.energy = 300, 700
				turnAt(16 * 30)
				assert.are.equal(0, intent("storage").score)
			end)
		end)
	end)

	describe("the builders of a lab", function()
		local builders, level ---@type number, integer
		local LAB = {}

		before_each(function()
			builders, level = 0, 1
			LAB.UNIT = world.DEFS[world.ids.armlab] -- order 77: NewLab reads the level of the labs (AirLab)
			for name, fake in pairs({ -- on the real one
				KindOf = function()
					return "bot" .. level, level
				end,
				Builders = function()
					return builders
				end,
			}) do
				world.ai.labstm[name] = fake
			end
		end)

		local function due()
			return (labstm:BuildersDue(LAB))
		end

		-- order 64 (pandaro): one every alive + 3 units of the lab; no most. Orders 89 and 114: the first at once,
		-- the second and the third after a unit each
		it("are due the first at once, two after a unit each, by an advanced lab the first two at once", function()
			builders, LAB.sinceBuilder = 0, 0
			assert.is_true(due())
			for alive, after in ipairs({ 1, 1, 6 }) do
				builders = alive
				LAB.sinceBuilder = after - 1
				assert.is_false(due())
				LAB.sinceBuilder = after
				assert.is_true(due())
			end
			LAB.UNIT, LAB.sinceBuilder = world.DEFS[world.ids.armalab], 0
			builders = 1
			assert.is_true(due())
			builders = 2
			assert.is_false(due())
		end)

		it("with 3 alive the fourth after 6 units; with 6 alive the seventh after 9; no most", function()
			builders, LAB.sinceBuilder = 3, 5
			assert.is_false(due())
			LAB.sinceBuilder = 6
			assert.is_true(due())
			builders, LAB.sinceBuilder = 6, 8
			assert.is_false(due())
			LAB.sinceBuilder = 9
			assert.is_true(due())
			builders, LAB.sinceBuilder = 30, 33
			assert.is_true(due())
		end)

		it("have the rez of a T1 lab wait for the first three, of an advanced lab never", function()
			for alive, waits in pairs({ [0] = true, [2] = true, [3] = false }) do
				builders = alive
				assert.same({ alive, waits }, { alive, labstm:RezWaits(LAB) })
			end
			LAB.UNIT, builders = world.DEFS[world.ids.armalab], 0
			assert.is_false(labstm:RezWaits(LAB))
		end)
	end)

	describe("the opening", function()
		local OPENING ---@type table

		local function open()
			world = SgoTeam.new(SPOTS)
			world.opening = true
			SgoTeam.load(world)
			labstm, managementtm = world.ai.labstm, world.ai.managementtm
			OPENING = managementtm.OPENING
		end

		-- order 95: the jobs by their scores, with the inputs of DATA
		it("gives the jobs by weights and curves, the highest first", function()
			open()
			SgoTeam.place(world, 10, "armcom", 5)
			SgoTeam.place(world, 20, "armck", 5)
			local commander = { id = 10, isCommander = true, UNIT = world.DEFS[ids.armcom] }
			local builder = { id = 20, UNIT = world.DEFS[ids.armck] }
			local far = false
			world.ai.builderstm.FarFromBase = function()
				return far
			end
			local function jobs(who, DATA)
				for _, name in ipairs({
					"labs",
					"labMaker",
					"mexes",
					"generators",
					"crewOut",
					"energyUnderWay",
					"towers",
					"energyMissing",
					"energyLacks",
					"energyWanted",
					"mayLeave",
					"labMade",
					"metalStalls",
				}) do
					managementtm.INPUTS[name] = function()
						return DATA[name] or 0
					end
				end
				world.frame = world.frame + 1
				return table.concat((managementtm:OpeningJobs(who)), " ")
			end
			local function before(mexes, generators) -- the lab
				return jobs(commander, { mexes = mexes, generators = generators })
			end
			assert.equal("startMex startEnergy lab", before(0, 0))
			assert.equal("startMex startEnergy lab", before(1, 0))
			assert.equal("startMex startEnergy lab", before(2, 0))
			assert.equal("startEnergy lab", before(3, 0))
			assert.equal("startEnergy lab", before(3, 1))
			assert.equal("startMex startEnergy lab", before(2, 1)) -- the third is out of reach: the energy
			assert.equal("startMex lab", before(2, 2))
			assert.equal("lab", before(3, 2))
			-- S8: the lab is of the commander only if no builder can make it
			assert.equal("", jobs(builder, {}))
			assert.equal("lab", jobs(builder, { labMaker = 1 }))
			assert.equal("startMex startEnergy", jobs(commander, { labMaker = 1 }))

			-- order 114 (pandaro): the commander helps the lab till a builder is out, then the tower and the extractors
			assert.equal("assistLab", jobs(commander, { labs = 1, energyWanted = 1 }))
			assert.equal("energyStall assistLab", jobs(commander, { labs = 1, energyMissing = 1 }))
			assert.equal("llt expand assistLab", jobs(commander, { labs = 1, energyMissing = 1, mayLeave = 1 }))
			assert.equal("expand assistLab", jobs(commander, { labs = 1, towers = 1, mayLeave = 1 }))
			-- order 153 (pandaro): with the lab finished the third energy building first, one, not while the metal stalls
			local third = { labs = 1, labMade = 1, generators = 2, mayLeave = 1 }
			assert.equal("thirdEnergy llt expand assistLab", jobs(commander, third))
			third.metalStalls = 1
			assert.equal("llt expand assistLab", jobs(commander, third))
			assert.equal("assistLab", jobs(commander, { labs = 1, labMade = 1, generators = 3 }))
			assert.equal("assistLab", jobs(commander, { labs = 1, generators = 2 })) -- the lab under way
			assert.equal("assistLab", jobs(builder, { labs = 1, labMade = 1, generators = 2 }))
			-- the builders: the energy that is missing, all on one building, else the lab
			assert.equal("assistLab", jobs(builder, { labs = 1 }))
			assert.equal("energyStall assistLab", jobs(builder, { labs = 1, energyMissing = 1 }))
			assert.equal(
				"assistEnergy energyStall assistLab",
				jobs(builder, { labs = 1, energyMissing = 1, energyUnderWay = 1 })
			)
			assert.equal(
				"energyStall energyShort assistLab",
				jobs(builder, { labs = 1, energyMissing = 1, energyLacks = 1 })
			)
			-- once the first builders were all out, the tower that the commander did not make
			assert.equal("llt energyShort assistLab", jobs(builder, { labs = 1, crewOut = 1, energyLacks = 1 }))
			assert.equal("assistLab", jobs(builder, { labs = 1, crewOut = 1, towers = 1 }))

			far = true -- with another builder in the base
			assert.equal("expand llt assistLab", jobs(commander, { labs = 1, mayLeave = 1 }))
			assert.equal("energyStall assistLab", jobs(builder, { labs = 1, energyMissing = 1 }))
			SgoTeam.fled(world, 10, true) -- in flight only the jobs of the base
			SgoTeam.fled(world, 20, true)
			assert.equal("energyShort assistLab", jobs(builder, { labs = 1, energyLacks = 1 }))
			assert.equal("llt assistLab", jobs(commander, { labs = 1, mayLeave = 1 }))
			assert.equal("startEnergy lab", jobs(commander, {}))
		end)

		-- order 95: the factors, each a building of the team, an income or its first builders
		local FACTORS = { "lab", "energy", "tower", "crew" }
		local BUILDINGS = { lab = "armlab", tower = "armllt" }
		local CREW = {} ---@type table<integer, table>

		local function out(unitID) -- a builder of level 1 out of its lab
			SgoTeam.place(world, unitID, "armck", 5)
			CREW[unitID] = SgoTeam.behaviour(world, unitID)
			CREW[unitID].exit = 1
		end
		local function dies(unitID)
			CREW[unitID]:OwnerDead()
			world.units[unitID] = nil
		end
		local function gives(name, unitID)
			if BUILDINGS[name] then
				SgoTeam.place(world, unitID, BUILDINGS[name], 5)
			elseif name == "crew" then
				for id = 621, 623 do
					out(id)
				end
			else
				world.ai.economytm.NOW.energy.income = 40
			end
		end

		it("is over with a lab, 40 of energy, a tower and three builders, whatever the one missing before", function()
			for last, missing in ipairs(FACTORS) do
				open()
				for n, name in ipairs(FACTORS) do
					if n ~= last then
						gives(name, 600 + n)
					end
				end
				managementtm:LookOpening()
				assert.same({ missing, false }, { missing, managementtm:OpeningOver() })
				assert.is_true(OPENING.MISSING[missing])
				gives(missing, 600 + last)
				managementtm:LookOpening()
				assert.same({ missing, true }, { missing, managementtm:OpeningOver() })
				world.ai.economytm.NOW.energy.income = 10 -- over for good
				managementtm:LookOpening()
				assert.is_true(managementtm:OpeningOver())
			end
		end)

		it("has the first builders once three are out together, whoever dies later", function()
			open()
			local function crew()
				managementtm:LookOpening()
				return { OPENING.MISSING.crew, managementtm.INPUTS.crewOut(managementtm) }
			end
			out(621)
			out(622)
			assert.same({ true, 0 }, crew())
			dies(621)
			out(623)
			assert.same({ true, 0 }, crew()) -- three were made, two together
			out(624)
			assert.same({ false, 1 }, crew())
			dies(622)
			dies(623)
			assert.same({ false, 1 }, crew())
		end)

		it("has a builder make the lab with a nano turret, or once the first three were out", function()
			for _, name in ipairs({ "nano", "crew" }) do
				open()
				local UNIT = world.ai.armygm.UNITS.armck
				UNIT.BUILDS = { "armlab", unpack(UNIT.BUILDS) } -- as in the game
				out(620)
				managementtm:LookOpening()
				assert.is_false(world.ai.builderstm:MakesLab())
				if name == "nano" then
					SgoTeam.place(world, 604, "armnanotc", 5)
				else
					gives("crew")
				end
				managementtm:LookOpening()
				assert.same({ name, true }, { name, world.ai.builderstm:MakesLab() })
			end
		end)

		it("lacks energy with its storage emptier than the one of the metal, and the metal does not stall", function()
			open()
			local NOW = world.ai.economytm.NOW
			local function lacks(energy, metal, expense)
				NOW.energy.level, NOW.energy.storage = energy, 1000
				NOW.metal.level, NOW.metal.storage, NOW.metal.expense = metal, 500, expense or 0
				managementtm:watchPause()
				return managementtm.INPUTS.energyMissing(managementtm)
			end
			assert.equal(1, lacks(300, 200)) -- more energy than metal, but 0.3 of its storage under 0.4
			assert.equal(0, lacks(500, 200))
			assert.equal(0, lacks(50, 20)) -- both low, the energy fuller
			assert.equal(1, lacks(20, 50))
			assert.equal(0, lacks(20, 50, 1000)) -- the metal stalls
		end)

		-- S8 (pandaro): the lab says if the start lacks
		describe("over, with a builder,", function()
			local function lose(...)
				for _, unitID in ipairs({ ... }) do
					world.units[unitID] = nil
				end
				managementtm:LookOpening()
				return managementtm:OpeningOver()
			end

			local function played(name) -- out of the opening, its first builders dead since, with the builder 20
				open()
				local UNIT = world.ai.armygm.UNITS.armck
				UNIT.BUILDS = { "armlab", unpack(UNIT.BUILDS) } -- as in the game
				local builder
				if name then
					SgoTeam.place(world, 20, name, 5)
					builder = SgoTeam.behaviour(world, 20)
					builder.exit = 1 -- out of its lab
				end
				for n, factor in ipairs(FACTORS) do
					gives(factor, 600 + n)
				end
				managementtm:LookOpening()
				assert.is_true(managementtm:OpeningOver())
				for id = 621, 623 do
					dies(id)
				end
				return builder
			end

			it("is not open again with a lab, whatever else is lost", function()
				played("armck")
				world.ai.economytm.NOW.energy.income = 0
				assert.is_true(lose(603)) -- the tower
			end)

			it("without a lab stays over while a builder can make it; open again, until the lab", function()
				played("armck")
				assert.is_true(lose(601, 603))
				assert.is_true(world.ai.builderstm:MakesLab())
				SgoTeam.fled(world, 20, true)
				assert.is_false(lose())
				SgoTeam.fled(world, 20, false)
				assert.is_false(lose()) -- not over before the lab
				gives("lab", 605)
				assert.is_true(lose()) -- with no tower
			end)

			it("is open again with an engineer only, a builder in flight or one that does not build it", function()
				for _, change in ipairs({ "none", "engineer", "fled", "list" }) do
					local builder = played("armck")
					if change == "engineer" then
						builder.engineer = true
					elseif change == "fled" then
						SgoTeam.fled(world, 20, true)
					elseif change == "list" then
						world.ai.builderstm.CAN_BUILD[ids.armck] = {}
					end
					assert.same({ change, change == "none" }, { change, lose(601) })
				end
			end)

			it("is not open again with a lab under way or promised", function()
				played("armck")
				world.ai.builderstm.CAN_BUILD[ids.armck] = {} -- nobody can make another one
				world.ai.labstm.T1Again = function()
					return nil
				end
				assert.is_true(lose(601))
			end)

			it("is not open again with nobody to play it; with the commander alone it is", function()
				played(nil)
				assert.is_true(lose(601, 603))
				played("armack") -- of level 2: it has jobs of its own
				assert.is_true(lose(601, 603))
				played("armcom")
				assert.is_false(lose(601))
			end)

			it("open again, is over once nobody can play it, and open again with a new builder", function()
				local builder = played("armck")
				world.ai.builderstm.CAN_BUILD[ids.armck] = {}
				assert.is_false(lose(601))
				builder:OwnerDead()
				assert.is_true(lose(20))
				SgoTeam.place(world, 21, "armck", 5)
				SgoTeam.behaviour(world, 21)
				assert.is_false(lose())
			end)

			it("the first one is not over with nobody to play it: the lab makes who does", function()
				open()
				gives("lab", 601)
				assert.is_false(lose())
				assert.is_false(lose())
			end)
		end)

		-- D95-46 (pandaro): a factor without a place is one whose search found none
		describe("with a job without a place", function()
			local builder ---@type table

			local function refused(job) -- the search for its place found none, then a turn: if the opening is over
				world.frame = world.frame + 1
				managementtm:OpeningRefused(job)
				managementtm:LookOpening()
				return managementtm:OpeningOver()
			end

			-- a building of the opening in its place, promised, started or finished as in the game
			local function promise(kind, name)
				local key, x, z = world.ai.placementtm:Place(kind, ids[name], 20, world.ai.armygm.UNITS.armck)
				assert.is_truthy(key)
				return key, x, z
			end
			local function started(unitID, kind, name)
				local _, x, z = promise(kind, name)
				SgoTeam.place(world, unitID, name, 1, x, z).beingBuilt = true
				SgoTeam.created(world, unitID, 20)
			end

			before_each(function()
				open()
				SgoTeam.place(world, 20, "armck", 5)
				builder = SgoTeam.behaviour(world, 20)
			end)

			-- D95-45: without a lab the opening is not over, however long its place lacks
			it("the lab, stays open, with all the others there too, until the lab is finished", function()
				gives("energy")
				gives("tower", 603)
				gives("crew")
				assert.is_false(refused("lab"))
				world.frame = 600 * 30
				assert.is_false(refused("lab"))
				assert.same({}, OPENING.NO_PLACE)
				started(601, "lab", "armlab")
				managementtm:LookOpening()
				assert.is_false(managementtm:OpeningOver())
				SgoTeam.finished(world, 601)
				world.units[601].beingBuilt = nil
				managementtm:LookOpening()
				assert.is_true(managementtm:OpeningOver())
			end)

			it("the tower, is over with the other three, at once; the tower made counts again", function()
				gives("lab", 601)
				gives("energy")
				gives("crew")
				managementtm:LookOpening()
				assert.is_false(managementtm:OpeningOver())
				assert.is_true(refused("llt"))
				gives("tower", 603)
				managementtm:LookOpening()
				assert.same({}, OPENING.NO_PLACE)
			end)

			it("the energy, has a place again once one is promised, before it is started", function()
				gives("lab", 601)
				gives("tower", 603)
				refused("energyShort")
				assert.same({ energy = true }, OPENING.NO_PLACE)
				local key = promise("solar", "armsolar")
				managementtm:LookOpening()
				assert.same({}, OPENING.NO_PLACE)
				refused("energyStall") -- one is promised: not a place that fails
				assert.same({}, OPENING.NO_PLACE)
				world.ai.buildingstm:Release(key, 20)
				refused("startEnergy")
				assert.same({ energy = true }, OPENING.NO_PLACE)
			end)

			it("of a job that makes no factor changes nothing", function()
				assert.is_false(refused("expand"))
				assert.is_false(refused("baseRadar"))
				assert.same({}, OPENING.NO_PLACE)
			end)

			-- what BuildersTM:openingJob calls a search without a place: the tower, the only one missing
			describe("asked by a builder,", function()
				local danger ---@type boolean a cell is left for a threat
				local builderstm ---@type table

				before_each(function()
					builderstm, danger = world.ai.builderstm, false
					gives("lab", 601)
					gives("energy")
					gives("crew")
					managementtm:LookOpening()
					managementtm.OpeningJobs = function()
						return { "llt" }, 1
					end
					world.ai.enemyam.ThreatFor = function()
						return danger and 1 or 0
					end
					world.ai.statictm.BaseTower = function(_, who) -- looks at the cells and finds none
						world.ai.placementtm:openCell("mix", ids.armllt, who.UNIT)
					end
				end)

				local function asks() -- the job is not taken: the factors without a place
					assert.is_false(builderstm:openingJob(builder))
					return OPENING.NO_PLACE
				end

				it("is the tower with no place found", function()
					assert.same({ tower = true }, asks())
				end)

				it("is not one that it does not build", function()
					builderstm.builds = function()
						return false
					end
					assert.same({}, asks())
				end)

				it("is not one of a builder in flight, nor one with a cell left for a threat, that passes", function()
					SgoTeam.fled(world, 20, true)
					assert.same({}, asks())
					SgoTeam.fled(world, 20, false)
					danger = true
					assert.same({}, asks())
					danger = false
					assert.same({ tower = true }, asks())
				end)

				it("is not one found where the builder would flee", function()
					builderstm.dropUnsafe = function()
						return true
					end
					managementtm.OpeningJobs = function()
						return { "startEnergy" }, 1
					end
					assert.same({}, asks())
				end)
			end)
		end)

		it("lacks what is under way, an antiair tower, 39 of energy; a tower given by an ally counts", function()
			open()
			world.ai.economytm.NOW.energy.income = 39
			SgoTeam.place(world, 601, "armlab", 5).beingBuilt = true
			SgoTeam.place(world, 602, "armck", 5).beingBuilt = true
			SgoTeam.behaviour(world, 602)
			SgoTeam.place(world, 603, "armrl", 5)
			managementtm:LookOpening()
			assert.same({ lab = true, energy = true, tower = true, crew = true }, OPENING.MISSING)
			SgoTeam.place(world, 604, "armllt", 5).given = true
			managementtm:LookOpening()
			assert.is_false(OPENING.MISSING.tower)
		end)
	end)

	describe("the share of the army", function()
		-- a unit of the team started and finished at the frame
		local nextID = 1000
		local function finished(name, frame)
			nextID = nextID + 1
			world.frame = frame
			SgoTeam.place(world, nextID, name, 1).beingBuilt = true
			SgoTeam.created(world, nextID)
			SgoTeam.finished(world, nextID)
		end

		local function share(frame)
			turnAt(frame)
			return labstm.VALUES.armyShare
		end

		it("is its target with nothing finished: 0.4 in the opening and after it", function()
			assert.are.equal(0.4, share(0))
			managementtm.OPENING.over = false
			assert.are.equal(0.4, share(1))
		end)

		it("is the metal of the units that fight over the metal of all, in the last ARMY_MINUTES", function()
			finished("armck", 10) -- 110
			finished("armpw", 20) -- 54
			finished("armpw", 30)
			assert.are.equal(108 / 218, share(40))
			assert.are.equal(1, share(10 + 3 * MINUTE)) -- the builder is out of the window
			assert.are.equal(0.4, share(30 + 3 * MINUTE)) -- and all
		end)

		-- the inputs of a team that spent, read one by one after the builder left the window, in an order
		local function readAll(reverse)
			world = SgoTeam.new(SPOTS)
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			labstm, managementtm = world.ai.labstm, world.ai.managementtm
			SgoTeam.place(world, 20, "armck", 1)
			SgoTeam.behaviour(world, 20)
			finished("armck", 10)
			finished("armpw", 20)
			finished("armllt", 30)
			turnAt(40)
			world.frame = 10 + 3 * MINUTE
			local NAMES = {}
			for _, class in ipairs({ world.env.ManagementTM, world.env.LabsTM }) do
				for name in pairs(class.INPUTS) do
					NAMES[#NAMES + 1] = name
				end
			end
			table.sort(NAMES, function(a, b)
				return (a < b) ~= reverse
			end)
			local VALUES = {}
			for _, name in ipairs(NAMES) do
				local module = managementtm.INPUTS[name] and managementtm or labstm
				VALUES[name] = not module.GROUP_INPUTS[name] and module:Input(name) or nil
			end
			return VALUES
		end

		it("gives the same inputs read in any order: the window moves before any of them", function()
			local FORWARD = readAll(false)
			local BACKWARD = readAll(true)

			assert.are.equal(54 / (54 + 85), FORWARD.armyShare)
			assert.are.same(FORWARD, BACKWARD)
		end)

		it("does not count a unit given to us finished: no metal was spent on it", function()
			finished("armpw", 10)
			finished("armllt", 10)
			local function spent()
				return { labstm.spentAll, labstm.spentArmy }
			end
			local before = spent()
			assert.same({ 54 + 85, 54 }, before) -- a tower is in the metal spent, not in the army
			for id, name in pairs({ [3001] = "armack", [3002] = "armpw", [3003] = "armllt", [3004] = "armmex" }) do
				SgoTeam.place(world, id, name, 1)
				SgoTeam.given(world, id, SgoTeam.ENEMY_TEAM + 7)
			end
			assert.same(before, spent())
			finished("armpw", 20) -- built by us: spent as before
			assert.same({ before[1] + 54, before[2] + 54 }, { labstm.spentAll, labstm.spentArmy })
		end)

		it("does not count a unit resurrected: there whole, no metal was spent on it (order 128)", function()
			finished("armpw", 10)
			SgoTeam.place(world, 3001, "armpw", 1).whole = true
			SgoTeam.created(world, 3001)
			SgoTeam.finished(world, 3001)
			assert.same({ 54, 54 }, { labstm.spentAll, labstm.spentArmy })
		end)

		-- before the card said given: { 110 + 54 + 85, 54 } and 54 / 249, the tower given under way counted when it was
		-- finished
		it("on the same events: built, given finished, given under way then finished by us", function()
			finished("armck", 10) -- 110, not army
			finished("armpw", 20) -- 54, army
			SgoTeam.place(world, 3002, "armpw", 1)
			SgoTeam.given(world, 3002, SgoTeam.ENEMY_TEAM + 7)
			SgoTeam.place(world, 3005, "armllt", 1).beingBuilt = true
			SgoTeam.given(world, 3005, SgoTeam.ENEMY_TEAM + 7)
			world.frame = 40
			SgoTeam.finished(world, 3005)
			assert.same({ 110 + 54, 54 }, { labstm.spentAll, labstm.spentArmy })
			assert.are.equal(54 / (110 + 54), share(50))
		end)

		it("over its target makes the labs want fewer units that fight", function()
			for _ = 1, 5 do
				finished("armck", 10)
			end
			turnAt(20)
			local under = intent("batch:army").score
			for _ = 1, 20 do
				finished("armpw", 30)
			end
			turnAt(40)
			assert.is_true(intent("batch:army").score < under)
		end)
	end)

	describe("a pick", function()
		local GROUP = { who = "made:1" }
		local executor ---@type table
		local ready ---@type number of the first option

		before_each(function()
			ready = 1
			world.ai.militarytm = {
				Force = function()
					return 1000
				end,
				RezLack = function()
					return 0
				end,
				ScoutWant = function()
					return 3
				end,
				Known = function()
					return 0
				end,
			}
			-- a family of the spec with two options: the first weighs 1, its input ready; the other 0.5, its input at 1
			world.env.LabsTM.AddInput("firstReady", function()
				return ready
			end, true)
			world.env.LabsTM.AddInput("otherReady", function()
				return 1
			end, true)
			local LIST = {}
			for n, name in ipairs({ "first", "other" }) do
				LIST[n] = labstm:newRecord({
					name = "made:" .. name,
					family = "made",
					CONSIDERATIONS = { { input = name .. "Ready", curve = "linear", from = 0, to = 1 } },
				}, 1000 + n)
			end
			labstm.FAMILIES.made = LIST
			labstm.WEIGHTS = setmetatable({ ["made:first"] = 1, ["made:other"] = 0.5 }, { __index = labstm.WEIGHTS })
			executor = { refused = {}, asked = {} }
			function executor.Accept(this, RECORD, who)
				assert.are.equal(GROUP, who)
				this.asked[#this.asked + 1] = RECORD.name
				return not this.refused[RECORD.name]
			end
		end)

		local function pick()
			local RECORD = labstm:Pick(GROUP, "made", executor, GROUP)
			return RECORD and RECORD.name
		end

		-- the score of the intent of the family, as the last pick scored it
		local function score(name)
			for _, RECORD in ipairs(labstm.FAMILIES.made) do
				if RECORD.name == name then
					return RECORD.score
				end
			end
		end

		-- the weight of the first, the others as they are
		local function weighFirst(weight)
			labstm.WEIGHTS = setmetatable({ ["made:first"] = weight }, { __index = labstm.WEIGHTS })
		end

		it("is the best intent of the family that the executor does", function()
			assert.are.equal("made:first", pick())
			executor.refused["made:first"] = true
			assert.are.equal("made:other", pick())
			assert.are.same({ "made:first", "made:first", "made:other" }, executor.asked)
		end)

		it("is none when the executor does none, or all are vetoed", function()
			executor.refused["made:first"], executor.refused["made:other"] = true, true
			assert.is_nil(pick())
			assert.is_nil(labstm.CHOSEN[GROUP])
		end)

		it("keeps its intent while another beats it by no more than COMMIT", function()
			assert.are.equal("made:first", pick())
			local other = score("made:other")
			weighFirst(other / 1.2) -- the other 20% more
			assert.are.equal("made:first", pick())
			weighFirst(other / 1.5) -- 50% more
			assert.are.equal("made:other", pick())
		end)

		it("is new after the intent is let go: the best one", function()
			assert.are.equal("made:first", pick())
			weighFirst(score("made:other") / 1.2)
			labstm:Release(GROUP)
			assert.are.equal("made:other", pick())
		end)

		it("leaves an intent that is vetoed", function()
			assert.are.equal("made:first", pick())
			ready = 0
			assert.are.equal("made:other", pick())
		end)

		it("is kept against an intent that the executor failed at its pick", function()
			weighFirst(0.2)
			executor.refused["made:other"] = true
			world.frame = 1
			assert.are.equal("made:first", pick())
			executor.refused["made:other"] = nil
			assert.are.equal("made:other", pick())
		end)
	end)

	describe("the defence", function()
		before_each(function()
			world.ai.mapgm.METALS = {}
		end)

		describe("the advantage", function()
			it("is the ArmyRatio of ControlAM: our army over the one of an enemy team", function()
				turnAt(0)
				assert.are.equal(1, labstm.VALUES.advantage)
				world.ai.alliesam.PURPOSES[SgoTeam.TEAM].armyMetal, world.enemyArmy = 900, 300
				turnAt(1)
				assert.are.equal(1200 / 600, labstm.VALUES.advantage)
			end)

			it("behind, wants the eco before the lots of the army", function()
				turnAt(0)
				local even = {}
				for _, name in ipairs({ "mex", "batch:army" }) do
					even[name] = intent(name).score
				end
				world.ai.alliesam.PURPOSES[SgoTeam.TEAM].armyMetal, world.enemyArmy = 0, 1200 -- 300 / 1500: behind
				turnAt(2)
				assert.is_true(intent("mex").score > even.mex)
				assert.is_true(intent("batch:army").score < even["batch:army"])
			end)
		end)
	end)

	describe("an input asked alone", function()
		it("is worked out once a frame, not again by the refresh of the frame unless forced", function()
			local INPUTS = world.env.LabsTM.INPUTS
			local baseThreat, calls = INPUTS.baseThreat, 0
			INPUTS.baseThreat = function(self)
				calls = calls + 1
				return baseThreat(self)
			end
			finally(function()
				INPUTS.baseThreat = baseThreat
			end)
			turnAt(10)
			calls = 0
			world.frame = 11
			assert.equal(0, labstm:Input("baseThreat"))
			labstm:Input("baseThreat")
			labstm:refresh(false)
			assert.equal(1, calls)
			labstm:refresh(true)
			assert.equal(2, calls)
			world.frame = 12
			labstm:refresh(false)
			labstm:Input("baseThreat")
			assert.equal(3, calls)
		end)
	end)

	describe("the inputs in the turn (order 128)", function()
		local LINES, INPUTS, calls, baseThreat, was ---@type table, table, integer, function, boolean

		before_each(function()
			LINES, calls = world.env.DebugGM.LINES, 0
			INPUTS = world.env.LabsTM.INPUTS
			baseThreat, was = INPUTS.baseThreat, LINES.tacticStats
			INPUTS.baseThreat = function(self)
				calls = calls + 1
				return baseThreat(self)
			end
			world.frame = 57
		end)

		after_each(function()
			INPUTS.baseThreat, LINES.tacticStats = baseThreat, was
		end)

		it("are not worked out with no line to write: who asks does it, in its frame", function()
			LINES.tacticStats = false
			labstm:look()
			assert.equal(0, calls)
			world.frame = 60
			labstm:Intents()
			assert.same({ 1, 60 }, { calls, labstm.valuesFrame })
		end)

		it("are not worked out for the lines nor for the drawing, that read them as last asked", function()
			LINES.tacticStats = true
			local tactictm, LINE = world.ai.tactictm, {}
			for _, module in ipairs({ managementtm, labstm }) do
				module.writeLine = function(_, _, RECORD)
					LINE[#LINE + 1] = RECORD.name
				end
			end
			assert.matches(" | build %- 0.00 | advantage 0.00$", tactictm:stateText()) -- nobody asked yet
			managementtm:look()
			labstm:look()
			assert.same({ 0, -1, -1, 0 }, { calls, labstm.valuesFrame, managementtm.valuesFrame, #LINE })
			managementtm:Intents()
			labstm:Intents()
			world.frame = 60
			managementtm:look()
			managementtm:look()
			labstm:ChoiceTurn()
			assert.same({ managementtm:firstBuild().name }, LINE) -- once, till it changes
			assert.matches(" | build " .. LINE[1] .. " %d+%.%d%d | advantage 1.00$", tactictm:stateText())
			assert.same({ 1, 57, 57 }, { calls, labstm.valuesFrame, managementtm.valuesFrame })
		end)

		it("are not worked out for the summary, that has the ones of the last question", function()
			LINES.tacticStats = true
			world.frame = MINUTE
			labstm:Intents()
			managementtm.Input = function()
				error("a line asks an input")
			end
			labstm:ChoiceTurn()
			assert.same({ 1, 2 * MINUTE }, { calls, labstm.nextSummary })
		end)
	end)

	describe("the cells not seen", function()
		it("are the mean age of ScoutedAM over the game, 0 till the opening is over", function()
			local over = false
			managementtm.OpeningOver = function()
				return over
			end
			world.ai.scoutedam.Unscouted = function()
				return 0.5
			end
			turnAt(0)
			assert.are.equal(0, labstm.VALUES.unscouted)
			over = true
			turnAt(57)
			assert.are.equal(0.5, labstm.VALUES.unscouted)
			assert.is_nil(labstm.cursor)
		end)
	end)

	describe("the scouts of a lab", function()
		it("are over the ones wanted of their kind: of the air half of the ground, the radar planes few", function()
			local ScoutKind = world.env.LotsGM.ScoutKind
			assert.same({ "ground", "air", "radar" }, {
				ScoutKind({ mtype = "bot", radarDistance = 0 }),
				ScoutKind({ mtype = "air", radarDistance = 1140 }), -- armpeep
				ScoutKind({ mtype = "air", radarDistance = 2500 }), -- armawac
			})
			local kind = "ground"
			local SCOUT_KINDS = world.ai.alliesam.PURPOSES[SgoTeam.TEAM].SCOUT_KINDS
			SCOUT_KINDS.ground, SCOUT_KINDS.air, labstm.SCOUT_QUEUED.radar = 2, 1, 1
			labstm.ScoutKindOfLab = function()
				return kind
			end
			world.ai.scouttm.ScoutWant = function()
				return 4
			end
			local INPUTS, LAB = world.env.LabsTM.INPUTS, { BATCHES = {} } ---@type table, table
			local ratios = {}
			for _, name in ipairs({ "ground", "air", "radar" }) do
				kind = name
				ratios[#ratios + 1] = INPUTS.scoutRatio(labstm, LAB)
			end
			assert.same({ 2 / 4, 1 / (0.5 * 4), 1 / 1 }, ratios)
		end)
	end)

	describe("the line", function()
		it("has the first three options, their scores and the considerations of the first", function()
			turnAt(0)
			local INTENTS = intents()
			labstm:writeLine({ who = "lab:600" }, INTENTS[2], INTENTS, nil)
			assert.matches(
				"^%[SGO tactic%] team=1 frame=0 who=lab:600 chose=batch:army score=0.30"
					.. " top=mex:0.73,batch:army:0.30,batch:scout:0.15"
					.. " why=armyQuota:1.00>0.60,metalIncome:0.00>0.50,advantage:1.00>1.00,labRoleQuota:0.00>1.00$",
				world.echoes[#world.echoes]
			)
		end)
	end)

	describe("the switches of the lines", function()
		-- the family, the line that it writes, and a call that writes one
		local CASES = {
			{
				"tactic",
				"^%[SGO tactic%] team=1 frame=0 gift armack 5 %-> team 4$",
				function()
					world.ai.labstm:roleLine("gift", "armack 5 -> team 4")
				end,
			},
			{
				"t2",
				"^%[SGO t2%] team=1 frame=0 event=chose lab=1$",
				function()
					world.ai.labstm:t2Line("chose", "lab=1")
				end,
			},
			{
				"lab",
				"^%[SGO lab%] team=1 frame=0 who=team chose=none score=0.00 top= why= choice=first weight=0.00 out= reach=$",
				function()
					world.ai.labstm:labLine("first", nil, {})
				end,
			},
			{
				"tacticStats",
				"^%[SGO opening%] team=1 frame=0 event=start",
				function()
					managementtm:openingLine("start")
				end,
			},
			{
				"reclaim",
				"^%[SGO reclaim%] team=1 frame=0 cell=3 room=reclaim why=covered panel=9 builder=20$",
				function()
					world.ai.builderstm:reclaimLine({ id = 20 }, 3, "reclaim", "covered", 9)
				end,
			},
			{
				"idle",
				"^%[SGO idle%] builder team=1 unit=20 name=armck job=nil last=%- frame=0 reason=r$",
				function()
					local builder = { id = 20, UNIT = world.DEFS[ids.armck], lastOrder = "-" }
					world.ai.builderstm:IdleLine(builder, "r")
				end,
			},
		}

		it("write a family only while its switch is on, the same line as before", function()
			local LINES = world.env.DebugGM.LINES
			for _, CASE in ipairs(CASES) do
				local family, pattern, write = CASE[1], CASE[2], CASE[3]
				local was = LINES[family]
				for _, on in ipairs({ false, true }) do
					world.echoes, world.labLines = {}, {}
					LINES[family] = on
					write()
					local written = #world.echoes > 0 and world.echoes or world.labLines
					assert.equal(on and 1 or 0, #written, family)
					if on then
						assert.matches(pattern, written[1])
					end
				end
				LINES[family] = was
			end
		end)
	end)
end)
