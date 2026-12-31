---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- forecast_labs.lua (order 146, 7 and 8, pandaro): the lines of the labs before a choice, the black box alone
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local MINUTE = 1800

describe("SGO ForecastTM, what a choice of the labs may give", function()
	local world, labstm, forecasttm, ids ---@type table, table, table, table<string, integer>

	local function lines(kind) -- the texts after the kind
		local OUT = {}
		for _, line in ipairs(world.echoes) do
			OUT[#OUT + 1] = line:match("^%[SGO bb%] %d+ %d+ " .. kind .. " (.*)$")
		end
		return OUT
	end

	before_each(function()
		world = SgoTeam.new({ { x = 300, y = 10, z = 300 } })
		ids = world.ids
		SgoTeam.load(world)
		labstm, forecasttm = SgoTeam.loadLabs(world), world.ai.forecasttm
		SgoTeam.place(world, 10, "armcom", world.grid:GridToIndex(2, 2))
		SgoTeam.behaviour(world, 10)
		world.env.DebugGM.BLACKBOX = true
		world.echoes = {}
	end)

	describe("the gap of the level 2", function()
		local ours, theirs, cover, asked ---@type number, number, number, integer

		local function builds() -- a builder of ours that can build the advanced lab
			SgoTeam.place(world, 20, "armck", world.grid:GridToIndex(3, 3))
			SgoTeam.behaviour(world, 20):OwnerBuilt()
		end

		before_each(function()
			ours, theirs, cover, asked = 1000, 1000, 1, 0
			world.ai.controlam.ArmyShare = function()
				asked = asked + 1
				local dark = ours * (1 - cover)
				return ours / (ours + theirs + dark), ours / (ours + theirs), cover, 0, ours, theirs, dark
			end
			world.ai.economytm.Now = function(_, resource, field)
				return resource == "metal" and (field == "income" and 20 or field == "level" and 200) or 0
			end
		end)

		it("a line a minute once it can be built, with the share when it is paid, making it and not", function()
			forecasttm:GapTurn(0)
			assert.same({}, lines("t2gap")) -- no builder makes it
			builds()
			ours, theirs = 1100, 1300
			forecasttm:GapTurn(MINUTE)
			forecasttm:GapTurn(MINUTE + 60)
			-- 2400 lack, 20 a second: in 2 minutes theirs is 1900, ours 1100 or 1300
			local HEAD = "lab=armalab cost=2600 stored=200 income=20.0 secs=120.0 "
			local now = "ours=1100 theirs=1300 dark=0 share=0.458 oursmin=100.0 theirsmin=300.0 minutes=1.0 "
			assert.same({
				"event=wait "
					.. HEAD
					.. now
					.. "sharemake=0.367 sharenot=0.406 make2=0.367 not2=0.406 make4=0.306 not4=0.375 make6=0.262 not6=0.354"
					.. " theirsmade=300.0 ourslost=0.0 warminutes=1.0 war2=0.367 war4=0.306"
					.. " since=-1.0 war1=0.407 oursmade=100.0 again1=-1.000 again2=-1.000",
			}, lines("t2gap"))
			cover = 0.5 -- they have half of ours more
			forecasttm:GapStart(ids.armalab)
			assert.equal(1, #lines("t2gap")) -- it has not started
			world.frame = 2 * MINUTE
			labstm:t2Created(ids.armalab)
			now = "ours=1100 theirs=1300 dark=550 share=0.373 oursmin=50.0 theirsmin=150.0 minutes=2.0 "
			local start = "event=start "
				.. HEAD
				.. now
				.. "sharemake=0.338 sharenot=0.353 make2=0.338 not2=0.353 make4=0.310 not4=0.338 make6=0.286 not6=0.326"
				.. " theirsmade=150.0 ourslost=0.0 warminutes=2.0 war2=0.338 war4=0.310"
				.. " since=0.0 war1=0.355 oursmade=50.0 again1=-1.000 again2=-1.000"
			assert.equal(start, lines("t2gap")[2])
			forecasttm:GapTurn(3 * MINUTE)
			labstm:t2Created(ids.armalab)
			assert.equal(3, #lines("t2gap")) -- the one of the minute, and no other start
			assert.truthy(lines("t2gap")[3]:find("^event=after lab=armalab .* since=1.0 "))
		end)

		-- order 149, 4 (pandaro)
		it("it goes on for five minutes after the lab has started, each time from the armies of then", function()
			builds()
			forecasttm:GapTurn(0)
			world.frame = 900 -- half a minute
			labstm:t2Created(ids.armalab)
			for minute = 1, 8 do
				ours, theirs = 1000 + 30 * minute, 1000 + 100 * minute
				forecasttm:GapLost(60)
				forecasttm:GapTurn(minute * MINUTE)
			end
			local LINES = lines("t2gap")
			assert.equal(2 + 5, #LINES)
			assert.truthy(LINES[3]:find("^event=after .* ours=1030 .* since=0.5 .* again1=%-1.000 again2=%-1.000$"))
			assert.truthy(LINES[4]:find(" since=1.5 .* again1=%-1.000 "))
			-- the third minute after: 1090 and 1300; we make 90 a minute and lose 60, they make 100
			local third = " theirsmade=100.0 ourslost=60.0 warminutes=3.0 war2=0.393 war4=0.333 since=2.5 war1=0.424"
				.. " oursmade=90.0 again1=0.444 again2=0.434$"
			assert.truthy(LINES[5]:find(third), LINES[5])
			assert.truthy(LINES[7]:find(" ours=1150 .* since=4.5 "))
		end)

		it("the growth is the one of the last five minutes; without an older count nothing is foretold", function()
			builds()
			forecasttm:GapTurn(0)
			assert.truthy(
				lines("t2gap")[1]:find("minutes=0.0 sharemake=%-1.000 sharenot=%-1.000 make2=%-1.000 not2=%-1.000 ")
			)
			for minute = 1, 7 do
				ours = minute < 3 and 0 or 100 * minute
				forecasttm:GapTurn(minute * MINUTE)
			end
			assert.truthy(lines("t2gap")[8]:find(" ours=700 .* oursmin=140.0 theirsmin=0.0 minutes=5.0 ")) -- from the minute 2
		end)

		-- order 148 (pandaro)
		it("the war goes on: they make what they have made, dead or not, and we lose what we have lost", function()
			builds()
			local SCOUT, COM = world.DEFS[ids.armpw], world.DEFS[ids.armcom]
			forecasttm:GapTurn(0)
			forecasttm:GapKilled(SCOUT, 900) -- before the last three minutes
			forecasttm:GapLost(900)
			forecasttm:GapTurn(MINUTE)
			ours, theirs = 800, 1300
			forecasttm:GapKilled(SCOUT, 600)
			forecasttm:GapKilled(COM, 2500) -- not of the army
			forecasttm:GapLost(300)
			forecasttm:GapTurn(4 * MINUTE)
			-- theirs 300 more and 600 dead in 3 minutes; ours 800 - 200 and 1300 + 600, 800 - 400 and 1300 + 1200
			assert.truthy(
				lines("t2gap")[3]:find(" theirsmade=300.0 ourslost=100.0 warminutes=3.0 war2=0.240 war4=0.138 since="),
				lines("t2gap")[3]
			)
		end)

		it("an enemy dead and a unit of the army of ours dead are counted, over the enemy teams alive", function()
			local enemyam = world.ai.enemyam
			enemyam.TeamsAlive = function()
				return 2
			end
			forecasttm:GapKilled(world.DEFS[ids.armpw], 100)
			assert.equal(50, forecasttm.gapKilled)
			SgoTeam.place(world, 30, "armpw", world.grid:GridToIndex(3, 3))
			local unit = SgoTeam.behaviour(world, 30).unit:Internal()
			world.ai.alliesam:SetPurpose(world.ai.id, 30, ids.armpw, "army")
			labstm:UnitDead(unit)
			assert.equal(world.DEFS[ids.armpw].metalCost, forecasttm.gapLost)
			labstm:UnitDead(unit)
			assert.equal(world.DEFS[ids.armpw].metalCost, forecasttm.gapLost)
		end)

		it("with no income it is never paid: -1; with the metal there at once", function()
			builds()
			forecasttm:GapTurn(0)
			world.ai.economytm.Now = function()
				return 0
			end
			forecasttm:GapTurn(MINUTE)
			assert.truthy(lines("t2gap")[2]:find(" secs=%-1.0 .* sharemake=%-1.000 sharenot=%-1.000 make2=0.500 "))
			world.ai.economytm.Now = function(_, _, field)
				return field == "level" and 5000 or 0
			end
			forecasttm:GapTurn(2 * MINUTE)
			assert.truthy(lines("t2gap")[3]:find(" secs=0.0 .* sharemake=0.500 sharenot=0.500 "))
		end)

		it("with the black box off nothing is counted", function()
			builds()
			world.env.DebugGM.BLACKBOX, asked = false, 0
			forecasttm:GapTurn(MINUTE)
			labstm:t2Created(ids.armalab)
			assert.same({ 0, 0 }, { asked, #lines("t2gap") })
			assert.is_nil(next(forecasttm.ARMIES))
		end)
	end)
end)
