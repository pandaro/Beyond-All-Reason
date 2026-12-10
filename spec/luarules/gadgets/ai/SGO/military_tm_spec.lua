---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local REACHED = 350
local GOAL_FRAMES = 5400
local SCOUT_FRAMES = 2700

describe("SGO MilitaryTM and MilitaryB", function()
	local world ---@type table
	local militarytm ---@type table
	local nextID ---@type integer

	local function cell(X, Z)
		return world.grid:GridToIndex(X, Z)
	end

	-- a blob as BlobsAM makes it: the threat that it holds against the layer G, and where
	local function newBlob(id, x, z, threat)
		return {
			id = id,
			metal = threat,
			POS = { x = x, z = z },
			KNOWN = { THREAT = { G = threat, A = 0, S = 0, W = 0 } },
			GUESS = { metal = 0 },
		}
	end

	before_each(function()
		world = SgoTeam.new({})
		SgoTeam.load(world)
		-- the modules of the ally team that MilitaryTM asks
		world.blobs, world.points, world.ages = { STATIC = {}, G = {}, A = {} }, {}, {}
		world.ai.blobsam = {
			Blobs = function(_, kind)
				return world.blobs[kind]
			end,
			BlobByID = function(_, id)
				for _, list in pairs(world.blobs) do
					for _, BLOB in ipairs(list) do
						if BLOB.id == id then
							return BLOB
						end
					end
				end
			end,
			-- a blob holds the cell of its centre
			BlobAt = function(_, kind, i)
				for _, BLOB in ipairs(world.blobs[kind]) do
					if world.grid:RawPosToIndex(BLOB.POS.x, BLOB.POS.z) == i then
						return BLOB
					end
				end
			end,
		}
		world.ai.controlam = {
			VERSION = { G = 0 },
			pointsVersion = 0,
			Points = function()
				return world.points
			end,
			Resources = function()
				return 0
			end,
			IsHostile = function()
				return false
			end,
		}
		world.ai.scoutedam = {
			Age = function(_, i)
				return world.ages[i] or 100
			end,
		}
		world.ai.mapgm.TERRAIN = {
			DEPTH = {
				Get = function()
					return 0
				end,
			},
		}
		SgoTeam.loadLabs(world)
		militarytm = SgoTeam.loadMilitary(world)
		world.DEFS[world.ids.armtank].metalCost = 80
		for _, UNIT in ipairs(world.DEFS) do
			UNIT.LAYER = "G"
		end
		nextID = 100
	end)

	-- a unit that fights, out of its lab at x, z; with its MilitaryB
	local function unit(name, x, z)
		nextID = nextID + 1
		SgoTeam.place(world, nextID, name, 1, x or 100, z or 100)
		local behaviour = SgoTeam.behaviour(world, nextID, "MilitaryB")
		return behaviour
	end

	-- n units of armpw (54 metal each), together at 100, 100
	local function army(n, name)
		local list = {}
		for k = 1, n do
			list[k] = unit(name or "armpw")
		end
		return list
	end

	local function ordersOf(command)
		local list = {}
		for _, order in ipairs(world.orders) do
			if order.commands[1] == command then
				list[#list + 1] = order
			end
		end
		return list
	end

	local function turn(frames)
		world.frame = world.frame + (frames or 11)
		militarytm:Update()
	end

	-- the FIGHT orders to x, z
	local function fightsTo(x, z)
		local count = 0
		for _, order in ipairs(ordersOf(CMD.FIGHT)) do
			count = count + ((order.params[1][1] == x and order.params[1][3] == z) and 1 or 0)
		end
		return count
	end

	local BASE_X, BASE_Z = 384, 384 -- the middle of the base: the start of the team, with no buildings

	local function lines(pattern)
		local found = {}
		for _, line in ipairs(world.echoes) do
			if string.find(line, pattern) then
				found[#found + 1] = line
			end
		end
		return found
	end

	describe("the groups", function()
		it("makes a group for every network of movement, and none for the scouts", function()
			army(2)
			unit("armtank")
			unit("armflea")
			assert.is_not_nil(militarytm.GROUPS.bot)
			assert.is_not_nil(militarytm.GROUPS.veh)
			assert.equal(2, #militarytm.GROUPS.bot.MEMBERS)
			assert.equal(1, #militarytm.GROUPS.veh.MEMBERS)
			assert.equal(1, #militarytm.SCOUTS)
			assert.equal(108, militarytm.GROUPS.bot.force)
			assert.equal(80, militarytm.GROUPS.veh.force)
		end)

		it("takes the force away, and forgets the goal, when its units die", function()
			local list = army(12)
			world.blobs.STATIC[1] = newBlob(1, 900, 600, 10)
			turn()
			assert.is_true(militarytm.GROUPS.bot.goal)
			for _, behaviour in ipairs(list) do
				behaviour:OwnerDead()
			end
			assert.equal(0, militarytm.GROUPS.bot.force)
			assert.is_false(militarytm.GROUPS.bot.goal)
			assert.equal(12, militarytm.counts.lost)
		end)
	end)

	describe("the force", function()
		it(
			"of a small group holds it at the hold point, the base without towers: the attack scores under the hold",
			function()
				army(5) -- 270
				world.blobs.STATIC[1] = newBlob(1, 900, 600, 10)
				turn()
				assert.equal(5, #world.orders)
				assert.equal(5, fightsTo(BASE_X, BASE_Z))
				assert.equal("hold", militarytm.GROUPS.bot.GOAL.kind)
				assert.equal(1, militarytm.counts.holds)
			end
		)

		it("sends the whole group with one FIGHT each to the goal when the force is enough", function()
			army(12) -- 648
			world.blobs.STATIC[1] = newBlob(1, 900, 600, 10)
			turn()
			local orders = ordersOf(CMD.FIGHT)
			assert.equal(12, #orders)
			assert.equal(900, orders[1].params[1][1])
			assert.equal(600, orders[1].params[1][3])
			assert.equal(1, militarytm.counts.attacks)
		end)

		it("gives no second order while the group goes", function()
			army(12)
			world.blobs.STATIC[1] = newBlob(1, 900, 600, 10)
			turn()
			turn()
			turn()
			assert.equal(12, #ordersOf(CMD.FIGHT))
		end)
	end)

	describe("the attack", function()
		it("chooses the weakest blob that the network reaches, if it is under ATTACK_RATIO of the force", function()
			army(12) -- 648: the limit is 453
			world.blobs.STATIC[1] = newBlob(1, 900, 100, 400) -- 0.62
			world.blobs.STATIC[2] = newBlob(2, 900, 700, 2000) -- too strong
			world.blobs.G[1] = newBlob(3, 500, 700, 100) -- 0.15
			world.blobs.G[2] = newBlob(4, 100, 700, 5) -- the weakest, but nobody gets there
			world.unreachable["100 700"] = true
			turn()
			local order = ordersOf(CMD.FIGHT)[1]
			assert.equal(500, order.params[1][1])
			assert.equal(700, order.params[1][3])
		end)

		it("attacks nothing if every blob is too strong: it holds", function()
			army(12)
			world.blobs.STATIC[1] = newBlob(1, 900, 100, 460)
			turn()
			assert.equal(12, fightsTo(BASE_X, BASE_Z))
			assert.equal(12, #ordersOf(CMD.FIGHT))
			assert.equal("hold", militarytm.GROUPS.bot.GOAL.kind)
		end)

		it("does not attack a weak blob next to a strong tower, and attacks a weak one that is alone", function()
			army(12) -- 648: the limit is 453
			world.blobs.STATIC[1] = newBlob(1, 900, 100, 10)
			world.blobs.G[1] = newBlob(2, 500, 700, 100)
			world.threat[cell(4, 1)] = 600 -- the tower, where the first blob is: under what makes it retreat
			turn()
			assert.equal(12, fightsTo(500, 700))
			assert.equal(0, fightsTo(900, 100))
		end)

		it("takes the closest by road of the blobs as weak as the best", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 300, 100, 100) -- close in a straight line, but the road goes round
			world.blobs.G[2] = newBlob(2, 900, 100, 100)
			world.paths["300 100"] = { 100, 700, 300, 700 } -- the road is 1200 elmos
			turn()
			local order = ordersOf(CMD.FIGHT)[1]
			assert.equal(900, order.params[1][1])
		end)

		it("takes the weaker blob before the closer one if they differ by more than the tie", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 300, 100, 300) -- 0.46
			world.blobs.G[2] = newBlob(2, 900, 100, 50) -- 0.08
			turn()
			assert.equal(900, ordersOf(CMD.FIGHT)[1].params[1][1])
		end)

		it("chooses another goal the turn after the blob is gone", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			assert.is_true(militarytm.GROUPS.bot.goal)
			world.blobs.G = { newBlob(2, 100, 700, 100) }
			turn()
			assert.is_false(militarytm.GROUPS.bot.goal)
			turn()
			assert.equal(100, ordersOf(CMD.FIGHT)[13].params[1][1])
			assert.equal(700, ordersOf(CMD.FIGHT)[13].params[1][3])
		end)

		it("chooses again when STEP_SHARE of the group is idle at the goal, not when it is only there", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			for _, behaviour in ipairs(list) do
				world.units[behaviour.id].x = 900 - REACHED / 2
			end
			turn()
			assert.is_true(militarytm.GROUPS.bot.goal)
			for n = 1, 9 do
				list[n]:OwnerIdle()
			end
			assert.is_true(militarytm.GROUPS.bot.goal)
			list[10]:OwnerIdle()
			assert.is_false(militarytm.GROUPS.bot.goal)
		end)

		it("chooses again when the goal takes too long", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			turn(GOAL_FRAMES + 1)
			assert.is_false(militarytm.GROUPS.bot.goal)
		end)
	end)

	describe("the defence", function()
		-- a point of ours with the threat on it
		local function point(x, z, threat, territory)
			local POINT = { POS = { x = x, z = z }, threat = threat, territory = territory or "ours" }
			world.points[#world.points + 1] = POINT
			return POINT
		end

		it("goes to the point of ours with the most threat, before attacking", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 10)
			point(500, 600, 200)
			point(300, 600, 300)
			turn()
			local order = ordersOf(CMD.FIGHT)[1]
			assert.equal(300, order.params[1][1])
			assert.equal(1, militarytm.counts.defends)
		end)

		it("does not defend under DEFEND_THREAT, or what is not ours, or what it does not reach", function()
			army(12)
			point(500, 600, 100)
			point(300, 600, 300, "enemy")
			point(100, 600, 300) -- the defence is the first intent, and it fails: the next one, hold, is taken
			world.unreachable["100 600"] = true
			world.blobs.G[1] = newBlob(1, 900, 100, 10)
			turn()
			assert.equal(12, fightsTo(BASE_X, BASE_Z)) -- the hold, at none of the points
			assert.equal(12, #ordersOf(CMD.FIGHT))
			assert.equal(0, militarytm.counts.defends)
			assert.equal("hold", militarytm.GROUPS.bot.GOAL.kind)
			turn() -- the defence it failed does not take the hold away
			assert.equal("hold", militarytm.GROUPS.bot.GOAL.kind)
		end)

		it("does not go where the threat would make it retreat at once", function()
			army(12) -- 648: it goes back over 972
			point(500, 600, 1000)
			turn()
			assert.equal(0, fightsTo(500, 600))
			assert.equal(0, militarytm.counts.defends)
		end)

		it("does not go where the group risks more than the point counts", function()
			army(12)
			point(500, 600, 200)
			world.threat[world.grid:RawPosToIndex(500, 600)] = 1000
			turn()
			assert.equal(0, militarytm.counts.defends)
		end)

		it("is over when the threat of the point is gone", function()
			army(12)
			local POINT = point(500, 600, 200)
			turn()
			assert.is_true(militarytm.GROUPS.bot.goal)
			POINT.threat = 0
			turn()
			assert.is_false(militarytm.GROUPS.bot.goal)
		end)
	end)

	describe("the intents of TacticTM", function()
		local function point(x, z, threat)
			local POINT = { POS = { x = x, z = z }, threat = threat, territory = "ours" }
			world.points[#world.points + 1] = POINT
			return POINT
		end

		it("keep the goal of an attack while a blob holds its cell, whatever its id", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			world.blobs.G = { newBlob(7, 900, 100, 100) } -- joined, or split: the same place, another id
			turn()
			assert.is_true(militarytm.GROUPS.bot.goal)
			assert.equal(1, militarytm.GROUPS.bot.GOAL.blobId)
			assert.equal(12, #ordersOf(CMD.FIGHT))
		end)

		it(
			"are left for another that beats the one of the group by more than COMMIT: the attack for the defence",
			function()
				army(12)
				world.blobs.G[1] = newBlob(1, 900, 100, 10)
				local POINT = point(500, 600, 120) -- under the defence, and it weakens the attack a little
				turn()
				assert.equal("attack", militarytm.GROUPS.bot.GOAL.kind)
				POINT.threat = 160 -- the defence is 0.12 against 0.55: not enough
				turn()
				assert.is_true(militarytm.GROUPS.bot.goal)
				POINT.threat = 300
				turn()
				assert.is_false(militarytm.GROUPS.bot.goal)
				turn()
				assert.equal("defend", militarytm.GROUPS.bot.GOAL.kind)
				assert.equal(500, ordersOf(CMD.FIGHT)[13].params[1][1])
			end
		)

		it(
			"hold a group at the base, and at a point with a tower of ours once there is one: the units that join go there",
			function()
				army(12)
				turn()
				assert.equal("hold", militarytm.GROUPS.bot.GOAL.kind)
				assert.equal(12, fightsTo(BASE_X, BASE_Z))
				local tactictm = world.ai.tactictm
				world.ai.builderstm:setFaction(world.env.FactionLists.arm, "arm")
				world.points[1] = {
					kind = "group",
					POS = { x = 900, z = 100 },
					INDEX = cell(4, 1),
					threat = 0,
					territory = "ours",
					COUNT = { ours = 1 },
				}
				world.ai.statictm.TOWERS[500] = { UNIT = world.DEFS[world.ids.armllt], x = 900, z = 200 }
				turn(31) -- the points are looked at again: the hold moves, and the group leaves the old one
				turn()
				assert.equal("hold", militarytm.GROUPS.bot.GOAL.kind)
				assert.equal(12, fightsTo(900, 100))
				unit("armpw")
				assert.equal(13, fightsTo(900, 100))
			end
		)

		it("hold until the threat around the group makes it retreat", function()
			army(12)
			turn()
			assert.equal("hold", militarytm.GROUPS.bot.GOAL.kind)
			world.threat[cell(1, 1)] = 1000
			turn()
			assert.is_true(militarytm.GROUPS.bot.retreating)
		end)

		it("are let go at a retreat, and when the group is empty", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			local GROUP = militarytm.GROUPS.bot
			assert.is_not_nil(world.ai.tactictm.CHOSEN[GROUP])
			world.threat[cell(1, 1)] = 1000
			turn()
			assert.is_nil(world.ai.tactictm.CHOSEN[GROUP])
			world.threat[cell(1, 1)] = nil
			for _, behaviour in ipairs(list) do
				world.units[behaviour.id].x = 100
			end
			turn()
			turn()
			assert.is_not_nil(world.ai.tactictm.CHOSEN[GROUP])
			for _, behaviour in ipairs(list) do
				behaviour:OwnerDead()
			end
			assert.is_nil(world.ai.tactictm.CHOSEN[GROUP])
		end)
	end)

	describe("the retreat", function()
		it("goes back to the rally point if the threat where it is grows over RETREAT_RATIO of its force", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			world.threat[cell(1, 1)] = 1000 -- over 972
			turn()
			local orders = ordersOf(CMD.MOVE)
			assert.equal(12, #orders)
			assert.equal(100, orders[1].params[1][1])
			assert.is_true(militarytm.GROUPS.bot.retreating)
			assert.is_false(militarytm.GROUPS.bot.goal)
			assert.equal(1, militarytm.counts.retreats)
		end)

		it("goes back if the threat around its goal grows", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			world.threat[cell(4, 1)] = 1000
			turn()
			assert.equal(12, #ordersOf(CMD.MOVE))
		end)

		it("stays under it", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			world.threat[cell(1, 1)] = 900
			turn()
			assert.equal(0, #ordersOf(CMD.MOVE))
		end)

		it("chooses no goal until it is back, and then it does", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			for _, behaviour in ipairs(list) do
				world.units[behaviour.id].x = 600
			end
			world.threat[cell(3, 1)] = 1000
			turn()
			assert.is_true(militarytm.GROUPS.bot.retreating)
			turn()
			assert.equal(12, #ordersOf(CMD.FIGHT))
			for _, behaviour in ipairs(list) do
				world.units[behaviour.id].x = 100
			end
			world.threat[cell(3, 1)] = nil
			turn()
			assert.is_false(militarytm.GROUPS.bot.retreating)
			turn()
			assert.equal(24, #ordersOf(CMD.FIGHT))
		end)
	end)

	describe("the way to an attack", function()
		local function moveTo(list, x, z, from, to)
			for n = from or 1, to or #list do
				world.units[list[n].id].x, world.units[list[n].id].z = x, z
			end
		end

		local function idle(list, from, to)
			for n = from, to do
				list[n]:OwnerIdle()
			end
		end

		before_each(function()
			world.blobs.G[1] = newBlob(1, 900, 100, 10)
			world.paths["900 100"] = { 300, 600, 600, 600 } -- two turns before the goal
		end)

		it(
			"as steps: MOVE to the whole group, the next turn when STEP_SHARE of it is idle there, FIGHT from the last",
			function()
				militarytm.moveMode = "steps"
				local list = army(12)
				turn()
				local moves = ordersOf(CMD.MOVE)
				assert.equal(12, #moves)
				assert.same({ 300, 10, 600 }, moves[1].params[1])
				moveTo(list, 300, 600)
				idle(list, 1, 9) -- 9 of 12, under 0.8
				assert.equal(12, #ordersOf(CMD.MOVE))
				list[10]:OwnerIdle()
				assert.equal(24, #ordersOf(CMD.MOVE))
				assert.equal(600, ordersOf(CMD.MOVE)[24].params[1][1])
				idle(list, 1, 12) -- idle at the old turn: they are not at the new one
				assert.equal(24, #ordersOf(CMD.MOVE))
				moveTo(list, 600, 600)
				idle(list, 1, 10)
				assert.equal(12, fightsTo(900, 100))
				assert.is_true(militarytm.GROUPS.bot.goal)
			end
		)

		it("as steps: a unit that joins goes to the turn of the group", function()
			militarytm.moveMode = "steps"
			army(12)
			turn()
			local late = unit("armpw", 150, 150)
			local order = world.orders[#world.orders]
			assert.equal(late.id, order.unit)
			assert.equal(CMD.MOVE, order.commands[1])
			assert.equal(300, order.params[1][1])
		end)

		it("as steps, or as an escort: one FIGHT if the path has no turn", function()
			militarytm.moveMode = "steps"
			world.paths["900 100"] = nil
			army(12)
			turn()
			assert.equal(12, fightsTo(900, 100))
			assert.equal(0, #ordersOf(CMD.MOVE))
		end)

		it("as an escort: the slowest unit leads along the turns, the others GUARD it", function()
			militarytm.moveMode = "escort"
			world.DEFS[world.ids.armwar].speed = 46.2 -- as slow as armham: armwar has more health
			local list = army(10)
			list[11] = unit("armham")
			list[12] = unit("armwar")
			turn()
			local leader = list[12]
			assert.equal(leader, militarytm.GROUPS.bot.leader)
			local queue = world.orders[1]
			assert.equal(leader.id, queue.unit)
			assert.same({ CMD.MOVE, CMD.MOVE }, queue.commands)
			assert.same({ 0, CMD.OPT_SHIFT }, queue.options)
			assert.same({ 300, 10, 600 }, queue.params[1])
			assert.same({ 600, 10, 600 }, queue.params[2])
			local guards = ordersOf(CMD.GUARD)
			assert.equal(11, #guards)
			assert.equal(leader.id, guards[1].params[1][1])
			local late = unit("armpw", 150, 150)
			assert.equal(late.id, world.orders[#world.orders].unit)
			assert.equal(12, #ordersOf(CMD.GUARD))
			assert.equal(leader.id, world.orders[#world.orders].params[1][1])
		end)

		it("as an escort: FIGHT for all once the leader is idle at the last turn", function()
			militarytm.moveMode = "escort"
			local list = army(11)
			list[12] = unit("armwar")
			turn()
			idle(list, 1, 11) -- the guards: nothing
			list[12]:OwnerIdle() -- not at the last turn
			assert.equal(0, fightsTo(900, 100))
			moveTo(list, 600, 600, 12, 12)
			list[12]:OwnerIdle()
			assert.equal(12, fightsTo(900, 100))
		end)

		it("as an escort: a dead leader is replaced, from the turn closest to the new one", function()
			militarytm.moveMode = "escort"
			local list = army(10)
			list[11] = unit("armham")
			list[12] = unit("armwar")
			turn()
			moveTo(list, 550, 600)
			list[12]:OwnerDead()
			local leader = list[11]
			assert.equal(leader, militarytm.GROUPS.bot.leader)
			local queue = world.orders[#world.orders - 10]
			assert.equal(leader.id, queue.unit)
			assert.same({ CMD.MOVE }, queue.commands)
			assert.same({ 600, 10, 600 }, queue.params[1])
			assert.equal(11 + 10, #ordersOf(CMD.GUARD))
			assert.equal(leader.id, world.orders[#world.orders].params[1][1])
		end)

		it("the mode is the place of the team among the teams of SGO of the match", function()
			local env = world.env
			env.Spring.GetTeamList = function()
				return { 0, 1, 2, 3, 4 }
			end
			env.Spring.GetTeamLuaAI = function(team)
				return (team == 0 or team == 2 or team == 3 or team == 4) and "SGO" or "BARb"
			end
			local modes = {}
			for team = 0, 4 do
				world.ai.id = team
				env.VFS.Include("luarules/gadgets/ai/SGO/military_tm.lua")
				---@diagnostic disable-next-line: call-non-callable
				local module = env.MilitaryTM()
				module.ai, module.game = world.ai, world.game
				module:Init()
				modes[#modes + 1] = module.moveMode
			end
			assert.same({ "fight", "fight", "steps", "escort", "fight" }, modes)
		end)
	end)

	describe("a unit that arrives later", function()
		it("joins the group where it is: to the goal of a group that goes", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			local late = unit("armpw")
			local orders = ordersOf(CMD.FIGHT)
			assert.equal(13, #orders)
			assert.equal(late.id, orders[13].unit)
			assert.equal(900, orders[13].params[1][1])
			assert.equal(13, #militarytm.GROUPS.bot.MEMBERS)
		end)

		it("gets no order if the group waits where it stands", function()
			army(3)
			unit("armpw")
			assert.equal(0, #world.orders)
		end)

		it("goes to the rally point if it comes from another lab", function()
			army(3)
			local other = unit("armpw", 800, 600)
			local order = world.orders[1]
			assert.equal(other.id, order.unit)
			assert.equal(CMD.MOVE, order.commands[1])
			assert.equal(100, order.params[1][1])
		end)
	end)

	describe("the scouts", function()
		it("are also the units of the army that LabsTM made for a lot of scouts", function()
			local scoutID = nextID + 1
			world.ai.labstm.PurposeOfUnit = function(_, unitID)
				return unitID == scoutID and "scout" or nil
			end
			local scout = unit("armpw")
			local other = unit("armpw")
			assert.same({ true, false }, { scout.isScout, other.isScout })
			assert.same({ scout }, militarytm.SCOUTS)
			assert.are.equal(1, #militarytm.GROUPS.bot.MEMBERS)
		end)

		it("goes to the cell seen the longest time ago", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(2, 2)] = 3000
			turn()
			assert.equal(cell(3, 2), scout.targetCell)
			local order = world.orders[1]
			assert.equal(CMD.MOVE, order.commands[1])
			assert.equal(640, order.params[1][1])
			assert.equal(384, order.params[1][3])
		end)

		it("takes the closest of the cells that nobody has seen for as long", function()
			local scout = unit("armflea", 900, 100)
			world.ages[cell(1, 3)] = 5000
			world.ages[cell(4, 3)] = 5000
			turn()
			assert.equal(cell(4, 3), scout.targetCell)
		end)

		it("skips the cells with threat or out of its reach", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(2, 3)] = 5000
			world.ages[cell(3, 3)] = 4000
			world.ages[cell(4, 3)] = 3000
			world.threat[cell(2, 3)] = 100
			world.unreachable["640 640"] = true
			turn()
			assert.equal(cell(4, 3), scout.targetCell)
		end)

		it("goes to a cell that no other scout goes to", function()
			local first = unit("armflea", 100, 100)
			local second = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(4, 3)] = 4000
			turn()
			turn()
			assert.equal(cell(3, 2), first.targetCell)
			assert.equal(cell(4, 3), second.targetCell)
		end)

		it("goes on to another cell when it arrives, and when it takes too long", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(4, 3)] = 4000
			turn()
			assert.equal(cell(3, 2), scout.targetCell)
			world.units[scout.id].x, world.units[scout.id].z = 640, 384
			world.ages[cell(3, 2)] = 0
			turn()
			assert.equal(cell(4, 3), scout.targetCell)
			assert.equal(1, militarytm.counts.scouted)
			turn(SCOUT_FRAMES + 1)
			assert.is_not_nil(scout.targetCell)
			assert.equal(3, #world.orders)
		end)

		it("leaves its cell to the others when it dies", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			turn()
			scout:OwnerDead()
			assert.is_nil(militarytm.CLAIMED[cell(3, 2)])
			assert.equal(0, #militarytm.SCOUTS)
		end)
	end)

	describe("the stats", function()
		it("are a summary of the groups, the scouts and what the team killed and lost", function()
			army(3)
			unit("armflea")
			world.frame = 1800
			militarytm:writeSummary(1800)
			assert.equal(1, #lines("%[SGO attack%] team=1 frame=1800 summary groups=bot:3 scouts=1"))
		end)
	end)
end)
