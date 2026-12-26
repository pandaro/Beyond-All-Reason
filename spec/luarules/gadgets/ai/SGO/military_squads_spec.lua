---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_squads.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD

describe("SGO military_squads", function()
	local M ---@type table the military world of SgoTeam
	local militarytm ---@type table

	before_each(function()
		M = SgoTeam.military()
		militarytm = M.militarytm
	end)

	describe("the support", function()
		it("goes to the rally point, once", function()
			local radar = M.unit("armmark", 900, 600)
			assert.same({ true, true }, { radar.support, radar.waiting })
			assert.equal(1, #militarytm.SUPPORTS)
			local moves = #M.ordersOf(CMD.MOVE)
			militarytm:supportWaits(radar)
			assert.equal(moves, #M.ordersOf(CMD.MOVE)) -- once
		end)

		it("gets a new MOVE once the timeout of the last one is past and it is still far", function()
			local world, radar = M.world, M.unit("armmark", 900, 600)
			local RALLY = militarytm.RALLY[radar.UNIT.mtype]
			M.moveTo({ radar }, RALLY.x + 1000, RALLY.z) -- far
			local before = #M.ordersOf(CMD.MOVE)
			militarytm:turnSupports()
			local MOVES = M.ordersOf(CMD.MOVE)
			assert.equal(before + 1, #MOVES)
			assert.same({ RALLY.x, RALLY.z }, { MOVES[#MOVES].params[1][1], MOVES[#MOVES].params[1][3] })
			local timeout = radar.rallyTimeout
			assert.is_true(timeout > world.frame)
			world.frame = timeout - 1 -- on its way
			militarytm:turnSupports()
			assert.equal(before + 1, #M.ordersOf(CMD.MOVE))
			world.frame = timeout -- the MOVE is dropped, and it is still far
			militarytm:turnSupports()
			assert.equal(before + 2, #M.ordersOf(CMD.MOVE))
			assert.is_true(radar.rallyTimeout > timeout)
			world.frame = radar.rallyTimeout
			M.moveTo({ radar }, RALLY.x + 100, RALLY.z) -- there
			militarytm:turnSupports()
			assert.equal(before + 2, #M.ordersOf(CMD.MOVE))
		end)

		-- order 105 (pandaro)
		it("a radar goes behind the army and moves with it; with no army, to the rally point", function()
			local world, tactictm = M.world, M.world.ai.tactictm
			local x = 500 ---@type number?
			militarytm.Behind = function()
				return x, 300, 100, 150
			end
			local radar = M.unit("armmark", 900, 600)
			local function moves() -- how many, and where the last one goes
				local MOVES = M.ordersOf(CMD.MOVE)
				return { #MOVES, MOVES[#MOVES].params[1][1], MOVES[#MOVES].params[1][3] }
			end
			assert.same({ 1, 500, 300 }, moves())
			x = 640 -- moved under LINE_MOVE
			militarytm:turnSupports()
			assert.same({ 1, 500, 300 }, moves())
			x = 660
			world.refuseOrders = true
			militarytm:turnSupports()
			world.refuseOrders = false
			militarytm:turnSupports() -- the order refused is given again
			assert.same({ 2, 660, 300 }, moves())
			-- beyond the line only with the army out
			tactictm.Beyond = function()
				return true
			end
			assert.is_false(tactictm:mayPass(radar, 900, 300))
			SgoTeam.armyIs(tactictm, "advance")
			x = 900
			militarytm:turnSupports()
			assert.is_true(tactictm:mayPass(radar, 900, 300))
			assert.same({ 3, 900, 300 }, moves())
			assert.equal(0, militarytm:pushRepairers()) -- it repairs nothing
			SgoTeam.armyIs(tactictm, "line")
			tactictm.Beyond = function()
				return false
			end
			x = nil -- no army
			local RALLY = militarytm.RALLY[radar.UNIT.mtype]
			M.moveTo({ radar }, RALLY.x + 1000, RALLY.z)
			militarytm:turnSupports()
			assert.same({ 4, RALLY.x, RALLY.z }, moves())
			x = 900 -- an army again
			militarytm:turnSupports()
			assert.same({ 5, 900, 300 }, moves())
		end)

		it("removeSupport takes it out of the list", function()
			local radar = M.unit("armmark")
			militarytm:removeSupport(radar)
			assert.equal(0, #militarytm.SUPPORTS)
		end)

		it("a mobile antiair is army, no support: no place of its own in the base (order 63)", function()
			local DEFS, ids = M.world.DEFS, M.world.ids
			assert.same({ false, true }, {
				M.world.env.MilitaryTM.IsSupport(DEFS[ids.armjeth]),
				M.world.env.MilitaryTM.IsSupport(DEFS[ids.armmark]),
			})
		end)
	end)
end)
