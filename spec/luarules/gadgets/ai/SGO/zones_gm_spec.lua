---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- ZonesGM on invented maps of squares of 16 elmos, the squares of FINE (MapGM): the real GridGM and a MapGM that has
-- only FINE and the metal spots. Everything runs in an environment of its own, so no global of the suite changes.
local SpecEnv = VFS.Include("spec/support/spec_env.lua")

local ROOT = "luarules/gadgets/ai/"
local SIZE = 16 --elmos on a side of a square of FINE
local SIDE_X, SIDE_Z = 128, 64 --squares: 2048 x 1024 elmos, 8 x 4 cells
local COM, SEA = 1, 2 --the bits of the commander and of the sea in the codes of FINE

-- open(fx, fz): true where the commander passes on land, "sea" where it passes on the sea, and the slope of the square
-- in degrees, 0 if none; METALS, the metal spots; mapgm, in place of the one made here; PROFILE, of the one made here;
-- mergeSize, MERGE_SIZE if not the one of the file; STARTS, { MAP = { { x, z }... }, TEAMS = { { x, z }... } }, the starts
-- of the map and of the teams, none if not given: the commanders build within 145 elmos. Returns the module, its lines
-- to the console and those of Spring.Echo
local function newZonesGM(open, METALS, mapgm, PROFILE, mergeSize, STARTS)
	local lines = {}
	local env = SpecEnv.new({})
	env.Game.squareSize = 8
	STARTS = STARTS or { MAP = {}, TEAMS = {} }
	env.UnitDefNames = { armcom = { buildDistance = 145 }, corcom = { buildDistance = 140 } }
	env.Spring.GetMapStartPositions = function()
		local POSITIONS = {}
		for n, START in ipairs(STARTS.MAP) do
			POSITIONS[n - 1] = { START[1], 0, START[2] }
		end
		return POSITIONS
	end
	env.Spring.GetGaiaTeamID = function()
		return #STARTS.TEAMS
	end
	env.Spring.GetTeamList = function()
		local TEAMS = {}
		for team = 0, #STARTS.TEAMS do
			TEAMS[#TEAMS + 1] = team
		end
		return TEAMS
	end
	env.Spring.GetTeamStartPosition = function(team)
		local START = STARTS.TEAMS[team + 1] or { -100, -100 }
		return START[1], 0, START[2], START[1] >= 0
	end
	local echoes = {}
	env.Spring.Echo = function(line)
		echoes[#echoes + 1] = line
	end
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
			return { x = SIDE_X * SIZE / 8, y = 0, z = SIDE_Z * SIZE / 8 }
		end,
		GetGroundHeight = function()
			return 10
		end,
	}
	grid:Init()
	local FINE = { size = SIZE, sideX = SIDE_X, sideZ = SIDE_Z, PASS = {}, BIT = { com = COM }, seaBit = SEA }
	FINE.seaSquares, FINE.slopeUnit, FINE.slopeSteps = 0, 4, 10
	for fz = 0, SIDE_Z - 1 do
		for fx = 0, SIDE_X - 1 do
			local square, slope = open(fx, fz)
			local code = square == "sea" and COM + SEA or square and COM or 0
			FINE.PASS[fz * SIDE_X + fx + 1] = code + math.floor((slope or 0) * 10 + 0.5) * 4
			FINE.seaSquares = FINE.seaSquares + (square == "sea" and 1 or 0)
		end
	end
	env.VFS.Include(ROOT .. "SGO/zones_gm.lua")
	env.ZonesGM.MERGE_SIZE = mergeSize or env.ZonesGM.MERGE_SIZE
	local module = env.ZonesGM()
	module.ai = {
		gridgm = grid,
		mapgm = mapgm or { FINE = FINE, METALS = METALS or {}, PROFILE = PROFILE },
		Name = function()
			return "SGO"
		end,
		Scope = function()
			return "global"
		end,
	}
	module.game = {
		SendToConsole = function(_, ...)
			lines[#lines + 1] = table.concat({ ... }, " ")
		end,
	}
	module.drawings = {}
	module.map = {}
	for _, name in ipairs({ "DrawLine", "DrawPoint", "DrawRectangle", "EraseAll" }) do
		module.map[name] = function(_, ...)
			module.drawings[#module.drawings + 1] = { name, ... }
		end
	end
	module:Init()
	return module, lines, echoes
end

local function everywhere()
	return true
end

-- two rooms, columns 4 to 47 and 80 to 123, rows 4 to 59; a corridor of the rows 30 to 34 joins them: 80 elmos
local function rooms(fx, fz)
	local room = fz >= 4 and fz <= 59 and (fx >= 4 and fx <= 47 or fx >= 80 and fx <= 123)
	return room or fx > 47 and fx < 80 and fz >= 30 and fz <= 34
end

-- a wall of the columns 62 to 65 from edge to edge, but for the rows of the gap
local function wall(first, last)
	return function(fx, fz)
		return fx < 62 or fx > 65 or fz >= first and fz <= last
	end
end

local function widths(zonesgm) -- of the chokes, in order
	local LIST = {}
	for n, CHOKE in ipairs(zonesgm:Chokes()) do
		LIST[n] = CHOKE.width
	end
	table.sort(LIST)
	return LIST
end

describe("SGO ZonesGM", function()
	it("is a global module, and an open field is one zone with no choke", function()
		local zonesgm = newZonesGM(everywhere)

		assert.same({ "ZonesGM", "zonesgm", "global" }, { zonesgm:Name(), zonesgm:internalName(), zonesgm:Scope() })
		assert.equal(1, #zonesgm.ZONES)
		assert.same({}, zonesgm:Chokes())
		local ZONE = zonesgm:Zone(1)
		assert.same({ 32, SIDE_X * SIDE_Z, 1008 }, { ZONE.cells, ZONE.squares, ZONE.width }) -- 32 squares from the edge
		assert.is_true(ZONE.z > 448 and ZONE.z < 576)
		assert.same({}, zonesgm:Neighbours(1))
		assert.same({}, zonesgm:Coasts(1))
		assert.same({ "land", 1, 0 }, { ZONE.kind, #zonesgm:Zones("land"), #zonesgm:Zones("sea") })
		assert.same({ 1, 1, 0, 0 }, {
			zonesgm:ZoneAt(0, 0),
			zonesgm:ZoneAt(2047, 1023),
			zonesgm:ZoneAt(2048, 0),
			zonesgm:ZoneAt(-1, 0),
		})
	end)

	it("splits two rooms at the corridor between them: one choke as wide as the corridor, from wall to wall", function()
		local METALS = { { x = 400, z = 500 }, { x = 1600, z = 300 }, { x = 1990, z = 500 }, { x = 1000, z = 100 } }
		local zonesgm = newZonesGM(rooms, METALS)

		assert.equal(2, #zonesgm.ZONES)
		local west, east = zonesgm:ZoneAt(400, 500), zonesgm:ZoneAt(1600, 500)
		assert.same({ 1, 2 }, { math.min(west, east), math.max(west, east) })
		assert.equal(0, zonesgm:ZoneAt(1000, 100)) -- the rock between the rooms
		local ROCK = zonesgm.ai.gridgm:RawPosToIndex(1000, 100)
		assert.same({ west, zonesgm:CellZone(ROCK) }, { zonesgm:ZoneOf(400, 500), zonesgm:ZoneOf(1000, 100) })
		assert.same({ 80 }, widths(zonesgm))
		local CHOKE = zonesgm:Chokes()[1]
		assert.same({ 1, 1, 2 }, { CHOKE.id, CHOKE.a, CHOKE.b })
		assert.is_true(CHOKE.x > 48 * SIZE and CHOKE.x < 80 * SIZE)
		assert.equal(520, CHOKE.z) -- the middle row, 32
		assert.same({ CHOKE.x, CHOKE.x }, { CHOKE.x1, CHOKE.x2 })
		assert.same({ 480, 560 }, { math.min(CHOKE.z1, CHOKE.z2), math.max(CHOKE.z1, CHOKE.z2) })
		assert.same({ { zone = east, choke = 1 } }, zonesgm:Neighbours(west))
		assert.same({ { zone = west, choke = 1 } }, zonesgm:Neighbours(east))
		-- the third spot is on the rock, a square from the east room; the fourth is far from any room
		assert.same({ 1 }, zonesgm:Zone(west).METALS)
		assert.same({ 2, 3 }, zonesgm:Zone(east).METALS)
		for _, ZONE in ipairs(zonesgm.ZONES) do
			assert.is_true(ZONE.cells > 9 and ZONE.cells < 10) -- 44 x 56 squares and half of the corridor
		end
	end)

	it("splits the field at the hole between two craters, and not at a crack narrower than LEAST_CHOKE", function()
		local function craters(hole)
			return function(fx, fz)
				return (fx - 64) ^ 2 + (fz - 14 - hole) ^ 2 > 256 and (fx - 64) ^ 2 + (fz - 50 + hole) ^ 2 > 256
			end
		end
		-- the craters touch the north and the south edges; between them the rows 31 to 33 of the column 64
		local zonesgm = newZonesGM(craters(0))
		assert.equal(2, #zonesgm.ZONES)
		assert.same({ 48 }, widths(zonesgm))
		local CHOKE = zonesgm:Chokes()[1]
		assert.same({ 1032, 520 }, { CHOKE.x, CHOKE.z })
		assert.is_true(zonesgm:ZoneAt(200, 500) ~= zonesgm:ZoneAt(1800, 500))

		-- closer by one square on each side: the hole is the row 32 only, 16 elmos
		zonesgm = newZonesGM(craters(1))
		assert.equal(2, #zonesgm.ZONES)
		assert.same({}, zonesgm:Chokes())
		assert.same({}, zonesgm:Neighbours(1))
	end)

	it("joins a zone under MIN_ZONE to the neighbour with the widest neck", function()
		-- the east room is a small one, columns 80 to 99 and rows 20 to 39: 400 squares, 1.6 cells
		local function small(fx, fz)
			return fx < 80 and rooms(fx, fz) or fx >= 80 and fx <= 99 and fz >= 20 and fz <= 39
		end
		local zonesgm = newZonesGM(small)

		assert.equal(1, #zonesgm.ZONES)
		assert.same({}, zonesgm:Chokes())
		assert.same({ 1, 1 }, { zonesgm:ZoneAt(400, 500), zonesgm:ZoneAt(1500, 500) })
	end)

	it("drops a small zone with no neighbour", function()
		local function island(fx, fz)
			return rooms(fx, fz) and fx < 64 or fx >= 100 and fx <= 109 and fz >= 20 and fz <= 29
		end
		local zonesgm = newZonesGM(island)

		assert.equal(1, #zonesgm.ZONES)
		assert.same({ 1, 0 }, { zonesgm:ZoneAt(400, 500), zonesgm:ZoneAt(1680, 400) })
	end)

	it("with MERGE_SIZE width joins two zones with a neck at least merge of the narrower width, 1008 elmos", function()
		local zonesgm = newZonesGM(wall(14, 49), nil, nil, nil, "width") -- 36 rows: 560 elmos, 0.56 of the halves
		assert.equal(2, #zonesgm.ZONES)
		assert.same({ 560 }, widths(zonesgm))
		assert.same({ 1008, 1008 }, { zonesgm:Zone(1).width, zonesgm:Zone(2).width })

		zonesgm = newZonesGM(wall(6, 57), nil, nil, nil, "width") -- 52 rows: 816 elmos, 0.81
		assert.equal(1, #zonesgm.ZONES)
		assert.same({}, zonesgm:Chokes())
	end)

	it("with MERGE_SIZE area joins two open fields with a wide neck, against the diameter of their area", function()
		-- the halves of the field, about 62 x 64 squares: a circle of their area is about 1130 elmos across
		local zonesgm = newZonesGM(wall(6, 57), nil, nil, nil, "area") -- 816 elmos: under merge of it
		assert.equal(2, #zonesgm.ZONES)
		assert.same({ 816 }, widths(zonesgm))

		zonesgm = newZonesGM(wall(1, 62), nil, nil, nil, "area") -- 976 elmos
		assert.equal(1, #zonesgm.ZONES)
		assert.same({}, zonesgm:Chokes())
	end)

	it("with MERGE_SIZE area keeps apart a room with a door narrow for its area, and width joins it", function()
		-- the field west of the column 64; east of it, the room of the rows 18 to 37 and the columns 66 to 125, 1200
		-- squares and 320 elmos wide, through its door, the rows 20 to 35 of the columns 64 and 65: 240 elmos
		local function room(fx, fz)
			local door = fz >= 20 and fz <= 35 and (fx == 64 or fx == 65)
			return fx < 64 or door or fx >= 66 and fx <= 125 and fz >= 18 and fz <= 37
		end
		local zonesgm = newZonesGM(room, nil, nil, nil, "area")
		assert.equal(2, #zonesgm.ZONES)
		assert.same({ 240 }, widths(zonesgm))
		assert.is_true(zonesgm:ZoneAt(1600, 440) ~= zonesgm:ZoneAt(400, 440))

		zonesgm = newZonesGM(room, nil, nil, nil, "width") -- 240 elmos against the 304 of the room: 0.79
		assert.equal(1, #zonesgm.ZONES)
	end)

	it("gives the zone of a base: where the spots weigh most around it, and its share", function()
		-- a start of the map in each room, 1400 elmos apart: the radius is 700
		local METALS = { { x = 680, z = 500 }, { x = 1300, z = 500 }, { x = 1400, z = 500 }, { x = 1600, z = 500 } }
		local STARTS = { MAP = { { 300, 500 }, { 1700, 500 } }, TEAMS = {} }
		local zonesgm = newZonesGM(rooms, METALS, nil, nil, nil, STARTS)
		local west, east = zonesgm:ZoneAt(400, 500), zonesgm:ZoneAt(1600, 500)
		assert.is_true(west ~= east)
		assert.same({ west, 1 }, { zonesgm:BaseZone(400, 500) })
		-- in the middle of the corridor, 700 elmos from both starts: within 350, the east spot at 300 elmos weighs a bit
		-- more than the west one at 320
		local zone, share = zonesgm:BaseZone(1000, 500)
		assert.equal(east, zone)
		assert.is_true(share > 0.5 and share < 1)
		-- no spot within the radius: the zone there
		assert.same({ west, 0 }, { zonesgm:BaseZone(100, 100) })
		assert.same({ 0, 0 }, { zonesgm:BaseZone(1000, -2000) })
	end)

	describe("anchors", function()
		-- the field of a wall with a gap of 976 elmos: one zone without anchors; a start of the map in each half
		local METALS = { { x = 400, z = 500 }, { x = 1600, z = 500 } }
		local MAP = { { 300, 500 }, { 1750, 500 } }

		it("keep apart two zones that hold one each, which would be one", function()
			assert.equal(1, #newZonesGM(wall(1, 62), METALS, nil, nil, "area", { MAP = MAP, TEAMS = {} }).ZONES)
			local TEAMS = { { 310, 500 }, { 1740, 520 } }
			local zonesgm = newZonesGM(wall(1, 62), METALS, nil, nil, "area", { MAP = MAP, TEAMS = TEAMS })
			assert.equal(2, #zonesgm.ZONES)
			assert.same({ 976 }, widths(zonesgm))
			local ANCHORS = zonesgm.ANCHORS
			assert.equal(2, #ANCHORS)
			assert.same({ zonesgm:ZoneAt(400, 500), zonesgm:ZoneAt(1600, 500) }, { ANCHORS[1].zone, ANCHORS[2].zone })
			assert.is_true(ANCHORS[1].zone ~= ANCHORS[2].zone)
			assert.equal(725, ANCHORS[1].radius)
			assert.equal(ANCHORS[2].zone, (zonesgm:BaseZone(1740, 520)))
			assert.equal(145, zonesgm.reach) -- the build distance of the commander
		end)

		it("count only where a team starts within the build distance of a commander", function()
			local TEAMS = { { 310, 500 }, { 1750, 700 } } -- 200 elmos from the second start
			local zonesgm = newZonesGM(wall(1, 62), METALS, nil, nil, "area", { MAP = MAP, TEAMS = TEAMS })
			assert.equal(1, #zonesgm.ANCHORS)
			assert.equal(1, #zonesgm.ZONES)
			assert.same({ 300, 500 }, { zonesgm.ANCHORS[1].x, zonesgm.ANCHORS[1].z })
		end)

		it("take the zone where the spots within the radius weigh most, not the one at the start", function()
			-- a start in the corridor; the other one 1100 elmos east: radius 550. A spot of the west room at 241
			-- elmos, three of the east one at about 500 weigh more; one at 1150 elmos is out
			local SPOTS = {
				{ x = 700, z = 300 },
				{ x = 1300, z = 500 },
				{ x = 1290, z = 400 },
				{ x = 1290, z = 600 },
				{ x = 1950, z = 500 },
			}
			local STARTS = { MAP = { { 800, 520 }, { 1900, 520 } }, TEAMS = { { 800, 520 } } }
			local zonesgm = newZonesGM(rooms, SPOTS, nil, nil, nil, STARTS)
			local ANCHOR = zonesgm.ANCHORS[1]
			assert.equal(4, ANCHOR.spots)
			assert.equal(zonesgm:ZoneAt(1300, 500), ANCHOR.zone)
			assert.is_true(ANCHOR.zone ~= zonesgm:ZoneAt(400, 500))
			assert.equal(ANCHOR.zone, (zonesgm:BaseZone(800, 520)))
		end)
	end)

	it("splits land and sea: two lands joined by an isthmus, a choke; two seas apart, on the coasts of both", function()
		-- land in the columns up to 39 and from 88; between them sea, but for the isthmus of the rows 28 to 35
		local function isthmus(fx, fz)
			return (fx < 40 or fx >= 88 or fz >= 28 and fz <= 35) or "sea"
		end
		local zonesgm = newZonesGM(isthmus, { { x = 1000, z = 100 } })

		local west, east = zonesgm:ZoneAt(300, 500), zonesgm:ZoneAt(1700, 500)
		local north, south = zonesgm:ZoneAt(1000, 100), zonesgm:ZoneAt(1000, 900)
		assert.same({ 2, 2, 4 }, { #zonesgm:Zones("land"), #zonesgm:Zones("sea"), #zonesgm:Zones() })
		assert.same({ "land", "land", "sea", "sea" }, {
			zonesgm:Zone(west).kind,
			zonesgm:Zone(east).kind,
			zonesgm:Zone(north).kind,
			zonesgm:Zone(south).kind,
		})
		assert.is_true(zonesgm:ZoneAt(1000, 500) == west or zonesgm:ZoneAt(1000, 500) == east)
		assert.same({ 112 }, widths(zonesgm)) -- 8 rows, measured from the sea
		assert.same({ { zone = east, choke = 1 } }, zonesgm:Neighbours(west))
		assert.same({}, zonesgm:Neighbours(north))
		local ZONES = {}
		for _, COAST in ipairs(zonesgm:Coasts(north)) do
			ZONES[#ZONES + 1] = COAST.zone
			assert.is_true(COAST.squares > 0)
		end
		table.sort(ZONES)
		assert.same({ math.min(west, east), math.max(west, east) }, ZONES)
		assert.equal(2, #zonesgm:Coasts(west))
		assert.same({ 1 }, zonesgm:Zone(north).METALS)
	end)

	describe("parameters", function()
		local REF = { steep = 14.3, area = 67.1e6 }

		it("are base on a map like the median one, and keep in their limits", function()
			local zonesgm = newZonesGM(everywhere, nil, nil, REF)
			assert.same({ 27, 4 }, { zonesgm.slopeLimit, zonesgm.minZone })

			zonesgm = newZonesGM(everywhere, nil, nil, { steep = 4 * 14.3, area = 67.1e6 / 4 })
			assert.same({ 54, 2 }, { zonesgm.slopeLimit, zonesgm.minZone })
			zonesgm = newZonesGM(everywhere, nil, nil, { steep = 2 * 14.3, area = 67.1e6 * 100 })
			assert.is_true(math.abs(zonesgm.slopeLimit - 27 * math.sqrt(2)) < 1e-9)
			assert.equal(12, zonesgm.minZone)
			zonesgm = newZonesGM(everywhere, nil, nil, { steep = 0, area = 0 })
			assert.same({ 27, 2 }, { zonesgm.slopeLimit, zonesgm.minZone })
		end)

		it("are base with exp 0, whatever the map", function()
			local zonesgm = newZonesGM(everywhere, nil, nil, { steep = 0, area = 67.1e6 * 9 })
			zonesgm.PARAMS.merge.exp, zonesgm.PARAMS.minZone.exp = 0, 0
			zonesgm:Init()
			assert.same({ 0.70, 4 }, { zonesgm.mergeRatio, zonesgm.minZone })
		end)

		it("are those of REF without a profile", function()
			local zonesgm = newZonesGM(everywhere)
			assert.same({ 14.3, 67.1e6 }, { zonesgm.PROFILE.steep, zonesgm.PROFILE.area })
			assert.same({ 27, 4 }, { zonesgm.slopeLimit, zonesgm.minZone })
		end)
	end)

	-- a strip of flat land, the rows 20 to 29; around it land of 40 degrees above and sea below
	local function strip(_, fz)
		if fz >= 20 and fz <= 29 then
			return true, 0
		end
		return fz < 20 or "sea", 40
	end

	it("measures the width of the map on the land up to 27 degrees, with the sea as an obstacle", function()
		local zonesgm = newZonesGM(strip)
		-- 10 rows: 16, 48, 80, 112, 144 elmos from the edges to the middle, the median 80
		assert.equal(80, zonesgm.PROFILE.width)
		local merge = 0.75 * math.sqrt(80 / 349)
		assert.is_true(math.abs(zonesgm.mergeRatio - math.max(0.5, merge)) < 1e-9)
	end)

	it("leaves out of the zones the land steeper than the limit, and not the sea", function()
		local zonesgm = newZonesGM(strip, nil, nil, { steep = 14.3, area = 67.1e6 })
		local flat, steep, sea = zonesgm:ZoneAt(1000, 400), zonesgm:ZoneAt(1000, 100), zonesgm:ZoneAt(1000, 800)
		assert.same({ "land", 0, "sea" }, { zonesgm:Zone(flat).kind, steep, zonesgm:Zone(sea).kind })

		zonesgm = newZonesGM(strip, nil, nil, { steep = 4 * 14.3, area = 67.1e6 }) -- the limit is 54 degrees
		steep = zonesgm:ZoneAt(1000, 100)
		assert.same({ "land", 80 }, { zonesgm:Zone(steep).kind, zonesgm.PROFILE.width })
	end)

	it("says so when it has no squares of FINE, and answers with no zone", function()
		local zonesgm, lines = newZonesGM(everywhere, nil, { METALS = {} })

		assert.same({ "global SGO ZonesGM Warning: no squares of FINE for com in MapGM: no zones" }, lines)
		assert.same({ {}, {}, 0 }, { zonesgm.ZONES, zonesgm:Chokes(), zonesgm:ZoneAt(100, 100) })
		assert.is_nil(zonesgm:Zone(1))
		assert.same({}, zonesgm:Neighbours(1))
	end)

	it("says so when the commander passes nowhere", function()
		local _, lines = newZonesGM(function()
			return false
		end)

		assert.same({ "global SGO ZonesGM Warning: no square where com passes: no zones" }, lines)
	end)

	it(
		"draws only when asked: the cells of the zones, the chokes with their width, the zones with their spots",
		function()
			local zonesgm = newZonesGM(rooms, { { x = 400, z = 500 } })
			assert.same({}, zonesgm.drawings)

			zonesgm.drawDebug = true
			zonesgm:DrawDebug()
			assert.same({ "EraseAll", 2 }, zonesgm.drawings[1])
			local COUNT, LABELS, cells = {}, {}, 0 ---@type table, table, number
			for n = 2, #zonesgm.drawings do
				local DRAWING = zonesgm.drawings[n]
				COUNT[DRAWING[1]] = (COUNT[DRAWING[1]] or 0) + 1
				if DRAWING[1] == "DrawRectangle" then
					local FROM, TO = DRAWING[2], DRAWING[3]
					assert.equal(256, TO.z - FROM.z) -- a run of a row
					cells = cells + (TO.x - FROM.x) / 256
				else
					LABELS[#LABELS + 1] = DRAWING[1] == "DrawLine" and DRAWING[5] or DRAWING[4]
				end
			end
			table.sort(LABELS)
			assert.same({ "80", "zone 1 land: 1 mex", "zone 2 land: 0 mex" }, LABELS)
			assert.equal(28, cells) -- 3 x 4 cells of each room, 2 x 2 of the corridor
			-- a run for each room on every row, and the corridor with the room of its zone
			assert.same({ DrawRectangle = 8, DrawLine = 1, DrawPoint = 2 }, COUNT)
		end
	)

	it("draws its layers apart: the cells, the chokes with the zones", function()
		local zonesgm = newZonesGM(rooms)
		zonesgm.drawDebug = true
		local function kinds()
			zonesgm.drawings = {}
			zonesgm:DrawDebug()
			local COUNT = {}
			for _, DRAWING in ipairs(zonesgm.drawings) do
				COUNT[DRAWING[1]] = (COUNT[DRAWING[1]] or 0) + 1
			end
			return COUNT
		end
		assert.same({ "cells", "chokes" }, zonesgm.DRAW_LAYER_ORDER)
		zonesgm.DRAW_LAYERS.cells = false
		assert.same({ EraseAll = 1, DrawLine = 1, DrawPoint = 2 }, kinds())
		zonesgm.DRAW_LAYERS.cells, zonesgm.DRAW_LAYERS.chokes = true, false
		assert.same({ EraseAll = 1, DrawRectangle = 8 }, kinds())
	end)
end)
