---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- fronts_am.lua (order 149, 5, pandaro): how many fronts a map has, and what the two sides have on each; the black box alone.
-- The maps are drawn by cells of 256 elmos: "." land, "~" deep water, "#" where nobody goes, "^" a slope for bots alone; "a"
-- and "b" are land with our base and theirs, so the middle line goes from north to south
local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local PASSES = { bot = { ["."] = true, ["^"] = true }, veh = { ["."] = true }, shp = { ["~"] = true } }

describe("SGO FrontsAM", function()
	local world, ally, fronts ---@type table, table, table

	-- the class of a mtype as MapGM makes it, with one part for each cell where it passes
	local function classOf(grid, GROUND, mtype)
		local CLASS = { nodes = 0, CELL = {}, COMP = {}, NEAR = {} }
		local PART = {} ---@type table<integer, integer>
		for i = 1, grid.gridArea do
			if PASSES[mtype][GROUND[i]] then
				CLASS.nodes = CLASS.nodes + 1
				CLASS.CELL[CLASS.nodes], PART[i] = i, CLASS.nodes
			end
		end
		local function passes(X, Z)
			return PART[grid:GridToIndex(X, Z)] ~= nil
		end
		for part = 1, CLASS.nodes do
			local X, Z = grid:IndexToGrid(CLASS.CELL[part])
			CLASS.NEAR[part] = {}
			for _, j in ipairs(grid.NEIGHBOURS[CLASS.CELL[part]]) do
				local nextX, nextZ = grid:IndexToGrid(j)
				if PART[j] and (X == nextX or Z == nextZ or passes(X, nextZ) or passes(nextX, Z)) then
					table.insert(CLASS.NEAR[part], PART[j])
				end
			end
		end
		local count = 0
		for part = 1, CLASS.nodes do
			local QUEUE = not CLASS.COMP[part] and { part } or {}
			count = count + #QUEUE
			for _, node in ipairs(QUEUE) do
				CLASS.COMP[node] = CLASS.COMP[node] or count
				for _, near in ipairs(CLASS.NEAR[node]) do
					if not CLASS.COMP[near] then
						CLASS.COMP[near], QUEUE[#QUEUE + 1] = count, near
					end
				end
			end
		end
		return CLASS, PART
	end

	local function map(ROWS, METALS)
		local pathgm
		pathgm, world = SgoAlly.new("path_gm", "PathGM", #ROWS[1], #ROWS)
		assert.is_table(pathgm)
		ally = world.ally
		local grid, GROUND, BASES = world.grid, {}, {}
		for Z, row in ipairs(ROWS) do
			for X = 1, #row do
				local char, i = row:sub(X, X), grid:GridToIndex(X, Z)
				if char == "a" or char == "b" then
					BASES[char] = grid.CELLS[i].POS
					char = "."
				end
				GROUND[i] = char
			end
		end
		local mapgm, PARTS = { CLASSES = {}, METALS = METALS or {} }, {}
		for mtype in pairs(PASSES) do
			mapgm.CLASSES[mtype], PARTS[mtype] = classOf(grid, GROUND, mtype)
		end
		function mapgm:PartAt(mtype, x, z)
			return PARTS[mtype][grid:RawPosToIndex(x, z) or 0] or 0
		end
		function mapgm:ComponentAt(mtype, x, z)
			return self.CLASSES[mtype] and self.CLASSES[mtype].COMP[self:PartAt(mtype, x, z)] or 0
		end
		function mapgm:Swims(mtype)
			return mtype == "shp"
		end
		ally.mapgm = mapgm
		pathgm:Init() -- as many nodes as the parts
		local function side(POS)
			return {
				STARTS = { POS },
				DEAD = {},
				ALL = {},
				LIST = {},
				MEMORY = {},
				Base = function()
					return POS.x, POS.z
				end,
				MiddleBase = function()
					return POS.x, POS.z
				end,
			}
		end
		ally.alliesam, ally.enemyam = side(BASES.a), side(BASES.b)
		ally.controlam.EnemyWay = function()
			local dx, dz = BASES.b.x - BASES.a.x, BASES.b.z - BASES.a.z
			local length = math.sqrt(dx * dx + dz * dz)
			return dx / length, dz / length, BASES.b.x, BASES.b.z, true, length
		end
		local clock = 0
		world.env.Spring.GetTimerMicros = function()
			clock = clock + 1
			return clock
		end
		world.env.Spring.DiffTimers = function(to, from)
			return to - from
		end
		world.env.Game.squareSize = 8
		fronts = SgoAlly.add(world, "fronts_am", "FrontsAM")
		return fronts:Fronts(1, 57)
	end

	local function kinds(FRONTS)
		local OUT = {}
		for n, FRONT in ipairs(FRONTS) do
			OUT[n] = FRONT.kind
		end
		return table.concat(OUT, " ")
	end

	it("water, land, water: three", function()
		local FRONTS = map({
			"~~~~~~~~~~~",
			"~~~~~~~~~~~",
			"...........",
			".a.......b.",
			"...........",
			"~~~~~~~~~~~",
			"~~~~~~~~~~~",
		})
		assert.equal("land sea sea", kinds(FRONTS))
		assert.same({ 768, 512, 512 }, { FRONTS[1].width, FRONTS[2].width, FRONTS[3].width })
		assert.same({ 1, 0, 0 }, { FRONTS[1].vehicles, FRONTS[2].vehicles, FRONTS[3].vehicles })
		assert.equal(4 * 256, FRONTS[1].home) -- from the middle column, 6, to the base, 2
		assert.equal(math.huge, FRONTS[2].road)
		assert.same({ 33, 22, 22 }, { FRONTS[1].cells, FRONTS[2].cells, FRONTS[3].cells })
	end)

	it("open, with a rock in the middle: one, of two stretches", function()
		local FRONTS = map({
			"...............",
			".......#.......",
			".a.....#.....b.",
			".......#.......",
			"...............",
		})
		assert.equal("land", kinds(FRONTS))
		assert.equal(2, FRONTS[1].stretches)
		assert.equal(2 * 256, FRONTS[1].width)
		assert.equal(math.huge, FRONTS[1].road)
	end)

	local CORRIDORS = {
		"...............",
		"..###########..",
		"..###########..",
		".a###########b.",
		"..###########..",
		"..###########..",
		"...............",
	}

	it("two corridors that join in the bases alone: two", function()
		local FRONTS = map(CORRIDORS)
		assert.equal("land land", kinds(FRONTS))
		assert.is_true(FRONTS[1].road > FRONTS[1].home)
		assert.equal(FRONTS[1].road, FRONTS[2].road)
		assert.same({ 1, 1 }, { FRONTS[1].stretches, FRONTS[2].stretches })
		-- each cell to the front with the shortest road
		assert.same({ 1, 2 }, { fronts:At("bot", 128, 128), fronts:At("bot", 128, 6 * 256 + 128) })
	end)

	it("the same with a pass between them, closer than home: one", function()
		local ROWS = { unpack(CORRIDORS) }
		for Z = 2, 6 do
			ROWS[Z] = ROWS[Z]:sub(1, 8) .. "." .. ROWS[Z]:sub(10) -- a column past the middle one, 8
		end
		assert.equal("land", kinds(map(ROWS)))
	end)

	it("a stretch where only we can get is none, and with the sea between the bases only the sea is", function()
		assert.equal(
			"land",
			kinds(map({
				"...........",
				".a.......b.",
				"...........",
				"###########",
				"...........", -- cut off from both
			}))
		)
		assert.equal(
			"sea",
			kinds(map({
				"....~~~....",
				".a..~~~..b.",
				"....~~~....",
			}))
		)
	end)

	it("vehicles that do not pass; the metal of every front, on the land or in the water; the lines", function()
		local FRONTS = map({
			"...........",
			".a...^...b.",
			"...........",
			"...~~~~~...", -- a pond on the line
		}, { { x = 128, z = 128 }, { x = 5 * 256 + 128, z = 384 }, { x = 4 * 256 + 128, z = 3 * 256 + 128 } })
		assert.equal("land sea", kinds(FRONTS)) -- the ships get from the pond to nowhere else
		assert.near(2 / 3, FRONTS[1].vehicles, 1e-6)
		assert.same({ 2, 1 }, { FRONTS[1].metals, FRONTS[2].metals })
		local LINES = world.echoes
		assert.equal(2, #LINES)
		local text = "[SGO bb] 57 1 front front=1 fronts=2 kind=land width=768 vehicles=0.67 metals=2 road=-1 home=1024"
			.. " stretches=1 "
		assert.equal(text, LINES[1]:sub(1, #text))
		assert.truthy(LINES[1]:find(" ms=1.0$"))
		fronts:Fronts(2, 114)
		assert.equal(2, #world.echoes) -- once
	end)

	it("no front: one line that says it", function()
		assert.equal("", kinds(map({ ".a.#.b.", "...#..." })))
		assert.truthy(world.echoes[1]:find(" front front=0 fronts=0 kind=none "))
	end)

	it("with no base of ours known it is not counted yet", function()
		map({ ".a...b." })
		fronts.FRONTS, world.echoes = nil, {}
		ally.controlam.EnemyWay = function() end
		assert.is_nil(fronts:Fronts(1, 57))
		assert.equal(0, #world.echoes)
	end)

	describe("what the two sides have there", function()
		local FRONTS ---@type table[]

		local function has(unitID, name, team, X, Z, finished)
			world:place(unitID, name, team, world.grid:GridToIndex(X, Z))
			local CARD = { id = unitID, team = team, UNIT = world.DEFS[world.ids[name]], finished = finished ~= false }
			table.insert(ally.alliesam.ALL, CARD)
		end

		before_each(function()
			local MEX = { x = 7 * 256 + 128, z = 384 }
			FRONTS = map({
				"~~~~~~~~~~~",
				"...........",
				".a.......b.",
				"~~~~~~~~~~~",
			}, { MEX })
			ally.ecoam = {
				SpotState = function(_, spot)
					return spot == MEX and "enemy" or "free"
				end,
			}
			has(1, "bot2", 1, 4, 2)
			has(2, "tank", 2, 4, 3)
			has(3, "tank", 1, 4, 3, false) -- under way
			has(4, "ship", 1, 4, 1)
			has(5, "fighter", 1, 4, 2)
			has(6, "armcom", 1, 4, 2)
			has(7, "armck", 1, 4, 2)
			has(8, "mex", 1, 2, 3)
			local SHIP = { id = 20, UNIT = world.DEFS[world.ids.ship] }
			ally.enemyam.LIST = { SHIP, { id = 21 } } -- a dot
			ally.enemyam.MEMORY = { [22] = { id = 22, UNIT = world.DEFS[world.ids.tank] }, [23] = SHIP }
			ally.enemyam.PlaceOf = function(_, id)
				if id == 20 then
					return 9 * 256 + 128, 3 * 256 + 128
				end
				return 9 * 256 + 128, 384
			end
		end)

		it("the armies but the planes and the commanders, and the extractors, once a minute", function()
			assert.equal("land sea sea", kinds(FRONTS))
			fronts:Look(1)
			local LAND, NORTH, SOUTH = FRONTS[1], FRONTS[2], FRONTS[3]
			assert.same({ 250, 350, 100 }, { LAND.army[1], LAND.allies, LAND.theirs })
			assert.same({ 1, 1, 1 }, { LAND.mexes[1], LAND.allyMexes, LAND.theirMexes })
			assert.same({ 600, 600, 0 }, { NORTH.army[1], NORTH.allies, NORTH.theirs })
			assert.same({ 0, 1200 }, { SOUTH.allies, SOUTH.theirs })
			ally.alliesam.ALL = {}
			fronts:Look(1)
			assert.equal(350, FRONTS[1].allies)
			fronts:Look(2)
			assert.equal(0, FRONTS[1].allies)
		end)

		it("the spots of our half that nobody of ours reaches, and who would (order 149 bis)", function()
			local mapgm = ally.mapgm
			-- of our half one on the land and one in the water north, 3 cells from the base; the third is theirs
			mapgm.METALS =
				{ { x = 3 * 256 + 128, z = 384 }, { x = 3 * 256 + 128, z = 128 }, { x = 7 * 256 + 128, z = 384 } }
			mapgm.ComponentsIn = function(_, mtype, i, OUT)
				local POS = world.grid.CELLS[i].POS
				OUT[1] = mapgm:ComponentAt(mtype, POS.x, POS.z)
				return OUT[1] > 0 and 1 or 0
			end
			ally.enemyam.STATICS = {
				[30] = { UNIT = world.DEFS[world.ids.mex], POS = { x = 9 * 256 + 128, z = 384 } },
			}
			table.remove(ally.alliesam.ALL, 4) -- the ship
			world.echoes = {}
			fronts:AreasLook(1, 4, 7200)
			assert.equal(0, #world.echoes)
			fronts:AreasLook(1, 5, 9000)
			fronts:AreasLook(2, 5, 9000) -- once for the alliance
			assert.equal(1, #world.echoes)
			local LINE = world.echoes[1]
			local text = " areas minute=5 spots=3 due=2 held=0 lack=2 bot=2:1:1:1.00 veh=2:1:1:1.00 "
			assert.truthy(LINE:find(text, 1, true), LINE)
			assert.truthy(
				LINE:find(" shp=1:1:1:0.00 army=bot:250,veh:100 stuck=bot:0,veh:0 lackout=1 best=shp bestlack=1$"),
				LINE
			)
		end)
	end)
end)
