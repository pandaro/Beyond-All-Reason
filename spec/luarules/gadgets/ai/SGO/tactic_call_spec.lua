---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- tactic_call.lua (order 90, 5): a building ordered beyond the line calls the push there. Our line at z 500, the enemy
-- toward +z; on the line up to z 650 (LINE_MOVE); the army on it, at 600, 500
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

describe("SGO tactic_call", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm, tactictm, buildingstm, builderstm ---@type table, table, table, table, table
	local list, LINE, builder ---@type table[], table, table
	local estimate, bold, t2, frame ---@type number, number, number, integer
	local PUSHABLE ---@type integer[] the free spots of a push, that nobody called

	local function newBuilder(name)
		local id = M.newID()
		SgoTeam.place(world, id, name or "armck", 1, 600, 400)
		local other = SgoTeam.arrived(world, id)
		other:Wait()
		return other
	end

	local function mex(who, x, z)
		who:Build("mex", -9, world.ids.armmex, x, z)
	end

	local function turn() -- a turn of the army: the push looked at, then the choices
		frame = frame + 30
		world.frame = frame
		tactictm:pushKeep()
		tactictm:armyTurn(frame)
	end

	local function caller(T) -- the builder that called the target
		return T and T.call and T.call.id
	end

	local function gathering()
		return tactictm.phase == "gather" and caller(tactictm.GATHER)
	end

	-- the building is finished: its card in the register, its builder with no job
	local function built(who, name, x, z)
		SgoTeam.place(world, M.newID(), name, 1, x, z)
		who:Wait()
	end

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		world.ages = setmetatable({}, {
			__index = function()
				return 0
			end,
		}) -- seen now, trust 1
		tactictm, buildingstm, builderstm = world.ai.tactictm, world.ai.buildingstm, world.ai.builderstm
		estimate, bold, t2, frame, PUSHABLE = 0.9, 0.5, 0, 0, {} -- holdRatio 0.5
		list = M.army(4)
		M.moveTo(list, 600, 500)
		tactictm.wayX, tactictm.wayZ = 0, 1
		tactictm.Ahead = function(_, _, z)
			return z - 500
		end
		tactictm.ClosestFront = function()
			return 600, 500, 0
		end
		world.ai.alliesam.Base = function()
			return 300, 300
		end
		buildingstm.SPOTS, buildingstm.SPOT_STATE = { [5] = { x = 300, z = 700 } }, { [5] = 0 }
		buildingstm.SpotAt = function()
			return 300, 700
		end
		buildingstm.OpenSpots = function(_, _, _, _, OUT)
			OUT[1] = PUSHABLE[1]
			return #PUSHABLE
		end
		buildingstm.OpenGeos = function()
			return 0
		end
		tactictm.enemyX, tactictm.enemyZ = 600, 1500
		tactictm.BehindLine = function(_, _, z) -- nothing past it but the spot and the calls
			return #PUSHABLE == 0 or z < 500
		end
		militarytm.Estimate = function()
			return estimate
		end
		local labstm = world.ai.labstm
		local Input = labstm.Input
		labstm.Input = function(self, name, ...)
			return name == "t2Building" and t2 or Input(self, name, ...)
		end
		builderstm.FACTION = { builder = "armck", mex = "armmex" }
		world.ai.controlam.BoldNow = function()
			return bold
		end
		world.ai.controlam.Advance = function()
			return 0.5
		end
		world.ai.controlam.LocalRatio = function(_, _, z, _, force) -- nobody where the army is
			return z == 500 and math.huge or estimate, force, 0
		end
		builder = newBuilder()
		LINE = { anchor = 0, count = 4, x = 600, z = 500, force = 400, reach = 300, MEMBERS = {}, fighting = false }
		LINE.killedAll, LINE.lostAll, LINE.fightId, LINE.SEEN = 0, 0, 0, {}
		LINE.foeKilled, LINE.foeLost, LINE.FOES = 0, 0, {}
		for n = 1, 4 do
			list[n].post = 0
			LINE.MEMBERS[n] = list[n]
		end
		militarytm.LINES = { [0] = LINE }
		militarytm.linePlaces = function() end
		militarytm.newPlaces = function() end
		militarytm.armyMetal = function()
			return 400
		end
		world.env.DebugGM.BLACKBOX = true
	end)

	it("an extractor ordered beyond the line: the army gathers there, its count under twice holdRatio too", function()
		M.moveTo(list, 100, 100) -- far from the gather point
		mex(builder, 600, 700)
		assert.is_true(builder.beyond)
		turn()
		assert.same({ 600, 500 }, { tactictm.gatherX, tactictm.gatherZ })
		assert.same({ 600, 700, builder.id }, { tactictm.GATHER.x, tactictm.GATHER.z, gathering() })
		assert.is_false(tactictm:PushBuilds()) -- no expander with it
		assert.equal(1, #M.lines("push spot=0 x=600 z=700 event=gather .* call=" .. builder.id))
		local CALL = "pushcall event=call unit=" .. builder.id .. " job=mex def=armmex x=600 z=700 depth=200 why=%-"
		assert.equal(1, #M.lines(CALL))
		M.moveTo(list, 600, 500)
		turn()
		assert.same({ "advance", builder.id }, { tactictm:State(), caller(tactictm.PUSH) })
		assert.equal(1, #M.lines("pushcall event=taken unit=" .. builder.id))
		turn()
		assert.equal(2, #M.lines(" pushcall ")) -- at a change only
	end)

	it("goes before a target of the vote", function()
		PUSHABLE, estimate = { 5 }, 1.2 -- over StartAt
		builderstm.pushExpanderID = builder.id
		M.moveTo(list, 100, 100)
		turn()
		assert.same({ 300, nil }, { tactictm.GATHER.x, caller(tactictm.GATHER) }) -- nobody called
		mex(builder, 600, 700)
		turn() -- the gather goes over to the call
		assert.same({ 600, builder.id }, { tactictm.GATHER.x, gathering() })
	end)

	it("behind the line, on it or without a line nobody calls; a help neither", function()
		mex(builder, 600, 640)
		assert.is_false(builder.beyond)
		turn()
		assert.not_equal("gather", tactictm.phase)
		tactictm.Ahead = function()
			return nil
		end
		mex(builder, 600, 900)
		assert.is_false(builder.beyond)
		tactictm.Ahead = function(_, _, z)
			return z - 500
		end
		local id = M.newID()
		SgoTeam.place(world, id, "armmex", 1, 600, 900)
		builder:Assist(id)
		assert.is_false(builder.beyond)
		turn()
		assert.not_equal("gather", tactictm.phase)
		assert.equal(0, #M.lines(" pushcall "))
	end)

	it("the army back: no push, and the builder goes on; the reason once", function()
		tactictm.behind = true
		world.orders = {}
		mex(builder, 600, 700)
		turn()
		turn()
		assert.same({ "back" }, { tactictm:State() })
		assert.not_equal("gather", tactictm.phase)
		assert.same({ 1, "mex" }, { #world.orders, builder.job })
		assert.equal(1, #M.lines("pushcall event=call .* why=back"))
		tactictm.behind, t2 = false, 1
		turn()
		assert.not_equal("gather", tactictm.phase)
		assert.equal(1, #M.lines("pushcall event=call .* why=t2"))
		t2 = 0
		turn()
		assert.equal(builder.id, caller(tactictm.PUSH))
	end)

	it("its builder dead, fled or with another job: the push ends", function()
		for _, case in ipairs({ "dead", "fled", "job" }) do
			local other = newBuilder()
			mex(other, 600, 700)
			tactictm.phase = "line"
			turn()
			assert.equal(other.id, caller(tactictm.PUSH))
			if case == "dead" then
				builderstm:Remove(other)
			elseif case == "fled" then
				SgoTeam.fled(world, other.id, true) -- as BuildersTM:leave
				builderstm:release(other)
			else
				mex(other, 600, 400)
			end
			turn()
			assert.is_nil(tactictm.PUSH)
			assert.is_false(tactictm:Out())
			assert.equal(1, #M.lines("pushcall event=drop unit=" .. other.id .. " .* end=" .. case))
		end
		assert.equal(3, #M.lines("event=nobuilder .* end=nobuilder"))
	end)

	it("ends when the extractor and its tower are finished", function()
		mex(builder, 600, 700)
		builder.pairNext, builder.pairX, builder.pairZ, builder.pairID = "tower", 600, 700, false
		builder.pairDef, builder.pairJob = world.ids.armmex, "mex"
		turn()
		assert.equal(builder.id, caller(tactictm.PUSH))
		SgoTeam.place(world, 900, "armmex", 1, 600, 700)
		builder:Build("defence", 7, world.ids.armllt, 640, 720) -- the tower of the pair
		builder.need, builder.pairNext, builder.pairID = "pairTower", nil, 900
		turn()
		assert.equal(builder.id, caller(tactictm.PUSH))
		assert.equal(1, #tactictm.BUILD_CALLS)
		built(builder, "armllt", 640, 720)
		turn()
		assert.is_nil(tactictm.PUSH)
		assert.equal(1, #M.lines("event=done .* call=" .. builder.id .. " end=finished"))
		assert.equal(1, #M.lines("pushcall event=drop .* end=done"))
	end)

	it("the tower first: the call is of the extractor", function()
		builder.pairX, builder.pairZ, builder.pairDef, builder.pairJob = 600, 700, world.ids.armmex, "mex"
		builder:Build("defence", 7, world.ids.armllt, 640, 720)
		builder.need, builder.pairNext, builder.pairID = "pairTower", "mex", false
		turn()
		assert.same({ 600, 700, "mex" }, { tactictm.PUSH.x, tactictm.PUSH.z, tactictm.PUSH.call.job })
		builder.pairNext = nil
		mex(builder, 600, 700)
		turn()
		assert.equal(1, #tactictm.BUILD_CALLS)
		assert.equal(builder.id, caller(tactictm.PUSH))
	end)

	it("two calls: one at a time, the second after the end of the first", function()
		local other = newBuilder()
		mex(builder, 600, 700)
		mex(other, 900, 700)
		turn()
		local first = tactictm.PUSH.call.id == builder.id and builder or other
		local second = first == builder and other or builder
		assert.equal(first.id, caller(tactictm.PUSH))
		assert.equal(1, #M.lines("pushcall event=call unit=" .. second.id .. " .* why=busy"))
		built(first, "armmex", first.x, first.z)
		turn()
		assert.equal(second.id, caller(tactictm.PUSH))
	end)

	it("a push going is not left: the call waits for its end, arrived too", function()
		PUSHABLE, estimate = { 5 }, 1.2
		builderstm.pushExpanderID = builder.id
		turn()
		assert.same({ 300, "advance" }, { tactictm.PUSH.x, tactictm:State() })
		mex(builder, 600, 700)
		tactictm.phase = "arrive"
		turn()
		assert.equal(300, tactictm.PUSH.x)
		assert.equal(1, #M.lines("pushcall event=call .* why=busy"))
		tactictm:pushEnd(LINE, "done", frame, 1)
		turn()
		assert.equal(builder.id, caller(tactictm.PUSH))
		tactictm.phase = "arrive" -- and the one called is not left for a target of the vote
		turn()
		assert.equal(builder.id, caller(tactictm.PUSH))
	end)

	it("its count at the target under holdRatio: it ends, and the same order does not call again", function()
		mex(builder, 600, 700)
		turn()
		estimate = 0.4
		turn()
		assert.is_nil(tactictm.PUSH)
		estimate, tactictm.phase, tactictm.behind = 0.9, "line", false
		turn()
		assert.is_nil(tactictm.PUSH)
		assert.not_equal("gather", tactictm.phase)
		builder:Wait()
		turn()
		mex(builder, 600, 700) -- a new order calls
		turn()
		assert.equal(builder.id, caller(tactictm.PUSH))
	end)

	it("the commander with a building beyond the line does not leave it to follow the push", function()
		local commander = newBuilder("armcom")
		commander.CARD.step = 2
		world.ai.commandertm.MayPush = function()
			return true
		end
		mex(commander, 600, 700)
		commander:pushTurn(1)
		assert.same({ "mex", false }, { commander.job, commander.CARD.pushing })
		mex(commander, 600, 400)
		commander:pushTurn(2)
		assert.is_true(commander.CARD.pushing)
	end)
end)
