---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- order 91: StaticTM, the one place that decides the armed towers. The vote and the big towers are in builders_tm_spec.lua,
-- the towers of the commander in commander_b_spec.lua: here what is of the module itself
describe("SGO StaticTM", function()
	it("gives no order: neither to the engine nor to a builder", function()
		for _, name in ipairs({ "static_tm", "static_vote", "static_big", "static_air" }) do
			local source = VFS.LoadFile("luarules/gadgets/ai/SGO/" .. name .. ".lua")
			assert.is_string(source, name)
			assert.is_nil(source:find("GiveOrder", 1, true), name)
			assert.is_nil(source:find(":Build(", 1, true), name)
		end
	end)
end)
