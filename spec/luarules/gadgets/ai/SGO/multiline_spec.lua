---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- a line for each front, and the roads of the vote of the targets (order 155, pandaro): tactic_line.lua, tactic_roads.lua and
-- voteCells of tactic_target.lua, on the real FrontsAM. The maps are drawn, see sgo_fronts.lua
local SgoFronts = VFS.Include("spec/support/sgo_fronts.lua")

-- two lands and the sea between them; a base of each, the one in the middle on an island
local TWO_LANDS = {
	"...........",
	".a.......b.",
	"...........",
	"~~~~~~~~~~~",
	"a~~~~~~~~~b",
	"~~~~~~~~~~~",
	"...........",
	".a.......b.",
	"...........",
}
local OPEN = { "...........", ".a.......b.", "..........." }
-- two roads from a base to the other, with the sea between them
local RING = {
	"...............",
	"..~~~~~~~~~~~..",
	"..~~~~~~~~~~~..",
	".a~~~~~~~~~~~b.",
	"..~~~~~~~~~~~..",
	"..~~~~~~~~~~~..",
	"...............",
}

describe("SGO, a line for each front", function()
	local world, ally, frontsam, TEAMS ---@type table, table, table, table[]
	local BUILDINGS ---@type table<integer, table[]> team -> the cards of its extractors and towers

	local function at(X, Z) -- the centre of the cell
		return (X - 0.5) * 256, (Z - 0.5) * 256
	end

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function point(team, X, Z, category) -- an extractor of the team at the centre of the cell, finished, or a tower
		local x, z = at(X, Z)
		local UNIT = { category = category or "mex", RANGE = { G = 400 }, maxRange = 400, isImmobile = true }
		BUILDINGS[team] = BUILDINGS[team] or {}
		table.insert(BUILDINGS[team], { id = 100 * X + Z, x = x, z = z, finished = true, UNIT = UNIT })
		for _, tactictm in ipairs(TEAMS) do
			tactictm.lineDirty = true
		end
	end

	local function load(ROWS)
		world = SgoFronts.new(ROWS)
		ally, frontsam, BUILDINGS, TEAMS = world.ally, world.ally.frontsam, {}, {}
		ally.alliesam.round = 1
		ally.alliesam.CellDefence = function()
			return 1
		end
		ally.alliesam.List = function(_, team, category)
			local LIST = {}
			for _, CARD in ipairs(BUILDINGS[team] or {}) do
				LIST[#LIST + 1] = CARD.UNIT.category == category and CARD or nil
			end
			return LIST
		end
		ally.signalsam =
			{ FALLEN = {}, COMMANDER_X = {}, COMMANDER_Z = {}, PUSH_X = {}, PUSH_Z = {}, commanderVersion = 1 }
		ally.controlam.BoldNow = function()
			return 0
		end
		ally.buildingstm = { SPOTS = {} }
		local env = world.env
		env.TacticTM = env.class(env.Module)
		for _, name in ipairs({ "tactic_line", "tactic_target", "tactic_roads" }) do
			env.VFS.Include("luarules/gadgets/ai/SGO/" .. name .. ".lua")
		end
		for team in ipairs(ally.alliesam.TEAMS) do
			local tactictm = env.TacticTM()
			tactictm.ai, tactictm.teamId, tactictm.comWeight = ally, team, function()
				return 0
			end
			tactictm.DrawDebug = function() end
			tactictm:initLine()
			tactictm:initTargets()
			tactictm:initRoads()
			TEAMS[team] = tactictm
		end
	end

	local function rows(tactictm) -- the cells of its section by their row: "1 1 2"
		local CELLS, count = tactictm:LineCells()
		local ROWS, SEEN = {}, {}
		for n = 1, count do
			local _, Z = world.grid:IndexToGrid(CELLS[n])
			if not SEEN[Z] then
				SEEN[Z], ROWS[#ROWS + 1] = true, Z
			end
		end
		table.sort(ROWS)
		return table.concat(ROWS, " ")
	end

	describe("the front of a team", function()
		it("is one each here, the closest to its start; of the sea for the one in the middle", function()
			load(TWO_LANDS)
			assert.same({ 1, 3, 2 }, { frontsam:OfTeam(1), frontsam:OfTeam(2), frontsam:OfTeam(3) })
			assert.equal("sea", frontsam.FRONTS[frontsam:OfTeam(2)].kind)
			assert.equal(0, #world.echoes) -- with the black box off too, and then no line
		end)

		it("is none with one front, and with the constant off, when they are not even counted", function()
			load(OPEN)
			assert.is_nil(frontsam:OfTeam(1))
			load(TWO_LANDS)
			frontsam.MULTILINE = false
			assert.is_nil(frontsam:OfTeam(1))
			assert.is_nil(frontsam.FRONTS)
		end)
	end)

	describe("the line", function()
		it("with one front is the one for the map, and no other is made", function()
			load(OPEN)
			point(1, 4, 2)
			assert.equal("1 2 3", rows(TEAMS[1]))
			assert.is_nil(TEAMS[1].front)
			assert.is_nil(next(TEAMS[1].FRONT_LINES))
		end)

		it(
			"of the team at the north is at the north, of the one at the south at the south, reached by a bot",
			function()
				load(TWO_LANDS)
				point(1, 4, 2)
				point(3, 6, 8)
				assert.same({ "1 2 3", "", "7 8 9" }, { rows(TEAMS[1]), rows(TEAMS[2]), rows(TEAMS[3]) })
				local XS, ZS, count = TEAMS[1]:Line()
				local home = ally.mapgm:ComponentAt("bot", at(2, 2))
				for n = 1, count do
					assert.equal(home, ally.mapgm:ComponentAt("bot", XS[n], ZS[n]))
				end
				-- the same place across, behind the line of one front and ahead of the one of the other
				local x = at(5, 1)
				assert.same({ false, true }, { TEAMS[1]:BehindLine(x, 384), TEAMS[1]:BehindLine(x, 8 * 256 - 128) })
				assert.same({ false, true }, { TEAMS[3]:BehindLine(x, 384), TEAMS[3]:BehindLine(x, 8 * 256 - 128) })
			end
		)

		it("is neither moved nor hidden by a point of another front; off, it is", function()
			load(TWO_LANDS)
			point(1, 4, 2)
			local before = { TEAMS[1]:Ahead(at(5, 2)) }
			point(2, 9, 4) -- in the sea, ahead of it within 45 degrees
			assert.same(before, { TEAMS[1]:Ahead(at(5, 2)) })
			assert.is_true(TEAMS[1].ON_LINE[402])
			assert.equal("4 5 6", rows(TEAMS[2]))
			load(TWO_LANDS)
			frontsam.MULTILINE = false
			point(1, 4, 2)
			point(2, 9, 4)
			TEAMS[1]:lineTurn()
			assert.is_nil(TEAMS[1].ON_LINE[402])
			assert.is_true(TEAMS[1]:BehindLine(at(5, 2)))
		end)

		it("is none on a front with no point, that stays counted: its places go by the line of every point", function()
			load(TWO_LANDS)
			point(1, 4, 2)
			local _, _, count = TEAMS[2]:Line()
			assert.same({ 0, 3 }, { count, #frontsam.FRONTS })
			TEAMS[1]:lineTurn()
			assert.equal(0, TEAMS[1].FRONT_LINES[3].count)
			assert.same({ true, false }, { TEAMS[2]:BehindLine(at(3, 5)), TEAMS[2]:BehindLine(at(6, 5)) })
		end)

		it("takes the place won by our push on the front where it is", function()
			load(TWO_LANDS)
			point(1, 4, 2)
			point(3, 4, 8)
			ally.signalsam.PUSH_X[1], ally.signalsam.PUSH_Z[1] = at(8, 8)
			local x, z = at(4, 2)
			assert.same({ x, z }, { unpack({ TEAMS[1]:ClosestFront(at(8, 2)) }, 1, 2) })
			assert.equal(0, TEAMS[1].homeCount)
			assert.is_true(TEAMS[1]:BehindLine(at(6, 8)))
			assert.is_false(TEAMS[3]:BehindLine(at(6, 8))) -- of the ally only
		end)

		it("has the sections of the teams of its front alone; of a front with no team as with one line", function()
			load(TWO_LANDS)
			point(1, 4, 2)
			point(2, 4, 5)
			point(3, 4, 8)
			TEAMS[1]:lineTurn()
			local function owners(X, Z)
				local LIST, x, z = {}, at(X, Z)
				for team = 1, 3 do
					LIST[team] = TEAMS[1]:InPartOf(team, x, z)
				end
				return LIST
			end
			assert.same({ true, false, false }, owners(2, 2))
			assert.same({ false, true, false }, owners(2, 5))
			assert.same({ false, false, true }, owners(2, 8))
			assert.same({ true, false }, { TEAMS[1]:InPart(at(2, 2)), TEAMS[1]:InPart(at(2, 8)) })
			assert.same({ true, false }, { TEAMS[1]:OnFront(at(2, 2)), TEAMS[1]:OnFront(at(2, 8)) })
			ally.alliesam.DEAD[2] = true
			TEAMS[1].lineDirty = true
			TEAMS[1]:lineTurn()
			assert.same({ true, false, true }, owners(2, 5))
		end)

		it("is split between two teams of the same front", function()
			load({ "...........", ".a.......b.", ".a.......b.", "...........", "~~~~~~~~~~~" })
			assert.same({ 1, 1 }, { frontsam:OfTeam(1), frontsam:OfTeam(2) })
			point(1, 4, 1)
			point(2, 4, 4)
			assert.same({ "1 2 3", "2 3 4" }, { rows(TEAMS[1]), rows(TEAMS[2]) })
		end)

		it("follows the team to another front, and the one that it leaves is as if it had never been there", function()
			load(TWO_LANDS)
			point(1, 4, 2)
			point(2, 4, 5)
			point(3, 4, 8)
			for _, tactictm in ipairs(TEAMS) do
				tactictm:lineTurn()
			end
			assert.same({ "1 2 3", "4 5 6" }, { rows(TEAMS[1]), rows(TEAMS[2]) })
			frontsam:TeamReaches(2, { true }) -- no lab of the one of the sea gets to the sea
			assert.equal(1, frontsam:OfTeam(2))
			local LINES = {}
			for team, tactictm in ipairs(TEAMS) do
				LINES[team] = rows(tactictm)
			end
			assert.same({ "1 2 3", "2 3", "7 8 9" }, LINES) -- the one of the first, from its extractor on
			local L = TEAMS[2].FRONT_LINES[3]
			assert.are_not.equal(TEAMS[2].LINE_X, L.X)
			assert.equal(TEAMS[2].LINE_X, TEAMS[2].FRONT_LINES[1].X)
			local x, z = at(4, 5)
			assert.same({ x, z }, { L.X[2], L.Z[2] })
		end)

		it("is written for its team when it changes, and by one team where no team is", function()
			load(TWO_LANDS)
			world.env.DebugGM.BLACKBOX = true
			ally.alliesam.DEAD[2] = true
			point(1, 4, 2)
			point(1, 4, 5)
			for _, team in ipairs({ 1, 3, 1 }) do
				TEAMS[team]:lineTurn()
			end
			local OUT = {}
			for _, line in ipairs(world.echoes) do
				OUT[#OUT + 1] = line:match("^%[SGO bb%] 0 (%d linefront .*)$")
			end
			assert.same({
				"1 linefront front=3 fronts=3 kind=sea points=1 on=1 cells=3 own=no",
				"1 linefront front=1 fronts=3 kind=land points=1 on=1 cells=3 own=yes",
			}, OUT)
		end)
	end)

	describe("near, in the vote of the targets", function()
		local tactictm, searches ---@type table, integer

		local function army(X, Z)
			local x, z = at(X, Z)
			local function member(mtype, metalCost)
				return {
					UNIT = { mtype = mtype, metalCost = metalCost },
					Position = function()
						return x, z
					end,
				}
			end
			return { x = x, z = z, count = 3, MEMBERS = { member("shp", 50), member("bot", 100), member("air", 900) } }
		end

		local function target(X, Z)
			local x, z = at(X, Z)
			local T =
				{ i = cell(X, Z), x = x, z = z, goalD = 0, lineD = 0, homeD = 0, fire = 0, armed = 0, unarmed = 0 }
			T.traffic, T.nano, T.holds, T.open, T.ITEMS = 0, 0, 0, true, {}
			return T
		end

		local function vote(LINE, ...)
			local LIST = { ... }
			tactictm:voteCells(LIST, #LIST, LINE)
			return LIST
		end

		before_each(function()
			load(RING)
			assert.equal(3, frontsam:OfTeam(1))
			frontsam.TEAM_FRONT[1] = 1 -- the road at the north, not the sea
			tactictm, searches = TEAMS[1], 0
			ally.mapgm.CLASSES.air = { mtype = "air", everywhere = true }
			tactictm.enemyX, tactictm.enemyZ = at(14, 4)
			point(1, 5, 1)
			tactictm:lineTurn()
			local FromParts = ally.pathgm.FromParts
			ally.pathgm.FromParts = function(...)
				searches = searches + 1
				return FromParts(...)
			end
		end)

		it("goes by the road of the army: across the sea it is farther than as far on its front", function()
			local LIST = vote(army(5, 1), target(11, 1), target(5, 7))
			assert.equal(LIST[1].armyD, LIST[2].armyD)
			assert.near(6 * 256, LIST[1].nearD, 1)
			assert.is_true(LIST[2].nearD > 1.5 * LIST[1].nearD)
			for _, name in ipairs({ "near", "line" }) do
				assert.is_true(LIST[1].ITEMS[name] > LIST[2].ITEMS[name], name)
			end
			assert.near(6 * 256, LIST[1].fromLine, 1) -- from the cells of our section
			assert.near(LIST[2].fromHome, tactictm:RoadFrom("home", at(5, 7)), 1e-3)
			assert.is_true(LIST[1].fromHome > 9 * 256)
			assert.equal(LIST[1].ITEMS.half, LIST[2].ITEMS.half) -- straight
		end)

		it("the choke, the breach and the extractor to cover by the same road", function()
			local T = target(5, 7)
			T.choke, T.chokeX, T.chokeZ, T.breach = true, T.x, T.z, true
			ally.buildingstm.SPOTS[1] = { x = T.x, z = T.z }
			tactictm.OPEN_SPOTS, tactictm.openSpots, tactictm.CELL_TARGETS[T.i] = { 1 }, 1, T
			vote(army(5, 1), T)
			assert.same({ T.nearD, T.nearD }, { T.chokeD, T.coverD })
			assert.same({ T.ITEMS.near, T.ITEMS.near }, { T.ITEMS.choke, T.ITEMS.breach })
		end)

		it("is 0 where the army does not get", function()
			local LIST = vote(army(5, 1), target(7, 4))
			assert.same({ math.huge, 0, 0 }, { LIST[1].nearD, LIST[1].ITEMS.near, LIST[1].ITEMS.home })
		end)

		it("searches again only the roads from what has moved", function()
			vote(army(5, 1), target(11, 1))
			assert.equal(3, searches)
			vote(army(5, 1), target(11, 1))
			assert.equal(3, searches)
			vote(army(6, 1), target(11, 1))
			assert.equal(4, searches)
			point(1, 7, 1)
			tactictm:lineTurn()
			vote(army(6, 1), target(11, 1))
			assert.equal(5, searches)
		end)

		it("straight with one front or with the constant off, and no search", function()
			frontsam.MULTILINE, frontsam.TEAM_FRONT = false, {}
			tactictm.lineDirty = true
			tactictm:lineTurn()
			local LIST = vote(army(5, 1), target(11, 1), target(5, 7))
			assert.same({ LIST[1].armyD, LIST[1].ITEMS.near }, { LIST[2].nearD, LIST[2].ITEMS.near })
			assert.equal(0, searches)
		end)
	end)
end)
