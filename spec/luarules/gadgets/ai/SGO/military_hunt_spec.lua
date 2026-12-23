---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- military_hunt.lua (order 54, 71): a post of the lines for every enemy group past the line. A map of 4 x 3 cells; the
-- enemy toward +z, our side of the line z under 512 (rows 1 and 2): a blob in row 3 has not passed it
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO military_hunt", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm, buildingstm ---@type table, table, table, table
	local list ---@type table[] four armpw of the squad that forms, at the front post, at x 400, 500, 600, 700 and z 500
	local inBase ---@type boolean the blob is in our base
	local part ---@type number? how far the blob is from our start (ControlAM:FootPart): 0, 0.5 the middle of the map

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

	local function hunt(frame)
		tactictm:huntLook(frame or 100)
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
		buildingstm.BaseCentre = function()
			return 300, 300
		end
		tactictm.BehindLine = function(_, _, z)
			return z < 512
		end
		tactictm.InLane = function()
			return true
		end
		world.ai.enemyam.ClosestStart = function(_, x, z)
			return 896, 2000, (x - 896) ^ 2 + (z - 2000) ^ 2
		end
		inBase, part = false, 0.5
		world.ai.controlam.FootPart = function()
			return part
		end
		world.ai.alliesam.TEAMS = { SgoTeam.TEAM }
		militarytm.Estimate = function(_, SQUAD, _, _, BLOB) -- the metal of the hunters over the one of the blob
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
			hunt()
			local HUNT = tactictm.HUNTS[1]
			local x, z = centre(2, 2)
			assert.same({ -3, 7, true, x, z }, { HUNT.key, HUNT.blobId, HUNT.passed, HUNT.blobX, HUNT.blobZ })
			assert.same({ -3, -3, 0, 0 }, posts()) -- 54 over 20 is enough, but twice its units: two, the closest (order 84)
			local START = "hunt event=start key=%-3 x=384 z=384 enemies=1 metal=20 seen=yes passed=yes force=108"
			assert.equal(1, #M.lines(START))
			assert.equal(1, #M.lines("hunt event=control key=%-3 x=384 z=384 why=attack r=1.00 need=2.00")) -- no building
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
			hunt(100)
			assert.equal(4, tactictm.HUNTS[1].idCount)
			world.blobs.G = {}
			world.units[14] = nil -- dead
			world.enemyUnits[14].INDEX = nil
			world.blobs.G[1] = M.newBlob(9, 700, 600, 30) -- another blob, not past the line, away from the cell of the prey
			world.enemyUnits[12].INDEX = world.grid:RawPosToIndex(700, 600)
			hunt(130)
			assert.equal(
				1,
				#M.lines(
					"hunt event=control key=%-3 .* why=lost r=0.00 .* ids=4 alive=3 los=1 radar=1 ghost=1 inblob=1 other=9 out=0"
				)
			)
		end)

		it("none before the line; past it in another lane, yes (order 84)", function()
			blob(7, 2, 3, 20) -- not past the line: the line of the army does for it (order 71)
			hunt()
			assert.equal(0, #tactictm.HUNTS)
			tactictm.InLane = function(_, x)
				return x > 512 -- the blob at 384: not our lane
			end
			blob(8, 2, 2, 20)
			hunt()
			assert.same({ 1, { -3, -3, 0, 0 } }, { #tactictm.HUNTS, posts() })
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
			hunt()
			assert.equal(0, #tactictm.HUNTS)
			assert.is_true(tactictm:HuntCall(10, x, z - 100))
			hunt(110)
			local HUNT = tactictm.HUNTS[1]
			assert.same({ 1, 7, x, z }, { #tactictm.HUNTS, HUNT.blobId, HUNT.blobX, HUNT.blobZ })
			assert.equal(2, HUNT.units)
			assert.equal(1, #M.lines("hunt event=start .* passed=call"))
			hunt(120)
			assert.equal(1, #tactictm.HUNTS)
			world.blobs.G[2] = M.newBlob(9, x, z, 20) -- the same group under another name: the call follows it
			hunt(130)
			assert.same({ 1, 9 }, { #tactictm.HUNTS, tactictm.HUNTS[1].blobId })
			tactictm:HuntCall(10)
			hunt(140)
			assert.equal(0, #tactictm.HUNTS)
			assert.equal(1, #M.lines("hunt event=end .* how=home"))
			world.blobs.G = {}
			assert.is_false(tactictm:HuntCall(10, x, z)) -- no blob
		end)

		it("called: only on a blob that may fire at the commander, not on a closer one (order 95)", function()
			local x, z = centre(2, 3)
			blob(6, 4, 3, 20)
			blob(7, 2, 3, 0) -- unarmed
			shooter(4, 3, 300) -- at 512: out of range
			assert.is_false(tactictm:HuntCall(10, x, z))
			hunt()
			assert.equal(0, #tactictm.HUNTS)
			shooter(4, 3, 600)
			assert.is_true(tactictm:HuntCall(10, x, z))
			hunt(110)
			assert.same({ 1, 6 }, { #tactictm.HUNTS, tactictm.HUNTS[1].blobId })
		end)

		it("on the radar only: seen=radar", function()
			blob(7, 2, 2, 20, true)
			hunt()
			assert.equal(1, #M.lines("hunt event=start key=%-3 .* seen=radar passed=yes"))
		end)

		it("past the line: the hunt goes onto it, the slow units too, from the line and from the lab", function()
			blob(7, 3, 2, 20) -- 640, 384: past the line
			world.DEFS[world.ids.armpw].speed = 1
			inLine(1, 2, 3)
			hunt()
			local HUNT = tactictm.HUNTS[1]
			assert.same({ true, 640, 384 }, { HUNT.passed, HUNT.blobX, HUNT.blobZ })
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
			hunt()
			assert.same({ -3, -3, 0, 0 }, posts()) -- 54, then 108: 100 or more
			assert.equal(1, #M.lines("event=start .* force=108"))
			assert.is_nil(list[2].lineX)
		end)

		-- order 65 (pandaro): twice the metal of the blob
		it("a blob of 127: hunters until their metal is 254 or more", function()
			world.DEFS[world.ids.armpw].metalCost = 64 -- 192 with three, 256 with four
			blob(7, 2, 2, 127)
			hunt()
			assert.same({ -3, -3, -3, -3 }, posts())
			assert.equal(1, #M.lines("hunt event=start .* metal=127 .* force=256"))
		end)

		-- order 84 (pandaro): twice the metal and twice the units
		it("a blob of 1 unit of 21: one hunter of 130 is not enough, two of 54 are", function()
			local BLOB = blob(7, 2, 2, 21)
			local HUNTERS = militarytm.HUNTERS
			HUNTERS.MEMBERS, HUNTERS.force = {}, 0
			assert.is_false(militarytm:huntAdd(BLOB, { UNIT = { metalCost = 130 } }))
			HUNTERS.MEMBERS, HUNTERS.force = {}, 0
			militarytm:huntAdd(BLOB, { UNIT = { metalCost = 54 } })
			assert.is_true(militarytm:huntAdd(BLOB, { UNIT = { metalCost = 54 } }))
		end)

		-- order 84: the hunters of the teams of the alliance on a blob add up
		-- order 95: who does not shoot is no stake
		it("a blob of 1000 with 960 unarmed: hunters for 40, two of 54; all unarmed, no gap for the labs", function()
			local BLOB = blob(7, 2, 2, 1000)
			BLOB.KNOWN.armed, BLOB.KNOWN.unarmed = 40, 960
			hunt()
			assert.same({ -3, -3, 0, 0 }, posts())
			assert.equal(1, #M.lines("hunt event=start .* metal=1000 .* force=108 stake=40"))
			assert.equal(1, (tactictm:huntRatio(BLOB)))
			assert.same({ 7, 4 * 40 - 108, -3 }, { tactictm:HuntGap() })
			tactictm:huntLacks()
			assert.is_nil(tactictm.HUNT_LACK[7])
			BLOB.KNOWN.armed, BLOB.KNOWN.unarmed = 0, 1000
			assert.same({ nil, 0, 0 }, { tactictm:HuntGap() })
			assert.equal(1, (tactictm:huntRatio(BLOB))) -- by the number
		end)

		it("two teams on the same blob: the sum is enough, and the second team adds none", function()
			world.ai.signalsam:SetHunters(5, 7, 108, 2) -- another team: 108 and two units for a blob of 20 and one unit
			blob(7, 2, 2, 20)
			hunt()
			assert.same({ 1, { 0, 0, 0, 0 } }, { #tactictm.HUNTS, posts() })
			world.ai.signalsam:SetHunters(5, 7, 54, 1) -- one of its own: one of ours
			hunt(110)
			assert.same({ -3, 0, 0, 0 }, posts())
			assert.same({ 108, 2, 0 }, { world.ai.signalsam:Hunters(7) })
		end)

		it("a heavy slow one and a fast one of the line as far: the fast one first", function()
			world.ai.signalsam:SetHunters(5, 7, 100, 1) -- one more is enough
			world.DEFS[world.ids.armpw].speed = 60
			list[2].UNIT = setmetatable({ speed = 30 }, { __index = list[2].UNIT }) -- heavy, slow
			inLine(1, 2, 3, 4)
			blob(7, 3, 2, 20) -- 640, 384
			M.moveTo(list, 100, 900, 1, 1)
			M.moveTo(list, 540, 600, 2, 2)
			M.moveTo(list, 740, 600, 3, 3)
			M.moveTo(list, 1000, 900, 4, 4)
			hunt()
			assert.same({ 0, 0, -3, 0 }, posts())
		end)

		-- order 66 (pandaro): under the metal they go to the control point, out of the base too
		it("out of the base, 200 of all the units for a blob of 127: all go, in control", function()
			world.DEFS[world.ids.armpw].metalCost = 50
			blob(7, 2, 2, 127)
			hunt()
			assert.same({ 1, { -3, -3, -3, -3 } }, { #tactictm.HUNTS, posts() })
			assert.equal(1, #M.lines("hunt event=control key=%-3 .* why=stand"))
		end)

		it("in the base, 200 of all the units for a blob of 127: all go", function()
			world.DEFS[world.ids.armpw].metalCost = 50
			inBase = true
			blob(7, 2, 2, 127)
			hunt()
			assert.same({ -3, -3, -3, -3 }, posts())
			assert.equal(1, #M.lines("hunt event=start .* force=200"))
		end)

		it("a unit out of the lab under the metal joins it; with the metal, none more", function()
			list[4].wounded = true -- not there yet
			local BLOB = blob(7, 2, 2, 127)
			hunt()
			assert.same({ -3, -3, -3, 0 }, posts())
			list[4].wounded = false -- out of the lab, still under the metal (216)
			hunt(110)
			assert.same({ 4, { -3, -3, -3, -3 } }, { tactictm.HUNTS[1].units, posts() })
			list[4].post = 0
			BLOB.metal = 80 -- 162 of the three: with the metal
			hunt(120)
			assert.same({ 4, { -3, -3, -3, 0 } }, { tactictm.HUNTS[1].units, posts() })
		end)

		-- order 95 (D22): back, its units in line are what holds the enemy; before they went as the ones on the line
		it("the army back: none of its units in line; the ones out of the lab go", function()
			blob(7, 3, 2, 50) -- past the line
			tactictm.army = "back"
			inLine(1, 2, 3, 4)
			hunt()
			assert.same({ 1, { 0, 0, 0, 0 } }, { #tactictm.HUNTS, posts() })
			list[1].inLine, list[2].inLine = false, false
			hunt()
			assert.same({ -3, -3, 0, 0 }, posts()) -- not the closest: the new ones
			assert.equal(2, #M.lines("event=go .* from=free"))
		end)

		it("the army back, the blob in the base: its units in line too, if the others are not enough", function()
			blob(7, 2, 1, 21)
			inBase = true
			tactictm.army = "back"
			inLine(1, 2, 3)
			hunt()
			assert.same({ -3, 0, 0, -3 }, posts()) -- the free one, the farthest, and the first to arrive of the line
			assert.same({ 1, 1 }, { #M.lines("event=go .* from=free"), #M.lines("event=go .* from=back") })
			assert.equal(0, #M.lines("event=recall")) -- no push to call them from
			for _, behaviour in ipairs(list) do
				behaviour.post = 0
			end
			list[3].inLine = false
			hunt(110) -- two free: the ones in line stay
			assert.same({ 0, 0, -3, -3 }, posts())
		end)

		it("a hunt under way, the army back: its units stay, none joins; on the line again, they do", function()
			inLine(1, 2, 3, 4)
			local BLOB = blob(7, 3, 2, 50)
			hunt()
			assert.same({ 0, 0, -3, -3 }, posts())
			tactictm.army = "back"
			BLOB.metal = 100 -- 108 of the two: under twice
			hunt(110)
			assert.same({ 0, 0, -3, -3 }, posts())
			tactictm.army = "line"
			hunt(120)
			assert.same({ -3, -3, -3, -3 }, posts())
		end)

		it("never the units of the push, nor the ones that gather; who waits on the line goes (order 59)", function()
			blob(7, 2, 2, 50)
			tactictm.gatherX = 700 -- a push that gathers: all the army goes with it, who is on its way too (order 95)
			inLine(1, 2, 3)
			hunt()
			assert.same({ 0, 0, 0, 0 }, posts())
			tactictm.gatherX, tactictm.PUSH = nil, M.spotTarget(5, 600, 600) -- the army pushes: all of it
			hunt()
			assert.same({ 0, 0, 0, 0 }, posts())
			list[3].post, list[4].post = -2, -2 -- out of the lab while it pushes: they wait on the line
			hunt()
			assert.same({ 0, 0, -3, -3 }, posts())
		end)

		it("past the line the line goes, before it the line stays", function()
			inLine(1, 2, 3, 4)
			blob(7, 2, 3, 20)
			hunt()
			assert.same({ 0, { 0, 0, 0, 0 } }, { #tactictm.HUNTS, posts() })
			blob(8, 3, 2, 20) -- past the line
			hunt()
			assert.same({ 0, 0, -3, -3 }, posts()) -- the two closest to 640, 384
		end)

		it("nobody free: the hunt is there all the same, and who comes free later goes", function()
			blob(7, 3, 2, 20)
			for _, behaviour in ipairs(list) do
				behaviour.wounded = true
			end
			hunt()
			local HUNT = tactictm.HUNTS[1]
			assert.same({ 1, -3, 0, 0 }, { #tactictm.HUNTS, HUNT.key, HUNT.units, HUNT.members })
			list[1].wounded = false
			hunt(110)
			assert.same({ 1, 1, 1 }, { #tactictm.HUNTS, HUNT.units, HUNT.members })
			assert.same({ -3, 0, 0, 0 }, posts())
			assert.equal(1, #M.lines("hunt event=start"))
			assert.equal(1, #M.lines("hunt event=go .* unit=" .. list[1].id))
		end)

		-- order 84 (pandaro: every unit to the leak closest to it), of the line too
		it("between two blobs, each unit of the line to the closest that lacks hunters", function()
			inLine(1, 2, 3, 4)
			M.moveTo(list, 380, 300, 1, 2)
			M.moveTo(list, 640, 300, 3, 4)
			blob(7, 3, 2, 100) -- 640, 384: the first looked at, all four needed
			blob(8, 2, 2, 100) -- 384, 384
			hunt()
			assert.same({ -4, -4, -3, -3 }, posts())
			M.moveTo(list, 640, 300)
			hunt(110) -- who is in a hunt stays in it
			assert.same({ -4, -4, -3, -3 }, posts())
		end)

		-- order 54ter: the push comes back one at a time, the closest first, until the estimate is over 1
		describe("the push for a blob in the base", function()
			before_each(function()
				tactictm.PUSH = M.spotTarget(5, 600, 600) -- the army pushes, all of it
				militarytm.LINES[0] = { anchor = 0, count = 4, force = 216, killedAll = 0, lostAll = 0, MEMBERS = list }
				buildingstm.SpotAt = function()
					return 600, 600
				end
				inBase = true
			end)

			it("two come back, the first to arrive; the push goes on with the others", function()
				blob(7, 2, 1, 21) -- 384, 128: in the base, past the line
				list[1].UNIT = setmetatable({ speed = 1 }, { __index = list[1].UNIT }) -- the closest, but slow
				hunt()
				assert.same({ 0, -3, -3, 0 }, posts()) -- twice its units (order 84)
				assert.is_not_nil(tactictm.PUSH)
				assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=recall units=4 .* back=2 left=2"))
				assert.equal(2, #M.lines("hunt event=go .* from=push"))
			end)

			it("the whole group needed: all come back, the push ends", function()
				blob(7, 2, 1, 300) -- 216 of all: under 1, in the base all the same
				hunt()
				assert.same({ -3, -3, -3, -3 }, posts())
				assert.is_nil(tactictm.PUSH)
				assert.equal(1, #M.lines("event=recall .* back=4 left=0"))
			end)

			it("the same while it gathers: the gather goes on with the others", function()
				tactictm.GATHER, tactictm.PUSH = tactictm.PUSH, nil
				tactictm.gatherX, tactictm.gatherZ = 700, 500
				inLine(1, 2, 3, 4)
				blob(7, 2, 1, 21)
				hunt()
				assert.same({ { -3, -3, 0, 0 }, 700 }, { posts(), tactictm.gatherX })
				assert.equal(1, #M.lines("event=recall .* back=2 left=2"))
				blob(8, 1, 1, 300) -- the two left all needed: the gather falls
				hunt()
				assert.same({ { -3, -3, -4, -4 }, nil }, { posts(), tactictm.gatherX })
			end)

			it("the same with none at its place yet: the ones on their way are of the gather (order 95)", function()
				tactictm.GATHER, tactictm.PUSH = tactictm.PUSH, nil
				tactictm.gatherX, tactictm.gatherZ = 700, 500
				blob(7, 2, 1, 21)
				hunt()
				assert.same({ { -3, -3, 0, 0 }, 700 }, { posts(), tactictm.gatherX })
				assert.equal(1, #M.lines("event=recall .* back=2 left=2"))
				assert.equal(2, #M.lines("hunt event=go .* from=push"))
			end)
		end)

		it("in the base with enough units the push stays", function()
			blob(7, 2, 2, 50)
			inBase = true
			tactictm.PUSH = M.spotTarget(5, 600, 600) -- the army pushes: list 1; the others wait on the line
			list[2].post, list[3].post, list[4].post = -2, -2, -2
			hunt()
			assert.same({ 0, -3, -3, -2 }, posts())
			assert.is_not_nil(tactictm.PUSH)
		end)
	end)

	describe("the end", function()
		it("home when the blob is no more past the line; its units back to the front", function()
			local BLOB = blob(7, 2, 2, 20)
			hunt()
			assert.equal(-3, list[1].post)
			BLOB.POS.z = 700 -- back over the line
			militarytm:lookPosts(200)
			backToFront()
			assert.same({ 0, { 0, 0, 0, 0 } }, { #tactictm.HUNTS, posts() })
			assert.equal(1, #M.lines("hunt event=end key=%-3 how=home x=384 z=700 passed=no units=2 frames=100"))
		end)

		it("not home while it hits our things, the line back behind it; home once it stops", function()
			local BLOB = blob(7, 2, 2, 20)
			BLOB.hitsOurs = true
			hunt()
			tactictm.BehindLine = function(_, _, z) -- the extractor of the line is dead: the line is behind the blob
				return z < 300
			end
			hunt(110)
			local HUNT = tactictm.HUNTS[1]
			assert.same({ 1, 7, true, false }, { #tactictm.HUNTS, HUNT.blobId, HUNT.passed, HUNT.called })
			assert.same({ -3, -3, 0, 0 }, posts())
			BLOB.KNOWN.count = 2 -- it grows: more go all the same
			hunt(120)
			assert.same({ -3, -3, -3, -3 }, posts())
			BLOB.hitsOurs = false
			hunt(130)
			assert.equal(0, #tactictm.HUNTS)
			assert.equal(1, #M.lines("hunt event=end .* how=home .* passed=no"))
			BLOB.hitsOurs = true -- ahead of the line, not hunted: the line of the army does for it
			hunt(140)
			assert.equal(0, #tactictm.HUNTS)
		end)

		-- order 93: MilitaryTM says what the line killed and lost, TacticTM keeps it in the hunt
		it("counts once what its lines killed and lost: one with no unit left, then the one at the end", function()
			local BLOB = blob(7, 2, 2, 20)
			hunt()
			for _, behaviour in ipairs(list) do -- nobody left at the post of the hunt
				behaviour.post = 0
			end
			militarytm.LINES[-3] = { anchor = -3, count = 2, killedAll = 100, lostAll = 54, MEMBERS = {} }
			militarytm:turnLines(110)
			local HUNT = tactictm.HUNTS[1]
			assert.same({ nil, 100, 54 }, { militarytm.LINES[-3], HUNT.killed, HUNT.lost })
			hunt(120) -- two go again, with a line of their own
			assert.equal(4, HUNT.units)
			local LINE =
				{ anchor = -3, count = 2, force = 108, killedAll = 10, lostAll = 20, MEMBERS = {}, x = 384, z = 384 }
			militarytm.LINES[-3] = LINE
			BLOB.POS.z = 700 -- back over the line: home
			hunt(130)
			assert.equal(1, #M.lines("hunt event=end key=%-3 how=home .* units=4 frames=30 killed=110 lost=74"))
			assert.same({ 0, 0 }, { LINE.killedAll, LINE.lostAll })
			tactictm:HuntLineGone(LINE) -- its hunt is over: nothing
			assert.same({ 110, 74 }, { HUNT.killed, HUNT.lost })
		end)

		-- order 84: not by a time
		it("gone when where the blob was is in our sight or radar and empty; a hunt waits where it was", function()
			local BLOB = blob(7, 2, 2, 20)
			hunt()
			world.blobs.G = {}
			assert.is_table(BLOB)
			militarytm:lookPosts(200)
			assert.same({ 384, 384 }, { tactictm.HUNTS[1].blobX, tactictm.HUNTS[1].blobZ })
			militarytm:lookPosts(200 + militarytm.QUIET_FRAMES) -- not covered: it does not end
			assert.equal(1, #tactictm.HUNTS)
			world.covered = { [cell(2, 2)] = true }
			militarytm:lookPosts(600)
			assert.equal(1, #M.lines("hunt event=end key=%-3 how=gone"))
			backToFront()
			assert.same({ 0, 0, 0, 0 }, posts())
		end)

		it("unseen at once when it is lost with nobody in it: no radar", function()
			local radars = 0
			world.ai.builderstm.HuntRadar = function()
				radars = radars + 1
			end
			blob(7, 2, 2, 20)
			tactictm.gatherX = 700 -- nobody goes
			hunt()
			hunt(110)
			assert.equal(1, #tactictm.HUNTS)
			world.blobs.G = {}
			hunt(120)
			assert.same({ 0, 0 }, { #tactictm.HUNTS, radars })
			assert.equal(1, #M.lines("hunt event=end key=%-3 how=unseen .* units=0"))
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
			hunt(100)
			assert.equal(2, tactictm.HUNTS[1].idCount)
			world.blobs.G = {}
			world.units[11] = nil
			world.units[12] = nil
			hunt(110)
			assert.same({ 0, 1 }, { #tactictm.HUNTS, #M.lines("hunt event=end key=%-3 how=killed") })
			assert.same({ 0, 0 }, { #M.lines("hunt event=radar"), #M.lines("why=lost") })
		end)

		-- order 54ter: the blob under another name
		it("follows the blob that takes the cell of its blob, if no hunt has it", function()
			blob(7, 2, 2, 20)
			hunt()
			world.blobs.G = {}
			blob(8, 2, 2, 20) -- the same group, another name
			hunt(150)
			assert.same({ 1, 8, { -3, -3, 0, 0 } }, { #tactictm.HUNTS, tactictm.HUNTS[1].blobId, posts() })
			assert.equal(0, #M.lines("hunt event=end"))
		end)

		it("lost when the blob on its cell has its own hunt; gone when that cell is seen and empty", function()
			blob(7, 2, 2, 20)
			hunt()
			local OTHER = blob(9, 2, 2, 20) -- on the same cell, a hunt of its own
			hunt(120)
			assert.same({ 2, { -3, -3, -4, -4 } }, { #tactictm.HUNTS, posts() })
			world.blobs.G = { OTHER }
			world.covered = { [cell(2, 2)] = true }
			hunt(150) -- an enemy there: it stays
			assert.equal(2, #tactictm.HUNTS)
			OTHER.POS.x = 640 -- gone from the cell
			hunt(160)
			assert.same({ 1, 9 }, { #tactictm.HUNTS, tactictm.HUNTS[1].blobId })
			assert.equal(1, #M.lines("hunt event=end key=%-3 how=gone"))
		end)

		-- order 84 (pandaro): in a hunt no FIGHT; who is past our line comes back
		it(
			"is a post before the army, by MOVE, never FIGHT; a hunter past the line has its MOVE at every turn",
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

	-- order 71 (pandaro): the scouts of the ground enter the hunts; order 72: a scout counts its metal
	describe("the scouts", function()
		local scout ---@type table

		local function prey() -- 25 of metal with nothing that shoots
			local BLOB = blob(7, 2, 2, 25)
			BLOB.KNOWN.armed, BLOB.KNOWN.unarmed = 0, 25
			return BLOB
		end

		before_each(function()
			inLine(1, 2, 3, 4)
			scout = M.unit("armflea", 400, 380)
			scout.armed = true
			world.DEFS[world.ids.armflea].metalCost = 60
		end)

		it("the armed scout closest goes in, its trip left; it counts its metal; at the end it scouts again", function()
			prey() -- the scout and the closest of the line, for twice its units
			scout.TRIP.on, scout.TRIP.cell = true, 1
			hunt()
			assert.same({ tactictm.HUNTS[1], -3, false }, { scout.hunt, scout.post, scout.TRIP.on })
			assert.same({ -3, 0, 0, 0 }, posts())
			assert.equal(1, #M.lines("hunt event=go key=%-3 .* unit=" .. scout.id .. " def=armflea from=scout "))
			assert.equal(1, #M.lines("hunt event=start .* force=114"))
			world.blobs.G = {}
			hunt(150)
			world.covered = { [cell(2, 2)] = true }
			hunt(160)
			assert.same({ false, nil }, { scout.hunt, scout.post })
		end)

		it("not a plane, a radar plane, one on the trip of a push, nor unarmed", function()
			local BLOB = prey()
			for _, how in ipairs({ "radarPlane", "pushTrip" }) do
				scout[how] = true
				assert.is_false(militarytm:huntScoutFree(scout, BLOB) == true, how)
				scout[how] = false
			end
			scout.armed = false
			assert.is_false(militarytm:huntScoutFree(scout, BLOB) == true)
			scout.armed = true
			assert.is_true(militarytm:huntScoutFree(scout, BLOB))
			scout.UNIT = { mtype = "air" }
			assert.is_false(militarytm:huntScoutFree(scout, BLOB))
		end)

		-- pandaro, 23 December: a scout attacks only a prey that cannot answer
		it("not to a group with something that shoots, a dot of the radar too; one in the hunt stays", function()
			local BLOB = prey()
			BLOB.KNOWN.armed, BLOB.KNOWN.unarmed = 5, 20
			hunt()
			assert.same({ false, { -3, -3, 0, 0 } }, { scout.hunt, posts() }) -- the line goes, not the closer scout
			BLOB.KNOWN.armed, BLOB.KNOWN.unarmed = 0, 25
			list[1].post, list[2].post = 0, 0
			hunt(110)
			assert.equal(-3, scout.post)
			BLOB.KNOWN.armed, BLOB.KNOWN.unarmed = 25, 0
			hunt(120)
			assert.equal(-3, scout.post)
			world.blobs.G = {}
			local DOT = blob(8, 3, 1, 120, true)
			assert.is_false(militarytm:huntScoutFree({ armed = true, UNIT = scout.UNIT }, DOT))
		end)

		it("the army back: the scout goes all the same, alone (order 95)", function()
			prey()
			tactictm.army = "back"
			hunt()
			assert.same({ tactictm.HUNTS[1], -3 }, { scout.hunt, scout.post })
			assert.same({ 0, 0, 0, 0 }, posts())
		end)

		it("a scout in a hunt does not scout: no pick, no danger", function()
			prey()
			hunt()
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
			local HUNT = tactictm.HUNTS[1]
			assert.same({ 384, 300, true }, { HUNT.pointX, HUNT.pointZ, tactictm:HuntStands(-3) })
			assert.near(300 + 200 / 254 * 84, militarytm.POST_Z[-3], 1e-6) -- 254: twice the blob, at the middle
			assert.equal(
				1,
				#M.lines("hunt event=control key=%-3 x=384 z=300 why=stand r=0.79 need=2.00 postx=384 postz=366")
			)
			local moves = #M.ordersOf(SgoTeam.CMD.MOVE)
			list[1].lineX = nil
			militarytm:linePlace(list[1], 292, 242, 100)
			assert.equal(moves + 1, #M.ordersOf(SgoTeam.CMD.MOVE)) -- order 84: by MOVE
		end)

		it("the building of an ally too; none, they stand at the blob", function()
			world.ai.alliesam.TEAMS = { SgoTeam.TEAM, 5 }
			SgoTeam.place(world, M.newID(), "armmex", 1, 384, 350, 5)
			assert.same({ 384, 350 }, { tactictm:huntPoint(384, 384) })
			world.ai.alliesam.TEAMS = {}
			assert.same({}, { tactictm:huntPoint(384, 384) })
			militarytm:lookPosts(110)
			assert.same({ 384, 384 }, { militarytm.POST_X[-3], militarytm.POST_Z[-3] })
		end)

		-- order 84: by a gradient; pandaro, 23 December: 4p, 0 in our base, 2 at the middle of the map
		it("the force that attacks grows with the distance from our start, till twice at the middle", function()
			local function ratio(p, count, metal)
				part = p
				world.ai.signalsam:SetHunters(SgoTeam.TEAM, 7, metal, count)
				return { tactictm:huntRatio(BLOB) }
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
			assert.same({ false, "stand" }, { fight(110), tactictm.HUNTS[1].control })
			part = 0.25 -- closer to home: once the blob is enough
			assert.same({ true, "attack" }, { fight(120), tactictm.HUNTS[1].control })
			part = 0.5
			assert.same({ false, "stand" }, { fight(130), tactictm.HUNTS[1].control })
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

		it("order 70: a unit of the hunt dies: a line huntdead, with the metal of the line and the one near", function()
			world.DEFS[world.ids.armpw].metalCost = 64 -- 256
			militarytm:lookPosts(160)
			local LINE = { anchor = -3, count = 4, force = 256, range = 100, reach = 0, MEMBERS = list }
			militarytm.LINES[-3] = LINE
			-- 1.5 times: 150 elmos; the units are 100 apart in x (400, 500, 600, 700)
			list[1].hitBy = "corak"
			militarytm:HuntDead(list[1])
			local text = "huntdead key=%-3 def=armpw cost=64 by=corak x=%d+ z=%d+ metal=%d+ here=64$"
			assert.equal(1, #M.lines(text)) -- only the one at 500 is within 150 of 400
			list[2].post = nil -- not of the hunt: nothing
			militarytm:HuntDead(list[2])
			assert.equal(1, #M.lines("huntdead"))
		end)

		-- order 84 (pandaro): in a cone of shadow, the point of the base closest to the last sight
		it("the blob lost: at our building closest to where it was, armed or not; gone when seen and empty", function()
			world.blobs.G = {}
			militarytm:lookPosts(130)
			assert.is_false(tactictm:HuntStands(-3)) -- its line fights what comes
			assert.same({ 384, 300 }, { militarytm.POST_X[-3], militarytm.POST_Z[-3] }) -- the tower
			assert.equal(1, #M.lines("hunt event=control key=%-3 x=384 z=300 why=lost"))
			militarytm:lookPosts(130 + militarytm.QUIET_FRAMES)
			assert.equal(1, #tactictm.HUNTS)
			world.covered = { [cell(2, 2)] = true }
			militarytm:lookPosts(500)
			assert.equal(0, #tactictm.HUNTS)
			assert.equal(1, #M.lines("hunt event=end key=%-3 how=gone .* frames=400 "))
		end)

		describe("the radar (order 68)", function()
			local CALLS, NEAR, builder, covered ---@type number[], number[], table?, boolean
			before_each(function()
				CALLS, NEAR, builder, covered = {}, {}, { id = 20 }, false
				world.ai.builderstm.HuntRadar = function(_, x, z, nearX, nearZ)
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
				assert.equal(1, #M.lines("hunt event=radar key=%-3 x=384 z=384 cell=%d+ unit=20"))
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
				assert.equal(0, #M.lines("hunt event=radar"))
			end)

			it("no builder free: unit=none", function()
				builder = nil
				world.blobs.G = {}
				militarytm:lookPosts(130)
				assert.equal(1, #M.lines("hunt event=radar key=%-3 .* unit=none"))
			end)
		end)

		it("the blob back before: the hunt takes it again", function()
			world.blobs.G = {}
			militarytm:lookPosts(130)
			blob(8, 2, 2, 127) -- the same group, another name, on its cell
			militarytm:lookPosts(160)
			assert.same({ 1, 8 }, { #tactictm.HUNTS, tactictm.HUNTS[1].blobId })
			assert.equal(2, #M.lines("hunt event=control key=%-3 .* why=stand")) -- at the start, and back
			assert.equal(0, #M.lines("hunt event=end"))
			assert.is_table(BLOB)
		end)
	end)

	describe("the black box (raid defence, D1)", function()
		local NONE = "hunt event=none blob=7 "

		it("nobody goes: a line with why, once; again when the why changes, or after one went", function()
			blob(7, 3, 2, 50)
			tactictm.army = "back"
			inLine(1, 2, 3, 4)
			list[4].wounded = true
			hunt(100)
			hunt(110)
			assert.equal(1, #M.lines(NONE))
			local text = "x=640 z=384 enemies=1 metal=50 stake=50 why=back push=0 back=3 elsewhere=0 unreach=0 other=1$"
			assert.equal(1, #M.lines(NONE .. text))
			tactictm.army = "line"
			tactictm.gatherX = 700
			hunt(120)
			assert.equal(1, #M.lines(NONE .. ".* why=push push=3 back=0 "))
			tactictm.gatherX = nil
			hunt(130) -- they go
			assert.equal(2, #M.lines(NONE))
			assert.is_nil(tactictm.HUNTS[1].noneWhy)
			for _, behaviour in ipairs(list) do -- all its hunters gone, the hunt still there
				behaviour.post = 0
			end
			tactictm.gatherX = 700
			hunt(140)
			assert.equal(2, #M.lines(NONE .. ".* why=push "))
		end)

		it("why: no way, a closer blob, no unit, the allies are enough", function()
			blob(7, 3, 2, 20)
			inLine(1, 2, 3, 4)
			local reachable = world.ai.mapgm.Reachable
			world.ai.mapgm.Reachable = function()
				return false
			end
			hunt()
			assert.equal(1, #M.lines(NONE .. ".* why=unreach .* unreach=4 other=0$"))
			world.ai.mapgm.Reachable = reachable
			local closest = militarytm.huntClosest
			militarytm.huntClosest = function() -- another one closer to all
				return false
			end
			hunt()
			assert.equal(1, #M.lines(NONE .. ".* why=elsewhere .* elsewhere=4 "))
			militarytm.huntClosest = closest
			local SQUADS = militarytm.SQUADS
			militarytm.SQUADS = {}
			hunt()
			assert.equal(1, #M.lines(NONE .. ".* why=noarmy push=0 back=0 elsewhere=0 unreach=0 other=0$"))
			militarytm.SQUADS = SQUADS
			world.ai.signalsam:SetHunters(5, 7, 108, 2)
			hunt()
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
			hunt()
			local lines = M.lines("hunt event=%a+ key")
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
			BLOB.KNOWN.count, BLOB.KNOWN.armed, BLOB.KNOWN.unarmed = 3, 0, 300 -- six by the number; the scout may go
			local scout = M.unit("armflea", 1000, 1000)
			scout.armed = true
			tactictm.PUSH = M.spotTarget(5, 600, 600)
			hunt()
			assert.equal(1, #M.lines("event=go .* unit=" .. list[1].id .. " def=armpw from=free "))
			assert.equal(1, #M.lines("event=go .* unit=" .. scout.id .. " def=armflea from=scout "))
			assert.equal(3, #M.lines("event=go .* from=push "))
		end)

		it("the control: where the blob is; again once the post moved, not for a small step", function()
			local BLOB = blob(7, 2, 2, 20)
			hunt()
			assert.equal(1, #M.lines("hunt event=control .* postx=384 postz=384 bx=384 bz=384$"))
			BLOB.POS.x = 484 -- under LINE_MOVE
			hunt(110)
			assert.equal(1, #M.lines("hunt event=control"))
			BLOB.POS.x = 584 -- 200 from the one written
			hunt(120)
			hunt(130)
			assert.equal(2, #M.lines("hunt event=control"))
			assert.equal(1, #M.lines("hunt event=control .* postx=584 postz=384 bx=584 bz=384$"))
		end)

		it(
			"the end: the blob, who is left, the dead, if it was hitting ours; a death before the line is there",
			function()
				local BLOB = blob(7, 2, 2, 20)
				hunt()
				militarytm:HuntDead(list[2]) -- no line of the hunt yet
				assert.equal(1, #M.lines("huntdead key=%-3 .* metal=0 here=0$"))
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
				hunt(130)
				assert.equal(1, #M.lines("hunt event=end .* how=noline .* blob=7 left=1 dead=1 hits=yes$"))
				militarytm:HuntDead(list[1]) -- its hunt is over: only the line
				assert.equal(2, #M.lines("huntdead"))
			end
		)

		it("off: nothing kept, nothing written", function()
			world.env.DebugGM.BLACKBOX = false
			local before = #world.echoes
			blob(7, 3, 2, 50)
			tactictm.army = "back"
			inLine(1, 2, 3, 4)
			hunt()
			list[1].inLine = false
			hunt()
			assert.same({ 1, before }, { #tactictm.HUNTS, #world.echoes })
			assert.is_nil(tactictm.HUNTS[1].noneWhy)
		end)
	end)
end)
