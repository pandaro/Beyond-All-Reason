---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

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

	describe("the towers of a builder", function()
		local world, ids, statictm ---@type table, table<string, integer>, table

		before_each(function()
			world = SgoTeam.new({})
			ids = world.ids
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			statictm = world.ai.statictm
		end)

		it("of level 2 is only the pop-up laser, by cost and of an advanced builder (order 48)", function()
			local ACK, CK = world.DEFS[ids.armack], world.DEFS[ids.armck]
			assert.same({ ids.armpb }, statictm:byCost(ACK, "G"))
			assert.same({}, statictm:byCost(ACK, "A"))
			assert.same({}, statictm:towersOf(ACK, "G"))
			for _, defId in ipairs(statictm:byCost(CK, "G")) do
				assert.is_true(world.DEFS[defId].techLevel < 2)
			end
		end)

		it("are the cheapest and the dearest of the ones that hit the layer; none of a builder without", function()
			local CK = world.DEFS[ids.armck]
			assert.equal(ids.armllt, statictm:TowerOf(CK, "G", "cheapest"))
			assert.is_true(
				world.DEFS[statictm:TowerOf(CK, "G", "dearest")].metalCost > world.DEFS[ids.armllt].metalCost
			)
			assert.equal(ids.armrl, statictm:TowerOf(CK, "A", "cheapest"))
			assert.is_nil(statictm:TowerOf(CK, "S", "cheapest"))
			assert.is_nil(statictm:TowerOf(world.DEFS[ids.armlab], "G", "dearest"))
		end)
	end)
end)
