---@diagnostic disable: undefined-field

local SpecEnv = VFS.Include("spec/support/spec_env.lua")

describe("SGO Toolbox", function()
	local Toolbox ---@type table

	before_each(function()
		local env = SpecEnv.new({ Game = { squareSize = 8 } })
		env.VFS.Include("luarules/gadgets/ai/SGO/toolbox.lua")
		Toolbox = env.Toolbox
	end)

	it(
		"has the frames of a second and of a minute from the speed of the game, and the largest exact integer",
		function()
			assert.equal(Game.gameSpeed, Toolbox.SECOND)
			assert.equal(60 * Game.gameSpeed, Toolbox.MINUTE)
			assert.equal(2 ^ 24 - 1, Toolbox.MAX_VERSION)
		end
	)

	it("Drop: the first equal out of a list, in order; it says if it was there", function()
		local LIST = { 4, 7, 9, 7 }
		assert.is_true(Toolbox.Drop(LIST, 7))
		assert.same({ 4, 9, 7 }, LIST)
		assert.is_false(Toolbox.Drop(LIST, 5))
		assert.same({ 4, 9, 7 }, LIST)
		assert.is_false(Toolbox.Drop({}, 5))
	end)

	it("names the posts of the lines, in a row from the group of raiders to the army", function()
		local KEYS = { Toolbox.GUARD_KEY, Toolbox.JOIN_KEY, Toolbox.BUILDING_KEY, Toolbox.FRONT_KEY }
		assert.same({ -3, -2, -1, 0 }, KEYS)
		assert.is_true(Toolbox.BLOCK_KEY < Toolbox.GUARD_KEY) -- out of the row
	end)

	it("lets out in a push only the army and the block that goes to it", function()
		assert.is_true(Toolbox.GoesOut(Toolbox.FRONT_KEY) and Toolbox.GoesOut(Toolbox.BLOCK_KEY))
		assert.is_false(Toolbox.GoesOut(Toolbox.JOIN_KEY) or Toolbox.GoesOut(Toolbox.GUARD_KEY))
		assert.is_false(Toolbox.GoesOut(Toolbox.BUILDING_KEY) or Toolbox.GoesOut(nil))
	end)

	describe("a group", function()
		local function at(x, z, speed) -- a behaviour there, or nowhere without x
			return {
				UNIT = { speed = speed },
				Position = function()
					return x, z
				end,
			}
		end

		it("Middle: of the first count units, of the ones that are there", function()
			local LIST = { at(0, 10), at(nil), at(6, 20), at(900, 900) }
			assert.same({ 3, 15, 2 }, { Toolbox.Middle(LIST, 3) })
			assert.same({ 302, 310, 3 }, { Toolbox.Middle(LIST, 4) })
			local x, z, placed = Toolbox.Middle({ at(nil) }, 1)
			assert.same({ 0 }, { placed, x, z })
			assert.equal(0, (select(3, Toolbox.Middle({}, 0))))
		end)

		it("SlowestSpeed: 0 with none, and of one that does not move", function()
			assert.equal(40, Toolbox.SlowestSpeed({ at(0, 0, 90), at(nil, nil, 40), at(0, 0, 60) }))
			assert.same({ 0, 0 }, { Toolbox.SlowestSpeed({}), Toolbox.SlowestSpeed({ at(0, 0, 90), at(0, 0) }) })
		end)
	end)

	describe("Distance", function()
		it("gives the distance between two points on the map, and its square", function()
			assert.equal(5, Toolbox.Distance(1, 2, 4, 6))
			assert.equal(25, Toolbox.DistanceSquared(1, 2, 4, 6))
		end)

		it("is the same both ways, and 0 from a point to itself", function()
			assert.equal(Toolbox.Distance(4, 6, 1, 2), Toolbox.Distance(1, 2, 4, 6))
			assert.equal(Toolbox.DistanceSquared(4, 6, 1, 2), Toolbox.DistanceSquared(1, 2, 4, 6))
			assert.equal(0, Toolbox.Distance(7, 9, 7, 9))
		end)
	end)

	it("RoadLength: along the points of a road, after what was done before; and the last point", function()
		local ROAD = { 3, 4, 3, 10, 11, 16, 99, 99 }
		assert.same({ 21, 11, 16 }, { Toolbox.RoadLength(ROAD, 3, 0, 0) })
		assert.same({ 105, 3, 4 }, { Toolbox.RoadLength(ROAD, 1, 0, 0, 100) })
		assert.same({ 0, 7, 8 }, { Toolbox.RoadLength(ROAD, 0, 7, 8) })
		assert.same({ 2, 7, 8 }, { Toolbox.RoadLength(ROAD, -1, 7, 8, 2) })
	end)

	describe("ClearTail", function()
		it("drops what a longer use left in a list after n", function()
			local LIST = { 1, 2, 3, 4, 5 }
			Toolbox.ClearTail(LIST, 2)
			assert.same({ 1, 2 }, LIST)
		end)

		it("empties the list with 0, and leaves a list as long as n alone", function()
			local LIST, SAME = { "a", "b" }, { "a", "b" }
			Toolbox.ClearTail(SAME, 2)
			Toolbox.ClearTail(LIST, 0)
			assert.same({}, LIST)
			assert.same({ "a", "b" }, SAME)
		end)
	end)

	describe("Find and Union", function()
		it("join two sets under the root of the lower number, and find it from every node", function()
			local PARENT = { 1, 2, 3, 4 }
			assert.equal(2, Toolbox.Union(PARENT, 4, 2))
			assert.equal(1, Toolbox.Union(PARENT, 1, Toolbox.Find(PARENT, 4)))
			for node = 1, 4 do
				assert.equal(node == 3 and 3 or 1, Toolbox.Find(PARENT, node))
			end
		end)

		it("halve the path: every node on the way goes under its grandparent", function()
			local PARENT = { 1, 1, 2, 3, 4 }
			assert.equal(1, Toolbox.Find(PARENT, 5))
			assert.same({ 1, 1, 1, 3, 3 }, PARENT)
		end)
	end)

	describe("DotHits", function()
		it("gives the layers a dot of the radar may hit: by its layer, afloat on the water", function()
			assert.same({ "G" }, Toolbox.DotHits({ layer = "G" }))
			assert.same({ "W" }, Toolbox.DotHits({ layer = "G", afloat = true }))
			assert.same({ "A" }, Toolbox.DotHits({ layer = "A", afloat = true }))
			assert.same({ "S", "W" }, Toolbox.DotHits({ layer = "S", afloat = true }))
		end)
	end)
end)
