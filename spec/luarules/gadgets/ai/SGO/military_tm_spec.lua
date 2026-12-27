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
			assert.equal(1, #militarytm.SCOUTS)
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
			militarytm:turnSquad(SQUAD, world.frame)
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
			function militarytm.turnSquad(tm, S, frame)
				TURNED[#TURNED + 1] = S == SQUAD
				return turnSquad(tm, S, frame)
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

	it("the zone of the base is looked at again when the base centre moves", function()
		local asked = 0
		world.ai.zonesgm = {
			BaseZone = function()
				asked = asked + 1
				return 3
			end,
		}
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

	describe("the scouts", function()
		it("are also the units of the army that LabsTM made for a lot of scouts (AlliesAM)", function()
			local scoutID = M.nextID + 1
			world.ai.alliesam.PurposeOfUnit = function(_, _, unitID)
				return unitID == scoutID and "scout" or nil
			end
			local scout = unit("armpw")
			local other = unit("armpw")
			assert.same({ true, false }, { scout.isScout, other.isScout })
			assert.same({ scout }, militarytm.SCOUTS)
			assert.is_nil(scout.squad)
		end)

		it("as a radar plane flies over the line, back toward the base out of the antiair", function()
			world.env.DebugGM.BLACKBOX = true
			local scout = unit("armflea", 100, 100)
			scout.radarPlane = true
			world.ai.tactictm.ClosestFront = function() -- the point of the line closest to the enemy
				return 896, 640
			end
			world.ai.alliesam.Base = function()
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
			militarytm:scoutDanger(scout, "hit")
			turn()
			assert.same(
				{ 896, 640 },
				{ world.orders[#world.orders].params[1][1], world.orders[#world.orders].params[1][3] }
			)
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
				world.ai.staticam.Entries = function()
					return {}
				end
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
			world.ai.enemyam.STARTS, world.ai.enemyam.DEAD = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }, {}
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
			world.ai.enemyam.STARTS, world.ai.enemyam.DEAD = { [SgoTeam.ENEMY_TEAM] = { x = 900, z = 700 } }, {}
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
			world.ai.enemyam.DEAD[SgoTeam.ENEMY_TEAM] = true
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

		it(
			"picks again in the turn of the hunt when an enemy that can hit it is seen on its road, and avoids the place",
			function()
				local scout = unit("armflea", 100, 100)
				world.ages[cell(3, 2)] = 5000
				world.ages[cell(2, 2)] = 4000
				turn()
				assert.equal(cell(3, 2), scout.targetCell)
				seen(900, "armflea", 760, 300)
				militarytm:Hunt()
				assert.equal(cell(2, 2), scout.targetCell)
				assert.equal(1, #militarytm.DANGERS)
				assert.equal(1, militarytm.SCOUT_ENDS.danger)
				local orders = #world.orders
				seen(901, "armck", 600, 300) -- unarmed: no danger
				militarytm:Hunt()
				assert.equal(orders, #world.orders)
				militarytm:UnitDead(SgoTeam.engineUnit(world, 900))
				assert.same({}, militarytm.DANGERS)
			end
		)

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

		it("a prey given up is attacked again only after an arrival", function()
			local scout = unit("armflea", 100, 100)
			SgoTeam.place(world, 900, "armck", 1, 300, 300, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = 900, set = "los", UNIT = world.DEFS[world.ids.armck] }
			world.enemies[1], world.enemyUnits[900] = ENEMY, ENEMY
			world.ages[cell(3, 2)] = 5000
			turn()
			assert.equal(900, scout.aggress)
			militarytm:endAggress(scout, "gone", world.frame)
			militarytm.scoutPreyLook = -math.huge
			turn(world.env.Schedule.STEP)
			assert.same({ false, cell(3, 2) }, { scout.aggress, scout.targetCell })
			world.units[scout.id].x, world.units[scout.id].z = 640, 384
			militarytm.scoutPreyLook = -math.huge
			turn(world.env.Schedule.STEP)
			assert.same({ 1, 900, {} }, { militarytm.SCOUT_ENDS.arrived, scout.aggress, scout.LEFT })
		end)

		it("does not attack what an armed enemy near it defends", function()
			local scout = unit("armflea", 100, 100)
			SgoTeam.place(world, 900, "armck", 1, 300, 300, SgoTeam.ENEMY_TEAM)
			local ENEMY = { id = 900, set = "los", UNIT = world.DEFS[world.ids.armck] }
			world.enemies[1], world.enemyUnits[900] = ENEMY, ENEMY
			world.enemies[2] = { id = 901, set = "los", UNIT = world.DEFS[world.ids.armpw], x = 350, z = 300 }
			turn()
			assert.is_false(scout.aggress)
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

		-- the last order given to the unit (the lines of the others come after it, order 23)
		local function lastOf(behaviour)
			for n = #world.orders, 1, -1 do
				if world.orders[n].unit == behaviour.id then
					return world.orders[n]
				end
			end
		end

		-- the unit is hit under RETREAT_HEALTH and goes to be repaired (as the rally point would send it)
		local function wounded(behaviour)
			world.units[behaviour.id].health = 40
			militarytm:wound(behaviour)
		end

		it("stay in their squad when hit, and leave it where it forms with a nano turret near it", function()
			local list = army(4) -- 216, forming at the rally point
			local SQUAD = squadOf(list[1])
			nano(600 + 1600, 100) -- out of reach of the rally point
			hit(list[1], 40)
			assert.same({ 0, 4 }, { #militarytm.WOUNDED, membersOf(SQUAD) })
			turn(301) -- the contact of the hit is over
			assert.same({ 0, 4 }, { #militarytm.WOUNDED, membersOf(SQUAD) })
			world.units[list[2].id].health = 60 -- over
			nano(600, 100)
			turn()
			assert.same({ 3, 162 }, { membersOf(SQUAD), SQUAD.force })
			assert.same({ list[1] }, militarytm.WOUNDED)
			local order = lastOf(list[1])
			assert.same({ list[1].id, CMD.MOVE }, { order.unit, order.commands[1] })
			assert.is_not_nil(order.timeout)
			assert.equal(1, militarytm.counts.wounded)
			hit(list[1], 30) -- once
			turn()
			assert.equal(1, #militarytm.WOUNDED)
		end)

		it("do not leave a squad in contact", function()
			world.frame = 30 -- a contact at frame 0 is none
			local list = army(4)
			nano(600, 100)
			hit(list[1], 40) -- a hit is a contact
			turn()
			assert.same({ 0, 4 }, { #militarytm.WOUNDED, membersOf(squadOf(list[1])) })
		end)

		it("stay in their squad without a nano turret within REPAIR_REACH; leave it at the rally point", function()
			local list = army(2)
			moveTo(list, 384, 384)
			nano(384 + 1600, 384) -- out of reach
			hit(list[1], 40)
			local SQUAD = squadOf(list[1])
			assert.same({ 0, 2 }, { #militarytm.WOUNDED, membersOf(SQUAD) })
			turn()
			assert.same({ 0, 2 }, { #militarytm.WOUNDED, membersOf(SQUAD) }) -- not to the nano turret far away
			-- at its rally point, a nano turret near: WoundedAtRally
			nano(300, 100)
			moveTo(list, 100, 100)
			turn(301)
			assert.same({ 1, 1 }, { #militarytm.WOUNDED, membersOf(SQUAD) })
		end)

		it(
			"go to the rally point without a nano turret (it was lost), and to one built since once idle there",
			function()
				local list = army(2)
				moveTo(list, 384, 384)
				hit(list[1], 40)
				turn()
				militarytm:wound(list[1])
				local order = lastOf(list[1])
				assert.same({ CMD.MOVE, 100, 100 }, { order.commands[1], order.params[1][1], order.params[1][3] })
				nano(600, 100)
				turn()
				assert.equal(order, lastOf(list[1])) -- not before it is idle there
				list[1]:OwnerIdle()
				turn()
				assert.same({ CMD.MOVE, "nano" }, { lastOf(list[1]).commands[1], list[1].repairAt })
			end
		)

		it("are back in the squad that forms once over REPAIRED_HEALTH", function()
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

		it("stay by their nano turret whatever the time, and are back unrepaired once it is dead", function()
			local list = army(2)
			local NANO = nano(600, 100)
			wounded(list[1])
			turn(1000) -- on the way
			assert.equal(1, #militarytm.WOUNDED)
			moveTo({ list[1] }, 400, 100)
			list[1]:OwnerIdle()
			turn(10000)
			assert.equal(1, #militarytm.WOUNDED)
			SgoTeam.dead(world, NANO.id)
			turn()
			assert.equal(0, #militarytm.WOUNDED)
			assert.equal(1, militarytm.counts.unrepaired)
			nano(600, 100)
			atBase(list)
			turn() -- not again until it is hit again
			assert.equal(0, #militarytm.WOUNDED)
		end)

		it("leave the list when they die; a squad is gone with its last unit", function()
			local list = army(1)
			nano(600, 100)
			wounded(list[1])
			assert.equal(0, #militarytm.SQUADS)
			list[1]:OwnerDead()
			assert.equal(0, #militarytm.WOUNDED)
			assert.equal(1, militarytm.counts.woundedDead)
		end)

		it("that die on the way have a line wounded_dead", function()
			world.env.DebugGM.BLACKBOX = true
			local list = army(2)
			nano(600, 100)
			wounded(list[1])
			world.frame = world.frame + 30
			list[1]:OwnerDead()
			local pattern = "^%[SGO bb%] %d+ 1 wounded_dead def=armpw at=nano frames=30 far=%d+ x=100 z=100$"
			assert.equal(1, #lines(pattern))
		end)
	end)

	describe("the stats", function()
		it("are a summary of the squads, the scouts and what the team killed and lost", function()
			local SQUAD = squadOf(army(3)[1])
			militarytm:OrderSquad(SQUAD, CMD.MOVE, BASE_X, BASE_Z)
			unit("armflea")
			world.frame = 1800
			militarytm:writeSummary(1800)
			local pattern = "%[SGO military%] team=1 frame=1800 summary forming=1 active=0 engaged=0 retreating=0"
				.. " squads=bot:3:forming scouts=1 trips=%- ends=over:0,retreat:0,timeout:0,dead:0,repair:0,joined:0,left:0,gather:0,recall:0"
				.. " lost=0 scouted=0 team_killed=0 team_died=0 wounded=0 repaired=0 unrepaired=0 wounded_dead=0"
				.. " attached=0"
				.. " aa_attack=0 aa_garrison=0 supports=0 repairing=0 joined=0 avoided=0 waited=0 raids=0 gathered=0 form_fights=0 kites=0 kite_backs=0 orders=1 same_orders=0 orders_turn_most=1"
			assert.equal(1, #lines(pattern))
		end)

		it("are in the black box too: a line military every minute", function()
			world.env.DebugGM.BLACKBOX = true
			militarytm:OrderSquad(squadOf(army(3)[1]), CMD.MOVE, BASE_X, BASE_Z)
			world.frame = 1800
			militarytm:Update()

			local pattern = "^%[SGO bb%] 1800 1 military forming=%d active=%d engaged=%d retreating=%d squads=bot:3:%a+"
				.. " scouts=0 trips=%- ends=over:0,.* aa_attack=0 aa_garrison=0 supports=0 repairing=0 joined=0 avoided=0 waited=0 raids=0 gathered=0 form_fights=0 kites=0 kite_backs=0 orders=%d+"
				.. " same_orders=%d+ orders_turn_most=1 engagements=%d+ engage_ends=quiet:%d+,retreat:%d+,.* retreats=turret:%d+,.*$"
			assert.equal(1, #lines(pattern))
			pattern = "^%[SGO bb%] 1800 1 air fighters=0 bombers=0 gunships=0 air_metal=0 air_scouts=0 radar_planes=0"
				.. " enemy_air=0 enemy_aa=0 go=1%.00 aa_want=0 aa_mobile=0 aa_towers=0 bombs=0 bombed=0$"
			assert.equal(1, #lines(pattern))
			assert.equal(0, #lines("^%[SGO military%]")) -- STATS is off
		end)
	end)

	describe("the air", function()
		-- order 77: the planes are the mission air, alone; the missions of the squads of planes are tried without it
		before_each(function()
			militarytm.MISSIONS.air.Accepts = function()
				return false
			end
		end)

		-- a building of the enemy seen at x, z, with its health and the explosion at its death
		local function building(id, name, x, z, hp, damage, radius)
			SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
			local UNIT = world.DEFS[world.ids[name]]
			UNIT.hp, UNIT.boomDamage, UNIT.boomRadius, UNIT.boomEdge = hp, damage, radius, 0
			world.statics[id] = { id = id, UNIT = UNIT, POS = { x = x, z = z } }
		end

		it("stops when the antiair of the enemy, the mobile one remembered, is over a share of our planes", function()
			world.env.DebugGM.BLACKBOX = true
			local air = 300
			world.ai.alliesam.AirMetal = function()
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
			local DEF = world.DEFS[world.ids.armthund]
			assert.equal(800, BOOM.ID[militarytm:chooseBomb(DEF, 3 * 145, 145, 250, 100, 100)])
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
	end)

	describe("the core, method by method", function()
		it("turnSquad: nothing for a squad that had an order in this turn", function()
			local SQUAD = squadOf(army(2)[1])
			militarytm:OrderSquad(SQUAD, CMD.MOVE, 500, 500)
			local looked = 0
			militarytm.postSquad = function()
				looked = looked + 1
			end
			militarytm:turnSquad(SQUAD, world.frame)
			assert.equal(0, looked)
			M.nextTurn()
			militarytm:turnSquad(SQUAD, world.frame)
			assert.equal(1, looked)
		end)

		it("leave: the force goes down with each unit, and the squad is gone with the last", function()
			local list = army(3)
			local SQUAD = squadOf(list[1])
			militarytm:leave(list[1])
			assert.same({ 2, 108, 2 }, { membersOf(SQUAD), SQUAD.force, militarytm.UNITS_OF.bot })
			militarytm:leave(list[2])
			militarytm:leave(list[3])
			assert.same({ 0, true, 0 }, { membersOf(SQUAD), SQUAD.gone, #militarytm.SQUADS })
			assert.is_nil(list[3].squad)
		end)

		it("Timeout: the road over the speed, twice, and TIMEOUT_MARGIN; the margin alone without a speed", function()
			world.frame = 1000
			assert.equal(1000 + 400 / 40 * 30 * 2 + TIMEOUT_MARGIN, world.env.MilitaryB.Timeout(40, 400))
			assert.equal(1000 + TIMEOUT_MARGIN, world.env.MilitaryB.Timeout(0, 400))
			assert.equal(1000 + TIMEOUT_MARGIN, world.env.MilitaryB.Timeout(40, math.huge))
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
				militarytm:Fail("bomb", 900, 1000, 900)
				militarytm:forgetFailed("bomb", 1899)
				assert.is_table(militarytm.FAILED.bomb[900])
				militarytm:forgetFailed("bomb", 1900)
				assert.is_nil(militarytm.FAILED.bomb[900])
			end
		)
	end)
end)
