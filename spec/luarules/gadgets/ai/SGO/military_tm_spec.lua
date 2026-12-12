---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local REACHED = 350
local TIMEOUT_MARGIN = 300

describe("SGO MilitaryTM and MilitaryB", function()
	local CIRCLE = 800 -- the circle of every squad here (MilitaryTM:Circle), but where a test sets another
	local function circle()
		return CIRCLE
	end
	local world ---@type table
	local militarytm ---@type table

	local M ---@type table the military world of SgoTeam and its helpers
	local cell, newBlob, unit, army, ordersOf, turn, fightsTo, moveTo, idle
	local atHold, point, squadOf, lines, noAnchors, noSplit, membersOf, seen
	local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		militarytm.Circle = circle
		cell, newBlob, unit, army, ordersOf, turn, fightsTo, moveTo, idle =
			M.cell, M.newBlob, M.unit, M.army, M.ordersOf, M.turn, M.fightsTo, M.moveTo, M.idle
		atHold, point, squadOf, lines, noAnchors, noSplit, membersOf, seen =
			M.atHold, M.point, M.squadOf, M.lines, M.noAnchors, M.noSplit, M.membersOf, M.seen
	end)

	describe("the options of TacticTM", function()
		it("are the family military, that the files of the missions add, with their inputs", function()
			local names = {}
			for _, RECORD in ipairs(world.ai.tactictm.FAMILIES.military) do
				names[#names + 1] = RECORD.name
			end
			table.sort(names)
			assert.same(
				{ "military:airpatrol", "military:attack", "military:bomb", "military:defense", "military:raid" },
				names
			)
			local INPUTS = { "armyForce", "attackRatio", "defendRatio", "raidReady", "fightersReady", "bombersReady" }
			for _, input in ipairs(INPUTS) do
				assert.is_function(world.ai.tactictm.INPUTS[input])
			end
		end)

		it("are not added twice when the files of the missions are loaded again", function()
			world.env.VFS.Include("luarules/gadgets/ai/SGO/military_tm.lua")
			local count = 0
			for _, RECORD in ipairs(world.ai.tactictm.INTENTS) do
				count = count + (RECORD.family == "military" and 1 or 0)
			end
			assert.equal(5, count)
		end)
	end)

	describe("the squads", function()
		it("form at the rally point without an anchor, one for every network, none for the scouts", function()
			noAnchors()
			world.ai.placementtm.leastGround = 1000 -- no squad takes a mission: they stay forming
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
			world.ai.placementtm.leastGround = 100
			local first = unit("armpw")
			assert.equal("forming", squadOf(first).state)
			local second = unit("armpw") -- 108: over the raider, the need of the base
			local SQUAD = squadOf(first)
			assert.same({ "active", "defense", true }, { SQUAD.state, SQUAD.MISSION.name, SQUAD.GOAL.hold })
			assert.equal("base", SQUAD.GOAL.anchor)
			assert.equal(2, fightsTo(BASE_X, BASE_Z))
			assert.equal(SQUAD, squadOf(second))
			assert.is_nil(militarytm.FORMING.bot)
			local third = unit("armpw", 900, 600) -- from another lab: to the rally point
			assert.equal(CMD.MOVE, world.orders[#world.orders].commands[1])
			assert.same({ "forming", 1 }, { squadOf(third).state, membersOf(squadOf(third)) }) -- the base has enough
			assert.same({ 2, "active", 2 }, { #militarytm.SQUADS, SQUAD.state, membersOf(SQUAD) })
		end)

		it("join the garrison of an anchor that has less than its need, up to SPLIT times the need", function()
			world.ai.placementtm.leastGround = 100
			local list = army(2) -- 108: the garrison of the base
			local SQUAD = squadOf(list[1])
			world.ai.placementtm.leastGround = 200 -- now it needs more
			list[3] = unit("armpw") -- 162 with the garrison: under the need
			assert.equal("forming", squadOf(list[3]).state)
			list[4] = unit("armpw") -- 216: the two join
			assert.same({ 4, 216 }, { membersOf(SQUAD), SQUAD.force })
			assert.equal(SQUAD, squadOf(list[4]))
			list[5] = unit("armpw") -- the base has its need: it forms
			assert.equal("forming", squadOf(list[5]).state)
		end)

		it("split when they take a mission with more than SPLIT times its need: the cheapest stay forming", function()
			world.ai.placementtm.leastGround = 1000 -- nobody takes the base
			local list = army(6)
			list[7] = unit("armwar") -- 270
			assert.equal(594, squadOf(list[1]).force)
			world.ai.placementtm.leastGround = 100 -- the base needs 100: 150 at most
			turn()
			local GARRISON, REST = squadOf(list[7]), militarytm.FORMING.bot
			assert.same({ "active", 1, 270 }, { GARRISON.state, membersOf(GARRISON), GARRISON.force })
			assert.same({ "forming", 6, 324 }, { REST.state, membersOf(REST), REST.force })
			assert.equal(1, militarytm.counts.split)
			assert.equal(1, #ordersOf(CMD.FIGHT))
			turn() -- the base has its need: the rest forms
			assert.equal("forming", REST.state)
		end)

		it("that split away from the rally point send the rest back there", function()
			noAnchors()
			noSplit()
			local list = army(6) -- 324
			world.blobs.G[1] = newBlob(1, 900, 100, 200)
			turn()
			local SQUAD = squadOf(list[1])
			assert.same({ "attack", 6 }, { SQUAD.MISSION.name, membersOf(SQUAD) })
			militarytm.splitLimit = nil -- split again: the next mission needs 1.5 × 57
			moveTo(list, 900, 100)
			world.blobs.G = { newBlob(2, 600, 600, 40) }
			turn()
			assert.same({ "attack", 2 }, { SQUAD.MISSION.name, membersOf(SQUAD) })
			local REST = squadOf(list[6])
			assert.same({ "retreating", 4 }, { REST.state, membersOf(REST) })
			assert.equal(4, #ordersOf(CMD.MOVE))
		end)

		it("lose the force when their units die, and are gone with the last one", function()
			world.ai.placementtm.leastGround = 150
			local list = army(3) -- 162: the garrison of the base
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
			noAnchors()
			noSplit()
			local list = army(12)
			local SQUAD = squadOf(list[1])
			world.blobs.G[1] = newBlob(1, 1500, 100, 10)
			turn()
			assert.equal("active", SQUAD.state)
			world.blobs.G[1] = newBlob(1, 1500, 100, 1000) -- the target is too strong now: (648 / 1000)² under EXIT
			turn()
			assert.equal("retreating", SQUAD.state)
			assert.equal(12, #ordersOf(CMD.MOVE))
			assert.equal(100, ordersOf(CMD.MOVE)[1].params[1][1])
			world.blobs.G[1] = newBlob(1, 1500, 100, 10)
			idle(list, 1, 9) -- under STEP_SHARE
			assert.equal("retreating", SQUAD.state)
			idle(list, 10, 10)
			assert.equal("forming", SQUAD.state)
			assert.equal(SQUAD, militarytm.FORMING.bot)
			turn()
			assert.equal("active", SQUAD.state)
			assert.equal(24, fightsTo(1500, 100))
		end)

		it("join, back at the rally point, the squad that forms there", function()
			noAnchors()
			noSplit()
			local list = army(4) -- 216
			local SQUAD = squadOf(list[1])
			world.blobs.G[1] = newBlob(1, 1500, 100, 10)
			turn()
			world.blobs.G = {}
			local late = unit("armpw")
			local FORMING = squadOf(late)
			assert.equal("forming", FORMING.state)
			world.blobs.G[1] = newBlob(1, 1500, 100, 1000)
			turn()
			assert.equal("retreating", SQUAD.state)
			idle(list)
			assert.is_true(SQUAD.gone)
			assert.equal(5, #FORMING.MEMBERS)
			assert.equal(FORMING, squadOf(list[1]))
		end)
	end)

	describe("the attack", function()
		before_each(function()
			noAnchors()
			noSplit()
			militarytm.Circle = function()
				return 100
			end -- every blob alone: it needs sqrt(ENTER) times its threat
		end)

		it("is taken by the squad that forms once the force is enough: the whole squad, one FIGHT each", function()
			local list = army(12) -- 648
			assert.equal(0, #world.orders)
			world.blobs.STATIC[1] = newBlob(1, 900, 600, 10)
			turn()
			assert.equal(12, fightsTo(900, 600))
			local SQUAD = squadOf(list[1])
			assert.same({ "active", "attack" }, { SQUAD.state, SQUAD.MISSION.name })
		end)

		it("is not taken when the blob needs more than the force: the estimate there would be under ENTER", function()
			local list = army(5) -- 270
			world.blobs.STATIC[1] = newBlob(1, 900, 600, 250) -- needs 274
			turn()
			assert.equal(0, fightsTo(900, 600))
			assert.equal("forming", squadOf(list[1]).state)
		end)

		it("chooses the blob that the network reaches with the least need over the force, 1 at most", function()
			army(12) -- 648
			world.blobs.STATIC[1] = newBlob(1, 900, 100, 400) -- needs 438: 0.68
			world.blobs.STATIC[2] = newBlob(2, 900, 700, 2000) -- too strong
			world.blobs.G[1] = newBlob(3, 500, 700, 100) -- 0.17
			world.blobs.G[2] = newBlob(4, 100, 700, 5) -- the weakest, but nobody gets there
			world.unreachable["100 700"] = true
			turn()
			assert.equal(12, fightsTo(500, 700))
		end)

		it("attacks nothing if every blob is too strong", function()
			local list = army(12)
			world.blobs.STATIC[1] = newBlob(1, 900, 100, 600) -- needs 657
			turn()
			assert.equal(0, fightsTo(900, 100))
			assert.equal("forming", squadOf(list[1]).state)
		end)

		it("does not attack a weak blob next to a strong tower, and attacks a weak one that is alone", function()
			army(12)
			world.blobs.STATIC[1] = newBlob(1, 900, 100, 10)
			world.blobs.STATIC[2] = newBlob(4, 950, 100, 2000) -- the tower, in the fight at the first blob
			world.blobs.G[1] = newBlob(2, 500, 700, 100)
			turn()
			assert.equal(12, fightsTo(500, 700))
			assert.equal(0, fightsTo(900, 100))
		end)

		it("needs the force of a strong blob on the road to a weak target", function()
			local list = army(12) -- 648
			world.blobs.G[1] = newBlob(1, 900, 100, 10) -- weak, at the end of the road from 100, 100
			world.blobs.G[2] = newBlob(2, 500, 100, 800) -- on the road, a point of it: needs 876
			world.unreachable["500 100"] = true -- not a target itself
			turn()
			assert.equal(0, fightsTo(900, 100))
			assert.equal("forming", squadOf(list[1]).state)
			world.blobs.G[2] = newBlob(2, 500, 100, 400) -- needs 438
			turn(31) -- the needs are kept for 30 frames
			local SQUAD = squadOf(list[1])
			assert.equal(12, fightsTo(900, 100))
			assert.is_true(math.abs(SQUAD.GOAL.need - 400 * math.sqrt(1.2)) < 1e-6)
			world.paths["900 100"] = { 100, 700, 900, 700 } -- round it: only the need at the target
			world.frame = world.frame + 30 -- the needs are kept for 30 frames
			assert.is_true(
				math.abs(militarytm:blobNeed(SQUAD, world.blobs.G[1], 100, 100) - 10 * math.sqrt(1.2)) < 1e-6
			)
		end)

		it("takes the closest by road of the blobs as weak as the best", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 300, 100, 100) -- close in a straight line, but the road goes round
			world.blobs.G[2] = newBlob(2, 900, 100, 100)
			world.paths["300 100"] = { 100, 700, 300, 700 }
			turn()
			assert.equal(12, fightsTo(900, 100))
		end)

		it("takes the weaker blob before the closer one if they differ by more than the tie", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 300, 100, 300) -- 0.51
			world.blobs.G[2] = newBlob(2, 900, 100, 50) -- 0.08
			turn()
			assert.equal(12, fightsTo(900, 100))
		end)

		it("does not take a blob that the attacks going there have SPLIT times the need of", function()
			militarytm.splitLimit = nil
			local list = army(12) -- 648
			world.blobs.G[1] = newBlob(1, 900, 100, 100) -- needs 110: 164 at most
			turn()
			local SQUAD, REST = squadOf(list[1]), militarytm.FORMING.bot
			assert.same({ "attack", 4 }, { SQUAD.MISSION.name, membersOf(SQUAD) })
			assert.equal(8, membersOf(REST)) -- 432: strong enough for the blob, that is taken
			turn()
			assert.equal("forming", REST.state)
			assert.equal(4, fightsTo(900, 100))
		end)

		it("keeps its goal on the way, while a blob holds its cell, whatever its id", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			world.blobs.G = { newBlob(7, 900, 100, 100), newBlob(8, 500, 700, 1) } -- another, much weaker
			point(500, 600, 300) -- and a point to defend
			turn()
			turn()
			local SQUAD = squadOf(list[1])
			assert.same({ "attack", 1 }, { SQUAD.MISSION.name, SQUAD.GOAL.blobId })
			assert.equal(12, fightsTo(900, 100))
			assert.equal(12, #ordersOf(CMD.FIGHT))
		end)

		it("is over the turn after the blob is gone: the squad picks again from where it is", function()
			army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			world.blobs.G = { newBlob(2, 100, 700, 100) }
			turn()
			assert.equal(12, fightsTo(100, 700))
			assert.equal(1, militarytm.ENDED.over)
		end)

		it("arrives when STEP_SHARE of the squad is idle at the goal, and is engaged there", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			world.blobs.G[1].KNOWN.count = 0 -- a dot of the radar: no contact before the arrival
			turn()
			local SQUAD = squadOf(list[1])
			moveTo(list, 900 - REACHED / 2, 100)
			turn()
			assert.is_false(SQUAD.engaged)
			idle(list, 1, 9)
			assert.same({ false, false }, { SQUAD.engaged, SQUAD.arrived })
			list[10]:OwnerIdle()
			assert.same({ world.frame, true }, { SQUAD.engaged, SQUAD.arrived })
			assert.equal(1, militarytm.ARRIVED.attack or 0 + (SQUAD.LOG.TRIP.arrived >= 0 and 1 or 0))
			assert.equal("attack", SQUAD.MISSION.name)
			assert.equal(0, militarytm.ENDED.over)
		end)
	end)

	describe("the concentration", function()
		before_each(function()
			noAnchors()
			noSplit()
			militarytm.Circle = function()
				return 100
			end
		end)

		-- StrategyAM with this concentration for the team
		local function concentration(value)
			world.ai.strategyam = {
				Concentration = function()
					return value
				end,
			}
		end

		it("attacks 1 + (1 - c) × 3 targets at once at most: at the limit a squad joins one, whole", function()
			concentration(1)
			assert.equal(1, militarytm:TargetLimit())
			world.blobs.G[1] = newBlob(1, 900, 100, 100) -- needs 110
			local first = army(3) -- 162
			local SQUAD = squadOf(first[1])
			assert.same({ "attack", 1 }, { SQUAD.MISSION.name, SQUAD.GOAL.blobId })
			world.blobs.G[2] = newBlob(2, 500, 700, 1) -- much weaker, but a second target
			local late = unit("armpw")
			local LATE = squadOf(late)
			assert.same({ "attack", 1, SQUAD }, { LATE.MISSION.name, LATE.GOAL.blobId, LATE.joining })
			assert.equal(0, LATE.GOAL.need) -- the attack there has what it needs
			concentration(0)
			world.frame = world.frame + 1
			assert.equal(4, militarytm:TargetLimit())
			local other = unit("armpw")
			assert.equal(2, squadOf(other).GOAL.blobId)
		end)

		it("makes a squad that takes a target already taken join the attack there, with what it lacks", function()
			world.blobs.G[1] = newBlob(1, 900, 100, 400) -- needs 438
			local list = army(9) -- 486
			local SQUAD = squadOf(list[1])
			moveTo(list, 300, 100)
			world.blobs.G[1] = newBlob(1, 900, 100, 600) -- now needs 657: 171 lacking
			local late = army(4) -- 216, at 100, 100
			local LATE = squadOf(late[1])
			assert.same({ 1, SQUAD }, { LATE.GOAL.blobId, LATE.joining })
			assert.is_true(math.abs(LATE.GOAL.need - (600 * math.sqrt(1.2) - 486)) < 1e-6)
			turn() -- 200 apart: one squad
			assert.same({ true, 13, 1 }, { LATE.gone, membersOf(SQUAD), militarytm.counts.joined })
			assert.equal(1, militarytm.ENDED.joined)
		end)

		it(
			"joins at the goal; alone once the squad it joins is no longer on that attack, it is too weak there",
			function()
				world.blobs.G[1] = newBlob(1, 900, 100, 400)
				local list = army(9)
				local SQUAD = squadOf(list[1])
				moveTo(list, 900, 700) -- 600 from the goal, 800 from the late ones
				world.blobs.G[1] = newBlob(1, 900, 100, 600)
				local late = army(4)
				local LATE = squadOf(late[1])
				moveTo(late, 900, 100)
				idle(late)
				assert.same({ true, 13 }, { LATE.gone, membersOf(SQUAD) })

				late = army(4)
				LATE = squadOf(late[1])
				assert.equal(SQUAD, LATE.joining)
				militarytm:endMission(SQUAD, "retreat", world.frame)
				militarytm:goBack(SQUAD)
				turn()
				assert.same({ false, "retreating" }, { LATE.joining, LATE.state })
			end
		)

		it("takes the garrisons near its road, but the need of an anchor with an enemy near", function()
			militarytm.Circle = function()
				return 300
			end
			world.ai.placementtm.Held = function()
				return {}, 0, BASE_X, BASE_Z
			end
			militarytm.anchorsFrame = -1
			world.ai.placementtm.leastGround = 250
			local garrison = army(5) -- 270: the base
			atHold(garrison)
			turn()
			local GARRISON = squadOf(garrison[1])
			world.ai.placementtm.leastGround = 100 -- the base needs 100 now
			world.blobs.G[1] = newBlob(1, 900, 100, 100) -- needs 110
			world.blobs.S[1] = newBlob(2, 500, 500, 0) -- 164 from the base: the base keeps 100
			world.blobs.S[1].KNOWN.count = 0 -- a dot of the radar: no contact
			local list = army(3) -- 162
			local SQUAD = squadOf(list[1])
			assert.equal("attack", SQUAD.MISSION.name)
			assert.same(
				{ 2, "defense", 1 },
				{ membersOf(GARRISON), GARRISON.MISSION.name, militarytm.counts.garrisoned }
			)
			local REST = militarytm.SQUADS[#militarytm.SQUADS]
			assert.same({ 3, "attack", SQUAD }, { membersOf(REST), REST.MISSION.name, REST.joining })

			world.blobs.S = {} -- gone: the whole garrison goes
			turn()
			local more = army(3)
			assert.equal("attack", squadOf(more[1]).MISSION.name)
			assert.same({ true, 2 }, { GARRISON.MISSION.name == "attack", militarytm.counts.garrisoned })
		end)
	end)

	describe("the bad contacts on the way", function()
		local SQUAD, list ---@type table, table

		-- 12 armpw (648) attack a weak blob at 900, 100 from 100, 100; then a blob of 800 comes on the road at 600, 100,
		-- out of their sight (429): the estimate there is (648 / 800) squared, 0.66
		before_each(function()
			noAnchors()
			noSplit()
			militarytm.Circle = function()
				return 150
			end
			list = army(12)
			SQUAD = squadOf(list[1])
			world.blobs.G[1] = newBlob(1, 900, 100, 10)
			turn()
			world.blobs.G[2] = newBlob(2, 600, 100, 800)
		end)

		it("make the squad take a road that avoids them, as steps", function()
			world.costPaths["900 100"] = { 100, 700, 900, 700 }
			turn(91)
			local order = world.orders[#world.orders]
			assert.same({ CMD.MOVE, 100, 700 }, { order.commands[1], order.params[1][1], order.params[1][3] })
			assert.same(
				{ "steps", true, 1, 1 },
				{ SQUAD.phase, SQUAD.avoiding, militarytm.counts.avoided, SQUAD.LOG.TRIP.avoided }
			)
		end)

		it("make it wait where it is without such a road, and go on once its force is enough", function()
			turn(91)
			local order = world.orders[#world.orders]
			assert.same({ CMD.MOVE, 100, 100 }, { order.commands[1], order.params[1][1], order.params[1][3] })
			assert.same({ "wait", world.frame, 1 }, { SQUAD.phase, SQUAD.waiting, militarytm.counts.waited })
			idle(list) -- waiting there is not arriving
			assert.is_false(SQUAD.arrived)
			turn(91)
			assert.equal(order, world.orders[#world.orders])
			world.blobs.G[2] = newBlob(2, 600, 100, 400) -- 2.6
			turn(91)
			assert.same({ false, "" }, { SQUAD.waiting, SQUAD.phase })
			assert.equal(24, fightsTo(900, 100))
		end)

		it("make it give up after WAIT_FRAMES", function()
			turn(91)
			turn(1801)
			assert.same({ 1, "attack" }, { militarytm.ENDED.timeout, SQUAD.LOG.TRIP.mission })
			assert.is_false(SQUAD.waiting)
		end)
	end)

	describe("the end of the round of orders", function()
		before_each(function()
			noAnchors()
			noSplit()
		end)

		-- the squad of 12 attacks a blob at 300, 100, within REACHED of where it is: at the goal from the start
		local function onTheGoal()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 300, 100, 100)
			turn()
			return list, squadOf(list[1])
		end

		it(
			"an attack that starts on its goal is engaged there, and gets no new order however often it is idle",
			function()
				local list, SQUAD = onTheGoal()
				for _ = 1, 3 do
					idle(list)
				end
				turn()
				idle(list)
				turn()
				assert.equal(12, #ordersOf(CMD.FIGHT))
				assert.same({ "attack", true }, { SQUAD.MISSION.name, SQUAD.engaged ~= false })
				assert.equal(0, militarytm.ENDED.over)
				assert.equal(1, militarytm.squadstm.turnOrdersMost)
			end
		)

		it("follows its target with one FIGHT at the turn once it goes beyond REACHED of the goal", function()
			local list, SQUAD = onTheGoal()
			idle(list)
			world.blobs.G[1].POS.x = 300 + REACHED - 50
			turn()
			assert.equal(12, #ordersOf(CMD.FIGHT))
			world.blobs.G[1].POS.x = 900
			turn()
			assert.equal(12, fightsTo(900, 100))
			assert.same({ 900, false }, { SQUAD.GOAL.x, SQUAD.arrived })
			turn()
			assert.equal(24, #ordersOf(CMD.FIGHT))
		end)

		it("ends an attack at its goal after QUIET_FRAMES without contact: a hit is a contact", function()
			local list, SQUAD = onTheGoal()
			idle(list)
			world.blobs.G[1].KNOWN.count = 0 -- a dot of the radar there: no contact
			turn(200)
			list[3]:OwnerDamaged(nil) -- a contact
			turn(200)
			assert.equal("attack", SQUAD.MISSION.name)
			turn(120)
			assert.equal(1, militarytm.ENDED.over)
			assert.is_false(SQUAD.engaged)
		end)

		it("gives a squad at most one order a turn: what an event cannot order waits for the turn", function()
			world.ai.placementtm.Held = nil -- the base is an anchor
			militarytm.anchorsFrame = -1
			local list = army(1) -- the garrison of the base: its order in this turn
			atHold(list)
			seen(904, "armpw", 600, 384) -- no chase in this turn
			assert.is_false(squadOf(list[1]).chase)
			turn()
			seen(905, "armpw", 600, 384)
			assert.equal(1, fightsTo(600, 384))
			moveTo(list, 600, 384)
			idle(list) -- there: back to the base at the turn
			assert.equal(1, fightsTo(BASE_X, BASE_Z))
			turn()
			assert.equal(2, fightsTo(BASE_X, BASE_Z))
			assert.equal(1, militarytm.squadstm.turnOrdersMost)
			assert.equal(3, militarytm.squadstm.orders)
		end)

		it(
			"gives a squad the order it has once: again for another point, other units, another kind, or later",
			function()
				noAnchors()
				noSplit()
				local list = army(3)
				local SQUAD = squadOf(list[1])
				local squads = militarytm.squadstm ---@type table
				local function order(x, length)
					squads:NewTurn()
					local before = #world.orders
					assert.is_true(squads:Order(SQUAD, CMD.MOVE, x, 500, length or 1000))
					return (#world.orders - before) / 3 -- an order a unit
				end
				assert.equal(1, order(500))
				local timeout = SQUAD.timeout
				assert.same({ 0, 1 }, { order(500), squads.sameOrders }) -- the one it has: not given again
				assert.same({ timeout, false }, { SQUAD.timeout, squads:mayOrder(SQUAD) }) -- but a turn with an order
				assert.equal(1, order(600)) -- another point
				squads:OnUnit(SQUAD.IDS, CMD.GUARD, list[1].id)
				assert.equal(1, order(600)) -- after an order of another kind
				assert.equal(1, order(600, 3000)) -- a later timeout
				assert.equal(0, order(600, 1000)) -- an earlier one: the order it has is enough
				SQUAD.dirty = true
				assert.equal(1, order(600)) -- other units
				world.frame = SQUAD.timeout
				assert.equal(1, order(600)) -- its order dropped
				assert.same({ 6, 2 }, { squads.orders, squads.sameOrders })
			end
		)

		it("turns a squad in contact in React, the others and the army in Plan, every squad once in Update", function()
			noAnchors()
			noSplit()
			world.blobs.G[1] = newBlob(1, 1000, 700, 10)
			local list = army(12)
			local SQUAD = squadOf(list[1])
			turn()
			local TURNED, anchors = {}, 0
			local turnSquad, Anchors = militarytm.turnSquad, militarytm.Anchors
			function militarytm.turnSquad(tm, S, frame)
				TURNED[#TURNED + 1] = S == SQUAD
				return turnSquad(tm, S, frame)
			end
			function militarytm.Anchors(tm)
				anchors = anchors + 1
				return Anchors(tm)
			end
			militarytm:React()
			militarytm:Plan()
			assert.same({ { true }, 1 }, { TURNED, anchors }) -- out of contact: Plan only
			list[2]:OwnerDamaged(nil)
			assert.is_truthy(SQUAD.engaged)
			TURNED = {}
			militarytm:Plan()
			militarytm:React()
			assert.same({ { true }, 2 }, { TURNED, anchors }) -- engaged: React only, and no army there
			TURNED = {}
			militarytm:Update()
			assert.same({ { true }, 3 }, { TURNED, anchors })
		end)
	end)

	describe("the engagement", function()
		local SQUAD, list ---@type table, table

		-- a squad of 12 armpw (648 metal: 1080 dps, 4440 hp) that attacks a weak blob at 1000, 700, now at 200, 100
		before_each(function()
			noAnchors()
			noSplit()
			list = army(12)
			SQUAD = squadOf(list[1])
			world.blobs.G[1] = newBlob(1, 1000, 700, 10)
			turn()
			moveTo(list, 200, 100)
			turn()
		end)

		-- an enemy blob of this threat (as armpw) at x, z
		local function enemy(x, z, threat)
			world.blobs.G[#world.blobs.G + 1] = newBlob(#world.blobs.G + 1, x, z, threat)
		end

		it("opens when a unit of the squad is hit, with what the fight was then", function()
			assert.is_false(SQUAD.engaged)
			list[2]:OwnerDamaged(nil)
			assert.equal(world.frame, SQUAD.engaged)
			assert.equal(1, militarytm.ENGAGED.started)
			assert.equal(12, SQUAD.LOG.ENGAGEMENT.units)
		end)

		it("opens when an enemy comes into sight within the sight of the squad, longer than its range", function()
			seen(900, "armpw", 200 + 450, 100) -- the sight of armpw, 429, at most (its range is 180)
			assert.is_false(SQUAD.engaged)
			seen(901, "armpw", 200 + 400, 100)
			assert.equal(world.frame, SQUAD.engaged)
		end)

		it("opens at its turn with a blob of the enemy seen within that reach", function()
			enemy(500, 100, 10)
			turn()
			assert.equal(world.frame, SQUAD.engaged)
		end)

		it(
			"gives an attack the need with which the estimate at its target is ENTER, our turrets near counted",
			function()
				enemy(400, 100, 648)
				local need = militarytm:targetNeed(SQUAD, world.blobs.G[2]) -- sqrt(1.2) × 648
				assert.is_true(math.abs(need - 648 * math.sqrt(1.2)) < 1e-6)
				SgoTeam.place(world, 500, "armllt", 1, 300, 300)
				world.turrets[1] = {
					id = 500,
					x = world.units[500].x,
					z = world.units[500].z,
					UNIT = world.DEFS[world.ids.armllt],
					INDEX = cell(2, 2),
				}
				need = militarytm:targetNeed(SQUAD, world.blobs.G[2])
				local dps, hp = 1080 / 648, 4440 / 648 -- (dps m + 56)(hp m + 680) = 1.2 × 1080 × 4440
				assert.is_true(math.abs((dps * need + 56) * (hp * need + 680) - 1.2 * 1080 * 4440) < 1e-3)
				world.blobs.G[2] = newBlob(2, 400, 100, 0)
				assert.equal(0, militarytm:targetNeed(SQUAD, world.blobs.G[2]))
			end
		)

		it("estimates the squad and our turrets near against the blobs near, and the target wherever it is", function()
			enemy(600, 100, 324) -- a quarter of the force: 4
			enemy(1010, 600, 5000) -- too far: not in it
			world.blobs.G[1].KNOWN.DPS.G = 0 -- the target, far too
			assert.equal(4, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.is_true(militarytm:Estimate(SQUAD, 200, 100, world.blobs.G[3]) < 0.1) -- the target counts
			SgoTeam.place(world, 500, "armllt", 1, 300, 300)
			world.turrets[1] = {
				id = 500,
				x = world.units[500].x,
				z = world.units[500].z,
				UNIT = world.DEFS[world.ids.armllt],
				INDEX = cell(2, 2),
			}
			local estimate = (1080 + 56) * (4440 + 680) / (540 * 2220)
			assert.is_true(math.abs(militarytm:Estimate(SQUAD, 200, 100, nil) - estimate) < 1e-9)
			assert.equal(1, militarytm.FIGHT.turrets)
		end)

		it("estimates on the edge of the map and out of it as on land, with no error", function()
			world.DEFS[world.ids.armpw].LAYER = "X" -- its layer depends on the water there
			world.ai.mapgm.TERRAIN.DEPTH.Get = function(_, i) -- as a dense layer of GridGM: nothing out of the grid
				return i and 0
			end
			for _, x in ipairs({ 0, -300 }) do
				assert.equal("G", militarytm:layerAt(SQUAD, x, 100))
				assert.equal(math.huge, militarytm:Estimate(SQUAD, x, 100, nil))
			end
			enemy(0, 100, 324)
			assert.is_true(militarytm:BestRatio(SQUAD) < math.huge) -- the blob there is a target as any other
		end)

		it("counts the dots of the radar of a blob as units as good for their metal as the squad", function()
			enemy(600, 100, 0)
			world.blobs.G[2].GUESS.metal = 324
			assert.is_true(math.abs(militarytm:Estimate(SQUAD, 200, 100, nil) - 4) < 1e-9)
		end)

		it("takes courage with many enemies in the field: their force down to COURAGE_LEAST", function()
			assert.equal(1, militarytm:Courage())
			world.enemyCount = 40
			assert.equal(0.75, militarytm:Courage())
			world.enemyCount = 1000000000
			assert.is_true(militarytm:Courage() < 0.5001)
			enemy(600, 100, 648)
			world.enemyCount = 40
			assert.is_true(math.abs(militarytm:Estimate(SQUAD, 200, 100, nil) - 1 / 0.75) < 1e-9)
		end)

		it("stays for MIN_ENGAGE whatever the estimate, then retreats under EXIT", function()
			enemy(400, 100, 800) -- (648 / 800)²: 0.66
			turn(1)
			assert.equal("active", SQUAD.state)
			turn(149)
			assert.equal("active", SQUAD.state)
			turn(1)
			assert.same({ "retreating", 1, 1 }, { SQUAD.state, militarytm.ENDED.retreat, militarytm.ENGAGED.retreat })
			assert.is_false(SQUAD.engaged)
		end)

		it("does not retreat from a faster enemy: it fights, or goes to a turret of ours near", function()
			enemy(400, 100, 800) -- 0.66
			world.blobs.G[#world.blobs.G].speed = 100 -- faster than armpw (87)
			turn()
			turn(300)
			assert.same({ "active", 1 }, { SQUAD.state, militarytm.counts.stood })
			SgoTeam.place(world, 500, "armllt", 1, 200, 600)
			world.turrets[1] = {
				id = 500,
				x = world.units[500].x,
				z = world.units[500].z,
				UNIT = world.DEFS[world.ids.armllt],
				INDEX = cell(1, 3),
			}
			turn()
			assert.same({ "retreating", "turret", 200, 600 }, { SQUAD.state, SQUAD.backKind, SQUAD.backX, SQUAD.backZ })
		end)

		it("stays while the estimate is EXIT or more", function()
			enemy(400, 100, 700) -- 0.86
			turn()
			turn(300)
			assert.same({ "active", true }, { SQUAD.state, SQUAD.engaged ~= false })
		end)

		it(
			"counts the part of a mobile blob that can be in the fight before it is over: it retreats before they are there",
			function()
				enemy(400, 100, 324) -- 4: it stays; the fight lasts 2220 / 1080 s
				enemy(200 + 800 + 400, 100, 800) -- out of the fight, 400 beyond the circle
				M.members(world.blobs.G[3], 100, 100, 1400) -- 206 closer by the end of the fight
				turn()
				turn(300)
				assert.equal("active", SQUAD.state)
				M.members(world.blobs.G[3], 200, 100, 1400) -- 411 closer: in it
				turn()
				assert.equal("retreating", SQUAD.state)
			end
		)

		it("does not retreat with its back to the wall: under our turrets, in the zone of the base", function()
			enemy(400, 100, 800)
			world.cover[world.grid:RawPosToIndex(200, 100)] = 85 -- where the squad is
			turn()
			turn(300)
			assert.equal("active", SQUAD.state)
			world.cover[world.grid:RawPosToIndex(200, 100)] = nil
			militarytm.baseZone = 1
			world.ai.zonesgm = {
				ZoneAt = function()
					return 1
				end,
			}
			turn()
			assert.equal("active", SQUAD.state)
		end)

		it(
			"does not retreat in banzai: the metal in overflow and the army over BANZAI_ARMY times an enemy team's",
			function()
				enemy(400, 100, 800)
				world.ai.economytm.NOW.metal.excess = 5
				world.enemyArmy = 400 -- 648 over 1.5 × 400
				turn()
				turn(300)
				assert.equal("active", SQUAD.state)
				world.enemyArmy = 500
				turn()
				assert.equal("retreating", SQUAD.state)
			end
		)

		it("on the way, retreats for its target under EXIT, not for the threat it passes by", function()
			world.threat[world.grid:RawPosToIndex(200, 100)] = 5000
			turn()
			assert.equal("active", SQUAD.state)
			world.blobs.G[1] = newBlob(1, 1000, 700, 1000)
			turn()
			assert.equal("retreating", SQUAD.state)
		end)

		it("has its line engage in the black box, with the metal lost and killed near it meanwhile", function()
			world.env.DebugGM.BLACKBOX = true
			enemy(400, 100, 800) -- 0.64 with the target
			list[1]:OwnerDamaged(nil)
			local function dies(unitID) -- every unit, of any team: MilitaryTM:UnitDead
				militarytm:UnitDead(SgoTeam.engineUnit(world, unitID))
			end
			SgoTeam.place(world, 900, "armwar", 1, 300, 100, SgoTeam.ENEMY_TEAM)
			dies(900) -- killed: 270
			SgoTeam.place(world, 901, "armwar", 1, 1000, 700, SgoTeam.ENEMY_TEAM)
			dies(901) -- too far
			dies(list[12].id) -- lost: 54, least 0.54 with 11
			list[12]:OwnerDead()
			turn(150)
			local pattern = "^%[SGO bb%] %d+ 1 engage squad=1 mtype=bot mission=attack start=%d+ end=%d+ ours=%d+"
				.. " enemy=%d+ estimate=0%.64 least=0%.54 courage=1%.00 units=12 left=11 lost=54 killed=270 how=retreat"
				.. " unseen=0 by=hit place=way base=338 known=2 hold=0 turrets=0 blobs=2 arriving=0 lturrets=0 lblobs=2"
				.. " lknown=2 lunits=11 lours=4029 lenemy=7492 lframes=150 moved=0 inblobs=%d+ seen=%d+ age=%d+ linblobs=%d+ lseen=%d+ lage=%d+"
				.. " slost=54 ekill=270 elost=54 bkill=0 blost=0 early=54 searly=54 tfight=[%d.]+ ltfight=[%d.]+ larriving=%d+$"
			assert.equal(1, #lines(pattern))
		end)

		it("shares a death among the engaged squads near it, the mobile and armed apart from the buildings", function()
			world.env.DebugGM.BLACKBOX = true
			list[1]:OwnerDamaged(nil)
			local function dies(unitID, name, teamId)
				SgoTeam.place(world, unitID, name, 1, 250, 100, teamId)
				militarytm:UnitDead(SgoTeam.engineUnit(world, unitID))
			end
			local OTHER = { -- another squad engaged near: only what the count reads
				engaged = world.frame,
				centreX = 300,
				centreZ = 100,
				LOG = { ENGAGEMENT = { frame = world.frame }, raid = { on = false } },
			}
			for _, field in ipairs({ "lost", "killed", "armedLost", "armedKilled", "buildingsLost", "buildingsKilled" }) do
				OTHER.LOG.ENGAGEMENT[field] = 0
			end
			OTHER.LOG.ENGAGEMENT.earlyLost = 0
			militarytm.SQUADS[#militarytm.SQUADS + 1] = OTHER
			dies(900, "armwar", SgoTeam.ENEMY_TEAM) -- 270
			dies(901, "armllt", SgoTeam.ENEMY_TEAM)
			dies(902, "armllt") -- ours
			dies(903, "armwar") -- ours, mobile and armed
			table.remove(militarytm.SQUADS)
			local tower = world.DEFS[world.ids.armllt].metalCost
			for _, RECORD in ipairs({ SQUAD.LOG.ENGAGEMENT, OTHER.LOG.ENGAGEMENT }) do
				assert.same({ 270 + tower, 270 + tower, 135, 135, tower / 2, tower / 2, 135 }, {
					RECORD.killed,
					RECORD.lost,
					RECORD.armedKilled,
					RECORD.armedLost,
					RECORD.buildingsKilled,
					RECORD.buildingsLost,
					RECORD.earlyLost,
				})
			end
			world.frame = world.frame + 150 -- past MIN_ENGAGE: lost, not early
			dies(904, "armwar")
			assert.same({ 405, 135 }, { SQUAD.LOG.ENGAGEMENT.armedLost, SQUAD.LOG.ENGAGEMENT.earlyLost })
		end)

		it("measures an attacker not seen from the damage taken, when nothing known hurts the squad", function()
			local function damageOf(amount) -- as the framework gives it (ShardSpringDamage)
				return {
					Damage = function()
						return amount
					end,
				}
			end
			world.env.DebugGM.BLACKBOX = true
			local KNOWN = world.blobs.G[1].KNOWN -- the target shoots nothing
			KNOWN.DPS.G, KNOWN.DPS.W = 0, 0
			world.frame = 1000
			list[1]:OwnerDamaged(nil, damageOf(600)) -- 600 in 150 frames: 120 a second, the squad 1080 on its like
			assert.equal(world.frame, SQUAD.engaged)
			assert.is_true(math.abs(SQUAD.LOG.ENGAGEMENT.estimate - (1080 / 120) ^ 2) < 1e-6)
			assert.is_true(SQUAD.LOG.ENGAGEMENT.unseen)
			turn(160) -- the next window: the one before had 600, counted as HURT_FRAMES
			assert.is_true(math.abs(militarytm.FIGHT.estimate - (1080 / 120) ^ 2) < 1e-6)
			list[1]:OwnerDamaged(nil, damageOf(300)) -- 900 in 150 + 0 frames: 180 a second
			list[1]:OwnerDamaged(nil, {
				paralyzer = true,
				Damage = function() -- not a damage to health
					return 1000
				end,
			})
			assert.is_true(math.abs(militarytm:EstimateEngaged(SQUAD, world.frame) - (1080 / 180) ^ 2) < 1e-6)
			world.frame = world.frame + 300 -- no damage in the last two windows: as before, huge
			assert.equal(math.huge, militarytm:EstimateEngaged(SQUAD, world.frame))
			militarytm:disengage(SQUAD, "quiet", world.frame)
			assert.equal(
				1,
				#lines(
					" how=quiet unseen=1 by=hit place=way base=%d+ known=1 hold=0 turrets=0 .* lage=%d+ slost=.* larriving=%d+$"
				)
			)
		end)

		it("ends quiet without contact for QUIET_FRAMES, and goes on to its goal", function()
			list[1]:OwnerDamaged(nil)
			turn(299)
			assert.is_true(SQUAD.engaged ~= false)
			turn(1)
			assert.same({ false, "attack", 1 }, { SQUAD.engaged, SQUAD.MISSION.name, militarytm.ENGAGED.quiet })
		end)
	end)

	describe("the retreat", function()
		local SQUAD, list ---@type table, table

		-- the squad of 12 armpw at 900, 100 attacks a blob at 100, 700; a strong blob comes at 1000, 100
		before_each(function()
			noAnchors()
			noSplit()
			list = army(12)
			SQUAD = squadOf(list[1])
			world.blobs.G[1] = newBlob(1, 100, 700, 10)
			turn()
			moveTo(list, 900, 100)
			world.blobs.G[2] = newBlob(2, 1000, 100, 1000)
			turn()
			militarytm.squadstm:centre(SQUAD)
			militarytm:Estimate(SQUAD, 900, 100, nil)
		end)

		it("goes to the closest turret of ours, nearer than the rally point, out of reach of the fight", function()
			SgoTeam.place(world, 500, "armllt", 1, 200, 250)
			SgoTeam.place(world, 501, "armllt", 1, 600, 100) -- 400 from the blob: in its fight
			world.turrets[1] = {
				id = 500,
				x = world.units[500].x,
				z = world.units[500].z,
				UNIT = world.DEFS[world.ids.armllt],
				INDEX = cell(1, 1),
			}
			world.turrets[2] = {
				id = 501,
				x = world.units[501].x,
				z = world.units[501].z,
				UNIT = world.DEFS[world.ids.armllt],
				INDEX = cell(3, 1),
			}
			assert.same({ 200, 250, "turret" }, { militarytm:RetreatPoint(SQUAD) })
		end)

		it("goes to the closest of a turret, an anchor under our turrets and a squad near, all safe", function()
			SgoTeam.place(world, 500, "armllt", 1, 150, 300) -- 776 from the squad
			world.turrets[1] = {
				id = 500,
				x = world.units[500].x,
				z = world.units[500].z,
				UNIT = world.DEFS[world.ids.armllt],
				INDEX = cell(1, 2),
			}
			local OTHER =
				{ mtype = "bot", state = "active", MEMBERS = { list[1] }, force = 54, centreX = 200, centreZ = 400 }
			militarytm.SQUADS[#militarytm.SQUADS + 1] = OTHER
			assert.same({ 200, 400, "squad", OTHER }, { militarytm:RetreatPoint(SQUAD) })
			world.ai.placementtm.Held = function()
				return {}, 0, 200, 250 -- the base: an anchor 716 from the squad
			end
			militarytm.anchorsFrame = -1
			assert.same({ 200, 400, "squad", OTHER }, { militarytm:RetreatPoint(SQUAD) }) -- no turret on it
			world.cover[world.grid:RawPosToIndex(200, 250)] = 85
			assert.same({ 200, 250, "anchor" }, { militarytm:RetreatPoint(SQUAD) })
		end)

		it("else goes back along its road to the first turn that is safe", function()
			world.paths["100 100"] = { 500, 100, 150, 100 } -- 500 from the blob, then 850
			assert.same({ 150, 100, "road" }, { militarytm:RetreatPoint(SQUAD) })
		end)

		it("else joins a squad of ours near, of its network, that is safe; else the rally point", function()
			assert.same({ 100, 100, "rally" }, { militarytm:RetreatPoint(SQUAD) })
			local OTHER = { mtype = "bot", state = "active", MEMBERS = { list[1] }, centreX = 120, centreZ = 300 }
			militarytm.SQUADS[#militarytm.SQUADS + 1] = OTHER
			assert.same({ 120, 300, "squad", OTHER }, { militarytm:RetreatPoint(SQUAD) })
		end)

		it("ends at its retreat point: it forms there and picks again, else it goes to the rally point", function()
			world.paths["100 100"] = { 500, 100, 150, 100 }
			turn(150)
			assert.same({ "retreating", "road" }, { SQUAD.state, SQUAD.backKind })
			assert.equal(1, militarytm.RETREATS.road)
			moveTo(list, 150, 100)
			idle(list)
			assert.equal("forming", SQUAD.state)
			world.blobs.G = {}
			turn()
			assert.same({ "retreating", "home" }, { SQUAD.state, SQUAD.backKind }) -- back home, not a retreat
		end)

		it("takes the first safe point of its road if closer than a turret: the rally point only if none", function()
			SgoTeam.place(world, 500, "armllt", 1, 150, 350) -- 790 from the squad, nearer than the rally point
			world.turrets[1] = {
				id = 500,
				x = world.units[500].x,
				z = world.units[500].z,
				UNIT = world.DEFS[world.ids.armllt],
				INDEX = cell(1, 3),
			}
			assert.same({ 150, 350, "turret" }, { militarytm:RetreatPoint(SQUAD) })
			world.paths["100 100"] = { 500, 100, 150, 100 } -- a point every ROUTE_STEP: 500 is in the fight, 150 not
			assert.same({ 150, 100, "road" }, { militarytm:RetreatPoint(SQUAD) }) -- 750 from the squad
		end)

		it("joins the squad it retreated to, there", function()
			local late = unit("armpw", 120, 300)
			local OTHER = squadOf(late)
			OTHER.state = "active" -- not the one that forms at the rally point
			militarytm.FORMING.bot = nil
			militarytm.squadstm:centre(OTHER)
			turn(150)
			assert.same({ "squad", OTHER }, { SQUAD.backKind, SQUAD.backJoin })
			moveTo(list, 120, 300)
			idle(list)
			assert.same({ true, 13 }, { SQUAD.gone, #OTHER.MEMBERS })
		end)
	end)

	describe("the timeout", function()
		it("is in every order of a squad: the road over the speed of the slowest unit, twice, and a margin", function()
			world.ai.placementtm.leastGround = 200
			army(2)
			unit("armham") -- 46.2 elmos a second; 238: the squad takes the base
			local order = ordersOf(CMD.FIGHT)[3]
			local road = math.sqrt(2 * 284 * 284)
			assert.equal(world.frame + math.floor(road / 46.2 * 30 * 2) + TIMEOUT_MARGIN, order.timeout)
		end)

		it("ends a trip that has not arrived when its order is dropped: the squad goes back", function()
			noAnchors()
			noSplit()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			local SQUAD = squadOf(list[1])
			local timeout = ordersOf(CMD.FIGHT)[1].timeout
			turn(timeout - world.frame - 1)
			assert.equal("attack", SQUAD.MISSION.name)
			turn(1)
			assert.same({ "retreating", false }, { SQUAD.state, SQUAD.MISSION })
			assert.equal(1, militarytm.ENDED.timeout)
			assert.equal(12, #ordersOf(CMD.MOVE))
		end)

		it("does not end a defense that has arrived", function()
			world.ai.placementtm.leastGround = 600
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
			noAnchors()
			noSplit()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 10)
			point(500, 600, 200)
			point(300, 600, 300)
			turn()
			assert.equal(12, fightsTo(300, 600))
			assert.is_false(squadOf(list[1]).GOAL.hold)
		end)

		it("does not defend under its threshold, or what is not ours, or what it does not reach", function()
			noAnchors()
			local list = army(12) -- 648: the threshold is 64.8
			point(500, 600, 60)
			point(300, 600, 300, "enemy")
			point(100, 600, 300)
			world.unreachable["100 600"] = true
			turn()
			assert.equal(0, #ordersOf(CMD.FIGHT))
			assert.equal("forming", squadOf(list[1]).state)
		end)

		it("goes only to a point that it holds: the estimate there EXIT or more, or our turrets on it", function()
			noAnchors()
			noSplit()
			local list = army(12) -- 648
			point(500, 600, 1000)
			world.blobs.G[1] = newBlob(1, 500, 600, 800) -- (648 / 800)² = 0.66: under EXIT
			turn()
			assert.same({ 0, "forming" }, { fightsTo(500, 600), squadOf(list[1]).state })
			world.cover[world.grid:RawPosToIndex(500, 600)] = 85 -- back to the wall
			turn()
			assert.equal(12, fightsTo(500, 600))
		end)

		it("holds a point with the estimate there EXIT or more, and needs that force", function()
			noAnchors()
			local list = army(12) -- 648
			point(500, 600, 1000)
			world.blobs.G[1] = newBlob(1, 500, 600, 700) -- (648 / 700)² = 0.86
			turn()
			local SQUAD = squadOf(list[1])
			assert.same({ "defense", false }, { SQUAD.MISSION.name, SQUAD.GOAL.hold })
			-- the need is 700 × √0.8 = 626: 1.5 × 626 over 648, no split
			assert.same({ 12, 0 }, { membersOf(SQUAD), militarytm.counts.split })
		end)

		it("does not end at the arrival, but when the threat of the point is gone", function()
			noAnchors()
			noSplit()
			local list = army(12)
			local POINT = point(500, 600, 200)
			turn()
			local SQUAD = squadOf(list[1])
			moveTo(list, 500, 600)
			idle(list)
			assert.is_true(SQUAD.arrived)
			turn()
			turn()
			assert.same({ "defense", false }, { SQUAD.MISSION.name, SQUAD.GOAL.hold })
			assert.equal(12, fightsTo(500, 600))
			POINT.threat = 60 -- under 64.8, the threshold of an army of 648
			turn()
			assert.equal(1, militarytm.ENDED.over)
			assert.equal("retreating", SQUAD.state) -- nothing else to do: back to the rally point
		end)

		it("joins the squad that defends the same point if that one has less than SPLIT times the need", function()
			noAnchors()
			local list = army(5) -- 270
			point(500, 600, 200)
			world.blobs.G[1] = newBlob(1, 500, 600, 210) -- needs 210 × √0.8 = 188: 282 at most
			turn()
			local SQUAD = squadOf(list[1])
			assert.same({ "defense", 5 }, { SQUAD.MISSION.name, membersOf(SQUAD) })
			list[6] = unit("armpw") -- alone it does not hold the point, with the squad there it does: it joins
			assert.same({ 6, 324 }, { membersOf(SQUAD), SQUAD.force })
			list[7] = unit("armpw")
			list[8] = unit("armpw") -- the squad there has its need: they form
			assert.same({ 6, 324 }, { membersOf(SQUAD), SQUAD.force })
			assert.same({ "forming", 2 }, { militarytm.FORMING.bot.state, membersOf(militarytm.FORMING.bot) })
		end)
	end)

	describe("the anchors", function()
		-- a point of ours held by a tower of ours at 900, 100, with its threat (under the threshold of the defense: an
		-- anchor, not a point to defend)
		local function heldPoint(threat)
			world.ai.enemyam.leastArmed = 100
			world.ai.builderstm:setFaction(world.env.FactionLists.arm, "arm")
			world.points[1] = {
				kind = "group",
				POS = { x = 900, z = 100 },
				INDEX = cell(4, 1),
				threat = threat,
				territory = "ours",
				COUNT = { ours = 1 },
			}
			SgoTeam.place(world, 500, "armllt", 1, 900, 200)
			turn(31) -- the points are looked at again
		end

		it("are taken by the one that lacks the most first, each up to its need; the rest forms", function()
			heldPoint(50) -- it lacks 50, the base 40
			local list = army(3)
			assert.same({ true, 900, 100, "held" }, {
				squadOf(list[1]).GOAL.hold,
				squadOf(list[1]).GOAL.x,
				squadOf(list[1]).GOAL.z,
				squadOf(list[1]).GOAL.anchor,
			})
			assert.same({ BASE_X, "base" }, { squadOf(list[2]).GOAL.x, squadOf(list[2]).GOAL.anchor })
			assert.equal("forming", squadOf(list[3]).state)
		end)

		it("after a point that the squad does not hold, are only the ones under our turrets, else the base", function()
			heldPoint(50) -- it lacks 50, the base 40
			point(500, 600, 1000)
			world.blobs.G[1] = newBlob(1, 500, 600, 800)
			local first = army(1)[1]
			assert.same({ BASE_X, "base" }, { squadOf(first).GOAL.x, squadOf(first).GOAL.anchor })
			world.cover[world.grid:RawPosToIndex(900, 100)] = 85
			local second = army(1)[1]
			assert.same({ 900, "held" }, { squadOf(second).GOAL.x, squadOf(second).GOAL.anchor })
		end)

		it("keep their garrison once there: no new pick, whatever comes", function()
			world.ai.placementtm.leastGround = 600
			local list = army(12)
			atHold(list)
			world.blobs.G[1] = newBlob(1, 900, 100, 10)
			turn()
			turn()
			assert.equal(12, #ordersOf(CMD.FIGHT))
			assert.equal(0, militarytm.ENDED.over)
		end)

		it("end the garrison of an anchor that is no longer one: it picks again", function()
			heldPoint(50)
			local list = army(1)
			assert.equal(900, squadOf(list[1]).GOAL.x)
			world.units[500] = nil
			world.ai.placementtm:Taken() -- a tower event: the points are looked at again
			turn(31)
			turn()
			assert.equal(1, militarytm.ENDED.over)
			assert.equal(BASE_X, squadOf(list[1]).GOAL.x) -- the base needs one
		end)

		it("make a garrison there FIGHT an enemy that comes into sight near it, then go back", function()
			militarytm.Circle = function() -- the circle of the garrison
				return 700
			end
			local list = army(1) -- the base
			local SQUAD = squadOf(list[1])
			seen(900, "armpw", 600, 384) -- not arrived yet
			assert.is_false(SQUAD.chase)
			atHold(list)
			turn() -- the order of the garrison was in the turn before
			seen(901, "armthund", 600, 384) -- a plane
			seen(902, "armpw", 600, 384, 0) -- in the sight of another ally team
			seen(903, "armpw", 384, 1100) -- too far
			assert.equal(1, #ordersOf(CMD.FIGHT))
			seen(904, "armpw", 600, 384)
			assert.same({ true, 1 }, { SQUAD.chase, militarytm.counts.chases })
			assert.equal(1, fightsTo(600, 384))
			seen(905, "armpw", 700, 384) -- it chases one at a time
			assert.equal(0, fightsTo(700, 384))
			moveTo(list, 600, 384)
			idle(list)
			turn() -- the chase had its order in this turn
			assert.is_false(SQUAD.chase)
			assert.equal(2, fightsTo(BASE_X, BASE_Z))
		end)

		it("make the garrison of the base FIGHT an enemy anywhere in the zone of the base", function()
			SgoTeam.zones(world, {
				{ x = 384, z = 384 },
				{ x = 900, z = 600 },
			}, {}, function(x)
				return x < 1000 and 1 or 2
			end)
			world.ai.zonesgm.BaseZone = function()
				return 1, 1
			end
			militarytm.anchorsFrame = -1
			local list = army(1)
			atHold(list)
			turn()
			seen(904, "armpw", 990, 760) -- 713 from the base, but in its zone
			assert.equal(1, fightsTo(990, 760))
		end)

		it("send a chase whose order is dropped back to the anchor", function()
			local list = army(1)
			atHold(list)
			turn()
			seen(904, "armpw", 600, 384)
			local timeout = ordersOf(CMD.FIGHT)[2].timeout
			turn(timeout - world.frame)
			assert.is_false(squadOf(list[1]).chase)
			assert.equal(2, fightsTo(BASE_X, BASE_Z))
		end)
	end)

	describe("the anchors of the holes, the zones and the radial ones", function()
		-- one zone of ours for the whole map, the zone of the base: our things are in our zones
		local function oneZone()
			SgoTeam.zones(world, { { x = 384, z = 384 } }, {}, function()
				return 1
			end)
			world.ai.zonesgm.BaseZone = function()
				return 1, 1
			end
			militarytm.anchorsFrame, militarytm.extraFrame, militarytm.baseX = -1, -1, nil
			militarytm.extraRoom = function(_, _) -- an army that fills them all
				return math.huge
			end
		end

		local function anchorsOf(kind)
			local found = {}
			for k = 1, militarytm:Anchors() do
				local ANCHOR = militarytm.ANCHORS[k]
				if ANCHOR.kind == kind then
					found[#found + 1] = ANCHOR
				end
			end
			return found
		end

		it(
			"are the busiest cell of a path to our things with no cover of our towers, from 0.3 of the traffic",
			function()
				oneZone()
				-- the path from an entry at 1, 3 to our thing at 4, 1
				world.breaches[cell(4, 1)] = { cell(1, 3), cell(3, 3), cell(4, 2), cell(4, 1) }
				world.traffic[cell(4, 2)], world.traffic[cell(3, 3)] = 0.6, 0.2
				local HOLES = anchorsOf("breach")
				assert.equal(1, #HOLES)
				local POS = world.grid.CELLS[cell(4, 2)].POS
				assert.same({ POS.x, POS.z }, { HOLES[1].x, HOLES[1].z })
				world.cover[cell(4, 2)] = 100 -- a tower of ours covers it: no hole, the next is under 0.3
				militarytm.anchorsFrame, militarytm.extraFrame = -1, -1
				assert.equal(0, #anchorsOf("breach"))
			end
		)

		it("are radial toward the enemy while no hole has traffic, and only then", function()
			oneZone()
			world.ai.strategyam = {
				Facing = function()
					return SgoTeam.ENEMY_TEAM, 384 + 2000, 384
				end,
			}
			local RADIAL = anchorsOf("radial")
			assert.is_true(#RADIAL >= 1)
			assert.is_true(RADIAL[1].x > BASE_X) -- toward the enemy
			world.breaches[cell(4, 1)] = { cell(1, 3), cell(4, 2), cell(4, 1) }
			world.traffic[cell(4, 2)] = 1
			militarytm.anchorsFrame, militarytm.extraFrame = -1, -1
			assert.same({ 0, 1 }, { #anchorsOf("radial"), #anchorsOf("breach") })
		end)

		it("are at the busiest choke of a zone of ours to a zone not ours, else at its widest point", function()
			SgoTeam.zones(world, { { x = 384, z = 384 }, { x = 900, z = 600 }, { x = 900, z = 100 } }, {
				{ x = 700, z = 600, a = 1, b = 2 },
				{ x = 900, z = 350, a = 2, b = 3 },
			}, function(x, z)
				return x < 600 and 1 or z > 350 and 2 or 3
			end)
			world.ai.zonesgm.BaseZone = function()
				return 1, 1
			end
			world.ai.tactictm.OurZones = function()
				return { [1] = true, [2] = true }, { 1, 2 }
			end
			militarytm.anchorsFrame, militarytm.extraFrame = -1, -1
			militarytm.extraRoom = function(_, _)
				return math.huge
			end
			local ZONES = anchorsOf("zone")
			assert.same({ 1, 900, 600 }, { #ZONES, ZONES[1] and ZONES[1].x, ZONES[1] and ZONES[1].z })
			world.traffic[world.grid:RawPosToIndex(900, 350)] = 0.5 -- the choke to zone 3, not ours
			militarytm.anchorsFrame, militarytm.extraFrame = -1, -1
			ZONES = anchorsOf("zone")
			assert.same({ 900, 350 }, { ZONES[1].x, ZONES[1].z })
		end)

		it("make the squads form at the anchor that lacks the most garrison, not at the rally point", function()
			world.ai.placementtm.leastGround = 1000 -- the base lacks it all
			local list = army(1)
			local SQUAD = militarytm.FORMING.bot
			assert.same({ true, BASE_X, BASE_Z }, { SQUAD.formAnchor, SQUAD.rallyX, SQUAD.rallyZ })
			list[2] = unit("armpw") -- from the lab: to the anchor
			assert.equal(CMD.MOVE, world.orders[#world.orders].commands[1])
			assert.same(
				{ BASE_X, BASE_Z },
				{ world.orders[#world.orders].params[1][1], world.orders[#world.orders].params[1][3] }
			)
		end)
	end)

	describe("the threshold of the defense", function()
		it("is the threat of the smallest armed enemy seen, at least DEFEND_SHARE of our army", function()
			noAnchors()
			noSplit()
			local list = army(12) -- 648: the threshold is at least 64.8
			point(500, 600, 60)
			turn()
			assert.equal(0, fightsTo(500, 600)) -- under 64.8
			world.ai.enemyam.leastArmed = 100
			point(300, 600, 90)
			turn()
			assert.equal(0, fightsTo(300, 600)) -- under the smallest enemy
			world.ai.enemyam.leastArmed = 50
			turn()
			assert.equal(12, fightsTo(300, 600))
			assert.equal("defense", squadOf(list[1]).MISSION.name)
		end)
	end)

	describe("the least force of a garrison", function()
		it("estimates EXIT against the mean blob seen in our zones, and limits the new anchors to the army", function()
			SgoTeam.zones(world, { { x = 384, z = 384 } }, {}, function()
				return 1
			end)
			world.ai.zonesgm.BaseZone = function()
				return 1, 1
			end
			militarytm.anchorsFrame, militarytm.extraFrame = -1, -1
			assert.equal(0, militarytm:MinForce()) -- no blob seen yet
			world.blobs.G[1] = newBlob(1, 500, 500, 100)
			world.blobs.G[2] = newBlob(2, 600, 500, 300)
			militarytm.extraFrame = -1
			militarytm:Anchors()
			assert.near(200 * math.sqrt(0.8), militarytm:MinForce(), 1e-6) -- no enemy counted: courage 1
			assert.near(200 * math.sqrt(0.8), militarytm:anchorNeed({ threat = 0 }, 40), 1e-6)
			assert.equal(0, militarytm:extraRoom(1)) -- no army: no anchor beyond the base
			world.ai.placementtm.leastGround = 10
			army(12) -- 648: 3 of 178.9, the base and 2 more
			assert.equal(2, militarytm:extraRoom(1))
		end)
	end)

	describe("the interposition", function()
		it(
			"puts the closest garrison between a blob of the ground and our closest thing, and back once gone",
			function()
				world.env.DebugGM.BLACKBOX = true
				local list = army(1)
				atHold(list)
				turn()
				local SQUAD = squadOf(list[1])
				world.ai.builderstm.BUILDERS[700] = true
				SgoTeam.place(world, 700, "armck", 1, 384, 900) -- a builder of ours
				world.blobs.G[1] = newBlob(7, 384, 1700, 50) -- 800 from the builder
				world.ai.blobsam.KINDS = { G = { frame = 1 } }
				turn()
				local range = militarytm:squadRange(SQUAD)
				assert.same({ 7, 1 }, { SQUAD.interpose, fightsTo(384, 900 + range + 100) })
				world.blobs.G[1] = nil
				world.ai.blobsam.KINDS.G.frame = 2
				turn()
				assert.is_false(SQUAD.interpose)
				assert.equal(2, fightsTo(BASE_X, BASE_Z))
				assert.equal(1, #lines(" interpose squad=%d+ blob=7 metal=50 what=builder .* how=gone$"))
			end
		)
	end)

	describe("the hunt", function()
		it("sends the closest armed unit of a garrison after an intruder, and back to it after", function()
			world.env.DebugGM.BLACKBOX = true
			world.ai.placementtm.leastGround = 100 -- one garrison of two
			local list = army(2)
			atHold(list)
			turn()
			local SQUAD = squadOf(list[1])
			SgoTeam.place(world, 900, "armflea", 1, 384, 700, SgoTeam.ENEMY_TEAM)
			world.enemyUnits[900] = { set = "los", UNIT = world.DEFS[world.ids.armflea] }
			militarytm:Intruder(900)
			turn()
			assert.equal(2, membersOf(SQUAD)) -- faster than the hunters, and it does not come toward them
			world.units[900].vz = -2 -- toward them: they meet it 187 elmos away
			turn()
			assert.equal(1, membersOf(SQUAD)) -- one hunter: as much metal as the flea, or more
			local hunter = list[1].hunt and list[1] or list[2]
			assert.is_truthy(hunter.hunt)
			assert.equal(1, #ordersOf(CMD.ATTACK))
			world.units[900], world.enemyUnits[900] = nil, nil -- dead
			turn()
			assert.is_false(hunter.hunt)
			assert.equal(2, membersOf(SQUAD))
			assert.equal(
				1,
				#lines(" hunt prey=900 why=intruder .* hunters=1 left=1 .* reachable=intercept how=killed$")
			)
		end)

		it("hunts the attacker of a builder of ours, but not a plane", function()
			world.ai.placementtm.leastGround = 100 -- one garrison of two: one may hunt, one stays
			local list = army(2)
			atHold(list)
			turn()
			SgoTeam.place(world, 901, "armthund", 1, 384, 700, SgoTeam.ENEMY_TEAM)
			world.enemyUnits[901] = { set = "los", UNIT = world.DEFS[world.ids.armthund] }
			militarytm:BuilderHit(SgoTeam.engineUnit(world, 901))
			turn()
			assert.equal(0, #ordersOf(CMD.ATTACK))
			SgoTeam.place(world, 902, "armpw", 1, 384, 700, SgoTeam.ENEMY_TEAM)
			world.enemyUnits[902] = { set = "radar" }
			militarytm:BuilderHit(SgoTeam.engineUnit(world, 902))
			turn()
			assert.is_truthy(list[1].hunt or list[2].hunt)
			assert.equal(1, fightsTo(384, 700)) -- on the radar only: FIGHT to it
		end)
	end)

	describe("the raid", function()
		before_each(function()
			noAnchors()
			world.DEFS[world.ids.armpw].raider = true
			world.DEFS[world.ids.armmex].metalCost = 50
		end)

		-- an extractor of the enemy, seen, at x, z
		local function mex(id, x, z)
			SgoTeam.place(world, id, "armmex", 1, x, z, SgoTeam.ENEMY_TEAM)
			world.statics[id] = { id = id, UNIT = world.DEFS[world.ids.armmex], POS = { x = x, z = z } }
		end

		it("forgets a target left once LEFT_FRAMES are over: 1000 of them leave nothing behind", function()
			mex(900, 800, 400)
			world.frame = 1000
			militarytm:Fail("raid", 900, 1000, 900)
			for id = 5001, 5999 do -- left, and gone from sight since
				militarytm:Fail("raid", id, 1000, 900)
			end
			militarytm.raidLook = -math.huge
			assert.equal(0, militarytm:RaidTargets()) -- left a moment ago: not a target
			world.frame = 1000 + 900
			militarytm.raidLook = -math.huge
			assert.equal(1, militarytm:RaidTargets())
			assert.is_nil(next(militarytm.FAILED.raid))
		end)

		it(
			"takes a target of the enemy economy with its raiders, RAID_UNITS at least; the others stay forming",
			function()
				mex(800, 900, 700)
				local list = army(2)
				assert.equal("forming", squadOf(list[1]).state) -- two raiders: under RAID_UNITS
				list[3] = unit("armham") -- not a raider
				list[4] = unit("armpw")
				local SQUAD = squadOf(list[1])
				assert.same({ "raid", 3, "mex", 800 }, {
					SQUAD.MISSION and SQUAD.MISSION.name,
					membersOf(SQUAD),
					SQUAD.GOAL.raidKind,
					SQUAD.GOAL.raidId,
				})
				assert.equal("forming", squadOf(list[3]).state)
				assert.equal(3, fightsTo(900, 700))
			end
		)

		it("takes the targets of an open order raid of StrategyAM, else the point of the order", function()
			mex(801, 1000, 150)
			local ORDER = { kind = "raid", level = "normal", x = 1000, z = 100, key = "cluster:5" }
			world.ai.strategyam = {
				Orders = function()
					return { ORDER }
				end,
				Facing = function()
					return nil
				end,
				Concentration = function()
					return 0
				end,
				Lane = function()
					return nil
				end,
			}
			local list = army(3)
			local SQUAD = squadOf(list[1])
			assert.same({ 801, "cluster:5" }, { SQUAD.GOAL.raidId, SQUAD.GOAL.raidOrder })
			world.statics[801] = nil
			turn()
			assert.same({ "order", 1000, 100 }, { SQUAD.GOAL.raidKind, SQUAD.GOAL.x, SQUAD.GOAL.z })
		end)

		it(
			"is of one kind of raider: the one with the most metal in the squad; the other kinds stay forming",
			function()
				mex(800, 900, 700)
				world.DEFS[world.ids.armrock].raider = true
				local rock = unit("armrock") -- 120 metal: under RAID_UNITS of them
				assert.equal("forming", squadOf(rock).state)
				local list = army(3) -- 162 metal
				local SQUAD = squadOf(list[1])
				assert.same(
					{ "raid", 3, "armpw", "forming" },
					{ SQUAD.MISSION and SQUAD.MISSION.name, membersOf(SQUAD), SQUAD.LOG.raid.def, squadOf(rock).state }
				)
			end
		)

		it("gathers at its middle unit first, then every unit has the whole dearer road in its queue", function()
			mex(800, 900, 700)
			world.costPaths["900 700"] = { 500, 100 }
			local list = { unit("armpw"), unit("armpw"), unit("armpw", 100, 900) } -- the last one far
			local SQUAD = squadOf(list[1])
			assert.same({ "gather", 100, 100 }, { SQUAD.phase, SQUAD.waitX, SQUAD.waitZ })
			moveTo(list, 100, 100)
			idle(list)
			turn()
			assert.equal("raid", SQUAD.phase)
			local last = world.orders[#world.orders]
			assert.same({ "2-1", { CMD.MOVE, CMD.FIGHT } }, { last.method, last.commands })
			assert.same({ 500, 100, 900, 700 }, {
				last.params[1][1],
				last.params[1][3],
				last.params[2][1],
				last.params[2][3],
			})
		end)

		it("takes a concentration of the economy over a closer target alone: its value is the metal near it", function()
			mex(800, 300, 300)
			mex(801, 900, 700)
			mex(802, 1000, 700) -- within RAID_GROUP of 801
			local SQUAD = squadOf(army(3)[1])
			assert.is_true(SQUAD.GOAL.raidId == 801 or SQUAD.GOAL.raidId == 802)
		end)

		it("leaves out a target that the army of the enemy comes to before the raid can kill it", function()
			mex(801, 300, 100)
			world.blobs.G[1] = newBlob(1, -510, 100, 54) -- 0.2 s from the fight of 801 at ARMY_SPEED, the kill needs 0.37
			world.unreachable["-510 100"] = true -- not a target of an attack
			local SQUAD = squadOf(army(3)[1])
			assert.equal("forming", SQUAD.state)
			world.blobs.G[1].POS.x = -1000 -- 10 seconds: in time
			militarytm.raidLook = -1000
			turn()
			assert.same({ "raid", 801 }, { SQUAD.MISSION and SQUAD.MISSION.name, SQUAD.GOAL.raidId })
		end)

		it("wants raiders by the demand of raids: the targets with no threat, an open order raid", function()
			mex(800, 900, 700)
			mex(801, 300, 100)
			world.threat[world.ai.gridgm:RawPosToIndex(300, 100)] = 5
			assert.near(0.3 * 1 / (1 + 4), militarytm:RaidWant(), 1e-9) -- RAID_SHARE * 1 / (1 + RAID_WANT_HALF)
			local ORDER = { kind = "raid", level = "normal", x = 1000, z = 100, key = "cluster:5" }
			world.ai.strategyam = {
				Orders = function()
					return { ORDER }
				end,
				Facing = function()
					return nil
				end,
			}
			militarytm.raidWantFrame = -1000
			assert.near(0.3 * 4 / (4 + 4), militarytm:RaidWant(), 1e-9) -- and RAID_ORDER_DEMAND
		end)

		it("chains once its target is gone: the next one from where it is", function()
			mex(800, 900, 700)
			mex(801, 1000, 700)
			local list = army(3)
			local SQUAD = squadOf(list[1])
			local first = SQUAD.GOAL.raidId
			world.statics[first] = nil
			turn()
			assert.same({ "raid", first == 800 and 801 or 800 }, { SQUAD.MISSION.name, SQUAD.GOAL.raidId })
		end)

		it(
			"takes a builder of the enemy in sight only within RAID_BUILDER_SECONDS: farther, it will be gone",
			function()
				world.DEFS[world.ids.armpw].speed = 40 -- 20 seconds: 800 elmos
				SgoTeam.place(world, 900, "armck", 1, 100 + 40 * 21, 100, SgoTeam.ENEMY_TEAM)
				world.enemies[1] = { id = 900, UNIT = world.DEFS[world.ids.armck], set = "los" }
				world.enemyUnits[900] = world.enemies[1]
				local SQUAD = squadOf(army(3)[1])
				assert.equal("forming", SQUAD.state) -- 21 seconds away
				world.units[900].x = 100 + 40 * 19
				militarytm.raidLook = -1000
				turn()
				assert.same(
					{ "raid", "builder", 900 },
					{ SQUAD.MISSION and SQUAD.MISSION.name, SQUAD.GOAL.raidKind, SQUAD.GOAL.raidId }
				)
			end
		)

		it("does not retreat on the way for the estimate at its target: it judges there, on arrival", function()
			mex(800, 900, 700)
			local SQUAD = squadOf(army(3)[1])
			world.blobs.STATIC[1] = newBlob(1, 900, 600, 400) -- turrets seen at the target after it left: 0.16
			turn()
			assert.same({ "active", "raid" }, { SQUAD.state, SQUAD.MISSION and SQUAD.MISSION.name })
		end)

		it("on the way, leaves only for an enemy that comes toward it and reaches it before its target", function()
			mex(800, 1000, 100)
			local list = army(3)
			local SQUAD = squadOf(list[1])
			assert.same({ "raid", 800 }, { SQUAD.MISSION and SQUAD.MISSION.name, SQUAD.GOAL.raidId })
			moveTo(list, 150, 100) -- 850 from the target: on the way
			world.blobs.G[1] = newBlob(1, 150, 600, 162) -- an army near, (162 / 162)²: 1, under RAID_ENTER; it stands
			turn()
			assert.same({ "raid", 0 }, { SQUAD.MISSION and SQUAD.MISSION.name, militarytm.ENDED.left or 0 })
			world.blobs.G[1].POS.z = 3000 -- far, and it comes: there long after the raid
			world.blobs.G[1].VELOCITY = { x = 0, z = -10 }
			turn()
			assert.same({ "raid", 0 }, { SQUAD.MISSION and SQUAD.MISSION.name, militarytm.ENDED.left or 0 })
			world.blobs.G[1].POS.z = 600 -- near, and it comes: it catches the raid
			turn()
			assert.equal(1, militarytm.ENDED.left)
		end)

		it(
			"surprised by an army, goes on if it is in time, else all leave together, home along the dearer road",
			function()
				world.env.DebugGM.BLACKBOX = true
				mex(800, 900, 700)
				local list = army(3)
				local SQUAD = squadOf(list[1])
				moveTo(list, 600, 500)
				-- a turret of 54 in its fight, on the side of the enemy: the fight lasts 370 / 270 s, in which an army
				-- of 162 at 100 elmos a second 900 from it comes into it, (162 / 216)²: under RAID_ENTER; it is there
				-- in 2 seconds (at ARMY_SPEED), the mex dies in 100 / 270
				world.blobs.STATIC[1] = newBlob(2, 600 + 750, 500, 54)
				world.blobs.G[1] = newBlob(1, 600 + 900, 500, 162)
				M.members(world.blobs.G[1], 100, 500, 600 + 900)
				turn()
				assert.same(
					{ "raid", 1, 0 },
					{ SQUAD.MISSION and SQUAD.MISSION.name, SQUAD.LOG.raid.stayed, militarytm.ENDED.left }
				)
				world.blobs.G[1].POS.x = 600 + 700 -- there already: not in time
				M.members(world.blobs.G[1], 100, 500, 600 + 700)
				turn()
				-- to the closest safe place: the first point of its road out of the fight
				assert.same({ 1, "retreating", "road" }, { militarytm.ENDED.left, SQUAD.state, SQUAD.backKind })
				assert.equal(1, militarytm.FAILED.raid[800] and 1 or 0)
				assert.equal(
					1,
					#lines(
						" raid squad=%d+ target=800 kind=mex order=%- units=3 force=162 .* arrived=yes .* def=armpw stayed=1 how=left id=800 outcome=retreat$"
					)
				)
			end
		)

		it("without a target, escorts a builder of ours that builds far from the base, until it is back", function()
			SgoTeam.place(world, 700, "armck", 1, 384, 2600)
			world.units[700].building = 9
			table.insert(world.ai.builderstm.LIST, { id = 700, UNIT = world.DEFS[world.ids.armck] })
			army(6, "armham") -- not raiders: they stay forming, and the raids are under RAID_SHARE of the army
			local list = army(3) -- one at a time: each of the first two guards it alone
			local SQUAD = squadOf(list[1])
			assert.same(
				{ "raid", 700, "guard" },
				{ SQUAD.MISSION and SQUAD.MISSION.name, SQUAD.GOAL.builder, SQUAD.phase }
			)
			assert.same(
				{ 2, 2, "forming" },
				{ militarytm:escortsOf(700), #ordersOf(CMD.GUARD), squadOf(list[3]).state }
			)
			world.units[700].building = nil -- between two buildings: the escort goes on
			turn()
			assert.equal("raid", SQUAD.MISSION and SQUAD.MISSION.name)
			world.units[700].z = 384 + 100 -- back within half ESCORT_DISTANCE of the base (0.17 of the diagonal, 1280)
			turn()
			assert.is_false(SQUAD.MISSION and SQUAD.MISSION.name == "raid")
		end)
	end)

	describe("the urgent defense of the base", function()
		before_each(function()
			noAnchors()
			noSplit()
		end)

		it("takes the closest active squad that reaches the base, whatever it does", function()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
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
			world.paths["900 100"] = { 300, 600, 600, 600 } -- two turns before the goal
		end)

		-- the squad of the list, that forms, attacks in the mode
		local function attack(list, mode)
			noAnchors()
			noSplit()
			militarytm.MISSIONS.attack.mode = mode
			world.blobs.G[1] = newBlob(1, 900, 100, 10)
			turn()
			return list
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
				noAnchors()
				world.ai.placementtm.leastGround = 1000
				local list = army(12)
				attack(list, "steps")
				local moves = ordersOf(CMD.MOVE)
				assert.equal(12, #moves)
				assert.same({ 300, 10, 600 }, moves[1].params[1])
				moveTo(list, 300, 600)
				turn() -- the order was in the turn before
				idle(list, 1, 9)
				assert.equal(12, #ordersOf(CMD.MOVE))
				list[10]:OwnerIdle()
				assert.equal(24, #ordersOf(CMD.MOVE))
				assert.equal(600, ordersOf(CMD.MOVE)[24].params[1][1])
				moveTo(list, 600, 600)
				idle(list, 1, 10)
				assert.equal(0, fightsTo(900, 100)) -- an order in this turn already: at the turn
				turn()
				assert.equal(12, fightsTo(900, 100))
				assert.equal("attack", squadOf(list[1]).MISSION.name)
			end
		)

		it("as steps: a unit that joins goes to the turn of the squad", function()
			militarytm.MISSIONS.defense.mode = "steps"
			world.paths[BASE_X .. " " .. BASE_Z] = { 200, 300 }
			world.ai.placementtm.leastGround = 100
			local list = army(2) -- 108: the base
			world.ai.placementtm.leastGround = 150 -- it needs more: 225 at most
			local late = unit("armpw", 150, 150)
			local order = world.orders[#world.orders]
			assert.same({ late.id, CMD.MOVE, 200 }, { order.unit, order.commands[1], order.params[1][1] })
			assert.equal(squadOf(list[1]), squadOf(late))
		end)

		it("as an escort: the slowest unit leads along the turns, the others GUARD it", function()
			world.DEFS[world.ids.armwar].speed = 46.2 -- as slow as armham: armwar has more health
			world.ai.placementtm.leastGround = 1000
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
			world.ai.placementtm.leastGround = 1000
			local list = army(11)
			list[12] = unit("armwar")
			attack(list, "escort")
			turn()
			idle(list, 1, 11) -- the guards: nothing
			moveTo(list, 100, 100, 12, 12)
			list[12]:OwnerIdle() -- not at the last turn
			assert.equal(0, fightsTo(900, 100))
			moveTo(list, 600, 600, 12, 12)
			list[12]:OwnerIdle()
			assert.equal(12, fightsTo(900, 100))
		end)

		it("as an escort: a dead leader is replaced, from the turn closest to the new one", function()
			world.ai.placementtm.leastGround = 1000
			local list = army(10)
			list[11] = unit("armham")
			list[12] = unit("armwar")
			attack(list, "escort")
			turn()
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
			local scoutID = M.nextID + 1
			world.ai.labstm.PurposeOfUnit = function(_, unitID)
				return unitID == scoutID and "scout" or nil
			end
			local scout = unit("armpw")
			local other = unit("armpw")
			assert.same({ true, false }, { scout.isScout, other.isScout })
			assert.same({ scout }, militarytm.SCOUTS)
			assert.is_nil(scout.squad)
		end)

		it("as a radar plane flies over the front, back toward the base out of the antiair", function()
			world.env.DebugGM.BLACKBOX = true
			local scout = unit("armflea", 100, 100)
			scout.radarPlane = true
			world.ai.tactictm.FrontPoint = function()
				return 896, 640
			end
			world.ai.buildingstm.BaseCentre = function()
				return 128, 128
			end
			world.threat[cell(4, 3)] = 100 -- the antiair at the front: a step of RADAR_BACK back, of three
			turn()
			local order = world.orders[#world.orders]
			assert.same({ CMD.MOVE, 640 }, { order.commands[1], order.params[1][1] })
			assert.near(128 + 512 * 2 / 3, order.params[1][3], 1e-9)
			assert.is_nil(scout.targetCell) -- no cell to scout
			assert.equal(1, #lines("^%[SGO bb%] %d+ 1 radar unit=%d+ name=armflea x=640 z=469 back=1$"))
			world.threat[cell(4, 3)] = nil
			local count = #world.orders
			turn()
			assert.equal(count, #world.orders) -- not before RADAR_LOOK_FRAMES
			militarytm:scoutDanger(scout, world.frame, "hit")
			turn()
			assert.same(
				{ 896, 640 },
				{ world.orders[#world.orders].params[1][1], world.orders[#world.orders].params[1][3] }
			)
		end)

		it("the cheapest of the ground sweeps the zone of an order sweep, across it, once in a while", function()
			world.env.DebugGM.BLACKBOX = true
			local cheap, other = unit("armflea", 100, 100), unit("armflea", 200, 100)
			world.DEFS[world.ids.armflea].metalCost = 21
			other.UNIT = { name = "dear", metalCost = 50, mtype = "bot", speed = 100 }
			local ORDER = { kind = "sweep", level = "high", x = 640, z = 384 }
			world.ai.strategyam = {
				Orders = function()
					return { ORDER }
				end,
				Facing = function() end,
			}
			turn()
			assert.is_true(cheap.sweep)
			assert.is_false(other.sweep)
			local order ---@type table
			for _, ORDER_GIVEN in ipairs(world.orders) do
				if ORDER_GIVEN.unit == cheap.id then
					order = ORDER_GIVEN
				end
			end
			assert.same({ CMD.MOVE, CMD.MOVE, CMD.MOVE, CMD.MOVE }, order.commands)
			-- from its side to the other one: the first point 300 before the point of the order, the last 300 beyond
			local first, last = order.params[1], order.params[4]
			assert.is_true(first[1] < 640 and last[1] > 640)
			world.units[cheap.id].x, world.units[cheap.id].z = cheap.sweepX, cheap.sweepZ
			world.frame = world.frame + 300
			turn()
			assert.is_false(cheap.sweep)
			assert.equal(1, #lines("^%[SGO bb%] %d+ 1 sweep unit=%d+ name=armflea metal=21 frames=%d+ how=arrived$"))
			world.frame = world.frame + 300
			turn()
			assert.is_false(cheap.sweep) -- not again before SWEEP_AGAIN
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
			assert.is_nil(second.targetCell) -- one pick a step
			turn(world.env.Schedule.STEP - 1)
			assert.is_nil(second.targetCell)
			turn(1)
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
			turn(world.env.Schedule.STEP)
			assert.equal(cell(4, 3), scout.targetCell)
			assert.equal(1, militarytm.counts.scouted)
			turn(scout.timeout - world.frame)
			assert.equal(2, #world.orders)
			turn(world.env.Schedule.STEP) -- over, and the pick of the next step
			assert.equal(3, #world.orders)
		end)

		it("are wanted as 3 + 4 * (1 - what we know): area reached seen, commanders and labs seen", function()
			world.ai.enemyam.ENEMY_LIST = { SgoTeam.ENEMY_TEAM }
			local commander, lab = false, false
			world.ai.enemyam.Sighted = function()
				return commander, lab
			end
			world.seen = 0
			assert.equal(7, militarytm:ScoutWant())
			world.frame = world.frame + 60
			world.seen, commander = 0.4, true -- known (0.5 + 0.5 / 0.9) / 2
			assert.near(3 + 4 * (1 - (0.5 + 0.5 / 0.9) / 2), militarytm:ScoutWant(), 1e-9)
			world.frame = world.frame + 60
			world.seen, lab = 0.9, true
			assert.equal(3, militarytm:ScoutWant())
			assert.equal(1, militarytm:Known())
		end)

		it("are wanted fewer when they die: divided by 1 + the scouts dead lately over the scouts alive", function()
			world.ai.enemyam.ENEMY_LIST = { SgoTeam.ENEMY_TEAM }
			world.ai.enemyam.Sighted = function()
				return false, false
			end
			world.seen = 0
			local scouts = { unit("armflea", 100, 100), unit("armflea", 100, 100), unit("armflea", 100, 100) }
			scouts[1]:OwnerDead()
			scouts[2]:OwnerDead()
			world.frame = world.frame + 60
			assert.near(7 / (1 + 2 / 1), militarytm:ScoutWant(), 1e-9) -- 2 dead, 1 alive
			world.frame = world.frame + 3600 -- SCOUT_LOSS_FRAMES later
			assert.equal(7, militarytm:ScoutWant())
			local Cross = world.Cross
			world.threat[cell(2, 2)] = 5
			assert.same({ true, false }, { Cross(cell(1, 1)), Cross(cell(2, 2)) }) -- the area: the cells without threat
		end)

		it("leaves its cell to the others when it dies", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			turn()
			scout:OwnerDead()
			assert.is_nil(militarytm.CLAIMED[cell(3, 2)])
			assert.equal(0, #militarytm.SCOUTS)
		end)

		it(
			"takes a cell where the enemy comes from, or in a zone with a building of the enemy, over an older one",
			function()
				local scout = unit("armflea", 100, 100)
				world.ages[cell(2, 2)] = 1000
				world.ages[cell(3, 2)] = 1000
				world.ages[cell(4, 3)] = 1600
				turn()
				assert.equal(cell(2, 2), scout.targetCell) -- the closest, (4, 3) is on the border
				scout:OwnerDead()
				local second = unit("armflea", 100, 100)
				world.ai.staticam.Entries = function()
					return { cell(3, 2) }
				end
				militarytm.scoutLook = -math.huge
				turn(world.env.Schedule.STEP)
				assert.equal(cell(3, 2), second.targetCell)
				second:OwnerDead()
				local third = unit("armflea", 100, 100)
				world.ai.staticam.Entries = nil
				SgoTeam.zones(world, { { x = 896, z = 640 }, { x = 256, z = 256 } }, {}, function(x)
					return x > 768 and 1 or 2
				end)
				world.statics[950] = { id = 950, UNIT = world.DEFS[world.ids.armmex], POS = { x = 896, z = 640 } }
				world.statics[950].INDEX = cell(4, 3)
				militarytm.scoutLook = -math.huge
				turn(world.env.Schedule.STEP)
				assert.equal(cell(4, 3), third.targetCell)
			end
		)

		it("values the cells near an enemy start more for each of its commander and lab not seen yet", function()
			world.ai.strategyam = { STARTS = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }, DEAD = {} }
			world.ai.enemyam.ENEMY_LIST = { SgoTeam.ENEMY_TEAM }
			local commander, lab = true, false
			world.ai.enemyam.Sighted = function()
				return commander, lab
			end
			local IMP = { 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }
			militarytm:startValues(world.grid, IMP)
			assert.equal(2.5, IMP[cell(4, 3)]) -- 1 + 1.5 for the lab
			commander, lab = true, true
			militarytm:startValues(world.grid, IMP)
			assert.equal(2.5, IMP[cell(4, 3)])
		end)

		it("values them as any other again once both are seen, or the team is dead, on a large map", function()
			world.ai.strategyam = { STARTS = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }, DEAD = {} }
			world.ai.enemyam.ENEMY_LIST = { SgoTeam.ENEMY_TEAM }
			local commander, lab = false, false
			world.ai.enemyam.Sighted = function()
				return commander, lab
			end
			-- a grid of 100 cells where the start is far from the first cell: the cells near it are 50 to 52
			local GRID = { gridArea = 100 }
			function GRID.RawPosToGrid()
				return 10, 5
			end
			function GRID.RangeInCells()
				return 1
			end
			function GRID.AreaCells(_, _, _, _, OUT)
				OUT[1], OUT[2], OUT[3] = 50, 51, 52
				return 3
			end
			local function look()
				local IMP = {}
				for i = 1, GRID.gridArea do
					IMP[i] = 1
				end
				militarytm:startValues(GRID, IMP)
				return IMP
			end
			assert.same({ 4, 4, 1 }, { look()[50], look()[52], look()[1] }) -- 1 + 1.5 for each
			commander, lab = true, true
			assert.same({ 1, 1 }, { look()[50], look()[52] })
			commander, lab = false, false
			assert.equal(4, look()[51])
			world.ai.strategyam.DEAD[SgoTeam.ENEMY_TEAM] = true
			assert.same({ 1, 1 }, { look()[50], look()[52] })
		end)

		it("goes along the dearer path, its waypoints in its queue, with one timeout", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			world.costPaths["640 384"] = { 384, 128 }
			turn()
			local order = world.orders[1]
			assert.same({ CMD.MOVE, CMD.MOVE }, order.commands)
			assert.same({ 384, 128 }, { order.params[1][1], order.params[1][3] })
			assert.same({ 640, 384 }, { order.params[2][1], order.params[2][3] })
			assert.same({ 0, CMD.OPT_SHIFT }, order.options)
			assert.equal(scout.timeout, order.timeout)
		end)

		it("picks again at once when an enemy that can hit it is seen on its road, and avoids the place", function()
			local scout = unit("armflea", 100, 100)
			world.ages[cell(3, 2)] = 5000
			world.ages[cell(2, 2)] = 4000
			turn()
			assert.equal(cell(3, 2), scout.targetCell)
			seen(900, "armflea", 760, 300)
			assert.equal(cell(2, 2), scout.targetCell)
			assert.equal(1, #militarytm.DANGERS)
			assert.equal(1, militarytm.SCOUT_ENDS.danger)
			local orders = #world.orders
			seen(901, "armck", 600, 300) -- unarmed: no danger
			assert.equal(orders, #world.orders)
		end)

		it("attacks a builder of the enemy that nothing defends, then picks again", function()
			local scout = unit("armflea", 100, 100)
			SgoTeam.place(world, 900, "armck", 1, 300, 300, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = 900, set = "los", UNIT = world.DEFS[world.ids.armck] }
			world.enemies[1], world.enemyUnits[900] = ENEMY, ENEMY
			turn()
			assert.equal(900, scout.aggress)
			local attacks = ordersOf(CMD.ATTACK)
			assert.same({ 1, 900 }, { #attacks, attacks[1].params[1][1] })
			world.units[900] = nil
			world.ages[cell(3, 2)] = 5000
			turn(world.env.Schedule.STEP)
			assert.is_false(scout.aggress)
			assert.equal(1, militarytm.AGGRESS_ENDS.killed)
			assert.equal(cell(3, 2), scout.targetCell)
		end)

		it("forgets a prey given up once AGGRESS_LEFT is over: 1000 of them leave nothing behind", function()
			local scout = unit("armflea", 100, 100)
			SgoTeam.place(world, 900, "armck", 1, 300, 300, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = 900, set = "los", UNIT = world.DEFS[world.ids.armck] }
			world.enemies[1], world.enemyUnits[900] = ENEMY, ENEMY
			world.frame = 1000
			for id = 5000, 5999 do -- given up, and gone from sight since
				militarytm:Fail("aggress", id, 1000, 1800)
			end
			militarytm:Fail("aggress", 900, 1000, 1800)
			turn()
			assert.is_false(scout.aggress) -- given up a moment ago
			world.frame = 1000 + 1800
			militarytm.scoutPreyLook = -math.huge
			turn(0)
			assert.equal(900, scout.aggress)
			assert.is_nil(next(militarytm.FAILED.aggress))
		end)

		it("does not attack what an armed blob near it defends", function()
			local scout = unit("armflea", 100, 100)
			SgoTeam.place(world, 900, "armck", 1, 300, 300, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = 900, set = "los", UNIT = world.DEFS[world.ids.armck] }
			world.enemies[1], world.enemyUnits[900] = ENEMY, ENEMY
			world.blobs.G[1] = newBlob(1, 350, 300, 200)
			world.blobs.G[1].KNOWN.RANGE = { G = 180, A = 0, S = 0, W = 180 }
			turn()
			assert.is_false(scout.aggress)
		end)
	end)

	describe("the support", function()
		it("makes no squad: it guards the first unit of the closest active squad that it reaches", function()
			local list = army(1) -- the base
			local radar = unit("armmark")
			assert.is_true(radar.support)
			assert.is_nil(radar.squad)
			assert.equal(1, #militarytm.SUPPORTS)
			local order = world.orders[#world.orders]
			assert.same({ radar.id, CMD.GUARD, list[1].id }, { order.unit, order.commands[1], order.params[1][1] })
			assert.equal(1, militarytm.squadstm.counts.attached)
			assert.equal(54, squadOf(list[1]).force)
		end)

		it("without an active squad goes to the rally point once, and follows the first one that is active", function()
			world.ai.placementtm.leastGround = 1000
			unit("armpw", BASE_X, BASE_Z) -- at the anchor where it forms: no order
			local radar = unit("armmark", 900, 600)
			assert.equal(CMD.MOVE, world.orders[#world.orders].commands[1])
			turn()
			assert.equal(1, #world.orders)
			world.ai.placementtm.leastGround = 40
			turn()
			assert.equal(CMD.GUARD, world.orders[#world.orders].commands[1])
			assert.is_table(radar.attached)
		end)

		it("finds another squad when the unit it guards is gone", function()
			world.ai.labstm.ArmyRate = function() -- the third one waits for its force (SGO 3, task 5)
				return 1
			end
			world.ai.placementtm.leastGround = 100
			local list = army(2) -- the base
			world.ai.placementtm.leastGround = 1000
			list[3] = unit("armpw")
			local radar = unit("armmark")
			assert.equal(list[1], radar.guarded)
			list[1]:OwnerDead()
			turn()
			assert.equal(list[2], radar.guarded)
			list[2]:OwnerDead()
			turn()
			assert.is_false(radar.attached)
			assert.is_true(radar.waiting)
		end)

		it("as antiair goes with an attack only with enemy planes known and hit by one, two at most", function()
			noAnchors()
			noSplit()
			local list = army(12)
			world.blobs.G[1] = newBlob(1, 900, 100, 100)
			turn()
			local aa = { unit("armjeth"), unit("armjeth"), unit("armjeth") }
			assert.is_false(aa[1].attached)
			world.ai.strategyam = {
				LastAir = function()
					return 10
				end,
			}
			turn()
			assert.is_false(aa[1].attached) -- planes known, but none hit an attack
			SgoTeam.place(world, 950, "armthund", 1, 900, 100, SgoTeam.ENEMY_TEAM)
			list[1]:OwnerDamaged(SgoTeam.engineUnit(world, 950))
			turn()
			assert.same({ true, true, false }, { aa[1].attached ~= false, aa[2].attached ~= false, aa[3].attached })
			assert.equal(2, militarytm.squadstm.counts.aaAttack)
		end)

		it("as antiair follows a squad of defense", function()
			local list = army(1) -- the base
			local aa = unit("armjeth")
			assert.equal(list[1], aa.guarded)
		end)

		it("as antiair goes to a garrison that planes hit within its range on the air, two at most", function()
			local list = army(1) -- the base
			local air = 0
			world.ai.damageam = {
				AirDamage = function(_, x, z, radius)
					assert.is_number(x)
					assert.is_number(z)
					assert.equal(800, radius) -- the range on the air of armjeth
					return air
				end,
			}
			local aa = { unit("armjeth"), unit("armjeth"), unit("armjeth") }
			assert.same({ list[1], list[1], list[1] }, { aa[1].guarded, aa[2].guarded, aa[3].guarded })
			assert.equal(0, militarytm.squadstm.counts.aaGarrison)
			air = 100
			for _, support in ipairs(aa) do
				support.attached, support.guarded = false, false
			end
			turn()
			assert.same({ true, true, false }, { aa[1].attached ~= false, aa[2].attached ~= false, aa[3].attached })
			assert.equal(2, militarytm.squadstm.counts.aaGarrison)
		end)
	end)

	describe("the wounded", function()
		-- a nano turret of ours, built, at x, z
		local function nano(x, z)
			local id = M.newID()
			SgoTeam.place(world, id, "armnanotc", 1, x, z)
			return SgoTeam.arrived(world, id, "NanosB")
		end

		local function hit(behaviour, health)
			world.units[behaviour.id].health = health
			behaviour:OwnerDamaged(nil)
		end

		-- the unit is hit under RETREAT_HEALTH and goes to be repaired (as a retreat or an anchor would send it)
		local function wounded(behaviour)
			world.units[behaviour.id].health = 40
			militarytm:wound(behaviour)
		end

		it("stay in their squad when hit, and leave it at its anchor with a nano turret near it", function()
			world.ai.placementtm.leastGround = 200
			local list = army(4) -- 216: the base
			local SQUAD = squadOf(list[1])
			nano(600 + 1600, 100) -- out of reach of the anchor
			hit(list[1], 40)
			assert.same({ 0, 4 }, { #militarytm.WOUNDED, membersOf(SQUAD) })
			atHold(list)
			turn(301) -- the contact of the hit is over
			assert.same({ 0, 4, false }, { #militarytm.WOUNDED, membersOf(SQUAD), SQUAD.engaged })
			world.units[list[2].id].health = 60 -- over
			nano(600, 100)
			turn()
			assert.same({ 3, 162 }, { membersOf(SQUAD), SQUAD.force })
			assert.same({ list[1] }, militarytm.WOUNDED)
			local order = world.orders[#world.orders]
			assert.same({ list[1].id, CMD.MOVE }, { order.unit, order.commands[1] })
			assert.is_not_nil(order.timeout)
			assert.equal(1, militarytm.counts.wounded)
			hit(list[1], 30) -- once
			turn()
			assert.equal(1, #militarytm.WOUNDED)
		end)

		it("do not leave a garrison that is engaged", function()
			world.ai.placementtm.leastGround = 200
			local list = army(4)
			atHold(list)
			nano(600, 100)
			hit(list[1], 40) -- a hit is a contact
			turn()
			assert.same({ 0, 4 }, { #militarytm.WOUNDED, membersOf(squadOf(list[1])) })
		end)

		it(
			"stay in their squad without a nano turret within REPAIR_REACH, also when it retreats; leave it there",
			function()
				world.ai.placementtm.leastGround = 100
				local list = army(2)
				moveTo(list, 384, 384)
				nano(384 + 1600, 384) -- out of reach
				hit(list[1], 40)
				local SQUAD = squadOf(list[1])
				assert.same({ 0, 2 }, { #militarytm.WOUNDED, membersOf(SQUAD) })
				turn()
				militarytm:goBack(SQUAD) -- with the squad, not to the nano turret far away
				assert.same({ 0, 2 }, { #militarytm.WOUNDED, membersOf(SQUAD) })
				local back = 0
				for _, order in ipairs(ordersOf(CMD.MOVE)) do
					back = back + ((order.params[1][1] == 100 and order.params[1][3] == 100) and 1 or 0)
				end
				assert.equal(2, back) -- both, to the rally point
				nano(300, 100) -- near the rally point
				moveTo(list, 100, 100)
				idle(list)
				assert.same({ 1, 1 }, { #militarytm.WOUNDED, membersOf(SQUAD) })
			end
		)

		it(
			"go to the rally point without a nano turret (it was lost), and to one built since once idle there",
			function()
				world.ai.placementtm.leastGround = 100
				local list = army(2)
				moveTo(list, 384, 384)
				hit(list[1], 40)
				turn()
				militarytm:wound(list[1])
				local order = world.orders[#world.orders]
				assert.same({ CMD.MOVE, 100, 100 }, { order.commands[1], order.params[1][1], order.params[1][3] })
				nano(600, 100)
				turn()
				assert.equal(order, world.orders[#world.orders - 1]) -- the patrol of the nano turret is the last
				list[1]:OwnerIdle()
				turn()
				assert.same({ CMD.MOVE, "nano" }, { world.orders[#world.orders].commands[1], list[1].repairAt })
			end
		)

		it("are back in the squad that forms once over REPAIRED_HEALTH", function()
			world.ai.placementtm.leastGround = 100
			local list = army(2)
			nano(600, 100)
			wounded(list[1])
			world.units[list[1].id].health = 85
			turn()
			assert.equal(1, #militarytm.WOUNDED)
			world.units[list[1].id].health = 95
			turn()
			assert.equal(0, #militarytm.WOUNDED)
			assert.equal(militarytm.FORMING.bot, squadOf(list[1]))
			assert.same({ 1, 0 }, { militarytm.counts.repaired, militarytm.counts.unrepaired })
		end)

		it("are back unrepaired when idle with no health won for REPAIR_STALL frames", function()
			world.ai.placementtm.leastGround = 100
			local list = army(2)
			nano(600, 100)
			wounded(list[1])
			turn(1000) -- on the way: it waits
			assert.equal(1, #militarytm.WOUNDED)
			list[1]:OwnerIdle()
			turn(450)
			assert.equal(1, #militarytm.WOUNDED)
			turn(1)
			assert.equal(0, #militarytm.WOUNDED)
			assert.equal(1, militarytm.counts.unrepaired)
			atHold(list)
			turn() -- not again until it is hit again
			assert.equal(0, #militarytm.WOUNDED)
		end)

		it("leave the list when they die; the last unit of a squad ends its trip as repair", function()
			local list = army(1) -- the base
			nano(600, 100)
			wounded(list[1])
			assert.equal(1, militarytm.ENDED.repair)
			assert.equal(0, #militarytm.SQUADS)
			list[1]:OwnerDead()
			assert.equal(0, #militarytm.WOUNDED)
			assert.equal(1, militarytm.counts.woundedDead)
		end)

		it("count as lost on the trip they left when they die on the way, with a line wounded_dead", function()
			world.env.DebugGM.BLACKBOX = true
			world.ai.placementtm.leastGround = 100
			local list = army(2) -- the base
			local SQUAD = squadOf(list[1])
			nano(600, 100)
			wounded(list[1])
			world.frame = world.frame + 30
			list[1]:OwnerDead()
			assert.equal(1, SQUAD.LOG.TRIP.lost)
			local pattern = "^%[SGO bb%] %d+ 1 wounded_dead def=armpw at=nano frames=30 far=%d+ x=100 z=100$"
			assert.equal(1, #lines(pattern))
		end)

		it("as support stop following, and follow again once repaired", function()
			local list = army(1)
			nano(600, 100)
			local radar = unit("armmark")
			hit(radar, 40) -- alone: it follows
			assert.same({ squadOf(list[1]), false }, { radar.attached, radar.wounded })
			atHold(list)
			turn() -- with the garrison at its anchor
			assert.same({ false, true }, { radar.attached, radar.wounded })
			world.units[radar.id].health = 95
			turn()
			assert.equal(list[1], radar.guarded)
			assert.is_nil(radar.squad)
		end)
	end)

	describe("the stats", function()
		it("are a summary of the squads by state, the scouts, the trips and what the team killed and lost", function()
			world.ai.placementtm.leastGround = 150
			army(3)
			unit("armflea")
			world.frame = 1800
			militarytm:writeSummary(1800)
			local pattern = "%[SGO military%] team=1 frame=1800 summary forming=0 active=1 engaged=0 retreating=0"
				.. " squads=bot:3:hold scouts=1 trips=%- ends=over:0,retreat:0,timeout:0,urgent:0,dead:0,repair:0,joined:0,left:0,gather:0"
				.. " lost=0 scouted=0 team_killed=0 team_died=0 wounded=0 repaired=0 unrepaired=0 wounded_dead=0 split=0"
				.. " attached=0"
				.. " aa_attack=0 aa_garrison=0 chases=0 supports=0 repairing=0 joined=0 garrisoned=0 avoided=0 waited=0 interposed=0 hunts=0 raids=0 stood=0 gathered=0 form_fights=0 kites=0 kite_backs=0 orders=1 same_orders=0 orders_turn_most=1"
			assert.equal(1, #lines(pattern))
		end)

		it("are in the black box too: a line mission at the end of a trip, a line military every minute", function()
			world.env.DebugGM.BLACKBOX = true
			world.ai.placementtm.leastGround = 150
			army(3)
			militarytm:Update()
			local SQUAD = militarytm.SQUADS[1]
			SQUAD.LOG.TRIP.road, SQUAD.LOG.TRIP.arrived = 2000, 300
			militarytm:endTrip(SQUAD, "over", 1000)
			world.frame = 1800
			militarytm:Update()

			local pattern = "^%[SGO bb%] 1000 1 mission mission=hold mtype=bot squad=1 units=3 force=%d+ road=2000"
				.. " arrived=yes frames_per_1000=150 lost=0 orders=1 avoided=0 waited=0 end=over outcome=success$"
			assert.equal(1, #lines(pattern))
			pattern = "^%[SGO bb%] 1800 1 military forming=%d active=%d engaged=%d retreating=%d squads=bot:3:%a+"
				.. " scouts=0 trips=hold:1/1 ends=over:1,.* aa_attack=0 aa_garrison=0 chases=0 supports=0 repairing=0 joined=0 garrisoned=0 avoided=0 waited=0 interposed=0 hunts=0 raids=0 stood=0 gathered=0 form_fights=0 kites=0 kite_backs=0 orders=%d+"
				.. " same_orders=%d+ orders_turn_most=1 engagements=%d+ engage_ends=quiet:%d+,retreat:%d+,.* retreats=turret:%d+,.*$"
			assert.equal(1, #lines(pattern))
			pattern = "^%[SGO bb%] 1800 1 air fighters=0 bombers=0 gunships=0 air_metal=0 air_scouts=0 radar_planes=0"
				.. " enemy_air=0 enemy_aa=0 go=1%.00 aa_want=0%.00 aa_mobile=0 aa_towers=0 intercepts=0 bombs=0 bombed=0$"
			assert.equal(1, #lines(pattern))
			assert.equal(0, #lines("^%[SGO military%]")) -- STATS is off
		end)

		it(
			"the outcome of a trip (SGO 3, task 4): from how it ended; refused after an order refused; counted",
			function()
				world.ai.placementtm.leastGround = 150
				army(3)
				militarytm:Update()
				local SQUAD, squadstm = militarytm.SQUADS[1], militarytm.squadstm ---@type table, table
				local OUT = {}
				for _, how in ipairs({
					"over",
					"retreat",
					"left",
					"gather",
					"dead",
					"timeout",
					"urgent",
					"repair",
					"joined",
				}) do
					OUT[#OUT + 1] = squadstm:Outcome(SQUAD, how)
				end
				assert.same({
					"success",
					"retreat",
					"retreat",
					"retreat",
					"destroyed",
					"expired",
					"interrupted",
					"interrupted",
					"interrupted",
				}, OUT)
				SQUAD.refusedFrame = SQUAD.LOG.TRIP.frame
				assert.same(
					{ "refused", "retreat" },
					{ squadstm:Outcome(SQUAD, "timeout"), squadstm:Outcome(SQUAD, "retreat") }
				)
				militarytm:endTrip(SQUAD, "timeout", 1000)
				assert.same({ refused = 1 }, militarytm.OUTCOMES)
			end
		)
	end)

	describe("the wait of a squad that forms (SGO 3, task 5)", function()
		-- a garrison of 2 at the base, then a squad of one armpw that forms and lacks force: the labs make the army of
		-- the network at rate metal a second
		local function late(rate)
			world.ai.placementtm.leastGround = 100
			local list = army(2)
			turn()
			world.ai.placementtm.leastGround = 1000
			world.ai.labstm.ArmyRate = function(_, mtype)
				return mtype == "bot" and rate or 0
			end
			local behaviour = unit("armpw")
			return squadOf(list[1]), squadOf(behaviour)
		end

		it("waits as long as the labs take to make what it lacks, then joins the garrison", function()
			world.env.DebugGM.BLACKBOX = true
			local GARRISON, SQUAD = late(1000)
			turn()
			local WAIT = SQUAD.LOG.WAIT
			assert.same({ "forming", world.frame }, { SQUAD.state, WAIT.from })
			assert.equal(WAIT.from + math.floor(WAIT.lacking / 1000 * 30), SQUAD.waitUntil) -- no door: no way to come
			local turns = 0
			while world.frame + 11 < SQUAD.waitUntil do
				M.nextTurn()
				turn()
				turns = turns + 1
			end
			assert.same({ "forming", 2 }, { SQUAD.state, #GARRISON.MEMBERS })
			M.nextTurn()
			turn()
			assert.same({ true, 3, true }, { SQUAD.gone == true, #GARRISON.MEMBERS, turns > 0 })
			assert.equal(
				1,
				#lines(" wait squad=%d+ mtype=bot units=1 force=54 lacking=%d+ rate=1000.0 frames=%d+ joined=garrison$")
			)
		end)

		it("does not wait when no lab makes what it lacks: it joins at once", function()
			local GARRISON, SQUAD = late(0)
			turn()
			assert.same({ true, 3 }, { SQUAD.gone == true, #GARRISON.MEMBERS })
		end)

		it("does not wait when no mission lacked force", function()
			local _, SQUAD = late(10)
			world.ai.placementtm.leastGround = 10
			turn()
			assert.same({ 0, -1 }, { militarytm.lacking, SQUAD.waitUntil })
		end)
	end)

	describe("the kiting (SGO 3, task 8)", function()
		-- 4 armrock (range 475 on the ground, speed 50.7) at 100, 100, away from the base; their road home is straight
		-- to the rally point at 0, 100
		local SQUAD ---@type table

		-- an enemy unit in sight at x, z
		local function sighted(id, name, x, z)
			SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = id, UNIT = world.DEFS[world.ids[name]], set = "los" }
			world.enemies[#world.enemies + 1] = ENEMY
			world.enemyUnits[id] = ENEMY
		end

		-- the x, z of the last MOVE to the squad, nil if none
		local function lastMove()
			local MOVES = ordersOf(CMD.MOVE)
			local ORDER = MOVES[#MOVES]
			local POINT = ORDER and ORDER.params[1]
			return POINT and POINT[1], POINT and POINT[3]
		end

		before_each(function()
			noAnchors()
			world.ai.placementtm.leastGround = 1000 -- no mission: the squad stays where it is
			local list = army(4, "armrock")
			SQUAD = squadOf(list[1])
			militarytm.squadstm:centre(SQUAD)
			militarytm.squadstm.RALLY[SQUAD.mtype] = { x = 0, z = 100 }
			world.orders = {}
		end)

		it("keeps an enemy of shorter range that comes between the two ranges, and does not chase it", function()
			-- armwar: range 325, speed 45. It keeps it at 325 + 0.5 (475 - 325) = 400
			sighted(901, "armwar", 100 + 600, 100) -- beyond its range, its contact (its sight, 380, is shorter): no kite
			assert.is_false(militarytm:kite(SQUAD))
			assert.is_nil(lastMove())
			world.units[901].x = 100 + 450 -- between 400 and its range: it stays and shoots
			assert.is_true(militarytm:kite(SQUAD))
			assert.is_nil(lastMove())
			world.units[901].x = 100 + 300 -- closer: back along its road home to 400 from it
			assert.is_true(militarytm:kite(SQUAD))
			local x, z = lastMove()
			assert.same({ 0, 100 }, { x, z })
			assert.same({ 2, 1 }, { militarytm.counts.kites, militarytm.counts.kiteBacks })
		end)

		it("goes back along its road home to the distance it keeps, not toward the enemy", function()
			sighted(901, "armwar", 100 + 300, 100)
			militarytm.squadstm.RALLY[SQUAD.mtype] = { x = 100, z = 1100 } -- a road home across the line to the enemy
			assert.is_true(militarytm:kite(SQUAD))
			local x, z = lastMove()
			assert.equal(100, x)
			assert.is_true(math.abs(math.sqrt((x - 400) ^ 2 + (z - 100) ^ 2) - 400) < 1e-6)
			world.orders = {}
			militarytm.squadstm.RALLY[SQUAD.mtype] = { x = 1000, z = 100 } -- home is beyond the enemy: it fights
			assert.is_false(militarytm:kite(SQUAD))
			assert.is_nil(lastMove())
		end)

		it("does not kite an enemy as fast as or faster than its slowest unit, nor one of the same range", function()
			sighted(901, "armpw", 100 + 150, 100) -- range 180, speed 87
			assert.is_false(militarytm:kite(SQUAD))
			world.units[901].x = 100 + 2000 -- out of contact
			sighted(902, "armrock", 100 + 300, 100) -- the same range
			assert.is_false(militarytm:kite(SQUAD))
		end)

		it("does not kite with its back to the wall", function()
			sighted(901, "armwar", 100 + 300, 100)
			militarytm.UnderTurrets = function()
				return true
			end
			assert.is_false(militarytm:kite(SQUAD))
			assert.is_nil(lastMove())
		end)

		describe("engaged", function()
			-- engaged now, against a blob that makes its estimate under EXIT, with an armwar (range 325) closer than
			-- the distance it keeps (400)
			before_each(function()
				world.blobs.G[1] = newBlob(1, 100 + 300, 100, 2000)
				sighted(901, "armwar", 100 + 300, 100)
				SQUAD.engaged, SQUAD.MISSION = world.frame, { leaves = false }
			end)

			it(
				"kites before it retreats: under EXIT, in its first MIN_ENGAGE frames and after, not at the wall",
				function()
					assert.is_true(militarytm:Estimate(SQUAD, 100, 100, nil, true) < militarytm.EXIT)
					assert.is_true(militarytm:turnEngaged(SQUAD, world.frame + 1))
					assert.same({ 0, 100 }, { lastMove() })
					world.orders = {}
					assert.is_true(militarytm:turnEngaged(SQUAD, world.frame + 300))
					assert.is_nil(lastMove()) -- back to the same place: the order it has, not given again
					assert.same({ 2, 2, 1 }, {
						militarytm.counts.kites,
						militarytm.counts.kiteBacks,
						militarytm.squadstm.sameOrders,
					})
					assert.is_not.equal("retreating", SQUAD.state)
				end
			)

			it(
				"taking damage, it does not kite: the rule without it (in its first MIN_ENGAGE frames, it stays)",
				function()
					militarytm:Hurt(SQUAD, 100, world.frame)
					assert.is_false(militarytm:turnEngaged(SQUAD, world.frame + 1))
					assert.is_nil(lastMove())
					assert.equal(0, militarytm.counts.kites)
				end
			)

			it("with its back to the wall, it gathers as without kiting", function()
				militarytm.UnderTurrets = function()
					return true
				end
				local gathered = 0
				militarytm.gather = function()
					gathered = gathered + 1
					return true
				end
				assert.is_true(militarytm:turnEngaged(SQUAD, world.frame + 1))
				assert.same({ 1, 0 }, { gathered, militarytm.counts.kites })
			end)
		end)

		it(
			"asks its road home again only for another place, or from farther than a cell from where it asked",
			function()
				local asked, Path = 0, world.ai.pathgm.Path
				world.ai.pathgm.Path = function(...)
					asked = asked + 1
					return Path(...)
				end
				militarytm.squadstm.RALLY[SQUAD.mtype] = { x = -2000, z = 100 }
				sighted(901, "armwar", 100 + 200, 100)
				assert.is_true(militarytm:kite(SQUAD))
				SQUAD.centreX = 100 - 100 -- within a cell: the same road
				assert.is_true(militarytm:kite(SQUAD))
				assert.same({ 1, -100 }, { asked, (lastMove()) })
				SQUAD.centreX, world.units[901].x = 100 - 300, 0 -- farther than a cell from where it asked
				assert.is_true(militarytm:kite(SQUAD))
				assert.equal(2, asked)
				militarytm.squadstm.RALLY[SQUAD.mtype] = { x = -3000, z = 100 } -- another place
				assert.is_true(militarytm:kite(SQUAD))
				assert.equal(3, asked)
			end
		)
	end)

	describe("the air", function()
		-- a plane of the enemy in sight at x, z
		local function plane(id, name, x, z)
			SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = id, UNIT = world.DEFS[world.ids[name]], set = "los" }
			world.enemies[#world.enemies + 1] = ENEMY
			world.enemyUnits[id] = ENEMY
			militarytm:UnitEnteredLos(id, SgoTeam.ENEMY_TEAM, SgoTeam.ALLY, world.ids[name])
		end

		-- the last order of a unit
		local function lastOrder(behaviour)
			for n = #world.orders, 1, -1 do
				if world.orders[n].unit == behaviour.id then
					return world.orders[n]
				end
			end
		end

		-- a building of the enemy seen at x, z, with its health and the explosion at its death
		local function building(id, name, x, z, hp, damage, radius)
			SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
			local UNIT = world.DEFS[world.ids[name]]
			UNIT.hp, UNIT.boomDamage, UNIT.boomRadius, UNIT.boomEdge = hp, damage, radius, 0
			world.statics[id] = { id = id, UNIT = UNIT, POS = { x = x, z = z } }
		end

		it("the fighters patrol over the base from the army of the ground; the bombers wait for BOMB_UNITS", function()
			local list = { unit("armfig"), unit("armfig"), unit("armpw"), unit("armthund") }
			local SQUAD = squadOf(list[1])
			assert.same({ "airpatrol", 2, BASE_X, BASE_Z }, { -- the second joins the first one at its point
				SQUAD.MISSION and SQUAD.MISSION.name,
				membersOf(SQUAD),
				SQUAD.GOAL.x,
				SQUAD.GOAL.z,
			})
			assert.same({ CMD.MOVE, CMD.PATROL }, lastOrder(list[1]).commands)
			assert.is_true(squadOf(list[3]) ~= SQUAD and squadOf(list[4]) ~= SQUAD)
			assert.is_not_true(squadOf(list[4]).MISSION and squadOf(list[4]).MISSION.name == "bomb") -- no target
		end)

		it("merges a patrol into the one at its point: nothing is left open on the squad gone", function()
			local GONE ---@type table?
			local merge = militarytm.squadstm.merge
			militarytm.squadstm.merge = function(tm, FROM, INTO, how)
				GONE = FROM
				return merge(tm, FROM, INTO, how)
			end
			local first = unit("armfig")
			local SQUAD = squadOf(first)
			local second = unit("armfig")
			assert.is_true(GONE ~= nil and GONE ~= SQUAD and GONE.gone)
			assert.same({ SQUAD, 2 }, { squadOf(second), membersOf(SQUAD) })
			assert.is_false(GONE.LOG.TRIP.on) -- no trip started after the merge: it would never end
			assert.is_false(GONE.LOG.airpatrol.on)
			assert.is_falsy(GONE.joining)
		end)

		it("gives the patrol orders no timeout, or a game frame: the outbox drops any other", function()
			local list = { unit("armfig"), unit("armfig") }
			assert.equal("airpatrol", squadOf(list[1]).MISSION and squadOf(list[1]).MISSION.name)
			local PATROLLED = {}
			for _, order in ipairs(world.orders) do
				local timeout = order.timeout
				assert.is_true(timeout == nil or (timeout ~= math.huge and timeout == math.floor(timeout)))
				if order.commands[2] == CMD.PATROL then
					PATROLLED[order.unit] = true -- one order for each plane: '2-1' takes one unit
				end
			end
			assert.same({ [list[1].id] = true, [list[2].id] = true }, PATROLLED)
		end)

		it("stops when the antiair of the enemy, the mobile one remembered, is over a share of our planes", function()
			world.env.DebugGM.BLACKBOX = true
			local air = 300
			world.ai.labstm.AirMetal = function()
				return air, 0
			end
			assert.equal(1, militarytm:AirGo())
			for id = 960, 969 do -- 1250 of mobile antiair: 4.17 times our planes
				SgoTeam.place(world, id, "armjeth", 1, 900, 100, SgoTeam.ENEMY_TEAM)
				world.enemies[#world.enemies + 1] = { id = id, UNIT = world.DEFS[world.ids.armjeth], set = "los" }
			end
			world.frame = 300
			assert.equal(0, militarytm:AirGo())
			assert.equal(1, #lines("^%[SGO bb%] 300 1 airstop go=0%.00 antiair=1250 air=300 ratio=4%.17$"))
			for n = #world.enemies, 1, -1 do -- out of sight: remembered, half after AA_MEMORY_HALF
				world.enemies[n] = nil
			end
			world.frame = 300 + 5400
			assert.near((4 - 625 / 300) / 2.5, militarytm:AirGo(), 1e-9)
			for id = 960, 969 do
				world.units[id].dying = true
			end
			world.frame = 300 + 5400 + 300
			assert.equal(1, militarytm:AirGo()) -- dead: the air goes again
			air = 0
			assert.equal(1, militarytm:AirGo()) -- the same until the next look
		end)

		it("intercepts a bomber or a gunship near, not a fighter nor one under the antiair of the enemy", function()
			world.env.DebugGM.BLACKBOX = true
			local list = { unit("armfig"), unit("armfig") }
			local SQUAD = squadOf(list[1])
			assert.same({ "airpatrol", 2 }, { SQUAD.MISSION and SQUAD.MISSION.name, membersOf(SQUAD) })
			plane(900, "armfig", BASE_X + 500, BASE_Z) -- a fighter: harmless
			turn()
			assert.equal(0, SQUAD.STATE.airpatrol.target)
			world.threat[world.grid:RawPosToIndex(BASE_X + 600, BASE_Z)] = 100
			plane(901, "armthund", BASE_X + 600, BASE_Z) -- under the antiair of the enemy
			turn()
			assert.equal(0, SQUAD.STATE.airpatrol.target)
			plane(902, "armthund", BASE_X, BASE_Z + 300) -- the event: at once, the squad had no order in this turn
			assert.same({ 902, CMD.ATTACK }, { SQUAD.STATE.airpatrol.target, lastOrder(list[1]).commands[1] })
			world.units[902].dying = true
			turn()
			assert.same({ 0, CMD.PATROL }, { SQUAD.STATE.airpatrol.target, lastOrder(list[1]).commands[2] })
			assert.equal(1, #lines(" airpatrol squad=%d+ intercept=armthund metal=145 units=2 frames=%d+ how=killed$"))
		end)

		it("the bombers take the building whose death kills the most around it, the chain too", function()
			local FUSION, LAB = world.DEFS[world.ids.armfus], world.DEFS[world.ids.armlab]
			FUSION.category, LAB.category, LAB.metalCost = "fusion", "factory", 600
			building(800, "armfus", 800, 400, 3800, 2650, 240) -- 3350
			building(801, "armfus", 950, 400, 3800, 2650, 240) -- 150 from the first: 990 of damage, it lives
			building(802, "armmakr", 850, 450, 160, 600, 100) -- 70 from the first: it dies, and its 600 too
			building(803, "armlab", 300, 400, 3000, 670, 170) -- closer, alone, worth half: 300
			militarytm:Booms()
			local BOOM, fusion, converter = militarytm.BOOM, 0, 0
			for k = 1, militarytm.boomCount do
				fusion = BOOM.ID[k] == 800 and k or fusion
				converter = BOOM.ID[k] == 802 and k or converter
			end
			assert.equal(3350 + BOOM.VALUE[converter], militarytm:BoomValue(fusion)) -- the other fusion lives
			world.DEFS[world.ids.armfus].hp = 900 -- now it dies too: the chain
			militarytm.boomFrame = -math.huge
			militarytm:Booms()
			assert.equal(2 * 3350 + BOOM.VALUE[converter], militarytm:BoomValue(fusion))
			local list = { unit("armthund"), unit("armthund"), unit("armthund") }
			local SQUAD = squadOf(list[1])
			assert.same(
				{ "bomb", 800, 3 },
				{ SQUAD.MISSION and SQUAD.MISSION.name, SQUAD.GOAL.bombId, membersOf(SQUAD) }
			)
			local order = lastOrder(list[1])
			assert.same({ CMD.ATTACK, 800, 400 }, {
				order.commands[#order.commands],
				order.params[#order.commands][1],
				order.params[#order.commands][3],
			})
		end)

		it("its road goes around the antiair: a turn where the cells change direction", function()
			world.airChain = { cell(1, 1), cell(2, 2), cell(3, 2), cell(4, 2) }
			local count, risk = militarytm:AirRoad(world.DEFS[world.ids.armthund], 100, 100, 900, 400)
			local POS = world.grid.CELLS[cell(2, 2)].POS
			assert.same({ 2, POS.x, POS.z, 900, 400, 0 }, {
				count,
				militarytm.AIR_ROAD[1],
				militarytm.AIR_ROAD[2],
				militarytm.AIR_ROAD[3],
				militarytm.AIR_ROAD[4],
				risk,
			})
		end)

		it("the fighters escort the bombers that go: GUARD on the first one, as many as them", function()
			building(800, "armfus", 800, 400, 3800, 2650, 240)
			world.DEFS[world.ids.armfus].category = "fusion"
			local bombers = { unit("armthund"), unit("armthund"), unit("armthund") }
			local BOMBERS = squadOf(bombers[1])
			assert.equal("bomb", BOMBERS.MISSION and BOMBERS.MISSION.name)
			local fighters = { unit("armfig"), unit("armfig"), unit("armfig"), unit("armfig") }
			local SQUAD = squadOf(fighters[1])
			assert.same(
				{ "airpatrol", BOMBERS.id, 3 },
				{ SQUAD.MISSION and SQUAD.MISSION.name, SQUAD.GOAL.airEscort, membersOf(SQUAD) }
			)
			assert.same({ CMD.GUARD, BOMBERS.MEMBERS[1].id }, {
				lastOrder(fighters[1]).commands[1],
				lastOrder(fighters[1]).params[1][1],
			})
			world.statics[800] = nil -- bombed: the bombers go home, then the escort is over, the fighters patrol
			turn()
			turn()
			assert.same({ "airpatrol", 0 }, { SQUAD.MISSION and SQUAD.MISSION.name, SQUAD.GOAL.airEscort })
		end)
	end)

	describe("the core, method by method", function()
		before_each(function()
			noAnchors()
			world.ai.placementtm.leastGround = 1000 -- no squad takes the base: they stay forming
		end)

		it("assign: the squad goes only with the force of the need, whole up to SPLIT times it", function()
			local list = army(4) -- 216
			local SQUAD = squadOf(list[1])
			local orders = #world.orders
			assert.is_false(militarytm:assign(SQUAD, M.mission(217, 2000, 2000), false))
			assert.same({ "forming", 4, orders }, { SQUAD.state, membersOf(SQUAD), #world.orders })
			assert.is_true(militarytm:assign(SQUAD, M.mission(216, 2000, 2000), false))
			assert.same({ "active", 4, 2000, 2000 }, { SQUAD.state, membersOf(SQUAD), SQUAD.GOAL.x, SQUAD.GOAL.z })
			assert.equal(4, fightsTo(2000, 2000)) -- one order to the whole squad: a FIGHT each
			assert.is_nil(militarytm.FORMING.bot)
		end)

		it("assign: split leaves the cheapest beyond SPLIT times the need, forming at the rally point", function()
			local list = army(3)
			list[4] = unit("armwar") -- 270: 432 in all
			local SQUAD = squadOf(list[1])
			world.ai.placementtm.leastGround = 40
			assert.is_true(militarytm:assign(SQUAD, M.mission(100, 2000, 2000), false)) -- keeps 150 at least
			assert.same({ 1, 270 }, { membersOf(SQUAD), SQUAD.force })
			local REST = militarytm.FORMING.bot
			assert.same({ "forming", 3, 162 }, { REST.state, membersOf(REST), REST.force })
		end)

		it("assign: urgent skips the need and the split", function()
			local list = army(2)
			local SQUAD = squadOf(list[1])
			world.ai.placementtm.leastGround = 40
			assert.is_true(militarytm:assign(SQUAD, M.mission(5000, 2000, 2000), true))
			assert.same({ "active", 2 }, { SQUAD.state, membersOf(SQUAD) })
			assert.is_nil(militarytm.FORMING.bot)
		end)

		it("assign: keeps the same goal with no order, and joins the squad of the mission there", function()
			local MISSION = M.mission(100, 2000, 2000, true)
			local first = army(2)
			local FIRST = squadOf(first[1])
			assert.is_true(militarytm:assign(FIRST, MISSION, false))
			local orders = #world.orders
			assert.is_true(militarytm:assign(FIRST, MISSION, false)) -- the same goal: nothing to do
			assert.equal(orders, #world.orders)
			local second = unit("armpw")
			local SECOND = squadOf(second)
			MISSION.Need = function()
				return 1000 -- 162 there with it: not enough
			end
			assert.is_false(militarytm:assign(SECOND, MISSION, false))
			MISSION.Need = function()
				return 150
			end
			assert.is_true(militarytm:assign(SECOND, MISSION, false))
			assert.same({ 3, true }, { membersOf(FIRST), SECOND.gone })
		end)

		it("turnSquad: an active squad whose mission is over goes back to the rally point", function()
			local list = army(2)
			local SQUAD = squadOf(list[1])
			local MISSION = M.mission(100, 2000, 2000)
			militarytm:assign(SQUAD, MISSION, false)
			M.nextTurn()
			MISSION.over = true
			militarytm:turnSquad(SQUAD, world.frame)
			assert.same({ "retreating", "home", false }, { SQUAD.state, SQUAD.backKind, SQUAD.MISSION })
		end)

		it("turnSquad: an active squad not there at its timeout goes back; a retreat at its timeout is back", function()
			local list = army(2)
			local SQUAD = squadOf(list[1])
			militarytm:assign(SQUAD, M.mission(100, 2000, 2000), false)
			M.nextTurn()
			militarytm:turnSquad(SQUAD, SQUAD.timeout - 1)
			assert.equal("active", SQUAD.state)
			M.nextTurn()
			militarytm:turnSquad(SQUAD, SQUAD.timeout)
			assert.same({ "retreating", false }, { SQUAD.state, SQUAD.MISSION })
			M.nextTurn()
			militarytm:turnSquad(SQUAD, SQUAD.timeout)
			assert.same({ "forming", SQUAD }, { SQUAD.state, militarytm.FORMING.bot })
		end)

		it("turnSquad: nothing for a squad that had an order in this turn", function()
			local list = army(2)
			local SQUAD = squadOf(list[1])
			local MISSION = M.mission(100, 2000, 2000)
			militarytm:assign(SQUAD, MISSION, false)
			MISSION.over = true
			militarytm:turnSquad(SQUAD, world.frame)
			assert.same({ "active", MISSION }, { SQUAD.state, SQUAD.MISSION })
		end)

		it("leave: the force goes down with each unit, and the squad is gone with the last", function()
			local list = army(3)
			local SQUAD = squadOf(list[1])
			militarytm.squadstm:leave(list[1], "dead")
			assert.same({ 2, 108, 2 }, { membersOf(SQUAD), SQUAD.force, militarytm.UNITS_OF.bot })
			militarytm.squadstm:leave(list[2], "dead")
			militarytm.squadstm:leave(list[3], "dead")
			assert.same({ 0, true, 0 }, { membersOf(SQUAD), SQUAD.gone, #militarytm.SQUADS })
			assert.is_nil(list[3].squad)
		end)

		it("Timeout: the road over the speed, twice, and TIMEOUT_MARGIN; the margin alone without a speed", function()
			world.frame = 1000
			assert.equal(1000 + 400 / 40 * 30 * 2 + TIMEOUT_MARGIN, militarytm.squadstm:Timeout(40, 400))
			assert.equal(1000 + TIMEOUT_MARGIN, militarytm.squadstm:Timeout(0, 400))
			assert.equal(1000 + TIMEOUT_MARGIN, militarytm.squadstm:Timeout(40, math.huge))
		end)

		it(
			"the trace of the failures (SGO 3, task 4): it holds till its frame, not with twice the force or else known",
			function()
				militarytm:Fail("bomb", 900, 1000, 300, 400, 50, 120)
				assert.same({ true, true, false, false, true, false }, {
					militarytm:Failed("bomb", 900, 1000),
					militarytm:Failed("bomb", 900, 1299, 799, 50),
					militarytm:Failed("bomb", 900, 1299, 800, 50), -- twice the force
					militarytm:Failed("bomb", 900, 1299, 400, 51), -- what is known of the target changed
					militarytm:Failed("bomb", 900, 1299, 400, nil),
					militarytm:Failed("bomb", 901, 1000),
				})
				assert.same(
					{ 120, 0 },
					{ militarytm:FailedCost("bomb", 900, 1299), militarytm:FailedCost("bomb", 900, 1300) }
				)
				militarytm:Fail("bomb", 900, 1100, 300, 200, 50, 30) -- while it holds: the last frame, the most force, lost added
				local RECORD = militarytm.FAILED.bomb[900]
				assert.same({ 1400, 400, 150 }, { RECORD.till, RECORD.force, RECORD.lost })
				assert.is_false(militarytm:Failed("bomb", 900, 1400))
				assert.is_nil(militarytm.FAILED.bomb[900]) -- past its frame: removed
				militarytm:Fail("hunt", 900, 1000, 450, 0, nil, 0, 7) -- of the squad 7 only
				assert.same({ true, false, true }, {
					militarytm:Failed("hunt", 900, 1000, nil, nil, 7),
					militarytm:Failed("hunt", 900, 1000, nil, nil, 8),
					militarytm:Failed("hunt", 900, 1000),
				})
				militarytm:Fail("raid", 900, 1000, 900)
				militarytm:forgetFailed("raid", 1899)
				assert.is_table(militarytm.FAILED.raid[900])
				militarytm:forgetFailed("raid", 1900)
				assert.is_nil(militarytm.FAILED.raid[900])
			end
		)
	end)
end)
