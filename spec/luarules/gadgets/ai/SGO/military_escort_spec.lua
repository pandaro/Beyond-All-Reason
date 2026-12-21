---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- military_escort.lua (orders 36, 39, 42): the units of the squad that forms are the front line at the front post, the
-- cell of the section closest to the enemy, spread along the cells of the section; with no line, our building closest
-- to the enemy. The front group gathers, then pushes whole to the first spot of a push where its estimate is over 1, and
-- keeps it as its goal (order 53: whatever its units)
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO military_escort", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, buildingstm ---@type table, table, table
	local SQUAD, list ---@type table, table
	local SPOTS ---@type table<integer, number[]> spot key -> x, z
	local PUSHABLE ---@type integer[] the spots of a push (BuildingsTM:PushSpots), the closest to the group first
	local fronts ---@type integer the front points of the line
	local bold ---@type number the boldness of the team now (BuildersTM:boldNow, order 75)

	local function postTurn()
		militarytm:lookPosts(world.frame or 0)
		M.nextTurn()
		return militarytm:postSquad(SQUAD)
	end

	local function posts() -- the post of every unit of the squad
		local OUT = {}
		for n, behaviour in ipairs(list) do
			OUT[n] = behaviour.post or false
		end
		return OUT
	end

	local function pushed() -- order 67: the first spot of the target of the push, nil without one
		local T = militarytm.PUSH
		return T and T.SPOTS[1]
	end

	local function gathering() -- order 67: the first spot of the target of the gather, nil without one
		return militarytm.gatherX and militarytm.GATHER.SPOTS[1]
	end

	local function setPush(k) -- order 67: the army pushes to the spot k as the vote makes its target, nil: none
		militarytm.PUSH = k and M.spotTarget(k, SPOTS[k][1], SPOTS[k][2]) or nil
		if k then
			militarytm:pushNeeds(militarytm.PUSH)
		end
	end

	-- a squad of 4 armpw that forms at the base, with no mission; spots 5 and 6, a line of two cells
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		world.ages = setmetatable({}, {
			__index = function()
				return 0
			end,
		}) -- seen now, trust 1 (order 71)
		buildingstm = world.ai.buildingstm
		list = M.army(4)
		M.atBase(list)
		M.turn()
		SQUAD = M.squadOf(list[1])
		SPOTS = { [5] = { 600, 600 }, [6] = { 900, 600 } }
		PUSHABLE = { 5, 6 }
		fronts = 2
		buildingstm.SpotAt = function(_, k)
			return SPOTS[k][1], SPOTS[k][2]
		end
		buildingstm.PushSpots = function(_, _, _, _, _, _, OUT)
			for n, k in ipairs(PUSHABLE) do
				OUT[n] = k
			end
			for n = #PUSHABLE + 1, #OUT do
				OUT[n] = nil
			end
			return #PUSHABLE
		end
		local XS, ZS = { 500, 700 }, { 500, 500 }
		buildingstm.Line = function()
			return XS, ZS, fronts
		end
		buildingstm.BaseCentre = function()
			return 300, 300
		end
		buildingstm.enemyX, buildingstm.enemyZ = 1500, 1500
		buildingstm.SPOTS = { [5] = { x = 600, z = 600 }, [6] = { x = 900, z = 600 } }
		buildingstm.SPOT_STATE = { [5] = 0, [6] = 0 }
		buildingstm.Extractor = function()
			return nil
		end
		buildingstm.ClosestFront = function()
			return 700, 500, 0
		end
		world.ai.builderstm.FACTION = { builder = "armck", mex = "armmex" }
		world.ai.builderstm.boldNow = function() -- order 75: StartAt 1, as START_ESTIMATE before
			return bold
		end
		bold = 0.5
		world.DEFS[world.ids.armmex].metalCost = 50 -- order 67: the material of a free spot
		world.env.DebugGM.BLACKBOX = true
	end)

	it("mass at the front post, the cell of the section closest to the enemy, whatever the contested spots", function()
		assert.is_true(postTurn())
		assert.same({ 0 }, militarytm.POSTS)
		assert.same({ 0, 0, 0, 0 }, posts())
		assert.same({ 700, 500 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
		assert.is_true(SQUAD.escorting)
	end)

	it("with no line our building closest to the enemy", function()
		fronts = 0
		local id = M.newID()
		SgoTeam.place(world, id, "armllt", 1, 800, 800)
		militarytm.frontBuilding = function()
			return id
		end
		postTurn()
		assert.same({ -1 }, militarytm.POSTS)
		assert.same({ -1, -1, -1, -1 }, posts())
	end)

	it("ends with a mission: the units have no post", function()
		postTurn()
		SQUAD.MISSION = { name = "attack" }
		militarytm:lookPosts(0)
		assert.same({ false, false, false, false }, posts())
		assert.is_false(SQUAD.escorting)
	end)

	-- the front line of the units of the squad, all at their places
	local function frontLine(count)
		local LINE = {
			anchor = 0,
			count = count,
			UNIT = SQUAD.UNIT,
			hitFrame = 0,
			hitRange = 0,
			force = 100 * count,
			x = 300,
			z = 300,
			lostAll = 0,
			killedAll = 0,
			fighting = false,
			fightId = 0,
			orders = 0,
			targets = 0,
			SEEN = {},
			orderFrame = 0,
			gap = 0,
			called = 0,
			contactFrame = 0,
			MEMBERS = {},
		}
		for n = 1, count do
			local behaviour = list[n]
			behaviour.post = 0
			behaviour.lineX, behaviour.lineZ = behaviour:Position()
			LINE.MEMBERS[n] = behaviour
		end
		militarytm.LINES[0] = LINE
		return LINE
	end

	-- the army at the spot 5, its middle at its places
	local function spotLine(count) -- order 57-bis: its units the first count of the squad
		local MEMBERS = {}
		for n = 1, count do
			MEMBERS[n] = list[n]
		end
		return {
			anchor = 0,
			count = count,
			force = 100 * count,
			killedAll = 0,
			x = 650,
			z = 650,
			placeX = 660,
			placeZ = 650,
			holdFrame = 0,
			lostAll = 0,
			fighting = false,
			fightId = 0,
			orders = 0,
			targets = 0,
			SEEN = {},
			orderFrame = 0,
			gap = 0,
			called = 0,
			MEMBERS = MEMBERS,
		}
	end

	describe("the front line spread (order 42)", function()
		before_each(function()
			militarytm.lineEnemySide = function(_, x, z) -- the enemy toward +z
				return x, z + 1000
			end
		end)

		it("a unit every c / n cells, in order along the line, more on a cell with more units; all on it", function()
			local LINE = frontLine(4)
			M.moveTo(list, 800, 500, 1, 1)
			M.moveTo(list, 400, 500, 2, 2)
			M.moveTo(list, 600, 500, 3, 3)
			M.moveTo(list, 650, 500, 4, 4)
			for n = 1, 4 do
				list[n].lineX = nil
			end
			militarytm:linePlaces(LINE, 100)
			-- the cells 500 and 700: two units each, across 60 apart, in the order 2, 3 | 4, 1
			assert.same({ 670, 530, 470, 730 }, { list[1].lineX, list[2].lineX, list[3].lineX, list[4].lineX })
			for n = 1, 4 do -- order 59: on the line, none ahead
				assert.equal(500, list[n].lineZ)
			end
			assert.same({ 600, 500 }, { LINE.placeX, LINE.placeZ })
		end)

		it("sparse at the start: one unit on two cells, three cells for two units", function()
			local LINE = frontLine(1)
			list[1].lineX = nil
			militarytm:linePlaces(LINE, 100)
			assert.equal(700, list[1].lineX)
			LINE = frontLine(2)
			fronts = 3
			buildingstm.Line = function()
				return { 500, 700, 900 }, { 500, 500, 500 }, 3
			end
			list[1].lineX, list[2].lineX = nil, nil
			M.moveTo(list, 300, 500, 1, 2)
			militarytm:linePlaces(LINE, 100)
			assert.same({ 500, 900 }, { list[1].lineX, list[2].lineX })
		end)

		it("moves only who has a place changed more than LINE_MOVE", function()
			local LINE = frontLine(4)
			for n = 1, 4 do
				list[n].lineX = nil
			end
			militarytm:linePlaces(LINE, 100)
			local moves = #M.ordersOf(SgoTeam.CMD.MOVE)
			M.moveTo(list, 2000, 2000) -- far, but the orders are not over
			militarytm:linePlaces(LINE, 100)
			assert.equal(moves, #M.ordersOf(SgoTeam.CMD.MOVE))
		end)

		it("the contact from its units: one unit in contact is enough", function()
			local LINE = frontLine(4)
			M.moveTo(list, 500, 500)
			M.moveTo(list, 3000, 500, 4, 4)
			assert.is_true(militarytm:lineCentre(LINE))
			local BLOB = M.newBlob(9, 3000 + LINE.reach - 1, 500, 100)
			world.blobs.G[1] = BLOB
			assert.equal(BLOB, militarytm:lineEnemy(LINE))
			M.moveTo(list, 500, 500, 4, 4)
			militarytm:lineCentre(LINE)
			assert.is_nil(militarytm:lineEnemy(LINE))
		end)

		it("only a blob in the lane of the team (order 43), and a fight ends when its blob leaves the lane", function()
			local LINE = frontLine(4)
			LINE.force = 216
			M.moveTo(list, 500, 500)
			militarytm:lineCentre(LINE)
			local BLOB = M.newBlob(9, 500 + LINE.reach - 1, 500, 100)
			world.blobs.G[1] = BLOB
			local lane = true
			buildingstm.InLane = function()
				return lane
			end
			assert.equal(BLOB, militarytm:lineEnemy(LINE))
			LINE.fighting, LINE.blob, LINE.blobMetal, LINE.fightFrame, LINE.contactFrame = true, 9, 100, 100, 100
			LINE.units, LINE.killed, LINE.lost, LINE.fallen = 4, 0, 0, 0
			lane = false
			assert.is_nil(militarytm:lineEnemy(LINE))
			militarytm:turnLine(LINE, 130)
			assert.is_false(LINE.fighting)
			assert.equal(1, #M.lines("linefight .*how=out"))
		end)

		it("a line spread every 30 seconds: units, cells, the cells with a unit within a cell, metal", function()
			local LINE = frontLine(4)
			LINE.force = 216
			M.moveTo(list, 2000, 2000)
			M.moveTo(list, 400, 500, 1, 1)
			militarytm:lineCentre(LINE)
			militarytm:lineSpread(LINE, 1000)
			militarytm:lineSpread(LINE, 1000 + 899)
			assert.equal(1, #M.lines("spread units=4 cells=2 near=1 metal=216"))
			militarytm:lineSpread(LINE, 1000 + 900)
			assert.equal(2, #M.lines("spread "))
		end)
	end)

	-- order 50: the metal of the front line by the weights of the cells, 1 + enemy + builder; its place out of the fire
	-- of the enemy towers
	-- order 61 (pandaro): the army back at a tower of ours (armllt at 500, 400, its range 300 here), its one point; the
	-- enemy toward +z, the middle of the base toward -z; LINE_SPACING 60: 6 units in a row at most
	describe("the rows of the army back", function()
		local units, LINE ---@type table, table

		before_each(function()
			militarytm.lineEnemySide = function(_, x, z)
				return x, z + 1000
			end
			buildingstm.BaseCentre = function()
				return 500, 100
			end
			world.DEFS[world.ids.armllt].RANGE.G = 300
			local TOWER = M.newID()
			SgoTeam.place(world, TOWER, "armllt", 1, 500, 400)
			militarytm.army, militarytm.backTower = "back", TOWER
			militarytm.POST_X[0], militarytm.POST_Z[0] = 500, 400
			units = M.army(10)
			LINE = frontLine(0)
			LINE.count = 10
			for n, behaviour in ipairs(units) do
				behaviour.post, LINE.MEMBERS[n] = 0, behaviour
			end
		end)

		local function rowOf(z) -- the units whose place is at z
			local count = 0
			for _, behaviour in ipairs(units) do
				count = count + (behaviour.lineZ == z and 1 or 0)
			end
			return count
		end

		it("10 units: rows of 6 and 4, the second one LINE_SPACING closer to the middle of the base", function()
			militarytm:linePlaces(LINE, 100)
			assert.same({ 6, 4, 2 }, { rowOf(400), rowOf(340), LINE.rows })
			assert.same({ 650, 400 }, { units[1].lineX, units[1].lineZ }) -- in the order of the line
			assert.same({ 590, 340 }, { units[7].lineX, units[7].lineZ })
		end)

		it("a place under the fire of an enemy tower moves, the others stay", function()
			local cell = world.grid:RawPosToIndex(650, 400)
			world.threat[cell] = 100
			militarytm:linePlaces(LINE, 100)
			assert.is_true(world.grid:RawPosToIndex(units[1].lineX, units[1].lineZ) ~= cell)
			assert.same({ 350, 400 }, { units[6].lineX, units[6].lineZ })
		end)

		it("without a tower: one row, as before", function()
			militarytm.backTower = 0
			militarytm:linePlaces(LINE, 100)
			assert.same({ 10, 1 }, { rowOf(400), LINE.rows })
		end)
	end)

	-- order 83 (pandaro): the neighbour ahead helps the one behind, on its stretch closest to us, by its gap
	describe("the help to a neighbour", function()
		local ALLY = SgoTeam.TEAM + 1
		local stretch ---@type number[] x of the cells of the section of the ally, at z 200

		before_each(function()
			militarytm.lineEnemySide = function(_, x, z) -- the enemy toward +z
				return x, z + 1000
			end
			fronts = 4
			buildingstm.Line = function()
				return { 150, 400, 650, 900 }, { 200, 200, 200, 200 }, fronts
			end
			stretch = { 1150, 1400, 1650, 1900 } -- from the border with us outward
			buildingstm.SectionOf = function(_, team, CELLS, FX, FZ)
				assert.equal(ALLY, team)
				for n, x in ipairs(stretch) do
					CELLS[n], FX[n], FZ[n] = 1000 + n, x, 200 -- made-up cells, out of our lane
				end
				return #stretch
			end
			world.lanes = { [1001] = 0, [1002] = 0, [1003] = 0, [1004] = 0 }
			world.ai.builderstm.LIST = {}
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM, ALLY }
			world.ai.alliesam.DEAD = {}
			world.ai.ecoam.isOurs = function()
				return true
			end
			world.neighbours = { [ALLY] = 3 }
			world.env.DebugGM.BLACKBOX = true
			world.env.BuildingsTM.AREAS_ON = false -- as in the game (SectionOf is made up here)
		end)

		local function spread(LINE) -- the units in order along the line, then their places: x of every unit
			for n = 1, LINE.count do
				M.moveTo(list, 100 * n, 200, n, n)
				list[n].lineX = nil
			end
			militarytm:linePlaces(LINE, 100)
			local XS = {}
			for n = 1, LINE.count do
				XS[n] = list[n].lineX
			end
			return XS
		end

		it("sends the part (ours - its) / (ours + its) of the line to the stretch of the neighbour behind", function()
			world.quotas = { [SgoTeam.TEAM] = { 1, 1, 1, 1 }, [ALLY] = { 0.3, 0.3, 1, 1 } }
			local XS = spread(frontLine(4))
			local part = 0.7 / 1.3
			assert.near(part, militarytm.HELP_PART[ALLY], 1e-9) -- 0.54
			assert.equal(4 + 3, militarytm.helpCount) -- ceil(0.54 * 4) cells of the stretch
			local helping = 0
			for _, x in ipairs(XS) do
				helping = helping + (x > 950 and 1 or 0) -- in the map at most
			end
			assert.equal(2, helping) -- of 4 even units, the part of the weights
			local line
			for _, text in ipairs(world.echoes) do
				line = text:find(" help to=", 1, true) and text or line
			end
			assert.truthy(line and line:find("help to=" .. ALLY .. " share=1.00 their=0.30 part=0.54 units=2", 1, true))
		end)

		it("sends none to a neighbour ahead, nor to one not on our border", function()
			world.quotas = { [SgoTeam.TEAM] = { 0.7, 0.7, 1, 1 }, [ALLY] = { 1, 1, 1, 1 } }
			spread(frontLine(4))
			assert.equal(0, militarytm.helpCount)
			world.quotas = { [SgoTeam.TEAM] = { 1, 1, 1, 1 }, [ALLY] = { 0.3, 0.3, 1, 1 } }
			world.neighbours = {}
			world.frame = 200
			spread(frontLine(4))
			assert.equal(0, militarytm.helpCount)
		end)

		it("is made again at every turn: the units come back when the gap falls", function()
			world.quotas = { [SgoTeam.TEAM] = { 1, 1, 1, 1 }, [ALLY] = { 0.3, 0.3, 1, 1 } }
			local LINE = frontLine(4)
			spread(LINE)
			assert.is_true(militarytm.helpCount > 0)
			world.quotas[ALLY] = { 1, 1, 1, 1 }
			world.frame = 200
			local XS = spread(LINE)
			assert.equal(0, militarytm.helpCount)
			for _, x in ipairs(XS) do
				assert.is_true(x <= 900)
			end
		end)
	end)

	describe("the weights of the front line (order 50)", function()
		local range ---@type number the range of armpw, the width of the gaussians
		local LIST ---@type table[] the builders
		before_each(function()
			militarytm.lineEnemySide = function(_, x, z) -- the enemy toward +z
				return x, z + 1000
			end
			fronts = 4
			buildingstm.Line = function()
				return { 150, 400, 650, 900 }, { 200, 200, 200, 200 }, fronts
			end
			range = list[1].UNIT.maxRange
			LIST = {}
			world.ai.builderstm.LIST = LIST
			world.ai.builderstm.InBase = function()
				return false
			end
			buildingstm.InLane = function()
				return true
			end
		end)

		local function spread(LINE) -- the units in order along the line, then their places: x of every unit
			for n = 1, LINE.count do
				M.moveTo(list, 100 * n, 200, n, n)
				list[n].lineX = nil
			end
			militarytm:linePlaces(LINE, 100)
			local XS = {}
			for n = 1, LINE.count do
				XS[n] = list[n].lineX
			end
			return XS
		end

		local function weights() -- the weights of the four cells, from LINE_W summed
			local W, OUT = militarytm.LINE_W, {}
			for k = 1, 4 do
				OUT[k] = W[k] - (W[k - 1] or 0)
			end
			return OUT
		end

		it("with no enemy nor builder: even, as before", function()
			assert.same({ 150, 400, 650, 900 }, spread(frontLine(4)))
			assert.same({ 1, 1 }, { militarytm.weightMost, militarytm.weightLeast })
		end)

		-- order 83 (pandaro): 1 + the pressure (the enemy there over the whole line, times the points)
		local function gauss(d)
			return math.exp(-d ^ 2 / (2 * range ^ 2))
		end

		it("a blob on one side: more metal there, by the pressure; no point naked", function()
			world.blobs.G[1] = M.newBlob(9, 900, 200, 500)
			assert.same({ 150, 650, 900 + 30, 900 - 30 }, spread(frontLine(4))) -- across, as before
			local W = weights()
			local E = { gauss(750), gauss(500), gauss(250), 1 }
			local all = E[1] + E[2] + E[3] + E[4]
			assert.near(1 + 4 * E[4] / all, W[4], 1e-9)
			assert.near(1 + 4 * E[3] / all, W[3], 1e-9)
			assert.is_true(W[1] >= 1)
			assert.near(W[4], militarytm.weightMost, 1e-9)
			assert.near(W[1], militarytm.weightLeast, 1e-9)
			assert.equal(world.grid:RawPosToIndex(900, 200), militarytm.weightCell)
		end)

		it("a tower of ours that covers a point: its pressure times 1 - towers / (towers + enemy)", function()
			world.blobs.G[1] = M.newBlob(9, 900, 200, 500)
			world.turrets[#world.turrets + 1] = { x = 900, z = 200, UNIT = { RANGE = { G = 100 }, metalCost = 500 } }
			spread(frontLine(4))
			local W = weights()
			local E = { gauss(750), gauss(500), gauss(250), 1 }
			local all = E[1] + E[2] + E[3] + E[4]
			assert.near(1 + 4 * E[4] / all * (1 - 500 / (500 + 500)), W[4], 1e-9) -- the enemy there: 500
			assert.near(1 + 4 * E[3] / all, W[3], 1e-9) -- out of its reach (100 * REACH_FADE)
		end)

		it("two blobs, one at each end: the ends weigh the same, more than the middle", function()
			world.blobs.G[1] = M.newBlob(9, 150, 200, 500)
			world.blobs.G[2] = M.newBlob(10, 900, 200, 500)
			spread(frontLine(4))
			local W = weights()
			assert.near(W[1], W[4], 1e-9)
			assert.near(W[2], W[3], 1e-9)
			assert.is_true(W[1] > W[2])
		end)

		it("the most advanced builder, not fled: its buildpower / 100, 0.8 of level 1, 2.1 of level 2", function()
			SgoTeam.place(world, 77, "armck", 1, 650, 200)
			SgoTeam.place(world, 78, "armck", 1, 900, 1000) -- closer to the enemy, fled
			LIST[1] = { id = 77, UNIT = { buildSpeed = 80 } }
			LIST[2] = { id = 78, UNIT = { buildSpeed = 80 }, home = true }
			world.ai.enemyam.STARTS = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 1500 } }
			local LINE = frontLine(4)
			spread(LINE)
			local W = weights()
			assert.near(1.8, W[3], 1e-9)
			assert.near(1 + 0.8 * math.exp(-250 ^ 2 / (2 * range ^ 2)), W[4], 1e-9)
			assert.same({ 77, world.grid:RawPosToIndex(650, 200) }, { militarytm.advancedID, militarytm.advancedCell })
			LIST[1].UNIT.buildSpeed = 210
			spread(LINE)
			assert.near(3.1, weights()[3], 1e-9)
			LINE.force = 216
			M.moveTo(list, 650, 300)
			militarytm:lineCentre(LINE)
			militarytm:lineSpread(LINE, 1000)
			local text =
				"spread units=4 cells=4 near=1 metal=216 wmax=3.10 wmin=%.2f maxcell=%d builder=77 bcell=%d bmetal=216"
			local cell = world.grid:RawPosToIndex(650, 200)
			assert.equal(1, #M.lines(string.format(text, weights()[1], cell, cell)))
			buildingstm.InLane = function() -- out of our lane: none
				return false
			end
			spread(LINE)
			assert.same({ 1, 0 }, { weights()[3], militarytm.advancedID })
		end)

		it("units of very different metal: a unit at the cell where the half of its metal falls", function()
			local UNIT = list[1].UNIT
			list[1].UNIT = setmetatable({ metalCost = 1000 }, { __index = UNIT })
			local XS = spread(frontLine(4)) -- 1000 of 1162: its half at 0.43, the others at 0.88 to 0.98
			list[1].UNIT = UNIT
			assert.same({ 400, 960, 900, 840 }, XS)
		end)

		it("one unit, at the middle of the metal; one cell, every unit on it", function()
			assert.same({ 650 }, spread(frontLine(1)))
			fronts = 1
			assert.same({ 240, 180, 120, 60 }, spread(frontLine(4)))
		end)

		-- order 59 (pandaro): the places on the point of the line, no LINE_AHEAD
		it("the places on the point of the line", function()
			spread(frontLine(4))
			for n = 1, 4 do
				assert.equal(200, list[n].lineZ)
			end
		end)

		it(
			"a place under the fire of an enemy tower steps back a cell at a time toward the middle of the base",
			function()
				local place = world.grid:RawPosToIndex(900, 200)
				world.threat[place] = 100
				spread(frontLine(4))
				local x, z = list[4].lineX, list[4].lineZ
				assert.near(math.sqrt(600 ^ 2 + 100 ^ 2) - 256, math.sqrt((x - 300) ^ 2 + (z - 300) ^ 2), 1e-6)
				assert.is_true(world.grid:RawPosToIndex(x, z) ~= place)
				assert.same({ 150, 200 }, { list[1].lineX, list[1].lineZ }) -- the others where they were
			end
		)

		it("the whole line under fire: at the middle of the base", function()
			for i = 1, world.grid.gridArea do
				world.threat[i] = 100
			end
			spread(frontLine(4))
			for n = 1, 4 do
				assert.same({ 300, 300 }, { list[n].lineX, list[n].lineZ })
			end
		end)

		-- order 51: the FIGHT to the point of the line closest to the blob, 100 toward it at most, given again once that
		-- point moves more than LINE_MOVE (150); the farthest a unit went from the line in the line linefight
	end)

	-- order 56: the line turns toward who attacks it. armpw: 54 metal, range 180 (its arc at 144), engage 429; ENTER
	-- 1.5 in the specs
	describe("in a fight (order 56)", function()
		local LINE, BLOB ---@type table, table

		-- x, z of the last FIGHT of the unit, nil if none; of a unit of a hunt its last MOVE (order 84: a hunt never FIGHTs)
		local function fightOf(behaviour)
			local command = (behaviour.post or 0) < -2 and SgoTeam.CMD.MOVE or SgoTeam.CMD.FIGHT
			for n = #world.orders, 1, -1 do
				local ORDER = world.orders[n]
				if ORDER.unit == behaviour.id and ORDER.commands[1] == command then
					return ORDER.params[1][1], ORDER.params[1][3]
				end
			end
		end

		local function fights() -- how many FIGHT
			return #M.ordersOf(SgoTeam.CMD.FIGHT)
		end

		local function near(behaviour, TARGET, radius) -- the last FIGHT of the unit is radius from TARGET (1 elmo)
			local x, z = fightOf(behaviour)
			return x ~= nil and math.abs(math.sqrt((x - TARGET.POS.x) ^ 2 + (z - TARGET.POS.z) ^ 2) - radius) < 1
		end

		local function called(units) -- how many units have a FIGHT
			local count = 0
			for _, behaviour in ipairs(units) do
				count = count + (fightOf(behaviour) and 1 or 0)
			end
			return count
		end

		local function lineOf(units, anchor) -- a line of the units, all at their places, fighting from frame 100
			local LINE = frontLine(0)
			LINE.anchor, LINE.MEMBERS, LINE.count, LINE.force = anchor or 0, {}, #units, 54 * #units
			for n, behaviour in ipairs(units) do
				behaviour.post = LINE.anchor
				behaviour.lineX, behaviour.lineZ = behaviour:Position()
				LINE.MEMBERS[n] = behaviour
			end
			militarytm.LINES[LINE.anchor] = LINE
			return LINE
		end

		local function hunt(units, TARGET) -- the units in a hunt (anchor -3, post at 600, 500) fighting TARGET
			militarytm.POST_X[-3], militarytm.POST_Z[-3] = 600, 500
			local HUNT = lineOf(units, -3)
			militarytm:lineCentre(HUNT)
			HUNT.fighting, HUNT.fightId = true, 99
			world.blobs.G[2] = TARGET
			militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = TARGET, 1
			militarytm:lineFight(HUNT, 100)
			return HUNT
		end

		before_each(function()
			militarytm.lineEnemySide = function(_, x, z) -- the enemy toward +z
				return x, z + 1000
			end
			LINE = frontLine(4)
			LINE.force = 216
			M.moveTo(list, 500, 500, 1, 1)
			M.moveTo(list, 560, 500, 2, 2)
			M.moveTo(list, 640, 500, 3, 3)
			M.moveTo(list, 700, 500, 4, 4)
			BLOB = M.newBlob(9, 700, 650, 1) -- a scout at the tip
			world.blobs.G[1] = BLOB
			militarytm:turnLine(LINE, 100)
		end)

		describe("the target is who is in contact now", function()
			it("a new blob closer in the fight: orders toward it", function()
				assert.equal(1, fights()) -- the scout: one unit, the closest
				local NEW = M.newBlob(10, 500, 600, 200)
				world.blobs.G[2] = NEW
				militarytm:turnLine(LINE, 110)
				assert.is_true(near(list[1], NEW, 144))
				assert.same({ 4, 4 }, { called(list), fights() }) -- all toward the new one: 301.5 needed, 216 there; the
				-- unit 4 already called, its place less than LINE_MOVE away: no new order
			end)

			it("the first blob gone and another in contact: orders", function()
				world.blobs.G[1] = M.newBlob(10, 500, 650, 60)
				militarytm:turnLine(LINE, 110)
				assert.is_true(near(list[1], world.blobs.G[1], 144))
				assert.is_true(LINE.fighting)
			end)

			it("the blob changes its name on the spot: no new order", function()
				world.blobs.G[1] = M.newBlob(10, 700, 650, 1)
				militarytm:turnLine(LINE, 110)
				assert.equal(1, fights())
			end)

			it("moved LINE_MOVE or less, no new order; more, a new one", function()
				BLOB.POS.x = 650
				militarytm:turnLine(LINE, 110)
				assert.equal(1, fights())
				BLOB.POS.x = 400
				militarytm:turnLine(LINE, 120)
				assert.equal(2, fights())
			end)

			it("a unit come in the fight is called as the others", function()
				BLOB.KNOWN.THREAT.G, BLOB.metal = 1000, 1000
				militarytm:turnLine(LINE, 110)
				assert.equal(4, called(list))
				local NEW = M.unit("armpw", 600, 400)
				list[5] = NEW
				NEW.post, LINE.count, LINE.MEMBERS[5] = 0, 5, NEW
				militarytm:turnLine(LINE, 120)
				assert.is_true(near(NEW, BLOB, 144))
			end)
		end)

		describe("how many", function()
			it("a scout: the closest enough, the others keep their places", function()
				assert.same({ 1, 0, 0, 0 }, {
					fightOf(list[4]) and 1 or 0,
					fightOf(list[1]) and 1 or 0,
					fightOf(list[2]) and 1 or 0,
					fightOf(list[3]) and 1 or 0,
				})
			end)

			it("an enemy stronger than the line: all of them", function()
				BLOB.KNOWN.THREAT.G = 1000
				militarytm:turnLine(LINE, 110)
				assert.equal(4, called(list))
			end)

			it("an enemy that grows: more units by the same rule, none goes back", function()
				BLOB.KNOWN.THREAT.G = 100 -- 150 needed: three
				militarytm:turnLine(LINE, 110)
				assert.equal(3, called(list))
				BLOB.KNOWN.THREAT.G = 1
				militarytm:turnLine(LINE, 120)
				assert.equal(3, called(list))
				assert.equal(3, fights())
			end)

			it("two targets: the closest to the line first, who is not needed there to the other", function()
				militarytm:endLineFight(LINE, "over", 105)
				world.orders = {}
				M.moveTo(list, 500, 300, 1, 3)
				M.moveTo(list, 3000, 300, 4, 4)
				local A, B = M.newBlob(11, 500, 600, 60), M.newBlob(12, 3000, 600, 1) -- 90 needed at A: two
				world.blobs.G[1], world.blobs.G[2] = A, B
				militarytm:turnLine(LINE, 200)
				assert.equal(2, militarytm.lineTargetCount)
				local atA = (near(list[1], A, 144) and 1 or 0)
					+ (near(list[2], A, 144) and 1 or 0)
					+ (near(list[3], A, 144) and 1 or 0)
				assert.same({ 2, true, 3 }, { atA, fightOf(list[4]) ~= nil, called(list) })
			end)
		end)

		describe("where", function()
			it("32 units in line, an attack on a tip: within their range (order 59: past the line too)", function()
				buildingstm.Line = function()
					return { 200, 1000, 2000 }, { 500, 500, 500 }, 3
				end
				local units = M.army(32)
				for n, behaviour in ipairs(units) do
					M.moveTo(units, 100 + 60 * n, 500, n, n)
					behaviour.lineX = nil
				end
				local BIG = lineOf(units)
				world.blobs.G[1] = M.newBlob(9, 2000, 650, 280) -- on the east tip: 420 needed, 8 units
				militarytm:turnLine(BIG, 200)
				assert.equal(8, called(units))
				for _, behaviour in ipairs(units) do
					local x, z = fightOf(behaviour)
					if x then
						assert.is_true(math.sqrt((x - 2000) ^ 2 + (z - 650) ^ 2) <= 180)
					end
				end
			end)

			it("a full arc: the next one LINE_SPACING farther", function()
				local units = M.army(12)
				M.moveTo(units, 600, 300)
				local TARGET = M.newBlob(20, 600, 700, 1000)
				hunt(units, TARGET)
				local first, second = 0, 0
				for _, behaviour in ipairs(units) do
					first = first + (near(behaviour, TARGET, 144) and 1 or 0)
					second = second + (near(behaviour, TARGET, 204) and 1 or 0)
				end
				assert.same({ 8, 4 }, { first, second }) -- a half circle of 144: 8 units 60 apart
			end)

			it("different ranges: different arcs", function()
				local units = M.army(2)
				units[3] = M.unit("armrock")
				M.moveTo(units, 600, 300)
				local TARGET = M.newBlob(20, 600, 700, 1000)
				hunt(units, TARGET)
				assert.same(
					{ true, true, true },
					{ near(units[1], TARGET, 144), near(units[2], TARGET, 144), near(units[3], TARGET, 380) }
				)
			end)

			it("no crossing: the places in the order of their angle around the target", function()
				local units = M.army(4)
				M.moveTo(units, 800, 300, 1, 1)
				M.moveTo(units, 500, 300, 2, 2)
				M.moveTo(units, 700, 300, 3, 3)
				M.moveTo(units, 600, 300, 4, 4)
				hunt(units, M.newBlob(20, 650, 700, 1000))
				local X = {}
				for n = 1, 4 do
					X[n] = fightOf(units[n])
				end
				assert.is_true(X[2] < X[4] and X[4] < X[3] and X[3] < X[1])
			end)

			it("no limit past the line (order 59): the front goes to its target; not the hunt (order 84)", function()
				BLOB.KNOWN.THREAT.G, BLOB.POS.x, BLOB.POS.z = 1000, 700, 1000 -- 500 past the line
				M.moveTo(list, 700, 900, 4, 4) -- in contact
				militarytm:turnLine(LINE, 110)
				local past = 0
				for n = 1, 4 do
					local _, z = fightOf(list[n])
					past = past + ((z and z > 600 + 1e-6) and 1 or 0)
				end
				assert.is_true(past > 0)
				local units = M.army(2)
				M.moveTo(units, 600, 300)
				local TARGET = M.newBlob(20, 600, 1000, 1000)
				buildingstm.Passed = function(_, _, z) -- our line at z 600
					return z < 600
				end
				hunt(units, TARGET)
				assert.same({ false, false }, { near(units[1], TARGET, 144), near(units[2], TARGET, 144) })
			end)
		end)

		-- order 61 (pandaro): the army back fights only within the range on the ground of its tower (armllt, 430, at
		-- 600, 400)
		describe("the army back", function()
			local function fightOn(BLOB, army) -- a new fight of the line on BLOB alone, the army in the state army
				local TOWER = M.newID()
				SgoTeam.place(world, TOWER, "armllt", 1, 600, 400)
				militarytm.army, militarytm.backTower = army, TOWER
				LINE.fighting, LINE.fightId, LINE.SEEN, LINE.targets, LINE.outside = true, 99, {}, 0, 0
				world.orders = {}
				militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = BLOB, 1
				militarytm:lineFight(LINE, 200)
			end

			it("a blob within the range of the tower calls", function()
				fightOn(M.newBlob(30, 600, 700, 1000), "back") -- 300 from the tower
				assert.same({ true, 0, 1 }, { called(list) > 0, LINE.outside, LINE.targets })
			end)

			it("a blob out of it calls nobody, counted in the line linefight", function()
				fightOn(M.newBlob(31, 600, 900, 1000), "back") -- 500 from the tower
				assert.same({ 0, 1, 0 }, { fights(), LINE.outside, LINE.targets })
				militarytm:endLineFight(LINE, "over", 260)
				assert.equal(1, #M.lines("linefight post=0 .* army=back outside=1$"))
			end)

			it("on the line, a blob far from the tower calls as before", function()
				fightOn(M.newBlob(31, 600, 900, 1000), "line")
				assert.same({ true, 0, 1 }, { called(list) > 0, LINE.outside, LINE.targets })
			end)
		end)

		it("writes the orders in the line linefight", function()
			world.blobs.G[1] = M.newBlob(10, 500, 650, 60)
			militarytm:turnLine(LINE, 130)
			militarytm:endLineFight(LINE, "over", 160)
			assert.equal(
				1,
				#M.lines("linefight post=0 units=4 metal=1 frames=60 .* orders=2 targets=2 gap=30 called=2 line=4")
			)
		end)
	end)

	describe("the push", function()
		local estimate, t2, static
		before_each(function()
			estimate, t2, static = 1.5, 0, 0
			militarytm.Estimate = function()
				return estimate
			end
			local tactictm = world.ai.tactictm or {}
			world.ai.tactictm = tactictm
			local Input = tactictm.Input
			tactictm.Input = function(self, name, ...)
				if name == "t2Building" then
					return t2
				end
				return Input(self, name, ...)
			end
			world.ai.threatam.ThreatParts = function()
				return static, 0
			end
			world.ai.builderstm.LIST = { { isCommander = true, ready = true } } -- order 59: who takes the spot
		end)

		-- order 52: the place and the radius of the repair of the push
		it(
			"its repair: behind the group by its longest range, its radius to the farthest unit; none out of it",
			function()
				postTurn()
				frontLine(4)
				M.moveTo(list, 1300, 300)
				M.moveTo(list, 1300, 200, 1, 1)
				M.moveTo(list, 1300, 400, 2, 2)
				world.frame = 10
				assert.is_nil(militarytm:PushRepair()) -- no push
				militarytm:pushStart(10) -- far from the gather point: it gathers
				world.frame = 11
				local x, z, radius, move = militarytm:PushRepair()
				assert.same({ 1300 - 180, 300, 150 }, { x, z, move })
				assert.is_true(math.abs(radius - math.sqrt(180 * 180 + 100 * 100)) < 0.01)
				militarytm:pushStart(10 + 600) -- it goes anyway
				assert.equal(5, pushed())
				M.moveTo(list, 1000, 300)
				world.frame = 12
				x, z, radius = militarytm:PushRepair() -- the line of the spot not made yet: the front line
				assert.same({ 1000 - 180, 300, 180 }, { x, z, radius })
				militarytm:pushEnd(nil, "taken", 13, 0)
				world.frame = 13
				assert.is_nil(militarytm:PushRepair())
				assert.equal(1, #M.lines("event=taken units=0 metal=0 killed=0 lost=0 estimate=0.00 repair=0"))
			end
		)

		-- order 67: the vote (5 in the cell 9, 6 in the cell 12, alike but for the distance)
		it("votes its target: of two spots alike the closer; tried only with its success over START", function()
			local LINE = frontLine(3)
			militarytm.Estimate = function(_, _, x)
				return x == 600 and estimate or 1.5
			end
			estimate = 1 -- not over START at 5: the next one
			local count, best = militarytm:pushVote(LINE)
			assert.same({ 2, 12 }, { count, best.i })
			estimate = 1.2
			count, best = militarytm:pushVote(LINE)
			assert.same({ 2, 9 }, { count, best.i })
			militarytm.Estimate = function()
				return 0.8
			end
			assert.same({ 2, nil, "estimate" }, { militarytm:pushVote(LINE) }) -- none tried
			PUSHABLE = {}
			assert.same({ 0 }, { militarytm:pushVote(LINE) })
		end)

		it("tries a target over 2 (1 - the boldness of the team), StartAt (order 75)", function()
			local LINE = frontLine(3)
			militarytm.Estimate = function(_, _, x)
				return x == 600 and estimate or 0.1
			end
			estimate, bold = 1.5, 0.2 -- StartAt 1.6
			assert.same({ 2, nil, "estimate" }, { militarytm:pushVote(LINE) })
			bold = 0.3 -- StartAt 1.4
			local count, best = militarytm:pushVote(LINE)
			assert.same({ 2, 9 }, { count, best.i })
			estimate, bold = 0.3, 0.9 -- StartAt 0.2
			count, best = militarytm:pushVote(LINE)
			assert.same({ 2, 9 }, { count, best.i })
			assert.near(0.2, militarytm:StartAt(), 1e-9)
		end)

		it(
			"starts with any units at the front, one too, the estimate at the spot over 1; not while T2 (order 53)",
			function()
				postTurn()
				M.moveTo(list, 700, 500) -- at the gather point already: it goes at once
				frontLine(1)
				estimate = 1
				militarytm:pushStart(100)
				assert.is_nil(pushed())
				t2, estimate = 1, 1.5 -- our advanced lab being built
				militarytm:pushStart(100)
				assert.is_nil(pushed())
				t2 = 0
				militarytm:pushStart(100)
				assert.same({ 5, "push" }, { pushed(), militarytm.army })
				assert.same({ 0, 0, 0, 0 }, posts())
				local GATHER =
					"push spot=5 x=600 z=600 event=gather units=1 metal=100 killed=0 lost=0 estimate=1.50 repair=0"
				assert.equal(1, #M.lines(GATHER))
				assert.equal(
					1,
					#M.lines("push spot=5 x=600 z=600 event=start units=1 metal=100 killed=0 lost=0 estimate=1.50")
				)
				PUSHABLE = { 6 }
				militarytm:pushStart(100) -- one at a time
				assert.equal(5, pushed())
			end
		)

		it("the army goes to its places by FIGHT, who goes to it by MOVE (orders 53, 85)", function()
			postTurn()
			militarytm.army = "push"
			setPush(5)
			frontLine(2)
			list[1].lineX = nil
			list[2].post, list[2].lineX = -2, nil
			local fights, moves = #M.ordersOf(SgoTeam.CMD.FIGHT), #M.ordersOf(SgoTeam.CMD.MOVE)
			militarytm:linePlace(list[1], 600, 700, 100)
			militarytm:linePlace(list[2], 700, 500, 100)
			assert.same({ fights + 1, moves + 1 }, { #M.ordersOf(SgoTeam.CMD.FIGHT), #M.ordersOf(SgoTeam.CMD.MOVE) })
		end)

		it(
			"gathers at the cell of the section closest to the spot: goes with 3 of 4 within 600, or after 20 s (order 42)",
			function()
				postTurn()
				local LINE = frontLine(4)
				M.moveTo(list, 2000, 2000)
				militarytm:pushStart(100)
				assert.is_nil(pushed())
				assert.same({ 700, 500 }, { militarytm.gatherX, militarytm.gatherZ })
				assert.equal(1, #M.lines("event=gather units"))
				local XS, ZS, points = militarytm:linePoints(LINE) -- the places of the front line: the gather point
				assert.same({ 700, 500, 1 }, { XS[1], ZS[1], points })
				M.moveTo(list, 700, 1099, 1, 2)
				militarytm:pushStart(150)
				assert.is_nil(pushed())
				M.moveTo(list, 700, 1099, 3, 3)
				militarytm:pushStart(200)
				assert.equal(5, pushed())
				assert.is_nil(militarytm.gatherX)
				assert.equal(1, #M.lines("event=gather units")) -- once
				setPush(nil)
				militarytm.army = "line" -- again, the units far: after 20 s it goes anyway
				frontLine(4)
				M.moveTo(list, 2000, 2000)
				militarytm:pushStart(1000)
				militarytm:pushStart(1000 + 599)
				assert.is_nil(pushed())
				militarytm:pushStart(1000 + 600)
				assert.equal(5, pushed())
			end
		)

		-- order 67: the vote again at every turn of the gather; order 59: T2
		it(
			"the gather falls with no target tried (estimate), no candidate (spots), a tower under ENTER, or T2",
			function()
				postTurn()
				frontLine(3)
				M.moveTo(list, 2000, 2000)
				militarytm:pushStart(100)
				assert.equal(5, gathering())
				estimate = 0.4
				militarytm:pushStart(300)
				assert.is_nil(militarytm.gatherX)
				local CANCEL =
					"push spot=5 x=600 z=600 event=cancel units=3 metal=300 killed=0 lost=0 estimate=0.40 repair=0 why=estimate"
				assert.equal(1, #M.lines(CANCEL))
				for _, case in ipairs({ "spots", "t2", "tower" }) do
					t2, PUSHABLE, estimate, static = 0, { 5 }, 1.5, 0
					militarytm:pushStart(400)
					assert.is_not_nil(militarytm.gatherX)
					if case == "spots" then
						PUSHABLE = {}
					elseif case == "t2" then
						t2 = 1
					else
						static = 100 -- an enemy tower, ENTER there (1.5 in the specs): it goes on
						militarytm:pushStart(450)
						assert.is_not_nil(militarytm.gatherX)
						estimate = 1.2 -- under ENTER, over START
					end
					militarytm:pushStart(500)
					assert.is_nil(militarytm.gatherX)
					if case ~= "tower" then
						assert.equal(1, #M.lines("event=cancel .*why=" .. case))
					end
				end
				assert.equal(1, #M.lines("event=cancel .*estimate=1.20 repair=0 why=estimate")) -- the tower
			end
		)

		it("writes why it does not start: when the reason changes, and every 15 seconds (order 40)", function()
			militarytm:pushStart(100)
			assert.equal(1, #M.lines("pushwait why=nofront units=0 fighting=no spots=0 estimate=0.00"))
			postTurn()
			frontLine(2)
			t2 = 1
			militarytm:pushStart(110)
			militarytm:pushStart(120) -- the same reason
			local LINE = "pushwait why=t2 units=2 fighting=no spots=2 estimate=1.50 defense=0 attack=0"
			assert.same({ 1, 1 }, { #M.lines(LINE), #M.lines("pushwait why=t2") })
			militarytm:pushStart(110 + 450)
			assert.equal(2, #M.lines("pushwait why=t2"))
			estimate = math.huge -- no enemy at the spot: written as 99
			militarytm:pushStart(600 + 450)
			assert.equal(1, #M.lines("pushwait why=t2 units=2 fighting=no spots=2 estimate=99.00"))
			t2, estimate = 0, 1
			militarytm:pushStart(1100)
			assert.equal(1, #M.lines("pushwait why=estimate units=2 fighting=no spots=2 estimate=1.00"))
			PUSHABLE = {}
			militarytm:pushStart(1110)
			assert.equal(1, #M.lines("pushwait why=spots units=2 fighting=no spots=0 estimate=0.00"))
		end)

		-- order 85 (pandaro: the reinforcements always to the main group); before (order 59) it waited on the line
		local function joinPush() -- the army pushes at 1200, 1200; the unit 4 new, at 300, 300
			postTurn()
			frontLine(3)
			militarytm:pushStart(100)
			PUSHABLE = {}
			M.moveTo(list, 1200, 1200, 1, 3)
			M.moveTo(list, 300, 300, 4, 4)
			list[4].post = nil -- out of the lab now
			postTurn()
			militarytm:turnLines(110)
			postTurn()
		end

		local function lastOrder(behaviour) -- the command and x, z of the last order of the unit
			for n = #world.orders, 1, -1 do
				local order = world.orders[n]
				if order.unit == behaviour.id then
					return { order.commands[1], order.params[1][1], order.params[1][3] }
				end
			end
		end

		it("keeps its spot when the mobile threat goes; a unit new goes to the army by MOVE, not the line", function()
			joinPush()
			assert.same({ 0, -2 }, militarytm.POSTS)
			assert.same({ 1200, 1200 }, { militarytm.POST_X[-2], militarytm.POST_Z[-2] })
			assert.same({ 0, 0, 0, -2 }, posts())
			militarytm:turnLines(120)
			assert.same({ SgoTeam.CMD.MOVE, 1200, 1200 }, lastOrder(list[4]))
			assert.same({ 3, 1 }, { militarytm.LINES[0].count, militarytm.LINES[-2].count }) -- not in the estimate
			assert.equal(1, #M.lines("join event=go unit=" .. list[4].id .. " def=armpw army=push x=300 z=300"))
		end)

		it("a unit new within LINE_MOVE of the army is of it, in its estimate, and fights as the others", function()
			joinPush()
			militarytm:turnLines(120)
			M.moveTo(list, 1200, 1060, 4, 4) -- 140 from the army
			postTurn()
			militarytm:turnLines(130)
			assert.same({ 0, 0, 0, 0 }, posts())
			assert.equal(
				1,
				#M.lines("join event=in unit=" .. list[4].id .. " def=armpw army=push x=1200 z=1060 frames=")
			)
			postTurn()
			militarytm:turnLines(140)
			assert.same({ 4, nil }, { militarytm.LINES[0].count, militarytm.LINES[-2] })
			assert.equal(SgoTeam.CMD.FIGHT, lastOrder(list[4])[1])
			militarytm:pushEnd(militarytm.LINES[0], "taken", 150, 0) -- the army on the line: no post to go to it
			postTurn()
			assert.same({ 0 }, militarytm.POSTS)
		end)

		-- order 53
		it("ends when our extractor and a tower that covers it are finished: its units mass again", function()
			postTurn()
			frontLine(3)
			militarytm:pushStart(100)
			local mex, tower = nil, nil ---@type boolean?, string?
			buildingstm.Extractor = function(_, k)
				if k == 5 and mex ~= nil then
					return 600, 600, mex
				end
			end
			world.ai.alliesam.TeamCovers = function(_, _, _, _, _, finished)
				return tower == "finished" or tower == "building" and not finished
			end
			world.spotStates[buildingstm.SPOTS[5]] = "enemy" -- an extractor of the enemy: the group destroys it
			postTurn()
			assert.equal(5, pushed())
			world.spotStates[buildingstm.SPOTS[5]], buildingstm.SPOT_STATE[5] = "ours", 600
			mex, tower = false, "building" -- under way
			postTurn()
			assert.equal(5, pushed())
			mex = true -- finished, the tower under way
			postTurn()
			assert.equal(5, pushed())
			tower = "finished"
			postTurn()
			assert.is_nil(pushed())
			assert.same({ 0, 0, 0, 0 }, posts())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=done"))
			PUSHABLE = { 6 }
			militarytm:pushStart(300) -- the next one at once (at its gather point already: it goes)
			assert.equal(6, pushed())
			buildingstm.SPOT_STATE[5], tower = 0, nil
			setPush(5) -- no tower comes: the extractor alone
			postTurn()
			assert.equal(2, #M.lines("push spot=5 x=600 z=600 event=done"))
		end)

		it("ends when an ally takes the spot (finished), or its success there falls under EXIT (order 67)", function()
			postTurn()
			frontLine(3)
			militarytm:pushStart(100)
			world.spotStates[buildingstm.SPOTS[5]] = "ally"
			postTurn()
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=done .* end=finished$"))
			world.spotStates[buildingstm.SPOTS[5]] = nil
			frontLine(3)
			militarytm:pushStart(200)
			estimate = 0.95 -- under START, over EXIT (0.9 in the specs): it goes on
			postTurn()
			assert.equal(5, pushed())
			estimate = 0.4
			postTurn()
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=exit .* end=exit$"))
			assert.equal(
				1,
				#M.lines(
					"event=exit .* est=%d+%.%d+ trust=1%.00 age=%d+ arrival=%-1%.0 seen=%a enemy=%d+ blobs=%d+ exitAt=%d%.%d+ cell"
				)
			)
			assert.equal(1, #M.lines("frontline from=push to=line why=svantaggio"))
		end)

		it("on its way it ends under 1 - the boldness of its target now, by the estimate without the trust", function()
			postTurn()
			frontLine(3)
			militarytm:pushStart(200)
			assert.equal(5, pushed())
			world.ages[9] = 600 * 30 -- the cell never seen: no trust, and no matter after the start
			-- order 72: the boldness of the target at every turn, with the signals and the estimate of now
			local SIGNALS = { mex = 1, advantage = 1, area = 1, cover = 1, tech = 0 }
			militarytm.lookBoldness = function()
				return false
			end
			militarytm.boldSignals = function(self)
				for name, value in pairs(SIGNALS) do
					self.BOLD[name] = value
				end
				return self.BOLD
			end
			militarytm.pushEstimate = function() -- 100 of enemies there: the target signal by the estimate
				return estimate, 100, 1
			end
			estimate = 0.3 -- target 0, boldness 0.8: exit under 0.2
			postTurn()
			assert.equal(5, pushed())
			assert.near(0.2, militarytm.PUSH.exitAt, 1e-9)
			SIGNALS.mex, SIGNALS.advantage, SIGNALS.area, SIGNALS.cover = 0, 0, 0, 0
			estimate = 2 -- target 0.5, boldness 0.1: exit under 0.9
			postTurn()
			assert.equal(5, pushed())
			assert.near(0.9, militarytm.PUSH.exitAt, 1e-9)
			estimate = 0.85 -- target 0, boldness 0: exit under 1
			postTurn()
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("event=exit .* exitAt=1%.00 cell"))
		end)

		it("after the start the target stays, another winning the vote or not (order 67)", function()
			postTurn()
			M.moveTo(list, 700, 500) -- at the gather point: it goes at once
			frontLine(3)
			local spotAt = 1.5
			militarytm.Estimate = function(_, _, x)
				return x == 600 and spotAt or 1.5
			end
			militarytm:pushStart(100)
			assert.equal(5, pushed())
			spotAt = 0.95 -- 6 would win now
			postTurn()
			militarytm:pushStart(200)
			assert.equal(5, pushed())
			assert.equal(0, #M.lines("event=switch"))
		end)

		-- order 72 (pandaro): the hold votes again; 5 in the cell 9, 6 in the cell 12, alike but for the distance
		it("arrived, it votes at every turn and goes from where it is to one tried with a higher vote", function()
			postTurn()
			M.moveTo(list, 700, 500) -- at the gather point: it goes at once
			local LINE = frontLine(3)
			militarytm:pushStart(100)
			assert.equal(5, pushed())
			LINE.x, LINE.z = SPOTS[6][1], SPOTS[6][2] -- 6 closer: its vote higher
			militarytm:pushStart(150) -- not arrived: no vote
			assert.equal(5, pushed())
			militarytm.pushArrived = true
			PUSHABLE = { 6 } -- its target among the candidates anyway
			assert.equal(2, (militarytm:pushVote(LINE)))
			assert.equal("mex", militarytm.KindOf(militarytm.PUSH_TARGET_AT[9]))
			PUSHABLE = { 5, 6 }
			local alliesam = world.ai.alliesam
			local List = alliesam.List
			alliesam.List = function(self, team, key) -- a building of ours under way in the cell 9
				return key == "UNFINISHED" and { { INDEX = 9 } } or List(self, team, key)
			end
			militarytm:pushStart(200)
			assert.equal(5, pushed())
			alliesam.List = List
			LINE.x, LINE.z = SPOTS[5][1], SPOTS[5][2] -- 5 closer: it stays
			militarytm:pushStart(250)
			assert.equal(5, pushed())
			assert.is_true(militarytm.pushArrived)
			LINE.x, LINE.z = SPOTS[6][1], SPOTS[6][2]
			militarytm:pushStart(300)
			assert.same({ 6, "push", false }, { pushed(), militarytm.army, militarytm.pushArrived })
			assert.is_nil(militarytm.gatherX)
			assert.equal(
				1,
				#M.lines("push spot=6 .* event=switch .* from=9 to=12 voteFrom=%d%.%d+ voteTo=%d%.%d+ cell=12")
			)
			assert.equal(1, #M.lines("pushvote event=switch .* winner=12"))
			assert.equal(0, #M.lines("frontline from=push"))
		end)

		-- order 56 (pandaro): a tower is no longer a ban, only when it is worth too much for us
		it("takes a spot an enemy tower covers with its success ENTER at least, else the next", function()
			local LINE = frontLine(3)
			world.ai.threatam.ThreatParts = function(_, _, i) -- a tower covers 5
				return i == world.grid:RawPosToIndex(600, 600) and 100 or 0, 0
			end
			militarytm.Estimate = function(_, _, x)
				return x == 600 and estimate or 1.2
			end
			estimate = 1.5
			local count, best = militarytm:pushVote(LINE)
			assert.same({ 2, 9 }, { count, best.i })
			estimate = 1.4 -- under ENTER at the tower: 6, no tower, over START
			count, best = militarytm:pushVote(LINE)
			assert.same({ 2, 12 }, { count, best.i })
		end)

		it("estimates the towers and the enemies there summed", function()
			local LINE = frontLine(3)
			militarytm.Estimate = nil
			local TOWER = M.newBlob(30, 700, 600, 100)
			TOWER.KNOWN.RANGE.G = 300
			world.blobs.STATIC[1], world.blobs.G[1] = TOWER, M.newBlob(31, 600, 650, 50)
			militarytm:Estimate(LINE, 600, 600)
			assert.equal(150, militarytm.FIGHT.enemy)
			assert.equal(100, militarytm:towerMetal(600, 600))
		end)

		it("goes first to the enemy tower that covers its spot, then to the spot", function()
			local TOWER = M.newBlob(30, 700, 600, 100)
			TOWER.KNOWN.RANGE.G = 300
			world.blobs.STATIC[1] = TOWER
			assert.same({ 700, 600 }, { militarytm:pushPoint(600, 600) })
			world.blobs.STATIC[1] = nil
			assert.same({ 600, 600 }, { militarytm:pushPoint(600, 600) })
		end)

		-- order 56 (pandaro): a push is weighed with scouts, lost ones too, never blind
		describe("its scout", function()
			local near, far ---@type table, table

			local function scout(x, z)
				local behaviour = M.unit("armflea", x, z)
				militarytm:addScout(behaviour)
				return behaviour
			end

			local function gather()
				postTurn()
				frontLine(3)
				M.moveTo(list, 2000, 2000)
				militarytm:pushStart(100)
				assert.equal(5, gathering())
			end

			it("the closest goes to the spot when the gather starts, and goes on in danger", function()
				near, far = scout(700, 700), scout(1500, 200)
				gather()
				assert.same(
					{ true, 600, 600, false },
					{ near.pushTrip, near.targetX, near.targetZ, far.pushTrip == true }
				)
				militarytm:scoutDanger(near, 150, "danger")
				assert.same({ true, "going" }, { near.pushTrip, militarytm.pushScoutState })
			end)

			it(
				"the push does not wait for it: it starts after the gather as before, and says what the scout saw",
				function()
					near = scout(700, 700)
					gather()
					militarytm:pushStart(100 + 20 * 30)
					assert.equal(5, pushed())
					assert.equal(1, #M.lines("event=start .* scout=no towers=0"))
				end
			)

			it("arrived, it saw the spot", function()
				near = scout(700, 700)
				gather()
				M.moveTo({ near }, 600, 600)
				militarytm:turnScouts(200)
				assert.same({ false, "arrived" }, { near.pushTrip == true, militarytm.pushScoutState })
				militarytm:pushStart(100 + 20 * 30)
				assert.equal(1, #M.lines("event=start .* scout=yes towers=0"))
			end)

			it("dead before it arrives", function()
				near = scout(700, 700)
				gather()
				militarytm:removeScout(near)
				militarytm:pushStart(100 + 20 * 30)
				assert.equal(1, #M.lines("event=start .* scout=dead towers=0"))
			end)

			it("none", function()
				gather()
				militarytm:pushStart(100 + 20 * 30)
				assert.equal(1, #M.lines("event=start .* scout=none towers=0"))
			end)
		end)

		it("arrives at its spot, and holds it once a minute (order 38)", function()
			setPush(5)
			local LINE = spotLine(3)
			militarytm:linePush(LINE, 1000)
			militarytm:linePush(LINE, 1000 + 1799)
			militarytm:linePush(LINE, 1000 + 1800)
			assert.equal(
				1,
				#M.lines("push spot=5 x=600 z=600 event=arrive units=3 metal=300 killed=0 lost=0 estimate=0.00")
			)
			assert.equal(
				1,
				#M.lines("push spot=5 x=600 z=600 event=hold units=3 metal=300 killed=0 lost=0 estimate=0.00")
			)
			-- order 70: the numbers of the last look at the target (none yet: -1; order 72, exitAt too)
			assert.equal(
				2,
				#M.lines(
					"event=%a+ .* est=%-1%.00 trust=%-1%.00 age=%-1 arrival=%-1%.0 seen=n enemy=%-1 blobs=%-1 exitAt=%-1%.00"
				)
			)
		end)

		-- order 53: the spot of the push a point of the line from its arrive to its end
		it("its spot is a point of the line from its first arrive to its end", function()
			local alliesam, team = world.ai.alliesam, militarytm.teamId
			local LINE = spotLine(3)
			militarytm:linePush(LINE, 1000) -- not the push: no point
			assert.is_nil(alliesam.PUSH_X[team])
			LINE.arriveFrame = nil
			setPush(5)
			militarytm:linePush(LINE, 1100)
			assert.same({ true, 600, 600 }, { militarytm.pushArrived, alliesam.PUSH_X[team], alliesam.PUSH_Z[team] })
			militarytm:pushEnd(LINE, "leave", 1200, 0)
			assert.same({ false, nil }, { militarytm.pushArrived, alliesam.PUSH_X[team] })
		end)

		-- order 59 (pandaro): one army, forward or back; order 60: back under EXIT (0.5; 0.9 in the specs, sgo_team.lua)
		it(
			"pushing, under EXIT in a fight for MIN_ENGAGE: the push ends, all back on the line by MOVE, the called too",
			function()
				postTurn()
				local LINE = frontLine(3)
				militarytm.army = "push"
				setPush(5)
				LINE.range, LINE.reach = 300, 300
				militarytm:LineHit(list[1], 2000) -- hit: it stays
				LINE.fighting, LINE.fightFrame, LINE.units, LINE.blobMetal, LINE.killed, LINE.lost =
					true, 2000, 3, 0, 0, 0
				militarytm:LineKill({ metalCost = 120 }, 300, 300) -- an enemy dead in its reach: killed by the push
				list[1].called = LINE.fightId
				estimate = 0.4
				assert.is_false(militarytm:armyFight(LINE, 2000 + militarytm.MIN_ENGAGE - 1))
				estimate = 0.95 -- between EXIT and 1: it fights
				assert.is_false(militarytm:armyFight(LINE, 2000 + militarytm.MIN_ENGAGE))
				assert.equal("push", militarytm.army)
				estimate = 0.4
				local moves = #M.ordersOf(SgoTeam.CMD.MOVE)
				assert.is_true(militarytm:armyFight(LINE, 2000 + militarytm.MIN_ENGAGE))
				assert.same({ "line", false }, { militarytm.army, LINE.fighting })
				assert.is_nil(pushed())
				assert.same({ 0, 0, 0, 0 }, posts())
				assert.equal(moves + 3, #M.ordersOf(SgoTeam.CMD.MOVE))
				assert.equal(
					1,
					#M.lines("push spot=5 x=600 z=600 event=leave units=3 metal=300 killed=120 lost=0 estimate=0.40")
				)
				assert.equal(1, #M.lines("frontline from=push to=line why=svantaggio units=3 estimate=0.40 tower=0"))
			end
		)

		-- order 68 (pandaro): the retreat by steps, in place of backPoint; the base at 300, 300
		describe("the steps back", function()
			local LINE, BLOB, A ---@type table, table, integer
			local function fight(frame)
				LINE.fighting, LINE.fightFrame = true, frame - militarytm.MIN_ENGAGE
				LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = 3, 0, 0, 0
			end
			local function enemyAt(x) -- the blob that follows, range 600, at x, 300
				BLOB.POS.x = x
			end

			before_each(function()
				postTurn()
				LINE = frontLine(3)
				LINE.x, LINE.z = 1300, 300 -- the army; the cell of the line closest to it 700, 500
				A = M.newID()
				SgoTeam.place(world, A, "armllt", 1, 700, 400) -- reaches the cell (430)
				BLOB = M.newBlob(40, 1900, 300, 100) -- 600 from the army
				BLOB.KNOWN.RANGE.G = 600
				world.blobs.G[1] = BLOB
			end)

			it("on the line under EXIT: stays while a tower reaches the line there, else a step", function()
				fight(2000)
				estimate = 0.95
				assert.is_false(militarytm:armyFight(LINE, 2000)) -- between EXIT and 1: it fights
				estimate = 0.4
				assert.is_false(militarytm:armyFight(LINE, 2000)) -- the tower: it stays
				assert.equal("line", militarytm.army)
				world.units[A].dead = true
				assert.is_true(militarytm:armyFight(LINE, 2000))
				-- range 600 + 100: 700 from the enemy, on the way to the base
				assert.same({ "back", 1200, 300, 0, false }, {
					militarytm.army,
					militarytm.backX,
					militarytm.backZ,
					militarytm.backTower,
					LINE.fighting,
				})
				assert.same({ 1200, 300 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
				assert.equal(1, #M.lines("frontline from=line to=back why=svantaggio units=3 estimate=0.40 tower=0"))
				assert.equal(1, #M.lines("backstep from=line x=1200 z=300 range=600 estimate=0.40 why=step"))
			end)

			-- order 86: the step never past the army
			it(
				"the enemy far from the army: the step as far from the base as the army, on the way to the enemy",
				function()
					world.units[A].dead = true
					LINE.x, LINE.z = 700, 600 -- 500 from the base; the step of the range at 1200, 300 is 900 from it
					fight(2000)
					estimate = 0.4
					assert.is_true(militarytm:armyFight(LINE, 2000))
					assert.near(800, militarytm.backX, 1e-6)
					assert.near(300, militarytm.backZ, 1e-6)
					assert.equal(1, #M.lines("backstep from=line .* range=600 estimate=0.40 why=army"))
				end
			)

			it("the army farther from the base than the step of the range: that step", function()
				LINE.x, LINE.z = 1200, 500 -- 922 from the base
				militarytm.backFrom = "line"
				local x, z, range, why = militarytm:stepPoint(LINE)
				assert.same({ 1200, 300, 600, "step" }, { x, z, range, why })
			end)

			it(
				"reached, still under EXIT: another step; over 1: it holds; at the middle of the base at most",
				function()
					world.units[A].dead = true
					fight(2000)
					estimate = 0.4
					militarytm:armyFight(LINE, 2000)
					LINE.x = 1200
					enemyAt(1500) -- they reach it
					fight(2200)
					estimate = 1.2 -- over 1: it holds there, once
					assert.is_false(militarytm:armyFight(LINE, 2200))
					assert.is_false(militarytm:armyFight(LINE, 2200))
					assert.equal(1, #M.lines("backstep from=line x=1200 z=300 range=600 estimate=1.20 why=hold"))
					assert.same({ "back", 1200 }, { militarytm.army, militarytm.backX })
					estimate = 0.4 -- under EXIT: the next step
					assert.is_true(militarytm:armyFight(LINE, 2200))
					assert.same({ 800, 300 }, { militarytm.backX, militarytm.backZ })
					assert.equal(1, #M.lines("frontline from=back to=back why=passo units=3 estimate=0.40"))
					assert.equal(1, #M.lines("backstep from=line x=800 z=300 range=600 estimate=0.40 why=step"))
					enemyAt(900) -- closer to the base than 700: the middle of the base
					fight(2400)
					assert.is_true(militarytm:armyFight(LINE, 2400))
					assert.same({ 300, 300 }, { militarytm.backX, militarytm.backZ })
					assert.equal(1, #M.lines("backstep from=line x=300 z=300 range=600 estimate=0.40 why=limit"))
					fight(2600)
					assert.is_false(militarytm:armyFight(LINE, 2600)) -- the last
					LINE.fighting, estimate = false, 1.5 -- back: no gather nor push
					militarytm:pushStart(2800)
					assert.is_nil(militarytm.gatherX)
					assert.equal(1, #M.lines("pushwait why=back"))
				end
			)

			it("a step a tower of ours reaches stands at it: it stays while the tower is alive", function()
				world.units[A].dead = true
				fight(2000)
				estimate = 0.4
				militarytm:armyFight(LINE, 2000)
				local B = M.newID()
				SgoTeam.place(world, B, "armllt", 1, 800, 200) -- reaches 800, 300
				enemyAt(1500)
				fight(2200)
				assert.is_true(militarytm:armyFight(LINE, 2200))
				assert.same({ 800, B }, { militarytm.backX, militarytm.backTower })
				fight(2400)
				assert.is_false(militarytm:armyFight(LINE, 2400))
				world.units[B].dead = true
				assert.is_true(militarytm:armyFight(LINE, 2400))
			end)

			it("after a push: steps toward the old line, never past it, then on the line", function()
				militarytm.army = "push"
				setPush(5)
				fight(2000)
				estimate = 0.4
				assert.is_true(militarytm:armyFight(LINE, 2000))
				assert.is_nil(pushed())
				assert.same({ "back", 1200, 300 }, { militarytm.army, militarytm.backX, militarytm.backZ })
				assert.equal(1, #M.lines("frontline from=push to=back why=svantaggio"))
				assert.equal(1, #M.lines("backstep from=push x=1200 z=300 range=600 estimate=0.40 why=step"))
				enemyAt(1200) -- the step at 500, 300 is past the line (700, 500): the line
				fight(2200)
				assert.is_true(militarytm:armyFight(LINE, 2200))
				assert.same({ "line", nil, 700, 500 }, {
					militarytm.army,
					militarytm.backX,
					militarytm.POST_X[0],
					militarytm.POST_Z[0],
				})
				assert.equal(1, #M.lines("backstep from=push x=700 z=500 range=600 estimate=0.40 why=limit"))
				assert.equal(1, #M.lines("frontline from=back to=line why=svantaggio"))
			end)
		end)

		-- order 86: an army with no unit does not stand back
		it("back, all its units dead: on the line, and a new unit has the post at the front", function()
			postTurn()
			militarytm.army, militarytm.backX, militarytm.backZ = "back", 500, 400
			militarytm.backFrom, militarytm.backTower, militarytm.backHold = "line", 7, true
			postTurn()
			militarytm:turnLines(100)
			assert.same({ "back", 500, 400 }, { militarytm.army, militarytm.POST_X[0], militarytm.POST_Z[0] })
			local dead = SQUAD.MEMBERS
			SQUAD.MEMBERS = {}
			postTurn()
			militarytm:turnLines(200)
			assert.equal("line", militarytm.army)
			assert.is_nil(militarytm.LINES[0])
			assert.is_nil(militarytm.backX)
			assert.is_nil(militarytm.backZ)
			assert.is_nil(militarytm.backFrom)
			assert.same({ 0, false }, { militarytm.backTower, militarytm.backHold })
			assert.equal(1, #M.lines("frontline from=back to=line why=vuoto units=0 estimate=0.00 tower=0"))
			dead[1].post = nil
			estimate = 0.5 -- no push
			SQUAD.MEMBERS = { dead[1] } -- the next turn, a new unit
			postTurn()
			militarytm:turnLines(300)
			assert.equal(0, dead[1].post)
			assert.same({ 700, 500 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
			assert.equal(1, militarytm.LINES[0].count)
			assert.equal(1, #M.lines("why=vuoto")) -- once
		end)

		-- order 54: the front where it would go now, not where it stood back
		it("back, quiet, over 1 at the front where it is now and where it stands: on the line", function()
			postTurn()
			local LINE = frontLine(3)
			LINE.x, LINE.z = 700, 500 -- where it stood back
			militarytm.army, militarytm.backX, militarytm.backZ = "back", 500, 400
			buildingstm.ClosestFront = function()
				return 1100, 500 -- the line moved
			end
			local AT = {}
			militarytm.Estimate = function(_, _, x, z)
				AT[#AT + 1] = { x, z }
				return x == 1100 and estimate or 1.5
			end
			estimate = 1.5
			LINE.contactFrame = 3000 - militarytm.QUIET_FRAMES + 1 -- a contact not long ago: it stays (order 42)
			assert.is_false(militarytm:armyFight(LINE, 3000))
			LINE.contactFrame = 0
			estimate = 0.8
			assert.is_false(militarytm:armyFight(LINE, 3000))
			assert.same({ { 1100, 500 }, { 500, 400 } }, AT)
			assert.same({ "back", 500, 400 }, { militarytm.army, militarytm.backX, militarytm.backZ })
			estimate = 1.5
			assert.is_true(militarytm:armyFight(LINE, 3000))
			assert.same({ 1100, 500, nil }, { militarytm.POST_X[0], militarytm.POST_Z[0], militarytm.backX })
			assert.equal("line", militarytm.army)
			assert.equal(1, #M.lines("frontline from=back to=line why=vantaggio units=3 estimate=1.50 tower=0"))
		end)

		it("no push while the army loses a fight, nor while T2: the gather falls, the push ends (order 59)", function()
			postTurn()
			local LINE = frontLine(3)
			M.moveTo(list, 2000, 2000) -- far from the gather point
			local fightAt = 0.95
			militarytm.Estimate = function(_, _, x)
				return x == 600 and 1.5 or fightAt -- the spot 5, else the fight at the middle of the line
			end
			LINE.fighting = true
			militarytm:pushStart(100)
			assert.is_nil(militarytm.gatherX)
			assert.equal(1, #M.lines("pushwait why=fight"))
			LINE.fighting = false
			militarytm:pushStart(200)
			assert.is_not_nil(militarytm.gatherX)
			LINE.fighting = true
			militarytm:pushStart(300) -- order 60: a fight between EXIT and 1 does not make the gather fall
			assert.is_not_nil(militarytm.gatherX)
			fightAt = 0.4 -- under EXIT it does
			militarytm:pushStart(300)
			assert.is_nil(militarytm.gatherX)
			assert.equal(1, #M.lines("event=cancel .* why=fight"))
			fightAt = 0.95
			LINE.fighting = false
			militarytm:pushStart(400)
			t2 = 1 -- the advanced lab starts while it gathers
			militarytm:pushStart(500)
			assert.is_nil(militarytm.gatherX)
			assert.equal(1, #M.lines("event=cancel .* why=t2"))
			t2 = 0
			militarytm:pushStart(600)
			militarytm:pushStart(600 + 600)
			assert.same({ 5, "push" }, { pushed(), militarytm.army })
			t2 = 1 -- and while it pushes
			postTurn()
			assert.same({ "line" }, { militarytm.army })
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=t2"))
			assert.equal(1, #M.lines("frontline from=push to=line why=t2"))
		end)

		-- order 60: the estimate at the spot again when it goes; order 67: the vote again while it gathers
		it("gathering, another target takes its place when it wins; none tried: the gather falls", function()
			postTurn()
			local LINE = frontLine(3)
			M.moveTo(list, 2000, 2000) -- far from the gather point
			local spotAt, otherAt = 1.5, 1.5
			militarytm.Estimate = function(_, _, x)
				return x == 600 and spotAt or otherAt
			end
			militarytm:pushStart(100)
			assert.equal(5, gathering())
			spotAt = 0.95 -- over EXIT, under START: 6 wins
			militarytm:pushStart(150)
			assert.equal(6, gathering())
			assert.equal(1, #M.lines("pushvote event=switch candidates=2 winner=12"))
			-- order 69: all the candidates once a minute, why not tried at the end
			assert.equal(1, #M.lines("pushall candidates=2 all="))
			assert.equal(1, #M.lines("pushall candidates=2 all=mex:%d+:[%d.:]+:y:%-;mex:%d+:[%d.:]+:y:%-$"))
			otherAt = 0.95
			militarytm:pushStart(100 + 600)
			assert.same({ nil, nil, "line" }, { pushed(), militarytm.gatherX, militarytm.army })
			assert.equal(1, #M.lines("push spot=6 .*event=cancel .* estimate=0.95 .*why=estimate"))
			assert.equal(3, LINE.count)
		end)

		it("no push with no builder to take the spot: an expander of level 1 or the commander, not fled", function()
			postTurn()
			M.moveTo(list, 700, 500)
			frontLine(3)
			local builderstm = world.ai.builderstm
			builderstm.LIST = { { isCommander = true, ready = true, home = 1 } } -- fled
			militarytm:pushStart(100)
			assert.equal(1, #M.lines("pushwait why=nobuilder"))
			builderstm.LIST = { { post = "expansion", ready = true, UNIT = world.DEFS[world.ids.armck] } }
			militarytm:pushStart(200)
			assert.equal(5, pushed())
		end)

		it("estimates a fight where its blob is, with the metal of the whole line (order 42)", function()
			local LINE = frontLine(3)
			LINE.blob = 9
			local BLOB = M.newBlob(9, 1200, 900, 100)
			world.blobs.G[1] = BLOB
			local AT = {}
			militarytm.Estimate = function(_, WHO, x, z, TARGET)
				AT = { WHO, x, z, TARGET }
				return 0.5
			end
			assert.equal(0.5, militarytm:fightEstimate(LINE))
			assert.same({ LINE, 1200, 900, BLOB }, AT)
			world.blobs.G[1] = nil -- the blob gone: at the middle of the line
			militarytm:fightEstimate(LINE)
			assert.same({ 300, 300 }, { AT[2], AT[3] })
		end)

		-- order 57-bis: a push always ends
		it("is dead when nobody goes to its spot, its line never made", function()
			setPush(5)
			militarytm:turnLines(3000)
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead units=0"))
		end)

		it("is dead when its group went all to the hunt", function()
			postTurn()
			setPush(5)
			SQUAD.MISSION = { name = "hunt" }
			militarytm:turnLines(3000)
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead"))
		end)

		it("arrives with its units spread, GATHER_SHARE of them within GATHER_REACH of the spot", function()
			local LINE = spotLine(4)
			LINE.placeX, LINE.placeZ = 1500, 1500 -- its middle far from its places
			setPush(5)
			M.moveTo(list, 2000, 2000)
			M.moveTo(list, 600, 900, 1, 2) -- 2 of 4 within 600: not there
			militarytm:linePush(LINE, 1000)
			assert.is_false(militarytm.pushArrived)
			M.moveTo(list, 600, 900, 1, 3) -- 3 of 4: there
			militarytm:linePush(LINE, 1001)
			assert.is_true(militarytm.pushArrived)
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=arrive units=4"))
		end)

		it("arrived, its spot free and no expander alive: it ends (nobuilder), the next target another", function()
			local builderstm = world.ai.builderstm
			builderstm.pushExpanderID = nil
			local EXPANDER = { ready = true, home = false, post = "expansion", UNIT = world.DEFS[world.ids.armck] }
			builderstm.LIST = { EXPANDER }
			postTurn()
			local FRONT = frontLine(3)
			setPush(5)
			militarytm.pushArrived = true
			world.frame = 20
			assert.is_not_nil(militarytm:PushRepair())
			militarytm:pushNoBuilder(20) -- an expander may go: it goes on
			assert.equal(5, pushed())
			builderstm.LIST = {}
			militarytm:pushNoBuilder(20)
			assert.is_nil(pushed())
			assert.is_nil(militarytm:PushRepair()) -- the commander and the rez back to their jobs at once
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=nobuilder"))
			builderstm.LIST = { EXPANDER }
			local count, best = militarytm:pushVote(FRONT)
			assert.same({ 2, 12 }, { count, best.i }) -- not the cell of 5
		end)

		it("writes the boldness once a minute, the vote looking at it between or not (order 67)", function()
			militarytm:boldnessLine(100)
			militarytm:lookBoldness(1900) -- the vote, in the same turn
			militarytm:boldnessLine(1900)
			militarytm:boldnessLine(2000)
			assert.equal(2, #M.lines("boldness mex="))
		end)

		-- order 72 (pandaro): the lab of level 3 being built stops the pushes again (t3 of order 62, gone in order 68)
		it("no push while our lab of level 3 is built (t3); the one going ends", function()
			postTurn()
			M.moveTo(list, 700, 500)
			frontLine(3)
			local building = 0
			world.ai.tactictm.T3Labs = function()
				return 1, building
			end
			militarytm:pushStart(100)
			assert.same({ 5, "push" }, { pushed(), militarytm.army })
			building = 1
			postTurn()
			assert.same({ "line" }, { militarytm.army })
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=t3 .* end=t3$"))
			assert.equal(1, #M.lines("frontline from=push to=line why=t3"))
			assert.equal("t3", militarytm:pushBlock(true))
			militarytm:pushStart(200)
			assert.is_nil(militarytm.gatherX)
			assert.equal(1, #M.lines("pushwait why=t3"))
			building = 0 -- finished: it goes on
			assert.is_nil(militarytm:pushBlock(true))
		end)

		-- order 62: one check, at the start and at the arrival (pushBuilder)
		it("only the commander with a builder of level 1 alive: no push", function()
			postTurn()
			M.moveTo(list, 700, 500)
			frontLine(3)
			local builderstm = world.ai.builderstm
			local T1 = { post = "eco", ready = true, UNIT = world.DEFS[world.ids.armck] }
			builderstm.LIST = { { isCommander = true, ready = true }, T1 }
			militarytm:pushStart(100)
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("pushwait why=nobuilder"))
		end)

		it("only the commander, no builder of level 1: it goes, and at the arrival it does not end", function()
			postTurn()
			M.moveTo(list, 700, 500)
			frontLine(3)
			local builderstm = world.ai.builderstm
			builderstm.pushExpanderID = nil
			builderstm.LIST = { { isCommander = true, ready = true } }
			militarytm:pushStart(100)
			assert.equal(5, pushed())
			militarytm.pushArrived = true
			militarytm:pushNoBuilder(200)
			assert.equal(5, pushed())
			assert.equal(0, #M.lines("event=nobuilder"))
		end)

		it("arrived, an expander on its way (pushExpanderID): it does not end", function()
			local builderstm = world.ai.builderstm
			builderstm.LIST = {}
			builderstm.pushExpanderID = 77
			setPush(5)
			militarytm.pushArrived = true
			militarytm:pushNoBuilder(20)
			assert.equal(5, pushed())
			builderstm.pushExpanderID = nil
		end)

		-- order 58: the post of the push is one at once, not only at the next lookPosts
		it("started, React between two Plans: its units keep the post of the push, and the push lives", function()
			postTurn()
			M.moveTo(list, 700, 500) -- at the gather point already: it goes at once
			frontLine(4)
			militarytm:pushStart(100) -- the end of the Plan
			assert.equal(5, pushed())
			militarytm:postSquad(SQUAD) -- React: the squad in contact
			assert.same({ 0, 0, 0, 0 }, posts())
			postTurn() -- the next Plan
			militarytm:turnLines(200)
			assert.same({ 0, 0, 0, 0 }, posts())
			assert.equal(5, pushed())
		end)

		it("is dead when its line has no unit left", function()
			setPush(5)
			local LINE = spotLine(0)
			LINE.turn = -1
			militarytm.LINES[0] = LINE
			militarytm:turnLines(3000)
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead"))
		end)
	end)
end)
