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
