---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, ALLY = SgoAlly.ENEMY_TEAM, SgoAlly.ALLY
local OURS, ALLIED = 1, 2 -- the teams of the alliance
local ROUND = 20
local MTYPES = { "veh", "bot", "amp", "hov", "shp", "sub" }
local EXAMPLES = { veh = "tank", bot = "armck", amp = "amphibious", hov = "hover", shp = "ship", sub = "sub" }
local FAR = 1e6

-- two rooms with a gap of one cell in the middle, and behind the gap a wall that splits the way in two
local GAP = {
	".........#.........",
	".........#.........",
	".........#.........",
	".........#.........",
	"....................",
	".........#.........",
	".........#.........",
	".........#.........",
	".........#.........",
}

describe("SGO ControlAM", function()
	local control ---@type table
	local enemyam ---@type table
	local world ---@type table
	local territory ---@type table<string, string?> class, space, cell -> state
	local threat ---@type table<string, number?> name of the unit, space, cell -> metal
	local states ---@type table<table, string?> spot -> who has it
	local sideX ---@type integer
	local sideZ ---@type integer
	local cuts ---@type table<string, boolean?> "mtype i j" -> true where MapGM does not link the cells i and j
	local joins ---@type table<string, boolean?> "mtype i j" -> true where MapGM links them all the same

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
		if cuts[mtype .. " " .. i .. " " .. j] or cuts[mtype .. " " .. j .. " " .. i] then
			return false
		elseif joins[mtype .. " " .. i .. " " .. j] or joins[mtype .. " " .. j .. " " .. i] then
			return true
		elseif NETWORKS:Get(i) == 0 or NETWORKS:Get(i) ~= NETWORKS:Get(j) then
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
		sideX, sideZ = #ROWS[1], #ROWS
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM", sideX, sideZ)
		territory, threat, states, cuts, joins = {}, {}, {}, {}, {}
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
		ally.territoryam.TerritoryAt = function(_, class, i)
			return territory[class .. " " .. i] or "neutral"
		end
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

	local function load() -- ControlAM, on the world as it is, with the PathGM of the global object
		SgoAlly.add(world, "path_gm", "PathGM")
		control = SgoAlly.add(world, "control_am", "ControlAM")
	end

	local function make() -- and all the turns that make the ground
		load()
		for _ = 1, 10000 do
			if control.ready then
				return
			end
			control:Update()
		end
		error("never ready")
	end

	local function round()
		for _ = 1, ROUND do
			control:Update()
		end
	end

	-- the paths by the definition, one after the other: lengths by relaxing until nothing changes, and the cells of each path
	---@return boolean
	local function isOpen(X, Z, mtype)
		return X >= 1 and Z >= 1 and X <= sideX and Z <= sideZ and world.ally.mapgm.NETWORKS[mtype]:Get(cell(X, Z)) > 0
	end

	local function steps(i, mtype)
		local list = {}
		local X, Z = world.grid:IndexToGrid(i)
		for dX = -1, 1 do
			for dZ = -1, 1 do
				local straight = dX == 0 or dZ == 0
				local passes = straight or isOpen(X + dX, Z, mtype) or isOpen(X, Z + dZ, mtype)
				if not (dX == 0 and dZ == 0) and passes and isOpen(X + dX, Z + dZ, mtype) then
					list[cell(X + dX, Z + dZ)] = straight and 12 or 17
				end
			end
		end
		return list
	end

	local function lengths(sources, mtype)
		local L = {}
		for _, i in ipairs(sources) do
			L[i] = 0
		end
		local changed = true
		while changed do
			changed = false
			for i = 1, world.grid.gridArea do
				for j, length in pairs(L[i] and steps(i, mtype) or {}) do
					if L[i] + length < (L[j] or FAR) then
						L[j] = L[i] + length
						changed = true
					end
				end
			end
		end
		return L
	end

	local function pathTo(L, i, mtype) -- from the end back, the lowest index when there is more than one
		local path = { i }
		while L[i] > 0 do
			local best = FAR
			for j, length in pairs(steps(i, mtype)) do
				if L[j] and L[j] + length == L[i] then
					best = math.min(best, j)
				end
			end
			i = best
			path[#path + 1] = i
		end
		return path
	end

	local function allPaths(sources, mtype)
		local paths = {}
		for _, from in ipairs(sources) do
			local L = lengths({ from }, mtype)
			for _, to in ipairs(sources) do
				if to ~= from and L[to] then
					paths[#paths + 1] = pathTo(L, to, mtype)
				end
			end
		end
		return paths
	end

	-- how many times a path crosses the cells in a row from side to side along dX, dZ: inside them, or between two of them
	local function crossings(path, line, dX, dZ)
		local inLine, count = {}, 0 ---@type table<integer, boolean?>, integer
		for _, i in ipairs(line) do
			inLine[i] = true
		end
		for n = 2, #path do
			count = count + ((n < #path and inLine[path[n]]) and 1 or 0)
			local X1, Z1 = world.grid:IndexToGrid(path[n - 1])
			local X2, Z2 = world.grid:IndexToGrid(path[n])
			-- a step along the other diagonal, whose middle is the middle of a step of the line
			if dX * dZ ~= 0 and (X2 - X1) * (Z2 - Z1) == -dX * dZ then
				for side = -1, 1, 2 do
					local X, Z = (X1 + X2 + side * dX) / 2, (Z1 + Z2 + side * dZ) / 2
					local other = { (X1 + X2 - side * dX) / 2, (Z1 + Z2 - side * dZ) / 2 }
					local known = isOpen(X, Z, "bot") and inLine[cell(X, Z)]
					local both = isOpen(other[1], other[2], "bot") and inLine[cell(other[1], other[2])]
					if known and (not both or side == 1) then
						count = count + 1
					end
				end
			end
		end
		return count
	end

	it("is an ally module named controlam", function()
		open(4, 3)
		load()
		assert.same({ "ControlAM", "controlam", "ally" }, { control:Name(), control:internalName(), control:Scope() })
	end)

	it("gives nothing of the ground until it is ready, and then all of it", function()
		map(GAP)
		start(OURS, 2, 5)
		start(ENEMY, 18, 5)
		group({ { 2, 2 } })
		world.ally.mapgm.TERRAIN.HIGHEST:Set(cell(10, 5), 100)
		load()
		local gap = cell(10, 5)
		local function none()
			local list = { control:Passage(gap, "bot"), control:Narrowness(gap, "bot"), control:Flow(gap, "bot") }
			list[#list + 1] = control:Ways(gap, "bot")
			list[#list + 1] = control:Fan(gap, "bot")
			list[#list + 1] = control:Position(gap, "bot")
			list[#list + 1] = #control:Chokes("bot")
			assert.same({ 0, 0, 0, 0, 0, 0, 0 }, list)
			assert.equal("group", control:Points()[1].kind)
			for n = 2, #control:Points() do
				assert.is_true(control.GROUNDS[control:Points()[n].mtype].ready)
			end
		end
		none()
		control:Update() -- the starts
		control:Update() -- the heights
		assert.equal(0, control:Height(gap))
		control:Update()
		assert.equal(1, control:Height(gap))
		local turns = 0
		while not control.GROUNDS.bot.ready do
			none()
			control:Update()
			turns = turns + 1
		end
		assert.is_true(turns > 1)
		assert.is_true(control:Passage(gap, "bot") > 0)
		assert.equal(1, control:Height(gap))
		assert.equal(0, control:Passage(gap, "sub"))
		make()
		assert.is_true(control:Passage(gap, "sub") > 0)
	end)

	it("has nothing for a mtype that is not of the ground", function()
		map(GAP)
		start(OURS, 2, 5)
		start(ENEMY, 18, 5)
		make()
		local gap = cell(10, 5)
		for _, mtype in ipairs({ "air", "other" }) do
			assert.same({ 0, 0, 0 }, {
				control:Passage(gap, mtype),
				control:Narrowness(gap, mtype),
				control:Flow(gap, mtype),
			})
			assert.same({ 0, 0, 0, 0 }, {
				control:Ways(gap, mtype),
				control:Fan(gap, mtype),
				control:Position(gap, mtype),
				#control:Chokes(mtype),
			})
			assert.is_nil(control:Ratio(gap, mtype))
		end
	end)

	describe("a choke", function()
		-- behind the gap the ground splits in three
		local function trident()
			map({
				"........#.........",
				"........#.........",
				"........#.........",
				"........#...######",
				"........#.........",
				"..................",
				"........#...######",
				"........#.........",
				"........#.........",
				"........#.........",
			})
			start(OURS, 2, 6)
			start(ALLIED, 3, 3)
			start(ENEMY, 18, 2)
			group({ { 18, 6 } })
			group({ { 18, 10 } })
			group({ { 2, 9 } })
			make()
		end

		it("has the most passage, flow x narrowness, narrowness and ways of the map", function()
			trident()
			local gap = cell(9, 6)
			for i = 1, world.grid.gridArea do
				if i ~= gap then
					assert.is_true(control:Passage(i, "bot") < control:Passage(gap, "bot"), i)
					assert.is_true(control:Narrowness(i, "bot") <= control:Narrowness(gap, "bot"), i)
					local value = control:Flow(i, "bot") * control:Narrowness(i, "bot")
					assert.is_true(value < control:Flow(gap, "bot") * control:Narrowness(gap, "bot"), i)
					assert.is_true(control:Ways(i, "bot") <= control:Ways(gap, "bot"), i)
				end
			end
			assert.equal(1, control:Narrowness(gap, "bot"))
			assert.equal(18 / 30, control:Passage(gap, "bot")) -- 3 sources at each side: 30 paths, 18 from side to side
			assert.equal(18 / 30, control:Flow(gap, "bot"))
			assert.is_true(control:Ways(gap, "bot") >= 3)
			assert.is_true(control:Fan(gap, "bot") >= 0.5)
		end)

		it("is the first one of Chokes, with its place and its scores", function()
			trident()
			local CHOKE = control:Chokes("bot")[1]
			assert.same({ "choke", "bot", cell(9, 6), 1 }, { CHOKE.kind, CHOKE.mtype, CHOKE.INDEX, CHOKE.width })
			assert.same({ cell(9, 6) }, CHOKE.CELLS)
			assert.near(18 / 30, CHOKE.value, 1e-9)
			assert.same({}, CHOKE.SPOTS)
			local SCORES = CHOKE.SCORES.bot
			assert.same({ 18 / 30, 1, 18 / 30 }, { SCORES.passage, SCORES.narrowness, SCORES.flow })
			assert.is_nil(CHOKE.SCORES.veh)
			assert.equal(world.grid.CELLS[cell(9, 6)].POS, CHOKE.POS)
		end)

		it("is of every mtype that passes there, and only of them", function()
			map(GAP)
			local ROWS = {}
			for n, row in ipairs(GAP) do
				ROWS[n] = n == 5 and GAP[1] or row
			end
			ground("veh", ROWS)
			start(OURS, 2, 5)
			start(ENEMY, 18, 5)
			make()
			assert.equal(1, #control:Chokes("bot"))
			assert.equal(1, #control:Chokes("sub"))
			assert.equal(0, #control:Chokes("veh"))
			local count = 0
			for _, POINT in ipairs(control:Points()) do
				count = count + (POINT.kind == "choke" and 1 or 0)
				assert.equal(POINT, control:Chokes(POINT.mtype)[1])
			end
			assert.equal(5, count)
		end)

		it("is in the middle of the cells from side to side", function()
			map({
				"#########",
				"....#....",
				".........",
				".........",
				".........",
				"....#....",
				"#########",
			})
			start(OURS, 1, 4)
			start(ENEMY, 9, 4)
			make()
			local CHOKE = control:Chokes("bot")[1]
			assert.equal(1, #control:Chokes("bot"))
			assert.same({ cell(5, 3), cell(5, 4), cell(5, 5) }, CHOKE.CELLS)
			assert.same({ cell(5, 4), 3 }, { CHOKE.INDEX, CHOKE.width })
			assert.near(1 / 3, CHOKE.value, 1e-9)
		end)

		it("is not a wide passage, nor one that few paths cross", function()
			local function corridor(width)
				local ROWS = {}
				for Z = 1, 14 do
					ROWS[Z] = string.rep(Z <= width and "." or "#", 60)
				end
				map(ROWS)
				start(OURS, 1, 6)
				start(ENEMY, 60, 6)
				make()
				return #control:Chokes("bot")
			end
			-- the corners at the ends cut the paths of a source from the others: the middle only
			local function middle(width)
				local list = {}
				for _, CHOKE in ipairs(control:Chokes("bot")) do
					local X = world.grid:IndexToGrid(CHOKE.INDEX)
					assert.is_true(CHOKE.width <= 12)
					if X > 20 and X < 40 then
						list[#list + 1] = CHOKE.width
					end
				end
				return list
			end
			corridor(12)
			assert.same({ 12 }, middle())
			corridor(13)
			assert.same({}, middle())

			-- a room with one source, behind a door of one cell: n sources in the other room
			local function door(count)
				map({
					".....................",
					".....................",
					"####################.",
					"####################.",
				})
				for n = 1, count do
					group({ { n % 20 + 1, n < 20 and 1 or 2 } })
				end
				start(OURS, 21, 4)
				make()
				for _, CHOKE in ipairs(control:Chokes("bot")) do
					if CHOKE.INDEX == cell(21, 3) then
						return true
					end
				end
				return false
			end
			assert.is_true(door(20)) -- 40 of 420 paths
			assert.is_true(door(39))
		end)

		it("needs enough flow for its width", function()
			local function value(flow, width)
				open(6, 6)
				start(OURS, 1, 1)
				load()
				local GROUND = control.GROUNDS.bot
				GROUND.FLOW:Set(cell(3, 3), flow)
				GROUND.WIDTH:Set(cell(3, 3), width)
				return #control:chokeCells(GROUND)
			end
			assert.same({ 1, 0 }, { value(0.2, 10), value(0.19, 10) })
			assert.same({ 1, 0 }, { value(0.02, 0.5), value(0.019, 0.5) })
			assert.same({ 1, 0 }, { value(1, 12), value(1, 12.5) })
		end)

		-- chokes of a given value and width, made by hand in an open map
		local function choose(CELLS)
			open(20, 5)
			load()
			local GROUND = control.GROUNDS.bot
			for _, C in ipairs(CELLS) do
				local i = cell(C[1], C[2])
				GROUND.FLOW:Set(i, C[3])
				GROUND.WIDTH:Set(i, C[4])
				GROUND.LINE:Set(i, 2)
				GROUND.PASSAGE:Set(i, C[5] or 0)
			end
			control:chokes(GROUND)
			local list = {}
			for n, CHOKE in ipairs(control:Chokes("bot")) do
				list[n] = { world.grid:IndexToGrid(CHOKE.ENTRY.bot) }
			end
			return list
		end

		it("are the best first; of two as good, the one with more paths and then the lowest index", function()
			assert.same(
				{ { 9, 3 }, { 1, 3 }, { 5, 3 }, { 13, 3 } },
				choose({ { 1, 3, 0.4, 1, 0.1 }, { 5, 3, 0.4, 1 }, { 9, 3, 0.5, 1 }, { 13, 3, 0.4, 1 } })
			)
			assert.same({ { 5, 3 }, { 1, 3 } }, choose({ { 1, 3, 0.4, 2 }, { 5, 3, 0.3, 1 } }))
			assert.same({ { 2, 3 } }, choose({ { 1, 3, 0.4, 1, 0.1 }, { 2, 3, 0.4, 1, 0.2 } }))
		end)

		it("has the scores of the cell that is the best, and its place in the middle", function()
			assert.same({ { 4, 1 } }, choose({ { 4, 1, 0.5, 1 } }))
			local CHOKE = control:Chokes("bot")[1]
			assert.same({ cell(4, 3), cell(4, 1), 0.5 }, { CHOKE.INDEX, CHOKE.ORIGIN, CHOKE.SCORES.bot.flow })
		end)

		it("are farther than 2 cells, and than the width of each", function()
			assert.same({ { 1, 3 }, { 4, 3 } }, choose({ { 1, 3, 0.5, 1 }, { 3, 3, 0.4, 1 }, { 4, 3, 0.4, 1 } }))
			assert.same({ { 1, 3 }, { 7, 3 } }, choose({ { 1, 3, 0.9, 5 }, { 6, 3, 0.1, 1 }, { 7, 3, 0.1, 1 } }))
			assert.same({ { 1, 3 }, { 7, 3 } }, choose({ { 1, 3, 0.9, 1 }, { 6, 3, 0.9, 5 }, { 7, 3, 0.9, 5 } }))
		end)

		-- a passage of one column: 2 cells of the ground, and below them 3 of a plateau, of another network, half passable
		local function plateau()
			map({
				"#########",
				".........",
				".........",
				"....6....",
				"....6....",
				"....6....",
				"#########",
			})
			local NETWORKS = world.ally.mapgm.NETWORKS.bot
			for Z = 4, 6 do
				NETWORKS:Set(cell(5, Z), 2)
			end
			start(OURS, 1, 3)
			start(ENEMY, 9, 3)
			make()
		end

		it("is one where the line of the passage crosses a plateau, that does not count in its width", function()
			plateau()
			local CHOKES = control:Chokes("bot")
			assert.equal(1, #CHOKES)
			assert.same({ cell(5, 2), cell(5, 3) }, CHOKES[1].CELLS)
			assert.near(2.6, CHOKES[1].width, 1e-6) -- with the cell that closes it
			assert.equal(cell(5, 2), CHOKES[1].INDEX)
		end)

		it("goes from side to side along linked cells of one network, also when MapGM links two networks", function()
			map({ ".....", ".....", ".....", ".....", "....." })
			load()
			local GROUND, NETWORKS = control.GROUNDS.bot, world.ally.mapgm.NETWORKS.bot
			cuts["bot " .. cell(3, 1) .. " " .. cell(3, 2)] = true
			NETWORKS:Set(cell(3, 5), 2)
			joins["bot " .. cell(3, 4) .. " " .. cell(3, 5)] = true
			GROUND.LINE:Set(cell(3, 3), 2)
			assert.same({ cell(3, 2), cell(3, 3), cell(3, 4) }, control:across(GROUND, cell(3, 3)))
			local runs = {}
			control:eachRun(GROUND, { axis = 2, X = 3, Z = 1 }, function(self, _, _, n)
				runs[#runs + 1] = { unpack(self.run, 1, n) }
			end)
			assert.same({ { cell(3, 1) }, { cell(3, 2), cell(3, 3), cell(3, 4) }, { cell(3, 5) } }, runs)
		end)

		it("leaves no LINE of the grounds nor LINES once they are made", function()
			map(GAP)
			start(OURS, 2, 5)
			start(ENEMY, 18, 5)
			make()
			assert.is_nil(control.LINES)
			for _, mtype in ipairs(MTYPES) do
				assert.is_nil(control.GROUNDS[mtype].LINE, mtype)
			end
		end)

		it("of another network do not count in this", function()
			map({ "....", "####", "...." })
			start(OURS, 1, 1)
			start(ALLIED, 1, 3)
			start(ENEMY, 4, 1)
			group({ { 4, 3 } })
			make()
			local rows = {}
			for _, CHOKE in ipairs(control:Chokes("bot")) do
				local _, Z = world.grid:IndexToGrid(CHOKE.INDEX)
				rows[Z] = true
			end
			assert.same({ true, nil, true }, { rows[1], rows[2], rows[3] })
		end)
	end)

	describe("the passage", function()
		it("is the part of the paths between the sources that cross the cell, without their ends", function()
			map({ "#######", ".......", "#######" })
			start(OURS, 1, 2)
			start(ENEMY, 7, 2)
			group({ { 4, 2 } })
			make()
			local list = {}
			for X = 1, 7 do
				list[X] = control:Passage(cell(X, 2), "bot")
			end
			assert.same({ 0, 4 / 6, 4 / 6, 2 / 6, 4 / 6, 4 / 6, 0 }, list)
			assert.equal(0, control:Passage(cell(4, 1), "bot"))
			assert.equal(6, control.GROUNDS.bot.paths)
		end)

		it("has the starts of every team but gaia, the groups and the geos as sources, each cell once", function()
			open(9, 5)
			start(OURS, 1, 1)
			start(ALLIED, 1, 5)
			start(ENEMY, 9, 1)
			start(SgoAlly.GAIA_TEAM, 5, 5)
			group({ { 1, 1 } })
			group({ { 7, 1 }, { 7, 2 }, { 7, 3 } })
			group({ { 9, 3 }, { 9, 4 } }, 0) -- of geos only: they are sources by themselves
			spotAt(9, 5)
			make()
			local sources = {}
			for _, i in ipairs(control.GROUNDS.bot.SOURCES) do
				sources[#sources + 1] = { world.grid:IndexToGrid(i) }
			end
			assert.same({ { 9, 1 }, { 1, 1 }, { 1, 5 }, { 7, 2 }, { 9, 5 } }, sources)
			assert.equal(20, control.GROUNDS.bot.paths)
		end)

		it(
			"has for a group its cell that is in a network, the closest to its middle, and no source out of them",
			function()
				map({ ".....", ".....", "..###" })
				group({ { 1, 1 }, { 4, 3 }, { 5, 3 }, { 3, 3 } }) -- its middle is 3.25, 2.5
				group({ { 5, 3 } })
				start(OURS, 4, 3)
				group({ { 2, 2 }, { 3, 2 }, { 5, 2 } })
				make()
				local sources = {}
				for _, i in ipairs(control.GROUNDS.bot.SOURCES) do
					sources[#sources + 1] = { world.grid:IndexToGrid(i) }
				end
				assert.same({ { 1, 1 }, { 3, 2 } }, sources)
			end
		)

		it("is of the shortest paths, where a diagonal step is longer than a straight one", function()
			open(7, 3)
			start(OURS, 1, 2)
			start(ENEMY, 7, 2)
			make()
			for X = 2, 6 do
				assert.equal(1, control:Passage(cell(X, 2), "bot"))
			end
		end)

		it("steps only where MapGM links the cells, of the mtype", function()
			map({ "..", ".." })
			cuts["bot " .. cell(1, 2) .. " " .. cell(2, 1)] = true
			start(OURS, 1, 2)
			start(ENEMY, 2, 1)
			make()
			assert.equal(2, control.GROUNDS.bot.paths)
			assert.same({ 1, 0 }, { control:Passage(cell(1, 1), "bot"), control:Passage(cell(2, 2), "bot") })
			assert.equal(0, control:Passage(cell(1, 1), "veh"))

			map({ "..", ".." })
			for _, pair in ipairs({ { cell(1, 2), cell(2, 1) }, { cell(1, 2), cell(1, 1) }, { cell(1, 2), cell(2, 2) } }) do
				cuts["bot " .. pair[1] .. " " .. pair[2]] = true
			end
			start(OURS, 1, 2)
			start(ENEMY, 2, 1)
			make()
			assert.equal(0, control.GROUNDS.bot.paths)
			assert.equal(2, control.GROUNDS.veh.paths)
		end)

		it("does not step to a cell out of the networks, where MapGM links it all the same", function()
			map({ "..", ".#" })
			joins["bot " .. cell(1, 2) .. " " .. cell(2, 2)] = true
			joins["bot " .. cell(2, 1) .. " " .. cell(2, 2)] = true
			start(OURS, 1, 2)
			start(ENEMY, 2, 1)
			make()
			assert.equal(2, control.GROUNDS.bot.paths)
			assert.equal(0, control:Passage(cell(2, 2), "bot"))
		end)

		it("is by the lowest index when two paths are as long", function()
			open(3, 4)
			start(OURS, 1, 1)
			start(ENEMY, 2, 3) -- by 1, 2 and by 2, 2: the same length both ways
			make()
			assert.equal(1, control:Passage(cell(1, 2), "bot"))
			assert.equal(0, control:Passage(cell(2, 2), "bot"))
		end)

		it("is nothing without paths", function()
			open(5, 5)
			start(OURS, 2, 2)
			make()
			for i = 1, world.grid.gridArea do
				assert.equal(0, control:Passage(i, "bot"))
				assert.equal(0, control:Flow(i, "bot"))
			end
			assert.same({}, control:Chokes("bot"))
		end)

		it("is not done without starts nor spots, and the rest is", function()
			open(5, 5)
			make()
			round()
			assert.same({}, control:Points())
		end)
	end)

	describe("the narrowness", function()
		it("is 1 over the width, in cells, of the narrowest line from side to side that a path can cross", function()
			map({
				"########",
				"...#....",
				"........",
				"........",
				"........",
				"########",
			})
			make()
			assert.near(1 / 3, control:Narrowness(cell(4, 3), "bot"), 1e-9)
			assert.near(1 / 3, control:Narrowness(cell(4, 5), "bot"), 1e-9)
			assert.near(1 / 4, control:Narrowness(cell(2, 3), "bot"), 1e-9)
			assert.equal(0, control:Narrowness(cell(4, 2), "bot"))
		end)

		it("counts the passable part of the cells, and of the ones at the sides", function()
			map({ "######", "444444", "......", "888888", "222222", "######" })
			make()
			assert.near(1 / 2.4, control:Narrowness(cell(3, 3), "bot"), 1e-6) -- 0.4 + 1 + 0.8 + 0.2
		end)

		it("has a flow of 1 at most, also when a path crosses a line more than once", function()
			open(6, 6)
			load()
			local GROUND = control.GROUNDS.bot
			for Z = 1, 6 do
				GROUND.PASSAGE:Set(cell(3, Z), 0.3)
				GROUND.LINE:Set(cell(3, Z), 2)
			end
			control:sumFlow(GROUND, { axis = 2, X = 3, Z = 1 })
			assert.same({ 1, 0 }, { GROUND.FLOW:Get(cell(3, 4)), GROUND.FLOW:Get(cell(2, 4)) })
		end)

		it("is never more than 1", function()
			map({ "......", "######", "666666", "######", "......" })
			make()
			assert.equal(1, control:Narrowness(cell(3, 3), "bot"))
		end)

		it("counts the diagonals by their length, and the edges of the map as walls", function()
			map({
				"...###",
				"....##",
				"#....#",
				"##....",
				"###...",
			})
			make()
			-- the line from 2, 3 to 4, 2 goes 2 cells: 2, 3 is open, 3, 2 too
			assert.near(12 / (2 * 17), control:Narrowness(cell(3, 2), "bot"), 1e-6)
			map({ "....", "....", "....", "...." })
			make()
			assert.near(1 / 4, control:Narrowness(cell(2, 2), "bot"), 1e-9)
		end)

		it("is nothing in a corner or at the end of a corridor: a path does not cross it", function()
			map({ "####", "...#", "####" })
			make()
			assert.equal(0, control:Narrowness(cell(1, 2), "bot"))
			assert.equal(1, control:Narrowness(cell(2, 2), "bot"))
			assert.equal(0, control:Narrowness(cell(3, 2), "bot"))
			open(8, 8)
			make()
			assert.near(12 / (8 * 17), control:Narrowness(cell(1, 1), "bot"), 1e-9) -- a path can turn there
		end)

		it("is there where a corridor turns", function()
			map({ "..###", "#..##", "##..#", "###.." }) -- a staircase
			make()
			for _, place in ipairs({ { 2, 1 }, { 2, 2 }, { 3, 2 }, { 3, 3 } }) do
				assert.is_true(control:Narrowness(cell(place[1], place[2]), "bot") >= 12 / 17 - 1e-6)
			end
		end)

		it("is nothing out of the networks, and of the ground of the mtype", function()
			map({ "....", "####", "....", "...." })
			ground("sub", { "....", "....", "....", "...." })
			make()
			assert.equal(0, control:Narrowness(cell(2, 2), "bot"))
			assert.equal(1, control:Narrowness(cell(2, 1), "bot"))
			assert.near(1 / 4, control:Narrowness(cell(2, 2), "sub"), 1e-9)
		end)
	end)

	describe("the ways", function()
		it("are the separate parts of the ring around the cell: none, one, two in a corridor", function()
			local ROWS = {}
			for Z = 1, 15 do
				ROWS[Z] = Z == 8 and string.rep(".", 15) or string.rep("#", 15)
			end
			map(ROWS)
			make()
			assert.equal(2, control:Ways(cell(8, 8), "bot"))
			assert.equal(1, control:Ways(cell(2, 8), "bot"))
			assert.same({ 0.25, 0 }, { control:Fan(cell(8, 8), "bot"), control:Fan(cell(2, 8), "bot") })

			open(15, 15)
			make()
			assert.equal(1, control:Ways(cell(8, 8), "bot"))
			assert.equal(1, control:Ways(cell(1, 1), "bot"))
			assert.equal(1, control:Ways(cell(1, 8), "bot"))
			open(5, 5)
			make()
			assert.same({ 0, 0 }, { control:Ways(cell(3, 3), "bot"), control:Fan(cell(3, 3), "bot") })
		end)

		it("are counted at every side of the ring, 6 cells away, and the best fan is of 5", function()
			local function star(places)
				local ROWS = {}
				for Z = 1, 15 do
					ROWS[Z] = string.rep("#", 15)
				end
				local function dig(X, Z)
					ROWS[Z] = string.sub(ROWS[Z], 1, X - 1) .. "." .. string.sub(ROWS[Z], X + 1)
				end
				for X = 3, 13 do
					for Z = 3, 13 do
						dig(X, Z)
					end
				end
				for _, place in ipairs(places) do
					dig(place[1], place[2])
				end
				map(ROWS)
				make()
				return control:Ways(cell(8, 8), "bot"), control:Fan(cell(8, 8), "bot")
			end
			assert.equal(0, (star({})))
			local corners = { { 2, 2 }, { 14, 2 }, { 14, 14 }, { 2, 14 } }
			for _, corner in ipairs(corners) do
				assert.equal(1, (star({ corner })))
			end
			for n = 3, 13 do
				assert.equal(1, (star({ { n, 2 } })))
				assert.equal(1, (star({ { n, 14 } })))
				assert.equal(1, (star({ { 2, n } })))
				assert.equal(1, (star({ { 14, n } })))
			end
			-- around a corner it is one way, also around the first one of the ring
			for _, corner in ipairs(corners) do
				local X, Z = corner[1], corner[2]
				local inX, inZ = X == 2 and 3 or 13, Z == 2 and 3 or 13
				assert.equal(1, (star({ corner, { inX, Z }, { X, inZ } })))
			end
			assert.same({ 2, 0.25 }, { star({ { 5, 2 }, { 7, 2 } }) })
			assert.same({ 5, 1 }, { star({ { 2, 5 }, { 14, 5 }, { 5, 2 }, { 9, 2 }, { 8, 14 } }) })
			local ways, fan = star({ { 2, 5 }, { 14, 5 }, { 5, 2 }, { 9, 2 }, { 8, 14 }, { 2, 10 } })
			assert.same({ 6, 1 }, { ways, fan })
		end)

		it("are of the network of the cell", function()
			local ROWS = {}
			for Z = 1, 15 do
				ROWS[Z] = (Z == 8 or Z == 12) and string.rep(".", 15) or string.rep("#", 15)
			end
			map(ROWS)
			make()
			assert.equal(2, control:Ways(cell(8, 8), "bot"))
			assert.equal(0, control:Ways(cell(8, 7), "bot"))
		end)
	end)

	it("has the same passage, flow and width as the definition, on maps made by chance", function()
		local seed = 7
		local function random(n)
			seed = (seed * 16807) % 2147483647
			return seed % n + 1
		end
		for _ = 1, 8 do
			local X, Z, ROWS = 6 + random(4), 5 + random(4), {}
			for row = 1, Z do
				ROWS[row] = ""
				for _ = 1, X do
					ROWS[row] = ROWS[row] .. (random(10) <= 3 and "#" or tostring(6 + random(3)))
				end
			end
			map(ROWS)
			for _ = 1, 6 do
				group({ { random(X), random(Z) } })
			end
			make()
			local paths = allPaths(control.GROUNDS.bot.SOURCES, "bot")
			assert.equal(#paths, control.GROUNDS.bot.paths)
			local total = math.max(1, #paths)
			for i = 1, world.grid.gridArea do
				local crossed = 0
				for _, path in ipairs(paths) do
					for n = 2, #path - 1 do
						crossed = crossed + (path[n] == i and 1 or 0)
					end
				end
				assert.near(crossed / total, control:Passage(i, "bot"), 1e-9)

				local least, flow = math.huge, 0
				local cellX, cellZ = world.grid:IndexToGrid(i)
				for _, axis in ipairs({ { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } }) do
					local dX, dZ = axis[1], axis[2]
					---@return boolean
					local function ahead(sX, sZ)
						local count = 0
						for aX = -1, 1 do
							for aZ = -1, 1 do
								if aX * sX + aZ * sZ > 0 and (aX - sX) ^ 2 + (aZ - sZ) ^ 2 <= 1 then
									count = count + (isOpen(cellX + aX, cellZ + aZ, "bot") and 1 or 0)
								end
							end
						end
						return count > 0
					end
					if isOpen(cellX, cellZ, "bot") and ahead(-dZ, dX) and ahead(dZ, -dX) then
						local line, width = { i }, control.GROUNDS.bot.PASSABLE:Get(i)
						for side = -1, 1, 2 do
							local n, last = 1, i
							while true do
								local nX, nZ = cellX + side * n * dX, cellZ + side * n * dZ
								if nX >= 1 and nZ >= 1 and nX <= sideX and nZ <= sideZ then
									width = width + control.GROUNDS.bot.PASSABLE:Get(cell(nX, nZ))
								end
								if not isOpen(nX, nZ, "bot") or not linked(nil, "bot", last, cell(nX, nZ)) then
									break
								end
								last = cell(nX, nZ)
								line[#line + 1] = last
								n = n + 1
							end
						end
						width = width * (dX * dZ ~= 0 and 17 / 12 or 1)
						if width < least - 1e-9 then
							least, flow = width, 0
							for _, path in ipairs(paths) do
								flow = flow + crossings(path, line, dX, dZ)
							end
						end
					end
				end
				assert.near(1 / math.max(1, least), control:Narrowness(i, "bot"), 1e-6)
				assert.near(math.min(1, flow / total), control:Flow(i, "bot"), 1e-6)
			end
		end
	end)

	describe("the height", function()
		it("is over the average of the cells around, 1 for the highest", function()
			open(12, 3)
			start(OURS, 1, 1)
			local TERRAIN = world.ally.mapgm.TERRAIN
			TERRAIN.HIGHEST:Set(cell(2, 2), 130) -- middle 70: 60 over the others, 15 cells around
			TERRAIN.HIGHEST:Set(cell(8, 2), 250) -- middle 130: 120 over the others, 21 cells around
			make()
			local first, second = 60 - 60 / 15, 120 - 120 / 21
			assert.near(1, control:Height(cell(8, 2)), 1e-9)
			assert.near(first / second, control:Height(cell(2, 2)), 1e-9)
			assert.equal(0, control:Height(cell(8, 1)))
			assert.equal(0, control:Height(cell(12, 1)))
		end)

		it("is 0 where nothing can be built, and where no builder arrives by land", function()
			map({ "....#...", "....#...", "....#..." })
			start(OURS, 1, 1)
			world.ally.mapgm.TERRAIN.HIGHEST:Set(cell(2, 2), 110)
			world.ally.mapgm.TERRAIN.HIGHEST:Set(cell(7, 2), 110)
			make()
			assert.equal(1, control:Height(cell(2, 2)))
			assert.equal(0, control:Height(cell(7, 2)))

			start(ENEMY, 8, 3)
			make()
			assert.is_true(control:Height(cell(7, 2)) > 0)
			world.ally.mapgm.BUILDABLE:Set(cell(7, 2), 0)
			make()
			assert.equal(0, control:Height(cell(7, 2)))
			world.ally.mapgm.BUILDABLE:Set(cell(7, 2), 0.2)
			make()
			assert.is_true(control:Height(cell(7, 2)) > 0)
		end)

		it("is of the cells that vehicles or bots reach, the other mtypes do not count", function()
			local function reached(mtype)
				map({ "....#...", "....#...", "....#..." })
				start(OURS, 1, 1)
				ground(mtype, { "........", "........", "........" })
				world.ally.mapgm.TERRAIN.HIGHEST:Set(cell(7, 2), 110)
				make()
				return control:Height(cell(7, 2)) > 0
			end
			assert.same({ true, true, false, false, false }, {
				reached("veh"),
				reached("bot"),
				reached("amp"),
				reached("hov"),
				reached("shp"),
			})
		end)

		it("is 0 on the walls, also with a start out of the networks", function()
			map({ "....#", "....#", "....#" })
			start(OURS, 5, 1)
			world.ally.mapgm.TERRAIN.HIGHEST:Set(cell(5, 2), 110)
			make()
			assert.equal(0, control:Height(cell(5, 2)))
		end)

		it("takes the water as ground", function()
			open(3, 3)
			start(OURS, 1, 1)
			local TERRAIN = world.ally.mapgm.TERRAIN
			for i = 1, 9 do
				TERRAIN.LOWEST:Set(i, -500)
				TERRAIN.HIGHEST:Set(i, -100)
			end
			TERRAIN.HIGHEST:Set(cell(2, 2), 18)
			make()
			assert.near(8, control.highest, 1e-9)
		end)

		it("is 0 everywhere on flat ground", function()
			open(4, 4)
			start(OURS, 1, 1)
			make()
			assert.same({ 0, 1 }, { control:Height(cell(2, 2)), control.highest })
		end)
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
			assert.equal(cell(2, 2), control:nearNetwork(GROUND, cell(3, 2)))
			assert.equal(cell(1, 1), control:nearNetwork(GROUND, cell(1, 1)))
			assert.equal(cell(2, 2), control:nearNetwork(GROUND, cell(3, 3)))
			assert.equal(cell(1, 1), control:nearNetwork(GROUND, cell(1, 2)))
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
			control:Update()
			assert.same({}, made)
			control:Update()
			assert.same({ "veh OURS" }, made)
			control:Update()
			assert.same({ "veh OURS", "bot OURS" }, made)
			for _ = 5, ROUND do
				control:Update()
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

	describe("Score", function()
		local NAMES = { "passage", "narrowness", "flow", "fan", "height", "resources", "position" }

		before_each(function()
			map(GAP)
			start(OURS, 2, 5)
			start(ENEMY, 18, 6)
			group({ { 10, 5 } }, 3)
			group({ { 2, 2 } }, 5)
			world.ally.mapgm.TERRAIN.HIGHEST:Set(cell(10, 5), 100)
			world.ally.mapgm.TERRAIN.HIGHEST:Set(cell(2, 8), 190)
			world.ally.ecoam.TEAM_LIST = { { ANCHOR = cell(2, 5) } }
			make()
			round()
		end)

		local function scores(i, mtype)
			return {
				passage = control:Passage(i, mtype),
				narrowness = control:Narrowness(i, mtype),
				flow = control:Flow(i, mtype),
				fan = control:Fan(i, mtype),
				height = control:Height(i),
				resources = control:Resources(i),
				position = control:Position(i, mtype),
			}
		end

		it("is each of the scores, by its weight", function()
			local gap = cell(10, 5)
			local VALUES = scores(gap, "bot")
			for _, name in ipairs(NAMES) do
				assert.is_true(VALUES[name] > 0, name)
				assert.is_true(VALUES[name] <= 1, name)
				assert.equal(VALUES[name], control:Score(gap, { [name] = 1 }, "bot"))
				assert.equal(VALUES[name] * 3, control:Score(gap, { [name] = 3 }, "bot"))
				assert.equal(-VALUES[name], control:Score(gap, { [name] = -1 }, "bot"))
			end
		end)

		it("is the sum of the ones that are asked", function()
			for _, i in ipairs({ cell(10, 5), cell(9, 4), cell(2, 2), cell(10, 1) }) do
				local VALUES = scores(i, "bot")
				local WEIGHTS, sum = {}, 0 ---@type table, number
				for n, name in ipairs(NAMES) do
					WEIGHTS[name] = n
					sum = sum + n * VALUES[name]
					assert.near(sum, control:Score(i, WEIGHTS, "bot"), 1e-9)
				end
			end
			assert.equal(0, control:Score(cell(10, 5), {}, "bot"))
			assert.equal(0, control:Score(cell(10, 5), { other = 1 }, "bot"))
		end)

		it("has the height and the resources for every mtype, or none", function()
			local gap = cell(10, 5)
			local WEIGHTS = { passage = 1, narrowness = 1, flow = 1, fan = 1, height = 1, resources = 1, position = 1 }
			local sum = control:Height(gap) + control:Resources(gap)
			assert.equal(sum, control:Score(gap, WEIGHTS, "air"))
			assert.equal(sum, control:Score(gap, WEIGHTS))
		end)

		it("is in the points: for a group the scores of its cell, for every mtype that gets there", function()
			local POINT = control:Points()[1]
			assert.same({ "group", cell(10, 5) }, { POINT.kind, POINT.INDEX })
			for _, mtype in ipairs(MTYPES) do
				assert.same(scores(cell(10, 5), mtype), POINT.SCORES[mtype])
				assert.equal(cell(10, 5), POINT.ENTRY[mtype])
			end
			world.ally.ecoam.TEAM_LIST = { { ANCHOR = cell(6, 2) } }
			round()
			round()
			assert.same(scores(cell(10, 5), "veh"), POINT.SCORES.veh)
		end)
	end)

	describe("Points", function()
		it("are the groups and the geos from the start, and then the chokes", function()
			map(GAP)
			start(OURS, 2, 5)
			start(ENEMY, 18, 5)
			local GROUP = group({ { 2, 2 }, { 3, 2 }, { 4, 2 } })
			local geo = spotAt(18, 8)
			local lost = spotAt(18, 9)
			lost.x = -10
			load()
			local POINTS = control:Points()
			assert.equal(2, #POINTS)
			assert.same({ "group", "geo" }, { POINTS[1].kind, POINTS[2].kind })
			assert.equal(GROUP, POINTS[1].GROUP)
			assert.same({ GROUP.SPOTS, GROUP.CELLS, GROUP.POS }, { POINTS[1].SPOTS, POINTS[1].CELLS, POINTS[1].POS })
			assert.same({ cell(3, 2), cell(18, 8) }, { POINTS[1].INDEX, POINTS[2].INDEX })
			assert.same({ { geo }, { cell(18, 8) }, geo }, { POINTS[2].SPOTS, POINTS[2].CELLS, POINTS[2].POS })
			make()
			assert.equal("choke", control:Points()[3].kind)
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

		it("have for a choke the territory and the threat for who passes there", function()
			map(GAP)
			start(OURS, 2, 5)
			start(ENEMY, 18, 5)
			make()
			local gap = cell(10, 5)
			threat["tank " .. gap], threat["sub " .. gap], threat["ship " .. gap] = 100, 200, 300
			territory["G " .. gap], territory["S " .. gap], territory["W " .. gap] = "ours", "enemy", "contested"
			round()
			local list = {}
			for _, mtype in ipairs({ "veh", "sub", "shp" }) do
				local CHOKE = control:Chokes(mtype)[1]
				list[#list + 1] = { CHOKE.territory, CHOKE.threat }
			end
			assert.same({ { "ours", 100 }, { "enemy", 200 }, { "contested", 300 } }, list)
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

	it("works in turns: so many cells or lines, and so many paths", function()
		open(40, 40)
		start(OURS, 2, 2)
		for n = 1, 12 do
			group({ { n * 3, 20 } })
		end
		load()
		local counts = {}
		for _, name in ipairs({ "height", "link", "measure", "countWays", "countPaths", "sumFlow", "chokes" }) do
			local method = control[name]
			control[name] = function(...)
				counts[name] = (counts[name] or 0) + 1
				return method(...)
			end
		end
		local most, sums = {}, {}
		while not control.ready do
			counts = {}
			control:Update()
			local names = 0
			for name, count in pairs(counts) do
				names = names + 1
				most[name] = math.max(most[name] or 0, count)
				sums[name] = (sums[name] or 0) + count
			end
			assert.is_true(names <= 1)
		end
		assert.same({
			height = 600,
			link = 1600,
			measure = 200,
			countWays = 600,
			countPaths = 4,
			sumFlow = 200,
			chokes = 1,
		}, most)
		assert.same({
			height = 1600,
			link = 1600 * 6,
			measure = (6 * 40 - 2) * 6,
			countWays = 1600 * 6,
			countPaths = 13 * 6,
			sumFlow = (6 * 40 - 2) * 6,
			chokes = 6,
		}, sums)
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

	it("draws only when asked: the passage of a mtype, and its points", function()
		map(GAP)
		ground("veh", { "..................." })
		start(OURS, 2, 5)
		start(ENEMY, 18, 5)
		group({ { 2, 5 } })
		spotAt(18, 5)
		make()
		round()
		assert.same({}, world.drawings)

		control.drawDebug = true
		round()
		local cells, points = 0, {}
		for _, drawing in ipairs(world.drawings) do
			if drawing[1] == "DrawRectangle" then
				cells = cells + 1
				assert.equal(20, drawing[7])
			elseif drawing[1] == "DrawPoint" then
				points[#points + 1] = { drawing[4], drawing[5] }
			end
		end
		assert.same({ "EraseAll", 20 }, world.drawings[1])
		assert.equal(15, cells) -- of the row from the start to the other, without the ends
		assert.same({
			{ "group neutral threat 0", 20 },
			{ "geo neutral threat 0", 20 },
			{ "choke neutral threat 0", 20 },
		}, points)
	end)
end)
