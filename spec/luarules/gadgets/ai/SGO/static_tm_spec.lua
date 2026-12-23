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

	describe("the room of a tower", function()
		local world, ids, statictm ---@type table, table<string, integer>, table

		before_each(function()
			world = SgoTeam.new({
				{ x = 300, y = 10, z = 300 },
				{ x = 500, y = 10, z = 300 },
				{ x = 1000, y = 10, z = 700 },
			})
			ids = world.ids
			SgoTeam.load(world)
			SgoTeam.loadLabs(world)
			statictm = world.ai.statictm
			SgoTeam.place(world, 20, "armck", 1)
			SgoTeam.behaviour(world, 20) -- the side of the team
		end)

		it("is only out of half the range of the new one from our towers of its type (orders 34, 45)", function()
			local range = world.DEFS[ids.armllt].RANGE.G * 0.5 -- SAME_APART on the ground
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			assert.is_false(statictm:TowerRoom(ids.armllt, "G", 1000, 900 - range))
			assert.is_true(statictm:TowerRoom(ids.armllt, "G", 1000, 900 - range - 1))
			local LIST = world.ai.builderstm.LIST
			local planned = { id = 77, job = "defence", x = 200, z = 700, defID = ids.armllt } -- on its way to make one
			LIST[#LIST + 1] = planned
			assert.is_false(statictm:TowerRoom(ids.armllt, "G", 200, 700))
			assert.is_true(statictm:TowerRoom(ids.armllt, "G", 200, 700, 77)) -- its own
			planned.job = "llt" -- the one of the base
			assert.is_false(statictm:TowerRoom(ids.armllt, "G", 200, 700))
			assert.is_true(statictm:TowerRoom(ids.armllt, "G", 200, 700, 77))
			LIST[#LIST] = nil
		end)

		it("for a tower of another type is only out of TOWER_APART, 130 (order 44)", function()
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			assert.is_false(statictm:TowerRoom(ids.armrl, "A", 1000, 900 - 130))
			assert.is_true(statictm:TowerRoom(ids.armrl, "A", 1000, 900 - 131))
			assert.is_false(statictm:TowerRoom(ids.armbeamer, "G", 1130, 900))
			assert.is_true(statictm:TowerRoom(ids.armbeamer, "G", 1131, 900))
			local LIST = world.ai.builderstm.LIST
			LIST[#LIST + 1] = { id = 77, job = "defence", x = 200, z = 700, defID = ids.armllt }
			assert.is_false(statictm:TowerRoom(ids.armbeamer, "G", 300, 700)) -- promised to another builder
			assert.is_true(statictm:TowerRoom(ids.armbeamer, "G", 331, 700))
			LIST[#LIST].job = "llt" -- the one of the base
			assert.is_false(statictm:TowerRoom(ids.armbeamer, "G", 300, 700))
			assert.is_true(statictm:TowerRoom(ids.armbeamer, "G", 331, 700))
			LIST[#LIST] = nil
		end)

		it("keeps two light laser towers 215 apart, two antiair towers their whole range (order 45)", function()
			SgoTeam.place(world, 900, "armllt", 1, 1000, 900)
			SgoTeam.place(world, 901, "armrl", 1, 3000, 900)
			assert.is_false(statictm:TowerRoom(ids.armllt, "G", 1200, 900))
			assert.is_true(statictm:TowerRoom(ids.armllt, "G", 1230, 900))
			assert.is_false(statictm:TowerRoom(ids.armrl, "A", 3230, 900))
		end)

		it("counts the places left for it from 0 at every cell of LineTower, one that ends at once too", function()
			local builder, builderstm = world.ai.builderstm.BUILDERS[20], world.ai.builderstm
			world.env.DebugGM.BLACKBOX = true
			local cell ---@type integer
			statictm.TowerRoom = function()
				return false
			end
			statictm.Vote = function(self) -- one pair: the light laser tower in the cell
				self.VOTES[1] = { i = cell, defID = ids.armllt }
				return 1
			end
			builderstm.mayDefend = function()
				return true
			end
			world.ai.controlam.SafeTo = builderstm.mayDefend
			for i = 1, #world.ai.gridgm.CELLS do
				cell = i
				assert.is_nil(statictm:LineTower(builder, false))
				if statictm.roomRefused > 0 then
					break
				end
			end
			local refused, TRY = statictm.roomRefused, statictm.TOWER_TRY
			assert.is_true(refused > 0)
			assert.equal(1, TRY.room)
			statictm:LineTower(builder, false)
			assert.equal(refused, statictm.roomRefused) -- not summed to the ones before
			assert.equal(2, TRY.room)
			local noplace = TRY.noplace
			world.ai.buildingstm.OPEN:Get(cell).role = "lab" -- open for another role
			assert.is_nil(statictm:LineTower(builder, false))
			assert.equal(0, statictm.roomRefused)
			assert.equal(noplace + 1, TRY.noplace)
		end)
	end)
end)
