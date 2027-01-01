---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- forecast_need.lua (order 150, pandaro): the metal of raiders that the leaks of our section will ask for, its correction, and
-- the quota of the group made of them (RaiderTM). Our section up to x 1000; our line at z 1024, the enemy toward +z
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local MINUTE = 1800

describe("SGO ForecastTM, the leaks to come", function()
	local M, world, raidertm, forecasttm, tactictm ---@type table, table, table, table, table
	local DONE ---@type table<integer, number> enemy ID -> the metal it destroyed
	local PW ---@type table

	local function blob(id, x, metal)
		local BLOB = M.newBlob(id, x, 600, metal)
		world.blobs.G[#world.blobs.G + 1] = BLOB
		return BLOB
	end

	local function turn(frame)
		tactictm:leakLook(frame)
		forecasttm:NeedTurn(frame)
		return { forecasttm:LeakForecast() }
	end

	local function gone() -- every blob goes home
		for _, BLOB in ipairs(world.blobs.G) do
			BLOB.POS.z = 1500
		end
	end

	before_each(function()
		M = SgoTeam.military()
		world, raidertm, forecasttm = M.world, M.raidertm, M.world.ai.forecasttm
		tactictm, PW = world.ai.tactictm, world.ai.armygm.UNITS.armpw
		tactictm.Line = function()
			return { 128 }, { 640 }, 1
		end
		tactictm.Ahead = function(_, _, z)
			return z - 1024
		end
		tactictm.InPart = function(_, x)
			return x <= 1000
		end
		tactictm.InPartOf = function()
			return false
		end
		DONE = {}
		world.ai.damageam = {
			Destroyed = function(_, id)
				return 0, DONE[id] or 0
			end,
		}
		world.ai.economytm.Now = function()
			return 10
		end
		world.ai.labstm.RaidersMade = function()
			return 54, 1
		end
		raidertm.RAIDS, raidertm.LEAK_QUOTA = true, true
	end)

	it(
		"half of the mean and of the biggest, or what is open now if it is more; as they were when they started",
		function()
			assert.same({ 0, 0 }, turn(0))
			local BIG = blob(7, 500, 300)
			assert.same({ 300, 300 }, turn(30))
			BIG.metal = 900
			blob(8, 600, 100)
			assert.same({ 400, 400 }, turn(60))
			gone()
			assert.same({ 250, 0 }, turn(90)) -- the mean 200, the biggest 300
		end
	)

	it("only the ones of our section, each once, also one that comes into it later", function()
		local AWAY = blob(7, 1500, 300)
		assert.same({ 0, 0 }, turn(0))
		AWAY.POS.x = 900
		assert.same({ 300, 300 }, turn(30))
		AWAY.POS.x = 1500
		turn(60)
		AWAY.POS.x = 900
		turn(90)
		assert.equal(1, forecasttm.NEED.count)
	end)

	it(
		"the quota: two raiders of the type the labs make, and the forecast, not by the correction nor the income",
		function()
			turn(0)
			assert.is_true(raidertm:GuardLacks() > 0) -- no type known: the first lot tells it
			raidertm:RaiderIs(PW)
			assert.equal(108 - 54, raidertm:GuardLacks())
			blob(7, 500, 300)
			turn(30)
			assert.equal(408 - 54, raidertm:GuardLacks())
			forecasttm.NEED.fix = 1.5
			assert.equal(408 - 54, raidertm:GuardLacks())
			M.guard(M.unit("armpw"))
			assert.equal(408 - 108, raidertm:GuardLacks())
			raidertm.LEAK_QUOTA = false
			assert.equal(150 - 108, raidertm:GuardLacks())
		end
	)

	describe("the correction, at every finished minute", function()
		local function minute(n, ...) -- the minute n: these leaks open together in its middle, none at its end
			local base = n * MINUTE
			world.blobs.G = {}
			for k, metal in ipairs({ ... }) do
				blob(10 * n + k, 500, metal)
			end
			turn(base + 900)
			gone()
			turn(base + 930)
			turn(base + MINUTE)
			return forecasttm.NEED.fix
		end

		before_each(function()
			raidertm:RaiderIs(PW) -- two are 108
			world.env.DebugGM.BLACKBOX = true
			turn(0)
		end)

		it("none while nothing was foretold; then half of it and half of what was needed over the forecast", function()
			assert.equal(1, minute(0, 300)) -- at its start the forecast was 0
			-- the forecast 300; needed 1108 - 108
			assert.is_true(math.abs((1 + 1000 / 300) / 2 - minute(1, 600, 508)) < 1e-9)
		end)

		it("never under 1", function()
			minute(0, 300)
			assert.equal(1, minute(1))
			assert.equal(1, minute(2, 50))
		end)

		it("the line of the minute: what was foretold, what it took, what the leaks destroyed", function()
			world.env.DebugGM.BLACKBOX = true
			minute(0, 300)
			M.guard(M.unit("armpw"))
			turn(MINUTE + 30)
			world.enemies[1] = { id = 901, INDEX = world.grid:RawPosToIndex(500, 600), layer = "G", x = 500, z = 600 }
			world.enemyUnits[901] = world.enemies[1]
			world.blobs.G = {}
			blob(20, 500, 408)
			turn(MINUTE + 60)
			DONE[901] = 77
			gone()
			world.enemies[1].z = 1500
			turn(MINUTE + 90)
			turn(2 * MINUTE)
			local LINES = M.lines(" leakneed ")
			assert.equal(2, #LINES)
			local text = "leakneed forecast=300 fix=1.00 pair=108 quota=408 metal=0 making=54 need=408 had=54 enough=yes alive=no"
				.. " over=0 aliveover=-354 lost=77 newfix=1.00 leaks=2 mean=354 most=408 income=150 used=yes"
			assert.truthy(LINES[2]:find(text, 1, true), LINES[2])
		end)
	end)

	it("not with the constant and the black box off", function()
		raidertm.RAIDS, raidertm.LEAK_QUOTA = false, false
		blob(7, 500, 300)
		assert.same({ 0, 0 }, turn(0))
	end)
end)
