---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- military_escort.lua (order 36): the units of the squad that forms stand in lines at the posts: the contested spots,
-- then the front point closest to the enemy; with no line, our building closest to the enemy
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

	-- a squad of 4 armpw that forms at the base, with no mission; a cap of 3 a post; spots 5 and 6, a line of two points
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
		buildingstm.EnemyOf = function()
			return 1500, 1500, true
		end
		buildingstm.ClosestFront = function()
			return 700, 500, 0
		end
		world.ai.builderstm.FACTION = { builder = "armck" }
		world.env.DebugGM.BLACKBOX = true
	end)

	it("fills the closest contested spot up to the size of an attack, the next one with the rest", function()
		assert.is_true(postTurn())
		assert.same({ 5, 6, 0 }, militarytm.POSTS)
		assert.same({ 5, 5, 5, 6 }, posts())
		assert.is_true(SQUAD.escorting)
	end)

	it("keeps a unit on its post; a post no longer one sends its units to the next", function()
		postTurn()
		CONTESTED = { 4, 5, 6 } -- a closer spot: nobody moves
		SPOTS[4] = { 400, 400 }
		postTurn()
		assert.same({ 5, 5, 5, 6 }, posts())
		CONTESTED = { 6 } -- 4 and 5 are no longer contested: the unit on 6 stays, 6 is full at 3, the rest at the front
		postTurn()
		assert.same({ 6, 6, 0, 6 }, posts())
	end)

	it("with no contested spot the front point closest to the enemy, never full", function()
		CONTESTED = {}
		postTurn()
		assert.same({ 0 }, militarytm.POSTS)
		assert.same({ 0, 0, 0, 0 }, posts())
		assert.same({ 700, 500 }, { militarytm.POST_X[0], militarytm.POST_Z[0] })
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
			hitFrame = 0,
			lostAll = 0,
			fighting = false,
			back = false,
			annexed = false,
			MEMBERS = {},
		}
	end

	it("annexes a spot once a group of the size of an attack stood there still and not hit", function()
		local LINE = spotLine(3, 3)
		militarytm:linePush(LINE, 1000)
		assert.is_nil(buildingstm.ANNEXED[5])
		LINE.hitFrame = 1100 -- hit: the count starts again
		militarytm:linePush(LINE, 1150)
		assert.is_nil(buildingstm.ANNEXED[5])
		militarytm:linePush(LINE, 1100 + 150)
		assert.is_true(buildingstm.ANNEXED[5])
		assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=arrive units=3 cap=3 lost=0"))
		assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=annex units=3 cap=3 lost=0"))
		local SMALL = spotLine(2, 3) -- not the size of an attack
		SMALL.anchor = 6
		militarytm:linePush(SMALL, 1000)
		militarytm:linePush(SMALL, 2000)
		assert.is_nil(buildingstm.ANNEXED[6])
	end)

	it("leaves its spot for the front point covered by a tower of ours when hit by what it does not see", function()
		postTurn()
		local covered = world.grid:RawPosToIndex(500, 500)
		world.ai.coveram = {
			COVER = {
				G = {
					Get = function(_, i)
						return i == covered and 100 or 0
					end,
				},
			},
		}
		local LINE = spotLine(3, 3)
		LINE.annexed, LINE.range, LINE.MEMBERS = true, 300, { list[1], list[2], list[3] }
		buildingstm.ANNEXED[5] = true
		militarytm.LINES[5] = LINE
		militarytm:LineHit(list[1], nil, 2000)
		assert.equal(2000 + 30 * 30, militarytm.BACK[5])
		assert.same({ 500, 500 }, { militarytm.POST_X[5], militarytm.POST_Z[5] })
		assert.is_nil(buildingstm.ANNEXED[5])
		assert.is_true(LINE.back)
		assert.equal(1, #M.lines("push spot=5 x=600 z=600 event=leave units=3"))
		militarytm:lookPosts(2100) -- still back: the post stands on the front point
		assert.same({ 500, 500 }, { militarytm.POST_X[5], militarytm.POST_Z[5] })
		militarytm:lookPosts(2000 + 30 * 30)
		assert.same({ 600, 600 }, { militarytm.POST_X[5], militarytm.POST_Z[5] })
	end)
end)
