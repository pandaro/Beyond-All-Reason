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

	describe("Lanchester", function()
		it("gives the ratio of the forces, damage a second times health, and what the winner keeps", function()
			-- 10 units of 10 dps and 100 hp against 5 of the same: 4 times the force, sqrt(1 - 1/4) of the units left
			local ratio, left = Toolbox.Lanchester(100, 1000, 50, 500)
			assert.equal(4, ratio)
			assert.is_true(math.abs(left - math.sqrt(0.75)) < 1e-9)
		end)

		it("gives the loser's side the inverse ratio, and the same share left to the winner", function()
			local ratio, left = Toolbox.Lanchester(50, 500, 100, 1000)
			assert.equal(0.25, ratio)
			assert.is_true(math.abs(left - math.sqrt(0.75)) < 1e-9)
		end)

		it("weighs damage and health the same: twice the dps is as good as twice the health", function()
			assert.equal(Toolbox.Lanchester(200, 100, 100, 100), Toolbox.Lanchester(100, 200, 100, 100))
		end)

		it("leaves nothing to the winner of an even fight", function()
			assert.same({ 1, 0 }, { Toolbox.Lanchester(30, 600, 60, 300) })
		end)

		it("is huge when only A hurts, 0 when only B does, 1 when neither does", function()
			assert.same({ math.huge, 1 }, { Toolbox.Lanchester(10, 100, 0, 5000) })
			assert.same({ 0, 1 }, { Toolbox.Lanchester(0, 5000, 10, 100) })
			assert.same({ 1, 1 }, { Toolbox.Lanchester(0, 100, 0, 100) })
		end)
	end)
end)
