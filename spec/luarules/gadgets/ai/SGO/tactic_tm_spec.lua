---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local MINUTE = 1800

describe("SGO TacticTM and ManagementTM", function()
	local world ---@type table
	local tactictm, managementtm ---@type table, table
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
		tactictm, managementtm = world.ai.tactictm, world.ai.managementtm
		SgoTeam.place(world, 20, "armck", 1)
		SgoTeam.behaviour(world, 20) -- the side of the team
	end)

	-- a turn of EconomyTM, of ManagementTM and of TacticTM at the frame
	local function turnAt(frame)
		world.frame = frame
		world.ai.economytm:Update()
		managementtm:Update()
		tactictm:Update()
	end

	-- the options of both (order 89), by score, of two as high the one of ManagementTM first; and how many over 0
	local function intents()
		local LIST, PLACE, total = {}, {}, 0
		for _, module in ipairs({ managementtm, tactictm }) do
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
		for _, module in ipairs({ managementtm, tactictm }) do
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
			{ "defence", 0.19999999999999996 },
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
			"batch:builder",
			"military:attack",
			-- no "military:raid": the raids are off (decision 83); no "military:airpatrol" (order 77)
			"batch:rez", -- no rez lacks (order 30)
		}, NAMES)
		local FAMILY = {}
		for n, RECORD in ipairs(tactictm:scoreFamily("batch", nil)) do
			FAMILY[n] = { RECORD.name, RECORD.score }
		end
		assert.same({
			{ "batch:army", 0.29999999999999993 },
			{ "batch:scout", 0.15000000000000002 },
			{ "batch:builder", 0 },
			{ "batch:rez", 0 },
		}, FAMILY)
	end)

	it("wants a lot of rez (batch:rez, order 30) when a rez lacks (MilitaryTM:RezLack), at its weight", function()
		world.rezLack = 1
		turnAt(0)
		local score = nil
		for _, RECORD in ipairs(tactictm:scoreFamily("batch", nil)) do
			score = RECORD.name == "batch:rez" and RECORD.score or score
		end
		assert.equal(tactictm.WEIGHTS["batch:rez"], score)
	end)

	describe("the score", function()
		it("is the product of the considerations by the weight of the profile", function()
			-- three spots free, the energy full, the metal low: the considerations of mex at 1; no army on either side,
			-- an advantage of 1
			turnAt(0)
			local even = 0.7 + 0.3 * (1 - 0.2 / 0.7)
			local MEX = intent("mex") --[[@as table]]
			assert.near(0.8 * even, MEX.score, 1e-9)
			assert.are.same({ 3, 1, 0.2, 1 }, MEX.VALUES)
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
			world.energy = 1000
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
			local module = managementtm.INPUTS[input] and managementtm or tactictm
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
			return world.env.Utility.Consider(C, world.env.TacticTM.ReadInput, tactictm, nil)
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

	-- order 82 (pandaro): one nano turret of the base for every 10 of metal income, the metal stored not asked
	describe("the nano turrets (buildpower)", function()
		local frame = 0
		local function wanted(metalIncome, nanos, metal)
			world.ai.buildingstm.CountOf = function(_, defID)
				return defID == ids.armnanotc and nanos or 0
			end
			world.metal, world.energy = metal, 1000
			world.flows.metal.income, world.flows.energy.income = metalIncome, 200
			frame = frame + 16 * 30 -- the short average of EconomyTM has only this reading
			turnAt(frame)
			return intent("buildpower").score > 0
		end

		it("one is wanted with 25 of income and 2 nanos", function()
			assert.is_true(wanted(25, 2, 500))
		end)

		it("none with 25 of income and 3 nanos", function()
			assert.is_false(wanted(25, 3, 500))
		end)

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
					return defID == ids.armmstor and 1 or 0
				end
				assert.is_false(due(950, 21, 201))
			end
		)

		-- order 52 (pandaro): over 0.75 of the storage, as the converters of the game
		it("a converter is wanted with the storage over 0.75, and not over 80% of the energy converted", function()
			world.ai.buildingstm.CountOf = function(_, defID) -- the energy storages made (order 83)
				return defID == ids.armestor and 2 or 0
			end
			world.flows.energy.income = 700 -- one armmakr: 70 of 700 converted
			world.energy = 700
			turnAt(16 * 30)
			assert.same({ 0, 0 }, { managementtm.VALUES.converterOver, intent("converter").score })
			world.energy = 800
			turnAt(32 * 30)
			assert.equal(1, managementtm.VALUES.converterOver)
			assert.is_true(intent("converter").score > 0)
			assert.are.equal(0, scoreWith("converter", { converterOver = 1, converted = 0.8 }))
		end)

		it("the part converted is the energy of the converters, with the next one, over the income", function()
			world.ai.buildingstm.CountOf = function(_, defID)
				return defID == ids.armmakr and 2 or 0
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
			local function scores(energyIncome)
				world.ai.buildingstm.CountOf = function(_, defID)
					return defID == ids.armestor and storages or 0
				end
				world.flows.energy.income, world.energy = energyIncome, 800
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
				storages = 1 -- started: the energy still over 0.75
				storage, converter = scores(250)
				assert.are.equal(0, storage)
				assert.is_true(converter > 0)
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
					return 0
				end
				world.flows.energy.income, world.energy = 300, 700
				turnAt(16 * 30)
				assert.are.equal(0, intent("storage").score)
			end)
		end)
	end)

	describe("the builders of a lab", function()
		local fighters, builders, level ---@type number, number, integer
		local LAB = { ready = true }

		before_each(function()
			fighters, builders, level = 0, 0, 1
			LAB.UNIT = world.DEFS[world.ids.armlab] -- order 77: NewLab reads the level of the labs (AirLab)
			world.ai.labstm = {
				KindOf = function()
					return "bot" .. level, level
				end,
				Fighters = function()
					return fighters
				end,
				Builders = function()
					return builders
				end,
				Labs = function()
					return { LAB }
				end,
				Alive = function()
					return 0
				end,
				Queued = function()
					return 0
				end,
				ArmyMetal = function()
					return 0, 0
				end,
			}
		end)

		local function gap()
			return tactictm.INPUTS.labBuilders(tactictm, LAB)
		end

		-- order 64 (pandaro): one every alive + 3 units of the lab; no most. Order 89: the first two after a unit each
		it("are due the first two after a unit each, by an advanced lab at once", function()
			for count, after in ipairs({ 1, 1, 5 }) do
				builders = count - 1
				LAB.sinceBuilder = after - 1
				assert.are.equal(0, gap())
				LAB.sinceBuilder = after
				assert.are.equal(-1, gap())
			end
			LAB.UNIT, LAB.sinceBuilder = world.DEFS[world.ids.armalab], 0
			builders = 1
			assert.are.equal(-1, gap())
			builders = 2
			assert.are.equal(0, gap())
		end)

		it("with 2 alive the third after 5 units; with 6 alive the seventh after 9; no most", function()
			builders, LAB.sinceBuilder = 2, 4
			assert.are.equal(0, gap())
			LAB.sinceBuilder = 5
			assert.are.equal(-1, gap())
			builders, LAB.sinceBuilder = 6, 8
			assert.are.equal(0, gap())
			LAB.sinceBuilder = 9
			assert.are.equal(-1, gap())
			builders, LAB.sinceBuilder = 30, 33
			assert.are.equal(-1, gap())
		end)

		it("without a lab that asks, are the ones of the ready lab", function()
			LAB.sinceBuilder = 1
			assert.are.equal(-1, tactictm.INPUTS.labBuilders(tactictm, nil))
			LAB.ready = false
			assert.are.equal(0, tactictm.INPUTS.labBuilders(tactictm, nil))
			LAB.ready = true
		end)

		it("make the lab want a builder when one is due, and none else", function()
			LAB.sinceBuilder = 1
			turnAt(0)
			tactictm:score(intent("batch:builder"), LAB)
			local RECORD = intent("batch:builder")
			assert.is_near(0.85, RECORD.score, 1e-9) -- order 16: not lower when we are ahead
			assert.same({ -1, 3 }, { unpack(RECORD.VALUES) })
			assert.same({ "labBuilders", "spots" }, RECORD.NAMES)
			builders, LAB.sinceBuilder = 2, 0 -- and no unit since the last
			tactictm:score(intent("batch:builder"), LAB)
			assert.are.equal(0, intent("batch:builder").score)
		end)
	end)

	describe("the opening", function()
		local OPENING ---@type table

		local function open()
			world = SgoTeam.new(SPOTS)
			world.opening = true
			SgoTeam.load(world)
			tactictm, managementtm = world.ai.tactictm, world.ai.managementtm
			OPENING = managementtm.OPENING
			world.ai.builderstm.Doing = function()
				return 0
			end
		end

		it(
			"sees the energy up after the lab with the income over what is asked and what the idle labs ask, and the storage at 20%",
			function()
				open()
				local NOW, drain = world.ai.economytm.NOW.energy, 0
				world.ai.labstm.IdleDrain = function()
					return drain
				end
				local function up(income, pull, level)
					NOW.income, NOW.pull, NOW.level, NOW.storage = income, pull, level, 1000
					managementtm:refresh(true)
					return managementtm:EnergyUp()
				end
				assert.is_true(up(30, 30, 200))
				assert.is_false(up(30, 30, 199)) -- the storage under 20%
				drain = 20 -- a lab that builds nothing now asks 20 when it builds
				assert.is_false(up(30, 20, 500))
				assert.is_true(up(40, 20, 500))
			end
		)

		it("sees the energy up with what the commander asks when it helps the lab, until it helps it", function()
			open()
			local NOW = world.ai.economytm.NOW.energy
			local power ---@type number?
			world.ai.labstm.AssistDrain = function(_, buildSpeed)
				power = buildSpeed
				return 15
			end
			SgoTeam.place(world, 10, "armcom", 5)
			world.DEFS[ids.armcom].buildSpeed = 300
			local commander = SgoTeam.behaviour(world, 10)
			NOW.income, NOW.pull, NOW.level, NOW.storage = 40, 30, 500, 1000
			managementtm:refresh(true)
			assert.is_false(managementtm:EnergyUp()) -- 40 against 30 and 15
			assert.are.equal(300, power)
			commander.job = "assist" -- what it asks is in the pull
			assert.is_true(managementtm:EnergyUp())
		end)

		it("is over when the nano and the light laser tower are finished, in any order", function()
			open()
			managementtm:OpeningEvent("llt")
			assert.is_false(managementtm:OpeningOver())
			managementtm:OpeningEvent("nano")
			assert.is_true(managementtm:OpeningOver())
		end)

		it("is over when its lab is let go", function()
			open()
			local LAB = {}
			managementtm:OpeningLab(LAB) -- the first one finished
			managementtm:OpeningLab({})
			managementtm:LabGone({})
			assert.is_false(managementtm:OpeningOver())
			managementtm:LabGone(LAB)
			assert.is_true(managementtm:OpeningOver())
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
			return tactictm.VALUES.armyShare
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
			tactictm, managementtm = world.ai.tactictm, world.ai.managementtm
			SgoTeam.place(world, 20, "armck", 1)
			SgoTeam.behaviour(world, 20)
			finished("armck", 10)
			finished("armpw", 20)
			finished("armllt", 30)
			turnAt(40)
			world.frame = 10 + 3 * MINUTE
			local NAMES = {}
			for _, class in ipairs({ world.env.ManagementTM, world.env.TacticTM }) do
				for name in pairs(class.INPUTS) do
					NAMES[#NAMES + 1] = name
				end
			end
			table.sort(NAMES, function(a, b)
				return (a < b) ~= reverse
			end)
			local VALUES = {}
			for _, name in ipairs(NAMES) do
				local module = managementtm.INPUTS[name] and managementtm or tactictm
				VALUES[name] = module:Input(name)
			end
			return VALUES
		end

		it("gives the same inputs read in any order: the window moves before any of them", function()
			local FORWARD = readAll(false)
			local BACKWARD = readAll(true)

			assert.are.equal(54 / (54 + 85), FORWARD.armyShare)
			assert.are.equal(85 / (54 + 85), FORWARD.defenceShare)
			assert.are.same(FORWARD, BACKWARD)
		end)

		it("does not count a unit given to us finished: no metal was spent on it", function()
			finished("armpw", 10)
			finished("armllt", 10)
			local function spent()
				return { tactictm.spentAll, tactictm.spentArmy, tactictm.spentDefence, tactictm.spentEnergy }
			end
			local before = spent()
			assert.same({ 54 + 85, 54, 85 }, { before[1], before[2], before[3] })
			for id, name in pairs({ [3001] = "armack", [3002] = "armpw", [3003] = "armllt", [3004] = "armmex" }) do
				SgoTeam.place(world, id, name, 1)
				SgoTeam.given(world, id, SgoTeam.ENEMY_TEAM + 7)
			end
			assert.same(before, spent())
			finished("armpw", 20) -- built by us: spent as before
			assert.same({ before[1] + 54, before[2] + 54 }, { tactictm.spentAll, tactictm.spentArmy })
		end)

		-- before the card said given: { 110 + 54 + 85, 54, 85 } and 54 / 249, the tower given under way counted when
		-- it was finished
		it("on the same events: built, given finished, given under way then finished by us", function()
			finished("armck", 10) -- 110, not army
			finished("armpw", 20) -- 54, army
			SgoTeam.place(world, 3002, "armpw", 1)
			SgoTeam.given(world, 3002, SgoTeam.ENEMY_TEAM + 7)
			SgoTeam.place(world, 3005, "armllt", 1).beingBuilt = true
			SgoTeam.given(world, 3005, SgoTeam.ENEMY_TEAM + 7)
			world.frame = 40
			SgoTeam.finished(world, 3005)
			local SPENT = { tactictm.spentAll, tactictm.spentArmy, tactictm.spentDefence }
			assert.same({ 110 + 54, 54, 0 }, SPENT)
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
		local GROUP = { who = "military:bot:1" }
		local executor ---@type table
		local force, ratio ---@type number, number

		before_each(function()
			force, ratio = 1000, 0
			world.ai.militarytm = {
				Force = function()
					return force
				end,
				RezLack = function()
					return 0
				end,
				BestRatio = function()
					return ratio
				end,
				FormingRatio = function()
					return ratio
				end,
				RaidReady = function()
					return 0
				end,
				ScoutWant = function()
					return 3
				end,
				Known = function()
					return 0
				end,
			}
			-- the other intent of the family (order 77: the patrol of the air left it): of the spec, its input at 1;
			-- it weighs 0.5, under the attack
			world.env.TacticTM.AddInput("otherReady", function()
				return 1
			end, true)
			local OTHER = {
				name = "military:other",
				family = "military",
				mode = "other",
				CONSIDERATIONS = { { input = "otherReady", curve = "linear", from = 0, to = 1 } },
			}
			local LIST = tactictm.FAMILIES.military
			LIST[#LIST + 1] = tactictm:newRecord(OTHER, 1000)
			tactictm.WEIGHTS = setmetatable({ ["military:other"] = 0.5 }, { __index = tactictm.WEIGHTS })
			executor = { refused = {}, asked = {} }
			function executor.Accept(this, RECORD, who)
				assert.are.equal(GROUP, who)
				this.asked[#this.asked + 1] = RECORD.name
				return not this.refused[RECORD.name]
			end
		end)

		local function pick()
			local RECORD = tactictm:Pick(GROUP, "military", executor, GROUP)
			return RECORD and RECORD.name
		end

		-- the score of the intent of the family, as the last pick scored it
		local function score(name)
			for _, RECORD in ipairs(tactictm.FAMILIES.military) do
				if RECORD.name == name then
					return RECORD.score
				end
			end
		end

		-- the weight of the attack, the others of the profile as they are
		local function weighAttack(weight)
			tactictm.WEIGHTS = setmetatable({ ["military:attack"] = weight }, { __index = tactictm.WEIGHTS })
		end

		it("is the best intent of the family that the executor does", function()
			assert.are.equal("military:attack", pick())
			executor.refused["military:attack"] = true
			assert.are.equal("military:other", pick())
			assert.are.same({ "military:attack", "military:attack", "military:other" }, executor.asked)
		end)

		it("is none when the executor does none, or all are vetoed", function()
			executor.refused["military:attack"], executor.refused["military:other"] = true, true
			assert.is_nil(pick())
			assert.is_nil(tactictm.CHOSEN[GROUP])
		end)

		it("keeps its intent while another beats it by no more than COMMIT", function()
			assert.are.equal("military:attack", pick())
			local patrol = score("military:other")
			weighAttack(patrol / 1.2) -- the other 20% more
			assert.are.equal("military:attack", pick())
			weighAttack(patrol / 1.5) -- 50% more
			assert.are.equal("military:other", pick())
		end)

		it("is new after the intent is let go: the best one", function()
			assert.are.equal("military:attack", pick())
			weighAttack(score("military:other") / 1.2)
			tactictm:Release(GROUP)
			assert.are.equal("military:other", pick())
		end)

		it("leaves an intent that is vetoed", function()
			assert.are.equal("military:attack", pick())
			ratio = 1.1 -- no blob it has what it needs for
			assert.are.equal("military:other", pick())
		end)

		it("is kept against an intent that the executor failed at its pick", function()
			weighAttack(0.2)
			executor.refused["military:other"] = true
			world.frame = 1
			assert.are.equal("military:attack", pick())
			executor.refused["military:other"] = nil
			assert.are.equal("military:other", pick())
		end)
	end)

	describe("the defence", function()
		local nextID = 2000

		before_each(function()
			world.ai.mapgm.METALS = {}
		end)

		local function finished(name, frame)
			nextID = nextID + 1
			world.frame = frame
			SgoTeam.place(world, nextID, name, 1).beingBuilt = true
			SgoTeam.created(world, nextID)
			SgoTeam.finished(world, nextID)
		end

		-- the points are looked at again at the frame
		local function lookAt(frame)
			world.ai.placementtm:Taken()
			turnAt(frame)
		end

		describe("the shares", function()
			it(
				"are eco 40, defence 20, army 40 in the opening and after it: the defence is spent from the start",
				function()
					turnAt(0)
					assert.same({ eco = 0.4, defence = 0.2, army = 0.4 }, tactictm:Shares())
					assert.are.equal(1, tactictm.VALUES.defenceQuota) -- nothing spent: its target
					managementtm.OPENING.over = false
					SgoTeam.point(world, 1000, 700)
					lookAt(1)
					assert.same({ eco = 0.4, defence = 0.2, army = 0.4 }, tactictm:Shares())
					assert.are.equal(1, tactictm.VALUES.defenceQuota)
					assert.is_true(tactictm.VALUES.defenceNeed > 0)
					assert.is_true(intent("defence").score > 0)
				end
			)

			it(
				"want the towers fully under 0.6 of the target of the defence, half at it, none from 1.4 of it",
				function()
					turnAt(0)
					local QUOTA = intent("defence").OPTION.CONSIDERATIONS[1]
					assert.are.equal("defenceQuota", QUOTA.input)
					local wanted = {}
					for _, share in ipairs({ 0.12, 0.2, 0.28 }) do
						wanted[#wanted + 1] = world.env.Utility.Curve(QUOTA, share / 0.2)
					end
					assert.are.same({ 1, 0.5, 0 }, { wanted[1], math.floor(wanted[2] * 1000 + 0.5) / 1000, wanted[3] })
				end
			)

			it(
				"give the defence the metal of the towers finished over all, and want fewer over their target",
				function()
					SgoTeam.point(world, 1000, 700)
					finished("armck", 10)
					lookAt(20)
					local under = intent("defence").score
					finished("armllt", 30)
					lookAt(40)
					assert.are.equal(85 / 195, tactictm.VALUES.defenceShare)
					assert.are.equal(85 / 195 / 0.2, tactictm.VALUES.defenceQuota)
					assert.is_true(under > 0)
					assert.are.equal(0, intent("defence").score) -- over 1.4 of its target
				end
			)
		end)

		describe("the advantage", function()
			it("is our army over the enemy's, in metal, both with ADVANTAGE_EVEN", function()
				lookAt(0)
				assert.are.equal(1, tactictm.VALUES.advantage)
				world.ai.labstm.armyMetal, world.enemyArmy = 900, 300
				lookAt(1)
				assert.are.equal(1200 / 600, tactictm.VALUES.advantage)
				world.enemyPile = 300 -- the army of the enemy seen before, in the pile of EnemyAM
				lookAt(2)
				assert.are.equal(1200 / 900, tactictm.VALUES.advantage)
			end)

			it("reads the army of an enemy team, on average: with 4 enemy teams, a quarter of the alliance", function()
				world.ai.enemyam.ENEMY_LIST = { 4, 5, 6, 7 }
				world.ai.labstm.armyMetal, world.enemyArmy, world.enemyPile = 900, 1000, 200 -- 300 an enemy team
				lookAt(0)
				assert.are.equal(1200 / 600, tactictm.VALUES.advantage)
			end)

			it("does not change the towers; behind, wants the eco before the lots of the army", function()
				SgoTeam.point(world, 1000, 700, { threat = 108 })
				lookAt(0)
				local even = {}
				for _, name in ipairs({ "defence", "mex", "batch:army" }) do
					even[name] = intent(name).score
				end
				assert.is_true(even.defence > 0)
				world.ai.labstm.armyMetal = 1200 -- 1500 / 300: ahead
				lookAt(1)
				assert.are.equal(even.defence, intent("defence").score)
				world.ai.labstm.armyMetal, world.enemyArmy = 0, 1200 -- 300 / 1500: behind
				lookAt(2)
				assert.are.equal(even.defence, intent("defence").score)
				assert.is_true(intent("mex").score > even.mex)
				assert.is_true(intent("batch:army").score < even["batch:army"])
			end)
		end)
	end)

	describe("an input asked alone", function()
		it("is worked out once a frame, not again by the refresh of the frame unless forced", function()
			local INPUTS = world.env.TacticTM.INPUTS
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
			assert.equal(0, tactictm:Input("baseThreat"))
			tactictm:Input("baseThreat")
			tactictm:refresh(false)
			assert.equal(1, calls)
			tactictm:refresh(true)
			assert.equal(2, calls)
			world.frame = 12
			tactictm:refresh(false)
			tactictm:Input("baseThreat")
			assert.equal(3, calls)
		end)
	end)

	describe("the cells not seen", function()
		it("are the part of the map of ScoutedAM, with no look of its own", function()
			world.ai.scoutedam.Unscouted = function()
				return 0.5
			end
			turnAt(0)
			assert.are.equal(0.5, tactictm.VALUES.unscouted)
			assert.is_nil(tactictm.cursor)
		end)
	end)

	describe("the scouts of a lab", function()
		it("are over the ones wanted of their kind: of the air half of the ground, the radar planes few", function()
			local ScoutKind = world.env.LabsTM.ScoutKind
			assert.same({ "ground", "air", "radar" }, {
				ScoutKind({ mtype = "bot", radarDistance = 0 }),
				ScoutKind({ mtype = "air", radarDistance = 1140 }), -- armpeep
				ScoutKind({ mtype = "air", radarDistance = 2500 }), -- armawac
			})
			local labstm, kind = world.ai.labstm, "ground"
			labstm.SCOUT_KINDS.ground, labstm.SCOUT_KINDS.air, labstm.SCOUT_QUEUED.radar = 2, 1, 1
			labstm.ScoutKindOfLab = function()
				return kind
			end
			world.ai.militarytm.ScoutWant = function()
				return 4
			end
			local INPUTS, LAB = world.env.TacticTM.INPUTS, { BATCHES = {} } ---@type table, table
			local ratios = {}
			for _, name in ipairs({ "ground", "air", "radar" }) do
				kind = name
				ratios[#ratios + 1] = INPUTS.scoutRatio(tactictm, LAB)
			end
			assert.same({ 2 / 4, 1 / (0.5 * 4), 1 / 1 }, ratios)
		end)
	end)

	describe("the radars", function()
		it("are wanted at the entries ours or contested, out of radar", function()
			local CELL = world.grid:GridToIndex(4, 1)
			world.ai.staticam.Entries = function()
				return { CELL, world.grid:GridToIndex(1, 3) }
			end
			world.territory[CELL] = "contested" -- the other one is neutral
			turnAt(0)
			assert.are.equal(1, tactictm.VALUES.radarGaps)
			assert.same({ 896, 128 }, tactictm.GAPS)
		end)

		it("are not wanted where a radar of an ally reaches, nor where the team may not work (order 43)", function()
			local CELL, OTHER = world.grid:GridToIndex(4, 1), world.grid:GridToIndex(1, 3)
			world.ai.staticam.Entries = function()
				return { CELL, OTHER }
			end
			world.territory[CELL], world.territory[OTHER] = "contested", "contested"
			world.ai.buildingstm.MayWork = function(_, x)
				return x < 768 -- not the entry at 896, 128
			end
			turnAt(0)
			assert.same({ 1, 0 }, { tactictm.VALUES.radarGaps, tactictm:Radars() })
			assert.same({ 128, 640 }, tactictm.GAPS)
			local ALLY = SgoTeam.TEAM + 1
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM, ALLY }
			SgoTeam.place(world, 70, "armrad", 1, 900, 200, ALLY) -- of an ally, under way: it counts
			world.units[70].beingBuilt = true
			assert.is_true(tactictm:InRadar(128, 640))
			assert.equal(1, tactictm:Radars())
		end)
	end)

	describe("the line", function()
		it("has the first three options, their scores and the considerations of the first", function()
			turnAt(0)
			local INTENTS = intents()
			tactictm:writeLine({ who = "lab:600" }, INTENTS[2], INTENTS, nil)
			assert.matches(
				"^%[SGO tactic%] team=1 frame=0 who=lab:600 chose=batch:army score=0.30"
					.. " top=mex:0.73,batch:army:0.30,defence:0.20"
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
					tactictm:roleLine("gift", "armack 5 -> team 4")
				end,
			},
			{
				"t2",
				"^%[SGO t2%] team=1 frame=0 event=chose lab=1$",
				function()
					tactictm:t2Line("chose", "lab=1")
				end,
			},
			{
				"lab",
				"^%[SGO lab%] team=1 frame=0 who=team chose=none score=0.00 top= why= choice=first weight=0.00 out=$",
				function()
					tactictm:labLine("first", nil, {})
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
