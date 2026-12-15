---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- the rez of MilitaryTM (order 30): how many, ALT, and the FIGHT behind the squad
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD

describe("SGO military_rez", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, economytm ---@type table, table, table
	local NOW ---@type table<string, number> metal field -> value, for EconomyTM:Now
	local short, blocked ---@type boolean, boolean

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		world.ai.placementtm.leastGround = 1000 -- no squad takes the base: they stay forming
		economytm = world.ai.economytm
		NOW, short, blocked = { income = 0, excess = 0 }, false, false
		economytm.Now = function(_, resource, field)
			return resource == "metal" and NOW[field] or 0
		end
		economytm.EnergyShort = function()
			return short
		end
		economytm.Blocked = function()
			return blocked
		end
		world.DEFS[world.ids.armrectr].canResurrect = true
	end)

	describe("how many", function()
		it("one every 7 units of the squads of the network with few wrecks and no income, every 5 with many", function()
			M.army(15)
			assert.equal(2, militarytm:RezWant("bot")) -- 15 / 7
			assert.equal(0, militarytm:RezWant("veh"))
			world.wreckRez, world.wreckReclaim, NOW.income = 2000, 1000, 40
			assert.equal(1, militarytm:RezSituation())
			assert.equal(3, militarytm:RezWant("bot")) -- 15 / 5
			world.wreckRez, world.wreckReclaim = 0, 0 -- half: one every 6
			assert.equal(2, militarytm:RezWant("bot"))
		end)

		it("one for every squad at least, and 10 at most", function()
			M.army(3)
			assert.equal(1, militarytm:RezWant("bot"))
			M.army(80)
			world.wreckRez, NOW.income = 3000, 40
			assert.equal(10, militarytm:RezWant("bot"))
		end)
	end)

	describe("ALT", function()
		it(
			"is on with the metal in overflow, off under a threat, with the energy short or an order not funded",
			function()
				local rez = M.unit("armrectr")
				assert.same({ true, "on" }, { militarytm:RezAlt(rez, 100, 100) })
				short = true
				assert.same({ false, "energy" }, { militarytm:RezAlt(rez, 100, 100) })
				short, blocked = false, true
				assert.same({ false, "blocked" }, { militarytm:RezAlt(rez, 100, 100) })
				blocked = false
				world.threat[world.grid:RawPosToIndex(100, 100)] = 50
				assert.same({ false, "threat" }, { militarytm:RezAlt(rez, 100, 100) })
				NOW.excess = 1 -- in overflow
				assert.same({ true, "excess" }, { militarytm:RezAlt(rez, 100, 100) })
				world.DEFS[world.ids.armrectr].canResurrect = false -- a layer of mines: never
				assert.same({ false, "layer" }, { militarytm:RezAlt(rez, 100, 100) })
			end
		)
	end)

	describe("the support", function()
		it(
			"is a rez: one FIGHT behind its active squad, toward the rally point, with ALT; again when it moves",
			function()
				local list = M.army(4)
				local SQUAD = M.squadOf(list[1])
				SQUAD.state, SQUAD.centreX, SQUAD.centreZ = "active", 1000, 100
				local squadstm = militarytm.squadstm
				squadstm.RALLY.bot = { x = 100, z = 100 }
				militarytm.Circle = function()
					return 200
				end
				local rez = M.unit("armrectr")
				assert.is_true(rez.support)
				assert.equal(SQUAD, rez.attached)
				local FIGHTS = M.ordersOf(CMD.FIGHT)
				assert.equal(1, #FIGHTS)
				assert.same({ rez.id, 800, 100, CMD.OPT_ALT }, {
					FIGHTS[1].unit,
					FIGHTS[1].params[1][1],
					FIGHTS[1].params[1][3],
					FIGHTS[1].options[1],
				})
				squadstm:turnSupports() -- the same place: no order
				assert.equal(1, #M.ordersOf(CMD.FIGHT))
				short = true -- ALT off: again
				squadstm:turnSupports()
				assert.equal(0, M.ordersOf(CMD.FIGHT)[2].options[1])
				SQUAD.centreX = 1700 -- 700 elmos, under REZ_MOVE cells: no order
				squadstm:turnSupports()
				assert.equal(2, #M.ordersOf(CMD.FIGHT))
				SQUAD.centreX = 2400 -- far: again
				squadstm:turnSupports()
				assert.equal(2200, M.ordersOf(CMD.FIGHT)[3].params[1][1])
				assert.equal("energy", rez.rezWhy)
				-- the line rez: the rez alive, by the why of ALT, and the FIGHTs since the last line
				assert.truthy(militarytm:RezText():find("^alive=1 want=%d+ on=0 excess=0 threat=0 energy=1 "))
				assert.truthy(militarytm:RezText():find(" fights=0 resurrected=0$"))
			end
		)

		it(
			"goes to the cell of wrecks closest to the base, one rez a cell, and leaves the one where it went idle",
			function()
				local A, B, C = M.cell(3, 2), M.cell(4, 3), M.cell(2, 2) -- the base at 384, 384: C its cell, A next to it
				world.wrecks = { [A] = { 100, 0 }, [B] = { 0, 50 }, [C] = { 10, 0 } }
				world.threat[C] = 5 -- the closest, with threat
				world.territory = { [A] = "ours", [B] = "contested", [C] = "ours" }
				local squadstm = militarytm.squadstm
				local first, second = M.unit("armrectr"), M.unit("armrectr")
				squadstm:turnSupports()
				assert.same({ A, B }, { first.rezCell, second.rezCell })
				local FIGHTS = M.ordersOf(CMD.FIGHT)
				assert.equal(2, #FIGHTS)
				assert.same({ first.id, 640, 384, CMD.OPT_ALT }, {
					FIGHTS[1].unit,
					FIGHTS[1].params[1][1],
					FIGHTS[1].params[1][3],
					FIGHTS[1].options[1],
				})
				assert.same({ second.id, 896, 640 }, { FIGHTS[2].unit, FIGHTS[2].params[1][1], FIGHTS[2].params[1][3] })
				squadstm:turnSupports() -- the same cells: no order
				assert.equal(2, #M.ordersOf(CMD.FIGHT))
				militarytm:Idle(first) -- done there: it leaves the cell, and no other is free
				squadstm:turnSupports()
				assert.same({ false, A }, { first.rezCell or false, first.rezLeft })
				world.wrecks[B] = nil -- the second has no cell: it takes the one the first left
				squadstm:turnSupports()
				assert.equal(A, second.rezCell)
			end
		)

		it("leaves the cells of wrecks in the neutral territory (order 34)", function()
			local A = M.cell(3, 2)
			world.wrecks = { [A] = { 100, 0 } }
			world.territory = { [A] = "neutral" }
			local rez = M.unit("armrectr")
			assert.is_nil(militarytm:RezCell(rez))
			world.territory[A] = "contested"
			assert.equal(A, militarytm:RezCell(rez))
		end)

		it("does not follow a squad of another network, and goes to the rally point when its squad retreats", function()
			local list = M.army(4)
			local SQUAD = M.squadOf(list[1])
			SQUAD.state, SQUAD.centreX, SQUAD.centreZ, SQUAD.mtype = "active", 1000, 100, "veh"
			local rez = M.unit("armrectr")
			assert.is_false(rez.attached)
			SQUAD.mtype = "bot"
			militarytm.squadstm:turnSupports()
			assert.equal(SQUAD, rez.attached)
			SQUAD.state = "retreating"
			militarytm.squadstm:turnSupports()
			assert.is_false(rez.attached)
		end)
	end)
end)
