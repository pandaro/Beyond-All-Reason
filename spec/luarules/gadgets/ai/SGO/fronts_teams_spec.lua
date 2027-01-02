---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- fronts_teams.lua (order 156, pandaro): which front each team of the alliance has. The fronts of the maps are the ones that
-- FrontsAM counted in games played, the starts the ones of those games, in squares of 8 elmos
local SgoFronts = VFS.Include("spec/support/sgo_fronts.lua")

local LAND, SEA = "land", "sea"
local MAPS = {
	isthmus = {
		{ LAND, 1271, 76, 6106, 6113 },
		{ SEA, 556, 6, 3401, 3891 },
		{ SEA, 560, 6, 8848, 8364 },
	},
	jungle = { { LAND, 579, 43, 5270, 1661 }, { LAND, 584, 43, 5792, 6375 }, { SEA, 443, 9, 5534, 4047 } },
	ascendancy = { { LAND, 227, 10, 6471, 1225 }, { LAND, 1805, 97, 6157, 7210 }, { SEA, 95, 2, 5938, 11396 } },
	glacial = { { LAND, 730, 70, 7167, 2243 }, { SEA, 648, 48, 7167, 5316 } },
}
local ISTHMUS = {
	{ 575, 925 },
	{ 600, 1387 },
	{ 91, 912 },
	{ 537, 1235 },
	{ 112, 1300 },
	{ 320, 1000 },
	{ 625, 1062 },
	{ 275, 1469 },
}
local ASCENDANCY = {
	{ 183, 1033 },
	{ 271, 965 },
	{ 249, 748 },
	{ 148, 859 },
	{ 98, 569 },
	{ 288, 1387 },
	{ 71, 1256 },
	{ 275, 426 },
}

