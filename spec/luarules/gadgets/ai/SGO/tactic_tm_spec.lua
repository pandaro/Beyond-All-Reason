---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local MINUTE = 1800

describe("SGO TacticTM", function()
	local world ---@type table
	local tactictm ---@type table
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
		tactictm = world.ai.tactictm
		SgoTeam.place(world, 20, "armck", 1)
		SgoTeam.behaviour(world, 20) -- the side of the team
	end)

	-- a turn of EconomyTM and of TacticTM at the frame
	local function turnAt(frame)
		world.frame = frame
		world.ai.economytm:Update()
		tactictm:Update()
	end

	local function intent(name)
		for _, RECORD in ipairs(tactictm:Intents()) do
			if RECORD.name == name then
				return RECORD
			end
		end
	end

	local function names()
		local INTENTS, count = tactictm:Intents()
		local list = {}
		for n = 1, count do
			list[n] = INTENTS[n].name
		end
		return list
	end

	describe("the curves", function()
		local Curve = function(C, x)
			return world.env.TacticTM.Curve(C, x)
		end

		it("are linear and inverse between from and to, and flat outside", function()
			local C = { curve = "linear", from = 2, to = 6 }
			assert.are.same({ 0, 0, 0.5, 1, 1 }, { Curve(C, -1), Curve(C, 2), Curve(C, 4), Curve(C, 6), Curve(C, 9) })
			C.curve = "inverse"
			assert.are.same({ 1, 0.5, 0 }, { Curve(C, 2), Curve(C, 4), Curve(C, 6) })
		end)

		it("are soft at both ends of a threshold, and logistic around their middle", function()
			local SOFT = { curve = "soft", from = 0, to = 10 }
			assert.are.same({ 0, 0.5, 1 }, { Curve(SOFT, 0), Curve(SOFT, 5), Curve(SOFT, 10) })
			assert.is_true(Curve(SOFT, 1) < 0.1) -- 0.028: flatter than the line at the ends
			local LOGISTIC = { curve = "logistic", mid = 600, slope = 0.012 }
			assert.are.equal(0.5, Curve(LOGISTIC, 600))
			assert.is_true(Curve(LOGISTIC, 300) < 0.03)
			assert.is_true(Curve(LOGISTIC, 900) > 0.97)
		end)

		it("give at least their floor, which takes the veto away", function()
			local C = { curve = "linear", from = 0, to = 1, floor = 0.4 }
			assert.are.same({ 0.4, 0.7, 1 }, { Curve(C, 0), Curve(C, 0.5), Curve(C, 1) })
		end)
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
			local _, count = tactictm:Intents()
			for k = 1, #SPOTS do
				world.ai.buildingstm:TakeSpot(k, ids.armmex, 102 + k)
			end
			turnAt(1)
			assert.are.equal(0, intent("mex").score)
			local _, after = tactictm:Intents()
			assert.are.equal(count - 1, after)
		end)

		it("orders the intents: energy before extractors when the energy is short, else the extractors", function()
			world.energy, world.metal = 100, 600
			turnAt(0)
			assert.are.equal("energy", names()[1])
			assert.is_true(intent("mex").score > 0)
			world.energy = 1000
			world.flows.energy.income, world.flows.energy.pull = 100, 50
			turnAt(16 * 30) -- the short average of EconomyTM has only the full readings
			assert.are.equal("mex", names()[1])
			assert.is_true(intent("energy").score < intent("mex").score)
		end)

		it("lets two energy buildings be under way while the energy is short, else one", function()
			world.energy = 100
			turnAt(0)
			assert.are.equal(2, intent("energy").pending)
			world.energy = 1000
			turnAt(16 * 30)
			assert.are.equal(1, intent("energy").pending)
		end)
	end)

	-- the score of the option with the inputs of a turn at frame 0 and the ones of VALUES instead
	local function scoreWith(name, VALUES)
		turnAt(0)
		for input, value in pairs(VALUES) do
			tactictm.VALUES[input] = value
		end
		local RECORD = intent(name)
		tactictm:score(RECORD, nil)
		return RECORD.score
	end

	describe("a consideration of more", function()
		local A = { input = "energyLevel", curve = "linear", from = 0, to = 1 }
		local B = { input = "metalLevel", curve = "linear", from = 0, to = 1 }

		before_each(function()
			turnAt(0)
			tactictm.VALUES.energyLevel, tactictm.VALUES.metalLevel = 0.5, 0.8
		end)

		it("any is the most of them, with its floor, and says the input of the most", function()
			local result, value, input = tactictm:Consider({ any = { A, B }, floor = 0.2 })
			assert.is_near(0.2 + 0.8 * 0.8, result, 1e-9)
			assert.are.equal(0.8, value)
			assert.are.equal("metalLevel", input)
		end)

		it("all is the product of them, and says the input of the least", function()
			local result, value, input = tactictm:Consider({ all = { A, B } })
			assert.is_near(0.4, result, 1e-9)
			assert.are.equal(0.5, value)
			assert.are.equal("energyLevel", input)
		end)
	end)

	describe("the energy", function()
		local FINE = {
			energyLevel = 0.8,
			energyFlow = 1.5,
			energyIncome = 100,
			energyAhead = 1.5,
			energyTrend = 0.3,
			metalLevel = 0.6,
		}

		local function scoreOf(input, value)
			local VALUES = {}
			for name, fine in pairs(FINE) do
				VALUES[name] = fine
			end
			if input then
				VALUES[input] = value
			end
			return scoreWith("energy", VALUES)
		end

		it("is not wanted while the level, the flow, the income and what is ahead are all fine", function()
			assert.are.equal(0, scoreOf())
		end)

		it("is wanted by any of them alone: the level under half, the flow under 1, the income under 30-40", function()
			assert.is_true(scoreOf("energyLevel", 0.3) > 0)
			assert.is_true(scoreOf("energyFlow", 0.9) > 0)
			assert.is_true(scoreOf("energyIncome", 20) > 0)
			assert.is_true(scoreOf("energyAhead", 0.8) > 0)
		end)

		it("is not wanted over an income of 3000", function()
			assert.is_true(scoreWith("energy", { energyLevel = 0.1, energyIncome = 2000 }) > 0)
			assert.are.equal(0, scoreWith("energy", { energyLevel = 0.1, energyIncome = 3000 }))
		end)
	end)

	describe("the storages and the converters", function()
		it("a metal storage is wanted with the metal high and its income over 20, whatever the energy", function()
			local VALUES = { metalLevel = 0.9, metalIncome = 30, mstorages = 0, energyLevel = 0, energyIncome = 0 }
			assert.is_true(scoreWith("mstorage", VALUES) > 0)
			VALUES.mstorages = 1
			assert.are.equal(0, scoreWith("mstorage", VALUES))
			VALUES.mstorages, VALUES.metalIncome = 0, 10
			assert.are.equal(0, scoreWith("mstorage", VALUES))
		end)

		it("a converter is wanted with the energy overflowing, and not over 80% of the energy converted", function()
			local VALUES = { energyFlow = 1.5, energyLevel = 1, energyIncome = 800, converted = 0.5 }
			assert.is_true(scoreWith("converter", VALUES) > 0)
			VALUES.converted = 0.8
			assert.are.equal(0, scoreWith("converter", VALUES))
			VALUES.converted, VALUES.energyFlow = 0.5, 1.1
			assert.are.equal(0, scoreWith("converter", VALUES))
		end)

		it("the part converted is the energy of the converters, with the next one, over the income", function()
			world.ai.buildingstm.CountOf = function(_, defID)
				return defID == ids.armmakr and 2 or 0
			end
			world.flows.energy.income = 700
			turnAt(0)
			assert.is_near(3 * 70 / 700, tactictm.VALUES.converted, 1e-9)
		end)

		it("energy storages are wanted up to one, and one more for every 10 of spread of the wind", function()
			assert.are.equal(1, tactictm.storageMost) -- wind 0-3
			world = SgoTeam.new(SPOTS)
			world.env.Game.windMin, world.env.Game.windMax = 0, 25
			SgoTeam.load(world)
			assert.are.equal(3, world.ai.tactictm.storageMost)
		end)
	end)

	describe("the builders of a lab", function()
		local fighters, builders, level ---@type number, number, integer
		local LAB = { ready = true }

		before_each(function()
			fighters, builders, level = 0, 0, 1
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

		it("are the fighters of its kind over K_T1, at least one", function()
			assert.are.equal(-1, gap())
			fighters = 20
			assert.are.equal(-4, gap())
			builders = 6
			assert.are.equal(2, gap())
		end)

		it("are seven at most", function()
			fighters, builders = 100, 5
			assert.are.equal(-2, gap())
		end)

		it("are the fighters over K_T2 for a lab of level 2", function()
			fighters, level = 21, 2
			assert.are.equal(-3, gap())
		end)

		it("without a lab that asks, are the ones of the ready lab", function()
			fighters = 10
			assert.are.equal(-2, tactictm.INPUTS.labBuilders(tactictm, nil))
			LAB.ready = false
			assert.are.equal(0, tactictm.INPUTS.labBuilders(tactictm, nil))
			LAB.ready = true
		end)

		it("make the lab want a builder under the ones wanted, and none at them or over", function()
			turnAt(0)
			fighters = 10
			tactictm:score(intent("batch:builder"), LAB)
			assert.is_true(intent("batch:builder").score > 0)
			builders = 2
			tactictm:score(intent("batch:builder"), LAB)
			assert.are.equal(0, intent("batch:builder").score)
		end)
	end)

	describe("the road of the opening", function()
		it("is drawn with the weights of the roads, never one of weight 0", function()
			local Road = world.env.TacticTM.Road
			assert.are.equal(1, Road({ 1, 1, 1 }, 0))
			assert.are.equal(2, Road({ 1, 1, 1 }, 0.34))
			assert.are.equal(3, Road({ 1, 1, 1 }, 0.99))
			assert.are.equal(1, Road({ 1, 0, 3 }, 0.2))
			assert.are.equal(3, Road({ 1, 0, 3 }, 0.25))
			assert.are.equal(2, Road({ 0, 1, 0 }, 0))
			assert.are.equal(2, Road({ 0, 1, 0 }, 0.99))
		end)

		it("is the one of FORCE_ROAD for the team", function()
			for road = 1, 3 do
				world = SgoTeam.new(SPOTS)
				world.road = road
				SgoTeam.load(world)
				assert.are.equal(road, world.ai.tactictm.OPENING.road)
			end
		end)
	end)

	describe("the opening", function()
		local OPENING ---@type table
		local nanos ---@type integer

		local function open(road)
			world = SgoTeam.new(SPOTS)
			world.road, world.opening = road, true
			SgoTeam.load(world)
			tactictm = world.ai.tactictm
			OPENING = tactictm.OPENING
			nanos = 0
			world.ai.builderstm.Doing = function(_, job)
				return job == "nano" and nanos or 0
			end
		end

		it(
			"sees the energy up after the lab with the income over what is asked and what the idle labs ask, and the storage at 20%",
			function()
				open(1)
				local NOW, drain = world.ai.economytm.NOW.energy, 0
				world.ai.labstm.IdleDrain = function()
					return drain
				end
				local function up(income, pull, level)
					NOW.income, NOW.pull, NOW.level, NOW.storage = income, pull, level, 1000
					tactictm:refresh(true)
					return tactictm:EnergyUp()
				end
				assert.is_true(up(30, 30, 200))
				assert.is_false(up(30, 30, 199)) -- the storage under 20%
				drain = 20 -- a lab that builds nothing now asks 20 when it builds
				assert.is_false(up(30, 20, 500))
				assert.is_true(up(40, 20, 500))
			end
		)

		it("sees the energy up with what the commander asks when it helps the lab, until it helps it", function()
			open(1)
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
			tactictm:refresh(true)
			assert.is_false(tactictm:EnergyUp()) -- 40 against 30 and 15
			assert.are.equal(300, power)
			commander.job = "assist" -- what it asks is in the pull
			assert.is_true(tactictm:EnergyUp())
		end)

		it("is over when the nano and the light laser tower are finished, in any order", function()
			open(1)
			tactictm:OpeningEvent("llt")
			assert.is_false(tactictm:OpeningOver())
			tactictm:OpeningEvent("nano")
			assert.is_true(tactictm:OpeningOver())
		end)

		it("is over when its lab is let go", function()
			open(2)
			local LAB = {}
			OPENING.LAB = LAB
			tactictm:Release({})
			assert.is_false(tactictm:OpeningOver())
			tactictm:Release(LAB)
			assert.is_true(tactictm:OpeningOver())
		end)

		it("makes the lab wait while the nano is made, on road 3", function()
			open(3)
			local LAB = {}
			OPENING.LAB = LAB
			assert.is_false(tactictm:LabWait(LAB)) -- wait never at the start
			OPENING.EVENTS.builder1 = true
			assert.is_false(tactictm:LabWait(LAB)) -- no nano under way
			nanos = 1
			assert.is_true(tactictm:LabWait(LAB))
			assert.is_false(tactictm:LabWait({}))
			OPENING.EVENTS.nano = true
			assert.is_false(tactictm:LabWait(LAB))
		end)

		it("makes the lab wait while the nano is made only with the metal low, on road 1", function()
			open(1)
			local LAB = {}
			OPENING.LAB = LAB
			OPENING.EVENTS.builder1, OPENING.EVENTS.builder2 = true, true
			nanos = 1
			turnAt(0)
			tactictm.VALUES.metalLevel = 0.5
			assert.is_false(tactictm:LabWait(LAB))
			tactictm.VALUES.metalLevel = 0.1
			assert.is_true(tactictm:LabWait(LAB))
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

		it("is its target with nothing finished: 0.5 in the opening, 0.4 after it", function()
			assert.are.equal(0.4, share(0))
			tactictm.OPENING.over = false
			assert.are.equal(0.5, share(1))
		end)

		it("is the metal of the units that fight over the metal of all, in the last ARMY_MINUTES", function()
			finished("armck", 10) -- 110
			finished("armpw", 20) -- 54
			finished("armpw", 30)
			assert.are.equal(108 / 218, share(40))
			assert.are.equal(1, share(10 + 3 * MINUTE)) -- the builder is out of the window
			assert.are.equal(0.4, share(30 + 3 * MINUTE)) -- and all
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
		local GROUP = { who = "army:bot" }
		local executor ---@type table
		local force, ratio ---@type number, number

		before_each(function()
			force, ratio = 1000, 0
			world.ai.attacktm = {
				Force = function()
					return force
				end,
				BestRatio = function()
					return ratio
				end,
			}
			executor = { refused = {}, asked = {} }
			function executor.Accept(this, RECORD, who)
				assert.are.equal(GROUP, who)
				this.asked[#this.asked + 1] = RECORD.name
				return not this.refused[RECORD.name]
			end
		end)

		local function pick()
			local RECORD = tactictm:Pick(GROUP, "army", executor, GROUP)
			return RECORD and RECORD.name
		end

		it("is the best intent of the family that the executor does", function()
			assert.are.equal("army:attack", pick())
			executor.refused["army:attack"] = true
			assert.are.equal("army:hold", pick())
			assert.are.same({ "army:attack", "army:attack", "army:hold" }, executor.asked)
		end)

		it("is none when the executor does none, or all are vetoed", function()
			executor.refused["army:attack"], executor.refused["army:hold"] = true, true
			assert.is_nil(pick())
			assert.is_nil(tactictm.CHOSEN[GROUP])
		end)

		it("keeps its intent while another beats it by no more than COMMIT", function()
			assert.are.equal("army:attack", pick())
			force = 560 -- attack 0.38, hold 0.42: 10% more
			assert.is_true(tactictm:Keeps(GROUP, "army", GROUP))
			assert.are.equal("army:attack", pick())
			force = 500 -- attack 0.23, hold 0.45: 95% more
			assert.is_false(tactictm:Keeps(GROUP, "army", GROUP))
			assert.are.equal("army:hold", pick())
		end)

		it("is new after the intent is let go: the best one", function()
			assert.are.equal("army:attack", pick())
			force = 560
			tactictm:Release(GROUP)
			assert.are.equal("army:hold", pick())
		end)

		it("leaves an intent that is vetoed", function()
			assert.are.equal("army:attack", pick())
			ratio = 1 -- no blob it beats
			assert.is_false(tactictm:Keeps(GROUP, "army", GROUP))
			assert.are.equal("army:hold", pick())
		end)

		it("is kept against an intent that the executor failed at its pick", function()
			force = 500
			world.points = { { POS = { x = 500, z = 600 }, threat = 300, territory = "ours" } }
			world.ai.controlam = {
				Points = function()
					return world.points
				end,
			}
			executor.refused["army:defend"] = true
			world.frame = 1
			assert.are.equal("army:hold", pick())
			assert.is_true(tactictm:Keeps(GROUP, "army", GROUP))
			executor.refused["army:defend"] = nil
			assert.are.equal("army:defend", pick())
		end)
	end)

	describe("the defence", function()
		local nextID = 2000
		local METALS ---@type table[] the metal spots that a tower covers, apart from the ones of the team

		before_each(function()
			METALS = {}
			world.ai.mapgm.METALS = METALS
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
			tactictm:DefenceTaken()
			turnAt(frame)
		end

		local function cellAt(x, z)
			return world.grid:RawPosToIndex(x, z)
		end

		-- a group of ours at x, z with fields.spots metal spots there (TOWER_SPOTS without)
		local function group(x, z, fields)
			for _ = 1, fields and fields.spots or 3 do
				METALS[#METALS + 1] = { x = x, y = 10, z = z }
			end
			local POINT = {
				kind = "group",
				POS = { x = x, z = z },
				INDEX = cellAt(x, z),
				threat = 0,
				territory = "ours",
				COUNT = { ours = 1 },
				SCORES = { bot = { position = 0.5 } },
			}
			for field, value in pairs(fields or {}) do
				if field ~= "spots" then
					POINT[field] = value
				end
			end
			world.points[#world.points + 1] = POINT
			world.resources[POINT.INDEX] = 1
			return POINT
		end

		local function choke(x, z, ratio)
			local POINT = group(x, z, { kind = "choke", value = 0.04, COUNT = { ours = 0 }, spots = 0 })
			POINT.SCORES.bot.position = 0.9
			world.ratios[POINT.INDEX] = ratio
			return POINT
		end

		describe("the shares", function()
			it("are 0 for the defence in the opening, a veto; after it eco 40, defence 20, army 40", function()
				turnAt(0)
				assert.same({ eco = 0.4, defence = 0.2, army = 0.4 }, tactictm:Shares())
				assert.are.equal(1, tactictm.VALUES.defenceQuota) -- nothing spent: its target
				tactictm.OPENING.over = false
				group(1000, 700)
				lookAt(1)
				assert.same({ eco = 0.5, defence = 0, army = 0.5 }, tactictm:Shares())
				assert.are.equal(math.huge, tactictm.VALUES.defenceQuota)
				assert.is_true(tactictm.VALUES.defenceNeed > 0)
				assert.are.equal(0, intent("defence").score)
			end)

			it(
				"give the defence the metal of the towers finished over all, and want fewer over their target",
				function()
					group(1000, 700)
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

		describe("the least threat", function()
			it("on the ground is the one of a raider of the enemy: of every side when theirs are not known", function()
				lookAt(0)
				assert.are.equal(54, tactictm.LEAST.G) -- armpw: armflea is a scout
				assert.are.equal("armpw", tactictm.raiderName)
			end)

			it("of the air is 0 without planes seen, the income for them, or a base of the enemy not seen", function()
				lookAt(0)
				assert.are.equal(0, tactictm.LEAST.A)
				assert.is_nil(tactictm.air)
			end)

			it("of the air is the air threat seen once planes or their lab were seen, at least a raider", function()
				world.ai.enemyam.AirSeen = function()
					return 300, "lab:armap"
				end
				world.frame = 300
				lookAt(400)
				assert.same({ 54, "seen", 400, "seen:lab:armap" }, {
					tactictm.LEAST.A,
					tactictm.air,
					tactictm.airFirst,
					tactictm.airFirstWhy,
				})
				world.enemyAir = 200
				lookAt(401)
				assert.are.equal(200, tactictm.LEAST.A)
				world.enemyAir = 30
				lookAt(402)
				assert.are.equal(54, tactictm.LEAST.A) -- AIR_SEEN_LEAST of the raider
			end)

			it("of the air is AIR_LEAST of the ground with an enemy income that may afford planes", function()
				local extractors = 6 -- 6 x 2 + 2: 14
				world.ai.enemyam.Extractors = function()
					return extractors
				end
				lookAt(0)
				assert.is_nil(tactictm.air)
				extractors = 7
				lookAt(1)
				assert.same({ "income", 27 }, { tactictm.air, tactictm.LEAST.A })
			end)

			it("of the air is on with a lower income, AIR_INCOME_UNSEEN, with a start of the enemy not seen", function()
				local enemyStart = world.ai.ecoam:StartOf(SgoTeam.ENEMY_TEAM)
				local age, extractors = 9001, 0
				world.ai.scoutedam.Age = function(_, i)
					return i == enemyStart and age or 0
				end
				world.ai.enemyam.Extractors = function()
					return extractors
				end
				lookAt(0)
				assert.is_nil(tactictm.air) -- not seen alone is not enough
				extractors = 4 -- 4 x 2 + 2: 10, under AIR_INCOME
				lookAt(1)
				assert.same({ "income+unseen", 27 }, { tactictm.air, tactictm.LEAST.A })
				age = 9000
				lookAt(2)
				assert.is_nil(tactictm.air)
				extractors = 7
				lookAt(3)
				assert.are.equal("income", tactictm.air)
			end)

			it("of the air is 0 with an ally of the air, whatever is seen", function()
				world.ai.enemyam.AirSeen = function()
					return 300, "plane:armfig"
				end
				world.airAlly = true
				lookAt(0)
				assert.are.equal(0, tactictm.LEAST.A)
			end)
		end)

		describe("the point", function()
			it("is the base without other points: the least threat of the ground over 0", function()
				lookAt(0)
				local TARGET = tactictm:DefenceTarget()
				assert.same({ "base", "G", 0, 54 }, { TARGET.kind, TARGET.layer, TARGET.seen, TARGET.least })
				assert.near(1 * 0.4 * 0.3 * 1, TARGET.score, 1e-9)
			end)

			it("is a choke on our side before a group of ours, and a group before the base", function()
				group(1000, 700, { threat = 20 })
				choke(200, 650, 1.2) -- on the side of the enemy
				lookAt(0)
				assert.are.equal("group", tactictm:DefenceTarget().kind)
				choke(600, 300, 0.9)
				lookAt(1)
				local TARGET = tactictm:DefenceTarget()
				assert.same({ "choke", 600, 300 }, { TARGET.kind, TARGET.x, TARGET.z })
			end)

			it("is a choke for the builders of the land only, by the ratio of its cell", function()
				local POINT = choke(600, 300, 0.9)
				local list = {}
				for _, mtype in ipairs({ "veh", "bot", "amp", "spider", "hov", "shp", "sub", "air" }) do
					list[#list + 1] = tactictm:isDefended(POINT, mtype)
				end
				assert.same({ true, true, true, true, true, false, false, false }, list)
				world.ratios[POINT.INDEX] = 1.2
				assert.is_false(tactictm:isDefended(POINT, "bot"))
			end)

			it("weighs the threat seen over the least, the richness and the place on the frontier", function()
				local POINT = group(1000, 700, { threat = 108 })
				world.resources[POINT.INDEX] = 0.5
				lookAt(0)
				local TARGET = tactictm:DefenceTarget()
				assert.same({ 2, 0, 0.5, 0.5 }, TARGET.VALUES)
				assert.near(1 * 0.4 * (0.3 + 0.7 * 0.625) * 0.7, TARGET.score, 1e-9)
			end)

			it("is never one of the enemy, without our extractors, or that the builders do not reach", function()
				group(1000, 700, { territory = "enemy" })
				group(200, 700, { COUNT = { ours = 0 } })
				group(600, 700)
				world.unreachable["600 700"] = true
				lookAt(0)
				assert.are.equal("base", tactictm:DefenceTarget().kind)
			end)

			it("is vetoed on a layer where a tower covers it: the ground by a light laser tower", function()
				group(1000, 700)
				tactictm.TOWERS[900] = { UNIT = world.DEFS[ids.armllt], x = 1000, z = 900 }
				lookAt(0)
				assert.is_true(tactictm:Covered("G", 1000, 700))
				assert.are.equal("base", tactictm:DefenceTarget().kind)
				world.ai.enemyam.AirSeen = function()
					return 1, "plane:armfig"
				end
				lookAt(1)
				local TARGET = tactictm:DefenceTarget()
				assert.same({ "group", "A" }, { TARGET.kind, TARGET.layer })
			end)

			it("is vetoed by a turret of an ally that covers it", function()
				group(1000, 700)
				SgoTeam.place(world, 901, "armllt", 1, 1000, 800, 2)
				world.turrets[1] = { id = 901, UNIT = world.DEFS[ids.armllt] }
				lookAt(0)
				assert.are.equal("base", tactictm:DefenceTarget().kind)
			end)

			it("is left out for a while when no tower could be placed for it", function()
				group(1000, 700)
				lookAt(0)
				tactictm:DefenceFailed(tactictm:DefenceTarget())
				lookAt(1)
				assert.are.equal("base", tactictm:DefenceTarget().kind)
				lookAt(1 + 1800)
				assert.are.equal("group", tactictm:DefenceTarget().kind)
			end)

			it(
				"is worth a tower with TOWER_SPOTS metal spots in its range, or as a choke, the front or the base",
				function()
					local POINT = group(1000, 700, { spots = 2, threat = 108 })
					lookAt(0)
					assert.are.equal("base", tactictm:DefenceTarget().kind) -- never a tower for one extractor
					group(200, 700, { spots = 2, threat = 108 })
					local range = tactictm.TOWER_RANGE.G
					assert.is_true(range > 0)
					METALS[#METALS + 1] = { x = 200 + range, y = 10, z = 700 } -- at the edge of the range of the tower
					METALS[#METALS + 1] = { x = 200 + range + 1, y = 10, z = 700 }
					lookAt(1)
					local TARGET = tactictm:DefenceTarget()
					assert.same({ "group", 200, 3 }, { TARGET.kind, TARGET.x, TARGET.spots })
					world.points[2] = nil
					tactictm.OPENING.frontX, tactictm.OPENING.frontZ = POINT.POS.x, POINT.POS.z
					lookAt(2)
					TARGET = tactictm:DefenceTarget()
					assert.same({ "group", 1000, 2 }, { TARGET.kind, TARGET.x, TARGET.spots }) -- the front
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
				world.enemyRemembered = 300 -- the army of the enemy seen before, that EnemyAM still remembers
				lookAt(2)
				assert.are.equal(1200 / 900, tactictm.VALUES.advantage)
			end)

			it("ahead, takes the towers away; behind, wants them, and the eco before the lots of the army", function()
				group(1000, 700, { threat = 108 })
				lookAt(0)
				local even = {}
				for _, name in ipairs({ "defence", "mex", "batch:army" }) do
					even[name] = intent(name).score
				end
				assert.is_true(even.defence > 0)
				world.ai.labstm.armyMetal = 1200 -- 1500 / 300: ahead
				lookAt(1)
				assert.are.equal(0, intent("defence").score)
				world.ai.labstm.armyMetal, world.enemyArmy = 0, 1200 -- 300 / 1500: behind
				lookAt(2)
				assert.is_true(intent("defence").score > even.defence)
				assert.is_true(intent("mex").score > even.mex)
				assert.is_true(intent("batch:army").score < even["batch:army"])
			end)
		end)

		describe("the hold of the army", function()
			it("is the base without towers, and the point with a tower of ours and the most threat seen", function()
				group(1000, 700, { threat = 30 })
				group(200, 700, { threat = 60 })
				lookAt(0)
				assert.same({ 384, 384 }, { tactictm:HoldPoint() })
				tactictm.TOWERS[900] = { UNIT = world.DEFS[ids.armllt], x = 1000, z = 750 }
				lookAt(1)
				assert.same({ 1000, 700 }, { tactictm:HoldPoint() })
				tactictm.TOWERS[901] = { UNIT = world.DEFS[ids.armllt], x = 200, z = 750 }
				lookAt(2)
				assert.same({ 200, 700 }, { tactictm:HoldPoint() })
			end)
		end)

		it("keeps its towers, built or under way, until they die", function()
			SgoTeam.place(world, 950, "armllt", 1, 500, 500).beingBuilt = true
			SgoTeam.created(world, 950)
			assert.same({ 500, 500 }, { tactictm.TOWERS[950].x, tactictm.TOWERS[950].z })
			SgoTeam.dead(world, 950)
			assert.is_nil(tactictm.TOWERS[950])
		end)

		it(
			"has a line for the tower that a builder takes: the point, the threats, why, the tower and the share",
			function()
				group(1000, 700)
				lookAt(0)
				local builder = world.ai.builderstm.BUILDERS[20]
				assert.are.equal(
					"[SGO defence] team=1 frame=0 point=group:1000,700 layer=G spots=3 seen=0 least=G:54,A:0 raider=armpw"
						.. " score=0.30 why=threat:1.00>1.00,choke:0.00>0.40,position:0.50>0.74,resources:1.00>1.00"
						.. " tower=armllt score=0.76 builder=20:armck distance=800 share=0.20/0.20 air=off advantage=1.00",
					tactictm:DefenceText(builder, ids.armllt, { score = 0.76 }, tactictm:DefenceTarget(), 800)
				)
			end
		)
	end)

	describe("the cells not seen", function()
		it("are a part of the map, at the end of every round of the cells", function()
			local old = {}
			world.ai.scoutedam.Age = function(_, i)
				return old[i] and 6000 or 0
			end
			for i = 1, 6 do
				old[i] = true
			end
			turnAt(0) -- the 12 cells in a turn
			assert.are.equal(0.5, tactictm.VALUES.unscouted)
		end)
	end)

	describe("the line", function()
		it("has the first three options, their scores and the considerations of the first", function()
			turnAt(0)
			local INTENTS = tactictm:Intents()
			tactictm:writeLine({ who = "lab:600" }, INTENTS[2], INTENTS, nil)
			assert.matches(
				"^%[SGO tactic%] team=1 frame=0 who=lab:600 chose=energy top=mex:0.73,energy:0.51,army:hold:0.50"
					.. " why=spots:3.00>1.00,energyLevel:1.00>1.00,metalLevel:0.20>1.00,advantage:1.00>0.91$",
				world.echoes[#world.echoes]
			)
		end)
	end)
end)
