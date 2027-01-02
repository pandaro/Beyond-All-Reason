---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- forecast_crossing.lua (order 150, pandaro): the lines crossing of who passes the line of the enemy toward us, the black box
-- alone. Our line at x 300, theirs at x 800: toward us is -x
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO ForecastTM:CrossTurn", function()
	local M, world ---@type table, table
	local frame ---@type integer
	local ENEMY ---@type table

	local function turn(x)
		ENEMY.x = x
		ENEMY.INDEX = world.grid:RawPosToIndex(x, 400)
		frame = frame + 30
		world.ai.forecasttm:CrossTurn(frame)
	end

	local function texts()
		local OUT = {}
		for n, line in ipairs(M.lines(" crossing ")) do
			OUT[n] = line:match(" crossing (.*)$")
		end
		return OUT
	end

	before_each(function()
		M = SgoTeam.military()
		world = M.world
		world.env.DebugGM.BLACKBOX = true
		world.ai.alliesam.TEAMS, world.ai.alliesam.DEAD = { SgoTeam.TEAM }, {}
		world.enemyAhead = function(x)
			return 800 - x
		end
		world.ai.tactictm.AheadNow = function(_, x)
			return x - 300
		end
		SgoTeam.place(world, 900, "armpw", 1, 900, 400, SgoTeam.ENEMY_TEAM)
		ENEMY = { id = 900, UNIT = world.ai.armygm.UNITS.armpw, layer = "G", set = "los", z = 400 }
		world.ai.enemyam.LIST = { ENEMY }
		world.blobs.G[1] = M.newBlob(7, 600, 400, 540)
		frame, world.echoes = 0, {}
	end)

	it(
		"one that comes out and passes our line: when it was out, with its group, and how long after it is in",
		function()
			turn(900)
			turn(795) -- past it, not by enough
			assert.same({}, texts())
			turn(600)
			local out =
				"event=out unit=900 def=armpw metal=54 from=behind x=600 z=400 ahead=200 blob=7 bmetal=540 toours=300"
			assert.same({ out }, texts())
			turn(400)
			turn(200)
			assert.equal("event=end unit=900 how=in secs=2.0 from=behind", texts()[2])
			turn(400)
			turn(200)
			assert.equal(2, #texts()) -- once in, it starts again only from behind their line
			turn(900)
			turn(600)
			assert.equal(3, #texts())
		end
	)

	it("one that goes back, one that dies, one found already out", function()
		turn(600)
		assert.truthy(texts()[1]:find(" from=found ", 1, true))
		turn(900)
		assert.equal("event=end unit=900 how=back secs=1.0 from=found", texts()[2])
		turn(600)
		world.units[900] = nil
		world.ai.enemyam.LIST = {}
		turn(600)
		assert.equal("event=end unit=900 how=dead secs=1.0 from=behind", texts()[4])
	end)

	it("no building; nothing from a team that does not write, nor with the black box off", function()
		ENEMY.UNIT = world.ai.armygm.UNITS.armmex
		turn(600)
		ENEMY.UNIT = world.ai.armygm.UNITS.armpw
		world.ai.alliesam.DEAD[SgoTeam.TEAM] = true
		world.ai.alliesam.DEAD[SgoTeam.TEAM] = nil
		world.env.DebugGM.BLACKBOX = false
		turn(600)
		assert.same({}, texts())
		world.env.DebugGM.BLACKBOX = true
		turn(600)
		assert.equal(1, #texts())
	end)
end)
