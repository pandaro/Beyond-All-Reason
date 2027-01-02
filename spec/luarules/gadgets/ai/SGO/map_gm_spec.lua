---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- Boots SGO with shard_null on a small invented map and reads the MapGM of its global object. Everything runs in an
-- environment of its own, so no global of the suite changes.
local SpecEnv = VFS.Include("spec/support/spec_env.lua")

-- 6 cells along X, 4 along Z; 192 x 128 squares of 8 elmos, 32 x 32 in a cell
local ELMO_X, ELMO_Z = 1536, 1024
local SQUARES_X, SQUARES_Z = ELMO_X / 8, ELMO_Z / 8

-- GetGroundHeight of the engine: x and z are clamped to the map less 1 elmo, and where that cuts them the height comes
-- from the triangle of the square (CGround::InterpolateCornerHeight) of the heights of the corners, world.height
local function groundHeight(world, x, z)
	local lastX, lastZ = ELMO_X - 1, ELMO_Z - 1
	if x < lastX and z < lastZ then
		return world.height(x, z)
	end
	x, z = math.min(math.max(x, 0), lastX) / 8, math.min(math.max(z, 0), lastZ) / 8
	local ix, iz = math.floor(x), math.floor(z)
	local dx, dz = x - ix, z - iz
	if dx + dz < 1 then
		local h00 = world.height(ix * 8, iz * 8)
		return h00 + dx * (world.height(ix * 8 + 8, iz * 8) - h00) + dz * (world.height(ix * 8, iz * 8 + 8) - h00)
	end
	local h11 = world.height(ix * 8 + 8, iz * 8 + 8)
	return h11
		+ (1 - dx) * (world.height(ix * 8, iz * 8 + 8) - h11)
		+ (1 - dz) * (world.height(ix * 8 + 8, iz * 8) - h11)
end
local FLAT, STEEP = 0.05, 0.75 --slopes: every class passes on the first, only the spiders on the second

-- the ID of every example unit, and its moveDef as the engine gives it: smClass 0 Tank, 1 KBot, 2 Hover, 3 Ship
local EXAMPLES = {
	armcv = { id = 1, moveDef = { smClass = 0, maxSlope = 0.109, depth = 20 } },
	armck = { id = 2, moveDef = { smClass = 1, maxSlope = 0.412, depth = 20 } },
	armbeaver = { id = 3, moveDef = { smClass = 0, maxSlope = 0.412, depth = 5000 } },
	armspid = { id = 9, moveDef = { smClass = 1, maxSlope = 1, depth = 20 } },
	armch = { id = 4, moveDef = { smClass = 2, maxSlope = 0.161, depth = 1000000 } },
	armcs = { id = 5, moveDef = { smClass = 3, maxSlope = 1, depth = 8 } },
	armacsub = { id = 6, moveDef = { smClass = 3, maxSlope = 1, depth = 15 } },
	armcom = { id = 10, moveDef = { smClass = 1, maxSlope = 0.412, depth = 5000 } },
	armshltx = { id = 7 },
	armshltxuw = { id = 8 },
	armmex = { id = 11 },
}
local MTYPES = { "veh", "bot", "amp", "spider", "hov", "shp", "sub" }
local MOVEDEFS = { --mtype -> moveDef of its example
	veh = EXAMPLES.armcv.moveDef,
	bot = EXAMPLES.armck.moveDef,
	amp = EXAMPLES.armbeaver.moveDef,
	spider = EXAMPLES.armspid.moveDef,
	hov = EXAMPLES.armch.moveDef,
	shp = EXAMPLES.armcs.moveDef,
	sub = EXAMPLES.armacsub.moveDef,
	com = EXAMPLES.armcom.moveDef,
}
local ALL_SPEEDS = { 1, 1, 1, 1 } --of a terrain type: Tank, KBot, Hover, Ship

local LAB = { xsize = 12, zsize = 8 } --the lab of world.lab: 96 x 64 elmos, facing south

-- the footprint of two units in squares of 8 and the moveDefs, as in UnitDefs; not in the array part, so ArmyGM
-- sees no unit
local function unitDefs()
	local DEFS = {
		[7] = { xsize = 24, zsize = 24 },
		[8] = { xsize = 24, zsize = 24 },
		[11] = { xsize = 8, zsize = 8 }, -- armmex: 64 elmos
	}
	for _, example in pairs(EXAMPLES) do
		if example.moveDef then
			DEFS[example.id] = { moveDef = example.moveDef }
		end
	end
	return setmetatable({}, { __index = DEFS })
end

local function flat()
	return 10
end

local function never()
	return false
end

local function plain()
	return 0
end

-- world = { height(x, z) at the corners of the squares, wall(x, z), slope(x, z) of a square of 16 elmos (STEEP on a
-- wall, FLAT elsewhere if not given), terrain(x, z) its type, TYPES[type] = its speeds, metals, geos, missing = name
-- of a unit the game does not have, blocked(x, z) true where a building stands, mexCount the mex_count of the spot
-- finder, metal(x, z) the metal of the square of the metal map of 16 elmos at x, z, radius of an extractor (24) }
local function speedsOf(world, terrainType)
	return world.TYPES and world.TYPES[terrainType] or ALL_SPEEDS
end

