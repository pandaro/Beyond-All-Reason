---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local SWEEP_FRAMES = 900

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

	it("keeps when a scout arrived at a cell, the age by the sweep as it is", function()
		world.frame = 1000
		scoutedam:Arrived(3)
		assert.same({ { [3] = 1000 }, 1000, false }, { scoutedam.ARRIVED, scoutedam:Age(3), scoutedam:Seen(3) })
	end)

	it("knows a cell in sight or in radar now, not one seen before", function()
		world.visible = { [2] = true }
		turnAt(40)
		world.visible = {}
		world.frame = 1000
		assert.same({ false, false }, { scoutedam:Known(2), scoutedam:Known(3) })
		world.visible = { [3] = true }
		assert.is_true(scoutedam:Known(3))
		world.visible = {}
		world.inRadar = function(x, z)
			return world.grid:RawPosToIndex(x, z) == 3
		end
		assert.is_true(scoutedam:Known(3))
	end)

	it("knows the part of the cells in sight or in radar at the last look", function()
		assert.equal(0, scoutedam:Covered())
		world.visible = { [2] = true, [5] = true }
		assert.equal(0, scoutedam:Covered()) -- not looked at yet
		turnAt(40)
		assert.equal(2 / 12, scoutedam:Covered())
		world.inRadar = function(x, z)
			local i = world.grid:RawPosToIndex(x, z)
			return i == 5 or i == 7 -- 5 is in sight too: once
		end
		turnAt(40 + SWEEP_FRAMES)
		assert.equal(3 / 12, scoutedam:Covered())
		world.visible = {}
		turnAt(40 + 2 * SWEEP_FRAMES)
		assert.equal(2 / 12, scoutedam:Covered()) -- in radar only
		world.inRadar = nil
		turnAt(40 + 3 * SWEEP_FRAMES)
		assert.equal(0, scoutedam:Covered())
	end)

	it("counts a cell out of sight and radar as covered until it is looked at again", function()
		local step = SWEEP_FRAMES / world.grid.gridArea -- a cell
		world.visible = { [1] = true, [2] = true }
		turnAt(40)
		looks = {}
		world.visible = {}
		assert.equal(2 / 12, scoutedam:Covered())
		assert.same({}, looks) -- a read looks at nothing
		turnAt(40 + step)
		assert.equal(1 / 12, scoutedam:Covered())
		turnAt(40 + 2 * step)
		assert.equal(0, scoutedam:Covered())
	end)

	it("keeps the last frame every cell was in los, 0 if never", function()
		world.visible = { [2] = true, [5] = true }
		turnAt(40)
		world.visible = { [5] = true }
		turnAt(40 + SWEEP_FRAMES)

		assert.same({ 0, 40, 0, 0, 40 + SWEEP_FRAMES }, { unpack(scoutedam.SCOUTED.VALUES, 1, 5) })
	end)

	it(
		"looks at every cell at its first turn, then at the part of the map of the frames since the last turn",
		function()
			local area = world.grid.gridArea
			turnAt(40)
			assert.equal(area, #looks)
			turnAt(40 + SWEEP_FRAMES / area) -- a cell
			assert.same({ area + 1, 1 }, { #looks, looks[#looks] })
			turnAt(40 + SWEEP_FRAMES / area + SWEEP_FRAMES / 2) -- half of them
			assert.same({ area + 1 + area / 2, 1 + area / 2 }, { #looks, looks[#looks] })
		end
	)

	it("knows the mean age of the cells by the last sweep, and that over the time of the game", function()
		assert.equal(0, scoutedam:Unscouted()) -- the game has not started
		turnAt(100)
		assert.same({ 100, 1 }, { scoutedam:MeanAge(), scoutedam:Unscouted() }) -- nothing ever seen
		world.visible = { [1] = true, [2] = true, [3] = true }
		turnAt(1200)
		assert.same({ 900, 0.75 }, { scoutedam:MeanAge(), scoutedam:Unscouted() }) -- 3 of 12 seen
		world.frame = 1500
		assert.equal(1200, scoutedam:MeanAge()) -- it grows between two sweeps
		for i = 1, world.grid.gridArea do
			world.visible[i] = true
		end
		turnAt(1200 + SWEEP_FRAMES)
		assert.same({ 0, 0 }, { scoutedam:MeanAge(), scoutedam:Unscouted() }) -- all in sight
	end)

	it("makes a cell to explore again as old as the average one, not one older or never seen", function()
		world.visible = { [2] = true, [3] = true }
		turnAt(1200)
		world.visible = { [3] = true, [4] = true, [5] = true, [6] = true }
		turnAt(2400) -- the mean of the last looks: (1200 + 4 * 2400) / 12 = 900
		scoutedam:Unscout(3)
		scoutedam:Unscout(1)
		assert.same({ 1500, 0, 2400 }, { scoutedam:Age(3), scoutedam:SeenAge(3), scoutedam:Age(1) })
		assert.same({ true, false }, { scoutedam:Seen(3), scoutedam:Seen(1) })
		scoutedam.SCOUTED:Set(2, 500)
		scoutedam:Unscout(2)
		assert.equal(1900, scoutedam:Age(2))
	end)

	it("keeps a cell to explore again seen when none was at the last sweep", function()
		turnAt(40)
		scoutedam.SCOUTED:Set(2, 50)
		scoutedam:Unscout(2)
		assert.is_true(scoutedam:Seen(2))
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
		turnAt(40 + SWEEP_FRAMES)
		assert.equal(0.5, scoutedam:SeenShare("bot", 100, 100))
		scoutedam.SCOUTED:Set(4, 50)
		world.frame = 40 + SWEEP_FRAMES + 299
		assert.equal(0.5, scoutedam:SeenShare("bot", 100, 100)) -- kept for a while
		world.frame = 40 + SWEEP_FRAMES + 300
		assert.equal(0.75, scoutedam:SeenShare("bot", 100, 100))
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
		local POS = grid.CELLS[grid:GridToIndex(1, 1)].POS
		assert.equal(1 / 3, scoutedam:SafeSeenShare("bot", POS.x, POS.z, Cross)) -- the column X 1 only, one seen of three
		WALL = {}
		assert.equal(2 / 12, scoutedam:SafeSeenShare("bot", POS.x, POS.z, Cross))
	end)

	it("looks at the cells in order, each once at the first turn", function()
		turnAt(1)

		assert.same({ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 }, looks)
	end)

	it("on a larger map goes on from the last cell looked at, then from the first again", function()
		local CELLS = world.grid.CELLS
		for i = 1, 300 do
			CELLS[i] = { POS = { x = i, y = 0, z = 0 } }
		end
		world.grid.gridArea = 300
		scoutedam.SCOUTED, scoutedam.COVERED = world.grid:NewDense(), world.grid:NewDense()
		world.inLos = function(x)
			looks[#looks + 1] = x
			return false
		end
		turnAt(1)
		turnAt(1 + 810) -- 810 frames of SWEEP_FRAMES: 270 cells
		turnAt(1 + 990) -- 60 more

		assert.same({ 630, 300, 270, 271, 300, 1, 30 }, {
			#looks,
			looks[300],
			looks[570],
			looks[571],
			looks[600],
			looks[601],
			looks[630],
		})
	end)

	it("draws only when asked, at the end of a sweep, the cells older than the average", function()
		world.visible = { [2] = true }
		turnAt(5401)
		assert.same({}, world.drawings)

		scoutedam.drawDebug = true
		turnAt(5401 + SWEEP_FRAMES)
		assert.same({ "EraseAll", 5 }, world.drawings[1])
		assert.equal(1 + 11, #world.drawings)
	end)
end)
