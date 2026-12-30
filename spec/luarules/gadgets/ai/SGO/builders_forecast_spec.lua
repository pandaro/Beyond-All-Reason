---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- builders_forecast.lua (order 146, 5, pandaro): the line placelook of the order of a builder, the black box alone
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO BuildersTM:placeLook", function()
	local world, builder ---@type table, table
	local LOST ---@type table<integer, number> cell -> the metal lost there
	local asked ---@type integer the counts of DamageAM

	local function at(x, z)
		return world.grid:RawPosToIndex(x, z)
	end

	local function looks()
		local LINES = {}
		for _, line in ipairs(world.echoes) do
			LINES[#LINES + 1] = line:match(" placelook (.*)$")
		end
		return LINES
	end

	local function value(name, n) -- of the line n, the last without
		local LINES = looks()
		return (" " .. LINES[n or #LINES]):match(" " .. name .. "=(%S+)")
	end

	local function roadIs(ROAD, ...) -- the answer of SafeRoad
		local ANSWER = { ... }
		world.ai.controlam.SafeRoad = function(controlam)
			for n = #controlam.ROAD, 1, -1 do
				controlam.ROAD[n] = nil
			end
			for n, v in ipairs(ROAD) do
				controlam.ROAD[n] = v
			end
			return ANSWER[1], ANSWER[2], ANSWER[3]
		end
	end

	before_each(function()
		world = SgoTeam.new({ { x = 1000, y = 10, z = 384 } })
		SgoTeam.load(world)
		SgoTeam.place(world, 20, "armck", at(384, 384))
		builder = SgoTeam.behaviour(world, 20)
		world.env.DebugGM.BLACKBOX = true
		LOST, asked = {}, 0
		world.ai.damageam = {
			LostAt = function(_, i)
				asked = asked + 1
				return LOST[i] or 0
			end,
			LostNear = function(_, i)
				local metal = LOST[i] or 0
				for _, j in ipairs(world.grid.NEIGHBOURS[i]) do
					metal = metal + (LOST[j] or 0)
				end
				return metal
			end,
		}
		world.ai.alliesam.Base = function()
			return 384, 384
		end
		world.echoes = {}
	end)

	it("an extractor: the place, and the losses of each cell of the straight line once", function()
		local x, _, z = world.env.Spring.GetUnitPosition(20)
		assert.same({ 384, 384 }, { x, z })
		LOST[at(1000, 384)], LOST[at(700, 384)], LOST[at(1000, 700)] = 40, 100, 7
		world.traffic[at(1000, 384)], world.traffic[at(1000, 700)] = 0.2, 0.6
		roadIs({}, 0)
		builder:Build("mex", -1, world.ids.armmex, 1000, 384)
		assert.equal(1, #looks())
		local secs = string.format("%.1f", 616 / builder.UNIT.speed)
		local text = "unit=20 by=armck job=mex def=armmex cell=%d x=1000 z=384 base=616 lostcell=40 lostnear=147 traffic=0.2"
			.. " trafficnear=0.6 tower=0 mobile=0 foes=0 ours=0 road=line roadlost=140 worst=100 worstcell=%d cells=3"
			.. " length=616 secs=%s"
		assert.equal(string.format(text, at(1000, 384), at(700, 384), secs), looks()[1])
	end)

	it("the road is the one of the order, by its turns, and says which", function()
		LOST[at(700, 384)], LOST[at(384, 640)] = 100, 30
		local TURNS = { 384, 640, 1000, 640, 1000, 384 }
		roadIs(TURNS, 3) -- the safe one
		builder:Build("mex", -1, world.ids.armmex, 1000, 384)
		assert.same({ "safe", "30", tostring(at(384, 640)) }, { value("road"), value("roadlost"), value("worstcell") })
		roadIs(TURNS, 0) -- the shortest, with no threat: it goes straight there by itself
		builder:Build("mex", -1, world.ids.armmex, 1000, 384)
		assert.same({ "short", "30" }, { value("road"), value("roadlost") })
		roadIs(TURNS, nil, "static", 3) -- a threat on both, and it does not flee
		builder:Build("mex", -1, world.ids.armmex, 1000, 384)
		assert.same({ "line", "100" }, { value("road"), value("roadlost") })
		world.ai.alliesam.Fled = function()
			return true
		end
		builder:Build("mex", -1, world.ids.armmex, 1000, 384)
		assert.same({ "least", "30" }, { value("road"), value("roadlost") })
	end)

	it("a spot to see first too; a tower only out of the base; nothing of the rest", function()
		roadIs({}, 0)
		builder:SeeMex(-1, world.ids.armmex, 1000, 384)
		assert.same({ "seemex", "armmex" }, { value("job"), value("def") })
		builder:Build("llt", -1, world.ids.armllt, 1000, 384)
		builder:Build("solar", -1, world.ids.armsolar, 1000, 384)
		assert.equal(1, #looks())
		world.ai.alliesam.Base = function()
			return 3000, 384
		end
		builder:Build("solar", -1, world.ids.armsolar, 1000, 384)
		builder:Build("llt", -1, world.ids.armllt, 1000, 384)
		assert.equal(2, #looks())
		assert.same({ "llt", "2000" }, { value("job"), value("base") })
	end)

	it("with the black box off nothing is counted, and the orders are the same", function()
		roadIs({ 384, 640, 1000, 640, 1000, 384 }, 3)
		builder:Build("mex", -1, world.ids.armmex, 1000, 384)
		local ORDER = world.orders[#world.orders]
		assert.is_true(asked > 0)
		world.env.DebugGM.BLACKBOX, asked = false, 0
		world.ai.builderstm.placeLook = function()
			error("asked")
		end
		builder:Build("mex", -1, world.ids.armmex, 1000, 384)
		assert.same({ 0, 1 }, { asked, #looks() })
		assert.same(ORDER.commands, world.orders[#world.orders].commands)
	end)
end)
