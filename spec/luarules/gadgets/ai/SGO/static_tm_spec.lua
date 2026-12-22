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

		it("are the ones that hit the layer, the cheapest first; none of a builder without", function()
			local CK = world.DEFS[ids.armck]
			local LIST = statictm:byCost(CK, "G")
			assert.equal(ids.armllt, LIST[1])
			assert.is_true(world.DEFS[LIST[#LIST]].metalCost > world.DEFS[ids.armllt].metalCost)
			assert.equal(ids.armrl, statictm:byCost(CK, "A")[1])
			assert.same({}, statictm:byCost(CK, "S"))
			assert.same({}, statictm:byCost(world.DEFS[ids.armlab], "G"))
		end)

		it("of the air of an advanced builder are its flak: the cheapest of level 2 (order 91)", function()
			local ACK, UNITS = world.DEFS[ids.armack], world.ai.armygm.UNITS
			for name, metal in pairs({ flak = 820, mercury = 1600 }) do
				ACK.BUILDS[#ACK.BUILDS + 1] = name
				local UNIT = { name = name, defId = 9000 + metal, metalCost = metal, techLevel = 2, isImmobile = true }
				UNIT.category, UNIT.RANGE, UNIT.DPS = "turret", { A = 850, G = 0 }, { A = 100, G = 0, S = 0 }
				rawset(UNITS, name, UNIT)
				world.ai.armygm.DEFS[UNIT.defId] = UNIT
			end
			assert.same({ 9820 }, statictm:byCost(ACK, "A"))
			assert.same({ ids.armpb }, statictm:byCost(ACK, "G"))
		end)
	end)
end)
