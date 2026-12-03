---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- BuildGM on small invented maps, against the rule of the engine done square by square on the same corners
-- (CGameHelper::Pos2BuildPos, GetBuildHeight and TestUnitBuildSquare, terrain only). Everything runs in an
-- environment of its own, so no global of the suite changes.
local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local ROOT = "luarules/gadgets/ai/"
local SQUARE = 8
local CELL = 256
local FAR = 10000000

-- name -> the fields of UnitDefs that the rule reads, and of ArmyGM's UNIT; the index of a name is its unit def ID
local LAND = { minWaterDepth = -FAR, maxWaterDepth = 0 }
local BUILDINGS = {
	{ name = "armmex", xsize = 4, zsize = 4, maxHeightDif = 40, minWaterDepth = -FAR, maxWaterDepth = FAR },
	{ name = "armsolar", xsize = 10, zsize = 10, maxHeightDif = 10.718, land = true },
	{ name = "corsolar", xsize = 10, zsize = 10, maxHeightDif = 10.718, land = true },
	{ name = "armlab", xsize = 12, zsize = 12, maxHeightDif = 16.979, land = true },
	{ name = "armap", xsize = 18, zsize = 12, maxHeightDif = 16.979, land = true },
	{ name = "armvp", xsize = 12, zsize = 12, maxHeightDif = 16.979, land = true, levelGround = false },
	{ name = "armsy", xsize = 12, zsize = 12, maxHeightDif = 0, minWaterDepth = 30, maxWaterDepth = FAR, float = 1 },
	{ name = "armuwmme", xsize = 8, zsize = 8, maxHeightDif = 40, minWaterDepth = 15, maxWaterDepth = FAR },
	{ name = "armeyes", xsize = 2, zsize = 2, maxHeightDif = 29, land = true, float = 5, levelGround = false },
	{ name = "armfdrag", xsize = 4, zsize = 4, maxHeightDif = 44, minWaterDepth = 1, maxWaterDepth = FAR, float = 8 },
	-- no such unit in BAR: a floater that stands on land too, with levelGround
	{
		name = "armraft",
		xsize = 6,
		zsize = 10,
		maxHeightDif = 10,
		minWaterDepth = -FAR,
		maxWaterDepth = FAR,
		float = 3,
	},
	{ name = "armgeo", xsize = 10, zsize = 10, maxHeightDif = 23.094, land = true, needGeo = true },
	{ name = "armuwfus", xsize = 12, zsize = 8, maxHeightDif = 10.718, minWaterDepth = 25, maxWaterDepth = FAR },
	-- left out: a copy of the scavengers, a building nothing builds, a unit that moves
	{ name = "armmex_scav", xsize = 4, zsize = 4, maxHeightDif = 40, land = true, side = "scav" },
	{ name = "armunbuilt", xsize = 4, zsize = 4, maxHeightDif = 40, land = true, unbuilt = true },
	{ name = "armck", xsize = 4, zsize = 4, maxHeightDif = 0, land = true, mobile = true },
}

local function unitDefs()
	local DEFS = {}
	for defID, BUILDING in ipairs(BUILDINGS) do
		DEFS[defID] = {
			name = BUILDING.name,
			xsize = BUILDING.xsize,
			zsize = BUILDING.zsize,
			maxHeightDif = BUILDING.maxHeightDif,
			minWaterDepth = BUILDING.land and LAND.minWaterDepth or BUILDING.minWaterDepth,
			maxWaterDepth = BUILDING.land and LAND.maxWaterDepth or BUILDING.maxWaterDepth,
			floatOnWater = BUILDING.float ~= nil,
			waterline = BUILDING.float or 0,
			levelGround = BUILDING.levelGround ~= false,
			needGeo = BUILDING.needGeo == true,
		}
	end
	return DEFS
end

local function army()
	local ARMY = { DEFS = {}, UNITS = {} }
	for defID, BUILDING in ipairs(BUILDINGS) do
		local UNIT = {
			name = BUILDING.name,
			defId = defID,
			isImmobile = not BUILDING.mobile,
			side = BUILDING.side or "arm",
			official = true,
			BUILDS = {},
		}
		ARMY.DEFS[defID], ARMY.UNITS[UNIT.name] = UNIT, UNIT
	end
	for _, BUILDING in ipairs(BUILDINGS) do
		if not BUILDING.unbuilt then
			table.insert(ARMY.UNITS.armck.BUILDS, BUILDING.name)
		end
	end
	return ARMY
end

