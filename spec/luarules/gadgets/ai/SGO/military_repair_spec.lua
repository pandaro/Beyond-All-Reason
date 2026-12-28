---@diagnostic disable: undefined-field, inject-field, need-check-nil

-- characterization of military_repair.lua: what it does today, method by method
local SgoTeam = VFS.Include("spec/support/sgo_team.lua")

local CMD = SgoTeam.CMD
local BASE_X, BASE_Z = SgoTeam.BASE_X, SgoTeam.BASE_Z
local REPAIR_REACH = 1500
local NEAR = 400 * 0.5 -- NANO_NEAR of the build distance of armnanotc

describe("SGO military_repair", function()
	local M ---@type table the military world of SgoTeam
	local world, militarytm ---@type table, table
	local SQUAD, list ---@type table, table

	-- a nano turret of ours, built, at x, z
	local function nano(x, z)
		local id = M.newID()
		SgoTeam.place(world, id, "armnanotc", 1, x, z)
		return SgoTeam.arrived(world, id, "NanosB")
	end

	local function health(behaviour, value) -- of 100
		world.units[behaviour.id].health = value
	end

	-- the last order, as unit, command, x, z
	local function lastOrder()
		local order = world.orders[#world.orders]
		return { order.unit, order.commands[1], order.params[1][1], order.params[1][3] }
	end

	-- a squad of 2 armpw that forms, at its rally point at the base
	before_each(function()
		M = SgoTeam.military()
		world, militarytm = M.world, M.militarytm
		list = M.army(2)
		M.atBase(list)
		M.turn()
		SQUAD = M.squadOf(list[1])
		SQUAD.rallyX, SQUAD.rallyZ = BASE_X, BASE_Z
	end)

	describe("the nano turrets", function()
		it("are the ones of the team in the register, finished, that patrol: closestNano", function()
			local FAR, CLOSE = nano(900, 100), nano(600, 100)
			assert.same({ CLOSE.id, 600, 100 }, {
				militarytm:closestNano(BASE_X, BASE_Z).id,
				militarytm:closestNano(BASE_X, BASE_Z).x,
				militarytm:closestNano(BASE_X, BASE_Z).z,
			})
			SgoTeam.dead(world, CLOSE.id)
			assert.equal(FAR.id, militarytm:closestNano(BASE_X, BASE_Z).id)
			SgoTeam.place(world, 990, "armnanotc", 1, BASE_X, BASE_Z).beingBuilt = true -- under way
			SgoTeam.place(world, 991, "armnanotc", 1, BASE_X, BASE_Z, SgoTeam.TEAM + 1) -- of an ally
			assert.equal(FAR.id, militarytm:closestNano(BASE_X, BASE_Z).id)
			world.units[990].beingBuilt = nil
			world.DEFS[world.ids.armnanotc].name = "armnanotct2" -- not the nano of a side: it has no patrol
			assert.is_nil(militarytm:closestNano(BASE_X, BASE_Z))
			assert.is_false(militarytm:hasNano())
			world.DEFS[world.ids.armnanotc].name = "armnanotc"
			assert.equal(990, militarytm:closestNano(BASE_X, BASE_Z).id)
			assert.is_true(militarytm:hasNano())
		end)

		it("nanoNear a place: within REPAIR_REACH", function()
			assert.is_false(militarytm:nanoNear(BASE_X, BASE_Z))
			nano(BASE_X + REPAIR_REACH, BASE_Z)
			assert.is_true(militarytm:nanoNear(BASE_X, BASE_Z))
			assert.is_false(militarytm:nanoNear(BASE_X - 1, BASE_Z))
		end)
	end)

	describe("a hit", function()
		it(
			"Damaged: the squad is hurt and in contact; the unit stays in it, may go again if back unrepaired",
			function()
				list[1].unrepaired = true
				health(list[1], 10)
				assert.same({ false, false }, { SQUAD.contact, SQUAD.hit })
				militarytm:Damaged(list[1], nil)
				assert.same({ true, true }, { SQUAD.contact, SQUAD.hit })
				assert.same({ false, 2 }, { list[1].unrepaired, #SQUAD.MEMBERS })
			end
		)

		it("hurt: the health under RETREAT_HEALTH, false over it, for one back unrepaired, or gone", function()
			health(list[1], 49)
			assert.equal(49, militarytm:hurt(list[1]))
			health(list[1], 50)
			assert.is_false(militarytm:hurt(list[1]))
			health(list[1], 10)
			list[1].unrepaired = true
			assert.is_false(militarytm:hurt(list[1]))
			list[1].unrepaired = false
			world.units[list[1].id] = nil
			assert.is_false(militarytm:hurt(list[1]))
		end)
	end)

	describe("the wound", function()
		it("leaves its squad, goes to NANO_NEAR of the closest nano turret", function()
			local NANO = nano(BASE_X + 600, BASE_Z)
			health(list[1], 40)
			militarytm:wound(list[1])
			assert.same({ true, NANO.id, false, 1 }, {
				list[1].wounded,
				list[1].repairNano,
				list[1].idleThere,
				#SQUAD.MEMBERS,
			})
			assert.same({ list[1] }, militarytm.WOUNDED)
			assert.equal(1, militarytm.counts.wounded)
			assert.same({ "nano", BASE_X + 600 - NEAR, BASE_Z }, { list[1].repairAt, list[1].repairX, list[1].repairZ })
			assert.same({ list[1].id, CMD.MOVE, BASE_X + 600 - NEAR, BASE_Z }, lastOrder())
		end)

		it("toRepair: where it is if that is near enough; to the rally point of its network without a nano", function()
			militarytm.RALLY.bot = { x = 700, z = 600 }
			militarytm:toRepair(list[1])
			assert.same({ "rally", 700, 600 }, { list[1].repairAt, list[1].repairX, list[1].repairZ })
			nano(BASE_X + NEAR, BASE_Z)
			militarytm:toRepair(list[1])
			assert.same({ "nano", BASE_X, BASE_Z }, { list[1].repairAt, list[1].repairX, list[1].repairZ })
			local mark = #world.orders
			world.units[list[2].id] = nil
			militarytm:toRepair(list[2])
			assert.equal(mark, #world.orders)
		end)
	end)

	describe("with the squad", function()
		it("standsAt: the rally point of a squad that forms there; nil away from it", function()
			assert.same({ BASE_X, BASE_Z }, { militarytm:standsAt(SQUAD) })
			SQUAD.rallyX, SQUAD.rallyZ = 700, 600
			assert.same({ nil, nil }, { militarytm:standsAt(SQUAD) })
			SQUAD.centreX, SQUAD.centreZ = 700, 600 - militarytm.REACHED
			assert.same({ 700, 600 }, { militarytm:standsAt(SQUAD) })
		end)

		it(
			"WoundedAtRally: with a nano turret near the rally point its hurt units go; true if the squad is gone",
			function()
				health(list[1], 40)
				assert.is_false(militarytm:WoundedAtRally(SQUAD))
				nano(BASE_X + REPAIR_REACH + 1, BASE_Z)
				assert.is_false(militarytm:WoundedAtRally(SQUAD))
				assert.same({}, militarytm.WOUNDED)
				nano(BASE_X + 600, BASE_Z)
				assert.is_false(militarytm:WoundedAtRally(SQUAD))
				assert.same({ list[1] }, militarytm.WOUNDED)
				health(list[2], 40)
				assert.is_true(militarytm:WoundedAtRally(SQUAD))
			end
		)
	end)

	describe("the turn of the wounded", function()
		local NANO ---@type table the NanosB of the nano turret of ours

		before_each(function()
			NANO = nano(BASE_X + 600, BASE_Z)
			health(list[1], 40)
			militarytm:wound(list[1])
		end)

		it("back in a squad that forms over REPAIRED_HEALTH", function()
			health(list[1], 89)
			militarytm:turnWounded()
			assert.is_true(list[1].wounded)
			health(list[1], 90)
			militarytm:turnWounded()
			assert.same({ false, false, 1 }, { list[1].wounded, list[1].unrepaired, militarytm.counts.repaired })
			assert.same({}, militarytm.WOUNDED)
			assert.equal(militarytm.FORMING.bot, list[1].squad)
		end)

		it("stays by a turret alive and in reach whatever the time", function()
			M.moveTo({ list[1] }, BASE_X + 200, BASE_Z) -- at the edge of its reach
			militarytm:repairIdle(list[1])
			local mark = #world.orders
			world.frame = world.frame + 100000
			militarytm:turnWounded()
			assert.same({ true, mark }, { list[1].wounded, #world.orders })
		end)

		it("idle out of the reach of its turret: back, with no other order to it", function()
			world.env.DebugGM.BLACKBOX = true
			M.moveTo({ list[1] }, BASE_X + 199, BASE_Z)
			militarytm:turnWounded()
			assert.is_true(list[1].wounded) -- on its way
			local moves = #M.ordersOf(CMD.MOVE)
			world.frame = world.frame + 30
			militarytm:repairIdle(list[1])
			militarytm:turnWounded()
			assert.same({ false, true, 1 }, { list[1].wounded, list[1].unrepaired, militarytm.counts.unrepaired })
			assert.equal(moves, #M.ordersOf(CMD.MOVE))
			assert.equal(1, #M.lines(" wounded_back def=armpw how=far frames=30$"))
		end)

		it("its turret dead, on the way or there: to another one, or back with none", function()
			local OTHER = nano(BASE_X + 900, BASE_Z)
			SgoTeam.dead(world, NANO.id)
			militarytm:turnWounded()
			assert.same({ OTHER.id, true }, { list[1].repairNano, list[1].wounded })
			assert.same({ list[1].id, CMD.MOVE, BASE_X + 900 - NEAR, BASE_Z }, lastOrder())
			M.moveTo({ list[1] }, BASE_X + 900 - NEAR, BASE_Z)
			militarytm:repairIdle(list[1])
			SgoTeam.dead(world, OTHER.id)
			world.env.DebugGM.BLACKBOX = true
			militarytm:turnWounded()
			assert.same({ false, true }, { list[1].wounded, list[1].unrepaired })
			assert.equal(1, #M.lines(" wounded_back def=armpw how=noturret "))
		end)

		it("a turret given away counts as gone", function()
			world.units[NANO.id].team = SgoTeam.TEAM + 1
			assert.is_nil(militarytm:repairTurret(list[1]))
		end)

		it("at the rally point: back at once with no turret, to one built since", function()
			SgoTeam.dead(world, NANO.id)
			militarytm.RALLY.bot = { x = 700, z = 600 }
			militarytm:toRepair(list[1])
			militarytm:turnWounded()
			assert.same({ "rally", true }, { list[1].repairAt, list[1].wounded }) -- on its way
			militarytm:repairIdle(list[1])
			local BUILT = nano(BASE_X + 600, BASE_Z)
			militarytm:turnWounded()
			assert.same({ BUILT.id, "nano", false }, { list[1].repairNano, list[1].repairAt, list[1].idleThere })
			SgoTeam.dead(world, BUILT.id)
			militarytm:toRepair(list[1])
			militarytm:repairIdle(list[1])
			militarytm:turnWounded()
			assert.same({ false, true }, { list[1].wounded, list[1].unrepaired })
		end)

		it("woundedDead: counted, its line", function()
			world.env.DebugGM.BLACKBOX = true
			militarytm:woundedDead(list[1])
			assert.equal(1, militarytm.counts.woundedDead)
			assert.equal(1, #M.lines(" wounded_dead def=armpw at=nano frames=0 far=400 x=384 z=384$"))
		end)
	end)

	-- order 61 (pandaro): a unit of a line hit by who it cannot reach steps back out of its range. armpw: range 180;
	-- LINE_SPACING 60
	describe("the step back (order 61)", function()
		local LINE, unit ---@type table, table

		local function enemy(name, x, z) -- an enemy unit at x, z: the attacker of the framework
			local id = M.newID()
			SgoTeam.place(world, id, name, 1, x, z, SgoTeam.ENEMY_TEAM)
			return {
				ID = function()
					return id
				end,
			}
		end

		local function moves() -- how many MOVE
			return #M.ordersOf(CMD.MOVE)
		end

		before_each(function()
			unit = list[1]
			LINE = { anchor = 0, fighting = false, fightId = 0, count = 1, MEMBERS = { unit } }
			militarytm.LINES[0], unit.post = LINE, 0
			world.ai.alliesam.Base = function()
				return 100, 100
			end
			world.env.DebugGM.BLACKBOX = true
			world.orders = {}
		end)

		it("hit by a tower of a longer range: on the way from it, at its range + LINE_SPACING", function()
			militarytm:Damaged(unit, enemy("armhlt", BASE_X + 400, BASE_Z)) -- 620
			assert.same({ unit.id, CMD.MOVE, BASE_X + 400 - 680, BASE_Z }, lastOrder())
			assert.equal(
				1,
				#M.lines(
					" stepback def=armpw by=armhlt kind=building range=180 reach=620 before=400 after=680 moved=280"
				)
			)
		end)

		it("hit by a tower of a shorter range: nothing", function()
			unit = M.unit("armrock") -- 475
			M.moveTo({ unit }, BASE_X, BASE_Z)
			LINE.MEMBERS[1], unit.post, world.orders = unit, 0, {}
			militarytm:Damaged(unit, enemy("armllt", BASE_X + 400, BASE_Z)) -- 430
			assert.equal(0, moves())
		end)

		it("hit by a mobile of a longer range: out while not called, nothing while called in the fight", function()
			LINE.fighting, LINE.fightId, unit.called = true, 7, 7
			local ROCK = enemy("armrock", BASE_X, BASE_Z + 300) -- 475
			militarytm:Damaged(unit, ROCK)
			assert.equal(0, moves())
			unit.called = 6
			militarytm:Damaged(unit, ROCK)
			assert.same({ unit.id, CMD.MOVE, BASE_X, BASE_Z + 300 - 535 }, lastOrder())
		end)

		it("an attacker unknown: under known towers to the place of clearOfTowers, else nothing", function()
			M.moveTo({ unit }, 900, 600)
			militarytm:Damaged(unit, nil)
			assert.equal(0, moves())
			world.threat[world.grid:RawPosToIndex(900, 600)] = 100
			local x, z = militarytm:clearOfTowers(900, 600)
			militarytm:Damaged(unit, nil)
			assert.same({ unit.id, CMD.MOVE, x, z }, lastOrder())
			assert.is_true(world.grid:RawPosToIndex(x, z) ~= world.grid:RawPosToIndex(900, 600))
			assert.equal(
				1,
				#M.lines(" stepback def=armpw by=unknown kind=unknown range=180 reach=0 before=%-1 after=%-1")
			)
		end)

		it("clearOfTowers: all the map under towers, never a point out of it: the middle of the base", function()
			world.ai.alliesam.Base = function() -- out of the map too: the last points of the way are
				return 600, -900
			end
			for i = 1, world.grid.gridArea do
				world.threat[i] = 100
			end
			assert.same({ 600, -900 }, { militarytm:clearOfTowers(600, 100) })
			assert.same({ -50, 100 }, { militarytm:clearOfTowers(-50, 100) }) -- a place out of it stays
		end)

		-- order 95 (D9 a): pushing under the tower of the target, it stays. The circle of armpw is its sight; the edge of
		-- the estimate falls out of the small map, so underTowers is told
		local function targetCovered(tactictm)
			militarytm.underTowers = function()
				return tactictm:Out() and tactictm.PUSH or nil
			end
		end

		it(
			"pushing: not from a tower in the estimate of a target under towers; else, and from a mobile, as before",
			function()
				local tactictm, circle = world.ai.tactictm, unit.UNIT.engage
				local x = BASE_X + 400
				SgoTeam.armyIs(tactictm, "advance")
				LINE.hitRange = 0
				tactictm.PUSH = { x = 900, z = 700 }
				local TOWER = enemy("armhlt", x, BASE_Z)
				militarytm:Damaged(unit, TOWER) -- no tower over the target: as before
				assert.equal(1, moves())
				unit.stepUntil = nil
				world.threat[world.grid:RawPosToIndex(900, 700)] = 100
				militarytm:Damaged(unit, TOWER)
				assert.equal(1, moves())
				targetCovered(tactictm)
				tactictm.PUSH.x, tactictm.PUSH.z = x + circle + 620, BASE_Z
				militarytm:Damaged(unit, TOWER)
				assert.equal(1, moves())
				militarytm:Damaged(unit, enemy("armrock", BASE_X, BASE_Z + 300))
				assert.equal(2, moves())
				unit.stepUntil = nil
				tactictm.PUSH.x = x + circle + 621
				militarytm:Damaged(unit, TOWER)
				assert.equal(3, moves())
				SgoTeam.armyIs(tactictm, "line")
				unit.stepUntil, tactictm.PUSH.x = nil, x
				militarytm:Damaged(unit, TOWER)
				assert.equal(4, moves())
			end
		)

		it("pushing, an attacker unknown: near the target it stays under the towers known", function()
			local tactictm, circle = world.ai.tactictm, unit.UNIT.engage
			M.moveTo({ unit }, 900, 600)
			world.threat[world.grid:RawPosToIndex(900, 600)] = 100
			SgoTeam.armyIs(tactictm, "advance")
			LINE.hitRange = 0
			tactictm.PUSH = { x = 900, z = 600 + circle }
			targetCovered(tactictm)
			militarytm:Damaged(unit, nil)
			assert.equal(0, moves())
			tactictm.PUSH.z = 601 + circle
			militarytm:Damaged(unit, nil)
			assert.equal(1, moves())
		end)

		it("a second hit while it steps back: no new order; after its timeout, a new step", function()
			local TOWER = enemy("armhlt", BASE_X + 400, BASE_Z)
			militarytm:Damaged(unit, TOWER)
			M.moveTo({ unit }, BASE_X - 100, BASE_Z)
			militarytm:Damaged(unit, TOWER)
			assert.equal(1, moves())
			M.moveTo({ unit }, BASE_X, BASE_Z)
			world.frame = unit.stepUntil
			militarytm:Damaged(unit, TOWER)
			assert.equal(2, moves())
		end)

		it("linePlaces gives it no order while it steps back, then its place again", function()
			militarytm:Damaged(unit, enemy("armhlt", BASE_X + 400, BASE_Z))
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, world.frame)
			assert.equal(1, moves())
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, unit.stepUntil)
			assert.same({ unit.id, CMD.MOVE, BASE_X + 300, BASE_Z }, lastOrder())
		end)

		it("of the group of raiders: nothing, from a tower, a mobile or an attacker unknown", function()
			unit.guard = true
			militarytm:Damaged(unit, enemy("armhlt", BASE_X + 400, BASE_Z))
			militarytm:Damaged(unit, enemy("armrock", BASE_X, BASE_Z + 300))
			world.threat[world.grid:RawPosToIndex(BASE_X, BASE_Z)] = 100
			militarytm:Damaged(unit, nil)
			assert.equal(0, moves())
			militarytm:linePlace(unit, BASE_X + 300, BASE_Z, world.frame) -- its next order at once
			assert.same({ unit.id, CMD.MOVE, BASE_X + 300, BASE_Z }, lastOrder())
		end)

		it("not in a line, or wounded: nothing", function()
			local TOWER = enemy("armhlt", BASE_X + 400, BASE_Z)
			unit.post = nil
			militarytm:Damaged(unit, TOWER)
			unit.post, unit.wounded = 0, true
			militarytm:Damaged(unit, TOWER)
			assert.equal(0, moves())
		end)
	end)
end)