local function newSpring(world, recorded)
	return {
		GetGaiaTeamID = function()
			return 1
		end,
		GetTeamList = function(allyId)
			return allyId and { 0 } or { 0, 1 }
		end,
		GetTeamAllyTeamID = function(teamId)
			return teamId
		end,
		GetMapStartPositions = function()
			return {}
		end,
		GetTeamStartPosition = function() end, -- no start: the places of the base are not made
		GetTeamUnits = function() --[[ no units ]]
		end,
		GetGameRulesParam = function(name)
			if name == "mex_count" then
				return world.mexCount
			end
			local n = string.match(name, "^mex_metal(%d+)$")
			return n and tonumber(n) * 100
		end,
		Pos2BuildPos = function(defID, x, y, z) -- a footprint of 64 elmos has its centre on a step of 16
			assert.equal(EXAMPLES.armmex.id, defID)
			return math.floor((x + 8) / 16) * 16, y, math.floor((z + 8) / 16) * 16
		end,
		GetMetalAmount = function(mx, mz) -- of the square of the metal map, as the engine: by its index
			assert.is_true(mx >= 0 and mz >= 0 and mx < ELMO_X / 16 and mz < ELMO_Z / 16)
			return world.metal and world.metal(mx * 16 + 8, mz * 16 + 8) or 0
		end,
		GetGroundHeight = function(x, z)
			recorded.groundCalls = recorded.groundCalls + 1
			return groundHeight(world, x, z)
		end,
		GetGroundNormal = function(x, z)
			recorded.groundCalls = recorded.groundCalls + 1
			return 0, 1, 0, world.slope(x, z)
		end,
		TestMoveOrder = function(defID, x, y, z, dx, dy, dz, testTerrain, testObjects, centreOnly)
			local CALL = { defID, x, y, z, dx, dy, dz, testTerrain, testObjects, centreOnly }
			recorded.moveCalls[#recorded.moveCalls + 1] = CALL
			return not (world.blocked and world.blocked(x, z))
		end,
		GetGroundInfo = function(x, z)
			recorded.infoCalls = recorded.infoCalls + 1
			--as the engine: the index first, then name, metal...; its doc wrongly lists ix, iz before
			return world.terrain(x, z), "type", 0
		end,
		GetTerrainTypeData = function(terrainType)
			assert.is_true(terrainType >= 0 and terrainType <= 255)
			local SPEEDS = speedsOf(world, terrainType)
			return terrainType, "type", 1, SPEEDS[1], SPEEDS[2], SPEEDS[3], SPEEDS[4]
		end,
		-- the corners of a footprint of 192 elmos (64 for armmex) must be in the map and off the walls: on land for
		-- armshltx and armmex, at least 30 deep for armshltxuw
		TestBuildOrder = function(defID, x, _, z)
			local under, half = defID == EXAMPLES.armshltxuw.id, defID == EXAMPLES.armmex.id and 32 or 96
			assert.is_true(under or defID == EXAMPLES.armshltx.id or defID == EXAMPLES.armmex.id)
			recorded.buildCalls[#recorded.buildCalls + 1] = { defID, x, z }
			for _, dx in ipairs({ -half, half }) do
				for _, dz in ipairs({ -half, half }) do
					local cornerX, cornerZ = x + dx, z + dz
					assert.is_true(cornerX >= 0 and cornerZ >= 0 and cornerX <= ELMO_X and cornerZ <= ELMO_Z)
					local y = world.height(cornerX, cornerZ)
					local ground
					if under then
						ground = y <= -30
					else
						ground = y >= 0
					end
					if not ground or world.wall(cornerX, cornerZ) then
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
			return groundHeight(world, x, z)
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
local function newEnv(world, recorded)
	local env = SpecEnv.new({
		Game = setmetatable({
			squareSize = 8,
			metalMapSquareSize = 16,
			extractorRadius = world.radius or 24,
			windMin = 0,
			windMax = 3,
			gameID = world.gameID,
		}, { __index = Game }),
		Spring = newSpring(world, recorded),
		UnitDefs = unitDefs(),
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
	local extras = newExtras(world, recorded.drawings)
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

local function completed(world)
	world.height = world.height or flat
	world.wall = world.wall or never
	world.slope = world.slope or function(x, z)
		return world.wall(x, z) and STEEP or FLAT
	end
	world.terrain = world.terrain or plain
	return world
end

-- Boots SGO on the world; returns the MapGM, the GridGM, the AI and what was recorded: the lines, the drawings, the
-- calls of TestBuildOrder and how many of GetGroundInfo, and of GetGroundHeight and GetGroundNormal together.
local function boot(world)
	completed(world)
	local recorded = { lines = {}, drawings = {}, buildCalls = {}, moveCalls = {}, infoCalls = 0, groundCalls = 0 }
	local env = newEnv(world, recorded)
	recorded.env = env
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

local function areas(mapgm, mtype) --of the components, in cells
	local list = {}
	for n, area in ipairs(mapgm.NETWORK_DATA[mtype].AREA) do
		list[n] = area
	end
	return list
end

local function centre(q) --of the square q, in elmos
	return q * 8 + 4
end

-- the passable part of the cells of the row Z = 1, from X = 1 to 6, as a string of digits from 0 to 9
local function firstRow(mapgm, gridgm, mtype)
	local digits = {}
	for X = 1, 6 do
		digits[X] = tostring(math.floor(mapgm.TERRAIN.PASSABLE[mtype]:Get(gridgm:GridToIndex(X, 1)) * 9 + 0.5))
	end
	return table.concat(digits)
end

-- columns 1 and 2 land, column 3 a wall, column 4 land, columns 5 and 6 water 100 deep
local function wallAndWater()
	return {
		height = function(x)
			if x >= 1024 then
				return -100
			end
			return x > 512 and x < 768 and 500 or 10
		end,
		wall = function(x)
			return x > 512 and x < 768
		end,
	}
end

-- a ring of squares that do not pass around the squares from first to last, on both axes
local function ring(first, last)
	local function onRing(v)
		return v == first - 1 or v == first or v == last + 1 or v == last + 2
	end
	local function within(v)
		return v >= first - 1 and v <= last + 2
	end
	return {
		height = function(x, z)
			local vx, vz = x / 8, z / 8
			if within(vx) and within(vz) and (onRing(vx) or onRing(vz)) then
				return -100
			end
			return 10
		end,
	}
end

-- the definition: the rule of the engine on a square, and the components of the squares that pass, with 4 neighbours,
-- numbered from the first square row after row
local function definedPasses(world, moveDef, qx, qz)
	local height = -math.huge
	for _, corner in ipairs({ { 0, 0 }, { 8, 0 }, { 0, 8 }, { 8, 8 } }) do
		height = math.max(height, world.height(qx * 8 + corner[1], qz * 8 + corner[2]))
	end
	local x, z = math.floor(qx / 2) * 16 + 8, math.floor(qz / 2) * 16 + 8
	if speedsOf(world, world.terrain(x, z))[moveDef.smClass + 1] <= 0 then
		return false
	end
	local slope = world.slope(x, z)
	if moveDef.smClass <= 1 then
		return slope <= moveDef.maxSlope and -height <= moveDef.depth
	elseif moveDef.smClass == 2 then
		return height < 0 or slope <= moveDef.maxSlope
	end
	return -height >= moveDef.depth
end

local function definedComponents(world, moveDef) --LABEL[qz * SQUARES_X + qx + 1], 0 where it does not pass; count
	local LABEL = {} ---@type table<integer, integer>
	local count = 0
	for qz = 0, SQUARES_Z - 1 do
		for qx = 0, SQUARES_X - 1 do
			LABEL[qz * SQUARES_X + qx + 1] = definedPasses(world, moveDef, qx, qz) and -1 or 0
		end
	end
	for start = 1, SQUARES_X * SQUARES_Z do
		if LABEL[start] == -1 then
			count = count + 1
			LABEL[start] = count
			local queue = { start } ---@type number[]
			local head = 1
			while head <= #queue do
				local k = queue[head]
				head = head + 1
				local qx = (k - 1) % SQUARES_X
				local NEXT = {
					qx > 0 and k - 1 or nil,
					qx < SQUARES_X - 1 and k + 1 or nil,
					k > SQUARES_X and k - SQUARES_X or nil,
					k + SQUARES_X <= SQUARES_X * SQUARES_Z and k + SQUARES_X or nil,
				}
				for m = 1, 4 do
					local near = NEXT[m]
					if near and LABEL[near] == -1 then
						LABEL[near] = count
						queue[#queue + 1] = near
					end
				end
			end
		end
	end
	return LABEL, count
end

-- the parts of the definition: SQUARES[k] -> a name, the same for the squares of a label that a flood with 4
-- neighbours joins without leaving the cell; nil where the label is 0
local function localParts(LABEL)
	local PART = {}
	local count = 0
	for start = 1, SQUARES_X * SQUARES_Z do
		if LABEL[start] > 0 and not PART[start] then
			count = count + 1
			PART[start] = count
			local queue = { start } ---@type number[]
			local head = 1
			while head <= #queue do
				local k = queue[head]
				head = head + 1
				local qx, qz = (k - 1) % SQUARES_X, math.floor((k - 1) / SQUARES_X)
				local NEXT = {
					qx % 32 > 0 and k - 1 or false,
					qx % 32 < 31 and k + 1 or false,
					qz % 32 > 0 and k - SQUARES_X or false,
					qz % 32 < 31 and k + SQUARES_X or false,
				}
				for m = 1, 4 do
					local near = NEXT[m]
					if near and LABEL[near] > 0 and not PART[near] then
						PART[near] = count
						queue[#queue + 1] = near
					end
				end
			end
		end
	end
	return PART
end

-- the lengths of the shortest paths from a part to the others, every step tried again until no path gets shorter
local function shortestParts(gridgm, CLASS, from)
	local DISTANCE = { [from] = 0 }
	local changed = true
	while changed do
		changed = false
		for node = 1, CLASS.nodes do
			for _, other in ipairs(DISTANCE[node] and CLASS.NEAR[node] or {}) do
				local X, Z = gridgm:IndexToGrid(CLASS.CELL[node])
				local nextX, nextZ = gridgm:IndexToGrid(CLASS.CELL[other])
				local length = DISTANCE[node] + ((X == nextX or Z == nextZ) and 12 or 17)
				if length < (DISTANCE[other] or math.huge) then
					DISTANCE[other] = length
					changed = true
				end
			end
		end
	end
	return DISTANCE
end

-- a map made by chance from seed: heights and slopes in patches of 4 squares with some single changes, and on half of
-- the maps a terrain type where Tanks and Hovers do not go
local function randomWorld(seed)
	local state = seed
	local function nextValue(n) --from 1 to n
		state = (state * 1103515245 + 12345) % 2147483648
		return math.floor(state / 65536) % n + 1
	end
	local HEIGHTS, SLOPES, TYPES = { 12, 3, -9, -16, -25, -120 }, { 0.02, 0.12, 0.15, 0.3, 0.5, 0.95 }, {}
	local CORNER, PATCH_SLOPE = {}, {}
	for vz = 0, SQUARES_Z do
		for vx = 0, SQUARES_X do
			local k = vz * (SQUARES_X + 1) + vx
			if vx % 4 == 0 and vz % 4 == 0 or nextValue(5) == 1 then
				CORNER[k] = HEIGHTS[nextValue(#HEIGHTS)]
			else
				CORNER[k] = CORNER[(vz - vz % 4) * (SQUARES_X + 1) + vx - vx % 4]
			end
		end
	end
	for sz = 0, SQUARES_Z / 2 - 1 do
		for sx = 0, SQUARES_X / 2 - 1 do
			local k = sz * SQUARES_X / 2 + sx
			if sx % 2 == 0 and sz % 2 == 0 or nextValue(3) == 1 then
				PATCH_SLOPE[k] = SLOPES[nextValue(#SLOPES)]
			else
				PATCH_SLOPE[k] = PATCH_SLOPE[(sz - sz % 2) * SQUARES_X / 2 + sx - sx % 2]
			end
			TYPES[k] = seed % 2 == 0 and nextValue(4) == 1 and 1 or 0
		end
	end
	return {
		height = function(x, z)
			return CORNER[(z / 8) * (SQUARES_X + 1) + x / 8]
		end,
		slope = function(x, z)
			return PATCH_SLOPE[math.floor(z / 16) * SQUARES_X / 2 + math.floor(x / 16)]
		end,
		terrain = function(x, z)
			return TYPES[math.floor(z / 16) * SQUARES_X / 2 + math.floor(x / 16)]
		end,
		TYPES = { [1] = { 0, 1, 0, 1 } },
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
		assert.same({ "armcv", "armck", "armbeaver", "armspid", "armch", "armcs", "armacsub" }, {
			mapgm.EXAMPLES.veh,
			mapgm.EXAMPLES.bot,
			mapgm.EXAMPLES.amp,
			mapgm.EXAMPLES.spider,
			mapgm.EXAMPLES.hov,
			mapgm.EXAMPLES.shp,
			mapgm.EXAMPLES.sub,
		})
		assert.is_nil(mapgm.EXAMPLES.air)
		assert.same({ "ArmyGM", "global" }, { ai.armygm:Name(), ai.armygm:Scope() })
		assert.same({}, warnings(recorded.lines))
	end)

	it("the ally object holds the dynamic grids, and runs them in the calendar of SGO", function()
		local _, _, ai, recorded = boot({})

		local names = { "EnemyAM", "AlliesAM" }
		for _, name in ipairs({ "EcoAM", "ControlAM", "StaticAM", "DamageAM", "ScoutedAM", "SignalsAM" }) do
			names[#names + 1] = name
		end
		for _, name in ipairs(names) do
			local module = ai.ally[string.lower(name)]
			assert.same({ name, "ally" }, { module:Name(), module:Scope() })
			assert.equal(module, ai[string.lower(name)])
		end
		local scheduled = { -- module:method period: one pace for all but the dgun
			"EnemyAM:Update 57",
			"EnemyAM:UpdateThreat 57",
			"EnemyAM:UpdateBlobs 57",
			"AlliesAM:Update 57",
			"EcoAM:Update 57",
			"ControlAM:Update 57",
			"StaticAM:Update 57",
			"DamageAM:Update 57",
			"ScoutedAM:Update 57",
			"EconomyTM:Update 57",
			"ManagementTM:Update 57",
			"TacticTM:Update 57",
			"BuildersTM:Update 57",
			"RaiderTM:Hunt 15",
			"ScoutTM:Alarms 15",
			"CommanderTM:LookDgun 8",
			"LabsTM:Update 57",
			"RaiderTM:Update 57",
			"MilitaryTM:Plan 57",
			"MilitaryTM:React 57",
			"AirTM:Update 57",
			"ScoutTM:Update 57",
		}
		local calendar = {}
		for n, ENTRY in ipairs(ai.SCHEDULE) do
			calendar[n] = string.format("%s:%s %d", ENTRY[1], ENTRY[2], ENTRY[3])
		end
		assert.same(scheduled, calendar)
		assert.same({}, ai.MScheduler)
		assert.same({}, warnings(recorded.lines))
	end)
end)

describe("SGO MapGM", function()
	describe("terrain", function()
		it("measures the water of every cell", function()
			local mapgm, gridgm = boot(wallAndWater())
			local land, wall, water = gridgm:GridToIndex(1, 1), gridgm:GridToIndex(3, 4), gridgm:GridToIndex(6, 2)
			local DEPTH = mapgm.TERRAIN.DEPTH

			assert.same({ 0, 0, 100 }, { DEPTH:Get(land), DEPTH:Get(wall), DEPTH:Get(water) })
		end)

		it("finds a pond under one sample of a cell, and the shore of a cell half in water", function()
			local mapgm, gridgm = boot({
				height = function(x, z)
					if x == 112 and z == 176 then
						return -50
					end
					return x > 256 and x < 384 and -30 or 10
				end,
			})
			local DEPTH = mapgm.TERRAIN.DEPTH

			assert.same({ 50, 30 }, { DEPTH:Get(1), DEPTH:Get(gridgm:GridToIndex(2, 1)) })
		end)
	end)

	describe("passable", function()
		it("is by the slope of the square of 16 elmos and the maxSlope; water saves only hovers", function()
			local SLOPES = { 0.3, 0.9, FLAT, 0.9, 0.15, 0.109 } --by column of cells; the last one as steep as veh goes
			local mapgm, gridgm = boot({
				height = function(x)
					if x >= 768 and x <= 1024 then
						return -100
					end
					return x >= 256 and x < 512 and 0 or 10 --a hover needs water under 0
				end,
				slope = function(x)
					return SLOPES[math.floor(x / 256) + 1]
				end,
			})

			assert.equal("009009", firstRow(mapgm, gridgm, "veh"))
			assert.equal("909099", firstRow(mapgm, gridgm, "bot"))
			assert.equal("909099", firstRow(mapgm, gridgm, "amp"))
			assert.equal("999099", firstRow(mapgm, gridgm, "spider"))
			assert.equal("009999", firstRow(mapgm, gridgm, "hov"))
			assert.equal("000900", firstRow(mapgm, gridgm, "shp"))
			assert.equal("000900", firstRow(mapgm, gridgm, "sub"))
			assert.equal("999999", firstRow(mapgm, gridgm, "air"))
		end)

		it("is by the depth of the highest corner of the square: as deep as depth passes, for a ship too", function()
			local HEIGHTS = { 10, -10, -15, -20, -21, -100 } --by column of cells; a corner on a border takes the deeper
			local mapgm, gridgm = boot({
				height = function(x)
					return HEIGHTS[math.min(6, math.floor(x / 256) + 1)]
				end,
			})

			for _, mtype in ipairs({ "veh", "bot", "spider" }) do
				assert.equal("999900", firstRow(mapgm, gridgm, mtype), mtype)
			end
			assert.equal("999999", firstRow(mapgm, gridgm, "amp"))
			assert.equal("999999", firstRow(mapgm, gridgm, "hov"))
			assert.equal("099999", firstRow(mapgm, gridgm, "shp"))
			assert.equal("009999", firstRow(mapgm, gridgm, "sub"))
		end)

		it("is the exact part of the squares of the cell", function()
			-- the wall covers 6 squares of 16 elmos, 12 of the 32 columns of squares of the cells with X = 3
			local mapgm, gridgm = boot({
				wall = function(x)
					return x > 512 and x < 612
				end,
			})
			local PASSABLE = mapgm.TERRAIN.PASSABLE

			assert.equal(20 / 32, PASSABLE.veh:Get(gridgm:GridToIndex(3, 2)))
			assert.equal(1, PASSABLE.veh:Get(gridgm:GridToIndex(2, 2)))
			assert.equal(1, PASSABLE.spider:Get(gridgm:GridToIndex(3, 2)))
			assert.equal(0, PASSABLE.shp:Get(gridgm:GridToIndex(3, 2)))
			assert.equal(1, PASSABLE.air:Get(gridgm:GridToIndex(3, 2)))
		end)

		it("makes land of the 4 squares around a corner out of the water", function()
			local mapgm, gridgm = boot({
				height = function(x, z)
					return x == 512 and z == 512 and 5 or -100
				end,
			})
			local corner = { gridgm:GridToIndex(2, 2), gridgm:GridToIndex(3, 2), gridgm:GridToIndex(2, 3) }
			corner[4] = gridgm:GridToIndex(3, 3)

			for _, i in ipairs(corner) do
				assert.equal(1023 / 1024, mapgm.TERRAIN.PASSABLE.shp:Get(i))
				assert.equal(1 / 1024, mapgm.TERRAIN.PASSABLE.veh:Get(i))
				assert.equal(0, mapgm:NetworkAt("veh", i)) --too little of it passes
			end
			local OUT = {}
			assert.equal(1, mapgm:ComponentsIn("veh", corner[4], OUT))
			assert.same({ 1, 1 }, OUT)
			assert.equal(1, mapgm:ComponentAt("veh", centre(63), centre(63)))
			assert.equal(1, mapgm:ComponentAt("veh", centre(64), centre(64)))
			assert.equal(0, mapgm:ComponentAt("veh", centre(65), centre(64)))
			assert.same({ 4 / 1024 }, areas(mapgm, "veh"))
			assert.is_true(mapgm:Linked("veh", corner[1], corner[2]))
			assert.is_true(mapgm:Linked("veh", corner[1], corner[4]))
			assert.is_true(mapgm:Linked("veh", corner[2], corner[3]))
			assert.is_false(mapgm:Linked("veh", gridgm:GridToIndex(1, 2), corner[1]))
		end)

		it(
			"reads the last row and column of corners where the engine holds them, not where it clamps the read",
			function()
				-- every corner is 40 under water but the ones of the last column, 19: the read at the edge of the map,
				-- clamped 1 elmo in, comes back 21.6 under, too deep for a vehicle (20), where the corner is not
				local mapgm = boot({
					height = function(x)
						return x >= ELMO_X and -19 or -40
					end,
				})

				assert.equal(0, mapgm:ComponentAt("veh", centre(SQUARES_X - 2), centre(10)))
				assert.equal(1, mapgm:ComponentAt("veh", centre(SQUARES_X - 1), centre(10)))
				assert.equal(1, mapgm:ComponentAt("veh", centre(SQUARES_X - 1), centre(SQUARES_Z - 1)))
				assert.equal(1, mapgm:ComponentAt("veh", centre(SQUARES_X - 1), centre(0)))
				assert.is_true(mapgm:squarePasses(mapgm.CLASSES.veh, SQUARES_X - 1, SQUARES_Z - 1))
				assert.is_false(mapgm:squarePasses(mapgm.CLASSES.veh, SQUARES_X - 2, SQUARES_Z - 1))
			end
		)

		it("stops where the terrain type has speed 0 for the class, and reads the types only then", function()
			local function typed(TYPES)
				return {
					terrain = function(x)
						return x < 256 and 7 or 0
					end,
					TYPES = TYPES,
				}
			end
			local mapgm, gridgm, _, recorded = boot(typed({ [7] = { 0, 1, 1, 1 } }))

			assert.equal("099999", firstRow(mapgm, gridgm, "veh"))
			assert.equal("099999", firstRow(mapgm, gridgm, "amp"))
			assert.equal("999999", firstRow(mapgm, gridgm, "bot"))
			assert.equal("999999", firstRow(mapgm, gridgm, "hov"))
			assert.equal(96 * 64, recorded.infoCalls) --once for every square of 16 elmos
			assert.same({ 20 }, areas(mapgm, "veh"))
			assert.equal(0, mapgm:ComponentAt("veh", 100, 100))
			assert.equal(1, mapgm:ComponentAt("bot", 100, 100))

			local _, _, _, again = boot(typed({ [7] = { 1, 1, 1, 1 } }))
			assert.equal(0, again.infoCalls)
		end)
	end)

	describe("components", function()
		it(
			"split the land at a wall; ships and subs are in the water, hovers and amphibious cross the shore",
			function()
				local mapgm = boot(wallAndWater())

				assert.same({ 8, 4 }, areas(mapgm, "veh"))
				assert.same({ 8, 4 }, areas(mapgm, "bot"))
				assert.same({ 8, 12 }, areas(mapgm, "amp"))
				assert.same({ 16 }, areas(mapgm, "spider"))
				assert.same({ 8, 12 }, areas(mapgm, "hov"))
				assert.same({ 8 }, areas(mapgm, "shp"))
				assert.same({ 8 }, areas(mapgm, "sub"))
				assert.same({ 24 }, areas(mapgm, "air"))
			end
		)

		it("give the main component of a cell where more than half of it passes, 0 elsewhere", function()
			local mapgm, gridgm = boot(wallAndWater())

			assert.equal(1, mapgm:NetworkAt("veh", gridgm:GridToIndex(2, 4)))
			assert.equal(0, mapgm:NetworkAt("veh", gridgm:GridToIndex(3, 2)))
			assert.equal(2, mapgm:NetworkAt("veh", gridgm:GridToIndex(4, 1)))
			assert.equal(0, mapgm:NetworkAt("veh", gridgm:GridToIndex(5, 1)))
			assert.equal(1, mapgm:NetworkAt("shp", gridgm:GridToIndex(5, 1)))
			assert.equal(1, mapgm:NetworkAt("spider", gridgm:GridToIndex(3, 2)))
			assert.equal(1, mapgm:NetworkAt("air", gridgm:GridToIndex(3, 2)))
			assert.equal(0, mapgm:NetworkAt("none", 1))
			assert.equal(0, mapgm:NetworkAt("veh", nil))
		end)

		-- the trench is the last column of squares of the cells with X = 1, all the way down: the 9 points of a cell
		-- do not see it. The ramp is its first square, out of the water
		local function trench(ramp)
			return {
				height = function(x, z)
					if (x == 248 or x == 256) and not (ramp and x == 256 and z == 0) then
						return -100
					end
					return 10
				end,
			}
		end

		it("are apart across a trench of one square on the border of two cells", function()
			local mapgm, gridgm = boot(trench(false))
			local function cell(X, Z)
				return gridgm:GridToIndex(X, Z)
			end

			assert.same({ (4 * 1024 - 128) / 1024, 20 }, areas(mapgm, "veh"))
			assert.same({ 1, 2, 0 }, {
				mapgm:ComponentAt("veh", 100, 100),
				mapgm:ComponentAt("veh", 300, 100),
				mapgm:ComponentAt("veh", 252, 100),
			})
			assert.is_false(mapgm:Reachable("veh", 100, 100, 300, 1000))
			assert.is_true(mapgm:Reachable("veh", 100, 100, 200, 1000))
			assert.is_false(mapgm:Linked("veh", cell(1, 1), cell(2, 1)))
			assert.is_true(mapgm:Linked("veh", cell(1, 1), cell(1, 2)))
			assert.is_false(mapgm:Linked("veh", cell(1, 1), cell(2, 2)))
			assert.same({ 24 }, areas(mapgm, "amp"))
			assert.same({ 24 }, areas(mapgm, "hov"))
			assert.same({ 128 / 1024 }, areas(mapgm, "shp"))
			assert.is_true(mapgm:Linked("shp", cell(1, 1), cell(1, 2)))
			assert.is_false(mapgm:Linked("shp", cell(1, 1), cell(2, 1)))
		end)

		it("are joined by a ramp of one square", function()
			local mapgm, gridgm = boot(trench(true))
			local function cell(X, Z)
				return gridgm:GridToIndex(X, Z)
			end

			assert.same({ 24 - 127 / 1024 }, areas(mapgm, "veh"))
			assert.equal(1, mapgm:ComponentAt("veh", 252, 4))
			assert.equal(0, mapgm:ComponentAt("veh", 252, 12))
			assert.is_true(mapgm:Reachable("veh", 100, 100, 300, 1000))
			assert.is_true(mapgm:Linked("veh", cell(1, 1), cell(2, 1)))
			assert.is_false(mapgm:Linked("veh", cell(1, 2), cell(2, 2)))
			assert.is_true(mapgm:Linked("veh", cell(1, 2), cell(2, 1)))
		end)

		it(
			"are read after Init from the squares of the scan, as the terrain was then, with no reading of the engine",
			function()
				local world = trench(true)
				local mapgm, _, _, recorded = boot(world)
				local CLASS, reads = mapgm.CLASSES.veh, recorded.groundCalls
				world.height = function() -- now all of it is deep
					return -100
				end

				assert.same({ 1, 0, 1 }, {
					mapgm:ComponentAt("veh", 252, 4),
					mapgm:ComponentAt("veh", 252, 12),
					mapgm:ComponentAt("veh", 100, 100),
				})
				assert.is_true(mapgm:Reachable("veh", 100, 100, 300, 1000))
				assert.same({ true, false, false, true }, {
					mapgm:squarePasses(CLASS, 31, 0),
					mapgm:squarePasses(CLASS, 31, 1),
					mapgm:squarePasses(CLASS, 31, 5),
					mapgm:squarePasses(CLASS, 32, 5),
				})
				assert.equal(reads, recorded.groundCalls)
			end
		)

		it("are not joined by squares that touch only by a corner", function()
			-- the corners with 40 < X + Z < 44, in squares, are deep: the squares with X + Z = 41 do not pass, and the
			-- ones on its two sides touch only by their corners
			local mapgm = boot({
				height = function(x, z)
					local sum = (x + z) / 8
					return sum > 40 and sum < 44 and -100 or 10
				end,
			})
			local inside = 0
			for sum = 0, 40 do
				inside = inside + sum + 1
			end

			assert.same({ inside / 1024, (SQUARES_X * SQUARES_Z - inside - 42) / 1024 }, areas(mapgm, "veh"))
			assert.same({ 1, 0, 2 }, {
				mapgm:ComponentAt("veh", centre(20), centre(20)),
				mapgm:ComponentAt("veh", centre(20), centre(21)),
				mapgm:ComponentAt("veh", centre(21), centre(21)),
			})
			assert.is_false(mapgm:Reachable("veh", centre(20), centre(20), centre(21), centre(21)))
			assert.same({ 24 }, areas(mapgm, "amp"))
		end)

		it(
			"are all in a cell with a plateau and a valley: the main one is the largest, a square has its own",
			function()
				local world = ring(40, 47)
				local plateau = { x = centre(44), y = 10, z = centre(44) }
				world.metals = { plateau, { x = 100, y = 10, z = 100 } }
				local mapgm, gridgm = boot(world)
				local i = gridgm:GridToIndex(2, 2)
				local OUT = { 9, 9, 9, 9, 9, 9 }

				assert.same({ 24 - 100 / 1024, 64 / 1024 }, areas(mapgm, "veh"))
				assert.equal(1, mapgm:NetworkAt("veh", i))
				assert.equal(988 / 1024, mapgm.TERRAIN.PASSABLE.veh:Get(i))
				assert.same({ 2, 0, 1, 1 }, {
					mapgm:ComponentAt("veh", centre(44), centre(44)),
					mapgm:ComponentAt("veh", centre(39), centre(44)),
					mapgm:ComponentAt("veh", centre(38), centre(44)),
					mapgm:ComponentAt("veh", centre(32), centre(32)),
				})
				assert.equal(2, mapgm:ComponentsIn("veh", i, OUT))
				assert.same({ 1, 924, 2, 64 }, OUT)
				assert.equal(1, mapgm:ComponentsIn("veh", 1, OUT))
				assert.same({ 1, 1024 }, OUT)
				assert.equal(0, mapgm:ComponentsIn("shp", 1, OUT))
				assert.same({}, OUT)
				assert.equal(8 * 5, #mapgm.CLASSES.veh.RUNS[i]) --the rows of the plateau, 5 bytes each
				assert.same({ mapgm.METALS[2] }, mapgm.NETWORK_DATA.veh.METALS[1])
				assert.same({ mapgm.METALS[1] }, mapgm.NETWORK_DATA.veh.METALS[2])
				assert.is_false(mapgm:Reachable("veh", 100, 100, plateau.x, plateau.z))
			end
		)

		it("answer a square of the valley in a cell where the plateau is the main one", function()
			local mapgm, gridgm = boot(ring(34, 61))
			local i = gridgm:GridToIndex(2, 2)

			assert.equal(2, mapgm:NetworkAt("veh", i))
			assert.same({ 1, 2, 0 }, {
				mapgm:ComponentAt("veh", centre(32), centre(40)),
				mapgm:ComponentAt("veh", centre(40), centre(40)),
				mapgm:ComponentAt("veh", centre(33), centre(40)),
			})
			assert.is_true(mapgm:Linked("veh", i, gridgm:GridToIndex(1, 2)))
			assert.is_true(mapgm:Reachable("veh", centre(63), centre(63), 1000, 1000))
		end)

		it("give 0 out of the map, 1 for air in it, and nothing for a mtype without an example", function()
			local mapgm, gridgm = boot({ missing = "armcv" })

			assert.same({ 0, 0, 1, 0 }, {
				mapgm:ComponentAt("bot", -1, 100),
				mapgm:ComponentAt("bot", 100, ELMO_Z),
				mapgm:ComponentAt("bot", ELMO_X - 1, ELMO_Z - 1),
				mapgm:ComponentAt("veh", 100, 100),
			})
			assert.same({ 1, 0 }, { mapgm:ComponentAt("air", 100, 100), mapgm:ComponentAt("air", ELMO_X, 100) })
			assert.is_false(mapgm:Linked("veh", 1, 2))
			assert.is_true(mapgm:Linked("air", 1, gridgm:GridToIndex(2, 2)))
			assert.is_false(mapgm:Linked("bot", 1, gridgm:GridToIndex(3, 1)))
			assert.is_false(mapgm:Linked("bot", 1, 1))
			assert.is_false(mapgm:Reachable("veh", 100, 100, 200, 100))
			assert.is_true(mapgm:Reachable("air", 100, 100, 1500, 1000))
		end)

		-- order 121 (pandaro). The water is from the square at 1024: the closest centre at 1028
		it("have a target on land in reach of a ship from its water, within its range", function()
			local mapgm = boot(wallAndWater())
			local shipX, shipZ, landX, landZ = 1200, 500, 800, 500

			assert.is_false(mapgm:Reachable("shp", shipX, shipZ, landX, landZ))
			assert.is_true(mapgm:InReach("shp", shipX, shipZ, landX, landZ, 229))
			assert.is_false(mapgm:InReach("shp", shipX, shipZ, landX, landZ, 227))
			assert.is_true(mapgm:InReach("sub", shipX, shipZ, landX, landZ, 229))
			assert.is_true(mapgm:InReach("shp", shipX, shipZ, 1500, 1000, 0)) -- in its water
			assert.is_false(mapgm:InReach("shp", 900, 500, landX, landZ, 5000)) -- a shipyard on land
			assert.is_false(mapgm:InReach("shp", shipX, shipZ, landX, landZ, 0))
		end)

		it("have a target in reach only from the water of the ship, not from another", function()
			local mapgm = boot({
				height = function(x)
					return (x <= 512 or x >= 1024) and -100 or 10
				end,
			})

			assert.is_true(mapgm:InReach("shp", 100, 500, 600, 500, 100))
			assert.is_false(mapgm:InReach("shp", 1300, 500, 600, 500, 100))
			assert.is_true(mapgm:InReach("shp", 1300, 500, 600, 500, 430))
		end)

		it("have in reach of what goes on land only where it goes, whatever its range", function()
			local mapgm = boot(wallAndWater())
			for _, mtype in ipairs({ "veh", "bot", "amp", "spider", "hov", "air" }) do
				assert.is_false(mapgm:Swims(mtype))
				for x1 = 100, 1500, 200 do
					for x2 = 100, 1500, 200 do
						local reached = mapgm:Reachable(mtype, x1, 500, x2, 500)
						assert.equal(reached, mapgm:InReach(mtype, x1, 500, x2, 500, 5000))
					end
				end
			end
		end)

		it("are within range as the distance of every square of the water tells, on maps made by chance", function()
			local byRange = 0 -- on land, within some of the ranges and not all
			for seed = 1, 4 do
				local mapgm = boot(completed(randomWorld(seed)))
				for _, POINTS in ipairs({ { 300, 300, 900, 600 }, { 1200, 200, 500, 700 }, { 700, 800, 1203, 77 } }) do
					local x1, z1, x2, z2 = POINTS[1], POINTS[2], POINTS[3], POINTS[4]
					local component, least = mapgm:ComponentAt("shp", x1, z1), math.huge
					for qz = 0, SQUARES_Z - 1 do
						for qx = 0, SQUARES_X - 1 do
							if component > 0 and mapgm:ComponentAt("shp", centre(qx), centre(qz)) == component then
								least = math.min(least, math.sqrt((centre(qx) - x2) ^ 2 + (centre(qz) - z2) ^ 2))
							end
						end
					end
					for _, range in ipairs({ 5, 50, 150, 400, 900 }) do
						local reached = least <= range or mapgm:Reachable("shp", x1, z1, x2, z2)
						assert.equal(reached, mapgm:InReach("shp", x1, z1, x2, z2, range))
					end
					byRange = byRange + (least > 5 and least <= 900 and 1 or 0)
				end
			end
			assert.is_true(byRange > 0)
		end)

		it("give a component the metal and geo spots on its squares", function()
			local world = wallAndWater()
			local left, right, inWall =
				{ x = 100, y = 10, z = 100 }, { x = 900, y = 10, z = 100 }, { x = 600, y = 500, z = 300 }
			local geo = { x = 1400, y = -100, z = 900 }
			world.metals, world.geos = { left, right, inWall }, { geo }
			local mapgm = boot(world)
			local veh, amp, air = mapgm.NETWORK_DATA.veh, mapgm.NETWORK_DATA.amp, mapgm.NETWORK_DATA.air

			assert.same({ mapgm.METALS[1] }, veh.METALS[1])
			assert.same({ mapgm.METALS[2] }, veh.METALS[2])
			assert.is_nil(veh.METALS[3])
			assert.same({}, veh.GEOS)
			assert.same({ [2] = { geo } }, amp.GEOS)
			assert.equal(3, #mapgm.NETWORK_DATA.spider.METALS[1])
			assert.equal(3, #air.METALS[1])
			assert.same({ geo }, air.GEOS[1])
		end)

		it("give the share of the map and of the metal spots of the component at a point", function()
			local world = wallAndWater()
			world.metals = { { x = 100, y = 10, z = 100 }, { x = 900, y = 10, z = 100 }, { x = 600, y = 500, z = 300 } }
			local mapgm = boot(world)

			assert.same({ 8 / 24, 1 / 3 }, { mapgm:NetworkShare("veh", 100, 100) })
			assert.same({ 4 / 24, 1 / 3 }, { mapgm:NetworkShare("veh", 900, 100) })
			assert.same({ 0, 0 }, { mapgm:NetworkShare("shp", 100, 100) })
			assert.same({ 1, 1 }, { mapgm:NetworkShare("air", 100, 100) })
		end)

		it("are the ones of a flood on the squares with 4 neighbours, on maps made by chance", function()
			local state = 99
			local function nextSquare(n) --from 0 to n - 1
				state = (state * 1103515245 + 12345) % 2147483648
				return math.floor(state / 65536) % n
			end
			for seed = 1, 4 do
				local world = completed(randomWorld(seed))
				local mapgm, gridgm, ai = boot(world)
				local OUT = {}
				for _, mtype in ipairs(MTYPES) do
					local LABEL, labels = definedComponents(world, MOVEDEFS[mtype])
					local SQUARES = {} ---@type table<integer, integer> label -> squares
					local CELLS = {} ---@type table<integer, table<integer, integer>> cell -> label -> squares
					for qz = 0, SQUARES_Z - 1 do
						for qx = 0, SQUARES_X - 1 do
							local label = LABEL[qz * SQUARES_X + qx + 1]
							assert.equal(label, mapgm:ComponentAt(mtype, centre(qx), centre(qz)))
							if label > 0 then
								SQUARES[label] = (SQUARES[label] or 0) + 1
								local i = gridgm:RawPosToIndex(centre(qx), centre(qz))
								CELLS[i] = CELLS[i] or {}
								CELLS[i][label] = (CELLS[i][label] or 0) + 1
							end
						end
					end
					assert.equal(labels, #mapgm.NETWORK_DATA[mtype].AREA)
					for label = 1, labels do
						assert.equal(SQUARES[label] / 1024, mapgm.NETWORK_DATA[mtype].AREA[label])
					end
					for i = 1, gridgm.gridArea do
						local main, most, all, PAIRS = 0, 0, 0, {}
						for label = 1, labels do
							local squares = CELLS[i] and CELLS[i][label] or 0
							if squares > 0 then
								all = all + squares
								PAIRS[#PAIRS + 1] = label
								PAIRS[#PAIRS + 1] = squares
								if squares > most then
									main, most = label, squares
								end
							end
						end
						assert.equal(all / 1024 > 0.5 and main or 0, mapgm:NetworkAt(mtype, i))
						assert.equal(all / 1024, mapgm.TERRAIN.PASSABLE[mtype]:Get(i))
						mapgm:ComponentsIn(mtype, i, OUT)
						assert.same(PAIRS, OUT)
					end
					-- the borders: the labels of the squares on both sides of each, and the steps between cells
					local CROSS = {}
					local function across(i, j, label)
						local key = math.min(i, j) .. " " .. math.max(i, j)
						CROSS[key] = CROSS[key] or {}
						CROSS[key][label] = true
					end
					for qz = 0, SQUARES_Z - 1 do
						for qx = 0, SQUARES_X - 1 do
							local label = LABEL[qz * SQUARES_X + qx + 1]
							local i = gridgm:RawPosToIndex(centre(qx), centre(qz))
							if label > 0 and qx < SQUARES_X - 1 and LABEL[qz * SQUARES_X + qx + 2] > 0 then
								local j = gridgm:RawPosToIndex(centre(qx + 1), centre(qz))
								if i ~= j then
									across(i, j, label)
								end
							end
							if label > 0 and qz < SQUARES_Z - 1 and LABEL[(qz + 1) * SQUARES_X + qx + 1] > 0 then
								local j = gridgm:RawPosToIndex(centre(qx), centre(qz + 1))
								if i ~= j then
									across(i, j, label)
								end
							end
						end
					end
					local function crossing(i, j)
						return CROSS[math.min(i, j) .. " " .. math.max(i, j)] or {}
					end
					local function shared(A, B)
						for label in pairs(A) do
							if B[label] then
								return true
							end
						end
						return false
					end
					for i = 1, gridgm.gridArea do
						local X, Z = gridgm:IndexToGrid(i)
						for _, j in ipairs(gridgm.NEIGHBOURS[i]) do
							local nextX, nextZ = gridgm:IndexToGrid(j)
							local linked
							if X == nextX or Z == nextZ then
								linked = next(crossing(i, j)) ~= nil
							else
								local one, other = gridgm:GridToIndex(nextX, Z), gridgm:GridToIndex(X, nextZ)
								linked = shared(crossing(i, one), crossing(one, j))
									or shared(crossing(i, other), crossing(other, j))
							end
							assert.equal(linked, mapgm:Linked(mtype, i, j), mtype .. " " .. i .. " " .. j)
						end
					end
					local CLASS = mapgm.CLASSES[mtype]
					if seed <= 2 then
						-- the parts: the sets of a flood that stays in the cell, one step from the ones across a border
						local PART, NODE = localParts(LABEL), {}
						for qz = 0, SQUARES_Z - 1 do
							for qx = 0, SQUARES_X - 1 do
								local k = qz * SQUARES_X + qx + 1
								local node = mapgm:PartAt(mtype, centre(qx), centre(qz))
								if PART[k] then
									NODE[PART[k]] = NODE[PART[k]] or node
									assert.equal(NODE[PART[k]], node)
									assert.equal(LABEL[k], CLASS.COMP[node])
									assert.equal(gridgm:RawPosToIndex(centre(qx), centre(qz)), CLASS.CELL[node])
								else
									assert.equal(0, node)
								end
							end
						end
						local count, SEEN = 0, {}
						for _, node in pairs(NODE) do
							assert.is_nil(SEEN[node])
							SEEN[node], count = true, count + 1
						end
						assert.equal(count, CLASS.nodes)
						local NEXT = {} ---@type table<integer, table<integer, boolean>> node -> the nodes across a border
						for qz = 0, SQUARES_Z - 1 do
							for qx = 0, SQUARES_X - 1 do
								local k = qz * SQUARES_X + qx + 1
								for _, other in ipairs({
									qx % 32 == 31 and qx < SQUARES_X - 1 and k + 1 or false,
									qz % 32 == 31 and qz < SQUARES_Z - 1 and k + SQUARES_X or false,
								}) do
									if other and PART[k] and PART[other] then
										local a, b = NODE[PART[k]], NODE[PART[other]]
										NEXT[a], NEXT[b] = NEXT[a] or {}, NEXT[b] or {}
										NEXT[a][b], NEXT[b][a] = true, true
									end
								end
							end
						end
						for node = 1, CLASS.nodes do
							local STRAIGHT_STEPS = {}
							for _, other in ipairs(CLASS.NEAR[node]) do
								if CLASS.PORTALS[node][other] then
									STRAIGHT_STEPS[other] = true
								end
							end
							assert.same(NEXT[node] or {}, STRAIGHT_STEPS)
							local X, Z = gridgm:IndexToGrid(CLASS.CELL[node])
							local DIAGONALS, FOUND = {}, {}
							for side in pairs(STRAIGHT_STEPS) do
								for other in pairs(NEXT[side]) do
									local nextX, nextZ = gridgm:IndexToGrid(CLASS.CELL[other])
									if nextX ~= X and nextZ ~= Z then
										DIAGONALS[other] = true
									end
								end
							end
							for _, other in ipairs(CLASS.NEAR[node]) do
								if not STRAIGHT_STEPS[other] then
									assert.is_nil(FOUND[other])
									FOUND[other] = true
								end
							end
							assert.same(DIAGONALS, FOUND)
						end
					end
					-- paths between squares by chance: on the component of both, a part one step from the one before
					local path = ai.pathgm
					for pair = 1, 20 do
						local x1, z1 = centre(nextSquare(SQUARES_X)), centre(nextSquare(SQUARES_Z))
						local x2, z2 = centre(nextSquare(SQUARES_X)), centre(nextSquare(SQUARES_Z))
						local label = mapgm:ComponentAt(mtype, x1, z1)
						local count = path:Path(mtype, {}, x1, z1, x2, z2, OUT)
						if label > 0 and label == mapgm:ComponentAt(mtype, x2, z2) then
							assert.equal(2 * count, #OUT)
							assert.same({ x2, z2 }, { OUT[2 * count - 1], OUT[2 * count] })
							local previous = mapgm:PartAt(mtype, x1, z1)
							for k = 1, count do
								local x, z = OUT[2 * k - 1], OUT[2 * k]
								assert.equal(label, mapgm:ComponentAt(mtype, x, z))
								local node = mapgm:PartAt(mtype, x, z)
								if count > 1 then
									local i, j = CLASS.CELL[previous], CLASS.CELL[node]
									assert.is_true(mapgm:Linked(mtype, i, j))
									local near = false
									for _, other in ipairs(CLASS.NEAR[previous]) do
										near = near or other == node
									end
									assert.is_true(near, mtype .. " " .. x .. " " .. z)
								end
								previous = node
							end
							local from, to = mapgm:PartAt(mtype, x1, z1), mapgm:PartAt(mtype, x2, z2)
							local length = path:AStar(CLASS.NEAR, from, to, nil, CLASS.CELL)
							if pair <= 4 then
								assert.equal(shortestParts(gridgm, CLASS, from)[to], length)
							end
							local turns = path:Path(mtype, {}, x1, z1, x2, z2, OUT, nil, true)
							assert.is_true(turns >= 1 and turns <= count)
							assert.same({ x2, z2 }, { OUT[2 * turns - 1], OUT[2 * turns] })
							for k = 1, turns do
								assert.equal(label, mapgm:ComponentAt(mtype, OUT[2 * k - 1], OUT[2 * k]))
							end
						else
							assert.equal(0, count)
							assert.same({}, OUT)
						end
					end
				end
			end
		end)
	end)

	describe("FINE", function()
		local function passes(FINE, mtype, fx, fz) -- its bit in PASS, on the square fx, fz (from 0)
			local bit = FINE.BIT[mtype]
			return FINE.PASS[fz * FINE.sideX + fx + 1] % (2 * bit) >= bit
		end

		it(
			"passes for the commander on a square of 16 elmos where all its 4 squares pass, on maps made by chance",
			function()
				for seed = 1, 4 do
					local world = completed(randomWorld(seed))
					local mapgm = boot(world)
					local FINE = mapgm.FINE
					assert.same({ 16, SQUARES_X / 2, SQUARES_Z / 2 }, { FINE.size, FINE.sideX, FINE.sideZ })
					for _, mtype in ipairs({ "com" }) do
						local LABEL = definedComponents(world, MOVEDEFS[mtype])
						local passing = 0
						for fz = 0, FINE.sideZ - 1 do
							for fx = 0, FINE.sideX - 1 do
								local all = true
								for qz = 2 * fz, 2 * fz + 1 do
									for qx = 2 * fx, 2 * fx + 1 do
										all = all and LABEL[qz * SQUARES_X + qx + 1] > 0
									end
								end
								passing = passing + (all and 1 or 0)
								assert.equal(all, passes(FINE, mtype, fx, fz))
							end
						end
						assert.is_true(passing > 0 and passing < FINE.sideX * FINE.sideZ)
					end
				end
			end
		)

		it(
			"is sea where the highest corner of all its 4 squares is deeper than a bot walks, on maps made by chance",
			function()
				for seed = 1, 2 do
					local world = completed(randomWorld(seed))
					local FINE = boot(world).FINE
					local seaLevel = -EXAMPLES.armck.moveDef.depth
					local sea = 0
					for fz = 0, FINE.sideZ - 1 do
						for fx = 0, FINE.sideX - 1 do
							local all = true
							for qz = 2 * fz, 2 * fz + 1 do
								for qx = 2 * fx, 2 * fx + 1 do
									local highest = -math.huge
									for _, corner in ipairs({ { 0, 0 }, { 8, 0 }, { 0, 8 }, { 8, 8 } }) do
										highest =
											math.max(highest, world.height(qx * 8 + corner[1], qz * 8 + corner[2]))
									end
									all = all and highest < seaLevel
								end
							end
							sea = sea + (all and 1 or 0)
							local code = FINE.PASS[fz * FINE.sideX + fx + 1]
							assert.equal(all, code % (2 * FINE.seaBit) >= FINE.seaBit)
						end
					end
					assert.same({ 2, sea }, { FINE.seaBit, FINE.seaSquares })
					assert.is_true(sea > 0)
				end
			end
		)

		it(
			"keeps the slope of every square in PASS over its bits, and the steep part of the dry land in PROFILE",
			function()
				-- columns of 256 elmos flat, of 30 degrees and vertical, again and again; from x 768 a sea 100 deep
				local thirty = 1 - math.cos(math.rad(30))
				local mapgm = boot({
					height = function(x)
						return x < 768 and 10 or -100
					end,
					slope = function(x)
						local band = math.floor(x / 256) % 3
						return band == 0 and 0 or band == 1 and thirty or 1
					end,
				})
				local FINE = mapgm.FINE
				for fz = 0, FINE.sideZ - 1 do
					for fx = 0, FINE.sideX - 1 do
						local k = fz * FINE.sideX + fx + 1
						local band = math.floor(fx / 16) % 3
						local slope = math.floor(FINE.PASS[k] / FINE.slopeUnit) / FINE.slopeSteps
						assert.equal(({ 0, 30, 90 })[band + 1], slope)
						assert.equal(fx >= 48, FINE.PASS[k] % (2 * FINE.seaBit) >= FINE.seaBit)
						if fx < 48 and band ~= 1 then
							assert.equal(band == 0, passes(FINE, "com", fx, fz))
						end
					end
				end
				-- dry: the columns of FINE 0 to 47, 32 of them steeper than 27 degrees
				assert.is_true(math.abs(mapgm.PROFILE.steep - 200 / 3) < 1e-9)
				assert.same({ ELMO_X * ELMO_Z, { 27, 54 } }, { mapgm.PROFILE.area, mapgm.SLOPE_BANDS })
			end
		)

		it("has no components for the commander", function()
			local mapgm = boot({})
			assert.is_nil(mapgm.CLASSES.com)
			assert.equal(0, mapgm:ComponentAt("com", 100, 100))
		end)
	end)

	describe("resources", function()
		-- a metal map with n times 100 on the square under the spot n, 0 elsewhere
		local function metalOf(metals)
			return function(x, z)
				for n, spot in ipairs(metals) do
					if math.floor(spot.x / 16) * 16 + 8 == x and math.floor(spot.z / 16) * 16 + 8 == z then
						return n * 100
					end
				end
				return 0
			end
		end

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
			local world = spots()
			world.metal = metalOf(world.metals)
			local mapgm, gridgm = boot(world)
			local CELL = mapgm.RESOURCES:GetMarked(1)

			assert.same({ 1, gridgm:GridToIndex(2, 2), gridgm:GridToIndex(6, 4) }, mapgm.RESOURCES.LIST)
			assert.same({ mapgm.METALS[1], mapgm.METALS[3] }, CELL.METALS)
			assert.equal(100 + 300, CELL.metal)
			assert.equal(400, mapgm.RESOURCES:GetMarked(gridgm:GridToIndex(2, 2)).metal)
			assert.equal(1, #mapgm.RESOURCES:GetMarked(gridgm:GridToIndex(6, 4)).GEOS)
			assert.is_nil(mapgm.RESOURCES:GetMarked(gridgm:GridToIndex(4, 4)))
		end)

		it("leaves the spots of the map as they are", function()
			local world = spots()
			boot(world)

			assert.same(spots().metals, world.metals)
			assert.same(spots().geos, world.geos)
		end)

		it("counts for a spot only the metal in reach of its extractor, not the whole patch", function()
			-- a patch of 10 x 10 squares of 1 from 400, 400; the spot in its middle
			local function patch(x, z)
				return x > 400 and x < 560 and z > 400 and z < 560 and 1 or 0
			end
			for radius, squares in pairs({ [24] = 4, [30] = 12 }) do
				local mapgm = boot({ metals = { { x = 480, y = 10, z = 480 } }, metal = patch, radius = radius })
				assert.equal(squares, mapgm.METALS[1].metal)
				assert.equal(squares, mapgm.SPOT_GROUPS[1].metal)
			end
		end)

		it("measures the reach from where the engine puts the extractor, and leaves the spot where it is", function()
			-- the spot at 488 is built at 496: in reach the columns from 472, not the one of 456
			local world = { metals = { { x = 488, y = 10, z = 480 } } }
			world.metal = function(x)
				return x == 456 and 1000 or x == 472 and 100 or x == 520 and 1 or 0
			end
			world.radius = 30
			local spot = boot(world).METALS[1]
			assert.same({ 488, 480, 2 * 100 + 2 * 1 }, { spot.x, spot.z, spot.metal })
		end)

		it("groups the spots within 512 elmos, with their cells, their metal and their middle", function()
			local world = spots()
			world.metal = metalOf(world.metals)
			local mapgm, gridgm = boot(world)
			local GROUPS = mapgm.SPOT_GROUPS
			local METALS = mapgm.METALS

			assert.equal(2, #GROUPS)
			assert.same({ METALS[1], METALS[3], METALS[4] }, GROUPS[1].SPOTS) --METALS[2] is out of the map
			assert.same({ 1, gridgm:GridToIndex(2, 2) }, GROUPS[1].CELLS)
			assert.equal(800, GROUPS[1].metal)
			assert.same({ x = 200, y = 10, z = 200 }, GROUPS[1].POS)
			assert.same(mapgm.GEOS, GROUPS[2].SPOTS)
			assert.equal(0, GROUPS[2].metal)
			assert.same({ x = 1400, y = 10, z = 900 }, GROUPS[2].POS)
			assert.equal(1, mapgm.RESOURCES:Get(1).group)
			assert.equal(1, mapgm.RESOURCES:Get(gridgm:GridToIndex(2, 2)).group)
			assert.equal(2, mapgm.RESOURCES:Get(gridgm:GridToIndex(6, 4)).group)
		end)

		it("links two spots at 512 elmos and not at 513, whatever their cells", function()
			local function pair(x)
				return { metals = { { x = 100, y = 10, z = 100 }, { x = x, y = 10, z = 100 } } }
			end

			assert.equal(1, #boot(pair(612)).SPOT_GROUPS) --two cells apart
			assert.equal(2, #boot(pair(613)).SPOT_GROUPS)
		end)

		it("measures the distance on X and Z together", function()
			local function pair(z)
				return { metals = { { x = 100, y = 10, z = 100 }, { x = 500, y = 10, z = z } } }
			end

			assert.equal(1, #boot(pair(419)).SPOT_GROUPS) --511.9 elmos
			assert.equal(2, #boot(pair(420)).SPOT_GROUPS) --512.6 elmos
		end)

		it("follows a chain in any order, and keeps spots, cells and groups in order", function()
			-- 1 reaches 4, which reaches 2, which reaches the geo; 3 is alone
			local world = {
				metals = {
					{ x = 1300, y = 10, z = 100 },
					{ x = 500, y = 10, z = 100 },
					{ x = 100, y = 10, z = 900 },
					{ x = 900, y = 10, z = 100 },
				},
				geos = { { x = 150, y = 10, z = 100 } },
			}
			world.metal = metalOf(world.metals)
			local mapgm, gridgm = boot(world)
			local GROUPS, METALS = mapgm.SPOT_GROUPS, mapgm.METALS

			assert.equal(2, #GROUPS)
			assert.same({ METALS[1], METALS[2], METALS[4], mapgm.GEOS[1] }, GROUPS[1].SPOTS)
			assert.same({
				gridgm:GridToIndex(1, 1),
				gridgm:GridToIndex(2, 1),
				gridgm:GridToIndex(4, 1),
				gridgm:GridToIndex(6, 1),
			}, GROUPS[1].CELLS)
			assert.equal(100 + 200 + 400, GROUPS[1].metal)
			assert.same({ METALS[3] }, GROUPS[2].SPOTS)
		end)

		it("lists once a cell with two spots", function()
			local mapgm = boot({ metals = { { x = 20, y = 10, z = 20 }, { x = 250, y = 10, z = 250 } } })

			assert.same({ 1 }, mapgm.SPOT_GROUPS[1].CELLS)
		end)

		it("has no group on a map with no spots", function()
			local mapgm = boot({})

			assert.same({}, mapgm.SPOT_GROUPS)
			assert.same({}, mapgm.RESOURCES.LIST)
		end)

		-- size spots, 32 elmos apart in rows of 48 from 10, 10: 64 in a full cell; the map has 6 x 4 cells
		local function metalMap(size, gameID)
			local metals = {}
			for n = 0, size - 1 do
				metals[n + 1] = { x = 10 + n % 48 * 32, y = 10, z = 10 + math.floor(n / 48) * 32 }
			end
			return { metals = metals, gameID = gameID }
		end

		-- the cells of the spots kept, and for each the spots kept in it
		local function keptCells(mapgm, gridgm)
			local CELLS = {}
			for _, spot in ipairs(mapgm.METALS) do
				local i = gridgm:PosToIndex(spot)
				CELLS[i] = (CELLS[i] or 0) + 1
			end
			return CELLS
		end

		it("keeps all the spots up to 1024; with more, all the spots of one cell in every square of 2 x 2", function()
			assert.equal(1024, #boot(metalMap(1024)).METALS)
			local world = metalMap(1025, "a1b2")
			local mapgm, gridgm = boot(world)
			local SQUARES, ALL = {}, {}
			for _, spot in ipairs(world.metals) do
				local i = gridgm:PosToIndex(spot)
				ALL[i] = (ALL[i] or 0) + 1
			end
			for i, count in pairs(keptCells(mapgm, gridgm)) do
				assert.equal(ALL[i], count) -- all of them
				local X, Z = gridgm:IndexToGrid(i)
				local square = math.floor((X - 1) / 2) .. " " .. math.floor((Z - 1) / 2)
				assert.is_nil(SQUARES[square]) -- one cell a square
				SQUARES[square] = i
			end
			local squares = 0
			for _ in pairs(SQUARES) do
				squares = squares + 1
			end
			assert.equal(6, squares) -- the spots cover 6 x 3 cells
		end)

		it("chooses the cells by the GameID: the same for the same game", function()
			local first = keptCells(boot(metalMap(1025, "a1b2")))
			assert.same(first, keptCells(boot(metalMap(1025, "a1b2"))))
			local differ = false
			for _, id in ipairs({ "c3d4", "e5f6", "0789", "ffff" }) do
				for i in pairs(keptCells(boot(metalMap(1025, id)))) do
					differ = differ or first[i] == nil
				end
			end
			assert.is_true(differ)
		end)

		-- order 157, item 14: the engine's numbers are floats of 32 bits, the ones of a spec have 64
		describe("the chance of the cells in numbers of 32 bits", function()
			local function rounded(value) -- to 24 bits, the even one of two as close
				local part, exponent = math.frexp(value)
				local scaled = part * 2 ^ 24
				local whole = math.floor(scaled + 0.5)
				whole = whole - scaled == 0.5 and whole % 2 == 1 and whole - 1 or whole
				return math.ldexp(whole / 2 ^ 24, exponent)
			end

			local FLOAT = {} -- a number that stays a float in every sum, product, quotient and rest
			local function float(value)
				return setmetatable({ value = rounded(value) }, FLOAT)
			end
			local function valueOf(a)
				return type(a) == "table" and a.value or rounded(a)
			end
			FLOAT.__add = function(a, b)
				return float(valueOf(a) + valueOf(b))
			end
			FLOAT.__mul = function(a, b)
				return float(valueOf(a) * valueOf(b))
			end
			FLOAT.__div = function(a, b)
				return float(valueOf(a) / valueOf(b))
			end
			FLOAT.__mod = function(a, b)
				return float(valueOf(a) % valueOf(b))
			end

			local mapgm, gridgm, env ---@type table, table, table

			before_each(function()
				local _, recorded
				mapgm, gridgm, _, recorded = boot({})
				env = recorded.env
			end)

			-- the place, 1 to 4, of the cell chosen in every square of 2 x 2 in the game of that ID
			local function places(gameID, floats)
				local byte, floor = env.string.byte, env.math.floor
				env.Game.gameID = gameID
				if floats then
					env.string.byte = function(...)
						return float(byte(...))
					end
					env.math.floor = function(value)
						return floor(valueOf(value))
					end
				end
				local HAS, PLACES = {}, {}
				for i = 1, gridgm.gridArea do
					HAS[i] = true
				end
				local CHOSEN, squares = mapgm:chooseCells(HAS)
				env.string.byte, env.math.floor = byte, floor
				for i in pairs(CHOSEN) do
					local X, Z = gridgm:IndexToGrid(i)
					PLACES[math.ceil(X / 2) * 10 + math.ceil(Z / 2)] = (X - 1) % 2 * 2 + (Z - 1) % 2 + 1
				end
				assert.equal(6, squares)
				return PLACES
			end

			local function idOf(n) -- as the engine gives it: 32 digits
				local PARTS = {}
				for k = 1, 4 do
					PARTS[k] = string.format("%08x", (n * 2654435 + k * 40503 * (n + 7)) % 4294967296)
				end
				return table.concat(PARTS)
			end

			it("is the one of 64 bits: no product is too long", function()
				for n = 1, 100 do
					assert.same(places(idOf(n), false), places(idOf(n), true), idOf(n))
				end
			end)

			it("gives every cell of a square in turn, not always the first", function()
				local COUNT, SAME = { 0, 0, 0, 0 }, {}
				for n = 1, 400 do
					local PLACES, row = places(idOf(n), true), {}
					for _, square in ipairs({ 11, 12, 21, 22, 31, 32 }) do
						COUNT[PLACES[square]] = COUNT[PLACES[square]] + 1
						row[#row + 1] = PLACES[square]
					end
					SAME[table.concat(row)] = true
				end
				for place = 1, 4 do
					assert.near(600, COUNT[place], 90, "the place " .. place)
				end
				local games = 0
				for _ in pairs(SAME) do
					games = games + 1
				end
				assert.is_true(games > 200) -- the games differ
			end)
		end)

		it("makes a group of every cell kept on a metal map, with more than 1024 spots", function()
			local world = metalMap(1025, "a1b2")
			local mapgm, gridgm = boot(world)

			assert.is_true(mapgm.metalMap)
			assert.equal(6, #mapgm.SPOT_GROUPS)
			for _, GROUP in ipairs(mapgm.SPOT_GROUPS) do
				assert.equal(1, #GROUP.CELLS)
			end
			for i in pairs(keptCells(mapgm, gridgm)) do
				assert.is_not_nil(mapgm.RESOURCES:Get(i).group)
			end

			world.metals[1025] = nil
			local plain = boot(world)
			assert.is_false(plain.metalMap)
			assert.is_true(#plain.SPOT_GROUPS > 0)
		end)

		-- the spot finder found a metal map and gave no spots: metal under the cells of the columns 1 to 4
		local function noSpots(gameID)
			return {
				mexCount = -1,
				gameID = gameID,
				metal = function(x)
					return x < 1024 and 1 or 0
				end,
			}
		end

		it("fills one cell with metal of every square of 2 x 2 on a metal map with no spots, a group each", function()
			local mapgm, gridgm = boot(noSpots("a1b2"))
			assert.is_true(mapgm.metalMap)
			local SQUARES = {}
			for i, count in pairs(keptCells(mapgm, gridgm)) do
				local X, Z = gridgm:IndexToGrid(i)
				assert.is_true(X <= 4) -- metal under it
				assert.equal(16, count) -- 4 x 4 places of 64 elmos
				local square = math.floor((X - 1) / 2) .. " " .. math.floor((Z - 1) / 2)
				assert.is_nil(SQUARES[square])
				SQUARES[square] = i
				assert.equal(1, #mapgm.SPOT_GROUPS[mapgm.RESOURCES:Get(i).group].CELLS)
			end
			assert.equal(4, #mapgm.SPOT_GROUPS)
			local spot = mapgm.METALS[1]
			assert.same({ 32, 32, 4 }, { spot.x % 256, spot.z % 256, spot.metal }) -- 4 squares of metal within 24
			assert.same({ 32, 96, 160, 224 }, {
				mapgm.METALS[1].x % 256,
				mapgm.METALS[2].x % 256,
				mapgm.METALS[3].x % 256,
				mapgm.METALS[4].x % 256,
			})

			local wide = noSpots("a1b2")
			wide.radius = 30
			assert.equal(12, boot(wide).METALS[1].metal)
		end)

		it("fills no cell whose metal is out of reach of every place of an extractor", function()
			local world = noSpots("a1b2")
			world.metal = function(x, z) -- 34 elmos from the closest place
				return x < 16 and z < 16 and 1 or 0
			end
			assert.same({}, boot(world).METALS)
		end)

		it("puts no place of an extractor without metal in reach or where it cannot be built", function()
			local world = noSpots("a1b2")
			world.metal = function(x, z) -- the first cell only, up to x 100
				return x < 100 and z < 256 and 1 or 0
			end
			world.wall = function(_, z) -- under the last row of places
				return z > 250 and z < 260
			end
			local mapgm, gridgm = boot(world)
			assert.same({ [gridgm:GridToIndex(1, 1)] = 6 }, keptCells(mapgm, gridgm)) -- 2 columns, 3 rows
			for _, spot in ipairs(mapgm.METALS) do
				assert.is_true(spot.x <= 96 and spot.z <= 160)
			end
		end)

		it("chooses the cells to fill by the GameID", function()
			local first = keptCells(boot(noSpots("a1b2")))
			assert.same(first, keptCells(boot(noSpots("a1b2"))))
			local differ = false
			for _, id in ipairs({ "c3d4", "e5f6", "0789", "ffff" }) do
				for i in pairs(keptCells(boot(noSpots(id)))) do
					differ = differ or first[i] == nil
				end
			end
			assert.is_true(differ)
		end)
	end)

	describe("buildable", function()
		it("is 1 everywhere on good ground, the edges and the corners of the map too", function()
			local BUILDABLE, BUILDABLE_SUB = (boot({})):buildable()

			assert.same({ [1] = 24 }, count(BUILDABLE))
			assert.same({ [0] = 24 }, count(BUILDABLE_SUB))
		end)

		it("is made at the first question, once; on a metal map at once", function()
			local mapgm, _, _, recorded = boot({})
			assert.equal(0, #recorded.buildCalls)
			local BUILDABLE = mapgm:buildable()
			local calls = #recorded.buildCalls
			assert.is_true(calls > 0)
			assert.equal(BUILDABLE, (mapgm:buildable()))
			assert.equal(calls, #recorded.buildCalls)
			assert.is_table((boot({ mexCount = -1, metal = flat })).BUILDABLE)
		end)

		it(
			"tries only the points where the footprint is all in the map: 5 inside, 3 on an edge, 2 in a corner",
			function()
				local mapgm, gridgm, _, recorded = boot({})
				mapgm:buildable()
				local tried = {}
				for _, call in ipairs(recorded.buildCalls) do
					if call[1] == EXAMPLES.armshltx.id then
						local i = gridgm:RawPosToIndex(call[2], call[3])
						tried[i] = (tried[i] or 0) + 1
					end
				end

				assert.equal(5, tried[gridgm:GridToIndex(2, 2)])
				assert.equal(3, tried[gridgm:GridToIndex(1, 2)])
				assert.equal(3, tried[gridgm:GridToIndex(3, 4)])
				assert.equal(2, tried[gridgm:GridToIndex(1, 1)])
				assert.equal(2, tried[gridgm:GridToIndex(6, 4)])
			end
		)

		it("is 0 in a cell with no point for the footprint", function()
			local mapgm = boot({})
			local POINTS = { 64, 10, 64, 192, 10, 64 }

			mapgm:keepInMap(POINTS, 96, 96)

			assert.same({}, POINTS)
			assert.equal(
				0,
				mapgm:fraction(POINTS, function()
					return true
				end, 1)
			)
		end)

		it("keeps a footprint that touches the edge, and drops one an elmo out", function()
			local mapgm = boot({})
			local POINTS = { 96, 1, 96, 95, 2, 500, 500, 3, 95, 1440, 4, 928, 1441, 5, 500, 500, 6, 929 }

			mapgm:keepInMap(POINTS, 96, 96)

			assert.same({ 96, 1, 96, 1440, 4, 928 }, POINTS)
		end)

		it("has land room on BUILDABLE and under water room on BUILDABLE_SUB", function()
			local mapgm, gridgm = boot(wallAndWater())
			local land, wall, water = gridgm:GridToIndex(2, 2), gridgm:GridToIndex(3, 2), gridgm:GridToIndex(6, 2)

			mapgm:buildable()
			assert.same({ 0, 0 }, { mapgm.BUILDABLE:Get(water), mapgm.BUILDABLE:Get(wall) })
			assert.same({ 0, 0 }, { mapgm.BUILDABLE_SUB:Get(land), mapgm.BUILDABLE_SUB:Get(wall) })
			assert.equal(3 / 5, mapgm.BUILDABLE:Get(land)) --the 2 points next to the wall do not fit
			assert.equal(1, mapgm.BUILDABLE_SUB:Get(water))
		end)
	end)

	it("leaves a room layer empty without its example unit, with a warning", function()
		local mapgm, _, _, recorded = boot({ missing = "armshltxuw" })

		mapgm:buildable()
		assert.equal(1, #warnings(recorded.lines))
		assert.same({ [0] = 24 }, count(mapgm.BUILDABLE_SUB))
		assert.same({ [1] = 24 }, count(mapgm.BUILDABLE))
	end)

	it("warns about an example unit the game does not have, and its mtype goes nowhere", function()
		local mapgm, _, _, recorded = boot({ missing = "armcv" })

		assert.equal(1, #warnings(recorded.lines))
		assert.same({ AREA = {}, METALS = {}, GEOS = {} }, mapgm.NETWORK_DATA.veh)
		assert.equal(0, mapgm.TERRAIN.PASSABLE.veh:Get(1))
		assert.same({ 24 }, areas(mapgm, "bot"))
	end)

	describe("debug drawing", function()
		it("is off", function()
			local _, _, _, recorded = boot({})

			assert.same({}, recorded.drawings)
		end)

		it(
			"draws on channel 1 the spots and the groups, and the room and the networks of the layers that are on",
			function()
				local world = wallAndWater()
				world.metals, world.geos = { { x = 100, y = 10, z = 100 } }, { { x = 1400, y = -100, z = 900 } }
				local mapgm, _, _, recorded = boot(world)
				mapgm.drawDebug = true

				-- cells by the first word of their label (the room is a number), points, and the channels erased
				local function count()
					local cells, points, ERASED = {}, 0, {}
					for _, drawing in ipairs(recorded.drawings) do
						local name = drawing[1]
						if name == "DrawRectangle" then
							assert.equal(1, drawing[7])
							local word = drawing[5] and (tonumber(drawing[5]) and "room" or drawing[5]:match("^%a+"))
								or "group"
							cells[word] = (cells[word] or 0) + 1
						elseif name == "DrawPoint" then
							assert.equal(1, drawing[5])
							points = points + 1
						else
							ERASED[#ERASED + 1] = drawing[2]
						end
					end
					for n = #recorded.drawings, 1, -1 do
						recorded.drawings[n] = nil
					end
					return cells, points, ERASED
				end

				mapgm:DrawDebug()
				local cells, points, ERASED = count()
				assert.same({ group = 2 }, cells)
				assert.equal(2 + 2, points)
				assert.same({ 1 }, ERASED)

				for layer in pairs(mapgm.DRAW_LAYERS) do
					mapgm.DRAW_LAYERS[layer] = true
				end
				mapgm:DrawDebug()
				cells, points, ERASED = count()
				assert.same({
					group = 2,
					room = 12 + 8,
					veh = 12,
					bot = 12,
					amp = 20,
					spider = 16,
					hov = 20,
					shp = 8,
					sub = 8,
					air = 24,
				}, cells)
				assert.equal(2 + 2, points)
				assert.same({ 1 }, ERASED)
			end
		)
	end)
end)

describe("SGO PathGM on MapGM", function()
	local OUT ---@type number[]
	local NO_LABS = {} -- no lab in the way

	before_each(function()
		OUT = { 9, 9, 9, 9, 9, 9, 9, 9, 9, 9 }
	end)

	it("is a global module", function()
		local _, _, ai = boot({})

		assert.same({ "PathGM", "global" }, { ai.pathgm:Name(), ai.pathgm:Scope() })
		assert.equal(ai.global.pathgm, ai.pathgm)
	end)

	it("goes through a cell of the plateau on its valley, with a waypoint where it enters it", function()
		local mapgm, gridgm, ai = boot(ring(34, 61))
		local i = gridgm:GridToIndex(2, 2)

		assert.equal(2, mapgm:NetworkAt("veh", i))
		assert.equal(2, ai.pathgm:Path("veh", NO_LABS, 128, 384, 640, 384, OUT))
		assert.same({ centre(32), centre(48), 640, 384 }, OUT)
		assert.equal(1, mapgm:ComponentAt("veh", OUT[1], OUT[2]))
	end)

	it("gives no waypoint to another component, and one in the same cell", function()
		local _, _, ai = boot(ring(34, 61))

		assert.equal(0, ai.pathgm:Path("veh", NO_LABS, 128, 384, centre(40), centre(40), OUT))
		assert.same({}, OUT)
		assert.equal(0, ai.pathgm:Path("shp", NO_LABS, 128, 384, 640, 384, OUT))
		assert.equal(1, ai.pathgm:Path("veh", NO_LABS, 128, 384, 200, 300, OUT))
		assert.same({ 200, 300 }, OUT)
	end)

	-- a wall of squares that do not pass across the cell 2, 2 and the ones above it, with a way around in the row 1
	local function cutCell()
		local function onWall(x, z)
			return x >= 384 and x <= 400 and z > 256
		end
		return {
			height = function(x, z)
				return onWall(x, z) and 500 or 10
			end,
			wall = onWall,
		}
	end

	it("goes around a cell that its component crosses only from one side", function()
		local mapgm, gridgm, ai = boot(cutCell())
		local CLASS = mapgm.CLASSES.veh
		local i = gridgm:GridToIndex(2, 2)

		assert.equal(2, CLASS.PARTS[i])
		assert.equal(1, mapgm:ComponentsIn("veh", i, OUT))
		local count = ai.pathgm:Path("veh", NO_LABS, 128, 384, 640, 384, OUT)
		local through = false
		for k = 1, count do
			through = through or gridgm:RawPosToIndex(OUT[2 * k - 1], OUT[2 * k]) == gridgm:GridToIndex(2, 1)
		end
		assert.is_true(through)
		assert.same({ 640, 384 }, { OUT[2 * count - 1], OUT[2 * count] })
	end)

	it("keeps only the last waypoint of a straight path of turns", function()
		local _, _, ai = boot({})

		local count = ai.pathgm:Path("veh", NO_LABS, 128, 384, 1400, 384, OUT)
		assert.is_true(count > 3)
		assert.equal(1, ai.pathgm:Path("veh", NO_LABS, 128, 384, 1400, 384, OUT, nil, true))
		assert.same({ 1400, 384 }, OUT)
	end)

	describe("the paths kept", function()
		-- the searches of A* that ai.pathgm makes from now on
		local function searches(ai)
			local SEARCHES, AStar = { n = 0 }, ai.pathgm.AStar
			ai.pathgm.AStar = function(...)
				SEARCHES.n = SEARCHES.n + 1
				return AStar(...)
			end
			return SEARCHES
		end

		it("make no search for a path with no costs between the same parts, and the same waypoints", function()
			local _, _, ai = boot(cutCell())
			local count = ai.pathgm:Path("veh", NO_LABS, 128, 384, 640, 384, OUT)
			local FIRST = { unpack(OUT, 1, 2 * count) }
			local SEARCHES = searches(ai)

			assert.equal(count, ai.pathgm:Path("veh", NO_LABS, 128, 384, 640, 384, OUT))
			assert.same(FIRST, OUT)
			assert.equal(count, ai.pathgm:Path("veh", NO_LABS, 136, 392, 648, 392, OUT)) -- the same parts
			assert.same({ 648, 392 }, { OUT[2 * count - 1], OUT[2 * count] })
			assert.equal(0, SEARCHES.n)
			ai.pathgm:Path("veh", NO_LABS, 640, 384, 128, 384, OUT) -- the other way
			ai.pathgm:Path("veh", NO_LABS, 128, 384, 640, 384, OUT, ai.gridgm:NewDense(0)) -- with costs
			ai.pathgm:Path("veh", NO_LABS, 128, 384, 640, 384, OUT, ai.gridgm:NewDense(0))
			assert.equal(3, SEARCHES.n)
		end)

		it("are forgotten all together when they are too many, and found again as they were", function()
			local _, _, ai = boot(cutCell())
			local count = ai.pathgm:Path("veh", NO_LABS, 128, 384, 640, 384, OUT)
			local FIRST = { unpack(OUT, 1, 2 * count) }
			ai.pathgm.memoSize = ai.pathgm.memoUsed + 1 -- the next one does not fit
			ai.pathgm:Path("veh", NO_LABS, 128, 384, 1400, 384, OUT)
			assert.equal(0, next(ai.pathgm.MEMO[ai.mapgm.CLASSES.veh]) and 1 or 0)
			local SEARCHES = searches(ai)

			assert.equal(count, ai.pathgm:Path("veh", NO_LABS, 128, 384, 640, 384, OUT))
			assert.same(FIRST, OUT)
			assert.equal(1, SEARCHES.n)
		end)

		it("have a place for every start and end, and the one that made room for itself is found again", function()
			local _, _, ai = boot(cutCell())
			local pathgm, CLASS = ai.pathgm, ai.mapgm.CLASSES.veh
			local from = ai.mapgm:PartAt("veh", 128, 384)
			local SEARCHES = searches(ai)
			pathgm:chainOf(CLASS, from, from + 1)
			pathgm:chainOf(CLASS, from, from + 2)
			local ROW = pathgm.MEMO[CLASS][from]
			assert.is_number(ROW[from + 1])
			assert.is_number(ROW[from + 2])
			assert.are_not.equal(ROW[from + 1], ROW[from + 2])
			pathgm.memoSize = pathgm.memoUsed + 1 -- the next one does not fit
			local length = pathgm:chainOf(CLASS, from, from + 3)
			assert.equal(3, SEARCHES.n)
			assert.is_nil(pathgm.MEMO[CLASS][from][from + 1])

			assert.equal(length, pathgm:chainOf(CLASS, from, from + 3))
			assert.equal(3, SEARCHES.n)
		end)

		it("measure a road: elmos along the path, huge without one", function()
			local _, _, ai = boot(ring(34, 61))

			assert.equal(math.huge, ai.pathgm:RoadLength("veh", NO_LABS, 128, 384, centre(40), centre(40)))
			assert.equal(72, ai.pathgm:RoadLength("veh", NO_LABS, 128, 384, 200, 384))
			local count = ai.pathgm:Path("veh", NO_LABS, 128, 384, 640, 384, OUT)
			local length, x, z = 0, 128, 384
			for k = 1, count do
				length = length + math.sqrt((OUT[2 * k - 1] - x) ^ 2 + (OUT[2 * k] - z) ^ 2)
				x, z = OUT[2 * k - 1], OUT[2 * k]
			end
			assert.equal(length, ai.pathgm:RoadLength("veh", NO_LABS, 128, 384, 640, 384))
		end)

		it("choose of some points the closest by road, the first of two as close; 0 if none has a road", function()
			local _, _, ai = boot(ring(34, 61))
			local XS, ZS = { centre(40), 640, 200, 200 }, { centre(40), 384, 384, 384 }

			assert.same({ 3, 72 }, { ai.pathgm:ClosestByRoad("veh", NO_LABS, 128, 384, XS, ZS, 4) })
			assert.same({ 2 }, { (ai.pathgm:ClosestByRoad("veh", NO_LABS, 128, 384, XS, ZS, 2)) })
			assert.same({ 0, math.huge }, { ai.pathgm:ClosestByRoad("veh", NO_LABS, 128, 384, XS, ZS, 1) })
		end)
	end)

	describe("the paths of one search (Fan)", function()
		-- the length of the last chain of n parts, as a search counts it
		local function lengthOf(ai, CLASS, n, COSTS)
			local CHAIN, sum = ai.pathgm.CHAIN, 0
			for k = 2, n do
				local X, Z = ai.gridgm:IndexToGrid(CLASS.CELL[CHAIN[k - 1]])
				local nextX, nextZ = ai.gridgm:IndexToGrid(CLASS.CELL[CHAIN[k]])
				local straight = X == nextX or Z == nextZ
				sum = sum + (straight and 12 or 17) + (COSTS and COSTS:Get(CLASS.CELL[CHAIN[k]]) or 0)
			end
			return sum
		end

		it("are as long as the ones searched alone, to every part, with and without costs", function()
			for _, WORLD in ipairs({ {}, ring(34, 61), cutCell() }) do
				local _, gridgm, ai = boot(WORLD)
				local pathgm, CLASS = ai.pathgm, ai.mapgm.CLASSES.veh
				local COSTS = gridgm:NewDense(0)
				for i = 1, gridgm.gridArea do
					COSTS:Set(i, i * 7 % 5 * 15)
				end
				local from = ai.mapgm:PartAt("veh", 128, 384)
				local reached = 0
				for _, costs in ipairs({ COSTS, false }) do
					local USED = costs or nil
					for to = 1, CLASS.nodes do
						local alone = pathgm:AStar(CLASS.NEAR, from, to, USED, CLASS.CELL)
						pathgm:Fan("veh", 128, 384, USED)
						local n = pathgm:chainOf(CLASS, from, to, USED)
						if alone then
							assert.same({ from, to }, { pathgm.CHAIN[1], pathgm.CHAIN[n] })
							assert.equal(alone, lengthOf(ai, CLASS, n, USED))
							reached = reached + 1
						else
							assert.equal(0, n)
						end
					end
				end
				assert.is_true(reached >= 20)
			end
		end)

		it("how long they are, in elmos with their costs, to any place; huge where it does not get", function()
			local _, gridgm, ai = boot({})
			local pathgm, COSTS = ai.pathgm, gridgm:NewDense(0)
			pathgm:Fan("veh", 128, 384, COSTS)
			assert.equal(512, pathgm:FanLength(640, 384))
			COSTS:Set(gridgm:RawPosToIndex(640, 384), 12)
			pathgm:Fan("veh", 128, 384, COSTS)
			assert.equal(768, pathgm:FanLength(640, 384))
			assert.equal(math.huge, pathgm:FanLength(-10, 384))
		end)

		it("are read only from its part, class and costs, till another search or FanOver", function()
			local _, gridgm, ai = boot({})
			local pathgm, searches, AStar = ai.pathgm, 0, ai.pathgm.AStar
			pathgm.AStar = function(...)
				searches = searches + 1
				return AStar(...)
			end
			local COSTS = gridgm:NewDense(0)
			-- how many searches a path makes, right after a Fan with COSTS and what comes in between
			local function made(Between, mtype, x, COSTS_OF_PATH)
				pathgm:Fan("veh", 128, 384, COSTS)
				if Between then
					Between()
				end
				searches = 0
				assert.is_true(pathgm:Path(mtype or "veh", NO_LABS, x or 128, 384, 1400, 384, OUT, COSTS_OF_PATH) > 0)
				return searches
			end
			assert.equal(0, made(nil, "veh", 128, COSTS))
			assert.equal(0, made(nil, "veh", 136, COSTS)) -- the same part
			assert.equal(1, made(nil, "veh", 640, COSTS))
			assert.equal(1, made(nil, "bot", 128, COSTS))
			assert.equal(1, made(nil, "veh", 128, gridgm:NewDense(0)))
			assert.equal(1, made(nil, "veh", 128, nil))
			assert.equal(
				1,
				made(function()
					pathgm:FanOver()
				end, "veh", 128, COSTS)
			)
			assert.equal(
				1,
				made(function()
					pathgm:Dijkstra(ai.mapgm.CLASSES.veh.NEAR, { 1 })
				end, "veh", 128, COSTS)
			)
			assert.equal(
				1,
				made(function()
					pathgm:Path("veh", NO_LABS, 640, 384, 128, 384, OUT, COSTS)
				end, "veh", 128, COSTS)
			)
		end)
	end)

	it("goes straight in the air, a waypoint for every cell", function()
		local _, _, ai = boot({})

		assert.equal(5, ai.pathgm:Path("air", NO_LABS, 100, 100, 1400, 900, OUT))
		assert.same({ 360, 260, 620, 420, 880, 580, 1140, 740, 1400, 900 }, OUT)
	end)

	describe("NearestFree", function()
		-- the lab of world.lab (LAB, facing as world.lab.facing), as the list that AlliesAM keeps of the labs: a card with
		-- its place and the half sides of its footprint as it faces; again after a change of world.lab
		local function labList(world)
			local halfX, halfZ = LAB.xsize * 4, LAB.zsize * 4
			if world.lab.facing % 2 == 1 then
				halfX, halfZ = halfZ, halfX
			end
			return { { x = world.lab.x, z = world.lab.z, halfX = halfX, halfZ = halfZ } }
		end

		-- a lab of 96 x 96 elmos at 640, 384
		local function lab(world)
			world.blocked = function(x, z)
				return math.abs(x - 640) < 48 and math.abs(z - 384) < 48
			end
			return world
		end

		it("finds the closest free square around a building, as TestMoveOrder tells, within reach", function()
			local _, _, ai, recorded = boot(lab({}))

			assert.same({ centre(86), centre(48) }, { ai.pathgm:NearestFree("veh", NO_LABS, 640, 384, nil, 256) })
			assert.same({ 1, centre(86), 10, centre(48) }, { unpack(recorded.moveCalls[#recorded.moveCalls], 1, 4) })
			assert.same({ true, true, true }, { unpack(recorded.moveCalls[#recorded.moveCalls], 8, 10) })
			assert.is_nil(recorded.moveCalls[#recorded.moveCalls][5])
			assert.same({}, { ai.pathgm:NearestFree("veh", NO_LABS, 640, 384, nil, 40) })
			assert.same({ 600, 300 }, { ai.pathgm:NearestFree("veh", NO_LABS, 600, 300, 1, 40) })
		end)

		it("takes no square under the footprint of a lab, of any team, as it faces", function()
			local world = { lab = { x = 640, z = 384, facing = 0 } }
			local _, _, ai = boot(world)
			local LABS = labList(world)

			assert.same({ centre(80), centre(52) }, { ai.pathgm:NearestFree("veh", LABS, 640, 384, nil, 256) })
			local x, z = ai.pathgm:NearestFree("air", LABS, 640, 384, nil, 256)
			assert.is_true(math.abs(x - 640) >= 48 or math.abs(z - 384) >= 32)
			world.lab.facing = 1 --east: 64 elmos on X, 96 on Z
			LABS = labList(world)
			assert.same({ centre(75), centre(48) }, { ai.pathgm:NearestFree("veh", LABS, 624, 384, nil, 256) })
		end)

		it("moves a waypoint on a lab to a free square of its cell", function()
			local world = {}
			local mapgm, gridgm, ai = boot(world)
			local count = ai.pathgm:Path("veh", NO_LABS, 128, 384, 1400, 384, OUT)
			local x, z = OUT[3], OUT[4]
			world.lab = { x = x, z = z, facing = 0 }
			local LABS = labList(world)

			assert.equal(count, ai.pathgm:Path("veh", LABS, 128, 384, 1400, 384, OUT))
			assert.is_true(math.abs(OUT[3] - x) >= 48 or math.abs(OUT[4] - z) >= 32)
			assert.equal(gridgm:RawPosToIndex(x, z), gridgm:RawPosToIndex(OUT[3], OUT[4]))
			assert.equal(1, mapgm:ComponentAt("veh", OUT[3], OUT[4]))
		end)

		it("treads on the labs it is not given, of an enemy alliance, and keeps off those it is given", function()
			local world = { lab = { x = 640, z = 384, facing = 0 } }
			local _, _, ai = boot(world)
			local LABS = labList(world)

			assert.same({ 640, 384 }, { ai.pathgm:NearestFree("veh", NO_LABS, 640, 384, nil, 256) })
			assert.same({ 640, 384 }, { ai.pathgm:NearestFree("air", NO_LABS, 640, 384, nil, 256) })
			assert.same({ centre(80), centre(52) }, { ai.pathgm:NearestFree("veh", LABS, 640, 384, nil, 256) })
		end)

		it("keeps half a footprint off the lab on every side", function()
			local world = { lab = { x = 640, z = 384, facing = 0 } } --592 to 688 on X, 352 to 416 on Z
			local _, _, ai = boot(world)
			local LABS = labList(world)

			for _, half in ipairs({ 0, 8, 16, 40 }) do
				local x, z = ai.pathgm:NearestFree("veh", LABS, 640, 384, nil, 256, half)
				assert.is_true(x < 592 - half or x >= 688 + half or z < 352 - half or z >= 416 + half, half)
			end
			assert.same({ 640, 384 }, { ai.pathgm:NearestFree("veh", NO_LABS, 640, 384, nil, 256, 40) })
			assert.is_nil(ai.pathgm:NearestFree("veh", LABS, 600, 384, nil, 8, 16)) --inside the widened footprint
		end)

		it("keeps a waypoint half a footprint off an allied lab, and on a lab of an enemy", function()
			local world = {}
			local _, _, ai = boot(world)
			ai.pathgm:Path("veh", NO_LABS, 128, 384, 1400, 384, OUT)
			local x, z = OUT[3], OUT[4]
			world.lab = { x = x + 60, z = z, facing = 0 } --the waypoint is off the lab by 12 elmos
			local LABS = labList(world)

			ai.pathgm:Path("veh", LABS, 128, 384, 1400, 384, OUT, nil, nil, 0)
			assert.same({ x, z }, { OUT[3], OUT[4] })
			ai.pathgm:Path("veh", LABS, 128, 384, 1400, 384, OUT, nil, nil, 32)
			assert.is_true(OUT[3] < x + 60 - 48 - 32 or OUT[3] >= x + 60 + 48 + 32 or math.abs(OUT[4] - z) >= 32 + 32)
			ai.pathgm:Path("veh", NO_LABS, 128, 384, 1400, 384, OUT, nil, nil, 32)
			assert.same({ x, z }, { OUT[3], OUT[4] })
		end)

		it("gives half of the larger side of the footprint of a unit def", function()
			local _, _, ai = boot({})

			assert.equal(96, ai.pathgm:HalfFootprint(7))
			assert.equal(0, ai.pathgm:HalfFootprint(12345))
		end)

		it("takes only a square of the component asked for", function()
			local _, _, ai = boot(ring(34, 61))
			local x, z = centre(36), centre(47)

			assert.same({ centre(32), centre(47) }, { ai.pathgm:NearestFree("veh", NO_LABS, x, z, 1, 256) })
			assert.same({ x, z }, { ai.pathgm:NearestFree("veh", NO_LABS, x, z, nil, 256) })
			assert.same({ x, z }, { ai.pathgm:NearestFree("veh", NO_LABS, x, z, 2, 256) })
			assert.same({ centre(33), z }, { ai.pathgm:NearestFree("shp", NO_LABS, x, z, nil, 256) }) --the trench is water
		end)
	end)
end)
