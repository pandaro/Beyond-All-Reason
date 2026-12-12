---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local ENEMY, ALLY = SgoAlly.ENEMY_TEAM, SgoAlly.ALLY
local SIDE = 20 -- 20 x 20 cells
local ROUND = 20
local REACH = 6
local OURS, ALLIED = 1, 2 -- the teams of the alliance: the second is of SGO only in some tests

describe("SGO EcoAM", function()
	local ecoam ---@type table
	local enemyam ---@type table
	local world ---@type table
	local blobs ---@type table[] the mobile blobs of the layer G
	local territory ---@type table<integer, string?> the cells that are not neutral
	local threat ---@type table<integer, number?>
	local networks ---@type table<string, integer?> mtype, space, cell: the ones that are not 1
	local SCHEMES ---@type table[]

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	-- the world before EcoAM: nothing to build on, no spots, the enemy starts in 1, 1
	before_each(function()
		enemyam, world = SgoAlly.new("enemy_am", "EnemyAM", SIDE, SIDE)
		world.env.Game.extractorRadius = 120 -- of the maps of the series
		blobs, territory, threat, networks = {}, {}, {}, {}
		local ally = world.ally
		ally.mapgm.BUILDABLE = world.grid:NewDense()
		ally.mapgm.NetworkAt = function(_, mtype, i)
			return networks[mtype .. " " .. i] or 1
		end
		ally.mapgm.metalMap = false
		ally.mapgm.SPOT_GROUPS = {}
		ally.mapgm.RESOURCES = world.grid:NewLayer(function(CELL)
			CELL.METALS, CELL.GEOS = {}, {}
		end)
		ally.alliesam = SgoAlly.register(world, { OURS, ALLIED })
		ally.blobsam = {
			Blobs = function(_, kind)
				return kind == "G" and blobs or {}
			end,
		}
		ally.threatam.ThreatFor = function(_, UNIT, i)
			return UNIT.name == "armck" and threat[i] or 0
		end
		ally.controlam = SgoAlly.withPlaces(world, ally, {
			VERSION = setmetatable({}, {
				__index = function(_, class) -- what is in the cells
					local list = {}
					for i, state in pairs(class == "G" and territory or {}) do
						list[#list + 1] = i .. state
					end
					table.sort(list)
					return table.concat(list, " ")
				end,
			}),
			TerritoryAt = function(_, class, i)
				return class == "G" and territory[i] or "neutral"
			end,
			IsHostile = function(_, class, i)
				return class == "G" and (territory[i] == "enemy" or territory[i] == "contested")
			end,
			Count = function(_, class, state)
				local count = 0
				for _, name in pairs(territory) do
					count = count + (class == "G" and name == state and 1 or 0)
				end
				return count
			end,
		})
		world.starts[ENEMY] = world.grid.CELLS[cell(1, 1)].POS
		world.env.shard_include("eco_lists")
		SCHEMES = world.env.EcoLists -- EcoAM reads another copy
	end)

	local function buildable(X, Z, room)
		world.ally.mapgm.BUILDABLE:Set(cell(X, Z), room or 1)
	end

	local function rectangle(X1, Z1, X2, Z2)
		for X = X1, X2 do
			for Z = Z1, Z2 do
				buildable(X, Z)
			end
		end
	end

	local function start(teamId, X, Z)
		world.starts[teamId] = world.grid.CELLS[cell(X, Z)].POS
	end

	local function load() -- EcoAM, on the world as it is
		ecoam = SgoAlly.add(world, "eco_am", "EcoAM")
	end

	local function turns(count)
		for _ = 1, count do
			world:turn(ecoam)
		end
	end

	local function round()
		turns(ROUND)
	end

	local function kinds(teamId)
		local list = {}
		for n, NUCLEUS in ipairs(ecoam:Nuclei(teamId or OURS)) do
			list[n] = NUCLEUS.kind
		end
		return list
	end

	-- the nucleus of a kind, the n-th
	---@param n integer?
	---@param teamId integer?
	local function nucleus(kind, n, teamId)
		n = n or 1
		for _, NUCLEUS in ipairs(ecoam:Nuclei(teamId or OURS)) do
			if NUCLEUS.kind == kind then
				n = n - 1
				if n == 0 then
					return NUCLEUS
				end
			end
		end
	end

	local function at(NUCLEUS)
		return NUCLEUS and { world.grid:IndexToGrid(NUCLEUS.INDEX) }
	end

	-- no cell is of two nuclei, but the lab of two of the same team and the nanos of its T2 over its T1, and CellRole says
	-- what the nuclei say
	local function assertCells()
		local owner, role = {}, {}
		for teamId = OURS, ALLIED do
			for _, NUCLEUS in ipairs(ecoam:Nuclei(teamId)) do
				for n, i in ipairs(NUCLEUS.CELLS) do
					local letter = NUCLEUS.LETTERS[n]
					if owner[i] then
						assert.same({ teamId, letter }, { owner[i], role[i] })
						assert.is_true(letter == "L" or letter == "N" and NUCLEUS.kind == "T2" or NUCLEUS.kind == "T1")
					end
					owner[i], role[i] = teamId, letter
				end
			end
		end
		for i = 1, world.grid.gridArea do
			assert.same({ role[i], owner[i] }, { ecoam:CellRole(i) })
		end
	end

	-- the cells of a layout turned (0 to 3 quarters) and mirrored, as X, Z, letter around the cell X, Z: the first L or N
	local function placed(ROWS, quarters, mirror, X, Z)
		local CELLS, centre = {}, nil
		for _, letter in ipairs({ "N", "L" }) do
			for row = #ROWS, 1, -1 do
				for column = #ROWS[row], 1, -1 do
					if string.sub(ROWS[row], column, column) == letter then
						centre = { column, row }
					end
				end
			end
		end
		for row = 1, #ROWS do
			for column = 1, #ROWS[row] do
				local letter = string.sub(ROWS[row], column, column)
				local dX, dZ = column - centre[1], row - centre[2]
				if mirror then
					dX = -dX
				end
				for _ = 1, quarters do
					dX, dZ = dZ, -dX
				end
				if letter ~= "X" then
					CELLS[#CELLS + 1] = { X + dX, Z + dZ, letter }
				end
			end
		end
		return CELLS
	end

	local function eachPlaced(visit) -- every layout, every way: visit(SCHEME, the cells around 10, 10)
		for _, SCHEME in ipairs(SCHEMES) do
			for quarters = 0, 3 do
				for _, mirror in ipairs({ false, true }) do
					visit(SCHEME, placed(SCHEME.ROWS, quarters, mirror, 10, 10))
				end
			end
		end
	end

	local function onlyBuildable(CELLS) -- only these cells, but the n-th of them
		world.ally.mapgm.BUILDABLE:Clear()
		for _, CELL in ipairs(CELLS) do
			buildable(CELL[1], CELL[2])
		end
	end

	local function isOf(NUCLEUS, SCHEME)
		return table.concat(NUCLEUS.SCHEME.ROWS, "/") == table.concat(SCHEME.ROWS, "/")
	end

	it("is an ally module named ecoam", function()
		load()
		assert.same({ "EcoAM", "ecoam", "ally" }, { ecoam:Name(), ecoam:internalName(), ecoam:Scope() })
	end)

	it("does a step every Schedule.STEP frames, whatever the period of its turns", function()
		load()
		assert.equal(57, world.env.Schedule.STEP) -- a turn of the 8v8 before the calendar
		local stepsAt = SgoAlly.stepsAt
		assert.same({ 1, 1, 1 }, stepsAt(world, ecoam, { 0, 57, 114 })) -- the 8v8 before the calendar: as then
		assert.same({ 0, 0, 0, 1, 0, 0, 0, 1 }, stepsAt(world, ecoam, { 129, 144, 159, 174, 189, 204, 219, 234 }))
		assert.same({ 2, 3, 3 }, stepsAt(world, ecoam, { 384, 534, 684 })) -- every 150 frames
	end)

	it("knows nothing of a team that is not of SGO, or before its first turn", function()
		rectangle(8, 8, 14, 14)
		start(OURS, 10, 10)
		start(ALLIED, 12, 12)
		load()
		assert.same({ {}, {} }, { ecoam:Nuclei(OURS), ecoam:MetalFields(OURS) })
		round()
		assert.is_true(#ecoam:Nuclei(OURS) > 0)
		assert.same({ {}, {} }, { ecoam:Nuclei(ALLIED), ecoam:MetalFields(ALLIED) })
		assert.same({ {}, {} }, { ecoam:Nuclei(7), ecoam:MetalFields(7) })
	end)

	describe("regions", function()
		it("are the cells with room enough, joined in diagonal, with their area and centre", function()
			rectangle(2, 2, 3, 3)
			buildable(4, 4)
			buildable(5, 4, 0.75)
			buildable(10, 10, 0.8)
			load()
			local REGIONS = ecoam:Regions()

			assert.equal(2, #REGIONS)
			assert.same({ 5, 1 }, { REGIONS[1].area, REGIONS[2].area })
			assert.same({ cell(10, 10) }, REGIONS[2].CELLS)
			assert.near((2 * 384 + 2 * 640 + 896) / 5, REGIONS[1].POS.x, 1e-9)
			assert.near((2 * 384 + 2 * 640 + 896) / 5, REGIONS[1].POS.z, 1e-9)
		end)

		it("are none where there is no room", function()
			load()
			assert.same({}, ecoam:Regions())
		end)
	end)

	describe("layouts", function()
		it("are lists of letters around a lab or nanos, T1 of 6 to 8 cells, and none is there twice", function()
			load()
			local seen, scores = {}, {}
			eachPlaced(function(SCHEME, CELLS)
				local list = {}
				for n, CELL in ipairs(CELLS) do
					assert.truthy(string.find("LNEAC", CELL[3], 1, true))
					list[n] = table.concat(CELL, " ")
				end
				table.sort(list)
				local key = table.concat(list, ",")
				assert.is_true(seen[key] == nil or seen[key] == SCHEME)
				seen[key] = SCHEME
				if SCHEME.kind == "T1" then
					assert.is_true(#CELLS >= 6 and #CELLS <= 8)
					scores[#CELLS] = scores[#CELLS] or {}
					scores[#CELLS][SCHEME.score] = true
				end
			end)
			assert.same({ { [100] = true }, { [90] = true, [85] = true } }, { scores[8], scores[7] })
			assert.same({ [80] = true, [75] = true, [70] = true }, scores[6])
		end)

		it("are of T1 for every ring with a side and at most two other cells left out", function()
			load()
			local ring = { { -1, -1 }, { 0, -1 }, { 1, -1 }, { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 } }
			local function score(out) -- the ones of the ring that are left out
				onlyBuildable({ { 10, 10 } })
				for n, place in ipairs(ring) do
					if not out[n] then
						buildable(10 + place[1], 10 + place[2])
					end
				end
				load()
				return ecoam:LabScore(cell(10, 10))
			end
			for a = 2, 8, 2 do
				assert.equal(100, score({ [a] = true }))
				for b = 1, 8 do
					for c = 1, 8 do
						local left = 100
						for n = 1, 8 do
							if n ~= a and (n == b or n == c) then
								left = left - (n % 2 == 0 and 15 or 10)
							end
						end
						assert.equal(left, score({ [a] = true, [b] = true, [c] = true }))
					end
				end
			end
			assert.equal(0, score({ [2] = true, [1] = true, [3] = true, [4] = true }))
		end)

		it("have every variant once", function()
			load()
			local count, seen = { T1 = 0, T2 = 0, ADVANCED = 0 }, {}
			eachPlaced(function(SCHEME, CELLS)
				local list = {}
				for n, CELL in ipairs(CELLS) do
					list[n] = table.concat(CELL, " ")
				end
				table.sort(list)
				local key = table.concat(list, ",")
				count[SCHEME.kind] = count[SCHEME.kind] + (seen[key] and 0 or 1)
				seen[key] = true
			end)
			for kind, expected in pairs(count) do
				assert.equal(expected, #ecoam.VARIANTS[kind])
			end
		end)

		it("are found turned and mirrored in every way, and take their cells", function()
			eachPlaced(function(SCHEME, CELLS)
				onlyBuildable(CELLS)
				start(OURS, SCHEME.kind == "ADVANCED" and 14 or 10, 10)
				load()
				round()

				local NUCLEUS = nucleus(SCHEME.kind)
				assert.is_truthy(NUCLEUS, SCHEME.ROWS[1])
				assert.is_true(isOf(NUCLEUS, SCHEME))
				assert.same({ SCHEME.score, #CELLS }, { NUCLEUS.score, #NUCLEUS.CELLS })
				for _, CELL in ipairs(CELLS) do
					local letter, teamId = ecoam:CellRole(cell(CELL[1], CELL[2]))
					if letter == "A" or letter == "C" then
						letter = CELL[3] -- A N C and C N A are in the same cells
					end
					assert.same({ CELL[3], OURS }, { letter, teamId })
				end
				assertCells()
			end)
		end)

		it("are not where a cell of them is not to build on", function()
			eachPlaced(function(SCHEME, CELLS)
				for n, CELL in ipairs(CELLS) do
					onlyBuildable(CELLS)
					buildable(CELL[1], CELL[2], 0.75)
					start(OURS, SCHEME.kind == "ADVANCED" and 14 or 10, 10)
					load()
					round()
					for _, NUCLEUS in ipairs(ecoam:Nuclei(OURS)) do
						assert.is_false(isOf(NUCLEUS, SCHEME), SCHEME.ROWS[1] .. " " .. n)
					end
				end
			end)
		end)

		it("are not where a cell of them is of the enemy or contested", function()
			eachPlaced(function(SCHEME, CELLS)
				onlyBuildable(CELLS)
				start(OURS, SCHEME.kind == "ADVANCED" and 14 or 10, 10)
				territory[cell(CELLS[1][1], CELLS[1][2])] = #CELLS % 2 == 0 and "enemy" or "contested"
				load()
				round()
				for _, NUCLEUS in ipairs(ecoam:Nuclei(OURS)) do
					assert.is_false(isOf(NUCLEUS, SCHEME))
				end
				territory = {}
			end)
		end)

		it("are not across the edges of the map", function()
			rectangle(1, 1, SIDE, SIDE)
			for _, place in ipairs({ { 1, 10 }, { SIDE, 10 }, { 10, 1 }, { 10, SIDE }, { 1, 1 }, { SIDE, SIDE } }) do
				start(OURS, place[1], place[2])
				load()
				round()
				local inside = (place[1] == 1 or place[1] == SIDE) and (place[2] == 1 or place[2] == SIDE)
				assert.equal(inside and 0 or 80, ecoam:LabScore(cell(place[1], place[2]), OURS))
				for _, NUCLEUS in ipairs(ecoam:Nuclei(OURS)) do
					for n, i in ipairs(NUCLEUS.CELLS) do
						local X, Z = world.grid:IndexToGrid(i)
						local firstX, firstZ = world.grid:IndexToGrid(NUCLEUS.CELLS[1])
						assert.is_true(math.abs(X - firstX) <= 2 and math.abs(Z - firstZ) <= 2, n)
					end
				end
				assertCells()
			end
		end)
	end)

	describe("nuclei", function()
		it("are the best T1, then the first T2, then the advanced ones", function()
			rectangle(5, 5, 15, 15)
			start(OURS, 10, 10)
			load()
			turns(3)
			assert.same({ "T1" }, kinds())
			turns(1)
			assert.same({ "T1", "T2" }, kinds())
			turns(1)
			assert.same({ "T1", "T2", "ADVANCED" }, kinds())
			round()

			assert.equal(100, nucleus("T1").score)
			assert.same({ "LNE" }, nucleus("T2").SCHEME.ROWS)
			assert.same({ { 10, 10 }, { 10, 10 } }, { at(nucleus("T1")), at(nucleus("T2")) })
			for n, kind in ipairs(kinds()) do
				assert.equal(n > 2, kind == "ADVANCED")
			end
			assertCells()
		end)

		it("are advanced even without room around the lab, and without a T1 the T2 has its layouts", function()
			buildable(10, 10)
			buildable(11, 10)
			buildable(10, 11)
			buildable(11, 11)
			rectangle(13, 8, 15, 10)
			start(OURS, 10, 10)
			load()
			round()

			assert.same({ "T2", "ADVANCED" }, kinds())
			assert.same({ "LN", "NE" }, nucleus("T2").SCHEME.ROWS)
			assert.same({ 14, 9 }, at(nucleus("ADVANCED")))
		end)

		it("have only one T2, and of two layouts as good the first one", function()
			world.starts[ENEMY] = nil
			rectangle(10, 10, 12, 10)
			rectangle(10, 11, 10, 12)
			buildable(11, 11)
			start(OURS, 10, 10)
			load()
			round()
			assert.same({ "T2" }, kinds())
			assert.same({ "LNE" }, nucleus("T2").SCHEME.ROWS)

			world.ally.mapgm.BUILDABLE:Clear()
			rectangle(10, 10, 12, 10)
			rectangle(10, 11, 10, 12)
			load()
			round()
			assert.equal(1, #kinds())
		end)

		it("have the first of the variants that are as good", function()
			world.starts[ENEMY] = nil
			rectangle(9, 9, 11, 11)
			start(OURS, 10, 10)
			load()
			round()
			assert.same({}, { ecoam:CellRole(cell(10, 9)) }) -- as it is written
		end)

		it("are none for a team without a place", function()
			rectangle(1, 1, SIDE, SIDE)
			load()
			round()
			assert.same({}, kinds())
		end)

		it("are as many advanced ones as there is room for, within the distance from the anchor", function()
			rectangle(1, 1, SIDE, SIDE)
			start(OURS, 10, 10)
			load()
			round()
			round()
			local count = 0
			for _, NUCLEUS in ipairs(ecoam:Nuclei(OURS)) do
				local X, Z = world.grid:IndexToGrid(NUCLEUS.INDEX)
				assert.is_true(math.abs(X - 10) <= REACH and math.abs(Z - 10) <= REACH)
				count = count + (NUCLEUS.kind == "ADVANCED" and 1 or 0)
			end
			assert.is_true(count >= 12)
			assertCells()

			local known = #ecoam:Nuclei(OURS)
			round()
			assert.equal(known, #ecoam:Nuclei(OURS))
		end)

		it("are at the distance and not over it", function()
			start(OURS, 10, 10)
			rectangle(15, 9, 17, 11)
			load()
			round()
			assert.same({ 16, 10 }, at(nucleus("ADVANCED")))

			world.ally.mapgm.BUILDABLE:Clear()
			rectangle(17, 9, 19, 11)
			load()
			round()
			assert.same({}, kinds())
		end)

		it("are rows only for a team without modules, and then as many as there is room for", function()
			start(OURS, 10, 10)
			rectangle(12, 9, 12, 11)
			rectangle(8, 9, 8, 11)
			load()
			round()
			assert.same({ { "ANC" }, { "ANC" } }, {
				nucleus("ADVANCED", 1).SCHEME.ROWS,
				nucleus("ADVANCED", 2).SCHEME.ROWS,
			})
			assert.equal(2, #kinds())

			rectangle(6, 8, 8, 10)
			load()
			round()
			assert.equal(1, #kinds())
			assert.equal(40, nucleus("ADVANCED").score)
			assertCells()
		end)

		it("have what was true when they were chosen", function()
			start(OURS, 10, 10)
			rectangle(13, 8, 15, 10)
			load()
			round()
			local NUCLEUS = nucleus("ADVANCED") ---@type any
			assert.equal(12, NUCLEUS.front) -- from 1, 1 to 13
			assert.near(256 * math.sqrt(17), NUCLEUS.base, 0.01)
			assert.same({ 40, "ADVANCED", 9 }, { NUCLEUS.score, NUCLEUS.kind, #NUCLEUS.CELLS })
		end)

		it("of two teams never have a cell in common, and the teams choose in turns", function()
			world.ally.AIs[2] = { id = ALLIED }
			rectangle(1, 1, SIDE, SIDE)
			start(OURS, 8, 10)
			start(ALLIED, 12, 10)
			load()
			turns(4)
			assert.same({ { "T1" }, { "T1" } }, { kinds(OURS), kinds(ALLIED) })
			turns(2)
			assert.same({ { "T1", "T2" }, { "T1", "T2" } }, { kinds(OURS), kinds(ALLIED) })
			turns(2)
			assert.same({ 3, 3 }, { #kinds(OURS), #kinds(ALLIED) })
			round()
			round()
			assertCells()
		end)

		it("of two teams with the same start have not the same lab", function()
			world.ally.AIs[2] = { id = ALLIED }
			rectangle(1, 1, SIDE, SIDE)
			start(OURS, 10, 10)
			start(ALLIED, 10, 10)
			load()
			round()
			assert.equal("T1", kinds(OURS)[1])
			assert.equal("ADVANCED", kinds(ALLIED)[1])
			assertCells()
		end)
	end)

	describe("the place of an advanced nucleus", function()
		-- two places, 5 cells to the left and to the right of the anchor
		local function twoPlaces()
			start(OURS, 10, 10)
			rectangle(4, 9, 6, 11)
			rectangle(14, 9, 16, 11)
		end

		local function first()
			load()
			turns(3)
			return at(nucleus("ADVANCED"))
		end

		it("is the farthest from the start of the enemies, when nothing is known", function()
			twoPlaces()
			assert.same({ 15, 10 }, first())
			world.starts[ENEMY] = world.grid.CELLS[cell(SIDE, 1)].POS
			assert.same({ 5, 10 }, first())
		end)

		-- a building of the enemies in X, Z, seen
		local function building(X, Z)
			world:place(20, "mex", ENEMY, cell(X, Z))
			enemyam:UnitEnteredLos(20, ENEMY, ALLY, world.ids.mex)
		end

		it("does not care of our own starts, nor of the one of gaia", function()
			twoPlaces()
			world.starts[ALLIED] = world.grid.CELLS[cell(SIDE, 10)].POS
			world.starts[SgoAlly.GAIA_TEAM] = world.grid.CELLS[cell(SIDE, 10)].POS
			assert.same({ 15, 10 }, first())
		end)

		it("is far from the start of the enemies too until a building of them is known", function()
			twoPlaces()
			start(ENEMY, 3, 10)
			blobs = { { CELLS = { cell(13, 3) } } } -- 1 cell from the left place, 6 from the right one
			territory = { [cell(13, 4)] = "enemy" }
			assert.same({ 15, 10 }, first())
			building(20, 20)
			assert.same({ 5, 10 }, first())

			enemyam:UnitDead(world:engineUnit(20))
			assert.same({ 15, 10 }, first())
		end)

		it("does not add our cells to the ones of the enemy", function()
			twoPlaces()
			building(13, 3)
			territory = { [cell(13, 3)] = "enemy", [cell(3, 10)] = "ours" }
			assert.same({ 5, 10 }, first())
		end)

		it("does not remember the front of before", function()
			building(1, 20)
			blobs = { { CELLS = { cell(3, 10) } } }
			twoPlaces()
			load()
			turns(3)
			assert.same({ 15, 10 }, at(nucleus("ADVANCED")))
			blobs = { { CELLS = { cell(13, 3) } } }
			world:place(30, "lab", OURS, cell(10, 11))
			turns(ROUND)
			assert.same({ 5, 10 }, at(nucleus("ADVANCED")))
		end)

		it("is the farthest from the cells of the enemy, the contested ones, and not from ours", function()
			world.starts[ENEMY] = nil
			for _, state in ipairs({ "enemy", "contested" }) do
				territory = {}
				twoPlaces()
				territory[cell(SIDE, 10)] = state
				assert.same({ 5, 10 }, first())
				territory = { [cell(SIDE, 10)] = "ours", [cell(1, 10)] = state }
				assert.same({ 15, 10 }, first())
			end
		end)

		it("is the farthest from the buildings of the enemy", function()
			twoPlaces()
			building(18, 10)
			assert.same({ 5, 10 }, first())
		end)

		it("is by the cell that is closest to the front", function()
			world.starts[ENEMY] = nil
			start(OURS, 10, 10)
			rectangle(4, 9, 6, 11) -- the nanos 5 cells from the front, the closest cell 4
			rectangle(13, 9, 15, 9)
			rectangle(13, 10, 15, 11)
			blobs = { { CELLS = { cell(5, 5) } }, { CELLS = { cell(19, 10) } } }
			assert.same({ 14, 10 }, first()) -- 4 cells too, and closer to the anchor
			blobs = { { CELLS = { cell(5, 4) } }, { CELLS = { cell(19, 10) } } }
			assert.same({ 5, 10 }, first())
		end)

		it("is the closest to the anchor, of the ones as far from the front", function()
			start(OURS, 10, 10)
			rectangle(14, 4, 16, 16)
			blobs = { { CELLS = {} } }
			for Z = 1, SIDE do
				blobs[1].CELLS[Z] = cell(1, Z)
			end
			assert.same({ 15, 10 }, first())
		end)

		it("is behind the lab if there is room there, and where there is room if not", function()
			start(ENEMY, SIDE, 10)
			twoPlaces()
			assert.same({ 5, 10 }, first())
			territory[cell(4, 9)] = "enemy"
			building(20, 10)
			assert.same({ 15, 10 }, first())
			assert.equal(40, nucleus("ADVANCED").score) -- not the row that fits behind
		end)

		it("is the closest to the anchor when there is no enemy", function()
			twoPlaces()
			buildable(13, 9)
			buildable(13, 10)
			buildable(13, 11)
			world.starts[ENEMY] = nil
			assert.same({ 14, 10 }, first())
			assert.equal(SIDE, nucleus("ADVANCED").front)
		end)

		it("is in the network of the anchor, for the builders of the team", function()
			start(ENEMY, 1, 10)
			twoPlaces()
			networks["amp " .. cell(16, 11)] = 2
			assert.same({ 5, 10 }, first())
			networks["amp " .. cell(4, 9)] = 0
			assert.equal(10, (first() and nucleus("ADVANCED").score)) -- a row, in the other cells

			networks = { ["amp " .. cell(10, 10)] = 2 }
			assert.is_nil(first())
			networks = { ["amp " .. cell(10, 10)] = 0 } -- no one can say
			assert.same({ 15, 10 }, first())
		end)

		it("is in the network of the builders that the lab makes, when there is one", function()
			start(ENEMY, 1, 10)
			twoPlaces()
			networks["bot " .. cell(16, 11)] = 2
			assert.same({ 15, 10 }, first())
			world:place(30, "lab", OURS, cell(10, 10))
			assert.same({ 5, 10 }, first())
			world:place(30, "shipyard", OURS, cell(10, 10)) -- no builder that moves
			assert.same({ 15, 10 }, first())
			networks["shp " .. cell(10, 10)] = 2
			assert.same({ 15, 10 }, first())
		end)

		it("is looked for again when the builders of the team change", function()
			rectangle(14, 9, 16, 11)
			start(OURS, 10, 10)
			for X = 14, 16 do
				for Z = 9, 11 do
					networks["amp " .. cell(X, Z)] = 2
				end
			end
			assert.is_nil(first())
			world:place(30, "lab", OURS, cell(10, 10))
			round()
			assert.same({ 15, 10 }, at(nucleus("ADVANCED")))

			world.units[30] = nil
			networks = {}
			round()
			assert.equal("bot", ecoam.TEAMS[OURS].mtype)
		end)

		it("is by the front of the round, also when it changes", function()
			building(1, 1)
			twoPlaces()
			load()
			round()
			assert.same({ { 15, 10 }, { 5, 10 } }, { at(nucleus("ADVANCED", 1)), at(nucleus("ADVANCED", 2)) })
			assert.same({ 13, 8 }, { nucleus("ADVANCED", 1).front, nucleus("ADVANCED", 2).front })

			territory[cell(15, 9)] = "enemy"
			round()
			assert.same({ { 5, 10 } }, { at(nucleus("ADVANCED", 1)) })
			territory = { [cell(20, 20)] = "enemy" }
			round()
			assert.same({ 15, 10 }, at(nucleus("ADVANCED", 2)))
			assert.equal(9, nucleus("ADVANCED", 2).front)
		end)
	end)

	describe("a chosen nucleus", function()
		before_each(function()
			rectangle(5, 5, 15, 15)
			start(OURS, 10, 10)
			load()
			round()
		end)

		local function list()
			local copy = {}
			for n, NUCLEUS in ipairs(ecoam:Nuclei(OURS)) do
				copy[n] = NUCLEUS
			end
			return copy
		end

		it("stays when the front moves, and when its cells become ours", function()
			local before = list()
			blobs = { { CELLS = { cell(15, 15), cell(10, 10) } } }
			territory = { [cell(10, 10)] = "ours", [cell(20, 20)] = "enemy", [cell(19, 20)] = "contested" }
			round()
			assert.same(before, list())
			territory = {}
			round()
			assert.same(before, list())
		end)

		it("goes away when a cell of it becomes of the enemy or contested, and only it", function()
			for _, state in ipairs({ "enemy", "contested" }) do
				local lost = nucleus("ADVANCED", 2)
				local count = #ecoam:Nuclei(OURS)
				territory[lost.CELLS[9]] = state
				turns(1)
				assert.equal(count - 1, #ecoam:Nuclei(OURS))
				for _, NUCLEUS in ipairs(list()) do
					assert.is_true(NUCLEUS ~= lost)
				end
				assert.same({}, { ecoam:CellRole(lost.INDEX) })
				assertCells()
				territory = {}
				turns(ROUND - 1)
				round()
				assert.equal(count, #ecoam:Nuclei(OURS)) -- another one, when the cells are free again
				assertCells()
			end
		end)

		it("keeps the lab when the other nucleus with it goes away, and the team takes another one", function()
			local first, second = nucleus("T1"), nucleus("T2")
			territory[first.CELLS[1]] = "enemy"
			turns(1)
			assert.is_nil(nucleus("T1"))
			assert.same({ "L", OURS }, { ecoam:CellRole(cell(10, 10)) })
			assertCells()
			turns(ROUND - 1)
			assert.is_true(nucleus("T1").score < 100)
			assert.equal(second, nucleus("T2"))
			assertCells()

			territory = { [second.CELLS[3]] = "enemy" }
			turns(1)
			assert.is_nil(nucleus("T2"))
			assert.same({ "L", OURS }, { ecoam:CellRole(cell(10, 10)) })
			assertCells()
		end)

		it("goes away with its team, and the room is of the others", function()
			world.ally.mapgm.BUILDABLE:Clear()
			rectangle(9, 9, 11, 12)
			load()
			round()
			assert.same({ "T1", "T2" }, kinds(OURS))
			world.ally.AIs[2] = { id = ALLIED }
			start(ALLIED, 10, 11)
			round()
			assert.same({}, kinds(ALLIED))

			world.deadTeams[OURS] = true
			turns(1)
			assert.same({}, kinds(OURS))
			turns(ROUND - 1)
			assert.equal("T1", kinds(ALLIED)[1])
			assertCells()

			world.deadTeams[OURS] = nil
			table.remove(world.ally.AIs, 2) -- the AI is stopped, its team is alive
			round()
			assert.same({}, kinds(ALLIED))
			assert.equal("T1", kinds(OURS)[1])
			assertCells()
		end)
	end)

	describe("the first T2", function()
		it("has its nanos over the economy of the T1, at a side of the lab", function()
			rectangle(9, 9, 11, 11)
			rectangle(12, 10, 13, 10)
			start(OURS, 10, 10)
			world.starts[ENEMY] = world.grid.CELLS[cell(10, 20)].POS -- the side left out of the T1 is not to the right
			load()
			turns(3)
			local T1 = nucleus("T1") --[[@as table]]
			assert.same({ "E", OURS }, { ecoam:CellRole(cell(11, 10)) })
			turns(ROUND - 3)
			local T2 = nucleus("T2") --[[@as table]]
			assert.same({ "T1", "T2" }, kinds())
			assert.same({ cell(10, 10), cell(11, 10), cell(12, 10) }, T2.CELLS)
			assert.same({ "L", "N", "E" }, T2.LETTERS)
			assert.same({ "N", OURS }, { ecoam:CellRole(cell(11, 10)) })
			local letters = {}
			for n, i in ipairs(T1.CELLS) do
				letters[i] = T1.LETTERS[n]
			end
			assert.same({ "N", "E", "L" }, { letters[cell(11, 10)], letters[cell(11, 9)], letters[cell(10, 10)] })
			assert.equal(8, #T1.CELLS)
			assertCells()

			territory[cell(12, 10)] = "enemy" -- the T2 goes away, the T1 has its economy again
			turns(1)
			assert.same({ "T1" }, kinds())
			assert.same({ "E", OURS }, { ecoam:CellRole(cell(11, 10)) })
			for n, i in ipairs(T1.CELLS) do
				assert.equal(i == cell(10, 10) and "L" or "E", T1.LETTERS[n])
			end
			assertCells()
		end)

		it("has no economy over the T1, and the advanced ones have nothing", function()
			rectangle(9, 9, 11, 11)
			start(OURS, 10, 10)
			load()
			round()
			-- only the side left out has no E: the layout LN / NE needs a corner
			assert.same({ "T1" }, kinds())
		end)

		it("keeps its nanos when the T1 goes away, and the next T1 is without them", function()
			rectangle(9, 9, 11, 11)
			rectangle(12, 10, 13, 10)
			start(OURS, 10, 10)
			load()
			round()
			local T2 = nucleus("T2")
			territory[cell(9, 9)] = "enemy"
			turns(1)
			assert.same({ "T2" }, kinds())
			assert.same({ { "N", OURS }, {} }, { { ecoam:CellRole(cell(11, 10)) }, { ecoam:CellRole(cell(11, 9)) } })
			round()
			assert.equal(T2, nucleus("T2"))
			assert.equal(90, nucleus("T1").score)
			assert.same({ "N", OURS }, { ecoam:CellRole(cell(11, 10)) })
			assertCells()
		end)

		it("has its nanos over the T1 of its team only", function()
			world.ally.AIs[2] = { id = ALLIED }
			rectangle(9, 9, 11, 11)
			rectangle(12, 10, 13, 10)
			start(OURS, 10, 10)
			start(ALLIED, 13, 10)
			load()
			round()
			assert.same({ "T1", "T2" }, kinds(OURS))
			for _, NUCLEUS in ipairs(ecoam:Nuclei(ALLIED)) do
				assert.is_true(NUCLEUS.kind ~= "T2")
			end
			assertCells()
		end)
	end)

	describe("the anchor", function()
		before_each(function()
			rectangle(1, 1, SIDE, SIDE)
			start(OURS, 10, 10)
		end)

		it("is the start, and the first lab when there is one: the nuclei go with it", function()
			load()
			round()
			local start1 = nucleus("T1")
			assert.same({ 10, 10 }, at(start1))

			world:place(30, "lab", OURS, cell(10, 12))
			round()
			assert.same({ 10, 12 }, at(nucleus("T1")))
			for _, NUCLEUS in ipairs(ecoam:Nuclei(OURS)) do
				local _, Z = world.grid:IndexToGrid(NUCLEUS.INDEX)
				assert.is_true(math.abs(Z - 12) <= REACH)
			end
			assertCells()
		end)

		it("leaves the nuclei where they are when the lab is in the cell of the start", function()
			load()
			round()
			local before = nucleus("T1")
			world:place(30, "lab", OURS, cell(10, 10))
			round()
			assert.equal(before, nucleus("T1"))
		end)

		it("is a lab that is being built too, and it goes back if it is never finished", function()
			world:place(30, "lab", OURS, cell(10, 12)).nanoframe = true
			load()
			round()
			assert.same({ 10, 12 }, at(nucleus("T1")))
			world.units[30] = nil
			round()
			assert.same({ 10, 10 }, at(nucleus("T1")))
		end)

		it("does not change when the lab dies, or with another lab: the nuclei stay", function()
			world:place(30, "lab", OURS, cell(10, 12))
			world:place(31, "lab", OURS, cell(4, 4))
			load()
			round()
			local before = nucleus("T1")
			assert.same({ 10, 12 }, at(before))
			world.units[31] = nil
			round()
			assert.equal(before, nucleus("T1"))

			world.units[30] = nil
			round()
			assert.equal(before, nucleus("T1"))
			assert.equal(cell(10, 12), ecoam.TEAMS[OURS].ANCHOR)

			world:place(40, "lab", OURS, cell(15, 12))
			round()
			assert.equal(before, nucleus("T1"))
			assert.equal(cell(15, 12), ecoam.TEAMS[OURS].ANCHOR)
		end)

		it("stays in the first lab, whatever the ID of the next ones", function()
			world:place(30, "lab", OURS, cell(10, 12))
			load()
			round()
			world:place(20, "lab", OURS, cell(4, 4))
			round()
			assert.equal(cell(10, 12), ecoam.TEAMS[OURS].ANCHOR)
		end)

		-- the lab dies, and there is another one elsewhere
		local function moveLab(X, Z)
			world.units[30] = nil
			world:place(31, "lab", OURS, cell(X, Z))
			round()
		end

		it("is where the next advanced nuclei are, when the first lab is dead", function()
			world.ally.mapgm.BUILDABLE:Clear()
			rectangle(17, 9, 19, 11)
			world:place(30, "lab", OURS, cell(10, 10))
			load()
			round()
			assert.same({}, kinds())
			moveLab(11, 10)
			assert.same({ "ADVANCED" }, kinds())
		end)

		it("in another cell of the T1 does not make a T2 on its cells", function()
			world.starts[ENEMY] = nil
			world.ally.mapgm.BUILDABLE:Clear()
			rectangle(9, 9, 11, 11)
			rectangle(10, 12, 10, 13)
			territory[cell(10, 12)] = "enemy"
			world:place(30, "lab", OURS, cell(10, 10))
			load()
			round()
			assert.same({ "T1" }, kinds())
			territory = {}
			moveLab(10, 11) -- an E, with room for the N and the E
			assert.same({ "T1" }, kinds())
		end)

		it("near the T1 does not make a T2 on its lab", function()
			world.starts[ENEMY] = nil
			world.ally.mapgm.BUILDABLE:Clear()
			rectangle(9, 9, 11, 11)
			buildable(10, 8)
			territory[cell(10, 8)] = "enemy"
			start(OURS, 10, 10)
			world:place(30, "lab", OURS, cell(10, 10))
			load()
			round()
			assert.same({ "T1" }, kinds())
			local before = nucleus("T1")
			territory = {}
			moveLab(10, 8) -- the free N, and the lab of the T1 as E
			assert.same({ "T1" }, kinds())
			assert.equal(before, nucleus("T1"))
		end)

		it("is never the lab of another team, nor a dead one", function()
			world:place(30, "lab", ALLIED, cell(10, 12))
			world:place(31, "lab", OURS, cell(10, 14))
			load()
			round()
			assert.equal(cell(10, 14), ecoam.TEAMS[OURS].ANCHOR)
			world:place(32, "lab", OURS, cell(12, 14))
			world.units[31].team = ALLIED
			round()
			assert.equal(cell(12, 14), ecoam.TEAMS[OURS].ANCHOR)
			world:place(33, "lab", OURS, cell(13, 14))
			world.units[32].dead = true
			round()
			assert.equal(cell(13, 14), ecoam.TEAMS[OURS].ANCHOR)
		end)

		it("is where the commander was, when the start is not in the map", function()
			world.starts[OURS] = { x = -100, z = -100 }
			world:place(30, "commander", OURS, cell(6, 6))
			load()
			round()
			assert.same({ 6, 6 }, at(nucleus("T1")))
			world:place(30, "commander", OURS, cell(9, 9))
			round()
			assert.same({ 6, 6 }, at(nucleus("T1")))
		end)
	end)

	describe("LabScore", function()
		it("is the score of the best T1 layout with the lab there", function()
			rectangle(9, 9, 11, 11)
			load()
			assert.equal(100, ecoam:LabScore(cell(10, 10)))
			assert.equal(0, ecoam:LabScore(cell(9, 9)))
			assert.equal(80, ecoam:LabScore(cell(10, 9)))
			assert.equal(0, ecoam:LabScore(cell(3, 3)))

			world.ally.mapgm.BUILDABLE:Set(cell(9, 10), 0)
			load()
			assert.equal(100, ecoam:LabScore(cell(10, 10)))
			world.ally.mapgm.BUILDABLE:Set(cell(9, 9), 0)
			load()
			assert.equal(90, ecoam:LabScore(cell(10, 10)))
		end)

		it("counts the cells of the nuclei, but not the ones of the team that asks", function()
			rectangle(9, 9, 11, 12)
			start(OURS, 10, 10)
			load()
			round()
			assert.equal("T1", kinds()[1])
			assert.equal(0, ecoam:LabScore(cell(10, 11)))
			assert.equal(0, ecoam:LabScore(cell(10, 11), ALLIED))
			assert.equal(100, ecoam:LabScore(cell(10, 11), OURS))
			assert.same({ "N", OURS }, { ecoam:CellRole(cell(10, 11)) })

			territory[cell(10, 11)] = "enemy"
			assert.equal(0, ecoam:LabScore(cell(10, 11), OURS))
		end)
	end)

	describe("fields of metal", function()
		-- a group of metal spots at X, Z of every place, as MapGM makes them; the last one is geo if asked
		local function group(places, geo)
			local mapgm = world.ally.mapgm
			local GROUP = { CELLS = {}, SPOTS = {}, POS = { x = 0, z = 0 } }
			for n, place in ipairs(places) do
				local i = cell(place[1], place[2])
				local POS = world.grid.CELLS[i].POS
				local spot = { x = POS.x, z = POS.z }
				GROUP.SPOTS[n], GROUP.CELLS[n] = spot, i
				GROUP.POS.x, GROUP.POS.z = GROUP.POS.x + POS.x / #places, GROUP.POS.z + POS.z / #places
				local CELL = mapgm.RESOURCES:Get(i)
				mapgm.RESOURCES:Mark(i)
				table.insert(geo and n == #places and CELL.GEOS or CELL.METALS, spot)
			end
			mapgm.SPOT_GROUPS[#mapgm.SPOT_GROUPS + 1] = GROUP
			return GROUP
		end

		local function look()
			load()
			turns(2)
		end

		local function fields(teamId)
			local list = {}
			for n, FIELD in ipairs(ecoam:MetalFields(teamId)) do
				list[n] = FIELD.GROUP
				assert.equal(teamId, FIELD.team)
			end
			return list
		end

		local function states(GROUP)
			for _, FIELD in ipairs(ecoam.FIELDS) do
				if FIELD.GROUP == GROUP then
					local list = {}
					for n, SPOT in ipairs(FIELD.SPOTS) do
						assert.equal(GROUP.SPOTS[n], SPOT.spot)
						list[n] = SPOT.state
					end
					return list, FIELD
				end
			end
		end

		local function count(FIELD)
			local COUNT = FIELD.COUNT
			return { COUNT.free, COUNT.ours, COUNT.ally, COUNT.enemy }
		end

		it("go to the team with the closest anchor", function()
			world.ally.AIs[2] = { id = ALLIED }
			start(OURS, 4, 10)
			start(ALLIED, 16, 10)
			local left = group({ { 2, 2 }, { 3, 2 } })
			local right = group({ { 17, 3 } })
			local middle = group({ { 11, 10 }, { 12, 12 } })
			look()
			assert.same({ { left }, { right, middle } }, { fields(OURS), fields(ALLIED) })

			world:place(30, "lab", OURS, cell(10, 10))
			round()
			assert.same({ { left, middle }, { right } }, { fields(OURS), fields(ALLIED) })
		end)

		it("of a team that is dead are free, and go to the others", function()
			world.ally.AIs[2] = { id = ALLIED }
			start(OURS, 4, 10)
			start(ALLIED, 16, 10)
			local left = group({ { 2, 2 } })
			local right = group({ { 17, 3 } })
			look()
			world.deadTeams[ALLIED] = true
			round()
			assert.same({ { left, right }, {} }, { fields(OURS), fields(ALLIED) })
			world.deadTeams[OURS] = true
			round()
			assert.same({ {}, {} }, { fields(OURS), fields(ALLIED) })
			local _, FIELD = states(left)
			assert.is_nil(FIELD.team)
		end)

		it("have the spots by who has an extractor there", function()
			world.ally.AIs[1].id = OURS
			start(OURS, 4, 10)
			local GROUP = group({ { 2, 2 }, { 3, 2 }, { 4, 2 }, { 5, 2 }, { 6, 2 } }, true)
			local other = group({ { 10, 2 } })
			world:place(30, "mex", OURS, cell(2, 2))
			world:place(31, "mex", ALLIED, cell(3, 2))
			world:place(32, "mex", ENEMY, cell(4, 2))
			enemyam:UnitEnteredLos(32, ENEMY, ALLY, world.ids.mex)
			world:place(33, "mex", ENEMY, cell(5, 2)) -- not seen
			world:place(34, "geo", OURS, cell(6, 2))
			world:place(35, "turret", OURS, cell(10, 2))
			look()

			local list, FIELD = states(GROUP)
			assert.same({ "ours", "ally", "enemy", "free", "ours" }, list)
			assert.same({ 1, 2, 1, 1 }, count(FIELD))
			assert.same({ OURS, ALLIED, OURS }, { FIELD.SPOTS[1].team, FIELD.SPOTS[2].team, FIELD.SPOTS[5].team })
			assert.is_nil(FIELD.SPOTS[3].team)
			assert.same({ "free" }, (states(other)))

			world.units[30] = nil
			world.units[34] = nil
			enemyam:UnitDead(world:engineUnit(32))
			world:place(36, "turret", ENEMY, cell(4, 2))
			enemyam:UnitEnteredLos(36, ENEMY, ALLY, world.ids.turret)
			round()
			list, FIELD = states(GROUP)
			assert.same({ "free", "ally", "free", "free", "free" }, list)
			assert.same({ 4, 0, 1, 0 }, count(FIELD))
			assert.is_nil(FIELD.SPOTS[1].team)
		end)

		it("take a geothermal of the enemy too, and the extractors of every team of SGO are ours", function()
			world.ally.AIs[2] = { id = ALLIED }
			start(OURS, 4, 10)
			local GROUP = group({ { 2, 2 }, { 3, 2 } }, true)
			world:place(30, "mex", ALLIED, cell(2, 2))
			world:place(31, "geo", ENEMY, cell(3, 2))
			enemyam:UnitEnteredLos(31, ENEMY, ALLY, world.ids.geo)
			look()
			assert.same({ "ours", "enemy" }, (states(GROUP)))
		end)

		it("take an extractor within the extractor radius of a spot, the closest, in the next cell too", function()
			start(OURS, 4, 10)
			local GROUP = group({ { 2, 2 }, { 3, 2 }, { 10, 10 } })
			GROUP.SPOTS[1].x = 500 -- the right edge of its cell, 512
			GROUP.SPOTS[2].x = 620
			world:place(30, "mex", OURS, cell(3, 2)).x = 540
			look()
			assert.same({ "ours", "free", "free" }, (states(GROUP)))

			world.units[30].x = 561
			round()
			assert.same({ "free", "ours", "free" }, (states(GROUP)))

			local mex = world:place(30, "mex", OURS, cell(10, 10))
			mex.x = mex.x + 120 -- the extractor radius of the map
			round()
			assert.same({ "free", "free", "ours" }, (states(GROUP)))
			mex.x = mex.x + 1
			round()
			assert.same({ "free", "free", "free" }, (states(GROUP)))
			mex.x = -50
			round()
			assert.same({ "free", "free", "free" }, (states(GROUP)))
		end)

		it("have the territory of their cells, and the threat for a land builder, the worst", function()
			start(OURS, 4, 10)
			local GROUP = group({ { 2, 2 }, { 3, 2 } })
			local one, two = cell(2, 2), cell(3, 2)
			look()
			local _, FIELD = states(GROUP)
			assert.same({ "neutral", 0 }, { FIELD.territory, FIELD.threat })
			for _, case in ipairs({
				{ "ours", "neutral", "ours" },
				{ "neutral", "enemy", "enemy" },
				{ "ours", "enemy", "contested" },
				{ "contested", "neutral", "contested" },
				{ "enemy", "contested", "contested" },
			}) do
				territory[one], territory[two] = case[1], case[2]
				round()
				assert.equal(case[3], FIELD.territory)
			end
			threat[one], threat[two] = 300, 200
			round()
			assert.equal(300, FIELD.threat)
		end)

		it("are of nobody when they are of the enemy, or all taken by the others", function()
			start(OURS, 4, 10)
			local enemy = group({ { 2, 2 } })
			local taken = group({ { 6, 2 }, { 7, 2 } })
			local contested = group({ { 10, 2 } })
			local mine = group({ { 14, 2 } })
			territory[cell(2, 2)] = "enemy"
			territory[cell(10, 2)] = "contested"
			world:place(30, "mex", ALLIED, cell(6, 2))
			world:place(31, "mex", ENEMY, cell(7, 2))
			enemyam:UnitEnteredLos(31, ENEMY, ALLY, world.ids.mex)
			world:place(32, "mex", OURS, cell(14, 2))
			look()
			assert.same({ contested, mine }, fields(OURS))

			territory = {}
			world.units[30] = nil
			round()
			assert.same({ enemy, taken, contested, mine }, fields(OURS))
			local _, FIELD = states(enemy)
			territory[cell(2, 2)] = "enemy"
			round()
			assert.is_nil(FIELD.team)
		end)

		it("are the groups of MapGM on a metal map too (a cell each), and the nuclei are", function()
			world.ally.mapgm.metalMap = true
			start(OURS, 10, 10)
			rectangle(8, 8, 12, 12)
			group({ { 2, 2 } })
			load()
			round()
			assert.equal(1, #ecoam.FIELDS)
			assert.equal("T1", kinds()[1])
		end)

		it("tell the state of a spot, and free for one that is not of a field", function()
			start(OURS, 4, 10)
			local GROUP = group({ { 2, 2 }, { 3, 2 } })
			world:place(30, "mex", ALLIED, cell(2, 2))
			look()
			assert.same({ "ally", "free", "free" }, {
				ecoam:SpotState(GROUP.SPOTS[1]),
				ecoam:SpotState(GROUP.SPOTS[2]),
				ecoam:SpotState({ x = 1, z = 1 }),
			})
		end)

		it("make no table when they are given again", function()
			start(OURS, 4, 10)
			group({ { 2, 2 } })
			look()
			local list, FIELD = ecoam:MetalFields(OURS), ecoam:MetalFields(OURS)[1]
			round()
			assert.equal(list, ecoam:MetalFields(OURS))
			assert.same({ FIELD }, list)
		end)
	end)

	it("looks at the teams and the fields once a round, and makes the front only to compare places", function()
		rectangle(5, 5, 15, 15)
		start(OURS, 10, 10)
		load()
		local calls = {}
		for _, name in ipairs({ "lookTeams", "lookFields", "makeFront", "addNucleus" }) do
			local method = ecoam[name]
			calls[name] = 0
			ecoam[name] = function(...)
				calls[name] = calls[name] + 1
				return method(...)
			end
		end
		round()
		local searches = #kinds() + 1 -- and the one that finds no room
		assert.same({ lookTeams = 1, lookFields = 1, makeFront = 1, addNucleus = searches }, calls)
		round()
		round()
		assert.same({ lookTeams = 3, lookFields = 3, makeFront = 1, addNucleus = searches }, calls)
		territory[cell(20, 20)] = "ours"
		round()
		round()
		assert.equal(searches + 1, calls.addNucleus)
	end)

	it("draws only when asked: a letter for every cell of the nuclei, and the groups with their team", function()
		rectangle(9, 9, 11, 11)
		start(OURS, 10, 10)
		world.ally.mapgm.SPOT_GROUPS = {
			{ CELLS = { cell(2, 2) }, SPOTS = { { x = 384, z = 384 } }, POS = { x = 384, z = 384 } },
			{ CELLS = { cell(4, 2) }, SPOTS = { { x = 896, z = 384 } }, POS = { x = 896, z = 384 } },
		}
		territory[cell(4, 2)] = "enemy"
		load()
		round()
		assert.same({}, world.drawings)

		ecoam.drawDebug = true
		round()
		local labels = {}
		for _, drawing in ipairs(world.drawings) do
			if drawing[1] == "DrawRectangle" then
				labels[drawing[5]] = (labels[drawing[5]] or 0) + 1
				assert.equal(6, drawing[7])
			elseif drawing[1] == "DrawPoint" then
				labels[drawing[4]] = (labels[drawing[4]] or 0) + 1
				assert.equal(6, drawing[5])
			end
		end
		assert.same({ "EraseAll", 6 }, world.drawings[1])
		assert.same({
			["L team 1"] = 1,
			["E team 1"] = 7,
			["metal team 1"] = 1,
			["metal nobody"] = 1,
		}, labels)
	end)
end)
