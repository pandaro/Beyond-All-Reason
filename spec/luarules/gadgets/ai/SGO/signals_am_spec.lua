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

	-- order 138, 2 (pandaro)
	it("the points destroyed stay till their team lets them go or is gone; the lines are made again", function()
		local MINE, YOURS, LAST = { team = OURS }, { team = ALLIED }, { team = ALLIED }
		local version = signalsam.commanderVersion
		signalsam:PointFalls(YOURS)
		signalsam:PointFalls(MINE)
		signalsam:PointFalls(LAST)
		assert.equal(version + 3, signalsam.commanderVersion)
		signalsam:PointOut(YOURS)
		signalsam:PointOut(YOURS) -- once
		assert.same({ version + 4, 2 }, { signalsam.commanderVersion, #signalsam.FALLEN })
		signalsam:TeamGone(ALLIED)
		assert.same({ version + 5, 1 }, { signalsam.commanderVersion, #signalsam.FALLEN })
		assert.equal(MINE, signalsam.FALLEN[1])
	end)

	-- order 138, 3 (pandaro)
	it("a gather is the same till it ends, and who has it reads how; the next one is another", function()
		local GATHER = signalsam:GatherAt(ALLIED, 0.3)
		assert.equal(GATHER, signalsam:GatherAt(ALLIED, 0.5))
		assert.same({ ALLIED, 0.5, nil }, { GATHER.team, GATHER.part, GATHER.over })
		signalsam:GatherEnds(ALLIED, "start")
		signalsam:GatherEnds(OURS, "start") -- it gathers not
		assert.same({ "start", {} }, { GATHER.over, signalsam.GATHERS })
		GATHER = signalsam:GatherAt(ALLIED, 0.1)
		assert.is_nil(GATHER.over)
		signalsam:TeamGone(ALLIED)
		assert.same({ "dead", {} }, { GATHER.over, signalsam.GATHERS })
	end)

	it("the cells of the scouts are free when they leave them or their team is gone, only its own", function()
		signalsam:ScoutTo(3, ALLIED)
		signalsam:ScoutTo(4, OURS)
		signalsam:ScoutTo(5, ALLIED)
		signalsam:ScoutOff(4, ALLIED)
		signalsam:ScoutOff(5, ALLIED)
		assert.same({ [3] = ALLIED, [4] = OURS }, signalsam.SCOUT_CELLS)
		signalsam:TeamGone(ALLIED)
		assert.same({ [4] = OURS }, signalsam.SCOUT_CELLS)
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

	it("the groups of raiders: where each is, till it is no more or its team is gone (order 112)", function()
		signalsam:GuardAt(OURS, 384, 640)
		signalsam:GuardAt(ALLIED, 100, 200)
		assert.same({ 384, 640 }, { signalsam.GUARD_X[OURS], signalsam.GUARD_Z[OURS] })
		signalsam:GuardAt(OURS, nil, nil)
		assert.is_nil(signalsam.GUARD_X[OURS])
		signalsam:GuardAt(OURS, 384, 640)
		signalsam:TeamGone(ALLIED)
		assert.same({ 384, nil }, { signalsam.GUARD_X[OURS], signalsam.GUARD_X[ALLIED] })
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
