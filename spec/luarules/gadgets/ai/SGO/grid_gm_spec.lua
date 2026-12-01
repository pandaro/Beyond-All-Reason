---@diagnostic disable: undefined-field, call-non-callable, inject-field

-- Loads the runtime's class, AIBase and Module, then SGO/grid_gm.lua, in an environment of their own whose map is
-- elmoX by elmoZ elmos; ground height is x + z / 1000 so a cell position shows which point it was read at.
local function newGridGM(elmoX, elmoZ)
	local env = setmetatable({}, { __index = _G })
	for _, path in ipairs({
		"luarules/gadgets/ai/shard_runtime/class.lua",
		"luarules/gadgets/ai/shard_runtime/aibase.lua",
		"luarules/gadgets/ai/shard_runtime/module.lua",
		"luarules/gadgets/ai/SGO/grid_gm.lua",
	}) do
		local chunk = assert(loadfile(path))
		setfenv(chunk, env)
		chunk()
	end
	local grid = env.GridGM()
	grid.ai = {
		Name = function()
			return "SGO"
		end,
	}
	grid.lines = {} -- what the module wrote to the console
	grid.game = {
		GetTeamID = function()
			return 0
		end,
		SendToConsole = function(_, ...)
			grid.lines[#grid.lines + 1] = table.concat({ ... }, " ", 4) --after the owner, AI and module names
		end,
	}
	grid.map = {
		MapDimensions = function()
			return { x = elmoX / 8, y = 0, z = elmoZ / 8 }
		end,
		GetGroundHeight = function(_, x, z)
			return x + z / 1000
		end,
	}
	grid:Init()
	return grid
end

-- the X, Z pairs of a list of indexes, to read a result as cells
local function toGrid(grid, list, n)
	local cells = {}
	for k = 1, n or #list do
		local X, Z = grid:IndexToGrid(list[k])
		cells[k] = { X, Z }
	end
	return cells
end

describe("SGO GridGM", function()
	-- 6 cells along X, 4 along Z
	local grid = newGridGM(1536, 1024)

	it("is a global module named gridgm", function()
		assert.equal("GridGM", grid:Name())
		assert.equal("gridgm", grid:internalName())
		assert.equal("global", grid:Scope())
	end)

	describe("geometry and conversions", function()
		it("measures a grid that is not square", function()
			assert.equal(256, grid.gridSize)
			assert.equal(6, grid.gridSideX)
			assert.equal(4, grid.gridSideZ)
			assert.equal(24, grid.gridArea)
			assert.equal(24, #grid.CELLS)
		end)

		it("gives every cell one index, X outside and Z inside, and the index gives back X and Z", function()
			local i = 0
			for X = 1, grid.gridSideX do
				for Z = 1, grid.gridSideZ do
					i = i + 1
					assert.equal(i, grid:GridToIndex(X, Z))
					assert.same({ X, Z }, { grid:IndexToGrid(i) })
					assert.same({ i, X, Z }, { grid.CELLS[i].INDEX, grid.CELLS[i].X, grid.CELLS[i].Z })
				end
			end
		end)

		it("puts the first and the last cell at the corners, with the ground under their centres", function()
			assert.same({ x = 128, y = 128 + 128 / 1000, z = 128 }, grid.CELLS[1].POS)
			assert.same({ x = 1408, y = 1408 + 896 / 1000, z = 896 }, grid.CELLS[24].POS)
			assert.same({ x = 1408, y = 1408 + 128 / 1000, z = 128 }, grid:GridToPos(6, 1))
			assert.same({ 128, 128 + 896 / 1000, 896 }, { grid:GridToRawPos(1, 4) })
		end)

		it("keeps a position on the edge of a cell in that cell, and the next elmo in the next one", function()
			assert.same({ 1, 1 }, { grid:PosToGrid({ x = 1, y = 0, z = 256 }) })
			assert.same({ 2, 2 }, { grid:RawPosToGrid(257, 0, 257) })
			assert.equal(1, grid:PosToIndex({ x = 256, y = 0, z = 256 }))
			assert.equal(grid:GridToIndex(2, 1), grid:PosToIndex({ x = 257, y = 0, z = 256 }))
			assert.equal(grid:GridToIndex(1, 2), grid:RawPosToIndex(256, 257))
			assert.equal(24, grid:RawPosToIndex(1536, 1024))
			assert.equal(grid.CELLS[24], grid:RawPosToCell(1536, 1024))
			assert.equal(grid.CELLS[1], grid:PosToCell({ x = 1, y = 0, z = 1 }))
		end)

		it("finds no cell out of the edges", function()
			assert.is_true(grid:IsCellInGrid(1, 1))
			assert.is_true(grid:IsCellInGrid(6, 4))
			assert.is_nil(grid:IsCellInGrid(0, 1))
			assert.is_nil(grid:IsCellInGrid(1, 0))
			assert.is_nil(grid:IsCellInGrid(7, 1))
			assert.is_nil(grid:IsCellInGrid(6, 5))
			assert.is_nil(grid:PosToIndex({ x = 0, y = 0, z = 100 }))
			assert.is_nil(grid:RawPosToIndex(1537, 100))
			assert.is_nil(grid:RawPosToCell(100, 1025))
			assert.is_nil(grid:PosToCell({ x = 100, y = 0, z = 0 }))
			grid.lines = {}
			assert.is_nil(grid:GridToPos(7, 1))
			assert.is_nil(grid:GridToRawPos(1, 0))
			assert.same({ "Warning: 7 1 is not in the grid", "Warning: 1 0 is not in the grid" }, grid.lines)
		end)

		it("gives back a position in the map and nil out of it", function()
			assert.same({ 1536, 7, 1024 }, { grid:RawPosIsInMap(1536, 7, 1024) })
			assert.is_nil(grid:RawPosIsInMap(0, 7, 100))
			local pos = { x = 100, y = 0, z = 200 }
			assert.equal(pos, grid:isInMap(pos))
			assert.is_nil(grid:isInMap({ x = 100, y = 0, z = 1025 }))
		end)
	end)

	describe("neighbours", function()
		it("has 3 at a corner, 5 on an edge and 8 inside, in order of index", function()
			assert.same({ { 1, 2 }, { 2, 1 }, { 2, 2 } }, toGrid(grid, grid.NEIGHBOURS[grid:GridToIndex(1, 1)]))
			assert.equal(3, #grid.NEIGHBOURS[grid:GridToIndex(6, 4)])
			assert.same(
				{ { 2, 1 }, { 2, 2 }, { 3, 2 }, { 4, 1 }, { 4, 2 } },
				toGrid(grid, grid.NEIGHBOURS[grid:GridToIndex(3, 1)])
			)
			assert.same(
				{ { 2, 1 }, { 2, 2 }, { 2, 3 }, { 3, 1 }, { 3, 3 }, { 4, 1 }, { 4, 2 }, { 4, 3 } },
				toGrid(grid, grid.NEIGHBOURS[grid:GridToIndex(3, 2)])
			)
		end)

		it("has 2 orthogonal at a corner, 3 on an edge and 4 inside", function()
			assert.same({ { 1, 2 }, { 2, 1 } }, toGrid(grid, grid.NEIGHBOURS4[grid:GridToIndex(1, 1)]))
			assert.same({ { 2, 1 }, { 3, 2 }, { 4, 1 } }, toGrid(grid, grid.NEIGHBOURS4[grid:GridToIndex(3, 1)]))
			assert.same(
				{ { 2, 2 }, { 3, 1 }, { 3, 3 }, { 4, 2 } },
				toGrid(grid, grid.NEIGHBOURS4[grid:GridToIndex(3, 2)])
			)
		end)

		it("lists the neighbours of every cell", function()
			assert.equal(grid.gridArea, #grid.NEIGHBOURS)
			assert.equal(grid.gridArea, #grid.NEIGHBOURS4)
			assert.equal(grid.gridArea, #grid.NEAR)
		end)

		it("has the cells within 2 cells, in order of index, without the cell and the edges", function()
			assert.same(
				{ { 1, 2 }, { 1, 3 }, { 2, 1 }, { 2, 2 }, { 2, 3 }, { 3, 1 }, { 3, 2 }, { 3, 3 } },
				toGrid(grid, grid.NEAR[grid:GridToIndex(1, 1)])
			)
			assert.equal(8, #grid.NEAR[grid:GridToIndex(6, 4)])
			assert.equal(19, #grid.NEAR[grid:GridToIndex(3, 2)])
		end)
	end)

	describe("flood", function()
		-- a wall on X = 3, open only at Z = 4: the two sides meet through the corner cells 2, 4 - 3, 4 - 4, 4
		local wall = {}
		for Z = 1, 3 do
			wall[grid:GridToIndex(3, Z)] = true
		end
		local function open(i)
			return not wall[i]
		end

		it("fills the region connected to the start and nothing behind the wall", function()
			wall[grid:GridToIndex(3, 4)] = true
			local region, n = grid:Flood(1, open)
			wall[grid:GridToIndex(3, 4)] = nil
			assert.equal(8, n)
			assert.equal(8, #region)
			assert.equal(1, region[1])
			for k = 1, n do
				local X = grid:IndexToGrid(region[k])
				assert.is_true(X < 3)
			end
		end)

		it("passes through the gap of the wall", function()
			local _, n = grid:Flood(1, open)
			assert.equal(24 - 3, n)
		end)

		it("gives nothing when the start is not accepted, and reuses the list given", function()
			local out = { 99, 98, 97 }
			local region, n = grid:Flood(grid:GridToIndex(3, 1), open, out)
			assert.is_true(rawequal(out, region))
			assert.equal(0, n)
			assert.is_nil(out[1])
			grid:Flood(1, function(i)
				return i <= 2
			end, out)
			assert.same({ 1, 2 }, out)
		end)

		it("follows only the orthogonal neighbours when given", function()
			-- a diagonal of open cells: one region with 8 neighbours, one cell with 4
			local function diagonal(i)
				local X, Z = grid:IndexToGrid(i)
				return X == Z
			end
			local _, eight = grid:Flood(1, diagonal)
			local _, four = grid:Flood(1, diagonal, nil, grid.NEIGHBOURS4)
			assert.equal(4, eight)
			assert.equal(1, four)
		end)

		it("finds every region, ordered by their lowest index", function()
			wall[grid:GridToIndex(3, 4)] = true
			local regions = grid:Regions(open)
			wall[grid:GridToIndex(3, 4)] = nil
			assert.equal(2, #regions)
			assert.equal(1, regions[1][1])
			assert.equal(8, #regions[1])
			assert.equal(grid:GridToIndex(4, 1), regions[2][1])
			assert.equal(12, #regions[2])
		end)

		it("finds only the regions of some cells, in their order, in the lists of a use before", function()
			wall[grid:GridToIndex(3, 4)] = true
			local OUT = grid:Regions(open)
			local first, second = OUT[1], OUT[2]
			local last = grid:GridToIndex(6, 4)
			local again, count = grid:Regions(open, nil, OUT, { last, grid:GridToIndex(3, 1), 1, last })
			wall[grid:GridToIndex(3, 4)] = nil
			assert.same({ OUT, 2 }, { again, count })
			assert.equal(first, OUT[1])
			assert.equal(last, OUT[1][1])
			assert.equal(12, #OUT[1])
			assert.equal(8, #OUT[2])

			local _, one = grid:Regions(open, nil, OUT, { 1 })
			assert.equal(1, one)
			assert.equal(21, #OUT[1])
			assert.equal(second, OUT[2])
		end)

		it("finds one region through the gap, and none when nothing is accepted", function()
			assert.equal(1, #grid:Regions(open))
			assert.equal(21, #grid:Regions(open)[1])
			assert.same(
				{},
				grid:Regions(function()
					return false
				end)
			)
		end)

		it("gives the same answer after the stamp starts again", function()
			grid.floodStamp = 16777215
			local _, n = grid:Flood(1, open)
			assert.equal(21, n)
			assert.equal(1, grid.floodStamp)
		end)
	end)

	describe("area and ring", function()
		local out = {}

		it("gives the square around a cell inside the grid", function()
			local n = grid:AreaCells(3, 2, 1, out)
			assert.equal(9, n)
			assert.same(
				{ { 2, 1 }, { 2, 2 }, { 2, 3 }, { 3, 1 }, { 3, 2 }, { 3, 3 }, { 4, 1 }, { 4, 2 }, { 4, 3 } },
				toGrid(grid, out)
			)
		end)

		it("cuts the square at the edges and drops what a longer call left", function()
			grid:AreaCells(3, 2, 1, out)
			local n = grid:AreaCells(1, 1, 1, out)
			assert.equal(4, n)
			assert.equal(4, #out)
			assert.same({ { 1, 1 }, { 1, 2 }, { 2, 1 }, { 2, 2 } }, toGrid(grid, out))
			assert.equal(1, grid:AreaCells(6, 4, 0, out))
			assert.same({ 24 }, out)
		end)

		it("gives only the border of the square for the ring", function()
			local n = grid:RingCells(3, 2, 1, out)
			assert.equal(8, n)
			assert.same(
				{ { 2, 1 }, { 2, 2 }, { 2, 3 }, { 3, 1 }, { 3, 3 }, { 4, 1 }, { 4, 2 }, { 4, 3 } },
				toGrid(grid, out)
			)
			assert.equal(1, grid:RingCells(3, 2, 0, out))
			assert.same({ grid:GridToIndex(3, 2) }, out)
		end)

		it("cuts the ring at the edges", function()
			local n = grid:RingCells(1, 1, 2, out)
			assert.equal(5, n)
			assert.same({ { 1, 3 }, { 2, 3 }, { 3, 1 }, { 3, 2 }, { 3, 3 } }, toGrid(grid, out))
		end)
	end)

	describe("distances", function()
		local function distances(sources)
			local layer = grid:NewDense(grid.gridSideMax)
			grid:Distances(sources, layer)
			return layer.VALUES
		end

		it("are the steps from the closest source, the diagonal ones too", function()
			local corner, other = grid:GridToIndex(1, 1), grid:GridToIndex(6, 4)
			for i = 1, grid.gridArea do
				local X, Z = grid:IndexToGrid(i)
				local first = math.max(X - 1, Z - 1)
				assert.equal(first, distances({ corner })[i])
				assert.equal(math.min(first, math.max(6 - X, 4 - Z)), distances({ other, corner, other })[i])
			end
		end)

		it("are the default of the layer without sources, whatever was there", function()
			local layer = grid:NewDense(grid.gridSideMax)
			layer:Set(3, 2)
			grid:Distances({}, layer)
			for i = 1, grid.gridArea do
				assert.equal(6, layer:Get(i))
			end
		end)
	end)

	describe("spread", function()
		it("puts the whole value at the centre and less with the distance, nothing out of range", function()
			local layer = grid:NewDense()
			local centre = grid:GridToIndex(3, 2)
			grid:Spread(layer, centre, 10, 2, 0)
			assert.equal(10, layer:Get(centre))
			assert.equal(5, layer:Get(grid:GridToIndex(4, 2)))
			assert.near(10 * (1 - math.sqrt(2) / 2), layer:Get(grid:GridToIndex(4, 3)), 1e-9)
			assert.equal(0, layer:Get(grid:GridToIndex(5, 2)))
			assert.equal(0, layer:Get(grid:GridToIndex(1, 4)))
			assert.equal(0, layer:Get(grid:GridToIndex(6, 4)))
		end)

		it("puts the same value everywhere in range with edge 1, the cells at the range too", function()
			for _, range in ipairs({ 0, 1, 1.5, 2, 3, 20 }) do
				local layer = grid:NewDense()
				grid:Spread(layer, grid:GridToIndex(3, 2), 10, range, 1)
				for i, CELL in ipairs(grid.CELLS) do
					local d = math.sqrt((CELL.X - 3) ^ 2 + (CELL.Z - 2) ^ 2)
					assert.equal(d <= range and 10 or 0, layer:Get(i))
				end
			end
		end)

		it("goes from the whole value to edge at the range, from every cell", function()
			for i, CENTRE in ipairs(grid.CELLS) do
				local layer = grid:NewDense()
				grid:Spread(layer, i, 8, 2.5, 0.25)
				for j, CELL in ipairs(grid.CELLS) do
					local d = math.sqrt((CELL.X - CENTRE.X) ^ 2 + (CELL.Z - CENTRE.Z) ^ 2)
					assert.near(d <= 2.5 and 8 * (1 - 0.75 * d / 2.5) or 0, layer:Get(j), 1e-9)
				end
			end
		end)

		it("needs the edge", function()
			assert.has_error(function()
				grid:Spread(grid:NewDense(), 7, 10, 2)
			end)
		end)

		it("adds to the values already there and stops at the edges of the map", function()
			local layer = grid:NewDense()
			grid:Spread(layer, 1, 4, 2, 0)
			grid:Spread(layer, 1, 4, 2, 0)
			assert.equal(8, layer:Get(1))
			assert.equal(4, layer:Get(grid:GridToIndex(2, 1)))
			assert.equal(0, layer:Get(grid:GridToIndex(3, 1)))
		end)

		it("touches only the cell itself with range 0, and makes a kernel once per range and edge", function()
			local layer = grid:NewDense()
			grid:Spread(layer, 7, 3, 0, 1)
			assert.equal(3, layer:Get(7))
			assert.same({ 3, 7 }, { layer:Max() })
			grid:Spread(layer, 7, 1, 2.25, 0)
			local kernel = grid.KERNELS[2.25][0]
			assert.is_table(kernel)
			grid:Spread(layer, 7, 1, 2.25, 1)
			grid:Spread(layer, 7, 1, 2.25, 0)
			assert.is_true(rawequal(kernel, grid.KERNELS[2.25][0]))
			assert.is_false(rawequal(kernel, grid.KERNELS[2.25][1]))
		end)

		it("takes a range longer than the map for its longest side, and scans only the cells in the map", function()
			for _, centre in ipairs({ 1, 11, 24 }) do
				local layer, expected, scanned = grid:NewDense(), grid:NewDense(), {}
				grid:Spread(expected, centre, 10, 6, 0.25)
				local VALUES = layer.VALUES
				layer.VALUES = setmetatable({}, {
					__index = function(_, i)
						scanned[#scanned + 1] = i
						return VALUES[i]
					end,
					__newindex = function(_, i, value)
						VALUES[i] = value
					end,
				})
				grid:Spread(layer, centre, 10, 120, 0.25)
				assert.same(expected.VALUES, VALUES)
				assert.equal(24, #VALUES)
				table.sort(scanned)
				assert.equal(24, #scanned)
				assert.same({ 1, 24 }, { scanned[1], scanned[24] })
			end
			assert.is_nil(grid.KERNELS[120])
		end)

		it("does not make a kernel larger than the map needs", function()
			grid:Spread(grid:NewDense(), 1, 10, 120, 1)
			assert.equal(13, #grid.KERNELS[6][1].half)
		end)

		it("lists the cells that were 0, once", function()
			local layer, touched = grid:NewDense(), {}
			layer:Set(1, 5)
			grid:Spread(layer, 1, 4, 1, 1, touched)
			grid:Spread(layer, 1, 4, 1, 1, touched)
			assert.same({ grid:GridToIndex(1, 2), grid:GridToIndex(2, 1) }, touched)
		end)

		it(
			"lists, with a minimum, the cells that fall from it or more to less than it, and not the ones already under",
			function()
				local layer, touched = grid:NewDense(), {}
				grid:Spread(layer, 1, 4, 1, 1)
				layer:Add(grid:GridToIndex(2, 1), 0.5) -- 4.5: 0.5 is left, not less than the minimum
				grid:Spread(layer, 1, -4, 1, 1, touched, 0.5)
				grid:Trim(layer, 1, 1, 0.5)
				assert.same({ 1, grid:GridToIndex(1, 2) }, touched)
				grid:Spread(layer, 1, -0.1, 1, 1, touched, 0.5) -- the 0 ones stay out, the 0.5 one falls under
				assert.same({ 1, grid:GridToIndex(1, 2), grid:GridToIndex(2, 1) }, touched)
			end
		)

		it("trims the values under a minimum near a cell, the negative ones too, and no others", function()
			local layer = grid:NewDense(0.4)
			layer:Set(grid:GridToIndex(3, 2), 0.5)
			layer:Set(grid:GridToIndex(4, 2), -0.1)
			layer:Set(grid:GridToIndex(5, 2), 0.1)
			grid:Trim(layer, grid:GridToIndex(3, 2), 1, 0.5)
			assert.equal(0.5, layer:Get(grid:GridToIndex(3, 2)))
			assert.equal(0, layer:Get(grid:GridToIndex(4, 2)))
			assert.equal(0, layer:Get(grid:GridToIndex(2, 1)))
			assert.equal(0.1, layer:Get(grid:GridToIndex(5, 2)))
			assert.equal(0.4, layer:Get(grid:GridToIndex(1, 1)))
		end)
	end)

	it("gives the range of Spread for a range in elmos, rounded up", function()
		local cells = {}
		for n, range in ipairs({ 0, 1, 256, 257, 600 }) do
			cells[n] = grid:RangeInCells(range)
		end
		assert.same({ 0, 1, 1, 2, 3 }, cells)
	end)

	describe("dense layer", function()
		it("holds one number for every cell, starting from the default", function()
			local layer = grid:NewDense(5)
			assert.equal(24, #layer.VALUES)
			assert.equal(5, layer:Get(1))
			assert.equal(5, layer:Get(24))
		end)

		it("sets, adds and clears back to the default", function()
			local layer = grid:NewDense()
			layer:Set(3, 2)
			assert.equal(7, layer:Add(3, 5))
			assert.equal(7, layer:Get(3))
			local VALUES = layer.VALUES
			layer:Clear()
			assert.equal(0, layer:Get(3))
			assert.is_true(rawequal(VALUES, layer.VALUES))
		end)

		it("gives the highest value and the lowest index that holds it", function()
			local layer = grid:NewDense(-1)
			assert.same({ -1, 1 }, { layer:Max() })
			layer:Set(9, 4)
			layer:Set(20, 4)
			layer:Set(2, 3)
			assert.same({ 4, 9 }, { layer:Max() })
		end)
	end)

	describe("sparse layer", function()
		local function resetCell(CELL)
			CELL.metal = 0
		end

		it("makes the data of a cell once and marks it apart", function()
			local layer = grid:NewLayer(resetCell)
			local CELL = layer:Get(5)
			assert.equal(0, CELL.metal)
			assert.is_true(rawequal(CELL, layer:Get(5)))
			assert.is_nil(layer:GetMarked(5))
			layer:Mark(5)
			layer:Mark(5)
			assert.same({ 5 }, layer.LIST)
			assert.is_true(rawequal(CELL, layer:GetMarked(5)))
		end)

		it("takes one cell out keeping the order, and clears the rest resetting the data", function()
			local layer = grid:NewLayer(resetCell)
			for _, i in ipairs({ 5, 9, 2 }) do
				layer:Get(i).metal = i
				layer:Mark(i)
			end
			layer:Unmark(9)
			assert.same({ 5, 2 }, layer.LIST)
			assert.equal(0, layer.CELLS[9].metal)
			layer:Clear()
			assert.equal(0, #layer.LIST)
			assert.equal(0, layer.CELLS[5].metal)
			assert.is_nil(layer:GetMarked(2))
		end)

		it("finds the marked cell of a layer by its index", function()
			local layer = grid:NewLayer(resetCell)
			local i = grid:GridToIndex(2, 1)
			local CELL = layer:Get(i)
			assert.is_nil(grid:GetCell(i, layer))
			layer:Mark(i)
			assert.is_true(rawequal(CELL, grid:GetCell(i, layer)))
			assert.is_nil(grid:GetCell(grid:GridToIndex(2, 2), layer))
			assert.is_nil(grid:GetCell(grid:PosToIndex({ x = -1, y = 0, z = 100 }), layer))
		end)
	end)
end)