-- GetGroundHeight of the engine on the corners: x and z clamped to the map less 1 elmo, then the triangle of the
-- square (CGround::InterpolateCornerHeight)
local function groundHeight(world)
	return function(x, z)
		x = math.min(math.max(x, 0), world.sideX * SQUARE - 1) / SQUARE
		z = math.min(math.max(z, 0), world.sideZ * SQUARE - 1) / SQUARE
		local ix, iz = math.floor(x), math.floor(z)
		local dx, dz = x - ix, z - iz
		if dx + dz < 1 then
			local h00 = world.corner(ix, iz)
			return h00 + dx * (world.corner(ix + 1, iz) - h00) + dz * (world.corner(ix, iz + 1) - h00)
		end
		local h11 = world.corner(ix + 1, iz + 1)
		return h11 + (1 - dx) * (world.corner(ix, iz + 1) - h11) + (1 - dz) * (world.corner(ix + 1, iz) - h11)
	end
end

-- BuildGM, with the real GridGM, on a map of sideX x sideZ cells whose corner v, w (in squares) is corner(v, w)
local function boot(cellsX, cellsZ, corner)
	local world = { sideX = cellsX * CELL / SQUARE, sideZ = cellsZ * CELL / SQUARE, lines = {} }
	local CORNERS, MIDDLES = {}, {} -- v -> w -> the corner; x -> z -> the average of the corners of the square
	for v = 0, world.sideX do
		CORNERS[v] = {}
		for w = 0, world.sideZ do
			CORNERS[v][w] = corner(v, w)
		end
	end
	for x = 0, world.sideX - 1 do
		MIDDLES[x] = {}
		for z = 0, world.sideZ - 1 do
			MIDDLES[x][z] = (CORNERS[x][z] + CORNERS[x + 1][z] + CORNERS[x][z + 1] + CORNERS[x + 1][z + 1]) * 0.25
		end
	end
	world.corner = function(v, w)
		return CORNERS[v][w]
	end
	world.MIDDLES = MIDDLES
	local env = SpecEnv.new({
		Game = { squareSize = SQUARE },
		Spring = { GetGroundHeight = groundHeight(world) },
		UnitDefs = unitDefs(),
	})
	env.shard_include = function(name)
		env.VFS.Include(ROOT .. "SGO/" .. name .. ".lua")
	end
	for _, name in ipairs({ "class", "aibase", "module" }) do
		env.VFS.Include(ROOT .. "shard_runtime/" .. name .. ".lua")
	end
	env.VFS.Include(ROOT .. "SGO/grid_gm.lua")
	env.VFS.Include(ROOT .. "SGO/build_gm.lua")
	local game = {
		SendToConsole = function(_, ...)
			world.lines[#world.lines + 1] = table.concat({ tostring((...)), select(2, ...) }, " ")
		end,
	}
	local ai = {
		Name = function()
			return "ShardGlobal"
		end,
	}
	local grid = env.GridGM()
	grid.ai, grid.game = ai, game
	grid.map = {
		MapDimensions = function()
			return { x = world.sideX, y = 0, z = world.sideZ }
		end,
		GetGroundHeight = function()
			return 0
		end,
	}
	grid:Init()
	ai.gridgm, ai.armygm = grid, army()
	local build = env.BuildGM()
	build.ai, build.game = ai, game
	build:Init()
	world.grid, world.env = grid, env
	return build, world
end

-- THE RULE, square by square

local function sizesOf(def, facing)
	if facing % 2 == 1 then
		return def.zsize, def.xsize
	end
	return def.xsize, def.zsize
end

local function engineSnap(position, size) -- Pos2BuildPos: BUILD_SQUARE_SIZE 16, SQUARE_SIZE 8
	if math.floor(size / 2) % 2 == 1 then
		return math.floor(position / 16) * 16 + 8
	end
	return math.floor((position + 8) / 16) * 16
end

local function middle(world, x, z) -- the centre height map: the average of the corners of the square
	return world.MIDDLES[x][z]
end

-- GetBuildHeight, for a centre already snapped
local function engineHeight(world, def, x, z)
	if not def.levelGround then
		local height = world.corner(x / 8, z / 8)
		return def.floatOnWater and math.max(0, height) or height
	end
	local px, pz = math.floor((x - 4) / 8), math.floor((z - 4) / 8)
	local sum, lowest, highest = 0, math.huge, -math.huge
	for _, corner in ipairs({ { px, pz }, { px, pz + 1 }, { px + 1, pz }, { px + 1, pz + 1 } }) do
		local height = world.corner(corner[1], corner[2])
		sum = sum + height
		lowest, highest = math.min(lowest, height), math.max(highest, height)
	end
	local average = sum / 4
	local low, high = highest - def.maxHeightDif, lowest + def.maxHeightDif
	if average < low and low < high then
		average = low + 0.01
	end
	if average > high and high > low then
		average = high - 0.01
	end
	if average < 0 and def.floatOnWater then
		average = -def.waterline
	end
	return average
end

-- TestUnitBuildSquare on the terrain, at a centre already snapped
local function engineFits(world, def, x, z, facing)
	local xsize, zsize = sizesOf(def, facing)
	local x1, z1 = math.floor(x / 8) - xsize / 2, math.floor(z / 8) - zsize / 2
	if x1 < 0 or z1 < 0 or x1 + xsize > world.sideX or z1 + zsize > world.sideZ then
		return false
	end
	local height = engineHeight(world, def, x, z)
	for sx = x1, x1 + xsize - 1 do
		for sz = z1, z1 + zsize - 1 do
			local ground = middle(world, sx, sz)
			local flat = math.abs(height - ground) <= def.maxHeightDif or def.floatOnWater and ground <= 0
			if not flat or ground < -def.maxWaterDepth or ground > -def.minWaterDepth then
				return false
			end
		end
	end
	return true
end

-- MAPS: corner(v, w) by the vertex in squares

local function random(seed) -- from 0 to n - 1
	local state = seed
	return function(n)
		state = (state * 1103515245 + 12345) % 2147483648
		return math.floor(state / 65536) % n
	end
end

local function noise(seed, sideX, sideZ, range) -- a corner function of random integers from 0 to range - 1
	local nextValue = random(seed)
	local HEIGHTS = {}
	for v = 0, sideX do
		HEIGHTS[v] = {}
		for w = 0, sideZ do
			HEIGHTS[v][w] = nextValue(range)
		end
	end
	return function(v, w)
		return HEIGHTS[v][w]
	end
end

local MAPS = {
	flat = function()
		return function()
			return 10
		end
	end,
	slopes = function() -- slopes of every steepness, in quarters of an elmo
		return function(v, w)
			return math.floor(4 * (12 * math.sin(v / 5) + 1.5 * w + 3 * math.cos(w / 3))) / 4
		end
	end,
	terraces = function() -- steps of 20 elmos across the diagonal: 3 corners of a square up, where the clamp counts
		return function(v, w)
			return 20 * math.floor((v + w) / 13)
		end
	end,
	coast = function(sideX, sideZ) -- from land at 40 down to water 150 deep, with some roughness
		local rough = noise(7, sideX, sideZ, 3)
		return function(v, w)
			return 40 - 2 * v + rough(v, w) + math.floor(w / 9)
		end
	end,
	shallows = function(sideX, sideZ) -- around 0, from 6 above to 6 below, with spots of land and of water
		local rough = noise(11, sideX, sideZ, 13)
		return function(v, w)
			return rough(v, w) - 6
		end
	end,
	rough = function(sideX, sideZ)
		local rough = noise(3, sideX, sideZ, 61)
		return function(v, w)
			return rough(v, w) - 30
		end
	end,
}

local function bootMap(name, cellsX, cellsZ)
	local sideX, sideZ = cellsX * CELL / SQUARE, cellsZ * CELL / SQUARE
	return boot(cellsX, cellsZ, MAPS[name](sideX, sideZ))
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

describe("SGO BuildGM", function()
	describe("classes", function()
		it("groups the buildings that the terrain treats the same, by unit def ID", function()
			local build, world = bootMap("flat", 2, 2)
			assert.same({}, warnings(world.lines))
			assert.equal(12, #build.CLASSES)
			assert.equal(build:ClassOf(2), build:ClassOf(3))
			assert.same({ 2, 3 }, build:ClassOf(2).DEFS)
			assert.is_true(build:ClassOf(12).needGeo)
			assert.is_false(build:ClassOf(4).needGeo)
			for _, defID in ipairs({ 14, 15, 16, 17 }) do
				assert.is_nil(build:ClassOf(defID))
			end
		end)

		it("has a window for every facing that the footprint has", function()
			local build = bootMap("flat", 2, 2)
			local square, oblong = build:ClassOf(4), build:ClassOf(5)
			assert.equal(square.ENTRIES[0], square.ENTRIES[1])
			assert.are_not.equal(oblong.ENTRIES[0], oblong.ENTRIES[1])
			assert.same({ 9, 6 }, { oblong.ENTRIES[0].WINDOW.wide, oblong.ENTRIES[0].WINDOW.deep })
			assert.same({ 6, 9 }, { oblong.ENTRIES[1].WINDOW.wide, oblong.ENTRIES[1].WINDOW.deep })
		end)

		it("works without buildings", function()
			local build, world = bootMap("flat", 1, 1)
			assert.same({}, warnings(world.lines))
			assert.is_false(build:Fits(99, 100, 100, 0))
			assert.equal(0, build:SitesIn(99, 1, 0, {}))
		end)
	end)

	describe("Snap", function()
		it(
			"puts a footprint of 2, 6, 10... squares across on the middle of a block, and the others on its corners",
			function()
				local build = bootMap("flat", 1, 1)
				assert.same({ 96, 96 }, { build:Snap(1, 100, 103.9, 0) }) -- 4 x 4
				assert.same({ 112, 80 }, { build:Snap(1, 104, 87.9, 0) })
				assert.same({ 104, 104 }, { build:Snap(2, 100, 111.9, 0) }) -- 10 x 10
				assert.same({ 120, 88 }, { build:Snap(2, 112, 80, 0) })
				assert.same({ 104, 112 }, { build:Snap(5, 100, 105, 0) }) -- 18 x 12 facing south
				assert.same({ 96, 104 }, { build:Snap(5, 100, 105, 1) }) -- 12 x 18 facing east
				assert.same({ 104, 112 }, { build:Snap(5, 100, 105, 2) })
			end
		)

		it("is Pos2BuildPos for every size, facing and position", function()
			local build = bootMap("flat", 1, 1)
			for defID, def in ipairs(unitDefs()) do
				for facing = 0, 3 do
					local xsize, zsize = sizesOf(def, facing)
					for position = -20, 300, 0.75 do
						local x, z = build:Snap(defID, position, position + 5, facing)
						assert.equal(engineSnap(position, xsize), x)
						assert.equal(engineSnap(position + 5, zsize), z)
					end
				end
			end
		end)
	end)

	-- every class and facing on every centre of a map, and out of it: a step of 16 from 4 snaps to every centre once;
	-- the centres in the map where a class fits and where it does not, by unit def ID
	local function compare(build, world)
		local DEFS = unitDefs()
		local FITTING, FAILING = {}, {}
		for defID = 1, #DEFS do
			local def = DEFS[defID]
			FITTING[defID], FAILING[defID] = 0, 0
			for facing = 0, 1 do
				local xsize, zsize = sizesOf(def, facing)
				for x = -12, world.sideX * SQUARE + 16, 16 do
					for z = -12, world.sideZ * SQUARE + 16, 16 do
						local fits = build:Fits(defID, x, z, facing)
						if build:ClassOf(defID) then
							local cx, cz = engineSnap(x, xsize), engineSnap(z, zsize)
							local expected = engineFits(world, def, cx, cz, facing)
							if fits ~= expected then
								error(
									string.format(
										"%s facing %d at %d, %d: %s",
										def.name,
										facing,
										cx,
										cz,
										tostring(fits)
									)
								)
							end
							local inside = cx - xsize * 4 >= 0 and cz - zsize * 4 >= 0
							inside = inside
								and cx + xsize * 4 <= world.sideX * SQUARE
								and cz + zsize * 4 <= world.sideZ * SQUARE
							FITTING[defID] = FITTING[defID] + (fits and 1 or 0)
							FAILING[defID] = FAILING[defID] + (inside and not fits and 1 or 0)
						else
							assert.is_false(fits)
						end
					end
				end
			end
		end
		return FITTING, FAILING
	end

	for _, name in ipairs({ "flat", "slopes", "terraces", "coast", "shallows", "rough" }) do
		it("fits where the rule of the engine does, on the map " .. name, function()
			local build, world = bootMap(name, 3, 2)
			assert.same({}, warnings(world.lines))
			compare(build, world)
		end)
	end

	it("finds where every class fits on some map, and where it does not", function()
		local FITTING, FAILING = {}, {}
		for _, name in ipairs({ "terraces", "coast", "rough" }) do
			local build, world = bootMap(name, 2, 2)
			local fitting, failing = compare(build, world)
			for defID = 1, 13 do
				FITTING[defID] = (FITTING[defID] or 0) + fitting[defID]
				FAILING[defID] = (FAILING[defID] or 0) + failing[defID]
			end
		end
		for defID = 1, 13 do
			assert.is_true(FITTING[defID] > 0, BUILDINGS[defID].name)
			assert.is_true(FAILING[defID] > 0, BUILDINGS[defID].name)
		end
	end)

	it("takes a position anywhere in the footprint's block, and the facings 2 and 3 as 0 and 1", function()
		local build, world = bootMap("slopes", 2, 2)
		for defID = 1, 13 do
			for facing = 0, 3 do
				for x = 0, world.sideX * SQUARE, 7.5 do
					local z = 300 + x / 5
					local cx, cz = build:Snap(defID, x, z, facing)
					assert.equal(build:Fits(defID, cx, cz, facing % 2), build:Fits(defID, x, z, facing))
				end
			end
		end
	end)

	it("needs the clamp of the height of the engine on the terraces", function()
		local _, world = bootMap("terraces", 3, 2)
		local DEFS = unitDefs()
		local def = DEFS[2]
		local changed = 0
		for x = 16, world.sideX * SQUARE - 16, 16 do
			for z = 16, world.sideZ * SQUARE - 16, 16 do
				local cx, cz = engineSnap(x, 10), engineSnap(z, 10)
				local clamped = engineFits(world, def, cx, cz, 0)
				def.maxHeightDif = 1000000 -- no clamp: the height is the average, the slope checked against 10.718
				local height = engineHeight(world, def, cx, cz)
				def.maxHeightDif = 10.718
				local x1, z1 = cx / 8 - 5, cz / 8 - 5
				local plain = x1 >= 0 and z1 >= 0 and x1 + 10 <= world.sideX and z1 + 10 <= world.sideZ
				for sx = x1, x1 + 9 do
					for sz = z1, z1 + 9 do
						plain = plain and math.abs(height - middle(world, sx, sz)) <= 10.718
					end
				end
				changed = changed + (plain ~= clamped and 1 or 0)
			end
		end
		assert.is_true(changed > 0)
	end)

	it("gives the height of the engine on every centre in the map", function()
		for _, name in ipairs({ "slopes", "terraces", "coast" }) do
			local build, world = bootMap(name, 2, 2)
			for defID, def in ipairs(unitDefs()) do
				if build:ClassOf(defID) then
					for x = 0, world.sideX * SQUARE, 8 do
						for z = 0, world.sideZ * SQUARE, 24 do
							local cx, cz = engineSnap(x, def.xsize), engineSnap(z, def.zsize)
							local x1, z1 = cx / 8 - def.xsize / 2, cz / 8 - def.zsize / 2
							local inside = x1 >= 0 and z1 >= 0 and x1 + def.xsize <= world.sideX
							inside = inside and z1 + def.zsize <= world.sideZ
							local height = build:Height(defID, x, z, 0)
							if inside then
								assert.near(engineHeight(world, def, cx, cz), height, 1e-9)
							else
								assert.is_nil(height)
							end
						end
					end
				end
			end
		end
	end)

	it("reads the last row and column of corners back from where GetGroundHeight reads them", function()
		local build, world = bootMap("rough", 1, 1)
		for _, corner in ipairs({ { 32, 5 }, { 7, 32 }, { 32, 32 }, { 0, 32 }, { 32, 0 } }) do
			assert.equal(world.corner(corner[1], corner[2]), build:corner(corner[1], corner[2]))
		end
	end)

	it("lists the centres that fit in a cell, in a table it clears", function()
		local build, world = bootMap("coast", 3, 2)
		local DEFS = unitDefs()
		local OUT = {}
		for defID, def in ipairs(DEFS) do
			for facing = 0, 1 do
				for i = 1, world.grid.gridArea do
					for k = 1, 600 do
						OUT[k] = -1
					end
					local count = build:SitesIn(defID, i, facing, OUT)
					local EXPECTED = {}
					local xsize, zsize = sizesOf(def, facing)
					local X, Z = world.grid:IndexToGrid(i)
					for x = (X - 1) * CELL, X * CELL - 1, 8 do
						for z = (Z - 1) * CELL, Z * CELL - 1, 8 do
							local cx, cz = engineSnap(x, xsize), engineSnap(z, zsize)
							if
								cx == x
								and cz == z
								and build:ClassOf(defID)
								and engineFits(world, def, x, z, facing)
							then
								EXPECTED[#EXPECTED + 1] = { x, z }
							end
						end
					end
					local GOT = {}
					for n = 1, count do
						GOT[n] = { OUT[2 * n - 1], OUT[2 * n] }
					end
					table.sort(GOT, function(a, b)
						return a[1] < b[1] or a[1] == b[1] and a[2] < b[2]
					end)
					assert.same(EXPECTED, GOT)
					assert.equal(2 * count, #OUT)
				end
			end
		end
	end)
end)
