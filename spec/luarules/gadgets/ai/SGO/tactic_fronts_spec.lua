---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- tactic_fronts.lua (order 149, 5, pandaro): the lines frontside and frontcost, the black box alone. The fronts are made up:
-- the first to x 500, the second past it
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO TacticTM:frontsTurn", function()
	local M, world, tactictm, FRONTS, calls ---@type table, table, table, table[], integer

	local function side(kind, ours, allies, theirs)
		return {
			kind = kind,
			army = { ours },
			mexes = { 3 },
			allies = allies,
			theirs = theirs,
			allyMexes = 5,
			theirMexes = 2,
		}
	end

	local function texts(kind)
		local OUT = {}
		for n, line in ipairs(M.lines(" " .. kind .. " ")) do
			OUT[n] = line:match(" " .. kind .. " (.*)$")
		end
		return OUT
	end

	-- a unit at x sent to toX: in its line, or by its last order
	local function member(x, toX, ordered)
		return {
			UNIT = world.ai.armygm.UNITS.armpw,
			PARAMS = { ordered and toX or 0, 0, ordered and 100 or 0 },
			lineX = not ordered and toX or nil,
			lineZ = 100,
			Position = function()
				return x, 100
			end,
		}
	end

	before_each(function()
		M = SgoTeam.military()
		world = M.world
		tactictm, calls = world.ai.tactictm, 0
		tactictm.teamId = 1
		FRONTS = { side("land", 1000, 3000, 2000), side("sea", 0, 0, 600), side("land", 0, 0, 0) }
		world.ai.frontsam = {
			Fronts = function()
				calls = calls + 1
				return FRONTS
			end,
			Look = function()
				calls = calls + 1
			end,
			AreasLook = function() end,
			At = function(_, _, x)
				return x < 0 and 0 or x < 500 and 1 or 2
			end,
		}
		world.ai.mapgm.ComponentAt = function()
			return 1
		end
		world.ai.mapgm.Reachable = function(_, _, _, _, toX)
			return toX < 900
		end
		world.ai.militarytm.LINES = {
			[0] = { count = 4, MEMBERS = { member(100, 200), member(100, 600), member(100, 950, true), member(600) } },
			[7] = { count = 1, MEMBERS = { member(600, 700) } },
		}
		tactictm.PUSH = nil
		world.env.DebugGM.BLACKBOX, world.echoes = true, {}
	end)

	it("once a minute: a line for every front where someone is, and what one line for all of them costs", function()
		local metal = world.ai.armygm.UNITS.armpw.metalCost
		tactictm.PUSH = { goX = 700, goZ = 100 }
		tactictm:frontsTurn(1800)
		assert.same({
			"front=1 kind=land ours=1000 allies=3000 theirs=2000 mex=3 allymex=5 theirmex=2",
			"front=2 kind=sea ours=0 allies=0 theirs=600 mex=3 allymex=5 theirmex=2",
		}, texts("frontside"))
		local cost = "fronts=3 army=%d cannot=%d other=%d push=%s pushfront=%d armyfront=1 pushmetal=%d alone=600"
		assert.same({ cost:format(5 * metal, metal, metal, "yes", 2, 3 * metal) }, texts("frontcost"))
		tactictm:frontsTurn(3599)
		assert.equal(1, #texts("frontcost"))
		tactictm.PUSH = { goX = 300, goZ = 100 }
		tactictm:frontsTurn(3600)
		tactictm.PUSH = nil
		tactictm:frontsTurn(5400)
		assert.equal(cost:format(5 * metal, metal, metal, "no", 1, metal), texts("frontcost")[2])
		assert.equal(cost:format(5 * metal, metal, metal, "none", 0, 0), texts("frontcost")[3])
	end)

	-- order 149 bis: reachable up to x 900, the line at 950 and 800; the spots at 850, 1000 (ahead) and 100 (behind)
	it("reach: the army with no post, who of it reaches another point of the line, the spots ahead", function()
		local metal = world.ai.armygm.UNITS.armpw.metalCost
		world.ai.alliesam.Base = function()
			return 100, 100
		end
		world.ai.builderstm = { FACTION = { builder = "armpw" } }
		tactictm.Line = function()
			return { 950, 800 }, { 100, 100 }, 2
		end
		tactictm.BehindLine = function(_, x)
			return x < 500
		end
		tactictm.roadStart = function()
			return 100, 100
		end
		world.ai.buildingstm.SPOTS = { { x = 850, z = 0 }, { x = 1000, z = 0 }, { x = 100, z = 0 } }
		world.ai.buildingstm.OpenSpots = function(_, UNIT, _, _, OUT)
			OUT[1], OUT[2], OUT[3] = 1, 3, 2
			return UNIT.mtype == "amp" and 3 or 2
		end
		local posted, AMPHIBIAN = member(100, 200), member(300)
		posted.post = 0
		AMPHIBIAN.UNIT = { metalCost = 10 * metal, mtype = "amp" }
		world.ai.militarytm.SQUADS = {
			{ mtype = "bot", MEMBERS = { posted, member(100) } },
			{ mtype = "amp", MEMBERS = { AMPHIBIAN } },
			{ mtype = "air", MEMBERS = { member(100) } },
		}
		tactictm:frontsTurn(1800)
		local text = "army=%d nopost=%d could=%d mtype=amp spots=1 armyspots=2"
		assert.same({ text:format(12 * metal, 11 * metal, 11 * metal) }, texts("reach"))
		tactictm.Line = function()
			return { 950 }, { 100 }, 1
		end
		tactictm:frontsTurn(3600)
		assert.equal(text:format(12 * metal, 11 * metal, 0), texts("reach")[2])
	end)

	it("with the black box off nothing is counted", function()
		world.env.DebugGM.BLACKBOX = false
		tactictm:frontsTurn(1800)
		assert.equal(0, calls)
		assert.equal(0, #world.echoes)
	end)

	it("no line before the fronts are counted", function()
		FRONTS = nil
		tactictm:frontsTurn(1800)
		assert.equal(1, calls)
		assert.equal(0, #world.echoes)
	end)
end)
