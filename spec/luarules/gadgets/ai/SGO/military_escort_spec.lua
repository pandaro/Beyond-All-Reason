---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- military_escort.lua (orders 36, 39): the units of the squad that forms mass in a line at the front post, the cell of
-- the section closest to the enemy; with no line, our building closest to the enemy. The front group at the size of an
-- attack pushes whole to the first contested spot, and keeps it as its goal
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO military_escort", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, buildingstm ---@type table, table, table
	local SQUAD, list ---@type table, table
	local SPOTS ---@type table<integer, number[]> spot key -> x, z
	local CONTESTED ---@type integer[] the contested spots, the closest to the base first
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

	-- a squad of 4 armpw that forms at the base, with no mission; a cap of 3; spots 5 and 6, a line of two cells
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		buildingstm = world.ai.buildingstm
		list = M.army(4)
		M.atBase(list)
		M.turn()
		SQUAD = M.squadOf(list[1])
		militarytm.GroupUnits = function()
			return 3
		end
		SPOTS = { [5] = { 600, 600 }, [6] = { 900, 600 } }
		CONTESTED = { 5, 6 }
		fronts = 2
		buildingstm.SpotAt = function(_, k)
			return SPOTS[k][1], SPOTS[k][2]
		end
		buildingstm.ContestedSpots = function(_, _, _, _, OUT)
			for n, k in ipairs(CONTESTED) do
				OUT[n] = k
			end
			for n = #CONTESTED + 1, #OUT do
				OUT[n] = nil
			end
			return #CONTESTED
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
			cap = 3,
			x = 300,
			z = 300,
			lostAll = 0,
			fighting = false,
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
	local function spotLine(count, cap)
		return {
			anchor = 5,
			count = count,
			cap = cap,
			x = 650,
			z = 650,
			placeX = 660,
			placeZ = 650,
			holdFrame = 0,
			lostAll = 0,
			fighting = false,
			MEMBERS = {},
		}
	end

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

		it("starts with the units at the front at the size of an attack, the estimate at the first spot over 1", function()
			postTurn()
			frontLine(2) -- under the size
			militarytm:pushStart(100)
			assert.is_nil(militarytm.pushSpot)
			frontLine(3)
			estimate = 1
			militarytm:pushStart(100)
			assert.is_nil(militarytm.pushSpot)
			t2, estimate = 1, 1.5 -- our advanced lab being built
			militarytm:pushStart(100)
			assert.is_nil(militarytm.pushSpot)
			t2 = 0
			militarytm:pushStart(100)
			assert.equal(5, militarytm.pushSpot)
			assert.same({ 5, 5, 5, 0 }, posts())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=start units=3 cap=3 lost=0 estimate=1.50"))
			CONTESTED = { 6 }
			militarytm:pushStart(100) -- one at a time
			assert.equal(5, militarytm.pushSpot)
		end)

		it("counts the units massed within 600 of the middle of the places; ready with a spot and over 1 (order 41)", function()
			postTurn()
			local LINE = frontLine(3)
			local x, z = list[3]:Position()
			LINE.placeX = x + 601
			LINE.placeZ = z
			militarytm:pushStart(100)
			assert.is_nil(militarytm.pushSpot)
			assert.is_true(militarytm.pushReady)
			assert.equal(1, #M.lines("pushwait why=size units=3 there=0"))
			LINE.placeX = x + 599
			militarytm:pushStart(200)
			assert.equal(5, militarytm.pushSpot)
			assert.is_false(militarytm.pushReady) -- a push goes: the others may attack
			militarytm.pushSpot, estimate = nil, 1
			militarytm:pushStart(300)
			assert.is_false(militarytm.pushReady)
		end)

		it("writes why it does not start: when the reason changes, and every 15 seconds (order 40)", function()
			militarytm:pushStart(100)
			assert.equal(1, #M.lines("pushwait why=nofront units=0 there=0 cap=0 fighting=no spots=2 estimate=0.00"))
			postTurn()
			frontLine(2)
			militarytm:pushStart(110)
			militarytm:pushStart(120) -- the same reason: no line
			local LINE = "pushwait why=size units=2 there=2 cap=3 fighting=no spots=2 estimate=1.50 defense=0 attack=0"
			assert.same({ 1, 1 }, { #M.lines(LINE), #M.lines("pushwait why=size") })
			militarytm:pushStart(110 + 450)
			assert.equal(2, #M.lines("pushwait why=size"))
			frontLine(3)
			t2 = 1
			militarytm:pushStart(600)
			assert.equal(1, #M.lines("pushwait why=t2 units=3 there=3"))
			estimate = math.huge -- no enemy at the spot: written as 99
			militarytm:pushStart(600 + 450)
			assert.equal(1, #M.lines("pushwait why=t2 units=3 there=3 cap=3 fighting=no spots=2 estimate=99.00"))
			t2, estimate = 0, 1
			militarytm:pushStart(610)
			assert.equal(1, #M.lines("pushwait why=estimate"))
			CONTESTED = {}
			militarytm:pushStart(620)
			assert.equal(1, #M.lines("pushwait why=spots units=3 there=3 cap=3 fighting=no spots=0 estimate=0.00"))
		end)

		it("keeps its spot when the mobile threat goes; the others mass at the front", function()
			postTurn()
			frontLine(3)
			militarytm:pushStart(100)
			CONTESTED = {}
			postTurn()
			assert.same({ 5, 0 }, militarytm.POSTS)
			assert.same({ 5, 5, 5, 0 }, posts())
		end)

		it("ends when an extractor takes the spot, or an enemy tower covers it: its units mass again", function()
			postTurn()
			frontLine(3)
			militarytm:pushStart(100)
			buildingstm.Extractor = function(_, k)
				return k == 5 and 600 or nil, 600
			end
			postTurn()
			assert.is_nil(militarytm.pushSpot)
			assert.same({ 0, 0, 0, 0 }, posts())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=taken"))
			buildingstm.Extractor = function()
				return nil
			end
			frontLine(3)
			militarytm:pushStart(200)
			static = 100
			postTurn()
			assert.is_nil(militarytm.pushSpot)
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=tower"))
		end)

		it("arrives at its spot, and holds it once a minute (order 38)", function()
			local LINE = spotLine(3, 3)
			militarytm:linePush(LINE, 1000)
			militarytm:linePush(LINE, 1000 + 1799)
			militarytm:linePush(LINE, 1000 + 1800)
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=arrive units=3 cap=3 lost=0 estimate=0.00"))
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=hold units=3 cap=3 lost=0 estimate=0.00"))
		end)

		it("hit, it stays; it retreats only in a fight for MIN_ENGAGE under EXIT: the goal falls", function()
			militarytm.pushSpot = 5
			estimate = 0.2
			local LINE = spotLine(3, 3)
			LINE.range, LINE.MEMBERS = 300, { list[1], list[2], list[3] }
			for n = 1, 3 do
				list[n].post = 5
			end
			militarytm.LINES[5] = LINE
			militarytm:LineHit(list[1], 2000) -- hit: it stays
			LINE.fighting, LINE.fightFrame, LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = true, 2000, 3, 0, 0, 0
			assert.is_false(militarytm:lineBack(LINE, 2000 + militarytm.MIN_ENGAGE - 1))
			estimate = militarytm.EXIT
			assert.is_false(militarytm:lineBack(LINE, 2000 + militarytm.MIN_ENGAGE))
			estimate = 0.2
			assert.is_true(militarytm:lineBack(LINE, 2000 + militarytm.MIN_ENGAGE))
			assert.is_nil(militarytm.pushSpot)
			assert.same({ false, false, false, false }, posts())
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=leave units=3 cap=3 lost=0 estimate=0.20"))
		end)

		it("the front line stands back at our tower behind it, else the base; back to the front over 1 (order 41)", function()
			postTurn()
			local LINE = frontLine(3)
			LINE.x, LINE.z, LINE.range, LINE.IDS = 700, 500, 300, {}
			local behind, ahead = M.newID(), M.newID()
			SgoTeam.place(world, behind, "armllt", 1, 500, 400)
			SgoTeam.place(world, ahead, "armllt", 1, 900, 700) -- farther from the base than the line
			estimate = 0.2
			LINE.fighting, LINE.fightFrame, LINE.units, LINE.blobMetal, LINE.killed, LINE.lost = true, 2000, 3, 0, 0, 0
			assert.is_false(militarytm:frontBack(LINE, 2000 + militarytm.MIN_ENGAGE - 1))
			assert.is_true(militarytm:frontBack(LINE, 2000 + militarytm.MIN_ENGAGE))
			assert.same({ 500, 400, false }, { militarytm.backX, militarytm.backZ, LINE.fighting })
			assert.equal(1, #M.lines("frontline event=back units=3 estimate=0.20 tower=" .. behind))
			assert.is_false(militarytm:frontBack(LINE, 2500)) -- back, it stays
			estimate = 1.5
			militarytm:pushStart(2500) -- no push, no attack
			assert.is_nil(militarytm.pushSpot)
			assert.equal(1, #M.lines("pushwait why=back"))
			postTurn()
			assert.same({ 500, 400 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
			LINE.fighting = true -- in a fight there it stays
			assert.is_false(militarytm:frontBack(LINE, 3000))
			LINE.fighting, estimate = false, 1
			assert.is_false(militarytm:frontBack(LINE, 3000))
			estimate = 1.5
			assert.is_true(militarytm:frontBack(LINE, 3000))
			assert.same({ 700, 500 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
			assert.is_nil(militarytm.backX)
			assert.equal(1, #M.lines("frontline event=return units=3 estimate=1.50 tower=0"))
			world.units[behind].dead = true -- no tower behind: the middle of the base
			LINE.fighting, LINE.fightFrame, estimate = true, 4000, 0.2
			assert.is_true(militarytm:frontBack(LINE, 4000 + militarytm.MIN_ENGAGE))
			assert.same({ 300, 300 }, { militarytm.backX, militarytm.backZ })
		end)

		it("is dead when its line has no unit left", function()
			militarytm.pushSpot = 5
			local LINE = spotLine(0, 3)
			LINE.turn, LINE.IDS = -1, {}
			militarytm.LINES[5] = LINE
			militarytm:turnLines(3000)
			assert.is_nil(militarytm.pushSpot)
			assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=dead"))
		end)
	end)
end)