describe("SGO FrontsAM, the front of each team", function()
	local fronts, world ---@type table, table

	local function load(FRONTS, STARTS)
		world = SgoFronts.new({ ".a...b." })
		fronts = world.ally.frontsam
		fronts.FRONTS = {}
		for n, FRONT in ipairs(FRONTS) do
			fronts.FRONTS[n] = { kind = FRONT[1], cells = FRONT[2], metals = FRONT[3], x = FRONT[4], z = FRONT[5] }
		end
		world.ally.alliesam.TEAMS = {}
		for team in ipairs(STARTS) do
			world.ally.alliesam.TEAMS[team] = team
		end
		world.ally.alliesam.Start = function(_, team)
			if STARTS[team] then
				return STARTS[team][1] * 8, STARTS[team][2] * 8
			end
		end
	end

	local function goes(count) -- the front of every team, in order; and how many on each front, its seats
		local OF, SEATS, THERE = {}, {}, {}
		for team = 1, count do
			OF[team] = fronts:OfTeam(team)
		end
		for front, FRONT in ipairs(fronts.FRONTS) do
			SEATS[front], THERE[front] = FRONT.seats, 0
		end
		for _, front in ipairs(OF) do
			THERE[front] = THERE[front] + 1
		end
		assert.same(SEATS, THERE)
		return table.concat(OF, " "), table.concat(SEATS, " ")
	end

	for name, CASE in pairs({
		["Supreme Isthmus, 8"] = { MAPS.isthmus, ISTHMUS, "1 3 2 1 1 1 1 1", "6 1 1" },
		["The Rock Jungle, 3"] = { MAPS.jungle, { { 306, 819 }, { 318, 138 }, { 191, 602 } }, "2 1 3", "1 1 1" },
		["Ascendancy, 8"] = { MAPS.ascendancy, ASCENDANCY, "2 2 2 2 2 2 2 1", "1 7 0" },
		["Ascendancy, 3"] = { MAPS.ascendancy, { { 148, 859 }, { 271, 965 }, { 249, 748 } }, "2 2 2", "0 3 0" },
		["Glacial Gap, 3"] = { MAPS.glacial, { { 1745, 270 }, { 1578, 308 }, { 1624, 500 } }, "1 1 2", "2 1" },
	}) do
		it("on the real fronts: " .. name, function()
			load(CASE[1], CASE[2])
			local OF, SEATS = goes(#CASE[2])
			assert.same({ CASE[3], CASE[4] }, { OF, SEATS })
		end)
	end

	describe("a team with no lab that gets to its front", function()
		local JUNGLE = { { 306, 819 }, { 318, 138 }, { 191, 602 } } -- south, north, sea

		before_each(function()
			load(MAPS.jungle, JUNGLE)
			goes(3)
			world.env.DebugGM.BLACKBOX, world.echoes = true, {}
		end)

		local function fronted()
			return { fronts:OfTeam(1), fronts:OfTeam(2), fronts:OfTeam(3) }
		end

		it("takes the closest where one does, and its seat stays empty if nobody gets there", function()
			fronts:TeamReaches(1, { true, true })
			fronts:TeamReaches(2, { true, true })
			assert.same({ 2, 1, 3 }, fronted())
			assert.equal(0, fronts.frontVersion)
			fronts:TeamReaches(3, { true, true })
			assert.same({ 2, 1, 2 }, fronted())
			assert.equal(1, fronts.frontVersion)
			assert.same({ "[SGO bb] 0 3 frontmove from=3 to=2 why=reach vote=0.33" }, world.echoes)
			fronts:TeamReaches(3, { true, true })
			assert.equal(1, fronts.frontVersion) -- nothing new, nothing dealt
		end)

		it("leaves its seat to the first by vote that gets there, whoever tells first", function()
			fronts:TeamReaches(3, { true, true })
			fronts:TeamReaches(2, { true, true, true })
			assert.same({ 2, 3, 2 }, fronted()) -- not known yet of the first one
			fronts:TeamReaches(1, { true, true, true }) -- closer to the sea than the second
			assert.same({ 3, 1, 2 }, fronted())
			assert.equal("[SGO bb] 0 2 frontmove from=3 to=1 why=back vote=0.47", world.echoes[#world.echoes - 1])
			assert.equal("[SGO bb] 0 1 frontmove from=2 to=3 why=seat vote=0.35", world.echoes[#world.echoes])
		end)

		it("leaves its seat to nobody that has ordered its lab already", function()
			fronts:TeamReaches(1, { true, true, true })
			fronts:TeamReaches(2, { true, true, true })
			fronts:Settles(1)
			fronts:TeamReaches(3, { true, true })
			assert.same({ 2, 3, 2 }, fronted()) -- the second by vote
			fronts:Settles(2)
			fronts:TeamReaches(3, { true, true, true })
			assert.same({ 2, 3, 1 }, fronted()) -- what is settled stays: the seat left is the one of the north
		end)

		it("that has ordered its lab takes the seat of nobody else", function()
			local FRONTS = { { LAND, 200, 0, 5000, 5000 }, { SEA, 100, 0, 5000, 0 }, { LAND, 1, 0, 5000, 9000 } }
			load(FRONTS, { { 625, 500 }, { 625, 875 }, { 625, 62 } })
			assert.same({ 1, 1, 2 }, fronted())
			fronts:TeamReaches(3, { true })
			fronts:Settles(3)
			assert.same({ 1, 1, 1 }, fronted())
			fronts:TeamReaches(1, { true, true, true }) -- the first by vote for the sea, and not the last for the land
			fronts:TeamReaches(2, { true, true, true })
			assert.same({ 2, 1, 1 }, fronted())
		end)

		it("stays where it is if none of its labs gets anywhere, and so does a player that tells nothing", function()
			fronts:TeamReaches(3, {})
			assert.same({ 2, 1, 3 }, fronted())
			assert.same({}, world.echoes)
		end)
	end)

	it("is reached by who goes to its line, or, of the ones that only swim, has it within range", function()
		world = SgoFronts.new({
			"...........",
			"...........",
			".a...^...b.", -- the vehicles do not pass
			"~~~~~~~~~~~",
			"...........",
			"...........",
			"~~~~~~~~~~~", -- another water
		})
		fronts = world.ally.frontsam
		fronts:OfTeam(1)
		local function arrives(front, mtype, X, Z, range)
			return fronts:Arrives(front, mtype, (X - 0.5) * 256, (Z + 0.5) * 256, range or 300)
		end
		assert.same({ "land", "sea", "sea" }, { fronts.FRONTS[1].kind, fronts.FRONTS[2].kind, fronts.FRONTS[3].kind })
		assert.same({ true, true }, { arrives(1, "bot", 2, 2), arrives(1, "veh", 2, 2) }) -- by the first rows
		assert.same({ false, false }, { arrives(1, "bot", 2, 4), arrives(2, "bot", 2, 2) }) -- cut off; the sea
		assert.same({ true, false }, { arrives(2, "shp", 2, 3), arrives(3, "shp", 2, 3) })
		assert.same({ true, false }, { arrives(1, "shp", 2, 3, 600), arrives(1, "shp", 2, 3, 100) })
		assert.is_false(arrives(2, "shp", 2, 2)) -- a ship from the land
		local DRY, WET = { 1000, 640 }, { 1000, 896 } -- the shallows of a sea, as on Supreme Isthmus: most of the points
		for count, ANSWER in pairs({ [1] = { false, true }, [2] = { true, false } }) do
			local LINE = {}
			for n = 1, 3 do
				local POINT = n <= count and DRY or WET
				LINE[2 * n - 1], LINE[2 * n] = POINT[1], POINT[2]
			end
			fronts.FRONTS[2].LINE, fronts.FRONTS[2].ARRIVES = LINE, nil
			world.env.Game.squareSize = 256 -- every point looked at for a ship
			assert.same(ANSWER, { arrives(2, "bot", 2, 2), arrives(2, "shp", 2, 3, 0) })
		end
	end)

	it("is worth the mean of its part of the ground and of the spots; with no spot, of the ground alone", function()
		load({ { LAND, 300, 10, 0, 0 }, { SEA, 100, 30, 0, 4096 } }, { { 0, 0 } })
		fronts:OfTeam(1)
		assert.same({ 0.5, 0.5 }, { fronts.FRONTS[1].value, fronts.FRONTS[2].value })
		load({ { LAND, 300, 0, 0, 0 }, { SEA, 100, 0, 0, 4096 } }, { { 0, 0 } })
		fronts:OfTeam(1)
		assert.same({ 0.75, 0.25 }, { fronts.FRONTS[1].value, fronts.FRONTS[2].value })
	end)

	it("counts a player whose start comes to be known later, and has none for one that is not", function()
		local STARTS = { { 0, 0 } }
		load({ { LAND, 100, 1, 0, 0 }, { LAND, 100, 1, 0, 4096 } }, STARTS)
		assert.same({ 1 }, { fronts:OfTeam(1), fronts:OfTeam(2) })
		STARTS[2], world.ally.alliesam.TEAMS[2] = { 0, 10 }, 2
		assert.same({ 2, 1 }, { fronts:OfTeam(2), fronts:OfTeam(1) })
	end)

	it("writes for every front what it is worth, its seats and who goes there, once", function()
		load(MAPS.jungle, { { 306, 819 }, { 318, 138 }, { 191, 602 } })
		world.env.DebugGM.BLACKBOX, world.echoes = true, {}
		fronts:OfTeam(3)
		fronts:OfTeam(1)
		assert.same({
			"[SGO bb] 0 3 frontseat front=1 fronts=3 kind=land value=0.41 seats=1 teams=2:0.47",
			"[SGO bb] 0 3 frontseat front=2 fronts=3 kind=land value=0.41 seats=1 teams=1:0.41",
			"[SGO bb] 0 3 frontseat front=3 fronts=3 kind=sea value=0.19 seats=1 teams=3:0.37",
		}, world.echoes)
	end)
end)
