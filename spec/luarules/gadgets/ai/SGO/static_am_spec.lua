---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY = SgoAlly.ENEMY_TEAM
local OURS = 1 -- a team of the alliance
local HALF_LIFE = 9000 -- frames: the traffic halves in 5 minutes

describe("SGO StaticAM", function()
	local static ---@type table
	local world ---@type table
	local territory ---@type table<integer, string?> cell -> state of the land
	local points ---@type table[] the POINTS of ControlAM
	local lines ---@type table[] what DrawLine drew
	local zones ---@type table<integer, integer?> cell -> its zone of ZonesGM; none without zones
	local towers ---@type table<integer, table[]> team -> the cards of its towers in AlliesAM (x, z, UNIT, finished)
	local homes ---@type table<integer, table<string, table[]>> team -> kind -> the cards of its buildings (order 57)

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
		territory, points, lines, zones, towers = {}, {}, {}, {}, {}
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
		homes = {}
		ally.alliesam = {
			TEAMS = { OURS, 2 },
			STARTS = {},
			DEAD = {},
			List = function(_, team, key) -- order 57: the towers, the buildings of the home by their kind
				if key == "turret" then
					return towers[team] or {}
				end
				return homes[team] and homes[team][key] or {}
			end,
		}
		ally.damageam = {
			DAMAGE = world.grid:NewLayer(function(CELL)
				CELL.G, CELL.A, CELL.S = 0, 0, 0
			end),
		}
		ally.enemyam = { LIST = {}, ENEMIES = {}, ENEMY_TEAMS = { [ENEMY] = true } }
		ally.ecoam = {
			TEAM_LIST = {},
			StartOf = function(_, teamId)
				local POS = world.starts[teamId]
				return POS and world.grid:PosToIndex(POS)
			end,
			LabCells = function(_, LIST)
				return LIST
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

	local nextID = 0
	-- an enemy of EnemyAM from this turn on, until gone: its data, whose INDEX moves it
	local function seen(X, Z, UNIT, set)
		local enemyam = world.ally.enemyam
		nextID = nextID + 1
		local ENEMY = { id = nextID, set = set or "los", UNIT = UNIT or world.DEFS[1], INDEX = cell(X, Z), layer = "G" }
		enemyam.LIST[#enemyam.LIST + 1], enemyam.ENEMIES[nextID] = ENEMY, ENEMY
		return ENEMY
	end

	local function gone(ENEMY) -- dead, or forgotten by EnemyAM
		local enemyam = world.ally.enemyam
		for n, OTHER in ipairs(enemyam.LIST) do
			if OTHER == ENEMY then
				table.remove(enemyam.LIST, n)
				break
			end
		end
		enemyam.ENEMIES[ENEMY.id] = nil
	end

	local function diagonal() -- of the map, elmos
		return math.sqrt(world.grid.elmoMapSizeX ^ 2 + world.grid.elmoMapSizeZ ^ 2)
	end

	local function tenths(share)
		return math.floor(10 * share + 0.5) / 10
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
			seen(4, 1).layer = "S"
			static:Update()
			assert.same({ 100, 100 }, { static:TrafficMetal(cell(5, 1)), static:TrafficMetal(cell(2, 1)) })
			assert.same({ 0, 0 }, { static:TrafficMetal(cell(3, 1)), static:TrafficMetal(cell(4, 1)) })
			local side = world.grid.gridSize
			local far, near = 1 - 4 * side / diagonal(), 1 - side / diagonal() -- the closeness of each
			assert.same({ 1, tenths(far / near) }, { static:Traffic(cell(2, 1)), static:Traffic(cell(5, 1)) })
		end)

		it("counts a passage: an enemy that stays in a cell for 60 turns as one that crosses it in a turn", function()
			map({ "........" })
			seen(3, 1)
			local CROSSING = seen(6, 1)
			static:Update()
			gone(CROSSING)
			for _ = 2, 60 do
				world.frame = world.frame + 15
				static:Update()
			end
			local left = 100 * 0.5 ^ (world.frame / HALF_LIFE)
			assert.near(left, static:TrafficMetal(cell(3, 1)), 1e-6)
			assert.near(left, static:TrafficMetal(cell(6, 1)), 1e-6)
		end)

		it("gives the same grids with turns every 15 frames and every 57, but for the decay", function()
			local LAST = 57 * 20 -- a frame of both: 15 * 76
			local DWELL = 120 -- frames of the enemy in each cell, more than a turn: every cell is seen
			local function crossing(step)
				map({ "........" })
				territory[cell(1, 1)] = "ours"
				local ENEMY = seen(1, 1)
				for frame = 0, LAST, step do
					world.frame = frame
					ENEMY.INDEX = cell(math.min(8, math.floor(frame / DWELL) + 1), 1)
					static:Update()
				end
				local METAL, SHARES = {}, {}
				for X = 1, 8 do
					METAL[X], SHARES[X] = static:TrafficMetal(cell(X, 1)), static:Traffic(cell(X, 1))
				end
				return METAL, SHARES
			end
			local METAL15, SHARES15 = crossing(15)
			local METAL57, SHARES57 = crossing(57)
			local late = 1 - 0.5 ^ (57 / HALF_LIFE) -- a passage seen at most a turn of 57 frames late decays less
			for X = 1, 8 do
				assert.is_true(METAL15[X] > 0)
				assert.near(METAL15[X], METAL57[X], late * METAL15[X])
			end
			assert.same(SHARES15, SHARES57)
		end)

		it("forgets slowly: the same flow from the north and then from the south, the north is worth less", function()
			map({ "...", "...", "..." })
			local function flow(X, Z)
				local ENEMIES = {}
				for n = 1, 5 do
					ENEMIES[n] = seen(X, Z)
				end
				static:Update()
				for _, ENEMY in ipairs(ENEMIES) do
					gone(ENEMY)
				end
			end
			flow(2, 1)
			world.frame = 2 * HALF_LIFE -- two half-lives without a passage in the north
			flow(2, 3)
			assert.near(500 / 4, static:TrafficMetal(cell(2, 1)), 1e-6)
			assert.equal(500, static:TrafficMetal(cell(2, 3)))
			assert.same({ 0.3, 1 }, { static:Traffic(cell(2, 1)), static:Traffic(cell(2, 3)) })
		end)

		it("keeps the weight of a passage in a cell that was ours then, when the cell is lost", function()
			map({ "........" })
			territory[cell(1, 1)], territory[cell(4, 1)] = "ours", "ours"
			seen(1, 1)
			seen(4, 1)
			static:Update()
			territory[cell(4, 1)] = nil
			turn()
			seen(4, 1) -- 3 cells from our territory now
			static:Update()
			local after = 1 - 3 * world.grid.gridSize / diagonal()
			assert.equal(200, static:TrafficMetal(cell(4, 1)))
			assert.same({ 1, tenths(1 / (1 + after)) }, { static:Traffic(cell(4, 1)), static:Traffic(cell(1, 1)) })
		end)

		it("forgets the cell of an enemy gone from EnemyAM, and counts it again when it is back", function()
			map({ "........" })
			local ENEMY = seen(3, 1)
			static:Update()
			gone(ENEMY)
			static:Update()
			assert.is_nil(next(static.PASSED))
			local enemyam = world.ally.enemyam
			enemyam.LIST[1], enemyam.ENEMIES[ENEMY.id] = ENEMY, ENEMY
			static:Update()
			assert.equal(200, static:TrafficMetal(cell(3, 1)))
		end)

		it("halves total and most in a half-life, and drops the cells under half a tenth of the most", function()
			map({ "........" })
			seen(2, 1)
			seen(5, 1, { metalCost = 1500, maxRange = 300, isImmobile = false })
			static:Update()
			assert.same({ 1600, 1500, 2 }, { static.total, static.most, #static.HOT })
			world.frame = HALF_LIFE
			static:Update()
			assert.same({ 800, 750, 750, 2 }, { static.total, static.most, static.mostAlone, #static.HOT })
			seen(6, 1, { metalCost = 30000, maxRange = 300, isImmobile = false })
			static:Update()
			assert.same({ 0, 3 }, { static:Traffic(cell(2, 1)), #static.HOT }) -- 50 of 30000
			world.frame = HALF_LIFE + 1 -- out at the next decay, and 5 too: 750 of 30000
			static:Update()
			assert.same({ 0, 0, 1 }, { static:TrafficMetal(cell(2, 1)), static:TrafficMetal(cell(5, 1)), #static.HOT })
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

		it("is read as the share of the busiest cell, in tenths, 0 under 0.05", function()
			map({ "........" })
			local BIG = { metalCost = 120000, maxRange = 300, isImmobile = false }
			assert.equal(0, static:Traffic(cell(3, 1))) -- no traffic at all
			seen(3, 1, BIG)
			static:Update()
			static:Update()
			assert.equal(120000, static:TrafficMetal(cell(3, 1))) -- one passage; no territory: no weight
			assert.equal(1, static:Traffic(cell(3, 1)))
			local most = static.most
			static:addTraffic(cell(5, 1), 0.34 * most, 1) -- 0.34: 0.3
			static:addTraffic(cell(6, 1), 0.36 * most, 1) -- 0.36: 0.4
			static:addTraffic(cell(7, 1), 0.049 * most, 1) -- under 0.05: none
			static:addTraffic(cell(8, 1), 0.051 * most, 1) -- 0.1
			assert.same({ 0.3, 0.4, 0, 0.1 }, {
				static:Traffic(cell(5, 1)),
				static:Traffic(cell(6, 1)),
				static:Traffic(cell(7, 1)),
				static:Traffic(cell(8, 1)),
			})
			static:addTraffic(cell(5, 1), 2 * most, 1) -- the busiest now: 2.34, and 1 / 2.34 is 0.4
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
			static:addTraffic(cell(3, 1), 100, 1)
			static:Update()
			static:addTraffic(cell(10, 1), 20, 1)
			static:Update()
			assert.same({ cell(3, 1) }, static:Entries())
			static:addTraffic(cell(10, 1), 1, 1)
			static:Update()
			assert.same({ cell(3, 1), cell(10, 1) }, static:Entries())
			static:addTraffic(cell(15, 1), 4, 1)
			static:Update()
			assert.same({ cell(3, 1), cell(10, 1) }, static:Entries())
			turn() -- chosen again, but 4 of 100 is under 0.05: no entry
			assert.same({ cell(3, 1), cell(10, 1) }, static:Entries())
			static:addTraffic(cell(15, 1), 2, 1)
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

	-- order 54: the paths that enter no cell covered out of the bases
	describe("the free paths", function()
		-- two roads from the entry at 1, 1 to our base at 16, 2: the north one the shorter
		local ROADS = { "................", ".##############.", "................" }
		local RANGE = 300 -- a tower covers its cell and the four next to it

		local function roads()
			map(ROADS)
			world.starts[OURS] = position(16, 2)
			seen(1, 1)
		end

		local function tower(team, X, Z, finished)
			local POS = position(X, Z)
			towers[team] = towers[team] or {}
			local CARD = { x = POS.x, z = POS.z, UNIT = { RANGE = { G = RANGE } }, finished = finished }
			towers[team][#towers[team] + 1] = CARD
			return CARD
		end

		local function armed() -- a def ID with a range on the ground of RANGE
			for defID, UNIT in ipairs(world.DEFS) do
				if UNIT.RANGE.G == RANGE then
					return defID
				end
			end
		end

		it("go beside a lone tower by the shortest free road; none when all the roads are covered", function()
			roads()
			static:Update()
			local CELLS = static:FreePath(cell(16, 2))
			assert.same({ cell(1, 1), cell(16, 2) }, { CELLS[1], CELLS[#CELLS] })
			assert.is_true(has(CELLS, cell(8, 1))) -- the shorter
			tower(OURS, 6, 1, true)
			static:Update()
			CELLS = static:FreePath(cell(16, 2))
			assert.is_true(has(CELLS, cell(8, 3)))
			assert.is_false(has(CELLS, cell(6, 1)) or has(CELLS, cell(5, 1)) or has(CELLS, cell(7, 1)))
			local _, CHEAPEST = static:Breach(cell(16, 2)) -- the cover of CoverAM alone: the north one
			assert.is_true(has(CHEAPEST, cell(8, 1)))
			tower(2, 6, 3, true) -- of an ally
			static:Update()
			assert.is_nil(static:FreePath(cell(16, 2)))
			assert.is_nil(static:FreeNext(cell(1, 1)))
			assert.equal(-1, static:FreeNext(cell(16, 2)))
			assert.equal(cell(16, 2), static:FreeNext(cell(15, 1)) or static:FreeNext(cell(15, 2)))
		end)

		it("leave the towers under way and promised closed, and the cells of the bases open", function()
			roads()
			tower(OURS, 6, 1, false)
			world.ally.AIs[1].builderstm = { LIST = { { job = "defence", defID = armed(), x = 1408, z = 640 } } } -- 6, 3
			static:Update()
			assert.is_nil(static:FreePath(cell(16, 2)))
			world.ally.AIs[1].builderstm.LIST[1].buildingID = 900 -- started: its card comes with AlliesAM
			static:Update()
			assert.is_true(has(static:FreePath(cell(16, 2)), cell(8, 3)))
			towers[OURS] = {}
			tower(OURS, 14, 1, true) -- in the base: within BASE_REACH of the start
			tower(OURS, 14, 3, true)
			static:Update()
			assert.is_true(has(static:FreePath(cell(16, 2)), cell(8, 1)))
			assert.is_true(static:InBases(position(14, 1).x, position(14, 1).z))
			assert.is_false(static:InBases(position(6, 1).x, position(6, 1).z))
		end)

		it("are made again only when the closed cells, the entries or the targets change", function()
			roads()
			static:Update()
			static:Update()
			assert.equal(1, static.freeSearches)
			tower(OURS, 6, 1, true)
			static:Update()
			static:Update()
			assert.equal(2, static.freeSearches)
			cover(9, 1, 300) -- CoverAM alone: the paths, not the free ones
			static:Update()
			assert.same({ 2, 2 }, { static.freeSearches, static.dijkstras })
			seen(16, 3)
			seen(16, 3) -- another entry
			turn()
			assert.equal(3, static.freeSearches)
		end)
	end)

	-- order 57: the home and where it is closed. A field of 12 by 5 cells, the enemy start at 1, 3, our half from X 7
	describe("the home", function()
		local FIELD = { "............", "............", "............", "............", "............" }
		local RANGE = 256 -- a tower covers its cell and the four next to it

		local function field()
			map(FIELD)
			world.ally.enemyam.STARTS, world.ally.enemyam.DEAD = { [ENEMY] = position(1, 3) }, {}
			local AREA = {}
			for i = 1, world.grid.gridArea do
				AREA[i] = world.grid:IndexToGrid(i) >= 7 or nil
			end
			world.ally.AIs[1].builderstm = { teamId = OURS, LIST = {}, FRONT_NANOS = {} }
			world.ally.AIs[1].buildingstm = {
				AREA = AREA,
				Passed = function()
					return nil
				end,
			}
		end

		local function building(kind, X, Z, unitID)
			local POS = position(X, Z)
			homes[OURS] = homes[OURS] or {}
			homes[OURS][kind] = homes[OURS][kind] or {}
			table.insert(homes[OURS][kind], { id = unitID or 500, x = POS.x, z = POS.z })
		end

		local function tower(X, Z, range)
			local POS = position(X, Z)
			towers[OURS] = towers[OURS] or {}
			table.insert(towers[OURS], { x = POS.x, z = POS.z, UNIT = { RANGE = { G = range or RANGE } } })
		end

		local function hole() -- the cells of the hole, by index
			local LIST, count = static:Hole()
			local CELLS = {}
			for n = 1, count do
				CELLS[n] = LIST[n]
			end
			table.sort(CELLS)
			return CELLS
		end

		local function column(X, first, last)
			local CELLS = {}
			for Z = first, last do
				CELLS[#CELLS + 1] = cell(X, Z)
			end
			table.sort(CELLS)
			return CELLS
		end

		it(
			"is the cells of the economic buildings and the 8 around; the hole the smallest cut closest to it",
			function()
				field()
				building("solar", 11, 3)
				building("mex", 8, 1) -- an extractor is not home
				static:Update()
				assert.is_true(static:InHome(cell(10, 2)) and static:InHome(cell(12, 4)))
				assert.is_false(static:InHome(cell(9, 3)) or static:InHome(cell(8, 1)))
				assert.is_true(static:HomeOpen())
				assert.same(column(9, 1, 5), hole())
				assert.same({ 1, 1 }, { static.entrances, static:Entrance(cell(9, 3)) })
				assert.is_true(static:Reached(cell(8, 1))) -- the light of a spot: red
			end
		)

		it("is closed by a tower near it, in the old base too; then the cells behind are not reached", function()
			field()
			building("solar", 11, 3)
			tower(8, 3, 600) -- the whole column 8 and more
			static:Update()
			assert.is_false(static:HomeOpen())
			assert.same({}, hole())
			assert.is_false(static:Reached(cell(12, 1)))
			assert.is_true(static:Reached(cell(2, 1)))
		end)

		it("grows with a new economic building, and opens again; a nano turret of the front does not count", function()
			field()
			building("solar", 11, 3)
			tower(8, 3, 600)
			static:Update()
			building("nano", 4, 3, 501)
			world.ally.AIs[1].builderstm.FRONT_NANOS[501] = true
			static:Update()
			assert.is_false(static:HomeOpen() or static:InHome(cell(4, 3)))
			building("mstor", 12, 5) -- no
			building("converter", 6, 1) -- out of our area: no
			static:Update()
			assert.is_false(static:HomeOpen() or static:InHome(cell(6, 1)))
			world.ally.AIs[1].buildingstm.AREA[cell(6, 1)] = true
			building("estor", 6, 1, 502)
			static:Update()
			assert.is_true(static:InHome(cell(6, 1)) and static.homeOpen) -- reached: open
			assert.is_false(static.homeCut) -- from X 4 nothing may be cut
		end)

		it("is not closed by a tower inside it: the cells of the home are never closed", function()
			field()
			building("solar", 11, 3)
			tower(11, 3, 300)
			static:Update()
			assert.is_true(static:HomeOpen())
			assert.same(column(9, 1, 5), hole())
		end)

		it("has a hole smaller by the cells of it a tower covers", function()
			field()
			building("solar", 11, 3)
			static:Update()
			tower(9, 3) -- covers 9, 2 to 9, 4 of the hole, and 8, 3 and 10, 3
			static:Update()
			assert.same({ cell(9, 1), cell(9, 5) }, hole())
			assert.equal(2, static.entrances)
		end)

		it("comes from the mirror of our start when the enemy is dead", function()
			field()
			building("solar", 11, 3)
			world.ally.alliesam.STARTS[OURS] = position(11, 3)
			world.ally.enemyam.DEAD[ENEMY] = true
			static:Update()
			assert.same({ cell(2, 3) }, static.HOME_FROM)
			assert.is_true(static:HomeOpen())
		end)

		it("with no finite cut is taken as closed, and written", function()
			field()
			building("solar", 11, 3)
			world.ally.AIs[1].buildingstm.AREA = { [cell(11, 3)] = true } -- the home alone: nothing may be cut
			world.env.DebugGM.BLACKBOX = true
			static:Update()
			assert.is_true(static.homeOpen)
			assert.is_false(static:HomeOpen())
			assert.is_false(static.homeCut)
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
