---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- BarrierTM on invented maps of squares of 16 elmos, the squares of FINE (MapGM): the real GridGM, a MapGM that has only
-- FINE, the metal spots and Reachable, and the starts of the teams. Everything runs in an environment of its own, so no
-- global of the suite changes.
local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local ROOT = "luarules/gadgets/ai/"
local SIZE = 16 --elmos on a side of a square of FINE
local BOT, VEH, BOTH = 1, 2, 3 --the codes of FINE: the sum of the bits of the mtypes that pass

-- world = { sideX, sideZ, squares; code(fx, fz) of FINE; starts = { [team] = { x, z, ally team } }, our team 0; METALS }
local function newBarrierTM(world)
	local lines = {}
	local spring = {
		GetTeamStartPosition = function(teamId)
			local START = world.starts[teamId]
			if START then
				return START[1], 0, START[2]
			end
		end,
		GetTeamList = function()
			local LIST = {}
			for teamId in pairs(world.starts) do
				LIST[#LIST + 1] = teamId
			end
			table.sort(LIST)
			LIST[#LIST + 1] = 99
			return LIST
		end,
		GetGaiaTeamID = function()
			return 99
		end,
		GetTeamAllyTeamID = function(teamId)
			return world.starts[teamId] and world.starts[teamId][3]
		end,
		Echo = function(line)
			lines[#lines + 1] = line
		end,
	}
	local env = SpecEnv.new({ Spring = spring })
	env.shard_include = function(name)
		env.VFS.Include(ROOT .. "SGO/" .. name .. ".lua")
	end
	for _, name in ipairs({ "class", "aibase", "module" }) do
		env.VFS.Include(ROOT .. "shard_runtime/" .. name .. ".lua")
	end
	env.VFS.Include(ROOT .. "SGO/grid_gm.lua")
	local grid = env.GridGM()
	grid.map = {
		MapDimensions = function()
			return { x = world.sideX * SIZE / 8, y = 0, z = world.sideZ * SIZE / 8 }
		end,
		GetGroundHeight = function()
			return 10
		end,
	}
	grid:Init()
	local FINE = { size = SIZE, sideX = world.sideX, sideZ = world.sideZ, PASS = {}, BIT = { bot = 1, veh = 2 } }
	for fz = 0, world.sideZ - 1 do
		for fx = 0, world.sideX - 1 do
			FINE.PASS[fz * world.sideX + fx + 1] = world.code(fx, fz)
		end
	end
	env.VFS.Include(ROOT .. "SGO/barrier_tm.lua")
	local module = env.BarrierTM()
	module.ai = {
		id = 0,
		allyId = 0,
		gridgm = grid,
		mapgm = {
			FINE = FINE,
			METALS = world.METALS or {},
			Reachable = function()
				return true
			end,
		},
	}
	module.game = {
		SendToConsole = function(_, ...)
			lines[#lines + 1] = table.concat({ ... }, " ")
		end,
	}
	module.drawings = {}
	module.map = {}
	for _, name in ipairs({ "DrawLine", "DrawCircle", "EraseAll" }) do
		module.map[name] = function(_, ...)
			module.drawings[#module.drawings + 1] = { name, ... }
		end
	end
	module:Init()
	return module, grid, lines
end

-- 128 x 64 squares, 2048 x 1024 elmos: our start on the west, the enemy on the east; our side is x <= 1024
local WEST, EAST = { 256, 512, 0 }, { 1792, 512, 1 }

local function widths(BARRIER) -- of its chokes, in order of width
	local LIST = {}
	for n, CHOKE in ipairs(BARRIER.CHOKES) do
		LIST[n] = math.floor(CHOKE.width + 0.5)
	end
	table.sort(LIST)
	return LIST
end

-- a wall of columns 50 to 53 (x 800 to 864) with a gap of the rows from first to last, where gapCode passes
local function wall(first, last, gapCode)
	return function(fx, fz)
		if fx >= 50 and fx <= 53 then
			return fz >= first and fz <= last and gapCode or 0
		end
		return BOTH
	end
end

describe("SGO BarrierTM", function()
	it("is a team module, with no barrier without an enemy start", function()
		local barriertm = newBarrierTM({ sideX = 128, sideZ = 64, code = wall(28, 32, BOTH), starts = { [0] = WEST } })

		assert.same(
			{ "BarrierTM", "barriertm", "team" },
			{ barriertm:Name(), barriertm:internalName(), barriertm:Scope() }
		)
		assert.same({}, barriertm:Barriers("bot"))
		assert.same({}, barriertm:Barriers("air"))
		assert.equal(0, barriertm:StageAt("bot", 1))
	end)

	it("closes a corridor at its narrowest: a wall with a gap of 5 squares is one choke of 80 elmos", function()
		local barriertm =
			newBarrierTM({ sideX = 128, sideZ = 64, code = wall(28, 32, BOTH), starts = { [0] = WEST, [1] = EAST } })

		for _, mtype in ipairs({ "bot", "veh" }) do
			local BARRIERS = barriertm:Barriers(mtype)
			assert.equal(1, #BARRIERS) -- no metal spot: no next stage
			local BARRIER = BARRIERS[1]
			assert.same({ 80 }, widths(BARRIER))
			assert.equal(80, BARRIER.lane)
			assert.same(
				{ 1, 1, false, false, 0 },
				{ BARRIER.stage, BARRIER.enemy, BARRIER.ring, BARRIER.open, #BARRIER.leaks }
			)
			local CHOKE = BARRIER.CHOKES[1]
			assert.same({ 1, 1 }, { CHOKE.enemy, CHOKE.sector })
			assert.is_true(CHOKE.x >= 800 and CHOKE.x < 864 and CHOKE.z > 448 and CHOKE.z < 528)
			assert.is_true(BARRIER.area >= 50 * 64 / 256 and BARRIER.area <= 54 * 64 / 256) -- the squares west of it
		end
	end)

	it("crosses two craters by the hole between them and the passages to the edges", function()
		local function craters(fx, fz)
			if (fx - 52) ^ 2 + (fz - 16) ^ 2 <= 144 or (fx - 52) ^ 2 + (fz - 48) ^ 2 <= 144 then
				return 0
			end
			return BOTH
		end
		local barriertm = newBarrierTM({ sideX = 128, sideZ = 64, code = craters, starts = { [0] = WEST, [1] = EAST } })

		local BARRIER = barriertm:Barriers("bot")[1]
		assert.same({ 48, 64, 112 }, widths(BARRIER)) -- rows 61 to 63, 0 to 3, 29 to 35 of the column 52
		assert.equal(224, BARRIER.lane)
	end)

	it("crosses water by a ford for the bots and only by the bridge for the vehicles", function()
		local function river(fx, fz)
			if fx >= 56 and fx <= 59 then
				return fz >= 10 and fz <= 15 and BOT or fz >= 40 and fz <= 42 and BOTH or 0
			end
			return BOTH
		end
		local barriertm = newBarrierTM({ sideX = 128, sideZ = 64, code = river, starts = { [0] = WEST, [1] = EAST } })

		assert.same({ 48, 96 }, widths(barriertm:Barriers("bot")[1]))
		assert.same({ 48 }, widths(barriertm:Barriers("veh")[1]))
	end)

	it("keeps to our side: the gap of a wall nearer the enemy is not a choke of ours", function()
		local function farWall(fx, fz)
			if fx >= 80 and fx <= 83 then
				return fz >= 30 and fz <= 31 and BOTH or 0
			end
			return BOTH
		end
		local barriertm = newBarrierTM({ sideX = 128, sideZ = 64, code = farWall, starts = { [0] = WEST, [1] = EAST } })

		local BARRIER = barriertm:Barriers("bot")[1]
		assert.same({ 1024 }, widths(BARRIER)) -- a line of open ground from edge to edge, 64 squares
		for _, CHOKE in ipairs(BARRIER.CHOKES) do
			assert.is_true(CHOKE.x <= 1024)
		end
	end)

	it("drops a crack narrower than LEAST_CHOKE from the chokes, and counts it", function()
		local function cracked(fx, fz)
			if fx >= 50 and fx <= 53 then
				return (fz == 10 or fz >= 40 and fz <= 44) and BOTH or 0
			end
			return BOTH
		end
		local barriertm = newBarrierTM({ sideX = 128, sideZ = 64, code = cracked, starts = { [0] = WEST, [1] = EAST } })

		local BARRIER = barriertm:Barriers("bot")[1]
		assert.same({ 80 }, widths(BARRIER))
		assert.same({ 1, 80 }, { BARRIER.cracks, BARRIER.lane })
	end)

	it("is a ring around a start closed by craters, without the way to the edge and back", function()
		-- 192 x 192 squares; a ring of rock of radius 40 to 43 squares around our start, with a gap of 6 squares
		local function ring(fx, fz)
			local dx, dz = fx + 0.5 - 64, fz + 0.5 - 64
			local radius = math.sqrt(dx * dx + dz * dz)
			if radius >= 40 and radius <= 43 and not (dx > 0 and math.abs(dz) <= 2.5) then
				return 0
			end
			return BOTH
		end
		local barriertm = newBarrierTM({
			sideX = 192,
			sideZ = 192,
			code = ring,
			starts = { [0] = { 1024, 1024, 0 }, [1] = { 2900, 2900, 1 } },
		})

		local BARRIER = barriertm:Barriers("bot")[1]
		assert.is_true(BARRIER.ring)
		assert.same({ 96 }, widths(BARRIER))
		assert.is_false(BARRIER.open)
		assert.is_true(BARRIER.area > 20 and BARRIER.area < 30) -- pi * 43 ^ 2 squares, 22.7 cells
	end)

	it(
		"makes the next stage close in the next metal spot: with the wall and a short line, without room farther",
		function()
			local world = { sideX = 128, sideZ = 64, code = wall(28, 32, BOTH), starts = { [0] = WEST, [1] = EAST } }
			world.METALS = { { x = 100, z = 100 }, { x = 900, z = 200 } }
			local barriertm, grid = newBarrierTM(world)

			local BARRIERS = barriertm:Barriers("bot")
			assert.equal(2, #BARRIERS) -- no spot left after the second
			assert.same({ 1 }, BARRIERS[1].METALS)
			assert.same({ 80 }, widths(BARRIERS[1]))
			-- no line 512 elmos past the wall on our side: the gap of the wall, and a line from the wall to the edge
			assert.same({ 1, 2 }, BARRIERS[2].METALS)
			local WIDTHS = widths(BARRIERS[2])
			assert.same({ 2, 80 }, { #WIDTHS, WIDTHS[1] })
			assert.is_true(WIDTHS[2] < 1024 - 80)
			assert.equal(1, barriertm:StageAt("bot", grid:RawPosToIndex(256, 512)))
			assert.is_true(BARRIERS[2].area > BARRIERS[1].area)
			assert.equal(0, barriertm:StageAt("bot", grid:RawPosToIndex(950, 900)))
			assert.equal(0, barriertm:StageAt("bot", grid:RawPosToIndex(1500, 512)))
		end
	)

	it("keeps STAGE_STEP between two stages when our side has room", function()
		-- 256 x 64 squares, the enemy at x 3840: our side is x <= 2048; a wall with a gap at x 800 to 864
		local world =
			{ sideX = 256, sideZ = 64, code = wall(28, 32, BOTH), starts = { [0] = WEST, [1] = { 3840, 512, 1 } } }
		world.METALS = { { x = 100, z = 100 }, { x = 900, z = 200 } }
		local barriertm = newBarrierTM(world)

		local BARRIERS = barriertm:Barriers("bot")
		assert.equal(2, #BARRIERS)
		assert.same({ 1, 2 }, BARRIERS[2].METALS)
		for _, CHOKE in ipairs(BARRIERS[2].CHOKES) do
			assert.is_true(CHOKE.x >= 864 + 512) -- past the wall and the area of the first barrier
		end
	end)

	it("draws the barriers of drawMtype only when asked: lines, and every choke with its width", function()
		local barriertm =
			newBarrierTM({ sideX = 128, sideZ = 64, code = wall(28, 32, BOTH), starts = { [0] = WEST, [1] = EAST } })
		assert.same({}, barriertm.drawings)

		barriertm.drawDebug = true
		barriertm:DrawDebug()
		assert.same({ "EraseAll", 2 }, barriertm.drawings[1])
		local labels, circles = {}, 0
		for n = 2, #barriertm.drawings do
			local DRAWING = barriertm.drawings[n]
			if DRAWING[1] == "DrawLine" and DRAWING[5] then
				labels[#labels + 1] = DRAWING[5]
			elseif DRAWING[1] == "DrawCircle" then
				circles = circles + 1
				assert.equal(40, DRAWING[3])
			end
			assert.same({ 1, 0, 0, 1 }, DRAWING[4]) -- red, the first stage
		end
		assert.same({ "80" }, labels)
		assert.equal(1, circles)
	end)
end)
