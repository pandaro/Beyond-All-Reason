---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- the builders that fly, with AirSwitch.ON (order 148, 7, pandaro): they work only behind our line, here z under 512
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local BEHIND, AHEAD = { x = 400, y = 10, z = 400 }, { x = 400, y = 10, z = 640 }

describe("SGO, a builder that flies works only behind our line", function()
	local world, builderstm, buildingstm, tactictm, ids ---@type table, table, table, table, table<string, integer>
	local plane, bot, FLYER ---@type table, table, table

	before_each(function()
		world = SgoTeam.new({ BEHIND, AHEAD })
		ids = world.ids
		SgoTeam.load(world)
		SgoTeam.loadLabs(world)
		builderstm, buildingstm, tactictm = world.ai.builderstm, world.ai.buildingstm, world.ai.tactictm
		world.env.AirSwitch.ON = true
		tactictm.BehindLine = function(_, _, z)
			return z < 512
		end
		tactictm.BoldReach = function() -- the line lets the others ahead
			return true
		end
		SgoTeam.place(world, 20, "armck", 1, 400, 300)
		SgoTeam.place(world, 21, "armck", 1, 400, 300)
		bot, plane = SgoTeam.behaviour(world, 20), SgoTeam.behaviour(world, 21)
		FLYER = {}
		for field, value in pairs(plane.UNIT) do
			FLYER[field] = value
		end
		FLYER.mtype = "air"
		plane.UNIT = FLYER
		bot.ready, plane.ready = true, true
	end)

	local function both(may) -- what the bot may, and the plane
		return { may(bot) and true or false, may(plane) and true or false }
	end

	it("no extractor, no tower, no help and no place past it", function()
		for _, SPOT in ipairs({ BEHIND, AHEAD }) do
			local k, flies = SPOT == BEHIND and 1 or 2, SPOT == BEHIND
			assert.same(
				{ true, flies },
				both(function(builder)
					return buildingstm:SpotFree(k, builder.UNIT, 400, 300)
				end)
			)
			assert.same(
				{ true, flies },
				both(function(builder)
					return builderstm:mayDefend(builder, ids.armllt, SPOT.x, SPOT.z)
				end)
			)
			assert.same(
				{ true, flies },
				both(function(builder)
					return builderstm:mayHelp(builder, 400, 300, SPOT.x, SPOT.z, world.DEFS[ids.armmex])
				end)
			)
			assert.same(
				{ true, flies },
				both(function(builder)
					return not builderstm:dropUnsafe(builder, -k, SPOT.x, SPOT.z)
				end)
			)
		end
	end)

	it("it is not the one of the place won, nor of the push", function()
		local best = builderstm:VictoryBuilder(400, 640)
		assert.equal(bot, best)
		builderstm:Remove(bot)
		assert.is_nil((builderstm:VictoryBuilder(400, 640)))
		assert.equal(plane, (builderstm:VictoryBuilder(400, 400)))
	end)

	it("it follows none that works past it, and leaves its job once the line is behind that", function()
		bot:Build("mex", -2, ids.armmex, AHEAD.x, AHEAD.z)
		assert.is_false(builderstm:mayFollow(plane, bot))
		bot:Build("mex", -1, ids.armmex, BEHIND.x, BEHIND.z)
		assert.is_true(builderstm:mayFollow(plane, bot))
		builderstm:follow(plane, bot)
		assert.is_false(builderstm:dropPast(plane))
		bot:Build("mex", -2, ids.armmex, AHEAD.x, AHEAD.z)
		assert.is_true(builderstm:dropPast(plane))
		assert.are_not.equal(bot.id, plane.leaderID)
		assert.is_false(builderstm:dropPast(bot))
		plane:Build("mex", -1, ids.armmex, BEHIND.x, BEHIND.z)
		assert.is_false(builderstm:dropPast(plane))
		tactictm.BehindLine = function(_, _, z)
			return z < 350
		end
		assert.is_true(builderstm:dropPast(plane))
		assert.are_not.equal(BEHIND.z, plane.z)
	end)

	it("without a line, and with the air off, it works anywhere", function()
		tactictm.BehindLine = function() end
		assert.is_true(tactictm:FlyerMay(FLYER, AHEAD.x, AHEAD.z))
		tactictm.BehindLine = function()
			return false
		end
		assert.is_false(tactictm:FlyerMay(FLYER, AHEAD.x, AHEAD.z))
		world.env.AirSwitch.ON = false
		assert.is_true(tactictm:FlyerMay(FLYER, AHEAD.x, AHEAD.z))
	end)
end)
