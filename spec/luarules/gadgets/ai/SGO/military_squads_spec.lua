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
			militarytm.squadstm:supportWaits(radar)
			assert.equal(moves, #M.ordersOf(CMD.MOVE)) -- once
		end)

		it("removeSupport takes it out of the list", function()
			local radar = M.unit("armmark")
			militarytm.squadstm:removeSupport(radar)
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
