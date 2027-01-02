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
	local PUSHABLE ---@type integer[] the spots of the cells in the race of a push
	local fronts ---@type integer the front points of the line
	local bold ---@type number the boldness of the team now (ControlAM:BoldNow, order 75)
	local advance ---@type number where every place is between the bases (ControlAM:Advance)
	--order 102: who may fire at x, z, by a spec: the metal of the enemy, of our towers and the allies; nil: the count of
	--the army (LocalRatio) is the Estimate of a spec
	local fireAt ---@type (fun(x: number, z: number): number, number)?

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
		return tactictm.phase == "gather" and tactictm.GATHER.SPOTS[1]
	end

	local function setPush(k) -- order 67: the army pushes to the spot k as the vote makes its target, nil: none
		tactictm.PUSH = k and M.spotTarget(k, SPOTS[k][1], SPOTS[k][2]) or nil
		SgoTeam.armyIs(tactictm, k and "advance" or "line")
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
		-- the cells in the race: the ones of the spots of PUSHABLE, their centre at the spot
		tactictm.raceCells = function(self)
			self.raceFrame, self.openSpots, self.raceCount = self.raceFrame + 1, #PUSHABLE, #PUSHABLE
			for n = #self.RACE, 1, -1 do
				self.RACE[n], self.OPEN_SPOTS[n] = nil, nil
			end
			for n, k in ipairs(PUSHABLE) do
				local x, z = SPOTS[k][1], SPOTS[k][2]
				local i = world.grid:RawPosToIndex(x, z)
				local POS = world.grid.CELLS[i].POS
				local T = { i = i, x = x, z = z, centreX = x, centreZ = z, ITEMS = {}, raceFrame = self.raceFrame }
				T.lineD, T.homeD, T.traffic, T.nano, T.fire, T.armed, T.unarmed, T.holds = 0, 0, 0, 0, 0, 0, 0, 1
				T.goalD = math.sqrt((POS.x - self.enemyX) ^ 2 + (POS.z - self.enemyZ) ^ 2)
				self.CELL_TARGETS[i], self.RACE[n], self.OPEN_SPOTS[n] = T, T, k
			end
			return #PUSHABLE
		end
		local XS, ZS = { 500, 700 }, { 500, 500 }
		tactictm.Line = function()
			return XS, ZS, fronts
		end
		world.ai.alliesam.Base = function()
			return 300, 300
		end
		tactictm.enemyX, tactictm.enemyZ = 1500, 1500
		local controlam = world.ai.controlam
		local EnemyWay = controlam.EnemyWay
		controlam.EnemyWay = function(self) -- the bases as far as the farthest spot from the army: of two alike the closer
			local wayX, wayZ, enemyX, enemyZ, known = EnemyWay(self)
			local LINE, length = militarytm.LINES[0], 1
			for _, k in ipairs(LINE and PUSHABLE or {}) do
				length = math.max(length, math.sqrt((SPOTS[k][1] - LINE.x) ^ 2 + (SPOTS[k][2] - LINE.z) ^ 2))
			end
			return wayX, wayZ, enemyX, enemyZ, known, length
		end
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
		local controlam = world.ai.controlam
		local FoesAt, LocalRatio = controlam.FoesAt, controlam.LocalRatio
		controlam.BoldNow = function()
			return bold
		end
		controlam.Advance = function()
			return advance
		end
		bold, advance, fireAt = 0.5, 0.5, nil -- holdRatio 0.5
		controlam.FoesAt = function(self, x, z)
			if fireAt then
				return (fireAt(x, z))
			end
			return FoesAt(self, x, z)
		end
		controlam.LocalRatio = function(self, x, z, team, force, ahead, whole)
			if fireAt then
				local theirs, support = fireAt(x, z)
				force = force + ((theirs > 0 or whole) and support or 0)
				return theirs > 0 and force / theirs or math.huge, force, theirs
			elseif rawget(militarytm, "Estimate") then
				return militarytm:Estimate(nil, x, z), force, 0
			end
			return LocalRatio(self, x, z, team, force, ahead, whole)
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

	it("asks the position only of a unit that needs a post", function()
		postTurn()
		local asked = 0
		for _, behaviour in ipairs(list) do
			local Position = behaviour.Position
			behaviour.Position = function(self)
				asked = asked + 1
				return Position(self)
			end
		end
		assert.is_true(postTurn())
		assert.equal(0, asked)
		list[2].post = nil
		assert.is_true(postTurn())
		assert.same({ 0, 0, 0, 0 }, posts())
		assert.equal(1, asked)
	end)

	it(
		"the side of the enemy is the closest start of an enemy team alive (EnemyAM.STARTS), nothing without (orders 90, 95)",
		function()
			local enemyam = world.ai.enemyam
			world.ai.enemyam.STARTS = { [5] = { x = 900, z = 100 }, [6] = { x = 100, z = 900 } }
			assert.same({ 900, 100, 200 ^ 2 }, { enemyam:ClosestBase(700, 100) })
			assert.same({ 100, 900, 200 ^ 2 }, { enemyam:ClosestBase(100, 700) })
			world.ai.enemyam.DEAD = { [5] = true }
			assert.same({ 100, 900, 600 ^ 2 + 800 ^ 2 }, { enemyam:ClosestBase(700, 100) })
			world.ai.enemyam.DEAD[6] = true
			assert.is_nil(enemyam:ClosestBase(700, 100))
			world.ai.enemyam.DEAD = {}
			world.ai.enemyam.STARTS = {}
			assert.is_nil(enemyam:ClosestBase(100, 700))
		end
	)

	it("with no line our building closest to the enemy", function()
		fronts = 0
		world.ai.alliesam.List = function()
			return { { id = 1, x = 400, z = 400 }, { id = 2, x = 800, z = 750 }, { id = 3 } }
		end
		postTurn()
		assert.same({ -1 }, militarytm.POSTS)
		assert.same({ 800, 750 }, { militarytm.POST_X[-1], militarytm.POST_Z[-1] })
		assert.same({ -1, -1, -1, -1 }, posts())
	end)

	-- the front line of the units of the squad, all at their places
	local function frontLine(count)
		local LINE = {
			anchor = 0,
			count = count,
			UNIT = SQUAD.UNIT,
			hitRange = 0,
			force = 100 * count,
			x = 300,
			z = 300,
			lostAll = 0,
			killedAll = 0,
			PHASE = militarytm.NewCounts(),
			ANSWERED = {},
			fighting = false,
			fightId = 0,
			orders = 0,
			targets = 0,
			SEEN = {},
			orderFrame = 0,
			gap = 0,
			deepX = 0,
			deepZ = 0,
			held = 0,
			called = 0,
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
			PHASE = militarytm.NewCounts(),
			ANSWERED = {},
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
			deepX = 0,
			deepZ = 0,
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
			assert.same({ 730, 470, 530, 670 }, { list[1].lineX, list[2].lineX, list[3].lineX, list[4].lineX })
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

		describe("the row of the push, the enemy on the other side (order 128)", function()
			local LINE, side ---@type table, integer

			local function places()
				militarytm:linePlaces(LINE, 100)
				local XS = {}
				for n, behaviour in ipairs(list) do
					XS[n] = behaviour.lineX
				end
				return XS
			end

			before_each(function()
				list = M.army(8)
				LINE, side = frontLine(8), 1
				setPush(5)
				militarytm.POST_X[0], militarytm.POST_Z[0] = 1000, 1000
				world.ai.enemyam.Side = function(_, x, z)
					return x, z + 1000 * side
				end
				for n = 1, 8 do
					list[n].lineX = nil
				end
			end)

			it("every unit keeps its place", function()
				for n = 1, 8 do
					M.moveTo(list, 200 * n, 900, n, n)
				end
				local BEFORE = places()
				assert.same({ 910, 970, 1030, 1090, 910, 970, 1030, 1090 }, BEFORE)
				side = -1
				assert.same(BEFORE, places())
				side = 1
				assert.same(BEFORE, places())
			end)

			it("units on the same point have the same order at every turn, whatever the order they come in", function()
				M.moveTo(list, 900, 900)
				local BEFORE = places()
				for n = 1, 8 do
					list[n].lineX, LINE.MEMBERS[n] = nil, list[9 - n]
				end
				assert.same(BEFORE, places())
			end)

			it("who waits on its way keeps its place in the row", function()
				for n = 1, 8 do
					M.moveTo(list, 200 * n, 900, n, n)
				end
				places()
				list[1].lineX, list[1].lineZ = 1600, 200 -- where it waits, past the others
				militarytm.linePlace = function(_, behaviour, x)
					behaviour.lineX = x
				end
				side = -1
				assert.same({ 910, 970, 1030, 1090, 910, 970, 1030, 1090 }, places())
			end)
		end)

		describe("the rows of a line with one point (order 136)", function()
			local LINE ---@type table

			-- the army in the push at 1000, 1000, the enemy toward +z: the units of UNITS, each at x 5 more than the last
			local function rowsOf(UNITS)
				list = UNITS
				LINE = frontLine(#list)
				setPush(5)
				militarytm.POST_X[0], militarytm.POST_Z[0] = 1000, 1000
				for n = 1, #list do
					M.moveTo(list, 800 + 5 * n, 700, n, n)
					list[n].lineX = nil
				end
				militarytm:lineCentre(LINE)
				militarytm:linePlaces(LINE, 100)
			end

			local function mixed(short, long, antiair, guns) -- the last ones first
				local UNITS = {}
				local function add(count, name, FIELDS)
					for _ = 1, count do
						local behaviour = M.unit(name)
						if FIELDS then
							FIELDS.maxRange = math.max(FIELDS.RANGE.G, FIELDS.RANGE.A)
							behaviour.UNIT = setmetatable(FIELDS, { __index = behaviour.UNIT })
						end
						UNITS[#UNITS + 1] = behaviour
					end
				end
				add(guns, "armham", { artillery = true, RANGE = { G = 900, A = 0 } })
				add(antiair, "armjeth", { RANGE = { G = 0, A = 760 } })
				add(long, "armrock")
				add(short, "armpw")
				return UNITS
			end

			local function row(behaviour) -- 0 the first
				return (1000 - behaviour.lineZ) / 60
			end

			it("two units, two rows; one unit on the point", function()
				rowsOf(M.army(2))
				assert.same({ 1000, 1000 }, { list[1].lineX, list[1].lineZ })
				assert.same({ 1000, 940 }, { list[2].lineX, list[2].lineZ })
				rowsOf(M.army(1))
				assert.same({ 1000, 1000 }, { list[1].lineX, list[1].lineZ })
			end)

			it("the shortest range on the ground in front, the antiair and the artillery last", function()
				rowsOf(mixed(4, 2, 1, 1)) -- rows of 4
				assert.same({ 1, 1, 1, 1 }, { row(list[1]), row(list[2]), row(list[3]), row(list[4]) })
				assert.same({ 0, 0, 0, 0 }, { row(list[5]), row(list[6]), row(list[7]), row(list[8]) })
			end)

			it("no row wider than the range of the army, nor of more than half of it", function()
				for _, count in ipairs({ 3, 7, 16, 41 }) do
					for _, long in ipairs({ 0, 1 }) do
						rowsOf(mixed(count - long, long, 0, 0))
						local LOW, HIGH, IN = {}, {}, {}
						for _, behaviour in ipairs(list) do
							local r, x = row(behaviour), behaviour.lineX
							LOW[r], HIGH[r] = math.min(LOW[r] or x, x), math.max(HIGH[r] or x, x)
							IN[r] = (IN[r] or 0) + 1
						end
						for r, units in pairs(IN) do
							assert.is_true(HIGH[r] - LOW[r] <= LINE.range and units <= math.ceil(count / 2))
							assert.near((units - 1) * 60, HIGH[r] - LOW[r], 1e-6)
						end
						assert.is_not_nil(IN[1])
					end
				end
			end)

			local function widest() -- the most units of a row
				local IN, most = {}, 0
				for _, behaviour in ipairs(list) do
					local r = row(behaviour)
					IN[r] = (IN[r] or 0) + 1
					most = math.max(most, IN[r])
				end
				return most
			end

			it("one antiair or a few long ranges do not widen the rows of the short ones", function()
				for _, UNITS in ipairs({ mixed(20, 0, 0, 0), mixed(20, 0, 1, 0), mixed(20, 5, 2, 1) }) do
					rowsOf(UNITS)
					assert.equal(4, widest())
				end
				rowsOf(mixed(5, 14, 1, 0)) -- the median is of armrock
				assert.equal(math.floor(list[2].UNIT.RANGE.G / 60) + 1, widest())
			end)

			it("nobody fires at the ground but the artillery: two rows", function()
				for _, UNITS in ipairs({ mixed(0, 0, 40, 0), mixed(0, 0, 0, 9), mixed(0, 0, 5, 4) }) do
					rowsOf(UNITS)
					assert.equal(math.ceil(#list / 2), widest())
				end
			end)

			it("one dead, whoever it is: no other unit moves more than LINE_MOVE, no new order", function()
				for _, KINDS in ipairs({
					{ 1, 0, 2, 1 },
					{ 6, 0, 2, 1 },
					{ 39, 0, 1, 0 },
					{ 19, 1, 0, 0 },
					{ 24, 6, 2, 1 },
				}) do
					local count = KINDS[1] + KINDS[2] + KINDS[3] + KINDS[4]
					for dead = 1, count do
						rowsOf(mixed(unpack(KINDS)))
						local FROM = {}
						for n, behaviour in ipairs(list) do
							FROM[n] = { behaviour.rowX, behaviour.rowZ }
						end
						world.orders = {}
						LINE.MEMBERS, LINE.count = {}, count - 1
						for n, behaviour in ipairs(list) do
							LINE.MEMBERS[#LINE.MEMBERS + 1] = n ~= dead and behaviour or nil
						end
						militarytm:linePlaces(LINE, 110)
						assert.equal(0, #world.orders)
						for n, behaviour in ipairs(list) do
							local x, z = behaviour.rowX - FROM[n][1], behaviour.rowZ - FROM[n][2]
							assert.is_true(math.sqrt(x * x + z * z) <= militarytm.LINE_MOVE)
						end
					end
				end
			end)

			it(
				"a deep army arrives with its units at their places, its middle row out of the cell of the target",
				function()
					rowsOf(mixed(28, 0, 0, 0)) -- 7 rows, the fourth 180 behind
					militarytm.POST_X[0], militarytm.POST_Z[0] = 700, 650
					militarytm:newPlaces(LINE)
					militarytm:linePlaces(LINE, 100)
					tactictm.PUSH.i = world.grid:RawPosToIndex(700, 650)
					assert.not_equal(tactictm.PUSH.i, world.grid:RawPosToIndex(700, 650 - 180))
					LINE.holdFrame = 0
					for n, behaviour in ipairs(list) do
						M.moveTo(list, behaviour.lineX, behaviour.lineZ - 300, n, n) -- on the way
					end
					militarytm:lineCentre(LINE)
					militarytm:linePush(LINE, 200)
					assert.equal("advance", tactictm.phase)
					for n, behaviour in ipairs(list) do
						M.moveTo(list, behaviour.lineX, behaviour.lineZ, n, n)
					end
					militarytm:lineCentre(LINE)
					militarytm:linePush(LINE, 230)
					assert.equal("arrive", tactictm.phase)
				end
			)

			it("the army that goes out does not arrive by the depth of the rows that it leaves", function()
				rowsOf(mixed(28, 0, 0, 0))
				for n, behaviour in ipairs(list) do
					M.moveTo(list, behaviour.lineX - 300, behaviour.lineZ - 350, n, n) -- the point at 700, 650
				end
				tactictm.PUSH.i = world.grid:RawPosToIndex(700, 650)
				militarytm:armyOut(LINE, 1700, 650)
				militarytm:lineCentre(LINE)
				militarytm:linePush(LINE, 200)
				assert.equal("advance", tactictm.phase)
			end)

			it("the gather is ready with the units at their places, not with a quarter of them away", function()
				rowsOf(mixed(60, 0, 0, 0))
				for n, behaviour in ipairs(list) do
					M.moveTo(list, behaviour.lineX, behaviour.lineZ, n, n)
				end
				assert.is_true(tactictm:gathered(LINE, 1000, 1000, true))
				M.moveTo(list, 1000, 2500, 1, 16)
				assert.is_false(tactictm:gathered(LINE, 1000, 1000, true))
			end)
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
			LINE.fighting, LINE.blob, LINE.blobMetal, LINE.fightFrame = true, 9, 100, 100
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
			world.ai.alliesam.InBase = function()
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
			assert.same({ 150, 650, 900 - 30, 900 + 30 }, spread(frontLine(4))) -- across, they do not cross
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
			assert.same({ 400, 840, 900, 960 }, XS)
		end)

		it("one unit, at the middle of the metal; one cell, every unit on it", function()
			assert.same({ 650 }, spread(frontLine(1)))
			fronts = 1
			assert.same({ 120, 180, 120, 180 }, spread(frontLine(4))) -- two rows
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

	-- order 56: the line turns toward who attacks it. armpw: 54 metal, range 180 (its arc at 144), engage 429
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

		-- the units of the group of raiders on a leak that is lost (anchor -3, post at 600, 500) fighting TARGET
		local function onLeak(units, TARGET)
			M.raidertm.guardTarget = { key = -3, control = "lost" }
			local LEAK = lineOf(units, -3)
			LEAK.leak, LEAK.postX, LEAK.postZ = true, 600, 500
			for _, behaviour in ipairs(units) do
				M.guard(behaviour)
			end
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
		it("a unit beyond the line by its FIGHT, back; one still, the line back over it: the lines beyond", function()
			local lineZ = 500
			tactictm.AheadNow = function(_, _, z)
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
			assert.equal(2, #M.lines(" beyond "))
			assert.equal(1, #M.lines("beyond event=out " .. all .. "depth=160 near=3 frames=0"))
			assert.equal(1, #M.lines("beyond event=in " .. all .. "depth=200 near=3 frames=30"))
			lineZ = 340 -- the line goes back
			militarytm:overLook(200)
			assert.equal(4, #M.lines("beyond event=out .* why=line .* frames=0"))
			militarytm:OverDead(list[1])
			assert.equal(1, #M.lines("beyond event=dead unit=" .. list[1].id .. " .* why=line .* depth=160 "))
		end)

		describe("the target is who is in contact now", function()
			it("a new blob closer in the fight: orders toward it", function()
				assert.equal(4, fights()) -- the scout: all of them
				local NEW = M.newBlob(10, 500, 600, 200)
				world.blobs.G[2] = NEW
				militarytm:turnLine(LINE, 110)
				assert.is_true(near(list[1], NEW, 144))
				assert.same({ 4, 8 }, { called(list), fights() }) -- all toward the new one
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
				assert.equal(4, fights())
			end)

			it("moved LINE_MOVE or less, no new order; more, a new one", function()
				BLOB.POS.x = 690
				militarytm:turnLine(LINE, 110)
				assert.equal(4, fights())
				BLOB.POS.x = 400
				militarytm:turnLine(LINE, 120)
				assert.equal(8, fights())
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

		describe("the end", function()
			local function moves()
				return #M.ordersOf(SgoTeam.CMD.MOVE)
			end

			local function going(cmd) -- the command that the units have now
				for n = 1, 4 do
					world.units[list[n].id].cmd = cmd
				end
			end

			-- a fight with a blob 100 out of the reach of the line (429), that comes toward it and stops: its units called
			local function coming()
				militarytm:endLineFight(LINE, "over", 105)
				BLOB.POS.x, BLOB.POS.z, BLOB.VELOCITY.z = 600, 500 + LINE.reach + 100, -100
				world.orders = {}
				militarytm:turnLine(LINE, 200)
				assert.same({ true, 4, 0 }, { LINE.fighting, fights(), moves() })
				BLOB.VELOCITY.z = 0
			end

			it("the fight is over at the first turn with no enemy: back to their places at once", function()
				world.blobs.G[1] = nil
				militarytm:turnLine(LINE, 130)
				assert.same({ false, 4 }, { LINE.fighting, moves() })
				assert.equal(1, #M.lines("linefight .* frames=30 .* how=gone .* held=0$"))
			end)

			it(
				"an enemy that stops before the contact does not end it, while a called unit goes to its place",
				function()
					coming()
					going(SgoTeam.CMD.FIGHT)
					militarytm:turnLine(LINE, 230)
					militarytm:turnLine(LINE, 260)
					assert.same({ true, 0, 2 }, { LINE.fighting, moves(), LINE.held })
					going(nil)
					militarytm:turnLine(LINE, 290)
					assert.same({ false, 4 }, { LINE.fighting, moves() })
					assert.equal(1, #M.lines("linefight .* how=over .* held=2$"))
				end
			)

			it("held gives no order and no target", function()
				coming()
				going(SgoTeam.CMD.FIGHT)
				local x, z, orders = list[1].fightX, list[1].fightZ, #world.orders
				BLOB.POS.x = 900 -- a place at it would be more than LINE_MOVE from the one given
				militarytm:turnLine(LINE, 230)
				assert.same({ true, orders, x, z }, { LINE.fighting, #world.orders, list[1].fightX, list[1].fightZ })
			end)

			it("an enemy that goes out of the reach of the places ends it", function()
				coming()
				going(SgoTeam.CMD.FIGHT)
				BLOB.POS.z = BLOB.POS.z + LINE.reach
				militarytm:turnLine(LINE, 230)
				assert.same({ false, 4 }, { LINE.fighting, moves() })
			end)

			it("an artillery on its way holds it from its own range, as its contact", function()
				coming()
				list[4].UNIT = setmetatable({ maxRange = 1200, artillery = true }, { __index = list[4].UNIT })
				list[4].fightX, list[4].fightZ = BLOB.POS.x, BLOB.POS.z - 960
				world.units[list[4].id].cmd = SgoTeam.CMD.FIGHT
				M.moveTo(list, 700, -800, 4, 4)
				militarytm:turnLine(LINE, 230)
				assert.is_true(LINE.fighting)
			end)

			it("at the edge: once back it takes an enemy closer to go out again", function()
				coming()
				for n = 1, 4 do
					M.moveTo(list, list[n].fightX, list[n].fightZ, n, n)
				end
				BLOB.POS.z = BLOB.POS.z + LINE.reach
				for turn = 1, 10 do
					militarytm:turnLine(LINE, 200 + 30 * turn)
					for n = 1, 4 do -- at their places
						M.moveTo(list, list[n].lineX, list[n].lineZ, n, n)
					end
				end
				assert.same({ false, 4, 4 }, { LINE.fighting, fights(), moves() })
			end)
		end)

		describe("how many", function()
			-- order 102 (pandaro): all go
			it("the whole line, a scout or an army", function()
				assert.equal(4, called(list))
				BLOB.KNOWN.THREAT.G = 1000
				militarytm:turnLine(LINE, 110)
				assert.same({ 4, 4 }, { called(list), fights() })
			end)

			it("two targets: all to the closest to the line", function()
				militarytm:endLineFight(LINE, "over", 105)
				world.orders = {}
				M.moveTo(list, 500, 300, 1, 3)
				M.moveTo(list, 3000, 300, 4, 4)
				local A, B = M.newBlob(11, 500, 600, 30), M.newBlob(12, 3000, 600, 1)
				world.blobs.G[1], world.blobs.G[2] = A, B
				militarytm:turnLine(LINE, 200)
				assert.equal(2, militarytm.lineTargetCount)
				local TARGET, atIt = militarytm.LINE_TARGETS[1], 0
				for n = 1, 4 do
					atIt = atIt + (near(list[n], TARGET, 144) and 1 or 0)
				end
				assert.same({ 4, 4 }, { atIt, fights() })
			end)

			it("who may not go to the closest goes to the next one", function()
				militarytm:endLineFight(LINE, "over", 105)
				world.orders = {}
				local A, B = M.newBlob(11, 700, 700, 30), M.newBlob(12, 500, 620, 1)
				world.blobs.G[1], world.blobs.G[2] = A, B
				LINE.x, LINE.z = 700, 600
				tactictm.MayGo = function(_, _, x)
					return x, 500, x < 640
				end
				militarytm:turnLine(LINE, 200)
				for n = 1, 4 do
					local x = fightOf(list[n])
					assert.is_true(not x or x < 640)
				end
				assert.is_true(called(list) > 0)
			end)
		end)

		describe("where", function()
			it(
				"32 units in line, an attack on a tip: all, on arcs LINE_SPACING apart from 0.8 of their range",
				function()
					tactictm.Line = function()
						return { 200, 1000, 2000 }, { 500, 500, 500 }, 3
					end
					local units = M.army(32)
					for n, behaviour in ipairs(units) do
						M.moveTo(units, 100 + 60 * n, 500, n, n)
						behaviour.lineX = nil
					end
					local BIG = lineOf(units)
					world.blobs.G[1] = M.newBlob(9, 2000, 650, 140) -- on the east tip
					militarytm:turnLine(BIG, 200)
					assert.equal(32, called(units))
					for _, behaviour in ipairs(units) do
						local x, z = fightOf(behaviour)
						if x then
							local farther = (math.sqrt((x - 2000) ^ 2 + (z - 650) ^ 2) - 144) / militarytm.LINE_SPACING
							assert.near(math.floor(farther + 0.5), farther, 1e-6)
						end
					end
				end
			)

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

			describe("the army out (order 136)", function()
				local units, ARMY ---@type table[], table
				local short, rocket, antiair ---@type table, table, table

				before_each(function()
					world.blobs.G = {}
					units = { M.unit("armpw"), M.unit("armpw"), M.unit("armrock"), M.unit("armjeth") }
					short, rocket, antiair = units[1], units[3], units[4]
					local RANGE = setmetatable({ G = 0, A = 760 }, { __index = antiair.UNIT.RANGE })
					antiair.UNIT = setmetatable({ maxRange = 760, RANGE = RANGE }, { __index = antiair.UNIT })
					M.moveTo(units, 600, 1000)
					SgoTeam.armyIs(tactictm, "advance")
					tactictm.PUSH = { x = 600, z = 1800 }
					militarytm.POST_X[0], militarytm.POST_Z[0] = 600, 1800
					ARMY = lineOf(units)
					militarytm:lineCentre(ARMY)
				end)

				local function fight(TARGET) -- a turn of its fight with TARGET: the z of the place of each unit there
					ARMY.fighting, ARMY.fightId = true, 99
					world.blobs.G[1] = TARGET
					militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = TARGET, 1
					militarytm:lineFight(ARMY, 100)
					local ZS = {}
					for n, behaviour in ipairs(units) do
						ZS[n] = behaviour.called == 99 and behaviour.fightZ or false
					end
					return ZS
				end

				it(
					"an enemy before the goal: all on the side of the army, the longer range the farther back",
					function()
						local ZS = fight(M.newBlob(20, 600, 1200, 1000))
						for n = 1, 4 do
							assert.is_true(ZS[n] and ZS[n] < 1200)
						end
						assert.is_true(ZS[3] < ZS[1] and ZS[3] < ZS[2])
						assert.is_true(ZS[4] < ZS[3])
						assert.near(1200 - 0.8 * 760, ZS[4], 1e-6)
						M.moveTo(units, 600, 1040) -- closer: the places are the same, the antiair behind the middle too
						militarytm:lineCentre(ARMY)
						assert.same(ZS, fight(world.blobs.G[1]))
					end
				)

				it("an enemy past the goal: on the side of the goal", function()
					tactictm.PUSH.z, militarytm.POST_Z[0] = 1100, 1100
					local ZS = fight(M.newBlob(20, 600, 1300, 1000))
					assert.near(1300 - 0.8 * rocket.UNIT.maxRange, ZS[3], 1e-6)
					assert.is_true(ZS[1] < 1300 and ZS[2] < 1300)
				end)

				it("an enemy farther from the goal than the army: nobody follows it", function()
					M.moveTo(units, 600, 1600)
					militarytm:lineCentre(ARMY)
					ARMY.reach = 200
					fight(M.newBlob(20, 600, 700, 1000))
					assert.is_nil(short.called)
				end)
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
			SgoTeam.armyIs(tactictm, "back")
			world.orders = {}
			militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = M.newBlob(30, 600, 700, 1000), 1
			LINE.fighting, LINE.fightId, LINE.SEEN = true, 99, {}
			LINE.ANSWERED = {}
			for n = 1, 4 do
				list[n].lineX = nil
			end
			militarytm:lineFight(LINE, 200)
			assert.same({ 0, 4 }, { fights(), #M.ordersOf(SgoTeam.CMD.MOVE) })
			SgoTeam.armyIs(tactictm, "line")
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
				SgoTeam.armyIs(tactictm, army)
				world.orders = {}
				LINE.fighting, LINE.fightId, LINE.SEEN = true, 99, {}
				LINE.ANSWERED = {}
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
			assert.same({ 0, 0, 4 }, { beyond("line"), beyond("back"), beyond("advance") })
			list[1].lineX = nil
			militarytm:linePlace(list[1], 600, 900, 300) -- of the push
			assert.equal(900, list[1].lineZ)
			SgoTeam.armyIs(tactictm, "line") -- on a leak
			M.guard(list[1])
			list[1].post, list[1].lineX = -3, nil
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
				SgoTeam.armyIs(tactictm, army)
				tactictm.PUSH = PUSH
				LINE.asked, LINE.refusedLine, LINE.refusedFar, LINE.refusedStep, LINE.refusedBack = 0, 0, 0, 0, 0
				LINE.fighting, LINE.fightId, LINE.SEEN = true, 99, {}
				LINE.ANSWERED = {}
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
			assert.same({ 4, 0, 0, 0, 0 }, refused("advance", near))
			assert.same({ 4, 0, 4, 0, 0 }, refused("advance", far))
			list[1].stepUntil = 1e6
			assert.same({ 4, 0, 0, 1, 0 }, refused("arrive", near))
			LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = 4, 0, 0, 0
			militarytm:endLineFight(LINE, "over", 260)
			local refusals = "refused=line:0,far:0,step:1,back:0,weak:0,tower:0 out=0 "
			assert.equal(1, #M.lines("linefight .* army=arrive asked=4 " .. refusals))
			assert.same({ 4, 0, 0, 0, 0 }, refused("advance", near)) -- on the march the step ends (order 142, 7)
			assert.equal(0, list[1].stepUntil)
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
				local grid = world.ai.gridgm
				local RawPosToIndex = grid.RawPosToIndex
				grid.RawPosToIndex = function(self, x, z) -- 800 is out of this map
					return RawPosToIndex(self, x, math.min(z, 700))
				end
				HITTER = M.newBlob(30, 600, 800, 216) -- as much as the four
				HITTER.hitsOurs = true
				world.blobs.G[1] = HITTER
				militarytm:endLineFight(LINE, "over", 110)
				LINE.fighting, LINE.fightId, LINE.SEEN = true, 99, {}
				LINE.ANSWERED = {}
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

			-- order 103: under twice holdRatio (0.5) there nobody goes; who is out stays till the army leaves (armyFight)
			it("nobody goes out on who hits nothing of ours, nor on whom it does not answer", function()
				local theirs = 215 -- the four are worth 216
				fireAt = function()
					return theirs, 0
				end
				HITTER.hitsOurs = false
				assert.same({ 0, 0, 4, 0, 0 }, turn(200))
				theirs, HITTER.hitsOurs, LINE.ANSWERED = 216, true, {}
				assert.same({ 0, 0, 0, 4, 0 }, turn(210))
				theirs = 215
				assert.same({ 4, 4, 0, 0, 0 }, turn(220))
				assert.equal(
					2,
					#M.lines("attack event=go units=4 called=%d+ localRatio=1.00 .* at=attack atX=600 atZ=800")
				)
				theirs = 400 -- it goes on
				assert.same({ 0, 4, 0, 0, 0 }, turn(230))
				HITTER.hitsOurs = false
				turn(240)
				assert.equal(4, #M.ordersOf(SgoTeam.CMD.MOVE))
			end)

			it("each time they go out they win there: one that steps away and hits again does not call them", function()
				local theirs = 215
				fireAt = function()
					return theirs, 0
				end
				assert.equal(4, turn(200)[1])
				theirs = 400 -- they are out: they stay
				assert.equal(4, turn(210)[2])
				HITTER.hitsOurs = false
				turn(220)
				HITTER.hitsOurs = true
				assert.same({ 0, 0, 4, 0, 0 }, turn(230))
				assert.is_truthy(LINE.ANSWERED[HITTER.id]) -- the fight goes on, on the line
				theirs = 215
				assert.equal(4, turn(240)[1])
			end)

			it("the attacks answered are written by MilitaryTM, once each, and so is who goes out", function()
				local ANSWERS = {}
				militarytm.LineAnswers = function(_, OF, id, answer)
					ANSWERS[#ANSWERS + 1] = { OF == LINE, id, answer }
				end
				assert.is_true(tactictm:Answers(LINE, HITTER))
				assert.is_true(tactictm:MayCallOut(LINE, HITTER))
				assert.same({ { true, HITTER.id, true }, { true, HITTER.id, "out" } }, ANSWERS)
				assert.same({}, LINE.ANSWERED)
				militarytm.LineAnswers = nil -- the one of the class
				assert.is_true(tactictm:Answers(LINE, HITTER))
				assert.same({ [HITTER.id] = true }, LINE.ANSWERED)
				militarytm.LineAnswers = function()
					error("answered already")
				end
				assert.is_true(tactictm:Answers(LINE, HITTER))
				militarytm.LineAnswers = nil
				assert.is_true(tactictm:MayCallOut(LINE, HITTER))
				assert.same({ [HITTER.id] = "out" }, LINE.ANSWERED)
				HITTER.hitsOurs = false -- it stops: answered still, on the line
				assert.is_false(tactictm:MayCallOut(LINE, HITTER))
				assert.same({ [HITTER.id] = true }, LINE.ANSWERED)
			end)

			it("the exchange counts there too: who has lost there does not go again", function()
				fireAt = function()
					return 200, 0
				end
				LINE.PHASE.hurt = 20
				assert.same({ 0, 0, 0, 4, 0 }, turn(200))
				LINE.PHASE.dealt = 20
				assert.same({ 4, 4, 0, 0, 0 }, turn(210))
			end)

			it(
				"leaves the fight where its unit called with the most enemy on it loses: on the line, not back",
				function()
					tactictm.Line = function()
						return { 600 }, { 500 }, 1
					end
					local ahead, attack = 400, 10
					fireAt = function(_, z)
						return z == 700 and ahead or z == 800 and attack or z == 500 and 10 or 9999, 0
					end
					turn(200)
					M.moveTo(list, 600, 700)
					M.moveTo(list, 600, 650, 4, 4)
					list[4].called = nil -- 9999 there: not looked at
					LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = 4, 0, 0, 0
					assert.is_false(tactictm:armyFight(LINE, 210)) -- 0.54
					ahead = 440
					world.orders = {}
					assert.is_true(tactictm:armyFight(LINE, 220))
					assert.same({ "line", false }, { tactictm:State(), LINE.fighting })
					assert.equal(4, #M.ordersOf(SgoTeam.CMD.MOVE))
					assert.equal(1, #M.lines("attack event=leave units=4 .* holdRatio=0.50 at=here atX=600 atZ=700"))
					assert.equal(1, #M.lines("linefight .* how=leave"))
					assert.equal(0, #M.lines("frontline"))
					attack = 300 -- the same enemy: it does not go again
					world.blobs.G[1] = HITTER
					militarytm:turnLine(LINE, 230)
					assert.is_true(LINE.fighting)
					assert.equal(0, #M.ordersOf(SgoTeam.CMD.FIGHT))
				end
			)

			it("all the army counts, as if it were there", function()
				fireAt = function()
					return 215, 0
				end
				M.moveTo(list, 600, -3000, 1, 1)
				militarytm:lineCentre(LINE)
				assert.same({ 4, 4, 0, 0, 0 }, turn(200))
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
				tactictm.phase, tactictm.gatherX, tactictm.gatherZ = "gather", 600, 500
				assert.same({ 0, 0, 4, 0, 0 }, turn(200))
				tactictm.phase = "retreat"
				assert.same({ 0, 0, 4, 0, 0 }, turn(210))
				SgoTeam.armyIs(tactictm, "back")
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

			it("who is out for one that stops goes to another that lets units out, or comes back", function()
				turn(200)
				local OTHER = M.newBlob(32, 640, 800, 1)
				HITTER.hitsOurs, HITTER.KNOWN.THREAT.G, OTHER.hitsOurs = false, 1, true
				world.blobs.G = { HITTER, OTHER }
				militarytm.LINE_TARGETS[1], militarytm.LINE_TARGETS[2], militarytm.lineTargetCount = HITTER, OTHER, 2
				turn(230)
				assert.equal(0, #M.ordersOf(SgoTeam.CMD.MOVE)) -- the places there are the same by LINE_MOVE
				OTHER.hitsOurs = false
				turn(260)
				assert.equal(4, #M.ordersOf(SgoTeam.CMD.MOVE))
			end)
		end)

		-- order 124 (G2-02): the target of the turn before is not the one of now, and why
		describe("the line linetarget", function()
			local A, B ---@type table, table

			before_each(function() -- the line fights A, the closest; B is behind it
				militarytm:endLineFight(LINE, "over", 105)
				A, B = M.newBlob(11, 600, 600, 30), M.newBlob(12, 600, 650, 30)
				world.blobs.G = { A, B }
				militarytm:turnLine(LINE, 110)
				militarytm:turnLine(LINE, 120)
				assert.equal(0, #M.lines(" linetarget "))
			end)

			local function changed(text) -- one more turn: one line, with text
				militarytm:turnLine(LINE, 130)
				assert.equal(1, #M.lines(" linetarget "))
				assert.equal(1, #M.lines("130 %d+ linetarget post=0 " .. text))
			end

			it("farther: another one is closer, nothing refused it", function()
				A.POS.z = 690
				changed("from=11 to=12 why=farther units=4 of=4 hits=0 army=line fromX=600 fromZ=690 toX=600 toZ=650$")
			end)

			local function closerTakes(places) -- B is closer and has these places, A none for the units left
				local arcs = 0
				A.POS.z = 690
				tactictm.MayCallOut = function()
					return false
				end
				tactictm.MayGo = function(_, _, x, z, OF) -- OF: a place of an arc
					arcs = arcs + (OF and 1 or 0)
					return x, z, not OF or arcs <= places
				end
			end

			it("line, not farther: a closer one takes a part, the one before refuses more units than that", function()
				closerTakes(1)
				changed("from=11 to=12 why=line units=1 of=4 ")
			end)

			it("farther: a closer one takes more units than the one before refuses", function()
				closerTakes(3)
				changed("from=11 to=12 why=farther units=3 of=4 ")
			end)

			it("weak: the count of the forces refuses it; then back to it, farther the other", function()
				local Answers = tactictm.Answers
				tactictm.Answers = function(_, _, BLOB)
					return BLOB ~= A
				end
				changed("from=11 to=12 why=weak ")
				tactictm.Answers = Answers
				militarytm:turnLine(LINE, 140)
				assert.equal(1, #M.lines("140 %d+ linetarget post=0 from=12 to=11 why=farther "))
			end)

			it("weak, and no other takes the units: to 0; then the next target, from 0", function()
				local Answers = tactictm.Answers
				tactictm.Answers = function()
					return false
				end
				changed("from=11 to=0 why=weak units=0 of=4 .* toX=0 toZ=0$")
				militarytm:turnLine(LINE, 140)
				assert.equal(1, #M.lines(" linetarget "))
				tactictm.Answers = Answers
				A.POS.z = 690
				militarytm:turnLine(LINE, 150)
				assert.equal(1, #M.lines("150 %d+ linetarget post=0 from=0 to=12 why=none units=4 "))
			end)

			it("line, tower: the place there is refused", function()
				tactictm.MayGo = function(_, _, x, z, OF) -- OF: a place of an arc
					return x, z, not OF
				end
				tactictm.MayCallOut = function()
					return false
				end
				A.hitsOurs = true
				changed("from=11 to=0 why=line units=0 of=4 hits=1 ")
				tactictm.MayGo = nil
				militarytm:turnLine(LINE, 140)
				tactictm.MayGo = function(_, _, x, z, OF) -- OF: a place of an arc
					return x, z, not OF
				end
				tactictm.MayCallOut = function()
					return true
				end
				world.ai.controlam.MetalAt = function(_, _, _, which)
					return which == "moving" and 5 or 15, 0
				end
				militarytm:turnLine(LINE, 150)
				assert.equal(1, #M.lines("150 %d+ linetarget post=0 from=11 to=0 why=tower "))
			end)

			it("away: no contact and it does not come toward the line; lane: out of ours", function()
				A.POS.z = 3000
				changed("from=11 to=12 why=away ")
				tactictm.InLane = function(_, _, z)
					return z ~= B.POS.z
				end
				A.POS.z = 600
				militarytm:turnLine(LINE, 140)
				assert.equal(1, #M.lines("140 %d+ linetarget post=0 from=12 to=11 why=lane "))
			end)

			it("gone: no blob has its name; dead: its units are", function()
				local enemyam = world.ai.enemyam
				world.blobs.G = { B }
				changed("from=11 to=12 why=gone .* fromX=600 fromZ=600 ")
				local alive, i = true, world.grid:RawPosToIndex(B.POS.x, B.POS.z)
				enemyam.LIST = { { id = 77, INDEX = i, layer = "G" } }
				enemyam.Alive = function(_, id)
					return alive or id ~= 77
				end
				world.ai.damageam = {
					Destroyed = function()
						return 0, 0
					end,
				}
				militarytm:turnLine(LINE, 140)
				alive, world.blobs.G = false, { A }
				militarytm:turnLine(LINE, 150)
				assert.equal(1, #M.lines("150 %d+ linetarget post=0 from=12 to=11 why=dead "))
			end)

			it("the end of the fight says nothing, and the next one starts with no target before", function()
				world.blobs.G = {}
				militarytm:turnLine(LINE, 130)
				assert.is_false(LINE.fighting)
				world.blobs.G = { B }
				militarytm:turnLine(LINE, 140)
				assert.equal(0, #M.lines(" linetarget "))
			end)

			it("the black box off: no line, nothing kept", function()
				world.env.DebugGM.BLACKBOX, LINE.AIM = false, nil
				A.POS.z = 690
				militarytm:turnLine(LINE, 130)
				assert.equal(0, #M.lines(" linetarget "))
				assert.is_nil(LINE.AIM)
			end)
		end)

		it("writes the orders in the line linefight", function()
			world.blobs.G[1] = M.newBlob(10, 500, 650, 30)
			militarytm:turnLine(LINE, 130)
			militarytm:endLineFight(LINE, "over", 160)
			assert.equal(
				1,
				#M.lines("linefight post=0 units=4 metal=1 frames=60 .* orders=2 targets=2 gap=30 called=4 line=4")
			)
		end)
	end)

	describe("the push", function()
		local estimate, t2

		local function apart() -- the army in two halves far from each other, closer to the spot 5: it has to gather
			for n = 1, #list do
				M.moveTo(list, n % 2 == 1 and 650 or 100, n % 2 == 1 and 100 or 2000, n, n)
			end
		end

		before_each(function()
			estimate, t2 = 1.5, 0
			local pushStart = tactictm.pushStart
			tactictm.pushStart = function(self, frame) -- after the middle of the army of now, as in turnLines
				local LINE, x, z = militarytm.LINES[0], 0, 0
				for n = 1, LINE and LINE.count or 0 do
					local unitX, unitZ = LINE.MEMBERS[n]:Position()
					x, z = x + unitX / LINE.count, z + unitZ / LINE.count
					LINE.MEMBERS[n].lineAtX, LINE.MEMBERS[n].lineAtZ = unitX, unitZ
				end
				if x > 0 then
					LINE.x, LINE.z = x, z
				end
				return pushStart(self, frame)
			end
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
				world.ai.alliesam.Base = function()
					return 300, 1000
				end
				M.moveTo(list, 1300, 1000)
				M.moveTo(list, 1300, 200, 1, 1)
				M.moveTo(list, 1300, 1800, 2, 2)
				world.frame = 10
				assert.is_nil(militarytm:PushRepair()) -- no push
				tactictm:pushStart(10) -- the units apart: it gathers
				world.frame = 11
				local x, z, radius, move = militarytm:PushRepair()
				assert.same({ 1300 - 180, 1000, 150 }, { x, z, move })
				assert.is_true(math.abs(radius - math.sqrt(180 * 180 + 800 * 800)) < 0.01)
				M.moveTo(list, 700, 500) -- together: it goes
				tactictm:pushStart(10 + 600)
				assert.equal(5, pushed())
				M.moveTo(list, 1000, 1000)
				world.frame = 12
				x, z, radius = militarytm:PushRepair() -- the line of the spot not made yet: the front line
				assert.same({ 1000 - 180, 1000, 180 }, { x, z, radius })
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

		it("tries a target over twice holdRatio of its place, 2 advance (1 - the boldness), with the trust", function()
			local LINE = frontLine(3)
			militarytm.Estimate = function(_, _, x)
				return x == 600 and estimate or 0.1
			end
			estimate, bold = 1.6, 0.2 -- 2 * 0.8, not over
			assert.same({ 2, nil, "estimate" }, { tactictm:pushVote(LINE) })
			bold = 0.3 -- over 1.4
			local count, best = tactictm:pushVote(LINE)
			assert.same({ 2, 9 }, { count, best.i })
			assert.equal(1.6, best.targetRatio)
			advance = 0.9 -- farther from us: over 2.52
			assert.same({ 2, nil, "estimate" }, { tactictm:pushVote(LINE) })
			advance = 0.4 -- over 1.12
			assert.equal(9, select(2, tactictm:pushVote(LINE)).i)
			world.frame = 600 * 30
			world.ages[9] = 300 * 30 -- the trust 0.5
			assert.same({ 2, nil, "estimate" }, { tactictm:pushVote(LINE) })
			fireAt = function() -- nobody there, but the place never seen: no trust, never
				return 0, 0
			end
			world.ages[9] = 600 * 30
			tactictm:pushVote(LINE)
			assert.equal(0, tactictm:raceAt(9).targetRatio)
		end)

		it(
			"starts with any units at the front, one too, the estimate at the spot over 1; not while T2 (order 53)",
			function()
				postTurn()
				SQUAD.MEMBERS = { list[1] } -- all the army of the team
				M.moveTo(list, 700, 500) -- one alone is together: it goes at once
				frontLine(1)
				estimate = 1
				tactictm:pushStart(100)
				assert.is_nil(pushed())
				t2, estimate = 1, 1.5 -- our advanced lab being built
				tactictm:pushStart(100)
				assert.is_nil(pushed())
				t2 = 0
				tactictm:pushStart(100)
				assert.same({ 5, "advance" }, { pushed(), tactictm:State() })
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
			SgoTeam.armyIs(tactictm, "advance")
			setPush(5)
			frontLine(2)
			list[1].lineX = nil
			list[2].post, list[2].lineX = -2, nil
			local fights, moves = #M.ordersOf(SgoTeam.CMD.FIGHT), #M.ordersOf(SgoTeam.CMD.MOVE)
			militarytm:linePlace(list[1], 600, 700, 100)
			militarytm:linePlace(list[2], 700, 500, 100)
			assert.same({ fights + 1, moves + 1 }, { #M.ordersOf(SgoTeam.CMD.FIGHT), #M.ordersOf(SgoTeam.CMD.MOVE) })
		end)

		-- order 139 (pandaro)
		describe("the gather around the middle of the army", function()
			before_each(function()
				PUSHABLE = { 5 }
			end)

			it("goes with 3 of 4 within 600 of the middle of now, never before (orders 42, 88)", function()
				postTurn()
				local LINE = frontLine(4)
				apart()
				tactictm:pushStart(100)
				assert.is_nil(pushed())
				assert.same({ 100, 100 }, { tactictm.gatherX, tactictm.gatherZ })
				assert.equal(1, #M.lines("event=gather units=4 .* centreX=100 centreZ=100 "))
				local XS, ZS, points = militarytm:linePoints(LINE)
				assert.same({ 100, 100, 1 }, { XS[1], ZS[1], points })
				M.moveTo(list, 700, 1000, 1, 2)
				tactictm:pushStart(150)
				assert.is_nil(pushed())
				XS, ZS = militarytm:linePoints(LINE)
				assert.same({ 100, 100 }, { XS[1], ZS[1] }) -- the places stay
				M.moveTo(list, 700, 1000, 3, 3) -- the fourth at 100, 2000
				tactictm:pushStart(200)
				assert.equal(5, pushed())
				assert.equal("advance", tactictm.phase)
				assert.equal(1, #M.lines("event=gather units")) -- once
				assert.equal(1, #M.lines("event=start units=4 .* would=yes fix=1.000 nofix=yes wide=0 "))
				setPush(nil)
				SgoTeam.armyIs(tactictm, "line") -- again, the units far: not after a minute either
				frontLine(4)
				apart()
				tactictm:pushStart(1000)
				tactictm:pushStart(1000 + 1800)
				assert.is_nil(pushed())
				assert.equal("gather", tactictm.phase)
			end)

			it("together already, far from the line: it goes at once, from where it is", function()
				postTurn()
				frontLine(4)
				M.moveTo(list, 300, 1900)
				local orders = #world.orders
				tactictm:pushStart(100)
				assert.same({ 5, "advance" }, { pushed(), tactictm.phase })
				assert.equal(1, #M.lines("event=start .* wide=0 "))
				assert.equal(orders, #world.orders)
			end)

			-- order 140, 2 (pandaro): the median, not the mean
			it("three close and one very far that never moves: the places around the three, and it goes", function()
				postTurn()
				local LINE = frontLine(4)
				M.moveTo(list, 700, 500, 1, 1)
				M.moveTo(list, 900, 600, 2, 2)
				M.moveTo(list, 1500, 1300, 3, 3)
				M.moveTo(list, 1900, 9000, 4, 4)
				tactictm:pushStart(100)
				assert.is_nil(pushed())
				assert.same({ 900, 600 }, { tactictm.gatherX, tactictm.gatherZ })
				assert.equal(1, #M.lines("event=gather units=4 .* centreX=900 centreZ=600 "))
				local XS, ZS = militarytm:linePoints(LINE)
				assert.same({ 900, 600 }, { XS[1], ZS[1] })
				M.moveTo(list, 900, 700, 3, 3)
				tactictm:pushStart(150)
				assert.equal(5, pushed())
				assert.equal(1, #M.lines("event=start units=4 .* wide=223 "))
				assert.is_true(LINE.z > 2000) -- the mean, of the vote and the march
			end)

			it("one very far of nine does not hold it; four and four far from each other do", function()
				list = M.army(9)
				postTurn()
				frontLine(9)
				M.moveTo(list, 700, 100, 1, 5)
				M.moveTo(list, 700, 1900, 6, 9)
				tactictm:pushStart(100)
				assert.is_nil(pushed())
				M.moveTo(list, 700, 500, 1, 8)
				M.moveTo(list, 700, 5000, 9, 9)
				tactictm:pushStart(200)
				assert.equal(5, pushed())
				setPush(nil)
				SgoTeam.armyIs(tactictm, "line")
				frontLine(8)
				M.moveTo(list, 700, 100, 1, 4)
				M.moveTo(list, 700, 1900, 5, 8)
				tactictm:pushStart(300)
				assert.is_nil(pushed())
			end)

			it("a big army in its rows, beyond GATHER_REACH: it goes; the rows wider: not (orders 95, 136)", function()
				list = M.army(120)
				postTurn()
				local LINE = frontLine(120)
				local most = militarytm.RowShape(LINE, 120)
				local function rows(space)
					for n = 1, 120 do
						local row = math.floor((n - 1) / most)
						M.moveTo(list, 500 + (n - 1) % most * 60, 100 + row * space, n, n)
					end
				end
				rows(150)
				tactictm:pushStart(100)
				assert.is_nil(pushed())
				rows(60)
				tactictm:pushStart(200)
				assert.is_true(militarytm:unitsNear(LINE, LINE.x, LINE.z, militarytm.GATHER_REACH) < 90)
				assert.equal(5, pushed())
			end)

			it("a tower over the middle: its places out of the fire; it goes, though nobody is in its own", function()
				postTurn()
				local LINE = frontLine(4)
				M.moveTo(list, 505, 505)
				M.moveTo(list, 10, 1900, 1, 1)
				M.moveTo(list, 1900, 10, 4, 4)
				tactictm:pushStart(100)
				assert.is_nil(pushed())
				world.ai.alliesam.Base = function()
					return 300, 1000
				end
				for i, CELL in ipairs(world.grid.CELLS) do
					world.threat[i] = CELL.POS.z < 768 and 100 or nil
				end
				militarytm:linePlaces(LINE, 100)
				for n, behaviour in ipairs(list) do
					assert.is_true(behaviour.lineZ >= 768)
					M.moveTo(list, behaviour.lineX, behaviour.lineZ + 200, n, n)
				end
				tactictm:pushStart(150)
				assert.equal(5, pushed())
			end)

			it("the middle where nobody can stand, a cliff: it goes with the units together beside it", function()
				postTurn()
				frontLine(4)
				apart()
				tactictm:pushStart(100)
				for n = 1, 4 do
					M.moveTo(list, 1100 + 60 * n, 1050, n, n)
				end
				tactictm:pushStart(150)
				assert.equal(5, pushed())
			end)

			it("another target while it gathers: no unit has a new order", function()
				tactictm.ClosestFront = function(_, x)
					return x, 500, 0
				end
				postTurn()
				local LINE = frontLine(4)
				apart()
				tactictm:pushStart(100)
				militarytm:linePlaces(LINE, 100)
				assert.equal(5, gathering())
				local orders = #world.orders
				assert.is_true(orders > 0)
				PUSHABLE = { 6 }
				tactictm:pushStart(101)
				assert.equal(6, gathering())
				militarytm:linePlaces(LINE, 101)
				assert.equal(orders, #world.orders)
			end)
		end)

		it("writes at the start the estimate of now, not the one of the start of the gather", function()
			postTurn()
			frontLine(4)
			apart()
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
				SgoTeam.armyIs(tactictm, "advance")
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

			it("called to a fight while it waits: after it, it waits where it is, not back where it was", function()
				setPush(5)
				tactictm.PUSH.x, tactictm.PUSH.z = 3000, 500
				SgoTeam.armyIs(tactictm, "advance")
				middle(1000, 500)
				M.moveTo(list, 1650, 500, 1, 1)
				list[1].lineX = nil
				assert.same({ 1650, 500 }, place(3000, 500))
				militarytm.FIGHT_UNITS, list[1].lineAtX, list[1].lineAtZ = { list[1] }, 1650, 500
				assert.equal(1, militarytm:arcPlaces(LINE, M.newBlob(9, 2100, 500, 100)))
				M.moveTo(list, 1900, 500, 1, 1)
				assert.same({ 1900, 500 }, place(3000, 500))
			end)

			it("on the way to the target, under a tower it does not stand still (order 95)", function()
				setPush(5)
				SgoTeam.armyIs(tactictm, "advance")
				tactictm.PUSH.x, tactictm.PUSH.z = 1000, 500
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
					SgoTeam.armyIs(tactictm, "advance")
					middle(2000, 500)
					M.moveTo(list, 2000, 500)
					world.orders = {}
					tactictm:pushEnd(LINE, "done", 100, 1)
					assert.equal("retreat", tactictm.phase)
					assert.equal("returning", tactictm:pushBlock())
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
					assert.equal("line", tactictm.phase)
				end
			)

			it("half of the army not in the line: no gather (sparse); the group of raiders does not count", function()
				LINE = frontLine(2)
				LINE.force = 108
				tactictm:pushStart(100)
				assert.not_equal("gather", tactictm.phase)
				assert.equal(1, #M.lines("pushwait why=sparse units=2"))
				for n = 1, 2 do
					M.guard(list[n])
					militarytm:leave(list[n])
				end
				assert.is_false(tactictm:armySparse())
			end)
		end)

		-- order 67: the vote again at every turn of the gather; order 59: T2
		it("the gather falls with no target tried (estimate), no cell in the race (nocell), or T2", function()
			postTurn()
			frontLine(3)
			apart()
			tactictm:pushStart(100)
			assert.equal(5, gathering())
			estimate = 0.4
			tactictm:pushStart(300)
			assert.not_equal("gather", tactictm.phase)
			local CANCEL =
				"push spot=5 x=600 z=600 event=cancel units=3 metal=300 killed=0 lost=0 estimate=0.40 repair=0 why=estimate"
			assert.equal(1, #M.lines(CANCEL))
			for _, case in ipairs({ "nocell", "t2" }) do
				t2, PUSHABLE, estimate = 0, { 5 }, 1.5
				tactictm:pushStart(400)
				assert.equal("gather", tactictm.phase)
				if case == "nocell" then
					PUSHABLE = {}
				else
					t2 = 1
				end
				tactictm:pushStart(500)
				assert.not_equal("gather", tactictm.phase)
				assert.equal(1, #M.lines("event=cancel .*why=" .. case))
			end
		end)

		it("who comes out of the lab waits on the line: the gather goes on, and goes without it (order 124)", function()
			SQUAD.MEMBERS[4], SQUAD.MEMBERS[3] = nil, nil
			postTurn()
			local LINE = frontLine(2)
			LINE.force = 108
			apart()
			tactictm:pushStart(100)
			assert.equal("gather", tactictm.phase)
			SQUAD.MEMBERS[3], SQUAD.MEMBERS[4] = list[3], list[4] -- half of the metal is not of the line
			postTurn()
			assert.same({ 0, 0, -2, -2 }, posts())
			tactictm:pushStart(200)
			assert.equal("gather", tactictm.phase)
			M.moveTo(list, 700, 500, 1, 2)
			tactictm:pushStart(300)
			assert.equal("advance", tactictm.phase)
			assert.equal(0, #M.lines("event=cancel"))
			assert.equal(1, #M.lines("event=start units=2 metal=108"))
			militarytm.POST_ORDER[-2] = nil -- nobody waits: all are of the army
			assert.equal(4 * 54, militarytm:armyMetal())
		end)

		it("who comes out of the lab before the next turn of the gather waits on the line too (order 124)", function()
			SQUAD.MEMBERS[4] = nil
			postTurn()
			frontLine(3)
			apart()
			tactictm:pushStart(100)
			assert.equal("gather", tactictm.phase)
			list[4].post = nil
			SQUAD.MEMBERS[4] = list[4]
			militarytm:postSquad(SQUAD)
			assert.same({ 0, 0, 0, -2 }, { list[1].post, list[2].post, list[3].post, list[4].post })
			postTurn()
			assert.equal(-2, list[4].post)
		end)

		it("writes why it does not start: when the reason changes, and every 15 seconds (order 40)", function()
			tactictm:pushStart(100)
			assert.equal(1, #M.lines("pushwait why=nofront units=0 fighting=no cells=0 estimate=0.00"))
			postTurn()
			frontLine(2)
			t2 = 1
			tactictm:pushStart(110)
			tactictm:pushStart(120) -- the same reason
			local LINE = "pushwait why=t2 units=2 fighting=no cells=0 estimate=0.00"
			assert.same({ 1, 1 }, { #M.lines(LINE), #M.lines("pushwait why=t2") })
			tactictm:pushStart(110 + 450)
			assert.equal(2, #M.lines("pushwait why=t2"))
			t2, estimate, tactictm.fight = 0, 1, true
			tactictm:pushStart(1100)
			assert.equal(1, #M.lines("pushwait why=hold units=2 fighting=no cells=0 estimate=0.00"))
			tactictm.fight = false
			tactictm:pushStart(1105)
			assert.equal(1, #M.lines("pushwait why=estimate units=2 fighting=no cells=2 estimate=1.00"))
			PUSHABLE = {}
			tactictm:pushStart(1110)
			assert.equal(1, #M.lines("pushwait why=nocell units=2 fighting=no cells=0 estimate=0.00"))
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
		it("arrived it stays with its target, and ends under holdRatio there (order 102)", function()
			postTurn()
			frontLine(3)
			tactictm:pushStart(200)
			tactictm.phase = "arrive"
			estimate = 0.95 -- between the two limits: it goes on
			postTurn()
			assert.equal(5, pushed())
			estimate = 0.4
			postTurn()
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=exit .* end=exit$"))
			assert.equal(
				1,
				#M.lines(
					"event=exit .* localRatio=0.40"
						.. " exchange=1.00 edge=0.40 advance=0.50 caution=0.50 holdRatio=0.50 at=target atX=600 atZ=600"
				)
			)
			assert.equal(1, #M.lines("frontline from=arrive to=line why=disadvantage"))
		end)

		-- order 138, 3 (pandaro)
		describe("gathered, with another team that gathers", function()
			local TEAM, B, C = SgoTeam.TEAM, 11, 12
			local signalsam ---@type table
			local draw ---@type number

			before_each(function()
				postTurn()
				frontLine(3)
				M.moveTo(list, 700, 500) -- together
				signalsam = world.ai.signalsam
				world.ai.alliesam.TEAMS = { TEAM, B, C }
				draw = 0
				world.env.math.random = function()
					return draw
				end
			end)

			local function turn(frame)
				tactictm:pushStart(frame)
				return tactictm.phase
			end

			it(
				"it waits by the part of the other over the one it needs, drawn once, and goes when that goes",
				function()
					signalsam:GatherAt(B, 0.5)
					draw = 0.66
					assert.equal("gather", turn(100))
					assert.equal(1, #M.lines("gatherwait event=draw chance=0.67 waits=yes other=11 part=0.50$"))
					draw = 0.99
					signalsam:GatherAt(B, 0.1)
					signalsam:GatherAt(C, 0.7)
					assert.equal("gather", turn(200))
					signalsam:GatherEnds(B, "start")
					assert.equal("advance", turn(300))
					assert.equal(5, pushed()) -- to its own target
					assert.equal(1, #M.lines("event=draw"))
					assert.equal(1, #M.lines("gatherwait event=end other=11 how=start frames=200 goes=yes$"))
					assert.is_nil(signalsam.GATHERS[TEAM])
				end
			)

			it("the draw against it: it goes at once", function()
				signalsam:GatherAt(B, 0.5)
				draw = 0.67
				assert.equal("advance", turn(100))
				assert.equal(1, #M.lines("event=draw chance=0.67 waits=no "))
				assert.equal(0, #M.lines("event=end"))
			end)

			it("the gather waited for falls, or its team dies: it goes at its turn, with no other draw", function()
				for _, how in ipairs({ "cancel", "dead" }) do
					signalsam:GatherAt(B, 0.5)
					assert.equal("gather", turn(100))
					signalsam:GatherAt(C, 0.75)
					if how == "dead" then
						signalsam:TeamGone(B)
					else
						signalsam:GatherEnds(B, how)
					end
					assert.equal("advance", turn(157))
					assert.equal(1, #M.lines("gatherwait event=end other=11 how=" .. how .. " frames=57 goes=yes$"))
					tactictm:pushEnd(nil, "dead", 200, 0)
					tactictm.phase = "line"
					signalsam:GatherEnds(C, "start")
				end
				assert.equal(2, #M.lines("event=draw"))
			end)

			it("the one waited for comes no closer to its middle: it goes; nobody draws for that one", function()
				signalsam:GatherAt(B, 0.5, 900)
				assert.equal("gather", turn(100))
				signalsam:GatherAt(B, 0.5, 800)
				assert.equal("gather", turn(157))
				signalsam:GatherAt(B, 0.6, 800)
				assert.is_nil(tactictm:gatherAhead())
				assert.equal("advance", turn(214))
				assert.equal(1, #M.lines("gatherwait event=end other=11 how=still frames=114 goes=yes$"))
			end)

			it("tells how far its units are from its middle, and if they come closer", function()
				M.moveTo(list, 700, 1900)
				M.moveTo(list, 700, 100, 1, 1)
				turn(100)
				local GATHER = signalsam.GATHERS[TEAM]
				assert.near(1800 / 3, GATHER.far, 0.01)
				assert.is_false(GATHER.still)
				M.moveTo(list, 700, 200, 1, 1)
				turn(157)
				assert.is_false(GATHER.still)
				turn(214)
				assert.is_true(GATHER.still)
			end)

			it("no other gathers, or only who waits: no draw. Of two, the one farther on", function()
				assert.equal("advance", turn(100))
				tactictm:pushEnd(nil, "dead", 150, 0)
				tactictm.phase = "line"
				signalsam:GatherAt(B, 0.75).waits = signalsam:GatherAt(C, 0.3)
				turn(200)
				assert.equal(0, #M.lines(" other=11 "))
				assert.equal(1, #M.lines("event=draw chance=0.40 waits=yes other=12 "))
				signalsam.GATHERS[B].waits = nil
				assert.equal(signalsam.GATHERS[B], tactictm:gatherAhead())
			end)

			it("who is waited for waits for nobody", function()
				apart()
				signalsam:GatherAt(C, 0.7)
				assert.equal("gather", turn(100))
				signalsam:GatherAt(B, 1).waits = signalsam.GATHERS[TEAM]
				M.moveTo(list, 700, 500)
				assert.equal("advance", turn(200))
				assert.equal(0, #M.lines("event=draw"))
			end)

			it("while it waits it still gathers, and its gather falls", function()
				signalsam:GatherAt(B, 0.75)
				turn(100)
				t2 = 1
				assert.equal("line", turn(200))
				assert.equal(1, #M.lines("gatherwait event=end other=11 how=own frames=100 goes=no$"))
				assert.is_nil(signalsam.GATHERS[TEAM])
				t2 = 0
				turn(300)
				assert.equal(2, #M.lines("event=draw")) -- another gather, another draw
			end)

			it("tells the part of its army that is there", function()
				M.moveTo(list, 700, 900, 1, 1)
				M.moveTo(list, 700, 100, 2, 2)
				M.moveTo(list, 700, 1800, 3, 3)
				turn(100)
				assert.near(1 / 3, signalsam.GATHERS[TEAM].part, 1e-6)
			end)

			it("three teams, whatever the draws: nobody waits for one that waits, and all go", function()
				local state = 7
				local function chance()
					state = (state * 1103515245 + 12345) % 2147483648
					return math.floor(state / 65536) % 1000 / 1000
				end
				world.env.math.random = chance
				local waited = 0
				for _ = 1, 300 do
					local LEFT = {}
					for _, team in ipairs({ TEAM, B, C }) do
						LEFT[team] = setmetatable({ teamId = team, ai = world.ai }, { __index = tactictm })
						signalsam:GatherAt(team, chance())
					end
					for turns = 1, 40 do
						for team, TACTIC in pairs(LEFT) do
							local part = math.min(1, signalsam.GATHERS[team].part + chance() / 4)
							local GATHER = signalsam:GatherAt(team, part)
							if part >= 0.75 and TACTIC:mayStart(GATHER, turns) then
								signalsam:GatherEnds(team, "start")
								LEFT[team] = nil
							end
							if GATHER.waits then
								waited = waited + 1
								assert.is_nil(GATHER.waits.waits)
							end
						end
					end
					assert.is_nil(next(LEFT))
				end
				assert.is_true(waited > 100)
			end)
		end)

		-- order 144, 4 (pandaro): the spy on the exchange by the damage (order 143), the black box alone
		describe("the count of before, by the dead", function()
			local LINE ---@type table

			local function fire(theirs, ours) -- the same at every place
				fireAt = function()
					return theirs, ours - militarytm.LineMetal(LINE)
				end
			end

			before_each(function()
				postTurn()
				M.moveTo(list, 700, 500)
				LINE = frontLine(3)
				LINE.reach = 300
				militarytm.lineTargetCount = 0
			end)

			it("the black box off: the sums of the dead are not there", function()
				local x, z = list[1]:Position()
				for _, on in ipairs({ false, true }) do
					world.env.DebugGM.BLACKBOX = on
					militarytm:turnLine(LINE, 600)
					militarytm:LineKill(list[1].UNIT, 54, x, z)
					militarytm:LineDead(list[1])
					local killed, lost = on and 54 or nil, on and 54 or nil
					assert.same({ on, killed, lost }, { LINE.FOES ~= nil, LINE.foeKilled, LINE.foeLost })
				end
				world.env.DebugGM.BLACKBOX = false
				LINE.foeKilled = nil
				fire(100, 200)
				local READ = tactictm:readAt("here", LINE, 700, 500)
				assert.same({ nil, "" }, { READ.oldEdge, tactictm:readText(READ) })
			end)

			it("one killed by a tower near the army changes the count of before, not the one of now", function()
				fire(100, 200)
				militarytm:lineFoes(LINE)
				local text = " exchange=1.00 edge=2.00 .* oldexchange=%s oldedge=%s$"
				local function read()
					return tactictm:readText(tactictm:readAt("here", LINE, 700, 500))
				end
				assert.truthy(read():find(text:format("1.00", "2.00")))
				militarytm:LineKill(list[1].UNIT, 100, list[1]:Position())
				assert.truthy(read():find(text:format("2.00", "4.00")))
				militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = { id = 40 }, 1
				militarytm:lineFoes(LINE) -- the first it meets
				assert.equal(100, LINE.foeKilled)
				militarytm.LINE_TARGETS[1] = { id = 41 }
				militarytm:lineFoes(LINE) -- another one
				assert.truthy(read():find(text:format("1.00", "2.00")))
			end)

			it(
				"flip: it leaves and would have stayed, in its lines; it stays and would have left, a line apart",
				function()
					militarytm:lineFoes(LINE)
					fire(100, 200)
					tactictm:pushStart(100)
					assert.equal(5, pushed())
					fire(100, 60) -- 0.6 for 0.5
					LINE.PHASE.hurt, LINE.foeLost = 0, 100
					assert.is_false(tactictm:armyFight(LINE, 200)) -- 0.3 by the dead
					assert.equal(
						1,
						#M.lines(" oldcount stays=push localRatio=0.60 .* oldexchange=0.50 oldedge=0.30 flip=yes$")
					)
					LINE.PHASE.hurt, LINE.foeLost = 100, 0
					assert.is_true(tactictm:armyFight(LINE, 300))
					assert.equal(
						1,
						#M.lines(" push .* event=leave .* edge=0.30 .* oldexchange=1.00 oldedge=0.60 flip=yes")
					)
					assert.equal(1, #M.lines(" frontline .* to=line why=disadvantage .* oldedge=0.60 flip=yes$"))
					LINE.PHASE.hurt, LINE.foeLost = 100, 100 -- on the line the same: back, and no flip
					assert.is_true(tactictm:armyFight(LINE, 400))
					assert.equal(1, #M.lines(" frontline from=line to=back .* oldexchange=0.50 oldedge=0.30$"))
					assert.equal(1, #M.lines(" oldcount "))
				end
			)

			it("flip: an attack answered, or not", function()
				militarytm:lineFoes(LINE)
				local BLOB = M.newBlob(40, 700, 560, 100)
				fire(100, 90) -- 0.9 for 1
				LINE.foeKilled = 100
				assert.is_false(tactictm:Answers(LINE, BLOB))
				assert.equal(1, #M.lines(" oldcount stays=attack .* oldedge=1.80 flip=yes$"))
				LINE.PHASE.dealt, LINE.foeKilled = 100, 0
				assert.is_true(tactictm:Answers(LINE, BLOB))
				assert.equal(1, #M.lines(" attack event=go .* oldedge=0.90 flip=yes$"))
			end)
		end)

		-- order 137 (pandaro): what a push found; orders 138, 139: the next one starts by what it guesses from it
		describe("what it finds", function()
			local LINE ---@type table
			local ENOUGH = 100000 -- the metal of our side that never leaves

			before_each(function()
				postTurn()
				M.moveTo(list, 700, 500) -- together: it goes at once
				LINE = frontLine(3)
				LINE.reach, LINE.range = 300, 300
			end)

			-- a push starts with theirs read at its target, ours the metal of our side; with stays, none does
			local function start(theirs, ours, stays)
				local support = (ours or ENOUGH) - militarytm.LineMetal(LINE)
				fireAt = function()
					return theirs, support
				end
				tactictm.phase = "line"
				tactictm:pushStart(100)
				assert.equal(not stays and 5 or nil, pushed())
			end

			local function turn(theirs) -- a turn of the army with theirs on our unit with the most on it
				fireAt = function()
					return theirs, ENOUGH
				end
				assert.is_false(tactictm:armyFight(LINE, 200))
			end

			local function kill(name)
				local UNIT = world.DEFS[world.ids[name]]
				militarytm:LineKill(UNIT, UNIT.metalCost, list[1]:Position())
			end

			local function finds(theirs, known) -- a whole push that finds theirs, of the army known then
				world.enemyArmy = known or world.enemyArmy
				start(0)
				turn(theirs)
				tactictm:pushEnd(LINE, "exit", 300, 0)
			end

			it("the most enemy on it at a turn, not the last nor the sum", function()
				start(0)
				turn(200)
				turn(900)
				turn(400)
				tactictm:pushEnd(LINE, "exit", 300, 0)
				assert.equal(1, #M.lines("event=exit .* found=900 foundkill=900 memory=1.000 known=0 end=exit$"))
			end)

			it("with the ones killed till then: only who fires at the ground", function()
				local PW = world.DEFS[world.ids.armpw]
				world.enemyArmy, world.enemyPile = 2000, 200
				start(0)
				turn(900)
				PW.metalCost = 600
				kill("armmex")
				turn(900)
				kill("armpw")
				turn(500)
				PW.metalCost = 54
				tactictm:pushEnd(LINE, "exit", 300, 0)
				assert.equal(1, #M.lines("event=exit .* found=900 foundkill=1100 memory=0.500 known=2200 end=exit$"))
			end)

			it("one killed under way: the part of its metal already in it (order 143)", function()
				local PW = world.DEFS[world.ids.armpw]
				local x, z = list[1]:Position()
				local dead = M.newID()
				SgoTeam.place(world, dead, "armpw", 1, x, z, SgoTeam.ENEMY_TEAM)
				world.ai.enemyam.ENEMY_TEAMS = { [SgoTeam.ENEMY_TEAM] = true }
				start(0)
				local killed = LINE.PHASE.killed
				world.units[dead].beingBuilt, world.units[dead].progress = true, 0.1
				militarytm:UnitDead(SgoTeam.engineUnit(world, dead))
				assert.near(0.1 * PW.metalCost, LINE.PHASE.killed - killed, 1e-9)
				assert.near(0.1 * PW.metalCost, tactictm.FOUND.killed, 1e-9)
				world.units[dead].beingBuilt = false
				militarytm:UnitDead(SgoTeam.engineUnit(world, dead))
				assert.near(1.1 * PW.metalCost, tactictm.FOUND.killed, 1e-9)
			end)

			it("another target: the line switch has the ones of the old, the new starts again; one memory", function()
				world.enemyArmy = 1800
				start(0)
				turn(900)
				kill("armpw")
				tactictm:pushVote(LINE)
				local T = tactictm:raceAt(world.grid:RawPosToIndex(900, 600))
				tactictm:targetWins(LINE, T)
				tactictm:pushSwitch(LINE, T, 250, "stack")
				assert.equal(1, #M.lines("event=switch .* why=stack .* found=900 foundkill=900$"))
				turn(300)
				tactictm:pushEnd(LINE, "exit", 300, 0)
				assert.equal(1, #M.lines("event=exit .* found=300 foundkill=300 memory=0.500 known=1800 end=exit$"))
			end)

			it("the army dead: the most before its end, and the memory", function()
				world.enemyArmy = 1800
				start(0)
				turn(900)
				for _, behaviour in ipairs(list) do
					behaviour.post = nil
				end
				SQUAD.escorting = false
				militarytm:turnLines(300)
				assert.is_nil(pushed())
				assert.equal(
					1,
					#M.lines("event=dead units=0 .* found=900 foundkill=900 memory=0.500 known=1800 end=dead$")
				)
			end)

			it("the memory: the part found of the army known, then half and half; it is of the army of now", function()
				finds(300, 1000)
				assert.near(0.3, tactictm.memory, 1e-9)
				finds(600, 1000)
				assert.near(0.45, tactictm.memory, 1e-9)
				world.enemyArmy, world.enemyPile = 1500, 500 -- the ones gone out of sight too
				start(100)
				assert.near(900, tactictm:guessed(100), 1e-9)
				assert.equal(1, #M.lines("event=start .* theirs=100 .* memory=0.450 known=2000 guess="))
			end)

			it("the guess is never under the enemy read (order 139)", function()
				finds(200, 1000) -- 200 of the 1000 known now
				start(1500)
				assert.equal(1, #M.lines("event=start .* theirs=1500 .* memory=0.200 known=1000 guess=1500 would=yes "))
			end)

			it("found more than the army known, or with none known: all of it, 1 (order 139)", function()
				finds(900, 600)
				assert.equal(1, tactictm.memory)
				tactictm.memory = nil
				finds(900, 0)
				assert.equal(1, tactictm.memory)
				start(0) -- none known now: none guessed
				assert.equal(1, #M.lines("event=start .* memory=1.000 known=0 guess=0 would=yes "))
			end)

			it("with no memory the guess is the enemy read", function()
				start(1000)
				assert.equal(1, #M.lines("event=start .* theirs=1000 .* memory=%-1.000 known=0 guess=1000 would=yes "))
			end)

			it("none read, a high memory: it does not go; with our towers there it does (order 138)", function()
				bold = 0.42 -- twice holdRatio 1.16
				tactictm.memory, world.enemyArmy = 0.5, 1280
				start(0, 599, true)
				assert.equal(
					1,
					#M.lines(
						"pushstop cell=9 theirs=0 memory=0.500 known=1280 guess=640 ours=599 trust=1.00 bar=1.16 fix=1.000 nofix=no$"
					)
				)
				assert.equal(1, #M.lines("pushwait why=guess"))
				start(0, 800)
				assert.equal(
					1,
					#M.lines("event=start .* theirs=0 atOurs=800 .* memory=0.500 known=1280 guess=640 would=yes ")
				)
				assert.equal(1, #M.lines("pushstop"))
			end)

			it("a gather falls when the guess does not win any more (order 138)", function()
				apart()
				tactictm.memory, world.enemyArmy = 0.5, 1280
				start(0, 800, true)
				assert.equal("gather", tactictm.phase)
				fireAt = function()
					return 0, 0
				end
				tactictm:pushStart(200)
				assert.equal("line", tactictm.phase)
				assert.equal(1, #M.lines("event=cancel .* why=guess"))
			end)

			it("many read, a low memory: it does not go where the read stops it (order 139)", function()
				tactictm.memory, world.enemyArmy = 0.1, 2000 -- twice holdRatio 1
				start(1000, 800, true)
				assert.equal(1, #M.lines("pushwait why=estimate"))
				assert.equal(0, #M.lines("pushstop"))
			end)

			it("after the start the read alone, whatever the memory (order 138)", function()
				start(1000, 1200)
				tactictm.memory, world.enemyArmy = 1, 100000
				assert.equal(5, tactictm:pushKeep().SPOTS[1])
				fireAt = function()
					return 1000, 400 - militarytm.LineMetal(LINE)
				end
				tactictm.memory = 0
				assert.is_nil(tactictm:pushKeep())
				assert.equal(1, #M.lines("event=exit"))
			end)

			-- order 148, 2 (pandaro)
			it(
				"the correction of the team weighs on a start, with START_FIX: just over the bar it does not go",
				function()
					local forecasttm = world.ai.forecasttm
					bold = 0.5 -- the bar 1; 600 for 500
					forecasttm.teamFix = 0.8
					start(500, 600)
					assert.equal(1, #M.lines("event=start .* would=yes fix=1.000 nofix=yes ")) -- the switch is off
					tactictm:pushEnd(LINE, "exit", 300, 0)
					tactictm.START_FIX, forecasttm.teamFix, tactictm.memory = true, 1, nil
					start(500, 600)
					assert.equal(2, #M.lines("event=start .* would=yes fix=1.000 nofix=yes "))
					tactictm:pushEnd(LINE, "exit", 300, 0)
					forecasttm.teamFix, tactictm.memory = 0.8, nil
					start(500, 600, true)
					assert.equal(1, #M.lines("pushstop .* guess=500 ours=600 trust=1.00 bar=1.00 fix=0.800 nofix=yes$"))
					assert.equal(1, #M.lines("pushwait why=guess"))
				end
			)

			it("the correction does not weigh on the march (order 148)", function()
				start(500, 600)
				tactictm.START_FIX, world.ai.forecasttm.teamFix = true, 0.1
				assert.equal(5, tactictm:pushKeep().SPOTS[1])
			end)

			it("the trust weighs on the guess too", function()
				bold, tactictm.memory, world.enemyArmy = 0.5, 0.5, 1280
				world.frame = 600 * 30
				world.ages[9], world.ages[12] = 300 * 30, 300 * 30 -- the trust 0.5: 1000 / 640 * 0.5, not over 1
				start(0, 1000, true)
				assert.equal(1, #M.lines("pushstop .* guess=640 ours=1000 trust=0.50 bar=1.00 fix=1.000 nofix=no$"))
			end)

			it("one that never arrived and found nothing leaves the memory as it was; arrived it counts, 0", function()
				finds(0)
				assert.is_nil(tactictm.memory)
				assert.equal(1, #M.lines("event=exit .* found=0 foundkill=0 memory=%-1.000 known=0 end=exit$"))
				finds(300, 600)
				finds(0)
				assert.equal(0.5, tactictm.memory)
				start(0)
				turn(0)
				tactictm:pushArrives(LINE, 250)
				tactictm:pushEnd(LINE, "done", 300, 0)
				assert.equal(1, #M.lines("event=done .* found=0 foundkill=0 memory=0.250 known=600 end=finished$"))
			end)

			it("the line hold of every minute is not an end", function()
				world.enemyArmy = 900
				start(0)
				turn(900)
				tactictm:pushArrives(LINE, 250)
				LINE.holdFrame = 250
				militarytm:linePush(LINE, 250 + 1800)
				assert.equal(1, #M.lines("event=hold"))
				assert.equal(0, #M.lines("event=hold .*found="))
				assert.same({ 900 }, { tactictm.FOUND.all, tactictm.memory }) -- no memory yet
			end)
		end)

		-- order 144, 3 (pandaro): forecast_exchange.lua
		describe("the forecast of the exchange", function()
			local LINE ---@type table

			local function fire(theirs, ours) -- the same at every place
				fireAt = function()
					return theirs, ours - militarytm.LineMetal(LINE)
				end
			end

			local function goes(spots) -- a push for the first of the spots, of 500 against 300
				PUSHABLE = spots or { 5 }
				tactictm.phase, tactictm.memory = "line", nil
				fire(300, 500)
				tactictm:pushStart(100)
				assert.equal(PUSHABLE[1], pushed())
			end

			local function trades(dealt, hurt)
				LINE.PHASE.dealt, LINE.PHASE.hurt = LINE.PHASE.dealt + dealt, LINE.PHASE.hurt + hurt
			end

			local function last(event) -- of the last forecast line of the event
				local LINES = M.lines(" forecast event=" .. event)
				return #LINES > 0 and LINES[#LINES]:match(" forecast (.*)$") or nil
			end

			before_each(function()
				postTurn()
				M.moveTo(list, 700, 500) -- together: it goes at once
				LINE = frontLine(3)
			end)

			it("the stronger loses strong - sqrt(strong^2 - weak^2), the weaker all it has", function()
				local Lanchester = world.ai.forecasttm.Lanchester
				assert.same({ 3, 1 }, { Lanchester(5, 3) })
				assert.same({ 1, 3 }, { Lanchester(3, 5) })
				assert.same({ 4, 4 }, { Lanchester(4, 4) })
				assert.same({ 0, 0 }, { Lanchester(5, 0) })
			end)

			-- order 149, 2 (pandaro)
			it("halfway to the linear law: half of the smaller of the two more, half of what the law says", function()
				local Halfway = world.ai.forecasttm.Halfway
				assert.same({ 3, 2 }, { Halfway(5, 3) })
				assert.same({ 2, 3 }, { Halfway(3, 5) })
				assert.same({ 4, 4 }, { Halfway(4, 4) })
				assert.same({ 0, 0 }, { Halfway(5, 0) })
			end)

			it("as expected: the deviation is 1 and the corrections stay, over all the phases", function()
				goes()
				local start = "where=push cell=9 ours=500 read=300 guess=300 expdealt=300 exptaken=100 expected=1.500"
				local none = " fixplace=1.000 fixteam=1.000 byplace=1.500 byteam=1.500"
				local half = " halfdealt=300 halftaken=200 halfexpected=1.200 halffixteam=1.000"
				local before = half .. " halfdeviation=-1.000 halfnewteam=1.000"
				assert.equal("event=start " .. start .. none .. before, last("start"))
				trades(200, 50)
				tactictm:pushArrives(LINE, 400)
				local arrived =
					" why=arrive seconds=10 dealt=200 taken=50 exchange=1.429 deviation=0.952 newplace=0.952 newteam=0.952"
				arrived = arrived .. half .. " halfdeviation=1.190 halfnewteam=1.190"
				assert.equal("event=arrive " .. start .. none .. arrived, last("arrive"))
				trades(100, 50) -- the counts of the phase started again
				tactictm:pushEnd(LINE, "leave", 1000, 0)
				local over =
					" why=leave seconds=30 dealt=300 taken=100 exchange=1.500 deviation=1.000 newplace=1.000 newteam=1.000"
				over = over .. half .. " halfdeviation=1.250 halfnewteam=1.250" -- 1.5 for 1.2
				assert.equal("event=end " .. start .. none .. over, last("end"))
				assert.is_nil(world.ai.forecasttm.FORECAST)
			end)

			it(
				"the corrections: half of itself and half of the deviation, one for the place, one for the team",
				function()
					goes()
					trades(300, 100)
					tactictm:pushEnd(LINE, "exit", 200, 0)
					goes()
					trades(0, 300) -- 300 / 600 for 1.5
					tactictm:pushEnd(LINE, "exit", 300, 0)
					assert.truthy(last("end"):find("exchange=0.500 deviation=0.333 newplace=0.667 newteam=0.667 "))
					-- 1.5 for 1.2, then 0.5 for 1.2: half of 1.25 and half of 0.417
					assert.truthy(last("end"):find(" halffixteam=1.250 halfdeviation=0.417 halfnewteam=0.833$"))
					goes()
					assert.truthy(
						last("start"):find("expected=1.500 fixplace=0.667 fixteam=0.667 byplace=1.000 byteam=1.000 ")
					)
					tactictm:pushEnd(LINE, "exit", 400, 0) -- no blow: nothing was measured
					assert.truthy(last("end"):find("exchange=1.000 deviation=%-1.000 newplace=0.667 newteam=0.667 "))
					assert.truthy(last("end"):find(" halfdeviation=%-1.000 halfnewteam=0.833$"))
					goes({ 6 }) -- another place
					assert.truthy(
						last("start"):find("cell=12 .* fixplace=1.000 fixteam=0.667 byplace=1.500 byteam=1.000 ")
					)
				end
			)

			-- order 149 bis
			it("tells how gathered and how healthy the army is, at the start and when it arrives", function()
				goes()
				assert.equal(
					"event=start where=push cell=9 units=3 metal=162 health=1.00 spread=0 away=141 first=141 last=141 slow=0 level2=0.00",
					M.lines(" gathered ")[1]:match(" gathered (.*)$")
				)
				M.moveTo({ list[1] }, 1000, 500) -- 300 from the other two
				world.units[list[1].id].health = 40
				tactictm:pushArrives(LINE, 400)
				assert.equal(
					"event=arrive where=push cell=9 units=3 metal=162 health=0.80 spread=133 away=231 first=141 last=412 slow=3 level2=0.00",
					M.lines(" gathered ")[2]:match(" gathered (.*)$")
				)
				tactictm:pushEnd(LINE, "leave", 1000, 0)
				assert.equal(2, #M.lines(" gathered "))
			end)

			it("foretells the exchange by the levels: of our army over the one of the enemies known", function()
				goes()
				assert.equal(
					"where=push cell=9 ours=1.00 theirs=-1.00 known=0 ratio=-1.00",
					M.lines(" levels ")[1]:match(" levels (.*)$")
				)
				tactictm:pushEnd(LINE, "leave", 1000, 0)
				world.knownLevel, world.knownMetal = 1.25, 400
				local UNIT = list[1].UNIT
				local level = UNIT.techLevel
				UNIT.techLevel = 2 -- the three are of the same type
				goes()
				UNIT.techLevel = level
				assert.equal(
					"where=push cell=9 ours=2.00 theirs=1.25 known=400 ratio=1.60",
					M.lines(" levels ")[2]:match(" levels (.*)$")
				)
				assert.equal(2, #M.lines(" levels "))
			end)

			it("with the black box off the correction of the team is the same, with no line (order 148)", function()
				world.env.DebugGM.BLACKBOX = false
				goes()
				trades(0, 300) -- 300 / 600 for 1.5
				tactictm:pushEnd(LINE, "exit", 300, 0)
				assert.near(1 / 3, world.ai.forecasttm.teamFix, 1e-6)
				assert.is_nil(world.ai.forecasttm.halfFix) -- of the black box alone
				tactictm.phase = "line"
				LINE.anchor, LINE.fighting = 0, true
				world.ai.forecasttm:FightStarts(LINE, M.newBlob(40, 700, 560, 300), 900)
				trades(300, 100)
				militarytm:endLineFight(LINE, "gone", 1000)
				assert.near(2 / 3, world.ai.forecasttm.teamFix, 1e-6)
				assert.equal(0, #M.lines(" forecast "))
				assert.equal(0, #M.lines(" gathered "))
				assert.equal(0, #M.lines(" levels "))
			end)

			it("the enemy of a push is the one guessed there; another target: another forecast", function()
				goes({ 5, 6 })
				trades(300, 100)
				tactictm.memory, world.enemyArmy = 0.5, 800
				tactictm:pushVote(LINE)
				local T = tactictm:raceAt(world.grid:RawPosToIndex(900, 600))
				tactictm:targetWins(LINE, T)
				tactictm:pushSwitch(LINE, T, 250, "stack")
				assert.truthy(
					last("end"):find("cell=9 .* why=switch seconds=5 dealt=300 taken=100 .* deviation=1.000 ")
				)
				assert.truthy(last("start"):find("cell=12 ours=500 read=300 guess=400 expdealt=400 exptaken=200 "))
				trades(400, 200) -- in the same phase
				tactictm:pushEnd(LINE, "exit", 300, 0)
				assert.truthy(last("end"):find("cell=12 .* dealt=400 taken=200 .* deviation=1.000 "))
			end)

			it("a fight on the line, against the enemy read; none while the army is out", function()
				tactictm.memory, world.enemyArmy = 1, 5000
				local BLOB = M.newBlob(40, 700, 560, 300)
				world.blobs.G[1] = BLOB
				fire(300, 500)
				LINE.reach, LINE.x, LINE.z = 300, 700, 500
				trades(70, 70) -- before it
				militarytm:turnLine(LINE, 600)
				assert.is_true(LINE.fighting)
				local start = "where=line cell=%d+ ours=500 read=300 guess=300 expdealt=300 exptaken=100 "
				assert.truthy(last("start"):find(start))
				trades(300, 100)
				militarytm:endLineFight(LINE, "gone", 900)
				assert.truthy(
					last("end"):find(start .. ".* why=gone seconds=10 dealt=300 taken=100 .* deviation=1.000 ")
				)
				world.ai.forecasttm:FightStarts({ anchor = -3 }, BLOB, 900) -- the raiders
				tactictm.phase = "advance"
				world.ai.forecasttm:FightStarts(LINE, BLOB, 900)
				assert.is_nil(world.ai.forecasttm.FORECAST)
			end)
		end)

		-- order 146, 4 (pandaro): PushLook of forecast_exchange.lua, the black box alone
		describe("what is known of a target before a push", function()
			local LINE, asked ---@type table, integer

			local function looks(event) -- the part after the event of its last line
				local LINES = M.lines(" pushlook event=" .. event)
				return #LINES > 0 and LINES[#LINES]:match(" event=%a+ (.*)$") or nil
			end

			local function start(frame)
				tactictm.phase = "line"
				tactictm:pushStart(frame)
			end

			before_each(function()
				postTurn()
				M.moveTo(list, 700, 500) -- together: it goes at once
				LINE, PUSHABLE, asked = frontLine(3), { 5 }, 0
				fireAt = function()
					return 300, 500 - militarytm.LineMetal(LINE)
				end
				world.ai.damageam = {
					LostAt = function(_, i)
						asked = asked + 1
						return i == 9 and 120 or 0
					end,
					LostNear = function(_, i)
						asked = asked + 1
						return i == 9 and 400 or 0
					end,
				}
			end)

			it("a push that starts: the metal lost there, the last push there, the three guesses", function()
				start(100)
				local HEAD = "cell=9 lostcell=120 lostnear=400 "
				local GUESSES = "ours=500 read=300 trust=1.00 bar=1.000 guess=300 ratio=1.67 over=1.67 goes=yes"
					.. " hitguess=400 hitratio=1.25 hitover=1.25 hitgoes=yes"
				local NONE = " fixteam=1.000 fixguess=300 fixratio=1.67 fixover=1.67 fixgoes=yes"
				local first = "lastmin=-1.0 lastours=-1 lastexchange=-1.000 lastend=none "
				local half = " halfteam=1.000 halfguess=300 halfratio=1.67 halfover=1.67 halfgoes=yes"
				assert.equal(HEAD .. first .. GUESSES .. NONE .. half, looks("start"))
				LINE.PHASE.hurt = LINE.PHASE.hurt + 300 -- 300 / 600 for 1.5
				tactictm:pushEnd(LINE, "exit", 1000, 0)
				tactictm.memory = nil
				start(1000 + 1800)
				local second = "lastmin=1.0 lastours=500 lastexchange=0.500 lastend=exit "
				local fixed = " fixteam=0.333 fixguess=900 fixratio=0.56 fixover=0.56 fixgoes=no"
				half = " halfteam=0.417 halfguess=720 halfratio=0.69 halfover=0.69 halfgoes=no" -- 0.5 for 1.2
				assert.equal(HEAD .. second .. GUESSES .. fixed .. half, looks("start"))
				assert.equal(2, #M.lines(" pushlook "))
			end)

			it("a target that the guess stops: with its line pushstop", function()
				tactictm.memory, world.enemyArmy = 0.5, 2000
				start(100)
				assert.is_nil(pushed())
				assert.equal(1, #M.lines("pushstop cell=9 "))
				assert.equal(1, #M.lines(" pushlook "))
				assert.truthy(looks("stop"):find(" read=300 .* guess=1000 ratio=0.50 over=0.50 goes=no hitguess=1000 "))
			end)

			it("none guessed there: the ratio is 99, by the hits it is not", function()
				fireAt = function()
					return 0, 0
				end
				start(100)
				assert.truthy(
					looks("start"):find(" guess=0 ratio=99.00 over=99.00 goes=yes hitguess=400 hitratio=0.41 ")
				)
				assert.truthy(looks("start"):find(" hitgoes=no "))
			end)

			it("with the black box off nothing is counted, and the push is the same", function()
				world.env.DebugGM.BLACKBOX = false
				start(100)
				assert.equal(5, pushed())
				tactictm:pushEnd(LINE, "exit", 1000, 0)
				tactictm.memory, world.enemyArmy = 0.5, 2000
				start(1100)
				assert.is_nil(pushed())
				assert.same({ 0, 0 }, { asked, #M.lines(" pushlook ") })
				assert.is_nil(next(world.ai.forecasttm.LAST_PUSH))
			end)
		end)

		-- order 104, 5 (pandaro): tactic_victory.lua
		describe("the victory", function()
			local LINE, held, any, PUSH_X ---@type table, boolean, boolean, table
			before_each(function()
				postTurn()
				LINE = frontLine(3)
				tactictm:pushStart(100)
				held, any = false, true
				world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
				world.ai.alliesam.TeamCovers = function(_, team, _, x, z, finished)
					return held and team == SgoTeam.TEAM and finished and x == 600 and z == 600
				end
				world.ai.builderstm.VictoryBuilder = function()
					return nil, any
				end
				PUSH_X = world.ai.signalsam.PUSH_X
				tactictm:pushArrives(LINE, 200)
			end)

			local function turn(frame)
				tactictm:pushStart(frame)
				return tactictm.WON ~= nil and tactictm.WON.waits
			end

			it("arrived, one turn with no fight nor damage: the front passes there, the army waits", function()
				assert.is_false(turn(200)) -- just arrived: no turn yet
				assert.is_nil(PUSH_X[SgoTeam.TEAM])
				LINE.PHASE.hurt = 10
				assert.is_false(turn(257))
				LINE.PHASE.dealt = 5
				assert.is_false(turn(314))
				tactictm.fight = true
				assert.is_false(turn(371))
				tactictm.fight = false
				assert.is_true(turn(428))
				assert.equal(600, PUSH_X[SgoTeam.TEAM])
				assert.same({ 5 }, tactictm.WON.SPOTS)
				LINE.x, LINE.z = SPOTS[6][1], SPOTS[6][2] -- 6 closer: no other target
				assert.is_true(turn(485))
				assert.equal(5, pushed())
				assert.equal(1, #M.lines("victory event=won cell=9 x=600 z=600 why=mex frames=0"))
			end)

			-- order 111, 4: only for the black box
			it("the lines won and end: the metal there and on the line, and the target of who waits alone", function()
				local WAIT, ratio, asked = {}, 2, {}
				for key, value in pairs(LINE) do
					WAIT[key] = value
				end
				WAIT.anchor, WAIT.MEMBERS, WAIT.count, WAIT.force = -2, { LINE.MEMBERS[1] }, 1, 150
				militarytm.LINES[-2] = WAIT
				local targetWins = tactictm.targetWins
				tactictm.targetWins = function(_, who, T)
					asked[#asked + 1] = { who, T.i }
					return ratio > 1
				end
				turn(200)
				assert.is_true(turn(257))
				assert.equal(
					1,
					#M.lines("victory event=won .* frames=0 army=300 line=150 alone=yes alonecell=12 ours=")
				)
				assert.same({ WAIT, 12 }, asked[#asked]) -- not the cell won
				assert.equal(5, pushed()) -- what the army reads is as it was
				tactictm.fight = true
				WAIT.force = 250
				turn(314)
				assert.equal(1, #M.lines("victory event=end .* why=fight frames=57 army=300 line=250 ours="))
				tactictm.fight, ratio = false, 1
				turn(371)
				assert.equal(1, #M.lines("event=won .* alone=no alonecell=0 ours="))
				tactictm.fight = true
				turn(428)
				tactictm.fight, ratio, militarytm.LINES[-2] = false, 2, nil -- nobody waits
				turn(485)
				assert.equal(1, #M.lines("event=won .* line=0 alone=no alonecell=0 ours="))
				tactictm.targetWins = targetWins
			end)

			it("not with something of the enemy known in the cell but a plane (order 111)", function()
				turn(200)
				world.statics[700] =
					{ id = 700, INDEX = 9, UNIT = world.DEFS[world.ids.armmex], POS = { x = 600, z = 600 } }
				assert.is_false(turn(257))
				world.statics[700] = nil
				local ENEMY = { id = 701, INDEX = 9, UNIT = world.DEFS[world.ids.armck], x = 600, z = 600 }
				world.enemies[1] = ENEMY
				assert.is_false(turn(314))
				ENEMY.UNIT = world.DEFS[world.ids.armpw]
				assert.is_false(turn(371))
				world.enemies[1] = nil -- remembered there, then found gone
				world.ai.enemyam.MEMORY = { [701] = ENEMY }
				assert.is_false(turn(428))
				ENEMY.out = true
				world.enemies[1] = { id = 702, INDEX = 9, UNIT = world.DEFS[world.ids.armfig], x = 600, z = 600 }
				assert.is_true(turn(485))
			end)

			-- order 144, 5 (pandaro): the spot 5 under a known enemy tower, that stands in another cell
			describe("under an enemy tower", function()
				local tower, asked ---@type table, integer

				local function known()
					local UNIT = world.DEFS[world.ids.armllt]
					world.statics[700] = { id = 700, INDEX = 12, UNIT = UNIT, POS = { x = 900, z = 600 } }
					world.threat[9] = UNIT.THREAT.G
				end

				local function gone()
					world.statics[700], world.threat[9] = nil, nil
				end

				local function wins(frame) -- the army stays there, whatever it would do about the tower
					tactictm:victoryLost(frame)
					tactictm:victoryTurn(LINE, frame)
					return tactictm.WON ~= nil and tactictm.WON.waits
				end

				before_each(function()
					tower = SgoTeam.place(world, 700, "armllt", 12, 900, 600, SgoTeam.ENEMY_TEAM)
					known()
					asked = 0
					world.ai.builderstm.VictoryBuilder = function()
						asked = asked + 1
						return nil, true
					end
					wins(200)
				end)

				it("it is not won and no builder is asked for; the tower gone, it is", function()
					assert.is_false(wins(257))
					assert.is_false(wins(314))
					assert.same({ nil, nil, 0 }, { tactictm.WON, PUSH_X[SgoTeam.TEAM], asked })
					assert.equal(5, pushed())
					gone()
					assert.is_true(wins(371))
					assert.same({ 600, 1 }, { PUSH_X[SgoTeam.TEAM], asked })
				end)

				it("a gun that covers our base too does not count: no place is out of its range", function()
					world.ai.alliesam.Base = function()
						return 900, 700
					end
					assert.is_true(wins(257))
				end)

				it("one under way in our sight does not count, out of it as finished", function()
					tower.beingBuilt, tower.hidden = true, true
					assert.is_false(wins(257))
					tower.hidden = nil
					assert.is_true(wins(314))
				end)

				it("known later: won no more, its point leaves the line, till the tower is gone", function()
					gone()
					assert.is_true(wins(257))
					local WON = tactictm.WON
					known()
					assert.is_false(wins(314))
					assert.same({ nil, nil, false }, { tactictm.WON, PUSH_X[SgoTeam.TEAM], WON.held })
					assert.is_nil(tactictm.WON_CELLS[9])
					assert.same({ 5, "arrive" }, { pushed(), tactictm.phase })
					assert.equal(1, #M.lines("victory event=end cell=9 .* why=covered frames=57"))
					gone()
					assert.is_true(wins(371))
					assert.are_not.equal(WON, tactictm.WON)
				end)

				it("known once the army has gone on, or the push is over: its builder goes there no more", function()
					gone()
					wins(257)
					local WON = tactictm.WON
					WON.waits, WON.onward = false, true
					known()
					tactictm:victoryLost(300)
					assert.is_nil(tactictm.WON)
					assert.equal(1, #M.lines("victory event=covered cell=9 .* why=onward frames=43"))
					WON.held, tactictm.WON = true, WON
					tactictm:pushEnd(LINE, "leave", 350, 0)
					assert.equal(WON, tactictm.WON)
					tactictm:armyTurn(357)
					assert.is_nil(tactictm.WON)
				end)
			end)

			it("over with a tower that covers it, finished: the army of the line, the place stays won", function()
				turn(200)
				turn(257)
				held = true
				turn(314)
				assert.is_nil(pushed())
				assert.is_nil(PUSH_X[SgoTeam.TEAM])
				assert.same({ false, false }, { tactictm.WON.waits, tactictm.WON.held })
				assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=done .* end=finished$"))
				assert.equal(1, #M.lines("victory event=end cell=9 .* why=done frames=57"))
			end)

			it("over with a fight of the line in another cell, not in its own; with nobody that builds", function()
				turn(200)
				turn(257)
				local atX = 600
				tactictm.readHome = function()
					return { x = atX, z = 600, theirs = 100, edge = 1, holdRatio = 0.5 }
				end
				assert.is_true(turn(314))
				atX = 900
				fireAt = function() -- nobody on the line, that wins alone nowhere (order 118)
					return 100, 0
				end
				turn(371)
				fireAt = nil
				assert.same({ nil, nil }, { pushed(), tactictm.WON })
				assert.equal(1, #M.lines("push .* event=hold units=3 .* end=hold$"))
				tactictm.readHome = nil
				tactictm:newPhase("line", LINE, 400)
				frontLine(3)
				tactictm:pushStart(400)
				tactictm:pushArrives(LINE, 400)
				turn(400)
				any = false
				turn(457)
				assert.is_nil(pushed())
				assert.equal(1, #M.lines("push .* end=nobuilder$"))
			end)

			it("a fight there: the army fights on, and has won again after it", function()
				turn(200)
				turn(257)
				local WON = tactictm.WON
				tactictm.fight = true
				assert.is_false(turn(314))
				assert.same({ 5, true, 600 }, { pushed(), WON.held, PUSH_X[SgoTeam.TEAM] })
				assert.equal(1, #M.lines("victory event=end cell=9 .* why=fight"))
				tactictm.fight = false
				assert.is_true(turn(371))
				assert.equal(WON, tactictm.WON)
			end)

			-- order 140, 1 (pandaro): twice holdRatio is 1, the force of the army 162
			describe("the army that wins large at the place won", function()
				local ours ---@type table<integer, number> x of a place -> our metal there, of the army too

				before_each(function()
					ours = { [600] = 1000, [900] = 1000 }
					fireAt = function(x)
						return 0, (ours[x] or 0) - militarytm.LineMetal(LINE)
					end
					tactictm.memory, world.enemyArmy = 0.5, 1000 -- 500 guessed
					turn(200)
				end)

				it("goes on to another target in the same turn, no gather, no step back", function()
					local orders = #world.orders
					tactictm:pushFinds(800)
					assert.is_false(turn(257))
					assert.same({ 6, "advance", false }, { pushed(), tactictm.phase, tactictm.behind })
					assert.equal(orders, #world.orders)
					assert.same({ 900, 600 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
					assert.same({ 600, true, true }, { PUSH_X[SgoTeam.TEAM], tactictm.WON.held, tactictm.WON.onward })
					assert.near(0.65, tactictm.memory, 1e-9) -- half of 0.5 and of 800 / 1000
					assert.same({ 0, 0 }, { tactictm.FOUND.most, tactictm.FOUND.all })
					local proof = "ours=1000 guess=500 trust=1.00 bar=1.00 memory=0.500 known=1000$"
					assert.equal(1, #M.lines("victory event=won cell=9 .* " .. proof))
					assert.equal(1, #M.lines("victory event=end cell=9 .* why=onward frames=0 .* to=12 " .. proof))
					assert.equal(1, #M.lines("push spot=6 .* event=switch .* why=onward from=9 to=12 .* memory=0.650 "))
					assert.equal(1, #M.lines("event=gather units")) -- the one of its start
				end)

				it("waits under the bar, and goes on at the turn when it is over it", function()
					ours[600] = 499
					assert.is_true(turn(257))
					assert.same({ 5, "arrive" }, { pushed(), tactictm.phase })
					ours[600] = 501
					assert.is_false(turn(314))
					assert.equal(6, pushed())
				end)

				it("waits with no other target that it wins", function()
					ours[900] = 499
					assert.is_true(turn(257))
					PUSHABLE = { 5 }
					assert.is_true(turn(314))
					assert.equal(5, pushed())
				end)

				it("waits with no memory yet, or with nothing guessed; none read but a memory: it goes", function()
					tactictm.memory = nil
					assert.is_true(turn(257))
					tactictm.memory = 0
					assert.is_true(turn(314))
					tactictm.memory = 0.1
					assert.is_false(turn(371))
				end)

				it("goes back to the line that needs it, before going on", function()
					tactictm.readHome = function()
						return { x = 900, z = 600, theirs = 100, edge = 1, holdRatio = 0.5 }
					end
					tactictm.lineAlone = function()
						return false
					end
					turn(257)
					assert.is_nil(pushed())
					assert.equal(1, #M.lines("event=hold units=3 .* end=hold$"))
					assert.equal(0, #M.lines("why=onward"))
				end)

				it("the next place won: it is the one of the builder, the memory learns again", function()
					turn(257)
					local FIRST = tactictm.WON
					assert.is_true(tactictm:isHeld({ i = 9, known = true })) -- no way back there
					PUSHABLE = { 6 }
					tactictm:pushFinds(1000)
					local memory = tactictm.memory
					tactictm:pushArrives(LINE, 300)
					turn(300)
					assert.equal(FIRST, tactictm.WON)
					ours[600], PUSHABLE = 1000, { 5, 6 }
					assert.is_true(turn(357)) -- 5 has no tower, but this push has won it: not back there
					assert.equal(12, tactictm.WON.i)
					assert.same({ 900, 6 }, { PUSH_X[SgoTeam.TEAM], pushed() })
					local PLACE = { i = 9, x = 600, z = 600, known = true }
					assert.is_true(tactictm:isHeld(PLACE))
					assert.equal(memory, tactictm.memory) -- it learns when it goes
					tactictm:pushEnd(LINE, "leave", 400, 0)
					assert.near((memory + 1) / 2, tactictm.memory, 1e-9)
					assert.is_false(tactictm:isHeld(PLACE)) -- the next push may
				end)

				it("the push over after it went on: the place stays won, its tower made or not (order 141)", function()
					turn(257)
					held = true
					tactictm:pushEnd(LINE, "leave", 300, 0)
					assert.same({ 9, false }, { tactictm.WON.i, tactictm.WON.held })
					LINE = frontLine(3)
					held, tactictm.WON = false, nil
					tactictm.phase, tactictm.memory = "line", 0.5
					tactictm:pushStart(400)
					tactictm:pushArrives(LINE, 400)
					turn(400)
					turn(457)
					assert.is_true(tactictm.WON.onward)
					tactictm:pushEnd(LINE, "leave", 500, 0)
					assert.same({ 9, false, true }, { tactictm.WON.i, tactictm.WON.held, tactictm.WON.onward })
				end)

				it("the push over while it waits there: the place is left, as without a tower", function()
					ours[600] = 499
					assert.is_true(turn(257))
					tactictm:pushEnd(LINE, "leave", 300, 0)
					assert.is_nil(tactictm.WON)
				end)
			end)

			it("it comes back from beyond the line without its point (retreat)", function()
				turn(200)
				turn(257)
				local signalsam = world.ai.signalsam
				tactictm.Ahead = function() -- the line passes there with its point, else far behind
					return signalsam.PUSH_X[SgoTeam.TEAM] and 0 or 1000
				end
				tactictm:pushEnd(LINE, "leave", 300, 0)
				assert.equal("retreat", tactictm.phase)
				assert.is_nil(tactictm.WON)
			end)
		end)

		it(
			"on its way it ends under holdRatio of its target, without the trust; what it has lost does not count",
			function()
				postTurn()
				local LINE = frontLine(3)
				tactictm:pushStart(200)
				assert.equal(5, pushed())
				world.ages[9] = 600 * 30 -- the cell never seen: no trust, and no matter after the start
				LINE.PHASE.hurt = 5000
				estimate, bold, advance = 0.3, 0.8, 0.5 -- under 0.2
				postTurn()
				assert.equal(5, pushed())
				estimate, bold, advance = 0.85, 0.2, 0.5 -- under 0.8
				postTurn()
				assert.equal(5, pushed())
				advance = 0.6 -- under 0.96
				postTurn()
				assert.is_nil(pushed())
				assert.equal(1, #M.lines("event=exit .* holdRatio=0.96 at=target"))
			end
		)

		it("after the start the target stays, another winning the vote or not (order 67)", function()
			postTurn()
			M.moveTo(list, 700, 500) -- together: it goes at once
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

		-- order 141, 3 (pandaro): tactic_stack.lua. The army leaves from 300, 300 for a target; the spot 7 in the cell 8, 354 from
		-- there, 5 in the cell 9, 424, 6 in the cell 12, 671. Twice holdRatio is 1
		describe("the stack of the targets", function()
			local LINE, ratios ---@type table, table<integer, number> x of a spot -> the ratio there
			local CELL = { [5] = 9, [6] = 12, [7] = 8 }

			local function leaves(k) -- a push for the spot k
				PUSHABLE, world.sight = { k }, {}
				tactictm:pushStart(100)
				assert.equal(k, pushed())
			end

			local function seen(k) -- the cell of the spot k comes in sight on the march: where the army goes then
				PUSHABLE[#PUSHABLE + 1] = k
				world.sight[CELL[k]], world.frame = true, world.frame + 30
				tactictm:pushKeep()
				return pushed()
			end

			local function stack() -- the cells, T1 first
				local OUT = {}
				for n, IN in ipairs(tactictm.STACK) do
					OUT[n] = IN.i
				end
				return OUT
			end

			before_each(function()
				postTurn()
				M.moveTo(list, 300, 300) -- together: it goes at once
				LINE = frontLine(3)
				SPOTS[7] = { 640, 400 }
				buildingstm.SPOTS[7], buildingstm.SPOT_STATE[7] = { x = 640, z = 400 }, 0
				ratios = { [600] = 1.5, [640] = 1.5, [900] = 1.2 }
				militarytm.Estimate = function(_, _, x)
					return ratios[x] or 1.5
				end
				world.frame = world.frame or 0
				world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
				tactictm.BehindLine = function() -- the cells of PUSHABLE are in the race, wherever the line is
					return false
				end
			end)

			it("better and closer: it goes on top, with no vote; the black box says both", function()
				leaves(6)
				local votes = #M.lines("pushvote")
				assert.equal(6, seen(6)) -- the target itself is not looked at
				assert.equal(5, seen(5))
				assert.same({ 12, 9 }, stack())
				assert.equal(votes, #M.lines("pushvote"))
				local BASE = "stack event=base why=start cell=12 kind=mex estimate=1.20 x=300 z=300 depth=1$"
				assert.equal(1, #M.lines(BASE))
				local IN = "stack event=in cell=9 kind=mex top=12 topkind=mex estimate=1.50 topestimate=1.20"
					.. " p0=424 topp0=670 army=424 toparmy=670 depth=2$"
				assert.equal(1, #M.lines(IN))
				assert.equal(1, #M.lines("push spot=5 .* event=switch .* why=stack from=12 to=9 "))
			end)

			it("closer but no better, or better but farther, or neither: it does not", function()
				leaves(6)
				ratios[600] = 1.1
				assert.equal(6, seen(5))
				tactictm:marchStart() -- looked at again: one line in a push
				world.sight[9] = nil
				tactictm:marchStart()
				assert.equal(6, seen(5))
				assert.equal(1, #M.lines("stack event=no "))
				assert.equal(1, #M.lines("stack event=no why=estimate cell=9 .* depth=1$"))
				tactictm:pushEnd(LINE, "leave", 150, 0)
				for estimate_, why in pairs({ [1.8] = "start", [1.1] = "estimate" }) do
					tactictm.phase = "line"
					ratios[600], ratios[900] = 1.5, estimate_
					leaves(5)
					assert.equal(5, seen(6))
					assert.equal(1, #M.lines("stack event=no why=" .. why .. " cell=12 "))
					tactictm:pushEnd(LINE, "leave", 150, 0)
				end
			end)

			it("farther from the army of now; ours; not won; alike: it does not", function()
				local held = false
				world.ai.alliesam.TeamCovers = function(_, _, _, x)
					return held and x == 600
				end
				local function refused(why)
					assert.equal(6, seen(5))
					assert.equal(1, #M.lines("stack event=no why=" .. why .. " cell=9 "))
					tactictm:pushEnd(LINE, "leave", 150, 0)
					tactictm.phase = "line"
				end
				leaves(6)
				LINE.x, LINE.z = 850, 600
				refused("army")
				leaves(6)
				held = true
				refused("held")
				held = false
				leaves(6)
				ratios[600], ratios[900] = 1, 0.9
				refused("loses")
				ratios[600], ratios[900] = math.huge, math.huge -- nobody known: 99 both
				leaves(6)
				refused("estimate")
			end)

			it("a third one has to be better than all of them, not only than the one on top", function()
				leaves(6)
				assert.equal(5, seen(5))
				ratios[600], ratios[640], ratios[900] = 1.5, 1.8, 2
				assert.equal(5, seen(7))
				assert.equal(1, #M.lines("stack event=no why=estimate cell=8 .* top=9 .* depth=2$"))
				world.sight[8] = nil
				tactictm:marchStart()
				ratios[640] = 2.1
				assert.equal(7, seen(7))
				assert.same({ 12, 9, 8 }, stack())
				assert.equal(1, #M.lines("stack event=in cell=8 .* top=9 .* depth=3$")) -- refused before: its line all the same
			end)

			it("two in the same turn: the closest to the army", function()
				leaves(6)
				PUSHABLE, world.sight = { 5, 6, 7 }, { [9] = true, [8] = true }
				tactictm:pushKeep()
				assert.same({ 7, { 12, 8 } }, { pushed(), stack() })
				assert.equal(1, #M.lines("stack event=no why=estimate cell=9 .* top=8 "))
			end)

			it("the black box off: the same choices, and no estimate for a cell too far", function()
				world.env.DebugGM.BLACKBOX = false
				leaves(5)
				local asked = 0
				militarytm.Estimate = function(_, _, x)
					asked = asked + (x == 900 and 1 or 0)
					return ratios[x] or 1.5
				end
				ratios[900] = 1.8
				assert.same({ 5, 0 }, { seen(6), asked })
				ratios[640] = 1.6
				assert.equal(7, seen(7))
				assert.equal(0, #M.lines("stack "))
			end)

			it(
				"lost on the march: back to the one under it that it wins; the lost one does not come in again",
				function()
					leaves(6)
					assert.equal(5, seen(5))
					ratios[600] = 0.4
					world.frame = world.frame + 300
					tactictm:pushKeep()
					assert.same({ 6, "advance", { 12 } }, { pushed(), tactictm.phase, stack() })
					assert.equal(1, #M.lines("stack event=out why=lost cell=9 kind=mex depth=1$"))
					assert.equal(1, #M.lines("stack event=next from=9 to=12 estimate=1.20 seconds=10 depth=1$"))
					assert.equal(1, #M.lines("push spot=6 .* event=switch .* why=next from=9 to=12 "))
					ratios[600], world.sight = 1.9, {}
					tactictm:marchStart()
					assert.equal(6, seen(5))
					assert.is_true(tactictm:isHeld({ i = 9, known = true })) -- nor by a vote
				end
			)

			it("lost on the march, and none under it won: the push ends, its line is of the one lost", function()
				leaves(6)
				assert.equal(5, seen(5))
				ratios[600], ratios[900] = 0.4, 1
				tactictm:pushKeep()
				assert.is_nil(pushed())
				assert.equal(1, #M.lines("event=exit .* estimate=0.40 .* localRatio=0.40 .* atX=600 "))
				assert.same({}, stack())
				assert.equal(2, #M.lines("stack event=out why=end cell=%d+ kind=mex depth=%d end=exit$"))
			end)

			it("the push over: the stack is empty, and the cells may come in the next one", function()
				leaves(6)
				assert.equal(5, seen(5))
				tactictm:pushEnd(LINE, "leave", 150, 0)
				assert.same({ {}, {}, {} }, { stack(), tactictm.STACK_OUT, tactictm.STACK_NO })
				tactictm.phase = "line"
				leaves(6)
				assert.equal(5, seen(5))
			end)

			describe("the one on top won", function()
				local ours, votes ---@type table<integer, number>, integer x of a place -> our metal there, of the army too

				before_each(function()
					leaves(6)
					assert.equal(5, seen(5))
					world.ai.builderstm.VictoryBuilder = function()
						return nil, true
					end
					ours = { [600] = 1000, [640] = 1000, [900] = 1000 }
					fireAt = function(x)
						return 0, (ours[x] or 0) - militarytm.LineMetal(LINE)
					end
					tactictm.memory, world.enemyArmy = 0.5, 1000 -- 500 guessed
					votes = 0
					local pushVote = tactictm.pushVote
					tactictm.pushVote = function(...)
						votes = votes + 1
						return pushVote(...)
					end
					tactictm:pushArrives(LINE, 200)
					tactictm:pushStart(200)
				end)

				it("back to the one under it in the same turn: no vote, no gather; its builder stays there", function()
					tactictm:pushStart(257)
					assert.same({ 6, "advance", 0, { 12 } }, { pushed(), tactictm.phase, votes, stack() })
					assert.same({ 9, true, true }, { tactictm.WON.i, tactictm.WON.held, tactictm.WON.onward })
					assert.equal(1, #M.lines("event=gather units")) -- the one of its start
					assert.equal(1, #M.lines("stack event=out why=won cell=9 kind=mex depth=1$"))
					assert.equal(1, #M.lines("stack event=next from=9 to=12 estimate=2.00 "))
				end)

				it(
					"the one under it would not be won: it waits for the tower, and looks again at every turn",
					function()
						ours[900] = 499
						tactictm:pushStart(257)
						assert.same({ 5, true, 0, { 12, 9 } }, { pushed(), tactictm.WON.waits, votes, stack() })
						ours[900] = 501
						tactictm:pushStart(314)
						assert.same({ 6, 0 }, { pushed(), votes })
					end
				)

				it("the one under it is of an ally now: it leaves, and the vote gives another", function()
					world.ai.alliesam.TeamCovers = function(_, _, _, x)
						return x == 900
					end
					PUSHABLE = { 5, 6, 7 }
					LINE.x, LINE.z = 600, 600
					tactictm:pushStart(257)
					assert.same({ 7, 1, { 8 } }, { pushed(), votes, stack() })
					assert.equal(1, #M.lines("stack event=out why=gone cell=12 kind=mex depth=1$"))
					assert.equal(1, #M.lines("stack event=base why=vote cell=8 "))
					assert.equal(1, #M.lines("event=switch .* why=onward from=9 to=8 voteFrom="))
				end)

				it("T1 won too: the vote", function()
					tactictm:pushStart(257)
					PUSHABLE = { 5, 6, 7 }
					tactictm:pushArrives(LINE, 300)
					tactictm:pushStart(300)
					tactictm:pushStart(357)
					assert.same({ 7, 1, { 8 } }, { pushed(), votes, stack() })
				end)
			end)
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

		it("goes first to the enemy tower that covers its spot, then to where the army goes for it", function()
			local T = M.spotTarget(5, 600, 600)
			T.goX = 610
			local baseX, baseZ = 100, 100
			world.ai.alliesam.Base = function()
				return baseX, baseZ
			end
			local function building(id, name, x, z)
				local i = world.grid:RawPosToIndex(x, z)
				world.statics[id] =
					{ id = id, UNIT = world.DEFS[world.ids[name]], INDEX = i, POS = { x = x, y = 0, z = z } }
			end
			building(30, "armhlt", 1000, 700)
			building(31, "armlab", 900, 700) -- beside it: the point is the tower, not their middle
			assert.same({ 1000, 700 }, { tactictm:pushPoint(T) })
			world.unreachable["1000 700"] = true
			assert.same({ 610, 600 }, { tactictm:pushPoint(T) })
			world.unreachable["1000 700"] = nil
			baseX, baseZ = 700, 500 -- it covers our base too, as a gun of a long range: not there
			assert.same({ 610, 600 }, { tactictm:pushPoint(T) })
			baseX, baseZ = 100, 100
			assert.same({ 1000, 700 }, { tactictm:pushPoint(T) })
			world.statics[30] = nil
			assert.same({ 610, 600 }, { tactictm:pushPoint(T) })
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
			SgoTeam.armyIs(tactictm, "advance")
			assert.same({ 902, 730 }, places()) -- the first of two rows on the point
			SgoTeam.armyIs(tactictm, "line")
			fronts = 0
			assert.is_true(places()[1] < 800)
		end)

		it("a place under a tower that does not cover the target goes to the target (order 95)", function()
			list = M.army(8) -- two rows of 4
			local LINE = frontLine(8)
			setPush(5)
			SgoTeam.armyIs(tactictm, "advance")
			tactictm.PUSH.x, tactictm.PUSH.z = 640, 300
			militarytm.POST_X[0], militarytm.POST_Z[0] = 640, 300
			world.ai.enemyam.Side = function(_, x, z)
				return x + 1000, z
			end
			world.threat[world.grid:RawPosToIndex(640, 200)] = 100
			militarytm:newPlaces(LINE)
			militarytm:linePlaces(LINE, 100)
			local there = 0
			for n = 1, 8 do
				local x, z = list[n].lineX, list[n].lineZ
				assert.is_true((world.threat[world.grid:RawPosToIndex(x, z)] or 0) == 0)
				there = there + (x == 640 and z == 300 and 1 or 0)
			end
			assert.is_true(there > 0 and there < 8)
		end)

		-- order 56 (pandaro): a push is weighed with scouts, lost ones too, never blind
		-- order 144, 6 (pandaro): tactic_cover.lua. The army has arrived at the spot 5, in the cell 9, that a tower at the spot 6, in
		-- the cell 12, covers: 380 and the margin, 418. Twice holdRatio is 1
		describe("arrived under a known enemy tower", function()
			local LINE, UNIT, ratios ---@type table, table, table<integer, number> x of a spot -> the ratio there

			local function known(id, x, z)
				local i = world.grid:RawPosToIndex(x, z)
				world.statics[id] = { id = id, INDEX = i, UNIT = UNIT, POS = { x = x, z = z } }
			end

			local function fires(x, z) -- the known tower that reaches x, z itself, with the margin
				for id, TOWER in pairs(world.statics) do
					if (TOWER.POS.x - x) ^ 2 + (TOWER.POS.z - z) ^ 2 <= (380 * 1.1) ^ 2 then
						return id
					end
				end
			end

			local function turn(frame) -- of the army, whole; hit, while there is a tower: no place is won
				world.frame = frame
				LINE.PHASE.hurt = LINE.PHASE.hurt + (next(world.statics) and 1 or 0)
				postTurn()
				if militarytm.LINES[0] then
					militarytm:linePush(LINE, frame)
					militarytm:linePlaces(LINE, frame)
				end
				tactictm:pushStart(frame)
			end

			local function given(first) -- the orders from the first on: how many, all by that command and out of the fire
				local command, clear = nil, true
				for n = first, #world.orders do
					local order = world.orders[n]
					command = command == nil and order.commands[1] or command == order.commands[1] and command
					clear = clear and not fires(order.params[1][1], order.params[1][3])
				end
				return #world.orders - first + 1, command, clear
			end

			before_each(function()
				postTurn()
				M.moveTo(list, 300, 300)
				SQUAD.MEMBERS = { list[1], list[2], list[3] }
				LINE = frontLine(3)
				LINE.reach, LINE.holdFrame, LINE.fallen, LINE.units = 0, 0, 0, 3
				UNIT = setmetatable(
					{ RANGE = { G = 380, A = 0, S = 0, W = 0 } },
					{ __index = world.DEFS[world.ids.armllt] }
				)
				ratios = { [600] = 1.5, [900] = 1.5 }
				militarytm.Estimate = function(_, _, x)
					return ratios[x] or 1.5
				end
				world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
				world.ai.builderstm.VictoryBuilder = function()
					return {}, true
				end
				PUSHABLE, world.sight = { 5 }, {}
				world.frame = 100
				tactictm:pushStart(100)
				assert.equal(5, pushed())
				PUSHABLE = { 5, 6 }
				M.moveTo(list, 600, 600)
				known(700, 900, 600)
				world.threat[9], world.threat[12] = 85, 85
				tactictm:pushArrives(LINE, 200)
			end)

			it("it wins there: the tower is the target at once, no gather; the place stays under it", function()
				turn(200)
				assert.same({ 6, "advance", false }, { pushed(), tactictm.phase, tactictm.stands })
				assert.same({ 9, 12 }, { tactictm.STACK[1].i, tactictm.STACK[2].i })
				assert.same({ 900, 600 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
				assert.equal(1, #M.lines("push spot=6 .* event=switch .* why=tower from=9 to=12 "))
				local START = "covered event=start choice=take cell=9 x=600 z=600 tower=700 def=armllt towercell=12 range=380"
					.. " far=300 hit=no estimate=1.50 bar=1.00 units=3 metal=300$"
				assert.equal(1, #M.lines(START))
				-- the tower killed: the place under it is the next
				world.statics[700], world.threat[9], world.threat[12] = nil, nil, nil
				tactictm.memory, world.enemyArmy = 0.1, 100
				M.moveTo(list, 900, 600)
				tactictm:pushArrives(LINE, 300)
				turn(300)
				assert.equal(1, #M.lines("covered event=end choice=take .* why=taken seconds=3 "))
				turn(357)
				assert.same({ 5, "advance" }, { pushed(), tactictm.phase })
			end)

			it("it does not: all out of the fire by MOVE, each place too, and so at the next turns", function()
				ratios[900] = 1 -- not over the bar
				turn(200)
				assert.same({ 5, "arrive", true }, { pushed(), tactictm.phase, tactictm.stands })
				assert.same({ 3, SgoTeam.CMD.MOVE, true }, { given(#world.orders - 2) })
				assert.equal(700, fires(600, 600))
				for _, behaviour in ipairs(LINE.MEMBERS) do -- a step back, then its place again: out of the fire
					militarytm:stepBack(behaviour, UNIT, 700, 210)
					behaviour.stepUntil, behaviour.lineX = 0, nil
				end
				local first = #world.orders + 1
				turn(257)
				assert.same({ 3, SgoTeam.CMD.MOVE, true }, { given(first) })
				assert.is_nil(militarytm:underTowers(LINE))
				assert.is_false(militarytm:weighed(LINE, 900, 600, 380))
				first = #world.orders + 1
				known(701, 800, 500) -- another one, that has the army where it stands
				assert.equal(701, fires(militarytm.POST_X[0], militarytm.POST_Z[0]))
				turn(314)
				assert.same({ 3, SgoTeam.CMD.MOVE, true }, { given(first) })
			end)

			it("no place of a fight is under the tower while it stands", function()
				local BLOB = M.newBlob(31, 640, 500, 50)
				LINE.reach = 1000
				local function may()
					return (select(3, tactictm:MayGo(list[1], 640, 600, LINE, BLOB)))
				end
				assert.is_true(may())
				ratios[900] = 1
				turn(200)
				assert.is_false(may())
				assert.is_true((select(3, tactictm:MayGo(list[1], 420, 500, LINE, BLOB))))
			end)

			it("asked again at every turn: over the bar it goes, as with who has joined it", function()
				ratios[900] = 1
				turn(200)
				turn(257)
				assert.is_true(tactictm.stands)
				ratios[900] = 1.1
				turn(314)
				assert.same({ 6, "advance", false }, { pushed(), tactictm.phase, tactictm.stands })
				assert.equal(1, #M.lines("covered event=end choice=stand .* why=take seconds=3 "))
				assert.equal(1, #M.lines("covered event=start choice=take cell=9 "))
			end)

			it("the target lost does not send it back to the line; the line that needs it does (hold)", function()
				ratios[600], ratios[900] = 0.4, 0.4
				turn(200)
				turn(257)
				assert.same({ 5, true }, { pushed(), tactictm.stands })
				local atX = 600
				tactictm.readHome = function()
					return { x = atX, z = 600, theirs = 100, edge = 1, holdRatio = 0.5 }
				end
				tactictm.lineAlone = function()
					return false
				end
				turn(314)
				assert.equal(5, pushed())
				atX, tactictm.fight = 900, true -- it fights where it is
				turn(371)
				assert.equal(5, pushed())
				tactictm.fight = false
				turn(428)
				assert.same({ nil, false }, { pushed(), tactictm.stands })
				assert.equal(1, #M.lines("push .* event=hold units=3 .* end=hold$"))
				assert.equal(1, #M.lines("covered event=end choice=stand .* why=hold seconds=7 "))
				tactictm.readHome, tactictm.lineAlone = nil, nil
			end)

			it("the tower gone, it goes back to the place and wins it as every place", function()
				ratios[900] = 1
				turn(200)
				M.moveTo(list, militarytm.POST_X[0], militarytm.POST_Z[0])
				turn(257)
				tactictm:coverTurn(LINE, 290) -- no hit since then: it would have won, and called a builder
				world.statics[700], world.threat[9], world.threat[12] = nil, nil, nil
				turn(314)
				assert.same({ 5, "advance", false }, { pushed(), tactictm.phase, tactictm.stands })
				assert.same({ 600, 600 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
				turn(371)
				assert.is_nil(tactictm.WON) -- not there yet
				M.moveTo(list, 600, 600)
				turn(428)
				turn(485)
				turn(542)
				assert.equal(9, tactictm.WON.i)
				assert.equal(1, #M.lines("covered event=end choice=stand .* why=won seconds=11 .* builders=1$"))
			end)

			it("a tower in the cell of the target: it stays on it till it loses there, then stands", function()
				world.statics[700] = nil
				known(702, 750, 700)
				ratios[600] = 0.9 -- under the bar of a start, over holdRatio
				turn(200)
				assert.same({ 5, "arrive", false }, { pushed(), tactictm.phase, tactictm.stands })
				assert.equal(
					1,
					#M.lines("covered event=start choice=take cell=9 .* towercell=9 .* estimate=0.90 bar=0.50 ")
				)
				ratios[600] = 0.4
				turn(257)
				assert.same({ 5, true }, { pushed(), tactictm.stands })
				ratios[600] = 0.9
				turn(314)
				assert.is_true(tactictm.stands)
				ratios[600] = 1.1
				turn(371)
				assert.same({ 5, "advance", false }, { pushed(), tactictm.phase, tactictm.stands })
			end)

			it("its cell out of the race, a bot gets to the tower: as every other", function()
				local raceCells, asked = tactictm.raceCells, nil ---@type function, table?
				tactictm.raceCells = function(self, SOME, POINT)
					asked, PUSHABLE = POINT, POINT and { 5, 6 } or { 5 }
					return raceCells(self)
				end
				ratios[900] = 1
				turn(200)
				assert.is_true(tactictm.stands)
				assert.same({ x = 900, z = 600 }, asked)
				ratios[900] = 1.5
				turn(257)
				assert.same({ 6, "advance", false }, { pushed(), tactictm.phase, tactictm.stands })
				assert.equal(1, #M.lines("covered event=start choice=stand .* estimate=1.00 bar=1.00 "))
				assert.equal(1, #M.lines("push spot=6 .* event=switch .* why=tower "))
			end)

			it("nobody walks to it: it stands; one under way, or a gun that covers our base too: nothing", function()
				PUSHABLE = { 5 }
				turn(200)
				assert.is_true(tactictm.stands)
				assert.equal(1, #M.lines("covered event=start choice=stand .* estimate=%-1.00 bar=%-1.00 "))
				tactictm.stands = false
				SgoTeam.place(world, 700, "armllt", 12, 900, 600, SgoTeam.ENEMY_TEAM).beingBuilt = true
				turn(257)
				assert.is_false(tactictm.stands)
				world.units[700].beingBuilt = nil
				UNIT.RANGE.G = 4650
				turn(314)
				assert.is_false(tactictm.stands)
			end)

			it("the hits in its line: all, of the tower, at its place out of the fire; the dead", function()
				ratios[900] = 1
				tactictm:CoverHit(700, 50, false)
				turn(200)
				tactictm:CoverHit(700, 30, false)
				tactictm:CoverHit(700, 20, true)
				tactictm:CoverHit(nil, 10, true)
				tactictm:CoverLost(100)
				tactictm:pushEnd(LINE, "leave", 500, 0)
				local END = "hit=yes estimate=1.00 bar=1.00 why=leave seconds=10 stood=0 hurt=60 bytower=50 lost=100 hits=2"
					.. " towerhits=1 builders=0$"
				assert.equal(1, #M.lines("covered event=end choice=stand cell=9 .* " .. END))
				assert.same({ nil, {} }, { tactictm.COVER, tactictm.HIT_US })
			end)

			it("the black box off: the same choices, and nothing of it", function()
				world.env.DebugGM.BLACKBOX = false
				ratios[900] = 1
				turn(200)
				assert.same({ true, nil }, { tactictm.stands, tactictm.COVER })
				ratios[900] = 1.1
				turn(257)
				assert.same({ 6, nil }, { pushed(), tactictm.COVER })
				assert.equal(0, #M.lines("covered "))
			end)
		end)

		describe("its scout", function()
			local near, far ---@type table, table

			local function scout(x, z)
				local behaviour = M.unit("armflea", x, z)
				return behaviour
			end

			local function gather()
				postTurn()
				frontLine(3)
				apart()
				tactictm:pushStart(100)
				assert.equal(5, gathering())
			end

			it("the closest goes to the spot when the gather starts, and goes on in danger", function()
				near, far = scout(700, 700), scout(1500, 200)
				M.scouttm:addDanger(near, 900, 650, 650, 100, 100) -- on its road: only its own trips look at it (order 95)
				gather()
				assert.same(
					{ true, 600, 600, false },
					{ near.pushTrip, near.targetX, near.targetZ, far.pushTrip == true }
				)
				M.scouttm:scoutDanger(near, "danger")
				M.scouttm:scoutAlarms(150)
				assert.same({ true, "going" }, { near.pushTrip, M.scouttm.pushScoutState })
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
				M.scouttm:turnScouts(200)
				assert.same({ false, "arrived" }, { near.pushTrip == true, M.scouttm.pushScoutState })
				M.moveTo(list, 700, 500)
				tactictm:pushStart(100 + 20 * 30)
				assert.equal(1, #M.lines("event=start .* scout=yes towers=0"))
			end)

			it("dead before it arrives", function()
				near = scout(700, 700)
				gather()
				near:OwnerDead()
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
			M.moveTo(list, 600, 600)
			militarytm:lineCentre(LINE)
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
			assert.equal(0, #M.lines("push .* end=")) -- it goes on
		end)

		-- order 59 (pandaro): one army, forward or back; order 102: under holdRatio where it is
		it("pushing, under holdRatio where it is: the push ends, all to the line by MOVE, the called too", function()
			postTurn()
			local LINE = frontLine(3)
			SgoTeam.armyIs(tactictm, "advance")
			setPush(5)
			LINE.range, LINE.reach = 300, 300
			LINE.fighting, LINE.fightFrame, LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = true, 2000, 3, 0, 0, 0
			M.moveTo(list, 300, 300)
			militarytm:LineKill({ RANGE = {} }, 120, 300, 300) -- an enemy dead in its reach: killed by the push
			list[1].called = LINE.fightId
			estimate = 0.95 -- between the two limits: it goes on
			assert.is_false(tactictm:armyFight(LINE, 2000))
			assert.equal("advance", tactictm:State())
			estimate = 0.4
			local moves = #M.ordersOf(SgoTeam.CMD.MOVE)
			assert.is_true(tactictm:armyFight(LINE, 2000)) -- the first turn of the fight
			assert.same({ "line", false }, { tactictm:State(), LINE.fighting })
			assert.is_nil(pushed())
			assert.same({ 0, 0, 0, 0 }, posts())
			assert.equal(moves + 3, #M.ordersOf(SgoTeam.CMD.MOVE))
			assert.equal(
				1,
				#M.lines("push spot=5 x=600 z=600 event=leave units=3 metal=300 killed=120 lost=0 estimate=0.40")
			)
			assert.equal(1, #M.lines("event=leave .* localRatio=0.40 .* holdRatio=0.50 at=here"))
			assert.equal(
				1,
				#M.lines("frontline from=advance to=line why=disadvantage units=3 estimate=0.40 .* at=here")
			)
		end)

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

			local function fire(theirs, support) -- the same at every place; the army is worth 3 * 54
				fireAt = function()
					return theirs, support or 0
				end
			end

			it(
				"under holdRatio on the line: back by the same depth, out of the range of who reaches a part of it",
				function()
					foe(900, 300, 400) -- reaches the first two cells: the first one till 100 behind
					foe(900, 300, 100) -- none
					fight(2000)
					estimate = 0.95
					assert.is_false(tactictm:armyFight(LINE, 2000)) -- between the two limits: it fights
					estimate = 0.4
					assert.is_true(tactictm:armyFight(LINE, 2000))
					assert.same({ "back", false }, { tactictm:State(), LINE.fighting })
					assert.same({ { 400, 400, 400 }, { 300, 500, 700 } }, { places() }) -- 100 and STEP_OUT
					assert.equal(1, #M.lines("frontline from=line to=back why=disadvantage units=3 estimate=0.40"))
					assert.same({ 700, 500 }, { militarytm.POST_X[0], militarytm.POST_Z[0] }) -- the post as on the line
				end
			)

			it("the enemy gone: on the line; never past the height of the middle of the base", function()
				SgoTeam.armyIs(tactictm, "back")
				foe(900, 500, 700) -- till 400 behind
				assert.same({ 300, 300, 300 }, (places()))
				FOES[1] = nil
				assert.same({ 600, 600, 600 }, (places()))
				FOES[1] = { x = 1100, z = 500, layer = "G" } -- a dot: 600, till 100 behind
				assert.same({ 400, 400, 400 }, (places()))
				FOES[1].layer = "A"
				assert.same({ 600, 600, 600 }, (places()))
			end)

			it("on the line again over twice holdRatio where the line has the most enemy on it", function()
				SgoTeam.armyIs(tactictm, "back")
				fight(2000)
				local theirs = 200
				fireAt = function(_, z) -- with a tower of ours, or an ally, there
					return z == 500 and theirs or 10, z == 500 and 38 or 0
				end
				assert.is_false(tactictm:armyFight(LINE, 2000)) -- 200 : 200
				theirs = 199
				assert.is_true(tactictm:armyFight(LINE, 2000))
				assert.equal("line", tactictm:State())
				assert.same({ 600, 600, 600 }, (places()))
				assert.equal(
					1,
					#M.lines(
						"frontline from=back to=line why=advantage units=3 estimate=1.01 localRatio=1.01 exchange=1.00"
							.. " edge=1.01 advance=0.50 caution=0.50 holdRatio=0.50 at=line atX=600 atZ=500 theirs=199"
							.. " atOurs=200 dealt=0 hurt=0$"
					)
				)
				SgoTeam.armyIs(tactictm, "back")
				fire(0)
				assert.is_true(tactictm:armyFight(LINE, 2030)) -- nobody may fire there
				SgoTeam.armyIs(tactictm, "back")
				tactictm.Line = function()
					return {}, {}, 0
				end
				assert.is_false(tactictm:armyFight(LINE, 2060)) -- no line to be on
			end)

			it("the limit by where the place is and by the boldness, no wait and no fight needed", function()
				fire(200)
				bold = 0.2 -- 0.81 over 0.8
				assert.is_false(tactictm:armyFight(LINE, 2000))
				advance = 0 -- at our base never
				fire(1000000)
				assert.is_false(tactictm:armyFight(LINE, 2000))
				advance = 0.6
				fire(200)
				assert.is_true(tactictm:armyFight(LINE, 2000))
			end)

			it(
				"one place to go back and to come: the cell of the line with the most enemy, not where the units are",
				function()
					fireAt = function(_, z) -- of the cells at 300, 500 and 700; the units elsewhere
						return z == 500 and 400 or (z == 300 or z == 700) and 399 or 9999, z == 500 and 38 or 0
					end
					M.moveTo(list, 600, 900)
					assert.is_false(tactictm:armyFight(LINE, 2000)) -- 200 : 400
					fireAt = function(_, z)
						return z == 500 and 400 or (z == 300 or z == 700) and 399 or 0, z == 500 and 37 or 9999
					end
					assert.is_true(tactictm:armyFight(LINE, 2000))
					assert.equal(1, #M.lines("to=back .* at=line atX=600 atZ=500"))
					assert.is_false(tactictm:armyFight(LINE, 2057))
				end
			)

			it(
				"the exchange: the damage it gave keeps it, the damage it took sends it back, and keeps it back",
				function()
					fire(400) -- 0.4
					local COUNTS = LINE.PHASE
					COUNTS.dealt, COUNTS.hurt = 100, 0 -- 0.51
					assert.is_false(tactictm:armyFight(LINE, 2000))
					fire(200) -- 0.81
					COUNTS.dealt, COUNTS.hurt = 0, 100 -- 0.54
					assert.is_false(tactictm:armyFight(LINE, 2000))
					COUNTS.hurt = 200 -- 0.41
					assert.is_true(tactictm:armyFight(LINE, 2000))
					assert.equal(1, #M.lines("to=back .* localRatio=0.81 exchange=0.50 edge=0.41 .* dealt=0 hurt=200$"))
					fire(150) -- 1.08, but the exchange 0.43
					assert.is_false(tactictm:armyFight(LINE, 2030))
					COUNTS.dealt = 200
					assert.is_true(tactictm:armyFight(LINE, 2060))
					COUNTS.dealt, COUNTS.hurt = 0, 5000
					fire(0) -- nobody may fire there: nothing to go back from
					assert.is_false(tactictm:armyFight(LINE, 2090))
				end
			)

			it(
				"the exchange is of the damage: who dies near it by a tower does not count, a new phase starts at 1",
				function()
					local function exchange()
						return tactictm:readAt("line", LINE, 600, 500).exchange
					end
					LINE.reach, LINE.range = 300, 300
					fire(1000)
					militarytm:LineKill({ RANGE = {} }, 500, 600, 520)
					militarytm:LineDead(list[1])
					assert.equal(1, exchange())
					LINE.PHASE.dealt = 500 -- nobody dead
					assert.equal(1.5, exchange())
					LINE.PHASE.hurt = 1000
					assert.equal(0.75, exchange())
					tactictm:newPhase("gather", LINE, 2000)
					assert.equal(1, exchange())
				end
			)

			it("the killed are the ones near one of its units, however far from its middle", function()
				LINE.reach = 100
				M.moveTo(list, 600, 1500, 3, 3)
				militarytm:LineKill({ RANGE = {} }, 7, 600, 1590) -- not in a fight
				fight(2000)
				LINE.fallen = 0
				militarytm:LineKill({ RANGE = {} }, 120, 600, 1590)
				militarytm:LineKill({ RANGE = {} }, 50, 600, 1650)
				assert.same({ 120, 120, 127 }, { LINE.killed, LINE.killedAll, LINE.PHASE.killed })
				militarytm:LineDead(list[1])
				assert.same({ 54, 54 }, { LINE.lost, LINE.PHASE.lost })
			end)

			it("near a dead enemy one unit is enough: the others are not looked at", function()
				M.moveTo(list, 600, 600)
				assert.same(
					{ 1, LINE.count },
					{ militarytm:unitsNear(LINE, 600, 600, 100, 1), militarytm:unitsNear(LINE, 600, 600, 100) }
				)
			end)

			it("says in the line pushwait the count that keeps it back", function()
				fight(2000)
				fire(1000)
				tactictm:armyFight(LINE, 2000)
				assert.is_false(tactictm:armyFight(LINE, 2030))
				tactictm:pushWait("back", 2030, LINE, 0, 0)
				assert.equal(
					1,
					#M.lines("pushwait why=back .* localRatio=0.16 .* holdRatio=0.50 at=line .* theirs=1000 ")
				)
				tactictm:pushWait("t2", 2090, LINE, 0, 0)
				assert.equal(1, #M.lines("pushwait why=t2 .* estimate=0.00 empty=no$"))
			end)

			it("the black box off: no line of the army, the same choices", function()
				world.env.DebugGM.BLACKBOX = false
				fight(2000)
				fire(1000)
				tactictm:armyFight(LINE, 2000)
				tactictm:armyFight(LINE, 2030)
				assert.equal("back", tactictm:State())
				assert.equal(0, #M.lines("frontline"))
			end)

			it("a push lost: on the line; back: no gather nor push", function()
				SgoTeam.armyIs(tactictm, "advance")
				setPush(5)
				tactictm:pushEnd(LINE, "exit", 2000, 0.95)
				assert.equal("line", tactictm:State())
				SgoTeam.armyIs(tactictm, "back")
				tactictm:pushStart(2800)
				assert.not_equal("gather", tactictm.phase)
				assert.equal(1, #M.lines("pushwait why=back"))
			end)

			it("a line hold every 30 seconds: the units in place, the section, how wide and deep they are", function()
				SgoTeam.armyIs(tactictm, "back")
				foe(900, 300, 400)
				M.moveTo(list, 400, 300, 1, 1)
				M.moveTo(list, 400, 500, 2, 2)
				M.moveTo(list, 700, 700, 3, 3)
				for n = 1, 3 do
					list[n].lineX, list[n].lineZ = 400, 100 + 200 * n
				end
				tactictm.FRONT_X, tactictm.FRONT_Z, tactictm.frontCount = tactictm:Line()
				militarytm:backPoints() -- as the turn of the army back does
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
			SgoTeam.armyIs(tactictm, "back")
			estimate = 0.4
			postTurn()
			militarytm:turnLines(100)
			assert.equal("back", tactictm:State())
			local dead = SQUAD.MEMBERS
			SQUAD.MEMBERS = {}
			postTurn()
			militarytm:turnLines(200)
			assert.equal("line", tactictm:State())
			assert.is_nil(militarytm.LINES[0])
			assert.equal(1, #M.lines("frontline from=back to=line why=empty units=0 estimate=0.00"))
			dead[1].post = nil
			estimate = 0.5 -- no push
			SQUAD.MEMBERS = { dead[1] } -- the next turn, a new unit
			postTurn()
			militarytm:turnLines(300)
			assert.equal(0, dead[1].post)
			assert.same({ 700, 500 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
			assert.equal(1, militarytm.LINES[0].count)
			assert.equal(1, #M.lines("why=empty")) -- once
		end)

		-- order 104: the army on the line holds with fight there, edge at most twice holdRatio
		it("no push while the line holds, nor while T2: the gather falls, the push ends", function()
			postTurn()
			local LINE = frontLine(3)
			apart()
			local fightAt = 1 -- where it is, at the limit to come back
			militarytm.Estimate = function(_, _, x)
				return x == 600 and 1.5 or fightAt -- the spot 5, else the army
			end
			local theirs = 100
			world.ai.controlam.LocalRatio = function(_, x, z, _, force)
				local ratio = militarytm:Estimate(nil, x, z)
				return ratio, theirs > 0 and ratio * theirs or force, theirs
			end
			local function turn(frame) -- true: the army moved
				local moved = tactictm:armyFight(LINE, frame)
				tactictm:pushStart(frame)
				return moved
			end
			assert.is_false(turn(100))
			assert.equal("line", tactictm.phase)
			assert.equal(1, #M.lines("pushwait why=hold"))
			theirs = 0 -- nobody may fire there: no fight
			turn(150)
			assert.equal("gather", tactictm.phase)
			theirs, fightAt = 100, 0.95 -- the gather falls
			assert.is_false(turn(200))
			assert.equal("line", tactictm.phase)
			assert.equal(1, #M.lines("event=cancel .* why=hold"))
			fightAt = 1.01
			turn(250)
			assert.equal("gather", tactictm.phase)
			fightAt = 0.4 -- under the lower one the army goes back, and it falls
			assert.is_true(tactictm:armyFight(LINE, 300))
			tactictm:pushStart(300)
			assert.not_equal("gather", tactictm.phase)
			assert.equal(1, #M.lines("event=cancel .* why=back"))
			fightAt = 1.1
			assert.is_true(tactictm:armyFight(LINE, 330))
			tactictm:pushStart(400)
			t2 = 1 -- the advanced lab starts while it gathers
			tactictm:pushStart(500)
			assert.not_equal("gather", tactictm.phase)
			assert.equal(1, #M.lines("event=cancel .* why=t2"))
			t2 = 0
			tactictm:pushStart(600)
			M.moveTo(list, 700, 500)
			tactictm:pushStart(600 + 600)
			assert.same({ 5, "advance" }, { pushed(), tactictm:State() })
			assert.equal(1, #M.lines("frontline from=gather to=advance .* estimate=1.50 .* at=target atX=600 atZ=600"))
			assert.equal(1, #M.lines("event=start .* scout=%a+ towers=0 localRatio=1.50 .* at=target"))
			t2 = 1 -- and while it pushes
			postTurn()
			assert.same({ "line" }, { tactictm:State() })
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=t2"))
			assert.equal(1, #M.lines("frontline from=advance to=line why=t2 units=3 estimate=1.10 .* at=here"))
		end)

		it("the end of a push, whatever ended it: on the line, then back if the line loses (order 103)", function()
			postTurn()
			local LINE = frontLine(3)
			local here, line = 0.4, 0.6
			militarytm.Estimate = function(_, _, x)
				return (x == 500 or x == 700) and line or here
			end
			for _, event in ipairs({ "exit", "leave", "done", "t2" }) do
				SgoTeam.armyIs(tactictm, "advance")
				line = 0.6
				setPush(5)
				tactictm:pushEnd(LINE, event, 2000, 0.4)
				assert.equal("line", tactictm:State())
				assert.is_false(tactictm:armyFight(LINE, 2057))
				line = 0.4
				assert.is_true(tactictm:armyFight(LINE, 2057))
				assert.equal("back", tactictm:State())
			end
		end)

		-- order 60: the estimate at the spot again when it goes; order 67: the vote again while it gathers
		it("gathering, another target takes its place when it wins; none tried: the gather falls", function()
			postTurn()
			local LINE = frontLine(3)
			apart()
			local spotAt, otherAt = 1.5, 1.5
			militarytm.Estimate = function(_, _, x)
				return x == 600 and spotAt or otherAt
			end
			tactictm:pushStart(100)
			assert.equal(5, gathering())
			spotAt = 0.95 -- over EXIT, under START: 6 wins
			tactictm:pushStart(150)
			assert.equal(6, gathering())
			assert.equal(1, #M.lines("pushvote event=switch cells=2 checked=2 winner=12"))
			otherAt = 0.95
			tactictm:pushStart(100 + 600)
			assert.same({ nil, "line" }, { pushed(), tactictm:State() })
			assert.equal(1, #M.lines("push spot=6 .*event=cancel .* estimate=0.95 .*why=estimate"))
			assert.equal(3, LINE.count)
		end)

		-- order 104, 1 (pandaro): the builder neither calls the army nor denies it a target
		it("a push asks nobody that builds: it starts and arrives with no builder at all", function()
			postTurn()
			M.moveTo(list, 700, 500)
			frontLine(3)
			world.ai.builderstm.LIST = {}
			tactictm:pushStart(100)
			assert.equal(5, pushed())
			tactictm.pushArrived = true
			tactictm:armyTurn(200)
			assert.equal(5, pushed())
		end)

		-- order 104: what a phase was, only for the black box
		it("a phase counts its hits, its metal and its turns in a fight; another one starts from zero", function()
			postTurn()
			militarytm:turnLines(100)
			local LINE = militarytm.LINES[0]
			LINE.PHASE, LINE.reach = militarytm.NewCounts(), 300
			world.env.VFS.Include("luarules/gadgets/ai/SGO/damage_am.lua")
			world.env.DebugGM.BLACKBOX = true
			world.ai.damageam = setmetatable({ ai = world.ai }, { __index = world.env.DamageAM })
			local foeID = M.newID()
			SgoTeam.place(world, foeID, "armwar", 1, 400, 300, SgoTeam.ENEMY_TEAM)
			local function unit(id, team)
				return {
					ID = function()
						return id
					end,
					Team = function()
						return team
					end,
					AllyTeam = function()
						return team == SgoTeam.TEAM and world.ai.allyId or -1
					end,
				}
			end
			local OURS, FOE = unit(list[1].id, SgoTeam.TEAM), unit(foeID, SgoTeam.ENEMY_TEAM)
			local function hit(amount, weapon)
				return {
					Damage = function()
						return amount
					end,
					DamageType = function()
						return weapon
					end,
				}
			end
			local WAR, PW = world.ai.armygm.UNITS.armwar, list[1].UNIT
			militarytm:UnitDamaged(OURS, FOE, hit(PW.hp / 2, 1))
			militarytm:UnitDamaged(FOE, OURS, hit(WAR.hp / 4, 1))
			militarytm:UnitDamaged(FOE, OURS, hit(WAR.hp / 4, -1)) -- a fall
			militarytm:UnitDamaged(OURS, OURS, hit(PW.hp / 2, 1)) -- ours
			list[2].post = -3
			militarytm:UnitDamaged(unit(list[2].id, SgoTeam.TEAM), FOE, hit(PW.hp / 2, 1)) -- on a leak
			list[2].post = 0
			assert.same({ PW.metalCost / 2, WAR.metalCost / 4 }, { LINE.PHASE.hurt, LINE.PHASE.dealt })
			militarytm:LineKill({ RANGE = {} }, 120, list[1]:Position())
			militarytm:LineDead(list[1])
			tactictm:fightAt(LINE, { theirs = 1, edge = 1, holdRatio = 0.5 })
			tactictm:fightAt(LINE, { theirs = 1, edge = 1.01, holdRatio = 0.5 })
			tactictm:fightAt(LINE, { theirs = 0, edge = 1, holdRatio = 0.5 })
			assert.same({ 120, PW.metalCost, 1 }, { LINE.PHASE.killed, LINE.PHASE.lost, LINE.PHASE.fights })
			tactictm.phase, tactictm.phaseFrame = "line", 100
			tactictm:newPhase("gather", LINE, 1000)
			assert.equal(
				1,
				#M.lines("phase from=line to=gather fight=no frames=900 hurt=27 dealt=%d+ lost=54 killed=120 fights=1")
			)
			assert.same(militarytm.NewCounts(), LINE.PHASE)
		end)

		-- order 57-bis: a push always ends
		it("is dead when nobody goes to its spot, its line never made", function()
			setPush(5)
			militarytm:turnLines(3000)
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead units=0"))
		end)

		it("is dead when no unit has its post any more", function()
			postTurn()
			setPush(5)
			for _, behaviour in ipairs(list) do
				behaviour.post = -2
			end
			militarytm:turnLines(3000)
			assert.is_nil(pushed())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead"))
		end)

		-- order 104 (pandaro): the median point in the cell of the target, here x and z from 512 to 640
		it("arrives with its median point in the cell of the target, on either axis", function()
			local LINE = spotLine(3)
			setPush(5)
			M.moveTo(list, 2000, 2000)
			M.moveTo(list, 600, 600, 1, 1)
			M.moveTo(list, 520, 900, 2, 2) -- in x two of three, in z one
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 1000)
			assert.not_equal("arrive", tactictm.phase)
			M.moveTo(list, 2000, 630, 3, 3) -- in z too, none but the first in the cell
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 1001)
			assert.equal("arrive", tactictm.phase)
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=arrive units=3"))
			assert.equal(1, #M.lines("phase from=advance to=arrive fight=no .* units=3 cell=" .. tactictm.PUSH.i))
		end)

		it("just out: not arrived, wherever its places are, until its units are at the target (order 95)", function()
			local LINE = spotLine(4)
			M.moveTo(list, 2000, 2000)
			setPush(5)
			militarytm:armyOut(LINE, 2000, 2000) -- its places at the tower, far from the target
			militarytm:linePlaces(LINE, 1000)
			militarytm:lineCentre(LINE) -- its middle on its places
			militarytm:linePush(LINE, 1000)
			assert.not_equal("arrive", tactictm.phase)
			assert.equal(0, #M.lines("event=arrive"))
			M.moveTo(list, 600, 600, 1, 3) -- 3 of 4
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 1001)
			assert.same({ 1001, "arrive" }, { LINE.holdFrame, tactictm.phase })
			M.moveTo(list, 2000, 2000) -- away and back: it is arrived once
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 5000)
			M.moveTo(list, 600, 900)
			militarytm:lineCentre(LINE)
			militarytm:linePush(LINE, 5001)
			assert.same({ 1, 1 }, { #M.lines("event=arrive"), #M.lines("event=hold") })
		end)

		it("writes the boldness once a minute (order 67)", function()
			tactictm.boldLineFrame = nil -- the turns before the spec wrote it too
			tactictm:boldnessLine(100)
			tactictm:boldnessLine(1899)
			tactictm:boldnessLine(1900)
			tactictm:boldnessLine(2000)
			assert.equal(2, #M.lines("boldness mex="))
		end)

		it("only reads the signals of the boldness, with the black box on or off; off, no line", function()
			local BOLD = world.ai.controlam:BoldOf(SgoTeam.TEAM)
			BOLD.advantage, BOLD.cover = -1, -1
			for n, lines in ipairs({ 1, 0 }) do
				world.env.DebugGM.BLACKBOX = n == 1
				tactictm.boldLineFrame = nil
				local before = #M.lines("boldness mex=")
				tactictm:armyTurn(1900 * n)
				assert.equal(before + lines, #M.lines("boldness mex="))
				assert.same({ -1, -1 }, { BOLD.advantage, BOLD.cover })
			end
		end)

		-- pandaro, 24 December: the lab of level 3 being built stops the pushes no more (it did from order 72)
		it("our lab of level 3 being built stops no push: a new one starts, the one going goes on", function()
			postTurn()
			M.moveTo(list, 700, 500)
			frontLine(3)
			world.ai.labstm.T3Labs = function()
				return 1 -- under way
			end
			assert.is_nil(tactictm:pushBlock())
			tactictm:pushStart(100)
			assert.same({ 5, "advance" }, { pushed(), tactictm:State() })
			postTurn()
			assert.same({ 5, "advance" }, { pushed(), tactictm:State() })
			assert.equal(0, #M.lines("event=t3"))
			assert.equal(0, #M.lines("end=t3"))
			assert.equal(0, #M.lines("why=t3"))
		end)

		-- order 58: the post of the push is one at once, not only at the next lookPosts
		it("started, React between two Plans: its units keep the post of the push, and the push lives", function()
			postTurn()
			M.moveTo(list, 700, 500) -- together already: it goes at once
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
			local function place(FIELDS, state)
				unit.post, unit.inLine, unit.support = 0, true, false
				for key, value in pairs(FIELDS) do
					unit[key] = value
				end
				SgoTeam.armyIs(tactictm, state or "line")
				return militarytm:placeOf(unit)
			end
			assert.same({ "line", "way", "gather", "retreat", "advance", "back" }, {
				place({}),
				place({ inLine = false }, "gather"),
				place({}, "gather"),
				place({}, "retreat"),
				place({}, "advance"),
				place({ inLine = false }, "back"),
			})
			assert.same({ "building", "join", "reinforce" }, {
				place({ post = -1 }, "advance"),
				place({ post = -2 }, "advance"),
				place({ post = -4 }, "advance"),
			})
			local raider = M.unit("armpw")
			M.guard(raider)
			raider.post = -3
			assert.equal("guard", raider:Place())
			M.raidertm.guardTarget = {}
			assert.equal("leak", raider:Place())
			assert.equal("support", place({ support = true }))
			assert.same({ "scout", "none" }, { M.unit("armflea"):Place(), M.unit("armfig"):Place() })
			unit.support, unit.post = false, nil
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
			list[1]:OwnerDead()
			assert.equal(3, #M.lines("fallen"))
		end)
	end)
end)
