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
	local lanes ---@type table<integer, table<integer, integer?>> team -> cell -> its LaneCode, 1 if none
	local towers ---@type table<integer, table[]> team -> the cards of its towers in AlliesAM (x, z, UNIT, finished)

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
		lanes = { [OURS] = {}, [2] = {} }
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
			LaneCode = function(_, team, i)
				return lanes[team][i] or 1
			end,
		}
		ally.alliesam = {
			COVER = { G = world.grid:NewDense() },
			coverVersion = 0,
			TEAMS = { OURS, 2 },
			STARTS = {},
			DEAD = {},
			LAB_LIST = {}, -- the cards of the labs: team, INDEX, finished
			PROMISE_OF = {}, -- builder unit ID -> its promise
			List = function(_, team)
				return towers[team] or {}
			end,
		}
		ally.damageam = {
			DAMAGE = world.grid:NewLayer(function(CELL)
				CELL.G, CELL.A, CELL.S = 0, 0, 0
			end),
		}
		ally.enemyam = { LIST = {}, ENEMIES = {}, ENEMY_TEAMS = { [ENEMY] = true }, DEAD = {} }
		ally.ecoam = {
			TEAM_LIST = {},
			StartOf = function(_, teamId)
				local POS = world.starts[teamId]
				return POS and world.grid:PosToIndex(POS)
			end,
			TEAMS = { [OURS] = true }, -- team 2 is not of SGO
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
		world.env.VFS.Include("luarules/gadgets/ai/SGO/allies_am.lua")
		for _, name in ipairs({ "TeamCovers", "Planned", "Covered" }) do -- the real ones, on towers and PROMISE_OF
			ally.alliesam[name] = world.env.AlliesAM[name]
		end
		ally.alliesam.ai = ally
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
		world.ally.alliesam.COVER.G:Set(cell(X, Z), metal)
		world.ally.alliesam.coverVersion = world.ally.alliesam.coverVersion + 1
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
			world.ally.enemyam.DEAD[ENEMY] = true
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

		it("are not in the zone of a lab of a team of SGO, built or under way, as long as the lab is there", function()
			map({ "............" })
			for X = 1, 12 do
				zones[cell(X, 1)] = X <= 6 and 1 or 2
			end
			local LABS = world.ally.alliesam.LAB_LIST
			seen(5, 1)
			seen(9, 1)
			seen(9, 1)
			LABS[1] = { team = OURS, INDEX = cell(2, 1), finished = false }
			static:Update()
			assert.same({ { kind = "eco", INDEX = cell(2, 1) } }, static.TARGETS)
			assert.same({ cell(9, 1) }, static:Entries())
			LABS[1].finished = true
			LABS[2] = { team = OURS, INDEX = cell(11, 1), finished = true }
			static:Update()
			assert.same({ { kind = "eco", INDEX = cell(2, 1) }, { kind = "eco", INDEX = cell(11, 1) } }, static.TARGETS)
			assert.same({}, static:Entries())
			LABS[2] = nil -- dead
			static:Update()
			assert.same({ { kind = "eco", INDEX = cell(2, 1) } }, static.TARGETS)
			assert.same({ cell(9, 1) }, static:Entries())
			LABS[1] = nil
			static:Update()
			assert.same({}, static.TARGETS)
			assert.same({ cell(5, 1), cell(9, 1) }, static:Entries())
		end)

		it("do not mind the lab of a team that is not of SGO, nor one with no place", function()
			map({ "............" })
			local LABS = world.ally.alliesam.LAB_LIST
			LABS[1] = { team = 2, INDEX = cell(2, 1), finished = true }
			LABS[2] = { team = OURS, finished = false }
			static:Update()
			assert.same({}, static.TARGETS)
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
			local _, CHEAPEST = static:Breach(cell(16, 2)) -- the cover of AlliesAM alone: the north one
			assert.is_true(has(CHEAPEST, cell(8, 1)))
			tower(2, 6, 3, true) -- of an ally
			static:Update()
			assert.is_nil(static:FreePath(cell(16, 2)))
		end)

		it("leave the towers under way and promised closed, and the cells of the bases open", function()
			roads()
			tower(OURS, 6, 1, false)
			local PROMISES = world.ally.alliesam.PROMISE_OF
			PROMISES[50] = { tower = armed(), x = 1408, z = 640 } -- 6, 3
			static:Update()
			assert.is_nil(static:FreePath(cell(16, 2)))
			local promised = PROMISES[50]
			PROMISES[50] = nil -- started: its card comes with AlliesAM
			static:Update()
			assert.is_true(has(static:FreePath(cell(16, 2)), cell(8, 3)))
			PROMISES[50] = promised
			static:Update()
			assert.is_nil(static:FreePath(cell(16, 2)))
			PROMISES[50] = { x = 1408, z = 640 } -- not a tower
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
			cover(9, 1, 300) -- AlliesAM alone: the paths, not the free ones
			static:Update()
			assert.same({ 2, 2 }, { static.freeSearches, static.dijkstras })
			seen(16, 3)
			seen(16, 3) -- another entry
			turn()
			assert.equal(3, static.freeSearches)
		end)
	end)

	-- what is open in the lane of a team (static_open.lua)
	describe("the open breach", function()
		-- a row, the entry at 1, the base of the team 1 at 16: out of the base the cells to 10
		local X_BASE = 11
		local PROMISED = 1408 -- elmos: the middle of the cell 6

		before_each(function()
			map({ "................" })
			world.starts[OURS] = position(16, 1)
			seen(1, 1)
			static:Update()
		end)

		local function lane(team, from, to) -- the lane of the team: only these cells
			for X = 1, 16 do
				lanes[team][cell(X, 1)] = X >= from and X <= to and 1 or 0
			end
		end

		it("the free path out of the bases, only in the lane of the team; two teams, two answers", function()
			assert.is_true(static:InBases(position(X_BASE, 1).x, 128))
			assert.is_false(static:InBases(position(X_BASE - 1, 1).x, 128))
			local OPEN = static:OpenBreach(OURS)
			assert.same({ X_BASE - 1, 1, true }, { OPEN.count, OPEN.paths, OPEN.free })
			lane(OURS, 3, 5)
			lane(2, 9, 16)
			OPEN = static:OpenBreach(OURS)
			local ALLY = static:OpenBreach(2)
			assert.same({ 3, position(3, 1).x, position(5, 1).x }, { OPEN.count, OPEN.X[1], OPEN.X[3] })
			assert.same({ 2, position(9, 1).x, position(10, 1).x }, { ALLY.count, ALLY.X[1], ALLY.X[2] })
			assert.equal(128, OPEN.Z[1])
			assert.is_true(OPEN == static:OpenBreach(OURS)) -- the same table at every call
			assert.is_false(OPEN == ALLY)
			lane(2, 12, 16) -- in the base alone
			ALLY = static:OpenBreach(2)
			assert.same({ 0, 0, true }, { ALLY.count, ALLY.paths, ALLY.free })
		end)

		it("a path with a cell of the lane covered now is closed, the others not; a cell of two paths once", function()
			local turret ---@type integer
			for defID, UNIT in ipairs(world.DEFS) do
				turret = UNIT.RANGE.G == 300 and defID or turret
			end
			static.TARGETS[2] = { kind = "base", INDEX = cell(8, 1) } -- of an ally: the same first cells
			static.TARGETS[3] = { kind = "group", INDEX = cell(4, 1) }
			static.FREE[cell(8, 1)] = { cell(1, 1), cell(2, 1), cell(3, 1) }
			static.FREE[cell(4, 1)] = { cell(4, 1) }
			local OPEN = static:OpenBreach(OURS)
			assert.same({ X_BASE - 1, 1 }, { OPEN.count, OPEN.paths }) -- the second has no cell of its own
			local PROMISES = world.ally.alliesam.PROMISE_OF
			PROMISES[50] = { team = 2, tower = turret, defID = turret, x = PROMISED, z = 128 }
			assert.equal(X_BASE - 1, static:OpenBreach(OURS).count) -- of the other AI: it does not count here
			PROMISES[50].team = OURS
			OPEN = static:OpenBreach(OURS)
			assert.same({ 3, 1, true }, { OPEN.count, OPEN.paths, OPEN.free }) -- the path of the ally only
			assert.same({ position(3, 1).x, 1 }, { OPEN.X[3], OPEN.PATH[3] })
			lanes[OURS][cell(5, 1)], lanes[OURS][cell(6, 1)], lanes[OURS][cell(7, 1)] = 0, 0, 0
			assert.equal(X_BASE - 4, static:OpenBreach(OURS).count) -- covered out of the lane alone: open
			PROMISES[50] = nil
			towers[2] = { { x = position(2, 1).x, z = 128, UNIT = world.DEFS[turret], finished = false } } -- of an ally
			OPEN = static:OpenBreach(OURS)
			assert.same({ 0, 0, true }, { OPEN.count, OPEN.paths, OPEN.free })
		end)

		it("no free path: none, and free is false", function()
			towers[2] = { { x = PROMISED, z = 128, UNIT = { RANGE = { G = 300 } }, finished = true } }
			static:Update()
			local OPEN = static:OpenBreach(OURS)
			assert.same({ 0, 0, false }, { OPEN.count, OPEN.paths, OPEN.free })
		end)
	end)

	describe("the open chokes", function()
		local CHOKES ---@type table[] of ZonesGM

		before_each(function()
			map({ "............", "............", "............" })
			world.ally.enemyam.STARTS = { [ENEMY] = position(1, 2) }
			CHOKES = {}
			local zonesgm = world.ally.zonesgm
			zonesgm.Chokes = function()
				return CHOKES
			end
			zonesgm.Zone = function(_, id)
				return { kind = id == 9 and "water" or "land" }
			end
			static:Update()
		end)

		local function neck(X, Z, width, zone)
			local POS = position(X, Z)
			CHOKES[#CHOKES + 1] = { x = POS.x, z = POS.z, width = width, a = zone or 1 }
		end

		it("the ones of the land with their neck in the lane of the team, 1 wide at least", function()
			neck(3, 2, 400)
			neck(5, 2, 0)
			neck(7, 2, 300, 9) -- of the water
			lanes[2][cell(3, 2)] = 0
			local OPEN, ALLY = static:OpenChokes(OURS), static:OpenChokes(2)
			assert.same({ 2, 2, { 400, 1 } }, { OPEN.count, OPEN.inLane, OPEN.W })
			assert.same({ position(3, 2).x, position(3, 2).z }, { OPEN.X[1], OPEN.Z[1] })
			assert.same({ 1, 1, position(5, 2).x }, { ALLY.count, ALLY.inLane, ALLY.X[1] })
			assert.is_true(OPEN == static:OpenChokes(OURS)) -- the same table at every call
			CHOKES[1].x = -1000 -- out of the map
			assert.same({ 1, 1 }, { static:OpenChokes(OURS).count, OPEN.inLane })
		end)

		it("not the ones covered nor the ones that the enemy does not reach: of the lane, not open", function()
			neck(3, 2, 400)
			neck(12, 2, 400)
			local POS = position(8, 2)
			towers[2] = { { x = POS.x, z = POS.z, UNIT = { RANGE = { G = 600 } }, finished = true } } -- closes the map
			static:Update()
			local OPEN = static:OpenChokes(OURS)
			assert.same({ 1, 2, position(3, 2).x }, { OPEN.count, OPEN.inLane, OPEN.X[1] })
			towers[2][2] = { x = OPEN.X[1], z = OPEN.Z[1], UNIT = { RANGE = { G = 300 } } } -- under way, of an ally
			OPEN = static:OpenChokes(OURS)
			assert.same({ 0, 2 }, { OPEN.count, OPEN.inLane })
		end)

		it("none without ZonesGM", function()
			world.ally.zonesgm = nil
			local OPEN = static:OpenChokes(OURS)
			assert.same({ 0, 0 }, { OPEN.count, OPEN.inLane })
		end)
	end)

	describe("the exposed extractors", function()
		local ROWS = { "............", "............", "............", "............", "............" }
		local LLT = { RANGE = { G = 430 } } -- a light tower
		local NEAR = 169 -- of who asks: its range less the one of a raider
		local mexes, geos ---@type table[], table[] the cards of the team

		-- on ROWS, the enemy start at 1, 3; FootPart the farther from our side, the more: 1 at X 1
		local function field(rows)
			map(rows or ROWS)
			world.ally.enemyam.STARTS = { [ENEMY] = position(1, 3) }
			mexes, geos = {}, {}
			local alliesam = world.ally.alliesam
			alliesam.List = function(_, team, key)
				if key == "turret" then
					return towers[team] or {}
				end
				return team == OURS and (key == "mex" and mexes or key == "geo" and geos) or {}
			end
			alliesam.TowerDistance = world.env.AlliesAM.TowerDistance
			world.ally.controlam.FootPart = function(_, i)
				return 1 / world.grid:IndexToGrid(i)
			end
			static:Update()
		end

		local function mex(X, Z, LIST) -- a finished one, its card
			local POS = position(X, Z)
			local CARD = { id = 100 + X, x = POS.x, z = POS.z, finished = true }
			LIST = LIST or mexes
			LIST[#LIST + 1] = CARD
			return CARD
		end

		local function tower(CARD, distance, team) -- beside the building of CARD
			team = team or OURS
			towers[team] = towers[team] or {}
			table.insert(towers[team], { x = CARD.x + distance, z = CARD.z, UNIT = LLT, finished = true })
			return towers[team][#towers[team]]
		end

		local function exposed() -- the X of the cells, in order
			local OPEN, OUT = static:Exposed(OURS, NEAR), {}
			for n = 1, OPEN.count do
				OUT[n] = world.grid:IndexToGrid(world.grid:RawPosToIndex(OPEN.X[n], OPEN.Z[n]))
			end
			return OUT
		end

		it("the finished ones, geothermals too, the most toward the enemy first", function()
			field()
			mex(8, 3)
			mex(4, 2)
			mex(10, 3)
			mex(6, 3, geos)
			mex(3, 3).finished = false
			assert.same({ 4, 6, 8, 10 }, exposed())
			local OPEN = static:Exposed(OURS, NEAR)
			assert.same({ position(4, 2).x, position(4, 2).z, 1 / 4 }, { OPEN.X[1], OPEN.Z[1], OPEN.PART[1] })
			assert.same({ 104, 106, 108, 110 }, OPEN.ID)
			assert.is_true(OPEN == static:Exposed(OURS, NEAR)) -- the same table at every call
			assert.equal(0, static:Exposed(2, NEAR).count)
		end)

		it("a tower within the elmos asked saves it, one farther does not, though its range covers it", function()
			field()
			local CARD = mex(8, 3)
			local TOWER = tower(CARD, NEAR + 1)
			assert.is_true(world.ally.alliesam:Covered(OURS, "G", CARD.x, CARD.z, true))
			assert.same({ 8 }, exposed())
			TOWER.x = CARD.x + NEAR
			assert.same({}, exposed())
			TOWER.UNIT = { RANGE = { G = 0 } } -- of the air alone
			assert.same({ 8 }, exposed())
			tower(CARD, 100, 2) -- of an ally
			assert.same({}, exposed())
		end)

		it("a tower begun or promised is enough while it is there; gone, the extractor is exposed again", function()
			field()
			local CARD = mex(8, 3)
			tower(CARD, 100).finished = false
			assert.same({}, exposed())
			towers[OURS] = nil -- begun and left, dead
			assert.same({ 8 }, exposed())
			local turret ---@type integer
			for defID, UNIT in ipairs(world.DEFS) do
				turret = UNIT.RANGE.G == 300 and defID or turret
			end
			world.ally.alliesam.PROMISE_OF[50] = { team = 2, tower = turret, x = CARD.x, z = CARD.z }
			assert.same({}, exposed())
			world.ally.alliesam.PROMISE_OF[50] = nil
			assert.same({ 8 }, exposed())
		end)

		it("behind a tower that closes the map too, not where no bot of the enemy walks", function()
			field()
			mex(12, 3)
			local POS = position(8, 3)
			towers[2] = { { x = POS.x, z = POS.z, UNIT = { RANGE = { G = 600 } }, finished = true } } -- closes the map
			static:Update()
			assert.is_false(static:Reached(cell(12, 3)))
			assert.same({ 12 }, exposed())
			field({ "......#.....", "......#.....", "......#.....", "......#.....", "......#....." })
			local NETWORKS = world.ally.controlam.GROUNDS.bot.NETWORKS
			for X = 8, 12 do -- the other side is a network of its own
				for Z = 1, 5 do
					NETWORKS:Set(cell(X, Z), 2)
				end
			end
			mex(12, 3)
			mex(4, 3)
			mex(7, 3) -- on a cell of no network: as the closest one
			assert.same({ 4 }, exposed())
			world.ally.controlam.NearNetwork = function(_, GROUND, i)
				return GROUND.NETWORKS:Get(i) > 0 and i or cell(6, 3)
			end
			assert.same({ 4, 7 }, exposed())
		end)

		it("none while the ground is not ready", function()
			field()
			mex(8, 3)
			world.ally.controlam.GROUNDS.bot.ready = false
			assert.same({}, exposed())
			world.ally.controlam.GROUNDS.bot = nil
			assert.same({}, exposed())
		end)
	end)

	-- order 57: the home and where it is closed. A field of 12 by 5 cells, the enemy start at 1, 3, our half from X 7
	describe("the reached cells", function() -- order 57-bis: without the home
		local FIELD = { "............", "............", "............", "............", "............" }

		local function field()
			map(FIELD)
			world.ally.enemyam.STARTS, world.ally.enemyam.DEAD = { [ENEMY] = position(1, 3) }, {}
		end

		local function tower(X, Z, range)
			local POS = position(X, Z)
			towers[OURS] = towers[OURS] or {}
			table.insert(towers[OURS], { x = POS.x, z = POS.z, UNIT = { RANGE = { G = range } } })
		end

		it("are all with no tower: the light of a spot is red", function()
			field()
			static:Update()
			assert.is_true(static:Reached(cell(8, 1)) and static:Reached(cell(12, 5)))
		end)

		it("stop at a tower that closes the map, in the base too; the cells behind are not reached", function()
			field()
			world.ally.alliesam.STARTS[OURS] = position(11, 3)
			tower(8, 3, 600) -- the whole column 8 and more
			static:Update()
			assert.is_false(static:Reached(cell(12, 1)))
			assert.is_true(static:Reached(cell(2, 1)))
			tower(11, 3, 300) -- a tower in the base: its cells closed too
			static:Update()
			assert.is_true(static.SHUT:Get(cell(11, 3)) > 0)
		end)

		it("are made again when a tower comes", function()
			field()
			static:Update()
			tower(8, 3, 600)
			static:Update()
			assert.is_false(static:Reached(cell(12, 1)))
		end)

		it("stop at a tower promised, not once it is started, nor at another place promised", function()
			field()
			local POS, defID = position(8, 3), nil ---@type table, integer?
			for id, UNIT in ipairs(world.DEFS) do
				defID = UNIT.RANGE.G >= 600 and id or defID
			end
			local PROMISES = world.ally.alliesam.PROMISE_OF
			for _, other in ipairs({ false, { x = POS.x, z = POS.z } }) do
				PROMISES[50] = { tower = defID, x = POS.x, z = POS.z }
				static:Update()
				assert.is_false(static:Reached(cell(12, 1)))
				PROMISES[50] = other or nil
				static:Update()
				assert.is_true(static:Reached(cell(12, 1)))
			end
		end)

		it("come from the mirror of our start when the enemy is dead", function()
			field()
			world.ally.alliesam.STARTS[OURS] = position(11, 3)
			world.ally.enemyam.DEAD[ENEMY] = true
			static:Update()
			assert.same({ cell(2, 3) }, static.REACH_FROM)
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
			local WEAK = static.WEAK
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
