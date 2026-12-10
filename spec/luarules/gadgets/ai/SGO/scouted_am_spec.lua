---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

describe("SGO ScoutedAM", function()
	local scoutedam ---@type table
	local world ---@type table
	local looks ---@type integer[]

	before_each(function()
		local module, newWorld = SgoAlly.new("scouted_am", "ScoutedAM")
		scoutedam, world, looks = module, newWorld, {}
		newWorld.visible = {} -- index -> true
		newWorld.inLos = function(x, _, z, allyId)
			assert.equal(SgoAlly.ALLY, allyId)
			local i = newWorld.grid:RawPosToIndex(x, z)
			looks[#looks + 1] = i
			return newWorld.visible[i] == true
		end
	end)

	local function turnAt(frame)
		world.frame = frame
		scoutedam:Update()
	end

	it("is an ally module named scoutedam", function()
		assert.same(
			{ "ScoutedAM", "scoutedam", "ally" },
			{ scoutedam:Name(), scoutedam:internalName(), scoutedam:Scope() }
		)
	end)

	it("keeps the last frame every cell was in los, 0 if never", function()
		world.visible = { [2] = true, [5] = true }
		turnAt(40)
		world.visible = { [5] = true }
		turnAt(80)

		assert.same({ 0, 40, 0, 0, 80 }, { unpack(scoutedam.SCOUTED.VALUES, 1, 5) })
	end)

	it("knows the age of a cell, the whole game if it was never seen", function()
		world.visible = { [2] = true }
		turnAt(40)
		world.frame = 100

		assert.equal(60, scoutedam:Age(2))
		assert.equal(100, scoutedam:Age(3))
	end)

	it("knows the part of the cells that a mtype reaches that was ever seen, all of them for a plane", function()
		scoutedam.ai.mapgm = {
			ComponentAt = function()
				return 1
			end,
			ComponentsIn = function(_, _, i, OUT) -- the component 1 in the cells 1 to 4, the 2 in the others
				OUT[1], OUT[2] = i <= 4 and 1 or 2, 10
				return 1
			end,
		}
		world.visible = { [2] = true, [7] = true }
		turnAt(40)
		assert.equal(0.25, scoutedam:SeenShare("bot", 100, 100))
		assert.equal(2 / 12, scoutedam:SeenShare("air", 100, 100))
		world.visible = { [3] = true }
		turnAt(80)
		assert.equal(0.25, scoutedam:SeenShare("bot", 100, 100)) -- kept for a while
		world.frame = 400
		assert.equal(0.5, scoutedam:SeenShare("bot", 100, 100))
	end)

	it("knows the part seen of the cells that a mtype reaches without crossing what it may not cross", function()
		scoutedam.ai.mapgm = {
			ComponentAt = function()
				return 1
			end,
			ComponentsIn = function(_, _, _, OUT) -- all in the component 1
				OUT[1], OUT[2] = 1, 10
				return 1
			end,
		}
		local grid = world.grid ---@type table
		local WALL =
			{ [grid:GridToIndex(2, 1)] = true, [grid:GridToIndex(2, 2)] = true, [grid:GridToIndex(2, 3)] = true }
		local function Cross(i)
			return not WALL[i]
		end
		world.visible = { [grid:GridToIndex(1, 2)] = true, [grid:GridToIndex(3, 1)] = true }
		turnAt(40)
		local x, _, z = grid:GridToRawPos(1, 1)
		assert.equal(1 / 3, scoutedam:SafeSeenShare("bot", x, z, Cross)) -- the column X 1 only, one seen of three
		WALL = {}
		assert.equal(2 / 12, scoutedam:SafeSeenShare("bot", x, z, Cross))
	end)

	it("looks at the cells in order, each once a turn on a map smaller than a turn", function()
		turnAt(1)

		assert.same({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 }, looks)
	end)

	it("on a larger map looks at 128 cells a turn, and goes on from the last one, then from the first again", function()
		local CELLS = world.grid.CELLS
		for i = 1, 300 do
			CELLS[i] = { POS = { x = i, y = 0, z = 0 } }
		end
		world.grid.gridArea = 300
		world.inLos = function(x)
			looks[#looks + 1] = x
			return false
		end
		turnAt(1)
		assert.same({ 128, 1, 128 }, { #looks, looks[1], looks[128] })
		turnAt(5)
		turnAt(9)

		assert.same({ 384, 300, 1, 84 }, { #looks, looks[300], looks[301], looks[384] })
	end)

	it("draws only when asked, the cells not seen for 3 minutes", function()
		world.visible = { [2] = true }
		turnAt(5401)
		assert.same({}, world.drawings)

		scoutedam.drawDebug = true
		turnAt(5402)
		assert.same({ "EraseAll", 5 }, world.drawings[1])
		assert.equal(1 + 11, #world.drawings)
	end)
end)
