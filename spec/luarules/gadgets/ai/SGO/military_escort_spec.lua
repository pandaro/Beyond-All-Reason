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

	-- a squad of 4 armpw that forms at the base, with no mission; spots 5 and 6, a line of two cells
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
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
		world.ai.builderstm.FACTION = { builder = "armck" }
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

	-- a line at the spot 5, its middle at its places
	local function spotLine(count) -- order 57-bis: its units the first count of the squad
		local MEMBERS = {}
		for n = 1, count do
			MEMBERS[n] = list[n]
		end
		return {
			anchor = 5,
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

		it("a unit every c / n cells, in order along the line, more on a cell with more units; all in front", function()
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
			local ahead = list[1].lineZ - 500
			assert.is_true(ahead >= 100)
			for n = 2, 4 do
				assert.equal(500 + ahead, list[n].lineZ)
			end
			assert.same({ 600, 500 + ahead }, { LINE.placeX, LINE.placeZ })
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

		it("a blob on one side: more metal there", function()
			world.blobs.G[1] = M.newBlob(9, 900, 200, 500)
			assert.same({ 150, 650 + 30, 650 - 30, 900 }, spread(frontLine(4))) -- across, as before
			local W = weights()
			assert.equal(2, W[4])
			assert.near(1 + math.exp(-250 ^ 2 / (2 * range ^ 2)), W[3], 1e-9)
			assert.same({ 2, militarytm.weightLeast }, { militarytm.weightMost, W[1] })
			assert.equal(world.grid:RawPosToIndex(900, 200), militarytm.weightCell)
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

		-- order 51: LINE_AHEAD (100) in front of its cell, no more the range of the line
		it("the place 100 in front of its cell, toward the enemy", function()
			assert.is_true(range > 100)
			spread(frontLine(4))
			for n = 1, 4 do
				assert.equal(300, list[n].lineZ)
			end
		end)

		it(
			"a place under the fire of an enemy tower steps back a cell at a time toward the middle of the base",
			function()
				local place = world.grid:RawPosToIndex(900, 300)
				world.threat[place] = 100
				spread(frontLine(4))
				local x, z = list[4].lineX, list[4].lineZ
				assert.near(600 - 256, math.sqrt((x - 300) ^ 2 + (z - 300) ^ 2), 1e-6)
				assert.is_true(world.grid:RawPosToIndex(x, z) ~= place)
				assert.same({ 150, 300 }, { list[1].lineX, list[1].lineZ }) -- the others where they were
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

		local function fightOf(behaviour) -- x, z of the last FIGHT of the unit, nil if none
			for n = #world.orders, 1, -1 do
				local ORDER = world.orders[n]
				if ORDER.unit == behaviour.id and ORDER.commands[1] == SgoTeam.CMD.FIGHT then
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

		local function hunt(units, TARGET) -- the units in a hunt (anchor -2, post at 600, 500) fighting TARGET
			militarytm.POST_X[-2], militarytm.POST_Z[-2] = 600, 500
			local HUNT = lineOf(units, -2)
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
			it("32 units in line, an attack on a tip: within their range, but LINE_AHEAD past the line", function()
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
					if x then -- within its range, or back at LINE_AHEAD from the point 2000, 500
						local within = math.sqrt((x - 2000) ^ 2 + (z - 650) ^ 2) <= 180
						assert.is_true(within or math.abs(z - 600) < 1e-6)
						assert.is_true(z <= 600 + 1e-6)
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

			it("the front stops LINE_AHEAD past the line, the hunt goes to the target", function()
				BLOB.KNOWN.THREAT.G, BLOB.POS.x, BLOB.POS.z = 1000, 700, 1000 -- 500 past the line
				M.moveTo(list, 700, 900, 4, 4) -- in contact
				militarytm:turnLine(LINE, 110)
				for n = 1, 4 do
					local _, z = fightOf(list[n])
					assert.is_true(z <= 600 + 1e-6)
				end
				local units = M.army(2)
				M.moveTo(units, 600, 300)
				local TARGET = M.newBlob(20, 600, 1000, 1000)
				hunt(units, TARGET)
				assert.is_true(near(units[1], TARGET, 144) and near(units[2], TARGET, 144))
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
				assert.equal(5, militarytm.pushSpot)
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

		-- order 53 (pandaro)
		it("pushes to the first spot of a push, from the closest to the group, with its estimate over 1", function()
			local LINE = frontLine(3)
			militarytm.Estimate = function(_, _, x)
				return x == 600 and estimate or 1.5
			end
			estimate = 1 -- not over 1 at 5: the next one
			assert.same({ 2, 6, 1.5 }, { militarytm:pushTarget(LINE) })
			estimate = 1.2
			assert.same({ 2, 5, 1.2 }, { militarytm:pushTarget(LINE) })
			militarytm.Estimate = function()
				return 0.8
			end
			assert.same({ 2, nil, 0.8 }, { militarytm:pushTarget(LINE) }) -- none: the estimate at the closest
			PUSHABLE = {}
			assert.same({ 0, nil, 0 }, { militarytm:pushTarget(LINE) })
		end)

		it(
			"starts with any units at the front, one too, the estimate at the spot over 1; not while T2 (order 53)",
			function()
				postTurn()
				M.moveTo(list, 700, 500) -- at the gather point already: it goes at once
				frontLine(1)
				estimate = 1
				militarytm:pushStart(100)
				assert.is_nil(militarytm.pushSpot)
				t2, estimate = 1, 1.5 -- our advanced lab being built
				militarytm:pushStart(100)
				assert.is_nil(militarytm.pushSpot)
				t2 = 0
				militarytm:pushStart(100)
				assert.equal(5, militarytm.pushSpot)
				assert.same({ 5, 0, 0, 0 }, posts())
				local GATHER =
					"push spot=5 x=600 z=600 event=gather units=1 metal=100 killed=0 lost=0 estimate=1.50 repair=0"
				assert.equal(1, #M.lines(GATHER))
				assert.equal(
					1,
					#M.lines("push spot=5 x=600 z=600 event=start units=1 metal=100 killed=0 lost=0 estimate=1.50")
				)
				PUSHABLE = { 6 }
				militarytm:pushStart(100) -- one at a time
				assert.equal(5, militarytm.pushSpot)
			end
		)

		it("goes to its places by FIGHT, the front line by MOVE (order 53)", function()
			postTurn()
			militarytm.pushSpot = 5
			frontLine(2)
			list[1].post, list[1].lineX = 5, nil
			list[2].lineX = nil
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
				assert.is_nil(militarytm.pushSpot)
				assert.same({ 700, 500 }, { militarytm.gatherX, militarytm.gatherZ })
				assert.equal(1, #M.lines("event=gather"))
				local XS, ZS, points = militarytm:linePoints(LINE) -- the places of the front line: the gather point
				assert.same({ 700, 500, 1 }, { XS[1], ZS[1], points })
				M.moveTo(list, 700, 1099, 1, 2)
				militarytm:pushStart(150)
				assert.is_nil(militarytm.pushSpot)
				M.moveTo(list, 700, 1099, 3, 3)
				militarytm:pushStart(200)
				assert.equal(5, militarytm.pushSpot)
				assert.is_nil(militarytm.gatherX)
				assert.equal(1, #M.lines("event=gather")) -- once
				militarytm.pushSpot = nil -- again, the units far: after 20 seconds it goes anyway
				frontLine(4)
				M.moveTo(list, 2000, 2000)
				militarytm:pushStart(1000)
				militarytm:pushStart(1000 + 599)
				assert.is_nil(militarytm.pushSpot)
				militarytm:pushStart(1000 + 600)
				assert.equal(5, militarytm.pushSpot)
			end
		)

		-- order 53: not when the enemy goes, nor for T2
		it(
			"the gather falls only when the spot is ours, an enemy tower covers it under ENTER, or under EXIT there",
			function()
				postTurn()
				frontLine(3)
				M.moveTo(list, 2000, 2000)
				militarytm:pushStart(100)
				assert.equal(5, militarytm.gatherSpot)
				t2, PUSHABLE = 1, {} -- the advanced lab, the enemy gone: it goes on
				militarytm:pushStart(200)
				assert.is_not_nil(militarytm.gatherX)
				estimate = 0.4
				militarytm:pushStart(300)
				assert.is_nil(militarytm.gatherX)
				local CANCEL =
					"push spot=5 x=600 z=600 event=cancel units=3 metal=300 killed=0 lost=0 estimate=0.40 repair=0"
				assert.equal(1, #M.lines(CANCEL .. " why=estimate"))
				for _, case in ipairs({ "ours", "tower" }) do
					t2, PUSHABLE, estimate = 0, { 5 }, 1.5
					militarytm:pushStart(400)
					assert.is_not_nil(militarytm.gatherX)
					PUSHABLE = {}
					if case == "ours" then
						buildingstm.SPOT_STATE[5] = -77 -- promised to a builder of ours
					else
						buildingstm.SPOT_STATE[5], static = 0, 100 -- a tower, ENTER there (1.5 in the specs): it goes on
						militarytm:pushStart(450)
						assert.is_not_nil(militarytm.gatherX)
						estimate = 1.2 -- under ENTER, over EXIT
					end
					militarytm:pushStart(500)
					assert.is_nil(militarytm.gatherX)
					local at = case == "ours" and "0.00" or "1.20"
					assert.equal(
						1,
						#M.lines(
							"event=cancel units=3 metal=300 killed=0 lost=0 estimate=" .. at .. " repair=0 why=" .. case
						)
					)
				end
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

		it("keeps its spot when the mobile threat goes; the others mass at the front", function()
			postTurn()
			frontLine(3)
			militarytm:pushStart(100)
			PUSHABLE = {}
			postTurn()
			assert.same({ 5, 0 }, militarytm.POSTS)
			assert.same({ 5, 5, 5, 0 }, posts())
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
			assert.equal(5, militarytm.pushSpot)
			world.spotStates[buildingstm.SPOTS[5]], buildingstm.SPOT_STATE[5] = "ours", 600
			mex, tower = false, "building" -- under way
			postTurn()
			assert.equal(5, militarytm.pushSpot)
			mex = true -- finished, the tower under way
			postTurn()
			assert.equal(5, militarytm.pushSpot)
			tower = "finished"
			postTurn()
			assert.is_nil(militarytm.pushSpot)
			assert.same({ 0, 0, 0, 0 }, posts())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=done"))
			PUSHABLE = { 6 }
			militarytm:pushStart(300) -- the next one at once
			assert.equal(6, militarytm.gatherSpot)
			militarytm.gatherX = nil
			buildingstm.SPOT_STATE[5], tower = 0, nil
			militarytm.pushSpot = 5 -- no tower comes: the extractor alone
			postTurn()
			assert.equal(2, #M.lines("push spot=5 x=600 z=600 event=done"))
		end)

		it(
			"ends when an extractor of an ally takes the spot, or an enemy tower covers it under ENTER on its way",
			function()
				postTurn()
				frontLine(3)
				militarytm:pushStart(100)
				world.spotStates[buildingstm.SPOTS[5]] = "ally"
				postTurn()
				assert.is_nil(militarytm.pushSpot)
				assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=taken"))
				world.spotStates[buildingstm.SPOTS[5]] = nil
				frontLine(3)
				militarytm:pushStart(200)
				static = 100 -- ENTER there: it goes on
				postTurn()
				assert.equal(5, militarytm.pushSpot)
				estimate = 1.2
				militarytm.pushArrived = true -- arrived: the rules of the retreat
				postTurn()
				assert.equal(5, militarytm.pushSpot)
				militarytm.pushArrived = false
				postTurn()
				assert.is_nil(militarytm.pushSpot)
				assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=tower"))
			end
		)

		-- order 56 (pandaro): a tower is no longer a ban, only when it is worth too much for us
		it("takes a spot an enemy tower covers with its estimate ENTER at least, else the next", function()
			local LINE = frontLine(3)
			world.ai.threatam.ThreatParts = function(_, _, i) -- a tower covers 5
				return i == world.grid:RawPosToIndex(600, 600) and 100 or 0, 0
			end
			militarytm.Estimate = function(_, _, x)
				return x == 600 and estimate or 1.2
			end
			estimate = 1.5
			assert.same({ 2, 5, 1.5 }, { militarytm:pushTarget(LINE) })
			estimate = 1.4 -- under ENTER at the tower: 6, no tower, over 1
			assert.same({ 2, 6, 1.2 }, { militarytm:pushTarget(LINE) })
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
			assert.same({ 700, 600 }, { militarytm:pushPoint(5) })
			world.blobs.STATIC[1] = nil
			assert.same({ 600, 600 }, { militarytm:pushPoint(5) })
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
				assert.equal(5, militarytm.gatherSpot)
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
					assert.equal(5, militarytm.pushSpot)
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
		end)

		-- order 53: the spot of the push a point of the line from its arrive to its end
		it("its spot is a point of the line from its first arrive to its end", function()
			local alliesam, team = world.ai.alliesam, militarytm.teamId
			local LINE = spotLine(3)
			militarytm:linePush(LINE, 1000) -- not the push: no point
			assert.is_nil(alliesam.PUSH_X[team])
			LINE.arriveFrame = nil
			militarytm.pushSpot = 5
			militarytm:linePush(LINE, 1100)
			assert.same({ true, 600, 600 }, { militarytm.pushArrived, alliesam.PUSH_X[team], alliesam.PUSH_Z[team] })
			militarytm:pushEnd(LINE, "leave", 1200, 0)
			assert.same({ false, nil }, { militarytm.pushArrived, alliesam.PUSH_X[team] })
		end)

		it("hit, it stays; it retreats only in a fight for MIN_ENGAGE under EXIT: the goal falls", function()
			militarytm.pushSpot = 5
			estimate = 0.2
			local LINE = spotLine(3)
			LINE.range, LINE.MEMBERS = 300, { list[1], list[2], list[3] }
			for n = 1, 3 do
				list[n].post = 5
			end
			militarytm.LINES[5] = LINE
			militarytm:LineHit(list[1], 2000) -- hit: it stays
			LINE.fighting, LINE.fightFrame, LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = true, 2000, 3, 0, 0, 0
			LINE.reach = 300
			militarytm:LineKill({ metalCost = 120 }, 700, 650) -- an enemy dead in its reach: killed by the push
			assert.is_false(militarytm:lineBack(LINE, 2000 + militarytm.MIN_ENGAGE - 1))
			estimate = militarytm.EXIT
			assert.is_false(militarytm:lineBack(LINE, 2000 + militarytm.MIN_ENGAGE))
			estimate = 0.2
			assert.is_true(militarytm:lineBack(LINE, 2000 + militarytm.MIN_ENGAGE))
			assert.is_nil(militarytm.pushSpot)
			assert.same({ false, false, false, false }, posts())
			assert.equal(
				1,
				#M.lines("push spot=5 x=600 z=600 event=leave units=3 metal=300 killed=120 lost=0 estimate=0.20")
			)
		end)

		it(
			"the front line stands back at our tower, else the base; back quiet, over 1 there and at the tower (41, 42)",
			function()
				postTurn()
				local LINE = frontLine(3)
				LINE.x, LINE.z, LINE.range = 700, 500, 300
				local behind, ahead = M.newID(), M.newID()
				SgoTeam.place(world, behind, "armllt", 1, 500, 400)
				SgoTeam.place(world, ahead, "armllt", 1, 900, 700) -- farther from the base than the line
				estimate = 0.2
				LINE.fighting, LINE.fightFrame, LINE.units, LINE.blobMetal, LINE.killed, LINE.lost =
					true, 2000, 3, 0, 0, 0
				assert.is_false(militarytm:frontBack(LINE, 2000 + militarytm.MIN_ENGAGE - 1))
				assert.is_true(militarytm:frontBack(LINE, 2000 + militarytm.MIN_ENGAGE))
				assert.same({ 500, 400, false }, { militarytm.backX, militarytm.backZ, LINE.fighting })
				assert.equal(1, #M.lines("frontline event=back units=3 estimate=0.20 tower=" .. behind))
				assert.is_false(militarytm:frontBack(LINE, 2500)) -- back, it stays
				estimate, PUSHABLE = 1.5, {}
				militarytm:pushStart(2500) -- no spot of a push: it stays back
				assert.same({ 500, 400 }, { militarytm.backX, militarytm.backZ })
				assert.equal(1, #M.lines("pushwait why=spots"))
				postTurn()
				assert.same({ 500, 400 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
				LINE.fighting = true -- in a fight there it stays
				assert.is_false(militarytm:frontBack(LINE, 3000))
				LINE.fighting, estimate = false, 1
				assert.is_false(militarytm:frontBack(LINE, 3000))
				estimate = 1.5
				LINE.contactFrame = 3000 - militarytm.QUIET_FRAMES + 1 -- a contact not long ago: it stays (order 42)
				assert.is_false(militarytm:frontBack(LINE, 3000))
				LINE.contactFrame = 3000 - militarytm.QUIET_FRAMES
				local AT = {}
				militarytm.Estimate = function(_, _, x, z) -- stronger at the tower: it stays
					AT[#AT + 1] = { x, z }
					return x == 500 and 1 or 1.5
				end
				assert.is_false(militarytm:frontBack(LINE, 3000))
				assert.same({ { 700, 500 }, { 500, 400 } }, AT) -- the front now, and the tower
				militarytm.Estimate = function()
					return estimate
				end
				assert.is_true(militarytm:frontBack(LINE, 3000))
				assert.same({ 700, 500 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
				assert.is_nil(militarytm.backX)
				assert.equal(1, #M.lines("frontline event=return units=3 estimate=1.50 tower=0"))
				world.units[behind].dead = true -- no tower behind: the middle of the base
				LINE.fighting, LINE.fightFrame, estimate = true, 4000, 0.2
				assert.is_true(militarytm:frontBack(LINE, 4000 + militarytm.MIN_ENGAGE))
				assert.same({ 300, 300 }, { militarytm.backX, militarytm.backZ })
			end
		)

		-- order 54: the front where it would go now, not where it stood back
		it("back, it looks at the front where it is now: there over 1 it returns, under it stays", function()
			postTurn()
			local LINE = frontLine(3)
			LINE.x, LINE.z = 700, 500 -- where it stood back
			militarytm.backX, militarytm.backZ = 500, 400
			LINE.contactFrame = 0
			buildingstm.ClosestFront = function()
				return 1100, 500 -- the line moved
			end
			local AT = {}
			militarytm.Estimate = function(_, _, x, z)
				AT[#AT + 1] = { x, z }
				return x == 1100 and estimate or 1.5
			end
			estimate = 0.8
			assert.is_false(militarytm:frontBack(LINE, 3000))
			assert.same({ { 1100, 500 }, { 500, 400 } }, AT)
			assert.same({ 500, 400 }, { militarytm.backX, militarytm.backZ })
			estimate = 1.5
			assert.is_true(militarytm:frontBack(LINE, 3000))
			assert.same({ 1100, 500, nil }, { militarytm.POST_X[0], militarytm.POST_Z[0], militarytm.backX })
		end)

		-- order 53: back does not stop the push
		it("from a retreat a push gathers, and the retreat ends", function()
			postTurn()
			local LINE = frontLine(3)
			militarytm.backX, militarytm.backZ = 500, 400
			militarytm:pushStart(100)
			assert.same({ 5, nil }, { militarytm.gatherSpot, militarytm.backX })
			assert.same({ 700, 500 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
			assert.equal(1, #M.lines("frontline event=push units=3"))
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

		it("stands back to the tower closest to the fight, toward the base (order 42)", function()
			local near, other, past = M.newID(), M.newID(), M.newID()
			SgoTeam.place(world, near, "armllt", 1, 800, 300)
			SgoTeam.place(world, other, "armllt", 1, 400, 700)
			SgoTeam.place(world, past, "armllt", 1, 1100, 300) -- farther from the base than the fight
			assert.same({ 800, 300, near }, { militarytm:backPoint(1000, 300) })
		end)

		-- order 57-bis: a push always ends
		it("is dead when nobody goes to its spot, its line never made", function()
			militarytm.pushSpot = 5
			militarytm:turnLines(3000)
			assert.is_nil(militarytm.pushSpot)
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead units=0"))
		end)

		it("is dead when its group went all to the hunt", function()
			postTurn()
			militarytm.pushSpot = 5
			for _, behaviour in ipairs(list) do
				behaviour.post = 5
			end
			SQUAD.MISSION = { name = "hunt" }
			militarytm:turnLines(3000)
			assert.is_nil(militarytm.pushSpot)
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead"))
		end)

		it("arrives with its units spread, GATHER_SHARE of them within GATHER_REACH of the spot", function()
			local LINE = spotLine(4)
			LINE.placeX, LINE.placeZ = 1500, 1500 -- its middle far from its places
			militarytm.pushSpot = 5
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
			local EXPANDER = { ready = true, home = false, post = "expansion" }
			builderstm.LIST = { EXPANDER }
			postTurn()
			local FRONT = frontLine(3)
			militarytm.pushSpot, militarytm.pushArrived = 5, true
			world.frame = 20
			assert.is_not_nil(militarytm:PushRepair())
			militarytm:pushNoBuilder(20) -- an expander may go: it goes on
			assert.equal(5, militarytm.pushSpot)
			builderstm.LIST = {}
			militarytm:pushNoBuilder(20)
			assert.is_nil(militarytm.pushSpot)
			assert.is_nil(militarytm:PushRepair()) -- the commander and the rez back to their jobs at once
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=nobuilder"))
			assert.same({ 2, 6, 1.5 }, { militarytm:pushTarget(FRONT) })
		end)

		-- order 58: the post of the push is one at once, not only at the next lookPosts
		it("started, React between two Plans: its units keep the post of the push, and the push lives", function()
			postTurn()
			M.moveTo(list, 700, 500) -- at the gather point already: it goes at once
			frontLine(4)
			militarytm:pushStart(100) -- the end of the Plan
			assert.equal(5, militarytm.pushSpot)
			militarytm:postSquad(SQUAD) -- React: the squad in contact
			assert.same({ 5, 5, 5, 5 }, posts())
			postTurn() -- the next Plan
			militarytm:turnLines(200)
			assert.same({ 5, 5, 5, 5 }, posts())
			assert.equal(5, militarytm.pushSpot)
		end)

		it("is dead when its line has no unit left", function()
			militarytm.pushSpot = 5
			local LINE = spotLine(0)
			LINE.turn = -1
			militarytm.LINES[5] = LINE
			militarytm:turnLines(3000)
			assert.is_nil(militarytm.pushSpot)
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead"))
		end)
	end)
end)
