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
				-- one when the cells change: the extractor 103 came after them, behind; the tower reaches the centre of 3 of the 4
				assert.truthy(
					string.find(
						LINES[#LINES],
						"line points=3 on=2 cells=4 uncovered=1 enemy=896,640 known=yes",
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
			tactictm:lineTurn()
			local changes = tactictm.lineChanges
			buildingstm:UnitDead(SgoTeam.engineUnit(world, 104))
			world.units[104] = nil
			tactictm:lineTurn()
			-- 101 is on the line now: from the edge, 101, 102, the edge
			assert.same({ cell(4, 1), cell(3, 1), cell(3, 2), cell(3, 3), cell(2, 3) }, cellsOf())
			assert.equal(changes + 1, tactictm.lineChanges)
			tactictm.lineDirty = true -- made again, the same
			tactictm:lineTurn()
			assert.equal(changes + 1, tactictm.lineChanges)
		end)

		-- order 138, 2 (pandaro)
		describe("a point destroyed", function()
			local theirs, asked ---@type number, table
			local BEFORE ---@type integer[]

			-- the building dies: with this health and progress, told to the teams
			local function falls(unitID, health, progress, TEAMS)
				world.units[unitID].health, world.units[unitID].progress = health or -5, progress
				for _, TACTIC in ipairs(TEAMS or { tactictm }) do
					TACTIC:LineEvent(SgoTeam.engineUnit(world, unitID))
				end
				world.units[unitID] = nil
			end

			local function turn()
				world.frame = world.frame + 57
				tactictm:lineTurn()
				return cellsOf()
			end

			local function lines(text)
				local count = 0
				for _, line in ipairs(world.echoes) do
					count = count + (line:find(" pointfall " .. text) and 1 or 0)
				end
				return count
			end

			before_each(function()
				for id = 101, 104 do
					finish(id)
				end
				theirs, asked = 0, {}
				world.ai.controlam.LocalRatio = function(_, x, z, team, force, ahead)
					asked = { x, z, team, force, ahead }
					return theirs > 0 and 1000 / theirs or math.huge, 1000, theirs
				end
				tactictm.holdAt = function()
					return 0.5, 0.5, 0.5
				end
				BEFORE = cellsOf()
			end)

			it("stays on the line as long as the army holds there; under it, it is out for good", function()
				theirs = 1900
				falls(104)
				assert.same(BEFORE, turn())
				assert.same(BEFORE, turn())
				assert.same({ 800, 500, TEAM, 0, 0 }, asked) -- no army
				local text = "event=hold why=holds kind=tower x=800 z=500 frames=57 ours=1000 theirs=1900 ratio=0.53"
				assert.equal(1, lines(text .. " holdRatio=0.50 secs=0.0$"))
				theirs = 2100
				local AFTER = turn()
				assert.same({ cell(4, 1), cell(3, 1), cell(3, 2), cell(3, 3), cell(2, 3) }, AFTER)
				assert.equal(1, lines("event=out why=lost kind=tower .* frames=171 .* theirs=2100 ratio=0.48"))
				theirs = 0 -- the enemy is gone: it does not come back
				assert.same(AFTER, turn())
				assert.equal(2, lines(""))
			end)

			it("counts the metal of the army, and the enemy there in the seconds of its way", function()
				world.ai.militarytm.LINES = {
					[world.env.Toolbox.FRONT_KEY] = { count = 1, x = 400, z = 200, MEMBERS = {} },
				}
				world.ai.militarytm.slowestSpeed = function()
					return 50
				end
				world.env.MilitaryTM.LineMetal = function()
					return 700
				end
				falls(104)
				turn()
				assert.same({ 800, 500, TEAM, 700, 10 }, asked)
			end)

			it("one reclaimed, upgraded or given, or not on the line, falls as it did", function()
				falls(101) -- behind the tower
				assert.same(BEFORE, turn())
				falls(104, 0, 0) -- a reclaim takes its progress away
				local AFTER = turn()
				assert.is_not.same(BEFORE, AFTER)
				falls(102, 100)
				assert.is_not.same(AFTER, turn())
				assert.same({}, world.ai.signalsam.FALLEN)
				assert.equal(0, lines(""))
			end)

			it("built again it is the new one that counts", function()
				falls(104)
				turn()
				SgoTeam.place(world, 105, "armllt", 1, 800, 500).beingBuilt = true
				assert.same(BEFORE, turn())
				assert.equal(1, #world.ai.signalsam.FALLEN)
				finish(105)
				assert.same(BEFORE, turn())
				assert.same({}, world.ai.signalsam.FALLEN)
				assert.equal(1, lines("event=out why=rebuilt "))
				falls(105, 0, 0)
				assert.is_not.same(BEFORE, turn())
			end)

			it("the teams see the same line: only the one that had it answers", function()
				local ALLIED = TEAM + 1
				world.starts[ALLIED] = { x = 384, z = 100 }
				world.ai.alliesam.TEAMS = { TEAM, ALLIED }
				world.ai.alliesam.STARTS[ALLIED] = world.starts[ALLIED]
				local other = world.env.TacticTM()
				other.ai = setmetatable({ id = ALLIED }, { __index = world.ai })
				other.map, other.game = tactictm.map, tactictm.game
				other:Init()
				other.holdAt = function() -- it would not hold there
					return 5, 0.5, 0.5
				end
				local function line(TACTIC)
					TACTIC:lineTurn()
					return { unpack(TACTIC.LINE_X, 1, TACTIC.lineCount) }
				end
				tactictm.lineDirty = true -- the way toward the enemy is of two bases
				local LINE = line(tactictm)
				assert.same(LINE, line(other))
				falls(104, -5, 1, { other, tactictm })
				theirs = 1000
				assert.same(LINE, line(other)) -- before the team that had it looks
				assert.same(LINE, line(tactictm))
				assert.same(LINE, line(other))
				theirs = 3000
				assert.same(LINE, line(other))
				local AFTER = line(tactictm)
				assert.is_not.same(LINE, AFTER)
				assert.same(AFTER, line(other))
				tactictm:lineTurn()
				theirs = 0
				assert.same(AFTER, line(other))
			end)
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
			world.ai.controlam.Advance = function() -- before the middle (order 75)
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
			world.ai.controlam.Advance = function()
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
			assert.is_nil(buildingstm:FreeGeo(COMMANDER, 850, 560))
			local SAFE = { 4, 5 }
			assert.same({ 1, 5 }, { world.ai.placementtm:behindLine(SAFE, 2), SAFE[1] })
			local OUT = {} -- the free spots of the commander, before the line is asked: the spot ahead too
			buildingstm:Spots(COMMANDER, 850, 560, OUT)
			assert.equal(4, OUT[1])
			tactictm.BehindLine = function() end -- no line (and the whole map our area: MayWork asks the line out of it)
			tactictm.InArea = function()
				return true
			end
			assert.same({ 1, 900, 600 }, { buildingstm:FreeGeo(COMMANDER, 850, 560) })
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
			SgoTeam.armyIs(world.ai.tactictm, "line")
			local grid, bold = world.ai.gridgm, 0
			world.ai.controlam.Advance = function(_, i) -- p grows across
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
			SgoTeam.armyIs(world.ai.tactictm, "back") -- behind the line only, whatever the boldness
			assert.same({ -5, 300, 500 }, nextMex())
			SgoTeam.armyIs(world.ai.tactictm, "line")
			assert.same({ -4, 900, 600 }, nextMex())
		end)

		-- order 111, 3 (pandaro): (1 - p) over the distance from the builder; one that it may not take, the next one
		it("the next extractor of an expander: near it and toward home, the next one if it may not", function()
			for id = 101, 104 do
				finish(id)
			end
			SgoTeam.place(world, 301, "armck", TEAM, 620, 550) -- the spots 4 and 5 as far, but for a little
			SgoTeam.armyIs(tactictm, "line")
			local grid, placementtm, controlam = world.ai.gridgm, world.ai.placementtm, world.ai.controlam
			local bold, blocked = 1, nil ---@type number, integer?
			controlam.Advance = function(_, i)
				return grid.CELLS[i].POS.x / 1000
			end
			controlam.BoldNow = function()
				return bold
			end
			placementtm.safeSpot = function(_, _, _, _, k)
				return k ~= blocked and 0 or nil
			end
			local EXPANDER = { id = 301, UNIT = world.ai.armygm.UNITS.armck, post = "expansion" }
			local function next(x)
				world.units[301].x = x
				local before = #world.echoes
				local key = placementtm:nextMex(EXPANDER, ids.armmex)
				if key then
					buildingstm:Release(key, 301)
				end
				for n = before + 1, #world.echoes do
					local side, denied =
						world.echoes[n]:match(" nextmex unit=301 level=1 .* side=(%a+) denied=(%d+) refused=no ")
					if side then
						return { key, side, tonumber(denied) }
					end
				end
				return { key }
			end
			assert.same({ -5, "behind", 0 }, next(610)) -- 4 closer, 5 toward home
			assert.same({ -4, "ahead", 0 }, next(850)) -- 4 just ahead, 5 far behind
			bold = 0 -- the first denied by the boldness
			assert.same({ -5, "behind", 1 }, next(850))
			bold, blocked = 1, 4 -- its road is not safe
			assert.same({ -5, "behind", 1 }, next(850))
			bold, blocked = 0, 5
			assert.same({}, next(850)) -- none
			bold, blocked = 1, nil
			world.env.DebugGM.BLACKBOX = false
			assert.same({ -4 }, next(850))
			world.env.DebugGM.BLACKBOX = true
		end)

		it("writes a line mexbold for a spot taken past the line, only with the black box on", function()
			for id = 101, 104 do
				finish(id)
			end
			tactictm.boldPast = function()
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
			tactictm.lineDirty = true -- the line is not made again to write it
			assert.equal(1, lines())
			local placementtm = world.ai.placementtm
			placementtm.MEX_VALUE[4], placementtm.MEX_LOST[4] = 0, 0
			placementtm:mexLine({ id = 301, UNIT = COMMANDER }, 300, 300, 4, 0, false, 4)
			assert.truthy(world.echoes[#world.echoes]:find(" nextmex unit=301 .* side=ahead "))
			assert.is_true(tactictm.lineDirty)
			world.env.DebugGM.BLACKBOX = false
			assert.equal(0, lines())
		end)

		it("as it is, for the black box: made again neither by its changes nor by who reads it", function()
			assert.is_nil(tactictm:AheadNow(900, 600)) -- never made
			assert.is_nil(tactictm:ClosestNow(900, 600))
			assert.equal(0, tactictm.frontCount)
			for id = 101, 104 do
				finish(id)
			end
			local ahead = tactictm:Ahead(900, 600)
			assert.is_true(ahead > 0)
			assert.equal(ahead, tactictm:AheadNow(900, 600))
			assert.same({ tactictm:ClosestAt(900, 600) }, { tactictm:ClosestNow(900, 600) })
			world.ai.signalsam:PushAt(TEAM, 900, 600) -- a push there: the line of who asks goes on to its spot
			assert.equal(ahead, tactictm:AheadNow(900, 600))
			assert.equal(0, tactictm:Ahead(900, 600))
			assert.equal(0, tactictm:AheadNow(900, 600))
		end)

		it("takes the spot of a push arrived as a point only ahead of it, until the push ends", function()
			for id = 101, 104 do
				finish(id)
			end
			local signalsam = world.ai.signalsam
			local function state() -- the spot 4 is behind the line (made again first), and the points
				local behind = tactictm:BehindLine(900, 600)
				return { behind, tactictm.pointCount }
			end
			assert.same({ false, 4 }, state())
			signalsam:PushAt(TEAM, 1000, 700) -- ahead: the line goes past the spot 4
			assert.same({ true, 5 }, state())
			signalsam:PushAt(TEAM, nil, nil) -- the push ends: the line goes back
			assert.same({ false, 4 }, state())
			signalsam:PushAt(TEAM, 384, 384) -- behind: not a point
			tactictm:lineTurn()
			assert.equal(4, tactictm.pointCount)
		end)

		it("keeps the line without the place won for who waits, until the push ends (order 118)", function()
			for id = 101, 104 do
				finish(id)
			end
			local signalsam = world.ai.signalsam
			local function home()
				local XS, ZS, count = tactictm:HomeLine()
				local CELLS = {}
				for n = 1, count do
					CELLS[n] = world.ai.gridgm:RawPosToIndex(XS[n], ZS[n])
				end
				return CELLS
			end
			local BEFORE = cellsOf()
			assert.same(BEFORE, home())
			signalsam:PushAt(TEAM, 1000, 700)
			assert.same(BEFORE, home())
			assert.is_not.same(BEFORE, cellsOf())
			assert.same({ 896, 640 }, { unpack({ tactictm:ClosestFront(1000, 700) }, 1, 2) })
			assert.same({ 896, 384 }, { unpack({ tactictm:ClosestHome(1000, 700) }, 1, 2) })
			signalsam:PushAt(TEAM, nil, nil)
			assert.same({ cellsOf(), 0 }, { home(), tactictm.homeCount })
		end)

		it("the push and the commander of another team of the alliance are no points of our line (order 95)", function()
			for id = 101, 104 do
				finish(id)
			end
			local signalsam, OTHER = world.ai.signalsam, TEAM + 1
			world.ai.alliesam.TEAMS = { TEAM, OTHER }
			world.ai.controlam.Advance = function() -- before the middle
				return 0.4
			end
			signalsam:PushAt(OTHER, 1000, 700)
			signalsam:CommanderAt(OTHER, 640, 640)
			tactictm:lineTurn()
			assert.same({ 4, false }, { tactictm.pointCount, tactictm:BehindLine(850, 560) })
			signalsam:PushAt(TEAM, 1000, 700) -- the same two, ours
			signalsam:CommanderAt(TEAM, 640, 640)
			tactictm:lineTurn()
			assert.same({ 6, true }, { tactictm.pointCount, tactictm:BehindLine(850, 560) })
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
			"gives the target of the army the spots not ours, wherever they are: of the enemy too, not of an ally",
			function()
				for id = 101, 104 do
					finish(id)
				end
				for k in ipairs(buildingstm.SPOTS) do
					buildingstm.SPOT_STATE[k] = (k == 4 or k == 6) and 0 or 1
				end
				local OUT = {}
				local function open()
					return { buildingstm:OpenSpots(COMMANDER, 384, 384, OUT), unpack(OUT) }
				end
				assert.same({ 2, 4, 6 }, open())
				world.spotStates[buildingstm.SPOTS[4]] = "enemy"
				world.spotStates[buildingstm.SPOTS[6]] = "ally"
				assert.same({ 1, 4 }, open())
				world.spotStates[buildingstm.SPOTS[6]] = nil
				tactictm.InLane = function()
					return false
				end
				assert.same({ 2, 4, 6 }, open())
				buildingstm.SPOT_STATE[4] = 12 -- promised to a builder of ours
				assert.same({ 1, 6 }, open())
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

	-- order 83 (pandaro): the territory is born from the buildings (ControlAM: world.lanes, world.held of SgoTeam)
	describe("the territory", function()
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
			load({ { x = 100, y = 10, z = 100 }, { x = 600, y = 10, z = 100 }, { x = 900, y = 10, z = 600 } })
			world.ai.enemyam.STARTS = { [ENEMY] = world.starts[ENEMY] }
			world.ai.alliesam.TEAMS = { TEAM }
			world.ai.alliesam.STARTS = { [TEAM] = world.starts[TEAM] }
			world.ai.alliesam.DEAD = {}
			world.env.DebugGM.BLACKBOX = true
			SgoTeam.place(world, 104, "armllt", 1, 800, 500)
			world.lanes, world.held = {}, {}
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

		-- block 2, RAD-5 (pandaro: a radar at the front, «on our tower»): with the line and the lanes as they are
		it("a tower of the line is a place for a radar, finished, of the ground, in our lane", function()
			world.ai.armygm.DEFS[ids.armrad].radarDistance = 400
			SgoTeam.place(world, 105, "armrad", 1, 384, 384)
			tactictm:lineTurn()
			local tower = world.units[104] -- the line, at 432 from the radar
			assert.is_true(tactictm:MayWork(tower.x, tower.z))
			assert.is_false(tactictm:Beyond(tower.x, tower.z))
			local function kinds()
				local OUT = {}
				for n, PLACE in ipairs(world.ai.placementtm:RadarPlaces(ids.armrad)) do
					OUT[n] = { PLACE.kind, PLACE.x, PLACE.z }
				end
				return OUT
			end
			assert.same({ { "tower", 800, 500 } }, kinds())
			tower.beingBuilt = true
			assert.same({}, kinds())
			tower.beingBuilt = nil
			world.lanes[world.grid:RawPosToIndex(800, 500)] = 0 -- of an ally
			assert.same({}, kinds())
			world.lanes[world.grid:RawPosToIndex(800, 500)] = nil
			local RANGE = world.DEFS[ids.armllt].RANGE
			local range = RANGE.G
			RANGE.G, RANGE.W = 0, 0 -- a tower of the air
			assert.same({}, kinds())
			RANGE.G, RANGE.W = range, range
			SgoTeam.place(world, 106, "armrad", 1, 610, 500) -- at 190, under half the reach
			assert.same({}, kinds())
		end)

		it("takes an extractor past the line by the boldness (order 74)", function()
			world.held[cell(4, 3)] = false
			tactictm:lineTurn()
			local grid, bold = world.ai.gridgm, 0
			world.ai.controlam.Advance = function(_, i) -- p grows across
				return grid.CELLS[i].POS.x / 1000
			end
			tactictm.ClosestAt = function() -- the line in the third column
				return 640, 640
			end
			world.ai.controlam.BoldNow = function()
				return bold
			end
			local need = (0.896 - 0.64) / (1 - 0.64)
			assert.is_false(tactictm:MexMayWork(1000, 700)) -- boldness 0: never
			bold = need - 0.01
			assert.is_false(tactictm:MexMayWork(1000, 700))
			bold = need + 0.01
			assert.is_true(tactictm:MexMayWork(1000, 700))
			bold = 1
			world.lanes[cell(4, 3)] = 0
			assert.is_false(tactictm:MexMayWork(1000, 700)) -- the lane of an ally, never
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
					SgoTeam.armyIs(tactictm, army)
					assert.equal(past, tactictm:MexMayWork(1000, 700))
					assert.is_true(tactictm:MexMayWork(100, 100)) -- behind the line
				end
				reach, area = false, true
			end
			SgoTeam.armyIs(tactictm, "back")
			assert.is_true(tactictm:MayWork(1000, 700)) -- the other jobs as before
			tactictm.BehindLine = function() end -- no line: everywhere
			assert.is_true(tactictm:MexMayWork(1000, 700))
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

			it("the section of an ally, for who asks whose a leak is: as the ally has it (order 112)", function()
				mexes({ { 200, TEAM }, { 300, TEAM }, { 450, TEAM + 1 }, { 550, TEAM + 1 } })
				cuts({ TEAM + 1, TEAM }) -- the last one that makes it is ours
				local function of(team)
					local OUT = {}
					for n, z in ipairs({ 100, 299, 301, 449, 451 }) do
						OUT[n] = tactictm:InPartOf(team, 900, z)
					end
					return OUT
				end
				assert.same({ true, true, true, true, false }, of(TEAM))
				assert.same({ false, false, true, true, true }, of(TEAM + 1))
				world.ai.alliesam.DEAD[TEAM + 1] = true
				cuts({ TEAM + 1, TEAM })
				assert.same({ false, false, false, false, false }, of(TEAM + 1))
			end)

			it("how far the line is, squared: to its closest point, not at the same across; huge without", function()
				mexes({ { 200, TEAM }, { 400, TEAM } }) -- the line at x 600, from edge to edge
				cuts({ TEAM })
				assert.near(100 ^ 2, tactictm:LineDistance(500, 300), 1e-6)
				assert.near(50 ^ 2, tactictm:LineDistance(650, 10), 1e-6)
				tactictm.lineCount = 0
				assert.equal(math.huge, tactictm:LineDistance(500, 300))
			end)

			it("the ally dead: the whole line", function()
				mexes({ { 200, TEAM }, { 450, TEAM + 1 } })
				world.ai.alliesam.DEAD[TEAM + 1] = true
				assert.same({ -math.huge, math.huge }, cuts({ TEAM, TEAM + 1 })[1])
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

			-- each team sees only the points ahead of its own (order 95): without the cuts of the line without them, the
			-- section of the first would end at 300 and the one of the second begin at 400
			it("a point ahead of both teams: no stretch of nobody (order 95)", function()
				mexes({ { 200, TEAM }, { 300, TEAM + 1 }, { 400, TEAM }, { 500, TEAM + 1 } })
				local EDGE, signalsam, p = math.huge, world.ai.signalsam, 0.4
				world.ai.controlam.Advance = function()
					return p
				end
				local ONE, BOTH = { { -EDGE, 300 }, { 200, EDGE } }, { { -EDGE, 500 }, { 200, EDGE } }
				assert.same(BOTH, cuts({ TEAM, TEAM + 1 })) -- no point ahead
				signalsam:PushAt(TEAM, 650, 400) -- it hides the extractor at 400, for the first only
				assert.same(ONE, cuts({ TEAM, TEAM + 1 })) -- of one only: its section is the one of its line
				signalsam:PushAt(TEAM + 1, 650, 300) -- it hides the one at 300, for the second only
				assert.same(BOTH, cuts({ TEAM, TEAM + 1 }))
				signalsam:PushAt(TEAM + 1, nil, nil)
				signalsam:CommanderAt(TEAM + 1, 650, 300) -- the commander, the same
				assert.same(BOTH, cuts({ TEAM, TEAM + 1 }))
				p = 0.6 -- past the middle a commander is no point
				assert.same(ONE, cuts({ TEAM, TEAM + 1 }))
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

	-- the turns of the black box alone, on a line that is to be made again
	describe("the black box", function()
		local M, made, LIST ---@type table, integer, table[]

		before_each(function()
			M = SgoTeam.military()
			world, tactictm = M.world, M.world.ai.tactictm
			world.env.DebugGM.BLACKBOX = true
			world.ai.alliesam.TEAMS, world.ai.alliesam.DEAD = { TEAM }, {}
			LIST = M.army(3)
			M.atBase(LIST)
			M.guard(M.unit("armpw"))
			world.ai.raidertm.GUARDS[1].squad = nil
			tactictm.makeLine = function()
				made = made + 1
			end
			made, tactictm.lineDirty, world.echoes = 0, true, {}
			world.ai.frontsam = {
				Fronts = function()
					return {}
				end,
				Look = function() end,
				AreasLook = function() end,
				At = function()
					return 1
				end,
			}
			world.ai.builderstm = { FACTION = { builder = "armck" }, LIST = {} }
			world.ai.buildingstm.SPOTS = { { x = 700, z = 300 } }
			world.ai.buildingstm.OpenSpots = function(_, _, _, _, OUT)
				OUT[1] = 1
				return 1
			end
			tactictm.roadStart = function()
				return 100, 100
			end
			world.enemyAhead = function(x)
				return 900 - x
			end
			SgoTeam.place(world, 900, "armpw", 1, 200, 400, ENEMY)
			world.ai.enemyam.LIST = {
				{
					id = 900,
					UNIT = world.ai.armygm.UNITS.armpw,
					layer = "G",
					set = "los",
					x = 200,
					z = 400,
					INDEX = world.grid:RawPosToIndex(200, 400),
				},
			}
		end)

		-- a line across at x, its section of two cells; nil: none
		local function line(x)
			tactictm.LINE_X, tactictm.LINE_Z = { x, x }, { 0, 700 }
			tactictm.FRONT_X, tactictm.FRONT_Z = { x, x }, { 300, 500 }
			tactictm.lineCount, tactictm.frontCount = x and 2 or 0, x and 2 or 0
			tactictm.wayX, tactictm.wayZ = 1, 0
		end

		local function turns(frame)
			world.ai.militarytm:holdLine(frame)
			world.ai.militarytm:overLook(frame)
			world.ai.raidertm:overLook(frame)
			world.ai.militarytm:OverDead(LIST[1])
			world.ai.forecasttm:CrossTurn(frame)
			tactictm:frontsTurn(frame)
		end

		it("does not make the line again: it reads it as it is", function()
			line(300)
			M.moveTo(LIST, 700, 400)
			turns(1800)
			assert.equal(0, made)
			assert.is_true(tactictm.lineDirty)
			assert.equal(3, #M.lines(" beyond event=out "))
			assert.equal(1, #M.lines(" hold .* cells=2 "))
			assert.equal(1, #M.lines(" crossing event=out .* toours=%-100$"))
			assert.equal(1, #M.lines(" crossing event=end .* how=in "))
			assert.equal(1, #M.lines(" reach .* spots=1 "))
		end)

		it("with no line made yet: no error, nobody beyond it", function()
			line(nil)
			turns(1800)
			assert.equal(0, made)
			assert.equal(0, #M.lines(" beyond "))
			assert.equal(1, #M.lines(" hold .* cells=0 "))
			assert.equal(1, #M.lines(" crossing event=out .* toours=%-1$"))
			assert.equal(1, #M.lines(" reach .* spots=0 "))
		end)
	end)
end)
