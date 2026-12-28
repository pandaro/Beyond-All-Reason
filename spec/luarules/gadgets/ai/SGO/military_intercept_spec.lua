---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- military_intercept.lua and tactic_leak.lua (orders 54, 71, 112): the group of raiders on the enemy groups past the line,
-- and when each leak is over; which one it goes to is in tactic_guard_spec.lua. A map of 4 x 3 cells; the
-- enemy toward +z, our side of the line z under 512 (rows 1 and 2): a blob in row 3 has not passed it
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO military_intercept", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm ---@type table, table, table
	--- four armpw of the squad that forms, at x 400, 500, 600, 700 and z 500: the first two of the group of raiders, the
	--- others at the front post
	local list ---@type table[]
	local part ---@type number? how far the blob is from our start (ControlAM:Advance): 0, 0.5 the middle of the map

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	local function centre(X, Z)
		local POS = world.grid.CELLS[cell(X, Z)].POS
		return POS.x, POS.z
	end

	local function posts() -- the post of every unit of the list
		local OUT = {}
		for n, behaviour in ipairs(list) do
			OUT[n] = behaviour.post or false
		end
		return OUT
	end

	local function blob(id, X, Z, metal, radar) -- an enemy group at the centre of the cell
		local x, z = centre(X, Z)
		local BLOB = M.newBlob(id, x, z, metal)
		if radar then
			BLOB.KNOWN.count, BLOB.GUESS.count = 0, 1
		end
		world.blobs.G[#world.blobs.G + 1] = BLOB
		return BLOB
	end

	local function join(n) -- the unit is of the group
		list[n].guard = true
		table.insert(militarytm.GUARDS, list[n])
	end

	local function look(frame) -- the leaks, the posts, and every unit at its post
		militarytm:lookPosts(frame or 100)
		M.nextTurn()
		militarytm:postSquad(M.squadOf(list[4]))
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm, tactictm = M.world, M.militarytm, M.world.ai.tactictm
		list = M.army(4)
		M.atBase(list)
		M.turn()
		local XS, ZS = { 500, 700 }, { 500, 500 }
		tactictm.Line = function()
			return XS, ZS, 2
		end
		tactictm.ClosestFront = function()
			return 700, 500, 0
		end
		world.ai.alliesam.Base = function()
			return 300, 300
		end
		tactictm.BehindLine = function(_, _, z)
			return z < 512
		end
		tactictm.InLane = function()
			return true
		end
		tactictm.InPart = tactictm.InLane
		world.ai.enemyam.ClosestBase = function(_, x, z)
			return 896, 2000, (x - 896) ^ 2 + (z - 2000) ^ 2
		end
		part = 0.5
		world.ai.controlam.Advance = function()
			return part
		end
		world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
		militarytm.Estimate = function(_, SQUAD, _, _, BLOB) -- the metal of the interceptors over the one of the blob
			return SQUAD.force / BLOB.metal
		end
		world.ai.damageam = {
			Destroyed = function()
				return 0, 0
			end,
		}
		world.env.DebugGM.BLACKBOX = true
		join(1)
		join(2)
		militarytm:lookPosts(0) -- the posts, then every unit at its own
		M.nextTurn()
		militarytm:postSquad(M.squadOf(list[1]))
		for n in ipairs(list) do -- out of the lab: never at their place yet
			M.moveTo(list, 300 + 100 * n, 500, n, n)
		end
	end)

	describe("the target", function()
		it("a scout alone past the line: all the group goes, by a post of its own, nobody of the line", function()
			blob(7, 2, 2, 20) -- a scout: 20 metal
			look()
			local LEAK = tactictm.LEAKS[1]
			local x, z = centre(2, 2)
			assert.same({ -3, 7, true, x, z }, { LEAK.key, LEAK.blobId, LEAK.passed, LEAK.blobX, LEAK.blobZ })
			assert.same({ { -3, 0 }, { -3, -3, 0, 0 } }, { militarytm.POSTS, posts() })
			local START = "leak event=start key=%-3 x=384 z=384 enemies=1 metal=20 seen=yes passed=yes force=108"
			assert.equal(1, #M.lines(START .. " stake=20 blob=7 owners=1$"))
			assert.equal(1, #M.lines("leak event=post key=%-3 x=384 z=384 why=attack postx=384 postz=384"))
		end)

		it("order 70: the IDs of the prey; at the control why=lost what became of them", function()
			blob(7, 2, 2, 20)
			local i = cell(2, 2)
			local SETS = { [11] = "los", [12] = "ghost", [13] = "radar", [14] = "los" } -- 14 dies, 13 is a dot
			for id, set in pairs(SETS) do
				world.enemies[#world.enemies + 1] = { id = id, INDEX = i, layer = "G", set = set }
				world.enemyUnits[id] = world.enemies[#world.enemies]
				world.units[id] = { dying = false }
			end
			look(100)
			assert.equal(4, tactictm.LEAKS[1].idCount)
			world.blobs.G = {}
			world.units[14] = nil -- dead
			world.enemyUnits[14].INDEX = nil
			world.blobs.G[1] = M.newBlob(9, 700, 600, 30) -- another blob, not past the line, away from the cell of the prey
			world.enemyUnits[12].INDEX = world.grid:RawPosToIndex(700, 600)
			look(130)
			assert.equal(
				1,
				#M.lines(
					"leak event=post key=%-3 .* why=lost .* ids=4 alive=3 los=1 radar=1 ghost=1 inblob=1 other=9 out=0"
				)
			)
		end)

		it("none before the line, of a unit that hits our things too", function()
			local BLOB = blob(7, 2, 3, 20) -- not past the line: the line of the army does for it (order 71)
			BLOB.hitsOurs = true
			look()
			assert.same({ 0, { -3, -3, 0, 0 } }, { #tactictm.LEAKS, posts() })
		end)

		it("on the radar only: seen=radar", function()
			blob(7, 2, 2, 20, true)
			look()
			assert.equal(1, #M.lines("leak event=start key=%-3 .* seen=radar passed=yes"))
		end)

	end)

	-- order 112 (pandaro): the line does not move for a leak
	describe("the line", function()
		it("sends nobody: not to a big group in the base, whatever the army does", function()
			militarytm.GUARDS = {}
			for n = 1, 2 do
				list[n].guard, list[n].post = false, 0
			end
			blob(7, 1, 1, 2000)
			for _, state in ipairs({ "line", "gather", "back", "advance", "arrive", "retreat" }) do
				SgoTeam.armyIs(tactictm, state)
				tactictm.PUSH = (state == "advance" or state == "arrive") and M.spotTarget(5, 600, 600) or nil
				tactictm.pushKeep = function()
					return tactictm.PUSH
				end
				for _, behaviour in ipairs(list) do -- in line, or on its way there: the ones out of the lab too
					behaviour.inLine = not behaviour.inLine
				end
				look()
				assert.same({ 0, 0, 0, 0 }, posts(), state)
				assert.equal(state, tactictm:State())
			end
			assert.equal(0, #M.lines("event=go"))
		end)

		it("nor who waits on it while the army pushes", function()
			list[3].post = -2
			tactictm.PUSH = M.spotTarget(5, 600, 600)
			tactictm.phase = "advance"
			tactictm.pushKeep = function()
				return tactictm.PUSH
			end
			blob(7, 1, 1, 2000)
			look()
			assert.same({ { -3, 0, -2 }, { -3, -3, -2, 0 } }, { militarytm.POSTS, posts() })
		end)
	end)

	describe("who is in the group", function()
		local LACKS ---@type boolean
		before_each(function()
			LACKS = true
			tactictm.GuardOpen = function()
				return LACKS
			end
			world.DEFS[world.ids.armpw].raider = true
		end)

		it("the raiders out of the lab while the quota lacks; the others go in the line", function()
			local one = M.unit("armpw")
			local ham = M.unit("armham") -- no raider
			LACKS = false
			local late = M.unit("armpw")
			look()
			assert.same({ true, false, false }, { one.guard, ham.guard, late.guard })
			assert.same({ -3, 0, 0 }, { one.post, ham.post, late.post })
			assert.same({ 162, 3 }, { militarytm:GuardForce() })
		end)

		it("never who is in the line; who is there stays till it is dead", function()
			look()
			assert.same({ -3, -3, 0, 0 }, posts())
			LACKS = false
			look(110)
			assert.same({ -3, -3, 0, 0 }, posts())
			militarytm:Remove(list[1])
			assert.same({ 54, 1 }, { militarytm:GuardForce() })
		end)

		it("without a line it goes where all go, and takes its post once there is one", function()
			local Line = tactictm.Line
			tactictm.Line = function()
				return {}, {}, 0
			end
			militarytm.frontBuilding = function()
				return list[4]:Position()
			end
			look()
			assert.same({ -1, -1, -1, -1 }, posts())
			tactictm.Line = Line
			look(110)
			assert.same({ -3, -3, 0, 0 }, posts())
		end)

		it("is not of the army: it stops no gather (sparse)", function()
			assert.equal(108, militarytm:armyMetal())
		end)
	end)

	describe("the group that waits", function()
		local LINE ---@type table

		local function places(count, x, z) -- of so many units, the post at x, z, the base at 300, 300: where they go
			militarytm.POST_X[-3], militarytm.POST_Z[-3] = x, z
			local MEMBERS = {}
			for n = 1, count do
				MEMBERS[n] = list[n] or M.unit("armpw", 100 + n, 100)
				MEMBERS[n].post, MEMBERS[n].lineX = -3, nil
			end
			LINE = { anchor = -3, count = count, MEMBERS = MEMBERS, SEEN = {} }
			militarytm:linePlaces(LINE, 100)
			return MEMBERS
		end

		before_each(function()
			look()
			tactictm.wayX, tactictm.wayZ = 0, 1
		end)

		it("stands in a row across the way of the line, 60 apart, its ends a bit back, in order across", function()
			local OUT = places(3, 300, 900) -- 600 from the base
			local xs, zs = {}, {}
			for n = 1, 3 do
				xs[n], zs[n] = OUT[n].lineX, OUT[n].lineZ
			end
			assert.near(300, xs[2], 1e-6)
			assert.near(900, zs[2], 1e-6)
			local side, back = 600 * math.sin(0.1), 600 * (1 - math.cos(0.1))
			assert.near(2 * side, math.abs(xs[1] - xs[3]), 1e-6)
			assert.near(900 - back, zs[1], 1e-6)
			assert.near(900 - back, zs[3], 1e-6)
			for n = 1, 2 do -- across is -x here: who is farther there goes farther there
				local a, b = OUT[n], OUT[n + 1]
				assert.equal(a:Position() > b:Position(), a.lineX > b.lineX)
			end
		end)

		it("the ones over a half circle one row farther", function()
			local OUT = places(6, 300, 360) -- 60 from the base: 4 on the half circle
			local PER = {}
			for n = 1, 6 do
				local far = math.floor(math.sqrt((OUT[n].lineX - 300) ^ 2 + (OUT[n].lineZ - 300) ^ 2) + 0.5)
				PER[far] = (PER[far] or 0) + 1
			end
			assert.same({ [60] = 4, [120] = 2 }, PER)
		end)

		it("fights nobody before the line, in reach or not, and goes on standing there", function()
			local BLOB = blob(7, 2, 3, 20) -- 384, 640
			M.moveTo(list, 384, 500, 1, 2)
			local before = #world.orders
			M.turn()
			M.turn()
			assert.is_false(militarytm.LINES[-3].fighting)
			for n = before + 1, #world.orders do
				local order = world.orders[n]
				if order.unit == list[1].id or order.unit == list[2].id then
					assert.equal(SgoTeam.CMD.MOVE, order.commands[1])
				end
			end
			assert.is_nil(list[1].called)
			assert.is_table(BLOB)
			assert.same({ "guard", "guard" }, { militarytm:placeOf(list[1]), list[1].why })
		end)
	end)

	describe("the end", function()
		it("home when the blob is no more past the line; the group back to where it waits", function()
			local BLOB = blob(7, 2, 2, 20)
			look()
			assert.equal(-3, list[1].post)
			BLOB.POS.z = 700 -- back over the line
			look(200)
			assert.same({ 0, nil, { -3, -3, 0, 0 } }, { #tactictm.LEAKS, tactictm.guardTarget, posts() })
			assert.same({ tactictm.waitX, tactictm.waitZ }, { militarytm.POST_X[-3], militarytm.POST_Z[-3] })
			assert.equal(1, #M.lines("leak event=end key=%-3 how=home x=384 z=700 passed=no units=2 frames=100"))
		end)

		it("not home while it hits our things, the line back behind it; home once it stops", function()
			local BLOB = blob(7, 2, 2, 20)
			BLOB.hitsOurs = true
			look()
			tactictm.BehindLine = function(_, _, z) -- the extractor of the line is dead: the line is behind the blob
				return z < 300
			end
			look(110)
			local LEAK = tactictm.LEAKS[1]
			assert.same({ 1, 7, true, LEAK }, { #tactictm.LEAKS, LEAK.blobId, LEAK.passed, tactictm.guardTarget })
			BLOB.hitsOurs = false
			look(130)
			assert.equal(0, #tactictm.LEAKS)
			assert.equal(1, #M.lines("leak event=end .* how=home .* passed=no"))
			BLOB.hitsOurs = true -- ahead of the line, not a leak: the line of the army does for it
			look(140)
			assert.equal(0, #tactictm.LEAKS)
		end)

		describe("its units joined with the ones at the front (order 128)", function()
			local BLOB ---@type table the blob of the leak, its centre back over the line at the second look
			local OWNER ---@type table<integer, table> cell -> its blob

			local function enemy(id, X, Z)
				local x, z = centre(X, Z)
				local ENEMY = { id = id, INDEX = cell(X, Z), layer = "G", set = "los", x = x, z = z }
				ENEMY.UNIT = world.ai.armygm.UNITS.armpw
				world.enemies[#world.enemies + 1], world.enemyUnits[id] = ENEMY, ENEMY
				world.units[id] = { dying = false, x = x, z = z }
				return world.enemyUnits[id]
			end

			before_each(function()
				BLOB = blob(7, 2, 2, 20)
				OWNER = { [cell(2, 2)] = BLOB, [cell(3, 3)] = BLOB }
				world.ai.enemyam.BlobAt = function(_, _, i)
					return OWNER[i]
				end
				enemy(11, 2, 2)
				look()
				BLOB.POS.x, BLOB.POS.z = centre(3, 3)
				enemy(12, 3, 3) -- one at the front
				look(110)
			end)

			it("one still past the line: the leak goes on, with that one and where it is", function()
				local LEAK, x, z = tactictm.LEAKS[1], centre(2, 2)
				assert.same({ 1, 7, true, x, z }, { #tactictm.LEAKS, LEAK.blobId, LEAK.passed, LEAK.blobX, LEAK.blobZ })
				assert.same({ 1, 11 }, { LEAK.idCount, LEAK.IDS[1] })
				assert.equal(LEAK, tactictm.guardTarget)
			end)

			it("home once it is out too, whoever of the front comes back over the line", function()
				local ONE, OTHER = world.enemyUnits[11], world.enemyUnits[12]
				ONE.INDEX, ONE.x, ONE.z = OTHER.INDEX, OTHER.x, OTHER.z
				look(120)
				assert.same({ 0, 1 }, { #tactictm.LEAKS, #M.lines("event=end key=%-3 how=home") })
			end)

			it("killed once it is dead, the others at the front", function()
				world.units[11], world.enemyUnits[11] = nil, nil
				look(120)
				assert.same({ 0, 1 }, { #tactictm.LEAKS, #M.lines("event=end key=%-3 how=killed") })
			end)

			it("in the blob of another leak it is of that one: home", function()
				local OTHER = blob(8, 1, 2, 20)
				OWNER[cell(1, 2)], OWNER[cell(2, 2)] = OTHER, OTHER
				look(120) -- the blob 8 is a leak from this turn
				look(130)
				assert.same({ 1, 8 }, { #tactictm.LEAKS, tactictm.LEAKS[1].blobId })
			end)

			it("out of sight: the group goes where it was, not to the middle of the blob", function()
				world.ai.enemyam.MEMORY[11], world.enemyUnits[11] = world.enemyUnits[11], nil
				look(120)
				militarytm:huntPlaces({ count = 2, MEMBERS = list }, BLOB, 120, false)
				local x, z = centre(2, 2)
				assert.same({ x, z, x, z }, { list[1].lineX, list[1].lineZ, list[2].lineX, list[2].lineZ })
				world.ai.enemyam.MEMORY[11].out = true -- its place seen empty
				look(130)
				assert.equal(0, #tactictm.LEAKS)
			end)
		end)

		-- order 93: MilitaryTM says what the line killed and lost, TacticTM keeps it on the leak
		it("counts once what its lines killed and lost: one with no unit left, then the one at the end", function()
			local BLOB = blob(7, 2, 2, 20)
			look()
			militarytm.LINES[-3] = { anchor = -3, count = 0, killedAll = 100, lostAll = 54, MEMBERS = {} }
			for n = 1, 2 do -- nobody left at the post of the leak
				list[n].post = nil
			end
			militarytm:turnLines(110)
			local LEAK = tactictm.LEAKS[1]
			assert.same({ nil, 100, 54 }, { militarytm.LINES[-3], LEAK.killed, LEAK.lost })
			local LINE = { anchor = -3, count = 0, killedAll = 10, lostAll = 20, MEMBERS = {} }
			militarytm.LINES[-3] = LINE
			BLOB.POS.z = 700 -- back over the line: home
			look(130)
			assert.equal(1, #M.lines("leak event=end key=%-3 how=home .* units=2 frames=30 killed=110 lost=74"))
			assert.same({ 0, 0 }, { LINE.killedAll, LINE.lostAll })
			tactictm:LeakLineGone(LINE) -- its leak is over: nothing
			assert.same({ 110, 74 }, { LEAK.killed, LEAK.lost })
		end)

		-- order 84: not by a time
		it("gone when where the blob was is in our sight or radar and empty; else it stays", function()
			local BLOB = blob(7, 2, 2, 20)
			look()
			world.blobs.G = {}
			assert.is_table(BLOB)
			militarytm:lookPosts(200)
			assert.same({ 384, 384 }, { tactictm.LEAKS[1].blobX, tactictm.LEAKS[1].blobZ })
			militarytm:lookPosts(500) -- not covered: it does not end
			assert.equal(1, #tactictm.LEAKS)
			world.covered = { [cell(2, 2)] = true }
			militarytm:lookPosts(600)
			assert.equal(1, #M.lines("leak event=end key=%-3 how=gone"))
			assert.is_nil(tactictm.guardTarget)
		end)

		it("unseen at once when it is lost with nobody in it: no radar", function()
			local radars = 0
			world.ai.builderstm.LeakRadar = function()
				radars = radars + 1
			end
			blob(7, 2, 2, 20)
			militarytm.GUARDS = {} -- nobody goes
			look()
			look(110)
			assert.equal(1, #tactictm.LEAKS)
			world.blobs.G = {}
			look(120)
			assert.same({ 0, 0 }, { #tactictm.LEAKS, radars })
			assert.equal(1, #M.lines("leak event=end key=%-3 how=unseen .* units=0"))
		end)

		it("unseen too when who was on it dies after it is lost: no more radar", function()
			local radars = 0
			world.ai.builderstm.LeakRadar = function()
				radars = radars + 1
			end
			blob(7, 2, 2, 20)
			look()
			assert.same({ -3, -3, 0, 0 }, posts())
			world.blobs.G = {}
			look(110)
			militarytm:Remove(list[1])
			look(120) -- one is still on it
			assert.same({ 1, 2 }, { #tactictm.LEAKS, radars })
			militarytm:Remove(list[2])
			look(130)
			assert.same({ 0, 2 }, { #tactictm.LEAKS, radars })
			assert.equal(1, #M.lines("leak event=end key=%-3 how=unseen .* units=2 .* left=0 dead=2 "))
		end)

		-- order 71: the prey dead
		it("killed at once when all the units marked of the prey are dead: no control, no radar", function()
			blob(7, 2, 2, 20)
			local i = cell(2, 2)
			for id = 11, 12 do
				world.enemies[#world.enemies + 1] = { id = id, INDEX = i, layer = "G", set = "los" }
				world.enemyUnits[id] = world.enemies[#world.enemies]
				world.units[id] = { dying = false }
			end
			look(100)
			assert.equal(2, tactictm.LEAKS[1].idCount)
			world.blobs.G = {}
			world.units[11] = nil
			world.units[12] = nil
			look(110)
			assert.same({ 0, 1 }, { #tactictm.LEAKS, #M.lines("leak event=end key=%-3 how=killed") })
			assert.same({ 0, 0 }, { #M.lines("leak event=radar"), #M.lines("why=lost") })
		end)

		-- order 54ter: the blob under another name
		it("follows the blob that takes the cell of its blob, if no leak has it", function()
			blob(7, 2, 2, 20)
			look()
			world.blobs.G = {}
			blob(8, 2, 2, 20) -- the same group, another name
			look(150)
			assert.same({ 1, 8, { -3, -3, 0, 0 } }, { #tactictm.LEAKS, tactictm.LEAKS[1].blobId, posts() })
			assert.equal(0, #M.lines("leak event=end"))
		end)

		it("lost when the blob on its cell has its own leak; gone when that cell is seen and empty", function()
			blob(7, 2, 2, 20)
			look()
			local OTHER = blob(9, 2, 2, 20) -- on the same cell, a leak of its own
			look(120)
			assert.same({ 2, tactictm.LEAKS[1] }, { #tactictm.LEAKS, tactictm.guardTarget })
			world.blobs.G = { OTHER }
			world.covered = { [cell(2, 2)] = true }
			tactictm.InPart = function() -- nobody of ours goes to the other: the group is still on the first
				return false
			end
			tactictm.guardWhy = "closer"
			look(150) -- an enemy there: it stays
			assert.equal(2, #tactictm.LEAKS)
			OTHER.POS.x = 640 -- gone from the cell
			look(160)
			assert.same({ 1, 9 }, { #tactictm.LEAKS, tactictm.LEAKS[1].blobId })
			assert.equal(1, #M.lines("leak event=end key=%-3 how=gone"))
		end)

		-- order 84 (pandaro): on a leak no FIGHT; who is past our line comes back
		it("goes by MOVE, never FIGHT; an interceptor past the line has its MOVE at every turn", function()
			blob(7, 2, 2, 20)
			look()
			local fights, moves = #M.ordersOf(SgoTeam.CMD.FIGHT), #M.ordersOf(SgoTeam.CMD.MOVE)
			M.moveTo(list, 400, 700, 1, 1) -- past the line
			list[1].lineX = nil
			militarytm:linePlace(list[1], 384, 384, 100)
			militarytm:linePlace(list[1], 384, 384, 110) -- the same place: past the line, the MOVE again
			M.moveTo(list, 400, 450, 1, 1) -- back, near its place: none
			militarytm:linePlace(list[1], 384, 384, 120)
			assert.same({ fights, moves + 2 }, { #M.ordersOf(SgoTeam.CMD.FIGHT), #M.ordersOf(SgoTeam.CMD.MOVE) })
		end)
	end)

	-- order 71 (pandaro): the scouts of the ground go to the leaks; 24 December: to see them, in no account
	describe("the scouts", function()
		local scout ---@type table

		local function moves() -- the MOVEs of the scout: how many, and x, z of the last one
			local count, x, z = 0, nil, nil
			for _, order in ipairs(M.ordersOf(SgoTeam.CMD.MOVE)) do
				if order.unit == scout.id then
					count, x, z = count + 1, order.params[1][1], order.params[1][3]
				end
			end
			return count, x, z
		end

		before_each(function()
			scout = M.unit("armflea", 400, 380)
			scout.armed = true
			world.DEFS[world.ids.armflea].metalCost = 60
		end)

		it("it goes to a group that shoots, its trip left, and is not of the group; then it scouts again", function()
			blob(7, 2, 2, 25)
			scout.TRIP.on, scout.TRIP.cell = true, 1
			look()
			assert.same({ tactictm.LEAKS[1], nil, false }, { scout.leak, scout.post, scout.TRIP.on })
			assert.same({ -3, -3, 0, 0 }, posts())
			assert.equal(1, #M.lines("leak event=go key=%-3 .* unit=" .. scout.id .. " def=armflea from=scout "))
			assert.same({ 2, 108 }, { tactictm.LEAKS[1].units, (militarytm:GuardForce()) })
			world.blobs.G = {}
			look(150)
			assert.equal(tactictm.LEAKS[1], scout.leak)
			world.covered = { [cell(2, 2)] = true }
			look(160)
			assert.is_false(scout.leak)
		end)

		it("alone on it, the group lost: the leak ends", function()
			militarytm.GUARDS = {}
			blob(7, 2, 2, 25, true) -- a dot
			look()
			assert.equal(tactictm.LEAKS[1], scout.leak)
			world.blobs.G = {}
			look(110)
			assert.same({ 0, false }, { #tactictm.LEAKS, scout.leak })
			assert.equal(1, #M.lines("leak event=end .* how=unseen .* units=0 .* left=0 "))
		end)

		it("one a leak, the first to arrive; only for a leak in our section, one that it reaches", function()
			local far = M.unit("armflea", 400, 100)
			blob(7, 2, 2, 25)
			look()
			look(110)
			assert.same({ tactictm:leakOf(7), false }, { scout.leak, far.leak })
			militarytm:removeScout(scout) -- dead: another one goes
			look(120)
			assert.equal(tactictm:leakOf(7), far.leak)
			local last = M.unit("armflea", 128, 128)
			tactictm.InPart = function(_, x)
				return x > 512
			end
			blob(9, 1, 1, 25) -- of an ally
			look(130)
			assert.is_false(last.leak)
			local reachable = world.ai.mapgm.Reachable
			world.ai.mapgm.Reachable = function()
				return false
			end
			blob(10, 3, 1, 25)
			look(140)
			assert.is_false(last.leak)
			world.ai.mapgm.Reachable = reachable
			look(150)
			assert.equal(tactictm:leakOf(10), last.leak)
		end)

		it("not a plane, a radar plane, one on the trip of a push, nor unarmed", function()
			for _, how in ipairs({ "radarPlane", "pushTrip" }) do
				scout[how] = true
				assert.is_false(militarytm:interceptScoutFree(scout) == true, how)
				scout[how] = false
			end
			scout.armed = false
			assert.is_false(militarytm:interceptScoutFree(scout) == true)
			scout.armed = true
			assert.is_true(militarytm:interceptScoutFree(scout))
			scout.UNIT = { mtype = "air" }
			assert.is_false(militarytm:interceptScoutFree(scout))
		end)

		it("it stands where it sees the group from, 450 from it, by MOVE; again once the group moved", function()
			world.units[scout.id].x, world.units[scout.id].z = 1000, 384
			local BLOB = blob(7, 2, 2, 100) -- 384, 384
			look()
			militarytm:turnScouts(100)
			assert.same({ 1, 384 + 450, 384 }, { moves() }) -- its sight, 600, less LINE_MOVE, 150
			BLOB.POS.x = 484
			look(110)
			militarytm:turnScouts(110)
			assert.equal(1, (moves()))
			world.units[scout.id].x = 834
			BLOB.POS.x = 550 -- it comes: the scout goes back in front of it
			look(120)
			militarytm:turnScouts(120)
			assert.same({ 2, 1000, 384 }, { moves() })
			world.blobs.G = {} -- lost: where it was last
			look(130)
			militarytm:turnScouts(130)
			assert.same({ 2, 1000, 384 }, { moves() })
		end)

		-- order 134, 3 (pandaro): in front of the group, in sight, out of its fire
		describe("in front of the group", function()
			local SIGHT, RANGE, SPEED = 600, 180, 132 -- of armflea, of armpw, of armflea in elmos a second
			local BLOB, LEAK ---@type table, table

			-- so many frames of the hunt and of the turn of the scouts: the group and the scout go on; the closest that the
			-- scout was to the enemy
			local function go(frames)
				local flea, enemy, closest = world.units[scout.id], world.units[900], math.huge
				for _ = 1, frames / 15 do
					world.frame = world.frame + 15
					for _, axis in ipairs({ "x", "z" }) do
						BLOB.POS[axis] = BLOB.POS[axis] + BLOB.VELOCITY[axis] / 2
						enemy[axis] = BLOB.POS[axis]
					end
					LEAK.blobX, LEAK.blobZ = BLOB.POS.x, BLOB.POS.z
					local _, x, z = moves()
					if x then
						local dx, dz = x - flea.x, z - flea.z
						local part = math.min(1, SPEED / 2 / math.max(1, math.sqrt(dx * dx + dz * dz)))
						flea.x, flea.z = flea.x + dx * part, flea.z + dz * part
					end
					militarytm:scoutAlarms(world.frame)
					if world.frame % 60 == 0 then
						militarytm:turnScouts(world.frame)
					end
					closest = math.min(closest, math.sqrt((flea.x - enemy.x) ^ 2 + (flea.z - enemy.z) ^ 2))
				end
				return closest
			end

			-- of the scout from the group: how far, and how much of it is where the group goes (1: all)
			local function place()
				local flea, VELOCITY = world.units[scout.id], BLOB.VELOCITY
				local dx, dz = flea.x - BLOB.POS.x, flea.z - BLOB.POS.z
				local far = math.sqrt(dx * dx + dz * dz)
				return far, (dx * VELOCITY.x + dz * VELOCITY.z) / far / math.sqrt(VELOCITY.x ^ 2 + VELOCITY.z ^ 2)
			end

			before_each(function()
				world.frame, world.sideX, world.sideZ = 0, 32, 32
				world.grid:Init()
				world.env.Game.mapSizeX, world.env.Game.mapSizeZ = 8192, 8192
				BLOB = M.newBlob(7, 3000, 3000, 54)
				world.blobs.G = { BLOB }
				SgoTeam.place(world, 900, "armpw", 1, 3000, 3000, SgoTeam.ENEMY_TEAM)
				local UNIT = setmetatable({ RANGE = { G = RANGE } }, { __index = world.DEFS[world.ids.armpw] })
				world.enemies[1] = { id = 900, set = "los", UNIT = UNIT }
				world.enemyUnits[900] = world.enemies[1]
				LEAK = { key = -3, blobId = 7, blobX = 3000, blobZ = 3000, IDS = { 900 }, idCount = 1, inside = false }
				scout.leak, scout.TRIP.on = LEAK, false
				world.units[scout.id].x, world.units[scout.id].z = 3000, 3500 -- at its side
			end)

			it(
				"that goes on: in front, in sight, out of its range; its road changed or back, in front again",
				function()
					for _, WAY in ipairs({ { 60, 0 }, { 0, 60 }, { 0, -60 } }) do
						BLOB.VELOCITY.x, BLOB.VELOCITY.z = WAY[1], WAY[2]
						assert.is_true(go(900) > RANGE)
						for _ = 1, 10 do
							assert.is_true(go(60) > RANGE)
							local far, front = place()
							assert.is_true(far <= SIGHT and front > 0.9, far .. " " .. front)
						end
					end
				end
			)

			it("where it would see it from is in its fire: farther, out of it", function()
				world.enemies[1].UNIT = setmetatable({ RANGE = { G = 700 } }, { __index = world.DEFS[world.ids.armpw] })
				world.units[scout.id].x, world.units[scout.id].z = 4000, 3000
				BLOB.VELOCITY.x = 60
				militarytm:turnScouts(60)
				assert.same({ 1, 3000 + 900, 3000 }, { moves() })
			end)

			it("one that chases it: it flees, on a leak, and goes back in front", function()
				BLOB.VELOCITY.z = 110
				assert.is_true(go(900) > RANGE)
				assert.is_true(#M.lines(" flight event=start scout=%d+ def=armflea enemy=900 .* leak=1$") > 0)
				assert.is_true(#M.lines(" flight event=end scout=%d+ enemy=900 how=away .* leak=1$") > 0)
				assert.same({ {}, nil, LEAK }, { militarytm.DANGERS, scout.targetCell, scout.leak })
				assert.is_true(select(2, place()) > 0.9)
			end)

			it("some of its units only: where the closest of them goes, not the blob", function()
				LEAK.inside = true
				BLOB.VELOCITY.x = 60
				world.units[900].vz = -2
				world.units[scout.id].x, world.units[scout.id].z = 3000, 2500
				militarytm:turnScouts(60)
				assert.same({ 1, 3000, 3000 - 450 - 60 * 57 / 30 }, { moves() }) -- and its road of a turn
			end)
		end)

		it("it stops out of the range of a tower; the dot of a building fires as far as a light one", function()
			world.units[scout.id].x, world.units[scout.id].z = 1000, 128
			blob(7, 1, 1, 100) -- 128, 128: it would stand at 578
			world.threat[cell(3, 1)] = 85 -- from 512 to 768: a tower known
			look()
			militarytm:turnScouts(100)
			local count, x, z = moves()
			assert.same({ 1, 128 }, { count, z })
			assert.is_true(x >= 768 and x < 768 + 128, x)

			world.threat[cell(3, 1)] = nil
			world.ai.enemyam.UNKNOWN_STATIC[1] = { x = 500, z = 128 } -- 500 + 430
			scout.lineX = nil
			militarytm:turnScouts(110)
			count, x = moves()
			assert.equal(2, count)
			assert.is_true(x > 930 and x <= 1000, x)
		end)

		it("under a tower already: it goes out, on its way or else toward the base", function()
			world.threat[cell(4, 1)] = 85 -- it starts there: from 768 to 1024
			assert.same({ 578, 128 }, { militarytm:outOfTowers(scout.UNIT, 1000, 128, 578, 128) })
			world.threat[cell(3, 1)] = 85
			local x, z = militarytm:outOfTowers(scout.UNIT, 1000, 128, 578, 128)
			assert.same({ militarytm:clearOfTowers(1000, 128) }, { x, z })
			assert.equal(0, world.ai.enemyam:TowersAt(x, z))
		end)

		it("the army back: the scout goes all the same", function()
			blob(7, 2, 2, 25)
			SgoTeam.armyIs(tactictm, "back")
			look()
			assert.same({ tactictm.LEAKS[1], { -3, -3, 0, 0 } }, { scout.leak, posts() })
		end)

		it("a scout on a leak does not scout: no pick, no danger", function()
			blob(7, 2, 2, 25)
			look()
			scout.targetCell = nil
			militarytm:turnScouts(200)
			assert.is_nil(scout.targetCell)
			scout.alarm = "hit" -- come before the leak
			militarytm:Hunt()
			assert.is_nil(scout.targetCell)
			militarytm:scoutDanger(scout, "hit")
			militarytm:Hunt()
			assert.is_nil(scout.targetCell)
		end)
	end)

	-- order 66 (pandaro): «if you cannot beat it, control it»
	describe("the control", function()
		local BLOB ---@type table

		-- our building closest to the blob (384, 384) at (384, 300), a tower; nearer, one not finished
		before_each(function()
			SgoTeam.place(world, M.newID(), "armmex", 1, 200, 100)
			SgoTeam.place(world, M.newID(), "armmex", 1, 900, 100)
			SgoTeam.place(world, M.newID(), "armllt", 1, 384, 300)
			local id = M.newID()
			SgoTeam.place(world, id, "armmex", 1, 384, 500)
			world.units[id].beingBuilt = true
			join(3)
			join(4)
			BLOB = blob(7, 2, 2, 127)
			look(100)
		end)

		it("weak: the post is the blob all the same, and nobody is called on an arc", function()
			local LEAK = tactictm.LEAKS[1]
			assert.equal("attack", LEAK.control)
			assert.equal(1, #M.lines("leak event=post key=%-3 x=384 z=300 why=attack postx=384 postz=384"))
			assert.same({ 384, 384 }, { militarytm.POST_X[-3], militarytm.POST_Z[-3] })
			assert.equal(BLOB, tactictm:LeakPrey(-3))
			M.turn()
			local LINE = militarytm.LINES[-3]
			assert.same({ 4, false }, { LINE.count, LINE.fighting })
			for _, behaviour in ipairs(list) do
				assert.is_nil(behaviour.called)
				assert.same({ 384, 384 }, { behaviour.lineX, behaviour.lineZ })
			end
		end)

		it("the building is looked for only with the blob lost, or for the line of the black box", function()
			local asked, leakPoint = 0, tactictm.leakPoint
			tactictm.leakPoint = function(self, x, z)
				asked = asked + 1
				return leakPoint(self, x, z)
			end
			look(110) -- the post did not move: no line
			assert.equal(0, asked)
			world.env.DebugGM.BLACKBOX = false
			BLOB.POS.x = 900
			look(120)
			assert.same({ 0, 900 }, { asked, tactictm.LEAKS[1].controlX })
			world.blobs.G = {}
			look(130)
			assert.same({ 1, "lost" }, { asked, tactictm.LEAKS[1].control })
		end)

		it("the building of an ally too; none: nil", function()
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM, 5 }
			SgoTeam.place(world, M.newID(), "armmex", 1, 384, 350, 5)
			assert.same({ 384, 350 }, { tactictm:leakPoint(384, 384) })
			world.ai.alliesam.TEAMS = {}
			assert.same({}, { tactictm:leakPoint(384, 384) })
		end)

		it("the blob lost: the units of its line stand in a row at the building, LINE_SPACING apart, 60", function()
			world.blobs.G = {}
			militarytm:lookPosts(110)
			local LINE = { anchor = -3, count = 2, force = 100, MEMBERS = { list[1], list[2] }, x = 400, z = 400 }
			LINE.range, LINE.reach = 100, 0
			militarytm.LINES[-3] = LINE
			militarytm:linePlaces(LINE, 110)
			local distance = math.sqrt((list[1].lineX - list[2].lineX) ^ 2 + (list[1].lineZ - list[2].lineZ) ^ 2)
			assert.near(60, distance, 1e-6)
			assert.near(384, (list[1].lineX + list[2].lineX) / 2, 1e-6)
			assert.near(300, (list[1].lineZ + list[2].lineZ) / 2, 1e-6)
		end)

		it("order 70: a unit on the leak dies: a line leakdead, with the metal of the line and the one near", function()
			world.DEFS[world.ids.armpw].metalCost = 64 -- 256
			look(160)
			local LINE = { anchor = -3, count = 4, force = 256, range = 100, reach = 0, MEMBERS = list }
			militarytm.LINES[-3] = LINE
			-- 1.5 times: 150 elmos; the units are 100 apart in x (400, 500, 600, 700)
			list[1].hitBy = "corak"
			militarytm:InterceptorDead(list[1])
			local text = "leakdead key=%-3 def=armpw cost=64 by=corak x=%d+ z=%d+ metal=%d+ here=64$"
			assert.equal(1, #M.lines(text)) -- only the one at 500 is within 150 of 400
			list[2].post = nil -- not on the leak: nothing
			militarytm:InterceptorDead(list[2])
			assert.equal(1, #M.lines("leakdead"))
		end)

		-- order 84 (pandaro): in a cone of shadow, the point of the base closest to the last sight
		it("the blob lost: at our building closest to where it was, armed or not; gone when seen and empty", function()
			world.blobs.G = {}
			militarytm:lookPosts(130)
			assert.is_nil(tactictm:LeakPrey(-3)) -- its line fights what comes
			assert.same({ 384, 300 }, { militarytm.POST_X[-3], militarytm.POST_Z[-3] }) -- the tower
			assert.equal(1, #M.lines("leak event=post key=%-3 x=384 z=300 why=lost"))
			militarytm:lookPosts(430)
			assert.equal(1, #tactictm.LEAKS)
			world.covered = { [cell(2, 2)] = true }
			militarytm:lookPosts(500)
			assert.equal(0, #tactictm.LEAKS)
			assert.equal(1, #M.lines("leak event=end key=%-3 how=gone .* frames=400 "))
		end)

		describe("the radar (order 68)", function()
			local CALLS, NEAR, builder, covered ---@type number[], number[], table?, boolean
			before_each(function()
				CALLS, NEAR, builder, covered = {}, {}, { id = 20 }, false
				world.ai.builderstm.LeakRadar = function(_, x, z, nearX, nearZ)
					CALLS[#CALLS + 1] = x
					CALLS[#CALLS + 1] = z
					NEAR[1], NEAR[2] = nearX, nearZ
					return builder, covered
				end
			end)

			-- order 84: the last sight, near our building of the post; at every turn while lost
			it("the blob lost, where it was not covered: a radar that reaches it, asked at every turn", function()
				world.blobs.G = {}
				militarytm:lookPosts(130)
				assert.same({ { 384, 384 }, { 384, 300 } }, { CALLS, NEAR })
				assert.equal(1, #M.lines("leak event=radar key=%-3 x=384 z=384 cell=%d+ unit=20"))
				builder = nil -- the builder dead: asked again
				militarytm:lookPosts(160)
				assert.equal(4, #CALLS)
			end)

			it("the blob there: none", function()
				assert.same({}, CALLS)
			end)

			it("covered: no line", function()
				covered, builder = true, nil
				world.blobs.G = {}
				militarytm:lookPosts(130)
				assert.equal(2, #CALLS)
				assert.equal(0, #M.lines("leak event=radar"))
			end)

			it("no builder free: unit=none", function()
				builder = nil
				world.blobs.G = {}
				militarytm:lookPosts(130)
				assert.equal(1, #M.lines("leak event=radar key=%-3 .* unit=none"))
			end)
		end)

		it("the blob back before: the leak goes on", function()
			world.blobs.G = {}
			militarytm:lookPosts(130)
			blob(8, 2, 2, 127) -- the same group, another name, on its cell
			militarytm:lookPosts(160)
			assert.same({ 1, 8 }, { #tactictm.LEAKS, tactictm.LEAKS[1].blobId })
			assert.equal(2, #M.lines("leak event=post key=%-3 .* why=attack")) -- at the start, and back
			assert.equal(0, #M.lines("leak event=end"))
			assert.is_table(BLOB)
		end)
	end)

	describe("the hunt (order 107)", function()
		local BLOB ---@type table

		before_each(function()
			SgoTeam.place(world, M.newID(), "armllt", 1, 200, 200)
			for n in ipairs(list) do -- at x 850, 900, 950, 1000: out of their sight (429) of the group
				M.moveTo(list, 800 + 50 * n, 128, n, n)
			end
			world.DEFS[world.ids.armpw].speed = 100
			BLOB = blob(7, 1, 1, 20) -- a scout at (128, 128): the group goes, the units 1 and 2
		end)

		-- a turn of the army, or with hunt the one of the hunt: where the MOVE each unit of the list had in it goes,
		-- false with none
		local function turn(hunt)
			local before, MOVES = #world.orders, {}
			if hunt then
				world.frame = world.frame + 15
				militarytm:Hunt()
			else
				M.turn(57)
			end
			for k, behaviour in ipairs(list) do
				MOVES[k] = false
				for n = before + 1, #world.orders do
					local order = world.orders[n]
					if order.unit == behaviour.id and order.commands[1] == SgoTeam.CMD.MOVE then
						MOVES[k] = { order.params[1][1], order.params[1][3] }
					end
				end
			end
			return MOVES
		end

		local function near(x, z, MOVE)
			assert.is_table(MOVE)
			assert.near(x, MOVE[1], 1e-6)
			assert.near(z, MOVE[2], 1e-6)
		end

		-- a unit of the blob in the los, or in the set, at vx, vz elmos a second
		local function enemy(x, z, vx, vz, set)
			local id = M.newID()
			SgoTeam.place(world, id, "armpw", 1, x, z, SgoTeam.ENEMY_TEAM)
			world.units[id].vx, world.units[id].vz = vx / 30, vz / 30
			local ENEMY = { id = id, x = x, z = z, layer = "G", set = set or "los", INDEX = cell(1, 1) }
			ENEMY.UNIT = world.ai.armygm.UNITS.armpw
			world.enemies[#world.enemies + 1], world.enemyUnits[id] = ENEMY, ENEMY
			return world.units[id]
		end

		it("the middle of the group, none of it seen: each to where it meets it, again at every turn", function()
			BLOB.VELOCITY.x = 50 -- toward them
			local MOVES = turn()
			assert.same({ -3, -3, 0, 0 }, posts())
			near(128 + 722 / 3, 128, MOVES[1]) -- 722 apart, 150 a second closer
			near(128 + 772 / 3, 128, MOVES[2])
			local MEET = "leak event=meet key=%-3 blob=7 unit="
				.. list[1].id
				.. " enemy=0 speed=50 bx=128 bz=128 meetx=368 meetz=128 secs=4.8"
			assert.equal(1, #M.lines(MEET .. " x=368 z=128$"))
			assert.equal(2, #M.lines("event=meet"))
			MOVES = turn()
			near(128 + 722 / 3, 128, MOVES[1]) -- the same place: the order again (order 115)
			near(128 + 772 / 3, 128, MOVES[2])
			assert.equal(4, #M.lines("event=meet"))
			BLOB.VELOCITY.x = -200 -- it runs away, faster: where it is now
			MOVES = turn()
			near(128, 128, MOVES[1])
			near(128, 128, MOVES[2])
			assert.equal(2, #M.lines("event=meet .* meetx=128 meetz=128 secs=never"))
		end)

		-- order 129 (G2-10): the line of the group fights only with its leak lost
		it(
			"a fight open when the prey is there is over; what it kills on the hunt is counted, without a fight",
			function()
				M.moveTo(list, 300, 128, 1, 2)
				turn()
				local LINE = militarytm.LINES[-3]
				assert.is_false(LINE.fighting)
				LINE.fighting, LINE.fightFrame, LINE.units, LINE.killed, LINE.lost = true, world.frame, 2, 0, 0
				turn()
				assert.is_false(LINE.fighting)
				assert.equal(1, #M.lines(" linefight post=%-3 .* how=hunt "))
				militarytm:LineKill({ metalCost = 120 }, 300, 128)
				assert.same({ 0, 120 }, { LINE.killed, LINE.killedAll })
				assert.equal(120, (militarytm:GuardFree()))
			end
		)

		it("in contact too, on the target, no arc; the contact lost, on with it at every turn", function()
			world.DEFS[world.ids.armpw].maxRange = 600
			M.moveTo(list, 300, 128, 1, 1)
			M.moveTo(list, 330, 200, 2, 2)
			local MOVES = turn()
			assert.is_false(militarytm.LINES[-3].fighting)
			near(128, 128, MOVES[1])
			near(128, 128, MOVES[2])
			for n = 1, 2 do
				M.moveTo(list, 1900, 128, n, n)
			end
			BLOB.VELOCITY.x = 50
			MOVES = turn()
			assert.is_table(MOVES[1])
			assert.is_true(MOVES[1][1] > 600)
		end)

		it("never beyond the line, nor under the fire of an enemy tower", function()
			BLOB.VELOCITY.z = 80
			tactictm.Beyond = function(_, _, z)
				return z > 300
			end
			tactictm.Ahead = function(_, _, z)
				return z - 300
			end
			tactictm.wayX, tactictm.wayZ = 0, 1
			local MOVES = turn()
			near(128, 300, MOVES[1])
			world.ai.enemyam.TowersAt = function(_, x)
				return x < 300 and 1 or 0
			end
			MOVES = turn()
			assert.is_table(MOVES[1])
			assert.is_true(MOVES[1][1] >= 300 and MOVES[1][2] <= 300) -- toward the middle of the base, (300, 300)
		end)

		-- order 115 (pandaro): the enemy closest to the raider, as fast as it goes now, not the middle of the group
		it("one runs, the others stand: the closest to each, ahead of the one that runs", function()
			local id = nil ---@type integer?
			for n = 1, 5 do
				enemy(20 * n, 128, 0, 0)
			end
			enemy(250, 128, 50, 0) -- toward them, the closest to the units 1 and 2
			id = M.nextID
			local MOVES = turn()
			near(250 + 600 / 3, 128, MOVES[1]) -- 600 apart, 150 a second closer
			near(250 + 650 / 3, 128, MOVES[2])
			local MEET = "event=meet .* unit=" .. list[1].id .. " enemy=" .. id .. " speed=50 bx=250 bz=128 "
			assert.equal(1, #M.lines(MEET .. "meetx=450 meetz=128 secs=4.0 x=450 z=128$"))
			M.moveTo(list, 10, 128, 2, 2) -- the unit 2 behind them: the closest to it stands
			MOVES = turn(true)
			near(450, 128, MOVES[1])
			near(20, 128, MOVES[2])
		end)

		it(
			"one alone: it comes, crosses, goes away, stops and starts again; ahead of it, where it is if it stops",
			function()
				local ENEMY = enemy(250, 128, 100, 0)
				near(550, 128, turn()[1]) -- as fast as us: half way of 600
				ENEMY.vx, ENEMY.vz = 0, 60 / 30
				near(250, 128 + 60 * 7.5, turn(true)[1]) -- 7.5 s: 600 across and 450 along
				ENEMY.vx, ENEMY.vz = -20 / 30, 0
				near(250 - 20 * 7.5, 128, turn(true)[1]) -- 80 a second closer
				ENEMY.vx = 0
				near(250, 128, turn(true)[1])
				near(250, 128, turn(true)[1]) -- still there: the order again
				ENEMY.x, ENEMY.vx = 300, 10 / 30
				near(300 + 550 / 11, 128, turn(true)[1])
			end
		)

		it("the turn of the hunt: no line of the black box, nobody not on it, nothing without a leak", function()
			enemy(250, 128, 50, 0)
			assert.same({ false, false, false, false }, turn(true)) -- not gone yet
			turn()
			local lines = #M.lines("event=meet")
			list[2].post = nil
			local MOVES = turn(true)
			assert.is_table(MOVES[1])
			assert.same({ false, false, false }, { MOVES[2], MOVES[3], MOVES[4] })
			assert.equal(lines, #M.lines("event=meet"))
		end)

		it("out of the los and the radar, or dead: not followed", function()
			local GONE = enemy(700, 128, 50, 0, "hit")
			enemy(250, 128, 50, 0, "ghost")
			near(450, 128, turn()[1])
			GONE.x = 750
			world.enemyUnits[M.nextID] = nil -- the ghost lost: the middle of the group
			near(128, 128, turn(true)[1])
		end)

		it("the group lost: at the building, as before", function()
			turn()
			world.blobs.G = {}
			assert.same({ false, false, false, false }, turn(true)) -- no hunt without it
			local MOVES = turn()
			assert.equal("lost", tactictm.LEAKS[1].control)
			assert.near(200, (MOVES[1][1] + MOVES[2][1]) / 2, 1e-6)
			assert.near(200, (MOVES[1][2] + MOVES[2][2]) / 2, 1e-6)
		end)
	end)

	describe("the black box (raid defence, D1)", function()
		it("who goes: the group, why and in how many seconds, then each unit; once, and who comes later", function()
			world.DEFS[world.ids.armpw].speed = 50
			blob(7, 3, 2, 50) -- 640, 384
			M.moveTo(list, 640, 484, 1, 1) -- at 100
			M.moveTo(list, 640, 684, 2, 2) -- at 300
			look()
			look(110)
			local HUNT = "leak event=hunt key=%-3 blob=7 why=mine units=2 metal=108 secs=2.0 frames=0$"
			assert.equal(1, #M.lines(HUNT))
			local GO = "event=go key=%%-3 blob=7 unit=%d def=armpw from=mine secs=%.1f$"
			assert.equal(1, #M.lines(GO:format(list[1].id, 2)))
			assert.equal(1, #M.lines(GO:format(list[2].id, 6)))
			assert.equal(2, #M.lines("event=go"))
			join(3)
			look(120)
			assert.same({ 3, 1, 3 }, { #M.lines("event=go"), #M.lines("event=hunt"), tactictm.LEAKS[1].units })
		end)

		it("closer to our base than to the line: once, and in the end", function()
			local near = false
			tactictm.nearBase = function(_, team)
				assert.equal(SgoTeam.TEAM, team)
				return near
			end
			local BLOB = blob(7, 2, 2, 20)
			look()
			near = true
			look(160)
			look(170)
			assert.equal(1, #M.lines("leak event=inbase key=%-3 blob=7 x=384 z=384 frames=60$"))
			BLOB.POS.z = 700
			look(200)
			assert.equal(1, #M.lines("event=end .* inbase=yes "))
		end)

		it("what it destroyed: what its units hit last, since they are of the leak", function()
			local BLOB = blob(7, 2, 2, 20)
			world.enemies[1] = { id = 11, INDEX = cell(2, 2), layer = "G", set = "los" }
			local DONE = { 1, 50 }
			world.ai.damageam = {
				Destroyed = function(_, id)
					if id == 11 then
						return DONE[1], DONE[2]
					end
					return 0, 0
				end,
			}
			look()
			DONE = { 3, 250 }
			look(110)
			BLOB.POS.z = 700
			look(200)
			assert.equal(1, #M.lines("event=end .* destroyed=2 dmetal=200$"))
		end)

		it("the control: where the blob is; again once the post moved, not for a small step", function()
			local BLOB = blob(7, 2, 2, 20)
			look()
			assert.equal(1, #M.lines("leak event=post .* postx=384 postz=384 bx=384 bz=384$"))
			BLOB.POS.x = 484 -- under LINE_MOVE
			look(110)
			assert.equal(1, #M.lines("leak event=post"))
			BLOB.POS.x = 584 -- 200 from the one written
			look(120)
			look(130)
			assert.equal(2, #M.lines("leak event=post"))
			assert.equal(1, #M.lines("leak event=post .* postx=584 postz=384 bx=584 bz=384$"))
		end)

		it(
			"the end: the blob, who is left, the dead, if it was hitting ours; a death before the line is there",
			function()
				local BLOB = blob(7, 2, 2, 20)
				look()
				militarytm:Remove(list[2]) -- no line of the leak yet
				assert.equal(1, #M.lines("leakdead key=%-3 .* metal=0 here=0$"))
				militarytm.LINES[-3] = {
					anchor = -3,
					count = 1,
					killedAll = 0,
					force = 54,
					range = 100,
					reach = 0,
					lostAll = 0,
					MEMBERS = { list[1] },
					x = 384,
					z = 384,
				}
				BLOB.hitsOurs = true
				tactictm.Line = function()
					return {}, {}, 0
				end
				look(130)
				assert.equal(
					1,
					#M.lines(
						"leak event=end .* how=noline .* blob=7 left=1 dead=1 hits=yes inbase=yes destroyed=0 dmetal=0$"
					)
				)
				militarytm:InterceptorDead(list[1]) -- its leak is over: nothing
				assert.equal(1, #M.lines("leakdead"))
			end
		)

		it("off: nothing written", function()
			world.env.DebugGM.BLACKBOX = false
			local before = #world.echoes
			blob(7, 3, 2, 50)
			look()
			assert.same({ -3, 0 }, { tactictm.guardTarget.key, tactictm.LEAKS[1].units }) -- on it, no unit counted
			world.blobs.G = {}
			look()
			world.covered = { [cell(3, 2)] = true }
			look()
			assert.same({ 0, before }, { #tactictm.LEAKS, #world.echoes })
		end)
	end)
end)
