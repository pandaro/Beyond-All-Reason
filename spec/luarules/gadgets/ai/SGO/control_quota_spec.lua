---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY = SgoAlly.ENEMY_TEAM
local OURS, ALLIED = 1, 2 -- the teams of the alliance; 1 of SGO
local SIDE_X, SIDE_Z = 8, 6

-- order 83 (pandaro): the territory by the closest building and the quotas of the alliance (control_quota.lua)
describe("SGO ControlAM, the territory and the quotas", function()
	local control ---@type table
	local enemyam ---@type table
	local world ---@type table

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function start(teamId, X, Z)
		world.starts[teamId] = world.grid.CELLS[cell(X, Z)].POS
	end

	before_each(function()
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM", SIDE_X, SIDE_Z)
		local ally = world.ally
		local NETWORKS = world.grid:NewDense()
		for i = 1, world.grid.gridArea do
			NETWORKS:Set(i, 1)
		end
		ally.mapgm.NETWORKS = { bot = NETWORKS }
		ally.alliesam = SgoAlly.register(world, { OURS, ALLIED })
		ally.alliesam.STARTS, ally.alliesam.DEAD, ally.alliesam.ALL = {}, {}, {}
		ally.ecoam = {
			SPOTS = { {}, {}, {}, {}, {}, {}, {}, {} }, -- 8 spots: 4 due to the alliance, 2 to a team
			isOurs = function(_, team)
				return team == OURS
			end,
		}
		enemyam.UNKNOWN_RANGE = 500
		world.env.VFS.Include("luarules/gadgets/ai/SGO/control_am.lua")
		local game = {
			Frame = function()
				return world.frame
			end,
		}
		control = setmetatable({ ai = ally, game = game }, { __index = world.env.ControlAM })
		control:initQuota()
	end)

	-- the starts: ours on the west, the enemy on the east
	local function starts()
		local alliesam = world.ally.alliesam
		start(OURS, 1, 2)
		start(ALLIED, 1, 5)
		start(ENEMY, 8, 3)
		alliesam.STARTS[OURS], alliesam.STARTS[ALLIED] = world.starts[OURS], world.starts[ALLIED]
		enemyam.STARTS[ENEMY] = world.starts[ENEMY]
	end

	-- a turn later than the last territory: made again
	local function later()
		world.frame = world.frame + world.env.Schedule.STEP
	end

	-- the team of the closest building of the alliance to the cell, once the territory is made
	local function teamOf(i)
		control:Held(i)
		return control.LABEL[i]
	end

	it("gives every cell to the team of the closest start or building, held if closer than the enemy", function()
		starts()
		assert.equal(1, control:LaneCode(OURS, cell(1, 1)))
		assert.equal(0, control:LaneCode(ALLIED, cell(1, 1)))
		assert.is_true(control:Held(cell(1, 1)))
		assert.is_false(control:Held(cell(8, 3)))
		assert.equal(OURS, teamOf(cell(8, 1))) -- of our lane, but not held
		assert.is_false(control:Held(cell(8, 1)))
	end)

	it("makes the border of two teams of both: 3 for its team, 2 for the other", function()
		starts()
		-- Z 3 is closer to our start (Z 2), Z 4 to the allied one (Z 5)
		assert.equal(3, control:LaneCode(OURS, cell(1, 3)))
		assert.equal(2, control:LaneCode(ALLIED, cell(1, 3)))
		assert.equal(2, control:LaneCode(OURS, cell(1, 4)))
		local cells, border = control:TerritoryCells(OURS)
		assert.is_true(cells > 0 and border > 0)
	end)

	it("stops at a building of an ally, under way too", function()
		starts()
		assert.equal(OURS, teamOf(cell(3, 2)))
		world:place(50, "mex", ALLIED, cell(3, 2)).nanoframe = true
		later()
		assert.equal(ALLIED, teamOf(cell(3, 2)))
		assert.equal(0, control:LaneCode(OURS, cell(4, 2)))
	end)

	it("loses the cells closer to an enemy building known", function()
		starts()
		assert.is_true(control:Held(cell(4, 2)))
		world:place(60, "mex", ENEMY, cell(5, 2))
		enemyam:addStatic(60, world.DEFS[world.ids.mex])
		later()
		assert.is_false(control:Held(cell(5, 2)))
		assert.is_false(control:Held(cell(4, 2))) -- closer to it than to our start
	end)

	it("holds the quotas: held over due, no cap, of the team and of the alliance", function()
		starts()
		world:place(70, "mex", OURS, cell(1, 1))
		world:place(71, "mex", OURS, cell(2, 1))
		world:place(72, "mex", OURS, cell(2, 2))
		world:place(73, "mex", ALLIED, cell(1, 6)).nanoframe = true -- under way: not counted
		local mex, area, allyMex, allyArea = control:Quotas(OURS)
		assert.is_near(3 / 2, mex, 1e-9) -- 8 spots, 2 alliances, 2 teams: 2 due
		assert.is_near(3 / 4, allyMex, 1e-9)
		-- 48 cells, 24 due to the alliance, 12 to a team: no enemy known but its start, every cell held is 1
		assert.is_true(area > 1)
		local held = 0
		for i = 1, world.grid.gridArea do
			held = held + (control:Held(i) and 1 or 0)
		end
		assert.is_near(held / 24, allyArea, 1e-9)
	end)

	it("counts a cell with an enemy near as ours over ours and theirs, and writes the line once a minute", function()
		starts()
		world.env.DebugGM.BLACKBOX = true
		local POS = world.grid.CELLS[cell(2, 2)].POS
		enemyam.LIST[#enemyam.LIST + 1] = { x = POS.x, z = POS.z, UNIT = world.DEFS[world.ids.tank] }
		control:quotaCheck()
		assert.is_true(control.contested > 0)
		assert.is_true(control.contestedValue < control.contested) -- none of ours: 0 each
		local line
		for _, text in ipairs(world.echoes) do
			line = text:find("[SGO bb] 0 1 quota ", 1, true) and text or line
		end
		assert.is_truthy(line)
		assert.is_truthy(line:find("contested=", 1, true))
		local count = #world.echoes
		world.frame = world.frame + 30
		control:quotaCheck()
		assert.equal(count, #world.echoes)
	end)

	it("knows team 0 as a team of the alliance (the 83-guarda: its lane was empty)", function()
		local alliesam = world.ally.alliesam
		alliesam.TEAMS = { 0, OURS }
		start(0, 1, 2)
		start(OURS, 1, 5)
		alliesam.STARTS[0], alliesam.STARTS[OURS] = world.starts[0], world.starts[OURS]
		enemyam.STARTS = { [3] = world.grid.CELLS[cell(8, 3)].POS }
		assert.equal(1, control:LaneCode(0, cell(1, 1)))
		assert.equal(0, teamOf(cell(1, 1)))
		assert.is_true(control:TerritoryCells(0) > 0)
	end)

	it("counts the armies: our metal over both, our level less the one of the enemy; 0 and 0 with none", function()
		assert.same({ 0, 0 }, { control:Armies() })
		local TANK, TANK2 = world.DEFS[world.ids.tank], world.DEFS[world.ids.tank2] -- 100 metal, 400 of level 2
		local alliesam = world.ally.alliesam
		alliesam.ALL[1] = { finished = true, UNIT = TANK }
		alliesam.ALL[2] = { finished = true, UNIT = TANK }
		alliesam.ALL[3] = { finished = false, UNIT = TANK2 } -- under way
		alliesam.ALL[4] = { finished = true, UNIT = world.DEFS[world.ids.turret] }
		alliesam.ALL[5] = { finished = true, UNIT = world.DEFS[world.ids.commander] }
		alliesam.ALL[6] = { finished = true, UNIT = world.DEFS[world.ids.con] }
		assert.same({ 1, 0 }, { control:Armies() }) -- no enemy known
		enemyam.LIST[1] = { id = 90, UNIT = TANK2 }
		enemyam.LIST[2] = { id = 91 } -- a dot
		enemyam.MEMORY[92] = { id = 92, UNIT = TANK }
		enemyam.armyMetal, enemyam.pileMetal, enemyam.pileCount = 400, 100, 1
		local advantage, tech = control:Armies()
		assert.near(2 / 7, advantage, 1e-9) -- 200 over 200 + 500
		assert.near(1 - 9 / 5, tech, 1e-9) -- 400 of level 2 and 100 of level 1
	end)

	describe("Outweighs", function() -- a builder of the team 1 goes 1000 elmos to the east
		local ours ---@type table[]

		before_each(function()
			ours = {}
			world.ally.alliesam.ALL = ours
		end)

		local function outweighs()
			return control:Outweighs(1, { speed = 100 }, 0, 100, 1000, 100) -- 10 seconds
		end

		local function enemy(x, z, UNIT)
			table.insert(enemyam.LIST, { x = x, z = z, UNIT = UNIT })
		end

		local function army(unitID, team, x, SET)
			local UNIT = { metalCost = 300, speed = 50, RANGE = { G = 300 }, mtype = "bot" }
			for key, value in pairs(SET or {}) do
				UNIT[key] = value
			end
			world:place(unitID, "tank", team, 1)
			world.units[unitID].x, world.units[unitID].z = x, 100
			table.insert(ours, { id = unitID, team = team, UNIT = UNIT, finished = true })
		end

		it("is true with no enemy that reaches the place or the road", function()
			assert.is_true(outweighs())
			enemy(500, 501, { metalCost = 200, RANGE = { G = 400 } })
			enemy(500, 100, { metalCost = 200, RANGE = { G = 0 } })
			assert.is_true(outweighs())
		end)

		it("weighs an enemy on the road against our army that arrives first, of our team only", function()
			enemy(500, 500, { metalCost = 200, RANGE = { G = 400 } })
			assert.is_false(outweighs())
			army(30, 1, 499) -- after the builder
			army(31, 2, 900) -- of an ally
			army(32, 1, 900, { isBuilder = true })
			army(33, 1, 900, { isImmobile = true })
			army(34, 1, 900, { mtype = "air" })
			assert.is_false(outweighs())
			army(35, 1, 501)
			assert.is_true(outweighs())
			enemy(1000, 100, { metalCost = 100, RANGE = { G = 400 } }) -- as much as ours: not more
			assert.is_false(outweighs())
		end)

		it("counts a dot of the radar within 600 elmos", function()
			enemyam.DotMetal = function()
				return 150
			end
			enemy(1000, 701)
			assert.is_true(outweighs())
			enemy(1000, 700)
			assert.is_false(outweighs())
			army(30, 1, 900)
			assert.is_true(outweighs())
		end)
	end)

	it("counts the alliances at the start: ours and the one of the enemy", function()
		assert.equal(2, control:Alliances())
	end)
end)
