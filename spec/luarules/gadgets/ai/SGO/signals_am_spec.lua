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

		it("freed at the death of a team are its own again when it is back, but the ones taken since", function()
			signalsam:Claim(3, ALLIED, "solar")
			signalsam:Claim(5, ALLIED, "lab")
			signalsam:TeamGone(ALLIED)
			signalsam:Claim(3, OURS, "fusion")
			signalsam:TeamBack(ALLIED)
			assert.same({ OURS, ALLIED }, { signalsam:Owner(3), signalsam:Owner(5) })
			assert.equal("lab", signalsam.CLAIM_ROLE[5])
			assert.equal(2, #signalsam.CLAIMED)
			signalsam:TeamBack(ALLIED) -- once
			assert.equal(2, #signalsam.CLAIMED)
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

		it("stay when their team is gone", function() -- TacticTM:commanderPoints leaves out a dead team
			signalsam:CommanderAt(ALLIED, 384, 640)
			signalsam:TeamGone(ALLIED)
			assert.same({ 384, 640, 1 }, commander(ALLIED))
		end)
	end)

	describe("the interceptors on a blob (order 84)", function()
		local BLOBS ---@type table<integer, table?>

		before_each(function()
			BLOBS = { [7] = {}, [8] = {} }
			world.ally.enemyam = {
				BlobByID = function(_, id)
					return BLOBS[id]
				end,
			}
		end)

		it("add up over the teams, or without one", function()
			assert.same({ 0, 0, 0 }, { signalsam:Interceptors(7) })
			signalsam:SetInterceptors(OURS, 7, 54, 1)
			signalsam:SetInterceptors(ALLIED, 7, 108, 2)
			signalsam:SetOrdered(OURS, 7, 30)
			signalsam:SetOrdered(ALLIED, 7, 40)
			assert.same({ 162, 3, 70 }, { signalsam:Interceptors(7) })
			assert.same({ 108, 2, 40 }, { signalsam:Interceptors(7, OURS) })
			assert.same({ 0, 0, 0 }, { signalsam:Interceptors(8) })
			signalsam:SetInterceptors(ALLIED, 7, 0, 0) -- its leak ends
			assert.same({ 54, 1, 70 }, { signalsam:Interceptors(7) })
		end)

		it("make no account with nothing in it", function()
			signalsam:SetInterceptors(OURS, 7, 0, 0)
			signalsam:SetOrdered(OURS, 7, 0)
			assert.is_nil(next(signalsam.LEAKED))
		end)

		it("raiders are not made for a blob that is gone, interceptors are not asked if it is", function()
			BLOBS[7] = nil
			signalsam:SetOrdered(OURS, 7, 30)
			assert.is_nil(next(signalsam.LEAKED))
			signalsam:SetInterceptors(OURS, 7, 54, 1)
			assert.same({ 54, 1, 0 }, { signalsam:Interceptors(7) })
		end)

		it("go with their blob, all of them, and only its own", function()
			for id = 7, 8 do
				signalsam:SetInterceptors(OURS, id, 54, 1)
				signalsam:SetInterceptors(ALLIED, id, 108, 2)
				signalsam:SetOrdered(OURS, id, 30)
			end
			signalsam:BlobGone(7)
			assert.same({ 0, 0, 0 }, { signalsam:Interceptors(7) })
			assert.same({ 162, 3, 30 }, { signalsam:Interceptors(8) })
		end)

		it("go with their team, only its own (order 95)", function()
			signalsam:SetInterceptors(OURS, 7, 54, 1)
			signalsam:SetOrdered(OURS, 7, 30)
			signalsam:SetInterceptors(ALLIED, 7, 108, 2)
			signalsam:SetOrdered(ALLIED, 7, 40)
			signalsam:TeamGone(ALLIED)
			assert.same({ 54, 1, 30 }, { signalsam:Interceptors(7) })
		end)
	end)

	describe("the base and the builders of a team", function()
		it("are none until the team tells them", function()
			assert.same({ 0, false }, { signalsam:BaseOf(OURS), signalsam:NearBuilder(OURS, 0, 0) })
			assert.is_nil(next(signalsam.TEAM_PLACES)) -- to ask makes nothing
			signalsam:TeamBase(OURS, 5)
			assert.same({ 5, 0 }, { signalsam:BaseOf(OURS), signalsam:BaseOf(ALLIED) })
			assert.is_false(signalsam:NearBuilder(OURS, 0, 0)) -- a base, no builders
		end)

		it("a point is near a builder within 600 elmos, the builders placed once a frame", function()
			local unit = world:place(5, "con", OURS, SgoAlly.LAND)
			unit.x, unit.z = 0, 0
			signalsam:TeamBuilder(OURS, 5, true)
			signalsam:TeamBuilder(OURS, 5, true) -- told twice: once in the list
			assert.is_true(signalsam:NearBuilder(OURS, 600, 0))
			assert.is_false(signalsam:NearBuilder(OURS, 601, 0))
			assert.is_false(signalsam:NearBuilder(ALLIED, 0, 0))
			assert.equal(1, world.positionReads[5])
			signalsam:TeamBuilder(OURS, 5, false)
			world.frame = world.frame + 1
			assert.is_false(signalsam:NearBuilder(OURS, 0, 0))
			assert.equal(1, world.positionReads[5])
		end)
	end)
end)
