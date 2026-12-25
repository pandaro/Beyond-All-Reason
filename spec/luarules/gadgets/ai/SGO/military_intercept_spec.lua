---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- military_intercept.lua (order 54, 71): a post of the lines for every enemy group past the line. A map of 4 x 3 cells; the
-- enemy toward +z, our side of the line z under 512 (rows 1 and 2): a blob in row 3 has not passed it
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO military_intercept", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm, buildingstm ---@type table, table, table, table
	local list ---@type table[] four armpw of the squad that forms, at the front post, at x 400, 500, 600, 700 and z 500
	local inBase ---@type boolean the blob is in our base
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

	local function look(frame)
		tactictm:leakLook(frame or 100)
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm, tactictm = M.world, M.militarytm, M.world.ai.tactictm
		buildingstm = world.ai.buildingstm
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
		world.ai.enemyam.ClosestBase = function(_, x, z)
			return 896, 2000, (x - 896) ^ 2 + (z - 2000) ^ 2
		end
		inBase, part = false, 0.5
		world.ai.controlam.Advance = function()
			return part
		end
		world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
		militarytm.Estimate = function(_, SQUAD, _, _, BLOB) -- the metal of the interceptors over the one of the blob
			return SQUAD.force / BLOB.metal
		end
		world.ai.builderstm.InBase = function()
			return inBase
		end
		world.env.DebugGM.BLACKBOX = true
		militarytm:lookPosts(0) -- the front post, then every unit at it
		M.nextTurn()
		militarytm:postSquad(M.squadOf(list[1]))
		for n in ipairs(list) do -- out of the lab: never at their place yet
			M.moveTo(list, 300 + 100 * n, 500, n, n)
		end
	end)

	local function inLine(...) -- the units n... were at their place
		for _, n in ipairs({ ... }) do
			list[n].inLine = true
		end
	end

	local function backToFront() -- the next turn of the squad: its units with no post go to the front
		M.nextTurn()
		militarytm:postSquad(M.squadOf(list[1]))
	end

	describe("the target", function()
		it("a scout alone past the line: two go at it", function()
			blob(7, 2, 2, 20) -- a scout: 20 metal
			look()
			local LEAK = tactictm.LEAKS[1]
			local x, z = centre(2, 2)
			assert.same({ -3, 7, true, x, z }, { LEAK.key, LEAK.blobId, LEAK.passed, LEAK.blobX, LEAK.blobZ })
			assert.same({ -3, -3, 0, 0 }, posts()) -- 54 over 20 is enough, but twice its units: two, the closest (order 84)
			local START = "leak event=start key=%-3 x=384 z=384 enemies=1 metal=20 seen=yes passed=yes force=108"
			assert.equal(1, #M.lines(START))
			assert.equal(1, #M.lines("leak event=post key=%-3 x=384 z=384 why=attack r=1.00 need=2.00")) -- no building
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
					"leak event=post key=%-3 .* why=lost r=0.00 .* ids=4 alive=3 los=1 radar=1 ghost=1 inblob=1 other=9 out=0"
				)
			)
		end)

		it("none before the line; past it in another lane, yes (order 84)", function()
			blob(7, 2, 3, 20) -- not past the line: the line of the army does for it (order 71)
			look()
			assert.equal(0, #tactictm.LEAKS)
			tactictm.InLane = function(_, x)
				return x > 512 -- the blob at 384: not our lane
			end
			blob(8, 2, 2, 20)
			look()
			assert.same({ 1, { -3, -3, 0, 0 } }, { #tactictm.LEAKS, posts() })
		end)

		local function shooter(X, Z, range) -- an armed enemy in sight at the centre of the cell
			local x, z = centre(X, Z)
			world.enemies[#world.enemies + 1] = { x = x, z = z, UNIT = { metalCost = 20, RANGE = { G = range } } }
		end

		-- order 87 (pandaro): the commander that flees calls the army on the blob closest to it, past the line or not
		it("called: the blob closest to the commander not past the line; home when the flight is over", function()
			local x, z = centre(2, 3)
			blob(6, 4, 3, 20)
			blob(7, 2, 3, 20)
			shooter(4, 3, 600)
			shooter(2, 3, 300)
			look()
			assert.equal(0, #tactictm.LEAKS)
			assert.is_true(tactictm:ArmyCall(10, x, z - 100))
			look(110)
			local LEAK = tactictm.LEAKS[1]
			assert.same({ 1, 7, x, z }, { #tactictm.LEAKS, LEAK.blobId, LEAK.blobX, LEAK.blobZ })
			assert.equal(2, LEAK.units)
			assert.equal(1, #M.lines("leak event=start .* passed=call"))
			look(120)
			assert.equal(1, #tactictm.LEAKS)
			world.blobs.G[2] = M.newBlob(9, x, z, 20) -- the same group under another name: the call follows it
			look(130)
			assert.same({ 1, 9 }, { #tactictm.LEAKS, tactictm.LEAKS[1].blobId })
			tactictm:ArmyCall(10)
			look(140)
			assert.equal(0, #tactictm.LEAKS)
			assert.equal(1, #M.lines("leak event=end .* how=home"))
			world.blobs.G = {}
			assert.is_false(tactictm:ArmyCall(10, x, z)) -- no blob
		end)

		it("called: only on a blob that may fire at the commander, not on a closer one (order 95)", function()
			local x, z = centre(2, 3)
			blob(6, 4, 3, 20)
			blob(7, 2, 3, 0) -- unarmed
			shooter(4, 3, 300) -- at 512: out of range
			assert.is_false(tactictm:ArmyCall(10, x, z))
			look()
			assert.equal(0, #tactictm.LEAKS)
			shooter(4, 3, 600)
			assert.is_true(tactictm:ArmyCall(10, x, z))
			look(110)
			assert.same({ 1, 6 }, { #tactictm.LEAKS, tactictm.LEAKS[1].blobId })
		end)

		it("on the radar only: seen=radar", function()
			blob(7, 2, 2, 20, true)
			look()
			assert.equal(1, #M.lines("leak event=start key=%-3 .* seen=radar passed=yes"))
		end)

		it("past the line: the interceptors go onto it, the slow units too, from the line and from the lab", function()
			blob(7, 3, 2, 20) -- 640, 384: past the line
			world.DEFS[world.ids.armpw].speed = 1
			inLine(1, 2, 3)
			look()
			local LEAK = tactictm.LEAKS[1]
			assert.same({ true, 640, 384 }, { LEAK.passed, LEAK.blobX, LEAK.blobZ })
			assert.same({ 0, 0, -3, -3 }, posts())
			assert.equal(1, #M.lines("event=start key=%-3 x=640 z=384 .* passed=yes force=108"))
		end)
	end)

	describe("who goes", function()
		it("the first to arrive first, in line or out of the lab; no more once twice the metal of the blob", function()
			blob(7, 3, 2, 50) -- past the line, at 640, 384
			M.moveTo(list, 900, 100, 1, 1)
			M.moveTo(list, 640, 100, 2, 2) -- the closest
			M.moveTo(list, 900, 700, 3, 3) -- out of the lab, the farthest
			M.moveTo(list, 100, 700, 4, 4)
			inLine(1, 2, 4)
			look()
			assert.same({ -3, -3, 0, 0 }, posts()) -- 54, then 108: 100 or more
			assert.equal(1, #M.lines("event=start .* force=108"))
			assert.is_nil(list[2].lineX)
		end)

		-- order 65 (pandaro): twice the metal of the blob
		it("a blob of 127: interceptors until their metal is 254 or more", function()
			world.DEFS[world.ids.armpw].metalCost = 64 -- 192 with three, 256 with four
			blob(7, 2, 2, 127)
			look()
			assert.same({ -3, -3, -3, -3 }, posts())
			assert.equal(1, #M.lines("leak event=start .* metal=127 .* force=256"))
		end)

		-- order 84 (pandaro): twice the metal and twice the units
		it("a blob of 1 unit of 21: one interceptor of 130 is not enough, two of 54 are", function()
			local BLOB = blob(7, 2, 2, 21)
			local INTERCEPTORS = militarytm.INTERCEPTORS
			INTERCEPTORS.MEMBERS, INTERCEPTORS.force = {}, 0
			assert.is_false(militarytm:interceptAdd(BLOB, { UNIT = { metalCost = 130 } }))
			INTERCEPTORS.MEMBERS, INTERCEPTORS.force = {}, 0
			militarytm:interceptAdd(BLOB, { UNIT = { metalCost = 54 } })
			assert.is_true(militarytm:interceptAdd(BLOB, { UNIT = { metalCost = 54 } }))
		end)

		-- order 84: the interceptors of the teams of the alliance on a blob add up
		-- order 95: who does not shoot is no stake
		it("a blob of 1000 with 960 unarmed: two of 54 for the 40; all unarmed, no gap for the labs", function()
			local BLOB = blob(7, 2, 2, 1000)
			BLOB.KNOWN.armed, BLOB.KNOWN.unarmed = 40, 960
			look()
			assert.same({ -3, -3, 0, 0 }, posts())
			assert.equal(1, #M.lines("leak event=start .* metal=1000 .* force=108 stake=40"))
			assert.equal(1, (tactictm:leakRatio(BLOB)))
			assert.same({ 7, 4 * 40 - 108, -3 }, { tactictm:LeakGap() })
			tactictm:leakLacks()
			assert.is_nil(tactictm.LEAK_LACK[7])
			BLOB.KNOWN.armed, BLOB.KNOWN.unarmed = 0, 1000
			assert.same({ nil, 0, 0 }, { tactictm:LeakGap() })
			assert.equal(1, (tactictm:leakRatio(BLOB))) -- by the number
		end)

		it("two teams on the same blob: the sum is enough, and the second team adds none", function()
			world.ai.signalsam:SetInterceptors(5, 7, 108, 2) -- another team: 108 and two units for a blob of 20 and one unit
			blob(7, 2, 2, 20)
			look()
			assert.same({ 1, { 0, 0, 0, 0 } }, { #tactictm.LEAKS, posts() })
			world.ai.signalsam:SetInterceptors(5, 7, 54, 1) -- one of its own: one of ours
			look(110)
			assert.same({ -3, 0, 0, 0 }, posts())
			assert.same({ 108, 2, 0 }, { world.ai.signalsam:Interceptors(7) })
		end)

		it("a heavy slow one and a fast one of the line as far: the fast one first", function()
			world.ai.signalsam:SetInterceptors(5, 7, 100, 1) -- one more is enough
			world.DEFS[world.ids.armpw].speed = 60
			list[2].UNIT = setmetatable({ speed = 30 }, { __index = list[2].UNIT }) -- heavy, slow
			inLine(1, 2, 3, 4)
			blob(7, 3, 2, 20) -- 640, 384
			M.moveTo(list, 100, 900, 1, 1)
			M.moveTo(list, 540, 600, 2, 2)
			M.moveTo(list, 740, 600, 3, 3)
			M.moveTo(list, 1000, 900, 4, 4)
			look()
			assert.same({ 0, 0, -3, 0 }, posts())
		end)

		-- order 66 (pandaro): under the metal they go to the control point, out of the base too
		it("out of the base, 200 of all the units for a blob of 127: all go, in control", function()
			world.DEFS[world.ids.armpw].metalCost = 50
			blob(7, 2, 2, 127)
			look()
			assert.same({ 1, { -3, -3, -3, -3 } }, { #tactictm.LEAKS, posts() })
			assert.equal(1, #M.lines("leak event=post key=%-3 .* why=stand"))
		end)

		it("in the base, 200 of all the units for a blob of 127: all go", function()
			world.DEFS[world.ids.armpw].metalCost = 50
			inBase = true
			blob(7, 2, 2, 127)
			look()
			assert.same({ -3, -3, -3, -3 }, posts())
			assert.equal(1, #M.lines("leak event=start .* force=200"))
		end)

		it("a unit out of the lab under the metal joins it; with the metal, none more", function()
			list[4].wounded = true -- not there yet
			local BLOB = blob(7, 2, 2, 127)
			look()
			assert.same({ -3, -3, -3, 0 }, posts())
			list[4].wounded = false -- out of the lab, still under the metal (216)
			look(110)
			assert.same({ 4, { -3, -3, -3, -3 } }, { tactictm.LEAKS[1].units, posts() })
			list[4].post = 0
			BLOB.metal = 80 -- 162 of the three: with the metal
			look(120)
			assert.same({ 4, { -3, -3, -3, 0 } }, { tactictm.LEAKS[1].units, posts() })
		end)

		-- order 95 (D22): back, its units in line are what holds the enemy; before they went as the ones on the line
		it("the army back: none of its units in line; the ones out of the lab go", function()
			blob(7, 3, 2, 50) -- past the line
			tactictm.army = "back"
			inLine(1, 2, 3, 4)
			look()
			assert.same({ 1, { 0, 0, 0, 0 } }, { #tactictm.LEAKS, posts() })
			list[1].inLine, list[2].inLine = false, false
			look()
			assert.same({ -3, -3, 0, 0 }, posts()) -- not the closest: the new ones
			assert.equal(2, #M.lines("event=go .* from=free"))
		end)

		it("the army back, the blob in the base: its units in line too, if the others are not enough", function()
			blob(7, 2, 1, 21)
			inBase = true
			tactictm.army = "back"
			inLine(1, 2, 3)
			look()
			assert.same({ -3, 0, 0, -3 }, posts()) -- the free one, the farthest, and the first to arrive of the line
			assert.same({ 1, 1 }, { #M.lines("event=go .* from=free"), #M.lines("event=go .* from=back") })
			assert.equal(0, #M.lines("event=recall")) -- no push to call them from
			for _, behaviour in ipairs(list) do
				behaviour.post = 0
			end
			list[3].inLine = false
			look(110) -- two free: the ones in line stay
			assert.same({ 0, 0, -3, -3 }, posts())
		end)

		it("the army back, all of it on a leak in the base: it stays back; with them dead, on the line", function()
			blob(7, 2, 1, 127)
			inBase = true
			tactictm.army = "back"
			inLine(1, 2, 3, 4)
			militarytm:lookPosts(100)
			backToFront()
			militarytm:turnLines(100)
			assert.same({ -3, -3, -3, -3 }, posts())
			assert.is_nil(militarytm.LINES[0])
			assert.equal("back", tactictm.army)
			local scout = M.unit("armflea", 400, 380)
			scout.leak = tactictm.LEAKS[1]
			for _, behaviour in ipairs(list) do
				militarytm:Remove(behaviour)
			end
			M.nextTurn()
			militarytm:turnLines(110) -- a scout on it is not the army
			assert.equal("line", tactictm.army)
			assert.equal(1, #M.lines("frontline from=back to=line why=vuoto"))
		end)

		it("a leak under way, the army back: its units stay, none joins; on the line again, they do", function()
			inLine(1, 2, 3, 4)
			local BLOB = blob(7, 3, 2, 50)
			look()
			assert.same({ 0, 0, -3, -3 }, posts())
			tactictm.army = "back"
			BLOB.metal = 100 -- 108 of the two: under twice
			look(110)
			assert.same({ 0, 0, -3, -3 }, posts())
			tactictm.army = "line"
			look(120)
			assert.same({ -3, -3, -3, -3 }, posts())
		end)

		it("never the units of the push, nor the ones that gather; who waits on the line goes (order 59)", function()
			blob(7, 2, 2, 50)
			tactictm.gatherX = 700 -- a push that gathers: all the army goes with it, who is on its way too (order 95)
			inLine(1, 2, 3)
			look()
			assert.same({ 0, 0, 0, 0 }, posts())
			tactictm.gatherX, tactictm.PUSH = nil, M.spotTarget(5, 600, 600) -- the army pushes: all of it
			look()
			assert.same({ 0, 0, 0, 0 }, posts())
			list[3].post, list[4].post = -2, -2 -- out of the lab while it pushes: they wait on the line
			look()
			assert.same({ 0, 0, -3, -3 }, posts())
		end)

		it("past the line the line goes, before it the line stays", function()
			inLine(1, 2, 3, 4)
			blob(7, 2, 3, 20)
			look()
			assert.same({ 0, { 0, 0, 0, 0 } }, { #tactictm.LEAKS, posts() })
			blob(8, 3, 2, 20) -- past the line
			look()
			assert.same({ 0, 0, -3, -3 }, posts()) -- the two closest to 640, 384
		end)

		it("nobody free: the leak is there all the same, and who comes free later goes", function()
			blob(7, 3, 2, 20)
			for _, behaviour in ipairs(list) do
				behaviour.wounded = true
			end
			look()
			local LEAK = tactictm.LEAKS[1]
			assert.same({ 1, -3, 0, 0 }, { #tactictm.LEAKS, LEAK.key, LEAK.units, LEAK.members })
			list[1].wounded = false
			look(110)
			assert.same({ 1, 1, 1 }, { #tactictm.LEAKS, LEAK.units, LEAK.members })
			assert.same({ -3, 0, 0, 0 }, posts())
			assert.equal(1, #M.lines("leak event=start"))
			assert.equal(1, #M.lines("leak event=go .* unit=" .. list[1].id))
		end)

		-- order 84 (pandaro: every unit to the leak closest to it), of the line too
		it("between two blobs, each unit of the line to the closest that lacks interceptors", function()
			inLine(1, 2, 3, 4)
			M.moveTo(list, 380, 300, 1, 2)
			M.moveTo(list, 640, 300, 3, 4)
			blob(7, 3, 2, 100) -- 640, 384: the first looked at, all four needed
			blob(8, 2, 2, 100) -- 384, 384
			look()
			assert.same({ -4, -4, -3, -3 }, posts())
			M.moveTo(list, 640, 300)
			look(110) -- who is on a leak stays in it
			assert.same({ -4, -4, -3, -3 }, posts())
		end)

		-- order 54ter: the push comes back one at a time, the closest first, until the estimate is over 1
		describe("the push for a blob in the base", function()
			before_each(function()
				tactictm.PUSH = M.spotTarget(5, 600, 600) -- the army pushes, all of it
				militarytm.LINES[0] = { anchor = 0, count = 4, force = 216, killedAll = 0, lostAll = 0, MEMBERS = list }
				militarytm.LINES[0].x, militarytm.LINES[0].z = 600, 600
				militarytm.LINES[0].foeKilled, militarytm.LINES[0].foeLost = 0, 0
				buildingstm.SpotAt = function()
					return 600, 600
				end
				inBase = true
			end)

			it("two come back, the first to arrive; the push goes on with the others", function()
				blob(7, 2, 1, 21) -- 384, 128: in the base, past the line
				list[1].UNIT = setmetatable({ speed = 1 }, { __index = list[1].UNIT }) -- the closest, but slow
				look()
				assert.same({ 0, -3, -3, 0 }, posts()) -- twice its units (order 84)
				assert.is_not_nil(tactictm.PUSH)
				assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=recall units=4 .* back=2 left=2"))
				assert.equal(2, #M.lines("leak event=go .* from=push"))
			end)

			it("the whole group needed: all come back, the push ends", function()
				blob(7, 2, 1, 300) -- 216 of all: under 1, in the base all the same
				look()
				assert.same({ -3, -3, -3, -3 }, posts())
				assert.is_nil(tactictm.PUSH)
				assert.equal(1, #M.lines("event=recall .* back=4 left=0"))
			end)

			it("the same while it gathers: the gather goes on with the others", function()
				tactictm.GATHER, tactictm.PUSH = tactictm.PUSH, nil
				tactictm.gatherX, tactictm.gatherZ = 700, 500
				inLine(1, 2, 3, 4)
				blob(7, 2, 1, 21)
				look()
				assert.same({ { -3, -3, 0, 0 }, 700 }, { posts(), tactictm.gatherX })
				assert.equal(1, #M.lines("event=recall .* back=2 left=2"))
				blob(8, 1, 1, 300) -- the two left all needed: the gather falls
				look()
				assert.same({ { -3, -3, -4, -4 }, nil }, { posts(), tactictm.gatherX })
			end)

			it("the same with none at its place yet: the ones on their way are of the gather (order 95)", function()
				tactictm.GATHER, tactictm.PUSH = tactictm.PUSH, nil
				tactictm.gatherX, tactictm.gatherZ = 700, 500
				blob(7, 2, 1, 21)
				look()
				assert.same({ { -3, -3, 0, 0 }, 700 }, { posts(), tactictm.gatherX })
				assert.equal(1, #M.lines("event=recall .* back=2 left=2"))
				assert.equal(2, #M.lines("leak event=go .* from=push"))
			end)
		end)

		it("in the base with enough units the push stays", function()
			blob(7, 2, 2, 50)
			inBase = true
			tactictm.PUSH = M.spotTarget(5, 600, 600) -- the army pushes: list 1; the others wait on the line
			list[2].post, list[3].post, list[4].post = -2, -2, -2
			look()
			assert.same({ 0, -3, -3, -2 }, posts())
			assert.is_not_nil(tactictm.PUSH)
		end)
	end)

	describe("the end", function()
		it("home when the blob is no more past the line; its units back to the front", function()
			local BLOB = blob(7, 2, 2, 20)
			look()
			assert.equal(-3, list[1].post)
			BLOB.POS.z = 700 -- back over the line
			militarytm:lookPosts(200)
			backToFront()
			assert.same({ 0, { 0, 0, 0, 0 } }, { #tactictm.LEAKS, posts() })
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
			assert.same({ 1, 7, true, false }, { #tactictm.LEAKS, LEAK.blobId, LEAK.passed, LEAK.called })
			assert.same({ -3, -3, 0, 0 }, posts())
			BLOB.KNOWN.count = 2 -- it grows: more go all the same
			look(120)
			assert.same({ -3, -3, -3, -3 }, posts())
			BLOB.hitsOurs = false
			look(130)
			assert.equal(0, #tactictm.LEAKS)
			assert.equal(1, #M.lines("leak event=end .* how=home .* passed=no"))
			BLOB.hitsOurs = true -- ahead of the line, not a leak: the line of the army does for it
			look(140)
			assert.equal(0, #tactictm.LEAKS)
		end)

		-- order 93: MilitaryTM says what the line killed and lost, TacticTM keeps it on the leak
		it("counts once what its lines killed and lost: one with no unit left, then the one at the end", function()
			local BLOB = blob(7, 2, 2, 20)
			look()
			for _, behaviour in ipairs(list) do -- nobody left at the post of the leak
				behaviour.post = 0
			end
			militarytm.LINES[-3] = { anchor = -3, count = 2, killedAll = 100, lostAll = 54, MEMBERS = {} }
			militarytm:turnLines(110)
			local LEAK = tactictm.LEAKS[1]
			assert.same({ nil, 100, 54 }, { militarytm.LINES[-3], LEAK.killed, LEAK.lost })
			look(120) -- two go again, with a line of their own
			assert.equal(4, LEAK.units)
			local LINE =
				{ anchor = -3, count = 2, force = 108, killedAll = 10, lostAll = 20, MEMBERS = {}, x = 384, z = 384 }
			militarytm.LINES[-3] = LINE
			BLOB.POS.z = 700 -- back over the line: home
			look(130)
			assert.equal(1, #M.lines("leak event=end key=%-3 how=home .* units=4 frames=30 killed=110 lost=74"))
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
			militarytm:lookPosts(200 + militarytm.QUIET_FRAMES) -- not covered: it does not end
			assert.equal(1, #tactictm.LEAKS)
			world.covered = { [cell(2, 2)] = true }
			militarytm:lookPosts(600)
			assert.equal(1, #M.lines("leak event=end key=%-3 how=gone"))
			backToFront()
			assert.same({ 0, 0, 0, 0 }, posts())
		end)

		it("unseen at once when it is lost with nobody in it: no radar", function()
			local radars = 0
			world.ai.builderstm.LeakRadar = function()
				radars = radars + 1
			end
			blob(7, 2, 2, 20)
			tactictm.gatherX = 700 -- nobody goes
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
			assert.same({ 2, { -3, -3, -4, -4 } }, { #tactictm.LEAKS, posts() })
			world.blobs.G = { OTHER }
			world.covered = { [cell(2, 2)] = true }
			look(150) -- an enemy there: it stays
			assert.equal(2, #tactictm.LEAKS)
			OTHER.POS.x = 640 -- gone from the cell
			look(160)
			assert.same({ 1, 9 }, { #tactictm.LEAKS, tactictm.LEAKS[1].blobId })
			assert.equal(1, #M.lines("leak event=end key=%-3 how=gone"))
		end)

		-- order 84 (pandaro): on a leak no FIGHT; who is past our line comes back
		it(
			"is a post before the army, by MOVE, never FIGHT; an interceptor past the line has its MOVE at every turn",
			function()
				blob(7, 2, 2, 20)
				militarytm:lookPosts(100)
				assert.same({ -3, 0 }, militarytm.POSTS)
				local fights, moves = #M.ordersOf(SgoTeam.CMD.FIGHT), #M.ordersOf(SgoTeam.CMD.MOVE)
				M.moveTo(list, 400, 700, 1, 1) -- past the line
				list[1].lineX = nil
				militarytm:linePlace(list[1], 384, 384, 100)
				militarytm:linePlace(list[1], 384, 384, 110) -- the same place: past the line, the MOVE again
				M.moveTo(list, 400, 450, 1, 1) -- back, near its place: none
				militarytm:linePlace(list[1], 384, 384, 120)
				assert.same({ fights, moves + 2 }, { #M.ordersOf(SgoTeam.CMD.FIGHT), #M.ordersOf(SgoTeam.CMD.MOVE) })
			end
		)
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

		local function wounded() -- nobody else to go
			for _, behaviour in ipairs(list) do
				behaviour.wounded = true
			end
		end

		before_each(function()
			inLine(1, 2, 3, 4)
			scout = M.unit("armflea", 400, 380)
			scout.armed = true
			world.DEFS[world.ids.armflea].metalCost = 60
		end)

		it("it goes to a group that shoots, its trip left, and counts for nothing; then it scouts again", function()
			blob(7, 2, 2, 25)
			scout.TRIP.on, scout.TRIP.cell = true, 1
			militarytm:lookPosts(100)
			backToFront()
			assert.same({ tactictm.LEAKS[1], nil, false }, { scout.leak, scout.post, scout.TRIP.on })
			assert.same({ -3, -3, 0, 0 }, posts()) -- two of the line all the same: twice its units
			assert.equal(1, #M.lines("leak event=go key=%-3 .* unit=" .. scout.id .. " def=armflea from=scout "))
			assert.equal(1, #M.lines("leak event=start .* force=108"))
			assert.same({ 108, 2, 0 }, { world.ai.signalsam:Interceptors(7) })
			assert.same({ 2, 2 }, { tactictm.LEAKS[1].members, militarytm:interceptLeft(-3) })
			militarytm:turnLines(100)
			assert.equal(2, militarytm.LINES[-3].count)
			world.blobs.G = {}
			look(150)
			assert.equal(tactictm.LEAKS[1], scout.leak)
			world.covered = { [cell(2, 2)] = true }
			look(160)
			assert.is_false(scout.leak)
		end)

		it("alone on it nobody answers, for the allies and for the labs; the group lost, the leak ends", function()
			wounded()
			local BLOB = blob(7, 2, 2, 25, true) -- a dot
			look()
			assert.equal(tactictm.LEAKS[1], scout.leak)
			assert.same({ 0, 0, 0 }, { world.ai.signalsam:Interceptors(7) })
			assert.same({ 7, 4 * 25, -3 }, { tactictm:LeakGap() })
			assert.equal(0, (tactictm:leakRatio(BLOB)))
			tactictm:leakLacks()
			assert.is_true(tactictm.LEAK_LACK[7])
			assert.equal(1, #M.lines("leak event=none blob=7 .* why=other .* other=4$"))
			world.blobs.G = {}
			look(110)
			assert.same({ 0, false }, { #tactictm.LEAKS, scout.leak })
			assert.equal(1, #M.lines("leak event=end .* how=unseen .* units=0 .* left=0 "))
		end)

		it("one a group, each to the closest that none sees; none with enough interceptors", function()
			wounded()
			local far, other = M.unit("armflea", 400, 100), M.unit("armflea", 700, 200)
			blob(7, 2, 2, 25)
			look()
			look(110)
			assert.same({ tactictm:leakOf(7), false, false }, { scout.leak, far.leak, other.leak })
			blob(8, 3, 1, 25) -- 640, 128
			look(120)
			assert.same({ tactictm:leakOf(7), false, tactictm:leakOf(8) }, { scout.leak, far.leak, other.leak })
			militarytm:removeScout(scout) -- dead: another one goes
			look(130)
			assert.equal(tactictm:leakOf(7), far.leak)
			world.ai.signalsam:SetInterceptors(5, 9, 108, 2) -- of an ally
			blob(9, 1, 1, 25)
			local last = M.unit("armflea", 128, 128)
			look(140)
			assert.is_false(last.leak)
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
			assert.same({ 578, 128 }, { militarytm:outOfTowers(1000, 128, 578, 128) })
			world.threat[cell(3, 1)] = 85
			local x, z = militarytm:outOfTowers(1000, 128, 578, 128)
			assert.same({ militarytm:clearOfTowers(1000, 128) }, { x, z })
			assert.equal(0, world.ai.enemyam:TowersAt(x, z))
		end)

		it("the army back: the scout goes all the same, alone (order 95)", function()
			blob(7, 2, 2, 25)
			tactictm.army = "back"
			look()
			assert.equal(tactictm.LEAKS[1], scout.leak)
			assert.same({ 0, 0, 0, 0 }, posts())
		end)

		it("a scout on a leak does not scout: no pick, no danger", function()
			blob(7, 2, 2, 25)
			look()
			scout.targetCell = nil
			militarytm:turnScouts(200)
			assert.is_nil(scout.targetCell)
			militarytm:scoutDanger(scout, 300, "hit")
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
			world.DEFS[world.ids.armpw].metalCost = 50 -- 200 of the four
			BLOB = blob(7, 2, 2, 127)
			militarytm:lookPosts(100)
		end)

		it("weak: they stand on the way from our finished building closest to the blob to it, by MOVE", function()
			local LEAK = tactictm.LEAKS[1]
			assert.same({ 384, 300, true }, { LEAK.pointX, LEAK.pointZ, tactictm:LeakStands(-3) })
			assert.near(300 + 200 / 254 * 84, militarytm.POST_Z[-3], 1e-6) -- 254: twice the blob, at the middle
			assert.equal(
				1,
				#M.lines("leak event=post key=%-3 x=384 z=300 why=stand r=0.79 need=2.00 postx=384 postz=366")
			)
			local moves = #M.ordersOf(SgoTeam.CMD.MOVE)
			list[1].lineX = nil
			militarytm:linePlace(list[1], 292, 242, 100)
			assert.equal(moves + 1, #M.ordersOf(SgoTeam.CMD.MOVE)) -- order 84: by MOVE
		end)

		it("the building of an ally too; none, they stand at the blob", function()
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM, 5 }
			SgoTeam.place(world, M.newID(), "armmex", 1, 384, 350, 5)
			assert.same({ 384, 350 }, { tactictm:leakPoint(384, 384) })
			world.ai.alliesam.TEAMS = {}
			assert.same({}, { tactictm:leakPoint(384, 384) })
			militarytm:lookPosts(110)
			assert.same({ 384, 384 }, { militarytm.POST_X[-3], militarytm.POST_Z[-3] })
		end)

		-- order 84: by a gradient; pandaro, 23 December: 4p, 0 in our base, 2 at the middle of the map
		it("the force that attacks grows with the distance from our start, till twice at the middle", function()
			local function ratio(p, count, metal)
				part = p
				world.ai.signalsam:SetInterceptors(SgoTeam.TEAM, 7, metal, count)
				return { tactictm:leakRatio(BLOB) }
			end
			assert.same({ 1, 0 }, ratio(0, 1, 50)) -- in the base: at once, with who is there
			assert.same({ 0, 0 }, ratio(0, 0, 0)) -- nobody there
			assert.same({ 1, 1 }, ratio(0.25, 1, 127))
			assert.same({ 0.5, 2 }, ratio(0.5, 2, 127))
			assert.same({ 0.5, 2 }, ratio(0.5, 1, 254)) -- by the number too
			assert.same({ 1, 2 }, ratio(0.8, 2, 254)) -- past it no more, as no more are sent
			assert.same({ 0.5, 2 }, ratio(nil, 2, 127)) -- no start known: as at the middle
		end)

		it("a line that stands calls nobody; r 1, it attacks; weak again, its units go back to the post", function()
			local LINE = { anchor = -3, count = 4, force = 200, MEMBERS = list, SEEN = {}, called = 0, targets = 0 }
			LINE.x, LINE.z, LINE.range, LINE.reach, LINE.orders, LINE.fightId = 500, 400, 100, 300, 0, 99
			LINE.fighting = true
			militarytm.LINES[-3] = LINE
			local function fight(frame)
				militarytm:lookPosts(frame)
				militarytm:lineCentre(LINE)
				militarytm.LINE_TARGETS[1], militarytm.lineTargetCount = BLOB, 1
				militarytm:lineFight(LINE, frame)
				local called = 0
				for _, behaviour in ipairs(list) do
					called = called + (behaviour.called == 99 and 1 or 0)
				end
				return called > 0
			end
			assert.same({ false, "stand" }, { fight(110), tactictm.LEAKS[1].control })
			part = 0.25 -- closer to home: once the blob is enough
			assert.same({ true, "attack" }, { fight(120), tactictm.LEAKS[1].control })
			part = 0.5
			assert.same({ false, "stand" }, { fight(130), tactictm.LEAKS[1].control })
			for _, behaviour in ipairs(list) do
				assert.is_number(behaviour.lineX) -- a new MOVE to its place at the post
			end
		end)

		it("the units of its line stand LINE_SPACING apart, 60, as the ones of the front", function()
			local LINE = {
				anchor = -3,
				count = 2,
				force = 100,
				MEMBERS = { list[1], list[2] },
				x = 400,
				z = 400,
				range = 100,
				reach = 0,
			}
			militarytm.LINES[-3] = LINE
			militarytm:linePlaces(LINE, 100)
			local distance = math.sqrt((list[1].lineX - list[2].lineX) ^ 2 + (list[1].lineZ - list[2].lineZ) ^ 2)
			assert.near(60, distance, 1e-6)
		end)

		it("order 70: a unit on the leak dies: a line leakdead, with the metal of the line and the one near", function()
			world.DEFS[world.ids.armpw].metalCost = 64 -- 256
			militarytm:lookPosts(160)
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
			assert.is_false(tactictm:LeakStands(-3)) -- its line fights what comes
			assert.same({ 384, 300 }, { militarytm.POST_X[-3], militarytm.POST_Z[-3] }) -- the tower
			assert.equal(1, #M.lines("leak event=post key=%-3 x=384 z=300 why=lost"))
			militarytm:lookPosts(130 + militarytm.QUIET_FRAMES)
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
			assert.equal(2, #M.lines("leak event=post key=%-3 .* why=stand")) -- at the start, and back
			assert.equal(0, #M.lines("leak event=end"))
			assert.is_table(BLOB)
		end)
	end)

	-- 24 December, from the replays of 23 December (raid defence, D2b): the post of a leak that attacks is the group itself,
	-- so from the post the enemy is at no distance, and linePlaces gave no place: who was sent from afar had no order
	describe("who attacks from afar", function()
		local BLOB ---@type table

		before_each(function()
			SgoTeam.place(world, M.newID(), "armllt", 1, 200, 200) -- our finished building closest to the group
			for n in ipairs(list) do -- at x 850, 900, 950, 1000: out of their sight (429) of every place of the group here
				M.moveTo(list, 800 + 50 * n, 480, n, n)
			end
			part = 0 -- in our base: they attack at once, with who is there
			BLOB = blob(7, 1, 1, 20) -- a scout at (128, 128): the two closest go, the units 1 and 2
		end)

		local function turn() -- a turn of the army: the place of the MOVE each of the two had in it, false with none
			local before, MOVES = #world.orders, { false, false }
			M.turn(57)
			for n = before + 1, #world.orders do
				local order = world.orders[n]
				for k = 1, 2 do
					if order.unit == list[k].id and order.commands[1] == SgoTeam.CMD.MOVE then
						MOVES[k] = { order.params[1][1], order.params[1][3] }
					end
				end
			end
			return MOVES
		end

		-- both have a MOVE: a row of LINE_SPACING, 60, with the group in its middle, across the way from our building,
		-- (200, 200), to it: the way they stand on while weak (TacticTM:leakPoint)
		local function row(MOVES)
			assert.is_table(MOVES[1], "the unit 1 has no MOVE")
			assert.is_table(MOVES[2], "the unit 2 has no MOVE")
			local x, z = BLOB.POS.x, BLOB.POS.z
			local wideX, wideZ = MOVES[2][1] - MOVES[1][1], MOVES[2][2] - MOVES[1][2]
			assert.near(x, (MOVES[1][1] + MOVES[2][1]) / 2, 1e-6)
			assert.near(z, (MOVES[1][2] + MOVES[2][2]) / 2, 1e-6)
			assert.near(60, math.sqrt(wideX ^ 2 + wideZ ^ 2), 1e-6)
			assert.near(0, wideX * (x - 200) + wideZ * (z - 200), 1e-6)
		end

		it("a MOVE to the group at the turn they are sent; again once it moved more than LINE_MOVE", function()
			local MOVES = turn()
			assert.same({ -3, -3, 0, 0 }, posts())
			local POST =
				"leak event=post key=%-3 x=200 z=200 why=attack r=1.00 need=0.00 postx=128 postz=128 bx=128 bz=128"
			assert.equal(1, #M.lines(POST))
			row(MOVES)
			assert.same({ false, false }, turn()) -- the group still: the order they have holds
			BLOB.POS.x, BLOB.POS.z = 384.3, 128.6 -- 256 farther, not on whole numbers: the middle of a group is not
			row(turn())
			BLOB.POS.z = 228.6 -- 100 more: less than LINE_MOVE, 150
			assert.same({ false, false }, turn())
			BLOB.POS.z = 328.6 -- 200 from their last order
			row(turn())
			assert.same({ false, "attack" }, { militarytm.LINES[-3].fighting, tactictm.LEAKS[1].control }) -- never in contact
		end)

		local function orders(before) -- how many orders the units of the list had after the first before ones
			local count = 0
			for n = before + 1, #world.orders do
				for _, behaviour in ipairs(list) do
					count = count + (world.orders[n].unit == behaviour.id and 1 or 0)
				end
			end
			return count
		end

		-- the units walk 165 a turn (87 a second) to the place of their last order, for 40 turns: how many orders they
		-- had in all, and in the turns after the one where the last of them was at its place
		local function walk()
			local PLACE, total, after = {}, 0, 0
			for _ = 1, 40 do
				local before, arrived = #world.orders, true
				M.turn(57)
				total, after = total + orders(before), after + orders(before)
				for n = before + 1, #world.orders do
					PLACE[world.orders[n].unit] = world.orders[n].params[1]
				end
				for _, behaviour in ipairs(list) do
					local U, TO = world.units[behaviour.id], PLACE[behaviour.id]
					local far = TO and math.sqrt((TO[1] - U.x) ^ 2 + (TO[3] - U.z) ^ 2) or 0
					if far > 0 then
						local step = math.min(165, far)
						U.x, U.z = U.x + (TO[1] - U.x) * step / far, U.z + (TO[3] - U.z) * step / far
					end
					arrived = arrived and TO ~= nil and far <= 165
				end
				after = arrived and after or 0
			end
			return total, after
		end

		local function outOfLane(units) -- a group of as many as half the units, in the lane of an ally: never a contact
			tactictm.InLane = function()
				return false
			end
			tactictm.InPart = function()
				return false
			end
			BLOB.metal, BLOB.KNOWN.armed, BLOB.KNOWN.THREAT.G, BLOB.KNOWN.count = 40, 40, 40, units / 2
		end

		-- 24 December (the check of the first fix): the row was across the way from the middle of its units to the group;
		-- once they were there that way was a few elmos long, in any direction, the row turned and from four units on the
		-- places moved more than LINE_MOVE: 4 orders a turn for 33 turns to a row of 8
		it("a row of 4 on a group that is still, out of the lane: a MOVE each, none once they are there", function()
			outOfLane(4)
			local total, after = walk()
			assert.same({ -3, -3, -3, -3 }, posts())
			assert.same({ 4, 0 }, { total, after })
			assert.is_false(militarytm.LINES[-3].fighting)
		end)

		it("a row of 8 on a group that is still, out of the lane: a MOVE each, none once they are there", function()
			for n = 5, 8 do
				list[n] = M.unit("armpw", 800 + 50 * n, 480)
			end
			outOfLane(8)
			local total, after = walk()
			for n = 1, 8 do
				assert.equal(-3, list[n].post)
			end
			assert.same({ 8, 0 }, { total, after })
			assert.is_false(militarytm.LINES[-3].fighting)
		end)
	end)

	describe("who attacks, the others of its row", function()
		local function moves() -- a turn of the army: the place of the MOVE each unit of the list had in it, false with none
			local before, MOVES = #world.orders, {}
			M.turn(57)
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

		it("no finished building of the alliance: no way for a row, both on the group", function()
			for n in ipairs(list) do
				M.moveTo(list, 800 + 50 * n, 480, n, n)
			end
			part = 0
			blob(7, 1, 1, 20)
			local MOVES = moves()
			assert.same({ -3, -3, 0, 0 }, posts())
			assert.equal("attack", tactictm.LEAKS[1].control)
			assert.same({ { 128, 128 }, { 128, 128 } }, { MOVES[1], MOVES[2] })
			MOVES = moves()
			assert.same({ false, false }, { MOVES[1], MOVES[2] }) -- the group still
		end)

		-- in contact the fight calls who is enough for the group (fightTarget), on its arc; who is not called has the
		-- place of the row, here 30 from the middle of the group whatever its range. Before the fix it had no order
		it("in contact: the one not called has its place in the row, by the group", function()
			SgoTeam.place(world, M.newID(), "armllt", 1, 200, 200)
			part = 0
			local BLOB = blob(7, 1, 1, 20)
			BLOB.metal, BLOB.KNOWN.armed, BLOB.KNOWN.THREAT.G = 10, 10, 10
			world.DEFS[world.ids.armpw].maxRange = 600
			M.moveTo(list, 300, 128, 1, 1)
			M.moveTo(list, 330, 200, 2, 2)
			M.moveTo(list, 900, 480, 3, 4)
			local MOVES = moves()
			assert.same({ -3, -3, 0, 0 }, posts())
			assert.same({ true, list[1].called, nil }, { militarytm.LINES[-3].fighting, 1, list[2].called })
			assert.near(0.8 * 600, math.sqrt((MOVES[1][1] - 128) ^ 2 + (MOVES[1][2] - 128) ^ 2), 1e-6) -- its arc
			assert.near(30, math.sqrt((MOVES[2][1] - 128) ^ 2 + (MOVES[2][2] - 128) ^ 2), 1e-6)
			assert.near(0, (MOVES[2][1] - 128) * (128 - 200) + (MOVES[2][2] - 128) * (128 - 200), 1e-6) -- across the way
			MOVES = moves()
			assert.same({ false, false }, { MOVES[1], MOVES[2] })
		end)
	end)

	describe("the black box (raid defence, D1)", function()
		local NONE = "leak event=none blob=7 "

		it("nobody goes: a line with why, once; again when the why changes, or after one went", function()
			blob(7, 3, 2, 50)
			tactictm.army = "back"
			inLine(1, 2, 3, 4)
			list[4].wounded = true
			look(100)
			look(110)
			assert.equal(1, #M.lines(NONE))
			local text = "x=640 z=384 enemies=1 metal=50 stake=50 why=back push=0 back=3 elsewhere=0 unreach=0 other=1$"
			assert.equal(1, #M.lines(NONE .. text))
			tactictm.army = "line"
			tactictm.gatherX = 700
			look(120)
			assert.equal(1, #M.lines(NONE .. ".* why=push push=3 back=0 "))
			tactictm.gatherX = nil
			look(130) -- they go
			assert.equal(2, #M.lines(NONE))
			assert.is_nil(tactictm.LEAKS[1].noneWhy)
			for _, behaviour in ipairs(list) do -- all its interceptors gone, the leak still there
				behaviour.post = 0
			end
			tactictm.gatherX = 700
			look(140)
			assert.equal(2, #M.lines(NONE .. ".* why=push "))
		end)

		it("why: no way, a closer blob, no unit, the allies are enough", function()
			blob(7, 3, 2, 20)
			inLine(1, 2, 3, 4)
			local reachable = world.ai.mapgm.Reachable
			world.ai.mapgm.Reachable = function()
				return false
			end
			look()
			assert.equal(1, #M.lines(NONE .. ".* why=unreach .* unreach=4 other=0$"))
			world.ai.mapgm.Reachable = reachable
			local closest = militarytm.closestLeak
			militarytm.closestLeak = function() -- another one closer to all
				return false
			end
			look()
			assert.equal(1, #M.lines(NONE .. ".* why=elsewhere .* elsewhere=4 "))
			militarytm.closestLeak = closest
			local SQUADS = militarytm.SQUADS
			militarytm.SQUADS = {}
			look()
			assert.equal(1, #M.lines(NONE .. ".* why=noarmy push=0 back=0 elsewhere=0 unreach=0 other=0$"))
			militarytm.SQUADS = SQUADS
			world.ai.signalsam:SetInterceptors(5, 7, 108, 2)
			look()
			assert.equal(1, #M.lines(NONE .. ".* why=allies "))
			assert.same({ 0, 0, 0, 0 }, posts())
		end)

		it("who goes: from where and in how many seconds, after the start", function()
			world.DEFS[world.ids.armpw].speed = 50
			blob(7, 3, 2, 50) -- 640, 384
			M.moveTo(list, 640, 484, 1, 1) -- at 100
			M.moveTo(list, 640, 684, 3, 3) -- at 300
			M.moveTo(list, 100, 100, 2, 2)
			M.moveTo(list, 100, 100, 4, 4)
			look()
			local lines = M.lines("leak event=%a+ key")
			assert.is_truthy(lines[1]:find("event=start .* blob=7$"))
			local GO = "event=go key=-3 blob=7 unit=%d def=armpw from=free secs=%.1f"
			assert.is_truthy(lines[2]:find(GO:format(list[1].id, 2), 1, true))
			assert.is_truthy(lines[3]:find(GO:format(list[3].id, 6), 1, true))
			assert.equal(2, #M.lines("event=go"))
		end)

		it("who goes: free, from the push, a scout", function()
			inBase = true
			list[1].post = -2 -- it waits on the line
			local BLOB = blob(7, 2, 1, 300)
			BLOB.KNOWN.count = 3 -- six by the number
			local scout = M.unit("armflea", 1000, 1000)
			scout.armed = true
			tactictm.PUSH = M.spotTarget(5, 600, 600)
			look()
			assert.equal(1, #M.lines("event=go .* unit=" .. list[1].id .. " def=armpw from=free "))
			assert.equal(1, #M.lines("event=go .* unit=" .. scout.id .. " def=armflea from=scout "))
			assert.equal(3, #M.lines("event=go .* from=push "))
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
				assert.equal(1, #M.lines("leak event=end .* how=noline .* blob=7 left=1 dead=1 hits=yes$"))
				militarytm:InterceptorDead(list[1]) -- its leak is over: only the line
				assert.equal(2, #M.lines("leakdead"))
			end
		)

		it("off: nothing kept, nothing written", function()
			world.env.DebugGM.BLACKBOX = false
			local before = #world.echoes
			blob(7, 3, 2, 50)
			tactictm.army = "back"
			inLine(1, 2, 3, 4)
			look()
			list[1].inLine = false
			look()
			assert.same({ 1, before }, { #tactictm.LEAKS, #world.echoes })
			assert.is_nil(tactictm.LEAKS[1].noneWhy)
		end)
	end)
end)
