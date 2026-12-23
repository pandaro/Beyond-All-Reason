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

	describe("the points of the front line", function()
		local function commander(team)
			return { signalsam.COMMANDER_X[team], signalsam.COMMANDER_Z[team], signalsam.commanderVersion }
		end

		it("are one for each team, none at the start", function()
			assert.same({ nil, nil, 0 }, commander(OURS))
			signalsam:CommanderAt(OURS, 384, 640)
			signalsam:PushAt(ALLIED, 900, 600)
			assert.same({ 384, 640, 2 }, commander(OURS))
			assert.same({ nil, nil, 2 }, commander(ALLIED))
			assert.same({ 900, 600 }, { signalsam.PUSH_X[ALLIED], signalsam.PUSH_Z[ALLIED] })
			assert.is_nil(signalsam.PUSH_X[OURS])
		end)

		it("have one counter, that goes up only when a point changes", function()
			signalsam:CommanderAt(OURS, nil, nil) -- it was none
			signalsam:PushAt(OURS, nil, nil)
			assert.equal(0, signalsam.commanderVersion)
			signalsam:CommanderAt(OURS, 384, 384)
			signalsam:CommanderAt(OURS, 384, 384)
			assert.equal(1, signalsam.commanderVersion)
			signalsam:PushAt(OURS, 384, 384)
			signalsam:PushAt(OURS, 384, 384)
			assert.equal(2, signalsam.commanderVersion)
			signalsam:PushAt(OURS, 384, 640) -- only z
			signalsam:PushAt(OURS, nil, nil)
			signalsam:CommanderAt(OURS, nil, nil)
			assert.equal(5, signalsam.commanderVersion)
			assert.is_nil(signalsam.PUSH_X[OURS])
			assert.is_nil(signalsam.COMMANDER_X[OURS])
		end)

		it("stay when their team is gone", function() -- BuildingsTM:commanderPoints leaves out a dead team
			signalsam:CommanderAt(ALLIED, 384, 640)
			signalsam:TeamGone(ALLIED)
			assert.same({ 384, 640, 1 }, commander(ALLIED))
		end)
	end)
end)
