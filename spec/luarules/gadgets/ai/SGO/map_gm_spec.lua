---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- Boots SGO with shard_null on a small invented map and reads the MapGM of its global object. Everything runs in an
-- environment of its own, so no global of the suite changes.
local SpecEnv = VFS.Include("spec/support/spec_env.lua")

-- 6 cells along X, 4 along Z
local ELMO_X, ELMO_Z = 1536, 1024

-- the ID of every example unit, and where it can go: the ground height at the point, and whether there is a wall
local EXAMPLES = {
	armcv = {
		id = 1,
		go = function(y, wall)
			return y >= 0 and not wall
		end,
	},
	armck = {
		id = 2,
		go = function(y, wall)
			return y >= 0 and not wall
		end,
	},
	armbeaver = {
		id = 3,
		go = function(_, wall)
			return not wall
		end,
	},
	armch = {
		id = 4,
		go = function(_, wall)
			return not wall
		end,
	},
	armcs = {
		id = 5,
		go = function(y)
			return y < -8
		end,
	},
	armacsub = {
		id = 6,
		go = function(y)
			return y < -15
		end,
	},
	armshltx = { id = 7 },
}

local function flat()
	return 10
end

local function never()
	return false
end

-- world = { height(x, z), wall(x, z), metals, geos, missing = name of a unit the game does not have }
local function newSpring(world, testMoveCalls)
	local byID = {}
	for _, example in pairs(EXAMPLES) do
		byID[example.id] = example
	end
	return {
		GetGameRulesParam = function(name)
			local n = string.match(name, "^mex_metal(%d+)$")
			return n and tonumber(n) * 100
		end,
		GetGroundNormal = function(x, z)
			return 0, 1, 0, world.wall(x, z) and 0.75 or 0.25
		end,
		TestMoveOrder = function(defID, x, y, z, _, _, _, testTerrain, testObjects, centerOnly)
			testMoveCalls[#testMoveCalls + 1] = { testTerrain, testObjects, centerOnly }
			assert.equal(world.height(x, z), y)
			return byID[defID].go(y, world.wall(x, z))
		end,
		-- the corners of a footprint of 192 elmos must be in the map, on land and off the walls
		TestBuildOrder = function(defID, x, _, z)
			assert.equal(EXAMPLES.armshltx.id, defID)
			for _, dx in ipairs({ -96, 96 }) do
				for _, dz in ipairs({ -96, 96 }) do
					local cornerX, cornerZ = x + dx, z + dz
					local out = cornerX < 0 or cornerZ < 0 or cornerX > ELMO_X or cornerZ > ELMO_Z
					if out or world.height(cornerX, cornerZ) < 0 or world.wall(cornerX, cornerZ) then
						return 0
					end
				end
			end
			return 2
		end,
	}
end

local function newExtras(world, drawings)
	local map = {
		GetGroundHeight = function(_, x, z)
			return world.height(x, z)
		end,
		GetMetalSpots = function()
			return world.metals or {}
		end,
		GetGeoSpots = function()
			return world.geos or {}
		end,
	}
	for _, name in ipairs({ "DrawRectangle", "DrawPoint", "EraseAll" }) do
		map[name] = function(_, ...)
			drawings[#drawings + 1] = { name, ... }
		end
	end
	local game = {
		GetTypeByName = function(_, name)
			local example = EXAMPLES[name]
			if not example or name == world.missing then
				return
			end
			return {
				ID = function()
					return example.id
				end,
			}
		end,
	}
	return { ["shard_runtime/shard_null/map"] = map, ["shard_runtime/shard_null/game"] = game }
end

-- The environment SGO runs in: its own require finds the AIs under luarules/gadgets/ai and runs every file in the
-- environment; the null map and game of shard_null get what SGO calls on them.
local function newEnv(world, drawings, testMoveCalls)
	local env = SpecEnv.new({
		Spring = newSpring(world, testMoveCalls),
		UnitDefs = {}, --no unit for ArmyGM
		FeatureDefs = {},
	})
	env.game_engine = {
		Map = function()
			return {
				MapDimensions = function()
					return { x = ELMO_X / 8, z = ELMO_Z / 8, y = 0 }
				end,
			}
		end,
	}
	local extras = newExtras(world, drawings)
	local loaded = {}
	env.package = { path = "luarules/gadgets/ai/?.lua", loaded = loaded }
	env.require = function(name)
		if loaded[name] ~= nil then
			return loaded[name]
		end
		local chunk = assert(loadfile((string.gsub(env.package.path, "%?", name))))
		setfenv(chunk, env)
		local result = chunk(name)
		if result == nil then
			result = true
		end
		loaded[name] = result
		for key, value in pairs(extras[name] or {}) do
			result[key] = value
		end
		return result
	end
	return env
end

-- Boots SGO on the world; returns the MapGM, the GridGM, the AI and what was recorded: the lines, the drawings and
-- the last arguments of every TestMoveOrder.
local function boot(world)
	world.height = world.height or flat
	world.wall = world.wall or never
	local recorded = { lines = {}, drawings = {}, testMoveCalls = {} }
	local env = newEnv(world, recorded.drawings, recorded.testMoveCalls)
	env.print = function(...)
		recorded.lines[#recorded.lines + 1] = table.concat({ tostring((...)), select(2, ...) }, " ")
	end
	env.require("SGO/boot")
	return env.ai.global.mapgm, env.ai.global.gridgm, env.ai, recorded
end

local function warnings(lines)
	local found = {}
	for _, line in ipairs(lines) do
		if string.find(line, "Warning", 1, true) then
			found[#found + 1] = line
		end
	end
	return found
end

-- how many cells of a dense layer hold each value
local function count(layer)
	local counts = {}
	for i = 1, layer.size do
		local value = layer:Get(i)
		counts[value] = (counts[value] or 0) + 1
	end
	return counts
end

local function areas(mapgm, mtype)
	local list = {}
	for n, network in ipairs(mapgm.NETWORK_DATA[mtype]) do
		list[n] = network.area
	end
	return list
end

-- columns 1 and 2 land, column 3 a wall, column 4 land, columns 5 and 6 water 100 deep
local function wallAndWater()
	return {
		height = function(x)
			if x > 1024 then
				return -100
			end
			return x > 512 and x <= 768 and 500 or 10
		end,
		wall = function(x)
			return x > 512 and x <= 768
		end,
	}
end

describe("SGO under shard_null", function()
	it("boots, and the global object holds GridGM, ArmyGM and MapGM, without a warning", function()
		local mapgm, gridgm, ai, recorded = boot({})

		assert.is_true(ai.loaded)
		assert.is_true(ai.global.loaded)
		assert.equal("MapGM", mapgm:Name())
		assert.equal("global", mapgm:Scope())
		assert.equal(mapgm, ai.mapgm)
		assert.equal(gridgm, ai.gridgm)
		assert.same({ "ArmyGM", "global" }, { ai.armygm:Name(), ai.armygm:Scope() })
		assert.same({}, warnings(recorded.lines))
	end)
end)

describe("SGO MapGM", function()
	describe("terrain", function()
		it("measures heights, water and slope of every cell", function()
			local mapgm, gridgm = boot(wallAndWater())
			local land, wall, water = gridgm:GridToIndex(1, 1), gridgm:GridToIndex(3, 4), gridgm:GridToIndex(6, 2)
			local TERRAIN = mapgm.TERRAIN

			assert.same({ 10, 10 }, { TERRAIN.LOWEST:Get(land), TERRAIN.HIGHEST:Get(land) })
			assert.same({ -100, -100 }, { TERRAIN.LOWEST:Get(water), TERRAIN.HIGHEST:Get(water) })
			assert.same({ 0, 0, 100 }, { TERRAIN.DEPTH:Get(land), TERRAIN.DEPTH:Get(wall), TERRAIN.DEPTH:Get(water) })
			assert.same({ 0.25, 0.75 }, { TERRAIN.SLOPE:Get(land), TERRAIN.SLOPE:Get(wall) })
		end)

		it("finds a hill under one sample of a cell, and the shore of a cell half in water", function()
			local mapgm, gridgm = boot({
				height = function(x, z)
					if x == 112 and z == 176 then
						return 90
					end
					return x > 256 and x < 384 and -30 or 10
				end,
			})
			local TERRAIN = mapgm.TERRAIN
			local shore = gridgm:GridToIndex(2, 1)

			assert.same({ 10, 90 }, { TERRAIN.LOWEST:Get(1), TERRAIN.HIGHEST:Get(1) })
			assert.same({ -30, 10, 30 }, {
				TERRAIN.LOWEST:Get(shore),
				TERRAIN.HIGHEST:Get(shore),
				TERRAIN.DEPTH:Get(shore),
			})
		end)

		it("measures the passable part of a cell on 9 points, terrain and centre only", function()
			-- the wall covers the first of the three columns of points of the cells with X = 3
			local mapgm, gridgm, _, recorded = boot({
				wall = function(x)
					return x > 512 and x < 612
				end,
			})
			local PASSABLE = mapgm.TERRAIN.PASSABLE

			assert.near(6 / 9, PASSABLE.veh:Get(gridgm:GridToIndex(3, 2)), 1e-9)
			assert.equal(1, PASSABLE.veh:Get(gridgm:GridToIndex(2, 2)))
			assert.equal(0, PASSABLE.shp:Get(gridgm:GridToIndex(3, 2)))
			assert.equal(1, PASSABLE.air:Get(gridgm:GridToIndex(3, 2)))
			assert.equal(9 * 6 * 24, #recorded.testMoveCalls)
			assert.same({ true, false, true }, recorded.testMoveCalls[1])
		end)

		it("tries every one of the 3 x 3 parts of a cell once", function()
			for partX = 0, 2 do
				for partZ = 0, 2 do
					local x1, z1 = partX * 85 + 20, partZ * 85 + 20
					local mapgm = boot({
						wall = function(x, z)
							return x > x1 and x < x1 + 45 and z > z1 and z < z1 + 45
						end,
					})
					assert.near(8 / 9, mapgm.TERRAIN.PASSABLE.veh:Get(1), 1e-9)
				end
			end
		end)
	end)

	describe("networks", function()
		it(
			"splits the land at a wall, the water is for ships and subs, hovers and amphibious cross the shore",
			function()
				local mapgm = boot(wallAndWater())

				assert.same({ 8, 4 }, areas(mapgm, "veh"))
				assert.same({ 8, 4 }, areas(mapgm, "bot"))
				assert.same({ 8, 12 }, areas(mapgm, "amp"))
				assert.same({ 8, 12 }, areas(mapgm, "hov"))
				assert.same({ 8 }, areas(mapgm, "shp"))
				assert.same({ 8 }, areas(mapgm, "sub"))
				assert.same({ 24 }, areas(mapgm, "air"))
			end
		)

		it("tells the network of a cell, 0 where there is none", function()
			local mapgm, gridgm = boot(wallAndWater())

			assert.equal(1, mapgm:NetworkAt("veh", gridgm:GridToIndex(2, 4)))
			assert.equal(0, mapgm:NetworkAt("veh", gridgm:GridToIndex(3, 2)))
			assert.equal(2, mapgm:NetworkAt("veh", gridgm:GridToIndex(4, 1)))
			assert.equal(0, mapgm:NetworkAt("veh", gridgm:GridToIndex(5, 1)))
			assert.equal(1, mapgm:NetworkAt("shp", gridgm:GridToIndex(5, 1)))
			assert.equal(1, mapgm:NetworkAt("air", gridgm:GridToIndex(3, 2)))
			assert.equal(0, mapgm:NetworkAt("none", 1))
			assert.equal(0, mapgm:NetworkAt("veh", nil))
		end)

		it("takes a cell passable for more than half of its points, and not one under", function()
			local function wallUpTo(limit)
				return {
					wall = function(x)
						return x > 512 and x < limit
					end,
				}
			end
			assert.same({ 24 }, areas(boot(wallUpTo(612)), "veh")) --6 points of 9
			assert.same({ 8, 12 }, areas(boot(wallUpTo(662)), "veh")) --3 points of 9
		end)

		it("gives a network the metal and geo spots of its cells", function()
			local world = wallAndWater()
			local left, right, inWall =
				{ x = 100, y = 10, z = 100 }, { x = 900, y = 10, z = 100 }, { x = 600, y = 500, z = 300 }
			local geo = { x = 1400, y = -100, z = 900 }
			world.metals, world.geos = { left, right, inWall }, { geo }
			local mapgm = boot(world)
			local veh, amp, air = mapgm.NETWORK_DATA.veh, mapgm.NETWORK_DATA.amp, mapgm.NETWORK_DATA.air

			assert.same({ mapgm.METALS[1] }, veh[1].METALS)
			assert.same({ mapgm.METALS[2] }, veh[2].METALS)
			assert.same({}, veh[2].GEOS)
			assert.same({ geo }, amp[2].GEOS)
			assert.equal(3, #air[1].METALS)
			assert.same({ geo }, air[1].GEOS)
		end)
	end)

	describe("resources", function()
		-- cells 1, 1 (two metal spots) and 2, 2 (one) touch by a corner, the geo of 6, 4 is alone, one spot is out
		local function spots()
			return {
				metals = {
					{ x = 100, y = 10, z = 100 },
					{ x = -50, y = 10, z = 100 },
					{ x = 200, y = 10, z = 100 },
					{ x = 300, y = 10, z = 400 },
				},
				geos = { { x = 1400, y = 10, z = 900 } },
			}
		end

		it("puts the spots and their metal in their cells, and skips only the spot out of the map", function()
			local mapgm, gridgm = boot(spots())
			local CELL = gridgm:GetCell(1, mapgm.RESOURCES)

			assert.same({ 1, gridgm:GridToIndex(2, 2), gridgm:GridToIndex(6, 4) }, mapgm.RESOURCES.LIST)
			assert.same({ mapgm.METALS[1], mapgm.METALS[3] }, CELL.METALS)
			assert.equal(100 + 300, CELL.metal)
			assert.equal(400, gridgm:GetCell(gridgm:GridToIndex(2, 2), mapgm.RESOURCES).metal)
			assert.equal(1, #gridgm:GetCell(gridgm:GridToIndex(6, 4), mapgm.RESOURCES).GEOS)
			assert.is_nil(gridgm:GetCell(gridgm:GridToIndex(4, 4), mapgm.RESOURCES))
		end)

		it("leaves the spots of the map as they are", function()
			local world = spots()
			boot(world)

			assert.same(spots().metals, world.metals)
			assert.same(spots().geos, world.geos)
		end)

		it("groups the cells with spots that touch, with the middle of their spots", function()
			local mapgm, gridgm = boot(spots())
			local GROUPS = mapgm.SPOT_GROUPS

			assert.equal(2, #GROUPS)
			assert.same({ 1, gridgm:GridToIndex(2, 2) }, GROUPS[1].CELLS)
			assert.equal(3, #GROUPS[1].SPOTS)
			assert.equal(800, GROUPS[1].metal)
			assert.same({ x = 200, y = 10, z = 200 }, GROUPS[1].POS)
			assert.same({ x = 1400, y = 10, z = 900 }, GROUPS[2].POS)
			assert.equal(1, mapgm.RESOURCES:Get(1).group)
			assert.equal(2, mapgm.RESOURCES:Get(gridgm:GridToIndex(6, 4)).group)
		end)

		it("has no group on a map with no spots", function()
			local mapgm = boot({})

			assert.same({}, mapgm.SPOT_GROUPS)
			assert.same({}, mapgm.RESOURCES.LIST)
		end)

		it("keeps one metal spot every 2 x 2 cells with more than 1024, and all of them up to 1024", function()
			local function metalMap(size)
				local metals = {}
				for n = 0, size - 1 do
					metals[n + 1] = { x = 10 + n % 48 * 32, y = 10, z = 10 + math.floor(n / 48) * 32 }
				end
				return { metals = metals }
			end

			assert.equal(1024, #boot(metalMap(1024)).METALS)
			assert.equal(6, #boot(metalMap(1025)).METALS)
		end)
	end)

	describe("buildable", function()
		it("is the part of the 5 points where the footprint fits: less on the edges of the map", function()
			local mapgm, gridgm = boot({})

			assert.equal(1, mapgm.BUILDABLE:Get(gridgm:GridToIndex(2, 2)))
			assert.equal(3 / 5, mapgm.BUILDABLE:Get(gridgm:GridToIndex(1, 2)))
			assert.equal(2 / 5, mapgm.BUILDABLE:Get(gridgm:GridToIndex(1, 1)))
			assert.same({ [1] = 8, [3 / 5] = 12, [2 / 5] = 4 }, count(mapgm.BUILDABLE))
		end)

		it("is 0 in water and where a wall leaves no room", function()
			local mapgm, gridgm = boot(wallAndWater())

			assert.equal(0, mapgm.BUILDABLE:Get(gridgm:GridToIndex(6, 2)))
			assert.equal(0, mapgm.BUILDABLE:Get(gridgm:GridToIndex(3, 2)))
			assert.equal(3 / 5, mapgm.BUILDABLE:Get(gridgm:GridToIndex(2, 2)))
		end)
	end)

	it("warns about an example unit the game does not have, and its mtype goes nowhere", function()
		local mapgm, _, _, recorded = boot({ missing = "armcv" })

		assert.equal(1, #warnings(recorded.lines))
		assert.same({}, mapgm.NETWORK_DATA.veh)
		assert.same({ 24 }, areas(mapgm, "bot"))
	end)

	describe("debug drawing", function()
		it("is off", function()
			local _, _, _, recorded = boot({})

			assert.same({}, recorded.drawings)
		end)

		it("draws the spots, the groups, the buildable cells and the networks, a channel each", function()
			local world = wallAndWater()
			world.metals, world.geos = { { x = 100, y = 10, z = 100 } }, { { x = 1400, y = -100, z = 900 } }
			local mapgm, _, _, recorded = boot(world)
			mapgm.drawDebug = true

			mapgm:DrawDebug()

			local rectangles, points, erased = {}, 0, 0
			for _, drawing in ipairs(recorded.drawings) do
				local name = drawing[1]
				if name == "DrawRectangle" then
					local channel = drawing[7]
					rectangles[channel] = (rectangles[channel] or 0) + 1
				elseif name == "DrawPoint" then
					points = points + 1
				else
					erased = erased + 1
				end
			end
			assert.equal(9, erased)
			assert.equal(2 + 2, points)
			assert.same({ 2, 12, 12, 12, 20, 20, 8, 8, 24 }, rectangles)
		end)
	end)
end)
