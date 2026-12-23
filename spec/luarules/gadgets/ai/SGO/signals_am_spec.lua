---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoAlly = VFS.Include("spec/support/sgo_ally.lua")

local OURS, ALLIED = 1, 2 -- the teams of the alliance

describe("SGO SignalsAM", function()
	local signalsam ---@type table
	local world ---@type table

	before_each(function()
		signalsam, world = SgoAlly.new("signals_am", "SignalsAM")
	end)

	it("is an ally module named signalsam, with no turn of its own", function()
		assert.same(
			{ "SignalsAM", "signalsam", "ally" },
			{ signalsam:Name(), signalsam:internalName(), signalsam:Scope() }
		)
		assert.equal(world.env.AIBase.Update, signalsam.Update)
	end)

	describe("the cells taken", function()
		it("are of the team that took them, the others of none", function()
			signalsam:Claim(3, OURS, "solar")
			signalsam:Claim(5, ALLIED, "lab")
			assert.same({ OURS, ALLIED }, { signalsam:Owner(3), signalsam:Owner(5) })
			assert.is_nil(signalsam:Owner(4))
		end)

		it("are free again when their team is gone, only the ones of that team", function()
			signalsam:Claim(3, ALLIED, "solar")
			signalsam:Claim(4, OURS, "lab")
			signalsam:Claim(5, ALLIED, "lab")
			signalsam:TeamGone(ALLIED)
			assert.is_nil(signalsam:Owner(3))
			assert.is_nil(signalsam:Owner(5))
			assert.equal(OURS, signalsam:Owner(4))
			signalsam:DrawClaims(signalsam.map, 6)
			assert.equal(1, #world.drawings) -- none left of the team that is gone
			assert.same({ "lab team 1", 6 }, { world.drawings[1][5], world.drawings[1][7] })
			signalsam:Claim(3, OURS, "fusion") -- free for another
			assert.equal(OURS, signalsam:Owner(3))
		end)
	end)
end)
