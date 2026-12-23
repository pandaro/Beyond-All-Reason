---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY = SgoAlly.ENEMY_TEAM
local SCOUT = { mtype = "bot" }

-- how much we know of the enemy (control_known.lua), on the real EnemyAM and ScoutedAM: four cells in a row
describe("SGO ControlAM, how much we know of the enemy", function()
	local control ---@type table
	local scoutedam ---@type table
	local world ---@type table
	local threat ---@type table<integer, number> cell -> the threat for the scout
	local x, z ---@type number, number the middle of the base, in the first cell

	before_each(function()
		local enemyam
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM", 4, 1)
		scoutedam = SgoAlly.add(world, "scouted_am", "ScoutedAM")
		scoutedam.ai.mapgm = {
			ComponentAt = function()
				return 1
			end,
			ComponentsIn = function(_, _, _, OUT) -- all in the component 1
				OUT[1], OUT[2] = 1, 10
				return 1
			end,
		}
		threat = {}
		function enemyam.ThreatFor(_, UNIT, i)
			assert.equal(SCOUT, UNIT)
			return threat[i] or 0
		end
		enemyam.ENEMY_LIST = { ENEMY }
		world.ally.enemyam, world.ally.scoutedam = enemyam, scoutedam
		world.env.VFS.Include("luarules/gadgets/ai/SGO/control_am.lua")
		control = setmetatable({ ai = world.ally }, { __index = world.env.ControlAM })
		control:initKnown()
		local POS = world.grid.CELLS[1].POS
		x, z = POS.x, POS.z
	end)

	local function seen(...) -- the cells ever seen
		for _, i in ipairs({ ... }) do
			scoutedam.SCOUTED:Set(i, 1)
		end
	end

	it("knows no area without a base", function()
		seen(1, 2, 3, 4)
		assert.same({ 0, 0, 0 }, { control:KnownPart(SCOUT, nil, nil) })
		assert.same({ 0, 0, 0 }, { control:KnownPart(SCOUT, -1, -1) })
	end)

	it("counts all the cells that a bot reaches without a scout, whatever their threat", function()
		seen(1)
		threat[2] = 100
		assert.same({ 0.25 / 0.8 / 2, 0.25, 0 }, { control:KnownPart(nil, x, z) })
	end)

	it("counts for a scout the cells it reaches through no threat over SAFE_THREAT", function()
		seen(1)
		threat[2] = 0
		assert.same({ 0.25 / 0.8 / 2, 0.25, 0 }, { control:KnownPart(SCOUT, x, z) })
		threat[2] = 1 -- the cells from there on are not reached
		assert.same({ 0.5, 1, 0 }, { control:KnownPart(SCOUT, x, z) })
	end)

	it("is half the area and half the commanders and labs seen, each full before all is seen; 1 with both", function()
		local enemyam = world.ally.enemyam
		seen(1, 2)
		enemyam.COMMANDER_SEEN[ENEMY] = 0
		local known, area, sight = control:KnownPart(SCOUT, x, z)
		assert.near((0.5 / 0.8 + 0.5 / 0.9) / 2, known, 1e-9)
		assert.same({ 0.5, 0.5 }, { area, sight })
		seen(3, 4)
		enemyam.LAB_SEEN[ENEMY] = 0
		assert.same({ 1, 1, 1 }, { control:KnownPart(SCOUT, x, z) })
	end)
end)
