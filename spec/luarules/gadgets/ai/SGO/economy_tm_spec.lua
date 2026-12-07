---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local SECOND = 30
local PERIOD = 450 -- frames between two samples of the engine

describe("SGO EconomyTM", function()
	local world ---@type table
	local economytm ---@type table

	before_each(function()
		world = SgoTeam.new({})
		SgoTeam.load(world)
		economytm = world.ai.economytm
	end)

	-- a turn of the scheduler at the frame
	local function turn(frame)
		world.frame = frame
		economytm:Update()
	end

	-- a sample of the engine done at the frame, with the totals given (metalProduced...), before the one still summing
	local function sample(frame, TOTALS)
		local SAMPLE = { frame = frame }
		for key, value in pairs(TOTALS or {}) do
			SAMPLE[key] = value
		end
		table.insert(world.history, #world.history, SAMPLE)
	end

	describe("now", function()
		it("is the average of the readings of the last 15 seconds, with the least and the most level", function()
			world.flows.metal.income = 4
			for second = 0, 9 do
				world.energy = second % 2 * 1000.0 -- the level flickers: 0, 1000, 0...
				turn(second * SECOND)
			end
			assert.are.equal(500, economytm:Now("energy", "level"))
			assert.are.same({ 0, 1000 }, { economytm:Now("energy", "levelMin"), economytm:Now("energy", "levelMax") })
			assert.are.equal(1000, economytm:Now("energy", "storage"))
			assert.are.equal(4, economytm:Now("metal", "income"))
			assert.is_false(economytm:EnergyShort())
		end)

		it("forgets the readings older than 15 seconds", function()
			world.energy = 0
			turn(0)
			world.energy = 100
			for second = 1, 15 do
				turn(second * SECOND)
			end
			assert.are.same({ 100, 100 }, { economytm:Now("energy", "level"), economytm:Now("energy", "levelMin") })
		end)

		it("reads the engine once a second at most: the second turn of a second reads nothing", function()
			world.flows.energy.excess = 10
			turn(0)
			world.flows.energy.excess = 30
			turn(SECOND - 1)
			assert.are.equal(10, economytm:Now("energy", "excess"))
			turn(SECOND)
			assert.are.equal(20, economytm:Now("energy", "excess"))
			assert.are.equal(2, economytm.readings)
		end)

		it("says that the energy is short when its average level is under a quarter of the storage", function()
			assert.is_false(economytm:EnergyShort()) -- nothing read yet
			world.energy = 200
			turn(0)
			assert.is_true(economytm:EnergyShort())
			world.energy = 400
			turn(SECOND)
			assert.is_false(economytm:EnergyShort())
		end)
	end)

	describe("the history", function()
		it("has an entry for every new sample: the values a second between two samples, and the level read", function()
			sample(0)
			turn(10)
			world.energy = 300
			turn(100)
			world.energy = 500
			turn(200)
			sample(PERIOD, { metalProduced = 300, metalUsed = 150, energyProduced = 900, energyExcess = 45 })
			turn(460)
			local HISTORY = economytm:History()
			assert.are.equal(1, #HISTORY)
			local ENTRY = HISTORY[1]
			assert.are.same({ PERIOD, 15 }, { ENTRY.frame, ENTRY.seconds })
			assert.are.same({ 20, 10, 0 }, { ENTRY.metal.income, ENTRY.metal.expense, ENTRY.metal.excess })
			assert.are.same({ 60, 3 }, { ENTRY.energy.income, ENTRY.energy.excess })
			assert.are.equal(600, ENTRY.energy.level) -- 1000, 300, 500
			assert.are.equal(200, ENTRY.metal.level)
		end)

		it("does not read the sample still summing", function()
			sample(0)
			turn(0)
			world.history[#world.history].metalProduced = 50
			turn(PERIOD + 10)
			assert.are.equal(0, #economytm:History())
		end)

		it("takes all the samples it did not read, the level only for the oldest one", function()
			sample(0)
			turn(0)
			sample(PERIOD, { metalProduced = 150 })
			sample(2 * PERIOD, { metalProduced = 450 })
			sample(3 * PERIOD, { metalProduced = 900 })
			turn(3 * PERIOD + 10)
			local HISTORY = economytm:History()
			assert.are.equal(3, #HISTORY)
			assert.are.same(
				{ 10, 20, 30 },
				{ HISTORY[1].metal.income, HISTORY[2].metal.income, HISTORY[3].metal.income }
			)
			assert.are.equal(1000, HISTORY[1].energy.level)
			assert.is_nil(HISTORY[2].energy.level)
			assert.is_nil(HISTORY[3].energy.level)
		end)

		it("grows without a limit: an hour of game is 240 entries", function()
			local produced = 0
			sample(0)
			for k = 1, 240 do
				produced = produced + 15
				sample(k * PERIOD, { metalProduced = produced })
				turn(k * PERIOD + 1)
			end
			assert.are.equal(240, #economytm:History())
			assert.are.equal(1, economytm:History()[240].metal.income)
		end)
	end)

	describe("the trends", function()
		-- an income that grows 3 a second every minute, and a level of energy that falls 40 every minute
		local function growing(samples)
			local produced = 0 ---@type number
			sample(0)
			turn(0)
			for k = 1, samples do
				local minute = k * PERIOD / 1800
				produced = produced + (2 + 3 * minute) * 15
				world.energy = 1000 - 40 * minute
				turn(k * PERIOD - 10)
				sample(k * PERIOD, { metalProduced = produced })
				turn(k * PERIOD + 10)
			end
		end

		it("are the slope a minute, over the last minute, 5, 10 and the whole game", function()
			growing(60) -- 15 minutes
			for _, minutes in ipairs({ 1, 5, 10, 0 }) do
				assert.is_near(3, economytm:Trend("metal", "income", minutes), 1e-9)
				assert.is_near(-40, economytm:Trend("energy", "level", minutes), 1e-9)
				assert.is_near(0, economytm:Trend("metal", "expense", minutes), 1e-9)
			end
		end)

		it("look only at the window: a change of course shows in the last minute", function()
			growing(40)
			local produced = world.history[#world.history - 1].metalProduced
			for k = 41, 44 do -- the last minute, flat
				produced = produced + 100 * 15
				sample(k * PERIOD, { metalProduced = produced })
				turn(k * PERIOD + 10)
			end
			assert.is_near(0, economytm:Trend("metal", "income", 1), 1e-9)
			assert.is_true(economytm:Trend("metal", "income", 10) > 3)
		end)

		it("are 0 with fewer than two entries", function()
			sample(0)
			sample(PERIOD, { metalProduced = 30 })
			turn(PERIOD + 10)
			assert.are.equal(0, economytm:Trend("metal", "income", 0))
		end)
	end)

	it("says how many builders are without a job", function()
		SgoTeam.place(world, 20, "armck", world.grid:GridToIndex(3, 3))
		local builder = SgoTeam.behaviour(world, 20)
		assert.are.equal(0, economytm:Idle())
		builder:Wait()
		assert.are.equal(1, economytm:Idle())
	end)

	describe("the needs", function()
		local SPOTS = { { x = 300, y = 10, z = 300 } }

		-- prepare, optional, changes the world before load. The commander gives the side of the team
		local function load(prepare)
			world = SgoTeam.new(SPOTS)
			if prepare then
				prepare(world)
			end
			SgoTeam.load(world)
			economytm = world.ai.economytm
			SgoTeam.place(world, 10, "armcom", world.grid:GridToIndex(2, 2))
			SgoTeam.behaviour(world, 10)
		end

		-- the kinds of the needs after a turn at the frame, in order
		local function kinds(frame)
			turn(frame)
			local NEEDS, count = economytm:Needs()
			local list = {}
			for n = 1, count do
				list[n] = NEEDS[n].kind
			end
			return list
		end

		-- a sample of the engine for the last minute: produced and spent metal
		local function lastMinute(produced, spent)
			sample(0)
			turn(0)
			sample(4 * PERIOD, { metalProduced = produced, metalUsed = spent })
		end

		before_each(function()
			load()
		end)

		it("are extractors while a spot is free for a builder, and always a little energy to grow", function()
			assert.are.same({ "mex", "energyGrow" }, kinds(0))
			world.threat[world.grid:RawPosToIndex(300, 300)] = 1
			assert.are.same({ "energyGrow" }, kinds(SECOND))
		end)

		it("put the energy first when it is short, without the energy to grow", function()
			world.energy = 200
			assert.are.same({ "energyShort", "mex" }, kinds(0))
			local NEEDS = economytm:Needs()
			assert.are.same({ "energy", 90, 2 }, { NEEDS[1].job, NEEDS[1].priority, NEEDS[1].pending })
		end)

		it("ask the first energy storage when the income of energy is over 250, and no other", function()
			world.flows.energy.income = 250
			assert.are.same({ "mex", "energyGrow" }, kinds(0))
			world.flows.energy.income = 251
			turn(SECOND) -- the average of 250 and 251
			assert.are.same({ "mex", "storage", "energyGrow" }, kinds(2 * SECOND))
			world.ai.buildingstm:PlaceNear("mix", world.ids.armestor, 101, world.ai.armygm.UNITS.armck, 384, 384)
			assert.are.same({ "mex", "energyGrow" }, kinds(3 * SECOND))
		end)

		it(
			"ask buildpower with metal over a tenth of the storage, spent too slowly, and the energy over half",
			function()
				lastMinute(115, 100) -- produced over spent 1.15
				assert.are.same({ "mex", "buildpower", "energyGrow" }, kinds(4 * PERIOD + 10))
				assert.is_near(1.15, economytm:MetalRatio(1), 1e-9)
			end
		)

		it("ask no buildpower with the metal at a tenth of the storage", function()
			world.metal = 100
			lastMinute(150, 100)
			assert.are.same({ "mex", "energyGrow" }, kinds(4 * PERIOD + 10))
		end)

		it("ask no buildpower with metal produced over spent under 1.1", function()
			lastMinute(108, 100)
			assert.are.same({ "mex", "energyGrow" }, kinds(4 * PERIOD + 10))
		end)

		it("ask energy instead of buildpower with the energy at half", function()
			world.energy = 500
			lastMinute(150, 100)
			assert.are.same({ "mex", "energyBuildpower", "energyGrow" }, kinds(4 * PERIOD + 10))
		end)

		it("look at the last minute of the history only", function()
			sample(0)
			turn(0)
			sample(4 * PERIOD, { metalProduced = 1000, metalUsed = 100 }) -- 10 a minute ago
			sample(8 * PERIOD, { metalProduced = 1100, metalUsed = 200 }) -- 1 in the last minute
			turn(8 * PERIOD + 10)
			assert.is_near(1, economytm:MetalRatio(1), 1e-9)
			assert.is_near(5.5, economytm:MetalRatio(2), 1e-9)
		end)

		it("are written with metal made and none spent: the ratio is inf", function()
			sample(0)
			turn(0)
			sample(4 * PERIOD, { metalProduced = 100, metalUsed = 0 })
			turn(4 * PERIOD + 10)
			assert.are.equal(math.huge, economytm:MetalRatio(1))
			assert.matches(" ratio=inf ", economytm:needStats())
		end)

		it("are solars on a map whose average wind is up to 7.5", function()
			assert.are.equal("solar", economytm:EnergyKind()) -- wind 0-3: 3.0 on average
			load(function()
				world.env.Game.windMin, world.env.Game.windMax = 0, 10 -- 7.5
			end)
			assert.are.equal("solar", economytm:EnergyKind())
		end)

		it("are two solars first and then wind generators over 7.5, wind generators at once over 12", function()
			load(function()
				world.env.Game.windMin, world.env.Game.windMax = 3, 10 -- 7.6
			end)
			assert.are.equal("solar", economytm:EnergyKind())
			local solars = 0
			world.ai.buildingstm.CountOf = function(_, defID)
				return defID == world.ids.armsolar and solars or 0
			end
			solars = 1
			assert.are.equal("solar", economytm:EnergyKind())
			solars = 2
			assert.are.equal("wind", economytm:EnergyKind())
			load(function()
				world.env.Game.windMin, world.env.Game.windMax = 10, 20
			end)
			assert.are.equal("wind", economytm:EnergyKind())
		end)

		it("have tidal generators where the tides are 15 or more", function()
			assert.is_false(economytm:Tidal())
			load(function()
				world.env.Game.tidal = 15
			end)
			assert.is_true(economytm:Tidal())
		end)
	end)

	it("writes no line with STATS off", function()
		sample(0)
		turn(0)
		sample(PERIOD, { metalProduced = 30 })
		turn(PERIOD + 10)
		assert.are.same({}, world.echoes)
	end)
end)
