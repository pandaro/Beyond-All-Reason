---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local TEAM, ENEMY = SgoTeam.TEAM, SgoTeam.ENEMY_TEAM

describe("SGO TacticTM", function()
	local world ---@type table
	local tactictm ---@type table
	local buildingstm ---@type table the spots, and the events of the buildings
	local ids ---@type table<string, integer>
	local COMMANDER ---@type table the UNIT of the builder that asks

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function load(spots)
		world = SgoTeam.new(spots)
		ids = world.ids
		buildingstm = SgoTeam.load(world)
		tactictm = world.ai.tactictm
		COMMANDER = world.ai.armygm.UNITS.armcom
	end

	-- a building of the team on x, z, told to BuildingsTM
	local function build(unitID, name, x, z, beingBuilt, teamId)
		local unit = SgoTeam.place(world, unitID, name, 1, x, z, teamId)
		unit.beingBuilt = beingBuilt
		buildingstm:UnitCreated(SgoTeam.engineUnit(world, unitID), ids[name], teamId or TEAM)
		return unit
	end

	-- order 39: the front of the alliance, one line cut in sections, a file of TacticTM
	describe("the line", function()
		local function cellsOf()
			local CELLS, count = tactictm:LineCells()
			local OUT = {}
			for n = 1, count do
				OUT[n] = CELLS[n]
			end
			return OUT
		end

		local function finish(unitID)
			SgoTeam.finished(world, unitID)
			tactictm:lineTurn()
		end

		-- the base at 384, 384 (our start); the enemy start at 896, 640 (east and south of it); the map 1024 x 768
		-- 4, 5 and 6 free (order 53): 4 and 6 ahead of the line, 5 behind it
		before_each(function()
			load({
				{ x = 700, y = 10, z = 300 },
				{ x = 500, y = 10, z = 700 },
				{ x = 200, y = 10, z = 200 },
				{ x = 900, y = 10, z = 600 },
				{ x = 300, y = 10, z = 500 },
				{ x = 1000, y = 10, z = 300 },
			})
			world.ai.enemyam.STARTS = { [ENEMY] = world.starts[ENEMY] }
			world.ai.alliesam.TEAMS = { TEAM }
			world.ai.alliesam.STARTS = { [TEAM] = world.starts[TEAM] }
			world.env.DebugGM.BLACKBOX = true
			build(101, "armmex", 700, 300, true)
			build(102, "armmex", 500, 700, true)
			build(103, "armmex", 200, 200, true)
			SgoTeam.place(world, 104, "armllt", 1, 800, 500)
		end)

		it(
			"joins the points with none ahead within 45 degrees, from edge to edge: the cells it goes through",
			function()
				tactictm:lineTurn()
				assert.same({ cell(4, 1), cell(4, 2), cell(4, 3), cell(3, 3) }, cellsOf()) -- the tower alone, finished
				for id = 101, 104 do
					finish(id)
				end
				-- 101 and 103 are behind the tower: the line goes from the edge (1023, 54) to the tower, to 102, to
				-- the edge (466, 767); the corner of the cell 4, 3 it cuts is shorter than a step, a quarter of a cell
				assert.same({ cell(4, 1), cell(4, 2), cell(3, 3), cell(2, 3) }, cellsOf())
				local x, z = tactictm:ClosestFront(900, 100)
				assert.same({ 896, 128 }, { x, z })
				local LINES = {}
				for _, line in ipairs(world.echoes) do
					LINES[#LINES + 1] = string.find(line, " line points=", 1, true) and line or nil
				end
				-- one when the cells change: the extractor 103 came after them, behind
				assert.truthy(
					string.find(
						LINES[#LINES],
						"line points=3 on=2 cells=4 uncovered=4 enemy=896,640 known=yes",
						1,
						true
					)
				)
			end
		)

		it("is made again when an extractor dies", function()
			for id = 101, 104 do
				finish(id)
			end
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 104))
			world.units[104] = nil
			tactictm:lineTurn()
			-- 101 is on the line now: from the edge, 101, 102, the edge
			assert.same({ cell(4, 1), cell(3, 1), cell(3, 2), cell(3, 3), cell(2, 3) }, cellsOf())
		end)

		-- order 94: the turn of TacticTM looks at it, BuildingsTM no more
		it("is made again at the turn of TacticTM, before the inputs of LabsTM", function()
			SgoTeam.finished(world, 101)
			buildingstm:Update() -- the empty one of the framework
			assert.is_true(tactictm.lineDirty)
			assert.equal(0, tactictm.frontCount)
			local count ---@type integer
			world.ai.labstm.look = function()
				count = tactictm.frontCount
			end
			tactictm:Update()
			assert.is_false(tactictm.lineDirty)
			assert.is_true(count > 0)
		end)

		it("is made again before the turn by who asks for it", function()
			for id = 101, 104 do
				finish(id)
			end
			assert.is_true(tactictm:Beyond(900, 600))
			world.ai.signalsam:PushAt(TEAM, 900, 600) -- a push there: the line goes on to its spot
			assert.is_false(tactictm:Beyond(900, 600))
			world.ai.signalsam:PushAt(TEAM, nil, nil) -- the push ends: at once beyond the line again
			assert.is_true(tactictm:Beyond(900, 600))
		end)

		it("is made again for an extractor or a tower of the alliance, not of the enemy", function()
			local function dirty(name, teamId, event) -- the event of a building of the team asks for the line again
				SgoTeam.place(world, 300, name, 1, 600, 400, teamId)
				tactictm.lineDirty = false
				buildingstm[event](buildingstm, SgoTeam.engineUnit(world, 300))
				return tactictm.lineDirty
			end
			for _, name in ipairs({ "armmex", "armllt" }) do
				for _, event in ipairs({ "UnitBuilt", "UnitDead" }) do
					assert.is_true(dirty(name, TEAM, event))
					assert.is_true(dirty(name, TEAM + 1, event))
					assert.is_false(dirty(name, ENEMY, event))
				end
			end
		end)

		it("takes a commander that expands or is the static as a point only ahead of it (order 49)", function()
			for id = 101, 104 do
				finish(id)
			end
			local signalsam = world.ai.signalsam
			local function state() -- the points, and 630, 630 behind the line
				local passed = tactictm:BehindLine(630, 630)
				return { tactictm.pointCount, passed }
			end
			tactictm.FootPart = function() -- before the middle (order 75)
				return 0.4
			end
			assert.same({ 4, false }, state())
			signalsam:CommanderAt(TEAM, 640, 640) -- ahead of the line between the tower and 102: on it now
			assert.same({ 5, true }, state())
			signalsam:CommanderAt(TEAM, 384, 384) -- behind: the line does not go back
			assert.same({ 4, false }, state())
			signalsam:CommanderAt(TEAM, nil, nil) -- it helps, or dead
			assert.same({ 4, false }, state())
		end)

		it("takes a commander as a point only before the middle, p under 0.5 (order 75)", function()
			for id = 101, 104 do
				finish(id)
			end
			local signalsam, p = world.ai.signalsam, 0.49
			tactictm.FootPart = function()
				return p
			end
			local function points() -- the points with the commander ahead of the line at 640, 640
				signalsam.commanderVersion = signalsam.commanderVersion + 1
				tactictm:lineTurn()
				return tactictm.pointCount
			end
			signalsam:CommanderAt(TEAM, 640, 640)
			assert.are.equal(5, points()) -- p 0.49: a point
			p = 0.5
			assert.are.equal(4, points()) -- at the middle: not a point
			p = nil
			assert.are.equal(5, points()) -- p unknown: a point, as before
		end)

		-- order 53 (pandaro: past the line an extractor is not safe, it goes with the push)
		it("gives a builder only the spots and the geo spots behind it, any without it", function()
			for id = 101, 104 do
				finish(id)
			end
			buildingstm.GEOS, buildingstm.GEO_STATE = { { x = 900, y = 10, z = 600 } }, { 0 }
			assert.same(
				{ 5, nil },
				{ buildingstm:ClosestSpot(COMMANDER, 850, 560), buildingstm:FreeGeo(COMMANDER, 850, 560) }
			)
			local SAFE = { 4, 5 }
			assert.same({ 1, 5 }, { world.ai.placementtm:behindLine(SAFE, 2), SAFE[1] })
			local OUT = {} -- the free spots of the commander, before the line is asked: the spot ahead too
			buildingstm:Spots(COMMANDER, 850, 560, OUT)
			assert.equal(4, OUT[1])
			tactictm.BehindLine = function() end -- no line (and the whole map our area: MayWork asks the line out of it)
			tactictm.InArea = function()
				return true
			end
			assert.same(
				{ 4, 1, 900, 600 },
				{ buildingstm:ClosestSpot(COMMANDER, 850, 560), buildingstm:FreeGeo(COMMANDER, 850, 560) }
			)
			SAFE = { 4, 5 }
			assert.equal(2, world.ai.placementtm:behindLine(SAFE, 2))
		end)

		-- order 89 (pandaro: the expansion past the line again): the rules of order 74, but with the army back (order 95)
		it("gives an expander a free spot past the line with an army alive and no push, by the boldness", function()
			for id = 101, 104 do
				finish(id)
			end
			SgoTeam.place(world, 300, "armpw", TEAM, 600, 400)
			SgoTeam.finished(world, 300)
			SgoTeam.place(world, 301, "armck", TEAM, 850, 560)
			world.ai.tactictm.army = "line"
			local grid, bold = world.ai.gridgm, 0
			tactictm.FootPart = function(_, i) -- p grows across
				return grid.CELLS[i].POS.x / 1000
			end
			world.ai.controlam.BoldNow = function()
				return bold
			end
			local EXPANDER = { id = 301, UNIT = world.ai.armygm.UNITS.armck, post = "expansion" }
			local function nextMex()
				local key, x, z = world.ai.placementtm:nextMex(EXPANDER, ids.armmex)
				buildingstm:Release(key, 301)
				return { key, x, z }
			end
			assert.is_nil(world.ai.tactictm.PUSH)
			assert.is_false(tactictm:BehindLine(900, 600))
			assert.same({ -5, 300, 500 }, nextMex()) -- the boldness 0: behind the line only
			bold = 1
			assert.same({ -4, 900, 600 }, nextMex())
			world.ai.tactictm.army = "back" -- behind the line only, whatever the boldness
			assert.same({ -5, 300, 500 }, nextMex())
			world.ai.tactictm.army = "line"
			assert.same({ -4, 900, 600 }, nextMex())
		end)

		it("writes a line mexbold for a spot taken past the line, only with the black box on", function()
			for id = 101, 104 do
				finish(id)
			end
			tactictm.BoldReach = function()
				return true
			end
			local function lines() -- the lines mexbold written when the spot 4 is taken
				local count = 0
				local before = #world.echoes
				buildingstm:Release(buildingstm:TakeSpot(4, ids.armmex, 301), 301)
				for n = before + 1, #world.echoes do
					count = count + (string.find(world.echoes[n], " mexbold spot=4 ", 1, true) and 1 or 0)
				end
				return count
			end
			assert.equal(1, lines())
			assert.truthy(world.echoes[#world.echoes]:find(" bold=%d%.%d%d ahead=%-?%d+ army=line$"))
			world.env.DebugGM.BLACKBOX = false
			assert.equal(0, lines())
		end)

		it("takes the spot of a push arrived as a point only ahead of it, until the push ends", function()
			for id = 101, 104 do
				finish(id)
			end
			local signalsam = world.ai.signalsam
			local function state() -- the spot for a builder at 850, 560 (the line made again first), and the points
				local k = buildingstm:ClosestSpot(COMMANDER, 850, 560)
				return { k, tactictm.pointCount }
			end
			assert.same({ 5, 4 }, state())
			signalsam:PushAt(TEAM, 1000, 700) -- ahead: the line goes past the spot 4
			assert.same({ 4, 5 }, state())
			signalsam:PushAt(TEAM, nil, nil) -- the push ends: the line goes back
			assert.same({ 5, 4 }, state())
			signalsam:PushAt(TEAM, 384, 384) -- behind: not a point
			tactictm:lineTurn()
			assert.equal(4, tactictm.pointCount)
		end)

		it("keeps the extractor finished on the spot of a push after it ends: a point by itself", function()
			for id = 101, 104 do
				finish(id)
			end
			local signalsam = world.ai.signalsam
			assert.is_false(tactictm:BehindLine(850, 560))
			signalsam:PushAt(TEAM, 900, 600) -- arrived at the spot 4
			assert.is_true(tactictm:BehindLine(850, 560))
			build(105, "armmex", 900, 600, true)
			finish(105)
			signalsam:PushAt(TEAM, nil, nil) -- the push done
			assert.same({ true, 5 }, { tactictm:BehindLine(850, 560), tactictm.pointCount })
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 105)) -- the extractor dies: the line goes back
			world.units[105] = nil
			assert.is_false(tactictm:BehindLine(850, 560))
		end)

		it(
			"gives a push the spots past it, by their distance from the group: of the enemy too, not of an ally",
			function()
				for id = 101, 104 do
					finish(id)
				end
				local OUT = {}
				assert.same({ 2, 4, 6 }, { buildingstm:PushSpots(COMMANDER, 384, 384, 850, 560, OUT), unpack(OUT) })
				assert.same({ 2, 6, 4 }, { buildingstm:PushSpots(COMMANDER, 384, 384, 1000, 200, OUT), unpack(OUT) })
				world.spotStates[buildingstm.SPOTS[4]] = "enemy" -- the push destroys it
				world.spotStates[buildingstm.SPOTS[6]] = "ally"
				assert.same({ 1, 4 }, { buildingstm:PushSpots(COMMANDER, 384, 384, 850, 560, OUT), unpack(OUT) })
				world.spotStates[buildingstm.SPOTS[6]] = nil
				world.ai.enemyam.ThreatParts = function(_, _, i) -- an enemy tower known covers 4: still one (order 56)
					return i == world.grid:RawPosToIndex(900, 600) and 100 or 0, 0
				end
				assert.same({ 2, 4, 6 }, { buildingstm:PushSpots(COMMANDER, 384, 384, 850, 560, OUT), unpack(OUT) })
				tactictm.InLane = function(_, x)
					return x < 950
				end
				assert.same({ 1, 4 }, { buildingstm:PushSpots(COMMANDER, 384, 384, 850, 560, OUT), unpack(OUT) })
			end
		)

		it("faces the mirror of the allies through the middle of the map without enemies known", function()
			world.ai.enemyam.STARTS = {}
			tactictm:lineTurn()
			local grid = world.grid
			local enemy = { tactictm.enemyX, tactictm.enemyZ, tactictm.enemyKnown }
			assert.same({ grid.elmoMapSizeX - 384, grid.elmoMapSizeZ - 384, false }, enemy)
		end)
	end)

	-- order 43: the area and the lane of every team; the section of the line between the cuts of the areas
	-- order 83 (pandaro): the areas of order 43 suspended (AREAS_ON false); the territory is born from the buildings
	-- (ControlAM: world.lanes, world.held of SgoTeam)
	describe("the territory, with the areas off", function()
		local PINNED = SgoTeam.PINNED["tactic_line.lua"]

		local function cellsOf()
			local CELLS, count = tactictm:LineCells()
			local OUT = {}
			for n = 1, count do
				OUT[n] = CELLS[n]
			end
			return OUT
		end

		-- the world of the line: the base at 384, 384, the enemy at 896, 640; the tower at 800, 500
		before_each(function()
			SgoTeam.PINNED["tactic_line.lua"] = nil
			load({ { x = 100, y = 10, z = 100 }, { x = 600, y = 10, z = 100 }, { x = 900, y = 10, z = 600 } })
			SgoTeam.PINNED["tactic_line.lua"] = PINNED
			world.ai.enemyam.STARTS = { [ENEMY] = world.starts[ENEMY] }
			world.ai.alliesam.TEAMS = { TEAM }
			world.ai.alliesam.STARTS = { [TEAM] = world.starts[TEAM] }
			world.ai.alliesam.DEAD = {}
			world.env.DebugGM.BLACKBOX = true
			SgoTeam.place(world, 104, "armllt", 1, 800, 500)
			world.lanes, world.held = {}, {}
		end)

		it("is off in the game", function()
			assert.is_false(world.env.TacticTM.AREAS_ON)
		end)

		it("the lengths on foot are taken again when an enemy team dies (order 95)", function()
			local OTHER = ENEMY + 10
			world.ai.enemyam.STARTS = { [ENEMY] = world.starts[ENEMY], [OTHER] = { x = 896, z = 128 } }
			world.ai.controlam.groundOf = function()
				return {}
			end
			world.ai.controlam.FootFrom = function(_, PLAYERS) -- the teams alive, for the lengths
				local OUT = {}
				for team in pairs(PLAYERS.STARTS) do
					OUT[#OUT + 1] = not PLAYERS.DEAD[team] and team or nil
				end
				return OUT
			end
			tactictm:lineTurn()
			assert.same({ 2, 0 }, { #tactictm.FOOT_ENEMY, tactictm.areaDead })
			world.ai.enemyam.DEAD = { [ENEMY] = true }
			world.ai.alliesam.round = (world.ai.alliesam.round or 0) + 1 -- the line is made again
			tactictm:lineTurn()
			assert.same({ { OTHER }, 1 }, { tactictm.FOOT_ENEMY, tactictm.areaDead })
		end)

		it("has the lane and the area of the cells of the team and of its border; held for the area", function()
			world.lanes[cell(2, 1)] = 0 -- of an ally, not on our border
			world.lanes[cell(3, 1)] = 2 -- of an ally, on our border: of both
			world.held[cell(4, 1)] = false -- of our lane, the enemy closer
			tactictm:lineTurn()
			assert.is_true(tactictm:InLane(100, 100) and tactictm:InArea(100, 100))
			assert.is_false(tactictm:InLane(300, 100) or tactictm:InArea(300, 100))
			assert.is_true(tactictm:InLane(600, 100) and tactictm:InArea(600, 100))
			assert.is_true(tactictm:InLane(900, 100))
			assert.is_false(tactictm:InArea(900, 100))
			assert.is_true(tactictm:MayWork(100, 100) and tactictm:MayWork(600, 100))
			assert.is_false(tactictm:MayWork(300, 100)) -- the ally's: not ours, nor the area
			-- not held: by the line, as before (BehindLine); the tower alone is the line, 900, 100 is behind it
			assert.is_true(tactictm:BehindLine(900, 100))
			assert.is_true(tactictm:MayWork(900, 100))
			world.held[cell(4, 3)] = false
			assert.is_false(tactictm:BehindLine(1000, 700))
			assert.is_false(tactictm:MayWork(1000, 700)) -- not held, past the line
		end)

		-- order 88 (pandaro): the section goes from an extractor to an extractor. The teams at z 128, 384 and 640 on the
		-- west, the enemy on the east: across is z. The extractors at x 600, so all of them on the line
		describe("the sections", function()
			local STARTS = { [TEAM] = { x = 128, z = 128 }, [TEAM + 1] = { x = 128, z = 640 } }

			local function cuts(teams) -- the section of every team: its cuts, that every team makes from the same data
				world.ai.enemyam.STARTS = { [ENEMY] = { x = 896, z = 384 } }
				world.ai.alliesam.TEAMS = teams
				world.ai.alliesam.STARTS = STARTS
				world.ai.signalsam.commanderVersion = 0
				local OUT = {}
				for n, team in ipairs(teams) do
					tactictm.teamId, tactictm.lineDirty = team, true
					tactictm:lineTurn()
					OUT[n] = { tactictm.cutLow, tactictm.cutHigh }
				end
				return OUT
			end

			local function mexes(LIST) -- z and team of every extractor
				for n, MEX in ipairs(LIST) do
					SgoTeam.place(world, 200 + n, "armmex", 1, 600, MEX[1], MEX[2])
				end
			end

			before_each(function()
				world.units[104] = nil
			end)

			it("overlap from the last extractor of the first to the first of the second", function()
				mexes({ { 200, TEAM }, { 300, TEAM }, { 450, TEAM + 1 }, { 550, TEAM + 1 } })
				local EDGE = math.huge
				assert.same({ { -EDGE, 450 }, { 300, EDGE } }, cuts({ TEAM, TEAM + 1 }))
				tactictm.teamId, tactictm.lineDirty = TEAM, true
				assert.is_true(tactictm:BehindLine(100, 100))
				assert.same({ true, false }, { tactictm:InPart(900, 400), tactictm:InPart(900, 500) })
				assert.same({ cell(3, 1), cell(3, 2) }, cellsOf())
			end)

			it("the team in the middle with no extractor on the line has one", function()
				STARTS[TEAM + 2] = { x = 128, z = 384 }
				mexes({ { 200, TEAM }, { 300, TEAM }, { 550, TEAM + 1 } })
				local OUT = cuts({ TEAM, TEAM + 2, TEAM + 1 })
				STARTS[TEAM + 2] = nil
				assert.same({ { -math.huge, 384 }, { 300, 550 }, { 384, math.huge } }, OUT)
			end)

			it("extractors crossed: no stretch of nobody", function()
				mexes({ { 200, TEAM + 1 }, { 300, TEAM }, { 400, TEAM + 1 }, { 500, TEAM } })
				local OUT = cuts({ TEAM, TEAM + 1 })
				assert.same({ { -math.huge, 640 }, { 128, math.huge } }, OUT)
				assert.is_true(OUT[1][2] >= OUT[2][1])
			end)
		end)

		it("writes the cells of the territory and of its border in the line area a minute", function()
			world.territoryCells = { 9, 2 }
			world.frame = 1800
			tactictm:lineTurn()
			local last
			for _, line in ipairs(world.echoes) do
				last = string.find(line, " area event=minute", 1, true) and line or last
			end
			assert.truthy(last and string.find(last, "spots=3 in=0 out=0 cells=9 border=2", 1, true))
		end)
	end)

	describe("the areas", function()
		local ALLY = TEAM + 1

		local function cellsOf()
			local CELLS, count = tactictm:LineCells()
			local OUT = {}
			for n = 1, count do
				OUT[n] = CELLS[n]
			end
			return OUT
		end

		local function lastArea()
			local last
			for _, line in ipairs(world.echoes) do
				last = string.find(line, " area event=made", 1, true) and line or last
			end
			return last
		end

		-- we at 128, 128 and the ally at 128, 640 on the west, the enemy at 896, 384: the way is east, across is z. Our
		-- half is the columns 0 and 1 (no ground linked: in a straight line). One spot in the cells of z 128 and 384,
		-- two in the ones of z 640: the cut goes from 256 to 448, where the spots are half and half
		before_each(function()
			load({
				{ x = 100, y = 10, z = 100 },
				{ x = 300, y = 10, z = 400 },
				{ x = 100, y = 10, z = 600 },
				{ x = 300, y = 10, z = 700 },
			})
			world.ai.enemyam.STARTS = { [ENEMY] = { x = 896, z = 384 } }
			world.ai.alliesam.TEAMS = { TEAM, ALLY }
			world.ai.alliesam.STARTS = { [TEAM] = { x = 128, z = 128 }, [ALLY] = { x = 128, z = 640 } }
			world.ai.alliesam.DEAD = {}
			world.env.DebugGM.BLACKBOX = true
			SgoTeam.place(world, 104, "armllt", 1, 700, 200)
		end)

		it("cuts our half by cells and spots between the starts: the area, the lane, the section", function()
			tactictm:lineTurn()
			assert.truthy(string.find(lastArea(), "area event=made cells=4 spots=2 cuts=edge,448 teams=2", 1, true))
			assert.is_true(tactictm:InArea(300, 400))
			assert.is_false(tactictm:InArea(100, 600)) -- the ally's
			assert.is_false(tactictm:InArea(900, 100)) -- the enemy half
			assert.is_true(tactictm:InLane(900, 100)) -- the lane goes from edge to edge
			assert.is_false(tactictm:InLane(900, 600))
			-- the line is the tower, across from edge to edge at x 700: our section is the cells of z under 448
			assert.same({ cell(3, 1), cell(3, 2) }, cellsOf())
		end)

		-- order 57-bis: AREA of buildings_tm.lua (a list of work) wrote over the area: the cells of low numbers went
		it("keeps its area when cells open (addArea): the cell of our start, the first, stays", function()
			tactictm:lineTurn()
			local BEFORE = {}
			for i in pairs(tactictm.AREA) do
				BEFORE[i] = true
			end
			buildingstm:addArea(cell(1, 1), 2, 0)
			assert.same(BEFORE, tactictm.AREA)
			assert.is_true(tactictm:InArea(100, 100))
		end)

		it("works in its lane, in its area or behind the line", function()
			tactictm:lineTurn()
			assert.is_true(tactictm:MayWork(300, 100))
			assert.is_true(tactictm:MayWork(600, 100)) -- past the middle, behind the line
			assert.is_false(tactictm:MayWork(800, 100)) -- past the line
			assert.is_false(tactictm:MayWork(100, 700)) -- the lane of the ally
		end)

		it("takes an extractor past the line by the boldness (order 74)", function()
			tactictm:lineTurn()
			local grid, bold = world.ai.gridgm, 0
			tactictm.FootPart = function(_, i) -- p grows across
				return grid.CELLS[i].POS.x / 1000
			end
			world.ai.controlam.BoldNow = function()
				return bold
			end
			local lineX, lineZ = tactictm:ClosestFront(800, 100)
			local pLine = tactictm:FootPart(grid:RawPosToIndex(lineX, lineZ))
			local need = (tactictm:FootPart(grid:RawPosToIndex(800, 100)) - pLine) / (1 - pLine)
			assert.is_true(need > 0)
			assert.is_false(tactictm:MexMayWork(800, 100)) -- boldness 0: as before
			bold = need - 0.01
			assert.is_false(tactictm:MexMayWork(800, 100))
			bold = need
			assert.is_true(tactictm:MexMayWork(800, 100))
			assert.is_true(tactictm:MayWork(300, 100) and tactictm:MexMayWork(300, 100))
			bold = 1
			assert.is_false(tactictm:MexMayWork(100, 700)) -- the lane of the ally, never
		end)

		it("takes no extractor past the line with the army back, by the boldness nor in its area (order 95)", function()
			tactictm:lineTurn()
			local reach, area = true, false
			tactictm.BoldReach = function()
				return reach
			end
			tactictm.InArea = function()
				return area
			end
			for _ = 1, 2 do
				for army, past in pairs({ line = true, push = true, back = false }) do
					tactictm.army = army
					assert.equal(past, tactictm:MexMayWork(800, 100))
					assert.is_true(tactictm:MexMayWork(300, 100)) -- behind the line
				end
				reach, area = false, true
			end
			tactictm.army = "back"
			assert.is_true(tactictm:MayWork(800, 100)) -- the other jobs as before
			tactictm.BehindLine = function() end -- no line: everywhere
			assert.is_true(tactictm:MexMayWork(800, 100))
		end)

		it(
			"is made again when a team of the alliance dies: alone, all our half (the cell of 384, 640 is as far from the enemy: not ours) and all the map",
			function()
				tactictm:lineTurn()
				world.ai.alliesam.DEAD[ALLY] = true
				world.ai.alliesam.round = 2
				tactictm:lineTurn()
				assert.truthy(
					string.find(lastArea(), "area event=made cells=5 spots=3 cuts=edge,edge teams=1", 1, true)
				)
				assert.is_true(tactictm:InArea(100, 600))
				assert.is_true(tactictm:InLane(900, 600))
				-- the way is from our start now: the line turns, and it is all ours
				assert.same({ cell(3, 1), cell(3, 2), cell(3, 3), cell(2, 3) }, cellsOf())
			end
		)

		it("draws the border of its lane across the map, once (order 43, DebugGM.LINES.front)", function()
			local LINES = {}
			local Spring = world.env.Spring
			Spring.MarkerAddLine = function(ax, _, az, bx, _, bz)
				LINES[#LINES + 1] =
					{ math.floor(ax + 0.5), math.floor(az + 0.5), math.floor(bx + 0.5), math.floor(bz + 0.5) }
			end
			Spring.MarkerAddPoint, Spring.MarkerErasePosition = function() end, function() end
			world.env.DebugGM.LINES.front = true
			tactictm:lineTurn()
			local lanes = {}
			for _, LINE in ipairs(LINES) do
				lanes[#lanes + 1] = LINE[2] == 448 and LINE[4] == 448 and LINE or nil
			end
			assert.same({ { 1, 448, 1023, 448 } }, lanes) -- across is z: the cut at 448, from edge to edge
		end)

		it("is not made again at another round with the same teams", function()
			tactictm:lineTurn()
			local count = #world.echoes
			world.ai.alliesam.round = 2
			tactictm:lineTurn()
			for n = count + 1, #world.echoes do
				assert.falsy(string.find(world.echoes[n], " area event=made", 1, true))
			end
		end)
	end)
end)
