---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- the rez of MilitaryTM (order 30): how many, ALT, and the FIGHT behind the squad
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD

describe("SGO military_rez", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, economytm ---@type table, table, table
	local NOW ---@type table<string, number> metal field -> value, for EconomyTM:Now
	local short ---@type boolean

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		world.ai.placementtm.leastGround = 1000 -- no squad takes the base: they stay forming
		economytm = world.ai.economytm
		NOW, short = { income = 0, excess = 0 }, false
		economytm.Now = function(_, resource, field)
			return resource == "metal" and NOW[field] or 0
		end
		economytm.EnergyShort = function()
			return short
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
		it("is on with the metal in overflow, off under a threat or with the energy short", function()
			local rez = M.unit("armrectr")
			assert.same({ true, "on" }, { militarytm:RezAlt(rez, 100, 100) })
			short = true
			assert.same({ false, "energy" }, { militarytm:RezAlt(rez, 100, 100) })
			short = false
			world.threat[world.grid:RawPosToIndex(100, 100)] = 50
			assert.same({ false, "threat" }, { militarytm:RezAlt(rez, 100, 100) })
			NOW.excess = 1 -- in overflow
			assert.same({ true, "excess" }, { militarytm:RezAlt(rez, 100, 100) })
			world.DEFS[world.ids.armrectr].canResurrect = false -- a layer of mines: never
			assert.same({ false, "layer" }, { militarytm:RezAlt(rez, 100, 100) })
		end)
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
				assert.truthy(militarytm:RezText():find(" fights=0 resurrected=0 reclaimer=1 reclaims=0$"))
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
				local RECLAIMS, FIGHTS = M.ordersOf(CMD.RECLAIM), M.ordersOf(CMD.FIGHT)
				assert.same({ 1, 1 }, { #RECLAIMS, #FIGHTS }) -- order 59: the first reclaims
				assert.same({ first.id, 640, 384, 0 }, {
					RECLAIMS[1].unit,
					RECLAIMS[1].params[1][1],
					RECLAIMS[1].params[1][3],
					RECLAIMS[1].options[1],
				})
				assert.is_true(RECLAIMS[1].params[1][4] >= world.grid.gridSize / math.sqrt(2))
				assert.same({ second.id, 896, 640 }, { FIGHTS[1].unit, FIGHTS[1].params[1][1], FIGHTS[1].params[1][3] })
				squadstm:turnSupports() -- the same cells: no order
				assert.same({ 1, 1 }, { #M.ordersOf(CMD.RECLAIM), #M.ordersOf(CMD.FIGHT) })
				militarytm:Idle(first) -- done there: it leaves the cell, and no other is free
				squadstm:turnSupports()
				assert.same({ false, A }, { first.rezCell or false, first.rezLeft })
				world.wrecks[B] = nil -- the second has no cell: it takes the one the first left
				squadstm:turnSupports()
				assert.equal(A, second.rezCell)
			end
		)

		-- order 59 (pandaro): only FIGHT, never REPAIR; one rez of the team only reclaims
		it(
			"one reclaims, the next when it dies; the others behind the army pushing, else the wrecks, else behind",
			function()
				local A, B = M.cell(3, 2), M.cell(4, 3)
				world.wrecks = { [A] = { 100, 0 }, [B] = { 0, 50 } }
				world.territory = { [A] = "ours", [B] = "ours" }
				local behindX = 500
				militarytm.Behind = function()
					return behindX, 300, 100, 150
				end
				militarytm.army = "push"
				local squadstm = militarytm.squadstm
				local first, second = M.unit("armrectr"), M.unit("armrectr")
				squadstm:turnSupports()
				local RECLAIMS, FIGHTS = M.ordersOf(CMD.RECLAIM), M.ordersOf(CMD.FIGHT)
				assert.same({ 1, first.id, A }, { #RECLAIMS, RECLAIMS[1].unit, first.reclaimCell })
				assert.same({ 1, second.id, 500, 300 }, {
					#FIGHTS,
					FIGHTS[#FIGHTS].unit,
					FIGHTS[#FIGHTS].params[1][1],
					FIGHTS[#FIGHTS].params[1][3],
				}) -- behind the push, not to the wrecks
				assert.equal(1, militarytm:pushRepairers())
				behindX = 600 -- moved under LINE_MOVE: no order
				squadstm:turnSupports()
				assert.equal(1, #M.ordersOf(CMD.FIGHT))
				world.units[second.id].cmd = nil -- it stands still with wrecks in its cell: again
				militarytm.WorkNear = function()
					return true
				end
				squadstm:turnSupports()
				assert.equal(2, #M.ordersOf(CMD.FIGHT))
				militarytm.WorkNear = nil
				militarytm.army = "line" -- on the line: the wrecks first
				squadstm:turnSupports()
				assert.same({ B, 896 }, { second.rezCell, M.ordersOf(CMD.FIGHT)[3].params[1][1] })
				world.wrecks[B] = nil -- no cell: behind the army on the line
				squadstm:turnSupports()
				assert.equal(600, M.ordersOf(CMD.FIGHT)[4].params[1][1])
				squadstm:removeSupport(first) -- the one that reclaims dies: the next
				squadstm:turnSupports()
				RECLAIMS = M.ordersOf(CMD.RECLAIM)
				assert.same({ 2, second.id, A }, { #RECLAIMS, RECLAIMS[2].unit, second.reclaimCell })
				assert.equal(0, #M.ordersOf(CMD.REPAIR))
			end
		)

		it(
			"WorkNear: standing still with wrecks in its cell or a wounded unit of ours within its build distance",
			function()
				local rez = M.unit("armrectr")
				local x, z = rez:Position()
				assert.is_false(militarytm:WorkNear(rez, x, z))
				world.wrecks = { [world.grid:RawPosToIndex(x, z)] = { 0, 10 } }
				assert.is_true(militarytm:WorkNear(rez, x, z))
				world.units[rez.id].cmd = CMD.FIGHT -- it goes: no
				assert.is_false(militarytm:WorkNear(rez, x, z))
				world.units[rez.id].cmd, world.wrecks = nil, {}
				world.DEFS[world.ids.armrectr].buildDistance = 100
				local wounded = M.unit("armpw", x + 50, z)
				world.units[wounded.id].health = 40
				assert.is_true(militarytm:WorkNear(rez, x, z))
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

		-- order 88 (pandaro: the builders behind the units); our line at x 600, the way +x
		it("no wreck beyond the line; one found there comes back", function()
			local buildingstm, squadstm = world.ai.buildingstm, militarytm.squadstm
			militarytm.hadArmy = true
			buildingstm.wayX, buildingstm.wayZ = 1, 0
			buildingstm.Ahead = function(_, x)
				return x - 600
			end
			buildingstm.Line = function()
				return { 600 }, { 400 }, 1
			end
			world.territory = setmetatable({}, {
				__index = function()
					return "ours"
				end,
			})
			world.ai.ecoam.Wrecks = function()
				return 100, 0
			end
			local rez = M.unit("armrectr", 500, 400)
			local grid = world.grid
			assert.is_true(militarytm:rezCellGood(rez, grid:RawPosToIndex(600, 400), 500, 400))
			assert.is_false(militarytm:rezCellGood(rez, grid:RawPosToIndex(900, 400), 500, 400))
			assert.is_false(squadstm:rezRecall(rez))
			M.moveTo({ rez }, 900, 400)
			world.orders = {}
			assert.is_true(squadstm:rezRecall(rez) and squadstm:rezRecall(rez))
			assert.equal(1, #world.orders)
			assert.same({ CMD.MOVE, 600 }, { world.orders[1].commands[1], world.orders[1].params[1][1] })
			rez.pushX, militarytm.returning = 850, true -- with the army that comes back from the push
			assert.is_false(squadstm:rezRecall(rez))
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
