---@diagnostic disable: undefined-field, inject-field, need-check-nil

local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local TIMEOUT_MARGIN = 300

describe("SGO MilitaryTM and MilitaryB", function()
	local CIRCLE = 800 -- the circle of every squad here (MilitaryTM:Circle), but where a test sets another
	local function circle()
		return CIRCLE
	end
	local world ---@type table
	local militarytm ---@type table

	local M ---@type table the military world of SgoTeam and its helpers
	local cell, newBlob, unit, army, ordersOf, turn, fightsTo, moveTo
	local atBase, squadOf, lines, membersOf, seen
	local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z

	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		militarytm.Circle = circle
		cell, newBlob, unit, army, ordersOf, turn, fightsTo, moveTo =
			M.cell, M.newBlob, M.unit, M.army, M.ordersOf, M.turn, M.fightsTo, M.moveTo
		atBase, squadOf, lines, membersOf, seen = M.atBase, M.squadOf, M.lines, M.membersOf, M.seen
	end)

	describe("the squads", function()
		it("form at the rally point, one for every network, none for the scouts", function()
			army(2)
			local tank = unit("armtank")
			unit("armflea")
			local bot = militarytm.FORMING.bot
			assert.same({ 2, 108 }, { #bot.MEMBERS, bot.force })
			assert.same({ militarytm.FORMING.veh, 80 }, { squadOf(tank), squadOf(tank).force })
			assert.equal(1, #M.scouttm.SCOUTS)
			assert.equal(0, #world.orders)
		end)

		it("form at the rally point with a base too", function()
			local list = army(4)
			local third = unit("armpw", 900, 600) -- from another lab: to the rally point
			assert.equal(CMD.MOVE, world.orders[#world.orders].commands[1])
			local SQUAD = squadOf(list[1])
			assert.equal(5, membersOf(SQUAD))
			assert.equal(SQUAD, squadOf(third))
			assert.equal(0, fightsTo(BASE_X, BASE_Z))
			turn()
			assert.same({ SQUAD }, militarytm.SQUADS)
		end)

		it("lose the force when their units die, and are gone with the last one", function()
			local list = army(3) -- 162, forming
			local SQUAD = squadOf(list[1])
			list[1]:OwnerDead()
			assert.equal(108, SQUAD.force)
			list[2]:OwnerDead()
			list[3]:OwnerDead()
			assert.equal(0, #militarytm.SQUADS)
			assert.is_true(SQUAD.gone)
			assert.equal(3, militarytm.counts.lost)
		end)
	end)

	describe("the orders to a squad", function()
		it("gives a squad at most one order a turn: what an event cannot order waits for the turn", function()
			local list = army(1)
			local SQUAD = squadOf(list[1])
			militarytm:OrderSquad(SQUAD, CMD.MOVE, 500, 500) -- its order in this turn
			unit("armpw") -- the event: it may not order the squad in this turn
			assert.equal(2, membersOf(SQUAD))
			world.blobs.G[1] = newBlob(1, 200, 100, 10) -- in contact
			militarytm:turnSquad(SQUAD)
			assert.equal(0, fightsTo(200, 100))
			turn()
			assert.equal(2, fightsTo(200, 100))
			assert.equal(1, militarytm.turnOrdersMost)
		end)

		it(
			"gives a squad the order it has once: again for another point, other units, another kind, or later",
			function()
				local list = army(3)
				local SQUAD = squadOf(list[1])
				local function order(x, far) -- far: how far it is, 1000 elmos if nil
					M.nextTurn()
					local before = #world.orders
					SQUAD.centreX, SQUAD.centreZ = x, 500 - (far or 1000)
					assert.is_true(militarytm:OrderSquad(SQUAD, CMD.MOVE, x, 500))
					return (#world.orders - before) / 3 -- an order a unit
				end
				assert.equal(1, order(500))
				local timeout = SQUAD.timeout
				assert.same({ 0, 1 }, { order(500), militarytm.sameOrders }) -- the one it has: not given again
				assert.same({ timeout, false }, { SQUAD.timeout, militarytm:mayOrder(SQUAD) }) -- but a turn with an order
				assert.equal(1, order(600)) -- another point
				list[2]:OrderOnUnit(CMD.GUARD, list[1].id)
				assert.equal(1, order(600)) -- after an order of another kind
				assert.equal(1, order(600, 3000)) -- a later timeout
				assert.equal(0, order(600, 1000)) -- an earlier one: the order it has is enough
				SQUAD.members = SQUAD.members + 1
				assert.equal(1, order(600)) -- other units
				world.frame = SQUAD.timeout
				assert.equal(1, order(600)) -- its order dropped
				assert.same({ 6, 2 }, { militarytm.orders, militarytm.sameOrders })
			end
		)

		it("counts no order for a unit idle without the rest of a queue, one for the next part of a rest", function()
			local list = army(3)
			local SQUAD = squadOf(list[1])
			assert.is_true(militarytm:OrderSquad(SQUAD, CMD.MOVE, 500, 500))
			local before = militarytm.unitOrders
			list[1]:OwnerIdle()
			assert.equal(before, militarytm.unitOrders)
			M.nextTurn()
			assert.is_true(militarytm:OrderSquad(SQUAD, CMD.MOVE, 500, 500))
			assert.same({ before, 1 }, { militarytm.unitOrders, militarytm.sameOrders }) -- the one it has: not given again
			local CMDS, PARAMS = {}, {}
			for n = 1, 25 do -- more than a message holds: a rest is kept
				CMDS[n], PARAMS[n] = CMD.MOVE, { 100, 0, 100 }
			end
			list[1]:GiveQueue(CMDS, PARAMS)
			assert.equal(before + 1, militarytm.unitOrders)
			list[1]:OwnerIdle() -- where the first part ends: the rest goes
			assert.equal(before + 2, militarytm.unitOrders)
			assert.equal(5, #world.orders[#world.orders].commands)
		end)

		it("turns a squad in contact in React, the others and the army in Plan, every squad once in Update", function()
			world.blobs.G[1] = newBlob(1, 1000, 700, 10)
			local list = army(12)
			local SQUAD = squadOf(list[1])
			turn()
			local TURNED, armies = {}, 0 -- armies: the turns of the army (planStart)
			local turnSquad, planStart = militarytm.turnSquad, militarytm.planStart
			function militarytm.turnSquad(tm, S)
				TURNED[#TURNED + 1] = S == SQUAD
				return turnSquad(tm, S)
			end
			function militarytm.planStart(tm, frame)
				armies = armies + 1
				return planStart(tm, frame)
			end
			militarytm:React()
			militarytm:Plan()
			assert.same({ { true }, 1 }, { TURNED, armies }) -- out of contact: Plan only
			list[2]:OwnerDamaged(nil)
			TURNED = {}
			militarytm:Plan()
			militarytm:React()
			assert.same({ { true }, 2 }, { TURNED, armies }) -- in contact: React only, and no army there
			TURNED = {}
			militarytm:Update()
			assert.same({ { true }, 3 }, { TURNED, armies })
		end)
	end)

	it("the zone of the base is looked at again when the base centre moves, with the black box only", function()
		local asked = 0
		world.ai.zonesgm = {
			BaseZone = function()
				asked = asked + 1
				return 3
			end,
		}
		militarytm:baseZoneAt(300, 300)
		assert.equal(0, asked)
		world.env.DebugGM.BLACKBOX = true
		militarytm:baseZoneAt(300, 300)
		militarytm:baseZoneAt(300, 300)
		assert.same({ 1, 3 }, { asked, militarytm.baseZone })
		militarytm:baseZoneAt(400, 300)
		assert.equal(2, asked)
	end)

	describe("the estimate of a fight", function()
		local SQUAD, list ---@type table, table

		-- a squad of 12 armpw (648 metal: 1080 dps, 4440 hp), a weak blob at 1000, 700, now at 200, 100
		before_each(function()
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

		it("estimates the squad and our turrets near against the blobs near, and the target wherever it is", function()
			enemy(600, 100, 324) -- half of the metal: 2
			enemy(1010, 600, 5000) -- too far: not in it
			world.blobs.G[1].KNOWN.THREAT.G = 0 -- the target, far too
			assert.equal(2, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.is_true(militarytm:Estimate(SQUAD, 200, 100, world.blobs.G[3]) < 0.2) -- the target counts
			SgoTeam.place(world, 500, "armllt", 1, 300, 300)
			world.turrets[1] = {
				id = 500,
				x = world.units[500].x,
				z = world.units[500].z,
				UNIT = world.DEFS[world.ids.armllt],
				INDEX = cell(2, 2),
			}
			assert.equal((648 + 85) / 324, militarytm:Estimate(SQUAD, 200, 100, nil))
			assert.equal(85, militarytm.FIGHT.turrets)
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
		end)

		it("counts the metal of the dots of the radar of a blob that hit the layer of the squad", function()
			enemy(600, 100, 0)
			world.blobs.G[2].GUESS.metal, world.blobs.G[2].GUESS.THREAT.G = 324, 324
			assert.equal(2, militarytm:Estimate(SQUAD, 200, 100, nil))
		end)
	end)

	describe("the timeout", function()
		it("is in every order of a squad: the road over the speed of the slowest unit, twice, and a margin", function()
			local list = army(2)
			unit("armham") -- 46.2 elmos a second
			militarytm:centre(squadOf(list[1]))
			militarytm:OrderSquad(squadOf(list[1]), CMD.FIGHT, BASE_X, BASE_Z)
			local order = ordersOf(CMD.FIGHT)[3]
			local road = math.sqrt(2 * 284 * 284)
			assert.equal(world.frame + math.floor(road / 46.2 * 30 * 2) + TIMEOUT_MARGIN, order.timeout)
		end)
	end)

	describe("the support", function()
		it("makes no squad, and goes to the rally point once", function()
			unit("armpw")
			local radar = unit("armmark", 900, 600)
			assert.is_true(radar.support)
			assert.is_nil(radar.squad)
			assert.equal(1, #militarytm.SUPPORTS)
			assert.equal(CMD.MOVE, world.orders[#world.orders].commands[1])
			turn()
			assert.equal(1, #world.orders)
			radar:OwnerDead()
			assert.equal(0, #militarytm.SUPPORTS)
		end)
	end)

	-- order 126
	it("a wounded unit stays in its squad, at the rally point beside a nano turret too: no order", function()
		local list = army(2)
		atBase(list)
		turn()
		local SQUAD, id = squadOf(list[1]), M.newID()
		SgoTeam.place(world, id, "armnanotc", 1, BASE_X + 200, BASE_Z)
		SgoTeam.arrived(world, id, "NanosB")
		SQUAD.rallyX, SQUAD.rallyZ = BASE_X, BASE_Z
		world.units[list[1].id].health = 10
		local mark = #world.orders
		turn(301)
		assert.same({ SQUAD, 2, mark }, { squadOf(list[1]), membersOf(SQUAD), #world.orders })
	end)

	describe("the stats", function()
		it("are a summary of the squads, the scouts and what the team killed and lost", function()
			local SQUAD = squadOf(army(3)[1])
			militarytm:OrderSquad(SQUAD, CMD.MOVE, BASE_X, BASE_Z)
			unit("armflea")
			world.frame = 1800
			militarytm:writeSummary(1800)
			local pattern = "%[SGO military%] team=1 frame=1800 summary forming=1 squads=bot:3:forming scouts=1 lost=0"
				.. " scouted=0 team_killed=0 team_died=0 supports=0 form_fights=0 orders=1 same_orders=0 orders_turn_most=1"
				.. " retreats=cover:0$"
			assert.equal(1, #lines(pattern))
		end)

		it("are in the black box too: a line military every minute", function()
			world.env.DebugGM.BLACKBOX = true
			militarytm:OrderSquad(squadOf(army(3)[1]), CMD.MOVE, BASE_X, BASE_Z)
			world.frame = 1800
			militarytm:Update()
			M.airtm:Update()

			local pattern = "^%[SGO bb%] 1800 1 military forming=%d squads=bot:3:%a+ scouts=0 lost=0 .* supports=0"
				.. " form_fights=0 orders=%d+ same_orders=%d+ orders_turn_most=1 retreats=cover:%d+$"
			assert.equal(1, #lines(pattern))
			pattern = "^%[SGO bb%] 1800 1 air fighters=0 bombers=0 gunships=0 air_metal=0 air_scouts=0 radar_planes=0"
				.. " enemy_air=0 enemy_aa=0 go=1%.00 aa_want=0 aa_mobile=0 aa_towers=0 bombs=0 bombed=0$"
			assert.equal(1, #lines(pattern))
			assert.equal(0, #lines("^%[SGO military%]")) -- STATS is off
		end)
	end)

	describe("the core, method by method", function()
		it("turnSquad: nothing for a squad that had an order in this turn", function()
			local SQUAD = squadOf(army(2)[1])
			militarytm:OrderSquad(SQUAD, CMD.MOVE, 500, 500)
			local looked = 0
			militarytm.postSquad = function()
				looked = looked + 1
			end
			militarytm:turnSquad(SQUAD)
			assert.equal(0, looked)
			M.nextTurn()
			militarytm:turnSquad(SQUAD)
			assert.equal(1, looked)
		end)

		it(
			"leave: the force goes down with each unit, the squad is gone with the last; Dismiss: its network",
			function()
				local list = army(3)
				local SQUAD = squadOf(list[1])
				militarytm:leave(list[1])
				assert.same({ 2, 108, 3 }, { membersOf(SQUAD), SQUAD.force, militarytm.UNITS_OF.bot }) -- lent back: of the army still
				militarytm:Dismiss(list[1])
				assert.same({ 2, 108 }, { militarytm.UNITS_OF.bot, (militarytm:Force()) })
				militarytm:leave(list[2])
				militarytm:leave(list[3])
				assert.same({ 0, true, 0 }, { membersOf(SQUAD), SQUAD.gone, #militarytm.SQUADS })
				assert.is_nil(list[3].squad)
			end
		)

		it("Timeout: the road over the speed, twice, and TIMEOUT_MARGIN; the margin alone without a speed", function()
			world.frame = 1000
			assert.equal(1000 + 400 / 40 * 30 * 2 + TIMEOUT_MARGIN, world.env.MilitaryB.Timeout(40, 400))
			assert.equal(1000 + TIMEOUT_MARGIN, world.env.MilitaryB.Timeout(0, 400))
			assert.equal(1000 + TIMEOUT_MARGIN, world.env.MilitaryB.Timeout(40, math.huge))
		end)
	end)
end)
