---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local REACHED = 350
local TIMEOUT_MARGIN = 300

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
		world.ai.statictm.leastGround = 40 -- a raider of the enemy: the least that a defense needs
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

	local function moveTo(list, x, z, from, to)
		for n = from or 1, to or #list do
			world.units[list[n].id].x, world.units[list[n].id].z = x, z
		end
	end

	local function idle(list, from, to)
		for n = from or 1, to or #list do
			list[n]:OwnerIdle()
		end
	end

	local BASE_X, BASE_Z = 384, 384 -- the middle of the base: the start of the team, with no buildings: the hold point

	-- the units at the hold point, idle there: their squad has arrived, and picks again at its next turn
	local function atHold(list)
		moveTo(list, BASE_X, BASE_Z)
		idle(list)
	end

	-- a point of ours with the threat on it
	local function point(x, z, threat, territory)
		local POINT = { POS = { x = x, z = z }, threat = threat, territory = territory or "ours" }
		world.points[#world.points + 1] = POINT
		return POINT
	end

	local function squadOf(behaviour)
		return behaviour.squad
	end

	local function lines(pattern)
		local found = {}
		for _, line in ipairs(world.echoes) do
			if string.find(line, pattern) then
				found[#found + 1] = line
			end
		end
		return found
	end

	describe("the options of TacticTM", function()
		it("are the family military, that the files of the missions add, with their inputs", function()
			local names = {}
			for _, RECORD in ipairs(world.ai.tactictm.FAMILIES.military) do
				names[#names + 1] = RECORD.name
			end
			table.sort(names)
			assert.same({ "military:attack", "military:defense" }, names)
			for _, input in ipairs({ "armyForce", "attackRatio", "defendRatio" }) do
				assert.is_function(world.ai.tactictm.INPUTS[input])
			end
		end)

		it("are not added twice when the files of the missions are loaded again", function()
			world.env.VFS.Include("luarules/gadgets/ai/SGO/military_tm.lua")
			local count = 0
			for _, RECORD in ipairs(world.ai.tactictm.INTENTS) do
				count = count + (RECORD.family == "military" and 1 or 0)
			end
			assert.equal(2, count)
		end)
	end)

	describe("the squads", function()
		it("form at the rally point, one for every network of movement, and none for the scouts", function()
			world.ai.statictm.leastGround = 1000 -- no squad takes a mission: they stay forming
			army(2)
			local tank = unit("armtank")
			unit("armflea")
			local bot = militarytm.FORMING.bot
			assert.same({ "forming", 2, 108 }, { bot.state, #bot.MEMBERS, bot.force })
			assert.same({ "forming", 80 }, { militarytm.FORMING.veh.state, squadOf(tank).force })
			assert.equal(1, #militarytm.SCOUTS)
			assert.equal(0, #world.orders)
		end)

		it("take a mission as soon as the force is enough: then the units that come make a new squad", function()
			world.ai.statictm.leastGround = 100
			local first = unit("armpw")
			assert.equal("forming", squadOf(first).state)
			local second = unit("armpw") -- 108: over the raider
			local SQUAD = squadOf(first)
			assert.same({ "active", "defense", true }, { SQUAD.state, SQUAD.MISSION.name, SQUAD.GOAL.hold })
			assert.equal(2, fightsTo(BASE_X, BASE_Z))
			assert.equal(SQUAD, squadOf(second))
			assert.is_nil(militarytm.FORMING.bot)
			local third = unit("armpw", 900, 600) -- from another lab: to the rally point, then to the hold
			assert.equal(CMD.MOVE, world.orders[#world.orders - 1].commands[1])
			assert.equal(SQUAD, squadOf(third)) -- it took the hold: it joined the squad there
			world.ai.statictm.leastGround = 1000 -- a squad that forms now does not take the hold, nor joins the one there
			local fourth = unit("armpw")
			assert.same({ "forming", 1 }, { squadOf(fourth).state, #squadOf(fourth).MEMBERS })
			assert.same({ 2, "active", 3 }, { #militarytm.SQUADS, SQUAD.state, #SQUAD.MEMBERS })
		end)

		it("that take the same anchor of a defense join the squad there", function()
			local list = army(12)
			assert.equal(squadOf(list[1]), squadOf(list[12]))
			assert.equal(1, #militarytm.SQUADS)
			assert.equal(648, squadOf(list[1]).force)
			assert.equal(12, fightsTo(BASE_X, BASE_Z))
		end)

		it("lose the force when their units die, and are gone with the last one", function()
			local list = army(3)
			local SQUAD = squadOf(list[1])
			list[1]:OwnerDead()
			assert.equal(108, SQUAD.force)
			list[2]:OwnerDead()
			list[3]:OwnerDead()
			assert.equal(0, #militarytm.SQUADS)
			assert.is_true(SQUAD.gone)
			assert.is_nil(world.ai.tactictm.CHOSEN[SQUAD])
			assert.equal(3, militarytm.counts.lost)
			assert.equal(1, militarytm.ENDED.dead)
		end)

		it("go forming → active → retreating → forming", function()
			local list = army(12)
			local SQUAD = squadOf(list[1])
			assert.equal("active", SQUAD.state)
			world.threat[cell(1, 1)] = 1000 -- over 1.5 × 648 where it is
			turn()
			assert.equal("retreating", SQUAD.state)
			assert.equal(12, #ordersOf(CMD.MOVE))
			assert.equal(100, ordersOf(CMD.MOVE)[1].params[1][1])
			world.threat[cell(1, 1)] = nil
			idle(list, 1, 9) -- under STEP_SHARE
			assert.equal("retreating", SQUAD.state)
			idle(list, 10, 10)
			assert.equal("forming", SQUAD.state)
			assert.equal(SQUAD, militarytm.FORMING.bot)
			turn()
			assert.equal("active", SQUAD.state)
			assert.equal(24, fightsTo(BASE_X, BASE_Z))
		end)

		it("join, back at the rally point, the squad that forms there", function()
			world.ai.statictm.leastGround = 100
			local list = army(4)
			local SQUAD = squadOf(list[1])
			world.ai.statictm.leastGround = 1000 -- the one that forms now stays so
			local late = unit("armpw")
			local FORMING = squadOf(late)
			assert.equal("forming", FORMING.state)
			world.threat[cell(1, 1)] = 1000
			turn()
			assert.equal("retreating", SQUAD.state)
			idle(list)
			assert.is_true(SQUAD.gone)
			assert.equal(5, #FORMING.MEMBERS)
			assert.equal(FORMING, squadOf(list[1]))
		end)
	end)

	describe("the attack", function()
		it("is taken at the hold point once the force is enough: the whole squad, one FIGHT each", function()
			local list = army(12) -- 648
			world.blobs.STATIC[1] = newBlob(1, 900, 600, 10)
			turn()
			assert.equal(0, fightsTo(900, 600)) -- on the way to the hold point, it keeps it
			atHold(list)
			turn()
			assert.equal(12, fightsTo(900, 600))
			local SQUAD = squadOf(list[1])
			assert.same({ "active", "attack" }, { SQUAD.state, SQUAD.MISSION.name })
		end)

		it("is not taken by a small squad: it holds", function()
			local list = army(5) -- 270
			world.blobs.STATIC[1] = newBlob(1, 900, 600, 10)
			atHold(list)
			turn()
			assert.equal(0, fightsTo(900, 600))
			assert.is_true(squadOf(list[1]).GOAL.hold)
		end)

		it("chooses the weakest blob that the network reaches, if it is under ATTACK_RATIO of the force", function()
			local list = army(12) -- 648: the limit is 453
			world.blobs.STATIC[1] = newBlob(1, 900, 100, 400) -- 0.62
			world.blobs.STATIC[2] = newBlob(2, 900, 700, 2000) -- too strong
			world.blobs.G[1] = newBlob(3, 500, 700, 100) -- 0.15
			world.blobs.G[2] = newBlob(4, 100, 700, 5) -- the weakest, but nobody gets there
			world.unreachable["100 700"] = true
			atHold(list)
			turn()
			assert.equal(12, fightsTo(500, 700))
		end)

		it("attacks nothing if every blob is too strong", function()
			local list = army(12)
			world.blobs.STATIC[1] = newBlob(1, 900, 100, 460)
			atHold(list)
			turn()
			assert.equal(0, fightsTo(900, 100))
			assert.is_true(squadOf(list[1]).GOAL.hold)
		end)

		it("does not attack a weak blob next to a strong tower, and attacks a weak one that is alone", function()
			local list = army(12)
			world.blobs.STATIC[1] = newBlob(1, 900, 100, 10)
			world.blobs.G[1] = newBlob(2, 500, 700, 100)
			world.threat[cell(4, 1)] = 600 -- the tower, where the first blob is: under what makes it retreat
			atHold(list)
			turn()
			assert.equal(12, fightsTo(500, 700))
			assert.equal(0, fightsTo(900, 100))
		end)

		it("takes the closest by road of the blobs as weak as the best", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 300, 100, 100) -- close in a straight line, but the road goes round
			world.blobs.G[2] = newBlob(2, 900, 100, 100)
			world.paths["300 100"] = { 100, 700, 300, 700 }
			atHold(list)
			turn()
			assert.equal(12, fightsTo(900, 100))
		end)

		it("takes the weaker blob before the closer one if they differ by more than the tie", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 300, 100, 300) -- 0.46
			world.blobs.G[2] = newBlob(2, 900, 100, 50) -- 0.08
			atHold(list)
			turn()
			assert.equal(12, fightsTo(900, 100))
		end)

		it("keeps its goal on the way, while a blob holds its cell, whatever its id", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			atHold(list)
			turn()
			world.blobs.G = { newBlob(7, 900, 100, 100), newBlob(8, 500, 700, 1) } -- another, much weaker
			point(500, 600, 300) -- and a point to defend
			turn()
			turn()
			local SQUAD = squadOf(list[1])
			assert.same({ "attack", 1 }, { SQUAD.MISSION.name, SQUAD.GOAL.blobId })
			assert.equal(12, fightsTo(900, 100))
			assert.equal(24, #ordersOf(CMD.FIGHT))
		end)

		it("is over the turn after the blob is gone: the squad picks again from where it is", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			atHold(list)
			turn()
			local over = militarytm.ENDED.over -- the hold was over when the attack was taken
			world.blobs.G = { newBlob(2, 100, 700, 100) }
			turn()
			assert.equal(12, fightsTo(100, 700))
			assert.equal(over + 1, militarytm.ENDED.over)
		end)

		it("is over when STEP_SHARE of the squad is idle at the goal, not when it is only there", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			atHold(list)
			turn()
			local SQUAD = squadOf(list[1])
			local over = militarytm.ENDED.over
			moveTo(list, 900 - REACHED / 2, 100)
			turn()
			assert.equal("attack", SQUAD.MISSION.name)
			idle(list, 1, 9)
			assert.equal("attack", SQUAD.MISSION.name)
			list[10]:OwnerIdle()
			assert.equal(1, militarytm.ARRIVED.attack)
			assert.equal(over + 1, militarytm.ENDED.over)
		end)
	end)

	describe("the timeout", function()
		it("is in every order of a squad: the road over the speed of the slowest unit, twice, and a margin", function()
			army(2)
			unit("armham") -- 46.2 elmos a second
			local order = ordersOf(CMD.FIGHT)[3]
			local road = math.sqrt(2 * 284 * 284)
			assert.equal(world.frame + math.floor(road / 46.2 * 30 * 2) + TIMEOUT_MARGIN, order.timeout)
		end)

		it("ends a trip that has not arrived when its order is dropped: the squad goes back", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			atHold(list)
			turn()
			local SQUAD = squadOf(list[1])
			local timeout = ordersOf(CMD.FIGHT)[13].timeout
			turn(timeout - world.frame - 1)
			assert.equal("attack", SQUAD.MISSION.name)
			turn(1)
			assert.same({ "retreating", false }, { SQUAD.state, SQUAD.MISSION })
			assert.equal(1, militarytm.ENDED.timeout)
			assert.equal(12, #ordersOf(CMD.MOVE))
		end)

		it("does not end a defense that has arrived", function()
			local list = army(12)
			atHold(list)
			turn(5000)
			local SQUAD = squadOf(list[1])
			assert.same({ "active", true }, { SQUAD.state, SQUAD.GOAL.hold })
			assert.equal(0, militarytm.ENDED.timeout)
		end)
	end)

	describe("the defense", function()
		it("goes to the point of ours with the most threat, before attacking", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 10)
			point(500, 600, 200)
			point(300, 600, 300)
			atHold(list)
			turn()
			assert.equal(12, fightsTo(300, 600))
			assert.is_false(squadOf(list[1]).GOAL.hold)
		end)

		it("does not defend under DEFEND_THREAT, or what is not ours, or what it does not reach", function()
			local list = army(12)
			point(500, 600, 100)
			point(300, 600, 300, "enemy")
			point(100, 600, 300)
			world.unreachable["100 600"] = true
			atHold(list)
			turn()
			assert.equal(12, #ordersOf(CMD.FIGHT)) -- the hold, at none of the points
			assert.is_true(squadOf(list[1]).GOAL.hold)
		end)

		it("does not go where the threat would make it retreat at once, or where it risks more", function()
			local list = army(12) -- 648: it goes back over 972
			point(500, 600, 1000)
			point(700, 600, 200)
			world.threat[world.grid:RawPosToIndex(700, 600)] = 1000
			atHold(list)
			turn()
			assert.equal(0, fightsTo(500, 600))
			assert.equal(0, fightsTo(700, 600))
		end)

		it("does not end at the arrival, but when the threat of the point is gone", function()
			local list = army(12)
			local POINT = point(500, 600, 200)
			atHold(list)
			turn()
			local SQUAD = squadOf(list[1])
			local over = militarytm.ENDED.over
			moveTo(list, 500, 600)
			idle(list)
			assert.is_true(SQUAD.arrived)
			turn()
			turn()
			assert.same({ "defense", false }, { SQUAD.MISSION.name, SQUAD.GOAL.hold })
			assert.equal(12, fightsTo(500, 600))
			POINT.threat = 100
			turn()
			assert.equal(over + 1, militarytm.ENDED.over)
			assert.is_true(SQUAD.GOAL.hold) -- it picked again: the hold
			assert.equal(24, fightsTo(BASE_X, BASE_Z))
		end)

		it("at the hold point picks again once there, and holds while nothing is better", function()
			local list = army(12)
			turn()
			turn()
			assert.equal(12, #ordersOf(CMD.FIGHT))
			atHold(list)
			turn()
			turn()
			assert.equal(12, #ordersOf(CMD.FIGHT))
			assert.equal(0, militarytm.ENDED.over)
		end)

		it("holds at a point with a tower of ours once there is one", function()
			local list = army(12)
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
			turn(31) -- the points are looked at again: the hold moves, and the squad leaves the old one
			turn()
			assert.equal(12, fightsTo(900, 100))
			unit("armpw")
			assert.equal(13, fightsTo(900, 100))
		end)
	end)

	describe("the urgent defense of the base", function()
		it("takes the closest active squad that reaches the base, whatever it does", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			atHold(list)
			turn()
			local SQUAD = squadOf(list[1])
			assert.equal("attack", SQUAD.MISSION.name)
			point(400, 400, 500)
			world.ai.tactictm:refresh(true) -- the threat on the base: 500
			turn()
			assert.same({ "defense", false }, { SQUAD.MISSION.name, SQUAD.GOAL.hold })
			assert.equal(12, fightsTo(400, 400))
			assert.equal(1, militarytm.ENDED.urgent)
			turn()
			assert.equal(1, militarytm.ENDED.urgent) -- once: a squad defends a point
		end)

		it("is not under URGENT_THREAT", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			atHold(list)
			turn()
			point(400, 400, 350) -- over DEFEND_THREAT: a defense for who picks, not urgent
			world.ai.tactictm:refresh(true)
			turn()
			assert.equal("attack", squadOf(list[1]).MISSION.name)
			assert.equal(0, militarytm.ENDED.urgent)
		end)
	end)

	describe("the way", function()
		before_each(function()
			world.blobs.G[1] = newBlob(1, 900, 100, 10)
			world.paths["900 100"] = { 300, 600, 600, 600 } -- two turns before the goal
		end)

		-- the squad of the list, at the hold point, attacks in the mode
		local function attack(list, mode)
			militarytm.MISSIONS.attack.mode = mode
			atHold(list)
			turn()
		end

		it("is the mode of the mission: fight for attack and defense, move for the scouts", function()
			local MISSIONS = militarytm.MISSIONS
			assert.same(
				{ "fight", "fight", "move" },
				{ MISSIONS.attack.mode, MISSIONS.defense.mode, MISSIONS.scout.mode }
			)
		end)

		it(
			"as steps: MOVE to the whole squad, the next turn when STEP_SHARE of it is idle there, FIGHT from the last",
			function()
				local list = army(12)
				attack(list, "steps")
				local moves = ordersOf(CMD.MOVE)
				assert.equal(12, #moves)
				assert.same({ 300, 10, 600 }, moves[1].params[1])
				moveTo(list, 300, 600)
				idle(list, 1, 9)
				assert.equal(12, #ordersOf(CMD.MOVE))
				list[10]:OwnerIdle()
				assert.equal(24, #ordersOf(CMD.MOVE))
				assert.equal(600, ordersOf(CMD.MOVE)[24].params[1][1])
				moveTo(list, 600, 600)
				idle(list, 1, 10)
				assert.equal(12, fightsTo(900, 100))
				assert.equal("attack", squadOf(list[1]).MISSION.name)
			end
		)

		it("as steps: a unit that joins goes to the turn of the squad", function()
			militarytm.MISSIONS.defense.mode = "steps"
			world.paths[BASE_X .. " " .. BASE_Z] = { 200, 300 }
			local list = army(2)
			local late = unit("armpw", 150, 150)
			local order = world.orders[#world.orders]
			assert.same({ late.id, CMD.MOVE, 200 }, { order.unit, order.commands[1], order.params[1][1] })
			assert.equal(squadOf(list[1]), squadOf(late))
		end)

		it("as an escort: the slowest unit leads along the turns, the others GUARD it", function()
			world.DEFS[world.ids.armwar].speed = 46.2 -- as slow as armham: armwar has more health
			local list = army(10)
			list[11] = unit("armham")
			list[12] = unit("armwar")
			local before = #world.orders
			attack(list, "escort")
			local leader = list[12]
			assert.equal(leader, squadOf(leader).leader)
			local queue = world.orders[before + 1]
			assert.equal(leader.id, queue.unit)
			assert.same({ CMD.MOVE, CMD.MOVE }, queue.commands)
			assert.same({ 0, CMD.OPT_SHIFT }, queue.options)
			assert.same({ 600, 10, 600 }, queue.params[2])
			assert.is_not_nil(queue.timeout)
			assert.equal(11, #ordersOf(CMD.GUARD))
		end)

		it("as an escort: FIGHT for all once the leader is idle at the last turn", function()
			local list = army(11)
			list[12] = unit("armwar")
			attack(list, "escort")
			idle(list, 1, 11) -- the guards: nothing
			moveTo(list, 100, 100, 12, 12)
			list[12]:OwnerIdle() -- not at the last turn
			assert.equal(0, fightsTo(900, 100))
			moveTo(list, 600, 600, 12, 12)
			list[12]:OwnerIdle()
			assert.equal(12, fightsTo(900, 100))
		end)

		it("as an escort: a dead leader is replaced, from the turn closest to the new one", function()
			local list = army(10)
			list[11] = unit("armham")
			list[12] = unit("armwar")
			attack(list, "escort")
			moveTo(list, 550, 600)
			list[12]:OwnerDead()
			local leader = list[11]
			assert.equal(leader, squadOf(leader).leader)
			local queue = world.orders[#world.orders - 10]
			assert.equal(leader.id, queue.unit)
			assert.same({ 600, 10, 600 }, queue.params[1])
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
			assert.is_nil(scout.squad)
		end)

		it("goes to the cell seen the longest time ago, as MOVE with a timeout", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(2, 2)] = 3000
			turn()
			assert.equal(cell(3, 2), scout.targetCell)
			local order = world.orders[1]
			assert.equal(CMD.MOVE, order.commands[1])
			assert.same({ 640, 384 }, { order.params[1][1], order.params[1][3] })
			assert.equal(scout.timeout, order.timeout)
			assert.is_true(order.timeout > world.frame + TIMEOUT_MARGIN)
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

		it("goes on to another cell when it arrives, and when its order is dropped", function()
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
			turn(scout.timeout - world.frame)
			assert.equal(2, #world.orders)
			turn(1)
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
		it("are a summary of the squads by state, the scouts, the trips and what the team killed and lost", function()
			army(3)
			unit("armflea")
			world.frame = 1800
			militarytm:writeSummary(1800)
			local pattern = "%[SGO military%] team=1 frame=1800 summary forming=0 active=1 retreating=0"
				.. " squads=bot:3:hold scouts=1 trips=%- ends=over:0,retreat:0,timeout:0,urgent:0,dead:0"
			assert.equal(1, #lines(pattern))
		end)
	end)
end)
