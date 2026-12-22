---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, ALLY = SgoAlly.ENEMY_TEAM, SgoAlly.ALLY
local OURS = 1 -- a team of the alliance
local ROUND = 20
local MTYPES = { "veh", "bot", "amp", "hov", "shp", "sub" }
local EXAMPLES = { veh = "tank", bot = "armck", amp = "amphibious", hov = "hover", shp = "ship", sub = "sub" }
local LAND, DEEP = SgoAlly.LAND, SgoAlly.DEEP
local LAYERS = { "G", "A", "S", "W" }
-- the zones of the chokes of ZonesGM in these specs, by id
local ZONES = { { kind = "land" }, { kind = "land" }, { kind = "sea" }, { kind = "sea" } }

describe("SGO ControlAM", function()
	local control ---@type table
	local enemyam ---@type table
	local world ---@type table
	local territory ---@type table<string, string?> class, space, cell -> state
	local threat ---@type table<string, number?> name of the unit, space, cell -> metal
	local states ---@type table<table, string?> spot -> who has it
	local chokes ---@type table[] the CHOKES of ZonesGM

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function position(X, Z)
		local POS = world.grid.CELLS[cell(X, Z)].POS
		return { x = POS.x, y = POS.y, z = POS.z }
	end

	-- the layers of MapGM for a mtype: ROWS has a string for every Z, # is out of the networks
	local function ground(mtype, ROWS)
		local PASSABLE, NETWORKS = world.grid:NewDense(), world.grid:NewDense()
		for i = 1, world.grid.gridArea do
			local X, Z = world.grid:IndexToGrid(i)
			local letter = string.sub(ROWS[Z] or "", X, X)
			PASSABLE:Set(i, letter == "." and 1 or tonumber(letter) and tonumber(letter) / 10 or 0)
		end
		local function accept(i)
			return PASSABLE:Get(i) > 0.5
		end
		for n, CELLS in ipairs(world.grid:Regions(accept)) do
			for _, i in ipairs(CELLS) do
				NETWORKS:Set(i, n)
			end
		end
		world.ally.mapgm.TERRAIN.PASSABLE[mtype] = PASSABLE
		world.ally.mapgm.NETWORKS[mtype] = NETWORKS
	end

	-- MapGM:Linked as the cells say: both in the same network, and for a diagonal one of the cells at the sides too
	local function linked(_, mtype, i, j)
		local NETWORKS = world.ally.mapgm.NETWORKS[mtype]
		if NETWORKS:Get(i) == 0 or NETWORKS:Get(i) ~= NETWORKS:Get(j) then
			return false
		end
		local X, Z = world.grid:IndexToGrid(i)
		local nextX, nextZ = world.grid:IndexToGrid(j)
		if X == nextX or Z == nextZ then
			return true
		end
		return NETWORKS:Get(cell(X, nextZ)) > 0 or NETWORKS:Get(cell(nextX, Z)) > 0
	end

	-- the world before ControlAM, with the same ground for every mtype
	local function map(ROWS)
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM", #ROWS[1], #ROWS)
		territory, threat, states, chokes = {}, {}, {}, {}
		local ally = world.ally
		local mapgm = ally.mapgm
		mapgm.Linked = linked
		mapgm.TERRAIN.LOWEST, mapgm.TERRAIN.HIGHEST = world.grid:NewDense(10), world.grid:NewDense(10)
		mapgm.TERRAIN.PASSABLE, mapgm.NETWORKS = {}, {}
		mapgm.EXAMPLES = EXAMPLES
		mapgm.BUILDABLE = world.grid:NewDense(1)
		mapgm.SPOT_GROUPS, mapgm.METALS, mapgm.GEOS = {}, {}, {}
		mapgm.RESOURCES = world.grid:NewLayer(function(CELL)
			CELL.METALS, CELL.GEOS, CELL.metal = {}, {}, 0
		end)
		ally.ecoam = {
			TEAM_LIST = {},
			SpotState = function(_, spot)
				return states[spot] or "free"
			end,
			StartOf = function(_, teamId)
				local POS = world.starts[teamId]
				return POS and world.grid:PosToIndex(POS)
			end,
			AddEnemyStarts = function(self, LIST)
				LIST[#LIST + 1] = self:StartOf(ENEMY)
			end,
		}
		ally.blobsam = {}
		ally.zonesgm = {
			Chokes = function()
				return chokes
			end,
			Zone = function(_, id)
				return ZONES[id]
			end,
			ZoneAt = function()
				return 0
			end,
			CellZone = function()
				return 0
			end,
		}
		ally.threatam.ThreatFor = function(_, UNIT, i)
			return threat[UNIT.name .. " " .. i] or 0
		end
		for _, mtype in ipairs(MTYPES) do
			ground(mtype, ROWS)
		end
	end

	local function open(X, Z) -- a map without walls
		local ROWS = {}
		for n = 1, Z do
			ROWS[n] = string.rep(".", X)
		end
		map(ROWS)
	end

	local function start(teamId, X, Z)
		world.starts[teamId] = position(X, Z)
	end

	local function spotAt(X, Z, metal)
		local spot = position(X, Z)
		spot.metal = metal
		local CELL = world.ally.mapgm.RESOURCES:Get(cell(X, Z))
		world.ally.mapgm.RESOURCES:Mark(cell(X, Z))
		table.insert(metal and CELL.METALS or CELL.GEOS, spot)
		CELL.metal = CELL.metal + (metal or 0)
		table.insert(metal and world.ally.mapgm.METALS or world.ally.mapgm.GEOS, spot)
		return spot
	end

	-- a group of metal spots, one in X, Z of every place, as MapGM makes it
	local function group(places, metal)
		local GROUP = { CELLS = {}, SPOTS = {}, metal = 0, POS = { x = 0, z = 0 } } ---@type table
		for n, place in ipairs(places) do
			local spot = spotAt(place[1], place[2], metal or 2)
			GROUP.SPOTS[n], GROUP.CELLS[n] = spot, cell(place[1], place[2])
			GROUP.POS.x, GROUP.POS.z = GROUP.POS.x + spot.x / #places, GROUP.POS.z + spot.z / #places
			GROUP.metal = GROUP.metal + (metal or 2)
		end
		table.insert(world.ally.mapgm.SPOT_GROUPS, GROUP)
		return GROUP
	end

	-- ControlAM, on the world as it is, with the PathGM of the global object; the territory of a cell from territory
	local function load()
		SgoAlly.add(world, "path_gm", "PathGM")
		control = SgoAlly.add(world, "control_am", "ControlAM")
		control.TerritoryAt = function(_, class, i)
			return territory[class .. " " .. i] or "neutral"
		end
	end

	local function make() -- and all the turns that make the ground
		load()
		for _ = 1, 10000 do
			if control.ready then
				return
			end
			control:step()
		end
		error("never ready")
	end

	local function round()
		for _ = 1, ROUND do
			control:step()
		end
	end

	it("is an ally module named controlam", function()
		open(4, 3)
		load()
		assert.same({ "ControlAM", "controlam", "ally" }, { control:Name(), control:internalName(), control:Scope() })
	end)

	it("does a step every Schedule.STEP frames, whatever the period of its turns", function()
		assert.equal(57, world.env.Schedule.STEP) -- a turn of the 8v8 before the calendar
		local stepsAt = SgoAlly.stepsAt
		assert.same({ 1, 1, 1 }, stepsAt(world, control, { 0, 57, 114 })) -- the 8v8 before the calendar: as then
		assert.same({ 0, 0, 0, 1, 0, 0, 0, 1 }, stepsAt(world, control, { 129, 144, 159, 174, 189, 204, 219, 234 }))
		assert.same({ 2, 3, 3 }, stepsAt(world, control, { 384, 534, 684 })) -- every 150 frames
	end)

	it("tells where a place is for a team of SGO: its base, its territory, near a builder, or nowhere", function()
		open(4, 3)
		load()
		world.ally.zonesgm.ZoneOf = function(_, x)
			return x < 100 and 2 or x < 200 and 5 or 0
		end
		local function where(x, z, builders)
			return control:WhereFor(1, x, z, builders)
		end
		world.ally.alliesam = { STARTS = {} }
		assert.is_nil(where(50, 10, true)) -- nothing known yet: no start, no territory made
		-- the start in the zone 2; the territory (order 89): the cell 1, 1 of the team and held, 1, 2 on the border of
		-- another (code 2) and held, 2, 1 of the team and of the enemy; a builder at 0, 0
		world.ally.alliesam.STARTS[1] = { x = 60, z = 10 }
		control.LANE_CODE[1] = {}
		for i = 1, world.grid.gridArea do
			control.LANE_CODE[1][i], control.HELD[i] = 0, true
		end
		control.LANE_CODE[1][cell(1, 1)] = 1
		control.LANE_CODE[1][cell(1, 2)] = 2
		control.LANE_CODE[1][cell(2, 1)], control.HELD[cell(2, 1)] = 1, false
		local unit = world:place(5, "con", 1, cell(1, 1))
		unit.x, unit.z = 0, 0
		control:TeamBuilder(1, 5, true)
		assert.same({ "base", "zone", "zone" }, { where(50, 10, true), where(150, 10, true), where(150, 300, true) })
		assert.same({ "builder", nil }, { where(300, 400, true), where(300, 600, true) }) -- within 600 elmos
		assert.same({ "builder", nil }, { where(300, 10, true), where(300, 10, false) }) -- held by the enemy
		assert.is_nil(where(300, 400, false))
		assert.equal(1, world.positionReads[5]) -- the builders are placed once a frame
		world.frame = world.frame + 1
		where(300, 400, true)
		assert.equal(2, world.positionReads[5])
		assert.is_nil(control.territoryFrame) -- the territory is read, never made here
		control:TeamBase(1, 5) -- the base, known: the start is not the base any more
		assert.same({ "base", "zone" }, { where(150, 10, true), where(50, 10, true) })
		control:TeamBuilder(1, 5, false)
		world.frame = world.frame + 1
		assert.is_nil(where(300, 400, true))
	end)

	it("links the grounds a mtype after the other, 2400 cells a turn, and only a ground ready has the paths", function()
		open(60, 50) -- 3000 cells: two turns a ground
		start(ENEMY, 60, 25)
		group({ { 30, 25 } })
		world.ally.ecoam.TEAM_LIST = { { ANCHOR = cell(1, 25) } }
		load()
		local POINT = control:Points()[1]
		local count = 0
		local method = control.link
		control.link = function(...)
			count = count + 1
			return method(...)
		end
		control:step()
		assert.same({ 2400, false }, { count, control.GROUNDS.veh.ready })
		assert.is_nil(POINT.ENTRY.veh)
		control:step()
		assert.same({ 3000, true, false }, { count, control.GROUNDS.veh.ready, control.GROUNDS.bot.ready })
		assert.same({ cell(30, 25), { position = 0 } }, { POINT.ENTRY.veh, POINT.SCORES.veh })
		assert.is_nil(POINT.ENTRY.bot)
		local turns = 2
		while not control.ready do
			control:step()
			turns = turns + 1
		end
		assert.same({ 12, 3000 * 6 }, { turns, count })
		assert.is_nil(control:Ratio(cell(30, 25), "veh")) -- no paths from the bases yet
		round()
		local ratio = (29 * 12 + 1) / (30 * 12 + 1)
		for _, mtype in ipairs(MTYPES) do
			assert.near(ratio, control:Ratio(cell(30, 25), mtype), 1e-9)
			assert.near(ratio, POINT.SCORES[mtype].position, 1e-9)
		end
	end)

	it("has no paths for a mtype that is not of the ground", function()
		open(6, 4)
		start(ENEMY, 6, 2)
		world.ally.ecoam.TEAM_LIST = { { ANCHOR = cell(1, 2) } }
		make()
		round()
		assert.is_true(control:Ratio(cell(3, 2), "bot") > 0)
		for _, mtype in ipairs({ "air", "spider", "other" }) do
			assert.is_nil(control:Ratio(cell(3, 2), mtype))
			assert.equal(0, control:Position(cell(3, 2), mtype))
		end
	end)

	describe("the resources", function()
		it("are the metal of the cell, 1 for the richest, and a geo is as the average spot", function()
			open(6, 4)
			group({ { 1, 1 }, { 1, 1 } }, 2)
			group({ { 3, 1 } }, 5)
			spotAt(5, 1)
			spotAt(3, 1)
			make()
			assert.near(1, control:Resources(cell(3, 1)), 1e-9) -- 5 + 3
			assert.near(4 / 8, control:Resources(cell(1, 1)), 1e-9)
			assert.near(3 / 8, control:Resources(cell(5, 1)), 1e-9)
			assert.equal(0, control:Resources(cell(2, 2)))
		end)

		it("are the geos only, where there is no metal, or spots without metal", function()
			open(6, 4)
			spotAt(5, 1)
			spotAt(3, 1)
			spotAt(3, 1)
			make()
			assert.same({ 0.5, 1 }, { control:Resources(cell(5, 1)), control:Resources(cell(3, 1)) })
			open(6, 4)
			spotAt(5, 1, 0)
			make()
			assert.equal(0, control:Resources(cell(5, 1)))
		end)
	end)

	describe("the position", function()
		local function corridor() -- 9 cells in a row
			map({ "#########", ".........", "#########" })
			start(OURS, 1, 2)
			start(ENEMY, 9, 2)
			world.ally.ecoam.TEAM_LIST = { { ANCHOR = cell(1, 2) } }
			make()
			round()
		end

		local function at(X)
			return control:Position(cell(X, 2), "bot")
		end

		it("is 1 where the paths from the two bases are as long, and goes to 0 in both", function()
			corridor()
			assert.equal(1, at(5))
			assert.equal(1, control:Ratio(cell(5, 2), "bot"))
			assert.near((3 * 12 + 1) / (5 * 12 + 1), at(4), 1e-9)
			assert.near((3 * 12 + 1) / (5 * 12 + 1), control:Ratio(cell(4, 2), "bot"), 1e-9)
			assert.near((3 * 12 + 1) / (5 * 12 + 1), at(6), 1e-9)
			assert.near((5 * 12 + 1) / (3 * 12 + 1), control:Ratio(cell(6, 2), "bot"), 1e-9)
			assert.near(1 / 97, at(1), 1e-9)
			assert.near(1 / 97, at(9), 1e-9)
			assert.equal(0, control:Position(cell(5, 1), "bot"))
			assert.is_nil(control:Ratio(cell(5, 1), "bot"))
		end)

		it("is by the closest of our anchors, where they are now", function()
			corridor()
			world.ally.ecoam.TEAM_LIST = { { ANCHOR = cell(1, 2) }, { ANCHOR = nil }, { ANCHOR = cell(5, 2) } }
			round()
			assert.equal(1, at(7))
			world.ally.ecoam.TEAM_LIST[3].ANCHOR = cell(3, 2)
			round()
			assert.equal(1, at(6))
			world.ally.ecoam.TEAM_LIST = {}
			round()
			assert.equal(0, at(6))
		end)

		it(
			"is by the base of the enemies when a building of them is known, and by their starts when none is",
			function()
				corridor()
				world:place(20, "mex", ENEMY, cell(5, 2))
				enemyam:UnitEnteredLos(20, ENEMY, ALLY, world.ids.mex)
				round()
				assert.equal(1, at(5)) -- their base is not known yet

				local POS = position(5, 2)
				world.ally.blobsam.ENEMY_BASE = { x = POS.x, z = POS.z, metal = 50 }
				round()
				assert.equal(1, at(3))
				world.ally.blobsam.ENEMY_BASE = { x = -10, z = POS.z, metal = 50 }
				round()
				assert.equal(1, at(3))

				enemyam:UnitDead(world:engineUnit(20))
				round()
				assert.equal(1, at(5))
			end
		)

		it("does not care of the base while no building of the enemies is seen", function()
			corridor()
			local POS = position(5, 2)
			world.ally.blobsam.ENEMY_BASE = { x = POS.x, z = POS.z, metal = 50 }
			round()
			assert.equal(1, at(5))
		end)

		it("goes by the paths, not through the walls", function()
			map({
				".....",
				"####.",
				".....",
			})
			start(ENEMY, 1, 3)
			world.ally.ecoam.TEAM_LIST = { { ANCHOR = cell(1, 1) } }
			make()
			round()
			assert.equal(1, control:Position(cell(5, 2), "bot"))
			assert.near(37 / (12 * 7 + 34 + 1 - 24), control:Ratio(cell(4, 1), "bot"), 0.2)
			assert.is_true(control:Ratio(cell(4, 1), "bot") < 1)
		end)

		it("takes a base out of the networks to the closest cell of them, not farther than 6", function()
			local function base(X)
				map({ "........##########" })
				start(ENEMY, 1, 1)
				world.ally.ecoam.TEAM_LIST = { { ANCHOR = cell(X, 1) } }
				make()
				round()
				return control:Ratio(cell(8, 1), "bot")
			end
			assert.near(1 / 85, base(8), 1e-9)
			assert.near(1 / 85, base(9), 1e-9)
			assert.near(1 / 85, base(14), 1e-9)
			assert.is_nil(base(15))
		end)

		it("takes it to the closest cell, in a straight line", function()
			map({ ".#.", "#.#", ".##" })
			make()
			local GROUND = control.GROUNDS.bot
			assert.equal(cell(2, 2), control:NearNetwork(GROUND, cell(3, 2)))
			assert.equal(cell(1, 1), control:NearNetwork(GROUND, cell(1, 1)))
			assert.equal(cell(2, 2), control:NearNetwork(GROUND, cell(3, 3)))
			assert.equal(cell(1, 1), control:NearNetwork(GROUND, cell(1, 2)))
		end)

		it("is made again only for a base that moves, a mtype and a side a turn", function()
			corridor()
			local made = {}
			local method = control.makeDistances
			control.makeDistances = function(self, GROUND, name)
				made[#made + 1] = GROUND.mtype .. " " .. name
				return method(self, GROUND, name)
			end
			round()
			assert.same({}, made)
			world.ally.ecoam.TEAM_LIST[1].ANCHOR = cell(2, 2)
			control:step()
			assert.same({}, made)
			control:step()
			assert.same({ "veh OURS" }, made)
			control:step()
			assert.same({ "veh OURS", "bot OURS" }, made)
			for _ = 5, ROUND do
				control:step()
			end
			local all = {}
			for n, mtype in ipairs(MTYPES) do
				all[n] = mtype .. " OURS"
			end
			assert.same(all, made)
			start(ENEMY, 8, 2)
			round()
			for _, mtype in ipairs(MTYPES) do
				all[#all + 1] = mtype .. " ENEMY"
			end
			assert.same(all, made)
		end)

		it("makes no table when it is made again", function()
			corridor()
			local first, second = control.BASES.OURS, control.BASES.ENEMY
			world.ally.ecoam.TEAM_LIST[1].ANCHOR = cell(2, 2)
			round()
			local known = { [first] = true, [second] = true, [control.LOOKED] = true, [control.BASES.OURS] = true }
			for n = 1, 4 do
				world.ally.ecoam.TEAM_LIST[1].ANCHOR = cell(2 + n, 2)
				round()
				assert.is_true(known[control.BASES.OURS] and known[control.BASES.ENEMY])
			end
		end)
	end)

	describe("Points", function()
		local ONE = { x = 1100, z = 700, width = 300, a = 1, b = 2, x1 = 1100, z1 = 300, x2 = 1100, z2 = 1300 }

		it("are the groups, the geos and the chokes between two zones of the land of ZonesGM", function()
			open(10, 8)
			local GROUP = group({ { 2, 2 }, { 3, 2 }, { 4, 2 } })
			local geo = spotAt(9, 8)
			local lost = spotAt(9, 7)
			lost.x = -10
			chokes[1] = ONE
			chokes[2] = { x = 2000, z = 1000, width = 100, a = 3, b = 4, x1 = 2000, z1 = 800, x2 = 2000, z2 = 1200 }
			chokes[3] = { x = 700, z = 700, width = 150, a = 2, b = 1, x1 = 300, z1 = 300, x2 = 1100, z2 = 1100 }
			load()
			local POINTS = control:Points()
			local kinds = {}
			for n, POINT in ipairs(POINTS) do
				kinds[n] = POINT.kind
			end
			assert.same({ "group", "geo", "choke", "choke" }, kinds)
			assert.equal(GROUP, POINTS[1].GROUP)
			assert.same({ GROUP.SPOTS, GROUP.CELLS, GROUP.POS }, { POINTS[1].SPOTS, POINTS[1].CELLS, POINTS[1].POS })
			assert.same({ cell(3, 2), cell(9, 8) }, { POINTS[1].INDEX, POINTS[2].INDEX })
			assert.same({ { geo }, { cell(9, 8) }, geo }, { POINTS[2].SPOTS, POINTS[2].CELLS, POINTS[2].POS })

			-- from end to end through the neck, the cell of the neck its INDEX; value 1 for the narrowest
			local WIDE, NARROW = POINTS[3], POINTS[4]
			assert.same({ x = 1100, z = 700 }, WIDE.POS)
			assert.same({ cell(5, 2), cell(5, 3), cell(5, 4), cell(5, 5), cell(5, 6) }, WIDE.CELLS)
			assert.same({ cell(5, 3), 300, 0.5, {} }, { WIDE.INDEX, WIDE.width, WIDE.value, WIDE.SPOTS })
			assert.same({ cell(2, 2), cell(3, 3), cell(4, 4), cell(5, 5) }, NARROW.CELLS)
			assert.same({ cell(3, 3), 150, 1 }, { NARROW.INDEX, NARROW.width, NARROW.value })
			assert.is_nil(WIDE.mtype)
		end)

		it("have no chokes without ZonesGM", function()
			open(4, 3)
			world.ally.zonesgm = nil
			load()
			assert.same({}, control:Points())
		end)

		it("have the territory and the threat of their cells, for who builds there", function()
			open(6, 4)
			group({ { 1, 1 }, { 2, 1 } })
			make()
			local POINT = control:Points()[1]
			local one, two = cell(1, 1), cell(2, 1)
			round()
			assert.same({ "neutral", 0 }, { POINT.territory, POINT.threat })
			for _, case in ipairs({
				{ "ours", "neutral", "ours" },
				{ "neutral", "enemy", "enemy" },
				{ "ours", "enemy", "contested" },
				{ "contested", "neutral", "contested" },
				{ "enemy", "contested", "contested" },
			}) do
				territory["G " .. one], territory["G " .. two] = case[1], case[2]
				round()
				assert.equal(case[3], POINT.territory)
			end
			threat["amphibious " .. one], threat["amphibious " .. two] = 300, 200
			round()
			assert.equal(300, POINT.threat)

			-- in the water the class of the target is another one
			local DEPTH = world.ally.mapgm.TERRAIN.DEPTH
			DEPTH:Set(one, 100)
			DEPTH:Set(two, 10)
			territory = { ["G " .. one] = "enemy", ["G " .. two] = "enemy" }
			round()
			assert.equal("neutral", POINT.territory)
			territory = { ["S " .. one] = "ours", ["W " .. two] = "enemy" }
			round()
			assert.equal("contested", POINT.territory)
		end)

		it("have for a choke the territory and the threat of the cells from end to end", function()
			open(10, 8)
			chokes[1] = ONE
			make()
			local CHOKE = control:Points()[1]
			threat["amphibious " .. cell(5, 5)] = 100
			territory["G " .. cell(5, 2)], territory["G " .. cell(5, 6)] = "ours", "enemy"
			round()
			assert.same({ "contested", 100 }, { CHOKE.territory, CHOKE.threat })
		end)

		it("count their spots by who has them", function()
			open(6, 4)
			local GROUP = group({ { 1, 1 }, { 2, 1 }, { 3, 1 }, { 4, 1 }, { 5, 1 } })
			local geo = spotAt(6, 4)
			make()
			round()
			local POINT, GEO = control:Points()[1], control:Points()[2]
			assert.same({ free = 5, ours = 0, ally = 0, enemy = 0 }, POINT.COUNT)
			states[GROUP.SPOTS[1]], states[GROUP.SPOTS[2]] = "ours", "ours"
			states[GROUP.SPOTS[3]], states[GROUP.SPOTS[4]] = "ally", "enemy"
			states[geo] = "enemy"
			round()
			assert.same({ free = 1, ours = 2, ally = 1, enemy = 1 }, POINT.COUNT)
			assert.same({ free = 0, ours = 0, ally = 0, enemy = 1 }, GEO.COUNT)
			states = {}
			round()
			assert.same({ free = 5, ours = 0, ally = 0, enemy = 0 }, POINT.COUNT)
		end)

		it("have scores only for the mtypes that get there", function()
			open(6, 4)
			ground("shp", { "####..", "####..", "######", "######" })
			group({ { 1, 1 }, { 2, 1 }, { 6, 1 } })
			spotAt(1, 4)
			make()
			local POINT, GEO = control:Points()[1], control:Points()[2]
			assert.same({ cell(2, 1), cell(6, 1) }, { POINT.ENTRY.bot, POINT.ENTRY.shp })
			assert.is_truthy(GEO.SCORES.bot)
			assert.is_nil(GEO.SCORES.shp)
			assert.is_nil(GEO.ENTRY.shp)
			round()
		end)
	end)

	describe("the territory", function()
		local controlam ---@type table
		local alliesam ---@type table
		local here ---@type table the world of these specs

		before_each(function()
			alliesam, here = SgoAlly.new("allies_am", "AlliesAM")
			enemyam = SgoAlly.add(here, "enemy_am", "EnemyAM")
			SgoAlly.add(here, "threat_am", "ThreatAM")
			SgoAlly.add(here, "cover_am", "CoverAM")
			local mapgm = here.ally.mapgm -- what ControlAM reads of it, empty
			mapgm.NETWORKS, mapgm.EXAMPLES = {}, EXAMPLES
			for _, mtype in ipairs(MTYPES) do
				mapgm.NETWORKS[mtype] = here.grid:NewDense()
			end
			mapgm.SPOT_GROUPS, mapgm.METALS, mapgm.GEOS = {}, {}, {}
			mapgm.RESOURCES = here.grid:NewLayer(function(CELL)
				CELL.METALS, CELL.GEOS, CELL.metal = {}, {}, 0
			end)
			controlam = SgoAlly.add(here, "control_am", "ControlAM")
		end)

		local function ours(unitID, name, i) -- a turret of the alliance, seen by AlliesAM
			here:place(unitID, name, 1, i)
			here:turn(alliesam)
			here:turn(alliesam)
		end

		local function theirs(unitID, name, i) -- a building of the enemy, in los
			here:place(unitID, name, ENEMY, i)
			enemyam:UnitEnteredLos(unitID, ENEMY, ALLY, here.ids[name])
		end

		local function gone(unitID, isEnemy)
			if isEnemy then
				enemyam:UnitDead(here:engineUnit(unitID))
			end
			here.units[unitID] = nil
			here:turn(alliesam)
			here:turn(alliesam)
		end

		local function states(i) -- the state in G, A, S and W
			local list = {}
			for n, class in ipairs(LAYERS) do
				list[n] = controlam:TerritoryAt(class, i)
			end
			return list
		end

		local function counts(class)
			return {
				controlam:Count(class, "neutral"),
				controlam:Count(class, "ours"),
				controlam:Count(class, "enemy"),
				controlam:Count(class, "contested"),
			}
		end

		local function hostile(i)
			return { controlam:IsHostile("G", i), controlam:IsHostile("A", i) }
		end

		-- every cell again, from COVER and THREAT_STATIC: the dense state and the counts must say the same
		local function assertFromScratch()
			for _, class in ipairs(LAYERS) do
				local count = { 0, 0, 0, 0 }
				for i = 1, here.grid.gridArea do
					local code = controlam:stateOf(class, i)
					count[code] = count[code] + 1
					assert.equal(code, controlam.STATE[class]:Get(i), class .. " " .. i)
				end
				assert.same(count, counts(class), class)
			end
		end

		it("is neutral everywhere without turrets", function()
			assert.same({ "neutral", "neutral", "neutral", "neutral" }, states(LAND))
			assert.same({ 12, 0, 0, 0 }, counts("G"))
			assertFromScratch()
		end)

		it("has another version only in the classes where a cell changes", function()
			ours(10, "turret", LAND)
			local first = { controlam.VERSION.G, controlam.VERSION.W, controlam.VERSION.A }
			ours(11, "turret", LAND)
			assert.same(first, { controlam.VERSION.G, controlam.VERSION.W, controlam.VERSION.A })
			assert.same({ true, true, 0 }, { first[1] > 0, first[2] > 0, first[3] })
			gone(11)
			gone(10)
			assert.is_true(controlam.VERSION.G > first[1])
		end)

		it("is ours where only our turrets reach, in the classes they hit", function()
			ours(10, "turret", LAND)

			assert.same({ "ours", "neutral", "neutral", "ours" }, states(LAND))
			assert.same({ "neutral", "neutral", "neutral", "neutral" }, states(DEEP))
			assert.same({ { false, false }, { false, false } }, { hostile(LAND), hostile(DEEP) })
			assert.same({ 6, 6, 0, 0 }, counts("G"))
			assert.same({ 12, 0, 0, 0 }, counts("A"))
			assertFromScratch()
		end)

		it("is the enemy's where only the turrets of the enemy reach", function()
			theirs(20, "flak", DEEP)

			assert.same({ "neutral", "enemy", "neutral", "neutral" }, states(LAND + 1))
			assert.same({ false, true }, hostile(LAND + 1))
			assert.same({ 12, 0, 0, 0 }, counts("G"))
			assert.equal(12, counts("A")[3])
			assertFromScratch()
		end)

		it("is contested where both reach, and each side's again where one is gone", function()
			ours(10, "turret", LAND)
			theirs(20, "turret", here.grid:GridToIndex(2, 1))
			assert.same({ "contested", "neutral", "neutral", "contested" }, states(LAND))
			assert.same({ true, false }, hostile(LAND))
			assert.same({ "enemy", "neutral", "neutral", "enemy" }, states(here.grid:GridToIndex(4, 1)))
			assert.same({ "ours", "neutral", "neutral", "ours" }, states(here.grid:GridToIndex(1, 3)))
			assertFromScratch()

			gone(20, true)
			assert.same({ "ours", "neutral", "neutral", "ours" }, states(LAND))
			assert.same({ 6, 6, 0, 0 }, counts("G"))
			assertFromScratch()

			theirs(21, "turret", DEEP)
			gone(10)
			assert.same({ "neutral", "neutral", "neutral", "neutral" }, states(LAND))
			assert.same({ "enemy", "neutral", "neutral", "enemy" }, states(DEEP))
			assertFromScratch()
		end)

		it("is neutral again in the cells that a turret leaves, and does not count the mobile ones", function()
			ours(10, "turret", LAND)
			theirs(20, "flak", 6)
			theirs(21, "torpedoes", DEEP)
			assertFromScratch()

			gone(10)
			gone(20, true)
			gone(21, true)
			for _, class in ipairs(LAYERS) do
				assert.same({ 12, 0, 0, 0 }, counts(class))
			end

			here:place(30, "tank", ENEMY, LAND)
			enemyam:UnitEnteredLos(30, ENEMY, ALLY, here.ids.tank)
			enemyam:Update()
			assert.same({ "neutral", "neutral", "neutral", "neutral" }, states(LAND))
			assertFromScratch()
		end)

		it("is drawn only when asked, a class, with a colour for every state and a label only off neutral", function()
			ours(10, "turret", LAND)
			assert.same({}, here.drawings)

			controlam.drawDebug = true
			controlam.DRAW_LAYERS.territory = true
			controlam.drawLayer = "W"
			theirs(20, "turret", here.grid:GridToIndex(2, 1))
			assert.same({ "EraseAll", 2 }, here.drawings[1])
			assert.equal(1 + 12, #here.drawings)
			local labels, neutral = {}, 0
			for n = 2, #here.drawings do
				local label = here.drawings[n][5] ---@type string?
				if label then
					labels[label] = here.drawings[n][4]
				else
					neutral = neutral + 1
					assert.same({ 1, 1, 1, 0.3 }, here.drawings[n][4])
				end
			end
			assert.same({ 1, 1, 0, 0.3 }, labels["W contested"])
			assert.same({ 1, 0, 0, 0.3 }, labels["W enemy"])
			assert.same({ 0, 1, 0, 0.3 }, labels["W ours"])
			assert.is_nil(labels["W neutral"])
			assert.is_true(neutral > 0)
		end)
	end)

	it("looks at the bases and at the points once a round", function()
		open(6, 4)
		make()
		local calls = {}
		for _, name in ipairs({ "lookBases", "lookPoints" }) do
			local method = control[name]
			control[name] = function(...)
				calls[#calls + 1] = name
				return method(...)
			end
		end
		round()
		round()
		assert.same({ "lookBases", "lookPoints", "lookBases", "lookPoints" }, calls)
	end)

	it("makes no list of steps for a cell that has all of them around", function()
		map({ "....", "....", "....", "...#" })
		make()
		local LINKS, NEIGHBOURS = control.GROUNDS.bot.LINKS, world.grid.NEIGHBOURS
		assert.equal(NEIGHBOURS[cell(2, 2)], LINKS[cell(2, 2)])
		assert.equal(NEIGHBOURS[cell(1, 1)], LINKS[cell(1, 1)])
		assert.equal(#NEIGHBOURS[cell(3, 3)] - 1, #LINKS[cell(3, 3)])
		assert.is_nil(LINKS[cell(4, 4)])
	end)

	it("draws only when asked, its layers apart: the points with their state, and the territory", function()
		open(4, 3)
		group({ { 1, 1 } })
		chokes[1] = { x = 600, z = 400, width = 300, a = 1, b = 2, x1 = 600, z1 = 300, x2 = 600, z2 = 700 }
		make()
		round()
		assert.same({}, world.drawings)

		control.drawDebug = true
		round()
		assert.same({ "EraseAll", 2 }, world.drawings[1])
		local labels = {}
		for n = 2, #world.drawings do
			assert.equal("DrawPoint", world.drawings[n][1])
			labels[#labels + 1] = world.drawings[n][4]
		end
		assert.same({ "group neutral threat 0", "choke 300 neutral threat 0" }, labels)
		assert.same({ "territory", "points" }, control.DRAW_LAYER_ORDER)

		world.drawings = {}
		control.DRAW_LAYERS.territory, control.DRAW_LAYERS.points = true, false
		round()
		assert.equal(1 + 12, #world.drawings)
		for n = 2, #world.drawings do
			assert.same({ "DrawRectangle", "G" }, { world.drawings[n][1], control.drawLayer })
		end
	end)
end)
