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

	it(
		"gives the units the team killed and lost so far, from the last sample of the engine, the one summing",
		function()
			assert.same({ 0, 0 }, { economytm:UnitTotals() })
			sample(PERIOD, { unitsKilled = 2, unitsDied = 1 })
			world.history[#world.history].unitsKilled = 5
			world.history[#world.history].unitsDied = 3
			assert.same({ 5, 3 }, { economytm:UnitTotals() })
			world.history = {}
			assert.same({ 0, 0 }, { economytm:UnitTotals() })
		end
	)

	it("RadarEconomy: the energy stored over half of the storage, not at half; no storage: no", function()
		local storage = 1000
		economytm.Now = function(_, resource, what)
			return resource == "energy" and (what == "storage" and storage or what == "level" and world.energy) or 0
		end
		world.energy = 501
		assert.is_true(economytm:RadarEconomy())
		world.energy = 500
		assert.is_false(economytm:RadarEconomy())
		world.energy, storage = 501, 0
		assert.is_false(economytm:RadarEconomy())
	end)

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

		it("gives the part of the storage that is full, or what is asked without a storage", function()
			assert.are.same({ 0, 1 }, { economytm:Part("energy", 0), economytm:Part("energy", 1) }) -- before any reading
			world.energy = 250
			turn(0)
			assert.are.same({ 0.25, 0.25 }, { economytm:Part("energy", 0), economytm:Part("energy", 1) })
			economytm.NOW.energy.storage = 0
			assert.are.same({ 0, 1 }, { economytm:Part("energy", 0), economytm:Part("energy", 1) })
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
			local HISTORY = economytm.HISTORY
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
			assert.are.equal(0, #economytm.HISTORY)
		end)

		it("takes all the samples it did not read, the level only for the oldest one", function()
			sample(0)
			turn(0)
			sample(PERIOD, { metalProduced = 150 })
			sample(2 * PERIOD, { metalProduced = 450 })
			sample(3 * PERIOD, { metalProduced = 900 })
			turn(3 * PERIOD + 10)
			local HISTORY = economytm.HISTORY
			assert.are.equal(3, #HISTORY)
			assert.are.same(
				{ 10, 20, 30 },
				{ HISTORY[1].metal.income, HISTORY[2].metal.income, HISTORY[3].metal.income }
			)
			assert.are.equal(1000, HISTORY[1].energy.level)
			assert.is_nil(HISTORY[2].energy.level)
			assert.is_nil(HISTORY[3].energy.level)
		end)

		it("gives the average level over the storage of the entries of the last minutes that have it", function()
			assert.is_nil(economytm:LevelPart("metal", 1)) -- no entry
			world.metalStorage = 1000
			sample(0)
			for k = 1, 6 do -- the level read before each sample is of its entry: 100, 200, ... 600 of 1000
				world.metal = 100 * k
				turn((k - 1) * PERIOD + 10)
				sample(k * PERIOD)
			end
			turn(6 * PERIOD + 10)
			assert.are.equal(6, #economytm.HISTORY)
			assert.are.near(0.45, economytm:LevelPart("metal", 1), 1e-9) -- the entries after 900: 300 to 600
			assert.are.near(0.35, economytm:LevelPart("metal", 10), 1e-9)
			world.metalStorage = 0
			turn(7 * PERIOD)
			assert.is_nil(economytm:LevelPart("metal", 1)) -- no storage
		end)

		it("grows without a limit: an hour of game is 240 entries", function()
			local produced = 0
			sample(0)
			for k = 1, 240 do
				produced = produced + 15
				sample(k * PERIOD, { metalProduced = produced })
				turn(k * PERIOD + 1)
			end
			assert.are.equal(240, #economytm.HISTORY)
			assert.are.equal(1, economytm.HISTORY[240].metal.income)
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
		assert.are.equal(0, world.ai.builderstm:Waiting())
		builder:Wait()
		assert.are.equal(1, world.ai.builderstm:Waiting())
	end)

	describe("the metal and the energy", function()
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

		before_each(function()
			load()
		end)

		it("is the metal produced over spent in the last minute of the history", function()
			sample(0)
			turn(0)
			sample(4 * PERIOD, { metalProduced = 115, metalUsed = 100 })
			turn(4 * PERIOD + 10)
			assert.is_near(1.15, economytm:MetalRatio(1), 1e-9)
		end)

		it("looks at the last minutes of the history only", function()
			sample(0)
			turn(0)
			sample(4 * PERIOD, { metalProduced = 1000, metalUsed = 100 }) -- 10 a minute ago
			sample(8 * PERIOD, { metalProduced = 1100, metalUsed = 200 }) -- 1 in the last minute
			turn(8 * PERIOD + 10)
			assert.is_near(1, economytm:MetalRatio(1), 1e-9)
			assert.is_near(5.5, economytm:MetalRatio(2), 1e-9)
		end)

		it("is written with metal made and none spent: the ratio is inf", function()
			sample(0)
			turn(0)
			sample(4 * PERIOD, { metalProduced = 100, metalUsed = 0 })
			turn(4 * PERIOD + 10)
			assert.are.equal(math.huge, economytm:MetalRatio(1))
			assert.matches("^energy_kind=solar ratio=inf builders=", economytm:teamStats("solar", "none"))
		end)

		it("are solars on a map whose average wind is up to 7.5", function()
			assert.are.equal("solar", world.ai.managementtm:EnergyKind()) -- wind 0-3: 3.0 on average
			load(function()
				world.env.Game.windMin, world.env.Game.windMax = 0, 10 -- 7.5
			end)
			assert.are.equal("solar", world.ai.managementtm:EnergyKind())
		end)

		it("are two solars first and then wind generators over 7.5, wind generators at once over 12", function()
			load(function()
				world.env.Game.windMin, world.env.Game.windMax = 3, 10 -- 7.6
			end)
			assert.are.equal("solar", world.ai.managementtm:EnergyKind())
			local solars = 0
			world.ai.buildingstm.CountOf = function(_, defID)
				return defID == world.ids.armsolar and solars or 0, 0, 0
			end
			solars = 1
			assert.are.equal("solar", world.ai.managementtm:EnergyKind())
			solars = 2
			assert.are.equal("wind", world.ai.managementtm:EnergyKind())
			load(function()
				world.env.Game.windMin, world.env.Game.windMax = 10, 20
			end)
			assert.are.equal("wind", world.ai.managementtm:EnergyKind())
		end)

		it("have tidal generators where the tides are 15 or more", function()
			assert.is_false(economytm:Tidal())
			load(function()
				world.env.Game.tidal = 15
			end)
			assert.is_true(economytm:Tidal())
		end)
	end)

	describe("the line of the economy", function()
		-- the lines [SGO economy] written so far
		local function lines()
			local LINES = {}
			for _, line in ipairs(world.echoes) do
				LINES[#LINES + 1] = line:find("[SGO economy]", 1, true) and line or nil
			end
			return LINES
		end

		-- the turn of EconomyTM and, a frame later, the one of ManagementTM, that asks for the line
		local function turns(frame)
			turn(frame)
			world.frame = frame + 1
			world.ai.managementtm:Update()
		end

		it("is not written with economyStats off", function()
			sample(0)
			turns(0)
			sample(PERIOD, { metalProduced = 30 })
			turns(PERIOD + 10)
			assert.are.equal(1, #economytm.HISTORY)
			assert.are.same({}, lines())
		end)

		it("is written once for every new entry of the history, with what the builders do", function()
			world.env.DebugGM.LINES.economyStats = true
			sample(0)
			turns(0)
			assert.are.same({}, lines())
			SgoTeam.place(world, 20, "armck", world.grid:GridToIndex(3, 3))
			SgoTeam.behaviour(world, 20):Wait()
			sample(PERIOD, { metalProduced = 30 })
			turns(PERIOD + 10)
			turns(PERIOD + 67) -- no new entry
			assert.are.equal(1, #lines())
			assert.matches(
				"^%[SGO economy%] team=1 frame=450 entries=1 seconds=15 idle=1 energy_kind=solar ratio=inf"
					.. " builders=20:idle metal=income:2.0 ",
				lines()[1]
			)
			sample(2 * PERIOD, { metalProduced = 60 })
			turns(2 * PERIOD + 10)
			assert.are.equal(2, #lines())
			assert.matches(" frame=900 entries=2 ", lines()[2])
		end)
	end)
end)
