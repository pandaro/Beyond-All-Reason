---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_interpose.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z
local INTERPOSE_RADIUS = 1500
local INTERPOSE_MARGIN = 100

describe("SGO military_interpose", function()
	local CIRCLE = 800 -- the circle of every squad here (MilitaryTM:Circle), but where a test sets another
	local function circle()
		return CIRCLE
	end
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table
	local SQUAD, list ---@type table, table
	local KIND ---@type table the version of the blobs of the ground

	-- an enemy blob of the ground at x, z
	local function enemy(id, x, z)
		local BLOB = M.newBlob(id, x, z, 50)
		world.blobs.G[#world.blobs.G + 1] = BLOB
		return BLOB
	end

	local function look() -- the blobs of the ground changed: the interpositions are looked at
		KIND.frame = KIND.frame + 1
		M.nextTurn()
		militarytm:Interpose(world.frame)
	end

	-- a garrison of 2 armpw arrived at the base; our things: the base centre
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		militarytm.Circle = circle
		world.ai.placementtm.leastGround = 100
		list = M.army(2)
		M.atHold(list)
		M.turn()
		SQUAD = M.squadOf(list[1])
		KIND = { frame = 1 }
		world.ai.blobsam.KINDS = { G = KIND }
		M.nextTurn()
	end)

	describe("our things", function()
		it(
			"lookStuff: the buildings of the register by name, the builders, the base centre; not a unit gone",
			function()
				SgoTeam.place(world, 600, "armmex", 1, 700, 100)
				SgoTeam.place(world, 603, "armmex", 1, 900, 100, SgoTeam.ENEMY_TEAM) -- not of the team
				world.ai.builderstm.BUILDERS[601] = true
				SgoTeam.place(world, 601, "armck", 1, 100, 700)
				world.ai.builderstm.BUILDERS[602] = true -- not placed
				militarytm:lookStuff()
				local LIST = {}
				for n = 1, militarytm.stuffCount do
					LIST[n] = { militarytm.STUFF_X[n], militarytm.STUFF_Z[n], militarytm.STUFF_WHAT[n] }
				end
				assert.same({ { 700, 100, "armmex" }, { 100, 700, "builder" }, { BASE_X, BASE_Z, "base" } }, LIST)
			end
		)

		it("stuffNear: the closest within INTERPOSE_RADIUS and the radius of the blob", function()
			militarytm:lookStuff()
			assert.equal(1, militarytm:stuffNear(BASE_X + INTERPOSE_RADIUS, BASE_Z, 0))
			assert.is_nil(militarytm:stuffNear(BASE_X + INTERPOSE_RADIUS + 10, BASE_Z, 0))
			assert.equal(1, militarytm:stuffNear(BASE_X + INTERPOSE_RADIUS + 10, BASE_Z, 10))
		end)
	end)

	describe("the garrison that may stand between", function()
		it("mayInterpose: a garrison at its anchor, free, not chasing nor standing, with units and no order", function()
			assert.is_true(militarytm:mayInterpose(SQUAD))
			for _, CHANGE in ipairs({ { "arrived", false }, { "engaged", 5 }, { "chase", true }, { "interpose", 3 } }) do
				local key, value = CHANGE[1], CHANGE[2]
				local before = SQUAD[key]
				SQUAD[key] = value
				assert.is_false(militarytm:mayInterpose(SQUAD), key)
				SQUAD[key] = before
			end
			SQUAD.GOAL.hold = false
			assert.is_false(militarytm:mayInterpose(SQUAD))
			SQUAD.GOAL.hold = true
			militarytm.squadstm:Order(SQUAD, CMD.FIGHT, BASE_X, BASE_Z, 0)
			assert.is_false(militarytm:mayInterpose(SQUAD))
		end)

		it(
			"interposePoint: from the thing toward the blob, at its range and INTERPOSE_MARGIN, half way at most",
			function()
				militarytm:lookStuff()
				local far = militarytm:squadRange(SQUAD) + INTERPOSE_MARGIN
				local BLOB = enemy(1, BASE_X + 2000, BASE_Z)
				assert.same({ BASE_X + far, BASE_Z }, { militarytm:interposePoint(SQUAD, BLOB, 1) })
				BLOB.POS.x = BASE_X + far
				assert.same({ BASE_X + far / 2, BASE_Z }, { militarytm:interposePoint(SQUAD, BLOB, 1) })
				BLOB.POS.x = BASE_X
				assert.same({ BASE_X, BASE_Z }, { militarytm:interposePoint(SQUAD, BLOB, 1) })
			end
		)

		it("blobEngaged: a squad of ours engaged with the blob in its fight", function()
			local BLOB = enemy(1, BASE_X, BASE_Z + 100)
			assert.is_false(militarytm:blobEngaged(BLOB))
			SQUAD.engaged = world.frame
			assert.is_true(militarytm:blobEngaged(BLOB))
			BLOB.POS.z = BASE_Z + CIRCLE + 1
			assert.is_false(militarytm:blobEngaged(BLOB))
		end)
	end)

	describe("Interpose", function()
		it("looks only when the blobs of the ground changed", function()
			enemy(1, BASE_X, BASE_Z + 300)
			militarytm:Interpose(world.frame) -- the frame of the blobs is new for it
			assert.equal(1, SQUAD.interpose)
			SQUAD.interpose = false
			militarytm:Interpose(world.frame)
			assert.is_false(SQUAD.interpose)
		end)

		it("the closest garrison that reaches the blob stands for it, FIGHT to the place", function()
			enemy(7, BASE_X, BASE_Z + 300)
			local mark = #world.orders
			look()
			local x, z = militarytm:interposePoint(SQUAD, world.blobs.G[1], militarytm.stuffCount)
			assert.same({ 7, x, z, 1 }, { SQUAD.interpose, SQUAD.interX, SQUAD.interZ, militarytm.counts.interposed })
			assert.same({ 7, 50, "base", false }, {
				SQUAD.LOG.INTERPOSE.blob,
				SQUAD.LOG.INTERPOSE.metal,
				SQUAD.LOG.INTERPOSE.what,
				SQUAD.LOG.INTERPOSE.engaged,
			})
			assert.equal(2, #world.orders - mark)
			assert.equal(SQUAD, militarytm.INTERPOSED[7])
		end)

		it("none for a blob engaged, far from our things, or that no garrison reaches", function()
			enemy(7, BASE_X, BASE_Z + 300)
			world.unreachable[BASE_X .. " " .. (BASE_Z + 300)] = true
			look()
			assert.is_false(SQUAD.interpose)
			world.blobs.G = {}
			enemy(8, BASE_X + INTERPOSE_RADIUS + 1, BASE_Z)
			look()
			assert.is_false(SQUAD.interpose)
		end)
	end)

	describe("on", function()
		before_each(function()
			world.env.DebugGM.BLACKBOX = true
			enemy(7, BASE_X, BASE_Z + 300)
			look()
			assert.equal(7, SQUAD.interpose)
		end)

		it("follows its blob when the place moved beyond REACHED, not while engaged", function()
			world.env.MilitaryTM.REACHED = 100 -- the map is small
			local mark = #world.orders
			world.blobs.G[1].POS.x = BASE_X + 50
			look()
			assert.equal(mark, #world.orders)
			world.blobs.G[1].POS.x, world.blobs.G[1].POS.z = BASE_X, BASE_Z - 300 -- the place goes to the other side
			SQUAD.engaged = world.frame
			look()
			assert.equal(mark, #world.orders)
			SQUAD.engaged = false
			look()
			assert.equal(mark + 2, #world.orders)
			assert.equal(BASE_Z - 150, SQUAD.interZ) -- half way
		end)

		it("ends when the blob is gone, back to the anchor, with its line", function()
			world.blobs.G = {}
			look()
			assert.same({ false, 1 }, { SQUAD.interpose, militarytm.INTERPOSE_ENDS.gone })
			local last = world.orders[#world.orders]
			assert.same({ CMD.FIGHT, BASE_X, BASE_Z }, { last.commands[1], last.params[1][1], last.params[1][3] })
			assert.equal(
				1,
				#M.lines(" interpose squad=%d+ blob=7 metal=50 what=base units=2 force=108 .* engaged=0 how=gone$")
			)
		end)

		it("ends far when the blob is no longer near our things; engaged, it stays where it is", function()
			world.blobs.G[1].POS.x = BASE_X + INTERPOSE_RADIUS + 1
			SQUAD.engaged = world.frame
			local mark = #world.orders
			look()
			assert.same({ false, 1, mark }, { SQUAD.interpose, militarytm.INTERPOSE_ENDS.far, #world.orders })
			militarytm:endInterpose(SQUAD, "over", world.frame) -- no more: it ended
			assert.is_nil(militarytm.INTERPOSE_ENDS.over)
		end)
	end)
end)
