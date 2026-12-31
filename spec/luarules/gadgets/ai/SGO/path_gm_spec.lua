---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local STRAIGHT, DIAGONAL = 12, 17
local FAR = 16777215

describe("SGO PathGM", function()
	local path ---@type table
	local world ---@type table
	local grid ---@type table
	local LABELS ---@type integer[] index -> the component of the cell, 0 for a wall

	local function cell(X, Z)
		return grid:GridToIndex(X, Z)
	end

	-- the step between two cells next to each other: both of c, and for a diagonal one of the cells at the sides too
	local function linkedBy(i, j, c)
		if LABELS[i] ~= c or LABELS[j] ~= c then
			return false
		end
		local X, Z = grid:IndexToGrid(i)
		local nextX, nextZ = grid:IndexToGrid(j)
		if X == nextX or Z == nextZ then
			return true
		end
		return LABELS[cell(nextX, Z)] == c or LABELS[cell(X, nextZ)] == c
	end

	local function new(sideX, sideZ)
		path, world = SgoAlly.new("path_gm", "PathGM", sideX, sideZ)
		grid = world.grid
		LABELS = {}
		for i = 1, grid.gridArea do
			LABELS[i] = 1
		end
	end

	-- a map made by chance from seed: walls, and cells of the components 1 and 2
	local function randomMap(seed, sideX, sideZ)
		new(sideX, sideZ)
		local state = seed
		local function nextValue(n) -- from 1 to n
			state = (state * 1103515245 + 12345) % 2147483648
			return math.floor(state / 65536) % n + 1
		end
		for i = 1, grid.gridArea do
			local value = nextValue(10)
			LABELS[i] = value <= 3 and 0 or value <= 5 and 2 or 1
		end
		return nextValue
	end

	local function links(c) -- index -> the cells linked by c
		local LINKS = {}
		for i = 1, grid.gridArea do
			LINKS[i] = {}
			for _, j in ipairs(grid.NEIGHBOURS[i]) do
				if linkedBy(i, j, c) then
					LINKS[i][#LINKS[i] + 1] = j
				end
			end
		end
		return LINKS
	end

	local function stepLength(i, j, COSTS)
		local X, Z = grid:IndexToGrid(i)
		local nextX, nextZ = grid:IndexToGrid(j)
		local length = (X == nextX or Z == nextZ) and STRAIGHT or DIAGONAL
		return length + (COSTS and COSTS:Get(j) or 0)
	end

	-- the definition: every step tried again until no path gets shorter
	local function shortest(LINKS, SOURCES, COSTS)
		local DISTANCE = {}
		for i = 1, grid.gridArea do
			DISTANCE[i] = FAR
		end
		for _, i in ipairs(SOURCES) do
			DISTANCE[i] = 0
		end
		local changed = true
		while changed do
			changed = false
			for i = 1, grid.gridArea do
				for _, j in ipairs(LINKS[i]) do
					if DISTANCE[i] + stepLength(i, j, COSTS) < DISTANCE[j] then
						DISTANCE[j] = DISTANCE[i] + stepLength(i, j, COSTS)
						changed = true
					end
				end
			end
		end
		return DISTANCE
	end

	local function randomCosts(nextValue, most)
		local COSTS = grid:NewDense()
		for i = 1, grid.gridArea do
			COSTS:Set(i, nextValue(most + 1) - 1)
		end
		return COSTS
	end

	local function cellsBack(from, to) -- the cells of the last path, from from to to
		local CELLS = { to }
		while CELLS[1] ~= from do
			table.insert(CELLS, 1, path.FROM[CELLS[1]])
		end
		return CELLS
	end

	describe("Dijkstra", function()
		it("finds the shortest paths to all the cells, the closest first, by the lowest index on a tie", function()
			for seed = 1, 6 do
				local nextValue = randomMap(seed, 14, 9)
				local COSTS = seed > 3 and randomCosts(nextValue, seed * 10) or nil
				for c = 1, 2 do
					local LINKS = links(c)
					local SOURCES = { nextValue(grid.gridArea), nextValue(grid.gridArea) }
					SOURCES[3] = SOURCES[1]
					local DISTANCE = shortest(LINKS, SOURCES, COSTS)
					local n = path:Dijkstra(LINKS, SOURCES, COSTS)
					local reached = 0
					for i = 1, grid.gridArea do
						assert.equal(DISTANCE[i], path.DISTANCE[i], "seed " .. seed .. " cell " .. i)
						reached = reached + (DISTANCE[i] < FAR and 1 or 0)
					end
					assert.equal(reached, n)
					for k = 2, n do
						assert.is_true(path.DISTANCE[path.ORDER[k - 1]] <= path.DISTANCE[path.ORDER[k]])
					end
					for k = 1, n do
						local j = path.ORDER[k]
						local from = 0
						for i = 1, grid.gridArea do
							for _, other in ipairs(LINKS[i]) do
								local through = DISTANCE[i] + stepLength(i, j, COSTS) == DISTANCE[j]
								if other == j and DISTANCE[j] > 0 and through and from == 0 then
									from = i
								end
							end
						end
						assert.equal(from, path.FROM[j])
					end
				end
			end
		end)
	end)

	describe("AStar", function()
		it(
			"is as long as Dijkstra, with and without costs, on maps made by chance; nil to another component",
			function()
				for seed = 1, 6 do
					local nextValue = randomMap(seed, 20, 15)
					local COSTS = seed > 3 and randomCosts(nextValue, seed * 20) or nil
					for c = 1, 2 do
						local LINKS = links(c)
						for _ = 1, 5 do
							local from = nextValue(grid.gridArea)
							local DISTANCE = shortest(LINKS, { from }, COSTS)
							for to = 1, grid.gridArea do
								local length = path:AStar(LINKS, from, to, COSTS)
								if from == to then -- the cell from is on c: Path sees to it
									assert.equal(0, length)
								elseif LABELS[from] == c and DISTANCE[to] < FAR then
									assert.equal(
										DISTANCE[to],
										length,
										"seed " .. seed .. " from " .. from .. " to " .. to
									)
									local CELLS, sum = cellsBack(from, to), 0
									for k = 2, #CELLS do
										assert.is_true(linkedBy(CELLS[k - 1], CELLS[k], c))
										sum = sum + stepLength(CELLS[k - 1], CELLS[k], COSTS)
									end
									assert.equal(length, sum)
								else
									assert.is_nil(length)
								end
							end
						end
					end
				end
			end
		)

		it("goes around a cell that costs more than the way around it", function()
			new(10, 5)
			local from, to = cell(1, 3), cell(10, 3)
			assert.equal(9 * STRAIGHT, path:AStar(links(1), from, to))
			local CELLS = cellsBack(from, to)
			assert.equal(10, #CELLS)
			for X, i in ipairs(CELLS) do
				assert.equal(cell(X, 3), i)
			end
			local COSTS = grid:NewDense()
			COSTS:Set(cell(5, 3), 30)
			assert.equal(7 * STRAIGHT + 2 * DIAGONAL, path:AStar(links(1), from, to, COSTS))
			for _, i in ipairs(cellsBack(from, to)) do
				assert.is_true(i ~= cell(5, 3))
			end
			COSTS:Set(cell(5, 3), 9) -- the way around is 1 longer
			assert.equal(9 * STRAIGHT + 9, path:AStar(links(1), from, to, COSTS))
		end)

		-- order 149, 5: from every part of a stretch of the middle line at once
		it("from more parts at once: each part from the closest of them", function()
			new(5, 1)
			local CLASS = { CELL = { 1, 2, 3, 4, 5 }, NEAR = { { 2 }, { 1, 3 }, { 2, 4 }, { 3 }, {} } }
			assert.equal(4, path:FromParts(CLASS, { 1, 4 })) -- the fifth is cut off
			assert.same({ 0, STRAIGHT, STRAIGHT, 0 }, { unpack(path.DISTANCE, 1, 4) })
			assert.equal(5, path:FromParts(CLASS, { 5, 2 }))
			assert.same({ STRAIGHT, 0, STRAIGHT, 2 * STRAIGHT, 0 }, { unpack(path.DISTANCE, 1, 5) })
		end)

		it("stays on the cells of its component", function()
			new(5, 5)
			for X = 1, 5 do -- a wall of the component 2 across the middle, with a gap of 1 at X = 5
				LABELS[cell(X, 3)] = X < 5 and 2 or 1
			end
			local length = path:AStar(links(1), cell(1, 1), cell(1, 5))
			assert.equal(2 * (2 * DIAGONAL + 2 * STRAIGHT), length) -- through the gap
			for _, i in ipairs(cellsBack(cell(1, 1), cell(1, 5))) do
				assert.equal(1, LABELS[i])
			end
			assert.is_nil(path:AStar(links(2), cell(1, 1), cell(1, 5)))
		end)
	end)

	it("a search after one with high costs has the short circle of buckets of its own, and the same paths", function()
		randomMap(3, 20, 15)
		for i = 1, grid.gridArea do
			LABELS[i] = math.min(LABELS[i], 1) -- the two components are one: 7 cells of 10
		end
		LABELS[1] = 1
		local LINKS, from = links(1), 1
		local function searched() -- the distances, the cells before and the order of Dijkstra, the cells before of A*
			local FOUND = { n = path:Dijkstra(LINKS, { from }), rings = { path.ring } }
			for i = 1, grid.gridArea do
				FOUND[i] = { path.DISTANCE[i], path.DISTANCE[i] < FAR and path.FROM[i] }
			end
			FOUND.ORDER = { unpack(path.ORDER, 1, FOUND.n) }
			FOUND.length = path:AStar(LINKS, from, path.ORDER[FOUND.n])
			FOUND.CELLS, FOUND.rings[2] = cellsBack(from, path.ORDER[FOUND.n]), path.ring
			return FOUND
		end
		local FRESH = searched()
		assert.same({ DIAGONAL + 1, 2 * DIAGONAL + 1 }, FRESH.rings)
		path:Dijkstra(LINKS, { from }, grid:NewDense(500))
		path:AStar(LINKS, from, FRESH.ORDER[2], grid:NewDense(500)) -- it stops with nodes in its buckets
		assert.same(FRESH, searched())
	end)

	it("makes no table in a search", function()
		local nextValue = randomMap(3, 20, 15)
		local COSTS = randomCosts(nextValue, 50)
		local LINKS = links(1)
		local ALL = { LINKS, links(2), [0] = links(0) }
		local PAIRS = {}
		for k = 1, 200 do
			PAIRS[k] = nextValue(grid.gridArea)
		end
		local SOURCES = { 1 }
		local function searches()
			for k = 1, 200, 2 do
				path:AStar(ALL[LABELS[PAIRS[k]]], PAIRS[k], PAIRS[k + 1], k % 4 == 1 and COSTS or nil)
				SOURCES[1] = PAIRS[k]
				path:Dijkstra(LINKS, SOURCES, k % 4 == 3 and COSTS or nil)
			end
		end
		searches() -- the first ones make the buckets and the lists as long as they need
		collectgarbage("collect")
		collectgarbage("stop")
		local before = collectgarbage("count")
		searches()
		local grown = collectgarbage("count") - before
		collectgarbage("restart")
		assert.is_true(grown < 1, grown .. " kb")
	end)
end)
