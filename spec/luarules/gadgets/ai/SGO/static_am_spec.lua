---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY = SgoAlly.ENEMY_TEAM
local OURS = 1 -- a team of the alliance
local CLOSE_GAIN = 3
local FAR_CELLS = 65535

describe("SGO StaticAM", function()
	local static ---@type table
	local world ---@type table
	local territory ---@type table<integer, string?> cell -> state of the land
	local points ---@type table[] the POINTS of ControlAM
	local lines ---@type table[] what DrawLine drew
	local zones ---@type table<integer, integer?> cell -> its zone of ZonesGM; none without zones

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function position(X, Z)
		local POS = world.grid.CELLS[cell(X, Z)].POS
		return { x = POS.x, y = POS.y, z = POS.z }
	end

	-- the ground of bot from ROWS, a string for every Z, # out of it; a diagonal step needs a cell at a side
	local function ground(ROWS)
		local grid = world.grid ---@type table
		local NETWORKS = grid:NewDense()
		for i = 1, grid.gridArea do
			local X, Z = grid:IndexToGrid(i)
			NETWORKS:Set(i, string.sub(ROWS[Z], X, X) == "." and 1 or 0)
		end
		local LINKS = {}
		for i = 1, grid.gridArea do
			if NETWORKS:Get(i) > 0 then
				local X, Z = grid:IndexToGrid(i)
				LINKS[i] = {}
				for _, j in ipairs(grid.NEIGHBOURS[i]) do
					local nextX, nextZ = grid:IndexToGrid(j)
					local side = X == nextX
						or Z == nextZ
						or NETWORKS:Get(cell(X, nextZ)) > 0
						or NETWORKS:Get(cell(nextX, Z)) > 0
					if NETWORKS:Get(j) > 0 and side then
						LINKS[i][#LINKS[i] + 1] = j
					end
				end
			end
		end
		return { ready = true, NETWORKS = NETWORKS, LINKS = LINKS }
	end

	-- StaticAM on a map of ROWS, with the modules it reads made up, and the real PathGM
	local function map(ROWS)
		static, world = SgoAlly.new("static_am", "StaticAM", #ROWS[1], #ROWS)
		territory, points, lines, zones = {}, {}, {}, {}
		static.map.DrawLine = function(_, from, to, colour, label)
			lines[#lines + 1] = { from, to, colour, label }
		end
		local ally = world.ally
		ally.controlam = {
			GROUNDS = { bot = ground(ROWS) },
			VERSION = { G = 0 },
			BASES = { OURS = {} },
			TerritoryAt = function(_, _, i)
				return territory[i] or "neutral"
			end,
			Points = function()
				return points
			end,
			NearNetwork = function(_, GROUND, i)
				return GROUND.NETWORKS:Get(i) > 0 and i or nil
			end,
		}
		ally.coveram = { COVER = { G = world.grid:NewDense() }, version = 0 }
		ally.damageam = {
			DAMAGE = world.grid:NewLayer(function(CELL)
				CELL.G, CELL.A, CELL.S = 0, 0, 0
			end),
		}
		ally.enemyam = { LIST = {}, ENEMY_TEAMS = { [ENEMY] = true } }
		ally.ecoam = {
			TEAM_LIST = {},
			StartOf = function(_, teamId)
				local POS = world.starts[teamId]
				return POS and world.grid:PosToIndex(POS)
			end,
			Nuclei = function()
				return {}
			end,
		}
		ally.zonesgm = {
			Zones = function()
				return next(zones) and { true } or {}
			end,
			CellZone = function(_, i)
				return zones[i] or 0
			end,
			Zone = function(_, id)
				return id > 0 and { kind = "land" } or nil
			end,
		}
		SgoAlly.add(world, "path_gm", "PathGM")
	end

	local function seen(X, Z, UNIT, set) -- an enemy of EnemyAM at this turn
		local LIST = world.ally.enemyam.LIST
		LIST[#LIST + 1] = { set = set or "los", UNIT = UNIT or world.DEFS[1], INDEX = cell(X, Z), layer = "G" }
	end

	local function cover(X, Z, metal)
		world.ally.coveram.COVER.G:Set(cell(X, Z), metal)
		world.ally.coveram.version = world.ally.coveram.version + 1
	end

	local function turn() -- the territory changed: the entries are chosen again
		world.ally.controlam.VERSION.G = world.ally.controlam.VERSION.G + 1
		static:Update()
	end

	local function choke(X, Z)
		local POINT = { kind = "choke", INDEX = cell(X, Z), POS = position(X, Z), ENTRY = { bot = cell(X, Z) } }
		points[#points + 1] = POINT
		return POINT
	end

	local function has(CELLS, i)
		for _, j in ipairs(CELLS) do
			if j == i then
				return true
			end
		end
		return false
	end

	it("is an ally module named staticam", function()
		map({ "...." })
		assert.same({ "StaticAM", "staticam", "ally" }, { static:Name(), static:internalName(), static:Scope() })
	end)

	describe("the traffic", function()
		it("adds the metal of the armed mobile enemies seen on the surface, more close to our territory", function()
			map({ "........" })
			territory[cell(1, 1)] = "ours"
			seen(5, 1) -- 4 cells away
			seen(2, 1) -- 1 cell away
			seen(3, 1, world.DEFS[1], "ghost")
			seen(3, 1, world.DEFS[2]) -- unarmed
			seen(3, 1, world.DEFS[6]) -- a turret
			world.ally.enemyam.LIST[#world.ally.enemyam.LIST + 1] =
				{ set = "los", UNIT = world.DEFS[1], INDEX = cell(4, 1), layer = "S" }
			static:Update()
			assert.near(100 * (1 + CLOSE_GAIN / 5), static:TrafficMetal(cell(5, 1)), 1e-9)
			assert.near(100 * (1 + CLOSE_GAIN / 2), static:TrafficMetal(cell(2, 1)), 1e-9)
			assert.same({ 0, 0 }, { static:TrafficMetal(cell(3, 1)), static:TrafficMetal(cell(4, 1)) })
		end)

		it("adds the hits taken, read from DamageAM", function()
			map({ "........" })
			local DAMAGE = world.ally.damageam.DAMAGE
			DAMAGE:Get(cell(6, 1)).G = 40
			DAMAGE:Mark(cell(6, 1))
			static:Update()
			assert.equal(40, static:TrafficMetal(cell(6, 1)))
			assert.same({ 40, 1 }, { static.most, static:Traffic(cell(6, 1)) })
			DAMAGE:Get(cell(6, 1)).G = 10
			assert.equal(10, static:TrafficMetal(cell(6, 1)))
			static:Update()
			assert.same({ 10, 1 }, { static.most, static:Traffic(cell(6, 1)) }) -- the hits change by themselves
		end)

		it("is read as the share of the busiest cell, in tenths, 0 under 0.05, and never halves", function()
			map({ "........" })
			local BIG = { metalCost = 120000, maxRange = 300, isImmobile = false }
			local factor = 1 + CLOSE_GAIN / (1 + FAR_CELLS) -- no territory
			assert.equal(0, static:Traffic(cell(3, 1))) -- no traffic at all
			seen(3, 1, BIG)
			static:Update()
			static:Update()
			assert.near(240000 * factor, static:TrafficMetal(cell(3, 1)), 1e-6) -- two turns, whole
			assert.equal(1, static:Traffic(cell(3, 1)))
			local most = static.most
			static:addTraffic(cell(5, 1), 0.34 * most) -- 0.34: 0.3
			static:addTraffic(cell(6, 1), 0.36 * most) -- 0.36: 0.4
			static:addTraffic(cell(7, 1), 0.049 * most) -- under 0.05: none
			static:addTraffic(cell(8, 1), 0.051 * most) -- 0.1
			assert.same(
				{ 0.3, 0.4, 0, 0.1 },
				{
					static:Traffic(cell(5, 1)),
					static:Traffic(cell(6, 1)),
					static:Traffic(cell(7, 1)),
					static:Traffic(cell(8, 1)),
				}
			)
			static:addTraffic(cell(5, 1), 2 * most) -- the busiest now: 2.34, and 1 / 2.34 is 0.4
			assert.same({ 1, 0.4 }, { static:Traffic(cell(5, 1)), static:Traffic(cell(3, 1)) })
		end)
	end)

	describe("the entries", function()
		it("are the hottest cells out of our territory on the ground, apart from each other", function()
			map({ "..........#.", "............" })
			territory[cell(1, 1)] = "ours"
			territory[cell(9, 1)] = "contested"
			seen(1, 1) -- ours
			seen(9, 1)
			seen(11, 1) -- off the ground
			seen(4, 2)
			seen(4, 2)
			seen(5, 2) -- too close to 4, 2
			seen(12, 2)
			static:Update()
			assert.same({ cell(4, 2), cell(12, 2) }, static:Entries())
		end)

		it("are where the living enemies started and the chokes on the border, without traffic", function()
			map({ "............" })
			world.starts[ENEMY] = position(12, 1)
			territory[cell(1, 1)] = "ours"
			choke(3, 1) -- 2 cells from our territory
			choke(6, 1) -- 5
			static:Update()
			assert.same({ cell(3, 1), cell(12, 1) }, static:Entries())
			world.deadTeams[ENEMY] = true
			static:Update()
			assert.same({ cell(3, 1), cell(12, 1) }, static:Entries()) -- no event
			turn()
			assert.same({ cell(3, 1) }, static:Entries())
			seen(8, 1)
			static:Update()
			assert.same({ cell(8, 1) }, static:Entries())
		end)

		it("are never in the zone of a target of ours, and chosen again when the targets change zone", function()
			map({ "............" })
			for X = 1, 12 do
				zones[cell(X, 1)] = X <= 6 and 1 or 2
			end
			world.starts[OURS] = position(1, 1)
			seen(5, 1)
			seen(5, 1)
			seen(9, 1)
			static:Update()
			assert.same({ cell(9, 1) }, static:Entries())
			points[1] = { kind = "group", COUNT = { ours = 1 }, INDEX = cell(11, 1), ENTRY = { bot = cell(11, 1) } }
			static:Update()
			assert.same({}, static:Entries()) -- none away, and no enemy start
		end)

		it("are chosen again only when the traffic changed by more than ENTRY_CHANGE, or the territory", function()
			map({ "................" })
			static:addTraffic(cell(3, 1), 100)
			static:Update()
			static:addTraffic(cell(10, 1), 20)
			static:Update()
			assert.same({ cell(3, 1) }, static:Entries())
			static:addTraffic(cell(10, 1), 1)
			static:Update()
			assert.same({ cell(3, 1), cell(10, 1) }, static:Entries())
			static:addTraffic(cell(15, 1), 4)
			static:Update()
			assert.same({ cell(3, 1), cell(10, 1) }, static:Entries())
			turn() -- chosen again, but 4 of 100 is under 0.05: no entry
			assert.same({ cell(3, 1), cell(10, 1) }, static:Entries())
			static:addTraffic(cell(15, 1), 2)
			turn()
			assert.same({ cell(3, 1), cell(10, 1), cell(15, 1) }, static:Entries())
		end)
	end)

	describe("the version", function()
		it("grows when the entries, the paths or the weak points change", function()
			map({ "........." })
			world.starts[OURS] = position(9, 1)
			seen(1, 1)
			static:Update()
			local version = static.version
			assert.is_true(version > 0)
			static:Update()
			cover(5, 1, 0) -- the paths again, the same
			static:Update()
			assert.equal(version, static.version)
			cover(5, 1, 300)
			static:Update()
			assert.is_true(static.version > version)
		end)
	end)

	describe("the paths", function()
		-- two roads from the entry at 1, 3 to our base at 9, 3, as long
		local ROADS = { ".........", ".#######.", ".#######.", ".#######.", "........." }

		local function roads()
			map(ROADS)
			world.starts[OURS] = position(9, 3)
			seen(1, 3)
		end

		it("go around a road covered by a turret", function()
			roads()
			cover(5, 1, 300)
			static:Update()
			local cost, CELLS = static:Breach(cell(9, 3))
			assert.same({ cell(1, 3), cell(9, 3) }, { CELLS[1], CELLS[#CELLS] })
			assert.is_true(has(CELLS, cell(5, 5)))
			assert.is_false(has(CELLS, cell(5, 1)))
			assert.equal(2 * 17 + 8 * 12, cost)
			assert.same({ { kind = "base", INDEX = cell(9, 3) } }, static:Targets())
			cover(5, 1, 0)
			cover(5, 5, 300)
			static:Update()
			cost, CELLS = static:Breach(cell(9, 3))
			assert.is_true(has(CELLS, cell(5, 1)))
			assert.equal(2 * 17 + 8 * 12, cost)
		end)

		it("cost the cover, the most cover as much as COVER_WEIGHT, when no road is free", function()
			roads()
			cover(5, 1, 300)
			cover(5, 5, 150)
			static:Update()
			local cost, CELLS = static:Breach(cell(9, 3))
			assert.is_true(has(CELLS, cell(5, 5)))
			assert.equal(2 * 17 + 8 * 12 + 60, cost)
		end)

		it("are made again only when the cover, the entries or the targets change", function()
			roads()
			static:Update()
			static:Update()
			assert.equal(1, static.dijkstras)
			cover(5, 1, 300)
			static:Update()
			assert.equal(2, static.dijkstras)
			seen(1, 3) -- the same entry
			static:Update()
			assert.equal(2, static.dijkstras)
			seen(9, 1)
			seen(9, 1) -- another, apart
			turn()
			assert.same({ 3, { cell(1, 3), cell(9, 1) } }, { static.dijkstras, static:Entries() })
			points[1] = { kind = "group", COUNT = { ours = 1 }, ENTRY = { bot = cell(5, 1) } }
			static:Update()
			assert.equal(4, static.dijkstras)
			assert.same({ "base", "group" }, { static:Targets()[1].kind, static:Targets()[2].kind })
		end)

		it("have no breach to a target that no path reaches", function()
			map({ "...#." })
			world.starts[OURS] = position(5, 1)
			seen(1, 1)
			static:Update()
			assert.is_nil(static:Breach(cell(5, 1)))
		end)
	end)

	describe("the weak points", function()
		it("are first the choke that all the paths go through", function()
			map({ "#########", ".........", "#########" })
			world.starts[OURS] = position(9, 2)
			points[1] = { kind = "group", COUNT = { ours = 1 }, ENTRY = { bot = cell(7, 2) } }
			points[2] = { kind = "group", COUNT = { ours = 0 }, ENTRY = { bot = cell(8, 2) } }
			local AWAY = choke(5, 1)
			local NECK = choke(4, 2)
			cover(4, 2, 200)
			territory[cell(8, 2)], territory[cell(9, 2)] = "ours", "ours"
			seen(1, 2)
			static:Update()
			local WEAK = static:Weak()
			assert.same({ "choke", NECK, 2, 200 }, { WEAK[1].kind, WEAK[1].POINT, WEAK[1].paths, WEAK[1].cover })
			assert.same({ "cell", cell(8, 2), 1 }, { WEAK[2].kind, WEAK[2].INDEX, WEAK[2].paths })
			assert.same({ "cell", cell(9, 2), 1 }, { WEAK[3].kind, WEAK[3].INDEX, WEAK[3].paths })
			assert.equal(3, #WEAK) -- not the choke with no path
			assert.is_not_nil(AWAY)
		end)
	end)

	it("draws the traffic in runs, the entries, the paths and the weak chokes on channel 4", function()
		map({ "#########", ".........", "#########" })
		world.starts[OURS] = position(9, 2)
		choke(4, 2)
		seen(1, 2)
		seen(2, 2)
		static.drawDebug = true
		static:Update()
		local count = {}
		for _, DRAWING in ipairs(world.drawings) do
			count[DRAWING[1]] = (count[DRAWING[1]] or 0) + 1
			if DRAWING[1] ~= "EraseAll" then
				assert.equal(4, DRAWING[#DRAWING])
			end
		end
		assert.same({ EraseAll = 1, DrawRectangle = 1, DrawCircle = 1, DrawPoint = 1 }, count)
		assert.same({ 1, "base 96" }, { #lines, lines[1][4] })
	end)
end)
