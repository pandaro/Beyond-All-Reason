---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- military_escort.lua (orders 36, 39, 42): the units of the squad that forms are the front line at the front post, the
-- cell of the section closest to the enemy, spread along the cells of the section; with no line, our building closest
-- to the enemy. The front group gathers, then pushes whole to the first spot of a push where its estimate is over 1, and
-- keeps it as its goal (order 53: whatever its units)
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO military_escort", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm, buildingstm ---@type table, table, table, table
	local SQUAD, list ---@type table, table
	local SPOTS ---@type table<integer, number[]> spot key -> x, z
	local PUSHABLE ---@type integer[] the spots of a push (BuildingsTM:PushSpots), the closest to the group first
	local fronts ---@type integer the front points of the line
	local bold ---@type number the boldness of the team now (ControlAM:BoldNow, order 75)
	local p ---@type number where every place is between the two sides (ControlAM:FootPart)
	--order 101: who may fire at x, z, by a spec: the metal of the enemy, of the alliance, of its towers and other teams
	local fireAt ---@type fun(x: number, z: number): number, number, number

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
		local T = tactictm.PUSH
		return T and T.SPOTS[1]
	end

	local function gathering() -- order 67: the first spot of the target of the gather, nil without one
		return tactictm.gatherX and tactictm.GATHER.SPOTS[1]
	end

	local function setPush(k) -- order 67: the army pushes to the spot k as the vote makes its target, nil: none
		tactictm.PUSH = k and M.spotTarget(k, SPOTS[k][1], SPOTS[k][2]) or nil
		if k then
			tactictm:pushNeeds(tactictm.PUSH)
		end
	end

	-- a squad of 4 armpw that forms at the base; spots 5 and 6, a line of two cells
	before_each(function()
		M = SgoTeam.military()
		world, militarytm, tactictm = M.world, M.militarytm, M.world.ai.tactictm
		world.ages = setmetatable({}, {
			__index = function()
				return 0
			end,
		}) -- seen now, trust 1 (order 71)
		buildingstm = world.ai.buildingstm
		world.ai.enemyam.STARTS = { [SgoTeam.ENEMY_TEAM] = world.starts[SgoTeam.ENEMY_TEAM] } -- as the engine says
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
		tactictm.Line = function()
			return XS, ZS, fronts
		end
		buildingstm.BaseCentre = function()
			return 300, 300
		end
		tactictm.enemyX, tactictm.enemyZ = 1500, 1500
		buildingstm.SPOTS = { [5] = { x = 600, z = 600 }, [6] = { x = 900, z = 600 } }
		buildingstm.SPOT_STATE = { [5] = 0, [6] = 0 }
		buildingstm.Extractor = function()
			return nil
		end
		tactictm.ClosestFront = function()
			return 700, 500, 0
		end
		tactictm.InLane = function() -- some places are out of the map
			return true
		end
		world.ai.builderstm.FACTION = { builder = "armck", mex = "armmex" }
		world.ai.controlam.BoldNow = function() -- order 75: StartAt 1, as START_ESTIMATE before
			return bold
		end
		bold, p = 0.5, 0.5 -- the army goes back under 0.5, is on the line again over 1
		fireAt = function()
			return 0, 0, 0
		end
		world.ai.controlam.FootPart = function()
			return p
		end
		world.ai.controlam.FoesAt = function(_, x, z)
			return (fireAt(x, z))
		end
		world.ai.controlam.MetalAt = function(_, x, z)
			local foes, ours = fireAt(x, z)
			return foes, ours
		end
		world.ai.controlam.SupportAt = function(_, x, z)
			local _, _, support = fireAt(x, z)
			return support
		end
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

	it(
		"the side of the enemy is the closest start of an enemy team alive (EnemyAM.STARTS), nothing without (orders 90, 95)",
		function()
			local enemyam = world.ai.enemyam
			world.ai.enemyam.STARTS = { [5] = { x = 900, z = 100 }, [6] = { x = 100, z = 900 } }
			assert.same({ 900, 100, 200 ^ 2 }, { enemyam:ClosestStart(700, 100) })
			assert.same({ 100, 900, 200 ^ 2 }, { enemyam:ClosestStart(100, 700) })
			world.ai.enemyam.DEAD = { [5] = true }
			assert.same({ 100, 900, 600 ^ 2 + 800 ^ 2 }, { enemyam:ClosestStart(700, 100) })
			world.ai.enemyam.DEAD[6] = true
			assert.is_nil(enemyam:ClosestStart(700, 100))
			world.ai.enemyam.DEAD = {}
			world.ai.enemyam.STARTS = {}
			assert.is_nil(enemyam:ClosestStart(100, 700))
		end
	)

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

	local function fire(foes, ours, support) -- the same at every place
		fireAt = function()
			return foes, ours, support or 0
		end
	end

	-- so, but on the line (the cells and the units may not share a place) much more enemy than the army
	local function fireHere(foes, ours)
		fireAt = function(x, z)
			for _, behaviour in ipairs(list) do
				local unitX, unitZ = behaviour:Position()
				if unitX == x and unitZ == z then
					return foes, ours, 0
				end
			end
			return 9999, 0, 0
		end
	end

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
			foeKilled = 0,
			foeLost = 0,
			hitMetal = 0,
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
			foeKilled = 0,
			foeLost = 0,
			hitMetal = 0,
			x = 650,
			z = 650,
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
			world.ai.enemyam.Side = function(_, x, z) -- the enemy toward +z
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
		end)

		it("sparse at the start: one unit on two cells, three cells for two units", function()
			local LINE = frontLine(1)
			list[1].lineX = nil
			militarytm:linePlaces(LINE, 100)
			assert.equal(700, list[1].lineX)
			LINE = frontLine(2)
			fronts = 3
			tactictm.Line = function()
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

		-- order 95, 26: an artillery widens neither the contact, nor the weights, nor the place behind the army; its place in
		-- a fight is at its own range, behind the others
		it("no wider with an artillery, that has its place in a fight behind the others", function()
			local LINE = frontLine(4)
			LINE.force = 216
			M.moveTo(list, 500, 500)
			militarytm:lineCentre(LINE)
			local reach, range = LINE.reach, LINE.range
			local behindX, behindZ = militarytm:Behind()
			local FAR = setmetatable(
				{ maxRange = 900, artillery = true, RANGE = { G = 900 } },
				{ __index = list[1].UNIT }
			)
			local gun = LINE.MEMBERS[4]
			gun.UNIT = FAR
			world.frame = world.frame + 1
			militarytm:lineCentre(LINE)
			assert.same({ reach, range }, { LINE.reach, LINE.range })
			local gunBehindX, gunBehindZ = militarytm:Behind()
			assert.same({ behindX, behindZ }, { gunBehindX, gunBehindZ })
			local BLOB = M.newBlob(9, 700, 500, 1000)
			world.blobs.G[1] = BLOB
			militarytm:lineEnemy(LINE)
			militarytm:lineFight(LINE, world.frame)
			assert.same({ 720, 144 }, { gun.fightRadius, LINE.MEMBERS[1].fightRadius })
		end)

		-- its place is out of the reach of the line: there it keeps the contact, with who it fights only
		it("an artillery alone goes to its place in the fight and stays there", function()
			local LINE = frontLine(1)
			LINE.force = 54
			local gun = LINE.MEMBERS[1]
			gun.UNIT = setmetatable({ maxRange = 1200, artillery = true }, { __index = gun.UNIT })
			M.moveTo(list, 500, 1200, 1, 1)
			gun.lineX, gun.lineZ = 500, 1200
			local BLOB = M.newBlob(9, 500, 1400, 10)
			world.blobs.G[1] = BLOB
			world.orders = {}
			local function turns(from, to)
				for frame = from, to, 30 do
					world.frame = frame
					militarytm:turnLine(LINE, frame)
					if gun.fightX then
						M.moveTo(list, gun.fightX, gun.fightZ, 1, 1)
					end
				end
			end
			turns(100, 1000)
			assert.is_true(LINE.fighting)
			assert.is_true(math.abs(BLOB.POS.z - gun.fightZ - 960) < 1)
			assert.is_true(960 > LINE.reach + BLOB.radius)
			assert.equal(1, #world.orders)
			world.blobs.G[1] = M.newBlob(10, 500, 1400, 10) -- another one, never in contact
			turns(1030, 1400)
			assert.is_false(LINE.fighting)
		end)

		it("the blobs it fights by their distance, the closest first; nothing written in them (order 93)", function()
			local LINE = frontLine(4)
			M.moveTo(list, 500, 500)
			militarytm:lineCentre(LINE)
			local MIDDLE, FAR, CLOSE =
				M.newBlob(9, 560, 500, 100), M.newBlob(10, 600, 500, 100), M.newBlob(11, 520, 500, 100)
			for n, BLOB in ipairs({ MIDDLE, FAR, CLOSE }) do
				world.blobs.G[n] = BLOB
			end
			assert.equal(CLOSE, militarytm:lineEnemy(LINE))
			assert.equal(3, militarytm.lineTargetCount)
			assert.same({ 11, 9, 10 }, {
				militarytm.LINE_TARGETS[1].id,
				militarytm.LINE_TARGETS[2].id,
				militarytm.LINE_TARGETS[3].id,
			})
			assert.same({ 400, 3600, 10000 }, militarytm.LINE_DISTANCES)
			for _, BLOB in ipairs(world.blobs.G) do
				assert.is_nil(BLOB.lineDistance)
			end
			world.blobs.G[3], world.blobs.G[2] = nil, nil
			assert.equal(MIDDLE, militarytm:lineEnemy(LINE))
			assert.equal(1, militarytm.lineTargetCount)
			assert.equal(1, #militarytm.LINE_TARGETS)
			assert.same({ 3600 }, militarytm.LINE_DISTANCES)
		end)

		it("only a blob in the lane of the team (order 43), and a fight ends when its blob leaves the lane", function()
			local LINE = frontLine(4)
			LINE.force = 216
			M.moveTo(list, 500, 500)
			militarytm:lineCentre(LINE)
			local BLOB = M.newBlob(9, 500 + LINE.reach - 1, 500, 100)
			world.blobs.G[1] = BLOB
			local lane = true
			tactictm.InLane = function()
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
	describe("the weights of the front line (order 50)", function()
		local range ---@type number the range of armpw, the width of the gaussians
		local LIST ---@type table[] the builders
		before_each(function()
			world.ai.enemyam.Side = function(_, x, z) -- the enemy toward +z
				return x, z + 1000
			end
			fronts = 4
			tactictm.Line = function()
				return { 150, 400, 650, 900 }, { 200, 200, 200, 200 }, fronts
			end
			range = list[1].UNIT.maxRange
			LIST = {}
			world.ai.builderstm.LIST = LIST
			world.ai.builderstm.InBase = function()
				return false
			end
			tactictm.InLane = function()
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
			LIST[2] = { id = 78, UNIT = { buildSpeed = 80 } }
			SgoTeam.fled(world, 78, true)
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
			tactictm.InLane = function() -- out of our lane: none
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
	end)

	-- order 56: the line turns toward who attacks it. armpw: 54 metal, range 180 (its arc at 144), engage 429; ENTER
	-- is 3
	describe("in a fight (order 56)", function()
		local LINE, BLOB ---@type table, table

		-- x, z of the last FIGHT of the unit, nil if none; of a unit on a leak its last MOVE (order 84: there never FIGHT)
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

		local function onLeak(units, TARGET) -- the units on a leak (anchor -3, post at 600, 500) fighting TARGET
			militarytm.POST_X[-3], militarytm.POST_Z[-3] = 600, 500
			local LEAK = lineOf(units, -3)
			militarytm:lineCentre(LEAK)
			LEAK.fighting, LEAK.fightId = true, 99
			world.blobs.G[2] = TARGET
			militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = TARGET, 1
			militarytm:lineFight(LEAK, 100)
			return LEAK
		end

		before_each(function()
			world.ai.enemyam.Side = function(_, x, z) -- the enemy toward +z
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

		-- order 88 (pandaro: who is beyond the line, and where it comes from); the way +z
		it("a unit beyond the line by its FIGHT, back; one still, the line back over it: the lines oltre", function()
			local lineZ = 500
			tactictm.Ahead = function(_, _, z)
				return z - lineZ
			end
			militarytm:overLook(100)
			M.moveTo(list, 700, 660, 4, 4)
			militarytm:overLook(110)
			M.moveTo(list, 700, 700, 4, 4)
			militarytm:overLook(120)
			M.moveTo(list, 700, 600, 4, 4)
			militarytm:overLook(140)
			local all = "unit=" .. list[4].id .. " def=armpw kind=army why=fight state=line post=0 job=%- "
			assert.equal(2, #M.lines(" oltre "))
			assert.equal(1, #M.lines("oltre event=out " .. all .. "depth=160 near=3 frames=0"))
			assert.equal(1, #M.lines("oltre event=in " .. all .. "depth=200 near=3 frames=30"))
			lineZ = 340 -- the line goes back
			militarytm:overLook(200)
			assert.equal(4, #M.lines("oltre event=out .* why=line .* frames=0"))
			militarytm:OverDead(list[1])
			assert.equal(1, #M.lines("oltre event=dead unit=" .. list[1].id .. " .* why=line .* depth=160 "))
		end)

		describe("the target is who is in contact now", function()
			it("a new blob closer in the fight: orders toward it", function()
				assert.equal(1, fights()) -- the scout: one unit, the closest
				local NEW = M.newBlob(10, 500, 600, 200)
				world.blobs.G[2] = NEW
				militarytm:turnLine(LINE, 110)
				assert.is_true(near(list[1], NEW, 144))
				assert.same({ 4, 4 }, { called(list), fights() }) -- all toward the new one: 603 needed, 216 there; the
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

			it("an antiair that is called does not fill the need: one more goes (order 95)", function()
				list[4].UNIT = setmetatable({ category = "antiair" }, { __index = list[4].UNIT }) -- the closest
				BLOB.KNOWN.THREAT.G = 36 -- 108 needed: two, and the antiair
				militarytm:turnLine(LINE, 110)
				assert.equal(3, called(list))
			end)

			it("an enemy that grows: more units by the same rule, none goes back", function()
				BLOB.KNOWN.THREAT.G = 50 -- 150 needed: three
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
				local A, B = M.newBlob(11, 500, 600, 30), M.newBlob(12, 3000, 600, 1) -- 90 needed at A: two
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
				tactictm.Line = function()
					return { 200, 1000, 2000 }, { 500, 500, 500 }, 3
				end
				local units = M.army(32)
				for n, behaviour in ipairs(units) do
					M.moveTo(units, 100 + 60 * n, 500, n, n)
					behaviour.lineX = nil
				end
				local BIG = lineOf(units)
				world.blobs.G[1] = M.newBlob(9, 2000, 650, 140) -- on the east tip: 420 needed, 8 units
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
				onLeak(units, TARGET)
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
				onLeak(units, TARGET)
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
				onLeak(units, M.newBlob(20, 650, 700, 1000))
				local X = {}
				for n = 1, 4 do
					X[n] = fightOf(units[n])
				end
				assert.is_true(X[2] < X[4] and X[4] < X[3] and X[3] < X[1])
			end)

			it("no limit past the line (order 59): the front goes to its target; not the leak (order 84)", function()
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
				tactictm.Ahead = function(_, _, z) -- our line at z 600
					return z - 600
				end
				onLeak(units, TARGET)
				assert.same({ false, false }, { near(units[1], TARGET, 144), near(units[2], TARGET, 144) })
			end)
		end)

		-- order 88 (the reviewer): the army back calls nobody
		it("back, no unit has a FIGHT, all keep their places", function()
			tactictm.army = "back"
			world.orders = {}
			militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = M.newBlob(30, 600, 700, 1000), 1
			LINE.fighting, LINE.fightId, LINE.SEEN = true, 99, {}
			for n = 1, 4 do
				list[n].lineX = nil
			end
			militarytm:lineFight(LINE, 200)
			assert.same({ 0, 4 }, { fights(), #M.ordersOf(SgoTeam.CMD.MOVE) })
			tactictm.army = "line"
			militarytm:lineFight(LINE, 210)
			assert.is_true(fights() > 0)
		end)

		-- order 88 (pandaro): out of a push no order beyond the line, here at z 500; way +z
		it("an enemy ahead of the line: no order beyond it but in a push", function()
			tactictm.wayX, tactictm.wayZ = 0, 1
			tactictm.Ahead = function(_, _, z)
				return z - 500
			end
			local function beyond(army) -- the orders with the point beyond the line, the army in the state army
				tactictm.army, world.orders = army, {}
				LINE.fighting, LINE.fightId, LINE.SEEN = true, 99, {}
				local FAR = M.newBlob(30, 600, 1000, 1000)
				militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = FAR, 1
				militarytm.backFrame = -1
				militarytm.POST_X[0], militarytm.POST_Z[0] = 600, 1000 -- the target of the push
				for n = 1, 4 do
					list[n].lineX, list[n].called = nil, nil
				end
				militarytm:lineFight(LINE, 200)
				local count = 0
				for _, ORDER in ipairs(world.orders) do
					count = count + (ORDER.params[1][3] > 650 and 1 or 0)
				end
				return count
			end
			assert.same({ 0, 0, 4 }, { beyond("line"), beyond("back"), beyond("push") })
			list[1].lineX = nil
			militarytm:linePlace(list[1], 600, 900, 300) -- of the push
			assert.equal(900, list[1].lineZ)
			tactictm.army, list[1].post, list[1].lineX = "line", -3, nil -- on a leak
			militarytm:linePlace(list[1], 600, 900, 300)
			assert.same({ 600, 500 }, { list[1].lineX, list[1].lineZ }) -- back onto the line
		end)

		-- order 95: the units chosen for a target with no order, by why
		it("counts in the line linefight who is refused, and why", function()
			tactictm.wayX, tactictm.wayZ = 0, 1
			tactictm.Ahead = function(_, _, z)
				return z - 500
			end
			local FAR = M.newBlob(30, 600, 1000, 1000)
			FAR.KNOWN.THREAT.G, world.blobs.G[1] = 1000, FAR -- all of them needed
			LINE.reach = 100
			local function refused(army, PUSH) -- the counts of a turn
				tactictm.army, tactictm.PUSH = army, PUSH
				LINE.asked, LINE.refusedLine, LINE.refusedFar, LINE.refusedStep, LINE.refusedBack = 0, 0, 0, 0, 0
				LINE.fighting, LINE.fightId, LINE.SEEN = true, 99, {}
				militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = FAR, 1
				militarytm.backFrame = -1
				for n = 1, 4 do
					list[n].lineX, list[n].called = nil, nil
				end
				militarytm:lineFight(LINE, 200)
				return { LINE.asked, LINE.refusedLine, LINE.refusedFar, LINE.refusedStep, LINE.refusedBack }
			end
			local near, far = { i = 5, x = 600, z = 1000, spotCount = 0 }, { i = 5, x = 600, z = 300, spotCount = 0 }
			assert.same({ 4, 4, 0, 0, 0 }, refused("line"))
			assert.same({ 0, 0, 0, 0, 4 }, refused("back"))
			assert.same({ 4, 0, 0, 0, 0 }, refused("push", near))
			assert.same({ 4, 0, 4, 0, 0 }, refused("push", far))
			list[1].stepUntil = 1e6
			assert.same({ 4, 0, 0, 1, 0 }, refused("push", near))
			LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = 4, 0, 0, 0
			militarytm:endLineFight(LINE, "over", 260)
			local refusals = "refused=line:0,far:0,step:1,back:0,weak:0,tower:0 out=0$"
			assert.equal(1, #M.lines("linefight .* army=push asked=4 " .. refusals))
			world.env.DebugGM.BLACKBOX = false
			assert.same({ 0, 0, 0, 0, 0 }, refused("line"))
			assert.same({ 0, 0, 0, 0, 0 }, refused("back"))
		end)

		-- order 95: on who hits a building or a builder of ours a called unit goes out of the line; the way +z, the line at 500
		describe("called on who hits our things", function()
			local HITTER ---@type table

			local function turn(frame) -- the counts of a turn: how many ordered beyond the line, and out, line, weak, tower
				world.orders = {}
				LINE.refusedLine, LINE.refusedWeak, LINE.refusedTower, LINE.out = 0, 0, 0, 0
				militarytm:lineFight(LINE, frame)
				local beyond = 0
				for _, ORDER in ipairs(world.orders) do
					beyond = beyond + (ORDER.params[1][3] > 650 and 1 or 0)
				end
				return { beyond, LINE.out, LINE.refusedLine, LINE.refusedWeak, LINE.refusedTower }
			end

			before_each(function()
				tactictm.wayX, tactictm.wayZ = 0, 1
				tactictm.Ahead = function(_, _, z)
					return z - 500
				end
				HITTER = M.newBlob(30, 600, 800, 216) -- as much as the four
				HITTER.hitsOurs = true
				world.blobs.G[1] = HITTER
				militarytm:endLineFight(LINE, "over", 110)
				LINE.fighting, LINE.fightId, LINE.SEEN = true, 99, {}
				militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = HITTER, 1
			end)

			it("the army on the line, at least even: to its range, through the gate, once", function()
				assert.same({ 4, 4, 0, 0, 0 }, turn(200))
				for n = 1, 4 do
					assert.is_true(near(list[n], HITTER, 144))
				end
				assert.equal(0, #M.lines(" gate "))
				assert.same({ 0, 4, 0, 0, 0 }, turn(210))
			end)

			it("nobody goes out on who hits nothing of ours, nor under even; who is out comes back", function()
				HITTER.hitsOurs = false
				assert.same({ 0, 0, 4, 0, 0 }, turn(200))
				HITTER.hitsOurs, HITTER.KNOWN.THREAT.G = true, 217
				assert.same({ 0, 0, 0, 4, 0 }, turn(210))
				HITTER.KNOWN.THREAT.G = 216
				assert.same({ 4, 4, 0, 0, 0 }, turn(220))
				HITTER.KNOWN.THREAT.G = 217
				assert.same({ 0, 0, 0, 4, 0 }, turn(230))
				assert.equal(4, #M.ordersOf(SgoTeam.CMD.MOVE))
			end)

			it("only the ones there count", function()
				M.moveTo(list, 600, -3000, 1, 1)
				militarytm:lineCentre(LINE)
				assert.same({ 0, 0, 0, 4, 0 }, turn(200))
			end)

			-- order 95, 26: at its place, out of the circle, it fires
			it("an artillery is there from its own range: the others do not come back", function()
				list[4].UNIT = setmetatable({ maxRange = 1200, artillery = true }, { __index = list[4].UNIT })
				militarytm:lineCentre(LINE)
				turn(200)
				assert.equal(3, LINE.out)
				M.moveTo({ list[4] }, list[4].fightX, list[4].fightZ)
				militarytm:lineCentre(LINE)
				turn(260)
				assert.same({ 3, 0 }, { LINE.out, LINE.refusedWeak })
			end)

			it("not while it gathers, comes back from a push or is back", function()
				tactictm.gatherX, tactictm.gatherZ = 600, 500
				assert.same({ 0, 0, 4, 0, 0 }, turn(200))
				tactictm.gatherX, tactictm.returning = nil, true
				assert.same({ 0, 0, 4, 0, 0 }, turn(210))
				tactictm.returning, tactictm.army = false, "back"
				assert.same({ 0, 0, 0, 0, 0 }, turn(220))
			end)

			it("not to a place under an enemy tower", function()
				world.ai.controlam.MetalAt = function(_, _, _, which) -- of the towers 10
					return which == "moving" and 5 or 15, 0
				end
				assert.same({ 0, 0, 0, 0, 4 }, turn(200))
			end)

			it("who a target before took and gave no place is free for it", function()
				local IDLE = M.newBlob(31, 600, 700, 1000)
				militarytm.LINE_TARGETS[1], militarytm.LINE_TARGETS[2], militarytm.lineTargetCount = IDLE, HITTER, 2
				world.blobs.G[1] = HITTER
				IDLE.POS.z = 1000
				assert.same({ 4, 4, 4, 0, 0 }, turn(200))
			end)

			it("a closer target that gives no place: no order again at the next turn", function()
				local IDLE = M.newBlob(31, 600, 1000, 1000)
				militarytm.LINE_TARGETS[1], militarytm.LINE_TARGETS[2], militarytm.lineTargetCount = IDLE, HITTER, 2
				world.blobs.G[1] = HITTER
				turn(200)
				assert.same({ 0, 4, 4, 0, 0 }, turn(230))
				assert.equal(0, #world.orders)
			end)

			it("who is out for one that stops comes back, though another lets units out", function()
				turn(200)
				local OTHER = M.newBlob(32, 640, 800, 1)
				HITTER.hitsOurs, HITTER.KNOWN.THREAT.G, OTHER.hitsOurs = false, 1, true
				world.blobs.G = { HITTER, OTHER }
				militarytm.LINE_TARGETS[1], militarytm.LINE_TARGETS[2], militarytm.lineTargetCount = HITTER, OTHER, 2
				turn(230)
				assert.equal(3, #M.ordersOf(SgoTeam.CMD.MOVE))
			end)

			it("the hitter needs one, the others out stay; it stops: all come back", function()
				turn(200)
				HITTER.KNOWN.THREAT.G = 1
				assert.same({ 0, 1, 0, 0, 0 }, turn(210))
				HITTER.hitsOurs = false
				turn(220)
				assert.equal(4, #M.ordersOf(SgoTeam.CMD.MOVE))
			end)
		end)

		it("writes the orders in the line linefight", function()
			world.blobs.G[1] = M.newBlob(10, 500, 650, 30)
			militarytm:turnLine(LINE, 130)
			militarytm:endLineFight(LINE, "over", 160)
			assert.equal(
				1,
				#M.lines("linefight post=0 units=4 metal=1 frames=60 .* orders=2 targets=2 gap=30 called=2 line=4")
			)
		end)
	end)

	describe("the push", function()
		local estimate, t2
		before_each(function()
			estimate, t2 = 1.5, 0
			militarytm.Estimate = function()
				return estimate
			end
			local labstm = world.ai.labstm
			local Input = labstm.Input
			labstm.Input = function(self, name, ...)
				if name == "t2Building" then
					return t2
				end
				return Input(self, name, ...)
			end
			world.ai.enemyam.ThreatParts = function()
				return 0, 0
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
				tactictm:pushStart(10) -- far from the gather point: it gathers
				world.frame = 11
				local x, z, radius, move = militarytm:PushRepair()
				assert.same({ 1300 - 180, 300, 150 }, { x, z, move })
				assert.is_true(math.abs(radius - math.sqrt(180 * 180 + 100 * 100)) < 0.01)
				M.moveTo(list, 700, 500) -- at the gather point: it goes
				tactictm:pushStart(10 + 600)
				assert.equal(5, pushed())
				M.moveTo(list, 1000, 300)
				world.frame = 12
				x, z, radius = militarytm:PushRepair() -- the line of the spot not made yet: the front line
				assert.same({ 1000 - 180, 300, 180 }, { x, z, radius })
				tactictm:pushEnd(nil, "taken", 13, 0)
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
			local count, best = tactictm:pushVote(LINE)
			assert.same({ 2, 12 }, { count, best.i })
			estimate = 1.2
			count, best = tactictm:pushVote(LINE)
			assert.same({ 2, 9 }, { count, best.i })
			militarytm.Estimate = function()
				return 0.8
			end
			assert.same({ 2, nil, "estimate" }, { tactictm:pushVote(LINE) }) -- none tried
			PUSHABLE = {}
			assert.same({ 0 }, { tactictm:pushVote(LINE) })
		end)

		it("tries a target over 2 (1 - the boldness of the team), StartAt (order 75)", function()
			local LINE = frontLine(3)
			militarytm.Estimate = function(_, _, x)
				return x == 600 and estimate or 0.1
			end
			estimate, bold = 1.5, 0.2 -- StartAt 1.6
			assert.same({ 2, nil, "estimate" }, { tactictm:pushVote(LINE) })
			bold = 0.3 -- StartAt 1.4
			local count, best = tactictm:pushVote(LINE)
			assert.same({ 2, 9 }, { count, best.i })
			estimate, bold = 0.3, 0.9 -- StartAt 0.2
			count, best = tactictm:pushVote(LINE)
			assert.same({ 2, 9 }, { count, best.i })
			assert.near(0.2, tactictm:StartAt(), 1e-9)
		end)

		it(
			"starts with any units at the front, one too, the estimate at the spot over 1; not while T2 (order 53)",
			function()
				postTurn()
				SQUAD.MEMBERS = { list[1] } -- all the army of the team
				M.moveTo(list, 700, 500) -- at the gather point already: it goes at once
				frontLine(1)
				estimate = 1
				tactictm:pushStart(100)
				assert.is_nil(pushed())
				t2, estimate = 1, 1.5 -- our advanced lab being built
				tactictm:pushStart(100)
				assert.is_nil(pushed())
				t2 = 0
				tactictm:pushStart(100)
				assert.same({ 5, "push" }, { pushed(), tactictm.army })
				local GATHER =
					"push spot=5 x=600 z=600 event=gather units=1 metal=100 killed=0 lost=0 estimate=1.50 repair=0"
				assert.equal(1, #M.lines(GATHER))
				assert.equal(
					1,
					#M.lines("push spot=5 x=600 z=600 event=start units=1 metal=100 killed=0 lost=0 estimate=1.50")
				)
				PUSHABLE = { 6 }
				tactictm:pushStart(100) -- one at a time
				assert.equal(5, pushed())
			end
		)

		it("the army goes to its places by FIGHT, who waits on the line by MOVE (orders 53, 88)", function()
			postTurn()
			tactictm.army = "push"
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
			"gathers at the cell of the section closest to the spot: goes with 3 of 4 within 600, never before (orders 42, 88)",
			function()
				postTurn()
				local LINE = frontLine(4)
				M.moveTo(list, 2000, 2000)
				tactictm:pushStart(100)
				assert.is_nil(pushed())
				assert.same({ 700, 500 }, { tactictm.gatherX, tactictm.gatherZ })
				assert.equal(1, #M.lines("event=gather units"))
				local XS, ZS, points = militarytm:linePoints(LINE) -- the places of the front line: the gather point
				assert.same({ 700, 500, 1 }, { XS[1], ZS[1], points })
				M.moveTo(list, 700, 1099, 1, 2)
				tactictm:pushStart(150)
				assert.is_nil(pushed())
				M.moveTo(list, 700, 1099, 3, 3)
				tactictm:pushStart(200)
				assert.equal(5, pushed())
				assert.is_nil(tactictm.gatherX)
				assert.equal(1, #M.lines("event=gather units")) -- once
				setPush(nil)
				tactictm.army = "line" -- again, the units far: not after a minute either
				frontLine(4)
				M.moveTo(list, 2000, 2000)
				tactictm:pushStart(1000)
				tactictm:pushStart(1000 + 1800)
				assert.is_nil(pushed())
				assert.is_not_nil(tactictm.gatherX)
			end
		)

		it("a big army at its places in the row of the gather, wider than GATHER_REACH: it goes (order 95)", function()
			list = M.army(30)
			postTurn()
			local LINE = frontLine(30)
			M.moveTo(list, 2000, 2000)
			tactictm:pushStart(100)
			assert.same({ 700, 500 }, { tactictm.gatherX, tactictm.gatherZ })
			militarytm:linePlaces(LINE, 100)
			for n, behaviour in ipairs(list) do
				M.moveTo(list, behaviour.lineX + 1000, behaviour.lineZ + 1000, n, n) -- in its row, on the way
			end
			tactictm:pushStart(150)
			assert.is_nil(pushed())
			for n, behaviour in ipairs(list) do
				M.moveTo(list, behaviour.lineX, behaviour.lineZ, n, n)
			end
			assert.is_false(tactictm:gathered(LINE, 700, 500)) -- fewer than 23 within 600
			tactictm:pushStart(200)
			assert.equal(5, pushed())
		end)

		it("writes at the start the estimate of now, not the one of the start of the gather", function()
			postTurn()
			frontLine(4)
			M.moveTo(list, 2000, 2000)
			estimate = 1.5
			tactictm:pushStart(100)
			assert.equal(1, #M.lines("push spot=5 .* event=gather .* estimate=1.50"))
			estimate = 2.5
			M.moveTo(list, 700, 500)
			tactictm:pushStart(200)
			assert.equal(5, pushed())
			assert.equal(1, #M.lines("push spot=5 .* event=start .* estimate=2.50"))
			assert.equal(1, #M.lines("frontline .*estimate=2.50"))
		end)

		-- order 88 (pandaro): they go and come back all together; the way +x, our line at x 700
		describe("all together", function()
			local LINE ---@type table

			before_each(function()
				tactictm.wayX, tactictm.wayZ = 1, 0
				tactictm.Ahead = function(_, x)
					return x - 700
				end
				world.ai.enemyam.LIST = {}
				postTurn()
				LINE = frontLine(4)
			end)

			local function middle(x, z) -- the middle of the army there, a fast unit (the first) already ahead of it
				LINE.x, LINE.z, LINE.reach = x, z, 300
			end

			local function place(x, z) -- the unit 1 to its place x, z: where it was sent, nil if it had no new order
				local before = #world.orders
				militarytm:linePlace(list[1], x, z, 100)
				local ORDER = world.orders[before + 1]
				return ORDER and { ORDER.params[1][1], ORDER.params[1][3] }
			end

			it("on the way to the target: the fast one stops, and goes on once the middle is there", function()
				setPush(5)
				tactictm.PUSH.x, tactictm.PUSH.z = 3000, 500
				tactictm.army = "push"
				middle(1000, 500)
				M.moveTo(list, 1550, 500, 1, 1) -- 550 ahead of it: it goes on
				list[1].lineX = nil
				assert.same({ 3000, 500 }, place(3000, 500))
				M.moveTo(list, 1650, 500, 1, 1) -- 650
				assert.same({ 1650, 500 }, place(3000, 500))
				middle(1500, 500) -- not there yet
				assert.is_nil(place(3000, 500))
				world.blobs.G[1] = M.newBlob(9, 1800, 500, 100) -- in contact: it goes
				assert.same({ 3000, 500 }, place(3000, 500))
				world.blobs.G[1] = nil
				middle(1000, 500)
				assert.same({ 1650, 500 }, place(3000, 500))
				middle(1650, 500)
				assert.same({ 3000, 500 }, place(3000, 500))
			end)

			it("on the way to the target, under a tower it does not stand still (order 95)", function()
				setPush(5)
				tactictm.PUSH.x, tactictm.PUSH.z, tactictm.army = 1000, 500, "push"
				middle(100, 500)
				M.moveTo(list, 750, 500, 1, 1)
				list[1].lineX = nil
				assert.same({ 750, 500 }, place(1000, 500))
				world.threat[world.grid:RawPosToIndex(750, 500)] = 100
				assert.same({ 1000, 500 }, place(1000, 500))
			end)

			it(
				"back: the places of the line at once; the fast one goes only across till the middle is there",
				function()
					setPush(5)
					tactictm.army = "push"
					middle(2000, 500)
					M.moveTo(list, 2000, 500)
					world.orders = {}
					tactictm:pushEnd(LINE, "done", 100, 1)
					assert.is_true(tactictm.returning)
					assert.equal("rientro", tactictm:pushBlock(true))
					local XS = {}
					for n, ORDER in ipairs(world.orders) do
						XS[n] = ORDER.params[1][1]
					end
					table.sort(XS)
					assert.equal(4, #XS)
					assert.is_true(XS[1] < 550 and XS[4] > 650) -- on both cells (500 and 700), not one point
					M.moveTo(list, 1800, 500, 1, 1) -- 200 farther back than the middle
					assert.same({ 1800, 900 }, place(700, 900))
					world.ai.enemyam.LIST = { { x = 1900, z = 500, UNIT = { RANGE = { G = 300 }, mtype = "bot" } } }
					assert.same({ 700, 900 }, place(700, 900)) -- a known enemy may fire at it: it does not wait
					world.ai.enemyam.LIST = {}
					assert.same({ 1800, 900 }, place(700, 900))
					middle(1790, 500)
					assert.same({ 700, 900 }, place(700, 900))
					M.moveTo(list, 800, 500) -- the middle on the line: the way back is over
					militarytm:turnLine(LINE, 200)
					assert.is_false(tactictm.returning)
				end
			)

			it("half of the army on a leak: no gather (sparsi)", function()
				LINE = frontLine(2)
				LINE.force = 108
				tactictm:pushStart(100)
				assert.is_nil(tactictm.gatherX)
				assert.equal(1, #M.lines("pushwait why=sparsi units=2"))
			end)

			it("the wounded are of the army too", function()
				LINE = frontLine(4)
				LINE.force = 216
				assert.is_false(tactictm:armySparse())
				militarytm.WOUNDED = { { UNIT = { mtype = "bot", metalCost = 5000 } } }
				assert.is_true(tactictm:armySparse())
				militarytm.WOUNDED[1].support = true
				assert.is_false(tactictm:armySparse())
			end)
		end)

		-- order 67: the vote again at every turn of the gather; order 59: T2
		it("the gather falls with no target tried (estimate), no candidate (spots), or T2", function()
			postTurn()
			frontLine(3)
			M.moveTo(list, 2000, 2000)
			tactictm:pushStart(100)
			assert.equal(5, gathering())
			estimate = 0.4
			tactictm:pushStart(300)
			assert.is_nil(tactictm.gatherX)
			local CANCEL =
				"push spot=5 x=600 z=600 event=cancel units=3 metal=300 killed=0 lost=0 estimate=0.40 repair=0 why=estimate"
			assert.equal(1, #M.lines(CANCEL))
			for _, case in ipairs({ "spots", "t2" }) do
				t2, PUSHABLE, estimate = 0, { 5 }, 1.5
				tactictm:pushStart(400)
				assert.is_not_nil(tactictm.gatherX)
				if case == "spots" then
					PUSHABLE = {}
				else
					t2 = 1
				end
				tactictm:pushStart(500)
				assert.is_nil(tactictm.gatherX)
				assert.equal(1, #M.lines("event=cancel .*why=" .. case))
			end
		end)

		it("writes why it does not start: when the reason changes, and every 15 seconds (order 40)", function()
			tactictm:pushStart(100)
			assert.equal(1, #M.lines("pushwait why=nofront units=0 fighting=no spots=0 estimate=0.00"))
			postTurn()
			frontLine(2)
			t2 = 1
			tactictm:pushStart(110)
			tactictm:pushStart(120) -- the same reason
			local LINE = "pushwait why=t2 units=2 fighting=no spots=2 estimate=1.50 defense=0 attack=0"
			assert.same({ 1, 1 }, { #M.lines(LINE), #M.lines("pushwait why=t2") })
			tactictm:pushStart(110 + 450)
			assert.equal(2, #M.lines("pushwait why=t2"))
			estimate = math.huge -- no enemy at the spot: written as 99
			tactictm:pushStart(600 + 450)
			assert.equal(1, #M.lines("pushwait why=t2 units=2 fighting=no spots=2 estimate=99.00"))
			t2, estimate = 0, 1
			tactictm:pushStart(1100)
			assert.equal(1, #M.lines("pushwait why=estimate units=2 fighting=no spots=2 estimate=1.00"))
			PUSHABLE = {}
			tactictm:pushStart(1110)
			assert.equal(1, #M.lines("pushwait why=spots units=2 fighting=no spots=0 estimate=0.00"))
		end)

		-- order 88 (the reviewer): the units new while the army pushes wait on the line, and go with the next push
		it("a unit new while the army pushes goes on the line by MOVE, and is of the army after the push", function()
			postTurn()
			frontLine(3)
			tactictm:pushStart(100)
			PUSHABLE = {}
			M.moveTo(list, 1200, 1200, 1, 3)
			M.moveTo(list, 300, 300, 4, 4)
			list[4].post = nil -- out of the lab now
			postTurn()
			assert.same({ 0, -2 }, militarytm.POSTS)
			assert.same({ 0, 0, 0, -2 }, posts())
			militarytm:turnLines(120)
			local last = nil
			for _, ORDER in ipairs(world.orders) do
				last = ORDER.unit == list[4].id and ORDER or last
			end
			assert.same(
				{ SgoTeam.CMD.MOVE, 700, 500 },
				{ last.commands[1], last.params[1][1], last.params[1][3] } -- the cell closest to the enemy
			)
			assert.same({ 3, 1 }, { militarytm.LINES[0].count, militarytm.LINES[-2].count }) -- not in the estimate
			tactictm:pushEnd(militarytm.LINES[0], "taken", 150, 0)
			postTurn()
			assert.same({ { 0 }, { 0, 0, 0, 0 } }, { militarytm.POSTS, posts() })
		end)

		-- order 53
		it("ends when our extractor and a tower that covers it are finished: its units mass again", function()
			postTurn()
			frontLine(3)
			tactictm:pushStart(100)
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
			tactictm:pushStart(300) -- the next one at once (at its gather point already: it goes)
			assert.equal(6, pushed())
			buildingstm.SPOT_STATE[5], tower = 0, nil
			setPush(5) -- no tower comes: the extractor alone
			postTurn()
			assert.equal(2, #M.lines("push spot=5 x=600 z=600 event=done"))
		end)

		it("ends when an ally takes the spot (finished), or its success there falls under EXIT (order 67)", function()
			postTurn()
			frontLine(3)
			tactictm:pushStart(100)
			world.spotStates[buildingstm.SPOTS[5]] = "ally"
			postTurn()
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=done .* end=finished$"))
			world.spotStates[buildingstm.SPOTS[5]] = nil
			frontLine(3)
			tactictm:pushStart(200)
			estimate = 0.95 -- under START, over EXIT (0.5): it goes on
			postTurn()
			assert.equal(5, pushed())
			estimate = 0.4
			fire(1000, 400)
			postTurn()
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=exit .* end=exit$"))
			assert.equal(
				1,
				#M.lines(
					"event=exit .* est=%d+%.%d+ trust=1%.00 age=%d+ arrival=%-1%.0 seen=%a enemy=%d+ blobs=%d+ exitAt=%d%.%d+ cell"
				)
			)
			assert.equal(1, #M.lines("frontline from=push to=back why=svantaggio"))
		end)

		it("on its way it ends under 1 - the boldness of its target now, by the estimate without the trust", function()
			postTurn()
			frontLine(3)
			tactictm:pushStart(200)
			assert.equal(5, pushed())
			world.ages[9] = 600 * 30 -- the cell never seen: no trust, and no matter after the start
			-- order 72: the boldness of the target at every turn, with the signals and the estimate of now
			local SIGNALS = { mex = 1, advantage = 1, area = 1, cover = 1, tech = 0 }
			world.ai.controlam.MakeBold = function(self, teamId)
				local BOLD = self:BoldOf(teamId)
				for name, value in pairs(SIGNALS) do
					BOLD[name] = value
				end
				return BOLD
			end
			tactictm.pushEstimate = function() -- 100 of enemies there: the target signal by the estimate
				return estimate, 100, 1
			end
			estimate = 0.3 -- target 0, boldness 0.8: exit under 0.2
			postTurn()
			assert.equal(5, pushed())
			assert.near(0.2, tactictm.PUSH.exitAt, 1e-9)
			SIGNALS.mex, SIGNALS.advantage, SIGNALS.area, SIGNALS.cover = 0, 0, 0, 0
			estimate = 2 -- target 0.5, boldness 0.1: exit under 0.9
			postTurn()
			assert.equal(5, pushed())
			assert.near(0.9, tactictm.PUSH.exitAt, 1e-9)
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
			tactictm:pushStart(100)
			assert.equal(5, pushed())
			spotAt = 0.95 -- 6 would win now
			postTurn()
			tactictm:pushStart(200)
			assert.equal(5, pushed())
			assert.equal(0, #M.lines("event=switch"))
		end)

		-- order 72 (pandaro): the hold votes again; 5 in the cell 9, 6 in the cell 12, alike but for the distance
		it("arrived, it votes at every turn and goes from where it is to one tried with a higher vote", function()
			postTurn()
			M.moveTo(list, 700, 500) -- at the gather point: it goes at once
			local LINE = frontLine(3)
			tactictm:pushStart(100)
			assert.equal(5, pushed())
			LINE.x, LINE.z = SPOTS[6][1], SPOTS[6][2] -- 6 closer: its vote higher
			tactictm:pushStart(150) -- not arrived: no vote
			assert.equal(5, pushed())
			tactictm.pushArrived = true
			PUSHABLE = { 6 } -- its target among the candidates anyway
			assert.equal(2, (tactictm:pushVote(LINE)))
			assert.equal("mex", tactictm.KindOf(tactictm.PUSH_TARGET_AT[9]))
			PUSHABLE = { 5, 6 }
			local alliesam = world.ai.alliesam
			local List = alliesam.List
			alliesam.List = function(self, team, key) -- a building of ours under way in the cell 9
				return key == "UNFINISHED" and { { INDEX = 9 } } or List(self, team, key)
			end
			tactictm:pushStart(200)
			assert.equal(5, pushed())
			alliesam.List = List
			LINE.x, LINE.z = SPOTS[5][1], SPOTS[5][2] -- 5 closer: it stays
			tactictm:pushStart(250)
			assert.equal(5, pushed())
			assert.is_true(tactictm.pushArrived)
			LINE.x, LINE.z = SPOTS[6][1], SPOTS[6][2]
			tactictm:pushStart(300)
			assert.same({ 6, "push", false }, { pushed(), tactictm.army, tactictm.pushArrived })
			assert.is_nil(tactictm.gatherX)
			assert.equal(
				1,
				#M.lines("push spot=6 .* event=switch .* from=9 to=12 voteFrom=%d%.%d+ voteTo=%d%.%d+ cell=12")
			)
			assert.equal(1, #M.lines("pushvote event=switch .* winner=12"))
			assert.equal(0, #M.lines("frontline from=push"))
		end)

		-- order 56 (pandaro): a tower is no longer a ban, only when it is worth too much for us
		it("takes a spot an enemy tower covers as any other: over START, else the next (order 95)", function()
			local LINE = frontLine(3)
			world.ai.enemyam.ThreatParts = function(_, _, i) -- a tower covers 5
				return i == world.grid:RawPosToIndex(600, 600) and 100 or 0, 0
			end
			militarytm.Estimate = function(_, _, x)
				return x == 600 and estimate or 1.2
			end
			estimate = 1.4
			local count, best = tactictm:pushVote(LINE)
			assert.same({ 2, 9 }, { count, best.i })
			estimate = 1 -- not over START at the tower: 6
			count, best = tactictm:pushVote(LINE)
			assert.same({ 2, 12 }, { count, best.i })
		end)

		it("estimates the towers and the enemies there summed", function()
			local LINE = frontLine(3)
			militarytm.Estimate = nil
			local TOWER = M.newBlob(30, 700, 600, 100)
			TOWER.KNOWN.RANGE.G = 300
			world.blobs.STATIC[1], world.blobs.G[1] = TOWER, M.newBlob(31, 600, 650, 50)
			world.threat[world.grid:RawPosToIndex(600, 600)] = 100
			militarytm:Estimate(LINE, 600, 600)
			assert.equal(150, militarytm.FIGHT.enemy)
			assert.equal(100, world.ai.enemyam:TowersAt(600, 600))
		end)

		it("goes first to the enemy tower that covers its spot, then to the spot", function()
			local baseX, baseZ = 100, 100
			world.ai.buildingstm.BaseCentre = function()
				return baseX, baseZ
			end
			local function building(id, name, x, z)
				local i = world.grid:RawPosToIndex(x, z)
				world.statics[id] =
					{ id = id, UNIT = world.DEFS[world.ids[name]], INDEX = i, POS = { x = x, y = 0, z = z } }
			end
			building(30, "armhlt", 1000, 700)
			building(31, "armlab", 900, 700) -- beside it: the point is the tower, not their middle
			assert.same({ 1000, 700 }, { tactictm:pushPoint(600, 600) })
			world.unreachable["1000 700"] = true
			assert.same({ 600, 600 }, { tactictm:pushPoint(600, 600) })
			world.unreachable["1000 700"] = nil
			baseX, baseZ = 500, 300 -- it covers our base too, as a gun of a long range: not there
			assert.same({ 600, 600 }, { tactictm:pushPoint(600, 600) })
			baseX, baseZ = 100, 100
			assert.same({ 1000, 700 }, { tactictm:pushPoint(600, 600) })
			world.statics[30] = nil
			assert.same({ 600, 600 }, { tactictm:pushPoint(600, 600) })
		end)

		-- order 95 (D9 a): it may enter the fire of the tower it has to destroy
		it("its places are under the towers there; the ones of the army on the line are not", function()
			local LINE = frontLine(4)
			setPush(5)
			tactictm.PUSH.x, tactictm.PUSH.z = 900, 700
			militarytm.POST_X[0], militarytm.POST_Z[0] = 900, 700
			world.threat[world.grid:RawPosToIndex(900, 700)] = 100
			local function places()
				militarytm:newPlaces(LINE)
				militarytm:linePlaces(LINE, 100)
				local x, z = 0, 0
				for n = 1, 4 do
					x, z = x + list[n].lineX / 4, z + list[n].lineZ / 4
				end
				return { math.floor(x + 0.5), math.floor(z + 0.5) }
			end
			tactictm.army = "push"
			assert.same({ 900, 700 }, places())
			tactictm.army, fronts = "line", 0
			assert.is_true(places()[1] < 800)
		end)

		it("a place under a tower that does not cover the target goes to the target (order 95)", function()
			local LINE = frontLine(4)
			setPush(5)
			tactictm.army, tactictm.PUSH.x, tactictm.PUSH.z = "push", 640, 300
			militarytm.POST_X[0], militarytm.POST_Z[0] = 640, 300
			world.ai.enemyam.Side = function(_, x, z)
				return x + 1000, z
			end
			world.threat[world.grid:RawPosToIndex(640, 200)] = 100
			militarytm:newPlaces(LINE)
			militarytm:linePlaces(LINE, 100)
			local there = 0
			for n = 1, 4 do
				local x, z = list[n].lineX, list[n].lineZ
				assert.is_true((world.threat[world.grid:RawPosToIndex(x, z)] or 0) == 0)
				there = there + (x == 640 and z == 300 and 1 or 0)
			end
			assert.is_true(there > 0 and there < 4)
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
				tactictm:pushStart(100)
				assert.equal(5, gathering())
			end

			it("the closest goes to the spot when the gather starts, and goes on in danger", function()
				near, far = scout(700, 700), scout(1500, 200)
				militarytm:addDanger(650, 650, 100, 100) -- on its road: only its own trips look at it (order 95)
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
					M.moveTo(list, 700, 500)
					tactictm:pushStart(100 + 20 * 30)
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
				M.moveTo(list, 700, 500)
				tactictm:pushStart(100 + 20 * 30)
				assert.equal(1, #M.lines("event=start .* scout=yes towers=0"))
			end)

			it("dead before it arrives", function()
				near = scout(700, 700)
				gather()
				militarytm:removeScout(near)
				M.moveTo(list, 700, 500)
				tactictm:pushStart(100 + 20 * 30)
				assert.equal(1, #M.lines("event=start .* scout=dead towers=0"))
			end)

			it("none", function()
				gather()
				M.moveTo(list, 700, 500)
				tactictm:pushStart(100 + 20 * 30)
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
			local signalsam, team = world.ai.signalsam, militarytm.teamId
			local LINE = spotLine(3)
			militarytm:linePush(LINE, 1000) -- not the push: no point
			assert.is_nil(signalsam.PUSH_X[team])
			setPush(5)
			militarytm:linePush(LINE, 1100)
			assert.same({ true, 600, 600 }, { tactictm.pushArrived, signalsam.PUSH_X[team], signalsam.PUSH_Z[team] })
			tactictm:pushEnd(LINE, "leave", 1200, 0)
			assert.same({ false, nil }, { tactictm.pushArrived, signalsam.PUSH_X[team] })
		end)

		-- order 59 (pandaro): one army, forward or back; order 60: the push ends under EXIT (0.5)
		it(
			"pushing, under EXIT in a fight for MIN_ENGAGE: the push ends, the army back by MOVE, the called too",
			function()
				postTurn()
				local LINE = frontLine(3)
				tactictm.army = "push"
				setPush(5)
				LINE.range, LINE.reach = 300, 300
				militarytm:LineHit(list[1], 2000) -- hit: it stays
				LINE.fighting, LINE.fightFrame, LINE.units, LINE.blobMetal, LINE.killed, LINE.lost =
					true, 2000, 3, 0, 0, 0
				militarytm:LineKill({ metalCost = 120 }, 300, 300) -- an enemy dead in its reach: killed by the push
				list[1].called = LINE.fightId
				estimate = 0.4
				assert.is_false(tactictm:armyFight(LINE, 2000 + militarytm.MIN_ENGAGE - 1))
				estimate = 0.95 -- between EXIT and 1: it fights
				assert.is_false(tactictm:armyFight(LINE, 2000 + militarytm.MIN_ENGAGE))
				assert.equal("push", tactictm.army)
				estimate = 0.4
				fire(1000, 400)
				local moves = #M.ordersOf(SgoTeam.CMD.MOVE)
				assert.is_true(tactictm:armyFight(LINE, 2000 + militarytm.MIN_ENGAGE))
				assert.same({ "back", false }, { tactictm.army, LINE.fighting })
				assert.is_nil(pushed())
				assert.same({ 0, 0, 0, 0 }, posts())
				assert.equal(moves + 3, #M.ordersOf(SgoTeam.CMD.MOVE))
				assert.equal(
					1,
					#M.lines("push spot=5 x=600 z=600 event=leave units=3 metal=300 killed=120 lost=0 estimate=0.40")
				)
				assert.equal(1, #M.lines("frontline from=push to=back why=svantaggio units=3 estimate=0.40"))
			end
		)

		-- order 88 (pandaro): the section goes back whole, as a line; the cells at x 600, the enemy toward +x, the base at
		-- 300, 300
		describe("the line back", function()
			local LINE, FOES ---@type table, table[]

			local function foe(x, z, range) -- a mobile enemy of the ground known
				FOES[#FOES + 1] = { x = x, z = z, UNIT = { RANGE = { G = range }, mtype = "bot" } }
			end

			local function places() -- x and z of the points of the army, from the first cell to the last
				militarytm.backFrame = -1
				local XS, ZS, points = militarytm:linePoints(LINE)
				local X, Z = {}, {}
				for k = 1, points do
					X[k], Z[k] = XS[k], ZS[k]
				end
				return X, Z
			end

			before_each(function()
				tactictm.Line = function()
					return { 600, 600, 600 }, { 300, 500, 700 }, 3
				end
				tactictm.wayX, tactictm.wayZ = 1, 0
				FOES = {}
				world.ai.enemyam.LIST = FOES
				postTurn()
				LINE = frontLine(3)
				LINE.x, LINE.z = 600, 500
				world.blobs.G[1] = M.newBlob(40, 900, 300, 100)
			end)

			local function fight(frame)
				LINE.fighting, LINE.fightFrame = true, frame
				LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = 3, 0, 0, 0
			end

			it("goes back by the same depth, out of the range of who reaches a part of it", function()
				foe(900, 300, 400) -- reaches the first two cells: the first one till 100 behind
				foe(900, 300, 100) -- none
				fight(2000)
				fire(1000, 950)
				assert.is_false(tactictm:armyFight(LINE, 2000)) -- between the two limits: it goes on
				fire(1000, 400)
				assert.is_true(tactictm:armyFight(LINE, 2000))
				assert.same({ "back", false }, { tactictm.army, LINE.fighting })
				assert.same({ { 400, 400, 400 }, { 300, 500, 700 } }, { places() }) -- 100 and STEP_OUT
				assert.equal(1, #M.lines("frontline from=line to=back why=svantaggio units=3 estimate=0.40"))
				assert.same({ 700, 500 }, { militarytm.POST_X[0], militarytm.POST_Z[0] }) -- the post as on the line
			end)

			it("the enemy gone: on the line; never past the height of the middle of the base", function()
				tactictm.army = "back"
				foe(900, 500, 700) -- till 400 behind
				assert.same({ 300, 300, 300 }, (places()))
				FOES[1] = nil
				assert.same({ 600, 600, 600 }, (places()))
				FOES[1] = { x = 1100, z = 500, layer = "G" } -- a dot: 600, till 100 behind
				assert.same({ 400, 400, 400 }, (places()))
				FOES[1].layer = "A"
				assert.same({ 600, 600, 600 }, (places()))
			end)

			it(
				"on the line again over twice the limit, by the whole army where the line has more enemy on it",
				function()
					tactictm.army = "back"
					fight(2000)
					LINE.foeLost = 5000 -- the exchange does not count to come back
					local foes, asked = 200, {}
					fireAt = function(x, z) -- ours that fire there now is not looked at
						asked[#asked + 1] = { x, z }
						return z == 500 and foes or 10, 0, z == 500 and 38 or 9999
					end
					assert.is_false(tactictm:armyFight(LINE, 2000)) -- 3 of 54 and 38: 200
					assert.same({ 200, 200 }, { tactictm.READS.line.enemy, tactictm.READS.line.ours })
					foes = 199
					assert.is_true(tactictm:armyFight(LINE, 2000))
					assert.same({ "line", false }, { tactictm.army, LINE.fighting })
					assert.same({ 600, 600, 600 }, (places()))
					assert.equal(1, #M.lines("linefight .* how=line"))
					assert.equal(
						1,
						#M.lines(
							"frontline from=back to=line why=vantaggio units=3 estimate=1.01 count=1.01 exchange=99.00"
								.. " p=0.50 bold=0.50 limit=1.00 by=count at=line enemy=199 ours=200 killed=0 lost=0$"
						)
					)
					tactictm.army = "back"
					fire(0, 0)
					assert.is_true(tactictm:armyFight(LINE, 2030)) -- nobody may fire there
					tactictm.army = "back"
					tactictm.Line = function()
						return {}, {}, 0
					end
					assert.is_false(tactictm:armyFight(LINE, 2060)) -- no line to be on
				end
			)

			it("the limits by where the place is and by the boldness", function()
				fire(1000, 400)
				p = 0.4 -- 0.4 is not under it
				assert.is_false(tactictm:armyFight(LINE, 2000))
				p, bold = 0.5, 0.6
				assert.is_false(tactictm:armyFight(LINE, 2000))
				p = 0
				fire(1000, 1)
				assert.is_false(tactictm:armyFight(LINE, 2000)) -- at our start never
				p, bold = 0.9, 0.5
				fire(1000, 899)
				assert.is_true(tactictm:armyFight(LINE, 2000))
			end)

			it("the place is the one of the unit with the most enemy on it, no wait", function()
				M.moveTo(list, 600, 300, 1, 1)
				M.moveTo(list, 600, 500, 2, 2)
				M.moveTo(list, 600, 700, 3, 3)
				fight(2000)
				fireAt = function(_, z)
					return z == 500 and 1000 or 900, z == 500 and 600 or 1, 0
				end
				assert.is_false(tactictm:armyFight(LINE, 2000))
				assert.same({ 1000, 600 }, { tactictm.READS.here.enemy, tactictm.READS.here.ours })
				fireAt = function(_, z)
					return z == 500 and 1000 or 900, z == 500 and 400 or 9000, 0
				end
				assert.is_true(tactictm:armyFight(LINE, 2000)) -- the first frame of its fight
			end)

			it("the exchange of its fight sends it back too, the lower of the two; nothing with nobody lost", function()
				fight(2000)
				fireHere(100, 1000)
				p, bold = 0.9, 0 -- the limit 1.8, over the 1 of an exchange with nobody lost
				assert.is_false(tactictm:armyFight(LINE, 2000))
				p, bold = 0.5, 0.5
				LINE.foeKilled, LINE.foeLost = 50, 200
				assert.is_false(tactictm:armyFight(LINE, 2000)) -- 150 : 300, at the limit
				LINE.foeLost = 201
				LINE.fighting = false -- of a fight that is over
				assert.is_false(tactictm:armyFight(LINE, 2000))
				LINE.fighting = true
				assert.is_true(tactictm:armyFight(LINE, 2000))
				assert.equal(
					1,
					#M.lines(
						"to=back why=svantaggio units=3 estimate=0.50 count=10.00 exchange=0.50 p=0.50 bold=0.50"
							.. " limit=0.50 by=exchange at=here enemy=100 ours=1000 killed=50 lost=201$"
					)
				)
			end)

			it("who kills from where we do not know is there: the first one lost sends nobody back", function()
				fight(2000)
				fireHere(0, 0)
				assert.is_false(tactictm:armyFight(LINE, 2000)) -- nobody may fire, nobody lost
				militarytm:LineHit(list[1], 2000, { metalCost = 300 })
				militarytm:LineHit(list[1], 2000, { metalCost = 100 })
				militarytm:LineHit(list[1], 2000, nil)
				LINE.fallen, LINE.foeLost = 0, 54
				assert.is_false(tactictm:armyFight(LINE, 2000)) -- 300 : 354
				LINE.foeLost = 301
				assert.is_true(tactictm:armyFight(LINE, 2000))
				assert.equal(1, #M.lines("to=back .* count=99.00 .* by=exchange .* enemy=0 "))
			end)

			it("not with the whole army over the other limit on the line: it would be back on it at once", function()
				local support = 1000 - 3 * 54
				fireAt = function()
					return 1000, 400, support
				end
				assert.is_true(tactictm:armyFight(LINE, 2000)) -- 1, at the limit
				tactictm.army, support = "line", support + 1
				assert.is_false(tactictm:armyFight(LINE, 2030))
				assert.equal("line", tactictm.army)
			end)

			it("not while it comes back from a push: it is on its way already", function()
				fire(1000, 400)
				tactictm.returning = true
				assert.is_false(tactictm:armyFight(LINE, 2000))
				tactictm.returning = false
				assert.is_true(tactictm:armyFight(LINE, 2000))
			end)

			it("the exchange starts again with another enemy, not with the same one or one more", function()
				LINE.reach, LINE.range = 300, 300
				world.blobs.G[1] = M.newBlob(40, 600, 600, 100)
				militarytm:turnLine(LINE, 2000)
				assert.same({ true, 0, 0, 0 }, { LINE.fighting, LINE.foeKilled, LINE.foeLost, LINE.hitMetal })
				LINE.foeKilled, LINE.foeLost, LINE.hitMetal = 10, 5, 30
				world.blobs.G[2] = M.newBlob(41, 600, 520, 100) -- closer
				militarytm:turnLine(LINE, 2030)
				assert.same({ 10, 5, 30 }, { LINE.foeKilled, LINE.foeLost, LINE.hitMetal })
				world.blobs.G[1], world.blobs.G[2] = M.newBlob(42, 600, 600, 100), nil
				militarytm:turnLine(LINE, 2060)
				assert.same({ true, 0, 0, 0 }, { LINE.fighting, LINE.foeKilled, LINE.foeLost, LINE.hitMetal })
			end)

			it("the killed are the ones near one of its units, however far from its middle", function()
				LINE.reach = 100
				M.moveTo(list, 600, 1500, 3, 3)
				militarytm:LineKill({ metalCost = 7 }, 600, 1590) -- not in a fight
				fight(2000)
				LINE.fallen = 0
				militarytm:LineKill({ metalCost = 120 }, 600, 1590)
				militarytm:LineKill({ metalCost = 50 }, 600, 1650)
				assert.same({ 120, 120, 120 }, { LINE.killed, LINE.killedAll, LINE.foeKilled })
				militarytm:LineDead(list[1])
				assert.same({ 54, 54 }, { LINE.lost, LINE.foeLost })
			end)

			it("says in the line pushwait the last reading, what keeps it back", function()
				fight(2000)
				fire(1000, 400)
				tactictm:armyFight(LINE, 2000)
				fire(1000, 0, 100)
				assert.is_false(tactictm:armyFight(LINE, 2030))
				tactictm:pushWait("back", 2030, LINE, 0, 0)
				assert.equal(1, #M.lines("pushwait why=back .* count=0.26 .* limit=1.00 by=count at=line enemy=1000 "))
				tactictm:pushWait("t2", 2090, LINE, 0, 0)
				assert.equal(1, #M.lines("pushwait why=t2 .* defense=0 attack=0$"))
			end)

			it("the black box off: no line of the army, the same choices", function()
				world.env.DebugGM.BLACKBOX = false
				fire(1000, 400)
				tactictm:armyFight(LINE, 2000)
				tactictm:armyFight(LINE, 2030)
				assert.equal("back", tactictm.army)
				assert.equal(0, #M.lines("frontline"))
			end)

			it("a push lost, nobody that fires there: on the line; back: no gather nor push", function()
				tactictm.army = "push"
				setPush(5)
				tactictm:pushEnd(LINE, "exit", 2000, 0.95)
				assert.equal("line", tactictm.army)
				tactictm.army = "back"
				tactictm:pushStart(2800)
				assert.is_nil(tactictm.gatherX)
				assert.equal(1, #M.lines("pushwait why=back"))
			end)

			it("a line hold every 30 seconds: the units in place, the section, how wide and deep they are", function()
				tactictm.army = "back"
				foe(900, 300, 400)
				M.moveTo(list, 400, 300, 1, 1)
				M.moveTo(list, 400, 500, 2, 2)
				M.moveTo(list, 700, 700, 3, 3)
				for n = 1, 3 do
					list[n].lineX, list[n].lineZ = 400, 100 + 200 * n
				end
				militarytm:holdLine(1000)
				militarytm:holdLine(1000 + 899)
				local HOLD = "hold state=back units=3 inplace=2 low=300 high=700 cells=3 depth=200 wide=400 deep=300$"
				assert.equal(1, #M.lines(HOLD))
				assert.equal(1, #M.lines("hold state"))
			end)
		end)

		-- order 86: an army with no unit does not stand back
		it("back, all its units dead: on the line, and a new unit has the post at the front", function()
			postTurn()
			tactictm.army = "back"
			estimate = 0.4
			fire(1000, 400)
			postTurn()
			militarytm:turnLines(100)
			assert.equal("back", tactictm.army)
			local dead = SQUAD.MEMBERS
			SQUAD.MEMBERS = {}
			postTurn()
			militarytm:turnLines(200)
			assert.equal("line", tactictm.army)
			assert.is_nil(militarytm.LINES[0])
			assert.equal(1, #M.lines("frontline from=back to=line why=vuoto units=0 estimate=0.00"))
			dead[1].post = nil
			fire(0, 0)
			estimate = 0.5 -- no push
			SQUAD.MEMBERS = { dead[1] } -- the next turn, a new unit
			postTurn()
			militarytm:turnLines(300)
			assert.equal(0, dead[1].post)
			assert.same({ 700, 500 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
			assert.equal(1, militarytm.LINES[0].count)
			assert.equal(1, #M.lines("why=vuoto")) -- once
		end)

		it("no push while the army loses a fight, nor while T2: the gather falls, the push ends (order 59)", function()
			postTurn()
			local LINE = frontLine(3)
			M.moveTo(list, 50, 50) -- far from the gather point
			fire(1000, 1000) -- order 101: at the limit to be on the line again, no more: no push
			tactictm:pushStart(100)
			assert.is_nil(tactictm.gatherX)
			assert.equal(1, #M.lines("pushwait why=fight"))
			fire(1000, 1001)
			tactictm:pushStart(200)
			assert.is_not_nil(tactictm.gatherX)
			fire(1000, 950) -- order 60: a fight between the two limits does not make the gather fall
			assert.is_false(tactictm:armyFight(LINE, 300))
			tactictm:pushStart(300)
			assert.is_not_nil(tactictm.gatherX)
			fire(1000, 400) -- under the lower one the army goes back, and it does
			assert.is_true(tactictm:armyFight(LINE, 300))
			tactictm:pushStart(300)
			assert.is_nil(tactictm.gatherX)
			assert.equal(1, #M.lines("event=cancel .* why=back"))
			fire(0, 0)
			assert.is_true(tactictm:armyFight(LINE, 330))
			tactictm:pushStart(400)
			t2 = 1 -- the advanced lab starts while it gathers
			tactictm:pushStart(500)
			assert.is_nil(tactictm.gatherX)
			assert.equal(1, #M.lines("event=cancel .* why=t2"))
			t2 = 0
			tactictm:pushStart(600)
			M.moveTo(list, 700, 500)
			tactictm:pushStart(600 + 600)
			assert.same({ 5, "push" }, { pushed(), tactictm.army })
			t2 = 1 -- and while it pushes
			postTurn()
			assert.same({ "line" }, { tactictm.army })
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=t2"))
			assert.equal(1, #M.lines("frontline from=push to=line why=t2 units=3 estimate=99.00 .* by=none at=here"))
		end)

		it("says of what the estimate at its target is made, not at the last voted (order 95)", function()
			militarytm.Estimate = function(_, _, x, _, _, allies)
				militarytm.FIGHT = { ours = 330, squad = 300, turrets = 30, enemy = x == 600 and 110 or 220 }
				militarytm.FIGHT.allies = allies and 50 or 0
				militarytm.FIGHT.radius, militarytm.FIGHT.blobs, militarytm.FIGHT.known = 700, 1, 1
				return x == 600 and estimate or 1.5
			end
			estimate = 3
			postTurn()
			frontLine(3)
			tactictm:pushStart(600)
			M.moveTo(list, 700, 500)
			tactictm:pushStart(600 + 600)
			assert.equal(5, pushed())
			local FIGHT = " ours=300 turrets=30 allies=%d enemy=110 radius=700 blobs=1 known=1$"
			assert.equal(
				1,
				#M.lines("frontline from=line to=push why=vantaggio units=3 estimate=3.00" .. FIGHT:format(0))
			)
			estimate = 0.1
			tactictm:pushKeep()
			assert.equal(1, #M.lines("push spot=5 .* event=exit .* ours=300 turrets=30 est=0.10 .* enemy=110 blobs=1"))
		end)

		it("pushing, stays in a fight over EXIT with the armies of the allies there (order 95)", function()
			postTurn()
			local LINE = frontLine(3)
			local together = 0.6
			militarytm.Estimate = function(_, _, _, _, _, allies)
				return allies and together or 0.4
			end
			tactictm.army = "push"
			setPush(5)
			LINE.fighting, LINE.fightFrame = true, 2000 - militarytm.MIN_ENGAGE
			LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = 3, 0, 0, 0
			assert.is_false(tactictm:armyFight(LINE, 2000))
			assert.equal(5, pushed())
			together = 0.4
			assert.is_true(tactictm:armyFight(LINE, 2000))
			assert.is_nil(pushed())
		end)

		-- order 101: whatever ends the push
		it("the end of a push: back if it loses where it stands, by its fight too, else on the line", function()
			postTurn()
			local LINE = frontLine(3)
			for _, event in ipairs({ "exit", "done", "leave" }) do
				tactictm.army = "push"
				setPush(5)
				fire(1000, 600)
				tactictm:pushEnd(LINE, event, 2000, 0.4)
				assert.equal("line", tactictm.army)
				tactictm.army = "push"
				setPush(5)
				fire(1000, 400)
				tactictm:pushEnd(LINE, event, 2000, 0.4)
				assert.equal("back", tactictm.army)
			end
			tactictm.army = "push"
			setPush(5)
			fireHere(100, 600)
			LINE.fighting, LINE.fightFrame, LINE.foeLost = true, 1000, 300
			LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = 3, 0, 0, 0
			tactictm:pushEnd(LINE, "exit", 2000, 0.4)
			assert.same({ "back", false }, { tactictm.army, LINE.fighting })
			assert.equal(1, #M.lines("frontline from=push to=back why=svantaggio .* by=exchange at=here"))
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
			tactictm:pushStart(100)
			assert.equal(5, gathering())
			spotAt = 0.95 -- over EXIT, under START: 6 wins
			tactictm:pushStart(150)
			assert.equal(6, gathering())
			assert.equal(1, #M.lines("pushvote event=switch candidates=2 winner=12"))
			-- order 69: all the candidates once a minute, why not tried at the end
			assert.equal(1, #M.lines("pushall candidates=2 all="))
			assert.equal(1, #M.lines("pushall candidates=2 all=mex:%d+:[%d.:]+:y:%-;mex:%d+:[%d.:]+:y:%-$"))
			otherAt = 0.95
			tactictm:pushStart(100 + 600)
			assert.same({ nil, nil, "line" }, { pushed(), tactictm.gatherX, tactictm.army })
			assert.equal(1, #M.lines("push spot=6 .*event=cancel .* estimate=0.95 .*why=estimate"))
			assert.equal(3, LINE.count)
		end)

		it("no push with no builder to take the spot: an expander of level 1 or the commander, not fled", function()
			postTurn()
			M.moveTo(list, 700, 500)
			frontLine(3)
			local builderstm = world.ai.builderstm
			SgoTeam.place(world, 79, "armcom", 1)
			SgoTeam.fled(world, 79, true)
			builderstm.LIST = { { id = 79, isCommander = true, ready = true } }
			tactictm:pushStart(100)
			assert.equal(1, #M.lines("pushwait why=nobuilder"))
			builderstm.LIST = { { post = "expansion", ready = true, UNIT = world.DEFS[world.ids.armck] } }
			tactictm:pushStart(200)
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
			assert.equal(0.5, tactictm:fightEstimate(LINE))
			assert.same({ LINE, 1200, 900, BLOB }, AT)
			world.blobs.G[1] = nil -- the blob gone: at the middle of the line
			tactictm:fightEstimate(LINE)
			assert.same({ 300, 300 }, { AT[2], AT[3] })
		end)

		-- order 57-bis: a push always ends
		it("is dead when nobody goes to its spot, its line never made", function()
			setPush(5)
			militarytm:turnLines(3000)
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead units=0"))
		end)

		it("is dead when its group went all to the leak", function()
			postTurn()
			setPush(5)
			for _, behaviour in ipairs(list) do
				behaviour.post = -3
			end
			militarytm:turnLines(3000)
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead"))
		end)

		it("arrives with its units spread, GATHER_SHARE of them within GATHER_REACH of the spot", function()
			local LINE = spotLine(4)
			setPush(5)
			M.moveTo(list, 2000, 2000)
			M.moveTo(list, 600, 900, 1, 2) -- 2 of 4 within 600: not there
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 1000)
			assert.is_false(tactictm.pushArrived)
			M.moveTo(list, 600, 900, 1, 3) -- 3 of 4: there
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 1001)
			assert.is_true(tactictm.pushArrived)
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=arrive units=4"))
		end)

		it("a big army at its places around the target, wider than GATHER_REACH: arrived (order 95)", function()
			list = M.army(30)
			local LINE = spotLine(30)
			setPush(5)
			tactictm.army, tactictm.PUSH.x, tactictm.PUSH.z = "push", 2000, 2000
			world.ai.enemyam.Side = function(_, x, z)
				return x + 1000, z
			end
			M.moveTo(list, 2000, 2000)
			militarytm:armyOut(LINE, 2000, 2000)
			militarytm:linePlaces(LINE, 1000)
			for n, behaviour in ipairs(list) do
				M.moveTo(list, behaviour.lineX - 1000, behaviour.lineZ, n, n) -- in its row, on the way
			end
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 1000)
			assert.is_false(tactictm.pushArrived)
			for n, behaviour in ipairs(list) do
				M.moveTo(list, behaviour.lineX, behaviour.lineZ, n, n)
			end
			militarytm:lineCentre(LINE)
			assert.is_false(tactictm:gathered(LINE, 2000, 2000))
			militarytm:linePush(LINE, 1001)
			assert.is_true(tactictm.pushArrived)
		end)

		it("just out: not arrived, wherever its places are, until its units are at the target (order 95)", function()
			local LINE = spotLine(4)
			M.moveTo(list, 2000, 2000)
			setPush(5)
			militarytm:armyOut(LINE, 2000, 2000) -- its places at the tower, far from the target
			militarytm:linePlaces(LINE, 1000)
			militarytm:lineCentre(LINE) -- its middle on its places
			militarytm:linePush(LINE, 1000)
			assert.is_false(tactictm.pushArrived)
			assert.equal(0, #M.lines("event=arrive"))
			M.moveTo(list, 600, 900, 1, 3) -- 3 of 4
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 1001)
			assert.same({ 1001, true }, { LINE.holdFrame, tactictm.pushArrived })
			M.moveTo(list, 2000, 2000) -- away and back: it is arrived once
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 5000)
			M.moveTo(list, 600, 900)
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 5001)
			assert.same({ 1, 1 }, { #M.lines("event=arrive"), #M.lines("event=hold") })
		end)

		it("arrived, its spot free and no expander alive: it ends (nobuilder), the next target another", function()
			local builderstm = world.ai.builderstm
			builderstm.pushExpanderID = nil
			local EXPANDER = { ready = true, post = "expansion", UNIT = world.DEFS[world.ids.armck] }
			builderstm.LIST = { EXPANDER }
			postTurn()
			local FRONT = frontLine(3)
			setPush(5)
			tactictm.pushArrived = true
			world.frame = 20
			assert.is_not_nil(militarytm:PushRepair())
			tactictm:pushNoBuilder(20) -- an expander may go: it goes on
			assert.equal(5, pushed())
			builderstm.LIST = {}
			tactictm:pushNoBuilder(20)
			assert.is_nil(pushed())
			assert.is_nil(militarytm:PushRepair()) -- the commander and the rez back to their jobs at once
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=nobuilder"))
			builderstm.LIST = { EXPANDER }
			local count, best = tactictm:pushVote(FRONT)
			assert.same({ 2, 12 }, { count, best.i }) -- not the cell of 5
		end)

		it("writes the boldness once a minute, the vote looking at it between or not (order 67)", function()
			tactictm.boldLineFrame = nil -- the turns before the spec made the signals too
			tactictm:boldnessLine(100)
			world.ai.controlam:MakeBold(SgoTeam.TEAM, 1900) -- the vote, in the same turn
			tactictm:boldnessLine(1900)
			tactictm:boldnessLine(2000)
			assert.equal(2, #M.lines("boldness mex="))
		end)

		it("makes the signals of the boldness again once a minute with the black box off too, and no line", function()
			world.env.DebugGM.BLACKBOX = false
			local BOLD = world.ai.controlam:BoldOf(SgoTeam.TEAM)
			tactictm.boldLineFrame, BOLD.frame = 100, 100
			BOLD.advantage, BOLD.cover = -1, -1
			tactictm:armyTurn(1899)
			assert.same({ -1, -1 }, { BOLD.advantage, BOLD.cover })
			tactictm:armyTurn(1900) -- no vote: no army
			assert.equal(1900, BOLD.frame)
			assert.is_true(BOLD.advantage >= 0 and BOLD.cover >= 0)
			assert.equal(0, #M.lines("boldness mex="))
		end)

		-- pandaro, 24 December: the lab of level 3 being built stops the pushes no more (it did from order 72)
		it("our lab of level 3 being built stops no push: a new one starts, the one going goes on", function()
			postTurn()
			M.moveTo(list, 700, 500)
			frontLine(3)
			world.ai.labstm.T3Labs = function()
				return 1 -- under way
			end
			assert.is_nil(tactictm:pushBlock(true))
			tactictm:pushStart(100)
			assert.same({ 5, "push" }, { pushed(), tactictm.army })
			postTurn()
			assert.same({ 5, "push" }, { pushed(), tactictm.army })
			assert.equal(0, #M.lines("event=t3"))
			assert.equal(0, #M.lines("end=t3"))
			assert.equal(0, #M.lines("why=t3"))
		end)

		-- order 62: one check, at the start and at the arrival (pushBuilder)
		it("only the commander with a builder of level 1 alive: no push", function()
			postTurn()
			M.moveTo(list, 700, 500)
			frontLine(3)
			local builderstm = world.ai.builderstm
			local T1 = { post = "eco", ready = true, UNIT = world.DEFS[world.ids.armck] }
			builderstm.LIST = { { isCommander = true, ready = true }, T1 }
			tactictm:pushStart(100)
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
			tactictm:pushStart(100)
			assert.equal(5, pushed())
			tactictm.pushArrived = true
			tactictm:pushNoBuilder(200)
			assert.equal(5, pushed())
			assert.equal(0, #M.lines("event=nobuilder"))
		end)

		it("arrived, an expander on its way (pushExpanderID): it does not end", function()
			local builderstm = world.ai.builderstm
			builderstm.LIST = {}
			builderstm.pushExpanderID = 77
			setPush(5)
			tactictm.pushArrived = true
			tactictm:pushNoBuilder(20)
			assert.equal(5, pushed())
			builderstm.pushExpanderID = nil
		end)

		it(
			"arrived with the tower that covers its target alive, no builder: it ends only without it (order 95)",
			function()
				local builderstm, tower = world.ai.builderstm, { POS = { x = 600, z = 300 } }
				builderstm.LIST, builderstm.pushExpanderID = {}, nil
				world.ai.enemyam.TowerOver = function()
					return tower
				end
				setPush(5)
				tactictm.pushArrived = true
				assert.same({ 600, 300 }, { tactictm:pushPoint(600, 600) })
				tactictm:pushNoBuilder(20)
				assert.same({ 5, nil }, { pushed(), tactictm.pushSkip })
				tower = nil -- destroyed
				tactictm:pushNoBuilder(21)
				assert.is_nil(pushed())
				assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=nobuilder"))
			end
		)

		-- order 58: the post of the push is one at once, not only at the next lookPosts
		it("started, React between two Plans: its units keep the post of the push, and the push lives", function()
			postTurn()
			M.moveTo(list, 700, 500) -- at the gather point already: it goes at once
			frontLine(4)
			tactictm:pushStart(100) -- the end of the Plan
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

	-- order 95: where a unit dies, in the line fallen of the black box
	describe("the line fallen", function()
		it("says the place of the unit by its post and by what the army does", function()
			local unit = list[1]
			local function place(FIELDS, army, gatherX, returning)
				unit.post, unit.inLine, unit.isScout, unit.wounded, unit.support = 0, true, false, false, false
				for key, value in pairs(FIELDS) do
					unit[key] = value
				end
				tactictm.army, tactictm.gatherX, tactictm.returning = army or "line", gatherX, returning or false
				return militarytm:placeOf(unit)
			end
			assert.same({ "line", "way", "gather", "return", "push", "back" }, {
				place({}),
				place({ inLine = false }, "line", 700),
				place({}, "line", 700),
				place({}, "line", nil, true),
				place({}, "push"),
				place({ inLine = false }, "back"),
			})
			assert.same({ "building", "join", "leak" }, {
				place({ post = -1 }, "push"),
				place({ post = -2 }, "push"),
				place({ post = -3 }),
			})
			assert.same({ "scout", "wounded", "support" }, {
				place({ isScout = true, post = -3 }),
				place({ wounded = true }),
				place({ support = true }),
			})
			unit.isScout, unit.wounded, unit.support, unit.post = false, false, false, nil
			assert.equal("forming", militarytm:placeOf(unit))
			unit.squad = nil
			assert.equal("none", militarytm:placeOf(unit))
		end)

		it("says if its line was in a fight, and if it was called to it; none with the black box off", function()
			postTurn()
			local LINE = frontLine(3)
			list[1].inLine = true
			militarytm:fallen(list[1])
			assert.equal(
				1,
				#M.lines("fallen def=armpw metal=%d+ place=line units=4 engaged=0 base=%d+ squad=%d+ called=0$")
			)
			LINE.fighting, LINE.fightId, list[1].called = true, 7, 7
			LINE.lost, LINE.fallen = 0, 0
			militarytm:fallen(list[1])
			assert.equal(1, #M.lines("fallen .* place=line units=4 engaged=1 .* called=1$"))
			list[1].called = 6 -- of a fight before
			militarytm:fallen(list[1])
			assert.equal(1, #M.lines("fallen .* engaged=1 .* called=0$"))
			world.env.DebugGM.BLACKBOX = false
			militarytm:Remove(list[1])
			assert.equal(3, #M.lines("fallen"))
		end)
	end)
end)
