---@diagnostic disable: undefined-field

local SpecEnv = VFS.Include("spec/support/spec_env.lua")

describe("SGO Trace", function()
	local Trace ---@type table

	before_each(function()
		local env = SpecEnv.new({})
		env.VFS.Include("luarules/gadgets/ai/SGO/trace.lua")
		Trace = env.Trace
	end)

	it("holds a failure until its frame, then forgets it", function()
		local TRACE = Trace.New("place", "zone")
		Trace.Fail(TRACE, "place", 7, 900)
		assert.is_true(Trace.Failed(TRACE, "place", 7, 899))
		assert.is_false(Trace.Failed(TRACE, "zone", 7, 0))
		assert.is_false(Trace.Failed(TRACE, "place", 7, 900))
		assert.is_nil(TRACE.place[7])
	end)

	it("forgets one failure, or every one of a kind", function()
		local TRACE = Trace.New("zone")
		assert.is_false(Trace.Clear(TRACE, "zone"))
		Trace.Fail(TRACE, "zone", 1, math.huge)
		Trace.Fail(TRACE, "zone", 2, math.huge)
		Trace.Forget(TRACE, "zone", 1)
		assert.are.same({ false, true }, { Trace.Failed(TRACE, "zone", 1, 0), Trace.Failed(TRACE, "zone", 2, 1e9) })
		assert.is_true(Trace.Clear(TRACE, "zone"))
		assert.are.same({}, TRACE.zone)
	end)
end)
